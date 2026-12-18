extends SceneTree
## PF-101 自检。无头只验证真实的匹配入口和 PF-10e 缓存差集；显存和首次绘制要窗口跑。
## 窗口默认走试剑台；--pf101-city 走涩谷。对照进程加 --pf101-baseline，保留 PF-100 的开机释放。

const MAIN_SCENE: String = "res://scenes/main.tscn"
const MB: float = 1048576.0

var _args: PackedStringArray = OS.get_cmdline_user_args()
var _baseline: bool = _args.has("--pf101-baseline")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		await _headless()
		return
	# 冷缓存的关卡脚本和着色器可能耗时，设总上限避免失败入口一直等。
	create_timer(600.0, true, false, true).timeout.connect(func() -> void: _finish(false, "window_timeout"))
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or not Vfx.PIXEL.lazy:
		_finish(false, "需要 gl_compatibility 和 --web-tier")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_finish(false, "main_scene")
		return
	var host: Node = null
	var ui: Node = null
	while true:
		await process_frame
		host = current_scene
		if host == null or not bool(host.call("_in_hub")) or bool(host.get("_switching")):
			continue
		ui = host.get("level_ui") as Node
		var fade: ColorRect = ui.get("_fade") if ui != null else null
		var player: Node = host.get("player")
		if fade != null and fade.color.a < 0.02 and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT:
			break
	var cam: Node = host.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	seed(101)
	if _args.has("--pf101-city"):
		await _city(host, ui)
	else:
		await _hall(host)


func _headless() -> void:
	if not Vfx.PIXEL.lazy:
		_finish(false, "无头自检需要 --pf83-lazy")
		return
	var main_script: GDScript = load("res://scripts/main.gd") as GDScript
	var arena_script: GDScript = load("res://scripts/arena_duel.gd") as GDScript
	var host: Node = main_script.new() as Node
	var duel: Node = arena_script.new() as Node
	var player: Player = Player.new()
	var fx_root: Node3D = Node3D.new()
	root.add_child(fx_root)
	Vfx.root = fx_root
	duel.set("player", player)
	duel.set("use_net", false)
	# 留一张作为进场前已有的键，验离场只删这趟新读到的贴图。
	Vfx.PIXEL._load("hit_spark")
	host.call("_pf10e_mark")
	var start: int = Vfx.PIXEL.reads
	duel.call("_queue_begin", 0)
	var previous: int = Vfx.PIXEL.reads
	var max_batch: int = previous - start
	for _frame in Vfx.PIXEL.SHEETS.size() + 2:
		await process_frame
		max_batch = maxi(max_batch, Vfx.PIXEL.reads - previous)
		previous = Vfx.PIXEL.reads
	var loaded: int = Vfx.PIXEL.loaded()
	var expected: int = 1 if _baseline else Vfx.PIXEL.SHEETS.size()
	var in_queue: bool = int(duel.get("phase")) == arena_script.Ph.QUEUE
	if _baseline:
		# 对照也新增一个键，验证 PF-101 回退确实退出了缓存清单。
		Vfx.PIXEL._load("parry")
	host.call("_pf10e_drop", "pf101_headless")
	var remaining: int = Vfx.PIXEL.loaded()
	var keep_old: bool = Vfx.PIXEL._tex.has("hit_spark")
	var max_expected: int = 0 if _baseline else 1
	Vfx.PIXEL.release("PF-101 自检收尾")
	Vfx.root = null
	fx_root.free()
	duel.free()
	player.free()
	host.free()
	_finish(in_queue and loaded == expected and max_batch == max_expected and keep_old and remaining == (2 if _baseline else 1),
			"headless queue=%s sheets=%d max_per_frame=%d remaining=%d keep_old=%s" % [in_queue, loaded, max_batch, remaining, keep_old])


func _city(host: Node, ui: Node) -> void:
	var load_fx: Control = ui.get("_load_fx")
	var before: Array[float] = []
	# 在进图前接信号，默认与基线都能在同一时点读取尚未释放的显存。
	var capture: Callable = func() -> void:
		if not load_fx.visible:
			before.append(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB)
	load_fx.visibility_changed.connect(capture)
	ui.set("mode", "solo")
	var start: int = Time.get_ticks_usec()
	await host.call("_enter_level", "city")
	load_fx.visibility_changed.disconnect(capture)
	var entry_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	var level: Node = host.get("level")
	if level == null or before.is_empty():
		_finish(false, "city_entry")
		return
	var release: Dictionary = level.get_meta(&"pf101_screen_buf", {})
	# 释放调用返回时场景缓冲还没重建，另取揭幕后稳态，避免把临时差值当净节省。
	var frames: Array[float] = await _frame_times(120)
	var settled: float = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB
	var screen_buf: GDScript = load("res://scripts/pf100_screen_buf.gd") as GDScript
	var expect_release: bool = not _baseline and bool(screen_buf.call("want"))
	print("PF101 CITY release=%s before_mb=%.3f settled_mb=%.3f entry_ms=%.3f %s" % [
			str(release), before[0], settled, entry_ms, _frame_summary(frames)])
	_finish(bool(release.get("ok", false)) if expect_release else release.is_empty(), "city expected_release=%s" % expect_release)


func _hall(host: Node) -> void:
	# 固定在冷序列帧缓存下进试剑台，首放火爆直接复用实战的 Vfx.pixel 入口。
	Vfx.PIXEL.release("PF-101 试剑台对照起点")
	await host.call("_goto_test_hall")
	var loaded: int = Vfx.PIXEL.loaded()
	var before: int = Vfx.PIXEL.sync_reads
	var camera: Camera3D = root.get_camera_3d()
	if camera == null or bool(host.call("_in_hub")):
		_finish(false, "hall_entry")
		return
	await process_frame
	var start: int = Time.get_ticks_usec()
	Vfx.pixel("fire_burst", camera.global_position - camera.global_basis.z * 6.0, {"px": 0.03})
	var submit_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	await RenderingServer.frame_post_draw
	var draw_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	var sync_reads: int = Vfx.PIXEL.sync_reads - before
	var frames: Array[float] = await _frame_times(120)
	await host.call("_goto_hub")
	var remaining: int = Vfx.PIXEL.loaded()
	print("PF101 HALL sheets=%d sync_reads=%d submit_ms=%.3f trigger_to_draw_ms=%.3f back_sheets=%d %s" % [
			loaded, sync_reads, submit_ms, draw_ms, remaining, _frame_summary(frames)])
	var expected: int = 0 if _baseline else Vfx.PIXEL.SHEETS.size()
	_finish(loaded == expected and sync_reads == (1 if _baseline else 0)
			and remaining == (1 if _baseline else 0), "hall")


func _frame_times(count: int) -> Array[float]:
	var frames: Array[float] = []
	await process_frame
	var previous: int = Time.get_ticks_usec()
	for _frame in count:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frames.append(float(now - previous) / 1000.0)
		previous = now
	frames.sort()
	return frames


func _frame_summary(frames: Array[float]) -> String:
	var last: int = frames.size() - 1
	return "p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f longest_ms=%.3f" % [
			frames[ceili(frames.size() * 0.50) - 1], frames[ceili(frames.size() * 0.95) - 1],
			frames[ceili(frames.size() * 0.99) - 1], frames[last]]


func _finish(ok: bool, detail: String) -> void:
	print("PF101 RESULT pass=%s baseline=%s %s" % [ok, _baseline, detail])
	quit(0 if ok else 1)
