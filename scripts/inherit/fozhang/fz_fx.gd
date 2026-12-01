extends RefCounted
## 金刚佛掌第二版（2026-11-30 晚，用户打回第一版后重做）的公共画面：配色、方块件的网格 / 材质、空气墙、破空、地面印、坑。
## 本机（kit_fozhang.gd）和联机（remote_fx / fozhang_look.gd）共用，全是静态函数。做法照 _tasks/vfx/传承特效手册.md：
##   · 方块件（臂铠 / 念珠 / 巨掌 / 金刚臂）= dragon_body.gd 的 _prism 拼的锥台 + dragon_half.gdshader（UV.x 明暗、UV.y 发光、UV2.x 金饰）+ dragon_half_outline 墨线，
##     只换配色（不新写着色器：化龙的预热里已经编过）。深青铜本体 + 发光的金箍 / 指节 + 墨线，白地 / 沙地都读得出。
##   · 贴花 / 光片 = fozhang_fx.gdshader（莲花 / 曼荼罗 / 火光 / 压暗 / 裂口，按 mode）；掌印 = fozhang_palm.gdshader（v1 的，遮罩 palm_mask.png）。
##   · 空间波动 / 破空照搬苍鸿血刃：CgFx.ring_warp（立着的波动片）+ air_tear 气浪弧（这里换成墨青铜 + 金）+ 针。
## 网格缓存挂在 Vfx.root 的 meta 上（不放 static var）。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const SH_FX := preload("res://shaders/fozhang_fx.gdshader")
const SH_PALM := preload("res://shaders/fozhang_palm.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const PALM_MASK := preload("res://assets/inherit/fozhang/palm_mask.png")

## 巨掌网格的尺寸（米，缩放 1 时）：和 rulai_palm.gd / make_palm_mask.py 同一组掌形（掌心朝 -Y、指尖 +Z、拇指在 -X）
const PALM := [0.0, -3.0, 8.0, 6.6]
const FINGERS := [[-2.95, 5.4, 1.66], [-0.98, 6.2, 1.76], [0.98, 5.7, 1.72], [2.9, 4.5, 1.56]]
const F0 := 0.4
const THUMB := [-3.6, -3.4, -0.62, 0.78, 5.2, 2.1]
const PALM_LEN := 14.7          # 腕底到中指尖
const PALM_WID := 10.5          # 拇指尖到小指外沿
const MASK_EXT := 9.6           # 掌印遮罩覆盖 [-EXT, EXT]

## 配色：方块件四色（dragon_half 的 hi / lo / glow / accent + 墨线）+ 光效（fx 本色 / hot 亮芯 / ink 墨 / deep 暗赤）
## 平时 = 深青铜 + 暖金（避开镇岳的亮金：本体是压深的铜色，只有箍 / 指节 / 刃口发金光）；觉醒 = 赤金（深赤本体 + 橙红光）
const PAL := {"hi": Color(0.82, 0.55, 0.27), "lo": Color(0.2, 0.1, 0.04), "glow": Color(1.0, 0.62, 0.2), "accent": Color(1.0, 0.78, 0.36),
	"line": Color(0.06, 0.025, 0.008), "fx": Color(1.0, 0.7, 0.28), "hot": Color(1.0, 0.95, 0.76), "ink": Color(0.1, 0.045, 0.015),
	"deep": Color(0.5, 0.18, 0.05), "dust": Color(0.6, 0.52, 0.42)}
const PAL_AW := {"hi": Color(1.0, 0.62, 0.24), "lo": Color(0.34, 0.035, 0.015), "glow": Color(1.0, 0.4, 0.08), "accent": Color(1.0, 0.9, 0.6),
	"line": Color(0.15, 0.015, 0.0), "fx": Color(1.0, 0.48, 0.14), "hot": Color(1.0, 0.92, 0.68), "ink": Color(0.17, 0.02, 0.008),
	"deep": Color(0.72, 0.08, 0.02), "dust": Color(0.62, 0.45, 0.36)}
## 念珠觉醒变火色；额间朱砂
const BEAD_AW := {"hi": Color(1.0, 0.55, 0.14), "lo": Color(0.45, 0.05, 0.015), "glow": Color(1.0, 0.36, 0.05), "accent": Color(1.0, 0.86, 0.5), "line": Color(0.16, 0.01, 0.0)}
const ZHUSHA := {"hi": Color(1.0, 0.22, 0.1), "lo": Color(0.42, 0.02, 0.02), "glow": Color(1.0, 0.28, 0.1), "accent": Color(1.0, 0.35, 0.15), "line": Color(0.12, 0.0, 0.0)}
const ROCK: Array = [Color(0.5, 0.47, 0.42), Color(0.38, 0.36, 0.34), Color(0.62, 0.58, 0.5), Color(0.3, 0.29, 0.3)]


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


# ---------- 方块件的材质（dragon_half + 墨线）----------

## kind："armor" 青铜件 · "bead" 念珠（觉醒变火色）· "mark" 朱砂。line_w = 墨线粗细（米；远了着色器自己按距离放宽）
static func half_mat(aw: bool, kind := "armor", line_w := 0.014) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_LINE
	line.set_shader_parameter("width", line_w)
	line.set_shader_parameter("fade", 1.0)
	m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, kind)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "armor") -> void:
	if m == null:
		return
	var p: Dictionary = pal(aw)
	if kind == "mark":
		p = ZHUSHA
	elif kind == "bead" and aw:
		p = BEAD_AW
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 4.0 if aw else 3.0)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("line_color", p["line"])


## 渐隐（抖动丢像素，不进透明队列）：fade 1 实 … 0 没了
static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("fade", v)


# ---------- 贴花 / 光片材质（fozhang_fx.gdshader）----------

## mode：0 莲花 · 1 曼荼罗 · 2 火光 · 3 压暗 · 4 裂口
static func fx_mat(mode: int, aw: bool, a := 1.0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_FX
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("col", p["fx"])
	m.set_shader_parameter("hot", p["hot"])
	m.set_shader_parameter("ink", p["ink"])
	m.set_shader_parameter("deep", p["deep"])
	m.set_shader_parameter("noise", NOISE)
	m.set_shader_parameter("alpha", a)
	m.set_shader_parameter("reveal", 1.0)
	m.set_shader_parameter("spin", 0.0)
	m.set_shader_parameter("aspect", 1.0)
	m.set_shader_parameter("ring_r", 0.62)
	m.set_shader_parameter("flare", 0.0)
	m.set_shader_parameter("fill", 0.12)
	m.set_shader_parameter("billboard", false)
	m.set_shader_parameter("inst", false)
	return m


static func quad() -> QuadMesh:
	if Vfx.root.has_meta("fz2_quad"):
		return Vfx.root.get_meta("fz2_quad")
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("fz2_quad", q)
	return q


## 平躺的 1 米见方（法线朝上）：地面贴花
static func plane() -> PlaneMesh:
	if Vfx.root.has_meta("fz2_plane"):
		return Vfx.root.get_meta("fz2_plane")
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("fz2_plane", q)
	return q


## 一张贴地的光片（莲花 / 曼荼罗 / 火环）：挂 Vfx.root，半径 r 米，离地 lift
static func ground_decal(g: Vector3, r: float, mat: ShaderMaterial, lift := 0.06) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = plane()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * 2.0, 1.0, r * 2.0)), g + Vector3.UP * lift)
	return mi


# ---------- 网格 ----------

static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _box(st: SurfaceTool, a: Vector3, b: Vector3, w: float, h: float, hint: Vector3, shade: Vector2, glow: Vector2, acc: float, taper := 1.0) -> void:
	DragonBody._prism(st, a, b, w, w * taper, h, h * taper, hint, shade, glow, acc)


## 念珠：两个错开 45 度的双锥（八个面的珠子），腰上一圈亮；单位大小（直径 1）
static func bead_mesh() -> ArrayMesh:
	var key := "fz2_bead"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	for k in 2:
		var hint := Vector3(0, 0, 1) if k == 0 else Vector3(0.7071, 0, 0.7071)
		DragonBody._prism(st, Vector3(0, -0.5, 0), Vector3(0, 0, 0), 0.42, 0.95, 0.42, 0.95, hint, Vector2(0.15, 0.6), Vector2(0.0, 0.75), 0.0)
		DragonBody._prism(st, Vector3(0, 0, 0), Vector3(0, 0.5, 0), 0.95, 0.42, 0.95, 0.42, hint, Vector2(0.6, 0.95), Vector2(0.75, 0.05), 0.0)
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 金刚巨掌（张开，掌心朝 -Y、指尖 +Z、拇指 -X，缩放 1 时长 14.7 米）：掌板 + 腕甲 + 发光的经文腕箍 + 三节手指（节间金箍发光）+ 拇指 + 手背金甲
static func palm_mesh() -> ArrayMesh:
	var key := "fz2_palm"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	var th := 1.3
	var y := th * 0.5
	var pz0: float = float(PALM[1]) - float(PALM[3]) * 0.5
	var pz1: float = float(PALM[1]) + float(PALM[3]) * 0.5
	# 掌板（掌缘略亮）
	_box(st, Vector3(0, y, pz0), Vector3(0, y, pz1 + 0.1), float(PALM[2]), th, Vector3.UP, Vector2(0.38, 0.62), Vector2(0.0, 0.1), 0.0)
	# 手背金甲（往上凸一块）
	_box(st, Vector3(0, th + 0.12, pz0 + 0.6), Vector3(0, th + 0.12, pz1 - 0.6), float(PALM[2]) * 0.62, 0.34, Vector3.UP, Vector2(0.7, 0.85), Vector2(0.15, 0.3), 1.0)
	# 腕甲 + 经文腕箍
	_box(st, Vector3(0, y, pz0 - 2.0), Vector3(0, y, pz0), float(PALM[2]) * 0.74, th * 1.15, Vector3.UP, Vector2(0.25, 0.4), Vector2(0.0, 0.0), 0.0)
	_box(st, Vector3(0, y, pz0 - 0.55), Vector3(0, y, pz0 - 0.05), float(PALM[2]) * 0.8, th * 1.32, Vector3.UP, Vector2(0.8, 0.8), Vector2(1.0, 1.0), 1.0)
	_box(st, Vector3(0, y, pz0 - 1.95), Vector3(0, y, pz0 - 1.55), float(PALM[2]) * 0.8, th * 1.32, Vector3.UP, Vector2(0.8, 0.8), Vector2(1.0, 1.0), 1.0)
	# 四指：三节，节间一道发光的金箍；指尖亮
	for f: Array in FINGERS:
		var fx: float = f[0]
		var fl: float = f[1]
		var fw: float = f[2]
		var seg := [0.42, 0.33, 0.25]
		var z := F0
		for k in 3:
			var l: float = fl * float(seg[k]) - 0.14
			var t := 0.95 - 0.1 * float(k)
			_box(st, Vector3(fx, y, z), Vector3(fx, y, z + l), fw * (1.0 - 0.06 * float(k)), th * t, Vector3.UP,
					Vector2(0.4 + 0.1 * float(k), 0.5 + 0.15 * float(k)), Vector2(0.0, 0.35 if k == 2 else 0.05), 0.0)
			if k < 2:
				_box(st, Vector3(fx, y, z + l - 0.02), Vector3(fx, y, z + l + 0.16), fw * 1.08, th * t * 1.08, Vector3.UP, Vector2(0.85, 0.85), Vector2(1.0, 1.0), 1.0)
			z += l + 0.14
	# 拇指：两节 + 一道金箍
	var td := Vector3(float(THUMB[2]), 0.0, float(THUMB[3])).normalized()
	var tb := Vector3(float(THUMB[0]), y, float(THUMB[1]))
	var tl: float = THUMB[4]
	var tw: float = THUMB[5]
	_box(st, tb, tb + td * tl * 0.55, tw, th * 0.9, Vector3.UP, Vector2(0.38, 0.5), Vector2(0.0, 0.05), 0.0)
	_box(st, tb + td * (tl * 0.55 - 0.05), tb + td * (tl * 0.55 + 0.15), tw * 1.08, th * 0.98, Vector3.UP, Vector2(0.85, 0.85), Vector2(1.0, 1.0), 1.0)
	_box(st, tb + td * (tl * 0.55 + 0.15), tb + td * tl, tw * 0.92, th * 0.8, Vector3.UP, Vector2(0.5, 0.65), Vector2(0.05, 0.35), 0.0)
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 握紧的金刚拳（同一套坐标：拳面朝 +Z、拳背朝 +Y，大小约和张开的掌板一样宽）
static func fist_mesh() -> ArrayMesh:
	var key := "fz2_fist"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	var w: float = float(PALM[2])
	_box(st, Vector3(0, 1.6, -6.0), Vector3(0, 1.6, 0.4), w, 3.2, Vector3.UP, Vector2(0.35, 0.55), Vector2(0.0, 0.05), 0.0)
	_box(st, Vector3(0, 1.6, -8.0), Vector3(0, 1.6, -6.0), w * 0.74, 3.0, Vector3.UP, Vector2(0.25, 0.4), Vector2(0.0, 0.0), 0.0)
	_box(st, Vector3(0, 1.6, -6.6), Vector3(0, 1.6, -6.0), w * 0.8, 3.4, Vector3.UP, Vector2(0.8, 0.8), Vector2(1.0, 1.0), 1.0)
	# 四根指头卷起来：拳面一排方块 + 指根一排发光的指节
	for i in 4:
		var fx := -2.9 + 1.95 * float(i)
		_box(st, Vector3(fx, 1.4, 0.4), Vector3(fx, 1.4, 2.0), 1.75, 2.6, Vector3.UP, Vector2(0.5, 0.65), Vector2(0.05, 0.2), 0.0)
		_box(st, Vector3(fx, 3.0, -0.6), Vector3(fx, 3.0, 0.9), 1.6, 0.7, Vector3.UP, Vector2(0.85, 0.9), Vector2(1.0, 1.0), 1.0)
	# 拇指横压在拳面下半
	_box(st, Vector3(-4.6, 0.6, -1.5), Vector3(-0.6, 0.6, 1.8), 1.9, 1.5, Vector3.UP, Vector2(0.45, 0.6), Vector2(0.0, 0.2), 0.0)
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 金刚臂的一节臂铠（沿 +Z 长 1、粗 1，两头一道发光的金箍）
static func arm_seg_mesh() -> ArrayMesh:
	var key := "fz2_armseg"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	# 一节只在靠手那头一道金箍（两头都亮的时候一整条胳膊像一串金条）
	_box(st, Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), 0.86, 0.86, Vector3.UP, Vector2(0.22, 0.48), Vector2(0.0, 0.02), 0.0, 1.0)
	_box(st, Vector3(0, 0, 0.3), Vector3(0, 0, 0.42), 1.0, 1.0, Vector3.UP, Vector2(0.85, 0.85), Vector2(0.8, 0.8), 1.0)
	# 2026-11-30 复审：原来每节外侧一道往后翘的护鳍 —— 一整条排下来就是蜈蚣腿 / 钻头的齿，去掉；臂铠的「铠」靠粗细和金箍读
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


# ---------- 巨掌节点 ----------

## 一只金刚巨掌（height = 腕底到指尖多长，米）：方块件 + 掌心一枚掌印（卍 / 经文 / 亮掌缘 + 外圈暗晕）。
## 节点本地系就是网格的系（掌心 -Y、指尖 +Z）；调用方摆 basis（push_basis / down_basis）× 缩放。meta：mat / print
## 2026-12-01 第三版复审（用户：「都改成幽灵佛掌」「实体模型都太丑了」）：不再画方块掌 / 拳，只剩那枚发光的掌印方片（同 E 掌影、slam_palm 一套）——
## E 推出去的掌、觉醒 Z 的金刚手、Q 反震那一掌、法相的掌都走这里，一处改全变。拳（fist）也画成掌印。"mat" 还留一份不挂网格的材质（老调用方 set_fade / pulse 不报错）
static func palm_node(height: float, aw: bool, fist := false) -> Node3D:
	var root := Node3D.new()
	Vfx.root.add_child(root)
	var m := half_mat(aw, "armor", 0.03)
	root.set_meta("mat", m)
	if true:
		var pr := MeshInstance3D.new()
		pr.mesh = quad()
		var pm := print_mat(aw, 1.0)
		pm.set_shader_parameter("glow", 0.5)
		pm.set_shader_parameter("fill", 0.88 if not fist else 0.95)
		pm.set_shader_parameter("halo", 0.65)
		pr.material_override = pm
		pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pr)
		# 掌印方片：本地 X = 掌的 X、方片的上 = 指尖（+Z）、贴在掌心那一面外面一点
		pr.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)).scaled(Vector3.ONE * MASK_EXT * 2.0), Vector3(0, -0.06, 0))
		root.set_meta("print", pm)
	root.set_meta("k", height / PALM_LEN)
	return root


static func palm_scale(n: Node3D) -> float:
	return float(n.get_meta("k")) if n != null and n.has_meta("k") else 1.0


## 巨掌的透明 / 发光：v 1 实 … 0 没了；glow = 掌印亮一下
static func palm_fade(n: Node3D, v: float, glow := -1.0) -> void:
	if n == null or not is_instance_valid(n):
		return
	set_fade(n.get_meta("mat") as ShaderMaterial, v)
	if n.has_meta("print"):
		var pm := n.get_meta("print") as ShaderMaterial
		pm.set_shader_parameter("alpha", v)
		if glow >= 0.0:
			pm.set_shader_parameter("glow", glow)


## 巨掌鼓亮一下（dur 秒里退回 0；dur <= 0 = 就停在 v）
static func palm_pulse(n: Node3D, v: float, dur := 0.25) -> void:
	if n == null or not is_instance_valid(n) or not n.has_meta("mat"):
		return
	var m := n.get_meta("mat") as ShaderMaterial
	m.set_shader_parameter("pulse", v)
	var pm: ShaderMaterial = n.get_meta("print") if n.has_meta("print") else null      # 幽灵佛掌：鼓亮的是掌印
	var g0 := 0.5
	if pm != null:
		pm.set_shader_parameter("glow", g0 + v * 0.9)
	if dur > 0.0:
		var tw := n.create_tween()
		tw.tween_method(func(x: float) -> void:
			m.set_shader_parameter("pulse", x)
			if pm != null:
				pm.set_shader_parameter("glow", g0 + x * 0.9), v, 0.0, dur)


## 一个人朝哪（水平）：往上找带 visual 的那一层（本机 Player / 联机 remote_player 的 visual 只管偏航），没有就用自己的 -Z
static func facing_of(n: Node3D) -> Vector3:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	if n == null or not is_instance_valid(n):
		return Vector3.FORWARD
	var g := -n.global_basis.z
	g.y = 0.0
	return g.normalized() if g.length_squared() > 1e-5 else Vector3.FORWARD


## 掌印材质（v1 的 fozhang_palm.gdshader）按第二版的配色
static func print_mat(aw: bool, a := 1.0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_PALM
	m.set_shader_parameter("mask", PALM_MASK)
	m.set_shader_parameter("col", (p["hi"] as Color).lerp(p["fx"], 0.4))
	m.set_shader_parameter("hi", p["hot"])
	m.set_shader_parameter("dark", p["ink"])
	m.set_shader_parameter("alpha", a)
	m.set_shader_parameter("glow", 0.0)
	m.set_shader_parameter("fill", 0.5)
	m.set_shader_parameter("halo", 0.6)
	m.set_shader_parameter("wan", 1.0)
	m.render_priority = 3
	return m


## 掌心朝 d 往前推、指尖朝上（本地 -Y → d、+Z → 上）
static func push_basis(d: Vector3) -> Basis:
	var dd := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP
	if absf(dd.dot(up)) > 0.95:
		up = Vector3.BACK
	up = (up - dd * up.dot(dd)).normalized()
	var y := -dd
	var x := y.cross(up).normalized()
	return Basis(x, y, up)


## 掌心朝下拍、指尖朝 f
static func down_basis(f: Vector3) -> Basis:
	var ff := Vector3(f.x, 0.0, f.z)
	ff = ff.normalized() if ff.length_squared() > 1e-5 else Vector3.FORWARD
	return Basis(Vector3.UP.cross(ff).normalized(), Vector3.UP, ff)


## 巨掌的腕底 → 掌心中心：缩放 1 时掌心中心在本地 (0, 0.65, -1)（掌板 + 手指的中段）
const PALM_MID := Vector3(-0.6, 0.65, -0.4)


## 把巨掌摆到「掌心中心在 c」（basis 是 push_basis / down_basis 这种不带缩放的）
static func palm_place(n: Node3D, c: Vector3, bs: Basis, height: float) -> void:
	var k := height / PALM_LEN
	n.global_transform = Transform3D(bs.scaled(Vector3.ONE * k), c - bs * (PALM_MID * k))
	n.set_meta("k", k)


# ---------- 破空 / 空气墙 ----------

## 一片气浪弧（air_tear.gdshader，墨青铜夹金）：垂直于 dir，r0 → r1 甩开
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool, gold := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.92)
	m.set_shader_parameter("col_a", p["hot"] if gold else p["ink"])
	m.set_shader_parameter("col_b", p["fx"] if gold else (p["deep"] as Color).lerp(p["fx"], 0.45))
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx._fx_quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var z := (dir.normalized() + Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), randf_range(-0.1, 0.1))).normalized()
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	var b := Basis(x, z.cross(x), z).rotated(z, randf() * TAU)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r0 * 2.0), pos)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(z, randf_range(-0.5, 0.5)).scaled(Vector3.ONE * r1 * 2.0), pos), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


## 巨掌前锋的空气墙：一圈立着的空间波动（法线 = 去向）+ 一两片墨青铜气浪弧 + 往两侧迸的风压针。rich = 蓄满 / 觉醒
static func air_wall(pos: Vector3, dir: Vector3, r: float, aw: bool, rich: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.ring_warp(pos, dir, r * 1.15, p["fx"], 0.42, 0.085 if rich else 0.065)
	tear(pos, dir, r * 0.7, r * 1.6, 0.45, aw)
	if rich and not Vfx.lite:
		tear(pos - dir * 0.6, dir, r * 0.55, r * 1.25, 0.36, aw, true)
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	CgFx.needles(pos + side * r * 0.6, (side - dir * 0.5).normalized(), 3, p["fx"], aw, r * 0.7, 0.32, 0.09, 10)
	CgFx.needles(pos - side * r * 0.6, (-side - dir * 0.5).normalized(), 3, p["fx"], aw, r * 0.7, 0.32, 0.09, 10)


## 贴地往两侧掀起的尘浪（巨掌推过去 / 法相落地）：落在 g.y 的地面上
static func dust_wave(g: Vector3, dir: Vector3, n: int, speed: float, size: float) -> void:
	if Vfx.mute >= 2 or not ok():
		return
	var d: Node = Vfx.DEBRIS.new()
	d.set("floor_y", g.y)
	Vfx.root.add_child(d)
	if Vfx.lite:
		n = maxi(n / 2, 3)
	d.call("dust", g + Vector3.UP * 0.2, n, speed, size)
	var r: Node = Vfx.DEBRIS.new()
	r.set("floor_y", g.y)
	Vfx.root.add_child(r)
	r.call("burst", g + Vector3.UP * 0.3, (dir + Vector3.UP * 0.9).normalized(), ROCK, maxi(n / 2, 2), speed * 0.9, size * 0.7)


## 地上留一枚掌印（hold 秒后淡掉）：指尖朝 f，掌宽 width
static func ground_print(g: Vector3, f: Vector3, width: float, aw: bool, hold := 0.9) -> void:
	if not ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = quad()
	var m := print_mat(aw, 1.0)
	m.set_shader_parameter("glow", 0.9)
	m.set_shader_parameter("halo", 0.8)
	m.set_shader_parameter("fill", 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var ff := Vector3(f.x, 0.0, f.z)
	ff = ff.normalized() if ff.length_squared() > 1e-5 else Vector3.FORWARD
	var right := ff.cross(Vector3.UP).normalized()
	var k := width / PALM_WID * MASK_EXT * 2.0
	mi.global_transform = Transform3D(Basis(-right, ff, Vector3.UP).scaled(Vector3.ONE * k), g + Vector3.UP * 0.08)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("glow", v), 0.9, 0.0, 0.45)
	tw.tween_interval(maxf(hold - 0.45, 0.05))
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("alpha", v), 1.0, 0.0, 0.6)
	tw.tween_callback(mi.queue_free)


## 砸地成坑的画面（坑本身由本机的 kit.blast 挖、联机 destruct 同步）：平躺的波动 + 一圈拱起的石块 + 碎石 + 尘 + 放射裂纹（只叠表现的图）
static func crater_fx(g: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(g + Vector3.UP * 0.2, r * 2.2, p["fx"], 0.55, false, 0.07 if big else 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, r * 1.4, p["fx"], 0.45, 0.06 if big else 0.045)
	var ring := Vfx._sprite(g + Vector3.UP * 0.08, p["hot"], 1, r * 0.5, false)
	ring.rotation.x = -PI * 0.5
	Vfx._fade(ring, Vector3.ONE * r * 3.2, 0.42)
	HeroFx.block_ring(g, r * 0.9, ROCK, 10 if big else 7, 0.55 + r * 0.06, 0.9 + r * 0.15, 0.4)
	dust_wave(g, Vector3.UP, 12 if big else 8, 5.0 + r, 1.2 + r * 0.12)
	if big and not Vfx.quake(g, r):
		Vfx.ground_break(g, clampf(r / 3.2, 0.5, 1.6), 1.2)


static func floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return p.y
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			var y := float((f as Callable).call(p.x, p.z))
			if is_finite(y):
				return y
	return 0.0


static func later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	if sec <= 0.0:
		fn.call()
		return
	var tw := Vfx.root.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(fn)


static func warp(pos: Vector3, k: float) -> void:
	if Vfx.warp_k < k:
		Vfx.warp_pos = pos
		Vfx.warp_k = k


static func cam_d(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return 1e9
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 1e9


# ---------- 预热 ----------

## 新的东西各摆一个：方块件三种（实例化 / 普通）、贴花五种 mode（普通 + MultiMesh 实例色 + 公告板）、掌印、气浪弧
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	# 12-01：手上的光环 / 威压场边界 / 幽灵金钟的环 —— 加色、不剔背面的无光照材质 + 圆环网格
	var ringm := StandardMaterial3D.new()
	ringm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ringm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ringm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ringm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ringm.disable_fog = true
	ringm.albedo_color = Color(1.0, 0.7, 0.3, 0.5)
	var rt := MeshInstance3D.new()
	rt.mesh = TorusMesh.new()
	rt.material_override = ringm
	out.append(rt)
	var pm := MeshInstance3D.new()
	pm.mesh = palm_mesh()
	pm.material_override = half_mat(false, "armor", 0.03)
	out.append(pm)
	var bm := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bead_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	bm.multimesh = mm
	bm.material_override = half_mat(true, "bead")
	out.append(bm)
	for mode in 5:
		var q := MeshInstance3D.new()
		q.mesh = quad()
		var fm := fx_mat(mode, mode == 2, 0.3)
		if mode == 2:
			fm.set_shader_parameter("billboard", true)
		q.material_override = fm
		out.append(q)
	var lm := MultiMeshInstance3D.new()
	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	lmm.use_colors = true
	lmm.mesh = plane()
	lmm.instance_count = 1
	lmm.set_instance_transform(0, Transform3D.IDENTITY)
	lmm.set_instance_color(0, Color(1, 1, 1, 0.3))
	lm.multimesh = lmm
	var lmat := fx_mat(0, false, 1.0)
	lmat.set_shader_parameter("inst", true)
	lm.material_override = lmat
	out.append(lm)
	var pq := MeshInstance3D.new()
	pq.mesh = quad()
	pq.material_override = print_mat(false, 0.5)
	out.append(pq)
	var tq := MeshInstance3D.new()
	tq.mesh = CgFx._fx_quad()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tm.set_shader_parameter("col_a", PAL["ink"])
	tm.set_shader_parameter("col_b", PAL["fx"])
	tq.material_override = tm
	out.append(tq)
	# 大手印掌底犁地（fz_palm._scrape → ground_scar.gd）：碎石 MultiMesh（带实例色）+ 地裂的不受光半透材质
	var rm := MultiMeshInstance3D.new()
	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	rmm.use_colors = true
	rmm.mesh = preload("res://scripts/voxel_debris.gd").cube_mesh()
	rmm.instance_count = 1
	rmm.set_instance_transform(0, Transform3D.IDENTITY)
	rmm.set_instance_color(0, ROCK[0])
	rm.multimesh = rmm
	out.append(rm)
	var cq := MeshInstance3D.new()
	cq.mesh = quad()
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.albedo_color = Color(0.03, 0.03, 0.05, 0.9)
	cq.material_override = cmat
	out.append(cq)
	return out


# ---------- 第三版：虚化的巨掌（2026-12-01 用户：「这种虚化的手掌，不要实体建模，实体模型都太丑了……拍下去的一瞬间有空间波动」）----------

## 一张掌印方片（掌形遮罩 + 经文 + 卍，发光、半透）：本地 x = 掌宽方向、y = 指尖、z = 方片法线。width = 掌宽（米）。挂 Vfx.root，meta "mat"
static func ghost_palm(width: float, aw: bool, a := 0.95) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = quad()
	var m := print_mat(aw, a)
	m.set_shader_parameter("glow", 0.45)      # 白地上要读得出：亮度压一点、填色和墨边加重
	m.set_shader_parameter("fill", 0.88)
	m.set_shader_parameter("halo", 0.7)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("mat", m)
	mi.set_meta("k", width / PALM_WID * MASK_EXT * 2.0)
	Vfx.root.add_child(mi)
	return mi


## 方片的朝向：法线 n、指尖朝 f（f 会被压到垂直于 n）
static func ghost_basis(n: Vector3, f: Vector3) -> Basis:
	var z := n.normalized() if n.length_squared() > 1e-6 else Vector3.UP
	var y := f - z * f.dot(z)
	if y.length_squared() < 1e-5:
		y = Vector3.FORWARD - z * Vector3.FORWARD.dot(z)
		if y.length_squared() < 1e-5:
			y = Vector3.RIGHT
	y = y.normalized()
	return Basis(z.cross(y).normalized(), y, z)


static func _ghost_set(g: MeshInstance3D, bs: Basis, pos: Vector3, s := 1.0) -> void:
	g.global_transform = Transform3D(bs.scaled(Vector3.ONE * float(g.get_meta("k")) * s), pos)


## 虚化巨掌拍下：一枚发光的掌印从 from 加速砸到 at（fall 秒，越落越快），一路留残影；落地那一下：
## 掌印往外一摊（不回弹）、立着 + 平躺两圈空间波动、屏幕空间扭曲一下、冲击环、地上留一枚发光掌印；big = 再加坑 / 石环 / 空间裂纹。
## f = 指尖朝向（水平）。只画，不判伤害
static func slam_palm(at: Vector3, from: Vector3, width: float, aw: bool, fall: float, big := false, f := Vector3.ZERO) -> void:
	if not ok():
		return
	var p := pal(aw)
	var travel := at - from
	var td := travel.normalized() if travel.length_squared() > 0.01 else Vector3.DOWN
	var ff := f if f.length_squared() > 1e-4 else Vector3(td.x, 0.0, td.z)
	if ff.length_squared() < 1e-4:
		ff = Vector3.FORWARD
	ff = Vector3(ff.x, 0.0, ff.z).normalized()
	var land := at + Vector3.UP * 0.12
	var b1 := ghost_basis(Vector3.UP, ff)
	# 落的一路掌面斜着朝镜头（平躺着落下来，从人身后的低机位看只是一条线），砸到底那一下才拍平 = 「拍」的动作
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var to_cam := (cam.global_position - at) if cam != null else -ff
	to_cam.y = 0.0
	to_cam = to_cam.normalized() if to_cam.length_squared() > 1e-4 else -ff
	var n0 := (-td * 0.5 + Vector3.UP * 0.5 + to_cam * 1.1).normalized()
	var b0 := ghost_basis(n0, Vector3.UP if absf(n0.y) < 0.8 else ff)
	var q0 := b0.get_rotation_quaternion()
	var q1 := b1.get_rotation_quaternion()
	var g := ghost_palm(width, aw)
	var m := g.get_meta("mat") as ShaderMaterial
	_ghost_set(g, b0, from, 0.55)
	var state := {"last": from, "acc": 0.0}
	var gap := width * (0.55 if not Vfx.lite else 0.85)
	var tw := g.create_tween()
	tw.tween_method(func(v: float) -> void:
		if not is_instance_valid(g):
			return
		var u := v * v * v      # 越落越快：最后一截一下子砸下去
		var pos := from.lerp(land, u)
		var bs := Basis(q0.slerp(q1, clampf((v - 0.55) / 0.45, 0.0, 1.0)))      # 前半程立着朝镜头，后半程一下拍平
		_ghost_set(g, bs, pos, lerpf(0.55, 1.0, minf(v * 2.5, 1.0)))
		# 残影：每走 gap 米留一枚，0.14 秒淡掉
		var lp: Vector3 = state["last"]
		if pos.distance_to(lp) >= gap:
			state["last"] = pos
			var gh := ghost_palm(width, aw, 0.55)
			(gh.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow", 0.5)
			_ghost_set(gh, bs, lp.lerp(pos, 0.5), 1.0)
			var tg := gh.create_tween()
			tg.tween_method(func(a: float) -> void:
				if is_instance_valid(gh):
					(gh.get_meta("mat") as ShaderMaterial).set_shader_parameter("alpha", a)
					_ghost_set(gh, bs, gh.global_position, 1.0 + (0.55 - a) * 0.4), 0.55, 0.0, 0.14)
			tg.tween_callback(gh.queue_free), 0.0, 1.0, maxf(fall, 0.04))
	tw.tween_callback(func() -> void:
		if is_instance_valid(g):
			m.set_shader_parameter("glow", 1.6)
		slam_land(at, ff, width, aw, big))
	# 砸实了：往外一摊、亮一下、淡掉（不回弹）
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(g):
			_ghost_set(g, b1, land, 1.0 + 0.22 * v)
			m.set_shader_parameter("alpha", 0.95 * (1.0 - v))
			m.set_shader_parameter("glow", 1.6 * (1.0 - v)), 0.0, 1.0, 0.2).set_ease(Tween.EASE_OUT)
	tw.tween_callback(g.queue_free)
	if not Vfx.lite:
		later(0.0, CgFx.ring_warp.bind(from, td, width * 0.45, p["fx"], 0.25, 0.05))      # 出手那一下：掌离手处破空


## 落地（本机 / 联机共用）：空间波动（立着 + 平躺）+ 屏幕扭曲 + 冲击 + 地上掌印 + 针 + 灯；big 加坑 / 石环 / 空间裂纹
static func slam_land(at: Vector3, f: Vector3, width: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var gy := floor_at(at)
	var ground := at.y - gy < 3.0
	var g := Vector3(at.x, gy, at.z) if ground else at
	CgFx.ring_warp(g + Vector3.UP * 0.9, Vector3.UP, width * (1.1 if big else 0.8), p["fx"], 0.35, 0.1 if big else 0.07)
	Vfx.space_ring(g + Vector3.UP * 0.8, width * 0.7, p["fx"], 0.3, 0.06 if big else 0.045)
	Vfx.shockwave(g + Vector3.UP * 0.4, Vector3.UP, p["hot"], 1.4 + width * 0.18)
	CgFx.needles(g + Vector3.UP * 0.3, Vector3.UP, 0, p["fx"], aw, width * 0.7, 0.28, 0.08, 16 if big else 10)
	if Vfx.lights:
		Vfx.flash_light(g + Vector3.UP * 1.5, p["fx"], 2.2, width * 2.0, 0.2)
	# 屏幕扭曲一下（Vfx.warp_k 要每帧写：0.2 秒里从 0.07 退到 0）
	if Vfx.root != null and is_instance_valid(Vfx.root):
		var tw := Vfx.root.create_tween()
		tw.tween_method(func(v: float) -> void: warp(g + Vector3.UP * 0.8, v), 0.07 if big else 0.05, 0.0, 0.2)
	if ground:
		ground_print(g, f, width * 0.95, aw, 1.0 if big else 0.6)
		QiFx.wave(g + Vector3.UP * 0.25, width * (1.6 if big else 1.1), p["fx"], 0.4, false, 0.07 if big else 0.05)
		dust_wave(g, Vector3.UP, 10 if big else 6, 6.0 + width * 0.5, 1.0 + width * 0.1)
		if big:
			crater_fx(g, width * 0.42, aw, true)
	if big and not Vfx.lite:
		Vfx.space_crack(g + Vector3.UP * 1.2, p["fx"], width * 0.45, 4, 0.45, 0.3)
