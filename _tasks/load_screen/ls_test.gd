extends Node
## 关卡载入页自检（2026-12-17，scripts/vivid/load_screen.gd）：开机到学院 → 走涩谷那座传送门（ac_hall.enter_gate，和真人走进光面同一条路）→
## 载入页盖着的时候拍两张、量每帧耗时 → 揭开时量每帧耗时 → 进了涩谷拍一张。再走星球入口（main.enter_from_sky）一遍查不再有空间跳跃。
## 跑法（隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/lst --resolution 1600x900 res://_tasks/load_screen/ls_test.tscn
##   手机档：python -I _tasks/trailer/run_hidden.py . _shots/lstw --resolution 1280x720 --rendering-method gl_compatibility res://_tasks/load_screen/ls_test.tscn -- --touch
## 打印 [ls] 各项和 LS RESULT 一行；截图 _shots/preview/ls_<档>_*.jpg。

var m: Node
var tier := "pc"
var _shooting := false
var _frames: Array = []        # [阶段, 毫秒]
var _phase := ""
var _last := 0
var _fails := 0


func _ready() -> void:
	m = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().has("--touch") or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		tier = "web"
	_run.call_deferred()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0 and _phase != "" and not _shooting:
		_frames.append([_phase, float(now - _last) / 1000.0, now])
	_last = now


func _check(ok: bool, what: String) -> void:
	print("[ls] %s %s" % ["OK " if ok else "BAD", what])
	if not ok:
		_fails += 1


func _shot(tag: String) -> void:
	_shooting = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("res://_shots/preview/ls_%s_%s.jpg" % [tier, tag], 0.85)
	await get_tree().process_frame
	_last = Time.get_ticks_usec()
	_shooting = false


func _secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().process_frame


func _stats(ph: String) -> Array:
	var worst := 0.0
	var over := 0
	var n := 0
	for f: Array in _frames:
		if f[0] != ph:
			continue
		n += 1
		worst = maxf(worst, float(f[1]))
		if float(f[1]) > 50.0:
			over += 1
	return [n, worst, over]


func _median(ph: String) -> float:
	var v: Array[float] = []
	for f: Array in _frames:
		if f[0] == ph:
			v.append(float(f[1]))
	if v.is_empty():
		return 0.0
	v.sort()
	return v[v.size() / 2]


## 超过 60 ms 的帧：这一帧里打了哪些进图步骤（main.enter_marks）
func _dump_long() -> void:
	var marks: Array = m.get("enter_marks")
	for f: Array in _frames:
		if float(f[1]) < 60.0:
			continue
		var t1 := int(f[2])
		var t0 := t1 - int(float(f[1]) * 1000.0)
		var hit: Array = []
		for mk: Array in marks:
			if int(mk[1]) > t0 and int(mk[1]) <= t1:
				hit.append(str(mk[0]))
		print("[ls] 长帧 %s %.0f ms：%s" % [f[0], f[1], ", ".join(hit) if not hit.is_empty() else "（没有进图步骤）"])


func _run() -> void:
	var t := 0.0
	while (m.get("hub") == null or bool(m.get("_switching")) or float((m.get("level_ui").get("_fade") as ColorRect).color.a) > 0.01) and t < 120.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _secs(2.0)
	var hub: Node = m.get("hub")
	var lu: Node = m.get("level_ui")
	var gi := -1
	var gates: Array = (hub.get("campus") as Object).get("gates")
	for i in gates.size():
		if str((gates[i] as Dictionary)["id"]) == "city":
			gi = i
	_check(gi >= 0, "学院里有涩谷那座门")
	if OS.get_cmdline_user_args().has("--ls-probe"):
		# 探：门的爆光 / 音效 / 载入页 setup 各自第一次的那一帧多长
		for step: String in ["burst", "sfx", "setup", "draw"]:
			await _secs(0.5)
			var t0 := Time.get_ticks_usec()
			match step:
				"burst": (hub.get("deco") as Object).call("burst", gi)
				"sfx": (load("res://scripts/sfx.gd") as GDScript).call("play", "hub_gate_enter", -40.0)
				"setup": ((hub.get("warp") as Object).get("_sc") as Object).call("setup", "city")
				"draw":
					var w: CanvasLayer = hub.get("warp")
					w.visible = true
					(w.get("_sc") as Object).set("cover_a", 0.003)
					(w.get("_sc") as Object).set("content_k", 1.0)
			var call_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			await get_tree().process_frame
			var f1 := float(Time.get_ticks_usec() - t0) / 1000.0
			await get_tree().process_frame
			var f2 := float(Time.get_ticks_usec() - t0) / 1000.0
			print("[ls] 探 %s：调用 %.1f ms，到下一帧 %.1f ms，再下一帧 %.1f ms" % [step, call_ms, f1, f2])
		var w2: CanvasLayer = hub.get("warp")
		w2.visible = false
		await _secs(1.0)
	# 1 传送门进涩谷
	# 对照：进门前在学院里站 1.5 秒，这台机器平常一帧多长（机器忙的时候「盖上」那几帧要和它比）
	_phase = "hub_idle"
	await _secs(1.5)
	_phase = "cover_in"
	var tg := Time.get_ticks_usec()
	hub.call("enter_gate", gi, 1.0)
	print("[ls] 进门那一下（同步部分）%.1f ms" % (float(Time.get_ticks_usec() - tg) / 1000.0))
	var warp: CanvasLayer = hub.get("warp")
	t = 0.0
	while float(warp.get("_a")) < 0.999 and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_phase = "covered"
	await _secs(0.6)
	await _shot("gate_cover")
	var sc: Control = warp.get("_sc")
	_check(sc != null and sc.get("_bg") != null, "载入页有背景图")
	_check(sc != null and str(sc.get("_term")) != "", "载入页有设定词条：%s" % str(sc.get("_term")))
	t = 0.0
	var pct_seen := 0.0
	var fade := lu.get("_fade") as ColorRect
	while fade.color.a < 0.999 and t < 10.0:      # main 的盖场层盖满（_enter_level 开头那一下）
		await get_tree().process_frame
		t += get_process_delta_time()
	t = 0.0
	while fade.color.a > 0.97 and t < 120.0:      # 一直盖着，直到 main 等帧稳后开始揭
		await get_tree().process_frame
		pct_seen = maxf(pct_seen, float(sc.get("shown")))
		t += get_process_delta_time()
	_check(pct_seen >= 0.99, "揭开前进度走满（%.0f%%）" % (pct_seen * 100.0))
	await _shot("gate_full")
	_phase = "reveal"
	t = 0.0
	while (bool(m.get("_switching")) or warp.visible) and t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_phase = ""
	await _secs(0.8)
	await _shot("city_in")
	_check(m.get("level") != null and str(m.get("_level_id")) == "city", "进了涩谷")
	_check(m.get_node_or_null("SpaceJump") == null, "没有空间跳跃节点")
	_dump_long()
	var c := _stats("covered")
	var r := _stats("reveal")
	var ci := _stats("cover_in")
	var hi := _stats("hub_idle")
	print("[ls] 对照：学院里平常 %d 帧 中位 %.0f ms 最长 %.0f ms" % [hi[0], _median("hub_idle"), hi[1]])
	print("[ls] 盖上 %d 帧 最长 %.0f ms；盖着 %d 帧 最长 %.0f ms（>50ms %d 帧）；揭开 %d 帧 最长 %.0f ms（>50ms %d 帧）" % [ci[0], ci[1], c[0], c[1], c[2], r[0], r[1], r[2]])
	# 2 回学院，再从星球入口进一次（以前是空间跳跃）
	m.call("_return_to_hall")
	t = 0.0
	while (m.get("level") != null or bool(m.get("_switching"))) and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _secs(1.5)
	_phase = "sky"
	var ok := bool(m.call("enter_from_sky", "city"))
	_check(ok, "星球入口 enter_from_sky(city) 放行")
	await _secs(1.2)
	await _shot("sky_cover")
	_check(float((lu.get("_fade") as ColorRect).color.a) > 0.99 and lu.get("_lvl") == "city", "星球入口走盖场 + 载入页")
	t = 0.0
	while bool(m.get("_switching")) and t < 120.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_phase = ""
	_check(m.get("level") != null, "星球入口进了涩谷")
	print("LS RESULT pass=%s tier=%s cover_worst=%.0f reveal_worst=%.0f reveal_over50=%d" % [_fails == 0, tier, c[1], r[1], r[2]])
	get_tree().quit()
