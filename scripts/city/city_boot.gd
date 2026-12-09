extends Node
## 涩谷全向十字路口关卡的入口。**不改 main.gd**：单独一个场景 scripts/city/city_test.tscn（= 主场景 + 这个节点），
## `Godot --path . res://scripts/city/city_test.tscn` 启动：正常开机到主城后，这里把人送进涩谷（照 main.gd 的 _enter_level 做一遍）。
## 自检：
##   `-- --city-shot`  几个机位各拍一张（_shots/preview/city_*.jpg），再找路口边一栋楼打塌、按时间拍几张，打印统计，拍完退出
##   `-- --city-perf`  原地站 4 秒量帧时间，再连着打 20 下、塌两栋，量最慢的一帧，打印后退出
##   `-- --city-look [--tag=名]`  只拍画面对照用的四个机位（_shots/preview/look_<名>_*.jpg），调光照用
##   `-- --city-stats` 一直显示统计（J 键开关）
##   `-- --city-entry [--max-lv] [--touch]`（正常主场景启动，main.gd 自检表接到这里；网页探针页同样参数）  走正式入口（2026-12-09 接进游戏：主城头顶第 5 颗星球、元婴进）：不带 --max-lv 查境界锁（应进不去），
##       带 --max-lv 把人放到涩谷星球边上等空间跳跃进图，拍到达画面，再飞到 EXIT_Y 以上看回没回主城；打印 [city-entry] 各项后退出

var m: Node

const LEVEL := "res://scripts/city/city_level.gd"


func _ready() -> void:
	# --city-entry 由 main.gd 的自检表另建一个本节点来跑（网页版不能在命令行指定场景）；city_test.tscn 里这个就别再跑一遍
	if OS.get_cmdline_user_args().has("--city-entry") and name == "CityBoot":
		return
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _run() -> void:
	if m == null:
		m = get_parent()
	var scr: GDScript = load(LEVEL)
	if scr == null:
		push_error("[city] 关卡脚本载入失败")
		return
	var args := OS.get_cmdline_user_args()
	var t := 0.0
	while t < 30.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	if args.has("--city-entry"):
		await _entry_test()
		get_tree().quit()
		return
	var lv: Node = await _enter(scr)
	if lv == null:
		push_error("[city] 没进去")
		return
	print("[city] 已进入 | ", str(lv.call("stats_text")).replace("\n", " | "))
	if args.has("--city-look"):
		await _look(lv)
		get_tree().quit()
	elif args.has("--city-shot"):
		await _shots(lv)
		get_tree().quit()
	elif args.has("--city-perf"):
		await _perf(lv)
		get_tree().quit()
	elif args.has("--city-top"):
		await _top(lv)
		get_tree().quit()
	elif args.has("--city-debris"):
		await _debris_test(lv)
		get_tree().quit()


## `-- --city-debris`（12-09 晚：碎块 1 秒后消失、瓦砾堆不留、断口封顶）：
##   ① 打一下矮楼，0.3 / 0.9 / 1.3 秒数碎块；② 拦腰打断一栋地标塔，塌完 0.5 秒 / 2 秒数瓦砾堆、从天上拍断口
func _debris_test(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var w: Node = lv.get("world")
	var d: Object = lv.get("data")
	var deb: Node = w.get("debris")
	var Destruct: GDScript = load("res://scripts/destruct.gd")
	var ok := true
	# ① 碎块寿命
	# 离 (-60, 60) 最近的一栋能拆的楼（外圈改版后这一点可能落在路上）
	var p1 := Vector3(-60, 6, 60)
	var b1 := 0
	for rr in range(0, 80, 2):
		for k in 16:
			var q := Vector3(-60.0 + cos(k * TAU / 16.0) * rr, 6.0, 60.0 + sin(k * TAU / 16.0) * rr)
			var bq := int(d.call("bid_at", q.x, q.z))
			if bq != 0 and bool(d.call("is_core", bq)):
				p1 = q
				b1 = bq
				break
		if b1 != 0:
			break
	_place(lv, p1 + Vector3(0, 0, 30), 0.0, 0.05, 9.0)
	await _secs(0.5)
	Destruct.call("blast", p1, 6.0, 1.4, Vector3(0, 0, -1))
	var t0 := Time.get_ticks_msec()
	var seen := []
	for at: float in [0.3, 0.9, 1.3]:
		while (Time.get_ticks_msec() - t0) / 1000.0 < at:
			await get_tree().process_frame
		seen.append(int(deb.get("live")))
	var ok1: bool = int(seen[0]) > 0 and int(seen[2]) == 0
	ok = ok and ok1
	print("[city-debris] %s 打楼 %d 一下：0.3 秒碎块 %d · 0.9 秒 %d · 1.3 秒 %d（要 >0 … 0）" % ["OK " if ok1 else "BAD", b1, seen[0], seen[1], seen[2]])
	# ② 拦腰打断地标塔
	var tw: Array = (d.get("meta") as Dictionary).get("layout", {}).get("towers", [])
	var best: Array = []
	for t: Array in tw:
		if absf(float(t[0])) < 480.0 and absf(float(t[1])) < 480.0 and (best.is_empty() or float(t[2]) < float(best[2])):
			best = t
	if best.is_empty():
		push_error("[city-debris] 没找到能拆的地标塔")
		return
	var c := Vector3(float(best[0]), 0, float(best[1]))
	var b := int(d.call("bid_at", c.x, c.z))
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var ex := float(box[b * 4 + 2] - box[b * 4]) * 0.5 + 1.0
	var ez := float(box[b * 4 + 3] - box[b * 4 + 1]) * 0.5 + 1.0
	var cy := float((d.get("b_base") as PackedFloat32Array)[b]) + 60.0
	_place(lv, c + Vector3(0, cy + 10.0, ez + 70.0), 0.0, -0.1, 12.0, true)
	await _secs(0.5)
	# 一圈一圈往里打，开始塌就停（塔有 40~48 米宽，只打外圈一圈剩的承重常常还过半）
	var cutv: PackedFloat32Array = w.get("cut")
	var n_hit := 0
	for ring: float in [0.95, 0.65, 0.35, 0.1]:
		for i in 16:
			var a := float(i) / 16.0 * TAU
			var pp := Vector3(c.x + cos(a) * ex * ring, cy + float(i % 2) * 3.0, c.z + sin(a) * ez * ring)
			Destruct.call("blast", pp, 7.0, 1.6, Vector3(cos(a), 0, sin(a)))
			n_hit += 1
			await _frames(2)
		cutv = w.get("cut")
		if not (w.get("bodies") as Array).is_empty() or not (w.get("pending") as Array).is_empty() or cutv[b] < 1e5:
			break
	print("[city-debris] 地标塔 %d（%.0f×%.0f 米）打了 %d 下开始塌" % [b, ex * 2.0 - 2.0, ez * 2.0 - 2.0, n_hit])
	await m.call("_shot", "debris_1_cut")
	# 等塌完（bodies 空了）
	var t1 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t1) < 20000:
		await get_tree().process_frame
		if (w.get("bodies") as Array).is_empty() and (w.get("pending") as Array).is_empty() and Time.get_ticks_msec() - t1 > 800:
			break
	var fin_s := (Time.get_ticks_msec() - t1) / 1000.0
	await _secs(0.5)
	var h_mid := _count_named(w, "Rubble")
	await m.call("_shot", "debris_2_heap")
	await _secs(1.6)
	var h_end := _count_named(w, "Rubble")
	var caps := _count_named(w, "Cap")
	var ok2: bool = h_end == 0 and caps >= 1 and int(deb.get("live")) == 0
	ok = ok and ok2
	print("[city-debris] %s 地标塔 %d 拦腰打断：塌了 %.1f 秒 · 塌完 0.5 秒瓦砾堆 %d · 2.1 秒 %d · 封顶 %d · 碎块 %d · 断口 %.1f 米" % [
		"OK " if ok2 else "BAD", b, fin_s, h_mid, h_end, caps, int(deb.get("live")), float((w.get("cut") as PackedFloat32Array)[b])])
	_place(lv, c + Vector3(0, cy + 40.0, 40.0), 0.0, -1.1, 14.0, true)
	await _secs(1.0)
	await m.call("_shot", "debris_3_stump_top")
	print("[city-debris] ", "全部 OK" if ok else "有问题", " | ", str(lv.call("stats_text")).replace("
", " | "))


func _count_named(w: Node, prefix: String) -> int:
	var n := 0
	for ch: Node in w.get_children():
		if String(ch.name).begins_with(prefix):
			n += 1
	return n


## `-- --city-top [--tag=名]`：几处高空往下看（查屋顶 / 外圈布局），_shots/preview/top_<名>_*.jpg
func _top(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var views := [
		["1core", Vector3(0, 120, 60), 0.0, -1.25, 14.0, true],
		["2near", Vector3(-60, 70, -40), 0.6, -1.1, 12.0, true],
		["3east", Vector3(260, 140, 60), 1.2, -1.0, 14.0, true],
		["4far", Vector3(0, 330, 420), 0.0, -0.75, 14.0, true],
		["5west", Vector3(-380, 160, 200), -0.9, -0.9, 14.0, true],
		["6ring", Vector3(-30, 0, -219), -1.75, 0.05, 8.0, false],
		["7ave", Vector3(240, 0, 420), 0.0, 0.06, 8.0, false],
		["8park", Vector3(300, 0, 80), 0.4, 0.04, 8.0, false],
		["9lane", Vector3(-418, 0, 300), 3.14, 0.08, 7.0, false],
	]
	for v: Array in views:
		_place(lv, v[1], v[2], v[3], v[4], v[5])
		await _secs(1.2)
		await m.call("_shot", "top_%s_%s" % [tag, v[0]])


func _enter(scr: GDScript) -> Node:
	m.set("_switching", true)
	m.set("_level_id", "city")
	var ui: Node = m.get("level_ui")
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	await ui.call("fade", 1.0, 0.45)
	ui.call("set_loading", "涩谷 · 载入中")
	player.call("force_ground")
	var sw: Variant = m.get("swords")
	if sw != null:
		sw.call("dismiss_all")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	m.call("_set_hall_active", false)
	var hub: Variant = m.get("hub")
	if hub != null:
		hub.call("set_active", false)
		if hud != null:
			hud.set("lobby", false)
	m.call("_apply_combat_mode", "ex")
	var lv: Node = scr.new()
	lv.name = "City"
	lv.set("debug_keys", true)
	lv.set("player", player)
	lv.set("cam", cam)
	lv.set("font", m.get("font"))
	lv.set("mobile", bool(m.get("_mobile")))
	lv.set("net", m.get("net"))
	lv.connect("exit_requested", Callable(m, "_return_to_hall"))
	m.set("level", lv)
	m.add_child(lv)
	var sp: Vector3 = lv.call("spawn_point")
	var yaw := float(lv.call("spawn_yaw"))
	player.global_position = sp
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.08, 8.0)
	await lv.call("prewarm")
	if hud != null:
		hud.call("set_compact", false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	ui.call("set_loading", "")
	var auto := OS.get_cmdline_user_args().has("--city-shot") or OS.get_cmdline_user_args().has("--city-perf")
	if bool(cam.get("capture_mouse")) and not auto:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await ui.call("fade", 0.0, 0.5)
	m.set("_switching", false)
	return lv


## 把主角摆到 p（脚下落地）、朝 yaw，镜头 pitch / zoom
func _place(lv: Node, p: Vector3, yaw: float, pitch: float, zoom: float, fly := false) -> void:
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	if fly:
		player.set("st", 2)       # Player.St.FLY
		player.global_position = p
	else:
		player.call("force_ground")
		player.global_position = Vector3(p.x, float(lv.call("floor_at", p.x, p.z)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, pitch, zoom)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))


func _shots(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var views := [
		["city_01_ref", Vector3(22, 0, 26), 0.85, -0.02, 9.0, false],
		["city_02_qfront", Vector3(10, 0, 8), 0.35, 0.10, 7.0, false],
		["city_03_east", Vector3(-20, 0, -10), -2.2, 0.02, 9.0, false],
		["city_04_air", Vector3(60, 90, 90), 0.75, -0.55, 12.0, true],
		["city_05_high", Vector3(-160, 200, 260), 2.6, -0.42, 12.0, true],
	]
	for v: Array in views:
		_place(lv, v[1], v[2], v[3], v[4], v[5])
		await _secs(1.0)
		await m.call("_shot", v[0])
	# 打塌：路口北边那栋（QFRONT 位置的楼；楼号随烘焙变，按位置找）。从路口这边看，低层四周打一圈
	var w: Node = lv.get("world")
	var d: Object = lv.get("data")
	var b := int(d.call("bid_at", -18.0, -44.0))
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var ctr := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var look_from := ctr + Vector3(40, 0, 75)
	var yaw := atan2(look_from.x - ctr.x, look_from.z - ctr.z)
	_place(lv, look_from, yaw, 0.08, 9.0)
	await _secs(0.6)
	await m.call("_shot", "city_10_before")
	var base: float = (d.get("b_base") as PackedFloat32Array)[b]
	var t0 := Time.get_ticks_msec()
	var Destruct: GDScript = load("res://scripts/destruct.gd")
	for i in 8:
		var a := float(i) / 8.0 * TAU
		var p := ctr + Vector3(cos(a) * (x1 - x0) * 0.42, base + 3.0 + float(i % 2) * 4.0, sin(a) * (z1 - z0) * 0.42)
		Destruct.call("blast", p, 8.0, 1.6, (p - ctr).normalized())
		await _frames(2)
	print("[city] 打了 8 下用 %d ms | %s" % [Time.get_ticks_msec() - t0, str(w.call("stats_text"))])
	await _frames(3)
	await m.call("_shot", "city_11_hit")
	for tt: Array in [[0.6, "city_12_fall_a"], [1.0, "city_13_fall_b"], [1.4, "city_14_fall_c"], [3.0, "city_15_after"]]:
		await _secs(float(tt[0]))
		await m.call("_shot", tt[1])
	# 再打一栋高的（中段打穿）
	_place(lv, Vector3(-40, 0, 30), 0.3, 0.12, 9.0)
	await _secs(0.4)
	var b2 := int(d.call("bid_at", -28.5, -86.5))
	var c2 := Vector3(float(box[b2 * 4] + box[b2 * 4 + 2]) * 0.5 - half, 0, float(box[b2 * 4 + 1] + box[b2 * 4 + 3]) * 0.5 - half)
	for i in 10:
		var a2 := float(i) / 10.0 * TAU
		var p2 := c2 + Vector3(cos(a2) * 14.0, 12.0 + float(i % 3) * 3.0, sin(a2) * 14.0)
		Destruct.call("blast", p2, 8.0, 1.6, Vector3(cos(a2), 0, sin(a2)))
		await _frames(1)
	await _secs(1.2)
	await m.call("_shot", "city_16_mid")
	await _secs(4.0)
	await m.call("_shot", "city_17_mid_after")
	# 12-09 晚：碎块 1 秒后消失、瓦砾堆塌完 1 秒后沉没（数一下还剩多少）+ 从天上看断口封顶
	var heaps := 0
	for ch: Node in w.get_children():
		if String(ch.name).begins_with("Rubble"):
			heaps += 1
	var deb: Node = w.get("debris")
	print("[city-debris] 塌完 5 秒后：碎块还剩 %d、瓦砾堆还剩 %d、封顶 %d" % [int(deb.get("live")), heaps,
			w.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("Cap")).size()])
	_place(lv, ctr + Vector3(0, 70, 45), 0.0, -1.0, 12.0, true)
	await _secs(1.0)
	await m.call("_shot", "city_18_stump_top")
	print("[city] 自检完 | ", str(lv.call("stats_text")).replace("\n", " | "))


func _look(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var views := [
		["1ref", Vector3(22, 0, 26), 0.85, 0.05, 9.0, false],
		["2qf", Vector3(4, 0, 6), 0.25, 0.22, 6.0, false],
		["3st", Vector3(-30, 0, -6), -2.0, 0.08, 7.0, false],
		["4air", Vector3(60, 70, 90), 0.75, -0.45, 12.0, true],
	]
	# 再挑两栋路边的小楼（店铺 / 实墙开窗），站在马路上正对着它的一楼拍：看店面、招牌、楼脚
	var d: Object = lv.get("data")
	for want: Array in [["5shop", Vector2(-70, -40), 3], ["6shop", Vector2(60, -90), 1], ["7shop", Vector2(-40, 70), 2]]:
		var fv := _face_view(d, want[1], want[2])
		if not fv.is_empty():
			views.append([want[0], fv[0], fv[1], 0.18, 5.5, false])
	for v: Array in views:
		_place(lv, v[1], v[2], v[3], v[4], v[5])
		await _secs(0.8)
		await m.call("_shot", "look_%s_%s" % [tag, v[0]])


## 离 near 最近的一栋样式为 style、高 10~40 米的楼，找它哪一面外面 14 米是马路，返回 [站的位置, 朝向]
func _face_view(d: Object, near: Vector2, style: int) -> Array:
	var half: int = d.get("half")
	var n: int = d.get("n")
	var box: PackedInt32Array = d.get("b_box")
	var st: PackedByteArray = d.get("b_style")
	var top: PackedFloat32Array = d.get("b_top")
	var base: PackedFloat32Array = d.get("b_base")
	var gr: PackedByteArray = d.get("ground")
	var cnt: int = d.get("count")
	var best := -1
	var bd := INF
	for b in range(1, cnt):
		if int(st[b]) != style:
			continue
		var h := top[b] - base[b]
		if h < 10.0 or h > 40.0:
			continue
		var c := Vector2(float(box[b * 4] + box[b * 4 + 2]) * 0.5 - half, float(box[b * 4 + 1] + box[b * 4 + 3]) * 0.5 - half)
		var dd := c.distance_to(near)
		if dd >= bd:
			continue
		# 四面找马路
		var ok := false
		for side in 4:
			var pp := _side_pt(box, b, half, side, 14.0)
			var ix := int(pp.x) + half
			var iz := int(pp.y) + half
			if ix >= 0 and iz >= 0 and ix < n and iz < n and gr[(iz * n + ix) * 4 + 1] > 200:
				ok = true
		if ok:
			bd = dd
			best = b
	if best < 0:
		return []
	for side in 4:
		var pp := _side_pt(box, best, half, side, 14.0)
		var ix := int(pp.x) + half
		var iz := int(pp.y) + half
		if ix >= 0 and iz >= 0 and ix < n and iz < n and gr[(iz * n + ix) * 4 + 1] > 200:
			var yaw := [0.0, PI, PI * 0.5, -PI * 0.5][side] as float
			print("[city-look] 楼 %d 样式 %d 站 %s" % [best, style, str(pp)])
			return [Vector3(pp.x, 0, pp.y), yaw]
	return []


## 楼的包围盒某一面（0 南 +z、1 北 -z、2 东 +x、3 西 -x）正中往外 off 米
func _side_pt(box: PackedInt32Array, b: int, half: int, side: int, off: float) -> Vector2:
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	match side:
		0: return Vector2((x0 + x1) * 0.5, z1 + off)
		1: return Vector2((x0 + x1) * 0.5, z0 - off)
		2: return Vector2(x1 + off, (z0 + z1) * 0.5)
	return Vector2(x0 - off, (z0 + z1) * 0.5)


## 各类网格的三角形数（× 实例数），找大头用
func _tri_report(lv: Node) -> void:
	var sums := {}
	for n: Node in lv.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var inst := 1
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm != null:
				mesh = mm.mesh
				inst = mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		if mesh == null:
			continue
		var tris := 0
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var ix: Variant = arr[Mesh.ARRAY_INDEX]
			if ix != null and (ix as PackedInt32Array).size() > 0:
				tris += (ix as PackedInt32Array).size() / 3
			else:
				tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var key := String(n.name).left(3) if n is MeshInstance3D else String(n.name)
		sums[key] = int(sums.get(key, 0)) + tris * inst
	var keys := sums.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(sums[a]) > int(sums[b]))
	for k: String in keys.slice(0, 14):
		print("[city-tris] %s %d" % [k, sums[k]])


func _perf(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	if OS.get_cmdline_user_args().has("--perf-high"):
		_place(lv, Vector3(-160, 200, 260), 2.6, -0.42, 12.0, true)     # 高空俯瞰（外圈全进画面）
	else:
		_place(lv, Vector3(22, 0, 26), 0.85, -0.02, 9.0)
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await _secs(1.5)
	var gpu := 0.0
	var cpu_r := 0.0
	var proc := 0.0
	var n := 0
	var acc := 0.0
	var worst := 0.0
	var a := 0.0
	while a < 4.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		a += dt
		n += 1
		acc += dt
		worst = maxf(worst, dt)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		cpu_r += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu()
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	print("[city-perf] 静止：GPU %.2f ms / 渲染 CPU %.2f ms / 脚本 process %.2f ms" % [gpu / n, cpu_r / n, proc / n])
	print("[city-perf] 静止：平均 %.2f ms（%.0f fps）、最慢 %.1f ms、绘制调用 %d、图元 %d" % [acc / n * 1000.0, n / acc, worst * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if OS.get_cmdline_user_args().has("--static-only"):
		_tri_report(lv)
		return
	var Destruct: GDScript = load("res://scripts/destruct.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	n = 0
	acc = 0.0
	worst = 0.0
	a = 0.0
	var hits := 0
	while a < 8.0:
		if hits < 30 and n % 6 == 0:
			var p := Vector3(rng.randf_range(-90, 90), rng.randf_range(2, 20), rng.randf_range(-90, 90))
			Destruct.call("blast", p, 8.0, 1.5, Vector3.ZERO)
			hits += 1
		await get_tree().process_frame
		var dt := get_process_delta_time()
		a += dt
		n += 1
		acc += dt
		worst = maxf(worst, dt)
	print("[city-perf] 连打 30 下（带坍塌）：平均 %.2f ms、最慢 %.1f ms | %s" % [acc / n * 1000.0, worst * 1000.0, str(lv.call("stats_text")).replace("\n", " | ")])


# ---------- 正式入口自检（--city-entry） ----------

func _entry_test() -> void:
	var player: Node3D = m.get("player")
	var hub: Node = m.get("hub")
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var idx := -1
	for i in P.PLANETS.size():
		if String(P.PLANETS[i]["id"]) == "city":
			idx = i
	var realm := int((load("res://scripts/raid_profile.gd") as GDScript).call("realm"))
	var lock := str(m.call("hard_level_lock", "city"))
	print("[city-entry] 星球表第 %d 颗是涩谷 · 存档境界 %d · 锁=「%s」" % [idx, realm, lock])
	if realm < 3:
		var ok := bool(m.call("enter_from_sky", "city"))
		print("[city-entry] %s 境界不够进不去：enter_from_sky=%s（应 false）、锁提示非空=%s" % ["OK " if not ok and lock != "" else "BAD", ok, lock != ""])
		return
	if idx < 0 or hub == null:
		print("[city-entry] BAD 没有涩谷星球 / 主城")
		return
	await _secs(1.0)
	var pd: Dictionary = P.PLANETS[idx]
	var c: Vector3 = pd["pos"]
	var r := float(pd["r"])
	# 放在星球正下方、离表面 60 米：星球那边的跳跃检测（JUMP_D 以内）该接手
	player.set("velocity", Vector3.ZERO)
	player.global_position = c - Vector3(0.0, r + 60.0, 0.0)
	var t := 0.0
	var jumped := false
	while t < 25.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		player.global_position = player.global_position.move_toward(c, get_process_delta_time() * 25.0) if not jumped else player.global_position
		if bool(m.get("_switching")):
			jumped = true
		var lv0: Variant = m.get("level")
		if lv0 != null and is_instance_valid(lv0) and str((lv0 as Node).name) == "City" and not bool(m.get("_switching")):
			break
	var lv: Variant = m.get("level")
	var inside: bool = lv != null and is_instance_valid(lv) and str((lv as Node).name) == "City"
	print("[city-entry] %s 飞近涩谷星球 → 空间跳跃进图：跳了=%s 进了=%s 用时 %.1fs" % ["OK " if inside else "BAD", jumped, inside, t])
	if not inside:
		return
	await _secs(2.5)
	await _snap("city_entry_arrive")
	await _secs(4.0)
	print("[city-entry] 落地：主角 %s · 关卡 %s" % [player.global_position, str((lv as Node).call("stats_text")).replace("
", " | ")])
	await _snap("city_entry_ground")
	# 回主城：飞到 EXIT_Y 以上
	var ey := float((lv as Node).get("EXIT_Y")) if (lv as Node).get("EXIT_Y") != null else 360.0
	player.global_position = Vector3(player.global_position.x, ey - 40.0, player.global_position.z)
	await _secs(0.6)
	await _snap("city_entry_exit_hint")
	player.global_position = Vector3(player.global_position.x, ey + 8.0, player.global_position.z)
	t = 0.0
	while t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if m.get("level") == null and not bool(m.get("_switching")):
			break
	var back: bool = m.get("level") == null and hub != null and bool(hub.get("active"))
	print("[city-entry] %s 飞到 %.0f 米以上回主城：回到了=%s 用时 %.1fs 主角 %s" % ["OK " if back else "BAD", ey, back, t, player.global_position])
	await _secs(1.5)
	await _snap("city_entry_back")


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/%s.jpg" % tag), 0.85)
	print("[shot] ", tag)
