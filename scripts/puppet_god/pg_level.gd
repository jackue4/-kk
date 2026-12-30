extends Node3D
## 「牵丝之神」的场子：悬在云海上的圆形戏台（2026-12-16 原型，设计 _tasks/puppet_god/DESIGN.md）。
## 半径 120 米的石台 + 靛紫到桃金的天 + 两幅垂天的红绒幕 + 倒吊在半空的城 + 几百根从天上垂下来的金线。神永远在北边（-Z）。
## 关卡契约照 tokyo_tower/tt_level.gd；不接正式入口，只从 puppet_god_test.tscn 进。故意不写 class_name。

signal exit_requested

const Tune := preload("res://scripts/cel/cel_tune.gd")
const Threads := preload("res://scripts/puppet_god/pg_threads.gd")
const SH_SKY := preload("res://shaders/puppet_god/pg_sky.gdshader")
const SH_SEA := preload("res://shaders/puppet_god/pg_sea.gdshader")
const SH_FLOOR := preload("res://shaders/puppet_god/pg_floor.gdshader")
const SH_CURTAIN := preload("res://shaders/puppet_god/pg_curtain.gdshader")
const SH_CITY := preload("res://shaders/puppet_god/pg_city.gdshader")
const SH_CLOUD := preload("res://shaders/puppet_god/pg_cloud.gdshader")

const R := 120.0                 # 台子多大
const Y_CAP := 120.0
const SUN := Vector3(0.42, 0.80, 0.46)

var player: Player = null
var cam: CameraRig = null
var font: Font = null
var mobile := false
var net: Node = null
var raid: Node = null
var debug_keys := false
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var sea_mat: ShaderMaterial
var floor_mat: ShaderMaterial
var curtain_mats: Array[ShaderMaterial] = []
var city_mat: ShaderMaterial
var cloud_mat: ShaderMaterial
var threads: Node3D = null       # pg_threads.gd：台上所有的线
var nz: NoiseTexture2D
var dawn := 0.0                  # 0 黄昏戏台 → 1 击败后的晴朗早晨
var dawn_goal := 0.0
var mood := 0.0                  # 神睁眼
var mood_goal := 0.0
var weave := 0.0                 # 台面金线亮起来
var weave_goal := 0.0
var curtain := 1.0               # 幕布落下来多少
var build_ms := 0.0
var worst_frame_ms := 0.0

var cel := {"shadow": Color(0.52, 0.44, 0.74), "lit": Color(1.0, 0.95, 0.92), "haze": Color(0.94, 0.66, 0.72), "haze_k": 0.55,
		"glow": 0.55, "sat": 1.08, "con": 1.02, "bri": 1.0}
const DAWN := {"shadow": Color(0.60, 0.66, 0.90), "lit": Color(1.0, 0.99, 0.95), "haze": Color(0.80, 0.93, 1.0)}
const DUSK := {"shadow": Color(0.52, 0.44, 0.74), "lit": Color(1.0, 0.95, 0.92), "haze": Color(0.94, 0.66, 0.72)}

var _cel_sig := ""
var _cel_node: Node = null
var _floor: StaticBody3D
var _old_far := 4000.0
var _t := 0.0
var _city: MultiMeshInstance3D


func _ready() -> void:
	process_priority = 10
	process_physics_priority = 50
	var t0 := Time.get_ticks_usec()
	nz = _noise_tex()
	_build_env()
	_build_stage()
	_build_clouds()
	_build_curtains()
	threads = Threads.new()
	threads.name = "Threads"
	threads.set("mobile", mobile)
	add_child(threads)
	_build_city()
	_floor = StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(6.0, 2.0, 6.0)
	fcs.shape = fsh
	_floor.add_child(fcs)
	add_child(_floor)
	_floor.global_position = spawn_point() - Vector3.UP
	if cam != null:
		_old_far = cam.cam.far
		cam.cam.far = 5000.0
		cam.floor_fn = func(_x: float, _z: float) -> float: return 0.0
		cam.occl_fn = func(_x: float, _z: float) -> float: return -50.0
	if player != null:
		player.bound = 1.0e9
		player.ground_ref = 0.0
	if not OS.get_cmdline_user_args().has("--pg-empty"):
		var scr := load("res://scripts/puppet_god/pg_director.gd") as GDScript
		if scr != null and scr.can_instantiate():
			var n: Node = scr.new()
			n.name = "CityBoss"      # main._on_player_dead 认这个名字：Boss 战里倒下归导演管
			n.set("main", get_parent())
			add_child(n)
		else:
			push_error("[puppet_god] 导演载入失败")
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[puppet_god] 戏台搭好 %.0f ms" % build_ms)


func _exit_tree() -> void:
	if _cel_node != null and is_instance_valid(_cel_node):
		_cel_node.set("scene_lines", 0.0)
		_cel_node.set("scene_far", 0.0)
	if cam != null and is_instance_valid(cam):
		cam.floor_fn = Callable()
		cam.occl_fn = Callable()
		cam.cam.far = _old_far
	if player != null and is_instance_valid(player):
		player.ground_ref = 0.0
		player.bound = Player.BOUND


func _noise_tex() -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.0085
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.seed = 21
	nt.noise = fn
	return nt


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SH_SKY
	sky_mat.set_shader_parameter("nz", nz)
	sky_mat.set_shader_parameter("god_dir", Vector3(0.0, 0.50, -1.0).normalized())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0      # 和大厅同一套着色器，见 ac_daynight.gd
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 150.0
	env.fog_depth_end = 1400.0
	env.fog_depth_curve = 1.2
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 1 and i <= 5 else 0.0)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.transform = Transform3D(Basis.looking_at(-SUN.normalized(), Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = true
	sun.shadow_blur = 0.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 170.0 if mobile else 260.0
	sun.directional_shadow_split_1 = 0.18 if mobile else 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_fade_start = 0.9
	add_child(sun)
	_cel_env()


func _cel_env() -> void:
	var sig := str(cel)
	for k: String in ["cool_k", "shadow_k", "warm_k", "lit_k", "haze_k", "glow_k", "env_sat", "env_contrast", "env_bright"]:
		sig += ",%.3f" % Tune.val(k)
	if sig == _cel_sig:
		return
	_cel_sig = sig
	var shadow: Color = cel["shadow"]
	var lit: Color = cel["lit"]
	shadow = shadow * Tune.val("shadow_k")
	lit = lit * Tune.val("lit_k")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = shadow
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_light_color = cel["haze"]
	env.fog_light_energy = 1.0
	env.fog_density = float(cel["haze_k"]) * Tune.val("haze_k")
	env.glow_enabled = float(cel["glow"]) > 0.001
	env.glow_intensity = float(cel["glow"]) * Tune.val("glow_k")
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_saturation = float(cel["sat"]) * Tune.val("env_sat") / Tune.default_of("env_sat")
	env.adjustment_contrast = float(cel["con"]) * Tune.val("env_contrast")
	env.adjustment_brightness = float(cel["bri"]) * Tune.val("env_bright")
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en
	if floor_mat != null and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var dl := Color(maxf(lit.r - shadow.r, 0.0), maxf(lit.g - shadow.g, 0.0), maxf(lit.b - shadow.b, 0.0)).srgb_to_linear()
		floor_mat.set_shader_parameter("sun_fix", Vector3(dl.r / maxf(sc.r, 0.001), dl.g / maxf(sc.g, 0.001), dl.b / maxf(sc.b, 0.001)))


func _build_stage() -> void:
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = SH_FLOOR
	floor_mat.set_shader_parameter("rad", R)
	_cel_sig = ""
	var top := _disc(R, 96)
	var mi := MeshInstance3D.new()
	mi.name = "Stage"
	mi.mesh = top
	mi.material_override = floor_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# 台沿往下收成一只浅碗
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [Vector2(R, 0.0), Vector2(R + 1.6, -1.2), Vector2(R + 1.2, -4.0), Vector2(R - 8.0, -7.0), Vector2(R - 30.0, -20.0), Vector2(R - 75.0, -34.0), Vector2(4.0, -62.0)]
	var cols := [Color(1.0, 0.80, 0.36), Color(0.98, 0.72, 0.30), Color(0.66, 0.11, 0.24), Color(0.80, 0.68, 0.88), Color(0.62, 0.50, 0.80), Color(0.50, 0.38, 0.72), Color(0.46, 0.34, 0.68)]
	for i in 96:
		var a0 := TAU * float(i) / 96.0
		var a1 := TAU * float(i + 1) / 96.0
		for k in prof.size() - 1:
			var p0: Vector2 = prof[k]
			var p1: Vector2 = prof[k + 1]
			var c: Color = cols[k]
			var v := [Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x), Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x),
					Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x), Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)]
			for q: int in [0, 2, 1, 0, 3, 2]:
				rim.set_color(c)
				rim.add_vertex(v[q])
	rim.generate_normals()
	var rm := StandardMaterial3D.new()
	rm.vertex_color_use_as_albedo = true
	rm.vertex_color_is_srgb = true
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ri := MeshInstance3D.new()
	ri.name = "Rim"
	ri.mesh = rim.commit()
	ri.material_override = rm
	ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ri)
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = SH_SEA
	sea_mat.set_shader_parameter("nz", nz)
	var sea := MeshInstance3D.new()
	sea.name = "CloudSea"
	sea.mesh = _disc(3600.0, 64)
	sea.material_override = sea_mat
	sea.position.y = -66.0
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


static func _disc(r: float, n: int) -> ArrayMesh:
	var vs := PackedVector3Array([Vector3.ZERO])
	var ns := PackedVector3Array([Vector3.UP])
	var ix := PackedInt32Array()
	for ring in range(1, 5):
		var rr := r * float(ring) / 4.0
		for i in n:
			var a := TAU * float(i) / float(n)
			vs.append(Vector3(cos(a) * rr, 0.0, sin(a) * rr))
			ns.append(Vector3.UP)
	for i in n:
		var j := (i + 1) % n
		ix.append_array(PackedInt32Array([0, 1 + i, 1 + j]))
		for ring in range(1, 4):
			var a0 := 1 + (ring - 1) * n + i
			var a1 := 1 + (ring - 1) * n + j
			ix.append_array(PackedInt32Array([a0, a0 + n, a1 + n, a0, a1 + n, a1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _build_clouds() -> void:
	cloud_mat = ShaderMaterial.new()
	cloud_mat.shader = SH_CLOUD
	cloud_mat.set_shader_parameter("tex", load("res://assets/puppet_god/pg_cloud.png"))
	cloud_mat.render_priority = -10
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	mm.mesh = q
	var n := 22
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var rows: Array = []
	for i in n:
		var a := TAU * (float(i) + rng.randf_range(-0.35, 0.35)) / float(n)
		var far := rng.randf_range(0.0, 1.0)
		rows.append([lerpf(620.0, 1500.0, far), a, rng.randf_range(0.8, 1.25), rng.randi() % 4, rng.randf() < 0.5])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))      # 远的先画
	for i in n:
		var e: Array = rows[i]
		var rr: float = e[0]
		var a: float = e[1]
		var w := rr * 0.62 * float(e[2])
		var h := w * 0.42
		var p := Vector3(sin(a) * rr, -92.0 + h * 0.5, -cos(a) * rr)
		var b := Basis(Vector3.UP, atan2(-p.x, -p.z))
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(w * (-1.0 if bool(e[4]) else 1.0), h, 1.0)), p))
		mm.set_instance_custom_data(i, Color(float(e[3]), 0.0, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Clouds"
	mi.multimesh = mm
	mi.material_override = cloud_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_curtains() -> void:
	for sd: float in [-1.0, 1.0]:
		var nx := 120
		var ny := 10
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var uv := PackedVector2Array()
		var ix := PackedInt32Array()
		for j in ny + 1:
			var v := float(j) / float(ny)
			for i in nx + 1:
				var u := float(i) / float(nx)
				var a := deg_to_rad(lerpf(38.0, 98.0, u)) * sd
				var pull := 1.0 - 0.22 * sin(clampf((v - 0.15) / 0.85, 0.0, 1.0) * PI) * (1.0 - u)      # 往外挽起来的弧
				var aa := deg_to_rad(98.0) * sd + (a - deg_to_rad(98.0) * sd) * pull
				var rr := 196.0
				var d := Vector3(sin(aa), 0.0, -cos(aa))
				vs.append(d * rr + Vector3.UP * lerpf(255.0, -42.0, v))
				ns.append(-d)
				uv.append(Vector2(u, v))
		for j in ny:
			for i in nx:
				var k := j * (nx + 1) + i
				ix.append_array(PackedInt32Array([k, k + 1, k + nx + 2, k, k + nx + 2, k + nx + 1]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var sm := ShaderMaterial.new()
		sm.shader = SH_CURTAIN
		sm.set_shader_parameter("nz", nz)
		curtain_mats.append(sm)
		var mi := MeshInstance3D.new()
		mi.name = "Curtain"
		mi.mesh = m
		mi.material_override = sm
		mi.extra_cull_margin = 60.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## 倒吊的城：楼底朝天、楼顶朝下，每栋几根线拎着
func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var tf: Array[Transform3D] = []
	var cu: Array[Color] = []
	var co: Array[Color] = []
	var pal := [Color(0.98, 0.93, 0.95), Color(0.94, 0.84, 0.90), Color(0.86, 0.82, 0.98), Color(1.0, 0.88, 0.80), Color(0.80, 0.74, 0.94)]
	var n := 84 if mobile else 140
	var lines: Array = []
	for i in n:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(250.0, 720.0)
		if absf(wrapf(a, -PI, PI)) < 0.62 and rr < 560.0:
			rr = rng.randf_range(560.0, 760.0)      # 神的脸前头空着
		var h := rng.randf_range(46.0, 135.0)
		var w := rng.randf_range(16.0, 34.0)
		var d := rng.randf_range(16.0, 34.0)
		var base := rng.randf_range(210.0, 330.0) + (rr - 250.0) * 0.16
		var p := Vector3(sin(a) * rr, base - h * 0.5, -cos(a) * rr)
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(1, 0, 0), rng.randf_range(-0.06, 0.06)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.06, 0.06))
		var c: Color = pal[rng.randi() % pal.size()]
		var haze := clampf((rr - 200.0) / 620.0, 0.16, 0.86)
		var sd := rng.randf()
		tf.append(Transform3D(b.scaled_local(Vector3(w, h, d)), p))
		cu.append(Color(sd, rng.randf_range(0.18, 0.45), haze, 0.0))
		co.append(c)
		var h2 := h * rng.randf_range(0.18, 0.4)
		tf.append(Transform3D(b.scaled_local(Vector3(w * 0.62, h2, d * 0.62)), p - b * Vector3(0.0, h * 0.5 + h2 * 0.5, 0.0)))
		cu.append(Color(sd + 0.3, 0.3, haze, 0.0))
		co.append(c.darkened(0.06))
		if rng.randf() < 0.5:
			tf.append(Transform3D(b.scaled_local(Vector3(1.6, 26.0, 1.6)), p - b * Vector3(0.0, h * 0.5 + h2 + 13.0, 0.0)))
			cu.append(Color(0.0, 0.0, haze, 0.0))
			co.append(Color(1.0, 0.8, 0.4))
		for k in (2 if mobile else 3):
			var cor := p + b * Vector3(w * rng.randf_range(-0.45, 0.45), h * 0.5, d * rng.randf_range(-0.45, 0.45))
			lines.append([cor, cor + Vector3(rng.randf_range(-14.0, 14.0), 320.0, rng.randf_range(-14.0, 14.0)), 0.10, 0.55 * (1.0 - haze * 0.7)])
	city_mat = ShaderMaterial.new()
	city_mat.shader = SH_CITY
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = tf.size()
	for i in tf.size():
		mm.set_instance_transform(i, tf[i])
		mm.set_instance_color(i, co[i])
		mm.set_instance_custom_data(i, cu[i])
	_city = MultiMeshInstance3D.new()
	_city.name = "HangingCity"
	_city.multimesh = mm
	_city.material_override = city_mat
	_city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_city)
	# 台子四周垂进云里的线
	for i in (70 if mobile else 150):
		var a := rng.randf() * TAU
		var rr := rng.randf_range(R + 10.0, 330.0)
		var p := Vector3(sin(a) * rr, 0.0, -cos(a) * rr)
		lines.append([p + Vector3(0.0, rng.randf_range(-70.0, 10.0), 0.0), p + Vector3(rng.randf_range(-20.0, 20.0), 380.0, rng.randf_range(-20.0, 20.0)), rng.randf_range(0.05, 0.10), rng.randf_range(0.35, 0.8)])
	threads.call("backdrop", lines)


# ---------- 契约（同 tt_level） ----------

func ground(_x: float, _z: float) -> float:
	return 0.0


func floor_at(_x: float, _z: float, _y := INF) -> float:
	return 0.0


func spawn_point() -> Vector3:
	return Vector3(0.0, 0.05, 52.0)


func spawn_yaw() -> float:
	return 0.0


func sky_arrive_h() -> float:
	return 60.0


func scene_bounds() -> Array:
	return [Vector3.ZERO, R, 300.0]


func period() -> float:
	return 0.0


func wrap(p: Vector3) -> Vector3:
	return p


func near(p: Vector3, _ref: Vector3) -> Vector3:
	return p


func prewarm(_timeout := 10.0) -> float:
	var t0 := Time.get_ticks_usec()
	for _i in 4:
		await get_tree().process_frame
	if cam != null and not OS.get_cmdline_user_args().has("--pg-cold"):
		var w: Node3D = (load("res://scripts/puppet_god/pg_warm.gd") as GDScript).new()
		add_child(w)
		await w.call("run", self, cam.cam, mobile)
		w.queue_free()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("[puppet_god] 预热 %.0f ms" % ms)
	return ms / 1000.0


func stats_text() -> String:
	return "牵丝戏台 FPS %d" % Engine.get_frames_per_second()


func layer_of(_p: Vector3) -> String:
	return "surface"


func points(_kind: String) -> Array:
	return []


func remote_blast(_p: Vector3, _r: float) -> void:
	pass


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
	var f := Vector2(q.x, q.z).limit_length(R - 4.0)
	return Vector3(f.x, 0.05, f.y)


func solid_at(p: Vector3) -> bool:
	return p.y < 0.0


func blocked(_from: Vector3, _to: Vector3) -> bool:
	return false


func y_cap(_p: Vector3) -> float:
	return Y_CAP


func player_died() -> void:
	var bd := get_node_or_null("CityBoss")
	if bd != null and bool(bd.call("player_died")):
		return
	await get_tree().create_timer(1.3, true, false, true).timeout
	if is_inside_tree():
		exit_requested.emit()


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	_t += dt
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0)
	if dawn != dawn_goal:
		dawn = move_toward(dawn, dawn_goal, dt / 3.5)
		for k: String in DUSK:
			cel[k] = (DUSK[k] as Color).lerp(DAWN[k], dawn)
	mood = move_toward(mood, mood_goal, dt * 0.8)
	weave = move_toward(weave, weave_goal, dt * 1.6)
	_cel_env()
	if _cel_node == null or not is_instance_valid(_cel_node):
		_cel_node = get_tree().root.find_child("CelMode", true, false)
	if _cel_node != null:
		_cel_node.set("scene_lines", 0.0)
	sky_mat.set_shader_parameter("dawn", dawn)
	sky_mat.set_shader_parameter("mood", mood)
	sea_mat.set_shader_parameter("dawn", dawn)
	city_mat.set_shader_parameter("dawn", dawn)
	cloud_mat.set_shader_parameter("dawn", dawn)
	floor_mat.set_shader_parameter("weave", weave)
	floor_mat.set_shader_parameter("tm", _t)
	for m: ShaderMaterial in curtain_mats:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("drop", curtain)
		m.set_shader_parameter("gone", dawn)
	city_mat.set_shader_parameter("gone", clampf(dawn * 1.3, 0.0, 1.0))
	_city.visible = dawn < 0.98
	if player != null:
		var p := player.global_position
		var f := Vector2(p.x, p.z)
		if f.length() > R - 1.2:
			var n := f.normalized()
			f = n * (R - 1.2)
			var vo := player.velocity.x * n.x + player.velocity.z * n.y
			if vo > 0.0:
				player.velocity.x -= n.x * vo
				player.velocity.z -= n.y * vo
			p.x = f.x
			p.z = f.y
		if p.y > Y_CAP:
			p.y = Y_CAP
			player.velocity.y = minf(player.velocity.y, 0.0)
		if p != player.global_position:
			player.global_position = p


func _physics_process(_dt: float) -> void:
	if player == null:
		return
	var p := player.global_position
	if p.y < -0.05:
		player.global_position.y = 0.0
		player.velocity.y = maxf(player.velocity.y, 0.0)
	_floor.global_position = Vector3(p.x, -1.0, p.z)
