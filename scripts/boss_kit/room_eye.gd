extends "res://scripts/sf_boss/se_boss.gd"
## NET-01 房间版的渊瞳：前半段同 room_golem.gd。镜像另补：闭眼反击、敲掉四块晶的破绽、大招整桥塌落（原来一格一条消息，
## 一帧六十多条，并成几条）和塌完浮起来的落脚点、中途进来时已经塌掉的桥面。故意不写 class_name。

const CELLS := 30                 # 一条消息带几格：每格两个整数，房间转发的数组最多 64 个数
const UPS := [[-52.0, 13.0, 5.0], [-27.0, -15.0, 9.0], [4.0, 7.0, 6.5], [30.0, -13.0, 10.0], [54.0, 12.0, 5.5]]      # 同 se_boss._ult_collapse

var _bulk: Array = []             # 真身：整桥塌落时攒着的 [格号, 毫秒, ……]
var _bulk_on := false
var _sd := Vector2(-1.0, -1.0)    # 告诉过镜像的 [桥的哪一侧, 错到哪一头]
var _down_ids: Array = []         # 塌落的先后，浮上来的是最前面五格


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
		super(to)


func _die() -> void:
	if bool(_bn().call("hold_die")):
		hp = maxf(hp, 1.0)
		return
	super()


## 悬在哪一侧是真身抽的，好几招照着这一侧放：变了就先告诉镜像再出招
func attack(nm: String) -> void:
	if not puppet:
		_send_side(false)
	super(nm)


func _send_side(force: bool) -> void:
	var now := Vector2(_side, _lead)
	if force or now != _sd:
		_sd = now
		_bn().call("fire", "sd", [_side, _lead])


## 平时跟着真身飘。原来是自己按主角的位置算悬停点，两边抽的侧不同时会停到桥的另一头
func _tick_mirror(dt: float) -> void:
	if not net_pos.is_finite():
		super(dt)
		return
	_turn = turn[mini(phase, 2)]
	fly_to(net_pos, 24.0, 16.0)
	f_bob = 1.0


## 出招时飞得很慢（有的招几乎定住），起手时差的那几米会一直留着：差得多就挪过去，照轨迹冲的那几下不动它
func _tick_body(dt: float) -> void:
	if puppet and net_pos.is_finite() and not _trk.is_valid() and state != S.RISE and state != S.DYING and state != S.DEAD:
		f_goal.y = net_pos.y      # 高度也跟真身：各招的悬停高度是照起手时自己在哪算的，差的那几米会带着走完整招
	super(dt)
	if not puppet or _trk.is_valid() or not net_pos.is_finite() or state == S.RISE or state == S.DYING or state == S.DEAD:
		return
	var dy := net_pos.y - global_position.y      # 中途进来的一上来能差六七十米，光靠招里那点速度要爬好几秒
	var d := Vector3(net_pos.x - global_position.x, dy if absf(dy) > 4.0 else 0.0, net_pos.z - global_position.z)
	if d.length() > 2.0:
		global_position += d * (1.0 - exp(-2.5 * dt))


func _reflect() -> void:
	if not puppet:
		_bn().call("fire", "rf", [])
	super()


## 别的破绽（闭眼没人打、大招收尾）镜像自己会演，只有敲掉四块晶这一种要告诉它
func _down(sec: float) -> void:
	if not puppet and _broken_n == 4 and state != S.ULT and is_equal_approx(sec, 6.0):
		_bn().call("fire", "dn", [sec])
	super(sec)


func _crack(ids: Array, sec: float, push := 0.0, force := false) -> void:
	if not _bulk_on or puppet:
		super(ids, sec, push, force)
		return
	deck().call("break_cells", ids, sec, push)
	for id: int in ids:
		_bulk.append(id)
		_bulk.append(int(sec * 1000.0))
		_down_ids.append(id)


func _ult_collapse() -> void:
	_bulk.clear()
	_down_ids.clear()
	_bulk_on = true
	super()
	_bulk_on = false
	# 比真身晚一点点：等最后几条塌落到齐。真身也挂着：这几秒里可能换人指挥，他就成了镜像
	_at(3.45, func() -> void:
		if puppet:
			_float_up())
	if not puppet:
		_send_cells("fall")


func _send_cells(nm: String) -> void:
	for i in range(0, _bulk.size(), CELLS * 2):
		_bn().call("fire", nm, _bulk.slice(i, i + CELLS * 2))
	_bulk.clear()


func _float_up() -> void:
	var sm := (float(deck().get("s0")) + float(deck().get("s1"))) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in UPS.size():
		if k < _down_ids.size():
			var e: Array = UPS[k]
			deck().call("float_up", int(_down_ids[k]), sm + float(e[0]), float(e[1]), float(e[2]), 2.2 + 0.2 * float(k), rng.randf_range(-0.5, 0.5))


func room_event(nm: String, d: Array) -> void:
	match nm:
		"rf":
			_reflect()
		"sd":
			_side = float(d[0])
			_lead = float(d[1])
			_sd = Vector2(_side, _lead)
		"dn":
			_down(float(d[0]))
		"fall", "gone":
			var cells: Array = deck().get("cells")
			for i in range(0, d.size() - 1, 2):
				# 快照里的格子直接没，不再裂一遍
				deck().call("break_cells", [int(d[i])], float(d[i + 1]) * 0.001, 3.0)
				if nm == "fall":
					_down_ids.append(int(d[i]))
			if nm == "fall" and state == S.ULT:
				# 留下的那几格照真身的：脚下那格两边站的人不同
				var keep: Array = []
				for id in cells.size():
					if not bool(cells[id]["void"]) and int(cells[id]["st"]) == 0:
						keep.append(id)
				_u["keep"] = keep
		"up":
			if _down_ids.is_empty() and state != S.ULT:
				_down_ids = d.duplicate()
				_at(0.6, _float_up)      # 先等那几格掉下去


## 指挥者：有人中途进来，把已经塌掉的桥面补给他
func room_snap() -> void:
	_send_side(true)
	var cells: Array = deck().get("cells")
	_bulk.clear()
	for id in cells.size():
		if not bool(cells[id]["void"]) and int(cells[id]["st"]) != 0:
			_bulk.append(id)
			_bulk.append(10)
	_send_cells("gone")
	if not (deck().call("floats") as Array).is_empty():
		_bn().call("fire", "up", _down_ids.slice(0, UPS.size()))


func room_broken(p: BkPart) -> void:
	var k := p.part.substr(3)
	if sh.has(k):
		sh[k]["broken"] = true
		sh[k]["free"] = false
		sh[k]["hk"] = 1.0
