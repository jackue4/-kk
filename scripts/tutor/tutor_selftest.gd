extends Node
## 新手教学自检（2026-12-08）：`-- --tutorial --tutor-test [--touch] [--tt-ch=basic,fajue,inherit]`
## 开机进教学场，按真实输入（InputEventAction，同触屏按钮发的）一步步做完基础章，再进法诀章、传承章；每一步打印用时，关键处截图到 _shots/preview/tut_*.jpg。
## tutor_hub.gd 在带 --tutor-test 时 load 它（不进正式流程）。故意不写 class_name。

var main: Node
var res: Array = []
var _shot_i := 0
var _tag := "pc"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tag = "tc" if OS.get_cmdline_user_args().has("--touch") else "pc"
	_run.call_deferred()


func _lvl() -> Node:
	var l: Variant = main.get("level")
	return l if l != null and is_instance_valid(l) and str((l as Node).name) == "Tutor" else null


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return false


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	ev.strength = 1.0 if on else 0.0
	Input.parse_input_event(ev)


func _tap(a: String, hold := 0.08) -> void:
	_act(a, true)
	await _wait(hold)
	_act(a, false)


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var w := 1000
	img.resize(w, int(float(img.get_height()) * float(w) / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	_shot_i += 1
	var p := ProjectSettings.globalize_path("res://_shots/preview/tut_%s_%02d_%s.jpg" % [_tag, _shot_i, nm])
	img.save_jpg(p, 0.85)
	print("[tutor-test] 截图 ", p)


func _ok(name: String, ok: bool, extra := "") -> void:
	res.append([name, ok])
	print("[tutor-test] %s %s %s" % ["✓" if ok else "✗", name, extra])


## 等卡片弹出来（返回步骤 id）
func _card(lv: Node) -> String:
	await _until(func() -> bool: return bool((lv.get("ui") as Node).call("is_open")), 12.0)
	await _wait(0.45)
	return str((lv.get("_step") as Dictionary).get("id", ""))


func _press_card(lv: Node, act := "go") -> void:
	lv.call("_on_card", act)
	await _wait(0.25)


func _step_id(lv: Node) -> String:
	return str((lv.get("_step") as Dictionary).get("id", ""))


func _run() -> void:
	await _until(func() -> bool: return _lvl() != null, 60.0)
	var chs := ["basic", "fajue", "inherit"]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tt-ch="):
			chs = Array(a.get_slice("=", 1).split(","))
	for ch: String in chs:
		if ch != "basic" or _lvl() == null:
			await _until(func() -> bool: return main.get("level") == null and not bool(main.get("_switching")), 20.0)
			await _wait(0.5)
			main.call("enter_tutorial", ch)
			await _until(func() -> bool: return _lvl() != null, 30.0)
		await _chapter(_lvl(), ch)
	if OS.get_cmdline_user_args().has("--hub-guide"):
		await _hub_guide()
	var bad := res.filter(func(r: Array) -> bool: return not bool(r[1]))
	print("[tutor-test] 完：%d 项，失败 %d 项 %s" % [res.size(), bad.size(), str(bad)])
	await _wait(0.5)
	get_tree().quit()


func _chapter(lv: Node, ch: String) -> void:
	var p: Player = main.get("player")
	var n_steps := (lv.get("steps") as Array).size()
	var shots_left := 99
	# --tt-from=<步骤 id>：直接跳到那一步（单测新步骤用）
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tt-from="):
			var want := a.get_slice("=", 1)
			var arr: Array = lv.get("steps")
			for i in arr.size():
				if str((arr[i] as Dictionary).get("id", "")) == want:
					await _card(lv)
					(lv.get("ui") as Node).call("close_card")
					lv.set("idx", i - 1)
					lv.call("_next")
					print("[tutor-test] 跳到 ", want)
	while true:
		var sid := await _card(lv)
		var st: Dictionary = lv.get("_step")
		if sid == "":
			break
		if shots_left > 0 and (ch == "basic" or str(st.get("kind")) == "task"):
			await _shot("card_" + sid)
		if st.has("clip"):
			await _wait(1.2)
			var cv: Variant = (lv.get("ui") as Node).get("_vid")
			var cpos := float((cv as VideoStreamPlayer).stream_position) if cv != null and is_instance_valid(cv) else -1.0
			_ok("%s 示范小视频在播" % sid, cv != null and is_instance_valid(cv) and (cv as VideoStreamPlayer).is_playing() and cpos > 0.5, "播到 %.1fs" % cpos)
		if st.has("video"):
			# 介绍片在卡里真的在播（网页版也要能解 Theora）
			await _wait(1.5)
			var vp: Variant = (lv.get("ui") as Node).get("_vid")
			var pos := float((vp as VideoStreamPlayer).stream_position) if vp != null and is_instance_valid(vp) else -1.0
			_ok("%s 介绍片在播" % sid, vp != null and is_instance_valid(vp) and (vp as VideoStreamPlayer).is_playing() and pos > 0.5, "播到 %.1fs" % pos)
		var t0 := Time.get_ticks_msec()
		if bool(st.get("end", false)):
			_ok("%s 章走到最后一页" % ch, int(lv.get("idx")) == n_steps - 1)
			await _press_card(lv, "hub")
			var back := await _until(func() -> bool: return main.get("level") == null and not bool(main.get("_switching")), 20.0)
			var stv := int(preload("res://scripts/tutor/tutor_store.gd").state(ch))
			_ok("%s 章学完回到主城、存档记学完" % ch, back and stv == 2, "state=%d" % stv)
			return
		await _press_card(lv, "go")
		if str(st.get("kind")) != "task":
			continue
		await _do_task(lv, p, str(st.get("check", "")))
		var done := await _until(func() -> bool: return float(lv.get("_done_t")) >= 0.0 or _step_id(lv) != sid, 14.0 if sid != "spar" else 20.0)
		if sid in ["move", "combo", "derive", "skills", "clash", "spar", "awaken", "fj_cast", "inh_skill"]:
			await _shot("do_" + sid)
		_ok("%s · %s" % [ch, sid], done, "%.1fs 进度 %d/%d" % [float(Time.get_ticks_msec() - t0) / 1000.0, int(lv.get("_n")), int(st.get("need", 1))])
		if not done:
			# 卡住了：强行算完，接着测后面的
			lv.call("_complete")
		await _until(func() -> bool: return _step_id(lv) != sid, 5.0)


func _air_up(p: Player) -> void:
	if p.st != Player.St.AIR:
		await _tap("attack")
		await _until(func() -> bool: return p.st == Player.St.AIR, 2.0)
		await _wait(0.6)


## 走到木桩跟前（dist 米内）、镜头朝它
func _close_in(lv: Node, p: Player, dist := 3.0) -> void:
	var cam: CameraRig = main.get("cam")
	var d: Node3D = lv.get("dummy")
	var tw := 0.0
	while tw < 6.0 and Vector2(p.global_position.x - d.global_position.x, p.global_position.z - d.global_position.z).length() > dist:
		var dd := d.global_position - p.global_position
		cam.yaw = atan2(-dd.x, -dd.z)
		_act("move_forward", true)
		await get_tree().process_frame
		tw += get_process_delta_time()
	_act("move_forward", false)
	cam.yaw = atan2(-(d.global_position - p.global_position).x, -(d.global_position - p.global_position).z)


## 卡片上能看到的字（重看说明时核对招名）
func _card_text(lv: Node) -> String:
	var out := ""
	var c: Variant = (lv.get("ui") as Node).get("_card")
	if c == null:
		return out
	for n: Node in (c as Node).find_children("*", "Label", true, false):
		out += (n as Label).text + "|"
	return out


func _do_task(lv: Node, p: Player, chk: String) -> void:
	var cam: CameraRig = main.get("cam")
	match chk:
		"derive":
			# 攻 攻 前推+攻（挑月）；再来一套 攻 攻 右推+攻（绕身击）
			for dir: String in ["move_forward", "move_right", "move_forward", "move_right"]:
				if int(lv.get("_n")) >= 2:
					break
				(lv.get("dummy") as Node).call("demo_reset", Vector3(0.0, 1.25, 6.0))
				await _until(func() -> bool: return p.air.state == p.air.A.IDLE, 2.5)
				await _close_in(lv, p, 3.0)
				await _tap("attack")
				await _wait(0.26)
				await _tap("attack")
				await _wait(0.16)
				_act(dir, true)
				await _tap("attack")
				await _wait(0.12)
				_act(dir, false)
				await _wait(1.4)
		"clash":
			# 剑蓄力刀光对冲：拿着剑腾空、到木桩 12 米内，按住攻蓄力、松手（木桩会还一道一样强的）。
			# 实际是贴脸放的：腾空那一下点攻、离得近时按攻都会先吸到木桩跟前（玩家从上一步过来也多半这样）；离十来米放的 2026-12-17 另验过也能对上
			var Cl: GDScript = load("res://scripts/heroes/cg_clash.gd")
			var n0 := int(Cl.get("played"))
			for attempt in 4:
				if int(lv.get("_n")) >= 1:
					break
				await _air_up(p)
				await _close_in(lv, p, 12.0)
				_act("attack", true)
				await _wait(1.0)
				var chg: bool = p.air.state == p.air.A.CHARGE
				_act("attack", false)
				var hit := await _until(func() -> bool: return int(Cl.get("played")) > n0, 2.0)
				print("[tutor-test] 蓄力 %s 武器 %s 对冲 %s" % [str(chg), p.weapon, str(hit)])
				await _wait(2.0)
		"spar":
			# 打到它倒：连段 + 技能轮着来
			var ts := 0.0
			var acts := ["air_shot", "skill_next", "summon", "ult"]
			var k := 0
			while ts < 50.0 and float(lv.get("_done_t")) < 0.0 and _step_id(lv) == "spar":
				# 它出拳时撞上了 = 拳劲对拼：狂点压过去
				var tb := 0.0
				while p.air.state == p.air.A.BRAWL and tb < 8.0:
					await _tap("attack", 0.04)
					await _wait(0.04)
					tb += 0.09
					ts += 0.09
				await _air_up(p)
				await _close_in(lv, p, 3.5)
				for i in 4:
					await _tap("attack")
					await _wait(0.22)
				await _tap(str(acts[k % 4]), 0.1)
				k += 1
				await _wait(0.8)
				ts += 2.3
				var dm: Node = lv.get("dummy")
				print("[tutor-test] 实战 木桩 hp %.0f/%.0f state=%d ai=%s 距离 %.1f" % [float(dm.get("hp")), float(dm.get("hp_max")), int(dm.get("state")), str(dm.get("ai_enabled")), p.center().distance_to(dm.call("center"))])
		"ring":
			for r: Vector3 in (lv.get_script() as GDScript).get_script_constant_map()["RINGS"]:
				# 真实输入走过去：转向光圈、按住前进（走不到就挪过去）
				var t := 0.0
				while t < 6.0 and Vector2(p.global_position.x - r.x, p.global_position.z - r.z).length() > 2.0:
					var d := r - p.global_position
					cam.yaw = atan2(-d.x, -d.z)
					_act("move_forward", true)
					await get_tree().process_frame
					t += get_process_delta_time()
				_act("move_forward", false)
				if Vector2(p.global_position.x - r.x, p.global_position.z - r.z).length() > 2.0:
					print("[tutor-test] 走不到光圈，挪过去")
					p.global_position = Vector3(r.x, 0.1, r.z)
				await _wait(0.3)
		"look":
			for i in 90:
				cam.yaw += 0.07
				await get_tree().process_frame
		"fly":
			# 照卡上教的：点「飞」起飞 → 抬头往前推，依次穿过四个光环 → 再点「飞」（「落」）降落
			await _tap("fly", 0.12)
			await _wait(0.8)
			var path: Array = (lv.get_script() as GDScript).get_script_constant_map()["SKY_PATH"]
			_act("move_forward", true)
			for i in path.size():
				var tw := 0.0
				while int(lv.get("_sky_i")) <= i and tw < 7.0:
					aim_fly(cam, p.center(), path[i])
					await get_tree().process_frame
					tw += get_process_delta_time()
				print("[tutor-test] 光环 %d：%s（%.1fs）" % [i + 1, str(int(lv.get("_sky_i")) > i), tw])
			_act("move_forward", false)
			cam.pitch = CameraRig.PITCH_DEFAULT
			await _wait(0.3)
			await _tap("fly", 0.12)
			var ld := await _until(func() -> bool: return bool(lv.get("_landed")), 6.0)
			print("[tutor-test] 降落 %s 状态 %d" % [str(ld), p.st])
		"ram":
			# 2026-12-14 超能飞行：照卡上教的 —— 起飞 → 对准那栋房子 → 按住「闪」加力 → 烧着撞穿 → 落地
			var hs: Vector3 = (lv.get_script() as GDScript).get_script_constant_map()["HOUSE_AT"]
			var house: Node = lv.get("_house")
			var cells0 := int(house.get("left")) if house != null else -1
			await _tap("fly", 0.12)
			await _until(func() -> bool: return p.st == Player.St.FLY, 3.0)
			_act("move_forward", true)
			_act("sprint", true)
			var tr := 0.0
			var heat_max := 0.0
			var shot_burn := false
			while int(lv.get("_n")) < 2 and tr < 12.0:
				aim_fly(cam, p.center(), hs + Vector3(0.0, 3.5, 0.0))
				heat_max = maxf(heat_max, float(p.flight.heat))
				if not shot_burn and p.flight.burn and float(p.flight.heat) > 0.6:
					shot_burn = true
					await _shot("ram_burn")
				await get_tree().process_frame
				tr += get_process_delta_time()
			await _wait(0.15)
			await _shot("ram_hit")
			_act("sprint", false)
			_act("move_forward", false)
			print("[tutor-test] 撞穿建筑：进度 %d / 2，房子 %d → %d 格，最高热度 %.2f，蓝 %.0f / %.0f（%.1fs）" % [int(lv.get("_n")), cells0,
					int(house.get("left")) if house != null and is_instance_valid(house) else -1, heat_max, p.mp, p.mp_max(), tr])
			cam.pitch = CameraRig.PITCH_DEFAULT
			await _wait(0.4)
			if p.st == Player.St.FLY:
				await _tap("fly", 0.12)
			await _until(func() -> bool: return p.st == Player.St.GROUND and p.is_on_floor(), 6.0)
		"dash":
			for i in 2:
				_act("move_left", true)
				await _tap("sprint", 0.1)
				await _wait(0.6)
				_act("move_left", false)
		"combo":
			var d: Node3D = lv.get("dummy")
			# 走到木桩跟前（3 米内）再打
			var tw := 0.0
			while tw < 6.0 and Vector2(p.global_position.x - d.global_position.x, p.global_position.z - d.global_position.z).length() > 3.0:
				var dd := d.global_position - p.global_position
				cam.yaw = atan2(-dd.x, -dd.z)
				_act("move_forward", true)
				await get_tree().process_frame
				tw += get_process_delta_time()
			_act("move_forward", false)
			cam.yaw = atan2(-(d.global_position - p.global_position).x, -(d.global_position - p.global_position).z)
			for i in 14:
				await _tap("attack", 0.06)
				await _wait(0.22)
		"smash":
			await _air_up(p)
			await _tap("attack", 1.3)
			await _wait(0.4)
		"guard":
			# 护体只在空战里有：先腾空、等手上的招收完
			await _air_up(p)
			await _until(func() -> bool: return p.air.state == p.air.A.IDLE, 3.0)
			print("[tutor-test] 护体前 st=%d air=%d" % [p.st, p.air.state])
			_act("guard", true)
			await _wait(1.8)
			_act("guard", false)
		"skills":
			await _air_up(p)
			for a: String in ["air_shot", "skill_next", "summon", "ult"]:
				await _air_up(p)
				await _tap(a, 0.1)
				await _wait(1.6)
		"weapon":
			await _tap("weapon_2")
		"sword":
			# 2026-12-08 用户：剑招重看时名字成了拳的 —— 换回拳、点目标条重看：卡上还得是剑招名；点继续练习换回剑
			await _tap("weapon_1")
			await _wait(0.4)
			lv.call("_on_goal_tap")
			await _wait(0.6)
			var txt := _card_text(lv)
			var want := str(preload("res://scripts/hero_defs.gd").skill("canghong", 0).get("name", "?"))
			_ok("剑招重看：拿着拳也显示剑招名", txt.contains(want) and not txt.contains("热视线"), "want=%s" % want)
			await _press_card(lv, "resume")
			await _wait(0.3)
			_ok("继续练习换回剑", p.weapon == "sword", p.weapon)
			for a: String in ["air_shot", "summon"]:
				await _air_up(p)
				await _tap(a, 0.1)
				await _wait(1.4)
		"awaken":
			await _air_up(p)
			await _tap("gather", 0.1)
			await _wait(2.5)
		"finisher":
			await _air_up(p)
			if p.air.awake_t <= 0.0:
				await _tap("gather", 0.1)
				await _wait(2.5)
			await _tap("ult", 0.1)
			await _wait(1.0)
		"fj_weapon":
			await _tap("weapon_3")
		"fj_cast":
			for i in 14:
				await _tap("attack", 0.06)
				await _wait(0.4)
		"eat":
			await _air_up(p)
			await _tap("fruit", 0.1)
			await _wait(2.5)
		"inh_skill":
			for a: String in ["air_shot", "skill_next", "summon", "air_shot", "skill_next"]:
				if int(lv.get("_n")) >= 2:
					break
				await _air_up(p)
				if p.fruit != null and not bool(p.fruit.get("active")):
					await _tap("fruit", 0.1)
					await _wait(1.5)
				await _tap(a, 0.1)
				await _wait(2.0)


## 让光遁朝 to 飞（和 player._fly_pitch 反着算：镜头俯仰 → 飞行俯仰）
static func aim_fly(cam: CameraRig, from: Vector3, to: Vector3) -> void:
	var d := to - from
	cam.yaw = atan2(-d.x, -d.z)
	var u := clampf(atan2(d.y, Vector2(d.x, d.z).length()) / (PI * 0.47), -1.0, 1.0)
	var lim := (CameraRig.PITCH_MAX - CameraRig.PITCH_DEFAULT) if u > 0.0 else (CameraRig.PITCH_DEFAULT - CameraRig.PITCH_MIN)
	cam.pitch = CameraRig.PITCH_DEFAULT + u * lim


## 主城引导（--hub-guide 才跑，放在最后：会飞进木兰）：学完回主城 → 引导出现（光环 + 星球标注 / 边上箭头）→ 起飞穿环 → 进木兰 → 记成引完
func _hub_guide() -> void:
	var Profile := preload("res://scripts/raid_profile.gd")
	var Store := preload("res://scripts/tutor/tutor_store.gd")
	await _until(func() -> bool: return main.get("level") == null and not bool(main.get("_switching")), 20.0)
	var tu: Variant = Profile.data().get("tutor")
	if tu is Dictionary:
		(tu as Dictionary)["guide"] = 1      # 测试存档以前可能已经引完过
	var th: Node = main.get("tutor_hub")
	var ok := await _until(func() -> bool: return th.get("guide") != null and is_instance_valid(th.get("guide")) and (th.get("guide").get("pts") as Array).size() > 0, 10.0)
	_ok("主城引导出现（光环排好）", ok)
	if not ok:
		return
	var g: Node3D = th.get("guide")
	await _wait(1.0)
	var sky: Control = (g.get("ui") as Node).get("_sky")
	var marks: Array = (g.get("ui") as Node).get("_sky_marks")
	_ok("星球标注 / 箭头画着", sky.visible and marks.size() == 1, str(marks.map(func(m: Dictionary) -> String: return "边上箭头" if bool(m.get("off", false)) else "圈住星球")))
	await _shot("hub_guide")
	# 转个身：星球出了画面 → 边上箭头
	var cam: CameraRig = main.get("cam")
	var y0 := cam.yaw
	cam.yaw = y0 + PI
	await _wait(0.5)
	marks = (g.get("ui") as Node).get("_sky_marks")
	_ok("背对星球时屏幕边上有箭头", marks.size() == 1 and bool((marks[0] as Dictionary).get("off", false)))
	await _shot("hub_guide_back")
	cam.yaw = y0
	await _wait(0.3)
	# 照引导飞：起飞 → 一路对准下一个光环
	var p: Player = main.get("player")
	await _tap("fly", 0.5)
	await _wait(1.0)
	var pts: Array = g.get("pts")
	_act("move_forward", true)
	var t := 0.0
	var shot_mid := false
	while t < 60.0 and main.get("level") == null and is_instance_valid(g):
		var i := int(g.get("ring_i"))
		aim_fly(cam, p.center(), pts[mini(i, pts.size() - 1)] + (Vector3.ZERO if i < pts.size() else (pts[-1] as Vector3) - (pts[-2] as Vector3)))
		if i >= 3 and not shot_mid:
			shot_mid = true
			await _shot("hub_guide_fly")
		await get_tree().process_frame
		t += get_process_delta_time()
	_act("move_forward", false)
	print("[tutor-test] 主城引导：穿了 %d / %d 个环，用时 %.1fs" % [int(g.get("ring_i")) if is_instance_valid(g) else -1, pts.size(), t])
	var inn := await _until(func() -> bool: return main.get("level") != null and String(main.get("_level_id")) == "city", 40.0)      # 2026-12-10 第一颗星换成涩谷
	_ok("照引导飞进了涩谷", inn)
	var done := await _until(func() -> bool: return Store.state("guide") == 2 and not is_instance_valid(g), 10.0)
	_ok("进了涩谷引导收掉、存档记引完", done, "guide=%d" % Store.state("guide"))
