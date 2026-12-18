extends Node3D
## 涩谷城市生活（CL-01）· 全城车流：外城方格路、中央环路、涩谷中心几条大街上靠左行驶的车，会看红绿灯、跟车、让过马路的人和玩家。
## 车道图在 life.bin（_tasks/city_life/roads.py）：每条车道有方向、限速、信号组、接到哪几条。车只在镜头附近一圈里活动，开远了换到别的路上。
## CL-02：加了跑车、越野、敞篷；飙车的那几辆怎么开在 cl_race.gd，这里一起画；挡住主角的车画成网点（cl_see.gd）。
## 只是气氛：不挡人、不联网、不产生收益；技能炸到会掀飞，附近的车急停。外圈海岸那条环线的车还是 city_coast/co_traffic.gd 在管。故意不写 class_name。

const Clock := preload("res://scripts/world/world_clock.gd")
const Race := preload("res://scripts/city_life/cl_race.gd")
const KINDS := ["c_kei", "c_sedan", "c_taxi", "c_van", "c_lorry", "c_bus", "c_gt", "c_race", "c_tune", "r_super", "r_jeep", "r_cat"]
const MIX := [0.14, 0.18, 0.15, 0.10, 0.08, 0.04, 0.09, 0.04, 0.07, 0.05, 0.03, 0.03]
## 半宽、高（网点半透明判挡没挡用）
const SIZE := {"c_bus": Vector2(1.25, 3.0), "c_lorry": Vector2(1.0, 2.5), "c_van": Vector2(0.95, 1.9), "r_jeep": Vector2(1.5, 2.6), "r_super": Vector2(1.45, 1.4), "r_cat": Vector2(1.15, 1.9)}
## 路边停的帅车
const SHOW := ["c_gt", "r_super", "c_tune", "r_cat", "c_race", "r_jeep", "c_gt", "c_tune"]

class Car:
	var k := 0
	var lane := 0
	var prev := -1
	var n1 := -1
	var n2 := -1
	var s := 0.0
	var v := 0.0
	var half := 2.1
	var xf := Transform3D()
	var paint := Vector2.ZERO
	var scare := 0.0
	var fly := 0.0                 # > 0 = 被掀飞了，还剩几秒
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var uv := Vector2.ZERO         # 换色：在图集里挪到哪一格
	var see := 0.0                 # 变成网点几成
	# 飙车的（cl_race.gd）
	var off := 0.0                 # 往路中间让多少
	var slip := 0.0
	var leg := 0
	var slot := 0
	var home := 0
	var smoke := 0.0

var life: Node3D
var level: Node3D
var race: Race
var see: Node3D
var _rides := {}
var cars: Array[Car] = []
var radius := 230.0
var state := Vector4.ZERO          # 红绿灯：外城 南北 / 东西，十字路口 南北 / 东西（同 cl_signal.gdshader）
var lamp_mat: ShaderMaterial
var t_off := 0.0                   # 自检快进时把灯也拨快
var P := PackedVector3Array()
var st := PackedInt32Array()       # 每条车道：起点、点数、信号组
var cnt := PackedInt32Array()
var sig := PackedInt32Array()
var vmax := PackedFloat32Array()
var length := PackedFloat32Array()
var nxt := PackedInt32Array()      # × 4
var _grid := {}                    # 64 米格 → [车道, …]（长车道才算）
var _occ := {}
var _mm: Array[MultiMesh] = []
var _mi: Array[MultiMeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _paint: Array = []
var _n := PackedInt32Array()
var _nb := 0
var _lit := 0.0
var _beam: MultiMesh
var _beam_mi: MultiMeshInstance3D
var _beam_mat: ShaderMaterial
var _tick := 0
var _seeded := false
var _last := Vector3(1.0e6, 0.0, 0.0)


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	name = "Cars"
	set_process(false)      # 建好了再开始跑
	_rng.seed = 3
	var mobile: bool = l.get("mobile")
	var head: Dictionary = l.get("head")
	radius = 115.0 if mobile else 230.0
	_paint = head["paint"]
	_rides = head["rides"]
	see = l.get("see")
	P = (l.call("block", "lane.p") as PackedByteArray).to_vector3_array()
	var t := (l.call("block", "lane.t") as PackedByteArray).to_int32_array()
	for i in t.size() / 8:
		st.append(t[i * 8])
		cnt.append(t[i * 8 + 1])
		sig.append(t[i * 8 + 2])
		vmax.append(float(t[i * 8 + 3]) * 0.1)
		for q in 4:
			nxt.append(t[i * 8 + 4 + q])
		var ln := 0.0
		for q in range(t[i * 8], t[i * 8] + t[i * 8 + 1] - 1):
			ln += P[q].distance_to(P[q + 1])
		length.append(ln)
		if ln > 26.0:
			for q in range(t[i * 8], t[i * 8] + t[i * 8 + 1], 8):
				var c := Vector2i(int(floorf(P[q].x / 64.0)), int(floorf(P[q].z / 64.0)))
				if not _grid.has(c):
					_grid[c] = PackedInt32Array()
				var a: PackedInt32Array = _grid[c]
				if not a.has(i):
					a.append(i)
				_grid[c] = a
	await l.call("step")
	_n.resize(KINDS.size())
	var n := 16 if mobile else 58
	var info: Dictionary = head["cars"]
	for k in KINDS.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true        # 同 cl_props：网页档要有
		mm.use_custom_data = true
		mm.mesh = l.call("car_mesh", KINDS[k])
		see.call("add_car", KINDS[k], mm.mesh)
		mm.instance_count = n + 3
		mm.visible_instance_count = 0
		for i in n + 3:
			mm.set_instance_color(i, Color.WHITE)
		_mm.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.name = KINDS[k]
		mi.multimesh = mm
		mi.material_override = l.get("mat_car")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		_mi.append(mi)
	for i in n:
		var c := Car.new()
		var r := _rng.randf()
		while r > float(MIX[c.k]) and c.k < KINDS.size() - 1:
			r -= float(MIX[c.k])
			c.k += 1
		c.half = float((info[KINDS[c.k]] as Array)[1])
		var pt: Array = _paint[_rng.randi() % _paint.size()]
		c.paint = Vector2(float(pt[0]), float(pt[1]))
		c.uv = _skin(KINDS[c.k])
		c.lane = -1
		cars.append(c)
	_beams(n + 3)
	race = Race.new()
	add_child(race)
	race.setup(self, l)
	await _parked()
	set_process(true)


func new_car() -> Car:
	return Car.new()


## 资源库那几辆挑一种颜色
func _skin(nm: String) -> Vector2:
	var t: Array = _rides.get(nm, [[0.0, 0.0]])
	var u: Array = t[_rng.randi() % t.size()]
	return Vector2(float(u[0]), float(u[1]))


## 夜里车头前面路上的一片光
func _beams(n: int) -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(4.4, 10.0)
	q.center_offset = Vector3(0, 0.07, 5.0)
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = preload("res://shaders/city_life/cl_beam.gdshader")
	_beam_mat.set_shader_parameter("srgb_in", not bool(life.get("compat")))
	_beam = MultiMesh.new()
	_beam.transform_format = MultiMesh.TRANSFORM_3D
	_beam.mesh = q
	_beam.instance_count = n
	_beam.visible_instance_count = 0
	_beam_mi = MultiMeshInstance3D.new()
	_beam_mi.name = "Beams"
	_beam_mi.multimesh = _beam
	_beam_mi.material_override = _beam_mat
	_beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam_mi)


# ---------- 路边停着的车：原来画在车道线旁边（路中间），挪到路沿边上，换成新的车 ----------

func _parked() -> void:
	var props: Object = (level.get("world") as Object).get("props")
	var d: Object = level.get("data")
	var arr: Array = props.get("_car_st")
	var mm: MultiMesh = props.get("_cars")
	if mm == null:
		return
	mm.mesh = life.call("proto", "c_sedan")
	var mi := (props as Node).get_node_or_null("Cars") as MultiMeshInstance3D
	if mi != null:
		mi.material_override = life.call("parked_mat")
		see.call("set_parked", mi, arr)
	var show := {}                  # 每三辆换一辆帅的：交给小件那边画，一样能炸飞、能复原
	# 车道近旁位图（bake_life.lane_near，1 米格、离地面车道中线 2.3 米内 = 1）：吸到路沿后还压着车道的不摆（窄街 / 转弯道贴着路沿）
	var near := PackedByteArray()
	if bool(life.call("has_block", "lane.near")):
		near = life.call("block", "lane.near")
	var drop := 0
	for i in arr.size():
		var c: Dictionary = arr[i]
		var p: Vector3 = c["p"]
		var q: Basis = c["q"]
		var best := INF
		var at := p
		for s: float in [1.0, -1.0]:
			for m in range(2, 28):
				var x := p.x + q.x.x * s * float(m) * 0.5
				var z := p.z + q.x.z * s * float(m) * 0.5
				if int(d.call("land_at", x, z)) == 1:
					continue
				# 车头车尾也得挨着路沿，不然是路口
				var ok := true
				for e: float in [-3.4, 3.4]:
					if int(d.call("land_at", x + q.z.x * e + q.x.x * s * 0.8, z + q.z.z * e + q.x.z * s * 0.8)) == 1 or int(d.call("land_at", x + q.z.x * e - q.x.x * s * 1.6, z + q.z.z * e - q.x.z * s * 1.6)) != 1:
						ok = false
				if ok and float(m) * 0.5 < best and float(m) > 5.0:
					best = float(m) * 0.5
					at = Vector3(x, 0, z) - q.x * s * 1.35
					if s * q.x.dot(Vector3.UP.cross(q.z)) < 0.0:
						c["q"] = q.rotated(Vector3.UP, PI)      # 靠左停：车头顺着车流
				break
		if best != INF and near.size() == 524288:
			var gi := clampi(int(floorf(at.x)) + 1024, 0, 2047) + clampi(int(floorf(at.z)) + 1024, 0, 2047) * 2048
			if near[gi >> 3] & (1 << (gi & 7)) != 0:
				best = INF
				drop += 1
		if best == INF:
			c["p"] = Vector3(p.x, -400.0, p.z)
		else:
			at.y = float(d.call("height", at.x, at.z)) + 0.02
			c["p"] = at
			if i % 3 == 1:
				var nm: String = SHOW[(i / 3) % SHOW.size()]
				if not show.has(nm):
					show[nm] = []
				var b: Basis = c["q"]
				var pt: Array = _paint[_rng.randi() % _paint.size()]
				var u := _skin(nm)
				(show[nm] as Array).append([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z, 1.0, 1.0, 1.0, 1.0, u.x, u.y, float(pt[0]), float(pt[1])])
				c["p"] = Vector3(p.x, -400.0, p.z)
		mm.set_instance_transform(i, Transform3D(c["q"], c["p"]))
		if i % 24 == 0:
			await life.call("step")
	for nm: String in show:
		(life.get("props") as Object).call("add_kind", nm, show[nm], life.call("car_mesh", nm))
	print("[city-life] 停着的车 %d 辆，压车道没摆 %d 辆" % [arr.size(), drop])


# ---------- 红绿灯 ----------

func _signals() -> void:
	var t := Clock.now() + t_off
	state.x = _ph(fmod(t, 28.0), 0.0)
	state.y = _ph(fmod(t, 28.0), 14.0)
	var u := fmod(t, 44.0)
	if u >= 28.0 and u < 41.0:
		state.z = 3.0
		state.w = 3.0
	else:
		state.z = _ph(u, 0.0)
		state.w = _ph(u, 14.0)
	if lamp_mat != null:
		lamp_mat.set_shader_parameter("state", state)


static func _ph(t: float, a: float) -> float:
	var u := t - a
	return 0.0 if u >= 0.0 and u < 11.0 else (1.0 if u >= 11.0 and u < 13.0 else 2.0)


## 这种过街线现在还能走几秒（0 = 等着）。1 = 沿东西走（横穿南北向的路），2 = 沿南北走，3 = 十字路口全向
func walk_left(kind: int) -> float:
	var t := Clock.now() + t_off
	if kind == 3:
		return maxf(0.0, 41.0 - fmod(t, 44.0)) if fmod(t, 44.0) >= 28.0 else 0.0
	var u := fmod(t, 28.0) - (14.0 if kind == 1 else 0.0)
	return 11.5 - u if u >= 0.0 and u < 11.5 else 0.0


# ---------- 跑 ----------

func _at(lane: int, s: float) -> Vector3:
	var n := cnt[lane]
	var u := clampf(s / length[lane], 0.0, 1.0) * float(n - 1)
	var i := mini(int(u), n - 2)
	return P[st[lane] + i].lerp(P[st[lane] + i + 1], u - float(i))


func _pick(lane: int) -> int:
	var n := 0
	while n < 4 and nxt[lane * 4 + n] >= 0:
		n += 1
	return nxt[lane * 4 + _rng.randi() % n] if n > 0 else -1


func _place(c: Car, p: Vector3, inner: float) -> void:
	for q in 8:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(inner * inner, 1.0)) * radius
		var x := p.x + cos(a) * r
		var z := p.z + sin(a) * r
		var ls: Variant = _grid.get(Vector2i(int(floorf(x / 64.0)), int(floorf(z / 64.0))))
		if ls == null:
			continue
		var lane := (ls as PackedInt32Array)[_rng.randi() % (ls as PackedInt32Array).size()]
		var s := _rng.randf_range(4.0, length[lane] - 8.0)
		var ok := _at(lane, s).distance_to(p) > radius * inner * 0.8
		for o: Car in _occ.get(lane, []):
			if absf(o.s - s) < 13.0:
				ok = false
				break
		if not ok:
			continue
		c.lane = lane
		c.prev = -1
		c.n1 = _pick(lane)
		c.n2 = _pick(c.n1) if c.n1 >= 0 else -1
		c.s = s
		c.v = vmax[lane] * 0.7
		c.scare = 0.0
		c.fly = 0.0
		if not _occ.has(lane):
			_occ[lane] = []
		(_occ[lane] as Array).append(c)
		return
	c.lane = -1


func _drive(c: Car, dt: float, pp: Vector3, folk: PackedVector3Array) -> void:
	var rem := length[c.lane] - c.s
	var gap := 1.0e9
	for o: Car in _occ.get(c.lane, []):
		if o != c and o.s > c.s:
			gap = minf(gap, o.s - c.s - c.half - o.half)
	if rem < 45.0 and c.n1 >= 0:
		for o: Car in _occ.get(c.n1, []):
			gap = minf(gap, rem + o.s - c.half - o.half)
		if c.n2 >= 0 and rem + length[c.n1] < 45.0:
			for o: Car in _occ.get(c.n2, []):
				gap = minf(gap, rem + length[c.n1] + o.s - c.half - o.half)
	var g := sig[c.lane]
	if g > 0 and rem < 40.0:
		var s := state[g - 1]
		var d := rem - c.half - 0.4
		if d > -1.5 and (s > 1.5 or (s > 0.5 and d > c.v * 0.8)):
			gap = minf(gap, d + 1.0)
	var q := pp - c.xf.origin
	if q.length_squared() < 400.0 and absf(q.y) < 3.0:
		var f := q.dot(c.xf.basis.z)
		if f > 0.0 and absf(q.dot(c.xf.basis.x)) < 1.9:
			gap = minf(gap, f - c.half - 1.0)
	for e in folk:
		var w := e - c.xf.origin
		if absf(w.x) + absf(w.z) < 18.0:
			var f := w.dot(c.xf.basis.z)
			if f > 0.0 and f < 14.0 and absf(w.dot(c.xf.basis.x)) < 2.2:
				gap = minf(gap, f - c.half - 1.0)
	var want := minf(vmax[c.lane], sqrt(7.0 * maxf(gap - 1.2, 0.0)))
	if c.n1 >= 0 and rem < 18.0:
		want = minf(want, vmax[c.n1] + rem * 0.35)
	if c.scare > 0.0:
		c.scare -= dt
		want = 0.0
	c.v = move_toward(c.v, want, (3.2 if want > c.v else 11.0) * dt)
	c.s += c.v * dt
	if c.s >= length[c.lane]:
		if c.n1 < 0:
			c.lane = -1
			return
		c.s -= length[c.lane]
		c.prev = c.lane
		c.lane = c.n1
		c.n1 = c.n2 if c.n2 >= 0 else _pick(c.lane)
		c.n2 = _pick(c.n1) if c.n1 >= 0 else -1


func _pose(c: Car) -> void:
	var w := c.half * 0.6
	var a := _at(c.n1, c.s + w - length[c.lane]) if c.s + w > length[c.lane] and c.n1 >= 0 else _at(c.lane, c.s + w)
	var b := _at(c.prev, length[c.prev] + c.s - w) if c.s < w and c.prev >= 0 else _at(c.lane, c.s - w)
	var f := a - b
	if f.length_squared() < 0.01:
		return
	f = f.normalized()
	var left := Vector3.UP.cross(f).normalized()
	c.xf = Transform3D(Basis(left, f.cross(left), f), (a + b) * 0.5 + Vector3(0, 0.03, 0) - left * c.off)
	if c.slip != 0.0:
		c.xf.basis = c.xf.basis * Basis(Vector3.UP, c.slip)


func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_signals()
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	_tick += 1
	var cp := c3.global_position
	if cp.distance_squared_to(_last) > 60.0 * 60.0:
		reseed()      # 传送了：马上重新铺
	_last = cp
	var pl: Node3D = level.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	_occ.clear()
	for c in cars:
		if c.lane >= 0 and c.fly <= 0.0:
			if not _occ.has(c.lane):
				_occ[c.lane] = []
			(_occ[c.lane] as Array).append(c)
	for c: Car in race.list:
		if c.lane >= 0 and c.fly <= 0.0:
			if not _occ.has(c.lane):
				_occ[c.lane] = []
			(_occ[c.lane] as Array).append(c)
	var fv: Variant = life.get("folk")
	var cross: PackedVector3Array = (fv as Object).get("crossing") if fv != null else PackedVector3Array()
	var nowhere := _grid.get(Vector2i(int(floorf(cp.x / 64.0)), int(floorf(cp.z / 64.0)))) == null and maxf(absf(cp.x), absf(cp.z)) > 960.0 + radius
	_n.fill(0)
	var moved := 0
	_lit = clampf((float(life.get("night")) - 0.25) * 1.6, 0.0, 1.0)
	_nb = 0
	for i in cars.size():
		var c := cars[i]
		if c.fly > 0.0:
			_tumble(c, dt)
		elif c.lane >= 0:
			var far := c.xf.origin.distance_squared_to(cp)
			if far > 110.0 * 110.0 and (i + _tick) % 2 == 0:
				pass                      # 远的隔一帧算一次
			else:
				_drive(c, dt * (2.0 if far > 110.0 * 110.0 else 1.0), pp, cross)
				if c.lane >= 0:
					_pose(c)
			if c.lane >= 0 and Vector2(c.xf.origin.x - cp.x, c.xf.origin.z - cp.z).length() > radius + 30.0:
				c.lane = -1
		if c.lane < 0:
			if nowhere or (moved > 3 and _seeded):
				continue
			moved += 1
			_place(c, cp, 0.78 if _seeded else 0.05)
			if c.lane < 0:
				continue
			_pose(c)
		_emit(c, dt)
	race.step(dt, cp, pp, cross)
	for c: Car in race.list:
		_emit(c, dt)
	_beam.visible_instance_count = _nb
	_beam_mi.visible = _nb > 0
	if _nb > 0:
		_beam_mat.set_shader_parameter("lum", _lit)
		_beam_mi.custom_aabb = AABB(cp - Vector3(radius + 60, 80, radius + 60), Vector3(radius * 2 + 120, 160, radius * 2 + 120))
	_seeded = true
	for k in KINDS.size():
		_mm[k].visible_instance_count = _n[k]
		_mi[k].visible = _n[k] > 0
		_mi[k].custom_aabb = AABB(cp - Vector3(radius + 60, 80, radius + 60), Vector3(radius * 2 + 120, 160, radius * 2 + 120))


## 画一辆：挡住主角的画成网点
func _emit(c: Car, dt: float) -> void:
	var nm: String = KINDS[c.k]
	var z: Vector2 = SIZE.get(nm, Vector2(0.95, 1.5))
	c.see = see.call("ease", c.see, see.call("box", c.xf, c.half, z.x, z.y), dt)
	if c.see < 0.03 or not bool(see.call("car", nm, c.xf, c.uv, c.paint, c.see)):
		_mm[c.k].set_instance_transform(_n[c.k], c.xf)
		_mm[c.k].set_instance_custom_data(_n[c.k], Color(c.uv.x, c.uv.y, c.paint.x, c.paint.y))
		_n[c.k] += 1
	if _lit > 0.0 and c.fly <= 0.0:
		_beam.set_instance_transform(_nb, Transform3D(c.xf.basis, c.xf.origin + c.xf.basis.z * c.half))
		_nb += 1


## 传送 / 截图：下一帧重新铺一遍
func reseed() -> void:
	_seeded = false
	race.reseed()
	for c in cars:
		c.lane = -1
		c.fly = 0.0


func _tumble(c: Car, dt: float) -> void:
	c.fly -= dt
	c.vel.y -= 24.0 * dt
	var prev := c.xf.origin
	c.xf.origin += c.vel * dt
	if c.spin.length_squared() > 0.01:
		c.xf.basis = (Basis(c.spin.normalized(), c.spin.length() * dt) * c.xf.basis).orthonormalized()
	# 落脚：地面，或脚下 0.5 米以内的实心盒面（高架 / 桥 / 海湾新城，CU-01）；往上查得低，碰到楼 / 墩不会一下跳上楼顶
	var fy := float(level.call("floor_at", c.xf.origin.x, c.xf.origin.z, c.xf.origin.y - 1.1))
	if fy > prev.y + 1.0:      # 横着撞上墙 / 墩：退回上一帧的位置，水平速度反弹掉大半
		c.xf.origin.x = prev.x
		c.xf.origin.z = prev.z
		c.vel.x *= -0.3
		c.vel.z *= -0.3
		fy = float(level.call("floor_at", prev.x, prev.z, prev.y - 1.1))
	if c.xf.origin.y < fy:
		c.xf.origin.y = fy
		if c.vel.y < -4.0:
			c.vel = Vector3(c.vel.x * 0.5, -c.vel.y * 0.3, c.vel.z * 0.5)
			c.spin *= 0.5
		else:
			c.vel = Vector3.ZERO
			c.spin = Vector3.ZERO
			if absf(c.xf.basis.y.y) > 0.5:
				c.xf.basis = Basis(Vector3.UP, c.xf.basis.get_euler().y)
	if c.fly <= 0.0:
		c.lane = -1


func on_blast(p: Vector3, r: float, dir: Vector3, power: float) -> void:
	for c in cars:
		if c.lane >= 0:
			_blast_one(c, p, r, dir, power)
	race.on_blast(p, r, dir, power)


func _blast_one(c: Car, p: Vector3, r: float, dir: Vector3, power: float) -> void:
	var d := c.xf.origin.distance_to(p)
	if d < r + 2.5:
		var k := clampf(1.0 - d / (r + 3.0), 0.2, 1.0) * clampf(power, 0.5, 2.0)
		c.vel += ((c.xf.origin - p).normalized() + Vector3(0, 0.9, 0)).normalized() * 17.0 * k + dir * 5.0
		c.spin = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 5.0 * k
		c.fly = 9.0
	elif d < r + 32.0:
		c.scare = maxf(c.scare, _rng.randf_range(3.0, 6.0))


func restore() -> int:
	var n := 0
	for c in cars:
		if c.fly > 0.0:
			c.fly = 0.0
			c.lane = -1
			n += 1
	return n
