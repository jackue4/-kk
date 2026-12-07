extends SceneTree
## 老五阶卡面「一个像素都不该变」的对照（2026-12-07 加帝阶时用）：凡 → 神五阶的 2D 卡（inherit_card）和立体卡（card3d）各摆一排，
## 把会随真实时间走的量全钉死（随机种子固定、2D 卡停掉 _process 直接给 t / tilt、立体卡按固定步长 tick），存无损 PNG。
## 在改动前的工程（HEAD 快照）和工作区各跑一遍，用 imgdiff.py 逐像素比。
## 跑法：python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py <日志> --raw --res=1600x900 [--gl] -- [--path <快照>] -s res://_tasks/inherit/leishen_zeus/tier_ui/card_cmp.gd -- --dir=<存图的绝对目录> [--apex]
##   --apex = 多摆一张帝阶（只在工作区有意义，不参与对照）

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const Card3D := preload("res://scripts/inherit/card3d.gd")

const IDS := ["tayun_bu", "lihuo_hulu", "xuanbing_pozhenqiang", "jiuxiao_yinlei", "hualong"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ""
	var apex := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
		elif a == "--apex":
			apex = true
	if dir == "":
		push_error("要带 --dir=<绝对目录>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	seed(20261207)
	var ids: Array = IDS.duplicate()
	if apex and Defs.has("leishen_zeus"):
		ids.append("leishen_zeus")
	# ---------- 2D 卡 ----------
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.075, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var vs: Vector2 = root.get_visible_rect().size
	var n := ids.size()
	var w := minf(vs.x / (float(n) + 1.2), 230.0)
	var cards: Array = []
	for row in 2:
		for i in n:
			var c: Control = Card.new()
			c.size = Vector2(w, w * 1.5)
			layer.add_child(c)
			c.position = Vector2(vs.x * (float(i) + 0.5) / float(n) - w * 0.5, vs.y * (0.26 + 0.48 * float(row)) - w * 0.75)
			c.call("set_card", str(ids[i]), false)
			if row == 0:
				c.set("aw", 1 + i % 4)
				c.set("is_new", i % 2 == 0)
				c.set("equipped", i == 4)
				c.set("perfect", i == 3)
				c.set("cnt", i)
				c.set("hd", true)
			else:
				c.set("locked", i % 2 == 0)
				c.set("aw", 4 if i % 2 == 1 else 0)
				c.set("glow", 0.5 if i == 3 else 0.0)
			c.call("_push_static")
			c.queue_redraw()
			cards.append(c)
	for _f in 6:
		await process_frame
	var k := 0
	for tt: float in [3.7, 11.2, 20.45]:
		for j in cards.size():
			var c: Control = cards[j]
			c.set_process(false)
			var m := c.material as ShaderMaterial
			if m == null:
				m = c.get("_mat") as ShaderMaterial
			m.set_shader_parameter("t", tt + float(j) * 0.37)
			m.set_shader_parameter("tilt", Vector2(0.0, 0.0) if k == 0 else Vector2(0.22 * (1.0 if j % 2 == 0 else -1.0), -0.1 + 0.05 * float(j % 3)))
			m.set_shader_parameter("flip", 0.0)
			m.set_shader_parameter("lift", 0.0)
			m.set_shader_parameter("zoom", Vector2.ONE)
			m.set_shader_parameter("dim", 0.0)
			m.set_shader_parameter("glow", float(c.get("glow")))
			m.set_shader_parameter("sheen", 0.6 if k == 2 else 0.0)
			m.set_shader_parameter("fx", 1.0)
			m.set_shader_parameter("shadow_a", 1.0)
		for _f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(dir.path_join("c2d_%d.png" % k))
		print("[lab] saved c2d_%d" % k)
		k += 1
	layer.queue_free()
	await process_frame
	# ---------- 立体卡 ----------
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
	root.msaa_3d = Viewport.MSAA_4X
	var face := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	var sc := 1.02 if n <= 5 else 0.86
	var gap := 1.17 if n <= 5 else 0.99
	var c3: Array = []
	for i in n:
		var c: Node3D = Card3D.new()
		root.add_child(c)
		c.call("setup", false)
		c.call("set_card", str(ids[i]), false)
		c.call("set_state", true, (i + 2) % 5, i % 2 == 0, i * 2 + 1)
		c.position = Vector3((float(i) - float(n - 1) * 0.5) * gap, 0.0, 0.0)
		c.basis = face.scaled(Vector3(sc, sc, sc))
		c3.append(c)
	var poses := [Vector2(0.0, 0.0), Vector2(0.45, 0.08), Vector2(-0.45, -0.1), Vector2(0.2, 0.36)]
	for pi in poses.size():
		var ps: Vector2 = poses[pi]
		if pi == 3:      # 最后一组：未得的样子
			for i in n:
				(c3[i] as Node3D).call("set_state", false, 0, false, 0)
		for i in n:
			(c3[i] as Node3D).basis = (Basis(Vector3.UP, ps.x) * Basis(Vector3.RIGHT, ps.y) * face).scaled(Vector3(sc, sc, sc))
		for _f in 30:
			await process_frame
			for c: Node3D in c3:
				c.call("tick", 1.0 / 60.0, cam.global_position)
		await RenderingServer.frame_post_draw
		var img2 := root.get_texture().get_image()
		img2.convert(Image.FORMAT_RGB8)
		img2.save_png(dir.path_join("c3d_%d.png" % pi))
		print("[lab] saved c3d_%d" % pi)
	quit(0)
