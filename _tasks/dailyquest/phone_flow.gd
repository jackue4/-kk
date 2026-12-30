extends "res://_tasks/dailyquest/quest_test.gd"
## QUEST-01 手机流程自检：真的手机总控（ph_ctl.gd）+ 假主场景 + 假服务端。Esc 开手机 → 点「任务」→ 任务页 → 返回手机 / Esc 收 / 断线收。
## godot --headless --path . -s res://_tasks/dailyquest/phone_flow.gd -- --check
## 截图同 quest_test.gd，--tag=flow，图在 _shots/preview/dq_<tag>_phone_*.jpg。

const Ctl := preload("res://scripts/phone/ph_ctl.gd")


# 手机总控从主场景读的那几样
class Room:
	extends Node
	var _debug_entry: Node = null
	var _dying := false
	var _mobile := false
	var _room_navigation := true
	var _server_room := true
	var _switching := false
	var _touch := false
	var _veh: Node = null
	var hub: Node = null
	var hud: Node = null
	var level: Node = null
	var level_ui: Node = null
	var net: Node = null
	var player: Node = null

	func _level_bag_open() -> bool:
		return D.page_open


class Leak:
	extends Node
	var down: Array = []
	var up: Array = []

	func _unhandled_input(e: InputEvent) -> void:
		if e is InputEventKey:
			(down if (e as InputEventKey).pressed else up).append((e as InputEventKey).physical_keycode)


class RaidView:
	extends Node
	var _dead := false


class Raid:
	extends Node
	var _raid_view := RaidView.new()

	func _init() -> void:
		add_child(_raid_view)


var _m: Room
var _c: Node


func _esc() -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.keycode = KEY_ESCAPE
		e.pressed = on
		Input.parse_input_event(e)
		await process_frame
	await process_frame


func _to_page() -> void:
	if _c.get("phone") == null:
		await _esc()
	_need(_c.get("phone") != null, "Esc 没开出手机")
	if _c.get("phone") == null:
		return
	await _secs(0.7)
	(_c.get("phone") as Node).call("tap", "app_quest")
	await _secs(0.9)
	_need(_c.get("quests") != null and D.page_open and _c.get("phone") == null, "点「任务」没换到任务页")


## 等公用转场走完
func _unveil() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000 and is_instance_valid(_c.get("_veil")):
		await process_frame
	await _secs(0.3)


## 顶替 hud：商店从入口那条路开，拿着旧页垫底，盖严了收走
class HallHud:
	extends Node
	var got := ""
	var under: Node

	func _page_host() -> Node:
		return self

	func _gate(to: String, u: Node = null) -> bool:
		got = to
		under = u
		return true


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		if a == "--check":
			_check_only = true
	create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("[dq] FAIL 超时")
		quit(2))
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-dq-flow-%d.json" % OS.get_process_id())
	var bg := ColorRect.new()
	bg.color = Color("7fa6c8")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_m = Room.new()
	root.add_child(_m)
	_c = Ctl.new()
	_c.set("main", _m)
	# 单机：图标在，点了只说原因
	_need(str(_c.call("quest_block")) != "", "单机不该能开任务")
	Profile.bind_remote(_t)
	_need(str(_c.call("quest_block")) != "", "档案没到不该能开")
	_emit("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	_row["lv"] = 6
	_push()
	_need(str(_c.call("quest_block")) != "", "六级不该能开")
	_row["lv"] = 26
	_push()
	_need(str(_c.call("quest_block")) == "", "该能开了：" + str(_c.call("quest_block")))
	_m.add_child(_c)
	await _secs(0.8)
	_need(bool(_c.get("_news")), "入口没亮红点")
	var windowed := DisplayServer.get_name() != "headless"
	if windowed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _esc()
	await _snap("phone_home", 1.0)
	await _to_page()
	await _snap("phone_page", 0.6)
	# 「返回」回到手机，再收手机，鼠标要还回去
	(_c.get("quests") as Node).call("tap", "back")
	await _secs(0.7)
	_need(_c.get("quests") == null and _c.get("phone") != null and not D.page_open, "返回没回到手机")
	await _esc()
	await _secs(0.6)
	_need(_c.get("phone") == null, "Esc 没收起手机")
	if windowed:
		_need(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "收完鼠标没还回去（%d）" % Input.mouse_mode)
	# 手机里点「计划」进都市计划，那边「去每日任务」换到任务页，再从顶上的胶囊换回来，最后退到手机
	await _esc()
	await _secs(0.7)
	(_c.get("phone") as Node).call("tap", "app_season")
	var tv := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tv < 1500 and not bool(_c.call("_veiling")):      # 图标先弹一下才开
		await process_frame
	_need(bool(_c.call("_veiling")) and _c.get("quests") == null and _c.get("phone") != null, "点「计划」没走公用转场，或者手机先没了")
	_c.call("open_season")
	await _esc()      # 盖上来的半路按 Esc 不认
	await _unveil()
	_need(_c.get("quests") != null and S.page_open and _c.get("phone") == null, "点「计划」没换到都市计划")
	await _snap("phone_season", 1.2)
	for to: String in ["quest", "season"]:
		var was: Node = _c.get("quests")
		was.emit_signal("switched", to)
		await process_frame
		_need(bool(_c.call("_veiling")) and is_instance_valid(was) and not was.is_processing(), "换到 %s：旧的那页没停着垫底" % to)
		await _unveil()
		_need(not is_instance_valid(was), "换到 %s：旧的那页没收走" % to)
		var on: Node = _c.get("quests")
		_need(on != null and D.page_open == (to == "quest") and S.page_open == (to == "season") and bool(on.get("from_phone")), "没换到 " + to)
		if windowed:
			_need(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "换页时鼠标没了")
	(_c.get("quests") as Node).call("tap", "back")
	await _secs(0.7)
	_need(_c.get("quests") == null and _c.get("phone") != null and not S.page_open, "都市计划返回没回到手机")
	await _esc()
	await _secs(0.6)
	if windowed:
		_need(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "换过页以后鼠标没还回去（%d）" % Input.mouse_mode)
	# 大厅按钮进：走公用转场；盖着的时候倒下了就不开，窗照样打开
	_c.call("open_season", "tasks")
	await _unveil()
	var pg: Node = _c.get("quests")
	_need(pg != null and S.page_open and not bool(pg.get("from_phone")), "大厅按钮没开出都市计划")
	await _snap("hall_season", 0.8)
	# 去商店：没有大厅就只说一句；有就交给入口，旧页留着垫底
	pg.emit_signal("switched", "shop")
	await process_frame
	_need(_c.get("quests") == pg and float(pg.get("_closing")) < 0.0, "去不了商店时把页关了")
	var hud := HallHud.new()
	_m.add_child(hud)
	_m.hud = hud
	pg.emit_signal("switched", "shop")
	await process_frame
	_need(hud.got == "shop" and hud.under == pg and is_instance_valid(pg) and _c.get("quests") == null and not S.page_open, "去商店没把旧页交出去")
	pg.free()
	_m.hud = null
	hud.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if windowed else Input.mouse_mode
	for k: String in ["open_quests", "open_season"]:
		_c.call(k)
		await process_frame
		_m._dying = true
		await _unveil()
		_need(_c.get("quests") == null and not D.page_open and not S.page_open, k + "：转场盖着时倒下了，页还是开了")
		if windowed:
			_need(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, k + "：没开成，鼠标没还回去")
		_m._dying = false
	_c.call("open_season")
	await _secs(0.5)
	if _c.get("quests") != null:
		(_c.get("quests") as Node).call("shut")      # 还盖着就按了 Esc
	await _unveil()
	_need(_c.get("quests") == null and not S.page_open, "盖着时收页没收干净")
	# 任务页上按 Esc 也收得掉，不会同时又冒出一台手机叠着
	await _to_page()
	await _esc()
	await _secs(0.8)
	_need(_c.get("quests") == null and not D.page_open, "任务页按 Esc 没收")
	if _c.get("phone") != null:
		await _esc()
		await _secs(0.6)
	# 切图、断线、倒下都马上收，鼠标状态还回去
	for k: String in ["_switching", "_room_navigation", "_dying"]:
		await _to_page()
		_m.set(k, k != "_room_navigation")
		await _secs(0.2)
		_need(_c.get("quests") == null and not D.page_open and _c.get("phone") == null, k + " 时任务页没收")
		if windowed:
			_need(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, k + " 收页后鼠标没还回去")
		_m.set(k, k == "_room_navigation")
		await _secs(0.3)
	# 地图键、背包键不往底下漏
	var leak := Leak.new()
	await _to_page()
	root.add_child(leak)
	for code: Key in [KEY_M, KEY_B, KEY_W]:
		for on: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = on
			Input.parse_input_event(e)
			await process_frame
	await process_frame
	_need(leak.down == [KEY_W] and leak.up == [KEY_M, KEY_B, KEY_W], "按键漏到底下了：%s %s" % [leak.down, leak.up])
	leak.queue_free()
	# 局内倒下或撤离：结算画面在底下，任务页要让开，也不许再开
	_m.level = Raid.new()
	_m.add_child(_m.level)
	await _secs(0.3)
	_need(_c.get("quests") != null, "人还在局里，页不该收")
	_m.level.get("_raid_view").set("_dead", true)
	await _secs(0.3)
	_need(_c.get("quests") == null and not D.page_open, "倒下后任务页没让开")
	_c.call("open_quests")
	_need(_c.get("quests") == null, "结算时不该能开任务页")
	_m.level.queue_free()
	_m.level = null
	await _secs(0.3)
	# 连点两下只开一页
	await _esc()
	await _secs(0.7)
	_c.call("open_quests")
	_c.call("open_quests")
	await _unveil()
	var n := 0
	for k: Node in _c.get_children():
		n += 1 if k.get_script() == load("res://scripts/dailyquest/dq_page.gd") else 0
	_need(n == 1, "连点开了 %d 页" % n)
	(_c.get("quests") as Node).call("shut", false, true)
	await _secs(0.3)
	Profile.unbind_remote()
	_m.queue_free()
	await _secs(0.2)
	print("[dq] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)
