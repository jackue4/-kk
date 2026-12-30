extends "res://_tasks/sword_skills/walk.gd"
## 拳武器「日曜」（2026-12-15，kit_zhenyue.gd）的走查：tsb_show.gd 在 `--tsb-only=` 里有 f3 开头的条目时调 run(show)。
##   python -I _tasks/trailer/run_hidden.py . _shots/f3 --resolution 1280x720 -- --tsb-show=yujian --tsb-only=f3m,f3e,f3z,f3q,f3r,f3cs,f3am,f3ae,f3az,f3aq,f3ax,f3ar
##   f3m / f3am = M1 四段 · f3cs = 向前重击 · f3ch / f3ach = 真按键长按蓄力、点按、按住不放 · f3ax = 陨日放到一半被打断
##   f3e / f3q / f3ae = 按住到头（当 30 级）；f3el / f3ql / f3ael = 点按 / 按 0.9 秒 / 1 级和 90 级各能放多久；f3ew / f3qw / f3aew = 持续时间里断断续续地放（停、续、中间出拳、按着闪一下）；f3es / f3qs / f3aes = 按着甩准星（该跟着走）
##   f3ef / f3aef = 侧面机位看整条光束（只看画面）；f3eo / f3aeo = 越肩机位、木桩在 26 米外
##   --s3-cold = 先退出空战再出招；--s3-trace = 打印每一刻人 / 招 / 镜头朝哪
##   f3et（要带 --touch）= 手指按住技能键、拖着瞄
##   开关照剑那份（_tasks/sword_skills/walk.gd）：--s3-fast 不截图只量帧时间 · --s3-slow 放慢连拍 · --s3-wall 配 --tsb-level=city，木桩挪到楼跟前
## 故意不写 class_name。

var wall := false
var boss := false            # --s3-boss：正中的木桩当首领（镜头照样要跟着拳走）
var _quiet := false
var _cam0 := Vector3.ZERO
var _cam_max := 0.0
var _cam_jit := 0.0
var _cam_last := Vector3.ZERO


func run(s: Node) -> void:
	show = s
	var args := OS.get_cmdline_user_args()
	var only: Array = s.get("_only")
	fast = args.has("--s3-fast")
	slow = args.has("--s3-slow")
	wall = args.has("--s3-wall")
	# 城里有野怪：走查的人被打死会在两百多米外重生，后面的读数全废 —— 一直给他补满血，附近的野怪停掉挪走（只测技能）
	(s as Node).get_tree().process_frame.connect(func() -> void:
		var q: Player = s.get("player")
		if q != null and is_instance_valid(q) and not q.dead:
			q.melee.hp = q.melee.HP_MAX
			if Engine.get_process_frames() % 10 == 0:
				for e: Node3D in load("res://scripts/spell_projectile.gd").targets(q.get_tree()):
					if not (s.get("dummies") as Array).has(e) and e.global_position.distance_to(q.global_position) < 120.0:
						e.process_mode = Node.PROCESS_MODE_DISABLED
						e.global_position.y -= 600.0)
	if wall:
		_to_wall(6, 16)
	if args.has("--s3-boss"):
		boss = true
		((s.get("dummies") as Array)[1] as Node).set_meta("boss", true)
	for i in 2:
		var aw := i == 1
		var p := "f3a" if aw else "f3"
		if aw:
			if not only.any(func(x: Variant) -> bool: return str(x).begins_with("f3a")):
				break
			await s.call("_awaken")
			await s.call("wait", 1.2)
		if only.has(p + "m"):
			if not aw:
				# 头一回进战斗，镜头要从走路的取景换到战斗取景（和出拳没关系）：先空打一套，再量
				_quiet = true
				await _m1(p + "m0", aw)
				_quiet = false
				await s.call("wait", 1.0)
			await _m1(p + "m", aw)
		if only.has(p + "cs"):
			await _smash(p + "cs", aw)
		if only.has(p + "ch"):
			await _hold_key(p + "ch", aw)
		if only.has(p + "e"):
			await _cast(p + "e", 0, 12.0, aw, 1.2, [0.1, 0.24, 0.32, 0.5, 0.8, 1.2, 1.6, 1.9, 2.3, 2.9, 4.1, 4.2, 4.3, 4.6] if not aw else [0.2, 0.4, 0.6, 0.8, 1.1, 1.4, 1.7, 2.0, 2.3, 2.7, 3.2, 4.0, 5.3, 5.4, 5.5, 5.6, 5.8, 6.4], 4.0 if aw else 1.7, 9.0)
		for c: Array in [["e", 0, 12.0], ["q", 2, 12.0]]:
			if only.has(p + str(c[0]) + "l") and not (aw and int(c[1]) == 2):
				await _levels(p + str(c[0]) + "l", int(c[1]), float(c[2]), aw)
			if only.has(p + str(c[0]) + "s") and not (aw and int(c[1]) == 2):
				await _sweep(p + str(c[0]) + "s", int(c[1]), aw)
			if only.has(p + str(c[0]) + "w") and not (aw and int(c[1]) == 2):
				await _breaks(p + str(c[0]) + "w", int(c[1]), aw)
		if only.has(p + "ef"):
			await _film(p + "ef", aw, true)
		if only.has(p + "eo"):
			await _film(p + "eo", aw, false)
		if only.has(p + "et"):
			await _finger(p + "et", aw)
		if only.has(p + "z"):
			await _cast(p + "z", 1, 3.6, aw, 1.5, [0.08, 0.17, 0.26, 0.34, 0.43, 0.6, 0.78, 0.87, 0.92, 1.0, 1.15, 1.4] if not aw else [0.12, 0.3, 0.5, 0.7, 0.9, 1.1, 1.22, 1.27, 1.34, 1.45, 1.6, 1.9], 2.1 if aw else 1.6)
		if only.has(p + "q"):
			await _cast(p + "q", 2, 14.0 if aw else 16.0, aw, 1.3, [0.12, 0.24, 0.32, 0.42, 0.6, 0.9, 1.2, 1.5, 1.8, 2.4, 3.4, 3.6] if not aw else [0.06, 0.1, 0.14, 0.18, 0.22, 0.3, 0.42, 0.6, 0.9, 1.3], 1.3 if aw else 0.7, 0.0 if aw else 9.0)
		# 卡帧压测：按下的同时卡 0.26 秒（f3eh / f3zh / f3qh / f3rh，觉醒前加 a）
		for c: Array in [["e", 0, 9.0, 0.7 if aw else 0.6], ["z", 1, 3.6, 2.1 if aw else 1.6], ["q", 2, 14.0 if aw else 6.0, 1.3 if aw else 0.6], ["r", 3, 4.0, 0.7]]:
			var tag := p + str(c[0]) + "h"
			if only.has(tag) and not (aw and int(c[1]) == 3):
				await _cast(tag, int(c[1]), float(c[2]), aw, 2.2, [0.2, 0.9], float(c[3]), 9.0 if int(c[1]) == 0 or (int(c[1]) == 2 and not aw) else 0.0)
		if only.has(p + "x"):
			await _sun_abort()
		if only.has(p + "r"):
			if aw:
				await _sun()
			else:
				await _cast(p + "r", 3, 4.0, false, 1.4, [0.12, 0.24, 0.31, 0.35, 0.4, 0.48, 0.6, 0.8, 1.1], 0.7)
	show.call("say", "f3 走查 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])


func _dk() -> int:
	var lv: Node = (show.get("m") as Node).get("level")
	var dk: Variant = lv.get("dk") if lv != null else null
	return int(((dk as Node).get("stats") as Dictionary).get("hit", 0)) if dk != null and is_instance_valid(dk) else 0


func _dx() -> int:
	return int((Destruct.stat as Dictionary)["blasts"]) + int((Destruct.stat as Dictionary)["trenches"])


func _cam_begin(player: Player) -> void:
	_cam0 = player.cam.global_position
	_cam_last = _cam0
	_cam_max = 0.0
	_cam_jit = 0.0


func _cam_watch(_gt: float) -> void:
	if OS.get_cmdline_user_args().has("--s3-trace") and Engine.get_process_frames() % 6 == 0:
		var q: Player = show.get("player")
		var d1: Node3D = (show.get("dummies") as Array)[1]
		var to := d1.global_position - q.global_position
		print("[f3t] %.2f st %d mv %s 人离桩 %.1f 招向差 %.0f° 镜头差 %.0f° free %s idle %.2f 目标是桩 %s 桩 %s 人 %s" % [_gt, int(q.air.state), str(q.air.move_id), to.length(), rad_to_deg((q.kit.get("_dir") as Vector3).angle_to(to)),
				rad_to_deg((-q.cam.look_basis().z).angle_to(to)), str(q.kit.get("_free")), float(q.cam.get("_mouse_idle")), str(q.kit.get("_tgt") == d1), str(d1.global_position.snapped(Vector3.ONE * 0.1)), str(q.global_position.snapped(Vector3.ONE * 0.1))])
	var c: Vector3 = ((show.get("player") as Player).cam as Node3D).global_position
	_cam_max = maxf(_cam_max, c.distance_to(_cam0))
	_cam_jit += c.distance_to(_cam_last)
	_cam_last = c


## 收手以后镜头回到人身后：要慢慢绕，不能一下甩过去（cam_glide.settle）。按 0.1 秒一段量。--raw = 关掉对照
func _back(tag: String) -> void:
	var player: Player = show.get("player")
	var raw := OS.get_cmdline_user_args().has("--raw")
	var gl: Object = player.kit.get("_glide")
	if tag.ends_with("m"):      # 木桩站着不动，打完镜头本来就对着它：拨偏九十度，当成打完人在对手侧面
		player.cam.yaw += PI * 0.5
	var y0 := player.cam.yaw
	var ya := y0
	var ta := 0.0
	var tb := 0.0
	var spin := 0.0
	while tb < 4.5:
		await show.get_tree().process_frame
		if raw:
			gl.call("drop")
		ta += show.get_process_delta_time()
		tb += show.get_process_delta_time()
		if ta >= 0.1:
			spin = maxf(spin, rad_to_deg(absf(wrapf(player.cam.yaw - ya, -PI, PI))) / ta)
			ya = player.cam.yaw
			ta = 0.0
	show.call("say", "%s 收手 4.5 秒%s：镜头转了 %.0f 度、最快 %.0f 度 / 秒" % [tag, "（关掉慢绕）" if raw else "", rad_to_deg(absf(wrapf(player.cam.yaw - y0, -PI, PI))), spin])
	if not raw:
		_check(tag + " 收手不甩镜头", spin < 100.0, "最快 %.0f 度 / 秒" % spin)


func _m1(tag: String, aw: bool) -> void:
	var player := _begin(3.0, aw)
	await show.call("wait", 2.0)
	if aw:
		await _awk()
	var air: Node = player.air
	var chain: Array = air.get("ATK")
	if player.st != Player.St.AIR:
		player.enter_air_combat()      # 同蓄力：等久了会自己退出空战
	var d0 := _dx()
	var h0 := _dk()
	var p0 := player.center()
	_cam_begin(player)
	var st := {"k": 0, "far": 0.0}
	var each := func(gt: float) -> void:
		_cam_watch(gt)
		st["far"] = maxf(float(st["far"]), player.center().distance_to(p0))
		var k := int(st["k"])
		if k >= chain.size():
			return
		if k == 0 or (air.move_id == str(chain[k - 1]) and float(air.get("_t")) >= float((air._mv(str(chain[k - 1])) as Dictionary)["chain"]) + 0.01):
			air.press_attack()
			st["k"] = k + 1
	var r: Array = await _shots(tag, [0.06, 0.1, 0.2, 0.32, 0.4, 0.52, 0.62, 0.7, 0.8, 0.86, 0.92, 1.0, 1.15, 1.4], 1.8, each)
	var u := _units(player)
	show.call("say", "%s M1：打掉 %s；人最远挪 %.2f 米，镜头最远挪 %.2f 米、来回一共 %.2f 米；破坏 %d 处，打到楼 %d 次；最慢一帧 %.1f ms" % [tag, _fmt(u), float(st["far"]), _cam_max, _cam_jit, _dx() - d0, _dk() - h0, float(r[0])])
	if _quiet:
		return
	_check(tag + " 四段都接上了", int(st["k"]) == 4 and float(u.max()) > 2.4, _fmt(u))      # 打的是最近的那只，不一定是中间的
	_check(tag + (" 打 Boss" if boss else "") + " 镜头跟着拳走", _cam_max > 0.3, "最远 %.2f，来回 %.2f" % [_cam_max, _cam_jit])
	await _back(tag)
	if wall:
		_check(tag + " 打坏场景", _dx() > d0, "%d 处" % (_dx() - d0))


func _smash(tag: String, aw: bool) -> void:
	var player := _begin(6.0, aw)
	await show.call("wait", 0.5)
	if aw:
		await _awk()
	var d0 := _dx()
	if OS.get_cmdline_user_args().has("--s3-trace"):
		print("[f3t] 重击前 st %s mv %s 在空战 %s" % [player.air.A.keys()[int(player.air.state)], str(player.air.move_id), str(player.st == Player.St.AIR)])
	if player.st != Player.St.AIR:
		player.enter_air_combat()      # 歇久了会自己退出空战：那时候重击是空的
	player.air._start_smash("fwd")
	await _shots(tag, [0.08, 0.16, 0.24, 0.34, 0.45, 0.6, 0.8, 1.1, 1.4], 1.9)
	show.call("say", "%s 向前重击：打掉 %s，破坏 %d 处" % [tag, _fmt(_units(player)), _dx() - d0])
	_check(tag + " 重击打坏场景", _dx() > d0, "%d 处" % (_dx() - d0))


# 真按键长按：蓄满松手飞过去一记重拳；点一下还是平打；一直不放自己打出去。
func _hold_key(tag: String, aw: bool) -> void:
	for mode: String in ["hold", "tap", "auto"]:
		var player := _begin(12.0, aw)
		await show.call("wait", 0.5)
		if aw:
			show.call("_keep_awake")
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		var air: Node = player.air
		var top := [0.0]
		var seen := {}
		var up := [false]
		var let_go: float = {"hold": 1.25, "tap": 0.08, "auto": 9.0}[mode]
		var watch := func(gt: float) -> void:
			top[0] = maxf(top[0], float(air.call("charge_k")))
			seen[str(air.A.keys()[int(air.state)])] = true
			if gt >= let_go and not up[0]:
				up[0] = true
				_key(false)
		_key(true)
		await _shots(tag + "_" + mode, [0.35, 0.8, 1.2, 1.3, 1.36, 1.42, 1.5, 1.6, 1.8, 2.1] if mode == "hold" else [0.3, 2.1, 2.3], 2.6 if mode != "auto" else 3.4, watch)
		_key(false)
		var u := _units(player)
		var hurt := maxf(float(u[0]), maxf(float(u[1]), float(u[2])))
		var note := "蓄到 %.2f，经过 %s，打掉 %s" % [float(top[0]), str(seen.keys()), _fmt(u)]
		if mode == "tap":
			_check(tag + " 点一下还是平打", float(top[0]) == 0.0 and seen.has("ATTACK") and not seen.has("SMASH"), note)
		else:
			_check(tag + (" 蓄满松手打出重拳" if mode == "hold" else " 一直不放自己打出去"), float(top[0]) > 0.99 and seen.has("SMASH") and hurt > 0.0, note)
		await show.call("wait", 0.4)


func _cast(tag: String, i: int, dist: float, aw: bool, total: float, times: Array, need: float, hold := 0.0) -> void:
	var player := _begin(dist, aw)
	await show.call("wait", 0.8)
	if aw:
		await _awk()
	var kit: Node = player.kit
	var d0 := _dx()
	var h0 := _dk()
	_cam_begin(player)
	if OS.get_cmdline_user_args().has("--s3-cold"):
		player.force_ground()      # 已经退出空战（歇久了就是这样）再出招
		player.air.target = null
		await show.call("wait", 0.1)
	kit.set("_lv_dbg", 30)
	_fresh(kit)
	kit.call("press", i)
	if OS.get_cmdline_user_args().has("--s3-trace"):
		var tg: Variant = player.air.target
		print("[f3t] %s 按下：st %s 招 %s 目标 %s" % [tag, player.air.A.keys()[int(player.air.state)], str(player.air.move_id), str(tg)])
	if hold <= 0.0:
		kit.call("release", i)
	var p0 := player.global_position
	if tag.ends_with("h"):
		OS.delay_msec(260)      # 故意卡一帧：第一次放技能现编着色器时就是这样
	var mv := str(player.air.move_id)
	var r: Array = await _shots(tag, times, total + float(times[times.size() - 1]) * 0.6, _cam_watch, mv)
	kit.call("release", i)
	kit.set("_lv_dbg", -1)
	var u := _units(player)
	var tot := maxf(float(u[0]), maxf(float(u[1]), float(u[2])))
	show.call("say", "%s「%s」招 %s：打掉 %s；破坏 %d 处，打到楼 %d 次；镜头最远挪 %.2f 米；最慢一帧 %.1f ms（第 %.2f 秒），平均 %.1f" % [tag, str(kit.call("skill_name", i)), mv, _fmt(u), _dx() - d0, _dk() - h0, _cam_max, float(r[0]), float(r[3]), float(r[1])])
	_check(tag + " 伤害", tot >= need, "%.2f（至少 %.2f）" % [tot, need])
	var off := player.global_position.distance_to(p0)
	_check(tag + " 放完人没飞走", off < 40.0, "离起手 %.1f 米" % off)
	_check(tag + " 打坏场景", _dx() > d0, "%d 处" % (_dx() - d0))
	if wall and _dk_on():
		_check(tag + " 打坏楼", _dk() > h0, "%d 次" % (_dk() - h0))
	if not tag.ends_with("h") and player.st == Player.St.AIR:
		await _back(tag)
	await show.call("wait", 0.6)


## 续着觉醒。上一条放久了觉醒会到点、这里重新觉醒一次：等它摆完再往下走，不然接下来那一下按不出来
func _awk() -> void:
	var air: Node = (show.get("player") as Player).air
	var off := float(air.get("awake_t")) <= 0.0
	show.call("_keep_awake")
	if off:
		await show.call("wait", 2.4)
		show.call("_keep_awake")


## 上一条走查留下的持续时间算完、冷却清掉
func _fresh(kit: Node) -> void:
	kit.call("suspend")
	for k in 4:
		(kit.get("cds") as Array)[k] = 0.0
		(kit.get("cds_aw") as Array)[k] = 0.0


## 持续时间里断断续续地放：放 → 停 → 续 → 出一拳 → 续 → 按着闪一下（该自己接上）→ 按到头
func _breaks(tag: String, i: int, aw: bool) -> void:
	var player := _begin(9.0, aw)
	await show.call("wait", 0.6)
	if aw:
		await _awk()
	var kit: Node = player.kit
	var air: Node = player.air
	var st: Dictionary = kit.get("stat")
	kit.set("_lv_dbg", 90)
	_fresh(kit)
	var dur := float(kit.call("hold_max", "zy_brth" if i == 2 else ("zy_ray" if aw else "zy_heat")))
	var on := func() -> bool: return int(kit.get("_hold_i")) == i and float(kit.get("_hold_t0")) >= 0.0 and float(kit.get("_hold_end")) < 0.0
	var wins := int(st.get("win", 0))
	var t0 := Time.get_ticks_usec()
	var was := "%s %s" % [air.A.keys()[int(air.state)], str(air.move_id)]
	kit.call("press", i)
	await show.call("wait", 0.8)
	var a1: bool = on.call()
	if not a1:
		show.call("say", "%s 没按出来：按之前 %s，现在 %s %s，觉醒剩 %.1f，窗 %s，Q 冷却 %s" % [tag, was, air.A.keys()[int(air.state)], str(air.move_id), float(air.get("awake_t")), str(kit.get("_w_t")), str(kit.get("cds_aw"))])
	kit.call("release", i)
	await show.call("wait", 0.12)
	var u0 := _units(player)
	var cut: bool = not on.call()
	await show.call("wait", 0.4)
	var u1 := _units(player)
	var idle: bool = air.state != air.A.ATTACK
	var rdy: bool = kit.call("skill_ready", i)
	var chg: Vector2i = kit.call("skill_charges", i)
	var txt := str(kit.call("touch_text", i))
	await show.call("snap", tag + "_01")
	kit.call("press", i)
	var tp := Time.get_ticks_usec()
	var k := 0
	while not on.call() and k < 60:
		k += 1
		await show.get_tree().process_frame
	var lag := float(Time.get_ticks_usec() - tp) * 1e-6
	await show.call("wait", 0.35)
	await show.call("snap", tag + "_02")
	kit.call("release", i)
	# 刚松手马上又按：当场接上
	await show.call("wait", 0.05)
	kit.call("press", i)
	await show.call("wait", 0.12)
	var quick: bool = on.call()
	# 按着 E 放一下 Q / 按着 Q 出一拳：那一招完了自己接着放
	if i == 0:
		kit.call("press", 2)
		kit.call("release", 2)
	else:
		air.press_attack()
	await show.call("wait", 0.1)
	var punch: bool = not on.call()
	k = 0
	while not on.call() and k < 240:
		k += 1
		await show.get_tree().process_frame
	var back: bool = on.call()
	var left := float(kit.call("win_left", i))
	var was_on := bool((kit.get("_w_on") as Array)[i])
	k = 0
	while bool((kit.get("_w_on") as Array)[i]) and k < 1200:
		k += 1
		await show.get_tree().process_frame
	var all := float(Time.get_ticks_usec() - t0) * 1e-6
	var cd := float(kit.call("_cd_left", i, aw))
	await show.call("wait", 0.1)
	var again: bool = on.call()
	kit.call("release", i)
	await show.call("wait", 0.8)
	kit.set("_lv_dbg", -1)
	show.call("say", "%s 一段 %.1f 秒：实际开了 %.2f 秒、放了 %d 截，再按到出光 %.2f 秒；插完别的招接上时还剩 %.1f 秒；合计打掉 %s；结束时冷却 %.1f；键上写「%s」%s" % [tag, dur, all, int(st.get("segs", 0)), lag, left, _fmt(_units(player)), cd, txt, str(chg)])
	_check(tag + " 松手就停，人能动", a1 and cut and idle, "%s %s %s" % [a1, cut, idle])
	_check(tag + " 停着不打人", absf(float(u0.max()) - float(u1.max())) < 0.35, "%s → %s" % [_fmt(u0), _fmt(u1)])
	_check(tag + " 停着不转冷却、键是亮的、写着剩几秒", rdy and chg.x > 0 and chg.y >= chg.x and txt.is_valid_int(), "%s %s %s" % [rdy, chg, txt])
	_check(tag + " 再按马上接着放", lag < 0.16 and quick, "%.2f 秒，连着按 %s" % [lag, quick])
	_check(tag + " 中间能插别的招，按着会自己接上", punch and back and was_on, "%s %s" % [punch, back])
	_check(tag + " 全程只算一段，到点才转冷却", int(st.get("win", 0)) == wins + (2 if i == 0 and not aw else 1) and absf(all - dur) < 0.7 and cd > 5.0 and not again, "段 %d，%.2f 秒，冷却 %.1f" % [int(st.get("win", 0)) - wins, all, cd])
	show.call("flush")


## 按住 sec 秒再松手，等它收完。返回真正放了多久
func _hold_for(player: Player, i: int, lv: int, sec: float, each := Callable()) -> float:
	var kit: Node = player.kit
	var tree := show.get_tree()
	_fresh(kit)
	kit.set("_lv_dbg", lv)
	(kit.get("stat") as Dictionary)["hold"] = 0.0
	kit.call("press", i)
	var at := Time.get_ticks_usec()
	var up := false
	var guard := 0
	while guard < 6000:
		guard += 1
		await tree.process_frame
		var h := float(Time.get_ticks_usec() - at) * 1e-6
		if each.is_valid():
			each.call(h)
		if not up and h >= sec:
			up = true
			kit.call("release", i)
		if h > 0.4 and player.air.state != player.air.A.ATTACK:
			break
	kit.call("release", i)
	kit.set("_lv_dbg", -1)
	return float((kit.get("stat") as Dictionary)["hold"])


## 持续时间跟着等级走、松手就停、点一下只放一小截；时间没到不转冷却，到了才转
func _levels(tag: String, i: int, dist: float, aw: bool) -> void:
	var got: Array[float] = []
	var cd: Array[float] = []
	for c: Array in [[1, 0.05], [1, 0.9], [1, 9.0], [90, 9.0]]:
		var player := _begin(dist, aw)
		await show.call("wait", 0.6)
		if aw:
			await _awk()
		got.append(await _hold_for(player, i, int(c[0]), float(c[1])))
		cd.append(float(player.kit.call("_cd_left", i, aw)))
		await show.call("wait", 0.5)
	if i == 0:
		var kit: Node = (show.get("player") as Player).kit
		var rr: Array[float] = []
		for lv: int in [1, 45, 90]:
			kit.set("_lv_dbg", lv)
			rr.append(float(kit.call("beam_reach", aw)))
		kit.set("_lv_dbg", -1)
		_check(tag + " 等级越高打得越远", rr[2] > rr[1] + 5.0 and rr[1] > rr[0] + 5.0, "%.0f / %.0f / %.0f 米" % rr)
	show.call("say", "%s 点一下 %.2f 秒、按 0.9 秒 %.2f 秒、1 级按到头 %.2f 秒、90 级按到头 %.2f 秒；冷却 %.1f / %.1f / %.1f / %.1f" % [tag, got[0], got[1], got[2], got[3], cd[0], cd[1], cd[2], cd[3]])
	_check(tag + " 点一下只放一小截", got[0] > 0.1 and got[0] < 0.6, "%.2f" % got[0])
	_check(tag + " 松手就收", got[1] < got[2] - 0.05 and got[1] < 1.0, "%.2f" % got[1])
	_check(tag + " 等级越高按得越久", got[3] > got[2] * 1.6, "%.2f → %.2f" % [got[2], got[3]])
	_check(tag + " 时间没到不转冷却", cd[0] <= 0.0 and cd[1] <= 0.0 and cd[2] > 5.0 and cd[3] > 5.0, "%.1f / %.1f / %.1f / %.1f" % [cd[0], cd[1], cd[2], cd[3]])


## 按着甩准星：光束 / 寒气该一直指着屏幕正中那条线
func _sweep(tag: String, i: int, aw: bool) -> void:
	var player := _begin(12.0, aw)
	await show.call("wait", 0.8)
	if aw:
		await _awk()
	var rig: Node = player.cam
	var y0 := float(rig.get("yaw"))
	var st := {"off": 0.0, "n": 0, "y": y0}
	var kit: Node = player.kit
	var each := func(h: float) -> void:
		if h < 0.5 or h > 2.0:
			return
		# 先往左甩 50 度，再停住
		var want := y0 + deg_to_rad(50.0) * clampf((h - 0.5) / 0.6, 0.0, 1.0)
		rig.set("yaw", want)
		rig.call("touch_look")
		if h > 1.5:
			var eye: Vector3 = kit.call("_eye", kit.get("_dir"))
			var at: Vector3 = kit.call("_cross_at", eye, 30.0)
			st["off"] = maxf(float(st["off"]), rad_to_deg((kit.get("_dir") as Vector3).angle_to(at - eye)))
			st["n"] = int(st["n"]) + 1
			st["y"] = rad_to_deg(wrapf(atan2(-(kit.get("_dir") as Vector3).x, -(kit.get("_dir") as Vector3).z) - y0, -PI, PI))
	_shoot_at(tag, [0.6, 0.9, 1.1, 1.6])
	await _hold_for(player, i, 90, 2.1, each)
	show.call("say", "%s 镜头甩了 50 度，光束转了 %.1f 度；（近处过肩机位有视差）停住后离准星指的地方最多差 %.2f 度（%d 帧）" % [tag, float(st["y"]), float(st["off"]), int(st["n"])])
	_check(tag + " 跟着准星走", float(st["y"]) > 12.0 and float(st["off"]) < 2.0 and int(st["n"]) > 3, "%.1f 度，差 %.2f" % [float(st["y"]), float(st["off"])])
	await show.call("wait", 0.6)
	if not fast:
		show.call("flush")


## 只看画面：木桩摆到 26 米外，看整条光束。side = 从侧面架一台机位（跟负责人给的参考图一个角度）
func _film(tag: String, aw: bool, side: bool) -> void:
	var player := _begin(26.0, aw)
	await show.call("wait", 0.8)
	if aw:
		await _awk()
	var old := show.get_viewport().get_camera_3d()
	var cam: Camera3D = null
	if side:
		cam = Camera3D.new()
		cam.fov = 50.0
		show.add_child(cam)
		var to: Vector3 = ((show.get("dummies") as Array)[1] as Node3D).global_position - player.global_position
		to.y = 0.0
		to = to.normalized()
		var rt := to.cross(Vector3.UP)
		var mid := player.global_position + to * 11.0 + Vector3.UP * 1.6
		cam.global_position = mid - rt * 15.0 + Vector3.UP * 2.2 - to * 3.0
		cam.look_at(mid, Vector3.UP)
		cam.make_current()
	_shoot_at(tag, [0.4, 0.6, 0.9, 1.3, 1.7, 2.1, 2.5, 2.9, 3.1, 3.2, 3.3, 3.45, 3.6, 3.8])
	await _hold_for(player, 0, 60, 2.85)
	await show.call("wait", 1.2)
	if cam != null:
		if is_instance_valid(old):
			old.make_current()
		cam.queue_free()
	if not fast:
		show.call("flush")


## 手机：一根手指按住「热视线」那颗键不放、往左拖 —— 技能一直放着、视角跟着转，抬手就收
func _finger(tag: String, aw: bool) -> void:
	var player := _begin(12.0, aw)
	await show.call("wait", 0.8)
	if aw:
		await _awk()
	var kit: Node = player.kit
	_fresh(kit)
	kit.set("_lv_dbg", 90)
	(kit.get("stat") as Dictionary)["hold"] = 0.0
	var tc: Node = null
	for n: Node in show.get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and str((n.get_script() as Script).resource_path).ends_with("/touch_controls.gd"):
			tc = n
	if tc == null:
		_check(tag + " 有触屏按钮", false, "没找到 touch_controls")
		return
	var pos := Vector2.ZERO
	for b: Dictionary in tc.get("BUTTONS"):
		if str(b["id"]) == "shot":
			pos = tc.call("_btn_pos", b)
	var vp := show.get_viewport()
	var gd := vp.gui_disable_input
	vp.gui_disable_input = false      # 走查平时关着视口输入，这一条要走真的按键派发
	var y0 := float(player.cam.yaw)
	show.call("_touch_ev", tc, 3, pos, true)
	await show.call("wait", 0.5)
	var on0: bool = player.air.state == player.air.A.ATTACK
	for k in 30:
		var e := InputEventScreenDrag.new()
		e.index = 3
		e.position = pos - Vector2(5.0 * float(k + 1), 0.0)
		e.relative = Vector2(-5.0, 0.0)
		tc.call("_input", e)
		await show.get_tree().process_frame
	await show.call("wait", 0.3)
	var dy := rad_to_deg(wrapf(float(player.cam.yaw) - y0, -PI, PI))
	var on1: bool = player.air.state == player.air.A.ATTACK
	await show.call("snap", tag + "_01")
	show.call("_touch_ev", tc, 3, pos, false)
	await show.call("wait", 0.6)
	var h := float((kit.get("stat") as Dictionary)["hold"])
	var off: bool = player.air.state != player.air.A.ATTACK
	await show.call("snap", tag + "_02")
	show.call("_touch_ev", tc, 3, pos, true)      # 还在持续时间里：再按这颗键，接着放
	await show.call("wait", 0.4)
	var on2: bool = player.air.state == player.air.A.ATTACK and int((kit.get("stat") as Dictionary)["segs"]) == 1
	await show.call("snap", tag + "_03")
	show.call("_touch_ev", tc, 3, pos, false)
	await show.call("wait", 0.5)
	vp.gui_disable_input = gd
	kit.set("_lv_dbg", -1)
	_check(tag + " 按住拖动 = 转准星", on0 and on1 and absf(dy) > 8.0, "视角转了 %.1f 度" % dy)
	_check(tag + " 抬手就收", h > 0.6 and h < 2.4 and off, "放了 %.2f 秒" % h)
	_check(tag + " 再按接着放", on2, "第 %d 截" % (int((kit.get("stat") as Dictionary)["segs"])))
	show.call("flush")


func _shoot_at(tag: String, times: Array) -> void:
	if fast:
		return
	var at := 0.0
	for k in times.size():
		await show.get_tree().create_timer(float(times[k]) - at).timeout
		at = float(times[k])
		await show.call("snap", "%s_%02d" % [tag, k + 1])


func _dk_on() -> bool:
	var lv: Node = (show.get("m") as Node).get("level")
	return lv != null and lv.get("dk") != null


func _sun() -> void:
	var player := _begin(10.0, true)
	await show.call("wait", 0.6)
	await _awk()
	var kit: Node = player.kit
	var d0 := _dx()
	var h0 := _dk()
	kit.call("press", 3)
	show.call("say", "f3ar 陨日起手：招 %s" % str(player.air.move_id))
	var seen := [false, 0.0]
	var each := func(gt: float) -> void:
		if player.cam.cine_k > 0.5:
			seen[0] = true
		seen[1] = maxf(float(seen[1]), player.global_position.y)
	var times := [0.12, 0.24, 0.4, 0.6, 0.85, 1.0, 1.14, 1.3, 1.45, 1.6, 1.75, 1.9, 1.98, 2.04, 2.1, 2.16, 2.2, 2.25, 2.32, 2.42, 2.55, 2.68, 2.74, 2.8, 2.9, 3.05, 3.25, 3.5, 3.8, 4.2, 4.8, 5.5, 6.4]
	var r: Array = await _shots("f3ar", times, 7.2, each, "zy_sun")
	var u := _units(player)
	show.call("say", "f3ar 陨日：打掉 %s；最高 %.1f 米；破坏 %d 处，打到楼 %d 次；觉醒还剩 %.1f；最慢一帧 %.1f ms（第 %.2f 秒），平均 %.1f" % [_fmt(u), float(seen[1]), _dx() - d0, _dk() - h0, float(player.air.awake_t), float(r[0]), float(r[3]), float(r[1])])
	_check("陨日砸中了正中的人", float(u[1]) > 2.3, _fmt(u))
	_check("陨日大片破坏", _dx() - d0 >= 30, "%d 处" % (_dx() - d0))
	_check("陨日放完镜头还回来", player.cam.cine_k <= 0.001 and seen[0], "cine_k %.2f，接管过 %s" % [float(player.cam.cine_k), str(seen[0])])
	_check("陨日放完觉醒结束", float(player.air.awake_t) <= 0.01, "%.2f" % float(player.air.awake_t))


func _sun_abort() -> void:
	var player := _begin(10.0, true)
	await show.call("wait", 0.6)
	await _awk()
	var kit: Node = player.kit
	kit.call("press", 3)
	var cut := [false, false]
	var each := func(gt: float) -> void:
		if player.cam.cine_k > 0.5:
			cut[1] = true
		if gt >= 1.2 and not cut[0]:
			cut[0] = true
			player.air.call("_to_idle")
	await _shots("f3ax", [0.5, 1.1, 1.25, 1.4, 1.7, 2.2], 2.8, each, "zy_sun")
	var u := _units(player)
	_check("打断：镜头还回来了", player.cam.cine_k <= 0.001 and cut[1], "cine_k %.2f" % float(player.cam.cine_k))
	_check("打断：没砸、觉醒还在", float(u[1]) < 0.01 and float(player.air.awake_t) > 0.0, _fmt(u))
	var guard := 0
	while not bool(kit.call("skill_ready", 3)) and guard < 900:
		guard += 1
		await show.get_tree().process_frame
