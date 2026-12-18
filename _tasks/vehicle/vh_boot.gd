extends Node
## VH-01 · 进图实测（不改主流程）：照 city_boot.gd 的办法把人直接送进一张图，然后按脚本开车、截图、量帧时间。
##   bash _tasks/vehicle/run.sh <标签> <段,段…> [额外引擎参数…]；段见 _run 里的 match。MAP=sfgate 换图
var m: Node
var v: Node          # VhCtl
var lv: Node3D
var tag := "a"
const LV := {"city": "res://scripts/city/city_level.gd", "sfgate": "res://scripts/sfgate/sf_level.gd", "nyc": "res://scripts/nyc/ny_level.gd", "tokyo_tower": "res://scripts/tokyo_tower/tt_level.gd"}


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--play"):      # 看门狗：别的会话的半成品把进图卡死时自己退出
		get_tree().create_timer(float(_arg("--dog", "200")), true, false, true).timeout.connect(func() -> void:
			print("[vh] 超时退出")
			get_tree().quit(2))
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _run() -> void:
	m = get_parent()
	tag = _arg("--tag", "a")
	var id := _arg("--map", "city")
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _secs(1.5)
	if _arg("--do") == "real":
		await _real(id)
		get_tree().quit()
		return
	await _enter(id)
	v = m.get_node("Vehicle")
	(m.get("cam") as Node).set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.get_cmdline_user_args().has("--play"):      # 给人手动试：进图就停在这儿，不跑脚本
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		(m.get("cam") as Node).set("capture_mouse", true)
		v.call("summon", _arg("--car", "meteor"))      # 直接坐进车里；换车 / 调校在 F10 GM「载具」页
		return
	for st: String in _arg("--do", "drive").split(","):
		print("[vh] ==== ", st)
		await call("_" + st)
	get_tree().quit()


func _enter(id: String) -> void:
	m.set("_switching", true)
	m.set("_level_id", id)
	m.call("ensure_vehicle")
	var ui: Node = m.get("level_ui")
	var pl: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	await ui.call("fade", 1.0, 0.2)
	pl.call("force_ground")
	pl.process_mode = Node.PROCESS_MODE_DISABLED
	m.call("_set_hall_active", false)
	var hub: Variant = m.get("hub")
	if hub != null:
		hub.call("set_active", false)
		hud.set("lobby", false)
	m.call("_apply_combat_mode", "ex")
	lv = (load(str(LV[id])) as GDScript).new()
	lv.name = "Lv"
	for k: String in ["font", "net"]:
		lv.set(k, m.get(k))
	lv.set("player", pl)
	lv.set("cam", cam)
	lv.set("mobile", bool(m.get("_mobile")))
	m.set("level", lv)
	m.add_child(lv)
	pl.global_position = lv.call("spawn_point")
	pl.set("velocity", Vector3.ZERO)
	await lv.call("prewarm")
	hud.call("set_compact", true)
	var tc: Variant = m.get("touch")
	if tc != null:
		tc.set("compact", true)
	pl.process_mode = Node.PROCESS_MODE_INHERIT
	ui.call("set_loading", "")
	await ui.call("fade", 0.0, 0.2)
	m.set("_switching", false)


## 把人放到 p、朝 yaw（车的朝向：0 = +z），上车
func put(x: float, z: float, yaw: float, speed := 0.0) -> void:
	if bool(v.get("driving")):
		v.call("leave", true)
	if v.get("car") != null and is_instance_valid(v.get("car")):
		(v.get("car") as Node).queue_free()
		v.set("car", null)
	await get_tree().process_frame
	var pl: Node3D = m.get("player")
	pl.call("force_ground")
	pl.global_position = Vector3(x, float(lv.call("floor_at", x, z)) + 0.05, z)
	pl.set("velocity", Vector3.ZERO)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	(m.get("cam") as Node).call("snap", yaw + PI, -0.2, 8.0)
	await _secs(0.9)
	v.set("auto_input", true)
	var t0 := Time.get_ticks_usec()
	var ok: bool = v.call("enter")
	print("[vh] 上车那一下 %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	if not ok:
		print("[vh] 上不了车：", v.call("block"))
	var s: RefCounted = v.get("sim")
	s.set("yaw", yaw)
	s.set("vel", Vector3(sin(yaw), 0, cos(yaw)) * speed)


func inp(gas := 0.0, steer := 0.0, hand := false, nitro := false, brake := 0.0) -> void:
	var s: RefCounted = v.get("sim")
	s.set("in_gas", gas)
	s.set("in_steer", steer)
	s.set("in_hand", hand)
	s.set("in_nitro", nitro)
	s.set("in_brake", brake)


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if _arg("--crop") != "":      # 只要车那一块，原尺寸
		var w := im.get_width()
		var h := im.get_height()
		im.get_region(Rect2i(w * 0.22, h * 0.30, w * 0.56, h * 0.60)).save_jpg("res://_shots/preview/vh%s_%s_c.jpg" % [tag, nm], 0.9)
	im.resize(960, 960 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/vh%s_%s.jpg" % [tag, nm], 0.88)


func st() -> String:
	var s: RefCounted = v.get("sim")
	return "位置 %s 车速 %.0f 漂移 %s 角 %.0f 氮 %.2f 黄 %.1f" % [str((s.get("pos") as Vector3).snapped(Vector3.ONE * 0.1)), float(s.call("speed")) * 3.6, str(s.get("drift")), rad_to_deg(float(s.get("ang"))), float(s.get("nitro")), float(s.get("burst"))]


# ---------- 段 ----------

## 商业街：静止 → 起步 → 高速 → 氮气 → 漂移 → 黄氮
func _drive() -> void:
	await put(360.0, 300.0, 0.0)
	await _secs(1.0)
	await snap("01_idle")
	inp(1.0)
	await _secs(0.45)
	await snap("02_launch")
	await _secs(2.2)
	await snap("03_fast")
	inp(1.0, 0.0, false, true)
	await _secs(0.5)
	await snap("04_nitro")
	await _secs(0.6)
	await snap("05_nitro2")
	print("[vh] ", st())


func _drift() -> void:
	await put(360.0, 330.0, 0.0, 30.0)
	inp(1.0)
	await _secs(0.5)
	inp(1.0, 1.0, true)
	await _secs(0.22)
	inp(1.0, 1.0)
	await _secs(0.35)
	await snap("06_drift")
	print("[vh] ", st())
	await _secs(0.5)
	await snap("07_drift2")
	(v.get("sim") as RefCounted).set("burst", 3.0)
	inp(1.0, 0.0, false, true)
	await _secs(0.12)
	await snap("08_burst")
	await _secs(0.35)
	await snap("09_burst2")
	print("[vh] ", st())


## 外圈环线自动开一圈：看镜头、过弯、撞墙、帧时间。--secs=秒数、--from=从第几米开始、--shots=每几秒拍一张
func _loop() -> void:
	var path: PackedVector3Array = ((lv.get("coast_view") as Object).get("traffic") as Object).get("path")
	var n := path.size()
	var total := 0.0
	for i in n:
		total += path[i].distance_to(path[(i + 1) % n])
	var seg := total / float(n)
	var i0 := int(float(_arg("--from", "0")) / seg) % n
	var a := path[i0]
	var b := path[(i0 + 2) % n]
	await put(a.x, a.z, atan2(b.x - a.x, b.z - a.z), 25.0)
	var s: RefCounted = v.get("sim")
	s.set("pos", Vector3(a.x, a.y, a.z))
	await _auto(path, i0, float(_arg("--secs", "30")), float(_arg("--shots", "3")), _arg("--nitro", "1") == "1")


func _auto(path: PackedVector3Array, i0: int, secs: float, every: float, use_n: bool) -> void:
	var s: RefCounted = v.get("sim")
	var n := path.size()
	var idx := i0
	var t := 0.0
	var shot := 0.0
	var k := 0
	var walls := 0
	var drifts := 0
	var airs := 0
	var off := 0.0
	var was := false
	(v.get("cost") as Dictionary).clear()
	var ms: PackedFloat64Array = []
	var us: PackedFloat64Array = []
	var dist := 0.0
	var last: Vector3 = s.get("pos")
	var jerk := 0.0
	var wob := 0.0
	var kb_was := 0.0
	_kb.clear()
	var cam: Node3D = (m.get("cam") as Node).get("cam")
	var cp := cam.global_position - ((v.get("sim") as RefCounted).get("pos") as Vector3)
	var cv := Vector3.ZERO
	while t < secs:
		var p: Vector3 = s.get("pos")
		var vv: float = s.call("speed")
		for q in 40:      # 往前找最近的点
			if path[(idx + 1) % n].distance_squared_to(p) < path[idx % n].distance_squared_to(p):
				idx += 1
			else:
				break
		off = maxf(off, Vector2(path[idx % n].x - p.x, path[idx % n].z - p.z).length())
		if off > 7.0 and not bool(get_meta("offroad", false)):
			set_meta("offroad", true)
			print("[vh] 出路面：第 %.1f 秒 %s 着地 %s 高出路面 %.1f" % [t, st(), str(s.get("grounded")), p.y - path[idx % n].y])
		var look := 7.0 + vv * 0.42
		var ahead := func(d: float) -> Vector3: return path[(idx + int(d / maxf(path[0].distance_to(path[1]), 0.5))) % n]
		var tg: Vector3 = ahead.call(look)
		var want := atan2(tg.x - p.x, tg.z - p.z)
		var vel: Vector3 = s.get("vel")
		var hd: float = atan2(vel.x, vel.z) if vv > 3.0 else float(s.get("yaw"))
		var e := wrapf(want - hd, -PI, PI)
		# 前面弯有多急
		var bend := 0.0
		var vmax := float(_arg("--cap", "200"))
		var far := 14.0 + vv * vv / 52.0      # 刹得住的距离
		for qd in 9:
			var d := 12.0 + far * float(qd) / 8.0
			var a1: Vector3 = ahead.call(d)
			var a2: Vector3 = ahead.call(d + 12.0)
			var a0: Vector3 = ahead.call(maxf(d - 12.0, 0.0))
			var da := absf(wrapf(atan2(a2.x - a1.x, a2.z - a1.z) - atan2(a1.x - a0.x, a1.z - a0.z), -PI, PI))
			bend = maxf(bend, da / 12.0)
			var lim := sqrt(24.0 / maxf(da / 12.0, 0.002) + 2.0 * 24.0 * maxf(d - 14.0, 0.0))      # 到那个弯之前来得及降到多少
			vmax = minf(vmax, lim)
		var gas := 1.0 if vv < vmax else 0.0
		var brk := 1.0 if vv > vmax * 1.04 else 0.0
		var dr: bool = s.get("drift")
		var sv := clampf(e * (3.2 if not dr else 4.0), -1.0, 1.0)
		if _arg("--kb") == "1":      # 像真人按键盘：只有按下 / 松开，反应慢 0.12 秒
			var ek := e - clampf(float(s.get("yaw_rate")) - float(s.get("ang_v")), -2.0, 2.0) * 0.15      # 看着车的去向提前收手
			_kb.append([t, 0.0 if absf(ek) < 0.045 else signf(ek)])
			while _kb.size() > 1 and float(_kb[1][0]) <= t - 0.12:
				_kb.pop_front()
			sv = float(_kb[0][1])
			wob += absf(sv - kb_was)
			kb_was = sv
		inp(gas, sv, not dr and absf(e) > 0.20 and vv > 17.0 and bend > 0.012, use_n and bend < 0.006 and vv > 30.0 and float(s.get("nitro")) > 0.15, brk)
		if dr and not was:
			drifts += 1
		was = dr
		var w0 := float(s.get("contact"))
		var g0: bool = s.get("grounded")
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		shot += dt
		ms.append(dt * 1000.0)
		us.append(float(v.get("cost_us")))
		walls += 1 if float(s.get("contact")) > 0.0 and w0 <= 0.0 else 0
		airs += 1 if g0 and not bool(s.get("grounded")) else 0
		dist += last.distance_to(s.get("pos"))
		last = s.get("pos")
		# 量「镜头相对车」的位置：车和镜头一起挪（卡帧、换原点）屏幕上看不出来，相对位置一帧里突变才是画面跳
		var rel := cam.global_position - (s.get("pos") as Vector3)
		var nv := (rel - cp) / maxf(dt, 0.001)
		if t > 1.5 and dt > 0.008:
			if (nv - cv).length() > maxf(jerk, 60.0):
				print("[vh] 镜头跳 %.0f 米/秒 第 %.1f 秒 帧 %.0f ms 离车 %.1f 米 挡 %.1f %s" % [(nv - cv).length(), t, dt * 1000.0, rel.length(), float((v.get("cam") as Object).get("_occ")), st()])
			jerk = maxf(jerk, (nv - cv).length())
		cv = nv
		cp = rel
		if every > 0.0 and shot >= every:
			shot = 0.0
			k += 1
			await snap("auto%02d" % k)
			print("[vh] %02d %s" % [k, st()])
	ms.sort()
	us.sort()
	print("[vh] 自动驾驶 %.0f 秒：%.0f 米，平均 %.0f 公里/时，碰墙 %d，漂移 %d 把，腾空 %d 次，离中线最远 %.1f 米，镜头速度单帧最大变化 %.1f；帧 p50 %.1f p95 %.1f 最长 %.1f ms；载具脚本 p50 %.0f p95 %.0f 最长 %.0f 微秒" % [
		t, dist, dist / t * 3.6, walls, drifts, airs, off, jerk, ms[ms.size() / 2], ms[int(ms.size() * 0.95)], ms[ms.size() - 1], us[us.size() / 2], us[int(us.size() * 0.95)], us[us.size() - 1]])
	var c: Dictionary = v.get("cost")
	var o := PackedStringArray()
	for nm: String in c:
		o.append("%s %.0f" % [nm, float(c[nm]) / float(ms.size())])
	print("[vh] 每帧分段（微秒）：", " · ".join(o), "  撞飞 ", v.get("smashed"), "  打方向 %.1f 次/秒" % (wob / t))


var _bad := 0
var _kb: Array = []


## 录屏演出（_tasks/vehicle/vh_show.gd）
func _show() -> void:
	await (load("res://_tasks/vehicle/vh_show.gd") as GDScript).new().call("run", self)
	if OS.get_cmdline_user_args().has("--show-stay"):
		await get_tree().create_timer(1.0e6).timeout


func ok(nm: String, c: bool, txt := "") -> void:
	print("[vh] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		_bad += 1


## 功能自检：上下车、跟车、复位、落水、换车、状态位、挨打下车、空中召车、塞进窄地方、离开关卡
func _func() -> void:
	var pl: Node3D = m.get("player")
	var rig: Node3D = m.get("cam")
	await put(360.0, 300.0, 0.0)
	ok("上车", bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_DISABLED)
	await _secs(0.6)
	ok("主角坐在车里", bool((pl.get("visual") as Node3D).visible), str((pl.get("visual") as Node3D).global_position - (v.get("car") as Node3D).global_position))
	inp(1.0)
	await _secs(2.0)
	var s: RefCounted = v.get("sim")
	ok("主角跟着车", pl.global_position.distance_to(s.get("pos")) < 0.3 and float(s.call("speed")) > 20.0, st())
	ok("状态位", int(pl.get_meta("veh_bits")) & (1 << 19) != 0, str(pl.get_meta("veh_bits")))
	ok("高速不被索敌", bool(pl.get("dun_active")))
	v.call("swap", "wolf")
	await _secs(0.2)
	ok("换车留着车速", str(v.get("car_id")) == "wolf" and float(s.call("speed")) > 18.0, st())
	v.call("leave")
	ok("下车", not bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_INHERIT and bool(rig.is_processing()))
	await _secs(1.6)
	ok("落地", pl.call("is_on_floor") or pl.global_position.y - float(lv.call("floor_at", pl.global_position.x, pl.global_position.z)) < 0.3, str(pl.global_position))
	await _secs(1.0)      # 重车（战狼刹车最软）从 110 公里刹停要 2.5 秒上下
	ok("没人的车自己停下", float(s.call("speed")) < 4.0, "%.1f" % float(s.call("speed")))
	await _secs(1.5)
	var old: Object = v.get("car")
	pl.global_position = (v.get("car") as Node3D).global_position + Vector3(2.4, 0.2, 0)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	await _secs(0.3)
	v.call("enter")
	ok("走回去上同一辆", bool(v.get("driving")) and v.get("car") == old)
	v.call("swap", "meteor")
	# 掉海里
	s = v.get("sim")
	await _secs(1.0)
	var safe: Vector3 = s.get("safe_pos")
	s.set("pos", Vector3(0.0, 2.0, 1400.0))
	s.set("vel", Vector3(0, 0, 10))
	inp(0.0)
	await _secs(2.2)
	ok("掉海里放回路上", (s.get("pos") as Vector3).distance_to(safe) < 6.0, str(s.get("pos")))
	# 挨打
	var ml: Object = pl.get("melee")
	ml.set("hp", float(ml.get("hp")) * 0.8)
	await _secs(0.1)
	ok("挨重的被打下车", not bool(v.get("driving")))
	await _secs(1.0)
	# 空中召车
	if v.get("car") != null and is_instance_valid(v.get("car")):
		(v.get("car") as Node).queue_free()
		v.set("car", null)
	pl.set("st", 2)
	pl.global_position = Vector3(360.0, 60.0, 300.0)
	pl.set("velocity", Vector3(0, 0, 20))
	await get_tree().process_frame
	v.call("enter")
	s = v.get("sim")
	var y0: float = (s.get("pos") as Vector3).y
	var landed := false
	for i in 400:
		await get_tree().process_frame
		if bool(s.get("grounded")):
			landed = true
			break
	ok("空中召车落地", y0 > 40.0 and landed, "从 %.0f 米" % y0)
	await _secs(0.5)
	ok("落地后还在开", bool(v.get("driving")), st())
	v.call("leave", true)
	await _secs(0.3)
	# 窄地方
	var n := 0
	var bad := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 60:
		var x := rng.randf_range(-700.0, 700.0)
		var z := rng.randf_range(-700.0, 700.0)
		var y := float(lv.call("floor_at", x, z))
		if y > 12.0:
			continue
		n += 1
		var t: RefCounted = (load("res://scripts/vehicle/vh_sim.gd") as GDScript).new()
		t.call("setup", (load("res://scripts/vehicle/vh_tune.gd") as GDScript).call("of", "meteor"), func(a: float, b: float, c: float) -> float: return float(lv.call("floor_at", a, b, c)))
		var at: Array = v.call("_spot", Vector3(x, y, z), 0.0, t)
		if at.is_empty():
			bad += 1
		else:
			t.call("place", at[0], at[1])
			if not bool(t.call("fits", at[0], at[1])):
				bad += 100
	ok("随处都放得下", bad < n / 5, "%d 处里 %d 处放不下" % [n, bad])
	# 关卡没了
	await put(360.0, 300.0, 0.0)
	m.set("level", null)
	lv.queue_free()
	await _secs(0.3)
	ok("关卡拆了能脱身", not bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_INHERIT and bool(rig.is_processing()) and bool((pl.get("visual") as Node3D).visible))
	print("[vh] 功能自检 ", "PASS" if _bad == 0 else "FAIL × %d" % _bad)


## 晚上 / 别的图：开一段直线 + 漂移，拍两张
func _look() -> void:
	var pl: Node3D = m.get("player")
	var p: Vector3 = lv.call("spawn_point")
	var yaw := float(lv.call("spawn_yaw")) + PI
	if _arg("--at") != "":
		var a := _arg("--at").split(":")
		p = Vector3(float(a[0]), 0.0, float(a[1]))
		yaw = deg_to_rad(float(a[2]))
	await put(p.x, p.z, yaw, float(_arg("--v", "22")))
	inp(1.0)
	await _secs(1.2)
	await snap("look1")
	var bm: MeshInstance3D = ((v.get("fx") as Object).get("_beam") as Array)[0]
	print("[vh] 车灯 ", (v.get("fx") as Object).get("night"), " ", bm.visible, " ", bm.global_position, " ", bm.global_basis.z, " lum ", (bm.material_override as ShaderMaterial).get_shader_parameter("lum"))
	print("[vh] ", st())
	inp(1.0, 0.0, false, true)
	await _secs(0.7)
	await snap("look2")
	inp(1.0, 1.0, true)
	await _secs(0.25)
	inp(1.0, 1.0)
	await _secs(0.75)
	await snap("look3")
	(v.get("sim") as RefCounted).set("burst", 3.0)
	inp(1.0, 0.0)
	await _secs(0.1)
	inp(1.0, 0.0, false, true)
	await _secs(0.16)
	await snap("look4")
	print("[vh] ", st())


## 四台车各拍一组：停着、漂移、氮气（--cars=meteor,cat 只拍几台）
func _cars() -> void:
	for id: String in _arg("--cars", "meteor,wolf,cat,wild").split(","):
		await put(360.0, 300.0, 0.0)
		if str(v.get("car_id")) != id:
			v.call("swap", id)
		await _secs(0.7)
		await snap(id + "_1idle")
		inp(1.0)
		await _secs(2.0)
		inp(1.0, 1.0, true)
		await _secs(0.22)
		inp(1.0, 1.0)
		await _secs(0.55)
		await snap(id + "_2drift")
		print("[vh] ", id, " ", st())
		inp(1.0, 0.0)
		await _secs(0.5)
		(v.get("sim") as RefCounted).set("nitro", 1.0)
		inp(1.0, 0.0, false, true)
		await _secs(0.6)
		await snap(id + "_3nitro")
		print("[vh] ", id, " ", st())


## VS-01 氮气分层（2026-12-17）：每台车先开到中速，蓝氮起火（L0）→ 黄氮一档（L1）→ 黄氮三档（L3），每层点火后 0.10 / 0.35 秒各拍一张。
## --cars=车,车（默认 cat,wild = 史诗 / 至臻对照）；HOUR=21 看夜里尾灯
func _nos() -> void:
	for id: String in _arg("--cars", "cat,wild").split(","):
		await put(360.0, 300.0, 0.0)
		if str(v.get("car_id")) != id:
			v.call("swap", id)
		await _secs(0.5)
		var s: RefCounted = v.get("sim")
		for lv: int in [0, 1, 3]:
			inp(1.0)
			await _secs(0.8 if lv == 0 else 0.2)
			var ms0 := await _ms(0.8)      # 点火前同样车速巡航的帧时，和点火后那 0.6 秒比（同一次运行里比，别的窗口占机器也公平）
			s.set("nitro", 1.0)
			s.set("burst", float(lv))
			inp(1.0, 0.0, false, true)
			var ms1 := await _ms(0.6)
			await snap("%s_L%d_b" % [id, lv])
			print("[vh] ", id, " L", lv, " 帧时 点火前 %.1f ms → 点火后 %.1f ms  " % [ms0, ms1], st())
			inp(1.0)
			await _secs(0.6)


## 调校面板（正式入口是 F10 GM「载具」页，gm_car.gd）：这里直接把 vh_box 挂进一个容器，开着车漂一把拍下来；拖一根滑杆看档案真的变了
func _box() -> void:
	await put(360.0, 300.0, 0.0, 20.0)
	var cl := CanvasLayer.new()
	cl.layer = 59
	add_child(cl)
	var pn := PanelContainer.new()
	pn.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	pn.offset_left = -440.0
	pn.offset_top = 70.0
	pn.offset_bottom = -300.0
	cl.add_child(pn)
	var sc := ScrollContainer.new()
	pn.add_child(sc)
	var into := VBoxContainer.new()
	into.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(into)
	var bx: CanvasLayer = (load("res://scripts/vehicle/vh_box.gd") as GDScript).new()
	bx.set("ctl", v)
	bx.set("into", into)
	cl.add_child(bx)
	await _secs(0.2)
	var live: Array = into.find_children("*", "CheckButton", true, false)
	if not live.is_empty():
		(live[0] as CheckButton).button_pressed = true
	inp(1.0)
	await _secs(1.0)
	inp(1.0, 1.0, true)
	await _secs(0.2)
	inp(1.0, 1.0)
	await _secs(0.6)
	await snap("box")
	var sl: Array = into.find_children("*", "HSlider", true, false)
	var t: Dictionary = (v.get("sim") as RefCounted).get("t")
	var d0 := float(t["top"])
	ok("面板有滑杆", sl.size() > 40, "%d 根" % sl.size())
	(sl[0] as HSlider).value = d0 * 1.2
	ok("拖滑杆改档案", absf(float(t["top"]) - d0 * 1.2) < 0.5, "top %.1f → %.1f" % [d0, float(t["top"])])
	bx.call("_reset")
	ok("还原", absf(float(t["top"]) - d0) < 0.01)
	cl.queue_free()


## 草地：城里找一块草地，四台车各从路上开进去，看判定和掉速；城外海岸路上 / 路外各问几点
func _ground() -> void:
	await put(360.0, 300.0, 0.0)
	var gd: RefCounted = v.get("ground")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var at := Vector3.INF
	var road := 0
	for i in 4000:
		var x := rng.randf_range(-900.0, 900.0)
		var z := rng.randf_range(-900.0, 900.0)
		if float(gd.call("at", Vector3(x, 0, z))) > 0.5 and float(lv.call("floor_at", x, z)) < 40.0:
			var ok2 := true
			for k in 8:      # 四周 25 米都是草，才放得下一段直线
				var q := Vector3(x, 0, z) + Vector3(cos(k * 0.785), 0, sin(k * 0.785)) * 25.0
				if float(gd.call("at", q)) < 0.5:
					ok2 = false
			if ok2:
				at = Vector3(x, 0, z)
				break
		else:
			road += 1
	ok("城里找得到大块草地", at != Vector3.INF, str(at))
	if at == Vector3.INF:
		return
	for id: String in ["meteor", "wild"]:
		await put(at.x, at.z, 0.0, 0.0)
		if str(v.get("car_id")) != id:
			v.call("swap", id)
		inp(1.0)
		var s: RefCounted = v.get("sim")
		var a := 0.0
		var hi := 0.0
		var n := 0
		while a < 1.5:
			await get_tree().process_frame
			a += get_process_delta_time()
			hi = maxf(hi, float(s.get("off")))
			n += 1
		var p0: Vector3 = s.get("pos")
		print("[vh] 草地 %s 1.5 秒 %.0f 公里/时，草地最高 %.2f，开了 %.0f 米，脚下 %.0f" % [id, float(s.call("speed")) * 3.6, hi, Vector2(p0.x - at.x, p0.z - at.z).length(), float(gd.call("at", p0))])
		ok(id + " 在草地上", hi > 0.9)
	# 城外：海岸路线上算路，往外 30 米算草
	var c: Object = lv.get("coast")
	if c != null:
		var n := 0
		var bad := 0
		var path: PackedVector3Array = ((lv.get("coast_view") as Object).get("traffic") as Object).get("path")
		for i in range(0, path.size(), maxi(path.size() / 40, 1)):
			var p := path[i]
			if maxf(absf(p.x), absf(p.z)) < 980.0:
				continue
			n += 1
			if float(gd.call("at", p)) > 0.5:
				bad += 1
		ok("城外环线上都算路", n > 5 and bad <= n / 10, "%d 点里 %d 点算成草" % [n, bad])


## 别人开的车：造两个木偶按状态包的口径喂位置，看画出来对不对
func _ghost() -> void:
	await put(360.0, 300.0, 0.0)
	var pl: Node3D = m.get("player")
	var rs: Array = []
	for i in 2:
		var r: Node3D = (load("res://scripts/remote_player.gd") as GDScript).new()
		r.set("player", pl)
		r.set("mate", i == 0)
		lv.add_child(r)
		rs.append(r)
	var t := 0.0
	var acc := 0.0
	var done := false
	while t < 4.0:
		var dt := get_process_delta_time()
		t += dt
		acc += dt
		if acc > 0.05:
			acc = 0.0
			for i in 2:
				var z := 306.0 + t * 5.0 + 3.0 * i
				var x := 356.4 + 6.5 * i
				var p := Vector3(x, float(lv.call("floor_at", x, z)), z)
				var b := (1 << 19) | (i << 20) | ((2 - i) << 22) | (1 << 25)
				if t > 3.0 and i == 1:
					b = 0
				rs[i].call("push_state", p, PI + 0.35 * sin(t * 2.0), 0, 3, 100.0, "", 0, 20, Vector3(0, 0, 25), b)
		if t > 2.2 and not done:
			done = true
			await snap("ghost1")
		await get_tree().process_frame
	await snap("ghost2")
	ok("下车后人还在", bool((rs[1].get("hero") as Node3D).visible) and rs[1].get("_veh") == null)


## 同一条街：跑步 5 秒、开车 5 秒，比整帧脚本时间（引擎的 TIME_PROCESS）和绘制调用
func _perf() -> void:
	for mode: String in ["步行", "开车", "开车漂移", "步行", "开车"]:
		await put(360.0, 100.0, 0.0)
		if mode == "步行":
			v.call("leave", true)
			(v.get("car") as Node).queue_free()
			v.set("car", null)
			Input.action_press("move_forward")
			await _secs(1.0)
		else:
			inp(0.45)
			await _secs(1.0)
		var a: PackedFloat64Array = []
		var d: PackedFloat64Array = []
		var us := 0.0
		var t := 0.0
		while t < 4.0:
			if mode == "开车漂移":
				inp(1.0, 1.0, fmod(t, 1.5) < 0.2)
			await get_tree().process_frame
			t += get_process_delta_time()
			a.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			d.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			us += float(v.get("cost_us"))
		Input.action_release("move_forward")
		a.sort()
		d.sort()
		print("[vh] %s：整帧脚本 p50 %.2f p95 %.2f ms，绘制调用 p50 %.0f，其中载具 %.2f ms" % [mode, a[a.size() / 2], a[int(a.size() * 0.95)], d[d.size() / 2], us / float(a.size()) / 1000.0])


## 这几秒的平均帧时（毫秒，按真实时间）
func _ms(sec: float) -> float:
	var t0 := Time.get_ticks_usec()
	var n := 0
	while float(Time.get_ticks_usec() - t0) < sec * 1.0e6:
		await get_tree().process_frame
		n += 1
	return float(Time.get_ticks_usec() - t0) / 1000.0 / float(maxi(n, 1))


func _tap(code: Key, hold := 0.0) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	if hold > 0.0:
		await _secs(hold)
	else:
		await get_tree().process_frame
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame


func _key(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


## 端到端：正式的进图流程 + 真的键盘事件（不走自检写输入那条路）
func _real(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	m.call("_enter_level", id)
	while m.get("level") == null or bool(m.get("_switching")):
		await get_tree().process_frame
	lv = m.get("level")
	print("[vh] 正式进图 %.1f 秒" % (float(Time.get_ticks_msec() - t0) / 1000.0))
	v = m.get_node("Vehicle")
	var pl: Node3D = m.get("player")
	await _secs(1.2)
	await snap("real0")
	v.call("summon", str(v.get("car_id")))      # 2026-12-17 起召车在 F10 GM 面板「载具」页，键盘 4 不再召车
	await _secs(0.8)
	ok("GM 面板召车", bool(v.get("driving")), str(v.call("block")))
	var s: RefCounted = v.get("sim")
	_key(KEY_W, true)
	await _secs(1.6)
	ok("按 W 走起来", float(s.call("speed")) > 8.0, st())
	_key(KEY_A, true)
	_key(KEY_SHIFT, true)
	var dr := false
	var t := 0.0
	while t < 0.8:
		await get_tree().process_frame
		t += get_process_delta_time()
		dr = dr or bool(s.get("drift"))
	_key(KEY_SHIFT, false)
	ok("Shift + A 漂起来（12-17 负责人对调）", dr, st())
	await snap("real1")
	_key(KEY_A, false)
	_key(KEY_SPACE, true)
	await _secs(0.4)
	ok("空格 氮气", float(s.call("boost_k")) > 0.0 or float(s.get("nitro")) < 1.0, st())
	_key(KEY_SPACE, false)
	var id0: String = v.get("car_id")
	var wp0 := str(pl.get("weapon"))
	await _tap(KEY_TAB)
	ok("Tab 在车里没反应（不换车、不换兵器）", str(v.get("car_id")) == id0 and str(pl.get("weapon")) == wp0, str(v.get("car_id")) + " 手里 " + str(pl.get("weapon")))
	v.call("summon", "wolf" if id0 != "wolf" else "cat")
	ok("GM 面板换车", str(v.get("car_id")) != id0 and bool(v.get("driving")), str(v.get("car_id")))
	_key(KEY_S, true)
	_key(KEY_W, false)
	await _secs(2.2)
	_key(KEY_S, false)
	await _tap(KEY_F)
	await _secs(0.5)
	ok("F 下车", not bool(v.get("driving")) and int(pl.get("st")) == 0, "状态 %d" % int(pl.get("st")))
	await _secs(1.0)
	await snap("real2")
	_key(KEY_W, true)
	var p0 := pl.global_position
	await _secs(0.8)
	_key(KEY_W, false)
	ok("下车后人能走", pl.global_position.distance_to(p0) > 2.0)
	await _tap(KEY_F)
	await _secs(1.0)
	ok("下车后还能飞", int(pl.get("st")) == 2 or int(pl.get("st")) == 1, "状态 %d" % int(pl.get("st")))
	v.call("summon", str(v.get("car_id")))
	await _secs(1.5)
	ok("飞着也能召车", bool(v.get("driving")), st())
	m.call("_return_to_hall")
	await _secs(1.5)
	while bool(m.get("_switching")):
		await get_tree().process_frame
	ok("开着车回主城", not bool(v.get("driving")) and bool((pl.get("visual") as Node3D).visible) and pl.process_mode == Node.PROCESS_MODE_INHERIT and bool((m.get("cam") as Node).is_processing()))
	await _secs(0.5)
	await snap("real3")
	print("[vh] 端到端 ", "PASS" if _bad == 0 else "FAIL × %d" % _bad)
