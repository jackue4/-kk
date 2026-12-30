extends "res://_tasks/metro/ui_case.gd"
## 养成页：三张纸来回翻、换一枚、喂份数、觉醒、带上，成了、退回来、满级、没份数、等级没到、一枚都没有。
## --part=text 只核对短句里的数 / look 三张纸 / move 动到一半的 / acts 喂、觉醒、带上 / edge 满级、新号、空的 / 不给 = 全走一遍

const Store := preload("res://scripts/inherit/inherit_store.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Text := preload("res://scripts/loadout/lo_grow_text.gd")


func cases() -> void:
	name_ = "grow"
	f.rich()
	need(f.bind(), "假账号没被收下")
	if part in ["", "text"]:
		words()
	if part in ["", "look"]:
		await looks()
	if part in ["", "move"]:
		await moves()
	if part in ["", "acts"]:
		await acts()
	if part in ["", "edge"]:
		await edges()
	f.unbind()


func who() -> String:
	return str(pane().get("id"))


func sheet() -> Object:
	return pane().get("sheet")


func av(id: String) -> String:
	return "av:%d" % (pane().get("_ids") as Array).find(id)


## 点头像带里的一枚，没露出来就先滚过去
func choose(id: String) -> void:
	pane().call("_show_av", (pane().get("_ids") as Array).find(id))
	await click(av(id))
	need(who() == id, "没换到 " + id)


## 属性那四块从上到下一块挨一块，缝一样宽，正好铺到底
func piled(what: String) -> void:
	var sh := sheet()
	var y := 24.0
	for c: Control in [sh.get("_lvl"), sh.get("_road"), sh.get("_tiles")[0], sh.get("_feed")]:
		need(absf(c.position.y - y) < 0.5, "%s：上下没对齐 %.1f，该在 %.1f" % [what, c.position.y, y])
		y = c.position.y + c.size.y + 14.0
	need(absf(y - 14.0 + 24.0 - float(sh.get("H"))) < 0.5, "%s：没铺到底 %.1f" % [what, y])


func start(tab: String) -> void:
	open("res://scripts/loadout/lo_page.gd", tab)
	for i in 600:
		await process_frame
		if bool(page.call("settled")):
			return


## 短句里出现的数，这一招的全文里都得有；一招都不能漏写；滚动大字的每个字都烘过
func words() -> void:
	var cn := "零一二三四五六七八九"
	var re := RegEx.create_from_string("[两二三四五六七八九十]+")
	var val := func(t: String) -> int:
		t = t.replace("两", "二")
		if not t.contains("十"):
			return cn.find(t.right(1))
		var ab := t.split("十")
		return (cn.find(ab[0]) if ab[0] != "" else 1) * 10 + (cn.find(ab[1]) if ab[1] != "" else 0)
	var n := 0
	K.VK.menu_big(load("res://content/common_cards/textures/msdf_menu.res"))      # 这一段不开页，自己把页上那份大字拿来
	for id: String in Inh.ids():
		if not Inh.playable(id):
			continue
		need(K.VK.big(K.Cap.slant(), Inh.name_of(id) + "／") != K.Cap.slant(), "%s 有字没烘过" % Inh.name_of(id))
		for i in 4:
			var row := Inh.skill_row(id, i)
			need(Inh.skill_glyph(id, i) != "" and Inh.skill_glyph(id, i, true) != "", "%s 第 %d 招圆钮上没字" % [id, i + 1])
			for j in 2:
				var short := Text.line(id, i, j == 1)
				var full := str(row[["desc", "awake"][j]])
				need(short != "" and short.length() <= 16, "%s 第 %d 招没有短句，或者一行放不下：%s" % [id, i + 1, short])
				var have := {}
				for m in RegEx.create_from_string("[0-9]+").search_all(full):
					have[int(m.get_string())] = true
				for m in re.search_all(full):
					have[val.call(m.get_string())] = true
				for m in re.search_all(short):
					n += 1
					need(have.has(val.call(m.get_string())), "%s 第 %d 招写了「%s」，全文里没有：%s" % [Inh.name_of(id), i + 1, m.get_string(), short])
	need(n > 60, "短句里的数没查到几个：%d" % n)


func looks() -> void:
	await start("grow:jingang_fozhang")
	await snap("stats")
	still("属性")
	# 四块左右都对齐
	var sh := sheet()
	var tiles: Array = sh.get("_tiles")
	for c: Control in [sh.get("_lvl"), sh.get("_road"), tiles[0], sh.get("_feed")]:
		need(absf(c.position.x - (tiles[0] as Control).position.x) < 0.5, "左边没对齐 %.1f" % c.position.x)
	for c: Control in [sh.get("_lvl"), sh.get("_road"), tiles[2], sh.get("_feed")]:
		need(absf(c.position.x + c.size.x - float(sh.call("x1"))) < 0.5, "右边没对齐 %.1f" % (c.position.x + c.size.x))
	piled("满级")
	need((sh.get("_feed") as Control).size.y < 100.0, "没得喂还空着一大块")
	await idle_draws("属性")
	await click("tab:skills")
	await snap("skills")
	still("技能")
	await idle_draws("技能")
	await click("sk:2")
	await snap("skills2")
	still("换一招")
	await click("sk:3")
	need(int(sheet().get("_sel")) == 3, "点了没换过去")
	await snap("skills3")
	await click("tab:wake")
	await snap("wake")
	still("觉醒")
	await idle_draws("觉醒")
	await click("lamp:0")
	await snap("wake0")
	still("看一盏")
	await click("tab:stats")
	await secs(0.5)
	need(sheet().get("_feed") != null, "翻不回属性")
	still("翻回来")
	await shut_page()


func moves() -> void:
	# 从中间条的一张小卡飞过来
	await start("hub")
	await secs(0.8)
	page.call("go", "grow", {"id": "jingang_fozhang", "tab": "stats", "from": Rect2(700, 260, 190, 403)})
	for i in 6:
		await snap("in%d" % i, 0.05)
	await secs(0.5)
	still("飞进来")
	page.call("on_tab", "skills")
	for i in 3:
		await snap("turn%d" % i, 0.07)
	await secs(0.4)
	page.call("on_tab", "stats")
	for i in 3:
		await snap("back%d" % i, 0.07)
	await secs(0.5)
	var to := str((pane().get("_ids") as Array)[2])
	pane().call("pick", to)
	for i in 4:
		await snap("pick%d" % i, 0.07)
	await secs(0.5)
	still("换一枚")
	await shut_page()


func acts() -> void:
	await start("grow")
	await secs(0.8)
	need(who() == "hualong", "空着该进本命")
	need(where("bind") == Vector2.INF, "已经带着的还能带")
	# 换到能喂的一枚
	var a := ""
	for id: String in pane().get("_ids"):
		if Store.cnt(id) >= 3 and Store.lv(id) < 20:
			a = id
			break
	await choose(a)
	await secs(0.5)
	still("换了一枚")
	piled("能喂的")
	need((sheet().get("_feed") as Control).size.y > 150.0, "能喂的那块没撑开")
	var n0 := Store.cnt(a)
	var l0 := Store.lv(a)
	need(int(sheet().get("_n")) == 1, "一开始该是 1 份")
	await click("feed+")
	need(int(sheet().get("_n")) == 2, "加不上")
	await click("feed-")
	need(int(sheet().get("_n")) == 1, "减不掉")
	# 拖到底
	await secs(0.2)
	var o: Vector2 = (page.call("band") as Rect2).position
	var sr: Rect2 = sheet().get("_slide_r")
	await swipe(o + sr.position, o + Vector2(sr.end.x + 60.0, sr.position.y))
	need(int(sheet().get("_n")) == Store.train_max(a), "拖不到头")
	await snap("feed")
	# 先失败一次：什么都不能变
	f.fail = "RATE_LIMITED"
	await click("train")
	await wait_trade()
	need(Store.cnt(a) == n0 and Store.lv(a) == l0, "没成也扣了")
	need(str(page.get("_msg")).contains("太快"), "失败没说原因：" + str(page.get("_msg")))
	var use := Store.train_max(a)
	var to: int = Store.train_preview(a, use)["lv"]
	await click("train")
	await process_frame
	need(where("train") == Vector2.INF, "升着的时候还能再点")
	await wait_trade()
	await snap("train", 0.12)
	await secs(0.9)
	need(Store.lv(a) == to and Store.cnt(a) == n0 - use, "升得不对 %d %d" % [Store.lv(a), Store.cnt(a)])
	need(int(sheet().get("_lv")) == to and absf(float(sheet().get("_v")) - float(sheet().call("_now"))) < 0.001, "大数没跟上")
	still("升完")
	piled("升完")
	await snap("trained")
	need(where("train") == Vector2.INF, "没份数了还能升")
	await idle_draws("升完")
	# 没份数：直接给一条去抽的路
	need(str((sheet().call("actions") as Array)[0][0]) == "draw", "没份数了，没说去哪儿弄 %s" % [sheet().call("actions")])
	# 没份数也带不上
	need(where("bind") == Vector2.INF or Store.cnt(a) > 0, "没份数还能带上")
	# 没带着的那枚全喂掉，要先提醒
	for id: String in pane().get("_ids"):
		if Store.cnt(id) >= 2 and Store.train_max(id) == Store.cnt(id) and not Store.is_bound(id):
			await choose(id)
			await secs(0.5)
			sr = sheet().get("_slide_r")
			await swipe(o + sr.position, o + Vector2(sr.end.x + 60.0, sr.position.y))
			need(int(sheet().get("_n")) == Store.cnt(id), "全喂拖不到头")
			await snap("warn")
			break
	# 觉醒
	var b := ""
	for id: String in pane().get("_ids"):
		if Store.can_awaken(id):
			b = id
			break
	need(b != "", "假账号里没有能觉醒的")
	await choose(b)
	await click("tab:wake")
	await snap("can")
	var w0 := Store.aw(b)
	var c0 := Store.cnt(b)
	var had := Profile.shards()
	var cost := int(Store.awaken_progress(b)[2])
	f.fail = "INSUFFICIENT_SHARDS"
	await click("awaken")
	await wait_trade()
	need(Store.aw(b) == w0 and int(sheet().get("_aw")) == w0, "没成灯也亮了")
	await click("awaken")
	await wait_trade()
	for i in 3:
		await snap("lit%d" % i, 0.09)
	await secs(1.0)
	need(Store.aw(b) == w0 + 1 and Store.cnt(b) == c0 and Profile.shards() == had - cost, "觉醒不对，扣了份数，或者碎片没扣对")
	need(int(sheet().get("_aw")) == w0 + 1 and int(sheet().get("_sel")) == w0, "灯没亮")
	still("觉醒完")
	await idle_draws("觉醒完")
	await snap("lit")
	# 带上：先看提醒，失败、成功
	var e := ""
	for id: String in pane().get("_ids"):
		if Store.cnt(id) > 0 and not Store.is_bound(id):
			e = id
			break
	await choose(e)
	await click("tab:stats")
	await click("bind")
	await snap("ask")
	need(deal() != null, "没弹出来")
	f.fail = "STALE_ACCOUNT"
	await click("yes")
	await wait_deal()
	need(Store.is_bound("hualong"), "没成也换了")
	await click("yes")
	await wait_deal()
	await snap("bound", 0.6)
	need(Store.is_bound(e), "没带上")
	await click("yes")
	await secs(0.6)
	need((pane().get("_badge") as Control).visible, "本命牌没挂上")
	still("带上以后")
	await snap("mine")
	# 换回化龙：没有份数，点不了
	await choose("hualong")
	need(where("bind") == Vector2.INF, "化龙没份数还能带")
	await snap("hualong")
	# 头像带能横滑
	var st: Control = pane().get("_strip")
	var mid := o + st.position + st.size * Vector2(0.8, 0.5)
	var s0 := float(pane().get("_sx"))
	await swipe(mid, mid - Vector2(260.0, 0.0))
	await secs(0.8)
	need(float(pane().get("_sx")) > s0 + 100.0, "头像带滑不动")
	need(who() == "hualong", "滑一下就换人了")
	await idle_draws("滑完")
	# 卡往左一甩，下一枚
	var cm := o + Vector2(float(pane().get("lw")) * 0.5, 300.0)
	var was := (pane().get("_ids") as Array).find(who())
	await swipe(cm, cm - Vector2(240.0, 0.0), 6)
	await secs(0.7)
	need((pane().get("_ids") as Array).find(who()) == was + 1, "甩卡没换到下一枚")
	still("甩完")
	await shut_page()


func edges() -> void:
	# 满级、全觉醒
	var top := ""
	for r: Array in f.inh["owned"]:
		if int(r[3]) >= 30:
			top = str(r[0])
	await start("grow:" + top)
	await snap("max")
	need(where("train") == Vector2.INF, "满级还能喂")
	need((sheet().call("actions") as Array).is_empty() and where("bind") != Vector2.INF, "满级该只剩「带上」 %s" % [pane().call("actions")])
	await click("tab:skills")
	await snap("max_sk")
	await click("tab:wake")
	await snap("max_wake")
	still("满级")
	need(pane().call("actions") == [["bind", "带上", "go", 160.0]], "全亮了该只剩「带上」 %s" % [pane().call("actions")])
	# 正看着的这枚账号里没了、份数变了
	for r: Array in f.inh["owned"]:
		if str(r[0]) == top:
			r[2] = 0
	f.push()
	await secs(0.3)
	need(where("bind") == Vector2.INF and where("draw") != Vector2.INF, "全亮了又没份数，带不上，也没给路 %s" % [pane().call("actions")])
	await click("tab:stats")
	need(str((sheet().call("actions") as Array)[0][0]) == "draw", "满级又没份数，带不上，也没给路")
	await click("tab:wake")
	# 前面刚把它带上的话先换回来，带着一枚自己没有的，账号不收
	f.inh["bound"] = "hualong"
	f.inh["owned"] = (f.inh["owned"] as Array).filter(func(r: Array) -> bool: return str(r[0]) != top)
	f.push()
	await secs(0.8)
	need(who() != top and who() != "", "没了还停在那枚上")
	still("没了以后")
	# 改窗口大小：停在原来那枚、那张纸上
	var id := who()
	root.size = root.size - Vector2i(120, 0)
	await secs(0.5)
	need(who() == id and str(pane().get("tab")) == "wake", "改了窗口大小就回去了")
	still("改窗口")
	root.size = root.size + Vector2i(120, 0)
	await secs(0.3)
	await shut_page()
	# 新号：只有化龙一枚，7 级还变不了
	f.fresh(7)
	f.inh["owned"] = [["hualong", 1, 0, 1, 0.0, 0]]
	f.inh["bound"] = "hualong"
	f.push()
	await start("grow")
	await snap("new")
	need(str(page.get("_foot_s")).contains("%d 级" % Unl.lv_of("tier4")), "变不了身没提醒：" + str(page.get("_foot_s")))
	await click("tab:skills")
	await click("sk:3")
	await snap("new_sk")
	await click("tab:wake")
	await snap("new_wake")
	var foot := str(page.get("_foot_s"))
	need(foot.contains("%d 级" % Unl.lv_of("awaken")) and foot.contains("%d 级" % Unl.lv_of("tier4")), "觉醒键几级能用没写：" + foot)
	still("新号")
	await shut_page()
	# 一枚都没有
	f.inh["owned"] = []
	f.inh["bound"] = ""
	f.push()
	await start("grow")
	await snap("none")
	still("一枚都没有")
	await click("tab:wake")
	await secs(0.3)
	# 看着看着抽到了一枚
	f.inh["owned"] = [["tianyu_jianjue", 1, 1, 1, 0.0, 0]]
	f.push()
	await secs(0.6)
	need(who() == "tianyu_jianjue", "有了也没摆出来")
	still("刚有第一枚")
	await snap("first")
	await shut_page()
	# 有一枚、没份数：点「去抽」关掉这页，接着开抽传承
	f.inh["owned"] = [["tianyu_jianjue", 1, 0, 1, 0.0, 0]]
	f.push()
	await start("grow")
	await click("draw")
	need(is_instance_valid(page) and str(page.get("next")) == "inherit", "没份数时去抽没去成")
	await secs(0.5)
	# 传承还没开的号：不给去抽，写几级开
	f.fresh(Unl.lv_of("inherit") - 1)
	f.inh["owned"] = []
	f.inh["bound"] = ""
	f.push()
	await start("grow")
	need(where("draw") == Vector2.INF, "没开放也能去抽")
	need(str(pane().call("actions")).contains("%d 级开放" % Unl.lv_of("inherit")), "没写几级开放")
	await shut_page()
	f.fresh(Unl.lv_of("inherit"))
	# 空着的时候按钮去抽传承
	f.inh["owned"] = []
	f.push()
	await start("grow")
	# 自检里没人接着开下一页，这页当帧就收走，所以点完马上看
	await click("draw")
	need(is_instance_valid(page) and str(page.get("next")) == "inherit", "去抽没去成")
	await secs(0.5)
	need(not is_instance_valid(page) and not root.disable_3d, "关了没收干净")
