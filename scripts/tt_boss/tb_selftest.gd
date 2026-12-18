extends Node
## TB-01 东京铁塔 Boss 战自检 / 截图（入口 scripts/tt_boss/tt_boss_test.tscn，`-- --ttb=<模式> [--tag=名]`；导演看到 --ttb 开头的参数就挂上这个）。
##   pose   摆姿势看模型：悬停 / 张嘴 / 盯人 / 展翼 / 收翼 / 甩尾 / 喉火 / 烧亮 / 烧尽 / 几段动画的关键帧（ttb_pose_*.jpg）
##   move:<招>[:<阶段 0~2>]   点一招，隔 --dt=0.5 秒截一张、共 --n=8 张（ttb_<招>_<序号>.jpg）；
##          招名另有：shift（转到下一阶段的演出）/ down（破绽）/ wing（打断一只翼）/ ult（大招放到炸）/ cores（大招中途把日核打完）/ die（击败）
##          --view=side（默认，侧面远景）/ play（玩家自己的镜头）/ top（俯视）/ front（主角身后高处）；--dist=45 主角离 Boss 多远；--air=20 主角飞多高
## 自检里主角每帧回满血，Boss 不自己出招（逐招点）。打印 [ttb] 结果后退出。故意不写 class_name。

const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")

var dir: Node = null
var m: Node = null
var boss: Node3D = null
var player: Player = null
var cam: CameraRig = null
var fails: Array[String] = []
var _heal := true
var _hp_min := 1.0e9             # 出招期间主角血最低到过多少
var _died := false
var _sim_hp := 100.0             # 「不回血的话」主角还剩多少血
var _dmg_acc := 0.0              # 回血回掉了多少（= 这段时间挨了多少伤害）
var _hold_ai := true
var _tag := ""
var _view_on := false
var _view_xf := Transform3D.IDENTITY
var _view_fov := 60.0
var _view_fn := Callable()       # 每帧算机位：() -> [eye, target]
var _arg := {}                   # 其它 --k=v


func _ready() -> void:
	_run.call_deferred()


func _process(_delta: float) -> void:
	if _heal and player != null and not player.dead:
		# 挨了打马上回满（不然站桩的主角真倒下，导演会让龙退场）；另记一条「不回血的话」的血线，报最低到过多少、会不会倒
		var lost := maxf(float(player.melee.HP_MAX) - float(player.melee.hp), 0.0)
		_dmg_acc += lost
		_sim_hp -= lost
		player.melee.hp = player.melee.HP_MAX
		player.mp = player.mp_max()
		_hp_min = minf(_hp_min, _sim_hp)
		if _sim_hp <= 0.0:
			_died = true
	if player != null and player.dead:
		_died = true
	if _hold_ai and boss != null and is_instance_valid(boss):
		boss.set("_gap", 99.0)
	if _probe_on and boss != null and is_instance_valid(boss) and int(boss.get("f_face")) == 1:
		# 朝飞行方向飞的时候：身子的朝向和实际速度方向差多少度（差得多 = 横着 / 倒着飞）
		var v: Vector3 = boss.get("f_vel")
		var hv := Vector3(v.x, 0.0, v.z)
		if hv.length() > 8.0:
			var fw: Vector3 = boss.call("_fwd")
			var a := rad_to_deg(fw.angle_to(hv.normalized()))
			_probe["n"] = int(_probe.get("n", 0)) + 1
			_probe["sum"] = float(_probe.get("sum", 0.0)) + a
			_probe["max"] = maxf(float(_probe.get("max", 0.0)), a)
			if a > 45.0:
				_probe["bad"] = int(_probe.get("bad", 0)) + 1
				if int(_probe["bad"]) <= 8:
					print("[ttb]   偏 ", snappedf(a, 1.0), "° 轨迹第 ", snappedf(float(boss.get("_trk_t")), 0.01), " 秒 速度 ", v.snapped(Vector3.ONE), " 俯仰 ", snappedf(rad_to_deg(float(boss.get("f_pitch"))), 1.0))
			_probe["roll"] = maxf(float(_probe.get("roll", 0.0)), absf(rad_to_deg(float(boss.get("f_roll")))))
			_probe["p_lo"] = minf(float(_probe.get("p_lo", 0.0)), rad_to_deg(float(boss.get("f_pitch"))))
			_probe["p_hi"] = maxf(float(_probe.get("p_hi", 0.0)), rad_to_deg(float(boss.get("f_pitch"))))
			_probe["spd"] = maxf(float(_probe.get("spd", 0.0)), v.length())
	if _view_on and cam != null:
		if _view_fn.is_valid():
			var r: Array = _view_fn.call()
			_look(r[0], r[1])
		cam.cine_xf = _view_xf
		cam.cine_fov = _view_fov
		cam.cine_k = 1.0


var _probe_on := false
var _probe := {}


## 飞行朝向的量：开 / 报（返回偏得最多的角度）
func _probe_begin() -> void:
	_probe = {}
	_probe_on = true


func _probe_report(what: String) -> float:
	_probe_on = false
	var n := int(_probe.get("n", 0))
	print("[ttb] ", what, " 飞行朝向：采样 ", n, " 帧，机头偏离速度方向 平均 ", snappedf(float(_probe.get("sum", 0.0)) / maxf(float(n), 1.0), 0.1), "° 最大 ", snappedf(float(_probe.get("max", 0.0)), 0.1),
			"°，偏过 45° 的 ", int(_probe.get("bad", 0)), " 帧；侧倾最大 ", snappedf(float(_probe.get("roll", 0.0)), 1.0), "°，俯仰 ", snappedf(float(_probe.get("p_lo", 0.0)), 1.0), "° ~ ",
			snappedf(float(_probe.get("p_hi", 0.0)), 1.0), "°，最快 ", snappedf(float(_probe.get("spd", 0.0)), 1.0), " 米/秒")
	return float(_probe.get("max", 0.0))


func _look(eye: Vector3, to: Vector3) -> void:
	var d := (to - eye).normalized()
	_view_xf = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.FORWARD), eye)


## 固定机位：eye / to 是世界坐标
func _view(eye: Vector3, to: Vector3, fov := 60.0) -> void:
	_view_fn = Callable()
	_look(eye, to)
	_view_fov = fov
	_view_on = true


## 跟着 Boss 的机位：off 是相对 Boss 朝向的偏移（x 右 / y 上 / z 前，米），盯着身体中心往上 up 米
func _view_boss(off: Vector3, up := 0.0, fov := 60.0) -> void:
	_view_fov = fov
	_view_on = true
	_view_fn = func() -> Array:
		var c: Vector3 = boss.call("body_center")
		var fw: Vector3 = boss.call("_fwd")
		var rt := fw.cross(Vector3.UP)
		return [c + rt * off.x + Vector3.UP * off.y + fw * off.z, c + Vector3.UP * up]


func _view_off() -> void:
	_view_on = false
	_view_fn = Callable()
	if cam != null:
		cam.cine_k = 0.0


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


## 等 Boss 的战斗时钟走过 t 秒（几个实例一起跑时帧率低、每帧的战斗时间有上限，按真实时间等会少走）
func _bsecs(t: float) -> void:
	var t0 := float(boss.get("_t"))
	var real := 0.0
	while is_instance_valid(boss) and float(boss.get("_t")) - t0 < t and real < t * 8.0 + 2.0:
		await get_tree().process_frame
		real += get_process_delta_time()


func _shot(tag: String) -> void:
	await m.call("_shot", "ttb_%s%s" % [_tag, tag])


func _check(ok: bool, what: String) -> void:
	print("[ttb] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _run() -> void:
	m = dir.get("main")
	if m == null:
		m = get_tree().root.get_node_or_null("Main")
	player = dir.get("player")
	cam = dir.get("cam")
	var mode := "pose"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ttb="):
			mode = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.get_slice("=", 1) + "_"
		elif a.begins_with("--") and a.contains("="):
			_arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	# 等关卡切完、人到了塔底
	var t := 0.0
	while t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var c: Vector3 = dir.get("center")
		if not bool(m.get("_switching")) and BkBoss._hd(player.global_position, c) < 120.0:
			break
	await _secs(0.6)
	if player.realm_idx < 4:
		player.set_realm(5, false)
	print("[ttb] 模式 ", mode, " 主角段位 ", player.realm_idx, " 位置 ", player.global_position.snapped(Vector3.ONE))
	dir.call("start")
	boss = dir.get("boss")
	_check(boss != null and is_instance_valid(boss), "Boss 建出来了")
	if boss == null:
		_finish()
		return
	match mode.get_slice(":", 0):
		"pose":
			await _mode_pose()
		"intro":
			# 登场演出：导演自己的镜头，隔 --dt 秒一张
			# --view=far：改用场外的固定机位看整条航线（龙是不是顺着航线飞、过弯有没有侧倾）；--view=top：从正上方看
			var n := int(_argf("n", 10.0))
			var c0: Vector3 = dir.get("center")
			var po := player.global_position
			var outv := Vector3(po.x - c0.x, 0.0, po.z - c0.z).normalized()
			match str(_arg.get("view", "")):
				"far":
					var sdv := outv.cross(Vector3.UP)
					_view(c0 + outv * _argf("cam", 190.0) + sdv * _argf("lat", 120.0) + Vector3.UP * _argf("up", 60.0), c0 + outv * 60.0 + Vector3.UP * _argf("aim", 60.0), _argf("fov", 70.0))
				"top":
					_view(c0 + outv * 60.0 + Vector3.UP * _argf("cam", 330.0) + Vector3(0.1, 0.0, 0.1), c0 + outv * 60.0, _argf("fov", 60.0))
				"follow":
					# 跟着龙走、方向不变的机位（世界坐标里固定的偏移）：看身子是不是顺着拖出来的火走
					_view_fov = _argf("fov", 60.0)
					_view_on = true
					var offv := outv * _argf("cam", 70.0) + outv.cross(Vector3.UP) * _argf("lat", 50.0) + Vector3.UP * _argf("up", 30.0)
					_view_fn = func() -> Array:
						var bc: Vector3 = boss.call("body_center")
						return [bc + offv, bc]
			_probe_begin()
			if _arg.has("skip"):
				await _bsecs(_argf("skip", 0.0))
			for i in n:
				await _bsecs(_argf("dt", 0.7))
				await _shot("intro_%d" % i)
			# 机器忙的时候（几个实例一起跑）导演的钟比真实时间慢，拍完再等它演完，别按墙上的钟卡
			var wt := 0.0
			while wt < 20.0 and int(dir.get("state")) != 2:
				await get_tree().process_frame
				wt += get_process_delta_time()
			_check(int(dir.get("state")) == 2, "登场演完进入战斗")
			var worst := _probe_report("登场")
			_check(int(_probe.get("n", 0)) > 30 and int(_probe.get("bad", 0)) == 0, "登场全程顺着航线飞（没有横着 / 倒着飞；最大偏 %.0f°）" % worst)
		"fight":
			await _mode_fight()
		"retreat":
			await _mode_retreat()
		"loot":
			await (load("res://scripts/tt_boss/tb_loot_test.gd") as GDScript).new().run(self)      # 2026-12-15 TB-LT 打赢的遗藏
		"move":
			await _mode_move(mode.get_slice(":", 1), int(mode.get_slice(":", 2)) if mode.get_slice_count(":") > 2 else 0)
		_:
			push_warning("[ttb] 没有这个模式：" + mode)
	_finish()


func _finish() -> void:
	print("[ttb] 结果：", "全部通过" if fails.is_empty() else "失败 %d 项：%s" % [fails.size(), str(fails)])
	await _secs(0.2)
	get_tree().quit()


## 等导演进到战斗
func _wait_fight() -> void:
	var t := 0.0
	while t < 40.0 and int(dir.get("state")) != 2:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(int(dir.get("state")) == 2, "进入战斗（%.1f 秒）" % t)


func _argf(k: String, d: float) -> float:
	return float(str(_arg[k])) if _arg.has(k) else d


## 把主角放到 Boss 正前方 dist 米（偏 lat 米）、离地 air 米
func _put_player(dist: float, lat := 0.0, air := 0.0) -> void:
	var fw: Vector3 = boss.call("_fwd")
	var p := boss.global_position + fw * dist + fw.cross(Vector3.UP) * lat
	p.y = float(dir.get("level").call("ground", p.x, p.z)) + air
	player.global_position = p
	player.velocity = Vector3.ZERO
	if air > 3.0 and player.has_method("enter_air_combat"):
		player.call("enter_air_combat")


func _mode_move(nm: String, ph: int) -> void:
	await _wait_fight()
	await _secs(2.5)
	if ph > 0:
		boss.call("test_phase", ph)
		await _secs(float(_argf("settle", 4.0)))
	var dist := _argf("dist", 45.0)
	var air := _argf("air", 0.0)
	if ph > 0 or _arg.has("arena"):
		# 二 / 三阶：主角站在场子里固定的一点（塔心往 0 号街口那边 --arena=70 米）
		var c: Vector3 = dir.get("center")
		var a := 2.4677 + _argf("ang", 0.0)
		var pp := c + Vector3(cos(a), 0.0, sin(a)) * _argf("arena", 70.0)
		pp.y = float(dir.get("level").call("ground", pp.x, pp.z)) + air
		player.global_position = pp
		player.velocity = Vector3.ZERO
		if air > 3.0 and player.has_method("enter_air_combat"):
			player.call("enter_air_combat")
	else:
		_put_player(dist, _argf("lat", 0.0), air)
	await _secs(0.8)
	var view := str(_arg.get("view", "side"))
	var mid := func() -> Vector3:
		var bc: Vector3 = boss.call("body_center")
		return bc.lerp(player.global_position, 0.45)
	match view:
		"chase":
			# 跟玩家锁定镜头差不多：站在主角身后（背对 Boss 的方向）看 Boss
			_view_fov = _argf("fov", 66.0)
			_view_on = true
			_view_fn = func() -> Array:
				var bc: Vector3 = boss.call("body_center")
				var pp := player.global_position
				var back := Vector3(pp.x - bc.x, 0.0, pp.z - bc.z).normalized()
				var eye := pp + back * _argf("back", 14.0) + Vector3.UP * _argf("up", 6.0) + back.cross(Vector3.UP) * 5.0
				return [eye, bc.lerp(pp, _argf("mix", 0.25))]
		"wide":
			# 远景看整座塔：站在场子外 --cam=300 米、高 --up=70 米，盯着塔身 --aim=120 米高处
			var c0: Vector3 = dir.get("center")
			var wa := 2.4677 + _argf("wang", 0.7)
			_view(c0 + Vector3(cos(wa), 0.0, sin(wa)) * _argf("cam", 300.0) + Vector3.UP * _argf("up", 70.0), c0 + Vector3.UP * _argf("aim", 120.0), _argf("fov", 60.0))
		"hole":
			# 从主角身后看天上的黑洞（--back=30 --up=8，视野 --fov=70）
			_view_fov = _argf("fov", 70.0)
			_view_on = true
			_view_fn = func() -> Array:
				var hd: Vector3 = dir.get("_hole_dir")
				var hf := Vector3(hd.x, 0.0, hd.z).normalized()
				var he := player.global_position - hf * _argf("back", 30.0) + Vector3.UP * _argf("up", 8.0)
				return [he, he + (hd + Vector3.DOWN * _argf("aim", 0.12)).normalized() * 100.0]
		"side":
			_view_fov = 62.0
			_view_on = true
			var fw: Vector3 = boss.call("_fwd")
			var rt := fw.cross(Vector3.UP)
			var eye: Vector3 = mid.call() + rt * _argf("cam", 70.0) + Vector3.UP * 14.0 - fw * 6.0
			_view_fn = func() -> Array: return [eye, (mid.call() as Vector3) + Vector3.UP * 4.0]
		"top":
			_view_fov = 62.0
			_view_on = true
			var eye2: Vector3 = mid.call() + Vector3.UP * _argf("cam", 110.0) + Vector3(0.1, 0.0, 12.0)
			_view_fn = func() -> Array: return [eye2, mid.call()]
		"front":
			_view_fov = 62.0
			_view_on = true
			var fw2: Vector3 = boss.call("_fwd")
			var eye3: Vector3 = player.global_position + fw2 * _argf("back", 12.0) + Vector3.UP * _argf("up", 7.0) + fw2.cross(Vector3.UP) * 6.0
			_view_fn = func() -> Array: return [eye3, (boss.call("body_center") as Vector3) + Vector3.UP * _argf("aim", 0.0)]
	var hp0: float = player.melee.HP_MAX
	_sim_hp = hp0
	_hp_min = hp0
	_died = false
	var hits0 := int((boss.get("stat") as Dictionary).get("hits", 0))
	print("[ttb] 出招 ", nm, " 阶段 ", boss.get("phase"), " 距离 ", snappedf(BkBoss._hd(player.global_position, boss.global_position), 0.1))
	match nm:
		"shift":
			boss.call("_shift", int(boss.get("phase")) + 1)
		"down":
			boss.call("_down", _argf("sec", 6.0))
		"die":
			boss.call("_die")
		"wing":
			var wp: Node = (boss.get("parts") as Dictionary)["wing_l"]
			wp.set("own_hp", 0.0)
			boss.call("_break_part", wp)
		"cores":
			boss.call("attack", "ult")
			await _bsecs(_argf("wait", 5.0))
			for e: Array in (boss.get("_cores") as Array).duplicate():
				(e[0] as Node).set("own_hp", 0.0)
				boss.call("_break_part", e[0])
				await _bsecs(0.5)
		_:
			boss.call("attack", nm)
	var n := int(_argf("n", 8.0))
	var step := _argf("dt", 0.5)
	if _arg.has("skip"):
		await _bsecs(_argf("skip", 0.0))
	var bt0 := float(boss.get("_t"))
	for i in n:
		await _bsecs(bt0 + step * float(i + 1) - float(boss.get("_t")))
		await _shot("%s_%d" % [nm, i])
	var hn: Variant = dir.get("_hole")
	if hn != null and is_instance_valid(hn):
		var hm := hn as MeshInstance3D
		var c3 := get_viewport().get_camera_3d()
		print("[ttb] 天上黑洞 visible=", hm.visible, " 在树里=", hm.is_inside_tree(), " 离镜头 ", snappedf(hm.global_position.distance_to(c3.global_position), 1.0), " 缩放 ", snappedf(hm.global_basis.get_scale().x, 1.0),
				" 镜头远裁面 ", c3.far, " 在画面里=", not c3.is_position_behind(hm.global_position), " 屏幕点 ", c3.unproject_position(hm.global_position).snapped(Vector2.ONE),
				" age=", snappedf(float(dir.get("_hole_age")), 0.1), " k=", dir.get("_hole_k"), " 材质 k=", (hm.material_override as ShaderMaterial).get_shader_parameter("k"))
	if boss == null or not is_instance_valid(boss):
		print("[ttb] 招式统计 Boss 已退场；主角血 ", snappedf(hp0, 0.1), " → 最低 ", snappedf(_hp_min, 0.1), " 倒下过 ", _died)
		_heal = true
		return
	print("[ttb] 招式统计 命中 ", int((boss.get("stat") as Dictionary).get("hits", 0)) - hits0, " 次；主角血 ", snappedf(hp0, 0.1), " → 最低 ", snappedf(_hp_min, 0.1),
			" 倒下过 ", _died, "；Boss 状态 ", boss.get("state"), " 血 ", snappedf(float(boss.get("hp")) / float(boss.get("max_hp")), 0.01))
	_heal = true


## 团灭复位：打到三阶（塔断了、推倒两栋楼、黑洞挂在天上）→ 主角倒下 → 导演让龙退场、塔 / 楼 / 天色复原、主角在出生点再起 →
## 走回塔底，龙重新登场。每一步核对关卡和导演的状态
func _mode_retreat() -> void:
	await _wait_fight()
	await _secs(1.0)
	var lv: Node = dir.get("level")
	var tw: Node = dir.get("tower")
	boss.call("test_phase", 2)
	await _secs(9.0)
	_check(bool(tw.get("severed")), "塔断了")
	_check(float(lv.get("tb_cut_y")) < 1.0e6, "关卡碰撞知道塔断在哪（tb_cut_y %.1f）" % float(lv.get("tb_cut_y")))
	_check((lv.get("tb_solids") as Array).size() >= 1, "插在场上的塔尖算实心（%d 截）" % (lv.get("tb_solids") as Array).size())
	var tp: Vector3 = lv.get("tower_pos")
	_check(not bool(lv.call("solid_at", Vector3(tp.x, float(lv.get("tb_cut_y")) + 30.0, tp.z))), "断口以上的塔身不再挡人")
	_check(bool(lv.call("solid_at", Vector3(tp.x, float(lv.get("tb_cut_y")) - 20.0, tp.z))), "断口以下的塔身还在")
	var sol: Array = (lv.get("tb_solids") as Array)[0]
	_check(bool(lv.call("solid_at", Vector3(float(sol[0]), float(sol[3]) + 6.0, float(sol[1])))), "塔尖那一截撞得到")
	var ring: Array = lv.call("dk_ring")
	var down := 0
	for e: Dictionary in ring:
		if bool(e.get("alive", true)) and down < 2:
			lv.call("dk_flatten", int(e["i"]), Vector3.RIGHT)
			down += 1
	await _secs(1.0)
	await _shot("retreat_0")
	var dead0 := 0
	for e: Dictionary in (lv.call("dk_ring") as Array):
		if not bool(e.get("alive", true)):
			dead0 += 1
	_check(dead0 >= 2, "倒了 %d 栋楼" % dead0)
	_check(dir.get("_hole") != null and bool(dir.get("_hole_on")), "天上的黑洞开着")
	# 主角倒下
	_heal = false
	player.call("die_now")
	await _secs(0.4)
	_check(player.dead, "主角倒下")
	await _secs(5.0)
	_check(int(dir.get("state")) == 0, "导演回到等待（state %d）" % int(dir.get("state")))
	_check(dir.get("boss") == null or not is_instance_valid(dir.get("boss")), "龙退场了")
	_check(not bool(tw.get("severed")), "塔复原")
	_check(float(lv.get("tb_cut_y")) > 1.0e6 and (lv.get("tb_solids") as Array).is_empty(), "关卡碰撞复原")
	_check(bool(lv.call("solid_at", Vector3(tp.x, tp.y + 150.0, tp.z))), "塔身又挡人了")
	var alive := 0
	for e: Dictionary in (lv.call("dk_ring") as Array):
		if bool(e.get("alive", true)):
			alive += 1
	_check(alive == ring.size(), "外圈的楼都回来了（%d / %d）" % [alive, ring.size()])
	_check(not player.dead, "主角再起")
	_check(player.global_position.distance_to(lv.call("spawn_point")) < 30.0, "主角在出生点")
	_check(not bool(dir.get("_hole_on")), "黑洞合上了")
	await _secs(2.0)
	await _shot("retreat_1")
	# 走回去：龙重新登场（自检下导演不自动开打，这里把它放开）
	_heal = true
	dir.set("auto", true)
	(dir.get("event") as Node).call("_begin_open")      # 2026-12-15 起只有降临窗口里才会再来
	lv.call("goto_boss")
	await _secs(float(dir.get("retry")) + 4.5)
	_check(int(dir.get("state")) == 1 or int(dir.get("state")) == 2, "走回塔底，龙重新登场（state %d）" % int(dir.get("state")))
	await _secs(6.0)
	await _shot("retreat_2")
	boss = dir.get("boss")
	_check(boss != null and is_instance_valid(boss) and int(boss.get("phase")) == 0, "新的一场从一阶开始")


## 整场自动打一遍：龙自己选招；主角绕着场子跑圈（脚本直接挪位置，不闪不挡不还手，挨了打马上回满）；
## 按时间表把龙的血压过两条血线（--p2 / --p3 秒）、最后打死（--kill 秒）。记下每个阶段出了哪些招、挨了几下 / 多少伤害；每 --dt 秒拍一张玩家镜头。
## --still = 主角站着不动；--r=跑圈半径
func _mode_fight() -> void:
	await _wait_fight()
	_hold_ai = false
	boss.set("_gap", 1.0)
	var lv: Node = dir.get("level")
	var c: Vector3 = dir.get("center")
	var core: Node = (boss.get("parts") as Dictionary)["core"]
	var marks: Array[float] = [_argf("p2", 40.0), _argf("p3", 85.0), _argf("kill", 150.0)]
	var shot_dt := _argf("dt", 7.0)
	var next_shot := shot_dt
	var si := 0
	var ang := 2.4677
	var rad := _argf("r", 62.0)
	var per := {0: [], 1: [], 2: []}
	var hit_ph := {0: 0, 1: 0, 2: 0}
	var dmg_ph := {0: 0.0, 1: 0.0, 2: 0.0}
	var sec_ph := {0: 0.0, 1: 0.0, 2: 0.0}
	var last := ""
	var last_state := -1
	var hits_prev := 0
	var air := _argf("air", 0.0)
	var chase := _arg.has("chase")
	var top_ph := {0: 0.0, 1: 0.0, 2: 0.0}        # 各阶段限高生效时龙原点最高离塔脚多少
	var top_free := 0.0                           # 不限高的时候（踞塔 / 演出）最高到过多少
	var twr_y := (boss.get("tower") as Vector3).y
	var lim := float((boss.get_script() as Script).get_script_constant_map().get("FLY_CEIL", 84.0))
	var under := false
	var top_at := {0: "", 1: "", 2: ""}           # 最高那一下是哪一招 / 什么状态、第几秒
	_dmg_acc = 0.0
	var t0 := float(boss.get("_t"))
	var t_prev := 0.0
	var real := 0.0
	var won := false
	while real < 600.0:
		await get_tree().process_frame
		real += get_process_delta_time()
		if int(dir.get("state")) == 3:
			won = true
			break
		if boss == null or not is_instance_valid(boss):
			break
		var t := float(boss.get("_t")) - t0
		var dt := t - t_prev
		t_prev = t
		var ph := clampi(int(boss.get("phase")), 0, 2)
		sec_ph[ph] = float(sec_ph[ph]) + dt
		var hits := int((boss.get("stat") as Dictionary).get("hits", 0))
		hit_ph[ph] = int(hit_ph[ph]) + hits - hits_prev
		hits_prev = hits
		dmg_ph[ph] = float(dmg_ph[ph]) + _dmg_acc
		_dmg_acc = 0.0
		var st := int(boss.get("state"))
		var atk := str(boss.get("atk"))
		if (st == 4 or st == 7) and (atk != last or last_state != st):
			(per[ph] as Array).append(atk if st == 4 else "ult")
			last = atk
		if st != 4 and st != 7:
			last = ""
		last_state = st
		# 主角跑圈（三阶蓄大招时不躲，看全场挨多少）
		if not _arg.has("still") and not player.dead:
			ang += dt * 11.0 / rad
			var pp := c + Vector3(cos(ang), 0.0, sin(ang)) * rad
			pp.y = float(lv.call("ground", pp.x, pp.z)) + air
			if chase:
				pp.y = maxf(pp.y, boss.global_position.y + 34.0)      # 一直往龙头顶上飞（以前它会跟着一路往上爬）
			player.global_position = pp
			player.velocity = Vector3.ZERO
		var bh := boss.global_position.y - twr_y
		if is_finite(float(boss.get("f_ceil_y"))):
			# 刚从踞塔 / 演出回来还在上限以上的那一段是在往下降，不算；降到上限以下之后再冒上去才算
			under = under or bh <= lim
			if under and bh > float(top_ph[ph]):
				if _arg.has("dbgh") and bh > lim * 0.6 and float(top_ph[ph]) <= lim * 0.6 + 0.0 or _arg.has("dbgh") and bh > lim + 1.0 and float(top_ph[ph]) <= lim + 1.0:
					print("[ttb] 飞高 t=", snappedf(t, 0.1), " 阶段 ", ph, " st ", st, " atk ", atk, " 位置 ", boss.global_position.snapped(Vector3.ONE * 0.1), " 目标 ", (boss.get("f_goal") as Vector3).snapped(Vector3.ONE * 0.1),
							" 轨迹 ", boss.call("on_track"), " 速度 ", (boss.get("f_vel") as Vector3).snapped(Vector3.ONE * 0.1), " 限高 ", boss.get("f_ceil_y"), " _ceil ", boss.get("_ceil"),
							" 悬高 ", boss.get("_duel_h"), " 锚 ", boss.get("_duel_anchor"), " 主角 ", player.global_position.snapped(Vector3.ONE * 0.1), " 塔 ", boss.get("tower"),
							" 地面 ", snappedf(float(lv.call("ground", boss.global_position.x, boss.global_position.z)), 0.1))
				top_ph[ph] = bh
				top_at[ph] = "%s@%.1fs" % [atk if st == 4 else "st%d" % st, t]
		else:
			under = false
			top_free = maxf(top_free, bh)
		# 按时间表压血
		if bool(boss.call("alive")) and st != 5 and st != 1:
			if ph == 0 and t > marks[0]:
				boss.call("part_hit", core, {"dmg": 1.0e9}, null)
			elif ph == 1 and t > marks[1]:
				boss.call("part_hit", core, {"dmg": 1.0e9}, null)
			elif ph == 2 and t > marks[2]:
				boss.call("part_hit", core, {"dmg": 1.0e9}, null)
		if t >= next_shot:
			next_shot += shot_dt
			await _shot("fight_%d" % si)
			si += 1
	for ph in 3:
		var names := {}
		for a: String in (per[ph] as Array):
			names[a] = int(names.get(a, 0)) + 1
		print("[ttb] 阶段 ", ph + 1, "：", snappedf(float(sec_ph[ph]), 0.1), " 秒，出招 ", (per[ph] as Array).size(), " 次 ", names,
				"；命中 ", hit_ph[ph], " 次，伤害 ", snappedf(float(dmg_ph[ph]), 0.1), "（每 10 秒 ", snappedf(float(dmg_ph[ph]) / maxf(float(sec_ph[ph]), 1.0) * 10.0, 0.1), "）")
		print("[ttb]   顺序 ", " ".join(PackedStringArray(per[ph] as Array)))
	print("[ttb] 龙原点最高离塔脚：一阶 ", snappedf(float(top_ph[0]), 0.1), " 二阶 ", snappedf(float(top_ph[1]), 0.1), " 三阶 ", snappedf(float(top_ph[2]), 0.1),
			"（限高 ", lim, "）", top_at, "；不限高的演出 / 踞塔 ", snappedf(top_free, 0.1))
	_check(won, "打完：导演进入胜利")
	_check(float(top_ph[0]) <= (lim + 0.5 if (air > 0.0 or chase) else 50.0), "一阶没飞高（%.1f 米）" % float(top_ph[0]))
	_check(maxf(float(top_ph[1]), float(top_ph[2])) <= lim + 0.5, "二三阶没超限高")
	_check((per[0] as Array).size() >= 3, "一阶出过招")
	_check((per[1] as Array).size() >= 3, "二阶出过招")
	_check((per[2] as Array).has("ult"), "三阶放了大招")
	var tw: Node = dir.get("tower")
	_check(tw != null and bool(tw.get("severed")), "塔断了")
	print("[ttb] 断塔压倒的楼 ", (tw.get("stat") as Dictionary) if tw != null else {}, " 截图 ", si, " 张")
	await _secs(2.0)
	await _shot("fight_end")


func _mode_pose() -> void:
	await _wait_fight()
	await _secs(1.0)
	boss.set("pose_lock", true)
	print("[ttb] Boss 位置 ", boss.global_position.snapped(Vector3.ONE * 0.1), " 悬停 ", snappedf(float(boss.get("hover")), 0.1), " 血 ", int(boss.get("max_hp")))
	_view_boss(Vector3(26.0, 4.0, 42.0), 2.0, 55.0)
	await _secs(0.4)
	await _shot("pose_hover_front")
	_view_boss(Vector3(48.0, 6.0, 4.0), 0.0, 55.0)
	await _secs(0.3)
	await _shot("pose_hover_side")
	# 远景：从街口看塔底
	_view(player.global_position + Vector3(0.0, 6.0, 0.0), boss.call("body_center"), 62.0)
	await _secs(0.3)
	await _shot("pose_from_gate")
	# 张嘴 + 喉火
	_view_boss(Vector3(14.0, 6.0, 30.0), 6.0, 45.0)
	boss.set("jaw_goal", 1.0)
	boss.set("thr_goal", 1.0)
	await _secs(0.9)
	await _shot("pose_jaw_throat")
	_view_boss(Vector3(20.0, 3.0, 8.0), 6.0, 40.0)
	await _secs(0.2)
	await _shot("pose_jaw_side")
	boss.set("jaw_goal", 0.0)
	boss.set("thr_goal", 0.0)
	# 展翼 / 收翼 / 甩尾
	_view_boss(Vector3(10.0, 14.0, 52.0), 2.0, 55.0)
	boss.set("wing_lift_goal", 0.5)
	await _secs(0.8)
	await _shot("pose_wing_up")
	boss.set("wing_lift_goal", -0.3)
	boss.set("wing_sweep_goal", 0.9)
	await _secs(0.8)
	await _shot("pose_wing_tuck")
	boss.set("wing_lift_goal", 0.0)
	boss.set("wing_sweep_goal", 0.0)
	_view_boss(Vector3(6.0, 40.0, -30.0), 0.0, 55.0)
	boss.set("tail_yaw_goal", 1.2)
	await _secs(0.8)
	await _shot("pose_tail")
	boss.set("tail_yaw_goal", 0.0)
	# 烧亮（三阶）
	_view_boss(Vector3(26.0, 4.0, 42.0), 2.0, 55.0)
	boss.set("heat_goal", 1.0)
	await _secs(2.4)
	await _shot("pose_heat")
	boss.set("heat_goal", 0.0)
	boss.set("_heat", 0.0)
	# 烧尽
	boss.set("burn", 0.45)
	await _secs(0.3)
	await _shot("pose_burn")
	boss.set("burn", 0.0)
	# 动画关键帧
	boss.set("auto_anim", false)
	for e: Array in [["100130", 0.7, "land_rear"], ["100130", 3.3, "land_low"], ["110056", 1.17, "act_slam"], ["110056", 2.1, "act_low"], ["110056", 3.3, "act_sweep"]]:
		boss.call("_hold", str(e[0]), float(e[1]))
		await _secs(0.5)
		await _shot("pose_" + str(e[2]))
