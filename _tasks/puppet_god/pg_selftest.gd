extends Node
## 「牵丝之神」自检（pg_director 按 --pgt 挂上来）。--pgt=<模式>，可加 --tag=<前缀>：
##   stage            空戏台几个角度
##   intro            登场逐段截图
##   moves[:a,b]      逐招：每招连拍 + 「站着挨」能不能打中、「照提示躲」能不能躲开、绷线有没有开出来
##   flow             换幕 / 拽神 / 大招 / 终结逐段截图
##   mash / skill     脚本玩家从头打（乱打 / 会打），--sec=<上限>，打印读数
##   perf             各幕跑一段量帧时
const DEG := PI / 180.0
var dir: Node
var m: Node
var lv: Node
var pl: Node3D
var cam: Node
var boss: Node3D
var fails: Array[String] = []
var _tag := ""
var _god := true              # 每帧回满血（演出 / 逐招用；乱打 / 会打关掉，单独记倒下次数）
var _frames: Array[float] = []
var _rc: Array[float] = []      # 渲染线程 CPU / 显卡耗时（只算本进程提交的活）
var _rg: Array[float] = []
var _rec := false
var _skip := 0
var _mv := Vector2.ZERO


func _ready() -> void:
	_run.call_deferred()


var _nh := 0


var _tu := 0              # 上一帧的真实时刻（不用引擎给的 dt：它受顿帧 / 慢放和补帧上限影响）
var _d0 := 0
var _draw := 0.0          # 上一帧画面提交用了多少毫秒


func _enter_tree() -> void:
	for e: Array in [[-100000, 0], [100000, 1]]:
		var sp := Spy.new()
		sp.k = int(e[1])
		sp.process_priority = int(e[0])
		sp.process_physics_priority = int(e[0])
		add_child(sp)
	if OS.get_cmdline_user_args().has("--pgspy"):
		_spy_tree.call_deferred()
	RenderingServer.frame_pre_draw.connect(func() -> void: _d0 = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _draw = float(Time.get_ticks_usec() - _d0) / 1000.0)


var _buf: PackedStringArray = []


## 录帧时先记在内存里：打印要同步写盘，磁盘忙的时候能把主线程堵住近一秒，量出来全是假卡顿
func _log(s: String) -> void:
	if _rec:
		_buf.append(s)
	else:
		print(s)


func _process(_dt0: float) -> void:
	var dt := float(Time.get_ticks_usec() - _tu) / 1.0e6
	_tu = Time.get_ticks_usec()
	if dir != null and is_instance_valid(dir) and pl != null:
		var lh: Array = dir.get("log_hits")
		if lh.size() > _nh and is_instance_valid(boss):
			_log("[pgt]    · 挨打 %s 招 %s 高 %.1f st %d 离闪 %.2f 离跳 %.2f" % [str(lh[-1]), str(boss.get("atk")), pl.global_position.y, int(pl.st), float(boss.get("_t")) - _dod, float(boss.get("_t")) - _jmp])
		_nh = lh.size()
	if _rec:
		if _skip > 0:
			_skip -= 1
		else:
			_frames.append(dt * 1000.0)
			var vp := get_viewport().get_viewport_rid()
			_rc.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
			_rg.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			if dt > 0.045 and boss != null and is_instance_valid(boss):
				_log("[pgt]    ! 慢帧 %.0f ms（物理 %.0f 脚本 %.0f 提交画面 %.0f）倍速 %.2f 招 %s 幕 %d Boss 钟 %.2f 秒 %s" % [dt * 1000.0, Spy.phys, Spy.proc, _draw, Engine.time_scale, str(boss.get("atk")), int(boss.get("phase")), float(boss.get("_t")), Time.get_time_string_from_system()])
	if _god and pl != null:
		pl.melee.hp = pl.melee.HP_MAX
		pl.mp = pl.mp_max()


func secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func shot(t: String) -> void:
	await m.call("_shot", "pg_%s%s" % [_tag, t])
	_skip = 2


func check(ok: bool, what: String) -> void:
	print("[pgt] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func act(a: String, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = on
	e.strength = 1.0 if on else 0.0
	Input.parse_input_event(e)


func tap(a: String) -> void:
	act(a, true)
	await get_tree().process_frame
	await get_tree().process_frame
	act(a, false)


## 世界方向 → 摇杆
func steer(d: Vector3) -> void:
	var v := Vector2.ZERO
	if d.length() > 0.05:
		var y: float = cam.yaw
		var l := d.normalized()
		var f := Vector3(-sin(y), 0, -cos(y))
		var r := Vector3(cos(y), 0, -sin(y))
		v = Vector2(l.dot(r), l.dot(f))
	for e: Array in [["move_right", v.x], ["move_left", -v.x], ["move_forward", v.y], ["move_back", -v.y]]:
		var s := maxf(float(e[1]), 0.0)
		if s > 0.1:
			Input.action_press(str(e[0]), s)
		else:
			Input.action_release(str(e[0]))


func place(p: Vector3) -> void:
	steer(Vector3.ZERO)
	pl.force_ground()
	pl.global_position = p
	pl.velocity = Vector3.ZERO


func opt(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return d


func _run() -> void:
	m = dir.get("main")
	lv = dir.get("level")
	pl = dir.get("player")
	cam = dir.get("cam")
	_tag = opt("tag", "")
	var mode := opt("pgt", "stage")
	var t := 0.0
	while bool(m.get("_switching")) and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	check(not bool(m.get("_switching")), "加载画面收掉、正式入场")
	cam.capture_mouse = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await secs(0.6)
	print("[pgt] 模式 ", mode, " 渲染 ", RenderingServer.get_current_rendering_method(), " 手机档 ", lv.get("mobile"))
	match mode.get_slice(":", 0):
		"stage": await _stage()
		"intro": await _intro()
		"moves": await _moves(mode.get_slice(":", 1) if mode.contains(":") else "")
		"flow": await _flow(mode.get_slice(":", 1) if mode.contains(":") else "")
		"mash": await _bot(false)
		"skill": await _bot(true)
		"perf": await _perf()
		"god": await _god_look()
		"cost": await _cost()
		"dash": await _dash()
	print("[pgt] 失败 %d 项 %s" % [fails.size(), str(fails)])
	print("[pgt] 开机后现读的音效 ", ((load("res://scripts/sfx.gd") as GDScript).get("_lazy") as Dictionary).keys())
	print("[pgt] 完")
	get_tree().quit()


func _look(eye: Vector3, at: Vector3, fov := 62.0) -> void:
	dir.set("manual", true)
	cam.cine_xf = Transform3D(Basis.looking_at((at - eye).normalized(), Vector3.UP), eye)
	cam.cine_fov = fov
	cam.cine_k = 1.0


func _stage() -> void:
	await shot("stage0")
	for e: Array in [["sky", Vector3(0, 3, 60), Vector3(0, 60, -100), 80.0], ["side", Vector3(60, 12, 40), Vector3(-30, 14, -40), 70.0], ["top", Vector3(0, 110, 110), Vector3(0, 0, 0), 60.0], ["back", Vector3(0, 6, -40), Vector3(0, 10, 100), 70.0]]:
		for i in 6:
			_look(e[1], e[2], e[3])
			await get_tree().process_frame
		await shot("stage_" + str(e[0]))
	print("[pgt] ", lv.call("stats_text"))


func _intro() -> void:
	dir.call("start")
	boss = dir.get("boss")
	for s: float in [0.9, 1.8, 2.4, 3.2, 3.8, 5.0, 6.2, 7.2, 8.4, 9.3, 10.2, 11.2, 12.4, 13.4]:
		while float(dir.get("_st")) < s and int(dir.get("state")) == 1:
			await get_tree().process_frame
		await shot("in_%04.1f" % s)
	await secs(1.0)
	await shot("in_fight")
	check(int(dir.get("state")) == 2, "登场后进入战斗")


func _begin(p: int) -> void:
	_dod = -9.0      # Boss 的时钟换一场就归零
	_jmp = -9.0
	dir.set("begin_at", p)
	dir.set("only", "none")
	if int(dir.get("state")) == 2:
		dir.call("_retreat", "test")
		await secs(0.3)
	dir.call("start")
	boss = dir.get("boss")
	while int(dir.get("state")) != 2:
		await get_tree().process_frame
	await secs(0.5)


const AT := {"slam": [0.75, 1.2, 2.0], "sweep": [0.8, 1.08, 1.95, 2.6], "stomp": [0.6, 0.98, 2.95, 3.6], "swing": [0.8, 1.6, 2.1, 2.8], "web": [0.5, 0.85, 1.4],
	"cross": [0.8, 1.4, 1.58, 2.4], "duet": [1.1, 1.9, 2.8, 3.9], "gaze": [0.8, 1.5, 2.2, 3.0], "guillotine": [0.7, 0.97, 2.65, 3.4], "breath": [0.8, 1.6, 2.2, 3.0], "dive": [0.9, 1.4, 1.9, 2.6],
	"palm": [0.7, 1.02, 1.8], "clap": [0.9, 1.4, 1.5, 2.5], "flick": [0.7, 1.16, 3.0, 3.6], "needle": [0.7, 1.0, 1.8, 3.0], "harp": [0.8, 1.6, 2.6, 4.4]}


func _moves(sel: String) -> void:
	var all: Array = sel.split(",") if sel != "" else AT.keys()
	var cur := -1
	for mv: String in all:
		var p := int(boss.call("act_of", mv)) if boss != null and is_instance_valid(boss) else int((load("res://scripts/puppet_god/pg_boss.gd") as GDScript).call("act_of", mv))
		if p != cur or boss == null or not is_instance_valid(boss):
			await _begin(p)
			cur = p
		boss.set("hp", float(boss.get("max_hp")) * [1.0, 0.68, 0.36][p])
		# 一、站着挨
		place(Vector3(0, 0, 26))
		await _settle()
		(boss.get("_hit_tags") as Dictionary).clear()
		var n0 := (dir.get("log_hits") as Array).size()
		boss.call("attack", mv)
		var t0 := float(boss.get("_t"))
		for s: float in AT[mv]:
			while float(boss.get("_t")) - t0 < s:
				await get_tree().process_frame
			await shot("%s_%03d" % [mv, int(s * 100.0)])
		await _settle()
		var hit := 0
		for i in range(n0, (dir.get("log_hits") as Array).size()):
			if int((dir.get("log_hits") as Array)[i][2]) >= 0:
				hit += 1
		var used := float(boss.get("_t")) - t0
		check(hit > 0, "%s 站着不动会挨打（%d 下，全招 %.1f 秒）" % [mv, hit, used])
		# 二、照提示躲
		place(Vector3(0, 0, 26))
		await _settle()
		n0 = (dir.get("log_hits") as Array).size()
		var tn := int((boss.get("stats2") as Dictionary)["taut"])
		(boss.get("_hit_tags") as Dictionary).clear()
		boss.call("attack", mv)
		t0 = float(boss.get("_t"))
		while int(boss.get("state")) == 4 and float(boss.get("_t")) - t0 < 9.0 or float(boss.get("_t")) - t0 < 0.3:
			await _dodge()
			await get_tree().process_frame
		steer(Vector3.ZERO)
		hit = 0
		for i in range(n0, (dir.get("log_hits") as Array).size()):
			if int((dir.get("log_hits") as Array)[i][2]) == 0:
				hit += 1
		check(hit == 0, "%s 照提示躲：中了 %d 下 %s" % [mv, hit, str((dir.get("log_hits") as Array).slice(n0)) + " " + str((boss.get("_hit_tags") as Dictionary).keys())])
		check(int((boss.get("stats2") as Dictionary)["taut"]) > tn, "%s 开出过绷线" % mv)


func _settle() -> void:
	var t := 0.0
	while (int(boss.get("state")) != 2 or t < 1.6) and t < 12.0:
		await get_tree().process_frame
		t += get_process_delta_time()


var _dod := -9.0
var _jmp := -9.0


func _hop(now: float) -> void:
	if now - _jmp < 0.5:
		return
	_jmp = now
	act("jump", true)
	get_tree().create_timer(0.30).timeout.connect(func() -> void: act("jump", false))


func _blink(now: float, d: Vector3) -> void:
	if now - _dod < 0.55:
		return
	_dod = now
	steer(d)
	tap("sprint")


## 贴地波几秒后扫到脚下（没有就 9）
func _ring_in() -> float:
	var r: Dictionary = boss.get("ring_hint")
	if r.is_empty():
		return 9.0
	var el := float(boss.get("_t")) - float(r["t"])
	var d := Vector2(pl.global_position.x - (r["c"] as Vector3).x, pl.global_position.z - (r["c"] as Vector3).z).length()
	var tt := (d - float(r["r0"])) / float(r["v"])
	return tt - el if tt < float(r["life"]) and tt - el > -0.1 else 9.0


## 照 Boss 的提示躲：side = 走出圈，来不及就闪；late = 最后一刻闪；jump / ground = 跳 / 留在低处；beam = 贴着闪；贴地波到脚下前跳
func _dodge() -> bool:
	var now := float(boss.get("_t"))
	if _ring_in() < 0.26 and pl.global_position.y < 3.0:
		_hop(now)
	var h: Dictionary = boss.get("hint")
	if h.is_empty() or not h.has("how"):
		return false
	var left := float(h["at"]) - now
	if left < -0.25 or left > 1.6:
		steer(Vector3.ZERO)
		return false
	var p: Vector3 = h["p"]
	var r := float(h["r"])
	var dv := pl.global_position - p
	dv.y = 0.0
	var away := dv.normalized() if dv.length() > 1.0 else Vector3(1, 0, 0.3).normalized()
	var d2: Vector3 = h["dir"]
	var lat := dv.length()
	if d2 != Vector3.ZERO and absf(d2.y) < 0.5:
		away = d2 * (1.0 if dv.dot(d2) >= 0.0 else -1.0)
		lat = absf(dv.dot(d2))
	if pl.global_position.length() > 88.0:
		away = -Vector3(pl.global_position.x, 0, pl.global_position.z).normalized()
	match str(h["how"]):
		"side":
			if lat < r + 1.5:
				steer(away)
				if left < 0.16 and left > 0.0:
					_blink(now, away)
			else:
				steer(Vector3.ZERO)
		"needle":
			steer(Vector3.ZERO)
			if left < 0.10 and left > -0.1:
				_blink(now, away)
		"late":
			steer(Vector3.ZERO)
			if left < 0.13:
				_blink(now, away)
		"jump":
			steer(Vector3.ZERO)
			if left < 0.24 and pl.global_position.y < 3.0:
				_hop(now)
		"ground":
			steer(Vector3.ZERO)
			if pl.global_position.y > 4.6 and left < 0.10:
				_blink(now, away)
		"beam":
			steer(Vector3.ZERO)
			if left < 0.16:
				_blink(now, (pl.global_position - p).cross(Vector3.UP).normalized() if (pl.global_position - p).length() > 1.0 else Vector3(1, 0, 0))
	return true


func _src() -> Vector3:
	return boss.call("aim_point")


func _wait_mode(want: String, sec: float) -> bool:
	var t := 0.0
	while str(boss.call("mode")) != want and t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
	return str(boss.call("mode")) == want


func _mt_shots(pre: String, md: String, at: Array) -> void:
	for s: float in at:
		while str(boss.call("mode")) == md and float(boss.call("mode_t")) < s:
			await get_tree().process_frame
		if str(boss.call("mode")) != md:
			return
		await shot("%s_%03d" % [pre, int(s * 100)])


func _flow(sel: String) -> void:
	if sel == "" or sel == "duo":
		await _begin(0)
		place(Vector3(0, 0, 30))
		await secs(1.0)
		boss.call("_shift", 1)
		await _mt_shots("duo", "duo", [0.8, 1.6, 2.4, 3.3, 4.2])
		await _settle()
		await shot("duo_idle")
		check(int(boss.get("phase")) == 1 and int(boss.get("state")) == 2, "换到第二幕")
	if sel == "" or sel == "pull":
		await _begin(1)
		place(Vector3(0, 0, 30))
		await secs(1.0)
		boss.call("_shift", 2)
		await _mt_shots("pull", "pull", [0.9, 1.6, 2.1, 2.9])
		check(await _wait_mode("pull_qte", 5.0), "进入拽神连按")
		var i := 0
		while str(boss.call("mode")) == "pull_qte" and i < 40:
			tap("attack")
			await secs(0.16)
			if i % 4 == 1:
				await shot("qte_%02d" % i)
			i += 1
		print("[pgt] 按了 %d 下" % i)
		await _mt_shots("fall", "pull_fall", [0.3, 0.9, 1.3, 1.8, 2.7, 3.6, 4.2, 5.2])
		await _settle()
		await shot("p3_idle")
		check(int(boss.get("phase")) == 2 and int(boss.get("state")) == 2, "换到第三幕")
	if sel == "" or sel == "ult" or sel == "ultfail":
		await _begin(2)
		place(Vector3(0, 0, 30))
		await secs(1.0)
		boss.set("hp", float(boss.get("max_hp")) * 0.17)
		boss.call("attack", "ult")
		await _mt_shots("ult", "cage", [0.7, 1.3, 2.0, 2.8])
		var t := 0.0
		var n := 0
		while str(boss.call("mode")) == "cage" and t < 40.0:
			if sel != "ultfail" and boss.get("_cage_cord") != null:
				await _atk_at((boss.get("_cage_cord") as RefCounted).get("cut_p"))
			else:
				steer(Vector3.ZERO)
				await get_tree().process_frame
			t += 0.05
			if int(t / 1.0) > n and n < 9:
				await shot("ult_run%d" % n)
				n += 1
		print("[pgt] 大招破开 %d 重，用时 %.1f" % [int(boss.get("_cage_ok")), t])
		check((int(boss.get("_cage_ok")) >= 2) != (sel == "ultfail"), "天罗地网结果")
		await _mt_shots("ultend", "cage_end", [0.3, 0.6, 0.9, 1.2, 2.0, 3.0])
		await secs(1.2)
		await shot("ult_down")
		await _settle()
		check(int(boss.get("state")) == 2 or int(boss.get("state")) == 5, "大招后接着打")
	if sel == "" or sel == "final":
		await _begin(2)
		place(Vector3(0, 0, 24))
		await secs(1.0)
		boss.set("ult_done", true)
		boss.call("_die")
		await _mt_shots("fin", "final", [0.5, 1.1, 1.8])
		var t2 := 0.0
		while str(boss.call("mode")) == "final" and t2 < 8.0:
			if boss.get("_nape") != null:
				await _atk_at((boss.get("_nape") as RefCounted).get("cut_p"))
			else:
				await get_tree().process_frame
			t2 += 0.05
		await _mt_shots("finf", "final_fall", [0.12, 0.5, 1.2, 2.2, 3.4, 4.6, 5.3, 6.0, 7.2])
		await secs(2.0)
		await shot("fin_dawn")
		check(int(dir.get("state")) >= 3, "击败")


## 走过去砍 p
func _atk_at(p: Vector3) -> void:
	var d := p - pl.global_position
	d.y = 0.0
	if d.length() > 5.0:
		steer(d)
	else:
		steer(Vector3.ZERO)
	if _t_atk <= 0:
		_t_atk = 5
		await tap("attack")
	_t_atk -= 1
	await get_tree().process_frame


var _t_atk := 0


func _bot(smart: bool) -> void:
	_god = false
	var lim := float(opt("sec", "240"))
	dir.set("begin_at", int(opt("from", "0")))
	dir.set("short_intro", true)
	dir.call("start")
	boss = dir.get("boss")
	while int(dir.get("state")) != 2:
		await get_tree().process_frame
	var t := 0.0
	var ph := [0.0, 0.0, 0.0]
	var hp_lost := 0.0
	var hpm := float(pl.melee.HP_MAX)
	var last := hpm
	var downs := 0
	var snap_t := 0.0
	_rec = true
	var atk_cd := 0.0
	while t < lim and is_instance_valid(boss) and int(dir.get("state")) == 2:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		ph[int(boss.get("phase"))] += dt
		var h := float(pl.melee.hp)
		hp_lost += maxf(last - h, 0.0)
		if h < hpm * 0.15:
			downs += 1            # 该倒下了：记一次、回满接着量
			pl.melee.hp = hpm
			h = hpm
		last = h
		pl.mp = pl.mp_max()
		atk_cd -= dt
		snap_t += dt
		if snap_t > 12.0:
			snap_t = 0.0
			await shot("%s_%03d" % ["skill" if smart else "mash", int(t)])
		var tl: Array = boss.call("_taut_all")
		var md := str(boss.call("mode"))
		var goal := Vector3.INF
		if smart:
			var dodging := false
			if md == "":
				dodging = _urgent()
				if dodging:
					await _dodge()
					continue
			if md == "" and bool(boss.call("wrapped")) and not tl.is_empty():
				_blink(float(boss.get("_t")), (pl.global_position - _near_cut(tl)).cross(Vector3.UP).normalized())
			if not tl.is_empty() and md != "cage_end":
				goal = _near_cut(tl)
			elif int(boss.get("state")) == 6 or float((boss.get("_open_left") as Array)[0]) > 0.0 or float((boss.get("_open_left") as Array)[1]) > 0.0:
				goal = _near_foe()
			elif int(boss.get("phase")) == 2 and md == "":
				goal = _near_foe()
		else:
			goal = _near_foe()
			if goal == Vector3.INF:
				goal = boss.call("aim_point")
		if md == "pull_qte" or bool(dir.call("snared")):
			goal = boss.call("aim_point")
		if goal == Vector3.INF:
			steer(Vector3.ZERO)
			continue
		var d := goal - pl.global_position
		d.y = 0.0
		# 人会自己把镜头转向 Boss：照 Boss 的取景点慢慢转
		var fv: Vector3 = boss.global_position - pl.global_position
		cam.yaw = lerp_angle(cam.yaw, atan2(-fv.x, -fv.z), 1.0 - exp(-2.0 * dt))
		steer(d if d.length() > 4.0 else Vector3.ZERO)
		if d.length() < 34.0 and atk_cd <= 0.0:
			atk_cd = 0.14
			tap("attack")
	_rec = false
	steer(Vector3.ZERO)
	var ok := is_instance_valid(boss)
	print("[pgt] ==== %s ==== 用时 %.0f 秒 状态 %d 阶段 %d 剩血 %.1f%%" % ["会打" if smart else "乱打", t, int(dir.get("state")), int(boss.get("phase")) if ok else -1, 100.0 * float(boss.call("hp_ratio")) if ok else -1.0])
	print("[pgt] 各幕用时 ", ph, " 主角掉血 %.0f%%（按满血算）该倒下 %d 次 缠身 %d 次" % [100.0 * hp_lost / hpm, downs, int(dir.get("_snare_n"))])
	if ok:
		print("[pgt] 断线 %d / 绷线 %d 打傀儡身 %d 诱撞 %d 垮 %d 楼砸回 %d 破笼 %d" % [int(boss.get("stats2")["cuts"]), int(boss.get("stats2")["taut"]), int(boss.get("stats2")["body_hits"]), int(boss.get("stats2")["tangles"]), int(boss.get("stats2")["collapses"]), int(boss.get("stats2")["city"]), int(boss.get("stats2")["cage"])])
		print("[pgt] 打滑 %d 次" % int(boss.get("stats2")["slips"]))
		print("[pgt] 招式 ", boss.get("stat"))
	_print_frames("战斗")
	if smart:
		check(int(dir.get("state")) >= 3, "会打：打得完")
		if int(dir.get("state")) >= 3:
			await secs(3.0)
			await shot("skill_end")


func _urgent() -> bool:
	var h: Dictionary = boss.get("hint")
	if h.is_empty() or not h.has("how"):
		return false
	var left := float(h["at"]) - float(boss.get("_t"))
	return left > -0.08 and left < 0.75


func _near_cut(tl: Array) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for l: RefCounted in tl:
		var p: Vector3 = l.get("cut_p")
		var d := p.distance_to(pl.global_position)
		if d < bd:
			bd = d
			best = p
	return best


func _near_foe() -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for p: Node3D in (boss.get("parts") as Dictionary).values():
		if bool(p.call("is_foe")):
			var d := p.global_position.distance_to(pl.global_position)
			if d < bd:
				bd = d
				best = p.global_position
	return best


func _print_frames(nm: String) -> void:
	for s: String in _buf:
		print(s)
	_buf.clear()
	if _frames.is_empty():
		return
	var f := _frames.duplicate()
	f.sort()
	var s := 0.0
	for x: float in f:
		s += x
	print("[pgt] 帧时 %s：平均 %.1f ms 中位 %.1f P95 %.1f P99 %.1f 最慢 %.1f 共 %d 帧 · 线 %d · 绘制 %d · 三角 %.0f 万" % [nm, s / f.size(), f[f.size() / 2], f[int(f.size() * 0.95)], f[int(f.size() * 0.99)], f[-1], f.size(),
		int((lv.get("threads") as Node).call("count")), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 10000.0])
	_rc.sort()
	_rg.sort()
	print("[pgt]        渲染 CPU 中位 %.1f P95 %.1f · 显卡 中位 %.1f P95 %.1f · 脚本+物理 %.1f ms · 时刻 %s" % [_rc[_rc.size() / 2], _rc[int(_rc.size() * 0.95)], _rg[_rg.size() / 2], _rg[int(_rg.size() * 0.95)],
		(Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0, Time.get_time_string_from_system()])
	_rc.clear()
	_rg.clear()
	_frames.clear()


## 第一次打中人那一下卡在哪：同一个动作连做四次，分别计时（无窗口也能跑）
func _cost() -> void:
	await _begin(0)
	dir.set("only", "none")
	place(Vector3(0, 0, 30))
	await secs(2.0)
	var Pf: GDScript = load("res://scripts/puppet_god/pg_fx.gd")
	var acts := {
		"hit_player": func() -> void: dir.call("hit_player", {"dmg": 10.0, "kind": "heavy", "power": 1.0}, pl.global_position + Vector3(0, 3, -6)),
		"launch": func() -> void: dir.call("hit_player", {"dmg": 10.0, "heavy": true, "kb": 26.0, "launch": "fwd"}, pl.global_position + Vector3(0, 3, -6)),
		"slam": func() -> void: Pf.call("slam", Vector3(0, 0, 10), 8.0, 1.0),
		"snap": func() -> void: Pf.call("snap", Vector3(0, 6, 10), Vector3.UP),
	}
	for k: String in acts:
		var line := k
		for i in 10:
			var t0 := Time.get_ticks_usec()
			(acts[k] as Callable).call()
			var call_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			var worst := 0.0
			for _j in 20:
				var t1 := Time.get_ticks_usec()
				await get_tree().process_frame
				worst = maxf(worst, float(Time.get_ticks_usec() - t1) / 1000.0)
			line += " %.0f/%.0f" % [call_ms, worst]
			await secs(0.9 if k != "launch" else 3.5)
		print("[pgt] 耗时 ms ", line)


## 只看神：法相远近、真身每个姿势、长爪脱手
func _god_look() -> void:
	await _begin(0)
	dir.set("only", "none")
	place(Vector3(0, 0, 30))
	await secs(2.5)
	await shot("god_p1")
	var idol: Node3D = boss.get("idol")
	for e: Array in [["far", Vector3(0, 30, 60), Vector3(0, 88, -190), 70.0], ["face", Vector3(20, 80, -90), Vector3(0, 100, -190), 60.0], ["claw", Vector3(10, 30, 10), Vector3(20, 50, -60), 70.0]]:
		for i in 4:
			_look(e[1], e[2], e[3])
			await get_tree().process_frame
		await shot("god_" + str(e[0]))
	print("[pgt] 法相 ", idol.global_position, " 头 ", idol.call("head_pos"))
	dir.set("manual", false)
	cam.cine_k = 0.0
	await _begin(2)
	dir.set("only", "none")
	place(Vector3(0, 0, 30))
	await secs(2.0)
	await shot("god_p3")
	var bd: Node3D = boss.get("body")
	boss.set("_gap", 99.0)
	for nm: String in ["idle", "lift_l", "wide", "close", "raise", "down", "strum", "swipe", "spin", "hurt", "limp", "hang", "kneel", "wake"]:
		bd.call("pose", nm, 0.3)
		for s: float in [0.35, 0.9]:
			await secs(0.5)
			var c: Vector3 = bd.global_position + Vector3.UP * 15.0
			var f: Vector3 = bd.global_basis.z
			for i in 2:
				_look(c + f * 48.0 + f.cross(Vector3.UP) * 14.0, c, 50.0)
				await get_tree().process_frame
			await shot("gp_%s_%d" % [nm, int(s * 10.0)])
	print("[pgt] 真身 ", bd.global_position, " 胸 ", bd.call("chest_pos"), " 头 ", bd.call("bone_pos", "head"))


func _dash() -> void:
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)]:
		place(Vector3(0, 0, 26))
		await secs(1.2)
		steer(d)
		var p0: Vector3 = pl.global_position
		tap("sprint")
		for i in 14:
			await get_tree().process_frame
			print("[pgt] dash %d 高 %.1f 位移 %s 无敌 %s st %d t %.3f" % [i, pl.global_position.y, str((pl.global_position - p0).snapped(Vector3.ONE * 0.1)), str(pl.dodge_iframes()), int(pl.st), get_process_delta_time()])
		steer(Vector3.ZERO)
	place(Vector3(0, 0, 26))
	await secs(1.0)
	act("jump", true)
	for i in 60:
		await get_tree().process_frame
		if i == 14:
			act("jump", false)
		if i % 4 == 0:
			print("[pgt] jump %d 高 %.2f st %d" % [i, pl.global_position.y, int(pl.st)])


func _perf() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_rec = true
	await secs(4.0)
	_rec = false
	_print_frames("空台")
	for p in 3:
		await _begin(p)
		dir.set("only", "")
		place(Vector3(0, 0, 30))
		await secs(1.0)
		_frames.clear()
		_rc.clear()
		_rg.clear()
		_rec = true
		var t := 0.0
		while t < 22.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			var d := Vector3(0, 0, 30) - pl.global_position
			d.y = 0.0
			steer(d if d.length() > 12.0 else Vector3.ZERO)
		_rec = false
		_print_frames("第 %d 幕" % (p + 1))
	boss.set("hp", float(boss.get("max_hp")) * 0.17)
	boss.call("attack", "ult")
	_rec = true
	await secs(8.0)
	_rec = false
	_print_frames("大招")


class Spy extends Node:
	static var a := 0
	static var b := 0
	static var phys := 0.0
	static var proc := 0.0
	static var acc := 0.0
	var k := 0
	func _physics_process(_dt: float) -> void:
		if k == 0:
			a = Time.get_ticks_usec()
		else:
			acc += float(Time.get_ticks_usec() - a) / 1000.0
	func _process(_dt: float) -> void:
		if k == 0:
			b = Time.get_ticks_usec()
			phys = acc
			acc = 0.0
		else:
			proc = float(Time.get_ticks_usec() - b) / 1000.0


## 找卡顿是哪个节点的 _process：场景树里每个带脚本 _process 的节点后面记一个时刻（--pgspy）
func _spy_tree() -> void:
	while true:
		await get_tree().process_frame
		for nd: Node in get_tree().root.find_children("*", "", true, false):
			if nd.is_processing() and nd.get_script() != null and not nd is Spy and not nd is Tick and not nd.has_meta("pgspy"):
				nd.set_meta("pgspy", true)
				var tk := Tick.new()
				tk.of = str(nd.get_path()).right(70) + " " + str((nd.get_script() as Script).resource_path.get_file())
				tk.process_priority = nd.process_priority
				nd.add_sibling.call_deferred(tk)
		await get_tree().create_timer(0.25).timeout


class Tick extends Node:
	static var last := 0
	static var frame := -1
	static var prev := ""
	var of := ""
	func _process(_dt: float) -> void:
		var now := Time.get_ticks_usec()
		if frame != Engine.get_process_frames():
			frame = Engine.get_process_frames()
			last = now
		elif now - last > 40000:
			print("[pgt] 卡在节点 %.0f ms  从 %s  到 %s" % [float(now - last) / 1000.0, prev, of])
		last = now
		prev = of
