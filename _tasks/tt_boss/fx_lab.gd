extends SceneTree
## TB-01 特效小样：黑洞（tb_hole）/ 星（tb_star）/ 流光幕（tb_veil）单独摆在一片夜空底色上拍，调画面不用进整关。
## 用法：python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/ttb_lab -s res://_tasks/tt_boss/fx_lab.gd [-- --gl 只是标签]
## 输出：_shots/preview/ttb_lab_<名>.jpg（环境照东京铁塔关：线性色调映射 + 泛光 0.8 / 阈值 1 / 滤色）

const NOISE := preload("res://fx/cine/cine_noise.png")
const SH_HOLE := preload("res://shaders/tt_boss/tb_hole.gdshader")
const SH_STAR := preload("res://shaders/tt_boss/tb_star.gdshader")
const SH_VEIL := preload("res://shaders/tt_boss/tb_veil.gdshader")

var world: Node3D
var cam: Camera3D
var tag := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for _i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.resize(1600, int(1600.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("res://_shots/preview/ttb_lab_%s%s.jpg" % [tag, name], 0.9)
	print("[lab] ", name)


func _quad(m: Material, at: Vector3, sc: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	mi.mesh = q
	mi.material_override = m
	mi.extra_cull_margin = 1000.0
	world.add_child(mi)
	mi.position = at
	mi.scale = Vector3.ONE * sc
	return mi


func _hole(k: float, t: float, wave: float, power: float, bill: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HOLE
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("k", k)
	m.set_shader_parameter("t", t)
	m.set_shader_parameter("wave", wave)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("bill", bill)
	return m


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	root.get_window().size = Vector2i(1600, 900)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6) + "_"
	world = Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.055, 0.18)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	if OS.get_cmdline_user_args().has("--fog"):
		# 照关卡：深度雾 140 ~ 2600 米，雾色 = 三阶的雾
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = 140.0
		env.fog_depth_end = 2600.0
		env.fog_depth_curve = 1.15
		env.fog_light_color = Color(0.20, 0.30, 0.68)
		env.fog_density = 0.86
		env.fog_sky_affect = 0.0
	we.environment = env
	world.add_child(we)
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 6000.0
	world.add_child(cam)
	cam.position = Vector3(0.0, 0.0, 20.0)
	cam.make_current()
	# 后面一块亮一点的板（看黑视界挡不挡得住亮背景）
	var bgm := StandardMaterial3D.new()
	bgm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bgm.albedo_color = Color(0.30, 0.42, 0.80)
	var bg := _quad(bgm, Vector3(0.0, -7.5, -6.0), 1.0)
	bg.scale = Vector3(30.0, 2.2, 1.0)
	# 一张大的：张好的黑洞
	var big := _hole(1.0, 12.0, 99.0, 1.0, 0.0)
	var bq := _quad(big, Vector3(0.0, 0.0, 0.0), 11.0)
	await _shot("hole_big")
	# 过几秒再拍一张（看流动）
	big.set_shader_parameter("t", 15.0)
	await _shot("hole_big_t2")
	big.set_shader_parameter("power", 2.3)
	await _shot("hole_big_hot")
	bq.queue_free()
	# 张开的过程：k 0.08 / 0.25 / 0.5 / 0.8 / 1 一排（脚本那边的缩放曲线也乘上）
	var ks: Array[float] = [0.08, 0.25, 0.5, 0.8, 1.0]
	var pops: Array[float] = [0.45, 1.25, 1.4, 0.9, 1.0]
	var row: Array = []
	for i in ks.size():
		row.append(_quad(_hole(ks[i], 3.0 + float(i), ks[i] * 1.6, 1.0, 1.0), Vector3(-13.0 + 6.5 * float(i), 3.5, 0.0), 3.4 * pops[i]))
	# 星：金红（日核）三种大小 + 蓝白 + 一闪的两帧
	for i in 3:
		var sm := ShaderMaterial.new()
		sm.shader = SH_STAR
		sm.set_shader_parameter("noise_tex", NOISE)
		sm.set_shader_parameter("t", 2.0 + float(i))
		sm.set_shader_parameter("seed", float(i) * 1.7)
		row.append(_quad(sm, Vector3(-12.0 + 5.0 * float(i), -4.5, 0.0), 1.2 + 0.9 * float(i)))
	var sc := ShaderMaterial.new()
	sc.shader = SH_STAR
	sc.set_shader_parameter("noise_tex", NOISE)
	sc.set_shader_parameter("c_core", Color(1.0, 1.0, 1.0))
	sc.set_shader_parameter("c_mid", Color(0.66, 0.84, 1.0))
	sc.set_shader_parameter("c_far", Color(0.3, 0.42, 1.0))
	sc.set_shader_parameter("t", 1.0)
	row.append(_quad(sc, Vector3(5.0, -4.5, 0.0), 3.0))
	var sc2 := sc.duplicate() as ShaderMaterial
	sc2.set_shader_parameter("power", 2.2)
	row.append(_quad(sc2, Vector3(12.0, -4.5, 0.0), 3.6))
	await _shot("row")
	for n: Node in row:
		n.queue_free()
	bg.queue_free()
	# 流光幕：站在圆筒里往外看
	var vm := ShaderMaterial.new()
	vm.shader = SH_VEIL
	vm.set_shader_parameter("noise_tex", NOISE)
	vm.set_shader_parameter("t", 5.0)
	vm.set_shader_parameter("toward", 0.75)
	var vmi := MeshInstance3D.new()
	var n := 72
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		vs.append(Vector3(cos(a), 1.0, sin(a)))
		vs.append(Vector3(cos(a), 0.0, sin(a)))
		uv.append(Vector2(float(i) / float(n), 0.0))
		uv.append(Vector2(float(i) / float(n), 1.0))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 1, k + 1, k + 2, k + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	vmi.mesh = am
	vmi.material_override = vm
	vmi.extra_cull_margin = 16000.0
	world.add_child(vmi)
	vmi.transform = Transform3D(Basis.from_scale(Vector3(1700.0, 1500.0, 1700.0)), Vector3(0.0, -140.0, 0.0))
	cam.position = Vector3(0.0, 20.0, 0.0)
	cam.rotation = Vector3(0.28, 0.0, 0.0)
	cam.fov = 70.0
	var hv := _quad(_hole(1.0, 8.0, 99.0, 1.0, 0.0), Vector3(0.0, 20.0, 0.0) + Vector3(0.0, sin(0.5), -cos(0.5)) * 2600.0, 1150.0)
	hv.look_at(cam.position, Vector3.UP)
	(hv.material_override as ShaderMaterial).render_priority = 2
	vm.render_priority = -2
	await _shot("veil")
	vm.set_shader_parameter("power", 2.2)
	(hv.material_override as ShaderMaterial).set_shader_parameter("power", 2.3)
	await _shot("veil_hot")
	quit()
