extends SceneTree
## 2026-12-10 异植 / 能晶换皮：给 assets/creatures 里的掉落模型拍图标（3/4 俯视、透明底、512 见方），照 _tasks/farm_plants/plant_icons.gd 的拍法。
## 用法：godot --path . --resolution 512x512 -s res://_tasks/drop_reskin/drop_icons.gd -- <输出目录> <模型名>…
## 之后：python -I _tasks/farm_plants/make_icons.py <输出目录> <加工目录>（裁边、墨线描边、256 见方），再按名字拷进 assets/ui/ 和 assets/plants/icons/

const Models := preload("res://scripts/creature_model.gd")


func _initialize() -> void:
	_run.call_deferred()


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
	e.ambient_light_energy = 0.8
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
		var key := str(args[i])
		var holder := Node3D.new()
		vp.add_child(holder)
		var info: Dictionary = Models.place(key, holder, false)
		if info.is_empty():
			push_error("[drop-icons] 没有模型 %s" % key)
			holder.queue_free()
			continue
		var b: AABB = info["aabb"]
		var body: Node3D = info["root"]
		body.position = -b.get_center()
		var r := b.size.length() * 0.5
		var dir := Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, -0.42) * Vector3(0.0, 0.0, 1.0)
		cam.position = dir * (r / sin(deg_to_rad(cam.fov * 0.5)) * 1.02)
		cam.look_at(Vector3.ZERO)
		for f in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out + "/%s.png" % key)
		print("[drop-icons] %s" % key)
		holder.queue_free()
		await process_frame
	quit()
