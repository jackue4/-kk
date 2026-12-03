extends RefCounted
## 上古传承「朱砂霹雳弹」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_zhusha_pilidan.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = zp_body.gd：腰间三颗绕身的朱砂雷珠（= E 的弹药）+ 朱砂描边。没有「形态」（第 17 位不用），set_form 空着。
## 故意不写 class_name。

const ZpBody := preload("res://scripts/inherit/zhusha_pilidan/zp_body.gd")
const META := "zp36_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return ZpBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := ZpBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := ZpBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void:
	pass


static func warm_nodes() -> Array:
	return []
