extends SceneTree
## 切换盘实景自检（2026-12-28，scripts/vivid/pick_wheel.gd + switch_opts.gd）：进涩谷，用合成的触点 / 键鼠事件走真实输入那条路。
## 手机：python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1701x900 --rendering-method gl_compatibility -s res://_tasks/vivid/pick_live.gd -- --max-lv --touch --tag=m
## 电脑：同上去掉 --touch 和 --rendering-method（分辨率 1600x900），--tag=pc
## 日志 `[pk]`，末行 `[pk] RESULT 失败 N 项`；图 _shots/preview/pk_<tag>_*.jpg

const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")

var m: Node
var host: Node      # 手机 = touch_controls，电脑 = PickPc
var w: Node2D
var p: Player
var tag := "m"
var touch_mode := false
var fails := 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		touch_mode = touch_mode or a == "--touch"
	m = (load("res://scripts/city_boss/boss_test.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(m)
	_run.call_deferred()


func say(s: String) -> void:
	print("[pk] ", s)


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	say(("PASS " if ok else "FAIL ") + what)


func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _run() -> void:
	await process_frame
	current_scene = m
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await wait(0.5)
		host = m.get("touch") if touch_mode else m.get_node_or_null("PickPc")
		if host != null and host.get("player") != null and m.get("level") != null and not paused:
			break
	if host == null:
		say("RESULT 失败：没有切换盘")
		quit(1)
		return
	p = host.get("player")
	w = host.get("wheel")
	while Time.get_ticks_msec() - t0 < 200000 and (is_instance_valid(m.get("_map_loading")) or bool(m.get("_switching"))):
		await wait(0.5)
	await wait(4.0)
	say("进场用了 %d 秒" % int((Time.get_ticks_msec() - t0) / 1000.0))
	InhStore.grant("leishen_zeus", 5, 0, false)
	InhStore.grant("tayun_bu", 5, 0, false)
	InhStore.grant("lihuo_hulu", 5, 0, false)
	InhStore.grant("hualong", 10, 4, true)
	await fresh()
	if touch_mode:
		await _touch_run()
	else:
		await _pc_run()
	say("RESULT 失败 %d 项" % fails)
	quit(0 if fails == 0 else 1)


## 回到：拳、空战、没冷却、满灵力、传承能吃
func fresh() -> void:
	WxSk.force(-1)
	for i: int in [0, 2]:
		if p.kit.has_method("_w_close"):
			p.kit.call("_w_close", i)
	if bool(p.fruit.get("active")):
		p.fruit.call("end", "reset")
		await wait(0.5)
	p.fruit.call("reset")
	p.fruit.set("cd_t", 0.0)
	p.air.awaken = 0.0
	p.set_weapon("fist", true, true)
	p.fruit.call("refresh", "hualong")
	p.fruit.call("equipped_id", true)
	if p.st != Player.St.AIR:
		p.enter_air_combat()
	await wait(0.4)
	ready_skills()


func ready_skills() -> void:
	for i in 4:
		(p.kit.get("cds") as Array)[i] = 0.0
		(p.kit.get("cds_aw") as Array)[i] = 0.0
	p.mp = p.mp_max()


func ids_ok() -> Array:
	return w.call("usable")


func order() -> Array:
	return (w.get("_opts") as Array).map(func(o: Dictionary) -> String: return str(o["id"]))


## 另算一遍 +N：能用的 − 焦点 − 焦点旁边一圈里能用的
func more_expect() -> int:
	var n := 0
	var cells: Dictionary = w.get("_cell")
	for id: String in ids_ok():
		var hex: float = (cells[id] as Vector2).distance_to(cells[w.get("focus")]) / 94.0
		if hex > 1.01:
			n += 1
	return n


## 能用的全排在不能用的前面
func ordered() -> bool:
	var bad := false
	for id: String in order():
		if not bool(w.call("is_ok", id)):
			bad = true
		elif bad:
			return false
	return true


## 盘上只许有武器和传承
func no_skills() -> bool:
	return not order().any(func(x: String) -> bool: return x.begins_with("skill"))


# ---------- 手机 ----------

func _touch_run() -> void:
	var key: Vector2 = host.call("_btn_pos", host.call("_wpn_btn"))
	var o: Vector2
	# 0. 四颗技能键：不开盘先各点一次
	await skill_buttons(false)
	await skill_buttons(false, "sword")
	# 1. 长按展开；没滑就松手，盘留着
	await fresh()
	touch(key, true)
	await wait(0.5)
	o = w.position
	check(bool(w.get("live")), "长按切换键展开切换盘")
	check(ids_ok() == ["fist", "sword", "fajue", "fruit"] and str(w.get("focus")) == "fist", "能用的只有三把武器和本命传承，拳在正中：%s" % str(order()))
	check(no_skills() and ordered(), "盘上没有战斗技能，能用的都排在前面")
	check(int(w.get("more")) == 0, "四项全在一圈里：没有 +N")
	touch(key, false)
	await wait(0.3)
	check(bool(w.get("live")) and p.weapon == "fist", "没滑就松手：盘留着、没换东西")
	check(clear_of_skills(), "盘和四颗技能键不重叠，技能键没有变淡")
	await shot("1_open")
	await perf()
	# 2. 滑：焦点跟着换，+N 跟着变
	touch(o, true)
	await slide(o, o + Vector2(-70, 0), 8, false)
	check(str(w.get("focus")) == "sword", "往左滑一格：焦点换成右边的剑（%s）" % str(w.get("focus")))
	touch(o + Vector2(-70, 0), false)
	await wait(0.4)
	check(int(w.get("more")) == 1 and more_expect() == 1, "剑在正中时法诀在圈外：+%d" % int(w.get("more")))
	check(p.weapon == "fist", "在盘上滑完松手只是看，不换")
	await shot("2_browse")
	await swipe_to("fajue")
	check(str(w.get("focus")) == "fajue", "滑动够得到 +N 里的法诀")
	# 3. 开着时传承进冷却 / 转好，+N 跟着变
	await swipe_to("sword")
	p.fruit.set("cd_t", 30.0)
	await wait(0.4)
	check(ids_ok() == ["sword", "fist", "fajue"] or ids_ok() == ["fist", "sword", "fajue"], "传承进冷却：能用的剩 %s" % str(ids_ok()))
	check(ordered() and int(w.get("more")) == more_expect(), "传承退到能用的后面，+%d 对得上" % int(w.get("more")))
	await shot("3_cooldown")
	await tap_dead("fruit")
	await tap_dead("inh:leishen_zeus")
	await shot("4_deny")
	# 乱滑 80 下
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	var off := 0
	touch(o, true)
	for i in 80:
		drag(o + Vector2(rng.randf_range(-150, 150), rng.randf_range(-150, 150)))
		await process_frame
		bad += 0 if bool(w.call("is_ok", w.get("focus"))) else 1
		off += 0 if int(w.get("more")) == more_expect() else 1
	touch(o, false)
	await wait(0.4)
	check(bad == 0 and off == 0, "乱滑 80 下：焦点落在不能用的上 %d 次，+N 对不上 %d 次" % [bad, off])
	p.fruit.set("cd_t", 0.0)
	await wait(0.4)
	check(ids_ok().size() == 4 and int(w.get("more")) == more_expect(), "传承转好：回到 4 项，+%d" % int(w.get("more")))
	# 按着滑的途中焦点那一项突然不能用
	await swipe_to("fruit")
	touch(o, true)
	drag(o + Vector2(16, 0))
	await wait(0.05)
	p.fruit.set("cd_t", 30.0)
	await wait(0.25)
	check(str(w.get("focus")) != "fruit" and bool(w.call("is_ok", w.get("focus"))), "滑到一半传承进冷却：焦点让给 %s" % str(w.get("focus")))
	touch(o + Vector2(16, 0), false)
	await wait(0.3)
	p.fruit.set("cd_t", 0.0)
	# 战斗技能冷却 / 锁着，盘不受影响
	(p.kit.get("cds") as Array)[1] = 30.0
	WxSk.force(6)
	await wait(0.4)
	check(ids_ok().size() == 4 and no_skills() and int(w.get("more")) == more_expect(), "战斗技能冷却 / 锁着：盘上的项和 +N 都不变")
	WxSk.force(-1)
	# 法诀等级没到
	Unl._force_lv = 14
	await wait(0.4)
	check(not ids_ok().has("fajue") and ids_ok().has("sword") and ordered() and int(w.get("more")) == more_expect(), "等级不够法诀：能用的剩 %s，+%d" % [str(ids_ok()), int(w.get("more"))])
	await tap_dead("fajue")
	Unl._force_lv = 9999
	touch(Vector2(700, 300), true)
	touch(Vector2(700, 300), false)
	await wait(0.2)
	check(not bool(w.get("live")), "点盘外收起")
	# 4. 盘开着时点四颗技能键：照样放出来
	await skill_buttons(true)
	# 5. 一口气滑完松手就换
	await fresh()
	await hold_pick(key, "fajue")
	check(p.weapon == "fajue" and not bool(w.get("live")), "按住滑到法诀松手 = 换成法诀（%s）" % p.weapon)
	touch(key, true)
	await wait(0.5)
	touch(key, false)
	await wait(0.2)
	var at: Vector2 = o + (w.call("offset_of", "sword") as Vector2)
	touch(at, true)
	await wait(0.05)
	touch(at, false)
	await wait(0.4)
	check(p.weapon == "sword" and not bool(w.get("live")), "点剑直接换剑（%s）" % p.weapon)
	# 6. 选传承 = 变身；变身中不出盘
	await fresh()
	await wait(1.0)
	await hold_pick(key, "fruit")
	await wait(0.8)
	check(bool(p.fruit.get("active")), "滑到传承松手 = 变身")
	await wait(3.0)
	touch(key, true)
	await wait(0.5)
	check(not bool(w.get("live")), "变身中不出盘（和原来一样）")
	touch(key, false)
	# 7. 点一下照旧 = 下一把
	await fresh()
	touch(key, true)
	await wait(0.08)
	touch(key, false)
	await wait(0.3)
	check(p.weapon == "sword", "点一下切换键 = 下一把（%s）" % p.weapon)
	# 8. 觉醒中兵器锁着
	await fresh()
	p.air.awake_t = 8.0
	await wait(0.3)
	touch(key, true)
	await wait(0.5)
	touch(key, false)
	await wait(0.2)
	check(ids_ok() == ["fruit"], "觉醒中兵器不能换，能用的只剩 %s" % str(ids_ok()))
	await shot("5_awake")
	p.air.awake_t = 0.0
	host.call("_wheel_close")
	await _many()


## 能用的多到一圈放不下（现在的规矩最多 4 项，这里喂 12 项假的）：+N = 12 − 1 − 6，靠滑都够得到
func _many() -> void:
	var fake: Array = []
	var ids: Array = Defs.ids()
	for i in 12:
		fake.append({"id": "t%d" % i, "name": Defs.name_of(str(ids[i])), "img": "res://assets/inherit/icons/%s.png" % ids[i], "ok": true, "rank": 0, "why": "",
				"lock": "", "cd": 0.0, "num": "", "cur": i == 0, "tier": Defs.tier_of(str(ids[i])), "ord": i})
	w.call("open", func() -> Array: return fake.duplicate(true), w.position)
	await wait(0.5)
	check(int(w.get("more")) == 5, "（假数据）12 项能用：+%d" % int(w.get("more")))
	await shot("6_many")
	var miss := 0
	for i in 12:
		await swipe_to("t%d" % i)
		if str(w.get("focus")) != "t%d" % i or int(w.get("more")) != more_expect():
			miss += 1
	check(miss == 0, "（假数据）12 项都滑得到、+N 都对得上（错 %d）" % miss)
	(fake[11] as Dictionary)["ok"] = false
	await swipe_to("t0")
	check(int(w.get("more")) == 4, "（假数据）少一项能用：+%d" % int(w.get("more")))
	w.call("close")


func tap_dead(id: String) -> void:
	await reveal(id)
	var at: Vector2 = w.position + (w.call("offset_of", id) as Vector2)
	var f := str(w.get("focus"))
	touch(at, true)
	await wait(0.06)
	touch(at, false)
	await wait(0.12)
	check(bool(w.get("live")) and p.weapon == "fist" and not bool(p.fruit.get("active")) and str(w.get("focus")) == f and str(w.get("_note")) != "",
			"点 %s 不生效，提示「%s」" % [id, str(w.get("_note"))])


## 盘（连名字）和技能键的触控圈不重叠，技能键没变淡
func clear_of_skills() -> bool:
	var ok := true
	for i in (host.get("BUTTONS") as Array).size():
		var b: Dictionary = (host.get("BUTTONS") as Array)[i]
		if str(b["id"]) in ["shot", "art", "summon", "ult"]:
			var c: Vector2 = host.call("_btn_pos", b)
			ok = ok and c.distance_to(w.position) > 218.0 + float(host.call("_btn_r", b)) * 1.15
			ok = ok and ((host.get("_views") as Array)[i] as CanvasItem).modulate.a > 0.99
	return ok


## 四颗技能键各点一次，进冷却 = 放出来了
func skill_buttons(with_wheel: bool, weapon := "fist") -> void:
	var names := ["shot", "art", "summon", "ult"]
	for n in 4:
		await fresh()
		p.set_weapon(weapon, true, true)
		await wait(0.6)
		ready_skills()
		if with_wheel:
			var key: Vector2 = host.call("_btn_pos", host.call("_wpn_btn"))
			touch(key, true)
			await wait(0.45)
			touch(key, false)
			await wait(0.1)
		var was := bool(w.get("live"))
		var at := Vector2.ZERO
		for b: Dictionary in host.get("BUTTONS"):
			if str(b["id"]) == names[n]:
				at = host.call("_btn_pos", b)
		touch(at, true)
		await wait(0.15)
		touch(at, false)
		var cd := await cd_seen(n)
		check(cd > 0.0 and was == with_wheel and not bool(w.get("live")), "%s%s 技能 %d 的按键照常放出来（冷却 / 持续 %.1f 秒）" % ["盘开着点：" if with_wheel else "", weapon, n + 1, cd])
		await wait(1.6)


## 放出来了吗：2 秒内见到冷却，或者这一招正开着（按住才放的招，冷却要等整段放完才转）
func cd_seen(n: int) -> float:
	for i in 20:
		var cd := float((p.kit.get("cds") as Array)[n])
		if p.kit.has_method("skill_charges"):
			cd = maxf(cd, float((p.kit.call("skill_charges", n) as Vector2i).x))
		if cd > 0.0:
			return cd
		await wait(0.1)
	return 0.0


func hold_pick(key: Vector2, id: String) -> void:
	touch(key, true)
	await wait(0.45)
	var v: Vector2 = -(w.call("offset_of", id) as Vector2) / 1.35
	await slide(key, key + v, 10, false)
	touch(key + v, false)
	await wait(0.4)


## 在盘上一段一段滑到 id
func swipe_to(id: String) -> void:
	var o: Vector2 = w.position
	for i in 8:
		if str(w.get("focus")) == id:
			break
		var v: Vector2 = (-(w.call("offset_of", id) as Vector2) / 1.35).limit_length(110.0)
		touch(o, true)
		await slide(o, o + v, 8, false)
		await wait(0.05)
		touch(o + v, false)
		await wait(0.4)


## 让 id 尽量靠近盘心（停在离它最近的能用的那一项上）
func reveal(id: String) -> void:
	var best := ""
	var bd := INF
	for u: String in ids_ok():
		var d: float = (w.call("offset_of", u) as Vector2).distance_to(w.call("offset_of", id))
		if d < bd:
			bd = d
			best = u
	await swipe_to(best)


func slide(a: Vector2, b: Vector2, n: int, _up: bool) -> void:
	for i in n:
		drag(a.lerp(b, float(i + 1) / float(n)))
		await process_frame
	await process_frame


func touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 7
	e.position = root.get_final_transform() * pos
	e.pressed = down
	Input.parse_input_event(e)


func drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 7
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)


# ---------- 电脑 ----------

func _pc_run() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await wait(0.2)
	key(KEY_TAB, true)
	await wait(0.08)
	key(KEY_TAB, false)
	await wait(0.3)
	check(p.weapon == "sword", "点一下 Tab = 下一把（%s）" % p.weapon)
	key(KEY_1, true)
	key(KEY_1, false)
	await wait(0.3)
	check(p.weapon == "fist", "数字键 1 照旧（%s）" % p.weapon)
	await tab_open()
	var o: Vector2 = w.position
	check(bool(w.get("live")) and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "按住 Tab 展开、放出鼠标")
	check(ids_ok() == ["fist", "sword", "fajue", "fruit"] and no_skills() and int(w.get("more")) == 0, "只有武器和传承 %s，+%d" % [str(order()), int(w.get("more"))])
	await shot("1_open")
	mouse_btn(o, true)
	var v: Vector2 = -(w.call("offset_of", "sword") as Vector2) / 1.35
	for i in 8:
		mouse_move(o + v * float(i + 1) / 8.0, v / 8.0)
		await process_frame
	mouse_btn(o + v, false)
	await wait(0.3)
	check(str(w.get("focus")) == "sword" and int(w.get("more")) == 1, "按住左键拖到剑（%s），+%d" % [str(w.get("focus")), int(w.get("more"))])
	check(p.weapon == "fist" and (p.st != Player.St.AIR or p.air.state != p.air.A.ATTACK), "没松 Tab 还没换，拖的时候没打出攻击")
	await shot("2_drag")
	key(KEY_TAB, false)
	await wait(0.4)
	check(p.weapon == "sword" and not bool(w.get("live")), "松开 Tab 换成剑（%s）" % p.weapon)
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "收盘后鼠标收回去")
	await tab_open()
	var zoom0 := float((m.get("cam") as Node).get("zoom"))
	wheel_btn(o, MOUSE_BUTTON_WHEEL_DOWN)
	await wait(0.3)
	var f := str(w.get("focus"))
	check(f != "sword" and bool(w.call("is_ok", f)) and is_equal_approx(zoom0, float((m.get("cam") as Node).get("zoom"))), "滚轮挑到 %s，镜头远近没动" % f)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await wait(0.2)
	key(KEY_TAB, false)
	await wait(0.3)
	check(p.weapon == "sword" and not bool(w.get("live")), "Esc 取消：还是剑，松 Tab 也不换（%s）" % p.weapon)
	await fresh()
	p.fruit.set("cd_t", 30.0)
	await tab_open()
	check(ids_ok().size() == 3 and ordered(), "传承冷却中：能用 %s" % str(ids_ok()))
	var at: Vector2 = o + (w.call("offset_of", "fruit") as Vector2)
	mouse_btn(at, true)
	mouse_btn(at, false)
	await wait(0.15)
	check(bool(w.get("live")) and str(w.get("_note")) != "" and not bool(p.fruit.get("active")), "点冷却中的传承不生效，提示「%s」" % str(w.get("_note")))
	await shot("3_deny")
	at = o + (w.call("offset_of", "fajue") as Vector2)
	mouse_btn(at, true)
	mouse_btn(at, false)
	await wait(0.3)
	key(KEY_TAB, false)
	await wait(0.3)
	check(p.weapon == "fajue" and not bool(w.get("live")), "点法诀直接换，再松 Tab 不会又换一次（%s）" % p.weapon)
	# 四个技能的键盘键
	var keys: Array = [KEY_E, KEY_Z, KEY_Q, KEY_R]
	for n in 4:
		await fresh()
		await wait(0.6)
		key(keys[n], true)
		await wait(0.15)
		key(keys[n], false)
		var cd := await cd_seen(n)
		check(cd > 0.0, "技能 %d 的键盘键 %s 照常（冷却 / 持续 %.1f 秒）" % [n + 1, OS.get_keycode_string(keys[n]), cd])
		await wait(1.6)


## 按住 Tab 到盘展开。隐藏窗口会被系统抢走焦点（失焦收盘是对的），碰上就重按
func tab_open() -> void:
	for i in 5:
		key(KEY_TAB, true)
		await wait(0.5)
		if bool(w.get("live")):
			return
		say("失焦，重按 Tab")
		key(KEY_TAB, false)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await wait(0.3)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func mouse_btn(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)


func wheel_btn(pos: Vector2, b: MouseButton) -> void:
	for d: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = d
		e.position = root.get_final_transform() * pos
		Input.parse_input_event(e)


func mouse_move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * pos
	e.relative = root.get_final_transform().basis_xform(rel)
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)


# ---------- 其他 ----------

## 盘自己的开销：每次重画的脚本时间、多出来的绘制调用（同一处来回开关取中位数）
func perf() -> void:
	var us: Array = []
	for i in 40:
		var t := Time.get_ticks_usec()
		w.call("refresh")
		us.append(Time.get_ticks_usec() - t)
	us.sort()
	var on: Array = []
	var off: Array = []
	for i in 40:
		w.visible = i % 2 == 0
		await process_frame
		await process_frame
		(on if w.visible else off).append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	w.visible = true
	on.sort()
	off.sort()
	say("开销：问一遍可选项 %d 微秒（中位）；绘制调用 开 %d / 关 %d（中位）" % [us[20], on[10], off[10]])


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/pk_%s_%s.jpg" % [tag, n]), 0.92)
	say("图 pk_%s_%s" % [tag, n])
