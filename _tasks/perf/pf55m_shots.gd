extends SceneTree
## PF-55m 截图对比探针（窗口跑，不能 headless；主控跑）：广告图集改离线烘焙的 Basis 图、shop_signs.png 改 Basis 导入后，
## 画面和改前逐像素比；同时报贴图类型和引擎贴图显存。参照 pf55i_shot_compare.gd 的做法。
## 进涩谷 → 独立相机固定机位 → 关 HUD、停碎块 → 广告着色器里的 TIME 换成固定值（大屏按时间换图，两个进程截图时刻不同会串进差异）
## → 每个机位截图。机位：原 PF-55i 的 4 个街景机位（看店面招牌 shop_signs 和远处广告），加上按地图数据挑离原点最近的
## 大屏 / 广告牌 / 竖招牌各一块，近看（看图集原图）和远看（看 mipmap）各一张。
##
## 用法（在 游戏源码/ 下；基线和新路径各起一个进程，再跑一次基线当噪声底）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55m_shots.gd -- --max-lv --pf55m-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55m_shots.gd -- --max-lv --pf55m-compare=base
##   噪声底：godot ... -- --max-lv --pf55m-baseline --pf55m-tag=base2 --pf55m-compare=base
##   手机档再加 --touch（或 --web-tier）各跑一遍；桌面渲染器去掉 --rendering-method 再跑一遍。
## --pf55m-baseline：广告图集运行时现拼（ImageTexture RGBA8 + mip），shop_signs 直接读源 PNG（RGB8、无 mip，等于原无损导入）。
## 截图：_shots/pf55m_<tag>_<desktop|touch>_<机位>.png，缩略图 _shots/preview/ 同名 .jpg，差异图 _shots/preview/pf55m_diff_<...>.jpg。
## 差异统计（每个机位一行 PF55M DIFF）：mean = 逐像素 RGB 平均绝对差（0–255），max = 最大单通道差，
##   over = 任一通道差 > 阈值（--pf55m-thresh=，默认 8）的像素比例。
## 显存一行 PF55M MEM：engine_tex_mb = 引擎报的贴图显存（Performance.RENDER_TEXTURE_MEM_USED），atlas / signs 的类型与尺寸。
## 判定：只判贴图类型核对和截图是否存下来；差异大小由主控对照噪声底判断（不写死门槛）。末行 PF55M RESULT。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SHOT_DIR := "res://_shots"

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf55m-baseline")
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
	_tag = _arg("--pf55m-tag=", "base" if _baseline else "on")
	_thresh = int(_arg("--pf55m-thresh=", "8"))
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview")) != OK:
		_finish("reason=shot_directory")
		return

	var tex_note := _check_textures()
	_place_camera()
	var hud := current_scene.get("hud") as CanvasItem
	if hud != null:
		hud.visible = false
	_freeze_boards()
	var debris := _world.get("debris") as Node
	if debris != null:
		debris.process_mode = Node.PROCESS_MODE_DISABLED

	var cy := float(_city.call("ground", 0.0, 0.0))
	var ly := float(_city.call("ground", -50.0, -6.0))
	var views := [
		["near", Vector3(16.0, cy + 3.0, 14.0), Vector3(-4.0, cy, -6.0)],          # 十字路口：店面招牌、广告
		["lane", Vector3(-38.0, ly + 1.7, -3.5), Vector3(-70.0, ly, -7.5)],         # 贴地近看：店面招牌 shop_signs
		["air", Vector3(-60.0, cy + 70.0, 90.0), Vector3(0.0, cy + 20.0, 0.0)],    # 半空：广告牌中远景（mipmap）
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],        # 远景
	]
	views.append_array(_board_views())
	var compare_tag := _arg("--pf55m-compare=", "")
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.5, true, false, true).timeout
		var key: String = view[0]
		var img := await _shot(key)
		if img != null and not compare_tag.is_empty():
			_compare(img, compare_tag, key)
	var mem_note := "engine_tex_mb=%.1f" % (float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0)
	print("PF55M MEM mode=%s profile=%s %s %s" % [_tag, _profile, mem_note, tex_note])
	_finish("mode=%s profile=%s renderer=%s %s %s compare=%s %s" % [
		_tag, _profile, RenderingServer.get_current_rendering_method(), mem_note, tex_note,
		compare_tag if not compare_tag.is_empty() else "-", " ".join(_diff_rows)])


## 贴图核对：新路径下图集是烘好的 CompressedTexture2D（包里有烘好的图时），基线下是现拼的 ImageTexture；
## shop_signs 新路径是导入的 CompressedTexture2D，基线是从源 PNG 现建的 ImageTexture。
func _check_textures() -> String:
	var props := _world.get("props") as Node
	var atlas: Texture2D = props.get("atlas") as Texture2D if props != null else null
	var mat := _world.get("mat_bldg") as ShaderMaterial
	var signs: Texture2D = null
	if mat != null:
		signs = mat.get_shader_parameter("signs") as Texture2D
	_check(atlas != null, "atlas_found")
	_check(signs != null, "signs_found")
	var a_cls := atlas.get_class() if atlas != null else "-"
	var s_cls := signs.get_class() if signs != null else "-"
	var baked := FileAccess.file_exists("res://content/map_shibuya/textures/boards_atlas.png")
	if _baseline:
		_check(a_cls == "ImageTexture", "baseline_atlas_runtime")
		_check(s_cls == "ImageTexture", "baseline_signs_raw_png")
	else:
		# 包里还没烘好的图时新路径照旧现拼：只记下来，不算失败（主控据此判断烘焙 / 导入有没有跑）
		if baked:
			_check(a_cls == "CompressedTexture2D", "atlas_baked")
		_check(s_cls == "CompressedTexture2D", "signs_imported")
	var note := "atlas=%s(%dx%d) signs=%s(%dx%d) baked_file=%s" % [
		a_cls, atlas.get_width() if atlas != null else 0, atlas.get_height() if atlas != null else 0,
		s_cls, signs.get_width() if signs != null else 0, signs.get_height() if signs != null else 0, baked]
	print("PF55M TEX mode=%s %s" % [_tag, note])
	return note


## 广告着色器的 TIME 换成固定的 uniform：大屏换图 / 擦屏都停在同一时刻，基线和新路径截到同一张图
func _freeze_boards() -> void:
	var props := _world.get("props") as Node
	var bm: ShaderMaterial = props.get("board_mat") as ShaderMaterial if props != null else null
	if bm == null or bm.shader == null:
		_check(false, "board_mat")
		return
	var code := bm.shader.code
	if not code.contains("TIME"):
		return
	code = code.replace("TIME", "pf55m_time")
	code = code.replace("varying flat vec4 v_c;", "uniform float pf55m_time = 3.0;\nvarying flat vec4 v_c;")
	var sh := Shader.new()
	sh.code = code
	bm.shader = sh


## 按地图数据挑离原点最近、还在的大屏（种类 0）/ 广告牌（1）/ 竖招牌（2）各一块：
## 近看（牌子占大半屏，看图集原图）、远看（牌子十几像素宽，看 mipmap）各一张。
## _board_info 每项 [楼号, 世界变换（basis = 宽 × 高 × 1 缩放、+Z 朝外）, custom (广告号, 种类, 相位, 亮度), 在不在]
func _board_views() -> Array:
	var props := _world.get("props") as Node
	var info: Array = props.get("_board_info") if props != null else []
	var best := [null, null, null]
	var best_d := [INF, INF, INF]
	for e: Array in info:
		if not bool(e[3]):
			continue
		var t: Transform3D = e[1]
		var kind := int((e[2] as Color).g + 0.5)
		if kind < 0 or kind > 2:
			continue
		var dist := Vector2(t.origin.x, t.origin.z).length()
		if dist < float(best_d[kind]):
			best_d[kind] = dist
			best[kind] = t
	var out: Array = []
	var names := ["led", "board", "vsign"]
	for k in 3:
		if best[k] == null:
			_check(false, "board_kind_%d" % k)
			continue
		var t: Transform3D = best[k]
		var nrm := t.basis.z.normalized()
		var size := maxf(t.basis.x.length(), t.basis.y.length())
		var c := t.origin
		out.append(["%s_near" % names[k], c + nrm * maxf(size * 1.4, 2.0) + Vector3(0.0, 0.3, 0.0), c])
		out.append(["%s_far" % names[k], c + nrm * maxf(size * 14.0, 40.0) + Vector3(0.0, size * 2.0, 0.0), c])
	return out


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
	var path := "%s/pf55m_%s_%s_%s.png" % [SHOT_DIR, _tag, _profile, key]
	var ok := img.save_png(path) == OK
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	ok = small.save_jpg("%s/preview/pf55m_%s_%s_%s.jpg" % [SHOT_DIR, _tag, _profile, key], 0.85) == OK and ok
	_check(ok, "shot_" + key)
	print("PF55M SHOT %s saved=%s" % [path, ok])
	return img


## 逐像素比：mean（RGB 平均绝对差）、max（最大单通道差）、over（任一通道差 > 阈值的像素比例）；另存一张放大 8 倍的差异图
func _compare(img: Image, base_tag: String, key: String) -> void:
	var path := "%s/pf55m_%s_%s_%s.png" % [SHOT_DIR, base_tag, _profile, key]
	var base := Image.load_from_file(ProjectSettings.globalize_path(path))
	if base == null:
		print("PF55M DIFF %s missing=%s" % [key, path])
		_check(false, "compare_missing_" + key)
		return
	base.convert(Image.FORMAT_RGBA8)
	if base.get_size() != img.get_size():
		print("PF55M DIFF %s size_mismatch %s vs %s" % [key, base.get_size(), img.get_size()])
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
	dimg.save_jpg("%s/preview/pf55m_diff_%s_vs_%s_%s_%s.jpg" % [SHOT_DIR, _tag, base_tag, _profile, key], 0.85)
	print("PF55M DIFF %s %s_vs_%s mean=%.4f max=%d over%d=%.4f%%" % [key, _tag, base_tag, mean, max_d, _thresh, over_pct])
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
	print("PF55M RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
