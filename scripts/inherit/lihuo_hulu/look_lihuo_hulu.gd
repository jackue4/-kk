extends RefCounted
## 上古传承「离火葫芦」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_lihuo_hulu.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
##   attach_half  挂常驻外形 lh_gourd.gd（右手琥珀葫芦 + 嘴上一缕火 + 背后三颗小火珠 + 赤红描边）
##   set_half_aw  火换三昧真火（蓝白）
##   detach_half  葫芦冷成灰、缩回去
##   set_form     第 17 位 = 喷火中：葫芦嘴的火变大（远端看到「他在喷」；火流本身由 FX_SPRAY 画）。火候三档由 FX_HEAT 同步（lh_gourd.set_heat）
## 故意不写 class_name。

const LhGourd := preload("res://scripts/inherit/lihuo_hulu/lh_gourd.gd")
const META := "lh13_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return LhGourd.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var g := LhGourd.of(hero)
	if g != null:
		g.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var g := LhGourd.of(hero)
	if g != null:
		g.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var g := LhGourd.of(hero)
	if g != null:
		g.call("set_spray", on)


static func body_of(hero: Node3D) -> Node3D:
	return LhGourd.of(hero)
