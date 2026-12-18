extends Node
## 拳打真 Boss（涩谷那只）的镜头走查：镜头要跟着拳走（负责人 2026-12-16：「拳头打boss的时候，镜头要是要跟着，不然手感好差，非常软」；12-15 定住的那版已撤）。
##   python -I _tasks/trailer/run_hidden.py . _shots/fb res://_tasks/fist_skills/boss_walk.tscn --resolution 1280x720 -- --max-lv --cb-now
##   Boss 站着不出招；贴到它最近的部位上打普攻（平时 / 觉醒），再放四个技能，量镜头挪了多远、朝向转了多少、一帧最大跳多少。
##   --sword = 换成剑打（只看普攻，--raw 关掉稳跟对照）；--only-q = 技能只放寒气（快一倍）；--who = 一帧转了 1 度以上就打印是谁在转。
##   截图 _shots/preview/fb_*.jpg。打印 [fb] 后退出。故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")

var m: Node
var dir: Node
var boss: Node3D
var pl: Player
var fails := 0
var _yw0 := 99.0


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if pl != null and is_instance_valid(pl) and not pl.dead:
		pl.melee.hp = pl.melee.HP_MAX
		pl.mp = pl.mp_max()
	if boss != null and is_instance_valid(boss):
		boss.set("_gap", 999.0)
		boss.set("hp", boss.get("max_hp"))


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 150.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lvl: Node = m.get("level")
		if lvl != null:
			dir = lvl.get_node_or_null("CityBoss")
		if dir != null and int(dir.get("state")) == 2:
			break
	if dir == null or int(dir.get("state")) != 2:
		print("[fb] FAIL 没进战斗")
		get_tree().quit(1)
		return
	boss = dir.get("boss")
	pl = dir.get("player")
	var sw := OS.get_cmdline_user_args().has("--sword")      # 剑也走一遍（稳跟，heroes/cam_glide.gd）；--raw = 关掉稳跟对照
	var hid := "canghong" if sw else "yujian"
	pl.set_weapon("sword" if sw else "fist", true, true)
	if str(pl.hero_id) != hid:
		pl.call("_equip_hero", hid, true)
	if sw and OS.get_cmdline_user_args().has("--raw"):
		(pl.kit.get("_glide") as Object).set("off", true)
	pl.cam.capture_mouse = false
	# 开场会抓鼠标：别抢正在用这台电脑的人的鼠标，也别让真鼠标转了这边的镜头
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pl.cam.set_process_unhandled_input(false)
	await _secs(1.0)
	for aw: bool in [false, true]:
		if aw:
			pl.air.awaken = 100.0
			pl.air.awake_t = 16.0
		await _m1("am" if aw else "m", aw)
		for i in (0 if sw else 3):
			if OS.get_cmdline_user_args().has("--only-q") and i != 2:
				continue
			await _skill(("a" if aw else "") + ["e", "z", "q"][i], i, aw)
	print("[fb] 走查 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])
	await _secs(0.5)
	get_tree().quit()


func _part() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for n: Node3D in Proj.targets(get_tree()):
		if n.get("host") == boss and Proj.alive(n):
			var q := Proj.aim_of(n).distance_to(pl.center())
			if q < bd:
				bd = q
				best = n
	return best


func _place(gap: float) -> Node3D:
	var p := _part()
	if p == null:
		return null
	if pl.st != Player.St.AIR:
		pl.enter_air_combat()
	var c := Proj.aim_of(p)
	var b := boss.global_position
	var d := Vector3(pl.global_position.x - b.x, 0.0, pl.global_position.z - b.z).normalized()
	pl.global_position = c + d * (Proj.body_r(p) + gap)
	pl.velocity = Vector3.ZERO
	pl.face_now(atan2(d.x, d.z))
	pl.cam.snap(atan2(d.x, d.z), pl.cam.PITCH_DEFAULT, pl.cam.zoom)
	pl.air.target = p
	return p


func _watch(tag: String, sec: float, shots: Array, each := Callable()) -> Dictionary:
	var rig: Node3D = pl.cam
	var c0 := rig.global_position
	var last := c0
	var b0 := rig.global_basis.z
	var r := {"far": 0.0, "sum": 0.0, "rot": 0.0, "jump": 0.0, "man": 0.0, "spin": 0.0, "back": 0.0, "st": []}
	var sgn := 0.0      # 上一段往哪边转
	var p0 := pl.center()
	var a := 0.0
	var k := 0
	var fr := 0
	var yt := 0.0
	var bk := 0.0
	var seen := false
	var ys := float(rig.get("yaw"))
	_yw0 = 99.0
	while a < sec:
		await get_tree().process_frame
		a += get_process_delta_time()
		fr += 1
		r["ms"] = a / float(fr) * 1000.0
		if each.is_valid():
			each.call(a)
		var c := rig.global_position
		r["far"] = maxf(float(r["far"]), c.distance_to(c0))
		r["sum"] = float(r["sum"]) + c.distance_to(last)
		r["jump"] = maxf(float(r["jump"]), c.distance_to(last))
		r["rot"] = maxf(float(r["rot"]), rad_to_deg(rig.global_basis.z.angle_to(b0)))
		r["man"] = maxf(float(r["man"]), pl.center().distance_to(p0))
		# 一帧转了 1 度以上：把可能转它的几样东西都打出来
		var yw := float(rig.get("yaw"))
		# 转多快：按 0.25 秒一段量（单帧会被截图那一下卡顿放大）
		if a - yt >= 0.25:
			var dy := rad_to_deg(wrapf(yw - ys, -PI, PI))
			if absf(dy) > 1.5:
				if sgn != 0.0 and signf(dy) != sgn:
					bk = 0.0
					seen = true
				sgn = signf(dy)
				bk += absf(dy)
				if seen:
					r["back"] = maxf(float(r["back"]), bk)      # 掉头之后又转了多少：先转过去又转回来
			r["spin"] = maxf(float(r["spin"]), rad_to_deg(absf(wrapf(yw - ys, -PI, PI))) / (a - yt))
			yt = a
			ys = yw
		if _yw0 < 90.0 and absf(wrapf(yw - _yw0, -PI, PI)) > 0.017 and OS.get_cmdline_user_args().has("--who"):
			print("[fbw] %s %.2f st %s yaw %.0f→%.0f pitch %.2f idle %.2f duel_k %.2f mix %.2f hold %.2f free_t %.2f yaw_v %.2f lock %s turn %s 俯仰归玩家 %s focus_k %.2f fly %.2f 目标 %s touch %s 键 %s 帧 %.0f ms bt %.2f 战 %s" % [tag, a, pl.air.A.keys()[int(pl.air.state)],
					rad_to_deg(_yw0), rad_to_deg(yw), float(rig.get("pitch")), float(rig.get("_mouse_idle")), float(rig.get("_duel_k")), float(rig.get("_mix_k")), float(rig.get("_hold")), float(rig.get("_free_t")), float(rig.get("_yaw_v")), str(rig.get("lock")),
					str(rig.get("lock_turn")), str(rig.get("lock_pitch_free")), float(rig.get("_focus_k")), float(rig.get("_fly_u")), str(pl.air.target), str(rig.get("touch_mode")), str(Input.mouse_mode), get_process_delta_time() * 1000.0, float(pl.kit.get("_boss_t")), str(pl.kit.call("_boss_fight"))])
		_yw0 = yw
		var sn: String = pl.air.A.keys()[int(pl.air.state)]
		if not (sn in (r["st"] as Array)):
			(r["st"] as Array).append(sn)
		if OS.get_cmdline_user_args().has("--who") and c.distance_to(last) > 0.25 and not tag.ends_with("z"):
			var tg: Variant = pl.air.target
			print("[fbm] %s %.2f %s 一帧挪 %.2f 冲刺 %s occ %.1f _dist %.1f sep %.2f 目标离人 %.1f" % [tag, a, pl.air.A.keys()[int(pl.air.state)], c.distance_to(last),
					str(pl.is_dashing()), float(rig.get("_occ_d")), float(rig.get("_dist")), float(rig.get("_air_sep")), Proj.aim_of(tg).distance_to(pl.center()) if is_instance_valid(tg) else -1.0])
		last = c
		if OS.get_cmdline_user_args().has("--trace") and Engine.get_process_frames() % 4 == 0:
			var tn: Node3D = pl.air.target
			print("[fbt] 转 %.0f 招目标 %s | %s %.2f st %d mv %s 镜头 %s 人 %s 取景 %s 目标 %s _dist %.1f sep %.2f mix %.2f lock %s v %.1f" % [rad_to_deg(float(rig.get("yaw"))), str(pl.kit.get("_tgt")), tag, a, int(pl.air.state), str(pl.air.move_id), str(c.snapped(Vector3.ONE * 0.1)), str(pl.center().snapped(Vector3.ONE * 0.1)),
					str((rig.get("_req_piv") as Vector3).snapped(Vector3.ONE * 0.1)), str(tn.get("part")) if tn != null and is_instance_valid(tn) else "-", float(rig.get("_dist")), float(rig.get("_air_sep")), float(rig.get("_mix_k")), str(rig.lock), pl.velocity.length()])
		if k < shots.size() and a >= float(shots[k]):
			k += 1
			await m.call("_shot", "fb_%s_%d" % [tag, k])
	return r


func _m1(tag: String, _aw: bool) -> void:
	var p := _place(2.0)
	if p == null:
		print("[fb] FAIL 没有部位可打")
		fails += 1
		return
	await _secs(1.6)
	var air: Node = pl.air
	var hits := {"n": 0, "t": 0.0}
	var hp := func(a: float) -> void:
		if a >= float(hits["t"]):
			hits["t"] = a + 0.12
			air.press_attack()
	# 头一套让镜头从赶路的取景定下来，第二套起量
	await _watch(tag, 1.2, [], hp)
	var r: Dictionary = await _watch(tag, 3.0, [0.3, 0.8, 1.4, 2.0], func(a: float) -> void: hp.call(a + 1.2))
	print("[fb] %s 打 %s（半径 %.1f，判成 Boss：%s）连打 3 秒：人最远挪 %.2f 米；镜头最远挪 %.2f 米、来回 %.2f 米、朝向最多转 %.1f 度、转得最快 %.0f 度 / 秒、一帧最大跳 %.2f 米、平均一帧 %.0f ms；经过 %s" % [tag, str(p.get("part")), Proj.body_r(p),
			str(pl.kit.call("boss_like", p)) if pl.kit.has_method("boss_like") else "-", float(r["man"]), float(r["far"]), float(r["sum"]), float(r["rot"]), float(r["spin"]), float(r["jump"]), float(r["ms"]), str(r["st"])])
	if float(r["far"]) < 0.3 or float(r["sum"]) < 1.0:
		fails += 1
		print("[fb] FAIL %s 镜头没跟着拳走" % tag)
	if float(r["spin"]) > 60.0:
		fails += 1
		print("[fb] FAIL %s 朝向急甩" % tag)
	await _secs(1.0)


func _skill(tag: String, i: int, aw: bool) -> void:
	_place(7.0)
	await _secs(1.2)
	if aw:
		pl.air.awake_t = 16.0
	for q in 4:
		(pl.kit.get("cds") as Array)[q] = 0.0
		(pl.kit.get("cds_aw") as Array)[q] = 0.0
	pl.kit.call("press", i)
	var up := [false]
	var r: Dictionary = await _watch(tag, 6.0, [0.5, 1.2, 1.9], func(a: float) -> void:
		if a > 2.2 and not bool(up[0]):
			up[0] = true
			pl.kit.call("release", i))
	print("[fb] %s：镜头最远挪 %.2f 米、来回 %.2f 米、转 %.1f 度、一帧最大跳 %.2f 米；人挪 %.2f 米；流光 %d 次" % [tag, float(r["far"]), float(r["sum"]), float(r["rot"]), float(r["jump"]), float(r["man"]), int((pl.kit.get("stat") as Dictionary).get("flow", 0))])
	# 看转速，不看一共转了多少：Boss 自己会走，跟着它慢慢转过去是对的
	print("[fb] %s 转得最快 %.0f 度 / 秒，来回折返 %.0f 度，经过 %s" % [tag, float(r["spin"]), float(r["back"]), str(r["st"])])
	if float(r["spin"]) > 80.0:
		fails += 1
		print("[fb] FAIL %s 镜头甩了" % tag)
	await _secs(0.8)
