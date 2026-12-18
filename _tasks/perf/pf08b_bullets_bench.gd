extends SceneTree
## 两个弹池用同一组确定性输入，暂停正常推进以隔离上传开销。每帧对调测量顺序，读回核对放在计时之外。

const Bullets := preload("res://scripts/boss_bullets.gd")
const FRAMES := 300
const SAMPLES := 10
const GL_BYTES_PER_SLOT := 64
const STAGE_NAMES := ["cold_empty", "mixed_100", "mixed_1200", "after_clear"]
const STAGE_COUNTS := [0, 100, 1200, 0]
const STAGE_SLOTS := [0, 128, 2048, 0]


# 保留优化前的算法和提交顺序，避免基线借用新版的缓冲或分档。
class LegacyBullets extends Bullets:
	func _ready() -> void:
		super._ready()
		for mm in _mm:
			mm.instance_count = CAP
			mm.visible_instance_count = 0

	func wipe() -> void:
		# 旧池每次都隐藏实例，沿用旧语义以免新版的可见状态影响清屏对照。
		_resize(0)
		_pending.clear()
		for mm in _mm:
			mm.visible_instance_count = 0

	func upload_legacy(t: float) -> void:
		var n := _pos.size()
		# 每帧重建两种弹的完整缓冲，再分开提交，重现旧版的分配和拷贝成本。
		var b := PackedFloat32Array()
		b.resize(CAP * STRIDE * 2)
		var cnt := [0, 0]
		for i in n:
			var k := int(_kind[i])
			var o: int = (k * CAP + int(cnt[k])) * STRIDE
			cnt[k] = int(cnt[k]) + 1
			var p := _pos[i]
			var age := _age[i]
			var a := minf(age / FADE_IN, 1.0) * clampf((_life[i] - age) / FADE_OUT, 0.0, 1.0)
			var r := _r[i] * (0.55 + 0.45 * minf(age / FADE_IN, 1.0))
			var col := _col[i]
			if _harm[i] == 0:
				r *= 1.0 + (1.0 - a) * 0.9
			elif _hold[i] > 0.0:
				col = col.lerp(Color.WHITE, 0.25 + 0.25 * sin(t * 28.0 + float(i)))
			var lc := MeshLib.vcol(col)
			var v := _vel[i]
			var d := v / v.length() if v.length_squared() > 1e-8 else Vector3.UP  # 悬停弹的速度只有 0.01，照样朝向目标
			b[o] = 1.0
			b[o + 1] = 0.0
			b[o + 2] = 0.0
			b[o + 3] = p.x
			b[o + 4] = 0.0
			b[o + 5] = 1.0
			b[o + 6] = 0.0
			b[o + 7] = p.y
			b[o + 8] = 0.0
			b[o + 9] = 0.0
			b[o + 10] = 1.0
			b[o + 11] = p.z
			b[o + 12] = lc.r
			b[o + 13] = lc.g
			b[o + 14] = lc.b
			b[o + 15] = a
			b[o + 16] = d.x
			b[o + 17] = d.y
			b[o + 18] = d.z
			b[o + 19] = r
		for k in 2:
			_mm[k].buffer = b.slice(k * CAP * STRIDE, (k + 1) * CAP * STRIDE)
			_mm[k].visible_instance_count = int(cnt[k])


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var current := Bullets.new()
	var legacy := LegacyBullets.new()
	# 试剑台从父节点停用，令新版弹池继承处理模式来覆盖实际切图路径。
	var hall := Node3D.new()
	root.add_child(hall)
	hall.add_child(current)
	root.add_child(legacy)
	current.set_process(false)
	legacy.set_process(false)

	var same := true
	var upload_sizes_ok := true
	var p95_ok := true
	var last_active_buffers: Array[PackedFloat32Array] = []
	var previous_count := 0
	for stage in STAGE_COUNTS.size():
		var tag: String = STAGE_NAMES[stage]
		var count: int = STAGE_COUNTS[stage]
		if count == 0:
			# 模拟最后一颗自然消失，保留上次可见数，必须由这次上传负责隐藏。
			current._resize(0)
			legacy._resize(0)
		else:
			_fill(current, previous_count, count)
			_fill(legacy, previous_count, count)
		previous_count = count

		var old_us := PackedInt64Array()
		var new_us := PackedInt64Array()
		var submitted_slots := 0
		for frame in FRAMES:
			await process_frame
			# 固定闪烁时刻，覆盖悬停弹动画，同时避免两次计时跨毫秒导致颜色不同。
			var t := float(stage * FRAMES + frame) / 60.0
			if frame % 2 == 0:
				old_us.append(_measure_legacy(legacy, t))
				new_us.append(_measure_current(current, t))
			else:
				new_us.append(_measure_current(current, t))
				old_us.append(_measure_legacy(legacy, t))

			# 包含清屏后的首帧，每段均匀取十帧。
			if frame * SAMPLES % FRAMES == 0:
				var label := "%s frame=%d" % [tag, frame]
				same = _compare(legacy, current, label) and same
				submitted_slots = _visible_slots(current)
				if submitted_slots != int(STAGE_SLOTS[stage]):
					push_error("PF08B %s: uploaded slots %d, expected %d" % [label, submitted_slots, STAGE_SLOTS[stage]])
					upload_sizes_ok = false
				if count == 0:
					upload_sizes_ok = _check_empty_buffers(current, last_active_buffers, label) and upload_sizes_ok

		# 清场后还会保留上一场的容量和内容，以便再开打时复用；核对时用最后一次提交作基准。
		if count > 0:
			last_active_buffers.assign([current._mm[0].buffer, current._mm[1].buffer])
		print("PF08B %s count=%d frames=%d samples=%d" % [tag, count, FRAMES, SAMPLES])
		var old_p95 := _print_stats("old", old_us, 2 * Bullets.CAP)
		var new_p95 := _print_stats("new", new_us, submitted_slots)
		if count > 0 and new_p95 > old_p95:
			push_error("PF08B %s: new p95 %d us > old p95 %d us" % [tag, new_p95, old_p95])
			p95_ok = false

	var edges_ok := _check_resize_and_wipe(legacy, current)
	var passed := same and upload_sizes_ok and p95_ok and edges_ok
	print("PF08B RESULT pass=%s data_equal=%s upload_sizes_ok=%s p95_ok=%s edges_ok=%s" % [
		passed, same, upload_sizes_ok, p95_ok, edges_ok])
	quit(0 if passed else 1)


func _fill(pool: Bullets, first: int, end: int, alternate_kinds := true) -> void:
	for i in range(first, end):
		var kind := Bullets.K.NEEDLE if alternate_kinds and i % 2 != 0 else Bullets.K.ROUND
		var pos := Vector3(i * 0.137 - 70.0, 4.0 + i % 43, 21.0 - i * 0.093)
		var vel := Vector3(2.0 - i % 7, 0.5 + i % 11, i % 13 - 6.5)
		if i % 7 == 0:
			vel = Vector3.ZERO
		var color := Color(0.16 + i % 17 * 0.04, 0.23 + i % 11 * 0.05, 0.72)
		var radius := Bullets.R_NEEDLE if kind == Bullets.K.NEEDLE else Bullets.R_BIG
		# 让两种弹都覆盖淡入、淡出、悬停和清屏消散。
		pool.spawn(pos, vel, radius, color, kind, {
			"life": 6.0, "hold": 0.5 if i % 3 == 0 else 0.0, "harm": i % 5 != 0,
		})
		var age := 0.06
		match i % 3:
			1: age = 2.0
			2: age = 5.84
		pool._age[i] = age


func _measure_legacy(pool: LegacyBullets, t: float) -> int:
	var start := Time.get_ticks_usec()
	pool.upload_legacy(t)
	return Time.get_ticks_usec() - start


func _measure_current(pool: Bullets, t: float) -> int:
	var start := Time.get_ticks_usec()
	pool._upload(t)
	return Time.get_ticks_usec() - start


func _compare(legacy: LegacyBullets, current: Bullets, label: String) -> bool:
	for k in 2:
		var old_mm := legacy._mm[k]
		var new_mm := current._mm[k]
		var visible := old_mm.visible_instance_count
		if new_mm.visible_instance_count != visible:
			push_error("PF08B %s kind=%d: visible old=%d new=%d" % [label, k, visible, new_mm.visible_instance_count])
			return false
		if visible == 0:
			continue
		# 无界面渲染器保留收到的浮点原值，直接读回实际提交的数据。
		var old_data := old_mm.buffer
		var new_data := new_mm.buffer
		var floats := visible * Bullets.STRIDE
		if old_data.size() < floats or new_data.size() < floats:
			push_error("PF08B %s kind=%d: buffer missing visible data" % [label, k])
			return false
		for i in floats:
			if old_data[i] != new_data[i]:
				push_error("PF08B %s kind=%d float=%d: old=%s new=%s" % [label, k, i, old_data[i], new_data[i]])
				return false
	return true


func _check_empty_buffers(pool: Bullets, last_active: Array[PackedFloat32Array], label: String) -> bool:
	for k in 2:
		var mm := pool._mm[k]
		var expected := PackedFloat32Array() if last_active.is_empty() else last_active[k]
		# 空场跳过提交；开场前应零分配，清场后应保留已有缓冲。
		if mm.buffer != expected or mm.instance_count * Bullets.STRIDE != expected.size():
			push_error("PF08B %s kind=%d: idle buffer or capacity changed" % [label, k])
			return false
	return true


func _visible_slots(pool: Bullets) -> int:
	# 有弹时整档提交；这里由活动档位估算字节，GPU 的实传量要由 GL 验收。
	var slots := 0
	for mm in pool._mm:
		if mm.visible_instance_count > 0:
			slots += mm.instance_count
	return slots


func _print_stats(tag: String, elapsed: PackedInt64Array, slots: int) -> int:
	elapsed.sort()
	var p95 := _percentile(elapsed, 0.95)
	print("PF08B %s p50_us=%d p95_us=%d p99_us=%d max_us=%d script_bytes_per_frame=%d gl_bytes_per_frame_est=%d" % [
		tag, _percentile(elapsed, 0.50), p95, _percentile(elapsed, 0.99), elapsed[-1],
		slots * Bullets.STRIDE * 4, slots * GL_BYTES_PER_SLOT])
	return p95


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[ceili(sorted.size() * fraction) - 1]


func _check_resize_and_wipe(legacy: LegacyBullets, current: Bullets) -> bool:
	# 从双种大容量回到少量圆弹，验证等待期、缩容以及针弹仍为空的分支。
	_fill(current, 0, 100, false)
	_fill(legacy, 0, 100, false)
	for _frame in Bullets.SHRINK_AFTER_FRAMES - 1:
		current._upload(1.0)
	if _visible_slots(current) != 1024:
		push_error("PF08B shrink: did not retain tier during grace period")
		return false
	current._upload(1.0)
	legacy.upload_legacy(1.0)
	if _visible_slots(current) != 256 or not _compare(legacy, current, "shrink"):
		push_error("PF08B shrink: expected one active tier of 256")
		return false

	# 满池都为一种弹也必须画出，确认渲染分档没有改玩法上限。
	_fill(current, 100, Bullets.CAP, false)
	_fill(legacy, 100, Bullets.CAP, false)
	current.spawn(Vector3.ZERO, Vector3.ZERO, Bullets.R_ROUND, Color.WHITE)
	if current.count() != Bullets.CAP:
		push_error("PF08B cap: expected all %d bullets" % Bullets.CAP)
		return false
	current._upload(2.0)
	legacy.upload_legacy(2.0)
	if not _compare(legacy, current, "cap"):
		return false

	# 带弹离开试剑台时释放渲染缓冲。弹池仍由大厅持有，恢复时要能重建可见数据。
	var hall := current.get_parent()
	hall.process_mode = Node.PROCESS_MODE_DISABLED
	for mm in current._mm:
		if mm.instance_count != 0 or mm.visible_instance_count != 0:
			push_error("PF08B disable: render capacity or visibility retained")
			return false
	if not current._round_buffer.is_empty() or not current._needle_buffer.is_empty():
		push_error("PF08B disable: script buffer retained")
		return false
	if current.count() != Bullets.CAP:
		push_error("PF08B disable: gameplay bullets changed")
		return false
	hall.process_mode = Node.PROCESS_MODE_INHERIT
	current._upload(2.0)
	if not _compare(legacy, current, "reenable"):
		return false

	# wipe 必须立即隐藏，避免重置后残像留到下一次上传。
	current.wipe()
	legacy.wipe()
	if not _compare(legacy, current, "wipe"):
		return false
	current._upload(2.0)
	return _compare(legacy, current, "after_wipe")
