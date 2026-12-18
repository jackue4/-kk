extends SceneTree
## PF-100 读屏缓冲探针（主城）：开机预热后放掉主视口读屏缓冲能省多少显存、第一次重新用到读屏效果那一帧多花多少。
## 窗口运行（在 游戏源码/ 下；headless 没有显存读数，直接退出）。改前 / 改后各一个进程：
##   改前（不放）：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf100_screenbuf_probe.gd -- --web-tier --max-lv
##   改后（开机放）：同上再加 --pf100-screenbuf
## --max-lv：境界拉满，开机预热才会编 aura_warp（空间波动），第一次放空间波动的那一帧不混进着色器现编。
## 可选：--pf100-cycles=3（进程内「放 → 首次用 → 再用」重复几轮，取中位数）· --pf100-ctrl=20（对照空帧数）
## 流程：
##   S  开机：读 main 上 meta「pf100_screen_buf」（改后进程开机那次放的读数）
##   A  主城静置 3 s；I 再静置 60 帧（看不放效果时缓冲会不会自己长回来）
##   U  第一次用：2D（冲击帧 / 扭曲层，读屏）→ 3D（Vfx.space_ring，空间波动）。改后进程这一下要现建缓冲，改前进程缓冲早就在
##   R  进程内对照（两个进程都做）：每轮 只放 3D（mipmap 偏移原值重设）→ 读差 → 放 2D（尺寸 +1 再还原）→ 读差
##      → 2D 首次 / 再次、3D 首次 / 再次各量一帧。首次减再次 = 现建缓冲的额外耗时（着色器 U 段已编过，不混进来）
## 每次「量一帧」：process_frame 里触发 → 等 frame_post_draw，取 墙钟（触发到画完）、主视口 CPU 渲染时间、之后 4 帧里最大的 GPU 时间。
## 读数行：PF100 SB SETUP / READ / FRAME / REL / 末行 PF100 SB RESULT（判定见行尾 decide）。
## 自检代码只放 _tasks/，不进导出包。

const MAIN_SCENE := "res://scenes/main.tscn"
const SB_PATH := "res://scripts/pf100_screen_buf.gd"
const MB := 1048576.0
const RED_MS := 4.0       # 性能规范：单次一次性操作 ≤ 4 ms

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _done_flag := false
var _rid := RID()
var _notes: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	create_timer(600.0, true, false, true).timeout.connect(func() -> void: _done("pass=false reason=watchdog"))
	if DisplayServer.get_name() == "headless":
		_done("pass=false reason=headless（要窗口跑：显存读数在 headless 下是 0）")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("pass=false reason=scene")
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
		_done("pass=false reason=no_hub")
		return
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	var sb := load(SB_PATH) as GDScript
	var want := bool(sb.call("want"))
	var boot: Dictionary = m.get_meta("pf100_screen_buf", {})
	var mode := "on" if want else "base"
	print("PF100 SB SETUP mode=%s want=%s renderer=%s window=%s rs_size=%s scale3d=%.3f msaa=%d boot=%s" % [
		mode, str(want), RenderingServer.get_current_rendering_method(), str(root.size), str(sb.call("rs_size", root)),
		root.scaling_3d_scale, root.msaa_3d, str(boot)])
	if want and boot.is_empty():
		_notes.append("boot_release_missing")

	# ---- A / I 静置 ----
	await _settle(3.0)
	var a := _read("A 主城静置")
	await _frames(60)
	var i := _read("I 再静置 60 帧")
	_notes.append("idle_regrow_tex=%+.2f" % (i["tex"] - a["tex"]))

	# ---- 对照空帧 ----
	var ctrl := await _ctrl_frames(int(_arg("--pf100-ctrl=", "20")))
	_notes.append("ctrl_wall_ms=%.2f ctrl_cpu_ms=%.2f" % [ctrl["wall"], ctrl["cpu"]])

	# ---- U 第一次用（改后进程：开机放过，这一下现建）----
	var u2 := await _use("2d", "U 首次 2D")
	await _settle(1.0)
	var u3 := await _use("3d", "U 首次 3D")
	await _settle(1.0)
	_notes.append("u2d_first_wall_ms=%.2f u2d_first_cpu_ms=%.2f u2d_tex=%+.2f" % [u2["wall"], u2["cpu"], u2["tex_d"]])
	_notes.append("u3d_first_wall_ms=%.2f u3d_first_cpu_ms=%.2f u3d_tex=%+.2f" % [u3["wall"], u3["cpu"], u3["tex_d"]])

	# ---- R 进程内对照：放 → 首次 → 再次 ----
	var cycles := maxi(1, int(_arg("--pf100-cycles=", "3")))
	var d3s: Array[float] = []
	var d2s: Array[float] = []
	var ex2: Array[float] = []
	var ex3: Array[float] = []
	var rel_frame: Array[float] = []
	for c in cycles:
		await _settle(0.5)
		var r0 := _read("R%d 放之前" % c)
		var r3: Dictionary = sb.call("release", root, false, true)
		await _frames(3)
		var r1 := _read("R%d 只放 3D 后" % c)
		await _settle(0.3)
		await process_frame
		var r2: Dictionary = sb.call("release", root, true, true)
		var tr := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		rel_frame.append(float(Time.get_ticks_usec() - tr) / 1000.0)
		await _frames(3)
		var r4 := _read("R%d 再放 2D 后" % c)
		d3s.append(r1["tex"] - r0["tex"])
		d2s.append(r4["tex"] - r1["tex"])
		print("PF100 SB REL cycle=%d path3=%s call3_ms=%.3f path2=%s call2_ms=%.3f size=%s d3_tex=%+.2f d2_tex=%+.2f rel_frame_ms=%.2f" % [
			c, r3.get("path", ""), float(r3.get("call_ms", 0.0)), r2.get("path", ""), float(r2.get("call_ms", 0.0)), str(r2.get("size", "-")),
			d3s[c], d2s[c], rel_frame[c]])
		await _settle(0.5)
		var f2 := await _use("2d", "R%d 2D 首次" % c)
		await _settle(0.6)
		var s2 := await _use("2d", "R%d 2D 再次" % c)
		await _settle(0.6)
		var f3 := await _use("3d", "R%d 3D 首次" % c)
		await _settle(0.8)
		var s3 := await _use("3d", "R%d 3D 再次" % c)
		ex2.append(maxf(f2["wall"] - s2["wall"], f2["cpu"] - s2["cpu"]))
		ex3.append(maxf(f3["wall"] - s3["wall"], f3["cpu"] - s3["cpu"]))
	var d3 := _median(d3s)
	var d2 := _median(d2s)
	var e2 := _median(ex2)
	var e3 := _median(ex3)
	var freed := -(d3 + d2)
	var worst := maxf(e2, e3)
	# 判定建议：确实放掉了东西（> 1 MB）且现建那一帧多花的 ≤ 4 ms → 可默认开；否则只登记
	var decide := "default_on_ok" if freed > 1.0 and worst <= RED_MS else ("register_only_slow" if freed > 1.0 else "register_only_nothing_freed")
	_done("pass=true mode=%s freed_mb=%.2f d3_mb=%+.2f d2_mb=%+.2f extra_2d_ms=%.2f extra_3d_ms=%.2f rel_frame_ms=%.2f decide=%s %s" % [
		mode, freed, d3, d2, e2, e3, _median(rel_frame), decide, " ".join(_notes)])


## 用一次读屏效果，量这一帧
func _use(kind: String, tag: String) -> Dictionary:
	var cam_rig: Node = m.get("cam")
	var c3: Camera3D = cam_rig.get("cam") if cam_rig != null else null
	var tex0 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB
	await process_frame
	var t0 := Time.get_ticks_usec()
	if c3 != null:
		var at := c3.global_position - c3.global_basis.z * 6.0
		if kind == "2d":
			# 扭曲层（手机档 impact_warp / 桌面档 speed_blur 都读屏）：main._update_postfx 看到 warp_k 就把这一层打开
			Vfx.warp_pos = at
			Vfx.warp_k = 0.05
		else:
			Vfx.space_ring(at, 2.5, Color(0.7, 0.85, 1.0), 0.4, 0.05)
	await RenderingServer.frame_post_draw
	var wall := float(Time.get_ticks_usec() - t0) / 1000.0
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(_rid)
	var gpu := 0.0
	for k in 4:
		await process_frame
		gpu = maxf(gpu, RenderingServer.viewport_get_measured_render_time_gpu(_rid))
	Vfx.warp_k = 0.0
	var tex1 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB
	var d := {"wall": wall, "cpu": cpu, "gpu": gpu, "tex_d": tex1 - tex0}
	print("PF100 SB FRAME %-14s wall %.2f ms | vp_cpu %.2f ms | vp_gpu_max4 %.2f ms | tex %+.2f MB" % [tag, wall, cpu, gpu, tex1 - tex0])
	return d


## 不放效果的空帧：同样「触发点 → 画完」的量法，取中位数做对照
func _ctrl_frames(n: int) -> Dictionary:
	var walls: Array[float] = []
	var cpus: Array[float] = []
	for k in n:
		await process_frame
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		walls.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		cpus.append(RenderingServer.viewport_get_measured_render_time_cpu(_rid))
	return {"wall": _median(walls), "cpu": _median(cpus)}


func _median(v: Array[float]) -> float:
	if v.is_empty():
		return 0.0
	var s := v.duplicate()
	s.sort()
	return float(s[s.size() / 2])


func _frames(n: int) -> void:
	for k in n:
		await process_frame


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _read(tag: String) -> Dictionary:
	var d := {
		"tex": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buf": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"vid": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"static": float(OS.get_static_memory_usage()) / MB,
	}
	print("PF100 SB READ %-16s tex %7.2f MB | buf %6.2f MB | video %7.2f MB | static %7.1f MB" % [tag, d["tex"], d["buf"], d["vid"], d["static"]])
	return d


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	Vfx.warp_k = 0.0
	print("PF100 SB RESULT " + msg)
	quit(0)
