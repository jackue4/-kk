extends "res://_tasks/perf/pf82_first_cast.gd"
## 复用原大厅与首招脚本，避免假角色绕开解锁提示、暂停或真武器切换。
## --script res://_tasks/perf/pf158_sword.gd -- --touch --web-tier --quality=none --profile-tag=pf158sword --unlock-lv=13 --pf123-trace
## --pf158-silent 验证无弹卡，--pf158-close 验证提前关闭，避免空闲后又在操作帧编译。
## 可选 --pf158-baseline（旧）、--pf158-immediate（同帧直换）、--pf158-cancel（中途切图）、--low-mem。
const Fx := preload("res://scripts/hero_fx.gd")
const WATCH := "HallSwordWarm"
const FIST := "res://scripts/heroes/kit_zhenyue.gd"
var report := {"valid": false, "actions": {}, "draws": 0, "peak_us": 0, "peak_step": "", "frames": 0}
var refs: Dictionary = {}
var next_res := ""
var resource_us := {}


func _observe(watch: Node) -> void:
	# 只保存弱引用。持有计划或脚本本身会伪造缓存命中，也会掩盖中途撤销的泄漏。
	for key: String in ["vp", "pending", "holder"]:
		var n := watch.get(key) as Node
		if is_instance_valid(n):
			refs[n.get_instance_id()] = weakref(n)
	var step := str(watch.get_meta("pf123_action", ""))
	if step.is_empty():
		return
	var spent := int(watch.get_meta("pf123_us", 0))
	# 观察器把刚做完的步骤弹出后只留下类别。保存上一帧队头的文件名来归因，不能持有资源或碰运行时代码。
	if step == "res":
		resource_us[next_res] = spent
	next_res = ""
	var queue: Array = watch.get("plan").get("queue", [])
	if not queue.is_empty() and queue[0].k == "res":
		next_res = str(queue[0].path).get_file()
	report.frames += 1
	report.actions[step] = int(report.actions.get(step, 0)) + 1
	if spent > int(report.peak_us):
		report.peak_us = spent
		report.peak_step = step
	if step.begins_with("draw/"):
		report.draws += 1


func _prepare(watch: Node, cancel: bool, close_early: bool) -> bool:
	var until := Time.get_ticks_msec() + 12000
	while is_instance_valid(watch) and Time.get_ticks_msec() < until:
		await process_frame
		if not is_instance_valid(watch):
			break
		_observe(watch)
		if report.frames > 0 and (not paused or not watch.call("_sword_panel")):
			return false
		if close_early and report.draws == 1:
			# 首件绘制后立即按原入口取消。恢复操作后等过轮询与空闲门限，不能异步重新建样。
			_ack_unlock()
			await process_frame
			await process_frame
			report["closed"] = not paused and not is_instance_valid(watch)
			break
		if cancel and report.draws > 0:
			# 样本已送绘、余下内容仍在树外，此时撤销必须同时释放两份引用。
			current_scene.set("_switching", true)
			await process_frame
			await process_frame
			report["cancelled"] = is_instance_valid(watch) and watch.get("plan").is_empty() and watch.get("work") == "" \
					and watch.get("vp") == null and watch.get("pending") == null and not watch.get("done").has(SWORD)
			current_scene.set("_switching", false)
			_ack_unlock()
			break
	_ack_unlock()
	await create_timer(1.5 if close_early else 0.4).timeout
	report["resources_us"] = resource_us
	report["observed"] = refs.size()
	report["released"] = not is_instance_valid(watch) and not current_scene.has_node(WATCH)
	for ref: WeakRef in refs.values():
		if ref.get_ref() != null:
			report.released = false
	if close_early:
		return report.released and not refs.is_empty() and report.get("closed", false)
	return report.released and not refs.is_empty() and (report.get("cancelled", false) if cancel else \
			report.draws == 29 and report.actions.get("nodes", 0) == 7)


func _equip(p: Player) -> Dictionary:
	var cached := ResourceLoader.has_cached(SWORD)
	var t := Time.get_ticks_usec()
	var swapped := p.set_weapon("sword")
	var usec := Time.get_ticks_usec() - t
	var valid: bool = swapped and is_instance_valid(p.kit) and p.kit.get_script().resource_path == SWORD and p.weapon == "sword"
	await process_frame
	var frame := Time.get_ticks_usec() - t
	_ack_unlock()
	return {"cached": cached, "sync_us": usec, "frame_us": frame, "valid": valid and not paused}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.has_feature("editor") or OS.has_feature("web") or Profile.is_remote() or not Profile.test_mode():
		_fail("只跑独立编辑器测试档")
		return
	# 正式账号、网络端口和非专项参数一律拒绝。只借原测试档的等级替身。
	var required := ["--touch", "--web-tier", "--quality=none", "--profile-tag=pf158sword", "--unlock-lv=13", "--pf123-trace"]
	for arg: String in required:
		if not args.has(arg):
			_fail("缺少必传参数 " + arg)
			return
	for arg: String in args:
		if arg not in required and arg not in ["--pf158-baseline", "--pf158-immediate", "--pf158-cancel", "--pf158-close", "--pf158-silent", "--low-mem"]:
			_fail("额外参数 " + arg)
			return
	var baseline := args.has("--pf158-baseline")
	var immediate := args.has("--pf158-immediate")
	var cancel := args.has("--pf158-cancel")
	var close_early := args.has("--pf158-close")
	var silent := args.has("--pf158-silent")
	if int(cancel) + int(close_early) + int(silent) > 1 or ((cancel or close_early or silent) and (immediate or baseline)):
		_fail("取消、关闭、无弹卡使用独立新版等待组")
		return
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		_fail("加载失败")
		return
	var until := Time.get_ticks_msec() + 90000
	while not _settled() and Time.get_ticks_msec() < until:
		await process_frame
		_ack_unlock()
	if not _settled() or Profile.is_remote() or Unl.lv() != 13:
		_fail("大厅未就绪")
		return
	var p := current_scene.get("player") as Player
	# 首次展示旧解锁项也会暂停主场景；等提示真正关闭、遮罩收完，不能在半透明帧偷跑等级变化。
	var watch := current_scene.get_node_or_null(WATCH)
	var settle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - settle < 3000:
		await process_frame
		_ack_unlock()
		if Time.get_ticks_msec() - settle > 650 and _settled() and (not is_instance_valid(watch) or watch.get("saw_locked")):
			break
	if p.weapon != "fist" or p.set_weapon("sword", true) or ResourceLoader.has_cached(SWORD) or baseline == is_instance_valid(watch):
		_fail("13 级首次开放前已读剑、错误放行或监听不符")
		return
	if not baseline and not watch.get("saw_locked"):
		_fail("未记录可操作时的锁定态 %s" % [str([watch.call("_hall_ready"), p.can_process(), p.hero_id, paused, watch.get("poll")])])
		return
	# 冷读计划只查队列，不能执行加载。保留旧进度单位、未知表回退和未选择时的行为。
	var opts := {"common": false, "sword_entry": not baseline}
	var plan := Fx.warm_begin({SWORD: true}, opts)
	var steps := []
	for step: Dictionary in plan.queue:
		steps.append([step.k, str(step.path).get_file(), bool(step.get("solo", false))])
	if plan.units != 1 or plan.order != [SWORD] or Fx.warm_begin({FIST: true}, opts).queue.size() != 1 \
			or steps.size() < 1 or steps.size() > 3 or steps[-1] != ["kit", SWORD.get_file(), not baseline]:
		_fail("冷读分步不符 " + str(steps))
		return
	report.merge({"entry": steps, "low_mem": Warm.low_mem, "baseline": baseline, "cancel": cancel, "immediate": immediate})
	Unl.force(14)
	if not immediate:
		if baseline:
			await create_timer(1.5).timeout
			_ack_unlock()
		elif silent:
			# 只在独立测试档标记这次提示已见，模拟后台已确认的情况。等过空闲阈值仍不能读剑。
			Unl.ack()
			var start := Time.get_ticks_msec()
			while Time.get_ticks_msec() - start < 1500:
				await process_frame
				if paused or ResourceLoader.has_cached(SWORD) or (is_instance_valid(watch) and (watch.get("steps") != 0 or watch.get("work") != "")):
					_fail("无弹卡时意外启动预热或弹出了提示")
					return
			report["silent"] = true
		elif not await _prepare(watch, cancel, close_early):
			print("PF158 PREP ", JSON.stringify(report))
			_fail("等待组或取消未通过")
			return
	# 立即组从确认到真实换剑全程不让帧，防止把冷时间藏到操作前或推迟到首招。
	var first := await _equip(p)
	report["first"] = first
	if not first.valid or not p.set_weapon("fist"):
		_fail("首次换剑或回拳失败 " + str(first))
		return
	await process_frame
	var second := await _equip(p)
	report["second"] = second
	if not second.valid:
		_fail("二次换剑失败")
		return
	var cast := await _cast(p.kit)
	report["cast"] = cast
	report["prompts"] = prompts
	report.valid = cast.issued and cast.visible and _settled() and not Profile.is_remote() and Unl.lv() == 14
	print("PF158 RESULT ", JSON.stringify(report))
	quit(0 if report.valid else 1)
