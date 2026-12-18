extends Node
## 超能飞行自检（2026-12-14 FL-01）：`-- --flight-test[=quick]`（main.gd 的探针表挂上来：m = main，arg = 等号后面的部分）。
## 去试剑台（平地、够大），用真实输入（InputEventAction）飞：
##   手感   起飞 → 推满多久到巡航速度、极速多少、松手滑多久多远、急拐要多久转过来、侧倾多少
##   耗蓝   巡航 / 加力每秒掉多少、蓝空了掉下去、蓝不够起飞不了
##   `=city` 只跑涩谷实飞撞楼（体素城市关卡走不走得通通用接口），截图 fl_city_in / _hit / _after
##   燃烧   每个段位加力飞到头：热度、火罩档位（0 没有 / 1 气流 / 2 点燃 / 3 整团）、音爆次数、镜头拉多远（段位越高越远），各截一张（_shots/preview/fl_*.jpg）
##   起落   （FL-02）起飞：先下蹲一拍、人不离地 → 蹬地（冲击环 / 尘浪放出来）→ 冲得够猛够高；高空按落 = 俯冲砸地（哪个段位都是）、三点落地蹲住再起身；
##          低空按落 / 蓝耗尽掉下来：着地有落地反馈；半空里起飞不下蹲。截图 fl_tk_* / fl_slam_* / fl_pose_* / fl_land_*。`=impact` 只跑这一段
##   撞楼   面前摆一堵可破坏的墙（bk_house.gd）：没到段位 → 撞停；段位够但太慢 → 撞停；段位够又够快 → 撞穿；技能爆破（Destruct.blast）也打得坏
## 每项打印 [flight] 行，最后一行结论（PASS / FAIL）后退出。`=quick` 只扫四个段位。故意不写 class_name。

const T := preload("res://scripts/flight/fl_tune.gd")
const Bk := preload("res://scripts/breakable/bk.gd")
const BkHouse := preload("res://scripts/breakable/bk_house.gd")
const ImpFx := preload("res://scripts/flight/fl_impact_fx.gd")

var m: Node
var arg := ""
var player: Player
var fl: Node
var cam: CameraRig
var fails: Array = []
var _tag := ""
var _held := {}      # 正按着的动作 → 力度（隐藏窗口丢焦点时引擎会把按着的全松掉：每帧补按回去）


func _ready() -> void:
	get_tree().process_frame.connect(_on_frame)
	_run.call_deferred()


func _on_frame() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player != null and is_instance_valid(player) and not player.dead and player.melee != null:
		player.melee.hp = maxf(player.melee.hp, 60.0)
	for a: String in _held:
		if not Input.is_action_pressed(a):
			_send(a, true, float(_held[a]))


func say(s: String) -> void:
	print("[flight] " + s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## 按游戏里的时间等（长帧封顶 1/30 秒，和主角算运动用的一样）：网页档隐藏窗口帧率低时，真实时间走得比游戏快
func wait_game(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 1.0 / 30.0)


func wait_until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if bool(cond.call()):
			return true
		await get_tree().process_frame
	return bool(cond.call())


func shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "fl_" + _tag + tag)


func check(ok: bool, what: String) -> void:
	if not ok:
		fails.append(what)
		say("FAIL " + what)


func act(a: String, on: bool, strength := 1.0) -> void:
	if on:
		_held[a] = strength
	else:
		_held.erase(a)
	_send(a, on, strength)


func _send(a: String, on: bool, strength: float) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	ev.strength = strength if on else 0.0
	Input.parse_input_event(ev)


func release_all() -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right", "sprint"]:
		act(a, false)


## 回到起点（试剑台的测速长廊口，面朝 -Z 沿长廊飞：这一条上没有带碰撞的东西，也不经过「回主城」的传送门），换到第 tier 个段位，蓝回满
func reset(tier: int, s0 := 50.0) -> void:
	release_all()
	player.force_ground()
	player.set_realm(tier, false)
	player.global_position = Vector3(0.0, 0.1, -s0)
	player.velocity = Vector3.ZERO
	player.face_now(0.0)
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	player.mp = player.mp_max()
	fl.set("heat", 0.0)
	await wait(0.35)
	player.mp = player.mp_max()


func takeoff() -> bool:
	player.toggle_flight()
	var ok := await wait_until(func() -> bool: return player.st == Player.St.FLY, 2.5)
	if not ok:
		say("FAIL 没飞起来：状态「%s」蓝 %.1f / %.1f 位置 %s 在地上 %s；起飞阶段 %s 时间倍率 %.2f 暂停 %s 主角在跑 %s" % [player.state_text(), player.mp, player.mp_max(),
				str(player.global_position.snapped(Vector3.ONE * 0.1)), str(player.is_on_floor()), str((fl.get("imp") as Node).get("ph")), Engine.time_scale, str(get_tree().paused),
				str(player.can_process())])
		fails.append("起飞（段位 %d）" % player.realm_idx)
	return ok


## 沿长廊飞出去多远（米）
func along() -> float:
	return -player.global_position.z


func base() -> float:
	return float(player.realm["speed"])


func spd() -> float:
	return float(fl.call("speed"))


func stat(k: String) -> float:
	return float((fl.get("stat") as Dictionary)[k])


func _run() -> void:
	player = m.get("player")
	cam = m.get("cam")
	fl = player.flight
	if cam != null:
		cam.capture_mouse = false
	_tag = "touch_" if m.get("touch") != null else ""
	await wait(1.5)
	await wait_until(func() -> bool: return not bool(m.get("_switching")), 20.0)
	# 开机预热（main.gd 的 _boot_warm，手机 / 网页版和 --touch 才有）期间主角是停着的（PROCESS_MODE_DISABLED）：
	# 这时候直接改状态让它起飞，它会在地上干等到预热放人 —— 「起飞超时」「第一次起飞有长帧」都是这么来的假象
	if not player.can_process():
		await wait_until(func() -> bool: return player.can_process(), 90.0)
		await wait(0.8)
	if arg == "city":
		await _city()
		say("结论 PASS" if fails.is_empty() else "结论 FAIL %d 项：%s" % [fails.size(), ", ".join(fails)])
		await wait(0.3)
		get_tree().quit()
		return
	if arg == "perfboss":
		await _perf(true)
		await wait(0.3)
		get_tree().quit()
		return
	await m.call("_goto_test_hall")
	if arg == "remote":
		await wait(0.8)
		await _remote()
		say("结论 PASS" if fails.is_empty() else "结论 FAIL %d 项：%s" % [fails.size(), ", ".join(fails)])
		await wait(0.3)
		get_tree().quit()
		return
	if arg == "impact" or arg == "seq" or arg == "perf" or arg == "dash" or arg == "look" or arg == "cold":
		await wait(0.8)
		if arg == "perf":
			await _perf(false)
		elif arg == "cold":
			await _cold()
		elif arg == "look":
			await _tiers()      # 只看各段位飞行时身周的光（FL-04）：五个段位各三张
		elif arg == "dash":
			await _dash_slam()
		elif arg == "seq":
			await _seq_run()
		else:
			await _impact(false)
		say("结论 PASS" if fails.is_empty() else "结论 FAIL %d 项：%s" % [fails.size(), ", ".join(fails)])
		release_all()
		await wait(0.3)
		get_tree().quit()
		return
	await wait(0.8)
	var in_hall := (m.get("_hall_root") as Node).process_mode != Node.PROCESS_MODE_DISABLED
	say("开机：hero=%s 段位 %d 巡航 %.0f 加力 ×%.2f 蓝 %.0f/%.0f；场地 %s（活动范围 ±%.0f）" % [player.hero_id, player.realm_idx, base(), float(player.realm["boost"]),
			player.mp, player.mp_max(), "试剑台" if in_hall else "没进试剑台（还在主城）", player.bound])
	check(in_hall, "进试剑台")
	await _impact(arg == "quick")
	await _dash_slam()
	await _feel()
	await _mana()
	await _tiers()
	await _ram()
	if fails.is_empty():
		say("结论 PASS")
	else:
		say("结论 FAIL %d 项：%s" % [fails.size(), ", ".join(fails)])
	release_all()
	await wait(0.4)
	get_tree().quit()


# ---------- 起飞蹬地 / 落地砸地（FL-02）----------

func imp_stat(k: String) -> float:
	return float(((fl.get("imp") as Node).get("stat") as Dictionary)[k])


func _impact(quick: bool) -> void:
	var imp := fl.get("imp") as Node
	var tiers: Array = [0, 4] if quick else [0, 2, 5, 8]
	for ti: int in tiers:
		await reset(ti)
		var nm := str(player.realm["name"])
		var y0 := player.global_position.y
		var n0 := ImpFx.count
		var tk0 := imp_stat("takeoffs")
		# —— 起飞：下蹲 → 蹬地 → 冲上去
		player.toggle_flight()
		check(player.st == Player.St.TAKEOFF and int(imp.get("ph")) == 1, "%s 按飞先下蹲蓄力（状态 %d 阶段 %d）" % [nm, player.st, int(imp.get("ph"))])
		var sq_max := 0.0
		var lift := 0.0
		var t0 := Time.get_ticks_msec()
		while int(imp.get("ph")) == 1 and Time.get_ticks_msec() - t0 < 3000:
			await get_tree().process_frame
			if int(imp.get("ph")) == 1:
				sq_max = maxf(sq_max, float(imp.call("squash", 0.0)))
				lift = maxf(lift, player.global_position.y - y0)
		check(int(imp.get("ph")) == 2, "%s 下蹲完蹬地" % nm)
		check(sq_max > 0.5 and lift < 0.15, "%s 下蹲时身子压低、人不离地：压低 %.2f 离地 %.2f" % [nm, sq_max, lift])
		check(imp_stat("takeoffs") == tk0 + 1.0 and ImpFx.count >= n0 + 2, "%s 蹬地放出冲击环和尘浪：%d 圈" % [nm, ImpFx.count - n0])
		await get_tree().process_frame
		await get_tree().process_frame
		await shot("tk_t%d" % ti)
		await wait_until(func() -> bool: return player.st != Player.St.TAKEOFF, 4.0)
		var t_crouch := imp_stat("t_crouch")
		var t_rise := imp_stat("t_rise")
		var rose := player.global_position.y - y0
		var want_h := float(player.realm["rise"]) + T.TK_RISE_ADD
		var vy := imp_stat("vy_top")
		say("起飞 %s：下蹲 %.2f 秒（压低 %.2f），蹬出去最快 %.0f m/s，%.2f 秒冲高 %.1f 米（该冲 %.1f），转入飞行时 %.1f m/s" % [nm, t_crouch, sq_max, vy, t_rise, rose,
				want_h, spd()])
		check(player.st == Player.St.FLY, "%s 冲完转入飞行" % nm)
		check(absf(t_crouch - T.TK_CROUCH) < 0.1, "%s 下蹲时长：%.2f" % [nm, t_crouch])
		check(rose > want_h * 0.8 and rose < want_h * 1.15, "%s 冲的高度：%.1f / %.1f" % [nm, rose, want_h])
		check(vy > want_h / T.TK_RISE * 2.4, "%s 蹬出去先猛后缓（最快 %.0f，平均 %.0f）" % [nm, vy, want_h / T.TK_RISE])
		check(t_rise < 0.45, "%s 冲上去不拖：%.2f 秒" % [nm, t_rise])
		await wait(0.5)
		# —— 高空按落：俯冲砸地（哪个段位都是）
		player.global_position.y = y0 + 14.0
		await wait(0.2)
		var sl0 := imp_stat("slams")
		n0 = ImpFx.count
		player.toggle_flight()
		check(player.st == Player.St.DIVE, "%s 高空按落 = 俯冲砸地" % nm)
		await wait_game(0.2)
		await shot("dive_t%d" % ti)
		await wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
		check(imp_stat("slams") == sl0 + 1.0 and ImpFx.count >= n0 + 3, "%s 砸地放出冲击环和尘浪：%d 圈" % [nm, ImpFx.count - n0])
		await get_tree().process_frame
		await get_tree().process_frame
		await shot("slam_t%d" % ti)
		var sq_slam := float(imp.call("squash", player._slam_squash()))
		say("砸地 %s：力度 %.2f，触地后压低 %.2f" % [nm, imp_stat("slam_pow"), sq_slam])
		check(sq_slam > 0.5, "%s 砸地后三点落地蹲住：%.2f" % [nm, sq_slam])
		await wait_game(T.SLAM_UP + 0.25)
		check(player.st == Player.St.GROUND and absf(float(imp.call("squash", 0.0))) < 0.02, "%s 蹲完站直：%.2f" % [nm, float(imp.call("squash", 0.0))])
	# —— 姿势截图（侧前方近景，把时间放到极慢再拍）：下蹲蓄力 / 蹬出去拉长 / 三点落地
	if DisplayServer.get_name() != "headless":
		await reset(4)
		cam.snap(PI * 0.62, -0.08, 4.2)
		await wait(0.2)
		player.toggle_flight()
		await wait_game(0.13)
		Engine.time_scale = 0.02
		await get_tree().process_frame
		await get_tree().process_frame
		await shot("pose_crouch")
		Engine.time_scale = 1.0
		await wait_until(func() -> bool: return int(imp.get("ph")) == 2, 2.0)
		await wait(0.12)
		Engine.time_scale = 0.02
		await get_tree().process_frame
		await shot("pose_rise")
		Engine.time_scale = 1.0
		await wait_until(func() -> bool: return player.st == Player.St.FLY, 3.0)
		await wait(0.4)
		player.toggle_flight()
		await wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
		await wait(0.32)
		Engine.time_scale = 0.02
		cam.snap(PI * 0.62, -0.08, 4.2)
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		await shot("pose_land")
		Engine.time_scale = 1.0
		await wait(1.6)
		# 等尘浪散了，把三点落地的姿势单独摆出来从两个角度看清手脚
		Engine.time_scale = 0.02
		imp.set("_land_three", true)
		imp.set("_land_amp", 1.0)
		imp.set("_land_hold", T.SLAM_HOLD)
		imp.set("_land_dur", T.SLAM_UP)
		imp.set("_land_t", 0.1)
		cam.snap(PI * 0.5, -0.2, 3.6)
		for i in 4:
			await get_tree().process_frame
		await shot("pose_land_side")
		cam.snap(PI * 0.85, -0.25, 3.6)
		for i in 3:
			await get_tree().process_frame
		await shot("pose_land_front")
		Engine.time_scale = 1.0
		await wait(0.8)
	# —— 低空按落 / 脱力掉下来：着地有反馈（用最低段位）
	await reset(0)
	var y1 := player.global_position.y
	if await takeoff():
		await wait(0.4)
		player.global_position.y = y1 + 0.8
		await wait(0.1)
		var l0 := imp_stat("lands")
		player.toggle_flight()
		check(player.st == Player.St.GROUND, "低空按落不俯冲，直接落下")
		await wait_until(func() -> bool: return imp_stat("lands") > l0, 2.0)
		say("低空落下：落地 %d 次，轻重 %.2f" % [int(imp_stat("lands") - l0), imp_stat("land_k")])
		check(imp_stat("lands") == l0 + 1.0 and imp_stat("land_k") < 0.5, "低空落下有一下轻的落地反馈")
	await reset(0)
	if await takeoff():
		await wait(0.4)
		player.global_position.y = y1 + 12.0
		await wait(0.1)
		var l1 := imp_stat("lands")
		player.flight_drop()
		await wait_until(func() -> bool: return imp_stat("lands") > l1, 4.0)
		await get_tree().process_frame
		await shot("land_t0")
		say("脱力从 12 米掉下来：轻重 %.2f" % imp_stat("land_k"))
		check(imp_stat("lands") == l1 + 1.0 and imp_stat("land_k") > 0.6, "从高处掉下来是重的落地反馈")
	# —— 半空里起飞：不下蹲，当场蹬
	await reset(0)
	player.jump()
	await wait_game(0.25)
	if not player.is_on_floor():
		player.toggle_flight()
		check(player.st == Player.St.TAKEOFF and int(imp.get("ph")) == 2, "半空里起飞不下蹲（阶段 %d）" % int(imp.get("ph")))
		await wait_until(func() -> bool: return player.st == Player.St.FLY, 2.0)
		check(player.st == Player.St.FLY, "半空里起飞能飞起来")
	else:
		say("（没跳起来，半空起飞这项没测）")
	player.force_ground()
	await wait(0.3)


## 连拍：从现在起每帧抓一张画面，抓 n 张，拼成一张图（每行 cols 张）存到 _shots/preview/fl_seq_<tag>.jpg —— 看起飞 / 砸地那半秒里一帧一帧是什么样
func seq(tag: String, n: int, cols := 6) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var frames: Array = []
	for i in n:
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.resize(400, 225, Image.INTERPOLATE_BILINEAR)
		im.convert(Image.FORMAT_RGB8)
		frames.append(im)
	var rows := int(ceil(float(frames.size()) / float(cols)))
	var sheet := Image.create(400 * cols, 225 * rows, false, Image.FORMAT_RGB8)
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(0, 0, 400, 225), Vector2i((i % cols) * 400, (i / cols) * 225))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	sheet.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/fl_seq_%s%s.jpg" % [_tag, tag]), 0.82)


## `=seq`：起飞 / 俯冲砸地 / 半空起飞各连拍一组（觉醒者 + 领域者）
func _seq_run() -> void:
	for ti: int in [0, 4]:
		await reset(ti)
		player.toggle_flight()
		await seq("tk_t%d" % ti, 24)
		await wait_until(func() -> bool: return player.st == Player.St.FLY, 3.0)
		await wait(0.5)
		player.global_position.y += 6.0
		await wait(0.2)
		player.toggle_flight()
		await seq("slam_t%d" % ti, 30)
		await wait(1.5)
	await reset(0)
	player.jump()
	await wait_game(0.22)
	player.toggle_flight()
	await seq("tkair_t0", 18)
	await wait(1.0)
	player.force_ground()


# ---------- 砸地的伤害 / 击退、闪现和冲刺的新画面（FL-03，`=dash` 单跑）----------

func _dummy(at: Vector3, kind: int) -> EnemyDummy:
	var d := EnemyDummy.new()
	d.kind = kind
	d.max_hp = 1.0e9
	d.hp = 1.0e9
	(m.get("_hall_root") as Node).add_child(d)
	d.global_position = at
	d.home = d.position
	return d


## 残影数（Vfx.root 下新挂的带 "mat" 的节点）从现在开始数
func ghosts_from_now() -> void:
	if Vfx.root != null and not Vfx.root.child_entered_tree.is_connected(_on_fx_child):
		Vfx.root.child_entered_tree.connect(_on_fx_child)
	_ghost_n = 0


func _dash_slam() -> void:
	# --- 砸地冲击波：近的、边上的挨打并被震开；远的、头顶上的不挨 ---
	await reset(4)
	var o := player.global_position
	var near := _dummy(o + Vector3(2.2, 0.0, 0.6), 1)
	var mid := _dummy(o + Vector3(-3.8, 0.0, -0.8), 1)
	var far := _dummy(o + Vector3(14.0, 0.0, 0.0), 1)
	var high := _dummy(o + Vector3(0.5, 11.0, 0.5), 1)
	await wait(0.3)
	if await takeoff():
		await wait(0.5)
		# 起飞是带着冲势飞出去的：停稳了，把桩挪到正下方周围再砸
		player.velocity = Vector3.ZERO
		await wait(0.3)
		player.velocity = Vector3.ZERO
		var g := Vector3(player.global_position.x, o.y, player.global_position.z)
		near.global_position = g + Vector3(2.2, 0.0, 0.6)
		mid.global_position = g + Vector3(-3.8, 0.0, -0.8)
		far.global_position = g + Vector3(14.0, 0.0, 0.0)
		high.global_position = g + Vector3(0.5, 16.0, 0.5)
		for d: EnemyDummy in [near, mid, far, high]:
			d.home = d.position
		await get_tree().process_frame
		var n0 := int(imp_stat("slams"))
		player.toggle_flight()
		await wait_until(func() -> bool: return int(imp_stat("slams")) > n0, 3.0)
		var r := imp_stat("slam_r")
		var hit_near := 1.0e9 - near.hp
		var hit_mid := 1.0e9 - mid.hp
		say("砸地冲击波（领域者）：范围 %.1f 米，震到 %d 个，总伤害 %.0f（段位基础伤害 %.0f）；近桩 −%.0f 击退 %.1f 米/秒（往上 %.1f），中桩 −%.0f，远桩 −%.0f，头顶桩 −%.0f" % [r,
				int(imp_stat("slam_hits")), imp_stat("slam_dmg"), float(player.realm["dmg"]), hit_near, near.velocity().length(), near.velocity().y, hit_mid,
				1.0e9 - far.hp, 1.0e9 - high.hp])
		check(r > 4.0 and r < 9.0, "砸地范围 %.1f 米" % r)
		check(hit_near > 0.0 and hit_mid > 0.0, "范围里的两个桩都挨了砸地")
		check(int(imp_stat("slam_hits")) >= 2, "砸地震到的个数 %d" % int(imp_stat("slam_hits")))
		check(far.hp >= 1.0e9 and high.hp >= 1.0e9, "范围外 / 头顶上的桩没挨")
		var kv := near.velocity()
		check(kv.length() > 8.0 and kv.y > 2.0 and kv.dot((near.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)) > 0.0,
				"近桩被往外上方震开：%s" % str(kv.snapped(Vector3.ONE * 0.1)))
		await wait(0.12)
		await shot("slam_hit")
		await wait(1.0)
	# 自己掉下来的落地不伤人
	await reset(4)
	var hp0 := near.hp
	if await takeoff():
		player.global_position.y = 1.0      # 低空（不到俯冲的高度）按落 = 直接掉下去
		await wait(0.05)
		var l0 := int(imp_stat("lands"))
		player.flight_drop()
		await wait_until(func() -> bool: return int(imp_stat("lands")) > l0 or player.st == Player.St.GROUND, 2.0)
		await wait(0.2)
		check(near.hp >= hp0, "自己掉下来的落地不伤人")
	for d: EnemyDummy in [near, mid, far, high]:
		d.queue_free()
	await wait(0.2)
	# --- 闪现：哪个段位、地上空中都不留残影、不藏人形 ---
	for tier: int in [0, 4]:
		await reset(tier)
		ghosts_from_now()
		var d0 := int(stat("dashes"))
		act("move_forward", true)
		await wait(0.15)
		var ok := player.blink()
		await wait(0.03)
		check(ok and player.visual.visible, "地面闪避（段位 %d）闪出去了、人形看得见" % tier)
		if tier == 4:
			await shot("dash_ground")
		await wait(0.5)
		check(int(stat("dashes")) == d0 + 1 and _ghost_n == 0, "地面闪避（段位 %d）走新画面、残影 %d 道" % [tier, _ghost_n])
		act("move_forward", false)
		# 起飞下蹲时按住「闪」：不当场闪现，飞起来接着就是加力
		await reset(tier)
		ghosts_from_now()
		player.toggle_flight()
		await wait(0.04)
		act("move_forward", true)
		act("sprint", true)
		await wait(0.08)
		check(player.st == Player.St.TAKEOFF and not player.is_dashing(), "起飞下蹲时按住闪不会当场闪现（段位 %d，状态 %s）" % [tier, player.state_text()])
		await wait_until(func() -> bool: return player.st == Player.St.FLY, 2.0)
		await wait(0.7)
		check(player.st == Player.St.FLY and bool(fl.get("burn")), "按住闪起飞，飞起来就在加力（段位 %d）" % tier)
		act("sprint", false)
		await wait(0.3)
		# 飞行中闪现
		d0 = int(stat("dashes"))
		var cap := float(T.tier(tier)["heat"])
		ok = player.blink()
		await wait(0.04)
		var h1 := float(fl.get("heat"))
		check(ok and player.visual.visible, "飞行中闪现（段位 %d）闪出去了、人形看得见" % tier)
		check(h1 >= minf(cap, T.DASH_HEAT) - 0.08, "飞行闪现身前顶起气浪 / 火：热度 %.2f（上限 %.2f）" % [h1, cap])
		if tier == 4:
			await shot("dash_fly")
		await wait(0.5)
		check(player.st == Player.St.FLY and int(stat("dashes")) == d0 + 1 and _ghost_n == 0, "飞行闪现后还在飞、残影 %d 道（段位 %d）" % [_ghost_n, tier])
		act("move_forward", false)
		player.force_ground()
		await wait(0.3)
	# --- 空战：闪现、长按闪冲刺（旁边有对手 = 空战拳脚的自由冲刺）都不留残影 ---
	await reset(4)
	var foe := _dummy(player.global_position + Vector3(0.0, 3.0, -9.0), 1)
	if player.enter_air_combat():
		await wait(0.9)
		ghosts_from_now()
		act("move_forward", true)
		# 2026-12-15：闪现冲完以后光还亮着的那半秒，方向要留在闪现的方向上 —— 原来掉回「上一次飞行的朝向」（这里故意摆成朝右），每次冲完身前的光都甩一下
		fl.set("_dir", Vector3.RIGHT)
		var ok2 := player.blink()
		await wait_until(func() -> bool: return float(player.get("_dash_left")) <= 0.0, 1.0)
		await wait(0.12)
		var fxd: Vector3 = fl.get("_fx_dir")
		var dd: Vector3 = player.get("_dash_dir")
		check(float(fl.get("heat")) > 0.05 and fxd.dot(dd) > 0.95, "空战闪现冲完，身前的光还朝着闪现的方向：热度 %.2f，夹角 %.0f 度" % [float(fl.get("heat")), rad_to_deg(fxd.angle_to(dd))])
		await wait(0.3)
		check(ok2 and player.visual.visible and _ghost_n == 0, "空战闪现：人形看得见、残影 %d 道" % _ghost_n)
		act("sprint", true)
		await wait(0.5)
		await shot("dash_air")
		await wait(0.7)
		check(_ghost_n == 0, "空战里按住闪冲刺 1.2 秒：残影 %d 道" % _ghost_n)
		act("sprint", false)
		act("move_forward", false)
		# 自由冲刺的画面接口：热度顶起来、不拍残影
		fl.set("heat", 0.0)
		for i in 12:
			fl.call("air_dash", Vector3(0.0, 0.0, -30.0), 0.016)
			await get_tree().process_frame
		check(float(fl.get("heat")) > 0.05 and _ghost_n == 0, "空战自由冲刺的画面：热度 %.2f、残影 %d 道" % [float(fl.get("heat")), _ghost_n])
		fl.set("_dir", Vector3.RIGHT)
		await wait(0.3)      # 冲刺停了 0.3 秒：光还没灭，方向不许掉回 _dir
		var fxd2: Vector3 = fl.get("_fx_dir")
		check(float(fl.get("heat")) > 0.05 and fxd2.dot(Vector3.FORWARD) > 0.95, "空战自由冲刺停下后，身前的光还朝着冲刺的方向：热度 %.2f，夹角 %.0f 度" % [float(fl.get("heat")), rad_to_deg(fxd2.angle_to(Vector3.FORWARD))])
	else:
		check(false, "进空战")
	foe.queue_free()
	player.force_ground()
	await wait(0.4)
	# --- 残影的新做法：带骨骼的网格不再烘 ---
	var b0 := Vfx.ghost_bakes
	var s0 := Vfx.ghost_skels
	Vfx.body_ghost(player.visual, Color(0.6, 0.8, 1.0), 0.4, 0.2)
	var skinned := 0
	for n in player.visual.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).skin != null and (n as MeshInstance3D).is_visible_in_tree():
			skinned += 1
	check(Vfx.ghost_bakes == b0 and (skinned == 0 or Vfx.ghost_skels == s0 + 1), "残影照抄骨架、不烘网格（带骨骼网格 %d 个，配骨架 %d 份，烘 %d 次）" % [skinned,
			Vfx.ghost_skels - s0, Vfx.ghost_bakes - b0])
	await wait(0.4)


# ---------- 冲刺 / 闪现的帧耗时（`=perf` 试剑台 / `=perfboss` 配 tt_boss_test.tscn，都配 --disable-vsync）----------

var _ghost_n := 0      # Vfx.root 下新挂的人形残影数（_perf 里接 child_entered_tree 数的）
var _slow: Array = []  # 这一段里超 25 毫秒的帧：「第几秒:多少毫秒」


func _on_fx_child(n: Node) -> void:
	if n.has_meta("mat"):
		_ghost_n += 1


## 量 sec 秒（真实时间）里每帧多久：返回 [平均毫秒, p95, 最长, 超过 25 毫秒的帧数, 帧数]。期间每帧调一次 each（可空）
func frames(sec: float, each := Callable()) -> Array:
	var ts: Array = []
	_slow = []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(sec * 1e6):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) * 0.001
		ts.append(ms)
		if ms > 25.0 and _slow.size() < 8:
			_slow.append("%.2f秒:%.0f" % [float(now - t0) * 1e-6, ms])
		last = now
		if each.is_valid():
			each.call()
	ts.sort()
	var sum := 0.0
	var slow := 0
	for t: float in ts:
		sum += t
		if t > 25.0:
			slow += 1
	var n := maxi(ts.size(), 1)
	return [sum / float(n), float(ts[int(float(n - 1) * 0.95)]), float(ts[n - 1]), slow, n]


func _perf_line(what: String, r: Array, extra := "") -> void:
	say("帧耗时 %s：平均 %.1f 毫秒 / p95 %.1f / 最长 %.1f，超 25 毫秒 %d 帧（共 %d 帧）%s%s" % [what, float(r[0]), float(r[1]), float(r[2]), int(r[3]), int(r[4]), extra,
			("；慢帧 " + ", ".join(_slow)) if not _slow.is_empty() else ""])


## Vfx.root 下面现在挂着多少个节点（残影 / 特效都挂这儿）
func fx_nodes() -> int:
	return Vfx.root.get_child_count() if Vfx.root != null and is_instance_valid(Vfx.root) else 0


func _perf(boss: bool) -> void:
	if boss:
		# Boss 场（tt_boss_test.tscn）：等关卡建好、人送到塔底、龙登场开打
		await wait_until(func() -> bool:
			var l: Variant = m.get("level")
			return l is Node and (l as Node).has_method("boss_point") and not bool(m.get("_switching")), 120.0)
		await wait(14.0)
		release_all()
		player.mp = player.mp_max()
	else:
		await reset(4)
		await wait(1.0)
	if Vfx.root != null and not Vfx.root.child_entered_tree.is_connected(_on_fx_child):
		Vfx.root.child_entered_tree.connect(_on_fx_child)
	var meshes := 0
	var skinned := 0
	for n in player.visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			meshes += 1
			if mi.skin != null:
				skinned += 1
	say("场景「%s」段位 %d 英雄「%s」：身上可见网格 %d 个（带骨骼 %d 个）" % ["Boss 场" if boss else "试剑台", player.realm_idx, player.hero_id, meshes, skinned])
	var r: Array = await frames(2.5)
	_perf_line("站着不动（底）", r)
	# 残影本身多贵：隔几帧拍一道、拍 12 道，只算拍的那一下（照抄骨架的新办法 / 烘网格的老办法各量一遍）
	for mode in 2:
		Vfx.ghost_skin = mode == 0
		var cost := 0.0
		var worst := 0.0
		var b0 := Vfx.ghost_bakes
		var s0 := Vfx.ghost_skels
		for i in 12:
			await wait(0.16)
			var u0 := Time.get_ticks_usec()
			Vfx.body_ghost(player.visual, Color(0.6, 0.8, 1.0), 0.4, 0.2)
			var ms := float(Time.get_ticks_usec() - u0) * 0.001
			cost += ms
			worst = maxf(worst, ms)
		say("Vfx.body_ghost（%s）一道平均 %.2f 毫秒、最慢 %.2f（12 道；配骨架 %d 份、烘网格 %d 次）" % ["照抄骨架" if mode == 0 else "烘网格", cost / 12.0, worst,
				Vfx.ghost_skels - s0, Vfx.ghost_bakes - b0])
	Vfx.ghost_skin = true
	if not boss:
		# 两种做法摆在主角两边对照：右边照抄骨架，左边烘网格 —— 姿势、大小、位置应该一样
		var ga := Vfx._ghost_node(player.visual, Color(0.5, 0.8, 1.0), 0.9, player.global_position)
		ga.global_position += Vector3(1.4, 0.0, 0.0)
		Vfx.ghost_skin = false
		var gb := Vfx._ghost_node(player.visual, Color(1.0, 0.7, 0.4), 0.9, player.global_position)
		gb.global_position += Vector3(-1.4, 0.0, 0.0)
		Vfx.ghost_skin = true
		cam.snap(PI, CameraRig.PITCH_DEFAULT, 5.0)
		await wait(0.3)
		await shot("ghost_ab")
		ga.queue_free()
		gb.queue_free()
		# 再来一张动起来的姿势（空战疾行：前倾、双臂后掠）
		player.enter_air_combat()
		await wait(0.8)
		act("move_forward", true)
		act("sprint", true)
		await wait(0.9)
		ga = Vfx._ghost_node(player.visual, Color(0.5, 0.8, 1.0), 0.9, player.global_position)
		Vfx.ghost_skin = false
		gb = Vfx._ghost_node(player.visual, Color(1.0, 0.7, 0.4), 0.9, player.global_position)
		Vfx.ghost_skin = true
		var at := player.global_position
		act("sprint", false)
		act("move_forward", false)
		player.force_ground()
		await reset(4)
		ga.global_position = player.global_position + Vector3(1.4, 1.0, 0.0)
		gb.global_position = player.global_position + Vector3(-1.4, 1.0, 0.0)
		cam.snap(PI, CameraRig.PITCH_DEFAULT, 5.0)
		await wait(0.3)
		await shot("ghost_ab2")
		ga.queue_free()
		gb.queue_free()
		cam.snap(0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await wait(1.0)
	var peak := [0]
	var each := func() -> void: peak[0] = maxi(int(peak[0]), fx_nodes())
	var n_blink := [0]
	var t_last := [0]
	var blink_each := func() -> void:
		peak[0] = maxi(int(peak[0]), fx_nodes())
		if Time.get_ticks_msec() - int(t_last[0]) > 380:
			t_last[0] = Time.get_ticks_msec()
			player.dash_n = Player.DASH_MAX
			if player.blink():
				n_blink[0] = int(n_blink[0]) + 1
	# 空战疾行（Boss 战里全程是这个状态）：按住前 + 闪 3 秒，跑两遍（第一遍带「头一回」的开销）
	if player.st != Player.St.AIR:
		player.enter_air_combat()
		await wait(0.8)
	for pass_i in 2:
		peak[0] = 0
		act("move_forward", true)
		act("sprint", true)
		await wait(0.3)
		_ghost_n = 0
		r = await frames(3.0, each)
		_perf_line("空战疾行 3 秒（第 %d 遍）" % (pass_i + 1), r, "；特效节点最多 %d 个，残影 %d 道" % [int(peak[0]), _ghost_n])
		act("sprint", false)
		act("move_forward", false)
		await wait(0.6)
	# 空战闪现
	peak[0] = 0
	_ghost_n = 0
	act("move_forward", true)
	r = await frames(3.2, blink_each)
	_perf_line("空战闪现 %d 次" % int(n_blink[0]), r, "；特效节点最多 %d 个，残影 %d 道" % [int(peak[0]), _ghost_n])
	act("move_forward", false)
	await wait(0.5)
	# 飞行：加力 3 秒 + 闪现
	if not boss:
		player.force_ground()
		await reset(4)
	else:
		player.force_ground()
		await wait(0.4)
	if await takeoff():
		act("move_forward", true)
		await wait(0.6)
		act("sprint", true)
		peak[0] = 0
		_ghost_n = 0
		r = await frames(3.0, each)
		_perf_line("飞行加力 3 秒", r, "；特效节点最多 %d 个，残影 %d 道" % [int(peak[0]), _ghost_n])
		act("sprint", false)
		await wait(0.4)
		peak[0] = 0
		n_blink[0] = 0
		_ghost_n = 0
		r = await frames(3.2, blink_each)
		_perf_line("飞行中闪现 %d 次" % int(n_blink[0]), r, "；特效节点最多 %d 个，残影 %d 道" % [int(peak[0]), _ghost_n])
		act("move_forward", false)
	player.force_ground()
	await wait(0.5)


# ---------- 手感 ----------

func _feel() -> void:
	await reset(4)
	var b := base()
	check(await takeoff(), "起飞（领域者）")
	check(player.visual.visible, "飞行中人形看得见")
	await wait(0.7)
	var v_launch := spd()
	act("move_forward", true)
	var t0 := Time.get_ticks_msec()
	var samples: Array = []
	var reached := false
	for i in 300:
		await get_tree().process_frame
		var t := float(Time.get_ticks_msec() - t0) * 0.001
		if samples.size() < 8 and t >= 0.25 * float(samples.size() + 1):
			samples.append("%.0f" % spd())
		if spd() >= b * 0.95:
			reached = true
			break
	var t95 := float(Time.get_ticks_msec() - t0) * 0.001
	await wait(1.0)
	var top := spd()
	say("手感：起飞冲出 %.0f m/s；推满 %.2f 秒到巡航的 95%%（每 0.25 秒：%s）；巡航 %.1f / %.0f" % [v_launch, t95, " ".join(samples), top, b])
	check(reached and t95 > 0.35 and t95 < 2.5, "加速有过程（0.35 ~ 2.5 秒到巡航）：%.2f" % t95)
	check(absf(top - b) < b * 0.06, "巡航速度 = 段位速度：%.1f / %.0f" % [top, b])
	check(float(fl.get("pose_k")) > 0.9, "高速时是趴平的飞行姿势：pose_k %.2f" % float(fl.get("pose_k")))
	# 急拐：镜头一下子转 90°，看多久转过来、侧倾多少、掉了多少速
	var yaw0 := cam.yaw
	cam.yaw = yaw0 + PI * 0.5
	t0 = Time.get_ticks_msec()
	var bank_max := 0.0
	var v_min := top
	var turned := false
	for i in 400:
		await get_tree().process_frame
		bank_max = maxf(bank_max, absf(float(fl.get("bank"))))
		v_min = minf(v_min, spd())
		var hv := Vector3(player.velocity.x, 0.0, player.velocity.z)
		if hv.length() > 1.0 and hv.normalized().dot(cam.flat_forward()) > 0.985:
			turned = true
			break
	var t_turn := float(Time.get_ticks_msec() - t0) * 0.001
	say("急拐 90°：%.2f 秒转过来，最大侧倾 %.0f°，途中最低 %.0f m/s" % [t_turn, rad_to_deg(bank_max), v_min])
	check(turned and t_turn > 0.25 and t_turn < 3.0, "高速拐弯要画弧线（0.25 ~ 3 秒）：%.2f" % t_turn)
	check(bank_max > 0.12, "拐弯时身体侧倾：%.2f 弧度" % bank_max)
	await shot("bank")
	cam.yaw = yaw0
	await wait(1.6)
	# 加力
	act("sprint", true)
	await wait(2.2)
	var top_b := spd()
	var bst := float(player.realm["boost"])
	say("加力：%.1f m/s（巡航 %.0f × %.2f = %.0f），热度 %.2f，状态「%s」" % [top_b, b, bst, b * bst, float(fl.get("heat")), player.state_text()])
	check(top_b > b * (1.0 + (bst - 1.0) * 0.7), "长按闪 = 加力，比巡航快：%.1f" % top_b)
	check(bool(fl.get("burn")), "加力标志")
	act("sprint", false)
	# 松手滑行
	act("move_forward", false)
	var p0 := player.global_position
	var v0 := spd()
	t0 = Time.get_ticks_msec()
	var v_half := 0.0
	var stopped := false
	for i in 900:
		await get_tree().process_frame
		var t2 := float(Time.get_ticks_msec() - t0) * 0.001
		if v_half == 0.0 and t2 >= 0.5:
			v_half = spd()
		if spd() < 2.0:
			stopped = true
			break
	var t_stop := float(Time.get_ticks_msec() - t0) * 0.001
	say("松手：从 %.0f m/s 滑 %.2f 秒 / %.0f 米收到悬停（0.5 秒时还有 %.0f m/s）" % [v0, t_stop, player.global_position.distance_to(p0), v_half])
	check(stopped and t_stop > 0.6 and t_stop < 6.0, "松手有惯性（0.6 ~ 6 秒滑停）：%.2f" % t_stop)
	check(player.st == Player.St.FLY, "滑停后悬停在空中")
	# 悬停档：左右平移
	act("move_right", true, 0.25)
	await wait(0.6)
	var side := player.velocity.normalized().dot(cam.global_basis.x)
	act("move_right", false)
	say("悬停档向右平移：速度方向和镜头右方的夹角余弦 %.2f，%.1f m/s" % [side, spd()])
	check(side > 0.9, "慢速能直接横移：%.2f" % side)
	await wait(0.5)
	player.toggle_flight()      # 俯冲砸地
	check(player.st == Player.St.DIVE, "飞行中按飞 = 俯冲砸地")
	await wait(0.12)
	check(player.visual.visible, "俯冲中人形看得见")
	await shot("dive")
	await wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
	await wait(0.6)


# ---------- 耗蓝 ----------

func _mana() -> void:
	await reset(3)
	var mm := player.mp_max()
	var mp0 := player.mp
	await takeoff()
	var paid := (mp0 - player.mp) / mm
	act("move_forward", true)
	await wait(1.6)
	var a := player.mp
	await wait(2.0)
	var cruise := (a - player.mp) / mm / 2.0
	act("sprint", true)
	await wait(1.2)
	a = player.mp
	await wait(2.0)
	var burn := (a - player.mp) / mm / 2.0
	act("sprint", false)
	act("move_forward", false)
	await wait(2.5)
	a = player.mp
	await wait(2.0)
	var hover := (a - player.mp) / mm / 2.0
	say("耗蓝（占蓝条）：起飞 %.1f%%，巡航 %.2f%%/秒（约 %.0f 秒飞空），加力 %.2f%%/秒（约 %.0f 秒），悬停 %.2f%%/秒" % [paid * 100.0, cruise * 100.0,
			1.0 / maxf(cruise, 1e-4), burn * 100.0, 1.0 / maxf(burn, 1e-4), hover * 100.0])
	check(absf(paid - T.MP_TAKEOFF) < 0.012, "起飞扣蓝：%.3f" % paid)
	check(absf(cruise - T.MP_CRUISE) < T.MP_CRUISE * 0.3, "巡航耗蓝：%.4f / %.4f" % [cruise, T.MP_CRUISE])
	check(absf(burn - T.MP_BURN) < T.MP_BURN * 0.3, "加力耗蓝：%.4f / %.4f" % [burn, T.MP_BURN])
	check(hover > 0.0 and hover < T.MP_CRUISE * 0.6, "悬停耗蓝最少：%.4f" % hover)
	# 蓝空了：脱力掉下去
	var stalls := stat("stalls")
	player.mp = mm * 0.02
	act("move_forward", true)
	var dropped := await wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
	act("move_forward", false)
	say("蓝耗尽：%s（脱力 %d 次，蓝 %.1f）" % ["掉下去了" if dropped else "还在飞", int(stat("stalls") - stalls), player.mp])
	check(dropped and stat("stalls") == stalls + 1.0, "蓝空了脱力掉下去")
	# 蓝不够：起飞不了
	player.mp = 0.0
	player.toggle_flight()
	await get_tree().process_frame
	check(player.st == Player.St.GROUND, "蓝不够起飞不了")
	await shot("no_mp")
	await wait_game(2.0)
	# 蓝会回来（落地 0.8 秒后开始回）
	check(player.mp > 0.0, "落地后蓝回复：%.1f" % player.mp)
	# 关卡倍率：cost_k = 0 不耗
	player.mp = mm
	fl.set("cost_k", 0.0)
	await takeoff()
	act("move_forward", true)
	await wait(1.0)
	act("move_forward", false)
	check(absf(player.mp - mm) < 0.01, "cost_k = 0：飞行不耗蓝")
	fl.set("cost_k", 1.0)
	player.force_ground()
	await wait(0.3)


## `--flight-test=cold`：开机后的第一次起飞 + 加力 + 闪现，记下超过 80 毫秒的帧（着色器第一次上屏现编译会卡在这里；
## 配 `--rendering-method gl_compatibility`，改过飞行的着色器之后跑一遍，看开场预热 warmup.gd 盖没盖住）
func _cold() -> void:
	await reset(4)
	var worst := await _cold_round("第一次")
	# 没跑开机预热（桌面版默认不跑，加 --warm 才跑）时第一次用到的着色器 / 特效都要现编，长帧是预期之内的：只报数不判
	if bool(m.get("_warm")):
		check(worst < 150.0, "预热过以后第一次起飞没有长帧：最长 %.0f 毫秒" % worst)
	else:
		say("（这次没跑开机预热：第一次的长帧只报数不判；加 --warm 或 --touch 再量）")
	# 落地再来一遍对照：第二遍还有长帧就不是「第一次用」的事（着色器现编 / 资源头一回上显卡），是每次都有的开销
	player.force_ground()
	await wait(0.6)
	var again := await _cold_round("第二次")
	check(again < 120.0, "第二次起飞没有长帧：最长 %.0f 毫秒" % again)
	player.force_ground()
	await wait(0.2)


func _cold_round(tag: String) -> float:
	var slow: Array = []
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var step := 0
	var fxn: Node = fl.get("fx")
	player.toggle_flight()
	while Time.get_ticks_usec() - t0 < 5000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) * 0.001
		last = now
		worst = maxf(worst, ms)
		if ms > 80.0:
			slow.append("%.2f秒:%.0f毫秒（%s 热度 %.2f 身周的光 %s 高度 %.0f 米）" % [float(now - t0) * 1e-6, ms, player.state_text(), float(fl.get("heat")),
					"在画" if bool(fxn.get("shown")) else "没画", player.global_position.y])
		var el := float(now - t0) * 1e-6
		if step == 0 and player.st == Player.St.FLY:
			step = 1
			act("move_forward", true)
			act("sprint", true)
		elif step == 1 and el > 3.2:
			step = 2
			act("sprint", false)
			player.blink()
	release_all()
	say("%s起飞 + 加力 + 闪现 5 秒：最长一帧 %.0f 毫秒，超过 80 毫秒的 %d 帧 %s" % [tag, worst, slow.size(), str(slow)])
	return worst


# ---------- 各段位的燃烧 ----------

func _tiers() -> void:
	var list := [0, 1, 2, 3, 4, 5, 6, 7, 8]
	if arg == "quick":
		list = [0, 2, 5, 8]
	elif arg == "look":
		list = [0, 1, 4, 6, 8]
	var cam_prev := 0.0
	for ti: int in list:
		await reset(ti)
		var booms := stat("booms")
		await takeoff()
		act("move_forward", true)
		await wait_game(1.5)
		var heat_c := float(fl.get("heat"))
		var stage_c := int((fl.get("fx") as Node).get("stage"))
		var v_c := spd()
		await shot("t%d_cruise" % ti)
		var fxn: Node = fl.get("fx")
		var pn0 := int(fxn.get("puffs_n"))
		var kick0 := int(stat("kicks"))
		var v_pre := spd()
		act("sprint", true)
		# 加力 1.9 秒；热度冲过「整团燃烧」那一下（音爆：水汽锥 + 空间波动圈）单拍一张
		var tb := 0.0
		var boom_shot := false
		var v_kick := 0.0
		while tb < 1.9:
			await get_tree().process_frame
			tb += minf(get_process_delta_time(), 1.0 / 30.0)
			if v_kick == 0.0 and int(stat("kicks")) > kick0:
				v_kick = spd()
			if not boom_shot and float(fl.get("heat")) >= T.BLAZE:
				boom_shot = true
				await wait_game(0.1)
				tb += 0.1
				await shot("t%d_boom" % ti)
		check(int(stat("kicks")) == kick0 + 1 and v_kick > v_pre + base() * minf(T.BURN_KICK, float(player.realm["boost"]) - 1.0) * 0.4, "段位 %d 按下加力先蹿一截：%.0f → %.0f m/s（踩了 %d 下）" % [ti, v_pre, v_kick, int(stat("kicks")) - kick0])
		var pn := int(fxn.get("puffs_n")) - pn0
		if float(T.tier(ti)["boom"]) > 0.0 and float(T.tier(ti)["heat"]) >= T.BLAZE:
			check(pn >= 3, "段位 %d 冲过音障有水汽锥、之后还有小脉冲：一共 %d 个" % [ti, pn])
		var heat_b := float(fl.get("heat"))
		var stage_b := int((fl.get("fx") as Node).get("stage"))
		var v_b := spd()
		var cam_d := cam.cam.global_position.distance_to(player.center())
		await shot("t%d_burn" % ti)
		# 侧面再看一张：松手（惯性还在）把镜头转到侧面
		act("sprint", false)
		act("move_forward", false)
		cam.yaw += 1.15
		for i in 3:
			await get_tree().process_frame
		await shot("t%d_side" % ti)
		var nb := int(stat("booms") - booms)
		say("段位 %d %s：巡航 %.0f m/s 热度 %.2f 档 %d → 加力 %.0f m/s 热度 %.2f 档 %d；音爆 %d 次；能撞穿 %s；镜头离人 %.0f 米（多拉 ×%.2f）；飞出 %.0f 米，撞停累计 %d" % [ti, str(player.realm.get("name", "")),
				v_c, heat_c, stage_c, v_b, heat_b, stage_b, nb, str(T.can_ram(ti)), cam_d, cam.fly_pull, along(), int(stat("crashes"))])
		# 比镜头自己的跟随距离（_dist）：实际离人多远还叠着「慢半拍」的落后和震屏，相邻两档会有一两米的抖动
		var cam_arm := float(cam.get("_dist"))
		check(cam_arm >= cam_prev - 0.05, "段位 %d 加力时镜头不比低一档近：%.1f / %.1f" % [ti, cam_arm, cam_prev])
		cam_prev = cam_arm
		var cap := float(T.tier(ti)["heat"])
		check(heat_b <= cap + 0.01, "段位 %d 热度不超过这一档的上限 %.2f：%.2f" % [ti, cap, heat_b])
		check(heat_b >= heat_c - 0.01, "段位 %d 加力比巡航更热" % ti)
		if ti == 0:
			check(stage_b <= 1 and nb == 0, "觉醒者只有气流、不点燃、没有音爆：档 %d 音爆 %d" % [stage_b, nb])
		elif ti == 1:
			check(stage_b == 2, "掌控者加力能点燃（不到整团）：档 %d" % stage_b)
		else:
			check(stage_b == 3, "段位 %d 加力烧成一团：档 %d" % [ti, stage_b])
			check(nb >= 1, "段位 %d 点燃时有音爆" % ti)
		check(bool((fl.get("fx") as Node).get("shown")), "段位 %d 火罩在画" % ti)
		# 水汽锥从侧面看一张（自己炸一个最大的：上面那几个是追在身后拍的，看不出锥形）
		fxn.call("burst", 1.0)
		await wait_game(0.16)
		await shot("t%d_vapor" % ti)
		player.force_ground()
		await wait(0.2)


# ---------- 撞楼 ----------

## `--flight-test=remote`：别人飞行时本机看到的样子（remote_player.gd 的 _fly_show）—— 摆一个假的远端玩家，
## 按状态包喂「在飞、每秒 120 米」，绕着本机转圈飞，看他趴没趴平、烧没烧起来、有没有描边
func _remote() -> void:
	var Remote: GDScript = load("res://scripts/remote_player.gd")
	await reset(0, 60.0)
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 977)
	m.add_child(r)
	r.call("set_info", {"name": "飞行测试"}, true)
	var c := player.global_position + Vector3(0.0, 6.0, -16.0)
	var t := 0.0
	var got_fx := false
	var k_max := 0.0
	var shots := 0
	for realm: int in [2, 5]:
		t = 0.0
		while t < 2.6:
			var ang := t * 1.1
			var pos := c + Vector3(sin(ang), 0.0, cos(ang)) * 11.0
			var vel := Vector3(cos(ang), 0.0, -sin(ang)) * (120.0 if realm == 5 else 60.0)
			r.call("push_state", pos, atan2(-vel.x, -vel.z), 2, realm, 100.0, "", 0, realm * 10 + 1, vel, 0)
			await get_tree().process_frame
			t += get_process_delta_time()
			k_max = maxf(k_max, float(r.get("_fl_k")))
			var fxn: Variant = r.get("_fl_fx")
			if fxn != null and is_instance_valid(fxn) and bool((fxn as Node).get("shown")):
				got_fx = true
			if t > 2.2 and shots == (0 if realm == 2 else 1):
				shots += 1
				await shot("remote_t%d" % realm)
		var hero: Node = r.get("hero")
		var os: Array = hero.call("outline_state")
		say("远端玩家 段位 %d：趴平 %.2f，热度 %.2f，火画了 %s，描边 %s" % [realm, float(r.get("_fl_k")), float(r.get("_fl_heat")), str(got_fx), str(os[0])])
		check(bool(os[0]), "远端玩家飞行有描边（段位 %d）" % realm)
	check(k_max > 0.95, "远端玩家飞行趴平：%.2f" % k_max)
	check(got_fx, "远端玩家飞得快身前烧起来")
	# 落地（状态 0、速度 0）：姿势、火、描边都收回去
	t = 0.0
	while t < 1.6:
		r.call("push_state", c + Vector3(0.0, -6.0, 0.0), 0.0, 0, 5, 100.0, "", 0, 51, Vector3.ZERO, 0)
		await get_tree().process_frame
		t += get_process_delta_time()
	var hero2: Node = r.get("hero")
	var os2: Array = hero2.call("outline_state")
	say("远端玩家落地：趴平 %.2f，热度 %.2f，描边 %s，身体转角 %.2f" % [float(r.get("_fl_k")), float(r.get("_fl_heat")), str(os2[0]), (hero2 as Node3D).rotation.x])
	check(float(r.get("_fl_k")) <= 0.01 and float(r.get("_fl_heat")) <= 0.05 and not bool(os2[0]) and absf((hero2 as Node3D).rotation.x) < 0.02, "远端玩家落地后姿势 / 火 / 描边收回")
	await shot("remote_land")
	r.queue_free()


## `--flight-test=city`：进涩谷（体素城市关卡，Destruct 第 4 种）实飞撞楼 —— 找一栋前面有助跑空地的楼，领域者加力撞过去
func _city() -> void:
	m.call("_enter_level", "city")
	await wait_until(func() -> bool: return m.get("level") != null and not bool(m.get("_switching")), 60.0)
	await wait(1.5)
	var lv: Node = m.get("level")
	var Dx: GDScript = load("res://scripts/destruct.gd")
	say("进涩谷：level=%s Destruct.mode=%d 体素关卡=%s" % [str(lv.name) if lv != null else "无", int(Dx.call("mode")), str(Dx.call("voxel_level") != null)])
	check(lv != null and lv.has_method("solid_at") and Dx.call("voxel_level") != null, "涩谷是体素关卡（Bk 自动支持）")
	if lv == null or not lv.has_method("solid_at"):
		return
	# 从出生点往四周扫：离地 10 米高，前 45 米是空的、再往前 90 米内有实心的楼
	# 涩谷只有核心区（±512 米）的楼能拆：从城中心往外找，而且要是破坏系统登记了的楼（DK 的 part_at > 0）
	var o := Vector3.ZERO
	var dkw: Variant = lv.get("dk")
	var grid: Object = (dkw as Object).get("g") if dkw != null and is_instance_valid(dkw) else null
	say("破坏系统：%s" % ("DK（只认核心区能拆的楼）" if grid != null else "老的体素破坏"))
	var from := Vector3.INF
	var dir := Vector3.FORWARD
	var wall_d := 0.0
	for ring: float in [0.0, 60.0, 120.0, 200.0]:
		for i in 16:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / 16.0)
			for j in (1 if ring == 0.0 else 8):
				var c := o + Vector3.FORWARD.rotated(Vector3.UP, TAU * float(j) / 8.0) * ring
				var a := Vector3(c.x, float(lv.call("ground", c.x, c.z)) + 10.0, c.z)
				var hit := -1.0
				var st := 1.0
				while st <= 135.0:
					if bool(lv.call("solid_at", a + d * st)):
						hit = st
						break
					st += 1.0
				# 撞点往里 4 米还是实心（是楼不是灯杆），而且楼顶比航线高
				if hit >= 45.0 and bool(lv.call("solid_at", a + d * (hit + 4.0))) and bool(lv.call("solid_at", a + d * (hit + 2.0) + Vector3.UP * 4.0)) \
						and (grid == null or int(grid.call("part_at", (a + d * (hit + 2.0)).x, (a + d * (hit + 2.0)).z)) > 0):
					from = a
					dir = d
					wall_d = hit
					break
			if from != Vector3.INF:
				break
		if from != Vector3.INF:
			break
	check(from != Vector3.INF, "在涩谷找到一栋前面有助跑空地的楼")
	if from == Vector3.INF:
		return
	var at := from + dir * wall_d
	say("航线：从 %s 朝 %s 飞 %.0f 米撞楼（撞点 %s）" % [str(from.snappedf(0.1)), str(dir.snappedf(0.01)), wall_d, str(at.snappedf(0.1))])
	release_all()
	player.force_ground()
	player.set_realm(4, false)
	player.mp = player.mp_max()
	var yaw := atan2(-dir.x, -dir.z)
	player.global_position = Vector3(from.x, float(lv.call("ground", from.x, from.z)) + 0.1, from.z)
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await wait(0.5)
	if not await takeoff():
		return
	var rams0 := stat("rams")
	var crashes0 := stat("crashes")
	var inside := at + dir * 3.0
	var solid0 := bool(lv.call("solid_at", inside))
	act("move_forward", true)
	act("sprint", true)
	var t := 0.0
	var v_in := 0.0
	var shot_a := false
	while t < 8.0 and (player.global_position - from).dot(dir) < wall_d + 14.0:
		# 朝撞点（离地 10 米那条线）飞：镜头方向 = 飞行方向
		var to := at + dir * 30.0 - player.center()
		cam.yaw = atan2(-to.x, -to.z)
		var u := clampf(atan2(to.y, Vector2(to.x, to.z).length()) / (PI * 0.47), -1.0, 1.0)
		cam.pitch = CameraRig.PITCH_DEFAULT + u * ((CameraRig.PITCH_MAX - CameraRig.PITCH_DEFAULT) if u > 0.0 else (CameraRig.PITCH_DEFAULT - CameraRig.PITCH_MIN))
		if stat("rams") == rams0:
			v_in = spd()
		if not shot_a and (player.global_position - from).dot(dir) > wall_d - 30.0:
			shot_a = true
			await shot("city_in")
		await get_tree().process_frame
		t += get_process_delta_time()
	await shot("city_hit")
	release_all()
	var went := (player.global_position - from).dot(dir)
	say("涩谷撞楼：进 %.0f m/s，撞穿 %d 次，撞停 %d 次，飞出 %.0f 米（楼在 %.0f 米处）；撞点里面 实心 %s → %s；蓝 %.0f / %.0f" % [v_in, int(stat("rams") - rams0),
			int(stat("crashes") - crashes0), went, wall_d, str(solid0), str(bool(lv.call("solid_at", inside))), player.mp, player.mp_max()])
	check(stat("rams") > rams0, "涩谷：领域者加力撞穿楼")
	check(went > wall_d + 6.0, "涩谷：人穿到楼里面去了：%.0f / %.0f" % [went, wall_d])
	check(solid0 and not bool(lv.call("solid_at", inside)), "涩谷：撞点里面的体素被打掉")
	await wait(0.8)
	await shot("city_after")
	player.set_realm(0, false)


func _wall(s: float, y_mid: float) -> Node3D:
	var w: Node3D = BkHouse.new()
	w.call("setup", {"dims": Vector3i(14, 14, 2), "cell": 1.5, "solid": true, "tough": 0.6, "respawn": 0.0})
	m.add_child(w)      # 挂在 main 下：试剑台的根在主城时是停用的（停用的节点碰撞体会被引擎摘掉）
	w.global_position = Vector3(0.0, maxf(y_mid - 10.5, 0.0), -s)
	return w


func _fly_at_wall(tier: int, strength: float, tag: String) -> Dictionary:
	await reset(tier)
	await takeoff()
	await wait(0.3)
	var w := _wall(along() + 140.0 + base() * 1.2, player.global_position.y)
	var total := int(w.get("total"))
	var rams := stat("rams")
	var crashes := stat("crashes")
	act("move_forward", true, strength)
	var wx := -w.global_position.z
	var v_in := 0.0
	var shot_done := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 16000:
		await get_tree().process_frame
		var px := along()
		if px < wx - 6.0:
			v_in = spd()
		if not shot_done and px > wx - 2.0 and tag != "":
			shot_done = true
			await shot(tag)
		if px > wx + 12.0 or (px > wx - 8.0 and spd() < 3.0 and stat("crashes") > crashes):
			break
	await wait(0.25)
	act("move_forward", false)
	var out := {"through": along() > wx + 3.0, "left": int(w.get("left")), "total": total, "rams": int(stat("rams") - rams),
			"crashes": int(stat("crashes") - crashes), "v_in": v_in, "v_out": spd(), "wall": w}
	if tag != "":
		await shot(tag + "_after")
	return out


func _ram() -> void:
	# 没到段位（掌控者）：全速撞上去 = 撞停
	var r := await _fly_at_wall(1, 1.0, "")
	say("掌控者全速撞墙：进 %.0f m/s，撞穿 %s，墙剩 %d / %d，撞穿 %d 次，撞停 %d 次" % [float(r["v_in"]), str(r["through"]), int(r["left"]), int(r["total"]),
			int(r["rams"]), int(r["crashes"])])
	check(not bool(r["through"]) and int(r["left"]) == int(r["total"]) and int(r["crashes"]) >= 1, "没到共鸣者：撞不穿，撞停")
	(r["wall"] as Node).queue_free()
	# 段位够（领域者）但太慢：撞停
	r = await _fly_at_wall(4, 0.4, "")
	say("领域者慢速撞墙：进 %.0f m/s（要 %.0f 才撞得穿），撞穿 %s，墙剩 %d / %d，撞停 %d 次" % [float(r["v_in"]),
			maxf(T.RAM_SPD_MIN, base() * T.RAM_SPD_K), str(r["through"]), int(r["left"]), int(r["total"]), int(r["crashes"])])
	check(not bool(r["through"]) and int(r["left"]) == int(r["total"]), "段位够但速度不够：撞不穿")
	(r["wall"] as Node).queue_free()
	# 刚到段位（共鸣者）全速：撞穿，掉速多
	r = await _fly_at_wall(2, 1.0, "ram_t2")
	say("共鸣者全速撞墙：进 %.0f → 出 %.0f m/s，撞穿 %s，墙剩 %d / %d，开洞 %d 次，撞停 %d 次" % [float(r["v_in"]), float(r["v_out"]), str(r["through"]),
			int(r["left"]), int(r["total"]), int(r["rams"]), int(r["crashes"])])
	check(bool(r["through"]) and int(r["left"]) < int(r["total"]) and int(r["rams"]) >= 1, "共鸣者全速：撞穿")
	(r["wall"] as Node).queue_free()
	# 高段位（规则者）全速：撞穿，几乎不减速，洞更大
	r = await _fly_at_wall(6, 1.0, "ram_t6")
	say("规则者全速撞墙：进 %.0f → 出 %.0f m/s，撞穿 %s，墙剩 %d / %d，开洞 %d 次，撞停 %d 次" % [float(r["v_in"]), float(r["v_out"]), str(r["through"]),
			int(r["left"]), int(r["total"]), int(r["rams"]), int(r["crashes"])])
	check(bool(r["through"]) and int(r["left"]) < int(r["total"]) and int(r["crashes"]) == 0, "规则者全速：撞穿、不撞停")
	# 技能爆破（Destruct.blast）也打得坏登记在册的房子
	var w: Node3D = r["wall"]
	var before := int(w.get("left"))
	var dx := load("res://scripts/destruct.gd") as GDScript
	var did := bool(dx.call("blast", w.global_position + Vector3(7.0, 4.0, 0.0), 3.0, 1.0, Vector3.FORWARD, {}))
	await wait(0.2)
	say("技能爆破打墙：%s，墙 %d → %d 格；通用接口统计 %s" % [str(did), before, int(w.get("left")), str(Bk.stat)])
	check(did and int(w.get("left")) < before, "Destruct.blast 打得坏登记在册的房子")
	await shot("blast")
	w.queue_free()
	player.force_ground()
	await wait(0.3)
