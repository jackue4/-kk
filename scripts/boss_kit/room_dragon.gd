extends "res://scripts/tt_boss/tb_boss.gd"
## NET-01 房间版的烛阴：前半段同 room_golem.gd。镜像另补三样单机版只在真身上做的：天火和大招时砸人的火球、
## 三枚日核全碎的收场、身子的高度。故意不写 class_name。

var _seed := 0        # 这一招的随机种子，真身掷、镜像照抄
var _bear := Vector3.ZERO      # 这一招开始时真身看目标的水平方向
var _aim: Array = []           # 真身起手时 [目标位置, 目标速度, 自己的位置]，镜像定航线用
var _aim_on := false           # 正在照真身那份定航线
var _run_no := 0               # 收到第几份折返航线
var _run_used := 0


func _bn() -> Node:
	return director.get("bn") as Node


var net_rate := 1.0      # 镜像的快慢，bk_room.gd 的 _pace 调

func _process(delta: float) -> void:
	var d := delta * net_rate if puppet else delta
	if puppet and net_rate > 1.0 and d > Combat.MAX_DT:
		d *= 0.5      # 战斗时钟一帧最多走 1/30 秒，帧率低的手机分两步才追得上
		super(d)
	super(d)


func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	if puppet:
		return super(p, info, from)
	var d0 := my_dmg
	var h0 := p.own_hp
	var r := super(p, info, from)
	_bn().call("my_hit", str(p.name), my_dmg - d0, h0 - p.own_hp if p.has_meta("detached") else 0.0)
	return r


func net_damage(part: String, eff: float, raw: float) -> void:
	if not puppet and alive() and not invuln() and not bool(_bn().get("relaying")):
		_bn().call("aid_hit", part, eff)
	super(part, eff, raw)


func _shift(to: int) -> void:
	if not bool(_bn().call("hold_shift", to)):
		_tell_course()
		super(to)


func attack(nm: String) -> void:
	_tell_course()
	_aim_on = puppet and _aim.size() == 3
	_run_used = _run_no
	super(nm)
	_aim_on = false


## 掠袭折返那一趟是半路上重新瞄的，真身再报一次。镜像等它到，最多等 0.6 秒
func _strafe_run(left: int, cross: bool) -> void:
	if not cross:
		super(left, cross)
		return
	if not puppet:
		_seed = randi() & 0x7fffffff
		_bear = _flat(tgt_pos() - global_position)
		_bn().call("fire", "mx", [_seed, _bear, tgt_pos(), tgt_vel(), global_position])
		super(left, cross)
		return
	_run_wait(left, 0)


func _run_wait(left: int, n: int) -> void:
	if _run_no == _run_used and n < 12:
		_at(0.05, func() -> void: _run_wait(left, n + 1))
		return
	_aim_on = _run_no != _run_used and _aim.size() == 3
	_run_used = _run_no
	super._strafe_run(left, true)
	_aim_on = false


func tgt_pos() -> Vector3:
	return _aim[0] if _aim_on else super()


func tgt_vel() -> Vector3:
	return _aim[1] if _aim_on else super()


func _take_aim(tp: Variant, tv: Variant, p0: Variant) -> void:
	_aim = []
	if tp is Vector3 and tv is Vector3 and p0 is Vector3 and (tp as Vector3).is_finite() and (tv as Vector3).is_finite() and (p0 as Vector3).is_finite():
		_aim = [tp, (tv as Vector3).limit_length(200.0), p0]


## 每招开始前告诉镜像：绕塔方向、正要去的点、这一招的随机种子、目标在哪个方向。
## 不说的话火狱环、掠袭、断塔那一炮在两边各挑各的方向，龙的位置最多差两百多米。
## 目标站在哪也要报：两边看同一个人的位置差着网络延迟，盯的是助战时那边可能还没建出来，会退回瞄本机主角
func _tell_course() -> void:
	if not puppet:
		_seed = randi() & 0x7fffffff
		_bear = _flat(tgt_pos() - global_position)
		_bn().call("fire", "mv", [_orb_dir, f_goal, _seed, _bear, tgt_pos(), tgt_vel(), global_position])


func _dice(k := 0) -> float:
	return float(rand_from_seed(_seed + k * 7919)[0]) / 4294967295.0


## 离得远时两边自己算的方向差不多，只有贴脸时才用真身报的
func _bearing(tp: Vector3, p0: Vector3) -> Vector3:
	if _aim_on:
		p0 = _aim[2]
	return _bear if _hd(tp, p0) < 40.0 and _bear != Vector3.ZERO else super(tp, p0)


func _near_side(_tp: Vector3, _p0: Vector3, d: Vector3, ang: float) -> Vector3:
	return d.rotated(Vector3.UP, ang if _dice(int(ang * 100.0)) < 0.5 else -ang)


func _die() -> void:
	if bool(_bn().call("hold_die")):
		hp = maxf(hp, 1.0)
		return
	super()


func room_ult(left: float) -> void:
	ult_left = left
	_ult_t = ULT_LEN - left


## 天火（sky*）和大招时的火球（um*）只有真身在掷，落点告诉镜像；转场那一阵（sf*）两边各掷各的
func _meteor(p: Vector3, r: float, fall: float, tag: String, dmg: float) -> void:
	if not puppet and (tag.begins_with("sky") or tag.begins_with("um")):
		_bn().call("fire", "mt", [p, r, fall, tag, dmg])
	super(p, r, fall, tag, dmg)


func room_event(nm: String, d: Array) -> void:
	if nm == "mt" and d.size() >= 5 and alive():
		_meteor(d[0], float(d[1]), float(d[2]), str(d[3]), float(d[4]))
	elif nm == "mv" and puppet and d.size() >= 4 and d[0] is float and d[1] is Vector3 and d[2] is int and d[3] is Vector3:
		_orb_dir = -1.0 if float(d[0]) < 0.0 else 1.0
		f_goal = d[1]
		_seed = d[2]
		_bear = _flat(d[3])
		if d.size() >= 7:
			_take_aim(d[4], d[5], d[6])
	elif nm == "mx" and puppet and d.size() >= 5 and d[0] is int and d[1] is Vector3:
		_seed = d[0]
		_bear = _flat(d[1])
		_take_aim(d[2], d[3], d[4])
		_run_no += 1


func _ult_end(cleared: bool) -> void:
	super(cleared or (puppet and cores_left <= 0))


## 本体的镜像只跟水平位置，高度留在上一招的目标上：平时整个跟着真身飞
func _tick_mirror(_dt: float) -> void:
	_turn = turn[mini(phase, turn.size() - 1)]
	landed = false
	look_goal = 0.9
	f_face = 1 if phase == 1 else 0
	if net_pos.is_finite():
		fly_to(net_pos, 40.0, 40.0)
