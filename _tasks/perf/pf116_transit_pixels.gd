extends SceneTree
## 直接使用转场底板的 ColorRect 和实际候选，旧版由冻结文本创建。
## 同一帧把相同的时间、门色、遮罩传给两块画布，避免前景文字或帧率差异遮住噪声变化。
const CURRENT := "res://shaders/transit_scene.gdshader"
const BASE_SHA := "6683c5564a0a5a53c440efca973b7ebf2cfb2add3253d0a2459ff9034e119839"
const CASES := [
	# 时钟、开窗、图片、斜擦入与出、外圈与内圈。覆盖早期、回弹、长时间及两个斜擦方向。
	[0.0, 0.0, false, 9.0, -9.0, 9.0, -9.0],
	[0.11, 0.65, false, 0.56, -9.0, 9.0, -9.0],
	[0.32, 1.07, true, 9.0, -9.0, 9.0, -9.0],
	[1.125, 1.0, false, 9.0, -9.0, 9.0, -9.0],
	[4.77, 0.92, true, 9.0, 0.54, 9.0, -9.0],
	[0.29, 1.0, false, 9.0, -9.0, 0.5, -0.2],
	[8.52, 1.0, true, 9.0, -9.0, 9.0, 0.38],
	[120.73, 1.0, false, 9.0, -9.0, 0.76, 0.12],
]


func _initialize() -> void:
	_check.call_deferred()


func _view(shader: Shader, pic: Texture2D, size_px: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.disable_3d = true
	view.transparent_bg = true
	view.size = size_px
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("col", Vector3(1.0, 77.0 / 255.0, 157.0 / 255.0))
	mat.set_shader_parameter("col2", Vector3(0.2, 224.0 / 255.0, 1.0))
	mat.set_shader_parameter("aspect", float(size_px.x) / float(size_px.y))
	mat.set_shader_parameter("win_r", 0.225)
	# 使用项目已有纹理测试非整幅采样分支，不让测量依赖地图包。
	mat.set_shader_parameter("pic", pic)
	mat.set_shader_parameter("rect", Vector4(0.1, 0.15, 0.65, 0.8))
	var bg := ColorRect.new()
	bg.size = Vector2(size_px)
	bg.material = mat
	view.add_child(bg)
	return view


func _set_case(view: SubViewport, row: Array) -> void:
	var mat := (view.get_child(0) as ColorRect).material as ShaderMaterial
	mat.set_shader_parameter("focus", Vector2(0.5, 0.365 if row[2] else 0.42))
	mat.set_shader_parameter("iris_c", Vector2(0.23, 0.76) if row[2] else Vector2(0.72, 0.2))
	mat.set_shader_parameter("clock", row[0])
	mat.set_shader_parameter("win_k", row[1])
	mat.set_shader_parameter("has_pic", 1.0 if row[2] else 0.0)
	mat.set_shader_parameter("lead", row[3])
	mat.set_shader_parameter("trail", row[4])
	mat.set_shader_parameter("outer", row[5])
	mat.set_shader_parameter("inner", row[6])
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _check() -> void:
	var path := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf116-reference="):
			path = arg.trim_prefix("--pf116-reference=")
	if not FileAccess.file_exists(path) or DisplayServer.get_name() == "headless":
		printerr("PF116 TRANSIT 需要旧版路径和窗口渲染器")
		quit(2)
		return
	var source := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	var current := FileAccess.get_file_as_string(CURRENT).replace("\r\n", "\n")
	var shader := load(CURRENT) as Shader
	var pic := load("res://assets/ui/app/logo.png") as Texture2D
	if source.sha256_text() != BASE_SHA or source == current or shader == null or pic == null:
		printerr("PF116 TRANSIT 原版摘要不符、候选无变化或缺资源")
		quit(2)
		return
	var prior := Shader.new()
	prior.code = source
	var passed := true
	var count := 0
	for size_px: Vector2i in [Vector2i(640, 360), Vector2i(617, 284), Vector2i(320, 480)]:
		var a := _view(prior, pic, size_px)
		var b := _view(shader, pic, size_px)
		await process_frame
		for row: Array in CASES:
			_set_case(a, row)
			_set_case(b, row)
			await RenderingServer.frame_post_draw
			var left := a.get_texture().get_image()
			var right := b.get_texture().get_image()
			if left == null or right == null or left.get_size() != size_px or right.get_size() != size_px:
				printerr("PF116 TRANSIT 缺少画布数据")
				quit(2)
				return
			left.convert(Image.FORMAT_RGBA8)
			right.convert(Image.FORMAT_RGBA8)
			var px := left.get_data()
			var target := right.get_data()
			var different := 0
			var active := 0
			var varied := 0
			# 两张空白、两张单色或遮罩完全失效都不能算通过。比较包含透明度在内的每个通道。
			for i in range(0, px.size(), 4):
				if px[i + 3] > 0:
					active += 1
					if px[i] != px[i + 1] and (px[i] != px[0] or px[i + 1] != px[1] or px[i + 2] != px[2]):
						varied += 1
				if px[i] != target[i] or px[i + 1] != target[i + 1] or px[i + 2] != target[i + 2] or px[i + 3] != target[i + 3]:
					different += 1
			var masked := float(row[3]) < 8.0 or float(row[4]) > -8.0 or float(row[5]) < 8.0 or float(row[6]) > -8.0
			if different != 0 or active == 0 or varied == 0 or masked != (active < size_px.x * size_px.y):
				passed = false
			print("PF116 TRANSIT size=", size_px, " clock=", row[0], " active=", active, " different=", different)
			count += 1
			await process_frame
		a.queue_free()
		b.queue_free()
		await process_frame
	print("PF116 TRANSIT pairs=", count, " ok=", passed)
	quit(0 if passed else 1)
