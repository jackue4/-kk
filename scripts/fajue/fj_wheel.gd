extends Node3D
## 法诀 · 诀盘：悬在肩侧的一面立着的八卦盘。法术从盘口出去；它也是「身上带着法诀」的身份标识，顶替一半 HUD：
##   太极的颜色 = 下一道法术；八个卦象 = 这一轮还剩多少；出手时盘面鼓亮、往后一坐、转一格；一轮放完整盘飞转一圈重新亮起；
##   灵力不够时抖一下、暗一下。
## 挂在 Vfx.root 下自己贴着人走，不当主角的子节点（不跟着身体的姿势晃）。show_to = 0 时收起（遁光 / 空间跳跃途中）。故意不写 class_name。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")

const R_IDLE := 0.5
const SIDE := 1.0          # 往右肩外多远
const UPY := 0.72
const BACK := 0.3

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


func _ready() -> void:
	process_priority = 8      # 人和骨骼都摆完之后
	_mi = FjFx.rune(Vector3.ZERO, Vector3.BACK, R_IDLE, "sword", {"taiji": 1.0, "fill": 0.55, "prio": 3})
	_mi.get_parent().remove_child(_mi)
	add_child(_mi)
	_mi.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * R_IDLE * 2.0), Vector3.ZERO)
	_mat = _mi.get_meta("mat")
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
	var c: Vector3 = center_fn.call()
	var want := c + _right() * SIDE + Vector3(0.0, UPY + 0.05 * sin(_t * 1.7), 0.0) - _flat() * BACK
	# 位置不做滞后：人飞得快的时候「追着人」的盘会落后一截再跳回来，看着一卡一卡。贴着人走，浮动感只靠上下那一点起伏
	_pos = want
	_has_pos = true
	_kick = maxf(_kick - dt * 7.0, 0.0)
	_flare = maxf(_flare - dt * 3.6, 0.0)
	_shake = maxf(_shake - dt * 4.5, 0.0)
	var jit := Vector3.ZERO
	if _shake > 0.0:
		jit = _right() * sin(_t * 70.0) * 0.07 * _shake
	global_position = _pos - _aim * 0.3 * _kick * _kick + jit
	# 盘面朝着出手方向（从身后看是整面）
	var z := -_aim
	var ref := Vector3.UP if absf(z.y) < 0.95 else Vector3.FORWARD
	var x := ref.cross(z).normalized()
	global_basis = Basis(x, z.cross(x), z)
	_show = lerpf(_show, show_to, 1.0 - exp(-(8.0 if show_to > _show else 20.0) * dt))      # 收得快、出来得缓
	_mi.visible = _show > 0.03
	var s := (1.0 + 0.3 * _flare + 0.12 * _kick) * realm_k * (0.6 + 0.4 * _show)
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
	_mat.set_shader_parameter("spin", _spin + _t * 0.25)
	_mat.set_shader_parameter("spin_in", -_spin * 2.0 - _t * 1.1)
	_mat.set_shader_parameter("flare", _flare)
	_mat.set_shader_parameter("lit_n", ceilf(_lit - 0.01))
	var glow := _col.lerp(Color(1.0, 0.82, 0.42), 0.55 + 0.2 * sin(_t * 6.0)) if _art else _col
	_mat.set_shader_parameter("col_glow", glow.lerp(Color(0.3, 0.3, 0.34), _shake * 0.8))
	_mat.set_shader_parameter("alpha", _show * (0.92 - 0.25 * _shake))
	_mult_pop = maxf(_mult_pop - dt * 3.5, 0.0)
	_lab.visible = _mult > 1.015 and _show > 0.5
	if _lab.visible:
		_lab.text = "×%.2f" % _mult
		_lab.position = Vector3(0.0, -R_IDLE * s - 0.2, 0.05)
		_lab.scale = Vector3.ONE * (1.0 + 0.5 * _mult_pop)
		_lab.modulate = Color(1.0, 0.86, 0.5).lerp(Color(1.0, 0.45, 0.25), clampf((_mult - 1.0) / 2.0, 0.0, 1.0))
