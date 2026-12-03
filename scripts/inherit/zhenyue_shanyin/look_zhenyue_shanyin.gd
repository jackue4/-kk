extends RefCounted
## 上古传承「镇岳山印」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_zhenyue_shanyin.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位形态）。
##   attach_half  挂常驻外形 sy_seal.gd（右手山印 + 岩石护肩 + 腰后浮石 + 脚踝石环 + 岩灰描边）
##   set_half_aw  换墨岳
##   detach_half  石块落地碎开、抖动淡掉
##   set_form     第 17 位 = 不动如山（站桩）中：脚下一圈石笋、浮石沉到脚边
## 故意不写 class_name。

const SySeal := preload("res://scripts/inherit/zhenyue_shanyin/sy_seal.gd")
const META := "zs41_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return SySeal.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := SySeal.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := SySeal.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := SySeal.of(hero)
	if b != null:
		b.call("root", on)


static func body_of(hero: Node3D) -> Node3D:
	return SySeal.of(hero)
