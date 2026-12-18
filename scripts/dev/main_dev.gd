extends "res://scripts/main.gd"
## PF-88（总表 M-07）：main.gd 里只在演示 / 自检参数下才跑的代码，整段搬到这里。
## 正式开机不读本文件：脚本读进来就常驻到退出（GDScriptCache 强引用），网页 wasm 堆只涨不缩。
## 带 legacy 那组参数（--boss-test / --duel-shot / --raid-shot / --net=<角色>）开机时，main.gd 的 _ready 第一件事就把场景根的脚本换成本脚本
## （main._pf88_swap：下一帧 set_script，再重跑一遍 _ready），流程、成员、截图路径和以前一样。
## 外部探针在正式流程里也会调的小工具（_wait / _shot / _wait_until / _spark_setup / _duel_place / _raid_immortal）留在 main.gd。
## 2026-12-12 合并 origin/develop：theirs 删掉的老大厅演示（--shot / --combat-shot / --fx-shot / --hitfx-shot / --air-shot / --realm-shot /
## --trailer / --meadow-shot、--duel-shot --trib / --looks / --cape、木兰草原那套 --raid-shot 巡检和 _hx_* / _fp_* 探针）在这里一并删掉；
## theirs 改过的 _run_net_demo / _run_duel_demo / _run_touch_test / _run_yuanying_demo / _run_raid_demo 换成 theirs 的版本。
## 导出：正式包排除 scripts/dev/*（见任务卡 PF-88 报告）。故意不写 class_name。

const Swordsman := preload("res://scripts/swordsman.gd")

const BossArena := preload("res://scripts/boss_arena.gd")      # 剑冢 Boss 自检要它的常量；正式开机 main.gd 按需 load（PF-88）

var duelist: Swordsman


## main.arena 不再标类型（PF-88：boss_arena.gd 按需 load）；--boss-test 里要类型推断的地方走这个
func _ba() -> BossArena:
	return arena as BossArena


## 帧耗时探针（_pf_*，只在演示 / 自检里开）的每帧计数，再走正式的 _process
func _process(dt: float) -> void:
	if _pf_on:
		_pf_tick()
	super(dt)


## 联机自检：同一台机器上开三个实例，`-- --net=host`（房主，双人队）、`-- --net=mate`（双人队，应和房主同队）、
## `-- --net=foe`（独行，是敌人）。各自打印看到了什么、打没打得到，结果存 _shots/net_<角色>.txt。
func _run_net_demo(role: String) -> void:
	var out: Array = []
	var say := func(s: String) -> void:
		print("[net:%s] %s" % [role, s])
		out.append(s)
	await _wait(1.0)
	player.set_realm(4, false)
	net.my_name = {"host": "房主甲", "mate": "队友乙", "foe": "敌人丙"}.get(role, role)
	level_ui.team_size = 1 if role == "foe" else 2
	if role != "host":
		await _wait(6.0 if role == "mate" else 9.0)   # 等房主建好；敌人最后进，顺便测中途加入
	await _enter_level("city")      # 2026-12-10 木兰草原下线，换涩谷（常驻世界：都走 _join_world，房主先进先撑、后到的连上）
	if level == null:
		say.call("没进去（加入失败）")
		get_tree().quit()
		return
	var rd = level.raid
	rd._mob_root.visible = true
	_net_immortal()
	say.call("进入大世界：联机=%s 我的编号 %d 房间 %d 人 种子 %d 亮着的传送阵 %s" % [net.active, net.my_id, net.players.size(), net.seed_v,
			str(rd._extracts.map(func(e: Dictionary) -> bool: return bool(e["active"])))])
	# 各自站开一点，免得叠在一起
	var off: Vector3 = {"host": Vector3(0, 0, 0), "mate": Vector3(5, 0, 0), "foe": Vector3(-5, 0, 3)}.get(role, Vector3.ZERO)
	player.global_position = level.spawn_point() + off
	var t_end := Time.get_ticks_msec() + 60000
	var hp_min := 100.0
	var seen_mobs := 0
	var ids := {}      # 角色名 → 玩家编号
	# 等三个人到齐
	while Time.get_ticks_msec() < t_end and (net.players.size() < 3 or net.remotes.size() < 2):
		await _wait(0.5)
	if net.players.size() < 3:
		say.call("没等到三个人到齐（房间 %d 人）" % net.players.size())
	else:
		for id: int in net.players.keys():
			var nm: String = net.players[id]["name"]
			ids["host" if nm == "房主甲" else ("mate" if nm == "队友乙" else "foe")] = id
		await _wait(1.5)
		# 1. 谁是队友、谁能打、索敌选谁
		for id: int in net.remotes.keys():
			var r: Node3D = net.remotes[id]
			var res: int = r.air_hit(player, {"dmg": 38.0, "dir": Vector3.FORWARD, "kb": 3.0})
			say.call("看到 %s：队友=%s 在索敌分组里=%s 打他一下返回 %d（-1 = 打不到）" % [r.display_name, r.mate, r.is_in_group("air_foes"), res])
		if role == "host":
			var mid := Vector3.ZERO
			for id2: int in net.remotes.keys():
				mid += (net.remotes[id2] as Node3D).global_position
			mid /= float(net.remotes.size())
			var tv := mid - player.global_position
			cam.snap(atan2(-tv.x, -tv.z), -0.12, 9.0)
			await _wait(0.6)
			await _shot("net_host_view")
		# 2. 共享掉落：房主在队友脚边丢一件，队友走上去应该自动拾走，三边地上都没了
		await _wait(1.0)
		var bag0: int = rd.bag.size()
		if role == "host":
			var mp2: Vector3 = (net.remotes[ids["mate"]] as Node3D).global_position
			rd._drop_item(mp2 + Vector3(0.0, 0.3, 0.0), preload("res://scripts/raid_data.gd").make_gear(2, RandomNumberGenerator.new()), 0.3)
		await _wait(0.6)
		var drops_mid: int = rd._drops.size()
		await _wait(2.0)
		say.call("共享掉落：丢下后我这边地上 %d 件 → 2 秒后 %d 件；我的背包 %d -> %d" % [drops_mid, rd._drops.size(), bag0, rd.bag.size()])
		# 4. 玩家之间的飞剑对波：敌人朝房主连发 → 房主收到预警 → 点「剑」接波 → 两边都进相持 → 房主连点获胜
		if role != "mate":
			rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED   # 这一步把自己名下的怪定住，免得被打断
			await _wait(1.0)
			player.force_ground()
			player.melee.hp = 100.0
			# 两人挪到远处单独对上（离别的怪和人远一点，索敌才会选中对方）
			var spot := Vector3(300.0, 0.0, 10.0 if role == "host" else -10.0)
			spot.y = level.ground(spot.x, spot.z) + 0.1
			player.global_position = spot
			await level.prewarm(4.0)
			await _wait(0.4)
			player.take_air()
			await _wait(1.2)
			player.mp = player.mp_max()
			var other: Node3D = net.remotes[ids["foe" if role == "host" else "host"]]
			var air := player.air
			air.target = other
			if role == "foe":
				await _wait(3.0)      # 等房主那边也升空站好
				Input.action_press("air_shot")
				await _wait_until(func() -> bool: return player.caster.channeling, 4.0)
				await _wait(0.4)
				var tg2: Variant = player.caster.aim_target()
				say.call("我在连发飞剑=%s（空战=%s），瞄着 %s" % [player.caster.channeling, player.st == Player.St.AIR,
						str(tg2.get("display_name")) if tg2 != null else "无"])
				await _wait_until(func() -> bool: return air.in_clash(), 5.0)
				say.call("被房主接波后我也进了对波=%s 我做主=%s" % [air.in_clash(), air._clash_auth])
				var hp1: float = player.melee.hp
				await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
				Input.action_release("air_shot")
				await _wait(0.3)
				say.call("对波结束：我的状态 %s 气血 %d -> %d" % [air.state_name(), int(hp1), int(player.melee.hp)])
			else:
				var warned: bool = await _wait_until(func() -> bool: return air.warn_k() > 0.0, 9.0)
				say.call("收到对波预警=%s（我在空战=%s）对方在连发=%s 飞剑画面已收到 %d 柄" % [warned, player.st == Player.St.AIR, other.is_volleying(),
						int(net.stat["proj"])])
				air.demo_mash = 7.0
				air.press_shot()
				await _wait(0.6)
				say.call("接波后进了对波=%s 我做主=%s 交汇点 %.2f" % [air.in_clash(), air._clash_auth, air.clash_u()])
				cam.snap(PI * 0.5, -0.05, 14.0)
				await _wait(0.5)
				await _shot("net_host_clash")
				await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
				air.demo_mash = 0.0
				say.call("对波结束：我的状态 %s" % air.state_name())
		else:
			await _wait(20.0)      # 队友这段不出手，等房主和对手打完对波（2026-12-10 原来在这里渡一场雷劫给另外两人旁观，渡劫删了）
		await _wait(2.0)
	hp_min = minf(hp_min, player.melee.hp)
	seen_mobs = maxi(seen_mobs, rd._puppets.size())
	say.call("结束：房间 %d 人 本队 %d 人 眼前别人的怪 %d 只 自己名下 %d 只；收到别人的飞剑画面 %d 柄、打击特效 %d 次、被别人的怪打中 %d 次" % [net.players.size(),
			net.team_count(), seen_mobs, rd._mobs.size(), int(net.stat["proj"]), int(net.stat["fx"]), int(net.stat["mobhit"])])
	var f := FileAccess.open("res://_shots/net_%s.txt" % role, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(out))
		f.close()
	# 2026-11-20：房主走真实的关窗口流程（net.gd 先发关房通知再退）——还在禁地里的人应当照撤离成功结算（raid_manager.room_collapsed）
	if role == "host":
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		await _wait(3.0)
	get_tree().quit()


# ---------- 触屏自检 ----------


func _tt_touch(idx: int, vp_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = get_viewport().get_final_transform() * vp_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _tt_drag(idx: int, vp_pos: Vector2, bogus_rel := Vector2.ZERO) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = get_viewport().get_final_transform() * vp_pos
	ev.relative = bogus_rel      # 故意给一个串了的 relative（网页版多指时引擎就会给错），看镜头会不会被带跑
	Input.parse_input_event(ev)


## `-- --duel-shot --touch-test --touch`：多点触控的逻辑自检（合成触摸事件，不需要真手机）。逐项打印 通过 / 不通过：
## 摇杆 + 镜头同时动、第一根手指不再等于按住「攻击」、暂停期间抬手不卡摇杆、丢了抬起事件后再按一次能接管、同序号重复按下、按钮照常。
func _run_touch_test() -> void:
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	var vs := get_viewport().get_visible_rect().size
	var stick0 := Vector2(vs.x * 0.16, vs.y * 0.72)
	var look0 := Vector2(vs.x * 0.7, vs.y * 0.4)
	var ok_n := 0
	var all_n := 0
	var check := func(name: String, ok: bool, detail: String) -> void:
		print("[touch] %s %s｜%s" % ["通过" if ok else "不通过", name, detail])
	var two := func() -> void:
		await get_tree().process_frame
		await get_tree().process_frame
	# 1 摇杆按下推到右边
	_tt_touch(0, stick0, true)
	await two.call()
	_tt_drag(0, stick0 + Vector2(90.0, 0.0))
	await two.call()
	var r1 := Input.get_action_strength("move_right")
	check.call("摇杆推右", r1 > 0.6, "向右力度 %.2f" % r1)
	# 2 第一根手指（会被系统当成鼠标左键）不等于按住攻击
	check.call("推着摇杆不算按住攻击", not Input.is_action_pressed("attack"), "攻击按住=%s" % Input.is_action_pressed("attack"))
	# 3 另一根手指转镜头，两根交替动；引擎给的 relative 故意是错的
	var yaw0 := cam.yaw
	_tt_touch(1, look0, true)
	await two.call()
	var moved := 0.0
	for i in 10:
		_tt_drag(1, look0 + Vector2(12.0 * float(i + 1), 0.0), Vector2(-500.0, 300.0))
		_tt_drag(0, stick0 + Vector2(90.0, 6.0 * float(i % 3)), Vector2(400.0, 0.0))
		await get_tree().process_frame
		moved += 12.0
	await two.call()
	var want := -moved * 0.0052
	var got := angle_difference(yaw0, cam.yaw)
	var r3 := Input.get_action_strength("move_right")
	check.call("推摇杆的同时转镜头", absf(got - want) < 0.03 and r3 > 0.6, "镜头转了 %.3f（应为 %.3f）向右力度 %.2f" % [got, want, r3])
	# 4 镜头那根抬起，摇杆不受影响；摇杆抬起后归零
	_tt_touch(1, look0, false)
	await two.call()
	var r4 := Input.get_action_strength("move_right")
	_tt_touch(0, stick0, false)
	await two.call()
	check.call("各抬各的", r4 > 0.6 and Input.get_action_strength("move_right") < 0.01 and not touch._stick_on, "抬镜头后向右 %.2f，抬摇杆后向右 %.2f" % [r4,
			Input.get_action_strength("move_right")])
	# 5 推着摇杆时游戏暂停（原来是走进择境门弹出菜单；现在开洞府 / 背包这类页也会暂停），暂停期间抬手
	_tt_touch(0, stick0, true)
	await two.call()
	_tt_drag(0, stick0 + Vector2(0.0, -90.0))
	await two.call()
	var f5 := Input.get_action_strength("move_forward")
	get_tree().paused = true
	await two.call()
	_tt_touch(0, stick0, false)
	await two.call()
	get_tree().paused = false
	await two.call()
	check.call("暂停期间抬手不卡摇杆", f5 > 0.6 and Input.get_action_strength("move_forward") < 0.01 and not touch._stick_on, "暂停前向前 %.2f，恢复后向前 %.2f 摇杆占用=%s" % [f5,
			Input.get_action_strength("move_forward"), touch._stick_on])
	# 6 抬起事件丢了：摇杆还占着；再按一根手指（不同序号）接管，抬起后归零
	_tt_touch(3, stick0, true)
	await two.call()
	_tt_drag(3, stick0 + Vector2(-90.0, 0.0))
	await two.call()
	var l6 := Input.get_action_strength("move_left")
	_tt_touch(7, stick0 + Vector2(20.0, 10.0), true)      # 3 号的抬起没来
	await two.call()
	var l6b := Input.get_action_strength("move_left")
	_tt_drag(7, stick0 + Vector2(110.0, 10.0))
	await two.call()
	var r6 := Input.get_action_strength("move_right")
	_tt_touch(7, stick0, false)
	await two.call()
	check.call("丢了抬起事件后再按能接管", l6 > 0.6 and l6b < 0.01 and r6 > 0.6 and Input.get_action_strength("move_right") < 0.01 and not touch._stick_on,
			"旧触点向左 %.2f → 接管后 %.2f → 新触点向右 %.2f → 抬起后 %.2f" % [l6, l6b, r6, Input.get_action_strength("move_right")])
	# 7 负的触点序号（苹果手机浏览器）照常能用
	_tt_touch(-1884, stick0, true)
	await two.call()
	_tt_drag(-1884, stick0 + Vector2(90.0, 0.0))
	_tt_touch(-77, look0, true)
	await two.call()
	var yaw7 := cam.yaw
	_tt_drag(-77, look0 + Vector2(60.0, 0.0))
	await two.call()
	var r7 := Input.get_action_strength("move_right")
	var d7 := angle_difference(yaw7, cam.yaw)
	_tt_touch(-1884, stick0, false)
	_tt_touch(-77, look0, false)
	await two.call()
	check.call("负的触点序号", r7 > 0.6 and absf(d7 + 60.0 * 0.0052) < 0.03 and not touch._busy(), "向右 %.2f 镜头 %.3f 全部松开=%s" % [r7, d7, not touch._busy()])
	# 8 按钮：推着摇杆点「攻」，按住期间算按住，抬起就松
	var atk := Vector2(vs.x - 165.0, vs.y - 165.0)
	_tt_touch(0, stick0, true)
	_tt_touch(2, atk, true)
	await two.call()
	var a8 := Input.is_action_pressed("attack")
	_tt_touch(2, atk, false)
	await two.call()
	var a8b := Input.is_action_pressed("attack")
	_tt_touch(0, stick0, false)
	await two.call()
	check.call("按钮照常", a8 and not a8b, "按住=%s 抬起后=%s" % [a8, a8b])
	print("[touch] 自检结束")
	get_tree().quit()


# ---------- 搜打撤自检（-- --raid-shot） ----------
## 2026-12-10 木兰草原下线：原来那一整套木兰草原巡检（区域 / 小怪 / AI 布局 / 循环世界 / 光照 / 地貌 / 卡顿 / 帧耗时 / 走路 / 节奏…）跟着删了。
## 还在的：`--raid-econ`（raid_selftest.gd：坊市 / 储物 / 洞府 / 老存档结转，主城里跑，不进图）；
## `--raid-realm`（灌修为 → 自动升进下一境界）、`--raid-yuanying [--yy-auto]`（结婴过场）改进涩谷跑
func _run_raid_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await _wait(1.0)
	player.set_realm(4, false)
	var ua := OS.get_cmdline_user_args()
	if ua.has("--raid-econ"):
		await (load("res://scripts/raid_selftest.gd") as GDScript).call("run", self)      # PF-88：原 preload，自检脚本用 load()
		get_tree().quit()
		return
	if not (ua.has("--raid-realm") or ua.has("--raid-yuanying")):
		print("[raid] 木兰草原的 --raid-shot 巡检 2026-12-10 跟着关卡删了；还在的：--raid-econ / --raid-realm / --raid-yuanying [--yy-auto]、--world-test（常驻世界）")
		get_tree().quit()
		return
	await _enter_level("city")
	if level == null or level.get("raid") == null:
		print("[raid] 没进去涩谷（或没有搜打撤管理器）")
		get_tree().quit()
		return
	var rd = level.raid
	await _wait(1.0)
	_raid_immortal()
	if ua.has("--raid-yuanying"):
		rd._mob_root.process_mode = Node.PROCESS_MODE_DISABLED
		await _wait(1.0)
		if ua.has("--yy-auto"):
			# 真实流程（2026-12-10 不再渡劫）：结丹最后一级灌满修为 → 自动突破到元婴 → 结婴过场（怪定住、界面藏起）→ 解冻怪物、交还界面和操作
			player.set_realm(2, false)
			preload("res://scripts/raid_profile.gd").data()["realm"] = 2
			preload("res://scripts/raid_profile.gd").set_cult(int(preload("res://scripts/progression.gd").top_lv(2)), 0.0)
			rd._sync_cult()
			rd._mob_root.process_mode = Node.PROCESS_MODE_INHERIT
			await _wait(0.5)
			rd.add_exp(float(preload("res://scripts/progression.gd").xp_need(rd.lv)) + 1.0)
			await _run_yuanying_demo("raid_a_", true)
			await _wait(0.5)
			print("[yy] 自动突破 + 过场之后：演出定住已解=%s 怪物恢复=%s 界面恢复=%s 境界 %s Lv.%d 存档境界 %d" % [not rd._cine_hold,
					rd._mob_root.process_mode == Node.PROCESS_MODE_INHERIT, rd.hud.visible, player.realm["name"], rd.lv,
					preload("res://scripts/raid_profile.gd").realm()])
			get_tree().quit()
			return
		await _run_yuanying_demo("raid_")
		return
	# --raid-realm（2026-12-10 不再渡劫）：灌修为到这一境界顶、再多一截 → 自动升进下一境界（存档、主角境界、等级、气血都跟上），多出来的按 carry_k 带过去
	await _wait(3.0)
	var prog_t: GDScript = preload("res://scripts/progression.gd")
	var r_a: int = player.realm_idx
	preload("res://scripts/raid_profile.gd").data()["realm"] = r_a
	rd._sync_cult()
	var lv_a: int = rd.lv
	var fill := -float(rd.xp)
	for l in range(int(rd.lv), int(prog_t.top_lv(r_a)) + 1):
		fill += float(prog_t.xp_need(l))
	player.melee.hp = player.melee.HP_MAX * 0.4
	rd.add_exp(maxf(fill, 0.0) + 40.0)
	var queued: bool = rd._realm_up >= 0
	await _wait(0.5)
	await _shot("raid_60_realm_up")
	print("[raid] 灌修为：Lv.%d -> Lv.%d（应为 %d）存档境界 %d -> %d 主角境界 %s 排上了换境界=%s 本级修为 %.1f（应约 %.1f）气血 %d / %d" % [lv_a, rd.lv,
			int(prog_t.top_lv(r_a)) + 1, r_a, preload("res://scripts/raid_profile.gd").realm(), player.realm["name"], queued, float(rd.xp),
			40.0 * float(prog_t.carry_k(r_a)), int(player.melee.hp), int(player.melee.HP_MAX)])
	await _wait(2.5)
	await _shot("raid_61_realm_after")
	print("[raid] 突破后：怪物在动=%s 界面在=%s 演出定住=%s 杀 1 级小怪的心得 %.1f（本局上限 %.0f，天道压制 %d 档）" % [
			rd._mob_root.process_mode == Node.PROCESS_MODE_INHERIT, rd.hud.visible, rd._cine_hold, rd.kill_exp(1, 1.0, rd.here_ri),
			rd.insight_cap(), rd.sup_gap])
	get_tree().quit()


## `-- --duel-shot --spark [--touch]`：高速格斗这一层（air_moves.gd 的招式表和攻防规则）的自检，逐项打印 [spark]、截图 duel_sp_*：
##   1 轻 → 轻 → 方向派生挑月 → 瞬身追击 → 空中连击三下 → 终结重击（连追三轮，最后一轮砸地）
##   2 护体：轻击被挡、削护体值 → 绕身击从背后打进去 → 蓄力重击破防 → 破防硬直里五连全中
##   3 御风突进（自由冲刺：往哪推往哪冲、不追人）、途中按攻击冲过去打（专门的自检见 --spark-feat --dash-pvp）
##   4 瞬身：按早了不算、窗口里按 = 闪到背后 → 瞬身反击；对手背后贴着墙时落点换到侧面（合法性检查）
##   5 主角护体吃蓄力重击被破防；挨打硬直中挣脱；对手挣脱 / 受身 / 浮空第四下自动脱身
##   6 一个按规则出手的「假玩家」和真人陪练对打 40 秒：双方用过的招、打出的伤害、最长连续被控时间
func _run_spark_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	player.set_realm(2, false)    # 结丹：没有高境界的瞬步 / 分身花样，看得清基础招式
	_home()
	await _wait(0.2)
	player.take_air()
	await _wait(0.8)
	var sb_home := Vector3(-9.0, 18.0, -13.0)
	sandbag.hp_max = 99999.0
	if OS.get_cmdline_user_args().has("--spark-dead"):
		await _spark_dead()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-clash"):
		await _spark_clash()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-moves"):
		await _spark_moves()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-aura"):
		await _spark_aura()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-otg"):
		await _spark_otg()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-perf"):
		await _spark_perf()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-tiers"):
		await _spark_tiers()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-cam"):
		# 打斗镜头 / 护体受击的新旧对照（换位按住、平稳回正、护体滑退），流程和指标在 fight_cam_selftest.gd
		await (load("res://scripts/fight_cam_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--pve-hit"):
		# 2026-11-30 打野怪的受击反馈 / 伤害飘字分档 / 死亡收尾，流程和指标在 pve_hit_selftest.gd
		await (load("res://scripts/pve_hit_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--glitch-death"):
		# 2026-12-15 死亡「彩色闪烁 + 电子分解」拍替身那条（空战木人 / 主角陨落），流程在 _tasks/glitch_death/selftest.gd
		await (load("res://_tasks/glitch_death/selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-clip"):
		# 近战穿模（打怪 / 打首领时主角的身体陷进怪模型多深），流程和指标在 melee_clip_selftest.gd
		await (load("res://scripts/melee_clip_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--flair-tier"):
		# 2026-12-07 镇岳花样档按境界走（炼虚缩地 / 绕背瞬步 / 分身 / 乱舞），流程和指标在 flair_tier_selftest.gd
		await (load("res://scripts/flair_tier_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-feat"):
		# 远处长按蓄力飞过去 / 对拳空间裂缝 / 飞剑打走 / 对波中途别的操作的镜头，流程和指标在 fight_feat_selftest.gd
		await (load("res://scripts/fight_feat_selftest.gd") as GDScript).call("run", self)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-idle"):
		await _spark_idle(foe, 20.0, 9.0)
		await _spark_idle(rival, 28.0, 9.0)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-home"):
		await _spark_homing(sb_home)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--spark-ai"):
		# 只跑对打（调 AI 用）
		await _spark_duel(rival, 40.0, "16_duel")
		await _wait(1.0)
		await _spark_duel(foe, 25.0, "17_duel_easy")
		get_tree().quit()
		return

	# ---- 1. 轻 → 轻 → 挑月 → 瞬身追击 → 空中连击 → 终结重击 ----
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 5.0, 6.5)
	await _wait(0.4)
	var hp0: float = sandbag.hp
	for i in 2:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.03)
	Input.action_press("move_forward")
	air.press_attack()
	var lift: bool = await _wait_until(func() -> bool: return air.move_id == "d_up" and air._hit_done, 2.0)
	Input.action_release("move_forward")
	await _wait(0.04)
	await _shot(DUEL + "sp_01_lift")
	print("[spark] 轻 → 轻 → 前 + 攻：出招「%s」命中=%s 木人被打飞=%s 速度 %s" % [air.state_name(), lift, sandbag.is_launched(), sandbag.velocity()])
	for rnd in 3:
		var mp0 := player.mp
		var d0 := player.center().distance_to(sandbag.center())
		air.press_attack()      # 瞬身追击：截停
		var j1: bool = await _wait_until(func() -> bool: return air.move_id == "j1" and air._hit_done, 1.5)
		j1 = j1 and not air._whiff
		var jug: bool = sandbag.is_juggled()
		if rnd == 0:
			await _shot(DUEL + "sp_02_chase")
		await _wait(0.03)
		air.press_attack()
		var j2: bool = await _wait_until(func() -> bool: return air.move_id == "j2" and air._hit_done, 1.5)
		j2 = j2 and not air._whiff
		await _wait(0.03)
		air.press_attack()
		var j3: bool = await _wait_until(func() -> bool: return air.move_id == "j3" and air._hit_done, 1.5)
		j3 = j3 and not air._whiff
		if rnd == 0:
			await _shot(DUEL + "sp_03_juggle")
		await _wait(0.03)
		air.press_attack()      # 终结重击
		var fin: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 1.5)
		fin = fin and not air._whiff
		await _wait(0.03)
		if rnd == 0:
			await _shot(DUEL + "sp_04_finisher")
		print("[spark] 追击 %d：追身前相距 %.1fm，截停=%s 浮空=%s 空中连击 %s/%s 终结「%s」命中=%s 又打飞=%s 灵力 %d -> %d 追击计次 %d 连段伤害倍率 %.2f" % [
				rnd + 1, d0, j1, jug, j2, j3, air.state_name(), fin, sandbag.is_launched() and not sandbag.is_juggled(), int(mp0), int(player.mp),
				air._chase_n, AirMoves.dmg_scale(air._string_n)])
		await _wait(0.1)
	var crashed: bool = await _wait_until(func() -> bool: return sandbag.state == AirFoe.S.DOWN, 3.0)
	await _wait(0.05)
	await _shot(DUEL + "sp_05_crash")
	print("[spark] 三轮追击后：砸地=%s 还能再追=%s 拳脚命中 %d 下 连击数 %d 总伤害 %d" % [crashed, air.chase_ready(), air._string_n, air.combo, int(hp0 - sandbag.hp)])
	await _wait(2.6)

	# ---- 2. 护体 / 绕身击 / 破防 ----
	foe.hp_max = 99999.0
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	_spark_setup(foe, 5.0, 6.5)
	await _wait(0.6)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	var fhp: float = foe.hp
	for i in 2:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.03)
	print("[spark] 轻击两下打护体：对手掉血 %d（应为 0）护体值 %.1f / %.1f" % [int(fhp - foe.hp), foe.guard_hp, AirMoves.GUARD_MAX])
	Input.action_press("move_right")
	air.press_attack()
	var fl: bool = await _wait_until(func() -> bool: return air.move_id == "d_fl" and air._hit_done, 2.0)
	Input.action_release("move_right")
	var f_fwd := Basis(Vector3.UP, foe._facing) * Vector3.FORWARD
	var behind := f_fwd.dot((player.center() - foe.center()).normalized())
	await _wait(0.03)
	await _shot(DUEL + "sp_06_flank")
	print("[spark] 左右 + 攻：出招「%s」命中=%s 对手掉血 %d 状态 %s 主角在它身后=%s（朝向点积 %.2f）" % [air.state_name(), fl, int(fhp - foe.hp),
			foe.state_name(), behind < 0.0, behind])
	await _wait(1.6)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	_spark_setup(foe, 5.0, 6.5)
	await _wait(0.6)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	fhp = foe.hp
	air.demo_heavy("fwd", 0.5)
	var brk: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 2.5)
	await _wait(0.04)
	await _shot(DUEL + "sp_07_guard_break")
	print("[spark] 蓄力过半的重击打护体：命中=%s 对手状态 %s（应为破防、不被打飞=%s）掉血 %d 护体值 %.1f" % [brk, foe.state_name(), not foe.is_launched(),
			int(fhp - foe.hp), foe.guard_hp])
	await _wait(0.6)
	var landed := 0
	for i in 5:
		fhp = foe.hp
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		if foe.hp < fhp:
			landed += 1
		await _wait(0.03)
	print("[spark] 破防之后五连：命中 %d / 5 对手被打飞=%s" % [landed, foe.is_launched()])
	await _wait(2.5)

	# ---- 3. 御风突进（自由冲刺）/ 冲刺攻击 ----
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 40.0, 12.0)
	cam.snap(0.0, -0.06, 12.0)
	await _wait(0.4)
	var mp_d := player.mp
	var d_d := player.center().distance_to(sandbag.center())
	Input.action_press("move_right")
	air.demo_dash = true
	await _wait_until(func() -> bool: return _air_state() == AM.A.DASH, 1.0)
	await _wait(0.4)
	var v_dash := player.velocity
	await _shot(DUEL + "sp_08_dash")
	print("[spark] 御风突进（摇杆往右推）：速度 %.0f m/s，和镜头右方吻合 %.2f，离木人 %.1f → %.1fm，耗灵力 %d" % [v_dash.length(),
			v_dash.normalized().dot(cam.look_basis().x), d_d, player.center().distance_to(sandbag.center()), int(mp_d - player.mp)])
	air.demo_dash = false
	Input.action_release("move_right")
	await _wait(0.8)
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 40.0, 12.0)
	cam.snap(0.0, -0.06, 12.0)
	await _wait(0.3)
	hp0 = sandbag.hp
	air.demo_dash = true
	await _wait_until(func() -> bool: return _air_state() == AM.A.DASH, 1.0)
	await _wait(0.15)
	air.press_attack()
	air.demo_dash = false
	var dk: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.move_id == "dash" and air._hit_done, 2.5)
	await _wait(0.03)
	await _shot(DUEL + "sp_09_dash_attack")
	print("[spark] 突进途中按攻击：冲刺攻击「%s」命中=%s 木人掉血 %d" % [air.state_name(), dk, int(hp0 - sandbag.hp)])
	await _wait(1.2)

	await _spark_homing(sb_home)

	# ---- 4. 瞬身 / 瞬身反击 / 落点合法性 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait(0.08)
	var tth := foe.time_to_hit()
	var early: bool = air.try_vanish_press()
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	var cue: bool = air.vanish_cue()
	var mp_v := player.mp
	var van: bool = air.try_vanish_press()
	var f_fwd2 := Basis(Vector3.UP, foe._facing) * Vector3.FORWARD
	var behind2 := f_fwd2.dot((player.center() - foe.center()).normalized())
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_10_vanish")
	print("[spark] 瞬身：离判定 %.2fs 时按 = %s（应为 false）；窗口里（提示=%s）按 = %s，闪到背后=%s 对手状态 %s 灵力 %d -> %d 可反击=%s 下一次窗口 %.3fs" % [tth, early,
			cue, van, behind2 < 0.0, foe.state_name(), int(mp_v), int(player.mp), air.counter_ready(), AirMoves.vanish_window(air._vanish_count())])
	air.press_attack()
	var ctr: bool = await _wait_until(func() -> bool: return air.move_id == "ctr" and air._hit_done, 2.0)
	await _shot(DUEL + "sp_11_counter")
	print("[spark] 瞬身反击：命中=%s 对手被打飞=%s" % [ctr, foe.is_launched()])
	await _wait(2.2)
	# 对手背后紧贴一堵墙：瞬身的落点不能在墙里 / 墙后
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(8.0, 8.0, 1.0)
	wcs.shape = wbox
	wall.add_child(wcs)
	var wmi := MeshInstance3D.new()
	var wmesh := BoxMesh.new()
	wmesh.size = wbox.size
	wmi.mesh = wmesh
	wall.add_child(wmi)
	_hall_root.add_child(wall)
	wall.global_position = foe.center() + Vector3(0.0, 0.0, -1.3)
	await _wait(0.6)
	var want_spot := foe.center() + Vector3(0.0, -1.05, -1.7)
	var legal_raw: bool = air._legal(want_spot, foe.center())
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	var van2: bool = air.try_vanish_press()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_12_vanish_wall")
	var pz := player.global_position.z - foe.global_position.z
	print("[spark] 对手背后贴墙：背后那个落点合法=%s（应为 false）；瞬身=%s 实际落点相对对手 (%.1f, %.1f, %.1f) 没进墙=%s" % [legal_raw, van2,
			player.global_position.x - foe.global_position.x, player.global_position.y - foe.global_position.y, pz, pz > -0.8 + 0.3])
	var low: Vector3 = air.safe_spot(Vector3(30.0, 0.6, 30.0), Vector3(30.0, -3.0, 32.0))
	var edge: Vector3 = air.safe_spot(Vector3(player.bound - 0.5, 12.0, 0.0), Vector3(player.bound + 2.0, 11.0, 0.0))
	print("[spark] 落点在地面以下 → 改到 y=%.2f（≥ 0.7）；落点出界 → 改到 x=%.1f（界 %.0f）" % [low.y, edge.x, player.bound])
	wall.queue_free()
	await _wait(1.5)

	# ---- 5. 被破防 / 挣脱 / 对手的挣脱与受身 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(true)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.45, 2.5)
	air.press_guard()       # 离判定还有 0.45 秒：不在瞬身窗口里，只是普通护体
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.5)
	await _wait(0.04)
	await _shot(DUEL + "sp_13_player_crush")
	print("[spark] 护体硬接红光重击：主角状态「%s」气血 %d" % [air.state_name(), int(player.melee.hp)])
	air.release_guard()
	await _wait(1.6)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 6.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return _air_state() == AM.A.HURT, 2.5)
	var b0 := air.burst
	var can_b: bool = air.can_burst()
	air.press_guard()
	air.release_guard()
	await _wait(0.06)
	await _shot(DUEL + "sp_14_burst")
	print("[spark] 挨打硬直中按「御」：可挣脱=%s 罡气 %.1f -> %.1f 主角状态「%s」对手状态 %s 被震开到 %.1fm" % [can_b, b0, air.burst, air.state_name(),
			foe.state_name(), player.center().distance_to(foe.center())])
	await _wait(1.5)
	rival.hp_max = 99999.0
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._vanish_cd = 99.0
	rival._volley_cd = 99.0
	rival._shoot_cd = 99.0
	rival._dash_cd = 99.0
	await get_tree().process_frame      # 等它这一帧把水平定下来（那时会重掷挣脱的下数），再设成第 4 下挣脱
	rival._burst_at = 4
	rival.no_react = true   # 这几项是照剧本直接打它：让它不自己护体 / 瞬身，结果才是确定的（对打前再放开）
	_spark_setup(rival, 3.0, 6.0)
	await _wait(0.3)
	var rs: Array = []
	for i in 4:
		rs.append(rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false}))
		await _wait(0.1)
	var r_after: int = rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false})
	await _shot(DUEL + "sp_15_foe_burst")
	print("[spark] 对手连挨 4 下（设定第 4 下挣脱）：罡气 1 -> %.1f 主角状态「%s」随后再打返回 %d（-1 = 无敌中）" % [rival.burst, air.state_name(), r_after])
	await _wait(1.2)
	rival._cd = 99.0
	rival._burst_at = 99
	var t_l := Time.get_ticks_msec()
	rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.25, -1.0).normalized(), "kb": 40.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	await _wait_until(func() -> bool: return rival.state != AirFoe.S.BLOWN, 3.0)
	print("[spark] 对手被打飞后受身：%.2fs 后稳住（表 %.2fs × 水平系数），状态 %s" % [float(Time.get_ticks_msec() - t_l) * 0.001, AirMoves.tech_time(1), rival.state_name()])
	await _wait(1.5)
	rival._cd = 99.0
	rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.25, -1.0).normalized(), "kb": 30.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	await _wait(0.15)
	var js: Array = []
	for i in 4:
		rival.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 2.0, "stun": 0.6, "launch": "", "heavy": false})
		js.append(rival.state_name())
		await _wait(0.12)
	print("[spark] 对手浮空连挨 4 下：状态依次 %s（第 4 下应脱身）" % " → ".join(js))
	await _wait(1.5)

	# ---- 6. 假玩家分别和真人陪练、魔修对打 ----
	rival.no_react = false
	await _spark_duel(rival, 40.0, "16_duel")
	await _wait(1.0)
	foe.hp_max = 900.0
	await _spark_duel(foe, 25.0, "17_duel_easy")
	await _wait(0.5)
	get_tree().quit()


## `-- --duel-shot --zone [--touch]`：斗法台（spar_zone.gd）自检，打印 [zone]、截图 duel_zone_*：
##   从出生点望过去 → 走到台前（石碑、界线、石柱、悬着的陪练）→ 走到石碑前换档 → 腾空靠近开打（假玩家打 12 秒）
##   → 打赢升档 → 在台上陨落：送回出生点，陪练收手回满
func _run_zone_demo() -> void:
	var air := player.air
	var z := spar
	var c := SparZone.CENTER
	var d := SparZone.way()
	var yaw := atan2(-d.x, -d.z)
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	player.set_realm(2, false)
	# 1. 从出生点望过去
	_home()
	player.face_now(yaw)
	cam.snap(yaw, -0.02, 6.5)
	await _wait(0.6)
	await _shot(DUEL + "zone_01_from_spawn")
	print("[zone] 斗法台中心 %s 半径 %.0f，离出生点 %.0fm；陪练「%s」水平 %.2f 气血 %d 在 %s 状态 %s" % [c, SparZone.R, c.length(),
			z.partner.display_name, z.partner.skill, int(z.partner.hp_max), z.partner.global_position.snapped(Vector3.ONE * 0.1), z.partner.state_name()])
	# 2. 台前
	player.global_position = SparZone.entrance(24.0) + Vector3(0.0, 0.1, 0.0)
	cam.snap(yaw, -0.1, 10.0)
	await _wait(0.6)
	await _shot(DUEL + "zone_02_entrance")
	# 3. 走到石碑前换档
	var seen: Array = []
	for i: int in [2, 1]:
		player.global_position = z.stele_pos(i) - d * 1.6 + Vector3(0.0, 0.1, 0.0)
		await _wait(0.5)
		seen.append("%s（水平 %.2f 气血 %d）" % [z.partner.display_name, z.partner.skill, int(z.partner.hp_max)])
	cam.snap(yaw, -0.12, 7.0)
	await _wait(0.3)
	await _shot(DUEL + "zone_03_tier")
	print("[zone] 走到「高手」「进阶」碑前：%s；当前档 %d" % [" → ".join(seen), z.tier])
	# 4. 腾空靠近：陪练应当自己迎上来
	player.global_position = c + Vector3(0.0, 0.1, 26.0)
	await _wait(0.2)
	var idle_before: String = z.partner.state_name()
	player.take_air()
	await _wait(0.9)
	player.global_position = c + Vector3(0.0, SparZone.HOVER, 20.0)
	player.velocity = Vector3.ZERO
	var woke: bool = await _wait_until(func() -> bool: return z.partner.state != AirFoe.S.IDLE, 3.0)
	print("[zone] 人在地面时陪练「%s」；腾空到 20 米内它迎上来=%s" % [idle_before, woke])
	await _spark_duel(z.partner, 12.0, "zone_04_fight", false)
	z.partner.ai_enabled = true
	# 5. 打赢升档
	var t_was: int = z.tier
	z.partner.hp = 1.0
	z.partner.air_hit(player, {"dmg": 50.0, "dir": Vector3(0.0, 0.0, -1.0), "kb": 3.0, "stun": 0.5, "launch": "", "heavy": false, "burst": true})
	await _wait(0.3)
	var dead_now: bool = not z.partner.is_alive()
	await _wait_until(func() -> bool: return z.partner.is_alive(), 9.0)
	await _wait(0.4)
	await _shot(DUEL + "zone_05_next_tier")
	print("[zone] 打赢：陪练溃散=%s 胜场 %d 档位 %d -> %d，重新凝聚出来的是「%s」气血 %d/%d 离台心 %.1fm" % [dead_now, z.wins, t_was, z.tier,
			z.partner.display_name, int(z.partner.hp), int(z.partner.hp_max), z.partner.global_position.distance_to(c + Vector3(0.0, SparZone.HOVER, 0.0))])
	# 6. 在台上陨落：送回出生点，陪练收手回满
	if player.st != Player.St.AIR:
		player.take_air()
		await _wait(0.9)
	player.global_position = c + Vector3(0.0, SparZone.HOVER, 6.0)
	z.partner.hp = z.partner.hp_max * 0.5
	player.melee.hp = 3.0
	air._iframe = 0.0
	var r: int = air.receive_attack(z.partner, {"dmg": 10.0, "dir": Vector3(0.0, 0.0, 1.0), "heavy": true, "kb": 26.0, "contact": player.center()})
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "zone_06_dead")
	var st_dead: String = air.state_name()
	var back: bool = await _wait_until(func() -> bool: return not player.dead and player.st == Player.St.GROUND, 8.0)
	await _wait(1.2)
	await _shot(DUEL + "zone_07_respawn")
	print("[zone] 在台上陨落：返回 %d 状态「%s」；回到出生点=%s 位置 %s 气血 %d；陪练气血 %d/%d 状态 %s" % [r, st_dead, back,
			player.global_position.snapped(Vector3.ONE * 0.1), int(player.melee.hp), int(z.partner.hp), int(z.partner.hp_max), z.partner.state_name()])
	get_tree().quit()


## 各境界战斗表现的逐阶段核对（`-- --duel-shot --spark --spark-tiers [--touch]`，配 `--rendering-method gl_compatibility` 看手机档），打印 [tier]：
##   地面（炼气 / 筑基 / 结丹）：对刀客出一记轻斩、一记重劈 —— 顿帧、镜头震动、新增特效节点
##   空战（结丹 ~ 大乘）：一记冲拳、一记蓄满的崩拳 —— 对手被打出去的速度和距离、顿帧、镜头震动、空间扭曲、特效节点；
##   　　　　　　　　　　一场对波 —— 主角 / 对手每秒出多少柄剑、同时在飞的剑数峰值、剑的大小、交汇光核的大小
## 截图 duel_tr_<境界>_hit（崩拳命中）/ _clash（对波中段），另拼两张总览 duel_tr_sheet_hit / _clash
func _spark_tiers() -> void:
	var air := player.air
	cam.lock_turn = true
	foe.hp_max = 9.0e6
	foe.ai_enabled = false
	foe.no_react = true
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(70.0, 0.0, 70.0))
	Sfx.play("ascend", -80.0)
	print("[tier] 渲染器 %s 手机画质档=%s" % [RenderingServer.get_current_rendering_method(), _mobile])
	# `--tiers=2,7`：只跑这几个境界的空战部分（查问题时省时间）
	var only: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tiers="):
			for part: String in a.get_slice("=", 1).split(","):
				only.append(int(part))
	# ---- 地面：炼气 / 筑基 / 结丹 ----
	if duelist != null and only.is_empty():
		duelist.ai_enabled = false
		duelist.block_chance = 0.0
		for ri: int in [0, 1, 2]:
			player.set_realm(ri, false)
			player.force_ground()
			player._ascend = -1.0
			await _wait(0.3)
			var line := "[tier] 地面 %s：" % str(player.realm["name"])
			for st: int in [0, 2]:
				duelist.demo_reset()
				player.global_position = duelist.global_position + Vector3(0.0, 0.0, 1.9)
				player.velocity = Vector3.ZERO
				player.face_now(0.0)
				cam.snap(0.5, CameraRig.PITCH_DEFAULT, 6.0)
				await _wait(0.5)
				var hp0: float = duelist.hp
				var gm: Dictionary = await _tier_measure(duelist, func() -> void: player.melee._start_attack(st), 0.7)
				line += "%s 伤害 %d 顿帧 %.3fs 震动 %.2f 特效节点 %d；" % ["轻斩" if st == 0 else "重劈", int(hp0 - duelist.hp), float(gm["stop"]), float(gm["trauma"]), int(gm["vfx"])]
				await _wait(0.6)
			print(line)
	# ---- 空战：结丹 ~ 大乘 ----
	_home()
	await _wait(0.3)
	for ri in range(2, Realm.count()):
		if not only.is_empty() and not only.has(ri):
			continue
		player.set_realm(ri, false)
		await _wait(0.3)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player._ascend = -1.0
		player.hero.set_glow(0.0, Color.WHITE)
		var nm := str(player.realm["name"])
		# 悬着不动的帧耗时（给后面对波的帧耗时当参照）
		var hs: Array = await _frame_stats(60)
		print("[tier] 悬停 %s：平均帧耗时 %.1fms 最长 %.1fms" % [nm, float(hs[0]), float(hs[1])])
		# 冲拳
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.2))
		_spark_setup(foe, 2.2, 7.0)
		foe.hp = foe.hp_max
		await _wait(0.5)
		var hp1: float = foe.hp
		var lm: Dictionary = await _tier_measure(foe, func() -> void: air._start_move("l1"), 0.6)
		var l_dmg := hp1 - foe.hp
		await _wait(0.8)
		# 蓄满的崩拳
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.2))
		_spark_setup(foe, 2.2, 7.5)
		foe.hp = foe.hp_max
		await _wait(0.5)
		hp1 = foe.hp
		var shot_done := [false]
		var shoot := func() -> void:
			if not shot_done[0] and air._hit_done and air.state == Player.AirMelee.A.SMASH:
				shot_done[0] = true
		get_tree().process_frame.connect(shoot)
		var hm: Dictionary = await _tier_measure(foe, func() -> void: air._start_smash("fwd", 1.0, false), 0.16)
		await _shot(DUEL + "tr_%d_%s_hit" % [ri, nm])
		var hm2: Dictionary = await _tier_measure(foe, func() -> void: pass, 1.0)
		get_tree().process_frame.disconnect(shoot)
		var h_dmg := hp1 - foe.hp
		print("[tier] 空战 %s：冲拳 伤害 %d 击退 %.1f m/s 顿帧 %.3fs 震动 %.2f 特效节点 %d ｜ 崩拳 伤害 %d 击飞 %.0f m/s 一秒飞出 %.0fm 顿帧 %.3fs 震动 %.2f 扭曲 %.3f 特效节点 %d" % [nm,
				int(l_dmg), float(lm["spd"]), float(lm["stop"]), float(lm["trauma"]), int(lm["vfx"]),
				int(h_dmg), maxf(float(hm["spd"]), float(hm2["spd"])), maxf(float(hm["far"]), float(hm2["far"])), maxf(float(hm["stop"]), float(hm2["stop"])),
				maxf(float(hm["trauma"]), float(hm2["trauma"])), maxf(float(hm["warp"]), float(hm2["warp"])), int(hm["vfx"]) + int(hm2["vfx"])])
		await _wait(1.6)
		# 对波
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -18.0))
		_spark_setup(foe, 18.0, 9.0)
		foe.hp = foe.hp_max
		foe.mp = 100.0
		await _wait(0.5)
		foe._start_volley(0.3)
		await _wait_until(func() -> bool: return air.warn_k() > 0.0, 2.0)
		air.press_shot()
		var in_c: bool = await _wait_until(func() -> bool: return air.in_clash(), 1.5)
		air.demo_mash = 5.0
		await _wait(0.9)        # 过了开场拉开距离那一段
		var n0: int = player.caster._emit_n
		var f0: int = foe._volley_n
		var peak := 0
		var size_max := 0.0
		var core := 0.0
		var t := 0.0
		var shot := false
		var frames := 0
		var u0 := Time.get_ticks_usec()
		var shot_us := 0
		while t < 1.6 and air.in_clash():
			await get_tree().process_frame
			t += get_process_delta_time()
			frames += 1
			var flying := 0
			for c: Node in Vfx.root.get_children():
				if c.get("ghost") == true:
					flying += 1
					size_max = maxf(size_max, float(c.get("size")))
			peak = maxi(peak, flying)
			if is_instance_valid(air._cfx) and air._cfx._core != null:
				core = maxf(core, air._cfx._core.global_basis.get_scale().x)
			if not shot and t >= 0.8:
				shot = true
				var su := Time.get_ticks_usec()
				await _shot(DUEL + "tr_%d_%s_clash" % [ri, nm])
				shot_us = Time.get_ticks_usec() - su
		var dur := maxf(t, 0.01)
		var ms := float(Time.get_ticks_usec() - u0 - shot_us) / 1000.0 / float(maxi(frames - 1, 1))
		print("[tier] 对波 %s：进入=%s 主角出剑 %.0f 柄/秒 对手出剑 %.0f 柄/秒 同时在飞的剑峰值 %d 剑的放大倍数 %.2f 交汇光核半径 %.2fm 扭曲 %.3f 平均帧耗时 %.1fms" % [nm, in_c,
				float(player.caster._emit_n - n0) / dur, float(foe._volley_n - f0) / dur, peak, size_max / Proj.SWORD_SCALE, core, Vfx.warp_k, ms])
		air.demo_mash = 12.0
		await _wait_until(func() -> bool: return not air.in_clash(), 9.0)
		air.demo_mash = 0.0
		await _wait(2.5)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
	print("[tier] 完")


# ---------- 高速格斗各表现的帧耗时探针（大厅里用；大世界那套见 _fp_*） ----------
var _pf_on := false


var _pf_last := 0


var _pf_ms: Array = []


var _pf_cpu := 0.0


var _pf_dc := 0.0


var _pf_dc_max := 0


var _pf_nodes := 0


var _pf_vfx := 0


var _pf_long: Array = []


var _pf_prev: Array = []


var _pf_added: Array = []      # 这一帧和上一帧新进场景树的节点（长帧时打印：看是哪个特效头一次上场）


var _pf_added_prev: Array = []


func _pf_node_added(n: Node) -> void:
	if _pf_on and _pf_added.size() < 10:
		var sc: Variant = n.get_script()
		var nm: String = (sc as Script).resource_path.get_file().get_basename() if sc != null else n.get_class()
		if not _pf_added.has(nm):
			_pf_added.append(nm)


func _pf_tick() -> void:
	var now := Time.get_ticks_usec()
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var vfx_n := Vfx.root.get_child_count()
	if _pf_last > 0:
		var ms := float(now - _pf_last) / 1000.0
		_pf_ms.append(ms)
		_pf_cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_pf_dc += float(dc)
		_pf_dc_max = maxi(_pf_dc_max, dc)
		_pf_nodes = maxi(_pf_nodes, nodes)
		_pf_vfx = maxi(_pf_vfx, vfx_n)
		if ms > 45.0 and _pf_long.size() < 8 and not _pf_prev.is_empty():
			_pf_long.append("%dms（特效节点%+d 节点%+d；新节点 %s）" % [int(ms), vfx_n - int(_pf_prev[0]), nodes - int(_pf_prev[1]),
					",".join(_pf_added_prev + _pf_added)])
	_pf_added_prev = _pf_added
	_pf_added = []
	_pf_prev = [vfx_n, nodes]
	_pf_last = now


func _pf_begin() -> void:
	_pf_ms = []
	_pf_cpu = 0.0
	_pf_dc = 0.0
	_pf_dc_max = 0
	_pf_nodes = 0
	_pf_vfx = 0
	_pf_long = []
	_pf_prev = []
	_pf_added = []
	_pf_added_prev = []
	_pf_last = 0
	_pf_on = true
	if not get_tree().node_added.is_connected(_pf_node_added):
		get_tree().node_added.connect(_pf_node_added)


## 结束采样并打印一行；返回 [中位, 95 分位, 最长, 主线程 ms/帧, 平均绘制调用]
func _pf_end(tag: String) -> Array:
	_pf_on = false
	var a := _pf_ms.duplicate()
	if a.is_empty():
		return [0.0, 0.0, 0.0, 0.0, 0.0]
	a.sort()
	var n := a.size()
	var sum := 0.0
	var over := [0, 0]
	for v: float in a:
		sum += v
		over[0] += 1 if v > 20.0 else 0
		over[1] += 1 if v > 33.4 else 0
	var med: float = a[n / 2]
	var p95: float = a[mini(int(float(n) * 0.95), n - 1)]
	print("[perf] %s：%d 帧 平均 %.1fms 中位 %.1f  95%% %.1f  最长 %.0f ｜ >20ms %d 帧 >33ms %d 帧 ｜ 绘制调用 平均 %d 峰值 %d ｜ 节点峰值 %d（特效 %d）%s" % [
			tag, n, sum / float(n), med, p95, float(a[n - 1]), over[0], over[1], int(_pf_dc / float(n)), _pf_dc_max, _pf_nodes, _pf_vfx,
			("  长帧：" + "；".join(_pf_long)) if not _pf_long.is_empty() else ""])
	return [med, p95, float(a[n - 1]), _pf_cpu / float(n), _pf_dc / float(n)]


## 高速格斗自检 · 手机档性能（`-- --duel-shot --spark --spark-perf --touch`，原生配 `--rendering-method gl_compatibility --disable-vsync`；
## 网页版用探针页传同样的参数，结果看浏览器控制台）。各表现各跑两遍（第一遍带着「头一次用到」的开销），打印 [perf]：
## 帧耗时的中位 / 95 分位 / 最长、超过 20 / 33 毫秒的帧数、主线程耗时、绘制调用、节点数峰值；觉醒的描边 / 空间波动另做同一进程里开 / 关交替的对比
func _spark_perf() -> void:
	var air := player.air
	cam.lock_turn = true
	foe.hp_max = 999999.0
	foe.ai_enabled = false
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(60.0, 0.0, 60.0))
	Sfx.play("ascend", -80.0)
	if _warm:
		# 和正式进游戏一样先走一遍载入预热（自检平时不走）：这样第一遍量到的才是玩家真会遇到的「头一次用」
		var tw0 := Time.get_ticks_msec()
		await _boot_warm()
		print("[perf] 载入预热用时 %d ms（%s）" % [Time.get_ticks_msec() - tw0, Warm.last_note])
		if player.st != Player.St.AIR:
			player.take_air()
		await _wait(1.0)
	print("[perf] 渲染器 %s  手机画质档=%s  3D 缩放 %.2f  窗口 %s  垂直同步=%s" % [RenderingServer.get_current_rendering_method(), _mobile,
			get_viewport().scaling_3d_scale, get_window().size, DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED])
	var quick := OS.get_cmdline_user_args().has("--perf-quick")      # 只跑第一遍的前两项 + 觉醒的拆分对比（查问题用）
	# 先原地环视一圈、再俯仰各看一眼：手机那套渲染里，场景里的东西也是第一次进画面才现编着色器。
	# 单独量这一段，后面各招式第一遍量到的就只剩招式自己的开销，不会把「镜头头一回转到某个方向」算进去
	cam.lock_turn = false
	_pf_begin()
	for i in 48:
		cam.yaw += TAU / 48.0
		cam.pitch = CameraRig.PITCH_DEFAULT + 0.5 * sin(float(i) / 48.0 * TAU)
		await _wait(0.06)
	cam.pitch = CameraRig.PITCH_DEFAULT
	_pf_end("原地环视一圈（场景里的东西头一回进画面）")
	cam.lock_turn = true
	for pass_i in (1 if quick else 2):
		var tail := " · 第%d遍" % (pass_i + 1)
		# 1 基准：两个人悬着不动
		player.set_realm(2, false)
		await _wait(0.3)
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
		_spark_setup(foe, 12.0, 7.5)
		await _wait(0.8)
		_pf_begin()
		await _wait(2.0)
		_pf_end("悬停（基准）" + tail)
		# 2 投技
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
		_spark_setup(foe, 3.0, 7.0)
		await _wait(0.4)
		foe._enter(AirFoe.S.GUARD, 8.0)
		foe._ungrab = 0.0
		Input.action_press("move_back")
		await get_tree().process_frame
		_pf_begin()
		air.press_attack()
		await _wait(0.5)
		Input.action_release("move_back")
		await _wait(1.6)
		_pf_end("擒拿抡摔" + tail)
		await _wait(1.2)
		if quick:
			break
		# 3 拳劲对拼
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		_spark_setup(foe, 2.8, 8.0)
		await _wait(0.4)
		air.demo_mash = 9.0
		_pf_begin()
		air._start_brawl(foe)
		await _wait_until(func() -> bool: return not air.in_brawl(), 6.0)
		await _wait(0.8)
		_pf_end("拳劲对拼（换位 + 空间波动）" + tail)
		air.demo_mash = 0.0
		await _wait(1.5)
		# 4 砸地之后什么都不按（镜头朝下看着坑的基准：视野里的东西和平视时不一样，砸地本身也留下一个坑）
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		await _wait(1.3)
		_pf_end("砸地后不补（镜头朝下的基准）" + tail)
		await _wait(1.5)
		# 4b 坠星踏
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		air.press_attack()
		await _wait(1.3)
		_pf_end("坠星踏" + tail)
		await _wait(1.5)
		# 5 剑雨灌顶
		await _otg_slam(foe, 6.0, 9.0)
		_pf_begin()
		air.press_shot()
		await _wait(1.6)
		_pf_end("剑雨灌顶" + tail)
		await _wait(1.5)
		# 6 弹开气弹：护体拨三发 + 抽回一发
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -13.0))
		_spark_setup(foe, 13.0, 7.5)
		await _wait(0.4)
		air.press_guard()
		await _wait(0.4)
		_pf_begin()
		for i in 3:
			foe._fire_bolt(player.center())
			await _wait(0.5)
		air.release_guard()
		await _wait(0.2)
		foe._fire_bolt(player.center())
		await _wait_until(func() -> bool: return foe.bolt_eta(player.center()) <= 0.2, 1.5)
		air.press_attack()
		await _wait(0.9)
		_pf_end("弹开气弹（拨三发 + 抽回一发）" + tail)
		await _wait(0.8)
		# 7 觉醒：结丹（只有描边）和大乘（描边 + 空间波动）
		for ri: int in [2, 7]:
			player.set_realm(ri, false)
			await _wait(0.3)
			foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
			_spark_setup(foe, 12.0, 7.5)
			player._ascend = -1.0
			await _wait(0.5)
			air._awaken()
			await _wait(1.4)
			_pf_begin()
			await _wait(2.0)
			_pf_end("%s 觉醒中悬停" % str(player.realm["name"]) + tail)
			air.awake_t = 0.0
			await _wait(1.0)
		# 8 贴地遁光
		player.set_realm(3, false)
		_home()
		await _wait(0.3)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player.global_position.y = 1.0
		cam.snap(0.0, 0.0, 6.5)
		await _wait(0.2)
		var low := [true]
		var pin := func() -> void:
			if low[0]:
				player.global_position.y = 1.0
				player.velocity.y = 0.0
		get_tree().process_frame.connect(pin)
		player._air_to_fly()
		Input.action_press("move_forward")
		await _wait(0.4)
		_pf_begin()
		await _wait(1.8)
		_pf_end("贴地遁光（碎石轨迹）" + tail)
		Input.action_release("move_forward")
		await _wait(0.6)
		low[0] = false
		get_tree().process_frame.disconnect(pin)
		player.force_ground()
		_home()
		await _wait(0.5)
		player.take_air()
		await _wait(1.0)
	# 觉醒的描边 / 空间波动：同一进程里开、关交替着量（跨进程比不准），各四段
	for ri: int in ([7] if quick else [2, 7]):
		player.set_realm(ri, false)
		await _wait(0.3)
		foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
		_spark_setup(foe, 12.0, 7.5)
		player._ascend = -1.0
		await _wait(0.6)
		var on_ms: Array = []
		var off_ms: Array = []
		var on_dc := 0.0
		var off_dc := 0.0
		for c in 4:
			air._awaken()
			await _wait(1.3)
			_pf_begin()
			await _wait(0.8)
			_pf_on = false
			on_ms.append_array(_pf_ms)
			on_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
			air.awake_t = 0.0
			await _wait(1.0)
			_pf_begin()
			await _wait(0.8)
			_pf_on = false
			off_ms.append_array(_pf_ms)
			off_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
		on_ms.sort()
		off_ms.sort()
		var m_on: float = on_ms[on_ms.size() / 2]
		var m_off: float = off_ms[off_ms.size() / 2]
		print("[perf] %s 觉醒表现开 / 关交替（各 4 段）：帧耗时中位 %.2f / %.2f ms（差 %+.2f ms，%+.0f%%）；绘制调用 %d / %d（多 %d）" % [str(player.realm["name"]), m_on, m_off,
				m_on - m_off, 100.0 * (m_on - m_off) / maxf(m_off, 0.01), int(on_dc / 4.0), int(off_dc / 4.0), int((on_dc - off_dc) / 4.0)])
	# 大乘觉醒着不动，把描边、空间波动分别单独关掉，交替着量（各 5 段）：两样各占多少
	var AFx := Player.AirMelee.AwakenFx
	air._awaken()
	air.awake_t = 60.0
	await _wait(1.5)
	for which: String in ["描边", "空间波动", "上扬丝带"]:
		var a_ms: Array = []
		var b_ms: Array = []
		var a_dc := 0.0
		var b_dc := 0.0
		for c in 5:
			AFx.debug_no_line = false
			AFx.debug_no_warp = false
			AFx.debug_no_ribbon = false
			await _wait(1.2 if which == "上扬丝带" else 0.5)
			_pf_begin()
			await _wait(0.7)
			_pf_on = false
			a_ms.append_array(_pf_ms)
			a_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
			AFx.debug_no_line = which == "描边"
			AFx.debug_no_warp = which == "空间波动"
			AFx.debug_no_ribbon = which == "上扬丝带"
			await _wait(1.2 if which == "上扬丝带" else 0.5)
			_pf_begin()
			await _wait(0.7)
			_pf_on = false
			b_ms.append_array(_pf_ms)
			b_dc += _pf_dc / maxf(float(_pf_ms.size()), 1.0)
		a_ms.sort()
		b_ms.sort()
		var ma: float = a_ms[a_ms.size() / 2]
		var mb: float = b_ms[b_ms.size() / 2]
		print("[perf] 大乘觉醒中，单独关掉「%s」：帧耗时中位 %.2f → %.2f ms（这一样占 %+.2f ms）；绘制调用 %d → %d（占 %d）" % [which, ma, mb, ma - mb,
				int(a_dc / 5.0), int(b_dc / 5.0), int((a_dc - b_dc) / 5.0)])
	AFx.debug_no_line = false
	AFx.debug_no_warp = false
	AFx.debug_no_ribbon = false
	air.awake_t = 0.0
	print("[perf] 完")


## 量 n 帧：返回 [平均帧耗时 ms, 最长一帧 ms, 绘制调用数, 三角面数（千）]
func _frame_stats(n: int) -> Array:
	var worst := 0.0
	var sum := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		last = now
		sum += ms
		worst = maxf(worst, ms)
	return [sum / float(n), worst, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0]


## 高速格斗自检 · 觉醒描边 / 空间波动 / 贴地遁光（`-- --duel-shot --spark --spark-aura [--touch]`，配 `--rendering-method gl_compatibility` 看手机档），截图 duel_sp_4x_*：
##   结丹 / 元婴 / 化神 / 大乘各暴气觉醒一次：描边开没开、元婴以上的空间波动开没开，各截一张近景；量觉醒前后的帧耗时和绘制调用；觉醒结束后两样都该收掉
##   贴地遁光：离地一米沿直线飞，沿途留下多少碎石、帧耗时；回头看一眼留下的痕迹；飞到六米高不该再出
func _spark_aura() -> void:
	var air := player.air
	foe.demo_reset(player.global_position + Vector3(60.0, 0.0, 60.0))
	rival.demo_reset(player.global_position + Vector3(-60.0, 0.0, 60.0))
	air.target = null
	air._engage = 0.0
	var k := 0
	for ri: int in [2, 3, 4, 7]:
		player.set_realm(ri, false)
		await _wait(0.4)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(1.0)
		player._ascend = -1.0                      # 换境界那一下的全身泛光别带进截图里
		player.hero.set_glow(0.0, Color.WHITE)
		air.awaken = 0.0
		air.awake_t = 0.0
		cam.snap(0.6, CameraRig.PITCH_DEFAULT * 0.6, 4.6)
		await _wait(0.5)
		var s0: Array = await _frame_stats(40)
		if k == 0:
			Sfx.play("ascend", -80.0)                  # 自检不走载入预热：音效库第一次用到才合成（两百多毫秒），先垫掉，别算到觉醒头上
			await _wait(0.3)
		air._awaken()
		var s_hit: Array = await _frame_stats(6)       # 觉醒那一下（有没有现编着色器的卡顿）
		await _wait(1.6)
		var s1: Array = await _frame_stats(40)
		var line_on: bool = player.hero._mat.next_pass != null
		var warp: bool = air._awake_fx.warp_on()
		await _shot(DUEL + "sp_4%d_awaken_%s" % [k, str(player.realm["name"])])
		cam.snap(2.4, CameraRig.PITCH_DEFAULT * 0.3, 7.5)
		await _wait(0.45)
		await _shot(DUEL + "sp_4%d_awaken_%s_far" % [k, str(player.realm["name"])])
		print("[spark] %s 觉醒：描边=%s 空间波动=%s（元婴以上才有）；帧耗时 平均 %.1f -> %.1fms（觉醒那几帧最长 %.1fms）绘制调用 %d -> %d 面数 %.1fk -> %.1fk" % [
				str(player.realm["name"]), line_on, warp, float(s0[0]), float(s1[0]), float(s_hit[1]), int(s0[2]), int(s1[2]), float(s0[3]), float(s1[3])])
		air.awake_t = 0.0
		await _wait(1.0)
		print("[spark] 　　觉醒结束 1 秒后：描边=%s 空间波动=%s" % [player.hero._mat.next_pass != null, air._awake_fx.warp_on()])
		k += 1
	# ---- 贴地遁光 ----
	player.set_realm(3, false)
	_home()
	await _wait(0.3)
	if player.st != Player.St.AIR:
		player.take_air()
		await _wait(1.0)
	player.global_position.y = 1.0
	cam.snap(0.0, 0.0, 6.5)
	await _wait(0.2)
	var p0 := player.global_position
	player._air_to_fly()
	Input.action_press("move_forward")
	var hold_low := [true]
	var pin := func() -> void:
		if hold_low[0]:
			player.global_position.y = 1.0      # 钉在离地一米（镜头带俯仰，不钉住会越飞越高）
			player.velocity.y = 0.0
	get_tree().process_frame.connect(pin)
	await _wait(0.5)
	var sf: Array = await _frame_stats(30)
	await _shot(DUEL + "sp_45_dun_scrape")
	var rocks := 0
	if is_instance_valid(player._scar):
		rocks = player._scar.rocks_on_screen
	print("[spark] 贴地遁光：状态 %s 遁光=%s 速度 %.0f m/s 离地 %.1fm 已飞 %.0fm；地上的碎石 %d 块；帧耗时 平均 %.1fms 最长 %.1fms 绘制调用 %d" % [player.state_text(), player.dun_active,
			player.speed(), player.global_position.y, player.global_position.distance_to(p0), rocks, float(sf[0]), float(sf[1]), int(sf[2])])
	await _wait(0.5)
	Input.action_release("move_forward")
	await _wait(0.5)
	hold_low[0] = false
	cam.snap(PI, CameraRig.PITCH_DEFAULT, 9.0)
	await _wait(0.25)
	await _shot(DUEL + "sp_46_dun_scrape_trail")
	# 飞高了不该再出：抬到 6 米再飞一段，石块数不应再涨（旧的在一块块沉回去）
	await _wait(6.5)
	var left_n := 0
	if is_instance_valid(player._scar):
		left_n = player._scar.rocks_on_screen
	player.global_position.y = 6.0
	cam.snap(0.0, 0.0, 6.5)
	Input.action_press("move_forward")
	await _wait(1.2)
	Input.action_release("move_forward")
	var high_n := 0
	if is_instance_valid(player._scar):
		high_n = player._scar.rocks_on_screen
	print("[spark] 6.5 秒后旧碎石剩 %d 块（应为 0，都沉回去了）；离地 %.1fm 再飞一段后 %d 块（应为 0）" % [left_n, player.global_position.y, high_n])
	await _wait(0.5)


## 高速格斗自检 · 陨落：气血归零那一下立刻判死（之后打不到、不能操作、对手收手），随后送回大厅出生点满状态复活；
## 空战里死一次、地面上再死一次
func _spark_dead() -> void:
	var air := player.air
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	rival.ai_enabled = true
	_spark_setup(rival, 3.0, 7.0)
	rival._cd = 0.0
	await _wait(0.3)
	player.melee.hp = 4.0
	var hit := {"dmg": 10.0, "dir": Vector3(0.0, 0.0, 1.0), "heavy": true, "kb": 26.0, "contact": player.center()}
	var r1: int = air.receive_attack(rival, hit)
	var st1: String = air.state_name()
	var r2: int = air.receive_attack(rival, hit)       # 紧跟着的追击：应该打不到
	air.press_attack()
	air.press_guard()
	air.release_guard()
	player.request_blink()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_18_dead")
	var p_dead := player.global_position
	print("[spark] 空战里气血归零：这一下返回 %d，状态「%s」陨落=%s 身形隐去=%s；紧跟的追击返回 %d（-1 = 打不到）；按键之后仍是「%s」" % [r1, st1, player.dead,
			not player.visual.visible, r2, air.state_name()])
	await _wait(0.6)
	print("[spark] 陨落 0.6 秒后：对手状态 %s（应已收手）主角挪动 %.2fm 气血 %d" % [rival.state_name(), player.global_position.distance_to(p_dead), int(player.melee.hp)])
	var back: bool = await _wait_until(func() -> bool: return not player.dead and player.st == Player.St.GROUND, 8.0)
	await _wait(1.0)
	await _shot(DUEL + "sp_19_respawn")
	print("[spark] 回到大厅=%s 位置 %s（出生点）气血 %d 灵力 %d 身形可见=%s 状态 %s；对手血 %d/%d 状态 %s" % [back, player.global_position.snapped(Vector3.ONE * 0.1),
			int(player.melee.hp), int(player.mp), player.visual.visible, player.state_text(), int(rival.hp), int(rival.hp_max), rival.state_name()])
	var up: bool = player.take_air()
	await _wait(0.8)
	air.press_attack()
	await _wait(0.3)
	print("[spark] 复活后腾空=%s 出手「%s」" % [up, air.state_name()])
	# 地面上再死一次
	player.force_ground()
	_home()
	await _wait(0.4)
	player.melee.hp = 3.0
	var r3: int = player.melee.receive_attack(rival, {"dmg": 10.0, "heavy": false, "block_pst": 14.0, "hit_pst": 10.0})
	var st3: String = player.melee.state_name()
	var r4: int = player.melee.receive_attack(rival, {"dmg": 10.0, "heavy": false, "block_pst": 14.0, "hit_pst": 10.0})
	print("[spark] 地面上气血归零：返回 %d 状态「%s」陨落=%s；再打返回 %d" % [r3, st3, player.dead, r4])
	var back2: bool = await _wait_until(func() -> bool: return not player.dead, 8.0)
	await _wait(1.0)
	print("[spark] 地面陨落后复活=%s 位置 %s 气血 %d 状态 %s" % [back2, player.global_position.snapped(Vector3.ONE * 0.1), int(player.melee.hp), player.state_text()])


## 高速格斗自检 · 追身：把木人打飞后按「闪」高速飞过去（不是瞬移），追上即起空中连击
func _spark_homing(sb_home: Vector3) -> void:
	var air := player.air
	sandbag.demo_reset(sb_home)
	_spark_setup(sandbag, 5.0, 12.0)
	await _wait(0.3)
	sandbag.air_hit(player, {"dmg": 5.0, "dir": Vector3(0.0, 0.2, -1.0).normalized(), "kb": 42.0, "stun": 1.0, "launch": "fwd", "heavy": true})
	air._launched = sandbag
	air._launch_kind = "fwd"
	await _wait(0.3)
	var d_h := player.center().distance_to(sandbag.center())
	var mp_h := player.mp
	var homing: bool = air.try_homing()
	await _wait(0.06)
	var v_h := player.velocity.length()
	var st_h: String = air.state_name()
	print("[spark] 追身途中的后处理：边缘拖影强度 %.2f（原始速度线量 %.2f，近身对打按 %.0f%% 给）" % [cam.blur_strength, cam.rush_k, CameraRig.DUEL_RUSH * 100.0])
	await _shot(DUEL + "sp_09_homing")
	var caught: bool = await _wait_until(func() -> bool: return _air_state() == Player.AirMelee.A.ATTACK and air.move_id == "j1" and air._hit_done, 2.0)
	print("[spark] 追身：相距 %.1fm 时按「闪」= %s（%s）飞行速度 %.0f m/s 追上并截停=%s 木人浮空=%s 追击计次 %d 灵力 %d -> %d" % [d_h, homing, st_h, v_h,
			caught and not air._whiff, sandbag.is_juggled(), air._chase_n, int(mp_h), int(player.mp)])
	await _wait(1.5)


## 高速格斗自检的最后一项：一个按规则出手的「假玩家」（冲上去连点、偶尔护体 / 蓄力 / 带方向、看到提示有四成会瞬身、
## 挨打有四成半会挣脱）和 e 对打 secs 秒，统计双方用过的招、打出的伤害、最长连续被控时间。
func _spark_duel(e: AirFoe, secs: float, tag: String, place := true) -> void:
	var AM := Player.AirMelee
	var air := player.air
	var touch := OS.get_cmdline_user_args().has("--touch")
	if place:
		e.hp_max = 1600.0
		e.demo_reset(player.global_position + Vector3(0.0, 0.0, -12.0))
	e.ai_enabled = true
	e._cd = 1.0
	e._volley_cd = 12.0
	e._shoot_cd = 6.0
	_spark_setup(e, 12.0, 8.0)
	cam.lock_turn = true
	e.hit_log.clear()
	var ev0: Dictionary = _evc.duplicate()
	var p_seen := {}
	var f_seen := {}
	var p_ctrl := 0.0
	var p_ctrl_max := 0.0
	var f_ctrl := 0.0
	var f_ctrl_max := 0.0
	var p_lost := 0.0
	var f_lost := 0.0
	var php := 100.0
	var rhp: float = e.hp
	var think := 0.0
	var guard_until := -1.0
	var dir_until := -1.0
	var tt := 0.0
	var shots := 0
	while tt < secs:
		var dt := get_process_delta_time()
		tt += dt
		think -= dt
		var st := _air_state()
		p_seen[air.state_name()] = true
		f_seen[e.state_name()] = true
		var p_c := st == AM.A.HURT or st == AM.A.BLOWN or st == AM.A.CRUSH or st == AM.A.DOWN
		p_ctrl = p_ctrl + dt if p_c else 0.0
		p_ctrl_max = maxf(p_ctrl_max, p_ctrl)
		var rs2 := e.state
		var f_c := rs2 == AirFoe.S.STUN or rs2 == AirFoe.S.BLOWN or rs2 == AirFoe.S.JUGGLE or rs2 == AirFoe.S.CRUSH or rs2 == AirFoe.S.DOWN
		f_ctrl = f_ctrl + dt if f_c else 0.0
		f_ctrl_max = maxf(f_ctrl_max, f_ctrl)
		p_lost += maxf(php - player.melee.hp, 0.0)
		f_lost += maxf(rhp - e.hp, 0.0)
		if player.melee.hp < 35.0:
			player.melee.hp = 100.0      # 打不死：让这 40 秒一直打下去
		if e.hp < e.hp_max * 0.25:
			e.hp = e.hp_max
		php = player.melee.hp
		rhp = e.hp
		if player.st != Player.St.AIR:
			player.take_air()
		if air.demo_dash:
			# 御风突进是往镜头看的方向冲（不追人）：假玩家自己把镜头转向对手
			var av := e.center() - player.center()
			cam.yaw = atan2(-av.x, -av.z)
			cam.pitch = clampf(atan2(av.y, maxf(Vector2(av.x, av.z).length(), 2.5)) - 0.08, -1.2, 0.95)
		if guard_until > 0.0 and tt >= guard_until:
			guard_until = -1.0
			air.release_guard()
		if dir_until > 0.0 and tt >= dir_until:
			dir_until = -1.0
			Input.action_release("move_forward")
			Input.action_release("move_right")
		if think <= 0.0:
			think = 0.12
			var d := player.center().distance_to(e.center())
			if air.can_burst():
				if randf() < 0.25:
					air.press_guard()
					air.release_guard()
			elif air.vanish_cue() and guard_until < 0.0:
				if randf() < 0.3:
					air.try_vanish_press()
			elif air.counter_ready():
				air.press_attack()
			elif air.is_blown():
				if air.can_blink() and randf() < 0.25:
					player.request_blink()
			elif st == AM.A.DASH:
				if d < 16.0 and randf() < 0.4:
					air.press_attack()
			elif st == AM.A.IDLE and d > 9.0 and not e.is_launched():
				air.demo_dash = true
			elif st == AM.A.IDLE or st == AM.A.ATTACK or st == AM.A.SMASH:
				air.demo_dash = false
				var r := randf()
				if st == AM.A.IDLE and r < 0.07 and not e.is_launched():
					air.press_guard()
					guard_until = tt + 0.7
				elif st == AM.A.IDLE and r < 0.15 and not e.is_launched():
					air.demo_heavy("fwd", 0.45)
				else:
					if r > 0.8 and dir_until < 0.0:
						Input.action_press("move_forward" if r > 0.9 else "move_right")
						dir_until = tt + 0.25
					air.press_attack()
		if shots < 4 and tt > 6.0 + (secs - 8.0) / 4.0 * float(shots):
			shots += 1
			await _shot(DUEL + "sp_%s_%d" % [tag, shots])
		await get_tree().process_frame
	air.demo_dash = false
	air.release_guard()
	Input.action_release("move_forward")
	Input.action_release("move_right")
	e.ai_enabled = false
	var evs: Array = []
	for k: String in ["air_hit", "air_blocked", "air_launch", "air_chase", "air_vanish", "air_counter", "air_break", "air_crushed", "air_burst",
			"air_repelled", "air_parried", "air_tech", "air_guard", "air_hurt", "air_crash", "foe_burst", "foe_tech", "foe_vanish"]:
		var n := int(_evc.get(k, 0)) - int(ev0.get(k, 0))
		if n > 0:
			evs.append("%s×%d" % [k, n])
	print("[spark] 和「%s」（水平 %.2f）对打 %d 秒（%s）事件：%s" % [e.display_name, e.skill, int(secs), "触屏" if touch else "键鼠", "  ".join(evs)])
	print("[spark] 主角经历 %s" % [p_seen.keys()])
	print("[spark] 对手经历 %s" % [f_seen.keys()])
	print("[spark] 主角打掉对手 %d 血、自己掉 %d 血；最长连续被控：主角 %.2fs 对手 %.2fs；对手剩灵力 %d 罡气 %.1f 护体值 %.1f" % [int(f_lost), int(p_lost),
			p_ctrl_max, f_ctrl_max, int(e.mp), e.burst, e.guard_hp])
	print("[spark] 对手挨打时所处的状态：%s" % [e.hit_log])


## `-- --duel-shot --yuanying`（大厅）/ `-- --raid-shot --raid-yuanying`（大世界）：结婴演出。直接把境界设到元婴触发过场，
## 按七个分镜的时间点各拍一张（<前缀>yy_1_omen … yy_7_wide），放完再拍一张回到操作的画面；对照 _refs/yuanying_advance 里的参考图看
func _run_yuanying_demo(prefix: String, via_real := false) -> void:
	var Cine = load("res://scripts/yuanying_cine.gd")
	if via_real:
		# 走真实流程：外面已经把修为灌满、等着自动突破到元婴，这里等过场开始
		await _wait_until(func() -> bool: return Cine.playing != null, 30.0)
		print("[yy] 自动突破接上过场=%s 主角离地 %.2f" % [Cine.playing != null, player.global_position.y - float(cam.floor_fn.call(player.global_position.x, player.global_position.z)) if cam.floor_fn.is_valid() else 0.0])
	else:
		player.set_realm(2, false)
		await _wait(0.5)
		cam.snap(cam.yaw, -0.15, 6.5)
		player.set_realm(3)
		await _wait(0.1)
	var marks := [[1.0, "0_rise"], [1.9, "1_omen"], [3.2, "2_sword"], [4.9, "3_pillar"], [6.9, "4a_break"], [7.9, "4_dawn"], [10.1, "5_face"], [12.7, "6_pull"], [14.7, "7_wide"], [16.0, "7b_fade1"], [16.7, "7c_fade2"], [17.3, "7d_fade3"], [18.0, "7e_down"]]
	for m: Array in marks:
		await _wait_until(func() -> bool: return Cine.playing == null or float(Cine.playing._t) >= float(m[0]), 25.0)
		if Cine.playing == null:
			print("[yy] 过场没有在播（在 %s 之前就结束了）" % m[1])
			break
		var c = Cine.playing
		print("[yy] %s t=%.2f 暗 %.2f 金 %.2f 云洞 %.2f 镜头离主角 %.0fm 视野 %.0f 帧率 %d" % [m[1], float(c._t), float(c.dark), float(c.gold), float(c.tear_k),
				cam.cam.global_position.distance_to(player.global_position), cam.cam.fov, int(Engine.get_frames_per_second())])
		await _shot(prefix + "yy_" + str(m[1]))
	await _wait_until(func() -> bool: return Cine.playing == null, 25.0)
	await _wait(0.8)
	await _shot(prefix + "yy_8_after")
	print("[yy] 过场结束：境界 %s 主角恢复处理=%s 镜头接管 %.2f 主角离地 %.2f" % [player.realm["name"], player.process_mode == Node.PROCESS_MODE_INHERIT, cam.cine_k,
			player.global_position.y - float(cam.floor_fn.call(player.global_position.x, player.global_position.z)) if cam.floor_fn.is_valid() else 0.0])
	if not via_real:
		get_tree().quit()


## `-- --duel-shot --launchcam`：蓄满重击把木人打飞（上挑 / 平推 / 下砸）之后的自动镜头。镜头不摆机位、全程自动跟；
## 打飞后 0.25 / 0.7 / 1.4 秒各量一次：镜头离主角多远、木人飞出多远、两个人在不在画面里；再瞬身追上去量一次（duel_lc_*）
func _run_launchcam_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	foe.ai_enabled = false
	rival.ai_enabled = false
	player.set_realm(4, false)
	await _wait(0.6)
	var vp := get_viewport().get_visible_rect()
	var seen := func(pos: Vector3) -> bool:
		return not cam.cam.is_position_behind(pos) and vp.grow(-8.0).has_point(cam.cam.unproject_position(pos))
	for kind: String in ["up", "fwd", "down"]:
		_home()
		await _wait(0.2)
		player.take_air()
		await _wait(0.8)
		sandbag.demo_reset(Vector3(-9.0, 9.0 if kind != "down" else 26.0, -13.0))
		player.global_position = sandbag.global_position + Vector3(0.0, 0.0, 9.0)
		player.velocity = Vector3.ZERO
		player.face_now(0.0)
		cam.lock_turn = true
		cam.snap(0.0, -0.1, 6.5)
		air._engage = 99.0
		air.target = sandbag
		await _wait(0.8)
		air.demo_heavy(kind, 1.2)
		var ok: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 3.0)
		var t_prev := 0.0
		for t: float in [0.25, 0.7, 1.4]:
			await _wait(t - t_prev)
			t_prev = t
			print("[lcam] %s 命中=%s 后 %.2fs：镜头离主角 %.1fm，木人离主角 %.1fm（被击飞=%s），主角在画面里=%s 木人在画面里=%s" % [kind, ok, t,
					cam.cam.global_position.distance_to(player.center()), sandbag.center().distance_to(player.center()), sandbag.is_launched(),
					seen.call(player.center()), seen.call(sandbag.center())])
			if t == 0.7:
				await _shot(DUEL + "lc_%s" % kind)
		if kind == "up":
			# 瞬身追上去接着打：镜头要跟着主角走
			var p0 := player.global_position
			air.press_attack()
			await _wait(0.45)
			print("[lcam] 瞬身追击 0.45s 后：主角挪了 %.1fm，镜头离主角 %.1fm，主角在画面里=%s" % [p0.distance_to(player.global_position),
					cam.cam.global_position.distance_to(player.center()), seen.call(player.center())])
			await _shot(DUEL + "lc_chase")
		await _wait(1.0)
	get_tree().quit()


func _run_duel_demo() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	if OS.get_cmdline_user_args().has("--launchcam"):
		await _run_launchcam_demo()
		return
	if OS.get_cmdline_user_args().has("--yuanying"):
		foe.ai_enabled = false
		rival.ai_enabled = false
		await _wait(0.8)
		await _run_yuanying_demo(DUEL)
		return
	if OS.get_cmdline_user_args().has("--flair"):
		await _run_flair_demo()
		return
	if OS.get_cmdline_user_args().has("--spark"):
		await _run_spark_demo()
		return
	if OS.get_cmdline_user_args().has("--zone"):
		await _run_zone_demo()
		return
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	await _wait(1.0)
	player.set_realm(4, false)   # 化神期
	rival.ai_enabled = false

	# 0. R15 定妆：正面 / 侧面 / 跑动
	cam.snap(PI, -0.08, 3.6)
	await _wait(0.4)
	await _shot(DUEL + "00_model_front")
	cam.snap(PI * 0.5, -0.08, 3.6)
	await _wait(0.2)
	await _shot(DUEL + "00_model_side")
	cam.snap(PI * 0.5, -0.08, 4.5)
	cam.yaw = PI * 0.5
	Input.action_press("move_left")
	await _wait(0.45)
	await _shot(DUEL + "00_model_run")
	Input.action_release("move_left")
	await _wait(0.3)

	# 1. 腾空，凌空架势
	_home()
	await _wait(0.2)
	player.take_air()
	await _wait(0.8)
	_duel_place(sandbag, 6.0, 5.0)
	air._engage = 99.0
	air.target = sandbag
	await _wait(0.5)
	await _shot(DUEL + "01_air_stance")

	# 2. 五段追身连击
	var hp0 := sandbag.hp
	for i in 5:
		air.press_attack()
		await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 2.0)
		await _wait(0.02)
		await _shot(DUEL + "02_combo_%d" % (i + 1))
		print("[duel] 连击 %d %s：间距 %.2f 连击数 %d 木人血 %d" % [i + 1, air.state_name(),
				player.center().distance_to(sandbag.center()), air.combo, int(sandbag.hp)])
		if i < 4:
			await _wait(0.12)
	await _wait(0.1)
	print("[duel] 五段打完：木人被击飞=%s 速度 %.1f 总伤害 %d" % [sandbag.is_launched(), sandbag.velocity().length(), int(hp0 - sandbag.hp)])
	cam.snap(PI * 0.5, -0.06, 14.0)
	await _wait(0.12)
	await _shot(DUEL + "03_launched")

	# 3. 瞬身追击：挑飞 → 陨落砸地
	var n := 0
	while n < 2 and sandbag.is_launched():
		var ok: bool = await _duel_air_combo()     # 瞬身追击截停 → 空中连击 → 终结重击
		await _wait(0.02)
		await _shot(DUEL + "04_chase_%d" % (n + 1))
		print("[duel] 瞬身追击 %d：%s 命中=%s 木人速度 %s 灵力 %d" % [n + 1, air.state_name(), ok, sandbag.velocity(), int(player.mp)])
		n += 1
		await _wait(0.22)
	await _shot(DUEL + "05_meteor_cine")
	var crashed: bool = await _wait_until(func() -> bool: return sandbag.state == AirFoe.S.DOWN or sandbag.state == AirFoe.S.DEAD, 3.0)
	await _wait(0.06)
	await _shot(DUEL + "06_crash")
	print("[duel] 砸地=%s 木人状态 %s 血 %d 位置 %s 连击 %d" % [crashed, sandbag.state_name(), int(sandbag.hp), sandbag.global_position, air.combo])
	await _wait(1.2)

	# 4. 蓄力重击·崩拳（从 12 米外冲过去）
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 12.0, 9.0)
	air.target = sandbag
	await _wait(0.4)
	air.demo_heavy("fwd", 0.75)
	await _wait(0.55)
	await _shot(DUEL + "07_charge")
	await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH, 1.0)
	await _wait(0.06)
	await _shot(DUEL + "08_smash_dash")
	await _wait_until(func() -> bool: return _air_state() == AM.A.SMASH and air._hit_done, 1.5)
	await _shot(DUEL + "09_smash_hit")
	await _wait(0.03)
	await _shot(DUEL + "09_smash_hit_b")
	print("[duel] 崩拳：木人击飞=%s 速度 %.1f 血 %d" % [sandbag.is_launched(), sandbag.velocity().length(), int(sandbag.hp)])
	await _wait(1.6)

	# 5. 追身突进（25 米外按攻击）
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 25.0, 12.0)
	air.target = sandbag
	await _wait(0.4)
	air.press_attack()
	await _wait(0.16)
	await _shot(DUEL + "10_rush")
	var arrived: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK, 1.5)
	print("[duel] 追身突进：到位出手=%s 间距 %.2f" % [arrived, player.center().distance_to(sandbag.center())])
	await _wait(1.0)

	# 6. 对手出手：瞬身 / 护体 / 挨打
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	air.target = foe
	cam.snap(PI * 0.5, -0.06, 6.0)
	await _wait(0.5)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE, 2.0)
	air.press_guard()
	await _wait(0.12)
	await _shot(DUEL + "11_vanish")
	air.release_guard()
	print("[duel] 瞬身：对手状态 %s 主角位置在对手背后=%s 气血 %d" % [foe.state_name(),
			player.global_position.z < foe.global_position.z, int(player.melee.hp)])
	await _wait(1.5)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	player.face_now(0.0)
	await _wait(0.4)
	air.press_guard()
	await _wait(0.4)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.0)
	await _shot(DUEL + "12_guard")
	air.release_guard()
	print("[duel] 护体：气血 %d 灵力 %d" % [int(player.melee.hp), int(player.mp)])
	await _wait(1.2)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	await _wait(0.4)
	foe.force_attack(true)
	await _wait_until(func() -> bool: return foe.state == AirFoe.S.STRIKE and foe._hit_done, 2.5)
	await _wait(0.1)
	await _shot(DUEL + "13_blown")
	print("[duel] 挨重击：%s 气血 %d" % [air.state_name(), int(player.melee.hp)])
	await _wait(1.6)

	# 7. 飞剑点射 + 三式剑诀
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -14.0))
	air.target = foe
	player.face_now(0.0)
	cam.snap(0.5, -0.1, 7.0)
	player.mp = player.mp_max()
	await _wait(0.5)
	var fhp := foe.hp
	for i in 3:
		air.press_shot()
		await _wait(0.18)
	await _shot(DUEL + "14_sword_shot")
	await _wait(0.5)
	print("[duel] 飞剑点射 ×3：对手血 %d -> %d 灵力 %d" % [int(fhp), int(foe.hp), int(player.mp)])
	for i in 3:
		fhp = foe.hp
		air.press_skill(i)
		await _wait(0.22)
		await _shot(DUEL + "15_skill_%d" % (i + 1))
		await _wait(1.3)
		print("[duel] 剑诀 %d「%s」：对手血 %d -> %d 灵力 %d 冷却 %.1f" % [i + 1, air.skill_name(i), int(fhp), int(foe.hp), int(player.mp), air.cds[i]])

	# 7a. 飞剑连发（长按 E）打木人：看阵位齐射的队形
	sandbag.demo_reset(Vector3(-9.0, 7.0, -13.0))
	_duel_place(sandbag, 16.0, 11.0)
	air.target = sandbag
	player.mp = player.mp_max()
	await _wait(0.4)
	var shp := sandbag.hp
	Input.action_press("air_shot")
	await _wait(0.9)
	await _shot(DUEL + "17_volley_form")
	cam.snap(cam.yaw + 0.9, -0.1, 10.0)
	await _wait(0.6)
	await _shot(DUEL + "18_volley_side")
	Input.action_release("air_shot")
	print("[duel] 飞剑连发「%s」：木人血 %d -> %d 灵力 %d" % [player.caster.stage_name(), int(shp), int(sandbag.hp), int(player.mp)])
	await _wait(1.2)

	# 7a2. 与真人陪练飞剑对波：它先连发，主角按住 E 回敬，两股剑流对撞、相持（自动连点），把它轰穿
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -24.0))
	rival.ai_enabled = true
	rival._volley_cd = 0.0
	rival._cd = 99.0
	air.target = rival
	player.face_now(0.0)
	player.mp = player.mp_max()
	player.melee.hp = 100.0
	air.demo_mash = 10.0
	cam.snap(PI * 0.5, -0.06, 14.0)
	await _wait(0.3)
	# 对手先起手：主角这边时停 + 预警；等一会儿（真实时间）再点「剑」接波
	rival._start_volley(0.3)
	var t_w := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_w < 350:
		await get_tree().process_frame
	await _shot(DUEL + "19_clash_warn")
	print("[duel] 对波预警：窗口剩余 %.0f%% 时间倍率 %.2f 可接波=%s" % [air.warn_k() * 100.0, Engine.time_scale, air.can_accept_clash()])
	air.press_shot()
	var clashed: bool = await _wait_until(func() -> bool: return air.in_clash(), 3.0)
	var mp0 := player.mp
	# 第三者（木人）凑到交汇点旁边：应该被震开；它打主角 / 主角的对手，都应该打不进去
	sandbag.demo_reset(air.clash_point() + Vector3(4.0, 0.5, 0.0))
	var sb0: Vector3 = sandbag.global_position
	var r1: int = air.receive_attack(sandbag, {"dmg": 30.0, "dir": Vector3.RIGHT, "contact": player.center()})
	var r2: int = rival.air_hit(sandbag, {"dmg": 300.0, "dir": Vector3.RIGHT, "contact": rival.center()})
	await _wait(0.9)
	print("[duel] 对波中：旁人打主角返回 %d（-1 = 打不进）打对手返回 %d；旁人被震开 %.1fm；灵力 %d -> %d" % [r1, r2,
			sandbag.global_position.distance_to(sb0), int(mp0), int(player.mp)])
	await _shot(DUEL + "19_clash")
	await _wait(0.8)
	await _shot(DUEL + "19_clash_b")
	var rhp := rival.hp
	var u_mid := air.clash_u()
	await _wait_until(func() -> bool: return not air.in_clash(), 8.0)
	await _wait(0.05)
	await _shot(DUEL + "20_clash_end")
	var t_e := Time.get_ticks_msec()
	await _wait_until(func() -> bool: return cam.cine_k <= 0.001, 3.0)
	print("[duel] 对波结束后镜头交还用时 %d ms" % (Time.get_ticks_msec() - t_e))
	# 没接的情况：对手再发一轮，主角不按，应该挨打；挨打僵直中再点「剑」也能接上
	await _wait(2.0)
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -22.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	player.melee.hp = 100.0
	rival._start_volley(0.3)
	var t_m := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_m < 2300:
		await get_tree().process_frame
	print("[duel] 不接波 2.3 秒：主角气血 %d 状态 %s 仍可接波=%s" % [int(player.melee.hp), air.state_name(), air.can_accept_clash()])
	air.press_shot()
	await _wait(0.2)
	print("[duel] 僵直中点「剑」：进入对波=%s" % air.in_clash())
	await _wait_until(func() -> bool: return not air.in_clash(), 8.0)
	await _wait(0.4)
	print("[duel] 飞剑对波：进入相持=%s 相持中交汇点 %.2f 陪练血 %d -> %d 被击飞=%s 扭曲强度 %.3f" % [clashed, u_mid, int(rhp), int(rival.hp),
			rival.is_launched(), air.WARP_BASE + air.WARP_STEP * float(player.realm_idx)])
	air.demo_mash = 0.0
	await _wait(2.5)

	# 7a3. 真人陪练进攻：连段 → 重击击飞 → 瞬身追击下砸 → 主角砸地成坑
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -5.0))
	rival._volley_cd = 99.0
	rival._cd = 0.0
	player.melee.hp = 100.0
	cam.snap(PI * 0.5, -0.1, 9.0)
	var seen2 := {}
	var downed := false
	var t2 := 0.0
	while t2 < 9.0 and not downed:
		seen2[air.state_name()] = true
		if _air_state() == AM.A.DOWN:
			downed = true
		await _wait(0.03)
		t2 += 0.03
	await _wait(0.12)
	await _shot(DUEL + "21_player_ground_break")
	print("[duel] 陪练进攻：主角经历 %s 砸地=%s 气血 %d" % [seen2.keys(), downed, int(player.melee.hp)])
	rival.ai_enabled = false
	await _wait(1.5)

	# 7a4. 聚气 → 觉醒
	air.awaken = 96.0
	air.demo_gather = true
	await _wait(0.35)
	await _shot(DUEL + "22_gather")
	await _wait_until(func() -> bool: return air.awake_t > 0.0, 2.0)
	air.demo_gather = false
	await _wait(0.12)
	await _shot(DUEL + "23_awaken")
	print("[duel] 觉醒：剩余 %.1fs 伤害基数 %.0f" % [air.awake_t, air._base()])
	await _wait(1.0)

	# 7b. 对手自由进攻 10 秒：主角悬停不动，看它追上来连打 / 远处放剑气（中途按住护体 3 秒）
	var was_air := player.st == Player.St.AIR
	if not was_air:
		# 上一步被砸到地面后可能已经落地（落地即脱战，大厅里的对手不打地面上的人）：重新腾空再测
		player.take_air()
		await _wait(0.9)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -20.0))
	foe.ai_enabled = true
	player.melee.hp = 100.0
	print("[duel] 对手自由进攻前：主角原本在空战=%s" % was_air)
	var seen := {}
	var tt := 0.0
	while tt < 10.0:
		seen[foe.state_name()] = true
		if tt > 5.0 and tt < 8.0 and not air.guard_held:
			air.press_guard()
		elif tt >= 8.0 and air.guard_held:
			air.release_guard()
		if absf(tt - 4.0) < 0.03:
			await _shot(DUEL + "16_foe_ai")
		await _wait(0.05)
		tt += 0.05
	foe.ai_enabled = false
	print("[duel] 对手自由进攻 10s：出现过的状态 %s 主角气血 %d 灵力 %d 间距 %.1f" % [seen.keys(), int(player.melee.hp),
			int(player.mp), player.center().distance_to(foe.center())])

	# 8. 落地
	cam.pitch = -1.1
	Input.action_press("move_forward")
	var landed: bool = await _wait_until(func() -> bool: return player.st == Player.St.GROUND, 4.0)
	Input.action_release("move_forward")
	print("[duel] 落地=%s 状态 %s" % [landed, player.state_text()])
	await _wait(0.3)
	get_tree().quit()


const DUEL := "duel_"


func _air_state() -> int:
	return int(player.air.state)


## 联机自检要一路跑完：主角气血一直补满
func _net_immortal() -> void:
	while level != null and level.raid != null and level.raid.running:
		player.melee.hp = 100.0
		await get_tree().process_frame


## `-- --duel-shot --flair`：只跑「地面按攻击直接升空」和各境界的连段表现（结丹 → 大乘各打一套五连），截图 duel_f*
func _run_flair_demo() -> void:
	var AM := Player.AirMelee
	var air := player.air
	cam.lock_turn = false
	foe.ai_enabled = false
	rival.ai_enabled = false
	await _wait(1.0)
	# 筑基：地面按攻击仍是老的地面近战，不升空
	player.set_realm(1, false)
	_home()
	await _wait(0.3)
	player.melee.press_attack()
	await _wait(0.3)
	print("[flair] 筑基在地面按攻击：状态 %s（应仍在地面）" % ("空战" if player.st == Player.St.AIR else "地面"))
	await _wait(1.0)
	for realm_i: int in [2, 4, 5, 6, 7]:
		player.set_realm(realm_i, false)
		player.force_ground()
		_home()
		sandbag.demo_reset(player.global_position + Vector3(0.0, 2.2, -7.0))
		sandbag.hp_max = 99999.0
		sandbag.hp = 99999.0
		player.face_now(0.0)
		cam.snap(PI * 0.5, -0.06, 8.0)
		await _wait(0.5)
		# 地面上直接按攻击：应当腾空进入空战并开打
		var ev := InputEventAction.new()
		ev.action = "attack"
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.12)
		var ev2 := InputEventAction.new()
		ev2.action = "attack"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		var entered := player.st == Player.St.AIR
		var y_in := player.global_position.y
		air.target = sandbag
		air._engage = 99.0
		var hp0: float = sandbag.hp
		var tag := "f%d" % realm_i
		for i in 5:
			air.press_attack()
			await _wait_until(func() -> bool: return _air_state() == AM.A.ATTACK and air.step == i and air._hit_done, 3.0)
			await _wait(0.02)
			if i == 2 or i == 3:
				await _shot(DUEL + "%s_combo_%d" % [tag, i + 1])
			if i < 4:
				await _wait(0.12)
		await _shot(DUEL + "%s_finish" % tag)
		if realm_i == 4:
			# 空间破碎冲击帧：手动拉满拍一张看效果本身
			cam.impact_k = 1.0
			await _shot(DUEL + "f_shatter")
			cam.impact_k = 0.45
			await _shot(DUEL + "f_shatter_half")
			# 「诀」一个键按顺序轮放三式；长按「御」转聚气
			await _wait(1.5)
			player.mp = player.mp_max()
			for k in 3:
				air.cds[k] = 0.0
			var seq: Array = []
			for k in 4:
				seq.append(air.skill_name(air.next_skill()))
				air.press_art()
				await _wait(1.4)
			print("[flair] 「诀」连按四次放出的顺序：%s" % " → ".join(seq))
			player.threat.clear()
			player.mp = 20.0
			air.press_guard()
			await _wait(0.4)
			var st_a: String = air.state_name()
			await _wait(1.0)
			await _shot(DUEL + "f_buttons")
			print("[flair] 按住「御」0.4 秒：%s；1.4 秒：%s 灵力 20 -> %d" % [st_a, air.state_name(), int(player.mp)])
			air.release_guard()
			await _wait(0.3)
		await _wait(0.5)
		await _shot(DUEL + "%s_after" % tag)
		print("[flair] %s期（档位 %d）：地面按攻击升空=%s 五连打掉木人 %d 血 连击数 %d 木人被击飞=%s 主角仍在空战=%s 高度 %.1f -> %.1f" % [player.realm["name"], air.flair(), entered,
				int(hp0 - sandbag.hp), air.combo, sandbag.is_launched(), player.st == Player.St.AIR, y_in, player.global_position.y])
		await _wait(1.6)
	get_tree().quit()


## 瞬身追击一整轮（自检用）：按一下追上去截停，再点两下空中连击，最后一下终结重击；返回终结重击打没打中
func _duel_air_combo() -> bool:
	var air := player.air
	for id: String in AirMoves.JUGGLE:
		air.press_attack()
		await _wait_until(func() -> bool: return air.move_id == id and air._hit_done, 1.5)
		await _wait(0.03)
	air.press_attack()
	var ok: bool = await _wait_until(func() -> bool: return _air_state() == Player.AirMelee.A.SMASH and air._hit_done, 1.5)
	return ok and not air._whiff


## 高速格斗自检 · 主角悬停不动、不还手：对手应该自己靠上来打（主动性）。打印它经历的状态、多久第一次打到主角、最后离多远
func _spark_idle(e: AirFoe, dist: float, secs: float) -> void:
	var air := player.air
	e.demo_reset(player.global_position + Vector3(0.0, 0.0, -dist))
	e.ai_enabled = true
	_spark_setup(e, dist, 10.0)
	e._cd = 0.5
	var seen := {}
	var first_hit := -1.0
	var tt := 0.0
	var d_min := dist
	while tt < secs:
		tt += get_process_delta_time()
		seen[e.state_name()] = true
		d_min = minf(d_min, player.center().distance_to(e.center()))
		if first_hit < 0.0 and player.melee.hp < 100.0:
			first_hit = tt
		if player.st != Player.St.AIR:
			player.take_air()
		await get_tree().process_frame
	print("[spark] 主角悬停不还手 %d 秒，「%s」从 %dm 外：经历 %s；第一次打到主角 %.1fs；最近到 %.1fm，最后相距 %.1fm；主角气血 %d 状态「%s」；它的状态机 %d 冷却 %.2f 灵力 %d" % [
			int(secs), e.display_name, int(dist), seen.keys(), first_hit, d_min, player.center().distance_to(e.center()), int(player.melee.hp),
			air.state_name(), int(e.state), e._cd, int(e.mp)])
	e.ai_enabled = false
	await _wait(1.0)


## 高速格斗自检 · 飞剑对波（`-- --duel-shot --spark --spark-clash`）：和高手水平的陪练对三次 —— 不点 / 每秒点 5 下 / 每秒点 10 下，
## 打印交汇点随时间的位置、双方灵力、镜头换过哪些机位、谁赢，按机位截图 duel_sp_2x_clash_*（能量束、交汇光核、压制、终爆）
func _spark_clash() -> void:
	var air := player.air
	for mash: float in [0.0, 5.0, 10.0]:
		var tag := "sp_2%d_clash" % (0 if mash < 1.0 else (1 if mash < 7.0 else 2))
		rival.hp_max = 99999.0
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -26.0))
		rival.skill = 0.92
		rival.ai_enabled = true
		rival._cd = 99.0
		rival._shoot_cd = 99.0
		rival._dash_cd = 99.0
		rival._vanish_cd = 99.0
		_spark_setup(rival, 26.0, 12.0)
		air.demo_mash = mash
		await _wait(0.4)
		rival._start_volley(0.3)
		var t_w := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_w < 350:
			await get_tree().process_frame
		air.press_shot()
		var began: bool = await _wait_until(func() -> bool: return air.in_clash(), 3.0)
		var hp0: float = player.melee.hp
		var rhp: float = rival.hp
		var mp0 := player.mp
		var rmp: float = rival.mp
		var track: Array = []
		var shots := {}
		var tt := 0.0
		var next := 0.0
		var u_last := 0.5
		while air.in_clash() and tt < 12.0:
			tt += get_process_delta_time()
			u_last = air.clash_u()
			if tt >= next:
				next += 0.6
				track.append("%.2f" % u_last)
			var sh: int = air._clash_shot
			if not shots.has(sh) and air._clash_shot_t > 0.35:
				shots[sh] = true
				await _shot(DUEL + "%s_cam%d" % [tag, sh])
			await get_tree().process_frame
		for i in 4:
			await get_tree().process_frame
		await _shot(DUEL + "%s_boom" % tag)
		await _wait(0.25)
		await _shot(DUEL + "%s_after" % tag)
		print("[spark] 对波（每秒点 %d 下，对手水平 %.2f）：进入=%s 用时 %.1fs 交汇点 %s → 结局 %s；主角灵力 %d -> %d 对手灵力 %d -> %d；镜头机位 %s；主角气血 %d -> %d 对手掉血 %d 被轰飞=%s" % [
				int(mash), rival.skill, began, tt, " ".join(track), "主角赢" if u_last > 0.5 else "主角输", int(mp0), int(player.mp), int(rmp), int(rival.mp),
				shots.keys(), int(hp0), int(player.melee.hp), int(rhp - rival.hp), rival.is_launched()])
		air.demo_mash = 0.0
		await _wait(2.6)
		if player.dead:
			await _wait_until(func() -> bool: return not player.dead, 6.0)
			await _wait(0.6)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	# 贴身、贴地时触发：应先把两个人拉开到安全距离、抬到离地够高，再开始相持
	rival.demo_reset(Vector3(8.0, 1.2, 60.0))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._volley_cd = 99.0
	rival._shoot_cd = 99.0
	rival._dash_cd = 99.0
	_spark_setup(rival, 3.0, 9.0)
	air.demo_mash = 6.0
	await _wait(0.4)
	var d_was := player.center().distance_to(rival.center())
	var y_was := player.global_position.y
	var mp_was := player.mp
	var ok_c: bool = air.start_clash(rival)
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_23_clash_close_a")
	var u_mid := air.clash_u()
	var mp_mid := player.mp
	await _wait(0.7)
	await _shot(DUEL + "sp_23_clash_close_b")
	print("[spark] 贴身贴地触发对波：进入=%s 两人相距 %.1fm -> %.1fm（安全距离 %.0f）主角离地 %.1fm -> %.1fm 对手离地 %.1fm（下限 %.1f）；拉开期间交汇点 %.2f 灵力 %d -> %d" % [
			ok_c, d_was, player.center().distance_to(rival.center()), air.CLASH_SAFE, y_was, player.global_position.y, rival.global_position.y,
			air.CLASH_ALT, u_mid, int(mp_was), int(mp_mid)])
	await _wait_until(func() -> bool: return not air.in_clash(), 10.0)
	air.demo_mash = 0.0
	rival.skill = 0.8


## 高速格斗自检 · 投技 / 拳劲对拼 / 瞬身剑诀（`-- --duel-shot --spark --spark-moves [--touch]`），截图 duel_sp_3x_*：
##   投技：对护体的对手 摇杆后拉 + 攻 → 擒住、抡、甩飞；紧接着再抓（刚被摔过）应该抓空；对正在出手的对手也抓不住
##   对手的擒拿：主角举着护体被擒住 → 不点被甩出去；连点四下挣开
##   拳劲对拼：两边同时出手自然触发一次；另外直接开两场，不点（输）和每秒点 9 下（赢）
##   瞬身剑诀：瞬身之后按「剑」→ 贴脸一轮飞剑把对手轰飞
func _spark_moves() -> void:
	var AM := Player.AirMelee
	var air := player.air
	foe.hp_max = 99999.0
	rival.hp_max = 99999.0
	# ---- 投技 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	_spark_setup(foe, 3.0, 7.0)
	await _wait(0.5)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe.rig.play("f_guard")
	var fhp: float = foe.hp
	Input.action_press("move_back")
	await get_tree().process_frame
	var ready: bool = air.throw_ready()
	air.press_attack()
	var st0: String = air.state_name()
	var held: bool = await _wait_until(func() -> bool: return foe.state == AirFoe.S.GRABBED, 1.5)
	await _wait(0.3)
	await _shot(DUEL + "sp_30_throw_spin")
	Input.action_release("move_back")
	var thrown: bool = await _wait_until(func() -> bool: return foe.state == AirFoe.S.BLOWN, 2.0)
	var v_t: float = foe.velocity().length()
	await _wait(0.06)
	await _shot(DUEL + "sp_31_throw_release")
	print("[spark] 投技（对护体的对手 后拉 + 攻）：按钮提示「擒」=%s 出招「%s」擒住=%s 甩飞=%s 速度 %.0f m/s 对手掉血 %d 可追击=%s" % [ready, st0, held, thrown, v_t,
			int(fhp - foe.hp), air.chase_ready()])
	air.press_attack()
	await _wait(0.12)
	print("[spark] 甩出去后再按「攻」：主角「%s」追击次数 %d 离对手 %.1fm" % [air.state_name(), air._chase_n, player.center().distance_to(foe.global_position)])
	await _wait(2.4)
	_spark_setup(foe, 3.0, 7.0)
	foe._enter(AirFoe.S.GUARD, 8.0)
	foe._ungrab = 3.0
	Input.action_press("move_back")
	await get_tree().process_frame
	air.press_attack()
	await _wait(0.35)
	var again: bool = foe.state == AirFoe.S.GRABBED
	Input.action_release("move_back")
	await _wait(1.0)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -3.0))
	_spark_setup(foe, 3.0, 7.0)
	await _wait(0.4)
	foe.force_attack(false)
	Input.action_press("move_back")
	await get_tree().process_frame
	air.press_attack()
	await _wait(0.35)
	var vs_atk: bool = foe.state == AirFoe.S.GRABBED
	Input.action_release("move_back")
	print("[spark] 刚被摔过再抓：擒住=%s（应为 false）；对正在出手的对手：擒住=%s（应为 false）主角状态「%s」" % [again, vs_atk, air.state_name()])
	await _wait(1.8)
	# ---- 对手的擒拿 ----
	for taps: int in [0, 4]:
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		rival.ai_enabled = true
		rival._cd = 99.0
		rival._volley_cd = 99.0
		rival._shoot_cd = 99.0
		rival._dash_cd = 99.0
		rival._vanish_cd = 99.0
		_spark_setup(rival, 2.8, 7.0)
		await _wait(0.5)
		air.press_guard()
		await _wait(0.3)
		rival._begin_grab()
		var php: float = player.melee.hp
		var caught: bool = await _wait_until(func() -> bool: return _air_state() == AM.A.GRABBED, 2.0)
		if taps == 0:
			await _wait(0.2)
			await _shot(DUEL + "sp_32_grabbed")
		for i in taps:
			await _wait(0.08)
			air.press_attack()
		await _wait_until(func() -> bool: return _air_state() != AM.A.GRABBED, 2.0)
		var st_g: String = air.state_name()
		air.release_guard()
		await _wait(0.3)
		print("[spark] 对手擒拿（主角举着护体）连点 %d 下：被擒=%s 之后主角「%s」气血 %d -> %d 对手状态 %s" % [taps, caught, st_g, int(php), int(player.melee.hp), rival.state_name()])
		await _wait(2.2)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	# ---- 拳劲对拼 ----
	rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
	rival.ai_enabled = true
	rival._cd = 99.0
	rival._vanish_cd = 99.0
	rival.no_react = true
	_spark_setup(rival, 2.8, 8.0)
	air._brawl_cd = 0.0
	await _wait(0.5)
	rival.force_attack(false)
	await _wait_until(func() -> bool: return rival.state == AirFoe.S.STRIKE, 2.0)
	air.press_attack()
	var nat: bool = await _wait_until(func() -> bool: return air.in_brawl(), 0.6)
	air.demo_mash = 9.0
	print("[spark] 两边同时出手：自然进入拳劲对拼=%s" % nat)
	if nat:
		# 2026-11-25 开场的时停：停住的半拍里截一张（空间波动 + 小光晕，两个人定着），放开的那一下再截一张
		await _wait(0.14)
		var frozen_mid: bool = air._brawl_intro and Combat.frozen()
		await _shot(DUEL + "sp_33_brawl_0a")
		var t_in := Time.get_ticks_msec()
		await _wait_until(func() -> bool: return not air._brawl_intro, 1.0)
		for i in 2:
			await get_tree().process_frame
		await _shot(DUEL + "sp_33_brawl_0b")
		print("[spark] 对拼开场时停：停住的半拍里还定着=%s，放开后出拳数 %d（截图时），时停设定 %.2fs" % [frozen_mid, air._brawl_n, Player.AirMelee.BRAWL_FREEZE])
		# 第一次换位：冲到一半截一张（残影、拖线、速度线），冲到位对撞那一下再截一张（空间波动、碎裂）
		var hops := [0]
		var was_mv := [false]
		var cnt := func() -> void:
			var mv: bool = air._brawl_mv >= 0.0
			if mv and not was_mv[0]:
				hops[0] = int(hops[0]) + 1
			was_mv[0] = mv
		get_tree().process_frame.connect(cnt)
		await _wait_until(func() -> bool: return air._brawl_mv >= 0.05, 1.5)
		var mid_c: Vector3 = air._brawl_c
		await _shot(DUEL + "sp_33_brawl_a")
		await _wait_until(func() -> bool: return air._brawl_mv < 0.0, 0.5)
		for i in 3:
			await get_tree().process_frame
		await _shot(DUEL + "sp_33_brawl_b")
		print("[spark] 对拼换位：冲刺全程 %.2fs 路程 %.1fm（合 %.0f m/s）；截图时冲到 %.1fm 处；空间扭曲强度 %.3f" % [Player.AirMelee.BRAWL_MOVE_T,
				air._brawl_from.distance_to(air._brawl_to), air._brawl_from.distance_to(air._brawl_to) / Player.AirMelee.BRAWL_MOVE_T,
				air._brawl_from.distance_to(mid_c), Vfx.warp_k])
		await _wait(0.25)
		await _shot(DUEL + "sp_33_brawl_c")
		await _wait_until(func() -> bool: return not air.in_brawl(), 5.0)
		get_tree().process_frame.disconnect(cnt)
		print("[spark] 这一场对拼一共换位 %d 次" % int(hops[0]))
		await _wait(0.1)
		await _shot(DUEL + "sp_34_brawl_end")
		print("[spark] 对拼（每秒点 9 下）：优势条 %.2f 对手被打飞=%s 可追击=%s" % [air.brawl_u(), rival.is_launched(), air.chase_ready()])
	air.demo_mash = 0.0
	await _wait(2.5)
	for mash: float in [0.0, 9.0]:
		rival.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.8))
		rival.ai_enabled = true
		rival._cd = 99.0
		rival.no_react = true
		_spark_setup(rival, 2.8, 8.0)
		await _wait(0.4)
		air.demo_mash = mash
		var p0 := player.global_position
		air._start_brawl(rival)
		var far := 0.0
		var tb := 0.0
		while air.in_brawl() and tb < 6.0:
			tb += get_process_delta_time()
			far = maxf(far, player.global_position.distance_to(p0))
			await get_tree().process_frame
		await _wait(0.15)
		print("[spark] 直接开一场对拼（每秒点 %d 下）：用时 %.1fs 优势条 %.2f → %s；期间最远闪到 %.1fm 外；主角「%s」气血 %d 对手被打飞=%s" % [int(mash), tb, air.brawl_u(),
				"主角赢" if air.brawl_u() >= 0.5 else "主角输", far, air.state_name(), int(player.melee.hp), rival.is_launched()])
		air.demo_mash = 0.0
		await _wait(2.5)
		if player.dead:
			await _wait_until(func() -> bool: return not player.dead, 6.0)
			await _wait(0.6)
		if player.st != Player.St.AIR:
			player.take_air()
			await _wait(0.9)
	rival.no_react = false
	# ---- 瞬身剑诀 ----（先把陪练请走，免得它在旁边插手）
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(34.0, 0.0, 34.0))
	await _wait(0.5)
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -2.6))
	_spark_setup(foe, 2.6, 7.0)
	await _wait(0.6)
	foe.force_attack(false)
	await _wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	print("[spark] （瞬身剑诀前）主角 %s「%s」陨落=%s 灵力 %d 对手 %s 离判定 %.2fs 相距 %.1fm" % [player.state_text(), air.state_name(), player.dead, int(player.mp),
			foe.state_name(), foe.time_to_hit(), player.center().distance_to(foe.global_position)])
	var van: bool = air.try_vanish_press()
	var mp0 := player.mp
	fhp = foe.hp
	await get_tree().process_frame
	air.press_shot()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_35_counter_blast")
	await _wait(0.4)
	print("[spark] 瞬身=%s 之后按「剑」：对手被轰飞=%s 掉血 %d 灵力 %d -> %d" % [van, foe.is_launched(), int(fhp - foe.hp), int(mp0), int(player.mp)])
	await _wait(1.0)


## 自检用：把对手摆到主角前方 dist 米、离地 h 米，一记重手往下打，等它砸进地里。返回砸没砸实
func _otg_slam(e: AirFoe, dist: float, h: float) -> bool:
	var air := player.air
	e.demo_reset(player.global_position + Vector3(0.0, 0.0, -dist))
	_spark_setup(e, dist, 8.0)
	player.global_position.y = h
	e.global_position.y = h
	await _wait(0.4)
	air._launched = e
	e.air_hit(player, {"dmg": 6.0, "dir": Vector3(0.0, -1.0, -0.15).normalized(), "kb": 36.0, "stun": 1.0, "launch": "down", "heavy": true,
			"burst": true, "contact": e.center()})
	return await _wait_until(func() -> bool: return e.is_downed(), 2.5)


## 高速格斗自检 · 坠地追击 / 弹开气弹（`-- --duel-shot --spark --spark-otg [--touch]`），截图 duel_sp_5x_*：
##   坠星踏：把对手砸进地里 → 「攻」提示变「踏」→ 按下去俯冲踩实；同一次坠地不能补第二发；对手之后照常起身
##   剑雨灌顶：再砸一次 → 按「剑」，飞剑从坑上空插下去、最后一波炸开，耗灵力
##   弹开气弹：举着护体吃三发气弹（不掉血、耗灵力少）；不举护体、气弹快到时按「攻」抽回去打中对手；身边没有气弹时按「攻」照常出拳
func _spark_otg() -> void:
	var air := player.air
	cam.lock_turn = true          # 和实际游玩一样：镜头自己转向锁定的对手（砸下去之后要能看见坑）
	foe.hp_max = 99999.0
	foe.ai_enabled = false
	rival.ai_enabled = false
	rival.demo_reset(player.global_position + Vector3(50.0, 0.0, 50.0))
	var events := {}
	var on_ev := func(kind: String, _info: Dictionary) -> void:
		events[kind] = int(events.get(kind, 0)) + 1
	player.melee.combat_event.connect(on_ev)
	# ---- 坠星踏 ----
	var down: bool = await _otg_slam(foe, 6.0, 9.0)
	await get_tree().process_frame
	var ready: bool = air.otg_ready()
	var fhp: float = foe.hp
	var p_far := player.global_position
	air.press_attack()
	var st0: String = air.state_name()
	await _wait(0.07)
	await _shot(DUEL + "sp_50_stomp_dive")
	await _wait_until(func() -> bool: return air._stomp_ph == 1, 1.0)
	for i in 2:
		await get_tree().process_frame
	await _shot(DUEL + "sp_51_stomp_land")
	var again: bool = air.otg_ready()
	print("[spark] 坠星踏：对手砸进地里=%s 按钮提示「踏」=%s 出招「%s」；对手掉血 %d；主角从 %.0fm 外落到离对手 %.1fm；同一次坠地还能再补=%s（应为 false）" % [down, ready, st0,
			int(fhp - foe.hp), p_far.distance_to(foe.global_position), player.global_position.distance_to(foe.global_position), again])
	await _wait(0.5)
	await _shot(DUEL + "sp_52_stomp_after")
	await _wait(1.2)
	print("[spark] 　　踏完 1.7 秒后：对手状态 %s（应已起身）主角「%s」离地 %.1fm" % [foe.state_name(), air.state_name(), player.global_position.y])
	# ---- 剑雨灌顶 ----
	await _wait(1.0)
	down = await _otg_slam(foe, 6.0, 9.0)
	await get_tree().process_frame
	ready = air.otg_ready()
	fhp = foe.hp
	var mp0 := player.mp
	air.press_shot()
	await _wait(0.38)
	await _shot(DUEL + "sp_53_rain")
	await _wait_until(func() -> bool: return air._rain_t < 0.0, 1.5)
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_54_rain_land")
	print("[spark] 剑雨灌顶：对手砸进地里=%s 可补=%s；对手掉血 %d；灵力 %d -> %d；主角仍在空中 %.1fm 高" % [down, ready, int(fhp - foe.hp), int(mp0), int(player.mp),
			player.global_position.y])
	await _wait(2.4)
	# ---- 弹开气弹：护体中单手拨开 ----
	foe.demo_reset(player.global_position + Vector3(0.0, 0.0, -13.0))
	_spark_setup(foe, 13.0, 7.5)
	await _wait(0.5)
	events.clear()
	var php: float = player.melee.hp
	mp0 = player.mp
	air.press_guard()
	await _wait(0.4)       # 过了「刚按下护体 = 瞬身」的那一小段
	for i in 3:
		foe._fire_bolt(player.center())
		await _wait_until(func() -> bool: return foe._bolts.is_empty(), 1.5)
		if i == 1:
			await _shot(DUEL + "sp_55_swat_guard")
		await _wait(0.12)
	print("[spark] 护体中吃三发气弹：单手拨开 %d 次，气血 %d -> %d（应不掉），灵力 %d -> %d（一发耗 %d，硬挡是 6）" % [int(events.get("air_swat", 0)), int(php),
			int(player.melee.hp), int(mp0), int(player.mp), int(Player.AirMelee.Moves.SWAT_MP)])
	air.release_guard()
	await _wait(0.5)
	# ---- 弹开气弹：快打到时按「攻」抽回去 ----
	events.clear()
	fhp = foe.hp
	php = player.melee.hp
	foe._fire_bolt(player.center())
	var early: bool = air.swat_cue()
	await _wait_until(func() -> bool: return foe.bolt_eta(player.center()) <= 0.2, 1.5)
	var cue: bool = air.swat_cue()
	air.press_attack()
	var st1: String = air.state_name()
	for i in 3:
		await get_tree().process_frame
	await _shot(DUEL + "sp_56_swat_back")
	await _wait_until(func() -> bool: return foe._bolts.is_empty(), 1.5)
	await _wait(0.1)
	print("[spark] 气弹快到时按「攻」：刚发出来时提示=%s（应为 false）快到时提示「弹」=%s 抽回 %d 次，主角状态「%s」（没有冲出去出拳）气血 %d -> %d；对手掉血 %d 状态 %s" % [early, cue,
			int(events.get("air_swat", 0)), st1, int(php), int(player.melee.hp), int(fhp - foe.hp), foe.state_name()])
	await _wait(1.0)
	events.clear()
	air.press_attack()
	await _wait(0.15)
	print("[spark] 身边没有气弹时按「攻」：主角「%s」（照常出手），弹开 %d 次" % [air.state_name(), int(events.get("air_swat", 0))])
	player.melee.combat_event.disconnect(on_ev)
	await _wait(1.0)


## 逐境界量一招：start 出招，之后 secs 秒里记对手被打出去的最大速度 / 飞了多远、顿帧、镜头震动、空间扭曲的峰值、特效根下新冒出来的节点数
func _tier_measure(e: Node3D, start: Callable, secs: float) -> Dictionary:
	var added := [0]
	var on_add := func(n: Node) -> void:
		if n.get_parent() == Vfx.root:
			added[0] = int(added[0]) + 1
	get_tree().node_added.connect(on_add)
	var p0: Vector3 = e.global_position
	var out := {"spd": 0.0, "stop": 0.0, "trauma": 0.0, "warp": 0.0, "far": 0.0, "vfx": 0}
	start.call()
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		if e.has_method("velocity"):
			out["spd"] = maxf(float(out["spd"]), (e.call("velocity") as Vector3).length())
		out["stop"] = maxf(float(out["stop"]), Combat._stop)
		out["trauma"] = maxf(float(out["trauma"]), cam._trauma)
		out["warp"] = maxf(float(out["warp"]), Vfx.warp_k)
		out["far"] = maxf(float(out["far"]), e.global_position.distance_to(p0))
	get_tree().node_added.disconnect(on_add)
	out["vfx"] = int(added[0])
	return out


func _home() -> void:
	player.force_ground()
	player.global_position = Vector3(0, 0.1, 0)


# ---------- 剑冢 Boss 空战自检（-- --boss-test） ----------


const BOSS_SHOT := "boss_"


## 有渲染才截图（--headless 下只跑逻辑、打印）
func _boss_shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _shot(BOSS_SHOT + tag)


func _boss_walk_in() -> bool:
	var to := _ba().center() - player.global_position
	cam.snap(atan2(-to.x, -to.z), -0.1, 6.5)
	Input.action_press("move_forward")
	var ok: bool = await _wait_until(func() -> bool: return _ba().active(), 12.0)
	Input.action_release("move_forward")
	return ok


func _boss_watch(tag: String, sec: float) -> void:
	var peak := 0
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		peak = maxi(peak, _ba().bullets.count())
		_ba().hp = maxf(_ba().hp, 40.0)  # 自检不让主角倒下
	print("[boss-test] %s：%.1fs 内同屏弹数峰值 %d，当前 %d，主角中弹 %d 次，护体 %d" % [
		tag, sec, peak, _ba().bullets.count(), _ba().hits, int(_ba().hp)])


func _run_boss_test() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	swords.auto_attack = false
	player.set_realm(0, false)
	await _wait(0.8)
	var b := _ba().boss
	print("[boss-test] Boss：%s · %s（%s）血量 %d，剑冢中心 %s，状态 %d" % [
		BossArena.Boss.TITLE, BossArena.Boss.NAME, BossArena.Boss.RANK, int(b.max_hp), _ba().center(), b.state])

	# 0. 沉睡：入口处看立在剑冢正中的方块魔像
	player.force_ground()
	player.global_position = _ba().entrance()
	var to0 := _ba().center() - player.global_position
	cam.snap(atan2(-to0.x, -to0.z), 0.22, 9.0)
	await _wait(0.6)
	await _boss_shot("00_dormant")

	# 1. 炼气从入口走进赤线：自动压境元婴、切空战、镜头锁定、Boss 开场
	var ok := await _boss_walk_in()
	print("[boss-test] 走进赤线自动开战=%s 境界=%s 状态=%s 镜头锁定=%s" % [
		ok, player.realm["name"], player.state_text(), cam.lock == b])
	await _wait(1.6)
	await _boss_shot("01_intro_roar")
	await _wait(1.3)
	print("[boss-test] 首次开战登场题名=%s" % _ba().ui._banner.visible)
	await _boss_shot("01b_name")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 5.0)
	print("[boss-test] 开场结束，进入战斗=%s 镜头距离目标 %.1f" % [b.state == BossArena.Boss.S.FIGHT, cam.lock_zoom])

	# 2. 一阶：看一会儿弹幕（主角不动挨打，确认判定生效）
	await _boss_watch("一阶 " + b.phase_title(), 4.0)
	await _boss_shot("02_phase1")
	var tgt: Array = player.caster._pick()
	print("[boss-test] 空战法术自动索敌到 Boss=%s" % [tgt[0] == b])
	# 2b. 真打：元婴空战法术三段连按 4 秒（不走作弊伤害），看 Boss 掉血、估算整场用时
	var hp0 := b.hp
	var tt := 0.0
	while tt < 4.0:
		player.caster.press_attack()
		await _wait(0.2)
		tt += 0.2
		_ba().hp = maxf(_ba().hp, 40.0)
	await _wait(0.8)
	var dps := (hp0 - b.hp) / 4.8
	print("[boss-test] 法术真打 4s：Boss 血量 %d -> %d（约 %d/s，三段连按满血打完约 %ds，不算转阶段）" % [
		int(hp0), int(b.hp), int(dps), int(b.max_hp / maxf(dps, 1.0))])

	# 3. 护体打空 → 败 → 送回入口 → 再走进来重开
	_ba().hp = 5.0
	_ba()._iframe = 0.0
	_ba()._on_bullet_hit(player.center(), Vector3.FORWARD, 10.0)
	print("[boss-test] 护体打空：战况=%d Boss 状态=%d" % [_ba().state, b.state])
	await _wait(3.2)
	print("[boss-test] 送回入口：离剑冢中心 %.1fm（赤线 %.0fm）战况=%d" % [
		Vector2(player.global_position.x - _ba().center().x, player.global_position.z - _ba().center().z).length(),
		BossArena.TRIGGER_R, _ba().state])
	ok = await _boss_walk_in()
	print("[boss-test] 再次走进赤线重开=%s" % ok)
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 6.0)
	print("[boss-test] 再次开战不再题名=%s" % (not _ba().ui._banner.visible))

	# 4. 打到 70%：转二阶
	var dir := Vector3.FORWARD
	b.take_hit(b.max_hp * 0.5, dir, Color.WHITE)
	print("[boss-test] 一刀打掉 50%%：血量 %.0f%%（阶段闸门 70%%），状态=%d" % [b.hp_ratio() * 100.0, b.state])
	await _wait(1.0)
	await _boss_shot("03_shift")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT, 5.0)
	await _boss_watch("二阶 " + b.phase_title(), 5.0)
	await _boss_shot("04_phase2")

	# 5. 打到 35%：转三阶
	b.take_hit(b.max_hp * 0.4, dir, Color.WHITE)
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.FIGHT and b.phase == 2, 6.0)
	await _boss_watch("三阶 " + b.phase_title(), 6.0)
	await _boss_shot("05_phase3")

	# 6. 每一招单独放一遍，确认都能跑
	for p: String in ["fan", "ring", "swords", "orbs", "spiral", "curve", "wall", "rose"]:
		var n0: int = _ba().bullets.count()
		var dur: float = b._cast(p)
		await _boss_watch("招式 %s（时长 %.1fs，出手前 %d 颗）" % [p, dur, n0], minf(dur, 2.0))
		await _boss_shot("06_" + p)

	# 7. 击败：碎裂、伏诛、HUD 大字；之后重新凝聚
	b.take_hit(b.max_hp, dir, Color.WHITE)
	print("[boss-test] 致命一击：Boss 状态=%d 可索敌=%s 弹幕清屏中 %d" % [b.state, b.alive, _ba().bullets.count()])
	await _wait(1.2)
	await _boss_shot("07_dying")
	await _wait_until(func() -> bool: return b.state == BossArena.Boss.S.DEAD, 6.0)
	await _boss_shot("08_shatter")
	print("[boss-test] 击败：Boss 状态=%d 战况=%d（3=胜）镜头锁定=%s" % [b.state, _ba().state, cam.lock != null])
	await _wait(2.5)
	print("[boss-test] 击败 2.5s 后：镜头锁定=%s 弹数 %d" % [cam.lock != null, _ba().bullets.count()])
	get_tree().quit()


# ---------- legacy 老大厅的靶子（木人桩 / 刀客 / 空战对手；原 main.gd _spawn_*） ----------
func _enemy(pos: Vector3, kind: int) -> void:
	var e := EnemyDummy.new()
	e.kind = kind
	e.position = pos
	_hall_root.add_child(e)


func _spawn_enemies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# 地面一圈
	for i in 10:
		var a := TAU * i / 10.0 + 0.3
		var r := rng.randf_range(8.0, 15.0)
		_enemy(Vector3(cos(a) * r, 0, sin(a) * r - 4.0), 0)
	# 近处浮空
	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, 38.0)
		_enemy(Vector3(cos(a) * r, rng.randf_range(5.0, 32.0), sin(a) * r), 1)
	# 巡游
	_enemy(Vector3(0, 2.0, -24.0), 2)
	_enemy(Vector3(18, 12.0, -6.0), 2)
	_enemy(Vector3(-18, 8.0, 6.0), 2)
	# 长廊上空：空战靶
	var z := 60.0
	while z <= 660.0:
		_enemy(Vector3(rng.randf_range(-14.0, 14.0), rng.randf_range(15.0, 60.0), -z), 1)
		_enemy(Vector3(rng.randf_range(-14.0, 14.0), rng.randf_range(15.0, 60.0), -z - 20.0), 1)
		z += 60.0


## 空战对手：出生点左前方半空一个不还手的陪练木人；右前方远处高空一个会追打、放剑气的魔修
func _spawn_air_foes() -> void:
	sandbag = _air_foe(Vector3(-9.0, 7.0, -13.0), "陪练木人", false, 1, 1500.0)
	foe = _air_foe(Vector3(20.0, 11.0, -34.0), "魔修·厉无咎", true, 0, 900.0)
	# 真人陪练：打法照着真人玩家来（连段、击飞追击、瞬身反打、对波），在出生点正后方的半空
	rival = _air_foe(Vector3(6.0, 9.0, 26.0), "陪练·青禾", true, 2, 1600.0)
	rival.pro = true
	rival.qi = Color(0.3, 0.95, 0.85)


func _air_foe(pos: Vector3, nm: String, ai: bool, style: int, hp: float) -> AirFoe:
	var e := AirFoe.new()
	e.player = player
	e.display_name = nm
	e.ai_enabled = ai
	e.style = style
	e.hp_max = hp
	e.position = pos
	_hall_root.add_child(e)
	return e


## 刀客：出生点正前方一个（走两步就会迎上来），右前方远一点再放一个，默认一对一
func _spawn_duelists() -> void:
	duelist = _duelist(Vector3(0, 0, -10.0), "刀客")
	_duelist(Vector3(10.0, 0, -17.0), "刀客·二")


func _duelist(pos: Vector3, nm: String) -> Swordsman:
	var e := Swordsman.new()
	e.player = player
	e.display_name = nm
	e.home_yaw = PI
	e.position = pos
	_hall_root.add_child(e)
	return e
