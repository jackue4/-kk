extends Node
## 万仙斗法场自检（2026-12-03）：`-- --brawl-test [--bt-secs=12] [--bt-touch]`
##   1. 学院出生点不能预建，靠近斗法门等后台建场，量这段时间学院的帧
##   2. 实际穿过学院门面换场，量这一段的最长帧，防止旧入口自检假通过
##   3. 量帧时：关垂直同步、不限帧，跑 bt-secs 秒，报 平均 / p95 / 最差、处理耗时、绘制调用、在场修士 / 野兽 / 特效数
##   4. 换几个机位拍：场心空战（brawl_air_*）、地面（brawl_ground_*）、野兽群（brawl_mobs）
##   5. 主角倒下 → 关卡原地再起（不回主城）
##   6. 望一眼天上的出口天窗（brawl_exit_window / exit_near）→ 飞进去回主城（brawl_back）→ 再进一次门（量第二次换场）
## 截图存 _shots/preview/brawl_*.jpg；结果行以 [brawl-test] 开头。故意不写 class_name。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
var m: Node
var arg := ""
var player: Player
var cam: CameraRig
var _ok := true
var _saved := {}
var _shot_seen: Array = []
var _giant_frames := 0
var _wheel_frames := 0


func _ready() -> void:
	get_viewport().gui_disable_input = true
	_run.call_deferred()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func _opt(prefix: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _wait(sec: float) -> void:
	var t1 := _now() + sec
	while _now() < t1:
		_keep()
		await get_tree().process_frame


func _keep() -> void:
	if player == null:
		return
	if not player.dead and player.melee.hp < 55.0:
		player.melee.hp = 100.0
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _say(s: String) -> void:
	print("[brawl-test] " + s)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_ok = false
	_say(("OK   " if ok else "FAIL ") + what)


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.save_jpg("res://_shots/preview/brawl_%s.jpg" % tag, 0.85)
	_say("截图 brawl_%s.jpg" % tag)


## 近看一场：优先挑正在拼招的，其次正在出英雄拳脚的（对手是修士），主角站到侧面九米外
func _shot_fight(tag: String) -> void:
	var dir: Node = (m.get("level") as Node).get("director")
	var best: Node3D = null
	var t0 := _now()
	while _now() - t0 < 6.0 and best == null:
		_keep()
		for f: Node3D in dir.get("fighters"):
			var md := int(f.get("mode"))
			var fo: Variant = f.get("foe")
			if fo == null or not is_instance_valid(fo) or not (dir.get("fighters") as Array).has(fo):
				continue
			if md == 10 and (tag.ends_with("0") or tag.ends_with("2")):
				best = f
				break
			var act := str((f.get("_clip") as Dictionary).get("act", ""))
			if md == 5 and bool(f.get("_clip_hero")) and best == null and not _shot_seen.has(f) and (act.begins_with("m1") or act == "shot" or act == "am1"):
				best = f
		if best == null:
			await get_tree().process_frame
	if best == null:
		_say("（%s：没找到正在打的）" % tag)
		return
	_shot_seen.append(best)
	var fsp: Vector3 = best.get("sp")
	var fo2: Node3D = best.get("foe")
	var mid := (fsp + (fo2.get("sp") as Vector3)) * 0.5
	var axis := (fo2.get("sp") as Vector3) - fsp
	axis.y = 0.0
	axis = axis.normalized() if axis.length() > 0.2 else Vector3.FORWARD
	var side := axis.cross(Vector3.UP).normalized()
	var at := mid + side * 9.0
	if mid.y > 1.0:
		if player.st != Player.St.AIR:
			player.call("enter_air_combat")
	else:
		player.force_ground()
		at.y = 0.05
	player.global_position = at
	player.velocity = Vector3.ZERO
	var tv := mid - at
	var yaw := atan2(-tv.x, -tv.z)
	player.face_now(yaw)
	cam.snap(yaw, -0.1, 7.0)
	_say("（%s：%s · 模式 %d · 招 %s）" % [tag, str(best.get("display_name")), int(best.get("mode")), str((best.get("_clip") as Dictionary).get("act", ""))])
	await _wait(0.25)
	await _shot(tag)
	await _wait(0.35)
	await _shot(tag + "b")


func _run() -> void:
	player = m.get("player")
	cam = m.get("cam")
	cam.set("capture_mouse", false)
	RenderingServer.frame_pre_draw.connect(_scan_wheels)      # 12-07：诀盘新建那一帧按原始大小画在场地正中（见 fj_wheel._ready）
	await _wait(2.0)
	var hub: Node = m.get("hub")
	if hub == null:
		_check(false, "没有主城")
		get_tree().quit()
		return
	if not bool(m.call("_in_hub")):
		await m.call("_goto_hub")
		await _wait(1.0)
	var g := (hub.get("_root") as Node3D).get_node_or_null("BrawlEntry") as Node3D
	_check(g != null, "学院有斗法场预建节点")
	if g == null:
		get_tree().quit()
		return
	# 学院门的朝向随烘焙数据变化，旧灵泉台站定的位置已经不能触发穿门。
	var gate_xf := g.global_transform
	_say("学院斗法场门在 %s" % str(gate_xf.origin.snapped(Vector3.ONE * 0.1)))
	var boot_limit := _now() + 180.0
	while player.process_mode == Node.PROCESS_MODE_DISABLED and _now() < boot_limit:
		await get_tree().process_frame
	var look_from: Vector3 = hub.call("spawn_point")
	player.global_position = look_from
	player.velocity = Vector3.ZERO
	player.face_now(0.0)
	cam.snap(0.0, -0.05, 9.0)
	await _wait(1.5)
	# 总开关与单项对照需共用PF-10c 的取值。
	if not PerfFlags.baseline("PF-10c"):
		_check(m.get("brawl_cache") == null and not bool(m.get("_brawl_req")), "停在学院出生点不预读、不建斗法场")
	# 从门前等预建，避免自检靠闲置或强制建场而绕过距离判断。
	var approach := gate_xf * Vector3(0.0, 0.0, 13.0)
	approach.y = float(hub.call("ground", approach.x, approach.z)) + 0.1
	player.global_position = approach
	player.velocity = Vector3.ZERO
	player.face_now(g.rotation.y)
	cam.snap(g.rotation.y, -0.05, 9.0)
	await _wait(0.25)
	await _shot("hub_gate")
	# 1b. 后台建场：主城里一边逛一边建，量这段时间主城的帧（最长帧 / 超过 25 ms 的帧数）
	var t_pb := _now()
	# 网页冷缓存时主城自己的预热要四五十秒（warmup.gd），后台建场排在它后面
	var pb_wait := 150.0 if OS.has_feature("web") else 15.0
	while m.get("brawl_cache") == null and _now() - t_pb < pb_wait:
		_keep()
		await get_tree().process_frame
	_check(m.get("brawl_cache") != null, "靠近学院斗法门后开始后台建斗法场（%.1f 秒后）" % (_now() - t_pb))
	var cache: Node = m.get("brawl_cache")
	var pb_dts: Array = []
	var t_b0 := _now()
	while cache != null and not bool(cache.get("built")) and _now() - t_b0 < 120.0:
		_keep()
		await get_tree().process_frame
		pb_dts.append(get_process_delta_time() * 1000.0)
	var pb_max := 0.0
	var pb_slow := 0
	var pb_sum := 0.0
	for v: float in pb_dts:
		pb_max = maxf(pb_max, v)
		pb_sum += v
		if v > 25.0:
			pb_slow += 1
	_check(cache != null and bool(cache.get("built")), "后台建完（%.1f 秒）" % (_now() - t_b0))
	_say("RESULT 后台建场期间主城：%d 帧 平均 %.2f ms 最长 %.1f ms 超过 25 ms 的 %d 帧" % [pb_dts.size(), pb_sum / maxf(float(pb_dts.size()), 1.0), pb_max, pb_slow])
	# 对照：主城里同样的量法（这台机器的底子）
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# 计时不能绕过兼容包的帧率上限。
	preload("res://scripts/quality.gd").measure_unlimited()
	await _wait(0.4)
	var hub_dts: Array = []
	var th := _now()
	while _now() - th < 3.0:
		_keep()
		await get_tree().process_frame
		hub_dts.append(get_process_delta_time() * 1000.0)
	var hsum := 0.0
	for v: float in hub_dts:
		hsum += v
	_say("RESULT 对照（主城，斗法场藏着）平均 %.2f ms（%.0f fps）" % [hsum / maxf(float(hub_dts.size()), 1.0), 1000.0 * float(hub_dts.size()) / maxf(hsum, 1.0)])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	preload("res://scripts/quality.gd").apply_frames()
	# 学院拒绝超过 12 米的瞬移穿门，先停在正面再跨过门心，走实际的进门检测。
	var under := gate_xf * Vector3(0.0, 0.0, 3.0)
	under.y = float(hub.call("ground", under.x, under.z)) + 0.1
	var through := gate_xf * Vector3(0.0, 0.0, -1.0)
	through.y = under.y
	player.global_position = under
	player.velocity = Vector3.ZERO
	await _wait(1.0)
	player.global_position = through
	player.velocity = Vector3.ZERO
	var t0 := _now()
	var shot_jump := false
	var en_max := 0.0
	var en_dts: Array = []
	while _now() - t0 < 20.0:
		_keep()
		if not shot_jump and _now() - t0 > 1.2:
			shot_jump = true
			await _shot("jump")
		var lv: Variant = m.get("level")
		if lv != null and str((lv as Node).name) == "Brawl" and not bool(m.get("_switching")) and player.process_mode != Node.PROCESS_MODE_DISABLED:
			break
		await get_tree().process_frame
		en_dts.append(get_process_delta_time() * 1000.0)
	var level: Node3D = m.get("level")
	_check(level != null and str(level.name) == "Brawl", "穿过学院斗法门进了万仙斗法场（%.1f 秒）" % (_now() - t0))
	if level == null:
		get_tree().quit()
		return
	for k in 40:
		await get_tree().process_frame
		en_dts.append(get_process_delta_time() * 1000.0)
	for v: float in en_dts:
		en_max = maxf(en_max, v)
	_say("RESULT 进场（穿门 → 换场 → 到达后 40 帧）最长帧 %.1f ms（%s）" % [en_max, " ".join(en_dts.slice(maxi(en_dts.size() - 60, 0)).map(func(x: float) -> String: return "%.0f" % x))])
	_say("到达时主角 %s 状态 %d" % [str(player.global_position.snapped(Vector3.ONE * 0.1)), int(player.st)])
	await _wait(1.2)
	await _shot("arrive")
	var dir: Node = level.get("director")
	var mobs: Node = level.get("mobs")
	_say("修士 %d（在场 %d）野兽 %d / 池 %d" % [(dir.get("fighters") as Array).size(), int(dir.call("alive_count")),
			int(mobs.call("alive_count")), int(mobs.get("cap"))])
	# 3. 量帧时（不限帧）
	var secs := float(_opt("--bt-secs=", "12"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# 计时不能绕过兼容包的帧率上限。
	preload("res://scripts/quality.gd").measure_unlimited()
	await _wait(0.5)
	var dts: Array = []
	var procs: Array = []
	var draws: Array = []
	var prims: Array = []
	var st0: Dictionary = (dir.get("stat") as Dictionary).duplicate()
	var mk0 := int((mobs.get("stat") as Dictionary).get("kills", 0))
	var um0 := int((mobs.get("stat") as Dictionary).get("us_m", 0))
	var tm := _now()
	var on_screen_max := 0
	var frames := 0
	var fn_said := false
	var fns: Array = []
	while _now() - tm < secs:
		_keep()
		await get_tree().process_frame
		# 诊断：飞瀑凝霜的外形（fn_body）浪头变换变成非有限数的第一帧，把它的输入都打出来
		if not fn_said:
			if frames % 60 == 0:
				fns.clear()
				_find_script(dir, "fn_body.gd", fns)
			for fb: Variant in fns:      # 带类型的循环变量接到已释放的节点会报错：先 Variant 再判
				if not is_instance_valid(fb):
					continue
				var wv: Variant = fb.get("_wave")
				if wv != null and is_instance_valid(wv) and not (wv as Node3D).global_transform.origin.is_finite():
					fn_said = true
					var hr: Node3D = fb.get("hero")
					_say("诊断 fn_body 浪头非有限：_wave_h=%s _wave_t=%s _vel=%s _last=%s hero.gp=%s hero.basis=%s 父=%s" % [
							str(fb.get("_wave_h")), str(fb.get("_wave_t")), str(fb.get("_vel")), str(fb.get("_last")),
							str(hr.global_position if hr != null else Vector3.ZERO), str(hr.global_basis if hr != null else Basis()),
							str(fb.get_parent().get_path()) if fb.get_parent() != null else "-"])
					break
		var dt := get_process_delta_time()
		dts.append(dt * 1000.0)
		procs.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		frames += 1
		if frames % 30 == 0:
			on_screen_max = maxi(on_screen_max, _on_screen(level))
		# 镜头慢慢转一圈（一直对着混战拍，量的是满屏的时候）
		cam.yaw += dt * TAU / secs
	dts.sort()
	var avg := 0.0
	for v: float in dts:
		avg += v
	avg /= maxf(float(dts.size()), 1.0)
	var p95: float = dts[int(dts.size() * 0.95)] if not dts.is_empty() else 0.0
	var worst: float = dts[dts.size() - 1] if not dts.is_empty() else 0.0
	var pavg := 0.0
	for v: float in procs:
		pavg += v
	pavg /= maxf(float(procs.size()), 1.0)
	var dmax := 0.0
	var davg := 0.0
	for v: float in draws:
		davg += v
		dmax = maxf(dmax, v)
	davg /= maxf(float(draws.size()), 1.0)
	var pmax := 0.0
	for v: float in prims:
		pmax = maxf(pmax, v)
	var st1: Dictionary = dir.get("stat")
	_say("RESULT 帧 %d · 平均 %.2f ms（%.0f fps）· p95 %.2f · 最差 %.1f · 处理 %.2f ms · 绘制调用 平均 %.0f 最多 %.0f · 面数最多 %.0f · 同屏单位最多 %d" % [
			dts.size(), avg, 1000.0 / maxf(avg, 0.01), p95, worst, pavg, davg, dmax, pmax, on_screen_max])
	_say("RESULT 期间：出招 %d · 特效 %d（省掉 %d）· 修士倒下 %d · 野兽被杀 %d · 在场修士 %d · 野兽 %d" % [
			int(st1.get("casts", 0)) - int(st0.get("casts", 0)), int(st1.get("fx", 0)) - int(st0.get("fx", 0)),
			int(st1.get("fx_skip", 0)) - int(st0.get("fx_skip", 0)), int(st1.get("deaths", 0)) - int(st0.get("deaths", 0)),
			int((mobs.get("stat") as Dictionary).get("kills", 0)) - mk0, int(dir.call("alive_count")), int(mobs.call("alive_count"))])
	var nf := float(maxi(dts.size(), 1))
	_say("RESULT 每帧 CPU：修士 %.2f ms（其中放特效 %.2f）· 野兽 %.2f ms · 命中 %d / 落空 %d" % [
			float(int(st1.get("us_f", 0)) - int(st0.get("us_f", 0))) / 1000.0 / nf,
			float(int(st1.get("us_fx", 0)) - int(st0.get("us_fx", 0))) / 1000.0 / nf,
			float(int((mobs.get("stat") as Dictionary).get("us_m", 0)) - um0) / 1000.0 / nf,
			int(st1.get("land", 0)) - int(st0.get("land", 0)), int(st1.get("miss", 0)) - int(st0.get("miss", 0))])
	var vparts := []
	for key: String in ["us_brain", "us_pup", "us_body", "us_skin", "us_kit"]:
		vparts.append("%s %.2f" % [key.substr(3), float(int(st1.get(key, 0)) - int(st0.get(key, 0))) / 1000.0 / nf])
	_say("RESULT 修士画面每帧拆开（ms）：%s · 每帧摆姿势的人次 %.1f" % [" · ".join(vparts),
			float(int(st1.get("n_tick", 0)) - int(st0.get("n_tick", 0))) / nf])
	var kt: Dictionary = dir.get("kit_t")
	var kl: Array = kt.keys()
	kl.sort_custom(func(a: String, b: String) -> bool: return int(kt[a]) > int(kt[b]))
	var kparts := []
	for kn: String in kl.slice(0, 10):
		kparts.append("%s %.0f" % [kn, float(int(kt[kn])) / 1000.0])
	_say("RESULT 远处传承外形累计耗时（ms，从进场起）：%s" % " · ".join(kparts))
	# 2026-12-03 第二轮：真实格斗的各样招都放出来了没有（从进场起累计）
	var grp := {"拳脚连段": ["h_m1a", "h_m1b", "h_m1c", "h_m1r", "h_am1"],
			"飞剑连发": ["h_shot", "h_ashot"], "英雄技能": ["h_e", "h_z", "h_q", "h_r", "h_ae", "h_az", "h_aq"], "英雄觉醒/终结": ["h_awaken", "h_fin"],
			"吃传承": ["c_eat"], "传承招": ["c_e", "c_z", "c_q", "c_r", "c_m1", "c_ae", "c_az", "c_aq", "c_am1", "c_fin", "c_awaken"],
			"近身拼招": ["clash_melee"], "飞剑对波": ["clash_sword"], "瞬身追击": ["pursue"], "瞬身绕背": ["vanish"], "受身": ["tech"]}
	var gparts := []
	var gn := {}
	for gk: String in grp.keys():
		var n := 0
		for kk: String in grp[gk]:
			n += int(st1.get(kk, 0))
		gn[gk] = n
		gparts.append("%s %d" % [gk, n])
	_say("RESULT 招式分类（进场起累计）：%s" % " · ".join(gparts))
	var nfruit := 0
	var nh := {}
	for f: Node3D in dir.get("fighters"):
		if float(f.get("fruit_t")) > 0.0:
			nfruit += 1
		var hn := str(f.get("hero_id"))
		nh[hn] = int(nh.get(hn, 0)) + 1
	_say("RESULT 这会儿吃着传承的 %d 人 · 英雄分布 %s" % [nfruit, str(nh)])
	for gk: String in ["拳脚连段", "飞剑连发", "英雄技能", "传承招"]:
		_check(int(gn[gk]) > 0, "放过%s（%d）" % [gk, int(gn[gk])])
	_check(int(gn["近身拼招"]) + int(gn["飞剑对波"]) + int(gn["瞬身追击"]) + int(gn["瞬身绕背"]) > 0, "有拼招 / 追击 / 绕背这些真实格斗的来回")
	var on_mob := 0
	var hunters := 0
	var flist: Array = dir.get("fighters")
	for f: Node3D in flist:
		var fo: Variant = f.get("foe")
		if bool(f.get("hunter")):
			hunters += 1
			var nm2: Node3D = mobs.call("nearest", f.get("sp"), 400.0)
			var what := "无"
			if fo != null and is_instance_valid(fo):
				what = "主角" if fo == player else ("修士" if flist.has(fo) else "野兽")
			_say("RESULT   猎妖 %s：状态 %d · 对手 %s · 最近野兽 %.0f 米" % [str(f.get("display_name")), int(f.get("mode")), what,
					(f.get("sp") as Vector3).distance_to(nm2.global_position) if nm2 != null else -1.0])
		if fo != null and is_instance_valid(fo) and not flist.has(fo) and fo != player:
			on_mob += 1
	_say("RESULT 这会儿在打野兽的修士 %d（猎妖的 %d）· 选中野兽 %d 次 · 野兽挨打 %d 下" % [on_mob, hunters,
			int((dir.get("stat") as Dictionary).get("pick_mob", 0)), int((mobs.get("stat") as Dictionary).get("hurt", 0))])
	_check(int(st1.get("casts", 0)) - int(st0.get("casts", 0)) > 20, "AI 一直在出招")
	_check(int(dir.call("alive_count")) >= int(flist.size() * 0.65), "场上修士够多（%d / %d）" % [int(dir.call("alive_count")), flist.size()])      # 有人倒下要过一两秒才从场外飞回来
	_check(int(mobs.call("alive_count")) >= 20, "场上野兽够多")
	# 3a. 修士底下都挂着什么（每帧在跑的节点按脚本 / 类型数一数）
	var tally := {}
	var total := [0]
	_tally(dir, tally, total)
	var keys := tally.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(tally[a]) > int(tally[b]))
	var top: Array = []
	for k: String in keys.slice(0, 14):
		top.append("%s×%d" % [k, int(tally[k])])
	_say("RESULT 修士底下节点 %d 个，每帧在跑的：%s" % [int(total[0]), " · ".join(top)])
	var vt := {}
	var vtot := [0]
	if Vfx.root != null:
		_tally(Vfx.root, vt, vtot)
	var vk := vt.keys()
	vk.sort_custom(func(a: String, b: String) -> bool: return int(vt[a]) > int(vt[b]))
	var vtop: Array = []
	for k: String in vk.slice(0, 10):
		vtop.append("%s×%d" % [k, int(vt[k])])
	_say("RESULT Vfx.root 底下节点 %d 个，每帧在跑的：%s" % [int(vtot[0]), " · ".join(vtop)])
	# 3a'. 逐个计时：修士底下 / Vfx.root 底下每帧在跑的脚本节点，接管 3 秒（停掉它自己的 _process，这边逐个调、逐个计时）
	for root_nm: String in ["修士", "Vfx"]:
		var rootn: Node = dir if root_nm == "修士" else Vfx.root
		if rootn == null:
			continue
		var lst: Array = []
		_collect(rootn, lst)
		for e: Array in lst:
			if is_instance_valid(e[0]):
				(e[0] as Node).set_process(false)
		var acc := {}
		var t3 := _now()
		var nfr := 0
		while _now() - t3 < 3.0:
			_keep()
			await get_tree().process_frame
			nfr += 1
			var dtp := get_process_delta_time()
			for e: Array in lst:
				if not is_instance_valid(e[0]):
					continue
				var nd: Node = e[0]
				if not nd.is_inside_tree():
					continue
				var u0 := Time.get_ticks_usec()
				nd.call("_process", dtp)
				acc[e[1]] = int(acc.get(e[1], 0)) + Time.get_ticks_usec() - u0
		for e: Array in lst:
			if is_instance_valid(e[0]):
				(e[0] as Node).set_process(true)
		var ks := acc.keys()
		ks.sort_custom(func(a: String, b: String) -> bool: return int(acc[a]) > int(acc[b]))
		var parts: Array = []
		for k: String in ks.slice(0, 12):
			parts.append("%s %.2f" % [k, float(acc[k]) / 1000.0 / maxf(float(nfr), 1.0)])
		_say("RESULT 逐个计时（%s，ms/帧）：%s" % [root_nm, " · ".join(parts)])
	# 3b. 拆开看：逐项关掉，各量 4 秒（渲染的 CPU / GPU 时间分开报）
	var vrid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vrid, true)
	for nm: String in ["全开", "停掉修士", "只停皮肤", "只停方块身", "只停木偶画面", "全开"]:
		_toggle(level, nm, false)
		await _wait(0.6)
		var r := await _measure(4.0, vrid)
		_toggle(level, nm, true)
		_say("RESULT 拆开 %s：平均 %.2f ms · 处理 %.2f · 物理 %.2f · 渲染 CPU %.2f / GPU %.2f ms · 绘制调用 %.0f · 物体 %.0f" % [
				nm, float(r["avg"]), float(r["proc"]), float(r["phys"]), float(r["cpu"]), float(r["gpu"]), float(r["draws"]), float(r["objs"])])
	RenderingServer.viewport_set_measure_render_time(vrid, false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	preload("res://scripts/quality.gd").apply_frames()
	_check(_giant_frames == 0, "没有诀盘按原始大小（几十米）画出来（%d 帧有；看过 %d 个诀盘帧）" % [_giant_frames, _wheel_frames])
	if OS.get_cmdline_user_args().has("--bt-quick"):
		_say("RESULT（--bt-quick：只量帧时）%s" % ("通过" if _ok else "有失败项"))
		get_tree().quit()
		return
	# 4. 机位
	var views := [
		["air_a", Vector3(0.0, 24.0, 70.0), 0.0, -0.18, 11.0, true],
		["air_b", Vector3(-30.0, 30.0, 10.0), -0.9, -0.3, 12.0, true],
		["ground_a", Vector3(10.0, 0.05, 66.0), 0.4, -0.1, 8.0, false],
		["ground_b", Vector3(-20.0, 0.05, 0.0), 2.6, -0.12, 9.0, false],
	]
	for v: Array in views:
		if bool(v[5]):
			if player.st != Player.St.AIR:
				player.call("enter_air_combat")
		else:
			player.force_ground()
		player.global_position = v[1]
		player.velocity = Vector3.ZERO
		player.face_now(float(v[2]))
		cam.snap(float(v[2]), float(v[3]), float(v[4]))
		await _wait(1.4)
		await _shot(str(v[0]))
		if str(v[0]) == "air_a":
			# 景深对照：同一机位关掉景深再拍一张
			# 12-04 起景深换成了场景外的背景虚化（back_blur.gd）：对照它
			var bb0: Node = cam.cam.get_node_or_null("BackBlur")
			level.set("dof_on", false)
			if bb0 != null:
				bb0.set("on", false)
			await _wait(0.3)
			await _shot("air_a_nodof")
			level.set("dof_on", true)
			if bb0 != null:
				bb0.set("on", true)
	# 近看：找一对正在拼招 / 出招的修士，站到旁边九米拍两张（看拳脚、剑弧、飞剑、拼招）
	for i in 4:
		await _shot_fight("fight_%d" % i)
	# 野兽群：找一群最近的，站过去拍
	var nm: Node3D = mobs.call("nearest", Vector3(0.0, 0.0, 60.0), 400.0)
	if nm != null:
		player.force_ground()
		var at := nm.global_position + Vector3(6.0, 0.05, 9.0)
		at.y = 0.05
		player.global_position = at
		var tv := nm.global_position - at
		var y2 := atan2(-tv.x, -tv.z)
		player.face_now(y2)
		cam.snap(y2, -0.2, 8.0)
		await _wait(1.2)
		await _shot("mobs")
	# 主角也打几下野兽（看心得光点 / 掉血 / 死掉回池）
	var killed0 := int(level.get("kills_mob"))
	var hits := 0
	# 附近 60 米刚好没有（野兽群会走动 / 被 AI 清掉）：挪到最近的一只旁边
	var far0: Node3D = mobs.call("nearest", player.global_position, 400.0)
	if mobs.call("nearest", player.global_position, 60.0) == null and far0 != null:
		player.global_position = far0.global_position + Vector3(4.0, 0.05, 4.0)
		await _wait(0.1)
	for i in 30:
		var tgt: Node3D = mobs.call("nearest", player.global_position, 60.0)
		if tgt == null:
			break
		mobs.call("hurt", tgt, 999.0, Vector3.FORWARD, player)
		hits += 1
		await _wait(0.05)
	print("[brawl-test] 主角拍野兽 %d 下（附近 60 米有没有：%s，主角 %s，mobs.player 对不对：%s）" % [hits, str(mobs.call("nearest", player.global_position, 60.0) != null), str(player.global_position), str(mobs.get("player") == player)])
	await _wait(1.6)
	_check(int(level.get("kills_mob")) > killed0, "主角斩妖记数（%d）、心得 %.0f" % [int(level.get("kills_mob")) - killed0, float(level.get("insight_shown"))])
	# 2026-12-09：主角击败的进右上角队列（和大世界同一个 notify_feed）；手机上玩家牌在底部正中
	var nt: Control = level.get("_note")
	await _wait(0.1)
	var ntx := str(nt.call("text_of", "")) if nt != null else ""
	_check(nt != null and int(nt.get("n_pushed")) > 0 and ntx.contains("击败"), "右上角队列出了「击败」（%s，共起 %d 条）" % [ntx, int(nt.get("n_pushed")) if nt != null else 0])
	await _shot("note")
	if m.get("touch") != null:
		var pl: Control = get_tree().get_first_node_in_group("player_plate")
		var vs := pl.get_viewport_rect().size
		_check(bool(pl.get("bottom")) and pl.position.y + pl.size.y * pl.scale.y > vs.y - 20.0 and absf(pl.position.x + pl.size.x * pl.scale.x * 0.5 - vs.x * 0.5) < 2.0,
				"手机：玩家牌在底部正中（%s，屏 %s）" % [str(pl.position), str(vs)])
		var ex: Rect2 = nt.call("extent")
		_check(ex.end.x <= vs.x - 230.0, "手机：右上角队列让开「飞 / 阵」按钮列（右沿 %.0f / 屏宽 %.0f）" % [ex.end.x, vs.x])
	# 5. 倒下 → 原地再起
	player.force_ground()
	player.dead = true
	m.call("_on_player_dead")
	await _wait(3.6)
	_check(not player.dead and m.get("level") == level, "倒下后原地再起，没回主城")
	# 6. 回主城：先从场里望一眼天上的出口天窗（窗里是主城），再飞进去
	var ew: Node3D = level.get("exit_win")
	_check(ew != null, "斗法场天上有出口天窗")
	if ew != null:
		# 静态天窗还要实际飞回学院，不能仅凭视口数量推断回程正常。
		var static_exit := preload("res://scripts/hub_portal.gd").pf84_static()
		_check((ew.get_node_or_null("PortalView") == null) == static_exit, "天窗是否静态与低内存档一致")
		var wc: Vector3 = ew.call("center")
		if player.st != Player.St.AIR:
			player.call("enter_air_combat")
		# 12-08 用户：「大乱斗场景，练气期飞不出去」—— 炼气升限 25 米，天窗窗洞 33~51 米。天窗前一直往上飞，量能升到多高；远处照旧按升限
		var ri0: int = player.realm_idx
		player.set_realm(0, false)
		var tops: Array = []
		for off: Vector3 in [Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -260.0)]:
			player.global_position = Vector3(wc.x, 15.0, wc.z) + off
			var ytop := 0.0
			var tc := _now()
			while _now() - tc < 4.0:
				player.velocity.y = 30.0
				await get_tree().physics_frame
				ytop = maxf(ytop, player.global_position.y)
			tops.append(ytop)
		_check(tops[0] > wc.y + 2.0 and tops[1] < 26.0, "觉醒者飞得到天窗（窗前升到 %.1f 米，窗心 %.1f；离窗 260 米处升到 %.1f，照旧按 25 米升限）" % [tops[0], wc.y, tops[1]])
		player.set_realm(ri0, false)
		player.velocity = Vector3.ZERO
		player.global_position = wc + Vector3(0.0, -6.0, -40.0)
		player.velocity = Vector3.ZERO
		player.face_now(PI)
		cam.snap(PI, 0.08, 10.0)
		await _wait(1.0)
		await _shot("exit_window")
		_say("天窗里画了 %d 帧、副本 %d 个" % [int(ew.call("drawn")), int(ew.call("copies"))])
		player.global_position = wc + Vector3(0.0, 0.0, -8.0)
		player.face_now(PI)
		cam.snap(PI, 0.0, 9.0)
		await _wait(0.5)
		await _shot("exit_near")
		player.global_position = wc + Vector3(0.0, 0.0, -2.0)
		await get_tree().process_frame
		var tb := _now()
		while _now() - tb < 3.0 and m.get("level") != null:
			player.global_position += Vector3(0.0, 0.0, 0.6)
			player.velocity = Vector3(0.0, 0.0, 30.0)
			await get_tree().process_frame
		_check(m.get("level") == null and bool(m.call("_in_hub")), "飞进天窗回了主城（无黑场）")
		_say("回来时主角 %s（学院校门上空）" % str(player.global_position.snapped(Vector3.ONE * 0.1)))
		await _wait(0.6)
		await _shot("back")
		var bb1: Node = cam.cam.get_node_or_null("BackBlur")
		if bb1 != null:
			bb1.set("on", false)
			await _wait(0.2)
			await _shot("back_noblur")
			bb1.set("on", true)
		# 斗法场的特效有没有跟回主城（Vfx.root 是两边共用的）：列出离主角 150 米内、看得见的
		var left: Array = []
		for c: Node in Vfx.root.get_children():
			if c is Node3D and (c as Node3D).is_visible_in_tree() and (c as Node3D).global_position.distance_to(player.global_position) < 150.0:
				var sc: Script = c.get_script()
				left.append("%s%s@%s" % [c.name, ("(" + sc.resource_path.get_file() + ")") if sc != null else "", str((c as Node3D).global_position.snapped(Vector3.ONE))])
		_say("回主城后 Vfx.root 下近处可见 %d 个：%s" % [left.size(), " · ".join(left.slice(0, 30))])
		# 再进一次：已经建好、藏着的那一份（接着打），量换场的最长帧
		player.force_ground()
		# 回程有防误穿冷却，再进也从同一扇学院门的正面穿过去。
		player.global_position = under
		player.velocity = Vector3.ZERO
		await _wait(0.8)
		player.global_position = through
		player.velocity = Vector3.ZERO
		var t2 := _now()
		var re_max := 0.0
		while _now() - t2 < 10.0:
			_keep()
			await get_tree().process_frame
			re_max = maxf(re_max, get_process_delta_time() * 1000.0)
			if m.get("level") != null and not bool(m.get("_switching")):
				break
		_check(m.get("level") != null, "第二次进门（%.1f 秒，最长帧 %.1f ms）" % [_now() - t2, re_max])
	_say("RESULT %s" % ("全部通过" if _ok else "有失败项"))
	get_tree().quit()


func _tally(n: Node, out: Dictionary, total: Array) -> void:
	total[0] = int(total[0]) + 1
	if n.is_processing() or n.is_physics_processing() or n.is_processing_internal():
		var s: Script = n.get_script()
		var key := (s.resource_path.get_file() if s.resource_path != "" else "(内嵌)" + n.get_class()) if s != null else n.get_class()
		if n.is_processing_internal() and s == null:
			key += "[内部]"
		out[key] = int(out.get(key, 0)) + 1
	for c: Node in n.get_children():
		_tally(c, out, total)


func _find_script(n: Node, file: String, out: Array) -> void:
	var s: Script = n.get_script()
	if s != null and s.resource_path.ends_with(file):
		out.append(n)
	for c: Node in n.get_children():
		_find_script(c, file, out)


## 每帧跑 _process 的脚本节点（不含修士本身：它的计时在 stat.us_f 里）
func _collect(n: Node, out: Array) -> void:
	var s: Script = n.get_script()
	if s != null and n.is_processing() and n.has_method("_process") and not s.resource_path.ends_with("brawl_fighter.gd"):
		out.append([n, s.resource_path.get_file()])
	for c: Node in n.get_children():
		_collect(c, out)


## 拆开量用：关掉（on = false）/ 还原（on = true）某一项
func _toggle(level: Node, what: String, on: bool) -> void:
	var mob := bool(level.get("mobile"))
	match what:
		"关月光影子":
			var mn := level.get("moon") as DirectionalLight3D
			if not on:
				_saved["sh"] = mn.shadow_enabled
			mn.shadow_enabled = bool(_saved.get("sh", false)) if on else false
		"关辉光":
			var ev := level.get("env") as Environment
			if not on:
				_saved["gl"] = ev.glow_enabled
			ev.glow_enabled = bool(_saved.get("gl", false)) if on else false
		"藏起修士模型":
			for f: Node3D in (level.get("director").get("fighters") as Array):
				(f.get("visual") as Node3D).visible = on
		"藏起野兽":
			(level.get("mobs") as Node3D).visible = on
		"停掉特效":
			level.get("director").set("_fx_cap", (5 if mob else 10) if on else 0)
		"只停皮肤":
			for f: Node3D in (level.get("director").get("fighters") as Array):
				var hz: Node = (f.get("hero") as Node).get("skin")
				if hz != null:
					hz.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"只停方块身":
			for f: Node3D in (level.get("director").get("fighters") as Array):
				(f.get("hero") as Node).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"只停木偶画面":
			for f: Node3D in (level.get("director").get("fighters") as Array):
				(f.get("visual") as Node).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"停掉主角":
			player.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"停掉界面":
			var hd: Node = m.get("hud")
			if hd != null:
				hd.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"停掉修士":
			(level.get("director") as Node).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"停掉野兽":
			(level.get("mobs") as Node).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"停掉Vfx":
			if Vfx.root != null:
				Vfx.root.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _measure(secs: float, vrid: RID) -> Dictionary:
	var n := 0
	var sum := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var objs := 0.0
	var proc := 0.0
	var phys := 0.0
	var t0 := _now()
	while _now() - t0 < secs:
		_keep()
		await get_tree().process_frame
		n += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum += get_process_delta_time() * 1000.0
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vrid) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vrid)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		cam.yaw += get_process_delta_time() * 0.4
	var k := 1.0 / maxf(float(n), 1.0)
	return {"avg": sum * k, "cpu": cpu * k, "gpu": gpu * k, "draws": draws * k, "objs": objs * k, "proc": proc * k, "phys": phys * k}


## 在镜头视野里（视锥内、200 米内）的修士 + 野兽
func _on_screen(level: Node) -> int:
	var c3 := cam.cam
	var n := 0
	var pos := c3.global_position
	for f: Node3D in (level.get("director").get("fighters") as Array):
		if f.visible and f.global_position.distance_to(pos) < 200.0 and not c3.is_position_behind(f.global_position):
			n += 1
	for mb: Node3D in (level.get("mobs").get("live") as Array):
		if mb.visible and mb.global_position.distance_to(pos) < 200.0 and not c3.is_position_behind(mb.global_position):
			n += 1
	return n


## 每帧画之前：Vfx 根下的诀盘里，有没有看得见、却还是模型原始大小的（正常缩到 1 米左右，缩放约 0.01）
func _scan_wheels() -> void:
	var roots: Array = [m.get_node_or_null("Vfx")]
	if Vfx.root != null and is_instance_valid(Vfx.root) and not roots.has(Vfx.root):
		roots.append(Vfx.root)
	var big := false
	for r: Variant in roots:
		if r == null or not is_instance_valid(r):
			continue
		for n: Node in (r as Node).get_children():
			var wh: Variant = n.get("_wheel") if n.get_script() != null and (n.get_script() as Script).resource_path.ends_with("fj_wheel.gd") else null
			if not (wh is Node3D):
				continue
			_wheel_frames += 1
			var w3 := wh as Node3D
			if w3.is_visible_in_tree() and w3.global_basis.get_scale().x > 0.1:
				big = true
	if big:
		_giant_frames += 1
