extends Node
## PH-01 手机系统自检 + 截图：正式进图流程，Esc 唤起手机 → 画质页 → 载具 → 转场 → 车库（换车 / 详情 / 涂装）→ 使用 → 身边放车 + 性能卡 → F 上车。
##   python -I _tasks/trailer/run_hidden.py . _shots/ph_a --resolution 1600x900 [--rendering-method gl_compatibility] res://_tasks/phone/ph_test.tscn -- --city-no-raid --city-hour=17.5 [--tag=a] [--touch] [--map=hub] [--fast]
## 图：_shots/preview/ph<tag>_*.jpg；结论一行 [ph] RESULT PASS / FAIL。故意不写 class_name。

var m: Node
var tag := "a"
var fast := false
var _bad := 0


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(420.0, true, false, true).timeout.connect(func() -> void:
		print("[ph] 超时退出")
		get_tree().quit(2))
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


var _s3d := 1.0


func ok(nm: String, c: bool, txt := "") -> void:
	print("[ph] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		_bad += 1


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame


func _click(p: Vector2) -> void:
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await get_tree().process_frame


func snap(nm: String) -> void:
	if fast:
		return
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 1280 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/ph%s_%s.jpg" % [tag, nm], 0.88)


func _run() -> void:
	m = get_parent()
	tag = _arg("--tag", "a")
	fast = OS.get_cmdline_user_args().has("--fast")
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _secs(1.5)
	var map := _arg("--map", "city")
	if map != "hub":
		m.call("_enter_level", map)
		print("[ph] 开始进图 %.1f 秒" % (Time.get_ticks_msec() / 1000.0))
		var tw := 0.0
		while m.get("level") == null or bool(m.get("_switching")):
			await get_tree().process_frame
			tw += get_process_delta_time()
			if tw > 10.0:
				tw = 0.0
				print("[ph] 等进图：level=%s switching=%s paused=%s" % [m.get("level"), m.get("_switching"), get_tree().paused])
		await _secs(3.0)
	(m.get("cam") as Node).set("capture_mouse", false)
	var ph: Node = m.get_node("Phone")
	var pl: Node3D = m.get("player")
	print("[ph] 进图完成 %.1f 秒" % (Time.get_ticks_msec() / 1000.0))
	await snap("base")
	print("[ph] 拍完 base")
	# ---- 入口钮（真点一下）----
	# 隐藏窗口收不到合成的鼠标点击：直接把按下 / 松开喂给入口钮
	_s3d = get_viewport().scaling_3d_scale
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		ph.call("_btn_input", e)
	await _secs(0.05)
	ok("点入口钮开手机", ph.get("phone") != null)
	await _secs(0.4)
	await _key(KEY_ESCAPE)
	await _secs(0.4)
	ok("Esc 收手机", ph.get("phone") == null)
	ok("收起后虚化撤掉、主视口 3D 还原", float((ph.get("_blur") as Node).get("amt")) <= 0.001 and not get_tree().root.disable_3d
		and is_equal_approx(get_viewport().scaling_3d_scale, _s3d))
	# 连按：收起动画（0.26 秒）还没播完就再按 Esc 开、再按 Esc 关 —— 旧的那台收完不能把新的弄丢
	await _key(KEY_ESCAPE)
	await _secs(0.4)
	await _key(KEY_ESCAPE)
	await _secs(0.05)
	await _key(KEY_ESCAPE)
	await _secs(0.5)
	ok("连按 Esc 不丢手机", ph.get("phone") != null)
	await _key(KEY_ESCAPE)
	await _secs(0.5)
	var left := 0
	for n: Node in ph.find_children("*", "Control", true, false):
		if n.get_script() == load("res://scripts/phone/ph_phone.gd"):
			left += 1
	ok("Esc 真收掉了（场上没剩手机）", ph.get("phone") == null and left == 0, "剩 %d 台" % left)
	# ---- Esc 唤起：拍进场过程 ----
	await _key(KEY_ESCAPE)
	ok("Esc 开手机", ph.get("phone") != null)
	await _secs(0.08)
	await snap("open1")
	await _secs(0.14)
	await snap("open2")
	await _secs(0.8)
	await snap("phone")
	var bl: Node = ph.get("_blur")
	var cpt := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	ok("背景虚化", float(bl.get("amt")) > 0.99 and (not cpt or get_tree().root.disable_3d),
		"手机档主视口 3D 关=%s" % str(get_tree().root.disable_3d))
	var phone: Control = ph.get("phone")
	phone.call("tap", "app_quality")
	await _secs(0.12)
	await snap("qslide")
	await _secs(0.5)
	await snap("quality")
	phone.call("tap", "q_back")
	await _secs(0.5)
	if map == "hub":
		phone.call("tap", "app_car")
		await _secs(2.4)
		await snap("hub_garage")
		var g0: Node = ph.get("garage")
		ok("大厅也能进车库", g0 != null)
		if g0 != null:
			g0.call("tap", "x")
		await _secs(1.2)
		ok("关车库", ph.get("garage") == null)
		_end()
		return
	# ---- 载具：转场 ----
	phone.call("tap", "app_car")
	# 按转场自己的时钟拍（自检机器帧率低，墙钟对不上）
	var w: Node = null
	while w == null:
		await get_tree().process_frame
		for c: Node in ph.get_children():
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("ph_wipe.gd"):
				w = c
	for at: float in [0.12, 0.24, 0.36, 0.55, 0.7, 0.82, 1.0]:
		while is_instance_valid(w) and float(w.get("_t")) < at:
			await get_tree().process_frame
		await snap("wipe_%03d" % int(at * 100.0))
	for at2: float in [0.1, 0.25, 0.4]:
		while is_instance_valid(w) and float(w.get("_iris_t")) < at2:
			await get_tree().process_frame
		await snap("iris_%03d" % int(at2 * 100.0))
	while is_instance_valid(w):
		await get_tree().process_frame
	var g: Node = ph.get("garage")
	ok("车库建好", g != null and bool(g.get("built")))
	await _secs(1.4)
	await snap("garage")
	ok("车库时主视口不画 3D", get_tree().root.disable_3d)
	ok("主角停住", pl.process_mode == Node.PROCESS_MODE_DISABLED)
	g.call("select", 1)
	await _secs(0.22)
	await snap("swap")
	await _secs(0.8)
	await snap("garage2")
	g.call("tap", "detail")
	g.call("set_skin", 2)
	await _secs(0.7)
	await snap("detail")
	g.call("tap", "drop")
	await _secs(0.4)
	await snap("drop")
	g.call("tap", "drop")
	g.call("select", 2)
	await _secs(0.9)
	await snap("garage3")
	# ---- 没解锁的车：购买确认 → 解锁动画（按动画自己的时钟拍）----
	# 自检存档（测试模式每次开机清空，不碰正式档）：先把信用点清到买不起，看拦不拦；再给够信用点买
	var C: GDScript = load("res://scripts/phone/ph_cars.gd")
	var P: GDScript = load("res://scripts/raid_profile.gd")
	var ids2: Array = g.get("ids")
	var lk := ""
	for id: String in ids2:
		if not bool(C.call("owned", id)):
			lk = id
			break
	ok("有锁着的车", lk != "", lk)
	g.call("select", ids2.find(lk))
	await _secs(1.0)
	await snap("locked")
	P.call("add_lingshi", -int(P.call("lingshi")))
	g.call("tap", "use")
	await _secs(0.6)
	ok("点购买弹确认框", int(g.get("_buy_to")) == 1)
	await snap("buy_poor")
	g.call("tap", "buy_ok")
	ok("信用点不够买不了", not bool(C.call("owned", lk)) and int(g.get("_buy_to")) == 1)
	var price := int((C.call("of", lk) as Dictionary)["price"])
	P.call("add_lingshi", price + 5000)
	await _secs(0.3)
	await snap("buy")
	g.call("tap", "buy_ok")
	ok("买到了", bool(C.call("owned", lk)))
	ok("扣了信用点", int(P.call("lingshi")) == 5000, "剩 %d" % int(P.call("lingshi")))
	for at3: float in [0.3, 0.5, 0.75, 1.05, 1.3, 1.8]:
		while float(g.get("_unl_t")) >= 0.0 and float(g.get("_unl_t")) < at3:
			await get_tree().process_frame
		await snap("unlock_%03d" % int(at3 * 100.0))
	while float(g.get("_unl_t")) >= 0.0:
		await get_tree().process_frame
	await _secs(0.3)
	await snap("unlocked")
	# ---- 飞行器：能买，买了按钮是「召唤」（VA-01 起能飞）----
	var air := "bamboo"
	g.call("select", ids2.find(air))
	await _secs(1.0)
	await snap("air_locked")
	P.call("add_lingshi", int((C.call("of", air) as Dictionary)["price"]))
	g.call("tap", "use")
	await _secs(0.5)
	g.call("tap", "buy_ok")
	ok("飞行器能买", bool(C.call("owned", air)))
	while float(g.get("_unl_t")) >= 0.0:
		await get_tree().process_frame
	await _secs(0.4)
	await snap("air_owned")
	ok("飞行器买了能召唤", bool(C.call("usable", air)) and not str(g.get("_msg")).contains("开发中"))
	g.call("select", ids2.find(lk))
	await _secs(0.8)
	# ---- 召唤刚买的车 ----
	var want := lk
	g.call("tap", "use")
	await _secs(0.3)
	await snap("use_wipe")
	while ph.get("garage") != null or bool(ph.get("_busy")):
		await get_tree().process_frame
	await _secs(0.6)
	var v: Node = m.get("_veh")
	var car: Variant = v.get("car") if v != null else null
	ok("身边放了车", car != null and is_instance_valid(car) and str(v.get("car_id")) == want and not bool(v.get("driving")),
		"car=%s" % (str(v.get("car_id")) if v != null else "-"))
	if car != null and is_instance_valid(car):
		ok("车在主角 9 米内", pl.global_position.distance_to((car as Node3D).global_position) < 9.0, "%.1f 米" % pl.global_position.distance_to((car as Node3D).global_position))
	ok("世界恢复", not get_tree().root.disable_3d and pl.process_mode != Node.PROCESS_MODE_DISABLED and not get_tree().paused)
	ok("性能卡", str(ph.get("_card_id")) == want)
	await snap("used")
	# 走到车边：直接挪过去，看「F 上车」
	if car != null and is_instance_valid(car):
		var cp := (car as Node3D).global_position
		pl.global_position = cp + (pl.global_position - cp).normalized() * 3.0 + Vector3.UP * 0.3
		await _secs(0.8)
		ok("F 上车提示", float(ph.get("_hint_k")) > 0.5)
		await snap("hint")
		await _key(KEY_F)
		await _secs(0.6)
		ok("F 上车", bool(v.get("driving")))
		await _secs(1.2)
		await snap("drive")
		await _secs(8.0)
		await snap("drive_fold")
		# ---- 在天上召车：人在 45 米高空，车落到脚下最近能放平的地面，头上标「座驾 · 多少米」 ----
		v.call("leave", true)
		await _secs(0.6)
		var hi := pl.global_position + Vector3(0, 45.0, 0)
		pl.global_position = hi
		var why := str(v.call("park", want, 0))
		ok("空中能召车", why == "", why)
		ph.set("_pin_t", 14.0)
		pl.global_position = hi
		await get_tree().process_frame      # 车节点下一帧才按 sim 摆到位
		await get_tree().process_frame
		var car2: Variant = v.get("car")
		if car2 != null and is_instance_valid(car2):
			hi = pl.global_position      # 大城会挪原点（wrapped）：按召完这一刻主角的位置量
			var cp2 := (car2 as Node3D).global_position
			ok("车落在地上、离脚下近", hi.y - cp2.y > 30.0 and Vector2(cp2.x - hi.x, cp2.z - hi.z).length() < 41.0,
				"高差 %.1f 水平 %.1f" % [hi.y - cp2.y, Vector2(cp2.x - hi.x, cp2.z - hi.z).length()])
		for i in 20:
			pl.global_position = hi
			pl.velocity = Vector3.ZERO
			await get_tree().process_frame
		ok("座驾标记", float(ph.get("_pin_k")) > 0.5)
		await snap("air_park")
		# ---- 召唤飞行器（人在天上 → 直接上机），右上角性能卡换成飞行器那几项 ----
		pl.global_position = pl.global_position + Vector3(0, 10.0, 0)
		var why2 := str(v.call("park", air, 0))
		ph.set("_card_id", air)
		ph.set("_card_t", 0.0)
		await _secs(1.5)
		var va: Variant = v.get("air")
		ok("召唤飞行器", why2 == "" and is_instance_valid(va) and is_instance_valid((va as Node).get("craft")) and str((va as Node).get("id")) == air, why2)
		ok("性能卡认得飞行器", float(ph.get("_card_k")) > 0.9)
		await snap("air_card")
	_end()


func _end() -> void:
	print("[ph] RESULT ", "PASS" if _bad == 0 else "FAIL (%d)" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)
