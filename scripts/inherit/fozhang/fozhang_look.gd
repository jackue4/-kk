extends RefCounted
## 金刚佛掌（2026-11-30）的外形工具：def 的 "look" 指到这里，联机木偶（remote_player._dragon_sync）按状态包里那几位调。
## 接口同化龙的 dragon_body.gd（attach_half / detach_half / set_half_aw），另加 set_form：
##   attach_half(hero, aw)   传承中（位 64）：第二版（11-30 晚）起挂常驻外形 fz_body.gd（金刚臂铠 / 绕身念珠 / 步步生莲 / 朱砂卍 / 青铜描边）
##   set_half_aw(hero, aw)   外形转觉醒配色（第 14 位）：臂铠赤金、念珠火色；法相在场一起换
##   detach_half(hero, fade) 传承结束：外形淡掉、法相还在就散掉
##   set_form(hero, on, aw)  法相（kit_fozhang.FORM_BIT = 第 17 位）：起 = 在他身后升起金刚法相（fz_faxiang.gd，红火金刚模型；12-01 第三版 = 神识压制的 16 米虚影），落 = 散去
## 本机自己的外形 / 法相由 kit_fozhang 直接建，不经过这里。故意不写 class_name。

const FzBody := preload("res://scripts/inherit/fozhang/fz_body.gd")
const FzFaxiang := preload("res://scripts/inherit/fozhang/fz_faxiang.gd")
const META := "fz_faxiang"


static func _fx_of(hero: Node3D) -> Node3D:
	if hero == null or not is_instance_valid(hero) or not hero.has_meta(META):
		return null
	var wr: Variant = hero.get_meta(META)
	var n: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
	if n is Node3D and is_instance_valid(n) and bool((n as Node3D).call("alive")):
		return n as Node3D
	return null


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta("fz_on", true)
	return FzBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := FzBody.of(hero)
	if b != null:
		b.call("set_aw", aw)
	var f := _fx_of(hero)
	if f != null:
		f.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta("fz_on"):
		hero.remove_meta("fz_on")
	var b := FzBody.of(hero)
	if b != null:
		b.call("detach", fade)
	var f := _fx_of(hero)
	if f != null:
		f.call("dismiss", maxf(fade, 0.5))
	if hero.has_meta(META):
		hero.remove_meta(META)


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var f := _fx_of(hero)
	var b := FzBody.of(hero)
	if on:
		if f == null:
			f = FzFaxiang.make(hero, aw, false, true)      # 第三版：神识压制的 16 米虚影
			if f != null:
				hero.set_meta(META, weakref(f))
		elif bool(f.get("aw")) != aw:
			f.call("set_aw", aw)
		if b != null:
			b.call("beads_mode", "hide")      # 念珠化作法相的项链
	else:
		if f != null:
			f.call("dismiss", 0.7)
			hero.remove_meta(META)
		if b != null:
			b.call("beads_mode", "orbit")


static func warm_nodes() -> Array:
	return []
