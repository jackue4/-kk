extends "res://_tasks/worldmap/map_enter.gd"
## 小地图和世界地图每帧花多少：进一关，站着、转镜头、飞，再打开世界地图放着、拖、缩放，各量几秒。
## 用法（隐藏窗口）：python _tasks/trailer/run_hidden.py . <日志> [--rendering-method gl_compatibility] -s res://_tasks/worldmap/map_cost.gd -- --max-lv --at=city [--touch]
## 打印 MAPCOST 开头的行：脚本每帧微秒（小地图 + 地图数据）、标记层一秒重画几次、每帧界面绘制调用。

const SECS := 3.0

var _mode := ""
var _t := 0.0
var _p0 := Vector3.ZERO


func _run() -> void:
	await _secs(4.0)
	process_frame.connect(_drive)
	_p0 = (_m.get("player") as Node3D).global_position
	for md: String in ["still", "turn", "fly"]:
		_mode = md
		_t = 0.0
		await _secs(1.0)
		var h: Variant = _mm.get("host")
		var u0 := int(_mm.get("pf14e_us")) + (int(h.get("us")) if is_instance_valid(h) else 0)
		var d0 := int(_mm.get("pf14e_draws"))
		var f0 := Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		var dc := 0
		while Time.get_ticks_usec() - t0 < int(SECS * 1.0e6):
			await process_frame
			dc += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var n := maxi(Engine.get_process_frames() - f0, 1)
		var secs := float(Time.get_ticks_usec() - t0) / 1.0e6
		var us := int(_mm.get("pf14e_us")) + (int(h.get("us")) if is_instance_valid(h) else 0) - u0
		print("MAPCOST %s %s：%.1f 微秒/帧，重画 %.1f 次/秒，界面绘制 %.1f 次/帧，%.0f 帧/秒" % [_id, md, float(us) / float(n),
				float(int(_mm.get("pf14e_draws")) - d0) / secs, float(dc) / float(n), float(n) / secs])
	_mode = "still"
	# 界面绘制里小地图和扫描键各占几次：藏起来再数一遍
	var raid: Variant = (_m.get("level") as Node).get("raid")
	var bt: Variant = raid.get("hud").get("_scan_btn") if raid is Object and is_instance_valid(raid) else null
	var with := await _draws()
	(_mm as CanvasItem).modulate.a = 0.0
	(_mm as CanvasItem).visible = false
	var without := await _draws()
	print("MAPCOST %s 界面绘制：全部 %.1f，去掉小地图 %.1f（扫描键另算 %s）" % [_id, with, without, "有" if bt is Control else "没有"])
	(_mm as CanvasItem).visible = true
	(_mm as CanvasItem).modulate.a = 1.0
	_mode = ""
	await _world()
	quit(0)


func _draws() -> float:
	var n := 0
	for i in 40:
		await process_frame
		n += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return float(n) / 40.0


## 世界地图：先走一大圈把图开出来，标记也多放一些，再量
func _world() -> void:
	var h: Node = _mm.get("host")
	print("MAPCOST %s 载入：共 %.1f 毫秒，最长一步 %.1f 毫秒" % [_id, float(h.get("load_us")) / 1000.0, float(h.get("load_max")) / 1000.0])
	var r: Rect2 = h.get("sheet").rect
	var ex: RefCounted = h.get("explore")
	for y in 24:
		for x in 24:
			ex.call("tick", r.position + r.size * Vector2(float(x) + 0.5, float(y) + 0.5) / 24.0, 1.0)
	var t0 := Time.get_ticks_usec()
	h.call("open_world")
	var t1 := Time.get_ticks_usec()
	var pg: Node = h.get("page")
	print("MAPCOST %s 打开世界地图：%.1f 毫秒（全图都是新开的）" % [_id, float(t1 - t0) / 1000.0])
	for md: String in ["map_wave", "map_idle", "map_drag", "map_zoom"]:
		if md == "map_idle":
			while float(pg.get("_wave")) < 1.0:
				await process_frame
			pg.call("_do", "me")
			await _secs(0.8)
		if md == "map_drag":
			pg.call("_touch", 0, Vector2(800, 450), true)
		var u0 := int(pg.get("us"))
		var f0 := Engine.get_process_frames()
		var a0 := Time.get_ticks_usec()
		var dc := 0
		var worst := 0
		var last := a0
		while Time.get_ticks_usec() - a0 < int((1.4 if md == "map_wave" else SECS) * 1.0e6):
			var t := float(Time.get_ticks_usec() - a0) / 1.0e6
			if md == "map_drag":
				pg.call("_slide", 0, Vector2(800, 450) + Vector2(sin(t * 2.4) * 600.0, cos(t * 1.7) * 300.0), Vector2.ZERO)
			elif md == "map_zoom":
				pg.set("_zoom_to", lerpf(float(pg.get("_zoom_min")), 3.0, 0.5 + 0.5 * sin(t * 2.0)))
			await process_frame
			var now := Time.get_ticks_usec()
			worst = maxi(worst, now - last)
			last = now
			dc += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		if md == "map_drag":
			pg.call("_touch", 0, Vector2(800, 450), false)
		var n := maxi(Engine.get_process_frames() - f0, 1)
		print("MAPCOST %s %s：%.1f 微秒/帧，界面绘制 %.1f 次/帧，%.0f 帧/秒，最长一帧 %.1f 毫秒" % [_id, md, float(int(pg.get("us")) - u0) / float(n), float(dc) / float(n),
				float(n) / (float(Time.get_ticks_usec() - a0) / 1.0e6), float(worst) / 1000.0])
	var bytes := 0
	for q: Dictionary in h.get("sheet").tiles:
		var im := (q["tex"] as Texture2D).get_image()
		bytes += im.get_data_size()
	print("MAPCOST %s 底图显存：%.2f MB（%d 片，%s）" % [_id, float(bytes) / 1048576.0, h.get("sheet").tiles.size(), "Basis 转码后" ])
	pg.call("shut")


func _drive() -> void:
	if not is_instance_valid(_m) or _mode == "":
		return
	if paused:
		paused = false
	_t += root.get_process_delta_time()
	if _mode == "turn":
		_m.get("cam").set("yaw", _t * 1.5)
	elif _mode == "fly":
		_m.get("cam").set("yaw", -PI * 0.5)
		var pl := _m.get("player") as Node3D
		pl.global_position = _p0 + Vector3(60.0 * _t, 80.0, 0.0)
		if "velocity" in pl:
			pl.set("velocity", Vector3.ZERO)
