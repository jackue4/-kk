extends "res://_tasks/metro/ui_case.gd"
## 大厅和局内的真手指自检：摇杆、转镜头、每颗战斗键、切换盘、右上那排入口、手机、车库、世界地图、拾取卡、背包、断线层。
## 手指编号用苹果手机上见过的大正数和大负数。事件从 Input.parse_input_event 走完整条路（引擎照着补的假鼠标也在里面），不直接叫函数。
## 每样都数一数：点一下只许算一下，抬手以后什么都不许还按着。
## --part=hall 大厅（再细分 pads 摇杆和战斗键 / dock 右上入口 / phone 手机 / cards 开放卡 / draw 抽传承连点 / link 断线）
##   / raid 进涩谷 / up 单机局内升一级；不写就都走。要带窗口：无窗口时引擎不派界面的鼠标事件。
##   本机：python -I _tasks/metro/run.py _tasks/metro/hand_test.gd --secs 170 [--web --size 844x390] -- --touch --tag=pc --part=hall
##   连真服务端（正式房间那条路）：先起 net_local/raid/loot_server.mjs --port=P，再加 --xiuxian-desktop --server=http://127.0.0.1:P --debug-player=hand

const Items := preload("res://scripts/raid_items.gd")
const IDS: Array[int] = [1734526001, -1560441295]

var m: Node
var tc: CanvasLayer              # touch_controls.gd
var ear: Ear
var id := IDS[0]
var live := false                # 连着真服务端
var _side := ""


## 只听动作事件：一颗键按一下发了几次
class Ear:
	extends Node
	var got: Array[String] = []

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(e: InputEvent) -> void:
		var a := e as InputEventAction
		if a != null:
			got.append(("+" if a.pressed else "-") + str(a.action))

	func count(a: String) -> int:
		return got.count(a)


func cases() -> void:
	name_ = "hand"
	if check:
		need(false, "这一套要带窗口跑")
		return
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			live = true
			_side = "http://127.0.0.1:%d" % (int(a.get_slice(":", 2)) + 1)
	if not live:
		Profile.path_override = OS.get_temp_dir().path_join("xiuxian-hand-%d.json" % OS.get_process_id())
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	process_frame.connect(func() -> void:
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:      # 隐藏窗口抓鼠标会把真鼠标拽走
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	if not await until(func() -> bool: return _hall_up(), 80.0):
		need(false, "没进大厅")
		await snap("stuck", 0.0)
		return
	tc = m.get("touch")
	need(Input.emulate_mouse_from_touch, "引擎不再给手指补假鼠标了，大厅的按钮全靠它")
	ear = Ear.new()
	root.add_child(ear)
	if not live:
		f.rich()
		need(f.bind(), "假账号没绑上")
	await secs(2.0)
	for i in IDS:
		id = i
		if part in ["", "hall", "pads"]:
			await _pads("大厅")
		if part in ["", "hall", "dock"]:
			await _dock()
		if part in ["", "hall", "phone"]:
			await _phone()
		if part in ["", "hall", "cards"] and not live:
			await _cards()
		if part in ["", "hall", "draw"] and not live:
			await _draw_twice()
		if part in ["", "hall", "link"]:
			await _lost_link()
	if part in ["", "raid", "up"]:
		await _raid()
	if live:
		await ask("/stop")


## 问真服务端的旁听口子（loot_server.mjs）
func ask(path: String) -> Dictionary:
	var h := HTTPRequest.new()
	root.add_child(h)
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	h.timeout = 5.0
	h.request(_side + path)
	var r: Array = await h.request_completed
	h.queue_free()
	var got: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return got if got is Dictionary else {}


func _hall_up() -> bool:
	m = current_scene
	if m == null or m.get("hud") == null or m.get("touch") == null:
		return false
	(m.get("cam") as Node).set("capture_mouse", false)
	if live and not (Profile.is_remote() and Profile.remote_ready() and bool(m.get("_room_navigation"))):
		return false
	return (m.get("hud").get("_bag_btn") as Button).visible and not paused and not bool(m.get("_switching")) and bool(m.get("level_ui").call("is_clear"))


func until(ok: Callable, t: float) -> bool:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while not bool(ok.call()):
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


# ==================================================================== 发手指（画布坐标）
func touch(at: Vector2, on: bool, who := id) -> void:
	var e := InputEventScreenTouch.new()
	e.index = who
	e.pressed = on
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func slide(at: Vector2, who := id) -> void:
	var e := InputEventScreenDrag.new()
	e.index = who
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## 点一下：按住两帧再抬
func poke(at: Vector2, who := id) -> void:
	touch(at, true, who)
	await process_frame
	await process_frame
	touch(at, false, who)
	await process_frame


func drag(a: Vector2, b: Vector2, who := id, n := 8) -> void:
	touch(a, true, who)
	for i in n:
		await process_frame
		slide(a.lerp(b, float(i + 1) / float(n)), who)
	await process_frame
	touch(b, false, who)


## 左手推着摇杆，右手点一下 at。mid = 按下以后、松手以前要出的事
func walk_poke(at: Vector2, mid := Callable()) -> void:
	var s0 := root.get_visible_rect().size * Vector2(0.16, 0.72)
	touch(s0, true)
	slide(s0 + Vector2(0.0, -120.0))
	await secs(0.2)
	touch(at, true, id + 1)
	if mid.is_valid():
		mid.call()
	for i in 4:                                    # 左手接着推，右手有一点点抖
		await process_frame
		slide(s0 + Vector2(6.0 * float(i), -110.0))
		slide(at + Vector2(float(i % 2), 1.0), id + 1)
	touch(at, false, id + 1)
	await process_frame
	touch(s0, false)


## 这会儿屏幕归别的界面：按在「攻」上、在右边拖一下，底下的战斗和镜头都不许动。这一按是断掉的，界面也不算点
func sealed(what: String) -> void:
	var atk: Vector2 = tc.call("_btn_pos", (tc.get("BUTTONS") as Array)[0])
	var yaw := float(m.get("cam").get("yaw"))
	ear.got.clear()
	touch(atk, true, id + 7)
	slide(atk + Vector2(-80.0, 0.0), id + 7)
	var held: bool = not (tc.get("_held") as Dictionary).is_empty() or bool(tc.get("_look_on"))
	var e := InputEventScreenTouch.new()
	e.index = id + 7
	e.canceled = true
	e.position = root.get_final_transform() * (atk + Vector2(-80.0, 0.0))
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	need(not held and ear.got.is_empty() and is_equal_approx(yaw, float(m.get("cam").get("yaw"))), what + "：盖着的时候还能按到底下 %s" % str(ear.got))


func on_btn(b: Control) -> Vector2:
	return b.get_global_transform_with_canvas() * (b.size * Vector2(0.5, 0.45))


## 手抬完以后，触屏层、引擎和动作表里都不许留着按下的东西
func free_hands(what: String) -> void:
	await process_frame
	await process_frame
	var left := {}
	for k: String in ["_stick_on", "_look_on", "_pinch_on", "_held", "_down", "_acts", "_wh", "_wpn", "_ui_touch"]:
		var v: Variant = tc.get(k)
		if v is bool and v or v is Dictionary and not (v as Dictionary).is_empty():
			left[k] = v
	need(left.is_empty(), "%s：抬手以后触屏层还按着 %s" % [what, left])
	var still_on: Array = []
	for a: StringName in InputMap.get_actions():
		if Input.is_action_pressed(a):
			still_on.append(a)
	need(still_on.is_empty(), "%s：抬手以后动作还按着 %s" % [what, still_on])


# ==================================================================== 摇杆、镜头、战斗键
func _pads(where_: String) -> void:
	var what := "%s 编号 %d" % [where_, id]
	var vs := root.get_visible_rect().size
	var s0 := vs * Vector2(0.16, 0.72)
	var l0 := vs * Vector2(0.62, 0.45)
	var cam: Node = m.get("cam")
	var pl: Node3D = m.get("player")
	# 第一根推摇杆，人真的走；第二根转镜头，两根不串
	var p0 := pl.global_position
	touch(s0, true)
	slide(s0 + Vector2(0.0, -120.0))
	await secs(0.5)
	need(Input.get_action_strength("move_forward") > 0.9, what + "：摇杆推到顶，前进只有 %.2f" % Input.get_action_strength("move_forward"))
	var yaw := float(cam.get("yaw"))
	touch(l0, true, id + 1)
	for i in 6:
		slide(l0 + Vector2(20.0 * float(i + 1), 0.0), id + 1)
		await process_frame
	need(absf(angle_difference(yaw, float(cam.get("yaw")))) > 0.3 and Input.get_action_strength("move_forward") > 0.9, what + "：推着摇杆转镜头转了 %.2f" % angle_difference(yaw, float(cam.get("yaw"))))
	touch(l0, false, id + 1)
	if p0.distance_to(pl.global_position) < 0.5:
		slide(s0 + Vector2(0.0, 120.0))      # 前面顶着墙，往回走也算
		await secs(0.5)
	touch(s0, false)
	need(p0.distance_to(pl.global_position) > 0.5, what + "：推了半秒摇杆只走了 %.2f 米" % p0.distance_to(pl.global_position))
	await free_hands(what + " 摇杆")
	# 第一根也能单独转镜头；两根一起捏是缩放
	yaw = float(cam.get("yaw"))
	touch(l0, true)
	slide(l0 + Vector2(100.0, 0.0))
	need(absf(angle_difference(yaw, float(cam.get("yaw")))) > 0.3, what + "：第一根转镜头没反应")
	var zoom := float(cam.get("zoom"))
	cam.set("zoom", 8.0)
	touch(l0 + Vector2(200.0, 0.0), true, id + 1)
	slide(l0 + Vector2(240.0, 0.0), id + 1)
	need(absf(float(cam.get("zoom")) - 8.0) > 0.3, what + "：两根捏了没缩放")
	touch(l0, false)
	touch(l0, false, id + 1)
	cam.set("zoom", zoom)
	await free_hands(what + " 捏")
	# 每颗露着的键：按一下发一次，抬一下收一次
	for b: Dictionary in tc.get("BUTTONS"):
		var nm := str(b["id"])
		if not bool(tc.call("_btn_on", b)) or nm in ["rp", "rn", "car", "weapon"]:
			continue
		var at: Vector2 = tc.call("_btn_pos", b)
		ear.got.clear()
		touch(at, true)
		await process_frame
		need((tc.get("_held") as Dictionary).has(id), "%s：按「%s」没认" % [what, b["text"]])
		var fired: Array[String] = ear.got.filter(func(g: String) -> bool: return g.begins_with("+"))
		touch(at, false)
		await process_frame
		need(fired.size() == 1 and ear.count("-" + fired[0].substr(1)) == 1, "%s：按一下「%s」发了 %s" % [what, b["text"], ear.got])
		await secs(0.15)
	await free_hands(what + " 战斗键")


# ==================================================================== 右上那排、整屏页、手机、车库
func top() -> Node:
	var ph: Node = m.get_node("Phone")
	if ph.get("quests") != null:
		return ph.get("quests")
	var out: Node = null
	for c: Node in (m.get("level_ui") as Node).get_children():
		if c is Control and c.has_signal("closed") and c.has_method("close") and not c.is_queued_for_deletion():
			out = c
	return out


func _dock() -> void:
	var hud: Node = m.get("hud")
	for row: Array in [["_bag_btn", "lo_page.gd"], ["_shop_btn", "sh_page.gd"], ["_quest_btn", "dq_page.gd"], ["_season_btn", "sp_page.gd"], ["_draw_btn", "inherit_ui.gd"]]:
		var what := "编号 %d 点 %s" % [id, row[0]]
		var b: Button = hud.get(row[0])
		if not b.is_visible_in_tree():
			need(not live and row[0] in ["_quest_btn", "_season_btn"], what + "：没露出来")
			continue
		var n := [0]
		var count := func() -> void: n[0] += 1
		b.pressed.connect(count)
		await poke(on_btn(b))
		b.pressed.disconnect(count)
		need(n[0] == 1, what + "：按了 %d 下" % n[0])
		need(not Input.is_action_pressed("attack") and (tc.get("_held") as Dictionary).is_empty(), what + "：漏给了战斗键")
		if not await until(func() -> bool:
				var p := top()
				return p != null and (p.get_script() as Script).resource_path.ends_with(row[1]) and not _veiled(), 25.0):
			need(false, what + "：没开出来，现在是 %s" % top())
			continue
		await secs(1.4)
		if is_instance_valid(top().get("_modal")):      # 头一回进都市计划，先弹一张开张的卡：点「开搞！」收掉
			for h: Array in (top().get("_modal") as Node).get("_hits"):
				if str(h[0]) == "x":
					await poke((h[1] as Rect2).get_center() * float(top().get("_k")))
					break
			await secs(0.8)
			need(not is_instance_valid(top().get("_modal")), what + "：开张那张卡没收")
		sealed(what)
		var shut_at := _cross(top())
		need(shut_at != Vector2.INF, what + "：找不到叉")
		await poke(shut_at)
		need(await until(func() -> bool: return top() == null and not paused and not _veiled(), 8.0), what + "：点叉没关掉")
		if top() != null:
			await snap("stuck_" + row[0], 0.0)
		await secs(0.4)
		await free_hands(what)


## 抽传承：连点两下「抽 1 次」只许发一次。这一页吃的是引擎补的假鼠标，真手指也走一遍
func _draw_twice() -> void:
	var what := "编号 %d 抽传承" % id
	await poke(on_btn(m.get("hud").get("_draw_btn")))
	if not await until(func() -> bool: return top() != null and top().get("page") is Node and not _veiled(), 25.0):
		need(false, what + "：没开出来")
		return
	await secs(2.0)
	var pg: Node = top().get("page")
	var n := f.t.sent.size()
	var at := on_btn(pg.get("_btn1"))
	for i in 2:
		await poke(at)
		await secs(0.08 if id > 0 else 0.3)
	await secs(1.0)
	var got: Array = f.t.sent.slice(n).filter(func(q: Dictionary) -> bool: return q["op"] != "refresh").map(func(q: Dictionary) -> String: return str((q.get("action", {}) as Dictionary).get("op", q["op"])))
	need(got == ["draw"], what + "：连点两下发了 %s" % str(got))
	await secs(4.0)
	await snap("draw", 0.0)
	top().call("close")
	need(await until(func() -> bool: return top() == null and not paused and not _veiled(), 12.0), what + "：关不掉")


func _veiled() -> bool:
	return bool((load("res://scripts/entry_gate.gd") as GDScript).call("busy")) or bool(m.get_node("Phone").call("_veiling"))


## 这一页的叉在哪儿（画布坐标）
func _cross(p: Node) -> Vector2:
	var inner: Variant = p.get("page")      # 抽传承的壳子里面才是那一页
	if inner is Node and (inner as Node).get("_btn_close") is Control:
		return on_btn((inner as Node).get("_btn_close"))
	var head: Variant = p.get("_head")
	if head is Control:
		var k := float(p.get("_k"))
		for q: Control in (head as Control).get("cells") if (head as Control).get("cells") != null else [head]:
			for h: Array in q.get("hits"):
				if str(h[0]) == "close":
					return ((head as Control).position + (q.position if q != head else Vector2.ZERO) + (h[1] as Rect2).get_center()) * k
	return Vector2.INF


## 手机里某一块在哪儿
func _app(k: String) -> Vector2:
	var p: Control = m.get_node("Phone").get("phone")
	var r: Rect2 = (p.get("_hits") as Dictionary)[k]
	var box: Control = p.get("_dock") if k.begins_with("d_") else p.get("_scr")
	return (p.get("_phone") as Control).get_global_transform() * (box.position + r.get_center())


func _phone() -> void:
	var ph: Node = m.get_node("Phone")
	var what := "编号 %d 手机" % id
	var btn := on_btn(ph.get("_top").get_node("PhoneBtn"))
	await poke(btn)
	if not await until(func() -> bool: return ph.get("phone") != null, 3.0):
		need(false, what + "：点入口没开")
		return
	await secs(1.0)
	await snap("phone", 0.0)
	sealed(what)
	# 手机开着，底下的战斗键和摇杆都不许动
	var p: Control = ph.get("phone")
	var atk: Vector2 = tc.call("_btn_pos", (tc.get("BUTTONS") as Array)[0])
	ear.got.clear()
	var yaw := float(m.get("cam").get("yaw"))
	await poke(_app("d_gear"))
	need(int(p.get("_page_to")) == 1, what + "：点画质没翻过去")
	await secs(0.6)
	await drag(_app("q_back") + Vector2(0.0, 200.0), _app("q_back") + Vector2(120.0, 200.0))
	await poke(_app("q_back"))
	need(int(p.get("_page_to")) == 0, what + "：点返回没翻回来")
	need(is_equal_approx(yaw, float(m.get("cam").get("yaw"))) and ear.got.is_empty(), what + "：在手机上点，底下动了 %s 镜头 %.2f" % [ear.got, angle_difference(yaw, float(m.get("cam").get("yaw")))])
	await secs(0.6)
	# 车库：选一台、拖一下、返回
	if str(ph.call("garage_block")) == "":
		await poke(_app("widget"))
		if await until(func() -> bool: return ph.get("garage") != null and bool(ph.get("garage").get("_shown")) and not bool(ph.get("_busy")), 25.0):
			var g: Node = ph.get("garage")
			await secs(1.5)
			sealed(what + " 车库")
			var list: Rect2 = g.get("_hits")["list"]
			var was := int(g.get("sel"))
			var u := float(g.get("u"))
			await poke(list.position + Vector2(list.size.x * 0.4, (float(g.get("CARD_H")) * 1.5 + float(g.get("CARD_GAP"))) * u))
			await secs(0.3)
			need(int(g.get("sel")) != was, what + "：车库里点第二张卡没换")
			await poke((g.get("_hits")["x"] as Rect2).get_center())
			need(await until(func() -> bool: return ph.get("garage") == null and not bool(ph.get("_busy")), 10.0), what + "：车库的叉没关掉")
			await secs(0.6)
		else:
			need(false, what + "：车库没开出来")
	# 点手机外面收起来：正好落在「攻」上也只算这一样
	if ph.get("phone") == null:
		await poke(on_btn(ph.get("_top").get_node("PhoneBtn")))
		await secs(1.0)
	ear.got.clear()
	var out := atk if not (ph.get("phone").get("_phone") as Control).get_global_rect().has_point(atk) else root.get_visible_rect().size * Vector2(0.2, 0.72)
	await poke(out)
	need(await until(func() -> bool: return ph.get("phone") == null, 3.0), what + "：点外面没收起来")
	need(ear.got.is_empty(), what + "：点外面收手机，还发了 %s" % str(ear.got))
	await secs(0.5)
	await free_hands(what)
	# 走着的时候点入口：右手那一下也算；左手还没抬，手机里照样点得动
	await walk_poke(on_btn(ph.get("_top").get_node("PhoneBtn")))
	need(ph.get("phone") != null, what + "：推着摇杆点不开")
	await free_hands(what + " 走着开")
	await secs(0.6)
	if ph.get("phone") != null:
		ph.call("close_phone")
	await secs(0.5)


# ==================================================================== 开放卡、任务菜单
func _cards() -> void:
	var what := "编号 %d 开放卡" % id
	var hud: Node = m.get("hud")
	var ul: Node = _child(hud, "unlock_ui.gd")
	var U: GDScript = load("res://scripts/unlocks.gd")
	ul.call("show_items", U.call("between", 0, 9), 9)
	need(bool(ul.call("is_open")) and paused, what + "：没弹出来")
	await secs(1.4)
	sealed(what)
	var pages: Vector2i = ul.call("page_info")
	# 点卡片外面一页一页翻完；最后一下落在「攻」上，不许打出去
	var out: Vector2 = tc.call("_btn_pos", (tc.get("BUTTONS") as Array)[0])
	for i in pages.y:
		await secs(1.3)
		need(bool(ul.call("is_open")) and (ul.call("page_info") as Vector2i).x == mini(i + pages.x, pages.y), what + "：点了 %d 下，在第 %s 页" % [i, ul.call("page_info")])
		ear.got.clear()
		await poke(out)
	await secs(0.4)
	need(not bool(ul.call("is_open")) and not paused, what + "：翻完没收")
	need(ear.got.is_empty(), what + "：收的那一下漏出去 %s" % str(ear.got))
	await free_hands(what)


func _child(n: Node, file: String) -> Node:
	for c: Node in n.find_children("*", "", true, false):
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("/" + file):
			return c
	return null


# ==================================================================== 断线
func _lost_link() -> void:
	var what := "编号 %d 断线" % id
	var auth: CanvasLayer = m.get("_room_auth") if live else (load("res://scripts/net_v2/auth.gd") as GDScript).new()
	if not live:
		root.add_child(auth)
		auth.call("room_ready", true)
	# 推着摇杆、按着攻的时候断线，松手都传不到底下
	var s0 := root.get_visible_rect().size * Vector2(0.16, 0.72)
	touch(s0, true)
	slide(s0 + Vector2(0.0, -120.0))
	var ph := on_btn(m.get_node("Phone").get("_top").get_node("PhoneBtn"))
	touch(ph, true, id + 1)
	await secs(0.1)
	auth.call("connection_state", "reconnecting")
	await process_frame
	touch(s0, false)
	touch(ph, false, id + 1)
	await secs(0.3)
	# 重连失败：手指点得动那两颗
	auth.call("connection_state", "closed")
	var n := [0]
	var count := func() -> void: n[0] += 1
	auth.connect("retry_requested", count)
	await secs(0.2)
	if not live:      # 真的点重连会把真房间关了重开，那条路另测
		await poke(on_btn(auth.get("_rejoin")))
		need(n[0] == 1, what + "：点重新连接算了 %d 下" % n[0])
		# 左手拇指还搭在屏幕上，右手去点
		auth.call("connection_state", "closed")
		touch(s0, true)
		await secs(0.1)
		await poke(on_btn(auth.get("_rejoin")), id + 1)
		need(n[0] == 2, what + "：左手搭着屏幕，右手点重新连接一共算了 %d 下" % n[0])
		touch(s0, false)
	else:
		auth.set("_recovery", 1)
	auth.disconnect("retry_requested", count)
	auth.call("finish_recovery", true)
	await secs(0.4)
	await free_hands(what)
	need(m.get_node("Phone").get("phone") == null, what + "：断线那下松手把手机点开了")
	if not live:
		auth.queue_free()
	# 接上以后第一下就算数
	await _pads("接上以后")


# ==================================================================== 局内
func _raid() -> void:
	need(bool(m.call("enter_from_gate", "city")), "进不了涩谷")
	if not await until(func() -> bool:
			var lv: Variant = m.get("level")
			return is_instance_valid(lv) and not bool(m.get("_switching")) and m.get("_map_loading") == null and _bag_ui() != null and not paused, 100.0):
		need(false, "没进涩谷")
		await snap("stuck", 0.0)
		return
	await secs(3.0)
	await snap("raid", 0.0)
	for i: int in IDS if part != "up" else []:
		id = i
		await _pads("局内")
		await _wheel()
		await _map()
		await _bag()
		if live:
			await _loot_live()
		else:
			await _loot()
			await _result()
	if not live:
		_level_up()


## 单机：局内升一级，装备加的那份要跟着重算（按等级折的，不重算就一直用着低一级的数）
func _level_up() -> void:
	var rd: Node = m.get("level").get("raid")
	var lv := int(rd.get("lv"))
	(rd.get("gear") as Array).append(Items.Gear.make_identified(3, "badge", "assault", lv))
	rd.call("_recalc_fx")
	var was: Dictionary = (rd.get("fx") as Dictionary).duplicate(true)
	rd.set("lv", lv + 1)
	rd.call("_cult_changed", lv)
	var fx: Dictionary = Items.fx_total(rd.get("gear"), lv + 1)
	need(was != fx, "这件装备两级加的一样多，试不出来")
	need(rd.get("fx") == fx, "升级以后装备加成还是 %d 级的" % lv)


func _bag_ui() -> CanvasLayer:
	var lv: Node = m.get("level")
	if live:
		var v: Variant = lv.get("_raid_view")
		return v.get("_bag_ui") if is_instance_valid(v) else null
	var rd: Variant = lv.get("raid")
	return rd.get("hud") if is_instance_valid(rd) else null


func _wheel() -> void:
	var what := "编号 %d 切换盘" % id
	var b: Dictionary = tc.call("_wpn_btn")
	if not bool(tc.call("_btn_on", b)):
		need(false, what + "：切换键没露")
		return
	var at: Vector2 = tc.call("_btn_pos", b)
	var pl: Node = m.get("player")
	var was := str(pl.get("weapon"))
	ear.got.clear()
	await poke(at)
	await secs(1.2)
	var asked: int = ear.got.filter(func(g: String) -> bool: return g.begins_with("+room_weapon_")).size()
	need(str(pl.get("weapon")) != was and (not live or asked == 1), what + "：点一下，武器 %s → %s，报了 %d 次" % [was, pl.get("weapon"), asked])
	touch(at, true)
	await secs(0.5)
	need(bool(tc.call("_wheel_open")), what + "：按住没出盘")
	touch(at, false)
	await secs(0.3)
	need(bool(tc.call("_wheel_open")), what + "：没滑就松手，盘收了")
	var wh: Node2D = tc.get("wheel")
	var focus := str(wh.get("focus"))
	var to := ""
	for o: String in wh.call("usable"):
		if o != focus:
			to = o
	if to != "":      # 往反方向滑：把它滑到正中
		await drag(wh.position, wh.position - (wh.call("offset_of", to) as Vector2) / float(wh.get("GAIN")))
	await secs(0.5)
	need(bool(tc.call("_wheel_open")) and (to == "" or str(wh.get("focus")) != focus), what + "：盘上往 %s 滑，焦点还是 %s" % [to, focus])
	await poke(at)      # 再点一下切换键 = 收起
	await secs(0.3)
	need(not bool(tc.call("_wheel_open")), what + "：再点一下没收起")
	await free_hands(what)


func _map() -> void:
	var what := "编号 %d 地图" % id
	var mini: Control = _find("minimap.gd")
	if mini == null:
		need(false, what + "：没有小地图")
		return
	var w: Script = load("res://scripts/worldmap/world_map.gd")
	var n := int(mini.get("taps"))
	await poke(on_btn(mini))
	need(int(mini.get("taps")) == n + 1, what + "：点小地图算了 %d 下" % (int(mini.get("taps")) - n))
	if not await until(func() -> bool: return bool(w.get("showing")), 3.0):
		need(false, what + "：世界地图没开")
		return
	await secs(1.5)
	var pg: CanvasLayer = (mini.get("host") as Node).get("page")
	var vs := root.get_visible_rect().size
	var c := vs * 0.5
	var at: Vector2 = pg.get("_at")
	await drag(c, c + Vector2(-160.0, 60.0))
	need((pg.get("_at") as Vector2).distance_to(at) > 20.0, what + "：拖不动")
	# 两根手指捏开
	var z := float(pg.get("_zoom"))
	touch(c - Vector2(60.0, 0.0), true)
	touch(c + Vector2(60.0, 0.0), true, id + 1)
	for i in 6:
		await process_frame
		slide(c - Vector2(60.0 + 20.0 * float(i), 0.0))
		slide(c + Vector2(60.0 + 20.0 * float(i), 0.0), id + 1)
	touch(c, false)
	touch(c, false, id + 1)
	await process_frame
	need(float(pg.get("_zoom")) > z * 1.3, what + "：两根手指捏不开 %.2f → %.2f" % [z, float(pg.get("_zoom"))])
	need((pg.get("_pts") as Dictionary).is_empty(), what + "：抬手以后还留着 %s" % pg.get("_pts"))
	var zt := float(pg.get("_zoom_to"))
	await poke(_mark(pg, "out"))
	need(is_equal_approx(float(pg.get("_zoom_to")), maxf(zt / 1.6, float(pg.get("_zoom_min")))), what + "：点缩小 %.3f → %.3f" % [zt, float(pg.get("_zoom_to"))])
	await secs(0.5)
	# 手指按着时断线：接上以后第一下照样算
	touch(c, true)
	m.get_tree().call_group(&"drop_press", &"drop")
	id += 1
	at = pg.get("_at")
	await drag(c, c + Vector2(120.0, 0.0))
	need((pg.get("_at") as Vector2).distance_to(at) > 15.0 and is_equal_approx(float(pg.get("_zoom")), float(pg.get("_zoom_to"))), what + "：上一根的松开丢了，下一根被当成捏")
	touch(c, false, id - 1)
	id -= 1
	await poke(_mark(pg, "close"))
	need(await until(func() -> bool: return not bool(w.get("showing")), 2.0), what + "：叉没关掉")
	await secs(0.5)
	await free_hands(what)
	# 推着摇杆点小地图、按着小地图断线
	await walk_poke(on_btn(mini))
	need(await until(func() -> bool: return bool(w.get("showing")), 2.0), what + "：推着摇杆点不开")
	await secs(0.6)
	pg.call("shut")
	await secs(0.4)
	await free_hands(what + " 走着开")
	touch(on_btn(mini), true)
	await process_frame
	m.get_tree().call_group(&"drop_press", &"drop")
	need(int(mini.get("_down_src")) == 0 and not bool(w.get("showing")), what + "：断线时按着的小地图没放掉")
	touch(on_btn(mini), false)
	await secs(0.3)


## 拾取卡：同样的并成一张。站着点一下、走着点一下，都只捡一叠
func _loot() -> void:
	var what := "编号 %d 拾取" % id
	var ui := _bag_ui()
	var rd: Node = m.get("level").get("raid")
	var It: GDScript = load("res://scripts/raid_items.gd")
	var pl: Node3D = m.get("player")
	for k: Vector2 in [Vector2.ZERO, Vector2.ONE]:
		# 走着点的那回放在前面两米：机器慢的时候多走几步，也还在 3.6 米里
		var ahead := -root.get_camera_3d().global_basis.z * Vector3(1.0, 0.0, 1.0)
		var put := pl.global_position + ahead.normalized() * 2.0 * k.x
		var mine: Array = []      # 只数自己放的：别处打死的怪也会掉东西
		for it: Dictionary in [It.call("tool", (It.get_script_constant_map()["TOOLS"] as Dictionary).keys()[0]), It.call("mat", 1, 0), It.call("herb", 1, 0)]:
			rd.call("_drop_item", put, it, 100.0)
			mine.append((rd.get("_pickups") as Array).back())
			mine.back().set("grace", 0.0)
		if not await until(func() -> bool: return (ui.get("_loot_box") as Control).get_child_count() >= 3 and (ui.get("_loot_wrap") as Control).visible, 8.0):
			need(false, what + "：地上有东西，卡没出来")
			return
		await secs(0.8)
		var box: Control = ui.get("_loot_box")
		var left := func() -> int: return mine.filter(func(pk: Variant) -> bool: return is_instance_valid(pk) and pk in (rd.get("_pickups") as Array)).size()
		var n: int = left.call()
		var at := on_btn(box.get_child(1) as Control)
		if k == Vector2.ZERO:
			await poke(at)
		else:
			await walk_poke(at, func() -> void:      # 手指还按着，脚边又多一样：卡片重排不许把按着的那张换掉
				rd.call("_drop_item", put, It.call("mat", 2, 0), 100.0)
				mine.append((rd.get("_pickups") as Array).back())
				mine.back().set("grace", 0.0))
			n += 1
		await secs(0.4)
		var now: int = left.call()
		need(now == n - 1, what + "：%s点一下，放下的 %d 件剩 %d 件，人离它们 %.1f 米" % ["走着" if k != Vector2.ZERO else "站着", n, now, put.distance_to(pl.global_position)])
		await free_hands(what)
		await snap("loot%d" % IDS.find(id), 0.0)
		for pk: Node3D in (rd.get("_pickups") as Array).duplicate():
			rd.call("_remove_pickup", pk)
		await secs(0.4)


## 连着真服务端：点一张卡，服务端只收到这一叠的拾取，一件不多
func _loot_live() -> void:
	var what := "编号 %d 房间拾取" % id
	var ui := _bag_ui()
	var box: Control = ui.get("_loot_box")
	for walk: bool in [false, true]:
		var was: int = ((await ask("/stats"))["log"] as Array).size()
		await ask("/lay?set=a")
		if not await until(func() -> bool: return box.get_child_count() >= 2 and (ui.get("_loot_wrap") as Control).visible, 8.0):
			need(false, what + "：地上有东西，卡没出来")
			return
		await secs(1.0)
		var n := int(((ui.get("mgr").call("loot_stacks") as Array)[1] as Dictionary)["n"])      # 头一叠十件，捡了背包就满了
		var at := on_btn(box.get_child(1) as Control)
		if walk:
			await walk_poke(at)
		else:
			await poke(at)
		await secs(1.2)
		var rows: Array = ((await ask("/stats"))["log"] as Array).slice(was)
		need(rows.size() == n, what + "：%s点一叠 %d 件，服务端收到 %s" % ["走着" if walk else "站着", n, rows])
		await free_hands(what)
		await snap("room_loot%d" % IDS.find(id), 0.0)


## 撤离结算页：第一下直接放完，放完再一下才关；推着摇杆进来的也要放掉
func _result() -> void:
	var what := "编号 %d 结算" % id
	var ui := _bag_ui()
	var s0 := root.get_visible_rect().size * Vector2(0.16, 0.72)
	touch(s0, true)
	slide(s0 + Vector2(0.0, -120.0))
	ui.call("_show_result_fx", [], {"ins": 1200.0, "lv": 12, "xp": 300.0})
	var fx: CanvasLayer = ui.get("_rfx")
	touch(s0, false)
	await free_hands(what + " 推着摇杆进来")
	var n := [0]
	fx.connect("closed", func() -> void: n[0] += 1)
	if not await until(func() -> bool: return float(fx.get("t")) > 0.6, 5.0):
		need(false, what + "：没放起来")
		return
	sealed(what)
	need(await until(func() -> bool: return bool(fx.get("finished")), 1.0), what + "：点一下没直接放完")
	need(n[0] == 0 and not bool(fx.get("_closing")), what + "：点一下就关了")
	await secs(0.2)
	ear.got.clear()
	var atk: Vector2 = tc.call("_btn_pos", (tc.get("BUTTONS") as Array)[0])
	touch(atk, true)
	touch(atk, false)
	need(await until(func() -> bool: return n[0] > 0, 2.0), what + "：放完再点没关")
	need(ear.got.is_empty() and n[0] == 1, what + "：关的那一下漏出去 %s，关了 %d 次" % [ear.got, n[0]])
	await secs(0.6)
	if is_instance_valid(fx):
		fx.queue_free()
	await free_hands(what)


func _mark(pg: Node, k: String) -> Vector2:
	for h: Array in pg.get("_hits"):
		if str(h[0]) == k:
			return (h[1] as Rect2).get_center()
	need(false, "世界地图上没有 " + k)
	return Vector2.ZERO


func _find(file: String) -> Control:
	for c: Node in m.find_children("*", "Control", true, false):
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("/" + file) and (c as Control).is_visible_in_tree():
			return c
	return null


func _bag() -> void:
	var what := "编号 %d 背包" % id
	var ui := _bag_ui()
	var btn := on_btn(ui.get("_bag_btn"))
	await poke(btn)
	await secs(0.6)
	need(bool(ui.call("bag_open")), what + "：点一下没开（或者开了又关）")
	await snap("bag%d" % IDS.find(id), 0.0)
	await poke(root.get_visible_rect().size * Vector2(0.5, 0.985))
	await secs(0.4)
	if bool(ui.call("bag_open")):
		await poke(btn)
		await secs(0.4)
	need(not bool(ui.call("bag_open")), what + "：关不掉")
	await free_hands(what)
	await walk_poke(btn)
	await secs(0.4)
	need(bool(ui.call("bag_open")), what + "：推着摇杆时第二根手指点不开")
	if bool(ui.call("bag_open")):
		ui.call("toggle_bag")
	await secs(0.4)
	await free_hands(what)
