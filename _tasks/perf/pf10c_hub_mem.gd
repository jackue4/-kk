extends SceneTree
## PF-10c 主城常驻内存探针（M-01 斗法场预建常驻、M-02 试剑台 / 剑冢 Boss / 陪练开机就建、M-12 进关卡后主城传送门视口和全景天空常驻）。
## 窗口运行（在 游戏源码/ 下；headless 没有显存读数，直接退出）：
##   新路径：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf10c_hub_mem.gd -- --web-tier --max-lv
##   旧路径：同上再加 --pf10c-baseline
## 可选：--pf10c-rounds=3（往返次数）· --pf10c-city（最后进一次涩谷，读主城残留后回城）· --pf10c-natural（斗法场按后台预算自然建完，量建场时长；默认赶工建）
##       · --pf10c-keep-hall（试剑台离开后不释放，对照「保留」方案）
## 读数：OS.get_static_memory_usage()、Performance 的 RENDER_TEXTURE_MEM_USED / RENDER_BUFFER_MEM_USED / RENDER_VIDEO_MEM_USED、
##       OBJECT_COUNT / OBJECT_NODE_COUNT / OBJECT_ORPHAN_NODE_COUNT / OBJECT_RESOURCE_COUNT。每行 PF10C READ，末行 PF10C RESULT。
## 流程：
##   A 开机进主城静置
##   B 试剑台四样逐项建（新路径：主城里直接调 main.pf10c_hall_step，建好停着）→ 释放；旧路径开机就建了，跳过
##   C 斗法场：主角站到入口 20 米处等后台建开始 → 建完 → 释放（旧路径不释放：旧路就是一直留着）
##   R 「主城 → 斗法场 → 主城 → 试剑台 → 主城」往返 N 次，每次回城后读一次
##   D（--pf10c-city）进涩谷读一次 + 列主城残留（透视门视口、隧道视口），回城再读一次
## PF-10e（M-05）加的：带任一 `--pf10e*` 参数时，每次 READ 后再出 PF10E CACHE / RL / KEEP / FONT 几行（回城的读数加 PF10E LEFT 清单），
##   见 _tasks/perf/pf10e_census.gd。
##   --pf10e              只开普查（游戏照新路：回主城清关卡缓存）
##   --pf10e-baseline     游戏里不清关卡缓存（main._pf10e_mark / _pf10e_drop 不做），对照用
##   --pf10e-levels=mulan,desert,city   L 段：每张图进两次（第 2 次量「清过缓存后再进」的黑场时长和揭幕后 2 秒内最长帧），进出各读一次
##   --pf10e-exp          E 段（最后做，会改游戏状态）：E1 剥掉只剩 _keep 拿着的材质的贴图、E2 清字库字号缓存，各读一次（量能省多少）
## 自检代码只放 _tasks/，不进导出包。

const MAIN_SCENE := "res://scenes/main.tscn"
const PF10E := preload("res://_tasks/perf/pf10e_census.gd")
const MB := 1048576.0
const WATCHDOG_S := 900.0

var _args := OS.get_cmdline_user_args()
var _base := false
var m: Node = null
var _rows: Array = []        # 每次读数（Dictionary）
var _notes: Array = []       # 结果行里要带的数（String）
var _done_flag := false
var _census := false         # PF-10e：带了 --pf10e* 才普查


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	_base = _args.has("--pf10c-baseline")
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	if DisplayServer.get_name() == "headless":
		_done("reason=headless（要窗口跑：显存读数在 headless 下是 0）")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("reason=scene")
		return
	# 等主城开好、开机预热（--web-tier 会预热）做完、黑幕揭开
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var fade: Variant = (m.get("level_ui") as Node).get("_fade") if m.get("level_ui") != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null or m.get("hub") == null:
		_done("reason=no_hub（主城没开：别带会走老大厅的自检参数）")
		return
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("PF10C SETUP mode=%s renderer=%s web_tier=%s hall_lazy=%s keep_hall=%s boot_s=%.1f" % [
		"baseline" if _base else "new", RenderingServer.get_current_rendering_method(), str(_args.has("--web-tier")),
		str(m.get("_hall_lazy")), str(_args.has("--pf10c-keep-hall")), float(Time.get_ticks_msec() - t0) / 1000.0])
	for a: String in _args:
		if a.begins_with("--pf10e"):
			_census = true
	if _census:
		print("PF10E SETUP mode=%s levels=%s exp=%s" % ["baseline" if bool(m.get("_pf10e_base")) else "new", _arg("--pf10e-levels=", "-"),
				str(_args.has("--pf10e-exp"))])
		PF10E.prepare()      # 扫路径表放在 A 读数之前（表本身占的内存不算进后面的差值）
	_to_spawn()
	await _settle(4.0)
	var a := _read("A 主城静置（开机）")

	# ---- B 试剑台四样逐项 ----
	if bool(m.get("_hall_lazy")):
		var names := ["老大厅", "斗法台陪练", "剑冢Boss", "回主城的门"]
		var prev := a
		for i in 4:
			var ts := Time.get_ticks_usec()
			m.call("pf10c_hall_step", i)
			var ms := float(Time.get_ticks_usec() - ts) / 1000.0
			await _settle(1.5)
			var r := _read("B%d +%s" % [i, names[i]])
			_notes.append("hall_%d_ms=%.1f hall_%d_static=%+.2f hall_%d_tex=%+.2f hall_%d_nodes=%+d" % [i, ms, i, _d(r, prev, "static_mb"),
					i, _d(r, prev, "tex_mb"), i, int(r["nodes"]) - int(prev["nodes"])])
			prev = r
		_notes.append("hall_all_static=%+.2f hall_all_tex=%+.2f hall_all_buf=%+.2f hall_all_nodes=%+d" % [_d(prev, a, "static_mb"),
				_d(prev, a, "tex_mb"), _d(prev, a, "buf_mb"), int(prev["nodes"]) - int(a["nodes"])])
		m.call("_set_hall_active", false)       # 按需建的那套：停用的同时释放
		await _settle(2.0)
		var rb := _read("B 试剑台释放后")
		_notes.append("hall_release_static=%+.2f hall_release_tex=%+.2f" % [_d(rb, a, "static_mb"), _d(rb, a, "tex_mb")])
	else:
		print("PF10C NOTE 试剑台开机就建了（旧路径 / legacy）：逐项读数看新路径那一遍的 B 段；两遍的 A 段之差 = 开机常驻差")

	# ---- C 斗法场后台建 ----
	var c0 := _read("C0 斗法场建前")
	var entry := _entry()
	if entry != null:
		_place_at(entry.global_position + Vector3(0.0, 0.0, 20.0))
	var tc := Time.get_ticks_msec()
	while m.get("brawl_cache") == null and Time.get_ticks_msec() - tc < 30_000:
		await process_frame
	var cache: Node = m.get("brawl_cache")
	_notes.append("brawl_start_s=%.1f" % (float(Time.get_ticks_msec() - tc) / 1000.0))
	if cache == null:
		print("PF10C NOTE 30 秒内斗法场没开始建（门 %s）" % ("找到了" if entry != null else "没找到"))
	else:
		var natural := _args.has("--pf10c-natural")
		if not natural:
			m.call("brawl_rush")
		var tb := Time.get_ticks_msec()
		var worst := 0.0
		_t_prev = 0
		while is_instance_valid(cache) and not bool(cache.get("built")) and Time.get_ticks_msec() - tb < 240_000:
			await process_frame
			worst = maxf(worst, _last_dt() * 1000.0)
		_notes.append("brawl_build_s=%.1f brawl_build_%s=1 brawl_build_worst_ms=%.1f" % [float(Time.get_ticks_msec() - tb) / 1000.0,
				"natural" if natural else "rush", worst])
		_to_spawn()
		await _settle(3.0)
		var c1 := _read("C1 斗法场已预建（藏着）")
		_notes.append("brawl_static=%+.2f brawl_tex=%+.2f brawl_buf=%+.2f brawl_nodes=%+d" % [_d(c1, c0, "static_mb"), _d(c1, c0, "tex_mb"),
				_d(c1, c0, "buf_mb"), int(c1["nodes"]) - int(c0["nodes"])])
		if not _base:
			m.call("brawl_release")
			await _settle(2.5)
			var c2 := _read("C2 斗法场释放后")
			_notes.append("brawl_release_static=%+.2f brawl_release_tex=%+.2f" % [_d(c2, c0, "static_mb"), _d(c2, c0, "tex_mb")])

	# ---- R 往返 ----
	var rounds := int(_arg("--pf10c-rounds=", "3"))
	var backs_brawl: Array = []
	var backs_hall: Array = []
	for r in rounds:
		# 主城 → 斗法场（靠近入口；没建的话 swap_in 自己赶工建，光幕后面等）
		if entry != null:
			_place_at(entry.global_position + Vector3(0.0, 0.0, 20.0))
		await _settle(0.5)
		var tin := Time.get_ticks_msec()
		var ok := bool(await m.call("brawl_swap_in", null))
		var in_ms := Time.get_ticks_msec() - tin
		_notes.append("r%d_brawl_in_ms=%d" % [r + 1, in_ms])
		if not ok:
			print("PF10C NOTE 第 %d 轮进斗法场失败" % (r + 1))
		else:
			await _settle(3.0)
			_read("R%d 斗法场内" % (r + 1))
			m.call("brawl_swap_out", Transform3D.IDENTITY, 0.0)
			await process_frame
		_to_spawn()
		await _settle(3.0)
		backs_brawl.append(_read("R%d 斗法场→回城" % (r + 1)))
		# 主城 → 试剑台 → 主城
		var th := Time.get_ticks_msec()
		await m.call("_goto_test_hall")
		_notes.append("r%d_hall_in_ms=%d" % [r + 1, Time.get_ticks_msec() - th])
		await _settle(3.0)
		_read("R%d 试剑台内" % (r + 1))
		print("PF10C HUBLEFT R%d 试剑台内 %s" % [r + 1, _hub_left()])
		await m.call("_goto_hub")
		_to_spawn()
		await _settle(3.0)
		backs_hall.append(_read("R%d 试剑台→回城" % (r + 1)))

	# ---- D 涩谷（可选） ----
	if _args.has("--pf10c-city"):
		var lu: Node = m.get("level_ui")
		lu.set("mode", "solo")
		var td := Time.get_ticks_msec()
		m.call("_enter_level", "city")
		while Time.get_ticks_msec() - td < 300_000:
			await process_frame
			var lv: Variant = m.get("level")
			if lv != null and is_instance_valid(lv) and not bool(m.get("_switching")):
				break
		await _settle(6.0)
		_read("D 涩谷内")
		print("PF10C HUBLEFT 涩谷内 %s" % _hub_left())
		await m.call("_return_to_hall")
		_to_spawn()
		await _settle(4.0)
		_read("D 涩谷→回城")
		print("PF10C HUBLEFT 涩谷回城 %s" % _hub_left())

	# ---- L 各关卡进两次（PF-10e，可选） ----
	var lv_ids := _arg("--pf10e-levels=", "")
	for id: String in lv_ids.split(",", false):
		var lok := true
		for pass_i in 2:
			var tag := "L %s#%d" % [id, pass_i + 1]
			(m.get("level_ui") as Node).set("mode", "solo")
			var tl := Time.get_ticks_msec()
			m.call("_enter_level", id)
			lok = false
			while Time.get_ticks_msec() - tl < 300_000:
				await process_frame
				var lv: Variant = m.get("level")
				if lv != null and is_instance_valid(lv) and not bool(m.get("_switching")):
					lok = true
					break
			if not lok:
				print("PF10E NOTE %s 没进成（300 秒）" % tag)
				break
			var in_ms := Time.get_ticks_msec() - tl
			_t_prev = 0
			var worst := 0.0
			var tw := Time.get_ticks_msec()
			while Time.get_ticks_msec() - tw < 2000:
				await process_frame
				worst = maxf(worst, _last_dt() * 1000.0)
			_notes.append("l_%s_%d_in_ms=%d l_%s_%d_worst2s_ms=%.1f" % [id, pass_i + 1, in_ms, id, pass_i + 1, worst])
			await _settle(4.0)
			_read(tag + " 内")
			await m.call("_return_to_hall")
			_to_spawn()
			await _settle(4.0)
			_read(tag + " →回城")
			_notes.append("l_%s_%d_drop=%s" % [id, pass_i + 1, str(m.get("pf10e_last")).replace(" ", "_")])
		if not lok:
			break

	# ---- E 实验（PF-10e，可选，最后做：会改游戏状态） ----
	if _args.has("--pf10e-exp"):
		var ns := PF10E.strip_keep(m)
		await _settle(2.0)
		_read("E1 剥_keep贴图（实验）")
		var nf := PF10E.clear_fonts(m)
		await _settle(2.0)
		_read("E2 清字库缓存（实验）")
		_notes.append("e1_stripped_mats=%d e2_font_rids=%d" % [ns, nf])
	if _census:
		_notes.append("pf10e_mode=%s" % ("baseline" if bool(m.get("_pf10e_base")) else "new"))

	# ---- 结果 ----
	var drift := _drift(backs_hall)
	var drift_b := _drift(backs_brawl)
	var last: Dictionary = backs_hall.back() if not backs_hall.is_empty() else a
	_done("mode=%s a_static=%.1f a_tex=%.1f a_buf=%.1f a_nodes=%d a_objs=%d last_static=%.1f last_tex=%.1f last_nodes=%d hall_back_drift_static=%s brawl_back_drift_static=%s %s" % [
		"baseline" if _base else "new", a["static_mb"], a["tex_mb"], a["buf_mb"], a["nodes"], a["objs"],
		last["static_mb"], last["tex_mb"], last["nodes"], drift, drift_b, " ".join(PackedStringArray(_notes))])


# ---------------------------------------------------------------- 工具

var _t_prev := 0
func _last_dt() -> float:
	var now := Time.get_ticks_usec()
	var dt := float(now - _t_prev) / 1000000.0 if _t_prev > 0 else 0.0
	_t_prev = now
	return dt


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _read(tag: String) -> Dictionary:
	var d := {
		"tag": tag,
		"static_mb": float(OS.get_static_memory_usage()) / MB,
		"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
	}
	_rows.append(d)
	print("PF10C READ %-22s static %7.1f MB | tex %6.1f MB | buf %6.1f MB | video %6.1f MB | obj %6d | node %6d | orphan %4d | res %5d" % [
		tag, d["static_mb"], d["tex_mb"], d["buf_mb"], d["vid_mb"], d["objs"], d["nodes"], d["orphans"], d["res"]])
	if _census:
		PF10E.census(tag, m)
	return d


func _d(x: Dictionary, y: Dictionary, k: String) -> float:
	return float(x[k]) - float(y[k])


## 回城读数相对第一次回城的最大偏差（规范 §2.4：往返 3 次回落到首次 ±10%）
func _drift(rows: Array) -> String:
	if rows.size() < 2:
		return "na"
	var f := float((rows[0] as Dictionary)["static_mb"])
	var worst := 0.0
	for r: Dictionary in rows:
		worst = maxf(worst, absf(float(r["static_mb"]) - f))
	return "%.1fMB/%.1f%%" % [worst, 100.0 * worst / maxf(f, 0.001)]


func _entry() -> Node3D:
	var hub: Node = m.get("hub")
	var r: Node3D = hub.get("_root") if hub != null else null
	return r.get_node_or_null("BrawlEntry") as Node3D if r != null else null


func _place_at(p: Vector3) -> void:
	var hub: Node = m.get("hub")
	var player: Node3D = m.get("player")
	var q := p
	q.y = float(hub.call("ground", q.x, q.z)) + 0.1
	player.global_position = q
	player.set("velocity", Vector3.ZERO)


func _to_spawn() -> void:
	var hub: Node = m.get("hub")
	if hub != null and bool(hub.get("active")):
		_place_at(hub.call("spawn_point"))


## 主城留在树上的大件：两道透视门的副本视口、空间隧道视口（尺寸 / 更新模式）（老主城全景天空那两张图 2026-12-12 随老主城删了，不再列）
func _hub_left() -> String:
	var hub: Node = m.get("hub")
	var parts: PackedStringArray = []
	for nm: String in ["FarmGatePortal", "FarmBackPortal"]:
		var p: Node = hub.get_node_or_null(nm) if hub != null else null
		var vp: SubViewport = p.get_node_or_null("PortalView") as SubViewport if p != null else null
		parts.append("%s=%s" % [nm, ("%dx%d/upd%d" % [vp.size.x, vp.size.y, vp.render_target_update_mode]) if vp != null else "无"])
	var j: Node = m.get_node_or_null("SpaceJump")
	var sub: Variant = j.get("_sub") if j != null else null
	parts.append("SpaceJump=%s" % (("%dx%d/upd%d" % [(sub as SubViewport).size.x, (sub as SubViewport).size.y, (sub as SubViewport).render_target_update_mode])
			if sub is SubViewport else "无"))
	parts.append("brawl_cache=%s hall=%s" % [str(m.get("brawl_cache") != null), str(m.get("hall") != null)])
	return " ".join(parts)


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF10C RESULT " + msg)
	quit(0)
