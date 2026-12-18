extends "res://scripts/boss_kit/bk_director.gd"
## 「牵丝之神」的导演（2026-12-16）：登场 / 换幕 / 拽神 / 终结的镜头，缠身（减速、挣脱），拽神的连按，试玩参数。故意不写 class_name。
## 缠身：只减速、最长 2.2 秒；攻三下或者闪一下就脱开。移动键、跳、飞、技能都照常能用。

const Pf := preload("res://scripts/puppet_god/pg_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Hint := preload("res://scripts/puppet_god/pg_hint.gd")

const SNARE_SLOW := 0.48
const SNARE_MAX := 2.2
const SNARE_NEED := 3
## 登场镜头：[从第几秒, 眼睛从, 眼睛到, 看着从, 看着到, 视野从, 视野到]
const SHOTS := [
	[0.0, Vector3(9.0, 2.0, 66.0), Vector3(7.0, 2.6, 60.0), Vector3(0.0, 26.0, 0.0), Vector3(0.0, 60.0, -70.0), 58.0, 62.0],
	[2.5, Vector3(20.0, 2.0, 38.0), Vector3(17.0, 3.0, 35.0), Vector3(0.0, 7.0, 2.0), Vector3(0.0, 20.0, 0.0), 58.0, 62.0],
	[3.85, Vector3(-14.0, 4.0, 14.0), Vector3(-16.0, 5.0, 12.0), Vector3(-40.0, 8.0, -22.0), Vector3(-40.0, 17.0, -22.0), 60.0, 62.0],
	[5.05, Vector3(13.0, 4.0, 16.0), Vector3(15.0, 5.0, 14.0), Vector3(40.0, 8.0, -22.0), Vector3(40.0, 20.0, -22.0), 60.0, 62.0],
	[6.35, Vector3(0.0, 4.0, 70.0), Vector3(0.0, 3.0, 62.0), Vector3(0.0, 40.0, -90.0), Vector3(0.0, 58.0, -120.0), 70.0, 66.0],
	[8.45, Vector3(7.0, 84.0, -42.0), Vector3(3.0, 90.0, -54.0), Vector3(0.0, 104.0, -190.0), Vector3(0.0, 108.0, -190.0), 56.0, 50.0],
	[10.35, Vector3(10.0, 1.6, 78.0), Vector3(6.0, 3.2, 70.0), Vector3(0.0, 44.0, -80.0), Vector3(0.0, 46.0, -90.0), 78.0, 72.0],
]

var hint: CanvasLayer
var only := ""                     # 只放这一招（试玩 / 看效果）
var begin_at := 0                  # 从第几幕开打
var after := ""                    # 开打后接着看 ult / pull / finale
var short_intro := false
var manual := false                 # 自检自己摆镜头
var _snare := 0.0
var _snare_need := 0
var _snare_th: Array = []
var _snare_n := 0
var _snare_t := 0.0
var _last_p := Vector3.ZERO
var _anchor := Vector3.INF
var _told := {}
var _shot_k := 0.0
var _tilt := 0.0
var _cam_mode := ""
var _cm_t := 0.0
var _cm_side := 1.0
var _ce := Vector3.ZERO
var _cl := Vector3.ZERO


func _init() -> void:
	boss_script = load("res://scripts/puppet_god/pg_acts.gd")
	wake_delay = 1.0
	wake_r = 400.0
	flee_r = 9999.0
	retry = 3.0
	lock_zoom = 22.0
	lock_zoom_high = 28.0
	intro_len = 13.6
	selftest_flag = "--pgt"
	selftest_path = "res://_tasks/puppet_god/pg_selftest.gd"


func _ready() -> void:
	super()
	process_priority = 200               # 排在镜头后面：开打后整个画面往上仰一点（神在天上），机位不变
	process_physics_priority = 60        # 排在主角后面：减速 = 把它这一帧挪的退回去一部分
	hint = Hint.new()
	add_child(hint)
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--pg="):
			continue
		var v := a.get_slice("=", 1)
		if v == "p2":
			begin_at = 1
		elif v == "p3":
			begin_at = 2
		elif v.begins_with("move:"):
			only = v.get_slice(":", 1)
			begin_at = (load("res://scripts/puppet_god/pg_boss.gd") as GDScript).call("act_of", only)
		elif v == "ult" or v == "pull" or v == "finale":
			after = v
			begin_at = 1 if v == "pull" else 2


## 和基类一样，只是不叫 AI 助战（原型先看一对一）、演出镜头用自己的
func start(spot := Vector3.INF) -> void:
	if state == D.INTRO or state == D.FIGHT or boss_script == null:
		return
	state = D.INTRO
	_st = 0.0
	_fired.clear()
	var mir := bn != null and bool(bn.call("mirror"))
	boss = (boss_script as GDScript).new()
	boss.name = "Boss"
	for kv: Array in [["director", self], ["player", player], ["level", level], ["mobile", mobile], ["puppet", mir]]:
		boss.set(str(kv[0]), kv[1])
	add_child(boss)
	boss.call("setup_hp", player.realm_idx)
	if bn != null:
		bn.call("wire", boss)
	boss.connect("phase_changed", func(p: int) -> void: hud.call("phase", p))
	boss.connect("died", _on_boss_died)
	boss.connect("part_broken", func(part: String) -> void: hud.call("part", part))
	boss.connect("ult_state", func(on: bool) -> void: hud.call("ult", on))
	boss.connect("downed", func(sec: float) -> void: hud.call("downed", sec))
	_focus.boss = boss
	_hitter.realm = mini(player.realm_idx + 2, 8)
	_spot = spot if spot.is_finite() else Vector3.ZERO
	if not mir and bn != null:
		bn.call("send_start", _spot, float(boss.get("max_hp")))
	engaged = true
	level.set_meta("boss_hot", true)
	level.set("dawn_goal", 0.0)
	(level.get("threads") as Node).set("bg_fade", 1.0)
	boss.call("rise", _spot)
	var quick := short_intro or begin_at > 0 or only != "" or deaths > 0 or wins > 0
	if quick:
		boss.call("jump_to", begin_at)
		_st = intro_len - 1.0
		_fired["title"] = true
		hud.call("attach", boss)
		hud.set("_intro_done", true)
	else:
		_cam_mode = "intro"
		_cm_t = 0.0
		boss.call("intro_begin")
	print("[boss] 开打 %s 血 %d 主角境界 %d" % [str(boss.get("boss_name")), int(boss.get("max_hp")), player.realm_idx])


func _intro_tick(_dt: float) -> void:
	if _once("title", 10.4):
		hud.call("attach", boss)
		hud.call("intro")
	if _st > 1.2 and _st < 10.3 and not _fired.has("title") and Input.is_action_just_pressed("jump"):
		skip()


## 跳过登场（按跳）
func skip() -> void:
	if state != D.INTRO:
		return
	boss.call("skip_intro")
	_cam_mode = ""
	_st = maxf(_st, intro_len - 1.2)
	if not _fired.has("title"):
		_fired["title"] = true
		hud.call("attach", boss)
		hud.call("intro")


func _begin_fight() -> void:
	super()
	_cam_mode = ""
	cam.pitch = -0.13
	if only != "":
		boss.set("gap", [0.9, 0.9, 0.9])
	if after == "ult":
		boss.set("hp", float(boss.get("max_hp")) * 0.18)
		boss.call("attack", "ult")
	elif after == "pull":
		boss.call("_shift", 2)
	elif after == "finale":
		boss.set("ult_done", true)
		boss.call("_die")


## 试玩「只看一招」：Boss 想招前先问这里
func force_move() -> String:
	return only


func _process(delta: float) -> void:
	super(delta)
	if boss == null or not is_instance_valid(boss) or player == null:
		_end_snare()
		return
	if Input.is_action_just_pressed("attack"):
		press_attack()
	_tick_snare(Combat.cdt(delta))
	var up := clampf(1.0 - (player.global_position.y - 6.0) / 26.0, 0.0, 1.0)
	_tilt = lerpf(_tilt, (0.25 * up if state == D.FIGHT else 0.0) * (1.0 - _shot_k), 1.0 - exp(-3.0 * delta))
	if cam != null and boss != null and is_instance_valid(boss) and boss.has_method("near_tick"):
		boss.call("near_tick", cam.cam, state == D.FIGHT and _shot_k < 0.3 and not manual, delta)
	if cam != null and _tilt > 0.001 and not manual:
		cam.cam.rotation.x += _tilt
	_tick_story(delta)


## 按了一下攻（触屏 / 手柄 / 自检都走这里）
func press_attack() -> void:
	if boss == null or not is_instance_valid(boss):
		return
	if str(boss.call("mode")) == "pull_qte":
		boss.call("pull_press")
		hint.call("bump")
	elif _snare > 0.0:
		_snare_need -= 1
		hint.call("bump")
		Pf.snd("pg_tense", -6.0, 1.6)
		Nv.sparks(player.center(), 8, 9.0, 0.3)
		if _snare_need <= 0:
			_end_snare(true)


# ====================================================================
# 缠身
# ====================================================================

func snare(sec: float, from: Vector3) -> void:
	if state != D.FIGHT or player.dead or _snare > 0.0 or _t - _snare_t < 3.0 or player.dodge_iframes():
		return
	_snare = minf(sec, SNARE_MAX)
	_snare_t = _t
	_snare_need = SNARE_NEED
	_snare_n += 1
	_last_p = player.global_position
	var th0: Node = level.get("threads")
	for i in 6:
		var a := TAU * float(i) / 6.0
		var src := from + Vector3(cos(a) * 8.0, 26.0, sin(a) * 8.0)
		var th: RefCounted = th0.call("make", src, player.center(), 0.07)
		th.set("red", 1.0)
		th.set("taut", 1.0)
		th.set("heat", 1.0)
		th.set("grow", 0.0)
		_snare_th.append([th, Vector3(cos(a) * 0.45, -0.5 + 0.2 * float(i), sin(a) * 0.45)])
	Pf.snd("pg_snap", -8.0, 1.5)
	Nv.ring(player.center(), 2.6, 0.5, 0.3, 0.4)


func snared() -> bool:
	return _snare > 0.0


func _tick_snare(dt: float) -> void:
	if _snare <= 0.0:
		return
	_snare -= dt
	for e: Array in _snare_th:
		(e[0] as RefCounted).set("b", player.center() + (e[1] as Vector3))
		(e[0] as RefCounted).set("grow", minf(float((e[0] as RefCounted).get("grow")) + dt * 6.0, 1.0))
	hint.call("say", "丝线缠身 · 攻三下或闪一下挣脱", 0.3, "攻", 1.0 - float(_snare_need) / float(SNARE_NEED), Color(1.0, 0.36, 0.42))
	if player.dodge_iframes() and _t - _snare_t > 0.1:
		_end_snare(true)
	elif _snare <= 0.0 or player.dead:
		_end_snare()


func _end_snare(burst := false) -> void:
	_snare = 0.0
	if _snare_th.is_empty():
		return
	var th0: Node = level.get("threads")
	for e: Array in _snare_th:
		if burst:
			th0.call("cut", e[0], 0.9, 0.6)
		else:
			th0.call("fade", e[0], 0.25)
	_snare_th.clear()
	if burst:
		Pf.snd("pg_snap", -4.0, 1.25)
		Nv.flare(player.center(), 3.0, 0.2, {"spikes": 1.0, "rays": 0.4, "ring": 1.0, "power": 0.5})


func _physics_process(_dt: float) -> void:
	if player == null or boss == null or not is_instance_valid(boss):
		return
	var md := str(boss.call("mode"))
	if md == "pull" and float(boss.call("mode_t")) > 2.2 or md == "pull_qte":
		# 拽神那几秒人被丝拉住（演出，原地不动）
		if not _anchor.is_finite():
			_anchor = player.global_position
		player.global_position = _anchor
		player.velocity = Vector3.ZERO
		_last_p = _anchor
		return
	_anchor = Vector3.INF
	if _snare > 0.0 and not player.dodge_iframes():
		var d := player.global_position - _last_p
		d.y = 0.0
		if d.length() < 4.0:
			player.global_position -= d * SNARE_SLOW
	_last_p = player.global_position


# ====================================================================
# 教学提示 / 演出切换
# ====================================================================

func _tell(k: String, txt: String, sec: float, key := "") -> void:
	if _told.has(k):
		return
	_told[k] = true
	hint.call("say", txt, sec, key)


func _tick_story(dt: float) -> void:
	var md := str(boss.call("mode"))
	_cm_t += dt
	if state == D.FIGHT and md == "" and _snare <= 0.0 and bool(boss.call("wrapped")):
		hint.call("say", "拳上缠满散丝，斩线会打滑 · 闪一下抖掉", 0.3, "闪", -1.0, Color(1.0, 0.36, 0.42))
	if state == D.INTRO:
		if _cam_mode == "intro" and _st > 1.5 and _st < 8.0:
			hint.call("say", "跳过", 0.3, "跳", -1.0, Color(1, 1, 1, 0.8))
	elif state == D.FIGHT:
		if md == "pull_qte":
			hint.call("say", "连按攻 · 把神拽下来！", 0.3, "攻", float(boss.call("pull_k")))
		elif md == "final" and float(boss.call("mode_t")) > 0.9:
			hint.call("say", "神颈后也有一根线 · 斩断它", 0.3, "攻")
		elif _snare <= 0.0:
			var st2: Dictionary = boss.get("stats2")
			if not (boss.call("_taut_all") as Array).is_empty() and int(st2["cuts"]) < 2:
				_tell("cut%d" % int(st2["taut"]) if int(st2["taut"]) < 4 else "cut", "线绷直了 · 就砍发亮那一点", 1.5, "攻")
			elif int(st2["body_hits"]) > 6 and int(st2["cuts"]) == 0:
				_tell("body", "瓷偶打不坏 · 等它发力、线绷直再斩", 3.0)
	# 镜头段落
	var want := _cam_mode
	if state == D.FIGHT or state == D.WON:
		match md:
			"duo": want = "duo"
			"pull": want = "pull"
			"pull_qte": want = "qte"
			"pull_fall": want = "fall"
			"cage": want = "cage" if float(boss.call("mode_t")) < 1.5 else ""
			"cage_end": want = "cage_end" if int(boss.get("_cage_ok")) >= 2 else ""
			"final": want = "final" if float(boss.call("mode_t")) < 1.5 else "final_hold"
			"final_fall": want = "final_fall"
			_: want = ""
	# 演出时收起平时的界面（要连按攻的那一段留着，触屏得看见按钮）
	var shut := want in ["pull", "fall", "cage_end", "final_fall"] and _cine_goal > 0.0
	_show_hud(not (shut or (want == "intro" and _cine_goal > 0.0)), not shut)      # 登场留着触屏按钮：按跳跳过
	if want != _cam_mode:
		_cam_mode = want
		_cm_t = 0.0
		_cm_side = 1.0 if player.global_position.x <= 0.0 else -1.0


func _tick_cine(dt: float) -> void:
	if cam == null or manual:
		return
	var pc := player.center() if player != null else Vector3.ZERO
	var eye := _ce
	var look := _cl
	var fov := 62.0
	var on := boss != null and is_instance_valid(boss)
	var cut := false           # 硬切
	var u := _cm_t
	if on:
		var body: Node3D = boss.get("body")
		var idol: Node3D = boss.get("idol")
		match _cam_mode:
			"intro":
				var i := 0
				for j in SHOTS.size():
					if _st >= float(SHOTS[j][0]):
						i = j
				var e: Array = SHOTS[i]
				var t1: float = float(SHOTS[i + 1][0]) if i + 1 < SHOTS.size() else 12.8
				var k := clampf((_st - float(e[0])) / (t1 - float(e[0])), 0.0, 1.0)
				k = k * k * (3.0 - 2.0 * k)
				eye = (e[1] as Vector3).lerp(e[2], k)
				look = (e[3] as Vector3).lerp(e[4], k)
				fov = lerpf(float(e[5]), float(e[6]), k)
				cut = true
				on = _st < 12.8
			"duo":
				# 低角度站在主角斜后方，仰看云里两具一起落下来
				eye = pc + Vector3(7.0 * _cm_side, 0.6, 12.0)
				look = Vector3(pc.x * 0.6, lerpf(16.0, 30.0, smoothstep(0.8, 2.0, u)) - 8.0 * smoothstep(2.4, 3.4, u), pc.z - 40.0)
				fov = 74.0
				on = u < 4.1
			"pull":
				if u < 1.7:
					eye = pc + Vector3(9.0 * _cm_side, 1.0, 13.0)
					look = Vector3(0.0, 62.0, -170.0)
					fov = 72.0
				else:
					# 丝从天上四面八方扎下来：低机位贴着主角，看它们砸向镜头
					eye = pc + Vector3(4.6 * _cm_side, 0.4, 9.0).lerp(Vector3(4.6 * _cm_side, 0.5, 7.4), clampf((u - 1.7) / 1.6, 0.0, 1.0))
					look = pc.lerp(idol.global_position, 0.30) + Vector3.UP * 2.0
					fov = 74.0
					cut = u < 1.8
			"qte":
				eye = pc + Vector3(4.6 * _cm_side, 0.5, 7.4).lerp(Vector3(3.6 * _cm_side, 0.2, 6.2), clampf(u / 4.0, 0.0, 1.0))
				look = pc.lerp(idol.global_position, 0.42) + Vector3.DOWN * 4.0
				fov = 70.0 + 6.0 * float(boss.call("pull_k"))
				cut = u < 0.1
			"fall":
				if u < 2.3:
					eye = pc + Vector3(12.0 * _cm_side, 2.0, 22.0)
					look = Vector3(-10.0, lerpf(60.0, 32.0, clampf(u / 1.3, 0.0, 1.0)), -150.0)
					fov = 66.0
					cut = u < 0.1
				elif u < 4.0:
					var bp := body.global_position if body != null else idol.global_position
					eye = Vector3(14.0, 7.0, lerpf(-26.0, -31.0, clampf((u - 2.3) / 1.7, 0.0, 1.0)))
					look = bp + Vector3.UP * 12.0
					fov = 58.0
					cut = u < 2.4
				else:
					eye = pc + Vector3(6.0 * _cm_side, 0.2, 13.0)
					look = body.global_position + Vector3.UP * 11.0
					fov = 66.0
					cut = u < 4.1
				on = u < 5.7
			"cage":
				eye = pc + Vector3(5.0 * _cm_side, 0.4, 10.0)
				look = (boss.get("_cage_c") as Vector3) + Vector3(0.0, 52.0, -44.0)
				fov = 78.0
				on = u < 1.4
			"cage_end":
				var bb := body.global_position
				# 从侧面看：楼从台子上空荡回去，砸在神身上
				eye = bb + Vector3(62.0 * _cm_side, 8.0, 34.0)
				look = bb + Vector3(8.0 * _cm_side, 15.0, 6.0)
				fov = 60.0
				on = u < 1.2
			"final":
				var b2 := body.global_position
				var f2 := (pc - b2)
				f2.y = 0.0
				f2 = f2.normalized()
				eye = b2 + f2 * 27.0 + f2.cross(Vector3.UP) * 9.0 * _cm_side + Vector3.UP * 5.0
				look = b2 + Vector3.UP * 17.0
				fov = 58.0
				on = u < 1.4
			"final_hold":
				on = false
			"final_fall":
				var b3 := body.global_position
				var f3 := pc - b3
				f3.y = 0.0
				f3 = f3.normalized() if f3.length() > 0.5 else Vector3(0, 0, 1)
				if u < 1.5:
					eye = b3 + f3 * 24.0 + f3.cross(Vector3.UP) * -14.0 * _cm_side + Vector3.UP * 9.0
					look = b3 + Vector3.UP * 14.0
					fov = 58.0
				elif u > 3.0 and u < 5.4:
					# 看着神抬头、睁眼
					var hp: Vector3 = body.call("bone_pos", "head")
					eye = hp + f3 * lerpf(33.0, 24.0, clampf((u - 3.0) / 2.4, 0.0, 1.0)) + f3.cross(Vector3.UP) * 7.0 * _cm_side + Vector3.DOWN * 3.0
					look = hp + Vector3.DOWN * 2.0
					fov = 50.0
					cut = u < 3.1
				else:
					eye = b3 + f3 * lerpf(34.0, 44.0, clampf((u - 1.5) / 5.0, 0.0, 1.0)) + f3.cross(Vector3.UP) * 8.0 * _cm_side + Vector3.UP * 4.0
					look = b3 + Vector3.UP * 13.0
					fov = 62.0
					cut = u < 1.6 or (u > 5.4 and u < 5.5)
				on = u < 6.2
			_:
				on = false
	_cine_goal = 1.0 if on else 0.0
	if on:
		eye.y = maxf(eye.y, 0.6)
		if _shot_k <= 0.01 or cut:
			_ce = eye
			_cl = look
			cam.cine_fov = fov
		else:
			var s := 1.0 - exp(-7.0 * dt)
			_ce = _ce.lerp(eye, s)
			_cl = _cl.lerp(look, s)
			cam.cine_fov = lerpf(cam.cine_fov, fov, s)
		if cut:
			_shot_k = 1.0
	_shot_k = move_toward(_shot_k, _cine_goal, dt / (0.35 if on else 0.6))
	if _shot_k <= 0.0:
		cam.cine_k = 0.0
		return
	cam.cine_xf = Transform3D(Basis.looking_at((_cl - _ce).normalized(), Vector3.UP), _ce)
	cam.cine_k = _shot_k * _shot_k * (3.0 - 2.0 * _shot_k)


func _on_won() -> void:
	hint.call("off")


func _on_retreat(_why: String) -> void:
	_end_snare()


func _retreat(why: String) -> void:
	if boss != null and is_instance_valid(boss):
		boss.call("clean")
	_cam_mode = ""
	_show_hud(true, true)
	super(why)


func shown_state() -> String:
	return "%s %s %.1f" % [str(state), _cam_mode, _cm_t]


func _exit_tree() -> void:
	_show_hud(true, true)
	super()


func _show_hud(hud_on: bool, touch_on: bool) -> void:
	if main == null or not is_instance_valid(main):
		return
	var mh: Variant = main.get("hud")
	if mh is CanvasLayer:
		(mh as CanvasLayer).visible = hud_on
	var tc: Variant = main.get("touch")
	if tc is CanvasLayer and (tc as CanvasLayer).visible != touch_on:
		if not touch_on and (tc as CanvasLayer).has_method("_release_all"):
			(tc as CanvasLayer).call("_release_all")      # 按着的先松开，别卡住
		(tc as CanvasLayer).visible = touch_on
