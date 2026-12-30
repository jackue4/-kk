extends "res://_tasks/metro/ui_case.gd"
## 备战的强化和校准。--part=boost 强化 / recal 校准 / edge 边角 / solo 单机；不给就全跑

const Gear := preload("res://scripts/gear/gear.gd")
const Data := preload("res://scripts/loadout/lo_data.gd")
const PAGE := "res://scripts/loadout/lo_page.gd"


func cases() -> void:
	name_ = "boost"
	# 单机的先走：连过服务端以后存档就不会再切回本地那份
	if part in ["", "solo"]:
		await _solo()
	if part in ["", "boost"]:
		await _boost()
	if part in ["", "recal"]:
		await _recal()
	if part in ["", "edge"]:
		await _edge()


## 料斗里的小图本来就歪着摆
func _ok(c: Object) -> bool:
	return c.get_parent() == pane().get("_pile")


func _enter(key: String, uid: String) -> void:
	page.call("go", key, {"uid": uid}, 1)


## 从装备页进来：走真实的那条路
func _open(key: String, uid: String) -> void:
	open(PAGE, "gear:" + uid)
	await secs(0.9)
	_enter(key, uid)


func _btn() -> Array:
	var l: Array = pane().call("actions")
	return l[0] if not l.is_empty() else ["", "", ""]


func _boost() -> void:
	f = Fake.new()
	f.rich()
	var it := f.gear(3, "core", str(Gear.D.SET_IDS[0]), 30, 5)
	f.box["stash"].push_front(it)
	need(f.bind(), "假账号没被收下")
	var uid := str(it["uid"])
	await _open("boost", uid)
	await snap("boost_in1", 0.02)
	await snap("boost_in2", 0.05)
	await snap("boost_in3", 0.05)
	await snap("boost_in4", 0.05)
	await snap("boost_empty")
	still("强化空着", _ok)
	need(str(_btn()[0]) == "", "没放材料也能强化")
	await idle_draws("强化空着")
	await click("g:0")
	await click("g:1", 0.1)
	await snap("boost_two")
	need(pane().get("_feed").size() == 2, "没放进去两件")
	await click("g:0")
	need(pane().get("_feed").size() == 1, "没拿出来")
	await click("clear")
	need(pane().get("_feed").is_empty(), "没清空")
	await click("auto")
	await snap("boost_auto_fly", 0.02)
	await snap("boost_auto")
	still("一键放入", _ok)
	need(int(pane().get("_pre")["to"]) == 8, "一键放入没凑到 +8")
	var cash := Profile.lingshi()
	var cost := int(pane().get("_pre")["cost"])
	var n: int = pane().get("_feed").size()
	var many := Data.feed_list(uid).size()
	await click("boost")
	await wait_trade()
	need(Profile.lingshi() == cash - cost and Gear.lv(Data.find(uid)) == 8, "强化没成")
	need(Data.feed_list(uid).size() == many - n, "材料没吃掉")
	await snap("boost_hit1", 0.05)
	await snap("boost_hit2", 0.05)
	await snap("boost_hit3", 0.05)
	await snap("boost_hit4", 0.04)
	await snap("boost_hit5", 0.04)
	await snap("boost_done", 0.6)
	need(not bool(pane().get("_show")), "一秒没演完")
	still("强化完", _ok)
	need(int(pane().get("_lv")) == 8 and pane().get("_rows") == Data.sub_lines(Data.find(uid)), "画面和账号对不上")
	await idle_draws("强化完")
	# 失败：东西原样，按钮放开
	await click("g:0")
	f.fail = "INSUFFICIENT_LINGSHI"
	await click("boost")
	await wait_trade()
	await snap("boost_fail", 0.3)
	need(str(_btn()[0]) == "boost" and pane().get("_feed").size() == 1, "失败以后按钮没放开")
	still("强化失败", _ok)
	# 演到一半接着点
	await click("boost")
	await wait_trade()
	await secs(0.1)
	await click("g:0", 0.0)
	need(pane().get("_feed").size() == 1 and not bool(pane().get("_show")), "演到一半点不动")
	await snap("boost_cut")
	still("打断", _ok)
	# 贵的、多喂了的提醒，一直喂到满级
	for i in 24:
		if int(pane().get("_pre")["to"]) >= 16:
			break
		await click("g:%d" % (Data.feed_list(uid).size() - 1 - i), 0.05)
	need(bool(pane().get("_warn").visible), "没提醒")
	await snap("boost_warn")
	still("提醒", _ok)
	n = pane().get("_feed").size()
	await click("g:1")
	need(pane().get("_feed").size() == n, "到顶了还能往里放")
	await click("boost")
	await wait_trade()
	await snap("boost_max1", 0.9)
	await snap("boost_max")
	need(Gear.lv(Data.find(uid)) == 16 and pane().get("_done") != null, "没到满级")
	still("满级", _ok)
	await idle_draws("满级")
	await click("recal")
	await secs(0.6)
	need(str(pane().get("key")) == "recal", "满级没通到校准")
	await click("back")
	await secs(0.5)
	need(str(pane().get("key")) == "gear", "没退回装备页")
	await shut_page()
	f.unbind()


func _recal() -> void:
	f = Fake.new()
	f.rich()
	need(f.bind(), "假账号没被收下")
	var it: Dictionary = f.box["gear"][0]            # 史诗徽章 +8
	var uid := str(it["uid"])
	await _open("recal", uid)
	await snap("recal_in1", 0.02)
	await snap("recal_in2", 0.05)
	await snap("recal_in3", 0.05)
	await snap("recal_in4", 0.05)
	await snap("recal_list")
	still("校准")
	need(str(_btn()[0]) == "", "没挑也能抽")
	await idle_draws("校准")
	await click("tix:1")
	await snap("recal_sel")
	still("挑了一条")
	var cash := Profile.lingshi()
	var cost := Data.recal_price(it)
	await click("roll")
	await click("roll", 0.06)       # 手快连点两下：第二下不算
	await secs(0.2)
	need(Profile.lingshi() == cash and str(pane().get("_sent")) == "", "第一次没多问一句就抽了 %d→%d %s" % [cash, Profile.lingshi(), pane().get("_sent")])
	await snap("recal_sure", 0.2)
	await click("roll")
	await snap("recal_wind", 0.04)
	await wait_trade()
	need(Profile.lingshi() == cash - cost and not Data.recal_offer(Data.find(uid)).is_empty(), "没抽成")
	await snap("recal_spin1", 0.04)
	await snap("recal_spin2", 0.1)
	await snap("recal_spin3", 0.1)
	await snap("recal_spin4", 0.1)
	await snap("recal_pick", 0.9)
	still("二选一")
	await idle_draws("二选一")
	need((pane().call("actions") as Array).is_empty(), "没选完还能抽")
	# 只有按钮算数：碰到卡上别的地方不能替人选
	for c: Control in [pane().get("_old"), pane().get("_new")]:
		var at := (page.call("band") as Rect2).position + c.position + Vector2(c.size.x * 0.5, 40.0)
		_mouse(at, true)
		await process_frame
		_mouse(at, false)
		await secs(0.2)
		need(str(pane().get("_sent")) == "" and not Data.recal_offer(Data.find(uid)).is_empty(), "碰了一下卡面就选了")
	# 走开再回来还停在二选一
	await click("back")
	await snap("recal_leave", 0.3)
	_enter("recal", uid)
	await snap("recal_back", 0.9)
	need(bool(pane().get("_new").visible), "回来没停在二选一")
	var next: Dictionary = Data.recal_offer(Data.find(uid)).duplicate(true)
	await click("take")
	await wait_trade()
	await snap("recal_take1", 0.06)
	await snap("recal_take2", 0.1)
	await snap("recal_after", 0.7)
	still("换了新的")
	need(Data.find(uid)["subs"][1] == next and Data.recal_offer(Data.find(uid)).is_empty(), "没换成新的")
	need(where("tix:0") == Vector2.INF, "认准以后别的还能选")
	# 失败
	f.fail = "RATE_LIMITED"
	await click("roll")
	await wait_trade()
	await snap("recal_fail", 0.4)
	still("抽失败")
	need(str(_btn()[0]) == "roll", "失败以后按钮没放开")
	# 再抽，留旧的；翻到一半点的那下只跳过，看清了再点才算
	var keep: Dictionary = Data.find(uid)["subs"][1].duplicate(true)
	await click("roll")
	await wait_trade()
	await secs(0.15)
	need(bool(pane().get("_rolling")), "没在翻")
	await click("take", 0.0)
	await process_frame
	need(not bool(pane().get("_rolling")) and str(pane().get("_sent")) == "" and not Data.recal_offer(Data.find(uid)).is_empty(), "还没看清就替人选了")
	still("跳过翻卡")
	await click("keep", 0.0)
	await process_frame
	need(str(pane().get("_sent")) == "" and not Data.recal_offer(Data.find(uid)).is_empty(), "刚停住就认了，没给人看的工夫")
	await click("keep", 0.6)
	await wait_trade()
	await secs(0.8)
	need(Data.find(uid)["subs"][1] == keep and Data.recal_offer(Data.find(uid)).is_empty() and Data.recal_tries(Data.find(uid)) == 2, "没留住旧的")
	still("留旧的")
	await idle_draws("留旧的")
	await shut_page()
	f.unbind()


func _edge() -> void:
	f = Fake.new()
	f.rich()
	# 传说：多一档等级；没钱、没材料；没鉴定；不够格校准
	var top := f.gear(4, "core", "assault", 34, 12)
	f.box["stash"].push_front(top)
	f.row["lingshi"] = 30
	need(f.bind(), "假账号没被收下")
	var uid := str(top["uid"])
	await _open("boost", uid)
	await click("auto", 0.9)
	await snap("edge_poor")
	need(str(_btn()[0]) == "" and str(_btn()[1]).begins_with("差"), "没钱也能强化")
	# 开着的时候材料被别处卖掉、又来了钱
	f.box["stash"] = [top]
	f.row["lingshi"] = 90000
	f.push()
	await snap("edge_none")
	need(pane().get("_feed").is_empty() and str(_btn()[0]) == "", "材料没了还留着")
	still("没材料", _ok)
	# 开着的时候这件没了
	f.box["stash"] = [f.gear(1, "core", "", 20)]
	f.push()
	await secs(0.6)
	need(str(pane().get("key")) == "gear", "东西没了没退回去")
	# 不够格
	var low := str(f.box["gear"][1]["uid"])
	_enter("recal", low)
	await snap("edge_low")
	need(str(_btn()[0]) == "", "稀有也能校准")
	still("不够格")
	f.box["stash"].append(f.gear(3, "watch", "chant", 30, 0, true))
	f.push()
	var un := str(f.box["stash"][-1]["uid"])
	_enter("boost", un)
	await snap("edge_unid")
	need(str(_btn()[1]) == "先鉴定", "没鉴定也能强化")
	# 有没选完的词条：强化里只剩去选
	f.box["gear"][0]["recal"] = {"i": 0, "n": 4, "o": {"k": "crit_dmg", "r": (f.box["gear"][0]["subs"][0]["r"] as Array).duplicate()}}
	f.push()
	_enter("boost", str(f.box["gear"][0]["uid"]))
	await snap("edge_offer")
	need(str(_btn()[0]) == "recal", "有没选的词条没指路")
	await click("recal")
	await snap("edge_pick", 0.9)
	need(str(pane().get("key")) == "recal" and bool(pane().get("_new").visible), "没去成二选一")
	# 等级不够、没钱
	f.box["gear"][0].erase("recal")
	f.row["lv"] = 20
	f.push()
	await secs(0.5)
	need(str(_btn()[1]).contains("级开放"), "等级不够没说")
	f.row["lv"] = 36
	f.row["lingshi"] = 10
	f.push()
	await click("tix:0", 0.5)
	need(str(_btn()[1]).begins_with("差"), "没钱也能抽")
	# 没有这件
	_enter("recal", "nope")
	await secs(0.6)
	need(str(pane().get("key")) == "gear", "没有这件没退回去")
	await shut_page()
	f.unbind()


## 单机：强化照办，校准说连上服务器
func _solo() -> void:
	var d := Profile.data()
	var it := Gear.make_identified(3, "glove", "assault", 30)
	d["stash"] = [it]
	for i in 6:
		d["stash"].append(Gear.make_identified(0, "badge", "", 20))
	d["lingshi"] = 50000
	var uid := str(it["uid"])
	await _open("boost", uid)
	await click("g:0", 0.8)
	await click("g:1", 0.1)
	await click("boost")
	await wait_trade()
	await secs(1.1)
	need((d["stash"] as Array).size() == 5 and int(it["xp_in"]) == 400, "单机没强化成")
	still("单机强化", _ok)
	_enter("recal", uid)
	await secs(0.8)
	need(str(_btn()[1]) != "", "单机校准没按钮")
	await shut_page()
