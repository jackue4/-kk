extends RefCounted
## 上古传承「枯木回春印」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_kumu_huichunyin.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 = 扎根中）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = kh_body.gd：背后枯枝冠 + 树皮臂铠 + 落叶 + 头顶春意五叶 + 新绿描边；set_form(on) = 扎根（脚下树根、枝冠长高）。故意不写 class_name。

const KhBody := preload("res://scripts/inherit/kumu_huichunyin/kh_body.gd")
const META := "kh30_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return KhBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := KhBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := KhBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var b := KhBody.of(hero)
	if b == null and on:
		b = KhBody.attach(hero, aw)
	if b != null:
		b.call("set_rooted", on)


static func warm_nodes() -> Array:
	return []
