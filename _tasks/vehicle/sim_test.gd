extends SceneTree
## VH-01 · 车辆物理自检（无头）：Godot --headless --path . -s res://_tasks/vehicle/sim_test.gd
## 平地 / 坡 / 墙上跑固定操作，打印手感数并判 PASS / FAIL；30 / 60 / 144 帧各跑一遍比差多少。

var Sim: GDScript
var Tune: GDScript
var fails := 0


func _flat(_x: float, _z: float, _y: float) -> float:
	return 0.0


func _crest(_x: float, z: float, _y: float) -> float:      # 一道 8% 的坡顶
	var u := z - 260.0
	return 0.0 if u < 0.0 else (u * 0.09 if u < 60.0 else maxf(5.4 - (u - 60.0) * 0.09, 0.0))


func _wallx(x: float, _z: float, y: float) -> float:       # x > 12 是 30 米高的楼
	return 30.0 if floorf(x) >= 12.0 and y < 30.0 else 0.0


func _diag(x: float, z: float, y: float) -> float:         # 45 度的斜墙（1 米一格的锯齿）
	return 30.0 if floorf(x) + floorf(z) >= 60.0 and y < 30.0 else 0.0


func _mk(id: String, f: Callable) -> RefCounted:
	var s: RefCounted = Sim.new()
	s.call("setup", Tune.call("of", id), f)
	s.call("place", Vector3.ZERO, 0.0)
	return s


func _ok(nm: String, c: bool, txt: String) -> void:
	print(("PASS " if c else "FAIL "), nm, "  ", txt)
	if not c:
		fails += 1


func _run(s: RefCounted, sec: float, fps: float, fn: Callable) -> void:
	var dt := 1.0 / fps
	var a := 0.0
	while a < sec - 1e-6:
		fn.call(s, a, dt)
		s.call("step", dt)
		a += dt


func _init() -> void:
	Sim = load("res://scripts/vehicle/vh_sim.gd")
	Tune = load("res://scripts/vehicle/vh_tune.gd")
	for id: String in ["meteor", "wolf", "cat", "wild"]:
		_car(id)
	_fps()
	_world()
	print("自检 ", "PASS" if fails == 0 else "FAIL × %d" % fails)
	quit(0 if fails == 0 else 1)


func _car(id: String) -> void:
	print("—— ", id)
	var s := _mk(id, _flat)
	s.set("in_gas", 1.0)
	var t100 := [0.0]
	_run(s, 14.0, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
		if t100[0] == 0.0 and float(q.call("speed")) * 3.6 >= 100.0:
			t100[0] = a)
	var v := float(s.call("speed")) * 3.6
	_ok("直线", t100[0] > 1.2 and t100[0] < 3.2 and v > 190.0, "0-100 %.2f 秒，14 秒到 %.0f 公里/时" % [t100[0], v])
	s.set("in_nitro", true)
	_run(s, 3.0, 60.0, func(_q: RefCounted, _a: float, _dt: float) -> void: pass)
	_ok("氮气", float(s.call("speed")) * 3.6 > v * 1.15, "3 秒到 %.0f 公里/时，剩 %.2f" % [float(s.call("speed")) * 3.6, float(s.get("nitro"))])
	s.set("in_nitro", false)
	var d0: Vector3 = s.get("pos")
	s.set("in_gas", 0.0)
	s.set("in_brake", 1.0)
	var tb := [0.0]
	_run(s, 5.0, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
		if tb[0] == 0.0 and float(q.call("fspeed")) < 0.5:
			tb[0] = a)
	print("     刹停 %.2f 秒" % tb[0])
	# 抓地过弯半径
	for kmh: float in [60.0, 120.0, 200.0]:
		var g := _mk(id, _flat)
		g.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, kmh / 3.6))
		g.set("in_gas", 0.35)
		g.set("in_steer", 1.0)
		_run(g, 1.6, 60.0, func(_q: RefCounted, _a: float, _dt: float) -> void: pass)
		print("     抓地 %3.0f 公里/时：半径 %.0f 米，车头每秒 %.0f 度，车速剩 %.0f" % [kmh, float(g.call("speed")) / maxf(absf(float(g.get("yaw_rate"))), 0.01), rad_to_deg(float(g.get("yaw_rate"))), float(g.call("speed")) * 3.6])
	# 漂移：手刹起漂，按住方向 + 油
	for kmh: float in [70.0, 110.0, 160.0]:
		var g := _mk(id, _flat)
		g.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, kmh / 3.6))
		g.set("in_gas", 1.0)
		g.set("in_steer", 1.0)
		var log := [0.0, 0.0, 9.0, 0.0]      # 最大角、转过 90 度用时、最慢、黄氮
		var phi := [0.0, 0.0]
		_run(g, 3.0, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
			q.set("in_hand", a < 0.25)
			log[0] = maxf(log[0], absf(float(q.get("ang"))))
			var vv: Vector3 = q.get("vel")
			var p := atan2(vv.x, vv.z)
			phi[0] += wrapf(p - phi[1], -PI, PI)
			phi[1] = p
			if log[1] == 0.0 and phi[0] > PI * 0.5:
				log[1] = a)
		_ok("漂移 %.0f" % kmh, bool(g.get("drift")) and log[0] > 0.45 and log[1] > 0.0, "最大角 %.0f 度，转过 90 度 %.2f 秒，半径 %.0f 米，3 秒后 %.0f 公里/时，黄氮 %.1f" % [rad_to_deg(log[0]), log[1], float(g.call("speed")) / maxf(absf(phi[0]) / 3.0, 0.01), float(g.call("speed")) * 3.6, float(g.get("burst"))])
	# 松手：多久自己回正
	var r := _mk(id, _flat)
	r.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, 32.0))
	r.set("in_gas", 1.0)
	var out := [0.0, 0.0]
	_run(r, 4.0, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
		q.set("in_hand", a < 0.2)
		q.set("in_steer", 1.0 if a < 1.2 else 0.0)
		if a > 1.2 and out[0] == 0.0 and not bool(q.get("drift")):
			out[0] = a - 1.2)
	_ok("松手回正", out[0] > 0.35 and out[0] < 2.0, "%.2f 秒，之后侧滑角 %.1f 度" % [out[0], rad_to_deg(_slip(r))])
	# 反打换向
	var c := _mk(id, _flat)
	c.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, 32.0))
	c.set("in_gas", 1.0)
	var fl := [0.0, 0.0]
	_run(c, 3.2, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
		q.set("in_hand", a < 0.2 or (a > 1.32 and a < 1.46))      # 反打的同时点一下手刹 = 换边；只反打 = 救车（track_test 查）
		q.set("in_steer", 1.0 if a < 1.3 else -1.0)
		for e: Array in q.get("events"):
			if str(e[0]) == "flip" and fl[0] == 0.0:
				fl[0] = a - 1.3
		(q.get("events") as Array).clear()
		if a > 1.3:
			fl[1] = minf(fl[1], float(q.get("ang"))))
	_ok("反打换向", fl[0] > 0.1 and fl[0] < 0.9 and fl[1] < -0.45 and bool(c.get("drift")), "%.2f 秒甩过去，另一边 %.0f 度" % [fl[0], rad_to_deg(fl[1])])
	# 点刹、补油起漂
	for how: String in ["点刹", "补油"]:
		var g := _mk(id, _flat)
		g.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, 38.0))
		var on := [false]
		_run(g, 1.2, 60.0, func(q: RefCounted, a: float, _dt: float) -> void:
			q.set("in_steer", 1.0 if a > 0.2 else 0.0)
			q.set("in_brake", 1.0 if how == "点刹" and a > 0.3 and a < 0.45 else 0.0)
			q.set("in_gas", 0.0 if how == "补油" and a > 0.3 and a < 0.45 else 1.0)
			on[0] = on[0] or bool(q.get("drift")))
		_ok(how + "起漂", on[0], "")


func _slip(s: RefCounted) -> float:
	var v: Vector3 = s.get("vel")
	return wrapf(float(s.get("yaw")) - atan2(v.x, v.z), -PI, PI)


func _script(q: RefCounted, a: float, _dt: float) -> void:
	q.set("in_gas", 1.0 if a < 6.0 else 0.0)
	q.set("in_steer", 1.0 if a > 2.0 and a < 3.6 else (-1.0 if a >= 3.6 and a < 4.6 else 0.0))
	q.set("in_hand", a > 2.0 and a < 2.2)
	q.set("in_nitro", a > 5.0 and a < 5.8)


func _fps() -> void:
	var ends: Array = []
	for f: float in [30.0, 60.0, 144.0]:
		var s := _mk("meteor", _flat)
		_run(s, 6.5, f, _script)
		ends.append([s.get("pos"), float(s.call("speed")), float(s.get("yaw"))])
	var d := maxf((ends[0][0] as Vector3).distance_to(ends[1][0]), (ends[2][0] as Vector3).distance_to(ends[1][0]))
	var L := (ends[1][0] as Vector3).length()
	_ok("帧率无关", d < L * 0.08, "30 / 144 帧和 60 帧的终点最多差 %.1f 米（跑了 %.0f 米远）" % [d, L])


func _world() -> void:
	var s := _mk("meteor", _crest)
	s.call("place", Vector3(0, 0, 150), 0.0, Vector3(0, 0, 62))
	s.set("in_gas", 1.0)
	var air := [0.0, 0.0]
	_run(s, 6.0, 60.0, func(q: RefCounted, _a: float, dt: float) -> void:
		if not bool(q.get("grounded")):
			air[0] += dt
		for e: Array in q.get("events"):
			if str(e[0]) == "land":
				air[1] = maxf(air[1], float(e[1]))
		(q.get("events") as Array).clear())
	_ok("坡顶腾空", air[0] > 0.35 and air[0] < 2.5, "空中 %.2f 秒，落地 %.1f 米/秒" % [air[0], air[1]])
	# 擦墙：15 度、45 度、正撞
	for deg: float in [15.0, 45.0, 85.0]:
		var g := _mk("meteor", _wallx)
		var y := deg_to_rad(deg)
		g.call("place", Vector3(0, 0, 0), y, Vector3(sin(y), 0, cos(y)) * 40.0)
		g.set("in_gas", 1.0)
		var deep := [0.0]
		_run(g, 2.0, 60.0, func(q: RefCounted, _a: float, _dt: float) -> void:
			deep[0] = maxf(deep[0], (q.get("pos") as Vector3).x))
		var v := float(g.call("speed"))
		_ok("撞墙 %.0f 度" % deg, deep[0] < 12.0 and (v > 33.0 if deg < 20.0 else true), "2 秒后 %.0f 公里/时（撞前 144），中心最深 x %.1f" % [v * 3.6, deep[0]])
	var h := _mk("meteor", _diag)
	h.call("place", Vector3(0, 0, 0), -0.45, Vector3(sin(-0.45), 0, cos(-0.45)) * 40.0)      # 和墙夹 19 度
	h.set("in_gas", 1.0)
	var hits := [0]
	var inside := [0]
	_run(h, 3.0, 60.0, func(q: RefCounted, _a: float, _dt: float) -> void:
		for e: Array in q.get("events"):
			hits[0] += 1 if str(e[0]) == "wall" else 0
		(q.get("events") as Array).clear()
		var p: Vector3 = q.get("pos")
		inside[0] += 1 if p.x + p.z > 60.0 else 0)
	_ok("斜墙", inside[0] == 0 and float(h.call("speed")) > 30.0, "碰 %d 下，3 秒后 %.0f 公里/时" % [hits[0], float(h.call("speed")) * 3.6])
