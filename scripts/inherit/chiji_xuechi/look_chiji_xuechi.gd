extends RefCounted
## 上古传承「赤棘血池」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_chiji_xuechi.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
##   attach_half  挂常驻外形 cx_body.gd（荆冠、两臂荆棘藤、滴血、血红描边）
##   set_half_aw  换血月配色
##   detach_half  抖动淡掉
##   set_form     第 17 位 = 狂化（气血 ≤ 30%）：刺全亮、滴血加倍、荆冠脉动
##   set_rage     远端刺的长短（FX_RAGE 带来）
## 故意不写 class_name。

const CxBody := preload("res://scripts/inherit/chiji_xuechi/cx_body.gd")
const META := "cx43_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return CxBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := CxBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := CxBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := CxBody.of(hero)
	if b != null:
		b.call("set_frenzy", on)
		if on:
			b.call("set_rage", maxf(float(b.get("rage")), 0.75))


static func set_rage(hero: Node3D, m: float) -> void:
	var b := CxBody.of(hero)
	if b != null:
		b.call("set_rage", m)


static func body_of(hero: Node3D) -> Node3D:
	return CxBody.of(hero)
