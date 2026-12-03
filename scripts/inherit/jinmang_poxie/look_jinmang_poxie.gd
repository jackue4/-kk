extends RefCounted
## 上古传承「金芒破邪」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_jinmang_poxie.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
##   attach_half  挂常驻外形 jp_body.gd（背后七芒星盘 + 额前星印 + 手边两张黄符 + 淡金白描边）
##   set_half_aw  换日曜配色
##   detach_half  星盘收成一点、熄灭
##   set_form     第 17 位 = 点星中：星盘转快、额前星鼓亮（对面看到「他在锁人」）
## 故意不写 class_name。

const JpBody := preload("res://scripts/inherit/jinmang_poxie/jp_body.gd")
const META := "jp26_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return JpBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := JpBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := JpBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(hero: Node3D, on: bool, _aw: bool) -> void:
	var b := JpBody.of(hero)
	if b != null:
		b.call("set_paint", on)


static func body_of(hero: Node3D) -> Node3D:
	return JpBody.of(hero)
