extends Node3D
## 涩谷海岸（CO-01）· 列车：三列绿白小电车沿「地面铁轨 + 天空光轨」绕全图跑，停靠五个站。
## 位置只由世界时钟算（scripts/world/world_clock.gd）：每 PERIOD 秒一圈，这一圈走哪条路由圈号的哈希挑，谁来看都是同一辆车、同一个位置，不用联机同步。
## 车厢是会动的实心物体（co_data.dyn），人站上去跟着走（_carry 把人、落脚板、镜头一起挪）；两节露天观景车专门给人站。故意不写 class_name。

const CoData := preload("res://scripts/city_coast/co_data.gd")
const Clock := preload("res://scripts/world/world_clock.gd")
const SH_LIGHT := preload("res://shaders/city_coast/co_skyrail.gdshader")
const PERIOD := 900.0
const TRAINS := 3
const DWELL := 18.0
const ACC := 1.3
const PITCH := 13.2                # 车厢间距
const CARS: Array[int] = [0, 2, 1, 2, 3]      # 0 车头 / 1 中间 / 2 露天观景 / 3 车尾（车头掉个头）
const DECK := 1.02                 # 观景车地板离轨面
const ROOF := 3.72
const ROUTES := [
	["e2i", "i2w", "w2x", "w2n", "n", "n2c", "c", "c2e"],
	["e2i", "isle", "w2x", "w2n", "n", "n2e"],
	["e2i", "isle", "w2x", "w2n", "n", "n2c", "c", "c2e"],
]
const STOPS := {"e2i": [[Vector2(1290, 0), "海上駅"], [Vector2(52, 1088), "浜町駅"]], "w2x": [[Vector2(-1431, 560), "崖下駅"]],
	"n": [[Vector2(-1262, -1428), "星見峠駅"]], "c": [[Vector2(70.8, -140), "渋谷駅"]]}

var level: Node3D
var data: CoData
var routes: Array = []             # {p, s, len, stops: [[s, 名]], segs: [[t0, s0, s1, 起停, 到停]], v}
var trains: Array = []             # {cars: [Node3D], xf: [Transform3D], s, route}
var riding := Vector2i(-1, -1)     # 人在哪列哪节
var ride_s := 0.0                  # 自检：累计被载了多少米
var freeze_t := NAN                # 自检 / 截图：把时钟定在这一刻
var _edges := {}
var _mat_rail: ShaderMaterial
var _hint: Label
var _cross_t := {}


func setup(build: Node3D) -> void:
	name = "Trains"
	level = build.get("level")
	data = build.get("data")
	process_physics_priority = -60
	for k: String in data.head["sky"]:
		_edges[k] = data.path("sky." + k)
	for r: Array in ROUTES:
		routes.append(_make_route(r))
	for i in TRAINS:
		var cars: Array = []
		for kind: int in CARS:
			var nd := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = build.call("proto", "tram%d" % (0 if kind == 3 else kind))
			mi.material_override = build.get("mat_surf")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(build.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if kind == 3:
				mi.rotation.y = PI
			nd.add_child(mi)
			if kind == 2:
				var fl := MeshInstance3D.new()
				fl.mesh = build.call("proto", "carbed")
				fl.material_override = build.get("mat_tree")
				fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fl.extra_cull_margin = 1.0
				nd.add_child(fl)
			add_child(nd)
			cars.append(nd)
		var xf: Array = []
		xf.resize(CARS.size())
		xf.fill(Transform3D.IDENTITY)
		trains.append({"cars": cars, "xf": xf, "s": 0.0, "route": 0, "stop": false})
	_sky_rails()
	_place_all(true)


func _make_route(names: Array) -> Dictionary:
	var pts := PackedVector3Array()
	var stops: Array = []
	var s := PackedFloat32Array()
	var acc := 0.0
	for e: String in names:
		var q: PackedVector3Array = _edges[e]
		var base := s.size()
		for i in q.size():
			if not pts.is_empty():
				var dl := pts[pts.size() - 1].distance_to(q[i])
				if dl < 0.05:
					continue
				acc += dl
			pts.append(q[i])
			s.append(acc)
		for st: Array in STOPS.get(e, []):
			var best := base
			for i in range(base, pts.size()):
				if Vector2(pts[i].x, pts[i].z).distance_squared_to(st[0]) < Vector2(pts[best].x, pts[best].z).distance_squared_to(st[0]):
					best = i
			stops.append([s[best], st[1]])
	# 巡航速度：刚好让「路程 + 起停 + 停站」填满一圈
	var lo := 8.0
	var hi := 60.0
	for _i in 40:
		var v := (lo + hi) * 0.5
		if acc / v + float(stops.size()) * (DWELL + v / ACC) > PERIOD:
			lo = v
		else:
			hi = v
	var segs: Array = []
	var t := 0.0
	var a := 0.0
	for i in stops.size() + 1:
		var b: float = acc if i == stops.size() else float(stops[i][0])
		var e0 := i > 0
		var e1 := i < stops.size()
		segs.append([t, a, b, e0, e1])
		t += (b - a) / hi + (hi / (2.0 * ACC)) * (float(e0) + float(e1)) + (DWELL if e1 else 0.0)
		a = b
	return {"p": pts, "s": s, "len": acc, "stops": stops, "segs": segs, "v": hi, "names": names}


## 圈内第 t 秒在路线上走了多远；y = 1 停着
static func dist_at(r: Dictionary, t: float) -> Vector2:
	var segs: Array = r["segs"]
	var k := segs.size() - 1
	while k > 0 and float(segs[k][0]) > t:
		k -= 1
	var g: Array = segs[k]
	var v: float = r["v"]
	var u := t - float(g[0])
	var ln := float(g[2]) - float(g[1])
	var x := 0.0
	var ta := v / ACC
	var da := v * v / (2.0 * ACC)
	if bool(g[3]):
		x = 0.5 * ACC * u * u if u < ta else da + v * (u - ta)
	else:
		x = v * u
	if bool(g[4]) and x > ln - da:
		var t1 := (ln - da - (da if bool(g[3]) else 0.0)) / v + (ta if bool(g[3]) else 0.0)
		var w := clampf(u - t1, 0.0, ta)
		x = ln - da + v * w - 0.5 * ACC * w * w
		return Vector2(float(g[1]) + minf(x, ln), 1.0 if w >= ta else 0.0)
	return Vector2(float(g[1]) + minf(x, ln), 0.0)


static func point_at(r: Dictionary, s: float) -> Vector3:
	var ss: PackedFloat32Array = r["s"]
	var pp: PackedVector3Array = r["p"]
	var i := clampi(ss.bsearch(s) - 1, 0, ss.size() - 2)
	return pp[i].lerp(pp[i + 1], (s - ss[i]) / maxf(ss[i + 1] - ss[i], 0.001))


func now() -> float:
	return freeze_t if not is_nan(freeze_t) else Clock.now()


## 第 i 列车在时刻 t 的 [路线号, 路程, 停着]
func state(i: int, t: float) -> Array:
	var q := t + float(i) * PERIOD / float(TRAINS)
	var k := floorf(q / PERIOD)
	var h := (int(k) * 73856093) ^ (i * 19349663) ^ 83492791
	h = (h ^ (h >> 13)) * 1274126177
	var ri := absi(h ^ (h >> 16)) % ROUTES.size()
	var d := dist_at(routes[ri], q - k * PERIOD)
	return [ri, d.x, d.y > 0.5, int(k)]


func _pose(i: int, t: float, car: int) -> Transform3D:
	var st := state(i, t)
	var r: Dictionary = routes[int(st[0])]
	var s := float(st[1]) + (float(CARS.size() - 1) * 0.5 - float(car)) * PITCH
	var L: float = r["len"]
	var a := point_at(r, clampf(s + 4.0, 0.1, L - 0.1))
	var b := point_at(r, clampf(s - 4.0, 0.0, L - 0.2))
	# 一圈的头尾：后面的车厢还在上一圈的末段（都从同一条铁轨进来，往后延长就行）
	if s < 4.0:
		var d0 := (point_at(r, 6.0) - point_at(r, 0.0)).normalized()
		b = point_at(r, 0.0) + d0 * (s - 4.0)
		if s + 4.0 < 0.1:
			a = point_at(r, 0.0) + d0 * (s + 4.0)
	elif s > L - 4.0:
		var d1 := (point_at(r, L) - point_at(r, L - 6.0)).normalized()
		a = point_at(r, L) + d1 * (s + 4.0 - L)
		if s - 4.0 > L:
			b = point_at(r, L) + d1 * (s - 4.0 - L)
	var f := (a - b).normalized()
	var x := Vector3.UP.cross(f).normalized()
	return Transform3D(Basis(x, f.cross(x), f), (a + b) * 0.5)


func _place_all(first := false) -> void:
	var t := now()
	for i in trains.size():
		var tr: Dictionary = trains[i]
		var st := state(i, t)
		tr["route"] = st[0]
		tr["s"] = st[1]
		tr["stop"] = st[2]
		for c in CARS.size():
			var xf := _pose(i, t, c)
			tr["old"] = tr.get("old", [])
			if first:
				tr["xf"][c] = xf
			(tr["cars"][c] as Node3D).transform = xf


func _physics_process(_dt: float) -> void:
	if level == null:
		return
	var old: Array = []
	for tr: Dictionary in trains:
		old.append((tr["xf"] as Array).duplicate())
	_place_all()
	for tr: Dictionary in trains:
		for c in CARS.size():
			tr["xf"][c] = (tr["cars"][c] as Node3D).transform
	var pl: Node3D = level.get("player")
	if pl == null:
		return
	_carry(pl, old)
	_solids(pl.global_position)
	if _mat_rail != null:
		for i in trains.size():
			_mat_rail.set_shader_parameter("t%d" % i, ((trains[i]["cars"] as Array)[2] as Node3D).position)


## 人站在车上（脚底贴着地板 / 车顶）就跟着车走；跳起来还在车上方时也带着（惯性），飞起来就不带
func _carry(pl: Node3D, old: Array) -> void:
	var p := pl.global_position
	var st := int(pl.get("st"))                # player.gd St：0 地面 1 起飞 2 飞 3 空中 4 俯冲
	var flying := st == 1 or st == 2 or (st != 0 and riding.x < 0)
	var hit := Vector2i(-1, -1)
	if not flying:
		for i in trains.size():
			if ((old[i] as Array)[2] as Transform3D).origin.distance_squared_to(p) > 3600.0:
				continue
			for c in CARS.size():
				var q: Vector3 = ((old[i] as Array)[c] as Transform3D).affine_inverse() * p
				var top := DECK if CARS[c] == 2 else ROOF
				if absf(q.x) < 1.6 and absf(q.z) < PITCH * 0.5 and q.y > top - 0.5 and q.y < top + (6.0 if riding.x == i else 0.6):
					hit = Vector2i(i, c)
	if hit.x >= 0:
		var a: Transform3D = (old[hit.x] as Array)[hit.y]
		var b: Transform3D = (trains[hit.x]["xf"] as Array)[hit.y]
		var off := b * (a.affine_inverse() * p) - p
		if off.length() < 6.0:
			var yaw := wrapf(atan2(b.basis.z.x, b.basis.z.z) - atan2(a.basis.z.x, a.basis.z.z), -PI, PI)
			level.call("ride_shift", off, yaw)
			ride_s += off.length()
	riding = hit


## 只把人附近的列车登记成实心的（离人 70 米外不参与碰撞查询）
func _solids(p: Vector3) -> void:
	var out: Array[PackedFloat32Array] = []
	for tr: Dictionary in trains:
		if ((tr["xf"] as Array)[2] as Transform3D).origin.distance_squared_to(p) > 4900.0:
			continue
		for c in CARS.size():
			var xf: Transform3D = (tr["xf"] as Array)[c]
			var fl := Vector2(xf.basis.z.x, xf.basis.z.z)
			var u := fl.normalized()
			var sl := xf.basis.z.y / maxf(fl.length(), 0.01)
			var o := xf.origin
			if CARS[c] != 2:
				out.append(PackedFloat32Array([o.x, o.z, u.x, u.y, 6.35, 1.36, o.y + ROOF, o.y + 0.35, sl]))
				continue
			out.append(PackedFloat32Array([o.x, o.z, u.x, u.y, 6.6, 1.36, o.y + DECK, o.y + 0.35, sl]))
			var r := Vector2(-u.y, u.x)
			for sd: float in [-1.0, 1.0]:
				# 栏杆：开着的时候中间的口也拦住，停站才放人上下
				for seg: Array in ([[-3.65, 2.65], [3.65, 2.65]] if bool(tr["stop"]) else [[0.0, 6.3]]):
					var q := Vector2(o.x, o.z) + r * 1.30 * sd + u * float(seg[0])
					out.append(PackedFloat32Array([q.x, q.y, u.x, u.y, seg[1], 0.07, o.y + DECK + 1.32 + sl * float(seg[0]), o.y + 0.8 + sl * float(seg[0]), sl]))
	data.dyn = out


## 道口要不要落杆：接下来 9 秒里有车过、或车身正压着
func near_crossing(p: Vector3) -> bool:
	var key := Vector3i(p)
	var tn := Time.get_ticks_msec()
	if _cross_t.has(key) and tn < int(_cross_t[key][0]):
		return _cross_t[key][1]
	var hit := false
	var t := now()
	for i in trains.size():
		if ((trains[i]["cars"] as Array)[2] as Node3D).position.distance_squared_to(p) > 360.0 * 360.0:
			continue
		for k in 8:
			var c := 4 if k == 0 else 0
			if _pose(i, t + float(k) * 1.3, c).origin.distance_squared_to(p) < 42.0 * 42.0:
				hit = true
				break
	_cross_t[key] = [tn + 400, hit]
	return hit


## 天上的光轨：平时是两道很淡的线，列车附近亮起来
func _sky_rails() -> void:
	_mat_rail = ShaderMaterial.new()
	_mat_rail.shader = SH_LIGHT
	for k: String in data.head["sky"]:
		if int((data.head["sky"] as Dictionary)[k]["ground"]) == 1:
			continue
		var q: PackedVector3Array = _edges[k]
		var pos := PackedVector3Array()
		var uv := PackedVector2Array()
		var idx := PackedInt32Array()
		var s := 0.0
		for i in q.size():
			var f := (q[mini(i + 1, q.size() - 1)] - q[maxi(i - 1, 0)]).normalized()
			var r := f.cross(Vector3.UP).normalized()
			if i > 0:
				s += q[i].distance_to(q[i - 1])
			pos.append(q[i] - r * 1.5 + Vector3(0, 0.05, 0))
			pos.append(q[i] + r * 1.5 + Vector3(0, 0.05, 0))
			uv.append(Vector2(-1.5, s))
			uv.append(Vector2(1.5, s))
			if i > 0:
				var o := i * 2
				idx.append_array(PackedInt32Array([o - 2, o - 1, o, o - 1, o + 1, o]))
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.name = "SkyRail_" + k
		mi.mesh = m
		mi.material_override = _mat_rail
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## 下一站的名字和还有几秒到（提示用）
func next_stop(i: int) -> Array:
	var st := state(i, now())
	for q: Array in (routes[int(st[0])]["stops"] as Array):
		if float(q[0]) > float(st[1]) - 0.5:
			return [q[1], bool(st[2])]
	return ["海上駅", false]


func _process(_dt: float) -> void:
	if riding.x < 0:
		if _hint != null:
			_hint.visible = false
		return
	if _hint == null:
		_hint = Label.new()
		_hint.add_theme_font_size_override("font_size", 24)
		_hint.add_theme_color_override("font_color", Color.WHITE)
		_hint.add_theme_color_override("font_outline_color", Color(0.06, 0.26, 0.22))
		_hint.add_theme_constant_override("outline_size", 7)
		var f: Variant = level.get("font")
		if f is Font:
			_hint.add_theme_font_override("font", f)
		_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_hint.offset_top = 132.0
		_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ui := CanvasLayer.new()
		ui.layer = 4
		add_child(ui)
		ui.add_child(_hint)
	_hint.visible = true
	var n := next_stop(riding.x)
	var tx := ("到站 · %s" if bool(n[1]) else "海岸环线 · 下一站 %s") % str(n[0])
	if _hint.text != tx:
		_hint.text = tx
