extends SceneTree
## 化龙果实 手机 / 网页档开销探针（测试脚本，故意不写 class_name）：正常起 main.tscn（参数照 tsb_show 那套），
## 每帧记 绘制调用 / 图元 / 物体数 / 帧间隔 / GPU 渲染时间，按当前招式（player.air.move_id）分组，退出时打印汇总。
## tsb_show 连拍那几帧（读回画面会卡）不算帧时间。
## 用法：python -I _tasks/trailer/run_hidden.py . <日志> --resolution 1280x720 --rendering-method gl_compatibility -s res://_tasks/fruit/mob_perf.gd -- --tsb-show=yujian --tsb-only=fe,fq,fr,faq,far --touch [--bundled-fonts]

var _last := 0
var _vp: RID
var _stats := {}            # tag -> {n, dc, prim, obj, ms: [], gpu: [], vfx}
var _hitch: Array = []
var _tsb: Node = null
var _snaps_n := 0
var _skip := 0
var _t0 := 0
var _prev_ids := {}
var _recent: Array = []
var _exp := -1              # --perf-toggle：化龙常驻件逐个藏一下量绘制调用（-1 没开始）
var _exp_f := 0
var _exp_dc: Array = []
var _exp_nodes: Array = []


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--bundled-fonts"):
		var us: GDScript = load("res://scripts/ui_style.gd")
		us.set("force_bundled", true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	change_scene_to_file("res://scenes/main.tscn")
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	_t0 = Time.get_ticks_msec()
	_last = Time.get_ticks_usec()


func _find_tsb() -> Node:
	var cs := current_scene
	if cs == null:
		return null
	for c in cs.get_children():
		var s: Script = c.get_script()
		if s != null and s.resource_path.ends_with("tsb_show.gd"):
			return c
	return null


func _process(_dt: float) -> bool:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) * 0.001
	_last = now
	if _tsb == null or not is_instance_valid(_tsb):
		_tsb = _find_tsb()
	var snapped := false
	if _tsb != null:
		var sn: Variant = _tsb.get("_snaps")
		var k: int = (sn as Array).size() if sn is Array else 0
		if k != _snaps_n:
			snapped = true
			_skip = 2
		_snaps_n = k
	if _skip > 0:
		_skip -= 1
		snapped = true
	var cs := current_scene
	var tag := "-"
	var player: Variant = cs.get("player") if cs != null else null
	if player != null and is_instance_valid(player):
		var air: Variant = player.get("air")
		if air != null:
			var mid := str(air.get("move_id"))
			var att := int(((air as Object).get_script() as Script).get_script_constant_map()["A"]["ATTACK"])
			if mid != "" and int(air.get("state")) == att:
				tag = mid
			else:
				tag = "idle"
		var fr: Variant = player.get("fruit")
		if fr != null and bool(fr.get("active")) and tag == "idle":
			tag = "idle_dragon"
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	if OS.get_cmdline_user_args().has("--perf-toggle") and tag == "idle_dragon" and _exp < 0:
		_exp = 0
		_exp_f = 0
		_exp_nodes = _toggle_targets(player)
	if _exp >= 0 and _exp <= _exp_nodes.size():
		_exp_f += 1
		if _exp_f == 4:
			_exp_dc.append(dc)
			if _exp > 0:
				var prev: Variant = _exp_nodes[_exp - 1]
				if is_instance_valid(prev[1]):
					(prev[1] as Node3D).visible = true
			if _exp < _exp_nodes.size():
				var cur: Variant = _exp_nodes[_exp]
				if is_instance_valid(cur[1]):
					(cur[1] as Node3D).visible = false
			_exp += 1
			_exp_f = 0
			if _exp > _exp_nodes.size():
				var line := "[perf-toggle] base dc=%d" % int(_exp_dc[0])
				for i in _exp_nodes.size():
					line += " | -%s: %d" % [str(_exp_nodes[i][0]), int(_exp_dc[i + 1]) - int(_exp_dc[0])]
				print(line)
	var prim := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var obj := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(_vp)
	var vfx := 0
	var new_names: Array = []
	var cur_ids := {}
	if Vfx.root != null and is_instance_valid(Vfx.root):
		vfx = Vfx.root.get_child_count()
		for c in Vfx.root.get_children():
			cur_ids[c.get_instance_id()] = true
			if not _prev_ids.has(c.get_instance_id()):
				new_names.append(_desc(c))
	_prev_ids = cur_ids
	if not new_names.is_empty():
		_recent.append(new_names)
		if _recent.size() > 3:
			_recent.pop_front()
	if not _stats.has(tag):
		_stats[tag] = {"n": 0, "dc": 0, "prim": 0, "obj": 0, "ms": [], "gpu": [], "cpu": [], "vfx": 0, "dcs": []}
	var s: Dictionary = _stats[tag]
	s["n"] = int(s["n"]) + 1
	if dc > int(s["dc"]):
		s["dc_at"] = (Time.get_ticks_msec() - _t0) * 0.001
	s["dc"] = maxi(int(s["dc"]), dc)
	s["prim"] = maxi(int(s["prim"]), prim)
	s["obj"] = maxi(int(s["obj"]), obj)
	s["vfx"] = maxi(int(s["vfx"]), vfx)
	(s["dcs"] as Array).append(dc)
	(s["gpu"] as Array).append(gpu)
	(s["cpu"] as Array).append(cpu)
	if not snapped:
		(s["ms"] as Array).append(ms)
		if ms > 45.0 and Time.get_ticks_msec() - _t0 > 3000:
			_hitch.append("%.1fs %s %.1fms dc=%d gpu=%.2f new=%s" % [(Time.get_ticks_msec() - _t0) * 0.001, tag, ms, dc, gpu, str(_recent)])
	return false


func _toggle_targets(player: Variant) -> Array:
	var out: Array = []
	var stack: Array = [player]
	if Vfx.root != null:
		stack.append(Vfx.root)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is Node3D):
			continue
		var sc: Script = n.get_script()
		if str(n.name) == "DragonHalf" or (sc != null and sc.resource_path.get_file() == "dragon_serpent.gd") or (sc != null and sc.resource_path.get_file() == "dragon_breath.gd"):
			out.append([str(n.name) + "(" + (sc.resource_path.get_file() if sc != null else "") + ")", n])
	return out


func _desc(n: Node) -> String:
	var d := n.get_class()
	var sc: Script = n.get_script()
	if sc != null:
		d += "(" + sc.resource_path.get_file() + ")"
	if n is GeometryInstance3D:
		var m: Material = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			d += "[" + (m as ShaderMaterial).shader.resource_path.get_file() + "]"
	return d


func _pct(a: Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return float(b[clampi(int(p * float(b.size() - 1)), 0, b.size() - 1)])


func _finalize() -> void:
	print("[perf] renderer=%s lite=%s" % [RenderingServer.get_current_rendering_method(), str(Vfx.lite)])
	print("[perf] tag | frames | dc_max dc_p50 | prim_max | obj_max | vfx_nodes_max | frame_ms p50 p95 max | gpu_ms p50 p95 max | cpu_ms p95")
	var keys := _stats.keys()
	keys.sort()
	for k: Variant in keys:
		var s: Dictionary = _stats[k]
		var ms: Array = s["ms"]
		print("[perf] %s | %d | %d@%.1fs %d | %d | %d | %d | %.1f %.1f %.1f | %.2f %.2f %.2f | %.2f" % [str(k), int(s["n"]), int(s["dc"]), float(s.get("dc_at", 0.0)), int(_pct(s["dcs"], 0.5)),
				int(s["prim"]), int(s["obj"]), int(s["vfx"]), _pct(ms, 0.5), _pct(ms, 0.95), _pct(ms, 1.0),
				_pct(s["gpu"], 0.5), _pct(s["gpu"], 0.95), _pct(s["gpu"], 1.0), _pct(s["cpu"], 0.95)])
	for h: String in _hitch:
		print("[perf-hitch] " + h)
