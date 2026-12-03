extends RefCounted
## 上古传承「天罗银丝」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_tianluo_yinsi.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = ty_body.gd：背后蛛网光轮 + 双腕丝轮（垂丝）+ 荡丝次数三颗网心。第 17 位 = 荡丝中：网盘转快、垂丝收起（绳由 FX_SWING 画）。
## 故意不写 class_name。

const TyBody := preload("res://scripts/inherit/tianluo_yinsi/ty_body.gd")
const META := "ty33_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return TyBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := TyBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := TyBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := TyBody.of(hero)
	if b != null:
		b.call("set_form", on)


static func warm_nodes() -> Array:
	return []
