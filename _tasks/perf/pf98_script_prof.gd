extends Node
## PF-98 每帧脚本耗时排行（网页 / 手机实测用；自检代码只放 _tasks/，正式包的导出预设排除 _tasks/）。
## 用法：游戏参数加 `--pf98-prof`（main._ready 用 load() 挂上本节点）；可选 `--pf98-win=5`（每段秒数，默认 5）。
## 做法（同 _tasks/perf/pf52d_frame_cost.gd 的「脚本接管」）：把所有开着 _process / _physics_process 的脚本节点的处理关掉，
## 由本节点在每帧最前面按原优先级顺序逐个调用、逐个计时；每 RESCAN_FRAMES 帧重扫一次，新出现的节点也接管。
## 每段结束打印一行 PF98 WIN（场景、帧数、平均帧间隔、脚本合计、引擎各段）和前 15 名 PF98 TOP（平均 / p95 µs、节点数）。
## 浏览器控制台、PF-80 页面钩子都能收到这些 print；android_probe.py 会存进 console。
## 注意：接管会把回调挪到帧首、顺序整体不变；量的是开销，不用于判画面 / 手感。
## 局限：接管期间游戏自己 set_process(false) 的节点看不出来，会被照调（主城那棵已单独跳过；其它这种情况会多算）。

const RESCAN_FRAMES := 30

# 房间路线只在每个稳定机位接管一次，重扫整树会污染待定位的长帧。跨机位不共享名单或计数。
var route_mode := false
var _worst := {}
var _hook_us := 0

var _win := 5.0
var _hook_first: _Hook
var _taken_proc: Array[Node] = []
var _taken_phys: Array[Node] = []
var _cost := {}          # 用引用数组逐帧追加，避免字典中的紧凑数组每次写入都复制历史帧。
var _nodes := {}         # 脚本键 → {instance_id: true}
var _frame_cost := {}
var _frames := 0
var _rescan_in := 0
var _t_win := 0.0
var _last_us := 0
var _gaps := PackedFloat64Array()
var _proc_ms := PackedFloat64Array()
var _phys_ms := PackedFloat64Array()
var _rcpu_ms := PackedFloat64Array()
var _draws := PackedFloat64Array()
var _vp_rid: RID


class _Hook extends Node:
	var on_proc: Callable
	var on_phys: Callable

	func _process(dt: float) -> void:
		on_proc.call(dt)

	func _physics_process(dt: float) -> void:
		on_phys.call(dt)


func _ready() -> void:
	name = "PF98Prof"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf98-win="):
			_win = clampf(float(a.get_slice("=", 1)), 1.0, 60.0)
	_hook_first = _Hook.new()
	_hook_first.name = "PF98First"
	_hook_first.process_priority = -1_000_000
	_hook_first.process_physics_priority = -1_000_000
	_hook_first.on_proc = func(dt: float) -> void: _run(dt, false)
	_hook_first.on_phys = func(dt: float) -> void: _run(dt, true)
	add_child(_hook_first)
	if route_mode:
		_scan()
		return
	_vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	print("[PF98] 每帧脚本耗时排行已开，每 %.0f 秒一段" % _win)


func _run(dt: float, phys: bool) -> void:
	var started := Time.get_ticks_usec() if route_mode else 0
	if not phys and not route_mode:
		var now := Time.get_ticks_usec()
		if _last_us > 0:
			_gaps.append(float(now - _last_us) * 0.001)
		_last_us = now
		_proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		_phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		_rcpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid) + RenderingServer.get_frame_setup_time_cpu())
		_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_rescan_in -= 1
		if _rescan_in <= 0:
			_rescan_in = RESCAN_FRAMES
			_scan()
		_flush()
		_t_win += dt
		if _t_win >= _win:
			_report()
			_t_win = 0.0
	var list := _taken_phys if phys else _taken_proc
	var method := &"_physics_process" if phys else &"_process"
	# 已知缺陷的补丁：接管后游戏自己再 set_process(false) 看不出来（主城进关卡时 hub_hall.set_active(false) 会关处理），
	# 不处理的话主城脚本会在关卡里被本探针照调。主城关着（hub.active == false）时跳过主城那棵子树
	var hub: Node = null
	var m := get_tree().current_scene
	if m != null and m.get("hub") != null and not bool((m.get("hub") as Node).get("active")):
		hub = m.get("hub")
	for n: Node in list:
		if not is_instance_valid(n) or not n.is_inside_tree() or not n.can_process() or n.is_queued_for_deletion():
			continue
		if hub != null and (n == hub or hub.is_ancestor_of(n)):
			continue
		if phys:
			if n.is_physics_processing():
				n.set_physics_process(false)
		elif n.is_processing():
			n.set_process(false)
		# 回调本身可能立即销毁节点，先保存编号，计时后不再从失效对象读取。
		var id := n.get_instance_id()
		var key := _key(n)
		var t0 := Time.get_ticks_usec()
		n.call(method, dt)
		var us := Time.get_ticks_usec() - t0
		_frame_cost[key] = int(_frame_cost.get(key, 0)) + us
		if not _nodes.has(key):
			_nodes[key] = {}
		(_nodes[key] as Dictionary)[id] = true
		# 手动回调可能重新打开同一处理开关，避免本帧随后又被引擎调一次。
		if route_mode and is_instance_valid(n):
			if phys and n.is_physics_processing():
				n.set_physics_process(false)
			elif not phys and n.is_processing():
				n.set_process(false)
	if route_mode:
		_hook_us += Time.get_ticks_usec() - started


func _key(n: Node) -> String:
	var s := n.get_script() as Script
	if s == null:
		return n.get_class()
	var path := s.resource_path
	if path.is_empty():
		var host := "?"
		if n.get_parent() != null and n.get_parent().get_script() != null:
			host = (n.get_parent().get_script() as Script).resource_path.get_file()
		return "%s::<内部类 %s>" % [host, String(n.name).rstrip("0123456789@")]
	return path.trim_prefix("res://scripts/")


func _scan() -> void:
	var order: Array[Node] = []
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		# 路线自身负责在帧末收样，若被接管会在脚本跑完前结算，还可能在回调中释放本探针。
		if route_mode and n == get_parent():
			continue
		var kids := n.get_children()
		for i in range(kids.size() - 1, -1, -1):
			stack.append(kids[i])
		if n == self or n == _hook_first or n.get_script() == null:
			continue
		order.append(n)
	for n: Node in order:
		if n.is_processing() and n.has_method(&"_process") and not _taken_proc.has(n):
			n.set_process(false)
			_taken_proc.append(n)
		if n.is_physics_processing() and n.has_method(&"_physics_process") and not _taken_phys.has(n):
			n.set_physics_process(false)
			_taken_phys.append(n)
	var idx := {}
	for i in order.size():
		idx[order[i]] = i
	_taken_proc = _alive(_taken_proc)
	_taken_phys = _alive(_taken_phys)
	_taken_proc.sort_custom(func(a: Node, b: Node) -> bool:
		return a.process_priority < b.process_priority if a.process_priority != b.process_priority else int(idx.get(a, 0)) < int(idx.get(b, 0)))
	_taken_phys.sort_custom(func(a: Node, b: Node) -> bool:
		return a.process_physics_priority < b.process_physics_priority if a.process_physics_priority != b.process_physics_priority \
				else int(idx.get(a, 0)) < int(idx.get(b, 0)))


static func _alive(a: Array[Node]) -> Array[Node]:
	var out: Array[Node] = []
	for n: Node in a:
		if is_instance_valid(n) and n.is_inside_tree():
			out.append(n)
	return out


func _flush() -> void:
	if not route_mode and _frame_cost.is_empty() and _frames == 0:
		return
	_frames += 1
	for key: String in _frame_cost:
		if not _cost.has(key):
			# 中途才出现：前面的帧按 0 补齐
			var arr := []
			arr.resize(_frames - 1)
			arr.fill(0.0)
			_cost[key] = arr
	for key: String in _cost:
		(_cost[key] as Array).append(float(_frame_cost.get(key, 0)))
	_frame_cost.clear()


# 和路线自身的帧末时钟对齐。首个空转帧隔开建表工作，物理多步累加到下一次画面回调。
func route_frame(gap_ms: float, end_us: int, recording: bool) -> void:
	if not recording:
		_frame_cost.clear()
		_nodes.clear()
	elif gap_ms > float(_worst.get("gap_ms", -1.0)):
		var total := 0
		var best := 0
		var key := ""
		for k: String in _frame_cost:
			var us := int(_frame_cost[k])
			total += us
			if us > best:
				best = us
				key = k
		_worst = {"index": _frames, "gap_ms": gap_ms, "end_us": end_us, "hook_us": _hook_us,
				"scripts_us": total, "script": key, "script_us": best}
	if recording:
		_flush()
	_hook_us = 0


func route_report() -> Dictionary:
	# 计时结束后再排序，完整结果随机位回传，绕开浏览器日志的行长限制。
	var rows := []
	var total := 0.0
	for key: String in _cost:
		var a := PackedFloat64Array(_cost[key])
		var mean := _avg(a)
		total += mean
		a.sort()
		rows.append([key, snappedf(mean, 0.1), _q(a, 0.95), a[-1], (_nodes[key] as Dictionary).size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	return {"n": _frames, "mean_scripts_us": snappedf(total, 0.1), "worst": _worst,
			"fields": ["script", "mean_us", "p95_us", "max_us", "nodes"], "top": rows.slice(0, 15)}


func _exit_tree() -> void:
	# 只恢复接管时开启的两类回调，切图前销毁探针；提前退场也经过同一清理。
	if not route_mode:
		return
	for n: Node in _taken_proc:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.set_process(true)
	for n: Node in _taken_phys:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.set_physics_process(true)


func _report() -> void:
	if _frames <= 0:
		return
	var rows: Array = []
	var total := 0.0
	for key: String in _cost:
		var arr := PackedFloat64Array(_cost[key])
		var sum := 0.0
		for v: float in arr:
			sum += v
		arr.sort()
		var avg := sum / float(_frames)
		total += avg
		rows.append([key, avg, _q(arr, 0.95), (_nodes.get(key, {}) as Dictionary).size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	var m := get_tree().current_scene
	var scene := "?"
	if m != null:
		var lv: Variant = m.get("level")
		if lv != null and is_instance_valid(lv):
			scene = String((lv as Node).name)
			var dir := (lv as Node).get_node_or_null("CityBoss")
			if dir != null and int(dir.get("state")) == 2:
				scene += "+boss"
		elif m.get("hub") != null:
			scene = "hub"
	var g := _gaps.duplicate()
	g.sort()
	print("PF98 WIN scene=%s frames=%d gap_avg=%.1fms gap_p50=%.1fms fps=%.1f scripts=%.2fms proc=%.2fms phys=%.2fms render_cpu=%.2fms draws=%.0f taken=%d/%d" % [
		scene, _frames, _avg(_gaps), _q(g, 0.5), 1000.0 / maxf(_avg(_gaps), 0.001), total * 0.001,
		_avg(_proc_ms), _avg(_phys_ms), _avg(_rcpu_ms), _avg(_draws), _taken_proc.size(), _taken_phys.size()])
	var line := PackedStringArray()
	for r: Array in rows.slice(0, 15):
		line.append("%s=%.0f/%.0f/%d" % [r[0], r[1], r[2], r[3]])
	print("PF98 TOP " + " ; ".join(line))
	_cost.clear()
	_nodes.clear()
	_frames = 0
	_gaps.clear()
	_proc_ms.clear()
	_phys_ms.clear()
	_rcpu_ms.clear()
	_draws.clear()


static func _q(a: PackedFloat64Array, f: float) -> float:
	if a.is_empty():
		return 0.0
	return a[clampi(int(f * float(a.size() - 1)), 0, a.size() - 1)]


static func _avg(a: PackedFloat64Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v: float in a:
		s += v
	return s / float(a.size())
