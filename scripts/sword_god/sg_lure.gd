extends "res://scripts/combat/combatant.gd"
## 弹反时的「弹道」目标（2026-12-17 负责人：进可弹反模式后，按攻击优先锁弹道，不要锁 Boss、飞出去打它）。
## sg_volley 每帧把它摆到主角身前 2.2 米、朝着最近那一发能弹的东西；只有这时它在敌人组里，别的时候谁也锁不到它。
## 离主角 2.2 米：按攻击当场朝飞来的方向出手，不冲刺。打它什么也不发生（弹反由 sg_volley 按按键时机判）。
## 故意不写 class_name。

var on := false


func _init() -> void:
	kind = "mob"
	team = -1
	display_name = ""          # 不在目标面板上挂名字和血条（只是个瞄准点）
	hp = 1.0
	max_hp = 1.0
	body_r = 0.4
	set_meta("top_bar", true)  # 目标牌（vivid/target_tag.gd）认这个：身边不挂血条


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	set_foe(v)


func is_alive() -> bool:
	return on and is_inside_tree()


## 砍到它不算命中（-1）：不弹目标血条、不吃命中顿帧，弹反的反馈全由 sg_volley 给
func _take(_info: Dictionary, _from: Node) -> int:
	return -1
