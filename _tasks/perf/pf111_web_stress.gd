extends "res://_tasks/perf/pf110_web_stress.gd"
## 复用原 600 次测试，保留原始统计。额外给出日志边界、前两秒和后续稳态，区分绘制等待与 DK 脚本。
## 仅限模拟测试包，可选 --pf111-warm 单独对照预先画过破坏材质的情况，不写入正式脚本。

# 新旧实验必须分开跑。观察真实的建样通知，避免压力段补画遮蔽正式入口漏接。
const DrawWorld := preload("res://scripts/destruct_kit/dk_world.gd")
const DrawFlags := preload("res://scripts/perf_flags.gd")
var _draw := DrawFlags.room_dk_draw(false, OS.get_cmdline_user_args())
var _samples := {}
var _sample_before_world := false
var _warm_fx := OS.get_cmdline_user_args().has("--pf111-warm")
var _log_us := 0
var _prev_sync := 0
var _prev_sched := 0
var _prev_upload := 0
var _slow: Array = []
var _first := PackedFloat64Array()
var _steady := PackedFloat64Array()
var _max_cpu := 0
var _warm_start := 0
var _warm_max := 0.0
# 只在固定压力段及原有的五秒排空期读取同一实例，避免逐帧查节点和输出日志。
const StressPK := preload("res://scripts/perf_kit/pk_level.gd")
var _pk: StressPK
var _gov := {}
var _gov_frames := 0
var _gov_cpu := 0
var _gov_sched := 0
var _gov_start := 0
# 只在测试入口保留上一步的累计值。正式世界已有计数，无需在逐块消费内插计时。
var _prev_colf := 0
var _prev_fallt := 0
var _prev_flush := 0
var _prev_tex := 0
var _prev_processed := 0
var _prev_meshed := 0


func _ready() -> void:
	if _draw:
		get_tree().node_added.connect(_watch_draws)
	else:
		# 专用压测包原有的无参组和旧池组都不能提前编译。用现有开关仅在本次测量进程回退。
		DrawFlags.choose("PF-111", true)
		DrawFlags.apply_level()
	super._ready()


func _watch_draws(node: Node) -> void:
	if node.name == "DkWarmDraws" and node is DrawWorld.DrawSamples:
		_samples = node.get("times")
		_sample_before_world = node.get_parent().get("dk") == null


func _place(lv: Node, h: float, pitch: float, zoom: float) -> void:
	super._place(lv, h, pitch, zoom)
	# 原脚本在创建临时破坏世界后还会稳镜两秒。只在这段做预热对照，另记预热所处帧的代价。
	if _warm_fx and is_instance_valid(_target) and is_instance_valid(_eye):
		_warm_start = Time.get_ticks_usec()
		_warm_max = 0.0
		_target.call("warm", _eye.global_position - _eye.global_basis.z * 10.0)
	elif _draw and is_instance_valid(_target) and is_instance_valid(_eye) and str(m.get("_level_id")) == "nyc":
		# 纽约房间无正式 DK。仅在夹具已生成临时世界的两秒稳镜期内，用这张图自己的材质试画。
		_warm_start = Time.get_ticks_usec()
		_warm_max = 0.0
		var guard := func() -> bool: return is_instance_valid(_target) and _start_us == 0
		DrawWorld.warm_draws(lv as Node3D, _eye, guard, lv.get("_mat_bldg_dk"), _target.get("quad_shader"),
				_target.get("quad_params"), int(_target.get("tier")) == 0)


func _emit(seg: String, d: Dictionary) -> void:
	# 预热样本跨越的帧含其他黑幕开销。另列脚本建样耗时，不能把两项都归为着色器编译。
	if _draw and (seg.ends_with(".dk_ready") or seg.ends_with(".dk")):
		d["draw_samples"] = _samples.duplicate(true)
		d["before_world"] = _sample_before_world
		d["draw_valid"] = (not _warm_fx and int(_samples.get("completed", 0)) == 4
				and _sample_before_world == seg.begins_with("city.") and is_instance_valid(m.get("level"))
				and not (m.get("level") as Node).has_node("DkWarmDraws"))
	# 两段各取一份快照，避免排空期的变化回写已完成的三十秒样本。
	if (seg.ends_with(".dk") or seg.ends_with(".rest")) and not _gov.is_empty():
		d["governor"] = _gov.duplicate()
	if seg.ends_with(".rest"):
		_gov.clear()
		_pk = null
		_samples = {}
		_sample_before_world = false
		_warm_max = 0.0
	var begin := Time.get_ticks_usec()
	super._emit(seg, d)
	if seg.ends_with(".dk_ready"):
		_log_us = Time.get_ticks_usec() - begin
		_warm_start = 0


func _sample(secs: float) -> Dictionary:
	if _start_us == 0:
		return await super._sample(secs)
	# 稳镜和普通机位不计入压力。父类已把本图累计统计清零，首发后的下一次调度才处理它的网格。
	_pk = (m.get("level") as Node).get_node_or_null("PkLevel") as StressPK
	_gov = {"frames": 0, "missed": 0, "tighten": 0, "recover": 0, "unbound": 0, "mismatch": 0,
		"soft_limited": 0, "budget_sum_us": 0, "cpu_sum_us": 0, "cpu_over": 0, "sched_over": 0,
		"active_peak": 0, "active_frames": 0, "active_budget_us": 0, "active_cpu_us": 0, "clear_ms": -1.0}
	_gov_frames = 0
	_gov_cpu = 0
	_gov_sched = 0
	_gov_start = 0
	_prev_sync = 0
	_prev_sched = 0
	var fx: Node = _target.get("debris")
	_prev_upload = int((fx.get("stats") as Dictionary).upload_us)
	_slow.clear()
	_first.clear()
	_steady.clear()
	_max_cpu = 0
	var d := await super._sample(secs)
	# 不扣除慢帧，完整分位数仍由父类上报。时间分解仅用于定位，不能代替整段验收。
	var stats: Dictionary = _target.get("stats")
	d["diagnosis"] = {"prewarm": _warm_fx, "prewarm_max_ms": _round(_warm_max), "ready_emit_us": _log_us,
		"boundary_ms": _round(_ft[0]) if not _ft.is_empty() else -1.0, "first2": _stats(_first),
		"steady": _stats(_steady), "slow": _slow.duplicate(), "max_accounted_us": _max_cpu, "schedule_max_us": stats.frame_max_us,
		"cut_max_us": stats.cut_max_us, "collapse_max_us": stats.colf_max_us, "flush_max_us": stats.flush_max_us,
		"texture_max_us": stats.tex_max_us, "collapses": stats.collapses, "tier": _target.get("tier"),
		"chip_cap": _target.get("chip_cap"), "dust_cap": _target.get("dust_cap"), "debris_dist": _target.get("debris_dist")}
	return d


# 该探针优先级晚于稳帧和 DK。首发时记录绑定，后续按已完成的调度计实际预算，
# 避免把首次发射之前的空帧计作首击开销。纽约仅为临时夹具，不能假定已绑定。
func _observe_budget() -> void:
	var dk := _target as DrawWorld
	var st := dk.stats
	var frames := int(st.frames)
	var lv := _pk.lv if is_instance_valid(_pk) else -1
	# opts.get 返回变体，显式指定布尔类型，避免脚本编译时无法推断绑定结果。
	var bound: bool = lv >= 0 and _pk.opts.get("dk") == dk
	var fx := _pk.fx_k if lv >= 0 else -1.0
	var bus := dk.last_budget_us
	if _gov_start == 0:
		_gov_start = _prev
		_gov["first"] = {"lv": lv, "fx": fx, "bound": bound, "load_k": dk.load_k,
			"base_us": dk.budget_us, "soft_us": dk.soft_us, "sync_limit_us": dk.blast_budget_us}
		_gov["min_lv"] = lv
		_gov["max_lv"] = lv
	elif frames > _gov_frames:
		var delta := frames - _gov_frames
		_gov.missed += delta - 1
		_gov.frames += 1
		if int(_gov.frames) == 1:
			_gov["min_us"] = bus
			_gov["max_us"] = bus
			_gov["first_us"] = bus
		_gov.min_us = mini(int(_gov.min_us), bus)
		_gov.max_us = maxi(int(_gov.max_us), bus)
		_gov.budget_sum_us += bus
		_gov.soft_limited += int(bus < int(dk.budget_us * dk.load_k))
		_gov.unbound += int(not bound)
		_gov.mismatch += int(bound and not is_equal_approx(fx, dk.load_k))
		_gov.tighten += int(lv > int(_gov.last_lv))
		_gov.recover += int(lv < int(_gov.last_lv))
		_gov.min_lv = mini(lv, int(_gov.min_lv))
		_gov.max_lv = maxi(lv, int(_gov.max_lv))
		# 整段调度还包括回收、上传和刷新，单列真正消费距离桶的耗时超额次数。
		if delta == 1:
			var cpu := int(st.frame_us) - _gov_cpu
			# 本帧新发的爆点在调度之后才产生，按上一帧末仍有活的情况归入积压组。
			if int(_gov.active) > 0:
				_gov.active_frames += 1
				_gov.active_budget_us += bus
				_gov.active_cpu_us += cpu
			_gov.cpu_sum_us += cpu
			_gov.cpu_over += int(cpu > bus)
			var sched := int(st.sched_us) - _gov_sched
			_gov.sched_over += int(sched > bus)
			# 不同分项各自的最大值通常不在同帧。只在完整单步刷新峰值时留快照，不逐帧打印。
			var peak_cpu := not _gov.has("frame_peak") or cpu > int(_gov.frame_peak.cpu_us)
			var peak_sched := not _gov.has("bucket_peak") or sched > int(_gov.bucket_peak.sched_us)
			if peak_cpu or peak_sched:
				var colf := int(st.colf_us) - _prev_colf
				var fallt := int(st.fallt_us) - _prev_fallt
				var flush := int(st.flush_us) - _prev_flush
				var tex := int(st.tex_us) - _prev_tex
				# 余项还含视锥、回填、回收、折叠等，不能直接归给某个块。快照整体替换，避免回写压力段。
				var peak := {"frame": frames, "cpu_us": cpu, "budget_us": bus, "sched_us": sched,
						"colf_us": colf, "fallt_us": fallt, "flush_us": flush, "tex_us": tex,
						"other_us": cpu - sched - colf - fallt - flush - tex,
						"processed": int(st.processed) - _prev_processed, "meshed": int(st.meshed) - _prev_meshed}
				if peak_cpu:
					_gov["frame_peak"] = peak
				if peak_sched:
					_gov["bucket_peak"] = peak
	_prev_colf = int(st.colf_us)
	_prev_fallt = int(st.fallt_us)
	_prev_flush = int(st.flush_us)
	_prev_tex = int(st.tex_us)
	_prev_processed = int(st.processed)
	_prev_meshed = int(st.meshed)
	_gov_frames = frames
	_gov_cpu = int(st.frame_us)
	_gov_sched = int(st.sched_us)
	_gov["last_lv"] = lv
	_gov["last_load_k"] = dk.load_k
	# 排空只看仍可消费的任务，屏外等镜头的块另报。保留父类原始总队列读数。
	var active := dk._queued.size() - dk._offview.size() + dk.blasts_pending() + dk._cols_dirty.size() + dk.collapses_pending()
	_gov["active"] = active
	_gov["offview"] = dk._offview.size()
	_gov.active_peak = maxi(active, int(_gov.active_peak))
	# 首发可能被软预算推迟到下一帧，另列真正命中时的绑定和负载。
	if not _gov.has("first_hit") and int(st.hit) > 0:
		_gov["first_hit"] = {"lv": lv, "fx": fx, "bound": bound, "load_k": dk.load_k, "issued": _shots}
	if _shots == 600 and int(st.blasts) == 600 and active == 0:
		_gov.clear_ms = _round(float(_prev - _gov_start) / 1000.0)


func _process(dt: float) -> void:
	# 父类先记录时间再打本帧爆点。因此要在调用前取累计差值，才能把上一帧爆点算到同一采样间隔。
	var old := _prev
	if _start_us == 0 or not _rec or not is_instance_valid(_target):
		super._process(dt)
		# 停发后沿用原五秒窗口直到可调度积压清零，超窗保留负值，不另等帧。
		if _gov_start > 0 and not _gov.is_empty() and float(_gov.clear_ms) < 0.0 and is_instance_valid(_target):
			_observe_budget()
		if _warm_start > 0 and _prev > _warm_start:
			_warm_max = maxf(_warm_max, float(_prev - old) / 1000.0)
		return
	var stats: Dictionary = _target.get("stats")
	var fx: Node = _target.get("debris")
	var sync := int(stats.sync_us)
	var sched := int(stats.frame_us)
	var upload := int((fx.get("stats") as Dictionary).upload_us)
	var done := _shots
	super._process(dt)
	if _shots > 0 and float(_gov.clear_ms) < 0.0:
		_observe_budget()
	var ms := float(_prev - old) / 1000.0
	var elapsed := _prev - _start_us
	var cost := sync - _prev_sync + sched - _prev_sched + upload - _prev_upload
	_max_cpu = maxi(_max_cpu, cost)
	if _ft.size() > 1:
		if elapsed < 2000000:
			_first.append(ms)
		else:
			_steady.append(ms)
	if ms > 100.0 and _slow.size() < 12:
		_slow.append({"frame": _ft.size(), "elapsed_ms": _round(float(elapsed) / 1000.0), "ms": _round(ms),
			"issued": done, "sync_us": sync - _prev_sync, "schedule_us": sched - _prev_sched, "upload_us": upload - _prev_upload})
	_prev_sync = sync
	_prev_sched = sched
	_prev_upload = upload
