extends Node3D
## 渡劫 / 突破时绕着打坐的人转的灵气旋涡（2026-12-03，tribulation.gd 用）。
## 用户原话：「玩家飞到半空中打坐，镜头正对着突破的玩家，周围有灵气波动，随着突破等级越高，这个特效越强」，
## 参考视频里是一股股青白的灵气绕着打坐的人盘成旋涡、一拍一拍往里收。
## 做法（守 qi_fx.gd 头上那条教训：主体是由外朝内的空间波动，不堆粒子）：
##   · 每一拍 pulse()：一圈空间波动从外面收到身上（QiFx.wave，项目的招牌），旋涡的带子上同时走一道亮波
##   · 旋涡本体 = 几张面片共用 shaders/qi_vortex.gdshader（动漫渲染：暗边 / 本色 / 白芯三个色阶硬切）：
##       脚下一张平躺的圆盘（旋臂从外沿拧到中心）、身周一圈往头顶收的锥壁（带子斜着往上爬；朝镜头的那面画得很淡，不糊人）
##   · 档位 tier = 要突破到的境界（1 筑基 … 7 大乘），越高越强：
##       半径 3.6 → 6.6 米、旋臂 3 → 6 股、转得更快、带子更宽；主体一直是青玉色，
##       结丹起外面多一张反着转的雷色大圆盘；元婴起多一圈往外翻的雷色气碗；化神起一根通到劫云的雷色灵气柱，越高越粗
##       （雷色不往青玉里混：混出来发灰；带子变宽靠放低起显门槛，白芯不跟着涨 —— 第一版高档位整片泛白糊屏）
##   · 手机档（Vfx.lite）：不要气碗、波动不叠层，其余照旧（都是几张面片、一个像素两次查贴图）
## 不开自己的时钟：power（浓淡，0 = 看不见）由外面每帧给，tick(dt) 由外面调（雷劫按真实时间走，顿帧时不停）。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/qi_vortex.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const QiFx := preload("res://scripts/qi_fx.gd")
const JADE := Color(0.38, 0.96, 0.80)

var tier := 1
var tint := Color(0.72, 0.9, 1.0)      # 这一劫的雷色：灵气的青往它那边偏一点
var power := 0.0
var lite := false

var radius := 4.0
var body := JADE
var _parts: Array = []                 # [材质, 转速倍率（带方向）, 满浓度时的 alpha]
var _spin := 0.0
var _boost := 0.0                      # 一拍之后鼓一下，慢慢落回去
var _pulse_t := -1.0
var _pulse_dur := 0.7
var _pulse_in := true


func _ready() -> void:
	var k := clampf(float(tier - 1) / 6.0, 0.0, 1.0)
	radius = lerpf(3.6, 6.6, k)
	# 主体始终是青玉色（参考视频的青白灵气）；这一劫的雷色不往里混（混出来是发灰的橄榄绿），
	# 而是单独给外圈 / 气碗 / 灵气柱用，提到高饱和：档位越高，青玉外面裹的那层雷色越多
	body = JADE.lerp(Color(0.3, 0.9, 1.0), 0.25 * k)
	var core := Color.WHITE.lerp(body, 0.1)
	var dark := Color(0.02, body.g * 0.36, body.b * 0.5)
	var acc := Color.from_hsv(tint.h, clampf(maxf(tint.s, 0.5) * 1.15, 0.0, 0.9), 1.0)
	var acc_core := Color.WHITE.lerp(acc, 0.25)
	var acc_dark := Color.from_hsv(acc.h, 0.9, 0.42)
	var arms := 3 + int(floorf(float(tier) * 0.5))
	var fill := 0.46 + 0.16 * k
	var h := lerpf(2.8, 4.4, k)
	# 外面反着转的大圆盘（结丹起，雷色）
	if tier >= 2:
		_add(_disc(radius * 1.35, -0.35), {"arms": arms + 2, "twist": 1.4, "fill": fill - 0.14, "body": acc, "core": acc_core, "dark": acc_dark},
				-0.55, 0.72, -3)
	# 脚下的圆盘
	_add(_disc(radius, 0.12), {"arms": arms, "twist": 2.6, "fill": fill, "body": body, "core": core, "dark": dark}, 1.0, 0.94, -2)
	# 贴身一小圈转得快的（亮一档）：近处有层次，不是一张薄片
	_add(_disc(maxf(radius * 0.5, 2.0), 0.42), {"arms": 3, "twist": 1.9, "fill": fill + 0.04, "body": body.lightened(0.3), "core": Color.WHITE, "dark": body.darkened(0.4)},
			1.9, 0.9, -1)
	# 往外翻的气碗（元婴起，雷色）
	if tier >= 3 and not lite:
		_add(_cone(radius * 0.3, radius * 1.1, 0.0, h * 0.5), {"arms": arms, "twist": 1.8, "fill": fill - 0.12, "shell": 1.0, "front_a": 0.25,
				"body": acc, "core": acc_core, "dark": acc_dark}, -0.8, 0.6, -1)
	# 身周往头顶收的锥壁
	_add(_cone(minf(radius * 0.8, 3.6), 0.55, -0.2, h), {"arms": 4, "twist": 2.6, "fill": fill + 0.04, "shell": 1.0, "front_a": 0.28,
			"body": body, "core": core, "dark": dark}, 1.3, 0.84, 0)
	# 通到劫云的灵气柱（化神起，越高越粗；雷色）
	if tier >= 4:
		var top := 26.0 + 2.0 * float(tier)
		_add(_cone(0.9 + 0.12 * float(tier - 4), 1.6 + 0.5 * float(tier - 4), 1.2, top), {"arms": 2, "twist": 9.0, "fill": 0.36 + 0.05 * float(tier - 4),
				"shell": 1.0, "front_a": 1.0, "env_lo": 0.03, "body": acc, "core": acc_core, "dark": acc_dark}, 2.2, 0.7, 1)
	tick(0.0)


func _add(mi: MeshInstance3D, p: Dictionary, rate: float, a: float, prio: int) -> void:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = prio
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_core", p["core"])
	m.set_shader_parameter("col_body", p["body"])
	m.set_shader_parameter("col_dark", p["dark"])
	m.set_shader_parameter("arms", float(p["arms"]))
	m.set_shader_parameter("twist", float(p["twist"]))
	m.set_shader_parameter("fill", float(p["fill"]))
	m.set_shader_parameter("shell", float(p.get("shell", 0.0)))
	m.set_shader_parameter("front_a", float(p.get("front_a", 1.0)))
	m.set_shader_parameter("env_lo", float(p.get("env_lo", 0.2)))
	m.set_shader_parameter("spin", 0.0)
	m.set_shader_parameter("alpha", 0.0)
	m.set_shader_parameter("pulse", -1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	add_child(mi)
	_parts.append([m, rate, a, float(p["fill"])])


## 平躺的圆盘：半径 r 米，离节点原点高 y
func _disc(r: float, y: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0.0, y, 0.0))
	return mi


## 一圈锥壁：底下半径 r0（高 y0）、顶上半径 r1（高 y1）。UV.x 绕一圈、UV.y 从底到顶；朝外的那面是正面
func _cone(r0: float, r1: float, y0: float, y1: float, seg := 40) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var u0 := float(i) / float(seg)
		var u1 := float(i + 1) / float(seg)
		var a0 := u0 * TAU
		var a1 := u1 * TAU
		var b0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		for v: Array in [[b0, u0, 0.0], [b1, u1, 0.0], [t1, u1, 1.0], [b0, u0, 0.0], [t1, u1, 1.0], [t0, u0, 1.0]]:
			st.set_uv(Vector2(float(v[1]), float(v[2])))
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	return mi


## 一拍：一圈空间波动（inward = 从外面收到身上，否则从身上荡出去）+ 带子上一道亮波 + 旋涡鼓一下。strength 0..1
func pulse(strength := 1.0, inward := true) -> void:
	_pulse_t = 0.0
	_pulse_dur = 0.75 if inward else 0.6
	_pulse_in = inward
	_boost = maxf(_boost, 0.35 + 0.45 * strength)
	if not QiFx.ok():
		return
	var c := Color.WHITE.lerp(body, 0.75)
	var r := radius * (1.15 + 0.35 * strength)
	QiFx.wave(global_position + Vector3(0.0, 0.2, 0.0), r, c, _pulse_dur, inward, 0.05 + 0.006 * float(tier))
	# 元婴起腰上再叠一层小一点的（两层错开，看得出是围着人的一团，不是一张片）；手机档不叠
	if tier >= 3 and not lite:
		QiFx.wave(global_position + Vector3(0.0, 1.5, 0.0), r * 0.7, c, _pulse_dur, inward, 0.045, 0.08)
	# 合体起最外面再荡一大圈
	if tier >= 6 and inward:
		QiFx.wave(global_position + Vector3(0.0, -0.3, 0.0), r * 1.7, c, _pulse_dur * 1.2, true, 0.05, 0.12)


func tick(dt: float) -> void:
	_boost = maxf(_boost - dt * 0.9, 0.0)
	var p := clampf(power, 0.0, 1.4)
	_spin += dt * (0.2 + 0.035 * float(tier)) * (0.55 + 0.6 * p + 1.2 * _boost)
	var pv := -1.0
	if _pulse_t >= 0.0:
		_pulse_t += dt
		var u := _pulse_t / _pulse_dur
		if u >= 1.0:
			_pulse_t = -1.0
		else:
			pv = 1.0 - u if _pulse_in else u
	visible = p > 0.004
	for part: Array in _parts:
		var m := part[0] as ShaderMaterial
		m.set_shader_parameter("spin", _spin * float(part[1]))
		m.set_shader_parameter("alpha", clampf(p, 0.0, 1.0) * float(part[2]))
		m.set_shader_parameter("fill", float(part[3]) + 0.16 * _boost + 0.1 * maxf(p - 1.0, 0.0))
		m.set_shader_parameter("pulse", pv)
