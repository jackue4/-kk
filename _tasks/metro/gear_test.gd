extends "res://_tasks/metro/ui_case.gd"
## 备战 · 装备自检。--part=look 只看样子 / act 穿脱锁鉴定卖 / edge 满仓没钱等级不够什么都没有 / real 挂在真的备战页里走一遍 / 空着 = 都跑
## 前三段挂在一个只有这一屏的假页里：别的屏正改到一半时也能单独验

const Data := preload("res://scripts/loadout/lo_data.gd")
const Gear := Data.Gear
const Pane := preload("res://scripts/metro/mt_pane.gd")


class OnePage:
	extends "res://scripts/metro/mt_page.gd"
	func first() -> Array:
		return ["gear", {}]
	func tabs_of(_k: String) -> Array:
		return [["hub", "搭配"], ["gear", "装备"], ["pack", "背包"]]
	func make(k: String) -> Pane:
		return (load("res://scripts/loadout/lo_gear.gd") as GDScript).new() if k == "gear" else Pane.new()
	func on_back() -> void:
		go("gear", {"uid": "back"})
	func to_shop(cat := "") -> void:
		leave_to("shop:" + cat)


func cases() -> void:
	name_ = "gear"
	need(f.bind(), "假账号没被收下")
	if part in ["", "look"]:
		await _look()
	if part in ["", "act"]:
		await _act()
	if part in ["", "edge"]:
		await _edge()
	if part in ["", "real"]:
		await _real()
	f.unbind()


func _start(arg := {}) -> void:
	page = OnePage.new()
	root.add_child(page)
	page.call("go", "gear", arg)


## 格子里第一件合条件的
func _find(ok: Callable) -> int:
	return (pane().get("_show") as Array).find_custom(ok)


func _cur() -> Dictionary:
	return pane().call("_cur")


func _pick(what: String, ok: Callable) -> void:
	var i := _find(ok)
	need(i >= 0, "没有" + what)
	if i >= 0 and i != int((pane().get("_g") as Object).get("sel")):
		await click("g:%d" % i, 0.1)


func _esc() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	page.call("_input", e)


func _btn(id: String) -> bool:
	return (pane().call("actions") as Array).any(func(e: Array) -> bool: return str(e[0]) == id)


func _look() -> void:
	f.rich()
	f.push()
	_start()
	for i in 6:
		await snap("enter%d" % i, 0.05)
	await snap("page")
	still("进场")
	await idle_draws("装备")
	await _pick("金的", func(e: Dictionary) -> bool: return int(e["q"]) == 4 and not e["unid"])
	await snap("turn0", 0.03)
	await snap("turn1", 0.05)
	await snap("gold")
	still("换一件")
	await _pick("紫的", func(e: Dictionary) -> bool: return int(e["q"]) == 3 and not e["unid"] and not e["worn"])
	await snap("epic")
	await _pick("没鉴定的", func(e: Dictionary) -> bool: return e["unid"] and int(e["q"]) >= 2)
	await snap("unid")
	await _pick("白的", func(e: Dictionary) -> bool: return int(e["q"]) == 0 and not e["unid"])
	await snap("plain")
	await click("s:watch")
	await snap("slot0", 0.1)
	await snap("slot")
	still("换部位")
	await click("s:")
	await click("f:2")
	await snap("blue")
	await click("f:2")
	# 这个部位没有这一档的：纸上说一声，右边还是原来那件
	await click("s:watch")
	var none := range(5).filter(func(q: int) -> bool: return not (pane().get("_show") as Array).any(func(e: Dictionary) -> bool: return int(e["q"]) == q))
	need(not none.is_empty(), "腕表五档都有，拍不到空的")
	if not none.is_empty():
		var uid := str(_cur()["uid"])
		await click("f:%d" % none[0])
		await snap("noq")
		need((pane().get("_show") as Array).is_empty() and str(_cur()["uid"]) == uid, "筛空了把右边那件弄丢了")
		await click("f:%d" % none[0])
	await click("s:")
	await click("multi")
	await snap("multi0", 0.08)
	await click("k:q0")
	await click("k:same")
	await snap("multi")
	still("批量卖")
	await idle_draws("批量卖")
	await click("sold")
	await snap("sellask")
	await click("no")
	await click("done")
	await click("s:glove")
	# 断线：能动账号的按钮都收起来，连上又回来
	f.scene("raid")
	await secs(0.7)
	need(where("off") == Vector2.INF and where("sell") == Vector2.INF and str(page.get("_foot_s")).begins_with("断线"), "断线了按钮还能点")
	await snap("offline", 0.1)
	f.scene("lobby")
	f.push()
	await secs(0.7)
	need(where("off") != Vector2.INF, "连上了按钮没回来")
	await shut_page()


func _act() -> void:
	f.box = {"stash": [], "gear": [], "ring": [], "carry": []}
	f.rich()
	f.push()
	_start({"slot": "glove"})
	await secs(0.9)
	need(str(pane().get("_slot")) == "glove" and str(_cur()["slot"]) == "glove" and bool(_cur()["worn"]), "没翻到手套")
	# 穿：旧的回仓库，换上的那件排第一
	var was := str(_cur()["uid"])
	await _pick("能穿的手套", func(e: Dictionary) -> bool: return not e["worn"] and not e["unid"] and int(e["need"]) == 0)
	var uid := str(_cur()["uid"])
	need(_btn("wear"), "没有穿上")
	await click("wear")
	await wait_trade()
	await snap("fly0", 0.05)
	await snap("fly1", 0.08)
	await snap("fly2", 0.12)
	await snap("tell", 0.3)
	need(bool(_cur()["worn"]) and str(_cur()["uid"]) == uid and not bool((pane().get("_by") as Dictionary)[was]["worn"]), "没穿上")
	still("穿上", func(c: Control) -> bool: return c.size.y == 70.0)
	# 脱
	await click("off")
	await wait_trade()
	await snap("off", 0.15)
	need(not bool(_cur()["worn"]) and Data.worn("glove").is_empty(), "没脱下")
	await secs(2.0)
	still("脱下")
	# 锁：锁上以后卖不了，点卖出只提示
	await click("lock")
	await wait_trade()
	need(Gear.locked(_cur()["it"]), "没锁上")
	await click("sell")
	await secs(0.1)
	need(deal() == null and str(page.get("_msg")).contains("解锁"), "锁着的也能卖")
	await snap("locked", 0.1)
	await click("lock")
	await wait_trade()
	need(not Gear.locked(_cur()["it"]), "没解锁")
	# 等锁的回执时换了一件：不许在新选的这件头上说「锁上了」
	var first := str(_cur()["uid"])
	f.lag = 0.6
	await click("lock")
	await _pick("另一件", func(e: Dictionary) -> bool: return str(e["uid"]) != first)
	page.set("_msg", "")
	await wait_trade()
	await secs(0.2)
	need(str(_cur()["uid"]) != first and str(page.get("_msg")) == "" and Gear.locked(Data.find(first)), "换了选中还在说锁上了：" + str(page.get("_msg")))
	f.lag = 0.12
	await _pick("刚才那件", func(e: Dictionary) -> bool: return str(e["uid"]) == first)
	await click("lock")
	await wait_trade()
	need(not Gear.locked(_cur()["it"]), "那件没解开")
	# 限流：锁没变，说清楚
	f.fail = "RATE_LIMITED"
	await click("lock")
	await wait_trade()
	need(not Gear.locked(_cur()["it"]) and str(page.get("_msg")) == Trade.say("RATE_LIMITED"), "限流没说清")
	# 单件卖
	var money := Profile.lingshi()
	uid = str(_cur()["uid"])
	var v := int(_cur()["it"]["value"])
	await click("sell")
	await snap("sell1")
	await click("no")
	await secs(0.4)
	need(deal() == null and Profile.lingshi() == money, "算了也卖了")
	await click("sell")
	await click("yes")
	await wait_deal()
	need(Profile.lingshi() == money + v and Data.find(uid).is_empty() and str(_cur()["uid"]) != uid, "单件没卖掉")
	await snap("sold1")
	await click("yes")
	await secs(0.5)
	# 鉴定：花钱的走弹窗，免费的点了就开
	await click("s:")
	await _pick("要花钱鉴定的", func(e: Dictionary) -> bool: return e["unid"] and int(e["q"]) >= 2)
	money = Profile.lingshi()
	uid = str(_cur()["uid"])
	await click("ident")
	await snap("ident")
	await click("yes")
	await wait_deal()
	need(str(deal().get("st")) == "done" and Profile.lingshi() < money and not Gear.unid(Data.find(uid)), "没鉴定成")
	await snap("shown")
	await click("yes")
	await secs(0.5)
	need(str(_cur()["uid"]) == uid and not bool(_cur()["unid"]), "鉴定完没停在那件上")
	await _pick("免费鉴定的", func(e: Dictionary) -> bool: return e["unid"] and int(e["q"]) <= 1)
	money = Profile.lingshi()
	uid = str(_cur()["uid"])
	await click("ident")
	await wait_trade()
	need(deal() == null and Profile.lingshi() == money and not Gear.unid(Data.find(uid)), "免费的没直接开")
	await snap("free", 0.1)
	# 全部鉴定
	await click("all")
	await snap("all")
	await click("yes")
	await wait_deal()
	need(int(pane().get("_unid")) == 0 and str(deal().get("st")) == "done", "没全鉴定")
	await snap("allshown")
	await click("yes")
	await secs(0.5)
	need(not _btn("all"), "都鉴定完了还让全部鉴定")
	# 批量卖：挑、取消、卖、留在多选
	await click("multi")
	await click("k:q1")
	var n := (pane().get("_pick") as Dictionary).size()
	need(n > 0, "没挑中精良")
	await click("k:q1")
	need((pane().get("_pick") as Dictionary).is_empty(), "没取消")
	await click("k:q0")
	await click("k:same")
	n = (pane().get("_pick") as Dictionary).size()
	var bad_ := _find(func(e: Dictionary) -> bool: return pane().call("_why", e) != "")
	await click("g:%d" % bad_)
	await secs(0.1)
	need((pane().get("_pick") as Dictionary).size() == n and str(page.get("_msg")) != "", "穿着的也挑中了")
	await snap("cant", 0.1)
	money = Profile.lingshi()
	v = pane().call("_worth", (pane().get("_pick") as Dictionary).keys())
	var had := (pane().get("_all") as Array).size()
	# 弹窗开着时库存变了：第一次拦住，再点一次成
	await click("sold")
	f.after = func() -> void: f.push()
	await click("yes")
	await wait_deal()
	need(str(deal().get("st")) == "ask" and Profile.lingshi() == money, "库存变了没拦住")
	await snap("stale", 0.2)
	await click("yes")
	await wait_deal()
	need(Profile.lingshi() == money + v and (pane().get("_all") as Array).size() == had - n, "没卖掉 %d 件" % n)
	await snap("sold")
	await click("yes")
	await secs(0.5)
	need(bool(pane().get("_sell")) and (pane().get("_pick") as Dictionary).is_empty(), "卖完没留在多选")
	await snap("after")
	await click("done")
	await secs(0.4)
	need(not bool(pane().get("_sell")), "没退出多选")
	# 别处把选中的那件弄没了：自己换一件
	uid = str(_cur()["uid"])
	for k: String in ["stash", "gear"]:
		f.box[k] = (f.box[k] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("uid", "")) != uid)
	f.push()
	await secs(0.2)
	need(not _cur().is_empty() and str(_cur()["uid"]) != uid, "选中的没了没换")
	await shut_page()


func _edge() -> void:
	# 满仓：脱不下来，给条出路
	f.box = {"stash": [], "gear": [], "ring": [], "carry": []}
	f.rich()
	while Profile.stash_slots(f.box["stash"]) < int(f.row["stash_cap"]):
		f.box["stash"].append(f.gear(0, "badge", "", 60))
	f.push()
	_start({"slot": "badge"})
	await secs(0.9)
	await click("off")
	await snap("full")
	need(deal() != null and str(deal().call("why")) != "", "满仓没拦住")
	await click("fix")
	await secs(0.8)
	need(str(pane().get("key")) == "pack", "没去背包")
	page.call("go", "gear", {"slot": "badge"})
	await secs(0.8)
	# 等级不够
	await _pick("穿不上的", func(e: Dictionary) -> bool: return int(e["need"]) == 60)
	need(not _btn("wear") and str((pane().call("actions") as Array)[0][1]) == "60 级能穿", "等级不够没说清")
	await snap("lv")
	# 一笔最多 60 件
	f.row["stash_cap"] = 120
	for i in 60:
		f.box["stash"].append(f.gear(0, "badge", "", 10))
	f.push()
	await click("multi")
	await click("k:q0")
	need((pane().get("_pick") as Dictionary).size() == 60 and str(page.get("_msg")).contains("60"), "没卡在 60 件 %d %s" % [(pane().get("_pick") as Dictionary).size(), page.get("_msg")])
	await snap("sixty")
	# 扩到头了还是满的：不再叫人去扩容，直接去卖
	await click("done")
	await _pick("穿着的", func(e: Dictionary) -> bool: return e["worn"])
	await click("off")
	await snap("top")
	await click("fix")
	await secs(0.5)
	need(bool(pane().get("_sell")) and str(pane().get("key")) == "gear", "扩到头了没去卖")
	# 没钱鉴定
	f.row["lingshi"] = 0
	f.push()
	await click("done")
	await click("s:")
	await _pick("要花钱鉴定的", func(e: Dictionary) -> bool: return e["unid"] and int(e["q"]) >= 2)
	await click("ident")
	await snap("poor")
	await click("fix")
	await secs(0.5)
	need(bool(pane().get("_sell")), "没去卖东西")
	await shut_page()
	# 直接进多选
	_start({"sell": true})
	await secs(0.9)
	need(bool(pane().get("_sell")), "没直接进多选")
	await shut_page()
	# 新号：什么都没有，能领补给
	f.box = {"stash": [], "gear": [], "ring": [], "carry": []}
	f.fresh(7)
	f.push()
	_start()
	await snap("none", 1.0)
	still("空的")
	await idle_draws("空的")
	await click("s:core")
	await snap("none_core")
	need(where("shop") == Vector2.INF, "商店还没开就叫人去")
	await click("s:")
	await click("kit")
	await wait_trade()
	await snap("kit")
	need((pane().get("_on") as Dictionary).size() == 2, "补给没领到")
	f.row["lv"] = 14
	f.push()
	await click("s:core")
	await snap("none_shop")
	await click("shop")
	await secs(0.5)
	need(not is_instance_valid(page), "没去商店")


## 真的备战页：老名字能翻到，去强化再回来还停在那件上
func _real() -> void:
	f.box = {"stash": [], "gear": [], "ring": [], "carry": []}
	f.rich()
	f.push()
	open("res://scripts/loadout/lo_page.gd", "sell")
	await secs(0.9)
	need(str(pane().get("key")) == "gear" and bool(pane().get("_sell")), "老名字 sell 没进多选")
	await click("done")
	await _pick("能强化的", func(e: Dictionary) -> bool: return not e["unid"] and int(e["q"]) >= 3 and not e["worn"])
	var uid := str(_cur()["uid"])
	for k: String in ["boost", "recal"]:
		await click(k)
		await secs(0.8)
		need(str(pane().get("key")) == k, "没去 " + k)
		await click("back")
		await secs(0.8)
		need(str(pane().get("key")) == "gear" and str(_cur().get("uid", "")) == uid, "从 %s 回来没停在那件上" % k)
	# 看着全部、筛了颜色去强化，再去校准，回来还是那份列表
	await click("s:")
	await click("f:%d" % int(_cur()["q"]))
	await _pick("筛过还能强化的", func(e: Dictionary) -> bool: return not e["unid"] and int(e["q"]) >= 3 and not e["worn"])
	uid = str(_cur()["uid"])
	var n := (pane().get("_show") as Array).size()
	var q := int(pane().get("_q"))
	await click("boost")
	await secs(0.8)
	page.call("go", "recal", {"uid": uid}, 1)
	await secs(0.8)
	need(str(pane().get("key")) == "recal", "没从强化到校准")
	await click("back")
	await secs(0.8)
	need(str(pane().get("key")) == "gear" and str(pane().get("_slot")) == "" and int(pane().get("_q")) == q and q >= 0 and (pane().get("_show") as Array).size() == n, "回来列表变了：%s %d %d" % [pane().get("_slot"), int(pane().get("_q")), (pane().get("_show") as Array).size()])
	need(str(_cur().get("uid", "")) == uid, "回来没停在刚才那件上")
	await click("f:%d" % q)
	await snap("real")
	still("真页")
	# 勾了几件再翻到一个空部位：还得能卖、能退出来
	f.box["stash"] = (f.box["stash"] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("slot", "")) != "core")
	f.box["gear"] = (f.box["gear"] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("slot", "")) != "core")
	f.push()
	await click("multi")
	await click("k:q0")
	await click("s:core")
	await secs(0.3)
	need((pane().get("_none") as Control).visible and where("sold") != Vector2.INF and where("done") != Vector2.INF, "翻到空部位，勾好的卖不了也退不出")
	_esc()
	await secs(0.3)
	need(where("done") == Vector2.INF and is_instance_valid(page) and float(page.get("_closing")) < 0.0, "多选时按 Esc 该先退出多选，页得留着")
	# 先筛一个没货的品质，再翻到空部位：右边不许留着上一件的名字和锁
	await click("s:")
	await click("f:4")
	await click("s:core")
	await secs(0.3)
	need(_cur().is_empty() and (pane().get("_none") as Control).visible, "空部位里还选着一件")
	pane().call("tap", "lock", Vector2.ZERO)
	pane().call("tap", "ident", Vector2.ZERO)
	need(where("lock") == Vector2.INF and deal() == null, "什么都没选，锁还能点")
	await snap("blank", 0.1)
	# 部位里有货、只是没有这个颜色：右边换成这个部位的，不留别处那件
	f.box["stash"] = (f.box["stash"] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("slot", "")) != "watch" or Gear.q_of(it) != 4)
	f.box["gear"] = (f.box["gear"] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("slot", "")) != "watch" or Gear.q_of(it) != 4)
	f.push()
	await click("s:")
	await click("f:4")
	await click("s:watch")
	await secs(0.3)
	need((pane().get("_show") as Array).is_empty() and str(_cur().get("slot", "")) == "watch", "没有这种颜色的时候右边还是别的部位那件")
	await snap("blank2", 0.3)
	await click("f:4")
	await shut_page()
	# 「去卖东西」落到真有东西能卖的那一页
	var on := f.gear(1, "badge", "", 10)
	var lk := f.gear(2, "glove", "", 10)
	lk["lk"] = true
	for c: Array in [[[f.gear(0, "watch", "", 10), f.Items.herb(0)], "gear", "", "有能卖的装备"], [[lk, f.Items.tool("rune"), f.Items.herb(0)], "pack", "mat", "只剩上锁的和材料"],
			[[lk, f.Items.tool("rune")], "pack", "tool", "只剩道具"], [[], "pack", "", "什么都没有"]]:
		f.box = {"stash": c[0], "gear": [on], "ring": [], "carry": []}
		f.push()
		open("res://scripts/loadout/lo_page.gd", "sell")
		await secs(0.9)
		var k := str(pane().get("key"))
		need(k == c[1] and (bool(pane().get("_sell")) if k == "gear" else str(pane().get("_cat")) == c[2]), "%s：落在 %s" % [c[3], k])
		if k == "pack" and c[2] != "":
			need(where("sell") != Vector2.INF, "%s：到了却没得卖" % c[3])
		await snap("sell_" + (str(c[2]) if c[2] != "" else k))
		await shut_page()
	# 只有上锁的：页脚别叫人去点
	f.box = {"stash": [lk], "gear": [on], "ring": [], "carry": []}
	f.push()
	_start({"sell": true})
	await secs(0.9)
	need(str((pane().call("actions") as Array)[0][1]) == "没有能卖的", "全锁着还叫人点")
	await snap("sell_locked")
	await shut_page()
