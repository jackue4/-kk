extends RefCounted
## 上古传承「熔岩崩拳」的外形接口（def 的 "look" 指到这里）。接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：
##   attach_half(hero, aw)   传承中（位 64）：挂常驻外形 rb_body.gd（熔岩拳甲 / 拳上余烬 / 步步熔痕 / 暗橙描边）
##   set_half_aw(hero, aw)   外形转觉醒配色（第 14 位）：拳甲烧红、缝里金白
##   detach_half(hero, fade) 传承结束：外形淡掉；钻地中被收掉的也把人现出来
##   set_form(hero, on, aw)  第 17 位（通用形态位）= 钻地中：远端把他的木偶藏起来（不然对面看见他贴着地面滑过去），出来时再现
## 本机：kit_rongyan_bengquan 的 on_fruit_begin / on_fruit_end 调 attach / detach；钻地时本机自己藏 player.hero。故意不写 class_name。

const RbBody := preload("res://scripts/inherit/rongyan_bengquan/rb_body.gd")
const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")
const META_HID := "rb38_hidden"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	return RbBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := RbBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var b := RbBody.of(hero)
	if b != null:
		b.call("detach", fade)
	if hero.has_meta(META_HID):
		hero.remove_meta(META_HID)
		hero.visible = true


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if on:
		if not hero.has_meta(META_HID):
			hero.set_meta(META_HID, true)
			hero.visible = false
	elif hero.has_meta(META_HID):
		hero.remove_meta(META_HID)
		hero.visible = true
		RbFx.splash(RbFx.ground(hero.global_position), 1.4, aw)


static func warm_nodes() -> Array:
	return []
