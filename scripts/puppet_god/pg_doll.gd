extends RefCounted
## 神的材质（法相 / 长爪 / 真身 / 莲座共用）：pg_god.gdshader + 墨线 pg_hull.gdshader；参数对一组材质一起写。故意不写 class_name。

const SH := preload("res://shaders/puppet_god/pg_god.gdshader")
const SH_HULL := preload("res://shaders/puppet_god/pg_hull.gdshader")

## 颜色：idol = 天上的法相（夜紫鎏金）；true = 台上的真身（绛黑描金）；lotus = 莲座，用原贴图
const SKIN := {
	"idol": {"arm_d": Color(0.15, 0.07, 0.30), "arm_l": Color(0.58, 0.42, 0.82), "shd": Color(0.52, 0.40, 0.80)},
	"true": {"arm_d": Color(0.27, 0.05, 0.21), "arm_l": Color(0.86, 0.28, 0.44), "arm_k": Vector2(0.05, 0.42), "fire_d": Color(0.86, 0.10, 0.16), "fire_m": Color(1.0, 0.70, 0.20), "fire_h": Color(1.0, 0.97, 0.78), "shd": Color(0.56, 0.42, 0.80), "rim": Color(1.0, 0.86, 0.52)},
	"lotus": {"recolor": 0.0, "shd": Color(0.62, 0.40, 0.74), "arm_d": Color(0.42, 0.03, 0.16), "arm_l": Color(0.96, 0.20, 0.28), "fire_d": Color(0.60, 0.24, 0.20), "fire_m": Color(1.0, 0.70, 0.26), "fire_h": Color(1.0, 0.95, 0.78)},
}

var mat: ShaderMaterial
var hull: ShaderMaterial
var _last := {}


func setup(meshes: Array, unit: float, level: Node, skin: String, px := 2.2) -> void:
	mat = ShaderMaterial.new()
	mat.shader = SH
	hull = ShaderMaterial.new()
	hull.shader = SH_HULL
	hull.set_shader_parameter("doll", 0.0)
	hull.set_shader_parameter("unit", unit)
	hull.set_shader_parameter("px", px)
	hull.set_shader_parameter("max_w", 0.3)
	var sk := colors(skin)
	for k: String in sk:
		mat.set_shader_parameter(k, sk[k])
	if level != null and level.get("sun") is DirectionalLight3D:
		mat.set_shader_parameter("sun_dir", (level.get("sun") as DirectionalLight3D).global_basis.z)
	mat.next_pass = hull
	for mi: MeshInstance3D in meshes:
		var m0 := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if m0 != null:
			mat.set_shader_parameter("tex", m0.albedo_texture)
		mi.material_override = mat
		mi.extra_cull_margin = 2.0      # 模型自身单位，还会乘放大倍数；动作甩得开，留一点
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 兼容渲染没有桌面那道压暗的色调映射，甲要自己压一档，两边才像同一个神
static func colors(skin: String) -> Dictionary:
	var d: Dictionary = (SKIN[skin] as Dictionary).duplicate()
	if skin != "lotus" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		for k: String in ["arm_d", "arm_l"]:
			var c: Color = d[k]
			d[k] = Color(c.r * 0.62, c.g * 0.55, c.b * 0.66)
	return d


## 写参数（没变就不写）
func put(k: String, v: Variant, both := false) -> void:
	if _last.has(k) and _last[k] == v:
		return
	_last[k] = v
	mat.set_shader_parameter(k, v)
	if both:
		hull.set_shader_parameter(k, v)


func unit(u: float) -> void:
	hull.set_shader_parameter("unit", u)
