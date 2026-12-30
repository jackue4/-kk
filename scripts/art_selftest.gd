extends Node
## 美术交付的界面图标换上以后的走查（2026-12-09，清单 _tasks/art_requests/）：`-- --art-test [--touch]`。
## 主城（玩家牌段位签 / 攻键武器图）→ 等级 / 备战 / 商店三页 → 试剑台空战：拳 / 剑 / 觉醒版 / 四枚示范传承的技能键 → 切换盘 → 载入页。
## 每一处截图 _shots/preview/art_*.jpg；手机档（--touch）另查：技能四键、御 / 闪 / 飞 / 攻 / 换都用上了图（look 里的 img 不空）。
## 故意不写 class_name。

const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const VKMeta := preload("res://scripts/vivid/vk_meta.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const TC := preload("res://scripts/touch_controls.gd")

var m: Node
var arg := ""
var player: Player
var fails := 0
var passes := 0


func _ready() -> void:
	_run.call_deferred()


func say(s: String) -> void:
	print("[art] ", s)


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	say(("PASS " if ok else "FAIL ") + what)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "art_" + tag)


func _run() -> void:
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	await wait(2.0)
	var t0 := Time.get_ticks_msec()
	while get_tree().paused and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	await wait(1.0)
	var tc: Node = m.get("touch")
	if OS.get_cmdline_user_args().has("--art-veil"):
		await _veil()
		get_tree().quit(0)
		return
	# 0. 图都在、都能载入
	var miss: Array = []
	for i in 8:
		if VKMeta.realm_tex(i) == null:
			miss.append("realm_%d" % (i + 1))
	for nm: String in VKIcons.ART:
		if VKIcons.art(nm) == null:
			miss.append(nm)
	for p: String in ["attack", "dash", "skill1", "skill2", "skill3", "skill4", "swap", "w_fist", "w_sword", "w_magic", "w_fruit", "awaken", "car"]:
		if not ResourceLoader.exists("res://assets/ui/touch/%s.png" % p):
			miss.append(p)
	check(miss.is_empty(), "美术图都载入得到（缺 %s）" % str(miss))
	# 1. 主城
	await wait(6.0)      # 开机过场 / 主城入场演出走完
	await shot("1_hub")
	if tc != null:
		_check_imgs(tc, ["attack", "dash"], "主城：攻 / 闪 用图")
	# 2. 三页
	var hud: Node = m.get("hud")
	for key: String in ["rank", "prep", "shop"]:
		hud.call("_open_abode", key)
		await wait(2.2)
		await shot("2_" + key)
		var ui: Variant = m.get("level_ui")
		var ab: Variant = ui.get("_abode") if is_instance_valid(ui) else null
		if is_instance_valid(ab) and (ab as Object).has_method("close"):
			ab.call("close")
		await wait(0.8)
	# 3. 试剑台空战：技能键
	await m.call("_goto_test_hall")
	await wait(1.5)
	t0 = Time.get_ticks_msec()
	while get_tree().paused and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	if tc != null:
		tc.set("compact", false)
	for w: String in ["fist", "sword"]:
		player.set_weapon(w, true, true)
		await wait(0.3)
		player.enter_air_combat()
		await wait(1.0)
		await shot("3_air_" + w)
		if tc != null:
			_check_imgs(tc, ["shot", "art", "summon"], "空战 %s：技能键是数字" % w, "touch/skill")
		player.air.awake_t = 8.0
		await wait(0.5)
		await shot("3_air_%s_aw" % w)
		if tc != null:
			_check_imgs(tc, ["shot", "art", "summon"], "空战 %s 觉醒：技能键还是数字" % w, "touch/skill")
		player.air.awake_t = 0.0
		await wait(0.3)
	# 4. 四枚示范传承
	player.set_weapon("fist", true, true)
	var fr: Node = player.fruit
	for id: String in ["hualong", "jingang_fozhang", "leishen_zeus", "rongyan_bengquan"]:
		if fr == null:
			break
		InhStore.grant(id, 10, 4, true)
		fr.call("refresh", id)
		fr.call("equipped_id", true)
		await wait(0.3)
		player.enter_air_combat()
		await wait(0.5)
		fr.set("cd_t", 0.0)
		fr.set("weak_t", 0.0)      # 上一枚结束后的虚弱期
		var ate := bool(fr.call("eat"))
		await wait(3.6)      # 吃下去有一段题字演出（化龙 / 雷神宙斯的大字），等它放完再拍键
		await shot("4_inh_" + id)
		if tc != null and ate:
			_check_imgs(tc, ["shot", "art"], "传承 %s：技能键还是数字" % id, "touch/skill")
		elif not ate:
			say("  %s 没吃下（%s）" % [id, str(fr.call("lv_block"))])
		if bool(fr.get("active")):
			fr.call("end", "reset")
		await wait(0.6)
	# 5. 切换盘（长按切换键）
	if tc != null:
		player.set_weapon("fist", true, true)
		await wait(0.3)
		var b: Dictionary = tc.call("_wpn_btn")
		if not b.is_empty() and bool(tc.call("_btn_on", b)):
			var c: Vector2 = tc.call("_btn_pos", b)
			_touch(c, true)
			await wait(0.5)
			await shot("5_wheel")
			_touch(c, false)
			await wait(0.3)
	await _veil()
	say("总计 失败 %d 项（通过 %d 项）" % [fails, passes])
	get_tree().quit(0 if fails == 0 else 1)


## 载入页（带 Logo）
func _veil() -> void:
	var lv := LoadVeil.make(m.get("hud"), "木兰草原", "载入中")
	await wait(1.0)
	await shot("6_veil")
	lv.call("finish")
	await wait(0.8)


## 这几颗键（露着的）用上了图（look 里 img 不空；want 不空时图的路径要含它）
func _check_imgs(tc: Node, ids: Array, what: String, want := "") -> void:
	var got: Array = []
	var ok := true
	var seen := 0
	var btns: Array = TC.BUTTONS
	for i in btns.size():
		var id := str((btns[i] as Dictionary)["id"])
		if not ids.has(id):
			continue
		var lk: Dictionary = tc.call("_btn_look", i)
		if not bool(lk.get("v", false)):
			continue
		seen += 1
		var img := str(lk.get("img", ""))
		got.append("%s=%s(%s)" % [id, img.get_file(), str(lk.get("txt", ""))])
		if img == "" or (want != "" and not img.contains(want)):
			ok = false
	check(ok and seen > 0, "%s：%s" % [what, ", ".join(got)])


func _touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 7
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)
