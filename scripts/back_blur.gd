extends MeshInstance3D
## 场景外的背景虚化（2026-12-04）：一张贴着主镜头的全屏面片，取代镜头自带的远景虚化（景深，main.gd 里把 cam.attributes 置空了）。
## 用户：「镜头模糊的问题，不止是大厅，全局都是这样，你统一改造一下，我只需要场景外面的地方是背景虚化的即可」
## 为什么不用景深：景深只按离镜头多远糊，天空算无限远，飘在天上的半透明东西（题字、门、技能特效）不写深度，跟着天空一起糊。
## 这里按世界坐标判断「在不在场景里」（着色器 shaders/back_blur.gdshader）：天空不碰、场景范围以内不碰、范围外越远越糊；特效画在它后面，永远清楚。
## 场景范围每帧问一次：
##   · 关卡有 scene_bounds() → [圆心 Vector3, 水平半径, 过渡米数]（斗法场）
##   · 在主城 → hub.scene_bounds()，另带头顶几颗星球（keep 球，不算场景外）
##   · 其它（大世界是一圈循环的、没有边）→ 以主角为圆心 DEFAULT_R 米
## 只在电脑（Forward+）上建（main.gd）：手机 / 网页的兼容渲染器不读整屏画面。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/back_blur.gdshader")
const Quality := preload("res://scripts/quality.gd")
const DEFAULT_R := 300.0
const DEFAULT_T := 400.0

var main: Node
var _mat: ShaderMaterial
var on := true                       # 自检对照开关


func _ready() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	mesh = qm
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = Material.RENDER_PRIORITY_MIN      # 半透明里最先画：之后的特效都盖在它上面
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	position = Vector3(0.0, 0.0, -1.0)
	_mat.set_shader_parameter("keep", [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])


func _process(_dt: float) -> void:
	# 法诀 / 启灵 / 图鉴这类页面自己搭台子、换了自己的镜头（台子摆在几千米外），这时不能糊（12-04 用户：「法诀的界面也变糊了」）。
	# 着色器里也会按镜头再判一次（反射之类的子视口镜头）。
	visible = on and bool(Quality.value("back_blur", true)) and get_viewport().get_camera_3d() == get_parent()
	if not visible or main == null:
		return
	var b: Array = []
	var keep: Array = []
	var lv: Variant = main.get("level")
	var hub: Variant = main.get("hub")
	if lv != null and is_instance_valid(lv) and (lv as Node).has_method("scene_bounds"):
		b = (lv as Node).call("scene_bounds")
	elif lv == null and hub != null and is_instance_valid(hub) and bool((hub as Node).get("active")) and (hub as Node).has_method("scene_bounds"):
		b = (hub as Node).call("scene_bounds")
		if (hub as Node).has_method("scene_keep"):
			keep = (hub as Node).call("scene_keep")
	if b.size() < 3:
		var pl: Node3D = main.get("player")
		b = [pl.global_position if pl != null else Vector3.ZERO, DEFAULT_R, DEFAULT_T]
	_mat.set_shader_parameter("center", b[0])
	_mat.set_shader_parameter("radius", float(b[1]))
	_mat.set_shader_parameter("trans", float(b[2]))
	var k4: Array = []
	for i in 6:      # 着色器里 keep[6]（12-09 主城头顶加了第 5 颗涩谷）
		k4.append(keep[i] if i < keep.size() else Vector4.ZERO)
	_mat.set_shader_parameter("keep", k4)
