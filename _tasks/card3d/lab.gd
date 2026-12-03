extends SceneTree
## 立体卡小样（scripts/inherit/card3d.gd）：暗底上摆一排卡，转几个角度各拍一张。
## 跑法：python -I _tasks/trailer/run_hidden.py . _shots/rv/card3d_lab --resolution 1600x900 -s res://_tasks/card3d/lab.gd -- [--tag=x] [--ids=a,b] [--one=id] [--lite] [--lock]
##   默认 = 五个品阶各一张；--one=id = 同一张卡摆四个角度（看纵深）；--lock = 未得的样子；--flat = 压平对照
## 图：_shots/preview/card3d_lab<tag>_<n>.jpg。不读写存档。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Card3D := preload("res://scripts/inherit/card3d.gd")


func _initialize() -> void:
	_run.call_deferred()


## 查「一闪一闪」（--flick=id --px=卡在屏幕上多宽 --dir=帧存哪）：一张卡照游戏里待机那样轻轻摆，连拍 48 帧无损图，
## 交给 _tasks/card3d/flick_check.py 逐像素看「相邻三帧的二阶差」——平滑的运动二阶差很小，闪烁（抢深度 / 细纹走样 / 亮点乱跳）会很大。
func _flick(cid: String, px: float, out_dir: String, lite: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.028, 0.06)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0, 6.6)
	root.add_child(cam)
	cam.current = true
	root.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_4X
	var face := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	var sc := px / (float(root.size.y) / (2.0 * 6.6 * tan(deg_to_rad(15.0))))
	var c: Node3D = Card3D.new()
	root.add_child(c)
	c.call("setup", lite, px < 160.0)
	c.call("set_card", cid, false)
	c.call("set_state", true, 2, true, 3)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var tt := 0.0
	for f in 90 + 48:
		tt += 1.0 / 60.0
		c.basis = (Basis(Vector3.UP, sin(tt * 0.9) * 0.07) * Basis(Vector3.RIGHT, cos(tt * 0.7) * 0.04) * face).scaled(Vector3(sc, sc, sc))
		c.position = Vector3(0.0, sin(tt * 1.3) * 0.02, 0.0)
		c.call("tick", 1.0 / 60.0, cam.global_position)
		await process_frame
		if f >= 90:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var w := int(px * 1.5)
			var h := int(px * 2.1)
			var crop := img.get_region(Rect2i((img.get_width() - w) / 2, (img.get_height() - h) / 2, w, h))
			crop.save_png(out_dir.path_join("f_%02d.png" % (f - 90)))
	print("[lab] flick frames -> ", out_dir)


func _run() -> void:
	var tag := ""
	var ids: Array = []
	var one := ""
	var lite := false
	var lock := false
	var flat := false
	var flick := ""
	var flick_px := 300.0
	var flick_dir := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--ids="):
			ids = Array(a.substr(6).split(","))
		elif a.begins_with("--one="):
			one = a.substr(6)
		elif a == "--lite":
			lite = true
		elif a == "--lock":
			lock = true
		elif a == "--flat":
			flat = true
		elif a.begins_with("--flick="):
			flick = a.substr(8)
		elif a.begins_with("--px="):
			flick_px = float(a.substr(5))
		elif a.begins_with("--dir="):
			flick_dir = a.substr(6)
	if flick != "":
		await _flick(flick, flick_px, flick_dir, lite)
		quit(0)
		return
	if ids.is_empty():
		for t in 5:
			var l: Array = Defs.ids_by_tier(t)
			ids.append("hualong" if t == 4 else str(l[0]))
	if one != "":
		ids = [one, one, one, one]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.028, 0.06)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0, 6.6)
	root.add_child(cam)
	cam.current = true
	root.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_4X
	var face := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	var n := ids.size()
	var sc := 1.02 if n >= 5 else 1.3
	var gap := 1.17 if n >= 5 else 1.52
	var cards: Array = []
	for i in n:
		var c: Node3D = Card3D.new()
		root.add_child(c)
		c.call("setup", lite)
		c.call("set_card", str(ids[i]), false)
		c.call("set_state", not lock, (i + 2) % 5, i % 2 == 0, i * 2 + 1)
		c.position = Vector3((float(i) - float(n - 1) * 0.5) * gap, 0.0, 0.0)
		c.scale = Vector3(sc, sc, sc)
		c.basis = face.scaled(Vector3(sc, sc, sc))
		if flat:
			c.set("pop", 0.0)
		cards.append(c)
	# 一组姿态：[绕竖轴, 绕横轴]；--one 时四张各错开一点
	var poses := [Vector2(0.0, 0.0), Vector2(0.45, 0.08), Vector2(-0.45, -0.1), Vector2(0.2, 0.36), Vector2(0.95, 0.0), Vector2(-0.25, -0.3)]
	var dir := ProjectSettings.globalize_path("res://_shots/preview")
	for pi in poses.size():
		var ps: Vector2 = poses[pi]
		for i in n:
			var c: Node3D = cards[i]
			var yaw := ps.x
			var pit := ps.y
			if one != "":
				yaw = [-0.62, -0.22, 0.22, 0.62][i] * (1.0 if pi % 2 == 0 else -1.0) + ps.x * 0.4
				pit = ps.y
			c.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pit) * face).scaled(Vector3(sc, sc, sc))
		for f in 30:
			await process_frame
			for c: Node3D in cards:
				c.call("tick", 1.0 / 60.0, cam.global_position)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := dir.path_join("card3d_lab%s_%d.jpg" % [tag, pi + 1])
		img.save_jpg(path, 0.93)
		print("[lab] saved ", path)
	quit(0)
