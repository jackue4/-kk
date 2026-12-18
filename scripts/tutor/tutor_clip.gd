extends Node
## 新手教学卡右边的示范小视频（2026-12-08），就在教学场里录：主角照真实输入（InputEventAction，同触屏按钮发的）对着木桩出招，
## 镜头走 CameraRig 的演出机位（cine_xf）从侧面框住主角和木桩。画面上不叠字（用户：「视频上面不要文字描述」），怎么按写在卡片左边。
## 用户原话：「普通攻击变招派生，我希望你也录制一个视频说明，就在这个测试场景录制」「四个技能的格斗，我希望右侧也是一个快速的视频教学，让玩家先看看」
## 2026-12-08 用户：「你看一下，还有哪些点是可以录实际演示视频的，都补上」—— 每个要动手的步骤都有一段（移动 / 视角用手机示意图、实战是自由打，不录）。
## 开机参数 `-- --tutorial --tutor-clip=<名>`；录法 `python _tasks/tutor_film/rec.py <名>`（→ assets/tutor/<名>.ogv），`rec.py clips` 一次录全部。
## 名：fly dash combo derive smash guard clash skills weapon sword awaken finisher fajue inherit（CLIPS）
## tutor_hub.gd 带 --tutor-clip= 时 load 它。故意不写 class_name。


var main: Node
var which := "derive"
var _lv: Node
var _p: Player
var _cam: CameraRig
var _eye := Vector3.INF
var _look := Vector3.ZERO
var _rolling := false
var _hidden: Array = []
## 镜头：duo 侧面框住主角和木桩 / solo 只跟主角（飞行、闪身）/ game 交给游戏自己的镜头（觉醒、终结技有自己的分镜）
var _mode := "duo"
var _solo_d := 7.0
const CLIPS := ["fly", "ram", "dash", "combo", "derive", "smash", "guard", "clash", "skills", "weapon", "sword", "awaken", "finisher", "fajue", "inherit"]
const GROUND := ["fly", "ram", "dash"]      # 从地上开拍的


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000      # 在 air_melee / 镜头自己的演出之后写机位
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	ev.strength = 1.0 if on else 0.0
	Input.parse_input_event(ev)


func _tap(a: String, hold := 0.07) -> void:
	_act(a, true)
	await _wait(hold)
	_act(a, false)


## 2026-12-08 用户：「视频上面不要文字描述」—— 片子里不再叠说明（每段怎么按写在卡片左边）；字留在这里只当分段注释
func _cap(_badge: String, _cap_t: String, _sub: String) -> void:
	pass


func _run() -> void:
	# 等教学场建好：马上关掉步骤流程（不弹卡）
	while true:
		var l: Variant = main.get("level")
		if l != null and is_instance_valid(l) and str((l as Node).name) == "Tutor":
			_lv = l
			break
		await get_tree().process_frame
	_lv.set("film", true)
	_p = main.get("player")
	_cam = main.get("cam")
	while bool(main.get("_switching")) or _p.process_mode == Node.PROCESS_MODE_DISABLED:
		await get_tree().process_frame
	await _wait(1.0)
	for c: Node in main.get_children():
		if c is CanvasLayer and (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			_hidden.append(c)
	(_lv.get("ui") as CanvasLayer).visible = false
	_p.set_weapon("fist", true, true)
	(_lv.get("dummy") as Node).set("dmg_mul", 0.0)      # 木桩抡拳只为演示，不掉主角的血
	if which in GROUND:
		await _setup(8.0, 1.25)
	else:
		# 先腾空进空战（这段不录：开拍那一帧之前的都剪掉）
		await _setup(4.0)
		await _tap("attack")
		await _wait(1.2)
		await _setup(4.0)
	_rolling = true
	print("[tutor-clip] 开拍 %s frame=%d" % [which, Engine.get_frames_drawn()])
	match which:
		"skills":
			await _skills()
		"fly":
			await _fly()
		"ram":
			await _ram()
		"dash":
			await _dash()
		"combo":
			await _combo()
		"smash":
			await _smash()
		"guard":
			await _guard()
		"clash":
			await _clash()
		"weapon":
			await _weapon()
		"sword":
			await _sword()
		"awaken":
			await _awaken()
		"finisher":
			await _finisher()
		"fajue":
			await _fajue()
		"inherit":
			await _inherit()
		_:
			await _derive()
	print("[tutor-clip] 拍完")
	await _wait(0.2)
	get_tree().quit()


## 摆位：木桩回到半空原位、主角站到它正前方 dist 米处、镜头朝它
func _setup(dist: float, hi := 4.0) -> void:
	var dummy: Node3D = _lv.get("dummy")
	var home := Vector3(0.0, hi, 6.0)
	dummy.call("demo_reset", home)
	var a := _p.air
	var t := 0.0
	while a.state != a.A.IDLE and t < 2.5:
		await get_tree().process_frame
		t += get_process_delta_time()
	_p.global_position = home + Vector3(0.0, 0.0 if _p.st == Player.St.AIR else -hi + 0.05, dist)
	_p.velocity = Vector3.ZERO
	_cam.yaw = 0.0
	_eye = Vector3.INF      # 换段：镜头直接切到新机位，不从上一段的位置飞过来
	await _wait(0.35)


# ---------- 变招派生 ----------
func _derive() -> void:
	_cap("变", "连点「攻」：五段连击", "最后一下把人打飞")
	for i in 5:
		await _tap("attack")
		await _wait(0.24)
	await _wait(1.3)
	await _setup(3.4)
	_cap("变", "前推 + 攻：挑月", "攻、攻、推摇杆往前 + 攻")
	await _tap("attack")
	await _wait(0.26)
	await _tap("attack")
	await _wait(0.16)
	_act("move_forward", true)
	await _tap("attack")
	await _wait(0.12)
	_act("move_forward", false)
	await _wait(0.5)
	_cap("变", "再点「攻」：追身", "飞上去接空中连击")
	for i in 5:
		await _tap("attack")
		await _wait(0.3)
	await _wait(1.4)
	await _setup(3.4, 7.0)
	_cap("变", "后拉 + 攻：坠星", "攻、攻、拉摇杆往后 + 攻")
	await _tap("attack")
	await _wait(0.26)
	await _tap("attack")
	await _wait(0.16)
	_act("move_back", true)
	await _tap("attack")
	await _wait(0.12)
	_act("move_back", false)
	await _wait(1.8)
	await _setup(3.4)
	_cap("变", "左右 + 攻：绕身击", "绕到背后，护体挡不住")
	await _tap("attack")
	await _wait(0.26)
	await _tap("attack")
	await _wait(0.16)
	_act("move_right", true)
	await _tap("attack")
	await _wait(0.12)
	_act("move_right", false)
	await _wait(0.4)
	await _tap("attack")
	await _wait(1.4)
	await _setup(2.2)
	_cap("变", "贴身后拉 + 攻：擒拿", "抓住，抡出去")
	_act("move_back", true)
	await _tap("attack")
	await _wait(0.1)
	_act("move_back", false)
	await _wait(2.4)


# ---------- 飞行：起飞 → 抬视角往前推 → 平飞 ----------
func _fly() -> void:
	# 起飞 → 依次穿过四个光环 → 降落（教学场 fly_marks / _fly_tick 同一套）
	# 游戏自己的跟拍镜头（在主角身后、朝飞行方向看）：下一个光环一直在画面前方
	_mode = "game"
	_cam.cine_k = 0.0
	_cam.yaw = 0.0
	_cam.pitch = CameraRig.PITCH_DEFAULT
	_lv.call("fly_marks", true)
	await _wait(0.5)
	await _tap("fly", 0.12)
	await _wait(0.6)
	var path: Array = (_lv.get_script() as GDScript).get_script_constant_map()["SKY_PATH"]
	_act("move_forward", true)
	for i in path.size():
		var tw := 0.0
		while int(_lv.get("_sky_i")) <= i and tw < 7.0:
			_steer(path[i], get_process_delta_time())
			await get_tree().process_frame
			tw += get_process_delta_time()
	# 朝地上的「降落」光圈再飞一小段，然后点「落」
	var land: Vector3 = (_lv.get_script() as GDScript).get_script_constant_map()["LAND_AT"]
	var t2 := 0.0
	while t2 < 0.5:
		_steer(land + Vector3.UP * 3.0, get_process_delta_time())
		await get_tree().process_frame
		t2 += get_process_delta_time()
	_act("move_forward", false)
	await _tap("fly", 0.12)
	var t3 := 0.0
	while not bool(_lv.get("_landed")) and t3 < 4.0:
		await get_tree().process_frame
		t3 += get_process_delta_time()
	_cam.pitch = CameraRig.PITCH_DEFAULT
	await _wait(1.2)
	_lv.call("fly_marks", false)


# ---------- 加力飞行：起飞 → 按住「闪」烧起来 → 撞穿前面那栋房子 → 落地（2026-12-14 FL-01） ----------
func _ram() -> void:
	_mode = "game"
	_cam.cine_k = 0.0
	_cam.yaw = 0.0
	_cam.pitch = CameraRig.PITCH_DEFAULT
	var hs: Vector3 = (_lv.get_script() as GDScript).get_script_constant_map()["HOUSE_AT"]
	(_lv.get("dummy") as Node3D).call("demo_reset", Vector3(-18.0, 1.25, 12.0))      # 木桩挪到一边，别挡在航线上
	_lv.call("house_on", true)
	_p.global_position = Vector3(0.0, 0.05, 30.0)
	_p.velocity = Vector3.ZERO
	await _wait(0.7)
	await _tap("fly", 0.12)
	await _wait(0.75)
	var f: Node = _p.flight
	var r0 := int((f.get("stat") as Dictionary)["rams"])
	_act("move_forward", true)
	_act("sprint", true)
	var t := 0.0
	while int((f.get("stat") as Dictionary)["rams"]) == r0 and t < 6.0:
		_steer(hs + Vector3.UP * 3.5, get_process_delta_time())
		await get_tree().process_frame
		t += get_process_delta_time()
	await _wait(0.45)      # 穿过去再飞一小段：看得见身后的洞和碎块
	_act("sprint", false)
	_act("move_forward", false)
	_cam.pitch = CameraRig.PITCH_DEFAULT
	await _wait(1.1)
	await _tap("fly", 0.12)
	var t3 := 0.0
	while not (_p.st == Player.St.GROUND and _p.is_on_floor()) and t3 < 4.0:
		await get_tree().process_frame
		t3 += get_process_delta_time()
	await _wait(1.0)
	_lv.call("house_on", false)


## 镜头（= 飞行方向）平滑地转向 to
func _steer(to: Vector3, dt: float) -> void:
	var y0 := _cam.yaw
	var p0 := _cam.pitch
	preload("res://scripts/tutor/tutor_selftest.gd").aim_fly(_cam, _p.center(), to)
	var k := 1.0 - exp(-dt * 7.0)
	_cam.yaw = y0 + wrapf(_cam.yaw - y0, -PI, PI) * k
	_cam.pitch = lerpf(p0, _cam.pitch, k)


# ---------- 闪身：左 / 右 / 前 ----------
func _dash() -> void:
	_mode = "solo"
	_solo_d = 8.0
	await _wait(0.4)
	for dir: String in ["move_left", "move_right", "move_forward"]:
		_act(dir, true)
		await _wait(0.1)
		await _tap("sprint", 0.1)
		await _wait(0.5)
		_act(dir, false)
		await _wait(0.5)
	await _wait(0.6)


# ---------- 连段：五段把人打飞 → 再点瞬身追上去接空中连击 ----------
func _combo() -> void:
	for i in 5:
		await _tap("attack")
		await _wait(0.24)
	await _wait(0.45)
	for i in 5:
		await _tap("attack")
		await _wait(0.3)
	await _wait(1.4)


# ---------- 蓄力重击：按住 → 松手轰飞；再来一下推着前松手 = 挑飞 ----------
func _smash() -> void:
	_act("attack", true)
	await _wait(1.25)
	_act("attack", false)
	await _wait(1.8)
	await _setup(4.0)
	_act("attack", true)
	await _wait(1.05)
	_act("move_forward", true)
	await _wait(0.2)
	_act("attack", false)
	await _wait(0.1)
	_act("move_forward", false)
	await _wait(1.9)


## 木桩朝主角抡一拳（它不开 AI：替它起手，前摇 dur 秒）
func _dummy_swing(dur := 1.0) -> void:
	var d: Node = _lv.get("dummy")
	d.set("_string", 1)
	d.call("_begin_windup", dur, false)


# ---------- 护体：挡下来 → 出招一瞬点护体瞬身到背后反打 → 没人打时按住聚气 ----------
func _guard() -> void:
	var d: Node = _lv.get("dummy")
	_dummy_swing(0.9)
	await _wait(0.2)
	_act("guard", true)
	await _wait(1.6)
	_act("guard", false)
	await _wait(0.6)
	await _setup(3.5)
	_dummy_swing(1.0)
	var t := 0.0
	while not bool(d.get("_cue")) and t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _tap("guard", 0.06)
	await _wait(0.3)
	await _tap("attack")
	await _wait(1.6)
	await _setup(4.0)
	_act("guard", true)
	await _wait(2.4)
	_act("guard", false)
	await _wait(0.4)


# ---------- 对拼：木桩抡拳的同时出拳 → 狂点压过去 ----------
func _clash() -> void:
	# 剑蓄力刀光对冲：木桩蓄力 → 你也蓄力、对着它松手 → 两道刀光迎面撞上（cg_clash 自己的分镜 + 黑白一帧）
	_p.set_weapon("sword", false, true)
	_lv.call("clash_arm", true)
	await _wait(0.4)
	_mode = "wide"
	await _setup(11.0)
	await _wait(0.2)
	_lv.call("foe_charge")
	await _wait(0.35)
	_act("attack", true)
	await _wait(0.95)
	# 松手那一刻把镜头交给对冲自己的分镜（cg_clash.attach）
	_mode = "game"
	_cam.cine_k = 0.0
	_cam.yaw = 0.0
	_act("attack", false)
	await _wait(2.3)
	_lv.call("clash_arm", false)


# ---------- 换兵器：拳 → 剑 → 法诀 → 拳 ----------
func _weapon() -> void:
	for i in 3:
		await _tap("attack")
		await _wait(0.26)
	await _wait(0.5)
	await _tap("weapon_2")
	await _wait(0.7)
	await _setup(4.0)
	for i in 3:
		await _tap("attack")
		await _wait(0.3)
	await _wait(0.6)
	await _tap("weapon_3")
	await _wait(0.7)
	await _setup(6.0)
	for i in 4:
		await _tap("attack")
		await _wait(0.4)
	await _wait(0.8)
	await _tap("weapon_1")
	await _wait(1.0)


# ---------- 剑：连段 + 四招 ----------
func _sword() -> void:
	_p.set_weapon("sword", false, true)
	await _wait(0.5)
	for i in 3:
		await _tap("attack")
		await _wait(0.3)
	await _wait(0.6)
	for act: String in ["air_shot", "skill_next", "summon", "ult"]:
		await _setup(5.0)
		await _tap(act, 0.1)
		await _wait(2.0)


# ---------- 觉醒：游戏自己的觉醒分镜 + 觉醒后的一招 ----------
func _awaken() -> void:
	_mode = "game"
	_cam.cine_k = 0.0
	_cam.yaw = 0.0
	_cam.pitch = CameraRig.PITCH_DEFAULT
	_p.air.awaken = 100.0
	await _wait(0.4)
	await _tap("gather", 0.1)
	await _wait(3.2)
	_mode = "duo"
	_eye = Vector3.INF
	await _setup(9.0)
	await _tap("air_shot", 4.7)      # 日冕射线持续 4 秒（新号）：按到头，看它越攒越强、最后那一下炸开
	await _wait(1.6)


# ---------- 终结技：觉醒 → 第四招 = 终结（它自己有分镜）----------
func _finisher() -> void:
	_mode = "game"
	_cam.cine_k = 0.0
	_cam.yaw = 0.0
	_cam.pitch = CameraRig.PITCH_DEFAULT
	_p.air.awaken = 100.0
	await _wait(0.3)
	await _tap("gather", 0.1)
	await _wait(2.9)
	_cam.yaw = 0.0
	await _tap("ult", 0.1)
	await _wait(4.5)


# ---------- 法诀：拿着法诀连点放诀链 ----------
func _fajue() -> void:
	_p.set_weapon("fajue", false, true)
	await _wait(0.6)
	await _setup(7.0)
	for i in 9:
		await _tap("attack")
		await _wait(0.42)
	await _wait(1.2)


# ---------- 传承：吃下变身 → 传承招式 ----------
func _inherit() -> void:
	var fr: Node = _p.fruit
	if fr == null or str(fr.call("equipped_id")) == "":
		print("[tutor-clip] 没有本命传承，录不了")
		return
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	await _tap("fruit", 0.1)
	await _wait(2.2)
	for act: String in ["air_shot", "skill_next", "summon"]:
		await _setup(4.5)
		await _tap(act, 0.1)
		await _wait(2.0)
	for i in 3:
		await _tap("attack")
		await _wait(0.3)
	await _wait(1.0)


# ---------- 四个技能 ----------
func _skills() -> void:
	var rows := [
		["air_shot", "技能一 · 热视线", "几秒内随时停、随时接着放"],
		["skill_next", "技能二 · 超速连打", "化成残影连打，一拳轰飞"],
		["summon", "技能三 · 极寒吐息", "按住就吹，冻住一片"],
		["ult", "技能四 · 雷霆拍掌", "双掌一拍，把人掀上天"],
	]
	var first := true
	for r: Array in rows:
		if not first:
			await _setup(2.6 if str(r[0]) == "skill_next" else (7.0 if str(r[0]) == "summon" else 4.0))
		first = false
		_cap(_glyph(rows.find(r)), str(r[1]), str(r[2]))
		await _wait(0.25)
		# 2026-12-16 热视线 / 极寒吐息是一段持续时间（新号 3 / 2.5 秒）：放一截、松手停一下、再按接着放到头
		var held := str(r[0]) == "air_shot" or str(r[0]) == "summon"
		if held:
			await _tap(str(r[0]), 1.0)
			await _wait(0.45)
			await _tap(str(r[0]), 1.9 if str(r[0]) == "air_shot" else 1.4)
		else:
			await _tap(str(r[0]), 0.1)
		await _wait(1.3 if held else 2.3)
	await _setup(3.0)
	_cap("技", "接在连段后面放", "攻、攻、攻，接技能")
	for i in 3:
		await _tap("attack")
		await _wait(0.25)
	await _tap("air_shot", 1.4)
	await _wait(1.2)


func _glyph(i: int) -> String:
	if _p.kit != null and _p.kit.has_method("touch_text"):
		return str(_p.kit.call("touch_text", i))
	return "技"


# ---------- 镜头：从侧面框住主角和木桩 ----------
func _process(dt: float) -> void:
	if _lv == null or _cam == null or _p == null or _mode == "game":
		return
	if _mode == "solo":
		# 只跟主角：固定在场子一侧稍后方，飞高了一起抬
		var c := _p.center()
		var e := c + Vector3.RIGHT * _solo_d + Vector3.BACK * _solo_d * 0.45 + Vector3.UP * 1.6
		if _eye == Vector3.INF:
			_eye = e
		# 飞起来每秒二三十米：镜头要咬得紧（慢了人就飞出画面）
		_eye = _eye.lerp(e, 1.0 - exp(-dt * 14.0))
		_look = c + Vector3.UP * 0.4
		_cam.cine_fov = 58.0
		_cam.cine_xf = Transform3D(Basis.looking_at(_look - _eye, Vector3.UP), _eye)
		_cam.cine_k = 1.0
		return
	var dummy: Node3D = _lv.get("dummy")
	if dummy == null or not is_instance_valid(dummy):
		return
	var pc := _p.center()
	var dc: Vector3 = dummy.call("center")
	var sep := pc.distance_to(dc)
	# 木桩被轰远了：镜头还是盯着主角（最多往木桩那边偏 4 米），不跟着拉成两个小点
	var mid := pc.lerp(dc, 0.5 if sep < 8.0 or _mode == "wide" else 4.0 / sep)
	# 机位固定在场子的一侧（摆位时主角总在木桩南边）：绕身 / 抡摔时两人换了位也不跟着翻到另一边、穿过人
	var ax := Vector3.FORWARD
	var side := Vector3.RIGHT
	var d := clampf(5.0 + minf(sep, 8.0) * 0.6, 5.0, 9.5)
	if _mode == "wide":
		d = clampf(sep * 0.75, 6.0, 12.0)      # 对波：两边都要进画（看得见木桩在蓄力）
	var eye := mid + side * d + Vector3.UP * (1.3 + d * 0.1) - ax * d * (0.0 if _mode == "wide" else 0.25)
	eye.y = maxf(eye.y, 1.2)
	var look := mid + Vector3.UP * 0.25
	if _eye == Vector3.INF:
		_eye = eye
		_look = look
	var k := 1.0 - exp(-dt * 5.0)
	_eye = _eye.lerp(eye, k)
	_look = _look.lerp(look, 1.0 - exp(-dt * 8.0))
	_cam.cine_fov = 56.0
	_cam.cine_xf = Transform3D(Basis.looking_at(_look - _eye, Vector3.UP), _eye)
	_cam.cine_k = 1.0
