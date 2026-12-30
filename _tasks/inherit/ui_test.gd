extends SceneTree
## 抽传承和图鉴（scripts/inherit/inherit_ui.gd + page_draw3d + page_codex3d + 卡 inherit_card.gd）的小样 + 自检；养成在备战里，看 _tasks/metro：
## 不起主场景，搭一片假场景当「要被虚化的背景」，自检档里塞几枚传承和星钻，真把界面开出来，一步步操作并截图。
## 跑法（要真窗口，走 run_hidden；一次只跑一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/inh_ui --resolution 1600x900 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test[=<档>] [--touch] [--web-fonts] [--lite] [--tag=x]
##   档：all（codex + draw）| codex 批注笺和底下那颗钮 | draw 待机 / 概率公示 / 星钻不够 / 十连 | draw1 神阶保底单抽 | drawlock 历练中
##       | cards / apexcards 卡面陈列 | hub 真主城 | glyphs 倒字表
##   手机 / 网页那一档：godot 参数里加 --rendering-method gl_compatibility（放在 -s 前面），分辨率用 1701x900 / 740x360，带 --touch --web-fonts。
## 必须带 --inherit-ui-test（存档走自检档，不碰玩家的档）。截图 _shots/preview/inh_ui_<页><tag>_<n>.jpg；
## 每条输出以 [inhui] 开头，最后一行「结论」；有不通过的退出码是 1。

const UI := "res://scripts/inherit/inherit_ui.gd"
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const TEST_DEV := 29        # 自检自己发的输入事件都标这个设备号

## 2026-11-30：隐藏的自检窗口会收到用户的真实输入（他同时在自己的游戏窗口里点启灵，这边就凭空多出一次十连、返回钮点不着）。
## 不是自检发的鼠标 / 键盘 / 触摸 / 手柄事件一律在这儿吞掉（_input 排在界面之前）
class InputGuard extends Node:
	var eaten := 0

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(e: InputEvent) -> void:
		if e.device == 29 or e.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if e is InputEventMouse or e is InputEventKey or e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventJoypadButton or e is InputEventJoypadMotion:
			eaten += 1
			if eaten <= 6 and not (e is InputEventMouseMotion):
				print("[inhui] 吞掉一条不是自检发的输入：", e.as_text())
			get_viewport().set_input_as_handled()


var ui: Control
var layer: CanvasLayer
var fails := 0
var _page := "all"
var _tag := ""
var _dir := ""
var _n := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ok := false
	for a: String in args:
		if a == "--inherit-ui-test":
			ok = true
		elif a.begins_with("--inherit-ui-test="):
			ok = true
			_page = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
	if not ok:
		push_error("要带 --inherit-ui-test（否则会读写玩家自己的存档）")
		quit(1)
		return
	_dir = ProjectSettings.globalize_path("res://_shots/preview")
	if not args.has("--real-input"):
		root.add_child(InputGuard.new())
	if args.has("--web-fonts"):
		UiStyle.force_bundled = true
	if args.has("--lite"):
		Vfx.lite = true
	if _page == "hub":
		_boot_hub.call_deferred()
	else:
		_build_scene.call_deferred()


## 真游戏：开机进主城，真点右上角的「传承」圆钮
func _boot_hub() -> void:
	var m: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	current_scene = m
	var cam: Variant = m.get("cam")
	if is_instance_valid(cam):
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		var h: Variant = m.get("hub")
		var pl: Variant = m.get("player")
		if is_instance_valid(h) and bool(h.get("active")) and is_instance_valid(pl) and (pl as Node).process_mode != Node.PROCESS_MODE_DISABLED:
			break
		await process_frame
	await wait(3.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	say("开机完成（%.0f 秒），画面 %s，渲染 %s" % [float(Time.get_ticks_msec() - t0) * 0.001, root.get_visible_rect().size, RenderingServer.get_current_rendering_method()])
	var hud: Node = m.get("hud")
	var bag: Button = hud.get("_bag_btn")
	var dbtn: Button = hud.get("_draw_btn")
	var shop: Button = hud.get("_shop_btn")
	check("主城右上角：抽传承、备战、商店从左往右排", dbtn.visible and dbtn.position.x < bag.position.x and bag.position.x < shop.position.x and dbtn.position.x > 0.0,
			"抽传承 %s 备战 %s 商店 %s" % [dbtn.position, bag.position, shop.position])
	check("星钻够抽 → 抽传承有红点", bool(dbtn.get_meta("news", false)))
	await shot("hub")
	var lvl: Node = m.get("level_ui")
	for attempt in 3:
		var p0 := dbtn.get_global_transform_with_canvas() * (dbtn.size * Vector2(0.5, 0.4))
		await mouse(p0, true)
		await mouse(p0, false)
		# 入口先走一段载入，等它开出来（最多 10 秒）
		var c0 := Time.get_ticks_msec()
		while _find_ui(lvl) == null and Time.get_ticks_msec() - c0 < 10000:
			await process_frame
		ui = _find_ui(lvl)
		if ui != null:
			break
	check("点「抽传承」开出抽传承页", ui != null and str(ui.call("tab_key")) == "draw")
	if ui == null:
		quit(1)
		return
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.1)
	await wait(2.0)
	await shot("hub")
	check("开着时树暂停、主视口 3D 关了", paused and root.disable_3d)
	var dpg: Object = ui.get("page")
	check("没有返回钮、星界搭好了", not (ui.get("_back") as Control).visible and bool((dpg.get("_scene") as Object).get("built")))
	(dpg.get("_btn_codex") as Button).pressed.emit()
	await wait(0.4)
	var cpg: Object = ui.get("page")
	check("点「图鉴」翻到图鉴", str(ui.call("tab_key")) == "codex" and (ui.get("_back") as Control).visible)
	for _j in 100:
		if bool((cpg.get("_book") as Object).get("shown")):
			break
		await wait(0.1)
	await wait(1.6)
	await shot("hub")
	check("书亮相了", float((cpg.get("_book") as Object).get("reveal")) >= 1.0)
	ui.call("leave_page")
	await wait(0.6)
	check("图鉴返回 = 回抽传承", str(ui.call("tab_key")) == "draw")
	(ui.get("page") as Object).call("on_back")
	await wait(0.8)
	check("关掉后回主城：暂停解除、3D 恢复", _find_ui(lvl) == null and not paused and not root.disable_3d)
	say("结论：%s（不通过 %d 项）" % ["全部通过" if fails == 0 else "有问题", fails])
	quit(1 if fails > 0 else 0)


func _find_ui(host: Node) -> Control:
	if host == null:
		return null
	for c in host.get_children():
		if c is Control and (c.get_script() as Script) != null and (c.get_script() as Script).resource_path.ends_with("inherit_ui.gd") and not c.is_queued_for_deletion():
			return c
	return null


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.66, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 1.0)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(-0.4, -0.8, -0.5).normalized(), Vector3.UP)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(200, 200)
	ground.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.5, 0.62, 0.42)
	ground.material_override = gmat
	world.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := [Color(0.95, 0.62, 0.7), Color(0.55, 0.42, 0.75), Color(0.9, 0.82, 0.6), Color(0.35, 0.6, 0.8), Color(0.8, 0.35, 0.3), Color(0.92, 0.9, 0.86)]
	for i in 60:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var h := rng.randf_range(1.5, 9.0)
		bm.size = Vector3(rng.randf_range(1.5, 4.0), h, rng.randf_range(1.5, 4.0))
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i % cols.size()]
		b.material_override = m
		b.position = Vector3(rng.randf_range(-45.0, 45.0), h * 0.5, rng.randf_range(-70.0, -8.0))
		world.add_child(b)
	var cam := Camera3D.new()
	cam.fov = 60.0
	world.add_child(cam)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.12, -1.0).normalized(), Vector3.UP), Vector3(0.0, 4.0, 10.0))
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	_run.call_deferred()


func say(s: String) -> void:
	print("[inhui] " + s)


func check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[inhui] %s %s%s" % ["通过" if ok else "不通过", what, ("｜" + detail) if detail != "" else ""])


func wait(sec: float) -> void:
	# 长帧会把定时器一口气走完，页里的动画却按每帧上限走：到点后再跑几帧
	await create_timer(sec, true, false, true).timeout
	for i in 6:
		await process_frame


func shot(page: String) -> void:
	await RenderingServer.frame_post_draw
	if OS.get_cmdline_user_args().has("--noshot"):      # 量帧耗时用：不存图（存图那一帧很长）
		return
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	_n[page] = int(_n.get(page, 0)) + 1
	var path := _dir.path_join("inh_ui_%s%s_%d.jpg" % [page, _tag, int(_n[page])])
	img.save_jpg(path, 0.9)
	print("[inhui] saved ", path, " ", img.get_size())


## 画布坐标 → 窗口坐标（窗口和画布大小不一样时，parse_input_event 吃的是窗口坐标）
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


func move(p: Vector2, held := false) -> void:
	var e := InputEventMouseMotion.new()
	e.device = TEST_DEV
	e.position = scr(p)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)
	await process_frame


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


## 控件中心（画布坐标）
func center_of(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


func _seed() -> void:
	Store.data()
	Store.grant("hualong", 12, 2, true)
	Store.add_exp("hualong", 1700.0)
	Store.grant("jiuxiao_yinlei", 3, 1, false)
	Store.grant("xuanbing_pozhenqiang", 1, 0, false)
	Store.grant("lihuo_hulu", 6, 4, false)
	Store.grant("tayun_bu", 1, 0, false)
	Store.grant("zhoutian_xingpan", 2, 0, false)
	Store.clear_new("tayun_bu")
	Profile.data()["diamonds"] = 2360
	say("种子：拥有 %d 枚，化龙 Lv%d 觉醒 %d/4，本命 %s，星钻 %d" % [Store.collect_count(), Store.lv("hualong"), Store.aw("hualong"), Store.equipped(), Profile.diamonds()])


func open_ui(key: String, arg := "") -> void:
	# 等上一页真没了再开：两页交叠的话，新页记下的「原来就停着」是上一页停的，关掉以后解不开
	if is_instance_valid(ui):
		ui.queue_free()
		while is_instance_valid(ui):
			await process_frame
	ui = (load(UI) as GDScript).call("open", layer, true, key, arg)
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.1)
	var pg: Variant = ui.get("page")
	if pg != null and "wheel" in (pg as Object):
		(pg as Object).set("wheel", false)


func _run() -> void:
	await wait(0.3)
	_seed()
	if _page == "glyphs":
		await _glyphs()
	for p: String in (["codex", "draw"] if _page == "all" else [_page]):
		match p:
			"cards": await _cards()
			"apexcards": await _apex_cards()
			"codex": await _codex()
			"draw": await _draw()
			"draw1": await _draw_one()
			"drawlock": await _draw_lock()
	if is_instance_valid(ui):
		ui.call("close")
		# 截图或倒字那一帧很长，定时器会比关页的补间先到，所以按真实时间等它走
		var c0 := Time.get_ticks_msec()
		while is_instance_valid(ui) and Time.get_ticks_msec() - c0 < 3000:
			await process_frame
		check("关掉后暂停解除", not paused)
	say("结论：%s（不通过 %d 项）" % ["全部通过" if fails == 0 else "有问题", fails])
	quit(1 if fails > 0 else 0)


## 卡片陈列：五个品阶 + 未得 + 卡背 + 圆满，看着色器
func _cards() -> void:
	var box := Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.075, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(bg)
	var ids := ["tayun_bu", "lihuo_hulu", "xuanbing_pozhenqiang", "jiuxiao_yinlei", "hualong", "danfeng_huanyang", "chiya_longshi"]
	var vs: Vector2 = root.get_visible_rect().size
	var w := minf(vs.x / 8.2, 210.0)
	var cards: Array = []
	for i in ids.size():
		var c: Control = Card.new()
		c.size = Vector2(w, w * 1.5)
		box.add_child(c)
		c.position = Vector2(vs.x * (float(i) + 0.6) / 7.6 - w * 0.5, vs.y * 0.3 - w * 0.75)
		c.call("set_card", ids[i])
		cards.append(c)
	(cards[6] as Control).call("set_back", true)
	(cards[3] as Control).set("perfect", true)
	(cards[3] as Control).call("sync_store")
	# 第二排：放大的神阶 + 天阶 + 未得神阶，看细节
	for j in 3:
		var big: Control = Card.new()
		var bw := minf(vs.x / 4.6, 300.0)
		big.size = Vector2(bw, bw * 1.5)
		box.add_child(big)
		big.position = Vector2(vs.x * (0.2 + 0.3 * float(j)) - bw * 0.5, vs.y * 0.74 - bw * 0.75 + 30.0)
		big.call("set_card", ["hualong", "jiuxiao_yinlei", "danfeng_huanyang"][j])
		big.set("ext_tilt", Vector2([0.0, 0.32, -0.25][j], [0.0, -0.12, 0.1][j]))
	await wait(1.2)
	await shot("cards")
	await wait(0.9)
	await shot("cards")
	box.queue_free()
	await process_frame


# ---------- 帝阶（第 6 档，只有雷神宙斯）的卡面 ----------

## 六阶的卡排一排（凡 → 帝）+ 神 / 帝放大对照（正面、带倾斜、没得到的、背面）
func _apex_cards() -> void:
	var box := Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.075, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(bg)
	var vs: Vector2 = root.get_visible_rect().size
	var bw := minf(vs.x / 6.4, 250.0)
	# 先摆「没得到」的那张（这时自检档里还没有雷神宙斯），再发一份摆其余的
	var lk: Control = Card.new()
	lk.size = Vector2(bw, bw * 1.5)
	lk.set("hd", true)
	box.add_child(lk)
	lk.position = Vector2(vs.x * (0.12 + 0.19 * 3.0) - bw * 0.5, vs.y * 0.72 - bw * 0.75 + 20.0)
	lk.call("set_card", "leishen_zeus")
	check("没得到的帝阶卡是锁着的（墨影）", bool(lk.get("locked")))
	Store.grant("leishen_zeus", 1, 0, false)
	var ids := ["tayun_bu", "lihuo_hulu", "xuanbing_pozhenqiang", "jiuxiao_yinlei", "hualong", "leishen_zeus"]
	var w := minf(vs.x / 8.2, 190.0)
	var tiers: Array = []
	for i in ids.size():
		var c: Control = Card.new()
		c.size = Vector2(w, w * 1.5)
		box.add_child(c)
		c.position = Vector2(vs.x * (float(i) + 0.7) / 6.4 - w * 0.5, vs.y * 0.27 - w * 0.75)
		c.call("set_card", ids[i])
		tiers.append(Defs.tier_of(ids[i]))
	check("六张卡 = 凡 → 帝各一张", tiers == [0, 1, 2, 3, 4, 5], str(tiers))
	# 第二排：神阶（对照）、帝阶正面、帝阶倾斜、帝阶没得到（压暗）、帝阶背面
	var big_ids := ["hualong", "leishen_zeus", "leishen_zeus", "leishen_zeus", "leishen_zeus"]
	for j in big_ids.size():
		if j == 3:
			continue
		var big: Control = Card.new()
		big.size = Vector2(bw, bw * 1.5)
		big.set("hd", true)
		box.add_child(big)
		big.position = Vector2(vs.x * (0.12 + 0.19 * float(j)) - bw * 0.5, vs.y * 0.72 - bw * 0.75 + 20.0)
		big.call("set_card", big_ids[j])
		if j == 2:
			big.set("ext_tilt", Vector2(0.32, -0.12))
			big.set("aw", 3)              # 觉醒珠亮三颗（看白金底上的亮 / 暗珠）
			big.call("_push_static")
		elif j == 4:
			big.call("set_back", true)
	await wait(1.2)
	await shot("apexcards")
	await wait(2.5)
	await shot("apexcards")
	box.queue_free()
	await process_frame


# ---------- 图鉴 ----------

func _toast() -> String:
	return str((ui.get("_toast_lab") as Label).text)


## fest_kit 的按钮：字存在 meta 里
func _fest(b: Variant) -> String:
	return str((b as Button).get_meta("text", ""))


func _set_cnt(id: String, n: int) -> void:
	((Store.data()["owned"] as Dictionary)[id] as Dictionary)["cnt"] = n


## 图鉴：看一张卡的笺（觉醒进度、来源）；底下只有一颗钮，有的去备战养成，没有的去抽
func _codex() -> void:
	Store.data()["bound"] = "hualong"
	_set_cnt("hualong", 0)
	var had := Store.cnt("lihuo_hulu")
	await open_ui("codex", "")
	var pg: Control = ui.get("page")
	for _i in 200:
		if bool((pg.get("_book") as Object).get("shown")):
			break
		await wait(0.05)
	await wait(2.0)
	await shot("codex")
	check("标题写着收集数和本周带回份数", str((pg.get("_title") as Label).text).contains("探索 0/5") and str((pg.get("_title") as Label).text).contains("首领 0/2"), str((pg.get("_title") as Label).text))
	for id: String in ["danfeng_huanyang", "leishen_zeus", "jingang_fozhang", "lihuo_hulu"]:
		pg.call("goto", id)
		await wait(1.6)
		# 还在翻页时书不让拿卡：机器忙翻得慢，等它肯为止，别按秒数猜
		for _i in 40:
			if str((pg.get("_book") as Object).call("inspect_id")) == id:
				break
			pg.call("_open_inspect", id)
			await wait(0.2)
		await wait(1.4)
		await shot("codex")
		var b: Button = pg.get("_btn_grow")
		say("%s：%s｜%s" % [id, _fest(b), str((pg.get("_desc") as Label).text)])
		if id == "lihuo_hulu":
			check("有的：只有一颗「养成」", _fest(b) == "养成" and not bool(b.get_meta("off", false)), _fest(b))
			b.pressed.emit()
			check("点养成：关页、接着去备战那一枚，这儿不花份数", str(ui.get("next")) == "grow:lihuo_hulu" and bool(ui.get("_closing")) and Store.bound_id() == "hualong" and Store.cnt("lihuo_hulu") == had, str(ui.get("next")))
			await wait(0.3)
			check("图鉴走了，停的都放开了", not is_instance_valid(ui) and not paused)
		elif id == "jingang_fozhang":
			check("没得到、已开放：去抽一发", _fest(b) == "去抽一发" and not bool(b.get_meta("off", false)), _fest(b))
		else:
			check("没开放：暂未开放", _fest(b) == Defs.NOT_OPEN and bool(b.get_meta("off", false)), _fest(b))


# ---------- 抽传承 ----------

## 一直等到结果页（every > 0 = 一路隔几秒截一张）
func _until_result(pg: Control, tag := "", every := 0.0, max_sec := 60.0) -> void:
	var t0 := Time.get_ticks_msec()
	while str(pg.call("state")) != "result" and Time.get_ticks_msec() - t0 < int(max_sec * 1000.0):
		if every > 0.0:
			await shot(tag)
		await wait(maxf(every, 0.1))
	await wait(1.4)


func _open_draw() -> Control:
	await open_ui("draw")
	var pg: Control = ui.get("page")
	var t0 := Time.get_ticks_msec()
	while (is_instance_valid(pg.get("_loading")) or not (pg.get("_ui") as Control).visible) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await wait(1.2)
	return pg


func _draw() -> void:
	Profile.data()["diamonds"] = 1060
	Store.data()["draws"] = 0
	var pg := await _open_draw()
	check("抽传承页开出来：首次说明在", str(pg.call("state")) == "idle" and str(pg.call("pity_lines")).contains("头一抽"), str(pg.call("pity_lines")))
	await shot("draw")
	var b1: Button = pg.call("btn", 1)
	var b10: Button = pg.call("btn", 10)
	if bool(ui.get("touch")):
		check("手机上按钮 ≥ 88 高", b1.size.y >= 88.0 and b10.size.y >= 88.0, "%s %s" % [str(b1.size), str(b10.size)])
	pg.call("_open_odds")
	await wait(0.6)
	await shot("draw")
	(pg.get("_pop") as Control).queue_free()
	Profile.data()["diamonds"] = 960
	pg.call("refresh")
	pg.call("_press_go", 10)
	await wait(0.4)
	check("960 星钻点十连：没扣、说还差 40", Profile.diamonds() == 960 and str(pg.call("state")) == "idle" and _toast() == "还差 40 星钻" and bool(b10.get_meta("off", false)) and not bool(b1.get_meta("off", false)), _toast())
	await shot("draw")
	Profile.data()["diamonds"] = 1060
	pg.call("refresh")
	Store.seed_rng(11)
	pg.call("go", 10)
	await _until_result(pg, "drawrun", 1.2)
	check("十连：扣 1,000、十张", Profile.diamonds() == 60 and (pg.get("_results") as Array).size() == 10, str(Profile.diamonds()))
	await shot("draw")
	pg.call("back_to_altar")
	await wait(1.0)
	await shot("draw")
	check("首次说明没了，回到两条保底", not str(pg.call("pity_lines")).contains("头一抽"), str(pg.call("pity_lines")))


## 单抽两种结果：新传承 / 多一份（神阶保底）
func _draw_one() -> void:
	Profile.data()["diamonds"] = 5000
	var h := Store.data()
	h["draws"] = 9
	((h["owned"] as Dictionary)["hualong"] as Dictionary)["n"] = 1
	((h["owned"] as Dictionary)["hualong"] as Dictionary)["aw"] = 0
	var pg := await _open_draw()
	(h["pity"] as Dictionary)["since_top"] = Defs.PITY_TOP - 1
	pg.call("go", 1)
	await _until_result(pg, "draw1run", 1.0)
	var r: Dictionary = (pg.get("_results") as Array)[0]
	check("第 %d 抽必出神阶、化龙多一份（觉醒不动）、演了一次中大奖" % Defs.PITY_TOP, r["id"] == "hualong" and r["outcome"] == "copy" and int(r["aw"]) == 0 and r["pity"] == "top" and int(pg.call("jackpots")) == 1, str(r))
	await shot("draw1")
	var seen := {}
	for i in 24:
		if seen.has("new") and seen.has("copy"):
			break
		Profile.data()["diamonds"] = 5000
		Store.seed_rng(300 + i)
		pg.call("go", 1, true)
		await wait(0.3)
		pg.call("skip_all")
		await _until_result(pg)
		var o := str((pg.get("_results") as Array)[0]["outcome"])
		if not seen.has(o):
			seen[o] = true
			await shot("draw1")
	check("新传承 / 多一份两种结果都看到了", seen.has("new") and seen.has("copy"), str(seen.keys()))


func _draw_lock() -> void:
	Profile.data()["live"] = {"gear": [], "carry": []}
	var pg := await _open_draw()
	var d := Profile.diamonds()
	pg.call("go", 1)
	await wait(0.6)
	await shot("drawlock")
	check("出门在外不能抽（星钻没动）、按钮发灰", Profile.diamonds() == d and str(pg.call("state")) == "idle" and bool((pg.call("btn", 1) as Button).get_meta("off", false)))
	Profile.data()["live"] = null


# ====================================================================
# glyphs：把传承页每一页、每种演出都走一遍，再把字库里排过的字（按 字号 / 描边）倒出来
# （给 scripts/inherit/glyph_prime.gd 的表用：主城里提前排这些字，第一次开页 / 换页就不卡）。
# 跑法：手机 / 网页那一档（--rendering-method gl_compatibility … -- --inherit-ui-test=glyphs --web-fonts --touch）
# ====================================================================


func _glyphs() -> void:
	await _codex()
	await _draw()
	await _draw_one()
	var ts := TextServerManager.get_primary_interface()
	var seen := {}
	var q: Array = [UiStyle.brush(), UiStyle.kai()]
	while not q.is_empty():
		var ff: Variant = q.pop_back()
		if ff == null or seen.has(ff):
			continue
		seen[ff] = true
		for fb: Font in (ff as Font).fallbacks:
			q.append(fb)
		if not (ff is FontFile):
			continue
		var fo := ff as FontFile
		var rids := fo.get_rids()
		for ci in fo.get_cache_count():
			for sz: Vector2i in fo.get_size_cache_list(ci):
				var chars := ""
				for gi: int in fo.get_glyph_list(ci, sz):
					var cp := ts.font_get_char_from_glyph_index(rids[ci], sz.x, gi)
					if cp > 32:
						chars += String.chr(cp)
				print("[inh-glyph] %s|%d|%d|%s" % [fo.resource_path.get_file(), sz.x, sz.y, chars])
