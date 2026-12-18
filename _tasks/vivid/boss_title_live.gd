extends SceneTree
## Boss 登场题名进真 Boss 战看一遍（2026-12-17）：起一个 Boss 的试玩场景，等题名出来，按时刻截图、量帧时间。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . _shots/btl --resolution 1600x900 -s res://_tasks/vivid/boss_title_live.gd -- --bt-scene=res://scripts/city_boss/boss_test.tscn --bt-tag=cb --max-lv --cb-now [--touch]
## 别的 Boss 换 --bt-scene（sf_boss / sword_god / puppet_god / tt_boss 的 *_test.tscn）。出 _shots/preview/btl_<tag>_*.jpg，日志 [bt-live]。
const BossTitle := preload("res://scripts/vivid/boss_title.gd")
const AT := [0.14, 0.3, 0.5, 1.1, 2.0, 2.6, 2.95]

var _tag := "x"
var _bad := 0
var _off := false      # --bt-off：题名不画、不截图，只量帧（对照：长帧是不是题名的）
var _ttl: Control = null
var _all: Array[Control] = []


func _initialize() -> void:
	var sc := "res://scripts/city_boss/boss_test.tscn"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bt-tag="):
			_tag = a.trim_prefix("--bt-tag=")
		elif a == "--bt-off":
			_off = true
		elif a.begins_with("--bt-scene="):
			sc = a.trim_prefix("--bt-scene=")
	node_added.connect(func(n: Node) -> void:
		if n.get_script() == BossTitle:
			_all.append(n as Control))      # 剑冢的 HUD 里也常驻一个，谁先放起来看谁
	change_scene_to_file(sc)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_bad += int(not ok)
	print("[bt-live] ", "OK   " if ok else "FAIL ", what)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var primed := false
	while _ttl == null:
		await process_frame
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for c: Variant in _all:
			if not is_instance_valid(c):
				continue
			if bool((c as Control).call("busy")):
				_ttl = c
			elif str((c as Control).get("_mesh_of")) != "":
				primed = true
		if Time.get_ticks_msec() - t0 > 240000:
			print("[bt-live] FAIL 四分钟没等到题名")
			quit(1)
			return
	if float(_ttl.get("_t")) < 0.0:      # 巢穴首领这种临时刷的：show_realm 自己分几帧备
		var f0 := Engine.get_process_frames()
		while float(_ttl.get("_t")) < 0.0:
			await process_frame
		_check(true, "没提前备：分 %d 帧备完才起字" % (Engine.get_process_frames() - f0))
	else:
		_check(primed, "起字前网格已经备好")
	var total := float(_ttl.call("_in_len")) + float(_ttl.get("hold"))
	var want := AT.filter(func(v: float) -> bool: return v < total).size()
	print("[bt-live] 「%s」| %s" % [str(_ttl.get("_text")), str(_ttl.get("_sub"))])
	var i := 0
	var worst := 0.0
	var at := 0.0
	var sum := 0.0
	var n := 0
	var skip := 2
	while is_instance_valid(_ttl) and bool(_ttl.call("busy")):
		await process_frame
		if _off:
			_ttl.modulate.a = 0.0
			_ttl.hide()
			i = AT.size()
		if skip > 0:
			skip -= 1
		else:
			var ms := root.get_process_delta_time() * 1000.0
			if ms > worst:
				worst = ms
				at = float(_ttl.get("_t"))
			sum += ms
			n += 1
		if i < AT.size() and float(_ttl.get("_t")) >= float(AT[i]):
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg("res://_shots/preview/btl_%s_%02d.jpg" % [_tag, i], 0.9)
			print("[bt-live] 图 %d t=%.2f 让 %s" % [i, float(_ttl.get("_t")), str(_ttl.get("_sway"))])
			i += 1
			skip = 2
	print("[bt-live] 放的时候平均 %.1f ms、最慢 %.1f ms（第 %.2f 秒；不算截图帧）" % [sum / maxf(n, 1), worst, at])
	_check(i >= want, "从头放到尾（%d 张）" % i)
	_check(not _ttl.visible, "放完收掉")
	print("[bt-live] 失败 %d" % _bad)
	quit(int(_bad > 0))
