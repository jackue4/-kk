extends Node3D
## 法诀 · 诀盘：悬在肩侧的一面立着的八卦盘。法术从盘口出去；它也是「身上带着法诀」的身份标识，顶替一半 HUD：
##   太极的颜色 = 下一道法术；八个卦象 = 这一轮还剩多少；出手时盘面鼓亮、往后一坐、转一格；一轮放完整盘飞转一圈重新亮起；
##   灵力不够时抖一下、暗一下。
## 挂在 Vfx.root 下自己贴着人走，不当主角的子节点（不跟着身体的姿势晃）。show_to = 0 时收起（遁光 / 空间跳跃途中）。故意不写 class_name。
## 2026-12-02 用户：「FengHuoLun 模型，把这个模型替换掉现在的法诀轮盘」—— 盘面换成风火轮模型（assets/models/fajue/feng_huo_lun.glb，
##   Hammer 资源库 _AnimatedGLB 的，自带一段火焰叶片转的骨骼动画）：轮面朝出手方向、在自己的平面里转；
##   下一道法术的颜色 = 轮子外缘的一圈光（creature_overlay 的 rim）；这一轮还剩几发 = 那圈光的亮度；出手 = 光一鼓、轮子往后一坐、多转一格、
##   火焰动画一下子转快；一轮放完 = 飞转一圈、光一格格回满；灵力不够 = 抖一下、光变灰。模型缺了照旧用老的八卦盘（FjFx.rune）。
## 2026-12-04 用户：「光环的效果很不明显……去掉材质本身的贴图，自己专门写一个材质去示意状态；风火轮稍微缩小一点点，离玩家远一点，
##   待机的时候有个上下浮动的效果，玩家移动的时候有个滞后移动的效果，让跟随的表现更真实」——
##   材质换成自写的 shaders/fj_wheel.gdshader（不用原贴图：暗金轮身 + 外圈 8 格按剩几发亮 + 沿轮圈转着流的光 + 状态色轮廓光 + 轮毂呼吸）；
##   直径 1 → 0.86 米、往外 1.35 米 / 往后 0.55 米；上下浮 ±0.14 米；位置走弹簧阻尼（略欠阻尼，起停有一点甩），
##   落后超过 LEASH 就拴回来，瞬移（> SNAP_D）直接贴回；移动时轮面顺着速度前后仰、左右偏一点。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")

const R_IDLE := 0.43
const MODEL := "res://assets/models/fajue/feng_huo_lun.glb"
const WHEEL_SH := preload("res://shaders/fj_wheel.gdshader")
const FOLLOW_K := 120.0      # 弹簧硬度：跑步（8 米 / 秒）时稳定落后 速度 × 阻尼 / 硬度 ≈ 1.1 米
const FOLLOW_DAMP := 16.5    # 阻尼（临界是 2√K ≈ 21.9：略欠阻尼，人停下时轮子往前甩一点再回来）
const LEASH := 1.8           # 最多落后多远（米）：飞得再快也拴在身边
const SNAP_D := 12.0         # 一下子差这么远 = 瞬移 / 换场：直接贴回去
const SPIN_IDLE := 0.9      # 平时自己慢慢转（弧度 / 秒）
const SIDE := 1.35         # 往右肩外多远
const UPY := 0.8
const BACK := 0.55

var who: Node3D            # 跟着谁（主角 / 试诀台上的小人）
var center_fn: Callable    # 这个人的胸口
var aim_fn: Callable       # 朝哪（单位向量）；没给就用上一次出手的方向
var realm_k := 1.0

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _aim := Vector3.FORWARD
var _spin := 0.0
var _spin_to := 0.0
var _flare := 0.0
var _kick := 0.0
var _shake := 0.0
var _lit := 8.0
var _lit_to := 8.0
var _rc_t := 0.0
var _rc_dur := 0.0
var _col := Color(0.62, 0.42, 1.0)
var _col_to := Color(0.62, 0.42, 1.0)
var _pos := Vector3.ZERO
var _has_pos := false
var _show := 1.0
var show_to := 1.0
var _t := 0.0
var _lab: Label3D
var _mult := 1.0
var _mult_pop := 0.0
var _art := false        # 下一道是神通：盘面走金
var _wheel: Node3D = null       # 风火轮：转的那一层（模型挂在它下面）
var _ov: ShaderMaterial = null
var _ap: AnimationPlayer = null
var _model_k := 1.0             # 把模型缩到直径 1 米
var _vel := Vector3.ZERO        # 跟随弹簧的速度
var _asleep := false            # 收起来了、也没有动作没放完：只跟位置，样子不算
var _sh_col := Color(-1.0, 0.0, 0.0)      # 着色器里现在的值，没变不重设
var _sh_lit := -1.0
var _sh_flare := -1.0
var _sh_grey := -1.0
var _sh_boost := -1.0


func _ready() -> void:
	process_priority = 8      # 人和骨骼都摆完之后
	if not _build_model():
		_mi = FjFx.rune(Vector3.ZERO, Vector3.BACK, R_IDLE, "sword", {"taiji": 1.0, "fill": 0.55, "prio": 3})
		_mi.get_parent().remove_child(_mi)
		add_child(_mi)
		_mi.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * R_IDLE * 2.0), Vector3.ZERO)
		_mat = _mi.get_meta("mat")
	# 2026-12-07 用户：「场景里面一直有一个巨大的法诀用的武器在中心区域一闪一闪的」——
	# 诀盘多半是在别人的 _process 里新建的（斗法场的修士回放诀盘状态、fj_peers 每 3 秒收一次），本帧轮不到自己的 _process，
	# 模型按原始大小（直径约 80 米）摆在 Vfx.root 原点（场地正中）画了一帧。先藏起来、贴到主人身边，第一次 _process 再按状态显示。
	if _wheel != null:
		_wheel.visible = false
	elif _mi != null:
		_mi.visible = false
	if who != null and is_instance_valid(who) and center_fn.is_valid():
		global_position = center_fn.call()
	# 倍率：心法把伤害滚起来时，盘子下面冒一个「×1.36」
	_lab = Label3D.new()
	_lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lab.no_depth_test = true
	_lab.fixed_size = false
	_lab.pixel_size = 0.0075
	_lab.font_size = 56
	_lab.outline_size = 14
	_lab.modulate = Color(1.0, 0.86, 0.5)
	_lab.outline_modulate = Color(0.05, 0.03, 0.02, 0.95)
	_lab.visible = false
	add_child(_lab)


## 风火轮模型：缩到直径 1 米、外缘一圈光、自带的火焰动画循环放。没有模型返回 false
func _build_model() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	var ps := load(MODEL) as PackedScene
	if ps == null:
		return false
	_wheel = Node3D.new()
	add_child(_wheel)
	var m := ps.instantiate() as Node3D
	_wheel.add_child(m)
	# 自写材质（不用原贴图）；轮面在网格本地的 XZ 平面，中心 / 半径按包围盒填给着色器
	_ov = ShaderMaterial.new()
	_ov.shader = WHEEL_SH
	var span := 0.0
	for n: Node in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var bb0 := mi.get_aabb()
		_ov.set_shader_parameter("cx", bb0.position.x + bb0.size.x * 0.5)
		_ov.set_shader_parameter("cz", bb0.position.z + bb0.size.z * 0.5)
		_ov.set_shader_parameter("r_max", maxf(bb0.size.x, bb0.size.z) * 0.5)
		mi.material_override = _ov
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
		mi.set_meta("shenshi_ghost", true)
		var bb := mi.get_aabb()
		span = maxf(span, maxf(bb.size.x, maxf(bb.size.y, bb.size.z)))
	_model_k = 1.0 / span if span > 0.001 else 1.0
	_ap = m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _ap != null and not _ap.get_animation_list().is_empty():
		var an := _ap.get_animation_list()[0]
		_ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
		_ap.play(an)
	return true


## 这一轮一共几发、还剩几发、下一道是什么
func set_state(total: int, left: int, next_spell: String) -> void:
	if _rc_t <= 0.0:
		_lit_to = 8.0 * float(left) / float(maxi(total, 1)) if total > 0 else 0.0
	if FjDefs.SPELLS.has(next_spell):
		_col_to = FjDefs.SPELLS[next_spell]["col"]


## 出手：盘面鼓亮、往后一坐、转一格
func kick(aim: Vector3, k := 1.0) -> void:
	if aim.length_squared() > 1e-6:
		_aim = aim.normalized()      # 联机发来的方向是单精度的，长度差一点点：slerp 要求单位向量
	_flare = 1.0
	_kick = minf(0.6 + 0.4 * k, 1.6)
	_spin_to += TAU / 8.0


func fizzle() -> void:
	_shake = 1.0


## 下一道是神通（读诀时对面一眼看出「要来大的」）
func set_art(on: bool) -> void:
	if on and not _art:
		_flare = maxf(_flare, 0.8)
	_art = on


## 现在的总倍率（> 1 才显示；涨了就弹一下）
func set_mult(m: float) -> void:
	if m > _mult + 0.01:
		_mult_pop = 1.0
	_mult = m


## 一轮放完：整盘飞转，卦象一格格重新亮起
func recharge(dur: float) -> void:
	_rc_t = dur
	_rc_dur = dur
	_lit = 0.0
	_lit_to = 0.0
	_spin_to += TAU


## 盘口（法术从这儿出去）
func muzzle() -> Vector3:
	return global_position + _aim * 0.25


## 另一侧肩头（双发的第二道从那边出）
func other_side() -> Vector3:
	if not center_fn.is_valid():
		return global_position
	var c: Vector3 = center_fn.call()
	var right := _right()
	return c - right * SIDE * 0.95 + Vector3(0.0, UPY, 0.0) - _flat() * BACK


func _flat() -> Vector3:
	var f := Vector3(_aim.x, 0.0, _aim.z)
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


func _right() -> Vector3:
	return _flat().cross(Vector3.UP).normalized()


func _process(dt: float) -> void:
	if who == null or not is_instance_valid(who) or not center_fn.is_valid():
		queue_free()
		return
	dt = minf(dt, 0.05)
	_t += dt
	if aim_fn.is_valid() and _kick < 0.05:
		var a: Vector3 = aim_fn.call()
		if a.length_squared() > 1e-4:
			var an := a.normalized()
			_aim = _aim.normalized()
			# 不用 slerp：两个方向几乎一样时它内部算出来的转轴有舍入误差，会报「轴没归一化」
			_aim = _aim.lerp(an, 1.0 - exp(-10.0 * dt)).normalized() if _aim.dot(an) > -0.98 else an
	var fwd := _flat()
	var right := fwd.cross(Vector3.UP).normalized()
	var c: Vector3 = center_fn.call()
	var bob := 0.11 * sin(_t * 2.1) + 0.03 * sin(_t * 3.7 + 1.0)
	var want := c + right * SIDE + Vector3(0.0, UPY + bob, 0.0) - fwd * BACK
	# 2026-12-04 跟随走弹簧阻尼（以前贴死在人旁边：12-01 为了遁光时不一卡一卡去掉过滞后；现在用连续的弹簧 + 拴绳，
	# 不是「落后一截再跳回来」，飞得快时就稳稳拖在 LEASH 那么远）
	if not _has_pos or _pos.distance_to(want) > SNAP_D:
		_pos = want
		_vel = Vector3.ZERO
		_has_pos = true
	else:
		_vel += ((want - _pos) * FOLLOW_K - _vel * FOLLOW_DAMP) * dt
		_pos += _vel * dt
		var off := _pos - want
		if off.length() > LEASH:
			_pos = want + off.normalized() * LEASH
	if _asleep:
		if show_to <= 0.0 and _rc_t <= 0.0 and _kick <= 0.0 and _flare <= 0.0 and _shake <= 0.0 and _mult_pop <= 0.0:
			if _spin != _spin_to:
				_spin = lerpf(_spin, _spin_to, 1.0 - exp(-12.0 * dt))
			if _lit != _lit_to:
				_lit = lerpf(_lit, _lit_to, 1.0 - exp(-18.0 * dt))
			if _col != _col_to:
				_col = _col.lerp(_col_to, 1.0 - exp(-10.0 * dt))
			if _show > 0.0001:
				_show = lerpf(_show, 0.0, 1.0 - exp(-20.0 * dt))
			global_position = _pos
			return
		_asleep = false
		if _ap != null:
			_ap.active = true
	_kick = maxf(_kick - dt * 7.0, 0.0)
	_flare = maxf(_flare - dt * 3.6, 0.0)
	_shake = maxf(_shake - dt * 4.5, 0.0)
	var jit := Vector3.ZERO
	if _shake > 0.0:
		jit = right * sin(_t * 70.0) * 0.07 * _shake
	global_position = _pos - _aim * 0.3 * _kick * _kick + jit
	# 盘面朝着出手方向（从身后看是整面）
	var z := -_aim
	var ref := Vector3.UP if absf(z.y) < 0.95 else Vector3.FORWARD
	var x := ref.cross(z).normalized()
	var bs := Basis(x, z.cross(x), z)
	# 移动时顺着速度仰一点、偏一点（轮子是被拖着走的）
	var pitch := clampf(_vel.dot(fwd) * 0.045, -0.45, 0.45)
	var yaw := clampf(-_vel.dot(right) * 0.035, -0.35, 0.35)
	bs = bs.rotated(right, -pitch).rotated(Vector3.UP, yaw)
	global_basis = bs
	_show = lerpf(_show, show_to, 1.0 - exp(-(8.0 if show_to > _show else 20.0) * dt))      # 收得快、出来得缓
	var s := (1.0 + 0.3 * _flare + 0.12 * _kick) * realm_k * (0.6 + 0.4 * _show)
	if _wheel != null:
		_wheel.visible = _show > 0.03
		_wheel.scale = Vector3.ONE * R_IDLE * 2.0 * s * _model_k * _show
	else:
		_mi.visible = _show > 0.03
		_mi.scale = Vector3.ONE * R_IDLE * 2.0 * s
	# 回转
	if _rc_t > 0.0:
		_rc_t -= dt
		var u := 1.0 - clampf(_rc_t / maxf(_rc_dur, 0.01), 0.0, 1.0)
		_lit = 8.0 * u
		if _rc_t <= 0.0:
			_lit = 8.0
			_lit_to = 8.0
			_flare = maxf(_flare, 0.7)
	else:
		_lit = lerpf(_lit, _lit_to, 1.0 - exp(-18.0 * dt))
	_spin = lerpf(_spin, _spin_to, 1.0 - exp(-12.0 * dt))
	_col = _col.lerp(_col_to, 1.0 - exp(-10.0 * dt))
	var glow := _col.lerp(Color(1.0, 0.82, 0.42), 0.55 + 0.2 * sin(_t * 6.0)) if _art else _col
	if _wheel != null:
		# 在自己的平面里转（平时慢转 + 出手 / 回转多转的那几格）；火焰动画出手时一下子转快
		_wheel.rotation = Vector3(0.0, 0.0, -(_spin + _t * SPIN_IDLE))
		if _ap != null:
			_ap.speed_scale = 1.0 + 2.5 * _flare + (2.0 if _rc_t > 0.0 else 0.0)
		if glow != _sh_col:
			_sh_col = glow
			_ov.set_shader_parameter(&"state_col", glow)
		var lit := clampf(_lit / 8.0, 0.0, 1.0)
		if lit != _sh_lit:
			_sh_lit = lit
			_ov.set_shader_parameter(&"lit", lit)
		if _flare != _sh_flare:
			_sh_flare = _flare
			_ov.set_shader_parameter(&"flare", _flare)
		if _shake != _sh_grey:
			_sh_grey = _shake
			_ov.set_shader_parameter(&"grey", _shake)
		var boost := 1.0 + (0.5 if _art else 0.0) + (0.4 if _rc_t > 0.0 else 0.0)
		if boost != _sh_boost:
			_sh_boost = boost
			_ov.set_shader_parameter(&"boost", boost)
	else:
		glow = glow.lerp(Color(0.3, 0.3, 0.34), _shake * 0.8)
		_mat.set_shader_parameter("spin", _spin + _t * 0.25)
		_mat.set_shader_parameter("spin_in", -_spin * 2.0 - _t * 1.1)
		_mat.set_shader_parameter("flare", _flare)
		_mat.set_shader_parameter("lit_n", ceilf(_lit - 0.01))
		_mat.set_shader_parameter("col_glow", glow)
		_mat.set_shader_parameter("alpha", _show * (0.92 - 0.25 * _shake))
	# 藏好了、动作也放完了：下一帧起只跟位置
	if show_to <= 0.0 and _show <= 0.03 and _rc_t <= 0.0 and _kick <= 0.0 and _flare <= 0.0 and _shake <= 0.0 and _mult_pop <= 0.0:
		_asleep = true
		if _ap != null:
			_ap.active = false
	_mult_pop = maxf(_mult_pop - dt * 3.5, 0.0)
	_lab.visible = _mult > 1.015 and _show > 0.5
	if _lab.visible:
		_lab.text = "×%.2f" % _mult
		_lab.position = Vector3(0.0, -R_IDLE * s - 0.2, 0.05)
		_lab.scale = Vector3.ONE * (1.0 + 0.5 * _mult_pop)
		_lab.modulate = Color(1.0, 0.86, 0.5).lerp(Color(1.0, 0.45, 0.25), clampf((_mult - 1.0) / 2.0, 0.0, 1.0))
