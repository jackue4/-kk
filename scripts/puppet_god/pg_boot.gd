extends Node
## 「牵丝之神」原型的入口（不改 main.gd）：puppet_god_test.tscn = 主场景 + 这个节点，正常开机到主城后把人送上戏台（照 tokyo_tower/tt_boot._enter）。
## 命令行（写在 -- 后面）：
##   --pg=full        从登场一直打（默认就是这个，给人玩）
##   --pg=p2 / p3     跳过前面，直接从第二 / 第三幕开打（给人玩）
##   --pg=move:<招名> 一直放这一招（给人练 / 看）；招名见 DESIGN.md
##   --pg=ult / pull / finale   直接看大招 / 拽神 / 终结
##   --pgt=<…>        自检（_tasks/puppet_god/pg_selftest.gd），打印 [pgt] 后退出

var m: Node


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	m = get_parent()
	var scr: GDScript = load("res://scripts/puppet_god/pg_level.gd")
	if scr == null:
		push_error("[puppet_god] 关卡脚本载入失败")
		return
	var t := 0.0
	while t < 30.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	m.set("_switching", true)
	m.set("_level_id", "puppet_god")
	var ui: Node = m.get("level_ui")
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	await ui.call("fade", 1.0, 0.45)
	ui.call("set_loading", "天幕戏台 · 载入中")
	player.call("force_ground")
	var sw: Variant = m.get("swords")
	if sw != null:
		sw.call("dismiss_all")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	m.call("_set_hall_active", false)
	var hub: Variant = m.get("hub")
	if hub != null:
		hub.call("set_active", false)
		if hud != null:
			hud.set("lobby", false)
	m.call("_apply_combat_mode", "ex")
	var lv: Node = scr.new()
	lv.name = "PuppetGod"
	lv.set("debug_keys", true)
	lv.set("player", player)
	lv.set("cam", cam)
	lv.set("font", m.get("font"))
	lv.set("mobile", bool(m.get("_mobile")))
	lv.set("net", m.get("net"))
	lv.connect("exit_requested", Callable(m, "_return_to_hall"))
	m.set("level", lv)
	m.add_child(lv)
	var yaw := float(lv.call("spawn_yaw"))
	player.global_position = lv.call("spawn_point")
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.06, 9.0)
	await lv.call("prewarm")
	if hud != null:
		hud.call("set_compact", false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	ui.call("set_loading", "")
	var auto := false
	for a: String in OS.get_cmdline_user_args():
		auto = auto or a.begins_with("--pgt")
	if bool(cam.get("capture_mouse")) and not auto:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await ui.call("fade", 0.0, 0.5)
	m.set("_switching", false)
