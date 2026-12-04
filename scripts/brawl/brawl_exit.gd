extends "res://scripts/hub_portal.gd"
## 万仙斗法场的出口（2026-12-03 第三轮）：悬在出生点身后天上的一扇圆形「天窗」，窗里是主城的实时画面。
## 用户：「斗法场的出口放在天上，出口不要展示黑洞，我希望能通过出口看到大厅的场景，有个视觉效果」
## 做法照灵田农场的透视门（hub_portal.gd）：一个自己有 World3D 的 SubViewport，里面摆主城网格的副本（共享网格 / 材质），
## 副本相机 = 门对门的变换 × 主镜头 —— 窗里画的就是飞过去以后会看到的；飞进窗里，主角 / 镜头按同一个变换整体搬回主城（无黑场、无载入）。
## 和农场门不同的只有外形：圆的、四周一整圈流光（不是立在地上的牌坊门洞），门脚的地光 / 花瓣不要（悬在天上）。
## 故意不写 class_name：用 preload 引用。

const ROUND := preload("res://shaders/brawl_exit_portal.gdshader")
const HOLE_K := 0.78                      # 窗洞半径占面片半边长的几成（外面一圈留给光晕；和着色器的 hole 一致）

var title := "归途"
var sub := "飞进天窗 · 回主城"
var font: Font
var _label: Label3D
var _sub: Label3D
var _t := 0.0


## 建好以后：门面片换成圆窗着色器，门前的花瓣 / 门脚地光收起来，窗上题字
func dress() -> void:
	_mat.shader = ROUND
	_mat.set_shader_parameter("hole", HOLE_K)
	set_fx_visible(false)
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = width
	var c := frame * Vector3(0.0, height * 0.5, 0.0)
	_label = Label3D.new()
	_label.text = title
	_label.font = font if font != null else Vfx.font
	_label.font_size = 96
	_label.pixel_size = 0.024
	_label.outline_size = 18
	_label.modulate = Color(1.0, 0.94, 0.82)
	_label.outline_modulate = Color(0.12, 0.06, 0.18, 0.85)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = false
	_label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS      # 写深度：不然景深按身后星空的距离把字糊掉
	add_child(_label)
	_label.global_position = c + Vector3(0.0, height * 0.5 * HOLE_K + 3.6, 0.0)
	_sub = Label3D.new()
	_sub.text = sub
	_sub.font = _label.font
	_sub.font_size = 56
	_sub.pixel_size = 0.02
	_sub.outline_size = 12
	_sub.modulate = Color(0.9, 0.9, 1.0, 0.92)
	_sub.outline_modulate = Color(0.08, 0.05, 0.16, 0.8)
	_sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sub.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS      # 写深度：不然景深按身后星空的距离把字糊掉
	add_child(_sub)
	_sub.global_position = c + Vector3(0.0, height * 0.5 * HOLE_K + 1.6, 0.0)


## 窗心（世界）
func center() -> Vector3:
	return frame * Vector3(0.0, height * 0.5, 0.0)


## 窗洞半径（米）
func hole_r() -> float:
	return width * 0.5 * HOLE_K


## 从窗的正面飞过圆形窗洞才算（农场门是方的、底边贴地；这扇是悬空的圆窗）
func crossed(a: Vector3, b: Vector3) -> bool:
	var inv := frame.affine_inverse()
	var la := inv * a
	var lb := inv * b
	if la.z <= 0.0 or lb.z > 0.0:
		return false
	var t := la.z / maxf(la.z - lb.z, 0.0001)
	var hit := la.lerp(lb, t)
	var d := Vector2(hit.x, hit.y - height * 0.5).length()
	return d < hole_r() * 0.96


func _process(dt: float) -> void:
	super._process(dt)
	_t += dt
	if _label != null:
		_label.visible = on
		_sub.visible = on
