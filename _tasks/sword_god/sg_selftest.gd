extends Node
const Proj := preload("res://scripts/spell_projectile.gd")
## 葬神剑主 自检 / 截图（入口 scripts/sword_god/sword_god_test.tscn，`-- --sg=<模式> [--tag=名]`；导演看到 --sg= 就挂上这个）。
##   intro            登场，按 --ts=秒,秒,… 在这些时刻截图（默认一组关键时刻）；--nosnap 只量帧
##   move:<招>[:阶段]  点一招：--n 张、隔 --dt 秒；--view=play|side|top|close；--air=主角飞多高；--d=离它多远；--walk 主角横着走
##   all[:阶段]       逐招各放一遍（不截图），核对每招都能走完回到想招；记下判定最早落在第几秒
##   shift / die      转二阶段 / 击败
##   ult[:fail]       大招：主角沿剑身冲上去对斩；fail = 站着不动等它炸
##   swap:<knock|break|fling|wait>  换剑破绽的几种应对，核对结果
##   just[:空中高度]   两种振刀：真按键卡点按 攻 / 闪，核对弹回、瞬身、完美闪避各成了几次（--shots 截弹反那一下）
##   duel[:阶段][:miss]  问剑：卡黄圈点攻击把一串晶剑全弹回去，核对弹回几柄、它踉跄没有、主角有没有被自动索敌拽着冲过去（miss = 站着不按）
##   fly              飞弹特效和黄圈：Boss 睡着，一排飞弹从镜头前横着飞过去连拍（--n --dt --cam --up）；再量弧线飞弹的黄圈提前多久出来
##   full[:阶段]      满月：站着 / 天上 18 米挨打，蓄力时升高 4 米 / 贴到怀里躲得开
##   mash / skill     乱打 / 会打 两种脚本化玩家打 --sec 秒（默认 120），出读数；--full 打到赢
##   demo             录屏用的自动对打（sg_demo.gd）：等空格 → 完整打一场，只发真按键
##   perf             一二三阶各打 20 秒，记帧时间（--nosnap）
## 除 mash / skill 外主角每帧回满血。打印 [sg] 结果后退出。故意不写 class_name。

const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")
const SgBoss := preload("res://scripts/sword_god/sg_boss.gd")
const IDLE := int(BkBoss.S.IDLE)
const Combat := preload("res://scripts/combat.gd")

var dir: Node = null
var m: Node = null
var boss: Node3D = null
var player: Player = null
var cam: CameraRig = null
var fails: Array[String] = []
var _heal := true
var _hold := true
var _lost := 0.0
var _hp_last := 100.0
var _deaths := 0
var _tag := ""
var _arg := {}
var _view := Callable()
var _fov := 58.0
var _keys := {}


func _ready() -> void:
	if get_script().resource_path.ends_with("sg_selftest.gd") and OS.get_cmdline_user_args().has("--sg=demo"):
		var n: Node = (load("res://_tasks/sword_god/sg_demo.gd") as GDScript).new()      # 录屏用的自动对打
		n.set("dir", dir)
		add_child(n)
		set_process(false)
		return
	process_priority = 50
	_run.call_deferred()


func _process(_d: float) -> void:
	if player != null and not player.dead:
		var h := float(player.melee.hp)
		if h < _hp_last:
			_lost += _hp_last - h
		if _heal:
			player.melee.hp = player.melee.HP_MAX
		elif h < 25.0:
			_deaths += 1
			player.melee.hp = player.melee.HP_MAX
		_hp_last = float(player.melee.hp)
	if _hold and boss != null and is_instance_valid(boss):
		boss.set("_gap", 99.0)
	if _view.is_valid() and cam != null:
		var r: Array = _view.call()
		var e: Vector3 = r[0]
		var d := ((r[1] as Vector3) - e).normalized()
		cam.cine_xf = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.FORWARD), e)
		cam.cine_fov = _fov
		cam.cine_k = 1.0


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _bsecs(t: float) -> void:
	var t0 := float(boss.get("_t"))
	var real := 0.0
	while is_instance_valid(boss) and float(boss.get("_t")) - t0 < t and real < t * 8.0 + 2.0:
		await get_tree().process_frame
		real += get_process_delta_time()


func _snap(nm: String) -> void:
	if not _arg.has("nosnap"):
		await m.call("_shot", "sgb_%s%s" % [_tag, nm])


func _check(ok: bool, what: String) -> void:
	print("[sg] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _f(k: String, d: float) -> float:
	return float(str(_arg[k])) if _arg.has(k) else d


## 真按键事件（走 _unhandled_input）
func _key(a: String, down: bool) -> void:
	if bool(_keys.get(a, false)) == down:
		return
	_keys[a] = down
	var e := InputEventAction.new()
	e.action = a
	e.pressed = down
	Input.parse_input_event(e)
	if down:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _tap(a: String) -> void:
	_key(a, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_key(a, false)


func _free_keys() -> void:
	for k: String in _keys.keys():
		_key(k, false)


func _run() -> void:
	m = dir.get("main")
	player = dir.get("player")
	cam = dir.get("cam")
	cam.capture_mouse = false
	var mode := "intro"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sg="):
			mode = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.get_slice("=", 1) + "_"
		elif a.begins_with("--"):
			_arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if a.contains("=") else "1"
	var t := 0.0
	while t < 40.0 and bool(m.get("_switching")):
		await get_tree().process_frame
		t += get_process_delta_time()
	await _secs(1.5)
	print("[sg] 模式 ", mode, " 段位 ", player.realm_idx, " 武器 ", player.weapon, " 位置 ", player.global_position.snapped(Vector3.ONE))
	var t0 := Time.get_ticks_usec()
	dir.call("start")
	boss = dir.get("boss")
	print("[sg] 开打准备 %.0f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	_check(boss != null and is_instance_valid(boss), "Boss 建出来了")
	if boss == null:
		_finish()
		return
	var nm := mode.get_slice(":", 0)
	var a1 := mode.get_slice(":", 1) if mode.get_slice_count(":") > 1 else ""
	var a2 := mode.get_slice(":", 2) if mode.get_slice_count(":") > 2 else ""
	if nm == "intro":
		await _intro()
		_finish()
		return
	dir.call("_skip_intro")
	await _fight_on()
	match nm:
		"move":
			await _move(a1, int(a2))
		"reel":
			# 一次跑好几招：--list=th3:0,slam:1 …
			for it: String in str(_arg.get("list", "th3:0")).split(","):
				_view = Callable()
				cam.cine_k = 0.0
				await _idle_wait(8.0)
				await _move(it.get_slice(":", 0), int(it.get_slice(":", 1)))
		"all":
			await _all(a1)
		"shift":
			_put(9.0, 0.0)
			await _secs(1.0)
			boss.call("_shift", 1)
			await _burst("shift")
		"probe":
			_put(9.0, 0.0)
			await _secs(1.0)
			boss.call("_shift", 1)
			while not bool((dir.get("vd") as Node).get("inside")):
				await get_tree().process_frame
			await _secs(0.6)
			_probe()
		"die":
			_to_phase(2)
			_put(7.0, 0.0)
			await _secs(1.6)
			boss.call("_die")
			await _burst("die")
		"ult":
			await _ult(a1 == "fail")
		"swap":
			await _swap(a1)
		"just":
			await _just(float(a1) if a1 != "" else 0.0)
		"duel":
			await _duel(int(a1) if a1 != "" else 0, a2 == "miss")
		"win":
			await _win()
		"full":
			await _full(int(a1) if a1 != "" else 0)
		"fly":
			await _fly()
		"chain":
			await _chain()
		"mash", "skill":
			await _bot(nm == "skill")
		"perf":
			await _perf()
		"vista":
			await _vista(int(a1) if a1 != "" else 1)
	_free_keys()
	_finish()


func _finish() -> void:
	print("[sg] 结果：", "全部通过" if fails.is_empty() else "失败 %d 项：%s" % [fails.size(), str(fails)])
	await _secs(0.2)
	get_tree().quit()


func _fight_on() -> void:
	var t := 0.0
	while t < 60.0 and int(dir.get("state")) != 2:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(int(dir.get("state")) == 2, "进入战斗（%.1f 秒）" % t)


## 列出虚空里还看得见、又不归这场 Boss 管的东西（查残留的城市块）
func _probe() -> void:
	var cp: Vector3 = cam.cam.global_position
	var st: Array[Node] = [get_tree().root]
	while not st.is_empty():
		var n: Node = st.pop_back()
		var v := n as Node3D
		if v != null and not v.is_visible_in_tree():
			continue
		if n.has_meta("sg_keep") or n == dir or n == player or n == boss:
			continue
		var g := n as GeometryInstance3D
		if g != null and g.get_world_3d() == cam.cam.get_world_3d():
			var bb := g.global_transform * g.get_aabb()
			if bb.size.length() > 6.0 and bb.get_center().distance_to(cp) < 99999.0:
				print("[sg] 看得见 %s %s 大小 %s 离镜头 %.0f" % [g.get_path(), g.get_class(), bb.size.snapped(Vector3.ONE), bb.get_center().distance_to(cp)])
				var mt: Material = g.material_override if g.material_override != null else ((g as MeshInstance3D).get_active_material(0) if g is MeshInstance3D else null)
				print("[sg]   材质 %s 着色器 %s 网格 %s 元 %s 脚本 %s" % [mt, (mt as ShaderMaterial).shader.resource_path if mt is ShaderMaterial else "", (g as MeshInstance3D).mesh if g is MeshInstance3D else null, g.get_meta_list(), g.get_script()])
		for c in n.get_children():
			st.append(c)


func _intro() -> void:
	var ts: PackedFloat64Array = str(_arg.get("ts", "0.5,0.85,1.2,1.9,2.6,2.98,3.12,3.22,3.35,3.6,4.1,4.6,4.78,5.2,6.2,7.0,7.8,8.4,9.0,9.8,10.6,11.8,13.0,14.1,14.3,14.8")).split_floats(",")
	var worst := 0.0
	var n := 0
	var sum := 0.0
	for i in ts.size():
		while float(dir.get("_st")) < ts[i] and int(dir.get("state")) == 1:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			worst = maxf(worst, dt)
			sum += dt
			n += 1
		await _snap("intro_%02d" % i)
	await _fight_on()
	await _secs(0.8)
	await _snap("intro_end")
	print("[sg] 登场 %d 帧，平均 %.1f ms，最长一帧 %.0f ms（含截图停顿）" % [n, sum / maxf(n, 1) * 1000.0, worst * 1000.0])


## 主角站到它面前 d 米、离地 air 米
func _put(d: float, air: float) -> void:
	var c: Vector3 = dir.get("center")
	var dv: Vector3 = dir.get("dirv")
	var p := c - dv * d * 0.5
	var g := float(boss.call("_gy", p.x, p.z))
	p.y = g + 0.05 + air
	if air > 1.0:
		player.enter_air_combat()
	elif player.st != Player.St.GROUND:
		player.force_ground(true)                  # 上一轮按攻击被带进了空战：放回地面再测（不然「闪」走的是空中瞬身那条）
	player.global_position = p
	player.velocity = Vector3.ZERO
	var q := c + dv * d * 0.5
	q.y = float(boss.call("_gy", q.x, q.z)) + air
	boss.global_position = q
	boss.set("vel", Vector3.ZERO)
	boss.call("_face_player", true)
	var yaw := atan2(-dv.x, -dv.z)
	player.face_now(yaw)
	cam.snap(yaw + 0.34, -0.22, 7.6)


func _set_view(v: String) -> void:
	_fov = _f("fov", 58.0)
	match v:
		"side":
			_view = func() -> Array:
				var mid := (boss.call("aim_point") as Vector3).lerp(player.center(), 0.5)
				var dv: Vector3 = dir.get("dirv")
				return [mid + dv.cross(Vector3.UP) * _f("cam", 13.0) + Vector3.UP * _f("up", 2.0), mid]
		"top":
			_view = func() -> Array:
				var p := player.global_position
				return [p + Vector3(0.1, _f("cam", 30.0), 8.0), p]
		"close":
			_view = func() -> Array:
				var f: Vector3 = boss.call("_fwd")
				var c: Vector3 = boss.call("aim_point")
				var a := deg_to_rad(_f("yaw", 35.0))
				return [c + (f * cos(a) + f.cross(Vector3.UP) * sin(a)) * _f("cam", 4.5) + Vector3.UP * _f("up", 0.1), c]


## 虚空远景：换进虚空，等石柱升完，从主角身后顺着通往光门的路看过去（低 / 平 / 抬头三个角度），再加一张对打镜头
func _vista(ph: int) -> void:
	_to_phase(maxi(ph, 1))
	_put(14.0, 0.0)
	await _secs(3.6)
	var dv: Vector3 = dir.get("dirv")
	var sd := dv.cross(Vector3.UP).normalized()
	var shots := [["low", 2.2, 0.0, 2.0], ["mid", 6.0, 3.0, 14.0], ["up", 3.0, 0.0, 40.0], ["side", 4.0, 9.0, 10.0]]
	for v: Array in shots:
		var eye_up: float = v[1]
		var off: float = v[2]
		var look_up: float = v[3]
		_view = func() -> Array:
			var pc := player.center()
			return [pc - dv * 7.0 + sd * off + Vector3.UP * eye_up, pc + dv * 120.0 + Vector3.UP * look_up]
		_fov = 62.0
		await _secs(0.5)
		await _snap("vista_%s" % v[0])
	_view = Callable()
	cam.cine_k = 0.0
	await _secs(1.0)
	await _snap("vista_play")


func _burst(nm: String) -> void:
	_set_view(str(_arg.get("view", "play")))
	if _arg.has("skip"):
		await _bsecs(_f("skip", 0.0))
	for i in int(_f("n", 10.0)):
		await _snap("%s_%02d" % [nm, i])
		await _bsecs(_f("dt", 0.4))


func _to_phase(ph: int) -> void:
	if ph <= 0:
		return
	boss.set("phase", ph)
	dir.call("_sky_snap", ph)
	dir.call("void_snap")
	if ph == 2:
		dir.call("stage", 2)
		(dir.get("field") as Node).call("set_hue", Color(1.0, 0.20, 0.24), true)
	if ph == 2:
		boss.call("_halo_start")


func _arm(nm: String) -> void:
	var w := SgBoss.sword_for(nm)
	if w != "" and str(boss.get("sword")) != w:
		boss.call("take", w)
	boss.set("uses", 5)


func _move(nm: String, ph: int) -> void:
	_to_phase(ph)
	_arm(nm)
	_put(_f("d", 11.0), _f("air", 0.0))
	await _secs(0.9)
	if _arg.has("walk"):
		_key("move_left", true)
	_put(_f("d", 11.0), _f("air", 0.0))
	_lost = 0.0
	boss.call("attack", nm)
	await _burst("%s%d" % [nm, ph])
	print("[sg] %s 挨了 %.0f，状态 %d" % [nm, _lost, int(boss.get("state"))])


## 两种振刀：月牙飞到跟前那一下按键
func _just(air: float) -> void:
	var vol: Node = boss.get("vol")
	var cnt: Dictionary = boss.get("n_just")
	for k: String in ["attack", "sprint"]:
		var b0 := int(vol.get("n_back"))
		var p0 := int(vol.get("n_perfect"))
		var d0 := int(cnt["blink"])
		var h0 := float(boss.get("hp"))
		_lost = 0.0
		var tries := 5
		for i in tries:
			await _idle_wait(8.0)
			_arm("cres")
			_put(26.0, air)
			await _secs(0.5)
			_put(26.0, air)
			boss.call("attack", "cres")
			var t := 0.0
			var shot := false
			while t < 4.0:
				await get_tree().process_frame
				t += get_process_delta_time()
				if float(vol.get("eta")) < 0.10:
					var ts := Engine.time_scale
					await _tap(k)
					if _arg.has("shots") and not shot:
						shot = true
						for j in 8:
							await _snap("just_%s%d_%d" % [k, i, j])
							await _secs(0.045)
					print("[sg]   %s 第 %d 次：时间流速 %.2f → %.2f 灵力 %.0f 能闪 %s 冷却 %.2f 闪着 %s 状态 %d 闪次 %.1f 英雄 %s" % [k, i, ts, Engine.time_scale, player.mp, player.air.call("can_blink"), float(player.get("_blink_cd")), player.is_dashing(), int(player.air.get("state")), float(player.dash_n), player.hero_id])
					break
			await _secs(1.6)
		var nb := int(vol.get("n_back")) - b0
		var nd := int(cnt["blink"]) - d0
		print("[sg] 按 %s：弹回 %d（完美 %d） 卡准瞬移 %d；挨了 %.0f；它掉 %.0f（弹反累计 %.0f）" % [k, nb, int(vol.get("n_perfect")) - p0, nd, _lost, h0 - float(boss.get("hp")), float((boss.get("stats2") as Dictionary).get("dmg_back", 0.0))])
		_check((nb if k == "attack" else nd) >= 3, "%s 振刀" % k)


## 弹反窗口（2026-12-18）：一柄一柄单发晶剑朝主角飞，按攻击的时刻相对「到跟前」（eta 到 0，离身子 REACH 米）提前 / 推后若干秒，
## 看哪些接得住、哪些挨打；末尾一发不按，看碰到身上后定住等 GRACE 再扣血。Boss 这段时间睡着（DORMANT），不会插招。
## 每发之间等振刀演出放完（0.7 秒定住 + 缓回）。--shots 时在按下后连拍几张看振刀
func _win() -> void:
	var vol: Node = boss.get("vol")
	var zh: Node = vol.get("zhen")
	await _idle_wait(8.0)
	_put(22.0, 6.0)
	await _secs(0.4)
	boss.set("state", int(BkBoss.S.DORMANT))
	var offs: Array[float] = [-0.50, -0.36, -0.20, -0.06, 0.0, 0.08, 0.18, 0.34, 99.0]
	if _arg.has("offs"):                       # 只跑这几个：--offs=0,0.1（只拍截图时用；窗口检查要跑全套）
		offs.clear()
		for x in str(_arg["offs"]).split_floats(","):
			offs.append(x)
	var res: Array[String] = []
	var ok_rng := Vector2(9.0, -9.0)
	for o: float in offs:
		_put(22.0, 6.0)
		boss.set("state", int(BkBoss.S.DORMANT))
		await _secs(0.3)
		var b0 := int(vol.get("n_back"))
		var p0 := int(vol.get("n_perfect"))
		var l0 := int(vol.get("n_late"))
		var z0 := int(zh.get("n_play"))
		_lost = 0.0
		var a: Vector3 = boss.call("aim_point")
		var to := player.center()
		vol.call("fire", 1, a, a.lerp(to, 0.5) + Vector3.UP * 1.5, to, 0.0, 0.55, {"info": boss.call("_i", 10.0, false, 6.0), "w": 0.5, "col": Color(0.6, 0.3, 1.0), "tag": boss.call("_tag", "win")})
		# 等它「到跟前」：eta 第一次 ≤ 0 的时刻（战斗时钟）
		var t0 := -1.0
		var pressed := false
		var w := 0.0
		while w < 3.0:
			await get_tree().process_frame
			w += get_process_delta_time()
			var nw := float(vol.get("now"))
			var eta := float(vol.get("eta"))
			if t0 < 0.0 and o < 0.0 and not pressed and eta <= -o and eta < 8.0:
				await _tap("attack")
				pressed = true
				print("[sg]   提前 %.2f：按下时 eta %.3f" % [-o, eta])
			if t0 < 0.0 and eta <= 0.001:
				t0 = nw
			if t0 >= 0.0 and o >= 0.0 and o < 9.0 and not pressed and nw - t0 >= o:
				await _tap("attack")
				pressed = true
				print("[sg]   推后 %.2f：实际推后 %.3f（战斗时钟）" % [o, nw - t0])
			if (pressed or o >= 9.0) and (int(vol.get("n_back")) > b0 or _lost > 0.0):
				break
			if t0 >= 0.0 and nw - t0 > 0.6:
				break
		var got := int(vol.get("n_back")) > b0
		if got and _arg.has("camtrace"):
			for j in 50:
				var cc: Camera3D = cam.cam
				print("[sg]   镜头 帧%d 演出 %.2f 镜头离主角 %.2f（跟随机位离主角 %.2f） 视角 %.1f 定住 %s 振刀 t %.2f" % [j, cam.cine_k, cc.global_position.distance_to(player.center()), (cam.get("_eye") as Vector3).distance_to(player.center()), cc.fov, str(Combat.frozen()), float(zh.get("t"))])
				await get_tree().process_frame
		if got:
			ok_rng.x = minf(ok_rng.x, o)
			ok_rng.y = maxf(ok_rng.y, o)
		var tag2 := "不按" if o >= 9.0 else ("%+.2f" % o)
		res.append("%s %s%s%s" % [tag2, "弹回" if got else ("挨打" if _lost > 0.0 else "没碰到"), "(完美)" if int(vol.get("n_perfect")) > p0 else "", "(宽限)" if int(vol.get("n_late")) > l0 else ""])
		if got and _arg.has("shots") and o == 0.0:
			# 按振刀演出自己的时钟挑几个时刻拍：黑白一闪 / 定住（彩色爆闪）/ 快放开 / 放开后
			var j := 0
			for at: float in [0.03, 0.08, 0.14, 0.22, 0.32, 0.45]:
				while float(zh.get("t")) >= 0.0 and float(zh.get("t")) < at:
					await get_tree().process_frame
				await _snap("win_%d_%02d" % [j, int(at * 100.0)])
				j += 1
		_check(not got or int(zh.get("n_play")) > z0, "%s 弹回时有振刀演出" % tag2)
		# 12-18 负责人：弹反不做特殊镜头 —— 整个演出期间演出镜头（cine_k）应一直是 0
		var wt := 0.0
		while wt < 1.4:
			_cine_max = maxf(_cine_max, cam.cine_k)
			await get_tree().process_frame
			wt += get_process_delta_time()
		_check(cam.cam.h_offset == 0.0 and cam.cam.v_offset == 0.0, "%s 之后镜头顿挫收干净" % tag2)
	print("[sg] 弹反窗口：", "  ".join(res))
	print("[sg] 接得住的按键时刻：到跟前前 %.2f 秒 ～ 后 %.2f 秒；振刀 %d 次，演出镜头最多 %.2f（应为 0），黑白最浓 %.2f，顿挫最大 %.2f 米" % [-ok_rng.x, ok_rng.y, int(zh.get("n_play")), _cine_max, float(zh.get("tv_peak")), float(zh.get("jolt_peak"))])
	if not _arg.has("offs"):
		_check(ok_rng.x <= -0.36 and ok_rng.y >= 0.18, "窗口：提前 0.36 秒、晚 0.18 秒都接得住")
		_check(res[0].contains("挨打"), "早太多（-0.50）挨打")
		_check(res[-1].contains("挨打"), "不按就挨打")
		_check(res[res.size() - 2].contains("挨打"), "晚太多（+0.34）挨打")
	_check(_cine_max < 0.01, "弹反不换机位（演出镜头一直是 0）")
	_check(float(zh.get("jolt_peak")) > 0.05, "弹反有镜头顿挫")
	boss.set("state", IDLE)


## 满月：该打中的打得中，照破法做的躲得开。每帧把主角按在定好的地方（只验判定）
func _full(ph: int) -> void:
	_to_phase(ph)
	for cs: Array in [["地面 9 米", 9.0, 0.0, 0.0, true], ["天上 9 米", 9.0, 18.0, 0.0, true], ["地面 20 米", 20.0, 0.0, 0.0, true], ["蓄力时升高 4 米", 9.0, 6.0, 4.0, false], ["贴到怀里", 2.6, 6.0, 0.0, false]]:
		await _idle_wait(8.0)
		_arm("full")
		_put(float(cs[1]), float(cs[2]))
		await _secs(0.3)
		_put(float(cs[1]), float(cs[2]))
		_lost = 0.0
		(dir.get("log_hits") as Array).clear()
		var at := player.global_position
		boss.call("attack", "full")
		var t0 := float(boss.get("_t"))
		var hit := false
		while float(boss.get("_t")) - t0 < 1.6:           # 只看第一圈：二阶起第二圈会跟着人的高度走
			await get_tree().process_frame
			var u := float(boss.get("_t")) - t0
			if not hit:
				player.global_position = at + Vector3.UP * float(cs[3]) * smoothstep(0.5, 0.95, u)
			hit = hit or not (dir.get("log_hits") as Array).is_empty()
		_check(hit == bool(cs[4]), "满月 阶段%d %s：%s" % [ph, cs[0], "打中" if hit else "没打中"])


var _cine_max := 0.0


## 飞弹特效 + 黄圈提前量
func _fly() -> void:
	var vol: Node = boss.get("vol")
	await _idle_wait(8.0)
	_put(22.0, 9.0)
	boss.set("state", int(BkBoss.S.DORMANT))
	await _secs(0.3)
	var dv: Vector3 = dir.get("dirv")
	var x := dv.cross(Vector3.UP)
	var o: Vector3 = (dir.get("center") as Vector3) + Vector3.UP * 16.0
	var cols: Array[Color] = [Color(0.22, 0.66, 1.0), Color(0.66, 0.26, 1.0), Color(1.0, 0.62, 0.10)]
	var ws: Array[float] = [0.55, 0.45, 0.6]
	if not _arg.has("nosnap"):
		var cd := _f("cam", 13.0)
		_view = func() -> Array: return [o + dv * -cd + Vector3.UP * _f("up", 1.0), o]
		await _secs(0.3)
		for i in 3:
			var h := Vector3.UP * (3.0 - 3.0 * float(i))
			var a := o + h - x * 13.0
			var z := o + h + x * 13.0
			vol.call("fire", 1, a, (a + z) * 0.5 + Vector3.UP * 2.0 + dv * 3.0, z, 0.1, 1.1, {"info": {"brk": true}, "w": ws[i], "col": cols[i], "tail": 0.5 + (1.0 if i == 2 else 0.0), "tag": "fly%d" % i})
		# 按弹幕自己的时钟挑时刻拍：存盘那几帧很长，按秒等不准
		var n0 := float(vol.get("now")) + 0.1
		for at: float in [0.45, 0.70, 0.95, 1.2]:
			while float(vol.get("now")) - n0 < at:
				await get_tree().process_frame
			await _snap("fly_%02d" % int(at * 100.0))
		_view = Callable()
		cam.cine_k = 0.0
		await _secs(0.5)
	# 打中主角：玩家镜头、侧面各一次
	if not _arg.has("nosnap"):
		for vw in 2:
			_put(22.0, 9.0)
			boss.set("state", int(BkBoss.S.DORMANT))
			if vw == 1:
				_view = func() -> Array: return [player.center() + x * 7.0 + Vector3.UP * 0.8, player.center()]
			await _secs(0.5)
			_lost = 0.0
			var a: Vector3 = boss.call("aim_point")
			var to := player.center()
			vol.call("fire", 1, a, (a + to) * 0.5 + x * 5.0 + Vector3.UP * 2.0, to, 0.0, 0.7, {"info": boss.call("_i", 10.0, false, 6.0), "w": 0.55, "col": cols[0], "tail": 0.5, "tag": boss.call("_tag", "fly")})
			var w := 0.0
			while w < 3.0 and _lost <= 0.0:
				await get_tree().process_frame
				w += get_process_delta_time()
			var h0 := float(vol.get("now"))
			for at: float in [0.0, 0.04, 0.10, 0.18, 0.28, 0.42]:
				while float(vol.get("now")) - h0 < at:
					await get_tree().process_frame
				await _snap("hit%d_%02d" % [vw, int(at * 100.0)])
			_view = Callable()
			cam.cine_k = 0.0
	# 黄圈：弯得很厉害的弧线，圈也该提前同样久出来
	var leads: Array[float] = []
	for k: float in [0.0, 6.0, 12.0, 18.0]:
		_put(24.0, 9.0)
		boss.set("state", int(BkBoss.S.DORMANT))
		await _secs(0.5)
		var a: Vector3 = boss.call("aim_point")
		var to := player.center()
		var e: Dictionary = vol.call("fire", 1, a, (a + to) * 0.5 + x * k + Vector3.UP * k * 0.4, to, 0.0, 1.1, {"info": boss.call("_i", 5.0, false, 2.0), "w": 0.5, "col": cols[0], "tail": 0.4, "tag": boss.call("_tag", "fly")})
		var t := 0.0
		while t < 2.0 and not bool(e["cue"]):
			await get_tree().process_frame
			t += get_process_delta_time()
		leads.append(float(vol.get("eta")))
		await _secs(1.2)
	print("[sg] 弧线侧弯 0 / 6 / 12 / 18 米，黄圈出来时离到跟前还有：", leads.map(func(v: float) -> String: return "%.2f" % v))
	for v: float in leads:
		_check(v > 0.5 and v < 0.65, "黄圈提前量 %.2f 秒" % v)
	boss.set("state", IDLE)


## 弹簧链甩幅（2026-12-18：翎子甩得太狠）：几个冲得快、转得急的招，逐帧量翎子 / 披风 / 头发末端离静止方向偏了多少度
func _chain() -> void:
	var rig: Node = boss.get("rig")
	for nm: String in str(_arg.get("list", "thrust,sweep,whirl,rdash,slam")).split(","):
		await _idle_wait(8.0)
		_arm(nm)
		_put(11.0, 0.0)
		await _secs(0.5)
		rig.set("chain_probe", true)
		rig.set("chain_peak", {})
		var sum := 0.0
		var n := 0
		boss.call("attack", nm)
		var t := 0.0
		while t < 6.0 and (t < 0.3 or int(boss.get("state")) != IDLE):
			await get_tree().process_frame
			t += get_process_delta_time()
			sum += float(rig.call("chain_dev", "plume"))
			n += 1
		var mx: Dictionary = rig.get("chain_peak")
		for k: String in ["plume", "cape", "hair"]:
			mx[k] = float(mx.get(k, 0.0))
		print("[sg] 链 %-7s 翎子最大 %.0f° 平均 %.0f°  披风最大 %.0f°  头发最大 %.0f°" % [nm, mx["plume"], sum / maxf(n, 1), mx["cape"], mx["hair"]])
		_check(float(mx["plume"]) < 60.0, "%s 翎子甩幅 < 60°" % nm)


func _duel(ph: int, miss: bool) -> void:
	_to_phase(ph)
	var vol: Node = boss.get("vol")
	await _idle_wait(8.0)
	_put(14.0, _f("air", 0.0))
	if player.st != Player.St.AIR:
		player.enter_air_combat()      # 空战里按攻击才会自动索敌冲过去：就在空战里测
	await _secs(0.4)
	var b0 := int(vol.get("n_back"))
	var cnt: int = (boss.get("DUEL_N") as Array)[mini(ph, 2)]
	var p0 := player.global_position
	var far := 0.0
	var stag := false
	_lost = 0.0
	boss.call("attack", "duel")
	var t := 0.0
	var cd := 0.0
	var k := 0
	var hid := false
	while t < 14.0 + float(cnt) * 0.9:                 # 每弹回一柄定住 0.7 秒（sg_zhen）
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		cd -= dt
		hid = hid or bool(boss.call("stealthed"))
		far = maxf(far, player.global_position.distance_to(p0))
		if _arg.has("camtrace") and fmod(t, 0.05) < dt:
			print("[sg]   t %.2f 演出镜头 %.2f eta %.2f 目标 %s" % [t, cam.cine_k, float(vol.get("eta")), str(player.air.get("target")).get_slice(":", 0) + " 弹道%s 空%s 拽%s" % [str((vol.get("lure") as Node).get("on")), str(player.st), str(Proj.pick_target(player, 30.0, null)).get_slice(":", 0)]])
		if _arg.has("trace") and fmod(t, 0.1) < dt:
			var air: Node = player.air
			print("[sg]   t %.2f 离原地 %.1f 离它 %.1f 空中 %s 状态 %d 目标 %s eta %.2f 隐身 %s 我速 %.1f" % [t, player.global_position.distance_to(p0), player.center().distance_to(boss.call("aim_point")), str(player.st == Player.St.AIR), int(air.get("state")), str(air.get("target")), float(vol.get("eta")), str(boss.call("stealthed")), player.velocity.length()])
		stag = stag or str(boss.get("atk")) == "stagger"
		if _arg.has("shots") and k < 3 and cd <= 0.0 and float(vol.get("eta")) < 0.22 and float(vol.get("eta")) > 0.1 and not _arg.has("_pre%d" % k):
			_arg["_pre%d" % k] = true
			await _snap("duel%d_%d_pre" % [ph, k])
		if not miss and cd <= 0.0 and float(vol.get("eta")) < 0.08:
			cd = 0.40
			await _tap("attack")
			if _arg.has("rettrace") and k < 2:
				for j in 14:
					var its: Array = vol.get("_it")
					var ss := ""
					for e2: Dictionary in its:
						ss += "[k%d s%.2f d%.2f 到它%.1f] " % [int(e2["k"]), (float(vol.get("now")) - float(e2["t"])) / float(e2["d"]), float(e2["d"]), (e2["e"] as Vector3).distance_to(boss.call("aim_point"))]
					print("[sg]   弹回 j%d ts %.2f %s" % [j, Engine.time_scale, ss])
					await _secs(0.06)
			if _arg.has("shots") and k < 3:
				for j in 6:
					await _snap("duel%d_%d_%d" % [ph, k, j])
					await _secs(float(_f("snap_gap", 0.06)))
			k += 1
		if t > 2.0 and int(boss.get("state")) == IDLE:
			break
		if stag and t > 1.0 and _arg.has("shots"):
			for j in 4:
				await _snap("duel%d_fin_%d" % [ph, j])
				await _secs(0.12)
			break
	var nb := int(vol.get("n_back")) - b0
	print("[sg] 问剑 阶段%d：%d 柄 弹回 %d，踉跄 %s，主角最远离原地 %.1f 米，挨了 %.0f，期间算隐身 %s，用时 %.1f 秒" % [ph, cnt, nb, str(stag), far, _lost, str(hid), t])
	if miss:
		_check(nb == 0 and _lost > 0.0, "问剑 不按就挨")
	else:
		_check(nb >= cnt, "问剑 全弹回")
		_check(stag, "问剑 全弹回后踉跄")
		_check(far < 8.0, "按攻击没被拽着冲向它")


func _idle_wait(sec: float) -> bool:
	var t := 0.0
	while t < sec and int(boss.get("state")) != IDLE:
		await get_tree().process_frame
		t += get_process_delta_time()
	return int(boss.get("state")) == IDLE


func _all(a: String) -> void:
	for ph: int in ([int(a)] if a != "" else [0, 1, 2]):
		_to_phase(ph)
		for nm: String in boss.call("moves"):
			if ph == 0 and SgBoss.sword_for(nm) == "burial":
				continue
			if (nm in ["comet", "lattice", "wheel", "rdash"] and ph == 0) or (nm == "sever" and ph != 0) or (nm == "rift" and ph != 1):
				continue
			var lim := 20.0 if nm in ["sever", "rift"] else 9.0
			for air: float in [0.0, 18.0]:
				await _idle_wait(8.0)
				if nm == "rain":
					for id: String in boss.get("IDS"):
						if (boss.get("blades")[id] as Node).get("st") == 1:
							boss.call("_part_on", id, false)
							(boss.get("blades")[id] as Node).call("vanish")
							(boss.get("slot_of") as Dictionary).erase(id)
					boss.call("drop_hand")
				elif nm == "swap" or nm == "call":
					if (boss.call("planted") as Array).is_empty():
						boss.call("plant_at", "mountain", boss.call("_free_slot", player.global_position))
				_arm(nm)
				_put(9.0, air)
				(dir.get("log_hits") as Array).clear()
				_lost = 0.0
				var t0 := float(boss.get("_t"))
				var first := -1.0
				boss.call("attack", nm)
				while float(boss.get("_t")) - t0 < lim and int(boss.get("state")) != IDLE:
					await get_tree().process_frame
					if first < 0.0 and not (dir.get("log_hits") as Array).is_empty():
						first = float(boss.get("_t")) - t0
				var sec := float(boss.get("_t")) - t0
				print("[sg] 阶段%d %-7s 高%2.0f  共 %.2f 秒  首次判定 %.2f  命中 %d 次  伤害 %.0f  主角 状态%d 血%.0f%s 离它%.1f" % [ph, nm, air, sec, first, (dir.get("log_hits") as Array).size(), _lost, int(player.st), float(player.melee.hp), " 倒下" if player.dead else "", Vector2(player.global_position.x - boss.global_position.x, player.global_position.z - boss.global_position.z).length()])
				if sec >= lim - 0.1:
					_check(false, "%s 没走完（状态 %d atk %s）" % [nm, int(boss.get("state")), str(boss.get("atk"))])
				if first >= 0.0 and first < 0.4:
					_check(false, "%s 出手到判定只有 %.2f 秒" % [nm, first])
	_check(true, "逐招跑完")


## 打一下（走真的受击入口）
func _strike(launch := "", dmg := 30.0, key := "core") -> void:
	var p: Node = (boss.get("parts") as Dictionary)[key]
	var i := {"dmg": dmg, "heavy": launch != "", "dir": Vector3.UP, "kb": 6.0}
	if launch != "":
		i["launch"] = launch
	boss.call("part_hit", p, i, player)


func _swap(how: String) -> void:
	_put(10.0, 0.0)
	await _secs(0.6)
	boss.set("uses", 0)
	boss.call("attack", "swap")
	var pk := str(boss.get("pick"))
	print("[sg] 它要去拔 ", pk)
	match how:
		"break":
			await _bsecs(0.3)
			for i in 12:
				_strike("", 30.0, "b_" + pk)
				await _bsecs(0.05)
			_check(not (boss.call("planted") as Array).has(pk), "那柄碎了")
			await _bsecs(0.3)
			_check(str(boss.get("pick")) != pk, "它改主意了")
		"fling":
			await _bsecs(0.2)
			var h := float(boss.get("hp"))
			var other := ""
			for id: String in boss.call("planted"):
				if id != pk:
					other = id
			_strike("fwd", 30.0, "b_" + other)
			for i in 10:
				await _snap("fling_%02d" % i)
				await _bsecs(0.07)
			await _bsecs(0.8)
			_check(float(boss.get("hp")) < h, "掷剑打中它")
		"knock":
			var t := 0.0
			while t < 4.0 and str(boss.get("sub")) != "swap":
				await get_tree().process_frame
				t += get_process_delta_time()
			await _bsecs(0.7)
			await _snap("knock_a")
			_strike("down", 60.0)
			_check(int(boss.get("state")) == int(BkBoss.S.DOWN), "重击把它打下来")
			for i in 6:
				await _bsecs(0.18)
				await _snap("knock_%02d" % i)
		_:
			await _burst("swap")
	await _idle_wait(8.0)
	print("[sg] ", boss.get("stats2"))


func _ult(fail: bool) -> void:
	_put(10.0, 0.0)
	_to_phase(1)
	boss.set("hp", float(boss.get("max_hp")) * 0.34)
	await _secs(0.8)
	boss.call("_shift", 2)
	var u: Node = boss.get("ult")
	var t := 0.0
	var i := 0
	var climb := 0.0
	var was := 0
	var every := _f("dt", 0.5)
	var acc := 0.0
	while t < 60.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		acc += dt
		var st := int(u.get("st"))
		if st != was:
			print("[sg] 大招 %d → %d @ %.1f 秒，主角 %s 状态 %d，它 %s" % [was, st, t, player.global_position.snapped(Vector3.ONE), player.st, boss.global_position.snapped(Vector3.ONE)])
			was = st
			acc = every
		if acc >= (0.12 if st == 5 else (every * 2.5 if st == 3 else every)) and i < int(_f("n", 90.0)):
			acc = 0.0
			await _snap("ult_%02d" % i)
			i += 1
		if st == 3 or st == 4:
			climb += dt
			if int(climb / 2.0) != int((climb - dt) / 2.0):
				print("[sg]   冲 %.0f 秒：主角 %s 状态 %d 速度 %.1f，离它 %.0f，剩 %.0f" % [climb, player.global_position.snapped(Vector3.ONE), player.st, player.velocity.length(), player.global_position.distance_to(boss.global_position), float(boss.get("ult_left"))])
			if not fail:
				_climb_bot(u, st == 4)
			if _arg.has("trace") and Engine.get_process_frames() % 20 == 0:
				for ci in player.get_slide_collision_count():
					var co := player.get_slide_collision(ci)
					if co.get_normal().y < 0.6:
						var cb := co.get_collider() as Node
						print("[sg]     碰 %s 法线 %s 点 %s 元 %s" % [cb.get_path() if cb != null else "?", co.get_normal().snapped(Vector3.ONE * 0.01), co.get_position().snapped(Vector3.ONE * 0.1), cb.get_meta_list() if cb != null else []])
				var ml: Object = player.get("melee")
				print("[sg]     v %s 位 %s 招 %s 忙 %s 管 %s 管速 %s 慢 %.2f 顿 %s dash %s" % [player.velocity.snapped(Vector3.ONE * 0.1), player.global_position.snapped(Vector3.ONE * 0.1), ml.get("st"), ml.call("busy"), ml.call("drives_motion"), ml.get("drive_vel"), ml.call("move_mul"), Combat.frozen(), player.is_dashing()])
		if (st == 0 and t > 6.0) or not is_instance_valid(boss):
			break
	_free_keys()
	for j in int(_f("tail", 6.0)):
		await _snap("ult_z%02d" % j)
		await _secs(0.5)
	print("[sg] 冲剑用了 %.1f 秒，挨了 %.0f" % [climb, _lost])
	_check(bool(u.get("won")) != fail, "大招结局对得上（%s）" % ("没冲到" if fail else "对斩"))
	_check(u.get("body") == null, "剑面碰撞收掉了")


## 面朝剑柄往上冲；快到了就打
func _climb_bot(u: Node, ready: bool) -> void:
	var tip: Vector3 = u.get("tip")
	var up: Vector3 = u.get("up_dir")
	var pc := player.center()
	if _arg.has("fly") and player.st != Player.St.AIR:
		player.enter_air_combat()
	var s := maxf((pc - tip).dot(up), 22.0)
	var to := (tip + up * (s + 14.0) + (u.get("nrm") as Vector3) * 4.5) - pc
	if (boss.call("aim_point") as Vector3).distance_to(pc) < 20.0:
		to = (boss.call("aim_point") as Vector3) - pc
	_look(to)
	if not _arg.has("fly"):
		cam.pitch = -0.28
	_key("move_forward", true)
	if ready and (boss.call("aim_point") as Vector3).distance_to(pc) < 9.0 and Engine.get_process_frames() % 14 == 0:
		_tap("attack")


func _look(v: Vector3) -> void:
	cam.yaw = atan2(-v.x, -v.z)
	cam.pitch = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -1.2, 1.2)


# ====================================================================
# 两种脚本化玩家
# ====================================================================

## 看圈反应（会打 / 演示共用）：弹幕快到跟前 → 点攻击弹回去；红圈缩到底 → 瞬移。返回这一帧有没有动作
var _rx := {"cd": 0.0, "side": 0.0, "n": 0, "back": 0, "red": 0}


func _react(dt: float, d: float) -> bool:
	_rx["cd"] = float(_rx["cd"]) - dt
	_rx["side"] = float(_rx["side"]) - dt
	if float(_rx["side"]) <= 0.0 and float(_rx["side"]) > -dt - 0.001:
		_key("move_left", false)
	if float(_rx["cd"]) > 0.0:
		return true
	var vol: Node = boss.get("vol")
	if vol != null and float(vol.get("eta")) < 0.10:
		_rx["cd"] = 0.16
		_rx["back"] = int(_rx["back"]) + 1
		_tap("attack")
		return true
	var now := float(boss.get("_t"))
	for e: Dictionary in boss.get("due"):
		if int(e["n"]) != int(boss.get("_n")) or e.has("done"):
			continue
		var left := float(e["t"]) - now
		if left < 0.10 and left > -0.10:
			e["done"] = true
			_rx["n"] = int(_rx["n"]) + 1
			_rx["red"] = int(_rx["red"]) + 1
			_rx["cd"] = 0.22
			_rx["side"] = 0.34
			_key("move_left", true)
			_tap("sprint")
			return true
	return false


## 乱打：贴上去一直按攻击，什么都不躲。会打：平时不硬拼、看招躲，收招 / 换剑 / 倒地才上；顺手拔剑掷它
func _bot(skill: bool) -> void:
	_heal = false
	_hold = false
	_put(14.0, 0.0)
	player.enter_air_combat()
	_lost = 0.0
	_deaths = 0
	_hp_last = 100.0
	var sec := _f("sec", 120.0)
	var full := _arg.has("full")
	var h0 := float(boss.get("max_hp"))
	var t := 0.0
	var next := 0.0
	var mark := 0.0
	var blinks := 0
	var long := 0
	var frames := 0
	var ph := 0
	var ph_t := [0.0, 0.0, 0.0]
	var w0 := Time.get_ticks_usec()
	var blade_t := 4.0
	var open_seen := 0.0
	var sk_t := 3.0
	var sk_i := 0
	while (t < sec or full) and t < 600.0 and is_instance_valid(boss) and int(dir.get("state")) == 2:
		await get_tree().process_frame
		var ms := float(Time.get_ticks_usec() - w0) / 1000.0
		w0 = Time.get_ticks_usec()
		if not is_instance_valid(boss):
			break
		long += 1 if ms > 50.0 else 0
		frames += 1
		var dt := minf(get_process_delta_time(), 0.1)
		t += dt
		ph = int(boss.get("phase"))
		ph_t[ph] += dt
		if t >= mark:
			mark += _f("log", 15.0)
			print("[sg] · %3.0f 秒 阶段 %d 血 %.1f%% 挨打 %.0f 倒下 %d 次 手里 %s" % [t, ph + 1, 100.0 * float(boss.get("hp")) / h0, _lost, _deaths, str(boss.get("sword"))])
			if _arg.has("shots"):
				await _snap("%s_%03d" % ["skill" if skill else "mash", int(t)])
				w0 = Time.get_ticks_usec()
		if player.dead:
			_free_keys()
			continue
		var st := int(boss.get("state"))
		if st == int(BkBoss.S.ULT):
			var u: Node = boss.get("ult")
			if int(u.get("st")) >= 3:
				_climb_bot(u, int(u.get("st")) == 4)
			continue
		if player.st == Player.St.GROUND:
			player.enter_air_combat()
		var bp: Vector3 = boss.call("aim_point")
		var v := bp - player.center()
		var d := v.length()
		_look(v)
		next -= dt
		sk_t -= dt
		if not skill:
			_key("move_forward", d > 3.0)
			if next <= 0.0:
				next = 0.16
				_tap("attack")
			if sk_t <= 0.0:                  # 技能好了就放，不看它在干什么
				sk_t = 1.6
				sk_i += 1
				_tap(["burst", "skill_next", "summon"][sk_i % 3])
			continue
		# ---- 会打 ----
		var down := st == int(BkBoss.S.DOWN)
		var weak := float(boss.get("open_t")) > 0.12 or str(boss.get("sub")) == "swap" or down
		open_seen = open_seen + dt if weak else 0.0
		var atk := st == int(BkBoss.S.ATTACK) and not weak
		if weak and open_seen > 0.18:       # 人的反应时间
			_key("move_back", false)
			_key("move_left", false)
			_key("move_forward", d > 2.6)
			if next <= 0.0:
				next = 0.16
				_tap("attack")
			if down and sk_t <= 0.0:          # 技能攒到它倒地才放
				sk_t = 0.9
				sk_i += 1
				_tap(["burst", "skill_next", "summon"][sk_i % 3])
			continue
		blade_t -= dt
		_key("move_forward", d > 12.0)
		_key("move_back", d < 6.5)
		if atk or float((boss.get("vol") as Node).get("eta")) < 1.0:
			_react(dt, d)
			blinks = int(_rx["red"])
		else:
			_key("move_left", false)
			if blade_t <= 0.0 and st == IDLE:
				blade_t = 9.0
				for id: String in boss.call("planted"):
					if (boss.call("pt", "b_" + id) as Vector3).distance_to(player.center()) < 16.0:
						_strike("fwd", 30.0, "b_" + id)      # 直接用受击入口代打（真键位的命中另有 swap 自检）
						break
	_free_keys()
	var hp := float(boss.get("hp")) if is_instance_valid(boss) else 0.0
	print("[sg] 【%s】%.0f 秒打掉 %.1f%% 血（每分钟 %.1f%%），挨了 %.0f 伤害（每分钟 %.0f），倒下 %d 次，闪 %d 次，各阶段 %s 秒" % ["会打" if skill else "乱打", t, 100.0 * (h0 - hp) / h0,
			100.0 * (h0 - hp) / h0 / t * 60.0, _lost, _lost / t * 60.0, _deaths, blinks, str(ph_t.map(func(x: float) -> float: return snappedf(x, 1.0)))])
	if is_instance_valid(boss):
		print("[sg] ", boss.get("stats2"))
	print("[sg] 帧 %d，平均 %.1f ms，>50ms 的 %d 帧" % [frames, t * 1000.0 / maxf(frames, 1), long])


func _perf() -> void:
	_hold = false
	_put(12.0, 4.0)
	player.enter_air_combat()
	for ph in 3:
		if ph > 0:
			_to_phase(ph)
		await _secs(2.0)
		var ts := PackedFloat32Array()
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		var gpu := 0.0
		var cpu := 0.0
		var scr := 0.0
		var a := 0.0
		while a < _f("sec", 20.0):
			await get_tree().process_frame
			var dt := get_process_delta_time()
			a += dt
			ts.append(dt * 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			scr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var n := float(ts.size())
		ts.sort()
		print("[sg] 性能 阶段%d：平均 %.1f ms p95 %.1f 最长 %.1f；显卡 %.1f 画面CPU %.1f 脚本 %.1f；绘制 %d 图元 %d 节点 %d" % [ph + 1, a * 1000.0 / n, ts[int(n * 0.95)], ts[ts.size() - 1], gpu / n, cpu / n, scr / n,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
