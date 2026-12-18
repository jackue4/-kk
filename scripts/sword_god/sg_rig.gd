extends Node3D
## 葬神剑主的身子和动作（模型 = 资源库里的吕布「裂穹」，2026-12-18 负责人换的；动作全是程序现算，没有动画文件）：一个姿势 = 十个向量（胯 / 胸 / 头的转角、两手位置、剑指哪、两脚位置……），
## 招式 = 一串关键姿势 + 缓动（sg_moves.gd）；手脚用两节骨解算跟过去；披风、甲裙、腰带、头发、两根大翎子是一串串弹簧质点，跟着身子甩。
## 弹簧链不写死：骨架里叫「<链名>_<第几节>」的都是（_tasks/sword_god/build_body.py 起的名），链名开头决定软硬（CHAIN_KIND）。
## 原点在脚底，脸朝 -Z，右手 +X。剑是单独的网格，长在右手里；刀光带按「剑柄—剑尖」的轨迹细分取样，快刀也是圆弧。
## 故意不写 class_name：const Rig := preload("res://scripts/sword_god/sg_rig.gd")。

const Moves := preload("res://scripts/sword_god/sg_moves.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const MODEL := "res://assets/sword_god/boss_body.glb"
const SWORDS := "res://assets/sword_god/swords.glb"
const SKIN := "res://assets/sword_god/boss_body.png"
const SWORD_TEX := "res://assets/sword_god/swords.png"
const SH_CEL := preload("res://shaders/sword_god/sg_cel.gdshader")
const SH_LINE := preload("res://shaders/sword_god/sg_line.gdshader")
const SH_BLADE := preload("res://shaders/sword_god/sg_blade.gdshader")
const SH_TRAIL := preload("res://shaders/sword_god/sg_trail.gdshader")

## 姿势里每个向量是什么（下标和 sg_moves.gd 一致）
const HIP := 0      # 胯的位置偏移（米）
const HIPR := 1     # 胯的转角（度：前俯 x、转身 y、侧倾 z）
const CHR := 2      # 胸的转角（整个人的坐标系里，不叠在胯上）
const HDR := 3      # 头的转角
const RH := 4       # 右手：相对胸口骨头
const RS := 5       # 剑尖指哪
const RE := 6       # 刃朝哪
const LH := 7       # 左手
const LF := 8       # 左脚踝
const RF := 9       # 右脚踝
const MISC := 10    # x = 左手也握剑（0~1），y = 绷脚尖（0~1），z = 剑显不显（0~1）
const N := 11

## 姿势表（sg_moves.gd）是按一副「标准身材」写的：胸口 / 肩 / 胯 / 脚踝的位置、臂长、腿长。这里记下来，按模型真正的身材换算
const O_CH := Vector3(0.0, 1.53, 0.004)
const O_SH := Vector3(0.168, 1.762, 0.012)
const O_ANK := Vector3(0.10, 0.118, 0.012)
const O_ARM := 0.618
const O_LEG := 1.0575
const HUNCH := 4.0                 # 平时略弓着背（度）：吕布是大头身，弓多了脸就埋进领子里
const PALM := 0.15                 # 手腕到拳心
const SWORD_LEN := {"thunder": 2.30, "mountain": 2.60, "moon": 2.90, "burial": 2.31, "none": 1.0}
const SWORD_IN := {"thunder": 0.40, "mountain": 0.55, "moon": 0.9, "burial": 0.45, "none": 0.3}

## 四柄剑的特效调色板（nv 的五色渐变）
const PALS := {
	"thunder": {"c_core": Color(1.0, 0.98, 1.0), "c_hot": Color(0.88, 0.78, 1.0), "c_body": Color(0.60, 0.32, 1.0), "c_deep": Color(0.30, 0.10, 0.80), "c_dark": Color(0.06, 0.02, 0.22), "band": 0.55},
	"mountain": {"c_core": Color(1.0, 0.99, 0.90), "c_hot": Color(1.0, 0.86, 0.45), "c_body": Color(1.0, 0.56, 0.16), "c_deep": Color(0.52, 0.12, 0.46), "c_dark": Color(0.12, 0.03, 0.22), "band": 0.6},
	"moon": {"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.80, 1.0, 1.0), "c_body": Color(0.28, 0.84, 1.0), "c_deep": Color(0.16, 0.26, 0.82), "c_dark": Color(0.05, 0.04, 0.26), "band": 0.5},
	"burial": {"c_core": Color(1.0, 0.95, 0.93), "c_hot": Color(1.0, 0.52, 0.48), "c_body": Color(1.0, 0.11, 0.18), "c_deep": Color(0.46, 0.01, 0.30), "c_dark": Color(0.09, 0.0, 0.12), "band": 0.6},
	"none": {"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.92, 0.94, 1.0), "c_body": Color(0.72, 0.76, 0.92), "c_deep": Color(0.36, 0.38, 0.60), "c_dark": Color(0.08, 0.08, 0.16), "band": 0.5},
}

static var _mesh_cache := {}

var lite := false
var sk: Skeleton3D
var mi: MeshInstance3D
var mats: Array[ShaderMaterial] = []
var lines: Array[ShaderMaterial] = []
var sword: MeshInstance3D
var sword_mat: ShaderMaterial
var sword_id := "none"
var sword_k := 1.0                 # 剑放大多少（大招前抬起来的时候用）
var look_at_p := Vector3.INF       # 头看哪（世界），INF = 照姿势

var pose := PackedVector3Array()           # 现在的姿势
var _from := PackedVector3Array()          # 换招时从哪个姿势过渡
var _mix := 1.0
var _mix_d := 0.1
var clip: Dictionary = {}
var clip_t := 0.0
var clip_spd := 1.0
var stance := "idle_none"
var breath := 0.0
var lean := Vector2.ZERO                   # 移动时身子往哪边倒（x 右、y 前）
var spin := 0.0                            # 整个人转了多少度（转身斩）
var hold_t := 0.0                          # 动作卡住一瞬（斩中的顿）

var _ix := {}
var _rest: Array[Vector3] = []
var _par: PackedInt32Array = []
var _g: Array[Quaternion] = []             # 这一帧每根骨头在身子坐标系里的转角
var _p: Array[Vector3] = []                # 　　　　　　　　　　　　的位置
var _chains: Array = []                    # 弹簧链 {b: 下标…, p / q: 世界位置…, len…, kind}
var _body := {}                            # 左右手脚的下标
var _ka := 1.0                             # 臂长 / 腿长是标准身材的几倍
var _kl := 1.0
var _la := Vector2.ONE                     # 上臂、小臂长
var _ll := Vector2.ONE                     # 大腿、小腿长
var _scale := 1.0
var grip := Transform3D.IDENTITY           # 剑在身子坐标系里的位置
var trail_on := 0.0
var _trail: Array = []                     # [剑根, 剑尖, 时刻, 亮度]
var _trail_mi: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_mat: ShaderMaterial
var _clock := 0.0
var _trail_len := 0.16
var wind := Vector3.ZERO


func _init() -> void:
	pose.resize(N)
	_from.resize(N)


static func mesh_of(nm: String) -> Mesh:
	if _mesh_cache.is_empty():
		var s := (load(SWORDS) as PackedScene).instantiate()
		for c: Node in s.find_children("*", "MeshInstance3D", true, false):
			_mesh_cache[str(c.name)] = (c as MeshInstance3D).mesh
		s.free()
	return _mesh_cache.get(nm)


static func blade_mat(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_BLADE
	m.set_shader_parameter("edge_col", (PALS[id] as Dictionary)["c_hot"])
	m.set_shader_parameter("tex", load(SWORD_TEX))
	return m


func setup(is_lite: bool, s: float) -> void:
	lite = is_lite
	_scale = s
	scale = Vector3.ONE * s
	var ps := (load(MODEL) as PackedScene).instantiate()
	add_child(ps)
	sk = ps.find_children("*", "Skeleton3D", true, false)[0]
	mi = ps.find_children("*", "MeshInstance3D", true, false)[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.extra_cull_margin = 3.0
	for i in mi.mesh.get_surface_count():
		var m := ShaderMaterial.new()
		m.shader = SH_CEL
		mats.append(m)
		mi.set_surface_override_material(i, m)
		if i == 1:
			m.set_shader_parameter("rune", 1.0)      # 甲上的紫晶：跟着手里的剑变色、发亮（贴图明暗留着，晶面看得出来）
		m.set_shader_parameter("use_tex", 1.0)
		m.set_shader_parameter("tex", load(SKIN))
		m.set_shader_parameter("shade_tint", Color(0.62, 0.55, 0.82))
		var l := ShaderMaterial.new()
		l.shader = SH_LINE
		l.set_shader_parameter("max_w", 0.018)
		l.set_shader_parameter("tex", load(SKIN))
		m.next_pass = l
		lines.append(l)
	for i in sk.get_bone_count():
		_ix[sk.get_bone_name(i)] = i
		_par.append(sk.get_bone_parent(i))
		_rest.append(sk.get_bone_global_rest(i).origin)
		_g.append(Quaternion.IDENTITY)
		_p.append(_rest[i])
	for s2: String in ["R", "L"]:
		_body[s2] = [_ix["clav" + s2], _ix["uarm" + s2], _ix["farm" + s2], _ix["hand" + s2], _ix["thigh" + s2], _ix["shin" + s2], _ix["foot" + s2]]
	_la = Vector2(_rest[_body["R"][1]].distance_to(_rest[_body["R"][2]]), _rest[_body["R"][2]].distance_to(_rest[_body["R"][3]]))
	_ll = Vector2(_rest[_body["R"][4]].distance_to(_rest[_body["R"][5]]), _rest[_body["R"][5]].distance_to(_rest[_body["R"][6]]))
	_ka = (_la.x + _la.y) / O_ARM
	_kl = (_ll.x + _ll.y) / O_LEG
	_build_chains()
	sword = MeshInstance3D.new()
	sword.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sword.extra_cull_margin = 3.0
	add_child(sword)
	_trail_mesh = ImmediateMesh.new()
	_trail_mi = MeshInstance3D.new()
	_trail_mi.mesh = _trail_mesh
	_trail_mi.top_level = true
	_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mi.extra_cull_margin = 50.0
	add_child(_trail_mi)
	set_sword("none")
	set_stance("idle_none", true)
	_apply(0.0, true)


func set_sword(id: String) -> void:
	sword_id = id
	if id == "none":
		sword.visible = false
	else:
		sword.visible = true
		sword.mesh = mesh_of(id)
		sword_mat = blade_mat(id)
		sword_mat.set_shader_parameter("y_lo", -0.6)
		sword_mat.set_shader_parameter("y_hi", SWORD_LEN[id])
		sword.material_override = sword_mat
	var p: Dictionary = PALS[id]
	param("rune_col", (p["c_body"] as Color).lerp(p["c_hot"], 0.35))
	param("rune_k", 0.25 if id == "none" else 1.0)
	param("rim_col", (p["c_hot"] as Color).lerp(p["c_body"], 0.45))      # 轮廓光跟着手里的剑走：一眼看出它拿的是哪柄
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = SH_TRAIL
	for k: String in p:
		_trail_mat.set_shader_parameter(k, p[k])
	_trail_mat.set_shader_parameter("nz_a", Nv.NZ_A)
	_trail_mat.set_shader_parameter("nz_b", Nv.NZ_B)
	_trail_mat.render_priority = 2
	_trail_mi.material_override = _trail_mat
	_trail.clear()


func pal() -> Dictionary:
	return PALS[sword_id]


# ---------- 姿势 / 招式 ----------

func set_stance(nm: String, snap := false) -> void:
	stance = nm
	if clip.is_empty():
		_crossfade(0.0 if snap else 0.22)
		if snap:
			pose = Moves.pose(nm).duplicate()
			_from = pose.duplicate()


## 播一招：blend = 从现在的样子过渡多久；放完自动回架势
func play(nm: String, spd := 1.0, blend := 0.09) -> void:
	clip = Moves.clip(nm)
	clip_t = 0.0
	clip_spd = spd
	_crossfade(blend)


func stop(blend := 0.18) -> void:
	clip = {}
	trail_on = 0.0
	_crossfade(blend)


func playing() -> bool:
	return not clip.is_empty()


func _crossfade(d: float) -> void:
	_from = pose.duplicate()
	_mix = 0.0 if d > 0.0 else 1.0
	_mix_d = maxf(d, 0.001)


func _sample(t: float) -> PackedVector3Array:
	if clip.is_empty():
		return _idle(Moves.pose(stance))
	return Moves.sample(clip, t)


func _idle(p: PackedVector3Array) -> PackedVector3Array:
	var o := p.duplicate()
	var b := sin(breath * 1.9)
	o[HIP].y += b * 0.007
	o[CHR].x += b * 0.9
	o[RH].y += b * 0.006
	o[LH].y += b * 0.005
	o[HDR].y += sin(breath * 0.7) * 1.5
	return o


# ---------- 每帧 ----------

func tick(dt: float) -> void:
	_clock += dt
	breath += dt
	if hold_t > 0.0:
		hold_t -= dt
		dt *= 0.06
	var t0 := clip_t
	if not clip.is_empty():
		clip_t += dt * clip_spd
		if clip_t >= float(clip["len"]):
			stop(float(clip.get("out", 0.22)))
	_mix = minf(_mix + dt / _mix_d, 1.0)
	spin = Moves.spin_at(clip, clip_t) if not clip.is_empty() else 0.0
	# 刀光：这一帧中间多取几个点，快刀不折线
	var tr := 0.0
	if not clip.is_empty():
		tr = Moves.trail_at(clip, clip_t)
	trail_on = tr
	var sub := 1
	if tr > 0.0 and sword.visible:
		sub = clampi(int(ceilf((clip_t - t0) / 0.006)), 1, 5 if lite else 8)
	for i in range(1, sub + 1):
		var k := float(i) / float(sub)
		var tgt := _sample(lerpf(t0, clip_t, k) if not clip.is_empty() else 0.0)
		pose = Moves.lerp_pose(_from, tgt, _ez(_mix)) if _mix < 1.0 else tgt
		if i < sub:
			rotation.y = deg_to_rad(Moves.spin_at(clip, lerpf(t0, clip_t, k)) if not clip.is_empty() else 0.0)
			_solve_upper()
			_push_trail(_clock - dt * (1.0 - k), tr)
	rotation.y = deg_to_rad(spin)
	_apply(dt, false)
	_push_trail(_clock, tr)
	_draw_trail()


static func _ez(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


static func _eul(v: Vector3) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(v.y)) * Quaternion(Vector3.RIGHT, -deg_to_rad(v.x)) * Quaternion(Vector3.BACK, deg_to_rad(v.z))


func _bone(i: int, q: Quaternion) -> void:
	_g[i] = q
	var p := _par[i]
	if p >= 0:
		_p[i] = _p[p] + _g[p] * (_rest[i] - _rest[p])


## 躯干 + 两臂 + 剑
func _solve_upper() -> void:
	var lq := Quaternion(Vector3.RIGHT, -lean.y) * Quaternion(Vector3.BACK, -lean.x)
	var hq := lq * _eul(pose[HIPR])
	var cq := lq * _eul(pose[CHR] + Vector3(HUNCH, 0.0, 0.0))
	var h: int = _ix["hips"]
	_g[h] = hq
	_p[h] = _rest[h] + pose[HIP] * _kl
	_bone(_ix["spine"], hq.slerp(cq, 0.45))
	_bone(_ix["chest"], cq)
	var dq := lq * _eul(Vector3(pose[HDR].x * 0.6 - 6.0, pose[HDR].y, pose[HDR].z))      # 低头时盔沿会盖住整张脸：始终微抬着头瞪人
	if look_at_p != Vector3.INF:
		var l := (to_local(look_at_p) - (_p[_ix["chest"]] + Vector3(0.0, 0.5, 0.0)))
		var yw := clampf(atan2(-l.x, -l.z) - deg_to_rad(pose[CHR].y), -1.15, 1.15) + deg_to_rad(pose[CHR].y)
		var pt := clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.6, 0.7)
		dq = dq.slerp(Quaternion(Vector3.UP, yw) * Quaternion(Vector3.RIGHT, pt), 0.75)
	_bone(_ix["neck"], cq.slerp(dq, 0.45))
	_bone(_ix["head"], dq)
	var cp: Vector3 = _p[_ix["chest"]]
	# 右手
	var b := pose[RS].normalized()
	_arm("R", _hand_tgt(pose[RH], cq, 1.0), b, pose[RE])
	# 左手：两手握剑时抓到柄上
	var lt := _hand_tgt(pose[LH], cq, -1.0)
	var two := pose[MISC].x
	if two > 0.0:
		lt = lt.lerp(grip.origin - grip.basis.y * 0.26, two)
	_arm("L", lt, (Vector3(0.0, 0.2, -1.0) if two < 0.5 else b), Vector3.RIGHT)


## 姿势表里手的位置 → 这副身材的：从肩膀量、按臂长放大；手伸到身前时往中间收（肩宽多出来的那截不跟着走）
func _hand_tgt(h: Vector3, cq: Quaternion, sg: float) -> Vector3:
	var ch: int = _ix["chest"]
	var r := _rest[_ix["uarmR" if sg > 0.0 else "uarmL"]] - _rest[ch]
	var v := h - cq * Vector3((O_SH.x - O_CH.x) * sg, O_SH.y - O_CH.y, O_SH.z - O_CH.z)
	var wide := absf(r.x) - O_SH.x * _ka
	var fr := clampf((cq.inverse() * v).z * -2.6, 0.0, 1.0)
	return _p[ch] + cq * (r - Vector3(wide * sg * fr, 0.0, 0.0)) + v * _ka


func _arm(s: String, tgt: Vector3, blade: Vector3, edge: Vector3) -> void:
	var ids: Array = _body[s]
	var sg := 1.0 if s == "R" else -1.0
	var cq := _g[_ix["chest"]]
	var sh0 := _p[_ix["chest"]] + cq * (_rest[ids[1]] - _rest[_ix["chest"]])
	# 锁骨跟一点
	var want := (tgt - sh0)
	var ru := (_rest[ids[2]] - _rest[ids[1]]).normalized()      # 静止时上臂 / 小臂朝哪
	var rf := (_rest[ids[3]] - _rest[ids[2]]).normalized()
	var rd := cq * ru
	var cv := Quaternion.IDENTITY
	if want.length() > 0.05:
		cv = Quaternion.IDENTITY.slerp(Quaternion(rd, want.normalized()), 0.16) if rd.dot(want.normalized()) > -0.95 else Quaternion.IDENTITY
	_bone(ids[0], cv * cq)
	_p[ids[1]] = _p[ids[0]] + _g[ids[0]] * (_rest[ids[1]] - _rest[ids[0]])
	var sh := _p[ids[1]]
	# 手掌中心在手腕前面一点：先让手腕退回来
	var fd := (tgt - sh).normalized()
	var wrist := tgt - fd * PALM
	var a := _la.x
	var c := _la.y
	var d := wrist - sh
	var l := clampf(d.length(), 0.24, a + c - 0.01)
	var dn := d.normalized()
	# 肘往外、往下、往后
	var pole := (cq * Vector3(0.95 * sg, -0.55, 0.45))
	var e1 := (pole - dn * pole.dot(dn)).normalized()
	var ca := clampf((a * a + l * l - c * c) / (2.0 * a * l), -1.0, 1.0)
	var el := sh + dn * (a * ca) + e1 * (a * sqrt(1.0 - ca * ca))
	var wr := sh + dn * l
	var rest_h := ru.cross(Vector3(0.0, 0.0, 1.0)).normalized()      # 静止时「肘朝后」对应的铰链
	var hinge := dn.cross(e1).normalized()
	_g[ids[1]] = _frame((el - sh).normalized(), hinge) * _frame(ru, rest_h).inverse()
	_p[ids[2]] = el
	var f := (wr - el).normalized()
	_g[ids[2]] = _frame(f, hinge) * _frame(rf, rest_h).inverse()
	_p[ids[3]] = wr
	# 手：剑从虎口出来（静止时虎口朝 -Z），手掌尽量顺着小臂
	var fp := f - blade * f.dot(blade)
	if fp.length() < 0.25:
		fp = (e1 * -1.0 + f * 0.2)
		fp -= blade * fp.dot(blade)
	fp = fp.normalized()
	var hq := _frame(blade, fp.cross(blade)) * _frame(Vector3.FORWARD, rf.cross(Vector3.FORWARD).normalized()).inverse()
	_g[ids[3]] = hq
	if s == "R":
		var o := wr + hq * (rf * PALM)
		var x := edge - blade * edge.dot(blade)
		if x.length() < 0.05:
			x = fp
		x = x.normalized()
		grip = Transform3D(Basis(x, blade, x.cross(blade)), o)


## d 当 X、h 正交化后当 Y 的一组轴
static func _frame(d: Vector3, h: Vector3) -> Quaternion:
	var x := d.normalized()
	var y := h - x * h.dot(x)
	y = y.normalized() if y.length() > 1e-4 else x.cross(Vector3(0.3, 0.9, 0.2)).normalized()
	return Basis(x, y, x.cross(y)).orthonormalized().get_rotation_quaternion()


func _leg(s: String, tgt: Vector3) -> void:
	var ids: Array = _body[s]
	var sg := 1.0 if s == "R" else -1.0
	var hq := _g[_ix["hips"]]
	var hp := _p[_ix["hips"]] + hq * (_rest[ids[4]] - _rest[_ix["hips"]])
	var a := _ll.x
	var c := _ll.y
	# 姿势表里的脚 → 这副身材的：站得更开，步幅和抬脚按腿长缩
	var rk := _rest[ids[6]]
	tgt = Vector3(rk.x * 0.92 + (tgt.x - O_ANK.x * sg) * _kl * 1.5, rk.y + (tgt.y - O_ANK.y) * _kl, rk.z + tgt.z * _kl * 1.25)
	var d := tgt - hp
	var l := clampf(d.length(), 0.2, a + c - 0.003)
	var dn := d.normalized()
	var pole := Quaternion(Vector3.UP, deg_to_rad(lerpf(pose[HIPR].y, pose[CHR].y, 0.3))) * Vector3(0.42 * sg, 0.25, -1.0)
	var e1 := (pole - dn * pole.dot(dn)).normalized()
	var ca := clampf((a * a + l * l - c * c) / (2.0 * a * l), -1.0, 1.0)
	var kn := hp + dn * (a * ca) + e1 * (a * sqrt(1.0 - ca * ca))
	var an := hp + dn * l
	var hinge := dn.cross(e1).normalized()
	var rh := (_rest[ids[6]] - _rest[ids[4]]).normalized().cross(Vector3.FORWARD).normalized()
	_p[ids[4]] = hp
	_g[ids[4]] = _frame(kn - hp, hinge) * _frame(_rest[ids[5]] - _rest[ids[4]], rh).inverse()
	_p[ids[5]] = kn
	_g[ids[5]] = _frame(an - kn, hinge) * _frame(_rest[ids[6]] - _rest[ids[5]], rh).inverse()
	_p[ids[6]] = an
	# 脚：贴地时平着，离地 / 绷脚时脚尖往下
	var up := clampf((an.y - _rest[ids[6]].y - 0.012) / 0.16, 0.0, 1.0)
	var pt := maxf(up * 0.75, pose[MISC].y)
	var flat_d := Vector3(-hinge.z, 0.0, hinge.x)          # 膝盖朝哪
	flat_d = flat_d.normalized() if flat_d.length() > 0.1 else Vector3.FORWARD
	if flat_d.dot(pole) < 0.0:
		flat_d = -flat_d
	var yq := Quaternion(Vector3.UP, atan2(-flat_d.x, -flat_d.z))
	var shin_q := _g[ids[5]]
	_g[ids[6]] = yq.slerp(shin_q * Quaternion(Vector3.RIGHT, -0.95), pt)


func _apply(dt: float, snap: bool) -> void:
	_solve_upper()
	_leg("R", pose[RF])
	_leg("L", pose[LF])
	_tick_chains(dt, snap)
	# 写进骨架（静止转角全是单位，本地转角 = 父的逆 × 自己）
	var h: int = _ix["hips"]
	sk.set_bone_pose_position(h, _p[h])
	for i in _g.size():
		var p := _par[i]
		sk.set_bone_pose_rotation(i, _g[i] if p < 0 else (_g[p].inverse() * _g[i]).normalized())
	if sword.visible:
		sword.transform = Transform3D(grip.basis.scaled(Vector3.ONE * sword_k * maxf(pose[MISC].z, 0.001)), grip.origin)


# ---------- 披风 / 甲裙 / 腰带 / 头发 / 翎子 ----------

## 链名开头 → [回位的劲、阻尼、重力、竖直方向放多软（0 = 完全照静止形状）、躲不躲腿、末节最多偏离静止方向几度（根部是它的 3 成）]
## 2026-12-18 负责人：「吕布后面两根辫子（翎子）甩动幅度异常」—— 原来不限弯折、速度按帧算：一冲一转身，
## 8 米长的翎子整条甩过头顶、扫到镜头前；振刀定住时还照惯性飘。现在固定步长、每节限角，翎子像有弹性的硬翎，只在末端晃
const CHAIN_KIND := {
	"cape": [15.0, 0.93, 7.0, 0.6, true, 55.0],
	"skirt": [60.0, 0.86, 9.0, 0.6, true, 40.0],
	"ribbon": [22.0, 0.90, 9.0, 0.6, true, 55.0],
	"hair": [34.0, 0.90, 3.0, 0.25, false, 35.0],
	"plume": [110.0, 0.80, 1.0, 0.0, false, 0.0],      # 翎子：12-18 负责人「不要让它动了，效果不好」→ 限角 0 = 不模拟，整条照静止形状跟着头走
}
const CHAIN_STEP := 1.0 / 60.0               # 弹簧链固定步长：帧率不同甩法一样；顿帧时战斗时钟停 → 不走步 → 跟着定住
var _chain_acc := 0.0
var chain_probe := false                     # 自检：记下每类链算完那一刻末端偏离静止方向的最大角度
var chain_peak := {}


func _build_chains() -> void:
	var heads: Array = []
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		var cut := nm.rfind("_")
		if cut > 0 and nm.substr(cut + 1) == "0":
			heads.append(nm.substr(0, cut))
	# 父链先算（头发的分叉挂在主辫的第四节上）：按第一节有几层祖先排
	heads.sort_custom(func(x: String, y: String) -> bool: return _depth(_ix[x + "_0"]) < _depth(_ix[y + "_0"]))
	for nm: String in heads:
		var kind := ""
		for k: String in CHAIN_KIND:
			if nm.begins_with(k):
				kind = k
		if kind == "":
			continue
		var b := PackedInt32Array()
		while _ix.has("%s_%d" % [nm, b.size()]):
			b.append(_ix["%s_%d" % [nm, b.size()]])
		var rp: Array[Vector3] = []
		for i in b:
			rp.append(_rest[i])
		rp.append(rp[-1] * 2.0 - rp[-2] if rp.size() > 1 else rp[-1] + Vector3.DOWN * 0.1)      # 末端：照最后一节延长
		var ln := PackedFloat32Array()
		for i in rp.size() - 1:
			ln.append(rp[i].distance_to(rp[i + 1]))
		var p: Array[Vector3] = []
		p.assign(rp)
		_chains.append({"b": b, "rp": rp, "len": ln, "p": p, "q": p.duplicate(), "kind": kind, "par": _par[b[0]]})


func _depth(i: int) -> int:
	var d := 0
	while _par[i] >= 0:
		i = _par[i]
		d += 1
	return d


## 世界整体挪 / 瞬移：质点跟着走，不甩成一团
func warp(off: Vector3) -> void:
	for c: Dictionary in _chains:
		var p: Array[Vector3] = c["p"]
		var q: Array[Vector3] = c["q"]
		for i in p.size():
			p[i] += off
			q[i] += off
	for e: Array in _trail:
		e[0] = (e[0] as Vector3) + off
		e[1] = (e[1] as Vector3) + off


func _tick_chains(dt: float, snap: bool) -> void:
	var gx := global_transform
	var gi := gx.affine_inverse()
	var steps := 0
	if not snap:
		_chain_acc += clampf(dt, 0.0, 0.1)
		steps = mini(int(_chain_acc / CHAIN_STEP), 4)
		_chain_acc = 0.0 if steps == 4 else _chain_acc - float(steps) * CHAIN_STEP
	var h := CHAIN_STEP
	var legs: Array = []
	for s2: String in ["R", "L"]:
		var ids: Array = _body[s2]
		legs.append([gx * _p[ids[4]], gx * _p[ids[5]]])
		legs.append([gx * _p[ids[5]], gx * _p[ids[6]]])
	var cp := gx * _p[_ix["chest"]]
	var hp := gx * _p[_ix["hips"]]
	var back := gx.basis.orthonormalized() * (_g[_ix["chest"]] * Vector3.BACK)
	for c: Dictionary in _chains:
		var b: PackedInt32Array = c["b"]
		var rp: Array[Vector3] = c["rp"]
		var ln: PackedFloat32Array = c["len"]
		var p: Array[Vector3] = c["p"]
		var q: Array[Vector3] = c["q"]
		var kind: String = c["kind"]
		var par: int = c["par"]
		var pq := _g[par]
		var pp := _p[par]
		var kp: Array = CHAIN_KIND[kind]
		var stiff := float(kp[0])
		var drag := float(kp[1])
		var grav := float(kp[2])
		var sag := float(kp[3])
		var legs_on := bool(kp[4])
		var max_deg := float(kp[5])
		var root := gx * (pp + pq * (rp[0] - _rest[par]))
		# 想回到的方向：父骨头带着静止形状走，但竖直方向上放软（身子前俯时披风照样往下垂）
		var rq := pq.slerp(Quaternion(Vector3.UP, pq.get_euler().y), sag)
		var n := p.size()
		if snap or max_deg <= 0.0:
			p[0] = root
			for i in range(1, n):
				p[i] = p[i - 1] + gx.basis * (rq * (rp[i] - rp[i - 1]))
				q[i] = p[i]
		var rigid := snap or max_deg <= 0.0
		var carry := not rigid and (steps == 0 or (root - p[0]).length() > 0.6 * _scale)
		if carry:
			# 这一帧不走步（顿帧 / 帧很短），或者根一帧挪了一大截（瞬移、裂步）：整条跟着根平移，不从旧位置拖过去；
			# 下面再只做一遍限角（不加速度），Boss 同一帧转了身也不会有一帧翎子朝反了
			var dr := root - p[0]
			for i in n:
				p[i] += dr
				q[i] += dr
		for _st in (steps if not carry else 1) if not rigid else 0:
			p[0] = root
			for i in range(1, n):
				var rd := gx.basis * (rq * (rp[i] - rp[i - 1]))
				if not carry:
					var goal := p[i - 1] + rd
					var v := (p[i] - q[i]) * drag
					var mx := 0.3 * _scale
					if v.length() > mx:
						v = v.normalized() * mx
					q[i] = p[i]
					var f := 1.0 if i < n - 1 else 0.8
					p[i] += v + (goal - p[i]) * minf(stiff * f * h * h * 8.0, 0.55) + (Vector3.DOWN * grav + wind) * h * h
				# 躲开腿 / 后背
				if legs_on:
					for lg: Array in legs:
						_push_out(p, i, lg[0], lg[1], 0.12 * _scale)
				if kind == "cape":
					_push_out(p, i, hp, cp, 0.20 * _scale)
					var s := (p[i] - cp).dot(back) - 0.17 * _scale
					if s < 0.0 and p[i].y > hp.y - 0.2 * _scale:
						p[i] -= back * s
				# 限角：这一节离静止方向最多偏 max_deg（根部 3 成，越往末端越松）；长度不变
				var sl := ln[i - 1] * _scale
				var d := p[i] - p[i - 1]
				var dn := d.normalized() if d.length_squared() > 1e-9 else Vector3.DOWN
				var rn := rd.normalized() if rd.length_squared() > 1e-9 else dn
				var lim := deg_to_rad(max_deg * lerpf(0.3, 1.0, float(i - 1) / maxf(float(n - 2), 1.0)))
				var ang := rn.angle_to(dn)
				if ang > 3.0:
					dn = rn                                  # 几乎反向：插值不稳，直接回静止方向
				elif ang > lim:
					dn = rn.slerp(dn, lim / ang)
				p[i] = p[i - 1] + dn * sl
		if chain_probe:
			var rd0 := gx.basis * (pq * (rp[-1] - rp[0]))
			var dd := p[-1] - p[0]
			if rd0.length_squared() > 1e-8 and dd.length_squared() > 1e-8:
				chain_peak[kind] = maxf(float(chain_peak.get(kind, 0.0)), rad_to_deg(rd0.angle_to(dd)))
		# 转成骨头转角
		for i in b.size():
			var d0 := (rp[i + 1] - rp[i]).normalized()
			var d1 := (gi.basis * (p[i + 1] - p[i])).normalized()
			var base := pq
			var bd := base * d0
			var r := Quaternion.IDENTITY
			if bd.dot(d1) > -0.999:
				r = Quaternion(bd, d1)
			_g[b[i]] = r * base
			_p[b[i]] = gi * p[i]


## 自检看：某类链（cape / plume …）末端离静止方向偏了多少度（取最大的一条）
func chain_dev(kind: String) -> float:
	var gx := global_transform
	var m := 0.0
	for c: Dictionary in _chains:
		if c["kind"] != kind:
			continue
		var rp: Array[Vector3] = c["rp"]
		var p: Array[Vector3] = c["p"]
		var par: int = c["par"]
		var rd := gx.basis * (_g[par] * (rp[-1] - rp[0]))
		var d := p[-1] - p[0]
		if rd.length_squared() > 1e-8 and d.length_squared() > 1e-8:
			m = maxf(m, rad_to_deg(rd.angle_to(d)))
	return m


static func _push_out(p: Array[Vector3], i: int, a: Vector3, b: Vector3, r: float) -> void:
	var ab := b - a
	var t := clampf((p[i] - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var c := a + ab * t
	var d := p[i] - c
	var l := d.length()
	if l < r and l > 1e-4:
		p[i] = c + d / l * r


# ---------- 刀光 ----------

func blade_root() -> Vector3:
	return global_transform * (grip * Vector3(0.0, float(SWORD_IN[sword_id]) * sword_k, 0.0))


func blade_tip() -> Vector3:
	return global_transform * (grip * _tip_l())


func _tip_l() -> Vector3:
	var l := float(SWORD_LEN[sword_id]) * sword_k
	return Vector3(0.0, l, 0.0)


func hand_pos() -> Vector3:
	return global_transform * grip.origin


func bone_pos(nm: String) -> Vector3:
	return global_transform * _p[_ix[nm]]


func _push_trail(t: float, k: float) -> void:
	if k <= 0.0 or not sword.visible:
		if _trail.size() > 0 and float((_trail[-1] as Array)[3]) > 0.0:
			_trail.append([blade_root(), blade_tip(), t, 0.0])
		return
	_trail.append([blade_root(), blade_tip(), t, k])


func _draw_trail() -> void:
	while _trail.size() > 0 and _clock - float((_trail[0] as Array)[2]) > _trail_len:
		_trail.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail.size() < 3:
		return
	_trail_mat.set_shader_parameter("t", _clock)
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := _trail.size() - 1
	for i in range(last, -1, -1):
		var e: Array = _trail[i]
		# 尾巴按“多久以前”和“在带子上排第几”取大的那个：刚起刀时带子还短，尾端也照样收成尖，不会平切一刀
		var u := clampf(maxf((_clock - float(e[2])) / _trail_len, pow(1.0 - float(i) / float(last), 1.4)), 0.0, 1.0)
		var a := float(e[3])
		_trail_mesh.surface_set_color(Color(1, 1, 1, a))
		_trail_mesh.surface_set_uv(Vector2(u, 0.0))
		_trail_mesh.surface_add_vertex(e[0])
		_trail_mesh.surface_set_color(Color(1, 1, 1, a))
		_trail_mesh.surface_set_uv(Vector2(u, 1.0))
		_trail_mesh.surface_add_vertex(e[1])
	_trail_mesh.surface_end()
	_trail_mi.global_transform = Transform3D.IDENTITY


func param(k: String, v: Variant) -> void:
	for m in mats:
		m.set_shader_parameter(k, v)
	if k == "dissolve":
		for l in lines:
			l.set_shader_parameter(k, v)
