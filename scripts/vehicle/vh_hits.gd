extends RefCounted
## VH-01 载具 · 撞东西（涩谷的街景）：路上的车撞飞、擦着过去攒氮气；路边停的车、护栏、售货机、路灯、树撞散；行人躲开。
## 全是表现：不伤怪、不给东西，被撞没的街景走 city_props / cl_props 原来那套「打坏」，首领打完的场景复原会一起回来。
## 没有城市生活（life）的图里这里什么也不做。故意不写 class_name。

const HEAVY := {"c_bus": 0.55, "c_lorry": 0.40, "c_van": 0.27, "r_jeep": 0.27}      # 撞上去自己掉多少速（其余 0.18；氮气推着的时候再减半）
const FLAT := ["hole", "petal", "leaf", "siglamp", "arrl", "arrr", "castle", "ball"]
const BIG := ["bus", "truck", "vending", "vending2", "fbox", "ubox", "gacha", "crate", "r_super", "c_gt", "c_tune", "c_race", "r_cat", "r_jeep"]      # 撞上去有分量的
const CELL := 8.0
const WRECKS := 5

var ctl: Node
var level: Node3D
var life: Node3D
var _wreck: Array = []         # [MultiMeshInstance3D, 速度, 角速度, 剩几秒, 弹了几下]
var _poles: Array = []         # 撞飞的小件和灯杆 [节点, 速度, 角速度, 剩几秒]
var _near := {}                # 擦过的车 → 到什么时候之前不再算
var _t := 0.0
var _last := Vector3.INF
var _folk_t := 0.0
var _snd_t := 0.0
var _grid := {}                # 8 米格 → [[Kind, 第几件, x, y, z], …]
var _done := {}                # 已经编进 _grid 的 64 米格
var _loop_i := 0
var _scan_t := 0.0
var _car_near: Array = []      # 附近的街车 / 行人 / 停着的车：每 0.15 秒圈一次，每帧只看圈里的
var _folk_near: Array = []
var _park_near: Array = []
var _loop_hot: Array[int] = []
var _rng := RandomNumberGenerator.new()


func setup(c: Node, lv: Node3D) -> void:
	ctl = c
	level = lv


func _ready_life() -> bool:
	if life == null:
		var l: Variant = level.get("life")
		if l == null or not is_instance_valid(l) or (l as Node).get("cars") == null:
			return false
		life = l
	return is_instance_valid(life)


func tick(dt: float, on: bool) -> void:
	_t += dt
	_snd_t -= dt
	_fly(dt)
	_poles_fly(dt)
	if not _ready_life():
		return
	var s: RefCounted = ctl.get("sim")
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.15
		_scan(s)
	_cars(s, on)
	_loop_cars(s)
	var p: Vector3 = s.get("pos")
	if _last == Vector3.INF or _last.distance_to(p) > 0.55:
		_last = p
		_props(s)
	_folk(s, dt)


## 按喇叭：前面的人赶紧让开
func honk() -> void:
	if _ready_life() and life.get("folk") != null:
		var s: RefCounted = ctl.get("sim")
		(life.get("folk") as Object).call("on_blast", (s.get("pos") as Vector3) + (s.call("fwd") as Vector3) * 9.0, 2.0)


# ====================================================================
# 车
# ====================================================================

## 两个朝向的长方形（俯视）重不重叠；重叠返回 [法线（从 b 指向 a）, 深度]
static func _sat(pa: Vector2, fa: Vector2, ha: Vector2, pb: Vector2, fb: Vector2, hb: Vector2) -> Array:
	var d := pa - pb
	var best := 1.0e9
	var bn := Vector2.ZERO
	for ax: Vector2 in [fa, fa.orthogonal(), fb, fb.orthogonal()]:
		var ra := absf(fa.dot(ax)) * ha.y + absf(fa.orthogonal().dot(ax)) * ha.x
		var rb := absf(fb.dot(ax)) * hb.y + absf(fb.orthogonal().dot(ax)) * hb.x
		var o := ra + rb - absf(d.dot(ax))
		if o <= 0.0:
			return []
		if o < best:
			best = o
			bn = ax * (1.0 if d.dot(ax) >= 0.0 else -1.0)
	return [bn, best]


func _scan(s: RefCounted) -> void:
	var p: Vector3 = s.get("pos")
	var r := 12.0 + float(s.call("speed")) * 0.17
	var r2 := (r + 4.0) * (r + 4.0)
	var cc: Object = life.get("cars")
	_car_near.clear()
	for list: Array in [cc.get("cars"), (cc.get("race") as Object).get("list")]:
		for c: Object in list:
			var o := (c.get("xf") as Transform3D).origin
			if (o.x - p.x) * (o.x - p.x) + (o.z - p.z) * (o.z - p.z) < r2:
				_car_near.append(c)
	_folk_near.clear()
	var fk: Variant = life.get("folk")
	if fk != null and is_instance_valid(fk):
		for w: Object in (fk as Object).get("folk"):
			var o: Vector3 = w.get("pos")
			if (o.x - p.x) * (o.x - p.x) + (o.z - p.z) * (o.z - p.z) < r * r:
				_folk_near.append(w)
	_park_near.clear()
	var cp: Variant = (level.get("world") as Object).get("props")
	if cp != null:
		for cs: Dictionary in (cp as Object).get("_car_st"):
			var o: Vector3 = cs["p"]
			if (o.x - p.x) * (o.x - p.x) + (o.z - p.z) * (o.z - p.z) < r * r:
				_park_near.append(cs)


func _cars(s: RefCounted, on: bool) -> void:
	if _car_near.is_empty():
		return
	var cc: Object = life.get("cars")
	var p: Vector3 = s.get("pos")
	var b: Vector3 = (s.get("t") as Dictionary)["box"]
	var kinds: Array = cc.get("KINDS")
	var size: Dictionary = cc.get("SIZE")
	for list: Array in [_car_near]:
		for c: Object in list:
			if int(c.get("lane")) < 0 or float(c.get("fly")) > 0.0:
				continue
			var xf: Transform3D = c.get("xf")
			var dx := xf.origin.x - p.x
			var dz := xf.origin.z - p.z
			var r := b.y + float(c.get("half")) + 2.2
			if dx * dx + dz * dz > r * r or absf(xf.origin.y - p.y) > 2.2:
				continue
			var nm: String = kinds[int(c.get("k"))]
			var z: Vector2 = size.get(nm, Vector2(0.95, 1.5))
			if _touch(s, nm, xf, Vector2(z.x, float(c.get("half"))), xf.basis.z * float(c.get("v")), c.get("uv"), c.get("paint"), c.get_instance_id(), on):
				c.set("lane", -1)      # 车流那边当它开走了，会在远处另放一辆


## 外圈环线上的车（co_traffic.gd）：位置按时钟算的，每帧只看几辆
func _loop_cars(s: RefCounted) -> void:
	var cv: Variant = level.get("coast_view")
	if cv == null or not is_instance_valid(cv):
		return
	var tr: Variant = (cv as Node).get("traffic")
	var p: Vector3 = s.get("pos")
	if tr == null or not is_instance_valid(tr) or maxf(absf(p.x), absf(p.z)) < 880.0:
		return
	var tn: Object = tr
	var cars: Array = tn.get("cars")
	var tint: Array = tn.get("_tint")
	if cars.is_empty() or tint.size() < cars.size():
		return
	var b: Vector3 = (s.get("t") as Dictionary)["box"]
	var dress: Array = tn.get("DRESS")
	var size: Dictionary = tn.get("_size")
	var now: float = preload("res://scripts/world/world_clock.gd").now()
	var ids := _loop_hot.duplicate()
	for q in 5:
		_loop_i = (_loop_i + 1) % cars.size()
		if not ids.has(_loop_i):
			ids.append(_loop_i)
	_loop_hot.clear()
	for i: int in ids:
		var xf: Transform3D = tn.call("pose", i, now)
		var d := xf.origin.distance_to(p)
		if d > 75.0:
			continue
		_loop_hot.append(i)
		if d > b.y + 5.0:
			continue
		var nm: String = dress[int((cars[i] as Array)[2])]
		var z: Vector2 = size.get(nm, Vector2(0.95, 1.5))
		if _touch(s, nm, xf, Vector2(z.x, 2.3), xf.basis.z * 13.0, (tint[i] as Array)[0], (tint[i] as Array)[1], 900000 + i, true):
			(cars[i] as Array)[3] = float((cars[i] as Array)[3]) + 420.0      # 退到四百米后面去，慢慢再追上来


## 碰上一辆：true = 撞飞了
func _touch(s: RefCounted, nm: String, xf: Transform3D, hb: Vector2, ov: Vector3, uv: Vector2, paint: Vector2, id: int, on: bool) -> bool:
	var p: Vector3 = s.get("pos")
	var f: Vector3 = s.call("fwd")
	var b: Vector3 = (s.get("t") as Dictionary)["box"]
	var v: Vector3 = s.get("vel")
	var rel := Vector3(v.x - ov.x, 0.0, v.z - ov.z)
	var of := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
	var hit := _sat(Vector2(p.x, p.z), Vector2(f.x, f.z), Vector2(b.x, b.y), Vector2(xf.origin.x, xf.origin.z), of, hb)
	if hit.is_empty():
		# 没碰上但贴得很近、又快：擦车
		if on and rel.length() > 17.0 and float(_near.get(id, 0.0)) < _t:
			var m := _sat(Vector2(p.x, p.z), Vector2(f.x, f.z), Vector2(b.x + 0.95, b.y), Vector2(xf.origin.x, xf.origin.z), of, hb)
			if not m.is_empty():
				_near[id] = _t + 2.5
				s.call("gain", 0.05, 0.22)
				preload("res://scripts/sfx.gd").play("whoosh_fist", -9.0, 0.8)
		return false
	var n2: Vector2 = hit[0]
	var n := Vector3(n2.x, 0.0, n2.y)
	var vn := -rel.dot(n)
	if vn < 0.8:
		# 轻轻顶着：挤开
		s.set("pos", p + n * minf(float(hit[1]), 0.12))
		return false
	var m := clampf(float(HEAVY.get(nm, 0.18)) * 1.4 / float((s.get("t") as Dictionary)["mass"]), 0.03, 0.7) * (0.5 if float(s.call("boost_k")) > 0.0 else 1.0)      # 重车撞过去几乎不掉速，小车吃亏
	# 顺着车头的那份照减，横着的只留一点：撞上街车是「顶开它继续冲」，不会被弹出路面
	var dv := n * vn * m
	var along := f * dv.dot(f)
	var fs := v.dot(f)
	var df := dv.dot(f)
	if fs > 0.0 and df < -fs * 0.8:      # 再重也只是顿一下，不会被弹成倒车
		along = f * -fs * 0.8
	s.call("bump", along + (dv - along) * 0.35, 1.0)
	if ctl.get("log_hits"):
		print("[vh] 撞 %s 相对 %.0f 米/秒，车速 %.0f → %.0f" % [nm, vn, fs * 3.6, float(s.call("fspeed")) * 3.6])
	s.set("contact", 0.1)
	var at := xf.origin + n * (hb.x + 0.2) + Vector3(0, 0.7, 0)
	var up := clampf(vn * (0.30 - 0.18 * m), 1.5, 11.0)
	_throw(nm, xf, uv, paint, ov * 0.6 - n * vn * (1.15 - 0.45 * m) + Vector3(0, up, 0), vn)
	_boom(s, at, -n, vn, paint)
	if vn > 8.0:
		s.call("gain", 0.06, 0.30)
	if vn > 20.0:
		preload("res://scripts/combat.gd").slowmo(0.30, 0.05, 0.12)      # 狠的一下顿一拍
	ctl.set("smashed", int(ctl.get("smashed")) + 1)
	if life.get("folk") != null:
		(life.get("folk") as Object).call("on_blast", at, 1.0)
	return true


func _boom(s: RefCounted, at: Vector3, dir: Vector3, k: float, paint := Vector2.ZERO) -> void:
	var fx: Node3D = ctl.get("fx")
	var rig: CameraRig = ctl.get("rig")
	var v: Vector3 = s.get("vel")
	var gy := (s.get("pos") as Vector3).y
	var col := Color(0.9, 0.9, 0.94)
	if paint.y > 0.5:
		var g := fmod(paint.x, 32.0)
		col = Color((paint.x - g) / 32.0 / 31.0, g / 31.0, (paint.y - 1.0) / 31.0)
	fx.call("sparks", at, (dir + v.normalized()).normalized(), clampi(int(k * 0.9), 4, 24), 6.0 + k * 0.5, Color(1.0, 0.66, 0.22), gy)
	fx.call("chips", at, (dir + Vector3(0, 0.6, 0)).normalized(), clampi(int(k * 0.6), 4, 16), 4.0 + k * 0.3, [col, col.darkened(0.3), Color(0.16, 0.18, 0.24), Color(0.75, 0.90, 1.0)], 0.17, gy)
	fx.call("glow", at, 2.2, 0.12, Color(1.0, 0.75, 0.35, clampf(k * 0.03, 0.1, 0.7)))
	rig.add_trauma(clampf(k * 0.020, 0.06, 0.55))
	if _snd_t <= 0.0:
		_snd_t = 0.07
		(ctl.get("snd") as Node).call("play", "crash" if k > 11.0 else "bump", clampf(-13.0 + k * 0.35, -13.0, -3.0), 1.0)


## 撞飞的车：从车流里拿出来自己翻（带换色的实例数据，所以用只有一件的 MultiMesh）
func _throw(nm: String, xf: Transform3D, uv: Vector2, paint: Vector2, v: Vector3, k: float) -> void:
	var e: Array = []
	if _wreck.size() < WRECKS:
		var mi := MultiMeshInstance3D.new()
		mi.material_override = life.get("mat_car")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(life.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		level.add_child(mi)
		e = [mi, v, Vector3.ZERO, 0.0, 0]
		_wreck.append(e)
	else:
		for q: Array in _wreck:
			if e.is_empty() or float(q[3]) < float(e[3]):
				e = q
	var mi2: MultiMeshInstance3D = e[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = life.call("car_mesh", nm)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(uv.x, uv.y, paint.x, paint.y))
	mi2.multimesh = mm
	mi2.global_transform = xf
	mi2.visible = true
	e[1] = v
	e[2] = (Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.0, 1.0)) + Vector3.UP.cross(v.normalized()) * 0.9) * clampf(k * 0.20, 0.6, 6.0)
	e[3] = 5.5
	e[4] = 0


func _fly(dt: float) -> void:
	var fx: Node3D = ctl.get("fx")
	for e: Array in _wreck:
		if float(e[3]) <= 0.0:
			continue
		var mi: MultiMeshInstance3D = e[0]
		e[3] = float(e[3]) - dt
		if float(e[3]) <= 0.0:
			mi.visible = false
			continue
		var v: Vector3 = e[1]
		var w: Vector3 = e[2]
		v.y -= 22.0 * dt
		var p := mi.global_position + v * dt
		var b := mi.global_basis.orthonormalized()
		if w.length_squared() > 0.01:
			b = (Basis(w.normalized(), w.length() * dt) * b).orthonormalized()
		# 翻着的时候按歪了多少垫高，不把车埋进地里
		var up := b.y.y
		var fy := float(level.call("floor_at", p.x, p.z, p.y + 0.6)) + (0.0 if up > 0.9 else (1.35 if up < -0.6 else 0.85 * (1.0 - absf(up)) + maxf(-up, 0.0) * 1.35))
		if p.y - fy < -3.0:      # 撞楼上了
			p -= v * dt
			v = Vector3(-v.x * 0.3, v.y, -v.z * 0.3)
			fy = minf(fy, p.y)
		if p.y < fy:
			p.y = fy
			if v.y < -3.5 and int(e[4]) < 4:
				e[4] = int(e[4]) + 1
				if fx != null:
					fx.call("sparks", p, Vector3(v.x, 0.0, v.z).normalized() * 0.6 + Vector3.UP * 0.4, 7, 6.0, Color(1.0, 0.62, 0.2), p.y)
				v = Vector3(v.x * 0.72, -v.y * 0.34, v.z * 0.72)
				w *= 0.66
			else:
				var g := exp(-2.4 * dt)
				v = Vector3(v.x * g, 0.0, v.z * g)
				w *= exp(-6.0 * dt)
				if w.length() < 0.8:      # 快停了：四轮着地或者肚皮朝天，别立着
					w = Vector3.ZERO
					var flat := Basis.looking_at(Vector3(b.z.x, 0.0, b.z.z).normalized() * -1.0, Vector3.UP) if Vector2(b.z.x, b.z.z).length() > 0.1 else Basis.IDENTITY
					if up < 0.0:
						flat = flat * Basis(Vector3.BACK, PI)
					b = b.slerp(flat, 1.0 - exp(-9.0 * dt)).orthonormalized()
		var sc := minf(1.0, float(e[3]) * 3.0)
		mi.global_transform = Transform3D(b.scaled(Vector3.ONE * sc), p)
		e[1] = v
		e[2] = w


# ====================================================================
# 街边的东西
# ====================================================================

## 把这一片 64 米格里够得着的小件编进 8 米格（开到哪儿编到哪儿）
func _index(cx: int, cz: int) -> void:
	var key := cx + 64 + (cz + 64) * 128
	if _done.has(key):
		return
	_done[key] = true
	for k: Object in (life.get("props") as Object).get("kinds"):
		var nm: String = k.get("nm")
		if FLAT.has(nm) or nm.begins_with("surf"):
			continue
		var e: Variant = (k.get("cells") as Dictionary).get(key)
		if e == null:
			continue
		var buf: PackedFloat32Array = k.get("buf")
		var own: PackedInt32Array = k.get("own")
		for n in range((e as Vector2i).x, (e as Vector2i).x + (e as Vector2i).y):
			if n < own.size() and own[n] > 0:
				continue      # 挂在楼上的
			var x := buf[n * 20 + 3]
			var y := buf[n * 20 + 7]
			var z := buf[n * 20 + 11]
			var g := Vector2i(int(floorf(x / CELL)), int(floorf(z / CELL)))
			if not _grid.has(g):
				_grid[g] = []
			(_grid[g] as Array).append([k, n, x, y, z])


func _props(s: RefCounted) -> void:
	var v: Vector3 = s.get("vel")
	var sp := Vector2(v.x, v.z).length()
	if sp < 4.0:
		return
	var p: Vector3 = s.get("pos")
	var f: Vector3 = s.call("fwd")
	var l: Vector3 = s.call("left")
	var b: Vector3 = (s.get("t") as Dictionary)["box"]
	var pr: Object = life.get("props")
	for q: float in [-6.0, 24.0]:      # 脚下这格和前面那格
		var a := p + v.normalized() * q
		_index(int(floorf(a.x / 64.0)), int(floorf(a.z / 64.0)))
	var c0 := Vector2i(int(floorf((p.x - 4.0) / CELL)), int(floorf((p.z - 4.0) / CELL)))
	var c1 := Vector2i(int(floorf((p.x + 4.0) / CELL)), int(floorf((p.z + 4.0) / CELL)))
	var dir := v / maxf(sp, 0.1)
	for gz in range(c0.y, c1.y + 1):
		for gx in range(c0.x, c1.x + 1):
			var ls: Variant = _grid.get(Vector2i(gx, gz))
			if ls == null:
				continue
			for e: Array in ls:
				var dx := float(e[2]) - p.x
				var dz := float(e[4]) - p.z
				var k: Object = e[0]
				var rad := minf(float(k.get("rad")) * 0.45, 1.0)
				if absf(dx * l.x + dz * l.z) > b.x + rad or absf(dx * f.x + dz * f.z) > b.y + 0.2 + rad:
					continue
				var dy := float(e[3]) - p.y
				if dy > 1.2 or dy < -1.2 or (k.get("dead") as Dictionary).has(int(e[1])):
					continue
				var buf: PackedFloat32Array = k.get("buf")
				var o := int(e[1]) * 20
				var xf := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
				if not bool(pr.call("_hide", k, int(e[1]))):
					continue
				_toss((k.get("mm") as MultiMesh).mesh, life.get("mat_car"), xf, dir, sp)
				var big := BIG.has(str(k.get("nm")))
				_smash(s, Vector3(float(e[2]), float(e[3]) + 0.6, float(e[4])), dir, sp, big)
	_street(s, p, f, l, b, dir, sp)


func _smash(s: RefCounted, at: Vector3, dir: Vector3, sp: float, big: bool) -> void:
	var ms := float((s.get("t") as Dictionary)["mass"])
	s.call("bump", Vector3.ZERO, 1.0 - (0.12 if big else 0.015) * clampf(1.4 / ms, 0.4, 1.7))
	ctl.set("smashed", int(ctl.get("smashed")) + 1)
	_boom(s, at, dir, minf(sp * (0.45 if big else 0.22), 22.0))


## 城里原有的一套（city_props.gd）：树、路灯、红绿灯、绿篱；路边停着的车
func _street(s: RefCounted, p: Vector3, f: Vector3, l: Vector3, b: Vector3, dir: Vector3, sp: float) -> void:
	var cp: Object = (level.get("world") as Object).get("props")
	if cp == null:
		return
	if not bool(cp.get("_blast_ready")):
		cp.call("_build_blast_index")
	var ks: Dictionary = cp.get("_kinds")
	var gr: Dictionary = cp.get("_blast_kind_grid")
	for nm: String in ks:
		var kd: Dictionary = ks[nm]
		var pts: PackedVector3Array = kd["pts"]
		var alive: PackedByteArray = kd["alive"]
		for i: int in (cp.call("_blast_cands", gr.get(nm, {}), p, b.y + 1.0) as PackedInt32Array):
			if alive[i] == 0:
				continue
			var q := pts[i]
			var dx := q.x - p.x
			var dz := q.z - p.z
			if absf(dx * l.x + dz * l.z) > b.x + 0.25 or absf(dx * f.x + dz * f.z) > b.y + 0.35 or absf(q.y - p.y) > 2.0:
				continue
			alive[i] = 0
			kd["alive"] = alive
			_prop_off(cp, nm, kd["mm"], i, q, dir, sp)
			_smash(s, q + Vector3(0, 0.8, 0), dir, sp, nm != "hedge")
	for cs: Dictionary in _park_near:
		var q: Vector3 = cs["p"]
		if absf(q.x - p.x) > 5.0 or absf(q.z - p.z) > 5.0 or absf(q.y - p.y) > 2.0 or bool(cs["fly"]):
			continue
		var bz := (cs["q"] as Basis).z
		var hit := _sat(Vector2(p.x, p.z), Vector2(f.x, f.z), Vector2(b.x, b.y), Vector2(q.x, q.z), Vector2(bz.x, bz.z).normalized(), Vector2(0.9, 2.1))
		if hit.is_empty():
			continue
		if not cs.has("p0"):      # 原来停在哪：复原用（同 city_props.on_blast）
			cs["p0"] = cs["p"]
			cs["q0"] = cs["q"]
		cs["v"] = dir * sp * 0.75 + Vector3(0, clampf(sp * 0.22, 2.0, 8.0), 0)
		cs["w"] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * clampf(sp * 0.12, 1.0, 5.0)
		cs["fly"] = true
		cp.set("_cars_flying", true)
		_smash(s, q + Vector3(0, 0.7, 0), dir, sp, true)


## 撞掉一件：树 = 一蓬叶子（不用老的大方块碎片），灯杆整根飞出去
func _prop_off(cp: Object, nm: String, mm: MultiMesh, i: int, q: Vector3, dir: Vector3, sp: float) -> void:
	var fx: Node3D = ctl.get("fx")
	var xf := mm.get_instance_transform(i)
	cp.call("_hide", mm, i)
	if nm == "tree" or nm == "hedge":
		var pink := _rng.randf() < 0.35
		var cols := [Color(0.98, 0.72, 0.82), Color(1.0, 0.82, 0.88), Color(0.93, 0.55, 0.70)] if pink else [Color(0.45, 0.74, 0.28), Color(0.62, 0.84, 0.34), Color(0.30, 0.58, 0.24)]
		for k in (3 if nm == "tree" else 1):
			fx.call("chips", q + Vector3(0, 1.0 + 1.3 * k, 0) + dir * 0.8, dir * 0.7 + Vector3(0, 0.25, 0), 12, 5.0 + sp * 0.18, cols, 0.26, q.y)
		for k in 4:
			fx.call("smoke", q + Vector3(_rng.randf_range(-0.6, 0.6), 0.3, _rng.randf_range(-0.6, 0.6)), dir * sp * 0.12 + Vector3(0, 0.8, 0), 0.6, 2.0, 0.7, Color(0.86, 0.80, 0.70, 0.55), q.y)
		return
	if mm.mesh != null:
		_toss(mm.mesh, cp.get("_prop_mat"), xf, dir, sp, 0.7)


## 撞散的小件：往前、往两边低低地飞出去（往上飞会糊在镜头前面）。wild = 打滚多厉害
func _toss(mesh: Mesh, mat: Material, xf: Transform3D, dir: Vector3, sp: float, wild := 1.0) -> void:
	if _poles.size() >= (8 if bool(life.get("mobile")) else 18):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(mi)
	mi.global_transform = xf
	var l: Vector3 = (ctl.get("sim") as RefCounted).call("left")
	var p: Vector3 = (ctl.get("sim") as RefCounted).get("pos")
	var sd := signf((xf.origin - p).dot(l))
	var v := dir * sp * _rng.randf_range(0.75, 1.15) + l * (sd if sd != 0.0 else 1.0) * _rng.randf_range(2.5, 7.0) + Vector3(0, _rng.randf_range(1.5, 3.5) + sp * 0.04, 0)
	var w := (Vector3.UP.cross(dir) * 1.6 + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1.5, 1.5), _rng.randf_range(-1, 1))) * (1.2 + sp * 0.06) * wild
	_poles.append([mi, v, w, _rng.randf_range(1.2, 1.8)])


func _poles_fly(dt: float) -> void:
	for i in range(_poles.size() - 1, -1, -1):
		var e: Array = _poles[i]
		var mi: MeshInstance3D = e[0]
		e[3] = float(e[3]) - dt
		if float(e[3]) <= 0.0:
			mi.queue_free()
			_poles.remove_at(i)
			continue
		var ev := (e[1] as Vector3) + Vector3(0, -20.0 * dt, 0)
		if mi.global_position.y < float(level.call("ground", mi.global_position.x, mi.global_position.z)) and ev.y < 0.0:
			ev = Vector3(ev.x * 0.6, -ev.y * 0.3, ev.z * 0.6)
			e[2] = (e[2] as Vector3) * 0.6
		e[1] = ev
		var w: Vector3 = e[2]
		var b := Basis(w.normalized(), w.length() * dt) * mi.global_basis
		mi.global_transform = Transform3D(b if float(e[3]) > 0.3 else b.scaled(Vector3.ONE * maxf(1.0 - dt * 7.0, 0.1)), mi.global_position + (e[1] as Vector3) * dt)


# ====================================================================
# 行人：远远看见就跑，来不及的往旁边一跳 —— 车碰不到人
# ====================================================================

func _folk(s: RefCounted, dt: float) -> void:
	var fk: Variant = life.get("folk")
	if fk == null or not is_instance_valid(fk):
		return
	var v: Vector3 = s.get("vel")
	var sp := Vector2(v.x, v.z).length()
	var p: Vector3 = s.get("pos")
	_folk_t -= dt
	if _folk_t <= 0.0 and sp > 8.0:
		_folk_t = 0.30
		(fk as Object).call("on_blast", p + v * 0.55, 1.0)
	if sp < 1.0:
		return
	var f: Vector3 = s.call("fwd")
	var l: Vector3 = s.call("left")
	var b: Vector3 = (s.get("t") as Dictionary)["box"]
	for w: Object in _folk_near:
		var q: Vector3 = w.get("pos")
		var dx := q.x - p.x
		var dz := q.z - p.z
		if dx * dx + dz * dz > 36.0 or absf(q.y - p.y) > 2.0 or not bool(w.get("live")):
			continue
		var x := dx * l.x + dz * l.z
		var z := dx * f.x + dz * f.z
		if absf(x) < b.x + 0.55 and z > -b.y - 0.3 and z < b.y + 0.5 + sp * 0.06:
			var sd := 1.0 if x >= 0.0 else -1.0
			w.set("pos", q + l * sd * minf(b.x + 0.75 - absf(x), 9.0 * dt + 0.10))
