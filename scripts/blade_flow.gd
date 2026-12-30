extends Node3D
## 剑武器手里那把刀（2026-12-04）：模型 = Hammer 资源库的 Dao08_ShiKongLieXiDao（时空裂隙刀），去掉原贴图（assets/weapons/dao08.glb，
## _tasks/sword_dao/make_assets.py 生成），刀身改成「流光」着色器 shaders/blade_flow.gdshader；按境界分五档品质（TIERS）。
##
## 和老飞剑（MeshLib.make_sword）一个摆法，所以 Rig / 拖尾 / 残影都不用改：刀尖沿 +Y，握把中心 y = -0.375，刀尖 y = 0.72；
## 第 0 个子节点就是刀身 MeshInstance3D（player_melee 拿它的 mesh 画挥砍残影）。
## meta "blade_mat" 照旧给一份 StandardMaterial3D —— 它不挂在任何网格上，只是给老代码（改剑色 / 觉醒提亮）写，
## 这里每帧读它的 emission_energy_multiplier 当亮度；颜色由品质定，觉醒「赤霄」走 set_awake。
## 模型缺了（没导入）退回老飞剑。
##
## 悬浮（2026-12-04 用户：「刀不要拿到手里，悬浮在玩家旁边，攻击的时候飞出去进攻，然后刀会跟随玩家移动，跟随移动的时候要有一定的滞后感」）：
## set_float(主人) 之后刀的网格 top_level、自己在世界里飞 —— 平时悬在主人右后肩、慢半拍地跟着（FOLLOW_*），一上一下地浮；
## strike() 时飞到出手点、沿挥剑平面扫一刀，再慢慢飘回来。这个节点本身照旧挂在手上（Rig 的 tip_pos / 拖尾的老代码不用动），
## 拖尾改跟 float_point()。主人要有 center() 和 visual（player.gd / remote_player.gd 都有）。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/blade_flow.gdshader")
const Combat := preload("res://scripts/combat.gd")
const MODEL := "res://assets/weapons/dao08.glb"
## 模型本地坐标：刀长沿 Z（刀尖 z≈-106、柄尾 z≈23），太极圆盘 z≈-16；握把中心取 z=4
const GRIP_Z := 4.0
const TIP_Z := -106.18
const X_MIN := -22.13
const X_MAX := 15.75
const Y_GRIP := -0.375
const Y_TIP := 0.98            # 刀比老飞剑长一截（老飞剑刀尖 0.72）：Rig 的 tip 要传这个
const BASE_E := 0.9            # 老代码写的「平时」亮度（player._apply_blade / set_blade_glow 的起点）

## 五档品质（按境界：炼气筑基 / 结丹 / 元婴 / 化神炼虚 / 合体大乘）。颜色是屏幕色（sRGB）
const TIERS: Array = [
	{"name": "寒铁", "base": Color(0.36, 0.38, 0.42), "flow": Color(0.75, 0.86, 0.95), "core": Color(0.95, 0.98, 1.0), "rim": Color(0.6, 0.75, 0.9),
	 "bands": 1.0, "speed": 0.45, "band_w": 0.22, "energy": 0.9, "rim_k": 0.0, "glow_k": 0.0, "sparkle_k": 0.0, "rainbow_k": 0.0, "layer2_k": 0.0},
	{"name": "青锋", "base": Color(0.31, 0.35, 0.41), "flow": Color(0.35, 0.8, 1.0), "core": Color(0.88, 1.0, 1.0), "rim": Color(0.4, 0.8, 1.0),
	 "bands": 1.0, "speed": 0.6, "band_w": 0.26, "energy": 1.2, "rim_k": 0.35, "glow_k": 0.03, "sparkle_k": 0.0, "rainbow_k": 0.0, "layer2_k": 0.0},
	{"name": "紫电", "base": Color(0.33, 0.31, 0.39), "flow": Color(0.66, 0.45, 1.0), "core": Color(0.95, 0.9, 1.0), "rim": Color(0.72, 0.52, 1.0),
	 "bands": 2.0, "speed": 0.7, "band_w": 0.24, "energy": 1.4, "rim_k": 0.5, "glow_k": 0.05, "sparkle_k": 0.0, "rainbow_k": 0.0, "layer2_k": 0.7},
	{"name": "赤金", "base": Color(0.4, 0.35, 0.3), "flow": Color(1.0, 0.66, 0.2), "core": Color(1.0, 0.96, 0.8), "rim": Color(1.0, 0.72, 0.3),
	 "bands": 2.0, "speed": 0.85, "band_w": 0.24, "energy": 1.6, "rim_k": 0.6, "glow_k": 0.07, "sparkle_k": 0.8, "rainbow_k": 0.0, "layer2_k": 0.7},
	{"name": "星辉", "base": Color(0.3, 0.3, 0.36), "flow": Color(0.85, 0.9, 1.0), "core": Color(1.0, 1.0, 1.0), "rim": Color(0.88, 0.85, 1.0),
	 "bands": 2.0, "speed": 1.0, "band_w": 0.26, "energy": 1.8, "rim_k": 0.7, "glow_k": 0.08, "sparkle_k": 1.1, "rainbow_k": 0.8, "layer2_k": 0.9},
]
## 觉醒「赤霄」：刀光转赤红（盖掉品质的颜色，留品质的花样）
const AWAKE := {"flow": Color(1.0, 0.22, 0.2), "core": Color(1.0, 0.85, 0.8), "rim": Color(1.0, 0.3, 0.25), "rainbow_k": 0.0}
## 每档刀光（narmaya_slash）的颜色：[tint, tint_k]；tint_k 0 = 原包的蓝紫
const SLASH_TINT: Array = [
	[Color(0.75, 0.88, 1.0), 0.75], [Color(0.35, 0.8, 1.0), 0.7], [Color(0.62, 0.45, 1.0), 0.45],
	[Color(1.0, 0.7, 0.25), 0.8], [Color(0.85, 0.85, 1.0), 0.35],
]
const SLASH_AWAKE := [Color(1.0, 0.2, 0.16), 0.7]


const FLOAT_SCALE := 1.25        # 悬浮的刀比拿在手里时大一号（看得清）
const REST := Vector3(0.85, 0.5, 0.45)      # 平时悬在哪（主人朝向的本地：右、上、后）
const FOLLOW_POS := 3.2          # 跟随的快慢（越小越拖）：每秒收敛这么多
const FOLLOW_ROT := 4.0
const SWEEP_T := 0.13            # 一刀扫过去用多久（命中落在正中）
const FLY_MIN := 0.035           # 飞过去最少用多久
const HOLD_T := 0.05             # 扫完停一下再回
const RECALL_RATE := 11.0        # 归剑：飞回身边的快慢
const GUIDE_POS := 60.0          # 被招式领着走（guide）时跟得多紧
const GUIDE_ROT := 28.0

var tier := 0
var awake := false
var _mats: Array[ShaderMaterial] = []
var _proxy: StandardMaterial3D
var _mis: Array[MeshInstance3D] = []
var _mesh_xf := Transform3D.IDENTITY
var _owner: Node3D = null
var _floating := false
var _fx := Transform3D.IDENTITY      # 悬浮的刀：原点 = 握把，+Y = 刀尖方向，+X = 刃口
var _snap := true
var _clock := 0.0
var _sk_t := -1.0                    # 出手的计时（<0 = 没在出手）
var _sk_pivot := Vector3.ZERO
var _sk_fwd := Vector3.FORWARD
var _sk_n := Vector3.UP
var _sk_span := 2.6
var _sk_fly := 0.07
var _sk_from := Transform3D.IDENTITY
var _recall_t := 0.0
var _gd_t := 0.0                 # 招式编排领着刀走（guide）：还剩多久，每帧续
var _gd_xf := Transform3D.IDENTITY
var _gd_k := 1.0                 # 领着走时刀放大几倍
var _k_now := 1.0                # 现在的大小倍数（慢慢追上去 / 落回 1）
var _bst := -1.0                 # 上次写进材质的亮度，没变就不重传


## 境界序号 → 品质档
static func tier_of(realm_idx: int) -> int:
	if realm_idx <= 1:
		return 0
	if realm_idx == 2:
		return 1
	if realm_idx == 3:
		return 2
	if realm_idx <= 5:
		return 3
	return 4


## 兵器模型里刃尖的本地 y（给 Rig）：这把刀 Y_TIP，退回老飞剑时 0.72
static func tip_of(w: Node3D) -> float:
	return Y_TIP if w != null and w.has_method("set_tier") else 0.72


## 刀光的颜色（给 narmaya_slash 用）：[tint, tint_k]
static func slash_tint(t: int, aw: bool) -> Array:
	return SLASH_AWAKE if aw else SLASH_TINT[clampi(t, 0, SLASH_TINT.size() - 1)]


## 模型里的网格（不放 static var 缓存：退出时会有资源释放不掉；load 本身有资源缓存）
static func _load_meshes() -> Array:
	var out: Array = []
	if ResourceLoader.exists(MODEL):
		var ps := load(MODEL) as PackedScene
		if ps != null:
			var r := ps.instantiate()
			for n in r.find_children("*", "MeshInstance3D", true, false):
				out.append((n as MeshInstance3D).mesh)
			r.free()
	return out


## 造一把：返回根节点（meta "blade_mat" = 给老代码写的那份材质）。模型缺了退回老飞剑
static func make(glow: Color, realm_idx := 0) -> Node3D:
	var ms := _load_meshes()
	if ms.is_empty():
		return MeshLib.make_sword(glow)
	var root: Node3D = (load("res://scripts/blade_flow.gd") as GDScript).new()
	root._build(glow, ms)
	root.set_tier(tier_of(realm_idx))
	return root


func _build(glow: Color, _meshes: Array) -> void:
	var k := (Y_TIP - Y_GRIP) / (GRIP_Z - TIP_Z)
	# 绕 X 转 +90°：模型的 -Z（刀尖）朝 +Y
	var b := Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * k)
	var xf := Transform3D(b, Vector3(0.0, Y_GRIP + GRIP_Z * k, 0.0))
	for i in _meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes[i]
		mi.transform = xf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("z_grip", GRIP_Z)
		m.set_shader_parameter("z_tip", TIP_Z)
		m.set_shader_parameter("x_min", X_MIN)
		m.set_shader_parameter("x_max", X_MAX)
		m.set_shader_parameter("orb", i == 1)
		mi.material_override = m
		_mats.append(m)
		_mis.append(mi)
		add_child(mi)
	_mesh_xf = xf
	_proxy = StandardMaterial3D.new()
	_proxy.emission_enabled = true
	_proxy.emission = glow
	_proxy.emission_energy_multiplier = BASE_E
	set_meta("blade_mat", _proxy)


func set_tier(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	_apply()


func set_awake(on: bool) -> void:
	if awake == on:
		return
	awake = on
	_apply()


func _apply() -> void:
	var p: Dictionary = (TIERS[tier] as Dictionary).duplicate()
	if awake:
		p.merge(AWAKE, true)
	for m in _mats:
		m.set_shader_parameter("base_col", p["base"])
		m.set_shader_parameter("flow_col", p["flow"])
		m.set_shader_parameter("core_col", p["core"])
		m.set_shader_parameter("rim_col", p["rim"])
		for key: String in ["bands", "speed", "band_w", "energy", "rim_k", "glow_k", "sparkle_k", "rainbow_k", "layer2_k"]:
			m.set_shader_parameter(key, p[key])


func _process(dt: float) -> void:
	if _proxy == null or not is_visible_in_tree():
		_snap = true
		return
	var bst := maxf(_proxy.emission_energy_multiplier / BASE_E, 0.5)
	if bst != _bst:
		_bst = bst
		for m in _mats:
			m.set_shader_parameter("boost", bst)
	if _floating:
		_tick_float(dt)


# ---------- 悬浮 ----------

## 刀离手、悬在 owner 身边（owner = null 收回手上）
func set_float(owner: Node3D) -> void:
	_owner = owner
	_floating = owner != null
	_snap = true
	_sk_t = -1.0
	for mi in _mis:
		mi.top_level = _floating
		if not _floating:
			mi.transform = _mesh_xf


func is_floating() -> bool:
	return _floating and _owner != null and is_instance_valid(_owner)


## 出手：飞到 point 那里沿挥剑平面扫一刀（fwd = 朝哪砍，swing = 刀往哪挥，span = 扫多大的角，度）
## lead = 离命中还有多久（0 = 已经命中了）：飞过去 + 扫一半正好等于 lead；刀扫的那一段跟着顿帧定住（砍进去顿一下）
func strike(point: Vector3, fwd: Vector3, swing: Vector3, span_deg := 150.0, lead := 0.0) -> void:
	if not is_floating():
		return
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var sw := swing - f * swing.dot(f)
	sw = sw.normalized() if sw.length_squared() > 1e-6 else f.cross(Vector3.UP).normalized()
	_sk_fwd = f
	_sk_n = f.cross(sw).normalized()
	_sk_span = deg_to_rad(clampf(span_deg, 60.0, 300.0))
	_sk_pivot = point - f * 0.75 * FLOAT_SCALE
	_sk_fly = maxf(lead - SWEEP_T * 0.5, FLY_MIN)
	_sk_from = _fx
	_sk_t = 0.0
	_recall_t = 0.0


## 领着走（招式编排用，见 heroes/cg_m1.gd：三段御剑、四段人剑合一往下扎）：接下来 sec 秒刀紧跟到 grip（握把的位置）、
## 刀尖朝 dir、放大 k 倍，刀面尽量朝着镜头。每帧续；不续了自己飞回身边。出手扫刀（strike）时扫刀优先
func guide(grip: Vector3, dir: Vector3, sec := 0.12, k := 1.0) -> void:
	if not is_floating():
		return
	var y := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var z := cam.global_position - grip if cam != null else Vector3.BACK
	z -= y * z.dot(y)
	if z.length_squared() < 1e-4:
		z = Vector3.UP - y * y.y
		if z.length_squared() < 1e-4:
			z = Vector3.RIGHT
	z = z.normalized()
	_gd_xf = Transform3D(Basis(y.cross(z).normalized(), y, z), grip)
	_gd_t = maxf(sec, 0.02)
	_gd_k = clampf(k, 0.5, 3.0)


## 归剑：t 秒内飞回身边（比平时跟得紧）
func recall(t := 0.3) -> void:
	_recall_t = maxf(t, 0.15)


func striking() -> bool:
	return _sk_t >= 0.0


## 悬浮的刀身上一点（f：0 = 握把，1 = 刀尖；和 Rig.blade_point 一个意思），给拖尾用
func float_point(f: float) -> Vector3:
	return _fx * (Vector3(0.0, f * (Y_TIP - Y_GRIP), 0.0) * FLOAT_SCALE)


## 扫刀那一刻刀的姿态（u 0~1）
func _strike_xf(u: float) -> Transform3D:
	var e := u * u * (3.0 - 2.0 * u)
	var d := _sk_fwd.rotated(_sk_n, _sk_span * (e - 0.5)).normalized()
	var x := _sk_n.cross(d).normalized()
	var z := x.cross(d).normalized()
	return Transform3D(Basis(x, d, z), _sk_pivot)


func _rest_xf() -> Transform3D:
	var yaw := 0.0
	var vis: Variant = _owner.get("visual")
	if vis is Node3D:
		yaw = (vis as Node3D).global_rotation.y
	var bf := Basis(Vector3.UP, yaw)
	var c: Vector3 = _owner.call("center") if _owner.has_method("center") else _owner.global_position + Vector3.UP
	var bob := Vector3(0.0, sin(_clock * 1.9) * 0.07, 0.0)
	var pos := c + bf * REST + bob
	# 刀尖朝上、往外斜一点、刀面朝后（镜头在身后，看得到整把刀的侧影）、刃口朝外，慢慢地晃
	var b := bf * Basis(Vector3.BACK, -0.22 + sin(_clock * 1.3) * 0.05) * Basis(Vector3.UP, 0.35 + sin(_clock * 0.9) * 0.12)
	# 握把在 pos 下面一截（让刀身中段落在肩旁）
	return Transform3D(b, pos - b.y * 0.45 * FLOAT_SCALE)


func _tick_float(dt: float) -> void:
	if _owner == null or not is_instance_valid(_owner):
		return
	_clock += dt
	var want: Transform3D
	var kp := FOLLOW_POS
	var kr := FOLLOW_ROT
	var direct := false
	if _sk_t >= 0.0:
		_sk_t += dt * Combat.time_scale()
		var fly := _sk_fly
		direct = true
		if _sk_t < fly:
			# 飞过去：从出发时的位置直接插到起扫的姿态（先快后慢），准时到
			var u := clampf(_sk_t / fly, 0.0, 1.0)
			u = 1.0 - (1.0 - u) * (1.0 - u)
			var to := _strike_xf(0.0)
			var q := _sk_from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), u)
			want = Transform3D(Basis(q), _sk_from.origin.lerp(to.origin, u))
		elif _sk_t < fly + SWEEP_T + HOLD_T:
			want = _strike_xf(clampf((_sk_t - fly) / SWEEP_T, 0.0, 1.0))
		else:
			_sk_t = -1.0
			direct = false
			want = _rest_xf()
	elif _gd_t > 0.0:
		# 被招式领着走：跟得很紧（人一秒冲几十米，慢了刀就落在后面）
		_gd_t -= dt
		want = _gd_xf
		kp = GUIDE_POS
		kr = GUIDE_ROT
		if _gd_t <= 0.0:
			_recall_t = maxf(_recall_t, 0.25)
	else:
		want = _rest_xf()
	if _recall_t > 0.0 and _sk_t < 0.0 and _gd_t <= 0.0:
		_recall_t -= dt
		kp = RECALL_RATE
		kr = RECALL_RATE
	if _snap or direct or _fx.origin.distance_to(want.origin) > 14.0:
		_fx = want
		_snap = false
	else:
		var ap := 1.0 - exp(-kp * dt)
		var ar := 1.0 - exp(-kr * dt)
		var q := _fx.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), ar)
		_fx = Transform3D(Basis(q), _fx.origin.lerp(want.origin, ap))
	_k_now = lerpf(_k_now, _gd_k if _gd_t > 0.0 and _sk_t < 0.0 else 1.0, 1.0 - exp(-16.0 * dt))
	var g := _fx * Transform3D(Basis.from_scale(Vector3.ONE * FLOAT_SCALE * _k_now), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.0, -Y_GRIP, 0.0)) * _mesh_xf
	for mi in _mis:
		mi.global_transform = g
