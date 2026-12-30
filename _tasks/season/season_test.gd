extends SceneTree
## SEASON-01 都市计划自检 + 截图：假服务端在 fake_room.gd，不连服、不写存档。
## 自检：godot --headless --path . -s res://_tasks/season/season_test.gd -- --check
## 截图：python -I _tasks/trailer/run_hidden.py . _shots/sp --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/season/season_test.gd -- --tag=pc
## 只拍几张：--only=shop,gifts。拆成两半并着跑：--part=screens / --part=flow。图：_shots/preview/sp_<tag>_*.jpg。最后一行 [sp] PASS / FAIL。

const Fake := preload("res://_tasks/season/fake_room.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Track := preload("res://scripts/season/sp_track.gd")
const D := S.D
const GAIN0 := {"d": 0, "c": 0, "shard": 0, "reveal": 0, "rune": 0, "gear": [], "skills": [], "picks": [0, 0, 0]}

var _f := Fake.new()
var _tag := "pc"
var _only: PackedStringArray = []
var _check_only := false
var _part := ""                   # screens / flow，拆开能并着跑
var _bad := 0
var _ends := 0
var _p: CanvasLayer


## 还在下载的内容包：ensure 当场就算借了一份
class SlowContent:
	extends Node
	signal go
	var refs := 0

	func ensure(_pack: String) -> bool:
		refs += 1
		return false

	func wait_ready(_pack: String) -> bool:
		await go
		return true

	func release(_pack: String) -> void:
		refs -= 1


func _initialize() -> void:
	_run.call_deferred()


func _need(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("[sp] FAIL ", what)


func _secs(t: float) -> void:
	for i in 3:
		await process_frame
	while t > 0.0:
		await process_frame
		t -= root.get_process_delta_time()


func _snap(nm: String, wait := 0.8) -> void:
	if _check_only or (not _only.is_empty() and not _has(nm)):
		await _secs(0.04)
		return
	await _secs(wait)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/sp_%s_%s.jpg" % [_tag, nm], 0.9)


func _has(nm: String) -> bool:
	for o: String in _only:
		if nm.begins_with(o):
			return true
	return false


func _open(setup := {}) -> void:
	_p = (load("res://scripts/season/sp_page.gd") as GDScript).new()
	for k: String in setup:
		_p.set(k, setup[k])
	root.add_child(_p)


func _close() -> void:
	_p.call("shut", false, true)
	await _secs(0.05)


## 等弹窗出来再关
func _shut() -> void:
	for i in 180:
		var md: Variant = _p.get("_modal")
		if is_instance_valid(md) and float((md as Node).get("_out")) < 0.0:
			(md as Node).call("shut")
			return
		await process_frame
	_need(false, "该有弹窗的地方没弹")


func _mouse(at: Vector2, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	e.position = at * float(_p.get("_k"))
	_p.call("_input", e)


## 真的走一遍按下、松开。先等进场的动画停；收银台刚出来那 0.6 秒按了不算
func _click(id: String) -> void:
	await _secs(0.7 if id == "pay" else 0.5)
	var md: Variant = _p.get("_modal")
	if is_instance_valid(md) and float((md as Node).get("_out")) < 0.0:
		for h: Array in (md as Node).get("_hits") if (md as Node).get("_hits") != null else (md as Node).get("hits"):
			if str(h[0]) == id:
				for on: bool in [true, false]:
					_mouse((h[1] as Rect2).get_center(), on)
				return
		_need(false, "弹窗里没有 " + id)
		return
	var top: Array = [_p.get("_shop")] if is_instance_valid(_p.get("_shop")) else [_p.get("_head"), _p.get("_foot"), _p.get("_left"), _p.get("_sec")]
	for c: Control in top:
		for q: Control in (c.get("cells") if c.get("cells") != null else [c]):
			if not q.visible:
				continue
			for h: Array in q.get("hits"):
				if str(h[0]) != id:
					continue
				var o: Vector2 = (_p.get("_sec_at") as Rect2).position if c == _p.get("_sec") else c.position
				if q != c:
					o += q.position + ((q.get_parent() as Control).position if q.get_parent() != c else Vector2.ZERO)
				for on: bool in [true, false]:
					_mouse(o + (h[1] as Rect2).get_center(), on)
				return
	_need(false, "页面上没有 " + id)


func _last() -> Dictionary:
	return _f.t.sent[-1]["action"] if _f.t.sent[-1].has("action") else {}


func _data_check() -> void:
	var v := _f.season
	_need(S.read({}).is_empty() and S.read(null).is_empty(), "空视图应当不认")
	for k: String in v:
		var bad := v.duplicate(true)
		bad.erase(k)
		_need(S.read(bad).is_empty() or k in ["gift"], "缺 %s 应当不认" % k)
	for t: Array in [["f", "012"], ["f", "3".repeat(60)], ["lv", 61], ["tier", 3], ["ch", 0], ["ch", 5], ["t", [1]], ["ts", [3, 0, 0, 0]], ["wq", [9, 0, 0, 0, 0]], ["w", [[0]]], ["wk", 10001], ["xp", -1], ["old", 1]]:
		var bad := v.duplicate(true)
		bad[t[0]] = t[1]
		_need(S.read(bad).is_empty(), "坏的 %s 应当不认" % str(t[0]))
	var s := S.read(JSON.parse_string(JSON.stringify(v)))
	_need(not s.is_empty() and s["lv"] is int, "JSON 来的全是小数，要能认")
	if s.is_empty():
		return
	_need(S.start_week() == Fake.WEEK0, "第一周的周序号不对：%d" % S.start_week())
	_need(S.season_end(s) == ((Fake.WEEK0 + 5) * 7 - 3) * 86400000 - 14400000, "换季时刻不对")
	# 两档的抽取次数：普通 10 次，两档合计 20 次，每 100 星钻一次
	var a := S.total(s, false, 0, 60)
	var b := S.total(s, true, 0, 60)
	_need(int(a["d"]) == 1000 and int(b["d"]) == 1000, "星钻不是十抽加十抽：%d %d" % [a["d"], b["d"]])
	var xp := 0
	for lv in S.LEVELS:
		xp += S.level_xp(lv)
	_need(xp == 31000, "六十级合计不对 %d" % xp)
	# 每一条任务、每一季的字和图都在
	var ids := {}
	for list: Array in [S.Rules.RULES["DAILY"], D.Rules.RULES["WEEKLY"]]:
		for slot: Dictionary in list:
			for q: Dictionary in slot["pool"]:
				ids[q["id"]] = q["goals"]
	for id: String in ids:
		_need(Txt.Q.NAME.has(id), "没名字 " + id)
		for g: Array in ids[id]:
			_need(Txt.Q.METRIC.has(g[0]), "没说明 " + str(g[0]))
	# 和独立的每日任务不许撞目标：今日、本周、本季都算
	var own := {}
	for slot: Dictionary in D.Rules.RULES["DAILY_SLOTS"]:
		for q: Dictionary in slot["pool"]:
			own[q["goals"][0][0]] = true
	for ev: Dictionary in D.Rules.RULES["EVENTS"]:
		ids[ev["id"]] = ev["goals"]
	for id: String in ids:
		for g: Array in ids[id]:
			_need(not own.has(g[0]), "和每日任务重了 %s %s" % [id, g[0]])
			_need(Txt.Q.METRIC.has(g[0]), "没说明 " + str(g[0]))
	# 说明里写死的门槛要和表里一样
	var run: Dictionary = D.Rules.RULES["RUN"]
	for e: Array in [["run_plain", ["plain"]], ["run_pick", ["mixSite", "haul"]], ["run_scout", ["mixSite", "scout"]], ["run_rush", ["rush", "mixSite", "mixKill"]],
			["run_hunt", ["hunt"]], ["run_peace", ["peaceSite", "peaceKill"]], ["run_ace", ["aceSite", "aceKill"]], ["run_storm", ["storm"]],
			["run_elite", ["elite"]], ["run_morph", ["morph"]], ["run_zoo", ["zoo"]], ["run_haul", ["haul"]]]:
		for k: String in e[1]:
			_need(str(Txt.Q.METRIC[e[0]][0]).contains(" %d " % int(run[k])), "%s 的说明和表里的 %s = %d 对不上" % [e[0], k, int(run[k])])
	for th: Dictionary in S.Rules.RULES["THEMES"]:
		_need((Txt.theme(th["id"])["chapters"] as Array).size() == 4, "剧情不齐 " + str(th["id"]))
		_need((th["gifts"] as Array).size() == 6, "赠礼不是六样")
		for g: Array in th["gifts"]:
			_need(Txt.GIFT_LINE.has(g[0]) and Inh.has(g[0]) and Inh.released_ids(Inh.tier_of(g[0])).has(g[0]), "赠礼没开放或没说明 " + str(g[0]))
		for id: String in th["skills"]:
			_need(Inh.has(id) and Inh.tier_of(id) <= 1, "等级奖励里的传承不对 " + id)


## 局内跨天、跨季：任务用局内那份，等级这些还是本人档的，要知道去刷新
func _live_check() -> void:
	var was := _f.now
	var day := int(_f.season["day"])
	_f.now += D.DAY_MS
	_f.push()
	var live := {}
	for k in S.LIVE:
		live[k] = _f.season[k]
	live["day"] = day + 1
	live["t"] = [1, 0, 0, 0]
	S.note_live(live)
	var s := S.state()
	_need(s["t"] == [1, 0, 0, 0] and int(s["lv"]) == 23, "局内那份任务没并进来")
	_need(S.stale(s), "局内跨了天，没认出本人档旧了")
	live["week"] = Fake.WEEK0 + 5
	S.note_live(live)
	s = S.state()
	_need(int(s["week"]) == int(_f.season["week"]) and S.stale(s), "跨了季还把新一季的任务并进旧档")
	_f.now = was
	_f.push()
	_need(not S.stale(S.state()), "刷新以后还当是旧的")


## 一季走到一半：第三周，23 级，领到 20 级
func _mid() -> void:
	_f.season = Fake.blank()
	_f.set_day(14)
	_f.level(23, 20)
	_f.season.merge({"xp": 210, "wk": 6400, "ch": 3, "tq": [0, 1, 1, 0], "t": [1, 41, 0, 0], "ts": [2, 0, 0, 0], "wq": [3, 5, 0, 0, 4], "w": [[12], [2], [1, 0], [1], [0, 1]],
			"ws": [0, 1, 0, 0, 0], "e": [3, 2, 200, 3, 30, 17, 2, 6, 3, 5, 0, 0], "es": [2, 2, 2, 2, 1, 0, 0, 0, 0, 0, 0, 0]}, true)
	_f.quest["picks"] = [0, 1, 0, 0]


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		elif a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
		elif a.begins_with("--part="):
			_part = a.get_slice("=", 1)
		elif a == "--check":
			_check_only = true
	create_timer(170.0, true, false, true).timeout.connect(func() -> void:
		print("[sp] FAIL 超时")
		quit(2))
	var bg := ColorRect.new()
	bg.color = Color("7fa6c8")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_data_check()
	_mid()
	_need(_f.bind(), "档案没进来")
	_need(not S.state().is_empty() and S.news(), "都市计划没进来或没亮红点")
	_live_check()
	# 走到头才算数：半路报错的话，后面的检查等于没跑
	_ends = 0
	if _part != "flow":
		await _screens()
	if _part != "screens":
		await _flow()
	_need(_ends == (2 if _part == "" else 1), "半路断了，后面的没跑")
	Profile.unbind_remote()
	_need(not S.news() and S.state().is_empty(), "断开后还留着上一个号的计划")
	print("[sp] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)


## 动完以后什么都该摆正：没有歪着、偏着、缩着的格子，没有忘了收的色片
func _still(what: String) -> void:
	var port := _p.get("_port") as Control
	for q: Node in _p.find_children("*", "Control", true, false):
		if q.is_queued_for_deletion():
			continue
		if q.has_method("pose"):
			var turn := float(q.get("turn"))
			var zoom: Vector2 = q.get("zoom")
			# 「大奖」那颗本来就斜着，选中的赠礼卡和它的框本来就大一圈
			if (q.get("slip") as Vector2).length() > 0.6 or (absf(turn) > 0.004 and not is_equal_approx(turn, -0.1)) or (zoom.distance_to(Vector2.ONE) > 0.01 and not zoom.is_equal_approx(Vector2(1.04, 1.04))):
				_need(false, "%s 有一格没摆正 %s %s %.3f %s" % [what, (q as Control).position, q.get("slip"), turn, zoom])
			elif bool(q.get("held")):
				_need(false, "%s 有一格没画" % what)
		elif q is ColorRect and port.is_ancestor_of(q) and (q as ColorRect).color == Color.WHITE and q != (_p.get("_sec") as Node).get("_bed"):
			_need(false, "%s 有一片色片没收" % what)
	_need(port.position.x == 0.0 and absf(port.size.x - (_p.get("_v") as Vector2).x) < 0.5 and absf(port.size.y - (_p.get("_band") as Rect2).size.y) < 0.5, "%s 没露全 %s %s" % [what, port.position, port.size])
	_need(not is_instance_valid(_p.get("_old")), "%s 旧的那栏没收" % what)


func _fits(what: String) -> void:
	await _secs(0.9)
	_still(what)
	var o: Array = _p.call("ui_overlaps")
	_need(o.is_empty(), "%s 有压的：%s" % [what, str(o)])


func _screens() -> void:
	_open({"from_phone": true})
	_need(S.page_open, "开页标记没立起来")
	await _snap("open", 0.24)
	await _snap("track", 1.6)
	await _fits("等级回馈")
	var sec: Node = _p.get("_sec")
	sec.call("scroll_to", 60)
	await _snap("track_end", 1.1)
	_p.call("tap", "tab1")
	(_p.get("_sec") as Node).call("tap", "sub0", Vector2.ZERO)
	await _snap("task_day", 0.8)
	await _fits("都市任务")
	(_p.get("_sec") as Node).call("tap", "sub1", Vector2.ZERO)
	await _snap("task_week", 0.8)
	(_p.get("_sec") as Node).call("tap", "sub2", Vector2.ZERO)
	await _snap("task_season", 0.8)
	await _secs(0.6)
	_still("本季")
	# 手快的人：三栏来回乱点，最后停在赠礼
	for i: int in [0, 2, 1, 0, 1, 2, 0, 2]:
		_p.call("tap", "tab%d" % i)
		await _secs(0.05)
	await _snap("gifts", 1.3)
	await _fits("都市赠礼")
	_p.call("tap", "shop")
	await _snap("shop", 1.0)
	_p.call("tap", "loot:plus")
	await _snap("shop_list", 1.6)
	await _shut()
	await _secs(0.25)
	_p.call("tap", "shop_x")
	_p.call("tap", "tab0")
	_p.call("tap", "rules")
	await _snap("rules")
	await _shut()
	await _secs(0.25)
	_p.call("tap", "d:p30:0")
	await _snap("item")
	# 没解锁的那一格：说明上直接有去买的按钮
	await _click("shop")
	await _secs(0.4)
	_need(is_instance_valid(_p.get("_shop")), "没解锁的奖励点不出购买页")
	# 叉连点两下：只关购买页，不许点穿到后面的叉把整页也关了
	var sc: Array = (_p.get("_shop") as Node).get("cells")
	var xb := sc.back() as Control
	for k in 2:
		_mouse(xb.position + xb.size * 0.5, true)
		_mouse(xb.position + xb.size * 0.5, false)
		await _secs(0.06)
	_need(not is_instance_valid(_p.get("_shop")) and float(_p.get("_closing")) < 0.0, "购买页的叉点两下，把整页关了")
	await _secs(0.35)
	# 停在本季第二章时改窗口大小：还在那一段、那一章
	_p.call("tap", "tab1")
	await _secs(0.8)
	(_p.get("_sec") as Node).call("tap", "sub2", Vector2.ZERO)
	(_p.get("_sec") as Node).call("tap", "ch1", Vector2.ZERO)
	await _secs(0.1)
	_p.call("_layout")
	await _secs(0.1)
	_need(int((_p.get("_sec") as Node).get("_sub")) == 2 and int((_p.get("_sec") as Node).get("_ch")) == 1, "改窗口大小跳到别的任务段去了")
	_still("改完窗口大小")
	# 票还在往下落的时候改窗口大小，票不许停在半路
	_p.call("tap", "tab2")
	await _secs(0.5)
	_p.call("tap", "tab0")
	await _secs(0.1)
	_p.call("_layout")
	await _secs(0.8)
	_still("落票时改窗口大小")
	_p.call("tap", "lv")
	await _snap("levels")
	await _shut()
	await _secs(0.25)
	await _close()
	# 已经解锁、满级、有上季没领的
	_f.season["tier"] = 1
	_f.level(60, 52, 50)
	_f.season.merge({"box": 3, "boxc": 1800, "xp": 420, "wk": 10000, "bank": 1300, "intro": 0, "last": [0, 41, 1, 70],
			"left": {"d": 100, "c": 2400, "reveal": 1, "rune": 0, "gear": ["q3"], "skills": [["zhuying_feixing", 2]], "picks": [0, 0, 0]}}, true)
	_f.push()
	_open()
	await _secs(0.7)
	await _snap("intro", 0.9)
	if is_instance_valid(_p.get("_modal")):
		await _shut()
	await _secs(0.7)
	_need(_last() == {"op": "seen"}, "看过介绍没报")
	_f.season["intro"] = 1
	_f.answer("OK", {"op": "seen"}, "season")
	await _snap("full", 0.6)
	_p.call("tap", "tab2")
	await _snap("gifts_open", 1.4)
	# 假档案 26 级，天阶要 31 级：选之前和确认时都要说
	await _click("card0")
	await _snap("gift_lock", 0.9)
	await _click("take")
	await _snap("gift_lock_ask", 0.8)
	await _shut()
	await _secs(0.3)
	_p.call("tap", "shop")
	await _snap("shop_up", 0.9)
	await _close()
	_ends += 1


func _flow() -> void:
	_mid()
	_f.push()
	# 美术包还在下就关了页：借的那份要还，图也要放手
	var real := root.get_node_or_null("Content")
	if real != null:
		real.name = "ContentReal"
	var slow := SlowContent.new()
	slow.name = "Content"
	root.add_child(slow)
	_open()
	await _secs(0.2)
	_need(slow.refs == 1 and not bool(_p.call("pack_ready")), "没去借美术包")
	await _close()
	_need(slow.refs == 0, "关页时还欠着美术包 %d" % slow.refs)
	_need(not Track.Art.has("icons"), "关页后图还攥着")
	slow.free()
	if real != null:
		real.name = "Content"
	# 停在任务那栏打开，没去过等级那栏就买了：过去领奖时两只鸽子都得在
	(load("res://scripts/season/sp_page.gd") as GDScript).set("last_tab", 1)
	_open()
	await _secs(0.3)
	_need(int(_p.get("_tab")) == 1 and not Track.Art.has("pigeon_a"), "没停在任务那栏")
	# 刚开页就弹：底纹那张也要补上
	_p.call("_pop").call("show_unlock", _p.get("_s"), 1, 23, 23)
	await _secs(0.6)
	_need(not bool(_p.call("pack_ready")) or _p.call("tone") != null, "刚开页就弹的弹窗没有底纹")
	await _click("claim")
	await _secs(0.9)
	var bird: Array = (_p.get("_sec") as Node).get("_bird") if int(_p.get("_tab")) == 0 else []
	_need(bird.size() == 2 and bird[0].texture != null and bird[1].texture != null, "等级那栏少了一只鸽子")
	await _close()
	# 开页头几帧就改窗口大小
	(load("res://scripts/season/sp_page.gd") as GDScript).set("last_tab", 0)
	_open()
	await process_frame
	await process_frame
	_p.call("_layout")
	await _secs(1.0)
	_still("刚开页就改窗口大小")
	await _close()
	_open()
	await _secs(0.6)
	_p.call("tap", "tab0")
	# 领一格：只发意图，回执到了才变
	var n := _f.t.sent.size()
	await _click("f21")
	_need(_f.t.sent.size() == n + 1 and _last() == {"op": "claim", "at": "f21"}, "领取没发对：%s" % str(_f.t.sent.slice(n)))
	await _click("all")
	_need(_f.t.sent.size() == n + 1, "上一笔没回来又发了一笔")
	_f.level(23, 21)
	_f.row["lingshi"] = 14640
	_f.answer("OK", {"op": "claim", "at": "f21", "gain": GAIN0.merged({"c": 1800}, true)}, "season")
	await _snap("fly", 0.3)
	await _secs(1.3)
	_need(_p.get("_bal") == [2360.0, 14640.0, 640.0], "余额没滚到新数：%s" % str(_p.get("_bal")))
	# 被拒要说原因，还能接着点
	await _click("all")
	_need(_last() == {"op": "claim", "at": "all"}, "全部领取没发对")
	_f.answer("STASH_FULL")
	await _snap("refused", 0.3)
	_need(str(_p.get("_wait")) == "" and str(_p.get("_msg")) == Txt.code("STASH_FULL"), "被拒以后没说原因或卡住了")
	# 只到手信用点、但有装备塞不下：也要弹出来说
	await _click("all")
	_f.answer("OK", {"op": "claim", "at": "all", "full": 1, "gain": GAIN0.merged({"c": 900}, true)}, "season")
	await _snap("half_full", 1.2)
	await _secs(0.4)      # 领到的闪光先亮一下，弹窗晚 0.22 秒
	_need(is_instance_valid(_p.get("_modal")) and int(_p.get("_modal").get("_full")) == 1, "仓库满了没说")
	await _shut()
	await _secs(0.4)
	# 没连上的时候按下单：发不出去，弹窗要马上放开
	_p.call("tap", "lv")
	await _secs(0.4)
	_f.t.ready = false
	n = _f.t.sent.size()
	await _click("order")
	_need(_f.t.sent.size() == n and not bool(_p.get("_modal").get("wait")) and str(_p.get("_msg")) != "", "没发出去的下单把弹窗锁死了")
	_f.t.ready = true
	await _shut()
	await _secs(0.4)
	# 做完的任务换经验，升两级
	_p.call("tap", "tab1")
	await _click("all")
	_need(_last() == {"op": "task", "at": "all"}, "任务领取没发对")
	_f.level(25, 21)
	_f.season.merge({"xp": 10, "wk": 7600, "ws": [0, 2, 0, 0, 0], "es": [2, 2, 2, 2, 2, 0, 0, 0, 0, 0, 0, 0]}, true)
	_f.answer("OK", {"op": "task", "at": "all", "xp": 1200, "bank": 0, "lv": [23, 25]}, "season")
	await _snap("task_fly", 0.35)
	await _snap("levelup", 1.3)
	await _click("claim")
	await _secs(0.4)
	_need(int(_p.get("_tab")) == 0, "点去领没跳到等级回馈")
	# 付款没等到准信：收起收银台，不让对着同一张单再按
	_p.call("tap", "lv")
	await _click("order")
	_f.answer("OK", {"op": "order", "order": {"id": "00000000000000000000000000000000", "sku": "lv", "n": 5, "fen": 3000}}, "season")
	await _click("pay")
	_f.answer("COMMIT_UNKNOWN")
	await _secs(0.4)
	_need(not is_instance_valid(_p.get("_modal")) and str(_p.get("_msg")).contains("对账"), "付款没准信时收银台还开着")
	Profile.remote_actions().retry_quest()
	_need(_f.t.sent[-1]["op"] == "refresh", "付款没准信以后没去对账")
	_f.answer()
	# 买典藏：下单、付款两步，回来解锁
	await _click("shop")
	await _click("buy:max")
	_need(_last() == {"op": "order", "sku": "max", "n": 1}, "下单没发对：%s" % str(_last()))
	_f.answer("OK", {"op": "order", "order": {"id": "0123456789abcdef0123456789abcdef", "sku": "max", "n": 1, "fen": 12800}}, "season")
	await _snap("cashier")
	await _click("pay")
	_need(_last() == {"op": "pay", "id": "0123456789abcdef0123456789abcdef"}, "付款没发对：%s" % str(_last()))
	_f.season["tier"] = 2
	_f.level(35, 21)
	_f.answer("OK", {"op": "pay", "id": "0123456789abcdef0123456789abcdef", "lv": [25, 35]}, "season")
	await _snap("unlock", 1.4)
	_need(not is_instance_valid(_p.get("_shop")), "买完没收起购买页")
	await _click("claim")
	await _snap("track_plus", 1.4)
	# 一口气全领
	await _click("all")
	_f.level(35, 35, 35)
	_f.row["diamonds"] = 3110
	_f.row["shards"] = 1020
	var gear: Array = []
	for i in 11:
		gear.append("g%d" % i)
	_f.answer("OK", {"op": "claim", "at": "all", "full": 2, "gain": {"d": 750, "c": 41000, "shard": 380, "reveal": 6, "rune": 6, "gear": gear,
			"skills": [["baixiao_yufeng", 1], ["feihua_dunying", 2], ["liuli_huti", 1], ["xuantie_benleiquan", 1], ["zhuying_feixing", 1]], "picks": [2, 0, 0]}}, "season")
	await _snap("gain_all", 1.6)
	await _shut()
	await _secs(0.4)
	# 弹窗出来之前按下的手指，松开时不许把弹窗关掉
	_mouse(Vector2(800, 4), true)
	_p.call("tap", "rules")
	await _secs(0.5)
	_mouse(Vector2(800, 4), false)
	await _secs(0.3)
	_need(is_instance_valid(_p.get("_modal")), "松开上一次按下的手指，把弹窗关了")
	await _shut()
	await _secs(0.4)
	# 赠礼：选、确认、那张跳出来
	_p.call("tap", "tab2")
	await _click("card1")
	await _snap("gift_sel", 0.9)
	await _click("take")
	await _snap("gift_ask")
	await _click("gift")
	_need(_last() == {"op": "gift", "season": 0, "id": "rongyan_bengquan"}, "赠礼没发对：%s" % str(_last()))
	_f.season["gift"] = "rongyan_bengquan"
	_f.answer("OK", {"op": "gift", "id": "rongyan_bengquan", "gain": GAIN0.merged({"skills": [["rongyan_bengquan", 4]]}, true)}, "season")
	await _snap("gift_give", 0.3)
	await _snap("gift_got", 1.3)
	await _shut()
	await _secs(0.4)
	await _snap("gift_after", 0.6)
	# 挑传承走任务那条线
	_p.call("tap", "tab0")
	await _click("pick")
	await _snap("pick", 1.0)
	var md: Node = _p.get("_modal")
	_need(md != null and md.get("pick") == "common", "自选传承没弹对")
	if md != null:
		md.emit_signal("chosen", "common", "baiyou_dunxing")
		_need(_last() == {"op": "choose", "pick": "common", "id": "baiyou_dunxing"}, "选传承没发对")
		_f.quest["picks"] = [0, 0, 0, 0]
		_f.answer("OK", {"op": "choose", "id": "baiyou_dunxing"})
	await _snap("pick_got", 1.0)
	if is_instance_valid(_p.get("_modal")):
		await _shut()
	await _secs(0.4)
	# 没开卖：下不了单
	_f.season["pay"] = 0
	_f.season["tier"] = 0
	_f.push()
	n = _f.t.sent.size()
	await _click("shop")
	await _snap("shop_shut", 0.8)
	await _click("buy:plus")
	_need(_f.t.sent.size() == n and str(_p.get("_msg")) == Txt.code("PAY_CLOSED"), "没开卖还能下单")
	# 付款当时没准信，对账对出来是成的：收起购买页，补放解锁
	_f.season["tier"] = 1
	_f.push()
	await _secs(0.9)
	_need(not is_instance_valid(_p.get("_shop")) and is_instance_valid(_p.get("_modal")) and str(_p.get("_modal").get("mode")) == "unlock", "对账解锁了没告诉人")
	await _shut()
	# 跨过 04:00 向服务端要一次
	await _secs(0.3)
	_f.now = D.day_end(S.state()) + 1000
	_f.push()
	n = _f.t.sent.size()
	await _secs(0.6)
	_need(_f.t.sent.size() == n + 1 and _f.t.sent[-1]["op"] == "refresh", "跨日没去要新任务")
	# 换季：视图换成新一季，开着的页面跟着换，上一季的购买页和买等级要收掉
	_p.call("tap", "shop")
	_p.call("buy_levels")
	await _secs(0.4)
	_need(is_instance_valid(_p.get("_shop")) and is_instance_valid(_p.get("_modal")), "换季前两层没开出来")
	_f.season = Fake.blank()
	_f.set_day(35)
	_f.season.merge({"s": 1, "intro": 1, "old": [], "last": [0, 35, 2, 70]}, true)
	_f.answer()
	await _secs(0.5)
	_need(int((_p.get("_s") as Dictionary)["s"]) == 1 and S.theme_id(S.state()) == "seaside", "没换到新的一季")
	_need(not is_instance_valid(_p.get("_shop")), "换季后还开着上一季的购买页")
	await _secs(0.5)
	_need(str(_p.get("_modal").get("mode")) == "intro", "换季后没弹新一季的介绍")
	await _snap("season2_intro", 0.6)
	await _shut()
	await _secs(0.9)
	_need(_last() == {"op": "seen"}, "新一季的介绍看过没报")
	_f.season["intro"] = 2
	_f.answer("OK", {"op": "seen"}, "season")
	await _snap("season2", 1.0)
	_p.call("tap", "tab2")
	await _snap("season2_gifts", 1.4)
	_p.call("tap", "tab0")
	# 最后一周：多的经验没有下周可存
	_f.set_day(35 + 30)
	_f.season.merge({"wk": 10000, "bank": 1300}, true)
	_f.push()
	_need(S.last_week(S.state()), "最后一周没认出来")
	await _snap("last_week", 0.7)
	# 局内：只能领任务
	_f.round_no = 2
	_f.scene("shibuya")
	_f.season["ts"] = [1, 0, 0, 0]
	_f.season["t"] = [1, 0, 0, 0]
	_f.push()
	n = _f.t.sent.size()
	_p.call("tap", "shop")
	await _secs(0.3)
	_p.call("tap", "buy:plus")
	_need(_f.t.sent.size() == n, "局内还能下单")
	await _close()
	_need(not is_instance_valid(_p) and not S.page_open, "没收干净")
	_ends += 1
