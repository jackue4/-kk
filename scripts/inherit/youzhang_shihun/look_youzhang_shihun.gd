extends RefCounted
## 上古传承「幽瘴噬魂」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_youzhang_shihun.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
##   attach_half  挂常驻外形 ys_body.gd（两条瘴气带、绕身魂骷髅、手上雾丝、品红紫描边）
##   set_half_aw  换噬魂配色
##   detach_half  抖动淡掉
##   set_form     第 17 位 = 瘴行中（他在自己的雾里）：脚下一直冒雾、描边加粗
##   set_souls    远端绕身骷髅数（FX_SOULS 带来）
## 故意不写 class_name。

const YsBody := preload("res://scripts/inherit/youzhang_shihun/ys_body.gd")
const META := "ys8_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return YsBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := YsBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := YsBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := YsBody.of(hero)
	if b != null:
		b.call("set_shroud", on)


static func set_souls(hero: Node3D, n: int) -> void:
	var b := YsBody.of(hero)
	if b != null:
		b.call("set_souls", n)


static func body_of(hero: Node3D) -> Node3D:
	return YsBody.of(hero)
