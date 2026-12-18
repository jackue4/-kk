extends "res://_tasks/sword_god/sg_selftest.gd"
## 录屏用的自动对打（`-- --sg=demo`，由 sg_selftest 转过来）：开窗口 → 等你按空格 → 完整打一场（登场 → 三阶段 → 大招 → 击败）。
## 和 skill 读数脚本的区别：只发真按键（含重击打飞名剑、踩点格挡瞬身）、不补血（倒下走正常的重来流程）、镜头用游戏自己的锁定 + 平滑转头。
##   --auto 不等空格直接开打，打完退出（自己试跑用）   --shots --log=<秒> 定时截图
## 故意不写 class_name。

const NAMES := {"th3": "三连闪", "thrust": "直线突刺", "sky": "升雷下砸", "slam": "崩山（红招）", "sweep": "横扫", "whirl": "旋转追人", "cres": "月牙剑气", "full": "满月圆环",
	"fade": "后撤斩", "flurry": "六连斩（最后一下红招）", "exec": "看线斩", "cross": "十字剑气 + 掷剑", "cnt": "反斩", "swap": "换剑", "call": "召剑", "rain": "召剑雨", "stagger": "踉跄",
	"comet": "彗星连珠", "lattice": "剑阵墙", "wheel": "飞轮", "rdash": "裂步追斩", "sever": "大招 · 断世三斩", "rift": "大招 · 裂隙天坠"}
const HOW := {"comet": "金圈缩到底点攻击，弹回去", "cres": "金圈缩到底点攻击，弹回去", "wheel": "弹回去，或横着闪", "lattice": "找缝钻过去", "sever": "看红线，斩落那一刻横着瞬移", "rift": "裂缝里伸剑前有红线，缩到底瞬移；最后跑出大红圈"}
const KEYS := {"move_forward": "W", "move_back": "S", "move_left": "A", "attack": "攻击", "guard": "格挡", "sprint": "闪 Shift", "burst": "E", "skill_next": "Z", "summon": "Q"}

var _lab: Label = null
var _say := ""
var _lit := {}
var _dt := 0.016
var _nvan := 0
var _nlog := 0
var _climb := false
var _re := 0.0

const AIR_GUARD := 5                  # air_melee.gd 的 A.GUARD


func _process(d: float) -> void:
	_dt = minf(d, 0.05)
	if player != null and not player.dead:
		var h := float(player.melee.hp)
		_lost += maxf(_hp_last - h, 0.0)
		_hp_last = h
	for k: String in _lit.keys():
		_lit[k] = 0.35 if bool(_keys.get(k, false)) else float(_lit[k]) - d
		if float(_lit[k]) <= 0.0:
			_lit.erase(k)
	if _lab != null and _say != "":
		var ks := PackedStringArray()
		for k: String in KEYS:
			if _lit.has(k):
				ks.append(str(KEYS[k]))
		_lab.text = _say + "\n按键  " + "  ".join(ks)


func _key(a: String, down: bool) -> void:
	super(a, down)
	if down:
		_lit[a] = 0.35


## 像人转鼠标一样平滑地转。只帮着转左右；上下交给游戏自己的锁定（脚本硬抬头会把镜头压进地里、贴到主角后脑勺上）
func _look(v: Vector3) -> void:
	var e := 1.0 - exp(-4.0 * _dt)
	if Vector2(v.x, v.z).length() > 2.5:
		cam.yaw = lerp_angle(cam.yaw, atan2(-v.x, -v.z), e)
	if _climb:
		cam.pitch = lerpf(cam.pitch, clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.9, 0.75), e)


## 按住格挡。在别的动作里按下去游戏不认，所以没进护体就松开再按
func _guard_on(on: bool) -> void:
	if not on:
		_key("guard", false)
		return
	_re -= _dt
	if bool(_keys.get("guard", false)) and int(player.air.get("state")) != AIR_GUARD and _re <= 0.0:
		_re = 0.12
		_key("guard", false)
		return
	_key("guard", true)


## 冲剑：先升到剑面上方，再贴着剑面往剑柄冲，快到了就打
func _climb_bot(u: Node, ready: bool) -> void:
	var tip: Vector3 = u.get("tip")
	var up: Vector3 = u.get("up_dir")
	var nrm: Vector3 = u.get("nrm")
	var pc := player.center()
	var bp: Vector3 = boss.call("aim_point")
	if player.st == Player.St.GROUND and (pc - tip).dot(nrm) < 0.5 and (pc - tip).dot(up) > 20.0:
		player.enter_air_combat()
	var s := maxf((pc - tip).dot(up), 18.0)
	var to := tip + up * (s + 12.0) + nrm * 6.0 - pc
	if bp.distance_to(pc) < 20.0:
		to = bp - pc
	_look(to)
	_key("move_back", false)
	_key("move_left", false)
	_key("guard", false)
	_key("move_forward", not ready or bp.distance_to(pc) > 5.0)
	if ready and bp.distance_to(pc) < 9.0 and Engine.get_process_frames() % 14 == 0:
		_tap("attack")


func _label() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 120
	add_child(cl)
	_lab = Label.new()
	_lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lab.offset_left = 28.0
	_lab.offset_top = 150.0
	_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dir.get("font") != null:
		_lab.add_theme_font_override("font", dir.get("font"))
	_lab.add_theme_font_size_override("font_size", 24)
	_lab.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12))
	_lab.add_theme_constant_override("outline_size", 7)
	cl.add_child(_lab)


func _run() -> void:
	m = dir.get("main")
	player = dir.get("player")
	cam = dir.get("cam")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			_arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if a.contains("=") else "1"
	_tag = str(_arg.get("tag", "demo")) + "_"
	_heal = false
	_hold = false
	while bool(m.get("_switching")):
		await get_tree().process_frame
	cam.capture_mouse = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_label()
	await _secs(1.5)
	if not _arg.has("auto"):
		_lab.add_theme_font_size_override("font_size", 34)
		_lab.text = "自动对打演示 · 葬神剑主\n开始录屏后，点一下这个窗口，按【空格】开打\n打完会显示成绩，全程不用碰键盘鼠标"
		while not Input.is_physical_key_pressed(KEY_SPACE):
			await get_tree().process_frame
		while Input.is_physical_key_pressed(KEY_SPACE):
			await get_tree().process_frame
		_lab.add_theme_font_size_override("font_size", 24)
	_lab.text = ""
	var tries := 0
	var t0 := Time.get_ticks_msec()
	while true:
		tries += 1
		_say = ""
		_lab.text = ""
		dir.call("start")
		boss = dir.get("boss")
		if tries > 1 or _arg.has("skip"):
			dir.call("_skip_intro")
		await _fight_on()
		if _arg.has("ult"):                          # 试大招用：从二阶末尾打起
			_to_phase(1)
			boss.set("hp", float(boss.get("max_hp")) * 0.35)
		var won := await _fight()
		_free_keys()
		print("[sg] 第 %d 次：%s" % [tries, "赢" if won else "倒下"])
		if won:
			break
		if _arg.has("auto") and tries >= 4:
			break
		_say = ""
		_lab.text = "倒下了，等复活后再来"
		while player.dead or int(dir.get("state")) != 0 or bool(dir.get("_reviving")):
			await get_tree().process_frame
		await _secs(2.0)
	_say = ""
	_lab.text = ""
	var line := "共 %d 秒，第 %d 次打过；挨了 %d 点伤害，倒下 %d 次\n瞬身反击 %d 次，点弹反 %d 次，瞬移躲招 %d 次" % [(Time.get_ticks_msec() - t0) / 1000, tries, int(_lost), tries - 1, _nvan, int(_rx["back"]), int(_rx["red"])]
	print("[sg] ", line.replace("\n", "；"))
	if _arg.has("shots"):
		for i in 4:
			await _secs(1.2)
			await _snap("win_%d" % i)
	else:
		await _secs(7.0)
	_lab.text = "自动对打结束\n" + line
	if _arg.has("auto"):
		await _secs(1.0)
		await _snap("end")
		get_tree().quit()


## 打一场。true = 打赢
func _fight() -> bool:
	player.enter_air_combat()
	_hp_last = float(player.melee.hp)
	var h0 := float(boss.get("max_hp"))
	var t := 0.0
	var mark := 0.0
	var next := 0.0
	var sk_t := 3.0
	var sk_i := 0
	var cnt_t := 0.0
	var open_seen := 0.0
	var blade_t := 7.0
	var blade := ""
	var blade_to := 0.0
	var charge := -1.0
	var strafe := 0.0
	while is_instance_valid(boss) and int(dir.get("state")) == 2:
		await get_tree().process_frame
		if not is_instance_valid(boss) or int(dir.get("state")) != 2:
			break
		var dt := minf(get_process_delta_time(), 0.1)
		t += dt
		if _arg.has("dbg") and (dir.get("log_hits") as Array).size() != _nlog:
			_nlog = (dir.get("log_hits") as Array).size()
			print("[sg]   挨到 %s → %s，反击窗口 %s" % [str(boss.get("atk")), str((dir.get("log_hits") as Array).back()), str(player.air.call("counter_ready"))])
		if t >= mark:
			mark += _f("log", 10.0)
			print("[sg] · %3.0f 秒 阶段 %d 血 %.1f%% 我 %.0f 挨 %.0f 手里 %s %s" % [t, int(boss.get("phase")) + 1, 100.0 * float(boss.get("hp")) / h0, float(player.melee.hp), _lost, str(boss.get("sword")), str(boss.get("stats2"))])
			if _arg.has("dbg"):
				var b3: Vector3 = boss.call("aim_point")
				print("[sg]   位置 我 %s 它 %s 地面 %.0f 离中心 %.0f 俯仰 %.2f 镜头距主角 %.1f 在楼里 %s" % [player.global_position.snapped(Vector3.ONE), b3.snapped(Vector3.ONE), float(boss.call("_gy", b3.x, b3.z)), b3.distance_to(dir.get("center")), cam.pitch, cam.cam.global_position.distance_to(player.center()), str(boss.call("_solid", boss.global_position))])
			if _arg.has("shots"):
				await _snap("%03d" % int(t))
		if player.dead:
			_free_keys()
			_say = ""
			continue
		var st := int(boss.get("state"))
		if st == int(BkBoss.S.ULT):
			var u: Node = boss.get("ult")
			_climb = true
			_say = "大招：万剑合一"
			if int(u.get("st")) >= 3:
				_say = "踩着剑身冲上去！" if int(u.get("st")) == 3 else "到剑柄了 → 对斩"
				_climb_bot(u, int(u.get("st")) == 4)
				if _arg.has("dbg") and Engine.get_process_frames() % 60 == 0:
					print("[sg]   冲剑 st %d 我 %s 状态 %d 速 %.1f 剑尖 %s 朝 %s 法 %s 剩 %.0f" % [int(u.get("st")), player.global_position.snapped(Vector3.ONE), player.st, player.velocity.length(), (u.get("tip") as Vector3).snapped(Vector3.ONE), (u.get("up_dir") as Vector3).snapped(Vector3.ONE * 0.01), (u.get("nrm") as Vector3).snapped(Vector3.ONE * 0.01), float(boss.get("ult_left"))])
			else:
				_free_keys()
			continue
		_climb = false
		if st == int(BkBoss.S.SHIFT) or st == int(BkBoss.S.DYING):
			_free_keys()
			_say = "转阶段，拉开等它" if st == int(BkBoss.S.SHIFT) else ""
			charge = -1.0
			blade = ""
			continue
		if player.st == Player.St.GROUND:
			player.enter_air_combat()
		next -= dt
		sk_t -= dt
		blade_t -= dt
		cnt_t -= dt
		strafe += dt
		var bp: Vector3 = boss.call("aim_point")
		var v := bp - player.center()
		var d := v.length()
		var air: Node = player.air
		var down := st == int(BkBoss.S.DOWN)
		var weak := float(boss.get("open_t")) > 0.12 or str(boss.get("sub")) == "swap" or down
		open_seen = open_seen + dt if weak else 0.0
		# ---- 打飞一柄插着的剑：飞到跟前，长按攻击蓄力，松手 ----
		if blade != "":
			blade_to -= dt
			var bl: Node3D = (boss.get("blades") as Dictionary)[blade]
			var atk_now := st == int(BkBoss.S.ATTACK) and not weak and d < 11.0
			if blade_to <= 0.0 or not bool(bl.call("planted")) or down or atk_now:
				blade = ""
				charge = -1.0
				_key("attack", false)
				blade_t = 8.0
				continue
			var bv := (bl.call("mid") as Vector3) - player.center()
			_look(bv)
			_key("guard", false)
			_key("move_back", false)
			_key("move_left", false)
			_key("move_forward", bv.length() > 3.2)
			_say = "旁边有把名剑 → 长按攻击，把它打飞掷过去"
			if bv.length() < 4.2 and charge < 0.0:
				charge = 0.0
			if charge >= 0.0:
				charge += dt
				_key("attack", charge < 0.62)
				if charge > 1.5:
					charge = -1.0
			continue
		_look(v)
		# ---- 破绽：冲上去打 ----
		if weak and open_seen > 0.18:
			_say = "它倒地了 → 全力输出" if down else ("它空手换剑（伤害加倍）→ 冲上去打断" if str(boss.get("sub")) == "swap" else "收招破绽 → 上去打一套")
			_key("guard", false)
			_key("move_back", false)
			_key("move_left", false)
			_key("move_forward", d > 2.6)
			if next <= 0.0:
				next = 0.16
				_tap("attack")
			if down and sk_t <= 0.0:
				sk_t = 0.9
				sk_i += 1
				_tap(["burst", "skill_next", "summon"][sk_i % 3])
			continue
		var atk := st == int(BkBoss.S.ATTACK) and not weak
		if atk:
			var nm := str(boss.get("atk"))
			_say = "它出「%s」→ %s" % [str(NAMES.get(nm, nm)), str(HOW.get(nm, "红圈缩到底的一刻：瞬移 / 点防御"))]
			if bool(air.call("counter_ready")):          # 瞬身绕到背后了：反击
				_say = "绕到背后了 → 反击"
				_key("guard", false)
				if cnt_t <= 0.0:
					cnt_t = 0.5
					_nvan += 1
					_tap("attack")
				continue
			if not _react(dt, d) and float(_rx["g"]) <= 0.0:
				_guard_on(d < 24.0 and fmod(t, 0.9) < 0.6)
			_key("move_forward", false)
			_key("move_back", d < 6.0)
			continue
		# ---- 对峙：保持距离，绕着走；有剑就去打飞 ----
		_say = "它持剑站着，正面打不动 → 拉开，等它出招"
		_key("guard", false)
		_key("move_forward", d > 12.0)
		_key("move_back", d < 7.5)
		_key("move_left", fmod(strafe, 3.0) < 1.8)
		if blade_t <= 0.0 and st == IDLE:
			for id: String in boss.call("planted"):
				if (boss.call("pt", "b_" + id) as Vector3).distance_to(player.center()) < 18.0:
					blade = id
					blade_to = 3.5
					charge = -1.0
					break
	if is_instance_valid(boss):
		print("[sg] ", boss.get("stats2"))
	return int(dir.get("state")) >= 3
