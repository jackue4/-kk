extends RefCounted
## 上古传承「旋风破罡」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_xuanfeng_pogang.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = xp_body.gd：绕身三股小旋风 + 两前臂的螺旋风带 + 薄荷青描边。形态（第 17 位）= 旋风身：英雄藏起来、换成 3 米的龙卷 + 墨色人影芯。
## 故意不写 class_name。

const XpBody := preload("res://scripts/inherit/xuanfeng_pogang/xp_body.gd")
const META := "xp42_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return XpBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := XpBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := XpBody.of(hero)
	if b != null:
		b.call("detach", fade)
	else:
		XpBody.set_whirl(hero, false, false)


## 第 17 位 = 旋风身中：人藏进旋风里
static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	XpBody.set_whirl(hero, on, aw)
