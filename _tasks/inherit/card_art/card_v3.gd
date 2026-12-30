extends Node3D
## 学院立体卡 · 试验版（2026-12-23）。用户：「3D透视感不强，要做类似漫威snap，炉石传说那种卡片展示效果，做出令人惊叹的效果」。
## 和现在游戏里的 scripts/inherit/card3d.gd 同一套本地坐标（卡躺在 XZ 面、正面朝 +Y、卡顶 = −Z、卡宽 1 高 1.5），确认后好直接替换。
## 立体感从哪来：
##   窗里五层景各在自己的深度（v3_body）→ 立绘鼓得更高、比相框大、压在相框外面（破框）→ 光环斜套在立绘身上，后半圈在窗里、前半圈在框外
##   → 云 / 花枝从框里溢到卡外 → 名牌和章有厚度、投影 → 几片花瓣飘在卡前
## 仍然守着以前定的：没有油腻反光、闪粉、浮尘、一闪一闪；品阶流光和神阶的燃烧感保留。
## 只给 _tasks/inherit/card_art/lab3d.gd 用，没接进游戏。贴图是 render.py parts 画的，放在 ../美术资源/02_武器法宝与道具/启灵卡片_学院/立体/。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const DIR := "res://_tasks/inherit/card_art/"
const ART := "../美术资源/02_武器法宝与道具/启灵卡片_学院/立体/"
const THICK := 0.05
const RO := 0.086
const SUB_AT := Vector2(0.0, -0.2)
const SUB_S := 1.08
const Y_SUB := 0.1

## 各品阶：窗口内壁外 / 里、影子色、背光、侧边芯色、侧边面色、相框变色、外圈辉光 / 燃烧 / 棱彩、光环几只
const LOOK := [
	{"hi": "#dfe7f3", "lo": "#7f90b0", "sh": "#4c5c7e", "rim": "#dbe8ff", "core": "#7f8fab", "face": "#ffffff", "foil": 0.0, "halo": 0.0, "burn": 0.0, "prism": 0.0, "rings": 1},
	{"hi": "#b9f7dc", "lo": "#0f8f6e", "sh": "#0a5a55", "rim": "#b4ffd9", "core": "#18b487", "face": "#ffffff", "foil": 0.0, "halo": 0.1, "burn": 0.0, "prism": 0.0, "rings": 2},
	{"hi": "#b8dcff", "lo": "#1c47cf", "sh": "#12307e", "rim": "#a8d8ff", "core": "#2f6bff", "face": "#ffffff", "foil": 0.0, "halo": 0.24, "burn": 0.0, "prism": 0.0, "rings": 2},
	{"hi": "#e3ccff", "lo": "#5a2bc4", "sh": "#2c1270", "rim": "#e2b8ff", "core": "#8450f0", "face": "#ffffff", "foil": 0.25, "halo": 0.46, "burn": 0.0, "prism": 0.0, "rings": 3},
	{"hi": "#fff0b8", "lo": "#e0641a", "sh": "#7a2413", "rim": "#ffdf8a", "core": "#ff9f1c", "face": "#ffe9a6", "foil": 0.8, "halo": 0.62, "burn": 1.0, "prism": 0.0, "rings": 3},
	{"hi": "#ffffff", "lo": "#5f7de8", "sh": "#22307c", "rim": "#cfe6ff", "core": "#b7a6ff", "face": "#f4f8ff", "foil": 0.7, "halo": 0.5, "burn": 0.0, "prism": 1.0, "rings": 3},
]
## 光环：半径、绕 X 歪几度（正 = 下半圈朝人）、绕 Z（卡面法线外的另一根轴）歪几度、转多快、离卡面多高
const RINGS := [[0.505, 30.0, -9.0, 0.22, 0.13], [0.462, -16.0, 16.0, -0.12, 0.1], [0.585, 40.0, 20.0, -0.3, 0.14]]

static var _cache := {}
static var _quad: PlaneMesh
static var _grid: PlaneMesh
static var _edge: ArrayMesh

var tier := 0
var id := ""
var pop := 1.0
var hot := 0.0
var light := Vector2.ZERO
var depth_now := 1.0
var ring_k := 1.0              # 光环张开多少
var plate_k := 1.0             # 名牌落下来没有
var spill_k := 1.0

var _mats: Array = []
var _body: ShaderMaterial
var _front := Node3D.new()     # 背对镜头时整组藏起来
var _back: MeshInstance3D
var _lift: Array = []          # [节点, 全立体时多高]
var _rings: Array = []         # [节点, 材质, 参数]
var _bits: Array = []
var _subs: Array = []
var _plate: MeshInstance3D
var _spill: MeshInstance3D
var _t := 0.0
var _pop := 1.0
var _pop_v := 0.0


static func tex(fn: String) -> Texture2D:
	if not _cache.has(fn):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join(ART + fn + ".png"))
		if img == null:
			push_error("缺图 " + fn)
			return null
		img.fix_alpha_edges()
		img.generate_mipmaps()
		_cache[fn] = ImageTexture.create_from_image(img)
	return _cache[fn]


static func _v3(h: String) -> Vector3:
	var c := Color(h)
	return Vector3(c.r, c.g, c.b)


func setup(cid: String, ming := false) -> void:
	_meshes()
	id = cid
	tier = int(Defs.entry(cid).get("tier", 0))
	_t = 3.0 + tier * 2.7
	add_child(_front)
	var lk: Dictionary = LOOK[tier]
	var tt: Dictionary = Defs.TIERS[tier]
	var frame := tex("frame_%d" % tier)
	var relief := load("res://assets/inherit/relief/" + cid + ".png") as Texture2D
	# 侧边 + 背面
	var em := _mat("v3_edge", -1)
	em.set_shader_parameter("core_col", _v3(lk["core"]))
	em.set_shader_parameter("face_col", _v3(lk["face"]))
	var en := MeshInstance3D.new()
	en.mesh = _edge
	en.material_override = em
	add_child(en)
	var bm := _mat("v3_bit", 0)
	bm.set_shader_parameter("tex", tex("back_%d" % tier))
	_back = MeshInstance3D.new()
	_back.mesh = _quad
	_back.material_override = bm
	_back.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1.5)), Vector3(0, -THICK, 0))
	add_child(_back)
	# 卡外一圈（现成的辉光 / 神阶燃烧）
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/card3d_aura.gdshader") as Shader
	am.render_priority = -2
	_mats.append(am)
	am.set_shader_parameter("cloud_tex", load("res://assets/inherit/card3d/cloud.png"))
	am.set_shader_parameter("size", Vector2(1.6, 2.1))
	am.set_shader_parameter("halo", float(lk["halo"]))
	am.set_shader_parameter("burn", float(lk["burn"]))
	am.set_shader_parameter("prism_k", float(lk["prism"]))
	_layer(am, Vector2.ZERO, Vector2(1.6, 2.1), 0.0)
	# 卡身
	_body = _mat("v3_body", 0)
	for k: String in ["sky", "cloud", "far", "mark", "near"]:
		_body.set_shader_parameter(k + "_tex", tex("%s_%d" % [k, tier]))
	_body.set_shader_parameter("frame_tex", frame)
	_body.set_shader_parameter("relief_tex", relief)
	_body.set_shader_parameter("wall_hi", _v3(lk["hi"]))
	_body.set_shader_parameter("wall_lo", _v3(lk["lo"]))
	_body.set_shader_parameter("foil", float(lk["foil"]))
	_body.set_shader_parameter("sub", Vector3(SUB_AT.x, SUB_AT.y, SUB_S))
	_layer(_body, Vector2.ZERO, Vector2(1.0, 1.5), 0.0)
	# 溢出来的云 / 花枝
	if tier > 0:
		var sm := _slab("spill_%d" % tier, Vector2.ZERO, Vector2(1.7, 2.2), 0.0, 0.0, 0.17, 3, 4.0, 0.5)
		_spill = _lift.back()[0]
		_spill.set_meta("mat", sm)
	# 光环
	for i in int(lk["rings"]):
		var rg: Array = RINGS[i]
		var rm := _mat("v3_ring", 4)
		rm.set_shader_parameter("tex", tex("ring%d_%d" % [i, tier]))
		rm.set_shader_parameter("frame_tex", frame)
		rm.set_shader_parameter("k", [1.0, 0.8, 0.9][i])
		var rn := MeshInstance3D.new()
		rn.mesh = _quad
		rn.material_override = rm
		_front.add_child(rn)
		_rings.append([rn, rm, rg])
	# 立绘
	for q: Array in [["v3_sub", 0], ["v3_sub_soft", 5]]:
		var m := _mat(q[0], q[1])
		m.set_shader_parameter("icon_tex", Defs.tex_hd(cid))
		m.set_shader_parameter("relief_tex", relief)
		m.set_shader_parameter("rim_col", _v3(lk["rim"]))
		m.set_shader_parameter("at", SUB_AT)
		m.set_shader_parameter("sub_s", SUB_S)
		var n := _layer(m, SUB_AT, Vector2(SUB_S, SUB_S), Y_SUB, _grid)
		n.custom_aabb = AABB(Vector3(-0.7, -0.2, -0.7), Vector3(1.4, 1.0, 1.4))
		_subs.append(m)
	# 名牌、章
	_slab("plate_" + cid, Vector2(0.0, 0.534), Vector2(0.84, 0.176), 0.09, 0.05, 0.13, 6, 3.0, 0.55, "lo")
	_plate = _lift.back()[0]
	_slab("badge_%d" % tier, Vector2(-0.374, -0.624), Vector2(0.18, 0.18), 0.06, 0.035, 0.09, 6, 2.4, 0.5, "lo")
	_slab("cnt_" + cid, Vector2(0.33, 0.352), Vector2(0.2, 0.1), 0.05, 0.03, 0.2, 6, 2.0, 0.45, "lo")
	if ming:
		_slab("ming_%d" % tier, Vector2(0.374, -0.624), Vector2(0.18, 0.18), 0.06, 0.035, 0.1, 6, 2.4, 0.5, "lo")
	# 花瓣
	var rs := RandomNumberGenerator.new()
	rs.seed = 11 + tier * 5
	for i in ([3, 6, 5, 8, 8, 8] as Array)[tier]:
		var pm := _mat("v3_bit", 7)
		pm.set_shader_parameter("tex", tex("bit_%d" % tier))
		var hgt := rs.randf_range(0.24, 0.85)
		pm.set_shader_parameter("blur", clampf((hgt - 0.55) * 6.0, 0.0, 2.2))
		var pn := MeshInstance3D.new()
		pn.mesh = _quad
		pn.material_override = pm
		_front.add_child(pn)
		var side := -1.0 if i % 2 == 0 else 1.0
		_bits.append([pn, side * rs.randf_range(0.36, 0.66), rs.randf(), hgt, rs.randf_range(0.075, 0.12), rs.randf_range(0.0, 6.28), rs.randf_range(0.035, 0.06)])
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("tier_a", Vector3(tt["col"].r, tt["col"].g, tt["col"].b))
		m.set_shader_parameter("tier_b", Vector3(tt["col2"].r, tt["col2"].g, tt["col2"].b))
		m.set_shader_parameter("flow", 0.0 if tier == 0 else 0.85)
		m.set_shader_parameter("flow_tier", float(tier))
		m.set_shader_parameter("shade_col", _v3(lk["sh"]))


func _mat(n: String, prio: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + n + ".gdshader") as Shader
	m.render_priority = prio
	_mats.append(m)
	return m


func _layer(m: ShaderMaterial, at: Vector2, sz: Vector2, y: float, mesh: Mesh = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh if mesh != null else _quad
	n.material_override = m
	n.scale = Vector3(sz.x, 1.0 if mesh == null else sz.x, sz.y)
	n.position = Vector3(at.x, y, at.y)
	_front.add_child(n)
	_lift.append([n, y])
	return n


## 有厚度的小件：图多大、四周留多少（推侧面 / 影子用）、厚、离卡面多高
func _slab(t: String, at: Vector2, pic: Vector2, pad: float, thick: float, top: float, prio: int, soft: float, shk: float, side := "lo") -> ShaderMaterial:
	var m := _mat("v3_slab", prio)
	var q := pic + Vector2(pad, pad) * 2.0
	m.set_shader_parameter("tex", tex(t))
	m.set_shader_parameter("at", at)
	m.set_shader_parameter("pic", pic)
	m.set_shader_parameter("quad", q)
	m.set_shader_parameter("thick", thick)
	m.set_shader_parameter("top", top)
	m.set_shader_parameter("soft", soft)
	m.set_shader_parameter("shade_k", shk)
	m.set_shader_parameter("side_col", _v3(LOOK[tier][side]))
	_layer(m, at, q, top)
	return m


static func _meshes() -> void:
	if _quad != null:
		return
	_quad = PlaneMesh.new()
	_quad.size = Vector2.ONE
	_grid = PlaneMesh.new()
	_grid.size = Vector2.ONE
	_grid.subdivide_width = 84
	_grid.subdivide_depth = 84
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector2Array()
	var cs := [Vector2(0.5 - RO, -0.75 + RO), Vector2(0.5 - RO, 0.75 - RO), Vector2(-0.5 + RO, 0.75 - RO), Vector2(-0.5 + RO, -0.75 + RO)]
	for ci in 4:
		for s in 13:
			var a := -PI * 0.5 + PI * 0.5 * float(ci) + PI * 0.5 * float(s) / 12.0
			pts.append((cs[ci] as Vector2) + Vector2(cos(a), sin(a)) * RO)
	var n := pts.size()
	for i in n + 1:
		var p := pts[i % n]
		var tg := (pts[(i + 1) % n] - pts[(i + n - 1) % n]).normalized()
		for k in 2:
			st.set_normal(Vector3(tg.y, 0.0, -tg.x))
			st.set_uv(Vector2(float(i) / float(n), float(k)))
			st.add_vertex(Vector3(p.x, -THICK * float(k), p.y))
	for i in n:
		var a0 := i * 2
		for j: int in [a0, a0 + 2, a0 + 1, a0 + 1, a0 + 2, a0 + 3]:
			st.add_index(j)
	_edge = st.commit()


func pop_in() -> void:
	_pop = 0.0
	_pop_v = 0.0


func tick(dt: float, cam: Vector3) -> void:
	_t += dt
	_pop_v += ((pop - _pop) * 120.0 - _pop_v * 9.5) * dt
	_pop += _pop_v * dt
	var inv := global_transform.affine_inverse()
	var cl := inv * cam
	var facing := cl.normalized().y
	_front.visible = facing > 0.02
	_back.visible = facing < 0.02
	depth_now = clampf(_pop, 0.0, 1.5) * smoothstep(0.04, 0.4, facing)
	for q: Array in _lift:
		(q[0] as Node3D).position.y = float(q[1]) * depth_now
	_plate.position.y = 0.13 * depth_now + (1.0 - plate_k) * 0.7
	if _spill != null:
		_spill.scale = Vector3(1.7, 1.0, 2.2) * lerpf(0.86, 1.0, spill_k)
		(_spill.get_meta("mat") as ShaderMaterial).set_shader_parameter("sway", Vector2(sin(_t * 0.6) * 0.006, sin(_t * 0.43) * 0.004))
	for q: Array in _rings:
		var g: Array = q[2]
		var wob := sin(_t * 0.5 + float(g[3]) * 9.0) * 5.0
		var b := Basis(Vector3.RIGHT, deg_to_rad(-(float(g[1]) + wob) * depth_now)) * Basis(Vector3(0, 0, 1), deg_to_rad(float(g[2]) * depth_now)) * Basis(Vector3.UP, _t * float(g[3]))
		var s := float(g[0]) * 2.24 * maxf(ring_k, 0.01)
		var x := Transform3D(b.scaled(Vector3(s, s, s)), Vector3(SUB_AT.x, float(g[4]) * depth_now, SUB_AT.y + 0.01))
		(q[0] as Node3D).transform = x
		(q[1] as ShaderMaterial).set_shader_parameter("to_card", Projection(x))
		(q[1] as ShaderMaterial).set_shader_parameter("cam_l", cl)
	for q: Array in _bits:
		var u := fposmod(float(q[2]) + _t * float(q[6]), 1.0)
		var a := float(q[5]) + _t * 0.8
		var pn := q[0] as Node3D
		var sc := float(q[4]) * smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.88, u) * clampf(depth_now, 0.0, 1.0) * 1.35
		var bb := (Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, sin(a * 1.3) * 1.0)) if tier != 2 else Basis(Vector3.UP, 0.6 + sin(a) * 0.25)
		pn.transform = Transform3D(bb.scaled(Vector3(sc, sc, sc) + Vector3.ONE * 0.0001), Vector3(float(q[1]) + sin(a * 0.7) * 0.06, float(q[3]) * depth_now, lerpf(-0.85, 0.85, u)))
	var br := sin(_t * 1.1) * 0.02
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("depth_k", depth_now)
		m.set_shader_parameter("light_xy", light)
		m.set_shader_parameter("hot", hot)
	for m: ShaderMaterial in _subs:
		m.set_shader_parameter("breathe", br)
	_body.set_shader_parameter("cam_d", clampf(cl.length(), 2.0, 9.0))
