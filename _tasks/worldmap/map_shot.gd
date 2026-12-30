extends "res://_tasks/worldmap/map_enter.gd"
## 小地图和世界地图拍照：局内 → 打开（揭开动画三帧）→ 演完 → 缩到最小 → 放大 + 选中 → 关掉。
## 用法：python _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/worldmap/map_shot.gd -- --max-lv --at=city --tag=名 [--touch] [--web-fonts] [--walk]
## 图在 _shots/preview/map_<名>_*.jpg。--walk = 先飞一圈，开出一大片再打开地图

const Marks := preload("res://scripts/worldmap/map_markers.gd")

func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	var p := "res://_shots/preview/map_%s_%s.jpg" % [_arg("--tag", _id), what]
	root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path(p), 0.88)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await _secs(3.0)
	var h: Node = _mm.get("host")
	print("[map] 关卡 %s 底图 %s，载入 %.1f 毫秒（最长一步 %.1f），探索 %s，切片 %d" % [h.get("level_id"), h.get("sheet").ready, float(h.get("load_us")) / 1000.0, float(h.get("load_max")) / 1000.0, h.get("explore").on, h.get("sheet").tiles.size()])
	await _snap("hud")
	var p0 := _player().global_position
	if OS.get_cmdline_user_args().has("--walk"):
		for i in 40:
			_put(p0 + Vector3(float(i) * 36.0, 120.0, sin(float(i) * 0.3) * 260.0))
			await _secs(0.1)
			h.get("explore").tick(Vector2(_player().global_position.x, _player().global_position.z), 0.1)
		_put(p0)
		await _secs(1.0)
	Marks.add("demo:shop", "shop", p0 + Vector3(70, 0, -40), {"name": "补给店", "action": "进店", "on_tap": func(_i: String) -> void: print("[map] 点了进店")})
	Marks.add("demo:quest", "quest", p0 + Vector3(-160, 0, 120), {"name": "去车站找同学"})
	Marks.add("demo:tp", "teleport", p0 + Vector3(30, 0, 130), {"name": "车站传送点"})
	h.call("open_world")
	for i in 3:
		await _secs(0.42)
		await _snap("open%d" % i)
	await _secs(3.0)
	var pg: Node = h.get("page")
	await _snap("done")
	pg.call("_do", "out")
	for i in 6:
		pg.call("_do", "out")
	await _secs(0.8)
	await _snap("far")
	pg.call("_do", "me")
	await _secs(0.6)
	pg.call("_do", "in")
	pg.call("_do", "in")
	await _secs(0.8)
	pg.call("_select", Marks.find("demo:shop"))
	await _secs(0.3)
	await _snap("near")
	pg.call("shut")
	await _secs(0.6)
	Marks.track("demo:quest")
	await _secs(0.3)
	await _snap("back")
	print("[map] 拍完")
	quit(0)
