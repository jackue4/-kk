extends "res://_tasks/metro/ui_case.gd"
## 联机交易自检（内存里的假传输，不连服、不写存档）：备战页和商店页同时开着，回执由自检一步一步地发，
## 证明只有「请求号对得上的那条确认」才改显示、才算成。单张页面的样子、各种原因码、逐个按钮在 _tasks/metro/{gear,pack,shop,boost,grow}_test.gd，这里不重复。
## 每一笔都走同一套（settle）：点下去只发一条、内容一字不差 → 账号先到，不许变 → 别人的回执，不许变 → 这笔的回执，才成 → 重发一遍，不许再算。
## 跑法（在 游戏源码 目录）：python -I _tasks/metro/run.py _tasks/net_local/gear/selftest.gd --head [-- --part=move|sell|room|skin|late|gone]
## 装备上身、鉴定、强化、校准、定制在 bay_selftest.gd；连真服务端的在 real_check.mjs。

const Lo := "res://scripts/loadout/lo_page.gd"
const Sh := "res://scripts/shop/sh_page.gd"
const Gear := preload("res://scripts/gear/gear.gd")
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Pack := preload("res://scripts/loadout/lo_pack.gd")
const SKIN := "gold"

var lo: Control                  # 备战
var sh: Control                  # 商店
var _n := 0                      # 查到第几条请求了


func cases() -> void:
	name_ = "trade"
	stock()
	need(f.bind(), "假账号没被收下")
	need(Profile.remote_ready() and Profile.lingshi() == 50000, "一上来账号就该就绪")
	f.auto = false
	await both_open("pack", "shop:tool")
	for k: String in ["move", "sell", "room", "skin", "late", "gone"]:
		if part in ["", k]:
			var t := Time.get_ticks_msec()
			await call(k)
			print("[trade] %s %.1f 秒 %d 帧" % [k, (Time.get_ticks_msec() - t) / 1000.0, Engine.get_process_frames()])
	finish()


## 全程没写过本机存档
func finish() -> void:
	need(not FileAccess.file_exists(Profile.path_override), "连着服务端却写了本机存档")
	f.unbind()


# ==================================================================== 底子
## 仓库：两种道具、两件价钱不一样的同种材料、另一种材料三件、两件晶石、一件上了锁的稀有，剩下拿普通装备垫到只空四格
func stock() -> void:
	f.row["lv"] = 36
	f.row["realm"] = 3
	f.row["lingshi"] = 50000
	var a := Items.herb(4)
	var b := Items.herb(4)
	a["value"] = 630
	b["value"] = 1134
	var lk := f.gear(2, "watch", "", 30, 4)
	lk["lk"] = true
	f.box["stash"] = [Items.tool("reveal"), Items.tool("rune"), a, b, Items.herb(1), Items.herb(1), Items.herb(1), Items.mat(2), Items.mat(2), lk]
	while f._free() > 4:
		f.box["stash"].append(f.gear(0, Gear.D.SLOTS[f._free() % 5], "", 20))
	f.box["gear"] = [f.gear(1, "badge", "", 30)]
	f.inh["owned"] = [["hualong", 5, 4, 3, 0.0, 0]]


## 两页一起开着：同一个账号两个入口，互相不许抢、一边办成另一边也要变
func both_open(a: String, b: String) -> void:
	open(Sh, b)
	sh = page
	open(Lo, a)
	lo = page
	for p: Control in [lo, sh]:
		p.set_process_input(false)      # 真鼠标不许进来，点击是直接叫 _input 的
	await secs(0.5)


## 翻到备战的哪一屏
func turn(tab: String) -> void:
	page = lo
	lo.call("_set_tab", tab)
	await secs(0.35)


func shelf(tab: String) -> void:
	page = sh
	sh.call("_set_tab", tab)
	await secs(0.35)


func stash_i(ok: Callable) -> int:
	return Profile.stash().find_custom(ok)


## 装备页格子里第几个
func tile(uid: String) -> String:
	return "g:%d" % (pane().get("_show") as Array).find_custom(func(e: Dictionary) -> bool: return e["uid"] == uid)


## 背包页里那一堆
func pile(it: Dictionary) -> String:
	return "it:%d" % int(pane().call("_index", Profile.stack_key(it)))


func box(key: String) -> Array:
	return Profile.data()[key]


func msg() -> String:
	return str(page.get("_msg"))


func waiting() -> bool:
	var md := deal()
	return bool((page.get("trade") as Object).call("busy")) and (md == null or str(md.get("st")) == "wait")


## 两页上能看见的数：余额、格数、随身、戒指、身上、战力、弹窗走到哪一步
func look() -> Array:
	var out := [Profile.lingshi(), Profile.diamonds(), Profile.remote_actions().view_revision(), Profile.remote_actions().snapshot().hash()]
	for p: Control in [lo, sh]:
		if not is_instance_valid(p):
			continue
		out.append(p.get("_bal")[0])
		out.append(p.get("_msg"))
		var md: Object = p.call("modal")
		out.append("" if md == null else str(md.get("st")))
		for k: String in ["_ring", "_carry", "_cap", "_ring_cap", "_power", "_unid", "_offer", "s"]:
			out.append(str(p.call("pane").get(k)).hash())
	return out


## 两页的余额都滚到账号里的数
func even(what: String) -> void:
	var t := 0.0
	while t < 5.0:
		if [lo, sh].all(func(p: Variant) -> bool: return not is_instance_valid(p) or p.get("_bal")[0] == float(Profile.lingshi())):
			return
		await process_frame
		t += root.get_process_delta_time()
	need(false, "%s：两页的余额没跟上 %d" % [what, Profile.lingshi()])


# ==================================================================== 一笔交易
## 点下去以后应该正好发出一条，内容一字不差，编号就是正在等的那个
func sent(what: String, act: Dictionary, op := "gear") -> Dictionary:
	await process_frame
	var l := f.t.sent.size() - _n
	_n = f.t.sent.size()
	need(l == 1, "%s：该发一条，发了 %d 条" % [what, l])
	if l < 1:
		return {}
	var m := f.t.sent[-1]
	need(str(m["op"]) == op and str(m["requestId"]) == Profile.remote_actions().pending_request_id(), "%s：不是正在等的那条" % what)
	need(m["action"] == act, "%s：发的内容不对 %s，该是 %s" % [what, m["action"], act])
	return m


func none(what: String) -> void:
	await process_frame
	need(f.t.sent.size() == _n, "%s：不该发请求，发了 %s" % [what, f.t.sent.slice(_n)])
	_n = f.t.sent.size()


## 发一条回执。id 不给就是这笔自己的
func tell(m: Dictionary, code := "OK", detail := {}, id := "") -> void:
	var r := {"version": 1, "requestId": id if id != "" else str(m["requestId"]), "code": code, "recoveryId": f.round_no, "revision": f.rev}
	if str(m["op"]) == "inherit" and code == "OK":
		r["inherit"] = detail
	f.emit("game:account-result", r)


## 服务端把账记了，账号先到。返回传承那条线的明细
func book(what: String, m: Dictionary) -> Dictionary:
	var d := {"op": ""}
	if str(m["op"]) != "refresh":
		var no := f._do(m, d)
		need(no == "", "%s：假服务端不认 %s" % [what, no])
	f.push(str(m["requestId"]))
	return d


## 走完一笔。mid 在确认前的空当里做（换选中、点另一个入口…），做完再看还是没变
func settle(what: String, m: Dictionary, mid := Callable()) -> void:
	if m.is_empty():
		return
	await even(what)
	if mid.is_valid():
		await mid.call()
	var was := look()
	need(waiting(), "%s：发出去了却没在等" % what)
	var d := book(what, m)
	await secs(0.06)
	need(look() == was and waiting(), "%s：回执没到，显示就变了" % what)
	tell(m, "OK", d, "0".repeat(32))
	await secs(0.03)
	need(look() == was and waiting(), "%s：别人的回执也认了" % what)
	tell(m, "OK", d)
	need(not waiting() and (deal() == null or str(deal().get("st")) == "done"), "%s：确认到了却没算成" % what)
	need(Profile.lingshi() == int(f.row["lingshi"]) and Profile.stash().size() == (f.box["stash"] as Array).size(), "%s：和服务端的账对不上" % what)
	var now := Profile.remote_actions().view_installs()
	tell(m, "OK", d)
	need(Profile.remote_actions().view_installs() == now, "%s：同一条回执又算了一遍" % what)


## 弹窗里问过才发：先看钱数，点下去之前一条都没发
func asked(what: String, cost: int, title := "") -> void:
	await secs(0.32)
	await none(what + "还没点确认")
	var md := deal()
	need(md != null and str(md.get("st")) == "ask", "%s：没有先问" % what)
	if md == null:
		return
	need(int(md.call("_cost")) == cost, "%s：弹窗写的钱是 %d，该是 %d" % [what, int(md.call("_cost")), cost])
	if title != "":
		need(str(md.call("_of", "title", "")) == title, "%s：标题是「%s」" % [what, md.call("_of", "title", "")])


## 成了的那面写的数来自回执
func told(what: String, credits: int, line := "") -> void:
	var r: Dictionary = deal().get("receipt")
	need(bool(r.get("ok")) and int(r["credits"]) == credits, "%s：回执写的是 %s，该是 %d" % [what, r.get("credits"), credits])
	if line != "":
		need(str((deal().get("_res") as Dictionary)["line"]) == line, "%s：写的是「%s」，该是「%s」" % [what, (deal().get("_res") as Dictionary)["line"], line])


func take(what: String) -> void:
	await click("yes", 0.35)
	await secs(0.3)
	need(deal() == null, "%s：收下以后弹窗没关" % what)
	await none(what + "收下")


## 这笔在路上时点另一个入口：只提示稍等，一条都不发
func poke(other: Control, id: String) -> void:
	var me := page
	page = other
	page.set("_msg", "")
	await click(id, 0.05)
	await none("在路上时点另一页的 %s" % id)
	need(msg() == Trade.say("BUSY"), "在路上时点另一页的 %s，该说稍等，说的是「%s」" % [id, msg()])
	page.set("_msg", "")
	page = me


# ==================================================================== 买，挪格子
func move() -> void:
	need(lo.call("tab_key") == "pack", "从背包进来没到背包，到了 %s" % lo.call("tab_key"))
	page = sh
	var rev := f.rev
	# 要四张，服务端只给两张：说的是真到手的和真花掉的
	await click("g:0", 0.1)
	await secs(0.3)
	await click("n:max", 0.05)
	need(int(deal().get("n")) == 4, "仓库空四格，最多该选四张，现在 %d" % int(deal().get("n")))
	await asked("买寻宝符", 640 * 4)
	await click("yes", 0.05)
	var m := await sent("买寻宝符", {"op": "buy", "sku": "reveal", "quantity": 4})
	m["action"]["quantity"] = 2
	page = lo
	await click(pile(Items.tool("reveal")), 0.05)
	page = sh
	await settle("买寻宝符", m, poke.bind(lo, "carry"))
	told("买寻宝符", -1280, "只放得下 2 张，花了 1,280 信用点")
	need(Profile.lingshi() == 50000 - 1280 and f.rev == rev + 1, "钱没扣对")
	await take("买寻宝符")
	await even("买寻宝符")
	# 仓库、随身、戒指之间挪：带下标和看到的版本，不花钱
	page = lo
	var tool := func(it: Dictionary) -> bool: return str(it.get("use", "")) == "reveal"
	var herb := func(it: Dictionary) -> bool: return str(it["kind"]) == "herb" and int(it["region"]) == 1
	for o: Array in [["带上道具", "carry", "pack", tool, "stash", "carry"], ["放回道具", "in:4", "unpack", tool, "carry", "stash"],
			["放进戒指", "ring", "to-ring", herb, "stash", "ring"], ["拿出戒指", "in:0", "from-ring", herb, "ring", "stash"]]:
		if o[4] == "stash":
			await click(pile(Items.tool("reveal") if o[3] == tool else Items.herb(1)), 0.25)
		var at: int = box(o[4]).find_custom(o[3])
		var had := [Profile.lingshi(), box(o[5]).size()]
		await click(o[1], 0.3)
		m = await sent(o[0], {"op": o[2], "index": at, "revision": f.rev})
		await settle(o[0], m)
		need([Profile.lingshi(), box(o[5]).size()] == [had[0], int(had[1]) + 1], "%s：没挪过去，或者动了钱" % o[0])
		need((pane().get("_carry") as Array).size() == Profile.carry().size() and (pane().get("_ring") as Array).size() == Profile.ring().size(), "%s：背包页没跟上" % o[0])


# ==================================================================== 卖
func sell() -> void:
	await turn("pack")
	# 同一种、价钱不一样的两件：加起来报价，先问再卖
	var a := Items.herb(4)
	var i := stash_i(func(it: Dictionary) -> bool: return Profile.stack_key(it) == Profile.stack_key(a))
	await click(pile(a), 0.1)
	await click("sell", 0.2)
	await asked("卖一堆", -1764)
	var had := Profile.lingshi()
	await click("yes", 0.05)
	var m := await sent("卖一堆", {"op": "sell", "revision": f.rev, "picks": [[i, 2]]})
	await settle("卖一堆", m)
	told("卖一堆", 1764, "%s 2 件" % str(a["name"]))
	need(Profile.lingshi() == had + 1764, "卖一堆：钱没到")
	await take("卖一堆")
	await even("卖一堆")
	# 只卖一件：从三件里拿走一件
	var h := Items.herb(1)
	i = stash_i(func(it: Dictionary) -> bool: return Profile.stack_key(it) == Profile.stack_key(h))
	await click(pile(h), 0.1)
	await click("sell", 0.2)
	await secs(0.3)
	deal().call("_set_n", 1)
	await asked("卖一件", -int(h["value"]))
	await click("yes", 0.05)
	m = await sent("卖一件", {"op": "sell", "revision": f.rev, "picks": [[i, 1]]})
	await settle("卖一件", m)
	told("卖一件", int(h["value"]))
	await take("卖一件")
	# 卖道具：一上来只选一张
	var t := Items.tool("rune")
	i = stash_i(func(it: Dictionary) -> bool: return str(it.get("use", "")) == "rune")
	await click(pile(t), 0.1)
	await click("sell", 0.2)
	await asked("卖道具", -int(t["value"]))
	await click("yes", 0.05)
	m = await sent("卖道具", {"op": "sell", "revision": f.rev, "picks": [[i, 1]]})
	await settle("卖道具", m)
	told("卖道具", int(t["value"]))
	await take("卖道具")
	# 材料全卖：每种一项，一条请求
	var picks: Array = Pack.mat_picks(Profile.stash())
	var sum := Trade.sell_value(Profile.stash(), picks)
	need(picks.size() == 2 and sum > 0, "剩下的材料该是两种 %s" % [picks])
	await click("mats", 0.2)
	await asked("材料全卖", -sum)
	await click("yes", 0.05)
	m = await sent("材料全卖", {"op": "sell", "revision": f.rev, "picks": picks})
	await settle("材料全卖", m)
	told("材料全卖", sum, "4 件材料")
	need(Profile.stash().all(func(it: Dictionary) -> bool: return str(it["kind"]) in ["gear", "tool"]), "材料没卖干净")
	await take("材料全卖")
	# 上了锁的卖不掉，一条都不发
	var lk := str(Profile.stash()[stash_i(func(it: Dictionary) -> bool: return bool(it.get("lk", false)))]["uid"])
	await turn("gear:" + lk)
	lo.set("_msg", "")
	await click("sell", 0.1)
	await none("卖上了锁的")
	need(msg().contains("解锁") and deal() == null, "上了锁的该说先解锁，说的是「%s」" % msg())
	# 批量卖：普通的一把全选，再去掉一件；锁着的点不进去
	await turn("sell")
	await click("k:q0", 0.1)
	var ids: Array = (pane().get("_pick") as Dictionary).keys()
	need(ids.size() > 30 and not ids.has(lk), "普通的该全选上，选了 %d 件" % ids.size())
	await click(tile(str(ids[0])), 0.05)
	await click(tile(lk), 0.05)
	ids = (pane().get("_pick") as Dictionary).keys()
	need(not ids.has(lk), "锁着的选进去了")
	sum = int(pane().call("_worth", ids))
	await click("sold", 0.1)
	await asked("批量卖", -sum, "卖掉 %d 件" % ids.size())
	had = Profile.lingshi()
	var left := Profile.stash().size() - ids.size()
	await click("yes", 0.05)
	var at: Array = ids.map(func(u: String) -> int: return Profile.find_uid("stash", u))
	at.sort()
	m = await sent("批量卖", {"op": "sell", "revision": f.rev, "picks": at.map(func(j: int) -> Array: return [j, 1])})
	await settle("批量卖", m)
	told("批量卖", sum, "%d 件换来的" % ids.size())
	need(Profile.lingshi() == had + sum and Profile.stash().size() == left and Profile.find_uid("stash", lk) >= 0, "批量卖：钱、件数或者锁着的那件不对")
	await take("批量卖")
	await even("批量卖")


# ==================================================================== 扩容
func room() -> void:
	var cap := Profile.stash_cap()
	f.row["lingshi"] = 100
	f.push()
	await turn("pack")
	await click("grow", 0.1)
	await asked("没钱扩仓库", Econ.stash_price(cap))
	await click("yes", 0.05)
	await none("没钱扩仓库")
	need(str(deal().get("st")) == "ask" and str(deal().call("why")).begins_with("差 "), "没钱扩仓库：该写差多少")
	# 钱到了，同一张弹窗就能按
	f.row["lingshi"] = 90000
	f.push()
	await secs(0.1)
	need(str(deal().call("why")) == "", "钱到了弹窗还不让按：%s" % deal().call("why"))
	await click("no", 0.05)
	await secs(0.3)
	await even("开着弹窗时进账，关掉以后")
	f.push()                         # 上面那条没过时，别连累下面几条
	for o: Array in [["扩仓库", "grow", {"op": "upgrade-stash", "cap": cap}, Econ.stash_price(cap), "现在能放 %d 格" % (cap + 10)],
			["扩戒指", "ring_up", {"op": "upgrade-ring", "cap": 1}, Econ.ring_price(1), "现在能放 2 格"]]:
		await click(o[1], 0.2)
		await asked(o[0], o[3])
		var had := Profile.lingshi()
		await click("yes", 0.05)
		var m := await sent(o[0], o[2])
		await settle(o[0], m)
		told(o[0], -int(o[3]), o[4])
		need(Profile.lingshi() == had - int(o[3]), "%s：扣的钱不对" % o[0])
		await take(o[0])
	need(Profile.stash_cap() == cap + 10 and int(pane().get("_cap")) == cap + 10, "仓库没扩")
	need(Profile.ring_cap() == 2 and int(pane().get("_ring_cap")) == 2, "戒指没扩")
	# 下一回写的是下一档的价钱
	await click("grow", 0.3)
	await asked("再扩一次", Econ.stash_price(cap + 10))
	await click("no", 0.05)
	await secs(0.3)
	await none("不扩了")
	await even("扩容")


# ==================================================================== 剑光，传承升级
func skin() -> void:
	f.row["lingshi"] = 60000
	f.push()
	await turn("grow:hualong:stats")
	await shelf("shop:blade")
	await click("skin:" + SKIN, 0.1)
	await click("act:" + SKIN, 0.3)
	await asked("买剑光", Econ.skin_price(SKIN))
	await click("yes", 0.05)
	var m := await sent("买剑光", {"op": "buy-skin", "id": SKIN})
	await settle("买剑光", m, func() -> void: await poke(lo, "train"))
	told("买剑光", -Econ.skin_price(SKIN))
	need(Trade.Ws.owned(SKIN) and Trade.Ws.worn() == SKIN, "买下就该换上")
	await take("买剑光")
	# 换一把不花钱，也要等确认
	await click("skin:aurora", 0.3)
	await click("act:aurora", 0.3)
	m = await sent("换剑光", {"op": "wear-skin", "id": "aurora"})
	await settle("换剑光", m)
	need(Trade.Ws.worn() == "aurora" and Profile.lingshi() == 60000 - Econ.skin_price(SKIN), "换剑光：没换上，或者花了钱")
	# 传承升级：选两份，一条请求
	page = lo
	await click("feed+", 0.2)
	await click("train", 0.1)
	m = await sent("传承升级", {"op": "train", "id": "hualong", "n": 2}, "inherit")
	var was := Store.owned("hualong")
	need(int(was["cnt"]) == 4, "升级还没确认，份数先动了")
	await settle("传承升级", m)
	var now := Store.owned("hualong")
	need(int(now["cnt"]) == 2 and (int(now["lv"]) > int(was["lv"]) or float(now["xp"]) > float(was["xp"])), "传承升级：%s → %s" % [was, now])
	need(Profile.lingshi() == 60000 - Econ.skin_price(SKIN), "传承升级不该花信用点")


# ==================================================================== 没等到准信，服务端说不行
func late() -> void:
	f.row["lingshi"] = 50000
	f.push()
	await turn("pack")
	await shelf("shop:tool")
	# 说不行：弹窗还在，什么都没动
	await click("g:0", 0.2)
	await asked("被拒", 640)
	await click("yes", 0.05)
	var m := await sent("被拒", {"op": "buy", "sku": "reveal", "quantity": 1})
	var was := [Profile.lingshi(), Profile.stash().size()]
	tell(m, "RATE_LIMITED")
	need(str(deal().get("st")) == "ask" and str(deal().get("_msg")) == Trade.say("RATE_LIMITED") and [Profile.lingshi(), Profile.stash().size()] == was, "被拒：该留在弹窗里说原因")
	# 结果不明：不说成、不说败；从哪个入口点都只去对账，不会再花一次
	for ok: bool in [true, false]:
		await click("yes", 0.3)
		m = await sent("结果不明", {"op": "buy", "sku": "reveal", "quantity": 1})
		was = [Profile.lingshi(), Profile.stash().size()]
		if ok:
			f._do(m, {})
		tell(m, "COMMIT_UNKNOWN")
		need(str(deal().get("st")) == "wait" and bool(deal().get("_checking")) and [Profile.lingshi(), Profile.stash().size()] == was, "结果不明：该写正在核对")
		tell(m)
		need(str(deal().get("st")) == "wait", "结果不明以后才来的确认不能直接算成")
		page = lo
		await click(pile(Items.tool("reveal")), 0.02)
		await click("carry", 0.05)
		page = sh
		await secs(0.05)
		need(where("yes") == Vector2.INF, "正在核对时「买下」还点得动")
		var more := f.t.sent.slice(_n)
		_n = f.t.sent.size()
		need(more.size() == 1 and str(more[0]["op"]) == "refresh", "结果不明时该只发一条对账，发了 %s" % [more])
		if more.is_empty():
			return
		# 对账那份到了：账动过就是成了，没动就是没成。写的数是账上的差
		book("对账", more[0])
		tell(more[0])
		if ok:
			need(str(deal().get("st")) == "done" and bool((deal().get("receipt") as Dictionary)["late"]), "对完账：买成了却没说")
			told("对完账", -640)
			await take("对完账")
			await click("g:0", 0.3)
			await secs(0.3)
		else:
			need(str(deal().get("st")) == "ask" and str(deal().get("_msg")) == Trade.say("NOT_DONE") and [Profile.lingshi(), Profile.stash().size()] == was, "对完账：没买成该说没办成，钱不动")
	await click("no", 0.1)
	await secs(0.3)
	await none("结果不明以后")
	await even("对完账")


# ==================================================================== 走开、关页、整页没了
func gone() -> void:
	f.row["lingshi"] = 50000
	f.push()
	await even("走开之前")
	# 换了一屏才等到确认：账照记，不冒旧的成功话
	var g := str(Profile.stash()[stash_i(func(it: Dictionary) -> bool: return str(it["kind"]) == "gear" and not bool(it["lk"]))]["uid"])
	await turn("gear:" + g)
	await click("lock", 0.2)
	var m := await sent("上锁", {"op": "gear-lock", "uid": g, "on": true})
	await turn("pack")
	await secs(0.2)
	lo.set("_msg", "")
	await settle("换屏以后上锁", m)
	need(msg() == "" and bool(Profile.stash()[Profile.find_uid("stash", g)]["lk"]), "换了屏还冒旧的话「%s」，或者没锁上" % msg())
	# 关掉这页才等到确认：账照记，另一页跟着变
	await click(pile(Items.tool("reveal")), 0.1)
	await click("carry", 0.2)
	m = await sent("带上道具", {"op": "pack", "index": stash_i(func(it: Dictionary) -> bool: return str(it.get("use", "")) == "reveal"), "revision": f.rev})
	var free := int((sh.call("pane").get("s") as Dictionary)["free"])
	var n := Profile.carry().size()
	lo.call("close")
	await secs(0.35)
	need(not is_instance_valid(lo), "备战页没关掉")
	book("关页", m)
	need(Profile.carry().size() == n, "关页：回执没到就变了")
	tell(m)
	need(Profile.carry().size() == n + 1 and int((sh.call("pane").get("s") as Dictionary)["free"]) >= free, "关页：账没记上，或者商店没跟上")
	# 买装备时整页没了（切图、断线重进）：不报错，账照记，重新开的页是新数
	page = sh
	await shelf("shop:gear")
	await click("g:0", 0.1)
	await asked("买装备", Econ.shop_gear_price(0, 36))
	await click("yes", 0.05)
	m = await sent("买装备", {"op": "buy", "sku": "gear:0:badge", "quantity": 1})
	n = Profile.stash().size()
	sh.free()
	book("整页没了", m)
	tell(m)
	need(Profile.stash().size() == n + 1 and Profile.lingshi() == 50000 - Econ.shop_gear_price(0, 36), "整页没了：账没记上")
	await both_open("pack", "shop:gear")
	await even("重新开")
	need(int((sh.call("pane").get("s") as Dictionary)["free"]) == Trade.free_slots() and (lo.call("pane").get("_carry") as Array).size() == Profile.carry().size(), "重新开的页不是新数")
	await none("重新开")
