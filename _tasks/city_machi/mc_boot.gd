extends RefCounted
## MC-01 樱丘街区 · 截图 / 自检 / 性能（city_boot.gd 的 `--mc-shot` / `--mc-test` / `--mc-perf` 分派到这里）
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --city-hour=10 --cel=3 --mc-shot [--tag=名] [--only=机位前缀,…]   拍 _shots/preview/mc<名>_<机位>.jpg
##   Godot --headless --path . res://scripts/city/city_test.tscn -- --mc-test        走路线 / 碰撞 / 数据自检，最后 PASS / FAIL
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --mc-perf     几个机位量帧时间、绘制次数、三角形
## 机位是自由镜头（眼高写死在表里），主角放在镜头脚下（小件按主角距离加载）。故意不写 class_name。

## [名, 眼 x, z, 离地高, 看向 x, z, 俯仰（弧度，负 = 往下）, 视野]；离地高 ≥ 1000 = 绝对高度 − 1000
const VIEWS := [
	["air_n", 40.0, 190.0, 1090.0, 30.0, 330.0, -0.50, 62.0],
	["air_all", 260.0, 760.0, 1190.0, 60.0, 480.0, -0.52, 62.0],
	["air_top", 20.0, 345.0, 1170.0, 20.0, 344.0, -1.45, 62.0],
	["air_home", 120.0, 640.0, 1150.0, 120.0, 600.0, -1.25, 62.0],
	["hill0", 46.0, 285.0, 1.6, 20.0, 345.0, 0.06, 62.0],
	["hill1", 34.0, 312.0, 1.6, 8.0, 370.0, 0.08, 62.0],
	["hill2", 8.0, 372.0, 1.6, 40.0, 300.0, 0.02, 62.0],
	["shops", 2.0, 440.0, 1.6, -6.0, 385.0, 0.06, 62.0],
	["cross", 14.0, 500.0, 1.6, -10.0, 460.0, 0.06, 62.0],
	["lane", 60.0, 560.0, 1.6, 90.0, 560.0, 0.05, 62.0],
]


static func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


static func _secs(m: Node, t: float) -> void:
	var a := 0.0
	while a < t:
		await m.get_tree().process_frame
		a += m.get_process_delta_time()


static func _views() -> Array:
	var f := FileAccess.open("res://_tasks/city_machi/views.json", FileAccess.READ)
	var out: Array = VIEWS.duplicate()
	if f != null:
		var p: Variant = JSON.parse_string(f.get_as_text())
		if p is Array:
			out = p
	return out


static func _match(nm: String, only: String) -> bool:
	for o: String in only.split(","):
		if nm.begins_with(o):
			return true
	return false


static func _eye(lv: Node, m: Node, place: Callable, cam: Camera3D, v: Array) -> void:
	var x := float(v[1])
	var z := float(v[2])
	var fy := float(lv.call("floor_at", x, z, 1.0e9 if float(v[3]) >= 1000.0 else (float(lv.call("ground", x, z)) + 1.5)))
	var y := fy + float(v[3]) if float(v[3]) < 1000.0 else float(v[3]) - 1000.0
	place.call(lv, Vector3(x, 0, z), atan2(-(float(v[4]) - x), -(float(v[5]) - z)), 0.0, 6.0, false)
	var pl: Node3D = m.get("player")
	pl.visible = false
	cam.global_position = Vector3(x, y, z)
	cam.rotation = Vector3(float(v[6]), atan2(-(float(v[4]) - x), -(float(v[5]) - z)), 0.0)
	cam.fov = float(v[7])


static func run(lv: Node, m: Node, place: Callable) -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--mc-test"):
		var t: GDScript = load("res://_tasks/city_machi/mc_test.gd")
		await t.call("run", lv, m)
		return
	if args.has("--cu-dump"):      # CU-01：整张图的地面 / 顶面高度导出给离线布置用（_tasks/city_up/cu_dump.gd）
		await (load("res://_tasks/city_up/cu_dump.gd") as GDScript).call("run", lv, m)
		return
	if args.has("--mc-key"):
		await (load("res://_tasks/city_machi/mc_key.gd") as GDScript).call("run", lv, m)
		return
	(m.get("cam") as Node).set("capture_mouse", false)
	for ch in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var src := m.get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.far = src.far
	cam.near = src.near
	cam.environment = src.environment
	cam.attributes = src.attributes
	cam.cull_mask = src.cull_mask
	cam.current = true
	var only := _arg("--only")
	for v: Array in _views():
		if only != "" and not _match(str(v[0]), only):
			continue
		_eye(lv, m, place, cam, v)
		await _secs(m, 1.0)
		await _cu_settle(lv, m)
		_eye(lv, m, place, cam, v)
		cam.current = true
		await _secs(m, 0.5)
		if args.has("--mc-perf"):
			await _perf(m, str(v[0]))
			continue
		await RenderingServer.frame_post_draw
		var img := m.get_viewport().get_texture().get_image()
		img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/mc%s_%s.jpg" % [_arg("--tag"), str(v[0])]), 0.9)
		print("[mc-shot] ", v[0])


## 等 CU-01 新区的分块流式加载跑完（最多 10 秒），截图不拍到半成品
static func _cu_settle(lv: Node, m: Node) -> void:
	var up: Variant = lv.get("up")
	if up == null:
		return
	var st: Variant = (up as Object).get("sites")
	if st == null:
		return
	for i in 100:
		var todo: Variant = (st as Object).get("_todo")
		if todo is Array and (todo as Array).is_empty() and i > 3:
			return
		await _secs(m, 0.1)


static func _perf(m: Node, nm: String) -> void:
	var ft := PackedFloat64Array()
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < 4000000:
		await m.get_tree().process_frame
		var now := Time.get_ticks_usec()
		ft.append(float(now - last) / 1000.0)
		last = now
	ft.sort()
	var vp := m.get_viewport().get_viewport_rid()
	print("[mc-perf] %s | p50 %.2f ms p95 %.2f p99 %.2f | 绘制 %d 图元 %d | 阴影绘制 %d 图元 %d" % [nm, ft[ft.size() / 2], ft[int(ft.size() * 0.95)], ft[int(ft.size() * 0.99)],
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
