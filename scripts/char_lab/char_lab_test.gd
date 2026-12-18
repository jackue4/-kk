extends Node
## GM 换角色自检：`-- --char-test`（试剑台）。换每个皮肤 / 改大小 / 对比 / F10 GM 面板「角色」页真按键 + 鼠标点按钮，最后核对都复原。
## m = main。图在 _shots/preview/gmchar_panel.jpg。故意不写 class_name。

var m: Node
var arg := ""
var player: Player
var lab: Node
var fails: Array = []


func check(ok: bool, what: String) -> void:
	print("[char] " + ("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails.append(what)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await wait(0.25)


func _run() -> void:
	player = m.get("player")
	lab = m.get_node("CharLab")
	m.get("cam").set("capture_mouse", false)
	await wait(1.5)
	await m.call("_goto_test_hall")
	await wait(1.2)
	var old_key: String = player.hero.skin_key()
	var old_leg: float = player.hero.leg_len
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "gmchar_0")
	for k: String in ["canghong", "evelyn", "moyan", "bage"]:
		lab.call("pick", k)
		await wait(0.6)
		if DisplayServer.get_name() != "headless":
			await m.call("_shot", "gmchar_" + k)
		check(player.hero.skin_key() == k, "换 " + k)
	player.set_weapon("sword", true, true)
	await wait(0.4)
	check(player.hero.skin_key() == "bage", "换兵器还是选的角色")
	player.set_weapon("fist", true, true)
	await wait(0.4)
	lab.call("set_scale_k", 0.8)
	var small: float = player.hero.leg_len
	lab.call("set_scale_k", 1.0)
	check(small < player.hero.leg_len * 0.85, "大小滑条生效（腿长 %.2f / %.2f）" % [small, player.hero.leg_len])
	lab.call("compare")
	await wait(0.3)
	check(player.hero.skin_key() == old_key and absf(player.hero.leg_len - old_leg) < 0.001, "对比：换回原来的")
	lab.call("compare")
	await wait(0.3)
	check(player.hero.skin_key() == "bage", "对比：再换成上次选的")
	lab.call("pick", "")
	await _key(KEY_F10)
	var entry: Node = m.get_node("GameDebugEntry")
	await wait(1.5)      # 第一次开面板要分帧读脚本
	check(bool(entry.call("panel_open")), "F10 打开 GM 面板")
	var panel: Node = entry.get("_panel")
	check(bool(panel.call("show_page", "角色")), "有「角色」页")
	await wait(0.3)
	var page: Node = (panel.get("_gm") as Dictionary).get("角色")
	check(page != null, "「角色」页搭出来了")
	var b: Button = (page.get("_btns") as Dictionary)["evelyn"]
	var at := b.get_screen_transform() * (b.size * 0.5)
	# 移入 / 按下 / 松开一口气发完：隐藏窗口会收到真鼠标的「离开窗口」，隔几帧再松开就不算点击了
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	Input.parse_input_event(mv)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	await wait(0.4)
	check(player.hero.skin_key() == "evelyn", "鼠标点面板按钮换角色")
	check(not player.air.busy(), "点面板没有顺带出招")
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "gmchar_panel")
	await _key(KEY_F10)
	check(not bool(entry.call("panel_open")), "F10 收起面板")
	lab.call("pick", "")
	await wait(0.2)
	check(player.hero.skin_key() == old_key, "换回原来的主角")
	await wait(0.5)
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "gmchar_9")
	print("[char] 结论 " + ("PASS" if fails.is_empty() else "FAIL %d：%s" % [fails.size(), ", ".join(fails)]))
	await wait(0.3)
	get_tree().quit()
