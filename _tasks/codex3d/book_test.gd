extends SceneTree
## 图鉴古卷（scripts/inherit/page_codex3d.gd + codex_book.gd）的小样 + 自检：搭一片假场景当壳的虚化背景，自检档里塞几枚传承，真把传承页开出来，
## 一步步点 / 拖 / 翻并截图。跑法（要真窗口，走 run_hidden；一次只跑一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/rv/codex3d --resolution 1600x900 --disable-vsync --max-fps 60 -s res://_tasks/codex3d/book_test.gd -- --codex-test[=look|flow|entry|solo|riffle|all] [--own=all|some|none] [--touch] [--web-fonts] [--lite] [--tag=x]
##   手机 / 网页那一档：加 --rendering-method gl_compatibility（放在 -s 前面）、--resolution 1600x720、--touch --web-fonts。
## 必须带 --codex-test（任何 -- 开头的自检参数都让存档走自检档，不碰玩家的档）。截图 _shots/preview/codex3d_<名><tag>_<n>.jpg；每条输出以 [codex] 开头。

const UI := "res://scripts/inherit/inherit_ui.gd"
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const TEST_DEV := 29

class InputGuard extends Node:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(e: InputEvent) -> void:
		if e.device == 29 or e.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if e is InputEventMouse or e is InputEventKey or e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventJoypadButton or e is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()


var ui: Control
var layer: CanvasLayer
var fails := 0
var _case := "all"
var _own := "some"
var _tag := ""
var _dir := ""
var _n := {}
var _frames: Array = []
var _watch := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ok := false
	for a: String in args:
		if a == "--codex-test":
			ok = true
		elif a.begins_with("--codex-test="):
			ok = true
			_case = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--own="):
			_own = a.substr(6)
	if not ok:
		push_error("要带 --codex-test（否则会读写玩家自己的存档）")
		quit(1)
		return
	_dir = ProjectSettings.globalize_path("res://_shots/preview")
	if not args.has("--real-input"):
		root.add_child(InputGuard.new())
	if args.has("--web-fonts"):
		UiStyle.force_bundled = true
	if args.has("--lite"):
		Vfx.lite = true
	_build_scene.call_deferred()


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.66, 0.86)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	process_frame.connect(_on_frame)
	_run.call_deferred()


func _on_frame() -> void:
	if _watch:
		_frames.append(Time.get_ticks_usec())


func say(s: String) -> void:
	print("[codex] " + s)


func check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[codex] %s %s%s" % ["通过" if ok else "不通过", what, ("｜" + detail) if detail != "" else ""])


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	if OS.get_cmdline_user_args().has("--noshot"):
		return
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	_n[name] = int(_n.get(name, 0)) + 1
	var path := _dir.path_join("codex3d_%s%s_%d.jpg" % [name, _tag, int(_n[name])])
	img.save_jpg(path, 0.9)
	print("[codex] saved ", path, " ", img.get_size())


func scr(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func mouse(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.device = TEST_DEV
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = scr(p)
	e.global_position = e.position
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func move(p: Vector2, held := false, rel := Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.device = TEST_DEV
	e.position = scr(p)
	e.global_position = e.position
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)
	await process_frame


func tap(p: Vector2) -> void:
	await move(p)
	await mouse(p, true)
	await mouse(p, false)


## 按住从 a 拖到 b（steps 步）
func drag(a: Vector2, b: Vector2, steps := 10, release := true) -> void:
	await move(a)
	await mouse(a, true)
	var last := a
	for i in steps:
		var p := a.lerp(b, float(i + 1) / float(steps))
		await move(p, true, p - last)
		last = p
	if release:
		await mouse(b, false)


func key(action: String) -> void:
	var e := InputEventAction.new()
	e.device = TEST_DEV
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	var e2 := InputEventAction.new()
	e2.device = TEST_DEV
	e2.action = action
	e2.pressed = false
	Input.parse_input_event(e2)
	await process_frame


func _seed() -> void:
	Store.data()
	if _own == "none":
		say("种子：只有见面礼")
		return
	Store.grant("hualong", 12, 2, true)
	Store.add_exp("hualong", 1700.0)
	Store.grant("jiuxiao_yinlei", 3, 1, false)
	Store.grant("xuanbing_pozhenqiang", 1, 0, false)
	Store.grant("lihuo_hulu", 6, 4, false)
	Store.grant("tayun_bu", 1, 0, false)
	Store.grant("zhoutian_xingpan", 2, 0, false)
	Store.clear_new("tayun_bu")
	if _own == "all":
		for e: Dictionary in Defs.ROSTER:
			if not Store.is_owned(str(e["id"])):
				Store.grant(str(e["id"]), 1 + int(e["tier"]) * 3, int(e["tier"]) % 3, false)
		Store.clear_all_new()
	elif _own == "many":
		var i := 0
		for e2: Dictionary in Defs.ROSTER:
			i += 1
			if i % 3 != 0 and not Store.is_owned(str(e2["id"])):
				Store.grant(str(e2["id"]), 1 + i % 9, i % 3, false)
	Store.add_mats({"shougu": 64, "lingjing": 12, "guhun": 2})
	Store.add_shards(2, int(Defs.SYNTH_COST[2]))
	Store.add_shards(4, 12)
	say("种子（%s）：拥有 %d 枚，本命 %s" % [_own, Store.collect_count(), Store.equipped()])


func open_ui(arg := "") -> void:
	if is_instance_valid(ui):
		ui.queue_free()
		await process_frame
	ui = (load(UI) as GDScript).call("open", layer, true, "codex", arg)
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.1)
	var pg: Object = ui.get("page")
	pg.set("wheel", false)


func book() -> Control:
	return (ui.get("page") as Object).get("_book") as Control


func page() -> Control:
	return ui.get("page") as Control


## 书搭好、载入页撤了（页让书亮相了）
func wait_built() -> void:
	for _i in 200:
		if bool(book().get("built")) and bool(book().get("shown")):
			await process_frame
			return
		await wait(0.05)


func wait_idle() -> void:
	for _i in 200:
		if not bool(book().call("busy")):
			return
		await wait(0.05)


## 这枚传承的卡位在画面上的中心
func slot_pos(id: String) -> Vector2:
	var sx: Dictionary = book().call("_slot_xf", id)
	if not bool(sx["ok"]):
		return Vector2(-1, -1)
	return page().get_global_transform_with_canvas() * (book().call("to_ui", (sx["xf"] as Transform3D).origin) as Vector2)


func rect_center(r: Rect2) -> Vector2:
	return page().get_global_transform_with_canvas() * r.get_center()


func _stats(name: String) -> void:
	_watch = false
	if _frames.size() < 4:
		return
	var ds: Array = []
	for i in range(1, _frames.size()):
		ds.append(float(int(_frames[i]) - int(_frames[i - 1])) * 0.001)
	ds.sort()
	say("帧耗时 %s：中位 %.1f ms，95%% %.1f ms，最长 %.1f ms（%d 帧）" % [name, ds[ds.size() / 2], ds[int(ds.size() * 0.95)], ds[ds.size() - 1], ds.size()])
	_frames.clear()


func _run() -> void:
	await wait(0.3)
	_seed()
	if _case == "look" or _case == "all":
		await _look()
	if _case == "flow" or _case == "all":
		await _flow()
	if _case == "entry" or _case == "all":
		await _entry()
	if _case == "solo" or _case == "all":
		await _solo()
	if _case == "riffle":
		await _riffle()
	if _case == "apex":
		await _apex()
	say("结论：%s（不通过 %d 项）" % ["全部通过" if fails == 0 else "有问题", fails])
	quit(1 if fails > 0 else 0)


## 定妆：各卷各拍一张 + 扉页 + 把玩
func _look() -> void:
	await open_ui("hualong")
	await shot("look")              # 载入页（星空 + 书名 + 进度）
	await wait_built()
	say("渲染 %s，画面 %s，书案小视口 %s" % [RenderingServer.get_current_rendering_method(), root.get_visible_rect().size, (book().get("_vp") as SubViewport).size])
	await wait(0.35)
	await shot("look")              # 进场：连翻中
	await wait(0.25)
	await shot("look")
	await wait_idle()
	await wait(1.2)
	await shot("look")              # 神卷
	var bk := book()
	var cs: Array = bk.get("chapter_spread")
	for t in [3, 2, 1, 0]:
		bk.call("flip_to", int(cs[t]), false)
		await wait_idle()
		await wait(0.5)
		await shot("look")
	bk.call("flip_to", 0, false)
	await wait_idle()
	await wait(0.5)
	await shot("look")              # 扉页 + 目录
	# 把玩：神阶的化龙
	bk.call("flip_to", int(bk.call("spread_of", "hualong")), true)
	await wait(0.3)
	await shot("look")              # 连翻中
	await wait_idle()
	await wait(0.4)
	await tap(slot_pos("hualong"))
	await wait(0.22)
	await shot("look")              # 飞出来的半路
	await wait(1.2)
	await shot("look")              # 眼前
	var r: Rect2 = bk.call("inspect_rect")
	var c := rect_center(r)
	await drag(c, c + Vector2(150, 30), 8, false)
	await wait(0.1)
	await shot("look")              # 转着
	await mouse(c + Vector2(150, 30), false)
	await drag(c, c + Vector2(330, 0), 8, false)
	await shot("look")              # 背面
	await mouse(c + Vector2(330, 0), false)
	await wait(1.4)
	await shot("look")


## 帝卷（2026-12-07，第 6 卷，只有雷神宙斯）：目录页六行 / 六条书签 / 帝卷那一页 / 没得到的把玩（「去融合」）/ 得到了的把玩（正面、转着、背面）
func _apex() -> void:
	await open_ui("leishen_zeus")
	await wait_built()
	await wait_idle()
	await wait(1.2)
	var bk := book()
	var pg := page()
	var cs: Array = bk.get("chapter_spread")
	check("开页后翻到雷神宙斯所在的对开（帝卷）", int(bk.get("spread")) == int(bk.call("spread_of", "leishen_zeus")) and int(bk.call("tier_of_spread", int(bk.get("spread")))) == 5, str(bk.get("spread")))
	check("一共 10 个对开、六卷的起点", int(bk.call("spread_count")) == 10 and cs == [1, 3, 5, 7, 8, 9], "%d %s" % [int(bk.call("spread_count")), str(cs)])
	await shot("apex")              # 帝卷（没得到：剪影）
	bk.call("flip_to", 0, false)
	await wait_idle()
	await wait(0.6)
	await shot("apex")              # 扉页 + 目录（六行）
	# 书签：点「帝」→ 连翻到帝卷
	var tr: Rect2 = bk.call("tab_rect", 5)
	check("第六条书签（帝）在画面里", tr.size.x > 4.0 and tr.size.y > 4.0 and Rect2(Vector2.ZERO, pg.size).encloses(tr), str(tr))
	await tap(rect_center(tr))
	await wait_idle()
	await wait(0.5)
	check("点「帝」书签 → 翻到帝卷", int(bk.call("tier_of_spread", int(bk.get("spread")))) == 5, str(bk.get("spread")))
	# 把玩：没得到的雷神宙斯
	await tap(slot_pos("leishen_zeus"))
	await wait(1.5)
	var be: Variant = pg.get("_btn_eq")
	var bt := str((be as Button).get_meta("text", (be as Button).text)) if be is Button else ""
	check("没得到的帝阶：按钮写「去融合」", bt == "去融合", bt)
	say("把玩（没得到）：按钮「%s」｜%s" % [bt, str((pg.get("_desc") as Label).text) if pg.get("_desc") is Label else ""])
	if not bool(ui.get("touch")):      # 触屏档的笺里不写这一行（四行招式排满，状态只看底下那颗钮——各阶都这样），只在桌面档查
		check("没得到的帝阶：说明里写神阶融合（不写启灵抽取）", pg.get("_desc") is Label and str((pg.get("_desc") as Label).text).contains("融合") and not str((pg.get("_desc") as Label).text).contains("启灵"))
	await shot("apex")
	# 得到了：重开一遍（进场连翻到帝卷 → 点卡把玩 → 转 → 背面）
	Store.grant("leishen_zeus", 1, 0, false)
	await open_ui("leishen_zeus")
	await wait_built()
	await wait_idle()
	await wait(1.2)
	bk = book()
	await shot("apex")              # 帝卷（得到了）
	await tap(slot_pos("leishen_zeus"))
	await wait(0.22)
	await shot("apex")              # 飞出来的半路
	await wait(1.4)
	await shot("apex")              # 眼前
	var r: Rect2 = bk.call("inspect_rect")
	var c := rect_center(r)
	await drag(c, c + Vector2(150, 30), 8, false)
	await wait(0.1)
	await shot("apex")              # 转着
	await mouse(c + Vector2(150, 30), false)
	await drag(c, c + Vector2(330, 0), 8, false)
	await shot("apex")              # 背面
	await mouse(c + Vector2(330, 0), false)
	await wait(1.4)
	await shot("apex")
	await tap(c)                    # 点卡翻面：看帝阶的卡背
	await wait(1.1)
	await shot("apex")


## 走一遍流程：书签连翻、拖着翻、点卡把玩、换一枚、吃下、关
func _flow() -> void:
	await open_ui("hualong")
	await wait_built()
	await wait_idle()
	await wait(0.8)
	var bk := book()
	var pg := page()
	var cs: Array = bk.get("chapter_spread")
	check("开页后连翻到化龙所在的对开（神卷）", int(bk.get("spread")) == int(bk.call("spread_of", "hualong")) and int(bk.call("tier_of_spread", int(bk.get("spread")))) == 4, str(bk.get("spread")))
	check("一共 10 个对开、六卷的起点对（2026-12-07 加帝卷）", int(bk.call("spread_count")) == 10 and cs == [1, 3, 5, 7, 8, 9], "%d %s" % [int(bk.call("spread_count")), str(cs)])
	check("49 枚都有卡位", (bk.call("order") as Array).size() == Defs.ROSTER.size(), str((bk.call("order") as Array).size()))
	# 书签：点「凡」→ 连翻到凡卷
	var tr: Rect2 = bk.call("tab_rect", 0)
	_watch = true
	await tap(rect_center(tr))
	await wait(0.2)
	check("点书签「凡」→ 开始连翻（好几张纸一起在翻）", bool(bk.call("busy")) and (bk.get("_flips") as Array).size() >= 5, str((bk.get("_flips") as Array).size()))
	await shot("flow")
	await wait_idle()
	_stats("连翻")
	await wait(0.4)
	check("连翻完停在凡卷第一个对开", int(bk.get("spread")) == int(cs[0]), str(bk.get("spread")))
	check("翻完场上只剩两张纸", (bk.get("_leaves") as Array).size() == 2, str((bk.get("_leaves") as Array).size()))
	await shot("flow")
	# 拖着翻一页（往左拖 = 往后翻）
	var br: Rect2 = bk.call("book_rect")
	var a := pg.get_global_transform_with_canvas() * Vector2(br.position.x + br.size.x * 0.82, br.get_center().y)
	var b := pg.get_global_transform_with_canvas() * Vector2(br.position.x + br.size.x * 0.5, br.get_center().y)
	await drag(a, b, 10, false)
	await wait(0.15)
	await shot("flow")              # 手里捏着纸
	check("拖着的时候那张纸跟着手翻起来了", bool(bk.call("busy")) and float((((bk.get("_flips") as Array)[0] as Dictionary)["leaf"] as Object).get("turn")) > 0.3)
	await mouse(b, false)
	await wait_idle()
	check("松手翻过去 → 下一个对开", int(bk.get("spread")) == int(cs[0]) + 1, str(bk.get("spread")))
	# 拖一点点就松手 = 落回去
	var b2 := a + Vector2(-70, 0)
	await drag(a, b2, 6, false)
	await wait(0.25)          # 停一下再松手（不然算「甩」，甩是要翻过去的）
	await mouse(b2, false)
	await wait(0.2)
	await wait_idle()
	check("拖一点点松手 → 落回原处，还是这个对开、两张纸", int(bk.get("spread")) == int(cs[0]) + 1 and (bk.get("_leaves") as Array).size() == 2, "%s %d" % [str(bk.get("spread")), (bk.get("_leaves") as Array).size()])
	# 键盘 / 书角
	await key("ui_left")
	await wait_idle()
	check("← 键往前翻一个对开", int(bk.get("spread")) == int(cs[0]), str(bk.get("spread")))
	var cr: Rect2 = bk.call("corner_rect", 1)
	await tap(rect_center(cr))
	await wait_idle()
	check("点右下角往后翻一个对开", int(bk.get("spread")) == int(cs[0]) + 1, str(bk.get("spread")))
	# 目录
	bk.call("flip_to", 0, false)
	await wait_idle()
	await wait(0.3)
	var row: Dictionary = ((bk.get("faces") as Array)[1] as Dictionary)["rows"][3]
	var rr: Rect2 = row["rect"]
	var wp := Vector3(rr.get_center().x / 240.0, 0.09 + float(bk.get("_hR")), rr.get_center().y / 240.0 - 2.0)
	await tap(pg.get_global_transform_with_canvas() * (bk.call("to_ui", wp) as Vector2))
	await wait(0.15)
	await wait_idle()
	check("点目录的「天品」→ 翻到天卷", int(bk.get("spread")) == int(cs[3]), str(bk.get("spread")))
	await wait(0.4)
	await shot("flow")
	# 点卡把玩
	bk.call("flip_to", int(bk.call("spread_of", "hualong")), true)
	await wait_idle()
	await wait(0.3)
	_watch = true
	await tap(slot_pos("hualong"))
	await wait(1.0)
	_stats("拿出来")
	check("点化龙 → 拿到眼前把玩", bool(bk.call("inspecting")) and str(bk.call("inspect_id")) == "hualong" and float(bk.get("ins_k")) > 0.99)
	var note: Control = pg.get("_note")
	check("批注笺出来了：名字 / 本命钮", note.visible and str((pg.get("_nm") as Label).text) == "化龙" and str((pg.get("_btn_eq") as Button).get_meta("text")) == "本命", str((pg.get("_btn_eq") as Button).get_meta("text")))
	await shot("flow")
	# 转
	var r: Rect2 = bk.call("inspect_rect")
	var c := rect_center(r)
	var y0 := float(bk.get("_ins_yaw"))
	await drag(c, c + Vector2(120, 10), 6, true)
	check("拖着转：卡转了", absf(float(bk.get("_ins_yaw")) - y0) > 0.5, "%.2f" % (float(bk.get("_ins_yaw")) - y0))
	await wait(1.6)
	check("松手后慢慢正回来", absf(fposmod(float(bk.get("_ins_yaw")) + PI * 0.5, PI) - PI * 0.5) < 0.08, "%.2f" % float(bk.get("_ins_yaw")))
	# 下一枚（→）：神卷里化龙的下一枚
	var ids: Array = bk.call("order")
	var nxt := str(ids[posmod(ids.find("hualong") + 1, ids.size())])
	await key("ui_right")
	await wait(0.2)
	await shot("flow")              # 转过去的半路
	await wait(0.8)
	await wait_idle()
	check("→ 换成下一枚", str(bk.call("inspect_id")) == nxt and str((pg.get("_nm") as Label).text) == Defs.name_of(nxt), str(bk.call("inspect_id")))
	await shot("flow")              # 没得到的那一枚（墨影）
	# 上一枚回到化龙前面那枚（在另一个对开 → 书在后面翻）
	await key("ui_left")
	await wait(0.6)
	await key("ui_left")
	await wait(1.0)
	await wait_idle()
	var prv := str(ids[posmod(ids.find("hualong") - 1, ids.size())])
	check("← 两次 → 化龙的上一枚，书跟着翻到它那页", str(bk.call("inspect_id")) == prv and int(bk.get("spread")) == int(bk.call("spread_of", prv)), "%s %s" % [str(bk.call("inspect_id")), str(bk.get("spread"))])
	await shot("flow")
	# 关：Esc
	await key("ui_cancel")
	await wait(0.2)
	await shot("flow")              # 飞回去的半路
	await wait(0.6)
	check("Esc → 放回书里，传承页还开着", not bool(bk.call("inspecting")) and is_instance_valid(ui) and not ui.is_queued_for_deletion() and not note.visible)
	# 吃下另一枚：九霄引雷（已得、非本命；没开放 → 提示）
	bk.call("flip_to", int(bk.call("spread_of", "jiuxiao_yinlei")), false)
	await wait_idle()
	await wait(0.3)
	await tap(slot_pos("jiuxiao_yinlei"))
	await wait(0.9)
	check("点九霄引雷 → 把玩", str(bk.call("inspect_id")) == "jiuxiao_yinlei")
	await shot("flow")
	(pg.get("_btn_grow") as Button).pressed.emit()
	await wait(0.8)
	check("点「养成」→ 去养成页", str(ui.call("tab_key")) == "grow", str(ui.call("tab_key")))
	await shot("flow")
	ui.call("open_page", "codex", "lihuo_hulu")
	await wait(0.3)
	await wait_built()
	await wait_idle()
	await wait(0.6)
	check("从别的页回图鉴（带一枚）→ 书翻到它那页", int(book().get("spread")) == int(book().call("spread_of", "lihuo_hulu")), str(book().get("spread")))
	await shot("flow")
	await key("ui_cancel")
	await wait(0.7)
	check("从养成进的图鉴，没在把玩时 Esc → 回养成", is_instance_valid(ui) and str(ui.call("tab_key")) == "grow", str(ui.call("tab_key")) if is_instance_valid(ui) else "关了")
	await key("ui_cancel")
	await wait(0.5)
	check("养成页再 Esc → 关掉传承页", not is_instance_valid(ui) or ui.is_queued_for_deletion() or not ui.is_inside_tree())


## 新卡入册（2026-11-30）：开书翻到品阶最高的新卡那页 → 一张接一张 凝 / 落 / 印 → 记进存档；演到一半翻页；没演完就点；刷新后重演；再开书不重演
func _entry() -> void:
	var ids: Array[String] = ["hualong", "jiuxiao_yinlei", "zhoutian_xingpan", "xuanbing_pozhenqiang", "lihuo_hulu"]
	var own: Dictionary = Store.data()["owned"]
	for id: String in ids:
		(own[id] as Dictionary).erase("in")
		(own[id] as Dictionary)["new"] = true
	Store.clear_new("tayun_bu")
	var fresh := true
	for id2: String in ids:
		fresh = fresh and not Store.is_shelved(id2)
	check("种子：五枚新卡都还没入册", fresh)
	check("看过的那枚（踏云步）/ 没有的那枚都不算", Store.is_shelved("tayun_bu") and Store.is_shelved("no_such_id"))
	await open_ui("")
	await wait_built()
	var bk := book()
	var want := int(bk.call("spread_of", "hualong"))
	check("没入册的里品阶最高的是化龙那页", int(bk.call("pending_spread")) == want, "%d / %d" % [int(bk.call("pending_spread")), want])
	await wait_idle()
	check("开书（没点名）→ 书翻到化龙那页", int(bk.get("spread")) == want, str(bk.get("spread")))
	check("书刚翻稳：新卡还没现身、还没记档", int(bk.call("entry_left")) >= 1 and not Store.is_shelved("hualong"), str(bk.call("entry_left")))
	for i in 13:
		await wait(0.1)
		await shot("entry")
	await wait(1.2)
	check("化龙落位、记进存档，这两页演完了", Store.is_shelved("hualong") and int(bk.call("entry_left")) == 0, str(bk.call("entry_left")))
	check("「新」字还在（把玩过才消）", Store.is_new("hualong"))
	# 天卷：两枚新卡一张接一张
	bk.call("flip_to", int(bk.call("spread_of", "jiuxiao_yinlei")), true)
	await wait_idle()
	check("天卷那页有两张等着", int(bk.call("entry_left")) == 2, str(bk.call("entry_left")))
	for i in 15:
		await wait(0.1)
		await shot("entry")
	await wait(1.4)
	check("两张都落位", Store.is_shelved("jiuxiao_yinlei") and Store.is_shelved("zhoutian_xingpan") and int(bk.call("entry_left")) == 0)
	# 演到一半翻页：已经现身的当场落定
	var sx := int(bk.call("spread_of", "xuanbing_pozhenqiang"))
	bk.call("flip_to", sx, false)
	await wait_idle()
	await wait(0.75)
	await shot("entry")
	check("半空里：还没记档", not Store.is_shelved("xuanbing_pozhenqiang"))
	bk.call("step", -1 if sx >= int(bk.call("spread_count")) - 1 else 1)
	check("翻页打断 → 当场落定、记进存档", Store.is_shelved("xuanbing_pozhenqiang"))
	await wait_idle()
	# 还没演完就点它：照样拿出来把玩
	if Store.is_shelved("lihuo_hulu"):
		(own["lihuo_hulu"] as Dictionary).erase("in")
	bk.call("flip_to", int(bk.call("spread_of", "lihuo_hulu")), false)
	await wait_idle()
	await wait(0.1)
	await tap(slot_pos("lihuo_hulu"))
	await wait(1.0)
	check("没演完就点 → 拿出来把玩、算入过册", str(bk.call("inspect_id")) == "lihuo_hulu" and Store.is_shelved("lihuo_hulu"), str(bk.call("inspect_id")))
	await shot("entry")
	await key("ui_cancel")
	await wait(1.0)
	check("放回去以后这两页没有卡住的", not bool(bk.call("inspecting")) and int(bk.call("entry_left")) == 0, str(bk.call("entry_left")))
	# 存档变了重画（refresh）：没落位的重新等着、再演；量帧耗时（不截图）
	(own["hualong"] as Dictionary).erase("in")
	(own["hualong"] as Dictionary)["new"] = true
	bk.call("flip_to", want, true)
	await wait_idle()
	await wait(0.5)
	bk.call("refresh")
	await wait(0.2)
	check("刷新后没落位的重新等着", int(bk.call("entry_left")) >= 1, str(bk.call("entry_left")))
	(own["hualong"] as Dictionary).erase("in")
	bk.call("refresh")
	_frames.clear()
	_watch = true
	await wait(2.6)
	_stats("新卡入册（一张）")
	check("刷新后重演完", Store.is_shelved("hualong") and int(bk.call("entry_left")) == 0)
	# 再开书：不重演
	await open_ui("")
	await wait_built()
	await wait_idle()
	await wait(0.6)
	check("再开书：没有要入册的", int(book().call("pending_spread")) == -1 and int(book().call("entry_left")) == 0)
	await shot("entry")
	await key("ui_cancel")
	await wait(0.4)


## 单开图鉴（主城右上的「图鉴」入口，2026-11-30 第三轮）：载入页 → 书淡进来；没有页签 / 材料牌；书签不戳出纸面；书不晃；去养成再返回 = 回到书；返回 = 关
func _solo() -> void:
	if is_instance_valid(ui):
		ui.queue_free()
		await process_frame
	Store.clear_all_new()
	ui = (load(UI) as GDScript).call("open_codex", layer, true)
	await process_frame
	await process_frame
	var pg: Object = ui.get("page")
	pg.set("wheel", false)
	var bk := book()
	check("刚开：载入页盖着、书还没亮相", (pg.get("_load") as Control).visible and float(bk.get("reveal")) == 0.0 and not bool(bk.get("shown")))
	await shot("solo")
	await wait_built()
	check("载入页至少盖了半秒", float(pg.get("_t")) >= 0.5, "%.2f" % float(pg.get("_t")))
	await wait(1.4)
	check("书亮相了、载入页撤了", bool(bk.get("shown")) and float(bk.get("reveal")) >= 1.0 and not (pg.get("_load") as Control).visible)
	check("单开的图鉴：没有页签、没有材料牌，返回钮在", not (ui.get("_tabbar") as Control).visible and not (ui.get("_counters") as Control).visible and (ui.get("_back") as Control).is_visible_in_tree())
	check("没有新卡时停在扉页", int(bk.get("spread")) == 0, str(bk.get("spread")))
	await wait(0.6)
	await shot("solo")              # 扉页 + 目录：书签压在纸底下
	# 书签里头那一截不能高过左边那叠纸（扉页时最薄）
	var top := 0.0
	for tb: Dictionary in bk.get("_tabs"):
		var mi: MeshInstance3D = tb["mi"]
		top = maxf(top, (mi.transform * Vector3(0.48, 0.0, 0.0)).y)
	var paper := 0.006 + float(bk.get("_hL")) * (1.0 - exp(-3.0 / 0.34))
	check("书签最高的那头在纸面底下", top < paper - 0.01, "%.3f / 纸面 %.3f" % [top, paper])
	# 书不晃：隔一秒镜头一动不动（指针挪到角上也一样）
	var c0: Transform3D = (bk.get("_cam") as Camera3D).transform
	await move(Vector2(80, 80))
	await wait(1.0)
	var c1: Transform3D = (bk.get("_cam") as Camera3D).transform
	check("镜头不动（书不晃）", c0.origin.distance_to(c1.origin) < 0.0001 and c0.basis.z.distance_to(c1.basis.z) < 0.0001, "%.5f" % c0.origin.distance_to(c1.origin))
	# 去神卷，拿化龙，点「养成」→ 养成页（有页签），返回 → 回到书；再返回 → 关
	bk.call("flip_to", int(bk.call("spread_of", "hualong")), true)
	await wait_idle()
	await wait(0.4)
	await shot("solo")
	await tap(slot_pos("hualong"))
	await wait(1.0)
	check("点化龙 → 把玩", str(bk.call("inspect_id")) == "hualong")
	await shot("solo")
	# 把玩时有视差：指针挪到另一头，镜头跟着错开、卡朝那边歪（触屏没有指针：跟卡自己的摆动走，镜头也在动）
	await move(Vector2(160, 180))
	await wait(0.7)
	var pa: Transform3D = (bk.get("_cam") as Camera3D).transform
	await shot("solo")
	await move(Vector2(1000, 800))      # 两个点都落在书上（右边是批注笺，指针移到它上面不算）
	await wait(0.7)
	var pb: Transform3D = (bk.get("_cam") as Camera3D).transform
	await shot("solo")
	check("把玩时镜头有视差", pa.origin.distance_to(pb.origin) > (0.02 if bool(ui.get("touch")) else 0.15), "%.3f" % pa.origin.distance_to(pb.origin))
	check("卡的位置还钉在屏幕上", (bk.call("inspect_rect") as Rect2).size.x > 50.0)
	(pg.get("_btn_grow") as Button).pressed.emit()
	await wait(0.8)
	check("点「养成」→ 养成页，页签回来了", str(ui.call("tab_key")) == "grow" and (ui.get("_tabbar") as Control).visible)
	await key("ui_cancel")
	await wait(0.4)
	await wait_built()
	await wait(1.2)
	check("养成页返回 → 回到书", is_instance_valid(ui) and str(ui.call("tab_key")) == "codex", str(ui.call("tab_key")) if is_instance_valid(ui) else "关了")
	check("回到书：页签又收起来了", not (ui.get("_tabbar") as Control).visible)
	await key("ui_cancel")
	await wait(0.5)
	check("书上返回 → 关掉", not is_instance_valid(ui) or ui.is_queued_for_deletion() or not ui.is_inside_tree())


## 连翻的逐帧（看翻书的样子）
func _riffle() -> void:
	await open_ui("hualong")
	await wait_built()
	await wait_idle()
	await wait(0.5)
	var bk := book()
	var cs: Array = bk.get("chapter_spread")
	bk.call("flip_to", int(cs[0]), true)
	for i in 10:
		await wait(0.07)
		await shot("riffle")
	await wait_idle()
	await wait(0.3)
	bk.call("step", 1)
	for i in 6:
		await wait(0.09)
		await shot("riffle")
