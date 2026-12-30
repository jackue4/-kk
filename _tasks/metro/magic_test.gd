extends "res://_tasks/metro/ui_case.gd"
## 排魔法（scripts/fajue/fj_page.gd）：台子真搭、按真坐标点和拖、账号走假服务端。不进大厅，只要一个能放特效的 3D 根。
## 一段一段跑：look 出图、每种说明都不压别的 / act 点拖换取、台子放出一轮、停着不重画 / none 新号和空账号 / shut 关页（有没有下一页、谁先写的 next）。不写 = 都跑。
## 台子上真打出来的数在 fj_show.gd（--fj-show=page）里查，这儿没有主角。
## 用法：python -I _tasks/metro/run.py _tasks/metro/magic_test.gd [--head] [--web] [--size 844x390] -- --part=look [--tag=pc] [--touch]

const PATH := "res://scripts/fajue/fj_page.gd"
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")


## 当前场景：页开着时要把这两层藏掉、关了还回来
class Hall extends Node3D:
	var hud := Control.new()
	var touch := Control.new()


var hall := Hall.new()
var _done := 0      # 假服务端看到第几条了
var deny := ""      # 下一次排魔法直接回这个码


func cases() -> void:
	name_ = "magic"
	if check:
		root.size = Vector2i(1600, 900)      # 没窗口时是 64 × 64，左列一屏就摆下了，滚不起来
	root.add_child(hall)
	current_scene = hall
	hall.add_child(hall.hud)
	hall.add_child(hall.touch)
	var fx := Node3D.new()
	hall.add_child(fx)
	(load("res://scripts/vfx.gd") as GDScript).set("root", fx)
	f.rich()
	some()
	need(f.bind(), "假账号没绑上")
	process_frame.connect(serve)
	if part in ["", "look"]:
		await look()
	if part in ["", "act"]:
		await act()
	if part in ["", "none"]:
		await none()
	if part in ["", "shut"]:
		await shut()
	f.unbind()


## 玩了一阵的号：36 级六格，排着一条带绝招的，两张被动
func some() -> void:
	var own := {"sword": 3, "ice": 2, "tri": 2, "seek": 1, "pierce": 1, "boomer": 2, "giant": 1, "swift": 1, "orbit": 1, "sky": 1, "burst": 2, "twin": 1,
			"temper": 2, "bounce": 1, "thread": 1, "rime": 3}
	f.row["fajue"] = {"own": own, "chain": ["seek", "tri", "sword", "burst", "ice", ""], "hints": ["jiuxiao", "bingyu"],
			"arts": ["tianjian", "jianlun", "zhoutian"], "xinfa_owned": ["echo", "third", "cold", "frost", "surge"], "xinfa": ["third"]}


## 刚进来的新号：三格、几张入门的
func fresh() -> void:
	f.fresh()
	f.row["fajue"] = {"own": {"sword": 1, "ice": 1, "tri": 1}, "chain": ["tri", "sword", "ice"], "hints": [], "arts": [], "xinfa_owned": [], "xinfa": []}


## 照服务端 configureFajue：格数、张数、有没有这条被动
func serve() -> void:
	while _done < f.t.sent.size():
		var m: Dictionary = f.t.sent[_done]
		_done += 1
		if str(m["op"]) != "fajue":
			continue
		var code := deny
		deny = ""
		var a: Dictionary = m["action"]
		var fj: Dictionary = f.row["fajue"]
		var used := {}
		for id: String in a["chain"]:
			if id != "":
				used[id] = int(used.get(id, 0)) + 1
				if int(used[id]) > int((fj["own"] as Dictionary).get(id, 0)):
					code = "FAJUE_NOT_OWNED"
		for id: String in a["xinfa"]:
			if not (fj["xinfa_owned"] as Array).has(id):
				code = "FAJUE_NOT_OWNED"
		if (a["chain"] as Array).size() != FjDefs.slots_of(int(f.row["realm"])) or (a["xinfa"] as Array).size() > int(FjRules.SLOTS[int(f.row["realm"])]):
			code = "FAJUE_INVALID_LOADOUT"
		if code != "":
			f._refuse(str(m["requestId"]), code)
			continue
		fj["chain"] = (a["chain"] as Array).duplicate()
		fj["xinfa"] = (a["xinfa"] as Array).duplicate()
		f.push(str(m["requestId"]))
		f.emit("game:account-result", {"version": 1, "requestId": str(m["requestId"]), "code": "OK", "recoveryId": f.round_no, "revision": f.rev})


## 开页，等台子搭好、载入页撤掉、进场走完。strip = 进场中间连拍
func up(opts := {}, strip := false) -> void:
	page = (load(PATH) as GDScript).call("open", root, opts)
	var t0 := Time.get_ticks_msec()
	while not bool(page.get("built")) and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	need(bool(page.get("built")), "20 秒没搭好台子")
	while is_instance_valid(page.get("_veil")) and bool((page.get("_veil") as Object).call("covering")):
		await process_frame
	if strip:
		for i in 7:
			await snap("in%d" % i, 0.03)
	await secs(1.8)


func look() -> void:
	await up({}, true)
	await snap("main", 0.3)
	fits("刚开")
	await touch(page.call("_tab_rect", 1).get_center())
	await touch(page.call("_tray_c", 7))      # 凝霜，落进空着的第六格
	await sent()
	await snap("more", 1.6)
	await touch(page.call("_tab_rect", 2).get_center())
	await touch(page.call("_tray_c", 7))
	await sent()
	need(page.get("xinfa") == ["third", "cold"], "被动没装上 %s" % [page.get("xinfa")])
	await snap("passive", 1.6)
	await touch(page.call("_tab_rect", 0).get_center())
	await touch((page.call("_preset_rect", 3) as Rect2).get_center())      # 天剑：学会了的绝招
	await sent()
	need(str((page.get("comp") as Dictionary)["arts"]) == str(["tianjian"]), "绝招没排上 %s" % [page.get("chain")])
	await snap("art", 1.6)
	page.call("_page_roster", 1)
	await secs(0.5)
	page.call("_page_roster", 1)
	await secs(0.6)
	await touch((page.call("_preset_rect", 8) as Rect2).get_center())      # 半张配方：只看，不排
	need((page.get("chain") as Array)[1] == "sky", "点半张配方把格子换了")
	await snap("half", 0.8)
	fits("半张配方")
	await words()
	page.set("_reveal", {"id": "wanjian", "t": 0.0})
	fits("题字")
	await snap("word", 0.9)
	await touch(page.call("_eye_c"))
	await snap("off", 1.0)
	need(not (page.get("_body") as Control).visible, "眼睛点了界面没让开")
	await shut_page()
	fresh()
	f.push()
	await up()
	await snap("new", 0.3)
	fits("新号")
	await shut_page()


## 每一种选中的说明都摆得下、不压别的
func words() -> void:
	var keep := [page.get("sel"), page.get("sel_art"), page.get("tab")]
	page.set("_real", 98765.4)
	page.set("_real_show", 98765.4)
	var all: Array = FjDefs.SPELLS.keys() + FjDefs.MODS.keys() + FjRules.ORDER.map(func(x: String) -> String: return "x:" + x) + FjArts.ORDER.map(func(x: String) -> String: return "a:" + x)
	for id: String in all:
		page.set("sel", "" if id.begins_with("a:") else id)
		page.set("sel_art", id.trim_prefix("a:") if id.begins_with("a:") else "")
		for t: int in [0, 1, 2]:
			page.set("tab", t)
			fits("选中 %s 页签 %d" % [id, t])
	page.set("sel", keep[0])
	page.set("sel_art", keep[1])
	page.set("tab", keep[2])


func fits(what: String) -> void:
	var o: Array = page.call("ui_overlaps")
	need(o.is_empty(), "%s 压住了 %s" % [what, o])


# ------------------------------------------------------------------ 手

func _hand(p: Vector2, on: bool, cancel := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	e.canceled = cancel
	e.position = (page.get("_off") as Vector2) + p * float(page.get("_k"))
	page.call("_gui_input", e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = (page.get("_off") as Vector2) + p * float(page.get("_k"))
	page.call("_gui_input", e)


## 点一下（设计稿坐标）
func touch(p: Vector2) -> void:
	_hand(p, true)
	await process_frame
	_hand(p, false)
	await process_frame


func drag(a: Vector2, b: Vector2, shot := "") -> void:
	_hand(a, true)
	for i in 6:
		_move(a.lerp(b, float(i + 1) / 6.0))
		await process_frame
	if shot != "":
		await snap(shot, 0.2)
	_hand(b, false)
	await process_frame


## 等这一笔有回音
func sent() -> void:
	for i in 600:
		if _done == f.t.sent.size() and not bool(page.get("_remote_waiting")):
			break
		await process_frame
	await process_frame


func slot(i: int) -> Vector2:
	return page.call("_slot_c", i)


func hand(id: String) -> Vector2:
	return page.call("_tray_c", (page.get("_tray_ids") as Array).find(id))


func is_chain(want: Array, what: String) -> void:
	need(page.get("chain") == want and f.row["fajue"]["chain"] == want, "%s 界面 %s 账号 %s" % [what, page.get("chain"), f.row["fajue"]["chain"]])


# ------------------------------------------------------------------ 每样都点一遍

func act() -> void:
	some()
	f.rich()
	f.push()
	await up()
	is_chain(["seek", "tri", "sword", "burst", "ice", ""], "一开始")
	need(paused and not hall.hud.visible and not hall.touch.visible, "没暂停，或者底下的界面没藏")
	need(is_instance_valid(page.get("stage")), "没有台子")
	for b: Array in page.get("_bits"):
		need((b[0] as Control).size.x > 1.0 and (b[0] as Control).size.y > 1.0, "有一块没给大小，进场冲过头时会整块闪没")
	# 点牌 = 落到空格；没空格了说一声，不发请求
	await touch(hand("giant"))
	await sent()
	is_chain(["seek", "tri", "sword", "burst", "ice", "giant"], "点牌")
	var n := f.t.sent.size()
	await touch(hand("sky"))
	need(f.t.sent.size() == n and str(page.get("_note")) != "", "满了还发，或者没说")
	# 点格里的 = 取下
	await touch(slot(3))
	await sent()
	is_chain(["seek", "tri", "sword", "", "ice", "giant"], "取下")
	# 拖牌到指定的格：换掉那张
	await drag(hand("boomer"), slot(1), "drag")
	await sent()
	is_chain(["seek", "boomer", "sword", "", "ice", "giant"], "拖牌进格")
	# 两格互换、拖到空格、拖出去
	await drag(slot(0), slot(4))
	await sent()
	is_chain(["ice", "boomer", "sword", "", "seek", "giant"], "两格互换")
	await drag(slot(5), slot(3))
	await sent()
	is_chain(["ice", "boomer", "sword", "giant", "seek", ""], "挪到空格")
	await drag(slot(4), Vector2(800.0, 300.0))
	await sent()
	is_chain(["ice", "boomer", "sword", "giant", "", ""], "拖出去")
	# 锁着的格、只剩零张的、没有的：都不发
	n = f.t.sent.size()
	await drag(hand("sky"), slot(8))
	await touch(slot(8))
	need(str(page.get("_note")).contains("61 级"), "锁着的格没说几级开 %s" % page.get("_note"))
	await touch(hand("giant"))
	await touch(hand("linger"))
	need(f.t.sent.size() == n, "放不进的也发了")
	is_chain(["ice", "boomer", "sword", "giant", "", ""], "放不进的")
	# 系统把手指收走：拖到一半的作废，不当点也不当放
	_hand(slot(0), true)
	_move(slot(5))
	_hand(slot(5), false, true)
	await process_frame
	need((page.get("_drag") as Dictionary).is_empty() and f.t.sent.size() == n, "收走的手指还是放下了")
	# 服务端不收：退回账号里那条
	deny = "SAVE_UNCONFIRMED"
	await touch(hand("sky"))
	await sent()
	is_chain(["ice", "boomer", "sword", "giant", "", ""], "没存上")
	need(str(page.get("_note")).contains("没存上"), "没存上没说")
	# 现成的：点入门的套上；划 = 滚，不当点；翻页钮；滚轮
	await touch((page.call("_preset_rect", 0) as Rect2).get_center())
	await sent()
	is_chain(["tri", "sword", "ice", "", "", ""], "套用三才")
	need(bool((page.get("_rcur") as Dictionary)[0]), "套上的那条没标出来")
	n = f.t.sent.size()
	var a: Vector2 = (page.call("_preset_rect", 3) as Rect2).get_center()
	await drag(a, a - Vector2(0.0, 160.0))
	await secs(0.3)
	need(float(page.get("_scroll")) > 100.0 and f.t.sent.size() == n, "划不动，或者划成了点")
	for k: int in [0, 0, 0]:
		await touch((page.call("_pager_rect", 0) as Rect2).get_center())
	await secs(0.6)
	need(float(page.get("_scroll")) < 1.0, "翻不回顶上")
	await touch((page.call("_pager_rect", 1) as Rect2).get_center())
	await secs(0.6)
	need(float(page.get("_scroll")) > 60.0, "翻页钮不动")
	# 被动：装、装满、卸
	await touch(page.call("_xslot_c", 1))
	need(int(page.get("tab")) == 1, "点空着的被动没翻到被动那页")
	await touch(page.call("_tray_c", 7))
	await sent()
	need(f.row["fajue"]["xinfa"] == ["third", "cold"], "被动没装上")
	n = f.t.sent.size()
	await touch(page.call("_tray_c", 8))      # 满了
	await touch(page.call("_tray_c", 0))      # 没有
	await touch(page.call("_xslot_c", 2))     # 锁着
	need(f.t.sent.size() == n, "被动放不进的也发了")
	await touch(page.call("_xslot_c", 0))
	await sent()
	need(f.row["fajue"]["xinfa"] == ["cold"], "点格子没卸下")
	await touch(page.call("_tray_c", 7))
	await sent()
	need((f.row["fajue"]["xinfa"] as Array).is_empty(), "再点一下没卸下")
	# 台子一直在放：等得到一轮的实测
	var t0 := Time.get_ticks_msec()
	while float(page.get("_real")) < 0.0 and Time.get_ticks_msec() - t0 < 12000:
		await process_frame
	need(float(page.get("_real")) >= 0.0, "台子上一轮都没放完")      # 这儿没有主角，伤害是 0；真数在 fj_show.gd 里查
	# 收起来：别的都点不着，眼睛还在原地
	n = f.t.sent.size()
	await touch(page.call("_eye_c"))
	await secs(0.8)
	await touch(slot(0))
	await touch(page.call("_back_c"))
	need(is_instance_valid(page) and not bool(page.get("_closing")) and f.t.sent.size() == n, "收起来还点得着")
	await touch(page.call("_eye_c"))
	await secs(0.8)
	need((page.get("_body") as Control).visible and not bool(page.get("ui_off")), "眼睛点不回来")
	await quiet()
	await shut_page()


## 停着的时候只有台子在动：纸、牌、左右两列都不重画；四个数量到新的一轮才滚
func quiet() -> void:
	await secs(3.0)
	var got: Array[String] = []
	for q: Node in page.find_children("*", "Control", true, false):
		if q is K.Cell:
			(q as K.Cell).draw.connect(func() -> void: got.append(str((q as K.Cell).paint.get_method())))
	await secs(1.0)
	need(got.is_empty(), "停着一秒还重画了 %s" % [got])


## 新号、旧号里空空的、还没连上的
func none() -> void:
	fresh()
	f.push()
	await up()
	is_chain(["tri", "sword", "ice"], "新号")
	fits("新号")
	await touch(page.call("_xslot_c", 1))
	need(str(page.get("_note")).contains("21 级"), "锁着的被动没说几级开")
	f.row["fajue"] = {"own": {}, "chain": ["", "", ""], "hints": [], "arts": [], "xinfa_owned": [], "xinfa": []}
	f.push()
	await secs(0.5)
	fits("什么都没有")
	need((page.get("chain") as Array).count("") == 3, "账号变了没跟上")
	await touch(hand("sword"))
	need(str(page.get("_note")).contains("还没有"), "没有的没说")
	await shut_page()


# ------------------------------------------------------------------ 关页

func shut() -> void:
	some()
	f.rich()
	f.push()
	# 没有下一页：关了就没了，藏的、停的都还回去
	await up()
	var got := [0]
	page.connect("closed", func() -> void: got[0] += 1)
	await touch(page.call("_back_c"))
	need(got[0] == 1 and not paused and hall.hud.visible and hall.touch.visible, "返回：报了 %d 次 暂停 %s 界面 %s" % [got[0], paused, hall.hud.visible])
	await secs(0.2)
	need(not is_instance_valid(page), "返回以后页还在")
	# 叉也一样；按住挪开再松手不算
	await up()
	_hand(page.call("_shut_c"), true)
	_hand(slot(0), false)
	await process_frame
	need(is_instance_valid(page) and not bool(page.get("_closing")), "挪开了还是关了")
	await touch(page.call("_shut_c"))
	await secs(0.2)
	need(not is_instance_valid(page) and not paused, "叉没关掉")
	# 有下一页（听的人当场写）：转场盖严以前页和台子都在、大厅不露；盖严了收走，藏的都放出来
	for early: bool in [false, true]:
		await up()
		var pg := page
		var veil := [null]
		if early:
			pg.set("next", "prep")
		pg.connect("closed", func() -> void:
			need(not paused, "报关页的时候还停着，大厅不肯开别的")
			pg.set("next", "prep")
			veil[0] = (load("res://scripts/load_veil.gd") as GDScript).call("make_gate", root, "备 战", "换 身 衣 服"))
		await touch(page.call("_back_c"))
		var held := 0
		while is_instance_valid(veil[0]) and not bool((veil[0] as Object).call("is_covered")) and held < 600:
			need(is_instance_valid(pg) and is_instance_valid(pg.get("stage")) and not hall.hud.visible, "转场没盖严就撤了")
			await touch(slot(0))
			held += 1
			await process_frame
		need(held > 3 and held < 600, "转场没走 %d" % held)
		need(is_instance_valid(pg), "盖严的那一下页已经没了")
		pg.queue_free()      # 真的游戏里由 entry_gate.gd 收
		await secs(0.1)
		need(hall.hud.visible and hall.touch.visible and root.get_camera_3d() == null, "收走以后界面或镜头没还")
		(veil[0] as Object).call("finish")
		await secs(1.2)
	# 从备战来的点叉：不回备战
	await up()
	page.set("next", "arms:fajue")
	page.connect("closed", func() -> void: need(str(page.get("next")) == "", "点叉还要回 %s" % page.get("next")))
	await touch(page.call("_shut_c"))
	await secs(0.2)
	need(not is_instance_valid(page), "点叉没关掉")
	# 写了下一页却没人接：自己走
	await up()
	page.set("next", "prep")
	await touch(page.call("_back_c"))
	await secs(0.2)
	need(not is_instance_valid(page) and hall.hud.visible, "没人接也赖着不走")
