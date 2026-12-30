extends Node3D
## 涩谷城市生活（CL-01）· 街上和海边的小件。每种小件只有一个 MultiMesh，镜头走远一点就拿附近格子（64 米）里的那些重新装一遍，
## 画几次 = 有几种，不随件数涨。技能炸到：附近的藏掉、飞出几件打滚的；楼塌了，挂在那栋楼墙上的跟着没；首领打完一起复原。
## 只是画面，不挡人。故意不写 class_name。

const REFILL := 12.0               # 镜头动多远重装一次（米）
## 看得见多远：没写的 = 小件
const FAR := {"bl": 2, "awn": 2, "bunt": 2, "lstr": 2, "sdir": 2, "bus": 2, "truck": 2, "guard": 2, "vnet": 2, "acw": 1, "hyd": 1, "snop": 1, "sped": 1, "nb": 1, "cafe": 1, "surf0": 1, "surf1": 1, "buoy": 2, "rail": 1, "siglamp": 2}
const R_PC := [105.0, 150.0, 280.0]
const R_MB := [42.0, 60.0, 110.0]
## 手机档不画的（看不太出来、又多一次绘制）
const MB_SKIP := ["petal", "leaf", "hole", "mp_blue", "mp_big", "mp_aloe", "acf", "rack", "ubox", "snop", "ball", "mp_melon", "mp_basket", "cone", "post", "boll", "arrl", "arrr", "crate", "bike", "florist", "surf1", "vending2", "wash", "mp_green"]
const SHADOW := ["bl", "awn", "bunt", "lstr", "sdir", "bus", "truck", "guard", "fbox", "cafe", "fruit", "books", "counter", "vinyl", "loaves", "florist", "gacha", "vending", "vending2", "bikes", "moto", "bike", "nb", "surf0", "surf1", "castle", "rack"]
const Retail := preload("res://scripts/city_harbor/retail.gd")
const FLYERS := 26
const PerfFlags := preload("res://scripts/perf_flags.gd")
const FAST := 13.0                 # 镜头水平快过这个数（米 / 秒）算在飞，跑步到不了
const WIDE := 24.0                 # 飞的时候：离装入中心多远重装
const LEAD := 18.0                 # 飞的时候：装入中心放在前方多远（要小于 WIDE）
const ANY_BOX := AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))

class Kind:
	var nm := ""
	var bounded := false
	var reach := Vector3.ZERO
	var buf := PackedFloat32Array()
	var cells := {}                # 格号 → [起点, 个数]
	var own := PackedInt32Array()  # 挂在哪栋楼上（0 = 不是挂墙的）
	var mm: MultiMesh
	var mi: MultiMeshInstance3D
	var r := 100.0
	var dead := {}                 # 第几件 → 藏之前的 12 个数
	var at := Vector2(1.0e9, 0.0)
	var gap := 12.0                # 镜头离 at 多远重装（平时 = REFILL，飞的时候放大）
	var runs := PackedInt32Array() # 上次装了哪几段
	var boxes := {}                # 格号 → 整格的包围盒（只有手机档算）
	var pad := 0.0                 # 算过的件里最宽的半宽
	var dirty := true
	var radial := false
	var lv := 0
	var rad := 1.0                 # 网点半透明用：从中心算多大（0 = 太小、挡不住人）
	var mid := Vector3.ZERO
	var near := PackedVector3Array()
	var seen := Vector3(1.0e9, 0.0, 0.0)
	var see := false
	var show := false              # 投射阴影的街景或展车
	var parked := false            # 仅装饰车辆参与近地接触影

const Footprint := preload("res://scripts/city_harbor/footprint.gd")
var footprint := Footprint.new()
const ParkingContact := preload("res://scripts/city_harbor/parking_contact.gd")
var parking_contact: ParkingContact
var life: Node3D
var kinds: Array[Kind] = []
var mats: Array[ShaderMaterial] = []
var see_mats: Array[ShaderMaterial] = []      # 同样三档的看穿版（cl_see.gd 换）
var lamp_mat: ShaderMaterial       # 红绿灯的灯芯（cl_cars.gd 每帧灌哪边绿）
var _cam := Vector2(1.0e9, 0.0)
var _vel := Vector2.ZERO           # 镜头水平速度（抹平过）
var _go := Vector2.ZERO            # 往哪个方向
var _fast := false
var _stale := true                 # 可能有种类要重装
var _calm := 0.0                   # 从 _calm_at 挪开不到这么远就没有要重装的
var _calm_at := Vector2(1.0e9, 0.0)
var _old := false                  # --perf-baseline=PF-182：照旧每帧两种、不提前装
var _lean := false                 # 手机档
var _eye := Vector3(1.0e9, 0.0, 0.0)
var _eye_n := 0
var _eye_gap := 0.0
var _tread_gap := 0
var _see_use := {}                 # 第几档 → 有几种正换着看穿版
var _fly: Array = []               # [节点, 速度, 角速度, 剩几秒]
var _flying := 0
var _rng := RandomNumberGenerator.new()
var _by_own := {}                  # 楼号 → [[Kind, 第几件]…]


func setup(l: Node3D) -> void:
	life = l
	name = "Props"
	_rng.seed = 11
	var mobile: bool = l.get("mobile")
	_old = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_lean = mobile and not _old
	_eye_gap = 0.0625 if _lean else 0.0
	var head: Dictionary = l.get("head")
	var rs: Array = R_MB if mobile else R_PC
	for i in 3:
		mats.append(l.call("surf_mat", float(rs[i])))
		see_mats.append(l.call("surf_mat", float(rs[i]), true))
	# 主城信号壳已经把灯面画进自身，不要再叠一套独立灯芯。
	var city: Node = (l.get("level") as Node).get("world")
	var posts: Node = city.get("props")
	footprint.setup(self, posts, city.get("d"), mobile)
	lamp_mat = posts.get("signal_material") if posts != null else null
	var joined := lamp_mat != null
	var on_road := city.has_meta(&"hb_furniture")
	if not joined:
		lamp_mat = ShaderMaterial.new()
		lamp_mat.shader = preload("res://shaders/city_life/cl_signal.gdshader")
		lamp_mat.set_shader_parameter("srgb_in", not bool(l.get("compat")))
	var list: Dictionary = head["inst"].duplicate()
	var ret := Retail.displays(l.get_node_or_null("/root/Content"), list)
	if ret != null:
		list.merge(ret.head["inst"], true)
	for nm: String in list:
		# 带道路距离图时，方向箭头随地面绘制，斜坡上不会有重叠或漂浮。
		if on_road and (nm == "arr0" or nm == "arrl" or nm == "arrr"):
			continue
		if joined and nm == "siglamp":
			continue
		if mobile and MB_SKIP.has(nm):
			continue
		var k := Kind.new()
		var lv := int(FAR.get(nm, 0)) if not (mobile and (nm == "siglamp" or nm == "rail")) else (1 if nm == "siglamp" else 0)
		k.nm = nm
		k.r = rs[lv]
		var src: Object = ret if ret != null and ret.has_block("i."+nm) else l
		k.buf = (src.call("block", "i." + nm) as PackedByteArray).to_float32_array()
		for c: Array in list[nm]:
			k.cells[int(c[0])] = Vector2i(int(c[1]), int(c[2]))
		if bool(src.call("has_block", "o." + nm)):
			k.own = (src.call("block", "o." + nm) as PackedByteArray).to_int32_array()
			for i in k.own.size():
				var b := k.own[i]
				if b > 0:
					if not _by_own.has(b):
						_by_own[b] = []
					(_by_own[b] as Array).append([k, i])
		k.lv = lv
		_mount(k,Retail.piece(ret,l,nm,mobile))
		await l.call("step")
	if ret != null:
		ret.close()
	for i in (8 if mobile else FLYERS):
		var m := MeshInstance3D.new()
		m.visible = false
		m.material_override = l.get("mat_car")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_fly.append([m, Vector3.ZERO, Vector3.ZERO, 0.0])


func _mount(k: Kind, mesh: Mesh, label := "") -> void:
	k.mm = MultiMesh.new()
	k.mm.transform_format = MultiMesh.TRANSFORM_3D
	k.mm.use_colors = true      # 一直是白的：网页档（gl_compatibility）不带颜色通道时会把顶点色也乘成 0
	k.mm.use_custom_data = true
	k.mm.mesh = mesh
	var box := mesh.get_aabb()
	k.rad = box.size.length() * 0.5 if box.size.length() > 0.6 and box.size.y > 0.3 else 0.0
	k.mid = box.get_center()
	k.mi = MultiMeshInstance3D.new()
	k.radial = k.nm != "siglamp" and float(mats[k.lv].get_shader_parameter("fade_r")) > 0.0
	k.bounded = bool(life.get("mobile")) and k.radial
	k.reach = box.get_center().abs()+box.size*.5
	k.mi.name = k.nm
	k.mi.multimesh = k.mm
	k.mi.material_override = mats[k.lv] if k.nm != "siglamp" else lamp_mat
	k.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (SHADOW.has(k.nm) or k.show) and not bool(life.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.mi.visible = false
	# 节点自己有盒子，不投影的就别让引擎每次重传再逐件算一遍。投影的留着，灯影要靠它知道有东西变了
	if k.mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		k.mm.custom_aabb = ANY_BOX
	add_child(k.mi)
	kinds.append(k)
	_stale = true
	footprint.watch(k, label if not label.is_empty() else k.nm, box)


## 另外加一种（路边停的跑车，cl_cars 给）：rows = 每件 20 个数
func add_kind(nm: String, rows: Array, mesh: Mesh) -> void:
	var by := {}
	for e: Array in rows:
		var c := int(floorf(float(e[3]) / 64.0)) + 64 + (int(floorf(float(e[11]) / 64.0)) + 64) * 128
		if not by.has(c):
			by[c] = []
		(by[c] as Array).append(e)
	var k := Kind.new()
	k.nm = nm
	k.lv = 1
	k.show = true
	k.parked = true
	k.r = float((R_MB if bool(life.get("mobile")) else R_PC)[1])
	for c: int in by:
		k.cells[c] = Vector2i(k.buf.size() / 20, (by[c] as Array).size())
		for e: Array in by[c]:
			k.buf.append_array(PackedFloat32Array(e))
	_mount(k, mesh)


## 主角附近有哪几件（cl_see.gd 每帧轮几种问；没走远就用上次的）
func see_near(k: Kind, p: Vector3, r: float) -> void:
	if k.rad <= 0.0 or k.nm == "siglamp" or (not k.dirty and k.seen.distance_squared_to(p) < 4.0):
		return
	k.seen = p
	var near := PackedVector3Array()
	var g := r + k.rad
	var buf := k.buf
	var mid := k.mid
	var px := p.x
	var pz := p.z
	for j in range(int(floorf((pz - g) / 64.0)), int(floorf((pz + g) / 64.0)) + 1):
		for i in range(int(floorf((px - g) / 64.0)), int(floorf((px + g) / 64.0)) + 1):
			var e: Variant = k.cells.get(i + 64 + (j + 64) * 128)
			if e == null:
				continue
			var cell := e as Vector2i
			for o in range(cell.x * 20, (cell.x + cell.y) * 20, 20):
				if absf(buf[o + 3] - px) > g or absf(buf[o + 11] - pz) > g:
					continue
				near.append(Vector3(buf[o + 3] + buf[o] * mid.x + buf[o + 2] * mid.z, buf[o + 7] + buf[o + 5] * mid.y, buf[o + 11] + buf[o + 8] * mid.x + buf[o + 10] * mid.z))
	k.near = near


func see_swap(k: Kind, on: bool) -> void:
	if k.see != on and k.nm != "siglamp":
		k.see = on
		_see_use[k.lv] = int(_see_use.get(k.lv, 0)) + (1 if on else -1)
		if on:
			see_mats[k.lv].set_shader_parameter("eye", _eye)      # 没人用的时候不灌，换上之前补一次
		k.mi.material_override = see_mats[k.lv] if on else mats[k.lv]


## gap = 镜头离开 p 多远再重装。装入半径跟着放大，没到那条线之前边上不会缺件
func _refill(k: Kind, p: Vector2, gap := REFILL) -> void:
	var fresh := k.dirty
	k.at = p
	k.gap = gap
	k.dirty = false
	var r := k.r + gap + 4.0
	var rr := r * r
	var px := p.x
	var pz := p.y
	var buf := k.buf
	var cells := k.cells
	var runs := PackedInt32Array()     # 要拷的连续区间：[起, 止, …]，单位是数组下标
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var i0 := int(floorf((px - r) / 64.0))
	var i1 := int(floorf((px + r) / 64.0))
	for j in range(int(floorf((pz - r) / 64.0)), int(floorf((pz + r) / 64.0)) + 1):
		var z0 := float(j) * 64.0
		var gz := pz - clampf(pz, z0, z0 + 64.0)
		var ez := absf(pz - z0 - 32.0) + 32.0
		for i in range(i0, i1 + 1):
			var key := i + 64 + (j + 64) * 128
			var e: Variant = cells.get(key)
			if e == null:
				continue
			var x0 := float(i) * 64.0
			var gx := px - clampf(px, x0, x0 + 64.0)
			if gx * gx + gz * gz > rr:
				continue
			var cell := e as Vector2i
			var from := cell.x * 20
			var to := from + cell.y * 20
			var was := runs.size()
			# 64 m 边缘格常覆盖整条街。沿用原着色器消失半径，留足换格提前量，
			# 按连续区间拷入。没有淡出的联动灯、灯架、展车保持整格行为。
			var ex := absf(px - x0 - 32.0) + 32.0
			if not k.radial or ex * ex + ez * ez <= rr:
				runs.append(from)
				runs.append(to)
			else:
				var run := -1
				for off in range(from, to, 20):
					var x := buf[off + 3] - px
					var z := buf[off + 11] - pz
					if x * x + z * z <= rr:
						if run < 0:
							run = off
					elif run >= 0:
						runs.append(run)
						runs.append(off)
						run = -1
				if run >= 0:
					runs.append(run)
					runs.append(to)
			if k.bounded and runs.size() > was:
				var box := _cell_box(k, key, from, to)
				lo = lo.min(box.position)
				hi = hi.max(box.end)
	# 稀疏的种类挪十几米常常还是那几件，不用重传整块缓冲
	if fresh or k.parked or runs != k.runs:
		k.runs = runs
		var out := PackedFloat32Array()
		for q in range(0, runs.size(), 2):
			out.append_array(buf.slice(runs[q], runs[q + 1]))
		if k.parked and parking_contact!=null:
			parking_contact.roadside(k.nm,p,out,k.mm.mesh.get_aabb().size)
		var n := out.size() / 20
		k.mi.visible = n > 0
		if n == 0:
			return
		if k.mm.instance_count < n:
			k.mm.instance_count = n + n / 4 + 4
		out.resize(k.mm.instance_count * 20)
		k.mm.buffer = out
		k.mm.visible_instance_count = n
	elif runs.is_empty():
		return
	if k.bounded:
		# 整格的盒子按装入半径收一收，不把范围外的那半格算进来
		lo.x = maxf(lo.x, px - r - k.pad)
		lo.z = maxf(lo.z, pz - r - k.pad)
		hi.x = minf(hi.x, px + r + k.pad)
		hi.z = minf(hi.z, pz + r + k.pad)
		k.mi.custom_aabb=AABB(lo,hi-lo).grow(.72)
	else:
		k.mi.custom_aabb = AABB(Vector3(p.x - r - 64.0, -20.0, p.y - r - 64.0), Vector3(r * 2.0 + 128.0, 220.0, r * 2.0 + 128.0))


## 一格里所有件的包围盒。逐件算很贵，用到哪格算哪格、存着，重装时只合并盒子。
## 缩放消隐围绕实例原点，用变换后的八角最远范围留足边缘。藏掉的件基向量是 0，复原时要清掉重算
func _cell_box(k: Kind, key: int, from: int, to: int) -> AABB:
	var kept: Variant = k.boxes.get(key)
	if kept != null:
		return kept
	var buf := k.buf
	var reach := k.reach
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var pad := k.pad
	for i in range(from, to, 20):
		var pos := Vector3(buf[i+3],buf[i+7],buf[i+11])
		var side := Vector3(buf[i],buf[i+4],buf[i+8]).abs()*reach.x
		side += Vector3(buf[i+1],buf[i+5],buf[i+9]).abs()*reach.y
		side += Vector3(buf[i+2],buf[i+6],buf[i+10]).abs()*reach.z
		lo=lo.min(pos-side)
		hi=hi.max(pos+side)
		pad = maxf(pad, maxf(side.x, side.z))
	k.pad = pad
	var box := AABB(lo, hi - lo)
	k.boxes[key] = box
	return box


## 飞得快的时候往前多装一截：装一次管四十来米（平时十二米），前方也不会空着。
## 多装的那圈在消失半径以外，着色器缩成 0，画面不变。不按距离缩的（信号灯、行道树）和展车照旧
func _load(k: Kind, p: Vector2) -> void:
	if _fast and k.radial and not k.parked and k.mi.material_override == (see_mats[k.lv] if k.see else mats[k.lv]):
		_refill(k, p + _go * LEAD, WIDE)
	else:
		_refill(k, p)


## 镜头挪开了就补装，最急的先装，一帧最多两种。几十种常常同时到期（刚进图、刚传送、刚起飞），
## 所以按现在的速度算：排队的一帧一种装得完装不完。装不完就提前动手，再不够才一帧两种。
## 到边还有 4 米余量（_refill 多装的），这样既不挤在一帧，也不露空
func _top_up(p: Vector2, dt: float) -> void:
	if not _stale and p.distance_squared_to(_calm_at) < _calm * _calm:
		return
	var step := _vel.length() * dt
	var view := 14.0 if _fast else 5.0      # 往前看多少米内到期的
	var one: Kind = null
	var two: Kind = null
	var l1 := 1.0e6                # 照现在的方向再走几米到期，负数 = 已经过了
	var l2 := 1.0e6
	var soon := 0
	var calm := 1.0e6
	for k in kinds:
		var left := -1.0e6
		if not k.dirty:
			var q := p - k.at
			var dd := q.length_squared()
			var g := k.gap
			var room := g - sqrt(dd)
			if room < 0.0:
				left = room
			else:
				var al := q.dot(_go)
				left = sqrt(al * al + g * g - dd) - al
				calm = minf(calm, room)
		if left < view:
			soon += 1
		else:
			calm = minf(calm, left - view)
		if left < l1:
			two = one
			l2 = l1
			one = k
			l1 = left
		elif left < l2:
			two = k
			l2 = left
	var line := float(soon) * step          # 一帧一种，排完要走掉几米
	_stale = l1 < 0.0 or line > (l1 + 4.0) * 0.7
	_calm_at = p
	_calm = minf(calm, maxf(0.0, l1 + 4.0 - line / 0.7))
	if not _stale:
		return
	_load(one, p)
	if two != null and (l2 < (-2.0 if _lean else 0.0) or line > (l2 + 4.0) * 1.3):
		_load(two, p)


## 一次装完（进图 / 传送）
func fill_all(p: Vector3) -> void:
	for k: Kind in kinds:
		_refill(k, Vector2(p.x, p.z))
	_stale = true


## 缩没的那一圈以镜头为圆心，着色器只用水平位置。镜头没动不重灌，手机档挪了 0.25 米再灌
func _push_eye(p: Vector3) -> void:
	if mats.size() == _eye_n and Vector2(p.x, p.z).distance_squared_to(Vector2(_eye.x, _eye.z)) <= _eye_gap:
		return
	_eye = p
	_eye_n = mats.size()
	for m in mats:
		m.set_shader_parameter("eye", p)
	for lv: int in _see_use:
		if int(_see_use[lv]) > 0:
			see_mats[lv].set_shader_parameter("eye", p)


## 街具脚下的软影，每挪 5 米重排一次，一次要查几百个地面高度。飞的时候中心放前面一点，十米一次，
## 淡出半径 35 米以内仍然盖得住。手机档飞到 60 米以上影子早已全淡掉，不排
func _tread(p: Vector3, p2: Vector2) -> void:
	# 连着炸的时候每炸一下都要重排：手机上头一下当场排，后面的隔三帧排一次
	_tread_gap -= 1
	if _lean and footprint._last == Vector2.INF:
		if _tread_gap > 0:
			return
		_tread_gap = 3
	if _lean and footprint._data != null and p.y - footprint._data.height(p.x, p.z) > 60.0:
		return
	if _fast:
		var at: Vector2 = footprint._last
		if at.distance_squared_to(p2) > 25.0:
			at = p2 + _go * 4.8
		footprint.update(at)
	else:
		footprint.update(p2)


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	var p := c3.global_position
	var p2 := Vector2(p.x, p.z)
	_push_eye(p)
	if p2.distance_squared_to(_cam) > 90.0 * 90.0:
		_cam = p2
		_vel = Vector2.ZERO
		_fast = false
		fill_all(p)      # 传送：别一帧一种慢慢冒
	else:
		if not _old:
			_vel = _vel.lerp((p2 - _cam) / maxf(dt, 0.001), minf(1.0, dt * 8.0))
			var v2 := _vel.length_squared()
			_go = _vel / sqrt(v2) if v2 > 0.25 else Vector2.ZERO
			if (v2 > FAST * FAST) != _fast:
				_fast = not _fast
				_stale = true
		_cam = p2
		_top_up(p2, dt)
	_tread(p, p2)
	if _flying == 0:
		return
	for f: Array in _fly:
		if float(f[3]) <= 0.0:
			continue
		f[3] = float(f[3]) - dt
		var m: MeshInstance3D = f[0]
		if float(f[3]) <= 0.0:
			m.visible = false
			_flying -= 1
			continue
		f[1] = (f[1] as Vector3) + Vector3(0, -22.0 * dt, 0)
		m.position += (f[1] as Vector3) * dt
		var w: Vector3 = f[2]
		m.basis = (Basis(w.normalized(), w.length() * dt) * m.basis.orthonormalized()).scaled(Vector3.ONE * minf(1.0, float(f[3]) * 2.5))


func _hide(k: Kind, i: int) -> bool:
	if k.dead.has(i):
		return false
	var o := i * 20
	footprint.invalidate()
	k.dead[i] = k.buf.slice(o, o + 12)
	for q: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
		k.buf[o + q] = 0.0
	k.dirty = true
	_stale = true
	return true


func on_blast(c: Vector3, r: float, dir: Vector3, power: float) -> void:
	var r2 := r + 0.6
	var c0 := Vector2i(int(floorf((c.x - r2) / 64.0)), int(floorf((c.z - r2) / 64.0)))
	var c1 := Vector2i(int(floorf((c.x + r2) / 64.0)), int(floorf((c.z + r2) / 64.0)))
	for k: Kind in kinds:
		var flat := k.nm == "hole" or k.nm.begins_with("arr") or k.nm == "petal" or k.nm == "leaf" or k.nm == "siglamp"
		for j in range(c0.y, c1.y + 1):
			for i in range(c0.x, c1.x + 1):
				var e: Variant = k.cells.get(i + 64 + (j + 64) * 128)
				if e == null:
					continue
				for n in range((e as Vector2i).x, (e as Vector2i).x + (e as Vector2i).y):
					var o := n * 20
					var dx := k.buf[o + 3] - c.x
					var dz := k.buf[o + 11] - c.z
					if dx * dx + dz * dz > r2 * r2:
						continue
					var dy := k.buf[o + 7] - c.y
					if dy > r2 or dy < -r - 5.0 or k.dead.has(n):
						continue
					var xf := Transform3D(Basis(Vector3(k.buf[o], k.buf[o + 4], k.buf[o + 8]), Vector3(k.buf[o + 1], k.buf[o + 5], k.buf[o + 9]), Vector3(k.buf[o + 2], k.buf[o + 6], k.buf[o + 10])), Vector3(k.buf[o + 3], k.buf[o + 7], k.buf[o + 11]))
					_hide(k, n)
					if not flat:
						_launch(k, xf, c, dir, power)


func _launch(k: Kind, xf: Transform3D, c: Vector3, dir: Vector3, power: float) -> void:
	for f: Array in _fly:
		if float(f[3]) > 0.0:
			continue
		var m: MeshInstance3D = f[0]
		m.mesh = k.mm.mesh
		m.transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0))
		m.visible = true
		f[1] = ((xf.origin - c).normalized() * 7.0 + Vector3(0, _rng.randf_range(6.0, 11.0), 0) + dir * 4.0) * clampf(power, 0.6, 1.5)
		f[2] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 9.0 + Vector3(0.1, 0, 0)
		f[3] = _rng.randf_range(1.0, 1.6)
		_flying += 1
		return


## 楼被切掉上半截：挂在切口以上的一起没
func on_cut(b: int, cut_y: float) -> void:
	for e: Array in _by_own.get(b, []):
		var k: Kind = e[0]
		if k.buf[int(e[1]) * 20 + 7] > cut_y - 1.5:
			_hide(k, int(e[1]))


func restore() -> int:
	var n := 0
	for k: Kind in kinds:
		for i: int in k.dead:
			var s: PackedFloat32Array = k.dead[i]
			for q in 12:
				k.buf[i * 20 + q] = s[q]
			n += 1
		if not k.dead.is_empty():
			k.dead.clear()
			k.boxes.clear()
			footprint.invalidate()
			k.dirty = true
	_stale = true
	# 停放的车紧接着也要归位，让网点判断重挑一遍
	var see: Variant = life.get("see")
	if see != null:
		(see as Object).set("_park_left", 0)
	return n
