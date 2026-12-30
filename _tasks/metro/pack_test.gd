extends "res://_tasks/metro/ui_case.gd"
## 背包页：进场、分类、卖一堆、材料全卖、扩容（仓库和储物戒）、挪进挪出、满了、没钱、东西没了、空的。
## --part=a 看样子 / m 买卖 / b 挪动和满了 / c 空的、少的、断线 / g 从公用转场进来；不给就全走
## 平时用只装背包一屏的壳，别的屏没写完也能跑；--part=real 用真的备战页走一遍

const Pack := preload("res://scripts/loadout/lo_pack.gd")
const Gate := preload("res://scripts/entry_gate.gd")
const GateTest := preload("res://_tasks/metro/gate_test.gd")


class Shell:
	extends "res://scripts/metro/mt_page.gd"

	func first() -> Array:
		return ["pack", {}]

	func tabs_of(_k: String) -> Array:
		return [["hub", "搭配"], ["gear", "装备"], ["pack", "背包"]]

	func make(k: String) -> Pane:
		return Pack.new() if k == "pack" else Pane.new()

	func to_shop(cat := "") -> void:
		leave_to("shop:" + cat)


func at_pack() -> void:
	if part == "real":
		open("res://scripts/loadout/lo_page.gd", "pack")
	else:
		page = Shell.new()
		root.add_child(page)


func cases() -> void:
	name_ = "pack"
	f.rich()
	need(f.bind(), "假账号没被收下")
	if part in ["", "a", "real"]:
		await looks()
	if part in ["", "m"]:
		await money()
	if part in ["", "b"]:
		again()
		await moves()
		await full()
	if part in ["", "c"]:
		await few()
		await none()
	if part in ["", "g"]:
		again()
		await gate()
	f.unbind()


## 上一段把东西卖光了、扩过了：退回刚开始的样子，一口气全跑和拆开跑才是同一套
func again() -> void:
	f.box["stash"] = []
	f.row["stash_cap"] = 60
	f.rich()
	f.push()


func looks() -> void:
	at_pack()
	await secs(0.16)
	for i in 6:
		await snap("enter%d" % i, 0.045)
	await snap("all", 1.0)
	still("进场后")
	await idle_draws("背包")
	await click("tab:hub")
	await secs(0.6)
	await click("tab:pack")
	for i in 5:
		await snap("switch%d" % i, 0.03)
	await secs(0.8)
	still("切回来")
	await click("cat:gear")
	await snap("cat_turn", 0.1)
	await snap("gear")
	still("翻到装备")
	need(not (pane().get("_pouch") as Control).visible and str(page.get("_foot_s")) == "点哪件装备，就去它的装备页", "全是装备，口袋该收起来、话写在页脚")
	await swipe(Vector2(900, 600), Vector2(900, 250))
	await snap("scrolled", 0.6)
	await click("cat:mat")
	await snap("mat")
	need((pane().get("_pouch") as Control).visible and str(page.get("_foot_s")) == "", "翻到材料，口袋没回来")
	await click("it:1")
	await snap("picked", 0.1)
	await snap("picked_end")
	still("选了一堆")
	# 改窗口大小，选中的和分类都还在
	var key := str(pane().get("_key"))
	page.call("_layout")
	await secs(0.5)
	need(str(pane().get("_key")) == key and str(pane().get("_cat")) == "mat", "重摆以后选中的丢了")
	await click("cat:")
	await click("cat:gear")
	await click("it:2")
	await secs(0.6)
	need(str(pane().get("key")) == "gear", "点装备没去装备页")
	await shut_page()


func money() -> void:
	at_pack()
	await click("cat:mat", 0.9)
	await click("it:3")
	# 卖三件，进账等于从后往前三件的价
	var it: Dictionary = pane().call("_sel_it")
	var had := Profile.lingshi()
	var many := int((pane().get("_box") as Dictionary)["s"].filter(func(o: Dictionary) -> bool: return Profile.stack_key(o) == Profile.stack_key(it)).size())
	await click("sell")
	await snap("sell")
	need(int(deal().get("n")) == many, "一开始应该是全部 %d 件" % many)
	deal().call("_set_n", 3)
	var want := Trade.sell_value(Profile.stash(), [[Profile.stash().find_custom(func(o: Dictionary) -> bool: return Profile.stack_key(o) == Profile.stack_key(it)), 3]])
	await click("yes")
	await wait_deal()
	need(Profile.lingshi() == had + want and want > 0, "卖三件的钱不对 %d %d" % [Profile.lingshi() - had, want])
	await snap("sold")
	await click("yes")
	await secs(0.8)
	still("卖完")
	need(Profile.stack_key(pane().call("_sel_it")) == Profile.stack_key(it), "没卖光，选中的不该换")
	# 整堆卖光，换旁边的
	await click("sell")
	await click("yes")
	await wait_deal()
	await click("yes")
	await secs(0.8)
	need(not (pane().call("_sel_it") as Dictionary).is_empty() and Profile.stack_key(pane().call("_sel_it")) != Profile.stack_key(it), "卖光了没换到旁边")
	# 限流：退回来，不扣东西
	had = Profile.lingshi()
	f.fail = "RATE_LIMITED"
	await click("sell")
	await click("yes")
	await wait_deal()
	need(str(deal().get("st")) == "ask" and Profile.lingshi() == had, "限流没退回来")
	await click("no")
	await secs(0.5)
	# 弹窗开着，那堆被别处卖光了：弹窗自己收
	await click("sell")
	await secs(0.5)
	var now: Dictionary = pane().call("_sel_it")
	f.box["stash"] = (f.box["stash"] as Array).filter(func(o: Dictionary) -> bool: return Profile.stack_key(o) != Profile.stack_key(now))
	f.push()
	await secs(0.8)
	need(deal() == null, "东西没了弹窗还开着")
	# 弹窗开着改窗口大小
	await click("sell")
	await secs(0.4)
	page.call("_layout")
	f.push()
	await secs(0.3)
	await click("n:1")
	await click("no")
	await secs(0.4)
	await click("mats")
	await snap("mats")
	want = int(pane().get("_mats"))
	had = Profile.lingshi()
	await click("yes")
	await wait_deal()
	await click("yes")
	await secs(0.8)
	need(want > 0 and Profile.lingshi() == had + want and int(pane().get("_mats")) == 0, "材料全卖的钱不对")
	await snap("no_mat")
	await click("cat:tool")
	await snap("tool")
	# 扩容
	await click("cat:")
	await click("grow")
	await snap("grow")
	await click("yes")
	await wait_deal()
	need(Profile.stash_cap() == 70, "没扩到 70")
	await snap("grow_done")
	await click("yes")
	for i in 4:
		await snap("grown%d" % i, 0.1)
	await secs(0.8)
	still("扩完")
	await idle_draws("扩完")
	f.row["lingshi"] = 300
	f.push()
	await click("grow")
	await snap("grow_short")
	await click("yes")
	await secs(0.3)
	need(Profile.stash_cap() == 70, "没钱也扩了")
	await shut_page()


func moves() -> void:
	f.row["lingshi"] = 86420
	f.push()
	at_pack()
	await secs(0.9)
	need(str((pane().call("_sel_it") as Dictionary)["kind"]) == "tool", "一进来该选中道具")
	await click("carry")
	await wait_trade()
	await snap("carry_fly", 0.12)
	await secs(0.6)
	still("带上一件")
	need(Profile.carry().size() == 2, "没带上")
	await click("in:4")
	await wait_trade()
	await snap("back_fly", 0.12)
	await secs(0.7)
	still("放回来")
	need(Profile.carry().size() == 1, "没放回来")
	# 道具也能放进储物戒，再拿出来
	await click("cat:mat")
	await click("in:0")
	await wait_trade()
	await click("cat:tool")
	await click("it:0")
	await snap("tool", 0.5)
	await click("ring")
	await wait_trade()
	need(Profile.ring().size() == 1 and str((Profile.ring()[0] as Dictionary)["kind"]) == "tool", "道具没放进储物戒 %s" % [Profile.ring()])
	await snap("tool_ring", 0.9)
	await click("in:0")
	await wait_trade()
	need(Profile.ring().is_empty(), "道具没从储物戒里拿出来")
	await click("cat:mat")
	await click("it:%d" % (pane().get("_g").get("list") as Array).find_custom(func(e: Dictionary) -> bool: return not e.is_empty() and str((e["it"] as Dictionary)["kind"]) == "herb"))
	await click("ring")
	await wait_trade()
	need(Profile.ring().size() == 1, "材料没放回储物戒")
	await click("cat:tool")
	await click("it:0")
	# 空格子也能放
	for i in 3:
		await click("put:carry")
		await wait_trade()
	need(Profile.carry().size() == 4, "随身没放满 %d" % Profile.carry().size())
	await click("carry")
	await snap("carry_full", 0.3)
	need(Profile.carry().size() == 4, "满了还放进去了")
	# 储物戒：两格，已有一件。能晶占两格放不下，扩一格就行
	await click("cat:mat")
	await click("it:0")
	need(str((pane().call("_sel_it") as Dictionary)["kind"]) == "mat", "材料第一样应该是能晶")
	await click("ring")
	await secs(0.3)
	need(Profile.ring().size() == 1, "放不下还放进去了")
	await click("ring_up")
	await snap("ring_up")
	await click("yes")
	await wait_deal()
	await click("yes")
	await snap("ring_grown", 0.35)
	need(Profile.ring_cap() == 3, "储物戒没扩")
	await click("put:ring")
	await wait_trade()
	await snap("ring_full", 0.9)
	still("戒指放满")
	need(Profile.ring().size() == 2, "能晶没放进去")
	f.fail = "RATE_LIMITED"
	await click("in:0")
	await wait_trade()
	need(Profile.ring().size() == 2, "失败了东西却动了")
	await click("in:0")
	await wait_trade()
	await secs(0.5)
	need(Profile.ring().size() == 1, "没从戒指里拿出来")
	await shut_page()


func full() -> void:
	while Profile.stash_slots(f.box["stash"]) < 60:
		f.box["stash"].append(f.gear(1, "glove"))
	f.row["ring_cap"] = 4
	f.push()
	at_pack()
	await snap("full", 1.2)
	await click("in:4")
	await wait_trade()
	need(Profile.stash_slots() == 60 and Profile.carry().size() == 4, "满了还能拿回来")
	await snap("full_deny", 0.2)
	f.row["stash_cap"] = 120
	f.push()
	await secs(0.3)
	need(where("grow") == Vector2.INF, "最大了还能点扩容")
	await snap("max")
	await shut_page()


func few() -> void:
	f.fresh(12)
	f.row["ring_cap"] = 1
	f.box = {"stash": [f.gear(1, "badge", "", 10), f.Items.herb(0), f.Items.herb(0), f.Items.tool("rune")], "gear": [], "ring": [], "carry": []}
	f.push()
	at_pack()
	await snap("few", 1.2)
	await click("sell")
	await secs(0.5)
	need(int(deal().get("n")) == 1, "道具一开始卖一件")
	await click("no")
	# 账号没了着落：按钮全灰、写断线了，恢复以后又能按
	f.scene("raid")
	await secs(0.7)
	need(where("sell") == Vector2.INF and str(page.get("_foot_s")).begins_with("断线"), "断线了按钮还能点")
	await snap("offline", 0.1)
	f.scene("lobby")
	f.push()
	await secs(0.7)
	need(where("sell") != Vector2.INF, "连上了按钮没回来")
	await shut_page()


func none() -> void:
	f.box["stash"] = [f.gear(1, "badge", "", 10)]
	f.push()
	at_pack()
	await snap("one_gear", 1.0)
	f.row["lv"] = 20
	f.push()
	await click("cat:tool")
	await snap("no_tool")
	still("没有道具")
	f.row["lv"] = 13
	f.push()
	await secs(0.3)
	need(where("shop") == Vector2.INF, "商店还没开就叫人去")
	await snap("no_tool_low")
	f.box["stash"] = []
	f.push()
	await click("cat:")
	await snap("empty_low")
	need(where("shop") == Vector2.INF, "商店还没开，空背包也别叫人去")
	f.row["lv"] = 14
	f.push()
	await secs(0.3)
	await snap("empty")
	await idle_draws("空的")
	need(where("shop") != Vector2.INF, "空的没有去商店")
	await click("shop")
	await secs(0.5)
	need(not is_instance_valid(page) or str(page.get("next")) == "shop:tool", "没去商店")


## 从公用转场进来：窗一开就看得见这一屏的东西，不许再盖一层，0.6 秒里停稳。图是从开窗前几帧起的连续帧
func gate() -> void:
	var host := GateTest.Host.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	await secs(0.3)
	Gate.open(host, host, "stash")
	page = null
	var shots: Array[Image] = []
	var t := -1.0                    # 开窗以后过了多久
	for i in 900:
		await process_frame
		if page == null and is_instance_valid(host.page):
			page = host.page
		if page == null:
			continue
		if t >= 0.0:
			t += minf(root.get_process_delta_time(), 0.04)
		elif bool(page.get("_started")) and page.get("_veil") == null:
			t = 0.0
		if not check and (page.get("_veil") == null or bool((page.get("_veil") as Object).get("_done"))) and i % 2 == 0 and shots.size() < 24:
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(480, int(480.0 * float(im.get_height()) / float(im.get_width())), Image.INTERPOLATE_BILINEAR)
			shots.append(im)
		if t > 0.68:
			break
	need(page != null and str(pane().get("key")) == "pack", "转场后面不是背包")
	still("开窗 0.6 秒以后")
	if not shots.is_empty():
		var sz := shots[0].get_size()
		var out := Image.create(sz.x * 4, sz.y * ceili(shots.size() / 4.0), false, shots[0].get_format())
		for i in shots.size():
			out.blit_rect(shots[i], Rect2i(Vector2i.ZERO, sz), Vector2i((i % 4) * sz.x, floori(i / 4.0) * sz.y))
		out.save_jpg("res://_shots/preview/pack_%s_gate.jpg" % tag, 0.88)
	await shut_page()
	host.queue_free()
