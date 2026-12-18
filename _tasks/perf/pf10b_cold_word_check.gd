extends SceneTree
## PF-10b 窗口探针：固定词序对照即时读回和黑场读回，直接采像素放在计时结束后。

const CombatWord := preload("res://scripts/combat_word.gd")
const WORDS: Array[String] = ["掌心雷", "伏诛", "焚天剑轮", "玄冰狱", "血海无涯"]
const OVERFLOW := "空间裂隙"
const RESERVED := "冰魄神针"
const SEED := 1010
const RUNS := 3
const INTERVAL := 8


class FadeLayer extends CanvasLayer:
	var _fade: ColorRect


class TrialScene extends Node3D:
	var level_ui: FadeLayer


func _initialize() -> void:
	# 先等根窗口入树，避免量到尚未开始渲染的空视口。
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		push_error("PF10B 需要 GL Compatibility 窗口渲染")
		print("PF10B RESULT pass=false invalid_renderer=true")
		quit(1)
		return
	Vfx.lite = OS.get_cmdline_user_args().has("--touch")
	Vfx.lights = not Vfx.lite
	print("PF10B CONFIG godot=%s os=%s gpu=%s viewport=%s lite=%s seed=%d runs=%d" % [
		Engine.get_version_info()["string"], OS.get_name(), RenderingServer.get_video_adapter_name(),
		root.size, Vfx.lite, SEED, RUNS])
	# 先用同字体、同档位热一趟，避免只有第一组承担字形或着色器首编。
	var warm: Dictionary = await _trial(true, 0)
	var passed := bool(warm["pass"])
	var peak := 0
	var play_reads := 0
	var play_max := 0.0
	var viewports_left := 0
	for i in RUNS:
		for baseline: bool in ([true, false] if i % 2 == 0 else [false, true]):
			var result: Dictionary = await _trial(baseline, i + 1)
			passed = passed and result["pass"]
			if not baseline:
				peak = maxi(peak, result["peak"])
				play_reads = maxi(play_reads, result["reads"])
				play_max = maxf(play_max, result["max"])
				viewports_left = maxi(viewports_left, result["left"])
	print("PF10B RESULT pass=%s lite=%s play_readbacks_max=%d live_viewports_peak=%d play_max_ms=%.3f viewports_left=%d" % [
		passed, Vfx.lite, play_reads, peak, play_max, viewports_left])
	quit(0 if passed else 1)


func _trial(baseline: bool, trial: int) -> Dictionary:
	var scene := TrialScene.new()
	var ui := FadeLayer.new()
	var fade := ColorRect.new()
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0.0, 0.0, 0.0, 0.0)
	ui._fade = fade
	scene.level_ui = ui
	scene.add_child(ui)
	ui.add_child(fade)
	var host := Node3D.new()
	scene.add_child(host)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position.z = 7.0
	root.add_child(scene)
	camera.make_current()
	Vfx.root = host
	seed(SEED)

	var words: Array[Node3D] = []
	var sheets: Array[CombatWord.Sheet] = []
	var times := PackedFloat64Array()
	var peak := 0
	var baseline_ready := [null]
	# 对照组在旧版规定的 post_draw 时点同步同一张图，复用实际的转码和材质切换。
	var direct := func() -> void:
		var sh: CombatWord.Sheet = baseline_ready[0]
		if sh != null and sh.tex is ViewportTexture and sh.read_after > 0 and sh.read_after <= CombatWord._bake_frame:
			CombatWord._readback(sh)
	var before := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var last := Time.get_ticks_usec()
	for text in WORDS:
		var word := CombatWord.pop(text, Vector3.ZERO, Color.GOLD)
		var sh: CombatWord.Sheet = CombatWord._sheets.get(text)
		if word != null and sh != null:
			# 留住材质直到黑场，既能数满五个视口，也能验证切换不中断仍在场的字。
			word.set_process(false)
			word._t = CombatWord.STACK
			words.append(word)
			sheets.append(sh)
			baseline_ready[0] = sh
		if baseline:
			RenderingServer.frame_post_draw.connect(direct)
		peak = maxi(peak, _viewports(host))
		for i in INTERVAL:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append(float(now - last) / 1000.0)
			last = now
			peak = maxi(peak, _viewports(host))
		if baseline:
			RenderingServer.frame_post_draw.disconnect(direct)
	var reads := _readbacks(sheets)
	var play_tex := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) - before
	var ok := sheets.size() == WORDS.size() and peak <= CombatWord.VIEWPORT_MAX
	var black_ms := 0.0
	var pixel_ok := true
	var overflow_ok := true
	if baseline:
		ok = ok and reads == WORDS.size()
	else:
		ok = ok and reads == 0 and peak == WORDS.size() and _viewports(host) == WORDS.size()
		# 五张都被占用时再来一个词，确认先等空位，原有五张仍可做像素对照。
		var overflow := CombatWord.pop(OVERFLOW, Vector3.ZERO, Color.GOLD)
		overflow_ok = overflow == null and _viewports(host) == CombatWord.VIEWPORT_MAX and CombatWord._deferred_pop.is_valid()
		var images: Array[Image] = []
		for sh in sheets:
			# 直接读同一视口作像素参考。探针在游玩计时与读次数采样完成后才做这次读取。
			var img := sh.tex.get_image()
			if img != null and not img.is_empty():
				img.convert(Image.FORMAT_RG8)
			images.append(img)
		fade.color.a = 0.99
		for i in 3:
			await RenderingServer.frame_post_draw
		ok = ok and _readbacks(sheets) == 0
		fade.color.a = 1.0
		var started := Time.get_ticks_usec()
		var previous := 0
		for i in WORDS.size() + 6:
			await RenderingServer.frame_post_draw
			var current := _readbacks(sheets)
			ok = ok and current - previous <= 1
			previous = current
			if CombatWord._pending.is_empty():
				break
		black_ms = float(Time.get_ticks_usec() - started) / 1000.0
		for i in sheets.size():
			var sh := sheets[i]
			var expected := images[i]
			if not sh.tex is ImageTexture or expected == null or expected.is_empty():
				pixel_ok = false
				continue
			var image := sh.tex.get_image()
			var pixels := expected.get_data()
			pixel_ok = pixel_ok and image != null and image.get_size() == expected.get_size() \
					and image.get_format() == Image.FORMAT_RG8 and image.get_data() == pixels \
					and pixels.count(0) < pixels.size()
			for mat: ShaderMaterial in words[i]._mats:
				ok = ok and mat.get_shader_parameter("tex") == sh.tex
		ok = ok and pixel_ok and _readbacks(sheets) == WORDS.size()
		await process_frame
	var left := _viewports(host)
	ok = ok and left == 0 and CombatWord._pending.is_empty()
	var final_tex := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) - before
	if not baseline:
		# 亮场后要补播过载词；预约接口也应只建一份视口，并保持零读回。
		fade.color.a = 0.0
		CombatWord.step()
		var overflow_sheet: CombatWord.Sheet = CombatWord._sheets.get(OVERFLOW)
		overflow_ok = overflow_ok and overflow_sheet != null and overflow_sheet.tex is ViewportTexture \
				and not CombatWord._deferred_pop.is_valid()
		var overflow_word := CombatWord._current as Node3D
		if is_instance_valid(overflow_word):
			overflow_word.set_process(false)
		CombatWord.queue_words([RESERVED, RESERVED])
		for i in INTERVAL + 2:
			await process_frame
			CombatWord.step()
		var reserved: CombatWord.Sheet = CombatWord._sheets.get(RESERVED)
		ok = ok and overflow_ok and reserved != null and reserved.tex is ViewportTexture \
				and CombatWord._todo.is_empty() and _viewports(host) == 2
	times.sort()
	print(("PF10B RUN trial=%d baseline=%s pass=%s play_reads=%d peak=%d left=%d pixel_ok=%s overflow_ok=%s " +
		"play_ms_p50=%.3f p95=%.3f p99=%.3f max=%.3f drain_ms=%.3f tex_bytes_before=%d play_delta=%d final_delta=%d") % [
		trial, baseline, ok, reads, peak, left, pixel_ok, overflow_ok, _percentile(times, 0.50), _percentile(times, 0.95),
		_percentile(times, 0.99), times[-1], black_ms, int(before), int(play_tex), int(final_tex)])
	Vfx.root = null
	scene.queue_free()
	await process_frame
	await process_frame
	return {"pass": ok, "reads": reads, "peak": peak, "max": times[-1], "left": left}


func _readbacks(sheets: Array[CombatWord.Sheet]) -> int:
	# 失败的读回也算一次，运行时用负就绪帧标记失败，避免同一张失败图反复同步。
	var count := 0
	for sh in sheets:
		if sh.tex is ImageTexture or sh.read_after < 0:
			count += 1
	return count


func _viewports(host: Node3D) -> int:
	# queue_free 尚未完成的视口仍然占位，一并计数。
	var count := 0
	for child in host.get_children():
		if child is SubViewport:
			count += 1
	return count


func _percentile(samples: PackedFloat64Array, ratio: float) -> float:
	return samples[clampi(ceili(samples.size() * ratio) - 1, 0, samples.size() - 1)]
