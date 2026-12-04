extends Node3D
## 渡劫 / 突破时打坐的人身周的空间波动（tribulation.gd 用）。
## 2026-12-03 第一版是几张三色阶硬切的旋臂面片（脚下圆盘 / 锥壁 / 气碗 / 灵气柱）——
## 2026-12-03 晚用户：「我不要那种漫画风的彩带特效，我只需要有空间波动的视觉效果即可」，面片全删（shaders/qi_vortex.gdshader 一并删了）。
## 现在**只有空间波动**（shaders/space_wave.gdshader，和攒气 / 觉醒的 qi_fx.gd 同一种）：
##   · 常驻几层水平摆着的波动片（脚下 / 腰上 / 头顶，高档位外面再罩一大圈），细波一直往人身上收，片盖住的画面跟着折射挪动
##   · 每隔一会儿自己「吸」一口：一道波前从外沿收到身上（档位越高越频）
##   · pulse()：聚气的一拍 / 成功往外一荡 —— 常驻片上的波前走一趟，外面再叠一圈一次性的大波（QiFx.wave）
##   · 档位 tier = 要突破到的境界（1 筑基 … 7 大乘），越高越强：半径 4 → 7.5 米、扭得更狠、层数更多、吸得更勤
##   · 手机档（Vfx.lite，兼容渲染器不读屏幕，画明暗波纹线）：只留脚下 + 腰上两层
## 不开自己的时钟：power（浓淡，0 = 看不见）由外面每帧给，tick(dt) 由外面调（雷劫按真实时间走，顿帧时不停）。
## 故意不写 class_name：用 preload 引用。

const WAVE := preload("res://shaders/space_wave.gdshader")
const QiFx := preload("res://scripts/qi_fx.gd")
const JADE := Color(0.55, 0.95, 0.88)

var tier := 1
var tint := Color(0.72, 0.9, 1.0)      # 这一劫的雷色：波峰上那一点点亮色往它那边偏
var power := 0.0
var lite := false

var radius := 4.0
var body := JADE
var _layers: Array = []                # [材质, 扭曲强度, 满浓度时的 power, 自转速度]
var _boost := 0.0                      # 一拍之后扭得更狠一下，慢慢落回去
var _pulse_t := -1.0
var _pulse_dur := 0.7
var _pulse_in := true
var _pulse_k := 1.0
var _breath := 0.0                     # 距下一次自己「吸」一口还有多久


func _ready() -> void:
	var k := clampf(float(tier - 1) / 6.0, 0.0, 1.0)
	radius = lerpf(4.0, 7.5, k)
	body = Color.WHITE.lerp(JADE.lerp(tint, 0.35), 0.6)
	var s := lerpf(0.05, 0.11, k)
	# 脚下（人盘腿坐着，节点在臀部附近）
	_add(radius, -0.55, s, 0.08, 1.0, 0.12)
	# 腰上一层小一点的：两层错开，看得出是围着人的一团空间在扭，不是地上一张片；中间留大一点的空，不把人本身扭花
	_add(radius * 0.62, 0.75, s * 0.85, 0.2, 0.9, -0.18)
	if not lite:
		if tier >= 3:
			_add(radius * 0.42, 1.95, s * 0.75, 0.26, 0.8, 0.25)
		if tier >= 5:
			# 炼虚起外面再罩一大圈（压得低一点，镜头正面看是脚下大片地面在荡）
			_add(radius * 1.6, -1.3, s * 0.7, 0.05, 0.75, -0.08)
		if tier >= 6:
			_add(radius * 0.28, 3.0, s * 0.7, 0.3, 0.7, 0.35)
	_breath = 0.6
	tick(0.0)


func _add(r: float, y: float, strength: float, hole: float, a: float, rate: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = WAVE
	m.render_priority = -90
	m.set_shader_parameter("tint", body)
	m.set_shader_parameter("power", 0.0)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("calm", 1.0)
	m.set_shader_parameter("flow_dir", -1.0)          # 细波一直往人身上收
	m.set_shader_parameter("pulse", 0.5)
	m.set_shader_parameter("front_k", 0.0)
	m.set_shader_parameter("hole", hole)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	# 面片的法线（本地 +Z）朝天：平躺
	mi.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).rotated(Vector3.UP, randf() * TAU), Vector3(0.0, y, 0.0))
	add_child(mi)
	_layers.append([m, strength, a, rate, mi])


## 一拍：常驻的几层上走一道波前（inward = 从外沿收到身上，否则从身上荡出去）+ 外面一圈一次性的大波 + 扭得更狠一下。strength 0..1
func pulse(strength := 1.0, inward := true) -> void:
	_start_front(0.75 if inward else 0.6, inward, 1.0)
	_boost = maxf(_boost, 0.35 + 0.5 * strength)
	_breath = maxf(_breath, 1.0)
	if not QiFx.ok():
		return
	var r := radius * (1.2 + 0.4 * strength)
	QiFx.wave(global_position + Vector3(0.0, -0.3, 0.0), r, body, _pulse_dur, inward, 0.06 + 0.006 * float(tier))
	# 合体起最外面再荡一大圈
	if tier >= 6 and not lite:
		QiFx.wave(global_position + Vector3(0.0, -0.9, 0.0), r * 1.6, body, _pulse_dur * 1.2, inward, 0.05, 0.12)


func _start_front(dur: float, inward: bool, k: float) -> void:
	_pulse_t = 0.0
	_pulse_dur = dur
	_pulse_in = inward
	_pulse_k = k


func tick(dt: float) -> void:
	_boost = maxf(_boost - dt * 0.9, 0.0)
	var p := clampf(power, 0.0, 1.4)
	# 自己一口口地吸：档位越高越勤（拍子 / 外荡正在走的时候不插进来）
	if p > 0.3 and _pulse_t < 0.0:
		_breath -= dt
		if _breath <= 0.0:
			_breath = lerpf(1.7, 0.95, clampf(float(tier - 1) / 6.0, 0.0, 1.0))
			_start_front(0.9, true, 0.55)
	var pv := 0.5
	var fk := 0.0
	if _pulse_t >= 0.0:
		_pulse_t += dt
		var u := _pulse_t / _pulse_dur
		if u >= 1.0:
			_pulse_t = -1.0
		else:
			pv = lerpf(0.95, 0.08, u * u) if _pulse_in else lerpf(0.08, 1.0, 1.0 - (1.0 - u) * (1.0 - u))
			fk = _pulse_k * sin(u * PI)
	visible = p > 0.004
	for l: Array in _layers:
		var m := l[0] as ShaderMaterial
		m.set_shader_parameter("power", clampf(p, 0.0, 1.0) * float(l[2]))
		m.set_shader_parameter("strength", float(l[1]) * (0.7 + 0.3 * clampf(p, 0.0, 1.0) + 0.9 * _boost + 0.5 * maxf(p - 1.0, 0.0)))
		m.set_shader_parameter("pulse", pv)
		m.set_shader_parameter("front_k", fk)
		(l[4] as Node3D).rotate_y(dt * float(l[3]))
