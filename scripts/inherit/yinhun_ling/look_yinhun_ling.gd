extends RefCounted
## 上古传承「引魂铃」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_yinhun_ling.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
##   attach_half  挂常驻外形 yl_body.gd（右手青玉手铃 + 黄符、绕身三魂、青玉描边）
##   set_half_aw  换冥紫配色、魂火加到六团
##   detach_half  抖动淡掉、连铃一起摘
##   set_form     引魂铃没有「形态」（不用第 17 位），空着
## 故意不写 class_name。

const YlBody := preload("res://scripts/inherit/yinhun_ling/yl_body.gd")
const META := "yl5_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return YlBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := YlBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := YlBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void:
	pass


static func body_of(hero: Node3D) -> Node3D:
	return YlBody.of(hero)
