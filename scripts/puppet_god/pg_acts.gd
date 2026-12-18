extends "res://scripts/puppet_god/pg_boss.gd"
## 「牵丝之神」的整段演出和大招（2026-12-16）：登场、换幕、拽神、天罗地网、终结。招式和斩线的规矩在 pg_boss.gd。
## 镜头由导演 pg_director.gd 照着 _mt（这一段演了几秒）摆。故意不写 class_name。

const PULL_N := 11                 # 连按几下攻把神拽下来（不按也会慢慢成）
const CAGE_N := 28

var _cage_r := 34.0
var _cage_c := Vector3.ZERO
var _cage_th: Array = []
var _cage_cord: RefCounted = null
var _cage_ok := 0
var _cage_hurt := -9.0
var _idol_trk := Callable()
var _idol_t := 0.0
var _idol_len := 1.0
var _pull_th: RefCounted = null
var _pull_red: Array = []
var _nape: RefCounted = null
var _fell := false
var _drone: AudioStreamPlayer = null


# ====================================================================
# 登场
# ====================================================================

func rise(at: Vector3) -> void:
	home = Vector3(at.x, 0.0, at.z)
	global_position = home
	visible = true
	set_physics_process(true)
	state = S.RISE
	_state_t = 0.0
	phase = 0
	ult_done = false
	make_body()
	act.assign(["golem"])
	idol.visible = false
	idol.set("gpos", Vector3(0.0, 330.0, GOD.z - 30.0))
	idol.set("look_k", 0.0)
	idol.set("open", false)
	idol.call("snap")
	for h in 2:
		var sd := -1.0 if h == 0 else 1.0
		hand(h).call("go", Vector3(sd * 44.0, 330.0, -150.0), Hand.facing(Vector3(-sd * 0.25, -0.75, 0.7), Vector3(0, -0.7, -0.7)), 1.6)
		hand(h).call("pose", "rest", 0.1)
		hand(h).call("snap")
		_hl[h] = _t + 60.0
	var spots := {"golem": Vector3(0.0, 0.0, 2.0), "eye": Vector3(-40.0, 0.0, -22.0), "dragon": Vector3(40.0, 0.0, -22.0)}
	for k: String in pups:
		var q := pup(k)
		q.visible = true
		q.set("limp", 1.0)
		q.set("limp_goal", 1.0)
		q.set("gpos", (spots[k] as Vector3) + Vector3.UP * float(q.call("low")) * 0.66)
		q.set("yaw_goal", PI + {"golem": 0.0, "eye": 0.25, "dragon": -0.25}[k])
		q.call("hold", "100100", 0.3)
		q.call("snap")


func intro_begin() -> void:
	_box = Pf.snd("pg_box", -3.0)
	level.set("curtain", 1.0)
	# 帘子似的一把丝先垂下来
	for i in 26:
		var x := randf_range(-70.0, 70.0)
		var z := randf_range(-60.0, 30.0)
		_at(0.2 + 0.06 * float(i), func() -> void:
			var th: RefCounted = threads.call("make", Vector3(x * 0.7, 260.0, z - 40.0), Vector3(x, randf_range(2.0, 14.0), z), 0.06)
			th.set("grow", 0.0)
			th.set("sag", 1.0)
			BkFx.run(9.0, func(_nd: Node3D, t: float, _dt: float) -> void:
				th.set("grow", minf(t / 1.1, 1.0))
				th.set("heat", maxf(1.0 - t / 1.6, 0.0))
				if t > 7.6:
					th.set("al", maxf(1.0 - (t - 7.6) / 1.2, 0.0)))
			_at(9.1, func() -> void: threads.call("drop", th)))
	# 一双手拨开云层伸下来
	_at(1.0, func() -> void:
		for h in 2:
			var sd := -1.0 if h == 0 else 1.0
			hand(h).call("go", Vector3(sd * 36.0, 60.0, -56.0), Hand.facing(Vector3(-sd * 0.25, -0.45, 1.0), Vector3(-sd * 0.2, -1.0, 0.2)), 1.5)
			hand(h).call("pose", "hold", 1.2)
		Pf.snd("pg_harp_dn", -2.0, 0.7))
	# 指头落下，丝垂下来，三具依次被提起来
	var seq := [["golem", 2.6], ["eye", 3.9], ["dragon", 5.1]]
	for e: Array in seq:
		_at(float(e[1]), func() -> void: _intro_wake(str(e[0])))
	_at(6.4, func() -> void:
		# 法相压下云层，闭着眼
		idol.visible = true
		idol.set("gpos", GOD)
		idol.set("om", 1.5)
		idol.set("look_k", 0.35)
		Sfx.play("quake", -6.0, 0.5))
	_at(8.7, func() -> void:
		idol.set("open", true)
		idol.set("glow_goal", 1.0)
		idol.set("look_k", 0.55)
		level.set("mood_goal", 1.0)
		Pf.snd("pg_drone", 3.0)
		Pf.snd("pg_click", 4.0, 0.5)
		for h in 2:
			hand(h).set("power_goal", 1.0)
		for k: String in pups:
			pup(k).call("yank", 1.4)
			pup(k).set("live", 1.0)
		Vfx.space_ring(GOD + Vector3(0, 0, 40.0), 70.0, col_main, 1.0, 0.05))
	_at(10.6, func() -> void:
		# 两具收回云上，留一具先跳
		for k: String in ["eye", "dragon"]:
			pup(k).call("go", pup(k).global_position + Vector3(0.0, 190.0, -30.0), 1.7)
		for h in 2:
			_hl[h] = 0.0
			hand(h).set("power_goal", 0.0))
	_at(12.6, func() -> void: _hide_pup("eye"))
	_at(12.65, func() -> void: _hide_pup("dragon"))


func _intro_wake(k: String) -> void:
	var q := pup(k)
	q.call("string_up", threads)
	Pf.snd("pg_harp", -4.0, {"golem": 0.8, "eye": 1.0, "dragon": 1.2}[k])
	for h in 2:
		hand(h).call("pose", "lift", 0.4)
	_at(0.75, func() -> void:
		Pf.snd("pg_click", 4.0, 0.8)
		Pf.snd("pg_tense", -3.0, 0.9)
		q.call("go", q.global_position + Vector3.UP * 11.0, 4.2)
		q.call("yank", 1.6)
		q.call("loop", "idle")
		q.set("live", 1.0)
		hand(0).call("pose", "hold", 0.5)
		hand(1).call("pose", "hold", 0.5)
		var c: Vector3 = q.global_position
		Nv.flare(c, 13.0, 0.35, {"rays": 1.0, "spikes": 0.8, "streak": 1.2, "power": 0.55})
		Nv.embers(c, 7.0, 16, 0.5, 5.0, 1.8)
		_cam(c, 0.4))


func _hide_pup(k: String) -> void:
	if act.has(k):
		return
	pup(k).call("drop_threads", threads)
	pup(k).visible = false


## 登场直接到位（重打 / 测试 / 跳过）
func skip_intro() -> void:
	_jobs.clear()
	if _box != null and is_instance_valid(_box):
		_box.stop()
	idol.visible = true
	idol.set("gpos", GOD)
	idol.set("om", 1.25)
	idol.call("snap")
	idol.set("open", true)
	idol.set("glow_goal", 1.0)
	idol.set("look_k", 0.55)
	level.set("mood_goal", 1.0)
	_bring("golem", true)
	for k: String in ["eye", "dragon"]:
		_hide_pup(k)
	for h in 2:
		_hl[h] = 0.0
		var e := _hand_home(h)
		hand(h).call("go", e[0], e[1], 3.0)
		hand(h).call("snap")


func finish_rise() -> void:
	skip_intro()


func _bring(k: String, instant: bool) -> void:
	var q := pup(k)
	q.visible = true
	q.set("limp_goal", 0.0)
	q.set("burn", 0.0)
	var i := act.find(k)
	var sd := 0.0 if act.size() < 2 else (-21.0 if i == 0 else 21.0)
	var p := _front(33.0, sd, float(q.call("low")) + (2.0 if k == "golem" else 6.0))
	q.call("go", p, 2.4)
	_face(q, tgt_pos())
	if instant:
		q.set("limp", 0.0)
		q.call("snap")
	q.call("string_up", threads, instant)
	q.call("loop", "idle")


# ====================================================================
# 换幕
# ====================================================================

func _shift(to: int) -> void:
	if not puppet:
		net_event.emit("ph", [to])
	_cancel()
	_clear_free()
	_busy.clear()
	state = S.SHIFT
	phase = to
	for h in 2:
		_open_left[h] = 0.0
		_dead_hand[h] = 0.0
		_hl[h] = _t + 60.0
	out_left.clear()
	for k: String in pups:
		pup(k).call("relax_all")
		pup(k).call("untrack")
	idol.set("tilt", 0.0)
	_mode = "duo" if to == 1 else "pull"
	_mt = 0.0
	if to == 1:
		phase_changed.emit(1)
		_seq_duo()
	else:
		_seq_pull()


## 第二幕：神嫌这一具不好玩，松手扔了；两只手各提起一具，从云里落下来
func _seq_duo() -> void:
	var g := pup("golem")
	Pf.snd("pg_harp_dn", 0.0, 0.8)
	for h in 2:
		hand(h).call("pose", "press", 0.2)
	_at(0.35, func() -> void:
		g.call("drop_threads", threads)
		g.set("limp_goal", 1.0)
		g.call("go", Vector3(g.global_position.x, float(g.call("low")) * 0.66, g.global_position.z), 4.5))
	_at(0.95, func() -> void:
		Pf.slam(Vector3(g.global_position.x, 0.0, g.global_position.z), 9.0)
		_cam(g.global_position, 0.6))
	_at(1.1, func() -> void:
		for h in 2:
			var sd := -1.0 if h == 0 else 1.0
			hand(h).call("go", Vector3(sd * 52.0, 150.0, -96.0), Hand.facing(Vector3(-sd * 0.2, -0.2, 1.0), Vector3.DOWN), 2.2)
			hand(h).call("pose", "hold", 0.5))
	for i in 22:
		_at(1.2 + 0.09 * float(i), func() -> void:
			g.set("burn", minf(0.1 + float(i) / 20.0, 1.0))
			Pf.dust(g.global_position + Vector3.UP * (float(i) * 0.5 - 4.0), 6.0, 5))
	_at(3.3, func() -> void: g.visible = false)
	_at(2.0, func() -> void:
		act.assign(["eye", "dragon"])
		for k: String in act:
			var i := act.find(k)
			var q := pup(k)
			q.visible = true
			q.set("burn", 0.0)
			q.set("limp", 0.5)
			q.set("limp_goal", 0.5)
			q.set("gpos", _front(34.0, -21.0 if i == 0 else 21.0, 170.0))
			_face(q, tgt_pos())
			q.call("snap")
			q.call("string_up", threads, true)
			q.call("loop", "idle")
			q.call("go", _front(34.0, -21.0 if i == 0 else 21.0, 17.0), 2.9)
		for h in 2:
			_hl[h] = 0.0)
	_at(3.2, func() -> void:
		for k: String in act:
			var q := pup(k)
			q.set("limp_goal", 0.0)
			q.call("yank", 1.7)
			q.set("live", 1.0)
			Nv.flare(q.global_position, 14.0, 0.35, {"rays": 1.0, "spikes": 0.8, "streak": 1.2, "power": 0.5})
		for h in 2:
			hand(h).call("pose", "lift", 0.15)
			hand(h).set("shake", 0.5)
		Pf.snd("pg_tense", 2.0, 0.8)
		Pf.snd("pg_click", 4.0, 0.7)
		_cam(_front(34.0), 0.5))
	_at(4.6, func() -> void:
		_mode = ""
		state = S.IDLE
		_gap = 0.5)


# ====================================================================
# 拽神
# ====================================================================

func _seq_pull() -> void:
	var al := act.duplicate()
	Pf.snd("pg_drone", 2.0, 0.8)
	# 傀儡谢幕：线齐断，化成金尘
	for k: String in al:
		var q := pup(k)
		for l: RefCounted in q.get("lines"):
			if l.get("th") != null:
				q.call("sever", l, threads)
		q.set("limp_goal", 1.0)
		q.call("go", Vector3(q.global_position.x, float(q.call("low")) * 0.66, q.global_position.z), 3.2)
		for i in 18:
			_at(0.5 + 0.08 * float(i), func() -> void:
				q.set("burn", minf(0.1 + float(i) / 16.0, 1.0))
				Pf.dust(q.global_position, 8.0, 5, 10.0))
		_at(2.1, func() -> void: q.visible = false)
	act.clear()
	idol.set("shake", 0.6)
	for h in 2:
		var sd := -1.0 if h == 0 else 1.0
		hand(h).call("go", Vector3(sd * 66.0, 96.0, -128.0), Hand.facing(Vector3(-sd * 0.3, -0.35, 1.0), Vector3(-sd * 0.3, -1.0, 0.0)), 2.4)
		hand(h).call("pose", "flick0", 0.5)
		hand(h).set("power_goal", 1.0)
	_at(1.75, func() -> void:
		for h in 2:
			hand(h).call("pose", "flick1", 0.08)
		Pf.snd("pg_harp_dn", 2.0, 0.9)
		idol.set("look_k", 0.8)
		# 上百根丝钉向主角
		for i in 46 if not mobile else 26:
			var a := TAU * float(i) / 46.0 + randf() * 0.2
			var src := Vector3(cos(a) * randf_range(40.0, 120.0), randf_range(70.0, 170.0), -90.0 + sin(a) * 60.0)
			var th: RefCounted = threads.call("make", src, player.center(), 0.045)
			th.set("red", 1.0)
			th.set("taut", 1.0)
			th.set("heat", 1.0)
			th.set("grow", -0.02 * float(i % 12))
			_pull_red.append([th, Nv.rand_dir() * 1.1]))
	_at(2.25, func() -> void:
		Pf.snd("pg_snap", -4.0, 0.7)
		_cam(player.center(), 0.5)
		Nv.flare(player.center(), 5.0, 0.3, {"rays": 0.8, "spikes": 1.0, "power": 0.6, "pal": Pf.PAL_GOD}))
	_at(3.3, func() -> void:
		# 缠住他的这一把丝，另一头也拴在神自己的脸上
		_mode = "pull_qte"
		_pull = 0.0
		_presses = 0
		_pull_th = threads.call("make", _idol_tie(), player.center(), 0.055)
		_pull_th.set("taut", 1.0)
		_pull_th.set("heat", 1.0)
		for e: Array in _pull_red:
			(e[0] as RefCounted).set("heat", 0.15)
		Nv.flare(player.center(), 7.0, 0.35, {"rays": 1.0, "spikes": 1.4, "spike_n": 4.0, "ring": 1.0, "power": 0.7})
		Pf.snd("pg_tense", 4.0, 0.7))


func _idol_tie() -> Vector3:
	return idol.call("gem_pos")


## 导演：主角按了一下攻（拽一把）
func pull_press() -> void:
	if _mode != "pull_qte":
		return
	_presses += 1
	_tug(1.0 / float(PULL_N))


func _tug(k: float) -> void:
	_pull = minf(_pull + k, 1.0)
	idol.set("shake", 1.0)
	idol.set("crack_goal", _pull * 0.5)
	idol.set("tilt", 0.20 * _pull)
	idol.set("gpos", GOD + Vector3(0.0, -24.0 * _pull, 34.0 * _pull))
	for h in 2:
		hand(h).set("shake", 0.9)
		hand(h).call("pose", "claw", 0.15)
	Pf.snd("pg_tense", 1.0, 0.75 + 0.5 * _pull)
	_cam(player.center(), 0.35)
	var p: Vector3 = _idol_tie()
	Pf.porcelain(p, 8, 24.0, 2.2)
	var pc := player.center()
	Nv.sparks(pc + (p - pc).normalized() * 1.5, 10, 16.0, 0.35, (p - pc).normalized(), 0.8, 0.4)
	if _pull >= 1.0 and _mode == "pull_qte":
		_mode = "pull_fall"
		_fall_god()


func _fall_god() -> void:
	_mt = 0.0
	Combat.slowmo(0.3, 0.45, 0.5)
	Pf.snd("pg_snap", 4.0, 0.6)
	Sfx.play("guard_break", 3.0, 0.6)
	for e: Array in _pull_red:
		threads.call("cut", e[0], randf_range(0.3, 0.95), 1.6)
	_pull_red.clear()
	for h in 2:
		var sd := -1.0 if h == 0 else 1.0
		hand(h).call("go", Vector3(sd * 90.0, 170.0, -190.0), Hand.facing(Vector3(-sd * 0.2, 0.9, 0.4), Vector3(0, 0, 1)), 1.4)
		hand(h).call("pose", "limp", 0.5)
		hand(h).set("power_goal", 0.0)
	var p0 := idol.global_position
	var to := Vector3(-12.0, 34.0, -146.0)
	idol.set("look_k", 0.0)
	_idol_trk = func(u: float) -> Vector3:
		return Vector3(lerpf(p0.x, to.x, u), lerpf(p0.y, to.y, u * u * u) + 10.0 * sin(u * PI) * (1.0 - u), lerpf(p0.z, to.z, u))
	_idol_t = 0.0
	_idol_len = 1.25
	idol.set("tilt", 0.34)
	_at(1.25, func() -> void:
		var c := Vector3(-34.0, 6.0, -126.0)
		idol.set("crack_goal", 0.95)
		idol.set("shake", 1.0)
		idol.set("glow_goal", 0.25)
		idol.set("gpos", to)
		# 法相碎了，剩一座歪在云里的莲座
		BkFx.run(1.5, func(_nd: Node3D, t: float, _dt: float) -> void:
			if state == S.SHIFT:
				idol.set("burn", clampf((t - 0.25) / 1.1, 0.0, 1.0)))
		_at(1.45, func() -> void: idol.set("husk", true))
		Pf.porcelain(c + Vector3.UP * 24.0, 60, 52.0, 3.4)
		Pf.burst(c + Vector3.UP * 20.0, 40.0, 50)
		Nv.ring(Vector3(0, 0.3, -70.0), 14.0, 120.0, 1.0, 14.0)
		Nv.flare(c + Vector3.UP * 14.0, 60.0, 0.4, {"rays": 1.2, "spikes": 0.6, "streak": 1.4, "power": 0.6})
		for i in Nv.cnt(26):
			var d := Vector3(randf_range(-1.0, 1.0), randf_range(0.0, 0.6), randf_range(0.1, 0.8))
			Nv.emit(Nv.SMOKE, c + Vector3(randf_range(-50.0, 50.0), 0.0, 0.0), d * 46.0, randf_range(1.2, 2.2), 14.0, 34.0, 0.0, 1.6, 2.0, 0.0, randf_range(-0.3, 0.3), Pf.pale())
		Sfx.play("brk_collapse", 5.0, 0.6)
		Sfx.play("slam", 5.0, 0.45)
		Sfx.play("shatter", 4.0, 0.5)
		ComicSfx.pop(Vector3(38.0, 52.0, -110.0), "CRASH!!", {"size": 3.4, "tilt": -0.1})
		if player.cam != null:
			player.cam.add_trauma(1.0)
		if _pull_th != null:
			threads.call("fade", _pull_th, 0.5)
			_pull_th = null)
	# 法相的碎光里，真身落下来
	_at(2.5, func() -> void:
		make_body()
		body.visible = true
		body.set("gpos", to + Vector3(6.0, -8.0, 18.0))
		body.call("face", Vector3(0, 0, 1))
		body.call("pose", "limp", 0.05)
		body.call("snap")
		body.set("om", 1.1)
		body.set("open", false)
		body.set("gpos", Vector3(4.0, 11.0, -62.0))
		Pf.snd("pg_harp", 2.0, 0.6)
		Nv.embers(body.global_position + Vector3.UP * 12.0, 12.0, 30, 0.8, 6.0, 2.4))
	_at(4.0, func() -> void:
		body.call("pose", "wide", 0.9)
		body.set("open", true)
		body.set("glow_goal", 1.0)
		Pf.snd("pg_drone", 2.0, 1.2)
		Nv.set_palette(Pf.PAL_GOD)
		phase_changed.emit(2)
		level.set("weave_goal", 1.0)
		Nv.ring(Vector3(4.0, 0.3, -62.0), 6.0, 60.0, 0.9, 8.0)
		for h in 2:
			_at(0.25 * float(h), func() -> void:
				_own_claw(h, true)
				_restring_wrist(h))
			_at(0.25 * float(h) + 0.32, func() -> void:
				Pf.snd("pg_click", 4.0, 0.7)
				_cam(body.global_position, 0.4)
				Nv.flare(hand(h).global_position, 9.0, 0.3, {"spikes": 1.2, "spike_n": 4.0, "streak": 0.8, "power": 0.6, "pal": Pf.PAL_GOD})))
	_at(5.9, func() -> void:
		body.call("pose", "idle", 0.6)
		body.set("om", 2.2)
		level.set("weave_goal", 0.0)
		_mode = ""
		state = S.IDLE
		_gap = 0.4)


## 长爪换成真身的大小和颜色，扣到胳膊上
func _own_claw(h: int, fly := false) -> void:
	var hd := hand(h)
	hd.call("set_unit", float(body.get("unit")))
	hd.call("reskin", "true")
	hd.call("pose", "rest", 0.2)
	if fly:
		# 先收到身后，再一左一右飞回来扣上
		var sd := -1.0 if h == 0 else 1.0
		hd.call("go", body.global_position + Vector3(sd * 34.0, 44.0, -20.0), Hand.facing(Vector3(-sd, 0.3, 0.4), Vector3(0, -1, 0.3)), 3.0)
		hd.call("snap")
	hd.call("attach", body)
	if not fly:
		hd.call("snap")
	_hl[h] = 0.0


## 直接跳到第 p 幕（测试 / 试玩参数）
func jump_to(p: int) -> void:
	skip_intro()
	if p <= 0:
		return
	hp = phase_at[p - 1] * max_hp
	phase = p
	pup("golem").call("drop_threads", threads)
	pup("golem").visible = false
	if p == 1:
		act.assign(["eye", "dragon"])
		_bring("eye", true)
		_bring("dragon", true)
		phase_changed.emit(1)
		return
	act.clear()
	make_body()
	body.visible = true
	idol.set("husk", true)
	idol.call("snap")
	body.set("gpos", _front(30.0, 0.0, 3.0))
	body.call("face", _flat(tgt_pos() - (body.get("gpos") as Vector3)))
	body.call("snap")
	body.set("glow_goal", 1.0)
	body.set("om", 2.2)
	Nv.set_palette(Pf.PAL_GOD)
	for h in 2:
		_own_claw(h)
		_restring_wrist(h)
	phase_changed.emit(2)


# ====================================================================
# 每帧（演出 / 大招）
# ====================================================================

func _tick_mode(dt: float) -> void:
	_mt += dt
	if _idol_trk.is_valid():
		_idol_t += dt
		var u := clampf(_idol_t / _idol_len, 0.0, 1.0)
		idol.global_position = _idol_trk.call(u)
		idol.set("vel", Vector3.ZERO)
		if u >= 1.0:
			_idol_trk = Callable()
	var pc := player.center() if player != null else Vector3.ZERO
	if not _pull_red.is_empty():
		for e: Array in _pull_red:
			var th: RefCounted = e[0]
			th.set("b", pc + (e[1] as Vector3))
			th.set("grow", minf(float(th.get("grow")) + dt * 2.6, 1.0))
			th.set("sag", 0.0)
	if _pull_th != null:
		_pull_th.set("a", _idol_tie())
		_pull_th.set("b", pc)
		_pull_th.set("sag", 0.0)
	if _mode == "pull_qte":
		# 不按也会慢慢成（约 6 秒）
		_pull = minf(_pull + dt / 6.0, 1.0)
		idol.set("gpos", GOD + Vector3(0.0, -24.0 * _pull, 34.0 * _pull))
		if _pull >= 1.0:
			_tug(0.0)
	if _mode == "cage":
		_tick_cage(dt)


func pull_k() -> float:
	return _pull


# ====================================================================
# 大招：天罗地网
# ====================================================================

func _ult_begin() -> void:
	ult_done = true
	_clear_free()
	_busy.clear()
	_mode = "cage"
	_mt = 0.0
	ult_left = 99.0
	_cage = {"i": -1, "left": -1.0, "total": 1.0}
	_cage_ok = 0
	for h in 2:
		_open_left[h] = 0.0
		if _dead_hand[h] > 0.0:
			_dead_hand[h] = 0.0
			_restring_wrist(h)
		_hl[h] = _t + 60.0
	ult_state.emit(true)
	Pf.snd("pg_drone", 4.0, 0.9)
	Sfx.play("fj_warn", 0.0, 0.5)
	var c := _ground_tgt()
	var f2 := Vector2(c.x, c.z).limit_length(66.0)
	_cage_c = Vector3(f2.x, 0.0, f2.y)
	var f := _to_god(_cage_c)
	body.set("gpos", _cage_c + f * 62.0 + Vector3.UP * 20.0)
	body.call("pose", "raise", 0.6)
	body.call("face", -f)
	body.set("bob", 1.0)
	level.set("weave_goal", 1.0)
	for h in 2:
		var sd := -1.0 if h == 0 else 1.0
		hand(h).call("go", _cage_c + f * 50.0 + f.cross(Vector3.UP) * sd * 30.0 + Vector3.UP * 42.0, Hand.facing(Vector3.UP * 0.6 - f * 0.6, -f - Vector3.UP * 0.3), 2.4)
		hand(h).call("pose", "claw", 0.5)
		hand(h).set("power_goal", 1.0)
	# 整座城倒吊下来：五栋楼悬在头顶，一重比一重低
	for i in 7:
		var a := TAU * float(i) / 6.0
		var rr := 0.0 if i == 6 else 24.0
		var b := Pf.building(Vector3(15.0, 40.0 + 10.0 * float(i % 3), 15.0), randf())
		add_child(b)
		_free_fx.append(b)
		b.set_meta("off", Vector3(cos(a) * rr, 0.0, sin(a) * rr))
		b.global_position = _cage_c + (b.get_meta("off") as Vector3) + Vector3.UP * 240.0
		b.rotation.y = a
		var th: RefCounted = threads.call("make", b.global_position + Vector3.UP * 180.0, b.global_position, 0.12)
		b.set_meta("th", th)
	_cage["h"] = 240.0
	_cage["h_goal"] = 112.0
	_at(1.5, func() -> void: _cage_ring(0))


func _cage_ring(i: int) -> void:
	_cage["i"] = i
	_cage["left"] = 5.2 if i < 2 else 5.8
	_cage["total"] = _cage["left"]
	_cage["h_goal"] = [112.0, 84.0, 58.0][i]
	_cage_r = 30.0
	var p := _ground_tgt()
	var f2 := Vector2(p.x, p.z).limit_length(72.0)
	_cage_c = Vector3(f2.x, 0.0, f2.y)
	_drop_cage(false)
	for j in CAGE_N:
		var th: RefCounted = threads.call("make", Vector3.ZERO, Vector3.ZERO, 0.095)
		th.set("red", 1.0)
		th.set("heat", 0.5)
		th.set("taut", 1.0)
		th.set("grow", 0.0)
		_cage_th.append(th)
	Pf.snd("pg_harp_dn", 2.0, 0.8 + 0.12 * float(i))
	for h in 2:
		hand(h).call("pose", "grab", 1.2)
		hand(h).set("shake", 0.4)
	# 哪一根是金的：第一重在面前；第二重半路换位；第三重先假闪两下
	var front := _cage_ang_of(tgt_pos() + _to_god(tgt_pos()) * 10.0)
	match i:
		0:
			_at(0.55, func() -> void: _cage_gold(front))
		1:
			_at(0.45, func() -> void: _cage_gold(front + CAGE_N / 4))
			_at(1.9, func() -> void:
				if _cage_cord != null and int(_cage["i"]) == 1:
					_cage_ungold()
					Pf.snd("pg_click", 2.0, 1.3)
					_at(0.25, func() -> void:
						if int(_cage["i"]) == 1 and _mode == "cage":
							_cage_gold(front - CAGE_N / 4)))
		2:
			_at(0.45, func() -> void: _cage_fake(front + CAGE_N / 3))
			_at(1.1, func() -> void: _cage_fake(front - CAGE_N / 3))
			_at(1.85, func() -> void: _cage_gold(front + (3 if randf() < 0.5 else -3)))


func _cage_ang_of(p: Vector3) -> int:
	return posmod(int(round(atan2(p.z - _cage_c.z, p.x - _cage_c.x) / TAU * float(CAGE_N))), CAGE_N)


func _cage_pt(j: int, y: float) -> Vector3:
	var a := TAU * float(j) / float(CAGE_N) + 0.10 * sin(_t * 0.7)
	var r := _cage_r * (1.0 - y / 62.0 * 0.8)
	return _cage_c + Vector3(cos(a) * r, y, sin(a) * r)


func _cage_gold(j: int) -> void:
	if _mode != "cage":
		return
	j = posmod(j, CAGE_N)
	_cage["gold"] = j
	var c: RefCounted = cord("tmpcage", func() -> Vector3: return _cage_pt(j, 52.0), func() -> Vector3: return _cage_pt(j, 0.0), "唯一绷直的线")
	c.set("lo", 0.05)
	c.set("hi", 0.5)
	c.set("w", 0.18)
	(c.get("th") as RefCounted).set("w", 0.085)
	c.set("on_cut", func() -> void:
		_cage_cord = null
		_cage_break())
	_cage_cord = c
	cord_tense(c, 20.0)
	Nv.flare(_cage_pt(j, 8.0), 5.0, 0.3, {"spikes": 1.4, "spike_n": 4.0, "ring": 1.0, "power": 0.7, "pal": Pf.PAL_SILK})


func _cage_ungold() -> void:
	if _cage_cord != null:
		cord_drop(_cage_cord)
		_cage_cord = null


func _cage_fake(j: int) -> void:
	j = posmod(j, CAGE_N)
	if _mode != "cage" or j >= _cage_th.size():
		return
	var th: RefCounted = _cage_th[j]
	th.set("red", 0.35)
	th.set("heat", 1.0)
	Pf.snd("pg_tense", -8.0, 1.7)
	_at(0.4, func() -> void:
		th.set("red", 1.0)
		th.set("heat", 0.5))


func _drop_cage(snap: bool) -> void:
	for th: RefCounted in _cage_th:
		if snap:
			threads.call("cut", th, randf_range(0.2, 0.8), 1.3)
		else:
			threads.call("fade", th, 0.35)
	_cage_th.clear()


func _tick_cage(dt: float) -> void:
	_cage["h"] = lerpf(float(_cage["h"]), float(_cage["h_goal"]), 1.0 - exp(-1.6 * dt))
	for b in _free_fx:
		if is_instance_valid(b) and (b as Node).has_meta("off"):
			var n := b as Node3D
			n.global_position = _cage_c + (n.get_meta("off") as Vector3) + Vector3.UP * (float(_cage["h"]) + 1.5 * sin(_t * 0.8 + n.rotation.y * 3.0))
			var th: RefCounted = n.get_meta("th")
			th.set("b", n.global_position)
			th.set("a", n.global_position + Vector3.UP * 180.0)
	if int(_cage["i"]) < 0 or float(_cage["left"]) < 0.0:
		return
	_cage["left"] = float(_cage["left"]) - dt
	var u := 1.0 - clampf(float(_cage["left"]) / float(_cage["total"]), 0.0, 1.0)
	_cage_r = lerpf(30.0, 7.0, u)
	for j in _cage_th.size():
		var th: RefCounted = _cage_th[j]
		th.set("a", _cage_pt(j, 56.0))
		th.set("b", _cage_pt(j, 0.0))
		th.set("grow", minf(float(th.get("grow")) + dt * 2.4, 1.0))
		th.set("al", 0.0 if _cage_cord != null and int(_cage.get("gold", -1)) == j else 1.0)
	# 笼壁：碰着就割一下、弹回来
	var p := player.global_position
	var dv := Vector2(p.x - _cage_c.x, p.z - _cage_c.z)
	var lim := _cage_r * (1.0 - clampf(p.y / 62.0, 0.0, 0.9) * 0.8) - 1.2
	if dv.length() > lim and u > 0.06:
		if _t - _cage_hurt > 0.9:
			_cage_hurt = _t
			_hit("cagewall%d" % int(_t * 10.0), {"dmg": 7.0, "heavy": false, "kb": 4.0}, _cage_c + Vector3(dv.x, p.y, dv.y) * 1.3)
			Nv.sparks(player.center(), 10, 14.0, 0.4)
		dv = dv.normalized() * lim
		player.global_position.x = _cage_c.x + dv.x
		player.global_position.z = _cage_c.z + dv.y
	if float(_cage["left"]) <= 0.0:
		_cage["left"] = -1.0
		_cage_fail()


## 斩断了金线：这一重整个崩开
func _cage_break() -> void:
	if _mode != "cage":
		return
	_cage_ok += 1
	stats2["cage"] = int(stats2["cage"]) + 1
	_cage["left"] = -1.0
	_drop_cage(true)
	Pf.snd("pg_harp", 3.0, 1.0 + 0.2 * float(_cage_ok))
	Nv.ring(_cage_c + Vector3.UP * 0.3, _cage_r, _cage_r + 34.0, 0.7, 8.0)
	body.set("shake", 0.8)
	_cage_next()


## 笼子收死：勒一下，接着下一重
func _cage_fail() -> void:
	_cage_ungold()
	_drop_cage(true)
	_hit("cage%d" % int(_cage["i"]), {"dmg": 30.0, "heavy": true, "kb": 10.0, "launch": "up", "brk": true}, _cage_c)
	Nv.flare(player.center(), 8.0, 0.3, {"rays": 0.8, "spikes": 1.2, "power": 0.7})
	_cam(player.center(), 0.8)
	_cage_next()


func _cage_next() -> void:
	var i := int(_cage["i"])
	if i < 2:
		_at(0.75, func() -> void:
			if _mode == "cage":
				_cage_ring(i + 1))
		return
	_at(0.5, func() -> void: _cage_end())


func _cage_end() -> void:
	_mt = 0.0
	_cage["i"] = -1
	level.set("weave_goal", 0.0)
	var win := _cage_ok >= 2
	ult_left = -1.0
	var bl: Array = []
	for b in _free_fx:
		if is_instance_valid(b) and (b as Node).has_meta("off"):
			bl.append(b)
			threads.call("cut", (b as Node).get_meta("th"), 0.9)
			(b as Node).remove_meta("off")
	_free_fx.clear()
	_mode = "cage_end"
	for h in 2:
		hand(h).set("power_goal", 0.0)
	if win:
		# 线一断，城砸的是神自己
		Combat.slowmo(0.35, 0.35, 0.4)
		for i in bl.size():
			var b: Node3D = bl[i]
			var p0 := b.global_position
			var dl := 0.10 * float(i)
			var rot := Vector3(randf_range(-2, 2), 0.0, randf_range(-2, 2))
			Nv.run(1.2 + dl, func(nd: Node3D, t: float, dt: float) -> void:
				if not is_instance_valid(b):
					return
				var u := clampf((t - dl) / 0.62, 0.0, 1.0)
				var to: Vector3 = (body.call("chest_pos") as Vector3) + Vector3(float(i - 3) * 3.0, 0.0, 0.0)
				b.global_position = p0.lerp(to, u * u)
				b.rotation += rot * dt
				if u >= 1.0:
					if i % 2 == 0:
						Pf.porcelain(to, 16, 34.0, 2.0)
						Sfx.play("brk_concrete_l", 2.0, 0.7)
					b.queue_free()
					nd.queue_free())
		_at(0.66, func() -> void: _city_hit(body.call("chest_pos"), 1.3))
		_at(1.35, func() -> void:
			_lose(0.02 * max_hp, body.call("chest_pos"))
			_mode = ""
			ult_state.emit(false)
			if alive():
				_god_down(8.0))
		return
	# 没破开：整座城砸下来，落点先画圈
	for i in mini(bl.size(), 4):
		var bx: Array = [bl[i]]      # 装在数组里再给闭包：楼先释放了也不报「捕获的对象没了」
		var lead := 1.0 + 0.45 * float(i)
		_at(lead - 1.0, func() -> void:
			var tp := _ground_tgt(0.2)
			_sigil(tp, 10.0, 1.0, {"pal": Pf.PAL_GOD})
			_say("side", 1.0, tp, 10.0)
			var p0 := tp + Vector3.UP * 60.0
			Nv.run(0.98, func(_nd: Node3D, t: float, _dt: float) -> void:
				if is_instance_valid(bx[0]):
					(bx[0] as Node3D).global_position = p0.lerp(tp + Vector3.UP * 16.0, clampf((t - 0.45) / 0.55, 0.0, 1.0) ** 2))
			_at(1.0, func() -> void:
				if is_instance_valid(bx[0]):
					(bx[0] as Node3D).queue_free()
				Pf.slam(tp, 10.0)
				Pf.porcelain(tp + Vector3.UP * 5.0, 20, 24.0, 1.8)
				_cam(tp, 0.6)
				if _in_disc(tp, 10.0, 0.0, 30.0):
					_hit("cityfall%d" % i, {"dmg": 20.0, "heavy": true, "kb": 24.0, "launch": "up"}, tp)))
	for i in range(4, bl.size()):
		(bl[i] as Node).queue_free()
	_at(3.4, func() -> void:
		_mode = ""
		ult_state.emit(false)
		state = S.IDLE
		_gap = 0.8
		body.call("pose", "idle", 0.5)
		for h in 2:
			_hl[h] = 0.0)


func _tick_ult(_dt: float) -> void:
	pass


func _ult_end(_cleared: bool) -> void:
	pass


# ====================================================================
# 终结
# ====================================================================

func _die() -> void:
	if not puppet:
		net_event.emit("die", [])
	_cancel()
	_clear_free()
	_drop_cage(false)
	for c: RefCounted in cords.duplicate():
		cord_drop(c)
	state = S.DYING
	hp = 0.0
	_mode = "final"
	_mt = 0.0
	_fell = false
	for p: BkPart in parts.values():
		p.set_foe(false)
	Combat.hitstop(0.2, 0.0)
	Combat.slowmo(0.3, 0.4, 0.5)
	Pf.snd("pg_drone", 2.0, 0.6)
	for h in 2:
		_open_left[h] = 0.0
		_dead_hand[h] = 0.0
		_hl[h] = _t + 60.0
		hand(h).set("power_goal", 0.0)
		hand(h).call("attach", body)
	# 神被后颈上的线吊了起来 —— 原来提线的人，也一直被提着
	var f := _flat(tgt_pos() - body.global_position)
	var at := _front(20.0, 0.0, 0.0)
	body.set("gpos", at + Vector3.UP * 7.0)
	body.set("om", 2.6)
	body.set("bob", 0.6)
	body.call("face", f)
	body.call("pose", "hang", 0.7)
	body.set("step_fps", 9.0)
	body.set("crack_goal", 0.8)
	_at(0.9, func() -> void:
		Pf.snd("pg_click", 4.0, 0.6)
		var c: RefCounted = cord("nape", func() -> Vector3: return body.global_position + Vector3(0.0, 320.0, 0.0), func() -> Vector3: return body.call("nape"), "神自己的线")
		c.set("need", 1)
		c.set("lo", 0.01)
		c.set("hi", 0.06)
		(c.get("th") as RefCounted).set("w", 0.10)
		c.set("on_cut", func() -> void: _final_cut())
		c.set("on_miss", func() -> void: _final_auto())
		_nape = c
		cord_tense(c, 4.2)
		Nv.flare(body.call("nape"), 7.0, 0.5, {"spikes": 1.4, "spike_n": 4.0, "streak": 1.0, "ring": 1.0, "power": 0.7, "pal": Pf.PAL_SILK}))


## 没人去斩：线自己也撑不住了
func _final_auto() -> void:
	if _fell:
		return
	var c := _nape
	_nape = null
	if c != null and c.get("th") != null:
		Pf.snap(c.get("cut_p"), Vector3.UP, 1.6)
		threads.call("cut", c.get("th"), 0.94)
		c.set("th", null)
		cord_drop(c)
	_final_cut()


func _final_cut() -> void:
	if _fell:
		return
	_fell = true
	_mt = 0.0
	_mode = "final_fall"
	Combat.slowmo(0.18, 1.0, 0.9)
	Pf.snd("pg_snap", 6.0, 0.55)
	var c0: Vector3 = body.call("nape")
	Nv.set_palette(Pf.PAL_SILK)
	Nv.slash(c0 + Vector3.UP * 2.0, Basis(Vector3(0, 0, 1), 0.25), 26.0, 2.7, 0.06, 0.5, 0.14)
	Nv.flare(c0, 24.0, 0.5, {"rays": 1.0, "spikes": 1.2, "spike_n": 4.0, "streak": 1.6, "ring": 1.0, "core_r": 0.08, "power": 0.8})
	Pf.burst(c0, 18.0, 46)
	_cam(c0, 1.0)
	body.call("pose", "limp", 0.5)
	body.set("step_fps", 0.0)
	body.set("om", 1.1)
	body.set("bob", 0.0)
	body.set("gpos", Vector3(body.global_position.x, 0.0, body.global_position.z))
	body.set("glow_goal", 0.0)
	level.set("dawn_goal", 1.0)
	level.set("mood_goal", 0.0)
	idol.set("glow_goal", 0.0)
	# 漫天的线一起断，化成光雨
	BkFx.run(3.2, func(_nd: Node3D, t: float, _dt: float) -> void:
		threads.set("bg_fade", maxf(1.0 - t / 2.2, 0.0))
		idol.set("l_burn", clampf((t - 0.5) / 2.4, 0.0, 1.0))
		if randf() < 0.75:
			var a := randf() * TAU
			var r := randf_range(6.0, 70.0)
			Nv.emit(Nv.SPARK, body.global_position + Vector3(cos(a) * r, randf_range(40.0, 80.0), sin(a) * r), Vector3(0, -22.0, 0), 1.8, 0.4, 0.1, 1.0, 0.0, -2.0, 3.0))
	for i in 8:
		_at(0.3 + 0.3 * float(i), func() -> void:
			Pf.dust((idol.get("lotus") as Node3D).global_position + Vector3(0, 70.0, 10.0), 50.0, 9, 8.0))
	_at(0.8, func() -> void: body.set("open", false))
	# 神跪坐下来，一直朝着主角
	BkFx.run(6.4, func(_nd: Node3D, _t2: float, _dt: float) -> void:
		if body != null and is_instance_valid(body):
			body.call("face", _flat(player.global_position - body.global_position)))
	_at(1.3, func() -> void:
		body.set("om", 2.6)
		body.call("pose", "kneel", 0.9)
		Pf.snd("pg_harp", 2.0, 0.9))
	_at(2.4, func() -> void:
		_box = Pf.snd("pg_box", -4.0, 0.92)
		Nv.ring(Vector3(body.global_position.x, 0.3, body.global_position.z), 3.0, 26.0, 1.2, 3.0))
	# 抬起头、自己睁开眼 —— 第一个没人牵着的动作
	_at(3.2, func() -> void:
		body.call("pose", "wake", 1.0)
		# 第一缕晨光照到脸上
		var f1 := _flat(player.global_position - body.global_position)
		var dl: RefCounted = body.get("doll")
		var s0: Variant = (dl.get("mat") as ShaderMaterial).get_shader_parameter("sun_dir")
		var a0: Vector3 = s0 if s0 is Vector3 else Vector3(0.35, 0.8, 0.45)
		var a1 := (f1 * 0.9 + Vector3.UP * 0.55 + f1.cross(Vector3.UP) * 0.25).normalized()
		BkFx.run(1.2, func(_nd: Node3D, t: float, _dt: float) -> void:
			dl.call("put", "sun_dir", a0.lerp(a1, smoothstep(0.0, 1.0, t / 1.0)).normalized())))
	_at(3.9, func() -> void:
		body.set("open", true)
		body.set("glow_goal", 1.0)
		# 被牵着的时候眼里是红的；线断了，才第一次是神自己的颜色
		BkFx.run(0.7, func(_nd: Node3D, t: float, _dt: float) -> void:
			body.set("free", clampf(t / 0.6, 0.0, 1.0)))
		Nv.glints(body.call("bone_pos", "head") as Vector3, 5.0, 8, 1.0, 1.0))
	_at(5.2, func() -> void: body.call("pose", "free", 0.5))      # 张开手臂 —— 再没有线
	_at(5.5, func() -> void:
		BkFx.run(2.2, func(_nd: Node3D, t: float, _dt: float) -> void:
			body.set("burn", clampf(t / 2.0, 0.0, 1.0))
			for h in 2:
				hand(h).set("burn", clampf(t / 2.0, 0.0, 1.0))
			if randf() < 0.8:
				Pf.dust(body.global_position + Vector3.UP * (4.0 + 12.0 * t / 2.0), 4.0, 3, 9.0)))
	_at(6.3, func() -> void: died.emit())
	_at(8.0, func() -> void:
		state = S.DEAD
		visible = false
		body.visible = false
		idol.visible = false
		for h in 2:
			hand(h).visible = false
		set_physics_process(false))


func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	if state == S.DYING:
		if _mode == "final" and p.has_meta("ln"):
			return _line_hit(p, p.get_meta("ln"), info, from)
		return -1
	return super(p, info, from)


## 导演拆场 / 重来
func clean() -> void:
	_jobs.clear()
	for e: Array in _wrap_th:
		threads.call("fade", e[0], 0.2)
	_wrap_th.clear()
	for e: Array in _arm_th:
		threads.call("drop", e[2])
	_arm_th.clear()
	_wrap = 0.0
	for k: String in pups:
		pup(k).call("drop_threads", threads)
	for c: RefCounted in cords.duplicate():
		cord_drop(c)
	_drop_cage(false)
	for e: Array in _pull_red:
		threads.call("fade", e[0], 0.3)
	_pull_red.clear()
	if _pull_th != null:
		threads.call("fade", _pull_th, 0.3)
		_pull_th = null
	_clear_free()
	level.set("mood_goal", 0.0)
	level.set("weave_goal", 0.0)
	if _box != null and is_instance_valid(_box):
		_box.stop()


# ====================================================================
# 给导演的镜头
# ====================================================================

func mode() -> String:
	return _mode


func mode_t() -> float:
	return _mt
