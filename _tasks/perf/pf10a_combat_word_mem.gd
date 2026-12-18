extends SceneTree
## PF-10a：在有渲染的 GL Compatibility 窗口对照战斗字缓存，字号和像素比较在两个档位各跑一轮。

const CombatWord := preload("res://scripts/combat_word.gd")
const Banner := preload("res://scripts/realm_banner.gd")

const SAMPLE_WORDS: Array[String] = ["斩", "破防", "架势崩溃"]
const TEST_SEED := 1010
const REPEATS := 3
const SETTLE_FRAMES := 4
const MEMORY_TARGET := 0.5
const TOLERANCE := 0.1
const MIB := 1048576.0

var _font: Font


func _initialize() -> void:
	# 等根窗口挂好再建试验场景，确保离屏目标真的会收到一帧绘制。
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		push_error("PF10A 需要 GL Compatibility 窗口渲染")
		_finish(false, 0.0, 0.0, -1)
		return
	print("PF10A CONFIG godot=%s os=%s gpu=%s viewport=%s seed=%d repeats=%d" % [
		Engine.get_version_info()["string"], OS.get_name(), RenderingServer.get_video_adapter_name(),
		root.size, TEST_SEED, REPEATS])
	_font = Banner._load_font()
	CombatWord._font = _font
	var desktop: Dictionary = await _tier(false)
	var lite: Dictionary = await _tier(true)
	# 汇总行列桌面档纹理量，两个档的判定合取、残留视口取较大值。
	_finish(desktop["pass"] and lite["pass"], desktop["old_tex"], desktop["new_tex"],
		maxi(desktop["left"], lite["left"]))


func _tier(lite: bool) -> Dictionary:
	Vfx.lite = lite
	# 字形缓存会长驻在 Font 上。先用同一份字体和这一档的字号跑一遍，避免把字库增长算进某一组。
	var font_warm := Node3D.new()
	root.add_child(font_warm)
	seed(TEST_SEED)
	_legacy_prewarm(font_warm)
	await _wait_frames(SETTLE_FRAMES)
	font_warm.queue_free()
	await _wait_frames(SETTLE_FRAMES)

	var old_bytes := PackedFloat64Array()
	var new_bytes := PackedFloat64Array()
	var left := 0
	var ok := true
	for trial in REPEATS:
		var old: Dictionary
		var fresh: Dictionary
		if trial % 2 == 0:
			old = await _measure(false, trial)
			fresh = await _measure(true, trial)
		else:
			fresh = await _measure(true, trial)
			old = await _measure(false, trial)
		old_bytes.append(old["delta_tex"])
		new_bytes.append(fresh["delta_tex"])
		left = maxi(left, fresh["viewports"])
		if old["viewports"] != CombatWord.COMMON.size() or fresh["viewports"] != 0 or not fresh["ready"]:
			ok = false
		for text in SAMPLE_WORDS:
			var error := _pixel_error(old["images"].get(text), fresh["images"].get(text))
			print("PF10A PIXEL lite=%s trial=%d word=%s max_rg_error_255=%d" % [lite, trial + 1, text, error])
			if error < 0 or error > 1:
				ok = false
	var smoke_ok: bool = await _pop_smoke()
	old_bytes.sort()
	new_bytes.sort()
	var old_median := old_bytes[REPEATS / 2]
	var new_median := new_bytes[REPEATS / 2]
	var memory_ok := old_median > 0.0 and new_median > 0.0 and new_median <= old_median * MEMORY_TARGET * (1.0 + TOLERANCE)
	ok = ok and smoke_ok and memory_ok
	print("PF10A TIER lite=%s pass=%s old_tex_mb=%.3f new_tex_mb=%.3f viewports_left=%d pop_ok=%s memory_ok=%s" % [
		lite, ok, old_median / MIB, new_median / MIB, left, smoke_ok, memory_ok])
	return {"pass": ok, "old_tex": old_median / MIB, "new_tex": new_median / MIB, "left": left}


func _measure(fresh: bool, trial: int) -> Dictionary:
	var host := Node3D.new()
	root.add_child(host)
	Vfx.root = host
	await _wait_frames(SETTLE_FRAMES)
	var before := _snapshot()
	var images := {}
	var legacy := {}
	var readback_us := PackedInt64Array()
	var bake_us: Array[int] = []
	var frames := PackedFloat64Array()
	var ready := true
	# 用前后两个信号回调夹住新版工作，记录读回、转码、上传和同帧准备下一张的合计。
	# 只有队首变成成品才纳入统计，确保量到实际执行的一次读回。
	var sample: Array = [null, 0]
	var before_bake := func() -> void:
		sample[0] = CombatWord._pending.front() if not CombatWord._pending.is_empty() else null
		sample[1] = Time.get_ticks_usec()
	var after_bake := func() -> void:
		var stopped := Time.get_ticks_usec()
		var first: CombatWord.Sheet = sample[0]
		if first != null and first.tex is ImageTexture:
			bake_us.append(stopped - int(sample[1]))
		sample[0] = null
	seed(TEST_SEED)
	var last := Time.get_ticks_usec()
	if fresh:
		RenderingServer.frame_post_draw.connect(before_bake)
		CombatWord.prewarm()
		RenderingServer.frame_post_draw.connect(after_bake)
	else:
		legacy = _legacy_prewarm(host)
	# 两组取相同长度的帧窗口，覆盖旧版集中建图和新版逐帧建图、读回。
	for i in CombatWord.COMMON.size() + 2 * SETTLE_FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
	var after := _snapshot()
	if fresh:
		RenderingServer.frame_post_draw.disconnect(before_bake)
		RenderingServer.frame_post_draw.disconnect(after_bake)
		ready = CombatWord._pending.is_empty() and CombatWord._prewarm_words.is_empty()
		for text in CombatWord.COMMON:
			var sh: CombatWord.Sheet = CombatWord._sheets.get(text)
			if sh == null or sh.vp != null or not sh.tex is ImageTexture or sh.tex.get_format() != Image.FORMAT_RG8:
				ready = false
			elif text in SAMPLE_WORDS:
				images[text] = sh.tex.get_image()
	else:
		# 常驻占用采完才读旧视口的样本，单独记录真实 GPU 同步的时间。
		for text in SAMPLE_WORDS:
			await RenderingServer.frame_post_draw
			var vp: SubViewport = legacy[text]
			var started := Time.get_ticks_usec()
			images[text] = vp.get_texture().get_image()
			readback_us.append(Time.get_ticks_usec() - started)
	var delta_tex := after[0] - before[0]
	var bake_max := 0
	for duration in bake_us:
		bake_max = maxi(bake_max, duration)
	frames.sort()
	print(("PF10A RUN lite=%s trial=%d path=%s " +
		"tex_bytes=%d->%d video_bytes=%d->%d nodes=%d->%d viewports=%d->%d " +
		"frame_ms_p50=%.3f p95=%.3f p99=%.3f max=%.3f old_sample_readback_us=%s new_bakes=%d new_bake_max_us=%d") % [
		Vfx.lite, trial + 1, "new" if fresh else "old",
		before[0], after[0], before[1], after[1], before[2], after[2], before[3], after[3],
		_percentile(frames, 0.50), _percentile(frames, 0.95), _percentile(frames, 0.99), frames[-1],
		readback_us, bake_us.size(), bake_max])
	Vfx.root = null
	host.queue_free()
	await _wait_frames(SETTLE_FRAMES)
	return {"delta_tex": delta_tex, "viewports": after[3], "images": images, "ready": ready}


func _legacy_prewarm(host: Node3D) -> Dictionary:
	var sheets := {}
	for text in CombatWord.COMMON:
		sheets[text] = _legacy_sheet(host, text)
	return sheets


func _legacy_sheet(host: Node3D, text: String) -> SubViewport:
	# 保留旧版的排版、随机调用顺序和画笔参数，确保逐像素配对。
	var n := text.length()
	var k0 := 0.6 if Vfx.lite else 1.0
	var px := int(float(CombatWord.PX) * k0)
	var pad := CombatWord.PAD * k0
	var cell := float(px) * CombatWord.CELL
	var size := Vector2(cell * (1.0 + CombatWord.STEP.x * (n - 1)),
		cell * (1.0 + CombatWord.STEP.y * (n - 1))) + Vector2.ONE * pad * 2.0
	var vp := SubViewport.new()
	vp.size = Vector2i(ceili(size.x), ceili(size.y))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)
	var rects: Array[Rect2] = []
	var rots := PackedFloat32Array()
	for k in n:
		var p := Vector2(pad, pad) + CombatWord.STEP * cell * float(k) + Vector2(
			randf_range(-8.0, 8.0), randf_range(-10.0, 10.0)) * k0
		rects.append(Rect2(p, Vector2(cell, cell)))
		rots.append(randf_range(-0.14, 0.08))
	var cv := Control.new()
	cv.size = size
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_child(cv)
	var font := _font
	var outline := int(24.0 * k0)
	cv.draw.connect(func() -> void:
		var base := (font.get_ascent(px) - font.get_descent(px)) * 0.5
		for k in n:
			cv.draw_set_transform(rects[k].get_center(), rots[k], Vector2.ONE)
			var p := Vector2(-cell * 0.5, base)
			cv.draw_string_outline(font, p, text[k], HORIZONTAL_ALIGNMENT_CENTER, cell, px, outline, Color(0.0, 1.0, 0.0))
			cv.draw_string(font, p, text[k], HORIZONTAL_ALIGNMENT_CENTER, cell, px, Color(1.0, 1.0, 0.0))
		cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	return vp


func _pixel_error(old: Image, fresh: Image) -> int:
	if old == null or fresh == null or old.is_empty() or fresh.is_empty() or old.get_size() != fresh.get_size():
		return -1
	old.convert(Image.FORMAT_RGBA8)
	fresh.convert(Image.FORMAT_RGBA8)
	var a := old.get_data()
	var b := fresh.get_data()
	var error := 0
	var max_r := 0
	var max_g := 0
	for i in range(0, a.size(), 4):
		max_r = maxi(max_r, a[i])
		max_g = maxi(max_g, a[i + 1])
		error = maxi(error, absi(a[i] - b[i]))
		error = maxi(error, absi(a[i + 1] - b[i + 1]))
	# 防止两张图都还没画就因全零而通过。
	return error if max_r > 0 and max_g > 0 else -1


func _pop_smoke() -> bool:
	var host := Node3D.new()
	root.add_child(host)
	Vfx.root = host
	var cam := Camera3D.new()
	cam.position = Vector3.BACK * 9.0
	host.add_child(cam)
	cam.make_current()
	# 用冷词覆盖首次显示和在播材质切换，把字定在完整写出的姿态便于窗口检查。
	var pop := CombatWord.pop("格挡", Vector3.ZERO, Color.WHITE)
	var ok := is_instance_valid(pop)
	if ok:
		pop.set_process(false)
		var mats: Array[ShaderMaterial] = pop.get("_mats")
		ok = not mats.is_empty()
		for mat in mats:
			ok = (mat.get_shader_parameter("tex") is ViewportTexture) and ok
			mat.set_shader_parameter("t", 0.4)
		await _wait_frames(SETTLE_FRAMES)
		for mat in mats:
			ok = (mat.get_shader_parameter("tex") is ImageTexture) and ok
		ok = _count_viewports(host) == 0 and ok
	Vfx.root = null
	host.queue_free()
	await _wait_frames(SETTLE_FRAMES)
	return ok


func _snapshot() -> PackedInt64Array:
	return PackedInt64Array([
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		_count_viewports(root),
	])


func _count_viewports(node: Node) -> int:
	var count := 1 if node is SubViewport else 0
	for child in node.get_children(true):
		count += _count_viewports(child)
	return count


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _percentile(sorted: PackedFloat64Array, fraction: float) -> float:
	return sorted[ceili(sorted.size() * fraction) - 1]


func _finish(ok: bool, old_mb: float, new_mb: float, left: int) -> void:
	print("PF10A RESULT pass=%s old_tex_mb=%.3f new_tex_mb=%.3f viewports_left=%d" % [ok, old_mb, new_mb, left])
	quit(0 if ok else 1)
