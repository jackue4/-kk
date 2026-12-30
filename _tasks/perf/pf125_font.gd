extends SceneTree
## PF-125 只在独立窗口进程内比较关页策略，生产代码和角色数据不接这些开关。
## --web-tier --quality=none --max-lv --pf125-mode=keep|new|full [--pf125-route=codex,draw] [--pf125-shots=目录]
## 斗法场用 --pf125-route=brawl 单列，它在当前网页房间没有入口。

const Cache := preload("res://scripts/pf104_font_cache.gd")
const Style := preload("res://scripts/ui_style.gd")
const GATE := "res://scripts/entry_gate.gd"
const MIB := 1048576.0
var _main: Node
var _mode := ""
var _shots := ""
var _stamp := 0
var _prev := 0
var _frames := PackedFloat64Array()
var _error := ""


func _initialize() -> void:
	# 桌面系统字和手机随包字的缓存不同，必须在主场景加载前决定字体。
	Style.force_bundled = true
	_mode = _opt("--pf125-mode=", "keep")
	_shots = _opt("--pf125-shots=", "")
	process_frame.connect(_tick)
	_run.call_deferred()


func _opt(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _run() -> void:
	if DisplayServer.get_name() == "headless" or _mode not in ["keep", "new", "full"]:
		_finish("需要图形窗口与有效模式")
		return
	if not _shots.is_empty() and DirAccess.make_dir_recursive_absolute(_shots) != OK:
		_finish("无法创建截图目录")
		return
	var ts := TextServerManager.get_primary_interface()
	if _mode == "new" and not ts.has_method("font_remove_size_cache"):
		_finish("当前引擎不提供单字号释放接口")
		return
	var route := _opt("--pf125-route=", "codex,draw").split(",", false)
	if route.is_empty() or change_scene_to_file("res://scenes/main.tscn") != OK:
		_finish("入口不可用")
		return
	create_timer(300.0, true, false, true).timeout.connect(func() -> void: _finish("整轮超时"))
	var deadline := Time.get_ticks_msec() + 120000
	var seen_prime := false
	var ready_for_run := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		_main = current_scene
		if not is_instance_valid(_main) or _main.get("hud") == null:
			continue
		var hud: Node = _main.get("hud")
		var priming := false
		for child: Node in hud.get_children():
			var script := child.get_script() as Script
			if script != null and script.resource_path.ends_with("/glyph_prime.gd"):
				priming = true
				seen_prime = true
				break
		var player: Node = _main.get("player")
		if seen_prime and not priming and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and _main.get("hub") != null and not bool(_main.get("_switching")) and not paused:
			ready_for_run = true
			break
	if not ready_for_run or bool(_main.get("_server_room")) or Cache.baseline:
		_finish("随包预排未结束、房间模式或启用了 PF104 旧基线")
		return
	await _wait_ms(1200)
	_emit("setup", {"window": [root.size.x, root.size.y], "os": root.get_oversampling(), "route": Array(route),
			"renderer": RenderingServer.get_current_rendering_method(), "mobile": _main.get("_mobile"),
			"baked": ResourceLoader.exists("res://assets/fonts/msdf_baked.res"), "bundled": not Style.system_fonts()})
	_snap("hub")
	for key: String in route:
		if key not in ["inherit", "codex", "draw", "brawl"]:
			_finish("未知入口 " + key)
			return
		for turn in [1, 2]:
			await _visit(key, turn)
			if not _error.is_empty():
				_finish(_error)
				return
	_finish("")


func _visit(key: String, turn: int) -> void:
	var tag := "%s%d" % [key, turn]
	var cache_before := Cache.last.duplicate()
	var before := _snap(tag + ".before")
	await _wait_ms(100)
	_begin()
	var ui: Node
	if key == "brawl":
		if not bool(await _main.call("brawl_swap_in")):
			_error = "本地斗法场未能入场"
			return
		await _wait_ms(2600)
	else:
		# 使用实际入口载入页和线程清单，图鉴、抽传承各自独立开关，不在传承壳内伪造切换。
		(_main.get("hud") as Node).call("_gate", key)
		var limit := Time.get_ticks_msec() + 45000
		while Time.get_ticks_msec() < limit:
			await process_frame
			ui = get_first_node_in_group("inherit_ui")
			if is_instance_valid(ui) and str(ui.get("_key")) == key and is_instance_valid(ui.get("page")):
				var gate := ResourceLoader.get_cached_ref(GATE) as GDScript
				if gate == null or not bool(gate.call("busy")):
					break
		if Time.get_ticks_msec() >= limit or not is_instance_valid(ui):
			_error = tag + " 开页超时"
			return
		await _wait_ms(800)
	_end(tag + ".open")
	_snap(tag + ".open")
	await _shot(tag)
	await _wait_ms(100)
	_begin()
	if key == "brawl":
		await _fly_out()
	else:
		ui.call("close")
		var limit := Time.get_ticks_msec() + 10000
		while (is_instance_valid(ui) or paused) and Time.get_ticks_msec() < limit:
			await process_frame
		if is_instance_valid(ui) or paused:
			_error = tag + " 关页超时"
			return
	if not _error.is_empty():
		return
	await _wait_ms(500)
	_end(tag + ".close")
	_snap(tag + ".closed")
	# 主动清除与真实关页分开计时。两组都在同一取样点隔帧，排除截图及统计打印成本。
	await _wait_ms(100)
	_begin()
	var count := 0
	var natural := Cache.last != cache_before
	var start := Time.get_ticks_usec()
	if _mode == "new":
		count = _drop_added(before)
	elif _mode == "full":
		count = Cache.clear(_main)
	var clear_ms := (Time.get_ticks_usec() - start) / 1000.0
	await _wait_ms(1200)
	_end(tag + ".after", {"natural_pf104": natural, "clear_ms": clear_ms, "removed_calls": count})
	_snap(tag + ".rest")
	if turn == 2:
		await _shot(tag + "_hub")


func _fly_out() -> void:
	# 沿用斗法场自检的天窗穿越，验证实际 brawl_swap_out 回城，不能用另一个带黑场的退出路径代替。
	var lv: Node = _main.get("level")
	var portal: Node = lv.get("exit_win") if lv != null else null
	if not is_instance_valid(portal):
		_error = "斗法场天窗未就绪"
		return
	var player: Node3D = _main.get("player")
	var at: Vector3 = portal.call("center")
	player.call("enter_air_combat")
	player.global_position = at + Vector3(0, 0, -8)
	player.set("velocity", Vector3.ZERO)
	await _wait_ms(500)
	player.global_position = at + Vector3(0, 0, -2)
	await process_frame
	var limit := Time.get_ticks_msec() + 4000
	while _main.get("level") != null and Time.get_ticks_msec() < limit:
		player.global_position += Vector3(0, 0, 0.6)
		player.set("velocity", Vector3(0, 0, 30))
		await process_frame
	if _main.get("level") != null or not bool(_main.call("_in_hub")):
		_error = "斗法场天窗未完成回城"


func _wait_ms(duration: int) -> void:
	var end := Time.get_ticks_msec() + duration
	while Time.get_ticks_msec() < end:
		await process_frame


func _begin() -> void:
	_frames = PackedFloat64Array()
	_stamp = Time.get_ticks_usec()
	_prev = _stamp


func _tick() -> void:
	if _stamp != 0:
		var now := Time.get_ticks_usec()
		_frames.append(float(now - _prev) / 1000.0)
		_prev = now


func _end(tag: String, row := {}) -> void:
	row["wall_ms"] = float(Time.get_ticks_usec() - _stamp) / 1000.0
	_stamp = 0
	_frames.sort()
	var n := _frames.size()
	row["tag"] = tag
	row["frames"] = n
	if n > 0:
		row["p50"] = _frames[ceili(n * 0.5) - 1]
		row["p95"] = _frames[ceili(n * 0.95) - 1]
		row["max_ms"] = _frames[n - 1]
	_emit("timing", row)


func _shot(tag: String) -> void:
	if _shots.is_empty():
		return
	await RenderingServer.frame_post_draw
	var file := _shots.path_join("pf125_%s_%s.png" % [_mode, tag])
	if root.get_texture().get_image().save_png(file) != OK:
		_error = "截图写入失败 " + file


func _faces() -> Dictionary:
	# 与正式 PF-104 枚举同一集合，只保留本次扫描有效的 RID，不跨关页持有任何页面资源。
	var out := {}
	for font: Font in Cache._fonts(_main):
		for rid: RID in font.get_rids():
			if rid.is_valid():
				out[rid.get_id()] = rid
	return out


func _key(rid: RID, size: Vector2i) -> String:
	return "%d/%d/%d" % [rid.get_id(), size.x, size.y]


func _snap(tag: String) -> Dictionary:
	var row := {"tag": tag, "static": OS.get_static_memory_usage(),
			"tex": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))}
	var ts := TextServerManager.get_primary_interface()
	var keys := {}
	var totals := {}
	var rows: Array = []
	var raw := 0
	var unique := 0
	var seen := {}
	for rid: RID in _faces().values():
		var info: Array = ts.font_get_size_cache_info(rid)
		var label := ts.font_get_name(rid)
		var msdf := ts.font_is_multichannel_signed_distance_field(rid)
		# 链接变体有时共享同一套贴图，按 PF-10d 同名同字重同缓存指纹去重，同时保留原始字节上界。
		var sig := [label, ts.font_get_style_name(rid), msdf, ts.font_get_embolden(rid), str(info)]
		var duplicate := seen.has(sig)
		seen[sig] = true
		for entry: Dictionary in info:
			var sz: Vector2i = entry.get("size_px", Vector2i.ZERO)
			keys[_key(rid, sz)] = true
			var image := int(entry.get("textures_size", 0)) / 2
			raw += image
			if duplicate:
				continue
			unique += image
			var name := label + (" MSDF" if msdf else " bitmap")
			totals[name] = int(totals.get(name, 0)) + image
			# 逐号保留描边和过采样倍率，避免把实际像素尺寸直接当作设计字号。
			rows.append([name, sz.x, sz.y, entry.get("viewport_oversampling", 0), image, entry.get("glyphs", 0), entry.get("textures", 0)])
	row["faces"] = totals
	row["img"] = unique
	row["raw"] = raw
	row["count"] = keys.size()
	row["mb"] = unique / MIB
	_emit("snap", row)
	# 分批打印避免移动端日志截断，统计体和帧时段互相隔离。
	for i in range(0, rows.size(), 12):
		_emit("sizes", {"tag": tag, "rows": rows.slice(i, i + 12)})
	return keys


func _drop_added(before: Dictionary) -> int:
	# 只比较新出现的整组位图字号。已有字号中新添的字和开机烘焙的 MSDF 都保留，避免扩大影响范围。
	var ts := TextServerManager.get_primary_interface()
	var calls := 0
	for rid: RID in _faces().values():
		if ts.font_is_multichannel_signed_distance_field(rid):
			continue
		var removed := {}
		for entry: Dictionary in ts.font_get_size_cache_info(rid):
			var sz: Vector2i = entry.get("size_px", Vector2i.ZERO)
			if sz.x > 0 and not removed.has(sz) and not before.has(_key(rid, sz)):
				removed[sz] = true
				ts.call("font_remove_size_cache", rid, sz)
				calls += 1
	return calls


func _emit(kind: String, row: Dictionary) -> void:
	row["mode"] = _mode
	print("PF125 ", kind, " ", JSON.stringify(row))


func _finish(reason: String) -> void:
	_stamp = 0
	var failure := reason if not reason.is_empty() else _error
	_emit("result", {"ok": failure.is_empty(), "reason": failure})
	quit(0 if failure.is_empty() else 1)
