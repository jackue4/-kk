extends RefCounted
## 上古传承「琉璃护体」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_liuli_huti.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位形态）。
##   attach_half  挂常驻外形 lh_shield.gd（左臂晶盾 + 肩胸晶甲 + 身边小镜 + 浅蓝白描边）
##   set_half_aw  换墨琉璃
##   detach_half  晶片碎成彩色小晶块、抖动淡掉（碎裂，不是闪电）
##   set_form     第 17 位 = 琉璃金身中：全身罩上切面晶壳
## 故意不写 class_name。

const LhShield := preload("res://scripts/inherit/liuli_huti/lh_shield.gd")
const META := "lh17_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return LhShield.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := LhShield.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := LhShield.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := LhShield.of(hero)
	if b != null:
		b.call("set_shell", on)


static func body_of(hero: Node3D) -> Node3D:
	return LhShield.of(hero)
