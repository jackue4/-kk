extends SceneTree
## 上古传承界面（scripts/inherit/inherit_ui.gd + 图鉴 / 养成 + 启灵 / 炼化占位页 + 卡 inherit_card.gd）的小样 + 自检：
## 不起主场景，搭一片假场景当「要被虚化的背景」，自检档里塞几枚传承和材料，真把界面开出来，一步步操作并截图。
## 跑法（要真窗口，走 run_hidden；一次只跑一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/inh_ui --resolution 1600x900 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test[=codex|grow|draw|forge|cards|all] [--touch] [--web-fonts] [--lite] [--tag=x]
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
	var btn: Button = hud.get("_inh_btn")
	var dock: Array = hud.get("_dock")
	var bag: Button = hud.get("_bag_btn")
	var dbtn: Button = hud.get("_draw_btn")
	check("主城右上角六颗：启灵在最左、然后传承，英雄 / 备战 / 坊市 / 境界还在原位", btn != null and btn.visible and dbtn != null and dbtn.visible and dock.size() == 3
			and dbtn.position.x < btn.position.x and btn.position.x < (dock[0] as Button).position.x and (dock[0] as Button).position.x < bag.position.x and dbtn.position.x > 0.0,
			"启灵 %s 传承 %s 英雄 %s 备战 %s" % [dbtn.position if dbtn != null else Vector2.ZERO, btn.position if btn != null else Vector2.ZERO, (dock[0] as Button).position, bag.position])
	check("有见面礼 → 传承圆钮有红点（有新得的）、启灵圆钮有红点（材料够抽）", bool(hud.get("_inh_news")) and bool(hud.get("_draw_news")))
	await shot("hub")
	var lvl: Node = m.get("level_ui")
	# 2026-11-30 第二轮：先真点「启灵」——单开启灵页（没有顶栏 / 页签），页上的关闭钮关掉整个界面
	for attempt0 in 3:
		var p0 := dbtn.get_global_transform_with_canvas() * (dbtn.size * Vector2(0.5, 0.4))
		await mouse(p0, true)
		await mouse(p0, false)
		await wait(0.3)
		ui = _find_ui(lvl)
		if ui != null:
			break
	check("点「启灵」开出单独的启灵页", ui != null and bool(ui.get("solo")) and str(ui.call("tab_key")) == "draw")
	if ui != null:
		for _i0 in 80:
			if bool(ui.get("_bg_ready")):
				break
			await wait(0.1)
		await wait(2.0)
		await shot("hub")
		var dpg: Object = ui.get("page")
		check("单开的启灵页：没有顶栏 / 页签、星界搭好了", not (ui.get("_bar") as Control).visible and not (ui.get("_tabbar") as Control).visible and bool((dpg.get("_scene") as Object).get("built")))
		dpg.call("on_back")
		await wait(0.8)
		check("启灵页关掉后回主城：暂停解除、3D 恢复", _find_ui(lvl) == null and not paused and not root.disable_3d)
		ui = null
	for attempt in 3:
		var p := btn.get_global_transform_with_canvas() * (btn.size * Vector2(0.5, 0.4))
		await mouse(p, true)
		await mouse(p, false)
		await wait(0.3)
		ui = _find_ui(lvl)
		if ui != null:
			break
		# 2026-11-27 复核：这一档偶发「点了没开」——把 hud._open_inherit 里会挡住的几样都记下来，下回失败能看出是哪一条
		say("第 %d 次点「传承」没开：演出中=%s 树暂停=%s 关卡界面开着=%s 换场中=%s 在关卡里=%s 按钮显示=%s 鼠标位置 %s 按钮框 %s" % [attempt + 1,
				str(hud.call("_cine_busy")), str(paused), str(lvl.call("is_open")) if lvl != null else "-", str(m.get("_switching")),
				str(m.get("level") != null), str(btn.is_visible_in_tree()), str(p), str(btn.get_global_rect())])
	check("点「传承」开出传承页", ui != null)
	if ui == null:
		quit(1)
		return
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.1)
	await wait(1.4)
	check("开着时树暂停、主视口 3D 关了", paused and root.disable_3d)
	await shot("hub")
	# 2026-11-30 图鉴第三轮：「传承」开的是 养成 / 炼化（图鉴单独一颗，在最左边）
	check("「传承」开出来是养成页，页签只有 养成 / 炼化", str(ui.call("tab_key")) == "grow" and (ui.get("_tabs") as Array).size() == 2, str(ui.call("tab_key")))
	ui.call("close")
	await wait(0.6)
	check("关掉后暂停解除、3D 恢复", not paused and not root.disable_3d)
	await shot("hub")
	var cbtn: Button = hud.get("_codex_btn")
	check("主城右上最左多一颗「图鉴」", cbtn != null and cbtn.is_visible_in_tree() and cbtn.position.x < btn.position.x - 150.0, str(cbtn.position) if cbtn != null else "没有")
	if cbtn != null:
		var cp := cbtn.get_global_transform_with_canvas() * (cbtn.size * Vector2(0.5, 0.4))
		await mouse(cp, true)
		await mouse(cp, false)
		await wait(0.3)
		ui = _find_ui(lvl)
		check("点「图鉴」开出单独的图鉴", ui != null and bool(ui.get("solo")) and str(ui.call("tab_key")) == "codex")
		if ui != null:
			var cpg: Object = ui.get("page")
			for _j in 100:
				if bool((cpg.get("_book") as Object).get("shown")):
					break
				await wait(0.1)
			await wait(1.6)
			await shot("hub")
			check("单开的图鉴：没有页签 / 材料牌，书亮相了", not (ui.get("_tabbar") as Control).visible and not (ui.get("_counters") as Control).visible and float((cpg.get("_book") as Object).get("reveal")) >= 1.0)
			ui.call("_go_back")
			await wait(0.8)
			check("图鉴返回 = 回主城：暂停解除、3D 恢复", _find_ui(lvl) == null and not paused and not root.disable_3d)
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
	await create_timer(sec, true, false, true).timeout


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
	Store.add_mats({"shougu": 64, "lingjing": 12, "guhun": 2})
	# §十八 五阶碎片：神阶够合成一份（养成页合成化龙）、玄阶够一份、天阶不够（12 个）；凡 / 灵也摆几个（顶栏五个数都不是 0）
	# §二十五 碎片量级 ×SHARD_K：摆的数也照新量级（顶栏五个数是三位数，量一量手机上挤不挤）
	Store.add_shards(0, 37 * Defs.SHARD_K)
	Store.add_shards(1, 9 * Defs.SHARD_K)
	Store.add_shards(2, int(Defs.SYNTH_COST[2]))
	Store.add_shards(3, 12 * Defs.SHARD_K)
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))
	say("种子：拥有 %d 枚，化龙 Lv%d 觉醒 %d/4，本命 %s，碎片 %s" % [Store.collect_count(), Store.lv("hualong"), Store.aw("hualong"), Store.equipped(), str(Store.shard_arr())])


func open_ui(key: String, arg := "") -> void:
	if is_instance_valid(ui):
		ui.queue_free()
		await process_frame
	ui = (load(UI) as GDScript).call("open", layer, true, key, arg)
	for _i in 80:
		if bool(ui.get("_bg_ready")):
			break
		await wait(0.1)
	var pg: Variant = ui.get("page")
	if pg != null and (pg as Object).get("wheel") != null:
		(pg as Object).set("wheel", false)


func _run() -> void:
	await wait(0.3)
	_seed()
	var pages := ["codex", "grow", "draw", "forge"] if _page == "all" else [_page]
	if _page == "cards":
		await _cards()
	if _page == "glyphs":
		await _glyphs()
		say("结论：%s（不通过 %d 项）" % ["全部通过" if fails == 0 else "有问题", fails])
		quit(1 if fails > 0 else 0)
		return
	for p: String in pages:
		if p == "codex":
			await _codex()
		elif p == "grow":
			await _grow()
		elif p.begins_with("draw") and p != "draw":
			await _draw_case(p)
		elif p in ["synth", "synthaw", "fuse", "decomp", "decompall", "keep", "fuseapex", "decompapex", "synthapex"]:
			await _forge_case(p)
		elif p == "apexcards":
			await _apex_cards()
		elif p == "apexgrow":
			await _apex_grow()
		elif p == "apexcodex":
			await _apex_codex()
		elif p == "draw" or p == "forge":
			await open_ui(p, "hualong")
			await wait(1.0)
			check("%s 页开出来" % p, str(ui.call("tab_key")) == p and is_instance_valid(ui.get("page")))
			await shot(p)
			if p == "forge":
				# 壳的二次确认 + 提示条（给下一位做启灵 / 炼化用）
				var hit := [false]
				ui.call("confirm", "五份玄阶融合成一份天阶传承？", "融合", func() -> void: hit[0] = true)
				await wait(0.4)
				await shot(p)
				check("二次确认点「融合」调到回调", bool(ui.call("press_confirm")) and bool(hit[0]))
				ui.call("toast", "提示条")
				await wait(0.3)
				await shot(p)
	if is_instance_valid(ui):
		ui.call("close")
		await wait(0.9)      # 2026-11-30：0.4 秒偶发不够（紧跟着一张截图的那一帧很长，关页的补间还没走完）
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


# ---------- 帝阶（2026-12-07，第 6 档，只有雷神宙斯）：卡面 / 养成 / 老 2D 图鉴 / 炼化（fuseapex / decompapex / synthapex 在 _forge_case）----------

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


## 养成页：有了的帝阶（碎片价 80、图标是帝阶碎片）→ 份数吃光时那颗钮写「去融合」、点了开在融合台的神阶那一档
func _apex_grow() -> void:
	Store.grant("leishen_zeus", 3, 1, false)
	Store.add_shards(5, 16)
	await open_ui("grow", "leishen_zeus")
	await wait(1.6)
	var pg: Control = ui.get("page")
	check("养成页开出来、是雷神宙斯（帝阶）", str(ui.call("tab_key")) == "grow" and str(pg.get("_id")) == "leishen_zeus" and Defs.tier_of("leishen_zeus") == 5)
	var cic: TextureRect = pg.get("_cost_ic")
	check("按钮右边写「帝阶碎片 有/要」（16/%d）、图标是帝阶碎片" % int(Defs.SYNTH_COST[5]), str((pg.get("_cost_lab") as Label).text) == "16/%d" % int(Defs.SYNTH_COST[5])
			and cic.texture != null and cic.texture.resource_path.ends_with("shard_5.png"), "%s %s" % [str((pg.get("_cost_lab") as Label).text), cic.texture.resource_path if cic.texture != null else "-"])
	var l5: Label = ui.call("counter_label", "s5") as Label
	check("顶栏：有帝阶碎片时多出帝阶那一格（16）", l5 != null and l5.is_visible_in_tree() and l5.text == "16", l5.text if l5 != null else "-")
	await shot("apexgrow")
	# 份数吃光：那颗钮写「去融合」
	(Store.data()["owned"]["leishen_zeus"] as Dictionary)["cnt"] = 0
	Store.add_shards(5, -16)
	await open_ui("grow", "leishen_zeus")
	await wait(1.6)
	pg = ui.get("page")
	var bg: Button = pg.get("_btn_get")
	check("份数吃光：「去融合」（不是去启灵）", bg != null and bg.visible and bg.text == "去融合", bg.text if bg != null else "-")
	var l5b: Label = ui.call("counter_label", "s5") as Label
	check("顶栏：帝阶碎片 0 → 那一格收起来（凡 → 神五格照旧）", l5b == null or not l5b.is_visible_in_tree())
	await shot("apexgrow")
	bg.pressed.emit()
	await wait(1.6)
	var fp: Control = ui.get("page")
	check("点「去融合」→ 炼化页的融合台、停在神阶（神 ×%d → 帝）" % Defs.fuse_n(4), str(ui.call("tab_key")) == "forge" and str(fp.call("mode")) == "fuse" and int(fp.get("_tier")) == 4 and int(fp.call("_slot_n")) == Defs.fuse_n(4),
			"%s %s %s" % [str(ui.call("tab_key")), str(fp.call("mode")) if fp.has_method("mode") else "-", str(fp.get("_tier"))])
	await shot("apexgrow")


## 老 2D 图鉴（--codex2d）：帝阶没得到 → 「去融合」；得到了 → 正中的大卡
func _apex_codex() -> void:
	await open_ui("codex", "leishen_zeus")
	await wait(1.6)
	var pg: Control = ui.get("page")
	check("图鉴开在雷神宙斯", str(ui.call("tab_key")) == "codex" and str(pg.call("cur_id")) == "leishen_zeus", str(pg.call("cur_id")))
	if pg.get("_btn_eq") is Button:
		check("没得到的帝阶：按钮写「去融合」", str((pg.get("_btn_eq") as Button).text) == "去融合", str((pg.get("_btn_eq") as Button).text))
	await shot("apexcodex")
	Store.grant("leishen_zeus", 1, 0, false)
	await open_ui("codex", "leishen_zeus")
	await wait(1.8)
	await shot("apexcodex")


func _codex() -> void:
	await open_ui("codex", "hualong")
	await wait(0.22)
	await shot("codex")          # 进场发牌中
	await wait(1.2)
	var pg: Control = ui.get("page")
	check("图鉴页开出来、正中是化龙", str(ui.call("tab_key")) == "codex" and str(pg.call("cur_id")) == "hualong", str(pg.call("cur_id")))
	check("树暂停了", paused)
	# 2026-11-27 消耗品：正中卡画窗右下角「×N」、右栏标签行「灵丹 ×N」小牌，和存档的份数一致
	var n_hl := Store.cnt("hualong")
	var cc0: Control = pg.call("_cur_card")
	var ctag: Variant = pg.get("_cnt_tag")
	var ctext := str(((ctag as Control).get_meta("lab") as Label).text) if ctag != null else "(无)"
	check("份数：卡角 ×%d、右栏小牌 ×%d；本命 ×0 也不压暗、卡角「命」、按钮「本命」" % [n_hl, n_hl], cc0 != null and int(cc0.get("cnt")) == n_hl and ctext == "×%d" % n_hl
			and not bool(cc0.call("is_empty")) and bool(cc0.get("equipped")) and str((pg.get("_btn_eq") as Button).text) == "本命",
			"卡 %s，小牌 %s，按钮 %s" % [str(cc0.get("cnt")) if cc0 != null else "-", ctext, (pg.get("_btn_eq") as Button).text])
	await shot("codex")
	# 指针放到正中那张卡右上 → 倾斜
	var stage: Control = pg.get("_stage")
	var cc := stage.get_global_transform_with_canvas() * Vector2(float(pg.get("_cx")), float(pg.get("_cy")))
	await move(cc + Vector2(110, -150))
	await wait(0.5)
	await shot("codex")
	# 往左拖两张多
	await move(cc)
	await mouse(cc, true)
	for i in 12:
		await move(cc - Vector2(45.0 * float(i + 1), 0), true)
	await mouse(cc - Vector2(540, 0), false)
	await wait(0.18)
	await shot("codex")
	await wait(1.0)
	var after := str(pg.call("cur_id"))
	check("拖动换卡", after != "hualong", after)
	await shot("codex")
	# 方向键
	var i0 := int(pg.get("_index"))
	await key("ui_right")
	await wait(0.6)
	check("→ 键换下一张", int(pg.get("_index")) == i0 + 1, "%d → %d" % [i0, int(pg.get("_index"))])
	# 左栏点「元素」
	var rails: Array = pg.get("_rail_btns")
	(rails[3] as Button).pressed.emit()
	await wait(0.2)
	await shot("codex")
	await wait(1.0)
	check("筛选 元素", str(ui.get("filter")) == "elem" and Defs.type_of(str(pg.call("cur_id"))) == "elem", str(pg.call("cur_id")))
	await shot("codex")
	# 点侧卡 → 滑过去
	var stage_cc := stage.get_global_transform_with_canvas() * Vector2(float(pg.get("_cx")) + 250.0, float(pg.get("_cy")))
	var j0 := int(pg.get("_index"))
	await mouse(stage_cc, true)
	await mouse(stage_cc, false)
	await wait(0.9)
	check("点右侧卡滑过去", int(pg.get("_index")) == j0 + 1, "%d → %d" % [j0, int(pg.get("_index"))])
	await shot("codex")
	# 回全部、找九霄引雷（天阶全息）、点技能行
	(rails[0] as Button).pressed.emit()
	await wait(0.3)
	pg.call("goto", "jiuxiao_yinlei")
	await wait(1.1)
	var rows: Array = pg.get("_rows")
	(rows[1] as Button).pressed.emit()
	await wait(0.4)
	await shot("codex")
	# §十四 本命传承：回化龙，放弃本命 → 按钮「吃下」（×0 灰的，点了说怎么得）→ 给一份 → 点「吃下」= 花一份绑定（没有别的本命，不用确认）
	pg.call("goto", "hualong")
	await wait(1.0)
	Store.unequip()
	pg.call("refresh")
	await wait(0.2)
	check("放弃本命后按钮写「吃下」", str((pg.get("_btn_eq") as Button).text) == "吃下", str((pg.get("_btn_eq") as Button).text))
	(pg.get("_btn_eq") as Button).pressed.emit()
	await wait(0.3)
	check("×0 点「吃下」→ 提示没灵丹、没绑", Store.equipped() == "" and str((ui.get("_toast_lab") as Label).text).contains("灵丹"), str((ui.get("_toast_lab") as Label).text))
	Store.grant("hualong", 1, 0, false, 1)
	pg.call("refresh")
	await wait(0.2)
	(pg.get("_btn_eq") as Button).pressed.emit()
	await wait(0.12)
	await shot("codex")
	await wait(0.8)
	check("点「吃下」→ 化龙是本命、花了一份（×0）、按钮「本命」", Store.equipped() == "hualong" and Store.cnt("hualong") == 0 and str((pg.get("_btn_eq") as Button).text) == "本命"
			and not bool(ui.call("modal_open")))
	# 替换：白盒给离火葫芦（灵阶，已得 ×1）一份能用的 def，点「吃下」→ 先确认「将替换当前本命『化龙』」→ 确认 → 本命换成它、×0
	Defs._def_cache["lihuo_hulu"] = Defs.get_def("hualong")
	((Store.data()["owned"] as Dictionary)["lihuo_hulu"] as Dictionary)["cnt"] = 1
	pg.call("goto", "lihuo_hulu")
	await wait(1.0)
	(pg.get("_btn_eq") as Button).pressed.emit()
	await wait(0.4)
	check("别的传承点「吃下」→ 先确认替换、没扣", bool(ui.call("modal_open")) and _modal_text().contains(Defs.BIND_HINT) and _modal_text().contains("化龙") and Store.cnt("lihuo_hulu") == 1
			and Store.equipped() == "hualong", _modal_text())
	await shot("codex")
	ui.call("press_confirm")
	await wait(0.8)
	check("确认 → 本命换成离火葫芦、花一份", Store.equipped() == "lihuo_hulu" and Store.cnt("lihuo_hulu") == 0 and str((pg.get("_btn_eq") as Button).text) == "本命")
	await shot("codex")
	Store.grant("hualong", 1, 0, false, 1)
	Store.bind("hualong", true)
	Defs._def_cache.erase("lihuo_hulu")
	pg.call("goto", "hualong")
	await wait(1.0)
	pg.call("refresh")
	var ccp := stage.get_global_transform_with_canvas() * Vector2(float(pg.get("_cx")), float(pg.get("_cy")))
	await mouse(ccp, true)
	await mouse(ccp, false)
	await wait(0.3)
	await shot("codex")
	await wait(0.8)
	pg.call("goto", "danfeng_huanyang")
	await wait(1.0)
	check("没得的神阶：右下是「去启灵」、左下是「合成 有/要」", str((pg.get("_btn_eq") as Button).text) == "去启灵" and str((pg.get("_btn_grow") as Button).text).begins_with("合成"),
			"%s / %s" % [(pg.get("_btn_eq") as Button).text, (pg.get("_btn_grow") as Button).text])
	await shot("codex")
	# 养成按钮 → 养成页
	pg.call("goto", "hualong")
	await wait(0.8)
	# §十四：本命化龙 ×0 → 不压暗（能力已绑定）、小牌 ×0 发灰、桌面技能行底下写「本命传承 · 化龙不限次数」；
	# 放弃本命再看 ×0 → 卡略暗（吃不了）、桌面写「没有灵丹 · …」
	var n_keep := Store.cnt("hualong")
	((Store.data()["owned"] as Dictionary)["hualong"] as Dictionary)["cnt"] = 0
	pg.call("refresh")
	await wait(0.5)
	var cz: Control = pg.call("_cur_card")
	var ztag: Variant = pg.get("_cnt_tag")
	var dtext := str((pg.get("_desc") as Label).text)
	var touch_ui := bool(ui.get("touch"))
	check("本命 ×0：卡不压暗、卡角 ×0、小牌发灰、熟练照常" + ("" if touch_ui else "、技能行底下写「本命传承」"),
			cz != null and not bool(cz.call("is_empty")) and int(cz.get("cnt")) == 0 and ztag != null and bool((ztag as Control).get_meta("empty", false))
			and Store.lv("hualong") > 1 and (touch_ui or dtext.contains("本命")), "卡 %s，desc「%s」" % [str(cz.get("cnt")) if cz != null else "-", dtext])
	await shot("codex")
	Store.unequip()
	pg.call("refresh")
	await wait(0.4)
	var dtext2 := str((pg.get("_desc") as Label).text)
	check("不是本命的 ×0：卡略暗" + ("" if touch_ui else "、写「没有灵丹」"), bool(cz.call("is_empty")) and (touch_ui or dtext2.contains("没有灵丹")), dtext2)
	await shot("codex")
	Store.data()["bound"] = "hualong"
	((Store.data()["owned"] as Dictionary)["hualong"] as Dictionary)["cnt"] = n_keep
	pg.call("refresh")
	await wait(0.3)
	(pg.get("_btn_grow") as Button).pressed.emit()
	await wait(1.2)
	check("养成按钮开养成页", str(ui.call("tab_key")) == "grow")
	await shot("codex")


func _grow() -> void:
	await open_ui("grow", "hualong")
	await wait(1.6)
	var pg: Control = ui.get("page")
	check("养成页开出来、是化龙", str(ui.call("tab_key")) == "grow" and str(pg.get("_id")) == "hualong")
	await shot("grow")
	var aw0 := Store.aw("hualong")
	var sh0 := Store.shards(4)
	var cic: TextureRect = pg.get("_cost_ic")
	check("养成页按钮右边写「神阶碎片 有/要」（%d/%d）、图标是神阶碎片" % [sh0, int(Defs.SYNTH_COST[4])], str((pg.get("_cost_lab") as Label).text) == "%d/%d" % [sh0, int(Defs.SYNTH_COST[4])]
			and cic.texture != null and cic.texture.resource_path.ends_with("shard_4.png"), str((pg.get("_cost_lab") as Label).text))
	(pg.get("_btn") as Button).pressed.emit()
	await wait(0.5)
	await shot("grow")
	await wait(1.2)
	check("碎片合成一份 → 觉醒 +1、神阶碎片少 %d" % int(Defs.SYNTH_COST[4]), Store.aw("hualong") == aw0 + 1 and Store.shards(4) == sh0 - int(Defs.SYNTH_COST[4]),
			"觉醒 %d → %d，神阶碎片 %d → %d" % [aw0, Store.aw("hualong"), sh0, Store.shards(4)])
	var top_ok := true
	var top_s: Array = []
	var top_seen := {}
	for t in 5:
		var tl: Label = ui.call("counter_label", "s%d" % t) as Label
		top_ok = top_ok and tl != null and tl.text == str(Store.shards(t)) and not top_seen.has(tl) and tl.is_visible_in_tree()
		if tl != null:
			top_seen[tl] = true
			top_s.append(tl.text)
	check("顶栏五阶碎片各一个数、数对得上", top_ok, " / ".join(top_s))
	await shot("grow")
	# 换到没得的九霄引雷旁边那张（天阶，没得）→ 碎片不够 → 按钮灰
	pg.call("goto", "zhumian_xiangmo")
	await wait(0.9)
	var sh3 := Store.shard_arr()
	(pg.get("_btn") as Button).pressed.emit()
	await wait(0.3)
	check("天阶碎片不够（要 %d）：按钮照样能点，点了不扣、提示碎片哪里掉" % int(Defs.SYNTH_COST[3]), Store.shard_arr() == sh3 and not Store.is_owned("zhumian_xiangmo") and bool((ui.get("_toast") as Control).visible)
			and str((ui.get("_toast_lab") as Label).text).contains("掉"), str((ui.get("_toast_lab") as Label).text))
	await shot("grow")
	# 剩下的碎片够合成一份没得的玄阶 → 得到（剪影翻成真身）
	pg.call("goto", "baigu_liekongzhao")
	await wait(0.8)
	(pg.get("_btn") as Button).pressed.emit()
	await wait(0.62)
	await shot("grow")
	await wait(1.3)
	check("合成没得的玄阶 → 得到", Store.is_owned("baigu_liekongzhao"))
	await shot("grow")
	# 左右键
	var id0 := str(pg.get("_id"))
	await key("ui_left")
	await wait(0.8)
	check("← 键换一枚", str(pg.get("_id")) != id0, "%s → %s" % [id0, str(pg.get("_id"))])
	# 份数小牌跟存档；§十四：本命化龙 ×0 → 小牌发灰，但卡不压暗、不出「去启灵」（能力已绑定）；
	# 放弃本命以后 ×0 → 卡略暗、伤害那栏右边「去启灵」→ 点了去启灵页
	pg.call("goto", "hualong")
	await wait(0.8)
	var gtag: Control = pg.get("_cnt_tag")
	check("养成页：名字旁「灵丹 ×%d」" % Store.cnt("hualong"), gtag.visible and str((gtag.get_meta("lab") as Label).text) == "×%d" % Store.cnt("hualong")
			and not (pg.get("_btn_get") as Button).visible, str((gtag.get_meta("lab") as Label).text))
	((Store.data()["owned"] as Dictionary)["hualong"] as Dictionary)["cnt"] = 0
	pg.call("refresh")
	await wait(0.7)
	var gcard: Control = pg.get("_card")
	var gget: Button = pg.get("_btn_get")
	check("本命 ×0：小牌 ×0 发灰、卡不压暗、没有「去启灵」", bool(gtag.get_meta("empty", false)) and str((gtag.get_meta("lab") as Label).text) == "×0"
			and not bool(gcard.call("is_empty")) and not gget.visible and Store.lv("hualong") > 1,
			"小牌 %s，按钮 %s" % [str((gtag.get_meta("lab") as Label).text), gget.visible])
	await shot("grow")
	Store.unequip()
	pg.call("refresh")
	await wait(0.7)
	check("放弃本命后 ×0：卡略暗、「去启灵」出来", bool(gcard.call("is_empty")) and gget.visible, str(gget.visible))
	await shot("grow")
	gget.pressed.emit()
	await wait(1.0)
	check("点「去启灵」→ 启灵页", str(ui.call("tab_key")) == "draw")
	await shot("grow")
	Store.data()["bound"] = "hualong"
	((Store.data()["owned"] as Dictionary)["hualong"] as Dictionary)["cnt"] = 3


# ====================================================================
# 启灵 / 炼化演出（ui2）：一路每 ~0.1 秒截一帧（_shots/preview/inh_ui_<case><tag>_<n>.jpg），
# 拼图：python -I _tasks/inherit/sheet.py <case><tag>
#   drawidle  启灵台：点槽放一抽 / 点古魂加持 / 一键放入（材料飞进槽）/ 概率公示 / 清空
#   draw1     单抽，神阶（神阶保底摆到第 80 抽，结果必是神阶）
#   draw1t0..draw1t3  单抽，指定品阶（按种子找）
#   draw1b    单抽 + 放一个古魂（天灵加持）：卷轴那格 / 卡背 / 卡面右上角的紫火章，结果底下「天灵加持」（fix2）
#   draw10    十连（按种子找一组有神阶、有天阶的），逐张翻
#   draw10s   十连，翻到一半点一下跳过
#   drawfuse  2026-11-27 丹炉：一键放入 → 材料一颗颗掉进炉里（密拍）→ 启灵 = 炉里合成（漩涡液光 + 火柱 + 光团升起，密拍）→ 直接看结果
#   draw1g    单抽，按种子出一张神阶（不靠保底）：神阶「中大奖」（跑马灯 / 金钱雨 / 「神品降世」/ 卡框火星 / 流光）
#             2026-11-27 起所有启灵档都查「翻开之前看不出是哪枚」（identity_leak：卷轴 / 老虎机格子、卡背都不印灵丹）、神阶档查中大奖演了几次
#   draw10t   十连：有天阶、没有神阶（天阶原地翻，不挑出来）；draw10g 十连：两张以上神阶（神阶那几列一列接一列最后停、挑出来翻）
#             2026-11-27 十连重做：老虎机 10 列（reel_count）、演出时整块居中、翻完才滑到左边 + 右栏出来（panel_shown）、只有神阶挑出来（picked）、帧时间记一笔
#   synth / synthaw / fuse / decomp   炼化：碎片合成（没得的神阶 / 觉醒）、五合一融合、分解
#   decompall 全部分解（凡阶 ×3：发出三张、一波卡片消融）；炼化几档都查「没有闪电裂纹」、消融 / 旋进来的火星 / 柔光绽开、数量牌一格格跳（_fx_probe）
#   keep      §十四：本命那枚不再留一份——全部分解全分（确认框提一句「本命的能力不受影响」）、本命还在；天 / 神阶「分解 ×1」先确认；
#             融合里本命那枚也能用（一键放入放到最后、不弹确认）
# ====================================================================


## 一直截到 cond 为真再多截 tail 秒（或超时）；every = 隔几秒一帧
func film(tag: String, max_sec: float, cond: Callable, every := 0.1, tail := 1.2) -> void:
	var t0 := Time.get_ticks_msec()
	var done_at := -1
	while true:
		await shot(tag)
		var el := float(Time.get_ticks_msec() - t0) * 0.001
		if done_at < 0 and bool(cond.call()):
			done_at = Time.get_ticks_msec()
		if done_at >= 0 and float(Time.get_ticks_msec() - done_at) * 0.001 >= tail:
			break
		if el > max_sec:
			say("film %s 超时 %.1f 秒" % [tag, el])
			break
		await wait(every)


## 找一个让下一抽（不加持、不是首抽、保底计数归零）出 t 阶（want_id 不空：还得正好是这一枚）的种子
func _seed_for_tier(t: int, want_id := "") -> int:
	var h := Store.data()
	h["draws"] = 5
	(h["pity"] as Dictionary)["since_hi"] = 0
	(h["pity"] as Dictionary)["since_top"] = 0
	var p: Array = Store._dist(false, 1, 1, false, 0)["p"]
	for s in range(1, 3000):
		var r := RandomNumberGenerator.new()
		r.seed = s
		var x := r.randf() * 100.0
		var acc := 0.0
		var got := -1
		for k in p.size():
			if float(p[k]) <= 0.0:
				continue
			acc += float(p[k])
			if x < acc:
				got = k
				break
		if got == t:
			if want_id == "":
				return s
			var pool := Defs.ids_by_tier(t)
			if str(pool[r.randi_range(0, pool.size() - 1)]) == want_id:
				return s
	return 1


## 找一个十连里既有神阶又有天阶、结果也五花八门的种子（试抽完把存档原样摆回去）。
## want = "t"：有天阶、没有神阶；"gg"：两张以上神阶
func _seed_ten(boost: int, want := "") -> int:
	Store.autosave = false
	var h := Store.data()
	h["draws"] = 7
	var bak := h.duplicate(true)
	var pick := 1
	for s in range(1, 3000):
		Store.seed_rng(s)
		var res := Store.draw(10, boost)
		h.clear()
		h.merge(bak.duplicate(true))
		var tiers := {}
		var outs := {}
		var n_top := 0
		for r: Dictionary in res:
			tiers[int(r["tier"])] = true
			outs[str(r["outcome"])] = true
			n_top += 1 if int(r["tier"]) >= 4 else 0
		var ok := tiers.has(4) and tiers.has(3) and outs.size() >= 2
		if want == "t":
			ok = tiers.has(3) and not tiers.has(4)
		elif want == "gg":
			ok = n_top >= 2
		if ok:
			pick = s
			break
	Store.autosave = true
	return pick


## 启灵页（3D 星界，第二轮：只有单抽 / 十连两颗按钮、单独的入口、收速时吊胃口、不碎屏）。档：
##   drawidle  待机界面只有那几样、概率公示、材料不够时十连发灰     drawlock  历练中不能启灵
##   drawsolo  单开（主城「启灵」入口）：点关闭 = 整个界面关掉        drawfrom  从图鉴里进：没有顶栏 / 页签，关掉回图鉴
##   draw1（神阶保底）/ draw1t0..3 / draw1aw / draw1sp / draw1b（古魂自动用上）/ draw1g / draw1ff / drawesc
##   draw1miss（玄阶 + 差点出金）/ draw1flip（神阶，先装没出）/ draw1mf（神阶，金露一截又转回去、最后还是翻过去）
##   draw10 / draw10s / draw10ff / draw10t / draw10g / draw10miss（十连没神阶，最好的那张差点出金）
##   drawagain 结果页上真点「启灵一次」= 直接再来
func _draw_case(p: String) -> void:
	if p == "drawsolo":
		if is_instance_valid(ui):
			ui.queue_free()
			await process_frame
		ui = (load(UI) as GDScript).call("open_draw", layer, true)
		for _i in 80:
			if bool(ui.get("_bg_ready")):
				break
			await wait(0.1)
	elif p == "drawfrom":
		await open_ui("codex", "hualong")
		await wait(0.8)
		ui.call("open_page", "draw")
	else:
		await open_ui("draw", "hualong")
	if p == "drawidle":
		# 2026-12-03：星界没搭完时整屏盖载入页（load_veil.gd），按钮先不出；搭完了撤掉、按钮升上来
		var pg0: Control = ui.get("page")
		var lv: Variant = pg0.get("_loading")
		check("刚开启灵页：先盖着载入页、按钮还没出", lv != null and is_instance_valid(lv) and not (pg0.get("_ui") as Control).visible)
		await shot(p)
	await wait(1.4)
	# 2026-12-14：载入页换成斜条扫入 → 菱形窗打开（load_veil.gd），最短也要 1.44 秒（原来 0.82）；机器忙的时候（别的会话也在跑隐藏窗口）帧很长，
	# 固定等几秒不准——改成等到它真撤掉（最多 40 秒），再多等一拍让按钮升上来
	var tv0 := Time.get_ticks_msec()
	while p == "drawidle" and is_instance_valid((ui.get("page") as Control).get("_loading")) and Time.get_ticks_msec() - tv0 < 40000:
		await process_frame
	await wait(0.8)
	var pg: Control = ui.get("page")
	if p == "drawidle":
		check("星界搭好后载入页撤掉了", not is_instance_valid(pg.get("_loading")))
	var stg: Object = pg.get("_scene")
	check("启灵页开出来（%s）：3D 星界" % p, str(ui.call("tab_key")) == "draw" and str(pg.call("state")) == "idle" and stg != null and stg.has_method("cam_shot"))
	var bar: Control = ui.get("_bar")
	var tabs: Control = ui.get("_tabbar")
	check("%s：启灵页没有顶栏 / 页签（自己管整屏），页签里也没有「启灵」了" % p, not bar.visible and not tabs.visible and (ui.get("_tabs") as Array).size() == 2)      # 2026-11-30 第三轮：图鉴也单开了，页签只剩 养成 / 炼化
	check("%s：远处那根通天光柱拿掉了、碎屏也没有了" % p, stg.get("_far_mat") == null and not stg.has_method("shatter_at"))
	await shot(p)
	var b1: Button = pg.call("btn", 1)
	var b10: Button = pg.call("btn", 10)
	var bclose: Button = pg.get("_btn_close")
	var us0: Vector2 = pg.get("_us")
	if p == "drawidle":
		var btns: Array = (pg.get("_ui") as Control).find_children("*", "Button", true, false)
		check("待机界面只有四颗按钮：启灵一次 / 启灵十次 / 概率 / 关闭", btns.size() == 4 and b1.is_visible_in_tree() and b10.is_visible_in_tree(), "%d 颗" % btns.size())
		check("没有材料槽 / 一键放入了", pg.get("_slots") == null and not pg.has_method("fill"))
		check("两颗启灵按钮在画面底下、分在正中两边", b1.position.x + b1.size.x < us0.x * 0.5 and b10.position.x > us0.x * 0.5 and b1.position.y > us0.y * 0.7
				and b10.position.y + b10.size.y < us0.y, "一次 %s 十次 %s 画面 %s" % [str(b1.position), str(b10.position), str(us0)])
		if bool(ui.get("touch")):
			check("手机上按钮 ≥ 88 高", b1.size.y >= 88.0 and b10.size.y >= 88.0 and bclose.size.y >= 88.0, "%s %s" % [str(b1.size), str(bclose.size)])
		check("材料够十连：两颗都亮着", not bool(b1.get_meta("off", false)) and not bool(b10.get_meta("off", false)))
		pg.call("_open_odds")
		await wait(0.5)
		await shot(p)
		check("概率公示弹出来", is_instance_valid(pg.get("_pop")))
		(pg.get("_pop") as Control).queue_free()
		await wait(0.2)
		(Store.data()["mats"] as Dictionary)["lingjing"] = int(Defs.DRAW_COST["lingjing"]) * 3
		pg.call("refresh")
		await wait(0.3)
		check("材料只够三次：十连那颗发灰、单抽还亮", bool(b10.get_meta("off", false)) and not bool(b1.get_meta("off", false)))
		var lj := Store.mat("lingjing")
		pg.call("go", 10)
		await wait(0.6)
		check("材料不够点十连：不扣材料、还在待机", Store.mat("lingjing") == lj and str(pg.call("state")) == "idle")
		await shot(p)
		return
	if p == "drawlock":
		Profile.data()["live"] = {}
		pg.call("refresh")
		await wait(0.3)
		var lj2 := Store.mat("lingjing")
		pg.call("go", 1)
		await wait(0.6)
		await shot(p)
		check("历练中不能启灵（材料没动、还在待机）、按钮发灰", Store.mat("lingjing") == lj2 and str(pg.call("state")) == "idle" and bool(b1.get_meta("off", false)))
		Profile.data().erase("live")
		pg.call("refresh")
		return
	if p == "drawsolo" or p == "drawfrom":
		# 真点右上角那颗关闭
		var cp: Vector2 = bclose.get_global_transform_with_canvas() * (bclose.size * 0.5)
		for down: bool in [true, false]:
			var mb0 := InputEventMouseButton.new()
			mb0.device = TEST_DEV
			mb0.button_index = MOUSE_BUTTON_LEFT
			mb0.pressed = down
			mb0.position = cp
			mb0.global_position = cp
			bclose.get_viewport().push_input(mb0, true)
			await process_frame
		await wait(0.9)
		if p == "drawsolo":
			check("单开的启灵页点关闭 = 整个界面关掉、暂停解除", (not is_instance_valid(ui) or ui.is_queued_for_deletion()) and not paused)
			ui = null
		else:
			check("从图鉴进的启灵页点关闭 = 回图鉴，返回钮回来了（图鉴没有页签）", is_instance_valid(ui) and str(ui.call("tab_key")) == "codex" and bar.visible and not tabs.visible, str(ui.call("tab_key")))
			await shot(p)
		return
	var ten := p.begins_with("draw10")
	var n := 10 if ten else 1
	var mats: Dictionary = Store.data()["mats"]
	var force := ""
	var sd := 3
	if not ten and p != "draw1b":
		mats["guhun"] = 0          # 古魂会自动用上（那一抽不出凡阶，按品阶找的种子就不准了）
	if p == "draw1":
		Store.data()["draws"] = 9
		(Store.data()["pity"] as Dictionary)["since_top"] = Defs.PITY_TOP - 1
	elif p.begins_with("draw1t"):
		sd = _seed_for_tier(int(p.substr(6)))
	elif p == "draw1aw":
		sd = _seed_for_tier(4, "hualong")       # 已有化龙 → 觉醒下一个
	elif p == "draw1sp":
		sd = _seed_for_tier(1, "lihuo_hulu")    # 离火葫芦已觉醒 4/4 → +1 份
	elif p == "draw1g":
		sd = _seed_for_tier(4)
	elif p == "draw1miss":
		sd = _seed_for_tier(2)
		force = "miss"
	elif p == "draw1flip":
		sd = _seed_for_tier(4)
		force = "flip"
	elif p == "draw1mf":
		sd = _seed_for_tier(4)
		force = "miss_flip"
	elif p == "draw1b":
		mats["guhun"] = 1
		Store.data()["draws"] = 5      # 不是首抽（首抽必出天阶以上、古魂用不上会退回来）
		pg.call("refresh")
	if ten:
		sd = _seed_ten(mini(Store.mat("guhun"), 10), "t" if (p == "draw10t" or p == "draw10miss") else ("gg" if p == "draw10g" else ""))
		if p == "draw10miss":
			force = "miss"
	if p in ["draw1t0", "draw1t1", "draw1t2", "draw1t3", "draw1sp", "draw1aw", "draw1g", "draw10t"]:
		force = "none"             # 这几档只看老老实实停的（加戏的另有档；别的档随它抽）
	pg.set("force_tease", force)
	say("%s 种子 %d，加戏 %s" % [p, sd, force if force != "" else "随机"])
	var lj0 := Store.mat("lingjing")
	Store.seed_rng(sd)
	pg.call("go", n)
	var skipped := [false]
	var t_go := Time.get_ticks_msec()
	var t_res := [0]
	var mon := {"ui": 0.0, "n": 0, "ft_max": 0.0, "ft_sum": 0.0, "dc_max": 0, "phases": {}, "omen": 0.0, "god_cam": false, "lean": false, "bulge": 0.0, "waves": 0, "dts": [], "wind": 0, "bq2": false, "juice": 0.0, "follow": 0, "lead_n": 0, "lead_in": 0, "lead_px": 0.0, "launch": 0, "cam_step": 0.0, "cam_prev": null}
	var last_us := [Time.get_ticks_usec()]
	var probe := func() -> void:
		var now_us := Time.get_ticks_usec()
		var dt_ms := float(now_us - last_us[0]) * 0.001
		last_us[0] = now_us
		if str(pg.call("state")) != "busy":
			return
		(mon["dts"] as Array).append(dt_ms)
		var ph := str(pg.get("_phase"))
		(mon["phases"] as Dictionary)[ph] = true
		var ft := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
		mon["n"] = int(mon["n"]) + 1
		mon["ft_max"] = maxf(float(mon["ft_max"]), ft)
		mon["ft_sum"] = float(mon["ft_sum"]) + ft
		mon["dc_max"] = maxi(int(mon["dc_max"]), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		mon["omen"] = maxf(float(mon["omen"]), float((stg.get("_sk") as Dictionary)["omen_k"]))
		mon["bulge"] = maxf(float(mon["bulge"]), float(stg.get("_bulge")))
		mon["waves"] = maxi(int(mon["waves"]), (stg.get("_waves") as Array).size())
		if ph == "reel" or ph == "flip":
			mon["ui"] = maxf(float(mon["ui"]), float(pg.call("ui_alpha")))
		if str(stg.get("_shot")) == "god":
			mon["god_cam"] = true
		if str(stg.get("_shot")) == "lean":
			mon["lean"] = true
		# 第三轮：跟拍长镜头——领头那张卡飞着的时候一直在画面里、有看得清的大小；镜头每帧挪得不大（没有跳切）
		if str(stg.get("_shot")) == "follow":
			mon["follow"] = int(mon["follow"]) + 1
			var cur: Array = stg.get("_cur")
			if mon["cam_prev"] != null and dt_ms < 60.0:
				var pv: Array = mon["cam_prev"]
				var da := rad_to_deg(((cur[1] as Vector3) - (cur[0] as Vector3)).normalized().angle_to(((pv[1] as Vector3) - (pv[0] as Vector3)).normalized()))
				var stp := da / maxf(dt_ms, 4.0) * 16.7
				if stp > float(mon["cam_step"]):
					mon["cam_step"] = stp
					mon["cam_at"] = "第 %d 帧 u=%.2f dt=%.1fms 转 %.2f°" % [int(mon["follow"]), float((stg.get("_fl") as Dictionary).get("t", 0.0)) / float((stg.get("_fl") as Dictionary).get("dur", 1.0)), dt_ms, da]
			mon["cam_prev"] = cur.duplicate()
			var sl0: Object = (stg.get("_slots") as Array)[0]
			if str(sl0.get("mode")) == "fall":
				mon["lead_n"] = int(mon["lead_n"]) + 1
				var q: PackedVector2Array = stg.call("card_quad", 0)
				var cq := (q[0] + q[1] + q[2] + q[3]) * 0.25
				var us1: Vector2 = pg.get("_us")
				if Rect2(us1 * 0.03, us1 * 0.94).has_point(cq):
					mon["lead_in"] = int(mon["lead_in"]) + 1
				if bool(sl0.get("launched")):
					mon["lead_px"] = maxf(float(mon["lead_px"]), 0.0) if int(mon["launch"]) == 0 else minf(float(mon["lead_px"]), q[0].distance_to(q[3]))
					if int(mon["launch"]) == 0:
						mon["lead_px"] = q[0].distance_to(q[3])
					mon["launch"] = int(mon["launch"]) + 1
		var wn := 0
		for sl: Object in (stg.get("_slots") as Array):
			if str(sl.get("mode")) == "wind":
				wn += 1
				if (sl.get("bq2") as Node3D).visible and not (sl.get("fq") as Node3D).visible:
					mon["bq2"] = true
			mon["juice"] = maxf(float(mon["juice"]), absf(float(sl.get("js"))))
		mon["wind"] = maxi(int(mon["wind"]), wn)
	process_frame.connect(probe)
	await film(p, 150.0, func() -> bool:      # 2026-12-01：90 → 150（演出长了一秒多；机器同时跑着别的窗口时十连连截图 90 秒演不完）
		if p == "draw10s" and not skipped[0] and bool(pg.get("_flipping")) and (pg.get("_done") as Dictionary).size() >= 2:
			skipped[0] = true
			pg.call("tap_skip")
		# 点两下 = 直接看结果（卡落下来以后点）；drawesc = 卡还在变形态时按 Esc（应当直接看结果、页不关）
		if (p == "draw1ff" or p == "draw10ff") and not skipped[0] and str(pg.get("_phase")) == "reel":
			skipped[0] = true
			pg.call("tap_skip")
			pg.call("tap_skip")
		if p == "drawesc" and not skipped[0] and str(pg.get("_phase")) == "reel":
			skipped[0] = true
			var ev := InputEventAction.new()
			ev.device = TEST_DEV
			ev.action = "ui_cancel"
			ev.pressed = true
			Input.parse_input_event(ev)
		if t_res[0] == 0 and str(pg.call("state")) == "result":
			t_res[0] = Time.get_ticks_msec()
		return str(pg.call("state")) == "result", 0.06, 2.4)
	process_frame.disconnect(probe)
	var nfr := maxi(int(mon["n"]), 1)
	var dts: Array = mon["dts"]
	dts.sort()
	if dts.size() > 10:
		say("%s 帧间隔：中位 %.1f / 95%% %.1f / 最长 %.1f 毫秒（%d 帧；带 --noshot 才准）" % [p, float(dts[dts.size() / 2]), float(dts[int(dts.size() * 0.95)]), float(dts[dts.size() - 1]), dts.size()])
	say("%s 整段演出 %.1f 秒（截图拖慢）：%d 帧，处理时间 平均 %.2f / 最大 %.2f 毫秒，一帧最多画 %d 次（中大奖 %d 次，各段 %s）" % [p, float(t_res[0] - t_go) * 0.001, int(mon["n"]),
			float(mon["ft_sum"]) / float(nfr), float(mon["ft_max"]), int(mon["dc_max"]), int(pg.call("jackpots")), str((mon["phases"] as Dictionary).keys())])
	check("%s：演出时界面（按钮 / 材料数）整个收起来" % p, float(mon["ui"]) <= 0.05 and int(mon["n"]) > 0, "最亮 %.2f（%d 帧）" % [float(mon["ui"]), int(mon["n"])])
	var jp: Object = pg.get("_jp")
	check("%s：中大奖里没有跑马灯 / 金钱雨（用户否了）" % p, jp != null and not jp.has_method("marquee") and not jp.has_method("coins") and jp.get("_coins") == null)
	var quick := p == "draw1ff" or p == "draw10ff" or p == "drawesc"
	var tz: Array = pg.call("teases")
	var tlog: Array = pg.call("tease_log")
	say("%s 加的戏 %s，走过 %s" % [p, str(tz), str(tlog)])
	if not quick:
		var phs: Dictionary = mon["phases"]
		check("%s：祭献 → 异象 → 降世 → 定 四段都演了，天上起过异象" % p, phs.has("charge") and phs.has("omen") and phs.has("reel") and phs.has("flip") and float(mon["omen"]) > 0.5,
				"%s，异象最大 %.2f" % [str(phs.keys()), float(mon["omen"])])
		check("%s：%d 张卡都从天上落下来、悬着变过形态" % [p, n], int(pg.call("reel_count")) == n, "同时最多 %d 张" % int(pg.call("reel_count")))
		if not (p in ["draw1ff", "draw10ff", "drawesc"]):
			var ln := maxi(int(mon["lead_n"]), 1)
			check("%s：卡出天门有跟拍长镜头（领头那张飞着时一直在画面里、不小于 %d 像素高、镜头没有跳切），演完落在结果机位" % [p, 30],
					int(mon["follow"]) >= 20 and float(mon["lead_in"]) / float(ln) >= 0.92 and float(mon["lead_px"]) >= 30.0 and      # 2026-12-01：40 → 30。卡改成从很远的地方按真实远近飞过来（不再按距离画大），天门那么远时就是小小的一张
			 float(mon["cam_step"]) <= 12.0 and str(stg.get("_shot")) != "follow",
					"跟拍 %d 帧，领头在画面里 %d / %d 帧，冲出来以后最小 %.0f 像素高，镜头一帧最多转 %.1f°（按 60 帧折算；%s），现在的镜头 %s" % [int(mon["follow"]), int(mon["lead_in"]), int(mon["lead_n"]), float(mon["lead_px"]), float(mon["cam_step"]), str(mon.get("cam_at", "")), str(stg.get("_shot"))])
		if p != "draw10s":
			check("%s：收速时两面都是卡背（正面的卡面藏着）、停稳 / 揭晓时卡弹过" % p, bool(mon["bq2"]) and int(mon["wind"]) >= 1 and float(mon["juice"]) > 0.03,
					"同时收速最多 %d 张，弹 %.3f" % [int(mon["wind"]), float(mon["juice"])])
	if p == "drawesc":
		check("演出里按 Esc：页没关、直接到结果", is_instance_valid(ui) and not ui.is_queued_for_deletion() and str(pg.call("state")) == "result")
	if quick:
		say("%s：从启灵到结果 %.1f 秒（截图拖慢）" % [p, float(t_res[0] - t_go) * 0.001])
	var res: Array = pg.get("_results")
	check("%s 演完到结果" % p, str(pg.call("state")) == "result" and res.size() == n, "state %s，%d 张" % [pg.call("state"), res.size()])
	check("%s 材料扣了" % p, Store.mat("lingjing") == lj0 - int(Defs.DRAW_COST["lingjing"]) * n, "灵晶 %d → %d" % [lj0, Store.mat("lingjing")])
	var desc: Array = []
	for r: Dictionary in res:
		desc.append("%s(%s,%s)" % [Defs.name_of(str(r["id"])), Defs.tier_name(int(r["tier"])), str(r["outcome"])])
	say("%s 结果：%s" % [p, " ".join(desc)])
	# 加的戏：指定了哪种就得演哪种、每一步都走到
	var want_log := {"draw1miss": ["peek", "peak", "back"], "draw10miss": ["peek", "peak", "back"], "draw1flip": ["rest", "creep", "edge", "tip", "land"],
			"draw1mf": ["peek", "peak", "back", "rest", "creep", "edge", "tip", "land"]}
	if want_log.has(p):
		var at := 0
		for st0: String in tlog:
			if at < (want_log[p] as Array).size() and st0 == str((want_log[p] as Array)[at]):
				at += 1
		check("%s：加的戏每一步都按顺序走到（%s）" % [p, "→".join(want_log[p])], at == (want_log[p] as Array).size() and tz.size() == 1, "走过 %s，加戏 %s" % [str(tlog), str(tz)])
		check("%s：有戏的那张镜头凑过去看了" % p, bool(mon["lean"]))
		if p == "draw1miss":
			check("draw1miss：差点出金，结果还是玄阶（演法不改结果）", int(res[0]["tier"]) == 2 and int(pg.call("jackpots")) == 0)
		elif p == "draw10miss":
			var tj := int((tz[0] as Array)[0])
			check("draw10miss：加戏的是这次最好的那张（没出神阶）", int(res[tj]["tier"]) < 4 and int(res[tj]["tier"]) == int(res[int(pg.call("_best", res))]["tier"]))
		else:
			check("%s：先装没出，结果是神阶" % p, int(res[0]["tier"]) == 4 and int(pg.call("jackpots")) == 1)
	elif str(pg.get("force_tease")) == "none" and not quick:
		check("%s：不加戏的档没加戏" % p, tz.is_empty() and tlog.is_empty(), str(tlog))
	await wait(1.2)
	# 3D 卡：张数对、都静置、正面就是结果那一枚；都在画面里、互相不压
	var slots3: Array = stg.get("_slots")
	var bad_card: Array = []
	var rects: Array = []
	for j in res.size():
		if j >= slots3.size():
			bad_card.append("第 %d 张没有" % j)
			continue
		var face: Control = (slots3[j] as Object).get("face")
		if str(stg.call("card_mode", j)) != "rest":
			bad_card.append("第 %d 张还在 %s" % [j, str(stg.call("card_mode", j))])
		if str(face.get("id")) != str(res[j]["id"]) or bool(face.call("is_back")):
			bad_card.append("第 %d 张卡面是 %s（该是 %s）" % [j, str(face.get("id")), str(res[j]["id"])])
		# 2026-12-02：揭晓后正面是立体卡 c3（card3d.gd）顶替 fq；带 --card2d 时还是 fq
		var c3v: Variant = (slots3[j] as Object).get("c3")
		var front_ok: bool = (c3v as Node3D).visible and str((c3v as Object).get("id")) == str(res[j]["id"]) if c3v != null else ((slots3[j] as Object).get("fq") as Node3D).visible
		if not front_ok or ((slots3[j] as Object).get("bq2") as Node3D).visible:
			bad_card.append("第 %d 张正面没换回卡面" % j)
		if int(((slots3[j] as Object).get("side") as Array)[0]) != int(res[j]["tier"]):
			bad_card.append("第 %d 张卡背的颜色不是它的品阶" % j)
		var rc: Rect2 = stg.call("card_rect", j)
		rects.append(rc)
		if not Rect2(Vector2.ZERO, us0).encloses(rc):
			bad_card.append("第 %d 张出画了 %s" % [j, str(rc)])
	for a in rects.size():
		for b in range(a + 1, rects.size()):
			if (rects[a] as Rect2).grow(-3.0).intersects((rects[b] as Rect2).grow(-3.0)):
				bad_card.append("第 %d、%d 张压在一起" % [a, b])
	check("%s：%d 张 3D 卡都翻开静置、卡面是结果那一枚、都在画面里互不遮挡" % [p, res.size()], bad_card.is_empty() and slots3.size() == res.size(), str(bad_card))
	if not rects.is_empty():
		say("%s：结果画面里一张卡 %.0f × %.0f 像素（界面坐标），画面 %s" % [p, (rects[0] as Rect2).size.x, (rects[0] as Rect2).size.y, str(us0)])
	var n_god := 0
	var n_hi := 0
	for r: Dictionary in res:
		n_god += 1 if int(r["tier"]) >= 4 else 0
		n_hi += 1 if int(r["tier"]) == 3 else 0
	if p in ["draw1", "draw1g", "draw1aw", "draw10", "draw10g", "draw1flip", "draw1mf"]:
		check("%s：每张神阶都演了「中大奖」（神阶 %d 张）" % [p, n_god], n_god > 0 and int(pg.call("jackpots")) == n_god, "演了 %d 次" % int(pg.call("jackpots")))
		check("%s：神阶揭晓有镜头特写 + 画面鼓一下 + 空间波动（不碎屏）" % p, bool(mon["god_cam"]) and float(mon["bulge"]) > 0.03 and int(mon["waves"]) >= 2,
				"特写 %s 鼓 %.2f 波 %d" % [str(mon["god_cam"]), float(mon["bulge"]), int(mon["waves"])])
	elif p in ["draw10t", "draw1t3", "draw1t2", "draw1b", "draw1miss", "draw10miss"]:
		check("%s：没有神阶就不演中大奖" % p, int(pg.call("jackpots")) == 0, "演了 %d 次" % int(pg.call("jackpots")))
	if p == "draw1g":
		check("draw1g：按种子出的是神阶", n_god == 1)
	if p == "draw1":
		check("神阶保底 → 神阶", int(res[0]["tier"]) == 4)
	elif p.begins_with("draw1t"):
		check("指定品阶", int(res[0]["tier"]) == int(p.substr(6)))
	elif p == "draw1aw":
		check("重复的化龙 → 觉醒", str(res[0]["outcome"]) == "awaken" and str(res[0]["id"]) == "hualong")
	elif p == "draw1sp":
		check("觉醒满了 → +1 份（outcome copy）", str(res[0]["outcome"]) == "copy" and int(res[0].get("cnt", 0)) >= 2, "%s ×%d" % [str(res[0]["outcome"]), int(res[0].get("cnt", 0))])
	elif p == "draw1b":
		var cd0: Control = (slots3[0] as Object).get("face")
		check("手里有古魂 → 自动用上（天灵加持）：结果标了 boosted、不出凡阶、卡上有紫火章、古魂扣了", bool(res[0]["boosted"]) and int(res[0]["tier"]) >= 1 and bool(cd0.get("boosted")) and Store.mat("guhun") == 0,
				"boosted %s，%s，卡 %s，古魂剩 %d" % [res[0]["boosted"], Defs.tier_name(int(res[0]["tier"])), cd0.get("boosted"), Store.mat("guhun")])
	# 印章只许 新得 / 觉醒 n/4 / +1 份 / 保底
	var stamp_re := RegEx.create_from_string("^(新得( ×\\d+)?|觉醒 \\d/4|觉醒 ×\\d+|\\+\\d+ 份|保底)$")
	var bad_st: Array = []
	var st_all: Array = []
	for c in (pg.get("_rv") as Control).get_children():
		if c is Control and (c as Control).has_meta("vis_w") and not c.is_queued_for_deletion():
			var tx := str((c as Control).get_meta("txt", ""))
			st_all.append(tx)
			if stamp_re.search(tx) == null:
				bad_st.append(tx)
	check("结果印章只有 新得 / 觉醒 n/4 / +1 份 / 保底", bad_st.is_empty() and st_all.size() >= res.size(), "印章 %s，不对的 %s" % [str(st_all), str(bad_st)])
	if p == "draw1sp":
		var got_line := false
		for lab in (pg.get("_rv") as Control).find_children("*", "Label", true, false):
			if str((lab as Label).text) == "灵丹 共 %d 份" % int(res[0].get("cnt", 0)):
				got_line = true
		check("+1 份：印章「+1 份」、名字底下「灵丹 共 N 份」", st_all.has("+1 份") and got_line, str(st_all))
	if ten:
		# 多抽点一张卡：转一圈 + 提示里写 新得 / 觉醒 n/4 / +1 份 + 共几份
		pg.call("tap_card", 0)
		await wait(0.3)
		var tt := str((ui.get("_toast_lab") as Label).text)
		var r0: Dictionary = res[0]
		var want := "新得" if str(r0["outcome"]) == "new" else ("觉醒 %d/4" % int(r0["aw"]) if str(r0["outcome"]) == "awaken" else "+1 份")
		check("十连点卡：卡转一圈、提示 %s · 共 N 份" % want, tt.contains(want) and tt.contains("共 %d 份" % int(r0.get("cnt", 0))) and str(stg.call("card_mode", 0)) == "spin1", "%s｜%s" % [tt, str(stg.call("card_mode", 0))])
		await shot(p)
		await wait(1.0)
		var sx2 := 0.0
		for rc2: Rect2 in rects:
			sx2 += rc2.get_center().x
		var mx2 := sx2 / float(maxi(rects.size(), 1))
		check("%s：结果画面里卡排成的弧左右居中" % p, absf(mx2 - us0.x * 0.5) <= 30.0, "中心 x %.0f（画面 %.0f）" % [mx2, us0.x])
		check("%s：结果页上没有「神品降世」大字" % p, jp == null or not bool(jp.call("title_shown")) or bool(jp.call("fading")))
		var pk: Array = pg.call("picked")
		if not quick and p != "draw10s":
			check("%s：只有神阶单独憋劲、推镜头（神 %d 张、天 %d 张 → %s）" % [p, n_god, n_hi, str(pk)], pk.size() == n_god)
		if p == "draw10t":
			check("draw10t：种子确实有天阶、没神阶", n_hi > 0 and n_god == 0, "天 %d 神 %d" % [n_hi, n_god])
		if p == "draw10g":
			check("draw10g：种子确实有两张以上神阶", n_god >= 2, "神 %d" % n_god)
		var bad_tag := 0
		var tg: Array = pg.get("_tags")
		for j in res.size():
			var st: Variant = tg[j] if j < tg.size() else null
			if not is_instance_valid(st):
				bad_tag += 1
				continue
			var want_c: Vector2 = pg.call("_tag_pos", j)
			if ((st as Control).position + (st as Control).size * 0.5).distance_to(want_c) > 8.0:
				bad_tag += 1
		check("%s：每张卡底下都有印章、跟着卡走" % p, bad_tag == 0, "不对的 %d 枚" % bad_tag)
		# 卡 / 印章别压到底下那两颗按钮
		var hit_btn: Array = []
		for j in rects.size():
			var rr: Rect2 = (rects[j] as Rect2).grow_individual(0.0, 0.0, 0.0, 40.0)
			for bb: Button in [b1, b10]:
				if rr.intersects(Rect2(bb.position, bb.size)):
					hit_btn.append(j)
		check("%s：卡和印章没压到底下的启灵按钮" % p, hit_btn.is_empty(), "压到的 %s" % str(hit_btn))
	else:
		# 按着卡拖：卡跟着歪，松手弹回去
		var rc0: Rect2 = stg.call("card_rect", 0)
		var c0 := rc0.get_center()
		var tap: Control = pg.get("_tap")
		for step in 3:
			var ev3: InputEvent
			if step == 0:
				var mbd := InputEventMouseButton.new()
				mbd.device = TEST_DEV
				mbd.button_index = MOUSE_BUTTON_LEFT
				mbd.pressed = true
				mbd.position = c0
				ev3 = mbd
			else:
				var mm := InputEventMouseMotion.new()
				mm.device = TEST_DEV
				mm.position = c0 + Vector2(rc0.size.x * 0.4, -rc0.size.y * 0.3)
				mm.button_mask = MOUSE_BUTTON_MASK_LEFT
				ev3 = mm
			pg.call("_tap_input", ev3)
			await wait(0.12)
		var tl: Vector2 = (slots3[0] as Object).get("tilt2")
		await shot(p)
		var mbu := InputEventMouseButton.new()
		mbu.device = TEST_DEV
		mbu.button_index = MOUSE_BUTTON_LEFT
		mbu.pressed = false
		mbu.position = c0 + Vector2(rc0.size.x * 0.4, -rc0.size.y * 0.3)
		pg.call("_tap_input", mbu)
		await wait(0.7)
		var tl2: Vector2 = (slots3[0] as Object).get("tilt2")
		check("%s：按着卡拖 = 卡跟着歪（右上角往里），松手弹回去" % p, tl.x > 0.08 and tl.y < -0.04 and tl2.length() < 0.03 and tap.visible, "拖着 %s 松手后 %s" % [str(tl), str(tl2)])
	await wait(0.6)
	await shot(p)
	# 结果页：界面放回来了——右上角那颗变成「返回」，底下两颗启灵按钮还在（直接再来）；没有别的按钮
	var extra: Array = (pg.get("_res") as Control).find_children("*", "Button", true, false)
	check("%s：结果页界面回来了（右上角 = 返回、两颗启灵按钮在）、没多出别的按钮" % p, float(pg.call("ui_alpha")) >= 0.95 and str(bclose.get_meta("glyph", "")) == "back" and b1.is_visible_in_tree()
			and b10.is_visible_in_tree() and extra.is_empty() and bclose.position.x >= us0.x * 0.75 and bclose.position.y <= 30.0,
			"界面 %.2f 圆钮 %s 多出 %d 颗" % [float(pg.call("ui_alpha")), str(bclose.get_meta("glyph", "")), extra.size()])
	if not ten and p != "drawagain":
		# 第三轮：单抽结果卡在画面正中，名字 / 印章 / 说明在卡右边一栏（不压卡、不出画面、不压底下的按钮）
		var rc1: Rect2 = stg.call("card_rect_final", 0)
		var side: Rect2 = pg.get("_res_side")
		var rvc: Control = pg.get("_rv")
		var out_of: Array = []
		for c in rvc.get_children():
			if not (c is Control) or c.is_queued_for_deletion() or c == rvc.get("dim") or c == rvc.get("back") or c == rvc.get("stage") or c == rvc.get("front"):
				continue
			var cc2 := c as Control
			if cc2.size.x < 4.0 or cc2.size.x >= us0.x * 0.9:
				continue
			var gr := Rect2(cc2.position + cc2.size * 0.5 - cc2.size * cc2.scale * 0.5, cc2.size * cc2.scale) if cc2.pivot_offset != Vector2.ZERO else Rect2(cc2.position, cc2.size * cc2.scale)
			if gr.end.x > us0.x - 4.0 or gr.position.x < rc1.end.x - 2.0 or gr.end.y > b1.position.y + 2.0:
				out_of.append("%s %s" % [str(cc2.get_meta("txt", cc2.get_class())), str(gr)])
		check("%s：单抽结果卡在画面正中，名字 / 印章 / 说明在卡右边（不压卡、不出画面、不压按钮）" % p,
				absf(rc1.get_center().x - us0.x * 0.5) <= us0.x * 0.02 and side.position.x >= rc1.end.x + 30.0 and side.end.y <= b1.position.y and side.position.y >= 90.0 and out_of.is_empty(),
				"卡 %s 侧栏 %s 出格的 %s" % [str(rc1), str(side), str(out_of)])
	check("%s：结果页顶栏 / 页签仍然没有" % p, not bar.visible and not tabs.visible)
	if p == "drawagain":
		# 结果页上真点「启灵一次」= 直接再来
		var lj1 := Store.mat("lingjing")
		pg.set("force_tease", "none")
		var bp: Vector2 = b1.get_global_transform_with_canvas() * (b1.size * 0.5)
		for down2: bool in [true, false]:
			var mb2 := InputEventMouseButton.new()
			mb2.device = TEST_DEV
			mb2.button_index = MOUSE_BUTTON_LEFT
			mb2.pressed = down2
			mb2.position = bp
			mb2.global_position = bp
			b1.get_viewport().push_input(mb2, true)
			await process_frame
		await wait(0.4)
		check("drawagain：结果页上点「启灵一次」= 直接再来（又扣了一次、在演了、界面收起来）", str(pg.call("state")) == "busy" and Store.mat("lingjing") == lj1 - int(Defs.DRAW_COST["lingjing"]), str(pg.call("state")))
		await film(p, 60.0, func() -> bool: return str(pg.call("state")) == "result", 0.1, 1.5)
		check("drawagain：第二次也演到结果、场上只有这一张", str(pg.call("state")) == "result" and int(stg.call("card_count")) == 1 and (pg.get("_results") as Array).size() == 1)
	if p == "drawesc":
		# Esc 在结果页 = 回待机（页不关）
		var ev2 := InputEventAction.new()
		ev2.device = TEST_DEV
		ev2.action = "ui_cancel"
		ev2.pressed = true
		Input.parse_input_event(ev2)
	else:
		# 真点圆心（只调 pressed 测不出被别的东西挡住点击）
		var vp := bclose.get_viewport()
		var cpos_vp: Vector2 = bclose.get_global_transform_with_canvas() * (bclose.size * 0.5)
		for down: bool in [true, false]:
			var mb := InputEventMouseButton.new()
			mb.device = TEST_DEV
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = down
			mb.position = cpos_vp
			mb.global_position = cpos_vp
			vp.push_input(mb, true)      # 视口本地坐标：手机档窗口和设计尺寸不一样大，按屏幕坐标会点偏
			await process_frame
	await wait(1.4)
	check("返回待机（%s）：卡收了、页没关、右上角变回关闭" % ("Esc" if p == "drawesc" else "右上角返回钮"), is_instance_valid(ui) and not ui.is_queued_for_deletion() and str(pg.call("state")) == "idle"
			and int(stg.call("card_count")) == 0 and str(bclose.get_meta("glyph", "")) == "close" and float(pg.call("ui_alpha")) >= 0.95)
	await shot(p)


func _forge_case(p: String) -> void:
	var own: Dictionary = Store.data()["owned"]
	for id: String in ["baigu_liekongzhao", "xuanbing_pozhenqiang", "qiyao_jianzhen"]:
		Store.grant(id, 1, 4, false)
		(own[id] as Dictionary)["cnt"] = 3 if id != "qiyao_jianzhen" else 2      # §十四：玄阶 8 合一，备 8 份
	Store.grant("feipu_ningshuang", 1, 4, false)
	(own["feipu_ningshuang"] as Dictionary)["cnt"] = 3
	if own.get("lihuo_hulu") is Dictionary:
		(own["lihuo_hulu"] as Dictionary)["cnt"] = 1
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))      # §十八：神阶 / 天阶碎片各再给一份的价（合成神阶 / 天阶都够）
	Store.add_shards(3, int(Defs.SYNTH_COST[3]))
	Store.seed_rng(5)
	if p.ends_with("apex"):      # 2026-12-07 帝阶：神阶备 3 份（融合）；帝阶 ×2（分解）；帝阶碎片够合成一份（合成）
		(own["hualong"] as Dictionary)["cnt"] = Defs.fuse_n(4)
		if p == "decompapex":
			Store.grant("leishen_zeus", 1, 0, false)
			(own["leishen_zeus"] as Dictionary)["cnt"] = 2
		elif p == "synthapex":
			Store.add_shards(5, int(Defs.SYNTH_COST[5]))
	var mode := "synth" if p.begins_with("synth") else ("decomp" if p == "keep" or p.begins_with("decomp") else ("fuse" if p.begins_with("fuse") else p))
	await open_ui("forge", mode)
	await wait(1.1)
	var pg: Control = ui.get("page")
	check("炼化页开出来（%s）" % p, str(ui.call("tab_key")) == "forge" and str(pg.call("mode")) == mode, str(pg.call("mode")))
	await shot(p)
	match p:
		"synth":
			pg.call("pick_tier", 4)
			await wait(0.5)
			pg.call("select", "danfeng_huanyang")
			await wait(0.7)
			await shot(p)
			var sh0 := Store.shards(4)
			check("合成：台子底下「神阶碎片 有/要」", str((pg.get("_cost_lab") as Label).text) == "%d/%d" % [sh0, int(Defs.SYNTH_COST[4])] and (pg.get("_cost_ic") as TextureRect).texture.resource_path.ends_with("shard_4.png"),
					str((pg.get("_cost_lab") as Label).text))
			var lg := {}
			_fx_probe(pg, "s4", lg)
			pg.call("do_synth")
			await film(p, 20.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.6)
			lg["stop"] = true
			check("合成没得的神阶 → 得到、神阶碎片 -%d（顶栏神阶那个数跟着减）" % int(Defs.SYNTH_COST[4]), Store.is_owned("danfeng_huanyang") and Store.shards(4) == sh0 - int(Defs.SYNTH_COST[4])
					and str((ui.call("counter_label", "s4") as Label).text) == str(Store.shards(4)))
			_check_no_crack(pg, lg, "合成")
			check("合成：卡缩进光团时火星旋进来（swirl）、光团绽开（bloom）", bool(lg.get("sw", false)) and bool(lg.get("bloom", false)), str(lg))
		"synthaw":
			pg.call("pick_tier", 3)
			await wait(0.5)
			pg.call("select", "jiuxiao_yinlei")
			await wait(0.7)
			await shot(p)
			var aw0 := Store.aw("jiuxiao_yinlei")
			var lg2 := {}
			var sh3b := Store.shards(3)
			_fx_probe(pg, "s3", lg2)
			pg.call("do_synth")
			await film(p, 20.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.6)
			lg2["stop"] = true
			check("合成已有的天阶 → 觉醒 +1、花的是天阶碎片", Store.aw("jiuxiao_yinlei") == aw0 + 1 and Store.shards(3) == sh3b - int(Defs.SYNTH_COST[3]))
			_check_no_crack(pg, lg2, "合成觉醒")
		"fuse":
			pg.call("pick_tier", 2)
			await wait(0.6)
			var n2 := Defs.fuse_n(2)
			check("品阶片写份数：玄阶 ×%d、%d 个槽" % [Store.spendable_count(2), n2], int(pg.call("tier_copies", 2)) == Store.spendable_count(2) and int(pg.call("_slot_n")) == n2,
					"%s / %s" % [str(pg.call("tier_copies", 2)), str(pg.call("_slot_n"))])
			await shot(p)
			pg.call("auto_fill")
			await film(p, 2.0, func() -> bool: return true, 0.1, 1.2)
			check("一键放入 %d 份玄阶" % n2, int(pg.call("fuse_count")) == n2, str(pg.call("fuse_count")))
			var sp0 := Store.spendable_count(2)
			var lg3 := {}
			_fx_probe(pg, "s2", lg3)
			pg.call("do_fuse")
			await film(p, 25.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.8)
			lg3["stop"] = true
			check("融合：玄阶份数 -%d" % n2, Store.spendable_count(2) == sp0 - n2, "%d → %d" % [sp0, Store.spendable_count(2)])
			_check_no_crack(pg, lg3, "融合")
			check("融合：%d 张卡都在消融（卡片消融，火星旋进光核）" % n2, int(lg3.get("dfx", 0)) == mini(n2, 8) and int(lg3.get("dslv_n", 0)) >= mini(n2, 8) and bool(lg3.get("sink", false)), str(lg3))
			check("融合：光核绽开（bloom）、没有碎片飞（消融不凝碎片）", bool(lg3.get("bloom", false)) and Store.shards(2) == int(lg3.get("seq", [-1])[0]), str(lg3))
			# 天 → 神：20 合一（圈大一圈、卡小一号）；前 8 张烧，其余旋进光核淡没
			(own["jiuxiao_yinlei"] as Dictionary)["cnt"] = Defs.fuse_n(3)
			pg.call("pick_tier", 3)
			await wait(0.6)
			pg.call("auto_fill")
			await film(p, 2.4, func() -> bool: return true, 0.1, 1.0)
			check("天阶 %d 个槽、一键放满" % Defs.fuse_n(3), int(pg.call("_slot_n")) == Defs.fuse_n(3) and int(pg.call("fuse_count")) == Defs.fuse_n(3), str(pg.call("fuse_count")))
			var lg6 := {}
			_fx_probe(pg, "s3", lg6)
			var n4 := 0
			for id4: String in Defs.ids_by_tier(4):
				n4 += Store.cnt(id4)
			pg.call("do_fuse")
			await film(p, 25.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.8)
			lg6["stop"] = true
			var n4b := 0
			for id5: String in Defs.ids_by_tier(4):
				n4b += Store.cnt(id5)
			check("天 → 神 20 合一：天阶份数用光、神阶 +1、前 8 张消融", Store.cnt("jiuxiao_yinlei") == 0 and n4b == n4 + 1 and int(lg6.get("dfx", 0)) == 8, "%s 神 %d → %d" % [str(lg6.get("dfx", 0)), n4, n4b])
			pg.call("pick_tier", 4)
			await wait(0.6)
			await shot(p)
		"decomp":
			pg.call("select", "feipu_ningshuang")
			await wait(0.7)
			await shot(p)
			var s0 := Store.shards(0)
			var g0 := int(Defs.DUP_SHARDS[0])
			var lg4 := {}
			_fx_probe(pg, "s0", lg4)
			pg.call("do_decomp", false)
			await film(p, 8.0, func() -> bool: return not bool(pg.call("busy")), 0.06, 1.2)
			lg4["stop"] = true
			check("分解一份凡阶 → 凡阶碎片 +%d（凡阶不用确认）" % g0, Store.shards(0) == s0 + g0, "%d → %d" % [s0, Store.shards(0)])
			_check_decomp_fx(pg, lg4, s0, s0 + g0, "分解 ×1")
			# 再分一份，烧到一半点一下 = 快进（dissolve_fx.skip：0.12 秒烧完、碎片当场到账、数量牌直接跳到分解后的数）
			var s0b := Store.shards(0)
			pg.call("do_decomp", false)
			await wait(0.5)
			await shot(p)
			var t_tap := Time.get_ticks_msec()
			pg.call("tap_skip")
			while bool(pg.call("busy")) and Time.get_ticks_msec() - t_tap < 4000:
				await process_frame
			var lab0: Label = ui.call("counter_label", "s0") as Label
			check("分解烧到一半点一下 → 快进收尾、碎片到账、数量牌 = %d" % (s0b + g0), not bool(pg.call("busy")) and Time.get_ticks_msec() - t_tap < 1500
					and Store.shards(0) == s0b + g0 and lab0 != null and lab0.text == str(s0b + g0),
					"%d 毫秒，凡阶碎片 %d，牌上 %s" % [Time.get_ticks_msec() - t_tap, Store.shards(0), lab0.text if lab0 != null else "-"])
			await wait(0.4)
			await shot(p)
		"decompall":
			# 「全部分解」：凡阶 ×3 → 台子上那张发出三张排成扇子、一张张错开烧（一波），碎片 +15、×0
			pg.call("select", "feipu_ningshuang")
			await wait(0.7)
			await shot(p)
			var s1 := Store.shards(0)
			var g3 := 3 * int(Defs.DUP_SHARDS[0])
			pg.call("_ask_decomp_all")
			await wait(0.4)
			check("全部分解先确认", bool(ui.call("modal_open")), _modal_text())
			await shot(p)
			var lg5 := {}
			_fx_probe(pg, "s0", lg5)
			ui.call("press_confirm")
			await film(p, 10.0, func() -> bool: return not bool(pg.call("busy")), 0.06, 1.2)
			lg5["stop"] = true
			check("全部分解凡阶 ×3 → 凡阶碎片 +%d、×0" % g3, Store.shards(0) == s1 + g3 and Store.cnt("feipu_ningshuang") == 0, "%d → %d，×%d" % [s1, Store.shards(0), Store.cnt("feipu_ningshuang")])
			check("全部分解：发出三张卡一起烧（一波）", int(lg5.get("wave", 0)) == 3 and int(lg5.get("dslv_n", 0)) >= 3, str(lg5))
			_check_decomp_fx(pg, lg5, s1, s1 + g3, "全部分解")
			check("一波烧完、临时卡收掉", (pg.get("_wave") as Array).is_empty())
		"keep":
			await _keep_case(pg, p)
		"fuseapex":
			# 2026-12-07 神 → 帝：3 合一，只出雷神宙斯（帝阶不进启灵池，这是它的主要来源）
			var n4a := Defs.fuse_n(4)
			pg.call("pick_tier", 4)
			await wait(0.6)
			check("神阶能选了：%d 个槽（神 ×%d → 帝）" % [n4a, n4a], int(pg.get("_tier")) == 4 and int(pg.call("_slot_n")) == n4a and int(pg.call("tier_copies", 4)) == Store.spendable_count(4),
					"%s / %s" % [str(pg.get("_tier")), str(pg.call("_slot_n"))])
			await shot(p)
			pg.call("auto_fill")
			await film(p, 2.0, func() -> bool: return true, 0.1, 1.2)
			check("一键放入 %d 份神阶" % n4a, int(pg.call("fuse_count")) == n4a, str(pg.call("fuse_count")))
			var g0a := Store.spendable_count(4)
			var lg7 := {}
			_fx_probe(pg, "s4", lg7)
			pg.call("do_fuse")
			await film(p, 25.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.8)
			lg7["stop"] = true
			check("神 → 帝：神阶份数 -%d、得到雷神宙斯 ×1" % n4a, Store.spendable_count(4) == g0a - n4a and Store.is_owned("leishen_zeus") and Store.cnt("leishen_zeus") == 1,
					"神 %d → %d，雷神宙斯 ×%d" % [g0a, Store.spendable_count(4), Store.cnt("leishen_zeus")])
			_check_no_crack(pg, lg7, "融合（神 → 帝）")
			check("融合（神 → 帝）：%d 张卡都在消融、光核绽开" % n4a, int(lg7.get("dfx", 0)) == n4a and bool(lg7.get("bloom", false)), str(lg7))
			pg.call("pick_tier", 5)
			await wait(0.6)
			check("帝阶已臻极境：融合台选不上帝阶", int(pg.get("_tier")) == 4, str(pg.get("_tier")))
		"decompapex":
			# 帝阶的分解消融：×2 → 分一份得帝阶碎片 8（先确认）；顶栏的帝阶那一格这时才露出来，碎片飞过去
			pg.call("pick_tier", 5)
			await wait(0.5)
			pg.call("select", "leishen_zeus")
			await wait(0.7)
			var l5a: Label = ui.call("counter_label", "s5") as Label
			check("分解前：帝阶碎片 0、顶栏没有帝阶那一格", Store.shards(5) == 0 and (l5a == null or not l5a.is_visible_in_tree()))
			await shot(p)
			var g5 := int(Defs.DUP_SHARDS[5])
			pg.call("do_decomp", false)
			await wait(0.4)
			check("帝阶分解先确认", bool(ui.call("modal_open")), _modal_text())
			await shot(p)
			var lg8 := {}
			_fx_probe(pg, "s5", lg8)
			ui.call("press_confirm")
			await film(p, 10.0, func() -> bool: return not bool(pg.call("busy")), 0.06, 1.2)
			lg8["stop"] = true
			var l5c: Label = ui.call("counter_label", "s5") as Label
			check("分解一份帝阶 → 帝阶碎片 +%d、×1；顶栏露出帝阶那一格、数对" % g5, Store.shards(5) == g5 and Store.cnt("leishen_zeus") == 1 and l5c != null and l5c.is_visible_in_tree() and l5c.text == str(g5),
					"碎片 %d，×%d，牌 %s" % [Store.shards(5), Store.cnt("leishen_zeus"), l5c.text if l5c != null else "-"])
			_check_decomp_fx(pg, lg8, 0, g5, "分解帝阶 ×1")
		"synthapex":
			pg.call("pick_tier", 5)
			await wait(0.5)
			pg.call("select", "leishen_zeus")
			await wait(0.7)
			await shot(p)
			var sh5 := Store.shards(5)
			check("合成：台子底下「帝阶碎片 有/要」", str((pg.get("_cost_lab") as Label).text) == "%d/%d" % [sh5, int(Defs.SYNTH_COST[5])] and (pg.get("_cost_ic") as TextureRect).texture.resource_path.ends_with("shard_5.png"),
					str((pg.get("_cost_lab") as Label).text))
			var lg9 := {}
			_fx_probe(pg, "s5", lg9)
			pg.call("do_synth")
			await film(p, 20.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.6)
			lg9["stop"] = true
			check("合成没得的帝阶 → 得到、帝阶碎片 -%d" % int(Defs.SYNTH_COST[5]), Store.is_owned("leishen_zeus") and Store.shards(5) == sh5 - int(Defs.SYNTH_COST[5]) and Store.cnt("leishen_zeus") == 1)
			_check_no_crack(pg, lg9, "合成（帝）")
	await wait(0.5)
	await shot(p)


## 炼化演出探针（2026-11-27 卡片消融接进炼化页）：每帧记一下——顶栏 key 那块数量牌上的数（变了才记）、哪些卡的材质开着消融（dslv_on）、
## 页里正在烧的消融几个（_dfx）/ 一波发了几张（_wave）/ 有没有火星旋进光核（sink）、reveal_fx 里有没有旋进来的火星（sw）/ 柔光绽开（bloom）。log["stop"] = true 停
func _fx_probe(pg: Control, key: String, log: Dictionary) -> void:
	log["seq"] = []
	log["seen"] = {}
	var rv: Object = pg.get("_rv")
	while not bool(log.get("stop", false)) and is_instance_valid(pg):
		var lab: Label = ui.call("counter_label", key) as Label if is_instance_valid(ui) else null
		if lab != null and lab.text.is_valid_int():
			var seq: Array = log["seq"]
			if seq.is_empty() or int(seq[-1]) != int(lab.text):
				seq.append(int(lab.text))
		var cards: Array = [pg.get("_card")]
		cards.append_array(pg.get("_wave") as Array)
		cards.append_array(pg.get("_fcards") as Array)
		for c: Variant in cards:
			if c != null and is_instance_valid(c):
				var m := (c as Control).material as ShaderMaterial
				if m != null and m.get_shader_parameter("dslv_on") != null and float(m.get_shader_parameter("dslv_on")) > 0.5:
					(log["seen"] as Dictionary)[(c as Object).get_instance_id()] = true
		log["dslv_n"] = (log["seen"] as Dictionary).size()
		var dfx: Array = pg.get("_dfx")
		log["dfx"] = maxi(int(log.get("dfx", 0)), dfx.size())
		for fx: Variant in dfx:
			if is_instance_valid(fx) and bool((fx as Object).get("sink")):
				log["sink"] = true
		log["wave"] = maxi(int(log.get("wave", 0)), (pg.get("_wave") as Array).size())
		if rv != null and is_instance_valid(rv):
			for pp: Array in (rv.get("_parts") as Array):
				if str(pp[6]) == "sw":
					log["sw"] = true
					break
			if not (rv.get("_blooms") as Array).is_empty():
				log["bloom"] = true
		await process_frame


## 裂纹（闪电纹）整个删了：reveal_fx 里没有 crack / _cracks
func _check_no_crack(pg: Control, log: Dictionary, what: String) -> void:
	var rv: Object = pg.get("_rv")
	check("%s：没有闪电裂纹（reveal_fx.crack 已删）" % what, rv != null and not rv.has_method("crack") and rv.get("_cracks") == null, str(log.get("seq", [])))


## 分解的卡片消融：卡确实在消融；顶栏数量牌先停在分解前的数、碎片到一颗跳一格、最后停在分解后的数；台子上的卡烧完淡回来、消融关掉
func _check_decomp_fx(pg: Control, log: Dictionary, v0: int, v1: int, what: String) -> void:
	check("%s：卡片消融（材质 dslv_on 开过）" % what, int(log.get("dslv_n", 0)) >= 1, str(log.get("dslv_n", 0)))
	var seq: Array = log.get("seq", [])
	var mono := true
	for i in range(1, seq.size()):
		if int(seq[i]) < int(seq[i - 1]):
			mono = false
	check("%s：数量牌 %d → 一格格跳 → %d" % [what, v0, v1], seq.size() >= 3 and int(seq[0]) == v0 and int(seq[-1]) == v1 and mono, str(seq))
	var c: Control = pg.get("_card")
	if is_instance_valid(c) and c.visible:
		var m := c.material as ShaderMaterial
		check("%s：台子上的卡淡回来、消融关掉" % what, c.modulate.a > 0.95 and float(m.get_shader_parameter("dslv_on")) < 0.5, "a=%.2f dslv_on=%s" % [c.modulate.a, str(m.get_shader_parameter("dslv_on"))])


## 弹窗里那句话（壳的 confirm）
func _modal_text() -> String:
	var m: Variant = ui.get("_modal")
	if m == null or not is_instance_valid(m) or (m as Node).is_queued_for_deletion():
		return ""
	for l in (m as Node).find_children("*", "Label", true, false):
		return str((l as Label).text)
	return ""


## keep（§十四 本命传承）：本命那枚不再留一份——全部分解全分、本命还在；天 / 神阶「分解 ×1」先确认；融合里本命那枚也能用、不弹确认
func _keep_case(pg: Control, p: String) -> void:
	var own: Dictionary = Store.data()["owned"]
	(own["hualong"] as Dictionary)["cnt"] = 3
	pg.call("pick_tier", 4)
	await wait(0.6)
	# 部署探针发现：点左边品阶片后台上的卡停在背面（同一张又 flip_to 一次）
	check("点品阶片后台上的卡是正面", not bool((pg.get("_card") as Control).call("is_back")))
	pg.call("select", "hualong")
	await wait(0.8)
	check("分解台：本命化龙 → 卡右边「本命」小牌、格子没有锁", (pg.get("_keep") as Control).visible and not bool(pg.call("_kept", "hualong")))
	await shot(p)
	# 全部分解：确认框提一句「本命的能力不受影响」；确认后 3 份全分、本命还在
	pg.call("_ask_decomp_all")
	await wait(0.4)
	check("全部分解先确认、写明本命不受影响", bool(ui.call("modal_open")) and _modal_text().contains("本命") and _modal_text().contains("3 份"), _modal_text())
	await shot(p)
	var s4 := Store.shards(4)
	ui.call("press_confirm")
	await film(p, 8.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 0.8)
	check("全部分解 = 3 份全分（神阶碎片 +%d）、本命还在" % (3 * int(Defs.DUP_SHARDS[4])), Store.cnt("hualong") == 0 and Store.shards(4) == s4 + 3 * int(Defs.DUP_SHARDS[4]) and Store.equipped() == "hualong",
			"×%d，神阶碎片 %d → %d" % [Store.cnt("hualong"), s4, Store.shards(4)])
	# 天 / 神阶「分解 ×1」：先确认（写合成价）、没扣；确认才分
	(own["hualong"] as Dictionary)["cnt"] = 1
	pg.call("refresh")
	pg.call("select", "hualong")
	await wait(0.5)
	pg.call("do_decomp", false)
	await wait(0.4)
	check("神阶分解 ×1：先弹确认、没扣", bool(ui.call("modal_open")) and Store.cnt("hualong") == 1 and _modal_text().contains(str(int(Defs.SYNTH_COST[4]))), _modal_text())
	await shot(p)
	var s4b := Store.shards(4)
	ui.call("press_confirm")
	await film(p, 8.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 0.8)
	check("确认后分掉 → ×0、碎片 +%d、本命还在" % int(Defs.DUP_SHARDS[4]), Store.cnt("hualong") == 0 and Store.shards(4) == s4b + int(Defs.DUP_SHARDS[4]) and Store.equipped() == "hualong",
			"×%d，%d → %d" % [Store.cnt("hualong"), s4b, Store.shards(4)])
	# 融合：本命指到一枚玄阶（白盒写存档），它只有 1 份 → 一键放入照样放（份数多的先放、它最后）、不弹确认
	var b0 := str(Store.data()["bound"])
	Store.data()["bound"] = "xuanbing_pozhenqiang"
	for id2: String in Defs.ids_by_tier(2):
		if own.get(id2) is Dictionary:
			(own[id2] as Dictionary)["cnt"] = 0      # 别的玄阶（glyphs 档前面抽到的）清掉，槽数才算得准
	(own["baigu_liekongzhao"] as Dictionary)["cnt"] = 4
	(own["qiyao_jianzhen"] as Dictionary)["cnt"] = 3
	(own["xuanbing_pozhenqiang"] as Dictionary)["cnt"] = 1
	pg.call("set_mode", "fuse")
	await wait(0.5)
	pg.call("pick_tier", 2)
	await wait(0.6)
	pg.call("auto_fill")
	await film(p, 2.0, func() -> bool: return true, 0.1, 0.8)
	var fs: Array = pg.get("_fslots")
	check("一键放入 %d 份（本命那枚放在最后、没弹确认）" % Defs.fuse_n(2), int(pg.call("fuse_count")) == Defs.fuse_n(2) and str(fs[-1]) == "xuanbing_pozhenqiang" and not bool(ui.call("modal_open")), str(fs))
	await shot(p)
	pg.call("do_fuse")
	await film(p, 25.0, func() -> bool: return not bool(pg.call("busy")), 0.1, 1.2)
	check("融合用掉了本命那枚的一份、本命还在", Store.cnt("xuanbing_pozhenqiang") == 0 and str(Store.data()["bound"]) == "xuanbing_pozhenqiang" and not bool(ui.call("modal_open")),
			"×%d" % Store.cnt("xuanbing_pozhenqiang"))
	Store.data()["bound"] = b0


# ====================================================================
# glyphs：把传承页每一页、每种演出都走一遍，再把字库里排过的字（按 字号 / 描边）倒出来
# （给 scripts/inherit/glyph_prime.gd 的表用：主城里提前排这些字，第一次开页 / 换页就不卡）。
# 跑法：手机 / 网页那一档（--rendering-method gl_compatibility … -- --inherit-ui-test=glyphs --web-fonts --touch）
# ====================================================================


func _glyphs() -> void:
	await open_ui("codex", "hualong")
	await wait(1.4)
	var pg: Control = ui.get("page")
	for id: String in ["jiuxiao_yinlei", "danfeng_huanyang", "lihuo_hulu", "tayun_bu", "hualong"]:
		pg.call("goto", id)
		await wait(0.5)
	(pg.get("_rows") as Array)[1].pressed.emit()
	await wait(0.3)
	for f: int in [1, 3, 4]:
		((pg.get("_rail_btns") as Array)[f] as Button).pressed.emit()
		await wait(0.4)
	ui.call("open_page", "grow", "hualong")
	await wait(1.0)
	pg = ui.get("page")
	pg.call("goto", "zhumian_xiangmo")
	await wait(0.6)
	(pg.get("_btn") as Button).pressed.emit()
	await wait(0.4)
	pg.call("goto", "hualong")
	await wait(0.6)
	# 2026-11-27 消耗品：0 份那一档（小牌 ×0、「去启灵」）的字也排上
	var own_g: Dictionary = Store.data()["owned"]
	var n_g := int((own_g["hualong"] as Dictionary)["cnt"])
	(own_g["hualong"] as Dictionary)["cnt"] = 0
	pg.call("refresh")
	await wait(0.6)
	(own_g["hualong"] as Dictionary)["cnt"] = n_g
	pg.call("refresh")
	await wait(0.5)
	ui.call("open_page", "draw")
	await wait(1.0)
	pg = ui.get("page")
	pg.call("_open_odds")
	await wait(0.4)
	(pg.get("_pop") as Control).queue_free()
	pg.call("fill")
	await wait(1.0)
	Store.seed_rng(_seed_ten(int((pg.call("placed") as Array)[1])))
	pg.call("go")
	while str(pg.call("state")) != "result":
		await wait(0.2)
	await wait(1.5)
	((pg.get("_cards") as Array)[0] as Control).emit_signal("tapped")      # 十连点卡的提示（新得 / 觉醒 / +1 份 · 共 N 份）
	await wait(0.4)
	pg.call("back_to_altar")
	await wait(0.6)
	pg.call("_tap_slot", "shougu")
	await wait(0.5)
	Store.data()["draws"] = 9
	(Store.data()["pity"] as Dictionary)["since_top"] = Defs.PITY_TOP - 1
	pg.call("go")
	while str(pg.call("state")) != "result":
		await wait(0.2)
	await wait(1.5)
	# fix2：单抽 + 古魂（名字底下「天灵加持 · 传承未启 · 技能参悟中」那一行的字号）
	pg.call("back_to_altar")
	await wait(0.6)
	Store.add_mats({"guhun": 1})
	pg.call("_tap_slot", "shougu")
	await wait(0.4)
	pg.call("_tap_slot", "guhun")
	await wait(0.5)
	Store.seed_rng(_seed_for_tier(2))
	pg.call("go")
	while str(pg.call("state")) != "result":
		await wait(0.2)
	await wait(1.5)
	ui.call("close")
	await wait(0.5)
	for mode: String in ["synth", "fuse", "decomp", "keep"]:
		await _forge_case(mode)
		if is_instance_valid(ui):
			ui.call("close")
			await wait(0.5)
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
