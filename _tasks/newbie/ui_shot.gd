extends Node
## NQ-01 任务追踪条 + 教学卡，放进涩谷真 HUD 里截图和自检（不接玩法，只看界面）：
##   python _tasks/trailer/run_hidden.py . _shots/nqu_m --resolution 1701x900 [--rendering-method gl_compatibility] res://_tasks/newbie/ui_shot.tscn -- --qa-nq --profile-tag=nqu_m --city-hour=14 --tag=m [--touch] [--web-fonts]
## 图：_shots/preview/nqu_<tag>_*.jpg；结论一行 [nqu] RESULT PASS / FAIL。故意不写 class_name。

const QsTrack := preload("res://scripts/quest/qs_track.gd")
const QsCard := preload("res://scripts/quest/qs_card.gd")
const QD := preload("res://scripts/quest/qs_defs.gd")

var m: Node
var tag := "m"
var bad := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("[nqu] 超时")
		get_tree().quit(2))
	_run.call_deferred()


func _secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func ok(c: bool, nm: String, txt := "") -> void:
	print("[nqu] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		bad += 1


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 1280 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/nqu_%s_%s.jpg" % [tag, nm], 0.88)


func _key(code: Key) -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = on
		Input.parse_input_event(e)
		await get_tree().process_frame


func _run() -> void:
	print("[nqu] 帧率低于 15 时按时间判的几条不可信，见下面的 fps")
	m = get_parent()
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var touch := args.has("--touch")
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _secs(1.0)
	# 每个实例自己一段端口：不和同机 / 局域网里别的测试实例进同一份世界
	(m.get("net") as Node).set("port_off", 2000 + OS.get_process_id() % 400 * 10)
	m.call("_enter_level", "city")
	while m.get("level") == null or bool(m.get("_switching")):
		await get_tree().process_frame
	var lv: Node = m.get("level")
	var p: Player = m.get("player")
	var cam: CameraRig = m.get("cam")
	cam.capture_mouse = false
	var mgr: Node = lv.get("raid")
	var hud: Node = mgr.get("hud")
	var at := Vector3(-722.0, 0.0, -640.0)
	at.y = float(lv.call("floor_at", at.x, at.z)) + 0.05
	p.force_ground()
	p.global_position = at
	p.face_now(0.0)
	cam.snap(0.0, 0.0, 8.0)
	await _secs(6.0)
	# ---- 追踪条 ----
	var t := QsTrack.new()
	hud.add_child(t)
	t.player = p
	t.touch = touch
	var tl: Vector2 = hud.call("_tl_block")
	t.place(Vector2(14.0, tl.y + 14.0))
	t.show_quest(QD.quest("1-1"))
	t.set_target(at + Vector3(2.0, 0.0, -33.0))
	await _secs(1.0)
	await snap("track_1")
	ok(t.get("_line2") == "33m", "距离", str(t.get("_line2")))
	_overlap(t, hud, touch)
	t.set_target(at + Vector3(30.0, 0.0, 60.0))      # 在身后
	await _secs(0.4)
	await snap("track_2_behind")
	# 绕一圈 24 个方向、近中远三档：贴边的标记都不能压到按键
	var bads: Array = []
	for i in 24:
		for d: float in [12.0, 60.0, 400.0]:
			t.set_target(at + Vector3(sin(TAU * float(i) / 24.0), 0.0, cos(TAU * float(i) / 24.0)) * d)
			t.call("_process", 0.0)
			for k: String in _hits(t, hud, touch):
				bads.append("%d°/%d米 %s" % [i * 15, int(d), k])
	ok(bads.is_empty(), "一圈 72 个目标的标记都没压到按键", str(bads.slice(0, 8)))
	t.set_target(at + Vector3(30.0, 0.0, 60.0))
	await _secs(0.2)
	var mk: Control = t.get("_mark")
	var vs := get_viewport().get_visible_rect().size
	ok(mk.visible and (t.get("_arrow") as Control).visible and Rect2(Vector2.ZERO, vs).grow(-60.0).has_point(mk.global_position), "身后的目标贴边带箭头", str(mk.global_position))
	_overlap(t, hud, touch)
	t.set_target(at + Vector3(0.0, 0.0, -4.0))
	await _secs(0.4)
	ok(not mk.visible, "走近 6 米内收掉头顶标记")
	t.show_quest(QD.quest("1-3"))
	t.set_target(null)
	t.set_count(1, 3)
	await _secs(0.6)
	await snap("track_3_count")
	t.complete(QD.quest("2-4"))
	await _secs(0.42)
	await snap("track_4_done")
	await _secs(1.0)
	t.set_note("还差约 12 只")
	await _secs(0.3)
	ok(str(t.quest.get("id")) == "2-4", "打勾后换下一条", str(t.quest.get("id")))
	await snap("track_5_level")
	t.show_quest({"goal": "先到竹下通找小满，再把扭蛋塔下的精英打倒", "side": true})
	t.set_target(at + Vector3(-1200.0, 0.0, -900.0))
	await _secs(0.8)
	await snap("track_6_long")
	t.show_quest(QD.quest("1-4"))
	# ---- 教学卡 ----
	var tc: Variant = m.get("touch")
	var s3d := get_tree().root.disable_3d
	var mouse := Input.mouse_mode
	var c := QsCard.new()
	m.add_child(c)
	var got: Array = []
	c.closed.connect(func(id: String) -> void: got.append(id))
	c.open("dodge", {"touch": touch, "touch_ctl": tc})
	ok(get_tree().paused, "弹卡时世界暂停")
	await _secs(0.2)
	await _key(KEY_SPACE)
	ok(c.page == 0 and got.is_empty(), "0.6 秒内连点不翻页")
	for i in 600:
		if c.vid != null and c.vid.stream_position > 0.8:
			break
		await get_tree().process_frame
	ok(c.vid != null and c.vid.is_playing() and c.vid.stream_position > 0.2, "视频在播", "" if c.vid == null else "%.1fs" % c.vid.stream_position)
	await snap("card_1")
	await _key(KEY_ESCAPE)
	await _secs(0.5)
	ok(c.page == 1 and (m.get_node("Phone").get("phone") == null), "Esc 翻页、没有在后面开手机")
	await snap("card_2")
	c.btn.pressed.emit()
	var t0 := Time.get_ticks_msec()
	var fr0 := Engine.get_frames_drawn()
	while is_instance_valid(c) and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
	ok(got == ["dodge"] and not is_instance_valid(c), "看完发 closed 并自己清掉", "closed=%s %d 毫秒 %d 帧" % [got, Time.get_ticks_msec() - t0, Engine.get_frames_drawn() - fr0])
	ok(not get_tree().paused and get_tree().root.disable_3d == s3d and Input.mouse_mode == mouse, "暂停 / 3D / 鼠标都还回去了")
	ok(tc == null or not bool((tc as Node).get("blocked")), "触屏键恢复")
	# 每张卡：字放得下、视频在不在
	var no_vid: Array = []
	for id: String in QD.CARDS:
		if not FileAccess.file_exists("res://content/common_newbie/data/%s.ogv" % str(QD.CARDS[id]["clip"])):
			no_vid.append(id)
		for tch: bool in [true, false]:
			for i in QD.pages(id):
				var n := QD.page_plain(id, i, tch).length()
				if n > 48 or QD.page_raw(id, i, tch).contains("{"):
					ok(false, "文案 %s 第 %d 页" % [id, i + 1], "%d 字" % n)
	print("[nqu] 还没有视频的卡：", no_vid, "  fps ", Engine.get_frames_per_second())
	print("[nqu] RESULT ", "PASS" if bad == 0 else "FAIL %d" % bad)
	get_tree().quit(0 if bad == 0 else 1)


func _overlap(t: Control, hud: Node, touch: bool) -> void:
	var hit := _hits(t, hud, touch)
	ok(hit.is_empty(), "没压到别的界面", str(hit))


## 追踪条 / 标记有没有压到小地图、背包钮、提示、触屏键
func _hits(t: Control, hud: Node, touch: bool) -> Array:
	var others := {}
	var mp: Control = hud.get("minimap")
	others["小地图"] = mp.get_global_rect()
	others["背包钮"] = (hud.get("_bag_btn") as Control).get_global_rect()
	if touch:
		var tc: Node = m.get("touch")
		for b: Variant in (tc.get_script() as GDScript).get_script_constant_map()["BUTTONS"]:
			var c: Vector2 = tc.call("_btn_pos", b)
			var id := str((b as Dictionary).get("id", ""))
			if bool(tc.call("tip_visible", id)):
				others["键 " + id] = Rect2(c - Vector2(46.0, 46.0), Vector2(92.0, 92.0))
	var hit: Array = []
	for r: Rect2 in t.call("ui_boxes"):
		for k: String in others:
			if r.intersects(others[k]):
				hit.append(k)
	return hit
