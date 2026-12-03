extends RefCounted
## 上古传承「红线同心」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_hongxian_tongxin.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位形态）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = ht_body.gd（腕上三圈红线 + 身后飘着的一圈线 + 金铃 + 腰间同心结）。形态（第 17 位）= 连着人：身后那圈收起（连到对方的那根由 FX_LINK 画）。故意不写 class_name。

const HtBody := preload("res://scripts/inherit/hongxian_tongxin/ht_body.gd")
const META := "ht31_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return HtBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := HtBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := HtBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := HtBody.of(hero)
	if b != null:
		b.call("set_form", on)


static func warm_nodes() -> Array:
	return []
