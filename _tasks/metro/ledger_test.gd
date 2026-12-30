extends "res://_tasks/metro/ui_case.gd"
## 结果不明时的对账（economy/trade.gd）和壳的几条规矩（mt_page.gd / mt_deal.gd）。每一笔都数钱：只扣一次，话说得对。
## 页是这里自己搭的，不借备战和商店，那边改版不影响。假服务端能演哪些错见 fake_acct.gd 开头。
## --part=unsure 没等到准信 / fail 真的没成 / move 穿脱上锁这些没多没少的 / shell 壳；不给就全跑
## python -I _tasks/metro/run.py _tasks/metro/ledger_test.gd [--head | --web] [-- --part=unsure]

const Page := preload("res://scripts/metro/mt_page.gd")
const Pane := preload("res://scripts/metro/mt_pane.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const PRICE := 640               # 一张寻宝符


## 一屏里可以翻走的半页：养成的三张纸、商店的货架都是这样，屏没换，它先没了
class Half:
	extends Control
	var nm := "半页"

	func lock(page_: Node, uid: String) -> void:
		page_.call("run", "set_lock", [uid, not Gear.locked(Page.Profile.gear()[0])], func(_r: Dictionary) -> void: DemoPane.ends.append(nm))
		page_.call("late", func() -> void: DemoPane.ends.append(nm))


## 弹窗要的字、价钱、发什么都现问这一屏，和真的几屏一样
class DemoPane:
	extends Pane
	static var ends: Array = []  # 哪一屏的收尾跑过了
	static var syncs := 0        # 整屏重读了几遍
	var uid := ""
	var paper: Cell

	func build(_arg: Dictionary) -> void:
		paper = add(func(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
			K.box(pen, Rect2(Vector2.ZERO, sz), K.HEAD)
			for i in 9:
				Item.tile(pen, Rect2(80.0 + 150.0 * float(i), 60.0, [40.0, 58.0, 70.0, 84.0, 96.0, 110.0, 124.0, 132.0, 140.0][i], [40.0, 58.0, 70.0, 84.0, 96.0, 110.0, 124.0, 132.0, 140.0][i]), Item.of(Page.Profile.gear()[i % 3]), i % 3)
			c.hits.append(["paper", Rect2(Vector2.ZERO, sz)]), Rect2(Vector2.ZERO, size))
		uid = str(Page.Profile.gear()[0]["uid"])

	func sync(_r: Dictionary) -> void:
		syncs += 1
		paper.queue_redraw()

	func note() -> String:
		return "背包 %d／%d，点哪件看哪件" % [Page.Profile.stash_slots(), Page.Profile.stash_cap()]

	func actions() -> Array:
		return [["buy", "买下", "hot", 240, 0, PRICE], ["lock", "上锁", "line", 160], ["", "买十张", "off", 260, 0, PRICE * 10]]

	func _price() -> int:
		return PRICE

	func _name() -> String:
		return "买下"

	func _ask() -> Dictionary:
		return {"title": func(_n: int) -> String: return _name(), "word": "买下／入手／", "yes": "买下", "kind": "hot", "items": [Item.plain("寻宝符", null, K.ACC)],
				"cost": func(n: int) -> int: return _price() * n, "send": func(n: int) -> Array: return ["buy", ["reveal", n]] if _name() != "" else [],
				"ok": func(r: Dictionary) -> Dictionary: return {"line": "花了 %d" % -int(r["credits"])},
				"then": func(_r: Dictionary) -> void: ends.append("buy")}

	func tap(id: String, _p: Vector2) -> bool:
		match id:
			"buy", "paper":
				page.call("deal", _ask())
			"lock":
				var me := get_instance_id()
				page.call("run", "set_lock", [uid, not Gear.locked(Page.Profile.gear()[0])], func(_r: Dictionary) -> void:
					paper.queue_redraw()
					ends.append(me))
			_:
				return false
		return true


class DemoPage:
	extends Page

	func first() -> Array:
		return ["a", {}]

	func tabs_of(k: String) -> Array:
		return [["a", "左边"], ["b", "右边"]] if k != "c" else [["c", "别处"], ["d", "更远"]]

	func make(_k: String) -> Pane:
		return DemoPane.new()


func cases() -> void:
	name_ = "ledger"
	f.rich()
	need(f.bind(), "假账号没被收下")
	for k: String in ["unsure", "fail", "move", "shell"]:
		if part in ["", k]:
			var t := Time.get_ticks_msec()
			await call("_" + k)
			await shut_page()
			print("[ledger] %s %.1f 秒" % [k, (Time.get_ticks_msec() - t) / 1000.0])
	f.unbind()


# ==================================================================== 底子
func _show() -> void:
	page = DemoPage.new()
	root.add_child(page)
	page.set_process_input(false)
	await secs(0.7)


func _act() -> Object:
	return Profile.remote_actions()


func _tr() -> Object:
	return page.get("trade")


## 发过几条，不算重取
func _sent(op := "") -> int:
	return f.t.sent.filter(func(m: Dictionary) -> bool: return str(m["op"]) != "refresh" if op == "" else str(m["op"]) == op).size()


func _st() -> String:
	return str(deal().get("st")) if deal() != null else ""


func _msg() -> String:
	return str(deal().get("_msg")) if deal() != null else ""


## 等到 ok，最多 t 秒。不干等那四秒一轮的重取，每帧催一下
func _until(ok: Callable, t := 6.0) -> bool:
	while t > 0.0:
		if bool(ok.call()):
			return true
		if is_instance_valid(page) and float(_tr().get("_next")) > 0.1:
			_tr().set("_next", 0.1)
		await process_frame
		t -= root.get_process_delta_time()
	return false


## 点开、按下「买下」，停在刚发出去那一刻，返回发出去的那条
func _buy() -> Dictionary:
	await click("buy", 0.05)
	await secs(0.3)
	await click("yes", 0.0)
	need(_st() == "wait", "按了买下却没在等：%s %s" % [_st(), _msg()])
	return f.t.sent[-1]


## 没成也没败：还在等，一个字都没说
func _still_waiting(what: String) -> void:
	need(_st() == "wait" and _msg() == "" and bool(_tr().call("busy")), "%s：不该下结论，现在 %s「%s」" % [what, _st(), _msg()])


## 这一笔算成了：钱正好少 PRICE，只发过一条，收下以后收尾只跑一次
func _paid(what: String, had: int, sent: int, late: bool) -> void:
	# 等着的时候在空处按下去、结果出来了才松手（手快的人点两下就是这样）：不许把刚到手的收掉
	var early := _st() == "wait"
	if early:
		_mouse(Vector2(40.0, 12.0), true)
	need(await _until(func() -> bool: return _st() != "wait"), what + "：一直没等到结果")
	if early:
		_mouse(Vector2(40.0, 12.0), false)
		need(deal() != null and float(deal().get("_out")) < 0.0, what + "：等的时候按下去的那一下，把刚到手的收掉了")
		await process_frame
	var r: Dictionary = deal().get("receipt") if deal() != null else {}
	need(_st() == "done" and bool(r.get("ok")) and int(r["credits"]) == -PRICE and bool(r["late"]) == late, "%s：该算成了，现在 %s「%s」%s" % [what, _st(), _msg(), r.get("credits")])
	need(Profile.lingshi() == had - PRICE and int(f.row["lingshi"]) == had - PRICE, "%s：钱该只扣一次，差了 %d" % [what, had - Profile.lingshi()])
	need(_sent() == sent + 1, "%s：发了 %d 条" % [what, _sent() - sent])
	DemoPane.ends.clear()
	await secs(0.35)
	await click("yes", 0.0)
	await secs(0.4)
	need(deal() == null and DemoPane.ends == ["buy"], "%s：收下以后没收干净 %s" % [what, DemoPane.ends])


func _timeout(m: Dictionary) -> void:
	_act().call("_timeout", str(m["requestId"]))


# ==================================================================== 没等到准信
func _unsure() -> void:
	await _show()
	# 开页头一笔就没办成，账号从来没更新过：客户端自己添的记号（看过没有）别当成账号动过
	f.mute = true
	_timeout(await _buy())
	need(await _until(func() -> bool: return _st() == "ask") and _msg() == Trade.say("NOT_DONE"), "头一笔没办成，说的是「%s」" % _msg())
	f.mute = false
	deal().call("shut")
	await secs(0.4)
	# 写入没准信，紧接着重读也失败，最后回的是「存不了」。其实写进去了
	var had := Profile.lingshi()
	var n := _sent()
	f.after = f.save_error.bind("COMMIT_UNKNOWN")
	f.land = "STORE_UNAVAILABLE"
	await _buy()
	await secs(0.3)
	_still_waiting("没准信以后回存不了")
	need(bool(deal().get("_checking")), "没准信以后没写正在核对")
	await snap("unsure", 0.0)
	await _paid("没准信以后回存不了", had, n, true)
	# 同一条路，这回真没写进去
	had = Profile.lingshi()
	f.after = f.save_error.bind("COMMIT_UNKNOWN")
	f.fail = "STORE_UNAVAILABLE"
	await _buy()
	need(await _until(func() -> bool: return _st() == "ask"), "真没写进去：没放开")
	need(_msg() == Trade.say("NOT_DONE") and Profile.lingshi() == had, "真没写进去：说的是「%s」，钱差 %d" % [_msg(), had - Profile.lingshi()])
	deal().call("shut")
	await secs(0.4)
	# 没买成，对账的时候别处刚好进了一笔账：不能当成买到了
	had = Profile.lingshi()
	f.mute = true
	_timeout(await _buy())
	f.row["lingshi"] = had + 500
	f.rev += 1
	need(await _until(func() -> bool: return _st() != "wait") and _st() == "ask" and _msg() == Trade.say("NOT_DONE") and Profile.lingshi() == had + 500, "没买成，别处进了账，说的是 %s「%s」" % [_st(), _msg()])
	f.mute = false
	deal().call("shut")
	await secs(0.4)
	# 十五秒没回：去重取，服务端说上一笔还没办完、说太快，都不算这笔的结论
	had = Profile.lingshi()
	n = _sent()
	f.mute = true
	var m := await _buy()
	var asks := _sent("refresh")
	f.jam = ["BUSY", "RATE_LIMITED", "BUSY"]
	_timeout(m)
	for i in 3:
		await _until(func() -> bool: return f.jam.size() == 2 - i)
		await secs(0.05)
		_still_waiting("重取第 %d 次被拒" % (i + 1))
	f._do(m, {})                      # 现在才落盘
	f.rev += 1
	f.mute = false
	await _paid("重取被拒几次", had, n, true)
	need(_sent("refresh") == asks + 4, "重取了 %d 次" % (_sent("refresh") - asks))
	# 在路上时来了别人的存档报错，随后照样办成
	had = Profile.lingshi()
	n = _sent()
	f.lag = 0.5
	await _buy()
	for c: String in ["STORE_UNAVAILABLE", "INVALID_SETTINGS", "SAVE_FAILED"]:
		f.save_error(c)
		_still_waiting("别人的 " + c)
	need(not bool(_tr().get("checking")), "别人的报错不用去对账")
	await _paid("别人的报错", had, n, false)
	f.lag = 0.12
	await _give_up()
	await _dropped()
	await _alive()
	await _frozen_open()


## 等满了先放开界面，嘴上不说成没成；晚到的那笔自己对上，不会再买一次
func _give_up() -> void:
	var had := Profile.lingshi()
	var n := _sent()
	f.mute = true
	var m := await _buy()
	_timeout(m)
	f.jam = ["BUSY", "BUSY", "BUSY", "BUSY", "BUSY", "BUSY"]
	(_tr().get("_t") as Dictionary)["secs"] = 100.0
	await secs(0.05)
	need(_st() == "ask" and _msg() == Trade.say("UNSURE") and bool(_tr().get("checking")), "放开以后该让人回头看余额，还接着对账：%s「%s」" % [_st(), _msg()])
	await snap("gave_up", 0.2)
	await click("yes", 0.0)
	need(_msg() == Trade.say("CHECKING") and _sent() == n + 1, "还没对上又按：该说正在对账、不许再发，说的是「%s」" % _msg())
	f._do(m, {})
	f.rev += 1
	f.mute = false
	f.jam.clear()
	need(await _until(func() -> bool: return Profile.lingshi() == had - PRICE and str(_tr().call("can")) == ""), "晚到的那笔没自己对上")
	need(_st() == "ask" and _msg() == "" and _sent() == n + 1, "对上以后：%s「%s」发了 %d 条" % [_st(), _msg(), _sent() - n])
	await secs(0.7)
	need(page.get("_bal")[0] == float(had - PRICE), "弹窗还开着，顶上的余额没跟上")
	await click("no", 0.0)
	await secs(0.4)


## 办着的时候断线，等着的那条悄悄没了：重连以后按账号说话
func _dropped() -> void:
	var had := Profile.lingshi()
	var n := _sent()
	f.mute = true
	var m := await _buy()
	f.t.ready = false
	f.emit("state", {"state": "reconnecting"})
	await secs(0.1)
	_still_waiting("断线")
	need(bool(_tr().get("checking")), "断线以后没当成结果不明")
	f._do(m, {})
	f.mute = false
	f.t.ready = true
	f.round_no += 1
	f.scene("lobby")
	f.push()
	await _paid("断线重连", had, n, true)


## 断线时手上是个空账号，不能拿它说「这件已经不在了」；接上以后真没了才收起来
func _alive() -> void:
	f.push()
	await secs(0.2)
	var uid := str(Profile.stash()[0]["uid"])
	page.call("deal", {"title": "看看", "yes": "行", "items": [Item.of(Profile.stash()[0])], "send": ["set_lock", [uid, true]],
			"alive": func() -> bool: return Profile.stash().any(func(g: Dictionary) -> bool: return str(g.get("uid", "")) == uid)})
	await secs(0.4)
	f.mute = true
	await click("yes", 0.1)
	f.t.ready = false
	f.emit("state", {"state": "closed"})
	(_tr().get("_t") as Dictionary)["secs"] = 100.0      # 一直没接上，等满了放开界面
	await secs(0.3)
	f.mute = false
	need(not Profile.remote_ready() and _st() == "ask" and float(deal().get("_out")) < 0.0, "断线时弹窗自己收了，说的是「%s」" % page.get("_msg"))
	f.t.ready = true
	f.round_no += 1
	f.scene("lobby")
	f.push()
	await secs(0.3)
	need(_st() == "ask" and float(deal().get("_out")) < 0.0, "接上以后东西还在，弹窗却收了")
	var keep: Array = f.box["stash"].duplicate()
	f.box["stash"] = keep.filter(func(g: Dictionary) -> bool: return str(g.get("uid", "")) != uid)
	f.push()
	await secs(0.5)
	need(deal() == null and str(page.get("_msg")) == Trade.say("ITEM_MISSING"), "东西真没了，弹窗还开着")
	f.box["stash"] = keep
	f.push()
	await secs(0.2)


## 开页之前账号就冻着：自己去对，第一下点击就能办事
func _frozen_open() -> void:
	await shut_page()
	f.save_error("COMMIT_UNKNOWN")
	need(not Profile.remote_ready(), "账号该先冻着")
	var asks := _sent("refresh")
	await _show()
	need(bool(_tr().get("checking")) or Profile.remote_ready(), "开页时账号冻着，没去对账")
	need(await _until(func() -> bool: return Profile.remote_ready()) and _sent("refresh") == asks + 1, "该只重取一次，取了 %d 次" % (_sent("refresh") - asks))
	var had := Profile.lingshi()
	var n := _sent()
	await _buy()
	await _paid("冻着开页", had, n, false)
	# 页关了账号才冻住：手机总控那边一叫就去取，不管是哪种请求丢的
	await shut_page()
	f.save_error("COMMIT_UNKNOWN")
	asks = _sent("refresh")
	for i in 3:
		_act().call("retry_quest")
		await secs(0.2)
	need(Profile.remote_ready() and _sent("refresh") == asks + 1, "没页开着时没人解冻，取了 %d 次" % (_sent("refresh") - asks))


# ==================================================================== 真的没成：当场说，钱不动
func _fail() -> void:
	await _show()
	var had := Profile.lingshi()
	for c: String in ["LEVEL_LOCKED", "STASH_FULL", "INSUFFICIENT_LINGSHI", "RATE_LIMITED", "STALE_ACCOUNT"]:
		if deal() == null:
			await click("buy", 0.3)
			await secs(0.3)
		f.fail = c
		await click("yes", 0.05)
		await wait_deal()
		need(_st() == "ask" and _msg() == Trade.say(c) and not bool(_tr().get("checking")), "%s：该当场说，现在 %s「%s」" % [c, _st(), _msg()])
		await secs(0.2)
	need(Trade.say("STASH_FULL").contains("背包") and Trade.diff(Trade.snapshot(), Trade.snapshot().merged({"stash_cap": 70}, true))["note"] == "背包 70 格", "大厅里那只包该叫背包")
	var n := _sent()
	f.t.ready = false
	await click("yes", 0.05)
	need(_st() == "ask" and _msg() == Trade.say("OFFLINE") and _sent() == n, "断线该当场说，不发：%s「%s」" % [_st(), _msg()])
	f.t.ready = true
	need(Profile.lingshi() == had, "都没成，钱却少了 %d" % (had - Profile.lingshi()))
	deal().call("shut")


# ==================================================================== 没多没少的：挪、上锁、换
func _move() -> void:
	var tr := Trade.new()
	f.box["carry"] = []
	f.box["ring"] = []
	f._entry("hualong")[5] = 0       # 要觉醒两次，别顶到头
	f.push()
	await secs(0.1)
	var on := func(x: Dictionary) -> bool: return Gear.is_gear(x) and not Gear.unid(x) and Gear.ilv(x) <= 30 and str(x["slot"]) == "core"
	var put := str(Profile.stash()[Profile.stash().find_custom(on)]["uid"])
	# 做什么 / 觉醒碎片差多少。同一串走两遍：第一遍丢回执，第二遍先报没准信、紧接着又回了成
	var list := [["equip", [put], 0], ["set_lock", [put, true], 0], ["set_lock", [put, false], 0], ["unequip", [put], 0], ["pack", ["tool"], 0], ["unpack", [0], 0], ["to_ring", ["herb"], 0],
			["from_ring", [0], 0], ["wear_skin", ["gold"], 0], ["wear_skin", ["ice"], 0], ["weapon", ["sword"], 0], ["weapon", ["fist"], 0], ["awaken", ["hualong"], 1]]
	for lost: bool in [true, false]:
		for q: Array in list:
			var a: Array = (q[1] as Array).duplicate()
			if str(a[0]) in ["tool", "herb"]:
				a = [Profile.stash().find_custom(func(x: Dictionary) -> bool: return str(x["kind"]) == str(a[0]))]
			var had := [Profile.lingshi(), Profile.diamonds(), Profile.shards()]
			var n := _sent()
			if lost:
				f.land = "-"
			else:
				f.after = f.save_error.bind("COMMIT_UNKNOWN")
			var r := await _walk(tr, str(q[0]), a, lost)
			var what := "%s %s" % [q[0], "丢了回执" if lost else "先说没准信又说成了"]
			need(bool(r.get("ok")) and bool(r.get("late")) == lost, "%s：其实办成了，说的是「%s」" % [what, r.get("text")])
			need((r.get("gain", []) as Array).is_empty() and (r.get("lost", []) as Array).is_empty(), what + "：挪了个地方，写成得到了")
			need([Profile.lingshi(), Profile.diamonds()] == [had[0], had[1]] and (Profile.shards() < int(had[2])) == (int(q[2]) > 0) and _sent() == n + 1, what + "：钱动了，或者发了不止一条")
	# 真没办成的照样说没办成
	f.fail = "COMMIT_UNKNOWN"
	var no := await _walk(tr, "equip", [put], false)
	need(not bool(no.get("ok")) and str(no.get("code")) == "NOT_DONE" and Profile.gear().all(func(x: Dictionary) -> bool: return str(x["uid"]) != put), "没穿上却说「%s」" % no.get("text"))
	tr.close()


## 不开页，直接用交易服务办一笔，等到回执。lost = 回执丢了，马上当超时
func _walk(tr: Trade, op: String, args: Array, lost: bool) -> Dictionary:
	var got: Array = []
	var no := tr.run(op, args, func(r: Dictionary) -> void: got.append(r))
	need(no == "", "%s 没发出去：%s" % [op, no])
	var m := f.t.sent[-1]
	var t := 0.0
	while got.is_empty() and t < 6.0:
		await process_frame
		var dt := root.get_process_delta_time()
		t += dt
		if lost and f.land == "" and _act().call("pending_request_id") == str(m["requestId"]):
			_timeout(m)
		tr.tick(dt * 5.0)
	await process_frame
	return got[0] if not got.is_empty() else {}


# ==================================================================== 壳
func _shell() -> void:
	await _show()
	await _resize()
	await _swapped()
	await _tail()
	await _touch()
	await _hint()


func _size(v: Vector2i) -> void:
	root.size = v
	await secs(0.25)


## 弹窗开着、办着的时候改窗口大小：字和价钱都在，照样买得成，收起来以后底下按新的大小摆
func _resize() -> void:
	var was := root.size
	var to := Vector2i(was.x, roundi(was.y * 0.8)) if was.x < 1000 else Vector2i(roundi(was.x * 0.8), was.y)
	var had := Profile.lingshi()
	var n := _sent()
	await click("buy")
	await secs(0.3)
	var under := pane()
	await _size(to)
	need((under as Control).size.x * (under as Control).scale.x > (page.call("band") as Rect2).size.x - 0.5 and (under as Control).size.y * (under as Control).scale.y > (page.call("band") as Rect2).size.y - 0.5, "改了大小，垫在底下的那屏没撑满")
	need(pane() == under and str(deal().call("_of", "title", "")) == "买下" and int(deal().call("_cost")) == PRICE, "改了大小，弹窗成了空壳")
	await snap("resized", 0.1)
	await click("yes", 0.0)
	await _paid("改大小以后", had, n, false)
	await secs(0.1)
	need((pane() as Control).size == (page.call("band") as Rect2).size and not bool(page.get("_relay")), "弹窗收起以后，底下没按新的大小重摆")
	had = Profile.lingshi()
	n = _sent()
	f.lag = 0.5
	await _buy()
	await _size(was)
	_still_waiting("办着的时候改大小")
	await _paid("办着的时候改大小", had, n, false)
	f.lag = 0.12
	need((pane() as Control).size == (page.call("band") as Rect2).size, "改回来以后没重摆")
	var last: Control = (page.get("_btns") as Array)[0]
	need(absf(last.position.x + last.size.x - (page.get("_foot") as Control).size.x) < 1.0, "改大小以后页脚的按钮没跟着靠右")
	# 弹窗还问着的时候别处叫换屏：先收弹窗，不留一张问着旧屏的空壳；办着的时候等办完、收下再换
	await click("buy")
	await secs(0.3)
	var other := "b" if str(pane().get("key")) == "a" else "a"
	page.call("go", other)
	await secs(0.5)
	need(deal() == null and str(pane().get("key")) == other, "弹窗开着换了屏，弹窗还留着")
	page.call("go", "b" if other == "a" else "a")
	await secs(0.5)
	# 问不出要发什么的弹窗：收起来，不进到等里出不来
	page.call("deal", {"title": "空的", "word": "空／", "items": [], "send": func(_n: int) -> Variant: return null})
	await click("yes", 0.4)
	await secs(0.4)
	need(deal() == null and not bool(_tr().call("busy")), "空壳弹窗卡住了")


## 等回执的时候翻走了：账照样跟着变，旧那屏的收尾不跑，也不报错
func _swapped() -> void:
	for back: bool in [false, true]:
		var was := Gear.locked(Profile.gear()[0])
		f.lag = 0.7
		DemoPane.ends.clear()
		await click("lock", 0.3)
		page.call("go", "b")
		await secs(0.35)
		if back:
			page.call("go", "a")
		await wait_trade()
		await secs(0.1)
		need(Gear.locked(Profile.gear()[0]) != was and DemoPane.ends.is_empty(), "换屏以后回执到了：该只变账号，不跑旧屏的收尾 %s" % [DemoPane.ends])
		page.call("go", "a")
		await secs(0.4)
	f.lag = 0.12
	DemoPane.syncs = 0
	await click("lock", 0.3)
	await wait_trade()
	need(DemoPane.ends == [pane().get_instance_id()] and DemoPane.syncs == 1, "没换屏：收尾该跑一次，整屏只重读一遍，读了 %d 遍" % DemoPane.syncs)
	# 排着队的也一样：那屏走了就不跑
	var ran: Array = []
	page.call("late", func() -> void: ran.append("画"))
	page.call("idle", func() -> void: ran.append("闲"))
	page.call("go", "b")
	page.call("late", func() -> void: ran.append("新"))
	await secs(1.2)
	need(ran == ["新"], "排队的该只跑还在的那屏的：%s" % [ran])
	page.call("go", "a")
	await secs(0.4)
	# 屏没换，办事的那半页先没了；正被推走的旧屏临走又排了一件
	var half := Half.new()
	pane().add_child(half)
	f.lag = 0.5
	DemoPane.ends.clear()
	half.lock(page, str(Profile.gear()[0]["uid"]))
	half.free()
	await wait_trade()
	await secs(0.2)
	need(DemoPane.ends.is_empty(), "半页没了，它的收尾还在跑 %s" % [DemoPane.ends])
	half = Half.new()
	pane().add_child(half)
	page.call("go", "b")
	half.lock(page, str(Profile.gear()[0]["uid"]))
	await wait_trade()
	await secs(0.5)
	need(DemoPane.ends.is_empty(), "旧屏走的时候排的事还在跑 %s" % [DemoPane.ends])
	f.lag = 0.12
	# 换了一组页签的同一帧里又点到旧页签的位置：不认
	page.call("go", "c")
	need(str((page.call("_hit", (page.get("_head") as Control).position + (page.call("_seg_rect") as Rect2).position + Vector2(30.0, 30.0)) as Array)[0]) == "", "换组的那一帧还认旧页签")
	await secs(0.4)
	page.call("go", "a")
	await secs(0.4)
	# 上锁还在路上就点了买下：先说稍等，锁好以后这句自己收走，能接着买
	f.lag = 0.8
	await click("lock", 0.0)
	await click("buy", 0.05)
	await secs(0.3)
	await click("yes", 0.0)
	need(_st() == "ask" and _msg() == Trade.say("BUSY"), "上一笔还在路上：%s「%s」" % [_st(), _msg()])
	await wait_trade()
	need(_st() == "ask" and _msg() == "", "上一笔办完了，还写着「%s」" % _msg())
	f.lag = 0.12
	deal().call("shut")
	await secs(0.4)


## 双击「收下」、连按两下 Esc：第二下不穿到底下
func _tail() -> void:
	await _buy()
	await wait_deal()
	await ripe()
	var n := _sent()
	DemoPane.ends.clear()
	var at := where("yes")
	for i in 2:
		_mouse(at, true)
		await process_frame
		_mouse(at, false)
		await process_frame
	await secs(0.5)
	need(deal() == null and DemoPane.ends == ["buy"] and _sent() == n, "双击收下穿到底下去了 %s" % [DemoPane.ends])
	# 连点的第二下正好落在刚弹出来的「买下」上：不许当成要买
	await click("buy", 0.0)
	await secs(0.3)
	at = where("yes")
	_mouse(at, true)
	await secs(0.3)
	_mouse(at, false)
	await secs(0.1)
	need(_st() == "ask" and _sent() == n, "弹窗刚出来那一下就把钱花了：%s" % _st())
	for i in 2:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.pressed = true
		page.call("_input", e)
		await process_frame
	await secs(0.4)
	need(deal() == null and float(page.get("_closing")) < 0.0, "连按两下 Esc 把整页关了")
	# 开着弹窗时进了账，关掉以后顶上补上
	await click("buy", 0.0)
	await secs(0.3)
	f.row["lingshi"] = 50000
	f.push()
	await secs(0.1)
	await click("no", 0.0)
	await secs(1.4)
	need(page.get("_bal")[0] == 50000.0, "弹窗关掉以后顶上还是旧数 %s" % [page.get("_bal")])


func _finger(at: Vector2, on: bool, gone := false) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at * float(page.get("_k"))
	e.pressed = on
	e.canceled = gone
	page.call("_input", e)


## 手指按在按钮上时被系统收走（来电、上滑回桌面）：不算点
func _touch() -> void:
	var n := _sent()
	var at := where("lock")
	_finger(at, true)
	await process_frame
	_finger(at, false, true)
	await secs(0.4)
	need(_sent() == n and str(page.get("_down")) == "" and not bool(page.get("_held")), "页面上：被打断的那下算成点了")
	still("被打断以后")
	await click("buy", 0.0)
	await secs(0.1)
	await ripe()
	at = where("yes")
	_finger(at, true)
	await process_frame
	_finger(at, false, true)
	await secs(0.1)
	need(_sent() == n and _st() == "ask" and str(deal().get("_down")) == "-", "弹窗里：被打断的那下把交易发出去了")
	var had := Profile.lingshi()
	_finger(at, true)
	await process_frame
	_finger(at, false)
	await _paid("打断以后再点一次", had, n, false)


## 提示盖在页脚那句话上：不压按钮，不挡中间，弹完就走，走了以后不白画
func _hint() -> void:
	page.call("deny", "断线了，连上再试")
	await snap("deny_in", 0.05)
	await snap("deny", 0.35)
	var tip: Control = page.get("_tip")
	var btn: Control = (page.get("_btns") as Array)[2]
	need(tip.visible and tip.position.x + tip.size.x <= btn.position.x, "提示压到按钮上了")
	need((page.get("_info") as Control).self_modulate.a < 0.01, "底下那句说明没让开")
	still("提示")
	page.call("say", "很长的一句话".repeat(12))
	need(tip.position.x + tip.size.x <= btn.position.x, "长的提示压到按钮上了")
	page.call("say", "锁上了，卖不掉也喂不掉")
	await snap("say", 0.35)
	await secs(2.0)
	need(not tip.visible and (page.get("_info") as Control).self_modulate.a > 0.99, "提示没走干净")
	await snap("page", 0.0)
	await idle_draws("停着")
