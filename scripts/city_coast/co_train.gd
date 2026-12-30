extends Node3D
## 涩谷海岸（CO-01）· 列车：三列绿白小电车沿「地面铁轨 + 天空光轨」绕全图跑，停靠五个站。
## 位置只由世界时钟算（scripts/world/world_clock.gd）：每 PERIOD 秒一圈，这一圈走哪条路由圈号的哈希挑，谁来看都是同一辆车、同一个位置，不用联机同步。
## 车厢是会动的实心物体（co_data.dyn），人站上去跟着走（_carry 把人、落脚板、镜头一起挪）；两节露天观景车专门给人站。故意不写 class_name。

const CoData := preload("res://scripts/city_coast/co_data.gd")
const Clock := preload("res://scripts/world/world_clock.gd")
const SH_LIGHT := preload("res://shaders/city_coast/co_skyrail.gdshader")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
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
const TideLine:=preload("res://scripts/city_harbor/tide_line.gd")
var tide:TideLine
var _hint: Label
var _cross_t := {}


# 联机碰撞和关卡列车共用轨道拼接及停站规则。跨房时不能沿用上一房的已推进车厢位置。
var _collision_only := false

# PF-182：查询只有走到列车跟前才要盒子，所以每次采样只写三个外接矩形，位姿和盒子等 co_data 查到那一列再算。
const REACH := 34.0                # 中间车厢到整列最远盒角：两节 26.4、盒子斜角 6.75，再留一点
const RAIL_KEYS: Array[StringName] = [&"t0", &"t1", &"t2"]
var _each_step := false            # 回退对照：同一渲染帧里补的每个物理步都重算
var _frame := -1                   # 上次采样在哪个渲染帧
var _rev := PackedInt32Array()     # 每列的位姿换过几次
var _xf_rev := PackedInt32Array()  # 每列的 xf 是按第几次的位姿算的（只有联机碰撞用）
var _rail_rev := PackedInt32Array()
var _lay := -1                     # 哪几列登记了、停没停站（每列两位）
var _slot := PackedInt32Array()    # co_data 第 k 段是第几列
var _slot_rev := PackedInt32Array()
var _lean := false                 # 手机 / 网页：离人和镜头都远的列车隔几步才挪一次
var _step := 0
var _rest := PackedInt32Array([0, 0, 0])      # 每列隔几步挪一次，见 _plan_rest
var _rest_at := Vector3.INF
var _near := true                  # 有哪列在人或镜头附近
var _moved := PackedByteArray([1, 1, 1])      # 上一步挪过，was 还不等于 xf


func _load_routes() -> bool:
	if data == null or not routes.is_empty():
		return false
	for k: String in data.head["sky"]:
		var points := data.path("sky." + k)
		if points.size() < 2:
			return false
		_edges[k] = points
	for r: Array in ROUTES:
		for key: String in r:
			if not _edges.has(key):
				return false
		routes.append(_make_route(r))
	return true


func setup_collision(coast: CoData) -> bool:
	# 联机视图只登记实心盒，不造车模，也不能在客户端用 _carry 擅自改玩家位置。
	if data != null:
		return false
	data = coast
	if not _load_routes():
		return false
	for i in TRAINS:
		var xf: Array = []
		xf.resize(CARS.size())
		trains.append({"xf": xf, "stop": false, "st": []})
	_track_changes()
	_collision_only = true
	_lean = (OS.has_feature("web") or OS.has_feature("mobile")) and not _each_step
	process_physics_priority = -60
	set_process(false)
	sample_collision(Clock.now())
	return true


func sample_collision(seconds: float) -> void:
	# 绝对世界时间允许插值、回溯和重连直接跳到同一圈，不累加帧间隔。
	if not _collision_only or not is_finite(seconds):
		return
	_sample(seconds)
	# 点名要某一刻的（建场、对照）会直接读 dyn，全部算好。
	_fill_rest()


func _fill_rest() -> void:
	for k in _slot.size():
		if data.dyn_old[k]:
			data.dyn_ready(k)


func _exit_tree() -> void:
	# 城市数据可能比列车活得久，走之前把没算的盒子补齐，后面的查询照旧有结果。
	if data != null and data.dyn_fill == _fill_solids:
		_fill_rest()


func _sample(seconds: float) -> void:
	for i in TRAINS:
		var st := state(i, seconds)
		var tr: Dictionary = trains[i]
		var was: Array = tr["st"]
		# 停站时路程不变，位姿和盒子都不用换
		if was.is_empty() or was[0] != st[0] or was[1] != st[1] or was[2] != st[2]:
			tr["st"] = st
			tr["stop"] = st[2]
			_rev[i] += 1
		if data.dyn_pose:
			_pose_cars(i)
	_solids(Vector3.ZERO, true)


func _track_changes() -> void:
	_each_step = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_rev.resize(TRAINS)
	_xf_rev.resize(TRAINS)
	_xf_rev.fill(-1)
	_rail_rev.resize(TRAINS)
	_rail_rev.fill(-1)


func _pose_cars(i: int) -> void:
	if _xf_rev[i] == _rev[i]:
		return
	_xf_rev[i] = _rev[i]
	var tr: Dictionary = trains[i]
	for c in CARS.size():
		tr["xf"][c] = _car_pose(tr["st"], c)


func setup(build: Node3D) -> void:
	name = "Trains"
	level = build.get("level")
	data = build.get("data")
	process_physics_priority = -60
	# 不允许丢失路线后改用别的站台，避免联网与场景预览选中不同位置。
	if not _load_routes():
		return
	tide=build.get("_tide")
	var fitted:=tide!=null and tide.mesh!=null
	if not fitted:
		push_error("[city-coast] 海岸电车资源未就绪")
	for i in TRAINS:
		var cars: Array = []
		for kind:int in CARS:
			var nd:=Node3D.new()
			add_child(nd)
			cars.append(nd)
		if fitted:
			tide.attach(cars[2],bool(build.get("mobile")))
		var xf: Array = []
		xf.resize(CARS.size())
		xf.fill(Transform3D.IDENTITY)
		trains.append({"cars": cars, "xf": xf, "was": xf, "s": 0.0, "route": 0, "stop": false})
	_track_changes()
	_lean = bool(build.get("mobile")) and not _each_step
	data.dyn_pose = true               # 联机时碰撞车要把每节位姿交给这套车模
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
	return _on_rail(r["s"], r["p"], s)


static func _on_rail(ss: PackedFloat32Array, pp: PackedVector3Array, s: float) -> Vector3:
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
	return _car_pose(state(i, t), car)


# 同一时刻五节车厢共享停站判定，单机和联机都从状态计算真实姿态。
func _car_pose(st: Array, car: int) -> Transform3D:
	var r: Dictionary = routes[int(st[0])]
	return _pose_on(r["s"], r["p"], r["len"], float(st[1]), car)


# 摆整列时路线只取一次，逐节直接叫这个。
static func _pose_on(ss: PackedFloat32Array, pp: PackedVector3Array, L: float, mid: float, car: int) -> Transform3D:
	var s := mid + (float(CARS.size() - 1) * 0.5 - float(car)) * PITCH
	var a := _on_rail(ss, pp, clampf(s + 4.0, 0.1, L - 0.1))
	var b := _on_rail(ss, pp, clampf(s - 4.0, 0.0, L - 0.2))
	# 一圈的头尾：后面的车厢还在上一圈的末段（都从同一条铁轨进来，往后延长就行）
	if s < 4.0:
		var d0 := (_on_rail(ss, pp, 6.0) - _on_rail(ss, pp, 0.0)).normalized()
		b = _on_rail(ss, pp, 0.0) + d0 * (s - 4.0)
		if s + 4.0 < 0.1:
			a = _on_rail(ss, pp, 0.0) + d0 * (s + 4.0)
	elif s > L - 4.0:
		var d1 := (_on_rail(ss, pp, L) - _on_rail(ss, pp, L - 6.0)).normalized()
		a = _on_rail(ss, pp, L) + d1 * (s + 4.0 - L)
		if s - 4.0 > L:
			b = _on_rail(ss, pp, L) + d1 * (s - 4.0 - L)
	var f := (a - b).normalized()
	var x := Vector3.UP.cross(f).normalized()
	return Transform3D(Basis(x, f.cross(x), f), (a + b) * 0.5)


## 手机上每列车隔几步挪一次（按位与的掩码）。160 米内和画面里 260 米内每步都挪，再远一次挪不到一个像素多点。
## 四步重算一次，人一下子窜出 20 米以上当场重算
func _plan_rest(me: Vector3) -> void:
	if (_step & 3) != 0 and me.distance_squared_to(_rest_at) < 400.0:
		return
	_rest_at = me
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_rest.fill(0)
		_near = true
		return
	var eye := cam.global_position
	var back := cam.global_basis.z
	_near = false
	for i in trains.size():
		var at := ((trains[i]["xf"] as Array)[2] as Transform3D).origin
		var v := at - eye
		var d2 := minf(v.length_squared(), at.distance_squared_to(me))
		var m := 0
		if d2 >= 25600.0:
			if v.dot(back) > 40.0:      # 整列都在镜头背后
				m = 3
			elif d2 >= 67600.0:
				m = 1 if d2 < 360000.0 else 3
		_rest[i] = m
		_near = _near or m == 0


## lean = 照 _plan_rest 排的歇。返回这一步有没有车挪了
func _place_all(first := false, lean := false) -> bool:
	_step += 1
	var t := NAN
	var any := false
	for i in trains.size():
		var idle := lean and ((_step + i) & _rest[i]) != 0
		if idle and _moved[i] == 0:
			continue
		var tr: Dictionary = trains[i]
		# 正常停站或固定摄影时位姿不动。不重复提交 4 份矩阵和 5 个节点变换。
		tr["was"] = tr["xf"]
		_moved[i] = 0
		if idle:
			continue
		if is_nan(t):
			t = now()
		var st := state(i, t)
		if not first and tr["route"]==st[0] and tr["s"]==st[1] and tr["stop"]==st[2]:
			continue
		tr["route"] = st[0]
		tr["s"] = st[1]
		tr["stop"] = st[2]
		_rev[i] += 1
		# 上一步的位姿留在 was 里给 _carry，不能原地改
		var now_xf: Array = []
		var r: Dictionary = routes[int(st[0])]
		var ss: PackedFloat32Array = r["s"]
		var pp: PackedVector3Array = r["p"]
		var L: float = r["len"]
		var mid := float(st[1])
		var cars: Array = tr["cars"]
		for c in CARS.size():
			var xf := _pose_on(ss, pp, L, mid, c)
			now_xf.append(xf)
			(cars[c] as Node3D).transform = xf
		tr["xf"] = now_xf
		if tide!=null:
			tide.pose(i,tr["cars"],routes[st[0]]["stops"],float(st[1]),bool(st[2]))
		_moved[i] = 1
		any = true
	return any


## PF-182：弱显卡手机上，三列车都离镜头 120 米以外时隔几帧才采一次。车只看时钟，走近后下一步就是准的。
var _beat := Beat.new(4)


func _near_view(pad := 120.0) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var p := cam.global_position
	for a: Vector4 in data.dyn_rect:
		if p.x > a.x - pad and p.x < a.z + pad and p.z > a.y - pad and p.z < a.w + pad:
			return true
	return false


func _physics_process(_dt: float) -> void:
	# 车只认真实时钟。掉帧时一个渲染帧补好几个物理步，时钟几乎没走，后面几步算出来是同一个位置。
	var now_frame := Engine.get_process_frames()
	var again := now_frame == _frame and not _each_step
	_frame = now_frame
	# 联机无单机 level，时钟修正和断线重连仍须在预测前刷新车厢实心盒。
	if _collision_only:
		if not again and (_beat.due(0.0) >= 0.0 or _near_view()):
			_step += 1
			if _lean and (_step & 1) == 1 and not _near_view(260.0):
				return
			_sample(Clock.now())
		return
	if level == null:
		return
	var pl: Node3D = level.get("player")
	var lean := _lean and pl != null and is_nan(freeze_t)
	var p := pl.global_position if pl != null else Vector3.ZERO
	if not again:
		if lean:
			_plan_rest(p)
		var any := _place_all(false, lean)
		if any and _mat_rail != null:
			for i in trains.size():
				if _rail_rev[i] != _rev[i]:
					_rail_rev[i] = _rev[i]
					_mat_rail.set_shader_parameter(RAIL_KEYS[i], ((trains[i]["cars"] as Array)[2] as Node3D).position)
	if pl == null:
		return
	# 三列都在 160 米外：带不到人，也没有要登记的实心盒
	if lean and not _near and _lay == 0:
		riding = Vector2i(-1, -1)
		return
	# 人只在第一步带一次，后面几步车没再动
	if not again:
		# 60 米内没有车就不会带人，不用往下算
		var close := false
		for tr: Dictionary in trains:
			close = close or not ((tr["was"] as Array)[2] as Transform3D).origin.distance_squared_to(p) > 3600.0
		if close:
			var old: Array = []
			for tr: Dictionary in trains:
				old.append(tr["was"])
			_carry(pl, old)
		else:
			riding = Vector2i(-1, -1)
	_solids(pl.global_position)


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
# 单机沿用玩家近邻过滤。联机也要查询其他席位和镜头处的车厢，不能只看本地玩家。
func _solids(p: Vector3, all_trains := false) -> void:
	var lay := 0
	for i in trains.size():
		var tr: Dictionary = trains[i]
		if not all_trains and ((tr["xf"] as Array)[2] as Transform3D).origin.distance_squared_to(p) > 4900.0:
			continue
		lay |= (2 if bool(tr["stop"]) else 1) << (i * 2)
	if lay != _lay or data.dyn_fill != _fill_solids:
		_layout(lay)
	for k in _slot.size():
		var i := _slot[k]
		if _slot_rev[k] == _rev[i]:
			continue
		_slot_rev[k] = _rev[i]
		var o: Vector3
		if _collision_only:
			var st: Array = trains[i]["st"]
			o = point_at(routes[int(st[0])], float(st[1]))
		else:
			o = ((trains[i]["xf"] as Array)[2] as Transform3D).origin
		data.dyn_rect[k] = Vector4(o.x - REACH, o.z - REACH, o.x + REACH, o.z + REACH)
		data.dyn_old[k] = 1


## 登记的列车或停站状态变了才重排各列在 dyn 里的位置（停站的观景车栏杆分成两截，盒子多几个）
func _layout(lay: int) -> void:
	_lay = lay
	_slot.clear()
	_slot_rev.clear()
	var at := PackedInt32Array([0])
	var n := 0
	for i in trains.size():
		var m := (lay >> (i * 2)) & 3
		if m == 0:
			continue
		for kind: int in CARS:
			n += (5 if m == 2 else 3) if kind == 2 else 1
		_slot.append(i)
		_slot_rev.append(-1)
		at.append(n)
	data.dyn_at = at
	data.dyn_rect.resize(_slot.size())
	data.dyn_old.resize(_slot.size())
	data.dyn.resize(n)
	data.dyn_fill = _fill_solids


## 把 co_data 第 k 段那列车的实心盒算出来。顺便把矩形收紧到刚好包住，同一帧后面的查询少进来几次
func _fill_solids(k: int) -> void:
	var i := _slot[k]
	if _collision_only:
		_pose_cars(i)
	var tr: Dictionary = trains[i]
	var out := data.dyn
	var n := data.dyn_at[k]
	# 栏杆几截按排位时的停站状态算，盒子数才和留的位置对得上
	var open := ((_lay >> (i * 2)) & 3) == 2
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in CARS.size():
		var xf: Transform3D = (tr["xf"] as Array)[c]
		var fl := Vector2(xf.basis.z.x, xf.basis.z.z)
		var u := fl.normalized()
		var sl := xf.basis.z.y / maxf(fl.length(), 0.01)
		var o := xf.origin
		lo = lo.min(Vector2(o.x, o.z))
		hi = hi.max(Vector2(o.x, o.z))
		if CARS[c] != 2:
			out[n] = PackedFloat32Array([o.x, o.z, u.x, u.y, 6.35, 1.36, o.y + ROOF, o.y + 0.35, sl])
			n += 1
			continue
		out[n] = PackedFloat32Array([o.x, o.z, u.x, u.y, 6.6, 1.36, o.y + DECK, o.y + 0.35, sl])
		n += 1
		var r := Vector2(-u.y, u.x)
		for sd: float in [-1.0, 1.0]:
			# 栏杆：开着的时候中间的口也拦住，停站才放人上下
			for seg: Array in ([[-3.65, 2.65], [3.65, 2.65]] if open else [[0.0, 6.3]]):
				var q := Vector2(o.x, o.z) + r * 1.30 * sd + u * float(seg[0])
				out[n] = PackedFloat32Array([q.x, q.y, u.x, u.y, seg[1], 0.07, o.y + DECK + 1.32 + sl * float(seg[0]), o.y + 0.8 + sl * float(seg[0]), sl])
				n += 1
	# 车厢中心到自己最远的盒角是 6.75 米
	data.dyn_rect[k] = Vector4(lo.x - 6.8, lo.y - 6.8, hi.x + 6.8, hi.y + 6.8)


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
	if tide!=null and tide.upper!=null:
		var mi:=MeshInstance3D.new()
		mi.name="SkyRail"
		mi.mesh=tide.upper
		mi.material_override=_mat_rail
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
