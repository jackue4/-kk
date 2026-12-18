extends SceneTree
## PF-55i 截图对比探针（窗口跑，不能 headless；主控跑）：平涂 / 街景道具 / 碎块合成一份着色器后，画面和合并前逐像素比。
## 进涩谷 → 独立相机固定机位 → 关 HUD、藏掉随 TIME 换图的广告屏（不属本卡，免得两次截图时刻不同串进差异）
## → 停掉碎块模拟、在机位前摆一组固定碎块（混凝土 / 玻璃 / 自亮三种，覆盖碎块分支）→ 每个机位截图。
## 同时核对材质：合并路径下道具 / 车 / 屋顶设备 / 电线 / 广告框 / 碎块全是同一个 Shader；基线下是原来的几份。
##
## 用法（在 游戏源码/ 下；基线和合并各起一个进程）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55i_shot_compare.gd -- --max-lv --pf55i-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf55i_shot_compare.gd -- --max-lv --pf55i-compare=base
##   噪声底（同一路径跑两遍的差，用来判断剩下的差是不是本卡造成的）：
##   godot ... -- --max-lv --pf55i-baseline --pf55i-tag=base2 --pf55i-compare=base
##   手机档（远树 lod_far 那份材质）都再加 --touch；桌面渲染器去掉 --rendering-method 再跑一遍。
## 截图：_shots/pf55i_<tag>_<desktop|touch>_<机位>.png，缩略图 _shots/preview/ 同名 .jpg，差异图 _shots/preview/pf55i_diff_<...>.jpg。
## 差异统计（每个机位一行 PF55I DIFF）：mean = 逐像素 RGB 平均绝对差（0–255），max = 最大单通道差，
##   over = 任一通道差 > 阈值（--pf55i-thresh=，默认 8）的像素比例。末行 PF55I RESULT。
## 判定：只判材质核对和截图是否存下来；差异大小由主控对照噪声底判断（不写死门槛，避免拿未测的数当标准）。
##
## PF-55k（高架并进合并平涂）扩展：多 4 个看高架的机位（elev_side 侧面 / elev_under 桥下 / elev_deck 桥面 / elev_bridge 天桥，
## 按地图数据挑离原点最近的一段铁路高架和一座天桥，不摆碎块），并核对高架材质（PF55K ELEV 一行）。用法：
##   godot ... -- --max-lv --pf55k-baseline                                   （tag 默认 kbase）
##   godot ... -- --max-lv --pf55i-compare=kbase                              （tag 默认 on）
##   噪声底：godot ... -- --max-lv --pf55k-baseline --pf55i-tag=kbase2 --pf55i-compare=kbase
##   同样桌面 / --touch 各一遍。原 4 个机位照旧出，也可以顺带看 PF-55k 没动到别的东西。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SHOT_DIR := "res://_shots"
const Cel := preload("res://scripts/city/city_cel.gd")

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf55i-baseline")
var _k_base := _args.has("--pf55k-baseline")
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
	var mobile := bool(_city.get("mobile"))
	_profile = "touch" if mobile else "desktop"
	_tag = _arg("--pf55i-tag=", "base" if _baseline else ("kbase" if _k_base else "on"))
	_thresh = int(_arg("--pf55i-thresh=", "8"))
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview")) != OK:
		_finish("reason=shot_directory")
		return

	var shader_note := _check_materials() + " " + _check_elevated()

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
		["near", Vector3(16.0, cy + 3.0, 14.0), Vector3(-4.0, cy, -6.0)],          # 十字路口：灯杆 / 红绿灯 / 车 / 树
		["lane", Vector3(-38.0, ly + 1.7, -3.5), Vector3(-70.0, ly, -7.5)],         # 贴地近看：车、道具近景
		["air", Vector3(-60.0, cy + 70.0, 90.0), Vector3(0.0, cy + 20.0, 0.0)],    # 半空：屋顶设备 / 电线 / 广告框
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],        # 远景：远树（手机档 lod_far）
	]
	views.append_array(_elev_views())      # PF-55k：高架机位（第 4 项 false = 不摆碎块）
	var compare_tag := _arg("--pf55i-compare=", "")
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		if view.size() < 4 or bool(view[3]):
			_place_debris(debris, view[1], view[2])
		elif debris != null and debris.get("_mm") is MultiMesh:
			(debris.get("_mm") as MultiMesh).visible_instance_count = 0
		await create_timer(1.5, true, false, true).timeout
		var key: String = view[0]
		var img := await _shot(key)
		if img != null and not compare_tag.is_empty():
			_compare(img, compare_tag, key)
	_finish("mode=%s profile=%s renderer=%s %s compare=%s %s" % [
		_tag, _profile, RenderingServer.get_current_rendering_method(), shader_note,
		compare_tag if not compare_tag.is_empty() else "-", " ".join(_diff_rows)])


## 材质核对：合并路径下这几处都用 Cel.unified()；基线下都不是
func _check_materials() -> String:
	var props := _world.get("props") as Node
	var mats := {}
	var prop_mat := props.get("_prop_mat") as ShaderMaterial
	if prop_mat != null:
		mats["prop"] = prop_mat
	var far_mat := props.get("_tree_far_mat") as ShaderMaterial      # 手机档远树（lod_far）才有
	if far_mat != null:
		mats["tree_far"] = far_mat
	for node: Node in props.get_children():
		var gi := node as GeometryInstance3D
		if gi == null:
			continue
		var base_name := String(gi.name).get_slice("_", 0)
		if base_name in ["Cars", "RoofUnits", "Wires", "BoardFrames"] and gi.material_override is ShaderMaterial:
			mats[base_name] = gi.material_override
	var debris := _world.get("debris") as Node
	var dmmi: MultiMeshInstance3D = null
	if debris != null:
		dmmi = debris.get("_mmi") as MultiMeshInstance3D
	if dmmi != null and dmmi.material_override is ShaderMaterial:
		mats["debris"] = dmmi.material_override
	var distinct := {}
	var on_unified := 0
	for k: String in mats:
		var sh := (mats[k] as ShaderMaterial).shader
		distinct[sh.get_instance_id()] = true
		if sh == Cel.unified():
			on_unified += 1
	_check(mats.size() >= 6, "materials_found")
	if _baseline:
		_check(on_unified == 0, "baseline_uses_old_shaders")
	else:
		_check(on_unified == mats.size(), "all_on_unified_shader")
	var note := "mats=%d distinct_shaders=%d on_unified=%d" % [mats.size(), distinct.size(), on_unified]
	print("PF55I MATS mode=%s %s keys=%s" % [_tag, note, ",".join(PackedStringArray(mats.keys()))])
	return note


## PF-55k：高架材质核对。默认走 Cel.unified()（elev = true）+ 双面投影；--pf55k-baseline 走原来自己的 ELEV_SHADER
func _check_elevated() -> String:
	var mi := _world.get_node_or_null(^"Elevated") as MeshInstance3D
	if mi == null:
		_check(false, "elevated_found")
		return "elev=missing"
	var mat := mi.material_override as ShaderMaterial
	var on := mat != null and mat.shader == Cel.unified() and bool(mat.get_shader_parameter("elev"))
	var dbl := mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	if _k_base:
		_check(not on, "elev_baseline_own_shader")
	else:
		_check(on and dbl, "elev_on_unified_shader")
	var note := "elev_unified=%s elev_double_shadow=%s" % [on, dbl]
	print("PF55K ELEV mode=%s %s" % [_tag, note])
	return note


## PF-55k：按地图数据挑高架机位。铁路 / 高架路（kind != 3）取离原点最近、长 ≥ 20 米的一段，出侧面 / 桥下 / 桥面三个；
## 天桥（kind 3）取最近、长 ≥ 8 米的一座出一个。数据格式同 city_world_scene._build_elevated：[ax, az, bx, bz, 宽, 顶高, kind]
func _elev_views() -> Array:
	var d: Object = _world.get("d")
	if d == null:
		_check(false, "elev_data")
		return []
	var segs: Array = (d.call("props") as Dictionary).get("elevated", [])
	var rail: Array = []
	var bridge: Array = []
	var rail_d := INF
	var bridge_d := INF
	for s: Array in segs:
		var a := Vector2(float(s[0]), float(s[1]))
		var b := Vector2(float(s[2]), float(s[3]))
		var ln := a.distance_to(b)
		var dist := ((a + b) * 0.5).length()
		if int(s[6]) != 3 and ln >= 20.0 and dist < rail_d:
			rail_d = dist
			rail = s
		elif int(s[6]) == 3 and ln >= 8.0 and dist < bridge_d:
			bridge_d = dist
			bridge = s
	var out: Array = []
	if not rail.is_empty():
		var a := Vector2(float(rail[0]), float(rail[1]))
		var b := Vector2(float(rail[2]), float(rail[3]))
		var dn := (b - a).normalized()
		var sd := Vector2(-dn.y, dn.x)
		var hw := float(rail[4]) * 0.5
		var top := float(rail[5])
		var mid := (a + b) * 0.5
		var gy := float(d.call("height", mid.x, mid.y))
		var side := mid + sd * (hw + 22.0)
		out.append(["elev_side", Vector3(side.x, gy + 6.0, side.y), Vector3(mid.x, top - 0.5, mid.y), false])
		var under := mid + sd * (hw + 3.0) - dn * 6.0
		var under_at := mid + dn * 8.0
		out.append(["elev_under", Vector3(under.x, gy + 1.7, under.y), Vector3(under_at.x, top - 1.9, under_at.y), false])
		var deck := mid - dn * 10.0
		var deck_at := mid + dn * 12.0
		out.append(["elev_deck", Vector3(deck.x, top + 2.2, deck.y), Vector3(deck_at.x, top + 0.3, deck_at.y), false])
	else:
		_check(false, "elev_rail_segment")
	if not bridge.is_empty():
		var a := Vector2(float(bridge[0]), float(bridge[1]))
		var b := Vector2(float(bridge[2]), float(bridge[3]))
		var dn := (b - a).normalized()
		var sd := Vector2(-dn.y, dn.x)
		var hw := float(bridge[4]) * 0.5
		var mid := (a + b) * 0.5
		var gy := float(d.call("height", mid.x, mid.y))
		var eye := mid + sd * (hw + 12.0) + dn * 4.0
		out.append(["elev_bridge", Vector3(eye.x, gy + 3.0, eye.y), Vector3(mid.x, float(bridge[5]) - 0.4, mid.y), false])
	else:
		_check(false, "elev_footbridge")
	return out


## 广告屏着色器按 TIME 轮换画面，不属于本卡；两次进程截图时刻不同会串进差异，统一藏掉（广告框留着）
func _hide_boards() -> void:
	var props := _world.get("props") as Node
	var bm := props.get("board_mat") as Material
	for node: Node in props.get_children():
		var gi := node as GeometryInstance3D
		if gi != null and bm != null and gi.material_override == bm:
			gi.visible = false


## 机位前摆一组固定碎块（不靠随机数和模拟）：4 × 3 = 12 块，按列轮换混凝土 / 玻璃 / 自亮
func _place_debris(debris: Node, eye: Vector3, at: Vector3) -> void:
	if debris == null:
		return
	var mm := debris.get("_mm") as MultiMesh
	if mm == null or mm.instance_count < 12:
		_check(false, "debris_pool")
		return
	var fwd := (at - eye).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	var center := eye + fwd * 9.0
	var cols := [Color(0.64, 0.62, 0.58), Color(0.5, 0.66, 0.78), Color(0.85, 0.45, 0.2), Color(0.42, 0.44, 0.48)]
	var n := 0
	for row in 3:
		for col in 4:
			var p := center + right * (float(col) - 1.5) * 1.6 + up * (float(row) - 1.0) * 1.4
			var q := Basis.from_euler(Vector3(0.4 + 0.3 * col, 0.7 * row + 0.2, 0.15 * (col + row)))
			var kind := col % 3
			var sz := Vector3(1.2, 0.08, 0.9) if kind == 1 else Vector3(0.9, 0.7, 0.8)
			mm.set_instance_transform(n, Transform3D(q.scaled_local(sz), p))
			mm.set_instance_color(n, cols[col])
			mm.set_instance_custom_data(n, Color(1.0 if kind == 1 else 0.0, 0.6 if kind == 2 else 0.0, 0.0, 0.0))
			n += 1
	mm.visible_instance_count = n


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
	var path := "%s/pf55i_%s_%s_%s.png" % [SHOT_DIR, _tag, _profile, key]
	var ok := img.save_png(path) == OK
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	ok = small.save_jpg("%s/preview/pf55i_%s_%s_%s.jpg" % [SHOT_DIR, _tag, _profile, key], 0.85) == OK and ok
	_check(ok, "shot_" + key)
	print("PF55I SHOT %s saved=%s" % [path, ok])
	return img


## 逐像素比：mean（RGB 平均绝对差）、max（最大单通道差）、over（任一通道差 > 阈值的像素比例）；另存一张放大 8 倍的差异图
func _compare(img: Image, base_tag: String, key: String) -> void:
	var path := "%s/pf55i_%s_%s_%s.png" % [SHOT_DIR, base_tag, _profile, key]
	var base := Image.load_from_file(ProjectSettings.globalize_path(path))
	if base == null:
		print("PF55I DIFF %s missing=%s" % [key, path])
		_check(false, "compare_missing_" + key)
		return
	base.convert(Image.FORMAT_RGBA8)
	if base.get_size() != img.get_size():
		print("PF55I DIFF %s size_mismatch %s vs %s" % [key, base.get_size(), img.get_size()])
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
	dimg.save_jpg("%s/preview/pf55i_diff_%s_vs_%s_%s_%s.jpg" % [SHOT_DIR, _tag, base_tag, _profile, key], 0.85)
	print("PF55I DIFF %s %s_vs_%s mean=%.4f max=%d over%d=%.4f%%" % [key, _tag, base_tag, mean, max_d, _thresh, over_pct])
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
	print("PF55I RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
