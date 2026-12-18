extends SceneTree
## 地名提示进真关卡看一遍（2026-12-16）：起涩谷，走几个地方截图，查推荐战力、和播报 / Boss 血条不打架。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . _shots/atl --resolution 1600x900 -s res://_tasks/vivid/area_toast_live.gd -- --max-lv --at-tag=pc [--touch]
## 出 _shots/preview/atl_<tag>_*.jpg，日志 [at-live]。
const CS := preload("res://scripts/combat_stats.gd")

var _tag := "pc"
var _bad := 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--at-tag="):
			_tag = a.trim_prefix("--at-tag=")
	change_scene_to_file("res://scripts/city/city_test.tscn")
	_run.call_deferred()


func _wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func _check(ok: bool, what: String) -> void:
	_bad += int(not ok)
	print("[at-live] ", "OK   " if ok else "FAIL ", what)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("res://_shots/preview/atl_%s_%s.jpg" % [_tag, nm], 0.9)


func _find(n: Node) -> Node:
	if n.has_method("rec_power"):
		return n
	for c: Node in n.get_children():
		var r := _find(c)
		if r != null:
			return r
	return null


func _run() -> void:
	var mgr: Node = null
	var t0 := Time.get_ticks_msec()
	while mgr == null or mgr.get("hud") == null:
		await process_frame
		mgr = _find(root)
		if Time.get_ticks_msec() - t0 > 180000:
			print("[at-live] FAIL 关卡没起来")
			quit(1)
			return
	var hud: Node = mgr.get("hud")
	var fx: Control = hud.get("_title_fx")
	var player: Node3D = mgr.get("player")
	var level: Node = mgr.get("level")
	var geo: RefCounted = mgr.get("geo")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m: Node = level.get_parent()
	var seen := false
	while m.get("_switching") == true:
		seen = seen or bool(fx.call("busy"))
		await process_frame
	_check(not seen, "载入画面盖着时地名不放")
	await _until(fx, 1.0)
	print("[at-live] 进图：%s | %s" % [str(fx.get("_text")), str(fx.get("_sub"))])
	_check(str(fx.get("_text")) == "涩谷" and str(fx.get("_sub")).contains("推荐战力"), "揭开以后题图名 + 推荐战力")
	var ts: Control = hud.get("_toasts")
	var tw := 0.0
	for c: Control in ts.get_children():
		tw = maxf(tw, c.size.x)
	_check(ts.position.x + ts.size.x - tw >= 0.5 * fx.size.x + float(fx.call("half_w")) or ts.position.y >= float(fx.call("bottom")), "提示条没压到地名")
	await _shot("enter")
	await _idle(hud)
	# 播报先亮、地名后到：排在下面，播报走了滑回顶上
	var bn: Control = hud.get("_banner")
	hud.call("banner", "击败 潮汐巨像", "遗藏已现，速取", Color(1.0, 0.85, 0.4))
	await _until(bn, 0.8)
	hud.call("title", "滨水步道", "涩谷 · 推荐战力 [color=#ffe3a6]8.95万[/color]", Color("ffd98a"))
	await _until(fx, 0.8)
	_check(float(fx.get("top_px")) >= float(bn.call("bottom")), "播报亮着时地名排到它下面")
	await _shot("under")
	while bool(bn.call("busy")):
		await process_frame
	await _wait(0.8)
	_check(not bool(fx.call("busy")) or (float(fx.get("top_px")) < 0.0 and absf(float(fx.get("_shift"))) < 8.0), "播报走了地名滑回顶上")
	await _idle(hud)
	# 走到新地方：自动题名；战力不够写红
	for e: Array in [["isle", Vector3(-470.0, 60.0, 1610.0), 90], ["pass", Vector3(435.0, 120.0, -1215.0), 5]]:
		var q: Vector3 = e[1]
		mgr.set("lv", int(e[2]))
		(player as Object).set("realm_idx", (int(e[2]) - 1) / 10)
		player.global_position = Vector3(q.x, float(level.call("floor_at", q.x, q.z, 400.0)) + 0.1, q.z)
		player.set("velocity", Vector3.ZERO)
		var t1 := Time.get_ticks_msec()
		while not bool(fx.call("busy")) and Time.get_ticks_msec() - t1 < 12000:
			await process_frame
		await _until(fx, 0.9)
		print("[at-live] %s：%s | %s" % [str(e[0]), str(fx.get("_text")), str(fx.get("_sub"))])
		var low := CS.power(int(player.get("realm_idx")), int(mgr.get("lv")), mgr.get("fx")) < float(mgr.call("rec_power", player.global_position))
		_check(bool(fx.call("busy")) and str(fx.get("_sub")).contains("#ff8a7a") == low, "走到新地方自动题名，不够才红（不够=%s）" % low)
		await _shot(str(e[0]))
		if str(e[0]) == "isle":
			hud.call("banner", "潮汐巨像  Lv.30", "镇守灯塔岛", Color(1.0, 0.35, 0.25))
			await _until(bn, 1.0)
			_check((bn.call("band_rect") as Rect2).position.y >= float(hud.get("_ban_under")), "播报大字排在地名下面")
			await _shot("banner")
			await _idle(hud)
	print("[at-live] 完：失败 %d" % _bad)
	quit(_bad)


## 等到 n 的钟走过 t 秒（题名 / 播报都按自己的钟走，卡顿时比墙钟慢）
func _until(n: Control, t: float) -> void:
	var t1 := Time.get_ticks_msec()
	while float(n.get("_t")) < t and Time.get_ticks_msec() - t1 < 8000:
		await process_frame


## 等地名和播报都放完
func _idle(hud: Node) -> void:
	while bool((hud.get("_title_fx") as Control).call("busy")) or bool((hud.get("_banner") as Control).call("busy")):
		await process_frame
