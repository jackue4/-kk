extends SceneTree
## 2026-12-10 装备系统的占位图标：直接读 H:\游戏资源\miniw_assets\03_道具 里的 glb（运行时 GLTFDocument，不进工程导入），
## 3/4 俯视、透明底、512 见方拍成 PNG。美术正式图来了以后整套换掉（docs/装备系统方案/2026-12-10-装备美术需求清单.md）。
## 用法：godot --path . --resolution 512x512 -s res://_tasks/gear/gear_icons.gd -- <输出目录> <名字>=<glb 绝对路径> …
## 之后：python -I _tasks/gear/make_gear_icons.py（裁边、墨线、按套装染色，出 assets/ui/gear/ 的全套占位图）


func _initialize() -> void:
	_run.call_deferred()


func _aabb_of(n: Node, xf: Transform3D, acc: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var b: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if acc.is_empty():
			acc.append(b)
		else:
			acc[0] = (acc[0] as AABB).merge(b)
	for c in n.get_children():
		_aabb_of(c, t, acc)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0])
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.98, 0.95)
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.55, 0.0)
	sun.light_energy = 1.05
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24.0
	vp.add_child(cam)
	cam.current = true
	for i in range(1, args.size()):
		var kv := str(args[i]).split("=", true, 1)
		if kv.size() < 2:
			continue
		var key := kv[0]
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(kv[1], st) != OK:
			push_error("[gear-icons] 读不了 %s" % kv[1])
			continue
		var scene := doc.generate_scene(st) as Node3D
		if scene == null:
			continue
		var holder := Node3D.new()
		vp.add_child(holder)
		holder.add_child(scene)
		var acc: Array = []
		_aabb_of(scene, Transform3D.IDENTITY, acc)
		if acc.is_empty():
			holder.queue_free()
			continue
		var b: AABB = acc[0]
		scene.position = -b.get_center()
		var r := b.size.length() * 0.5
		var yaw := 0.6
		if args.has("--front"):
			yaw = 0.0
		var dir := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.42) * Vector3(0.0, 0.0, 1.0)
		cam.position = dir * (r / sin(deg_to_rad(cam.fov * 0.5)) * 1.02)
		cam.look_at(Vector3.ZERO)
		for f in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out + "/%s.png" % key)
		print("[gear-icons] %s ← %s" % [key, kv[1].get_file()])
		holder.queue_free()
		await process_frame
	quit()
