extends Node
## GM 面板（F10）进图自检：正式进图流程 + 真发按键。查页签齐不齐、每页截图、召车 / 边开边调 / 换车 / 下车、旧快捷键都不响应了、传送、换角色。
##   python -I _tasks/trailer/run_hidden.py . _shots/gm_a --resolution 1600x900 [--rendering-method gl_compatibility] res://_tasks/gm/gm_test.tscn -- --city-no-raid --city-machi=off --city-hour=13 [--tag=a] [--touch]
## 图：_shots/preview/gm<tag>_*.jpg；结论一行 [gm] PASS / FAIL。故意不写 class_name。

var m: Node
var tag := "a"
var _bad := 0


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("[gm] 超时退出")
		get_tree().quit(2))
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func ok(nm: String, c: bool, txt := "") -> void:
	print("[gm] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		_bad += 1


func _tap(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)
	await _secs(0.3)


func _hold(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 1280 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/gm%s_%s.jpg" % [tag, nm], 0.88)


func _run() -> void:
	m = get_parent()
	tag = _arg("--tag", "a")
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _secs(1.0)
	m.call("_enter_level", _arg("--map", "city"))
	while m.get("level") == null or bool(m.get("_switching")):
		await get_tree().process_frame
	await _secs(2.5)
	(m.get("cam") as Node).set("capture_mouse", false)
	var pl: Node3D = m.get("player")
	var v: Node = m.get_node("Vehicle")
	var en: Node = m.get_node("GameDebugEntry")

	# 旧快捷键：都不该再开东西 / 召车
	for k: Key in [KEY_4, KEY_F5, KEY_F6, KEY_F7, KEY_F9, KEY_F11, KEY_F12]:
		await _tap(k)
	await _secs(0.4)
	var stray := m.find_children("TodGm", "", true, false).size() + m.find_children("*Tuner*", "", true, false).size()
	ok("旧键 4 / F5 / F6 / F7 / F9 / F11 / F12 都不响应", not bool(v.get("driving")) and not bool(en.call("panel_open")) and stray == 0, "开车=%s 面板=%s 多出的面板=%d" % [v.get("driving"), en.call("panel_open"), stray])

	await _tap(KEY_F10)
	await _secs(2.0)
	ok("F10 打开 GM 面板", bool(en.call("panel_open")))
	var panel: Node = en.get("_panel")
	var tabs: TabContainer = panel.get("_tabs")
	var titles: Array[String] = []
	for i in tabs.get_tab_count():
		titles.append(tabs.get_tab_title(i))
	print("[gm] 页签：", " / ".join(titles))
	for need: String in ["载具", "场景", "角色", "时段", "画面", "性能"]:
		ok("有「%s」页" % need, titles.has(need))
	for i in tabs.get_tab_count():
		tabs.current_tab = i
		await _secs(0.5)
		await snap("tab%d" % i)
	panel.call("show_page", "载具")
	await _secs(0.3)
	var car: Node = (panel.get("_gm") as Dictionary).get("载具")
	((car.get("_cars") as Dictionary)["meteor"] as Button).pressed.emit()
	await _secs(1.2)
	ok("点「流星」召车：上车、面板收起", bool(v.get("driving")) and not bool(en.call("panel_open")) and pl.process_mode == Node.PROCESS_MODE_DISABLED)

	await _tap(KEY_F10)
	await _secs(0.8)
	ok("开着车也能打开面板", bool(en.call("panel_open")))
	var s: RefCounted = v.get("sim")
	_hold(KEY_W, true)
	await _secs(1.5)
	ok("面板开着照样能开（W 油门）", float(s.call("speed")) > 5.0, "%.1f 米/秒" % float(s.call("speed")))
	_hold(KEY_W, false)
	var wp0 := str(pl.get("weapon"))
	await _tap(KEY_TAB)
	await _tap(KEY_R)
	ok("车里 Tab / R 不换车不换兵器", str(v.get("car_id")) == "meteor" and str(pl.get("weapon")) == wp0)
	car = (panel.get("_gm") as Dictionary).get("载具")
	((car.get("_cars") as Dictionary)["wolf"] as Button).pressed.emit()
	await _secs(0.6)
	ok("开着车点「战狼」= 原地换车，面板还开着", str(v.get("car_id")) == "wolf" and bool(v.get("driving")) and bool(en.call("panel_open")))
	var sk := int(v.get("skin"))
	((car.get("_drive") as Array)[0] as Button).pressed.emit()
	ok("换涂装按钮", int(v.get("skin")) != sk)
	await snap("drive_panel")
	await _tap(KEY_F10)
	await _secs(0.4)
	ok("收起面板后还在车上、主角还停着", bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_DISABLED)
	await snap("drive")
	await _tap(KEY_F)
	await _secs(1.2)
	ok("F 下车", not bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_INHERIT)
	await _tap(KEY_F10)
	await _secs(0.5)
	await _tap(KEY_F10)
	await _secs(0.3)
	ok("开关一次面板后主角能动", pl.process_mode == Node.PROCESS_MODE_INHERIT)

	# 面板开着时被叫下车：关面板后主角不能卡住
	((car.get("_cars") as Dictionary)["cat"] as Button).pressed.emit()
	await _secs(1.0)
	await _tap(KEY_F10)
	await _secs(0.4)
	v.call("leave")
	await _secs(0.3)
	await _tap(KEY_F10)
	await _secs(0.3)
	ok("面板开着时下了车，关面板后主角能动", not bool(v.get("driving")) and pl.process_mode == Node.PROCESS_MODE_INHERIT, str(pl.process_mode))

	# 场景：传送
	await _tap(KEY_F10)
	await _secs(0.4)
	panel.call("show_page", "场景")
	await _secs(0.4)
	var lv: Node = m.get("level")
	var places: Array = lv.call("gm_places")
	var far: Array = places[places.size() - 1]
	var p0 := pl.global_position
	var place: Node = (panel.get("_gm") as Dictionary).get("场景")
	place.call("go", far[1] as Callable)
	await _secs(1.5)
	ok("传送到「%s」" % far[0], pl.global_position.distance_to(p0) > 30.0, "%.0f 米" % pl.global_position.distance_to(p0))
	await snap("place")

	# 角色
	panel.call("show_page", "角色")
	await _secs(0.4)
	var role: Node = (panel.get("_gm") as Dictionary).get("角色")
	var btns: Dictionary = role.get("_btns")
	if btns.has("evelyn"):
		(btns["evelyn"] as Button).pressed.emit()
		await _secs(0.6)
		ok("角色页换伊芙琳", str(pl.get("hero").call("skin_key")) == "evelyn")
		await snap("role")
		(btns[""] as Button).pressed.emit()
		await _secs(0.4)
	await _tap(KEY_F10)
	await _secs(0.3)
	ok("Esc / F10 收起后鼠标交还", not bool(en.call("panel_open")))
	print("[gm] 结论 ", "PASS" if _bad == 0 else "FAIL × %d" % _bad)
	get_tree().quit()
