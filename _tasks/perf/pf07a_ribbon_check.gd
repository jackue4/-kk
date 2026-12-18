extends SceneTree
## 把节点计数和参数检查放在计时区间外，避免把探针本身的开销算进调用耗时。

const BURST_CALLS := 50
const STREAM_CALLS := 10
const BURST_AMOUNT := 9
const STREAM_AMOUNT := 8
const SPEED := 12.0
const SPREAD := 65.0
const LIFE := 0.6
const GRAVITY := Vector3(0.0, 1.5, 0.0)
const DIRECTION := Vector3(0.6, 0.8, 0.0)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var previous_lite := Vfx.lite
	# 先建立两档共用的缓存，避免每批第一个节点混入网格和曲线的创建成本。
	Vfx.streak_mesh()
	Vfx.shrink_curve()
	Vfx.ribbon_mesh(0.035)
	Vfx.ribbon_mesh(0.03)
	Vfx.fade_ramp()
	var desktop_ok := _check_tier(false)
	var lite_ok := _check_tier(true)
	Vfx.lite = previous_lite
	var passed := desktop_ok and lite_ok
	print("PF07A RESULT pass=%s desktop=%s lite=%s" % [passed, desktop_ok, lite_ok])
	quit(0 if passed else 1)


func _check_tier(lite: bool) -> bool:
	var holder := Node3D.new()
	root.add_child(holder)
	Vfx.root = holder
	Vfx.lite = lite

	var started := Time.get_ticks_usec()
	for i in BURST_CALLS:
		Vfx.ribbon_burst(Vector3.ZERO, DIRECTION, Color.WHITE, BURST_AMOUNT, SPEED, SPREAD, LIFE, GRAVITY)
	var burst_us := float(Time.get_ticks_usec() - started) / BURST_CALLS
	var bursts := holder.get_children()

	# 持续流由调用方挂树，挂载放在计时之后，单独核对工厂返回值与场景节点数。
	var streams: Array[GPUParticles3D] = []
	started = Time.get_ticks_usec()
	for i in STREAM_CALLS:
		streams.append(Vfx.ribbon_stream(Color.WHITE, STREAM_AMOUNT))
	var stream_us := float(Time.get_ticks_usec() - started) / STREAM_CALLS

	var streams_ok := true
	var stream_nodes := 0
	for stream in streams:
		if stream != null:
			streams_ok = streams_ok and stream.trail_enabled and not stream.emitting and stream.amount == STREAM_AMOUNT
			stream_nodes += 1
			holder.add_child(stream)

	var all_nodes := holder.find_children("*", "", true, false).size()
	var gpu_nodes := holder.find_children("*", "GPUParticles3D", true, false).size()
	var cpu_nodes := holder.find_children("*", "CPUParticles3D", true, false).size()
	var bursts_ok := bursts.size() == BURST_CALLS
	for burst in bursts:
		if lite:
			var cpu := burst as CPUParticles3D
			# 用奇数粒子量和上扬重力，覆盖向下取整和原轨迹参数的传递。
			bursts_ok = bursts_ok and cpu != null and cpu.amount == 4 and cpu.one_shot \
				and cpu.gravity.is_equal_approx(GRAVITY) and cpu.direction.is_equal_approx(DIRECTION) \
				and is_equal_approx(cpu.spread, SPREAD) and is_equal_approx(cpu.lifetime, LIFE) \
				and is_equal_approx(cpu.initial_velocity_min, SPEED * 0.45) \
				and is_equal_approx(cpu.initial_velocity_max, SPEED) \
				and is_equal_approx(cpu.damping_min, SPEED * 0.8) and is_equal_approx(cpu.damping_max, SPEED * 1.3)
		else:
			var gpu := burst as GPUParticles3D
			bursts_ok = bursts_ok and gpu != null and gpu.trail_enabled and gpu.one_shot and gpu.amount == BURST_AMOUNT

	var counts_ok := false
	if lite:
		counts_ok = all_nodes == BURST_CALLS and gpu_nodes == 0 and cpu_nodes == BURST_CALLS and stream_nodes == 0
	else:
		counts_ok = all_nodes == BURST_CALLS + STREAM_CALLS and gpu_nodes == all_nodes and cpu_nodes == 0 and stream_nodes == STREAM_CALLS
	print("PF07A lite=%s burst_avg=%.2f µs stream_avg=%.2f µs nodes=%d gpu=%d cpu=%d stream_nodes=%d burst_ok=%s stream_ok=%s counts_ok=%s" % [
		lite, burst_us, stream_us, all_nodes, gpu_nodes, cpu_nodes, stream_nodes, bursts_ok, streams_ok, counts_ok])
	Vfx.root = null
	holder.free()
	return counts_ok and bursts_ok and streams_ok
