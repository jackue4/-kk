extends SceneTree
## PF-100 瓦砾稀疏格探针：同一个进程、同一份涩谷数据，整张表（旧写法）和稀疏格各跑一遍同样的瓦砾写入，
## 逐格对比查询结果（1152² 格全扫），再量 100 万次查询耗时、两种写法的内存。
## 用法（在 游戏源码/ 下；窗口跑，和 pf53a 一样进 city_test 场景）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf100_rubble_bench.gd -- --web-tier
## 可选：--pf100-bench-n=1000000（每遍查询次数）· --pf100-bench-reps=5（每种情形跑几遍，取中位数）· --pf100-bench-b=24（抬瓦砾的楼数）
## 进图时游戏按默认（稀疏格）建表；加 --pf100-baseline 则按旧写法建表 —— 探针自己会两种都切一遍，这个开关只影响 SETUP 行的 default_sparse。
## 读数行：PF100 SETUP / PF100 EQ（逐格对比）/ PF100 TIME（查询耗时）/ PF100 MEM / 末行 PF100 RESULT。
## 判定：mismatch = 0（逐格不变）；稀疏格查询耗时 ≤ 整张表 × 1.5（不能比改前慢太多）。
## 自检代码只放 _tasks/，不进导出包。

const CITY := "res://scripts/city/city_test.tscn"
const CW := preload("res://scripts/city/city_world.gd")
const MB := 1048576.0
const SLOW_RATIO := 1.5

var _args := OS.get_cmdline_user_args()
var _w: CW
var _done := false


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	create_timer(600.0, true, false, true).timeout.connect(func() -> void: _finish("pass=false reason=watchdog"))
	if change_scene_to_file(CITY) != OK:
		_finish("pass=false reason=scene_load")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	var world: Node = null
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			var city := current_scene.get("level") as Node
			if is_instance_valid(city):
				world = city.get("world") as Node
				if is_instance_valid(world) and world.is_processing():
					break
	if not is_instance_valid(world) or not world.is_processing():
		_finish("pass=false reason=city_entry_timeout")
		return
	if not world.has_method("_rb_reset"):
		_finish("pass=false reason=no_pf100（源码里没有 _rb_reset）")
		return
	_w = world as CW
	# 等进图后的瓦砾任务清空，再停掉世界的 _process：下面整段在同一帧里同步做，不让它中途插手
	for i in 600:
		if _w._rubble_jobs.is_empty():
			break
		await process_frame
	if not _w._rubble_jobs.is_empty():
		_finish("pass=false reason=rubble_jobs_busy")
		return
	_w.set_process(false)
	var default_sparse := _w._rb_sparse
	var n := int(_arg("--pf100-bench-n=", "1000000"))
	var reps := maxi(1, int(_arg("--pf100-bench-reps=", "5")))
	var nb := maxi(1, int(_arg("--pf100-bench-b=", "24")))
	print("PF100 SETUP default_sparse=%s rb_n=%d block=%d queries=%d reps=%d renderer=%s" % [
		str(default_sparse), _w._rb_n, 1 << CW.RB_SH, n, reps, RenderingServer.get_current_rendering_method()])

	var picks := _pick_buildings(nb)
	# 查询点：一半在抬了瓦砾的楼框里（走已分配块的路径），一半在核心 ±600 米随机（大多是没分配的块，含少量出界）
	var pts := _make_points(n, picks)

	# ---- 两种写法各跑同一串瓦砾写入，逐格全扫 ----
	var snap := {}
	var mem := {}
	var write_ms := {}
	var static_mb := {}
	var times := {}
	for sparse: bool in [false, true]:
		var key := "sparse" if sparse else "full"
		_w._rb_reset(sparse)
		static_mb[key + "_empty"] = float(OS.get_static_memory_usage()) / MB
		# 空表查询耗时（没塌过楼时的常态）
		times[key + "_empty"] = _time_queries(pts, reps)
		var t0 := Time.get_ticks_usec()
		_apply_jobs(picks)
		write_ms[key] = float(Time.get_ticks_usec() - t0) / 1000.0
		static_mb[key + "_filled"] = float(OS.get_static_memory_usage()) / MB
		times[key + "_filled"] = _time_queries(pts, reps)
		var t1 := Time.get_ticks_usec()
		snap[key] = _scan()
		times[key + "_scan_ms"] = float(Time.get_ticks_usec() - t1) / 1000.0
		mem[key] = float(_w._rubble.size() * 4 + _w._rb_pool.size() * 4 + _w._rb_idx.size() * 4) / MB
		mem[key + "_blocks"] = _w._rb_pool.size() / CW.RB_CELLS

	# ---- 逐格对比 ----
	var a: PackedFloat32Array = snap["full"]
	var b: PackedFloat32Array = snap["sparse"]
	var mism := 0
	var first_bad := -1
	var raised := 0
	for k in a.size():
		if a[k] != b[k]:
			mism += 1
			if first_bad < 0:
				first_bad = k
		if a[k] > -999.0:
			raised += 1
	var ha := a.to_byte_array().hex_encode().sha256_text()
	var hb := b.to_byte_array().hex_encode().sha256_text()
	print("PF100 EQ cells=%d raised=%d mismatch=%d first_bad=%d sha_full=%s sha_sparse=%s same_sha=%s" % [
		a.size(), raised, mism, first_bad, ha.substr(0, 16), hb.substr(0, 16), str(ha == hb)])
	for key: String in ["full", "sparse"]:
		print("PF100 TIME %-6s empty %.1f ms | filled %.1f ms（%d 次查询，%d 遍中位数）| 全扫 1152² %.1f ms | 写入 %d 栋 %.1f ms" % [
			key, times[key + "_empty"], times[key + "_filled"], n, reps, times[key + "_scan_ms"], picks.size(), write_ms[key]])
	var ratio_e := float(times["sparse_empty"]) / maxf(float(times["full_empty"]), 0.001)
	var ratio_f := float(times["sparse_filled"]) / maxf(float(times["full_filled"]), 0.001)
	print("PF100 TIME ratio sparse/full empty=%.2f filled=%.2f（每次查询 full %.3f us / sparse %.3f us，含循环开销 %.3f us）" % [
		ratio_e, ratio_f, float(times["full_filled"]) * 1000.0 / float(n), float(times["sparse_filled"]) * 1000.0 / float(n),
		_time_loop(pts) * 1000.0 / float(n)])
	print("PF100 MEM full %.3f MB est | sparse %.3f MB est（%d 块）| 静态内存实测：整张表空 %.1f → 稀疏格空 %.1f MB（差 %+.2f）" % [
		mem["full"], mem["sparse"], mem["sparse_blocks"], static_mb["full_empty"], static_mb["sparse_empty"],
		float(static_mb["sparse_empty"]) - float(static_mb["full_empty"])])
	# 还原成进图时的写法（瓦砾清空；探针结束就退出，不影响游戏）
	_w._rb_reset(default_sparse)
	_w.set_process(true)
	var ok := mism == 0 and ha == hb and raised > 0 and ratio_f <= SLOW_RATIO and ratio_e <= SLOW_RATIO
	_finish("pass=%s mismatch=%d raised=%d same_sha=%s ratio_empty=%.2f ratio_filled=%.2f full_mb=%.3f sparse_mb=%.3f sparse_blocks=%d static_drop_mb=%.2f t_full_ms=%.1f t_sparse_ms=%.1f" % [
		str(ok), mism, raised, str(ha == hb), ratio_e, ratio_f, mem["full"], mem["sparse"], mem["sparse_blocks"],
		float(static_mb["full_empty"]) - float(static_mb["sparse_empty"]), times["full_filled"], times["sparse_filled"]])


## 挑抬瓦砾的楼：核心楼，按楼号均匀取，固定可复现
func _pick_buildings(nb: int) -> Array[int]:
	var d: Object = _w.d
	var cnt: int = d.get("count")
	var out: Array[int] = []
	var step := maxi(1, cnt / (nb * 2))
	var b := 1
	while b < cnt and out.size() < nb:
		if bool(d.call("is_core", b)):
			out.append(b)
		b += step
	return out


## 同一串写入：全部抬起 → 隔一栋清掉 → 清掉的里面再隔一栋按半高重新抬（同一块里先有后清再有，覆盖块不回收的路径）。
## 照游戏的入口：抬高走 DK 坍塌演出那一套（rubble_plan → rubble_plan_step → rubble_apply），清掉排 rubble_clear 再同步把 _rubble_jobs 跑空
## （2026-12-12 老体素系统删掉以后没有 rubble_raise 了）
func _apply_jobs(picks: Array[int]) -> void:
	var base: PackedFloat32Array = _w.d.get("b_base")
	for i in picks.size():
		var b := picks[i]
		_raise(b, base[b] + 6.0 + float(i % 4) * 3.0, 1.0, 5.0 + float(i % 5))
	for i in range(0, picks.size(), 2):
		_w.rubble_clear(picks[i])
	_drain()
	for i in range(0, picks.size(), 4):
		var b := picks[i]
		_raise(b, base[b] + 4.0, 0.5, 6.0)


func _raise(b: int, cut_y: float, k: float, h_max: float) -> void:
	var plan := _w.rubble_plan(b, cut_y, h_max)
	_w.rubble_plan_step(plan, Time.get_ticks_usec() + 1_000_000_000)
	_w.rubble_apply(plan, k)


func _drain() -> void:
	var guard := 0
	while not _w._rubble_jobs.is_empty() and guard < 1_000_000:
		_w._step_rubble()
		guard += 1


func _make_points(n: int, picks: Array[int]) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 10_000
	var pts := PackedVector2Array()
	pts.resize(n)
	var boxes: Array[Rect2i] = []
	for b: int in picks:
		boxes.append(_w._rubble_bounds(b))
	for k in n:
		if k % 2 == 0 and not boxes.is_empty():
			var bx := boxes[k / 2 % boxes.size()]
			pts[k] = Vector2(rng.randf_range(float(bx.position.x), float(bx.end.x)), rng.randf_range(float(bx.position.y), float(bx.end.y)))
		else:
			pts[k] = Vector2(rng.randf_range(-600.0, 600.0), rng.randf_range(-600.0, 600.0))
	return pts


## n 次 rubble_at 的耗时（ms），reps 遍取中位数。用类型化的 CW 引用调用，和游戏里 city_world 自己 / city_level 调的路径一样
func _time_queries(pts: PackedVector2Array, reps: int) -> float:
	var ts: Array[float] = []
	var sink := 0.0
	for r in reps:
		var t0 := Time.get_ticks_usec()
		for p: Vector2 in pts:
			sink += _w.rubble_at(p.x, p.y)
		ts.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	ts.sort()
	if sink == 12345.678:
		print("PF100 sink")      # 不让结果被当成没用
	return ts[ts.size() / 2]


## 同样的循环不调查询，量循环本身的开销（参考）
func _time_loop(pts: PackedVector2Array) -> float:
	var sink := 0.0
	var t0 := Time.get_ticks_usec()
	for p: Vector2 in pts:
		sink += p.x
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	if sink == 12345.678:
		print("PF100 sink")
	return ms


## 1152² 全扫：逐格调查询函数（和 pf53a 哈希同一读法）
func _scan() -> PackedFloat32Array:
	var span := _w._rb_n
	var half := span / 2
	var out := PackedFloat32Array()
	out.resize(span * span)
	var k := 0
	for jj in span:
		for ii in span:
			out[k] = _w.rubble_at(float(ii - half), float(jj - half))
			k += 1
	return out


func _finish(msg: String) -> void:
	if _done:
		return
	_done = true
	print("PF100 RESULT " + msg)
	quit(0)
