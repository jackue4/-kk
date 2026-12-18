extends Node
## 英雄技能的走查 / 连拍（2026-11-25 TSB 式重做）：`-- --tsb-show[=英雄id] [--tsb-only=m1,e,z,q,r,awk,ae,az,aq,ar] [--tsb-air] [--touch]`。
## main.gd 正常开机后把这个脚本挂上来（m = main，arg = 英雄 id，缺省 yujian）。
## 流程：去试剑台 → 面前摆木人桩（正中一个血很厚的 + 两侧各一个，看范围招）→ 这位英雄 M1 整套、四个技能、觉醒、觉醒四式各放一遍；
## 每一招在几个时刻各截一张（先留在内存里，一招放完再存盘：存盘慢，放在中间会把特效的补间跳过去），
## 存 _shots/preview/tsb_<英雄>_<招>_<n>.jpg；打印每一招打掉正中木桩多少个招式单位、两侧各多少、有没有脚本报错靠 stderr 看。
## --tsb-air：木桩换成会被打飞的浮空桩（看击飞 / 砸地）。
## 故意不写 class_name。

const HeroDefs := preload("res://scripts/hero_defs.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Warm := preload("res://scripts/warmup.gd")
## 2026-11-26 上古传承：果实走查默认摆成「化龙满级满觉醒、已装配」（同 --inherit-max，原来那套 fe..far 的断言照旧成立）；
## flock / faw2 / faw0 / fdmg / fraid 各自改熟练 / 觉醒再改回来（直接改测试存档里那一条，自检档每次开机清空）
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const INH_ID := "hualong"
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")      # 2026-11-30 三期 §一：传承登场演出

var m: Node
var arg := ""
var player: Player
var dummies: Array = []
var hid := "yujian"
var _snaps: Array = []       # [名字, Image]
var _only: Array = []
var _air := false
var _side_cam := false
var _yaw0 := 0.0
var _use_input := false         # --tsb-input：技能 / 觉醒走真实按键动作（不直接调技能脚本）
var _level := ""           # --tsb-level=desert|lab：在新图里走查
var _walk := 24.0          # 进图后离出生点往前走多远再摆木桩


func _ready() -> void:
	get_tree().process_frame.connect(_on_frame)
	# 2026-11-26：隐藏窗口里跑走查时，桌面上的鼠标划过 / 点到窗口会被当成真的输入（有一回点开了备战面板、转出触屏按钮、镜头翻到头顶）——
	# 界面不吃鼠标；鼠标 / 触摸事件在这里吞掉（走查用到的按键都是 InputEventAction，不受影响）
	get_viewport().gui_disable_input = true
	_run.call_deferred()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func _on_frame() -> void:
	if _side_cam and player != null and is_instance_valid(player) and player.cam != null:
		# 侧面机位：每帧按住（空战的镜头会自己绕回身后）
		player.cam.yaw = _yaw0 + 1.2
		player.cam.pitch = -0.1
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player != null and is_instance_valid(player) and not player.dead and player.melee != null:
		player.melee.hp = maxf(player.melee.hp, 60.0)


func _fire(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func say(s: String) -> void:
	print("[tsb] " + s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## 这一帧的画面留一张（不存盘）
func snap(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_snaps.append([tag, get_viewport().get_texture().get_image()])


func flush() -> void:
	for s: Array in _snaps:
		var img: Image = s[1]
		img.resize(960, int(960.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
		img.save_jpg("res://_shots/preview/tsb_%s_%s.jpg" % [hid, s[0]], 0.86)
		print("[shot] tsb_%s_%s" % [hid, s[0]])
	_snaps.clear()


func _want(k: String) -> bool:
	return _only.is_empty() or _only.has(k)


func _run() -> void:
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	if arg != "":
		hid = arg
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tsb-only="):
			_only = Array(a.get_slice("=", 1).split(","))
		elif a == "--tsb-air":
			_air = true
		elif a == "--tsb-side":
			_side_cam = true
		elif a == "--tsb-input":
			_use_input = true
		elif a.begins_with("--tsb-level="):
			_level = a.get_slice("=", 1)
		elif a.begins_with("--tsb-walk="):
			_walk = float(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await wait(1.5)
	# 2026-11-27：网页 / 触屏档开机先走载入预热（main._boot_warm → warmup.gd，网页上要 40~50 秒，期间主角停着、镜头摆在主城）。
	# 原来不等就去试剑台开拍：预热的后几批摆到了镜头外（白编）、化龙的头几条正好撞上现编着色器 → 网页里 fintro / fbr 按时间掐的断言全挂
	if bool(m.get("_warm")):
		var tw0 := Time.get_ticks_msec()
		while (not Warm.done or player.process_mode == Node.PROCESS_MODE_DISABLED) and Time.get_ticks_msec() - tw0 < 240000:
			await get_tree().process_frame
		say("等载入预热做完：%.1f 秒（done=%s，%d ms）" % [(Time.get_ticks_msec() - tw0) * 0.001, str(Warm.done), Warm.last_ms])
		await wait(1.0)
	var host: Node3D = null
	if _level != "":
		# 新图里走查（看场景破坏）：进图后离开出生点的保护范围一段再摆木桩
		m.get("level_ui").set("mode", "solo")
		# 2026-11-25 主干解耦：新图元婴才能进（ex_level 境界守卫），自检里先升到元婴
		(m.get("player") as Node).call("set_realm", 3, false)
		await m.call("_enter_level", _level)
		while bool(m.get("_switching")):
			await get_tree().process_frame
		host = m.get("level")
		if host == null:
			say("FAIL 进不了图 " + _level)
			get_tree().quit(1)
			return
		await wait(2.0)
		var f0: Vector3 = player.cam.flat_forward()
		var to := player.global_position + f0 * _walk
		to.y = float(player.cam.floor_fn.call(to.x, to.z)) + 0.2
		player.global_position = to
		player.velocity = Vector3.ZERO
		await wait(1.5)
	else:
		await m.call("_goto_test_hall")
		await wait(1.0)
		host = m.get("_hall_root")
	player.set_hero(hid)
	if _fruit_wanted():
		_inh_set(InhDefs.MAX_LV, 4)      # 上古传承：化龙满级满觉醒（同 --inherit-max）
	# --tsb-realm=N：在第 N 个境界下走查（0 炼气 … 7 大乘）。2026-11-25 主干解耦后英雄的数值 / 击退跟真实境界走，用它比各境界连段接不接得上
	for ra: String in OS.get_cmdline_user_args():
		if ra.begins_with("--tsb-realm="):
			player.set_realm(int(ra.get_slice("=", 1)), false)
			say("境界设为 %d：击退倍率 %.2f，基数 %.0f" % [player.realm_idx, float(Realm.combat(player.realm_idx)["kb"]), player.hero_base()])
	await wait(0.3)
	var fwd: Vector3 = player.cam.flat_forward()
	var side := fwd.cross(Vector3.UP).normalized()
	if _level == "" and _fruit_wanted():
		# 化龙走查：试剑台出生点那块 3 米的白圆台会被贴地的空战镜头看成一大团白（挡住下半个画面）——木桩往前挪，停的位置离开圆台
		player.global_position += fwd * 9.0
	for k in 3:
		var d := EnemyDummy.new()
		d.kind = 1 if _air else 0
		d.max_hp = 1000000.0
		d.hp = d.max_hp
		d.position = player.global_position + fwd * 7.0 + side * (float(k - 1) * 3.4) + Vector3(0.0, 2.2 if _air else 0.0, 0.0) \
				+ fwd * (1.5 if k != 1 else 0.0)
		if _level != "":
			d.position.y = float(player.cam.floor_fn.call(d.position.x, d.position.z)) + (2.2 if _air else 0.0)
		host.add_child(d)
		dummies.append(d)
	await wait(0.4)
	say("英雄 %s（%s），基数 %.0f" % [hid, HeroDefs.hero_name(hid), player.hero_base()])
	if _only.has("gather"):
		await _gather()
	for ck: String in ["cs", "csu", "csd"]:
		if _only.has(ck):
			await _charge(ck, false)
	if _only.has("clash"):
		await _clash("clash", false, 1.0)
	if _only.has("clashw"):
		await _clash("clashw", false, 0.3)      # 对面那道只蓄了三成：不对冲，被我这道劈碎
	if _want("m1"):
		await _m1("m1", false)
	if _only.has("m1burst"):
		await _m1_burst("m1b")
	if (_only.has("m1x") or _only.has("am1x") or _only.has("m1fx")) and ResourceLoader.exists("res://_tasks/sword_m1/m1_walk.gd"):
		# 2026-12-14 苍鸿 M1 四段重做的走查（逐段连拍 + 核对每段打掉多少单位、多段判了几下）
		await (load("res://_tasks/sword_m1/m1_walk.gd") as GDScript).new().run(self)
	if _only.any(func(x: Variant) -> bool: return str(x).begins_with("s3")) and ResourceLoader.exists("res://_tasks/sword_skills/walk.gd"):
		# 2026-12-14 苍鸿四个技能重做的走查（--tsb-only=s3e,s3z,s3q,s3r,s3ae,s3az,s3aq,s3ar；说明在那个文件头）
		await (load("res://_tasks/sword_skills/walk.gd") as GDScript).new().run(self)
	if _only.any(func(x: Variant) -> bool: return str(x).begins_with("f3")) and ResourceLoader.exists("res://_tasks/fist_skills/walk.gd"):
		# 2026-12-15 拳武器「日曜」重做的走查（--tsb-only=f3m,f3e,f3z,f3q,f3r,f3cs,f3am,f3ae,f3az,f3aq,f3ax,f3ar；说明在那个文件头）
		await (load("res://_tasks/fist_skills/walk.gd") as GDScript).new().run(self)
	var keys := ["e", "z", "q", "r"]
	for i in 4:
		if _want(keys[i]):
			await _skill(i, keys[i], false)
	if _want("awk") or _want("ae") or _want("az") or _want("aq") or _want("ar") or _want("am1") or _only.has("acs") or _only.has("aclash"):
		await _awaken()
		if _want("am1"):
			await _m1("am1", true)
		if _only.has("acs"):
			await _charge("acs", true)
		if _only.has("aclash"):
			await _clash("aclash", true, 1.0)
		for i in 4:
			if _want("a" + keys[i]):
				_keep_awake()
				await _skill(i, "a" + keys[i], true)
	if _fruit_wanted():
		await _fruit_takes(keys)
		await (load("res://scripts/inherit/fozhang/fz_walk.gd") as GDScript).new().run(self)      # 2026-11-30 金刚佛掌的走查（fz_* 标签）
		# 2026-12-02 按约定放在 scripts/inherit/<id>/ 的传承：各自的 walk_<id>.gd（TAGS 里有被点名的才跑；inherit_registry.gd）
		for w: Array in (load("res://scripts/inherit/inherit_registry.gd") as GDScript).call("walks"):
			if (w[1] as Array).any(func(t: Variant) -> bool: return _only.has(str(t))):
				await (w[0] as GDScript).new().run(self)
	if _only.has("net"):
		await _net_ext_check()
	say("结束")
	await wait(0.4)
	get_tree().quit()


func _reset() -> void:
	# 2026-11-30 化龙三期 §四：上一条召出的飞龙收掉（不然它接着打木桩，下一条量的单位数不准）
	for sn: Node in get_tree().get_nodes_in_group("combatants"):
		if is_instance_valid(sn) and sn.has_method("dismiss") and not bool(sn.get("puppet")):
			sn.call("dismiss")
	for d: EnemyDummy in dummies:
		d.hp = d.max_hp
		d.alive = true
		d.position = d.home
		d.set("_kv", Vector3.ZERO)
		d.set("_koff", Vector3.ZERO)
	for i in 4:
		(player.kit.get("cds") as Array)[i] = 0.0
		(player.kit.get("cds_aw") as Array)[i] = 0.0
	if player.kit.has_method("breath_refill"):
		player.kit.call("breath_refill")      # 2026-11-30 三期 §三：龙息能量回满（冷却清零的同时）
	player.mp = player.mp_max()
	# 2026-11-26 化龙果实：化龙中就保持化龙（剩余时间补到 10 秒以上），英雄 kit 的冷却也清零；没化龙时果实冷却 / 虚弱清零
	var fr: Node = player.fruit
	if fr != null:
		fr.set("weak_t", 0.0)
		if bool(fr.get("active")):
			fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 10.0))
			var hk: Variant = fr.get("hero_kit")
			if hk is Node and is_instance_valid(hk):
				for i in 4:
					((hk as Node).get("cds") as Array)[i] = 0.0
					((hk as Node).get("cds_aw") as Array)[i] = 0.0
		else:
			fr.set("cd_t", 0.0)


func _park(dist := 4.0) -> void:
	var d0: EnemyDummy = dummies[1]
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	var to := d0.home
	var back: Vector3 = -player.cam.flat_forward()
	player.global_position = to + back * dist + Vector3(0.0, 0.6, 0.0)
	if _level != "":
		player.set_invuln(3.0)
	player.velocity = Vector3.ZERO
	player.face_now(atan2(-(to - player.global_position).x, -(to - player.global_position).z))
	player.air.target = d0
	var yaw := atan2(-(-back).x, -(-back).z)
	_yaw0 = yaw
	if _fruit_wanted() and not _side_cam:
		# 化龙走查：上一条把木桩挑上天后，锁定镜头的俯仰会停在很陡的角度（下一条整段变成俯拍）—— 每条开拍前回到默认俯仰
		# 复审：只改 pitch 不够 —— 上一条人被龙爪带到半空，这里一挪回地面，镜头架把这一下当成「瞬移」留着取景中心的滞后（_warp_off），
		# 取景中心还在半空、按舒服仰角又把俯仰压陡。snap 连滞后 / 换位按住一起清掉
		player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)


func _dealt() -> String:
	var out: Array = []
	for d: EnemyDummy in dummies:
		out.append("%.2f" % ((d.max_hp - d.hp) / player.hero_base()))
	return " / ".join(out)


func _keep_awake() -> void:
	if player.air.awake_t <= 0.0:
		player.air.awaken = 100.0
		player.air.press_awaken()
	player.air.awake_t = maxf(player.air.awake_t, 8.0)


func _m1(tag: String, _aw: bool) -> void:
	_reset()
	_park(3.0)
	await wait(0.5)
	var chain: Array = player.air.ATK
	for k in chain.size():
		if player.st != Player.St.AIR:
			# 浏览器里头几帧在现编着色器、一帧好几百毫秒，摆好的人可能已经落回地面了（press_attack 只在空战里出手）
			player.enter_air_combat()
			player.air.target = dummies[1]
		player.air.press_attack()
		var mv: Dictionary = player.air._mv(str(chain[k]))
		await wait(float(mv["hit"]) + 0.03)
		await snap("%s_%d" % [tag, k + 1])
		await wait(maxf(float(mv["chain"]) if float(mv["chain"]) < 5.0 else 0.25, 0.12) - float(mv["hit"]) + 0.02)
	await wait(0.8)
	say("%s：打掉 %s 单位（左 / 中 / 右），连击 %d" % [tag, _dealt(), player.air.combo])
	flush()
	await wait(0.6)


## 2026-12-04（--tsb-only=m1burst 才跑）：四段连招从头到尾每 0.05 秒一张，打印朝向（相对对手）和空战状态 —— 看归剑会不会转身、多久收回待机
func _m1_burst(tag: String) -> void:
	_reset()
	_park(3.0)
	await wait(0.5)
	var chain: Array = player.air.ATK
	var t0 := Time.get_ticks_msec()
	var k := 0
	var i := 0
	var gone := -1.0
	while i < 56:
		var el := (Time.get_ticks_msec() - t0) * 0.001
		# 按下一段：第一段直接按；之后等当前这段走到可以接招（战斗时钟有顿帧，不按真实时间掐）
		if k < chain.size():
			var ok := k == 0
			if k > 0 and player.air.move_id == str(chain[k - 1]):
				var cur: Dictionary = player.air._mv(str(chain[k - 1]))
				ok = float(player.air.get("_t")) >= float(cur["chain"]) + 0.01
			if ok:
				player.air.press_attack()
				say("%s %.2f 按第 %d 段 %s" % [tag, el, k + 1, str(chain[k])])
				k += 1
		if k == chain.size() and gone < 0.0 and player.air.state_name() == "" :
			gone = el
			say("%s %.2f 第四段收完、回到待机" % [tag, el])
		var tg: Node3D = dummies[1]
		var d: Vector3 = tg.global_position - player.global_position
		var want_yaw := atan2(-d.x, -d.z)
		var off := rad_to_deg(wrapf(player.visual.global_rotation.y - want_yaw, -PI, PI))
		say("%s %.2f 状态 %s 招 %s 朝向偏 %.0f°" % [tag, el, player.air.state_name(), player.air.move_id, off])
		if i % 2 == 0:
			await snap("%s_%02d" % [tag, i / 2])
		await wait(0.05)
		i += 1
	say("%s 打掉 %s 单位，连击 %d" % [tag, _dealt(), player.air.combo])
	flush()
	await wait(0.3)


func _skill(i: int, tag: String, aw: bool) -> void:
	_reset()
	var chain: bool = i == 0 and player.kit.get("_e_k") != null      # 苍鸿的飞光 / 赤霄：连按的一串，站远一点看刀光飞
	_park((11.0 if chain else 5.0) if i != 1 else 3.0)
	await wait(0.5)
	if aw:
		_keep_awake()
	var name := str(player.kit.call("skill_name", i))
	var t0 := Time.get_ticks_msec()
	if _use_input:
		# 走真实的按键路径（触屏按钮 / 键盘都是发这几个动作）
		_fire(str(Player.SKILL_ACTIONS[i]), true)
		await get_tree().process_frame
		_fire(str(Player.SKILL_ACTIONS[i]), false)
	else:
		player.kit.call("press", i)
	var mv: Dictionary = player.air._atk
	var hit_t := float(mv.get("hit", 0.2))
	say("%s「%s」起手：招 %s，判定 %.2f 秒，状态 %s" % [tag, name, player.air.move_id, hit_t, player.air.state_name()])
	# 连拍：蓄势中一张；然后等判定那一帧（战斗时钟在长帧 / 顿帧时走得比真实时间慢，不能按真实时间掐），之后隔几帧一张
	await wait(maxf(hit_t * 0.5, 0.02))
	await snap(tag + "_0")
	say("%s 镜头俯仰 %.2f（默认 %.2f）、人离地 %.1f 米" % [tag, player.cam.pitch, player.cam.PITCH_DEFAULT, player.global_position.y - player.cam.floor_fn.call(player.global_position.x, player.global_position.z) if player.cam.floor_fn.is_valid() else -1.0])
	var g0 := 0
	while not bool(player.air.get("_hit_done")) and player.air.state == player.air.A.ATTACK and g0 < 240:
		g0 += 1
		await get_tree().process_frame
	var th := Time.get_ticks_msec()
	var marks: Array = [0.02, 0.07, 0.14, 0.24, 0.38, 0.58, 0.9]
	if chain:
		marks = [0.02, 0.06, 0.12, 0.2, 0.3, 0.36, 0.44, 0.58, 0.66, 0.74, 0.9, 1.0, 1.15, 1.3, 1.45, 1.6, 1.75, 1.95] if aw else [0.02, 0.06, 0.12, 0.2, 0.3, 0.36, 0.44, 0.58, 0.66, 0.74, 0.9, 1.1]
		_chain_press()
	elif i == 3 and aw and player.kit.get("_e_k") != null:
		marks = [0.02, 0.07, 0.14, 0.3, 0.5, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.45, 1.7]      # 一线天：一直拍到齐断的那张冲击帧
	var k := 0
	while k < marks.size():
		if (Time.get_ticks_msec() - th) * 0.001 >= float(marks[k]):
			k += 1
			await snap("%s_%d" % [tag, k])
		else:
			await get_tree().process_frame
	# 等这一招彻底放完
	var guard := 0
	while player.air.state == player.air.A.ATTACK and guard < 300:
		guard += 1
		await get_tree().process_frame
	await wait(1.0)
	say("%s「%s」：打掉 %s 单位（左 / 中 / 右），用时 %.2f 秒，冷却 %.1f，霸体扛 %d 下" % [tag, name, _dealt(),
			(Time.get_ticks_msec() - t0) * 0.001 - 1.0, float(player.kit.call("cd_ratio", i)) * float(player.kit.call("_cd_full", i, aw)), player.air.stat_armor])
	flush()
	await wait(0.5)


## 连按的技能（苍鸿 E）：这一串没放完就每隔 0.28 秒再按一下
func _chain_press() -> void:
	var guard := 0
	while int(player.kit.get("_e_k")) > 0 and guard < 12:
		guard += 1
		await wait(0.28)
		if int(player.kit.get("_e_k")) > 0:
			if _use_input:
				_fire(str(Player.SKILL_ACTIONS[0]), true)
				await get_tree().process_frame
				_fire(str(Player.SKILL_ACTIONS[0]), false)
			else:
				player.kit.call("press", 0)


## 蓄力（--tsb-only=cs / csu / csd / acs 才跑）：蓄满松手，连拍。cs 平、csu 上挑、csd 下劈，acs = 觉醒中的
func _charge(tag: String, aw: bool) -> void:
	_reset()
	_park(12.0)
	await wait(0.5)
	if aw:
		_keep_awake()
	var air := player.air
	air.demo_heavy("up" if tag == "csu" else ("down" if tag == "csd" else "fwd"), 0.75)
	await wait(0.45)
	await snap(tag + "_chg")
	var g := 0
	while air.state == air.A.CHARGE and g < 240:
		g += 1
		await get_tree().process_frame
	say("%s 松手：招 %s，状态 %s" % [tag, air.move_id, air.state_name()])
	g = 0
	while not bool(air.get("_hit_done")) and air.state == air.A.ATTACK and g < 240:
		g += 1
		await get_tree().process_frame
	var th := Time.get_ticks_msec()
	var marks: Array = [0.02, 0.08, 0.16, 0.26, 0.38, 0.52, 0.7, 0.9, 1.15, 1.4]
	var k := 0
	while k < marks.size():
		if (Time.get_ticks_msec() - th) * 0.001 >= float(marks[k]):
			k += 1
			await snap("%s_%d" % [tag, k])
		else:
			await get_tree().process_frame
	await wait(0.6)
	say("%s：打掉 %s 单位（左 / 中 / 右），连击 %d" % [tag, _dealt(), air.combo])
	flush()
	await wait(0.4)


## 蓄力刀光对冲（--tsb-only=clash / clashw / aclash 才跑）：我蓄满放一道，同时在前面 22 米处迎面放一道「别人的」（只画的那种，
## 就是联机里对面放的那道在我这边的样子，蓄力 foe_k），连拍相持 → 黑白 → 炸开
func _clash(tag: String, aw: bool, foe_k: float) -> void:
	_reset()
	_park(16.0)
	await wait(0.5)
	if aw:
		_keep_awake()
	var air := player.air
	var kit: Node = player.kit
	var Cl: GDScript = load("res://scripts/heroes/cg_clash.gd")
	var n0 := int(Cl.get("played"))
	air.demo_heavy("fwd", 0.75)
	var g := 0
	while air.state == air.A.CHARGE and g < 240:
		g += 1
		await get_tree().process_frame
	g = 0
	while not bool(air.get("_hit_done")) and air.state == air.A.ATTACK and g < 240:
		g += 1
		await get_tree().process_frame
	var d: Vector3 = kit.call("aim_dir", air.target)
	# 平时那道不贯穿、会打在木桩上：放在木桩靠我这一侧（木桩在 16 米）；觉醒的贯穿，放远一点
	var from: Vector3 = player.center() + d * (22.0 if aw else 13.0)
	var sw: Vector3 = kit.call("cs_swing", -d, "fwd")
	kit.call("cs_wave", from, -d, sw, foe_k, aw, Realm.line_color(player.realm), null, Callable())
	var th := Time.get_ticks_msec()
	var marks: Array = [0.1, 0.25, 0.4, 0.55, 0.7, 0.85, 0.95, 1.02, 1.1, 1.2, 1.35, 1.55, 1.8]
	var k := 0
	while k < marks.size():
		if (Time.get_ticks_msec() - th) * 0.001 >= float(marks[k]):
			k += 1
			await snap("%s_%02d" % [tag, k])
		else:
			await get_tree().process_frame
	await wait(0.6)
	say("%s：对冲了 %d 回（带镜头累计 %d），打掉 %s 单位，镜头接管 %.2f" % [tag, int(Cl.get("played")) - n0, int(Cl.get("cine_n")), _dealt(), player.cam.cine_k])
	flush()
	await wait(0.4)


## 攒气（--tsb-only=gather 才跑）：按住聚气 1.9 秒，每 0.1 秒拍一张（看灵气一圈圈往身上收）
func _gather() -> void:
	_reset()
	_park(5.0)
	await wait(0.5)
	player.air.awaken = 0.0
	player.air.demo_gather = true
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 1900 and n < 20:
		if Time.get_ticks_msec() - t0 >= n * 100:
			await snap("gather_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	say("攒气：状态 %s，觉醒槽 %.0f" % [player.air.state_name(), player.air.awaken])
	player.air.demo_gather = false
	await wait(0.5)


func _awaken() -> void:
	_reset()
	_park(5.0)
	await wait(0.4)
	player.air.awaken = 100.0
	var ok := false
	if _use_input:
		_fire("gather", true)
		await get_tree().process_frame
		await get_tree().process_frame
		_fire("gather", false)
		ok = player.air.awake_t > 0.0
	else:
		ok = player.air.press_awaken()
	say("觉醒：%s，时长 %.1f 秒，M1 表 %s" % [str(ok), player.air.awake_t, str(player.air.ATK)])
	# 觉醒演出（awaken_cine.gd）：一秒多里蓄势 → 三张漫画帧 → 放开，隔 70 毫秒拍一张（留在内存里，演完再存）
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 2100 and n < 30:
		if Time.get_ticks_msec() - t0 >= n * 70:
			await snap("awk_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var AC: GDScript = load("res://scripts/awaken_cine.gd")
	say("觉醒演出：演了 %d 回，最近一回漫画帧画了 %d 帧，演完镜头接管 %.2f，无敌剩 %.2f 秒，觉醒剩 %.1f 秒；机位 %s" % [int(AC.get("played")), int(AC.get("last_frames")),
			player.cam.cine_k, float(player.air.get("_iframe")), player.air.awake_t, str(AC.get("dbg"))])
	flush()
	await wait(0.4)


## 真人打过来的那一下附带的东西（破防 / 硬直 / 冻结）在受击方生不生效：不起联机，直接照 net.gd 的 _hit 那样写 Combat.net_ext 再调受击。
## --tsb-only=net 才跑
func _net_ext_check() -> void:
	const Combat := preload("res://scripts/combat.gd")
	var air := player.air
	var src: EnemyDummy = dummies[1]
	_reset()
	_park(3.0)
	await wait(0.6)
	var fwd: Vector3 = air._fwd()
	var ev := {}
	player.melee.combat_event.connect(func(k: String, _i: Dictionary) -> void:
		ev[k] = int(ev.get(k, 0)) + 1)
	# 1 护体中挨一下普通的：挡下
	Input.action_press("guard")
	air.press_guard()
	await wait(0.4)      # 过了瞬身的窗口
	var r1: int = air.receive_attack(src, {"dmg": 5.0, "dir": -fwd, "kb": 4.0, "heavy": false, "contact": player.center() + fwd * 0.6})
	var st1: String = air.state_name()
	await wait(0.5)
	# 2 护体中挨一下带破防的（过网的附加表）：护体被破开
	if air.state != air.A.GUARD:
		air.press_guard()
		await wait(0.4)
	Combat.net_ext = {"brk": true}
	var r2: int = air.receive_attack(src, {"dmg": 5.0, "dir": -fwd, "kb": 4.0, "heavy": false, "contact": player.center() + fwd * 0.6})
	Combat.net_ext = {}
	var st2: String = air.state_name()
	Input.action_release("guard")
	air.release_guard()
	await wait(1.6)
	# 3 带硬直的一下：受击要定够 0.9 秒左右
	Combat.net_ext = {"pstun": 0.9}
	air.receive_attack(src, {"dmg": 3.0, "dir": -fwd, "kb": 2.0, "heavy": false, "contact": player.center()})
	Combat.net_ext = {}
	var d3: float = await _hurt_secs(3.0)
	await wait(1.2)
	# 4 带冻结的一下：定 1.2 秒、不被推走
	var p4 := player.global_position
	Combat.net_ext = {"freeze": 1.2}
	air.receive_attack(src, {"dmg": 3.0, "dir": -fwd, "kb": 9.0, "heavy": false, "contact": player.center()})
	Combat.net_ext = {}
	var d4: float = await _hurt_secs(4.0)
	var moved := player.global_position.distance_to(p4)
	# 5 不带附加的一下：还是原来的 0.34 秒左右
	await wait(1.2)
	air.receive_attack(src, {"dmg": 3.0, "dir": -fwd, "kb": 2.0, "heavy": false, "contact": player.center()})
	var d5: float = await _hurt_secs(3.0)
	say("过网附加：护体挡普通的=%d（%s）· 带破防=%d（%s）· 硬直 0.9 → 实际 %.2f 秒 · 冻结 1.2 → 实际 %.2f 秒（挪了 %.2f 米）· 不带 → %.2f 秒；事件 %s" % [r1, st1, r2, st2,
			d3, d4, moved, d5, str(ev)])
	var ok := r1 == 1 and st2 != st1 and int(ev.get("air_crushed", 0)) >= 1 and d3 > 0.6 and d4 > 0.9 and moved < 1.0 and d5 < 0.6
	say("过网附加 " + ("PASS" if ok else "FAIL"))


## 受击硬直持续了多久（按战斗时钟：每帧最多算 1/30 秒，和 Combat.cdt 一个口径）
func _hurt_secs(limit: float) -> float:
	var acc := 0.0
	while player.air.state == player.air.A.HURT and acc < limit:
		await get_tree().process_frame
		acc += minf(get_process_delta_time(), 1.0 / 30.0)
	return acc


# ---------- 2026-11-26 化龙果实的走查（全部 opt-in：--tsb-only=fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend）----------

const FRUIT_TAGS := ["fruit", "fintro", "fbr", "fe", "fz", "fq", "fr", "fawk", "fae", "faz", "faq", "far", "fend", "flock", "faw2", "faw0", "fdmg", "fraid", "fcnt", "fdrop", "frider",
		"fawake2", "fgulp", "fsum", "fcine", "fen",
		"fz_e", "fz_z", "fz_q", "fz_r", "fz_combo", "fz_aw", "fz_net", "fz_efly", "fz_look"]      # 2026-11-30 上古传承「金刚佛掌」（scripts/inherit/fozhang/fz_walk.gd；fz_net = 第二版的联机画面）


## 上古传承：把测试存档里化龙那一条直接摆成 Lv lv_to、觉醒 aw_to（grant 只往上抬，这里要能往下改），装配上；Fruit 下一次吃时读。
## 份数 cnt_to（默认 99 = 同 --inherit-max；§十四 化龙不花份数，fcnt 摆成 0 照样能化）
func _inh_set(lv_to: int, aw_to: int, xp_to := 0.0, cnt_to := 99) -> void:
	InhStore.grant(INH_ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[INH_ID]
	e["lv"] = clampi(lv_to, 1, InhDefs.MAX_LV)
	e["xp"] = xp_to
	e["aw"] = clampi(aw_to, 0, 4)
	e["cnt"] = maxi(cnt_to, 0)
	e["perm"] = false
	InhStore.data()["bound"] = INH_ID
	InhStore.data()["eq"] = INH_ID
	var fr: Node = player.fruit
	if fr != null:
		fr.call("equipped_id", true)
		fr.call("refresh", INH_ID)


func _inh_desc() -> String:
	var fr: Node = player.fruit
	return "熟练 Lv%d 觉醒 %d/4 伤害 ×%.2f（PvP ×%.2f）时长 %.1f 冷却 %.1f" % [int(fr.get("lv")), int(fr.get("aw_n")), float(fr.call("dmg_k", false)),
			float(fr.call("dmg_k", true)), float(fr.call("dur_full")), float(fr.call("cd_full"))]


func _fruit_wanted() -> bool:
	for t: String in FRUIT_TAGS + (load("res://scripts/inherit/inherit_registry.gd") as GDScript).call("walk_tags"):
		if _only.has(t):
			return true
	return false


func _fruit_state() -> String:
	var fr: Node = player.fruit
	return "化龙=%s 剩 %.2f 秒 · 冷却 %.1f · 虚弱 %.2f · 神龙=%s · kit=%s · 觉醒剩 %.1f" % [str(fr.get("active")), float(fr.get("fruit_t")),
			float(fr.get("cd_t")), float(fr.get("weak_t")), str(fr.get("full_dragon")), str(player.kit.name) if player.kit != null else "-", player.air.awake_t]


func _skill_names() -> String:
	var out: Array = []
	for i in 4:
		out.append(str(player.kit.call("skill_name", i)))
	return " / ".join(out)


## 保证在化龙中（没化龙就清掉冷却吃一颗，等变身动作放完）
func _keep_fruit() -> void:
	var fr: Node = player.fruit
	if not bool(fr.get("active")):
		fr.set("cd_t", 0.0)
		fr.set("weak_t", 0.0)
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		if player.air.state == player.air.A.ATTACK:
			player.air._to_idle()
		if not bool(fr.call("eat")):
			say("FAIL 吃不了果实：" + _fruit_state())
		await wait(0.7)
		# 三期：传承登场演出（正面特写 ~1.7 秒）演完再往下走，不然下一招的连拍里镜头还在往回绕
		var g := 0
		while g < 150 and InhCine.node_of(player) != null:
			g += 1
			await get_tree().process_frame
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 12.0))


## 化龙中、且觉醒中（没觉醒就觉醒，等龙吟开场演完）
func _keep_fruit_awake() -> void:
	await _keep_fruit()
	if player.air.awake_t <= 0.0:
		_reset()
		_park(5.0)
		await wait(0.3)
		player.air.awaken = 100.0
		player.air.press_awaken()
		await wait(1.9)
		# 头一回觉醒（隐藏窗口里着色器现编）演出会拖长：等觉醒演出真的收了再往下走，不然下一招按在龙吟开场里被吞掉
		var g := 0
		while g < 120 and player.find_children("*", "Node", false, false).any(func(n: Node) -> bool: return n.get_script() == AwakenCine):
			g += 1
			await get_tree().process_frame
	player.air.awake_t = maxf(player.air.awake_t, 8.0)


func _fruit_takes(keys: Array) -> void:
	if player.fruit == null:
		say("FAIL 没有 Fruit 节点")
		return
	say("化龙果实走查：英雄技能 %s；%s" % [_skill_names(), _fruit_state()])
	if _only.has("fruit"):
		await _fruit_eat()
	if _only.has("fintro"):
		await _fruit_intro()      # 2026-11-27 化龙二期：变身演出连拍
	if _only.has("fbr"):
		await _fruit_breath()     # 2026-11-27 化龙二期：按住喷火 + 左右转向
	if _only.has("fcine"):
		await _fruit_cine()       # 2026-11-30 化龙三期 §一 / §二（工作者 P）：传承登场演出（特写 / 题字 / 界面收起恢复 / 打断收尾）+ 灵体龙魂绕身（函数在文件末尾）
	if _only.has("fen"):
		await _fruit_energy()     # 2026-11-30 化龙三期 §三（工作者 P）：龙息能量制（分三口喷完才进冷却、松手不进冷却、点火接着喷）
	for i in 4:
		var tag := "f" + str(keys[i])
		if _only.has(tag):
			await _keep_fruit()
			_dump_near("pre_" + tag)
			await _skill(i, tag, false)
			_dump_near("post_" + tag)
			say("%s 之后：%s；龙 kit 统计 %s" % [tag, _fruit_state(), str(player.kit.get("stat"))])
	if _only.has("fawk"):
		await _fruit_awaken()
	for i in 3:
		var tag2 := "fa" + str(keys[i])
		if _only.has(tag2):
			await _keep_fruit_awake()
			await _skill(i, tag2, true)
			say("%s 之后：%s；龙 kit 统计 %s" % [tag2, _fruit_state(), str(player.kit.get("stat"))])
	if _only.has("frider"):
		await _fruit_rider()      # 2026-11-27 化龙二期 C：觉醒驭龙（工作者 B；函数在文件末尾）
	if _only.has("fawake2"):
		await _fruit_awake2()     # 2026-11-30 化龙三期 §五（工作者 G）：先英雄觉醒再用传承 → 直接驭龙
	if _only.has("fgulp"):
		await _fruit_gulp()       # 2026-11-30 化龙三期 §五（工作者 G）：驭龙 R 索敌吞咬（咬中 / 扑空 / 只有野怪 = 老俯冲）
	if _only.has("fsum"):
		await _fruit_summon()     # 2026-11-30 化龙三期 §四（工作者 S）：平时 R 召出的飞龙（函数在文件末尾）
	if _only.has("frider") or _only.has("fsum") or _only.has("fgulp") or _only.has("fawake2") or _only.has("fcurl") or _only.has("fintro"):
		var SerpS: GDScript = load("res://scripts/heroes/dragon_serpent.gd")
		var cm := float(SerpS.get("curl_min"))
		# 变身盘上来（rider/GROW）、缩回（rider/SHRINK）、神龙降世盘旋（shenlong）、登场升龙（join：rider/WAIT）是故意盘成圈的，不算
		var worst := 9.0
		var who := ""
		var by: Dictionary = SerpS.get("curl_by")
		for tg: String in by.keys():
			if tg.begins_with("rider/GROW") or tg.begins_with("rider/SHRINK") or tg.begins_with("rider/WAIT") or tg.begins_with("shenlong") or tg.begins_with("intro"):
				continue
			if float(by[tg]) < worst:
				worst = float(by[tg])
				who = tg
		say("fcurl 龙身最小摊开度 %s：%.2f %s（头尾直线 / 全长；修之前飞龙冲撞掉头叠成一团 0.06，正常 U 形掉头 0.2 上下，< 0.15 = 缩成一团；不算故意盘圈的段）· 各段 < 0.3 的 %s · 剪圈 %s" % ["PASS" if worst >= 0.15 else "FAIL", minf(worst, cm) if who == "" else worst, who, str(by), str(SerpS.get("cut_by"))])
	if _only.has("far"):
		await _fruit_finisher()
	if _only.has("fend"):
		await _fruit_end_check()
	if _only.has("flock"):
		await _fruit_lock_check()
	if _only.has("faw2"):
		await _fruit_aw_slots(2)
	if _only.has("faw0"):
		await _fruit_aw_slots(0)
	if _only.has("fdmg"):
		await _fruit_dmg_check()
	if _only.has("fcnt"):
		await _fruit_cnt_check()
	if _only.has("fdrop"):
		await _fruit_drops()
	if _only.has("fraid"):
		await _fruit_raid()      # 最后跑：结算完会回主城（之后的走查没有木桩 / 关卡了）


## fruit：吃果实那一下，每 70 毫秒拍一张、约 1.5 秒
func _fruit_eat() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	_reset()
	_park(5.0)
	await wait(0.5)
	var hero_names := _skill_names()
	var ok := false
	if _use_input:
		_fire("fruit", true)
		await get_tree().process_frame
		await get_tree().process_frame
		_fire("fruit", false)
		ok = bool(fr.get("active"))
	else:
		ok = bool(fr.call("eat"))
	say("吃果实：%s，招 %s（%s），%s；技能 %s → %s；触屏字 %s" % [str(ok), player.air.move_id, player.air.state_name(), _fruit_state(), hero_names, _skill_names(),
			str([player.kit.call("touch_text", 0), player.kit.call("touch_text", 1), player.kit.call("touch_text", 2), player.kit.call("touch_text", 3)])])
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 1500 and n < 22:
		if Time.get_ticks_msec() - t0 >= n * 70:
			await snap("fruit_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	_dump_near("fruit")
	say("吃果实 %s：%s" % ["PASS" if ok and player.kit.name == "DragonKit" and float(fr.get("fruit_t")) > 12.0 else "FAIL", _fruit_state()])
	flush()
	await wait(0.4)


## fawk：化龙中觉醒（开场招应是龙吟 dr_awk；觉醒中化龙计时暂停）
func _fruit_awaken() -> void:
	var fr: Node = player.fruit
	await _keep_fruit()
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
		await wait(0.2)
	_reset()
	_park(5.0)
	await wait(0.4)
	player.air.awaken = 100.0
	var f0 := float(fr.get("fruit_t"))
	var ok := false
	if _use_input:
		_fire("gather", true)
		await get_tree().process_frame
		await get_tree().process_frame
		_fire("gather", false)
		ok = player.air.awake_t > 0.0
	else:
		ok = player.air.press_awaken()
	var mid := str(player.air.move_id)
	say("化龙中觉醒：%s，开场招 %s，觉醒 %.1f 秒；技能 %s" % [str(ok), mid, player.air.awake_t, _skill_names()])
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 2100 and n < 30:
		if Time.get_ticks_msec() - t0 >= n * 70:
			await snap("fawk_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var f1 := float(fr.get("fruit_t"))
	var paused := absf(f1 - f0) < 0.05
	say("fawk %s：开场招 %s（应为 dr_awk）· 化龙剩 %.2f → %.2f（2.1 秒后，暂停=%s）· 觉醒技能 %s · %s" % [
			"PASS" if ok and mid == "dr_awk" and paused and bool(fr.get("active")) else "FAIL", mid, f0, f1, str(paused), _skill_names(), _fruit_state()])
	flush()
	await wait(0.4)


## far：化龙觉醒 R 神龙降世：整段按 70 毫秒连拍到结束，断言觉醒和化龙都已结束
func _fruit_finisher() -> void:
	var fr: Node = player.fruit
	await _keep_fruit_awake()
	_reset()
	_park(7.0)
	await wait(0.5)
	_keep_awake()
	var name := str(player.kit.call("skill_name", 3))
	var t0 := Time.get_ticks_msec()
	if _use_input:
		_fire(str(Player.SKILL_ACTIONS[3]), true)
		await get_tree().process_frame
		_fire(str(Player.SKILL_ACTIONS[3]), false)
	else:
		player.kit.call("press", 3)
	say("far「%s」起手：招 %s，状态 %s" % [name, player.air.move_id, player.air.state_name()])
	var full_seen := false
	var bit_seen := false
	var n := 0
	var end_at := -1
	while Time.get_ticks_msec() - t0 < 7000:
		if bool(fr.get("full_dragon")):
			full_seen = true
		if (player.air.pvp_flags() & 128) != 0:
			bit_seen = true
		if not bool(fr.get("active")) and player.air.awake_t <= 0.0 and Time.get_ticks_msec() - t0 > 600 and end_at < 0:
			end_at = Time.get_ticks_msec()
		if end_at >= 0 and Time.get_ticks_msec() - end_at > 1000:
			break      # 化龙收了以后再拍 1 秒：看彩色停留 + 镜头混回去那段
		if Time.get_ticks_msec() - t0 >= n * 70 and n < 80:
			await snap("far_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var secs := ((end_at if end_at >= 0 else Time.get_ticks_msec()) - t0) * 0.001
	await wait(0.6)
	var d1: EnemyDummy = dummies[1]
	var mid_u := (d1.max_hp - d1.hp) / player.hero_base()
	var ok: bool = not bool(fr.get("active")) and player.air.awake_t <= 0.0 and str(fr.get("last_end")) == "finisher" and full_seen and mid_u > 2.0 \
			and player.kit.name == "HeroKit" and float(fr.get("cd_t")) > float(fr.call("cd_full")) - 2.5
	say("far %s「%s」：打掉 %s 单位，%.2f 秒后觉醒和化龙都收（结束原因 %s），神龙形态 %s（网络位 128 %s），换回英雄技能 %s；%s" % ["PASS" if ok else "FAIL", name, _dealt(),
			secs, str(fr.get("last_end")), str(full_seen), str(bit_seen), _skill_names(), _fruit_state()])
	flush()
	await wait(0.4)


## fend：15 秒跑完 → 换回英雄技能 + 虚弱 1.5 秒内闪现失败 + 冷却开始；英雄觉醒中吃不了果实
func _fruit_end_check() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
		await wait(0.2)
	_reset()
	_park(5.0)
	await wait(0.4)
	var hero_names := _skill_names()
	var ok_eat := bool(fr.call("eat"))
	var dur0 := float(fr.get("fruit_t"))
	var dragon_names := _skill_names()
	await wait(1.0)
	var dur1 := float(fr.get("fruit_t"))
	# 快进：剩 1 秒（DUR 已在上面量过 = 15、按真实时间在减）
	fr.set("fruit_t", 1.0)
	var g := 0
	while bool(fr.get("active")) and g < 400:
		g += 1
		if g == 40:
			await snap("fend_0")
		await get_tree().process_frame
	await snap("fend_1")
	var back_names := _skill_names()
	var kit_back := player.kit.name == "HeroKit"
	var end_why := str(fr.get("last_end"))      # 三期：下面「觉醒中能吃」那段会 end("reset")，结束原因先记下
	var weak0 := float(fr.get("weak_t"))
	var cd0 := float(fr.get("cd_t"))
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	if player.air.state == player.air.A.ATTACK:
		player.air._to_idle()
	player.dash_n = Player.DASH_MAX
	player.set("_blink_cd", 0.0)
	player.set("_dash_left", 0.0)
	var b_weak := player.blink()
	await wait(0.25)
	await snap("fend_2")
	await wait(1.5)
	player.set("_dash_left", 0.0)
	player.set("_blink_cd", 0.0)
	player.dash_n = Player.DASH_MAX
	if player.air.state == player.air.A.ATTACK:
		player.air._to_idle()
	var b_after := player.blink()
	var can_cd := bool(fr.call("can_eat"))
	await wait(0.4)
	# 英雄觉醒中吃不了果实
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	_reset()
	_park(5.0)
	await wait(0.4)
	player.air.awaken = 100.0
	var aw_ok := player.air.press_awaken()
	await wait(0.3)
	# 2026-11-30 化龙三期 §五：英雄觉醒中**能**吃了（直接进驭龙，细节在 fawake2 里测）—— 这里只看能吃、吃得下，再收掉
	var gw := 0
	while gw < 150 and player.find_children("*", "Node", false, false).any(func(n: Node) -> bool: return n.get_script() == AwakenCine):
		gw += 1
		await get_tree().process_frame
	var can_aw := bool(fr.call("can_eat"))
	var eat_aw := bool(fr.call("eat"))
	await wait(0.3)
	if bool(fr.get("active")):
		fr.call("end", "reset")
	player.air.end_awaken()
	await wait(1.9)
	var can_after_aw := bool(fr.call("can_eat"))
	# 上古传承：时长 / 冷却 / 虚弱从 def 读 + 熟练里程碑（Lv20 时长 +2、Lv25 冷却 ×0.9）：满级化龙 = 17 秒 / 31.5 秒 / 1.5 秒
	var dd := InhDefs.get_def(INH_ID)
	var want_dur := float(dd.get("dur", 15.0)) + InhStore.dur_bonus(INH_ID)
	var want_cd := float(dd.get("cd", 35.0)) * InhStore.cd_mult(INH_ID)
	var ok := ok_eat and absf(dur0 - want_dur) < 0.01 and dur1 < dur0 and dur1 > dur0 - 1.6 and kit_back and end_why == "time" \
			and weak0 > float(dd.get("weak", 1.5)) - 0.2 and not b_weak and b_after and cd0 > want_cd - 1.0 and cd0 <= want_cd + 0.01 and not can_cd and aw_ok and can_aw and eat_aw and can_after_aw
	say("fend 期望：时长 %.1f（def %.1f + 里程碑 %.1f）冷却 %.1f（def %.1f × %.2f）；%s" % [want_dur, float(dd.get("dur", 15.0)), InhStore.dur_bonus(INH_ID),
			want_cd, float(dd.get("cd", 35.0)), InhStore.cd_mult(INH_ID), _inh_desc()])
	say("fend %s：吃 %s（DUR %.2f，1 秒后 %.2f）· 技能 %s → %s → %s · 结束原因 %s，换回英雄 kit %s · 虚弱 %.2f 秒：闪现 %s（应失败），之后 %s（应成功）· 冷却 %.1f（能吃=%s）· 英雄觉醒中（%s）能吃=%s 吃了=%s（三期起应能吃）· 觉醒完能吃=%s" % [
			"PASS" if ok else "FAIL", str(ok_eat), dur0, dur1, hero_names, dragon_names, back_names, end_why, str(kit_back),
			weak0, str(b_weak), str(b_after), cd0, str(can_cd), str(aw_ok), str(can_aw), str(eat_aw), str(can_after_aw)])
	flush()
	await wait(0.4)


# ---------- 2026-11-27 化龙二期（工作者 A）的走查：fintro 变身演出 / fbr 按住喷火 + 左右转向 ----------

## fintro：变身演出连拍（每 60 毫秒一张、约 2.1 秒）+ 断言：巨龙 ≥ 24 米、龙头盘到离地 ≥ 10 米、龙吟时龙头在画面里、架势期间无敌、
## 镜头：三期起归传承登场演出（InheritCine 摆得下特写 = 接管到 1、演完归零；摆不下 = 二期的拉远 ≤ 0.7）；
## 演完龙魂 = 灵体小龙（约 4 米、半透明），之后 1.2 秒绕着人转（转过 ≥ 60°、离人 1.5 ~ 3.6 米），转到镜头和人之间时抬高 / 淡（不挡人）；
## 最后放两回远端的画面（FX_INTRO，二期 / 三期正面那套），看不报错
func _fruit_intro() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
		await wait(0.2)
	_reset()
	_park(5.0)
	await wait(0.6)
	var ok_eat := bool(fr.call("eat"))
	var kit: Node = player.kit
	var cam3 := get_viewport().get_camera_3d()
	var vs := get_viewport().get_visible_rect().size
	var t0 := Time.get_ticks_msec()
	var n := 0
	var max_len := 0.0
	var max_h := 0.0
	var max_k := 0.0
	var inv_mid := false
	var head_on := false
	var roar_at := -1.0
	var ghost_intro := false
	while Time.get_ticks_msec() - t0 < 2150:
		var el := (Time.get_ticks_msec() - t0) * 0.001
		var it: Dictionary = kit.get("_intro")
		if not it.is_empty():
			var s: Variant = it.get("s")
			if is_instance_valid(s) and s is Node3D:
				max_len = maxf(max_len, float((s as Node3D).get("length_m")))
				ghost_intro = ghost_intro or bool((s as Node3D).call("is_ghost"))
				var hp: Vector3 = ((s as Node3D).call("head_xf") as Transform3D).origin
				var gy: float = float(player.cam.floor_fn.call(hp.x, hp.z)) if player.cam.floor_fn.is_valid() else 0.0
				max_h = maxf(max_h, hp.y - gy)
				if bool(it.get("roared")) and roar_at < 0.0:
					roar_at = el
					if cam3 != null and not cam3.is_position_behind(hp):
						head_on = Rect2(Vector2.ZERO, vs).has_point(cam3.unproject_position(hp))
		max_k = maxf(max_k, player.cam.cine_k)
		if el > 0.4 and el < 1.0 and player.is_invuln():
			inv_mid = true
		if Time.get_ticks_msec() - t0 >= n * 60 and n < 36:
			await snap("fintro_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var cdb: Dictionary = InhCine.dbg
	var soul: Variant = kit.get("_soul")
	var soul_ok := false
	var slen := 0.0
	var swept := 0.0
	var r_lo := 99.0
	var r_hi := 0.0
	var block := 0
	var samples := 0
	if is_instance_valid(soul) and soul is Node3D:
		var sn := soul as Node3D
		slen = float(sn.get("length_m"))
		# 绕身：1.2 秒里每帧量龙头绕人转过的角度、离人多远；挡在镜头和人连线上（离线 < 0.8 米、又不够淡）记一次
		var t1 := Time.get_ticks_msec()
		var a_prev := INF
		var k2 := 0
		while Time.get_ticks_msec() - t1 < 1200:
			var c := player.center()
			var hp2: Vector3 = (sn.call("head_xf") as Transform3D).origin
			var d := Vector2(hp2.x - c.x, hp2.z - c.z)
			r_lo = minf(r_lo, d.length())
			r_hi = maxf(r_hi, d.length())
			var ang := atan2(d.y, d.x)
			if a_prev != INF:
				swept += absf(wrapf(ang - a_prev, -PI, PI))
			a_prev = ang
			var e0: Vector3 = cam3.global_position if cam3 != null else c - player.cam.flat_forward() * 8.0
			var ab := c - e0
			var u := clampf((hp2 - e0).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
			samples += 1
			if u > 0.15 and u < 0.85 and (e0 + ab * u).distance_to(hp2) < 0.8 and float(sn.call("alpha")) > 0.6:
				block += 1
			if Time.get_ticks_msec() - t1 >= k2 * 200 and k2 < 6:
				await snap("fintroO_%d" % k2)
				k2 += 1
			else:
				await get_tree().process_frame
		soul_ok = sn.visible and bool(sn.call("is_ghost")) and absf(slen - 4.2) < 0.4 and swept > deg_to_rad(60.0) and r_lo > 1.5 and r_hi < 3.6 and block == 0
	var cam_back := player.cam.cine_k <= 0.001
	var cam_ok := bool(cdb.get("cam_ok", false))
	var cam_rule := (cam_ok and max_k > 0.99) or (not cam_ok and max_k <= 0.701 and max_k > 0.4)
	var ok := ok_eat and max_len > 24.0 and max_h > 10.0 and head_on and cam_rule and cam_back and inv_mid and soul_ok and ghost_intro 			and (kit.get("_intro") as Dictionary).is_empty()
	say("fintro %s：吃 %s · 巨龙最长 %.1f 米（灵体 %s）、龙头最高离地 %.1f 米 · 龙吟 %.2f 秒时龙头在画面里 %s · 特写 %s 镜头接管最大 %.2f、演完归零 %s · 架势期间无敌 %s · 龙魂 灵体=%s 长 %.1f 米 绕身转过 %.0f° 离人 %.1f ~ %.1f 米 挡人 %d/%d 帧 · %s" % [
			"PASS" if ok else "FAIL", str(ok_eat), max_len, str(ghost_intro), max_h, roar_at, str(head_on), str(cam_ok), max_k, str(cam_back), str(inv_mid),
			str(is_instance_valid(soul) and soul is Node3D and bool((soul as Node3D).call("is_ghost"))), slen, rad_to_deg(swept), r_lo, r_hi, block, samples, _fruit_state()])
	flush()
	# 远端看到的变身（FX_INTRO）：在人右前方 20 米处放两回（二期那套 / 三期正面特写那套），各拍一张
	var KS: GDScript = load("res://scripts/heroes/kit_dragon.gd")
	var f0: Vector3 = player.cam.flat_forward()
	var rp := player.center() + f0 * 14.0 + f0.cross(Vector3.UP).normalized() * 12.0
	KS.call("remote_fx", int(KS.get("FX_INTRO")), rp, -f0, 0.0, Color.WHITE)
	await wait(1.0)
	await snap("fintroR_0")
	await wait(1.0)
	KS.call("remote_fx", int(KS.get("FX_INTRO")), rp, f0, 1.0, Color.WHITE)
	await wait(1.0)
	await snap("fintroR_1")
	flush()
	await wait(0.5)


func _touch_ev(tc: Node, idx: int, pos: Vector2, pressed: bool) -> void:
	# 网页版 touch_controls 每 0.12 秒和浏览器对一次在场手指（_sync_web）：这里造的触点浏览器里没有，会被当成丢了「抬起」就地松开
	# （技能摇杆跟着被撤、之后的拖动全不认 → 网页里 fbr 火流 0°）。按住期间停掉对账，松开再恢复
	if "_web_t" in tc:
		tc.set("_web_t", 1.0e9 if pressed else 0.0)
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = pos
	ev.pressed = pressed
	tc.call("_input", ev)


## 兜底：两帧后技能脚本还没收到这一下按下 / 松开（视口输入被关着时 Input.parse_input_event 只改按住状态、不派发），就把同一个动作直接推给视口
func _ensure_e(kit: Node, pressed: bool) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if bool(kit.get("_e_down")) != pressed:
		var ev := InputEventAction.new()
		ev.action = "air_shot"
		ev.pressed = pressed
		ev.strength = 1.0 if pressed else 0.0
		get_viewport().push_input(ev)
		say("（隐藏窗口：E %s 改由视口派发）" % ("按下" if pressed else "松开"))


func _drag_ev(tc: Node, idx: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	tc.call("_input", ev)


## fbr：按住 E 喷火。PC（桌面）：真按键按下 → 先按 A 微调 → 镜头往左转（模拟鼠标，转得比 120°/秒 快）→ 再往右转 → 提前松手；
## 触屏（--touch）：按住触屏的 E 键 → 往左拖 → 再往右拖 → 抬手。断言：吸气后开喷、火流先往左再往右（各 ≥ 25°）、转速不超过 120°/秒（留 15%）、
## 松手 0.12 秒内停火（原因 release、火量还剩）、停火那一刻冷却顶满、之后在转、收招回待机；
## 再按住不放 → 喷满 3 秒自己停（empty），中间木桩挨的 ≈ 1.5 单位 × 熟练倍率；远端画面 FX_BREATH → FX_BR_STEER 改方向 → FX_BR_STOP 收掉
func _fruit_breath() -> void:
	var fr: Node = player.fruit
	await _keep_fruit()
	if player.air.awake_t > 0.0:
		player.air.end_awaken()
		await wait(0.4)
	_reset()
	_park(6.0)
	await wait(0.8)
	# _ready 里关了视口输入（Godot 4 的 gui_disable_input 关的是整个视口的输入，不只是界面）：这一条要走真实的按键派发，先打开（鼠标 / 触摸照旧在 _input 里吞掉）
	get_viewport().gui_disable_input = false
	var kit: Node = player.kit
	var tc: Variant = m.get("touch")
	var touch: bool = tc != null and bool(m.get("_touch"))
	var cam := player.cam
	var bpos := Vector2.ZERO
	var idx := 7
	if touch:
		for b: Dictionary in tc.BUTTONS:
			if str(b["id"]) == "shot":
				bpos = tc.call("_btn_pos", b)
		_touch_ev(tc, idx, bpos, true)
	else:
		_fire("air_shot", true)
	await _ensure_e(kit, true)
	var g := 0
	while not bool(kit.call("breath_on")) and g < 150:
		g += 1
		await get_tree().process_frame
	var started := bool(kit.call("breath_on"))
	var inhale_ok := str(player.air.move_id) == "dr_e"
	var t_on := Time.get_ticks_msec()
	var last := t_on
	var lo := 0.0
	var hi := 0.0
	var max_rate := 0.0
	var win: Array = []
	var ad_rel := 0.0
	var fuel_1s := -1.0
	var n := 0
	var rel := 0.0
	var ss_seen := false
	while bool(kit.call("breath_on")):
		var now := Time.get_ticks_msec()
		var el := (now - t_on) * 0.001
		var step := (now - last) * 0.001
		last = now
		if el >= 2.5:
			break
		if touch:
			var dx := 0.0
			if el < 0.3:
				dx = 0.0
			elif el < 0.6:
				dx = -92.0 * (el - 0.3) / 0.3
			elif el < 0.9:
				dx = -92.0
			elif el < 1.2:
				dx = lerpf(-92.0, 92.0, (el - 0.9) / 0.3)
			else:
				dx = 92.0
			_drag_ev(tc, idx, bpos + Vector2(dx, -6.0))
			if not (kit.call("steer_state", 0) as Dictionary).is_empty():
				ss_seen = true
		else:
			if el < 0.3:
				Input.action_press("move_left")      # A 微调（往左）
			elif Input.is_action_pressed("move_left"):
				Input.action_release("move_left")
				ad_rel = rel
			if el >= 0.3 and el < 0.9:
				cam.yaw += 3.5 * step              # 鼠标往左甩（比火流的转速上限快）
			elif el >= 0.9:
				cam.yaw -= 3.5 * step              # 再往右甩
		var br: Dictionary = kit.get("_br")
		if not br.is_empty():
			rel = wrapf(float(br["yaw"]) - float(br["base"]), -PI, PI)
			# 转速：按 ≥ 0.4 秒的窗口量（采样时刻和引擎的帧不对齐，窗口太短会多算一帧、虚高三成）
			win.append(Vector2(el, rel))
			while win.size() > 2 and el - float((win[1] as Vector2).x) >= 0.4:
				win.pop_front()
			if el - float((win[0] as Vector2).x) >= 0.4:
				max_rate = maxf(max_rate, absf(rel - float((win[0] as Vector2).y)) / (el - float((win[0] as Vector2).x)))
			lo = minf(lo, rel)
			hi = maxf(hi, rel)
		if fuel_1s < 0.0 and el >= 1.0:
			fuel_1s = float(kit.call("breath_fuel"))
		if now - t_on >= n * 110 and n < 24:
			await snap("fbr_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	if Input.is_action_pressed("move_left"):
		Input.action_release("move_left")
	# 提前松手
	var t_rel := Time.get_ticks_msec()
	if touch:
		_touch_ev(tc, idx, bpos + Vector2(92.0, -6.0), false)
	else:
		_fire("air_shot", false)
	await _ensure_e(kit, false)
	g = 0
	while bool(kit.call("breath_on")) and g < 60:
		g += 1
		await get_tree().process_frame
	var stop_s := (Time.get_ticks_msec() - t_rel) * 0.001
	var sb: Dictionary = (kit.get("stat_br") as Dictionary).duplicate()
	var cd_full := float(kit.call("_cd_full", 0, false))
	var cd0 := float((kit.get("cds") as Array)[0])
	await snap("fbrS_0")
	await wait(0.5)
	var cd1 := float((kit.get("cds") as Array)[0])
	var idle := player.air.state != player.air.A.ATTACK
	# 2026-11-30 三期 §三（能量制）：松手不进冷却 —— 停火时冷却 ≈ 0、剩下的能量留着（原来断言的是「停火那一刻冷却顶满、之后在转」）
	var left := float(sb.get("left", 0.0))
	var ok1 := started and inhale_ok and hi > deg_to_rad(25.0) and lo < -deg_to_rad(25.0) and max_rate < 2.094 * 1.15 and stop_s < 0.12 \
			and str(sb.get("reason", "")) == "release" and float(sb.get("t", 9.0)) < 2.85 and fuel_1s > 0.55 and fuel_1s < 0.8 \
			and cd0 < 0.05 and cd1 < 0.05 and left > 0.15 and idle and (ss_seen or not touch) and (touch or ad_rel > deg_to_rad(8.0))
	say("fbr %s（%s）：开喷 %s（吸气招 %s）· 火流相对出手方向 左 %.0f° / 右 %.0f°（A 微调 %.0f°）· 最快转 %.0f°/秒（上限 120）· 1 秒时火量 %.2f · 松手 %.2f 秒后停（%s，喷了 %.2f 秒，%d 跳打中 %d）· 冷却 停火时 %.2f / 0.5 秒后 %.2f（满 %.1f；能量制：松手不进冷却）· 剩能量 %.2f 秒 · 收招 %s · 摇杆状态 %s" % [
			"PASS" if ok1 else "FAIL", "触屏" if touch else "PC", str(started), str(inhale_ok), rad_to_deg(hi), rad_to_deg(-lo), rad_to_deg(ad_rel), rad_to_deg(max_rate),
			fuel_1s, stop_s, str(sb.get("reason", "")), float(sb.get("t", 0.0)), int(sb.get("ticks", 0)), int(sb.get("hits", 0)), cd0, cd1, cd_full, left, str(idle), str(ss_seen)])
	flush()
	# 按住不放：喷满火量自己停，伤害 ≈ 上限
	_reset()
	_park(5.0)
	await wait(0.6)
	kit.call("press", 0)
	var t2 := Time.get_ticks_msec()
	g = 0
	while (not bool(kit.call("breath_on")) or Time.get_ticks_msec() - t2 < 600) and g < 200 and Time.get_ticks_msec() - t2 < 1500:
		g += 1
		await get_tree().process_frame
	while bool(kit.call("breath_on")) and Time.get_ticks_msec() - t2 < 6000:
		await get_tree().process_frame
	kit.call("release", 0)
	await wait(1.0)
	var sb2: Dictionary = kit.get("stat_br")
	var d1: EnemyDummy = dummies[1]
	var mid_u := (d1.max_hp - d1.hp) / player.hero_base()
	var want := 1.5 * float(fr.call("dmg_k", false))
	var cd_e := float((kit.get("cds") as Array)[0])
	var ok2 := str(sb2.get("reason", "")) == "empty" and absf(float(sb2.get("t", 0.0)) - 3.0) < 0.15 and mid_u > want * 0.85 and mid_u < want * 1.02 			and cd_e > float(kit.call("_cd_full", 0, false)) - 1.3      # 能量喷光才进冷却（停火后又等了 1 秒）
	say("fbr 按住不放 %s：%s 喷了 %.2f 秒（火量 3.0）· %d 跳 · 中间木桩 %.2f 单位（上限 %.2f）· 打掉 %s" % ["PASS" if ok2 else "FAIL", str(sb2.get("reason", "")),
			float(sb2.get("t", 0.0)), int(sb2.get("ticks", 0)), mid_u, want, _dealt()])
	# 远端：FX_BREATH 起一道 → FX_BR_STEER 转 46° → FX_BR_STOP 收
	var KS: GDScript = load("res://scripts/heroes/kit_dragon.gd")
	var f0: Vector3 = player.cam.flat_forward()
	var sd := f0.cross(Vector3.UP).normalized()
	var rp := player.center() + sd * 5.0 + f0 * 2.0
	KS.call("remote_fx", int(KS.get("FX_BREATH")), rp, f0, 18.0, Color.WHITE)
	await wait(0.3)
	var nd2 := f0.rotated(Vector3.UP, -0.8)
	KS.call("remote_fx", int(KS.get("FX_BR_STEER")), rp, nd2, 0.0, Color.WHITE)
	await wait(0.6)
	await snap("fbrR_0")
	var e: Array = KS.call("_rbr_near", rp)
	var turned := not e.is_empty() and ((e[1] as Dictionary)["d"] as Vector3).angle_to(nd2) < 0.12
	var rn: Variant = (e[0] as WeakRef).get_ref() if not e.is_empty() else null
	KS.call("remote_fx", int(KS.get("FX_BR_STOP")), rp, nd2, 0.0, Color.WHITE)
	await wait(0.1)
	var stopped := rn != null and is_instance_valid(rn) and not bool((rn as Node).get("active"))
	get_viewport().gui_disable_input = true
	say("fbr 远端 %s：起火 %s · 改方向后转过去 %s · 收火 %s" % ["PASS" if (turned and stopped) else "FAIL", str(not e.is_empty()), str(turned), str(stopped)])
	flush()
	await wait(0.5)


# ---------- 2026-11-26 上古传承的走查（opt-in：flock / faw2 / faw0 / fdmg / fraid）----------

## 收掉传承 / 觉醒，回到干净的起点
func _inh_clean() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
		await wait(0.3)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)


## 吃下去、等变身动作放完
func _inh_eat() -> bool:
	var fr: Node = player.fruit
	_reset()
	_park(5.0)
	await wait(0.4)
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	if player.air.state == player.air.A.ATTACK:
		player.air._to_idle()
	var ok := bool(fr.call("eat"))
	await wait(0.75)
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 12.0))
	return ok


## flock：新档的样子（化龙 Lv1、觉醒 0/4）→ 只有 E 能放；Z / Q / R 锁着：按了不出招、不记缓冲、冒「熟练 LvN 解锁」，界面拿到 locked / unlock_lv
func _fruit_lock_check() -> void:
	var fr: Node = player.fruit
	await _inh_clean()
	_inh_set(1, 0)
	var ok_eat: bool = await _inh_eat()
	var kit: Node = player.kit
	say("flock：吃 %s，%s；技能 %s" % [str(ok_eat), _inh_desc(), _skill_names()])
	var log0 := (kit.get("log_lines") as Array).size()
	var lp0 := int(kit.get("locked_presses"))
	var denied := true
	var buf_clean := true
	for i in [1, 2, 3]:
		_reset()
		if player.air.state == player.air.A.ATTACK:
			player.air._to_idle()
		await get_tree().process_frame
		kit.call("press", i)
		await get_tree().process_frame
		var mid := str(player.air.move_id)
		if player.air.state == player.air.A.ATTACK and (player.air._layer_moves as Dictionary).has(mid):
			denied = false
		if int(kit.get("_buf_i")) >= 0:
			buf_clean = false
		await wait(0.12)
		await snap("flock_%d" % i)
		await wait(0.5)
	var log1 := (kit.get("log_lines") as Array).size()
	var lp1 := int(kit.get("locked_presses"))
	var locks: Array = []
	var lvs: Array = []
	var readies: Array = []
	for i in 4:
		var inf: Dictionary = kit.call("skill_info", i)
		locks.append(bool(inf.get("locked", false)))
		lvs.append(int(inf.get("unlock_lv", 0)))
		readies.append(bool(inf.get("ready", false)))
	var hud_txt := ""
	var hud: Variant = m.get("hud")
	if hud != null and (hud.get("_sk_name") as Array).size() >= 2:
		hud_txt = str(((hud.get("_sk_name") as Array)[1] as Label).text).replace("\n", " ")
	# E 照放
	_reset()
	_park(5.0)
	await wait(0.4)
	kit.call("press", 0)
	await get_tree().process_frame
	var e_mid := str(player.air.move_id)
	var e_ok := player.air.state == player.air.A.ATTACK and e_mid == "dr_e"
	await wait(0.5)
	await snap("flock_e")
	var g := 0
	while player.air.state == player.air.A.ATTACK and g < 300:
		g += 1
		await get_tree().process_frame
	await wait(0.6)
	var dk := float(fr.call("dmg_k", false))
	var ok: bool = ok_eat and denied and buf_clean and log1 == log0 and lp1 - lp0 == 3 and locks == [false, true, true, true] and lvs == InhDefs.UNLOCK \
			and readies[1] == false and e_ok and absf(dk - 1.0) < 1e-4 and (hud_txt.contains("Lv%d" % int(InhDefs.UNLOCK[1])) or bool(m.get("_touch")))
	say("flock %s：Z / Q / R 按下去 出招=%s 缓冲=%s 记录 %d → %d 锁着按了 %d 下 · locked %s 解锁等级 %s ready %s · 桌面 Z 格「%s」· E 放出 %s（%s）打掉 %s · 伤害 ×%.2f · %s" % [
			"PASS" if ok else "FAIL", str(not denied), str(not buf_clean), log0, log1, lp1 - lp0, str(locks), str(lvs), str(readies), hud_txt, str(e_ok), e_mid, _dealt(), dk, _fruit_state()])
	flush()
	# 没有本命：果键不显示、吃不了（桌面第 5 格也藏）
	await _inh_clean()
	InhStore.data()["bound"] = ""
	InhStore.data()["eq"] = ""
	fr.call("equipped_id", true)
	await wait(0.3)
	var fr_box: Variant = hud.get("_fr_box") if hud != null else null
	var box_vis := fr_box != null and bool((fr_box as Control).visible)
	var tc: Variant = m.get("touch")
	var btn_vis := false
	if tc != null:
		for b: Dictionary in tc.BUTTONS:
			if str(b["id"]) == "fruit":
				btn_vis = bool(tc.call("_btn_on", b))
	var none_ok := not bool(fr.call("has_equip")) and not bool(fr.call("can_eat")) and not bool(fr.call("eat")) and not box_vis and not btn_vis
	say("flock 没装配 %s：has_equip=%s can_eat=%s 桌面第 5 格显示=%s 触屏果键显示=%s" % ["PASS" if none_ok else "FAIL", str(fr.call("has_equip")),
			str(fr.call("can_eat")), str(box_vis), str(btn_vis)])
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	await wait(0.4)


## faw2 / faw0：化龙觉醒 2/4（只有 E、Z 觉醒）/ 0/4 → 英雄觉醒时只有已觉醒的槽换成觉醒版；R 没觉醒 = 放的是召龙、不是终结技，觉醒和化龙都不收
func _fruit_aw_slots(n: int) -> void:
	var tag := "faw%d" % n
	var fr: Node = player.fruit
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, n)
	var ok_eat: bool = await _inh_eat()
	_reset()
	_park(5.0)
	await wait(0.3)
	player.air.awaken = 100.0
	var aw_ok := bool(player.air.press_awaken())
	var opener := str(player.air.move_id)
	var hero_am := str(player.hero_def.get("awake_move", ""))
	var t0 := Time.get_ticks_msec()
	var k := 0
	while Time.get_ticks_msec() - t0 < 1900 and k < 20:
		if Time.get_ticks_msec() - t0 >= k * 95:
			await snap("%s_awk_%02d" % [tag, k])
			k += 1
		else:
			await get_tree().process_frame
	var gg := 0
	while gg < 150 and player.find_children("*", "Node", false, false).any(func(nd: Node) -> bool: return nd.get_script() == AwakenCine):
		gg += 1
		await get_tree().process_frame
	player.air.awake_t = maxf(player.air.awake_t, 9.0)
	var kit: Node = player.kit
	var names := _skill_names()
	var awf: Array = []
	var tt: Array = []
	for i in 4:
		awf.append(bool((kit.call("skill_info", i) as Dictionary).get("aw", false)))
		tt.append(str(kit.call("touch_text", i)))
	var look_aw := bool(kit.call("_look_aw"))
	var f0 := float(fr.get("fruit_t"))
	# 联机状态位：64 化龙中 + 第 8 位起 6 位名录下标 + 第 14 位外形觉醒配色；远端（remote_player 的静态解码）照着挂化龙的外形、配色
	var flags := int(player.air.pvp_flags())
	var RP: GDScript = load("res://scripts/remote_player.gd")
	var net_code := (flags >> 8) & 63      # 2026-11-26 fix 轮：发的是名录下标 + 1（0 = 老版本没发；第 0 枚也发得出去）
	var net_idx := maxi(net_code - 1, 0)
	var net_ok := (flags & 64) != 0 and net_code == InhDefs.index_of(INH_ID) + 1 and ((flags & (1 << 14)) != 0) == (n > 0) \
			and bool(RP.call("_look_aw", flags)) == (n > 0) and (RP.call("_dbody", net_code) as GDScript).resource_path.ends_with("dragon_body.gd")
	say("%s 联机状态位 %d：下标 %d（%s）外形觉醒位 %s → 远端解码 外形 %s 金赤 %s · %s" % [tag, flags, net_idx, InhDefs.name_of(str(InhDefs.ROSTER[net_idx]["id"])),
			str((flags & (1 << 14)) != 0), (RP.call("_dbody", net_code) as GDScript).resource_path.get_file(), str(RP.call("_look_aw", flags)), "PASS" if net_ok else "FAIL"])
	# Q：觉醒中、Q 没觉醒 → 普通的神龙摆尾
	_reset()
	_park(5.0)
	await wait(0.4)
	player.air.awake_t = maxf(player.air.awake_t, 8.0)
	kit.call("press", 2)
	await get_tree().process_frame
	var q_mid := _rider_move(str(player.air.move_id))
	await wait(0.32)
	await snap(tag + "_q")
	var g2 := 0
	while player.air.state == player.air.A.ATTACK and g2 < 300:
		g2 += 1
		await get_tree().process_frame
	await wait(0.5)
	# R：R 没觉醒 → 召龙（不是神龙降世），放完觉醒和化龙都还在
	_reset()
	_park(7.0)
	await wait(0.4)
	player.air.awake_t = maxf(player.air.awake_t, 8.0)
	kit.call("press", 3)
	await get_tree().process_frame
	var r_mid := _rider_move(str(player.air.move_id))
	var t1 := Time.get_ticks_msec()
	var k2 := 0
	while Time.get_ticks_msec() - t1 < 1300:
		if Time.get_ticks_msec() - t1 >= k2 * 160:
			await snap("%s_r_%d" % [tag, k2])
			k2 += 1
		else:
			await get_tree().process_frame
	var g3 := 0
	while player.air.state == player.air.A.ATTACK and g3 < 300:
		g3 += 1
		await get_tree().process_frame
	await wait(0.8)
	var still := bool(fr.get("active")) and player.air.awake_t > 0.0 and str(fr.get("last_end")) != "finisher" and not bool(fr.get("full_dragon")) \
			and not bool(kit.get("_fin_pending"))
	var want_names := "焚天 / 裂空爪 / 神龙摆尾 / 召龙" if n == 2 else "龙息 / 龙爪 / 神龙摆尾 / 召龙"
	var want_aw: Array = [true, true, false, false] if n == 2 else [false, false, false, false]
	var want_op := "dr_awk" if n > 0 else hero_am
	var ok: bool = ok_eat and aw_ok and opener == want_op and names == want_names and awf == want_aw and look_aw == (n > 0) and q_mid == "dr_q" and r_mid == "dr_r" and still and net_ok
	say("%s %s：觉醒 %s 开场招 %s（应 %s）· 技能 %s（应 %s）· 按槽觉醒 %s · 按键字 %s · 外形转金赤 %s · Q 放 %s · R 放 %s · 放完 化龙=%s 觉醒剩 %.1f 结束原因 %s 神龙=%s · 化龙计时 %.2f（觉醒中暂停）· %s" % [
			tag, "PASS" if ok else "FAIL", str(aw_ok), opener, want_op, names, want_names, str(awf), str(tt), str(look_aw), q_mid, r_mid, str(fr.get("active")),
			player.air.awake_t, str(fr.get("last_end")), str(fr.get("full_dragon")), f0, _inh_desc()])
	flush()
	player.air.end_awaken()
	await wait(0.5)
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	await wait(0.4)


## 放一招、等它放完，返回三根木桩一共掉了多少单位
func _cast_units(i: int, dist: float) -> float:
	_reset()
	_park(dist)
	await wait(0.5)
	player.kit.call("press", i)
	await wait(0.2)
	var g := 0
	while player.air.state == player.air.A.ATTACK and g < 400:
		g += 1
		await get_tree().process_frame
	await wait(1.2)
	var s := 0.0
	for d: EnemyDummy in dummies:
		s += (d.max_hp - d.hp) / player.hero_base()
	return s


## fdmg：熟练伤害倍率两条路都乘上了 —— E 龙息（kit 自己判：kit_inherit._hit_one）Lv1 vs Lv30 应 ×1.58；
## Q 神龙摆尾（招式表的范围招：air_melee._layer_dk）Lv10 vs Lv30 应 ×1.58 / 1.18；PvP 封顶 ×1.30
func _fruit_dmg_check() -> void:
	var fr: Node = player.fruit
	var res := {}
	for row: Array in [[1, 0], [10, 2], [30, 0], [30, 2]]:
		await _inh_clean()
		_inh_set(int(row[0]), 0)
		await _inh_eat()
		res["%d_%d" % [row[0], row[1]]] = await _cast_units(int(row[1]), 5.0)
	var e_r := float(res["30_0"]) / maxf(float(res["1_0"]), 1e-4)
	var q_r := float(res["30_2"]) / maxf(float(res["10_2"]), 1e-4)
	var e_w := InhDefs.dmg_at(30) / InhDefs.dmg_at(1)
	var q_w := InhDefs.dmg_at(30) / InhDefs.dmg_at(10)
	var pvp := float(fr.call("dmg_k", true))
	var ok := float(res["1_0"]) > 0.3 and float(res["10_2"]) > 0.3 and absf(e_r - e_w) < e_w * 0.12 and absf(q_r - q_w) < q_w * 0.06 and absf(pvp - 1.3) < 1e-4
	say("fdmg %s：E 龙息 Lv1 %.2f → Lv30 %.2f 单位（×%.3f，应 ×%.3f）· Q 摆尾 Lv10 %.2f → Lv30 %.2f（×%.3f，应 ×%.3f）· PvP 封顶 ×%.2f" % [
			"PASS" if ok else "FAIL", float(res["1_0"]), float(res["30_0"]), e_r, e_w, float(res["10_2"]), float(res["30_2"]), q_r, q_w, pvp])
	flush()
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	await wait(0.4)


## fcnt（2026-11-27 §十四 照 Blox Fruits：本命传承）：化龙 ×0 份也能化、连化三回（只看冷却）、份数一直是 0、盘上也是 0；
## 冷却中按 → 吃不了；桌面第 5 格不写份数（冷却中写剩几秒）、触屏果键冷却中不可按；关卡复位（force_ground → reset）冷却清零、不花东西；
## 放弃本命 → 果键藏起来；花一份吃下 → 回来；替换（白盒给第二枚一份 def）要 force，换回化龙再花它一份
func _fruit_cnt_check() -> void:
	var fr: Node = player.fruit
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4, 0.0, 0)
	InhStore._save()      # 盘上先写成 0：之后化龙几回盘上都该还是 0
	fr.call("equipped_id", true)
	var c0 := InhStore.cnt(INH_ID)
	var used0 := int(fr.get("copies_used"))
	var eats: Array = []
	var cnts: Array = []
	var cd_block := true
	var hud_txt: Array = []
	var touch_usable: Array = []
	var tc: Variant = m.get("touch")
	var hud: Variant = m.get("hud")
	for k in 3:
		_reset()
		_park(5.0)
		await wait(0.4)
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		if player.air.state == player.air.A.ATTACK:
			player.air._to_idle()
		eats.append(bool(fr.call("eat")))
		await wait(0.3)
		if k == 0:
			await snap("fcnt_eat")
		cnts.append(InhStore.cnt(INH_ID))
		fr.call("end", "time")
		fr.set("weak_t", 0.0)
		await wait(0.25)
		# 冷却中：吃不了
		cd_block = cd_block and float(fr.get("cd_t")) > 0.0 and not bool(fr.call("can_eat")) and not bool(fr.call("eat"))
		if hud != null and hud.get("_fr_name") != null:
			hud_txt.append(str((hud.get("_fr_name") as Label).text))
		if tc != null:
			touch_usable.append(float((tc.call("_btn_state", "fruit") as Vector2).y))
		if k == 0:
			await snap("fcnt_cd")
		fr.set("cd_t", 0.0)
	var disk := -1
	var pth := "user://xiuxian_profile_selftest.json"
	if FileAccess.file_exists(pth):
		var js: Variant = JSON.parse_string(FileAccess.get_file_as_string(pth))
		if js is Dictionary and (js as Dictionary).get("inherit") is Dictionary:
			var own: Dictionary = ((js as Dictionary)["inherit"] as Dictionary).get("owned", {})
			disk = int((own.get(INH_ID, {}) as Dictionary).get("cnt", -1))
	var no_x := true
	for t: String in hud_txt:
		no_x = no_x and not t.contains("×")
	var hud_cd_ok := hud_txt.is_empty() or str(hud_txt[0]).ends_with("s") or bool(m.get("_touch"))      # 触屏不画桌面第 5 格
	var touch_cd_ok := touch_usable.is_empty() or float(touch_usable[0]) < 0.5
	# 关卡复位：不花东西、冷却清零
	_park(5.0)
	await wait(0.4)
	var eat_r := bool(fr.call("eat"))
	await wait(0.2)
	player.force_ground()
	var reset_ok := eat_r and not bool(fr.get("active")) and float(fr.get("cd_t")) <= 0.0 and InhStore.cnt(INH_ID) == 0
	# 放弃本命 → 果键藏；花一份吃下 → 回来
	await _inh_clean()
	InhStore.unequip()
	fr.call("equipped_id", true)
	await wait(0.3)
	var hidden := not bool(fr.call("has_equip")) and not bool(fr.call("eat"))
	var fr_box: Variant = hud.get("_fr_box") if hud != null else null
	var box_hidden := fr_box == null or not (fr_box as Control).is_visible_in_tree() or bool(m.get("_touch"))
	InhStore.grant(INH_ID, 1, 0, false, 1)
	var bind_ok := InhStore.bind(INH_ID) == "" and InhStore.cnt(INH_ID) == 0 and str(fr.call("equipped_id", true)) == INH_ID and bool(fr.call("has_equip"))
	# 替换：第二枚「能用」的传承（白盒塞 def），不带 force 拒绝；force 换过去；换回化龙要再花它一份
	var other := "tianyu_jianjue"
	InhDefs._def_cache[other] = InhDefs.get_def(INH_ID)
	InhStore.grant(other, 1, 0, false, 1)
	var e_rep := InhStore.bind(other)
	var rep1 := e_rep.begins_with(InhDefs.BIND_HINT) and InhStore.bound_id() == INH_ID
	var rep2 := InhStore.bind(other, true) == "" and str(fr.call("equipped_id", true)) == other and InhStore.cnt(other) == 0
	var back_no := InhStore.bind(INH_ID, true) == InhDefs.NO_COPY_HINT
	InhStore.grant(INH_ID, 1, 0, false, 1)
	var back := InhStore.bind(INH_ID, true) == "" and str(fr.call("equipped_id", true)) == INH_ID and InhStore.cnt(INH_ID) == 0
	InhDefs._def_cache.erase(other)
	var ok: bool = c0 == 0 and eats == [true, true, true] and cnts == [0, 0, 0] and disk == 0 and int(fr.get("copies_used")) == used0 and cd_block 			and no_x and hud_cd_ok and touch_cd_ok and reset_ok and hidden and box_hidden and bind_ok and rep1 and rep2 and back_no and back
	say("fcnt %s：本命化龙 ×%d 连化 %s 份数 %s 盘上 %d · 冷却中吃不了 %s · 第 5 格 %s（无「×」%s、冷却写秒 %s）触屏可按 %s · 复位 %s · 放弃本命果键藏 %s/%s · 花一份吃下 %s · 替换 要确认 %s「%s」/ force %s / 没份数换不回 %s / 再花一份换回 %s" % [
			"PASS" if ok else "FAIL", c0, str(eats), str(cnts), disk, str(cd_block), str(hud_txt), str(no_x), str(hud_cd_ok), str(touch_usable), str(reset_ok),
			str(hidden), str(box_hidden), str(bind_ok), str(rep1), e_rep, str(rep2), str(back_no), str(back)])
	flush()
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	await wait(0.4)


## fdrop（要 --tsb-level=mulan；2026-11-27 上古传承 DESIGN §十三）：大世界地上的传承材料 / 碎片不用模型、用界面图标做公告板——
## 三种材料 + 五阶碎片排一排拍近景（fdrop_near）/ 退远 40 米拍远景（fdrop_far：远处放大还认得出）；落地弹一下（fdrop_pop）；
## 走近了自己吸过来记账（fdrop_fly，不占格、不用点拾取）；再杀一圈普通怪，掉在地上的传承物应是图标掉落（fdrop_mobs）
func _fruit_drops() -> void:
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var lvl: Variant = m.get("level")
	var mgr: Variant = lvl.get("raid") if lvl != null else null
	if mgr == null or not bool(mgr.get("running")):
		say("fdrop FAIL：没有在跑的 raid_manager（要配 --tsb-level=mulan）")
		return
	await _inh_clean()
	mgr.set("_credits", -1.0e9)
	mgr.set("_rival_t", 1.0e9)
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()
	for pk0: Variant in (mgr.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk0):
			(pk0 as Node).queue_free()
	(mgr.get("_pickups") as Array).clear()
	player.set_realm(0, false)
	var ri := int(mgr.get("region"))
	var fwd: Vector3 = player.cam.flat_forward()
	var o: Vector3 = player.global_position
	# 2026-11-27 复核：远景要真看得见那一排（上一版远景整屏是一根树干）——四个方向里挑一个从 40 米外、抬高 6 米看过去不被挡的
	var space := player.get_world_3d().direct_space_state
	var dir_k := -1
	for k in 4:
		var dk := fwd.rotated(Vector3.UP, PI * 0.5 * float(k))
		var row_c := o + dk * 7.5
		row_c.y = float(mgr.call("_ground", row_c.x, row_c.z)) + 1.2
		var eye := o - dk * 40.0
		eye.y = float(mgr.call("_ground", eye.x, eye.z)) + 7.5
		var rq := PhysicsRayQueryParameters3D.create(eye, row_c)
		rq.exclude = [player.get_rid()]
		if space.intersect_ray(rq).is_empty():
			fwd = dk
			dir_k = k
			break
	var side := fwd.cross(Vector3.UP).normalized()
	var yaw := atan2(-fwd.x, -fwd.z)
	var items: Array = []
	for mk: Array in InhDefs.MATS:
		items.append(InhDefs.mat_item(str(mk[0]), 1))
	for t in 5:
		items.append(InhDefs.shard_item(t, 1))
	var made: Array = []
	for i in items.size():
		var q: Vector3 = o + fwd * 7.5 + side * (float(i) - 3.5) * 1.75
		q.y = float(mgr.call("_ground", q.x, q.z))
		mgr.call("_drop_item", q, items[i], 999.0)
		made.append((mgr.get("_pickups") as Array).back())
	var icon_ok := 0
	for pk: Variant in made:
		var has_icon := false
		var has_model := false
		for n: Node in (pk as Node).find_children("*", "MeshInstance3D", true, false):
			var mo: Material = (n as MeshInstance3D).material_override
			if mo is ShaderMaterial and (mo as ShaderMaterial).shader != null and (mo as ShaderMaterial).shader.resource_path.ends_with("inherit_drop_icon.gdshader"):
				has_icon = true
			elif not (mo is ShaderMaterial) and not ((n as MeshInstance3D).mesh is QuadMesh):
				has_model = true
		if has_icon and not has_model and bool(pk.call("is_inh")):
			icon_ok += 1
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	await wait(1.0)
	await snap("fdrop_near")
	# 远景：退 40 米、抬高 6 米往下看（远处放大从底边往上长：图标下半截不该再被地面切平）
	var back: Vector3 = o - fwd * 40.0
	back.y = float(mgr.call("_ground", back.x, back.z)) + 6.0
	player.global_position = back
	player.velocity = Vector3.ZERO
	player.cam.snap(yaw, -0.2, player.cam.zoom)
	var g_far := 0.0
	while g_far < 1.0:
		player.global_position = back      # 炼气在空中会往下掉：拍之前一直按在这个高度
		player.velocity = Vector3.ZERO
		await wait(0.1)
		g_far += 0.1
	await snap("fdrop_far")
	say("fdrop 远景方向 %d（-1 = 四个方向都有遮挡，用原来的）" % dir_k)
	player.global_position = o
	player.velocity = Vector3.ZERO
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	await wait(0.5)
	# 落地弹一下（正常掉落的 grace 0.45：人离得远，不会被吸）
	var pq: Vector3 = o + fwd * 4.0 + side * 8.0
	pq.y = float(mgr.call("_ground", pq.x, pq.z))
	mgr.call("_drop_item", pq, InhDefs.shard_item(3, 1), 0.45)
	await wait(0.12)
	await snap("fdrop_pop")
	# 走近吸过来：前三件（三种材料）放开 grace，人站到第二件旁边 2.5 米
	var m0 := (mgr.get("inh_mats") as Dictionary).duplicate()
	for i in 3:
		(made[i] as Node).set("grace", 0.0)
	var near_q: Vector3 = (made[1] as Node3D).global_position - fwd * 2.5
	near_q.y = float(mgr.call("_ground", near_q.x, near_q.z)) + 0.3
	player.global_position = near_q
	player.velocity = Vector3.ZERO
	await wait(0.22)
	await snap("fdrop_fly")
	await wait(1.4)
	var m1: Dictionary = mgr.get("inh_mats")
	var got_all := true
	for mk2: Array in InhDefs.MATS:
		if int(m1.get(mk2[0], 0)) != int(m0.get(mk2[0], 0)) + 1:
			got_all = false
	var gone := 0
	for i in 3:
		if not is_instance_valid(made[i]) or (made[i] as Node).is_queued_for_deletion():
			gone += 1
	var listed := 0
	for pk2: Variant in (mgr.get("near_loot") as Array):
		if is_instance_valid(pk2) and bool(pk2.call("is_inh")):
			listed += 1
	await snap("fdrop_got")
	# 2026-11-27 复核 ①：神识一扫扫过地上剩下的五片碎片——影子网格不该挂到图标 / 光晕那两片公告板上（它的影子不朝镜头，会画成斜着的大方片）
	var ss_ghosts := -1
	var ss: Variant = mgr.get("shenshi")
	if ss != null:
		player.global_position = o
		player.velocity = Vector3.ZERO
		player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
		(ss as Node).set("cd_left", 0.0)
		(ss as Node).call("scan")
		await wait(0.8)
		ss_ghosts = 0
		for pk5: Variant in (mgr.get("_pickups") as Array):
			if is_instance_valid(pk5) and bool(pk5.call("is_inh")):
				for n5: Node in (pk5 as Node).find_children("*", "MeshInstance3D", true, false):
					var mo5: Material = (n5 as MeshInstance3D).material_override
					var own := mo5 is ShaderMaterial and (mo5 as ShaderMaterial).shader != null and (mo5 as ShaderMaterial).shader.resource_path.contains("inherit_drop_")
					if n5.has_meta("shenshi_ghost") and not own:
						ss_ghosts += 1
		await snap("fdrop_ss")
	# 复核 ②：空战悬在半空（脚离地 ~3.7 米、水平 3 米）也吸得到（以前按脚底的三维距离 4.2 米，悬空打怪的掉落都吸不到）
	var hover_ok := false
	var hq: Vector3 = o - side * 8.0
	hq.y = float(mgr.call("_ground", hq.x, hq.z))
	var lj0 := int((mgr.get("inh_mats") as Dictionary).get("lingjing", 0))
	mgr.call("_drop_item", hq, InhDefs.mat_item("lingjing", 1), 0.0)
	var r_keep := int(player.realm_idx)
	var r_h := 0
	while r_h < 9 and not player.is_light_mode():
		r_h += 1
		player.set_realm(r_h, false)
	var air_in := bool(player.enter_air_combat())
	var hp_pos := hq - fwd * 3.0 + Vector3.UP * 3.7
	var g_h := 0.0
	while g_h < 1.6:
		player.global_position = hp_pos
		player.velocity = Vector3.ZERO
		await wait(0.1)
		g_h += 0.1
		if g_h > 0.25 and g_h < 0.36:
			await snap("fdrop_hover")
	var lj1 := int((mgr.get("inh_mats") as Dictionary).get("lingjing", 0))
	hover_ok = air_in and lj1 == lj0 + 1
	say("fdrop 神识扫过：挂到传承图标上的影子网格 %d 个（应 0）· 悬空吸取 %s：空战=%s 灵晶 %d → %d（脚离地 3.7 米、水平 3 米）" % [
			ss_ghosts, "PASS" if hover_ok else "FAIL", str(air_in), lj0, lj1])
	player.force_ground()
	player.set_realm(r_keep, false)
	# §十八：碎片分五阶记账——每阶记一堆（t + 1 个），局内账 inh_shards 的那一阶正好加这么多、别的阶不动
	var sb0: Array = (mgr.get("inh_shards") as Array).duplicate()
	for t3 in 5:
		mgr.call("_take", InhDefs.shard_item(t3, t3 + 1), true)
	var sb1: Array = mgr.get("inh_shards")
	var tier_ok := sb1.size() == 5
	for t3 in 5:
		tier_ok = tier_ok and int(sb1[t3]) == int(sb0[t3]) + t3 + 1
	say("fdrop 五阶碎片分账 %s：%s → %s（每阶 +1 / +2 / +3 / +4 / +5）· 名字 %s" % ["PASS" if tier_ok else "FAIL", str(sb0), str(sb1), InhDefs.shard_item(4, 1)["name"]])
	# §二十五（12-08 碎片掉率 ×约 10）：① 顶部「获得」——接连捡到几阶碎片并成一条滚数「传承碎片 +7（灵 ×2 · 凡 ×5）」，只有一阶照旧「玄阶碎片 ×2」；
	# ② 普通怪掉的同种碎片落在旁边已有的一堆附近（2.6 米内）就并进那一堆
	var hud2: Variant = mgr.get("hud")
	var feed_ok := false
	var feed_s := "-"
	if hud2 != null:
		await wait(3.2)      # 前面的「获得」条都淡掉
		var nf0 := int(hud2.get("n_feed"))
		hud2.call("feed", InhDefs.shard_item(0, 3), 1)
		await wait(0.3)
		hud2.call("feed", InhDefs.shard_item(1, 2), 1)
		await wait(0.3)
		hud2.call("feed", InhDefs.shard_item(0, 2), 1)
		await wait(0.25)
		var nt: Node = hud2.get("_note")
		var all0 := str(nt.call("text_of", "inh_shard"))      # 2026-12-09 右上角提示队列：「获得 传承碎片 +7 （灵 ×2 · 凡 ×5）」
		await snap("fdrop_feed")
		var one_row := int(hud2.get("n_feed")) == nf0 + 1
		await wait(3.2)
		hud2.call("feed", InhDefs.shard_item(2, 2), 1)
		await wait(0.2)
		var all1 := str(nt.call("text_of", "inh_shard"))
		var single := all1.contains("玄阶碎片 ×2") and not all1.contains("（")
		feed_ok = one_row and all0.contains("传承碎片 +7") and all0.contains("（灵 ×2 · 凡 ×5）") and single
		var nm_t := all0
		var cn_t := ""
		var dt_t := ""
		feed_s = "%s %s %s（一条=%s，单阶「%s」）" % [nm_t, cn_t, dt_t, str(one_row), all1]
	var mq: Vector3 = o + side * 10.0 + fwd * 14.0
	mq.y = float(mgr.call("_ground", mq.x, mq.z))
	mgr.call("_drop_item", mq, InhDefs.shard_item(1, 1), 0.45)
	var mpk: Node3D = (mgr.get("_pickups") as Array).back()
	await wait(1.0)
	var at: Vector3 = mpk.global_position
	var mg_same := bool(mgr.call("_inh_merge", at + Vector3(0.8, 0.0, 0.6), InhDefs.shard_item(1, 2)))
	var mg_other := bool(mgr.call("_inh_merge", at, InhDefs.shard_item(2, 1)))
	var mg_far := bool(mgr.call("_inh_merge", at + Vector3(8.0, 0.0, 0.0), InhDefs.shard_item(1, 1)))
	var merge_ok := mg_same and not mg_other and not mg_far and int((mpk.get("item") as Dictionary).get("n", 0)) == 3
	say("fdrop §二十五 %s：获得条 %s · 地上并堆 同阶旁边=%s 别阶=%s 远处=%s → 那一堆 ×%d（应 3）" % ["PASS" if feed_ok and merge_ok else "FAIL", feed_s,
			str(mg_same), str(mg_other), str(mg_far), int((mpk.get("item") as Dictionary).get("n", 0))])
	# 杀一圈普通怪：掉在地上的传承物是图标掉落
	player.global_position = o
	player.velocity = Vector3.ZERO
	for pk3: Variant in (mgr.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk3):
			(pk3 as Node).queue_free()
	(mgr.get("_pickups") as Array).clear()
	var mobs := _raid_ring(mgr, RaidData, ri, 30, 0, 11.0)
	await wait(0.5)
	_raid_kill(mobs)
	await wait(1.0)
	var inh_n := 0
	var other_n := 0
	for pk4: Variant in (mgr.get("_pickups") as Array):
		if is_instance_valid(pk4):
			if bool(pk4.call("is_inh")):
				inh_n += 1
			elif not bool(pk4.call("is_chest")):
				other_n += 1
	player.cam.snap(yaw, -0.5, player.cam.zoom * 1.6)
	await wait(0.6)
	await snap("fdrop_mobs")
	# §十四 掉率压低以后（普通怪一只约 2.5% 掉一件传承物）30 只的期望不到 1 件：期望 ≥ 3 件才要求至少见到一件
	var p_none := 1.0
	var md: Dictionary = InhDefs.DROPS["mob"]
	for mm: Array in md.get("mats", []):
		p_none *= 1.0 - float(mm[1])
	p_none *= 1.0 - float((md.get("shard", [0.0, 0]) as Array)[0])
	var exp_n := float(mobs.size()) * (1.0 - p_none)
	say("fdrop 杀 %d 只普通怪：期望地上传承物 %.1f 件，实得 %d 件" % [mobs.size(), exp_n, inh_n])
	var ok := icon_ok == items.size() and got_all and gone == 3 and listed == 0 and (inh_n >= 1 or exp_n < 3.0) and ss_ghosts == 0 and hover_ok and tier_ok and feed_ok and merge_ok
	say("fdrop %s：图标掉落 %d/%d（无模型）· 走近吸走 %d/3、材料各 +1=%s、拾取卡片里列了 %d 件传承物 · 杀 %d 只普通怪：地上传承图标 %d 件、别的单件 %d 件 · 本局材料 %s 碎片 %s" % [
			"PASS" if ok else "FAIL", icon_ok, items.size(), gone, str(got_all), listed, mobs.size(), inh_n, other_n, str(mgr.get("inh_mats")), str(mgr.get("inh_shards"))])
	flush()
	await wait(0.4)


## fraid（要 --tsb-level=mulan）：大世界里化龙杀怪 → 熟练经验（传承中 / 虚弱期内才给、被境界压制 ×0.25）、头顶「传承熟练 +N」、
## 精英的遗物里有兽骨（开箱直接记账、不进背包，提示带图标）→ 结算（--tsb-fraid-dead = 身死：材料 / 碎片留一半）→ 存档里化龙升级、材料入账
func _fruit_raid() -> void:
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var lvl: Variant = m.get("level")
	var mgr: Variant = lvl.get("raid") if lvl != null else null
	if mgr == null or not bool(mgr.get("running")):
		say("fraid FAIL：没有在跑的 raid_manager（要配 --tsb-level=mulan）")
		return
	var fr: Node = player.fruit
	var dead := OS.get_cmdline_user_args().has("--tsb-fraid-dead")
	await _inh_clean()
	# 清场：压住刷怪和 AI 修士
	mgr.set("_credits", -1.0e9)
	mgr.set("_rival_t", 1.0e9)
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()
	player.set_realm(0, false)      # 炼气在草原不受压制
	var ri := int(mgr.get("region"))
	_inh_set(1, 0, 285.0)           # Lv1 差 15 点到 Lv2
	var lv0 := InhStore.lv(INH_ID)
	var xp0 := InhStore.xp(INH_ID)
	var m0 := {}
	for mk: Array in InhDefs.MATS:
		m0[mk[0]] = InhStore.mat(str(mk[0]))
	var s0 := InhStore.shard_arr()      # §十八 五阶碎片
	var ok_eat: bool = await _inh_eat()
	var x_start := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	# 一、化龙中：一圈 6 只普通 + 1 只精英
	var mobs := _raid_ring(mgr, RaidData, ri, 7, 1, 7.0)
	await wait(0.5)
	var want := 0
	for mb: Node3D in mobs:
		want += InhDefs.kill_exp(float(mb.get("xp_k")))
	player.kit.call("press", 0)
	await wait(0.3)
	var pk_before: Array = (mgr.get("_pickups") as Array).duplicate()
	var sg_pre := int((mgr.get("inh_mats") as Dictionary).get("shougu", 0))
	var sh_pre := 0
	for v0: Variant in (mgr.get("inh_shards") as Array):
		sh_pre += int(v0)
	_raid_kill(mobs)
	var float_seen := false
	var t0 := Time.get_ticks_msec()
	var k := 0
	while Time.get_ticks_msec() - t0 < 1500:
		for f: Dictionary in (mgr.get("_inh_fl") as Array):
			if not bool(f.get("warm", false)) and str((f["label"] as Label3D).text).begins_with("传承熟练 +"):
				float_seen = true
		if Time.get_ticks_msec() - t0 >= k * 180:
			await snap("fraid_kill_%d" % k)
			k += 1
		else:
			await get_tree().process_frame
	var got1 := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0)) - x_start
	# 精英的遗物：兽骨 ×3 一定有；开箱 → 记账，不进背包
	var chest: Node3D = null
	for pk: Variant in (mgr.get("_pickups") as Array):
		if is_instance_valid(pk) and str(pk.get("title")) == "精英的遗物":
			chest = pk
	var chest_inh := 0
	if chest != null:
		for it: Dictionary in (chest.get("items") as Array):
			if str(it.get("kind", "")).begins_with("inh_"):
				chest_inh += 1
	# 2026-11-30 起本机的箱子掉出来那一刻就炸开（raid_manager.spill）、没有「精英的遗物」箱子了：认这一圈新落地的传承物（12-08 §二十五 补的）
	var spilled := _new_inh_drops(mgr, pk_before) if chest == null else []
	chest_inh += spilled.size()
	var bag_n0 := (mgr.get("bag") as Array).size()
	var sg0 := int((mgr.get("inh_mats") as Dictionary).get("shougu", 0))
	if chest == null:
		# 炸开的东西落在人旁边（4.2 米内）的已经自己吸过来记了账：从杀之前的数算起
		var sh_now := 0
		for v1: Variant in (mgr.get("inh_shards") as Array):
			sh_now += int(v1)
		chest_inh += (1 if sg0 > sg_pre else 0) + (1 if sh_now > sh_pre else 0)
		sg0 = sg_pre
	if chest != null:
		player.global_position = chest.global_position + Vector3(1.2, 0.6, 0.0)
		await wait(0.7)
		mgr.call("pick_up", chest, -1)
	for sp: Node3D in spilled:
		if is_instance_valid(sp):
			mgr.call("pick_up", sp, -1)
	await wait(0.3)
	await snap("fraid_chest")
	var sg1 := int((mgr.get("inh_mats") as Dictionary).get("shougu", 0))
	var bag_inh := 0
	for it2: Dictionary in (mgr.get("bag") as Array):
		if str(it2.get("kind", "")).begins_with("inh_"):
			bag_inh += 1
	# 二、虚弱期内也算；虚弱过了不算
	fr.call("end", "time")
	var mw := _raid_ring(mgr, RaidData, ri, 1, 0, 6.0)
	await wait(0.2)
	var xa := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	_raid_kill(mw)
	await wait(0.2)
	var got_weak := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0)) - xa
	await wait(1.8)
	var mx := _raid_ring(mgr, RaidData, ri, 1, 0, 6.0)
	await wait(0.2)
	var xb := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	_raid_kill(mx)
	await wait(0.2)
	var got_after := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0)) - xb
	# 三、境界压制 ×0.25
	player.set_realm(4, false)
	fr.set("cd_t", 0.0)
	await _inh_eat()
	var ms := _raid_ring(mgr, RaidData, ri, 1, 0, 6.0)
	await wait(0.2)
	var want_s := InhDefs.kill_exp(float(ms[0].get("xp_k")), false, true) if not ms.is_empty() else -1
	var xc := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	_raid_kill(ms)
	await wait(0.2)
	var got_s := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0)) - xc
	player.set_realm(0, false)
	# 四、游荡首领：熟练 280；遗藏里兽骨 ×4、灵晶 ×3（古魂 / 碎片各 50%）
	var bq: Vector3 = player.global_position + player.cam.flat_forward() * 8.0
	bq.y = float(mgr.call("_ground", bq.x, bq.z))
	var boss: Node3D = mgr.call("_spawn_mob", int((RaidData.get("REGIONS") as Array)[ri]["boss"]), ri, bq, false)
	(mgr.get("_mobs") as Array).append(boss)
	await wait(0.4)
	var xd := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	var is_boss := bool(boss.get("boss"))
	var pk_b0: Array = (mgr.get("_pickups") as Array).duplicate()
	_raid_kill([boss])
	await wait(0.4)
	var got_b := float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0)) - xd
	var bchest: Node3D = null
	for pk2: Variant in (mgr.get("_pickups") as Array):
		if is_instance_valid(pk2) and str(pk2.get("title")).ends_with("的遗藏"):
			bchest = pk2
	var b_inh: Array = []
	if bchest != null:
		for it3: Dictionary in (bchest.get("items") as Array):
			if str(it3.get("kind", "")).begins_with("inh_"):
				b_inh.append("%s×%d" % [str(it3.get("name", "")), int(it3.get("n", 1))])
		player.global_position = bchest.global_position + Vector3(1.2, 0.6, 0.0)
		await wait(0.7)
		mgr.call("pick_up", bchest, -1)
		await wait(0.35)
		await snap("fraid_boss")
	else:
		# 2026-11-30 起遗藏掉出来就炸开（spill）：认首领倒下后新落地的传承物，一件件拾取（12-08 §二十五 补的）
		var bsp := _new_inh_drops(mgr, pk_b0)
		for sp2: Node3D in bsp:
			var it4: Dictionary = sp2.get("item")
			b_inh.append("%s×%d" % [str(it4.get("name", "")), int(it4.get("n", 1))])
		await wait(0.9)
		await snap("fraid_boss")
		for sp2: Node3D in bsp:
			if is_instance_valid(sp2):
				mgr.call("pick_up", sp2, -1)
		await wait(0.35)
	var bw: Array = (InhDefs.DROPS["boss_wander"] as Dictionary)["mats"]
	var bj := "、".join(b_inh)
	var boss_ok := is_boss and absf(got_b - 280.0) < 0.5 and b_inh.size() >= 2 and bj.contains("兽骨×%d" % int(bw[0][2])) and bj.contains("灵晶×%d" % int(bw[1][2]))      # 照 DROPS 表（§十四 改过数）
	say("fraid 游荡首领 %s：熟练 +%.0f（应 +280）遗藏里传承物 %s" % ["PASS" if boss_ok else "FAIL", got_b, "、".join(b_inh)])
	var run_v :=float((fr.get("run_exp") as Dictionary).get(INH_ID, 0.0))
	var proj := int((mgr.get("_inh_proj") as Dictionary).get(INH_ID, 0))      # 局内提示过的等级（攒够了升 Lv2）
	var bag_m: Dictionary = (mgr.get("inh_mats") as Dictionary).duplicate()
	var bag_s: Array = (mgr.get("inh_shards") as Array).duplicate()
	say("fraid 局内：杀 %d 只 熟练 +%.0f（应 +%d）飘字 %s · 精英遗物里传承物 %d 件、开箱兽骨 %d → %d、背包里传承物 %d 件（背包 %d → %d 件）· 虚弱期内 +%.0f、虚弱过了 +%.0f · 压制 +%.0f（应 +%d）· 本局材料 %s 碎片 %s · 熟练合计 %.0f" % [
			mobs.size(), got1, want, str(float_seen), chest_inh, sg0, sg1, bag_inh, bag_n0, (mgr.get("bag") as Array).size(), got_weak, got_after, got_s, want_s,
			str(bag_m), str(bag_s), run_v])
	flush()
	# 四、结算
	mgr.call("_finish", not dead)
	await wait(0.9)
	await snap("fraid_result")
	flush()
	var lv1 := InhStore.lv(INH_ID)
	var want_lv := lv0
	var xx := xp0 + run_v
	while want_lv < InhDefs.MAX_LV and xx >= float(InhDefs.xp_need(want_lv)):
		xx -= float(InhDefs.xp_need(want_lv))
		want_lv += 1
	var xp1 := InhStore.xp(INH_ID)
	var tot0 := float(InhDefs.xp_total(lv0)) + xp0
	var tot1 := float(InhDefs.xp_total(lv1)) + xp1
	var mats_ok := true
	var mline: Array = []
	for mk2: Array in InhDefs.MATS:
		var kk := str(mk2[0])
		var n := int(bag_m.get(kk, 0))
		var want_n := n if not dead else InhDefs.death_keep_mat(kk, n)
		var have := InhStore.mat(kk) - int(m0[kk])
		mline.append("%s +%d（局内 %d，应 +%d）" % [mk2[1], have, n, want_n])
		if have != want_n:
			mats_ok = false
	for t2 in InhDefs.TIERS.size():      # §十八：每阶各自对账（身死：凡 / 灵 / 玄留一半向下取整，天 / 神向上取整）
		var bn := int(bag_s[t2]) if t2 < bag_s.size() else 0
		var want2 := bn if not dead else InhDefs.death_keep_shard(t2, bn)
		var got2 := InhStore.shards(t2) - int(s0[t2])
		if bn > 0 or got2 != 0:
			mline.append("%s +%d（局内 %d，应 +%d）" % [InhDefs.shard_name(t2), got2, bn, want2])
		if got2 != want2:
			mats_ok = false
	# 盘上的存档也写了（自检档）
	var disk_ok := false
	var disk_s := ""
	var pth := "user://xiuxian_profile_selftest.json"
	if FileAccess.file_exists(pth):
		var js: Variant = JSON.parse_string(FileAccess.get_file_as_string(pth))
		if js is Dictionary and (js as Dictionary).get("inherit") is Dictionary:
			var ih: Dictionary = js["inherit"]
			var own: Dictionary = ih.get("owned", {})
			var hl: Dictionary = own.get(INH_ID, {})
			disk_s = "盘上 化龙 Lv%d xp %.0f 材料 %s" % [int(hl.get("lv", 0)), float(hl.get("xp", 0.0)), str(ih.get("mats", {}))]
			disk_ok = int(hl.get("lv", 0)) == lv1 and absf(float(hl.get("xp", 0.0)) - xp1) < 0.5 and int((ih.get("mats", {}) as Dictionary).get("shougu", -1)) == InhStore.mat("shougu")
	var el_sg := int(((InhDefs.DROPS["elite"] as Dictionary)["mats"] as Array)[0][2])      # 精英的兽骨（§十四：3 → 1）
	var ok: bool = ok_eat and absf(got1 - float(want)) < 0.5 and float_seen and chest_inh >= 1 and sg1 >= sg0 + el_sg and bag_inh == 0 and got_weak > 0.5 and got_after < 0.5 \
			and absf(got_s - float(want_s)) < 0.5 and absf(tot1 - tot0 - run_v) < 0.5 and lv1 == want_lv and proj == want_lv and want_lv >= 2 and boss_ok and mats_ok and disk_ok \
			and int(fr.call("take_exp").size()) == 0
	say("fraid %s（%s）：熟练 Lv%d %.0f → Lv%d %.0f（累计 +%.0f，应 +%.0f；局内提示到 Lv%d）· %s · %s" % ["PASS" if ok else "FAIL", "身死" if dead else "撤离",
			lv0, xp0, lv1, xp1, tot1 - tot0, run_v, proj, "　".join(mline), disk_s])
	flush()
	await wait(4.6)      # 结算页之后回主城


## before 之后新落地的单件传承物（inh_mat / inh_shard 的图标掉落；箱子炸开 / 普通怪掉的都算）
func _new_inh_drops(mgr: Variant, before: Array) -> Array:
	var out: Array = []
	for pk: Variant in (mgr.get("_pickups") as Array):
		if is_instance_valid(pk) and not before.has(pk) and not bool(pk.call("is_chest")) and str((pk.get("item") as Dictionary).get("kind", "")).begins_with("inh_"):
			out.append(pk)
	return out


func _raid_ring(mgr: Variant, RaidData: GDScript, ri: int, n: int, elite_n: int, r: float) -> Array:
	var out: Array = []
	var pool: Array = (RaidData.get("REGIONS") as Array)[ri]["mobs"]
	var fwd: Vector3 = player.cam.flat_forward()
	for i in n:
		var a := atan2(fwd.z, fwd.x) + (float(i) - float(n - 1) * 0.5) * 0.45
		var q: Vector3 = player.global_position + Vector3(cos(a), 0.0, sin(a)) * r
		q.y = float(mgr.call("_ground", q.x, q.z))
		var mb: Node3D = mgr.call("_spawn_mob", int(pool[i % pool.size()]), ri, q, i < elite_n)
		(mgr.get("_mobs") as Array).append(mb)
		out.append(mb)
	return out


func _raid_kill(list: Array) -> void:
	for mb: Variant in list:
		if is_instance_valid(mb) and bool(mb.is_alive()):
			mb.set("hp", 0.5)
			mb.call("receive_hit", player, {"dmg": 8.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 0.5})


## 调试（--tsb-dump）：列出场景里包围盒落在「人和镜头之间」的可见几何（查是谁留在场景里没收）
func _dump_near(tag: String) -> void:
	if not OS.get_cmdline_user_args().has("--tsb-dump"):
		return
	var c := player.center()
	var cp: Vector3 = get_viewport().get_camera_3d().global_position
	var probes: Array = []
	for k in 6:
		for hy in [0.1, 0.6, 1.2]:
			var q := c.lerp(cp, 0.15 + 0.14 * float(k))
			q.y = float(hy)
			probes.append(q)
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is VisualInstance3D and (n as VisualInstance3D).is_visible_in_tree():
			var vi := n as VisualInstance3D
			var bb: AABB = vi.global_transform * vi.get_aabb()
			var hitp := false
			for q: Vector3 in probes:
				if bb.grow(0.3).has_point(q):
					hitp = true
			if hitp and bb.size.length() < 40.0 and not (n is Light3D):
				var sc: Variant = n.get_script()
				var par := n.get_parent()
				var psc: Variant = par.get_script()
				var mesh_s := ""
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					mesh_s = (n as MeshInstance3D).mesh.get_class() + " " + (n as MeshInstance3D).mesh.resource_path
				var mat_s := ""
				if n is GeometryInstance3D and (n as GeometryInstance3D).material_override != null:
					var mo := (n as GeometryInstance3D).material_override
					mat_s = mo.get_class() + (" " + (mo as ShaderMaterial).shader.resource_path if mo is ShaderMaterial and (mo as ShaderMaterial).shader != null else "")
				say("dump %s：%s %s 包围盒 %s 父 %s(%s) 祖 %s 脚本 %s 网格 %s 材质 %s" % [tag, n.name, n.get_class(), str(bb), str(par.name),
						(psc as Script).resource_path if psc != null else "-", str(par.get_parent().name) if par.get_parent() != null else "-",
						(sc as Script).resource_path if sc != null else "-", mesh_s, mat_s])


# ---------- 2026-11-27 化龙二期 C：觉醒驭龙（工作者 B；--tsb-only=frider，配 --tsb-level=mulan / desert 看地形和破坏）----------

## 驭龙控制器（player 下的 DragonRider；没有 / 正在退场 = null）
func _rider() -> Node:
	var r: Node = player.get_node_or_null("DragonRider")
	return r if r != null and is_instance_valid(r) and not r.is_queued_for_deletion() else null


## 技能键按下去之后出的是哪一招：驭龙中招式不走 air_melee（龙自己放），看驭龙控制器记的 last_cast
func _rider_move(mid: String) -> String:
	var r := _rider()
	if r != null and bool(r.get("active")):
		return str(r.get("last_cast"))
	return mid


## 按住一个动作 sec 秒（真实的输入事件：和键盘 / 触屏按钮同一条路），每 every 秒拍一张
func _rider_hold(actions: Array, sec: float, tag := "", every := 0.0, fn := Callable()) -> void:
	for a: String in actions:
		_fire(a, true)
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if fn.is_valid():
			fn.call()
		if tag != "" and every > 0.0 and Time.get_ticks_msec() - t0 >= int(float(n) * every * 1000.0):
			await snap("%s_%02d" % [tag, n])
			n += 1
		else:
			await get_tree().process_frame
	for a: String in actions:
		_fire(a, false)


func _rider_snaps(tag: String, sec: float, every: float) -> void:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if Time.get_ticks_msec() - t0 >= int(float(n) * every * 1000.0):
			await snap("%s_%02d" % [tag, n])
			n += 1
		else:
			await get_tree().process_frame


## 驭龙控制器的统计（控制器已经退场 = {}）。2026-11-27 网页崩溃（release 包 null function）的教训：
## 驭龙中途结束了（飞进择境门被送回主城 → force_ground → 化龙复位）还拿着那个已释放的控制器调 get，桌面只报错、网页 release 直接崩 —— 一律现取现查
func _rstat() -> Dictionary:
	var r := _rider()
	return (r.get("stat") as Dictionary) if r != null else {}


## 驭龙中途没了：报 FAIL（带控制器自己记的退场原因），整条走查收掉
func _rider_lost(seg: String) -> bool:
	if _rider() != null and player.air.riding():
		return false
	var rs: GDScript = load("res://scripts/heroes/dragon_rider.gd")
	say("frider FAIL：%s 时驭龙已经结束（%s）· 化龙 %s · 觉醒剩 %.1f · 位置 %s · 场景 主城=%s" % [seg, str(rs.get("last_end")), str(player.fruit.get("active")),
			player.air.awake_t, str(player.global_position.snapped(Vector3.ONE * 0.1)), str(bool(m.call("_in_hub")) if m.has_method("_in_hub") else false)])
	return true


## 驭龙中把人（= 龙头）挪到木桩前 dist 米、龙头朝木桩（负的 = 越过木桩、龙身横在木桩上）
func _rider_park(dist: float) -> void:
	var r := _rider()
	var f: Vector3 = player.cam.flat_forward()
	if r != null:
		r.set("h_yaw", atan2(-f.x, -f.z))
		r.set("h_pitch", 0.0)
		r.set("spd", 0.0)
	_park(dist)
	if r != null:
		r.call("warp_reset")
	player.cam.pitch = -0.4


func _fruit_rider() -> void:
	var fr: Node = player.fruit
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 3)      # E / Z / Q 觉醒、R 没觉醒：R = 龙魂分身（觉醒 R 神龙降世在 far 里测）
	var ok_eat: bool = await _inh_eat()
	_reset()
	_park(9.0)
	await wait(0.3)
	player.air.awaken = 100.0
	var aw_ok := bool(player.air.press_awaken())
	var opener := str(player.air.move_id)
	# 开场 + 变身：每 80 毫秒一张，直到骑上之后 0.5 秒（最多 4.2 秒）
	var t0 := Time.get_ticks_msec()
	var n := 0
	var rode_at := -1.0
	while Time.get_ticks_msec() - t0 < 4200:
		var r0 := _rider()
		if r0 != null and int(r0.get("ph")) == 2 and rode_at < 0.0:
			rode_at = (Time.get_ticks_msec() - t0) * 0.001
		if rode_at >= 0.0 and (Time.get_ticks_msec() - t0) * 0.001 > rode_at + 0.5:
			break
		if Time.get_ticks_msec() - t0 >= n * 80:
			await snap("frider_grow_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var r := _rider()
	var serp: Variant = r.get("s") if r != null else null
	var slen := float((serp as Node3D).get("length_m")) if (is_instance_valid(serp) and serp is Node3D) else -1.0
	var flags := int(player.air.pvp_flags())
	var ride_ok := r != null and bool(r.get("active")) and int(r.get("ph")) == 2 and not player.visual.visible and (flags & 128) != 0 \
			and (flags & (1 << 15)) != 0 and absf(slen - 22.0) < 0.5 and player.air.riding()
	say("frider 骑上 %s：吃 %s · 觉醒 %s 开场招 %s · %.2f 秒骑上 · 龙长 %.1f · 人身藏起来 %s · 状态位 %d（128 %s / 驭龙位 %s）· 镜头 cine_k %.2f 距离 %.1f" % [
			"PASS" if ride_ok else "FAIL", str(ok_eat), str(aw_ok), opener, rode_at, slen, str(not player.visual.visible), flags, str((flags & 128) != 0),
			str((flags & (1 << 15)) != 0), player.cam.cine_k, player.cam.global_position.distance_to(player.center())])
	flush()
	if r == null:
		return
	player.air.awake_t = maxf(player.air.awake_t, 40.0)
	# ---- 飞：前进 → 右转一圈 → 升 → 疾游 → 往地上扎（贴地抬起）----
	# 2026-11-27：先挪到木桩后面 24 米、朝着离择境门远的那边飞（网页里有一回右转一圈后疾游正好冲进择境门 → 回主城 → 化龙复位、驭龙结束）；
	# 直线那几段开飞前镜头摆回这个朝向
	# 复审（整套 fruit 走查）：前面几条把镜头转到了别的朝向，按「镜头现在朝哪」飞还是会扎进择境门（主城=true、结束原因 reset）——
	# 这里直接把镜头摆成「从择境门指向木桩」的方向（木桩在出生点 +X 一侧、门在 -X 42 米），整段飞行都背着门
	var hp: Variant = m.get("hall_portal")
	if is_instance_valid(hp) and hp is Node3D:
		var away: Vector3 = (dummies[1] as EnemyDummy).home - (hp as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 1.0:
			away = away.normalized()
			player.cam.snap(atan2(-away.x, -away.z), player.cam.PITCH_DEFAULT, player.cam.zoom)
	_rider_park(-24.0)
	var yaw_x: float = player.cam.yaw
	await wait(0.5)
	var p0 := player.center()
	await _rider_hold(["move_forward"], 1.4, "frider_fly", 0.2)
	var p1 := player.center()
	var d_fwd := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	if _rider_lost("前进"):
		return
	var turn := {"acc": 0.0, "prev": float(_rider().get("h_yaw"))}
	var acc_turn := func() -> void:
		var rn := _rider()
		if rn == null:
			return
		var hy := float(rn.get("h_yaw"))
		turn["acc"] = float(turn["acc"]) + wrapf(hy - float(turn["prev"]), -PI, PI)
		turn["prev"] = hy
	await _rider_hold(["move_forward", "move_right"], 3.2, "frider_loop", 0.25, acc_turn)
	var turned := absf(float(turn["acc"]))
	if _rider_lost("右转"):
		return
	player.cam.yaw = yaw_x
	var y0 := player.global_position.y
	await _rider_hold(["jump"], 1.0, "frider_rise", 0.25)
	var climb := player.global_position.y - y0
	var cr := player.cam.global_position.distance_to(player.center())
	if _rider_lost("升"):
		return
	var st0: Dictionary = _rstat().duplicate()
	_rstat()["max_spd"] = 0.0
	player.cam.yaw = yaw_x
	var spr := {"n": 0, "on": 0}
	var spr_probe := func() -> void:
		spr["n"] = int(spr["n"]) + 1
		# 走查里 viewport 关了 gui 输入，按键事件到不了 Player._unhandled_input（Input 的按住状态照样有）：Shift 的「按住时长」这里补上
		player.set("_shift_t", maxf(float(player.get("_shift_t")), 0.25))
		if player.sprinting():
			spr["on"] = int(spr["on"]) + 1
	await _rider_hold(["sprint", "move_forward"], 1.6, "frider_boost", 0.2, spr_probe)
	player.set("_shift_t", -1.0)
	say("frider 疾游：按住 Shift 的帧里 sprinting() 为真 %d / %d" % [int(spr["on"]), int(spr["n"])])
	if _rider_lost("疾游"):
		return
	var vmax := float(_rstat().get("max_spd", 0.0))
	player.cam.yaw = yaw_x
	# 往地上扎：镜头压到底 + 前进 1.6 秒，龙头离地最少多高
	var clr := {"min": 999.0}
	var probe := func() -> void:
		player.cam.pitch = CameraRig.PITCH_MIN + 0.15
		var gy := float(player.cam.floor_fn.call(player.global_position.x, player.global_position.z)) if player.cam.floor_fn.is_valid() else 0.0
		clr["min"] = minf(float(clr["min"]), player.global_position.y - gy)
	await _rider_hold(["move_forward"], 1.6, "frider_dive", 0.25, probe)
	player.cam.pitch = -0.4
	if _rider_lost("往地上扎"):
		return
	var cst := _rstat()
	say("frider 镜头：机位离取景中心 平均 %.1f 最近 %.1f 米（想要 %.1f）· 被拉近 %d / %d 帧 · 原因 %s" % [float(cst.get("cam_sum", 0.0)) / maxf(float(cst.get("cam_n", 1)), 1.0),
			float(cst.get("cam_min", 0.0)), float(cst.get("cam_want", 0.0)), int(cst.get("cam_pulled", 0)), int(cst.get("cam_n", 0)), str(cst.get("cam_why", {}))])
	var fly_ok := d_fwd > 15.0 and turned > PI and climb > 7.0 and vmax > 34.0 and float(clr["min"]) > 1.0
	say("frider 飞 %s：前进 1.4 秒走了 %.1f 米 · 右转 3.2 秒转过 %.0f° · 升 1 秒 %.1f 米 · 疾游最快 %.1f 米/秒 · 往地上扎离地最低 %.2f 米 · 镜头离龙头 %.1f 米 · 最高离地 %.1f" % [
			"PASS" if fly_ok else "FAIL", d_fwd, rad_to_deg(turned), climb, vmax, float(clr["min"]), cr, float(st0["max_alt"])])
	flush()
	# ---- 攻：三段（扑咬 → 甩尾 → 火球）+ 长按龙息 ----
	_reset()
	_rider_park(16.0)
	await wait(0.7)
	var u0 := _dealt()
	for k in 3:
		player.air.press_attack()
		var tk := Time.get_ticks_msec()
		var m := 0
		while Time.get_ticks_msec() - tk < 560:
			if Time.get_ticks_msec() - tk >= m * 90:
				await snap("frider_m1_%d%d" % [k, m])
				m += 1
			else:
				await get_tree().process_frame
	await _rider_snaps("frider_m1x", 1.0, 0.15)
	var u_m1 := _dealt()
	if _rider_lost("三段"):
		return
	var s1: Dictionary = _rstat().duplicate()
	var chain_ok := int(s1["bite"]) >= 1 and int(s1["lash"]) >= 1 and int(s1["orb"]) >= 1 and int(s1["orb_boom"]) >= 1 and int(s1["hits"]) > 0
	say("frider 三段 %s：扑咬 %d 甩尾 %d 火球 %d（炸 %d）命中 %d · 木桩 %s → %s" % ["PASS" if chain_ok else "FAIL", int(s1["bite"]), int(s1["lash"]),
			int(s1["orb"]), int(s1["orb_boom"]), int(s1["hits"]), u0, u_m1])
	flush()
	_reset()
	_rider_park(14.0)
	await wait(0.6)
	var br_seen := {"on": false}
	var br_probe := func() -> void:
		if bool(player.kit.call("breath_on")) if player.kit.has_method("breath_on") else false:
			br_seen["on"] = true
	await _rider_hold(["attack"], 1.5, "frider_br", 0.15, br_probe)
	await wait(0.6)
	var u_br := _dealt()
	if _rider_lost("长按龙息"):
		return
	var br_ok := bool(br_seen["on"]) and not (bool(player.kit.call("breath_on")) if player.kit.has_method("breath_on") else false)
	say("frider 长按龙息 %s：喷起来 %s · 松手停 %s · 木桩 %s" % ["PASS" if br_ok else "FAIL", str(br_seen["on"]), str(br_ok), u_br])
	flush()
	# ---- 技能：E 焚天 / Z 裂空爪 / Q 龙卷（都觉醒了）/ R 龙魂分身（没觉醒）----
	var want := ["dr_ae", "dr_az", "dr_aq", "dr_r"]
	var dists := [14.0, 16.0, -5.0, 18.0]
	var sk_ok := true
	for i in 4:
		_reset()
		_rider_park(float(dists[i]))
		player.air.awake_t = maxf(player.air.awake_t, 30.0)
		await wait(0.6)
		player.kit.call("press", i)
		await get_tree().process_frame
		var got := _rider_move("")
		if i == 0:
			await _rider_snaps("frider_s%d" % i, 1.3, 0.1)
			player.kit.call("release", 0)
			await _rider_snaps("frider_s%dx" % i, 0.5, 0.1)
		else:
			await _rider_snaps("frider_s%d" % i, 1.5, 0.1)
		await wait(0.8)
		if _rider_lost("技能 %d" % i):
			return
		var d1: EnemyDummy = dummies[1]
		var mid := (d1.max_hp - d1.hp) / player.hero_base()
		var one := got == str(want[i]) and mid > 0.2
		sk_ok = sk_ok and one
		say("frider 技能 %d「%s」%s：出 %s（应 %s）· 木桩 %s · 冷却 %.2f · 驭龙 %s" % [i, str(player.kit.call("skill_name", i)), "PASS" if one else "FAIL", got, want[i],
				_dealt(), float(player.kit.call("cd_ratio", i)), str(player.air.riding())])
		flush()
	# ---- 受击：伤害减半、不硬直不击飞；擒拿 / 对拳进不来 ----
	player.set("_invuln_until", -1.0)
	player.air.set("_iframe", 0.0)
	player.air.set("_prot", 0.0)
	player.melee.hp = 100.0
	var res := int(player.air.receive_attack(dummies[1], {"dmg": 20.0, "heavy": true, "kb": 30.0, "launch": "up", "dir": Vector3.FORWARD, "contact": player.center()}))
	var lost := 100.0 - player.melee.hp
	var st_after := str(player.air.state_name())
	var grab := bool(player.air.grabbed_by(dummies[1]))
	var brawl := bool(player.air.can_brawl())
	var blink := bool(player.air.can_blink())
	var hurt_ok := res == 0 and absf(lost - 10.0) < 0.05 and player.air.state == player.air.A.IDLE and player.air.riding() and not grab and not brawl and not blink
	say("frider 受击 %s：结果 %d 掉血 %.1f（打 20，应掉 10）· 状态 %s · 擒拿 %s 对拳 %s 闪现 %s · 还在驭龙 %s" % ["PASS" if hurt_ok else "FAIL", res, lost, st_after,
			str(grab), str(brawl), str(blink), str(player.air.riding())])
	# ---- 觉醒结束：盘着缩回人形 ----
	player.air.awake_t = 0.5
	var shrink_seen := false
	var t1 := Time.get_ticks_msec()
	var k2 := 0
	while Time.get_ticks_msec() - t1 < 2400:
		var rr := _rider()
		if rr != null and int(rr.get("ph")) == 3:
			shrink_seen = true
		if Time.get_ticks_msec() - t1 >= k2 * 70:
			await snap("frider_end_%02d" % k2)
			k2 += 1
		else:
			await get_tree().process_frame
	var gone := _rider() == null and not player.air.riding()
	var back_ok := gone and shrink_seen and player.visual.visible and player.hero.visible and bool(fr.get("active")) and player.air.awake_t <= 0.0 \
			and (int(player.air.pvp_flags()) & 128) == 0 and player.cam.cine_k < 0.01
	say("frider 收回 %s：缩回 %s · 控制器退场 %s · 人身 %s · 化龙还在 %s · 状态位 %d · cine_k %.2f · 驭龙统计 %s" % ["PASS" if back_ok else "FAIL", str(shrink_seen), str(gone),
			str(player.visual.visible and player.hero.visible), str(fr.get("active")), int(player.air.pvp_flags()), player.cam.cine_k, str(s1)])
	var all_ok := ride_ok and fly_ok and chain_ok and br_ok and sk_ok and hurt_ok and back_ok
	say("frider 总 %s" % ("PASS" if all_ok else "FAIL"))
	flush()
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)      # 后面的走查（far 等）按满觉醒
	await wait(0.4)


# ---------- 2026-11-30 化龙三期 §五（工作者 G）：fawake2 / fgulp ----------

func _awk_cine_on() -> bool:
	return player.find_children("*", "Node", false, false).any(func(n: Node) -> bool: return n.get_script() == AwakenCine)


## 两种顺序比对用的样子：驭龙中那一刻 / 觉醒收了以后
func _ride_sig() -> Dictionary:
	var r := _rider()
	var fl := int(player.air.pvp_flags())
	return {"riding": player.air.riding(), "ph": int(r.get("ph")) if r != null else -1, "kit": str(player.kit.name), "fruit": bool(player.fruit.get("active")),
		"bits": fl & (128 | (1 << 15)), "soul_hidden": bool(player.kit.get("soul_hidden")), "full": bool(player.fruit.get("full_dragon")),
		"len": float((r.get("s") as Node3D).get("length_m")) if r != null and is_instance_valid(r.get("s")) else -1.0, "body": player.visual.visible}


func _back_sig() -> Dictionary:
	var so: Variant = player.kit.get("_soul")
	var half := player.hero != null and player.hero.get_node_or_null("DragonHalf") != null
	return {"riding": player.air.riding(), "rider": _rider() != null, "kit": str(player.kit.name), "fruit": bool(player.fruit.get("active")), "half": half,
		"soul": is_instance_valid(so) and (so as Node3D).visible, "body": player.visual.visible and player.hero.visible, "awake": player.air.awake_t > 0.0,
		"bits": int(player.air.pvp_flags()) & 128}


## 化龙计时这 sec 秒走没走（暂停 = 没走）
func _fruit_ticking(sec: float) -> bool:
	var f0 := float(player.fruit.get("fruit_t"))
	await wait(sec)
	return float(player.fruit.get("fruit_t")) < f0 - sec * 0.5


## fawake2：先英雄觉醒（英雄自己的开场 + 觉醒演出）→ 觉醒中按果键 → 直接驭龙（传承登场特写照放；不放巨龙缩成龙魂那段）、觉醒剩多久接着算；
## 觉醒收了缩回半龙 + 龙魂、化龙计时接着走。再按「先化龙再觉醒」走一遍，两种顺序在驭龙中 / 收回后比一遍样子
func _fruit_awake2() -> void:
	var fr: Node = player.fruit
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	_reset()
	_park(9.0)
	await wait(0.4)
	player.air.awaken = 100.0
	var aw_ok := bool(player.air.press_awaken())
	await get_tree().process_frame
	var cine_on := _awk_cine_on()
	var can_in_cine := bool(fr.call("can_eat"))
	var g := 0
	while g < 240 and _awk_cine_on():
		g += 1
		await get_tree().process_frame
	await wait(0.25)
	if player.air.state == player.air.A.ATTACK:
		player.air._to_idle()
	player.air.awake_t = 9.0
	var a0 := player.air.awake_t
	var hk_name := str(player.kit.name)
	var can_aw := bool(fr.call("can_eat"))
	var t0 := Time.get_ticks_msec()
	var ok_eat := bool(fr.call("eat"))
	var joined := bool(fr.get("awake_joined"))
	var intro_used := not (player.kit.get("_intro") as Dictionary).is_empty()
	var join_rider := _rider() != null and bool(_rider().get("join"))
	var icine_seen := false
	var rode_at := -1.0
	var wait_s := 0.0
	var a_at_ride := -1.0
	var n := 0
	var behind_ok := false
	while Time.get_ticks_msec() - t0 < 5200:
		var r := _rider()
		var el := (Time.get_ticks_msec() - t0) * 0.001
		if r != null and r.call("_icine_node") != null:
			icine_seen = true
		if r != null and int(r.get("ph")) == 0:
			wait_s = el
			var sv: Variant = r.get("s")
			if is_instance_valid(sv) and sv is Node3D and el > 0.6:
				# 特写期间龙在人身后（人面对的方向的反方向）升起
				var hd: Vector3 = (sv as Node3D).call("head_xf").origin - player.center()
				var pf: Vector3 = player.air._fwd()
				behind_ok = behind_ok or (Vector3(hd.x, 0.0, hd.z).dot(Vector3(pf.x, 0.0, pf.z)) < -1.0 and hd.y > 3.0)
		if r != null and int(r.get("ph")) == 2 and rode_at < 0.0:
			rode_at = el
			a_at_ride = player.air.awake_t
		if rode_at >= 0.0 and el > rode_at + 0.6:
			break
		if Time.get_ticks_msec() - t0 >= n * 70 and n < 70:
			await snap("fawake2_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var sig_a := _ride_sig()
	var paused := not await _fruit_ticking(0.4)
	# 觉醒剩余：WAIT（特写）那段不扣，变身 0.9 秒 + 骑上后照常扣 —— 骑上那一刻 ≈ a0 − 变身时长，且没有被重置成满的
	var aw_ok2 := a_at_ride > 0.0 and a_at_ride <= a0 + 0.05 and a_at_ride > a0 - (rode_at - wait_s) - 0.3
	var ok1 := aw_ok and ok_eat and joined and join_rider and not intro_used and rode_at > 0.0 and bool(sig_a["riding"]) and int(sig_a["bits"]) == (128 | (1 << 15)) \
			and str(sig_a["kit"]) == "DragonKit" and bool(sig_a["soul_hidden"]) and not bool(sig_a["body"]) and paused and aw_ok2 and absf(float(sig_a["len"]) - 22.0) < 0.6
	say("fawake2 觉醒中化龙 %s：英雄觉醒 %s（演出中 %s：能吃 %s）· 能吃 %s 吃了 %s（join %s / 驭龙 join %s）· 巨龙缩龙魂那段 %s · 登场特写 %s · 龙在人身后升起 %s · %.2f 秒骑上（特写段 %.2f）· 觉醒 %.2f → 骑上时 %.2f · 化龙计时暂停 %s · %s" % [
			"PASS" if ok1 else "FAIL", str(aw_ok), str(cine_on), str(can_in_cine), str(can_aw), str(ok_eat), str(joined), str(join_rider), "放了" if intro_used else "没放",
			"看到" if icine_seen else "没有（InheritCine 还没接上 / 无头）", str(behind_ok), rode_at, wait_s, a0, a_at_ride, str(paused), str(sig_a)])
	flush()
	# 觉醒收：缩回半龙 + 龙魂
	player.air.awake_t = 0.5
	await _rider_snaps("fawake2_end", 2.4, 0.1)
	var sig_a2 := _back_sig()
	var tick_a := await _fruit_ticking(0.4)
	flush()
	# 另一种顺序：先化龙、再觉醒
	await _inh_clean()
	var ok_e2: bool = await _inh_eat()
	await wait(1.3)
	_reset()
	_park(9.0)
	await wait(0.3)
	player.air.awaken = 100.0
	var aw2 := bool(player.air.press_awaken())
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000 and not (_rider() != null and int(_rider().get("ph")) == 2):
		await get_tree().process_frame
	await wait(0.6)
	var sig_b := _ride_sig()
	var paused_b := not await _fruit_ticking(0.4)
	player.air.awake_t = 0.5
	await wait(2.4)
	var sig_b2 := _back_sig()
	var tick_b := await _fruit_ticking(0.4)
	var same := true
	for k: String in ["riding", "ph", "kit", "fruit", "bits", "soul_hidden", "full", "body"]:
		if str(sig_a[k]) != str(sig_b[k]):
			same = false
	for k2: String in sig_a2.keys():
		if str(sig_a2[k2]) != str(sig_b2[k2]):
			same = false
	var ok2 := bool(sig_a2["fruit"]) and not bool(sig_a2["riding"]) and bool(sig_a2["soul"]) and bool(sig_a2["half"]) and bool(sig_a2["body"]) and tick_a
	var ok3 := ok_e2 and aw2 and same and paused_b and tick_b
	say("fawake2 收回 %s：%s · 化龙计时又走 %s" % ["PASS" if ok2 else "FAIL", str(sig_a2), str(tick_a)])
	say("fawake2 两种顺序一致 %s：先觉醒 %s / %s · 先化龙 %s / %s（先化龙那回：吃 %s 觉醒 %s 驭龙中计时暂停 %s 收回后又走 %s）" % ["PASS" if ok3 else "FAIL", str(sig_a), str(sig_a2),
			str(sig_b), str(sig_b2), str(ok_e2), str(aw2), str(paused_b), str(tick_b)])
	say("fawake2 总 %s" % ("PASS" if ok1 and ok2 and ok3 else "FAIL"))
	await _inh_clean()
	await wait(0.3)


## fgulp 用：吃化龙 → 觉醒 → 等骑上（觉醒时间补足）。返回骑上没有
func _gulp_ride() -> bool:
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)
	var ok: bool = await _inh_eat()
	await wait(1.2)
	_reset()
	_park(9.0)
	await wait(0.2)
	player.air.awaken = 100.0
	player.air.press_awaken()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and not (_rider() != null and int(_rider().get("ph")) == 2):
		await get_tree().process_frame
	player.air.awake_t = maxf(player.air.awake_t, 12.0)
	await wait(0.4)
	return ok and _rider() != null and int(_rider().get("ph")) == 2


## 驭龙中把龙头摆到 at、朝 f（水平），镜头跟上
func _gulp_place(at: Vector3, f: Vector3) -> void:
	var r := _rider()
	player.global_position = at - Vector3.UP * 0.95
	player.velocity = Vector3.ZERO
	if r != null:
		r.set("h_yaw", atan2(-f.x, -f.z))
		r.set("h_pitch", 0.0)
		r.set("spd", 0.0)
		r.call("warp_reset")
	player.cam.snap(atan2(-f.x, -f.z), -0.3, player.cam.zoom)
	player.air.target = null


## 扮玩家的木桩（meta as_player：kit_dragon.is_enemy_player 认它）
func _gulp_dummy(pos: Vector3, as_player := true) -> EnemyDummy:
	var d := EnemyDummy.new()
	d.kind = 0
	d.max_hp = 1000000.0
	d.hp = d.max_hp
	d.position = pos
	if as_player:
		d.set_meta("as_player", true)
	var host: Node = m.get("_hall_root") if _level == "" else m.get("level")
	host.add_child(d)
	return d


## fgulp：驭龙 R 神龙降世 —— ① 前方几个扮玩家的木桩：锁最近的几个里随机一个 → 0.5 秒冲过去 → 咬中 → 叼着拔高甩 → 咬着砸地（终结 × 1.25），觉醒和化龙一起收；
## ② 扑空：冲到一半目标侧闪 22 米 → 扑空、短硬直、R 进短冷却、觉醒照旧；③ 只有野怪（木桩不扮玩家）→ 跟原来一样直接俯冲
func _fruit_gulp() -> void:
	var fr: Node = player.fruit
	var RiderS: GDScript = load("res://scripts/heroes/dragon_rider.gd")
	var KitS: GDScript = load("res://scripts/heroes/kit_dragon.gd")
	var all_ok := true
	# ---------- ① 咬中 ----------
	var rode := await _gulp_ride()
	var dk: Node = player.kit      # 化龙的 kit（砸完 player.kit 换回英雄的，别再从 player.kit 读 _sl）
	var f: Vector3 = player.cam.flat_forward()
	var side := f.cross(Vector3.UP).normalized()
	var d1: EnemyDummy = dummies[1]
	var base := d1.home - f * 22.0 + Vector3.UP * 6.0
	_gulp_place(base, f)
	var gy := float(player.cam.floor_fn.call(base.x, base.z)) if player.cam.floor_fn.is_valid() else 0.0
	var pds: Array = []
	for sp: Array in [[14.0, 2.0], [16.5, -3.0], [30.0, 1.0], [-12.0, 0.0], [55.0, 0.0]]:
		var pp := base + f * float(sp[0]) + side * float(sp[1])
		pp.y = gy
		pds.append(_gulp_dummy(pp))
	for dd: EnemyDummy in dummies:
		dd.position = dd.home + f * 60.0      # 老木桩挪远（别挡在扇形里，也别被砸到）
	await wait(0.5)
	_gulp_place(base, f)
	await wait(0.2)
	var exp_dmg := float(player.kit.call("units", 3.0)) * float(KitS.get("GULP_K")) * float(fr.call("dmg_k", false))
	var hp0: Array = []
	for pd: EnemyDummy in pds:
		hp0.append(pd.hp)
	var r := _rider()
	var gs0: Dictionary = (r.get("gulp_stat") as Dictionary).duplicate() if r != null else {}
	(player.kit.get("cds_aw") as Array)[3] = 0.0
	player.kit.call("press", 3)
	var t0 := Time.get_ticks_msec()
	var n := 0
	var held_frames := 0
	var max_gap := 0.0
	var rise := 0.0
	var held_y0 := INF
	var seek_t := -1.0
	var chomp_t := -1.0
	var held_name := ""
	var gs: Dictionary = {}
	var end_at := -1
	var dive_gulp := false
	while Time.get_ticks_msec() - t0 < 7000:
		var el := (Time.get_ticks_msec() - t0) * 0.001
		var rr := _rider()
		if rr != null:
			gs = (rr.get("gulp_stat") as Dictionary).duplicate()
			var act := str(rr.get("_act"))
			if act == "gulp" and seek_t < 0.0:
				seek_t = el
			if act == "chomp" and chomp_t < 0.0:
				chomp_t = el
		var sl: Dictionary = dk.get("_sl")
		if bool(sl.get("gulp", false)):
			dive_gulp = true
		var hn: Variant = dk.call("gulp_holding")
		if hn is Node3D and is_instance_valid(hn):
			held_frames += 1
			held_name = str((hn as Node).name)
			var hy := (hn as Node3D).global_position.y
			held_y0 = minf(held_y0, hy)
			rise = maxf(rise, hy - held_y0)
			var ss: Variant = rr.get("s") if rr != null else (sl.get("s") if not sl.is_empty() else null)
			if is_instance_valid(ss) and ss is Node3D:
				var hp_: Vector3 = RiderS.call("hold_pos", (ss as Node3D).call("head_xf"))
				max_gap = maxf(max_gap, ((hn as EnemyDummy).aim_point() if hn is EnemyDummy else (hn as Node3D).global_position).distance_to(hp_ + Vector3.UP * 0.0) if held_frames > 2 else 0.0)
		if not bool(fr.get("active")) and player.air.awake_t <= 0.0 and end_at < 0:
			end_at = Time.get_ticks_msec()
		if end_at >= 0 and Time.get_ticks_msec() - end_at > 900:
			break
		if Time.get_ticks_msec() - t0 >= n * 70 and n < 90:
			await snap("fgulp_hit_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	await wait(0.4)
	var dealt: Array = []
	var picked := -1
	for i in pds.size():
		var pd: EnemyDummy = pds[i]
		dealt.append(float(hp0[i]) - pd.hp)
		if str(pd.name) == held_name:
			picked = i
	var kst: Dictionary = dk.get("stat")
	var ok_a := rode and int(gs.get("seek", 0)) == int(gs0.get("seek", 0)) + 1 and int(gs.get("hit", 0)) == int(gs0.get("hit", 0)) + 1 and int(gs.get("pool", 0)) == 2 \
			and (picked == 0 or picked == 1) and held_frames > 10 and rise > 4.0 and max_gap < 1.2 and dive_gulp and str(kst.get("gulp_release")) == "slam" \
			and picked >= 0 and float(dealt[picked]) > exp_dmg * 0.95 and not bool(fr.get("active")) and player.air.awake_t <= 0.0 and str(fr.get("last_end")) == "finisher" \
			and chomp_t > seek_t and float(gs.get("dash_t", 9.0)) <= 0.56      # 冲刺按战斗时钟 ≤ 0.5 秒（墙钟会被头一回编着色器拖长）
	say("fgulp 咬中 %s：骑上 %s · 冲刺 %.2f 秒到咬中（起 %.2f）· 候选池 %d 个（应 2）挑中第 %d 个「%s」距 %.1f · 叼住 %d 帧 · 叼着拔高 %.1f 米 · 离龙嘴最远 %.2f 米 · 砸地叼着 %s 放开 %s · 被叼的掉 %.0f（应 ≥ %.0f = 终结 ×%.2f）· 各木桩掉血 %s · 结束 %s 觉醒剩 %.1f · 统计 %s" % [
			"PASS" if ok_a else "FAIL", str(rode), chomp_t - seek_t, seek_t, int(gs.get("pool", 0)), picked, held_name, float(gs.get("dist", 0.0)), held_frames, rise, max_gap,
			str(dive_gulp), str(kst.get("gulp_release")), float(dealt[picked]) if picked >= 0 else -1.0, exp_dmg, float(KitS.get("GULP_K")), str(dealt),
			str(fr.get("last_end")), player.air.awake_t, str(gs)])
	flush()
	all_ok = all_ok and ok_a
	# ---------- ② 扑空 ----------
	rode = await _gulp_ride()
	dk = player.kit
	f = player.cam.flat_forward()
	side = f.cross(Vector3.UP).normalized()
	base = d1.home - f * 22.0 + Vector3.UP * 6.0
	for i in pds.size():
		var pd2: EnemyDummy = pds[i]
		pd2.position = base + f * 80.0 + side * float(i) * 6.0      # 都挪出 40 米
		pd2.position.y = gy
	var mover: EnemyDummy = pds[0]
	mover.position = base + f * 15.0
	mover.position.y = gy
	for dd: EnemyDummy in dummies:
		dd.position = dd.home + f * 60.0
	_gulp_place(base, f)
	await wait(0.3)
	_gulp_place(base, f)
	r = _rider()
	gs0 = (r.get("gulp_stat") as Dictionary).duplicate() if r != null else {}
	(player.kit.get("cds_aw") as Array)[3] = 0.0
	player.kit.call("press", 3)
	var t1 := Time.get_ticks_msec()
	var moved := false
	var whiff_seen := false
	var n2 := 0
	while Time.get_ticks_msec() - t1 < 1500:
		var rr2 := _rider()
		if rr2 != null and str(rr2.get("_act")) == "whiff":
			whiff_seen = true
		if not moved and Time.get_ticks_msec() - t1 > 260:
			moved = true
			mover.position += side * 22.0      # 侧闪 22 米
		if Time.get_ticks_msec() - t1 >= n2 * 70 and n2 < 22:
			await snap("fgulp_miss_%02d" % n2)
			n2 += 1
		else:
			await get_tree().process_frame
	r = _rider()
	gs = (r.get("gulp_stat") as Dictionary).duplicate() if r != null else {}
	var cd3 := float((player.kit.get("cds_aw") as Array)[3])
	var miss_cd := float(RiderS.get("GULP_MISS_CD"))
	var ok_b := rode and whiff_seen and int(gs.get("miss", 0)) == int(gs0.get("miss", 0)) + 1 and int(gs.get("hit", 0)) == int(gs0.get("hit", 0)) and player.air.riding() \
			and player.air.awake_t > 0.0 and bool(fr.get("active")) and not bool(fr.get("full_dragon")) and cd3 > miss_cd - 1.6 and cd3 <= miss_cd \
			and (dk.get("_sl") as Dictionary).is_empty() and dk.call("gulp_holding") == null
	say("fgulp 扑空 %s：骑上 %s · 扑空收招 %s · 统计 %s · 还在驭龙 %s 觉醒剩 %.1f 化龙 %s 神龙 %s · R 冷却 %.2f（扑空给 %.1f）" % ["PASS" if ok_b else "FAIL", str(rode),
			str(whiff_seen), str(gs), str(player.air.riding()), player.air.awake_t, str(fr.get("active")), str(fr.get("full_dragon")), cd3, miss_cd])
	flush()
	all_ok = all_ok and ok_b
	# ---------- ③ 只有野怪：老的直接俯冲 ----------
	for pd3: EnemyDummy in pds:
		pd3.remove_meta("as_player")
	mover.position = base + f * 15.0
	mover.position.y = gy
	await wait(1.0)
	_gulp_place(base, f)
	player.air.awake_t = maxf(player.air.awake_t, 8.0)
	r = _rider()
	gs0 = (r.get("gulp_stat") as Dictionary).duplicate() if r != null else {}
	var dv0 := int((r.get("stat") as Dictionary).get("dive", 0)) if r != null else 0
	var hp_m := mover.hp
	(player.kit.get("cds_aw") as Array)[3] = 0.0
	player.kit.call("press", 3)
	var dive_plain := false
	var t2 := Time.get_ticks_msec()
	var n3 := 0
	var end2 := -1
	while Time.get_ticks_msec() - t2 < 5000:
		var sl2: Dictionary = dk.get("_sl")
		if not sl2.is_empty() and not bool(sl2.get("gulp", false)):
			dive_plain = true
		if not bool(fr.get("active")) and player.air.awake_t <= 0.0 and end2 < 0:
			end2 = Time.get_ticks_msec()
		if end2 >= 0 and Time.get_ticks_msec() - end2 > 600:
			break
		if Time.get_ticks_msec() - t2 >= n3 * 80 and n3 < 40:
			await snap("fgulp_mob_%02d" % n3)
			n3 += 1
		else:
			await get_tree().process_frame
	var ok_c := dive_plain and not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and player.kit.name == "HeroKit"
	say("fgulp 只有野怪 %s：老俯冲 %s（没走索敌那条）· 野怪掉 %.0f · 结束 %s · kit %s · 起手前驭龙俯冲 %d 次" % ["PASS" if ok_c else "FAIL", str(dive_plain),
			hp_m - mover.hp, str(fr.get("last_end")), str(player.kit.name), dv0])
	flush()
	all_ok = all_ok and ok_c
	for pd4: EnemyDummy in pds:
		if is_instance_valid(pd4):
			pd4.queue_free()
	# ---------- ④ 擂台陪练（air_foe，挂 inh_pvp_cap = 顶替真人）：叼住走 air_foe.dragon_hold（进被擒、不自己松开），砸地挡不了 ----------
	rode = await _gulp_ride()
	dk = player.kit
	f = player.cam.flat_forward()
	base = d1.home - f * 22.0 + Vector3.UP * 6.0
	for dd2: EnemyDummy in dummies:
		dd2.position = dd2.home + f * 60.0
	var foe: Node3D = (load("res://scripts/air_foe.gd") as GDScript).new()
	foe.set("player", player)
	foe.set_meta("inh_pvp_cap", true)
	foe.set("raid", true)
	foe.set("hostile", true)
	foe.set("ai_enabled", false)
	foe.set("no_react", true)
	foe.set("hp_max", 1.0e6)
	foe.set("hp", 1.0e6)
	foe.set("floor_fn", player.cam.floor_fn)
	var fhost: Node = m.get("_hall_root") if _level == "" else m.get("level")
	fhost.add_child(foe)
	foe.global_position = base + f * 13.0 - Vector3.UP * 2.0
	await wait(0.6)
	_gulp_place(base, f)
	await wait(0.2)
	var fhp0 := float(foe.get("hp"))
	(player.kit.get("cds_aw") as Array)[3] = 0.0
	player.kit.call("press", 3)
	var grabbed_seen := false
	var held_seen := false
	var t3 := Time.get_ticks_msec()
	var n4 := 0
	while Time.get_ticks_msec() - t3 < 6000:
		if is_instance_valid(foe) and str(foe.call("state_name")) == "被擒":
			grabbed_seen = true
		if dk.call("gulp_holding") == foe:
			held_seen = true
		if not bool(fr.get("active")) and player.air.awake_t <= 0.0 and Time.get_ticks_msec() - t3 > 1500:
			break
		if Time.get_ticks_msec() - t3 >= n4 * 100 and n4 < 30:
			await snap("fgulp_foe_%02d" % n4)
			n4 += 1
		else:
			await get_tree().process_frame
	await wait(0.5)
	var flost := fhp0 - float(foe.get("hp")) if is_instance_valid(foe) else -1.0
	var fst := str(foe.call("state_name")) if is_instance_valid(foe) else "-"
	var ok_d := rode and grabbed_seen and held_seen and flost > 0.0 and fst != "被擒" and str(fr.get("last_end")) == "finisher" and not bool(foe.get("_dragon_held"))
	say("fgulp 擂台陪练 %s：叼住 %s（陪练进被擒 %s）· 砸完陪练掉 %.0f · 现在 %s · 结束 %s · 放开原因 %s" % ["PASS" if ok_d else "FAIL", str(held_seen), str(grabbed_seen),
			flost, fst, str(fr.get("last_end")), str((dk.get("stat") as Dictionary).get("gulp_release"))])
	flush()
	all_ok = all_ok and ok_d
	if is_instance_valid(foe):
		foe.queue_free()
	_reset()
	say("fgulp 总 %s" % ("PASS" if all_ok else "FAIL"))
	await _inh_clean()
	await wait(0.3)


# ---------- 2026-11-30 化龙三期 §四（工作者 S）：平时 R「召龙」= 召出飞龙自主作战（--tsb-only=fsum；配 --tsb-level=mulan 看打野怪）----------
## 一、存活时长按熟练：Lv1（直接召，R 要 Lv10 才解锁）6 秒、Lv10 按 R 8.7 秒、Lv30 按 R 14.7 秒；到点飞回、化进龙魂（离龙魂 ≤ 2.5 米）；在场时 R 冷却顶满
## 二、索敌顺序：假灵宠（敌对的通用战斗体 kind = pet）→ 木桩扮玩家（meta combat_kind = player）→ 野怪（木桩），打掉一类换下一类
## 三、能被打：敌对的飞龙（AI 主人，扮「别人召的」）进 combat_foes → 主角 M1 连打、技能的 hit_area、法术的 hurt_area 都打得到它；掉血出血条，打光提前散（量几秒）
##     它自己出手打主角（主角那边的受击结算）；自己的飞龙挨「别人」的打（apply_u = net._sum_hit 的入口）→ 打光提前结束、R 开始转冷却
## 四、--tsb-level=mulan：身边一圈野怪，飞龙去打
func _fsum_alive(s: Variant) -> bool:
	return is_instance_valid(s) and bool((s as Node).call("alive_or_coming"))


## 等这条龙收掉（最多 limit 秒），每 every 秒拍一张（tag_n 张封顶）；返回真实秒数
func _fsum_wait(s: Variant, limit: float, tag: String, every: float, max_n: int) -> float:
	var t0 := Time.get_ticks_msec()
	var k := 0
	while _fsum_alive(s) and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if tag != "" and k < max_n and Time.get_ticks_msec() - t0 >= int(float(k) * every * 1000.0):
			await snap("%s_%02d" % [tag, k])
			k += 1
		else:
			await get_tree().process_frame
		_keep_fruit_t()
	return (Time.get_ticks_msec() - t0) * 0.001


func _keep_fruit_t() -> void:
	var fr: Node = player.fruit
	if fr != null and bool(fr.get("active")):
		fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 6.0))


## 按 R 直到飞龙出来（刚吃下去时登场演出 / 架势里按的会被吞掉）：最多 5 秒；返回飞龙（没有 = null）
func _fsum_press() -> Node3D:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		var cur: Variant = player.kit.call("summon_node") if player.kit.has_method("summon_node") else null
		if is_instance_valid(cur):
			return cur as Node3D
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		var casting: bool = player.air.state == player.air.A.ATTACK and str(player.air.move_id) == "dr_r"
		if not casting and int(player.kit.get("_buf_i")) != 3:
			(player.kit.get("cds") as Array)[3] = 0.0
			player.kit.call("press", 3)
		await wait(0.2)
		_keep_fruit_t()
	return null


func _fsum_soul_d(s: Variant) -> float:
	var sd: Dictionary = (s as Node).get("stat") if is_instance_valid(s) else {}
	return float(sd.get("merge_d", -1.0))


## 吃化龙（大世界里身边有怪在打我：挨打硬直里吃不下去 → 收招再试，最多 4 秒）
func _fsum_eat() -> bool:
	var fr: Node = player.fruit
	var ok: bool = await _inh_eat()
	var t0 := Time.get_ticks_msec()
	while not bool(fr.get("active")) and Time.get_ticks_msec() - t0 < 4000:
		fr.set("cd_t", 0.0)
		player.set_invuln(2.0)
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		if player.air.state != player.air.A.IDLE:
			player.air._to_idle()
		ok = bool(fr.call("eat"))
		await wait(0.3)
	if ok:
		await wait(0.75)
	return bool(fr.get("active"))


func _fruit_summon() -> void:
	var DS: GDScript = load("res://scripts/heroes/dragon_summon.gd")
	var Comb: GDScript = load("res://scripts/combat/combatant.gd")
	var PJ: GDScript = load("res://scripts/spell_projectile.gd")
	var fr: Node = player.fruit
	var all_ok := true
	var host: Node = (dummies[1] as Node).get_parent()
	# ---------- 一（Lv1：直接召，量公式和收尾）----------
	await _inh_clean()
	_inh_set(1, 0)
	await _fsum_eat()
	await wait(1.3)      # 传承登场演出（三期 §一）放完再召
	_park(6.0)
	await wait(0.3)
	var s1: Node3D = DS.call("spawn", player, player.kit, 1, false)
	var d1 := float(s1.get("dur"))
	var w1 := await _fsum_wait(s1, 14.0, "fsum_lv1", 0.2, 16)
	var st1: Dictionary = s1.get("stat") if is_instance_valid(s1) else {}
	var ok1 := absf(d1 - 6.0) < 0.01 and absf(float(st1.get("hunt", 0.0)) - 6.0) < 0.25 and str(st1.get("end", "")) == "time" \
			and float(st1.get("merge_d", 99.0)) <= 2.5 and bool(st1.get("merge_soul", false)) and int(st1.get("hits", 0)) >= 2
	say("fsum 一 Lv1 %s：dur %.2f 秒、打了 %.2f 秒（真实 %.1f 秒）收尾 %s 离龙魂 %.2f 米（化进龙魂 %s）· 出手 %s 命中 %d 下 合计 %.2f 单位 · 目标 %s" % [
			"PASS" if ok1 else "FAIL", d1, float(st1.get("hunt", 0.0)), w1, str(st1.get("end", "")), float(st1.get("merge_d", -1.0)),
			str(st1.get("merge_soul", false)), str(st1.get("attacks", {})), int(st1.get("hits", 0)), float(st1.get("dealt_u", 0.0)), str(st1.get("targets", []))])
	all_ok = all_ok and ok1
	flush()
	# ---------- 二（Lv10 按 R：索敌顺序 灵宠 → 玩家 → 野怪；冷却顶满）----------
	await _inh_clean()
	_inh_set(10, 0)
	await _fsum_eat()
	_park(6.0)
	var fwd: Vector3 = player.cam.flat_forward()
	var side := fwd.cross(Vector3.UP).normalized()
	var pet: Node3D = Comb.new()
	pet.name = "FakePet"
	pet.set("kind", "pet")
	pet.set("team", 99)
	pet.set("max_hp", 1.0e9)
	pet.set("hp", 1.0e9)
	pet.set("display_name", "灵宠")
	var pm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 1.2
	pm.mesh = sm
	pm.material_override = MeshLib.std_mat(Color(0.95, 0.62, 0.2), 0.6)
	pet.add_child(pm)
	host.add_child(pet)
	pet.global_position = (dummies[1] as Node3D).global_position - side * 9.0 + Vector3.UP * 1.6
	pet.call("set_foe", true)
	var dp: EnemyDummy = dummies[0]
	dp.set_meta("combat_kind", "player")
	var hp0 := {}
	for d: EnemyDummy in dummies:
		hp0[d] = d.hp
	var unl := bool(fr.call("slot_unlocked", 3))
	var s2: Node3D = await _fsum_press()
	var cd_hold := false
	var t_kind := []
	var t0 := Time.get_ticks_msec()
	var k := 0
	var phase := 0
	while _fsum_alive(s2) and Time.get_ticks_msec() - t0 < 16000:
		var el := (Time.get_ticks_msec() - t0) * 0.001
		if phase == 0 and el > 2.8:
			phase = 1
			pet.set("hp", 0.0)          # 灵宠没了 → 应换玩家
		elif phase == 1 and el > 5.6:
			phase = 2
			dp.alive = false            # 「玩家」没了 → 应换野怪
			dp.set("_respawn", 99.0)
		if k < 14 and Time.get_ticks_msec() - t0 >= k * 450:
			await snap("fsum_pri_%02d" % k)
			k += 1
		else:
			await get_tree().process_frame
		_keep_fruit_t()
		if float((player.kit.get("cds") as Array)[3]) >= float(player.kit.call("_cd_full", 3, false)) - 0.05:
			cd_hold = true
	var st2: Dictionary = s2.get("stat") if is_instance_valid(s2) else {}
	for tg: Variant in (st2.get("targets", []) as Array):
		var kk := str(tg).get_slice(":", 0)
		if t_kind.is_empty() or t_kind.back() != kk:
			t_kind.append(kk)
	var dealt := []
	for d2: EnemyDummy in dummies:
		dealt.append("%.2f" % ((float(hp0[d2]) - d2.hp) / player.hero_base()))
	var d2v := float(s2.get("dur")) if is_instance_valid(s2) else -1.0
	var ok2: bool = unl and is_instance_valid(s2) and absf(d2v - 8.7) < 0.01 and t_kind.size() >= 3 and t_kind[0] == "pet" and t_kind[1] == "player" and t_kind[2] == "mob" \
			and cd_hold and absf(float(st2.get("hunt", 0.0)) - 8.7) < 0.3 and str(st2.get("end", "")) == "time"
	say("fsum 二 Lv10 按 R %s：解锁 %s dur %.2f 打了 %.2f 秒 · 索敌顺序 %s（原始 %s）· 打掉木桩（玩家 / 野怪 / 野怪）%s 单位 · 在场时 R 冷却顶满 %s · 收尾 %s 离龙魂 %.2f · 出手 %s" % [
			"PASS" if ok2 else "FAIL", str(unl), d2v, float(st2.get("hunt", 0.0)), str(t_kind), str(st2.get("targets", [])), " / ".join(dealt), str(cd_hold),
			str(st2.get("end", "")), float(st2.get("merge_d", -1.0)), str(st2.get("attacks", {}))])
	all_ok = all_ok and ok2
	await wait(0.6)
	var cd_after := float((player.kit.get("cds") as Array)[3])
	say("fsum 二 收回后 R 冷却 %.1f / %.1f 秒（在转）" % [cd_after, float(player.kit.call("_cd_full", 3, false))])
	pet.queue_free()
	dp.remove_meta("combat_kind")
	_reset()
	flush()
	# ---------- 三（能被打：敌对的飞龙）----------
	for d3: EnemyDummy in dummies:
		d3.alive = false
		d3.set("_respawn", 99.0)
		(d3.get("_model") as Node3D).visible = false
	var owner_n := Node3D.new()
	owner_n.name = "FakeRival"
	host.add_child(owner_n)
	owner_n.global_position = player.global_position + fwd * 12.0 + Vector3.UP * 1.0
	owner_n.look_at(owner_n.global_position - fwd, Vector3.UP)
	var es: Node3D = DS.call("spawn_ai", owner_n, 99, 1, {"ai": false, "realm": player.realm_idx, "orbit_r": 2.5, "orbit_sp": 4.0})
	await wait(1.2)
	var in_t := (PJ.call("targets", get_tree()) as Array).has(es)
	var hp_e0 := float(es.get("hp"))
	player.air.target = es
	var tk0 := Time.get_ticks_msec()
	var bar_seen := false
	var kn := 0
	var killed_at := -1.0
	while _fsum_alive(es) and Time.get_ticks_msec() - tk0 < 12000:
		if player.st != Player.St.AIR:
			player.enter_air_combat()
		player.cam.lock = es      # 锁定它（大世界里身边还有别的怪：不锁的话「攻」会先打正在打我的怪）
		player.air.press_attack()
		var bar: Variant = es.get("_bar")
		if is_instance_valid(bar) and (bar as Node3D).visible:
			bar_seen = true
		if kn < 10 and Time.get_ticks_msec() - tk0 >= kn * 400:
			await snap("fsum_hit_%02d" % kn)
			kn += 1
		await wait(0.11)
		_keep_fruit_t()
	if not _fsum_alive(es):
		killed_at = (Time.get_ticks_msec() - tk0) * 0.001
	player.cam.lock = null
	var ste: Dictionary = es.get("stat") if is_instance_valid(es) else {}
	var ok3a := in_t and bar_seen and str(ste.get("end", "")) == "killed" and killed_at > 0.0
	say("fsum 三 敌对飞龙挨 M1 %s：在 Proj.targets 里 %s 血 %.2f 单位 · %.1f 秒打光（挨了 %d 下、%.2f 单位）· 血条出来过 %s · 收尾 %s" % [
			"PASS" if ok3a else "FAIL", str(in_t), hp_e0, killed_at, int(ste.get("hit_by", 0)), float(ste.get("taken_u", 0.0)), str(bar_seen), str(ste.get("end", ""))])
	await wait(0.6)
	flush()
	# 技能（kit_base.hit_area）/ 法术（Proj.hurt_area，老约定 receive_hit(攻方, info)）也打得到
	var es2: Node3D = DS.call("spawn_ai", owner_n, 99, 1, {"ai": false, "realm": player.realm_idx, "orbit_r": 2.5, "orbit_sp": 4.0})
	await wait(1.2)
	var h_a := float(es2.get("hp"))
	var n_area := int(player.kit.call("hit_area", es2.call("center"), 2.0, {"dmg": player.hero_base() * 0.5, "kb": 2.0}))
	await get_tree().process_frame
	var h_b := float(es2.get("hp"))
	var n_proj := int(PJ.call("hurt_area", player, es2.call("center"), 2.0, player.hero_base() * 0.5, fwd, Color.WHITE, false))
	await get_tree().process_frame
	var h_c := float(es2.get("hp"))
	var ok3b := n_area >= 1 and n_proj >= 1 and h_b < h_a - 0.3 and h_c < h_b - 0.3
	say("fsum 三 技能 / 法术打敌对飞龙 %s：hit_area 中 %d（%.2f → %.2f 单位）hurt_area 中 %d（→ %.2f）" % ["PASS" if ok3b else "FAIL", n_area, h_a, h_b, n_proj, h_c])
	es2.call("dismiss")
	# 敌对飞龙出手打主角（AI 主人，主角这边的受击结算）
	var es3: Node3D = DS.call("spawn_ai", owner_n, 99, 1, {"ai": true, "realm": player.realm_idx})
	var hurt_n := 0
	var hp_prev: float = player.melee.hp
	var tl := Time.get_ticks_msec()
	var ks := 0
	while _fsum_alive(es3) and Time.get_ticks_msec() - tl < 5000:
		if player.melee.hp < hp_prev - 0.01:
			hurt_n += 1
		hp_prev = player.melee.hp
		if ks < 6 and Time.get_ticks_msec() - tl >= 1500 + ks * 500:
			await snap("fsum_foe_%02d" % ks)
			ks += 1
		else:
			await get_tree().process_frame
	var st3: Dictionary = es3.get("stat") if is_instance_valid(es3) else {}
	var ok3c := int(st3.get("hits", 0)) >= 1 and hurt_n >= 1 and str(st3.get("targets", [])).contains("player:")
	say("fsum 三 敌对飞龙打主角 %s：出手 %s 命中 %d 下 · 主角掉血 %d 次 · 目标 %s" % ["PASS" if ok3c else "FAIL", str(st3.get("attacks", {})), int(st3.get("hits", 0)), hurt_n, str(st3.get("targets", []))])
	if is_instance_valid(es3):
		es3.call("dismiss")
	owner_n.queue_free()
	all_ok = all_ok and ok3a and ok3b and ok3c
	flush()
	for d4: EnemyDummy in dummies:
		d4.alive = true
		d4.set("_respawn", 0.0)
		(d4.get("_model") as Node3D).visible = true
	_reset()
	# ---------- 四（Lv30：14.7 秒；自己的飞龙挨「别人」的打 → 打光提前结束、R 开始转冷却）----------
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 0)
	await _fsum_eat()
	_park(6.0)
	var mobs: Array = []
	var mgr: Variant = null
	if _level != "":
		var lvl: Variant = m.get("level")
		mgr = lvl.get("raid") if lvl != null else null
		if mgr != null and bool(mgr.get("running")):
			mgr.set("_credits", -1.0e9)
			mgr.set("_rival_t", 1.0e9)
			var RaidData: GDScript = load("res://scripts/raid_data.gd")
			mobs = _raid_ring(mgr, RaidData, int(mgr.get("region")), 5, 0, 15.0)
			for d5: EnemyDummy in dummies:
				d5.alive = false
				d5.set("_respawn", 99.0)
				(d5.get("_model") as Node3D).visible = false
	var s4: Node3D = await _fsum_press()
	var d4v := float(s4.get("dur")) if is_instance_valid(s4) else -1.0
	var w4 := await _fsum_wait(s4, 40.0, "fsum_lv30", 0.9, 18)
	var st4: Dictionary = s4.get("stat") if is_instance_valid(s4) else {}
	var mob_hurt := 0
	var mob_dead := 0
	for mb: Variant in mobs:
		if not is_instance_valid(mb) or not bool(mb.is_alive()):
			mob_dead += 1
		elif float(mb.get("hp")) < float(mb.get("hp_max")) - 0.01:
			mob_hurt += 1
	var ok4 := absf(d4v - 14.7) < 0.01 and absf(float(st4.get("hunt", 0.0)) - 14.7) < 0.35 and str(st4.get("end", "")) == "time" and int(st4.get("hits", 0)) >= 4
	if not mobs.is_empty():
		ok4 = ok4 and mob_hurt + mob_dead >= 2 and str(st4.get("targets", [])).contains("mob:")
	say("fsum 四 Lv30 %s：dur %.2f 打了 %.2f 秒（真实 %.1f）· 出手 %s 命中 %d 下 合计 %.2f 单位 · 野怪 %d 只：受伤 %d 死 %d · 收尾 %s 离龙魂 %.2f · 目标 %s" % [
			"PASS" if ok4 else "FAIL", d4v, float(st4.get("hunt", 0.0)), w4, str(st4.get("attacks", {})), int(st4.get("hits", 0)), float(st4.get("dealt_u", 0.0)),
			mobs.size(), mob_hurt, mob_dead, str(st4.get("end", "")), float(st4.get("merge_d", -1.0)), str(st4.get("targets", []))])
	all_ok = all_ok and ok4
	flush()
	_reset()
	await wait(0.3)
	var s5: Node3D = await _fsum_press()
	await wait(1.2)
	var hp5 := float(s5.get("max_hp")) if is_instance_valid(s5) else -1.0
	var n5 := 0
	var tk5 := Time.get_ticks_msec()
	while _fsum_alive(s5) and n5 < 12:
		s5.call("apply_u", 2.4, fwd, false)
		n5 += 1
		await snap("fsum_die_%02d" % n5)
		await wait(0.25)
	var t5 := (Time.get_ticks_msec() - tk5) * 0.001
	for j in 4:
		await snap("fsum_die_x%d" % j)
		await wait(0.12)
	var st5: Dictionary = s5.get("stat") if is_instance_valid(s5) else {}
	await wait(0.5)
	var cd5 := float((player.kit.get("cds") as Array)[3])
	var full5 := float(player.kit.call("_cd_full", 3, false))
	var ok5 := str(st5.get("end", "")) == "killed" and n5 == int(ceil(hp5 / 2.4)) and float(st5.get("hunt", 99.0)) < 4.0 and cd5 > 0.5 and cd5 < full5 - 0.3
	say("fsum 四 自己的飞龙被打光 %s：血 %.2f 单位（熟练 ×%.2f）挨 %d 下 2.4 单位 %.1f 秒打光、打了 %.2f 秒提前收 %s · R 冷却在转 %.1f / %.1f" % [
			"PASS" if ok5 else "FAIL", hp5, float(fr.call("dmg_k", true)), n5, t5, float(st5.get("hunt", -1.0)), str(st5.get("end", "")), cd5, full5])
	all_ok = all_ok and ok5
	flush()
	if mgr != null:
		_raid_kill(mobs)
	for d6: EnemyDummy in dummies:
		d6.alive = true
		d6.set("_respawn", 0.0)
		(d6.get("_model") as Node3D).visible = true
	_reset()
	say("fsum 总 %s" % ("PASS" if all_ok else "FAIL"))
	await _inh_clean()
	_inh_set(InhDefs.MAX_LV, 4)      # 还原成果实走查的默认（满级满觉醒），后面的 far / faw* 照这个摆
	await wait(0.3)


# ---------- 2026-11-30 化龙三期（工作者 P）：fcine 传承登场演出 / fen 龙息能量制 ----------

func _ui_vis(n: Variant) -> bool:
	return n is Node and is_instance_valid(n) and bool((n as Node).get("visible"))


## fcine：传承登场演出（scripts/inherit/inherit_cine.gd）——
##   ① 化龙：每 60 毫秒拍一张（约 2.3 秒）。断言：开演就有演出节点、特写机位摆得下（cam_ok）、停的那段镜头在人正前方（人→镜头 和 人的朝向夹角 < 60°、
##      离身体中心 1.9 ~ 3.6 米）、镜头离人最近 ≥ 1.4 米（绕过来时没穿过人）、人在画面偏左、题字在右半边、大字都写出来了、朱印盖了、
##      hud / 触屏键演出期间藏着、演完还回来、cine_k 归零、节点没了、结束原因 done
##   ② 打断：再吃一回，0.45 秒时化龙被收掉 → 两帧内收尾（原因 ended）、镜头 / 界面当帧还回去
##   ③ 通用：一份只有 cine_title 的 def（「天羽剑诀」，没有 cine_fx、不要求传承中）放一回：原因 done、四个大字、界面还回去
##   ④ 架势被打断（吸气 / 握拳那一下被 _to_idle 收掉）→ 提前出镜、无敌收掉，照样演完收尾
func _fruit_cine() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
		await wait(0.2)
	_reset()
	_park(5.0)
	await wait(0.6)
	var hud: Variant = m.get("hud")
	var tc: Variant = m.get("touch")
	var hud0 := _ui_vis(hud)
	var tc0 := _ui_vis(tc)
	var ok_eat := bool(fr.call("eat"))
	var cine: Node = InhCine.node_of(player)
	var got := cine != null
	var res := {"r": ""}
	if cine != null:
		cine.finished.connect(func(r: String) -> void: res["r"] = r)
	var vs := get_viewport().get_visible_rect().size
	var cam3 := get_viewport().get_camera_3d()
	var t0 := Time.get_ticks_msec()
	var n := 0
	var hid := true
	var hold_n := 0
	var ang_max := 0.0
	var d_lo := 99.0
	var d_hi := 0.0
	var char_x := 0.0
	var title_x := 1.0
	var written := 0
	var chars := 0
	var seal_on := false
	var max_k := 0.0
	var t_done := -1.0
	while Time.get_ticks_msec() - t0 < 2300:
		var el := (Time.get_ticks_msec() - t0) * 0.001
		var cn: Node = InhCine.node_of(player)
		max_k = maxf(max_k, player.cam.cine_k)
		if cn != null:
			if int(cn.get("phase")) == 1 and float(cn.get("t")) > 0.42:
				hold_n += 1
				hid = hid and not _ui_vis(hud) and not _ui_vis(tc)
				var c := player.center()
				var e := cam3.global_position
				var fd: Vector3 = cn.get("face_dir")
				var to := Vector3(e.x - c.x, 0.0, e.z - c.z)
				ang_max = maxf(ang_max, rad_to_deg(to.angle_to(fd)))
				d_lo = minf(d_lo, e.distance_to(c))
				d_hi = maxf(d_hi, e.distance_to(c))
				if not cam3.is_position_behind(c):
					char_x = maxf(char_x, cam3.unproject_position(c + Vector3.UP * 0.4).x / vs.x)
				var cs: Array = cn.get("_chars")
				chars = cs.size()
				written = 0
				for e2: Array in cs:
					if bool(e2[3]):
						written += 1
					title_x = minf(title_x, ((e2[0] as Control).global_position.x) / vs.x)
				var sl: Variant = cn.get("_seal")
				seal_on = sl is Control and (sl as Control).visible
		elif t_done < 0.0:
			t_done = el
		if Time.get_ticks_msec() - t0 >= n * 60 and n < 38:
			await snap("fcine_%02d" % n)
			n += 1
		else:
			await get_tree().process_frame
	var db: Dictionary = InhCine.dbg.duplicate()
	var ui_back := (not hud0 or _ui_vis(hud)) and (not tc0 or _ui_vis(tc))
	var cam_back := player.cam.cine_k <= 0.001
	var gone := InhCine.node_of(player) == null
	var ok1 := ok_eat and got and bool(db.get("cam_ok", false)) and hold_n > 3 and ang_max < 60.0 and d_lo > 1.9 and d_hi < 3.6 \
			and float(db.get("min_d", 0.0)) >= 1.4 and char_x < 0.5 and title_x > 0.55 and written == chars and chars == 2 and seal_on \
			and hid and ui_back and cam_back and gone and str(res["r"]) == "done" and max_k > 0.99
	say("fcine ① %s：吃 %s · 演出节点 %s · 特写 %s（%s 侧）· 停的那段 %d 帧：镜头偏离人朝向最多 %.0f°、离人 %.2f ~ %.2f 米，全程最近 %.2f 米 · 人在画面 x≤%.2f、题字 x≥%.2f · 大字 %d/%d 朱印 %s · 界面 藏 %s 还 %s（%.2f 秒）· 镜头 接管 %.2f 还 %s（%.2f 秒）· 收尾 %s（%.2f 秒，%s）" % [
			"PASS" if ok1 else "FAIL", str(ok_eat), str(got), str(db.get("cam_ok", false)), "右" if float(db.get("side", 1.0)) > 0.0 else "左", hold_n, ang_max, d_lo, d_hi,
			float(db.get("min_d", 0.0)), char_x, title_x, written, chars, str(seal_on), str(hid), str(ui_back), float(db.get("ui_back_t", -1.0)), max_k, str(cam_back),
			float(db.get("cam_back_t", -1.0)), str(gone), t_done, str(res["r"])])
	flush()
	# ② 化龙中途被收掉
	fr.call("end", "reset")
	_reset()
	_park(5.0)
	await wait(0.5)
	fr.call("eat")
	var res2 := {"r": ""}
	var c2: Node = InhCine.node_of(player)
	var got2 := c2 != null      # 先记下来：收尾后节点就释放了（释放了的对象和 null 比较是 true）
	if got2:
		c2.finished.connect(func(r: String) -> void: res2["r"] = r)
	await wait(0.45)
	var hid2 := not _ui_vis(hud) and not _ui_vis(tc)
	fr.call("end", "reset")
	await get_tree().process_frame
	await get_tree().process_frame
	await snap("fcineX_0")
	var ok2 := got2 and InhCine.node_of(player) == null and str(res2["r"]) == "ended" and player.cam.cine_k <= 0.001 and hid2 \
			and (not hud0 or _ui_vis(hud)) and (not tc0 or _ui_vis(tc))
	say("fcine ② 打断 %s：节点 %s · 0.45 秒时界面藏着 %s（hud %s 触屏 %s）· 化龙被收掉 → 收尾 %s（%s）· 镜头 %.4f · 界面还回来 %s" % ["PASS" if ok2 else "FAIL", str(got2),
			str(hid2), str(hud0), str(tc0), str(InhCine.node_of(player) == null), str(res2["r"]), player.cam.cine_k, str((not hud0 or _ui_vis(hud)) and (not tc0 or _ui_vis(tc)))])
	# ③ 通用接口：别的传承（这里拿名录里的「天羽剑诀」当名字，没有 cine_fx、不在传承中）
	_reset()
	_park(5.0)
	await wait(0.6)
	var res3 := {"r": ""}
	var c3: Node = InhCine.play(player, "", {"def": {"cine_title": "天羽剑诀"}, "need_fruit": false})
	var got3 := c3 != null
	if got3:
		c3.finished.connect(func(r: String) -> void: res3["r"] = r)
	var t3 := Time.get_ticks_msec()
	var k3 := 0
	var chars3 := 0
	while Time.get_ticks_msec() - t3 < 2000:
		var cn3: Node = InhCine.node_of(player)
		if cn3 != null:
			chars3 = (cn3.get("_chars") as Array).size()
		if Time.get_ticks_msec() - t3 >= k3 * 220 and k3 < 7:
			await snap("fcineG_%d" % k3)
			k3 += 1
		else:
			await get_tree().process_frame
	var ok3 := got3 and str(res3["r"]) == "done" and chars3 == 4 and player.cam.cine_k <= 0.001 and (not hud0 or _ui_vis(hud)) \
			and InhCine.node_of(player) == null
	say("fcine ③ 通用 %s：节点 %s「%s」%d 个大字 · 收尾 %s（节点没了 %s）· 特写 %s · 镜头 %.4f · 界面 %s" % ["PASS" if ok3 else "FAIL", str(got3), str(InhCine.dbg.get("title", "")), chars3,
			str(res3["r"]), str(InhCine.node_of(player) == null), str(InhCine.dbg.get("cam_ok", false)), player.cam.cine_k, str(not hud0 or _ui_vis(hud))])
	# ④ 架势被打断：握拳挺胸那一下被收掉（像被闪现打断）→ 提前出镜、无敌收掉
	_reset()
	_park(5.0)
	await wait(0.4)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	fr.call("eat")
	var res4 := {"r": ""}
	var c4: Node = InhCine.node_of(player)
	var got4 := c4 != null
	if got4:
		c4.finished.connect(func(r: String) -> void: res4["r"] = r)
	await wait(0.4)
	player.air._to_idle()
	await get_tree().process_frame
	await get_tree().process_frame
	var ph4 := int(c4.get("phase")) if c4 != null and is_instance_valid(c4) else -1
	var inv4 := player.is_invuln()
	var t4 := Time.get_ticks_msec()
	while InhCine.node_of(player) != null and Time.get_ticks_msec() - t4 < 1500:
		await get_tree().process_frame
	var out4 := (Time.get_ticks_msec() - t4) * 0.001
	var ok4 := got4 and ph4 == 2 and not inv4 and str(res4["r"]) == "done" and out4 < 0.6 and player.cam.cine_k <= 0.001
	say("fcine ④ 架势被打断 %s：节点 %s · 两帧后 phase %d（2 = 出镜）· 无敌 %s · %.2f 秒后收尾（%s）· 镜头 %.4f" % ["PASS" if ok4 else "FAIL", str(got4), ph4, str(inv4), out4,
			str(res4["r"]), player.cam.cine_k])
	say("fcine 总 %s" % ("PASS" if ok1 and ok2 and ok3 and ok4 else "FAIL"))
	flush()
	await wait(1.2)


## fen：龙息能量制（三期 §三）—— 按住喷 0.9 秒松手（不进冷却、能量剩约 70%、技能键是亮的、桌面格子写剩余能量）→ 再按 = 点火（dr_e2，0.2 秒内开喷）
##   喷 0.9 秒松手（剩约 40%）→ 再按住不放喷到光（empty：进冷却 8 秒、能量 0）；三口一共 ≈ 3.0 秒、中间木桩挨的 ≈ 1.5 × 熟练（分几口喷总量一样）；
##   冷却转完能量回满、下一口是完整吸气（dr_e）；吸气里被打断 = 能量不花、冷却退回去
func _fruit_energy() -> void:
	await _keep_fruit()
	if player.air.awake_t > 0.0:
		player.air.end_awaken()
		await wait(0.4)
	_reset()
	_park(5.0)
	await wait(0.6)
	var kit: Node = player.kit
	var fr: Node = player.fruit
	var mids: Array = []
	var lags: Array = []
	var ts: Array = []
	var why: Array = []
	var cds: Array = []
	var ens: Array = []
	var rdy: Array = []
	var infos: Array = []
	for k in 3:
		while player.air.state == player.air.A.ATTACK and not bool(player.air._hit_done):
			await get_tree().process_frame
		var tp := Time.get_ticks_msec()
		kit.call("press", 0)
		mids.append(str(player.air.move_id))
		var g := 0
		while not bool(kit.call("breath_on")) and g < 120:
			g += 1
			await get_tree().process_frame
		lags.append((Time.get_ticks_msec() - tp) * 0.001)
		var hold := 0.9 if k < 2 else 5.0
		var th := Time.get_ticks_msec()
		var shot := false
		while bool(kit.call("breath_on")) and (Time.get_ticks_msec() - th) * 0.001 < hold:
			if not shot and (Time.get_ticks_msec() - th) * 0.001 > 0.45:
				shot = true
				await snap("fenB_%d" % k)
			else:
				await get_tree().process_frame
		kit.call("release", 0)
		g = 0
		while bool(kit.call("breath_on")) and g < 60:
			g += 1
			await get_tree().process_frame
		var sb: Dictionary = (kit.get("stat_br") as Dictionary).duplicate()
		ts.append(float(sb.get("t", 0.0)))
		why.append(str(sb.get("reason", "")))
		await wait(0.3)
		cds.append(float((kit.get("cds") as Array)[0]))
		ens.append(float(kit.call("skill_energy", 0)))
		rdy.append(bool(kit.call("skill_ready", 0)))
		infos.append((kit.call("skill_info", 0) as Dictionary).duplicate())
		await snap("fen_%d" % k)
	var d1: EnemyDummy = dummies[1]
	var mid_u := (d1.max_hp - d1.hp) / player.hero_base()
	var want := 1.5 * float(fr.call("dmg_k", false))
	var tsum := float(ts[0]) + float(ts[1]) + float(ts[2])
	var cd_full := float(kit.call("_cd_full", 0, false))
	var info0: Dictionary = infos[0]
	# 点火快不快按招式表认（dr_e2 的判定 0.08 秒对 dr_e 的 0.25 秒）；墙钟时间只打出来看（隐藏窗口里头一回用的招 / 特效那一帧会卡）
	var ok1 := mids == ["dr_e", "dr_e2", "dr_e2"] and float(player.air._mv("dr_e2").get("hit", 1.0)) < 0.15 \
			and why == ["release", "release", "empty"] and float(cds[0]) < 0.05 and float(cds[1]) < 0.05 and bool(rdy[0]) and bool(rdy[1]) \
			and float(ens[0]) > 0.6 and float(ens[0]) < 0.8 and float(ens[1]) > 0.3 and float(ens[1]) < 0.5 and float(cds[2]) > cd_full - 0.6 and float(ens[2]) <= 0.001 \
			and not bool(rdy[2]) and absf(tsum - 3.0) < 0.15 and mid_u > want * 0.85 and mid_u < want * 1.03 \
			and float(info0.get("fuel", -1.0)) > 0.6 and float(info0.get("energy", -1.0)) > 0.6
	say("fen ① %s：三口 招 %s · 开喷用了 %.2f / %.2f / %.2f 秒 · 喷了 %.2f / %.2f / %.2f 秒（共 %.2f，满 3.0）· 停火 %s · 冷却 %.2f / %.2f / %.2f（满 %.1f）· 能量 %.2f / %.2f / %.2f · 能放 %s · 第一口后格子 火 %.2f 能量 %.2f · 中间木桩 %.2f 单位（一整条 %.2f）" % [
			"PASS" if ok1 else "FAIL", str(mids), float(lags[0]), float(lags[1]), float(lags[2]), float(ts[0]), float(ts[1]), float(ts[2]), tsum, str(why),
			float(cds[0]), float(cds[1]), float(cds[2]), cd_full, float(ens[0]), float(ens[1]), float(ens[2]), str(rdy), float(info0.get("fuel", -1.0)),
			float(info0.get("energy", -1.0)), mid_u, want])
	# ② 冷却转完（直接清零）→ 能量回满、下一口是完整吸气
	(kit.get("cds") as Array)[0] = 0.0
	var en_full := float(kit.call("skill_energy", 0))
	while player.air.state == player.air.A.ATTACK and not bool(player.air._hit_done):
		await get_tree().process_frame
	kit.call("press", 0)
	var mid2 := str(player.air.move_id)
	await wait(0.5)
	kit.call("release", 0)
	var g2 := 0
	while (bool(kit.call("breath_on")) or player.air.state == player.air.A.ATTACK) and g2 < 120:
		g2 += 1
		await get_tree().process_frame
	await wait(0.2)
	var ok2 := en_full > 0.999 and mid2 == "dr_e"
	say("fen ② 冷却转完 %s：能量 %.2f · 下一口 %s（完整吸气）" % ["PASS" if ok2 else "FAIL", en_full, mid2])
	# ③ 吸气里被打断：能量不花、冷却退回去
	_reset()
	await wait(0.3)
	kit.call("press", 0)
	var mid3 := str(player.air.move_id)
	var cd_on := float((kit.get("cds") as Array)[0])
	await wait(0.06)
	player.air._to_idle()
	kit.call("release", 0)
	await get_tree().process_frame
	await get_tree().process_frame
	var cd3 := float((kit.get("cds") as Array)[0])
	var en3 := float(kit.call("skill_energy", 0))
	var ok3 := cd_on > 1.0 and cd3 < 0.05 and en3 > 0.999 and not bool(kit.call("breath_on"))
	say("fen ③ 吸气被打断 %s：起手招 %s · 起手时冷却 %.2f → 打断后 %.2f · 能量 %.2f · 喷着 %s" % ["PASS" if ok3 else "FAIL", mid3, cd_on, cd3, en3, str(kit.call("breath_on"))])
	say("fen 总 %s" % ("PASS" if ok1 and ok2 and ok3 else "FAIL"))
	flush()
	_reset()
	await wait(0.5)
