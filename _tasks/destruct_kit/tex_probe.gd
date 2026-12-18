extends SceneTree
## 兼容渲染器里新建纹理 / 换材质纹理参数各要多久（隐藏窗口：run_hidden.py . _shots/dk/tp --rendering-method gl_compatibility -s res://_tasks/destruct_kit/tex_probe.gd）

var _f := 0
var _mats: Array = []
var _texs: Array = []


func _initialize() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform sampler2D q : filter_nearest;\nvoid fragment(){ ALBEDO = texelFetch(q, ivec2(0), 0).rgb; }"
	for i in 8:
		var m := ShaderMaterial.new()
		m.shader = sh
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.material_override = m
		mi.position = Vector3(float(i) - 4.0, 0, -6)
		root.add_child(mi)
		_mats.append(m)
	process_frame.connect(_tick)


func _tick() -> void:
	_f += 1
	if _f < 10:
		return
	if _f == 10 or _f == 20 or _f == 30:
		var rows := 64 if _f == 10 else (128 if _f == 20 else 16)
		var b := PackedByteArray()
		b.resize(256 * rows * 4)
		var t0 := Time.get_ticks_usec()
		var imgs: Array = []
		for i in 8:
			imgs.append(Image.create_from_data(256, rows, false, Image.FORMAT_RGBA8, b))
		var t1 := Time.get_ticks_usec()
		var texs: Array = []
		for i in 8:
			texs.append(ImageTexture.create_from_image(imgs[i]))
		var t2 := Time.get_ticks_usec()
		for i in 8:
			(_mats[i] as ShaderMaterial).set_shader_parameter("q", texs[i])
		var t3 := Time.get_ticks_usec()
		for i in 8:
			(texs[i] as ImageTexture).update(imgs[i])
		var t4 := Time.get_ticks_usec()
		var rt := RenderingServer.texture_2d_create(imgs[0])
		var t5 := Time.get_ticks_usec()
		print("[tp] %s rows %d：Image ×8 %d µs · ImageTexture.create ×8 %d µs · set_param ×8 %d µs · update ×8 %d µs · RS.texture_2d_create ×1 %d µs" % [
			RenderingServer.get_current_rendering_method(), rows, t1 - t0, t2 - t1, t3 - t2, t4 - t3, t5 - t4])
		RenderingServer.free_rid(rt)
	if _f == 40:
		quit()
