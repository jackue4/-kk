extends Node3D
## 超能飞行 · 高速时身周的光（2026-12-14 FL-01；2026-12-15 FL-04 从「硬边漫画火」改成「细腻的光线」）。
## FL-01 原话：「速度很快的情况下，玩家身边会有个冲破大气层燃烧的表现，整个燃烧的表现随着等级越高，飞行速度越快，效果越强」。
## FL-04 原话：「飞行的拖尾特效跟前面的大气冲破的特效太浓了，不好看，你看一下掉落物的拖尾特效怎么做的，优化一下整体的飞行特效表现，
##   不要这么厚重的漫画风，要更加细腻的光线」。
## 本机主角由 fl_ctl.gd 每帧调 drive()；别人的角色（remote_player.gd）自己建一个，拿同步来的速度 / 段位算好 heat 也调 drive()。
## 画什么（heat 0 ~ 1，哪一档烧得起来、多大、什么颜色看 fl_tune.gd 的 TIERS / PALS）：
##   · 气流（heat < IGNITE）：拳头前一道淡白的弓形细线 + 几根往后流的白光线 + 一根细白拖尾
##   · 点燃（≥ IGNITE）：弓形线亮起来带上段位色、鼻尖一小团光，身周一根根光线往后流，拖尾多一股绕着的细丝、身后落星点，一点暖光
##   · 整团燃烧（≥ BLAZE）：光线更多更长、拖尾更长、细丝两三股
##   段位越高、飞得越快：光线更多、拖得更长、更讲究（多一股丝、多一层星点），不是更粗更浓。
## 画法：照掉落物光效（loot_beam / loot_trail）的原则 —— 针一样的细芯 + 一层段位色的柔光 + 细丝 + 星点，预乘混合，不是实心色块。
##   身前的光幕 = 抛物面壳 + shaders/flight/fl_veil.gdshader（挡在镜头和人之间的部分自动打薄，人始终看得见）；
##   拖尾 = 朝镜头的带子 + shaders/flight/fl_trail.gdshader；星点 = CPU 粒子（两档渲染器都能跑）。不读屏幕、不现算噪声，没有全屏的东西。
## 老的硬边火（fl_sheath.gdshader + fly_trail.gdshader 那套）不再用在飞行上。
## 故意不写 class_name：用 preload 引用。

const T := preload("res://scripts/flight/fl_tune.gd")
const SH_VEIL := preload("res://shaders/flight/fl_veil.gdshader")
const SH_TRAIL := preload("res://shaders/flight/fl_trail.gdshader")
const SH_WARP := preload("res://shaders/flight/fl_warp.gdshader")
const SH_VAPOR := preload("res://shaders/flight/fl_vapor.gdshader")
const NZ_A := preload("res://assets/nova_fx/nv_noise_a.png")
const NZ_B := preload("res://assets/nova_fx/nv_noise_b.png")
const GLINT := preload("res://assets/inherit/sparkle.png")

const NOSE := 1.25             # 光幕鼻尖在身体中心前面多远（趴平以后拳头大约在这）
const TRAIL_STEP := 0.3
const TRAIL_PTS := 56          # 拖尾最多落这么多个点（再长就把步子放大）
const TRAIL_W := 1.7           # 拖尾带子宽（米）：芯只有一两厘米，其余是外晕和细丝要的地方
const TRAVEL_WRAP := 400.0     # 「飞过的路」按这么长回卷（着色器里的花纹频率都是它的整数分之一）
const NEAR_CUT := 3.0          # 拖尾离镜头这么近以内不画（别从镜头底下穿过去糊一块）
const NEAR_FADE := 6.0
const STRANDS := [1.0, 1.0, 2.0, 2.0, 2.0, 3.0, 3.0, 3.0, 3.0]      # 各段位点燃后拖尾绕几股细丝

const PUFF_CD := 0.9            # 两次大的水汽锥至少隔这么久（热度在门槛上来回蹭时别连着炸）

static var _shell_mesh: ArrayMesh
static var _comet_mesh: ArrayMesh

var _warp: MeshInstance3D      # 最外面一口：空间扰动（桌面档折射 / 网页档明暗波纹）
var _m_warp: ShaderMaterial
var _puffs: Array = []         # 正在散的水汽锥：{mi, m, t, dur, r0, l0, off, drift}
var _puff_cd := 0.0
var _pulse_t := 0.0
var _heat_was := 0.0
var _at := Vector3.ZERO         # 上一帧的身体中心 / 飞行方向 / 大小倍率 / 段位色（burst 用）
var _fwd := Vector3.FORWARD
var _size := 1.0
var _col := Color.WHITE
var puffs_n := 0               # 自检看：一共炸过几个水汽锥（含超音速时的小脉冲）
var _shell: MeshInstance3D     # 贴身的彗星形等离子鞘：丝 / 光线 / 激波环顺着它流到尾巴上
var _cap: MeshInstance3D       # 前面短的一口：弓形激波线 + 鼻尖的光
var _m_shell: ShaderMaterial
var _m_cap: ShaderMaterial
var _tail: MeshInstance3D
var _im := ImmediateMesh.new()
var _m_tail: ShaderMaterial
var _pts := PackedVector3Array()
var _ages := PackedFloat32Array()
var _embers: CPUParticles3D
var _light: OmniLight3D
var _line_t := 0.0
var _pal_i := -1
var _hot := -1.0
# 蹬地至转飞通常保持同一热度，三份材质只需在输入改变时重写。不能借用星点的阈值缓存，细微变化也要生效。
var _mat_heat := -1.0
var _mat_tier := -1
var _mat_lite := false
var _keep := 0.3
var _max_len := 12.0
var _width := TRAIL_W
var _travel := 0.0
var _last := Vector3.INF
var _cam_d := 9.0
var shown := false             # 自检看：这一帧光幕画没画
var stage := 0                 # 自检看：0 没有 / 1 气流 / 2 点燃 / 3 整团燃烧


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_warp = MeshInstance3D.new()
	_warp.mesh = shell_mesh()
	_warp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_m_warp = ShaderMaterial.new()
	_m_warp.shader = SH_WARP
	_m_warp.render_priority = -90      # 抢在别的半透明特效之前画：身周的光不会被它盖掉
	_m_warp.set_shader_parameter("nz_a", NZ_A)
	_m_warp.set_shader_parameter("seed", randf())
	_warp.material_override = _m_warp
	_warp.visible = false
	_warp.custom_aabb = AABB(Vector3(-1.2, -1.2, -0.2), Vector3(2.4, 2.4, 1.4))
	add_child(_warp)
	_shell = _mk_shell(0.37)
	_shell.mesh = comet_mesh()
	_m_shell = _shell.material_override as ShaderMaterial
	_m_shell.set_shader_parameter("shape", 1.0)
	_cap = _mk_shell(0.81)
	_m_cap = _cap.material_override as ShaderMaterial
	_m_shell.set_shader_parameter("near_k", 0.25)
	_m_shell.set_shader_parameter("tip", 0.0)
	# 身体遮罩半径固定，随本角色材质设置一次即可。
	_m_cap.set_shader_parameter("body_r", 0.8)
	_m_shell.set_shader_parameter("body_r", 0.95)
	_m_cap.set_shader_parameter("near_k", 0.5)
	_m_cap.set_shader_parameter("reach", 1.0)
	_m_cap.set_shader_parameter("rays", 0.0)
	_m_cap.set_shader_parameter("motes", 0.0)
	_m_cap.set_shader_parameter("rings", 0.0)
	_tail = MeshInstance3D.new()
	_tail.top_level = true
	_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tail.mesh = _im
	_m_tail = ShaderMaterial.new()
	_m_tail.shader = SH_TRAIL
	_m_tail.set_shader_parameter("nz_a", NZ_A)
	_m_tail.set_shader_parameter("nz_b", NZ_B)
	_m_tail.set_shader_parameter("seed", randf())
	add_child(_tail)
	_tail.global_transform = Transform3D.IDENTITY
	_embers = _mk_embers()
	add_child(_embers)
	_light = OmniLight3D.new()
	_light.shadow_enabled = false
	_light.light_energy = 0.0
	_light.omni_range = 7.0
	_light.visible = false
	add_child(_light)


func _mk_shell(sd: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = shell_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = SH_VEIL
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("nz_b", NZ_B)
	m.set_shader_parameter("seed", sd)
	mi.material_override = m
	mi.visible = false
	# 壳会被拉得很长，包围盒按最大的给，免得被视锥裁掉
	mi.custom_aabb = AABB(Vector3(-1.2, -1.2, -0.2), Vector3(2.4, 2.4, 1.4))
	add_child(mi)
	return mi


## 星点：身后甩出来的小十字星（加色、很小、没有重力），点燃后才有
func _mk_embers() -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = 8 if Vfx.lite else 22
	e.lifetime = 0.6
	e.local_coords = false
	e.emitting = false
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.7
	e.direction = Vector3(0.0, 0.0, 1.0)      # 本地 +Z = 身后
	e.spread = 10.0
	e.gravity = Vector3.ZERO
	e.initial_velocity_min = 3.0
	e.initial_velocity_max = 8.0
	e.scale_amount_min = 0.4
	e.scale_amount_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.3))
	sc.add_point(Vector2(0.15, 1.0))
	sc.add_point(Vector2(1.0, 0.0))
	e.scale_amount_curve = sc
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	e.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = GLINT
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.disable_fog = true
	e.material_override = m
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


## PF-127：预热批次会暂停新节点，复制未发射的星点可能一颗也画不到。用实战网格和材质画一个静态实例，
## 保留粒子的颜色和自定义通道，避免普通面片漏掉实例化变体，也不推进真粒子或消耗随机数。
func warm_embers(holder: Node3D, at: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _embers.mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	var sample := MultiMeshInstance3D.new()
	sample.multimesh = mm
	sample.material_override = _embers.material_override
	sample.cast_shadow = _embers.cast_shadow
	holder.add_child(sample)
	sample.global_position = at


## 抛物面壳：鼻尖在原点、沿 +Z 往后张开，长 1、尾口半径 1（用的时候按 半径 / 半径 / 长度 缩放，-Z 对准飞行方向）
static func shell_mesh() -> ArrayMesh:
	if _shell_mesh == null:
		_shell_mesh = _rev_mesh(false)
	return _shell_mesh


## 彗星形壳：鼻尖在原点，先鼓到最大半径 1（大约在三分之一处）再收成一根尾巴，长 1。贴身的等离子鞘用它 ——
## 光线从鼻尖绕过身体、在身后收拢到拖尾上（抛物面那种一直张开的，追在身后看是一把往镜头摊开的扫帚）
static func comet_mesh() -> ArrayMesh:
	if _comet_mesh == null:
		_comet_mesh = _rev_mesh(true)
	return _comet_mesh


## 彗星形的半径（v = 0 鼻尖 → 1 尾尖）；fl_veil.gdshader 里 shape = 1 用的是同一条式子
static func comet_r(v: float) -> float:
	return pow(maxf(sin(PI * pow(clampf(v, 0.0, 1.0), 0.62)), 0.0), 0.8)


static func _rev_mesh(comet: bool) -> ArrayMesh:
	var segs := 48      # 轮廓上那道细亮边是按法线算的：分段少了细线会断成一截一截
	var rings := 28 if comet else 16
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rings + 1:
		var v := float(j) / float(rings)
		var r := comet_r(v) if comet else pow(v, 0.55)
		var dr := (comet_r(v + 0.004) - comet_r(v - 0.004)) / 0.008 if comet else 0.55 * pow(maxf(v, 0.004), -0.45)
		for i in segs + 1:
			var a := TAU * float(i) / float(segs)
			vs.append(Vector3(cos(a) * r, sin(a) * r, v))
			ns.append(Vector3(cos(a), sin(a), -dr).normalized())
			uvs.append(Vector2(float(i) / float(segs), v))
	for j in rings:
		for i in segs:
			var a0 := j * (segs + 1) + i
			var b0 := a0 + segs + 1
			idx.append_array(PackedInt32Array([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 每帧：c 身体中心、dir 飞行方向、heat 0 ~ 1、tier 段位、spd 速度（米 / 秒）、show 画不画（人看不见 / 没热度时 false）
func drive(dt: float, c: Vector3, dir: Vector3, heat: float, tier: int, spd: float, show: bool) -> void:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var on := show and heat > 0.04
	shown = on
	stage = 0
	_age_tail(dt)
	_at = c
	_fwd = d
	_tick_puffs(dt, c, d)
	_puff_cd -= dt
	if not on:
		_heat_was = 0.0
		_warp.visible = false
		_shell.visible = false
		_cap.visible = false
		_embers.emitting = false
		_light.visible = false
		_last = Vector3.INF
		_build_tail(Vector3.INF)
		return
	var tr := T.tier(tier)
	var size := float(tr["size"])
	# 飞得快镜头会拉远：光跟着放大一些，远看也还是一层光裹着人（不然人成了一个点、光成了一根线）
	var cam3 := get_viewport().get_camera_3d()
	if cam3 != null:
		_cam_d = cam3.global_position.distance_to(c)
		size *= lerpf(1.0, clampf(_cam_d / 9.0, 1.0, 4.0), 0.6)
	size = minf(size, 5.0)      # 高段位镜头拉到三十多米、视野也更宽：补偿要跟得上，不然段位越高光在屏幕上反而越小
	# hot：点燃的程度 0 ~ 1（没到 IGNITE 是 0：只有白色气流）
	var hot := clampf((heat - T.IGNITE) / (1.0 - T.IGNITE), 0.0, 1.0)
	var lit := smoothstep(T.IGNITE - 0.05, T.IGNITE + 0.05, heat)
	stage = 1 if heat < T.IGNITE else (2 if heat < T.BLAZE else 3)
	var air: Array = T.PALS[0]
	var pal: Array = T.pal(tier)
	# 光幕只取前三色，第四种墨边不参与混色，省去每帧临时数组。保留原插值顺序供星点和水汽共用。
	var c_core := (air[0] as Color).lerp(pal[0] as Color, lit)
	var flame := (air[1] as Color).lerp(pal[1] as Color, lit)
	var c_deep := (air[2] as Color).lerp(pal[2] as Color, lit)
	var c_hot := c_core.lerp(flame, 0.55)
	var c_body := flame.lerp(c_deep, 0.4)
	var refresh := heat != _mat_heat or tier != _mat_tier or Vfx.lite != _mat_lite
	_mat_heat = heat
	_mat_tier = tier
	_mat_lite = Vfx.lite
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.BACK
	var bs := Basis.looking_at(d, up)      # 本地 -Z = 飞行方向，+Z = 身后
	var vap := clampf(heat / T.IGNITE, 0.0, 1.0)
	var nose := c + d * (NOSE + 0.3 * size)
	var show_k := clampf(heat / 0.12, 0.0, 1.0)
	# 前面短的一口：拳头前一道弓形细线（侧面看是弓形激波，背后看是围着人的一圈细光环），点燃后鼻尖一小团光
	var cr := lerpf(0.72 + 0.2 * vap, 0.95 + 0.4 * hot, lit) * size
	var cl := lerpf(0.85 + 0.2 * vap, 1.2 + 0.7 * hot, lit) * size
	_cap.visible = true
	_cap.global_transform = Transform3D(bs * Basis.from_scale(Vector3(cr, cr, cl)), nose)
	_m_cap.set_shader_parameter("dims", Vector2(cr, cl))
	# 尺寸、机位、位置与行程仍逐帧跟随，只有依赖热度、段位和精简档的参数可以复用。
	if refresh:
		_paint(_m_cap, c_core, c_hot, c_body, c_deep)
		_m_cap.set_shader_parameter("arc", lerpf(0.55 + 0.25 * vap, 0.9 + 0.3 * hot, lit))
		_m_cap.set_shader_parameter("veil", lerpf(0.35, 0.6 + 0.3 * hot, lit))
		_m_cap.set_shader_parameter("tip", lit * (0.45 + 0.75 * hot))
		_m_cap.set_shader_parameter("silk", lerpf(0.25 * vap, 0.7 + 0.5 * hot, lit))
		_m_cap.set_shader_parameter("flow", 2.6 + 2.6 * heat)
		_m_cap.set_shader_parameter("alpha", show_k)
	_m_cap.set_shader_parameter("body_pos", c)
	# 贴身的彗星形鞘：丝 / 光线 / 激波环从鼻尖绕过身体，在身后收拢到拖尾上；越热越长、线越多；气流档只有几根白线
	# （细长的一枚：半径只有前面那口碗的一半。做得和碗一样粗的话，镜头拉远、整体放大以后是罩在人身上的一个大泡）
	var rad := cr * lerpf(0.5, 0.55 + 0.08 * hot, lit)
	var ln := lerpf(3.2 + 1.4 * vap, 6.0 + 7.0 * hot, lit) * size
	ln = minf(ln, maxf(4.0, _cam_d * 0.85))      # 追在身后看时尾巴是冲着镜头的：别伸过镜头
	_shell.visible = true
	_shell.global_transform = Transform3D(bs * Basis.from_scale(Vector3(rad, rad, ln)), nose - d * (0.08 * cr))
	_m_shell.set_shader_parameter("dims", Vector2(rad, ln))
	# 鞘上不画轮廓线、几乎不画幕：只留顺着它流的丝、光线和小环 —— 画了轮廓就成了罩在人身上的一枚蛋壳
	if refresh:
		_paint(_m_shell, c_core, c_hot, c_body, c_deep)
		_m_shell.set_shader_parameter("arc", 0.0)
		_m_shell.set_shader_parameter("veil", lerpf(0.015, 0.025 + 0.02 * hot, lit))
		_m_shell.set_shader_parameter("silk", lerpf(0.3 * vap, 0.8 + 0.5 * hot, lit))
		_m_shell.set_shader_parameter("rings", 0.0 if Vfx.lite else roundf(lerpf(2.0, 3.0 + 4.0 * hot, lit)))
		_m_shell.set_shader_parameter("rays", roundf(lerpf(4.0 + 2.0 * vap, 5.0 + 5.0 * hot, lit) * (0.6 if Vfx.lite else 1.0)))
		_m_shell.set_shader_parameter("ray_k", lerpf(0.6, 0.85 + 0.25 * hot, lit))
		_m_shell.set_shader_parameter("motes", 0.0)      # 星点交给身后的粒子：贴在壳上的离远了只剩一片颗粒
		_m_shell.set_shader_parameter("reach", lerpf(0.7 + 0.1 * vap, 0.86 + 0.1 * hot, lit))
		_m_shell.set_shader_parameter("flow", 2.8 + 3.2 * heat)
		_m_shell.set_shader_parameter("alpha", show_k)
	# 追在身后看时尾巴冲着镜头：按镜头离人多远慢慢淡掉，不是到跟前一刀切
	_m_shell.set_shader_parameter("near_a", maxf(4.0, _cam_d * 0.3))
	_m_shell.set_shader_parameter("near_b", maxf(12.0, _cam_d * 0.8))
	_m_shell.set_shader_parameter("body_pos", c)
	_size = size
	_col = c_body
	# 空间扰动：最外面一口大的。激波面上把背后的画面往外挤一下，一圈圈波往后荡（手机档不画）
	_warp.visible = not Vfx.lite
	if _warp.visible:
		var wr := cr * lerpf(1.35, 1.55, lit)
		var wl := lerpf(3.0, 5.0 + 4.0 * hot, lit) * size
		wl = minf(wl, maxf(4.0, _cam_d * 0.7))
		_warp.global_transform = Transform3D(bs * Basis.from_scale(Vector3(wr, wr, wl)), nose + d * (0.3 * cr))
		_m_warp.set_shader_parameter("dims", Vector2(wr, wl))
		_m_warp.set_shader_parameter("tint", c_body)
		_m_warp.set_shader_parameter("power", show_k * lerpf(0.45 + 0.25 * vap, 1.0, lit))
		_m_warp.set_shader_parameter("strength", lerpf(0.07, 0.13 + 0.12 * hot, lit) * lerpf(1.0, size, 0.7))
		_m_warp.set_shader_parameter("flow", 2.6 + 3.0 * heat)
		_m_warp.set_shader_parameter("reach", lerpf(0.7, 0.85, lit))
		_m_warp.set_shader_parameter("body_pos", c)
		_m_warp.set_shader_parameter("body_r", 0.9)
	# 音爆：热度冲过「点燃」/「整团」那一下，腰上炸开一圈水汽锥（整团那一下再荡开一圈空间波动）；
	# 一直在超音速（整团燃烧）时每隔一会儿再甩一小圈 —— 别人的角色（remote_player.gd）也走这里，不用另发包
	if float(tr["boom"]) > 0.0:
		var bk := clampf(float(tr["boom"]), 0.3, 1.3)
		if _heat_was < T.BLAZE and heat >= T.BLAZE and _puff_cd <= 0.0:
			puff(1.0 * bk, c, d, size, c_body)
			Vfx.space_ring(c - d * 0.5 * size, (3.0 + 1.6 * bk) * lerpf(1.0, size, 0.6), c_body, 0.5, 0.035 + 0.015 * bk)
			_puff_cd = PUFF_CD
			_pulse_t = 1.2
		elif _heat_was < T.IGNITE and heat >= T.IGNITE and _puff_cd <= 0.0:
			puff(0.7 * bk, c, d, size, c_body)
			_puff_cd = PUFF_CD
		elif stage == 3:
			_pulse_t -= dt
			if _pulse_t <= 0.0:
				_pulse_t = lerpf(1.5, 0.9, hot) * (1.6 if Vfx.lite else 1.0) * randf_range(0.85, 1.15)
				puff(0.42 * bk, c, d, size, c_body)
	_heat_was = heat
	# 星点：点燃后才甩
	_embers.emitting = lit > 0.5
	if _embers.emitting:
		_embers.global_transform = Transform3D(bs, c - d * 0.4)
		_embers.emission_sphere_radius = 0.4 * rad
		var gs := sqrt(size)
		_embers.scale_amount_min = 0.35 * gs
		_embers.scale_amount_max = (0.8 + 0.4 * hot) * gs
		_embers.initial_velocity_min = 2.0 + 3.0 * hot
		_embers.initial_velocity_max = 6.0 + 8.0 * hot
		_embers.lifetime = 0.45 + 0.35 * hot
		if _pal_i != int(tr["pal"]) or absf(_hot - hot) > 0.15:
			_pal_i = int(tr["pal"])
			_hot = hot
			var g := Gradient.new()
			g.set_color(0, _vc(c_core, 1.0))
			g.set_color(1, _vc(c_deep, 0.0))
			g.add_point(0.4, _vc(c_hot, 0.9))
			g.add_point(0.75, _vc(c_body, 0.5))
			_embers.color_ramp = g
	# 一点暖光（手机档不要动态点光）
	_light.visible = Vfx.lights and lit > 0.1
	if _light.visible:
		_light.global_position = c + d * 0.8
		_light.light_color = c_body
		_light.light_energy = (0.4 + 1.0 * hot) * lit
		_light.omni_range = (4.5 + 3.5 * hot) * size
	# 拖尾：气流档一根细白线，点燃后带段位色、拖得更长、绕上一到三股细丝、身后落星点
	var thick := sqrt(size)
	_width = TRAIL_W * thick
	_keep = lerpf(0.3, 0.42 + 0.28 * hot, lit)
	_max_len = lerpf(5.0, 8.0 + 9.0 * hot, lit) * lerpf(1.0, size, 0.7)
	_m_tail.set_shader_parameter("width", _width)
	_m_tail.set_shader_parameter("len", _max_len)
	_m_tail.set_shader_parameter("thick", thick)
	if refresh:
		_paint(_m_tail, c_core, c_hot, c_body, c_deep)
		_m_tail.set_shader_parameter("power", show_k * lerpf(0.75, 1.0, lit))
		_m_tail.set_shader_parameter("strands", lerpf(1.0, float(STRANDS[clampi(tier, 0, STRANDS.size() - 1)]), lit) if not Vfx.lite else 1.0)
		_m_tail.set_shader_parameter("motes", lit * (0.6 + 0.6 * hot))
	var tail_at := c - d * 0.75
	if _last.x != INF:
		_travel = fposmod(_travel + minf(_last.distance_to(tail_at), 20.0), TRAVEL_WRAP)
	_last = tail_at
	_m_tail.set_shader_parameter("travel", _travel)
	var step := maxf(TRAIL_STEP, _max_len / float(TRAIL_PTS)) * (2.0 if Vfx.lite else 1.0)
	if _pts.is_empty() or _pts[_pts.size() - 1].distance_to(tail_at) >= step:
		_pts.append(tail_at)
		_ages.append(0.0)
	_build_tail(tail_at)
	# 速度线：身边偶尔甩出一道细白线，顺着飞的方向（身周的光线已经在壳上画了，这里只留稀稀的几道）
	_line_t -= dt
	if _line_t <= 0.0 and spd > 12.0:
		_line_t = lerpf(0.16, 0.07, heat) * (2.0 if Vfx.lite else 1.0)
		var side := d.cross(up).normalized()
		var uu := side.cross(d).normalized()
		var a := randf() * TAU
		var o := (side * cos(a) + uu * sin(a)) * randf_range(1.0, 1.8 + 1.2 * heat) * size
		Vfx._slash(c + o - d * randf_range(1.0, 4.0), d, Color.WHITE.lerp(c_hot, 0.5 * lit), randf_range(3.0, 6.0 + 4.0 * heat), 0.03, 0.14)


## 加力踩下去那一下（fl_ctl.gd 调）：照上一帧的位置 / 方向 / 大小甩一小圈水汽
func burst(k: float) -> void:
	puff(k, _at, _fwd, _size, _col)


## 一个水汽锥：从腰上炸开、往后张、被甩到身后、散成絮（k = 多大多浓，1 = 冲过整团燃烧那一下）
func puff(k: float, c: Vector3, d: Vector3, size: float, col: Color) -> void:
	if Vfx.mute >= 1 or _puffs.size() >= 4:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = shell_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.2, -1.2, -0.2), Vector3(2.4, 2.4, 1.4))
	var m := ShaderMaterial.new()
	m.shader = SH_VAPOR
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("power", lerpf(0.5, 0.9, clampf(k, 0.0, 1.0)))
	# 它是往身后（追着看时就是往镜头）漂的：按镜头离人多远提前淡掉，别糊到镜头上成一屏白
	m.set_shader_parameter("near_a", maxf(3.0, _cam_d * 0.3))
	m.set_shader_parameter("near_b", maxf(9.0, _cam_d * 0.7))
	mi.material_override = m
	add_child(mi)
	puffs_n += 1
	_puffs.append({"mi": mi, "m": m, "t": 0.0, "dur": 0.42 + 0.3 * minf(k, 1.2), "r0": (0.7 + 0.45 * minf(k, 1.0)) * size, "l0": (1.3 + 0.9 * minf(k, 1.0)) * size,
			"off": 0.9 * size, "drift": (2.2 + 2.6 * k) * size})
	_tick_puffs(0.0, c, d)


func _tick_puffs(dt: float, c: Vector3, d: Vector3) -> void:
	if _puffs.is_empty():
		return
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.BACK
	var bs := Basis.looking_at(d, up)
	var i := 0
	while i < _puffs.size():
		var o: Dictionary = _puffs[i]
		var t := float(o["t"]) + dt
		o["t"] = t
		var e := t / float(o["dur"])
		var mi: MeshInstance3D = o["mi"]
		if e >= 1.0 or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_puffs.remove_at(i)
			continue
		var ee := 1.0 - pow(1.0 - e, 2.2)      # 炸开快、收尾慢
		var r := float(o["r0"]) * (1.0 + 1.15 * ee)
		var l := float(o["l0"]) * (1.0 + 0.9 * ee)
		mi.global_transform = Transform3D(bs * Basis.from_scale(Vector3(r, r, l)), c + d * (float(o["off"]) - float(o["drift"]) * ee))
		(o["m"] as ShaderMaterial).set_shader_parameter("age", e)
		i += 1


func _paint(m: ShaderMaterial, c_core: Color, c_hot: Color, c_body: Color, c_deep: Color) -> void:
	m.set_shader_parameter("c_core", c_core)
	m.set_shader_parameter("c_hot", c_hot)
	m.set_shader_parameter("c_body", c_body)
	m.set_shader_parameter("c_deep", c_deep)


func _vc(c: Color, a: float) -> Color:
	var o := MeshLib.vcol(c)
	return Color(o.r, o.g, o.b, a)


func _age_tail(dt: float) -> void:
	for i in _ages.size():
		_ages[i] += dt
	var drop := 0
	while drop < _ages.size() and _ages[drop] > _keep:
		drop += 1
	var acc := 0.0
	for i in range(_pts.size() - 1, drop, -1):
		acc += _pts[i].distance_to(_pts[i - 1])
		if acc > _max_len:
			drop = maxi(drop, i - 1)
			break
	if drop > 0:
		_pts = _pts.slice(drop)
		_ages = _ages.slice(drop)


## 拖尾的带子（朝镜头、等宽；粗细 / 收尖都在着色器里。head = 这一帧的头，INF = 不再落新点、只把剩下的画完）
func _build_tail(head: Vector3) -> void:
	# 带头可能还没到落点间距。只把它当本帧最后一个点，免得每次绘制都复制整条轨迹和年龄。
	var kept := _pts.size()
	var extra := head.x != INF and (kept == 0 or _pts[kept - 1].distance_to(head) > 0.02)
	var n := kept + int(extra)
	if n < 2:
		# 刚退到一个点时仍须撤下上一帧的带子，之后待机不再清空网格。
		if _im.get_surface_count() > 0:
			_im.clear_surfaces()
		return
	_im.clear_surfaces()
	var last := head if extra else _pts[kept - 1]
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else last + Vector3(0.0, 2.0, 6.0)
	var lo := _pts[0]
	var hi := _pts[0]
	var from_head := PackedFloat32Array()
	from_head.resize(n)
	from_head[n - 1] = 0.0
	var next := last
	for i in range(n - 2, -1, -1):
		from_head[i] = from_head[i + 1] + _pts[i].distance_to(next)
		next = _pts[i]
	var hw := _width * 0.5
	var side := Vector3.ZERO
	# 朝镜头来的那一段淡掉（按镜头离人多远算：追在身后看时尾巴是冲着镜头的，不收会在屏幕下半边摊成一大片）
	var cut := maxf(NEAR_CUT, _cam_d * 0.3)
	var fade := maxf(NEAR_FADE, _cam_d * 0.45)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _m_tail)
	for i in n:
		var p := last if i == n - 1 else _pts[i]
		var tg := (last if i >= n - 2 else _pts[i + 1]) - _pts[maxi(i - 1, 0)]
		var sd := tg.cross(eye - p)
		if sd.length_squared() > 1e-8:
			side = sd.normalized() * hw
		elif side == Vector3.ZERO:
			side = Vector3.UP * hw
		var nk := clampf((p.distance_to(eye) - cut) / fade, 0.0, 1.0)
		var age := _ages[i] if i < kept else 0.0
		var u := maxf(clampf(age / maxf(_keep, 0.01), 0.0, 1.0), clampf(from_head[i] / _max_len, 0.0, 1.0))
		var vc := Color(1.0, 1.0, 1.0, nk * nk)
		_im.surface_set_color(vc)
		_im.surface_set_uv(Vector2(u, 0.0))
		_im.surface_add_vertex(p - side)
		_im.surface_set_color(vc)
		_im.surface_set_uv(Vector2(u, 1.0))
		_im.surface_add_vertex(p + side)
		lo = lo.min(p)
		hi = hi.max(p)
	_im.surface_end()
	_tail.custom_aabb = AABB(lo - Vector3.ONE * _width, hi - lo + Vector3.ONE * _width * 2.0)
