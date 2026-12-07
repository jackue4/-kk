extends Node3D
## 上古传承的「立体卡」（2026-12-02。用户：「现在传承卡片整体3d感很弱，我想让你做类似漫威snap、炉石传说那种卡牌展示效果，要用上最牛的渲染，做出令人惊叹的效果」）。
## 原来拿在眼前把玩的那张卡 = 一张 2D 画好的卡面贴在一块面片上，怎么转都是一张纸。这里换成真的分层：
##   侧边（一圈有厚度的网格）
##   卡身（card3d_body）：素净的哑光卡框（一块本阶的深色 + 细金线）+ 往卡里陷进去的画窗——窗里是分层取景的小世界（云气 / 两重山 / 天），卡一歪近处走得快、远处几乎不动
##   影（card3d_shadow）：灵丹投在卡面上的影，随主灯和卡的朝向挪
##   灵光（card3d_glow）：夹在卡面和丹之间的一团很淡的晕
##   灵丹（card3d_subject）：顶点按浮雕图真的鼓出来，比画窗大、从卡框里探出来（破框）
##   小件（card3d_part）：品阶章、名牌、觉醒珠、本命章、份数牌，各自浮在不同的高度
## 灯在着色器里自己算、钉在镜头上（见 card3d_inc.gdshaderinc）：卡一转，明暗和影子跟着走。
## 质感第二版（同一天）：第一版是掐丝珐琅 + 金属反光 + 清漆高光 + 金砂 + 箔光 + 卡前浮尘。用户看过：
##   「卡片的3D感是有了，但是整个画面的渲染太实了，有点油腻，我不需要这么强的效果，画面要干净 整洁一点」、「卡片渲染一闪闪的，注意这个问题」。
##   现在一律哑光、没有反光和亮点；立体感只靠分层、视差、鼓出来的轮廓和影子。**别再往回加反光 / 闪粉 / 浮尘**。
## 第三版（同一天）：他接着问「卡片打开后，之前的shader流光效果怎么没了，可以加回去吗」——品阶的流光（老 2D 卡面上的那几样）加回来了，
##   着色器 card3d_inc 的 card_flow：一道光连着扫过卡框、灵丹、名牌。流光是他要的；反光 / 闪粉 / 浮尘是他不要的，别混为一谈。
##   紧接着：「神品卡的流光方式跟其它的朝向不一样，一并调整，之前神品卡的效果还有个燃烧的感觉，这些都要还原」——四阶的光统一成同一个走向；
##   卡外一圈的辉光和神阶卡缘的金辉（贴边亮线 + 往上升的光丝）照老卡面搬回来（card3d_aura.gdshader）。
## 侧过去（快看不见正面）时各层自动收回卡面（不然像一摞飘着的纸片），转回来再弹开；亮相 pop_in() 也是「从一张平卡弹成立体」。
##
## 本地坐标：卡平躺在 XZ 面上，正面朝 +Y，卡顶 = −Z，卡宽 = 1、高 = 1.5（要多大外面缩放这个节点）。背面不归这里管（外面自己摆一张卡背，放在 y = −THICK 以下）。
## 用法：
##   var c: Node3D = Card3D.new(); parent.add_child(c); c.call("setup", lite)
##   c.call("set_card", "hualong")            # 按存档读 拥有 / 觉醒 / 本命 / 份数；set_card(id, false) + set_state(...) = 不按存档
##   每帧 c.call("tick", dt, 镜头的世界坐标)；c.pop_in() 亮相；c.light = 指针偏了多少（−1..1，主灯跟着走）
## 故意不写 class_name：用 preload 引用。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const SH_BODY := "res://shaders/card3d_body.gdshader"
const SH_SUBJECT := "res://shaders/card3d_subject.gdshader"
const SH_SOFT := "res://shaders/card3d_subject_soft.gdshader"
const SH_SHADOW := "res://shaders/card3d_shadow.gdshader"
const SH_GLOW := "res://shaders/card3d_glow.gdshader"
const SH_PART := "res://shaders/card3d_part.gdshader"
const SH_EDGE := "res://shaders/card3d_edge.gdshader"
const SH_AURA := "res://shaders/card3d_aura.gdshader"
const CLOUD := "res://assets/inherit/card3d/cloud.png"
const RELIEF_DIR := "res://assets/inherit/relief/"

const THICK := 0.032                  # 卡多厚
const SUB_AT := Vector2(0.0, -0.2)    # 灵丹那张面片的中心（卡面坐标：x 右、y 下）
const SUB_S := 0.98                   # 边长（比画窗的 0.79 大：探出卡框；再大就把窗里的山海全挡了）
const BULGE := 0.26                   # 鼓多高（× 边长；和着色器 / make_relief.py 对齐）
## 各层离卡面多高（全立体时；实际 = 这个数 × 立体程度）
const Y_AURA := 0.03
const Y_SUB := 0.06
const Y_PIP := 0.02
const Y_GEM := 0.065
const Y_PLATE := 0.08
const Y_BADGE := 0.09

## 五个品阶的一套配色：金线、卡框的底色、画窗里的天色 / 天边 / 日月 / 云气 / 山，再加三样效果给多少（rays = 日月的几道淡光，flow = 品阶的流光（着色器 card_flow；凡阶没有），aura = 丹背后的晕，halo = 卡外一圈本阶颜色的辉光，burn = 神阶卡缘往上升的金辉；后两样在 card3d_aura，数值照老 2D 卡面）
const LOOK := [
	{"metal": Color(0.8, 0.81, 0.83), "enamel": Color(0.2, 0.23, 0.29), "sky_top": Color(0.12, 0.15, 0.22), "sky_hor": Color(0.56, 0.61, 0.68),
		"sun": Color(0.95, 0.95, 0.92), "mist": Color(0.72, 0.76, 0.8), "peak": Color(0.18, 0.22, 0.28), "rays": 0.0, "flow": 0.0, "aura": 0.2, "halo": 0.0, "burn": 0.0},
	{"metal": Color(0.86, 0.84, 0.66), "enamel": Color(0.07, 0.27, 0.22), "sky_top": Color(0.04, 0.16, 0.16), "sky_hor": Color(0.36, 0.72, 0.58),
		"sun": Color(0.88, 1.0, 0.84), "mist": Color(0.64, 0.88, 0.78), "peak": Color(0.05, 0.22, 0.19), "rays": 0.0, "flow": 0.85, "aura": 0.26, "halo": 0.0, "burn": 0.0},
	{"metal": Color(0.9, 0.84, 0.64), "enamel": Color(0.08, 0.16, 0.38), "sky_top": Color(0.03, 0.07, 0.2), "sky_hor": Color(0.26, 0.5, 0.86),
		"sun": Color(0.82, 0.92, 1.0), "mist": Color(0.56, 0.72, 0.98), "peak": Color(0.04, 0.1, 0.24), "rays": 0.25, "flow": 0.85, "aura": 0.3, "halo": 0.16, "burn": 0.0},
	{"metal": Color(0.94, 0.84, 0.62), "enamel": Color(0.24, 0.1, 0.36), "sky_top": Color(0.09, 0.04, 0.2), "sky_hor": Color(0.74, 0.4, 0.84),
		"sun": Color(1.0, 0.84, 0.96), "mist": Color(0.84, 0.64, 0.94), "peak": Color(0.13, 0.05, 0.23), "rays": 0.5, "flow": 0.85, "aura": 0.36, "halo": 0.46, "burn": 0.0},
	{"metal": Color(0.98, 0.82, 0.48), "enamel": Color(0.4, 0.09, 0.07), "sky_top": Color(0.2, 0.06, 0.06), "sky_hor": Color(1.0, 0.66, 0.26),
		"sun": Color(1.0, 0.93, 0.72), "mist": Color(1.0, 0.82, 0.56), "peak": Color(0.3, 0.1, 0.06), "rays": 0.8, "flow": 0.9, "aura": 0.42, "halo": 0.62, "burn": 1.0},
	# 第 6 套 = 帝阶（2026-12-07，白金 + 棱彩，照样哑光素净）：珠光白的卡框、冷银的细线，画窗里是一方霜夜（深靛的天、冰白的月晕），
	# 流光 = 一片很宽很淡的珠光慢慢漂（card_flow 的帝阶分支，没有高光芯），卡外一圈白晕 + 贴边一线棱彩（prism，card3d_aura）；没有神阶那种往上升的金辉
	{"metal": Color(0.62, 0.66, 0.76), "enamel": Color(0.8, 0.815, 0.85), "sky_top": Color(0.03, 0.04, 0.12), "sky_hor": Color(0.3, 0.4, 0.76),
		"sun": Color(0.93, 0.97, 1.0), "mist": Color(0.46, 0.55, 0.84), "peak": Color(0.07, 0.09, 0.2), "rays": 0.6, "flow": 0.9, "aura": 0.4, "halo": 0.5, "burn": 0.0, "prism": 1.0},
]

## 字图（一只小 2D 视口）里各块在哪（UV）
const CELL_NAME := Vector4(0.0, 0.0, 1.0, 0.5)
const CELL_TIER := Vector4(0.0, 0.5, 0.25, 0.5)
const CELL_MING := Vector4(0.25, 0.5, 0.25, 0.5)
const CELL_CNT := Vector4(0.5, 0.5, 0.5, 0.5)

## 小视口里画字的那个控件：名字 / 品阶的字 / 「命」/ 份数。只用一种字号（每种字号另开一页字库贴图），大小靠缩放。
class Ink extends Control:
	const FS := 64
	var name_s := ""
	var tier_s := ""
	var cnt_s := ""

	func _draw() -> void:
		var bf: Font = UiStyle.brush()
		_fit(bf, name_s, Rect2(20, 0, 472, 128), 1.3)
		_fit(bf, tier_s, Rect2(0, 128, 128, 128), 1.45)
		_fit(bf, "命", Rect2(128, 128, 128, 128), 1.45)
		if cnt_s != "":
			if cnt_s == "永":
				_fit(bf, cnt_s, Rect2(256, 128, 256, 128), 1.3)
			else:
				# 「×」用正文楷体（毛笔字库里没有这个字），数字照旧毛笔
				var xf: Font = UiStyle.kai()
				var xw := xf.get_string_size("×", HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
				var nw := bf.get_string_size(cnt_s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
				var sc := minf(1.3, 220.0 / maxf(xw * 0.8 + nw, 1.0))
				var x0 := 384.0 - (xw * 0.8 + nw) * sc * 0.5
				_put(xf, "×", Vector2(x0 + xw * 0.4 * sc, 192.0), sc * 0.8)
				_put(bf, cnt_s, Vector2(x0 + (xw * 0.8 + nw * 0.5) * sc, 192.0), sc)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## 把一串字摆进 r 正中：最大放大到 k 倍，太宽就缩
	func _fit(f: Font, s: String, r: Rect2, k: float) -> void:
		if s == "":
			return
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		_put(f, s, r.get_center(), minf(k, r.size.x * 0.96 / maxf(w, 1.0)))

	func _put(f: Font, s: String, c: Vector2, sc: float) -> void:
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		draw_set_transform(c, 0.0, Vector2(sc, sc))
		draw_string(f, Vector2(-w * 0.5, f.get_ascent(FS) - f.get_height(FS) * 0.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color.WHITE)


static var _quad: PlaneMesh
static var _grid: PlaneMesh
static var _grid_lite: PlaneMesh
static var _edge: ArrayMesh

var lite := false
var mini := false
var id := ""
var tier := 0
var owned := true
var aw := 0
var bound := false
var cnt := -1
var perm := false
var pop := 1.0                 # 想要多立体（0 = 平卡）
var light := Vector2.ZERO      # 主灯跟着指针挪多少（−1..1）
var dim := 0.0
var alpha := 1.0
var hot := 0.0
var depth_now := 1.0           # 这一帧实际多立体（弹簧 + 侧过去收扁之后）

var _mats: Array = []
var _m_body: ShaderMaterial
var _m_sub: ShaderMaterial
var _m_soft: ShaderMaterial
var _m_shadow: ShaderMaterial
var _m_aura: ShaderMaterial
var _m_halo: ShaderMaterial     # 卡外面那一圈：辉光 + 神阶的金辉（card3d_aura）
var _m_gem: ShaderMaterial
var _m_plate: ShaderMaterial
var _m_badge: ShaderMaterial
var _m_cnt: ShaderMaterial
var _m_pips: Array = []
var _n_sub: MeshInstance3D
var _n_soft: MeshInstance3D
var _n_badge: MeshInstance3D
var _n_cnt: MeshInstance3D
var _lift: Array = []          # [节点, 全立体时离卡面多高, 最低多高]
var _ink_vp: SubViewport
var _ink: Ink
var _t := 0.0
var _pop := 1.0
var _pop_v := 0.0
var _built := false


## p_mini = 小卡（启灵十连那种一屏十张的）：灵丹的网格用稀的那份
func setup(p_lite := false, p_mini := false) -> void:
	if _built:
		return
	_built = true
	lite = p_lite
	mini = p_mini
	_t = randf() * 30.0
	_meshes()
	# 字图
	_ink_vp = SubViewport.new()
	_ink_vp.size = Vector2i(512, 256)
	_ink_vp.transparent_bg = true
	_ink_vp.disable_3d = true
	_ink_vp.gui_disable_input = true
	_ink_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_ink_vp)
	_ink = Ink.new()
	_ink.size = Vector2(512, 256)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_vp.add_child(_ink)
	var cloud := load(CLOUD) as Texture2D
	# 侧边
	var en := MeshInstance3D.new()
	en.mesh = _edge
	en.material_override = _mat(SH_EDGE, -1)      # 半透明（正对着人时淡掉，见着色器），先于卡身画
	add_child(en)
	# 卡外面那一圈（辉光 / 神阶的金辉）：比卡大一圈的加色面片，贴在卡面那一层、先于卡身画
	_m_halo = _mat(SH_AURA, -2)
	_m_halo.set_shader_parameter("cloud_tex", cloud)
	_m_halo.set_shader_parameter("size", Vector2(1.5, 2.0))
	_m_halo.set_shader_parameter("seed", randf())
	_layer(_m_halo, Vector2.ZERO, Vector2(1.5, 2.0), 0.0, 0.0)
	# 卡身
	_m_body = _mat(SH_BODY, 0)
	_m_body.set_shader_parameter("cloud_tex", cloud)
	_m_body.set_shader_parameter("seed", randf())
	_layer(_m_body, Vector2.ZERO, Vector2(1.0, 1.5), 0.0, 0.0)
	# 影
	_m_shadow = _mat(SH_SHADOW, 1)
	_m_shadow.set_shader_parameter("rect", Vector4(0.0, 0.0, 1.0, 1.5))
	_m_shadow.set_shader_parameter("sub", Vector3(SUB_AT.x, SUB_AT.y, SUB_S))
	_m_shadow.set_shader_parameter("lift", Y_SUB + BULGE * SUB_S * 0.45)
	_layer(_m_shadow, Vector2.ZERO, Vector2(1.0, 1.5), 0.0, 0.002)
	# 灵光
	_m_aura = _mat(SH_GLOW, 2)
	_layer(_m_aura, SUB_AT, Vector2(1.2, 1.2), Y_AURA, 0.003)
	# 觉醒珠
	for i in 4:
		var pm := _mat(SH_PART, 3)
		pm.set_shader_parameter("kind", 2)
		pm.set_shader_parameter("size", Vector2(0.064, 0.064))
		_layer(pm, Vector2(-0.135 + 0.09 * float(i), 0.69), Vector2(0.064, 0.064), Y_PIP, 0.004)
		_m_pips.append(pm)
	# 灵丹：先一遍不透明（裁切，写深度），再一遍半透明把边抹软
	var gm: PlaneMesh = _grid_lite if (lite or mini) else _grid
	_m_sub = _mat(SH_SUBJECT, 0)
	_n_sub = _layer(_m_sub, SUB_AT, Vector2(SUB_S, SUB_S), Y_SUB, 0.005, gm)
	_m_soft = _mat(SH_SOFT, 4)
	_n_soft = _layer(_m_soft, SUB_AT, Vector2(SUB_S, SUB_S), Y_SUB, 0.005, gm)
	for n: MeshInstance3D in [_n_sub, _n_soft]:
		n.custom_aabb = AABB(Vector3(-0.6, -0.1, -0.6), Vector3(1.2, 0.6, 1.2))
	# 品阶章、名牌、本命章、份数牌
	_m_gem = _mat(SH_PART, 5)
	_m_gem.set_shader_parameter("kind", 1)
	_m_gem.set_shader_parameter("size", Vector2(0.2, 0.2))
	_m_gem.set_shader_parameter("cell", CELL_TIER)
	_layer(_m_gem, Vector2(-0.362, -0.612), Vector2(0.2, 0.2), Y_GEM, 0.006)
	_m_plate = _mat(SH_PART, 5)
	_m_plate.set_shader_parameter("kind", 0)
	_m_plate.set_shader_parameter("size", Vector2(0.84, 0.21))
	_m_plate.set_shader_parameter("cell", CELL_NAME)
	_layer(_m_plate, Vector2(0.0, 0.535), Vector2(0.84, 0.21), Y_PLATE, 0.006)
	_m_badge = _mat(SH_PART, 6)
	_m_badge.set_shader_parameter("kind", 3)
	_m_badge.set_shader_parameter("size", Vector2(0.15, 0.15))
	_m_badge.set_shader_parameter("cell", CELL_MING)
	_m_badge.set_shader_parameter("base_col", Color(0.66, 0.16, 0.1))
	_n_badge = _layer(_m_badge, Vector2(0.385, -0.635), Vector2(0.15, 0.15), Y_BADGE, 0.007)
	_m_cnt = _mat(SH_PART, 6)
	_m_cnt.set_shader_parameter("kind", 4)
	_m_cnt.set_shader_parameter("size", Vector2(0.2, 0.1))
	_m_cnt.set_shader_parameter("cell", CELL_CNT)
	_n_cnt = _layer(_m_cnt, Vector2(0.285, 0.345), Vector2(0.2, 0.1), Y_BADGE, 0.007)
	for m: ShaderMaterial in [_m_gem, _m_plate, _m_badge, _m_cnt]:
		m.set_shader_parameter("ink_tex", _ink_vp.get_texture())
	_push_look()


func _mat(path: String, prio: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path) as Shader
	m.render_priority = prio
	_mats.append(m)
	return m


## 一层面片：at / sz = 在卡面上的位置和大小，y = 全立体时离卡面多高，y0 = 压平时也至少这么高（免得和卡身抢深度）
func _layer(m: ShaderMaterial, at: Vector2, sz: Vector2, y: float, y0: float, mesh: Mesh = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh if mesh != null else _quad
	n.material_override = m
	m.set_shader_parameter("at", at)          # 流光用（各层在同一套卡面坐标里，一道光连着扫过去）
	m.set_shader_parameter("sub_s", sz.x)
	n.scale = Vector3(sz.x, sz.x if mesh != null else 1.0, sz.y)
	n.position = Vector3(at.x, y0, at.y)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_lift.append([n, y, y0])
	return n


static func _meshes() -> void:
	if _quad != null:
		return
	_quad = PlaneMesh.new()
	_quad.size = Vector2(1.0, 1.0)
	_grid = PlaneMesh.new()
	_grid.size = Vector2(1.0, 1.0)
	_grid.subdivide_width = 72
	_grid.subdivide_depth = 72
	_grid_lite = PlaneMesh.new()
	_grid_lite.size = Vector2(1.0, 1.0)
	_grid_lite.subdivide_width = 36
	_grid_lite.subdivide_depth = 36
	# 侧边：沿圆角矩形的轮廓走一圈，往背面拉出 THICK
	var pts := PackedVector2Array()
	var hw := 0.5
	var hh := 0.75
	var r := 0.06
	var corners := [Vector2(hw - r, -hh + r), Vector2(hw - r, hh - r), Vector2(-hw + r, hh - r), Vector2(-hw + r, -hh + r)]
	for ci in 4:
		for s in 9:
			var a := -PI * 0.5 + PI * 0.5 * float(ci) + PI * 0.5 * float(s) / 8.0
			pts.append((corners[ci] as Vector2) + Vector2(cos(a), sin(a)) * r)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var us := PackedVector2Array()
	var idx := PackedInt32Array()
	var n := pts.size()
	for i in n + 1:
		var p := pts[i % n]
		var pa := pts[(i + n - 1) % n]
		var pb := pts[(i + 1) % n]
		var tg := (pb - pa).normalized()
		var nr := Vector3(tg.y, 0.0, -tg.x)
		vs.append(Vector3(p.x, 0.0, p.y))
		vs.append(Vector3(p.x, -THICK, p.y))
		ns.append(nr)
		ns.append(nr)
		us.append(Vector2(float(i) / float(n), 0.0))
		us.append(Vector2(float(i) / float(n), 1.0))
	for i in n:
		var a0 := i * 2
		idx.append_array([a0, a0 + 2, a0 + 1, a0 + 1, a0 + 2, a0 + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = us
	arr[Mesh.ARRAY_INDEX] = idx
	_edge = ArrayMesh.new()
	_edge.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## 关掉传承页时调：静态拿着的网格放掉
static func release_statics() -> void:
	_quad = null
	_grid = null
	_grid_lite = null
	_edge = null


# ====================================================================
# 设置
# ====================================================================

## 换成某一枚。sync = 按存档读 拥有 / 觉醒 / 本命 / 份数
func set_card(nid: String, sync := true) -> void:
	id = nid
	var e: Dictionary = Defs.entry(nid)
	tier = clampi(int(e.get("tier", 0)), 0, LOOK.size() - 1)
	if sync and nid != "":
		owned = Store.is_owned(nid)
		aw = Store.aw(nid)
		bound = Store.is_bound(nid)
		perm = Store.perm(nid)
		cnt = Store.cnt(nid) if owned else -1
	_ink.name_s = str(e.get("name", ""))
	_ink.tier_s = str(Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]["short"])
	_push_look()


## 不按存档、直接指定
func set_state(p_owned: bool, p_aw := 0, p_bound := false, p_cnt := -1, p_perm := false) -> void:
	owned = p_owned
	aw = p_aw
	bound = p_bound
	cnt = p_cnt
	perm = p_perm
	_push_look()


func _push_look() -> void:
	if not _built:
		return
	var lk: Dictionary = LOOK[tier]
	var tt: Dictionary = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("tier_a", _v3(tt["col"]))
		m.set_shader_parameter("tier_b", _v3(tt["col2"]))
		m.set_shader_parameter("metal_col", _v3(lk["metal"]))
		m.set_shader_parameter("locked", 0.0 if owned else 1.0)
		m.set_shader_parameter("flow", float(lk["flow"]) if owned else 0.0)
		m.set_shader_parameter("flow_tier", float(tier))
	_m_body.set_shader_parameter("enamel_col", _v3(lk["enamel"]))
	_m_body.set_shader_parameter("sky_top", _v3(lk["sky_top"]))
	_m_body.set_shader_parameter("sky_hor", _v3(lk["sky_hor"]))
	_m_body.set_shader_parameter("sun_col", _v3(lk["sun"]))
	_m_body.set_shader_parameter("mist_col", _v3(lk["mist"]))
	_m_body.set_shader_parameter("peak_col", _v3(lk["peak"]))
	var has := 1.0 if owned else 0.0
	_m_body.set_shader_parameter("rays", float(lk["rays"]) * has)
	_m_aura.set_shader_parameter("col", _v3(lk["sun"]))
	_m_aura.set_shader_parameter("k", float(lk["aura"]))
	_m_halo.set_shader_parameter("halo", float(lk["halo"]) * has)
	_m_halo.set_shader_parameter("burn", float(lk["burn"]) * has)
	_m_halo.set_shader_parameter("prism_k", float(lk.get("prism", 0.0)) * has)      # 只有帝阶那一套带这个键
	_m_plate.set_shader_parameter("base_col", _v3(lk["enamel"]) * 0.35)
	_m_cnt.set_shader_parameter("base_col", _v3(lk["enamel"]) * 0.35)
	var icon: Texture2D = Defs.tex_hd(id) if id != "" else null
	var rp := RELIEF_DIR + id + ".png"
	var relief: Texture2D = load(rp) as Texture2D if id != "" and ResourceLoader.exists(rp) else null
	for m: ShaderMaterial in [_m_sub, _m_soft]:
		m.set_shader_parameter("icon_tex", icon)
		m.set_shader_parameter("relief_tex", relief)
		m.set_shader_parameter("has_relief", 1.0 if relief != null else 0.0)
		m.set_shader_parameter("sun_col", _v3(lk["sun"]))
	_m_shadow.set_shader_parameter("relief_tex", relief)
	_m_shadow.set_shader_parameter("k", 0.55 if relief != null else 0.0)
	for i in _m_pips.size():
		(_m_pips[i] as ShaderMaterial).set_shader_parameter("on", 1.0 if i < aw and owned else 0.0)
	_n_badge.visible = bound and owned
	var show_cnt := owned and (cnt >= 0 or perm)
	_n_cnt.visible = show_cnt
	_ink.cnt_s = ("永" if perm else str(cnt)) if show_cnt else ""
	_ink.queue_redraw()
	_ink_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


static func _v3(c: Variant) -> Vector3:
	var col: Color = c
	return Vector3(col.r, col.g, col.b)


## 亮相：从一张平卡弹成立体（带一点过冲）
func pop_in(from := 0.0) -> void:
	_pop = from
	_pop_v = 0.0
	pop = 1.0


# ====================================================================
# 每帧
# ====================================================================

## cam_pos = 镜头的世界坐标（算「正面朝着镜头多少」：侧过去就把各层收回卡面）
func tick(dt: float, cam_pos: Vector3) -> void:
	if not _built:
		return
	dt = minf(dt, 0.05)
	_t += dt
	_pop_v += ((pop - _pop) * 130.0 - _pop_v * 11.0) * dt
	_pop += _pop_v * dt
	var gt := global_transform
	var facing := gt.basis.y.normalized().dot((cam_pos - gt.origin).normalized())
	depth_now = clampf(_pop, 0.0, 1.35) * smoothstep(0.05, 0.42, facing)
	for l: Array in _lift:
		var n: MeshInstance3D = l[0]
		n.position.y = maxf(float(l[1]) * depth_now, float(l[2]))
	var breathe := sin(_t * 1.1) * 0.025
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("depth_k", depth_now)
		m.set_shader_parameter("light_xy", light)
		m.set_shader_parameter("dim", dim)
		m.set_shader_parameter("alpha", alpha)
		m.set_shader_parameter("hot", hot)
	_m_halo.set_shader_parameter("kick", hot * 0.5)
	_m_sub.set_shader_parameter("breathe", breathe)
	_m_soft.set_shader_parameter("breathe", breathe)
	# 整张卡半透明的时候（淡入淡出）不透明那一遍会露馅：只留半透明那一遍
	_n_sub.visible = alpha > 0.985
