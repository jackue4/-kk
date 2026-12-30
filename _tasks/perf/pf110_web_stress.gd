extends "res://_tasks/sim_test/map_route.gd"
## 标准房间路线不含炸楼，单独用本探针在远景采样后重放固定种子，只量本机画面，不向房间发战损。
## 只在模拟测试快照中替换探针入口，普通对照仍用原 map_route.gd，避免把压力段混进普通跑图。

var _target: Node
var _points: Array[Vector3] = []
var _start_us := 0
var _shots := 0
var _peak := 0


func _process(dt: float) -> void:
	super._process(dt)
	if _start_us == 0 or not is_instance_valid(_target):
		return
	# 每秒 20 次，每帧至多补两次，避免单帧停顿造成无限追赶。实际发出和消费数都随记录上报。
	var due := mini(600, (Time.get_ticks_usec() - _start_us) / 50000 + 1)
	for i in range(_shots, mini(_shots + 2, due)):
		_target.call("blast", _points[i % _points.size()], 5.5, 1.0, Vector3.ZERO, false, 10000 + i)
		_shots += 1
	_peak = maxi(_peak, (_target.get("shown") as Dictionary).size())


func _shot(tag: String) -> void:
	await super._shot(tag)
	if tag not in ["city_far", "nyc_far"]:
		return
	var id := tag.trim_suffix("_far")
	var lv: Node = m.get("level")
	var t := Time.get_ticks_usec()
	# 纽约房间只建完整楼，故在本机夹具挂接纽约原有 DK，不能把该组当作纽约在线破坏。
	if lv.get("dk") == null:
		if id == "city":
			lv.call("_room_prepare_dk")
		elif lv.has_node("Buildings"):
			lv.call("_prepare_dk_material")
			var intact: Array = lv.get("_bldg_mis")
			if intact.is_empty():
				for mesh in lv.get_node("Buildings").get_children():
					if mesh is MeshInstance3D:
						intact.append(mesh)
			lv.call("_build_dk")
	var init_ms := _round(float(Time.get_ticks_usec() - t) / 1000.0)
	_target = lv.get("dk")
	if not is_instance_valid(_target):
		_emit(id + ".dk", {"ok": false, "reason": "未接入破坏"})
		return
	var grid: Object = _target.get("g")
	var sp: Vector3 = lv.call("spawn_point")
	var bottom: PackedFloat32Array = grid.get("p_base")
	var top: PackedFloat32Array = grid.get("p_top")
	_points.clear()
	# 沿出生点向外找能拆的楼墙，标点与初始化在计时外，两图沿用相同半径和回放节拍。
	for i in 96:
		var ray := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 96.0)
		for distance in range(8, 240, 2):
			var p := sp + distance * ray
			var part := int(grid.call("part_at", p.x, p.z))
			if part > 0 and top[part] - bottom[part] >= 8.0:
				p.y = bottom[part] + minf(4.0 + 7.0 * (i % 5), top[part] - bottom[part] - 1.0)
				_points.append(p)
				break
	if _points.is_empty():
		_emit(id + ".dk", {"ok": false, "reason": "附近没有可破坏的楼墙"})
		_target = null
		return
	_place(lv, 90.0, -0.5, 12.0)
	await _wait(2.0)
	_emit(id + ".dk_ready", {"init_ms": init_ms, "walls": _points.size(), "mem": _mem()})
	_target.call("reset_stats")
	_shots = 0
	_peak = 0
	_start_us = Time.get_ticks_usec()
	var sample := await _sample(30.0)
	sample["elapsed_ms"] = _round(float(Time.get_ticks_usec() - _start_us) / 1000.0)
	_start_us = 0
	var stats: Dictionary = _target.get("stats")
	sample.merge({"ok": _shots > 0 and int(stats.hit) > 0 and _peak > 0, "issued": _shots, "consumed": stats.blasts,
			"hit": stats.hit, "max_shown": _peak, "sync_max_us": stats.sync_max_us, "pages": stats.get("col_pages", 0),
			"page_frames": stats.get("col_frames", 0), "near": _target.call("backlog_near"), "queued": _target.call("backlog")})
	_emit(id + ".dk", sample)
	await _wait(5.0)
	_emit(id + ".rest", {"near": _target.call("backlog_near"), "queued": _target.call("backlog"),
			"pending": _target.call("blasts_pending"), "shown": (_target.get("shown") as Dictionary).size(), "mem": _mem()})
	_target = null
	_points.clear()
