extends SceneTree
## 联机拾取卡端到端：真服务端（loot_server.mjs）+ 真主场景。进涩谷，服务端在脚边摆东西，查：不按不捡、同样的并成一张、
## 按 T / 点卡整叠捡、背包满了不乱抢、法诀照旧自己收、开着背包不误捡、卡片价钱和服务端一致。
## 先起服，再：python -I _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 -s res://_tasks/net_local/raid/loot_live.gd -- --xiuxian-desktop --server=http://127.0.0.1:2631 --debug-player=loot [--tag=pc] [--touch --web-fonts]
## 图 _shots/preview/lootnet_<tag>_*.jpg，最后一行 [ln] RESULT 失败 N 项。

const Profile := preload("res://scripts/raid_profile.gd")
const RaidBag := preload("res://scripts/net_v2/raid_bag.gd")

var _tag := "pc"
var _bad := 0
var _side := ""
var _touch := false
var m: Node
var view: Node3D
var ui: CanvasLayer


func _initialize() -> void:
	_run.call_deferred()


func say(s: String) -> void:
	print("[ln] ", s)


func check(ok: bool, what: String) -> void:
	say(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_bad += 1


func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while not bool(f.call()):
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/lootnet_%s_%s.jpg" % [_tag, nm], 0.88)


func ask(path: String) -> Variant:
	var h := HTTPRequest.new()
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(h)
	h.request(_side + path)
	var r: Array = await h.request_completed
	h.queue_free()
	return JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())


func picks(ok := true) -> int:
	var st: Dictionary = await ask("/stats")
	return (st.log as Array).filter(func(r: Dictionary) -> bool: return r.ok == ok).size()


func done() -> void:
	say("RESULT 失败 %d 项" % _bad)
	await ask("/stop")
	quit(1 if _bad else 0)


func stacks() -> Array:
	return ui.get("mgr").call("loot_stacks")


func names() -> String:
	return "、".join(stacks().map(func(s: Dictionary) -> String: return "%s×%d" % [s.item.name, s.n]))


func shown() -> bool:
	return (ui.get("_loot_wrap") as Control).is_visible_in_tree()


func bag() -> Array:
	return view.get("bag")


## 触屏点第 i 张；电脑只有最上面那张有键，别的直接触发按钮
func press(i: int) -> void:
	var c: Button = (ui.get("_loot_box") as Node).get_child(i)
	if _touch:
		var at := c.get_global_rect().get_center()
		for down: bool in [true, false]:
			var e := InputEventScreenTouch.new()
			e.position = root.get_final_transform() * at
			e.pressed = down
			Input.parse_input_event(e)
			await wait(0.1)
	elif i == 0:
		key_t()
	else:
		c.pressed.emit()


func key_t() -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_T
		e.pressed = down
		Input.parse_input_event(e)


func at_of(kind: String) -> int:
	var l := stacks()
	for i in l.size():
		if str(l[i].item.kind) == kind:
			return i
	return -1


func _run() -> void:
	var port := 0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		elif a.begins_with("--server="):
			port = int(a.get_slice(":", 2))
		elif a == "--touch":
			_touch = true
	_side = "http://127.0.0.1:%d" % (port + 1)
	create_timer(140.0, true, false, true).timeout.connect(func() -> void:
		check(false, "超时")
		quit(1))
	var t0 := Time.get_ticks_msec()
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await until(func() -> bool: return current_scene != null, 20.0)
	m = current_scene
	if not await until(func() -> bool: return Profile.is_remote() and Profile.remote_ready() and bool(m.get("_room_navigation")) and not bool(m.get("_switching")), 70.0):
		await shot("stuck")
		check(false, "没进学院")
		await done()
		return
	await wait(1.0)
	m.call("enter_from_gate", "city")
	var got := await until(func() -> bool:
		var lv: Variant = m.get("level")
		if not is_instance_valid(lv) or not is_instance_valid(lv.get("_raid_view")) or bool(m.get("_switching")) or m.get("_map_loading") != null:
			return false
		view = lv.get("_raid_view")
		return int(view.get("_state")) >= 0 and view.get("_bag_ui") != null, 60.0)
	if not got:
		await shot("stuck")
		check(false, "没进涩谷")
		await done()
		return
	ui = view.get("_bag_ui")
	await wait(2.5)
	say("进图用了 %d 秒，背包 %d 件，触屏 %s" % [(Time.get_ticks_msec() - t0) / 1000, bag().size(), str(ui.get("touch"))])
	check(bool(ui.get("touch")) == _touch, "拾取卡按%s排版" % ("触屏" if _touch else "电脑"))
	# 价钱
	var off := 0
	var rows: Array = await ask("/prices")
	for r: Dictionary in rows:
		if int(RaidBag.loot_item(r.raw)["value"]) != int(r.value):
			off += 1
	check(rows.size() > 600 and off == 0, "卡片价钱和服务端一致（%d 条，差 %d 条）" % [rows.size(), off])

	# 一、只站着不捡
	var laid: Dictionary = await ask("/lay?set=a")
	await until(func() -> bool: return stacks().size() == 4 and int(stacks()[0].n) == 10, 6.0)
	check(stacks().size() == 4 and int(stacks()[0].n) == 10 and str(stacks()[0].item.kind) == "herb", "十三件并成 %d 张：%s（够不着的不列）" % [stacks().size(), names()])
	check(int(stacks()[0].worth) == int(laid.worth), "一叠的总价 %d = 服务端 %d" % [stacks()[0].worth, laid.worth])
	await wait(3.0)
	check(bag().size() == 2 and await picks() + await picks(false) == 0, "站了三秒没有自动捡（背包 %d 件）" % bag().size())
	var texts: Array = (view.get("_tags") as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("drop:") and str(view.get("_tags")[k].text) != "")
	check(texts.size() == 1, "有卡片的头顶不再飘字，只剩够不着的那件（%d）" % texts.size())
	_layout()
	await shot("cards")

	# 二、开着背包按 T 不误捡
	ui.call("toggle_bag")
	await wait(0.4)
	check(not shown(), "开着背包时卡片收起")
	key_t()
	await wait(0.5)
	check(await picks() == 0, "开着背包按 T 不捡")
	ui.call("toggle_bag")
	await until(shown, 2.0)
	check(shown(), "收起背包后卡片回来")

	# 三、整叠
	var t1 := Time.get_ticks_msec()
	await press(0)
	await until(func() -> bool: return bag().size() >= 12, 5.0)
	check(bag().size() == 12 and stacks().size() == 3, "%s一下整叠十件进背包，用了 %d 毫秒，剩 %s" % ["点" if _touch else "按 T ", Time.get_ticks_msec() - t1, names()])
	var ok := await picks()
	check(ok == 10 and await picks(false) == 0, "服务端收到十次拾取、一次没拒（成 %d，拒 %d）" % [ok, await picks(false)])
	await wait(0.4)
	await shot("picked")

	# 四、背包满了：两格的能晶换不出来，不去请求；装备值钱，照规则换掉一件便宜的
	await press(at_of("mat"))
	await wait(0.8)
	check(await picks() == ok and await picks(false) == 0 and at_of("mat") >= 0, "满了装不下：没有请求，卡片还在")
	await shot("full")
	await press(at_of("gear"))
	await until(func() -> bool: return bag().any(func(it: Dictionary) -> bool: return str(it.kind) == "gear"), 3.0)
	check(bag().size() == 12 and bag().any(func(it: Dictionary) -> bool: return str(it.kind) == "gear") and await picks() == ok + 1, "满了捡更值钱的：换掉一件，还是 %d 件" % bag().size())
	await until(func() -> bool: return at_of("herb") >= 0, 9.0)
	check(at_of("herb") >= 0 and int(stacks()[at_of("herb")].n) == 1, "换下来的那件过了保护期列成卡片：%s" % names())

	# 五、法诀不占背包，照旧自己收
	await ask("/lay?set=spell")
	var n0 := await picks()
	await until(func() -> bool: return (view.get("entries") as Dictionary).values().any(func(r: Dictionary) -> bool: return r.data.has("fajue")), 3.0)
	await until(func() -> bool: return not (view.get("entries") as Dictionary).values().any(func(r: Dictionary) -> bool: return r.data.has("fajue")), 6.0)
	check(await picks() == n0 + 1 and bag().size() == 12, "法诀自己收走了（不按键）")
	check(await picks(false) == 0, "全程服务端没有拒过拾取")
	await done()


## 不出屏，不压触屏按键 / 小地图 / 背包钮 / 顶上那行字 / 右上的收获提示
func _layout() -> void:
	var r: Rect2 = (ui.get("_loot_wrap") as Control).get_global_rect()
	var vs := root.get_visible_rect().size
	var bad: Array = []
	if not root.get_visible_rect().encloses(r):
		bad.append("出屏")
	var others := {"背包钮": ui.get("_bag_btn"), "顶上那行字": view.get("_tip"), "小地图": RaidBag._map(), "传承牌": ui.get("_held_chip")}
	var mh: Object = m.get("hud")
	others["兵器那行"] = null if _touch else mh.get("_wpn_lab")
	for k: String in others:
		var c: Variant = others[k]
		if c is Control and is_instance_valid(c) and (c as Control).is_visible_in_tree() and r.intersects((c as Control).get_global_rect()):
			bad.append(k)
	var tc: Variant = m.get("touch")
	if _touch and tc != null:
		for b: Dictionary in tc.get("BUTTONS"):
			if not bool(tc.call("_btn_on", b)):
				continue
			var c2: Vector2 = tc.call("_btn_pos", b)
			var q := Vector2(clampf(c2.x, r.position.x, r.end.x), clampf(c2.y, r.position.y, r.end.y))
			if q.distance_to(c2) < float(tc.call("_btn_r", b)):
				bad.append("触屏 " + str(b["id"]))
	check(bad.is_empty(), "卡片列 %s 不压别的界面 %s" % [str(r), str(bad)])
