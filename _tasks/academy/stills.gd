extends SceneTree
## 给传送门拍「目的地」的照片（涩谷 / 金门大桥 / 斗法场 / 试剑台）：
## python -I _tasks/trailer/run_hidden.py . _shots/acs --resolution 900x900 -s res://_tasks/academy/stills.gd -- --ac-still=city
## 东京铁塔 / 纽约用它们自己的 --tt-shot / --ny-shot --xx-view。拍好的进 _tasks/academy/portal.py 裁成门里的图

const V := {
	"city": [["a", Vector3(26, 26, 62), Vector3(-12, 22, -40), 70.0], ["b", Vector3(60, 60, 70), Vector3(-20, 20, -40), 65.0], ["c", Vector3(-10, 8, 60), Vector3(0, 30, -60), 80.0],
			["d", Vector3(-60, 34, 40), Vector3(30, 20, -30), 70.0], ["e", Vector3(0, 12, 30), Vector3(60, 26, -60), 75.0]],
	"sfgate": [],
	"brawl": [["a", Vector3(0, 60, 150), Vector3(0, 10, 0), 60.0], ["b", Vector3(0, 14, 60), Vector3(0, 10, 0), 60.0]],
	"test": [["a", Vector3(0, 8, 24), Vector3(0, 4, 0), 65.0], ["b", Vector3(20, 20, 30), Vector3(0, 2, 0), 60.0]],
}


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var e := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame


func _run() -> void:
	var id := _arg("ac-still", "city")
	var m: Node = (load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene).instantiate()
	root.add_child(m)
	for i in 600:
		await _secs(0.1)
		if not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null and i > 14:
			break
	if id == "sfgate":
		(m.get("level_ui") as Object).set("mode", "solo")
		m.call("_enter_level", id)
	else:
		m.call("enter_from_sky", id)
	for i in 600:
		await _secs(0.1)
		if not bool(m.get("_switching")) and i > 10 and (m.get("level") != null or id == "test"):
			break
	await _secs(2.5)
	var lv: Node = m.get("level")
	if lv == null:
		lv = m
	var player: Node3D = m.get("player")
	print("[still] ", id, " lv ", lv, " player ", player.global_position)
	for c: Node in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	player.visible = false
	var fc := Camera3D.new()
	fc.far = 7000.0
	fc.near = 0.3
	m.add_child(fc)
	fc.make_current()
	var vs: Array = V[id]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--v="):
			var f := a.get_slice("=", 1).split_floats(",")
			vs = vs + [["v%d" % vs.size(), Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]), f[6]]]
	for v: Array in vs:
		fc.fov = float(v[3])
		fc.look_at_from_position(v[1], v[2])
		await _secs(1.2)
		fc.make_current()
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/acs_%s_%s.jpg" % [id, v[0]]), 0.92)
		print("[still] saved ", v[0])
	quit()
