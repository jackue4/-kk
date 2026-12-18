extends Node3D
# 候选模型同屏对比：--lu-dir=<glb 目录> --lu=编号:名字,编号:名字 --lu-out=<png> [--lu-cols=5] [--lu-anim=关键字] [--lu-yaw=度]
var A := {}
func _ready() -> void:
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--lu"):
			var p: PackedStringArray = s.trim_prefix("--").split("=", true, 1)
			A[p[0]] = p[1] if p.size() > 1 else "1"
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 1.0); env.environment.ambient_light_energy = 0.75
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-42, -35, 0); sun.light_energy = 1.25; sun.shadow_enabled = true; add_child(sun)
	var names: PackedStringArray = str(A.get("lu", "")).split(",", false)
	var cols := int(A.get("lu-cols", "5")); var cell := Vector2(4.6, 5.0)
	var rows := int(ceil(names.size() / float(cols)))
	for i in names.size():
		var q: PackedStringArray = names[i].split(":")
		var pos := Vector3((i % cols - (cols - 1) * 0.5) * cell.x, -(i / cols) * cell.y, 0)
		var gd := GLTFDocument.new(); var st := GLTFState.new()
		if gd.append_from_file(str(A["lu-dir"]) + "/" + q[0] + ".glb", st) != OK: continue
		var n := gd.generate_scene(st) as Node3D
		var piv := Node3D.new(); add_child(piv); piv.position = pos; piv.add_child(n)
		var ap: AnimationPlayer = null
		for c in n.find_children("*", "AnimationPlayer", true, false): ap = c
		if ap != null:
			var pick := ""
			for a in ap.get_animation_list():
				if pick == "" or str(a).contains(str(A.get("lu-anim", "100100"))): pick = a
			ap.play(pick); ap.seek(float(A.get("lu-t", "0.4")), true); ap.pause()
		await get_tree().process_frame
		var bb := AABB(); var first := true
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var sk: Skeleton3D = m.get_node_or_null(m.skeleton) as Skeleton3D
			if sk != null and m.skin != null:
				var arr: Array = m.mesh.surface_get_arrays(0)
				for s in m.mesh.get_surface_count():
					arr = m.mesh.surface_get_arrays(s)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
					var per := bs.size() / maxi(1, vs.size())
					for v in range(0, vs.size(), 7):
						var P := Vector3.ZERO
						for k in per:
							var w := ws[v * per + k]
							if w <= 0.0: continue
							var bi := bs[v * per + k]; var b := m.skin.get_bind_bone(bi)
							if b < 0: b = sk.find_bone(m.skin.get_bind_name(bi))
							if b >= 0: P += w * (sk.get_bone_global_pose(b) * m.skin.get_bind_pose(bi) * vs[v])
						P = piv.global_transform.affine_inverse() * sk.global_transform * P
						if first: bb = AABB(P, Vector3.ZERO); first = false
						else: bb = bb.expand(P)
			elif m.mesh != null:
				var b2 := piv.global_transform.affine_inverse() * m.global_transform * m.mesh.get_aabb()
				bb = b2 if first else bb.merge(b2); first = false
		var k := minf(3.9 / maxf(0.01, bb.size.y), 4.6 / maxf(0.01, maxf(bb.size.x, bb.size.z)))
		n.scale *= k; n.position = -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z) * k
		piv.rotation_degrees.y = float(A.get("lu-yaw", "28"))
		print("[lu] ", q, " aabb=", bb)
		var l := Label3D.new(); l.text = q[1] if q.size() > 1 else q[0]; l.font_size = 64; l.outline_size = 18; l.pixel_size = 0.0055
		l.modulate = Color.WHITE; l.outline_modulate = Color(0.1, 0.08, 0.2); l.position = pos + Vector3(0, -0.42, 1.0); add_child(l)
	var cam := Camera3D.new(); add_child(cam); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = rows * cell.y + 0.4; cam.position = Vector3(0, -(rows - 1) * 0.5 * cell.y + 1.95 + 3.0, 30); cam.look_at(Vector3(0, -(rows - 1) * 0.5 * cell.y + 1.95, 0)); cam.make_current()
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.save_jpg(str(A["lu-out"]), 0.92)
	print("[lu] saved ", A["lu-out"]); get_tree().quit()
