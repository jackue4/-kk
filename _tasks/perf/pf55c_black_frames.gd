extends SceneTree
## PF-55c：涩谷进场黑场逐帧归因探针（窗口跑，主控执行；不进导出包）。
##
## 入口：默认走 res://scenes/main.tscn，等开机预热（手机档 / 网页 / --warm 才有）跑完、黑幕揭开后，再由探针调
## main._enter_level("city") 进涩谷 —— 和正式游玩一致（人在主城里才会进图）。
## 旧探针 pf55_city_load_check.gd 用 boss_test.tscn：cb_boot.gd 只等 1.2 s、不等开机预热就进涩谷，手机档开机预热
## （其中「英雄招式」32 项建样在 warmup.gd 的一个批次里一帧做完，日志 7.4–7.6 s）和涩谷载入交错在同一段黑幕里，
## PF-55 / PF-52b 记到的 7.7–8.1 s 长帧（基线同样有）就落在这里。加 --pf55c-race 走旧入口复现这条时序。
##
## 逐帧归因（每个间隔 = 上一帧开头到这一帧开头）：
## - 探针在切场前就常驻连上 process_frame，比所有协程的 await 先到，每帧开头记一个时间点；
## - RenderingServer.frame_pre_draw / frame_post_draw 切出「渲染提交」（兼容渲染器的首绘着色器编译、驱动侧上传、交换缓冲都在这段）；
## - 涩谷关卡 load_timings.sections 的累计值逐帧做差 → 本帧推进了哪些加载分段（city_data / city_world / city_level 的分段名）；
## - 关卡构造时刻 created_usec 与 _ready 时刻 load_timings.started → 进场那一帧里 main._enter_level 同步段
##   （切战斗档、关主城、load 关卡脚本及其 preload 链）占多少；
## - 遮罩上的载入字（预热阶段名「淬炼灵光 30%」、涩谷阶段名等），节点数 / 贴图 / 缓冲显存增量，上一帧绘制调用，管线编译计数（有才打）。
## 超过 50 ms 的帧即时打印（和 [warm] / [city] / [city-boss] 日志穿插，便于对照是哪一批）：
##   PF55C FRAME idx=<n> ms=<ms> sections=<名=ms,…> phase=<boot|city> black=<bool> stage=<载入字> mon=<…>
## 结束打印 PF55C BLACK / PF55C TOP 汇总，末行：
##   PF55C RESULT pass=<bool> worst_desktop=<ms|na> worst_touch=<ms|na> …（一轮只测一档，另一档写 na，两档各跑一遍）
## 判定：涩谷黑场（遮罩盖满且有载入字，含盖上和揭开的那两帧，口径同 pf55 探针）单帧 ≤ 100 ms；
## 开机预热段（phase=boot）单列 boot_worst，不计入判定。
##
## 参数（都在 `--` 之后）：
##   --touch                手机档（main.gd 自己读）
##   --pf55c-race           用 boss_test.tscn + cb_boot 的旧时序（不等开机预热）
##   --pf55c-preload        进图前先在主城里 load 关卡脚本和 Boss 导演脚本并计时（PF55C PRELOAD），用来量出脚本编译占入口帧多少
##   --pf55-baseline        原样传给关卡（PF-55 同步基线）
##   --pf55c-sfx            （PF-55d）进图前先在主城里合成音效库并计时（PF55C SFX），用来确认桌面档进图后那一帧是不是它
##
## PF-55d 起 main._enter_level 会把分步时间点记在 main.enter_marks（[步骤名, usec]）：探针按帧把落在本帧脚本段里的
## 步骤切出来，记成「入口:<步骤>=ms」（一段 = 上一个时间点或帧开头 → 这个时间点）；以 @ 开头的是事件，只标在 events= 里。
## 有分步时间点的帧不再用 created_usec / started 粗拆「入口同步段」。关卡 _ready 里记的涩谷分段（天空与日光初始化，约 2 ms）同时落在
## 「入口:挂关卡(关卡_ready)」段里，那一帧的「其他脚本」会少算这一点。另外每帧看一眼音效库（sfx.gd 的 _bank）是不是在本帧
## 从空变满，变了就在 events= 里标「音效库首次合成」——桌面档不开机预热，进图后 audio_director 第一次放音才现合成。
## 结束多打一行 PF55C MARKS：全部分步时间点「步骤#帧号=ms」，没落在任何采样帧里的标 #?。
## 故意不写 class_name。

const MAIN_SCENE := "res://scenes/main.tscn"
const RACE_SCENE := "res://scripts/city_boss/boss_test.tscn"
const CITY_LEVEL := "res://scripts/city/city_level.gd"
const CB_DIRECTOR := "res://scripts/city_boss/cb_director.gd"
const Sfx := preload("res://scripts/sfx.gd")
const LONG_MS := 50.0
const BUDGET_MS := 100.0
const MIB := 1048576.0
const PIPE_NAMES: Array[String] = ["PIPELINE_COMPILATIONS_CANVAS", "PIPELINE_COMPILATIONS_MESH",
	"PIPELINE_COMPILATIONS_SURFACE", "PIPELINE_COMPILATIONS_DRAW", "PIPELINE_COMPILATIONS_SPECIALIZATION"]

var _m: Node = null
var _phase := "start"            # start → boot → city → done
var _idx := 0
var _frame_start := 0
var _pre := 0
var _post := 0
var _stage := ""
var _covered_at_start := false
var _sec_prev := {}
var _city_split := false
var _mon_prev := PackedFloat64Array()
var _pipe_ids: Array[int] = []
var _pipe_prev := PackedFloat64Array()
var _boot_frames := PackedFloat64Array()
var _city_frames := PackedFloat64Array()
var _black_frames := PackedFloat64Array()
var _black_from := 0
var _black_to := 0
var _long_city := 0
var _top: Array[Array] = []      # [ms, 帧描述]
var _keep: Array = []            # --pf55c-preload 读进来的脚本，留住引用
var _mark_seen := 0              # PF-55d：main.enter_marks 里已归到帧的条数
var _mark_log := PackedStringArray()
var _sfx_ready_prev := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish(false, false, 0.0, "reason=headless")
		return
	var args := OS.get_cmdline_user_args()
	var race := args.has("--pf55c-race")
	for pname: String in PIPE_NAMES:
		if ClassDB.class_has_integer_constant("Performance", pname):
			_pipe_ids.append(ClassDB.class_get_integer_constant("Performance", pname))
	# 先连常驻回调再切场：之后每帧它都排在协程 await 之前，帧开头的时间点才准。
	process_frame.connect(_on_frame)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	if change_scene_to_file(RACE_SCENE if race else MAIN_SCENE) != OK:
		_finish(false, false, 0.0, "reason=scene")
		return
	_phase = "boot"
	var deadline := Time.get_ticks_msec() + 300_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		_m = current_scene
		if is_instance_valid(_m) and _m.get("level_ui") != null and _m.get("player") != null:
			break
	if not is_instance_valid(_m):
		_finish(false, false, 0.0, "reason=main_not_ready")
		return
	var boot_t0 := Time.get_ticks_msec()
	if args.has("--pf55c-preload"):
		_preload_scripts()
	if args.has("--pf55c-sfx"):
		var had := not Sfx._bank.is_empty()
		var ts := Time.get_ticks_usec()
		Sfx.ensure()
		print("PF55C SFX build_ms=%.1f built_before=%s" % [float(Time.get_ticks_usec() - ts) / 1000.0, had])
	if race:
		# 旧时序：cb_boot 自己在 1.2 s 后调 _enter_level，探针只看切场标志何时立起来。
		while Time.get_ticks_msec() < deadline and not bool(_m.get("_switching")):
			await process_frame
	else:
		# 等开机预热跑完：黑幕揭开、载入字清空、不在切场、没有关卡；至少等 1.2 s（同 cb_boot 的口径）。
		while Time.get_ticks_msec() < deadline:
			await process_frame
			if Time.get_ticks_msec() - boot_t0 >= 1200 and _shade_alpha() <= 0.001 and _loading_text().is_empty() \
					and not bool(_m.get("_switching")) and _m.get("level") == null:
				break
		print("PF55C CACHE city_level=%s cb_director=%s" % [ResourceLoader.has_cached(CITY_LEVEL), ResourceLoader.has_cached(CB_DIRECTOR)])
		_phase = "city"
		_m.call("_enter_level", "city")
	_phase = "city"
	var city: Node = null
	while Time.get_ticks_msec() < deadline:
		await process_frame
		city = _level()
		if city != null and not bool(_m.get("_switching")):
			break
	_phase = "done"
	var mobile := city != null and bool(city.get("mobile"))
	if city == null or bool(_m.get("_switching")) or not bool(city.get("_load_ready")):
		_finish(false, mobile, 0.0, "reason=load_failed_or_timeout")
		return
	_report(city, race)


func _preload_scripts() -> void:
	var cached := "%s/%s" % [ResourceLoader.has_cached(CITY_LEVEL), ResourceLoader.has_cached(CB_DIRECTOR)]
	var t0 := Time.get_ticks_usec()
	_keep.append(load(CITY_LEVEL))
	var t1 := Time.get_ticks_usec()
	_keep.append(load(CB_DIRECTOR))
	var t2 := Time.get_ticks_usec()
	print("PF55C PRELOAD city_level_ms=%.1f cb_director_ms=%.1f cached_before=%s" % [
		float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, cached])


# ---------- 逐帧 ----------

func _on_pre_draw() -> void:
	_pre = Time.get_ticks_usec()


func _on_post_draw() -> void:
	_post = Time.get_ticks_usec()


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _phase == "start" or _phase == "done" or _frame_start == 0 or not is_instance_valid(_m):
		_begin_frame(now)
		return
	_idx += 1
	var ms := float(now - _frame_start) / 1000.0
	var covered := _covered()
	var black := _phase == "city" and (covered or _covered_at_start)
	var events := PackedStringArray()
	var parts := _attribute(now, ms, events)
	var sfx_ready := not Sfx._bank.is_empty()
	if sfx_ready and not _sfx_ready_prev:
		events.append("音效库首次合成")
	_sfx_ready_prev = sfx_ready
	if _phase == "boot":
		_boot_frames.append(ms)
	elif _phase == "city":
		_city_frames.append(ms)
		if black:
			_black_frames.append(ms)
			if _black_from == 0:
				_black_from = _frame_start
			_black_to = now
	if ms > LONG_MS:
		var stage_end := _loading_text()
		var stage := _stage if stage_end == _stage else "%s→%s" % [_stage, stage_end]
		var line := "PF55C FRAME idx=%d ms=%.1f sections=%s phase=%s black=%s stage=%s mon=%s events=%s" % [
			_idx, ms, parts, _phase, black, stage if not stage.is_empty() else "-", _monitors_delta(),
			"|".join(events) if not events.is_empty() else "-"]
		print(line)
		if _phase == "city":
			_long_city += 1
			_top.append([ms, "idx=%d ms=%.1f black=%s %s" % [_idx, ms, black, parts]])
	_begin_frame(now)


func _begin_frame(now: int) -> void:
	_frame_start = now
	_stage = _loading_text() if is_instance_valid(_m) else ""
	_covered_at_start = is_instance_valid(_m) and _covered()
	_mon_prev = _monitors()
	_pipe_prev = _pipes()
	var city: Node = _level()
	if city != null:
		var timings: Object = city.get("load_timings")
		if timings != null:
			_sec_prev = (timings.get("sections") as Dictionary).duplicate()


## 本帧（上一帧开头到这一帧开头）的分段明细，按耗时降序拼成「名=ms,…」；本帧的 @ 事件追加进 events。
func _attribute(now: int, ms: float, events: PackedStringArray) -> String:
	var parts: Array[Array] = []
	var drew := _pre >= _frame_start and _post >= _pre and _post <= now
	var script_end := _pre if drew else now
	var script_ms := float(script_end - _frame_start) / 1000.0
	var other := script_ms
	# PF-55d：main._enter_level 的分步时间点
	var marked := 0.0
	var steps := 0
	var marks: Variant = _m.get("enter_marks")
	if marks is Array:
		var list: Array = marks
		if list.size() < _mark_seen:
			_mark_seen = 0          # 新一次进图清空重记了
		var prev := _frame_start
		while _mark_seen < list.size():
			var mk: Array = list[_mark_seen]
			var t := int(mk[1])
			if t > script_end:
				break               # 下一帧的
			_mark_seen += 1
			var step := String(mk[0])
			if t < _frame_start:
				_mark_log.append("%s#?" % step)
				continue
			if step.begins_with("@"):
				events.append(step)
				_mark_log.append("%s#%d" % [step, _idx])
			else:
				var seg := float(t - prev) / 1000.0
				parts.append(["入口:" + step, seg])
				marked += seg
				steps += 1
				_mark_log.append("%s#%d=%.1f" % [step, _idx, seg])
			prev = t
	other -= marked
	var city := _level()
	if steps > 0:
		_city_split = true          # 有分步时间点就不再用 created_usec / started 粗拆
	if city != null:
		if not _city_split:
			_city_split = true
			var created := int(city.get("created_usec"))
			var timings0: Object = city.get("load_timings")
			var started := int(timings0.get("started")) if timings0 != null else 0
			if created >= _frame_start and created <= script_end:
				# 关卡对象在本帧构造：此前是 main._enter_level 的同步段（含帧开头别的 _process 和补间）
				var entry := float(created - _frame_start) / 1000.0
				parts.append(["入口同步段(切战斗档/关主城/读关卡脚本)", entry])
				other -= entry
				if started >= created and started <= script_end:
					var construct := float(started - created) / 1000.0
					parts.append(["关卡构造到_ready", construct])
					other -= construct
		var timings: Object = city.get("load_timings")
		if timings != null:
			var sec: Dictionary = timings.get("sections")
			for key: String in sec:
				var spent := float(int(sec[key]) - int(_sec_prev.get(key, 0))) / 1000.0
				if spent < 0.05:
					continue
				if spent > script_ms + 1.0:
					# 道具及图集等分段在多帧工作做完后才记一次账，增量大于本帧，标出来不扣
					parts.append(["涩谷:%s(跨帧累计)" % key, spent])
				else:
					parts.append(["涩谷:" + key, spent])
					other -= spent
	parts.append(["其他脚本" if city == null else "其他脚本(含Boss导演/预热/main)", maxf(other, 0.0)])
	if drew:
		parts.append(["渲染提交(含首绘编译/上传/交换)", float(_post - _pre) / 1000.0])
		parts.append(["物理与帧间", float(now - _post) / 1000.0])
	else:
		parts.append(["未见渲染", 0.0])
	parts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	var out := PackedStringArray()
	for p: Array in parts:
		if float(p[1]) >= 0.5 or String(p[0]) == "未见渲染":
			out.append("%s=%.1f" % [p[0], p[1]])
	return ",".join(out)


func _monitors() -> PackedFloat64Array:
	return PackedFloat64Array([
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
	])


func _pipes() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for id: int in _pipe_ids:
		out.append(Performance.get_monitor(id as Performance.Monitor))
	return out


func _monitors_delta() -> String:
	var cur := _monitors()
	var text := "nodes%+d,tex%+.1fMiB,buf%+.1fMiB,draws=%d" % [
		int(cur[0] - _mon_prev[0]), (cur[1] - _mon_prev[1]) / MIB, (cur[2] - _mon_prev[2]) / MIB,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]
	var pipes := _pipes()
	var compiled := 0.0
	for i in mini(pipes.size(), _pipe_prev.size()):
		compiled += pipes[i] - _pipe_prev[i]
	if compiled > 0.0:
		text += ",pipelines%+d" % int(compiled)
	return text


# ---------- 状态 ----------

func _level() -> Node:
	if not is_instance_valid(_m):
		return null
	var lv := _m.get("level") as Node
	if lv == null or not is_instance_valid(lv) or lv.get("load_timings") == null:
		return null
	return lv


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


## 口径同 pf55_city_load_check.gd：遮罩盖满且有载入字。
func _covered() -> bool:
	return _shade_alpha() >= 0.999 and not _loading_text().is_empty()


# ---------- 汇总 ----------

func _report(city: Node, race: bool) -> void:
	var mobile := bool(city.get("mobile"))
	var world: Node = city.get("world")
	var data: Object = city.get("data")
	var building_meshes := 0
	var ground_meshes := 0
	var fine_meshes := 0
	for child: Node in world.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var label := String(mesh.name)
		if label.begins_with("T"):
			building_meshes += 1
		elif label.begins_with("G"):
			ground_meshes += 1
			if label.ends_with("_2"):
				fine_meshes += 1
	var buildings := int(data.get("count")) - 1
	# 本卡只动埋点，加载结果必须和 PF-55 一致：楼 950、楼体网格 342、地面网格 306、细格 81。
	var same := buildings == 950 and building_meshes == 342 and ground_meshes == 306 and fine_meshes == 81
	var black := _black_frames.duplicate()
	black.sort()
	var all := _city_frames.duplicate()
	all.sort()
	var boot := _boot_frames.duplicate()
	boot.sort()
	var worst: float = black[-1] if not black.is_empty() else 0.0
	print("PF55C BLACK mobile=%s race=%s total_ms=%.1f samples=%d p50=%.2f p95=%.2f p99=%.2f worst=%.2f long=%d city_all_worst=%.2f city_all_samples=%d boot_samples=%d boot_worst=%.2f" % [
		mobile, race, float(_black_to - _black_from) / 1000.0, black.size(), _pct(black, 0.50), _pct(black, 0.95),
		_pct(black, 0.99), worst, _long_city, all[-1] if not all.is_empty() else 0.0, all.size(), boot.size(),
		boot[-1] if not boot.is_empty() else 0.0])
	_top.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i in mini(_top.size(), 5):
		print("PF55C TOP #%d %s" % [i + 1, _top[i][1]])
	print("PF55C MARKS %s" % (" ; ".join(_mark_log) if not _mark_log.is_empty() else "无（main 没有 enter_marks）"))
	var ok := same and not black.is_empty() and worst <= BUDGET_MS
	_finish(ok, mobile, worst, "buildings=%d building_meshes=%d ground_meshes=%d fine_meshes=%d same=%s" % [
		buildings, building_meshes, ground_meshes, fine_meshes, same])


func _pct(sorted: PackedFloat64Array, q: float) -> float:
	return sorted[clampi(ceili(sorted.size() * q) - 1, 0, sorted.size() - 1)] if not sorted.is_empty() else 0.0


func _finish(pass_check: bool, mobile: bool, worst: float, note: String) -> void:
	var w: String = ("%.2f" % worst) if worst > 0.0 else "na"
	print("PF55C RESULT pass=%s worst_desktop=%s worst_touch=%s %s" % [pass_check, "na" if mobile else w, w if mobile else "na", note])
	quit(0 if pass_check else 1)
