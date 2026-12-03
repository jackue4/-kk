extends RefCounted
## 上古传承「飞瀑凝霜」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_feipu_ningshuang.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = fn_body.gd：腰间水环 + 双肩霜晶 + 碧青描边。形态（第 17 位）= 冲浪中：脚下浪板 + 身后卷浪 + 两侧溅水。
## 故意不写 class_name。

const FnBody := preload("res://scripts/inherit/feipu_ningshuang/fn_body.gd")
const META := "fn29_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return FnBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := FnBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := FnBody.of(hero)
	if b != null:
		b.call("detach", fade)


## 第 17 位 = 冲浪中
static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var b := FnBody.of(hero)
	if b == null and on:
		b = FnBody.attach(hero, aw)
	if b != null:
		b.call("set_surf", on)
