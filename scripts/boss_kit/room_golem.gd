extends "res://scripts/city_boss/cb_boss.gd"
## NET-01 房间版的晶渊巨像：招式、样子一概照单机，只把命中报给服务端、换段和击破等账本（bk_room.gd）。
## 三只的这几个钩子一样（room_golem / room_dragon / room_eye），各自继承不同的本体，只能各写一份。故意不写 class_name。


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


## 中途进来正赶上大招：倒计时接到剩下的秒数
func room_ult(left: float) -> void:
	ult_left = left
