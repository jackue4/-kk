extends Node3D
## 涩谷海岸（CO-01）· 街车：外圈环线（海滨大道 → 盘山 → 峠顶 → 峠道 → 东边环城大道）上靠左行驶的小车，只是气氛，不挡人、不参与碰撞。
## 位置按世界时钟算（大家看到的一样），前面有人或道口落杆时自己刹住、过后慢慢追回去。
## 以后做载具系统：路线从 co_data.path("loop") / path("road.<名>") 取，宽度、最小弯道半径、坡度在 co_data.roads()。故意不写 class_name。

const CoData := preload("res://scripts/city_coast/co_data.gd")
const Clock := preload("res://scripts/world/world_clock.gd")
const SPEED := 13.0
const LANE := 2.35
const KINDS := 5
## CL-02：城市生活建好以后换上的车（cl_cars.gd 同一批网格），最后两辆在盘山道上飙车
const DRESS := ["c_gt", "c_sedan", "c_tune", "c_kei", "r_super", "c_van", "r_cat", "c_taxi", "c_race"]
const FAST := ["r_super", "c_race"]
const FAST_V := 27.0

var build: Node3D
var path := PackedVector3Array()
var seg := 4.0
var total := 0.0
var cars: Array = []          # [圈上的起点, 方向 ±1, 车型, 落后多少米]
var _mm: Array[MultiMesh] = []
var _slot: Array[int] = []
var life: Node3D              # city_life/cl_life.gd；有了它，车换新、挡住主角的画成网点
var fast: Array = []          # 飙车的 [圈上位置, 方向, 车型, 往路中间让多少, 车速, 几成网点]
var _nm: PackedStringArray = []
var _tint: Array = []         # 每辆 [贴图偏移, 车漆, 几成网点]
var _size := {}


func setup(b: Node3D) -> void:
	name = "Traffic"
	build = b
	var d: CoData = b.get("data")
	path = d.path("loop")
	if path.is_empty():
		set_process(false)
		return
	total = float(d.head["loop"])
	seg = total / float(path.size())
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var n := 14 if bool(b.get("mobile")) else 34
	var cnt: Array[int] = [0, 0, 0, 0, 0]
	for i in n:
		var k := r.randi() % KINDS
		cars.append([total * (float(i / 2) + r.randf() * 0.5) / float(n / 2), 1.0 if i % 2 == 0 else -1.0, k, 0.0])
		_slot.append(cnt[k])
		cnt[k] += 1
	for k in KINDS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b.call("proto", "car%d" % k)
		mm.instance_count = cnt[k]
		_mm.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = b.get("mat_surf")
		mi.custom_aabb = AABB(Vector3(-2100, -10, -2100), Vector3(4200, 260, 4200))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(b.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)


## 换车：cl_life 建好以后叫一次。没有城市生活就还是原来那五种
func dress(l: Node3D) -> void:
	if cars.is_empty():
		return
	life = l
	var head: Dictionary = l.get("head")
	var see: Node3D = l.get("see")
	var cc: Object = l.get("cars")
	_size = cc.get("SIZE")
	var r := RandomNumberGenerator.new()
	r.seed = 8
	for ch in get_children():
		ch.queue_free()
	_mm.clear()
	var use := {}
	for i in cars.size():
		cars[i][2] = r.randi() % DRESS.size()
		use[int(cars[i][2])] = int(use.get(int(cars[i][2]), 0)) + 1
	for i in FAST.size():
		var d := 1.0
		fast.append([total * 0.3 - 14.0 * i, d, DRESS.find(FAST[i]), 0.0, FAST_V, 0.0])
		use[DRESS.find(FAST[i])] = int(use.get(DRESS.find(FAST[i]), 0)) + 1
	for k in DRESS.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = l.call("car_mesh", DRESS[k])
		mm.instance_count = maxi(1, int(use.get(k, 0)))
		mm.visible_instance_count = 0
		for i in mm.instance_count:
			mm.set_instance_color(i, Color.WHITE)
		see.call("add_car", DRESS[k], mm.mesh)
		_mm.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.name = DRESS[k]
		mi.multimesh = mm
		mi.material_override = l.get("mat_car")
		mi.custom_aabb = AABB(Vector3(-2100, -10, -2100), Vector3(4200, 260, 4200))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(build.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	var paint: Array = head["paint"]
	var rides: Dictionary = head["rides"]
	for i in cars.size() + fast.size():
		var nm: String = DRESS[int(cars[i][2])] if i < cars.size() else FAST[i - cars.size()]
		var t: Array = rides.get(nm, [[0.0, 0.0]])
		var u: Array = t[r.randi() % t.size()]
		var pt: Array = paint[r.randi() % paint.size()] if i < cars.size() else [float(30 * 32 + 8), 10.0]
		_tint.append([Vector2(float(u[0]), float(u[1])), Vector2(float(pt[0]), float(pt[1])), 0.0])


## 画一辆（换过车以后）
func _draw(i: int, k: int, n: PackedInt32Array, xf: Transform3D, dt: float) -> void:
	var see: Node3D = life.get("see")
	var nm: String = DRESS[k]
	var z: Vector2 = _size.get(nm, Vector2(0.95, 1.5))
	var e: Array = _tint[i]
	e[2] = see.call("ease", float(e[2]), see.call("box", xf, 2.3, z.x, z.y), dt)
	if float(e[2]) > 0.03 and bool(see.call("car", nm, xf, e[0], e[1], float(e[2]))):
		return
	_mm[k].set_instance_transform(n[k], xf)
	_mm[k].set_instance_custom_data(n[k], Color((e[0] as Vector2).x, (e[0] as Vector2).y, (e[1] as Vector2).x, (e[1] as Vector2).y))
	n[k] += 1


## 飙车的两辆：顺着环线跑，前面有慢车就压到路中间超过去，人在前面就刹
func _race(dt: float, pp: Vector3, t: float) -> void:
	for i in fast.size():
		var f: Array = fast[i]
		var d: float = f[1]
		var go := 0.0
		for c: Array in cars:
			if float(c[1]) != d:
				continue
			var gap := fposmod((float(c[0]) + d * (fmod(SPEED * t, total) - float(c[3])) - float(f[0])) * d + total * 0.5, total) - total * 0.5
			if gap > -9.0 and gap < 34.0:
				go = 2.7
				break
		var s: float = f[0]
		var a := at(s + 12.0 * d)
		var b := at(s)
		var e := at(s - 12.0 * d)
		var bend := absf(wrapf(atan2(a.x - b.x, a.z - b.z) - atan2(b.x - e.x, b.z - e.z), -PI, PI))
		var want := clampf(FAST_V * (1.0 - bend * 0.9), 13.0, FAST_V)
		var q := pp - b
		if q.length_squared() < 1600.0 and absf(q.y) < 3.0:
			var fw := (a - e).normalized()
			var al := q.dot(fw)
			if al > 0.0 and absf(q.dot(Vector3.UP.cross(fw)) - LANE + float(f[3])) < 2.2:
				want = minf(want, sqrt(maxf(al - 4.5, 0.0) * 26.0))
		f[4] = move_toward(float(f[4]), want, (9.0 if want > float(f[4]) else 18.0) * dt)
		f[3] = move_toward(float(f[3]), go, 4.0 * dt)
		f[0] = fposmod(s + d * float(f[4]) * dt, total)


func fast_pose(i: int) -> Transform3D:
	var f: Array = fast[i]
	var d: float = f[1]
	var a := at(float(f[0]) + 1.4 * d)
	var b := at(float(f[0]) - 1.4 * d)
	var fw := (a - b).normalized()
	var left := Vector3.UP.cross(fw).normalized()
	return Transform3D(Basis(left, fw.cross(left), fw), (a + b) * 0.5 + left * (LANE - float(f[3])) + Vector3(0, 0.05, 0))


func at(s: float) -> Vector3:
	var u := fposmod(s, total) / seg
	var i := int(u)
	var n := path.size()
	return path[i % n].lerp(path[(i + 1) % n], u - float(i))


func pose(i: int, t: float) -> Transform3D:
	var c: Array = cars[i]
	var dir: float = c[1]
	var s := float(c[0]) + dir * (fmod(SPEED * t, total) - float(c[3]))
	var a := at(s + 1.4 * dir)
	var b := at(s - 1.4 * dir)
	var f := (a - b).normalized()
	var left := Vector3.UP.cross(f).normalized()
	return Transform3D(Basis(left, f.cross(left), f), (a + b) * 0.5 + left * LANE + Vector3(0, 0.05, 0))


func _process(dt: float) -> void:
	var t := Clock.now()
	var lv: Node3D = build.get("level")
	var pl: Node3D = lv.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	var train: Node3D = build.get("train")
	var n := PackedInt32Array()
	n.resize(DRESS.size())
	for i in cars.size():
		var xf := pose(i, t)
		var q := pp - xf.origin
		var hold := false
		if q.length_squared() < 400.0:
			var fw := q.dot(xf.basis.z)
			hold = fw > 0.0 and fw < 15.0 and absf(q.dot(xf.basis.x)) < 2.2 and absf(q.y) < 3.0
		if not hold and xf.origin.x > 900.0 and xf.origin.z > 1040.0:
			var cx := Vector3(943.5, 6.8, 1087.0)        # 东南角道口
			var w := cx - xf.origin
			w.y = 0.0
			var ah := w.dot(xf.basis.z)
			hold = ah > 5.0 and ah < 14.0 and bool(train.call("near_crossing", cx))
		cars[i][3] = float(cars[i][3]) + SPEED * dt if hold else move_toward(float(cars[i][3]), 0.0, 3.0 * dt)
		if life != null:
			_draw(i, int(cars[i][2]), n, xf, dt)
		else:
			_mm[int(cars[i][2])].set_instance_transform(_slot[i], xf)
	if life == null:
		return
	_race(dt, pp, t)
	var race: Object = (life.get("cars") as Object).get("race")
	for i in fast.size():
		var xf := fast_pose(i)
		_draw(cars.size() + i, int(fast[i][2]), n, xf, dt)
		if xf.origin.distance_squared_to(pp) < 90000.0:
			race.call("streak", xf, 2.4, float(fast[i][4]))
	for k in DRESS.size():
		_mm[k].visible_instance_count = n[k]
