extends MultiMeshInstance3D
## 场景破坏的表现（2026-11-25，scripts/destruct.gd 建一个、全程复用）：打飞的方块碎块 + 留在地上的残骸。
## · 一张 MultiMesh、一次绘制调用，池子大小固定（桌面 CAP 块，手机 CAP_LITE 块）；满了先顶掉最早落定的
## · 不用物理刚体：自己算抛物线，落地弹一下、滑停，停住后留 REST 秒再缩没
## · 落地问的是关卡的地面（floor_fn：func(x, z, y) -> 这一点脚下多高），坑炸出来以后碎块会掉进坑里；每块三帧问一次，错开
## · 材质：普通材质，颜色过 MeshLib.vcol（2026-12-10 新图 / 老大世界删了，用地形那张材质的那条路跟着删了）
## 故意不写 class_name：用 preload 引用。

const CAP := 240
const CAP_LITE := 96
const GRAV := 26.0
const MAX_DT := 1.0 / 30.0
## 2026-11-25 用户：「破碎的方块，停留个一秒多一点就可以消失了，不要常驻这么久，不好看」（原来 12 秒 / 手机档 6 秒）
const REST := 1.3
const REST_LITE := 1.1
const FADE := 0.5
const FAR := 140.0             # 离镜头这么远以外的不撒碎块

static var _cube: BoxMesh
static var _plain: StandardMaterial3D

var floor_fn := Callable()
var live := 0                  # 现在池子里有几块（自检看）
var peak := 0
var spawned := 0
var sim_ms := 0.0              # 逐块模拟最慢的一帧（毫秒，自检看）

var _cap := CAP
var _st := PackedByteArray()   # 0 空 1 在飞 2 落定 3 缩没
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _w := PackedVector3Array()
var _sz := PackedVector3Array()
var _q: Array[Basis] = []
var _t := PackedFloat32Array()     # 落定后还留多久 / 缩没还剩多久
var _fy := PackedFloat32Array()    # 上次问到的地面
var _bn := PackedByteArray()
var _next := 0
var _frame := 0
## 2026-12-09 吸引点（雷神终结落点的黑洞裂缝）：[{id, p, r, k, t, eat}]。r 米里的碎块（飞着的、落定的）被往 p 拉、绕着转、越近越小，离 p eat 米以内缩没
var wells: Array = []
var eaten := 0                 # 被吸引点吞掉了几块（自检看）
var _well_id := 0
## PF-07e（R-19）：取槽 O(1)。原来 _slot 每块都从 _next 起把整个池扫一遍找空槽（没空的再扫一遍找落定的），
## 一次炸几十块就是几十 × 池大小次比较。现在规则不变（先空的 → 再最早落定的 → 全在飞就顶掉轮到的），只是不扫：
##   · _free：空槽栈（前 _free_n 个有效）。槽回到 0（缩没完 / 掉出世界 / clear）时压进去，取槽先从这里拿；
##   · _rq / _rg（队头 _rh）：进入落定 / 缩没（状态 ≥ 2）的槽按先后排队，带入队时的代号；同一槽再入队时代号 +1，
##     旧条目自动作废（被吸引点吸起来又落下、被重新占用都靠这个）。池满时从队头取「最早落定的」顶掉——文件头写的就是这条规则，
##     原来的扫描取的是 _next 之后第一个落定的，挑中哪一块会略有不同，数量、外观、留存时间都不变。
var _free := PackedInt32Array()
var _free_n := 0
var _gen := PackedInt32Array()
var _rq := PackedInt32Array()
var _rg := PackedInt32Array()
var _rh := 0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-4000.0, -200.0, -4000.0), Vector3(8000.0, 600.0, 8000.0))
	if _cube == null:
		_cube = BoxMesh.new()
		_cube.size = Vector3.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _cube


func _ready() -> void:
	name = "DestructFx"
	_cap = CAP_LITE if Vfx.lite else CAP
	multimesh.instance_count = _cap
	_st.resize(_cap)
	_p.resize(_cap)
	_v.resize(_cap)
	_w.resize(_cap)
	_sz.resize(_cap)
	_t.resize(_cap)
	_fy.resize(_cap)
	_bn.resize(_cap)
	_q.resize(_cap)
	for i in _cap:
		_st[i] = 0
		_q[i] = Basis.IDENTITY
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0.0, -500.0, 0.0)))
		multimesh.set_instance_color(i, Color(1, 1, 1, 0))
	_gen.resize(_cap)
	_reset_slots()
	set_material(null)


## 换关卡时 destruct.gd 调（一律传 null）：用普通材质。参数留着是为了不改调用方
func set_material(_m: Material) -> void:
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.roughness = 0.9
	material_override = _plain


## 全收掉（换关卡时）
func clear() -> void:
	for i in _st.size():
		if _st[i] != 0:
			_st[i] = 0
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0.0, -500.0, 0.0)))
	live = 0
	_reset_slots()


## PF-07e：按当前状态重建空槽栈（全空时按 0、1、2… 的顺序弹出，和原来从头找一致），落定队列清空。
## 只在 _ready / clear 调（这两处之后没有状态 ≥ 2 的槽）
func _reset_slots() -> void:
	var n := _st.size()
	_free.resize(n)
	_free_n = 0
	for i in range(n - 1, -1, -1):
		if _st[i] == 0:
			_free[_free_n] = i
			_free_n += 1
	_rq.clear()
	_rg.clear()
	_rh = 0


## PF-07e：槽 i 刚回到空（状态 0）
func _free_push(i: int) -> void:
	if _free_n < _free.size():
		_free[_free_n] = i
		_free_n += 1


## PF-07e：槽 i 刚进入落定 / 缩没（状态 ≥ 2）：排到落定队列尾。代号 +1 让它以前的条目作废，所以每槽最多一条有效
func _rest_push(i: int) -> void:
	_gen[i] += 1
	_rq.push_back(i)
	_rg.push_back(_gen[i])
	# 作废 / 已取走的条目攒多了就压紧一次（有效的不超过池大小，压一次 O(池大小)，均摊到每次入队是 O(1)）
	if _rh > _cap or _rq.size() - _rh > _cap * 2:
		var nq := PackedInt32Array()
		var ng := PackedInt32Array()
		for k in range(_rh, _rq.size()):
			var j := _rq[k]
			if _rg[k] == _gen[j] and _st[j] >= 2:
				nq.push_back(j)
				ng.push_back(_rg[k])
		_rq = nq
		_rg = ng
		_rh = 0


func cap() -> int:
	return _cap


func _col(c: Color) -> Color:
	# 普通材质：按渲染器转
	var o := MeshLib.vcol(c)
	return Color(o.r, o.g, o.b, 1.0)


func _floor(x: float, z: float, y: float, fallback: float) -> float:
	if floor_fn.is_valid():
		return float(floor_fn.call(x, z, y))
	return fallback


func _slot() -> int:
	# 先找空的；没有就顶掉最早落定的；全在飞就顶掉轮到的那个（PF-07e：前两步改成弹栈 / 出队，不再扫整个池，见 _free 处的说明）
	while _free_n > 0:
		_free_n -= 1
		var i := _free[_free_n]
		if _st[i] == 0:
			return i
	while _rh < _rq.size():
		var i2 := _rq[_rh]
		var g := _rg[_rh]
		_rh += 1
		if g == _gen[i2] and _st[i2] >= 2:
			return i2
	var i3 := _next
	_next = (_next + 1) % _cap
	return i3


func _near(pos: Vector3) -> bool:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	return cam == null or cam.global_position.distance_squared_to(pos) < FAR * FAR


## 放一块：pos 起点、vel 初速、size 三边长、col 颜色（sRGB）、floor_y 这一带的地面（floor_fn 问不到时用）
func chunk(pos: Vector3, vel: Vector3, size: Vector3, col: Color, floor_y: float) -> void:
	var i := _slot()
	if _st[i] == 0:
		live += 1
	_st[i] = 1
	_p[i] = pos
	_v[i] = vel
	_w[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(3.0, 11.0)
	_sz[i] = size
	_q[i] = Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU)
	_t[i] = 0.0
	_fy[i] = floor_y
	_bn[i] = 0
	multimesh.set_instance_color(i, _col(col))
	multimesh.set_instance_transform(i, Transform3D(_q[i] * Basis.from_scale(size), pos))
	spawned += 1
	peak = maxi(peak, live)


## 加一个吸引点：sec 秒内 r 米里的碎块往 p 拉，k = 拉力（米 / 秒²，离得越近越大）。返回编号（drop_well 提前收）
func well(p: Vector3, r: float, k: float, sec: float, eat := 0.9) -> int:
	_well_id += 1
	wells.append({"id": _well_id, "p": p, "r": maxf(r, 0.5), "k": k, "t": sec, "eat": eat})
	return _well_id


func drop_well(id: int) -> void:
	for i in range(wells.size() - 1, -1, -1):
		if int(wells[i]["id"]) == id:
			wells.remove_at(i)


## 这一点在哪个吸引点里（-1 = 不在）
func _well_at(p: Vector3) -> int:
	for k in wells.size():
		if p.distance_squared_to(wells[k]["p"] as Vector3) < float(wells[k]["r"]) * float(wells[k]["r"]):
			return k
	return -1


## 地面炸开：从 pos（贴地）往上往外掀起 n 块（dir = 冲击的去向，ZERO = 正上方），颜色从 cols 里挑
func burst(pos: Vector3, dir: Vector3, cols: Array, n: int, speed: float, size: float, spread := 1.0) -> void:
	if n <= 0 or cols.is_empty() or not _near(pos):
		return
	var d := dir.normalized() if dir.length_squared() > 1.0e-6 else Vector3.ZERO
	for i in n:
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var k := randf_range(0.35, 1.0)
		var v := (out * randf_range(0.25, 0.9) + Vector3.UP * randf_range(0.7, 1.35) + d * 0.9).normalized() * speed * k
		var s := size * randf_range(0.45, 1.0)
		chunk(pos + out * randf_range(0.1, 0.9) * spread + Vector3(0.0, 0.15 + s * 0.5, 0.0), v,
				Vector3(s * randf_range(0.8, 1.3), s * randf_range(0.5, 0.95), s * randf_range(0.8, 1.3)), cols[randi() % cols.size()] as Color, pos.y)


## 打掉的方块碎成块：list = [[中心, 尺寸, 颜色], ...]（世界系的大致体块），顺着 dir 飞（ZERO = 往外散），budget = 这一次最多几块
func pieces(list: Array, from: Vector3, dir: Vector3, power: float, budget: int, floor_y: float) -> void:
	if list.is_empty() or budget <= 0:
		return
	var d := dir.normalized() if dir.length_squared() > 1.0e-6 else Vector3.ZERO
	var per := maxi(budget / list.size(), 1)
	var left := budget
	for e: Array in list:
		if left <= 0:
			break
		var c: Vector3 = e[0]
		if not _near(c):
			continue
		var sz: Vector3 = e[1]
		var col: Color = e[2]
		var vol := sz.x * sz.y * sz.z
		var n := clampi(int(vol * 0.9) + 1, 1, mini(per + 2, 9))
		n = mini(n, left)
		left -= n
		var cs := clampf(pow(vol / float(n), 1.0 / 3.0), 0.28, 1.25)
		for i in n:
			var off := Vector3(randf_range(-0.5, 0.5) * sz.x, randf_range(-0.5, 0.5) * sz.y, randf_range(-0.5, 0.5) * sz.z)
			var p := c + off * 0.8
			var away := p - from
			away = away.normalized() if away.length_squared() > 1.0e-4 else Vector3.UP
			var v := (d * 1.3 + away * 0.8 + Vector3.UP * randf_range(0.25, 0.8)).normalized() * randf_range(5.0, 12.0) * clampf(power, 0.6, 1.6)
			var s := cs * randf_range(0.6, 1.1)
			chunk(p, v, Vector3(s * randf_range(0.75, 1.25), s * randf_range(0.6, 1.1), s * randf_range(0.75, 1.25)), col.darkened(randf_range(0.0, 0.18)), floor_y)


## 没法真挖的地面（主城 / 擂台 / 试剑台）：冲击点周围翻起一圈石板（歪着插在地上，留一会儿），中间再崩起几块
func rim(pos: Vector3, radius: float, cols: Array, power: float) -> void:
	if cols.is_empty() or not _near(pos):
		return
	var n := int(clampf(radius * 2.4, 5.0, 14.0) * (0.6 if Vfx.lite else 1.0))
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var rr := radius * randf_range(0.55, 1.0)
		var s := clampf(radius * randf_range(0.2, 0.36), 0.35, 1.3)
		var j := _slot()
		if _st[j] == 0:
			live += 1
		# 直接落定：往外歪着插在地上
		_st[j] = 2
		_rest_push(j)
		var fy := _floor(pos.x + out.x * rr, pos.z + out.z * rr, pos.y + 1.0, pos.y)
		_p[j] = Vector3(pos.x + out.x * rr, fy + s * 0.18, pos.z + out.z * rr)
		_v[j] = Vector3.ZERO
		_w[j] = Vector3.ZERO
		_sz[j] = Vector3(s * randf_range(0.9, 1.5), s * randf_range(0.35, 0.6), s * randf_range(0.8, 1.2))
		_q[j] = Basis(Vector3.UP, -a) * Basis(Vector3(0, 0, 1), randf_range(0.35, 0.8)) * Basis(Vector3.UP, randf_range(-0.4, 0.4))
		_t[j] = (REST_LITE if Vfx.lite else REST) * randf_range(0.8, 1.0)
		_fy[j] = fy
		_bn[j] = 9
		multimesh.set_instance_color(j, _col((cols[randi() % cols.size()] as Color).darkened(randf_range(0.0, 0.2))))
		multimesh.set_instance_transform(j, Transform3D(_q[j] * Basis.from_scale(_sz[j]), _p[j]))
		spawned += 1
	peak = maxi(peak, live)
	burst(pos, Vector3.ZERO, cols, int((5.0 if Vfx.lite else 9.0) * clampf(power, 0.6, 1.5)), 5.0 + radius, clampf(radius * 0.22, 0.3, 0.8), radius * 0.4)


func _process(dt: float) -> void:
	for k in range(wells.size() - 1, -1, -1):
		wells[k]["t"] = float(wells[k]["t"]) - dt
		if float(wells[k]["t"]) <= 0.0:
			wells.remove_at(k)
	if live <= 0:
		return
	dt = minf(dt, MAX_DT)
	_frame += 1
	var sim0 := Time.get_ticks_usec()
	var rest := REST_LITE if Vfx.lite else REST
	for i in _cap:
		var st := _st[i]
		if st == 0:
			continue
		if st == 2:
			if not wells.is_empty() and _well_at(_p[i]) >= 0:
				# 落定的也被吸起来
				_st[i] = 1
				_v[i] = Vector3(0.0, 3.0, 0.0)
				_bn[i] = 1
				st = 1
			else:
				_t[i] -= dt
				if _t[i] <= 0.0:
					_st[i] = 3
					_t[i] = FADE
				continue
		if st == 3:
			_t[i] -= dt
			if _t[i] <= 0.0:
				_st[i] = 0
				live -= 1
				_free_push(i)
				multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0.0, -500.0, 0.0)))
			else:
				var k := _t[i] / FADE
				multimesh.set_instance_transform(i, Transform3D(_q[i] * Basis.from_scale(_sz[i] * k), _p[i] - Vector3(0.0, (1.0 - k) * _sz[i].y * 0.5, 0.0)))
			continue
		var v := _v[i]
		v.y -= GRAV * dt
		var pulled := false
		if not wells.is_empty():
			var wk := _well_at(_p[i])
			if wk >= 0:
				var wl: Dictionary = wells[wk]
				var to: Vector3 = (wl["p"] as Vector3) - _p[i]
				var d := to.length()
				if d < float(wl["eat"]):
					_st[i] = 3
					_t[i] = FADE * 0.3
					eaten += 1
					_rest_push(i)      # PF-07e：缩没中也算「落定」，池满时可被顶掉（同原来的扫描）
					continue
				pulled = true
				var n := to / d
				var wr := float(wl["r"])
				var ak := float(wl["k"]) * (0.45 + 1.5 * (1.0 - d / wr))
				v.y += GRAV * dt * 0.92
				v += (n * ak + Vector3.UP.cross(n) * ak * 0.32) * dt
				# 往圈心拐（别一直绕着转）+ 限速
				var sp := v.length()
				v = v.lerp(n * sp, clampf(dt * 2.4, 0.0, 1.0)).limit_length(30.0)
				_sz[i] = _sz[i] * exp(-dt * 2.0 * (1.0 - d / wr))
				_w[i] = _w[i] * (1.0 + dt * 1.5)
		var p := _p[i] + v * dt
		var w := _w[i]
		var half := _sz[i].y * 0.5
		if v.y < 0.0 and (i + _frame) % 3 == 0:
			_fy[i] = _floor(p.x, p.z, p.y + 0.5, _fy[i])
		var fy := _fy[i]
		if p.y < fy + half and pulled:
			p.y = fy + half
			v.y = maxf(v.y, 2.5)
		elif p.y < fy + half:
			p.y = fy + half
			if v.y < -4.0 and _bn[i] < 1:
				v = Vector3(v.x * 0.55, -v.y * 0.3, v.z * 0.55)
				w *= 0.45
				_bn[i] = _bn[i] + 1
			else:
				var f := exp(-8.0 * dt)
				v = Vector3(v.x * f, 0.0, v.z * f)
				w *= exp(-12.0 * dt)
				if v.length_squared() < 0.16:
					_st[i] = 2
					_t[i] = rest * randf_range(0.7, 1.0)
					_rest_push(i)
		elif p.y < fy - 60.0:
			_st[i] = 0
			live -= 1
			_free_push(i)
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0.0, -500.0, 0.0)))
			continue
		_p[i] = p
		_v[i] = v
		_w[i] = w
		var q := _q[i]
		var wl := w.length()
		if wl > 0.01:
			q = q.rotated(w / wl, wl * dt).orthonormalized()
			_q[i] = q
		multimesh.set_instance_transform(i, Transform3D(q * Basis.from_scale(_sz[i]), p))
	sim_ms = maxf(sim_ms, float(Time.get_ticks_usec() - sim0) / 1000.0)
