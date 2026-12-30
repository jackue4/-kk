extends SceneTree
## 只在独立测试档回放真实触摸事件与房间技能视图，不加载主场景或联网。
## --script res://_tasks/perf/pf167_ui.gd -- --profile-tag=pf167 --touch --web-tier
## 对照用 --pf167-baseline 全退，也可分别用 --pf167-glyph-baseline、--pf167-web-baseline、--pf167-ui-baseline。
const Pop := preload("res://scripts/dmg_pop.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Profile := preload("res://scripts/raid_profile.gd")
var report := {"valid": false, "checks": 0, "errors": []}


class CountFx extends Pop.PopFx:
	var calls := 0
	func _measure(face: RID, fs: int, glyph: int) -> float:
		calls += 1
		return super(face, fs, glyph)


class Meter extends "res://scripts/net_v2/inherit_view.gd":
	var reads := 0
	func skill_info(i: int) -> Dictionary:
		reads += 1
		return super(i)


class Kit extends Node:
	func touch_text(_slot: int) -> String:
		return "诀"


class CountPanel extends Hud:
	var fruit_checks := 0
	func _refresh_fruit(p: Player, x: float, y: float) -> void:
		fruit_checks += 1
		super(p, x, y)


class Pad extends "res://scripts/touch_controls.gd":
	var raw: Variant = "?"
	var reads := 0
	var parses := 0
	var scans := 0
	var actions := []
	var only_key := -1
	func _btn_look(i: int) -> Dictionary:
		# 独立绘制窗口只画被测圆钮，避免别的技能计时影响统计。
		return {"v": false} if only_key >= 0 and i != only_key else super(i)
	func _size() -> Vector2:
		return Vector2(1600, 900)
	func _web_ids() -> Variant:
		reads += 1
		return raw
	func _unpack_ids(text: String) -> Dictionary:
		parses += 1
		return super(text)
	func _find_tip(id: String) -> Dictionary:
		scans += 1
		return super(id)
	func _fire(action: String, down: bool) -> void:
		# 在动作出口截获。仍走真实 _input、拖动、摇杆轴与失焦路径，不能向其他场景注入招式。
		actions.append([action, down])


func _check(ok: bool, why: String) -> void:
	report.checks += 1
	if not ok and not report.errors.has(why):
		report.errors.append(why)


func _initialize() -> void:
	_run.call_deferred()


func _glyphs() -> void:
	var f := CountFx.new()
	var a := VK.title().get_rids()[0] as RID
	var b := VK.body().get_rids()[0] as RID
	var ts := TextServerManager.get_primary_interface()
	_check(a.is_valid() and b.is_valid() and a != b, "两种实际字体")
	var text := "123654.8"
	var glyphs := []
	f.n = text.length()
	for i in text.length():
		glyphs.append(ts.font_get_glyph_index(a, 48, text.unicode_at(i), 0))
	var signature := 0.0
	var started := Time.get_ticks_usec()
	for frame in 120:
		for i in text.length():
			signature += f._advance(i, a, 48, glyphs[i])
	var us := Time.get_ticks_usec() - started
	var calls := f.calls
	_check(calls == (960 if f._direct else 8) and signature > 0.0, "字形命中")
	var widths := []
	for entry: Array in [[a, 32, 49], [a, 32, 56], [b, 32, 56], [b, 64, 56], [b, 64, 19975], [a, 48, 49]]:
		var face: RID = entry[0]
		var size: int = entry[1]
		var g := ts.font_get_glyph_index(face, size, entry[2], 0)
		var expected := ts.font_get_glyph_advance(face, size, g).x
		var v := f._advance(0, face, size, g)
		_check(is_equal_approx(v, expected), "字体字号或字形变更")
		widths.append(v)
	f._reset_widths()
	var before := f.calls
	f._advance(0, a, 48, glyphs[0])
	f._advance(33, a, 48, glyphs[0])
	f._advance(33, a, 48, glyphs[0])
	_check(f.calls == before + 3 and f._adv_face.size() <= f.ADV_LIMIT, "回收与上限")
	# 真正复用飘字节点，并覆盖暴击、大小字号与单位。换回普通伤害不能保留上一条暴击样式。
	var pop := Pop.new()
	root.add_child(pop)
	pop.set_process(false)
	pop._add(Vector3.ZERO, "128万", 3, {"crit": true})
	var effect := pop._live[0].fx as Pop.PopFx
	var r := pop._live[0].rtl as RichTextLabel
	_check(effect.grad and effect.shine and effect.n_main == 3 and effect.fs_main != effect.fs_unit and r.text.contains("万!"), "暴击排版")
	effect._advance(0, a, 48, glyphs[0])
	pop._recycle(0)
	pop._add(Vector3.ZERO, "9", 0, {})
	_check(pop._live[0].fx == effect and not effect.grad and not effect.shine and effect.n_main == 1 and \
			(effect._adv_face.is_empty() or not effect._adv_face[0].is_valid()), "暴击回收")
	pop.free()
	report["glyph"] = {"old": f._direct, "calls": calls, "sum": signature, "widths": widths, "us": us}


func _tap(pad: Pad, index: int, pos: Vector2, down := true) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = down
	pad._input(ev)


func _touch(pad: Pad) -> void:
	pad.room_navigation = true
	pad.room_navigation_ready = true
	pad._web = true
	for i in 60:
		pad._process(1.0 / 60.0)
	_check(pad.reads == 0, "空闲触控不跨层")
	var start := Time.get_ticks_usec()
	_tap(pad, -17, Vector2(140, 600))
	var drag := InputEventScreenDrag.new()
	drag.index = -17
	drag.position = Vector2(230, 600)
	pad._input(drag)
	_tap(pad, 9, Vector2(900, 260))
	_tap(pad, 14, Vector2(1150, 260))
	_tap(pad, 55, pad._btn_pos(pad.BUTTONS[2]))
	var cost := Time.get_ticks_usec() - start
	_check(Input.is_action_pressed("move_right") and pad._look_on and pad._pinch_on and pad.actions == [["sprint", true]], "四指同帧按下")
	pad.raw = "-17,9,14,55"
	for i in 120:
		pad._process(1.0 / 60.0)
	var busy := pad.reads
	var parses := pad.parses
	_check(busy == 15 and parses == (15 if pad._web_base else 1), "原轮询频率与稳定列表")
	pad.raw = "?"
	pad._sync_web()
	_check(pad._held.size() == 1, "接口未知保留输入")
	pad.raw = "14,55"
	pad._sync_web()
	_check(not Input.is_action_pressed("move_right") and pad._look_idx == 14 and pad._look_on and not pad._pinch_on, "副指接管")
	_tap(pad, 55, Vector2.ZERO, false)
	_check(pad.actions == [["sprint", true], ["sprint", false]], "同帧主动松开")
	_tap(pad, 7, Vector2(840, 265))
	pad.raw = ""
	pad._sync_web()
	var double_lost := pad._busy()
	pad._sync_web()
	_check(not pad._busy() and (not double_lost or pad._web_base), "双指丢失")
	_tap(pad, 7, Vector2(840, 265))
	pad._sync_web()
	_check(not pad._busy(), "相同空快照也能清掉本地死触点")
	for code: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED]:
		_tap(pad, 23, pad._btn_pos(pad.BUTTONS[2]))
		_tap(pad, 24, Vector2(140, 650))
		pad.notification(code)
		_check(not pad._busy() and pad.actions.back() == ["sprint", false], "后台或失焦释放")
	_tap(pad, 9, Vector2(800, 250))
	pad.room_navigation_ready = false
	_check(not pad._busy(), "退场松开")
	pad.room_navigation_ready = true
	pad._web = false
	report["web"] = {"old": pad._web_base, "busy_reads": busy, "parses": parses, "four_us": cost, "double_lost_after_one": double_lost}


func _paint(pad: Pad) -> void:
	# 只缩短测试等待，强制位于目标键需要复算的那一次；仍由真实的刷新函数判定是否排重画。
	pad._rv_last = -1.0e9
	pad._vf = 3
	pad._refresh_views()
	await process_frame
	await process_frame


func _redraw(pad: Pad, key: int, meter: Meter, row: Dictionary) -> void:
	var counts := [0, 0]
	pad.only_key = key
	pad._views[key].draw.connect(func() -> void: counts[0] += 1)
	pad._top.draw.connect(func() -> void: counts[1] += 1)
	pad.tip_btn = "art"
	pad.tip_text = "点按"
	await _paint(pad)
	# 初次出现时有 0.34 秒回弹。单记这段的真实重画次数，待控件缩放结束再采静止段。
	await create_timer(0.45).timeout
	await process_frame
	var first := int(counts[0])
	var tip := int(counts[1])
	for i in 6:
		await _paint(pad)
	var stable := int(counts[0]) - first
	var anim := int(counts[1]) - tip
	# 剩余秒数或扇区改变立即重画；引导关闭清一次，下一帧不得反复清空。
	row.skills.slots[3] = 20
	meter.receive(row, "hualong", true, [21, 0], 10.0, ["hualong"])
	pad.tip_btn = ""
	await _paint(pad)
	var cleared := int(counts[1]) - tip - anim
	await _paint(pad)
	var delta := int(counts[0]) - first - stable
	_check(first > 0 and stable == 0 and delta == 1, "冷却圆钮重画")
	_check(tip > 0 and anim == 6 and cleared == 1 and int(counts[1]) == tip + anim + cleared, "引导呼吸和清除")
	report["draw"] = {"first": first, "stable": stable, "changed": delta, "tip": tip, "anim": anim, "clear": cleared}
	pad.only_key = -1


func _ui(pad: Pad) -> void:
	var p := Player.new()
	p.st = Player.St.AIR
	p.hero_id = "yujian"
	p.weapon = "fajue"
	p.kit = Kit.new()
	p.air = preload("res://scripts/air_melee.gd").new()
	p.air.player = p
	p.air.awake_t = 10.0
	p.add_child(p.kit)
	p.add_child(p.air)
	var meter := Meter.new()
	var skills := {"aw": 1, "slots": [0, 180, 2, 40, 80, 2, 0, 0, 18, 0, 90, 4], "fuel": [32, 80]}
	var row := {"id": "hualong", "lv": 10, "time": [240, 300, 0, 0], "skills": skills}
	meter.receive(row, "hualong", true, [21, 0], 10.0, ["hualong"])
	pad.room_combat = true
	pad.room_inherit = "hualong"
	pad.player = p
	pad.room_meter = meter
	var key := 4
	var first := pad._btn_look(key)
	_check(first.cd == 0.5 and first.secs == 2, "同步回转比例与数字")
	for i in 59:
		_check(first == pad._btn_look(key), "静态圆钮")
	var reads := meter.reads
	_check(reads == (240 if pad._ui_base else 60), "同帧取槽")
	var hud := CountPanel.new()
	hud.room_meter = meter
	hud.font = ThemeDB.fallback_font
	hud._build_air()
	hud._pf14g_reset()
	hud.touch = false
	hud._refresh_hero_skills(p, meter, 140, 0, Color.WHITE)
	_check(hud._sk_box[1].visible and hud._sk_cd[1].size.y == 23.0, "桌面初值")
	hud.touch = true
	hud.fruit_checks = 0
	for i in 60:
		hud._refresh_hero_skills(p, meter, 140, 0, Color.WHITE)
	_check(not hud._sk_box[1].visible and not hud._fr_box.visible and hud.fruit_checks == (60 if pad._ui_base else 1), "隐藏桌面格")
	var checks := hud.fruit_checks
	skills.slots[3] = 0
	meter.receive(row, "hualong", true, [21, 0], 10.0, ["hualong"])
	var next := pad._btn_look(key)
	_check(next.cd == 0.0 and next.secs == 0 and first != next, "冷却结束即时切换")
	hud.touch = false
	hud._refresh_hero_skills(p, meter, 210, 0, Color.WHITE)
	_check(hud._sk_box[1].visible and hud._sk_cd[1].size.y == 0 and hud._sk_box[1].position.x == 334, "恢复桌面布局")
	for i in 60:
		_check(pad.tip_visible("art"), "引导应出现")
	var scans := pad.scans
	_check(scans == (60 if pad._ui_base else 1), "引导定义查找")
	pad.blocked = true
	_check(not pad.tip_visible("art"), "遮罩关闭引导")
	pad.blocked = false
	pad.room_combat = false
	_check(not pad.tip_visible("art") and pad.tip_visible("dash") and not pad.tip_visible("unknown"), "返厅改键与未知键")
	report["ui"] = {"old": pad._ui_base, "slots": reads, "hidden": checks, "scans": scans}
	pad.room_combat = true
	await _redraw(pad, key, meter, row)
	hud.free()
	pad.player = null
	p.free()


func _run() -> void:
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless" or Profile.is_remote() or not OS.get_cmdline_user_args().has("--profile-tag=pf167"):
		# 未传独立测试档必须明确报错，不能让未进入自检的退出码被误认成重绘失败。
		printerr("PF167 仅接受编辑器无窗口独立档，请使用 -- --profile-tag=pf167 --touch --web-tier")
		quit(1)
		return
	Profile._d = Profile._fresh()
	for action: String in ["move_right", "move_left", "move_back", "move_forward"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_glyphs()
	var pad := Pad.new()
	root.add_child(pad)
	pad.set_process(false)
	_touch(pad)
	await _ui(pad)
	pad.free()
	report.valid = report.errors.is_empty()
	print("PF167 RESULT ", JSON.stringify(report))
	quit(0 if report.valid else 1)
