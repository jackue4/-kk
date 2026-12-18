extends Node
## 法诀走查 / 连拍：`-- --fj-show [--fj-only=标签,标签…] [--fj-realm=N] [--fj-air] [--fj-fast] [--touch]`。
## main.gd 正常开机后把这个脚本挂上来（m = main）。流程：去试剑台 → 面前摆木人桩 → 按 CASES 一条条换诀链、按「诀」放出去、连拍；
## 存 _shots/preview/fj_<标签>_<nn>.jpg（一条放完再存盘：存盘慢，放中间会把特效的补间跳过去），
## 打印每条打掉各木桩多少个招式单位、花了多少灵力、放了几发 / 哑了几发。脚本报错看 stderr。
## 拼总览图：python -I _tasks/fajue/sheet.py <标签>。故意不写 class_name。

const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const Warm := preload("res://scripts/warmup.gd")

## [标签, 诀链, 按几下, 摆法（row 横排 / line 纵排 / near 贴身一圈）, 拍多久]
const CASES := [
	["sword", ["sword"], 3, "row", 0.9],
	["ice", ["ice"], 2, "row", 1.1],
	["shatter", ["ice", "ice", "ice", "sword"], 4, "row", 2.6],
	["tri", ["tri", "sword"], 2, "row", 1.0],
	["tri9", ["tri", "tri", "seek", "sword"], 1, "row", 1.5],
	["seek", ["seek", "ice"], 2, "row", 1.5],
	["pierce", ["pierce", "sword"], 2, "line", 1.1],
	["boomer", ["boomer", "sword"], 1, "row", 2.0],
	["boomer_ice", ["tri", "boomer", "ice"], 1, "row", 2.2],
	["giant", ["giant", "sword"], 1, "row", 1.4],
	["giant_ice", ["giant", "ice"], 1, "row", 1.7],
	["swift", ["swift", "sword"], 2, "line", 0.8],
	["orbit", ["orbit", "tri", "sword"], 1, "near", 2.2],
	["sky", ["sky", "ice"], 1, "row", 1.6],
	["sky_tri", ["sky", "tri", "sword"], 1, "row", 1.8],
	["linger", ["linger", "sword"], 1, "row", 3.8],
	["linger_ice", ["linger", "ice"], 1, "row", 3.8],
	["burst", ["burst", "ice"], 1, "row", 1.3],
	["burst_sword", ["burst", "sword"], 1, "row", 1.1],
	["twin", ["twin", "sword", "ice"], 1, "row", 1.3],
	["focus", ["focus", "sword", "sword"], 3, "row", 1.2],
	["tianfa", ["twin", "sky", "giant", "sword", "sky", "burst", "ice"], 1, "row", 2.4],
	["bingyu", ["sky", "linger", "ice"], 1, "row", 3.0],
	["skyboom", ["sky", "boomer", "sword"], 1, "row", 2.6],
	["fizzle", ["giant", "giant", "sword"], 1, "row", 0.8],
	# 神通（标签 a_ 开头）
	["a_wanjian", ["tri", "tri", "seek", "sword"], 1, "row", 2.2],
	["a_tianjian", ["sky", "giant", "sword"], 1, "row", 1.8],
	["a_jianlun", ["boomer", "giant", "sword"], 1, "row", 3.0],
	["a_zhoutian", ["orbit", "tri", "sword"], 1, "near", 7.4],
	["a_bingyu", ["sky", "linger", "ice"], 1, "row", 2.6],
	["a_shenzhen", ["tri", "swift", "ice"], 1, "line", 1.3],
	["a_jiuxiao", ["sky", "tri", "tri", "ice"], 1, "row", 2.8],
	["a_hebi", ["twin", "sword", "ice"], 1, "row", 1.8],
	# 同一条修饰叠两层（s_ 开头）
	["s_tri", ["tri", "tri", "ice"], 1, "row", 1.6],
	["s_seek", ["seek", "seek", "ice"], 1, "row", 1.6],
	["s_pierce", ["pierce", "pierce", "sword"], 1, "line", 1.4],
	["s_boomer", ["boomer", "boomer", "sword"], 1, "row", 3.6],
	["s_giant", ["giant", "giant", "sword"], 1, "row", 2.2],
	["s_swift", ["swift", "swift", "sword"], 2, "line", 1.0],
	["s_orbit", ["orbit", "orbit", "sword"], 1, "near", 2.8],
	["s_sky", ["sky", "sky", "ice"], 1, "row", 1.8],
	["s_linger", ["linger", "linger", "sword"], 1, "row", 6.8],
	["s_burst", ["burst", "burst", "ice"], 1, "row", 1.6],
	["s_twin", ["twin", "twin", "sword", "ice", "sword"], 1, "row", 1.6],
	["s_focus", ["focus", "focus", "sword"], 2, "row", 1.4],
	# 两条不同的修饰搭在一起（p_ 开头）
	["p_focus", ["focus", "ice"], 2, "row", 1.6],
	["p_sky_orbit", ["sky", "orbit", "sword"], 1, "row", 2.6],
	["p_boom_linger", ["boomer", "linger", "sword"], 1, "row", 4.2],
	["p_pierce_burst", ["pierce", "burst", "ice"], 1, "line", 1.8],
	["p_sky_seek", ["sky", "seek", "ice"], 1, "row", 1.8],
	["p_orbit_boom", ["orbit", "boomer", "sword"], 1, "near", 3.6],
	["p_giant_pierce", ["giant", "pierce", "sword"], 1, "line", 2.2],
	["p_swift_seek", ["swift", "seek", "sword"], 2, "row", 1.2],
	["p_sky_pierce", ["sky", "pierce", "sword"], 1, "row", 1.8],
	["p_orbit_linger", ["orbit", "linger", "ice"], 1, "near", 5.0],
	["p_tri_boom", ["tri", "boomer", "sword"], 1, "row", 2.8],
	["p_giant_burst", ["giant", "burst", "ice"], 1, "row", 2.2],
	["p_swift_boom", ["swift", "boomer", "sword"], 1, "row", 1.8],
	["p_tri_linger", ["tri", "linger", "sword"], 1, "row", 4.4],
	["p_focus_giant", ["focus", "giant", "ice"], 1, "row", 2.0],
	# 第二批九条修饰（n_ 开头）
	["n_temper", ["temper", "sword"], 1, "row", 1.2],
	["n_dense", ["dense", "sword"], 1, "row", 1.2],
	["n_extend", ["extend", "linger", "sword"], 1, "row", 6.0],
	["n_bounce", ["bounce", "sword"], 1, "row", 1.6],
	["n_drift", ["drift", "sword"], 1, "row", 4.4],
	["n_thread", ["tri", "thread", "sword"], 1, "row", 1.8],
	["n_thread2", ["thread", "sword", "thread", "ice"], 2, "row", 2.0],
	["n_thunder", ["thunder", "ice"], 1, "row", 1.8],
	["n_rime", ["rime", "sword"], 4, "row", 3.4],
	["n_c_bounce", ["tri", "bounce", "rime", "sword"], 1, "row", 2.2],
	["n_c_drift", ["drift", "thunder", "giant", "ice"], 1, "row", 5.4],
	["n_c_thread", ["thread", "tri", "seek", "sword"], 1, "row", 2.0],
	["n_c_dense", ["dense", "swift", "pierce", "sword"], 1, "line", 1.2],
	["n_c_sky", ["sky", "thunder", "tri", "ice"], 1, "row", 2.4],
	# 元素（e_ 开头）
	["e_venom", ["tri", "venom", "sword"], 2, "row", 4.6],
	["e_flame", ["giant", "flame", "sword"], 1, "row", 3.6],
	["e_thunder", ["thunder", "sword"], 1, "row", 1.6],
	["e_shock", ["thunder", "tri", "ice", "sword", "sword"], 3, "row", 3.0],
	["e_mix", ["venom", "sword", "flame", "ice", "thunder", "sword"], 3, "row", 4.4],
]

var m: Node
var arg := ""
var player: Player
var dummies: Array = []
var _snaps: Array = []
var _only: Array = []
var _air := false
var _fast := false
var _fwd := Vector3.FORWARD
var _side := Vector3.RIGHT
var _home := Vector3.ZERO
var _bad := 0


func _ready() -> void:
	get_tree().process_frame.connect(_on_frame)
	# 不用 gui_disable_input：它会让整个视口不收输入，连自己发的动作也进不来；真鼠标 / 真键盘在 _input 里吞掉
	_run.call_deferred()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
	elif e is InputEventKey:
		get_viewport().set_input_as_handled()      # 隐藏窗口会收到真键盘：走查只认自己发的动作


func _on_frame() -> void:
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
	print("[fj] " + s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func snap(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_snaps.append([tag, get_viewport().get_texture().get_image()])


func flush() -> void:
	for s: Array in _snaps:
		var img: Image = s[1]
		img.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
		img.save_jpg("res://_shots/preview/fj_%s.jpg" % str(s[0]), 0.85)
	if not _snaps.is_empty():
		print("[shot] fj_%s … %d 张" % [str((_snaps[0] as Array)[0]), _snaps.size()])
	_snaps.clear()


func _run() -> void:
	FjStore.set_own_all(true)      # 2026-12-01 功法改成要在大世界捡之后：走查里各条修饰都要能排（不写存档）
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	var realm := 4
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fj-only="):
			_only = Array(a.get_slice("=", 1).split(","))
		elif a == "--fj-air":
			_air = true
		elif a == "--fj-fast":
			_fast = true
		elif a.begins_with("--fj-realm="):
			realm = int(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	await wait(1.5)
	if arg == "page":
		await _page_test(realm)
		return
	if bool(m.get("_warm")):
		var tw0 := Time.get_ticks_msec()
		while (not Warm.done or player.process_mode == Node.PROCESS_MODE_DISABLED) and Time.get_ticks_msec() - tw0 < 240000:
			await get_tree().process_frame
		await wait(1.0)
	await m.call("_goto_test_hall")
	await wait(1.0)
	var host: Node3D = m.get("_hall_root")
	player.set_realm(realm, false)
	await wait(0.3)
	_fwd = player.cam.flat_forward()
	_side = _fwd.cross(Vector3.UP).normalized()
	player.global_position += _fwd * 9.0      # 离开出生点那块白圆台
	_home = player.global_position
	for k in 3:
		var d := EnemyDummy.new()
		d.kind = 1 if _air else 0
		d.max_hp = 1000000.0
		d.hp = d.max_hp
		host.add_child(d)
		dummies.append(d)
	_layout("row")
	await wait(0.6)
	if player.get("fajue") == null:
		say("FAIL 主角身上没有法诀节点")
		get_tree().quit(1)
		return
	if player.has_method("set_weapon"):
		player.call("set_weapon", "fajue", true, true)      # 2026-12-03 法诀成了武器：拿着法诀 L 键 / 「攻」才放诀
	say("境界 %d，基数 %.0f，诀位 %d，灵力池 %.0f" % [player.realm_idx, player.hero_base(), FjDefs.slots_of(player.realm_idx), player.mp_max()])
	if arg == "bench":
		await _bench()
		return
	for c: Array in CASES:
		if not _only.is_empty() and not _only.has(str(c[0])):
			continue
		await _case(c)
	if _only.is_empty() or _only.has("net"):
		await _net_case()
	if _only.is_empty() or _only.has("valve"):
		await _valve_case()
	if _only.is_empty() or _only.has("newmods"):
		await _newmods_case()
	if _only.is_empty() or _only.has("elem"):
		await _elem_case()
	if _only.is_empty() or _only.has("xinfa"):
		await _xinfa_case()
	if _only.is_empty() or _only.has("array"):
		await _array_case()      # 要排在 body 前面：那一条最后把主角留在遁光里（诀盘收起、放不出法术）
	if _only.is_empty() or _only.has("body"):
		await _body_case()
	if _only.has("duel"):
		await _duel_case(host)
	say("完：%d 条有问题" % _bad)
	await wait(0.3)
	get_tree().quit(1 if _bad > 0 else 0)


## 元素：毒按层持续掉、火烧掉大单发的九成、感电让后面的法诀 ×1.2；挨打的字按状态上色
func _elem_case() -> void:
	var fj: Node = player.get("fajue")
	var FjChill: GDScript = load("res://scripts/fajue/fj_chill.gd")
	var FjElem: GDScript = load("res://scripts/fajue/fj_elem.gd")
	var DmgPop: GDScript = load("res://scripts/dmg_pop.gd")
	FjStore.force_xinfa([])
	# [诀链, 按几下, 中间木桩应掉多少单位, 容差, 等多久, 说明]
	var rows := [
		[["venom", "sword"], 1, 0.8 + 2.0 * 0.06 * 4.0, 0.07, 4.8, "蚀毒：一剑 + 两层毒四秒"],
		[["giant", "flame", "sword"], 1, 1.76 + 1.76 * 0.3 * 3.0, 0.1, 3.8, "离火：化巨一剑 + 三秒烧掉九成"],
		[["thunder", "sword", "sword"], 2, 0.8 + 0.8 * 0.7 + 0.8 * 1.2, 0.07, 2.0, "引雷：落雷七成 + 感电后下一剑 ×1.2"],
	]
	for r: Array in rows:
		_layout("row")
		FjChill.call("clear_all")
		FjElem.call("clear_all")
		player.global_position = _home
		FjStore.force(r[0] as Array, maxi((r[0] as Array).size(), 3))
		fj.call("reload")
		fj.set("cd", 0.0)
		player.mp = player.mp_max()
		await wait(0.4)
		var tinted0 := int(DmgPop.get("tinted_n"))
		var n := 0
		var t0 := Time.get_ticks_msec()
		while n < int(r[1]) and Time.get_ticks_msec() - t0 < 6000:
			if float(fj.get("cd")) <= 0.0:
				_fire("fajue", true)
				_fire("fajue", false)
				n += 1
			await get_tree().process_frame
			await get_tree().process_frame
		await wait(float(r[4]))
		var mid: EnemyDummy = dummies[1]
		var got := (mid.max_hp - mid.hp) / player.hero_base()
		var tinted := int(DmgPop.get("tinted_n")) - tinted0
		_check(absf(got - float(r[2])) < float(r[3]) and (tinted > 0 or DisplayServer.get_name() == "headless"),
				"%s（应 %.2f 实 %.2f，上色的字 %d 个）" % [str(r[5]), float(r[2]), got, tinted])
	# 挨打的字的颜色：按身上最近挂上的那一样
	_layout("row")
	FjElem.call("clear_all")
	var d: EnemyDummy = dummies[1]
	var ctx: RefCounted = fj.get("ctx")
	FjElem.call("add_poison", ctx, d, 2)
	var top := Proj_aim(d) + Vector3(0.0, 0.8, 0.0)
	var c1: Array = (FjElem.call("inst") as Node).call("color_at", top)
	FjElem.call("shock", d, 2.0)
	var c2: Array = (FjElem.call("inst") as Node).call("color_at", top)
	FjChill.call("force_freeze", d)
	var c3: Array = (FjElem.call("inst") as Node).call("color_at", top)
	var pal: Dictionary = FjElem.get("PAL")
	_check(c1.size() == 2 and c1[0] == pal["poison"][0] and c2[0] == pal["shock"][0] and c3[0] == pal["ice"][0],
			"飘字颜色：中毒 = 绿、再感电 = 紫（最近挂上的）、冻住 = 冰蓝（最优先）")
	FjChill.call("clear_all")
	FjElem.call("clear_all")
	FjStore.force(["tri", "sword", "ice"], 3)
	fj.call("reload")


func Proj_aim(e: Node3D) -> Vector3:
	return (load("res://scripts/spell_projectile.gd") as GDScript).call("aim_of", e)


## 第二批修饰：一条条放，木桩掉的血按规则对得上；移形把人带过去
func _newmods_case() -> void:
	var fj: Node = player.get("fajue")
	var FjChill: GDScript = load("res://scripts/fajue/fj_chill.gd")
	FjStore.force_xinfa([])
	# [诀链, 按几下, 中间木桩应掉多少单位, 两侧木桩应掉多少（-1 = 不管）, 等多久, 说明]
	var rows := [
		[["temper", "sword"], 1, 0.8 * 1.4, 0.0, 1.4, "淬锋 +40%"],
		[["dense", "sword"], 1, 0.8 * 1.6, 0.0, 1.4, "凝芒 +60%"],
		[["bounce", "sword"], 1, 0.8, -1.0, 2.0, "折光：先中中间这个"],
		[["drift", "sword"], 1, 0.8 * 0.5 * 5.0, 0.0, 5.0, "滞空：黏住磨五下，每下五成"],
		[["thunder", "ice"], 1, 1.3 + 1.3 * 0.7, 0.0, 2.0, "引雷：命中 + 落点一道雷七成"],
		[["rime", "sword"], 4, 0.8 * 3.0 + 1.6, 0.0, 2.6, "凝霜：三剑冻住、第四剑碎冰"],
	]
	for r: Array in rows:
		_layout("row")
		FjChill.call("clear_all")
		(load("res://scripts/fajue/fj_elem.gd") as GDScript).call("clear_all")      # 上一条引雷留下的感电会串到下一条
		player.global_position = _home
		FjStore.force(r[0] as Array, maxi((r[0] as Array).size(), 3))
		fj.call("reload")
		fj.set("cd", 0.0)
		player.mp = player.mp_max()
		await wait(0.4)
		var n := 0
		var t0 := Time.get_ticks_msec()
		while n < int(r[1]) and Time.get_ticks_msec() - t0 < 8000:
			if float(fj.get("cd")) <= 0.0:
				_fire("fajue", true)
				_fire("fajue", false)
				n += 1
			await get_tree().process_frame
			await get_tree().process_frame
		await wait(float(r[4]))
		var mid: EnemyDummy = dummies[1]
		var got := (mid.max_hp - mid.hp) / player.hero_base()
		var side_got := ((dummies[0] as EnemyDummy).max_hp - (dummies[0] as EnemyDummy).hp + (dummies[2] as EnemyDummy).max_hp - (dummies[2] as EnemyDummy).hp) / player.hero_base()
		var ok := absf(got - float(r[2])) < 0.07
		if float(r[3]) >= 0.0:
			ok = ok and absf(side_got - float(r[3])) < 0.07
		_check(ok, "%s（中间应 %.2f 实 %.2f，两侧合计 %.2f）" % [str(r[5]), float(r[2]), got, side_got])
		if str((r[0] as Array)[0]) == "bounce":
			_check(absf(side_got - (0.64 + 0.512)) < 0.07, "折光：再折两次，每折减两成（两侧合计应 1.15 实 %.2f）" % side_got)
	# 牵丝：三道之间的丝扫到人
	_layout("row")
	FjChill.call("clear_all")
	player.global_position = _home
	FjStore.force(["tri", "thread", "sword"], 3)
	fj.call("reload")
	fj.set("cd", 0.0)
	await wait(0.4)
	_fire("fajue", true)
	_fire("fajue", false)
	await wait(0.25)
	var links := 0
	for nd: Node in Vfx.root.get_children():
		if nd.get_script() != null and str((nd.get_script() as Script).resource_path).ends_with("fj_link.gd"):
			links += 1
	_check(links == 2, "牵丝：一化三之间牵出两根丝（%d 根）" % links)
	await wait(2.0)
	# 移形：人被带到目标跟前
	_layout("row")
	player.global_position = _home
	player.velocity = Vector3.ZERO
	FjStore.force(["blink", "sword"], 3)
	fj.call("reload")
	fj.set("cd", 0.0)
	await wait(0.4)
	var d0 := player.global_position.distance_to((dummies[1] as EnemyDummy).global_position)
	_fire("fajue", true)
	_fire("fajue", false)
	await wait(1.4)
	var d1 := player.global_position.distance_to((dummies[1] as EnemyDummy).global_position)
	_check(d0 > 8.0 and d1 < 3.2, "移形：人从 %.1f 米外闪到目标跟前（%.1f 米）" % [d0, d1])
	player.global_position = _home
	player.velocity = Vector3.ZERO
	FjStore.force(["tri", "sword", "ice"], 3)
	fj.call("reload")


## 灵力池装不下的出手单元：编链时摘掉、诀位标出来，诀链照常往下放（原来会永远卡在这一发上）
func _valve_case() -> void:
	var fj: Node = player.get("fajue")
	_layout("row")
	player.global_position = _home
	FjStore.force_xinfa([])
	FjStore.force(["tri", "tri", "giant", "giant", "giant", "ice", "sword"], 7)
	fj.call("reload")
	var comp: Dictionary = fj.get("comp")
	var cap := player.mp_max()
	_check((comp["units"] as Array).size() == 1 and (comp["over"] as Dictionary).size() == 6,
			"灵力装不下的单元被摘掉（上限 %.0f，那一发要 %.0f）：剩 %d 个单元、标出 %d 个诀位" % [cap,
			float(((comp["over_info"] as Array)[0] as Dictionary)["mp"]) if not (comp["over_info"] as Array).is_empty() else 0.0,
			(comp["units"] as Array).size(), (comp["over"] as Dictionary).size()])
	fj.set("cd", 0.0)
	player.mp = cap
	var c0 := int(fj.get("casts"))
	await wait(0.4)
	var n := 0
	var t0 := Time.get_ticks_msec()
	while n < 2 and Time.get_ticks_msec() - t0 < 5000:
		if float(fj.get("cd")) <= 0.0:
			_fire("fajue", true)
			_fire("fajue", false)
			n += 1
		await get_tree().process_frame
		await get_tree().process_frame
	await wait(1.2)
	var d: EnemyDummy = dummies[1]
	_check(int(fj.get("casts")) - c0 == 2 and absf((d.max_hp - d.hp) / player.hero_base() - 1.6) < 0.06,
			"后面的飞剑照常放得出来（放 %d 发，木桩 %.2f 单位）" % [int(fj.get("casts")) - c0, (d.max_hp - d.hp) / player.hero_base()])
	# 全都装不下：按键不出手、不报错
	FjStore.force(["tri", "tri", "giant", "giant", "giant", "ice"], 7)
	fj.call("reload")
	_check(not bool(fj.call("has_units")), "整条诀链都装不下 = 当作没有可放的")
	FjStore.force(["tri", "sword", "ice"], 3)
	fj.call("reload")


## 心法：一条条装上，放同一条诀链，看木桩掉的血对不对得上规则
func _xinfa_case() -> void:
	var fj: Node = player.get("fajue")
	var rules: RefCounted = fj.get("rules")
	_check(str(((rules.call("compile", ["tri", "tri", "seek", "sword"]) as Dictionary)["arts"] as Array)) == '["wanjian"]', "配方对上 = 神通（万剑归宗）")
	# 万剑归宗的一化三可以多叠：两个 15 柄 / 三个 24 / 四个 33（满扇），再多不添剑、只加一点伤害；每柄伤害不变
	var wj_n: Array = []
	var wj_ok := true
	for n3: int in [2, 3, 4, 5]:
		var ch: Array = []
		for i in n3:
			ch.append("tri")
		ch.append_array(["seek", "sword"])
		var cp: Dictionary = rules.call("compile", ch)
		var g0: Dictionary = (((cp["units"] as Array)[0] as Dictionary)["groups"] as Array)[0]
		wj_n.append(int(g0["count"]))
		if str(cp["arts"] as Array) != '["wanjian"]' or absf(float(g0["dmg"]) - (0.3 if n3 <= 4 else 0.375)) > 0.001:
			wj_ok = false
	_check(wj_ok and str(wj_n) == "[15, 24, 33, 33]", "万剑归宗：一化三叠 2 / 3 / 4 / 5 个 → %s 柄" % str(wj_n))
	_check(((rules.call("compile", ["tri", "tri", "seek", "pierce", "sword"]) as Dictionary)["arts"] as Array).is_empty(), "多一条修饰就不算")
	_check(str(((rules.call("compile", ["twin", "ice", "sword"]) as Dictionary)["arts"] as Array)) == '["hebi"]', "双发 + 冰 + 剑 = 剑冰合璧")
	# [心法, 诀链, 按几下, 每下之间等多久, 中间木桩应该掉多少单位, 说明]
	var rows := [
		[[], ["sword", "sword", "sword"], 3, 0.0, 2.4, "不装心法：三剑 0.8 × 3"],
		[["chain"], ["sword", "sword", "sword"], 3, 0.0, 0.8 * (1.0 + 1.12 + 1.24), "连环：一轮里逐发 +12%"],
		[["third"], ["sword", "sword", "sword"], 3, 0.0, 0.8 * 4.0, "三才剑意：第三剑翻倍"],
		[["echo"], ["sword", "sword"], 2, 0.0, 0.8 * 2.6, "回响：最后一发再来六成"],
		[["pure"], ["swift", "pierce", "focus", "sword"], 1, 0.0, 0.8 * 1.15 * 0.8 * 1.3, "返璞：三条不重样 +30%"],
		[["charge"], ["sword"], 1, 2.3, 0.8 * 2.5, "蓄势：歇两息 ×2.5"],
		[["frost"], ["ice", "ice", "ice", "ice"], 4, 0.0, 1.3 * 3.0 + 1.3 * 1.4, "冰魄：冻住后那一发 +40%"],
		[["cold"], ["ice", "ice", "sword"], 3, 0.0, 1.3 * 2.0 + 1.6, "寒髓：两发即冻，第三剑碎冰"],
		[["charge", "surge"], ["temper", "sword"], 1, 2.3, 0.8 * (1.0 + 0.4 + 1.5 + 0.25), "加法区：淬锋 + 蓄势 + 灵涌 相加（不是相乘）"],
	]
	var FjChill: GDScript = load("res://scripts/fajue/fj_chill.gd")
	for r: Array in rows:
		_layout("row")
		FjChill.call("clear_all")
		player.global_position = _home
		FjStore.force_xinfa(r[0] as Array)
		FjStore.force(r[1] as Array, maxi((r[1] as Array).size(), 3))
		fj.call("reload")
		fj.set("cd", 0.0)
		player.mp = player.mp_max()
		await wait(float(r[3]) + 0.4)
		var n := 0
		var t0 := Time.get_ticks_msec()
		while n < int(r[2]) and Time.get_ticks_msec() - t0 < 6000:
			if float(fj.get("cd")) <= 0.0:
				_fire("fajue", true)
				_fire("fajue", false)
				n += 1
			await get_tree().process_frame
			await get_tree().process_frame
		await wait(1.5)
		var d: EnemyDummy = dummies[1]
		var got := (d.max_hp - d.hp) / player.hero_base()
		_check(absf(got - float(r[4])) < 0.06, "%s（应 %.2f，实 %.2f）" % [str(r[5]), float(r[4]), got])
	FjStore.force_xinfa([])
	fj.call("reload")


## 放法术不能动主角的身体：朝身后的目标放完，手（手里的兵器挂在它下面）还在原来的地方；遁光时诀盘收起、放不出来
func _body_case() -> void:
	var fj: Node = player.get("fajue")
	player.global_position = _home
	player.velocity = Vector3.ZERO
	# 木桩全摆到身后
	for k in dummies.size():
		var d: EnemyDummy = dummies[k]
		var p := _home - _fwd * 7.0 + _side * (float(k - 1) * 3.0)
		d.position = p
		d.set("home", p)
	FjStore.force(["sword"], 3)
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	await wait(0.6)
	var rig: Variant = player.melee.rig
	var hand0: Vector3 = rig.hand_pos() - player.global_position
	for i in 3:
		fj.set("cd", 0.0)
		_fire("fajue", true)
		_fire("fajue", false)
		await wait(0.35)
	await wait(0.6)
	var hand1: Vector3 = rig.hand_pos() - player.global_position
	_check(hand1.distance_to(hand0) < 0.25, "朝身后放三道：手（和手里的兵器）没被带走（挪了 %.2f 米）" % hand1.distance_to(hand0))
	var hero: Variant = rig.get("hero")
	if hero != null:
		var a: Node3D = hero.get("arm_r")
		_check((a.scale - Vector3.ONE).length() < 0.001, "手臂缩放没被动过 %s" % str(a.scale))
	# 遁光：真的起飞（遁光赶路），诀盘收起、放不出来
	var casts0 := int(fj.get("casts"))
	var wheel: Node3D = fj.get("wheel")
	player.toggle_flight()
	var t0 := Time.get_ticks_msec()
	while not bool(fj.call("stowed")) and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	# 起飞那几帧很长（头一回现编遁光的特效）：按帧等它收完，别按时间掐
	var n := 0
	while is_instance_valid(wheel) and float(wheel.get("_show")) > 0.05 and n < 240:
		await get_tree().process_frame
		n += 1
	var stowed := bool(fj.call("stowed"))
	var shown := float(wheel.get("_show")) if is_instance_valid(wheel) else 0.0
	fj.set("cd", 0.0)
	_fire("fajue", true)
	_fire("fajue", false)
	await wait(0.2)
	_check(stowed and shown < 0.05 and int(fj.get("casts")) == casts0 and not bool(fj.call("usable")),
			"遁光时诀盘收起、放不出来（状态 %d，遁光 %s，%d 帧收完，显示 %.2f）" % [int(player.st), str(player.dun_active), n, shown])
	await snap("body_dun")
	flush()


## 别人放的法术在本机的回放（只画不结算）：编码 → 解码对得上、放出来不掉木桩的血、放完节点清干净
func _net_case() -> void:
	var FjCast: GDScript = load("res://scripts/fajue/fj_cast.gd")
	_layout("row")
	player.global_position = _home
	await wait(0.3)
	var ok := true
	for pr: Array in FjDefs.PRESETS:
		var comp := FjDefs.compile(pr[1] as Array)
		for u: Dictionary in (comp["units"] as Array):
			for g: Dictionary in (u["groups"] as Array):
				var back := FjDefs.decode(FjDefs.encode(g))
				for key: String in ["spell", "count", "seek", "pierce", "boomer", "giant", "swift", "orbit", "sky", "linger", "burst"]:
					if str(back[key]) != str(g[key]):
						ok = false
						say("  编码对不上：%s 的 %s %s → %s" % [str(pr[0]), key, str(g[key]), str(back[key])])
	_check(ok, "法术编码 → 解码一致（八条诀谱）")
	var hp0 := 0.0
	for d: EnemyDummy in dummies:
		hp0 += d.hp
	var n0 := Vfx.root.get_child_count()
	var from := _home + Vector3(0.0, 1.6, 0.0) + _side * 3.0
	var k := 0
	for chain: Array in [["tri", "sword"], ["seek", "ice"], ["giant", "sword"], ["boomer", "sword"], ["linger", "ice"], ["burst", "sword"]]:
		var g: Dictionary = ((FjDefs.compile(chain)["units"] as Array)[0] as Dictionary)["groups"][0]
		FjCast.call("remote_fx", 160, from, _fwd, float(FjDefs.encode(g)), Color.WHITE)
		await wait(0.25)
		await snap("net_%02d" % k)
		k += 1
	var g2: Dictionary = ((FjDefs.compile(["sky", "tri", "ice"])["units"] as Array)[0] as Dictionary)["groups"][0]
	FjCast.call("remote_fx", 161, from, (dummies[1] as EnemyDummy).global_position, float(FjDefs.encode(g2)), Color.WHITE)
	await wait(1.2)
	await snap("net_%02d" % k)
	var hp1 := 0.0
	for d: EnemyDummy in dummies:
		hp1 += d.hp
	_check(is_equal_approx(hp0, hp1), "远端回放不结算伤害")
	await wait(5.5)
	_check(Vfx.root.get_child_count() <= n0 + 3, "回放的节点都收干净了（%d → %d）" % [n0, Vfx.root.get_child_count()])
	flush()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	say(("PASS " if ok else "FAIL ") + what)


func _layout(kind: String) -> void:
	var y := 2.2 if _air else 0.0
	for k in dummies.size():
		var d: EnemyDummy = dummies[k]
		var p := _home
		match kind:
			"line":
				p += _fwd * (8.0 + 4.5 * float(k)) + _side * 0.4 * float(k - 1)
			"near":
				var a := TAU * float(k) / 3.0 + 0.5
				p += (_fwd * cos(a) + _side * sin(a)) * 2.6
			_:
				p += _fwd * (10.0 + (1.5 if k != 1 else 0.0)) + _side * (float(k - 1) * 3.6)
		p.y = _home.y + y
		d.position = p
		d.set("home", p)
		d.hp = d.max_hp
		d.alive = true
		d.set("_kv", Vector3.ZERO)
		d.set("_koff", Vector3.ZERO)


func _dealt() -> String:
	var out: Array = []
	for d: EnemyDummy in dummies:
		out.append("%.2f" % ((d.max_hp - d.hp) / player.hero_base()))
	return " / ".join(out)


func _case(c: Array) -> void:
	var tag := str(c[0])
	var chain: Array = c[1]
	var presses := int(c[2])
	var dur := float(c[4])
	_layout(str(c[3]))
	(load("res://scripts/fajue/fj_chill.gd") as GDScript).call("clear_all")
	(load("res://scripts/fajue/fj_elem.gd") as GDScript).call("clear_all")
	player.global_position = _home
	player.velocity = Vector3.ZERO
	var fj: Node = player.get("fajue")
	FjStore.force(chain, maxi(chain.size(), 3))
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max() if tag != "fizzle" else 2.0
	var mp0 := player.mp
	var casts0 := int(fj.get("casts"))
	var fz0 := int(fj.get("fizzles"))
	await wait(0.5)
	var comp: Dictionary = fj.get("comp")
	var t0 := Time.get_ticks_msec()
	var shot := 0
	var step := 0.1 if _fast else 0.07
	var done := 0
	var next_press := 0.0
	var elapsed := 0.0
	while elapsed < dur:
		if done < presses and elapsed >= next_press and float(fj.get("cd")) <= 0.0:
			_fire("fajue", true)
			_fire("fajue", false)
			done += 1
			next_press = elapsed + 0.05
		await snap("%s_%02d" % [tag, shot])
		shot += 1
		await wait(step)
		elapsed = float(Time.get_ticks_msec() - t0) * 0.001
	var casts := int(fj.get("casts")) - casts0
	var fz := int(fj.get("fizzles")) - fz0
	var line := "%-12s 诀链 %s｜单元 %d｜放 %d 哑 %d｜灵力 %.1f（一轮 %.1f）｜木桩 %s 单位" % [
			tag, "+".join(chain), (comp["units"] as Array).size(), casts, fz, mp0 - player.mp, float(comp["mp"]), _dealt()]
	var ok := true
	if tag == "fizzle":
		ok = casts == 0 and fz >= 1
	else:
		ok = casts >= 1
	if not ok:
		_bad += 1
		say("  诊断：动作在表里 %s｜有单元 %s｜能放 %s｜cd %.2f｜灵力 %.1f / 要 %.1f｜暂停 %s" % [
				str(InputMap.has_action("fajue")), str(fj.call("has_units")), str(fj.call("_can")), float(fj.get("cd")),
				player.mp, float(fj.call("next_mp")), str(get_tree().paused)])
	say(("PASS " if ok else "FAIL ") + line)
	flush()
	await wait(0.6 if dur < 3.0 else 0.2)


# ------------------------------------------------------------------ 伞形剑阵（--fj-only=array）

## 万剑归宗的亮相：飞剑不是一下子全摆好，而是一对接一对出来、在身后拼成一把伞（都在人身后、不扎地、左右对称），拼齐了再一对对放出去
func _array_case() -> void:
	var fj: Node = player.get("fajue")
	var proj_gd: GDScript = load("res://scripts/fajue/fj_proj.gd")
	var rig_gd: GDScript = load("res://scripts/fajue/fj_array.gd")
	var blade_k := float(rig_gd.get_script_constant_map().get("BLADE_K", 1.0))
	# 化巨画出来的个头有上限（用户：「玩家组合巨的时候，尽量控制一个上限」）；规则里的体型照旧，不到 1 的不动
	var v1 := float(proj_gd.call("vis_scale", 2.4))
	var v3 := float(proj_gd.call("vis_scale", 4.0))
	_check(absf(float(proj_gd.call("vis_scale", 1.0)) - 1.0) < 0.001 and absf(float(proj_gd.call("vis_scale", 0.6)) - 0.6) < 0.001
			and v1 > 1.5 and v1 < 2.4 and absf(v3 - 2.4) < 0.001, "化巨画出来的个头封顶（单层 %.2f 倍、叠满 %.2f 倍）" % [v1, v3])
	(load("res://scripts/fajue/fj_chill.gd") as GDScript).call("clear_all")
	_layout("row")
	player.global_position = _home
	player.velocity = Vector3.ZERO
	FjStore.force(["tri", "tri", "seek", "sword"], 4)
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	await wait(0.6)
	var hp0 := 0.0
	for d: EnemyDummy in dummies:
		hp0 += d.hp
	_fire("fajue", true)
	_fire("fajue", false)
	var rig: Node3D = null
	var total := 0
	var shown := {}          # 入阵时画面上出现过哪几种柄数
	var left := {}           # 放的时候阵上还剩过哪几种柄数
	var all_seated := false
	var geo := ""
	var t0 := Time.get_ticks_msec()
	var shot := 0
	var next_shot := 0.0
	while Time.get_ticks_msec() - t0 < 2600:
		await get_tree().process_frame
		var el := float(Time.get_ticks_msec() - t0) * 0.001
		var vis := 0
		var seated := 0
		var in_array := 0
		var swords: Array = []
		total = 0
		for c: Node in Vfx.root.get_children():
			if c.get_script() == rig_gd:
				rig = c
			if c.get_script() != proj_gd:
				continue
			total += 1
			var ph := int(c.get("_ph"))
			if ph == 1:
				in_array += 1
				swords.append(c)
			if ph >= 1 and (c.get("_body") as Node3D).visible:
				vis += 1
			if bool(c.get("_seated")):
				seated += 1
		if not all_seated:
			shown[vis] = true
		elif in_array > 0:
			left[in_array] = true
		if not all_seated and total > 0 and seated == total and in_array == total and is_instance_valid(rig):
			all_seated = true
			# 拼齐的这一帧量形状：连剑尖都在人身后、不扎地、左右两边都有、正上方那柄高过头顶
			var face: Vector3 = rig.call("facing")
			var right := face.cross(Vector3.UP).normalized()
			var c0 := player.global_position + Vector3(0.0, 0.95, 0.0)
			var fwd_max := -99.0
			var low := 99.0
			var high := -99.0
			var lat_lo := 99.0
			var lat_hi := -99.0
			var lat_sum := 0.0
			for s: Node3D in swords:
				var tip: Vector3 = s.global_position + (s.get("_dir") as Vector3) * 1.82 * blade_k
				# 前后只量剑身中点：正中那一对这会儿已经开始把剑尖拧向目标了，剑尖会探到人前面去
				fwd_max = maxf(fwd_max, (s.global_position - c0).dot(face))
				for q: Vector3 in [tip, s.global_position]:
					low = minf(low, q.y - player.global_position.y)
				high = maxf(high, tip.y - player.global_position.y)
				var lat := (s.global_position - c0).dot(right)
				lat_lo = minf(lat_lo, lat)
				lat_hi = maxf(lat_hi, lat)
				lat_sum += lat
			geo = "最靠前 %.2f 米（负 = 身后）、最低离地 %.2f、最高 %.2f、左右 %.2f ~ %.2f" % [fwd_max, low, high, lat_lo, lat_hi]
			_check(fwd_max < -0.3 and low > 0.15 and high > 3.5 and high < 5.2 and lat_lo < -1.4 and lat_hi > 1.4 and absf(lat_sum / float(swords.size())) < 0.3,
					"拼齐时是一把撑在身后的伞（%s）" % geo)
			# 阵上的剑画小一号（用户：「飞剑太大了」）：一柄约 1.65 米，寻常飞剑约 3 米
			var len_m := 2.3 * ((swords[0] as Node3D).get("_body") as Node3D).scale.x
			_check(len_m < 2.0 and len_m > 1.2, "阵上的剑和人差不多长（%.2f 米）" % len_m)
		if el >= next_shot:
			await snap("array_%02d" % shot)
			shot += 1
			next_shot = el + 0.06
	var hp1 := 0.0
	for d: EnemyDummy in dummies:
		hp1 += d.hp
	_check(total == 0 and not is_instance_valid(rig), "放完以后飞剑和剑阵都清干净了（还剩 %d）" % total)
	_check(shown.size() >= 4, "入阵是一对接一对出来的，不是一下子全摆好（见过的柄数 %s）" % str(shown.keys()))
	_check(all_seated, "十五柄都坐到了位子上" + ("" if all_seated else "（没等到拼齐）"))
	_check(left.size() >= 4, "出手也是一对对放的（阵上剩过 %s）" % str(left.keys()))
	_check(hp0 - hp1 > 1.0, "放出去打到了木桩（掉 %.1f 单位）" % ((hp0 - hp1) / player.hero_base()))
	flush()
	# 心法「回响」：再放的那一批排到外面一层（两把伞套着），放完照样清干净
	FjStore.force_xinfa(["echo"])
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	await wait(0.5)
	_fire("fajue", true)
	_fire("fajue", false)
	var layers := {}
	var most := 0
	t0 = Time.get_ticks_msec()
	shot = 0
	next_shot = 0.0
	while Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
		var el2 := float(Time.get_ticks_msec() - t0) * 0.001
		total = 0
		for c: Node in Vfx.root.get_children():
			if c.get_script() == rig_gd:
				layers[int(c.get("layer"))] = true
			elif c.get_script() == proj_gd:
				total += 1
		most = maxi(most, total)
		if el2 >= next_shot and shot < 24:
			await snap("arrayecho_%02d" % shot)
			shot += 1
			next_shot = el2 + 0.07
	_check(layers.has(0) and layers.has(1) and most == 30 and total == 0,
			"回响：里外两层伞，同时在场最多 %d 柄，放完清干净（剩 %d）" % [most, total])
	FjStore.force_xinfa([])
	fj.call("reload")
	flush()
	# 一化三叠到四个 = 33 柄，满扇（用户：「数量不够，可以再组合几个…可以形成一个完整的扇形」）：
	# 相邻两柄隔 7.8° 左右、全都坐得上位子、从出手到放完不比十五柄的更久、放完清干净
	FjStore.force(["tri", "tri", "tri", "tri", "seek", "sword"], 6)
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	await wait(0.5)
	_fire("fajue", true)
	_fire("fajue", false)
	rig = null
	most = 0
	var full := 0
	var gap_deg := 0.0
	var end_t := 0.0
	t0 = Time.get_ticks_msec()
	shot = 0
	next_shot = 0.0
	while Time.get_ticks_msec() - t0 < 2800:
		await get_tree().process_frame
		var el3 := float(Time.get_ticks_msec() - t0) * 0.001
		total = 0
		var seated3 := 0
		for c: Node in Vfx.root.get_children():
			if c.get_script() == rig_gd and rig == null:
				rig = c
				gap_deg = rad_to_deg(float(c.call("angle", 1)) - float(c.call("angle", 0)))
				end_t = float(c.call("fire_t", int(c.call("order", 0))))
			elif c.get_script() == proj_gd:
				total += 1
				if bool(c.get("_seated")) and int(c.get("_ph")) == 1:
					seated3 += 1
		most = maxi(most, total)
		full = maxi(full, seated3)
		if el3 >= next_shot and shot < 30:
			await snap("array33_%02d" % shot)
			shot += 1
			next_shot = el3 + 0.06
	_check(most == 33 and full == 33 and gap_deg > 7.0 and gap_deg < 8.6 and end_t < 1.05 and total == 0,
			"四个一化三 = 满扇：%d 柄、同时坐在阵上最多 %d 柄、相邻隔 %.1f°、%.2f 秒放完，清干净（剩 %d）" % [most, full, gap_deg, end_t, total])
	flush()


# ------------------------------------------------------------------ 法诀界面走查（--fj-show=page）

## 主城里点「法诀」入口 → 看进场 / 预演（身后视角：小人在下、木人在前、都在没被界面挡住的那一截里）→ 套诀谱各看一轮
## → 隐藏界面 / 恢复 → 点托盘、点诀位、拖动 → 神通 → 心法 → 排版查重叠（每一种选中 × 两个页签）→ 关掉后一切还原
func _page_test(realm: int) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if bool(m.get("_warm")):
		var tw0 := Time.get_ticks_msec()
		while (not Warm.done or player.process_mode == Node.PROCESS_MODE_DISABLED) and Time.get_ticks_msec() - tw0 < 240000:
			await get_tree().process_frame
	await wait(2.0)
	player.set_realm(realm, false)
	await wait(0.3)
	var hud: Node = m.get("hud")
	var cam0 := get_viewport().get_camera_3d()
	hud.call("_open_fajue")
	await wait(0.15)
	var page: Control = null
	for c: Node in (m.get("level_ui") as Node).get_children():
		if c is Control and c.get_script() != null and str((c.get_script() as Script).resource_path).ends_with("fj_page.gd"):
			page = c
	_check(page != null, "点入口开出法诀页")
	if page == null:
		get_tree().quit(1)
		return
	_check(get_tree().paused, "开页时暂停了")
	# 2026-12-03 起先盖载入页、后面再搭试诀台：拍一张载入页，等它撤了再往下
	_check(not bool(page.get("built")), "先盖着载入页（试诀台还没搭）")
	await snap("page_00_loading")
	var tb0 := Time.get_ticks_msec()
	while not bool(page.get("built")) and Time.get_ticks_msec() - tb0 < 20000:
		await get_tree().process_frame
	_check(bool(page.get("built")), "试诀台搭好、载入页撤掉（%d 毫秒）" % (Time.get_ticks_msec() - tb0))
	_check(get_viewport().get_camera_3d() != cam0, "镜头换成试诀台的")
	await wait(0.4)
	await snap("page_00_in")
	await wait(0.5)
	await snap("page_01_open")
	# 身后视角：镜头在小人身后，木人都在更远处；小人的脚踩在底栏上沿，木人和天门都在没被界面挡住的那一截里
	var stage: Node3D = page.get("stage")
	var feet_y0 := float((page.get_script() as Script).get_script_constant_map().get("FEET_Y", 494.0))
	var view := _view_of(page, stage)
	_check(bool(view["behind"]), "镜头在小人身后、木人在前方（小人离镜头 %.1f 米，最近的木人 %.1f 米）" % [float(view["doll_d"]), float(view["near_d"])])
	_check(absf(float(view["feet_y"]) - feet_y0) < 6.0, "小人的脚落在底栏上沿（设计稿 y = %.0f）" % float(view["feet_y"]))
	_check(bool(view["clear"]), "六个木人 + 天门都在两列之间、顶栏之下、底栏之上（%s）" % str(view["why"]))
	_check(str(page.call("ui_overlaps")) == "[]", "开页时界面各块互不重叠 %s" % str(page.call("ui_overlaps")))
	# 套几条诀谱，各看一轮
	var k := 0
	for pr: Array in FjDefs.PRESETS:
		if (pr[1] as Array).size() > int(page.get("n_slots")):
			continue
		page.call("_apply_preset", pr)
		var secs := 3.4 if (pr[1] as Array).has("linger") else 2.6
		var t0 := Time.get_ticks_msec()
		var f := 0
		while float(Time.get_ticks_msec() - t0) * 0.001 < secs:
			await snap("page_p%d_%02d" % [k, f])
			f += 1
			await wait(0.16 if not _fast else 0.3)
		flush()
		k += 1
	# 万剑归宗的伞形剑阵：细一点连拍一轮多（一对对入阵 → 拼齐 → 一对对放）
	for pr: Array in FjDefs.PRESETS:
		if str(pr[0]) != "万剑" or (pr[1] as Array).size() > int(page.get("n_slots")):
			continue
		page.call("_apply_preset", pr)
		var tw := Time.get_ticks_msec()
		var fw := 0
		while float(Time.get_ticks_msec() - tw) * 0.001 < 2.4:
			await snap("page_wj_%02d" % fw)
			fw += 1
			await wait(0.05)
		flush()
	# 一化三叠到四个的满扇（33 柄）也连拍一轮
	if int(page.get("n_slots")) >= 6:
		page.call("_apply_preset", ["满扇", ["tri", "tri", "tri", "tri", "seek", "sword"]])
		var tw4 := Time.get_ticks_msec()
		var fw4 := 0
		while float(Time.get_ticks_msec() - tw4) * 0.001 < 2.6:
			await snap("page_wj4_%02d" % fw4)
			fw4 += 1
			await wait(0.05)
		flush()
	# 隐藏界面：点右上角的眼睛 = 整页收起（只留它自己），台子的取景放大到整屏；再点恢复
	if (FjDefs.PRESETS[7][1] as Array).size() <= int(page.get("n_slots")):
		page.call("_apply_preset", FjDefs.PRESETS[7])
	await wait(0.3)
	await snap("page_ui_on")
	var eye: Vector2 = page.call("_eye_c")
	var chain0 := str(page.get("chain"))
	page.call("_press", eye)
	page.call("_release", eye)
	_check(bool(page.get("ui_off")), "点眼睛 = 界面收起")
	for f2 in 16:
		await wait(0.2)
		await snap("page_ui_off_%02d" % f2)
		if f2 == 4:
			var back: Control = page.get("_back")
			_check(page.self_modulate.a < 0.02 and not back.visible, "收起后整页界面都淡掉了（返回钮也收了，只留眼睛）")
			var tp0: Vector2 = page.call("_tray_c", 0)
			page.call("_press", tp0)
			page.call("_release", tp0)
			var sc0: Vector2 = page.call("_slot_c", 0)
			page.call("_press", sc0)
			page.call("_release", sc0)
			var pr0: Rect2 = page.call("_preset_rect", 0)
			page.call("_press", pr0.get_center())
			page.call("_release", pr0.get_center())
			_check(str(page.get("chain")) == chain0, "收起时点不着诀位 / 托盘 / 诀谱")
			var v2 := _view_of(page, stage)
			_check(float(v2["feet_frac"]) > 0.8 and bool(v2["behind"]), "收起后取景放大到整屏（小人的脚在屏高 %.2f 处）" % float(v2["feet_frac"]))
			_check(bool(v2["gate2_in"]), "收起后连叠两条天降的天门（9.5 米）也在画面里")
	flush()
	page.call("_press", eye)
	page.call("_release", eye)
	await wait(0.9)
	var v3 := _view_of(page, stage)
	_check(not bool(page.get("ui_off")) and page.self_modulate.a > 0.98 and (page.get("_back") as Control).visible, "再点眼睛 = 界面恢复")
	_check(absf(float(v3["feet_y"]) - feet_y0) < 6.0, "恢复后取景回到底栏上方（y = %.0f）" % float(v3["feet_y"]))
	await snap("page_ui_back")
	# 点托盘：先清空，再点三下
	var n := int(page.get("n_slots"))
	for i in n:
		page.call("_take", i)
	var chain: Array = page.get("chain")
	_check(chain.count("") == n, "点诀位取下：清空了")
	for j: int in [2, 0, 1]:      # 一化三、飞剑、玄冰锥
		var p: Vector2 = page.call("_tray_c", j)
		page.call("_press", p)
		page.call("_release", p)
	chain = page.get("chain")
	_check(str(chain[0]) == "tri" and str(chain[1]) == "sword" and str(chain[2]) == "ice", "点托盘依次落到空位：%s" % str(chain))
	# 拖：把第 0 格（一化三）拖到第 2 格 = 互换
	var a: Vector2 = page.call("_slot_c", 0)
	var b: Vector2 = page.call("_slot_c", 2)
	page.call("_press", a)
	(page.get("_drag") as Dictionary)["pos"] = a.lerp(b, 0.5)
	(page.get("_drag") as Dictionary)["moved"] = true
	page.set("_hover_slot", 1)
	await wait(0.1)
	await snap("page_drag")
	page.call("_release", b)
	chain = page.get("chain")
	_check(str(chain[0]) == "ice" and str(chain[2]) == "tri", "拖到另一个诀位 = 互换：%s" % str(chain))
	var comp: Dictionary = page.get("comp")
	_check((comp["dead"] as Dictionary).has(2), "末尾没有法术的修饰标成不生效")
	await wait(0.4)
	await snap("page_dead")
	# 拖出去 = 取下
	page.call("_press", b)
	(page.get("_drag") as Dictionary)["moved"] = true
	page.call("_release", Vector2(800.0, 200.0))
	chain = page.get("chain")
	_check(str(chain[2]) == "", "拖出去 = 取下")
	# 锁着的诀位放不进
	if n < FjDefs.SLOT_MAX:
		var lp: Vector2 = page.call("_slot_c", n)
		var tp: Vector2 = page.call("_tray_c", 0)
		page.call("_press", tp)
		(page.get("_drag") as Dictionary)["moved"] = true
		page.call("_release", lp)
		_check((page.get("chain") as Array).size() == n, "锁着的诀位放不进")
	# 神通：头一回排出来 = 悟得（题字 + 记档）；再排一遍不再题字
	var FjArts: GDScript = load("res://scripts/fajue/fj_arts.gd")
	_check(not FjStore.knows("shenzhen"), "开始时没悟冰魄神针")
	page.call("_tap_art", "shenzhen")
	_check(str((page.get("chain") as Array)[0]) != "swift", "没悟的神通点了只看残谱，不排上去")
	await wait(0.2)
	await snap("page_hint")
	var want: Array = FjArts.call("pieces", "shenzhen")
	for i in n:
		page.call("_take", i)
	for i in want.size():
		var tj := (page.get("_tray_ids") as Array).find(want[i])
		var tp2: Vector2 = page.call("_tray_c", tj)
		page.call("_press", tp2)
		page.call("_release", tp2)
	_check(FjStore.knows("shenzhen") and not (page.get("_reveal") as Dictionary).is_empty(), "排出配方 = 悟得冰魄神针（题字）")
	for f in 14:
		await wait(0.12)
		await snap("page_rv_%02d" % f)
	flush()
	page.call("_press", Vector2(800.0, 300.0))
	page.call("_release", Vector2(800.0, 300.0))
	page.call("_tap_art", "shenzhen")
	_check((page.get("_reveal") as Dictionary).is_empty() and str((page.get("chain") as Array)[2]) == "ice", "悟了以后点神通 = 直接排上（不再题字）")
	# 心法：装一条、满了放不进、点位取下
	page.set("tab", 1)
	var xs := int(page.get("x_slots"))
	var ord: Array = load("res://scripts/fajue/fj_rules.gd").get("ORDER")
	for j in xs + 1:
		page.call("_tap_xinfa", str(ord[j]), j)
	_check((page.get("xinfa") as Array).size() == xs, "心法位 %d 个：装满后再点放不进" % xs)
	await wait(1.6)
	await snap("page_xinfa")
	# 说明最长的那条心法 + 实测数字同时在：等这一轮放完（实测出来）再拍
	var longest := ""
	var xinfa_def: Dictionary = load("res://scripts/fajue/fj_rules.gd").get("XINFA")
	for xid: String in ord:
		if longest == "" or str(xinfa_def[xid]["tip"]).length() > str(xinfa_def[longest]["tip"]).length():
			longest = xid
	page.set("sel", "x:" + longest)
	page.set("sel_art", "")
	var tw0 := Time.get_ticks_msec()
	while float(page.get("_real")) < 0.0 and Time.get_ticks_msec() - tw0 < 9000:
		await get_tree().process_frame
	await wait(0.4)
	_check(float(page.get("_real")) >= 0.0 and str(page.call("ui_overlaps")) == "[]",
			"最长的心法说明（%s）+ 实测 %.1f 同时在：不重叠 %s" % [longest, float(page.get("_real")), str(page.call("ui_overlaps"))])
	await snap("page_info_long")
	# 排版：每一种选中（法术 / 修饰 / 心法 / 神通 / 残谱 / 没选）× 两个页签，数值都撑到很大，各块互不重叠
	var sels: Array = [["", ""]]
	for tid: Variant in (page.get("_tray_ids") as Array):
		sels.append([str(tid), ""])
	for xid: String in ord:
		sels.append(["x:" + xid, ""])
	for aid: Variant in (FjArts.get("ORDER") as Array):
		sels.append(["", str(aid)])
	var real0 := float(page.get("_real"))
	var worst: Array = []
	var widest := 0.0
	for tb in 2:
		page.set("tab", tb)
		for sl: Array in sels:
			page.set("sel", sl[0])
			page.set("sel_art", sl[1])
			page.set("_real", 98765.4)
			page.set("_real_show", 98765.4)
			page.set("_power", 888.8)
			var ov: Array = page.call("ui_overlaps")
			if not ov.is_empty() and worst.is_empty():
				worst = [sl, ov]
			for bx: Array in (page.call("ui_boxes") as Array):
				if str(bx[0]).begins_with("说明"):
					widest = maxf(widest, (bx[1] as Rect2).end.x)
	_check(worst.is_empty(), "界面各块互不重叠（%d 种选中 × 两个页签；说明行最右到 %.0f）%s" % [sels.size(), widest, str(worst)])
	page.set("_reveal", {"id": "wanjian", "t": 1.0})
	_check(str(page.call("ui_overlaps")) == "[]", "悟得神通的题字不压别的界面 %s" % str(page.call("ui_overlaps")))
	page.set("_reveal", {})
	page.set("_real", real0)
	page.set("_real_show", maxf(real0, 0.0))
	page.set("tab", 1)
	page.set("sel", "x:" + longest)
	page.set("sel_art", "")
	var xc: Vector2 = page.call("_xslot_c", 0)
	page.call("_press", xc)
	page.call("_release", xc)
	_check((page.get("xinfa") as Array).size() == xs - 1, "点心法位 = 卸下")
	page.set("tab", 0)
	# 「灵纹」页签：第二批九条修饰，点一下照样落进诀位
	var tr: Rect2 = page.call("_tab_rect", 1)
	page.call("_press", tr.get_center())
	page.call("_release", tr.get_center())
	_check(int(page.get("tab")) == 2 and (page.get("_tray_ids") as Array) == FjDefs.MOD_ORDER2, "点「灵纹」页签：托盘换成第二批九条")
	for i in n:
		page.call("_take", i)
	var t0p: Vector2 = page.call("_tray_c", 3)      # 折光
	page.call("_press", t0p)
	page.call("_release", t0p)
	_check(str((page.get("chain") as Array)[0]) == "bounce", "灵纹页点一条 = 落进第一个空诀位（%s）" % str((page.get("chain") as Array)[0]))
	await wait(0.9)
	await snap("page_tab2")
	var tr0: Rect2 = page.call("_tab_rect", 0)
	page.call("_press", tr0.get_center())
	page.call("_release", tr0.get_center())
	_check(int(page.get("tab")) == 0 and (page.get("_tray_ids") as Array).size() == 14, "点回「法诀」页签")
	# 灵力池装不下的单元：界面上标红、写明要多少；后面的照常算进去
	if n >= 7:
		var oc: Array = ["tri", "tri", "giant", "giant", "giant", "ice", "sword"]
		var pc: Array = page.get("chain")
		for i in n:
			pc[i] = str(oc[i]) if i < oc.size() else ""
		page.call("_recompile")
		var pcomp: Dictionary = page.get("comp")
		_check((pcomp["over"] as Dictionary).size() == 6 and (pcomp["units"] as Array).size() == 1, "界面：装不下的单元标出来（%d 格），剩下的照常" % (pcomp["over"] as Dictionary).size())
		await wait(0.8)
		await snap("page_over")
	page.call("_apply_preset", FjDefs.PRESETS[0])
	await wait(1.2)
	await snap("page_zz_last")
	flush()
	page.call("close")
	await wait(0.3)
	_check(not get_tree().paused, "关页后解除暂停")
	_check(get_viewport().get_camera_3d() == cam0, "镜头还回去了")
	_check(bool(hud.get("visible")), "局内界面回来了")
	var fj: Node = player.get("fajue")
	_check((fj.get("chain") as Array)[0] == "tri", "主角身上的诀链跟着换了")
	await snap("page_zz_closed")
	flush()
	say("完：%d 条有问题" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


## 试诀台现在的取景：小人 / 木人 / 天门落在页面（设计稿坐标）的哪儿
func _view_of(page: Control, stage: Node3D) -> Dictionary:
	var scam: Camera3D = stage.get("cam")
	var pr: Dictionary = stage.call("probe")
	var fwd := -scam.global_basis.z
	var doll: Vector3 = pr["doll"]
	var doll_d := (doll - scam.global_position).dot(fwd)
	var feet: Vector2 = page.call("_to_design", scam.unproject_position(doll))
	var out := {"doll_d": doll_d, "feet_y": feet.y, "feet_frac": scam.unproject_position(doll).y / maxf(page.size.y, 1.0),
			"behind": doll_d > 2.0, "near_d": 1.0e6, "clear": true, "why": "ok"}
	# 2026-12-08 法诀页换成晴空漫画版式（左列名册变宽、右列心法变窄、顶栏数值签变高）：两列 / 顶栏的边改由页自己报（view_box），
	# 以前这里写死 _xl + 216 / _xr - 275 / _yt + 84。为了不让页「报个假框」糊弄过去，先查这个框没压到页上登记的任何一块界面
	var vb: Rect2 = page.call("view_box")
	var x_lo := vb.position.x          # 左列的右沿
	var x_hi := vb.end.x               # 右列（心法位）的左沿
	var y_lo := vb.position.y          # 顶栏（数值签）的下沿
	for bx: Array in (page.call("ui_boxes") as Array):
		var br: Rect2 = bx[1]
		if br.position.y < vb.end.y - 1.0 and br.grow(-1.0).intersects(vb.grow(-1.0)):
			out["clear"] = false
			out["why"] = "取景框压到了界面「%s」%s" % [str(bx[0]), str(br)]
	var pts: Array = []
	for d: Vector3 in (pr["dummies"] as Array):
		var dd := (d - scam.global_position).dot(fwd)
		out["near_d"] = minf(float(out["near_d"]), dd)
		if dd <= doll_d + 3.0:
			out["behind"] = false
		pts.append(["木人脚", d])
		pts.append(["木人头", d + Vector3(0.0, 2.1, 0.0)])
	pts.append(["天门", pr["gate"]])
	for pt: Array in pts:
		var q: Vector2 = page.call("_to_design", scam.unproject_position(pt[1]))
		if q.x < x_lo or q.x > x_hi or q.y < y_lo or q.y > feet.y - 4.0:
			out["clear"] = false
			out["why"] = "%s 在 %s" % [str(pt[0]), str(q)]
	var g2 := scam.unproject_position(pr["gate2"]) / page.size
	out["gate2_in"] = g2.y > 0.02 and g2.y < 0.5 and g2.x > 0.1 and g2.x < 0.9
	return out


# ------------------------------------------------------------------ 斗法（--fj-only=duel）：对撞 / 破法 / 斗法数值 / AI 陪练

var _foe: Node3D
var _ai: Node


func _foe_hp() -> float:
	return float(_foe.get("hp"))


func _face_foe() -> void:
	var to: Vector3 = (_foe.call("center") as Vector3) - player.center()
	player.air.set("face_yaw", atan2(-to.x, -to.z))


## 重摆一回合：主角回原位、满灵力满血，AI 回对面、清掉场上的法术
func _duel_reset(ai_chain: Array, my_chain: Array) -> void:
	for v: Variant in (load("res://scripts/fajue/fj_clash.gd") as GDScript).call("live"):
		if is_instance_valid(v):
			(v as Node).queue_free()
	(load("res://scripts/fajue/fj_chill.gd") as GDScript).call("clear_all")
	await wait(0.2)
	player.global_position = _home + Vector3(0.0, 2.0, 0.0)
	player.velocity = Vector3.ZERO
	player.melee.hp = 100.0
	player.mp = player.mp_max()
	_foe.global_position = _home + _fwd * 16.0 + Vector3(0.0, 2.0, 0.0)
	_foe.set("home", _foe.global_position)
	_foe.set("hp", 1.0e6)
	_face_foe()
	_ai.set("force_chain", ai_chain)
	_ai.call("reload")
	_ai.set("mp", 100.0)
	_ai.set("cd", 0.0)
	var fj: Node = player.get("fajue")
	FjStore.force(my_chain, maxi(my_chain.size(), 3))
	fj.call("reload")
	fj.set("cd", 0.0)
	await wait(0.3)


func _snap_for(tag: String, secs: float) -> void:
	var t0 := Time.get_ticks_msec()
	var k := 0
	while float(Time.get_ticks_msec() - t0) * 0.001 < secs:
		await snap("%s_%02d" % [tag, k])
		k += 1
		await wait(0.06 if not _fast else 0.15)
	flush()


func _duel_case(host: Node3D) -> void:
	var AirFoe: GDScript = load("res://scripts/air_foe.gd")
	var FjAi: GDScript = load("res://scripts/fajue/fj_ai.gd")
	var FjClash: GDScript = load("res://scripts/fajue/fj_clash.gd")
	var FjChill: GDScript = load("res://scripts/fajue/fj_chill.gd")
	var FjPeers: GDScript = load("res://scripts/fajue/fj_peers.gd")
	for d: EnemyDummy in dummies:
		d.position = _home - _fwd * 40.0 + _side * 30.0      # 木桩挪开
	_foe = AirFoe.new()
	_foe.set("player", player)
	_foe.set("display_name", "陪练·试招")
	_foe.set("raid", true)
	_foe.set("pro", true)
	_foe.set("hostile", true)
	_foe.set("look_i", player.realm_idx)
	_foe.set("style", 2)
	_foe.set("hp_max", 1.0e6)
	_foe.set("skill", 0.8)
	_foe.set("ai_enabled", false)
	_foe.position = _home + _fwd * 16.0 + Vector3(0.0, 2.0, 0.0)
	host.add_child(_foe)
	_foe.set("home", _foe.global_position)
	_ai = FjAi.call("attach", _foe)
	await wait(0.4)
	player.enter_air_combat()
	await wait(0.5)
	var guard: Node = (player.get("fajue") as Node).get("guard")
	var aig: Node = _ai.get("guard")
	aig.set("force", "none")
	var clash: Node = FjClash.call("inst")

	# 1. 对撞：两柄飞剑迎面 → 同归于尽，谁都没掉血
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	var c0 := int(clash.get("clashes"))
	var fh := _foe_hp()
	_fire("fajue", true)
	_fire("fajue", false)
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	await _snap_for("duel_even", 1.0)
	var out := str((clash.get("last") as Dictionary).get("out", ""))
	_check(int(clash.get("clashes")) > c0 and out == "同归" and is_equal_approx(fh, _foe_hp()) and player.melee.hp >= 99.9,
			"飞剑对飞剑：半路撞上同归于尽（%s，AI 掉血 %.0f，我 %.1f）" % [out, fh - _foe_hp(), player.melee.hp])

	# 2. 化巨压过一柄小剑，接着打中
	await _duel_reset(["sword", "sword", "sword"], ["giant", "sword"])
	fh = _foe_hp()
	_fire("fajue", true)
	_fire("fajue", false)
	await wait(0.12)
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	await _snap_for("duel_heavy", 1.4)
	out = str((clash.get("last") as Dictionary).get("out", ""))
	_check(out == "压制" and _foe_hp() < fh, "化巨压过小剑、接着打中 AI（%s，AI 掉血 %.0f）" % [out, fh - _foe_hp()])

	# 3. 冰锥撞剑：剑被冻住坠地，冰锥接着打中
	await _duel_reset(["sword", "sword", "sword"], ["ice"])
	fh = _foe_hp()
	_fire("fajue", true)
	_fire("fajue", false)
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	await _snap_for("duel_ice", 1.4)
	out = str((clash.get("last") as Dictionary).get("out", ""))
	_check(out == "冰冻剑" and _foe_hp() < fh, "玄冰锥冻住对面的飞剑（%s），接着打中（AI 掉血 %.0f）" % [out, fh - _foe_hp()])

	# 4. 我按住「御」挡 AI 的剑：不掉血、扣一点灵力
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	var b0 := int(guard.get("blocked"))
	var mp0 := player.mp
	Input.action_press("guard")
	await wait(0.1)
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	await _snap_for("duel_block", 1.0)
	# 隐藏窗口出图时帧率低（战斗时钟每帧最多走 1/30 秒），剑飞得比真实时间慢：等到挡下 / 挨打再松手
	var tb := Time.get_ticks_msec()
	while int(guard.get("blocked")) == b0 and player.melee.hp >= 99.9 and Time.get_ticks_msec() - tb < 4000:
		await get_tree().process_frame
	Input.action_release("guard")
	_check(int(guard.get("blocked")) > b0 and player.melee.hp >= 99.9 and player.mp < mp0,
			"按住御挡下 AI 的飞剑（挡 %d，气血 %.1f，灵力 %.1f → %.1f）" % [int(guard.get("blocked")) - b0, player.melee.hp, mp0, player.mp])

	# 5. 弹反：剑到身前才按「御」→ 弹回去打中 AI
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	var p0 := int(guard.get("parried"))
	fh = _foe_hp()
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	var t0 := Time.get_ticks_msec()
	var pressed := false
	while Time.get_ticks_msec() - t0 < 1500:
		await get_tree().process_frame
		if pressed:
			continue
		for v: Variant in FjClash.call("live"):
			if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(player.center()) < 4.2:
				guard.call("press")
				pressed = true
				break
	await _snap_for("duel_parry", 1.0)
	_check(int(guard.get("parried")) > p0 and _foe_hp() < fh and player.melee.hp >= 99.9,
			"剑到身前才按御 = 弹反，打回 AI 身上（弹 %d，AI 掉血 %.0f）" % [int(guard.get("parried")) - p0, fh - _foe_hp()])

	# 6. 乱按不灵：剑还在七八米外就按（窗口里什么都没有）→ 锁住，剑到身前再按也弹不了，照样挨打
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	p0 = int(guard.get("parried"))
	var hp6 := player.melee.hp
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	t0 = Time.get_ticks_msec()
	var early := false
	pressed = false
	while Time.get_ticks_msec() - t0 < 1500:
		await get_tree().process_frame
		for v: Variant in FjClash.call("live"):
			if not is_instance_valid(v) or int((v as Node).call("team")) != 1:
				continue
			var dd := (v as Node3D).global_position.distance_to(player.center())
			if not early and dd < 13.0 and dd > 10.0:      # 窗口 0.2 秒里剑飞不到身前（每秒 34 米）
				guard.call("press")
				early = true
			elif early and not pressed and dd < 4.2 and float(guard.get("_lock")) > 0.0:
				guard.call("press")
				pressed = true
	await wait(0.4)
	_check(early and pressed and int(guard.get("parried")) == p0 and player.melee.hp < hp6,
			"乱按：剑还远就按了一下 → 锁住，到身前再按弹不了、照样挨打（早按 %s 再按 %s 弹 %d，气血 %.1f → %.1f）" % [
			str(early), str(pressed), int(guard.get("parried")) - p0, hp6, player.melee.hp])

	# 7. AI 弹反我的剑
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	aig.set("force", "parry")
	var ap0 := int(aig.get("parried"))
	var hp0 := player.melee.hp
	_fire("fajue", true)
	_fire("fajue", false)
	await _snap_for("duel_aiparry", 1.6)
	var tp := Time.get_ticks_msec()
	while player.melee.hp >= hp0 and Time.get_ticks_msec() - tp < 4000:
		await get_tree().process_frame
	_check(int(aig.get("parried")) > ap0 and player.melee.hp < hp0, "AI 弹反：我的剑掉头打回我身上（气血 %.1f → %.1f）" % [hp0, player.melee.hp])
	aig.set("force", "none")

	# 8. 斗法数值：冻得短（0.8 秒）、碎冰 ×1.5
	await _duel_reset(["sword", "sword", "sword"], ["ice", "ice", "ice", "sword"])
	_foe.set("_iframe", 0.0)
	var hits: Array = []
	for i in 4:
		var h0 := _foe_hp()
		(player.get("fajue") as Node).set("cd", 0.0)
		_fire("fajue", true)
		_fire("fajue", false)
		var tw := Time.get_ticks_msec()
		while is_equal_approx(_foe_hp(), h0) and Time.get_ticks_msec() - tw < 1600:
			await get_tree().process_frame
		hits.append(h0 - _foe_hp())
		if i == 2:
			var st: Dictionary = FjChill.call("_state", _foe)
			_check(float(st.get("fz", 0.0)) > 0.0 and float(st.get("fz", 0.0)) <= FjChill.FREEZE_PVP + 0.01,
					"三发玄冰冻住 AI 修士，按斗法规则只冻 %.1f 秒（剩 %.2f）" % [FjChill.FREEZE_PVP, float(st.get("fz", 0.0))])
	var sword_unit := float(player.air.call("_base")) * float(FjDefs.SPELLS["sword"]["dmg"])
	_check(absf(float(hits[3]) / sword_unit - 1.5) < 0.05, "斗法里碎冰 ×1.5（实测 ×%.2f）" % (float(hits[3]) / sword_unit))

	# 9. 心法倍率在斗法里封顶 ×1.5：蓄势（×2.5）打 AI 只有 ×1.5
	await _duel_reset(["sword", "sword", "sword"], ["sword"])
	FjStore.force_xinfa(["charge"])
	(player.get("fajue") as Node).call("reload")
	await wait(2.3)
	fh = _foe_hp()
	(player.get("fajue") as Node).set("cd", 0.0)
	_fire("fajue", true)
	_fire("fajue", false)
	await wait(1.3)
	_check(absf((fh - _foe_hp()) / sword_unit - 1.5) < 0.05, "蓄势 ×2.5 在斗法里封顶到 ×1.5（实测 ×%.2f）" % ((fh - _foe_hp()) / sword_unit))
	FjStore.force_xinfa([])
	(player.get("fajue") as Node).call("reload")

	# 10. 读诀：别人的诀盘状态编码 / 解码对得上；收到状态包的木偶身上长出一面诀盘
	var code := int(FjPeers.call("encode_state", "ice", 2, 5, true, true, 1.35))
	var st2: Dictionary = FjPeers.call("decode_state", code)
	_check(str(st2["next"]) == "ice" and int(st2["left"]) == 2 and int(st2["total"]) == 5 and bool(st2["recharging"]) and bool(st2["art"]) and absf(float(st2["mult"]) - 1.35) < 0.03,
			"读诀：诀盘状态编码往返一致")
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nfunc center() -> Vector3:\n\treturn global_position + Vector3(0.0, 0.95, 0.0)\n"
	gs.reload()
	var pup := Node3D.new()
	pup.set_script(gs)
	pup.position = _home + _side * 6.0
	host.add_child(pup)
	pup.add_to_group("remote_players")
	FjPeers.call("on_state", pup.global_position + Vector3(0.0, 0.95, 0.0), _fwd, code)
	await wait(0.3)
	var w: Variant = FjPeers.call("wheel_of", pup)
	_check(w != null and is_instance_valid(w), "收到对面的诀盘状态：他身上长出一面诀盘")
	await snap("duel_read")
	flush()
	pup.queue_free()

	# 11. 网络伤害抵消：刚按了御（弹反窗口里）→ 对面过来的这一下法诀伤害抵掉；什么都没按 → 照吃
	guard.set("_lock", 0.0)
	guard.call("press")
	var ab := bool(guard.call("absorb_net", {"dir": -_fwd}))
	await wait(0.9)
	guard.set("_credits", [])
	var ab2 := bool(guard.call("absorb_net", {"dir": -_fwd}))
	_check(ab and not ab2, "联机：弹反窗口里过来的法诀伤害抵掉（%s），没按御照吃（%s）" % [str(ab), str(ab2)])

	# 二期：躲得掉 —— 追魂闪身能甩掉、天降有红圈预警
	await _dodge_cases()
	# 三期：驻阵拦弹幕
	await _field_cases(host)

	# 12. 真打一场：AI 全开（出手、对射、破法、读诀），我每次能放就放，12 秒
	await _duel_reset([], ["tri", "sword", "ice", "giant", "sword"])
	_ai.set("force_chain", [])
	_ai.call("reload")
	aig.set("force", "")
	_foe.set("ai_enabled", true)
	var c1 := int(clash.get("clashes"))
	fh = _foe_hp()
	var lost := 0.0
	var hp_prev := player.melee.hp
	t0 = Time.get_ticks_msec()
	var k := 0
	while Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
		if player.melee.hp < hp_prev:
			lost += hp_prev - player.melee.hp
		if player.melee.hp < 70.0:
			player.melee.hp = 100.0
		hp_prev = player.melee.hp
		player.mp = maxf(player.mp, player.mp_max() * 0.6)
		_face_foe()
		if float((player.get("fajue") as Node).get("cd")) <= 0.0:
			_fire("fajue", true)
			_fire("fajue", false)
		if (Time.get_ticks_msec() - t0) % 400 < 20 and k < 60:
			await snap("duel_live_%02d" % k)
			k += 1
	flush()
	_foe.set("ai_enabled", false)
	say("真打 12 秒：对撞 %d 回，AI 出手 %d 次、对射 %d 次、躲 %d 次、弹反 %d 、挡 %d；我掉血 %.1f，AI 掉血 %.0f" % [
			int(clash.get("clashes")) - c1, int(_ai.get("casts")), int(_ai.get("counters")), int(_ai.get("dodges")),
			int(aig.get("parried")), int(aig.get("blocked")), lost, fh - _foe_hp()])
	_check(int(clash.get("clashes")) - c1 >= 3 and int(_ai.get("casts")) >= 4 and lost > 0.0 and _foe_hp() < fh,
			"真打：双方都在放、半路有对撞、两边都掉血")



## AI 朝我放一道，dodge = 在什么时候、往哪闪（Callable(p) -> bool：返回 true 表示这一帧闪了）。返回这一下我掉了多少血
func _ai_shot(chain: Array, dodge: Callable, wait_s := 3.0) -> Dictionary:
	await _duel_reset(chain, ["sword"])
	var hp0 := player.melee.hp
	var warn_seen := false
	var warn_lead := 0.0
	var lost_lock := false
	var dodged := false
	var t_cast := Time.get_ticks_msec()
	_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
	var FjClash: GDScript = load("res://scripts/fajue/fj_clash.gd")
	var k := 0
	while Time.get_ticks_msec() - t_cast < int(wait_s * 1000.0):
		await get_tree().process_frame
		for n: Node in Vfx.root.get_children():
			if n.has_meta("fj_warn") and bool(n.get_meta("fj_warn")) and not warn_seen:
				warn_seen = true
				warn_lead = float(n.get_meta("fj_lead"))
		var live: Array = FjClash.call("live")
		for v: Variant in live:
			if is_instance_valid(v) and int((v as Node).call("team")) == 1:
				if bool((v as Node).get("seek_off")):
					lost_lock = true
				if not dodged and bool(dodge.call(v)):
					dodged = true
		if k < 40 and (Time.get_ticks_msec() - t_cast) % 120 < 20:
			await snap("%s_%02d" % [_tag_now, k])
			k += 1
	flush()
	return {"lost": hp0 - player.melee.hp, "warn": warn_seen, "lead": warn_lead, "lost_lock": lost_lock, "dodged": dodged}


var _tag_now := ""


func _dodge_cases() -> void:
	# 侧闪：瞬移 7 米（模拟「闪」）
	var side_step := func(v: Node3D) -> bool:
		if v.global_position.distance_to(player.center()) < 7.0:
			player.global_position += _side * 7.0
			return true
		return false
	var never := func(_v: Node3D) -> bool: return false
	_tag_now = "seek_stay"
	var r1: Dictionary = await _ai_shot(["seek", "sword", "sword"], never)
	_check(float(r1["lost"]) > 0.0, "追魂打站着不动的人：打中（掉 %.1f）" % float(r1["lost"]))
	_tag_now = "seek_dodge"
	var r2: Dictionary = await _ai_shot(["seek", "sword", "sword"], side_step)
	_check(bool(r2["dodged"]) and float(r2["lost"]) <= 0.01 and bool(r2["lost_lock"]),
			"追魂：剑到身前 7 米时侧闪 7 米 → 失锁、打空（掉 %.1f，失锁 %s）" % [float(r2["lost"]), str(r2["lost_lock"])])
	_tag_now = "seek2_dodge"
	var r2b: Dictionary = await _ai_shot(["seek", "seek", "sword", "sword"], side_step)
	_check(float(r2b["lost"]) <= 0.01, "追魂 ×2 也闪得掉（掉 %.1f）" % float(r2b["lost"]))
	_tag_now = "sky_stay"
	var r3: Dictionary = await _ai_shot(["sky", "sword", "sword"], never, 2.4)
	_check(bool(r3["warn"]) and float(r3["lead"]) >= 0.8 and float(r3["lost"]) > 0.0,
			"天降打我：地上红圈预警（前摇 %.2f 秒），站着不动打中（掉 %.1f）" % [float(r3["lead"]), float(r3["lost"])])
	# 看见红圈 0.35 秒后才闪（人的反应时间），闪出圈外
	var seen_at := [-1]
	var sky_step := func(_v: Node3D) -> bool:
		var any := false
		for n: Node in Vfx.root.get_children():
			if n.has_meta("fj_warn") and bool(n.get_meta("fj_warn")):
				any = true
		if any and seen_at[0] < 0:
			seen_at[0] = Time.get_ticks_msec()
		if seen_at[0] >= 0 and Time.get_ticks_msec() - int(seen_at[0]) > 350:
			player.global_position += _side * 6.0
			return true
		return false
	_tag_now = "sky_dodge"
	var r4: Dictionary = await _ai_shot(["sky", "sword", "sword"], sky_step, 2.4)
	_check(bool(r4["dodged"]) and float(r4["lost"]) <= 0.01, "看见红圈 0.35 秒后才闪 6 米：天降落空（掉 %.1f）" % float(r4["lost"]))
	# 我放的天降打 AI：不是冲着本机来的，圈不画红
	await _duel_reset(["sword", "sword", "sword"], ["sky", "sword"])
	_fire("fajue", true)
	_fire("fajue", false)
	var red := false
	var mine := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 500:
		await get_tree().process_frame
		for n: Node in Vfx.root.get_children():
			if n.has_meta("fj_warn"):
				mine = true
				red = red or bool(n.get_meta("fj_warn"))
	_check(mine and not red, "我放的天降：落点圈照常（不是红的）")
	await wait(1.0)
	# 对手飞在半空：红圈画在他脚下的高度（不在地上），站着不动照样打中
	_tag_now = "sky_air"      # （_duel_reset 把人摆在离地 2 米的半空：空战里斗法的常态）
	var ring_y := [-1e6]
	var air_probe := func(_v: Node3D) -> bool:
		for n: Node in Vfx.root.get_children():
			if n.has_meta("fj_warn") and bool(n.get_meta("fj_warn")) and ring_y[0] < -1e5:
				ring_y[0] = (n as Node3D).global_position.y
		return false
	var r5: Dictionary = await _ai_shot(["sky", "sword", "sword"], air_probe, 2.4)
	var feet := player.global_position.y
	_check(absf(float(ring_y[0]) - feet) < 1.6 and float(r5["lost"]) > 0.0,
			"对手在半空：红圈在他脚下（圈高 %.1f / 脚 %.1f），不躲打中（掉 %.1f）" % [float(ring_y[0]), feet, float(r5["lost"])])



## 我身前 5 米插一面阵（直接摆，等于我的驻阵落在那儿），AI 隔一会儿朝我放一道，看阵拦不拦、耐久扣完破不破
func _field_cases(host: Node3D) -> void:
	var FjField: GDScript = load("res://scripts/fajue/fj_field.gd")
	var FjClash: GDScript = load("res://scripts/fajue/fj_clash.gd")
	var clash: Node = FjClash.call("inst")
	for spell: String in ["sword", "ice"]:
		await _duel_reset(["sword", "sword", "sword"], ["sword"])
		var fj: Node = player.get("fajue")
		var f: Node3D = FjField.new()
		f.set("ctx", fj.get("ctx"))
		f.set("spec", FjDefs.spec_of(spell, ["linger"]))
		f.set("grounded", true)
		var at := _home + _fwd * 5.0
		at.y = _home.y
		f.position = Vfx.root.to_local(at)
		Vfx.root.add_child(f)
		await wait(0.4)
		var i0 := int(clash.get("intercepts"))
		var hp0 := player.melee.hp
		var ward0 := float(f.get("ward"))
		var shots := 0
		var k := 0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2600:
			await get_tree().process_frame
			if shots < 3 and Time.get_ticks_msec() - t0 > shots * 700:
				_ai.set("cd", 0.0)
				_ai.set("mp", 100.0)
				_ai.call("_cast", (player.center() - (_foe.call("center") as Vector3)).normalized(), player)
				shots += 1
			if k < 30 and (Time.get_ticks_msec() - t0) % 120 < 20:
				await snap("field_%s_%02d" % [spell, k])
				k += 1
		flush()
		var got := int(clash.get("intercepts")) - i0
		var broke := not is_instance_valid(f) or bool(f.get("_done"))
		say("阵（%s）耐久 %.1f：拦了 %d 道，阵破 %s，我掉血 %.1f" % [spell, ward0, got, str(broke), hp0 - player.melee.hp])
		_check(got >= 2 and broke, "%s阵拦下飞来的弹幕，耐久扣完阵破（拦 %d，耐久 %.1f）" % ["剑冢" if spell == "sword" else "冰刺", got, ward0])
		_check(hp0 - player.melee.hp < 2.0, "%s阵挡在身前：前两道没打到我（掉 %.1f；第三道被削弱后可能擦到）" % ["剑冢" if spell == "sword" else "冰刺", hp0 - player.melee.hp])
		if is_instance_valid(f):
			f.queue_free()


# ------------------------------------------------------------------ 各境界数值实测（--fj-show=bench [--fj-bench-realms=0,1,…] [--fj-bench-t=12]）

## [名字, 诀链（按诀位数挑，键 = 至少几个诀位）, 心法（-1 = 按境界装满的那一套）]
const BENCH := [
	["单剑", {1: ["sword"]}, []],
	["冰锥", {1: ["ice"]}, []],
	["三才", {3: ["tri", "sword", "ice"]}, []],
	["化巨剑", {2: ["giant", "sword"]}, []],
	["蚀毒群剑", {3: ["tri", "venom", "sword"]}, []],
	["离火巨剑", {3: ["giant", "flame", "sword"]}, []],
	["引雷连剑", {3: ["thunder", "sword", "sword"]}, []],
	["剑冢", {2: ["linger", "sword"]}, []],
	["万剑归宗", {4: ["tri", "tri", "seek", "sword"]}, []],
	["剑冰双修", {4: ["tri", "ice", "giant", "sword"]}, []],
	["满配", {3: ["giant", "flame", "sword"], 4: ["tri", "venom", "ice", "sword"], 5: ["tri", "venom", "ice", "giant", "sword"],
		6: ["thunder", "tri", "ice", "giant", "flame", "sword"], 7: ["thunder", "tri", "venom", "ice", "giant", "flame", "sword"],
		8: ["thunder", "tri", "venom", "ice", "giant", "flame", "sword", "sword"],
		9: ["thunder", "tri", "venom", "ice", "temper", "giant", "flame", "sword", "sword"],
		10: ["thunder", "tri", "venom", "ice", "temper", "giant", "flame", "sword", "focus", "sword"]}, []],
	["满配+心法", {}, -1],
]
const BENCH_XINFA := ["chain", "surge", "frost"]


func _bench_chain(b: Array, slots: int) -> Array:
	var opts: Dictionary = b[1]
	if opts.is_empty():
		opts = (BENCH[BENCH.size() - 2] as Array)[1]
	var best := -1
	for k: Variant in opts.keys():
		if int(k) <= slots and int(k) > best:
			best = int(k)
	return [] if best < 0 else (opts[best] as Array)


func _bench() -> void:
	var realms: Array = [0, 1, 2, 3, 4, 5, 6, 7]
	var T := 12.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fj-bench-realms="):
			realms = []
			for p: String in a.get_slice("=", 1).split(",", false):
				realms.append(int(p))
		elif a.begins_with("--fj-bench-t="):
			T = float(a.get_slice("=", 1))
	var fj: Node = player.get("fajue")
	var FjChill: GDScript = load("res://scripts/fajue/fj_chill.gd")
	var FjElem: GDScript = load("res://scripts/fajue/fj_elem.gd")
	var FjRules: GDScript = load("res://scripts/fajue/fj_rules.gd")
	var lines: Array = []
	lines.append("| 境界 | 诀位 | 心法位 | 灵力池 | 回气/秒 | 诀链 | 单体 单位/秒 | 三目标合计 单位/秒 | 前 3 秒单体 | 放 | 哑 | 后半段单体 单位/秒 |")
	lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
	for ri: int in realms:
		player.set_realm(ri, false)
		await wait(0.2)
		var slots := FjDefs.slots_of(ri)
		var xs := int(FjRules.call("slots_of", ri))
		for b: Array in BENCH:
			var chain := _bench_chain(b, slots)
			if chain.is_empty():
				continue
			var xin: Array = []
			if b[2] is int and int(b[2]) < 0:
				xin = BENCH_XINFA.slice(0, xs)
			_layout("row")
			FjChill.call("clear_all")
			FjElem.call("clear_all")
			player.global_position = _home
			player.velocity = Vector3.ZERO
			FjStore.force_xinfa(xin)
			FjStore.force(chain, maxi(chain.size(), 1))
			fj.call("reload")
			fj.set("cd", 0.0)
			player.mp = player.mp_max()
			await wait(0.3)
			for d: EnemyDummy in dummies:
				d.hp = d.max_hp
			var c0 := int(fj.get("casts"))
			var f0 := int(fj.get("fizzles"))
			var t0 := Time.get_ticks_msec()
			var half := -1.0
			var burst := -1.0
			var last := t0
			while true:
				var now := Time.get_ticks_msec()
				var el := float(now - t0) * 0.001
				if el >= T:
					break
				var dt := float(now - last) * 0.001
				last = now
				if float(fj.get("cd")) <= 0.0:
					_fire("fajue", true)
					_fire("fajue", false)
				if half < 0.0 and el >= T * 0.5:
					half = ((dummies[1] as EnemyDummy).max_hp - (dummies[1] as EnemyDummy).hp) / player.hero_base()
				if burst < 0.0 and el >= 3.0:
					burst = ((dummies[1] as EnemyDummy).max_hp - (dummies[1] as EnemyDummy).hp) / player.hero_base()
				await get_tree().process_frame
			await wait(0.8)      # 飞在路上的、毒 / 火的最后几跳
			var mid: EnemyDummy = dummies[1]
			var one := (mid.max_hp - mid.hp) / player.hero_base()
			var all := 0.0
			for d: EnemyDummy in dummies:
				all += (d.max_hp - d.hp) / player.hero_base()
			var row := "| %d %s | %d | %d | %.0f | %.1f | %s%s | **%.2f** | %.2f | %.1f | %d | %d | %.2f |" % [
					ri, ["觉醒者", "掌控者", "共鸣者", "超限者", "领域者", "支配者", "规则者", "超越者"][ri], slots, xs, player.mp_max(),
					16.0 * player.mp_max() / 100.0, str(b[0]), ("（%s）" % "+".join(xin)) if not xin.is_empty() else "",
					one / T, all / T, burst, int(fj.get("casts")) - c0, int(fj.get("fizzles")) - f0, (one - half) / (T * 0.5)]
			lines.append(row)
			print("[bench] " + row)
	var out := "res://_tasks/fajue/bench_%s.md" % "".join(PackedStringArray(realms.map(func(x: int) -> String: return str(x))))
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string("
".join(PackedStringArray(lines)) + "
")
		f.close()
	say("bench 写到 " + out)
	get_tree().quit(0)
