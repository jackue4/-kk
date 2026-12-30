extends Node3D
## 涩谷海岸（CO-01）· 街车：外圈环线（海滨大道 → 盘山 → 峠顶 → 峠道 → 东边环城大道）上靠左行驶的小车，只是气氛，不挡人、不参与碰撞。
## 位置按世界时钟算（大家看到的一样），前面有人或道口落杆时自己刹住、过后慢慢追回去。
## 以后做载具系统：路线从 co_data.path("loop") / path("road.<名>") 取，宽度、最小弯道半径、坡度在 co_data.roads()。故意不写 class_name。

const Sight := preload("res://scripts/city_harbor/sight.gd")
const See := preload("res://scripts/city_life/cl_see.gd")
var _sight: Sight
var _see: See                 # 换车以后才有
const Rolling := preload("res://scripts/city_harbor/rolling.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")
const Clock := preload("res://scripts/world/world_clock.gd")
const PcKeep := preload("res://scripts/pc/pc_keep.gd")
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
var _dressed: Array[MultiMeshInstance3D] = []
var _slot: Array[int] = []
var life: Node3D              # city_life/cl_life.gd；有了它，车换新、挡住主角的画成网点
var fast: Array = []          # 飙车的 [圈上位置, 方向, 车型, 往路中间让多少, 车速, 几成网点]
var _nm: PackedStringArray = []
var _tint: Array = []         # 每辆 [贴图偏移, 车漆, 几成网点]
var _size := {}
var _wh := PackedVector2Array()   # 每种车的半宽、高（_size 按 DRESS 排好）
var _n := PackedInt32Array()      # 这一帧每种画了几辆
var _was := PackedInt32Array()    # 上一帧的，没变就不写
var _turns: Array[Rolling] = []
## PF-184：Windows 原生客户端上，这几十辆车散在四公里的环线上，原来每种一个四公里的大盒子，人在市中心也要进四层影子各画一遍。
## 影子只画到 _lit 米，再远的车影子本来就看不见：近的照旧（影子一辆不少），远的另放一份不投影的，画面外的不画
const SHADE_PAD := 60.0        # 车影最多拖这么长（太阳最低的时候）
var _split := false
var _far: Array[MultiMesh] = []
var _far_mi: Array[MultiMeshInstance3D] = []
var _far_n := PackedInt32Array()
var _lo: Array[Vector3] = []   # 每种近车 / 远车这一帧的范围（近的在前，远的接在后面）
var _hi: Array[Vector3] = []
var _view: Sight
var _eye := Vector3.ZERO
var _lit2 := 0.0
# 手机：人和镜头附近都没有这些车时隔几帧算一次。0 = 每帧，1 = 隔一帧，3 = 四帧一次
var _idle := 0
var _held := 0.0
var _blank := false           # 上一回一辆都没出图


func setup(b: Node3D) -> void:
	_sight = Sight.new()      # 画面外 16 米以外的不算也不出图，影子伸不进来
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
	var see: See = l.get("see")
	_see = see
	if _sight:
		see.join_sight()
	var cc: Object = l.get("cars")
	_size = cc.get("SIZE")
	_wh.clear()
	for nm: String in DRESS:
		_wh.append(_size.get(nm, Vector2(0.95, 1.5)))
	_n.resize(DRESS.size())
	_was.resize(DRESS.size())
	_was.fill(-1)
	_split = PcKeep.on() and not bool(build.get("mobile"))
	_far.clear()
	_far_mi.clear()
	_far_n.resize(DRESS.size())
	_lo.resize(DRESS.size() * 2)
	_hi.resize(DRESS.size() * 2)
	if _split:
		_view = Sight.new()
	var r := RandomNumberGenerator.new()
	r.seed = 8
	for ch in get_children():
		ch.queue_free()
	_mm.clear()
	_dressed.clear()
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
		see.add_car(DRESS[k], mm.mesh)
		_mm.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.name = DRESS[k]
		mi.visible = false
		_dressed.append(mi)
		mi.multimesh = mm
		mi.material_override = l.get("mat_car")
		mi.custom_aabb = AABB(Vector3(-2100, -10, -2100), Vector3(4200, 260, 4200))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(build.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if bool(build.get("mobile")):      # 节点自己有盒子，不投影的不用引擎每次改动再逐辆算一遍
			mm.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
		add_child(mi)
		if _split:
			var fm := mm.duplicate() as MultiMesh
			fm.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
			var fi := mi.duplicate() as MultiMeshInstance3D
			fi.name = DRESS[k] + "_far"
			fi.multimesh = fm
			fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fi)
			_far.append(fm)
			_far_mi.append(fi)
	var paint: Array = head["paint"]
	_turns.clear()
	var rides: Dictionary = head["rides"]
	for i in cars.size() + fast.size():
		var nm: String = DRESS[int(cars[i][2])] if i < cars.size() else FAST[i - cars.size()]
		var t: Array = rides.get(nm, [[0.0, 0.0]])
		var u: Array = t[r.randi() % t.size()]
		var pt: Array = paint[r.randi() % paint.size()] if i < cars.size() else [float(30 * 32 + 8), 10.0]
		var rolling := Rolling.new()
		rolling.setup(float((l.get("wheel_metres") as Dictionary).get(nm,0.)),i)
		_turns.append(rolling)
		_tint.append([Vector2(float(u[0]), float(u[1])), Vector2(float(pt[0]), float(pt[1])), 0.0])


## 画一辆（换过车以后）
func _draw(i: int, k: int, xf: Transform3D, dt: float, speed: float) -> void:
	var e: Array = _tint[i]
	var at := xf.origin
	if _turns[i].inv_circumference>0.:
		e[0]=_turns[i].sample(at,speed,dt,false)
	if _sight and not _sight.covers(at,16.):
		e[2] = 0.
		return
	# 离主角太远的不可能挡镜头，不用问
	var dot: float = e[2]
	var near := _see.gate + 2.3
	if dot > 0.0 or (near > 0.0 and _see.chest.distance_squared_to(at) <= near * near):
		dot = See.ease(dot, _see.box(xf, 2.3, _wh[k].x, _wh[k].y), dt)
		e[2] = dot
		if dot > 0.03 and _see.car(DRESS[k], xf, e[0], e[1], dot):
			return
	var uv: Vector2 = e[0]
	var paint: Vector2 = e[1]
	var mm := _mm[k]
	var n := 0
	if _split:
		var far := at.distance_squared_to(_eye) > _lit2
		if far and not _view.covers(at, 16.0):
			return
		var b := k + (DRESS.size() if far else 0)
		_lo[b] = _lo[b].min(at)
		_hi[b] = _hi[b].max(at)
		if far:
			mm = _far[k]
			n = _far_n[k]
			_far_n[k] = n + 1
		else:
			n = _n[k]
			_n[k] = n + 1
	else:
		n = _n[k]
		_n[k] = n + 1
	mm.set_instance_transform(n, xf)
	mm.set_instance_custom_data(n, Color(uv.x, uv.y, paint.x, paint.y))


## 飙车的两辆：顺着环线跑，前面有慢车就压到路中间超过去，人在前面就刹
func _race(dt: float, pp: Vector3, lead: float) -> void:
	for i in fast.size():
		var f: Array = fast[i]
		var d: float = f[1]
		var go := 0.0
		var from: float = f[0]
		for c: Array in cars:
			if float(c[1]) != d:
				continue
			var gap := fposmod((float(c[0]) + d * (lead - float(c[3])) - from) * d + total * 0.5, total) - total * 0.5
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
	return _on(cars[i], fmod(SPEED * t, total))


## lead = 不刹车的话从起点开出去多远，全部车同一个数，一帧算一次
func _on(c: Array, lead: float) -> Transform3D:
	var dir: float = c[1]
	var s := float(c[0]) + dir * (lead - float(c[3]))
	var a := at(s + 1.4 * dir)
	var b := at(s - 1.4 * dir)
	var f := (a - b).normalized()
	var left := Vector3.UP.cross(f).normalized()
	return Transform3D(Basis(left, f.cross(left), f), (a + b) * 0.5 + left * LANE + Vector3(0, 0.05, 0))


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	# 远在 450 米外、一辆都没进画面、镜头也没怎么转：攒到 0.09 秒再算
	var none := _idle == 3 and _blank and _held < 0.09 and not _see.loose
	if _idle > 0 and c3 != null and _see.may_rest(c3, dt, -1 if none else 1, _idle):
		_held += dt
		return
	dt += _held
	_held = 0.0
	if _sight and _see != null:
		_sight = _see.sight(c3)
	elif _sight:
		_sight.update(c3)
	var lead := fmod(SPEED * Clock.now(), total)
	var lv: Node3D = build.get("level")
	var pl: Node3D = lv.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	var train: Node3D = build.get("train")
	var lean := _see != null and c3 != null and bool(build.get("mobile"))
	var eye := c3.global_position if lean else Vector3.ZERO
	var near2 := 1.0e12           # 出了图的车离镜头最近多远（平方）
	var busy := false             # 有车在人身边，要看刹不刹车
	_n.fill(0)
	if _split and life != null:
		_split_begin(lv)
	for i in cars.size():
		var c: Array = cars[i]
		var lag: float = c[3]
		# 低档：画面外、身边没人、也不在道口附近的，不会刹车也不出图，只算一个点就够
		if _sight and life != null:
			var mid := at(float(c[0]) + float(c[1]) * (lead - lag))
			var mine := mid.distance_squared_to(pp)
			busy = busy or mine < 3600.0
			if not _sight.covers(mid, 20.0) and mine > 625.0 and (mid.x < 890.0 or mid.z < 1030.0):
				if lag != 0.0:
					c[3] = move_toward(lag, 0.0, 3.0 * dt)
				_tint[i][2] = 0.0
				continue
		var xf := _on(c, lead)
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
			hold = ah > (12.0 if float(c[1]) > 0.0 else 15.5) and ah < 20.0 and bool(train.call("near_crossing", cx))      # SCN-11：斜道口两边的拦杆离交点不一样远（约 9.5 / 12.9 米），车都停在杆子外面
		if hold:
			c[3] = lag + SPEED * dt
		elif lag != 0.0:
			c[3] = move_toward(lag, 0.0, 3.0 * dt)
		if lean:
			near2 = minf(near2, xf.origin.distance_squared_to(eye))
		if life != null:
			_draw(i, int(c[2]), xf, dt, 0. if hold else SPEED)
		else:
			_mm[int(c[2])].set_instance_transform(_slot[i], xf)
	if life == null:
		return
	_race(dt, pp, lead)
	var race: Object = (life.get("cars") as Object).get("race")
	var fast2 := 1.0e12
	for i in fast.size():
		var xf := fast_pose(i)
		_draw(cars.size() + i, int(fast[i][2]), xf, dt, float(fast[i][4]))
		fast2 = minf(fast2, minf(xf.origin.distance_squared_to(pp), xf.origin.distance_squared_to(eye)))
		if xf.origin.distance_squared_to(pp) < 90000.0:
			race.call("streak", xf, 2.4, float(fast[i][4]))
	# 尾灯拖光每帧都要重报，飙车的在 300 米附近就不歇
	if not lean or busy or near2 < 32400.0 or fast2 < 102400.0:
		_idle = 0
	else:
		_idle = 3 if near2 > 202500.0 and fast2 > 490000.0 else 1
	_blank = lean
	for k in DRESS.size():
		var n := _n[k]
		_blank = _blank and n == 0
		if n != _was[k]:
			_was[k] = n
			_mm[k].visible_instance_count = n
			_dressed[k].visible = n > 0
		if _split:
			if n > 0:
				_dressed[k].custom_aabb = _box(k)
			var m := _far_n[k]
			_far[k].visible_instance_count = m
			_far_mi[k].visible = m > 0
			if m > 0:
				_far_mi[k].custom_aabb = _box(k + DRESS.size())


func _split_begin(lv: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	_view.update(cam)
	_eye = cam.global_position if cam != null else Vector3.ZERO
	var sun := lv.get("sun") as DirectionalLight3D
	var lit := sun.directional_shadow_max_distance if sun != null else 380.0
	if cam != null:      # 引擎按进深算影子到哪为止，画面角上的点实际离得更远
		var size := get_viewport().get_visible_rect().size
		var up := tan(deg_to_rad(cam.fov) * 0.5)
		var side := up * size.x / maxf(size.y, 1.0)
		lit *= sqrt(1.0 + up * up + side * side)
	lit += SHADE_PAD
	_lit2 = lit * lit
	_far_n.fill(0)
	_lo.fill(Vector3.INF)
	_hi.fill(-Vector3.INF)


## 车最长不到 12 米，四周各放 8 米
func _box(i: int) -> AABB:
	return AABB(_lo[i], _hi[i] - _lo[i]).grow(8.0)
