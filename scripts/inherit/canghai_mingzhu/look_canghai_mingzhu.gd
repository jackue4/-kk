extends RefCounted
## 上古传承「沧海明珠」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_canghai_mingzhu.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form = 珠中游）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。外形本体 cm_body.gd，水珠 cm_bubble.gd。
## 故意不写 class_name。

const CmBody := preload("res://scripts/inherit/canghai_mingzhu/cm_body.gd")
const CmBubble := preload("res://scripts/inherit/canghai_mingzhu/cm_bubble.gd")
const META := "cm4_bubble"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	return CmBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := CmBody.of(hero)
	if b != null:
		b.call("set_aw", aw)
	var bb := bubble_of(hero)
	if bb != null:
		bb.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	var b := CmBody.of(hero)
	if b != null:
		b.call("detach", fade)
	set_form(hero, false, false)


static func bubble_of(hero: Node3D) -> Node3D:
	if hero == null or not is_instance_valid(hero) or not hero.has_meta(META):
		return null
	var wr: Variant = hero.get_meta(META)
	var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
	if o != null and is_instance_valid(o) and not bool((o as Node).get("_dead")):
		return o as Node3D
	return null


## 第 17 位 = 珠中游：罩上（摘掉）水珠。木偶的水珠跟着木偶（remote_player 有 center()；本机测试的假木偶跟 VoxelHero）
static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var cur := bubble_of(hero)
	if on and cur == null:
		var who: Node3D = hero
		var p := hero.get_parent()
		for i in 3:
			if p != null and p.has_method("center"):
				who = p as Node3D
				break
			p = p.get_parent() if p != null else null
		var bb := CmBubble.make(who, aw)
		if bb != null:
			hero.set_meta(META, weakref(bb))
	elif not on and cur != null:
		cur.call("fade")
		hero.remove_meta(META)
