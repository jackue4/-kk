extends "res://_tasks/metro/touch_test.gd"
## 专门找茬：用真手指原地连点，服务端回得飞快（30 毫秒），第二下会落在已经换了样子的按钮上。买、领、换都只许发一笔。
## 间隔从手抖的 0.06 秒到等得不耐烦的 0.42 秒都试。备战那几页的连点在 lo_test.gd 的 twice。
## --part=shop2 商店 / pass 都市计划 / daily 每日任务 / modes 三种输入来路 / offline 断线时的数量；不写就都走。
## python -I _tasks/metro/run.py _tasks/metro/break_test.gd [--head] -- [--part=pass]

const GAPS: Array[float] = [0.06, 0.2, 0.3, 0.42]

var _done := 0                   # 都市计划和任务的意图，回到第几条了


func cases() -> void:
	name_ = "break"
	id = IDS[2]
	f.rich()
	f.lag = 0.03
	need(f.bind(), "假账号没绑上")
	process_frame.connect(_reply)
	for k: String in ["shop2", "pass_", "daily", "modes", "offline"]:
		if part in ["", k.trim_suffix("_")]:
			await call(k)
	process_frame.disconnect(_reply)
	f.unbind()


## 都市计划和任务的意图：30 毫秒就回，照着账改一改
func _reply() -> void:
	while _done < f.t.sent.size():
		var m := f.t.sent[_done]
		_done += 1
		if str(m["op"]) in ["season", "quest"]:
			create_timer(0.03).timeout.connect(_answer.bind(m))


func _answer(m: Dictionary) -> void:
	var a: Dictionary = m["action"]
	var got := {"d": 0, "c": 900, "shard": 0, "reveal": 0, "rune": 0, "gear": [], "skills": [], "picks": [0, 0, 0]}
	var r := {}
	match str(a["op"]):
		"claim":
			if m["op"] == "quest":
				for i in (f.quest["ds"] as Array).size():
					if a["at"] == "all" or a["at"] == "d%d" % i:
						f.quest["ds"][i] = 2
				r = {"op": "claim", "id": a["at"], "gain": [1, 2, 3]}
			else:
				f.season["f"] = (f.season["f"] as String).replace("1", "2")
				f.season["p"] = (f.season["p"] as String).replace("1", "2")
				r = {"op": "claim", "at": a["at"], "gain": got}
		"swap":
			f.quest["sw"] = 1
			r = {"op": "swap", "id": a["slot"]}
		"task":
			f.season["ts"] = [2, 2, 2, 2]
			r = {"op": "task", "at": a["at"], "xp": 100, "bank": 0, "lv": [int(f.season["lv"]), int(f.season["lv"])]}
		"order":
			r = {"op": "order", "order": {"id": "0123456789abcdef0123456789abcdef", "sku": a["sku"], "n": a["n"], "fen": 3000}}
		"pay":
			f.season["tier"] = maxi(int(f.season["tier"]), 1)
			r = {"op": "pay", "id": a["id"], "lv": [int(f.season["lv"]), int(f.season["lv"])]}
		"seen":
			r = {"op": "seen"}
	f.push(str(m["requestId"]))
	f.emit("game:account-result", {"version": 1, "requestId": m["requestId"], "code": "OK", "recoveryId": f.round_no, "revision": f.rev, str(m["op"]): r})


## 原地点两下，隔 gap 秒。返回这中间发出去的意图
func two(what: String, gap: float) -> Array:
	var n := f.t.sent.size()
	var at := spot(what)
	if at == Vector2.INF:
		need(false, tell() + "找不到 " + what)
		return []
	for i in 2:
		finger(at, true)
		await secs(0.03)
		finger(at, false)
		await secs(gap - 0.03)
	await secs(0.7)
	return f.t.sent.slice(n).filter(func(m: Dictionary) -> bool: return m["op"] != "refresh").map(func(m: Dictionary) -> String: return str((m.get("action", {}) as Dictionary).get("op", m["op"])))


func once(what: String, op: String, gap: float) -> void:
	var ops: Array = await two(what, gap)
	need(ops == ([op] if op != "" else []), tell() + "连点「%s」（隔 %.2f 秒）发了 %s" % [what, gap, ops])


func gone() -> void:
	var p: Node = (page as Wrap).real if page is Wrap else page
	if is_instance_valid(p):
		p.queue_free()
	if page is Wrap:
		page.free()
	page = null
	await secs(0.1)


# ==================================================================== 商店
func shop2() -> void:
	for gap in GAPS:
		await up(SHOP, "goods")
		# 点开那一下连点：弹窗正好盖在手指底下，第二下不许按到「买下」
		await once("g:0", "", gap)
		need(deal() != null, tell() + "连点货架，弹窗自己又关了")
		if deal() != null:
			await once("yes", "buy", gap)
		await gone()
		if gap in [0.06, 0.3]:
			continue
		# 别的分类：能点的都连点一遍
		for tab: String in ["order", "blade"]:
			await up(SHOP, "goods")
			await poke("cat:" + tab)
			await secs(0.8)
			var ids := _ids()
			for q: String in ids:
				if q.begins_with("cat:") or q.begins_with("tab:") or q in ["close", "back"]:
					continue
				var ops: Array = await two(q, gap)
				need(ops.size() <= 1, tell() + "连点「%s」（隔 %.2f 秒）发了 %s" % [q, gap, ops])
				need(ops.is_empty() or str(ops[0]).begins_with("wear"), tell() + "没经过确认就发了 %s（%s）" % [ops, q])
				if deal() != null and spot("yes") != Vector2.INF:
					ops = await two("yes", gap)
					need(ops.size() <= 1, tell() + "确认框连点（隔 %.2f 秒，%s）发了 %s" % [gap, q, ops])
				if deal() != null:
					deal().call("shut")
					await secs(0.5)
			await gone()


## 这一屏上能点的编号，同一类只留两个
func _ids() -> Array[String]:
	var out: Array[String] = []
	for s: Control in [page.get("_foot"), page.get("_pane")]:
		for q: Control in s.get("cells"):
			if q.is_visible_in_tree():
				for h: Array in q.get("hits"):
					var kind := str(h[0]).get_slice(":", 0)
					if kind != "" and not out.has(str(h[0])) and out.filter(func(o: String) -> bool: return o.get_slice(":", 0) == kind).size() < 2:
						out.append(str(h[0]))
	return out


# ==================================================================== 都市计划
func pass_() -> void:
	for gap in GAPS:
		f.season = f.blank()
		f.level(12, 6)
		f.season["ts"] = [1, 1, 0, 0]
		f.season["t"] = [9, 9, 0, 0]
		f.push()
		await up(SEASON)
		await once("all", "claim", gap)
		_shut_modals()
		await secs(0.6)
		# 买等级：点开、下单、付款，三张盖在一起的卡
		await once("lv", "", gap)
		await once("order", "order", gap)
		var md: Variant = page.get("_modal")
		need(is_instance_valid(md) and str(md.get("mode")) == "cashier" and spot("pay") != Vector2.INF, tell() + "下了单，收银台没留在那儿")
		if is_instance_valid(md) and str(md.get("mode")) == "cashier":
			await once("pay", "pay", gap)
		await gone()
		# 购买页：第一档连点
		await up(SEASON)
		await once("shop", "", gap)
		var sh: Variant = page.get("_shop")
		if is_instance_valid(sh):
			await _shop_once(sh, "buy:", gap)      # 头一档，买过进阶的号上是「升级」
		else:
			need(false, tell() + "连点解锁，购买页自己又关了")
		await gone()


func _shop_once(sh: Node, what: String, gap: float) -> void:
	var at := Vector2.INF
	for q: Control in sh.get("cells"):
		for h: Array in q.get("hits"):
			if str(h[0]).begins_with(what):
				at = q.position + ((q.get_parent() as Control).position if q.get_parent() != sh else Vector2.ZERO) + (h[1] as Rect2).get_center()
	if at == Vector2.INF:
		need(false, tell() + "购买页没有 " + what)
		return
	var n := f.t.sent.size()
	for i in 2:
		finger(at, true)
		await secs(0.03)
		finger(at, false)
		await secs(gap - 0.03)
	await secs(0.7)
	var ops := f.t.sent.slice(n).map(func(m: Dictionary) -> String: return str((m.get("action", {}) as Dictionary).get("op", m["op"])))
	need(ops == ["order"], tell() + "购买页连点「%s」（隔 %.2f 秒）发了 %s" % [what, gap, ops])


func _shut_modals() -> void:
	(page.get("_queue") as Array).clear()
	var md: Variant = page.get("_modal")
	if is_instance_valid(md):
		(md as Node).call("shut")


# ==================================================================== 每日任务
func daily() -> void:
	for gap in GAPS:
		for what: String in ["swap:explore", "all"]:
			f.quest["ds"] = [0, 1, 1, 0, 0]
			f.quest["sw"] = 0
			f.push()
			await up(QUEST)
			await once(what, "swap" if what.begins_with("swap") else "claim", gap)
			await gone()


# ==================================================================== 三种来路：手指带引擎补的假鼠标、只有手指、鼠标带引擎补的假手指
func modes() -> void:
	for how: String in ["手指", "只有手指", "鼠标", "鼠标带假手指"]:
		push = how == "只有手指"
		Input.emulate_touch_from_mouse = how == "鼠标带假手指"
		await up(SHOP, "goods")
		await poke("g:0")
		await secs(0.7)
		for i in 3:
			var n := int(deal().get("n"))
			await _hit_once("n:1", how)
			need(int(deal().get("n")) == n + 1, "%s点一下加号 %d → %d" % [how, n, int(deal().get("n"))])
		await _hit_once("no", how)
		await secs(0.5)
		# 开关类的：点两次要回到原样，多算一下就反了
		await _hit_once("cat:gear", how)
		await secs(0.7)
		need(str(pane().get("cat")) == "gear", how + "点分类没换过去")
		await gone()
		await up(SEASON)
		await _hit_once("lv", how)
		await secs(0.6)
		var md: Node = page.get("_modal")
		var k := int(md.get("_n"))
		await _hit_once("n:1", how)
		need(int(md.get("_n")) == k + 1, "%s点一下都市计划的加号 %d → %d" % [how, k, int(md.get("_n"))])
		await gone()
	push = false
	Input.emulate_touch_from_mouse = false


func _hit_once(what: String, how: String) -> void:
	await secs(0.12)
	var at := spot(what)
	if at == Vector2.INF:
		need(false, tell() + "找不到 " + what)
		return
	for on: bool in [true, false]:
		if how.begins_with("鼠标"):
			mouse(at, on)
		else:
			finger(at, on)
		await secs(0.04)


# ==================================================================== 弹窗开着时断线：挑好的件数还在，接上以后买的就是这么多
func offline() -> void:
	await up(SHOP, "goods")
	await poke("g:0")
	await secs(0.7)
	for i in 4:
		await poke("n:1", 0.1)
	var n := int(deal().get("n"))
	need(n == 5, "点四下加号是 %d 件" % n)
	var auth := Auth.new()
	root.add_child(auth)
	auth.room_ready(true)
	auth.connection_state("reconnecting")
	f.t.ready = false
	f.emit("closed", {})
	await secs(0.6)
	f.t.ready = true
	f.round_no += 1
	f.scene("lobby")
	f.push()
	auth.finish_recovery(true)
	await secs(0.6)
	if deal() == null:
		need(false, "断一下线，弹窗没了")
	else:
		need(int(deal().get("n")) == n, "断线前 %d 件，接上以后 %d 件" % [n, int(deal().get("n"))])
		var sent := f.t.sent.size()
		await poke("yes", 0.2)
		await secs(0.6)
		var buys := f.t.sent.slice(sent).filter(func(m: Dictionary) -> bool: return str((m.get("action", {}) as Dictionary).get("op", "")) == "buy")
		need(buys.size() == 1 and int(buys[0]["action"]["quantity"]) == n, "接上以后买 %d 件，发了 %s" % [n, buys])
	auth.queue_free()
	await gone()
