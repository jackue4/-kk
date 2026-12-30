extends SceneTree
## 学院大厅单独看图：python -I _tasks/trailer/run_hidden.py . _shots/acv --resolution 1280x720 -s res://_tasks/academy/view.gd -- --tag=名 --hours=10,19 --views=spawn,air
var _cam: Camera3D

const VIEWS := {
	"spawn": [[0.0, 5.2, 77.0], [0.0, 6.5, 0.0]],
	"stairs": [[-1.0, 4.6, 45.0], [0.5, 2.0, 56.0]],
	"stairs2": [[-1.0, 6.5, -55.0], [0.5, 4.4, -68.0]],
	"map": [[0.0, 290.0, -20.0], [0.0, 0.0, -32.0]],
	"air": [[0.0, 85.0, 160.0], [0.0, 2.0, -25.0]],
	"top": [[0.0, 150.0, 40.0], [0.0, 0.0, -18.0]],
	"plaza": [[0.0, 3.5, 30.0], [0.0, 12.0, -60.0]],
	"gates": [[0.0, 5.0, 8.0], [0.0, 8.0, -72.0]],
	"gatew": [[-8.0, 5.0, 2.0], [-30.0, 5.5, -22.0]],
	"gatee": [[8.0, 5.0, 2.0], [30.0, 5.5, -22.0]],
	"west": [[-42.0, 4.0, 38.0], [-72.0, 8.0, 20.0]],
	"east": [[42.0, 4.0, 38.0], [72.0, 8.0, 20.0]],
	"hall": [[0.0, 6.0, -84.0], [0.0, 22.0, -128.0]],
	"tower": [[-34.0, 18.0, -30.0], [0.0, 38.0, -77.0]],
	"arena": [[-62.0, 6.0, -14.0], [-150.0, 14.0, -28.0]],
	"pond": [[-38.0, 5.0, 58.0], [-57.0, 1.5, 50.0]],
	"garden": [[41.0, 5.0, 41.0], [68.0, 1.6, 57.0]],
	"arena_in": [[-180.0, 5.0, -24.0], [-130.0, 12.0, -28.0]],
	"arena_e": [[84.0, 4.5, -18.0], [150.0, 16.0, -28.0]],
	"back": [[0.0, 5.0, 44.0], [0.0, 7.0, 78.0]],
	"under": [[-150.0, -10.0, 120.0], [0.0, -10.0, -10.0]],
}


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var web := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var C: GDScript = load("res://scripts/academy/ac_campus.gd")
	var D: GDScript = load("res://scripts/academy/ac_daynight.gd")
	var root3 := Node3D.new()
	root.add_child(root3)
	var c: Node3D = C.new()
	root3.add_child(c)
	var t0 := Time.get_ticks_msec()
	c.call("setup", web)
	print("[view] campus setup ms ", Time.get_ticks_msec() - t0)
	if ResourceLoader.exists("res://scripts/academy/ac_deco.gd"):
		var dc: Node3D = (load("res://scripts/academy/ac_deco.gd") as GDScript).new()
		c.add_child(dc)
		dc.call("setup", c, web)
	if ResourceLoader.exists("res://scripts/academy/ac_arena_ring.gd"):
		var rg: Node3D = (load("res://scripts/academy/ac_arena_ring.gd") as GDScript).new()
		root3.add_child(rg)
		rg.call("setup", c, web)
	var d: Node3D = D.new()
	root3.add_child(d)
	d.call("setup", web, c)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_cam = Camera3D.new()
	_cam.far = 6000.0
	_cam.fov = 65.0
	root3.add_child(_cam)
	_cam.make_current()
	var mt: Node3D = null
	if ResourceLoader.exists("res://scripts/academy/ac_meteors.gd") and _arg("meteor", "") != "":
		mt = (load("res://scripts/academy/ac_meteors.gd") as GDScript).new()
		mt.set("daynight", d)
		root3.add_child(mt)
	for i in 20:
		await process_frame
	var tag := _arg("tag", "a")
	for hs: String in _arg("hours", "10").split(","):
		d.set("fixed_hour", float(hs))
		d.call("apply_now")
		for vn: String in _arg("views", "spawn,air").split(","):
			var v: Array = VIEWS.get(vn, [])
			if vn.begins_with("g") and vn.length() == 2:
				var g: Dictionary = (c.get("gates") as Array)[int(vn.substr(1))]
				var yaw := float(g["yaw"])
				var p := Vector3(float(g["x"]), 0.0, float(g["z"]))
				_cam.look_at_from_position(p + Vector3(sin(yaw), 0, cos(yaw)) * 21.0 + Vector3(0, 4.5, 0), p + Vector3(0, 7.2, 0))
			else:
				_cam.look_at_from_position(Vector3(v[0][0], v[0][1], v[0][2]), Vector3(v[1][0], v[1][1], v[1][2]))
			if mt != null:
				mt.call("demo", _cam)
			for i in 8:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			var fn := "res://_shots/preview/ac_%s_%s_%s.jpg" % [tag, vn, hs]
			im.save_jpg(ProjectSettings.globalize_path(fn), 0.9)
			print("[view] ", fn, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
