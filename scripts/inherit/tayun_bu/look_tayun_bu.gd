extends RefCounted
## 上古传承「踏云步」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_tayun_bu.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = tb_body.gd：脚下两朵云 + 腰后祥云纹（云势三道弧）+ 右脚踝三颗踏数云珠。第 17 位 = 踏云中（空战里、传承在）：脚下云鼓亮。
## 故意不写 class_name。

const TbBody := preload("res://scripts/inherit/tayun_bu/tb_body.gd")
const META := "tb44_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return TbBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := TbBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := TbBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := TbBody.of(hero)
	if b != null:
		b.call("set_form", on)


static func warm_nodes() -> Array:
	return []
