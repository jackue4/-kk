extends RefCounted
## 上古传承「流霞缚仙绫」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_liuxia_fuxianling.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = lf_body.gd：两条（觉醒三条）飞天绫 + 腰间绫结 + 淡紫描边。形态（第 17 位）= 飞天滑翔中：绫带展开成翼 + 身后一路霞光。
## 故意不写 class_name。

const LfBody := preload("res://scripts/inherit/liuxia_fuxianling/lf_body.gd")
const META := "lf7_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return LfBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := LfBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := LfBody.of(hero)
	if b != null:
		b.call("detach", fade)


## 第 17 位 = 飞天滑翔中
static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var b := LfBody.of(hero)
	if b == null and on:
		b = LfBody.attach(hero, aw)
	if b != null:
		b.call("set_glide", on)
