extends SceneTree
## SF-02 烘焙后的模型道具检查图：把 content/map_sfgate/data/props.* 里每个模型按真实大小的比例摆一排（太大的缩到 3 米以内），
## 标名字 / 尺寸 / 三角面数，拍 _shots/preview/sfprops_<页>.jpg。看贴图有没有串、姿势对不对、车头是不是朝镜头。
## 用法：python -I _tasks/trailer/run_hidden.py . _shots/sfprops --resolution 1280x420 -s res://_tasks/sfgate/props_view.gd

const SfModels := preload("res://scripts/sfgate/sf_models.gd")
const PER_ROW := 5


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.78, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.92)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 2.6, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.31, 0.34)
	fl.material_override = fm
	world.add_child(fl)
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.position = Vector3(0, 2.6, -11.5)
	cam.look_at(Vector3(0, 1.2, 0))
	var names := SfModels.names()
	print("[props] %d 个模型" % names.size())
	var rows: Array = []
	var i := 0
	while i < names.size():
		var holder := Node3D.new()
		world.add_child(holder)
		var n := mini(PER_ROW, names.size() - i)
		for j in n:
			var nm := names[i + j]
			var slot := Node3D.new()
			holder.add_child(slot)
			slot.position = Vector3((float(j) - float(n - 1) * 0.5) * -3.4, 0, 0)
			var mi := MeshInstance3D.new()
			mi.mesh = SfModels.mesh(nm, Color(0.3, 0.3, 0.3, 0.25) if (i + j) % 7 == 6 else Color.WHITE)
			mi.material_override = SfModels.material()
			var sz := SfModels.size(nm)
			var k := minf(1.0, 3.0 / maxf(maxf(sz.x, sz.z), sz.y * 1.2))
			mi.scale = Vector3.ONE * k
			mi.rotation.y = -0.5
			slot.add_child(mi)
			var l := Label3D.new()
			l.text = "%s\n%.1f × %.1f × %.1f  %d 面" % [nm, sz.x, sz.y, sz.z, SfModels.tris(nm)]
			l.font_size = 30
			l.pixel_size = 0.0075
			l.outline_size = 10
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position = Vector3(0, 3.7, 0)
			slot.add_child(l)
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		rows.append(root.get_texture().get_image())
		holder.queue_free()
		await process_frame
		i += n
	var page := 0
	var r := 0
	while r < rows.size():
		var a: Image = rows[r]
		var h := a.get_height()
		var out := Image.create(a.get_width(), h * 2, false, a.get_format())
		out.fill(Color(0.1, 0.1, 0.12))
		out.blit_rect(a, Rect2i(0, 0, a.get_width(), h), Vector2i.ZERO)
		if r + 1 < rows.size():
			var b: Image = rows[r + 1]
			out.blit_rect(b, Rect2i(0, 0, b.get_width(), h), Vector2i(0, h))
		out.resize(1280, int(1280.0 * out.get_height() / out.get_width()), Image.INTERPOLATE_BILINEAR)
		out.save_jpg("res://_shots/preview/sfprops_%d.jpg" % page, 0.9)
		print("[shot] sfprops_%d" % page)
		page += 1
		r += 2
	quit()
