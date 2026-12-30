extends "res://_tasks/metro/ui_case.gd"
## 备战 · 搭配：摆得对不对、点得动不动、账号变了跟不跟。假账号见 fake_acct.gd。
## --part=look 只看样子（look2 换一枚传承、拿剑）/ act 各种点 / bare 没钱、没本命、小号 / real 装进真的备战页走一圈。不给就全跑

const Data := preload("res://scripts/loadout/lo_data.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Hub := preload("res://scripts/loadout/lo_hub.gd")


## 只装搭配这一屏的备战页：别的屏记下去了哪儿、带了什么，不真开
class HubPage:
	extends "res://scripts/loadout/lo_page.gd"
	var went: Array = []

	func make(k: String) -> Pane:
		return Hub.new() if k == "hub" else Pane.new()

	func go(k: String, arg := {}, dir := 0, wait := 0.0) -> void:
		went = [k, arg]
		super(k, arg, dir, wait)


func cases() -> void:
	name_ = "hub"
	f.rich()
	need(f.bind(), "假账号没被收下")
	if part in ["", "look", "look2"]:
		await look()
	if part in ["", "act"]:
		await act()
	if part in ["", "bare"]:
		await bare()
	if part in ["", "real"]:
		await real()
	f.unbind()


func s() -> Dictionary:
	return pane().get("s")


## 真的键盘、鼠标不许进来：藏着的测试窗口会抢到系统焦点（shop_test.gd 查清过）。自检的点击直接叫 page._input，不受影响
func start() -> void:
	page = HubPage.new()
	root.add_child(page)
	page.set_process_input(false)


func look() -> void:
	if part == "look2":
		f.inh["bound"] = "jingang_fozhang"
		f.row["weapon"] = "sword"
		f.push()
	start()
	for i in 5:
		await snap("in%d" % i, [0.2, 0.05, 0.06, 0.08, 0.12][i])
	await snap("main")
	still("进场")
	await idle_draws("搭配")
	await click("flip")
	await snap("flip")
	still("翻面")
	await shut_page()


func hub_again() -> void:
	page.call("go", "hub", {}, -1)
	await secs(0.7)
	need(pane().get("key") == "hub", "回了搭配又跑到别的屏 %s" % [went()])


func went() -> Array:
	return page.get("went")


func act() -> void:
	start()
	await secs(0.7)
	# 去别的屏
	await click("grow")
	need(went()[0] == "grow" and went()[1]["id"] == "hualong" and went()[1]["tab"] == "stats" and (went()[1]["from"] as Rect2).size.x > 100.0, "点卡没去养成 %s" % [went()])
	await hub_again()
	await click("skill:1")
	need(went()[0] == "grow" and went()[1]["tab"] == "skills" and went()[1]["sel"] == 1, "点技能没去技能页 %s" % [went()])
	await hub_again()
	await click("slot:core")
	need(went() == ["gear", {"slot": "core"}], "空格子没去装备 %s" % [went()])
	await hub_again()
	var uid := str(f.box["gear"][0]["uid"])
	await click("slot:badge")
	need(went() == ["gear", {"uid": uid}], "有东西的格子没去装备 %s" % [went()])
	await hub_again()
	need(pane().call("dots") == ["gear"], "有更好的、没鉴定的，红点没亮")
	# 换武器
	await click("arm:sword")
	need(s()["weapon"] == "fist", "还没回音就换了")
	await wait_trade()
	need(s()["weapon"] == "sword" and Profile.weapon() == "sword", "没换成剑")
	await snap("swap", 0.08)
	await snap("sword")
	still("换武器")
	await idle_draws("换武器")
	f.fail = "RATE_LIMITED"
	await click("arm:fajue")
	await wait_trade()
	need(s()["weapon"] == "sword" and str(page.get("_msg")).contains("太快"), "限流没退回来 %s" % page.get("_msg"))
	await click("arm:fajue")
	await wait_trade()
	await snap("magic")
	need(s()["weapon"] == "fajue", "没换成魔法")
	await click("arm:fajue")
	need(went() == ["arms", {"id": "fajue"}], "点拿着的没去武器页 %s" % [went()])
	await hub_again()
	# 断线：换不了武器，说一声，画面不动；去别的屏照走。连上又能换
	f.scene("raid")
	await secs(0.7)
	page.set("_msg", "")
	var sent := f.t.sent.size()
	await click("arm:fist")
	await snap("offline", 0.4)
	need(s()["weapon"] == "fajue" and f.t.sent.size() == sent and str(page.get("_msg")) != "", "断线了还换武器 %s %s" % [s()["weapon"], page.get("_msg")])
	print("[hub] 断线时点武器说：%s" % page.get("_msg"))
	await click("slot:badge")
	need(went()[0] == "gear", "断线了去不了装备页 %s" % [went()])
	await hub_again()
	f.scene("lobby")
	f.push()
	await secs(0.7)
	await click("arm:fist")
	await wait_trade()
	need(s()["weapon"] == "fist", "连上了还是换不了武器")
	await click("arm:fajue")
	await wait_trade()
	need(s()["weapon"] == "fajue", "换不回魔法")
	await secs(0.7)
	still("断线又连上")
	# 穿上更好的：战力滚上去，冒个加号
	var up := Data.find(str(s()["better"]["badge"][0]))
	var was := int(s()["power"])
	(page.get("trade") as Object).call("run", "equip", [Data.uid_of(up)])
	await wait_trade()
	await snap("up", 0.25)
	need(int(s()["power"]) > was and (pane().get("_plus") as Control).visible, "穿上更好的战力没涨 %d → %d" % [was, s()["power"]])
	await secs(2.4)
	need(not (pane().get("_plus") as Control).visible and absf(float(pane().get("_shown")) - float(s()["power"])) < 1.0, "战力没滚到位")
	# 两套各两件，格子里写得下
	var two: Array = []
	for e: Array in [["badge", "homebound"], ["glove", "homebound"], ["watch", "chant"], ["core", "chant"]]:
		var g: Dictionary = (f.box["gear"][0] as Dictionary).duplicate(true)
		g.merge({"uid": f.box["stash"][two.size()]["uid"], "slot": e[0], "set": e[1]}, true)
		two.append(g)
	f.box["stash"] = f.box["stash"].slice(4)
	f.box["gear"] = two
	f.push()
	await snap("two", 1.0)
	need((s()["sets"] as Array).size() == 2, "两套没认出来 %s" % [s()["sets"]])
	# 同一套凑到三件、四件：格子里写还差几件，票背面写四件的效果
	for n: int in [3, 4]:
		for i in 4:
			two[i]["set"] = "symbiosis" if i < n else "chant"
		f.push()
		await snap("set%d" % n, 1.0)
		need((s()["sets"] as Array).size() == 1 and int(s()["sets"][0]["n"]) == n, "%d 件没认出来 %s" % [n, s()["sets"]])
	await click("flip")
	await snap("set4_back")
	need((pane().call("_set_rows", s()["sets"][0], 280.0) as Array).any(func(e: Array) -> bool: return str(e[0]).contains("变身时长") and bool(e[1])), "四件的效果没写在背面")
	await click("flip")
	# 别处把身上的全拿走了
	f.box["gear"] = []
	f.push()
	await snap("naked", 1.0)
	need((s()["worn"] as Dictionary).is_empty() and int(s()["power"]) < was, "东西没了还画着")
	still("东西没了")
	# 转小像
	var yaw := float((pane().get("_doll") as Object).get("yaw"))
	var at: Vector2 = (page.call("band") as Rect2).position + (pane().get("_doll") as Control).get_rect().get_center()
	await swipe(at - Vector2(60, 0), at + Vector2(70, 8))
	need(absf(float((pane().get("_doll") as Object).get("yaw")) - yaw) > 0.3, "拨不动小像")
	# 换一枚刚到手的：技能多半没解锁
	f.inh["bound"] = "canghai_mingzhu"
	f.push()
	await snap("raw", 1.0)
	need(s()["id"] == "canghai_mingzhu", "本命没跟着换")
	# 改窗口大小：翻过去的还翻着
	await click("flip")
	await secs(0.5)
	page.call("_layout")
	for i in 600:                    # 一帧只画一块，机器忙的时候半秒画不完
		await process_frame
		if bool(page.call("settled")):
			break
	need((pane().get("_back") as Control).visible, "改窗口大小把票翻回来了")
	await click("flip")
	await secs(0.5)
	await click("rank")
	await secs(0.1)
	await shut_page()
	need(not is_instance_valid(page) and not root.disable_3d, "关了没收干净")


func bare() -> void:
	# 身无分文：领补给
	f.box = {"stash": [], "gear": [], "ring": [], "carry": []}
	f.row["lingshi"] = 60
	f.push()
	start()
	await snap("kit")
	await click("kit")
	await snap("kit_ask")
	f.fail = "KIT_UNAVAILABLE"
	await click("yes")
	await wait_deal()
	await secs(0.3)
	need((f.box["gear"] as Array).is_empty() and str(deal().get("st")) != "done", "没领成还说领到了")
	await snap("kit_no")
	if deal() == null:
		await click("kit")
	await click("yes")
	await wait_deal()
	await snap("kit_done")
	need((f.box["gear"] as Array).size() == 2 and str(deal().get("st")) == "done", "补给没到手")
	await click("yes")
	await secs(2.6)
	need(not s()["kit"] and where("kit") == Vector2.INF, "领完了还能领")
	still("领补给")
	# 没有本命：有别的 / 一枚都没有
	f.inh["bound"] = ""
	f.push()
	await snap("nobind")
	need(where("grow") != Vector2.INF, "没有本命，空卡位点不了")
	f.inh["owned"] = []
	f.push()
	await snap("none")
	await click("draw")
	need(page.get("next") == "inherit", "没去抽")
	await secs(0.5)
	# 小号：剑和魔法锁着，传承没开
	f.fresh(4)
	f.row["weapon"] = "fist"
	f.push()
	start()
	await snap("low")
	var n := f.t.sent.size()
	await click("arm:sword")
	need(f.t.sent.size() == n and str(page.get("_msg")).contains("14 级"), "锁着的剑发出去了")
	await click("grow")
	need(page.get("next") != "inherit" and str(page.get("_msg")).contains("7 级"), "传承没开放也让去抽")
	await secs(2.5)
	still("小号")
	await idle_draws("小号")
	await shut_page()


## 从别的屏回来：人要三四十毫秒才建得好，进场那半秒里不许建，停稳以后要在
func back() -> void:
	page.call("go", "hub", {}, -1)
	var worst := 0
	var sum := 0
	var last := Time.get_ticks_usec()
	for i in 4:
		if i == 0:
			while sum < 450000:
				await process_frame
				var now := Time.get_ticks_usec()
				worst = maxi(worst, now - last)
				sum += now - last
				last = now
			need(pane().get("_doll") == null, "进场还没停就在建小像")
			print("[hub] 回来进场最慢一帧 %.1f 毫秒" % (worst / 1000.0))
		await snap("back%d" % i, [0.0, 0.1, 0.1, 0.5][i])
	await secs(0.3)
	need(pane().call("note") != "", "页脚那句没了")
	var d := pane().get("_doll") as Control
	need(d != null and d.modulate.a > 0.99 and str(d.get("hero_id")) == Profile.hero() and absf(d.position.y + d.size.y - float(pane().get("_ty")) - 26.0) < 1.0, "停稳了人没站好")


## 真的备战页：从这里去别的屏再回来
func real() -> void:
	f.rich()
	f.push()
	open("res://scripts/loadout/lo_page.gd")
	page.set_process_input(false)
	await secs(1.2)
	await click("slot:watch")
	await secs(0.7)
	await back()
	for go: Array in [["grow", "grow"], ["skill:0", "grow"], ["arm:" + str(s()["weapon"]), "arms"], ["slot:badge", "gear"], ["sets", "gear"]]:
		await click(str(go[0]))
		await snap("real_" + str(go[0]).replace(":", "_"), 0.7)
		need(str(pane().get("key")) == str(go[1]), "%s 没去到 %s" % go)
		page.call("go", "hub", {}, -1)
		await secs(0.8)
		still("从 %s 回来" % go[1])
	# 点哪一招就翻到哪一招
	await click("skill:2")
	await secs(0.5)
	need(int((pane().get("sheet") as Object).get("_sel")) == 2, "点第三招，翻到了第 %d 招" % (int((pane().get("sheet") as Object).get("_sel")) + 1))
	await shut_page()
