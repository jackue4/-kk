extends RefCounted
## 上古传承「天羽剑诀」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_tianyu_jianjue.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
##   attach_half  挂常驻外形 tj_wings.gd（背上剑翎双翼 12 根 + 腰间金镡紫穗短剑 + 淡紫描边）
##   set_half_aw  换朱羽配色
##   detach_half  翎散成羽片飘落、淡掉
##   set_form     第 17 位 = 悬停中：翼展开 3.4 米、一直扇（远端看到「他在凌空瞄人」）；翼上翎数靠 FX_AMMO 同步
## 故意不写 class_name。

const TjWings := preload("res://scripts/inherit/tianyu_jianjue/tj_wings.gd")
const META := "tj0_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return TjWings.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var w := TjWings.of(hero)
	if w != null:
		w.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var w := TjWings.of(hero)
	if w != null:
		w.call("detach", fade)


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var w := TjWings.of(hero)
	if w == null:
		return
	w.call("set_open", 1.0 if on else 0.0, 1.18 if aw else 1.0)
	w.call("set_beat", on)


static func body_of(hero: Node3D) -> Node3D:
	return TjWings.of(hero)
