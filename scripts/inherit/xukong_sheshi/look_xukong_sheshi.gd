extends RefCounted
## 上古传承「虚空摄石」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_xukong_sheshi.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色）。
##   attach_half  挂常驻外形 xs_body.gd（绕身紫晶 = 弹药、左掌心小黑洞、背上白边裂纹、紫色描边）
##   set_half_aw  换星渊配色
##   detach_half  抖动淡掉
##   set_form     不用第 17 位（裂隙是场上的节点、穿门是一下）
##   set_stones   远端绕身紫晶数（FX_STONES 带来）
## 故意不写 class_name。

const XsBody := preload("res://scripts/inherit/xukong_sheshi/xs_body.gd")
const META := "xs21_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return XsBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := XsBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := XsBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void:
	pass


static func set_stones(hero: Node3D, n: int) -> void:
	var b := XsBody.of(hero)
	if b != null:
		b.call("set_stones", n)


static func body_of(hero: Node3D) -> Node3D:
	return XsBody.of(hero)
