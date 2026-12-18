extends SceneTree
## PF-83 序列帧贴图按需读的探针（主城常驻贴图，内存方案 5.2）。
## 窗口运行（在 游戏源码/ 下；headless 没有显存读数，直接退出）：
##   新路径：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf83_pixel_probe.gd -- --web-tier --max-lv
##   对照：  同上再加 --pf83-baseline（开机全读，和改前一样）
## 可选：--pf83-level=desert（进哪张图，缺省 desert；可选 mulan / lab / city）· --pf83-brawl（加一段万仙斗法场：走 brawl_swap_in，不经黑幕预读）
## 流程：
##   A  开机进主城静置：引擎贴图显存、读进来几张（新路径应为 0）、替身画了几次（开机预热编着色器用的）
##   L1 进关卡（黑幕里 warmup.gd 调 ensure 读齐）→ F1 在关卡里 7 种序列帧各放一次、隔 1.5 s 再放一次，量放出后 6 帧里的最长帧、现读张数
##   R1 回主城：应放掉（读进来 0 张），贴图显存回落
##   L2 / F2 / R2 再进同一张图（环境已预热过，warmup 走「只补英雄」的提前返回那条路）：ensure 照样读齐、不现读
##   B  （--pf83-brawl）斗法场：进场应读齐、回城应放掉
##   H  主城兜底：不预读直接放一个 fire_burst（现读耗时 = 擂台 / 试剑台没接 prefetch 时的首招卡顿），再量 prefetch 一帧一张的最长帧
## 每行 PF83 READ / PF83 FX，末行 PF83 RESULT。读数口径：Performance 的 RENDER_TEXTURE_MEM_USED（引擎按实际格式记账：Basis 转出来的
## ASTC / BPTC 记 1 B/px）。自检代码只放 _tasks/，不进导出包。

const MAIN_SCENE := "res://scenes/main.tscn"
const PIXEL := preload("res://scripts/pixel_sheet.gd")
const MB := 1048576.0
const WATCHDOG_S := 900.0

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _notes: PackedStringArray = []
var _done_flag := false
var _t_prev := 0


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	if DisplayServer.get_name() == "headless":
		_done("reason=headless（要窗口跑：显存读数在 headless 下是 0）")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("reason=scene")
		return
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
	print("PF83 SETUP mode=%s lazy=%s renderer=%s web_tier=%s boot_s=%.1f %s" % [
		"baseline" if _args.has("--pf83-baseline") else "new", str(PIXEL.lazy), RenderingServer.get_current_rendering_method(),
		str(_args.has("--web-tier")), float(Time.get_ticks_msec() - t0) / 1000.0, PIXEL.gpu_features().replace(" ", "_")])
	_to_spawn()
	await _settle(4.0)
	var a := _read("A 主城静置（开机）")
	_notes.append("hub_tex_mb=%.1f hub_sheets=%d hub_stub_plays=%d hub_sync_reads=%d" % [a["tex_mb"], a["sheets"], PIXEL.stub_plays, PIXEL.sync_reads])

	# ---- L / F / R：同一张图进两次 ----
	var lv_id := _arg("--pf83-level=", "desert")
	for pass_i in 2:
		var tag := "L%d %s" % [pass_i + 1, lv_id]
		var sync0 := PIXEL.sync_reads
		var tl := Time.get_ticks_msec()
		if not await _enter(lv_id):
			print("PF83 NOTE %s 没进成（300 秒）" % tag)
			_notes.append("l%d=fail" % (pass_i + 1))
			break
		_notes.append("l%d_in_ms=%d" % [pass_i + 1, Time.get_ticks_msec() - tl])
		await _settle(3.0)
		var r_in := _read(tag + " 内")
		_notes.append("l%d_sheets=%d l%d_tex_mb=%.1f" % [pass_i + 1, r_in["sheets"], pass_i + 1, r_in["tex_mb"]])
		print("PF83 ENSURE %s %s" % [tag, PIXEL.last_ensure])
		var fx := await _fx_round("F%d" % (pass_i + 1))
		_notes.append("f%d_first_worst_ms=%.1f f%d_second_worst_ms=%.1f f%d_sync_reads=%d" % [pass_i + 1, fx[0], pass_i + 1, fx[1],
				pass_i + 1, PIXEL.sync_reads - sync0])
		await m.call("_return_to_hall")
		_to_spawn()
		await _settle(4.0)
		var r_back := _read("R%d 回城" % (pass_i + 1))
		_notes.append("r%d_sheets=%d r%d_tex_mb=%.1f r%d_vs_a_tex=%+.1f" % [pass_i + 1, r_back["sheets"], pass_i + 1, r_back["tex_mb"],
				pass_i + 1, float(r_back["tex_mb"]) - float(a["tex_mb"])])

	# ---- B 斗法场（可选） ----
	if _args.has("--pf83-brawl"):
		var entry := _entry()
		if entry != null:
			_place_at(entry.global_position + Vector3(0.0, 0.0, 20.0))
		await _settle(0.5)
		var sync_b := PIXEL.sync_reads
		var ok := bool(await m.call("brawl_swap_in", null))
		if not ok:
			print("PF83 NOTE 进斗法场失败")
			_notes.append("brawl=fail")
		else:
			await _settle(3.0)
			var rb := _read("B 斗法场内")
			var fxb := await _fx_round("FB")
			_notes.append("brawl_sheets=%d brawl_first_worst_ms=%.1f brawl_sync_reads=%d" % [rb["sheets"], fxb[0], PIXEL.sync_reads - sync_b])
			m.call("brawl_swap_out", Transform3D.IDENTITY, 0.0)
			await process_frame
			_to_spawn()
			await _settle(3.0)
			var rb2 := _read("B 斗法场→回城")
			_notes.append("brawl_back_sheets=%d" % rb2["sheets"])

	# ---- H 主城兜底：现读 / prefetch ----
	if PIXEL.lazy:
		PIXEL.release("探针 H 段前")
		await _settle(1.0)
		var sync_h := PIXEL.sync_reads
		var w := await _spawn_and_measure("fire_burst")
		print("PF83 HUB 现读 %s，放出后 6 帧最长 %.1f ms" % [PIXEL.last_read, w])
		_notes.append("hub_sync_worst_ms=%.1f hub_sync_reads=%d" % [w, PIXEL.sync_reads - sync_h])
		PIXEL.release("探针 H 段现读后")
		await _settle(2.0)
		_t_prev = 0
		_last_dt()
		Vfx.pixel_prefetch()
		var worst := 0.0
		for i in 12:
			await process_frame
			worst = maxf(worst, _last_dt() * 1000.0)
		print("PF83 HUB prefetch：读进 %d 张，12 帧里最长 %.1f ms｜%s" % [PIXEL.loaded(), worst, PIXEL.last_ensure])
		_notes.append("hub_prefetch_sheets=%d hub_prefetch_worst_ms=%.1f" % [PIXEL.loaded(), worst])
		PIXEL.release("探针收尾")
	_done(" ".join(_notes) + " reads=%d sync_reads=%d stub_plays=%d" % [PIXEL.reads, PIXEL.sync_reads, PIXEL.stub_plays])


## 7 种序列帧各放一次（隔 1.5 s 再放一次作对照）。返回 [首放最长帧, 再放最长帧]（各种里取最大）
func _fx_round(tag: String) -> Array:
	var w1 := 0.0
	var w2 := 0.0
	for id: String in PIXEL.SHEETS:
		var s0 := PIXEL.sync_reads
		var a := await _spawn_and_measure(id)
		await _settle(1.5)
		var b := await _spawn_and_measure(id)
		await _settle(1.0)
		w1 = maxf(w1, a)
		w2 = maxf(w2, b)
		var t: Texture2D = PIXEL._tex.get(id) as Texture2D
		print("PF83 FX %s %-10s 首放 %6.1f ms 再放 %6.1f ms 现读 %d 格式 %s" % [tag, id, a, b, PIXEL.sync_reads - s0, PIXEL.fmt_name(t)])
	return [w1, w2]


## 在镜头前 6 米放一个序列帧，量之后 6 帧里的最长帧（ms）
func _spawn_and_measure(id: String) -> float:
	var vp_cam := root.get_viewport().get_camera_3d()
	var pos := Vector3.ZERO
	if vp_cam != null:
		pos = vp_cam.global_position - vp_cam.global_basis.z * 6.0
	await process_frame
	_t_prev = 0
	_last_dt()
	Vfx.pixel(id, pos, {"px": 0.03})
	var worst := 0.0
	for i in 6:
		await process_frame
		worst = maxf(worst, _last_dt() * 1000.0)
	return worst


func _enter(id: String) -> bool:
	(m.get("level_ui") as Node).set("mode", "solo")
	var tl := Time.get_ticks_msec()
	m.call("_enter_level", id)
	while Time.get_ticks_msec() - tl < 300_000:
		await process_frame
		var lv: Variant = m.get("level")
		if lv != null and is_instance_valid(lv) and not bool(m.get("_switching")):
			return true
	return false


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
		"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"sheets": PIXEL.loaded(),
	}
	print("PF83 READ %-18s static %7.1f MB | tex %6.1f MB | video %6.1f MB | 序列帧 %d 张 | 现读 %d | 替身 %d | hold_stub %s" % [
		tag, d["static_mb"], d["tex_mb"], d["vid_mb"], d["sheets"], PIXEL.sync_reads, PIXEL.stub_plays, str(PIXEL.hold_stub)])
	return d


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


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF83 RESULT " + msg)
	quit(0)
