extends SceneTree
## 手机触屏按键实景（2026-12-22 按钮精简）：进涩谷，把 平时 / 冷却 / 技能四发光 / 长按切换 / 滑到果实 / 变身中 / 开车 各拍一张，顺手查：
##   防御键和跳键平时不露、七颗键图标都在、键和键不重叠、切换盘上能吃果实（盘的细项见 pick_live.gd）、变身中切换键写秒数、开车时刹车 / 下车还在。
## 跑法：python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1701x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/touch_live.gd -- --max-lv --touch [--tag=名]
## 开车那一套单独跑：加 --drive --play --city-no-raid（图 8、9）
## 日志 `[tl]`，末行 `[tl] RESULT 失败 N 项`；图 _shots/preview/tl_<名>_*.jpg

const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const SEVEN := ["attack", "dash", "shot", "art", "summon", "ult", "weapon"]

var m: Node
var tc: Node
var p: Player
var tag := "pc"
var fails := 0
var drive_only := false      # --drive：只看开车那一套（要配 --play --city-no-raid，进图就坐在车里）


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		elif a == "--drive":
			drive_only = true
	m = (load("res://_tasks/vehicle/vh_test.tscn" if drive_only else "res://scripts/city_boss/boss_test.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(m)
	_run.call_deferred()


func say(s: String) -> void:
	print("[tl] ", s)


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
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		tc = m.get("touch")
		if tc != null and tc.get("player") != null and m.get("level") != null and not paused:
			break
	if tc == null:
		say("RESULT 失败：没有触屏层")
		quit(1)
		return
	p = tc.get("player")
	if drive_only:
		await _drive()
		return
	await wait(12.0)      # 载入页收掉
	say("进图用了 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	p.set_weapon("fist", true, true)
	InhStore.grant("hualong", 10, 4, true)
	p.fruit.call("refresh", "hualong")
	p.fruit.call("equipped_id", true)
	p.fruit.set("cd_t", 0.0)
	await wait(0.6)
	_layout("地面")
	await shot("1_ground")
	p.enter_air_combat()
	await wait(0.8)
	_layout("空战")
	await shot("2_air")
	# 冷却：放一下技能一、二
	p.kit.call("press", 0)
	await wait(0.4)
	p.kit.call("release", 0)
	await wait(1.6)
	p.kit.call("press", 1)
	await wait(0.4)
	p.kit.call("release", 1)
	await wait(1.4)
	var cds: Array = []
	for id: String in ["shot", "art"]:
		var lk := look(id)
		cds.append("%s cd %.2f 秒数「%s」" % [id, float(lk.get("cd", 0.0)), str(lk.get("num", ""))])
	say("冷却：" + str(cds))
	await shot("3_cd")
	# 长按切换：切换盘
	var wb := btn("weapon")
	var c: Vector2 = tc.call("_btn_pos", wb)
	if p.st != Player.St.AIR:
		p.enter_air_combat()
		await wait(0.5)
	touch(c, true)
	await wait(0.5)
	check(bool((tc.get("_wpn") as Dictionary).get("open", false)), "长按切换键出切换盘")
	var wh: Node2D = tc.get("wheel")
	check((wh.call("usable") as Array).slice(0, 4) == ["fist", "sword", "fajue", "fruit"], "盘上先排三把武器和传承 %s" % str(wh.call("usable")))
	check(not bool(tc.call("_btn_on", btn("car"))), "切换盘展开时载具键让开")
	await shot("4_wheel")
	var fp: Vector2 = c - (wh.call("offset_of", "fruit") as Vector2) / 1.35
	drag(fp)
	await wait(0.2)
	check(str(wh.get("focus")) == "fruit", "滑到传承，停在正中")
	await shot("5_wheel_fruit")
	touch(fp, false)
	await wait(0.4)
	check(bool(p.fruit.get("active")), "松手吃下传承（%s）" % str(p.fruit.call("lv_block")))
	await wait(3.4)
	var wl := look("weapon")
	check(str(wl.get("img", "")).ends_with("w_fruit.png") and int(str(wl.get("num", "0"))) > 0, "变身中切换键 = 闪电 + 剩余秒数「%s」" % str(wl.get("num", "")))
	check(str(look("shot").get("img", "")).ends_with("skill1.png"), "变身后技能一还是数字 1")
	touch(c, true)
	await wait(0.5)
	check((tc.get("_wpn") as Dictionary).is_empty(), "变身中按切换键不出切换盘")
	touch(c, false)
	await wait(0.2)
	await shot("6_fruit_on")
	p.fruit.call("end", "reset")
	await wait(1.0)
	# 点一下 = 下一把
	p.set_weapon("fist", true, true)
	await wait(0.4)
	touch(c, true)
	await wait(0.08)
	touch(c, false)
	await wait(0.4)
	check(p.weapon == "sword", "点一下切到剑（%s）" % p.weapon)
	check(str(look("attack").get("img", "")).ends_with("attack.png"), "换成剑以后攻击图标不变")
	# 觉醒槽满
	p.air.awaken = 100.0
	await wait(0.6)
	check(bool(tc.call("_btn_on", btn("awk"))), "觉醒槽满：觉醒键浮出来")
	_layout("觉醒槽满")
	await shot("7_awaken")
	p.air.awaken = 0.0
	say("RESULT 失败 %d 项" % fails)
	quit(0 if fails == 0 else 1)


## 开车：刹车 / 下车两颗借 技能一 / 切换键 的位置，点下车能下来；下来以后身边有载具键、那两颗收掉
func _drive() -> void:
	var dr: Node = null
	var td := Time.get_ticks_msec()
	while Time.get_ticks_msec() - td < 60000:
		await wait(0.5)
		dr = tc.get("drive")
		if dr != null and is_instance_valid(dr) and bool(dr.get("driving")):
			break
	check(dr != null and is_instance_valid(dr) and bool(dr.get("driving")), "坐进车里")
	await wait(8.0)
	check(bool(tc.call("_btn_on", btn("guard"))) and bool(tc.call("_btn_on", btn("move"))), "开车：刹车、下车两颗在")
	_layout("开车")
	await shot("8_drive")
	await tap(tc.call("_btn_pos", btn("move")))
	await wait(2.5)
	check(not bool(dr.get("driving")), "点下车键下来了")
	check(bool(tc.call("_btn_on", btn("car"))), "地面上有载具键")
	_layout("下车后")
	await shot("9_out")
	say("RESULT 失败 %d 项" % fails)
	quit(0 if fails == 0 else 1)


func btn(id: String) -> Dictionary:
	for b: Dictionary in tc.get("BUTTONS"):
		if str(b["id"]) == id:
			return b
	return {}


func look(id: String) -> Dictionary:
	var bs: Array = tc.get("BUTTONS")
	for i in bs.size():
		if str((bs[i] as Dictionary)["id"]) == id:
			return tc.call("_btn_look", i)
	return {}


## 露着的键：两两不重叠、不出屏；不开车时防御键、跳键不许露；七颗都有图
func _layout(what: String) -> void:
	var on: Array = []
	for b: Dictionary in tc.get("BUTTONS"):
		if bool(tc.call("_btn_on", b)):
			on.append(b)
	var bad: Array = []
	var vs: Vector2 = tc.call("_size")
	for i in on.size():
		var a: Dictionary = on[i]
		var pa: Vector2 = tc.call("_btn_pos", a)
		var ra := float(tc.call("_btn_r", a))
		if pa.x + ra > vs.x or pa.y + ra > vs.y or pa.y - ra < 0.0:
			bad.append("%s 出屏" % str(a["id"]))
		for j in range(i + 1, on.size()):
			var d := pa.distance_to(tc.call("_btn_pos", on[j]))
			if d < (ra + float(tc.call("_btn_r", on[j]))) * 1.075:
				bad.append("%s 压 %s" % [str(a["id"]), str((on[j] as Dictionary)["id"])])
	var ids: Array = on.map(func(b: Dictionary) -> String: return str(b["id"]))
	check(bad.is_empty(), "%s：露着 %s，重叠 / 出屏 %s" % [what, str(ids), str(bad)])
	if what == "开车":
		return
	check(not ids.has("guard") and not ids.has("move"), "%s：没有防御键和跳键" % what)
	var miss: Array = []
	for id: String in SEVEN:
		if not ids.has(id):
			miss.append(id + " 没露")
		elif str(look(id).get("img", "")) == "" and str(look(id).get("txt", "")).length() > 1:
			miss.append(id + " 没图")
	check(miss.is_empty(), "%s：七颗都在 %s" % [what, str(miss)])


func ev(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 7
	e.position = root.get_final_transform() * pos
	e.pressed = down
	Input.parse_input_event(e)


func touch(pos: Vector2, down: bool) -> void:
	ev(pos, down)


func tap(pos: Vector2) -> void:
	ev(pos, true)
	await wait(0.1)
	ev(pos, false)


func drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 7
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)


func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/tl_%s_%s.jpg" % [tag, n]), 0.92)
	say("图 tl_%s_%s" % [tag, n])
