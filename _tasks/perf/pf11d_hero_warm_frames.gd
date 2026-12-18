extends SceneTree
## PF-11d：开机主城预热「推演新招」逐帧探针（窗口跑，主控执行；_tasks/ 不进导出包）。
##
## 从开机到主城可玩（黑幕揭开、载入字清空、主角解冻），每帧记一个间隔（上一帧开头 → 这一帧开头）：
## - 探针在切场前就常驻连上 process_frame，排在所有协程 await 之前，时间点准；
## - RenderingServer.frame_pre_draw / frame_post_draw 切出「渲染提交」（首绘着色器编译、上传、交换缓冲）；
## - 遮罩上的载入字（「正在接入超能学院 · 推演新招 42%」）标出这一帧属于预热哪个阶段。
## 预热期超过 50 ms 的帧即时打印：
##   PF11D FRAME idx=<n> ms=<ms> script=<ms> render=<ms> stage=<开头阶段[→结尾阶段]> nodes=<±n>
## 「推演新招」段 = 开头或结尾的载入字里有「推演新招」的帧；打印总时长、最长单帧、帧数、超 50 / 100 ms 的帧数，
## 以及 warmup.gd 的 hero_stats（批数、单批建样最长）。末行：
##   PF11D RESULT pass=<bool> worst_hero_frame=<ms> hero_total=<ms> mode=<sliced|baseline> mobile=<bool> …
## 判定：推演新招段最长单帧 ≤ 100 ms（验收线；单批建样预算 40 ms + 渲染）。总时长对比基线由主控用两轮读数算（≤ +15%）。
##
## 参数（都在 `--` 之后）：
##   --touch            手机档（main.gd 自己读；会自动开机预热）
##   --warm             桌面档要加这个才有开机预热（main._warm 默认只在手机 / 网页开）
##   --pf11d-baseline   warmup.gd 走旧的一次建完（_batch + HeroFx.warm），对照用
##   --pf11d-nodeps     不拆 preload 链（HeroFx.warm_split_deps = false；第 2 轮起这是默认）
##   --pf11d-deps       拆 preload 链（第 1 轮的做法，对照用）
##   --pf11d-nobg       主城不拆「黑幕核心项 + 可玩后后台补」，32 项全在黑幕里分帧（第 1 轮的做法，对照用）
## 第 2 轮：主城黑幕只建本机主角的几项，其余在可玩后空闲帧补（warmup.gd 的 _hero_idle_warm）。探针在主城可玩后接着采样，
## 等后台做完（最多 180 s），打印 PF11D BG（后台总时长、最长帧、超 100 ms 帧数）；后台的长帧只报不判（玩家停手时才做）。
## 故意不写 class_name。

const MAIN_SCENE := "res://scenes/main.tscn"
const WARMUP := "res://scripts/warmup.gd"
const HERO_FX := "res://scripts/hero_fx.gd"
const HERO_STAGE := "推演新招"
const LONG_MS := 50.0
const BUDGET_MS := 100.0

var _m: Node = null
var _phase := "start"            # start → boot → done
var _idx := 0
var _frame_start := 0
var _pre := 0
var _post := 0
var _stage := ""
var _nodes_prev := 0.0
var _warm_frames := PackedFloat64Array()
var _hero_frames := PackedFloat64Array()
var _hero_from := 0
var _hero_to := 0
var _hero_long := 0
var _hero_over := 0
var _warm_from := 0
var _warm_to := 0
var _warm_long := 0
var _stage_worst := {}           # 阶段名 → 最长帧
var _top: Array[Array] = []      # [ms, 描述]
var _bg_frames := PackedFloat64Array()
var _bg_top: Array[Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish(false, "reason=headless")
		return
	var args := OS.get_cmdline_user_args()
	var hero_gd: GDScript = load(HERO_FX)
	if args.has("--pf11d-nodeps"):
		hero_gd.set("warm_split_deps", false)
	elif args.has("--pf11d-deps"):
		hero_gd.set("warm_split_deps", true)
	print("PF11D SETUP baseline=%s split_deps=%s touch=%s warm_arg=%s" % [args.has("--pf11d-baseline"),
		hero_gd.get("warm_split_deps"), args.has("--touch"), args.has("--warm")])
	process_frame.connect(_on_frame)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	if change_scene_to_file(MAIN_SCENE) != OK:
		_finish(false, "reason=scene")
		return
	_phase = "boot"
	var deadline := Time.get_ticks_msec() + 300_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		_m = current_scene
		if is_instance_valid(_m) and _m.get("level_ui") != null and _m.get("player") != null:
			break
	if not is_instance_valid(_m):
		_finish(false, "reason=main_not_ready")
		return
	var t0 := Time.get_ticks_msec()
	var saw_warm := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not _loading_text().is_empty():
			saw_warm = true
		# 没有开机预热（桌面档没加 --warm）：5 s 内都没见到载入字就结束
		if not saw_warm and Time.get_ticks_msec() - t0 > 5000:
			_phase = "done"
			_finish(false, "reason=no_boot_warm（桌面档请加 --warm）")
			return
		if saw_warm and Time.get_ticks_msec() - t0 >= 1200 and _loading_text().is_empty() and _shade_alpha() <= 0.001 \
				and _player_live():
			break
	if Time.get_ticks_msec() >= deadline:
		_phase = "done"
		_finish(false, "reason=timeout")
		return
	# 第 2 轮：主城可玩后接着采样后台补预热（没有后台任务就直接汇总）
	var warm_gd: GDScript = load(WARMUP)
	_phase = "bg"
	var bg_t0 := Time.get_ticks_msec()
	var bg_wait := Time.get_ticks_msec() + 180_000
	var bg_ms := -1.0
	while Time.get_ticks_msec() < bg_wait:
		await process_frame
		var bs: Variant = warm_gd.get("hero_bg_stats")
		if not (bs is Dictionary) or (bs as Dictionary).is_empty():
			if Time.get_ticks_msec() - bg_t0 > 3000:
				break      # 没起后台任务
			continue
		if bool((bs as Dictionary).get("done", false)) or bool((bs as Dictionary).get("aborted", false)):
			bg_ms = float(Time.get_ticks_msec() - bg_t0)
			break
	_phase = "done"
	_report_bg(warm_gd, bg_ms)
	_report()


# ---------- 逐帧 ----------

func _on_pre_draw() -> void:
	_pre = Time.get_ticks_usec()


func _on_post_draw() -> void:
	_post = Time.get_ticks_usec()


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _phase == "bg" and _frame_start != 0:
		var bms := float(now - _frame_start) / 1000.0
		_bg_frames.append(bms)
		if bms > LONG_MS:
			_bg_top.append([bms, "ms=%.1f nodes=%+d" % [bms, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - _nodes_prev)]])
		_begin_frame(now)
		return
	if _phase != "boot" or _frame_start == 0 or not is_instance_valid(_m):
		_begin_frame(now)
		return
	_idx += 1
	var ms := float(now - _frame_start) / 1000.0
	var stage_end := _loading_text()
	var in_warm := not _stage.is_empty() or not stage_end.is_empty()
	if in_warm:
		_warm_frames.append(ms)
		if _warm_from == 0:
			_warm_from = _frame_start
		_warm_to = now
		var key := _short(stage_end if not stage_end.is_empty() else _stage)
		_stage_worst[key] = maxf(float(_stage_worst.get(key, 0.0)), ms)
	var hero := _stage.contains(HERO_STAGE) or stage_end.contains(HERO_STAGE)
	if hero:
		_hero_frames.append(ms)
		if _hero_from == 0:
			_hero_from = _frame_start
		_hero_to = now
		if ms > LONG_MS:
			_hero_long += 1
		if ms > BUDGET_MS:
			_hero_over += 1
	if in_warm and ms > LONG_MS:
		_warm_long += 1
		var drew := _pre >= _frame_start and _post >= _pre and _post <= now
		var script_ms := float((_pre if drew else now) - _frame_start) / 1000.0
		var render_ms := float(_post - _pre) / 1000.0 if drew else 0.0
		var stage := _stage if stage_end == _stage else "%s→%s" % [_stage, stage_end]
		var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var line := "PF11D FRAME idx=%d ms=%.1f script=%.1f render=%.1f hero=%s stage=%s nodes=%+d" % [
			_idx, ms, script_ms, render_ms, hero, stage if not stage.is_empty() else "-", int(nodes - _nodes_prev)]
		print(line)
		_top.append([ms, line.trim_prefix("PF11D FRAME ")])
	_begin_frame(now)


func _begin_frame(now: int) -> void:
	_frame_start = now
	_stage = _loading_text() if is_instance_valid(_m) else ""
	_nodes_prev = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)


# ---------- 状态 ----------

func _shade_alpha() -> float:
	var ui := _m.get("level_ui") as Node
	if ui == null:
		return 0.0
	var shade := ui.get("_fade") as ColorRect
	return shade.color.a if shade != null else 0.0


func _loading_text() -> String:
	var ui := _m.get("level_ui") as Node
	if ui == null:
		return ""
	var hint := ui.get("_loading") as Label
	return hint.text if hint != null else ""


func _player_live() -> bool:
	var p := _m.get("player") as Node
	return p != null and p.process_mode != Node.PROCESS_MODE_DISABLED


## 「正在接入超能学院 · 推演新招 42%」→「推演新招」
func _short(text: String) -> String:
	var s := text.get_slice("·", text.get_slice_count("·") - 1).strip_edges()
	var sp := s.rfind(" ")
	if sp > 0 and s.ends_with("%"):
		s = s.substr(0, sp)
	return s if not s.is_empty() else text


# ---------- 汇总 ----------

func _report() -> void:
	var mobile := bool(_m.get("_mobile"))
	var warm_gd: GDScript = load(WARMUP)
	var stats: Variant = warm_gd.get("hero_stats")
	var st: Dictionary = stats if stats is Dictionary else {}
	var mode := str(st.get("mode", "na"))
	var hero := _hero_frames.duplicate()
	hero.sort()
	var warm := _warm_frames.duplicate()
	warm.sort()
	var worst_hero: float = hero[-1] if not hero.is_empty() else 0.0
	var hero_total := float(_hero_to - _hero_from) / 1000.0
	print("PF11D WARM mobile=%s total_ms=%.1f frames=%d long=%d p50=%.2f p95=%.2f p99=%.2f worst=%.2f last_ms=%s" % [
		mobile, float(_warm_to - _warm_from) / 1000.0, warm.size(), _warm_long, _pct(warm, 0.50), _pct(warm, 0.95),
		_pct(warm, 0.99), warm[-1] if not warm.is_empty() else 0.0, str(warm_gd.get("last_ms"))])
	var stages := PackedStringArray()
	for k: String in _stage_worst:
		stages.append("%s=%.1f" % [k, float(_stage_worst[k])])
	print("PF11D STAGES worst_by_stage=%s" % ",".join(stages))
	print("PF11D HERO mode=%s total_ms=%.1f frames=%d worst=%.2f p50=%.2f p95=%.2f over50=%d over100=%d batches=%s worst_build_ms=%s stats_ms=%s" % [
		mode, hero_total, hero.size(), worst_hero, _pct(hero, 0.50), _pct(hero, 0.95), _hero_long, _hero_over,
		str(st.get("batches", "na")), str(st.get("worst_build_ms", "na")), str(st.get("ms", "na"))])
	_top.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i in mini(_top.size(), 8):
		print("PF11D TOP #%d %s" % [i + 1, _top[i][1]])
	var ok := not hero.is_empty() and worst_hero <= BUDGET_MS
	print("PF11D RESULT pass=%s worst_hero_frame=%.2f hero_total=%.1f mode=%s mobile=%s hero_frames=%d warm_total=%.1f" % [
		ok, worst_hero, hero_total, mode, mobile, hero.size(), float(_warm_to - _warm_from) / 1000.0])
	quit(0 if ok else 1)


func _report_bg(warm_gd: GDScript, bg_ms: float) -> void:
	var bs: Variant = warm_gd.get("hero_bg_stats")
	var st: Dictionary = bs if bs is Dictionary else {}
	var f := _bg_frames.duplicate()
	f.sort()
	var over100 := 0
	for v: float in f:
		if v > BUDGET_MS:
			over100 += 1
	print("PF11D BG started=%s done=%s wall_ms=%.0f frames=%d worst=%.2f p50=%.2f over50=%d over100=%d batches=%s worst_build_ms=%s stats_ms=%s" % [
		not st.is_empty(), str(st.get("done", "na")), bg_ms, f.size(), f[-1] if not f.is_empty() else 0.0, _pct(f, 0.5),
		_bg_top.size(), over100, str(st.get("batches", "na")), str(st.get("worst_build_ms", "na")), str(st.get("ms", "na"))])
	_bg_top.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i in mini(_bg_top.size(), 5):
		print("PF11D BG_TOP #%d %s" % [i + 1, _bg_top[i][1]])


func _pct(sorted: PackedFloat64Array, q: float) -> float:
	return sorted[clampi(ceili(sorted.size() * q) - 1, 0, sorted.size() - 1)] if not sorted.is_empty() else 0.0


func _finish(pass_check: bool, note: String) -> void:
	print("PF11D RESULT pass=%s worst_hero_frame=na hero_total=na %s" % [pass_check, note])
	quit(0 if pass_check else 1)
