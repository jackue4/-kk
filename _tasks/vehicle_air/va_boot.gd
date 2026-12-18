extends Node
## VA-01 · 飞行器进图实测（照 _tasks/vehicle/vh_boot.gd）：把人直接送进一张图，按脚本飞、截图、量帧时间。
##   bash _tasks/vehicle_air/run.sh <标签> <段,段…> [引擎参数…]；段见下面的 _xxx。MAP=sfgate 换图；ID=jet 指定一架（默认四架轮一遍）
##   手动试：... va_test.tscn -- --play --id=sword（进图直接坐上去，键鼠 / 手柄 / --touch 都行）
var m: Node
var v: Node          # VhCtl
var lv: Node3D
var tag := "a"
var ft: Array = []   # 帧时间（毫秒）
var cost: Array = []
const LV := {"city": "res://scripts/city/city_level.gd", "sfgate": "res://scripts/sfgate/sf_level.gd", "nyc": "res://scripts/nyc/ny_level.gd", "tokyo_tower": "res://scripts/tokyo_tower/tt_level.gd"}
const IDS := ["bamboo", "sword", "jet", "kite"]


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--play"):
		get_tree().create_timer(float(_arg("--dog", "300")), true, false, true).timeout.connect(func() -> void:
			print("[va] 超时退出")
			get_tree().quit(2))
	_run.call_deferred()


func _process(dt: float) -> void:
	if v != null and bool(v.get("driving")):
		ft.append(dt * 1000.0)
		cost.append(float(v.get("cost_us")) / 1000.0)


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
	await _enter(id)
	v = m.get_node("Vehicle")
	(m.get("cam") as Node).set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.get_cmdline_user_args().has("--play"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		(m.get("cam") as Node).set("capture_mouse", true)
		v.call("summon", _arg("--id", "sword"))
		return
	for st: String in _arg("--do", "show").split(","):
		print("[va] ==== ", st)
		await call("_" + st)
	_perf()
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


## 人放到 (x, z) 地上（h > 0 = 离地 h 米的空中）、朝 yaw，召这一架坐上去
func put(id: String, x: float, z: float, yaw: float, h := 0.0, speed := 0.0) -> RefCounted:
	if bool(v.get("driving")):
		v.call("leave", true)
	await get_tree().process_frame
	var pl: Node3D = m.get("player")
	pl.call("force_ground")
	var gy := float(lv.call("floor_at", x, z, 9999.0 if h > 0.0 else 50.0))
	pl.global_position = Vector3(x, gy + 0.05 + h, z)
	pl.set("velocity", Vector3(sin(yaw), 0.0, cos(yaw)) * speed)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	(m.get("cam") as Node).call("snap", yaw + PI, -0.2, 8.0)
	await _secs(0.5)
	v.set("auto_input", true)
	v.set("car_id", id)
	var air: Node = v.get("air")
	air.set("id", id)
	var t0 := Time.get_ticks_usec()
	var ok: bool = v.call("enter")
	print("[va] 上机 %s %.1f ms%s" % [id, float(Time.get_ticks_usec() - t0) / 1000.0, "" if ok else "  上不了：" + str(v.call("block"))])
	var s: RefCounted = v.get("sim")
	if s != null:
		s.set("yaw", yaw)
		if speed > 0.0:
			s.set("vel", Vector3(sin(yaw), 0, cos(yaw)) * speed)
	return s


func inp(s: RefCounted, gas := 0.0, steer := 0.0, climb := 0.0, nitro := false, brake := 0.0, side := 0.0) -> void:
	s.set("in_gas", gas)
	s.set("in_steer", steer)
	s.set("in_climb", climb)
	s.set("in_nitro", nitro)
	s.set("in_brake", brake)
	s.set("in_side", side)


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(960, 960 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/va%s_%s.jpg" % [tag, nm], 0.86)


func st(s: RefCounted) -> String:
	return "速 %.0f km/h 高 %.0f 离地 %.1f 偏航 %.0f° 侧倾 %.0f° 罐 %.2f wing %.2f %s" % [float(s.call("speed")) * 3.6, (s.get("pos") as Vector3).y, float(s.get("gc")), rad_to_deg(float(s.get("yaw"))), rad_to_deg(float(s.get("bank"))), float(s.get("fuel")), float(s.get("wing")), "失速" if bool(s.get("stall")) else ""]


func _ids() -> Array:
	var one := _arg("--id")
	return [one] if one != "" else IDS


# ---------- 段 ----------

## 每架：停在街上 → 起飞爬升 → 巡航 → 推进 → 压弯 → 俯冲 → 侧闪；每步一张
func _show() -> void:
	for id: String in _ids():
		var s := await put(id, 360.0, 300.0, 0.0)
		if s == null:
			continue
		await _secs(0.8)
		await snap(id + "_1_board")
		inp(s, 0.6, 0.0, 1.0)
		await _secs(2.2)
		await snap(id + "_2_climb")
		print("[va] ", id, " 爬升 ", st(s))
		inp(s, 1.0, 0.0, 0.3)
		await _secs(3.0)
		await snap(id + "_3_cruise")
		print("[va] ", id, " 巡航 ", st(s))
		inp(s, 1.0, 0.0, 0.0, true)
		await _secs(0.7)
		await snap(id + "_4_boost")
		print("[va] ", id, " 推进 ", st(s))
		inp(s, 1.0, 1.0, 0.0)
		await _secs(1.0)
		await snap(id + "_5_turn")
		print("[va] ", id, " 压弯 ", st(s))
		inp(s, 1.0, 0.0, -1.0)
		await _secs(0.9)
		await snap(id + "_6_dive")
		print("[va] ", id, " 俯冲 ", st(s))
		inp(s, 1.0, 0.0, 0.5)
		s.set("in_dodge", 1)
		await _secs(0.18)
		await snap(id + "_7_dodge")
		inp(s, 0.0, 0.0, 0.0, false, 1.0)
		await _secs(1.5)
		await snap(id + "_8_brake")
		print("[va] ", id, " 刹车 ", st(s), " 撞 ", s.get("hits"))


## 低空穿楼：贴着街飞一段（看拉起警告、擦墙、下洗尘）
func _low() -> void:
	for id: String in _ids():
		var s := await put(id, 360.0, 260.0, 0.0, 8.0, 25.0)
		if s == null:
			continue
		inp(s, 1.0)
		await _secs(1.2)
		await snap(id + "_low1")
		inp(s, 1.0, 0.6)
		await _secs(1.2)
		await snap(id + "_low2")
		print("[va] ", id, " 低空 ", st(s), " 撞 ", s.get("hits"))
		inp(s, 0.0, 0.0, -0.6, false, 1.0)
		await _secs(3.5)
		await snap(id + "_land")
		print("[va] ", id, " 落地 ", st(s), " 着地 ", s.get("grounded"))


## 高空长飞：量帧时间（--secs=秒）
func _tour() -> void:
	for id: String in _ids():
		var s := await put(id, 300.0, 200.0, 0.6, 60.0, 30.0)
		if s == null:
			continue
		var t := 0.0
		var dur := float(_arg("--secs", "8"))
		var n := 0
		while t < dur:
			inp(s, 1.0, sin(t * 0.5) * 0.6, sin(t * 0.37) * 0.4, fmod(t, 5.0) > 3.5)
			await get_tree().process_frame
			t += get_process_delta_time()
			if t > dur * 0.5 and n == 0:
				n = 1
				await snap(id + "_tour")
		print("[va] ", id, " 长飞 ", st(s), " 撞 ", s.get("hits"))


## 下机：低空停住 / 高空跳机
func _leave() -> void:
	var s := await put("kite", 360.0, 300.0, 0.0)
	inp(s, 0.0, 0.0, 1.0)
	await _secs(2.5)
	v.call("leave")
	await _secs(0.3)
	await snap("leave_high")
	var pl: Node3D = m.get("player")
	print("[va] 高空下机：人 y=%.1f 飞行器还在=%s" % [pl.global_position.y, str(v.get("car") != null and is_instance_valid(v.get("car")))])
	await _secs(2.0)
	s = await put("bamboo", 360.0, 300.0, 0.0)
	await _secs(0.5)
	v.call("leave")
	await _secs(0.5)
	await snap("leave_low")
	print("[va] 地面下机：飞行器还在=%s" % str(v.get("car") != null and is_instance_valid(v.get("car"))))
	v.set("auto_input", false)
	var ok: bool = v.call("enter")
	print("[va] 走回去再上机：", ok)


## 联机木偶：造一个假的远端玩家（只有 vh_ghost 要的几个字段），按状态位让它开四架，跟在自己后面飞
func _ghost() -> void:
	var s := await put("sword", 360.0, 300.0, 0.0, 30.0, 20.0)
	var src := GDScript.new()
	src.source_code = "extends Node3D\nvar flags := 0\nvar visual: Node3D\nvar hero: Node3D\nvar _vel := Vector3.ZERO\n"
	src.reload()
	var rs: Array = []
	for i in 4:
		var r := Node3D.new()
		r.set_script(src)
		lv.add_child(r)
		var vis := Node3D.new()
		r.add_child(vis)
		var h: Node3D = (load("res://scripts/voxel_hero.gd") as GDScript).new({}, true, false, 2, "")
		vis.add_child(h)
		h.rotation.y = PI
		r.set("visual", vis)
		r.set("hero", h)
		r.set("flags", (1 << 19) | (1 << 27) | (i << 20) | ((1 << 25) if i == 2 else 0))
		rs.append(r)
	var g: Array = [null, null, null, null]
	var t := 0.0
	var shot := false
	while t < 3.0:
		inp(s, 0.5, 0.0, 0.0)
		var dt := get_process_delta_time()
		var p: Vector3 = s.get("pos")
		var yaw: float = s.get("yaw")
		for i in 4:
			var r: Node3D = rs[i]
			var off := Vector3((float(i) - 1.5) * 6.0, 2.0 + sin(t * 2.0 + float(i)) * 0.5, 14.0)
			r.global_position = p + Basis(Vector3.UP, yaw) * off
			r.set("_vel", s.get("vel"))
			(r.get("visual") as Node3D).rotation.y = yaw + PI + sin(t) * 0.3
			g[i] = (load("res://scripts/vehicle/vh_ghost.gd") as GDScript).call("tick", r, g[i], dt)
		await get_tree().process_frame
		t += dt
		if t > 1.5 and not shot:
			shot = true
			await snap("ghost")
			for gg: Variant in g:
				var cr: Node3D = (gg as Node).get("craft")
				print("[va] 木偶机身 ", cr.global_position.snapped(Vector3.ONE * 0.1), " 可见 ", cr.is_visible_in_tree(), " 我 ", (s.get("pos") as Vector3).snapped(Vector3.ONE * 0.1))
	print("[va] 木偶：", g.map(func(x: Variant) -> String: return str(x != null and is_instance_valid(x) and (x as Node).has_meta("va"))))
	for r: Node3D in rs:
		r.set("flags", 0)
		(load("res://scripts/vehicle/vh_ghost.gd") as GDScript).call("tick", r, g[rs.find(r)], 0.016)
	print("[va] 木偶下机后 hero 可见：", rs.map(func(r: Node3D) -> bool: return (r.get("hero") as Node3D).visible))


## 镜头平滑度：按脚本做几段动作（直飞、满舵转、反打、侧闪、推进、俯冲拉起），中间模拟鼠标上下左右拖镜头（不均匀的输入），
## 每帧记机身在屏幕上的位置和镜头朝向，量：机身在屏幕上的抖（二阶差分，像素）、拖镜头时机身在屏幕上偏了多少、镜头角加速度的尖峰
func _camq() -> void:
	for id: String in _ids():
		var s := await put(id, 360.0, 300.0, 0.0, 40.0, 30.0 if id != "bamboo" else 10.0)
		if s == null:
			continue
		inp(s, 1.0)
		await _secs(2.0)
		var rig: CameraRig = m.get("cam")
		var c3 := rig.cam
		var vc: RefCounted = (v.get("air") as Node).get("cam")
		var vp := get_viewport().get_visible_rect().size
		var segs := [["直飞", 1.5, 1.0, 0.0, 0.0, false, 0], ["满舵左", 2.0, 1.0, 1.0, 0.0, false, 0], ["反打右", 1.2, 1.0, -1.0, 0.0, false, 0],
			["松手", 1.0, 1.0, 0.0, 0.0, false, 0], ["侧闪", 0.8, 1.0, 0.0, 0.0, false, 1], ["推进", 1.2, 1.0, 0.0, 0.0, true, 0],
			["俯冲", 1.0, 1.0, 0.0, -1.0, false, 0], ["拉起", 1.0, 1.0, 0.0, 1.0, false, 0],
			["拖上", 0.7, 1.0, 0.0, 0.0, false, 2], ["拖下", 1.0, 1.0, 0.0, 0.0, false, 3], ["拖左右", 1.2, 1.0, 0.0, 0.0, false, 4], ["回正", 2.5, 1.0, 0.0, 0.0, false, 0]]
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for sg: Array in segs:
			var pts: Array = []
			var fw: Array = []
			var dts: Array = []
			var tt := 0.0
			var n_drag := 0
			if int(sg[6]) == 1:
				s.set("in_dodge", 1)
			while tt < float(sg[1]):
				inp(s, float(sg[2]), float(sg[3]), float(sg[4]), bool(sg[5]))
				var mode := int(sg[6])
				if mode >= 2 and rng.randf() < 0.7:      # 鼠标事件不是每帧都有、大小也不均匀
					var amt := rng.randf_range(0.004, 0.03)
					if mode == 2:
						rig.pitch = clampf(rig.pitch + amt, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
					elif mode == 3:
						rig.pitch = clampf(rig.pitch - amt, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
					else:
						rig.yaw += amt * (1.0 if tt < float(sg[1]) * 0.5 else -1.0)
					n_drag += 1
				await get_tree().process_frame
				tt += get_process_delta_time()
				dts.append(maxf(get_process_delta_time(), 0.001))
				var cc: Vector3 = s.call("draw_center")
				pts.append(c3.unproject_position(cc) / vp.y * 1000.0)      # 按 1000 像素高折算
				fw.append(-c3.global_basis.z)
				if vc != null and OS.get_cmdline_user_args().has("--camq-dbg"):
					print("[dbg] %s %s t=%.2f occ=%.2f lift=%.2f dist=%.2f surge=%.2f pit=%.3f yaw=%.3f vlag=%.2f fov=%.1f pv=%.2f gc=%.1f y=%.1f" % [id, str(sg[0]), tt, float(vc.get("_occ_k")), float(vc.get("_lift")), float(vc.get("dist")), float(vc.get("_surge")), float(vc.get("pit")), float(vc.get("yaw")), float(vc.get("_vlag")), float(vc.get("fov")), float(vc.get("_pv")), float(s.get("gc")), cc.y])
			# 抖：屏幕上的速度（像素 / 秒）相邻两帧差多少，再按 60 帧折回「像素 / 帧」—— 帧时不匀本身不算抖，突然跳一下才算
			var jit := 0.0
			var jdt := ""
			for i in range(2, pts.size()):
				var v1 := ((pts[i] as Vector2) - (pts[i - 1] as Vector2)) / float(dts[i])
				var v0 := ((pts[i - 1] as Vector2) - (pts[i - 2] as Vector2)) / float(dts[i - 1])
				if (v1 - v0).length() / 60.0 > jit:
					jit = (v1 - v0).length() / 60.0
					jdt = "%.0f/%.0f ms" % [float(dts[i - 1]) * 1000.0, float(dts[i]) * 1000.0]
			var drift := 0.0
			for q: Vector2 in pts:
				drift = maxf(drift, q.distance_to(pts[0]))
			var ang := 0.0
			for i in range(1, fw.size() - 1):
				var a1 := rad_to_deg((fw[i - 1] as Vector3).angle_to(fw[i])) / float(dts[i]) / 60.0      # 折成 60 帧的「度 / 帧」
				var a2 := rad_to_deg((fw[i] as Vector3).angle_to(fw[i + 1])) / float(dts[i + 1]) / 60.0
				ang = maxf(ang, absf(a2 - a1))
			var last: Vector2 = pts[-1]
			print("[va] 镜头 %s %-4s 抖 %.1f 像素（%s）  机身偏离起点 %.0f  屏幕位置 (%.0f, %.0f)  镜头角加速度尖峰 %.2f°/帧²" % [id, str(sg[0]), jit, jdt, drift, last.x * vp.y / 1000.0 / vp.x * 100.0, last.y / 10.0, ang])
			if str(sg[0]) == "满舵左" or str(sg[0]) == "拖上":
				await snap("%s_cam_%s" % [id, "turn" if str(sg[0]) == "满舵左" else "dragup"])


## 上车拉远 / 速度缓动拉远 / 运动模糊（载具通用件 vh_camfx）：空中悬停上机 → 满油门 5 秒 → 推进 2 秒 → 松手刹车 5 秒，
## 每 0.25 秒打印镜头离机身多远、视野、径向拖影强度、drive、速度线；中间截三张（上机后、满速推进、减速后）
func _zoom() -> void:
	for id: String in _ids():
		var s := await put(id, 360.0, 300.0, 0.0, 30.0, 0.0 if id != "jet" else 40.0)
		if s == null:
			continue
		var rig: CameraRig = m.get("cam")
		var vc: RefCounted = (v.get("air") as Node).get("cam")
		var fxk: RefCounted = vc.get("fx")
		var mat: ShaderMaterial = m.get("_blur_mat")
		var plan := [[0.0, false, 0.0, 1.6, "上机"], [1.0, false, 0.0, 5.0, "满油门"], [1.0, true, 0.0, 2.0, "推进"], [0.0, false, 1.0, 5.0, "刹车"]]
		for ph: Array in plan:
			var tt := 0.0
			var nx := 0.0
			while tt < float(ph[3]):
				inp(s, float(ph[0]), 0.0, 0.0, bool(ph[1]), float(ph[2]))
				await get_tree().process_frame
				tt += get_process_delta_time()
				if tt >= nx:
					nx += 0.25
					var c: Vector3 = s.call("draw_center")
					print("[va] 拉远 %s %s t=%.2f 速 %3.0f km/h  距 %5.2f  拉远 %.2f 缓动 %.2f  视野 %5.1f  拖影 %.2f drive %.2f 速度线 %.2f" % [id, str(ph[4]), tt, float(s.call("speed")) * 3.6,
						rig.cam.global_position.distance_to(c), float(fxk.call("far")), float(fxk.get("zoom")), rig.cam.fov, rig.blur_strength, float(mat.get_shader_parameter(&"drive")), rig.rush_view])
			await snap("%s_zoom_%d" % [id, plan.find(ph)])


## 看哪飞哪：巡航中模拟鼠标把镜头往上抬 → 停手保持 → 放回水平 → 往下压 → 放回水平；每 0.25 秒打印镜头上下角、目标 / 实际爬升角、高度、
## 机身在屏幕上的位置（瞄准时机身要一直在画面里），爬升和俯冲各截一张
func _aim() -> void:
	for id: String in _ids():
		var s := await put(id, 360.0, 300.0, 0.0, 60.0, 30.0 if id != "bamboo" else 15.0)
		if s == null:
			continue
		var rig: CameraRig = m.get("cam")
		var vc: RefCounted = (v.get("air") as Node).get("cam")
		var vp := get_viewport().get_visible_rect().size
		inp(s, 1.0)
		await _secs(1.5)
		var plan := [[0.36, 0.6, 3.0, "抬头"], [0.0, 0.6, 3.0, "放平"], [-0.36, 0.6, 3.0, "低头"], [0.0, 0.6, 3.0, "再放平"]]
		var base := rig.pitch
		for ph: Array in plan:
			var tt := 0.0
			var nx := 0.0
			var p0 := rig.pitch
			while tt < float(ph[1]) + float(ph[2]):
				inp(s, 1.0)
				# 鼠标拖：前 ph[1] 秒把镜头从原来的角拖到 base + ph[0]，之后停手
				var u := clampf(tt / float(ph[1]), 0.0, 1.0)
				rig.pitch = lerpf(p0, base + float(ph[0]), u)
				s.set("aim_on", true)
				s.set("in_aim", float(vc.call("aim_cmd")))
				await get_tree().process_frame
				tt += get_process_delta_time()
				if tt >= nx:
					nx += 0.25
					var vv: Vector3 = s.get("vel")
					var sp := rig.cam.unproject_position(s.call("draw_center") as Vector3)
					print("[va] 瞄 %s %s t=%.2f 镜头上下 %5.1f°  目标 %5.1f°  航迹 %5.1f°  高 %5.1f  速 %3.0f  机身在屏幕 (%.0f%%, %.0f%%)" % [id, str(ph[3]), tt,
						rad_to_deg(float((vc.get("orbit") as Vector2).y)), rad_to_deg(float(vc.call("aim_cmd"))), rad_to_deg(atan2(vv.y, Vector2(vv.x, vv.z).length())),
						(s.get("pos") as Vector3).y, vv.length() * 3.6, sp.x / vp.x * 100.0, sp.y / vp.y * 100.0])
			if str(ph[3]) == "抬头" or str(ph[3]) == "低头":
				await snap("%s_aim_%s" % [id, "up" if str(ph[3]) == "抬头" else "dn"])


## 开着载具按 Esc 开手机，鼠标左键点手机上的按钮（12-17 负责人报：点不了按钮，左键反倒让飞行器侧闪）。
## 飞行器（空中巡航）和汽车（地上开）各来一遍：真实地往输入队列塞左键按下 / 松开 → 手机要翻到画质页、载具不许侧闪；
## 收起手机后光标锁着时再点一下左键 → 载具照样不许侧闪（左键不归载具）
func _phone() -> void:
	var ph: Node = null
	for c: Node in m.get_children():
		if c.has_method("open_phone"):
			ph = c
	if ph == null:
		print("[va] 手机 没找到 ph_ctl —— 跳过")
		return
	var car_id: String = str((load("res://scripts/vehicle/vh_tune.gd") as GDScript).get("ORDER")[0])
	for kind: String in ["air", "car"]:
		var s: RefCounted = null
		if kind == "air":
			s = await put("sword", 360.0, 300.0, 0.0, 40.0, 30.0)
		else:
			if bool(v.get("driving")):
				v.call("leave", true)
			await get_tree().process_frame
			var pl: Node3D = m.get("player")
			pl.call("force_ground")
			pl.global_position = Vector3(360.0, float(lv.call("floor_at", 360.0, 300.0)) + 0.05, 300.0)
			await _secs(0.6)
			v.set("auto_input", true)
			v.set("car_id", car_id)
			v.call("enter")
			s = v.get("sim")
		if s == null:
			print("[va] 手机 %s 上不了载具" % kind)
			continue
		await _secs(0.8)
		ph.call("open_phone")
		await _secs(0.8)
		var phone: Control = ph.get("phone")
		var hits: Dictionary = phone.get("_hits")
		var body: Control = phone.get("_phone")
		var scr: Control = phone.get("_scr")
		var r: Rect2 = hits.get("app_quality", Rect2())
		var at := body.get_global_transform() * (scr.position + r.get_center())
		var d0: float = s.get("dodge_t") if kind == "air" else 0.0
		var y0: float = s.get("yaw")
		for down: bool in [true, false]:
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = down
			mb.position = at
			mb.global_position = at
			Input.parse_input_event(mb)
			await get_tree().process_frame
			await get_tree().process_frame
		await _secs(0.3)
		var page := int(phone.get("_page_to"))
		var dodged := kind == "air" and float(s.get("dodge_t")) < d0
		print("[va] 手机 %s 光标 %s 点「画质」→ 手机页 %d（要 1）%s  载具侧闪 %s（要 false）  偏航变了 %.3f" % [kind, str(Input.mouse_mode), page, "✓" if page == 1 else "✗ 按钮没收到", str(dodged), absf(wrapf(float(s.get("yaw")) - y0, -PI, PI))])
		await snap("phone_%s" % kind)
		ph.call("close_phone")
		await _secs(0.6)
		# 光标锁着（正在开）时左键：不归载具
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var d1: float = s.get("dodge_t") if kind == "air" else 0.0
		for down: bool in [true, false]:
			var mb2 := InputEventMouseButton.new()
			mb2.button_index = MOUSE_BUTTON_LEFT
			mb2.pressed = down
			mb2.position = Vector2(800, 450)
			mb2.global_position = Vector2(800, 450)
			Input.parse_input_event(mb2)
			await get_tree().process_frame
		await _secs(0.2)
		print("[va] 手机 %s 收起后左键：载具侧闪 %s（要 false）" % [kind, str(kind == "air" and float(s.get("dodge_t")) < d1)])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _perf() -> void:
	if ft.is_empty():
		return
	var a: Array = ft.duplicate()
	a.sort()
	var c: Array = cost.duplicate()
	c.sort()
	var sum := 0.0
	for x: float in a:
		sum += x
	var cs := 0.0
	for x: float in c:
		cs += x
	print("[va] 帧时 平均 %.1f ms  P95 %.1f  最大 %.1f  ·  飞行器脚本 平均 %.2f ms  P95 %.2f  最大 %.2f  (%d 帧)" % [sum / a.size(), a[int(a.size() * 0.95)], a[-1], cs / c.size(), c[int(c.size() * 0.95)], c[-1], a.size()])
