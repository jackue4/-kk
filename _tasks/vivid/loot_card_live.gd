extends SceneTree
## 大世界拾取卡实景（2026-12-29）：进涩谷，在脚边掉几件，看卡片和触屏按键 / 小地图 / 状态条压没压，再真的捡一件。
##   python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/loot_card_live.gd -- --max-lv [--touch --web-fonts] [--local] [--tag=名]
## 后半段查合并（×N）：七件一样的并成一张、同名装备不并、整叠捡、背包快满只捡得下的、超过五种时件数照样数全。
## 图 _shots/preview/lootlive_<名>_*.jpg；日志 [ll]，末行 [ll] RESULT 失败 N 项
const Items := preload("res://scripts/raid_items.gd")

var m: Node
var mgr: Node3D
var hud: Node
var p: Node3D
var tc: Node
var tag := "pc"
var touch := false
var fails := 0

var _in := false      # 进到涩谷了


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		elif a == "--touch":
			touch = true
	m = (load("res://scripts/city_boss/boss_test.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(m)
	_run.call_deferred()
	_limit(150.0, func() -> bool: return _in)      # 进图快慢看机器忙不忙，和检查分开计时


## 脚本出错协程断掉时自己退，别挂着
func _limit(secs: float, passed: Callable) -> void:
	create_timer(secs, true, false, true).timeout.connect(func() -> void:
		if not bool(passed.call()):
			say("RESULT 失败：超时")
			quit(2))


func say(s: String) -> void:
	print("[ll] ", s)


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	say(("PASS " if ok else "FAIL ") + what)


func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/lootlive_%s_%s.jpg" % [tag, n]), 0.92)
	say("图 lootlive_%s_%s" % [tag, n])


func cards() -> Array:
	return (hud.get("_loot_box") as Node).get_children()


func _run() -> void:
	await process_frame
	current_scene = m
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await wait(0.5)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var lv: Variant = m.get("level")
		if lv != null and is_instance_valid(lv) and (lv as Node).get("raid") != null and m.get("player") != null and not paused:
			mgr = (lv as Node).get("raid")
			if bool(mgr.get("running")):
				break
	if mgr == null:
		say("RESULT 失败：没进图")
		quit(1)
		return
	hud = mgr.get("hud")
	p = m.get("player")
	tc = m.get("touch")
	var ui: Object = m.get("level_ui")
	while (ui.get("_fade") as ColorRect).color.a > 0.001 or m.get("_map_loading") != null or bool(m.get("_switching")) or paused:      # 等两层载入页都收掉
		await wait(0.25)
	await wait(2.0)
	_in = true
	_limit(75.0, func() -> bool: return false)
	say("进图用了 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var at := p.global_position
	var list: Array = [Items.mat(3), Items.herb(0), Items.gear(2, 1, -1, 24), Items.herb(4), Items.mat(1)]
	for i in list.size():
		var a := TAU * float(i) / float(list.size())
		mgr.call("_drop_item", at + Vector3(cos(a), 0.0, sin(a)) * (0.4 + 0.1 * float(i)), list[i], 0.2)
	var t1 := Time.get_ticks_msec()
	while cards().size() < 3 and Time.get_ticks_msec() - t1 < 8000:
		await wait(0.1)
	await wait(1.6)
	check(cards().size() >= 3, "脚边的掉落列出 %d 张卡" % cards().size())
	await shot("cards")
	_layout()
	if cards().is_empty():
		say("RESULT 失败：没有卡片")
		quit(1)
		return
	var n := cards().size()
	if touch:
		await _tap(cards()[0] as Control)
	else:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_T
		e.keycode = KEY_T
		e.pressed = true
		Input.parse_input_event(e)
	await wait(0.8)
	check(cards().size() == n - 1, "%s捡起一件：%d → %d 张" % ["点卡" if touch else "按 T ", n, cards().size()])
	await shot("picked")
	if OS.get_cmdline_user_args().has("--local"):
		(mgr.get("net") as Object).set("active", false)      # 单机也会自己当房主；关掉才走得到本机掉落那条路
	await _stacks()
	say("RESULT 失败 %d 项" % fails)
	quit(0 if fails == 0 else 1)


# ---------- 合并 ----------
func bag() -> Array:
	return mgr.get("bag")


## 清掉地上的和背包里的，再在脚边掉一批，等它们都落稳、进了列表
func _lay(list: Array, want: int) -> void:
	for pk: Variant in (mgr.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk):
			(pk as Node).queue_free()
	(mgr.get("_pickups") as Array).clear()
	await wait(0.2)
	for it: Dictionary in list:
		mgr.call("_drop_item", p.global_position + Vector3(0.0, 0.1, 0.0), it, 0.2)
	var t := Time.get_ticks_msec()
	while (mgr.get("near_loot") as Array).size() < want and Time.get_ticks_msec() - t < 5000:
		await wait(0.1)
	await wait(0.4)


func _stack(nm: String) -> Dictionary:
	for st: Dictionary in mgr.call("loot_stacks"):
		if str((st["item"] as Dictionary)["name"]) == nm:
			return st
	return {}


func _press(nm: String) -> void:
	var sts: Array = mgr.call("loot_stacks")
	for i in sts.size():
		if str((sts[i]["item"] as Dictionary)["name"]) == nm:
			(cards()[i] as Button).pressed.emit()
			break
	await wait(0.6)


func _names(list: Array) -> int:
	return list.filter(func(it: Dictionary) -> bool: return str(it["name"]) == "粉晶菇").size()


func _stacks() -> void:
	say("掉落走%s" % ("联机共享（自己是房主）" if bool(mgr.call("net_on")) else "本机"))
	bag().clear()
	var g1 := Items.Gear.make(3, "", "", 30)
	var g2: Dictionary = Items.Gear.make(3, str(g1["slot"]), str(g1["set"]), 30)
	var a: Array = [g1, g2, Items.mat(3), Items.mat(3)]
	for i in 7:
		a.append(Items.herb(1))
	await _lay(a, 11)
	var h := _stack("粉晶菇")
	check(cards().size() == 4 and int(h.get("n", 0)) == 7, "十一件并成 %d 张，粉晶菇 ×%d（装备同名「%s」不并）" % [cards().size(), int(h.get("n", 0)), str(g1["name"])])
	check(int(h.get("worth", 0)) == 7 * int(Items.herb(1)["value"]), "一叠写总价 %d" % int(h.get("worth", 0)))
	await shot("stack")
	await _press("粉晶菇")
	check(_names(bag()) == 7 and bag().size() == 7 and cards().size() == 3, "点一下整叠进背包：包里 %d 件，剩 %d 张卡" % [bag().size(), cards().size()])
	await shot("stack_picked")
	# 按 T 捡最上面那一叠
	var top: Dictionary = (mgr.call("loot_stacks") as Array)[0]
	var n0 := bag().size()
	mgr.call("pick_nearest")
	await wait(0.6)
	check(bag().size() == n0 + int(top["n"]), "T 捡走最上面一叠 %s ×%d" % [str(top["item"]["name"]), int(top["n"])])
	# 背包只剩两格：四件里只捡两件，剩两件还在地上
	bag().clear()
	for i in 10:
		var dear := Items.herb(4)
		dear["value"] = 999999
		bag().append(dear)
	await _lay([Items.herb(1), Items.herb(1), Items.herb(1), Items.herb(1)], 4)
	await _press("粉晶菇")
	check(_names(bag()) == 2 and int(_stack("粉晶菇").get("n", 0)) == 2, "背包剩两格：捡 %d 件，地上还剩 ×%d" % [_names(bag()), int(_stack("粉晶菇").get("n", 0))])
	check(bag().size() == 10 + 2, "没把包里值钱的换出去（%d 件）" % bag().size())
	await shot("stack_full")
	# 超过五种：只列五种，列出来的每种件数都数全
	bag().clear()
	var many: Array = []
	for i in 5:
		many.append(Items.mat(i))
	for i in 3:
		many.append(Items.herb(1))
		many.append(Items.herb(2))
	await _lay(many, 7)
	var real := {}
	for pk: Variant in mgr.get("_pickups"):
		if is_instance_valid(pk) and (pk as Node3D).global_position.distance_to(p.global_position) < 3.6:
			var nm := str((pk.get("item") as Dictionary)["name"])
			real[nm] = int(real.get(nm, 0)) + 1
	var off: Array = []
	for st: Dictionary in mgr.call("loot_stacks"):
		var nm2 := str((st["item"] as Dictionary)["name"])
		if int(st["n"]) != int(real.get(nm2, 0)):
			off.append("%s 写 %d 实 %d" % [nm2, int(st["n"]), int(real.get(nm2, 0))])
	check(cards().size() == 5 and off.is_empty(), "脚边 %d 种列 %d 张，件数对得上 %s" % [real.size(), cards().size(), str(off)])
	bag().clear()


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = root.get_final_transform() * at
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.1)


## 卡片这一列：不出屏，不压触屏按键 / 小地图 / 背包钮
func _layout() -> void:
	var r: Rect2 = (hud.get("_loot_wrap") as Control).get_global_rect()
	var vs := root.get_visible_rect().size
	say("卡片列 %s，画面 %s" % [str(r), str(vs)])
	var bad: Array = []
	if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > vs.x or r.end.y > vs.y:
		bad.append("出屏")
	for k: String in ["minimap", "_bag_btn", "_scan_btn", "_fj_btn"]:
		var c: Variant = hud.get(k)
		if c != null and is_instance_valid(c) and (c as Control).is_visible_in_tree() and r.intersects((c as Control).get_global_rect()):
			bad.append(k)
	var mh: Variant = m.get("hud")
	var wl: Variant = (mh as Object).get("_wpn_lab") if mh != null else null
	if not touch and wl != null and (wl as Control).is_visible_in_tree() and r.intersects((wl as Control).get_global_rect()):
		bad.append("兵器那行")
	if touch and tc != null:
		for b: Dictionary in tc.get("BUTTONS"):
			if not bool(tc.call("_btn_on", b)):
				continue
			var c2: Vector2 = tc.call("_btn_pos", b)
			var q := Vector2(clampf(c2.x, r.position.x, r.end.x), clampf(c2.y, r.position.y, r.end.y))
			if q.distance_to(c2) < float(tc.call("_btn_r", b)):
				bad.append("触屏 " + str(b["id"]))
	check(bad.is_empty(), "不压别的界面 %s" % str(bad))
