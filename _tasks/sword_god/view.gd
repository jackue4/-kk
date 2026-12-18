extends Node3D
## 看剑主的姿势 / 招式（不进关卡，几秒出图）。-- --v=poses [--only=a,b] | --v=clip:<名>[:剑] [--n=12] | --v=swords | --v=face
## 出图：_shots/preview/sgv_<tag>.jpg（一张联系表）
const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const Moves := preload("res://scripts/sword_god/sg_moves.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
var cam := Camera3D.new()
var rig: Node3D
var arg := {}

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if a.contains("=") else "1"
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.60, 0.66, 0.78)
	we.environment = e
	add_child(we)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.50, 0.53, 0.62)
	g.material_override = gm
	add_child(g)
	add_child(cam)
	cam.fov = 32.0
	cam.make_current()
	Nv.setup(self, false, Rig.PALS["thunder"])
	rig = Rig.new()
	add_child(rig)
	rig.setup(false, 1.0)
	_run.call_deferred()

func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func _look(eye: Vector3, at: Vector3) -> void:
	cam.position = eye
	cam.look_at(at)

func _settle(n: int) -> void:
	for i in n:
		rig.tick(1.0 / 60.0)

func _sheet(ims: Array, cols: int, cw: int, nm: String) -> void:
	var ch := int(float(cw) * float((ims[0] as Image).get_height()) / float((ims[0] as Image).get_width()))
	var rows := int(ceilf(float(ims.size()) / float(cols)))
	var s := Image.create(cw * cols, ch * rows, false, Image.FORMAT_RGB8)
	for i in ims.size():
		var im: Image = ims[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
		s.blit_rect(im, Rect2i(0, 0, cw, ch), Vector2i((i % cols) * cw, (i / cols) * ch))
	s.save_jpg("res://_shots/preview/sgv_%s.jpg" % nm, 0.9)
	print("[sg] 出图 sgv_%s.jpg" % nm)

func _run() -> void:
	await get_tree().process_frame
	var v := str(arg.get("v", "poses"))
	var tag := str(arg.get("tag", v.replace(":", "_")))
	var ims: Array = []
	var eye := Vector3(1.9, 1.7, -5.6)
	if arg.has("eye"):
		var f := str(arg["eye"]).split_floats(",")
		eye = Vector3(f[0], f[1], f[2])
	if v == "poses":
		Moves.pose("idle_none")
		var ks: Array = Moves._poses.keys()
		if arg.has("only"):
			ks = Array(str(arg["only"]).split(","))
		for k: String in ks:
			var sw := "thunder"
			if k.begins_with("idle_"):
				sw = k.trim_prefix("idle_")
			elif k[0] == "s" and k[1] == "_" or k == "drag":
				sw = "mountain"
			rig.set_sword(sw)
			rig.clip = {}
			rig.set_stance(k, true)
			_settle(40)
			_look(eye, Vector3(0, 1.25, 0))
			ims.append(await _grab())
		print("[sg] ", ks)
		_sheet(ims, 6, 400, tag)
	elif v.begins_with("clip:"):
		var nm := v.get_slice(":", 1)
		if not Moves.clip_names().has(nm):
			print("[sg] ERROR 没有这一招 ", nm, "：", Moves.clip_names())
			get_tree().quit()
			return
		var sw := v.get_slice(":", 2) if v.count(":") > 1 else "thunder"
		rig.set_sword(sw)
		rig.set_stance("idle_" + sw, true)
		_settle(40)
		_look(eye * float(str(arg.get("far", "1.25"))), Vector3(0, 1.3, -0.3))
		rig.play(nm)
		var n := int(str(arg.get("n", "15")))
		var c: Dictionary = Moves.clip(nm)
		var t0 := float(str(arg.get("from", "0")))
		var t1 := float(str(arg.get("to", str(minf(float(c["len"]), 6.0)))))
		rig.tick(t0)
		for i in n:
			ims.append(await _grab())
			for j in 4:
				rig.tick((t1 - t0) / float(n) / 4.0)
		_sheet(ims, 5, 480, tag)
	elif v == "face":
		rig.set_sword(str(arg.get("sword", "thunder")))
		rig.set_stance("idle_" + str(arg.get("sword", "thunder")), true)
		_settle(60)
		for q: Array in [[Vector3(0.5, 1.8, -2.2), Vector3(0, 1.75, 0)], [Vector3(-1.6, 1.4, -4.2), Vector3(0, 1.2, 0)], [Vector3(-2.2, 1.9, 4.6), Vector3(0, 1.2, 0)], [Vector3(4.6, 1.4, -1.0), Vector3(0, 1.2, 0)]]:
			_look(q[0], q[1])
			ims.append(await _grab())
		_sheet(ims, 2, 900, tag)
	get_tree().quit()
