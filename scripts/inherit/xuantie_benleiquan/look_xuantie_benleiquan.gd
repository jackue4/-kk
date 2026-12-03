extends RefCounted
## 上古传承「玄铁奔雷拳」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_xuantie_benleiquan.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form = 满雷）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。外形本体在 xb_body.gd。
## 故意不写 class_name。

const XbBody := preload("res://scripts/inherit/xuantie_benleiquan/xb_body.gd")


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	return XbBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := XbBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	var b := XbBody.of(hero)
	if b != null:
		b.call("detach", fade)


## 第 17 位 = 满雷：雷纹全亮、拳上缠电、脚下冒电火花
static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var b := XbBody.of(hero)
	if b == null and on:
		b = XbBody.attach(hero, aw)
	if b != null:
		b.call("set_full", on)
