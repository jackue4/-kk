extends RefCounted
## 上古传承「落英回风」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_luoying_huifeng.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 = 落英轨迹开着）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = lh_body.gd：背后樱枝 + 腰间落英 + 落英轨迹（身后 3 秒的路、终点旋花）+ 粉描边。
## set_form(on) = 轨迹开关：远端木偶的轨迹按它自己的位置历史画（不传位置）。故意不写 class_name。

const LhBody := preload("res://scripts/inherit/luoying_huifeng/lh_body.gd")
const META := "lh10_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return LhBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := LhBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := LhBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var b := LhBody.of(hero)
	if b == null and on:
		b = LhBody.attach(hero, aw)
	if b != null:
		b.call("set_trail", on)


static func warm_nodes() -> Array:
	return []
