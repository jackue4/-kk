extends SceneTree
## PF-53d 涩谷道具爆炸索引探针（窗口跑，不能 headless）：进涩谷，用固定种子生成一组爆炸，
## 每一炸都先存状态，走旧的全量扫描（blast_scan_base = true）和新的网格索引各跑一遍（中间恢复状态，先后顺序逐炸交替），
## 比较被隐藏的招牌编号集合、各类道具编号集合、_rng 状态、车的状态，必须全部一致；打印两条路 on_blast 的平均 / 最大耗时。
## 末行：PF53D RESULT pass=<bool> same=<bool> base_avg_us=.. on_avg_us=.. base_max_us=.. on_max_us=..
##
## 用法（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf53d_props_blast_check.gd -- --max-lv
##   手机档再加 --touch。耗时含碎片生成（debris.piece），两条路生成的碎片相同。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SEED := 5353
const BLASTS := 80

var _args := OS.get_cmdline_user_args()
var _city: Node
var _world: Node
var _props: Node
var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE) != OK:
		_finish("reason=window_or_scene")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and _city.get("world") != null and bool(_city.get("_load_ready")):
				break
	if not is_instance_valid(_city) or _city.get("world") == null or not bool(_city.get("_load_ready")):
		_finish("reason=city_load_timeout")
		return
	_world = _city.get("world")
	_props = _world.get("props") as Node
	if _props == null or not ("blast_scan_base" in _props) or not _props.has_method("on_blast"):
		_finish("reason=no_blast_index")
		return
	# 冻住会改道具 / 车状态的东西：玩家、关卡物理、道具每帧（车飞行）
	var player := _city.get("player") as Node
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	_city.set_physics_process(false)
	_props.set_process(false)
	await process_frame

	var blasts := _make_blasts()
	var prev_flag := bool(_props.get("blast_scan_base"))
	var rng: RandomNumberGenerator = _props.get("_rng")
	var base_us := PackedFloat64Array()
	var on_us := PackedFloat64Array()
	var same := true
	var hits := 0
	for k in blasts.size():
		var b: Array = blasts[k]
		var snap := _snapshot()
		var res := {}
		# 逐炸交替先后，避免碎片池 / 缓存只偏向一边
		var order: Array = [true, false] if k % 2 == 0 else [false, true]
		for j in order.size():
			var base: bool = order[j]
			if j == 1:
				_restore(snap)
			_props.set("blast_scan_base", base)
			var t0 := Time.get_ticks_usec()
			_props.call("on_blast", b[0], b[1], b[2], b[3])
			var dt := float(Time.get_ticks_usec() - t0)
			if base:
				base_us.append(dt)
			else:
				on_us.append(dt)
			res[base] = _state(rng)
		var sb: Dictionary = res[true]
		var so: Dictionary = res[false]
		var ok := str(sb) == str(so)
		if not ok:
			same = false
			print("PF53D DIFF blast=%d c=%s r=%.2f base=%s on=%s" % [k, b[0], b[1], _brief(sb), _brief(so)])
		hits += int(so["hidden"]) - int(snap["hidden"])
	_props.set("blast_scan_base", prev_flag)
	_check(same, "same")
	_check(hits > 0, "no_hits")
	var ba := _avg(base_us)
	var oa := _avg(on_us)
	var bm := _max(base_us)
	var om := _max(on_us)
	print("PF53D STAT blasts=%d hidden_total=%d boards=%d kinds=%s" % [blasts.size(), hits, (_props.get("_board_info") as Array).size(), _kind_sizes()])
	_finish("same=%s base_avg_us=%.1f on_avg_us=%.1f base_max_us=%.1f on_max_us=%.1f" % [same, ba, oa, bm, om])


## 固定种子：爆心取招牌原点 / 道具点 / 全图随机点，再抖一下；半径大多是常规技能范围，夹几个大炸
func _make_blasts() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = SEED
	var anchors := PackedVector3Array()
	for e: Array in _props.get("_board_info") as Array:
		anchors.append((e[1] as Transform3D).origin)
	var kinds: Dictionary = _props.get("_kinds")
	for name: String in kinds:
		anchors.append_array((kinds[name] as Dictionary)["pts"] as PackedVector3Array)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p: Vector3 in anchors:
		lo = lo.min(p)
		hi = hi.max(p)
	var out := []
	for k in BLASTS:
		var c: Vector3
		var roll := r.randf()
		if anchors.is_empty() or roll < 0.1:
			c = Vector3(r.randf_range(lo.x, hi.x), r.randf_range(lo.y, hi.y), r.randf_range(lo.z, hi.z)) if not anchors.is_empty() else Vector3.ZERO
		else:
			c = anchors[r.randi() % anchors.size()] + Vector3(r.randf_range(-8.0, 8.0), r.randf_range(-3.0, 6.0), r.randf_range(-8.0, 8.0))
		var rad := r.randf_range(1.5, 18.0)
		var big := r.randf()
		if big < 0.06:
			rad = 120.0
		elif big < 0.15:
			rad = 40.0
		var dir := Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-0.2, 1.0), r.randf_range(-1.0, 1.0)).normalized()
		out.append([c, rad, dir, r.randf_range(0.5, 2.0)])
	return out


func _snapshot() -> Dictionary:
	var boards := PackedByteArray()
	var info: Array = _props.get("_board_info")
	boards.resize(info.size())
	for i in info.size():
		boards[i] = 1 if bool((info[i] as Array)[3]) else 0
	var kinds := {}
	var kd_all: Dictionary = _props.get("_kinds")
	for name: String in kd_all:
		kinds[name] = ((kd_all[name] as Dictionary)["alive"] as PackedByteArray).duplicate()
	var rng: RandomNumberGenerator = _props.get("_rng")
	var st := _state(rng)
	return {"boards": boards, "kinds": kinds, "rng": rng.state, "cars": (_props.get("_car_st") as Array).duplicate(true),
		"flying": bool(_props.get("_cars_flying")), "hidden": st["hidden"]}


func _restore(snap: Dictionary) -> void:
	var info: Array = _props.get("_board_info")
	var boards: PackedByteArray = snap["boards"]
	for i in info.size():
		(info[i] as Array)[3] = boards[i] == 1
	var kd_all: Dictionary = _props.get("_kinds")
	for name: String in kd_all:
		(kd_all[name] as Dictionary)["alive"] = (snap["kinds"][name] as PackedByteArray).duplicate()
	(_props.get("_rng") as RandomNumberGenerator).state = int(snap["rng"])
	_props.set("_car_st", (snap["cars"] as Array).duplicate(true))
	_props.set("_cars_flying", bool(snap["flying"]))


## 一次爆炸后的可比状态：被隐藏的招牌编号、各类道具编号、_rng 状态、车（速度 / 角速度 / 飞没飞）
func _state(rng: RandomNumberGenerator) -> Dictionary:
	var hidden := 0
	var boards := PackedInt32Array()
	var info: Array = _props.get("_board_info")
	for i in info.size():
		if not bool((info[i] as Array)[3]):
			boards.append(i)
	hidden += boards.size()
	var kinds := {}
	var kd_all: Dictionary = _props.get("_kinds")
	for name: String in kd_all:
		var alive: PackedByteArray = (kd_all[name] as Dictionary)["alive"]
		var ids := PackedInt32Array()
		for i in alive.size():
			if alive[i] == 0:
				ids.append(i)
		kinds[name] = ids
		hidden += ids.size()
	var cars := []
	for cs: Dictionary in _props.get("_car_st") as Array:
		cars.append([cs.get("v"), cs.get("w"), cs.get("fly")])
	return {"boards": boards, "kinds": kinds, "rng": rng.state, "cars": hash(str(cars)), "hidden": hidden}


func _brief(s: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append("boards=%d" % (s["boards"] as PackedInt32Array).size())
	for name: String in s["kinds"]:
		parts.append("%s=%d" % [name, (s["kinds"][name] as PackedInt32Array).size()])
	parts.append("rng=%d cars=%d" % [int(s["rng"]), int(s["cars"])])
	return " ".join(parts)


func _kind_sizes() -> String:
	var parts := PackedStringArray()
	var kd_all: Dictionary = _props.get("_kinds")
	for name: String in kd_all:
		parts.append("%s:%d" % [name, ((kd_all[name] as Dictionary)["pts"] as PackedVector3Array).size()])
	return ",".join(parts)


func _avg(v: PackedFloat64Array) -> float:
	if v.is_empty():
		return 0.0
	var s := 0.0
	for x: float in v:
		s += x
	return s / v.size()


func _max(v: PackedFloat64Array) -> float:
	var m := 0.0
	for x: float in v:
		m = maxf(m, x)
	return m


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	if note.begins_with("reason="):
		note += " same=false base_avg_us=0 on_avg_us=0 base_max_us=0 on_max_us=0"
	print("PF53D RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
