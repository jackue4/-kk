extends RefCounted
## 雷神宙斯 ·「千矛」大场面画面件（2026-12-15，DESIGN_v3_ranged.md 第九节）。
## 负责人：「没有气派的感觉……特效数量、表现都不够……按一下就没有了，没有联动」。这里只放零件，招式怎么拼在 lz_rfx，矛阵的记账在 lz_host。
##   雷矛本体 sp_*：全场的矛（飞着的 / 插着的 / 背后的 / 矛翼的）画在同一张 MultiMesh 里，几十上百支也只有两次绘制。
##   sigil 大雷印 · beam 粗雷柱 · tail 尾流 · arc 分叉细电 · bloom 羽状雷爆 · title 招名。
## 配色同蓄力飞矛（NovaComic 的 PAL_BOLT / PAL_GOLD）；爆散一律用羽状光丝，不用锯齿爆花 / 实心尖刺（负责人 2026-12-15 定的）。
## 根挂在 NovaComic 的根下面；时间走战斗时钟。故意不写 class_name。

const Nvc := preload("res://scripts/nova_fx/nvc.gd")
const Comic := preload("res://scripts/inherit/leishen_zeus/lz_comic.gd")
const Vk := preload("res://scripts/vivid/vk.gd")
const SH_SPEAR := preload("res://assets/inherit/leishen_zeus/lzg_spear.gdshader")
const SH_INK := preload("res://assets/inherit/leishen_zeus/lzg_spear_ink.gdshader")
const SH_SIGIL := preload("res://assets/inherit/leishen_zeus/lzg_sigil.gdshader")
const SH_BEAM := preload("res://assets/inherit/leishen_zeus/lzg_beam.gdshader")
const SH_ARC := preload("res://assets/inherit/leishen_zeus/lzg_arc.gdshader")
const SH_BLOOM := preload("res://assets/inherit/leishen_zeus/lzg_bloom.gdshader")

const SP_MAX := 160              # 全场最多几支矛
const HIDE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -9999.0, 0.0))
const ARC_MAX := 46              # 同时最多几道细电（兼容渲染器减半）

static var _root: Node3D = null
static var _mm: MultiMesh = null
static var _sm: ShaderMaterial = null
static var _free: Array = []
static var _gen := 0
static var _mesh: ArrayMesh = null
static var _arcs := 0


# ================================================================ 搭

static func ready() -> bool:
	if not Comic.ready():
		return false
	if _root != null and is_instance_valid(_root) and _root.is_inside_tree() and _root.get_parent() == Nvc.root:
		return true
	_gen += 1
	_arcs = 0
	_root = Node3D.new()
	_root.name = "LzGrand"
	Nvc.root.add_child(_root)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = spear_mesh()
	_mm.instance_count = SP_MAX
	_free = []
	for i in SP_MAX:
		_mm.set_instance_transform(i, HIDE)
		_mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
		_free.append(SP_MAX - 1 - i)
	_sm = _spear_mat()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	_root.add_child(mi)
	Nvc.run(-1.0, func(nd: Node3D, _t: float, _dt: float) -> void:
		if not is_instance_valid(_root) or nd.get_meta("g", 0) != _gen:
			nd.queue_free()
			return
		_sm.set_shader_parameter("now", Nvc.now)).set_meta("g", _gen)
	return true


static func _spear_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_SPEAR
	var ink := ShaderMaterial.new()
	ink.shader = SH_INK
	m.next_pass = ink
	return m


static func pal(aw: bool) -> Dictionary:
	return Nvc.PAL_GOLD if aw else Nvc.PAL_BOLT


static func lite() -> bool:
	return Nvc.lite


# ================================================================ 雷矛本体

## 一截放样：secs = [[z, 半宽 x, 半厚 y], …]；off = 整截偏到哪（x 随 z 斜着走 lean）。平着色（每个面自己的法线）
static func _loft(st: SurfaceTool, secs: Array, kind: float, off := 0.0, lean := 0.0) -> void:
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		var pa: Array[Vector3] = _ringv(a, off + lean * (float(a[0]) - float(secs[0][0])))
		var pb: Array[Vector3] = _ringv(b, off + lean * (float(b[0]) - float(secs[0][0])))
		for s in 4:
			var s2 := (s + 1) % 4
			var quad: Array[Vector3] = [pa[s], pb[s], pb[s2], pa[s2]]
			var nrm := (quad[1] - quad[0]).cross(quad[2] - quad[0])
			if nrm.length_squared() < 1.0e-14:
				nrm = (quad[2] - quad[0]).cross(quad[3] - quad[0])
			nrm = nrm.normalized()
			var mid := (quad[0] + quad[2]) * 0.5
			if nrm.dot(Vector3(mid.x - off, mid.y, 0.0)) < 0.0:
				nrm = -nrm
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(nrm)
				st.set_uv(Vector2(quad[idx].z, kind))
				st.add_vertex(quad[idx])


static func _ringv(s: Array, ox: float) -> Array[Vector3]:
	var z := float(s[0])
	var x := float(s[1])
	var y := float(s[2])
	return [Vector3(ox + x, 0.0, z), Vector3(ox, y, z), Vector3(ox - x, 0.0, z), Vector3(ox, -y, z)]


## 宙斯的雷矛：长菱刃 + 两根往前掠的侧刃（三叉）+ 护手 + 细杆 + 尾锥。矛尖在原点，矛身往 +Z，全长 1
static func spear_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, [[0.0, 0.0, 0.0], [0.05, 0.017, 0.007], [0.15, 0.042, 0.015], [0.24, 0.020, 0.012], [0.28, 0.013, 0.012]], 0.0)
	for sg: float in [-1.0, 1.0]:
		_loft(st, [[0.10, 0.0, 0.0], [0.17, 0.013, 0.008], [0.25, 0.017, 0.009], [0.31, 0.008, 0.007]], 0.0, sg * 0.092, -sg * 0.36)
	_loft(st, [[0.275, 0.010, 0.010], [0.30, 0.036, 0.020], [0.335, 0.012, 0.012]], 0.5)
	_loft(st, [[0.33, 0.0095, 0.0095], [0.62, 0.0115, 0.0115], [0.90, 0.0085, 0.0085]], 1.0)
	_loft(st, [[0.885, 0.010, 0.010], [0.915, 0.024, 0.017], [1.0, 0.0, 0.0]], 1.0)
	_mesh = st.commit()
	return _mesh


## 领一支矛，返回手柄（-1 = 领完了 / 画不了）。用完一定 sp_free
static func sp_new() -> int:
	if not ready() or _free.is_empty():
		return -1
	var i: int = _free.pop_back()
	return _gen * 1000 + i


static func _idx(h: int) -> int:
	if h < 0 or int(h / 1000.0) != _gen or _mm == null or not is_instance_valid(_root):
		return -1
	return h % 1000


## 摆一支：tip 矛尖、dir 矛尖朝向、len 全长（米）、show 凝出来多少 0~1、glow 亮度、thick 粗细倍数、roll 绕轴转多少
static func sp_put(h: int, tip: Vector3, dir: Vector3, len: float, show := 1.0, glow := 0.4, aw := false, thick := 1.0, roll := 0.0) -> void:
	var i := _idx(h)
	if i < 0:
		return
	var d := dir.normalized() if dir.length_squared() > 1.0e-8 else Vector3.DOWN
	var pp := Nvc._perp(d)
	var x := pp[0]
	var y := pp[1]
	if roll != 0.0:
		x = x.rotated(d, roll)
		y = y.rotated(d, roll)
	var w := len * thick
	_mm.set_instance_transform(i, Transform3D(Basis(x * w, y * w, -d * len), tip))
	_mm.set_instance_custom_data(i, Color(clampf(show, 0.0, 1.0), glow, float(i) * 0.137, 1.0 if aw else 0.0))


static func sp_free(h: int) -> void:
	var i := _idx(h)
	if i < 0 or _free.has(i):
		return
	_mm.set_instance_transform(i, HIDE)
	_free.append(i)


static func sp_used() -> int:
	return SP_MAX - _free.size() if _mm != null else 0


# ================================================================ 零件

static func _aimed(n: Node3D, pos: Vector3, dir: Vector3) -> void:
	if n.is_inside_tree():
		Nvc.aim(n, pos, dir)


static func _long_aabb(mi: MeshInstance3D, len: float, w: float) -> void:
	mi.custom_aabb = AABB(Vector3(-w, -w, -len - w), Vector3(w * 2.0, w * 2.0, len + w * 2.0))


## 大雷印。normal = 朝哪（Vector3.UP = 平铺），size = 直径（米），life 秒（含散掉的 0.5 秒）；life <= 0 = 一直在，sigil_end(n) 收。
## opts：open（画出来用多久）· spin · veil · thin · power。返回的节点可以每帧挪；meta "power" 改亮度（打雷那下顶一下会自己落回来）
static func sigil(pos: Vector3, normal: Vector3, size: float, life: float, aw: bool, opts := {}) -> Variant:
	if not ready():
		return null
	var m := Nvc.mat(SH_SIGIL, {"seed": randf(), "spin": float(opts.get("spin", 1.0)), "veil": float(opts.get("veil", 0.25)), "thin": float(opts.get("thin", 1.0)), "open": 0.0}, pal(aw))
	m.render_priority = int(opts.get("prio", 0))
	var open := maxf(float(opts.get("open", 0.35)), 0.02)
	var base := float(opts.get("power", 1.0))
	var fo := float(opts.get("fade", 0.45))
	var st := {"end": -1.0}
	var n: Node3D = Nvc.run(-1.0, func(nd: Node3D, t: float, dt: float) -> void:
		if float(st["end"]) < 0.0 and (nd.has_meta("end") or (life > 0.0 and t >= life - fo)):
			st["end"] = t
		var fk := clampf((t - float(st["end"])) / fo, 0.0, 1.0) if float(st["end"]) >= 0.0 else 0.0
		if fk >= 1.0:
			nd.queue_free()
			return
		var pw := float(nd.get_meta("power", base))
		pw = lerpf(pw, base, clampf(dt * 7.0, 0.0, 1.0))
		nd.set_meta("power", pw)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", 1.0 - pow(1.0 - clampf(t / open, 0.0, 1.0), 2.0))
		m.set_shader_parameter("fade", fk)
		m.set_shader_parameter("power", pw))
	n.set_meta("power", base + 1.6)
	var mi := Nvc.mesh_node(Nvc.quad(), m, n, size)
	mi.scale = Vector3.ONE * size
	_aimed(n, pos, normal)
	return n


static func sigil_flash(n: Variant, power := 2.6) -> void:
	if is_instance_valid(n):
		(n as Node).set_meta("power", power)


static func sigil_end(n: Variant) -> void:
	if is_instance_valid(n):
		(n as Node).set_meta("end", true)


static func sigil_at(n: Variant, pos: Vector3, normal: Vector3) -> void:
	if is_instance_valid(n):
		_aimed(n as Node3D, pos, normal)


## 粗雷柱：a → b，wid = 半宽（米），life 秒；run_t = 从 a 冲到 b 用多久
static func beam(a: Vector3, b: Vector3, wid: float, life: float, aw: bool, run_t := 0.04, helix := 1.0) -> Variant:
	if not ready() or a.distance_squared_to(b) < 0.04:
		return null
	var ln := a.distance_to(b)
	var m := Nvc.mat(SH_BEAM, {"len": ln, "wid": wid, "seed": randf(), "helix": helix}, pal(aw))
	m.render_priority = 3
	var n: Node3D = Nvc.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0))
		m.set_shader_parameter("head", clampf(t / maxf(run_t, 0.001), 0.0, 1.05)))
	_long_aabb(Nvc.mesh_node(Nvc.quad(), m, n, ln), ln, wid * 2.0)
	_aimed(n, a, b - a)
	return n


## 每帧能挪的粗光炮（神罚炮）：beam_at(n, a, b) 摆；life 秒
static func beam_at(n: Variant, a: Vector3, b: Vector3) -> void:
	if is_instance_valid(n) and a.distance_squared_to(b) > 0.04:
		_aimed(n as Node3D, a, b - a)


## 尾流：跟着矛尖走的一条拖尾。调用方每帧 _aimed(n, 矛尖, −飞行方向)；返回 [节点, 材质]
static func tail(len: float, wid: float, aw: bool) -> Array:
	var m := Nvc.mat(SH_BEAM, {"len": len, "wid": wid, "seed": randf(), "helix": 0.9, "taper": 1.0, "hold": 1.0}, pal(aw))
	m.render_priority = 2
	var n := Node3D.new()
	_long_aabb(Nvc.mesh_node(Nvc.quad(), m, n, len), len, wid * 2.0)
	return [n, m]


## 分叉细电 a → b。opts：lw 主干半粗 · wid 折得多远（缺省按长度）· pin
static func arc(a: Vector3, b: Vector3, life: float, aw: bool, opts := {}) -> void:
	if not ready():
		return
	var ln := a.distance_to(b)
	if ln < 0.15 or _arcs >= (int(ARC_MAX / 2.0) if lite() else ARC_MAX):
		return
	var wid := float(opts.get("wid", clampf(ln * 0.16, 0.18, 2.2)))
	var m := Nvc.mat(SH_ARC, {"len": ln, "wid": wid, "lw": float(opts.get("lw", 0.035)), "seed": randf(), "pin": float(opts.get("pin", 1.0))}, pal(aw))
	m.render_priority = 4
	_arcs += 1
	var n: Node3D = Nvc.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)))
	n.tree_exiting.connect(func() -> void: _arcs = maxi(_arcs - 1, 0))
	_long_aabb(Nvc.mesh_node(Nvc.quad(), m, n, ln), ln, wid)
	_aimed(n, a, b - a)


## 羽状雷爆。size = 直径（米）。flat = 平铺在地上（震波）。opts：fan（世界方向 × 偏多少 0~1）· lobes · hole · core · pal · curl
static func bloom(pos: Vector3, size: float, life: float, aw: bool, flat := false, opts := {}) -> void:
	if not ready():
		return
	var pl: Dictionary = opts.get("pal", pal(aw))
	var m := Nvc.mat(SH_BLOOM, {"seed": randf(), "bill": 0.0 if flat else 1.0, "lobes": float(opts.get("lobes", 9.0)), "fan": opts.get("fan", Vector3.ZERO),
			"hole": float(opts.get("hole", 0.0)), "core": float(opts.get("core", 0.0 if flat else 1.0)), "curl": float(opts.get("curl", randf_range(-1.0, 1.0)))}, pl)
	m.render_priority = 1 if flat else 4
	var n: Node3D = Nvc.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var k := clampf(t / life, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("rise", 1.0 - pow(1.0 - clampf(k / 0.34, 0.0, 1.0), 3.0))
		m.set_shader_parameter("fade", clampf((k - 0.26) / 0.74, 0.0, 1.0)), pos + (Vector3.UP * 0.09 if flat else Vector3.ZERO))
	if flat:
		n.scale = Vector3.ONE * size
		Nvc.mesh_node(Nvc.plane(), m, n, size)
	else:
		n.scale = Vector3.ONE * size
		Nvc.mesh_node(Nvc.quad(), m, n, size)


## 招名：一行大字从一侧压进来、停住、散开（3D 公告板，不上屏幕层）
static func title(pos: Vector3, text: String, size: float, life: float, aw: bool) -> void:
	if not ready():
		return
	var pl := pal(aw)
	var lb := Label3D.new()
	lb.text = text
	lb.font = Vk.title()
	lb.font_size = 160
	lb.outline_size = 34
	lb.pixel_size = size / 160.0
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.modulate = Color.WHITE
	lb.outline_modulate = pl["c_body"]
	lb.render_priority = 21
	lb.outline_render_priority = 20
	var n: Node3D = Nvc.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var i := clampf(t / 0.12, 0.0, 1.0)
		var o := clampf((t - life + 0.25) / 0.25, 0.0, 1.0)
		lb.scale = Vector3.ONE * (lerpf(2.1, 1.0, 1.0 - pow(1.0 - i, 3.0)) + 0.05 * t + 0.2 * o)
		lb.modulate.a = i * (1.0 - o)
		lb.outline_modulate.a = i * (1.0 - o), pos)
	n.add_child(lb)


# ================================================================ 常用组合

## 一小撮往外迸的星火（细白划 + 小星）
static func sparks(pos: Vector3, n: int, speed: float, dir := Vector3.ZERO, spread := 2.0, size := 0.09) -> void:
	Nvc.dashes(pos, n, speed, dir, spread, size, 0.34)
	Nvc.stars(pos, 0.5, maxi(int(n / 6.0), 1), size * 3.0, 0.45)


## 从 c 往四周地面窜的细电
static func ground_arcs(c: Vector3, r: float, n: int, life: float, aw: bool, lw := 0.04) -> void:
	var a0 := randf() * TAU
	var m := Nvc.cnt(n)
	for i in m:
		var ang := a0 + TAU * (float(i) + randf_range(-0.3, 0.3)) / float(m)
		var d := Vector3(cos(ang), 0.0, sin(ang))
		arc(c + d * r * 0.08 + Vector3.UP * 0.15, c + d * r * randf_range(0.65, 1.05) + Vector3.UP * randf_range(0.08, 0.35), life * randf_range(0.7, 1.2), aw, {"lw": lw, "pin": 0.0})


## 余电：sec 秒里在 c 周围 r 米隔一阵窜一下，越来越稀
static func linger(c: Vector3, r: float, sec: float, aw: bool) -> void:
	if not ready():
		return
	var st := {"next": 0.1}
	var slow := 2.2 if lite() else 1.0
	Nvc.run(sec, func(_n: Node3D, t: float, _dt: float) -> void:
		if t < float(st["next"]):
			return
		st["next"] = t + randf_range(0.07, 0.15) * (1.0 + 1.6 * t / sec) * slow
		var a1 := randf() * TAU
		var a2 := a1 + randf_range(0.8, 2.4)
		arc(c + Vector3(cos(a1), 0.0, sin(a1)) * r * randf_range(0.1, 0.7) + Vector3.UP * 0.15, c + Vector3(cos(a2), 0.0, sin(a2)) * r * randf_range(0.4, 1.0) + Vector3.UP * randf_range(0.1, 1.1), 0.2, aw, {"lw": 0.026})
		Nvc.motes(c + Vector3(cos(a1), 0.0, sin(a1)) * r * 0.5, 0.6, 1, 0.1))


static func warm_nodes() -> Array:
	var out: Array = []
	for sh: Shader in [SH_SIGIL, SH_BEAM, SH_ARC, SH_BLOOM]:
		var mi := MeshInstance3D.new()
		mi.mesh = Nvc.quad()
		mi.material_override = Nvc.mat(sh, {"len": 1.0, "wid": 0.3, "open": 1.0, "k": 0.3, "rise": 1.0})
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = spear_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(1.0, 0.5, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _spear_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(mmi)
	return out
