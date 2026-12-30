extends SceneTree
## PF-82 用全新自检进程实测大厅首次换剑与两次剑气。先走主场景，避免夹具提前建样掩盖冷载。
## --script res://_tasks/perf/pf82_first_cast.gd -- --touch --web-tier --quality=none --profile-tag=pf82first --unlock-lv=13
## 旧组额外加 --pf82-baseline。只允许编辑器本机自检，复用已有解锁测试入口，不连接房间、不写玩家等级或收益。
const SWORD := "res://scripts/heroes/kit_canghong3.gd"
const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Warm := preload("res://scripts/warmup.gd")


var prompts := 0


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	printerr("PF82CAST FAIL ", reason)
	quit(1)


# 等级变化可能弹出暂停游戏的解锁卡。只走该卡自己的确认入口，不取消其他界面的暂停。
func _ack_unlock() -> void:
	if not paused or current_scene == null:
		return
	var hud: Node = current_scene.get("hud")
	var panel: Node = hud.get("_unl") if hud != null else null
	if is_instance_valid(panel) and panel.get("_layer") != null and panel.get("_paused_by_me"):
		prompts += 1
		print("PF82CAST ACK ", panel.get("last_items"))
		panel.call("close")


func _settled() -> bool:
	if paused or current_scene == null or current_scene.get("_server_room") or current_scene.get("_switching"):
		return false
	var ui: Node = current_scene.get("level_ui")
	var p: Node = current_scene.get("player")
	if ui == null or p == null or current_scene.get("hub") == null or current_scene.get("level") != null:
		return false
	var fade := ui.get("_fade") as ColorRect
	return fade != null and fade.color.a < 0.02 and p.process_mode == Node.PROCESS_MODE_INHERIT


# 只读真实技能状态。下一次必须等整轮技能和冷却结束，不能把同一轮的第二道剑气算成复放。
func _cast(kit: Node) -> Dictionary:
	var count := int(kit.get("stat").get("qi", 0))
	var start := Time.get_ticks_usec()
	kit.call("press", 0)
	kit.call("release", 0)
	var sync := Time.get_ticks_usec() - start
	var issued := int(kit.get("stat").get("qi", 0)) == count + 1 and int(kit.get("_qi_k")) == 1
	var visible := false
	var last := start
	var peak := 0
	var frames := 0
	var over := 0
	while last - start < 1000000 or frames < 6:
		await process_frame
		_ack_unlock()
		var now := Time.get_ticks_usec()
		peak = maxi(peak, now - last)
		over += int(now - last > 100000)
		last = now
		frames += 1
		var ring := kit.get("_qi_ring") as Node3D
		visible = visible or (is_instance_valid(ring) and ring.is_visible_in_tree())
	return {"issued": issued, "visible": visible, "sync_us": sync, "peak_us": peak, "over100": over, "frames": frames}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.has_feature("editor") or OS.has_feature("web") or args.has("--xiuxian-desktop") or args.has("--net") \
			or not args.has("--profile-tag=pf82first") or not args.has("--unlock-lv=13") or not Profile.test_mode():
		_fail("只允许运行独立本地测试档")
		return
	# 避免携带额外房间或存档参数，让两组自检只差一个基线开关。
	for arg: String in args:
		if arg not in ["--profile-tag=pf82first", "--unlock-lv=13", "--touch", "--web-tier", "--quality=none", "--pf82-baseline"]:
			_fail("存在对照范围以外的参数")
			return
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		_fail("主场景加载失败")
		return
	var until := Time.get_ticks_msec() + 90000
	while not _settled() and Time.get_ticks_msec() < until:
		await process_frame
		_ack_unlock()
	if not _settled() or Profile.is_remote() or Unl.lv() != 13:
		_fail("未进入指定测试大厅")
		return
	var p: Node = current_scene.get("player")
	if p.call("weapon_open", "sword") or p.get("weapon") == "sword":
		_fail("开场已解锁剑")
		return
	# 在同一帧切换解锁与武器，覆盖来不及空闲预热时的首次操作。冷热由真实缓存判定。
	var cold := not ResourceLoader.has_cached(SWORD)
	var start := Time.get_ticks_usec()
	Unl.force(14)
	var swapped := bool(p.call("set_weapon", "sword"))
	var equip := Time.get_ticks_usec() - start
	var kit := p.get("kit") as Node
	if not swapped or not is_instance_valid(kit) or kit.get_script().resource_path != SWORD:
		_fail("未实际换出苍鸿三")
		return
	await process_frame
	var equip_frame := Time.get_ticks_usec() - start
	_ack_unlock()
	if paused:
		_fail("施放前被其他界面暂停")
		return
	var first := await _cast(kit)
	print("PF82CAST FIRST ", JSON.stringify({"cold": cold, "equip_us": equip, "frame_us": equip_frame, "cast": first}))
	if not first.issued or not first.visible:
		_fail("首放未生效")
		return
	# 游戏冷却按玩家实际推进的时间计数，窗口失焦、暂停或偶发慢帧都会拉长墙钟时间。
	# 只记录两种时钟与剩余冷却，不写技能、时间缩放或暂停状态。
	var wait_start := Time.get_ticks_msec()
	var elapsed := 0.0
	var stopped := 0
	var last_report := 0
	until = wait_start + 45000
	while float(kit.get("_qi_t")) > 0.0 or float(kit.get("cds")[0]) > 0.0:
		_ack_unlock()
		var wall := Time.get_ticks_msec() - wait_start
		if wall - last_report >= 10000:
			last_report = wall
			print("PF82CAST WAIT ", JSON.stringify({"wall_ms": wall, "process_s": elapsed, "blocked": stopped,
				"scale": Engine.time_scale, "paused": paused, "left": kit.get("_qi_t"), "cd": kit.get("cds")[0]}))
		if Time.get_ticks_msec() >= until:
			_fail("自然冷却超时")
			return
		await process_frame
		if not is_instance_valid(kit) or not is_instance_valid(p) or p.get("kit") != kit:
			_fail("冷却期间已切换技能")
			return
		if p.can_process() and p.is_processing():
			elapsed += p.get_process_delta_time()
		else:
			stopped += 1
	await process_frame
	_ack_unlock()
	if paused:
		_fail("复放前被其他界面暂停")
		return
	var wait_ms := Time.get_ticks_msec() - wait_start
	var again := await _cast(kit)

	# 首次切换前若已缓存，必须判为无效，防止把热样本并入冷首放数据。
	var ok: bool = cold and again.issued and again.visible and _settled() and not Profile.is_remote()
	print("PF82CAST RESULT ", JSON.stringify({"ok": ok, "base": Warm.pf82_base, "cold": cold,
		"equip_us": equip, "frame_us": equip_frame, "first": first, "again": again,
		"wait_ms": wait_ms, "prompts": prompts, "process_s": elapsed, "blocked": stopped}))
	quit(0 if ok else 1)
