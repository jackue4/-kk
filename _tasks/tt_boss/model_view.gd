extends SceneTree
## TB-01 烛龙 Boss · 模型定妆：把 assets/tt_boss/fire_dragon.glb 的 6 段动画各取 4 帧排成表拍下来，另拍四个方向的待机；
## 打印骨骼表（骨架空间的静止位置）和待机姿势的包围盒，给挂点 / 程序动作定方向用。
## 用法：python -I _tasks/trailer/run_hidden.py . _shots/ttb_view -s res://_tasks/tt_boss/model_view.gd
## 输出：_shots/preview/ttb_model_*.jpg

const PATH := "res://content/map_tokyo_tower/models/tt_boss/fire_dragon.glb"


func _initialize() -> void:
	_run.call_deferred()


func _place(world: Node3D, at: Vector3, yaw: float, clip: String, t: float) -> Node3D:
	var slot := Node3D.new()
	world.add_child(slot)
	slot.position = at
	slot.rotation.y = yaw
	var root := (load(PATH) as PackedScene).instantiate() as Node3D
	slot.add_child(root)
	var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	if clip != "":
		ap.play(clip, 0.0, 0.0)
		ap.seek(t, true)
	return root


func _shot(tag: String) -> void:
	for _i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.resize(1600, int(1600.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("res://_shots/preview/%s.jpg" % tag, 0.88)
	print("[shot] ", tag)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	root.get_window().size = Vector2i(1600, 900)
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.42, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.86, 0.92)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 2.6, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35.0
	world.add_child(cam)
	cam.make_current()

	# ---- 骨骼表 / 包围盒 ----
	var probe := _place(world, Vector3(0, -1000, 0), 0.0, "", 0.0)
	print("[tree]")
	_dump(probe, 0)
	var sk: Skeleton3D = probe.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = probe.find_children("*", "AnimationPlayer", true, false)[0]
	var clips := ap.get_animation_list()
	print("[clips] ", clips)
	for c: String in clips:
		print("   ", c, " len=", ap.get_animation(c).length, " loop=", ap.get_animation(c).loop_mode)
	var idle := ""
	for c: String in clips:
		if c.ends_with("100100"):
			idle = c
	ap.play(idle, 0.0, 0.0)
	ap.seek(0.0, true)
	await process_frame
	sk.force_update_all_bone_transforms()
	var to_root := probe.global_transform.affine_inverse() * sk.global_transform
	print("[skeleton] bones=", sk.get_bone_count(), " skel->root basis scale=", to_root.basis.get_scale(), " origin=", to_root.origin)
	for i in sk.get_bone_count():
		var rest := to_root * sk.get_bone_global_rest(i)
		var pose := to_root * sk.get_bone_global_pose(i)
		print("   [%2d] %-22s parent=%2d rest=%s idle=%s" % [i, sk.get_bone_name(i), sk.get_bone_parent(i), rest.origin.snapped(Vector3.ONE * 0.01), pose.origin.snapped(Vector3.ONE * 0.01)])
	for mi: MeshInstance3D in probe.find_children("*", "MeshInstance3D", true, false):
		var bb := mi.get_aabb()
		var baked := mi.bake_mesh_from_current_skeleton_pose()
		if baked != null and baked.get_surface_count() > 0:
			bb = baked.get_aabb()
		bb = (probe.global_transform.affine_inverse() * mi.global_transform) * bb
		print("[aabb idle] ", mi.name, " pos=", bb.position.snapped(Vector3.ONE * 0.01), " size=", bb.size.snapped(Vector3.ONE * 0.01), " surfaces=", mi.mesh.get_surface_count())
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			print("   mat ", s, " ", m, " ", (m as BaseMaterial3D).albedo_texture if m is BaseMaterial3D else null, " transp=", (m as BaseMaterial3D).transparency if m is BaseMaterial3D else -1, " cull=", (m as BaseMaterial3D).cull_mode if m is BaseMaterial3D else -1)
	probe.queue_free()

	# ---- 四个方向的待机（模型朝 -Z？脚前放红块）----
	var holder := Node3D.new()
	world.add_child(holder)
	var names := ["front(-Z 看过来)", "left", "back", "top"]
	for k in 4:
		var r := _place(holder, Vector3((float(k) - 1.5) * 7.0, 0, 0), [0.0, PI * 0.5, PI, 0.0][k], idle, 0.3)
		if k == 3:
			(r.get_parent() as Node3D).rotation = Vector3(PI * 0.5, 0, 0)
			(r.get_parent() as Node3D).position.y = 2.0
		var mk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.3, 0.3)
		mk.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(1, 0, 0)
		mk.material_override = mm
		r.add_child(mk)
		mk.position = Vector3(0, 0.15, -3.0)
		var lb := Label3D.new()
		lb.text = names[k]
		lb.font_size = 96
		lb.position = Vector3((float(k) - 1.5) * 7.0, 5.2, 0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		holder.add_child(lb)
	cam.position = Vector3(0, 4.0, -26.0)
	cam.look_at(Vector3(0, 2.0, 0))
	await _shot("ttb_model_views")
	holder.queue_free()
	await process_frame

	# ---- 每段动画：数值 + 8 帧（侧前方看）----
	var pr2 := _place(world, Vector3(0, -1000, 0), 0.0, "", 0.0)
	var sk2: Skeleton3D = pr2.find_children("*", "Skeleton3D", true, false)[0]
	var ap2: AnimationPlayer = pr2.find_children("*", "AnimationPlayer", true, false)[0]
	var tr2 := pr2.global_transform.affine_inverse() * sk2.global_transform
	for c: String in clips:
		var ln := ap2.get_animation(c).length
		print("[anim] ", c, " len=%.2f tracks=%d" % [ln, ap2.get_animation(c).get_track_count()])
		for k in 9:
			var t := ln * float(k) / 8.0
			ap2.play(c, 0.0, 0.0)
			ap2.seek(minf(t, ln - 0.001), true)
			sk2.force_update_all_bone_transforms()
			var pel := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bip01 Pelvis")))
			var head := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bip01 Head"))).origin
			var tail := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bone043"))).origin
			var jaw := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Mouth_bone"))).origin
			var wl := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bone063"))).origin
			var wr := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bone060"))).origin
			var fl := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bip01 L Toe0"))).origin
			var fr := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bip01 R Toe0"))).origin
			var hl := (tr2 * sk2.get_bone_global_pose(sk2.find_bone("Bip01 L Finger0"))).origin
			var d := head - tail
			print("   t=%.2f pelvis=%s yaw(tail->head)=%.0f° pitch=%.0f° head=%s jawgap=%.2f wingL=%s wingR=%s toeL.y=%.2f toeR.y=%.2f handL.y=%.2f" % [t, pel.origin.snapped(Vector3.ONE * 0.01),
				rad_to_deg(atan2(-d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())), head.snapped(Vector3.ONE * 0.01), head.distance_to(jaw),
				wl.snapped(Vector3.ONE * 0.01), wr.snapped(Vector3.ONE * 0.01), fl.y, fr.y, hl.y])
	pr2.queue_free()
	root.get_window().size = Vector2i(1920, 1080)
	var page := 0
	for c: String in clips:
		holder = Node3D.new()
		world.add_child(holder)
		var a2: Animation = (load(PATH) as PackedScene).instantiate().find_children("*", "AnimationPlayer", true, false)[0].get_animation(c)
		var ln := a2.length
		for k in 8:
			var t := minf(ln * float(k) / 7.0, ln - 0.001)
			var col := k % 4
			var row := k / 4
			# 屏幕右 = 世界 -X：第 0 帧放左上
			_place(holder, Vector3(-(float(col) - 1.5) * 7.4, -float(row) * 5.6 + 2.6, 0), -0.9, c, t)
			var lb := Label3D.new()
			lb.text = "%s  t=%.2f" % [c, t]
			lb.font_size = 56
			lb.position = Vector3(-(float(col) - 1.5) * 7.4, -float(row) * 5.6 + 2.6 + 4.4, 0)
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			holder.add_child(lb)
		cam.position = Vector3(0, 2.2, -27.0)
		cam.look_at(Vector3(0, 1.9, 0))
		await _shot("ttb_model_anim%d" % page)
		holder.queue_free()
		await process_frame
		page += 1
	quit()


func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is Node3D:
		extra = " pos=%s rot=%s scale=%s" % [(n as Node3D).position.snapped(Vector3.ONE * 0.01), (n as Node3D).rotation_degrees.snapped(Vector3.ONE * 0.1), (n as Node3D).scale.snapped(Vector3.ONE * 0.001)]
	print("  ".repeat(d), n.name, " (", n.get_class(), ")", extra)
	if d < 3:
		for c in n.get_children():
			_dump(c, d + 1)
