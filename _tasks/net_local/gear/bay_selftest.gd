extends "res://_tasks/net_local/gear/selftest.gd"
## 备战各屏的联机自检：鉴定、穿脱、上锁、强化、校准、定制、补给。一笔怎么走和怎么查见 selftest.gd，这里只管各屏自己的规矩：
## 没确认不换样子、换了选中不把旧的成功算到新选的那件头上、服务端说不行时原样不动、每一步写的钱就是扣的钱。
## 跑法：python -I _tasks/metro/run.py _tasks/net_local/gear/bay_selftest.gd --head [-- --part=ident|wear|lock|boost|recal|order|all|kit]

const Data := preload("res://scripts/loadout/lo_data.gd")

var _uid := {}                   # 名字 → 装备编号


func cases() -> void:
	name_ = "bay"
	stock()
	need(f.bind() and Profile.remote_ready(), "假账号没被收下")
	f.auto = false
	await both_open("gear:" + str(_uid["盲盒"]), "shop:order")
	for k: String in ["ident", "wear", "lock", "boost", "recal", "order", "all", "kit"]:
		if part in ["", k]:
			var t := Time.get_ticks_msec()
			await call(k)
			print("[bay] %s %.1f 秒" % [k, (Time.get_ticks_msec() - t) / 1000.0])
	finish()


func stock() -> void:
	f.row["lv"] = 36
	f.row["realm"] = 3
	f.row["lingshi"] = 90000
	var set_ := str(Gear.D.SET_IDS[0])
	var l := {"盲盒": f.gear(3, "badge", set_, 14, 0, true), "手套": f.gear(2, "glove", set_, 30), "手套二": f.gear(1, "glove", "", 28),
			"史诗": f.gear(3, "core", set_, 31), "盲盒二": f.gear(2, "goggle", "", 22, 0, true), "盲盒三": f.gear(2, "watch", "", 24, 0, true)}
	for k: String in l:
		_uid[k] = str(l[k]["uid"])
		f.box["stash"].append(l[k])
	for i in 8:
		f.box["stash"].append(f.gear(0, "watch", "", 20))
	f.box["gear"] = []


func at(k: String) -> Dictionary:
	return Data.find(str(_uid[k]))


func show_(k: String) -> void:
	await turn("gear:" + str(_uid[k]))


## 页脚上这颗按钮写的价钱；没有这颗 = -1
func price(id: String) -> int:
	for b: Array in pane().call("actions"):
		if str(b[0]) == id:
			return int(b[5]) if b.size() > 5 else 0
	return -1


func foot() -> String:
	return " ".join((pane().call("actions") as Array).map(func(b: Array) -> String: return str(b[1])))


# ==================================================================== 鉴定
func ident() -> void:
	var u := str(_uid["盲盒"])
	page = lo
	var cost := Econ.identify_price(3, 14)
	need(price("ident") == cost and price("wear") < 0 and not foot().contains("强化"), "没鉴定的只能鉴定，写服务端的价钱 %d：%s" % [cost, foot()])
	await click("ident", 0.1)
	await asked("鉴定", cost)
	await click("yes", 0.05)
	var m := await sent("鉴定", {"op": "identify", "uid": u})
	need(Gear.unid(at("盲盒")) and (at("盲盒")["subs"] as Array).is_empty(), "没确认就自己开出词条了")
	# 等的时候再按几下，一条都不多发
	var again := func() -> void:
		_mouse(Vector2(800, 520), true)
		_mouse(Vector2(800, 520), false)
		need(where("yes") == Vector2.INF, "等着的时候还能再按一次")
		await none("连按鉴定")
	await settle("鉴定", m, again)
	told("鉴定", -cost)
	need(not Gear.unid(at("盲盒")) and Profile.lingshi() == 90000 - cost, "鉴定：没开出来，或者钱不对")
	await take("鉴定")
	need(price("wear") == 0 and price("ident") < 0, "鉴定完该能穿：%s" % foot())


# ==================================================================== 穿和脱
func wear() -> void:
	await show_("手套")
	await click("wear", 0.1)
	var m := await sent("穿上", {"op": "equip", "uid": _uid["手套"]})
	need(Profile.gear().is_empty() and price("wear") == 0, "没确认就穿上了")
	await settle("穿上", m)
	await secs(0.4)
	need(Data.uid_of(Data.worn("glove")) == _uid["手套"] and price("off") == 0, "穿上：身上没换")
	# 还没确认就换了选中：身上照样更新，选中的还是新选的那件，不把「穿上」算到它头上
	await click(tile(str(_uid["手套二"])), 0.1)
	await click("wear", 0.2)
	m = await sent("换手套", {"op": "equip", "uid": _uid["手套二"]})
	var pick_old := func() -> void: await click(tile(str(_uid["手套"])), 0.05)
	await settle("换手套", m, pick_old)
	await secs(0.4)
	need(Data.uid_of(Data.worn("glove")) == _uid["手套二"], "换手套：身上没换")
	need(str(pane().get("_uid")) == _uid["手套"] and price("wear") == 0 and price("off") < 0, "换手套：选中的被带跑了，或者按钮不对：%s" % foot())
	# 脱下时结果不明：身上不动，再点只提示稍等；隔一会儿自己去对账，按服务端的重画，不会再脱一次
	await show_("手套二")
	await click("off", 0.1)
	m = await sent("脱下", {"op": "unequip", "uid": _uid["手套二"]})
	tell(m, "COMMIT_UNKNOWN")
	need(Data.is_worn(at("手套二")) and not Profile.remote_ready(), "结果不明：身上不该动，账号该先冻着")
	lo.set("_msg", "")
	await click("off", 0.5)          # 同一个地方紧跟着的一下当手快，不算
	need(msg() == Trade.say("BUSY"), "结果不明时再点，该说稍等，说的是「%s」" % msg())
	await secs(1.3)
	var more := f.t.sent.slice(_n)
	_n = f.t.sent.size()
	need(more.size() == 1 and str(more[0]["op"]) == "refresh", "结果不明时该只发一条对账：%s" % [more])
	if more.is_empty():
		return
	need(Data.is_worn(at("手套二")), "对账没回来就变了")
	f._do(m, {})
	book("对账", more[0])
	tell(more[0])
	await secs(0.3)
	need(Profile.gear().is_empty() and (pane().get("_on") as Dictionary).is_empty(), "对完账：没按服务端的重画")
	# 服务端说不行：原样不动，说原因
	await click("wear", 0.1)
	m = await sent("穿不上", {"op": "equip", "uid": _uid["手套二"]})
	tell(m, "LEVEL_LOCKED")
	need(msg() == Trade.say("LEVEL_LOCKED") and Profile.gear().is_empty() and price("wear") == 0, "被拒：该原样不动、说原因，说的是「%s」" % msg())


# ==================================================================== 上锁
func lock() -> void:
	await show_("手套")
	lo.set("_msg", "")
	await click("lock", 0.1)
	var m := await sent("上锁", {"op": "gear-lock", "uid": _uid["手套"], "on": true})
	await settle("上锁", m)
	need(bool(at("手套")["lk"]) and msg().contains("卖不掉"), "上锁：没锁上，或者没说锁了有什么用「%s」" % msg())
	# 还没确认就换了选中：不许在新选的那件上说「解锁了」
	await click("lock", 0.5)
	m = await sent("解锁", {"op": "gear-lock", "uid": _uid["手套"], "on": false})
	lo.set("_msg", "")
	var other := func() -> void: await click(tile(str(_uid["手套二"])), 0.05)
	await settle("解锁", m, other)
	need(not bool(at("手套")["lk"]) and str(pane().get("_uid")) == _uid["手套二"], "解锁：没解开，或者选中的被带跑了")
	need(msg() == "", "解的是上一件，却在新选的这件上说「%s」" % msg())


# ==================================================================== 强化
func boost() -> void:
	await show_("手套")
	await click("boost", 0.1)
	await secs(0.4)
	need(price("boost") < 0 and foot().contains("强化"), "一件材料都没放，不该能按强化：%s" % foot())
	await click("g:0", 0.1)
	await click("g:1", 0.1)
	var feed: Array = (pane().get("_feed") as Array).duplicate()
	var pre: Dictionary = pane().get("_pre")
	var cost := Data.Econ.enhance_price(feed.reduce(func(n: int, u: String) -> int: return n + Gear.fodder_exp(Data.find(u)), 0), 30)
	need(feed.size() == 2 and int(pre["cost"]) == cost and price("boost") == cost, "按之前该看见放了哪两件、花多少：%s %s %d" % [feed, pre, cost])
	await none("挑材料")
	var had := Profile.lingshi()
	var n := Profile.stash().size()
	var was := Gear.lv(at("手套")) * 100000 + int(at("手套")["exp"])
	await click("boost", 0.1)
	var m := await sent("强化", {"op": "enhance", "uid": _uid["手套"], "feed": feed})
	need(price("boost") < 0, "等的时候还能再锤一下：%s" % foot())
	await settle("强化", m)
	need(Profile.lingshi() == had - cost and Profile.stash().size() == n - 2 and Gear.lv(at("手套")) * 100000 + int(at("手套")["exp"]) > was, "强化：钱、材料或经验不对")
	await secs(0.8)
	need((pane().get("_feed") as Array).is_empty() and price("boost") < 0, "吃掉的材料还摆在料斗里")
	# 被拒：材料还在，能接着按
	await click("g:0", 0.1)
	await click("boost", 0.2)
	m = await sent("强化被拒", {"op": "enhance", "uid": _uid["手套"], "feed": pane().get("_feed")})
	n = Profile.stash().size()
	tell(m, "INVALID_MATERIALS")
	need(msg() == Trade.say("INVALID_MATERIALS") and Profile.stash().size() == n and price("boost") > 0, "强化被拒：%s %s" % [msg(), foot()])
	await click("back", 0.1)
	await secs(0.3)


# ==================================================================== 校准
func recal() -> void:
	var u := str(_uid["史诗"])
	var cost := Econ.recal_price(31, 0)
	f.row["lingshi"] = cost - 1
	f.push()
	await turn("gear:" + u)
	await click("recal", 0.1)
	await secs(0.4)
	await click("tix:1", 0.1)
	need(price("roll") < 0 and foot() == "差 1 信用点", "钱差一点该写差多少：%s" % foot())
	f.row["lingshi"] = 60000
	f.push()
	await even("校准前")
	need(price("roll") == cost, "钱够了该能抽，写 %d：%s" % [cost, foot()])
	need(str(pane().call("note")).contains("以后就只能抽哪条"), "头一回没提醒：%s" % pane().call("note"))
	await click("roll", 0.1)
	await none("第一下只是提醒")
	await click("roll", 0.1)
	await none("手快连点了两下，不许当成确认")
	await secs(0.5)
	await click("roll", 0.3)
	var m := await sent("校准", {"op": "recal", "uid": u, "line": 1})
	await settle("校准", m)
	need(Profile.lingshi() == 60000 - cost and not Data.recal_offer(at("史诗")).is_empty(), "校准：钱不对，或者没看见新词条")
	# 没选好之前不能强化也不能再抽；走开再回来还是那条
	var offer := Data.recal_offer(at("史诗"))
	await secs(0.7)
	need(where("take") != Vector2.INF and where("keep") != Vector2.INF and price("roll") < 0, "抽完该让人挑留哪条")
	await click("back", 0.1)
	await secs(0.35)
	need(foot().contains("挑词条") and price("boost") < 0, "没选好就能强化：%s" % foot())
	lo.set("_msg", "")
	await click("sell", 0.05)
	await none("没选好就卖")
	need(deal() == null and msg() != "", "没选好就能卖")
	await click("recal", 0.1)
	await secs(0.4)
	need(pane().get("_offer") == offer, "走开再回来，待选的词条变了")
	await click("take", 0.1)
	m = await sent("换新词条", {"op": "recal-take", "uid": u})
	need(Data.recal_offer(at("史诗")) == offer, "没确认就换上了")
	await settle("换新词条", m)
	await secs(0.5)
	need(at("史诗")["subs"][1] == offer and Data.recal_offer(at("史诗")).is_empty(), "换新词条：没换上")
	need(Data.recal_line(at("史诗")) == 1 and price("roll") == Econ.recal_price(31, 1) and Econ.recal_price(31, 1) > cost, "以后只能抽这条、而且更贵：%s" % foot())
	need(where("tix:0") == Vector2.INF and int(pane().get("_sel")) == 1, "定了哪条以后还能换")
	# 再抽一次，留原来的
	await click("roll", 0.1)
	m = await sent("再抽", {"op": "recal", "uid": u, "line": 1})
	await settle("再抽", m)
	await secs(0.7)
	var old: Dictionary = at("史诗")["subs"][1]
	await click("keep", 0.5)         # 新的那张刚停住时点了不算
	m = await sent("留原来的", {"op": "recal-keep", "uid": u})
	await settle("留原来的", m)
	need(at("史诗")["subs"][1] == old and Data.recal_offer(at("史诗")).is_empty(), "留原来的：词条变了")
	await secs(0.4)
	await click("back", 0.1)


# ==================================================================== 定制（搬到商店了）
func order() -> void:
	f.row["lingshi"] = 60000
	f.row["lv"] = 20
	f.push()
	await shelf("shop:order")
	need(int(pane().get("_lock")) == 21 and where("order") == Vector2.INF and (pane().call("actions") as Array).is_empty(), "20 级不该能定制")
	f.row["lv"] = 36
	f.row["weekly"] = [f.WEEK0, 0, 0, 3, 0]
	f.push()
	await secs(0.4)
	need(where("order") == Vector2.INF and foot().contains("周一"), "这周做满了该写什么时候再来：%s" % foot())
	await none("做满了")
	f.row["weekly"] = [f.WEEK0, 0, 0, 1, 0]
	f.push()
	await click("slot:core", 0.1)
	await click("set:" + str(Gear.D.SET_IDS[2]), 0.1)
	await click("order", 0.1)
	var cost := Econ.order_price(36)
	await asked("定制", cost)
	need(str((deal().get("_items") as Array)[0]["sub"]).contains("85%") and str((deal().get("_items") as Array)[0]["sub"]).contains("15%"), "没写史诗、传说各多少：%s" % (deal().get("_items") as Array)[0]["sub"])
	await click("yes", 0.05)
	var n := Profile.stash().size()
	var m := await sent("定制", {"op": "order", "slot": "core", "set": str(Gear.D.SET_IDS[2])})
	await settle("定制", m)
	told("定制", -cost)
	var got: Dictionary = (deal().get("receipt") as Dictionary)["gain"][0][0]
	need(Profile.stash().size() == n + 1 and got["slot"] == "core" and got["set"] == Gear.D.SET_IDS[2] and not Gear.unid(got) and Trade.orders_left() == 1, "定制：做出来的不对 %s" % got)
	need(str((deal().get("_res") as Dictionary)["line"]).contains("主词条"), "做好了没亮词条")
	await take("定制")
	# 新做的那件在装备页里看得见
	await turn("gear:" + str(got["uid"]))
	need(str(pane().get("_uid")) == got["uid"], "装备页里没有刚做的那件")


# ==================================================================== 全部鉴定
func all() -> void:
	await show_("盲盒二")
	var cost: Array = Trade.identify_cost()
	need(int(cost[0]) >= 2, "该还有两件没鉴定的")
	await click("all", 0.1)
	await asked("全部鉴定", int(cost[1]), "鉴定 %d 件" % int(cost[0]))
	await click("yes", 0.05)
	var had := Profile.lingshi()
	var m := await sent("全部鉴定", {"op": "identify-all"})
	await settle("全部鉴定", m)
	told("全部鉴定", -int(cost[1]))
	need(((deal().get("receipt") as Dictionary)["changed"] as Array).size() == int(cost[0]) and Profile.lingshi() == had - int(cost[1]) and int(Trade.identify_cost()[0]) == 0, "全部鉴定：件数或钱不对")
	await take("全部鉴定")
	need(price("all") < 0, "都鉴定完了还能全部鉴定")


# ==================================================================== 补给
func kit() -> void:
	f.row["lingshi"] = 60
	f.push()
	await turn("gear")
	need(price("kit") < 0, "手上还有装备，不该给补给：%s" % foot())
	f.box["stash"] = []
	f.box["gear"] = []
	f.push()
	await secs(0.2)
	need(price("kit") == 0, "一件都没有了该能领补给：%s" % foot())
	await click("kit", 0.1)
	var m := await sent("补给被拒", {"op": "kit"})
	tell(m, "IN_RAID")
	need(msg() == Trade.say("IN_RAID") and Profile.gear().is_empty() and price("kit") == 0, "补给被拒：该什么都不给")
	await click("kit", 0.5)
	m = await sent("补给", {"op": "kit"})
	await settle("补给", m)
	await secs(0.3)
	need(Profile.gear().size() == 2 and (pane().get("_on") as Dictionary).size() == 2 and price("kit") < 0, "补给：两件该直接穿上")
	need(Profile.lingshi() == 60, "补给不该动钱")
