extends SceneTree
## PF-14h（R-41，方案 A）：关卡小地图静态底图探针。窗口跑，主控执行；_tasks/ 不进导出包。
##
## 流程：开 main.tscn → 等人在主城 → 对 LevelMap.BAKES 里每个关卡（涩谷 city / 斗法场 brawl / 教学场 tutor_basic）：
##   main._enter_level(<id>) → 等进场完、再等 SETTLE_S 秒 → 取 hud._lvmap（hud.gd 挂的 level_minimap.gd）：
##   1. 底图与视口：static_ok（用上静态底图）/ why（没用上的原因）/ 底图尺寸；小地图节点下的 SubViewport 个数；
##      整棵场景树的 SubViewport 个数和路径（别的系统的视口也列出来，主控自己甄别）。
##   2. 分段测（每段一行 PF14H PHASE）：
##      · still：主角钉在原地 STILL_S 秒；
##      · fly：80 m/s 飞 FLY_S 秒（涩谷从 x = 720 往 +x 直飞，第 3 秒过接缝折回；斗法场 / 教学场绕圈）；
##      · boss（只涩谷）：直接调 Boss 导演 start()，等 BOSS_S 秒，看小地图有没有红菱（boss_marks）。
##      每段：帧数、帧时 p50 / p95 / max、>100 ms 帧数；lm_us = level_minimap._process 每帧微秒（含扫描、实拍时含 _snap 的 CPU 部分），
##      scan_us = 其中标记扫描每帧均摊；mm_us = minimap.gd 自身每帧微秒（PF-14e 的计数）；snaps = 这段重拍次数；
##      main_dc / main_prim = 主视口每帧绘制调用 / 图元最大值；shot_frames / shot_dc / shot_prim = 拍摄视口真画了的帧数和那几帧的最大值；
##      wraps = 这段折回次数。
##   3. 截图对比（底图 vs 实拍，still 段之后、Boss 开打之前）：底图文件在就做（两档都做）。在主角当前位置用 bake_mode 的 LevelMap 按实拍逻辑拍一张
##      （藏起主角 / 怪 / 特效，同烘焙），从底图里裁出同一块 640 米见方，逐字节比：cmp_mean（0–255 平均差）、cmp_big（差 > 32 的字节占比）。
##      左底图右实拍拼一张存 res://_shots/preview/pf14h_cmp_<id>.jpg；拍完放掉临时视口，再数一次 SubViewport（vp_after_cmp）。
##   4. 游戏画面截图（看左上角小地图）：res://_shots/preview/pf14h_<mode>_<id>.jpg。
##   → 回主城，记一行 PF14H MEM（静态内存 / 贴图内存 / 显存）。--cycles=N 整轮重复 N 次（看三次进出后内存回落）。
## 末行：
##   PF14H RESULT pass=<bool> mode=<static|baseline> renderer=… levels=<id:static_ok:lm_vp,…> snaps=<静态档合计重拍> cmp=<id:mean,…>
##                still_lm_us=… fly_lm_us=… max_ms=… spikes100=… fails=<…>
## 判定：
##   默认档：每个关卡都用上静态底图（static_ok）、小地图下没有 SubViewport、各段 0 次重拍、cmp_mean ≤ CMP_MAX、涩谷 boss 段有红菱。
##   对照档（--pf14h-baseline）：只证明走的是旧路径（小地图下有 SubViewport、static_ok = false）；帧时、重拍帧由主控对比两档。
##   底图没烘（static_why = not_baked）直接判不过，先跑 _tasks/minimap/bake_level_minimap.gd 再 --import。
##
## 参数（都在 `--` 之后）：
##   --pf14h-baseline     level_minimap.gd 走 PF-14h 之前的旧路径（脚本自己读）
##   --only=city,brawl    只测这几个关卡 id
##   --cycles=N           整轮进出几次（默认 1；验收内存回落用 3）
##   --touch              手机档（main.gd 自己读）
## 例：Godot_console.exe --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/perf/pf14h_minimap.gd -- [--pf14h-baseline] [--cycles=3]
## 故意不写 class_name。

const LevelMap := preload("res://scripts/vivid/level_minimap.gd")
const MAIN_SCENE := "res://scenes/main.tscn"
const SETTLE_S := 5.0
const STILL_S := 5.0
const FLY_S := 6.0
const BOSS_S := 5.0
const FLY_SPD := 80.0
const FLY_Y := 60.0
const CMP_MAX := 12.0
const SPIKE_MS := 100.0

var _m: Node = null
var _lm: Node = null
var _lv: Node = null
var _baseline := false
var _pin := Vector3.INF
var _fly := {}                   # 飞行：{"kind": "line"/"circle", "p0", "dir", "r", "t0"}
var _rec := false
var _last_us := 0
var _frames := PackedFloat64Array()
var _main_dc := 0
var _main_prim := 0
var _shot_frames := 0
var _shot_dc := 0
var _shot_prim := 0
var _fails: PackedStringArray = PackedStringArray()
var _levels: PackedStringArray = PackedStringArray()
var _cmps: PackedStringArray = PackedStringArray()
var _snaps_static := 0
var _still_us := PackedFloat64Array()
var _fly_us := PackedFloat64Array()
var _max_ms := 0.0
var _spikes := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish(false, "reason=headless")
		return
	var args := OS.get_cmdline_user_args()
	_baseline = args.has("--pf14h-baseline")
	var only := PackedStringArray()
	var cycles := 1
	for a: String in args:
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",", false)
		elif a.begins_with("--cycles="):
			cycles = clampi(int(a.trim_prefix("--cycles=")), 1, 10)
	process_frame.connect(_on_frame)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	if change_scene_to_file(MAIN_SCENE) != OK:
		_finish(false, "reason=scene")
		return
	if not await _wait_hub():
		_finish(false, "reason=main_not_ready")
		return
	_mem_line(0, "boot")
	for cy in cycles:
		for key: String in LevelMap.BAKES.keys():
			var b: Dictionary = LevelMap.BAKES[key]
			var id := String(b["id"])
			if not only.is_empty() and not only.has(id):
				continue
			await _test_level(key, b, cy == 0)
			await _back_to_hub()
			_mem_line(cy + 1, id)
	var ok := _fails.is_empty() and not _levels.is_empty()
	_finish(ok, "")


# ---------------------------------------------------------------- 每帧

func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _rec and _last_us > 0:
		var ms := float(now - _last_us) / 1000.0
		_frames.append(ms)
		_main_dc = maxi(_main_dc, _vp_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		_main_prim = maxi(_main_prim, _vp_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		var svp := _lm_vp()
		if svp != null:
			var dc := _vp_info(svp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			if dc > 0:
				_shot_frames += 1
				_shot_dc = maxi(_shot_dc, dc)
				_shot_prim = maxi(_shot_prim, _vp_info(svp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	_last_us = now
	if not is_instance_valid(_m):
		return
	var pl: Variant = _m.get("player")
	if pl is Node3D and is_instance_valid(pl):
		var target := _pin
		if not _fly.is_empty():
			var t := float(Time.get_ticks_usec() - int(_fly["t0"])) / 1.0e6
			if String(_fly["kind"]) == "line":
				target = (_fly["p0"] as Vector3) + (_fly["dir"] as Vector3) * FLY_SPD * t
				# 涩谷折回后关卡把人挪了 ±period：起点跟着挪，接着往前飞
				var lvw := int(_lv.get("wraps")) if is_instance_valid(_lv) and _lv.get("wraps") != null else 0
				if lvw != int(_fly.get("w0", lvw)):
					var per := float(_lv.call("period")) if _lv.has_method("period") else 0.0
					_fly["p0"] = (_fly["p0"] as Vector3) - (_fly["dir"] as Vector3) * per * float(lvw - int(_fly["w0"]))
					_fly["w0"] = lvw
					target = (_fly["p0"] as Vector3) + (_fly["dir"] as Vector3) * FLY_SPD * t
			else:
				var r := float(_fly["r"])
				var a := FLY_SPD * t / r
				target = Vector3(cos(a) * r, FLY_Y, sin(a) * r)
		if target != Vector3.INF:
			(pl as Node3D).global_position = target
			if "velocity" in pl:
				pl.set("velocity", Vector3.ZERO)
	_boss_auto_off()
	_unblock()


func _vp_info(rid: RID, info: int) -> int:
	return RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, info) \
			+ RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, info)


func _lm_vp() -> SubViewport:
	if _lm == null or not is_instance_valid(_lm):
		return null
	var v: Variant = _lm.get("_vp")
	return v as SubViewport if v is SubViewport and is_instance_valid(v) else null


## Boss 不自动开打（同 --no-boss；导演在 _enter_level 里紧跟关卡挂上，进场期间就关掉，免得天色进演出）
var _boss_off_lv: Node = null
var _boss_off_n := 0


func _boss_auto_off() -> void:
	var lv: Variant = _m.get("level")
	if lv == null or not is_instance_valid(lv):
		_boss_off_lv = null
		_boss_off_n = 0
		return
	if lv == _boss_off_lv:
		return
	_boss_off_n += 1
	if _boss_off_n % 10 != 1:
		return
	for c: Node in (lv as Node).get_children():
		if ("boss_script" in c) and ("auto" in c):
			c.set("auto", false)
			_boss_off_lv = lv
	if _boss_off_n > 600:
		_boss_off_lv = lv


func _unblock() -> void:
	var lv: Variant = _m.get("level")
	if lv != null and is_instance_valid(lv):
		var ui: Variant = (lv as Node).get("ui")
		if ui is Node and is_instance_valid(ui) and (ui as Node).has_method("is_open") and bool((ui as Node).call("is_open")):
			(ui as Node).call("close_card", true)
	if paused:
		paused = false


# ---------------------------------------------------------------- 一个关卡

func _test_level(key: String, b: Dictionary, first_cycle: bool) -> void:
	var id := String(b["id"])
	_m.call("_enter_level", id)
	var deadline := Time.get_ticks_msec() + 240_000
	_lv = null
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var v: Variant = _m.get("level")
		if v != null and is_instance_valid(v) and not bool(_m.get("_switching")):
			_lv = v
			break
	if _lv == null:
		_fails.append("%s:enter_timeout" % id)
		return
	if _lv.get_script() == null or (_lv.get_script() as Script).resource_path != key:
		_fails.append("%s:wrong_level" % id)
		return
	await _wait_s(SETTLE_S)
	var hud: Variant = _m.get("hud")
	_lm = (hud as Node).get("_lvmap") if hud != null else null
	if _lm == null or not is_instance_valid(_lm):
		_fails.append("%s:no_lvmap" % id)
		return
	# 1. 底图与视口
	var st_ok := bool(_lm.get("static_ok"))
	var why := String(_lm.get("static_why"))
	var tex_px := 0
	var info: Variant = _lm.call("map_tex", Vector3.ZERO)
	if info is Dictionary and (info as Dictionary).has("tex") and (info as Dictionary)["tex"] is Texture2D:
		tex_px = ((info as Dictionary)["tex"] as Texture2D).get_width()
	var lm_vps := _lm.find_children("*", "SubViewport", true, false).size()
	var all_vps := root.find_children("*", "SubViewport", true, false)
	var paths := PackedStringArray()
	for n: Node in all_vps:
		paths.append(str(root.get_path_to(n)))
	print("PF14H LEVEL id=%s static_ok=%s why=%s tex_px=%d lm_vp=%d tree_vp=%d tree_vp_paths=%s" % [id, st_ok, why if not why.is_empty() else "-",
			tex_px, lm_vps, all_vps.size(), ";".join(paths) if not paths.is_empty() else "-"])
	_levels.append("%s:%s:%d" % [id, st_ok, lm_vps])
	if _baseline:
		if st_ok or lm_vps < 1:
			_fails.append("%s:baseline_not_old_path" % id)
	else:
		if not st_ok:
			_fails.append("%s:static_off(%s)" % [id, why])
		if lm_vps > 0:
			_fails.append("%s:lm_has_subviewport" % id)
	# 2. 分段
	var pl := _m.get("player") as Node3D
	_pin = pl.global_position
	await _phase(id, "still", STILL_S, first_cycle)
	# 3. 截图对比：放在 still 之后、Boss 开打之前（PF-14h 返工：Boss 演出会把天色 / 卡通光照压成暗紫，
	#    底图是不开打时烘的，放在 boss 段之后比会把色差算进 cmp_mean）
	if first_cycle:
		await _compare(b, id)
		var after := root.find_children("*", "SubViewport", true, false).size()
		print("PF14H VP id=%s vp_after_cmp=%d lm_vp_after_cmp=%d" % [id, after, _lm.find_children("*", "SubViewport", true, false).size()])
	var per := float(b["period"])
	if per > 0.0:
		var w0 := int(_lv.get("wraps")) if _lv.get("wraps") != null else 0
		_fly = {"kind": "line", "p0": Vector3(per * 0.5 - 240.0, FLY_Y, 0.0), "dir": Vector3(1.0, 0.0, 0.0), "t0": Time.get_ticks_usec(), "w0": w0}
	else:
		var bound := 330.0 if id == "brawl" else 160.0
		_fly = {"kind": "circle", "r": minf(250.0, bound - 40.0), "t0": Time.get_ticks_usec()}
	await _phase(id, "fly", FLY_S, first_cycle)
	_fly = {}
	_pin = pl.global_position
	if id == "city":
		var dr: Node = _lv.get_node_or_null("CityBoss")
		if dr != null and dr.has_method("start"):
			dr.call("start")
			await _phase(id, "boss", BOSS_S, first_cycle)
			var bm := (_lm.get("_bosses") as Array).size()
			print("PF14H BOSS id=%s boss_marks=%d" % [id, bm])
			if bm < 1:
				_fails.append("%s:boss_not_marked" % id)
		else:
			print("PF14H BOSS id=%s boss_marks=-1 note=no_director" % id)
	# 4. 游戏画面（涩谷是 Boss 段之后，左上角能看到红菱）
	if first_cycle:
		await process_frame
		var img := root.get_texture().get_image()
		if img != null:
			if img.get_width() > 1000:
				img.resize(1000, int(1000.0 * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
			img.save_jpg("res://_shots/preview/pf14h_%s_%s.jpg" % ["baseline" if _baseline else "static", id], 0.85)
	_pin = Vector3.INF


func _phase(id: String, phase: String, secs: float, first_cycle: bool) -> void:
	var us0 := int(_lm.get("pf14h_us"))
	var sc0 := int(_lm.get("pf14h_scan_us"))
	var fr0 := int(_lm.get("pf14h_frames"))
	var sn0 := int(_lm.get("snaps"))
	var mm: Variant = _lm.get("map")
	var mm0 := int((mm as Node).get("pf14e_us")) if mm != null and (mm as Node).get("pf14e_us") != null else 0
	var w0 := int(_lv.get("wraps")) if _lv.get("wraps") != null else 0
	_frames = PackedFloat64Array()
	_main_dc = 0
	_main_prim = 0
	_shot_frames = 0
	_shot_dc = 0
	_shot_prim = 0
	_last_us = 0
	_rec = true
	await _wait_s(secs)
	_rec = false
	var n := _frames.size()
	var fr := maxi(int(_lm.get("pf14h_frames")) - fr0, 1)
	var lm_us := float(int(_lm.get("pf14h_us")) - us0) / float(fr)
	var scan_us := float(int(_lm.get("pf14h_scan_us")) - sc0) / float(fr)
	var mm_us := (float(int((mm as Node).get("pf14e_us")) - mm0) / float(fr)) if mm != null and (mm as Node).get("pf14e_us") != null else -1.0
	var snaps := int(_lm.get("snaps")) - sn0
	var wraps := (int(_lv.get("wraps")) - w0) if _lv.get("wraps") != null else 0
	var sorted := _frames.duplicate()
	sorted.sort()
	var p50 := sorted[int(n * 0.5)] if n > 0 else 0.0
	var p95 := sorted[mini(int(n * 0.95), n - 1)] if n > 0 else 0.0
	var mx := sorted[n - 1] if n > 0 else 0.0
	var spikes := 0
	var tot := 0.0
	for f: float in _frames:
		tot += f
		if f > SPIKE_MS:
			spikes += 1
	var fps := float(n) / (tot / 1000.0) if tot > 0.0 else 0.0
	print("PF14H PHASE id=%s phase=%s frames=%d fps=%.1f p50=%.2f p95=%.2f max=%.2f spikes100=%d lm_us=%.1f scan_us=%.1f mm_us=%.1f snaps=%d wraps=%d main_dc=%d main_prim=%d shot_frames=%d shot_dc=%d shot_prim=%d" % [
			id, phase, n, fps, p50, p95, mx, spikes, lm_us, scan_us, mm_us, snaps, wraps, _main_dc, _main_prim, _shot_frames, _shot_dc, _shot_prim])
	if first_cycle:
		_max_ms = maxf(_max_ms, mx)
		_spikes += spikes
		if phase == "still":
			_still_us.append(lm_us)
		elif phase == "fly":
			_fly_us.append(lm_us)
	if not _baseline:
		_snaps_static += snaps
		if snaps > 0:
			_fails.append("%s:%s_resnap(%d)" % [id, phase, snaps])


## 底图 vs 实拍：主角当前位置拍一张，从底图裁同一块比
func _compare(b: Dictionary, id: String) -> void:
	var content: Node = root.get_node_or_null("Content")
	var p := String(content.call("path", String(b["pack"]), String(b["rel"]))) if content != null else ""
	if p.is_empty() or not ResourceLoader.exists(p):
		print("PF14H CMP id=%s skipped=not_baked" % id)
		_cmps.append("%s:-" % id)
		return
	var t := load(p) as Texture2D
	var big: Image = t.get_image() if t != null else null
	if big == null:
		print("PF14H CMP id=%s skipped=no_image" % id)
		return
	if big.is_compressed():
		big.decompress()
	big.convert(Image.FORMAT_RGB8)
	var pl := _m.get("player") as Node3D
	var c := Vector3(pl.global_position.x, 0.0, pl.global_position.z)
	var shooter: LevelMap = LevelMap.new()
	shooter.bake_mode = true
	shooter.host = _lv
	shooter.player = pl
	shooter.name = "PF14hCmp"
	_lv.add_child(shooter)
	var saved: Array = shooter.hide_dynamic()
	await process_frame
	var live: Image = await shooter.shoot_image(c)
	shooter.restore_dynamic(saved)
	shooter.queue_free()
	await process_frame
	await process_frame
	# 底图中心 (0, 0)，边长 span 米、W 像素；裁出以 c 为中心、SPAN 米见方的一块
	var w := big.get_width()
	var span := LevelMap.bake_span(b)
	var x0 := int(round((c.x - LevelMap.SPAN * 0.5 + span * 0.5) / span * float(w)))
	var y0 := int(round((c.z - LevelMap.SPAN * 0.5 + span * 0.5) / span * float(w)))
	var r := LevelMap.RES
	if x0 < 0 or y0 < 0 or x0 + r > w or y0 + r > w:
		print("PF14H CMP id=%s skipped=out_of_map x0=%d y0=%d" % [id, x0, y0])
		_cmps.append("%s:oob" % id)
		return
	var crop := big.get_region(Rect2i(x0, y0, r, r))
	var a := crop.get_data()
	var l := live.get_data()
	var sum := 0
	var bigd := 0
	for i in mini(a.size(), l.size()):
		var d := absi(int(a[i]) - int(l[i]))
		sum += d
		if d > 32:
			bigd += 1
	var cnt := maxi(mini(a.size(), l.size()), 1)
	var mean := float(sum) / float(cnt)
	var big_pct := 100.0 * float(bigd) / float(cnt)
	var side := Image.create(r * 2 + 4, r, false, Image.FORMAT_RGB8)
	side.fill(Color(1, 1, 1))
	side.blit_rect(crop, Rect2i(0, 0, r, r), Vector2i(0, 0))
	side.blit_rect(live, Rect2i(0, 0, r, r), Vector2i(r + 4, 0))
	side.save_jpg("res://_shots/preview/pf14h_cmp_%s_%s.jpg" % [id, "baseline" if _baseline else "static"], 0.9)
	print("PF14H CMP id=%s at=(%.0f,%.0f) cmp_mean=%.2f cmp_big=%.2f%% renderer=%s" % [id, c.x, c.z, mean, big_pct, RenderingServer.get_current_rendering_method()])
	_cmps.append("%s:%.2f" % [id, mean])
	if mean > CMP_MAX:
		_fails.append("%s:cmp_mean(%.2f)" % [id, mean])


# ---------------------------------------------------------------- 进出

func _wait_hub() -> bool:
	var deadline := Time.get_ticks_msec() + 300_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		_m = current_scene
		if is_instance_valid(_m) and _m.get("level_ui") != null and _m.get("player") != null:
			break
	if not is_instance_valid(_m):
		return false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if Time.get_ticks_msec() - t0 < 1500 or bool(_m.get("_switching")):
			continue
		if _m.get("level") == null:
			return true
		if Time.get_ticks_msec() - t0 > 8000:
			_m.call("_return_to_hall")
			t0 = Time.get_ticks_msec()
	return false


func _back_to_hub() -> void:
	_pin = Vector3.INF
	_fly = {}
	_lm = null
	var deadline := Time.get_ticks_msec() + 60_000
	while Time.get_ticks_msec() < deadline and bool(_m.get("_switching")):
		await process_frame
	if _m.get("level") != null:
		_m.call("_return_to_hall")
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _m.get("level") == null and not bool(_m.get("_switching")):
			break
	_lv = null
	await _wait_s(2.0)


func _mem_line(cycle: int, after: String) -> void:
	print("PF14H MEM cycle=%d after=%s static_mb=%.1f tex_mb=%.1f vid_mb=%.1f tree_vp=%d" % [cycle, after,
			float(OS.get_static_memory_usage()) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			root.find_children("*", "SubViewport", true, false).size()])


func _wait_s(s: float) -> void:
	var t_end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t_end:
		await process_frame


func _avg(a: PackedFloat64Array) -> float:
	if a.is_empty():
		return -1.0
	var s := 0.0
	for v: float in a:
		s += v
	return s / float(a.size())


func _finish(pass_check: bool, note: String) -> void:
	print("PF14H RESULT pass=%s mode=%s renderer=%s levels=%s snaps=%d cmp=%s still_lm_us=%.1f fly_lm_us=%.1f max_ms=%.2f spikes100=%d fails=%s %s" % [
			pass_check, "baseline" if _baseline else "static", RenderingServer.get_current_rendering_method(), ",".join(_levels),
			_snaps_static, ",".join(_cmps), _avg(_still_us), _avg(_fly_us), _max_ms, _spikes,
			",".join(_fails) if not _fails.is_empty() else "-", note])
	quit(0 if pass_check else 1)
