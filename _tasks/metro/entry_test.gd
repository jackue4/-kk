extends "res://_tasks/metro/ui_case.gd"
## 入口自检：真开游戏、绑假账号，从大厅右上角的按钮开备战 / 商店 / 抽传承再关掉，核对停场景、鼠标、3D 恢复、
## next 接力（中间不许露大厅）、红点、摊位和手机里的跳转。图：_shots/preview/entry_<tag>_*.jpg
## python -I _tasks/metro/run.py _tasks/metro/entry_test.gd [--head | --size 844x390 --web] --secs 170 -- --tag=pc [--touch] [--part=dock]
## --part=dock 只看那排按钮；--part=page 只走开关页；--part=edge 手快和断线；--part=back 从备战去魔法、抽传承再回来；
## --part=walk 当一回玩家，全是真的按下松开：等级、魔法、养成、抽传承、图鉴、带上、商店一路点过去；不写 = 都跑。
## 鼠标「关掉后重新抓住」不测：隐藏窗口抓鼠标会把真鼠标拽走。

const HALL := 60.0

var m: Node
var hud: Node
var ui: Node


func _init() -> void:
	name_ = "entry"


func cases() -> void:
	# 开机走本机那条路（连服务端的开机要真房间），进了大厅再换成假账号。存档另放一处，别碰玩家自己的
	if not Profile.test_mode():
		need(false, "要带一个 -- 参数（比如 --tag=pc），不然会读写玩家自己的存档")
		return
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-entry-%d.json" % OS.get_process_id())
	m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	process_frame.connect(func() -> void:
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(HALL * 1000.0):
		hud = m.get("hud")
		if m.get("cam") != null:
			(m.get("cam") as Node).set("capture_mouse", false)
		if hud != null and (hud.get("_bag_btn") as Button).visible and not paused and hud.call("_page_host") != null and bool(m.get("level_ui").call("is_clear")):
			break
		await process_frame
	ui = m.get("level_ui")
	if hud == null or hud.call("_page_host") == null:
		need(false, "%d 秒没进大厅 停 %s 换场 %s 演出 %s 界面 %s 关卡 %s" % [int(HALL), paused, m.get("_switching"), hud.call("_cine_busy") if hud != null else "没有 hud", ui.call("is_open") if ui != null else "没有", m.get("level")])
		return
	f.rich()
	need(f.bind(), "假账号没绑上")
	await secs(2.0)
	if part in ["", "all", "dock"]:
		await _dock()
	if part in ["", "all", "edge"]:
		await _edge()
	if part in ["", "all", "page"]:
		await _pages()
	if part in ["", "all", "back"] and not check:
		await _back()
	if part in ["", "all", "walk"] and not check:
		await _walk()


func _btns() -> Array[Button]:
	var out: Array[Button] = []
	for k: String in ["_season_btn", "_quest_btn", "_draw_btn", "_bag_btn", "_shop_btn"]:
		out.append(hud.get(k))
	return out


func _dock() -> void:
	await secs(1.5)
	var scr := root.get_visible_rect()
	var boxes: Array[Rect2] = []
	for b in _btns():
		need(b.is_visible_in_tree() and not bool(b.get_meta("locked", false)), "%s 没露出来" % b.get_meta("id"))
		boxes.append(b.get_global_rect())
	boxes.append((m.get_node("Phone") as Node).get("_btn") as Rect2)
	for i in boxes.size():
		need(scr.encloses(boxes[i]), "第 %d 颗出屏 %s" % [i, boxes[i]])
		if i > 0:
			var gap := boxes[i].position.x - boxes[i - 1].end.x
			need(gap >= 0.0 and gap < 6.0 and is_equal_approx(boxes[i].size.x, boxes[0].size.x), "第 %d 颗没排匀 隔 %.1f" % [i, gap])
	need((hud.get("_bag_btn") as Button).get_meta("news", false) == true, "有传承能觉醒，备战没亮红点")
	# 登录 / 断线那条提示排在这排入口底下，压上了两边都点不准
	var line: Node = (load("res://scripts/net_v2/auth.gd") as GDScript).new()
	root.add_child(line)
	var low := (line.get("_placement") as Control).offset_top
	line.queue_free()
	for b in boxes:
		need(b.end.y < low, "入口最低到 %.0f，登录那条从 %.0f 开始" % [b.end.y, low])
	print("[entry] 画布 %s 一颗 %s 最左 %s 最右 %s" % [scr.size, boxes[0].size, boxes[0].position, boxes[-1].end])
	await snap("hall", 0.2)


## 真的点一下按钮（隐藏窗口也能收到推进去的事件）
func tap(b: Button) -> void:
	if check:      # 无窗口时引擎不派鼠标事件
		b.pressed.emit()
		await process_frame
		return
	var at := b.get_global_transform_with_canvas() * (b.size * Vector2(0.5, 0.4))
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await process_frame


## 现在开着的整屏页
func top() -> Control:
	var out: Control = null
	for c in ui.get_children():
		if c is Control and c.has_signal("closed") and c.has_method("close") and not c.is_queued_for_deletion() and not _leaving(c):
			out = c
	return out


## 正在退场（传承页和魔法页记真假，新页记的是退了几秒）
func _leaving(c: Node) -> bool:
	var v: Variant = c.get("_closing")
	return v == true if v is bool else v is float and float(v) >= 0.0


func veiled() -> bool:
	return (load("res://scripts/entry_gate.gd") as GDScript).call("busy")


## 等一张 file 开出来、载入页也撤了
func opened(file: String, what: String, limit := 25.0) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		var p := top()
		if p != null and (p.get_script() as Script).resource_path.ends_with(file) and not veiled():
			page = p
			await secs(0.4)
			need(paused, "%s：场景没停" % what)
			need(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "%s：鼠标没露出来" % what)
			return
		await process_frame
	need(false, "%s：没开出来（现在是 %s）" % [what, (top().get_script() as Script).resource_path if top() != null else "没有页"])


func closed(what: String) -> void:
	await secs(0.7)
	need(top() == null and not paused and not root.disable_3d and hud.call("_page_host") != null, "%s：关掉后没恢复 页 %s 停 %s 3D关 %s" % [what, top(), paused, root.disable_3d])


func shut() -> void:
	if is_instance_valid(page):
		page.call("close")


func key(k: Key) -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = on
		root.push_input(e, true)
		await process_frame


## 手快和断线
func _edge() -> void:
	# 菱形窗刚开就点「去商店」：照样接得上
	await tap(hud.get("_bag_btn"))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000 and (top() == null or top().get("_veil") != null):
		await process_frame
	page = top()
	page.set("next", "shop")
	page.call("close")
	await opened("sh_page.gd", "刚开窗就去商店")
	# 商店开着时断线、重连失败：两颗按钮点得动，鼠标被别的页抓回去也抢得回来
	var auth: CanvasLayer = (load("res://scripts/net_v2/auth.gd") as GDScript).new()
	root.add_child(auth)
	var got := [0, 0]
	auth.connect("retry_requested", func() -> void: got[0] += 1)
	auth.connect("exit_requested", func() -> void: got[1] += 1)
	auth.set("_played", true)
	auth.call("connection_state", "closed")
	await secs(0.3)
	need(auth.is_processing(), "断线时没看着鼠标")
	for hit: Array in [["_quit", "_rejoin"], ["_rejoin", "_rejoin"]]:      # 先按在一颗上、松在另一颗上：不算
		for i in 2:
			var b: Button = auth.get(hit[i])
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = i == 0
			e.position = b.get_global_rect().get_center()
			e.global_position = e.position
			root.push_input(e, true)
			await process_frame
	need(got == [1, 0], "断线后点重新连接收到 %s" % str(got))
	need(is_instance_valid(page) and top() == page, "点重新连接，底下的商店动了")
	auth.call("finish_recovery", true)
	need(not auth.is_processing() and not bool(auth.call("blocking")), "接上以后还挡着")
	auth.queue_free()
	shut()
	await closed("断线那一次")
	# 手机开着：备战、摊位、地图都不在底下开
	var ph: Node = m.get_node("Phone")
	ph.call("open_phone")
	await secs(1.2)
	for k: Key in [KEY_B, KEY_T, KEY_M]:
		await key(k)
	await secs(0.4)
	need(top() == null and not veiled() and ph.get("phone") != null, "手机开着按键，底下开出了 %s" % top())
	await key(KEY_ESCAPE)
	await secs(1.0)
	need(ph.get("phone") == null, "Esc 没收起手机")


## 从一页接着开下一页。to 空着 = 只点关闭，看它自己回不回得去
func relay(to: String, file: String, what: String) -> void:
	if to != "":
		page.set("next", to)
	page.call("close")
	await hop(file, what)


## 走在两页中间的路上，大厅不许露：最上面总有一块盖着，直到 file 那页开出来
func hop(file: String, what: String) -> void:
	var bare := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		await process_frame
		var cover := false
		for c in ui.get_children():
			if c is Control and (c as Control).is_visible_in_tree() and (c as Control).size.x >= root.get_visible_rect().size.x * 0.9 and (c as Control).modulate.a > 0.95 and c != ui.get("_fade") and c != ui.get("_scene"):
				cover = true
		bare += 0 if cover else 1
		var p := top()
		if p != null and p != page and (p.get_script() as Script).resource_path.ends_with(file):
			break
	need(bare == 0, "%s：路上有 %d 帧没盖住大厅" % [what, bare])
	await opened(file, what)


func _pages() -> void:
	# 冷的一次：按钮 → 载入页 → 备战
	await tap(hud.get("_bag_btn"))
	need(veiled(), "第一次点备战没盖载入页")
	await opened("lo_page.gd", "备战")
	need(str(page.call("tab_key")) == "hub", "备战开出来不是搭配 %s" % page.call("tab_key"))
	await snap("prep", 0.8)
	need(root.disable_3d, "备战停稳后 3D 没停")
	shut()
	await closed("备战")
	# 第二次资源都热着，照样走公用转场
	await tap(hud.get("_bag_btn"))
	need(veiled(), "第二次点备战没走公用转场")
	await opened("lo_page.gd", "备战第二次")
	# 接力：备战 → 商店（冷）→ 背包 → 剑光
	await relay("shop", "sh_page.gd", "备战去商店")
	await snap("shop", 0.8)
	await relay("stash", "lo_page.gd", "商店去背包")
	need(str(page.call("tab_key")) == "pack", "去背包落在 %s" % page.call("tab_key"))
	await snap("pack", 0.8)
	await relay("shop:blade", "sh_page.gd", "背包去剑光")
	need(root.disable_3d, "接力以后 3D 没停")
	shut()
	await closed("接力一圈")
	# 直接开到某一屏
	for row: Array in [["gear", "gear"], ["sell", "gear"], ["grow", "grow"], ["arms:sword", "arms"], ["ring_up", "pack"]]:
		hud.call("_gate", row[0])
		await opened("lo_page.gd", "备战 " + str(row[0]))
		need(str(page.call("tab_key")) == row[1], "%s 落在 %s" % [row[0], page.call("tab_key")])
		if row[0] in ["sell", "grow"]:
			await snap(row[0], 0.8)
		shut()
		await closed(row[0])
	# 学院的摊位
	var hub: Node = m.get("hub")
	hub.call("open_abode", "stash")
	await opened("lo_page.gd", "仓库摊位")
	need(str(page.call("tab_key")) == "pack", "仓库摊位落在 %s" % page.call("tab_key"))
	shut()
	await closed("仓库摊位")
	hub.call("open_abode", "shop")
	await opened("sh_page.gd", "商店摊位")
	shut()
	await closed("商店摊位")
	# 都市计划和手机里的跳转
	var ph: Node = m.get_node("Phone")
	ph.call("open_phone")
	await secs(1.2)
	await snap("phone", 0.2)
	(ph.get("phone") as Control).call("tap", "rank")      # 手机里的等级条
	await opened("lo_page.gd", "等级")
	need(str(page.call("tab_key")) == "rank", "点等级条落在 %s" % page.call("tab_key"))
	await snap("rank", 0.9)
	page.call("on_back")                                  # 直接开的，返回就是关掉
	await closed("等级")
	if not check:
		await _inherit()


## 3D 的两页（headless 没有画面，搭不出来）
func _inherit() -> void:
	await tap(hud.get("_draw_btn"))
	await opened("inherit_ui.gd", "抽传承")
	need(str(page.call("tab_key")) == "draw", "抽传承开出来是 %s" % page.call("tab_key"))
	await snap("draw", 1.6)
	((page.get("page") as Node).get("_btn_codex") as Button).pressed.emit()
	await secs(0.3)
	need(str(page.call("tab_key")) == "codex", "点图鉴没翻过去")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and not bool(((page.get("page") as Node).get("_book") as Node).get("shown")):
		await process_frame
	await snap("codex", 1.6)
	page.call("leave_page")
	await secs(0.5)
	need(str(page.call("tab_key")) == "draw", "图鉴返回没回到抽传承")
	# 图鉴里点养成 → 备战的养成
	await relay("grow:hualong", "lo_page.gd", "图鉴去养成")
	need(str(page.call("tab_key")) == "grow", "去养成落在 %s" % page.call("tab_key"))
	await snap("grow2", 0.6)
	shut()
	await closed("图鉴去养成")


## 从备战去魔法、抽传承，关掉要回到原来那一屏；别的路上来的、断线了、换场了都不回
func _back() -> void:
	hud.call("_gate", "arms:sword")
	await opened("lo_page.gd", "武器")
	await relay("fajue", "fj_page.gd", "武器去魔法")
	await snap("fajue", 1.5)
	await relay("", "lo_page.gd", "魔法回武器")
	need(str(page.call("tab_key")) == "arms" and str(page.get("_sub")) == "fajue", "魔法回到 %s %s" % [page.call("tab_key"), page.get("_sub")])
	await snap("back_arms", 0.8)
	shut()
	await closed("魔法回来再关")
	hud.call("_gate", "grow:hualong:wake")
	await opened("lo_page.gd", "养成")
	await relay("inherit", "inherit_ui.gd", "养成去抽传承")
	await relay("", "lo_page.gd", "抽传承回养成")
	need(str(page.call("tab_key")) == "grow" and str(page.get("_sub")) == "wake" and str((page.call("pane") as Node).get("id")) == "hualong", "抽传承回到 %s %s" % [page.call("tab_key"), page.get("_sub")])
	page.call("go", "hub")
	await secs(0.8)
	await relay("draw", "inherit_ui.gd", "搭配去抽传承")
	await relay("", "lo_page.gd", "抽传承回搭配")
	need(str(page.call("tab_key")) == "hub", "抽传承回到 %s" % page.call("tab_key"))
	# 商店点叉就是全关掉；大厅按钮开的抽传承也不回备战
	await relay("shop", "sh_page.gd", "搭配去商店")
	shut()
	await closed("商店")
	await tap(hud.get("_draw_btn"))
	await opened("inherit_ui.gd", "大厅开抽传承")
	shut()
	await closed("大厅开抽传承")
	# 魔法开着时断线了、开始换场了：关掉就是回大厅，挡板和黑场底下不开备战
	var auth: CanvasLayer = (load("res://scripts/net_v2/auth.gd") as GDScript).new()
	root.add_child(auth)
	auth.set("_played", true)
	for why: String in ["断线", "换场"]:
		hud.call("_gate", "arms:fajue")
		await opened("lo_page.gd", "武器")
		await relay("fajue", "fj_page.gd", "武器去魔法")
		if why == "断线":
			m.set("_room_auth", auth)
			auth.call("connection_state", "reconnecting")
		else:
			m.set("_switching", true)
		shut()
		await secs(0.5)
		need(top() == null and not veiled() and not paused, "%s时关魔法，底下开出了 %s" % [why, top()])
		auth.call("finish_recovery", true)
		m.set("_room_auth", null)
		m.set("_switching", false)
		await closed(why + "时关魔法")
	auth.queue_free()


## 真事件：从窗口最外头推进去，不直接叫页
func _mouse(at: Vector2, on: bool) -> void:
	poke(at * float(page.get("_k")), on)


func poke(at: Vector2, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func touch(at: Vector2) -> void:
	for on: bool in [true, false]:
		poke(at, on)
		await process_frame


## 备战里点一下，看落在哪一屏
func press(id: String, want: String, wait := 0.7) -> void:
	await click(id)
	await secs(wait)
	need(top() == page and str(page.call("tab_key")) == want, "点 %s 落在 %s，该是 %s" % [id, page.call("tab_key"), want])


## 武器卡：没拿着的第一下是换上，再点一下才进武器页
func arm(id: String) -> void:
	if (page.call("pane") as Object).get("s")["weapon"] != id:
		await press("arm:" + id, "hub", 1.2)
		need(str((page.call("pane") as Object).get("s")["weapon"]) == id, "点了 %s，手里没换" % id)
	await press("arm:" + id, "arms")


func _walk() -> void:
	var worn := "jingang_fozhang"          # 有多的份数，拿来带上
	await tap(hud.get("_bag_btn"))
	await opened("lo_page.gd", "备战")
	await press("rank", "rank")
	await press("rank:8", "rank")
	await press("back", "hub")
	# 武器 → 排魔法 → 返回，还在武器
	await arm("fajue")
	await click("spell")
	await hop("fj_page.gd", "点排魔法")
	await snap("walk_magic", 1.2)
	await touch((page.get("_off") as Vector2) + (page.call("_back_c") as Vector2) * float(page.get("_k")))
	await hop("lo_page.gd", "魔法点返回")
	need(str(page.call("tab_key")) == "arms" and str(page.get("_sub")) == "fajue", "魔法返回落在 %s %s" % [page.call("tab_key"), page.get("_sub")])
	await press("back", "hub")
	# 养成 → 没份数的那枚去抽 → 图鉴 → 点有的那张 → 养成
	for q: Array in f.inh["owned"]:
		if str(q[0]) == "hualong":
			q[2] = 0
	f.push()
	await secs(0.4)
	await press("grow", "grow")
	await click("draw")
	await hop("inherit_ui.gd", "养成点去抽")
	await secs(1.2)
	await tap((page.get("page") as Node).get("_btn_codex"))
	await secs(0.4)
	need(str(page.call("tab_key")) == "codex", "点图鉴没翻过去")
	var cx: Control = page.get("page")
	var bk: Node = cx.get("_book")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and not bool(bk.get("shown")):
		await process_frame
	await secs(2.0)
	await touch(cx.get_global_transform_with_canvas() * (bk.call("tab_rect", 3) as Rect2).get_center())      # 「天」那条书签
	await secs(3.0)
	var sx: Dictionary = bk.call("_slot_xf", worn)
	need(bool(sx["ok"]), "翻到天阶，没有 %s 那一格" % worn)
	await touch(cx.get_global_transform_with_canvas() * (bk.call("to_ui", (sx["xf"] as Transform3D).origin) as Vector2))
	await secs(1.4)
	need(str(bk.call("inspect_id")) == worn, "点卡没拿起来")
	await snap("walk_codex", 0.2)
	await tap(cx.get("_btn_grow"))
	await hop("lo_page.gd", "图鉴点养成")
	need(str(page.call("tab_key")) == "grow" and str((page.call("pane") as Node).get("id")) == worn, "图鉴养成落在 %s" % page.call("tab_key"))
	# 带上：弹窗里点确认，账号真的换了，弹窗收得掉
	await click("bind", 0.8)
	await snap("walk_ask", 0.7)
	await click("yes")
	await wait_deal()
	await snap("walk_done", 1.2)
	need(str(f.inh["bound"]) == worn, "带上没生效 %s" % f.inh["bound"])
	await click("yes")
	await secs(0.6)
	need(deal() == null, "带上以后弹窗没收")
	await press("back", "hub")
	# 剑 → 去商店 → 叉：回大厅
	await arm("sword")
	await click("to_shop")
	await hop("sh_page.gd", "剑光点去商店")
	await click("close")
	await closed("商店点叉")
	need(is_equal_approx(Engine.time_scale, 1.0) and (hud.get("_bag_btn") as Button).is_visible_in_tree(), "回大厅以后快慢 %s、备战按钮在不在 %s" % [Engine.time_scale, (hud.get("_bag_btn") as Button).is_visible_in_tree()])
	await snap("walk_hall", 0.3)
