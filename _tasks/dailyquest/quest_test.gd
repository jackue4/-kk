extends SceneTree
## QUEST-01 任务页自检 + 截图：内存里的假服务端，不连服、不写存档。
## 自检：godot --headless --path . -s res://_tasks/dailyquest/quest_test.gd -- --check
## 截图：python -I _tasks/trailer/run_hidden.py . _shots/dq --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/dailyquest/quest_test.gd -- --tag=pc
## 图：_shots/preview/dq_<tag>_*.jpg。最后一行 [dq] PASS / FAIL。

const Profile := preload("res://scripts/raid_profile.gd")
const D := preload("res://scripts/dailyquest/dq_data.gd")
const Txt := preload("res://scripts/dailyquest/dq_text.gd")
const Watch := preload("res://scripts/dailyquest/dq_watch.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Fake := preload("res://_tasks/season/fake_room.gd")
const DAY0 := Fake.DAY0


# 追踪条只问主场景这几样
class FakeMain:
	extends Node
	var level: Node

	func _level_bag_open() -> bool:
		return false


var _f := Fake.new()
var _t := _f.t
var _q := _f.quest
var _row := _f.row
var _tag := "pc"
var _check_only := false
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _need(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("[dq] FAIL ", what)


func _emit(kind: String, d: Dictionary) -> void:
	_f.emit(kind, d)


func _push() -> void:
	_f.quest = _q
	_f.push()


## 服务端按最后一个请求回执
func _answer(code := "OK", detail := {}) -> void:
	_f.quest = _q
	_f.answer(code, detail)


## 按页面自己走过的时间等。机器忙时一帧很长、页面只走一小步，按钟表等会点得太早
func _secs(t: float) -> void:
	for i in 3:
		await process_frame
	while t > 0.0:
		await process_frame
		t -= root.get_process_delta_time()


func _snap(nm: String, wait := 0.95) -> void:
	if _check_only:
		await _secs(0.05)
		return
	await _secs(wait)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/dq_%s_%s.jpg" % [_tag, nm], 0.9)


func _open(from_phone := false) -> CanvasLayer:
	var p: CanvasLayer = (load("res://scripts/dailyquest/dq_page.gd") as GDScript).new()
	p.set("from_phone", from_phone)
	root.add_child(p)
	return p


## 真的走一遍按下、松开
func _click(p: CanvasLayer, id: String) -> void:
	await _secs(0.4)
	for c: Control in [p.get("_head"), p.get("_foot")] + (p.get("_cells") as Array):
		for h: Array in c.get("hits"):
			if str(h[0]) != id:
				continue
			var o: Vector2 = c.position + ((p.get("_body") as Control).position if c.get_parent() == p.get("_body") else Vector2.ZERO)
			var at := (o + (h[1] as Rect2).get_center()) * float(p.get("_k"))
			for on: bool in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = on
				e.position = at
				p.call("_input", e)
			return
	_need(false, "页面上没有 " + id)


func _data_check() -> void:
	_need(D.read({}).is_empty() and D.read(null).is_empty() and D.read({"v": 1}).is_empty(), "空视图应当不认")
	for k: String in _q:
		var bad := _q.duplicate(true)
		bad.erase(k)
		_need(D.read(bad).is_empty(), "缺 %s 应当不认" % k)
	for t: Array in [["d", [1, 2]], ["ds", [0, 0, 0, 0, 3]], ["dq", [0, 0, 0, 0, 1]], ["sw", 2], ["pot", [-1, 0, 0]], ["pot", [24, 600]], ["picks", [1, 0]]]:
		var bad := _q.duplicate(true)
		bad[t[0]] = t[1]
		_need(D.read(bad).is_empty(), "坏的 %s 应当不认" % str(t[0]))
	# JSON 过来的全是小数，要能认
	var s := D.read(JSON.parse_string(JSON.stringify(_q)))
	_need(not s.is_empty() and s["day"] is int, "正常视图没认出来")
	_need(D.day_end(s) == (DAY0 + 1) * 86400000 - 14400000, "换日时刻不对")
	_need(D.week_end(s) == 20822 * 86400000 - 14400000, "换周时刻不对")      # 2027-01-04 星期一 04:00
	_need(D.dailies(s).size() == 5, "每日五条")
	# 每条任务都有名字。每周和本季的在 _tasks/season/season_test.gd
	for slot: Dictionary in D.Rules.RULES["DAILY_SLOTS"]:
		_need(Txt.SLOT.has(slot["slot"]), "位置没名字 " + str(slot["slot"]))
		for q: Dictionary in slot["pool"]:
			_need(Txt.NAME.has(q["id"]) and Txt.METRIC.has(q["goals"][0][0]), "没名字 " + str(q["id"]))
	_need(Watch.worth(0, 1, 3) and not Watch.worth(26, 40, 100) and Watch.worth(24, 25, 100), "追踪条报的时机不对")


func _track_check() -> void:
	# 局内那份只在同一轮、本人档没变过时用；换了轮次要退回本人档
	var live := _q.duplicate(true)
	live["d"] = [3, 1, 10, 0, 1]
	live["ds"] = [1, 1, 2, 0, 1]
	D.note_live(live)
	_need(int(D.state()["d"][0]) == 3, "局内进度没用上")
	_push()
	_need(int(D.state()["d"][0]) == 2, "本人档更新后还在用旧的局内进度")
	var m := FakeMain.new()
	m.level = Node.new()
	m.add_child(m.level)
	root.add_child(m)
	var w := Watch.new()
	w.main = m
	root.add_child(w)
	w.set_process(false)
	var sp := _f.season.duplicate(true)
	sp.merge({"wq": [3, 5, 0, 2, 4], "w": [[12], [2], [1, 0], [300], [0, 1]], "ws": [0, 1, 0, 0, 0]}, true)
	w.feed(Watch.entries(D.read(_q), S.read(sp)))
	_need((w.get("_show") as Dictionary).is_empty(), "第一份只记不报")
	var step := _q.duplicate(true)
	sp["w"] = [[12], [2], [1, 0], [380], [0, 1]]
	w.feed(Watch.entries(D.read(step), S.read(sp)))
	_need(str((w.get("_show") as Dictionary).get("at", "")) == "w3", "过了 75% 应当报每周那条")
	await _snap("track_step", 0.5)
	step["d"] = [3, 1, 10, 0, 1]
	step["ds"] = [1, 1, 2, 0, 1]
	w.feed(Watch.entries(D.read(step), S.read(sp)))
	_need(str((w.get("_show") as Dictionary).get("at", "")) == "d0", "做完的要插到前面报")
	await _snap("track_done", 0.7)
	w.queue_free()
	m.queue_free()


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		if a == "--check":
			_check_only = true
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("[dq] FAIL 超时")
		quit(2))
	# 用一张亮的底，看得出边缘和压暗
	var bg := ColorRect.new()
	bg.color = Color("7fa6c8")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_need(_f.bind(), "档案没进来")
	_data_check()
	await _track_check()
	_need(D.news(), "有能领的应当亮红点")
	var p := _open(true)
	_need(D.page_open, "开页标记没立起来")
	await _snap("open", 0.24)
	if not _check_only:
		await _secs(0.5)
	await _snap("day", 1.2)
	_need((p.call("ui_overlaps") as Array).is_empty(), "有压的：%s" % str(p.call("ui_overlaps")))
	# 顶上的胶囊去都市计划
	var went: Array[String] = []
	p.connect("switched", func(to: String) -> void: went.append(to))
	await _click(p, "season")
	_need(went == ["season"], "点都市计划没发信号")
	# 领一条：发出去的只有意图，回执到了才变
	var n := _t.sent.size()
	await _click(p, "d1")
	_need(_t.sent.size() == n + 1 and _t.sent[-1]["action"] == {"op": "claim", "at": "d1"}, "领取没发对：%s" % str(_t.sent.slice(n)))
	await _click(p, "all")
	_need(_t.sent.size() == n + 1, "上一笔没回来又发了一笔")
	_q["ds"] = [0, 2, 2, 0, 1]
	_row["diamonds"] = 2372
	_row["shards"] = 645
	_row["lingshi"] = 13740
	_answer("OK", {"op": "claim", "id": "d1", "gain": [12, 900, 5]})
	await _snap("claim_fly", 0.34)
	await _secs(1.4)
	_need(p.get("_bal") == [2372.0, 13740.0, 645.0], "余额没滚到新数：%s" % str(p.get("_bal")))
	# 换一条
	await _click(p, "swap:explore")
	_need(_t.sent[-1]["action"] == {"op": "swap", "slot": "explore"}, "换任务没发对")
	_q["dq"] = [1, 1, 1, 2, 0]
	_q["d"] = [0, 1, 10, 0, 1]
	_q["sw"] = 1
	_answer("OK", {"op": "swap", "id": "explore"})
	await _snap("swapped")
	# 被拒：要说原因，还能接着点
	await _click(p, "d4")
	_answer("RATE_LIMITED")
	await _snap("refused", 0.4)
	_need(str(p.get("_wait")) == "" and str(p.get("_msg")) == Txt.code("RATE_LIMITED"), "被拒以后没说原因或卡住了")
	# 全部领取
	await _click(p, "all")
	_q["ds"] = [0, 2, 2, 0, 2]
	_q["pot"] = [0, 0, 0]
	_row["diamonds"] = 2408
	_row["shards"] = 665
	_row["lingshi"] = 15240
	_answer("OK", {"op": "claim", "id": "all", "gain": [36, 1500, 20]})
	await _snap("claim_all", 0.9)
	var md: Node = p.get("_modal")
	_need(is_instance_valid(md), "全部领取没弹出来")
	if is_instance_valid(md):
		md.call("shut")
	await _secs(0.4)
	_need(int(D.claimable(D.state())) == 0, "领完了还说有能领的")
	# 首次三选一。都市计划给的几张自选券在那边挑
	await _click(p, "pick")
	md = p.get("_modal")
	_need(md.get("pick") == "first" and (md.get("ids") as Array).size() == 3, "首次应当三选一")
	md.set("sel", "baiyou_dunxing")
	await _snap("pick_first", 1.0)
	n = _t.sent.size()
	md.set("down", "go")
	for h: Array in md.get("hits"):
		if h[0] == "go":
			md.call("release", (h[1] as Rect2).get_center())
	if _check_only:
		md.emit_signal("chosen", "first", "baiyou_dunxing") if _t.sent.size() == n else null
	_need(_t.sent.size() == n + 1 and _t.sent[-1]["action"] == {"op": "choose", "pick": "first", "id": "baiyou_dunxing"}, "选传承没发对：%s" % str(_t.sent.slice(n)))
	_q["picks"] = [0, 1, 0, 0]
	_answer("OK", {"op": "choose", "id": "baiyou_dunxing"})
	await _snap("got_skill", 0.9)
	(p.get("_modal") as Node).call("shut")
	await _secs(0.4)
	_need(D.picks(D.state(), true) == 0 and D.picks(D.state()) == 1, "都市计划的券不该算在任务页上")
	# 跨过 04:00：向服务端要一次，不在本机清零
	_f.now = D.day_end(D.state()) + 1000
	_push()
	n = _t.sent.size()
	await _secs(0.6)
	_need(_t.sent.size() == n + 1 and _t.sent[-1]["op"] == "refresh", "跨日没去要新任务")
	# 服务端换了日但存档没动：版本号不变，界面也要换过来
	_q["day"] = DAY0 + 1
	_q["ds"] = [0, 0, 0, 0, 0]
	_q["d"] = [0, 0, 0, 0, 0]
	_f.rev -= 1
	_answer()
	_need(int(D.state()["day"]) == DAY0 + 1, "版本号没变时没换到新的一天")
	await _secs(0.4)
	_need(int((p.get("_s") as Dictionary)["day"]) == DAY0 + 1, "开着的页面没换到新的一天")
	# 领取的回执没等到准信：账号冻住，重取一次就恢复，不重发领取
	_q["ds"] = [1, 0, 0, 0, 0]
	_q["d"] = [3, 0, 0, 0, 0]
	_push()
	await _secs(0.4)
	await _click(p, "d0")
	_need(_t.sent[-1]["op"] == "quest", "领取没发出去")
	_answer("COMMIT_UNKNOWN")
	var act: RefCounted = Profile.remote_actions()
	_need(not act.is_ready() and str(p.get("_wait")) == "", "没准信时应当先冻住")
	act.retry_quest()
	_need(_t.sent[-1]["op"] == "refresh", "没有重取账号")
	_q["ds"] = [2, 0, 0, 0, 0]
	_answer()
	_need(act.is_ready() and int(D.state()["ds"][0]) == 2, "重取以后没恢复")
	n = _t.sent.size()
	act.retry_quest()
	_need(_t.sent.size() == n, "恢复以后不该再取")
	# 局内不能选传承，但能领
	_emit("baseline", {"recoveryId": 2, "scene": {"mapId": "shibuya"}})
	_need(not Profile.remote_actions().submit_quest({"op": "choose", "pick": "common", "id": "baiyou_dunxing"}), "局内不许选传承")
	p.call("shut")
	await _secs(0.5)
	_need(not is_instance_valid(p) and not D.page_open, "没收干净")
	Profile.unbind_remote()
	_need(not D.news() and D.state().is_empty(), "断开后还留着上一个号的任务")
	print("[dq] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)
