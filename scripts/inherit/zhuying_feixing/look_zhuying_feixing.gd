extends RefCounted
## 上古传承「逐影飞星」的外形接口（2026-12-02）：def 的 "look" 指到这里。
## 本机：kit_zhuying_feixing.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。
## 外形 = zf_body.gd：腰间四枚绕身飞星（亮几枚 = E 还剩几发）+ 身后夜靛长巾 + 夜靛描边。没有持续形态（第 17 位不用），set_form 空着。
## 故意不写 class_name。

const ZfBody := preload("res://scripts/inherit/zhuying_feixing/zf_body.gd")
const META := "zf47_look"


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	if hero == null or not is_instance_valid(hero):
		return null
	hero.set_meta(META, true)
	return ZfBody.attach(hero, aw)


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var b := ZfBody.of(hero)
	if b != null:
		b.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.has_meta(META):
		hero.remove_meta(META)
	var b := ZfBody.of(hero)
	if b != null:
		b.call("detach", fade)


static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void:
	pass


## 长巾材质（顶点色、不打光）摆一份
static func warm_nodes() -> Array:
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3.ZERO, Vector3.RIGHT * 0.1, Vector3.UP * 0.1]:
		im.surface_set_color(Color(0.2, 0.2, 0.5))
		im.surface_add_vertex(v)
	im.surface_end()
	mi.mesh = im
	mi.material_override = ZfBody.scarf_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [mi]
