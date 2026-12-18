extends RefCounted
## VS-01 载具 · 飞行器表：名字 / 类型 / 一句话 / 车库性能卡五项、烘好的机身模型（assets/vehicle/<id>_body.res + <id>.webp，_tasks/vehicle/bake_lib.py 的 AIR）、
##   品质和价格（vh_own.gd）。2026-12-17 VA-01 飞行器系统做好了：操控档案在 va_tune.gd、飞的逻辑在 va_ctl.gd，usable() 放开；
##   show / top 按 _tasks/vehicle_air/fly_test.gd 的实测填（DESIGN.md 第 3 节）。
## 机身朝向同车：机头 +z、左边 +x、底贴地（y = 0）。故意不写 class_name。

const SH := preload("res://shaders/vehicle/vh_body.gdshader")

const ORDER := ["bamboo", "sword", "jet", "kite"]
## show = 车库性能卡五项（极速 加速 操控 升限 续航，0~10，按实测排）；top = 平飞极速（公里/时，推进再高三成左右）；box = 半宽 / 半长 / 高（米，烘焙尺寸）
const AIRS := {
	"bamboo": {"name": "竹蜻蜓", "kind": "单人旋翼", "desc": "慢悠悠，想停就停，原地掉头", "show": [3, 5, 10, 3, 6], "top": 120,
		"box": Vector3(0.8, 0.15, 0.39), "skins": [0.0, 0.30, 0.55, 0.80]},
	"sword": {"name": "御剑", "kind": "飞剑", "desc": "起步最猛，转身最灵，推进短促", "show": [7, 9, 8, 5, 4], "top": 260,
		"box": Vector3(0.46, 1.2, 0.36), "skins": [0.0, 0.12, 0.55, 0.78]},
	"jet": {"name": "勇士战机", "kind": "喷气战机", "desc": "直线最快，转弯要提前，不能悬停", "show": [10, 8, 4, 8, 6], "top": 360,
		"box": Vector3(1.7, 1.18, 2.22), "skins": [0.0, 0.25, 0.50, 0.75]},
	"kite": {"name": "逸韵飞鸢", "kind": "螺旋桨飞艇", "desc": "飞得最高最远，能悬停也能巡航", "show": [8, 4, 6, 10, 10], "top": 300,
		"box": Vector3(1.6, 1.13, 1.57), "skins": [0.0, 0.20, 0.45, 0.70]},
}


static func of(id: String) -> Dictionary:
	return AIRS.get(id, {})


## 能不能开（VA-01 起都能开）
static func usable(id: String) -> bool:
	return AIRS.has(id)


## 展示用的机身（车库转台、图标渲染）：一个 Node3D，里面一件网格，材质同车身（vh_body，hue 换涂装）
static func model(id: String, skin := 0, shadow := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Air_" + id
	var mat := ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("tex", load("res://assets/vehicle/%s.webp" % id))
	var d := of(id)
	mat.set_shader_parameter("tall", (d.get("box", Vector3.ONE) as Vector3).z)
	var sk: Array = d.get("skins", [0.0])
	mat.set_shader_parameter("hue", float(sk[posmod(skin, sk.size())]))
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/vehicle/%s_body.res" % id) as Mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	root.set_meta("mat", mat)
	return root
