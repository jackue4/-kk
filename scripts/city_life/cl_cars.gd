extends Node3D
## 涩谷城市生活（CL-01）· 全城车流：外城方格路、中央环路、涩谷中心几条大街上靠左行驶的车，会看红绿灯、跟车、让过马路的人和玩家。
## 车道图在 life.bin（_tasks/city_life/roads.py）：每条车道有方向、限速、信号组、接到哪几条。车只在镜头附近一圈里活动，开远了换到别的路上。
## CL-02：加了跑车、越野、敞篷；飙车的那几辆怎么开在 cl_race.gd，这里一起画；挡住主角的车画成网点（cl_see.gd）。
## 只是气氛：不挡人、不联网、不产生收益；技能炸到会掀飞，附近的车急停。外圈海岸那条环线的车还是 city_coast/co_traffic.gd 在管。故意不写 class_name。

const Clock := preload("res://scripts/world/world_clock.gd")
const Race := preload("res://scripts/city_life/cl_race.gd")
const See := preload("res://scripts/city_life/cl_see.gd")
const Sight := preload("res://scripts/city_harbor/sight.gd")
const ParkingContact := preload("res://scripts/city_harbor/parking_contact.gd")
const Rolling := preload("res://scripts/city_harbor/rolling.gd")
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
	var width := 1.04
	var nearby := PackedInt32Array()
	var order := 0
	var course := Vector3.FORWARD
	var wait_gap := 1.0e9
	var xf := Transform3D()
	var paint := Vector2.ZERO
	var rolling := Rolling.new()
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
	# PF-182 手机档隔帧：主角身边的车每帧都算，记住自己在三张实例表里的第几格，歇的那帧原地改
	var close := false
	var put := -1
	var put_foot := -1
	var put_beam := -1
	var owe := 0.0                 # 手机：画面外的车隔几帧开一次，欠的时间
	var dotted := false            # 这一帧画成网点的，不在实例表里

var life: Node3D
var level: Node3D
var race: Race
var see: See
var _rides := {}
var _metres := PackedFloat32Array()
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
var _occ := {}                     # 车道 → 上面的车（cl_race.gd 也查）
var _used := PackedInt32Array()    # _occ 里这一帧有车的车道，下一帧只清这几条
var _keys := PackedVector2Array()  # [x, 第几辆]，按 x 排
var _spots := PackedVector3Array()
var _wh := PackedVector2Array()    # 每种车的半宽、高（SIZE 按车型排好）
var _see_at := Vector3.ZERO        # 主角胸口、多近才可能挡镜头：每帧从 see 抄一次
var _see_reach := -1.0e6
var _lean := false                 # 隔帧算（PF-182 手机档，PF-185 电脑「流畅」档）
var _lite := false                 # 手机 / 网页触屏：画面外的车少算几次
var _edge := 12.0                  # 画面外多留几米再裁：电脑上有长影子，留得多
var _owed := 0.0                   # 歇掉的那帧欠的时间
var _wake := false                 # 有车刚被掀飞或正变网点，下一帧不能歇
var _close: Array[Car] = []
var _mid: Array[Car] = []          # 手机帧长时：画面里、不在跟前的，歇的那帧只顺着车头滑一步
var _dots: Array[Car] = []         # 手机：正变网点的，歇的那帧也要登记
var _roomy := false                # 上一回画的时候四周多留了一圈
var _was := PackedInt32Array()     # 每种上一帧画了几辆，没变就不写
var _boxed := PackedInt32Array()
var _box := AABB()                 # 各车型共用的包围盒，镜头挪 8 米才换一版
var _box_at := Vector3(1.0e6, 0.0, 0.0)
var _box_rev := 0
var _beam_rev := -1
var _foot_at := Vector3(1.0e6, 0.0, 0.0)
var _state_sent := Vector4(-1.0, -1.0, -1.0, -1.0)
var _lamp_sent: ShaderMaterial
var _lum_sent := -1.0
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
var _contact: MultiMesh
var _contact_mi: MultiMeshInstance3D
var _contact_scale := PackedVector3Array()
var _stationary: ParkingContact
var _nk := 0
var _sight: Sight
var _tick := 0
var _seeded := false
var _order: Array[Car] = []
var _next_check := 0.0
var _last := Vector3(1.0e6, 0.0, 0.0)


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	name = "Cars"
	set_process(false)      # 建好了再开始跑
	_rng.seed = 3
	var mobile: bool = l.get("mobile")
	see = l.get("see")
	_lean = see.lean
	_lite = _lean and mobile
	see.join_sight()
	_sight = see._sight
	_edge = 12.0 if mobile else 27.0
	var head: Dictionary = l.get("head")
	radius = 115.0 if mobile else 230.0
	_paint = head["paint"]
	_rides = head["rides"]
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
	_was.resize(KINDS.size())
	_was.fill(-1)
	_boxed.resize(KINDS.size())
	for nm: String in KINDS:
		_wh.append(SIZE.get(nm, Vector2(0.95, 1.5)))
	var n := 16 if mobile else 58
	var info: Dictionary = head["cars"]
	for k in KINDS.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true        # 同 cl_props：网页档要有
		mm.use_custom_data = true
		mm.mesh = l.call("car_mesh", KINDS[k])
		_metres.append(float((l.get("wheel_metres") as Dictionary).get(KINDS[k],0.)))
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
		if mobile:      # 节点自己有盒子，不投影的不用引擎每次改动再逐辆算一遍
			mm.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
		add_child(mi)
		_mi.append(mi)
	for i in n:
		var c := Car.new()
		var r := _rng.randf()
		while r > float(MIX[c.k]) and c.k < KINDS.size() - 1:
			r -= float(MIX[c.k])
			c.k += 1
		var size := _mm[c.k].mesh.get_aabb().size*.5
		c.half = maxf(size.z,float((info[KINDS[c.k]] as Array)[1]))
		c.width = size.x
		c.order = i
		var pt: Array = _paint[_rng.randi() % _paint.size()]
		c.paint = Vector2(float(pt[0]), float(pt[1]))
		c.uv = _skin(KINDS[c.k])
		c.rolling.setup(_metres[c.k],i)
		c.lane = -1
		cars.append(c)
	_beams(n + 3)
	_footprint(n+3,mobile)
	race = Race.new()
	add_child(race)
	race.setup(self, l)
	race.lite = _lite
	await _parked()
	set_process(true)


func new_car() -> Car:
	return Car.new()


## 资源库那几辆挑一种颜色
func _skin(nm: String) -> Vector2:
	var t: Array = _rides.get(nm, [[0.0, 0.0]])
	var u: Array = t[_rng.randi() % t.size()]
	return Vector2(float(u[0]), float(u[1]))



# 只在近场复用一批接触影，随车身滚转和道路坡度走。独立于车灯，飞车不画。
func _footprint(count: int, lite: bool) -> void:
	_contact_mi = preload("res://scripts/city_harbor/contact.gd").batch(self, count+ParkingContact.CAP, lite, false)
	if _contact_mi == null:
		return
	_contact = _contact_mi.multimesh
	_stationary = ParkingContact.new()
	(life.get("props") as Object).set("parking_contact",_stationary)
	(level.get("world") as Node).get("props").set("parking_contact",_stationary)
	for mm: MultiMesh in _mm:
		var size := mm.mesh.get_aabb().size
		_contact_scale.append(Vector3(size.x*1.46,1.,size.z*1.30))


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

# 晴湾停车场共用街边车的分格、遮挡、击飞和复位。车位烘焙时已按四轮拟合坡度。
# 涂装与车型按车位选取，不消耗行驶车流的随机序列。
func _harbor_parking(show: Dictionary) -> void:
	var coast: Object = level.get("coast")
	if coast == null or coast.get("harbor") == null:
		return
	var bay: Object = coast.get("harbor")
	var head: Dictionary = bay.get("head")
	for row: Array in head.get("parked", []):
		var kind := str(row[12])
		var paints: Array = _rides.get(kind, [[0.0, 0.0]])
		var uv: Array = paints[int(row[14]) % paints.size()]
		var paint: Array = _paint[int(row[13]) % _paint.size()]
		var buf := row.slice(0, 12)
		buf.append_array([1.0, 1.0, 1.0, 1.0, float(uv[0]), float(uv[1]), float(paint[0]), float(paint[1])])
		if not show.has(kind):
			show[kind] = []
		(show[kind] as Array).append(buf)


func _parked() -> void:
	var props: Object = (level.get("world") as Object).get("props")
	var d: Object = level.get("data")
	var arr: Array = props.get("_car_st")
	var mm: MultiMesh = props.get("_cars")
	if mm == null:
		return
	mm.mesh = life.call("parked_mesh")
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
	_harbor_parking(show)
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
	if lamp_mat != null and (state != _state_sent or lamp_mat != _lamp_sent):      # 几秒才变一次灯
		_state_sent = state
		_lamp_sent = lamp_mat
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
		var here := _at(lane,s)
		var ok := here.distance_to(p) > radius * inner * 0.8
		if ok:
			for o in cars:
				if o.lane >= 0 and here.distance_squared_to(o.xf.origin) < 86.0:
					ok=false
					break
		for o: Car in _occ.get(lane, []):
			if absf(o.s - s) < 13.0:
				ok = false
				break
		if not ok:
			continue
		c.lane = lane
		c.nearby.clear()
		c.wait_gap=1.0e9
		_next_check=0.0
		c.prev = -1
		c.n1 = _pick(lane)
		c.n2 = _pick(c.n1) if c.n1 >= 0 else -1
		c.s = s
		c.v = vmax[lane] * 0.7
		c.scare = 0.0
		c.fly = 0.0
		c.owe = 0.0
		_seat(c)
		return
	c.lane = -1


## 登记这辆车在哪条车道上。每条车道的数组留着反复用，不每帧新建
func _seat(c: Car) -> void:
	var row: Variant = _occ.get(c.lane)
	if row == null:
		row = []
		_occ[c.lane] = row
	if (row as Array).is_empty():
		_used.append(c.lane)
	(row as Array).append(c)


# 交叉车道没有共同的纵向里程。先沿街区 X 轴扫出邻车，再在局部车身轴
# 计算让行距离。只记录下标，避免 Car 引用互相保活。
# 排序交给引擎按 x 排一列数，不用脚本比较函数；位置先抄成一列，配对时不再逐辆取变换。
func _neighbours() -> void:
	_order.clear()
	_keys.clear()
	_spots.clear()
	for c in cars:
		c.nearby.clear()
		if c.lane >= 0 and c.fly <= 0.0:
			_keys.append(Vector2(c.xf.origin.x, float(c.order)))
			c.course=_course(c)
	_keys.sort()
	for q in _keys:
		var c := cars[int(q.y)]
		_order.append(c)
		_spots.append(c.xf.origin)
	for i in _order.size():
		var car := _order[i]
		var p := _spots[i]
		for j in range(i+1,_order.size()):
			var d := _spots[j]-p
			if d.x > 28.0:
				break
			if d.length_squared() <= 784.0:
				var other := _order[j]
				car.nearby.append(other.order)
				other.nearby.append(car.order)


# Look through the bend at an approaching intersection. Using the instantaneous
# tangent alone makes opposing cars meet nose to nose before one can yield.
func _course(c: Car) -> Vector3:
	var ahead := minf(9.,length[c.lane]-c.s)
	if vmax[c.lane] <= 6.5 and ahead > 2.:
		var ray := _at(c.lane,c.s+ahead)-c.xf.origin
		if ray.length_squared()>.25:
			return ray.normalized()
	return c.xf.basis.z


func _junction(c: Car) -> float:
	var clear := 1.0e9
	var p := c.xf.origin
	var f := c.course
	var side := Vector3(f.z,0.,-f.x)
	for j in c.nearby:
		var o := cars[j]
		if o.lane < 0 or o.fly > 0.0 or c.lane == o.lane:
			continue
		var d := o.xf.origin-p
		if absf(d.y) > 2.55 or d.length_squared()>529.:
			continue
		var ahead := d.dot(f)
		var offset := d.dot(side)
		var heading := o.course
		var dot := f.dot(heading)
		var across := side.dot(heading)
		# Same direction at a merge. The car in front clears the corridor first.
		if dot > .61:
			if ahead <= 0.0:
				continue
			var sweep := minf(1.15,ahead/maxf(3.5,c.v))
			var room := minf(absf(offset),absf(offset+across*o.v*sweep))
			if room < c.width+o.width+.19:
				clear = minf(clear,ahead-c.half-o.half)
			continue
		# Crossing paths. Distances to where the two tangents intersect.
		if absf(across) < .18:
			continue
		var b := -offset/across
		var a := ahead+b*dot
		if b < -o.half-c.width-.6 or a < c.half-.6 or a > 21.0 or b > 21.0:
			continue
		var due := (a-c.half)/maxf(3.2,c.v)
		var theirs := (b-o.half)/maxf(3.2,o.v)
		var turn := vmax[c.lane]<=6.5 and vmax[o.lane]>6.5 and dot<-.37
		var priority := .95 if turn else (-.95 if dot<-.37 and vmax[o.lane]<=6.5 and vmax[c.lane]>6.5 else .0)
		if theirs>due+priority+.025 or (absf(theirs-due-priority)<=.025 and c.order<o.order):
			continue
		var room := (o.width+c.width*absf(dot))/maxf(.46,absf(across))
		if b+o.half+room < o.v*maxf(0.,due-.57):
			continue
		clear = minf(clear,a-c.half-room-.36)
	return clear


# 在大帧间隔或曲率很大的弯道，用候选姿态再查一次矩形分离轴。
func _blocked(c: Car) -> bool:
	if c.lane<0 or c.nearby.is_empty():
		return false
	var at := c.xf.origin
	var forward := c.xf.basis.z
	var right := c.xf.basis.x
	for j in c.nearby:
		var o := cars[j]
		var d := o.xf.origin-at
		if d.length_squared()>100. or absf(d.y)>2.2:
			continue
		if o.lane<0 or o.fly>0.:
			continue
		var front := d.dot(forward)
		if front < -.23:
			continue
		var nose := o.xf.basis.z
		var ca := absf(forward.dot(nose))
		var sa := absf(right.dot(nose))
		if absf(front)>c.half + o.half*ca + o.width*sa+.08:
			continue
		if absf(d.dot(right))>c.width + o.half*sa + o.width*ca+.08:
			continue
		if absf(d.dot(nose))>o.half+c.half*ca+c.width*sa+.08:
			continue
		if absf(d.dot(o.xf.basis.x))>o.width+c.half*sa+c.width*ca+.08:
			continue
		return true
	return false


func _drive(c: Car, dt: float, pp: Vector3, folk: PackedVector3Array) -> void:
	var here := c.s
	var half := c.half
	var rem := length[c.lane] - here
	var gap := c.wait_gap
	var row: Variant = _occ.get(c.lane)
	if row != null:
		for o: Car in row:
			if o != c and o.s > here:
				gap = minf(gap, o.s + o.v * o.owe - here - half - o.half)
	if rem < 45.0 and c.n1 >= 0:
		row = _occ.get(c.n1)
		if row != null:
			for o: Car in row:
				gap = minf(gap, rem + o.s + o.v * o.owe - half - o.half)
		if c.n2 >= 0 and rem + length[c.n1] < 45.0:
			row = _occ.get(c.n2)
			if row != null:
				for o: Car in row:
					gap = minf(gap, rem + length[c.n1] + o.s + o.v * o.owe - half - o.half)
	var g := sig[c.lane]
	if g > 0 and rem < 40.0:
		var s := state[g - 1]
		var d := rem - half - 0.4
		if d > -1.5 and (s > 1.5 or (s > 0.5 and d > c.v * 0.8)):
			gap = minf(gap, d + 1.0)
	# 变换取一次就够：过街的人多时，下面每个人都要用到车的位置
	var at := c.xf.origin
	var q := pp - at
	if q.length_squared() < 400.0 and absf(q.y) < 3.0:
		var f := q.dot(c.xf.basis.z)
		if f > 0.0 and absf(q.dot(c.xf.basis.x)) < 1.9:
			gap = minf(gap, f - half - 1.0)
	for e in folk:
		var w := e - at
		if absf(w.x) + absf(w.z) < 18.0:
			var f := w.dot(c.xf.basis.z)
			if f > 0.0 and f < 14.0 and absf(w.dot(c.xf.basis.x)) < 2.2:
				gap = minf(gap, f - half - 1.0)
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
	var s := c.s
	var lane := c.lane
	var ln := length[lane]
	var a := _at(c.n1, s + w - ln) if s + w > ln and c.n1 >= 0 else _at(lane, s + w)
	var b := _at(c.prev, length[c.prev] + s - w) if s < w and c.prev >= 0 else _at(lane, s - w)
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
	_see_at = see.chest
	_see_reach = see.gate
	var cp := c3.global_position
	var pl: Node3D = level.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	var fv: Variant = life.get("folk")
	var cross: PackedVector3Array = (fv as Object).get("crossing") if fv != null else PackedVector3Array()
	if see.may_rest(c3, dt, 1, 1, _roomy) and _seeded and not _wake:
		_rest(dt, cp, pp, cross)
		return
	_whole(c3, dt, cp, pp, cross)


## 真算的那帧。和歇的分成两个函数，歇的那帧短
func _whole(c3: Camera3D, dt: float, cp: Vector3, pp: Vector3, cross: PackedVector3Array) -> void:
	# 主角身边的车歇的那帧也开了，只补这一帧；其余的把欠的一起补上
	var own := dt
	dt = minf(dt + _owed, 0.1)
	_owed = 0.0
	_wake = false
	_close.clear()
	_mid.clear()
	_dots.clear()
	_tick += 1
	if _sight:
		_sight = see.sight(c3)
	if cp.distance_squared_to(_last) > 60.0 * 60.0:
		reseed()      # 传送了：马上重新铺
	_last = cp
	for l in _used:
		(_occ[l] as Array).clear()
	_used.clear()
	if _occ.size() > 512:
		_occ.clear()      # 逛遍全城攒下的空车道
	for c in cars:
		if c.lane >= 0 and c.fly <= 0.0:
			_seat(c)
	for c: Car in race.list:
		if c.lane >= 0 and c.fly <= 0.0:
			_seat(c)
	var nowhere := _grid.get(Vector2i(int(floorf(cp.x / 64.0)), int(floorf(cp.z / 64.0)))) == null and maxf(absf(cp.x), absf(cp.z)) > 960.0 + radius
	_next_check -= dt
	if _next_check <= 0.:
		_neighbours()
		_next_check=.18
		for active in _order:
			active.wait_gap=_junction(active)
	_n.fill(0)
	var moved := 0
	_lit = clampf((float(life.get("night")) - 0.25) * 1.6, 0.0, 1.0)
	_nb = 0
	_nk = _stationary.submit(_contact) if _stationary!=null else 0
	# 帧率越低，歇一帧跳得越明显，每帧都算的那一圈就放大些
	var brisk := see.brisk(own)
	var ring := 30.0 * 30.0 if brisk and not see.wide else 60.0 * 60.0
	# 手机帧长时不放大那一圈（越慢越贵），外面的改成歇的那帧滑一步
	var slide := _lite and not brisk
	if slide:
		ring = 34.0 * 34.0
	_roomy = _lite and see.loose
	var brim := 27.0 if _lit > 0.0 else (24.0 if _roomy else _edge)
	var side: Array[Plane] = _sight.planes if _lite else ([] as Array[Plane])
	var cut := side.size() == 6
	var every := clampi(int(0.12 / maxf(dt, 0.001)), 1, 3)
	var side_l := side[2] if cut else Plane()
	var side_t := side[3] if cut else Plane()
	var side_r := side[4] if cut else Plane()
	var side_b := side[5] if cut else Plane()
	for i in cars.size():
		var c := cars[i]
		var due := own if _lean and c.close else dt
		var view := 0
		if _lite and c.lane >= 0 and c.fly <= 0.0:
			# 画面外的车最多三帧开一次，欠的时间一次补上；一次补的不过 0.1 秒左右，帧率低就不攒
			var here := c.xf.origin
			var rim := c.half + brim
			view = 2 if cut and (side_l.distance_to(here) > rim or side_r.distance_to(here) > rim or side_b.distance_to(here) > rim or side_t.distance_to(here) > rim) else 1
			due += c.owe
			c.owe = 0.0
			if view == 2 and (i + _tick) % every != 0:
				c.owe = due
				c.close = false
				c.put = -1
				continue
		if c.fly > 0.0:
			_tumble(c, due)
		elif c.lane >= 0:
			var far := c.xf.origin.distance_squared_to(cp)
			if view == 1 and (far <= 110.0 * 110.0 or (i + _tick) % 2 != 0) or view == 2:
				_advance(c, due, 1.0, pp, cross)
			elif view == 1:
				c.owe = due                # 远的隔一次开，时间攒着
			elif far > 110.0 * 110.0 and (i + _tick) % 2 == 0:
				pass                      # 远的隔一帧算一次
			else:
				_advance(c, due, 2.0 if far > 110.0 * 110.0 else 1.0, pp, cross)
			if c.lane >= 0 and Vector2(c.xf.origin.x - cp.x, c.xf.origin.z - cp.z).length() > radius + 30.0:
				c.lane = -1
		if c.lane < 0:
			if _lean:
				c.close = false
			if nowhere or (moved > 3 and _seeded):
				continue
			moved += 1
			_place(c, cp, 0.78 if _seeded else 0.05)
			if c.lane < 0:
				continue
			_pose(c)
			view = 0
		_emit(c, due, view)
		if _lean:
			# 没画出来的（画面外）歇的那帧不用单独开，下次一起补
			c.close = c.dotted or c.fly > 0.0 or (c.put >= 0 and c.xf.origin.distance_squared_to(pp) < ring)
			if c.dotted:
				_dots.append(c)
			elif c.close:
				_close.append(c)
			elif slide and view == 1 and c.put >= 0 and c.v > 0.3:
				_mid.append(c)
				if c.owe > 0.0:
					_slide(c, c.owe)      # 远处这回没轮到开的，也先滑到位
	race.step(own, cp, pp, cross)
	var index := cars.size()
	for c: Car in race.list:
		if c.rolling.id == 0.:
			c.rolling.setup(_metres[c.k],index)
		_emit(c, own)
		_wake = _wake or c.see > 0.0
		index+=1
	if _contact != null:
		if _contact.visible_instance_count != _nk:
			_contact.visible_instance_count=_nk
		_contact_mi.visible=_nk>0
		if _nk>0 and cp.distance_squared_to(_foot_at) > 36.0:
			_foot_at = cp
			_contact_mi.custom_aabb=AABB(cp-Vector3.ONE*96.0,Vector3.ONE*192.0)
	if _beam.visible_instance_count != _nb:
		_beam.visible_instance_count = _nb
	_beam_mi.visible = _nb > 0
	if _nb > 0 and _lit != _lum_sent:
		_lum_sent = _lit
		_beam_mat.set_shader_parameter("lum", _lit)
	_seeded = true
	# 镜头一直在盒子中间，盒子只管「永远画」。放大 8 米、挪 8 米才换，省得每帧在引擎里重挂一次
	if cp.distance_squared_to(_box_at) > 64.0:
		_box_at = cp
		_box_rev += 1
		_box = AABB(cp - Vector3(radius + 60, 80, radius + 60), Vector3(radius * 2 + 120, 160, radius * 2 + 120)).grow(8.0)
	if _nb > 0 and _beam_rev != _box_rev:
		_beam_rev = _box_rev
		_beam_mi.custom_aabb = _box
	for k in KINDS.size():
		var n := _n[k]
		if n != _was[k]:
			_was[k] = n
			_mm[k].visible_instance_count = n
			_mi[k].visible = n > 0
		if n > 0 and _boxed[k] != _box_rev:
			_boxed[k] = _box_rev
			_mi[k].custom_aabb = _box


## 开一步再摆好；会和旁边的车叠上就退回原处停住
func _advance(c: Car, dt: float, gain: float, pp: Vector3, cross: PackedVector3Array) -> void:
	var old_xf := c.xf
	var old_s := c.s
	var old_lane := c.lane
	var old_prev := c.prev
	var old_n1 := c.n1
	var old_n2 := c.n2
	if c.wait_gap < 30.0:
		c.wait_gap-=c.v*dt
	_drive(c, dt * gain, pp, cross)
	if c.lane == old_lane and c.s == old_s:
		return      # 停着没动，姿态还是原来那份
	if c.lane >= 0:
		_pose(c)
		if c.v > .0 and _blocked(c):
			c.xf=old_xf
			c.s=old_s
			c.lane=old_lane
			c.prev=old_prev
			c.n1=old_n1
			c.n2=old_n2
			c.v=0.


## 手机档歇的那帧：远处的车停在上一帧的位置。主角身边的、被掀飞的、飙车的照开，改的是自己那一格，实例表不重排
func _rest(dt: float, cp: Vector3, pp: Vector3, cross: PackedVector3Array) -> void:
	_owed += dt
	for c in _mid:
		_slide(c, c.owe + _owed)
	for c in _dots:
		_dot(c, dt, pp, cross)
	for c in _close:
		if c.fly > 0.0:
			_tumble(c, dt)
		elif c.lane >= 0:
			_advance(c, dt, 1.0, pp, cross)
		_follow(c, dt)
	if race.list.is_empty():
		race.step(dt, cp, pp, cross)
		return
	var had: Array = race.list.duplicate()
	race.step(dt, cp, pp, cross, _lite and not see.brisk(dt))
	for c: Car in had:
		if race.list.has(c):
			if c.owe > 0.0:
				_slide(c, c.owe)      # 先欠着的，只滑一步
			else:
				_follow(c, dt)
		else:
			_blank(c)


## 现在往哪开、多快。甩尾的车头和走的方向差一个 slip
func _ahead(c: Car) -> Vector3:
	var f := c.xf.basis.z
	return (f if c.slip == 0.0 else f.rotated(Vector3.UP, -c.slip)) * c.v


## 歇的那帧：照现在的车速往前滑一步，只写实例表，不改它自己的账，下一帧照常从原处补算
func _slide(c: Car, secs: float) -> void:
	if c.put < 0:
		return
	var xf := c.xf
	var d := _ahead(c) * secs
	_mm[c.k].set_instance_transform(c.put, Transform3D(xf.basis, xf.origin + d))
	if c.put_foot >= 0:
		var foot := _tread(xf, c.k)
		foot.origin += d
		_contact.set_instance_transform(c.put_foot, foot)
	if c.put_beam >= 0:
		_beam.set_instance_transform(c.put_beam, Transform3D(xf.basis, xf.origin + xf.basis.z * c.half + d))


## 歇的那帧：挡着主角的车每帧都要重新登记，不登记就没了
func _dot(c: Car, dt: float, pp: Vector3, cross: PackedVector3Array) -> void:
	if c.fly > 0.0:
		_tumble(c, dt)
	elif c.lane >= 0:
		_advance(c, dt, 1.0, pp, cross)
	if c.lane < 0 and c.fly <= 0.0:
		return
	var xf := c.xf
	c.see = See.ease(c.see, see.box(xf, c.half, _wh[c.k].x, _wh[c.k].y), dt)
	var rolling := c.rolling.sample(xf.origin, c.v, dt, c.fly>0.) if _metres[c.k]>0. else c.uv
	see.car(KINDS[c.k], xf, rolling, c.paint, maxf(c.see, 0.03))
	if c.put_foot >= 0:
		_contact.set_instance_transform(c.put_foot, _tread(xf, c.k))
	if c.put_beam >= 0:
		_beam.set_instance_transform(c.put_beam, Transform3D(xf.basis, xf.origin + xf.basis.z * c.half))


func _follow(c: Car, dt: float) -> void:
	if c.lane < 0 and c.fly <= 0.0:
		_blank(c)      # 开到头、被撞走的，下一帧才换地方重新放
		return
	if c.put < 0:
		return
	var xf := c.xf
	var rolling := c.rolling.sample(xf.origin, c.v, dt, c.fly>0.) if _metres[c.k]>0. else c.uv
	_mm[c.k].set_instance_transform(c.put, xf)
	_mm[c.k].set_instance_custom_data(c.put, Color(rolling.x, rolling.y, c.paint.x, c.paint.y))
	if c.put_foot >= 0:
		_contact.set_instance_transform(c.put_foot, _tread(xf, c.k))
	if c.put_beam >= 0:
		_beam.set_instance_transform(c.put_beam, Transform3D(xf.basis, xf.origin + xf.basis.z * c.half))


func _blank(c: Car) -> void:
	if c.put < 0:
		return
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), c.xf.origin)
	_mm[c.k].set_instance_transform(c.put, none)
	if c.put_foot >= 0:
		_contact.set_instance_transform(c.put_foot, none)
	if c.put_beam >= 0:
		_beam.set_instance_transform(c.put_beam, none)
	c.put = -1


func _tread(xf: Transform3D, k: int) -> Transform3D:
	return Transform3D(xf.basis.scaled_local(_contact_scale[k]), xf.origin + xf.basis.y * .027)


## 画一辆：挡住主角的画成网点。view = 在不在画面里：0 还没查，1 在，2 不在
func _emit(c: Car, dt: float, view := 0) -> void:
	var k := c.k
	var xf := c.xf
	var at := xf.origin
	var half := c.half
	# 离主角太远的不可能挡镜头，原来就是一层网点都没有的，直接跳过
	var dot := c.see
	var near := _see_reach + half
	if dot > 0.0 or (near > 0.0 and _see_at.distance_squared_to(at) <= near * near):
		dot = See.ease(dot, see.box(xf, half, _wh[k].x, _wh[k].y), dt)
		c.see = dot
	var rolling := c.rolling.sample(at, c.v, dt, c.fly>0.) if _metres[k]>0. else c.uv
	if _lean:
		c.put = -1
		c.put_foot = -1
		c.put_beam = -1
		c.dotted = false
		if dot > 0.0 and not _lite:
			_wake = true
	# 画面外的不出图，_edge 里留着会把影子伸进画面的。夜晚要把灯前一段路也纳入范围。
	if view == 2 or (view == 0 and _sight and not _sight.covers(at,half+(27. if _lit>0. else _edge))):
		return
	if dot < 0.03 or not see.car(KINDS[k], xf, rolling, c.paint, dot):
		var n := _n[k]
		_n[k] = n + 1
		_mm[k].set_instance_transform(n, xf)
		_mm[k].set_instance_custom_data(n, Color(rolling.x, rolling.y, c.paint.x, c.paint.y))
		if _lean:
			c.put = n
	elif _lite:
		c.dotted = true
	if _contact != null and c.fly<=0.0 and at.distance_squared_to(_last)<7056.:
		_contact.set_instance_transform(_nk, _tread(xf, k))
		if _lean:
			c.put_foot = _nk
		_nk+=1
	if _lit > 0.0 and c.fly <= 0.0:
		_beam.set_instance_transform(_nb, Transform3D(xf.basis, at + xf.basis.z * half))
		if _lean:
			c.put_beam = _nb
		_nb += 1


## 传送 / 截图：下一帧重新铺一遍
func reseed() -> void:
	_seeded = false
	_close.clear()
	_mid.clear()
	_dots.clear()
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
		_wake = true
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
