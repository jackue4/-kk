extends Node
## 涩谷全向十字路口关卡的入口。**不改 main.gd**：单独一个场景 scripts/city/city_test.tscn（= 主场景 + 这个节点），
## `Godot --path . res://scripts/city/city_test.tscn` 启动：正常开机到主城后，这里把人送进涩谷（照 main.gd 的 _enter_level 做一遍）。
## 自检：
##   `-- --city-shot`  几个机位各拍一张（_shots/preview/city_*.jpg），再找路口边一栋楼打塌、按时间拍几张，打印统计，拍完退出
##   `-- --city-perf`  原地站 4 秒量帧时间，再连着打 20 下、塌两栋，量最慢的一帧，打印后退出
##   `-- --city-look [--tag=名]`  只拍画面对照用的四个机位（_shots/preview/look_<名>_*.jpg），调光照用
##   `-- --city-stats` 一直显示统计（J 键开关）
##   `-- --dk-shot` / `-- --dk-bench` / `-- --city-debris`：楼的破坏（DK）自检 / 压测（2026-12-10 DK-01，见 city_dk_test.gd）
##   `-- --city-loop`  循环世界（12-09 晚）：查接缝两边的地形 / 楼 / 路对得上，地上走、空中飞、斜穿角各过一次接缝，
##       数折回次数 / 撞墙 / 位置跳变 / 高度跳变，拍几张接缝的画面（_shots/preview/loop_*.jpg），打印 [city-loop] 后退出
##   `-- --city-perf --perf-at=x,y,z,yaw,pitch`  在指定机位量（y > 0 = 悬空）
##   `-- --city-entry [--max-lv] [--touch]`（正常主场景启动，main.gd 自检表接到这里；网页探针页同样参数）  走正式入口（2026-12-09 接进游戏：主城头顶第 5 颗星球、元婴进）：不带 --max-lv 查境界锁（应进不去），
##       带 --max-lv 把人放到涩谷星球边上等空间跳跃进图，拍到达画面，再飞到 EXIT_Y 以上看回没回主城；打印 [city-entry] 各项后退出
##   `-- --city-web-perf [--max-lv] [--cwp-…]`（PF-50，main.gd 自检表接到这里）  网页测量模式：正式入口进图，三机位 / 连打塌楼 / Boss 各段
##       打印 `PFCITY <段名> {json}` 并写 window.__pfCity，跑完**不退出**（桌面加 --cwp-quit 退出）；参数见文件末尾那一节

var m: Node

const LEVEL := "res://scripts/city/city_level.gd"


func _ready() -> void:
	# --city-entry 由 main.gd 的自检表另建一个本节点来跑（网页版不能在命令行指定场景）；city_test.tscn 里这个就别再跑一遍
	# --city-web-perf（PF-50）同理：也由自检表建节点
	var ua := OS.get_cmdline_user_args()
	if (ua.has("--city-entry") or ua.has("--city-web-perf")) and name == "CityBoot":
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
	if OS.get_cmdline_user_args().has("--city-web-perf"):
		# PF-50 网页测量模式：自己等开机、自己进图，跑完不退出（见文件末尾）
		await _web_perf()
		return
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
	if args.has("--city-entry") and not args.has("--city-go"):      # 加 `--city-go`：借主场景自检表的入口直接进涩谷、往下跑别的自检（网页版压测用）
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
	elif args.has("--city-debris"):       # 碎块 1 秒消失、瓦砾堆不留、断口封顶（city_dk_test.gd）
		await (load("res://scripts/city/city_dk_test.gd") as GDScript).call("debris", lv, m, _place)
		get_tree().quit()
	elif args.has("--dk-shot"):            # DK-01 画面自检（city_dk_test.gd 文件头）
		await (load("res://scripts/city/city_dk_test.gd") as GDScript).call("shot", lv, m)
		get_tree().quit()
	elif args.has("--dk-bench"):
		await (load("res://scripts/city/city_dk_test.gd") as GDScript).call("bench", lv, m)
		get_tree().quit()
	elif args.has("--city-loop"):
		await _loop_test(lv)
		get_tree().quit()
	elif args.has("--co-shot") or args.has("--co-test") or args.has("--co-perf") or args.has("--co-ride"):      # CO-01 涩谷海岸：截图 / 自检 / 性能 / 乘车（_tasks/city_coast/co_boot.gd）
		await (load("res://_tasks/city_coast/co_boot.gd") as GDScript).call("run", lv, m, _place)
		get_tree().quit()
	elif args.has("--ce-shot") or args.has("--ce-test") or args.has("--ce-perf"):      # CE-01 涩谷外圈分区：截图 / 自检 / 性能（_tasks/city_ext/ce_boot.gd）
		await (load("res://_tasks/city_ext/ce_boot.gd") as GDScript).call("run", lv, m, _place)
		get_tree().quit()
	elif args.has("--mc-shot") or args.has("--mc-test") or args.has("--mc-perf"):      # MC-01 樱丘街区：截图 / 自检 / 性能（_tasks/city_machi/mc_boot.gd）
		await (load("res://_tasks/city_machi/mc_boot.gd") as GDScript).call("run", lv, m, _place)
		get_tree().quit()
	elif args.has("--tod-shot") or args.has("--tod-gm-test") or args.has("--tod-test") or args.has("--tod-perf"):      # 统一时间（12-16）：各钟点截图 / 跳变自检 / 性能（_tasks/city_tod/tod_boot.gd）
		await (load("res://_tasks/city_tod/tod_boot.gd") as GDScript).call("run", lv, m, _place)
		get_tree().quit()
	elif args.has("--dk-line"):           # 下落副本四边形跨楼边界的复现 / 回归（网格拉长线那个 bug）
		await (load("res://scripts/city/city_dk_test.gd") as GDScript).call("line", lv, m)
		get_tree().quit()
	elif args.has("--pk-audit"):          # PK-01 画面开销审计：压测同一个机位，逐项开关量 GPU（scripts/perf_kit/pk_audit.gd）
		await (load("res://scripts/city/city_dk_test.gd") as GDScript).call("audit", lv, m)
		get_tree().quit()


## `-- --city-loop`：见文件头
func _loop_test(lv: Node) -> void:
	var d: Object = lv.get("data")
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	var P := float(lv.call("period"))
	var H := P * 0.5
	print("[city-loop] 周期 %.0f 米" % P)
	if P <= 0.0:
		print("[city-loop] FAIL 数据没有 period")
		return
	# 1) 接缝两边：地形高差、楼（接缝两边 12 米内不该有楼）、路面覆盖
	var dh_max := 0.0
	var bld := 0
	var road_x := 0
	var n_s := 0
	var z := -H
	while z < H:
		# 东西接缝（x = ±H）
		dh_max = maxf(dh_max, absf(float(d.call("height", H - 0.5, z)) - float(d.call("height", -H + 0.5, z))))
		# 南北接缝（z = ±H）
		dh_max = maxf(dh_max, absf(float(d.call("height", z, H - 0.5)) - float(d.call("height", z, -H + 0.5))))
		for off: float in [-11.0, -5.0, 5.0, 11.0]:
			if int(d.call("bid_at", H + off, z)) != 0:
				bld += 1
			if int(d.call("bid_at", z, H + off)) != 0:
				bld += 1
		if float(d.call("road_cov", H - 2.0, z)) > 0.5 and float(d.call("road_cov", -H + 2.0, z)) > 0.5:
			road_x += 1
		n_s += 1
		z += 4.0
	print("[city-loop] 接缝两边：地形最大高差 %.3f 米、接缝 ±11 米内楼像素 %d、两边都是路面 %d/%d 处" % [dh_max, bld, road_x, n_s])
	var hits := [0]
	lv.connect("wrapped", func(_o: Vector3) -> void: hits[0] += 1)
	# 2) 三趟：地上往东走过 x 接缝、空中往北飞过 z 接缝、空中斜穿角
	var runs := [
		["walk_e", Vector3(H - 40.0, 0.0, 0.0), -PI * 0.5, false, 9.0],
		["fly_n", Vector3(480.0, 60.0, -H + 60.0), 0.0, true, 6.0],
		["fly_corner", Vector3(H - 50.0, 90.0, H - 50.0), -PI * 0.75, true, 7.0],
		["walk_w", Vector3(-H + 40.0, 0.0, 120.0), PI * 0.5, false, 9.0],
	]
	var player: Node3D = m.get("player")
	for r: Array in runs:
		var tag: String = r[0]
		_place(lv, r[1], float(r[2]), -0.12 if not bool(r[3]) else -0.2, 8.0, bool(r[3]))
		await _secs(0.4)
		var w0 := int(lv.get("wraps"))
		var b0 := int(lv.get("wall_bumps"))
		var h0 := int(hits[0])
		var prev := player.global_position
		var jumps := 0
		var dy_max := 0.0
		var travel := 0.0
		var shot := false
		var a := 0.0
		Input.action_press("move_forward")
		while a < float(r[4]):
			await get_tree().process_frame
			var dt := get_process_delta_time()
			a += dt
			var q := player.global_position
			var mv := q - prev
			# 折回的那一帧：去掉 ±P 再比
			mv.x = wrapf(mv.x, -H, H)
			mv.z = wrapf(mv.z, -H, H)
			var hv := Vector2(mv.x, mv.z).length()
			var vel: Vector3 = player.get("velocity")
			if hv > Vector2(vel.x, vel.z).length() * dt * 1.8 + 3.0:
				jumps += 1
			if not bool(r[3]):
				dy_max = maxf(dy_max, absf(mv.y))
			travel += hv
			prev = q
			if not shot and int(lv.get("wraps")) > w0 and a > 0.0:
				shot = true
				await _secs(0.25)
				await _snap("loop_%s_after" % tag)
				prev = player.global_position
		Input.action_release("move_forward")
		print("[city-loop] %s：走了 %.0f 米、折回 %d 次（信号 %d）、撞墙 %d、位置跳变 %d、地上单帧高差最大 %.2f 米、终点 %s" % [
			tag, travel, int(lv.get("wraps")) - w0, int(hits[0]) - h0, int(lv.get("wall_bumps")) - b0, jumps, dy_max, str(player.global_position.snapped(Vector3.ONE))])
	# 3) 接缝的画面：站在接缝上顺着路看过去、高空看接缝的角
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var views := [
		["seam_road", Vector3(H - 6.0, 0.0, 0.0), -PI * 0.5, 0.02, 8.0, false],
		["seam_back", Vector3(-H + 6.0, 0.0, 0.0), PI * 0.5, 0.02, 8.0, false],
		["seam_ave", Vector3(H - 3.0, 0.0, 300.0), PI, 0.04, 8.0, false],
		["corner_high", Vector3(H - 160.0, 220.0, H - 160.0), -PI * 0.75, -0.55, 14.0, true],
		["edge_far", Vector3(H - 80.0, 300.0, 0.0), -PI * 0.5, -0.32, 14.0, true],
	]
	for v: Array in views:
		_place(lv, v[1], v[2], v[3], v[4], v[5])
		await _secs(1.2)
		await _snap("loop_%s" % v[0])
	print("[city-loop] 总计：折回 %d 次、撞墙 %d、顶头 %d" % [int(lv.get("wraps")), int(lv.get("wall_bumps")), int(lv.get("ceil_bumps"))])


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
	print("[city] 打了 8 下用 %d ms | %s" % [Time.get_ticks_msec() - t0, str(lv.call("stats_text"))])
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
	# 12-09 晚：碎块 1 秒后消失、瓦砾堆塌完 1 秒后沉没（数一下还剩多少）+ 从天上看断口封顶（DK 自己重排出断面）
	var heaps := 0
	for ch: Node in w.get_children():
		if String(ch.name).begins_with("Rubble"):
			heaps += 1
	var deb: Node = w.get("debris")
	var dk_deb: Node = (lv.get("dk") as Node).get("debris")
	print("[city-debris] 塌完 5 秒后：楼的碎块还剩 %d、街景碎块还剩 %d、瓦砾堆还剩 %d" % [int(dk_deb.call("live_chips")), int(deb.get("live")), heaps])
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
	views.append(["8sky", Vector3(22, 0, 26), 0.85, 0.42, 9.0, false])       # 抬头看天（12-15 夜空 / 流星）；放最后，前面几个机位的画面不受它影响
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
	var at := ""
	for a0: String in OS.get_cmdline_user_args():
		if a0.begins_with("--perf-at="):
			at = a0.get_slice("=", 1)
	if at != "":
		var f := at.split_floats(",")
		_place(lv, Vector3(f[0], f[1], f[2]), f[3], f[4], 10.0, f[1] > 0.0)
		print("[city-perf] 机位 ", at)
	elif OS.get_cmdline_user_args().has("--perf-high"):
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
	var max_hits := 30
	var spread := 90.0
	for a1: String in OS.get_cmdline_user_args():
		if a1.begins_with("--perf-hits="):           # 打多少下（默认 30）；打得多就铺开一点、多打几秒（Boss 战那种整片街区打烂）
			max_hits = int(a1.get_slice("=", 1))
			spread = clampf(90.0 + float(max_hits - 30) * 0.8, 90.0, 200.0)
	var t_end := 8.0 + float(maxi(max_hits - 30, 0)) / 10.0
	while a < t_end or hits < max_hits:          # 打满 max_hits 下（以前按时间截，帧率低就少打，前后对照的破坏量对不上）
		if hits < max_hits and n % 6 == 0:
			var p := Vector3(rng.randf_range(-spread, spread), rng.randf_range(2, 20), rng.randf_range(-spread, spread))
			Destruct.call("blast", p, 8.0, 1.5, Vector3.ZERO)
			hits += 1
		await get_tree().process_frame
		var dt := get_process_delta_time()
		a += dt
		n += 1
		acc += dt
		worst = maxf(worst, dt)
	print("[city-perf] 连打 %d 下（带坍塌）：平均 %.2f ms、最慢 %.1f ms | %s" % [hits, acc / n * 1000.0, worst * 1000.0, str(lv.call("stats_text")).replace("\n", " | ")])
	# 打完以后：等塌完、DK 积压做完，再静止量一次（打烂的楼换成体素以后的帧）
	await _secs(7.0)
	# DK 积压清空、没有在塌的楼了再量（积压多时 7 秒不一定做得完，量到的是半成品）
	var dkt: GDScript = load("res://scripts/city/city_dk_test.gd")
	var tq := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tq < 40000:
		if bool(dkt.call("idle", lv)):
			break
		await get_tree().process_frame
	print("[city-perf] 打完等 DK 积压排空：%.1f 秒" % ((Time.get_ticks_msec() - tq) / 1000.0))
	await _secs(0.5)
	n = 0
	acc = 0.0
	worst = 0.0
	a = 0.0
	var gpu2 := 0.0
	var cpu2 := 0.0
	while a < 4.0:
		await get_tree().process_frame
		var dt2 := get_process_delta_time()
		a += dt2
		n += 1
		acc += dt2
		worst = maxf(worst, dt2)
		gpu2 += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		cpu2 += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu()
	print("[city-perf] 打完静止：平均 %.2f ms（%.0f fps）、最慢 %.1f ms、GPU %.2f ms、渲染 CPU %.2f ms、绘制调用 %d、图元 %d | %s" % [acc / n * 1000.0, n / acc, worst * 1000.0, gpu2 / n, cpu2 / n,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), str(lv.call("stats_text")).replace("\n", " | ")])
	# `--perf-shot=名`：打完拍几张（原机位 + 高空俯瞰打烂的那片），前后对照用（_shots/preview/perf_<名>_*.jpg）
	for a2: String in OS.get_cmdline_user_args():
		if a2.begins_with("--perf-shot="):
			var tag := a2.get_slice("=", 1)
			await m.call("_shot", "perf_%s_eye" % tag)
			_place(lv, Vector3(-40, 150, 120), 0.0, -0.75, 14.0, true)
			await _secs(1.0)
			await m.call("_shot", "perf_%s_top" % tag)
			_place(lv, Vector3(60, 40, -60), 2.4, -0.3, 10.0, true)
			await _secs(1.0)
			await m.call("_shot", "perf_%s_mid" % tag)
			_place(lv, Vector3(0, 25, 70), 0.0, -0.3, 10.0, true)
			await _secs(1.0)
			await m.call("_shot", "perf_%s_near" % tag)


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
	# 网页版没法单独起 city_test.tscn：探针参数加 --city-loop 就在正式入口进来以后顺便跑循环世界那套
	if OS.get_cmdline_user_args().has("--city-loop"):
		await _loop_test(lv as Node)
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


# ---------- 网页测量模式（--city-web-perf，PF-50） ----------
## 网页版只能经 GODOT_CONFIG.args 传参、走 main.gd 自检表进图；--city-entry / --city-perf 跑完就 quit()，退出时又会碰上
## R-39 的网页音频报错，网页上拿不到涩谷的帧数据。这一套按固定脚本跑完**不退出**，停在原地等探针关页
## （_tasks/web_probe/city_web_probe.py）。桌面原生同一参数也能跑（对照用），加 --cwp-quit 跑完退出。
## 参数（都在 `--` 之后）：
##   --city-web-perf      开这套测量（main.gd 自检表建本节点；city_test.tscn 启动也行）
##   --cwp-sky            走主城星球空间跳跃进图（要境界够，配 --max-lv）；缺省走 main._enter_level 的黑幕淡出（与 PF-55 探针同口径）
##   --cwp-secs=4         每个机位采样秒数        --cwp-settle=1.5   机位摆好后先等几秒再采
##   --cwp-no-boss        不跑 Boss 段            --cwp-boss-sec=30  Boss 开打后（不含登场演出）采几秒
##   --cwp-quit           跑完退出（只给桌面对照；网页别加）
## 每段打印一行 `PFCITY <段名> {json}`，网页上同时追加进 window.__pfCity = {segs: [...], by: {段名: 记录}, done: bool}。
## 段顺序：boot → entry → ready → view_far → view_mid → view_near → destruct → boss → done。字段见任务卡 PF-50 报告。
## 只读关卡 / DK / 导演的现成字段（load_timings、enter_marks、DK 的 stats），不改它们的逻辑；只把 Boss 导演的
## auto 关掉（免得进图 7 秒后自动开打搅乱机位读数），Boss 段再手动 start()。

## [段名, 位置, yaw, pitch, 镜头距离, 悬空]
const WP_VIEWS := [
	["view_far", Vector3(-160, 200, 260), 2.6, -0.42, 12.0, true],     # 高空俯瞰，外圈全进画面（同 --perf-high）
	["view_mid", Vector3(60, 90, 90), 0.75, -0.55, 12.0, true],        # 路口上空斜看（同 --city-shot 的 city_04_air）
	["view_near", Vector3(22, 0, 26), 0.85, -0.02, 9.0, false],        # 出生点地面平视（同 --city-perf 缺省机位）
]
## 连打 20 下的定点：原 PF-53a 破坏基准的前 20 个点，都是能拆的核心楼，打在楼顶往下 2 米
const WP_HITS: Array[Vector2i] = [
	Vector2i(-77, -59), Vector2i(-34, -105), Vector2i(34, -83), Vector2i(107, -42), Vector2i(90, -9),
	Vector2i(72, 58), Vector2i(43, 83), Vector2i(-20, 81), Vector2i(-60, 65), Vector2i(-100, 20),
	Vector2i(-124, -33), Vector2i(-153, -69), Vector2i(-79, -142), Vector2i(36, -145), Vector2i(122, -135),
	Vector2i(146, -61), Vector2i(167, 45), Vector2i(98, 116), Vector2i(-72, 124), Vector2i(-68, -42),
]
## 塌两栋：原 PF-53a 的受控坍塌楼（前两栋可用的），楼脚打一圈让它塌
const WP_FALLS: Array[Vector2i] = [Vector2i(-18, -44), Vector2i(-49, 47), Vector2i(34, -83)]
## DK 的统计里看增量的几项（scripts/destruct_kit/dk_world.gd 的 stats）
const WP_DK_KEYS: Array[String] = ["blasts", "hit", "processed", "meshed", "collapses", "collapse_inst"]

var _wp_t0_us := 0
var _wp_prev_us := 0
var _wp_phase := ""
var _wp_cov_prev := false
var _wp_entry_ft := PackedFloat64Array()
var _wp_black := PackedFloat64Array()
var _wp_black_from := 0
var _wp_black_to := 0
var _wp_rec := false
var _wp_measure := false
var _wp_rec_t0 := 0
var _wp_ft := PackedFloat64Array()
var _wp_dc := PackedFloat64Array()
var _wp_pr := PackedFloat64Array()
var _wp_gpu := 0.0
var _wp_rcpu := 0.0
var _wp_proc := 0.0
var _wp_phys := 0.0
var _wp_heal: Player = null
var _wp_vp := RID()
var _wp_names: Array[String] = []


func _web_perf() -> void:
	# main.gd 自检表每个开关各建一个本节点：同时带了 --city-entry 也只跑一份
	var root := get_tree().root
	if root.has_meta("pf_city_web_perf"):
		return
	root.set_meta("pf_city_web_perf", true)
	if m == null:
		m = get_parent()
	var args := OS.get_cmdline_user_args()
	_wp_t0_us = Time.get_ticks_usec()
	# 常驻逐帧回调：黑场判定、分段采样、Boss 段回满血都在这里（每帧几次比较，稳态可忽略）
	get_tree().process_frame.connect(_wp_tick)

	# 1) 开机：遮罩揭开、载入字清空、不在切场、没有关卡，至少 1.2 s（网页 / 手机档有开机预热；口径同 pf55c 探针）
	var dl := Time.get_ticks_msec() + 300000
	var boot_ok := false
	while Time.get_ticks_msec() < dl:
		await get_tree().process_frame
		if Time.get_ticks_usec() - _wp_t0_us >= 1200000 and m.get("player") != null and m.get("level_ui") != null \
				and not bool(m.get("_switching")) and m.get("level") == null and _wp_shade() <= 0.001 and _wp_loading().is_empty():
			boot_ok = true
			break
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var vs := get_viewport().get_visible_rect().size
	_wp_emit("boot", {"ok": boot_ok, "wait_ms": _wp_r(float(Time.get_ticks_usec() - _wp_t0_us) / 1000.0),
		"web": OS.has_feature("web"), "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "vendor": RenderingServer.get_video_adapter_vendor(),
		"godot": str(Engine.get_version_info().get("string", "")), "mobile": bool(m.get("_mobile")), "touch": bool(m.get("_touch")),
		"boot_warm": bool(m.get("_warm")), "viewport": [vs.x, vs.y], "window": DisplayServer.window_get_size(),
		"args": Array(args), "mem": _wp_mem()})
	if not boot_ok:
		_wp_finish(false, "开机 300 s 没就绪")
		return

	# 2) 进图：黑场时长（遮罩 / 隧道盖满且有载入字的帧，含盖上和揭开的那两帧）、切场总时长
	var sky := args.has("--cwp-sky")
	var note := ""
	var planet := Vector3.ZERO
	if sky:
		var lock := str(m.call("hard_level_lock", "city"))
		var P: GDScript = load("res://scripts/hub_planets.gd")
		var idx := -1
		for i in P.PLANETS.size():
			if String(P.PLANETS[i]["id"]) == "city":
				idx = i
		if lock != "" or idx < 0 or m.get("hub") == null:
			sky = false
			note = "星球入口不可用（锁=「%s」、星球序号 %d），改走黑幕入口；要走星球加 --max-lv" % [lock, idx]
		else:
			var pd: Dictionary = P.PLANETS[idx]
			planet = pd["pos"]
			var pl0: Node3D = m.get("player")
			pl0.set("velocity", Vector3.ZERO)
			pl0.global_position = planet - Vector3(0.0, float(pd["r"]) + 60.0, 0.0)
	_wp_phase = "entry"
	var t_trig := Time.get_ticks_usec()
	if not sky:
		(m.get("level_ui") as Node).set("mode", "solo")      # 单人：桌面上别去开局域网匹配
		m.call("_enter_level", "city")
	var lv: Node = null
	var t_switch := 0
	dl = Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < dl:
		await get_tree().process_frame
		var sw := bool(m.get("_switching"))
		if t_switch == 0 and sw:
			t_switch = Time.get_ticks_usec()
		if sky and t_switch == 0:
			var pl1: Node3D = m.get("player")
			pl1.global_position = pl1.global_position.move_toward(planet, get_process_delta_time() * 25.0)
		var lv0: Variant = m.get("level")
		if lv0 != null and is_instance_valid(lv0):
			var dir0 := (lv0 as Node).get_node_or_null("CityBoss")
			if dir0 != null:
				dir0.set("auto", false)
			if str((lv0 as Node).name) == "City" and not sw and t_switch > 0:
				lv = lv0
				break
	var t_done := Time.get_ticks_usec()
	_wp_phase = ""
	_wp_emit("entry", {"ok": lv != null, "path": "sky" if sky else "fade", "note": note,
		"black_ms": _wp_r(float(_wp_black_to - _wp_black_from) / 1000.0) if _wp_black_from > 0 else 0.0,
		"black_start_after_trigger_ms": _wp_r(float(_wp_black_from - t_trig) / 1000.0) if _wp_black_from > 0 else -1.0,
		"black_frames": _wp_fstats(_wp_black),
		"trigger_to_switch_ms": _wp_r(float(t_switch - t_trig) / 1000.0) if t_switch > 0 else -1.0,
		"trigger_to_playable_ms": _wp_r(float(t_done - t_trig) / 1000.0),
		"entry_frames": _wp_fstats(_wp_entry_ft), "mem": _wp_mem()})
	if lv == null:
		_wp_finish(false, "180 s 内没进涩谷")
		return

	# 3) _ready 各分段：只读 city_level 的 load_timings 和 main 的 enter_marks
	_wp_emit("ready", _wp_ready_seg(lv, t_trig))
	cam = m.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 4) 远 / 中 / 近三机位
	_wp_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_wp_vp, true)
	var secs := _wp_argf("--cwp-secs=", 4.0)
	var settle := _wp_argf("--cwp-settle=", 1.5)
	for v: Array in WP_VIEWS:
		_place(lv, v[1], float(v[2]), float(v[3]), float(v[4]), bool(v[5]))
		await _wp_wait(settle)
		_wp_begin(true)
		await _wp_wait(secs)
		var d := _wp_end()
		d["pos"] = v[1]
		d["yaw"] = v[2]
		d["pitch"] = v[3]
		d["fly"] = v[5]
		_wp_emit(String(v[0]), d)
	RenderingServer.viewport_set_measure_render_time(_wp_vp, false)

	# 5) 连打 20 下、塌两栋
	_wp_emit("destruct", await _wp_destruct(lv))

	# 6) Boss（可选）
	if args.has("--cwp-no-boss"):
		_wp_emit("boss", {"ok": false, "skipped": true})
	else:
		_wp_emit("boss", await _wp_boss(lv))
	_wp_finish(true, "")


func _wp_finish(ok: bool, reason: String) -> void:
	_wp_emit("done", {"ok": ok, "reason": reason, "segs": _wp_names.duplicate(), "total_ms": _wp_r(float(Time.get_ticks_usec() - _wp_t0_us) / 1000.0),
		"mem": _wp_mem(), "quit": OS.get_cmdline_user_args().has("--cwp-quit")})
	if OS.get_cmdline_user_args().has("--cwp-quit"):
		get_tree().quit(0 if ok else 1)
	# 网页：不退出，停在原地等探针关页（退出会触发 R-39 的网页音频报错）


func _wp_tick() -> void:
	var now := Time.get_ticks_usec()
	var first := _wp_prev_us == 0
	var ms := float(now - _wp_prev_us) / 1000.0
	_wp_prev_us = now
	if _wp_heal != null and is_instance_valid(_wp_heal) and not _wp_heal.dead:
		_wp_heal.melee.hp = _wp_heal.melee.HP_MAX
		_wp_heal.mp = _wp_heal.mp_max()
	if first:
		return
	if _wp_phase == "entry":
		var cov := _wp_covered()
		_wp_entry_ft.append(ms)
		if cov or _wp_cov_prev:
			_wp_black.append(ms)
			if _wp_black_from == 0:
				_wp_black_from = now - int(ms * 1000.0)
			_wp_black_to = now
		_wp_cov_prev = cov
	if not _wp_rec:
		return
	_wp_ft.append(ms)
	_wp_dc.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	_wp_pr.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	if _wp_measure:
		_wp_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_wp_vp)
		_wp_rcpu += RenderingServer.viewport_get_measured_render_time_cpu(_wp_vp) + RenderingServer.get_frame_setup_time_cpu()
		_wp_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_wp_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0


func _wp_begin(measure: bool) -> void:
	_wp_ft = PackedFloat64Array()
	_wp_dc = PackedFloat64Array()
	_wp_pr = PackedFloat64Array()
	_wp_gpu = 0.0
	_wp_rcpu = 0.0
	_wp_proc = 0.0
	_wp_phys = 0.0
	_wp_measure = measure
	_wp_rec_t0 = Time.get_ticks_usec()
	_wp_rec = true


func _wp_end() -> Dictionary:
	_wp_rec = false
	var n := _wp_ft.size()
	var d := {"secs": _wp_r(float(Time.get_ticks_usec() - _wp_rec_t0) / 1000000.0), "frames": _wp_fstats(_wp_ft),
		"draw_calls": _wp_am(_wp_dc), "primitives": _wp_am(_wp_pr)}
	if _wp_measure and n > 0:
		d["gpu_ms"] = _wp_r(_wp_gpu / n)
		d["render_cpu_ms"] = _wp_r(_wp_rcpu / n)
		d["process_ms"] = _wp_r(_wp_proc / n)
		d["physics_ms"] = _wp_r(_wp_phys / n)
	d["mem"] = _wp_mem()
	return d


func _wp_wait(sec: float) -> void:
	var end := Time.get_ticks_usec() + int(sec * 1000000.0)
	while Time.get_ticks_usec() < end:
		await get_tree().process_frame


func _wp_ready_seg(lv: Node, t_trig: int) -> Dictionary:
	var out := {}
	var lt: Object = lv.get("load_timings")
	if lt != null:
		var sec: Dictionary = lt.get("sections")
		var keys := sec.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(sec[a]) > int(sec[b]))
		var secs := {}
		var work := 0
		for k: Variant in keys:
			secs[str(k)] = _wp_r(float(int(sec[k])) / 1000.0)
			work += int(sec[k])
		out["sections_ms"] = secs
		out["work_ms"] = _wp_r(float(work) / 1000.0)
		out["load_wall_ms"] = _wp_r(float(lt.get("wall_ms")))
		out["warm_wait_ms"] = _wp_r(float(lt.get("warm_wait_ms")))
		out["load_worst_ms"] = _wp_r(float(lt.get("worst_ms")))
		out["load_frames"] = _wp_fstats(lt.get("frame_ms"))
		out["ready_after_trigger_ms"] = _wp_r(float(int(lt.get("started")) - t_trig) / 1000.0)
	var cu: Variant = lv.get("created_usec")
	if cu != null:
		out["created_after_trigger_ms"] = _wp_r(float(int(cu) - t_trig) / 1000.0)
	out["trace_long"] = lv.get("_trace_long")
	out["trace_frames"] = lv.get("_trace_idx")
	out["trace_rows"] = lv.get("_trace_rows")
	var dt: Variant = lv.get("data")
	if dt != null:
		out["layered_grid"] = (dt as Object).get("layered_grid")
		out["data_load_ms"] = (dt as Object).get("load_ms")
	# main.enter_marks：[步骤名, 离触发 ms, 离上一个时间点 ms]；@ 开头的是事件标记
	var marks: Variant = m.get("enter_marks")
	if marks is Array:
		var rows: Array = []
		var prev := t_trig
		for mk: Variant in (marks as Array):
			var a: Array = mk
			var tt := int(a[1])
			rows.append([str(a[0]), _wp_r(float(tt - t_trig) / 1000.0), _wp_r(float(tt - prev) / 1000.0)])
			prev = tt
		out["enter_marks"] = rows
	out["mem"] = _wp_mem()
	return out


func _wp_destruct(lv: Node) -> Dictionary:
	var d: Object = lv.get("data")
	var dk: Node = lv.get("dk")
	if dk == null or d == null:
		return {"ok": false, "reason": "没有 DK / data"}
	var dkt: GDScript = load("res://scripts/city/city_dk_test.gd")
	var Dx: GDScript = load("res://scripts/destruct.gd")
	# 镜头放在原 PF-53a 基准的机位附近，斜俯看打点和两栋要塌的楼
	var eye := Vector3(-120, 110, 170)
	var at := Vector3(-12, 15, -29)
	var yaw := atan2(eye.x - at.x, eye.z - at.z)
	var pitch := -atan2(eye.y - at.y, Vector2(eye.x - at.x, eye.z - at.z).length())
	_place(lv, eye, yaw, pitch, 12.0, true)
	await _wp_wait(1.0)
	var st0: Dictionary = (dk.get("stats") as Dictionary).duplicate(true)
	_wp_begin(false)
	var tops: PackedFloat32Array = d.get("b_top")
	var submit_max := 0.0
	var t_hit := Time.get_ticks_usec()
	for i in WP_HITS.size():
		var pt := WP_HITS[i]
		var b := int(d.call("bid_at", pt.x + 0.5, pt.y + 0.5))
		var y := 10.0
		if b > 0 and b < tops.size() and bool(d.call("is_core", b)):
			y = tops[b] - 2.0
		var ts := Time.get_ticks_usec()
		Dx.call("blast", Vector3(pt.x + 0.5, y, pt.y + 0.5), 4.0 + float(i % 5), 1.0, Vector3.FORWARD)
		submit_max = maxf(submit_max, float(Time.get_ticks_usec() - ts) / 1000.0)
		await _wp_wait(0.2)
	var n_hit := _wp_ft.size()
	var hits_ms := float(Time.get_ticks_usec() - t_hit) / 1000.0
	# 塌两栋：楼脚打一圈（同 --city-shot）
	var fell: Array[int] = []
	for pt: Vector2i in WP_FALLS:
		if fell.size() >= 2:
			break
		var b := int(d.call("bid_at", float(pt.x), float(pt.y)))
		if b <= 0 or not bool(d.call("is_core", b)) or float(dk.call("cut_of", b)) < 1.0e5:
			continue
		fell.append(b)
		_wp_ring_blast(d, Dx, b)
	var t_fall := Time.get_ticks_usec()
	var idle := false
	var dl := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < dl:
		await get_tree().process_frame
		if bool(dkt.call("idle", lv)):
			idle = true
			break
	var settle_ms := float(Time.get_ticks_usec() - t_fall) / 1000.0
	await _wp_wait(1.0)
	var out := _wp_end()
	out["frames_hits"] = _wp_fstats(_wp_ft.slice(0, n_hit))
	out["frames_collapse"] = _wp_fstats(_wp_ft.slice(n_hit))
	out["hits"] = WP_HITS.size()
	out["hits_ms"] = _wp_r(hits_ms)
	out["hit_submit_max_ms"] = _wp_r(submit_max)
	out["collapse_mode"] = "ring_blast"
	out["collapse_bids"] = fell
	var down := 0
	for b: int in fell:
		if float(dk.call("cut_of", b)) < 1.0e5:
			down += 1
	out["collapsed"] = down
	out["settle_ms"] = _wp_r(settle_ms)
	out["idle"] = idle
	var st: Dictionary = (dk.get("stats") as Dictionary).duplicate(true)
	out["dk_stats"] = st
	var delta := {}
	for k: String in WP_DK_KEYS:
		delta[k] = int(st.get(k, 0)) - int(st0.get(k, 0))
	out["dk_stats_delta"] = delta
	out["stats_text"] = str(lv.call("stats_text"))
	return out


func _wp_ring_blast(d: Object, Dx: GDScript, b: int) -> void:
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var ctr := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var base: float = (d.get("b_base") as PackedFloat32Array)[b]
	for i in 8:
		var a := float(i) / 8.0 * TAU
		var p := ctr + Vector3(cos(a) * (x1 - x0) * 0.42, base + 3.0 + float(i % 2) * 4.0, sin(a) * (z1 - z0) * 0.42)
		Dx.call("blast", p, 8.0, 1.6, (p - ctr).normalized())


func _wp_boss(lv: Node) -> Dictionary:
	var dir: Node = lv.get_node_or_null("CityBoss")
	if dir == null:
		return {"ok": false, "reason": "没有 Boss 导演"}
	_wp_heal = m.get("player") as Player      # 同 cb_selftest：主角每帧回满血 / 灵力，Boss 照常自己出招
	_place(lv, Vector3(22, 0, 26), 0.85, -0.02, 9.0)
	await _wp_wait(0.8)
	var dk: Node = lv.get("dk")
	var st0: Dictionary = (dk.get("stats") as Dictionary).duplicate(true) if dk != null else {}
	_wp_begin(false)
	var t0 := Time.get_ticks_usec()
	dir.call("start")
	var dl := Time.get_ticks_msec() + 30000
	while int(dir.get("state")) == 1 and Time.get_ticks_msec() < dl:
		await get_tree().process_frame
	var n_intro := _wp_ft.size()
	var intro_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var fight := int(dir.get("state")) == 2
	var fight_sec := _wp_argf("--cwp-boss-sec=", 30.0)
	var tf := Time.get_ticks_usec()
	if fight:
		var end := Time.get_ticks_usec() + int(fight_sec * 1000000.0)
		while Time.get_ticks_usec() < end and int(dir.get("state")) == 2:
			await get_tree().process_frame
	var out := _wp_end()
	out["ok"] = fight
	out["intro_ms"] = _wp_r(intro_ms)
	out["fight_ms"] = _wp_r(float(Time.get_ticks_usec() - tf) / 1000.0) if fight else 0.0
	out["frames_intro"] = _wp_fstats(_wp_ft.slice(0, n_intro))
	out["frames_fight"] = _wp_fstats(_wp_ft.slice(n_intro))
	out["state_end"] = int(dir.get("state"))
	out["deaths"] = dir.get("deaths")
	var boss: Variant = dir.get("boss")
	if boss != null and is_instance_valid(boss):
		var bn := boss as Node
		out["boss_moves"] = bn.get("stat")
		out["boss_hp"] = bn.get("hp")
		out["boss_max_hp"] = bn.get("max_hp")
		var wk: Variant = bn.get("wreck")
		if wk != null and is_instance_valid(wk):
			var ws: Variant = (wk as Node).get("stats")
			if ws is Dictionary:
				out["wreck"] = (ws as Dictionary).duplicate(true)
	if dk != null:
		var st: Dictionary = dk.get("stats")
		var delta := {}
		for k: String in WP_DK_KEYS:
			delta[k] = int(st.get(k, 0)) - int(st0.get(k, 0))
		out["dk_stats_delta"] = delta
	return out


## 口径同 pf55c：遮罩盖满且有载入字
func _wp_covered() -> bool:
	if _wp_loading().is_empty():
		return false
	return _wp_shade() >= 0.999


func _wp_shade() -> float:
	var ui: Variant = m.get("level_ui")
	if ui == null:
		return 0.0
	var shade := (ui as Node).get("_fade") as ColorRect
	return shade.color.a if shade != null else 0.0


func _wp_loading() -> String:
	var ui: Variant = m.get("level_ui")
	if ui == null:
		return ""
	var hint := (ui as Node).get("_loading") as Label
	return hint.text if hint != null else ""


func _wp_argf(key: String, def: float) -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return a.substr(key.length()).to_float()
	return def


func _wp_r(x: float) -> float:
	if is_nan(x) or is_inf(x):
		return 0.0
	return snappedf(x, 0.01)


func _wp_pct(s: PackedFloat64Array, q: float) -> float:
	if s.is_empty():
		return 0.0
	return s[clampi(ceili(s.size() * q) - 1, 0, s.size() - 1)]


## 帧时统计（ms）：样本数、平均、fps、p50 / p95 / p99 / 最长，以及超过 33.4 / 50 / 100 ms 的帧数
func _wp_fstats(ft: PackedFloat64Array) -> Dictionary:
	var s := ft.duplicate()
	s.sort()
	var n := s.size()
	var sum := 0.0
	var l33 := 0
	var l50 := 0
	var l100 := 0
	for v: float in s:
		sum += v
		if v > 33.4:
			l33 += 1
		if v > 50.0:
			l50 += 1
		if v > 100.0:
			l100 += 1
	var avg := sum / n if n > 0 else 0.0
	return {"n": n, "avg_ms": _wp_r(avg), "fps": _wp_r(1000.0 / avg) if avg > 0.0 else 0.0,
		"p50_ms": _wp_r(_wp_pct(s, 0.50)), "p95_ms": _wp_r(_wp_pct(s, 0.95)), "p99_ms": _wp_r(_wp_pct(s, 0.99)),
		"max_ms": _wp_r(s[n - 1]) if n > 0 else 0.0, "long33": l33, "long50": l50, "long100": l100}


func _wp_am(a: PackedFloat64Array) -> Dictionary:
	var sum := 0.0
	var mx := 0.0
	for v: float in a:
		sum += v
		mx = maxf(mx, v)
	return {"avg": _wp_r(sum / a.size()) if a.size() > 0 else 0.0, "max": int(mx)}


func _wp_mem() -> Dictionary:
	var mib := 1048576.0
	return {"static_mb": _wp_r(OS.get_static_memory_usage() / mib), "static_peak_mb": _wp_r(OS.get_static_memory_peak_usage() / mib),
		"video_mb": _wp_r(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / mib),
		"tex_mb": _wp_r(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / mib),
		"buf_mb": _wp_r(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / mib),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))}


## 转成能进 JSON 的值：非有限浮点 → null，向量 → 数组，打包数组 → 普通数组，对象 → 字符串
func _wp_clean(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			return null if is_nan(f) or is_inf(f) else f
		TYPE_DICTIONARY:
			var out := {}
			var dv: Dictionary = v
			for k: Variant in dv:
				out[str(k)] = _wp_clean(dv[k])
			return out
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_BYTE_ARRAY:
			var arr: Array = []
			for e: Variant in v:
				arr.append(_wp_clean(e))
			return arr
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [_wp_clean(float(v.x)), _wp_clean(float(v.y))]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [_wp_r(float(v.x)), _wp_r(float(v.y)), _wp_r(float(v.z))]
		TYPE_STRING_NAME, TYPE_NODE_PATH, TYPE_OBJECT, TYPE_RID:
			return str(v)
	return v


func _wp_emit(seg: String, d: Dictionary) -> void:
	d["seg"] = seg
	d["t_ms"] = _wp_r(float(Time.get_ticks_usec() - _wp_t0_us) / 1000.0)
	d["engine_ms"] = Time.get_ticks_msec()
	_wp_names.append(seg)
	var js := JSON.stringify(_wp_clean(d), "", false)
	print("PFCITY %s %s" % [seg, js])
	if OS.has_feature("web"):
		# page_ms = 页面时间原点（导航开始）起的毫秒；探针注入了内存钩子（window.__mem）时顺手记下当时的 wasm 堆
		JavaScriptBridge.eval("(function(){var r=" + js + ";r.page_ms=performance.now();var M=window.__mem;" +
			"if(M&&M.wasm){r.wasm_mb=M.wasm.buffer.byteLength/1048576;}" +
			"var P=window.__pfCity=window.__pfCity||{segs:[],by:{},done:false};P.segs.push(r);P.by[r.seg]=r;" +
			"if(r.seg==='done'){P.done=true;}})();", true)
