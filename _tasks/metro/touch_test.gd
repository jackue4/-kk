extends "res://_tasks/metro/ui_case.gd"
## 真手指自检：备战、商店、都市计划、任务四页。事件从 Input.parse_input_event 或 root.push_input 走完整条路进来，不直接叫页面。
## 编号用 0、1 和苹果手机上见过的那种大数、负数。每样都看：点页签、拖列表带惯性、按住加号、关页的叉、拖着时来第二根、被系统打断。
## --part=lo / shop / season / quest 走四页，lost 是松开丢了、断线、切窗口、按着手指开页、鼠标和手指互相补的那份；不写就都走。
## python -I _tasks/metro/run.py _tasks/metro/touch_test.gd [--head] -- [--part=lost]

const LO := "res://scripts/loadout/lo_page.gd"
const SHOP := "res://scripts/shop/sh_page.gd"
const SEASON := "res://scripts/season/sp_page.gd"
const QUEST := "res://scripts/dailyquest/dq_page.gd"
const Auth := preload("res://scripts/net_v2/auth.gd")
const Finger := preload("res://scripts/metro/mt_finger.gd")
const IDS: Array[int] = [0, 1, 1734526001, -1560441295]

var id := 0                      # 这一轮手指的编号
var push := false                # true 走 root.push_input：没有引擎补的那份假鼠标


## 盖在上面把输入全收走的东西，不跟页面打招呼
class Lid:
	extends Node

	func _input(_e: InputEvent) -> void:
		get_viewport().set_input_as_handled()


func cases() -> void:
	name_ = "touch"
	f.rich()
	f.level(12, 4)
	f.row["stash_cap"] = 120
	while f._free() > 60:
		f.box["stash"].append(f.gear(0, "badge"))      # 装备列表要长到能滚，又得留出空位买东西
	need(f.bind(), "假账号没绑上")
	need(Input.emulate_mouse_from_touch, "引擎不再给手指补假鼠标了，mt_finger.gd 里那条要重看")
	for k: String in ["lo", "shop", "season", "quest"]:
		if part in ["", k]:
			for i in IDS.size():
				id = IDS[i]
				push = i % 2 == 1 and k in ["lo", "season"] or i % 2 == 0 and k in ["shop", "quest"]
				await call(k)
	push = false
	id = IDS[2]
	if part in ["", "lost"]:
		await lost()
	f.unbind()


# ==================================================================== 发手指
func send(e: InputEvent, at: Vector2) -> void:
	at *= float(page.get("_k"))
	if push:
		e.set("position", at)
		root.push_input(e, true)
	else:
		e.set("position", root.get_final_transform() * at)
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func finger(at: Vector2, on: bool, who := id, gone := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = who
	e.pressed = on
	e.canceled = gone
	send(e, at)


func slide(at: Vector2, who := id) -> void:
	var e := InputEventScreenDrag.new()
	e.index = who
	send(e, at)


## 真鼠标挪到这儿（没按键）
func mouse_at(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at * float(page.get("_k"))
	page.call("_input", e)


func mouse(at: Vector2, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if on else 0 as MouseButtonMask
	e.pressed = on
	send(e, at)


## 编号在哪儿。都市计划和任务页不是 mt_page，自己找
func spot(what: String) -> Vector2:
	if page.has_method("pane"):
		return where(what)
	var md: Variant = page.get("_modal")
	if is_instance_valid(md):
		for h: Array in (md as Node).get("_hits") if (md as Node).get("_hits") != null else (md as Node).get("hits"):
			if str(h[0]) == what:
				return (h[1] as Rect2).get_center()
		return Vector2.INF
	var list: Array = [page.get("_head"), page.get("_foot"), page.get("_left"), page.get("_sec")] if page.get("_sec") != null else [page.get("_head"), page.get("_foot")] + (page.get("_cells") as Array)
	for c: Control in list:
		var o := (page.get("_sec_at") as Rect2).position if c == page.get("_sec") else c.position
		if page.get("_body") != null and c.get_parent() == page.get("_body"):
			o += (page.get("_body") as Control).position
		for q: Control in c.get("cells") if c.get("cells") != null else [c]:
			if q.visible:
				for h: Array in q.get("hits"):
					if str(h[0]) == what:
						return o + (Vector2.ZERO if q == c else q.position + ((q.get_parent() as Control).position if q.get_parent() != c else Vector2.ZERO)) + (h[1] as Rect2).get_center()
	return Vector2.INF


func poke(what: String, wait := 0.5) -> void:
	await secs(wait)
	var at := spot(what)
	if at == Vector2.INF:
		need(false, "%s 找不到 %s" % [tell(), what])
		return
	finger(at, true)
	await secs(0.05)
	finger(at, false)


func tell() -> String:
	return "%s 编号 %d%s：" % [(page.get_script() as Script).resource_path.get_file() if is_instance_valid(page) else "", id, "（直接推）" if push else ""]


func shutting() -> bool:
	return not is_instance_valid(page) or page.is_queued_for_deletion() or float(page.get("_closing")) >= 0.0


func up(path: String, tab := "") -> void:
	if path in [SEASON, QUEST]:
		page = null
		var p: CanvasLayer = (load(path) as GDScript).new()
		root.add_child(p)
		_as_page(p)
	else:
		open(path, tab)
		page.set_process_input(true)
	await secs(1.5)


## page 在 ui_case 里是 Control，都市计划和任务是 CanvasLayer：包一层，读写都转过去
class Wrap:
	extends Control
	var real: CanvasLayer

	func _get(k: StringName) -> Variant:
		return real.get(k) if is_instance_valid(real) else null


func _as_page(p: CanvasLayer) -> void:
	var w := Wrap.new()
	w.real = p
	page = w


## 最后一步：叉。先按住再被系统打断，不许关；再真点一下
func leave() -> void:
	var wrap := page as Wrap        # 关页以后 page 就没了，先记着是不是包的
	var p: Node = wrap.real if wrap != null else page
	var at := spot("close")
	finger(at, true)
	await secs(0.05)
	finger(at, false, id, true)
	await secs(0.1)
	need(not shut_now(p), tell() + "点叉时被系统打断，页面关了")
	need(str(p.get("_down")) == "", tell() + "被打断以后还按着")
	# 第一根搭在空地上，第二根点叉：不认
	var blank := Vector2(float((p.get("_v") as Vector2).x) * 0.5, 4.0)
	finger(blank, true)
	finger(at, true, id + 7)
	finger(at, false, id + 7)
	finger(blank, false)
	await secs(0.1)
	need(not shut_now(p), tell() + "第二根手指把页面关了")
	await poke("close", 0.0)
	await secs(0.1)
	need(shut_now(p), tell() + "点叉没关掉")
	await secs(0.4)
	if is_instance_valid(p):
		p.queue_free()
	if wrap != null:
		wrap.free()
	await secs(0.2)


func shut_now(p: Node) -> bool:
	return not is_instance_valid(p) or p.is_queued_for_deletion() or float(p.get("_closing")) >= 0.0


## 从 a 拖到 b，走 n 帧；中途第二根手指点一下 other。没松手
func haul(a: Vector2, b: Vector2, other: Vector2, n := 8) -> void:
	finger(a, true)
	for i in n:
		await process_frame
		slide(a.lerp(b, float(i + 1) / float(n)))
		if i == n / 2:
			finger(other, true, id + 7)
			slide(other + Vector2(0.0, 300.0), id + 7)
			finger(other, false, id + 7)
	need(bool(page.get("_drag")), tell() + "第二根手指一抬，把第一根拖着的也放掉了")


# ==================================================================== 四页
func lo() -> void:
	await up(LO, "hub")
	await poke("tab:gear")
	await secs(0.9)
	need(str(page.call("tab_key")) == "gear", tell() + "点页签没翻过去")
	await _list()
	await leave()


## 拖装备列表：跟手、松手接着滑、第二根不捣乱，拖完不算点了哪一格
func _list() -> void:
	var g: Object = null
	for q: Object in pane().get("grids"):
		if q.call("can_scroll"):
			g = q
			break
	if g == null:
		need(false, tell() + "这一屏没有能滚的列表")
		return
	g.call("scroll_to", 0.0)
	var box := g as Control
	var mid := (page.call("band") as Rect2).position + box.position + box.size * 0.5
	var sel := int(g.get("sel"))
	mouse_at(mid)                # 鼠标先停在一格上：接着换手指来，那格不许一直亮着
	need(str(page.get("_hover")) != "", tell() + "鼠标停上去没亮")
	await haul(mid + Vector2(0.0, 130.0), mid - Vector2(0.0, 130.0), spot("tab:pack"))
	var y := float(g.call("scroll_y"))
	need(y > 150.0, tell() + "列表没跟手 %.0f" % y)
	need(not bool(page.get("_closing") >= 0.0) and str(page.call("tab_key")) == "gear", tell() + "拖着的时候第二根手指翻了页")
	finger(mid - Vector2(0.0, 130.0), false)
	await secs(0.35)
	need(float(g.call("scroll_y")) > y + 20.0 or absf(float(g.call("scroll_y")) - float(g.call("_max"))) < 1.0, tell() + "松手没有惯性 %.0f → %.0f" % [y, float(g.call("scroll_y"))])
	need(int(g.get("sel")) == sel and str(page.get("_hover")) == "", tell() + "拖完点中了一格，或者留了个悬停的样子：选中 %d → %d，悬停「%s」，停在 %d 毫秒" % [sel, int(g.get("sel")), page.get("_hover"), Time.get_ticks_msec()])


func shop() -> void:
	await up(SHOP, "goods")
	await poke("cat:gear")
	await secs(0.7)
	need(str(pane().get("cat")) == "gear", tell() + "点分类没换过去")
	await poke("cat:tool")
	await poke("g:0", 0.8)
	await secs(0.6)
	if deal() == null:
		need(false, tell() + "点货没弹窗")
		return
	await poke("n:1", 0.0)
	need(int(deal().get("n")) == 2, tell() + "点一下加号变成 %d 件" % int(deal().get("n")))
	# 按住：自己一直加；第二根按「最多」不算；松手不再多一件
	var at := spot("n:1")
	finger(at, true)
	await secs(0.75)
	var top := spot("n:max")
	finger(top, true, id + 7)
	finger(top, false, id + 7)
	await secs(0.06)
	var n := int(deal().get("n"))
	finger(at, false)
	need(n > 3 and n < int(deal().get("_max")) and int(deal().get("n")) == n, tell() + "按住加号 %d 件，松手 %d 件" % [n, int(deal().get("n"))])
	# 滑块跟手
	var tr: Rect2 = deal().call("_track")
	finger(tr.get_center(), true)
	slide(tr.get_center() + Vector2(120.0, 0.0))
	slide(tr.position, id + 7)
	need(int(deal().get("n")) > 6, tell() + "滑块没跟手 %d" % int(deal().get("n")))
	finger(tr.get_center() + Vector2(120.0, 0.0), false)
	# 「买下」按到一半被打断：不发
	var sent := f.t.sent.size()
	at = spot("yes")
	finger(at, true)
	await secs(0.05)
	finger(at, false, id, true)
	await secs(0.1)
	need(f.t.sent.size() == sent and str(deal().get("st")) == "ask", tell() + "打断的那下把钱花了")
	await poke("no", 0.0)
	await secs(0.5)
	need(deal() == null, tell() + "点算了没收起弹窗")
	await leave()


func season() -> void:
	await up(SEASON)
	await poke("tab1", 0.0)
	await secs(0.9)
	need(int(page.get("_tab")) == 1, tell() + "点页签没翻过去")
	await poke("tab0", 0.0)
	await secs(1.0)
	var s: Object = page.get("_sec")
	var r: Rect2 = page.get("_sec_at")
	var x := float(s.get("_x"))
	var a := r.position + (s.get("_strip") as Control).position + (s.get("_strip") as Control).size * Vector2(0.7, 0.5)
	await haul(a, a - Vector2(300.0, 0.0), spot("tab1"))
	var y := float(s.get("_x"))
	need(y > x + 200.0 and int(page.get("_tab")) == 0, tell() + "等级条没跟手 %.0f → %.0f，或者第二根手指翻了页" % [x, y])
	finger(a - Vector2(300.0, 0.0), false)
	await secs(0.35)
	need(float(s.get("_x")) > y + 20.0, tell() + "松手没有惯性 %.0f → %.0f" % [y, float(s.get("_x"))])
	# 拖到一半被打断：停在那儿，不甩出去
	await secs(1.2)
	finger(a, true)
	slide(a + Vector2(60.0, 0.0))
	finger(a + Vector2(60.0, 0.0), false, id, true)
	need(not bool(page.get("_drag")) and not bool(page.get("_held")), tell() + "打断以后还拖着")
	await poke("rules", 0.2)
	await secs(0.7)
	var md: Variant = page.get("_modal")
	if not is_instance_valid(md):
		need(false, tell() + "点规则没弹出来")
		return
	finger(Vector2(30.0, 30.0), true)
	finger(Vector2(30.0, 30.0), false, id, true)
	await secs(0.3)
	need(is_instance_valid(md), tell() + "打断的那下把弹窗关了")
	finger(Vector2(30.0, 30.0), true)
	finger(Vector2(30.0, 30.0), false)
	await secs(0.5)
	need(not is_instance_valid(md), tell() + "点空白没收起弹窗")
	await leave()


func quest() -> void:
	f.quest["sw"] = 0
	f.push()
	await up(QUEST)
	var n := f.t.sent.size()
	var at := spot("swap:explore")
	finger(at, true)
	finger(at, false, id, true)
	need(f.t.sent.size() == n, tell() + "打断的那下发出去了")
	await poke("swap:explore", 0.1)
	need(f.t.sent.size() == n + 1 and f.t.sent[-1]["action"] == {"op": "swap", "slot": "explore"}, tell() + "点一下发了 %d 笔" % (f.t.sent.size() - n))
	f.answer("OK", {"op": "swap", "id": "explore"})
	await secs(0.2)
	await leave()


# ==================================================================== 松开丢了
func lost() -> void:
	await _cut()
	await _swallow()
	await _early()
	await _twice()


## 按住加号时断线：数停住；松手传不到这儿，接上以后不接着加，下一下照样算一下
func _cut() -> void:
	await up(SHOP, "goods")
	await poke("g:0")
	await secs(0.7)
	var auth := Auth.new()
	root.add_child(auth)
	auth.room_ready(true)
	var at := spot("n:1")
	finger(at, true)
	await secs(0.6)
	auth.connection_state("reconnecting")
	var n := int(deal().get("n"))
	need(n > 1 and str(deal().get("_down")) == "-", "断线层盖上来，加号还按着")
	finger(at, false)
	await secs(1.0)
	need(int(deal().get("n")) == n, "断线时数自己涨了 %d → %d" % [n, int(deal().get("n"))])
	auth.finish_recovery(true)
	id += 1
	await poke("n:1", 0.1)
	need(int(deal().get("n")) == n + 1, "接上以后点一下：%d → %d" % [n, int(deal().get("n"))])
	await poke("no", 0.0)
	await secs(0.5)
	# 列表拖到一半断线：接上以后不跟着跑
	page.call("_set_tab", "gear")
	await secs(0.8)
	auth.room_ready(true)
	finger(Vector2(900.0, 500.0), true)
	slide(Vector2(900.0, 440.0))
	auth.connection_state("reconnecting")
	need(not bool(page.get("_held")) and not bool(page.get("_drag")), "断线层盖上来，列表还拖着")
	finger(Vector2(900.0, 440.0), false)
	auth.finish_recovery(true)
	auth.queue_free()
	await secs(0.2)


## 别的东西不打招呼就把松开吃了、切到别的窗口
func _swallow() -> void:
	var at := spot("cat:order")
	var lid := Lid.new()
	finger(Vector2(900.0, 500.0), true)
	root.add_child(lid)
	finger(Vector2(900.0, 500.0), false)
	need(bool(page.get("_held")), "松开没被吃掉，这一条没测到")
	lid.queue_free()
	await process_frame
	id += 1
	finger(at, true)
	await process_frame
	finger(at, false)
	await secs(0.6)
	need(str(pane().get("cat")) == "order", "上一次的松开丢了，下一下没点着")
	# 浏览器连引擎那份也没给（没有假鼠标来报信）：手指安静一阵以后，新来的那根说了算
	push = true
	finger(Vector2(900.0, 500.0), true)
	at = spot("cat:tool")
	finger(at, true, id + 1)
	finger(at, false, id + 1)
	await secs(0.3)
	need(str(pane().get("cat")) == "order", "第一根还新鲜就换了手")
	await secs(float(Finger.QUIET) / 1000.0)
	id += 1
	await poke("cat:tool", 0.0)
	await secs(0.6)
	need(str(pane().get("cat")) == "tool", "松开永远不来，整页点不动了")
	push = false
	# 切到别的窗口
	finger(at, true)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	need(str(page.get("_down")) == "" and not bool(page.get("_held")), "切走窗口以后还按着")
	finger(at, false)
	# 鼠标拖着列表，松键没传到：再挪鼠标时放掉，不跟着跑
	mouse(Vector2(900.0, 500.0), true)
	need(bool(page.get("_held")), "鼠标按下没收到")
	var e := InputEventMouseMotion.new()
	send(e, Vector2(900.0, 380.0))
	need(not bool(page.get("_held")) and not bool(page.get("_drag")), "鼠标键早松了，列表还跟着跑")
	mouse(Vector2(900.0, 380.0), false)
	page.call("close")
	await secs(0.5)


## 一根手指还按着摇杆，另一根点开了页：摇杆那根怎么松都不算，新来的照样能点
func _early() -> void:
	open(SHOP, "goods")
	page.set_process_input(true)
	var old := page
	page.set_process_input(false)
	finger(Vector2(200.0, 700.0), true, 5)
	await secs(1.5)
	page.set_process_input(true)
	id = 6
	await poke("cat:gear", 0.0)
	await secs(0.7)
	need(str(pane().get("cat")) == "gear", "开页前就按着一根，新来的那根点不动")
	slide(spot("close"), 5)
	finger(spot("close"), false, 5)
	await secs(0.1)
	need(is_instance_valid(old) and not shutting(), "开页前按着的那根在叉上松开，页面关了")
	id = 7
	await poke("cat:tool", 0.0)
	await secs(0.7)
	need(str(pane().get("cat")) == "tool", "那根松开以后点不动了")


## 真鼠标和引擎照着它补的假手指只算一下；手指按着时鼠标不来抢
func _twice() -> void:
	await poke("g:0")
	await secs(0.7)
	var at := spot("n:1")
	for on: bool in [false, true]:
		Input.emulate_touch_from_mouse = on
		var n := int(deal().get("n"))
		mouse(at, true)
		await secs(0.05)
		mouse(at, false)
		need(int(deal().get("n")) == n + 1, "鼠标点一下加号（补假手指 %s）：%d → %d" % [on, n, int(deal().get("n"))])
	Input.emulate_touch_from_mouse = false
	page.call("close")
	await secs(0.5)
