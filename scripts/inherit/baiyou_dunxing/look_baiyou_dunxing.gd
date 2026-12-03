extends RefCounted
## 上古传承「白幽遁形」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_baiyou_dunxing.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位形态）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = bd_body.gd（雾兜帽 + 磷青面纱 + 三条雾缕 + 两团雾灵）。形态（第 17 位）= 隐身中：雾缕拉长、脚下每 1.2 米冒一团淡雾
## （木偶本身的淡没 / 名牌 / 锁定跳过是第 18 位，remote_player 统一做）。故意不写 class_name。

const BdBody := preload("res://scripts/inherit/baiyou_dunxing/bd_body.gd")
const META := "bd16_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return BdBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := BdBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := BdBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := BdBody.of(hero)
	if b != null:
		b.call("set_form", on)


static func warm_nodes() -> Array:
	return []
