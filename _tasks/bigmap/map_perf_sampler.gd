extends Node
## 调试面板的帧时采样器（PF-58）。只在开发面板里按需创建，默认关闭。
## - 按墙钟（Time.get_ticks_usec 的差）记帧间隔，不读 _process 的 delta，避免慢动作 / 顿帧改 time_scale 后读数被缩放；
## - 有界环形缓冲（CAP 个 float32，约 70 KB），开了不扩容；事件标记另一个小环形缓冲；
## - 关掉即 set_process(false)，不再挂逐帧处理；上一段记录保留供回看，重新打开时清空开始新一段；
## - 开着时 10 Hz 轮询关卡破坏队列（有 destruction_idle 的地图才查），自动标「坍塌」「队列排空」。
## 技能等外部代码用 get_tree().call_group(GROUP, "mark", "引爆") 打标记，没开采样时 mark 直接返回。

const GROUP := "map_perf_sampler"
const Mem := preload("res://_tasks/bigmap/map_perf_mem.gd")
const MEM_CAP := 1200           # 内存样本上限（0.5 s 一次，约 10 分钟）
const MEM_US := 500_000         # 内存采样间隔
## 内存曲线的几条序列：wasm 堆（网页，拿不到时为 -1）、静态内存、显存（兼容渲染器为估算）、节点数
const MEM_SERIES := ["wasm", "static", "vram", "nodes"]
const CAP := 18000              # 约 5 分钟 @ 60 帧
const MARK_CAP := 256
const POLL_US := 100_000        # 破坏队列状态轮询间隔
const OVER_A := 66.0            # 规范：Web > 66 ms 算卡顿
const OVER_B := 100.0           # 规范：> 100 ms 红线

var enabled := false
## 累计写入的样本数（单调递增，标记用它定位）
var total := 0
var started_msec := 0
var stopped_msec := 0

var _ms := PackedFloat32Array()
var _head := 0
var _count := 0
var _last_us := 0
var _mark_at := PackedInt64Array()
var _mark_kind := PackedStringArray()
var _mark_head := 0
var _mark_count := 0
var _level: Node
var _world: Node
var _poll_next := 0
var _was_idle := true
var _collapses := 0
# 内存：和帧时同一时间轴（记采样时的帧序号 total），环形复用
var _mem_at := PackedInt64Array()
var _mem_val: Array[PackedFloat32Array] = []
var _mem_head := 0
var _mem_count := 0
var _mem_next := 0
## 最近一次读数、本段起点、本段峰值（键同 MEM_SERIES，另含 js / tex / buf / objects / src 等）
var mem_last: Dictionary = {}
var mem_first: Dictionary = {}
var mem_peak: Dictionary = {}


func setup(level: Node) -> void:
	_level = level


func _ready() -> void:
	# 打开面板不暂停场景树，但保留 ALWAYS，暂停菜单下也能看到真实帧间隔
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ms.resize(CAP)
	_mark_at.resize(MARK_CAP)
	_mark_kind.resize(MARK_CAP)
	_mem_at.resize(MEM_CAP)
	for _i in MEM_SERIES.size():
		var series := PackedFloat32Array()
		series.resize(MEM_CAP)
		_mem_val.append(series)
	add_to_group(GROUP)
	set_process(false)


func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	enabled = on
	if on:
		clear()
		started_msec = Time.get_ticks_msec()
		stopped_msec = 0
		_last_us = 0
		_world = _level.get("world") as Node if is_instance_valid(_level) else null
		if is_instance_valid(_world) and not _world.has_method("destruction_idle"):
			_world = null
		_was_idle = true
		_collapses = _collapse_count()
		_poll_next = 0
	else:
		stopped_msec = Time.get_ticks_msec()
	set_process(on)


func clear() -> void:
	_head = 0
	_count = 0
	total = 0
	_mark_head = 0
	_mark_count = 0
	_mem_head = 0
	_mem_count = 0
	_mem_next = 0
	mem_first = {}
	mem_peak = {}


func sample_count() -> int:
	return _count


## 本进程里出现过的标记种类（静态，跨采样段、跨关卡）：第一次出现的加「·首次」，方便认出首次使用的卡顿
static var _seen_kinds := {}


## 记录事件标记（蓄力、出手、撞楼、引爆、坍塌、队列排空……）
func mark(kind: String) -> void:
	var label := kind
	if not _seen_kinds.has(kind):
		_seen_kinds[kind] = true
		label = kind + "·首次"
	if not enabled:
		return
	_mark_at[_mark_head] = total
	_mark_kind[_mark_head] = label
	_mark_head = (_mark_head + 1) % MARK_CAP
	_mark_count = mini(_mark_count + 1, MARK_CAP)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0:
		_ms[_head] = float(now - _last_us) * 0.001
		_head = (_head + 1) % CAP
		_count = mini(_count + 1, CAP)
		total += 1
	_last_us = now
	if _world != null and now >= _poll_next:
		_poll_next = now + POLL_US
		_poll_world()
	if now >= _mem_next:
		_mem_next = now + MEM_US
		_sample_mem()


## 0.5 s 读一次内存，写进环形缓冲（不扩容），记本段起点和峰值
func _sample_mem() -> void:
	var m := Mem.read()
	mem_last = m
	if mem_first.is_empty():
		mem_first = m.duplicate()
	for key: String in m:
		var v: Variant = m[key]
		if v is float or v is int:
			mem_peak[key] = maxf(float(mem_peak.get(key, -1.0)), float(v))
	_mem_at[_mem_head] = total
	for i in MEM_SERIES.size():
		# 取出、写、回存：打包数组在容器里按值语义处理时也不会写到临时副本上
		var series := _mem_val[i]
		series[_mem_head] = float(m[MEM_SERIES[i]])
		_mem_val[i] = series
	_mem_head = (_mem_head + 1) % MEM_CAP
	_mem_count = mini(_mem_count + 1, MEM_CAP)


func _poll_world() -> void:
	if not is_instance_valid(_world):
		_world = null
		return
	var n := _collapse_count()
	if n > _collapses:
		mark("坍塌")
	_collapses = n
	var idle := bool(_world.call("destruction_idle"))
	if idle and not _was_idle:
		mark("队列排空")
	_was_idle = idle


func _collapse_count() -> int:
	if not is_instance_valid(_world):
		return 0
	var s: Variant = _world.get("stats")
	return int((s as Dictionary).get("collapses", 0)) if s is Dictionary else 0


## 按时间顺序拷出最近 last_n 个样本（last_n <= 0 = 全部）。返回 {ms, first, marks: [[序号, 名称], ...]}
func snapshot(last_n := 0) -> Dictionary:
	var n := _count if last_n <= 0 else mini(last_n, _count)
	var start := (_head - n + CAP) % CAP
	var out := PackedFloat32Array()
	if start + n <= CAP:
		out = _ms.slice(start, start + n)
	else:
		out = _ms.slice(start, CAP)
		out.append_array(_ms.slice(0, n - (CAP - start)))
	var first := total - n
	var marks: Array = []
	for i in _mark_count:
		var j := (_mark_head - _mark_count + i + MARK_CAP) % MARK_CAP
		var at := _mark_at[j]
		if at >= first:
			marks.append([int(at), _mark_kind[j]])
	var mem_at := PackedInt64Array()
	var idx := PackedInt32Array()
	for i in _mem_count:
		var j := (_mem_head - _mem_count + i + MEM_CAP) % MEM_CAP
		if _mem_at[j] >= first:
			mem_at.append(_mem_at[j])
			idx.append(j)
	var mem_vals: Array = []
	for s_i in MEM_SERIES.size():
		var src := _mem_val[s_i]
		var series := PackedFloat32Array()
		series.resize(idx.size())
		for q in idx.size():
			series[q] = src[idx[q]]
		mem_vals.append(series)
	return {"ms": out, "first": first, "marks": marks, "mem_at": mem_at, "mem": mem_vals}


## 帧时统计（排序在副本上做，原生排序；只在图表限频刷新或显式读取时调用）
static func stats_of(ms: PackedFloat32Array) -> Dictionary:
	var n := ms.size()
	if n == 0:
		return {"n": 0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0, "over66": 0, "over100": 0, "sec": 0.0}
	var sorted := ms.duplicate()
	sorted.sort()
	var sum := 0.0
	var over_a := 0
	var over_b := 0
	# 超线帧数从排好序的尾部往前数，避免整段再扫一遍
	var i := n - 1
	while i >= 0 and sorted[i] > OVER_A:
		if sorted[i] > OVER_B:
			over_b += 1
		over_a += 1
		i -= 1
	for v: float in ms:
		sum += v
	return {"n": n, "p50": _pct(sorted, 0.50), "p95": _pct(sorted, 0.95), "p99": _pct(sorted, 0.99),
			"max": sorted[n - 1], "over66": over_a, "over100": over_b, "sec": sum * 0.001}


static func _pct(sorted: PackedFloat32Array, q: float) -> float:
	return sorted[clampi(int(ceil(q * float(sorted.size()))) - 1, 0, sorted.size() - 1)]


## 一行文字读数，夹具和面板共用
static func describe(s: Dictionary) -> String:
	if int(s["n"]) == 0:
		return "无样本"
	return "样本 %d · %.1f s · p50 %.1f · p95 %.1f · p99 %.1f · 最长 %.1f ms · >66 ms %d 帧 · >100 ms %d 帧" % [
		int(s["n"]), float(s["sec"]), float(s["p50"]), float(s["p95"]), float(s["p99"]), float(s["max"]),
		int(s["over66"]), int(s["over100"])]
