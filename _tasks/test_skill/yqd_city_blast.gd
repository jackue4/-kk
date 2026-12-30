extends Node
## 【测试】元气弹 · 涩谷适配的破坏提交器（PF-58，仅 _tasks，不进导出包）。
## - 涩谷的城市破坏入口（关卡 dx_city_blast → DK）单次半径钳在 0.8～18 m（普通小爆破口径）。元气弹的终点大爆炸半径可到上百米，
##   这里把大球拆成相互重叠的 SUB_R 子爆点，只保留碰到可拆楼（或贴地、要打道具）的点，按离爆心由近到远分帧提交，
##   每帧最多 SUBMIT_PER_FRAME 个。旧体素事件入口已移除，统一通过关卡提交，避免面板误报旧指标。
## - 穿楼扫掠：每段飞行路径按 SUB_R 间距取点，只在碰到可拆楼时提交，相邻命中合并在同一段；按飞行顺序记楼号。
## - 记录实际半径、子爆点数、候选楼、截断楼、坍塌数增量、队列排空耗时，供夹具与面板读。
## 子爆点规划本身是分帧的（PLAN_US），单帧不做整球扫描。

const SUB_R := 16.0              # 子爆点半径（< city_world 的 18 m 钳制）
const SPACING_K := 1.25          # 子爆点网格间距 = SUB_R × 1.25（相邻子球互相重叠，不留缝）
const PLAN_US := 1500            # 每帧规划预算（μs）
const SUBMIT_PER_FRAME := 6      # 每帧最多提交的子爆点
const MAX_SUBS := 400            # 单次爆炸子爆点上限，超出时按离爆心远近截断并记 capped
const LOUD_SUBS := 6             # 最靠近爆心的几个子爆点保留碎块 / 尘表现，其余 quiet
const HISTORY := 16
const GROUP := "map_perf_sampler"

## 最近一次施放的读数（同一个字典会被持续更新）
var report: Dictionary = {}
## 最近几次施放的读数
var history: Array[Dictionary] = []

var _level: Node
var _world: Node
var _data: Object
var _base := PackedFloat32Array()   # 楼底（烘焙数据，只读，进场后不变）
var _top := PackedFloat32Array()
var _jobs: Array[Dictionary] = []   # 待规划 / 提交的终点爆炸
var _job: Dictionary = {}
var _seen_path := {}                # 本次施放已命中过的楼号（扫掠按飞行顺序记）
var _draining := false
var _drain_from := 0
var _path_last := Vector3.INF       # 上一段扫掠的终点：下一段从它接着走，不在段接缝处重复提交
var _hud: Label                     # 屏幕上方的施放读数（只在爆炸 / 排空时改字，不逐帧刷新）
var _hud_hide_at := 0


## 关卡下取同一个提交器（没有就建）
static func ensure(level: Node) -> Node:
	var node := level.get_node_or_null("YqdCityBlast")
	if node == null:
		node = (load("res://_tasks/test_skill/yqd_city_blast.gd") as GDScript).new()
		node.name = "YqdCityBlast"
		node.set("_level", level)
		level.add_child(node)
	return node


func _ready() -> void:
	_world = _level.get("world") as Node
	_data = _world.get("d") if is_instance_valid(_world) else null
	if _data != null:
		_base = _data.get("b_base")
		_top = _data.get("b_top")
	set_process(false)


## 城市破坏入口：关卡的 dx_city_blast（道具反应 + DK，单次半径钳在 0.8～18 m）。
## 2026-12-12 删涩谷老体素破坏：原来走的 city_world.blast（PF-53 统一分帧队列）和体积破坏接口随老系统删掉。
## 关卡没有这个方法时退回 Destruct.blast（城市分支，半径会被钳到 8 m，读数里记 fallback）
func _submit(p: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> void:
	if is_instance_valid(_level) and _level.has_method("dx_city_blast"):
		_level.call("dx_city_blast", p, r, power, dir, {"quiet": bool(opts.get("quiet", false))})
	else:
		report["fallback"] = true
		(load("res://scripts/destruct.gd") as GDScript).call("blast", p, r, power, dir, {"quiet": bool(opts.get("quiet", false))})


## 楼的截断高表；关卡没有就当全都完好（只影响读数，不影响破坏）
func _cuts() -> PackedFloat32Array:
	var v: Variant = _world.get("cut") if is_instance_valid(_world) else null
	return v if v is PackedFloat32Array else PackedFloat32Array()


func _idle_world() -> bool:
	# 2026-12-12：破坏排空 = DK 积压清完、没有在塌的楼（老体素系统的 destruction_idle 随老系统删掉）
	if not is_instance_valid(_level) or _level.get("dk") == null:
		return true
	# 只读取排空条件，避免在采样中首次载入整套压测依赖。
	return bool((load("res://_tasks/perf/pf117b_idle.gd") as GDScript).call("idle", _level))


## 一行读数：实际半径、子爆点、沿途 / 末端破坏次数、受损楼号
func summary(rep: Dictionary) -> String:
	var mode: String = {"target": "沿途破坏·目标点爆炸", "pierce": "穿楼·射程终点爆炸"}.get(str(rep.get("mode", "")), "碰撞引爆")
	var text := "元气弹·涩谷 %s｜末端半径 %.0f m（%d 个 %.0f m 子爆点%s）｜沿途破坏 %d 次，穿楼 %s" % [
		mode, float(rep.get("end_radius", 0.0)), int(rep.get("end_subs", 0)), SUB_R,
		"，已截断到上限" if bool(rep.get("end_subs_capped", false)) else "",
		int(rep.get("path_blasts", 0)), _ids(rep.get("path_bids", []))]
	text += "\n末端波及楼 %s" % _ids(rep.get("end_candidates", []))
	if float(rep.get("queue_drain_ms", -1.0)) >= 0.0:
		text += "｜截断 %s，新坍塌 %d｜破坏队列排空 %.1f s" % [
				_ids(rep.get("truncated", [])), int(rep.get("collapses", 0)), float(rep["queue_drain_ms"]) / 1000.0]
	else:
		text += "｜破坏队列处理中…"
	if bool(rep.get("fallback", false)):
		text += "｜注意：城市破坏队列入口缺失，已退回 Destruct.blast（半径钳 8 m）"
	return text


static func _ids(list: Variant) -> String:
	var a: Array = list if list is Array else []
	if a.is_empty():
		return "无"
	var parts := PackedStringArray()
	for v: Variant in a.slice(0, 16):
		parts.append("#%d" % int(v))
	return ",".join(parts) + ("…共 %d 栋" % a.size() if a.size() > 16 else "")


func _show(text: String, seconds: float) -> void:
	if _hud == null:
		var layer := CanvasLayer.new()
		layer.layer = 22
		add_child(layer)
		_hud = Label.new()
		_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hud.add_theme_font_size_override("font_size", 15)
		_hud.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0))
		_hud.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06))
		_hud.add_theme_constant_override("outline_size", 5)
		var font: Variant = _level.get("font")
		if font is Font:
			_hud.add_theme_font_override("font", font as Font)
		layer.add_child(_hud)
		_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_hud.offset_top = 56.0
	_hud.text = text
	_hud.show()
	_hud_hide_at = Time.get_ticks_msec() + int(seconds * 1000.0)
	set_process(true)


## 新的一次施放：开一份新读数
func begin_cast(params: Dictionary) -> Dictionary:
	# 直接启动夹具省略参数时，报告应与能量球默认的撞击引爆一致。
	report = {"mode": str(params.get("detonate", "impact")), "path_bids": [], "path_points": 0,
			"path_blasts": 0, "end_radius": 0.0, "end_sub_r": SUB_R, "end_subs": 0, "end_subs_capped": false,
			"end_candidates": [], "truncated": [],
			"collapses": 0, "queue_drain_ms": -1.0, "submit_frames": 0, "plan_frames": 0, "plan_ms_max": 0.0,
			"ground_changed": "未实现（地面爆破待方案评审，见 docs/性能优化/涩谷地面爆破方案.md）",
			"_collapses_before": _collapse_count(), "_cut_before": {}, "_t0": Time.get_ticks_msec()}
	_seen_path.clear()
	_path_last = Vector3.INF
	report["render_before"] = render_line()
	history.append(report)
	if history.size() > HISTORY:
		history.pop_front()
	return report


## 穿楼扫掠：a→b 这一段，半径 rr（钳到 SUB_R）。返回本段提交了几个点
func path(a: Vector3, b: Vector3, rr: float, power: float, dir: Vector3) -> int:
	if _data == null:
		return 0
	var r := clampf(rr, 0.8, SUB_R)
	var length := a.distance_to(b)
	var n := maxi(1, ceili(length / (r * 1.2)))
	var sent := 0
	var from_i := 1 if a.distance_to(_path_last) < 0.01 else 0
	_path_last = b
	for i in range(from_i, n + 1):
		var p := a.lerp(b, float(i) / float(n))
		var hits := _core_bids_near(p, r)
		report["path_points"] = int(report.get("path_points", 0)) + 1
		if hits.is_empty():
			continue
		var fresh := false
		for bid: int in hits:
			if not _seen_path.has(bid):
				_seen_path[bid] = true
				(report["path_bids"] as Array).append(bid)
				_remember_cut(bid)
				fresh = true
		# 新进一栋楼的第一下带当帧反馈（尘、碎块、震屏），之后同一段里的点安静提交，避免碎块翻倍
		_submit(p, r, power, dir, {"props": true, "quiet": not fresh, "feedback": fresh})
		sent += 1
		if fresh:
			get_tree().call_group(GROUP, "mark", "撞楼")
	report["path_blasts"] = int(report.get("path_blasts", 0)) + sent
	if sent > 0:
		if not report.has("_t_hit"):
			report["_t_hit"] = Time.get_ticks_msec()
		_watch_drain()
	return sent


## 能量球取消会调用此入口。现行子爆点独立提交，无需结束体积事件，也不能撤销已提交的撞击。
func cancel_cast() -> void:
	pass


## 终点大爆炸：只入队，规划与提交分帧做
func explode(at: Vector3, radius: float, power: float, dir: Vector3) -> void:
	report["end_radius"] = radius
	report["end_at"] = at
	if not report.has("_t_hit"):
		report["_t_hit"] = Time.get_ticks_msec()
	_show(summary(report), 30.0)
	var s := SUB_R * SPACING_K
	var n := ceili(radius / s)
	_jobs.append({"at": at, "r": radius, "power": power, "dir": dir, "step": s, "n": n, "i": 0,
			"total": (2 * n + 1) * (2 * n + 1) * (2 * n + 1), "subs": [], "sent": 0, "report": report})
	set_process(true)


func _process(_dt: float) -> void:
	if _job.is_empty() and not _jobs.is_empty():
		_job = _jobs.pop_front()
	if not _job.is_empty():
		if int(_job["i"]) < int(_job["total"]):
			_plan_step(_job)
		else:
			_submit_step(_job)
	if _draining:
		_check_drain()
	var hud_wait := _hud != null and _hud.visible
	if hud_wait and Time.get_ticks_msec() >= _hud_hide_at:
		_hud.hide()
		hud_wait = false
	if _job.is_empty() and _jobs.is_empty() and not _draining and not hud_wait:
		set_process(false)


## 按网格扫子爆点，单帧 PLAN_US 预算，扫完按离爆心远近排序
func _plan_step(job: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	var deadline := started + PLAN_US
	var at: Vector3 = job["at"]
	var r := float(job["r"])
	var s := float(job["step"])
	var n := int(job["n"])
	var side := 2 * n + 1
	var rep: Dictionary = job["report"]
	var subs: Array = job["subs"]
	var i := int(job["i"])
	var total := int(job["total"])
	while i < total and Time.get_ticks_usec() < deadline:
		var ix := i % side - n
		var iz := (i / side) % side - n
		var iy := i / (side * side) - n
		i += 1
		var off := Vector3(ix, iy, iz) * s
		if off.length() > r:
			continue
		var p := at + off
		var ground := float(_data.call("height", p.x, p.z))
		if p.y < ground - SUB_R * 0.5:
			continue      # 埋在地下的子球（地面不可挖，等地面方案）
		var bids := _core_bids_near(p, SUB_R)
		var near_ground := p.y - ground < SUB_R
		if bids.is_empty() and not near_ground:
			continue
		for bid: int in bids:
			if not (rep["end_candidates"] as Array).has(bid):
				(rep["end_candidates"] as Array).append(bid)
				_remember_cut(bid)
		subs.append([off.length(), p, not bids.is_empty()])
	job["i"] = i
	rep["plan_frames"] = int(rep["plan_frames"]) + 1
	rep["plan_ms_max"] = maxf(float(rep["plan_ms_max"]), float(Time.get_ticks_usec() - started) / 1000.0)
	if i >= total:
		subs.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		if subs.size() > MAX_SUBS:
			subs.resize(MAX_SUBS)
			rep["end_subs_capped"] = true
		rep["end_subs"] = subs.size()


func _submit_step(job: Dictionary) -> void:
	var subs: Array = job["subs"]
	var sent := int(job["sent"])
	var rep: Dictionary = job["report"]
	var stop := mini(sent + SUBMIT_PER_FRAME, subs.size())
	while sent < stop:
		var e: Array = subs[sent]
		var loud := sent < LOUD_SUBS
		if bool(e[2]):
			_submit(e[1], SUB_R, float(job["power"]), job["dir"], {"props": true, "quiet": not loud})
		else:
			# 贴地但没碰到楼：只打街面道具（灯杆、车、树），不进楼体扫描
			_submit(e[1], SUB_R, float(job["power"]), job["dir"], {"props": true, "props_only": true, "quiet": true})
		sent += 1
	job["sent"] = sent
	rep["submit_frames"] = int(rep["submit_frames"]) + 1
	if sent >= subs.size():
		_job = {}
		_watch_drain()


## 现行城市不再提供体素网格统计，仍保留夹具需要的引擎和内存读数。
func render_line() -> String:
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var fps := Engine.get_frames_per_second()
	var tier := (load("res://_tasks/bigmap/map_tier.gd") as GDScript).call("label", get_tree()) as String
	var mem_script := load("res://_tasks/bigmap/map_perf_mem.gd") as GDScript
	var mem := " · " + str(mem_script.call("line", mem_script.call("read")))
	return "%s · 绘制调用 %d · FPS %d%s" % [tier, dc, fps, mem]


func _watch_drain() -> void:
	if not _draining:
		_draining = true
		_drain_from = int(report.get("_t_hit", Time.get_ticks_msec()))
	set_process(true)


func _check_drain() -> void:
	if not _job.is_empty() or not _jobs.is_empty():
		return
	if not _idle_world():
		return
	_draining = false
	# 从本次施放第一次提交破坏（撞楼或引爆）算起，到城市破坏队列全部做完
	report["queue_drain_ms"] = float(Time.get_ticks_msec() - int(report.get("_t_hit", _drain_from)))
	_finalize(report)


## 队列排空后对比楼表：截断高变了的楼、坍塌次数增量
func _finalize(rep: Dictionary) -> void:
	var cut := _cuts()
	var before: Dictionary = rep["_cut_before"]
	var truncated: Array[int] = []
	for bid: int in before:
		if bid < cut.size() and cut[bid] < float(before[bid]) - 0.01:
			truncated.append(bid)
	rep["truncated"] = truncated
	rep["collapses"] = _collapse_count() - int(rep["_collapses_before"])
	var line := summary(rep)
	print("[yqd-city] ", line.replace("\n", " | "))
	if is_same(rep, report):
		_show(line, 12.0)


func _remember_cut(bid: int) -> void:
	var before: Dictionary = report.get("_cut_before", {})
	if before.has(bid):
		return
	var cut := _cuts()
	before[bid] = cut[bid] if bid < cut.size() else 1.0e9


## p 周围（半径 r 的球）碰得到的可拆楼号：中心 + 8 个水平采样点查 bid，再看高度区间
func _core_bids_near(p: Vector3, r: float) -> Array[int]:
	var out: Array[int] = []
	var cut := _cuts()
	var k := r * 0.7
	for o: Vector2 in [Vector2.ZERO, Vector2(k, 0), Vector2(-k, 0), Vector2(0, k), Vector2(0, -k),
			Vector2(k, k) * 0.7, Vector2(-k, k) * 0.7, Vector2(k, -k) * 0.7, Vector2(-k, -k) * 0.7]:
		var b := int(_data.call("bid_at", p.x + o.x, p.z + o.y))
		if b == 0 or out.has(b) or not bool(_data.call("is_core", b)):
			continue
		var cut_b := cut[b] if b < cut.size() else 1.0e9
		if b < _base.size() and p.y + r > _base[b] and p.y - r < minf(_top[b], cut_b):
			out.append(b)
	return out


func _collapse_count() -> int:
	# 2026-12-12：坍塌数读 DK 的统计（老体素系统的 city_world.stats 随老系统删掉）
	var dk: Variant = _level.get("dk") if is_instance_valid(_level) else null
	if dk == null:
		return 0
	var s: Variant = (dk as Node).get("stats")
	return int((s as Dictionary).get("collapses", 0)) if s is Dictionary else 0


## 给夹具：所有提交都已排空
func idle() -> bool:
	return _job.is_empty() and _jobs.is_empty() and not _draining
