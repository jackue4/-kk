extends Node3D
## 拳（日曜）的画面底子（2026-12-15，_tasks/fist_skills/DESIGN.md）。负责人：「整体特效风格参考剑武器的大招特效效果」——
## 画法照「一剑开天门」旧版（12-28 已换掉）：丝绸一样的光流、一片猛的光、柔光 / 十字星、弧光 / 光环、地上的裂纹赤光、小圆点火星，
## 用的是同一批着色器（shaders/cg_gate_*.gdshader），颜色换成四套（日金 / 热红 / 冰蓝 / 气浪）。
## 一个节点 = 一次技能的画面：自己走钟（或者技能脚本 set_t 对齐），所有画件放完自动收掉；abort() = 0.25 秒内淡掉。
## 子类（sn_fx.gd 四个技能、sn_fin.gd 终结）只排「什么时刻出什么」。故意不写 class_name。

const SILK_SH := preload("res://shaders/cg_gate_silk.gdshader")
const WAVE_SH := preload("res://shaders/cg_gate_wave.gdshader")
const Plume := preload("res://scripts/nova_fx/nv_plume.gd")
const Ember := preload("res://scripts/nova_fx/fx_ember.gd")
const Piece := preload("res://scripts/nova_fx/fx_piece.gd")
const GLOW_SH := preload("res://shaders/cg_gate_glow.gdshader")
const ARC_SH := preload("res://shaders/cg_gate_arc.gdshader")
const GROUND_SH := preload("res://shaders/cg_gate_ground.gdshader")
const DIM_SH := preload("res://shaders/cg_gate_dim.gdshader")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

const WHITE := Color(1.0, 0.99, 0.95)
## 一套色：hot 芯边上、body 身子、edge 最外、rim 镶边、deep 暗部、ink 墨
const SUN := {"hot": Color(1.0, 0.84, 0.46), "body": Color(1.0, 0.46, 0.06), "edge": Color(0.72, 0.1, 0.02), "rim": Color(1.0, 0.22, 0.12), "deep": Color(0.5, 0.07, 0.0),
		"ink": Color(0.07, 0.015, 0.0), "out": Color(1.0, 0.55, 0.14)}
const HEAT := {"hot": Color(1.0, 0.66, 0.44), "body": Color(1.0, 0.1, 0.04), "edge": Color(0.5, 0.0, 0.02), "rim": Color(1.0, 0.42, 0.08), "deep": Color(0.45, 0.0, 0.02),
		"ink": Color(0.06, 0.0, 0.0), "out": Color(1.0, 0.16, 0.06)}
const FROST := {"hot": Color(0.8, 0.95, 1.0), "body": Color(0.34, 0.7, 1.0), "edge": Color(0.08, 0.24, 0.66), "rim": Color(0.62, 0.92, 1.0), "deep": Color(0.06, 0.2, 0.5),
		"ink": Color(0.01, 0.04, 0.12), "out": Color(0.42, 0.78, 1.0)}
const AIR := {"hot": Color(0.96, 0.95, 0.9), "body": Color(1.0, 0.74, 0.38), "edge": Color(0.66, 0.38, 0.16), "rim": Color(1.0, 0.9, 0.7), "deep": Color(0.4, 0.2, 0.06),
		"ink": Color(0.05, 0.03, 0.02), "out": Color(1.0, 0.82, 0.52)}

var t := 0.0
var life := 4.0              # 最多活多久（画件都放完了会提前收）
var ground := 0.0
var fwd := Vector3.FORWARD
var _side := Vector3.RIGHT
var _sync := -1
var _ab_t := -1.0
var _silks: Array = []
var _glows: Array = []
var _parts: Array = []
var _cues: Array = []        # [时刻, Callable]

static var _q: QuadMesh = null
static var _gq: ArrayMesh = null
static var _eq: QuadMesh = null
static var _rk: SphereMesh = null


## 画件架：挂在特效根下，收掉的面片藏在这里给下一招接着用。一招十几到几十片，每片现建节点和材质在手机上是一下长帧。
## 每片还是自己一份材质，画法、绘制数都不变
class Shelf extends Node3D:
	var idle := {}        # 着色器 → [[画件, 材质, 上一次单独写过的参数名], …]
	var cap := 0          # 每种着色器最多留几片，0 = 照旧现建现删（--pf182-baseline）。特效根一直在，对照开关进关时会变，每招重问一次

	func _ready() -> void:
		top_level = true
		global_transform = Transform3D.IDENTITY


static var _shelf: Shelf = null
static var _spare: ShaderMaterial = null
var _owes := false
var _asked := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY


static func _quad() -> QuadMesh:
	if _q == null:
		_q = QuadMesh.new()
		_q.size = Vector2.ONE
	return _q


static func _ground_quad() -> ArrayMesh:
	if _gq == null:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_gq = ArrayMesh.new()
		_gq.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _gq


static func _ember_quad() -> QuadMesh:
	if _eq == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		g.add_point(0.3, Color(1.0, 1.0, 1.0, 0.5))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = tex
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		_eq = QuadMesh.new()
		_eq.size = Vector2(0.5, 0.5)
		_eq.material = m
	return _eq


## 碎石 / 冰屑：几个面的小块，不受光，颜色跟粒子
static func _rock_mesh() -> SphereMesh:
	if _rk == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.disable_receive_shadows = true
		_rk = SphereMesh.new()
		_rk.radius = 0.5
		_rk.height = 0.72
		_rk.radial_segments = 5
		_rk.rings = 2
		_rk.material = m
	return _rk


static func _smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


func _set_fwd(d: Vector3) -> void:
	var f := Vector3(d.x, 0.0, d.z)
	fwd = f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD
	_side = fwd.cross(Vector3.UP).normalized()


## 和 d 垂直的两根轴（立着的环、绕着一根轴撒的东西用）
static func _perp(d: Vector3) -> Array:
	var x := d.cross(Vector3.UP)
	x = x.normalized() if x.length_squared() > 1e-4 else Vector3.RIGHT
	return [x, x.cross(d).normalized()]


## 这一刻再做（按这个节点自己的钟）
func _cue(at: float, fn: Callable) -> void:
	_cues.append([at, fn])


# ---------- 画件 ----------

## 一片光流（丝）。o：base / dir / len / wid / t0 / open / rise / hold / fade / narrow / prio / pal / p。返回这一片（能改 b / d / l / w 让它跟着动）
func _silk(o: Dictionary) -> Dictionary:
	var wave := str(o.get("sh", "")) == "wave"
	var pal: Dictionary = o.get("pal", SUN)
	var p: Dictionary = o.get("p", {})
	# 2026-12-15 负责人：「三角形像刺一样的爆炸特效太丑」—— 画成尖刺的那种用法（梢宽 0、根宽 ≥ 0.6）改走羽状光流（参数同名，调用点不用动）
	var pc := _take((Plume.SH if Plume.is_spike(p) else WAVE_SH) if wave else SILK_SH, _quad(), int(o.get("prio", 0)), float(o["len"]))
	var m: ShaderMaterial = pc[1]
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("open", 0.0)
	m.set_shader_parameter("rise", 0.0)
	m.set_shader_parameter("fade", 0.0)
	if wave:
		m.set_shader_parameter("c_core", WHITE)
		m.set_shader_parameter("c_hot", pal["hot"])
		m.set_shader_parameter("c_body", pal["body"])
		m.set_shader_parameter("c_edge", pal["edge"])
		m.set_shader_parameter("c_rim", pal["rim"])
	else:
		m.set_shader_parameter("c_red", pal["body"])
		m.set_shader_parameter("c_deep", pal["deep"])
		m.set_shader_parameter("c_pink", pal["hot"])
		m.set_shader_parameter("c_mag", pal["out"])
		m.set_shader_parameter("c_vio", pal["rim"])
		m.set_shader_parameter("c_ink", pal["ink"])
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	pc[2] = p.keys() + ["spread"]
	var dir: Vector3 = o["dir"]
	var s := {"mi": pc[0], "m": m, "pc": pc, "b": o["base"], "d": dir.normalized(), "l": float(o["len"]), "w": float(o["wid"]),
			"t0": float(o.get("t0", t)), "o": maxf(float(o.get("open", 0.01)), 0.01), "r": float(o.get("rise", 0.0)), "h": float(o.get("hold", 0.0)),
			"f": maxf(float(o.get("fade", 0.3)), 0.01), "n": float(o.get("narrow", 1.0)), "sp": float(p.get("spread", 1.0)), "ov": float(o.get("over", 0.0))}
	_silks.append(s)
	return s


## 一片猛的光（p：w0 根宽 / w1 梢宽 / curve / flow / jag 毛边 / white / sway / tip）
func _wavefx(o: Dictionary) -> Dictionary:
	o["sh"] = "wave"
	return _silk(o)


# 放出去就不再管的画件走下面三个（同 _silk / _wavefx / _glow，没有返回值）：手机上写进全场合用的池子，不建节点、不用每帧算；
# 要接着改位置、或者中途得掐掉的，还用上面带返回值的

func _thread(o: Dictionary) -> void:
	if _free():
		var pal: Dictionary = o.get("pal", SUN)
		if Piece.flow("silk", o, t, int(o.get("prio", 0)), {"c_red": pal["body"], "c_deep": pal["deep"], "c_pink": pal["hot"], "c_mag": pal["out"], "c_vio": pal["rim"], "c_ink": pal["ink"]}):
			return
	_silk(o)


func _gust(o: Dictionary) -> void:
	if _free():
		var pal: Dictionary = o.get("pal", SUN)
		if Piece.flow("plume" if Plume.is_spike(o.get("p", {})) else "wave", o, t, int(o.get("prio", 0)),
				{"c_core": WHITE, "c_hot": pal["hot"], "c_body": pal["body"], "c_edge": pal["edge"], "c_rim": pal["rim"]}):
			return
	_wavefx(o)


func _puff(o: Dictionary) -> void:
	if not _free() or not Piece.glow(o, t, int(o.get("prio", 1)), (o.get("pal", SUN) as Dictionary)["out"]):
		_glow(o)


## 子类：画件放出去以后会不会被掐掉、对时钟。会就返回 false，不进合用的池子
func _free() -> bool:
	return true


func _mi(mesh: Mesh, m: Material, margin: float, under: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = margin
	mi.visible = false
	(self if under == null else under).add_child(mi)
	return mi


static func _shelf_at(root: Node3D) -> Shelf:
	if is_instance_valid(_shelf) and _shelf.get_parent() == root:
		return _shelf
	# 斗法场会换上自己的特效根、打完再换回来，先找原来那一架
	var s := root.get_node_or_null("SnShelf") as Shelf
	if s == null:
		s = Shelf.new()
		s.name = "SnShelf"
		root.add_child(s)
	_shelf = s
	return s


## 拿一片：架上有就接着用，没有才现建。返回 [画件, 材质, 上一次单独写过的参数名]
func _take(sh: Shader, mesh: Mesh, prio: int, margin: float) -> Array:
	# 不在特效根下的（预览台、单独的视口）不进架子，免得面片画到别的世界里
	var shelf: Shelf = _shelf_at(Vfx.root) if is_inside_tree() and get_parent() == Vfx.root else null
	if shelf != null and not _asked:
		_asked = true
		shelf.cap = 0 if PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()) else (64 if Vfx.lite else 160)
	var rack: Array = []
	if shelf != null and shelf.cap > 0:
		rack = shelf.idle.get_or_add(sh, [])
		if not _owes:
			_owes = true
			tree_exiting.connect(_give_back)
	if rack.is_empty():
		var m := ShaderMaterial.new()
		m.shader = sh
		m.render_priority = prio
		return [_mi(mesh, m, margin, shelf if _owes else null), m, []]
	var pc: Array = rack.pop_back()
	var mi: MeshInstance3D = pc[0]
	var old: ShaderMaterial = pc[1]
	mi.mesh = mesh
	mi.extra_cull_margin = margin
	old.render_priority = prio
	for key: String in pc[2]:
		old.set_shader_parameter(key, null)      # 上一招单独写的参数退回着色器默认值
	return pc


## 收一片。外面可能还握着这张表（光束的环每帧写转角），换成空材质，别写进下一招
func _drop(d: Dictionary) -> void:
	var mi: MeshInstance3D = d["mi"]
	var pc: Array = d.get("pc", [])
	var shelf := mi.get_parent() as Shelf
	if pc.is_empty() or shelf == null:
		mi.queue_free()
		return
	if _spare == null:
		_spare = ShaderMaterial.new()
	d["m"] = _spare
	d.erase("pc")
	var rack: Array = shelf.idle.get_or_add((pc[1] as ShaderMaterial).shader, [])
	if rack.size() >= shelf.cap:
		mi.queue_free()
		return
	mi.visible = false
	rack.append(pc)


## 整个画面提前没了（换场、被外面删掉）：还没放完的面片也要还
func _give_back() -> void:
	for d: Dictionary in _silks + _glows:
		if d.has("pc") and is_instance_valid(d["mi"]):
			_drop(d)
	_silks.clear()
	_glows.clear()


static func _face(mi: MeshInstance3D, base: Vector3, d: Vector3, length: float, width: float, cam_pos: Vector3) -> void:
	var mid := base + d * length * 0.5
	var x := d.cross(cam_pos - mid)
	x = x.normalized() if x.length_squared() > 1e-6 else (_perp(d)[0] as Vector3)
	mi.global_transform = Transform3D(Basis(x * width, d * length, x.cross(d)), mid)


func _silks_tick(cam_pos: Vector3) -> void:
	var i := 0
	while i < _silks.size():
		var s: Dictionary = _silks[i]
		var u := t - float(s["t0"])
		if u < 0.0 and _ab_t < 0.0:
			i += 1
			continue
		var mi: MeshInstance3D = s["mi"]
		var op := 1.0 - pow(1.0 - clampf(u / float(s["o"]), 0.0, 1.0), 2.6)
		if float(s["ov"]) > 0.0:
			op *= 1.0 + float(s["ov"]) * (1.0 - clampf(u / (float(s["o"]) * 5.0), 0.0, 1.0))
		var rs := 1.0 if float(s["r"]) <= 0.0 else clampf(u / float(s["r"]), 0.0, 1.0)
		var fd := clampf((u - maxf(float(s["o"]), float(s["r"])) - float(s["h"])) / float(s["f"]), 0.0, 1.0)
		if _ab_t >= 0.0:
			fd = maxf(fd, clampf((t - _ab_t) / 0.25, 0.0, 1.0)) if u >= 0.0 else 1.0
		if fd >= 1.0:
			_drop(s)
			_silks.remove_at(i)
			continue
		var m: ShaderMaterial = s["m"]
		# 停着的那一段这几个数不变，不写就不用重传整份参数
		if op != float(s.get("lo", -1.0)):
			s["lo"] = op
			m.set_shader_parameter("open", op)
		if rs != float(s.get("lr", -1.0)):
			s["lr"] = rs
			m.set_shader_parameter("rise", rs)
		if fd != float(s.get("lf", -1.0)):
			s["lf"] = fd
			m.set_shader_parameter("fade", fd)
		if float(s["n"]) < 1.0:
			m.set_shader_parameter("spread", float(s["sp"]) * lerpf(1.0, float(s["n"]), _smooth(fd * 1.3)))
		_face(mi, s["b"], s["d"], float(s["l"]), float(s["w"]), cam_pos)
		mi.visible = true
		i += 1


## 一团柔光 / 十字星 / 一线光（beam_a、beam_b、wid）/ 弧光光环（sh = "arc"）。字段同 cg_gate._glow。返回这一团
func _glow(o: Dictionary) -> Dictionary:
	var pal: Dictionary = o.get("pal", SUN)
	var pc := _take(ARC_SH if str(o.get("sh", "")) == "arc" else GLOW_SH, _quad(), int(o.get("prio", 1)), 120.0)
	var m: ShaderMaterial = pc[1]
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("beam", 1.0 if o.has("beam_a") else 0.0)
	m.set_shader_parameter("bill", 0.0 if (o.has("beam_a") or o.has("basis")) else 1.0)
	m.set_shader_parameter("alpha", 0.0)
	m.set_shader_parameter("soft", float(o.get("soft", 2.0)))
	m.set_shader_parameter("rays", float(o.get("rays", 0.0)))
	m.set_shader_parameter("wave", float(o.get("wave", 0.0)))
	m.set_shader_parameter("star", float(o.get("star", 0.0)))
	m.set_shader_parameter("c_in", o.get("c_in", WHITE))
	m.set_shader_parameter("c_out", o.get("c_out", pal["out"]))
	var p: Dictionary = o.get("p", {})
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	pc[2] = p.keys() + ["spin"]
	var e: Dictionary = o.duplicate()
	if not e.has("t0"):
		e["t0"] = t
	e["mi"] = pc[0]
	e["m"] = m
	e["pc"] = pc
	_glows.append(e)
	return e


func _glows_tick(cam_pos: Vector3) -> void:
	var i := 0
	while i < _glows.size():
		var g: Dictionary = _glows[i]
		var u := t - float(g["t0"])
		if u < 0.0 and _ab_t < 0.0:
			i += 1
			continue
		var mi: MeshInstance3D = g["mi"]
		var grow := maxf(float(g.get("grow", 0.1)), 0.01)
		var hold := float(g.get("hold", 0.0))
		var fdur := maxf(float(g.get("fade", 0.2)), 0.01)
		var fd := clampf((u - grow - hold) / fdur, 0.0, 1.0)
		if _ab_t >= 0.0:
			fd = maxf(fd, clampf((t - _ab_t) / 0.25, 0.0, 1.0)) if u >= 0.0 else 1.0
		if fd >= 1.0:
			_drop(g)
			_glows.remove_at(i)
			continue
		var k := 1.0 - pow(1.0 - clampf(u / grow, 0.0, 1.0), 2.0)
		if g.has("ein"):
			k = pow(clampf(u / grow, 0.0, 1.0), 2.4)
		var m: ShaderMaterial = g["m"]
		var al := float(g.get("a", 1.0)) * clampf(u / 0.04, 0.0, 1.0) * (1.0 - fd)
		if al != float(g.get("la", -1.0)):
			g["la"] = al
			m.set_shader_parameter("alpha", al)
		if g.has("spin"):
			var sp: Array = g["spin"]
			var su := 1.0 - pow(1.0 - clampf(u / (grow + hold + fdur), 0.0, 1.0), 2.0)
			m.set_shader_parameter("spin", lerpf(float(sp[0]), float(sp[1]), su))
		if g.has("beam_a"):
			var a: Vector3 = g["beam_a"]
			var b: Vector3 = g["beam_b"]
			_face(mi, a, (b - a).normalized(), maxf(a.distance_to(b), 0.01), float(g.get("wid", 2.0)) * lerpf(0.3, 1.0, k), cam_pos)
		else:
			var pos: Vector3 = g["pos"]
			if g.has("vel"):
				pos += (g["vel"] as Vector3) * u
			var back := float(g.get("back", 0.0))
			if back > 0.0:
				pos -= (cam_pos - pos).normalized() * back
			var sz := lerpf(float(g.get("s0", 1.0)), float(g.get("s1", 1.0)), k)
			if g.has("basis"):
				var bs: Basis = g["basis"]
				mi.global_transform = Transform3D(Basis(bs.x * sz, bs.y * sz, bs.z), pos)
			else:
				mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, 1.0)), pos)
		mi.visible = true
		i += 1


## 地上的一张：圆心 at，半径 r；x 轴朝 fwd。grow / hold / fade 自己走（crack 跟着长开，wave 荡一圈）
func _scar(at: Vector3, r: float, o := {}) -> void:
	var pal: Dictionary = o.get("pal", SUN)
	if _free() and Piece.scar(at, r, fwd, o, t, {"c_red": pal["body"], "c_pink": pal["hot"], "c_vein": pal["ink"], "c_fire": pal["out"]}):
		return
	var pc := _take(GROUND_SH, _ground_quad(), -8, r)
	var m: ShaderMaterial = pc[1]
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("alpha", 0.0)
	m.set_shader_parameter("c_red", pal["body"])
	m.set_shader_parameter("c_pink", pal["hot"])
	m.set_shader_parameter("c_vein", pal["ink"])
	m.set_shader_parameter("c_fire", pal["out"])
	m.set_shader_parameter("glow", float(o.get("glow", 1.0)))
	m.set_shader_parameter("line_k", float(o.get("line_k", 0.0)))
	m.set_shader_parameter("line_a", float(o.get("line_a", -1.0)))
	m.set_shader_parameter("line_b", float(o.get("line_b", 1.0)))
	m.set_shader_parameter("line_w", float(o.get("line_w", 1.0)))
	m.set_shader_parameter("jag", float(o.get("jag", 0.04)))
	var mi: MeshInstance3D = pc[0]
	mi.global_transform = Transform3D(Basis(fwd * r, Vector3.UP, _side * r), at)
	_glows.append({"scar": true, "mi": mi, "m": m, "pc": pc, "t0": float(o.get("t0", t)), "grow": float(o.get("grow", 0.4)), "hold": float(o.get("hold", 0.5)),
			"fade": float(o.get("fade", 0.7)), "crack": float(o.get("crack", 1.0)), "wave": float(o.get("wave", 1.0)), "a": float(o.get("a", 1.0))})


func _scars_tick() -> void:
	var i := 0
	while i < _glows.size():
		var g: Dictionary = _glows[i]
		if not g.has("scar"):
			i += 1
			continue
		var u := t - float(g["t0"])
		var mi: MeshInstance3D = g["mi"]
		if u < 0.0 and _ab_t < 0.0:
			i += 1
			continue
		var fd := clampf((u - float(g["grow"]) - float(g["hold"])) / float(g["fade"]), 0.0, 1.0)
		if _ab_t >= 0.0:
			fd = maxf(fd, clampf((t - _ab_t) / 0.25, 0.0, 1.0)) if u >= 0.0 else 1.0
		if fd >= 1.0:
			_drop(g)
			_glows.remove_at(i)
			continue
		var m: ShaderMaterial = g["m"]
		var k := clampf(u / float(g["grow"]), 0.0, 1.0)
		m.set_shader_parameter("alpha", float(g["a"]) * _smooth(u / 0.05) * (1.0 - fd))
		m.set_shader_parameter("crack", float(g["crack"]) * (1.0 - pow(1.0 - k, 2.0)))
		m.set_shader_parameter("wave_r", k * 0.92)
		m.set_shader_parameter("wave_k", float(g["wave"]) * (1.0 - _smooth(k)))
		mi.visible = true
		i += 1


## 一把火星 / 碎石。字段同 cg_gate._embers，另有 pal、c_rock（碎块颜色）。手机上合批画的返回 null
func _embers(at: Vector3, o: Dictionary) -> CPUParticles3D:
	var pal: Dictionary = o.get("pal", SUN)
	var amount := maxi(int(float(o.get("n", 40)) * (0.5 if Vfx.lite else 1.0)), 4)
	# 手机：一次放完的写进全场合用的那一池，不建节点（握着返回值不放的都是一直开着的，不走这条）
	if Ember.burst(at, o, amount, [o.get("c_rock", Color(0.17, 0.12, 0.1))] if bool(o.get("rock", false)) else [pal["hot"], pal["body"], pal["edge"]]):
		return null
	var ps := CPUParticles3D.new()
	ps.mesh = _ember_quad()
	ps.amount = amount
	ps.lifetime = float(o.get("life", 0.8))
	ps.one_shot = bool(o.get("shot", false))
	ps.explosiveness = 0.92 if ps.one_shot else 0.0
	ps.local_coords = false
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.direction = o.get("dir", Vector3.UP)
	ps.spread = float(o.get("spread", 30.0))
	ps.initial_velocity_min = float(o.get("v0", 4.0))
	ps.initial_velocity_max = float(o.get("v1", 9.0))
	ps.gravity = Vector3(0.0, float(o.get("g", 3.0)), 0.0)
	ps.damping_min = float(o.get("damp", 0.5))
	ps.damping_max = float(o.get("damp", 0.5)) * 2.0 + 0.5
	var size := float(o.get("size", 1.0))
	ps.scale_amount_min = 0.35 * size
	ps.scale_amount_max = 1.1 * size
	if float(o.get("ring", 0.0)) > 0.0:
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		ps.emission_sphere_radius = float(o["ring"])
		ps.radial_accel_min = -float(o.get("pull", 30.0))
		ps.radial_accel_max = -float(o.get("pull", 30.0)) * 0.7
		ps.gravity = Vector3.ZERO
	elif o.has("box"):
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		ps.emission_box_extents = o["box"]
	else:
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ps.emission_sphere_radius = float(o.get("r", 0.6))
	var ramp := Gradient.new()
	if bool(o.get("rock", false)):
		var rc: Color = o.get("c_rock", Color(0.17, 0.12, 0.1))
		ps.mesh = _rock_mesh()
		ps.scale_amount_min = 0.5 * size
		ps.scale_amount_max = 2.2 * size
		ramp.set_color(0, rc)
		ramp.set_color(1, Color(rc.r, rc.g, rc.b, 0.0))
		ramp.add_point(0.75, rc)
	else:
		var ho: Color = pal["hot"]
		var bo: Color = pal["body"]
		var ed: Color = pal["edge"]
		ramp.set_color(0, Color(1.0, 0.98, 0.92, 1.0))
		ramp.set_color(1, Color(ed.r, ed.g, ed.b, 0.0))
		ramp.add_point(0.3, ho)
		ramp.add_point(0.7, Color(bo.r, bo.g, bo.b, 0.7))
	ps.color_ramp = ramp
	ps.position = at
	ps.emitting = true
	add_child(ps)
	_parts.append([ps, float(o.get("until", t + 0.05)), t + ps.lifetime + 0.1])
	return ps


# ---------- 走钟 ----------

func set_t(v: float) -> void:
	t = maxf(t, v)
	_sync = Engine.get_process_frames()


func abort() -> void:
	if _ab_t < 0.0:
		_ab_t = t
		_cues.clear()


func _process(dt: float) -> void:
	if Engine.get_process_frames() - _sync > 1:
		t += dt
	var i := 0
	while i < _cues.size():
		var c: Array = _cues[i]
		if t >= float(c[0]):
			_cues.remove_at(i)
			if _ok():
				(c[1] as Callable).call()
		else:
			i += 1
	_step(dt)
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3(0.0, 10.0, 0.0)
	_scars_tick()
	_silks_tick(cam_pos)
	# 地上的那几张也放在 _glows 里，先拿开：它们不是面向镜头的
	var keep: Array = []
	for g: Dictionary in _glows:
		if g.has("scar"):
			keep.append(g)
	if keep.is_empty():
		_glows_tick(cam_pos)
	else:
		_glows = _glows.filter(func(g: Dictionary) -> bool: return not g.has("scar"))
		_glows_tick(cam_pos)
		_glows.append_array(keep)
	var j := 0
	while j < _parts.size():
		var pr: Array = _parts[j]
		var ps: CPUParticles3D = pr[0]
		if not ps.one_shot and ps.emitting:
			if t >= float(pr[1]) or _ab_t >= 0.0:
				ps.emitting = false
				pr[2] = t + ps.lifetime + 0.1
			else:
				pr[2] = t + 1.0
		if t >= float(pr[2]):
			ps.queue_free()
			_parts.remove_at(j)
		else:
			j += 1
	if t >= life or (_cues.is_empty() and _silks.is_empty() and _glows.is_empty() and _parts.is_empty() and t > 0.1 and _idle()):
		queue_free()


## 子类：每帧的事（让画件跟着动）
func _step(_dt: float) -> void:
	pass


## 子类：还有事没放完（比如光束还开着）就返回 false
func _idle() -> bool:
	return true


## 载入时预热：着色器各摆一小片，火星和碎块的材质也摆一片（第一次放别卡那一下）
static func warm_nodes() -> Array:
	var out: Array = []
	for sh: Shader in [SILK_SH, WAVE_SH, GLOW_SH, ARC_SH, GROUND_SH, DIM_SH, Plume.SH]:
		var mi := MeshInstance3D.new()
		mi.mesh = _quad()
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("k", 0.0)
		m.set_shader_parameter("glow", 1.0)
		m.set_shader_parameter("star", 1.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	for q2: Mesh in [_ember_quad(), _rock_mesh()]:
		var em := MeshInstance3D.new()
		em.mesh = q2
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(em)
	return out
