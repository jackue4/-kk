extends Node
## PF-127 只在一次性测试副本代替 _tasks/sim_test/map_route.gd，复用现成的学院入口与本机回报。
## 真实飞行有主动慢动作，必须取单调时钟的整帧间隔，不能拿缩放过的游戏步长归因。
const Profile := preload("res://scripts/raid_profile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Impact := preload("res://scripts/flight/fl_impact.gd")
const SOUNDS := ["fly_charge", "fly_takeoff", "brk_debris"]
const PHASE := ["idle", "crouch", "blast", "rise", "fly", "other"]

var m: Node
var arg := ""
var _p: Player
var _web := OS.has_feature("web")
var _record := false
var _processed := 0
var _drawn := 0
var _phase := 0
var _blast_seen := false
var _start := 0
var _fault := ""
var _web_stat: JavaScriptObject


func _ready() -> void:
	# 场景帧信号发生在各节点更新之前，最后再看一次实际角色状态才能对齐触发帧。
	process_priority = 10000
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _allowed() -> bool:
	var args := OS.get_cmdline_user_args()
	if arg != "pf127" or not args.has("--pf127-local") or not args.has("--max-lv") \
			or not args.has("--quality=none") or args.has("--keep-profile") or DisplayServer.get_name() == "headless":
		return false
	if _web:
		# 网页由本机试玩服给临时座位。没有回环地址、路线页与配套采集钩子就不发输入。
		return bool(m.get("_server_room")) and Profile.is_remote() and bool(JavaScriptBridge.eval(
			"location.hostname==='127.0.0.1' && location.pathname==='/route_probe.html' && " +
			"/^r[0-9]+g[0-9]+$/.test(new URLSearchParams(location.search).get('seat')) && " +
			"typeof window.__pfRoutePost==='function' && typeof window.__mem_snap==='function'", true))
	# 桌面仅编辑器测试档，拒绝联机、正式账号和其它自检档。
	return OS.has_feature("editor") and not bool(m.get("_server_room")) and Profile.test_mode() \
			and args.has("--profile-tag=pf127") and args.has("--web-tier") \
			and Profile._path() == Profile.TEST_PATH.replace(".json", "_pf127.json")


func _academy() -> bool:
	var h := m.get("hub") as Node3D
	var ui := m.get("level_ui") as Node
	if not is_instance_valid(h) or h.get_script().resource_path != "res://scripts/academy/ac_hall.gd" \
			or not h.is_visible_in_tree() or not is_instance_valid(ui) or bool(m.get("_switching")) \
			or m.get("level") != null or get_tree().paused:
		return false
	var fade := ui.get("_fade") as ColorRect
	return fade != null and fade.color.a < 0.02 and is_instance_valid(_p) and _p.can_process() \
			and not _p.room_forced and (not _web or (bool(m.get("_room_navigation")) and str(m.get("_room_state")) == "ready"))


func _grounded() -> bool:
	return _academy() and _p.st == Player.St.GROUND and _p.is_on_floor() \
			and _p.flight != null and _p.flight.imp != null and int(_p.flight.imp.stat["takeoffs"]) == 0


func _process(_dt: float) -> void:
	if not _record or not is_instance_valid(_p):
		return
	_processed = Time.get_ticks_usec()
	_phase = 5
	if _p.st == Player.St.GROUND:
		_phase = 0
	elif _p.st == Player.St.TAKEOFF:
		if _p.flight.imp.ph == Impact.Ph.CROUCH:
			_phase = 1
		elif _p.flight.imp.ph == Impact.Ph.RISE:
			_phase = 3
	elif _p.st == Player.St.FLY:
		_phase = 4
	# 蹬地由计数器确认，避免低帧同一帧越过阶段时误报。
	if not _blast_seen and int(_p.flight.imp.stat["takeoffs"]) == 1:
		_blast_seen = true
		_phase = 2


func _after_draw() -> void:
	if _record:
		_drawn = Time.get_ticks_usec()


func _bank() -> int:
	var mask := 0
	for i in SOUNDS.size():
		if Sfx._bank.get(SOUNDS[i]) != null:
			mask |= 1 << i
	return mask


func _press() -> void:
	# 交给窗口分发，保留输入门和角色自己的权限、耗蓝、状态转换。拒绝时绝不直接改状态补一遍。
	var event := InputEventAction.new()
	event.action = &"fly"
	event.pressed = true
	get_viewport().push_input(event)
	var up := InputEventAction.new()
	up.action = &"fly"
	get_viewport().push_input(up)


func _now_ms(us: int) -> float:
	return snappedf(float(us) * 0.001, 0.01)


func _sample(flight: bool) -> Dictionary:
	var trace: Array = []
	var ft := PackedFloat64Array()
	var slow := 0
	var pre := _bank()
	var input_ms := 0.0
	var counts := {}
	var base_y := _p.global_position.y
	var top_y := base_y
	var worst := -1
	# 先取基准再从下一帧开窗，避免把启动日志和上段序列化混入第一帧。
	await get_tree().process_frame
	if _web:
		_web_stat.reset()
	if not _grounded():
		_fault = "开窗时未站稳或不是首次起飞"
		return {}
	var first := Time.get_ticks_usec()
	var begin := first
	_record = true
	while true:
		_processed = 0
		_drawn = 0
		if flight and trace.is_empty():
			var sent := Time.get_ticks_usec()
			_press()
			input_ms = _now_ms(Time.get_ticks_usec() - sent)
		await get_tree().process_frame
		var end := Time.get_ticks_usec()
		_record = false
		if not _academy() or _processed < begin or _drawn < _processed or _drawn > end:
			_fault = "学院、输入门或绘制时间戳失效"
			break
		var ms := _now_ms(end - begin)
		ft.append(ms)
		if worst < 0 or ms > ft[worst]:
			worst = trace.size()
		if ms > 33.33:
			slow += 1
		var key: String = PHASE[_phase]
		counts[key] = int(counts.get(key, 0)) + 1
		top_y = maxf(top_y, _p.global_position.y)
		# 后两段分别含绘制提交和下一帧到来前的其它工作，不能解释为纯 GPU 等待。
		var gl := int(_web_stat.sample()) if _web else 0
		if gl < 0:
			_fault = "页面不可见或图形上下文丢失"
			break
		trace.append([ms, _phase, _now_ms(_processed - begin), _now_ms(_drawn - _processed),
				_now_ms(end - _drawn), snappedf(Engine.time_scale, 0.001), _bank(),
				int(gl / 100000.0), gl % 100000,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				get_tree().get_node_count()])
		if not flight and not _grounded():
			_fault = "静止对照受干扰"
			break
		if end - first >= (2000000 if flight else 1200000):
			break
		begin = end
		_record = true
	if not _fault.is_empty() or trace.is_empty():
		return {}
	if flight and (not counts.has("crouch") or not counts.has("blast") or not counts.has("fly")
			or int(_p.flight.imp.stat["takeoffs"]) != 1 or top_y - base_y < 0.5 or _p.st != Player.St.FLY):
		_fault = "未完整经历首次地面蓄力、蹬地、上升与平飞"
	ft.sort()
	var n := ft.size()
	var elapsed := _now_ms(Time.get_ticks_usec() - first)
	return {"frames": {"n": n, "fps": snappedf(n * 1000.0 / elapsed, 0.1), "p50": ft[ceili(n * 0.50) - 1],
			"p95": ft[ceili(n * 0.95) - 1], "max": ft[n - 1], "over33": slow},
			"phase_counts": counts, "worst": worst, "worst_phase": PHASE[trace[worst][1]],
			"input_ms": input_ms, "bank_before": pre, "bank_after": _bank(), "rise_m": snappedf(top_y - base_y, 0.01),
			"trace": trace}


func _run() -> void:
	_start = Time.get_ticks_usec()
	if not _allowed():
		_finish("仅限隔离的桌面自检档或回环试玩服窗口")
		return
	if _web:
		# 复用原路线钩子，每帧只跨桥传一个数字。累计链接等待在状态查询时才入账。
		JavaScriptBridge.eval("""window.__pf127stat={reset(){this.prev=JSON.parse(window.__mem_snap())},
			sample(){const p=this.prev,n=JSON.parse(window.__mem_snap());this.prev=n;
			if(n.lost||n.vis!=='visible')return -1;
			return (n.links-p.links)*100000+n.link_ms-p.link_ms}}""", true)
		_web_stat = JavaScriptBridge.get_interface("__pf127stat")
	RenderingServer.frame_post_draw.connect(_after_draw)
	var stable := 0
	while stable < 32:
		await get_tree().process_frame
		_p = m.get("player") as Player
		stable = stable + 1 if _grounded() else 0
		if Time.get_ticks_usec() - _start > 180000000:
			_finish("学院未就绪或角色未站稳")
			return
	var prefetch := OS.get_cmdline_user_args().has("--pf127-audio")
	var loads := {}
	var bank := _bank()
	# 只让三条音效走原始取流路径，保留首次播放、混音及所有画面，用于另起进程做单变量对照。
	if prefetch:
		for sound: String in SOUNDS:
			var t := Time.get_ticks_usec()
			if not Sfx.has(sound):
				_finish("音效不可用 " + sound)
				return
			loads[sound] = _now_ms(Time.get_ticks_usec() - t)
	_emit("boot", {"web": _web, "realm": _p.realm_idx, "hero": _p.hero_id, "mobile": bool(m.get("_mobile")),
		"win": [get_window().size.x, get_window().size.y], "scale3d": get_viewport().scaling_3d_scale,
		"audio_prefetch": prefetch, "bank_original": bank, "load_ms": loads, "sounds": SOUNDS, "phases": PHASE,
		"fields": ["ms", "phase", "update_ms", "submit_ms", "rest_ms", "scale", "bank", "links", "link_ms", "draws", "prims", "nodes"]})
	await get_tree().create_timer(2.0, true, false, true).timeout
	var idle := await _sample(false)
	if not _fault.is_empty():
		_finish(_fault)
		return
	var takeoff := await _sample(true)
	# 两段结束后才回报，避免抓图、控制台和网页传输落进采样帧。保留投递间隔防止提前退出。
	_emit("pf127.idle", idle)
	await get_tree().create_timer(0.35, true, false, true).timeout
	_emit("pf127.flight", takeoff)
	await get_tree().create_timer(0.35, true, false, true).timeout
	_finish(_fault)


func _emit(seg: String, data: Dictionary) -> void:
	data["seg"] = seg
	data["t_ms"] = _now_ms(Time.get_ticks_usec() - _start)
	var js := JSON.stringify(data, "", false)
	print("PFROUTE %s %s" % [seg, js])
	if _web:
		JavaScriptBridge.eval("(function(){var r=" + js + ";r.page_ms=Math.round(performance.now());" +
				"if(window.__mem_snap)r.page=JSON.parse(window.__mem_snap());if(window.__pfRoutePost)window.__pfRoutePost(r)})();", true)


func _finish(reason: String) -> void:
	_emit("done", {"ok": reason.is_empty(), "reason": reason})
	if not _web:
		get_tree().quit(0 if reason.is_empty() else 1)
