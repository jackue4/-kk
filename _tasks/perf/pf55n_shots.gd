extends SceneTree
## PF-55n 截图对比探针（窗口跑，不能 headless；主控跑）：涩谷地面图 gmap 从 RGBA8 改成 RG8（只留原 G 路面覆盖率、B 离楼距离）后，
## 地面画面和改前逐像素比；同时核对 gmap 的贴图格式、上传的数据与 d.ground 的 G、B 逐字节相同，并报引擎贴图显存。
## 做法参照 pf55m_shots.gd / pf55i_shot_compare.gd：进涩谷 → 独立相机固定机位 → 关 HUD、停碎块、藏掉随 TIME 换图的广告屏
## （不属本卡，免得两次进程截图时刻不同串进差异）→ 每个机位截图。机位都对着地面：路口俯视、贴地看路沿 / 盲道 / 黄线、
## 中高空俯视（gmap 1 像素 / 米的线性过滤）、半空与远景，以及循环世界接缝（镜像地面走 v_off 折回后查 gmap）。
##
## 用法（在 游戏源码/ 下；基线和新路径各起一个进程，再跑一次基线当噪声底）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55n_shots.gd -- --max-lv --pf55n-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55n_shots.gd -- --max-lv --pf55n-compare=base
##   噪声底：godot ... -- --max-lv --pf55n-baseline --pf55n-tag=base2 --pf55n-compare=base
##   手机档再加 --touch（或 --web-tier）各跑一遍；桌面渲染器去掉 --rendering-method 再跑一遍。
## --pf55n-baseline：city_world_scene.gd 走旧路径，gmap 整张 RGBA8 上传，着色器 gmap_rgba = true 读 .gb。
## 截图：_shots/pf55n_<tag>_<desktop|touch>_<机位>.png，缩略图 _shots/preview/ 同名 .jpg，差异图 _shots/preview/pf55n_diff_<...>.jpg。
## 差异统计（每个机位一行 PF55N DIFF）：mean = 逐像素 RGB 平均绝对差（0–255），max = 最大单通道差，
##   over = 任一通道差 > 阈值（--pf55n-thresh=，默认 8）的像素比例。
## 贴图一行 PF55N TEX：gmap 格式（新路径 RG8 / 基线 RGBA8）、尺寸、gmap_rgba 参数；数据核对（回读 gmap，与 d.ground 逐像素比，
##   新路径比 G、B，基线比整像素）：exact = 相同 / 不同 / skip（回读不到，不算失败），mismatch = 不同的像素数。
## 显存一行 PF55N MEM：engine_tex_mb = 引擎报的贴图显存（Performance.RENDER_TEXTURE_MEM_USED）。新路径应比基线少约 8 MB。
## 判定：只判贴图格式、数据核对和截图是否存下来；差异大小由主控对照噪声底判断（不写死门槛）。末行 PF55N RESULT。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SHOT_DIR := "res://_shots"

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf55n-baseline")
var _camera: Camera3D
var _city: Node
var _world: Node
var _tag := ""
var _profile := ""
var _thresh := 8
var _failures := PackedStringArray()
var _diff_rows := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE) != OK:
		_finish("reason=window_or_scene")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and _city.get("world") != null and bool(_city.get("_load_ready")):
				break
	if not is_instance_valid(_city) or _city.get("world") == null or not bool(_city.get("_load_ready")):
		_finish("reason=city_load_timeout")
		return
	_world = _city.get("world")
	_profile = "touch" if bool(_city.get("mobile")) else "desktop"
	_tag = _arg("--pf55n-tag=", "base" if _baseline else "on")
	_thresh = int(_arg("--pf55n-thresh=", "8"))
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview")) != OK:
		_finish("reason=shot_directory")
		return

	var tex_note := _check_gmap()
	_place_camera()
	var hud := current_scene.get("hud") as CanvasItem
	if hud != null:
		hud.visible = false
	_hide_boards()
	var debris := _world.get("debris") as Node
	if debris != null:
		debris.process_mode = Node.PROCESS_MODE_DISABLED

	var cy := float(_city.call("ground", 0.0, 0.0))
	var ly := float(_city.call("ground", -50.0, -6.0))
	var views := [
		["cross_top", Vector3(0.0, cy + 30.0, 8.0), Vector3(0.0, cy, 0.0)],         # 路口俯视：路沿、盲道、黄线、楼脚压暗
		["near", Vector3(16.0, cy + 3.0, 14.0), Vector3(-4.0, cy, -6.0)],           # 十字路口斜看（同 PF-55m）
		["lane", Vector3(-38.0, ly + 1.7, -3.5), Vector3(-70.0, ly, -7.5)],         # 贴地沿街看：路沿和覆盖率 0.5 处的过渡
		["top_mid", Vector3(0.0, cy + 150.0, 20.0), Vector3(0.0, cy, 0.0)],         # 中高空俯视：gmap 线性过滤的放大 / 缩小
		["air", Vector3(-60.0, cy + 70.0, 90.0), Vector3(0.0, cy + 20.0, 0.0)],     # 半空（同 PF-55m）
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],         # 远景（同 PF-55m）
	]
	var data: Object = _world.get("d")
	var period := float(data.get("period")) if data != null else 0.0
	if period > 0.0:
		# 循环世界接缝：+X 方向半个周期外是镜像地面，着色器按 v_off 折回再查 gmap
		var half := period * 0.5
		views.append(["seam", Vector3(half - 260.0, 260.0, 0.0), Vector3(half + 200.0, 0.0, 0.0)])
	var compare_tag := _arg("--pf55n-compare=", "")
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.5, true, false, true).timeout
		var key: String = view[0]
		var img := await _shot(key)
		if img != null and not compare_tag.is_empty():
			_compare(img, compare_tag, key)
	var mem_note := "engine_tex_mb=%.1f" % (float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0)
	print("PF55N MEM mode=%s profile=%s %s" % [_tag, _profile, mem_note])
	_finish("mode=%s profile=%s renderer=%s %s %s compare=%s %s" % [
		_tag, _profile, RenderingServer.get_current_rendering_method(), mem_note, tex_note,
		compare_tag if not compare_tag.is_empty() else "-", " ".join(_diff_rows)])


## gmap 核对：格式（新路径 RG8、基线 RGBA8）、尺寸、gmap_rgba 参数；再回读贴图和 d.ground 逐像素比。
## 新路径：回读的 R、G = d.ground 的 G、B；基线：回读的四个通道 = d.ground。回读不到（某些渲染器不支持）记 skip，不算失败。
func _check_gmap() -> String:
	var mat := _world.get("mat_ground") as ShaderMaterial
	_check(mat != null, "mat_ground")
	if mat == null:
		return "gmap=-"
	var tex := mat.get_shader_parameter("gmap") as ImageTexture
	var flag: bool = mat.get_shader_parameter("gmap_rgba") == true   # 没设过时是 null，按 false 算
	_check(tex != null, "gmap_found")
	if tex == null:
		return "gmap=-"
	var fmt := tex.get_format()
	var fmt_name := "RG8" if fmt == Image.FORMAT_RG8 else ("RGBA8" if fmt == Image.FORMAT_RGBA8 else str(fmt))
	if _baseline:
		_check(fmt == Image.FORMAT_RGBA8, "baseline_gmap_rgba8")
		_check(flag, "baseline_gmap_rgba_flag")
	else:
		_check(fmt == Image.FORMAT_RG8, "gmap_rg8")
		_check(not flag, "gmap_rgba_flag_off")

	var exact := "skip"
	var mismatch := -1
	var data: Object = _world.get("d")
	var ground: PackedByteArray = data.get("ground") if data != null else PackedByteArray()
	var n := int(data.get("n")) if data != null else 0
	var t0 := Time.get_ticks_msec()
	var img := tex.get_image()
	if img != null and not img.is_empty() and img.get_width() == n and img.get_height() == n and ground.size() == n * n * 4:
		if img.get_format() != fmt:
			img.convert(fmt)
		var b := img.get_data()
		mismatch = 0
		if fmt == Image.FORMAT_RG8:
			for i in n * n:
				if ground[i * 4 + 1] != b[i * 2] or ground[i * 4 + 2] != b[i * 2 + 1]:
					mismatch += 1
		else:
			mismatch = 0 if b == ground else -2
		exact = str(mismatch == 0)
		_check(mismatch == 0, "gmap_data")
	var note := "gmap=%s(%dx%d) gmap_rgba=%s exact=%s mismatch=%d check_ms=%d gmap_mb=%.1f" % [
		fmt_name, tex.get_width(), tex.get_height(), flag, exact, mismatch, Time.get_ticks_msec() - t0,
		float(tex.get_width() * tex.get_height() * (2 if fmt == Image.FORMAT_RG8 else 4)) / 1048576.0]
	print("PF55N TEX mode=%s %s" % [_tag, note])
	return note


## 广告屏着色器按 TIME 轮换画面，不属于本卡；两次进程截图时刻不同会串进差异，统一藏掉（同 pf55i_shot_compare.gd）
func _hide_boards() -> void:
	var props := _world.get("props") as Node
	if props == null:
		return
	var bm := props.get("board_mat") as Material
	for node: Node in props.get_children():
		var gi := node as GeometryInstance3D
		if gi != null and bm != null and gi.material_override == bm:
			gi.visible = false


func _place_camera() -> void:
	var current := root.get_camera_3d()
	_camera = Camera3D.new()
	if current != null:
		_camera.fov = current.fov
		_camera.near = current.near
		_camera.far = current.far
		_camera.cull_mask = current.cull_mask
	_city.add_child(_camera)
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player := _city.get("player") as Node
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	_city.set_physics_process(false)


func _shot(key: String) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		_check(false, "shot_" + key)
		return null
	img.convert(Image.FORMAT_RGBA8)
	var path := "%s/pf55n_%s_%s_%s.png" % [SHOT_DIR, _tag, _profile, key]
	var ok := img.save_png(path) == OK
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	ok = small.save_jpg("%s/preview/pf55n_%s_%s_%s.jpg" % [SHOT_DIR, _tag, _profile, key], 0.85) == OK and ok
	_check(ok, "shot_" + key)
	print("PF55N SHOT %s saved=%s" % [path, ok])
	return img


## 逐像素比：mean（RGB 平均绝对差）、max（最大单通道差）、over（任一通道差 > 阈值的像素比例）；另存一张放大 8 倍的差异图
func _compare(img: Image, base_tag: String, key: String) -> void:
	var path := "%s/pf55n_%s_%s_%s.png" % [SHOT_DIR, base_tag, _profile, key]
	var base := Image.load_from_file(ProjectSettings.globalize_path(path))
	if base == null:
		print("PF55N DIFF %s missing=%s" % [key, path])
		_check(false, "compare_missing_" + key)
		return
	base.convert(Image.FORMAT_RGBA8)
	if base.get_size() != img.get_size():
		print("PF55N DIFF %s size_mismatch %s vs %s" % [key, base.get_size(), img.get_size()])
		_check(false, "compare_size_" + key)
		return
	var a := base.get_data()
	var b := img.get_data()
	var w := img.get_width()
	var h := img.get_height()
	var diff := PackedByteArray()
	diff.resize(w * h * 3)
	var total := 0
	var max_d := 0
	var over := 0
	var px := w * h
	for i in px:
		var o := i * 4
		var dr := absi(int(a[o]) - int(b[o]))
		var dg := absi(int(a[o + 1]) - int(b[o + 1]))
		var db := absi(int(a[o + 2]) - int(b[o + 2]))
		total += dr + dg + db
		var m := maxi(dr, maxi(dg, db))
		if m > max_d:
			max_d = m
		if m > _thresh:
			over += 1
		var v := mini(m * 8, 255)
		diff[i * 3] = v
		diff[i * 3 + 1] = v
		diff[i * 3 + 2] = v
	var mean := float(total) / float(px * 3)
	var over_pct := 100.0 * float(over) / float(px)
	var dimg := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, diff)
	dimg.resize(w / 2, h / 2, Image.INTERPOLATE_BILINEAR)
	dimg.save_jpg("%s/preview/pf55n_diff_%s_vs_%s_%s_%s.jpg" % [SHOT_DIR, _tag, base_tag, _profile, key], 0.85)
	print("PF55N DIFF %s %s_vs_%s mean=%.4f max=%d over%d=%.4f%%" % [key, _tag, base_tag, mean, max_d, _thresh, over_pct])
	_diff_rows.append("%s:mean=%.4f,max=%d,over=%.4f%%" % [key, mean, max_d, over_pct])


func _arg(prefix: String, fallback: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	print("PF55N RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
