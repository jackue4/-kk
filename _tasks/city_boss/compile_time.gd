extends SceneTree
## 量「第一次编」要多久（兼容渲染器）：每个着色器的代码里塞一个随机名的 uniform，绕开磁盘上的着色器缓存，画一张小方块，等这一帧画完。
## 用法：python _tasks/trailer/run_hidden.py . ct --rendering-method gl_compatibility --resolution 640x360 -s res://_tasks/city_boss/compile_time.gd -- <目录或文件,逗号分隔>

func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var list: Array[String] = []
	for a: String in (args[0] if args.size() > 0 else "res://shaders/city_boss").split(","):
		if a.ends_with(".gdshader"):
			list.append(a)
			continue
		for f in DirAccess.get_files_at(a):
			if f.ends_with(".gdshader"):
				list.append(a.path_join(f))
	var w := Node3D.new()
	root.add_child(w)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 3)
	w.add_child(cam)
	cam.make_current()
	for i in 8:
		await process_frame
	var tot := 0.0
	for p in list:
		var src := load(p) as Shader
		if src == null or src.get_mode() != Shader.MODE_SPATIAL:
			continue
		var sh := Shader.new()
		var code := src.code
		var at := code.find("\nvoid ")
		var nm := "zz_%d" % (randi() % 1000000000)
		sh.code = code.substr(0, at) + "\nuniform float %s = 1.0;\n" % nm + code.substr(at).replace("void fragment() {", "void fragment() {\n\tif (%s < -5.0) { discard; }" % nm)
		var m := ShaderMaterial.new()
		m.shader = sh
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 0.4
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		var t0 := Time.get_ticks_usec()
		w.add_child(mi)
		await RenderingServer.frame_post_draw
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		tot += ms
		print("[ct] %7.0f ms  %s" % [ms, p.get_file()])
		mi.queue_free()
		await process_frame
	print("[ct] 合计 %.0f ms" % tot)
	quit()
