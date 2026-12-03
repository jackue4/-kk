extends RefCounted
## 上古传承「紫电双斩」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_zidian_shuangzhan.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位形态）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
##   attach_half  挂常驻外形 zs_blades.gd（双刀 + 腰后雷印 + 电紫描边）
##   set_half_aw  换白雷配色（墨黑刀 + 白蓝电）
##   detach_half  刀散成电火花、抖动淡掉
##   set_form     第 17 位 = 紫电缠身中：刀上的电弧密三倍
## 雷印数不走状态位：kit 发 FX_MARKS，远端 remote_fx 找到木偶身上的 ZsBlades 设 set_marks。故意不写 class_name。

const ZsBlades := preload("res://scripts/inherit/zidian_shuangzhan/zs_blades.gd")
const META := "zs22_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return ZsBlades.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := ZsBlades.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := ZsBlades.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := ZsBlades.of(hero)
	if b != null:
		b.call("aura", on)


static func body_of(hero: Node3D) -> Node3D:
	return ZsBlades.of(hero)
