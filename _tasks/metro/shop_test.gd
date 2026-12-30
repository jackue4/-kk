extends "res://_tasks/metro/ui_case.gd"
## 商店：四类货、进场和换类的动作、买成 / 买不成 / 仓库满 / 没钱 / 等级不够 / 断线 / 定制次数用完和换周。
## --part=look 看样子，buy 买道具装备，order 定制，blade 剑光，gate 没开放、断线、直达和改窗口大小，
## esc 弹窗开着按 Esc，room 仓库满了点「去扩容」真的走到备战的背包；不给就都走。

const D := preload("res://scripts/shop/sh_data.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const VhOwn := preload("res://scripts/vehicle/vh_own.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const PAGE := "res://scripts/shop/sh_page.gd"
const GATE := "res://scripts/entry_gate.gd"      # 用到才 load：和商店的数据一起 preload，退出时引擎会报一串没放掉的资源

var _box := {}                   # 刚进来时的仓库，每段开头还原


## 顶替 level_select 和 hud，和 gate_test.gd 里的一样：关掉以后接着开 next 那页
class Host extends Control:
	var page: Control

	func page_of(tab: String) -> String:
		return "shop" if tab.begins_with("shop") else "prep"

	func _open_abode(tab: String) -> void:
		page = (load(PAGE if page_of(tab) == "shop" else "res://scripts/loadout/lo_page.gd") as GDScript).new()
		add_child(page)
		page.set_process_input(false)
		page.call("_set_tab", tab)
		page.connect("closed", func() -> void:
			if str(page.get("next")) != "":
				(load(GATE) as GDScript).open(self, self, str(page.get("next")), page))

	func _mouse_back() -> void:
		pass


## 真的键盘、鼠标不许进来：藏着的测试窗口会抢到系统焦点，人在别的窗口按 Esc，弹窗就在这边自己关了
## （2026-12-29 查清的偶发失败）。自检的点击是直接叫 page._input 的，不受影响
func open(path: String, tab := "") -> void:
	super(path, tab)
	page.set_process_input(false)


func cases() -> void:
	name_ = "shop"
	f.rich()
	need(f.bind(), "假账号没被收下")
	_box = f.box.duplicate(true)
	for k: String in ["look", "buy", "order", "blade", "gate", "esc", "room"]:
		if part in ["", k]:
			again()
			await call(k)
			await shut_page()
	f.unbind()


func cat() -> String:
	return str(pane().get("cat"))


func look() -> void:
	open(PAGE)
	for i in 5:
		await snap("enter%d" % i, 0.05)
	await snap("tool")
	still("道具")
	await idle_draws("道具")
	await click("cat:gear")
	await snap("turn1", 0.04)
	await snap("turn2", 0.05)
	await snap("gear")
	need(cat() == "gear", "没换到装备")
	still("装备")
	await click("cat:order")
	await snap("order")
	still("定制")
	await click("slot:core")
	await click("set:chant")
	await snap("order2")
	still("定制选过")
	await idle_draws("定制")
	await click("cat:blade")
	await snap("blade")
	still("剑光")
	await click("skin:nocturne")
	await snap("blade_turn", 0.08)
	await snap("blade2")
	still("剑光选过")
	await idle_draws("剑光")


## 每段开头都一样：钱够、等级够，仓库是刚进来的样子（上一段塞满的不留下来）
func again() -> void:
	f.box = _box.duplicate(true)
	var week: Array = Profile.weekly().duplicate()      # 假服务端换周不会自己清；后头有几项跟着现行格式走
	for i in range(1, week.size()):
		week[i] = 0
	f.row["weekly"] = week
	f.row["lingshi"] = 86420
	f.row["lv"] = 36
	f.row["stash_cap"] = 60
	f.push()


func money() -> int:
	return Profile.lingshi()


func count(use: String) -> int:
	return Profile.stash().filter(func(it: Dictionary) -> bool: return str(it.get("use", "")) == use).size()


## 仓库塞到只剩 left 格
func fill(left: int) -> void:
	while f._free() > left:
		f.box["stash"].append(f.gear(0, "badge"))
	f.push()


## 弹窗里点「买下」，等结果
func pay(shot := "", at := "yes") -> void:
	if shot != "":
		await snap(shot + "_ask")
	await click(at)
	await wait_deal()
	if shot != "":
		await snap(shot + "_done", 1.3)


## 收下，弹窗关掉
func take() -> void:
	await click("yes", 0.7)
	await secs(0.5)
	need(deal() == null, "弹窗没关")


## 这一笔应该没成：弹窗还开着，钱没动
func refused(what: String, had: int) -> void:
	need(deal() != null and str(deal().get("st")) == "ask" and money() == had, "%s：该留在弹窗里、钱不动" % what)


func buy() -> void:
	open(PAGE, "goods")
	await secs(0.6)
	need(cat() == "tool", "goods 没到道具")
	var had := money()
	var n := count("reveal")
	await click("g:0")
	await secs(0.5)
	need(int(deal().get("_max")) == 10, "仓库有空、钱够，最多该是十张，现在 %d" % int(deal().get("_max")))
	await click("n:1")
	await click("n:1")
	need(int(deal().get("n")) == 3, "点两下加号变成 %d 张" % int(deal().get("n")))
	# 按住一直加，松手不再多一张；再一下一下减回来
	var at := where("n:1")
	_mouse(at, true)
	await secs(0.8)
	var many := int(deal().get("n"))
	_mouse(at, false)
	await secs(0.1)
	need(many > 4 and int(deal().get("n")) == many, "按住加号到 %d 张，松手变成 %d 张" % [many, int(deal().get("n"))])
	for i in many - 3:
		await click("n:-1", 0.02)
	await pay("buy")
	need(count("reveal") == n + 3 and money() == had - 640 * 3, "三张寻宝符没到账：%d 张 %d" % [count("reveal") - n, had - money()])
	await take()
	await snap("bought", 0.2)
	still("买完", func(_c: Control) -> bool: return false)
	# 装备：到手那件要亮主词条
	await click("cat:gear")
	await secs(0.6)
	had = money()
	n = Profile.stash().size()
	await click("g:6")
	await pay("gear")
	need(Profile.stash().size() == n + 1 and money() == had - 3600, "精良手套没到账")
	var line := str(((deal().get("got") as Dictionary) if deal().get("got") is Dictionary else {}).get("line", ""))
	need(line == "" or line.contains("主词条"), "到手没亮主词条：" + line)
	await take()
	# 服务端说不行：各种码都留在弹窗里
	for code: String in ["RATE_LIMITED", "INVALID_GOOD", "STALE_ACCOUNT"]:
		had = money()
		f.fail = code
		await click("g:1")
		await pay()
		await secs(0.5)
		refused(code, had)
		if code == "RATE_LIMITED":
			await snap("refused", 0.1)
		await click("no")
		await secs(0.4)
	# 等结果的时候别处把钱花掉了
	f.after = func() -> void: f.row["lingshi"] = 100
	await click("g:0")
	await pay()
	f.push()
	need(money() == 100 and str(deal().get("st")) != "done", "钱没了还买成了 %d %s" % [money(), deal().get("st")])
	await snap("poor")
	await click("no")
	await secs(0.5)
	await snap("poor_page")
	need(where("g:0") != Vector2.INF, "没钱也该看得见货")
	# 买到一半没有准信：对账以后才说话
	f.row["lingshi"] = 9000
	f.push()
	await secs(0.3)
	f.fail = "COMMIT_UNKNOWN"
	had = money()
	await click("g:0")
	await secs(0.5)
	await click("yes")
	await secs(1.0)
	need(str(deal().get("st")) == "wait", "没等到准信不该有结论")
	await wait_deal()
	need(deal() == null or str(deal().get("st")) != "wait", "一直卡在等")
	need(money() == had, "没办成的钱不该少")
	if deal() != null:
		await click("no" if str(deal().get("st")) == "ask" else "yes")
		await secs(0.4)
	# 仓库满：弹窗给去扩容的路；只剩两格时最多两张
	f.row["lingshi"] = 50000
	fill(2)
	await click("cat:tool")
	await secs(0.5)
	await click("g:1")
	await secs(0.5)
	need(int(deal().get("_max")) == 2, "剩两格时最多该是两张，现在 %d" % int(deal().get("_max")))
	await click("no")
	fill(0)
	await secs(0.5)
	await snap("full_page")
	need(where("stash") != Vector2.INF, "仓库满了页脚该有去扩容")
	await click("g:0")
	await snap("full_ask")
	need(where("fix") != Vector2.INF, "仓库满了弹窗该给去扩容")
	await click("no")
	f.row["stash_cap"] = 70
	f.push()
	await secs(0.5)
	need(where("stash") == Vector2.INF, "有空位了还让去扩容")


func order() -> void:
	open(PAGE, "shop:order")
	await secs(0.6)
	need(cat() == "order", "shop:order 没直达")
	need(int(pane().call("actions")[0][5]) == 24000, "下单按钮上的价钱不对：%s" % [pane().call("actions")[0]])
	await click("slot:watch")
	await click("set:bladedance")
	for i in 3:
		var had := money()
		var n := Profile.stash().size()
		if i == 0:
			await click("order")
			await snap("order_ask")
			f.fail = "ORDER_LIMIT"
			await pay()
			refused("ORDER_LIMIT", had)
			await snap("order_no", 0.3)
			await click("yes")
			await wait_deal()
			await snap("order_done", 1.3)
		else:
			await click("order")
			await pay("", "yes")
		need(str(deal().get("st")) == "done" and Profile.stash().size() == n + 1 and money() == had - 24000, "第 %d 单没做成" % (i + 1))
		var it: Dictionary = Profile.stash()[-1]
		need(it["slot"] == "watch" and it["set"] == "bladedance" and int(it["tier"]) >= 3 and not bool(it["unid"]), "做出来的不是要的那件")
		await take()
	await snap("order_out")
	need(where("order") == Vector2.INF, "三单做完了还能下单")
	need(str(pane().call("actions")[0][1]).contains("周一"), "做完了没写什么时候再来")
	# 做出传说：标题换一句，词条照写
	var top: Dictionary = (D.order(page, "glove", "assault")["ok"] as Callable).call({"gain": [[f.gear(4, "glove", "assault"), 1]]})
	need(str(top["title"]).contains("传说") and str(top["line"]).contains("主词条"), "做出传说没喊出来")
	# 换周：服务端时间过了周一四点，又有三单
	f.now += 7 * 86400000
	f.push()
	await secs(0.4)
	need(D.Trade.orders_left() == 3 and where("order") != Vector2.INF, "换周以后没恢复")
	# 差钱：按不动，写差多少
	f.row["lingshi"] = 20000
	f.push()
	await click("order")
	await snap("order_poor")
	var out: int = f.t.sent.size()
	await click("yes")
	await secs(0.3)
	need(f.t.sent.size() == out, "钱不够还发出去了")
	await click("no")


func blade() -> void:
	f.row["blade"] = ["aurora"]
	f.push()
	open(PAGE, "skin")
	await secs(0.6)
	need(cat() == "blade", "老名字 skin 没到剑光")
	for id in Ws.ORDER:
		need(Item.skin(id)["col"] == VhOwn.Q_COL[Ws.SKINS[id]["q"]], id + "：弹窗里的品质颜色和货架对不上")
	await snap("blade_new")
	await click("skin:thunder")
	var had := money()
	await click("act:thunder")
	await pay("skin")
	need(Ws.owned("thunder") and Ws.worn() == "thunder" and money() == had - Ws.price("thunder"), "紫电没买下来、没换上")
	await take()
	await snap("blade_own")
	await click("skin:aurora")
	await click("act:aurora")
	await wait_trade()
	need(Ws.worn() == "aurora", "没换回极光")
	await snap("blade_wear", 0.3)
	# 买不起的点了价签也不会发出去
	await click("act:neon")
	await secs(0.6)
	var out: int = f.t.sent.size()
	await click("yes")
	await secs(0.3)
	need(f.t.sent.size() == out and deal() != null, "买不起还发出去了")
	await click("no")
	# 换上失败
	f.fail = "RATE_LIMITED"
	await click("act:thunder")
	await wait_trade()
	need(Ws.worn() == "aurora", "没办成却换上了")
	await secs(1.2)
	still("剑光换完")


func gate() -> void:
	# 路由
	for r: Array in [["", "tool"], ["shop", "tool"], ["goods", "tool"], ["tool", "tool"], ["shop:gear", "gear"], ["gear", "gear"], ["shop:order", "order"], ["order", "order"], ["shop:blade", "blade"], ["blade", "blade"], ["skin", "blade"], ["shop:skin", "blade"], ["乱写", "tool"]]:
		need(D.cat_of(r[0]) == r[1], "%s 该到 %s" % [r[0], r[1]])
	# 20 级：定制还没开
	f.fresh(20)
	f.row["blade"] = ["aurora"]
	f.push()
	# 刚进门、门还在往上收就点没开放的：门得落回来
	open(PAGE)
	await secs(0.05)
	# 一帧画一块，牌子画出来了才点得到；开页头 0.3 秒页不收点击。能点的那一帧就按下松开
	while pane() == null or where("cat:order") == Vector2.INF or float(page.get("_t")) < 0.32:
		await process_frame
	var p := where("cat:order")
	_mouse(p, true)
	_mouse(p, false)
	await secs(0.8)
	var door: Control = pane().get("_door")
	need(door.visible and (door.get("slip") as Vector2).length() < 0.6, "没开放的那类门没关上")
	for id: String in ["cat:gear", "cat:order", "cat:tool", "cat:gear"]:
		await click(id, 0.06)
	await secs(0.9)
	need(cat() == "gear" and not door.visible, "连着换类以后不对：%s %s" % [cat(), door.visible])
	still("连着换类")
	await shut_page()
	open(PAGE, "order")
	await snap("lock")
	still("没开放")
	await idle_draws("没开放")
	need(where("order") == Vector2.INF, "没开放还能下单")
	await click("cat:gear")
	await snap("unlock1", 0.12)
	await snap("unlock2")
	still("从没开放换出来")
	await click("g:5")
	await snap("fresh_ask")
	await click("no")
	await click("cat:order")
	await snap("lock1", 0.1)
	await secs(0.6)
	# 看着看着升到 21 级：门自己开
	f.row["lv"] = 21
	f.push()
	await secs(0.9)
	need(where("order") != Vector2.INF, "升到 21 级没开门")
	await snap("lvup")
	still("开门以后")
	# 开着弹窗改窗口大小，再买
	f.row["lingshi"] = 90000
	f.push()
	await click("cat:tool")
	await secs(0.5)
	await click("g:0")
	await secs(0.6)
	root.size = Vector2i(root.size.x - 160, root.size.y)
	await secs(0.5)
	var had := money()
	await pay()
	await take()
	need(money() < had, "改了窗口大小以后没买成")
	need(cat() == "tool", "改了窗口大小丢了分类：" + cat())
	await secs(0.8)
	still("改完大小")
	root.size = Vector2i(root.size.x + 160, root.size.y)
	await secs(0.5)
	# 断线：话说清楚，点了不发
	await click("cat:order")
	await secs(0.6)
	f.t.ready = false
	await secs(0.9)
	await snap("off", 0.1)
	need(str(pane().call("note")).contains("断线") and where("order") == Vector2.INF, "断线没说")
	f.t.ready = true
	await secs(0.9)
	need(where("order") != Vector2.INF, "连回来没恢复")
	await _cut()
	# 7 级：整家店没开
	f.row["lv"] = 7
	f.push()
	await secs(0.8)
	await snap("lock7")
	need(where("g:0") == Vector2.INF, "没到级还能买")


## 选好三张按下买下，断线断到放开界面：数不能自己变回一张；接上以后上限照新账号算
func _cut() -> void:
	await click("cat:tool")
	await secs(0.6)
	await click("g:0")
	await secs(0.5)
	await click("n:1")
	await click("n:1")
	f.mute = true
	await click("yes", 0.1)
	f.t.ready = false
	f.emit("state", {"state": "closed"})
	(page.get("trade").get("_t") as Dictionary)["secs"] = 100.0
	await secs(0.3)
	need(deal() != null and str(deal().get("st")) == "ask" and int(deal().get("n")) == 3, "断线放开以后，选的三张变成 %s 张" % (deal().get("n") if deal() != null else "弹窗没了"))
	# 还没接上又按：说断线了，数还在，钱不发
	var out: int = f.t.sent.size()
	await click("yes", 0.2)
	need(f.t.sent.size() == out and int(deal().get("n")) == 3 and str(deal().get("_msg")) != "", "断着线又按买下：%d 张「%s」" % [int(deal().get("n")), deal().get("_msg")])
	f.mute = false
	f.row["lingshi"] = 640 * 2
	f.t.ready = true
	f.round_no += 1
	f.scene("lobby")
	f.push()
	await secs(0.6)
	need(int(deal().get("n")) == 2 and int(deal().get("_max")) == 2, "接上以后只剩两张的钱，却是 %d／%d" % [int(deal().get("n")), int(deal().get("_max"))])
	await click("no")


func _esc() -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.pressed = on
		page.call("_input", e)


## 按 Esc：问的时候等于「算了」，等结果的时候不理，看结果的时候等于「收下」；弹窗没了再按才关店
func esc() -> void:
	open(PAGE, "shop:order")
	await secs(0.6)
	var had := money()
	await click("order")
	await secs(0.6)
	_esc()
	await secs(0.4)
	need(deal() == null and money() == had and float(page.get("_closing")) < 0.0, "问的时候按 Esc 该只关弹窗、不花钱")
	await click("order")
	await secs(0.6)
	f.lag = 0.6
	await click("yes")
	await secs(0.1)
	_esc()
	need(deal() != null and str(deal().get("st")) == "wait", "等结果的时候 Esc 不该关掉弹窗")
	await wait_deal()
	f.lag = 0.12
	need(deal() != null and str(deal().get("st")) == "done" and money() == had - 24000, "Esc 以后这一单该照样成 %s %d" % [deal().get("_msg") if deal() != null else "弹窗没了", money() - had])
	_esc()
	await secs(0.4)
	need(deal() == null and cat() == "order", "看结果的时候按 Esc 该只关弹窗")
	_esc()
	await secs(0.4)
	need(not is_instance_valid(page), "没有弹窗时按 Esc 该关店")


## 背包满了：弹窗里点「去扩容」，关商店、开备战的背包；页脚那颗也走一遍。扩到头了还满，两处都改成去卖东西
func room() -> void:
	var host := Host.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	for w: Array in [["fix", 60], ["stash", 60], ["fix", 120], ["stash", 120]]:
		var way := str(w[0])
		var top := int(w[1]) == 120
		var word := "去卖东西" if top else "去扩容"
		f.row["stash_cap"] = w[1]
		f.push()
		fill(0)
		(load(GATE) as GDScript).open(host, host, "shop")
		await _landed(host, "sh_page.gd", "商店")
		need((pane().call("actions") as Array).any(func(e: Array) -> bool: return str(e[0]) == "stash" and str(e[1]) == word), "页脚没写" + word)
		if way == "fix":
			await click("g:0")
			await snap("room_ask" + ("_top" if top else ""))
			need(str((deal().call("_of", "fix", []) as Array)[0]) == word, "弹窗没写" + word)
		await click(way)
		await _landed(host, "lo_page.gd", "%s %s" % [way, word])
		if top:
			need(str(page.call("tab_key")) == "gear" and bool(pane().get("_sell")), "去卖东西没进批量卖：%s" % page.call("tab_key"))
		else:
			need(str(page.call("tab_key")) == "pack", "去扩容没落在背包：%s" % page.call("tab_key"))
		await snap("room_%s%s" % [way, "_top" if top else ""])
		still(word + "以后")
		await shut_page()
		need(not root.disable_3d, "%s再关掉，3D 没恢复" % word)
	f.row["stash_cap"] = 60
	f.push()
	host.queue_free()


## 等 file 那页开出来、转场也撤了
func _landed(host: Control, file: String, what: String) -> void:
	for i in 1500:
		await process_frame
		var p: Variant = host.get("page")
		if is_instance_valid(p) and (p.get_script() as Script).resource_path.ends_with(file) and float(p.get("_closing")) < 0.0 and bool(p.call("settled")) and not bool((load(GATE) as GDScript).call("busy")):
			page = p
			return
	need(false, what + "：没开出来")
