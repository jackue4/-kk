extends SceneTree
## 备战页（scripts/ex/meta_prep.gd）的「上古传承」自检 + 截图（2026-11-30）：本命印槽、「传承」筛选、右边的吃下 / 养成。
##   自检档里给两枚能用的（化龙 = 本命、金刚佛掌 ×2）和一枚未开放的（天羽剑诀 ×1）→ 开备战 → 筛「传承」→ 选金刚佛掌 → 吃下 → 确认替换
##   → 本命换了、份数少一、印槽换图；0 份 / 未开放的按钮灰着；本命那枚只有「养成」、没有卸下；历练中整排灰掉；储物戒里「传承」筛选灰着；
##   「全部」里传承排在物品后面；印槽空着时点它筛出传承；「养成」开出传承界面、关掉回来。
## 跑法（要真窗口，走 run_hidden；桌面 / 手机横屏各跑一遍）：
##   python -I _tasks/trailer/run_hidden.py . _shots/prepinh --resolution 1280x720 -s res://_tasks/prep_inherit/prep_inherit_test.gd -- --prep-inherit-test --tag=_pc
##   python -I _tasks/trailer/run_hidden.py . _shots/prepinh_m --resolution 844x390 -s res://_tasks/prep_inherit/prep_inherit_test.gd -- --prep-inherit-test --touch --tag=_m
## 必须带 --prep-inherit-test（存档走自检档 xiuxian_profile_selftest.json，不碰玩家的档）。输出以 [prepinh] 开头，最后一行「结论」；有不通过的退出码是 1。
## 加 --web-fonts 用网页包那几款裁过的字体。截图在 _shots/preview/prepinh<tag>_*.jpg。

const UI := "res://scripts/ex/meta_ui.gd"
const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Prog := preload("res://scripts/progression.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")

const A := "hualong"
const B := "jingang_fozhang"
const C := "tianyu_jianjue"      # 未开放（def 为空）

var ui: Control
var layer: CanvasLayer
var fails := 0
var _dir := ""
var _tag := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--prep-inherit-test"):
		push_error("要带 --prep-inherit-test（否则会读写玩家自己的存档）")
		quit(1)
		return
	for a: String in args:
		if a.begins_with("--tag="):
			_tag = a.substr(6)
	_dir = ProjectSettings.globalize_path("res://_shots/preview")
	if args.has("--web-fonts"):      # 用网页包里那几款裁过的字体（看有没有缺字的方块）
		(load("res://scripts/ui_style.gd") as GDScript).set("force_bundled", true)
	_build_scene.call_deferred()


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.66, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 1.0)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(-0.4, -0.8, -0.5).normalized(), Vector3.UP)
	world.add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := [Color(0.95, 0.62, 0.7), Color(0.55, 0.42, 0.75), Color(0.9, 0.82, 0.6), Color(0.35, 0.6, 0.8)]
	for i in 40:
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
	world.add_child(cam)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, -0.12, -1.0).normalized(), Vector3.UP), Vector3(0.0, 4.0, 10.0))
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	_run.call_deferred()


func check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[prepinh] %s %s%s" % ["通过" if ok else "不通过", what, ("｜" + detail) if detail != "" else ""])


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	var path := _dir.path_join("prepinh%s_%s.jpg" % [_tag, name])
	img.save_jpg(path, 0.9)
	print("[prepinh] saved ", path, " ", img.get_size())


func page() -> Control:
	return ui.get("page")


func acts() -> Array:
	return page().call("action_texts")


## 那颗按钮在不在、能不能按
func act_state(prefix: String) -> String:
	for c in (page().get("_acts") as Node).get_children():
		if c is Button and not c.is_queued_for_deletion() and (c as Button).text.begins_with(prefix):
			return "off" if (c as Button).disabled else "on"
	return "none"


func seed_profile() -> void:
	var d := Profile.data()
	var fresh: Dictionary = Profile._fresh()
	for k: String in fresh:
		d[k] = fresh[k]
	d["lingshi"] = 20000
	d["realm"] = 3
	d["lv"] = 3 * Prog.LV_PER_REALM + 2
	var st: Array = d["stash"]
	st.append(Items.gear(3, 0))
	st.append(Items.gear(2, 2))
	for _i in 4:
		st.append(Items.rpill(3, 0))
	for _i in 3:
		st.append(Items.heal_pill())
	st.append(Items.key(4))
	st.append(Items.herb(3))
	(d["gear"] as Array).append(Items.gear(1, 0))
	d["hero"] = "canghong"
	d.erase("inherit")
	Profile.save()
	Store.data()      # 新的 inherit：发见面礼（化龙本命、0 份）
	Store.grant(A, 6, 1, true, 1)
	Store.grant(B, 1, 0, false, 2)
	Store.grant(C, 1, 0, false, 1)


func _run() -> void:
	await process_frame
	await process_frame
	var vs := root.get_visible_rect().size
	print("[prepinh] 画面 %s，存档 %s" % [vs, Profile._path()])
	check("存档走自检档", Profile.test_mode())
	if not Profile.test_mode():
		quit(1)
		return
	seed_profile()
	check("摆好：本命化龙、佛掌 ×2、天羽剑诀 ×1", Store.bound_id() == A and Store.cnt(B) == 2 and Store.cnt(C) == 1 and Defs.playable(B) and not Defs.playable(C),
			"本命 %s 佛掌 %d 天羽 %d" % [Store.bound_id(), Store.cnt(B), Store.cnt(C)])
	ui = (load(UI) as GDScript).call("open", layer, "prep")
	var tw := Time.get_ticks_msec()
	while not bool(ui.get("_bg_ready")) and Time.get_ticks_msec() - tw < 8000:
		await process_frame
	await wait(1.2)
	var p := page()
	check("印槽里是本命化龙", str(p.call("inh_slot_id")) == A, str(p.call("inh_slot_id")))
	await shot("0_enter")

	# 「全部」里传承排在物品后面
	var grid := p.get("_grid") as GridContainer
	var kids: Array = []
	for c in grid.get_children():
		if not c.is_queued_for_deletion():
			kids.append(c)
	var first_inh := -1
	var last_item := -1
	for i in kids.size():
		if kids[i].get_script() != null and kids[i].has_method("setup") and first_inh < 0:
			first_inh = i
		if kids[i] is Button and not kids[i].has_method("setup") and not (kids[i] as Button).disabled:
			last_item = i
	check("「全部」里有传承、排在物品后面", first_inh > 0 and first_inh > last_item and (p.get("_inh_tiles") as Dictionary).size() == 3,
			"第一枚传承在第 %d 格，最后一件物品在第 %d 格" % [first_inh, last_item])

	# 筛「传承」
	p.call("set_filter", "inh")
	await wait(0.5)
	var ids: Array = p.call("inh_grid_ids")
	check("「传承」筛选：本命在前、品阶高的在前", ids == [A, B, C] and (p.get("_tiles") as Array).is_empty() and (p.get("_inh_tiles") as Dictionary).size() == 3, str(ids))
	check("自动选中本命", str(p.call("detail_name")) == Defs.name_of(A), str(p.call("detail_name")))
	var at := acts()
	check("本命那枚只有「养成」、没有卸下", at == ["养成"] and act_state("养成") == "on", str(at))
	await shot("1_filter_bound")

	# 未开放的
	p.call("select_inh", C)
	await wait(0.3)
	at = acts()
	check("未开放的：「传承未启」灰着", at == ["传承未启"] and act_state("传承未启") == "off" and not bool(p.call("press_action", "传承未启")), str(at))
	await shot("2_unplayable")

	# 吃下佛掌：先确认
	p.call("select_inh", B)
	await wait(0.35)
	at = acts()
	check("佛掌：能「吃下」", at == ["吃下"] and act_state("吃下") == "on", str(at))
	await shot("3_select_b")
	var ok := bool(p.call("press_action", "吃下"))
	await wait(0.35)
	check("要替换本命：先弹确认、还没吃", ok and bool(ui.call("modal_open")) and Store.bound_id() == A and Store.cnt(B) == 2)
	await shot("4_confirm")
	ok = bool(ui.call("press_confirm"))
	await wait(0.12)
	await shot("5_fly")
	await wait(0.8)
	check("确认后：本命换成佛掌、份数 2 → 1、印槽换图", ok and Store.bound_id() == B and Store.cnt(B) == 1 and str(p.call("inh_slot_id")) == B,
			"本命 %s 佛掌 ×%d 印槽 %s" % [Store.bound_id(), Store.cnt(B), p.call("inh_slot_id")])
	at = acts()
	check("吃完选着佛掌、按钮变「养成」", str(p.call("detail_name")) == Defs.name_of(B) and at == ["养成"], "%s %s" % [p.call("detail_name"), str(at)])
	ids = p.call("inh_grid_ids")
	check("化龙还有一份：留在格子里、能再吃回来", ids.has(A) and ids[0] == B and act_state("养成") == "on", str(ids))
	await shot("6_after_bind")

	# 化龙 0 份：不在格子里，选中（自检直接选）时「吃下」灰着 + 提示
	Store.grant(A, 1, 0, false, 0)
	p.call("refresh")
	await wait(0.3)
	ids = p.call("inh_grid_ids")
	p.call("select_inh", A)
	await wait(0.3)
	at = acts()
	var hint := false
	for c in (p.get("_d_box") as Node).get_children():
		if c is Label and (c as Label).text == Defs.NO_COPY_HINT:
			hint = true
	check("0 份：格子里没有、「吃下」灰着 + 提示", not ids.has(A) and at == ["吃下"] and act_state("吃下") == "off" and hint and not bool(p.call("press_action", "吃下")),
			"%s %s 提示=%s" % [str(ids), str(at), hint])
	await shot("7_no_copy")

	# 历练中：整排灰掉
	Profile.data()["live"] = {}
	p.call("select_inh", B)
	await wait(0.3)
	at = acts()
	check("历练中：按钮灰着", at == ["养成"] and act_state("养成") == "off", str(at))
	Profile.data().erase("live")
	p.call("select_inh", B)
	await wait(0.2)

	# 储物戒：「传承」筛选灰着
	p.call("goto", "ring")
	await wait(0.4)
	var fb := (p.get("_filter_btns") as Dictionary)["inh"] as Button
	check("储物戒里「传承」筛选灰着、筛选回到全部", fb.disabled and str(p.get("_filter")) == "all" and (p.get("_inh_tiles") as Dictionary).is_empty())
	p.call("goto", "stash")
	await wait(0.4)

	# 印槽空着：点它筛出传承
	Store.unequip()
	p.call("set_filter", "gear")
	await wait(0.2)
	p.call("refresh")
	await wait(0.3)
	check("没有本命：印槽空着", str(p.call("inh_slot_id")) == "")
	await shot("8_empty_seal")
	p.call("_on_seal")
	await wait(0.4)
	check("点空印槽：筛出传承", str(p.get("_filter")) == "inh" and (p.get("_inh_tiles") as Dictionary).size() >= 2)
	# 吃回佛掌（没有旧本命：不用确认）
	p.call("select_inh", B)
	await wait(0.2)
	p.call("press_action", "吃下")
	await wait(0.9)
	check("没有旧本命时直接吃下、不弹确认", Store.bound_id() == B and not bool(ui.call("modal_open")) and Store.cnt(B) == 0 and str(p.call("inh_slot_id")) == B,
			"本命 %s 佛掌 ×%d" % [Store.bound_id(), Store.cnt(B)])
	check("本命 0 份也留在格子里", (p.call("inh_grid_ids") as Array).has(B))
	await shot("9_bound_zero")

	# 养成：开传承界面，壳藏起来；关掉回来
	p.call("select_inh", B)
	await wait(0.2)
	ok = bool(p.call("press_action", "养成"))
	await wait(1.4)
	var iu: Variant = p.get("_inh_ui")
	check("「养成」开出传承界面、备战藏起来", ok and is_instance_valid(iu) and not ui.visible and str((iu as Node).get("_key")) == "grow" and str((iu as Node).get("sel_id")) == B,
			"开了=%s 壳可见=%s" % [is_instance_valid(iu), ui.visible])
	await shot("10_grow")
	if is_instance_valid(iu):
		(iu as Node).call("close")
		await wait(0.8)
	check("关掉传承界面：备战回来", ui.visible and not is_instance_valid(p.get("_inh_ui")))
	await shot("11_back")

	ui.call("_close")
	await wait(0.4)
	print("[prepinh] 结论：%s" % ("全部通过" if fails == 0 else "%d 条不通过" % fails))
	quit(1 if fails > 0 else 0)
