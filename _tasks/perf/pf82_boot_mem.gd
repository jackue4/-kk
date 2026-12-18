extends SceneTree
## PF-82 开机预热的内存峰值与大厅常驻探针（窗口跑，主控执行；_tasks/ 不进导出包）。
## 在 游戏源码/ 下：
##   改后：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf82_boot_mem.gd -- --web-tier
##   改前：同上再加 --pf82-baseline（warmup.gd 的三项改动都走旧路径）
##   低内存档：加 --low-mem（H3：主城不做停手后台补建；PF-86 做好之前用这个参数代替档位）
##   对照：加 --pf11d-nobg（主城黑幕里全量建 32 项，不拆后台），量后台预热本身的增量
## 可选：--pf82-idle=300（揭幕后静置秒数，默认 300 = 5 分钟；0 = 不静置）· --pf82-every=10（静置期每几秒读一次）
## 桌面不带 --web-tier / --touch / --warm 时没有开机预热（main._warm 只在手机 / 网页档开），预热分段为空。
##
## 读数（OS 静态内存 / 静态峰值、Performance 的贴图 / 缓冲 / 显存、节点 / 对象 / 资源 / 孤儿节点、main._keep 份数）：
##   R0 引擎起步 → R1 读 main.tscn（main.gd 和整条 preload 链编译）→ R2 实例化 → R3 主城建场（main._ready 完）
##   → W 开机预热各段（warmup.gd 的 _pf82_stage 经 pf82_hook 交过来；英雄招式逐项）→ R4 揭幕
##   → I 静置（每 N 秒一行，带这段最长帧、后台补建进度；后台补建的逐项分段也是 W 行，env=hall-bg）
## 另打：PF82 SCRIPTS（各读数点已读进来的 .gd 个数和源码大小、这一段新读的最大几个：脚本编完常驻到退出，GDScriptCache 不放）、
##       PF82 KEEP（main._keep 留住的材质份数 ≈ 留住的着色器数、带贴图的份数和贴图估算）、
##       PF82 LEFT（预热样本有没有残留在树上：Warm / WarmBg 节点、Vfx 根下定住的节点、地下的后台样本、孤儿节点）、
##       PF82 TOP（静态 / 峰值增量最大的几段）。末行 PF82 RESULT。
## wasm 档：按 PF-80 iPhone 读数的扩容档（每次约 +20%：198.8 → 237.8 → 285.3 → 342.4 → 410.9 MB）给出「静态峰值落在哪一档」。
##   桌面是 64 位指针、渲染器数据也和网页不同，静态内存比网页 wasm 实占大，只作改前 / 改后的相对比较；定档以网页 wasm 读数为准
##   （网页上给游戏加 `--pf82-stages`，warmup.gd 自己打 PF82 STAGE 行，带 wasm 堆和 GL 程序数，要 PF-80 页面钩子）。
## 故意不写 class_name。

const MAIN_SCENE := "res://scenes/main.tscn"
const WARMUP := "res://scripts/warmup.gd"
const MB := 1048576.0
const WATCHDOG_S := 1500.0
## PF-80 iPhone 14 Pro 实测的 wasm 扩容档（MB）；更低 / 更高的档按 ÷1.2 / ×1.2 推
const TIERS_SEEN: Array[float] = [198.8, 237.8, 285.3, 342.4, 410.9]

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _wgd: GDScript = null
var _rows: Array = []            # 全部读数（Dictionary，含 tag）
var _warm_rows: Array = []       # W 段
var _scripts: Dictionary = {}    # .gd 路径 → 源码字节
var _seen_scripts: Dictionary = {}
var _done_flag := false
var _t_prev := 0
var _win_worst := 0.0
var _win_long := 0
var _idle_long := 0
var _idle_worst := 0.0
var _phase := "boot"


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
	_scan_scripts("res://scripts")      # 先列好（列表本身的内存算进 R0，后面都是差值）
	process_frame.connect(_on_frame)
	var r0 := _read("R0 引擎起步")
	_census("R0")
	# ---- R1 读主场景：main.gd 及整条 preload 链在这里编译 ----
	var ps := load(MAIN_SCENE) as PackedScene
	if ps == null:
		_done("reason=scene")
		return
	var r1 := _read("R1 读 main.tscn（脚本预读）")
	_census("R1")
	# warmup.gd 已经随 main.gd 的 preload 读进来了，这里拿到的是同一份；挂上分段钩子
	_wgd = load(WARMUP) as GDScript
	_wgd.set("pf82_hook", _on_stage)
	var base := bool(_wgd.get("pf82_base"))
	var low := bool(_wgd.get("low_mem"))
	print("PF82 SETUP mode=%s low_mem=%s nobg=%s web_tier=%s touch=%s warm_arg=%s renderer=%s" % ["baseline" if base else "new", str(low),
		str(_args.has("--pf11d-nobg")), str(_args.has("--web-tier")), str(_args.has("--touch")), str(_args.has("--warm")),
		RenderingServer.get_current_rendering_method()])
	if change_scene_to_packed(ps) != OK:
		_done("reason=scene_change")
		return
	var r2 := _read("R2 实例化")
	ps = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60_000:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	m = current_scene
	var r3 := _read("R3 主城建场（_ready 完）")
	_census("R3")
	# ---- 等开机预热做完、黑幕揭开 ----
	var unveiled := false
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var lu: Node = m.get("level_ui")
		var fade: Variant = lu.get("_fade") if lu != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			unveiled = true
			break
	if not unveiled:
		_done("reason=no_hub（300 秒内主城没揭幕：别带会走老大厅的自检参数）")
		return
	var boot_s := float(Time.get_ticks_msec() - t0) / 1000.0
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var r4 := _read("R4 揭幕（开机预热完）")
	_census("R4")
	if _warm_rows.is_empty():
		print("PF82 NOTE 没收到预热分段：桌面要带 --web-tier（或 --touch / --warm）才有开机预热")
	await _settle(3.0)
	var left_boot := _left("揭幕后 3 秒")
	var keep_boot := _keep_census("揭幕后")
	var r4b := _read("R4b 揭幕后 3 秒")

	# ---- I 静置 ----
	var idle_s := float(_arg("--pf82-idle=", "300"))
	var every := maxf(1.0, float(_arg("--pf82-every=", "10")))
	var bg_done_row: Dictionary = {}
	var bg_state := "none"
	var left_bg := "-"
	_phase = "idle"
	var ti := Time.get_ticks_msec()
	_win_worst = 0.0
	_win_long = 0
	while float(Time.get_ticks_msec() - ti) / 1000.0 < idle_s:
		await _settle(every)
		var bgs: Dictionary = _wgd.get("hero_bg_stats")
		var st := _bg_state(bgs)
		var row := _read("I %3ds 静置（后台：%s）最长帧 %.0f ms，>100 ms %d 帧" % [int(float(Time.get_ticks_msec() - ti) / 1000.0), st,
				_win_worst, _win_long])
		row["worst_ms"] = _win_worst
		_win_worst = 0.0
		_win_long = 0
		if st != bg_state:
			bg_state = st
			if st == "done" or st == "aborted":
				bg_done_row = row
				_census("后台补建后")
				left_bg = _left("后台补建后")
		if m.get("level") != null:
			print("PF82 NOTE 静置期间进了关卡（不该发生），提前结束静置")
			break
	_phase = "end"
	var r5 := _read("R5 静置结束")
	_census("R5")
	var keep_end := _keep_census("静置结束")
	var left_end := _left("静置结束")

	# ---- 汇总 ----
	_top()
	var warm_peak := float(r4["peak_mb"])
	var bg_static := (float(bg_done_row["static_mb"]) - float(r4b["static_mb"])) if not bg_done_row.is_empty() else 0.0
	var growth := 100.0 * (float(r5["static_mb"]) - float(r4b["static_mb"])) / maxf(float(r4b["static_mb"]), 0.001)
	var growth_after_bg := "na"
	if not bg_done_row.is_empty():
		growth_after_bg = "%+.1f%%" % (100.0 * (float(r5["static_mb"]) - float(bg_done_row["static_mb"])) / maxf(float(bg_done_row["static_mb"]), 0.001))
	_done(("mode=%s low_mem=%s nobg=%s boot_s=%.1f scripts_static=%+.1f instance_static=%+.1f hub_static=%+.1f warm_static=%+.1f "
		+ "boot_peak=%.1f boot_peak_tier=%s boot_end_static=%.1f boot_end_tier=%s boot_tex=%.1f boot_buf=%.1f boot_nodes=%d "
		+ "bg=%s bg_static=%+.1f idle_s=%d idle_end_static=%.1f idle_end_peak=%.1f idle_end_tier=%s idle_end_tex=%.1f idle_growth=%+.1f%% "
		+ "idle_growth_after_bg=%s idle_worst_ms=%.0f idle_over100=%d keep_boot=%s keep_end=%s left_boot=%s left_bg=%s left_end=%s") % [
		"baseline" if base else "new", str(low), str(_args.has("--pf11d-nobg")), boot_s,
		_d(r1, r0, "static_mb"), _d(r2, r1, "static_mb"), _d(r3, r2, "static_mb"), _d(r4, r3, "static_mb"),
		warm_peak, _tier(warm_peak), float(r4["static_mb"]), _tier(float(r4["static_mb"])), float(r4["tex_mb"]), float(r4["buf_mb"]), int(r4["nodes"]),
		bg_state, bg_static, int(idle_s), float(r5["static_mb"]), float(r5["peak_mb"]), _tier(float(r5["peak_mb"])), float(r5["tex_mb"]), growth,
		growth_after_bg, _idle_worst, _idle_long, keep_boot, keep_end, left_boot.replace(" ", "_"), left_bg.replace(" ", "_"),
		left_end.replace(" ", "_")])


# ---------------------------------------------------------------- 读数

func _snap() -> Dictionary:
	return {
		"static_mb": float(OS.get_static_memory_usage()) / MB,
		"peak_mb": float(OS.get_static_memory_peak_usage()) / MB,
		"tex_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buf_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"vid_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"keep": _keep_n(),
	}


func _keep_n() -> int:
	if m == null or not is_instance_valid(m):
		return -1
	var kp: Variant = m.get("_keep")
	return (kp as Dictionary).size() if kp is Dictionary else -1


func _read(tag: String) -> Dictionary:
	var d := _snap()
	d["tag"] = tag
	d["t_ms"] = Time.get_ticks_msec()
	_print_row("PF82 READ", d)
	_rows.append(d)
	return d


## warmup.gd 的分段钩子（_pf82_stage 交来的字典：static_mb / peak_mb / tex_mb / … / env / step）
func _on_stage(d: Dictionary) -> void:
	var row := d.duplicate()
	row["tag"] = "W %s｜%s" % [str(d.get("env", "")), str(d.get("step", ""))]
	if not row.has("keep") or int(row["keep"]) < 0:
		row["keep"] = _keep_n()
	_print_row("PF82 STAGE", row)
	_rows.append(row)
	_warm_rows.append(row)


func _print_row(head: String, d: Dictionary) -> void:
	var prev: Dictionary = _rows.back() if not _rows.is_empty() else d
	print("%s %-34s 静态 %7.1f (%+6.1f) 峰值 %7.1f (%+6.1f) MB｜贴图 %6.1f (%+5.1f) 缓冲 %5.1f 显存 %6.1f MB｜节点 %5d (%+d) 对象 %6d 资源 %5d 孤儿 %3d｜留住材质 %d｜档 %s" % [
		head, str(d["tag"]), float(d["static_mb"]), _d(d, prev, "static_mb"), float(d["peak_mb"]), _d(d, prev, "peak_mb"),
		float(d["tex_mb"]), _d(d, prev, "tex_mb"), float(d["buf_mb"]), float(d["vid_mb"]), int(d["nodes"]), int(d["nodes"]) - int(prev["nodes"]),
		int(d["objs"]), int(d["res"]), int(d["orphans"]), int(d.get("keep", -1)), _tier(float(d["peak_mb"]))])


func _d(x: Dictionary, y: Dictionary, k: String) -> float:
	return float(x[k]) - float(y[k])


## 静态内存落在哪个 wasm 扩容档（≥ 它的最小档）
func _tier(mb: float) -> String:
	var tiers: Array[float] = []
	var t := TIERS_SEEN[0] / 1.2
	while t > 16.0:
		tiers.push_front(t)
		t /= 1.2
	tiers.append_array(TIERS_SEEN)
	t = TIERS_SEEN[TIERS_SEEN.size() - 1]
	while t < 4096.0:
		t *= 1.2
		tiers.append(t)
	for s: float in tiers:
		if mb <= s:
			return "%.1f" % s
	return ">4096"


## 增量最大的几段（W 段相邻差值；第一段对 R3）
func _top() -> void:
	var items: Array = []
	var prev: Dictionary = {}
	for r: Dictionary in _rows:
		if not prev.is_empty() and str(r["tag"]).begins_with("W "):
			items.append([_d(r, prev, "static_mb"), _d(r, prev, "peak_mb"), _d(r, prev, "tex_mb"), str(r["tag"])])
		prev = r
	items.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) + float(a[0]) > float(b[1]) + float(b[0]))
	var out := PackedStringArray()
	for i in mini(10, items.size()):
		out.append("%s 静态%+.1f 峰值%+.1f 贴图%+.1f" % [items[i][3], items[i][0], items[i][1], items[i][2]])
	print("PF82 TOP 增量最大的预热分段：" + (" · ".join(out) if not out.is_empty() else "无"))


func _bg_state(s: Dictionary) -> String:
	if s.is_empty():
		return "none"
	if bool(s.get("skipped", false)):
		return "skipped"
	if bool(s.get("aborted", false)):
		return "aborted"
	return "done" if bool(s.get("done", false)) else "running"


# ---------------------------------------------------------------- 脚本、留住的材质、残留

func _scan_scripts(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f: String in da.get_files():
		if f.get_extension() == "gd":
			var p := dir.path_join(f)
			_scripts[p] = FileAccess.get_file_as_bytes(p).size()
	for sub: String in da.get_directories():
		_scan_scripts(dir.path_join(sub))


## 已读进来的 .gd（源码在时按源码大小记；导出包是二进制令牌，网页上脚本占的内存另看 wasm）
func _census(tag: String) -> void:
	var n := 0
	var kb := 0.0
	var fresh: Array = []
	for p: String in _scripts:
		if ResourceLoader.has_cached(p):
			n += 1
			kb += float(_scripts[p]) / 1024.0
			if not _seen_scripts.has(p):
				_seen_scripts[p] = true
				fresh.append([p, int(_scripts[p])])
	fresh.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var fkb := 0.0
	for f: Array in fresh:
		fkb += float(f[1]) / 1024.0
	var top := PackedStringArray()
	for i in mini(12, fresh.size()):
		top.append("%s %.0fK" % [str(fresh[i][0]).trim_prefix("res://scripts/"), float(fresh[i][1]) / 1024.0])
	print("PF82 SCRIPTS %s 已读 %d / %d 个 .gd（源码 %.0f KB）｜本段新读 %d 个 %.0f KB｜最大：%s" % [tag, n, _scripts.size(), kb, fresh.size(), fkb,
		" · ".join(top) if not top.is_empty() else "无"])


## main._keep：每种「功能组合」留一份材质 = 留住一份生成的着色器（≈ 着色器数）；带贴图的那几份顺带把贴图也留住了
func _keep_census(tag: String) -> String:
	var kp: Variant = m.get("_keep") if m != null else null
	if not kp is Dictionary:
		print("PF82 KEEP %s 读不到 main._keep" % tag)
		return "na"
	var n_std := 0
	var n_pp := 0
	var with_tex := 0
	var texs := {}
	for v: Variant in (kp as Dictionary).values():
		if v is BaseMaterial3D:
			n_std += 1
			var b := v as BaseMaterial3D
			var has := false
			for i in BaseMaterial3D.TEXTURE_MAX:
				var t := b.get_texture(i as BaseMaterial3D.TextureParam)
				if t != null:
					has = true
					texs[t] = true
			if has:
				with_tex += 1
		elif v is ParticleProcessMaterial:
			n_pp += 1
	var est := 0.0
	var names := PackedStringArray()
	for t: Variant in texs:
		var tx := t as Texture2D
		if tx != null:
			est += float(tx.get_width() * tx.get_height()) * 4.0 * 1.33 / MB
			if names.size() < 8:
				names.append("%s %dx%d" % [tx.resource_path.get_file() if tx.resource_path != "" else tx.get_class(), tx.get_width(), tx.get_height()])
	var seen: Variant = m.get("keep_seen")
	print("PF82 KEEP %s 留住材质 %d 份（≈ 着色器 %d 份；标准材质 %d、粒子材质 %d；看过 %s 个）｜带贴图 %d 份，留住贴图 %d 张，按 RGBA8+mip 估上限 %.1f MB｜%s" % [
		tag, (kp as Dictionary).size(), (kp as Dictionary).size(), n_std, n_pp, str(seen), with_tex, texs.size(), est, " · ".join(names)])
	return "%d/%dtex/%.1fMB" % [(kp as Dictionary).size(), texs.size(), est]


## 预热样本有没有残留：Warm（黑幕批次的 holder）、WarmBg / WarmBgSamples（后台补建的视口和样本）、Vfx 根下被定住（PROCESS_MODE_DISABLED）的节点、
## 落在后台样本位置（主角下方 200 米）的节点
func _left(tag: String) -> String:
	var parts := PackedStringArray()
	for nm: String in ["Warm", "WarmBg", "WarmBgSamples"]:
		var f := root.find_children(nm, "", true, false)
		if not f.is_empty():
			parts.append("%s×%d" % [nm, f.size()])
	var frozen := 0
	var deep := 0
	var vr: Node = m.get_node_or_null("Vfx") if m != null else null
	if vr != null:
		for c: Node in vr.get_children():
			if c is Node3D:
				if c.process_mode == Node.PROCESS_MODE_DISABLED:
					frozen += 1
				if (c as Node3D).global_position.y < -150.0:
					deep += 1
	var s := "预热节点=%s Vfx根下定住=%d 地下样本=%d 孤儿节点=%d" % ["无" if parts.is_empty() else ",".join(parts), frozen, deep,
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]
	print("PF82 LEFT %s %s" % [tag, s])
	return s


# ---------------------------------------------------------------- 帧时

func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _t_prev > 0:
		var ms := float(now - _t_prev) / 1000.0
		_win_worst = maxf(_win_worst, ms)
		if ms > 100.0:
			_win_long += 1
		if _phase == "idle":
			_idle_worst = maxf(_idle_worst, ms)
			if ms > 100.0:
				_idle_long += 1
	_t_prev = now


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	if _wgd != null:
		_wgd.set("pf82_hook", Callable())
	print("PF82 RESULT " + msg)
	quit(0)
