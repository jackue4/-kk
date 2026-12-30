extends SceneTree
## 涩谷大屏 Windows 端走查：真走一遍 boot.tscn → main.tscn，查交接、跳过、清理，量帧长，可顺手截图。
## 存档隔离靠把 APPDATA 指到临时目录（见 host_test.py，直接用它起）。
const BOOT := "res://scenes/boot.tscn"
const MAIN := "res://scenes/main.tscn"
const COVER := preload("res://scripts/boot_cover.gd")
const SHOTS := [0.3, 1.0, 2.6, 4.6, 5.2, 6.4, 7.6, 8.5, 9.0, 10.0]
var _bad := false
var _out := OS.get_environment("BOOT_OUT")
var _snap_on := OS.get_environment("BOOT_SNAP") == "1"
var _skip := OS.get_environment("BOOT_SKIP") == "1"


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[boot] ", "PASS " if ok else "FAIL ", what)
	_bad = _bad or not ok


func _run() -> void:
	_check(ProjectSettings.get_setting_with_override("application/run/main_scene") == BOOT, "Windows 入口是 boot.tscn")
	var t0 := Time.get_ticks_usec()
	change_scene_to_file(BOOT)
	await scene_changed
	var scr := current_scene.get_node("Cover/Screen") as Control
	await RenderingServer.frame_post_draw
	print("[boot] 首帧 ms ", (Time.get_ticks_usec() - t0) / 1000, " 窗口 ", root.size)
	var shots := SHOTS.duplicate()
	var exits := [0.05, 0.2, 0.45, 0.7, 0.9]
	var gaps: Dictionary = {}
	var worst: Array = []
	var last := Time.get_ticks_usec()
	var begin := last
	var skipped := false
	var swap_at := -1.0
	var back := false
	var told := 0
	var ready := -1
	var prev := 0.0
	while is_instance_valid(scr) and Time.get_ticks_usec() - begin < 420000000:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(scr):
			break
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		var clock: float = scr.get("_clock")
		var leave: float = scr.get("_leave")
		var part := "离场" if leave >= 0.0 else ("换场后" if scr.get("_swapped") else ("开场" if clock < 7.92 else "等载入"))
		if not gaps.has(part):
			gaps[part] = []
		(gaps[part] as Array).append(ms)
		if ms > 60.0:
			worst.append("%s@%.2f%s %.0fms" % [part, clock, " 推到 %.2f" % leave if leave >= 0.0 else "", ms])
		if swap_at >= 0.0 and leave < 0.0 and now - told > 5000000 and current_scene != null:
			told = now
			var ui: Variant = current_scene.get("level_ui")
			var qb: Variant = current_scene.get("quest_boot")
			print("[boot] 等 %.0fs 还差 %.2f 游戏进度 %.2f 章节 %s" % [(now - begin) / 1e6, float(COVER.wait_left(current_scene, 0)), float((ui as Object).get("progress")) if is_instance_valid(ui) else -1.0, (qb as Object).get("boot_ch") if is_instance_valid(qb) else "-"])
		if leave >= 0.0 and ready < 0:
			ready = int(COVER.wait_left(current_scene, 0) < 0.0)
		back = back or float(scr.get("_shown")) < prev - 0.0001
		prev = scr.get("_shown")
		if swap_at < 0.0 and current_scene != null and current_scene.scene_file_path == MAIN:
			swap_at = clock
		if _skip and not skipped and clock > 1.0 and clock < 3.0:
			_press()
			await process_frame
			_check(float(scr.get("_clock")) < 3.0, "忠告没看够之前跳不掉")
			skipped = true
		elif _skip and skipped and clock > 3.05 and clock < 7.0:
			_press()
			await process_frame
			_check(float(scr.get("_clock")) >= 7.9, "3 秒后可以跳到台标")
		if _snap_on:
			if not shots.is_empty() and clock >= float(shots[0]):
				_snap("t%04.1f" % float(shots.pop_front()))
			if not exits.is_empty() and leave >= float(exits[0]):
				_snap("x%.2f" % float(exits.pop_front()))
			last = Time.get_ticks_usec()
	print("[boot] 总时长 ms ", (Time.get_ticks_usec() - begin) / 1000, " 换场时钟 ", swap_at)
	for k: String in gaps:
		var a: Array = gaps[k]
		a.sort()
		print("[boot] ", k, " 帧数 ", a.size(), " 中位 %.1f  p95 %.1f  最长 %.1f ms" % [a[a.size() / 2], a[int(a.size() * 0.95)], a[-1]])
	print("[boot] 长帧 ", worst.size(), " 个，最后几个 ", worst.slice(-12))
	_check(not is_instance_valid(scr) and not root.has_node("Cover"), "演出层已清掉")
	_check(current_scene != null and current_scene.scene_file_path == MAIN, "当前场景是 main.tscn")
	_check(ready == 1, "离场时底下已经能玩，不是载入页")
	_check(not back, "进度不回退")
	if not _snap_on:      # 截图本身会卡，带 --snap 的那次不算
		_check(gaps.has("离场") and float((gaps["离场"] as Array)[-1]) < 50.0, "推进大屏时没有超过 50 毫秒的帧")
	var campus := root.get_node_or_null("Main/Hub/Academy/Campus")
	print("[boot] 学院 ", campus, " 建齐 ", campus.get("visuals_built") if campus != null else null)
	for i in 20:
		await process_frame
	_snap("game")
	quit(int(_bad))


func _press() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(root.size) * 0.5
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _snap(tag: String) -> void:
	var img := root.get_texture().get_image()
	var k := 800.0 / maxf(img.get_width(), img.get_height())
	img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	img.save_jpg(_out + "_" + tag + ".jpg", 0.92)
