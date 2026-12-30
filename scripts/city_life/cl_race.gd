extends Node3D
## 涩谷城市生活（CL-02）· 飙车：隔一阵有两三辆跑车从附近的街上冲过来 —— 直道踩到 30 米 / 秒、在车流里左右钻、看见人往旁边让、
## 路口甩尾过弯，红灯并排停在最前面，绿灯一起冲出去。路线用 cl_cars.gd 的车道图，车也由它画；这里管怎么开、尾灯拖光、轮胎烟和引擎声。
## 只是画面：不撞人、不参与碰撞、不联网。外圈盘山道上的那两辆在 city_coast/co_traffic.gd，拖光也交给这里画。故意不写 class_name。

const CAST := ["r_super", "c_race", "c_gt", "c_tune"]
const TOP := 30.0
const TURN_V := 13.5
const SIDE := 2.7                  # 超车往路中间让多少（米）
const PUFFS := 40
const STREAKS := 10
## 车漆：亮的
const PAINT := [Color(0.98, 0.26, 0.30), Color(0.16, 0.62, 0.95), Color(1.0, 0.80, 0.16), Color(0.98, 0.98, 0.99), Color(0.10, 0.78, 0.66), Color(0.98, 0.48, 0.66), Color(0.55, 0.40, 0.94), Color(1.0, 0.52, 0.16)]

var cars: Node3D                   # cl_cars.gd
var life: Node3D
var list: Array = []               # 正在飙的（cl_cars.Car）
var route := PackedInt32Array()    # 这一拨走哪些车道
var wait := 5.0                    # 再过几秒来下一拨
var runs := 0
var top_v := 0.0                   # 这一拨最快开到多少（自检用）
var _turn := PackedFloat32Array()
var _wide_c := {}                  # 车道号 → 右边（往路中间）SIDE 米还是不是路面（超车 / 并排能不能用，算一次存着）
var _rng := RandomNumberGenerator.new()
var _age := 0.0
var _puff: MultiMesh
var _puff_mi: MultiMeshInstance3D
var _pf: Array = []                # [位置, 速度, 还剩, 总, 大小]
var _pn := 0
var _st: MultiMesh
var _st_mi: MultiMeshInstance3D
var _sn := 0
var _snd: AudioStreamPlayer3D
var lite := false                  # 手机 / 网页触屏（cl_cars 给）
var _puffs := false                # 还有烟没散
var _box_at := Vector3(1.0e6, 0.0, 0.0)      # 盒子按哪儿放的，镜头挪 8 米才换
var _idle := false                 # 没车、没烟、没拖光，都收好了：不用每帧再收


func setup(c: Node3D, l: Node3D) -> void:
	cars = c
	life = l
	name = "Race"
	process_priority = 90
	_rng.seed = 17
	var st: PackedInt32Array = c.get("st")
	var cnt: PackedInt32Array = c.get("cnt")
	var P: PackedVector3Array = c.get("P")
	for i in st.size():
		var a := P[st[i] + 1] - P[st[i]]
		var b := P[st[i] + cnt[i] - 1] - P[st[i] + cnt[i] - 2]
		_turn.append(wrapf(atan2(b.x, b.z) - atan2(a.x, a.z), -PI, PI))
	_fx()
	_sound()


func _fx() -> void:
	var srgb := not bool(life.get("compat"))
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/city_life/cl_puff.gdshader")
	m.set_shader_parameter("srgb_in", srgb)
	_puff = MultiMesh.new()
	_puff.transform_format = MultiMesh.TRANSFORM_3D
	_puff.use_custom_data = true
	_puff.mesh = q
	_puff.instance_count = PUFFS
	_puff.visible_instance_count = 0
	_puff_mi = _node("Puffs", _puff, m)
	var s := PlaneMesh.new()
	s.size = Vector2(1.0, 1.0)
	s.center_offset = Vector3(0, 0, -0.5)
	var m2 := ShaderMaterial.new()
	m2.shader = preload("res://shaders/city_life/cl_streak.gdshader")
	m2.set_shader_parameter("srgb_in", srgb)
	_st = MultiMesh.new()
	_st.transform_format = MultiMesh.TRANSFORM_3D
	_st.use_custom_data = true
	_st.mesh = s
	_st.instance_count = STREAKS
	_st.visible_instance_count = 0
	_st_mi = _node("Streaks", _st, m2)
	for i in PUFFS:
		_pf.append([Vector3.ZERO, Vector3.ZERO, 0.0, 1.0, 1.0])


func _node(nm: String, mm: MultiMesh, m: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## 引擎声：代码里合一段循环（四缸一圈的爆音 + 一点排气沙声），按车速变调
func _sound() -> void:
	var rate := 22050
	var n := rate / 2
	var d := PackedByteArray()
	d.resize(n * 2)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var lp := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var f := fposmod(t * 84.0, 1.0)
		var g := fposmod(t * 42.0, 1.0)
		lp = lerpf(lp, r.randf_range(-1.0, 1.0), 0.25)
		var s := (f * 2.0 - 1.0) * 0.34 + sin(g * TAU) * 0.34 + sin(f * TAU * 2.0) * 0.12 + lp * 0.16 * (1.0 - f)
		d.encode_s16(i * 2, int(clampf(s * 0.8, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	_snd = AudioStreamPlayer3D.new()
	_snd.stream = w
	_snd.playback_type = AudioServer.PLAYBACK_TYPE_STREAM      # 网页：采样播放每循环一次复制一份波形
	_snd.unit_size = 9.0
	_snd.max_distance = 110.0
	_snd.volume_db = -9.0
	_snd.attenuation_filter_cutoff_hz = 6000.0
	if AudioServer.get_bus_index("SFX") >= 0:
		_snd.bus = "SFX"
	add_child(_snd)


# ---------- 开 ----------

func _find(p: Vector3) -> int:
	var grid: Dictionary = cars.get("_grid")
	var P: PackedVector3Array = cars.get("P")
	var st: PackedInt32Array = cars.get("st")
	var cnt: PackedInt32Array = cars.get("cnt")
	var ln: PackedFloat32Array = cars.get("length")
	var r: float = cars.get("radius")
	var best := -1
	var bs := 0.0
	for q in 60:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.42, 0.85) * r
		var ls: Variant = grid.get(Vector2i(int(floorf((p.x + cos(a) * d) / 64.0)), int(floorf((p.z + sin(a) * d) / 64.0))))
		if ls == null:
			continue
		var i := (ls as PackedInt32Array)[_rng.randi() % (ls as PackedInt32Array).size()]
		if ln[i] < 50.0 or ln[i] > 250.0 or absf(_turn[i]) > 0.4:
			continue
		var c := P[st[i] + cnt[i] / 2]
		var f := (P[st[i] + cnt[i] - 1] - P[st[i]]).normalized()
		var to := p - c
		to.y = 0.0
		var dist := to.length()
		if dist < r * 0.32 or dist > r:
			continue
		var side := absf(to.x * f.z - to.z * f.x)
		var s := to.dot(f) / dist * 2.0 - side / 40.0
		if s > bs:
			bs = s
			best = i
	return best


func _next(l: int) -> int:
	var nx: PackedInt32Array = cars.get("nxt")
	var best := -1
	var opts: Array[int] = []
	for q in 4:
		var n := nx[l * 4 + q]
		if n < 0:
			break
		opts.append(n)
		if best < 0 or absf(_turn[n]) < absf(_turn[best]):
			best = n
	return opts[_rng.randi() % opts.size()] if opts.size() > 1 and _rng.randf() < 0.3 else best


## 领头的往前探路，后面的跟着走同一条
func _scout(to: int) -> void:
	while route.size() < to:
		var n := _next(route[route.size() - 1])
		if n < 0:
			return
		route.append(n)


## 这条车道往右让 SIDE 米（车身再宽 1 米）还在路面上：没撞楼 / 高架墩、不上人行道、路面高度接得上。
## 单行窄街、贴墙的道不能并排，不然第二辆车开进墙里（--cl-test「飙车穿墙」，2026-12-17）
func _wide(l: int) -> bool:
	if _wide_c.has(l):
		return bool(_wide_c[l])
	var lv: Object = cars.get("level")
	var w: Object = lv.get("world") if lv != null else null
	var d: Object = lv.get("data") if lv != null else null
	if w == null or d == null:
		return true
	var P: PackedVector3Array = cars.get("P")
	var a0: int = (cars.get("st") as PackedInt32Array)[l]
	var n: int = (cars.get("cnt") as PackedInt32Array)[l]
	var ok := true
	for i in range(a0, a0 + n):
		var f := P[mini(i + 1, a0 + n - 1)] - P[maxi(i - 1, a0)]
		f.y = 0.0
		if f.length_squared() < 0.0001:
			continue
		var right := -Vector3.UP.cross(f.normalized())
		var on_ground := P[i].y - float(d.call("height", P[i].x, P[i].z)) < 2.5
		for o: float in [SIDE, SIDE + 1.0]:
			var q := P[i] + right * o
			if bool(w.call("solid_at", q + Vector3(0, 1.0, 0))) or absf(float(lv.call("floor_at", q.x, q.z, P[i].y + 0.3)) - P[i].y) > 0.6:
				ok = false
				break
			if on_ground and o == SIDE and int(d.call("land_at", q.x, q.z)) != 1:
				ok = false
				break
		if not ok:
			break
	_wide_c[l] = ok
	return ok


func launch(p: Vector3) -> bool:
	var l := _find(p)
	if l < 0:
		return false
	route = PackedInt32Array([l])
	_scout(5)
	if route.size() < 4:
		return false
	list.clear()
	var info: Dictionary = (life.get("head") as Dictionary)["cars"]
	var tx: Dictionary = (life.get("head") as Dictionary)["rides"]
	var off := int(_rng.randi() % 1000)
	var kinds: Array = cars.get("KINDS")
	for i in (2 if bool(life.get("mobile")) else 3):
		var c: Object = cars.call("new_car")
		var nm: String = CAST[(off + i) % CAST.size()]
		c.set("k", kinds.find(nm))
		c.set("half", float((info[nm] as Array)[1]))
		var t: Array = tx.get(nm, [[0.0, 0.0]])
		var u: Array = t[_rng.randi() % t.size()]
		c.set("uv", Vector2(float(u[0]), float(u[1])))
		var pt: Color = PAINT[(off / 7 + i * 3) % PAINT.size()]
		c.set("paint", Vector2(floorf(pt.r * 31.0 + 0.5) * 32.0 + floorf(pt.g * 31.0 + 0.5), floorf(pt.b * 31.0 + 0.5) + 1.0))
		c.set("lane", l)
		c.set("s", 22.0 - 7.0 * i)
		c.set("v", 20.0)
		c.set("slot", i % 2)
		c.set("home", i % 2)
		c.set("off", SIDE * float(i % 2) if _wide(l) else 0.0)
		cars.call("_pose", c)
		list.append(c)
	_age = 0.0
	top_v = 0.0
	runs += 1
	return true


## cl_cars 每帧叫：先开车，再由它画。slide = 手机帧长时歇的那帧：离人 45 米外的先欠着，车和拖光顺着滑一步
func step(dt: float, cp: Vector3, pp: Vector3, cross: PackedVector3Array, slide := false) -> void:
	if list.is_empty():
		wait -= dt
		if wait <= 0.0:
			wait = 18.0 if launch(cp) else 2.0
		return
	_age += dt
	var r: float = cars.radius
	for i in range(list.size() - 1, -1, -1):
		var c: Object = list[i]
		if float(c.fly) > 0.0:
			cars._tumble(c, dt)
			if float(c.fly) <= 0.0:
				list.remove_at(i)
			continue
		# 手机上画面外的攒着，最多三帧开一次
		var due: float = dt + c.owe
		if lite and due < 0.05 and not cars._sight.covers((c.xf as Transform3D).origin, 16.0):
			c.owe = due
			continue
		if slide and due < 0.05 and (c.xf as Transform3D).origin.distance_squared_to(pp) > 2025.0:
			c.owe = due
			var at: Transform3D = c.xf
			streak(Transform3D(at.basis, at.origin + (cars.call("_ahead", c) as Vector3) * due), c.half, c.v)
			continue
		c.owe = 0.0
		_drive(c, due, pp, cross)
		var o: Vector3 = (c.xf as Transform3D).origin
		var d := Vector2(o.x - cp.x, o.z - cp.z).length()
		if int(c.lane) < 0 or d > r + 45.0 or (_age > 70.0 and d > 90.0):
			list.remove_at(i)
	if list.is_empty():
		wait = _rng.randf_range(12.0, 26.0)


func _drive(c: Object, dt: float, pp: Vector3, cross: PackedVector3Array) -> void:
	var ln: PackedFloat32Array = cars.length
	var leg: int = c.leg
	_scout(leg + 5)
	var lane: int = route[leg]
	var s: float = c.s
	var v: float = c.v
	var half: float = c.half
	var off: float = c.off
	var rem := ln[lane] - s
	var want := TURN_V if absf(_turn[lane]) > 0.5 else TOP
	var d := rem
	for q in range(leg + 1, mini(leg + 4, route.size())):
		if absf(_turn[route[q]]) > 0.5:
			want = minf(want, sqrt(TURN_V * TURN_V + 2.0 * 12.0 * maxf(d - 4.0, 0.0)))
		d += ln[route[q]]
	var g: int = (cars.sig as PackedInt32Array)[lane]
	if g > 0:
		var l: float = (cars.state as Vector4)[g - 1]
		var e := rem - half - 0.5
		if e > -1.5 and (l > 1.5 or (l > 0.5 and e > v * 0.9)):
			want = minf(want, sqrt(2.0 * 12.0 * maxf(e, 0.0)))
	# 两条道（贴左 / 靠路中间）前面各空多远、旁边有没有车
	var gap: Array[float] = [1.0e9, 1.0e9]
	var near: Array[float] = [1.0e9, 1.0e9]
	var occ: Dictionary = cars._occ
	var base := 0.0
	for q in range(leg, mini(leg + 3, route.size())):
		if base - s > 60.0:
			break
		for o: Object in occ.get(route[q], []):
			if o == c:
				continue
			var a := base + float(o.s) - s
			var k := 0 if float(o.off) < SIDE * 0.5 else 1
			var h := half + float(o.half)
			if a > 0.0:
				gap[k] = minf(gap[k], a - h)
			if absf(a) < h + 1.5:
				near[k] = 0.0
		base += ln[route[q]]
	var xf: Transform3D = c.xf
	var men := cross.duplicate()
	men.append(pp)
	for p in men:
		var w := p - xf.origin
		if absf(w.x) + absf(w.z) > 45.0 or absf(w.y) > 3.0:
			continue
		var a := w.dot(xf.basis.z)
		if a < 0.0:
			continue
		var x := off - w.dot(xf.basis.x)      # 车的左边是 +x；off 往右为正
		if absf(x) < 1.9:
			gap[0] = minf(gap[0], a - half - 1.5)
		if absf(x - SIDE) < 1.9:
			gap[1] = minf(gap[1], a - half - 1.5)
	var home: int = c.home
	var go: int = c.slot
	if near[home] > 1.0 and gap[home] > 12.0 + v:
		go = home
	elif gap[go] < 10.0 + v * 1.1 and gap[1 - go] > gap[go] + 8.0 and near[1 - go] > 1.0:
		go = 1 - go
	# 往前 40 米里有哪条道右边让不开（窄街 / 贴墙），就回到车道中线跑
	var lead := -s
	for q in range(leg, mini(leg + 3, route.size())):
		if lead > 40.0:
			break
		if not _wide(route[q]):
			go = 0
			break
		lead += ln[route[q]]
	c.slot = go
	var at := 0 if off < SIDE * 0.5 else 1
	var ahead := minf(gap[go], gap[at] if absf(off - SIDE * go) > 1.6 else 1.0e9)
	want = minf(want, sqrt(2.0 * 11.0 * maxf(ahead - 1.6, 0.0)))
	if float(c.scare) > 0.0:
		c.scare = float(c.scare) - dt
		want = 0.0
	var v0 := v
	v = move_toward(v, want, (11.0 if want > v else 17.0) * dt)
	top_v = maxf(top_v, v)
	var o2 := move_toward(off, SIDE * float(go), minf(v * 0.30, 6.5) * dt)
	var lat := (o2 - off) / maxf(dt, 0.001)
	s += v * dt
	if s >= ln[lane]:
		if leg + 1 >= route.size():
			c.lane = -1
			return
		s -= ln[lane]
		leg += 1
		c.leg = leg
	c.prev = route[leg - 1] if leg > 0 else -1
	c.lane = route[leg]
	c.n1 = route[leg + 1] if leg + 1 < route.size() else -1
	c.s = s
	c.v = v
	c.off = o2
	# 甩尾：弯中车头往里多转一截
	var tn := _turn[route[leg]]
	var slip := 0.0
	if absf(tn) > 0.5:
		slip = signf(tn) * 0.50 * sin(clampf(s / ln[route[leg]], 0.0, 1.0) * PI) * clampf(v / TURN_V, 0.0, 1.0)
	c.slip = lerpf(float(c.slip), slip - atan2(lat, maxf(v, 4.0)) * 0.9, 1.0 - exp(-9.0 * dt))
	cars._pose(c)
	xf = c.xf
	if absf(slip) > 0.16 or (v < 11.0 and v > v0 and want > 16.0):
		c.smoke = float(c.smoke) - dt
		if float(c.smoke) <= 0.0:
			c.smoke = 0.05
			for e: float in [-0.7, 0.7]:
				_smoke(xf * Vector3(e, 0.15, -half * 0.62), -xf.basis.z * 1.2 + Vector3(_rng.randf_range(-0.6, 0.6), 0.9, _rng.randf_range(-0.6, 0.6)))
	streak(xf, half, v)


func _smoke(p: Vector3, v: Vector3) -> void:
	_pn = (_pn + 1) % PUFFS
	_idle = false
	_puffs = true
	var t := _rng.randf_range(0.55, 0.95)
	_pf[_pn] = [p, v, t, t, _rng.randf_range(0.8, 1.3)]


## 尾灯拖出来的两道光（v = 车速；外圈的车也叫这个）
func streak(xf: Transform3D, half: float, v: float) -> void:
	if v < 10.0:
		return
	for e: float in [-0.62, 0.62]:
		if _sn >= STREAKS:
			return
		_st.set_instance_transform(_sn, Transform3D(xf.basis * Basis.from_scale(Vector3(0.16, 1.0, (v - 8.0) * 0.20)), xf * Vector3(e, 0.66, -half)))
		_st.set_instance_custom_data(_sn, Color(clampf((v - 10.0) / 12.0, 0.0, 1.0), 0, 0, 0))
		_sn += 1


func _process(dt: float) -> void:
	if _idle and _sn == 0 and list.is_empty():
		return
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	var cp := c3.global_position
	if cp.distance_squared_to(_box_at) > 64.0:
		_box_at = cp
		var big := AABB(cp - Vector3(408, 128, 408), Vector3(816, 256, 816))
		_st_mi.custom_aabb = big
		_puff_mi.custom_aabb = big
	if _st.visible_instance_count != _sn:
		_st.visible_instance_count = _sn
	_st_mi.visible = _sn > 0
	_sn = 0
	var n := 0
	for f: Array in (_pf if _puffs else []):
		if float(f[2]) <= 0.0:
			continue
		f[2] = float(f[2]) - dt
		f[0] = (f[0] as Vector3) + (f[1] as Vector3) * dt
		f[1] = (f[1] as Vector3) * exp(-2.0 * dt)
		var u := 1.0 - maxf(float(f[2]), 0.0) / float(f[3])
		var z := float(f[4]) * lerpf(0.45, 1.7, sqrt(u))
		_puff.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(z, z, z)), (f[0] as Vector3) + Vector3(0, z * 0.3, 0)))
		_puff.set_instance_custom_data(n, Color(u, float(f[4]) * 7.0, 0, 0))
		n += 1
	_puffs = n > 0
	if _puff.visible_instance_count != n:
		_puff.visible_instance_count = n
	_puff_mi.visible = n > 0
	_idle = n == 0 and list.is_empty() and not _st_mi.visible
	# 引擎声跟着最近那辆
	var best: Object = null
	var bd := 100.0
	for c: Object in list:
		var d := (c.get("xf") as Transform3D).origin.distance_to(cp)
		if d < bd and float(c.get("fly")) <= 0.0:
			bd = d
			best = c
	if best == null:
		if _snd.playing:
			_snd.stop()
		return
	_snd.global_position = (best.get("xf") as Transform3D).origin + Vector3(0, 0.6, 0)
	var v: float = best.get("v")
	_snd.pitch_scale = 0.75 + fposmod(v, 11.0) / 11.0 * 0.55 + v * 0.028      # 一挡一挡往上顶
	if not _snd.playing:
		_snd.play()


func reseed() -> void:
	list.clear()
	wait = 3.0
	for f: Array in _pf:
		f[2] = 0.0


func on_blast(p: Vector3, r: float, dir: Vector3, power: float) -> void:
	for c: Object in list:
		cars.call("_blast_one", c, p, r, dir, power)
