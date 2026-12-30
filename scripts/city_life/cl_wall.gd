extends Node3D
## 涩谷城市生活（CL-03）· 房子也变网点：楼、分区的店、海边民居、站台、高架、列车、大招牌挡在镜头和主角之间时，变成看得穿的小圆点。
## 负责人 12-17：「网点半透的效果，也要用在房子等 mesh 上」。
## - 镜头不再被楼顶着往前收（山体、隧道、瓦砾堆还收）：退到楼里或楼后面，挡着的楼整栋变网点，主角一直看得清。
## - 看穿版着色器是运行时从现成的那份拼出来的（_variant）：原着色器文件不动，别人改了画法自动跟上。只有挡住时才把附近那几块网格换成看穿版，
##   松开就换回去，所以平时不多花（原来的着色器照旧不带 discard）。
## 由 cl_see.gd 每帧最后叫 tick()。故意不写 class_name。

const INC := "#include \"res://shaders/city_life/cl_wall.gdshaderinc\""
const IDS := 6
const HOLD := 0.22                 # 最后一次挡到以后再留这么久，走过窗缝不闪
const STEP := 0.45                 # 沿视线多少米查一次
const CELL := 64.0
## 哪些着色器的东西会变（没有文件的是 city_cel 那份合并的：高架、路灯、屋顶设备）
# 涩谷楼体程序已随地图包移动。靠文件名识别，避免看穿效果漏掉分包后的完整楼和受损楼。
const WANT: Array[String] = ["city_bldg.gdshader", "city_bldg_dk.gdshader", "city_dk.gdshader",
	"city_board.gdshader", "ce_surf.gdshader", "co_surf.gdshader", "mc_surf.gdshader",
	"hr_bldg.gdshader", "hr_bldg_solid.gdshader", "hr_bldg_dk.gdshader"]
const Cel := preload("res://scripts/city/city_cel.gd")
const CityLite := preload("res://scripts/city/city_lite.gd")
const PcKeep := preload("res://scripts/pc/pc_keep.gd")

var life: Node3D
var level: Node3D
var world: Object
var data: Object
var on := true
var zone := 0.0                    # 没有楼号的东西变几成
var ids := {}                      # 楼号 → 几成
var active := {}                   # 换上看穿版的网格 → [原来的覆盖材质, 看穿版]
var bad := PackedStringArray()     # 没拼成的着色器（自检用）
var kinds := 0
var _last := {}                    # 楼号 → 最后一次挡到的时刻（-1 = 任何东西）
var _cells := {}                   # 64 米一格 → [[网格, 包围盒], …]
var _wide: Array = []              # 跨好几格的
var _move: Array = []              # 会动的（列车）：[网格, 自己坐标里的盒子]
var _var := {}                     # 原着色器 → 看穿版（null = 拼不成）
var _mats := {}                    # 原材质 → 看穿版材质
var _t := 0.0
var _tick := 0
var _pc := false
var _warm: Array = []              # 正在预画的：[节点, 画到第几帧]
var _todo: Array = []
var _seen := {}
var _roots := {}
var _first := {}                   # 还没预画的着色器 → 用它的一块网格
var index_ms := 0.0
var _dk: Node
var _names := {}                   # 着色器 → 它的参数名
# 视线走线用。4 米格 → 格里静止的东西最高到哪（world._cell_top，有高架、街区的格子是 INF），比它高的点不用再问
var _tops := {}
var _tops_from: Array = []
var _plain := false                # 这一刻能不能用 _tops：附近有列车、世界还没建齐就老实逐点问
var _live := false                 # 联机：瓦砾按 4 米格给
var _heaps := {}
var _piled := false                # 单机：有过瓦砾，逐点查
var _close_move: Array = []        # 主角跟前的列车：[位置, 逆变换, 盒子]
var _lap := 0                      # 边上四条线查到第几条


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	world = level.get("world")
	data = level.get("data")
	name = "Wall"
	on = not OS.get_cmdline_user_args().has("--city-wall-see=off")
	_pc = not bool(l.get("mobile"))


# ---------- 看穿版着色器 ----------

func _variant(sh: Shader) -> Shader:
	if _var.has(sh):
		return _var[sh]
	var code := sh.code
	if not code.contains("void fragment()"):      # 只有几行 #define + #include 的（DK 那两份）：把里面的摊开
		for ln: String in code.split("\n"):
			if ln.begins_with("#include"):
				var inc := load(ln.get_slice("\"", 1)) as ShaderInclude
				if inc != null and inc.code.contains("void fragment()"):
					code = code.replace(ln, inc.code)
	var out: Shader = null
	var body := weave(code)
	if body != "":
		out = Shader.new()
		out.code = body
	else:
		bad.append(sh.resource_path)
		push_warning("[city-wall] 这份着色器拼不出看穿版：" + sh.resource_path)
	_var[sh] = out
	return out


## 把网点那几句拼进一份着色器源码；认不出结构返回空串
static func weave(code: String) -> String:
	var rt := RegEx.create_from_string("(?m)^shader_type spatial;")
	var rm := RegEx.create_from_string("(?m)^render_mode[^;]*;")
	if rt.search(code) == null:
		return ""
	var modes := rm.search_all(code)
	for i in range(modes.size() - 1, -1, -1):
		var m := modes[i]
		var s := m.get_string().replace("cull_back", "cull_disabled")
		if not s.contains("cull_"):
			s = s.replace(";", ", cull_disabled;")
		code = code.substr(0, m.get_start()) + s + code.substr(m.get_end())
	var head := rt.search(code)
	code = code.substr(0, head.get_end()) + ("" if not modes.is_empty() else "\nrender_mode cull_disabled;") + "\n" + INC + "\n" + code.substr(head.get_end())
	var f := code.find("void fragment()")
	var a := code.find("{", f)
	if f < 0 or a < 0:
		return ""
	var b := _close_of(code, a)
	if b < 0:
		return ""
	var id := "-1"
	if RegEx.create_from_string("(?m)^#define DK_QUAD").search(code) != null:
		id = "dk_bid_at(dk_wp - dk_n * 0.5)"
	elif code.contains("varying flat int v_id"):
		id = "v_id"
	var cut := "\n\tfloat clw_k = IN_SHADOW_PASS ? 0.0 : clw_see(%s, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD, FRONT_FACING, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);\n" % id \
		+ "\tif (!IN_SHADOW_PASS && clw_cut(clw_k, FRAGCOORD.xy, VIEWPORT_SIZE.y, FRONT_FACING)) { discard; }\n"
	var tint := "\n\tclw_k = min(clw_k, 1.0);\n\tALBEDO = mix(ALBEDO, clw_t, 0.62 * clw_k);\n\tEMISSION += ALBEDO * 0.35 * clw_k;\n"
	return code.substr(0, a + 1) + cut + code.substr(a + 1, b - a - 1) + tint + code.substr(b)


## 和 a 处的左大括号配对的右大括号（注释里的不算）
static func _close_of(s: String, a: int) -> int:
	var deep := 0
	var i := a
	while i < s.length():
		var c := s[i]
		if c == "/" and i + 1 < s.length() and s[i + 1] == "/":
			i = s.find("\n", i)
			if i < 0:
				return -1
		elif c == "/" and i + 1 < s.length() and s[i + 1] == "*":
			i = s.find("*/", i)
			if i < 0:
				return -1
			i += 1
		elif c == "{":
			deep += 1
		elif c == "}":
			deep -= 1
			if deep == 0:
				return i
		i += 1
	return -1


func _see_mat(base: ShaderMaterial) -> ShaderMaterial:
	if _mats.has(base):
		return _mats[base]
	var v := _variant(base.shader)
	var m: ShaderMaterial = null
	if v != null:
		m = ShaderMaterial.new()
		m.shader = v
		m.render_priority = base.render_priority
		if bool(life.get("compat")):
			m.set_shader_parameter("clw_t", Vector3(0.70, 0.97, 0.95))
		_copy(base, m)
	_mats[base] = m
	return m


## 氛围、入夜、破坏进度都是往原材质里灌的：换上的时候和用着的时候照抄过来
func _copy(a: ShaderMaterial, b: ShaderMaterial) -> void:
	# 参数名单每问一次引擎要现建上百个字典，记住；值没变的不重写（数组可能被原地改过，照写）
	var names: Variant = _names.get(a.shader)
	if names == null:
		names = []
		for u: Dictionary in a.shader.get_shader_uniform_list():
			(names as Array).append(StringName(str(u["name"])))
		_names[a.shader] = names
	for nm: StringName in names:
		var v: Variant = a.get_shader_parameter(nm)
		if v != null and (typeof(v) >= TYPE_DICTIONARY or not is_same(v, b.get_shader_parameter(nm))):
			b.set_shader_parameter(nm, v)


# ---------- 有哪些东西会挡 ----------

static func _mat_of(g: GeometryInstance3D) -> ShaderMaterial:
	if g.material_override != null:
		return g.material_override as ShaderMaterial
	var me: Mesh = null
	if g is MeshInstance3D:
		me = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		me = (g as MultiMeshInstance3D).multimesh.mesh
	return me.surface_get_material(0) as ShaderMaterial if me != null and me.get_surface_count() > 0 else null


static func _wants(m: ShaderMaterial) -> bool:
	return m != null and m.shader != null and (WANT.has(CityLite.file_of(m.shader)) or m.shader.has_meta("unified"))


## 一边载入一边登记，每帧最多 2 毫秒；哪一摊后来又长出新的（街区、分区分帧建），接着登记
func _index() -> void:
	var t0 := Time.get_ticks_usec()
	if _tick % 30 == 1:
		_dk = level.get("dk") as Node
		for nm: String in ["world", "coast_view", "machi_view", "ext"]:
			var n := level.get(nm) as Node
			if n != null and is_instance_valid(n) and int(_roots.get(n, 0)) != n.get_child_count():
				_roots[n] = n.get_child_count()
				_todo.append(n)
	while not _todo.is_empty():
		var n: Variant = _todo.pop_back()
		if is_instance_valid(n) and n != life and n != _dk:
			for c: Node in (n as Node).get_children():
				if not _seen.has(c):
					_seen[c] = true
					_todo.append(c)
			if n is GeometryInstance3D:
				_enlist(n)
		if Time.get_ticks_usec() - t0 > 2000:
			break
	if _tick % 3 == 0 and not _first.is_empty():
		_warm_one()
	index_ms += float(Time.get_ticks_usec() - t0) / 1000.0


func _enlist(g: GeometryInstance3D) -> void:
	var m := _mat_of(g)
	if not _wants(m):
		return
	kinds += 1
	if not _var.has(m.shader) and not _first.has(m.shader):
		_first[m.shader] = g
	var up: Node = g
	for _i in 3:
		up = up.get_parent()
		if up == null:
			break
		if up.name == &"Trains":
			_move.append([g, g.get_aabb()])
			return
	var box := g.global_transform * (g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb())
	if maxf(box.size.x, box.size.z) > 300.0:
		_wide.append([g, box])
		return
	for j in range(int(floorf(box.position.z / CELL)), int(floorf(box.end.z / CELL)) + 1):
		for i in range(int(floorf(box.position.x / CELL)), int(floorf(box.end.x / CELL)) + 1):
			var c := Vector2i(i, j)
			if not _cells.has(c):
				_cells[c] = []
			(_cells[c] as Array).append([g, box])


## 每种看穿版先在镜头前画一下（缩到看不见），编译的那一顿放在进图里；一次一种
func _warm_one() -> void:
	var sh: Shader = _first.keys()[0]
	var g: Variant = _first[sh]
	_first.erase(sh)
	if not is_instance_valid(g):
		return
	_show(g, _see_mat(_mat_of(g)))
	# 路口精品楼打坏以后换的是另一份，头一次挡住镜头要现拼现编，停四五十毫秒。手机上不多编这一份
	var hv: Variant = level.get("hero_view")
	if is_instance_valid(hv) and sh.resource_path.get_file().begins_with("hr_bldg") and PcKeep.on():
		var hm := (hv as Object).get("mat_dk") as ShaderMaterial
		if hm != null and not _mats.has(hm):
			_show(g, _see_mat(hm))
	var dkc: Variant = level.get("dk_city")
	if _dk == null or dkc == null or sh.resource_path.get_file() != WANT[0]:
		return
	var md := (dkc as Object).get("mat_dk") as ShaderMaterial      # 打坏的楼：剩下的墙、体素块各一份
	if md != null:
		_show(g, _see_mat(md))
	var qs: Variant = _dk.get("quad_shader")
	if qs is Shader:
		var v := _variant(qs)
		if v != null:
			var qm := ShaderMaterial.new()
			qm.shader = v
			var q := MultiMeshInstance3D.new()
			q.multimesh = MultiMesh.new()
			q.multimesh.transform_format = MultiMesh.TRANSFORM_2D
			q.multimesh.mesh = QuadMesh.new()
			q.multimesh.instance_count = 1
			_show(q, qm)
			q.free()


func _show(src: GeometryInstance3D, m: ShaderMaterial) -> void:
	var c3 := get_viewport().get_camera_3d()
	if m == null or c3 == null:
		return
	var g: GeometryInstance3D
	if src is MultiMeshInstance3D:
		g = MultiMeshInstance3D.new()
		(g as MultiMeshInstance3D).multimesh = (src as MultiMeshInstance3D).multimesh
	else:
		g = MeshInstance3D.new()
		(g as MeshInstance3D).mesh = (src as MeshInstance3D).mesh
	g.material_override = m
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.extra_cull_margin = 16000.0
	add_child(g)
	g.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.0e-5), c3.global_position - c3.global_basis.z * 5.0)
	_warm.append([g, _tick + 3])


# ---------- 镜头 ----------

## 镜头往前收只认地形、瓦砾堆和隧道上面的山：楼不收了，改成看穿
func _cam_h(x: float, z: float) -> float:
	var h := maxf(float(data.call("height", x, z)), float(world.call("rubble_at", x, z)))
	var co: Object = world.get("coast")
	if co != null and bool(co.call("outside", x, z)):
		var l: Vector2 = co.call("_lid", x, z)
		var pl: Node3D = level.get("player")
		if l.y < pl.global_position.y + 2.2:
			h = maxf(h, l.x)
	return h


func _take_cam() -> void:
	var rig: Object = level.get("cam")
	if rig != null and rig.get("occl_fn") == Callable(level, "_cam_occl"):
		rig.set("occl_fn", _cam_h)


# ---------- 每帧 ----------

## 沿一条线查：碰到的楼号记下来
func _ray(a: Vector3, b: Vector3, stop: float) -> void:
	var d := b - a
	var ln := d.length()
	var u := d / maxf(ln, 0.01)
	var s := 0.0
	var at := Vector2i(1 << 30, 0)
	var top := INF
	while s < ln - stop:
		var p := a + u * s
		s += STEP
		if _plain:
			var c := Vector2i(floori(p.x * 0.25), floori(p.z * 0.25))
			if c != at:
				at = c
				top = _top(c)
		var bx := false
		if p.y <= top or (_piled and p.y < float(world.call("rubble_at", p.x, p.z))):
			bx = bool(world.call("solid_box_at", p))
			if bx:
				var i := int(data.call("bid_at", p.x, p.z))
				if i > 0:
					_last[i] = _t
		if not bx:
			for e: Array in _close_move:
				if (e[0] as Vector3).distance_squared_to(p) < 220.0 and (e[2] as AABB).has_point((e[1] as Transform3D) * p):
					bx = true
					break
		if bx:
			_last[-1] = _t


func _top(c: Vector2i) -> float:
	var h: Variant = _tops.get(c)
	if h == null:
		h = float(world.call("_cell_top", c))
		_tops[c] = h
	return maxf(h, float(_heaps.get(c, -1000.0))) if _live else float(h)


## 走线之前叫一次。返回真 = 镜头和主角中间这一带全是空地，几条线都不用走
func _clear(cam: Vector3, chest: Vector3) -> bool:
	_close_move.clear()
	var far := cam.distance_to(chest) + 16.0
	for e: Array in _move:
		var g: GeometryInstance3D = e[0]
		var o := g.global_position
		if o.distance_squared_to(chest) < far * far:
			_close_move.append([o, g.global_transform.affine_inverse(), e[1]])
	var lo := cam.min(chest) - Vector3(0.7, 0.0, 0.7)
	var hi := cam.max(chest) + Vector3(0.7, 0.0, 0.7)
	var co: Variant = world.get("coast")
	_plain = co != null and float(data.get("period")) <= 0.0 and world.has_method("_cell_top") and not bool((co as Object).call("dyn_over", lo.x, lo.z, hi.x, hi.z))
	_live = world.get("_room_live") == true
	_piled = false
	if not _plain:
		return false
	# 这几摊是进图途中陆续挂上的，换了就重记
	var from: Array = [world.get("machi"), world.get("up_sites"), co, (co as Object).get("fair"), (co as Object).get("plaza"), (co as Object).get("harbor"), (co as Object).get("concourse")]
	if from != _tops_from or _tops.size() > 1024:
		_tops_from = from
		_tops.clear()
	if _live:
		_heaps = world.get("_room_rubble")
	else:
		_piled = world.get("_rb_sparse") != true or not (world.get("_rb_pool") as PackedFloat32Array).is_empty()
	if _piled or not _close_move.is_empty():
		return false
	var low := minf(cam.y - 0.3, chest.y - 0.55)
	for j in range(floori(lo.z * 0.25), floori(hi.z * 0.25) + 1):
		for i in range(floori(lo.x * 0.25), floori(hi.x * 0.25) + 1):
			if low <= _top(Vector2i(i, j)):
				return false
	return true


## 边上四条线里的第 k 条
func _side(k: int, cam: Vector3, chest: Vector3, r: Vector3) -> void:
	match k & 3:
		0: _ray(cam + r * 0.6, chest + r * 0.25, 0.9)
		1: _ray(cam - r * 0.6, chest - r * 0.25, 0.9)
		2: _ray(cam + Vector3(0, 0.5, 0), chest + Vector3(0, 0.75, 0), 0.5)
		3: _ray(cam - Vector3(0, 0.3, 0), chest - Vector3(0, 0.55, 0), 0.6)


func tick(ok: bool, cam: Vector3, chest: Vector3, dt: float) -> void:
	_tick += 1
	_t += dt
	if not on:
		return
	_index()
	if not _warm.is_empty() and _tick > int((_warm[0] as Array)[1]):
		((_warm.pop_front() as Array)[0] as Node).queue_free()
	_take_cam()
	if ok and not _clear(cam, chest):
		var r := (chest - cam).cross(Vector3.UP).normalized()
		# PF-185 电脑端帧率够高时，正中那条和边上几条轮着查：最久八帧查一遍，仍短于 HOLD，不会闪；一帧省 0.3 毫秒
		if not _pc or dt >= 0.022 or _tick % 2 == 0:
			_ray(cam, chest, 0.35)
		if not _pc or dt >= 0.022 or _tick % 2 != 0:
			_side(_lap, cam, chest, r)
			_lap += 1
			# 手机帧长时隔帧查，一次查两条，四条轮一遍仍短于 HOLD
			if not _pc and dt > 0.045:
				_side(_lap, cam, chest, r)
				_lap += 1
	zone = _go(zone, -1, dt)
	for i: int in _last:
		if i > 0 and not ids.has(i):
			ids[i] = 0.0
	for i: int in ids.keys():
		ids[i] = _go(ids[i], i, dt)
		if float(ids[i]) <= 0.0:
			ids.erase(i)
			_last.erase(i)
	if zone <= 0.0 and ids.is_empty():
		if not active.is_empty():
			_drop(active.keys())
		return
	if _tick % 5 == 0 or active.is_empty():
		_pick(cam, chest)
	_feed(chest)


func _go(k: float, i: int, dt: float) -> float:
	var hit := _last.has(i) and _t - float(_last[i]) < HOLD
	return move_toward(k, 1.0 if hit else 0.0, dt * (7.0 if hit else 4.0))


## 镜头和主角中间这一带有哪几块网格：换上看穿版；出了范围的换回去
func _pick(cam: Vector3, chest: Vector3) -> void:
	var n := cam.distance_to(chest)
	var box := AABB(cam, Vector3.ZERO).expand(chest).grow(n * 1.2 + 4.0)
	var near := {}
	for j in range(int(floorf(box.position.z / CELL)), int(floorf(box.end.z / CELL)) + 1):
		for i in range(int(floorf(box.position.x / CELL)), int(floorf(box.end.x / CELL)) + 1):
			for e: Array in _cells.get(Vector2i(i, j), []):
				if (e[1] as AABB).intersects(box):
					near[e[0]] = true
	for e: Array in _wide:
		if (e[1] as AABB).intersects(box):
			near[e[0]] = true
	for e: Array in _move:
		if (e[0] as Node3D).global_position.distance_to(chest) < n + 20.0:
			near[e[0]] = true
	if _dk != null and is_instance_valid(_dk) and _dk.is_inside_tree():      # 全城复原时旧的先离树、过后才删
		for p: Node in [_dk, _dk.get("render")]:
			for c: Node in p.get_children():
				var g := c as GeometryInstance3D
				if g != null and g.visible and (active.has(g) or _wants(_mat_of(g))) and (g.global_transform * g.custom_aabb).intersects(box):
					near[g] = true
	else:
		_dk = level.get("dk") as Node      # 首领打完全城复原会换一个新的
	var gone: Array = []
	for g: Variant in active:
		if not is_instance_valid(g) or not near.has(g):
			gone.append(g)
	_drop(gone)
	for g: Variant in near:
		if is_instance_valid(g) and not active.has(g):
			_put(g)


func _put(g: GeometryInstance3D) -> void:
	var base := _mat_of(g)
	if not _wants(base):
		return
	var m := _see_mat(base)
	if m == null:
		return
	active[g] = [g.material_override, m, base]
	_copy(base, m)
	g.material_override = m


func _drop(gs: Array) -> void:
	for g: Variant in gs:
		if is_instance_valid(g):
			var e: Array = active[g]
			if (g as GeometryInstance3D).material_override == e[1]:      # 期间被别处换过（打坏换成 DK 的）就不动
				(g as GeometryInstance3D).material_override = e[0]
		active.erase(g)
	if active.is_empty():
		for b: Variant in _mats.keys():      # 打坏的楼每块一份材质，跟着没了就不留
			if not is_instance_valid(b):
				_mats.erase(b)


## 主角位置、挡着的楼灌给用着的看穿版；原材质改了的参数跟过来
func _feed(chest: Vector3) -> void:
	var bs := PackedVector2Array()
	var ks := ids.keys()
	ks.sort_custom(func(a: int, b: int) -> bool: return float(ids[a]) > float(ids[b]))
	for i in IDS:
		bs.append(Vector2(float(ks[i]), float(ids[ks[i]])) if i < ks.size() else Vector2(-9.0, 0.0))
	var p := Vector4(chest.x, chest.y, chest.z, zone)
	var done := {}
	for g: Variant in active.keys():
		if not is_instance_valid(g):
			active.erase(g)
			continue
		var e: Array = active[g]
		if (g as GeometryInstance3D).material_override != e[1]:      # 正挡着的时候被打坏：换成打坏那份的看穿版
			active.erase(g)
			_put(g)
			if not active.has(g):
				continue
			e = active[g]
		var m: ShaderMaterial = e[1]
		if done.has(m):
			continue
		done[m] = true
		if _tick % 12 == 0 or (e[2] as ShaderMaterial).get_shader_parameter("dk_fall_on") == true:
			_copy(e[2], m)
		m.set_shader_parameter("clw_p", p)
		m.set_shader_parameter("clw_b", bs)


func _exit_tree() -> void:
	for g: Variant in active:
		if is_instance_valid(g):
			(g as GeometryInstance3D).material_override = (active[g] as Array)[0]
	active.clear()
