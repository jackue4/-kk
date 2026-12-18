extends SceneTree
## 备战页改版（scripts/gear_bay/bay_page.gd）的自检 + 试玩。走真入口：ex/meta_ui.gd 的 open(…, "prep")（带 --new-prep 才是新页），
## 数据是真存档（raid_profile.gd）——所以一定带 --profile-tag=bay，开头把这份测试存档的装备清掉、按 SEED_PLAN 重新铺一套（不碰玩家的档）。
## 自检：总览（六颗球：五个部位 + 本命传承）→ 点腕表聚焦 → 详情（换一件、等级不够的点不上、换到核心鉴定一件、护目镜空槽装上）
##   → 传承页签（本命 =「养成」、别的「吃下」→ 确认替换 → 本命换了、灵丹少一份；没开放的点不了；没灵丹的吃不下；「养成」开传承界面再关回来）
##   → 返回总览（战力变了）→ 聚焦途中按返回（动画完了自己回总览）→ 仓库（装备 + 传承、「传承」筛选）→ 仓库点一件飞进详情 → 返回仓库 → 返回关界面。
## 2026-12-14 删了「旧版备战」页签（那一段换成上面的传承）。
## 2026-12-14 分解：仓库「批量分解」（品质一键全选 / 再按全取消 / 上锁的选不了 / 确认后装备没了、碎片按表加上）→ 返回退出批量
##   → 仓库点一件稀有进详情「分解」（先问、确认后没了、选中挪到下一件）→ 精良直接分（不问）→ 身上那件没有「分解」→ 详情「批量分解」回仓库批量、筛到这个部位。
## 压力（--soak=秒）：随机乱点（聚焦 / 返回 / 页签 / 换部位 / 选格子 / 穿脱鉴定 / 仓库飞入 / 筛选），动作间隔 0 ~ 0.45 秒（常常打断动画），
##   每隔一阵等动画停下核对各块的显隐 / 位置；最后在任何状态下按返回，最多四下必须关掉界面。查「呆久了点返回出不去」。
## 跑法（要真窗口，走 run_hidden）：
##   python _tasks/trailer/run_hidden.py . _shots/bay --resolution 1701x900 -s res://_tasks/gear_bay/bay_test.gd -- <输出目录> --bay-test --new-prep --profile-tag=bay [--lite] [--web-fonts] [--tag=xxx] [--soak=90]
##   网页档：run_hidden.py 后面先加 --rendering-method gl_compatibility 再 -s。
## 试玩（不自动点）：Godot_v4.7.2-stable_win64.exe --path . -s res://_tasks/gear_bay/bay_test.gd -- --bay-test --new-prep --profile-tag=bay --play
##   界面关掉后中间出一个「再打开」按钮（以前是一秒后自动重开，看着像「返回出不去」）。
## 每条输出以 [bay] 开头，最后一行「结论」；有不通过的退出码是 1。

const UI := "res://scripts/ex/meta_ui.gd"
const PAGE := "res://scripts/gear_bay/bay_page.gd"
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const VK := preload("res://scripts/vivid/vk.gd")

## 测试存档铺的装备：[部位, 品质, 套装, 装备等级, 强化到, 已鉴定, 穿着, 上锁]。人物 25 级（第 3 段位）
const SEED_PLAN := [
	["badge", 4, "assault", 24, 16, true, true, true], ["badge", 3, "assault", 22, 8, true, false, false], ["badge", 2, "bladedance", 20, 4, true, false, false],
	["badge", 1, "", 18, 4, true, false, false], ["badge", 0, "", 15, 0, true, false, false], ["badge", 3, "chant", 26, 0, false, false, false],
	["glove", 4, "bladedance", 25, 12, true, true, false], ["glove", 3, "ironfist", 23, 8, true, false, false], ["glove", 2, "assault", 21, 0, true, false, false],
	["glove", 1, "", 20, 0, true, false, false], ["glove", 0, "", 12, 0, true, false, false],
	["watch", 4, "assault", 25, 20, true, true, false], ["watch", 3, "bladedance", 24, 12, true, false, false], ["watch", 2, "chant", 22, 8, true, false, false],
	["watch", 2, "assault", 20, 0, true, false, false], ["watch", 1, "", 19, 0, true, false, false], ["watch", 0, "", 10, 0, true, false, false],
	["watch", 3, "assault", 32, 0, true, false, false],
	["core", 3, "assault", 24, 8, true, true, false], ["core", 3, "symbiosis", 23, 4, true, false, false], ["core", 2, "bulwark", 21, 0, true, false, false],
	["core", 1, "", 18, 0, true, false, false], ["core", 0, "", 9, 0, true, false, false], ["core", 4, "assault", 25, 0, false, false, false],
	["goggle", 4, "assault", 25, 8, true, false, false], ["goggle", 3, "bladedance", 22, 4, true, false, false], ["goggle", 2, "scavenger", 21, 0, true, false, false],
	["goggle", 1, "", 17, 0, true, false, false], ["goggle", 0, "", 8, 0, true, false, false],
]

var ui: Control
var pg: Control
var layer: CanvasLayer
var fails := 0
var _dir := ""
var _tag := ""
var _play := false
var _soak := 0.0
var _inh_a := "hualong"    # 本命（0 份）
var _inh_b := ""           # 另一枚能吃的（2 份）
var _inh_c := ""           # 没开放的（1 份）
var _inh_d := ""           # 有过、0 份、不是本命（格子里不列）


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--bay-test") or not args.has("--new-prep") or not _has_tag(args):
		push_error("要带 --bay-test --new-prep --profile-tag=bay（新页读真存档：只许动测试存档）")
		quit(1)
		return
	for a: String in args:
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--soak="):
			_soak = float(a.substr(7))
		elif not a.begins_with("--") and _dir == "":
			_dir = a
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://_shots/preview")
	DirAccess.make_dir_recursive_absolute(_dir)
	if args.has("--web-fonts"):
		UiStyle.force_bundled = true
	if args.has("--lite"):
		Vfx.lite = true
	_play = args.has("--play")
	_build_scene.call_deferred()


func _has_tag(args: PackedStringArray) -> bool:
	for a: String in args:
		if a.begins_with("--profile-tag="):
			return true
	return false


## 测试存档：人物 25 级、灵石够鉴定；装备全清掉按 SEED_PLAN 重铺（随机数定种，每次一样）
func seed_profile() -> void:
	var d := Profile.data()
	d["realm"] = 2
	d["lv"] = 25
	d["xp"] = 0.0
	d["lingshi"] = 3000000
	d["live"] = null
	var keep: Array = []
	for v: Variant in d["stash"]:
		if not (v is Dictionary and Gear.is_gear(v)):
			keep.append(v)
	d["stash"] = keep
	d["gear"] = []
	var g := RandomNumberGenerator.new()
	g.seed = 20261210
	for p: Array in SEED_PLAN:
		var it: Dictionary
		if bool(p[5]):
			it = Gear.make_identified(int(p[1]), str(p[0]), str(p[2]), int(p[3]), g)
			if int(p[4]) > 0:
				Gear.add_exp(it, Gear.exp_to(it, int(p[4])), g)
		else:
			it = Gear.make(int(p[1]), str(p[0]), str(p[2]), int(p[3]), false, g)
		it["lk"] = bool(p[7])
		(d["gear"] if bool(p[6]) else d["stash"]).append(it)
	seed_inherit(d)
	Profile.save()
	say("测试存档：%d 件装备（身上 %d），人物 Lv.%d，灵石 %d；传承 本命 %s、可吃 %s、未开放 %s、没灵丹 %s" % [SEED_PLAN.size(), (d["gear"] as Array).size(),
			int(d["lv"]), int(d["lingshi"]), _inh_a, _inh_b, _inh_c, _inh_d])


## 传承：本命化龙（0 份、熟练 Lv12、觉醒 2）+ 另一枚能吃的（2 份）+ 一枚没开放的（1 份）+ 一枚 0 份的（不列）。整块 inherit 换掉，granted 置真（不发见面礼）
func seed_inherit(d: Dictionary) -> void:
	for e: Dictionary in Defs.ROSTER:
		var id := str(e["id"])
		if id == _inh_a:
			continue
		if Defs.playable(id):
			if _inh_b == "":
				_inh_b = id
		elif _inh_c == "":
			_inh_c = id
		elif _inh_d == "":
			_inh_d = id
	var own := {_inh_a: {"n": 3, "cnt": 0, "perm": false, "lv": 12, "xp": 0.0, "aw": 2, "new": false}}
	if _inh_b != "":
		own[_inh_b] = {"n": 2, "cnt": 2, "perm": false, "lv": 3, "xp": 0.0, "aw": 0, "new": false}
	if _inh_c != "":
		own[_inh_c] = {"n": 1, "cnt": 1, "perm": false, "lv": 1, "xp": 0.0, "aw": 0, "new": true}
	if _inh_d != "":
		own[_inh_d] = {"n": 1, "cnt": 0, "perm": false, "lv": 1, "xp": 0.0, "aw": 0, "new": false}
	d["inherit"] = {"v": Store.V, "owned": own, "bound": _inh_a, "eq": _inh_a, "granted": true, "shard_k": Defs.SHARD_K}
	Store.data()


func inh_n() -> int:
	return (1 if _inh_b != "" else 0) + (1 if _inh_c != "" else 0) + 1


## 传承那一段跑完以后格子里该有几枚：本命换成了 b，化龙 0 份又不是本命了 → 不列
func inh_n_after() -> int:
	return inh_n() - (1 if _inh_b != "" else 0)


func _build_scene() -> void:
	seed_profile()
	# 一片假场景（壳要拍它当底；新页的星空会整块盖住）
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.66, 0.82)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	_run.call_deferred()


func say(s: String) -> void:
	print("[bay] " + s)


func check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("[bay] %s %s%s" % ["通过" if ok else "不通过", what, ("｜" + detail) if detail != "" else ""])


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	var path := _dir.path_join("bay%s_%s.jpg" % [_tag, name])
	img.save_jpg(path, 0.9)
	print("[bay] saved ", path, " ", img.get_size())


## 走真入口开备战页（壳的 open：暂停树、放鼠标，关掉恢复）
func open_page() -> void:
	ui = (load(UI) as GDScript).call("open", layer, "prep")
	pg = ui.get("page")


func toast_text() -> String:
	var l: Variant = ui.get("_toast_lab") if is_instance_valid(ui) else null
	return (l as Label).text if l is Label else ""


func data() -> RefCounted:
	return pg.get("data")


## 试玩：界面被「返回」关掉后，中间出一个按钮再打开
func _offer_reopen() -> void:
	ui.connect("closed", func() -> void:
		var b := Button.new()
		b.text = "  界面已关掉（返回正常）· 点这里再打开备战页  "
		b.add_theme_font_override("font", VK.body())
		b.add_theme_font_size_override("font_size", 30)
		b.size = b.get_minimum_size()
		layer.add_child(b)
		b.position = (Vector2(root.size) - b.size) * 0.5
		b.pressed.connect(func() -> void:
			b.queue_free()
			open_page()
			_offer_reopen()))


## 数 sec 秒里跑了几帧（墙钟）
func measure_fps(sec: float) -> float:
	var t0 := Time.get_ticks_usec()
	var n := 0
	while float(Time.get_ticks_usec() - t0) < sec * 1000000.0:
		await process_frame
		n += 1
	return float(n) / (float(Time.get_ticks_usec() - t0) / 1000000.0)


func idle(max_sec := 3.0) -> void:
	var t := 0.0
	while is_instance_valid(pg) and bool(pg.call("busy")) and t < max_sec:
		await wait(0.05)
		t += 0.05
	await wait(0.15)


func _run() -> void:
	open_page()
	check("走真入口开的是新页", is_instance_valid(pg) and (pg.get_script() as Script).resource_path == PAGE, str(pg.get_script().resource_path) if is_instance_valid(pg) else "没有页")
	if _play:
		say("试玩模式：窗口开着，自己点。关窗口结束。")
		_offer_reopen()
		return
	# 隐藏窗口刚起来时一秒只有几帧（首帧编译着色器），进场动画会卡在半路：等够墙钟时间，再等够帧数
	await wait(2.6)
	for _i in 90:
		await process_frame
	if _soak > 0.0:
		await soak(_soak)
		say("结论：%s（%d 项不通过）" % ["全部通过" if fails == 0 else "有不通过", fails])
		quit(1 if fails > 0 else 0)
		return
	say("帧率 %d" % Engine.get_frames_per_second())
	await shot("1_overview")
	check("一进来是总览", str(pg.call("state")) == "overview", str(pg.call("state")))
	check("轨道上六颗球（五个部位 + 传承）", int((pg.get("_stage") as Object).call("count")) == 6)
	check("传承那颗是本命传承", str(pg.call("worn_uid", "inherit")) == "inh:" + _inh_a, str(pg.call("worn_uid", "inherit")))
	var ov: Array = pg.call("ui_overlaps")
	check("总览各块不重叠（顶栏 / 页签 / 属性 / 五颗球）", ov.is_empty(), str(ov))
	var p0 := int(pg.call("power_shown"))
	var pw_real := int(data().call("power"))
	check("战力有数、和存档算的一样", p0 > 0 and p0 == pw_real, "%d / %d" % [p0, pw_real])
	var rows: Array = data().call("stats")
	check("属性面板有行（生命 / 攻击 / 防御 / 暴击……）", rows.size() >= 7, str(rows.size()))
	say("属性：" + ", ".join(rows.map(func(r: Dictionary) -> String: return "%s %s %s" % [r["name"], r["val"], r["add"]])))
	var sets: Array = data().call("active_sets")
	check("身上三件突击 → 突击 2 件套生效", sets.size() >= 1 and str((sets[0] as Dictionary)["name"]) == "突击", str(sets))

	# ---- 点腕表：聚焦
	pg.call("focus", "watch")
	var ftr: Array = []
	var marks := [0.35, 0.7]
	var t1 := Time.get_ticks_msec()
	while bool(pg.call("busy")) and Time.get_ticks_msec() - t1 < 3000:
		await process_frame
		var fu := float(pg.get("_fu"))
		ftr.append("%d:%.2f" % [Time.get_ticks_msec() - t1, fu])
		if not marks.is_empty() and fu >= float(marks[0]):
			await shot("2_focus_%d" % int(float(marks[0]) * 100.0))
			marks.pop_front()
	say("聚焦逐帧进度：" + " ".join(ftr))
	await idle()
	await shot("3_detail_watch")
	check("聚焦后进详情页", str(pg.call("state")) == "detail")
	check("详情页是腕表", str(pg.call("detail_slot")) == "watch")
	var de: Array = pg.call("ui_overlaps")
	check("详情页各块不重叠（左格子 / 中间大球 / 右卡）", de.is_empty(), str(de))
	var worn0 := str(pg.call("worn_uid", "watch"))
	check("默认选中身上那件", str(pg.call("sel_uid")) == worn0 and worn0 != "", worn0)
	check("身上那件的按钮是「卸下」", str(pg.call("action_text")) == "卸下", str(pg.call("action_text")))

	# ---- 选一件别的（已鉴定、等级够），装备
	var other := ""
	var too_high := ""
	for it: Dictionary in data().call("list", "watch"):
		var u := str(it["uid"])
		if u == worn0 or Gear.unid(it):
			continue
		if Gear.ilv(it) > 25:
			too_high = u
		elif other == "":
			other = u
	pg.call("select", other)
	await wait(0.5)
	check("选中别的一件，按钮变「装备」", str(pg.call("action_text")) == "装备", str(pg.call("action_text")))
	pg.call("press_action")
	await wait(0.35)
	await shot("4_equip")
	check("装备之后身上是这件（存档里）", str(Profile.worn("watch").get("uid", "")) == other, other)
	check("按钮变「卸下」", str(pg.call("action_text")) == "卸下")

	# ---- 等级不够的那件：按钮带「要 Lv.32」，点了穿不上、弹提示
	pg.call("select", too_high)
	await wait(0.5)
	var sub := str((pg.get("_act") as Button).get("sub"))
	check("等级不够的那件按钮下写要几级", sub.contains("32"), sub)
	await shot("4b_need_lv")
	pg.call("press_action")
	await wait(0.3)
	check("等级不够穿不上", str(Profile.worn("watch").get("uid", "")) == other)
	check("弹了「等级不够」的提示", toast_text().contains("等级"), toast_text())

	# ---- 换到核心：鉴定那件未鉴定的传说
	(((pg.get("_types") as Dictionary)["core"]) as Button).emit_signal("pressed")
	await wait(0.6)
	var unid_uid := ""
	for it: Dictionary in data().call("list", "core"):
		if Gear.unid(it):
			unid_uid = str(it["uid"])
	pg.call("select", unid_uid)
	await wait(0.5)
	await shot("4c_unid")
	check("未鉴定的按钮是「鉴定」", str(pg.call("action_text")) == "鉴定", str(pg.call("action_text")))
	var ls0 := Profile.lingshi()
	var cost := Gear.ident_cost(data().call("find", unid_uid))
	pg.call("press_action")
	await wait(0.5)
	await shot("4d_identified")
	var it_c: Dictionary = data().call("find", unid_uid)
	check("鉴定出词条了", not Gear.unid(it_c) and str(it_c.get("main", "")) != "", str(it_c.get("main", "")))
	check("扣了鉴定的灵石", Profile.lingshi() == ls0 - cost, "%d → %d（%d）" % [ls0, Profile.lingshi(), cost])
	check("鉴定完按钮变「装备」", str(pg.call("action_text")) == "装备", str(pg.call("action_text")))

	# ---- 换部位：护目镜（开局空着）
	var tb: Button = (pg.get("_types") as Dictionary)["goggle"]
	tb.emit_signal("pressed")
	var us_trace: Array = []
	var t0 := Time.get_ticks_msec()
	var shot_mid := false
	while Time.get_ticks_msec() - t0 < 700:
		await process_frame
		var su := float((pg.get("_big") as Control).get("swap_u"))
		us_trace.append("%d:%.2f" % [Time.get_ticks_msec() - t0, su])
		if not shot_mid and su > 0.3:
			shot_mid = true
			await shot("5_switch_mid")
	say("换部位逐帧 swap_u：" + " ".join(us_trace))
	check("换部位有过渡动画（swap_u 从 0 走到 1）", shot_mid and is_equal_approx(float((pg.get("_big") as Control).get("swap_u")), 1.0))
	await shot("6_detail_goggle")
	check("换到护目镜", str(pg.call("detail_slot")) == "goggle")
	check("护目镜空着，选中的那件按钮是「装备」", str(pg.call("action_text")) == "装备", str(pg.call("action_text")))
	pg.call("press_action")
	await wait(0.4)
	check("护目镜装上了（存档里）", not Profile.worn("goggle").is_empty())

	# ---- 传承页签
	await inherit_part()

	# ---- 顶栏返回：回总览（不是关界面）
	var back_btn: Button = ui.get("_back")
	back_btn.emit_signal("pressed")
	await wait(0.35)
	await shot("7_back_mid")
	await idle()
	await wait(0.8)
	await shot("8_overview_after")
	say("总览稳定后帧率：%.1f" % await measure_fps(2.0))
	check("顶栏返回回到总览", str(pg.call("state")) == "overview" and is_instance_valid(ui) and ui.is_inside_tree())
	var p1 := int(pg.call("power_shown"))
	check("换了装备战力跟着变", p1 != p0 and p1 == int(data().call("power")), "%d → %d" % [p0, p1])

	# ---- 聚焦途中按返回：不丢、不关界面，动画完了自己回总览
	pg.call("focus", "badge")
	await wait(0.3)
	back_btn.emit_signal("pressed")
	await idle()
	await idle()
	await wait(0.3)
	check("聚焦途中按返回：动画完了回到总览、界面还开着", str(pg.call("state")) == "overview" and is_instance_valid(ui) and not bool(ui.get("_closing")), str(pg.call("state")))

	# ---- 仓库
	pg.call("show_tab", "stash")
	await wait(0.7)
	await shot("9_stash")
	say("仓库帧率：%.1f" % await measure_fps(1.5))
	check("切到仓库", str(pg.call("state")) == "stash")
	var so: Array = pg.call("ui_overlaps")
	check("仓库各块不重叠", so.is_empty(), str(so))
	var st_tiles: Array = pg.get("_st_tiles")
	check("仓库里是存档的全部装备 + 传承（化龙换下来 0 份了、不列）", st_tiles.size() == SEED_PLAN.size() + inh_n_after(), "%d / %d" % [st_tiles.size(), SEED_PLAN.size() + inh_n_after()])
	if st_tiles.size() > 6:
		var t: Button = st_tiles[6]
		t.emit_signal("pressed")
		await wait(0.25)
		await shot("10_stash_fly_mid")
		await idle()
		await wait(0.3)
		await shot("11_detail_from_stash")
		check("仓库点一件进它的详情", str(pg.call("state")) == "detail")
		if str(pg.call("state")) == "detail":
			back_btn.emit_signal("pressed")
			await idle()
			await wait(0.4)
		check("详情返回回仓库", is_instance_valid(pg) and str(pg.call("state")) == "stash")
	# ---- 仓库的「传承」筛选
	((pg.get("_chips") as Dictionary)["inherit"] as Button).emit_signal("pressed")
	await wait(0.5)
	await shot("12_stash_inherit")
	check("仓库「传承」筛选只列传承", (pg.get("_st_tiles") as Array).size() == inh_n_after(), "%d / %d" % [(pg.get("_st_tiles") as Array).size(), inh_n_after()])
	check("没有「旧版备战」页签了", not (pg.get("_tabs") as Dictionary).has("classic") and (pg.get("_tabs") as Dictionary).size() == 2)
	# ---- 分解
	await salvage_part()
	# ---- 仓库里按返回 = 关界面
	back_btn.emit_signal("pressed")
	await wait(0.8)
	check("仓库按返回关掉界面", not is_instance_valid(ui) or not ui.is_inside_tree() or bool(ui.get("_closing")))
	say("结论：%s（%d 项不通过）" % ["全部通过" if fails == 0 else "有不通过", fails])
	quit(1 if fails > 0 else 0)


## 传承页签：本命 = 养成；吃下另一枚（确认替换）；没开放的点不了；没灵丹的吃不下；养成开传承界面再关回来
func inherit_part() -> void:
	((pg.get("_types") as Dictionary)["inherit"] as Button).emit_signal("pressed")
	await wait(0.7)
	await shot("6b_inherit")
	check("换到传承", str(pg.call("detail_slot")) == "inherit")
	check("传承格子 = 有灵丹的 + 本命（0 份的不列）", (pg.get("_tiles") as Array).size() == inh_n(), "%d / %d" % [(pg.get("_tiles") as Array).size(), inh_n()])
	check("默认选中本命，按钮「养成」", str(pg.call("sel_uid")) == "inh:" + _inh_a and str(pg.call("action_text")) == "养成", "%s %s" % [pg.call("sel_uid"), pg.call("action_text")])
	var de: Array = pg.call("ui_overlaps")
	check("传承详情各块不重叠", de.is_empty(), str(de))
	if _inh_b != "":
		pg.call("select", "inh:" + _inh_b)
		await wait(0.5)
		check("别的一枚按钮「吃下」", str(pg.call("action_text")) == "吃下", str(pg.call("action_text")))
		pg.call("press_action")
		await wait(0.5)
		await shot("6c_bind_confirm")
		check("要替换本命：先弹确认、本命还没换", Store.bound_id_raw() == _inh_a and is_instance_valid(ui.get("_modal")))
		var yes := _find_button(ui.get("_modal") as Node, "吃下替换")
		check("确认框上有「吃下替换」", yes != null)
		if yes != null:
			yes.emit_signal("pressed")
		await wait(0.6)
		await shot("6d_bound")
		check("确认后本命换成这枚、灵丹少一份", Store.bound_id_raw() == _inh_b and Store.cnt(_inh_b) == 1, "%s ×%d" % [Store.bound_id_raw(), Store.cnt(_inh_b)])
		check("吃下后按钮变「养成」", str(pg.call("action_text")) == "养成", str(pg.call("action_text")))
		check("弹了「本命传承」", toast_text().contains("本命"), toast_text())
	if _inh_c != "":
		pg.call("select", "inh:" + _inh_c)
		await wait(0.5)
		await shot("6e_closed")
		check("没开放的按钮「传承未启」", str(pg.call("action_text")) == "传承未启", str(pg.call("action_text")))
		pg.call("press_action")
		await wait(0.3)
		check("点了弹「未启」、本命不变", toast_text().contains("未启") and Store.bound_id_raw() != _inh_c, toast_text())
	# 化龙现在 0 份、又不是本命了：格子不当场重排，还在；按钮「吃下」、小字没有灵丹，点了吃不下
	if _inh_b != "":
		pg.call("select", "inh:" + _inh_a)
		await wait(0.5)
		check("0 份的老本命按钮「吃下」、小字写没有灵丹", str(pg.call("action_text")) == "吃下" and str((pg.get("_act") as Button).get("sub")).contains("没有"), str((pg.get("_act") as Button).get("sub")))
		pg.call("press_action")
		await wait(0.3)
		check("没灵丹吃不下", Store.bound_id_raw() == _inh_b and toast_text().contains("灵丹"), toast_text())
	# 养成：开传承界面（壳藏起来），关掉回来
	pg.call("select", str(pg.call("worn_uid", "inherit")))
	await wait(0.5)
	pg.call("press_action")
	await wait(1.2)
	var g: Variant = pg.call("grow_ui")
	check("「养成」开了传承界面、备战壳藏起来", g is Control and not ui.visible)
	await shot("6f_grow")
	if g is Control:
		(g as Control).call("close")
		await wait(0.8)
	check("关掉传承界面回到备战传承详情", pg.call("grow_ui") == null and ui.visible and str(pg.call("state")) == "detail" and str(pg.call("detail_slot")) == "inherit")


## 分解：批量（仓库）+ 单件（详情）+ 详情进批量。碎片走 InheritStore 的五阶余额
func salvage_part() -> void:
	var d := data()
	# 锁一件仓库里的普通装备：批量里压暗、选不了
	var locked := ""
	for v: Variant in Profile.stash():
		if v is Dictionary and Gear.is_gear(v) and Gear.q_of(v) == 0 and locked == "":
			locked = str((v as Dictionary)["uid"])
			(v as Dictionary)["lk"] = true
	Profile.save()
	pg.call("refresh")
	((pg.get("_bulk_btn")) as Button).emit_signal("pressed")
	await wait(0.6)
	await shot("13_batch")
	check("仓库「批量分解」进批量", bool(pg.call("batch_on")) and (pg.get("_sbar") as Control).visible and not (pg.get("_bulk_btn") as Control).visible)
	check("批量里筛选回到「全部」、「传承」筛选藏起来", str(pg.get("_st_filter")) == "all" and not ((pg.get("_chips") as Dictionary)["inherit"] as Control).visible)
	var tiles: Array = pg.get("_st_tiles")
	var want_n := (d.call("salvage_list", "all") as Array).size()
	var has_bad := false
	var dim_n := 0
	for t: Object in tiles:
		var it: Dictionary = t.get("it")
		if str(it.get("kind", "")) == "inh" or bool(d.call("is_worn", it)):
			has_bad = true
		if bool(t.get("dim")):
			dim_n += 1
	check("批量格子 = 仓库里没穿着的装备（没有传承、没有身上的）", tiles.size() == want_n and not has_bad, "%d / %d" % [tiles.size(), want_n])
	check("上了锁的那件压暗", dim_n == 1, str(dim_n))
	var so: Array = pg.call("ui_overlaps")
	check("批量分解各块不重叠", so.is_empty(), str(so))
	# 一键全选普通 → 再按全取消
	var q0: Array = []
	var q1: Array = []
	for t: Object in tiles:
		var it2: Dictionary = t.get("it")
		if bool(t.get("dim")):
			continue
		if Gear.q_of(it2) == 0:
			q0.append(str(it2["uid"]))
		elif Gear.q_of(it2) == 1:
			q1.append(str(it2["uid"]))
	pg.call("quick_pick", 0)
	await wait(0.2)
	check("一键全选「普通」= 没上锁的普通都勾上", (pg.call("picked_uids") as Array).size() == q0.size() and q0.size() > 0, "%d / %d" % [(pg.call("picked_uids") as Array).size(), q0.size()])
	check("「分解」按钮写件数", (pg.get("_sb_go") as Button).text == "分解 %d 件" % q0.size(), (pg.get("_sb_go") as Button).text)
	var icons_on := 0
	for ic: Control in (pg.get("_sb_icons") as Array):
		if ic.visible:
			icons_on += 1
	check("底栏出凡阶碎片的图标", icons_on == 1 and ((pg.get("_sb_icons") as Array)[0] as Control).visible, str(icons_on))
	pg.call("quick_pick", 0)
	await wait(0.2)
	check("再按一下「普通」全取消", (pg.call("picked_uids") as Array).is_empty())
	pg.call("quick_pick", 0)
	pg.call("quick_pick", 1)
	pg.call("toggle_pick", locked)
	await wait(0.3)
	check("上了锁的点了选不上、弹提示", not (pg.call("picked_uids") as Array).has(locked) and toast_text().contains("锁"), toast_text())
	var ids: Array = pg.call("picked_uids")
	check("普通 + 精良都勾上", ids.size() == q0.size() + q1.size(), "%d / %d" % [ids.size(), q0.size() + q1.size()])
	await shot("14_batch_picked")
	var want: Array = d.call("salvage_sum", ids)
	# 独立按表算一遍：普通 1 片、精良 3 片（都是凡阶），强化每 4 级多 1 片
	var exp0 := 0
	for u: Variant in ids:
		var it5: Dictionary = d.call("find", str(u))
		exp0 += (1 if Gear.q_of(it5) == 0 else 3) + floori(float(Gear.lv(it5)) / 4.0)
	var sh0: Array = Store.shard_arr()
	pg.call("press_batch")
	await wait(0.4)
	await shot("15_batch_confirm")
	check("批量分解先弹确认、还没分", bool(ui.call("modal_open")) and not (d.call("find", str(ids[0])) as Dictionary).is_empty())
	ui.call("press_confirm")
	await wait(0.8)
	await shot("16_batch_done")
	var gone := true
	for u: Variant in ids:
		if not (d.call("find", str(u)) as Dictionary).is_empty():
			gone = false
	check("确认后选上的装备都没了", gone)
	var sh1: Array = Store.shard_arr()
	var add_ok := true
	for t2 in 5:
		if int(sh1[t2]) - int(sh0[t2]) != int(want[t2]):
			add_ok = false
	check("碎片按表加上了（普通 / 精良 → 凡阶）", add_ok and int(want[0]) == exp0 and int(want[1]) + int(want[2]) + int(want[3]) + int(want[4]) == 0, "%s → %s 应加 %s（按表 凡阶 %d）" % [str(sh0), str(sh1), str(want), exp0])
	check("上了锁的那件还在", not (d.call("find", locked) as Dictionary).is_empty())
	check("分完还在批量里、选择清空、弹了提示", bool(pg.call("batch_on")) and (pg.call("picked_uids") as Array).is_empty() and toast_text().contains("分解了"), toast_text())
	# 返回 = 退出批量（不关界面）
	var back_btn: Button = ui.get("_back")
	back_btn.emit_signal("pressed")
	await wait(0.4)
	check("批量里按返回 = 退出批量、界面还开着", not bool(pg.call("batch_on")) and str(pg.call("state")) == "stash" and is_instance_valid(ui) and not bool(ui.get("_closing")))
	# ---- 单件：仓库点一件稀有（没穿、没锁）进详情
	var rare := ""
	var rare_i := -1
	var st_tiles: Array = pg.get("_st_tiles")
	for k in st_tiles.size():
		var it3: Dictionary = (st_tiles[k] as Object).get("it")
		if str(it3.get("kind", "")) != "inh" and Gear.q_of(it3) == 2 and not bool(d.call("is_worn", it3)) and not Gear.locked(it3):
			rare = str(it3["uid"])
			rare_i = k
			break
	check("仓库里有一件稀有能拿来分", rare != "")
	if rare == "":
		return
	var rare_slot := Gear.slot_of(d.call("find", rare))
	(st_tiles[rare_i] as Button).emit_signal("pressed")
	await idle()
	await wait(0.3)
	var svw: Dictionary = d.call("salvage_view", d.call("find", rare))
	check("点进它的详情、「装备」左边有「分解」、卡上写分解可得灵阶碎片", str(pg.call("state")) == "detail" and str(pg.call("salvage_text")) == "分解"
			and str(svw["sub"]).contains("灵阶碎片"), str(svw["sub"]))
	var de: Array = pg.call("ui_overlaps")
	check("详情加了「分解」各块不重叠", de.is_empty(), str(de))
	await shot("17_detail_salvage")
	var y: Array = d.call("salvage_yield", d.call("find", rare))
	var sh2: Array = Store.shard_arr()
	pg.call("press_salvage")
	await wait(0.4)
	await shot("18_salvage_confirm")
	check("稀有的先问一句", bool(ui.call("modal_open")) and not (d.call("find", rare) as Dictionary).is_empty())
	ui.call("press_confirm")
	await wait(0.25)
	await shot("19_salvage_fly")
	await wait(0.6)
	var sh3: Array = Store.shard_arr()
	check("确认后这件没了、灵阶碎片 +%d" % int(y[1]), (d.call("find", rare) as Dictionary).is_empty() and int(y[0]) == 1 and int(sh3[1]) - int(sh2[1]) == int(y[1]),
			"%s → %s" % [str(sh2), str(sh3)])
	check("选中挪到同部位的另一件、还在详情", str(pg.call("state")) == "detail" and str(pg.call("sel_uid")) != rare and str(pg.call("sel_uid")) != ""
			and str(pg.call("detail_slot")) == rare_slot, str(pg.call("sel_uid")))
	# 同部位还有精良就直接分（不问）——上面批量把普通 / 精良都分了，这里现铺一件
	var g := RandomNumberGenerator.new()
	g.seed = 5
	var it4 := Gear.make_identified(1, rare_slot, "", 10, g)
	Profile.stash().append(it4)
	Profile.save()
	pg.call("refresh")
	await wait(0.2)
	pg.call("select", str(it4["uid"]))
	await wait(0.4)
	pg.call("press_salvage")
	await wait(0.3)
	check("精良、没强化的直接分（不弹确认）", not bool(ui.call("modal_open")) and (d.call("find", str(it4["uid"])) as Dictionary).is_empty())
	# 身上那件没有「分解」
	var w := str(pg.call("worn_uid", rare_slot))
	if w != "":
		pg.call("select", w)
		await wait(0.4)
		check("身上那件没有「分解」按钮", str(pg.call("salvage_text")) == "")
	# 详情左边「批量分解」：回仓库批量，筛到这个部位
	((pg.get("_lbulk")) as Button).emit_signal("pressed")
	await idle()
	await wait(0.4)
	await shot("20_batch_from_detail")
	check("详情「批量分解」回到仓库批量、筛到这个部位", str(pg.call("state")) == "stash" and bool(pg.call("batch_on")) and str(pg.get("_st_filter")) == rare_slot,
			"%s %s %s" % [pg.call("state"), pg.call("batch_on"), pg.get("_st_filter")])
	pg.call("exit_batch")
	await wait(0.3)


func _find_button(n: Node, txt: String) -> Button:
	if n == null:
		return null
	if n is Button and (n as Button).text.contains(txt):
		return n as Button
	for c in n.get_children():
		var b := _find_button(c, txt)
		if b != null:
			return b
	return null


# ====================================================================
# 压力：随机乱点，查卡死
# ====================================================================

func soak(sec: float) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = 77
	var back_btn: Button = ui.get("_back")
	var slots: Array = ["badge", "glove", "watch", "core", "goggle", "inherit"]
	var t0 := Time.get_ticks_msec()
	var n := 0
	var acts := {}
	var max_busy := 0.0
	var max_at := ""
	var bad: Array = []
	var settles := 0
	var log: Array = []
	# 窗口收到的真键鼠（隐藏窗口抢了焦点时会收到别处敲的键）：记下来，免得误判成页的毛病
	root.window_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
			say("！！窗口收到真输入：%s" % e.as_text()))
	while float(Time.get_ticks_msec() - t0) < sec * 1000.0:
		n += 1
		if not is_instance_valid(pg) or not is_instance_valid(ui) or bool(ui.get("_closing")):
			bad.append("第 %d 步前页已经没了 / 界面关了｜最近：%s" % [n, " ".join(log)])
			break
		var st := str(pg.call("state"))
		var busy := bool(pg.call("busy"))
		var a := ""
		var roll := g.randi() % 14
		# 批量分解里一半时间就在批量里点（不然十几步才轮到一次，选格子 / 全选 / 分解几乎测不到）
		if st == "stash" and bool(pg.call("batch_on")) and g.randf() < 0.5:
			roll = 12
		match roll:
			0, 1:
				a = "focus"
				pg.call("focus", slots[g.randi() % slots.size()])
			2, 3:
				# 返回：详情里 / 动画中 / 批量分解里才按（总览、普通仓库里按 = 关界面，留到最后测）
				if st == "detail" or busy or bool(pg.call("batch_on")):
					a = "back"
					back_btn.emit_signal("pressed")
			4:
				a = "tab"
				((pg.get("_tabs") as Dictionary)["stash" if g.randf() < 0.5 else "gear"] as Button).emit_signal("pressed")
			5:
				if st == "detail":
					a = "type"
					((pg.get("_types") as Dictionary)[slots[g.randi() % slots.size()]] as Button).emit_signal("pressed")
			6:
				var tl: Array = pg.get("_tiles")
				if st == "detail" and not tl.is_empty():
					a = "tile"
					(tl[g.randi() % tl.size()] as Button).emit_signal("pressed")
			7:
				# 「养成」会开传承界面（壳藏起来）：乱点里不按它；「吃下」要替换本命时弹的确认框不点（留着，下一个盖掉）
				if st == "detail" and str(pg.call("action_text")) != "养成":
					a = "action"
					pg.call("press_action")
			8:
				var sl: Array = pg.get("_st_tiles")
				if st == "stash" and not sl.is_empty():
					a = "stash_tile"
					(sl[g.randi() % sl.size()] as Button).emit_signal("pressed")
			9:
				if st == "stash":
					a = "chip"
					var ch: Dictionary = pg.get("_chips")
					(ch.values()[g.randi() % ch.size()] as Button).emit_signal("pressed")
			10:
				# Esc（和顶栏返回同一条路；总览 / 仓库里不按）
				if st == "detail" or busy:
					a = "esc"
					var ev := InputEventAction.new()
					ev.action = "ui_cancel"
					ev.pressed = true
					pg.call("_unhandled_input", ev)
			11:
				# 仓库：进 / 出批量分解
				if st == "stash":
					a = "batch"
					if bool(pg.call("batch_on")):
						(pg.get("_sb_quit") as Button).emit_signal("pressed")
					else:
						(pg.get("_bulk_btn") as Button).emit_signal("pressed")
			12:
				# 批量里：勾一格 / 品质全选 / 按「分解」（确认框一半点确认、一半留着）
				if st == "stash" and bool(pg.call("batch_on")):
					var r := g.randf()
					var sl2: Array = pg.get("_st_tiles")
					if r < 0.45 and not sl2.is_empty():
						a = "pick"
						(sl2[g.randi() % sl2.size()] as Button).emit_signal("pressed")
					elif r < 0.75:
						a = "quick"
						pg.call("quick_pick", g.randi() % 3)
					else:
						a = "salvage_n"
						pg.call("press_batch")
						if bool(ui.call("modal_open")) and g.randf() < 0.5:
							ui.call("press_confirm")
			13:
				# 详情：分解这件（确认框一半点确认）/ 左边「批量分解」
				if st == "detail":
					if g.randf() < 0.6:
						a = "salvage_1"
						pg.call("press_salvage")
						if bool(ui.call("modal_open")) and g.randf() < 0.5:
							ui.call("press_confirm")
					else:
						a = "lbulk"
						(pg.get("_lbulk") as Button).emit_signal("pressed")
		if a != "":
			acts[a] = int(acts.get(a, 0)) + 1
		log.append("%d:%s@%s%s→%s%s" % [n, a, st, "*" if busy else "", str(pg.call("state")), "*" if bool(pg.call("busy")) else ""])
		if log.size() > 10:
			log.pop_front()
		if bool(ui.get("_closing")):
			bad.append("第 %d 步（%s）一按就关了界面｜最近：%s" % [n, a, " ".join(log)])
			break
		var wt := g.randf_range(0.0, 0.45)
		var tw0 := Time.get_ticks_msec()
		var closed_mid := false
		while float(Time.get_ticks_msec() - tw0) < wt * 1000.0:
			await process_frame
			if not is_instance_valid(ui) or bool(ui.get("_closing")):
				closed_mid = true
				break
		var bt := float(pg.get("_busy_t")) if is_instance_valid(pg) else 0.0
		if bt > max_busy:
			max_busy = bt
			max_at = str(log.back()) if not log.is_empty() else ""
		if closed_mid:
			bad.append("第 %d 步（%s）之后 %d 毫秒界面自己关了（页 %s）｜最近：%s" % [n, a, Time.get_ticks_msec() - tw0,
					str(pg.call("state")) + ("*" if bool(pg.call("busy")) else "") if is_instance_valid(pg) else "没了", " ".join(log)])
			break
		# 每 10 步等动画停下，核对一遍
		if n % 10 == 0:
			await idle(5.0)
			await wait(0.6)
			if not is_instance_valid(pg) or bool(ui.get("_closing")):
				bad.append("第 %d 步后等动画时页没了 / 界面关了｜最近：%s" % [n, " ".join(log)])
				break
			if bool(pg.call("busy")):
				bad.append("第 %d 步：动画锁 5 秒没解开（%s）" % [n, str(pg.call("state"))])
			var why := _layout_bad()
			if why != "":
				bad.append("第 %d 步：%s" % [n, why])
			if float(pg.get("_busy_t")) == 0.0 and settles < 1 and bad.size() > 0:
				settles += 1
				await shot("soak_bad")
	say("压力：%.0f 秒 %d 步，动作 %s，最长动画锁 %.2f 秒（%s）" % [sec, n, str(acts), max_busy, max_at])
	check("乱点期间各块显隐 / 位置都对、没卡死", bad.is_empty(), "; ".join(bad.slice(0, 6)))
	check("动画锁没超过 1.5 秒（没走到强制收尾）", max_busy <= 1.5, "%.2f" % max_busy)
	if not is_instance_valid(pg):
		return
	# ---- 最后：不管在哪个状态，按返回最多四下关掉界面
	await idle(5.0)
	var final_st := str(pg.call("state"))
	var presses := 0
	while presses < 4 and is_instance_valid(ui) and not bool(ui.get("_closing")):
		presses += 1
		back_btn.emit_signal("pressed")
		await idle(5.0)
		await wait(0.2)
	await wait(0.5)
	check("乱点完从「%s」按返回 %d 下关掉界面" % [final_st, presses], not is_instance_valid(ui) or not ui.is_inside_tree() or bool(ui.get("_closing")))


## 动画停下后各块该不该在、在不在原位；对 = ""
func _layout_bad() -> String:
	var st := str(pg.call("state"))
	var home: Dictionary = pg.get("_home")
	var want := {}
	match st:
		"overview":
			want = {"_stage": true, "_stats": true, "_rail": true, "_left": false, "_card": false, "_stash": false, "_big": false}
		"stash":
			want = {"_stats": false, "_rail": true, "_left": false, "_card": false, "_stash": true, "_big": false}
		"detail":
			want = {"_stats": false, "_rail": false, "_left": true, "_card": true, "_stash": false, "_big": true}
	var out: Array = []
	for k: String in want:
		var c: Control = pg.get(k)
		if c.visible != bool(want[k]):
			out.append("%s %s %s" % [st, k, "该显示没显示" if want[k] else "该藏没藏"])
		elif c.visible:
			if c.modulate.a < 0.98:
				out.append("%s %s 半透明 %.2f" % [st, k, c.modulate.a])
			if home.has(c) and c.position.distance_to(home[c]) > 1.0:
				out.append("%s %s 不在原位 %s ≠ %s" % [st, k, str(c.position), str(home[c])])
	# 批量分解的底栏 / 右上按钮跟着批量；详情的「分解」跟着这件能不能分
	if st == "stash":
		var bo := bool(pg.call("batch_on"))
		if (pg.get("_sbar") as Control).visible != bo or (pg.get("_bulk_btn") as Control).visible == bo:
			out.append("stash 批量 %s 但底栏 %s / 右上按钮 %s" % [bo, (pg.get("_sbar") as Control).visible, (pg.get("_bulk_btn") as Control).visible])
	elif st == "detail":
		var sv: Control = pg.get("_salv")
		if sv.visible != bool(pg.get("_salv_show")):
			out.append("detail 「分解」显隐不对（%s / %s）" % [sv.visible, pg.get("_salv_show")])
		elif sv.visible and sv.position.distance_to(home.get(sv, sv.position)) > 1.0:
			out.append("detail 「分解」不在原位")
	if st == "overview":
		var sg: Control = pg.get("_stage")
		if not sg.scale.is_equal_approx(Vector2.ONE) or sg.modulate.a < 0.98:
			out.append("overview 轨道没复原 scale=%s a=%.2f" % [str(sg.scale), sg.modulate.a])
	return ", ".join(out)
