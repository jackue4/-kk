extends Node3D
## 二阶段的战场「虚空」和进出它的空间消融（参考图一：天上一道巨大的光环门，两边断裂的黑石柱，脚下一面静水）。导演的子节点。故意不写 class_name。
##
## begin(hub) 从 hub 往外把城市吃掉 → 整个画面都化完的那一帧换场景（swap：藏城市、换碰撞数据、亮天球水面石柱）→ done()；
## leave() 倒着放：城市一圈一圈长回来；drop() 立刻还原（退场 / 换关卡）。
## 消融的面片里画的就是虚空本身（同一套着色器函数），所以换场景那一帧画面没有跳变。

const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const VoidData := preload("res://scripts/sword_god/sg_void_data.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const SH_SKY := preload("res://shaders/sword_god/sg_vsky.gdshader")
const SH_FLOOR := preload("res://shaders/sword_god/sg_vfloor.gdshader")
const SH_MELT := preload("res://shaders/sword_god/sg_melt.gdshader")
const SH_ROCK := preload("res://shaders/sword_god/sg_vrock.gdshader")
const FAR := 4200.0

var level: Node3D
var player: Player
var cam: CameraRig
var boss: Node3D = null
var lite := false
var c := Vector3.ZERO
var dirv := Vector3.FORWARD
var inside := false                     # 已经换成虚空了
var busy := false                       # 正在化
var done := Callable()
var rise := 0.0                         # 石柱升起来多少
var gate_k := 0.0
var mood := 0.0
var mood_to := 0.0
var _vt := 0.0
var _sec := 3.2
var _t := -1.0
var _back := false
var _m_sky: ShaderMaterial
var _m_floor: ShaderMaterial
var _m_melt: ShaderMaterial
var _m_rock: ShaderMaterial
var _all: Array[ShaderMaterial] = []
var _sky: MeshInstance3D
var _water: MeshInstance3D
var _quad: MeshInstance3D
var _rocks: Array[MultiMeshInstance3D] = []
var _hid: Array[Node3D] = []
var _data0: RefCounted = null
var _dk0: Variant = null
var _bg0 := 0
var _lines0 := 0.7
var _far0 := 6000.0


func setup(lv: Node3D, p: Player, cm: CameraRig, center: Vector3, d: Vector3, is_lite: bool) -> void:
	level = lv
	player = p
	cam = cm
	c = center
	dirv = d
	lite = is_lite
	var gate := (d + Vector3.UP * 0.05).normalized()      # 门落在地平线上（参考图：光的隧道尽头）
	_m_sky = _mk(SH_SKY, gate)
	_m_floor = _mk(SH_FLOOR, gate)
	_m_melt = _mk(SH_MELT, gate)
	_m_melt.render_priority = -92
	_m_rock = ShaderMaterial.new()
	_m_rock.shader = SH_ROCK
	_m_rock.set_shader_parameter("nz_b", Nv.NZ_B)
	_m_rock.set_shader_parameter("gate", gate)
	_all.append(_m_rock)
	_m_rock.set_shader_parameter("srgb_out", RenderingServer.get_current_rendering_method() == "gl_compatibility")
	var sp := SphereMesh.new()
	sp.radius = 2600.0
	sp.height = 5200.0
	sp.radial_segments = 32
	sp.rings = 16
	_sky = _mi(sp, _m_sky)
	var pl := PlaneMesh.new()
	pl.size = Vector2(5000.0, 5000.0)
	_water = _mi(pl, _m_floor)
	_water.global_position = c
	_build_rocks()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = _m_melt
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0
	_quad.visible = false
	cam.cam.add_child(_quad)
	_quad.position = Vector3(0.0, 0.0, -1.0)
	_show_void(false)


func _mk(sh: Shader, gate: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", Nv.NZ_A)
	m.set_shader_parameter("nz_b", Nv.NZ_B)
	m.set_shader_parameter("gate", gate)
	m.set_shader_parameter("lite", lite)
	m.set_shader_parameter("srgb_out", RenderingServer.get_current_rendering_method() == "gl_compatibility")
	m.set_shader_parameter("floor_y", c.y)
	_all.append(m)
	return m


func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	return mi


## 一截粗糙的石头：n 棱柱，越往上越收，断口参差；平面着色
static func _chunk(n: int, rings: int, taper: float, rough: float, jag: float, seed_: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pts: Array = []
	for r in rings + 1:
		var row: Array[Vector3] = []
		var v := float(r) / float(rings)
		for i in n:
			var a := TAU * (float(i) + 0.5) / float(n)
			var rad := 0.5 * lerpf(1.0, taper, v) * rng.randf_range(1.0 - rough, 1.0 + rough * 0.4)
			var y := v
			if r == rings:
				y -= rng.randf() * jag
			elif r > 0:
				y += rng.randf_range(-0.2, 0.2) / float(rings)
			row.append(Vector3(cos(a) * rad, y, sin(a) * rad))
		pts.append(row)
	var tri: Array[Vector3] = []
	for r in rings:
		for i in n:
			var j := (i + 1) % n
			tri.append_array([pts[r][i], pts[r][j], pts[r + 1][j], pts[r][i], pts[r + 1][j], pts[r + 1][i]])
	var top := Vector3(0.0, 1.0 - jag * 0.8, 0.0)
	var bot := Vector3.ZERO
	for i in n:
		var j := (i + 1) % n
		tri.append_array([pts[rings][i], pts[rings][j], top, pts[0][j], pts[0][i], bot])
	return _flat_mesh(tri)


## 一根巨肋：半圈弯上去，越到尖越细
static func _rib() -> ArrayMesh:
	var seg := 12
	var n := 6
	var rows: Array = []
	for s in seg + 1:
		var u := float(s) / float(seg)
		var a := u * 2.5
		var p := Vector3(0.5 - 0.5 * cos(a), sin(a * 0.72) * 1.0, 0.0)
		var tg := Vector3(0.5 * sin(a), 0.72 * cos(a * 0.72), 0.0).normalized()
		var nx := tg.cross(Vector3.BACK).normalized()
		var w := 0.052 * pow(1.0 - u, 0.6) + 0.004 + 0.012 * sin(u * 19.0) * (1.0 - u)
		var row: Array[Vector3] = []
		for i in n:
			var b := TAU * float(i) / float(n)
			row.append(p + (nx * cos(b) * 1.3 + Vector3.BACK * sin(b)) * w)
		rows.append(row)
	var tri: Array[Vector3] = []
	for s in seg:
		for i in n:
			var j := (i + 1) % n
			tri.append_array([rows[s][i], rows[s + 1][j], rows[s][j], rows[s][i], rows[s + 1][i], rows[s + 1][j]])
	return _flat_mesh(tri)


static func _flat_mesh(tri: Array[Vector3]) -> ArrayMesh:
	var mid := Vector3.ZERO
	for p in tri:
		mid += p
	mid /= float(tri.size())
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for i in range(0, tri.size(), 3):
		var a := tri[i]
		var b := tri[i + 1]
		var d := tri[i + 2]
		var nn := (d - a).cross(b - a)
		if nn.length_squared() < 1e-12:
			continue
		vs.append_array(PackedVector3Array([a, b, d]))
		nn = nn.normalized()
		ns.append_array(PackedVector3Array([nn, nn, nn]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var side := dirv.cross(Vector3.UP).normalized()
	var sets: Array = [[], [], []]
	# 两排又高又细的断塔夹着通往光门的路：越远越高，微微往外歪；塔顶断开、碎块一团团绕着塔顶漂（参考图）
	for sd: float in [-1.0, 1.0]:
		for i in 6:
			var f := 30.0 + float(i) * 105.0 + rng.randf_range(-18.0, 18.0)
			var l := (175.0 + float(i) * 26.0 + rng.randf_range(-12.0, 20.0)) * sd
			var h := rng.randf_range(110.0, 160.0) + float(i) * 26.0
			var w := rng.randf_range(9.0, 13.0) + float(i) * 1.0
			var tl := rng.randf_range(0.02, 0.12) * sd
			var p := c + dirv * f + side * l
			var bs := Basis(dirv, -tl) * Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
			_put_rock(sets[0], p - Vector3.UP * 4.0, Vector3(w, h, w * 0.75), bs, 0.0, 0.1 + 0.07 * float(i), rng)
			var top := p + (bs * Vector3.UP) * h
			if rng.randf() < 0.55:          # 断开飘在上面的那一截
				_put_rock(sets[0], top + Vector3.UP * rng.randf_range(5.0, 12.0), Vector3(w * 0.9, h * rng.randf_range(0.12, 0.25), w * 0.7), bs * Basis(dirv, rng.randf_range(-0.25, 0.25)), 1.0, 0.2 + 0.07 * float(i), rng)
			for k in (5 if lite else 11):     # 塔顶一团碎块
				var o := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 0.35), rng.randf_range(-1.0, 1.0)) * Vector3(w * 2.6, h * 0.45, w * 2.6)
				var sz := rng.randf_range(1.2, 4.5) * (1.0 + float(i) * 0.12)
				var b := Basis(Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized(), rng.randf() * TAU)
				_put_rock(sets[1], top + o, Vector3(sz, sz * rng.randf_range(0.6, 1.4), sz), b, rng.randf_range(0.4, 1.0), 0.25 + 0.07 * float(i), rng)
	# 四周散着的残柱（光门那一侧留空，远景要干净）
	for i in (12 if lite else 22):
		var a := rng.randf() * TAU
		var dd := Vector3(cos(a), 0.0, sin(a))
		if dd.dot(dirv) > 0.80:
			continue
		var r := rng.randf_range(230.0, 780.0)
		var h := rng.randf_range(20.0, 100.0)
		_put_rock(sets[0], c + dd * r - Vector3.UP * 3.0, Vector3(h * rng.randf_range(0.12, 0.22), h, h * rng.randf_range(0.12, 0.22)), Basis(Vector3(cos(a * 3.0), 0.0, sin(a * 3.0)), rng.randf_range(0.0, 0.45)), 0.0, rng.randf(), rng)
	# 浮石：只在两侧和身后，光门前面那一大片不放
	for i in (40 if lite else 80):
		var a := rng.randf() * TAU
		var dd := Vector3(cos(a), 0.0, sin(a))
		if dd.dot(dirv) > 0.55:
			continue
		var r := 175.0 + 520.0 * pow(rng.randf(), 1.4)
		var sz := rng.randf_range(2.0, 8.0) * (1.0 + r / 300.0)
		var b := Basis(Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized(), rng.randf() * TAU)
		_put_rock(sets[1], c + dd * r + Vector3.UP * rng.randf_range(10.0, 150.0), Vector3(sz, sz * rng.randf_range(0.6, 1.5), sz), b, rng.randf_range(0.4, 1.0), rng.randf(), rng)
	# 巨兽的肋骨：半沉在水里
	for k in 2:
		var o := c + dirv * (120.0 if k == 0 else -250.0) + side * (-330.0 if k == 0 else 190.0)      # 前面那副挪到路外侧，别挡光门
		var ax := (dirv * 0.8 + side * (0.5 if k == 0 else -0.7)).normalized()
		for i in 7:
			var h := 80.0 * (1.0 - absf(float(i) - 3.0) * 0.11)
			for s: float in [-1.0, 1.0]:
				var x := ax.cross(Vector3.UP).normalized() * s
				_put_rock(sets[2], o + ax * (float(i) * 24.0 - 72.0) - x * 44.0 - Vector3.UP * 5.0, Vector3(80.0, h, 80.0), Basis(x, Vector3.UP, x.cross(Vector3.UP)), 0.0, 0.3 + 0.08 * float(i), rng)
	var meshes: Array = [_chunk(4, 7, 0.86, 0.07, 0.28, 11), _chunk(5, 2, 0.45, 0.35, 0.40, 23), _rib()]      # 塔：四棱、细高、断口参差
	for k in 3:
		var l: Array = sets[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = meshes[k]
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i][0])
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, l[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _m_rock
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(c - Vector3(1500, 400, 1500), Vector3(3000, 1200, 3000))
		add_child(mi)
		_rocks.append(mi)


func _put_rock(l: Array, p: Vector3, sz: Vector3, b: Basis, drift: float, order: float, rng: RandomNumberGenerator) -> void:
	l.append([Transform3D(b.scaled_local(sz), p), Color(rng.randf(), drift, clampf(order, 0.0, 1.0), rng.randf_range(0.3, 1.0) if rng.randf() < 0.6 else 0.0)])


func _show_void(on: bool) -> void:
	_sky.visible = on
	_water.visible = on
	for r in _rocks:
		r.visible = on


# ====================================================================
# 进 / 出
# ====================================================================

func begin(hub: Vector3, sec := 3.2) -> void:
	if inside or busy:
		return
	_m_melt.set_shader_parameter("hub", hub)
	_back = false
	busy = true
	_sec = sec
	_t = 0.0
	gate_k = 0.25
	rise = 0.0
	mood = 0.0
	_quad.visible = true


func leave(hub: Vector3, sec := 3.4) -> void:
	if not inside:
		return
	_m_melt.set_shader_parameter("hub", hub)
	_back = true
	busy = true
	_sec = sec
	_t = 0.0
	_quad.visible = true
	_m_melt.set_shader_parameter("front", FAR)
	_restore()


func drop() -> void:
	busy = false
	_t = -1.0
	if is_instance_valid(_quad):
		_quad.visible = false
	if inside:
		_restore()


func _exit_tree() -> void:
	drop()
	if is_instance_valid(_quad):
		_quad.queue_free()


## 兼容档在虚空里：把屏幕扭曲面片都收掉（谁放的都算，Boss 套件落地也会放）
func _unwarp() -> void:
	if not SgFx.no_warp or SgFx.Vfx0.root == null:
		return
	for n in SgFx.Vfx0.root.get_children():
		var mi := n as MeshInstance3D
		var sm := mi.material_override as ShaderMaterial if mi != null else null
		if sm != null and sm.shader != null and sm.shader.resource_path.ends_with("aura_warp.gdshader"):
			mi.queue_free()


func swap() -> void:
	if inside:
		return
	inside = true
	SgFx.no_warp = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_unwarp()
	_data0 = level.get("data")
	_dk0 = level.get("dk")
	var d: RefCounted = VoidData.new()
	d.call("copy_from", _data0)
	d.set("y0", c.y)
	d.set("c0", Vector2(c.x, c.z))
	level.set("data", d)
	level.set("dk", null)
	_hid.clear()
	for n: Node in level.get_children():
		var v := n as Node3D
		if v == null or not v.visible or v is Light3D or v.has_meta("sg_keep") or v == level.get("_floor") or v.is_ancestor_of(self):
			continue
		_hid.append(v)
		v.visible = false
	# 正倒着的楼（拆楼那边自己挂的节点）：换走以后它不再走动画，会定格在半空，一起藏起来
	if _dk0 != null:
		for f: Variant in _dk0.get("_falls"):
			if f is Dictionary:
				for x: Variant in (f as Dictionary).values():
					if x is Node3D and (x as Node3D).visible:
						_hid.append(x)
						(x as Node3D).visible = false
	var env: Environment = level.get("env")
	_bg0 = env.background_mode
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.06, 0.22)
	_lines0 = float(level.get("scene_lines"))
	level.set("scene_lines", 0.0)
	_show_void(true)
	# 人站得太偏的拉回水面上
	if player != null:
		var v2 := player.global_position - c
		v2.y = 0.0
		if v2.length() > 90.0:
			var p := c + v2.normalized() * 60.0
			player.global_position = Vector3(p.x, maxf(player.global_position.y, c.y + 0.05), p.z)
		elif player.global_position.y < c.y:
			player.global_position.y = c.y + 0.05
		level.set("_last_phys", Vector2(INF, 0))


func _restore() -> void:
	inside = false
	SgFx.no_warp = false
	if not is_instance_valid(level):
		return
	level.set("data", _data0)
	level.set("dk", _dk0)
	for v in _hid:
		if is_instance_valid(v):
			v.visible = true
	_hid.clear()
	var env: Environment = level.get("env")
	if env != null:
		env.background_mode = _bg0 as Environment.BGMode
	level.set("scene_lines", _lines0)
	level.set("_last_phys", Vector2(INF, 0))
	_show_void(false)
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		var p := player.global_position
		player.global_position.y = maxf(p.y, float(level.call("floor_at", p.x, p.z, p.y + 2.0)) + 0.05)


func tick(dt: float) -> void:
	_vt += dt
	if busy:
		_t += dt
		var u := clampf(_t / _sec, 0.0, 1.0)
		if _back:
			u = 1.0 - u
		# 先慢慢啃，后面一口吞掉：半径按指数长
		var fr := 3.0 * (pow(FAR / 3.0, u) - 1.0) + 2.0 * u
		_m_melt.set_shader_parameter("front", fr)
		_m_melt.set_shader_parameter("keep_a", _feet(player, 1.5))
		_m_melt.set_shader_parameter("keep_b", _feet(boss, 3.6))
		if _t >= _sec:
			busy = false
			_quad.visible = false
			if not _back:
				swap()
			if done.is_valid():
				done.call()
	if inside or busy:
		mood = move_toward(mood, mood_to, dt * 0.45)
		gate_k = move_toward(gate_k, 1.0 if inside else 0.25, dt * 0.9)
		if inside:
			rise = move_toward(rise, 1.0, dt / 3.0)
			_unwarp()
			_sky.global_position = cam.cam.global_position
			_m_floor.set_shader_parameter("who_a", _who(player, 1.0))
			_m_floor.set_shader_parameter("who_b", _who(boss, 1.6))
		for m in _all:
			m.set_shader_parameter("vt", _vt)
			m.set_shader_parameter("mood", mood)
		for m: ShaderMaterial in [_m_sky, _m_floor, _m_melt]:
			m.set_shader_parameter("gate_k", gate_k)
		_m_rock.set_shader_parameter("rise", rise)
		_m_rock.set_shader_parameter("floor_y", c.y)


func _feet(n: Node3D, r: float) -> Vector4:
	if n == null or not is_instance_valid(n):
		return Vector4.ZERO
	var p := n.global_position
	return Vector4(p.x, p.y, p.z, r)


func _who(n: Node3D, k: float) -> Vector4:
	if n == null or not is_instance_valid(n):
		return Vector4.ZERO
	var p := n.global_position
	return Vector4(p.x, p.y, p.z, k * clampf(1.0 - (p.y - c.y) / 9.0, 0.0, 1.0))
