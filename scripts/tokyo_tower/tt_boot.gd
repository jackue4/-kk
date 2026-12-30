extends Node
## TT-01 东京铁塔夜景关卡的入口。**不改 main.gd**：单独一个场景 scripts/tokyo_tower/tokyo_tower_test.tscn（= 主场景 + 这个节点），
## `Godot --path . res://scripts/tokyo_tower/tokyo_tower_test.tscn` 启动：正常开机到主城后，这里把人送进东京（照 ny_boot._enter 做一遍）。
## 自检：
##   `-- --tt-shot [--tag=名]`  进图后先跑数值检查，再拍玩家视角 + 自由镜头的几个机位（_shots/preview/tt_<名>_*.jpg），退出
##   `-- --tt-check`            只跑数值检查（出生点、楼顶、撞墙、铁塔展望台 / 塔底 Boss 场、高架桥面上 / 桥下、走路、出界），打印 [tt-check] 后退出
##   `-- --tt-perf`             几个机位各量 3 秒帧时间（平均 / p95 / 最长、绘制调用、图元），打印 [tt-perf] 后退出
##   `-- --tt-dk [--tag=名]`    TB-01 Boss 场那圈能拆的楼的破坏自检（scripts/tt_boss/tb_dk_test.gd），打印 [tt-dk] 后退出
##   `-- --dk-shot [--tag=名] [--dk-at=x,z]`  DK-03 全城破坏画面自检：打洞 + 打塌一栋楼，拍 _shots/preview/dk_<名>_*.jpg，退出（_tasks/perf/dk_bench.gd）
##   `-- --dk-bench [--dk-players=100 --dk-secs=30]`  百人同场破坏压测，打印 [dk-bench] 一行 JSON，退出
##   `-- --dk-low [--tag=名]`  寺社式矮房子 / 森 JP 塔能拆的自检（每栋打洞 + 打塌一栋矮房子），打印 [low-check]、拍 dklow_<名>_*.jpg，退出
##   `-- --tt-arena`            进图直接站到东麻布中央擂台；`--tt-boss` 站到铁塔底下的 Boss 场
##   `-- --tt-stats`            一直显示统计。局内 F10 GM 面板：「场景」页回出生点 / 上大展望台顶 / 去中央擂台 / 去铁塔 Boss 场
##   `-- --tt-view=x,y,z,lx,ly,lz`  配合 --tt-shot：只拍这几个机位（可以给好几条；y ≤ 0 = 吸到街上、眼高 -y）

var m: Node

const LEVEL := "res://scripts/tokyo_tower/tt_level.gd"


func _ready() -> void:
	_run.call_deferred()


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
		push_error("[tokyo] 关卡脚本载入失败")
		return
	var args := OS.get_cmdline_user_args()
	var t := 0.0
	while t < 30.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	var lv: Node = await _enter(scr)
	if lv == null:
		push_error("[tokyo] 没进去")
		return
	print("[tokyo] 已进入 | ", str(lv.call("stats_text")).replace("\n", " | "))
	if args.has("--tt-shot"):
		await _check(lv)
		await _shots(lv)
		get_tree().quit()
	elif args.has("--tt-check"):
		await _check(lv)
		get_tree().quit()
	elif args.has("--tt-perf"):
		await _perf(lv)
		get_tree().quit()
	elif args.has("--tt-dk"):
		# TB-01：环形楼破坏自检（load()，不 preload）
		var dt: Node = (load("res://scripts/tt_boss/tb_dk_test.gd") as GDScript).new()
		add_child(dt)
		await dt.call("run", m, lv)
		get_tree().quit()
	elif args.has("--dk-shot"):
		# DK-03：全城破坏（load()，不 preload）
		# 压测只由开发场景触发，随自检脚本移出正式包。
		await (load("res://_tasks/perf/dk_bench.gd") as GDScript).call("shot", lv, m)
		get_tree().quit()
	elif args.has("--dk-bench"):
		await (load("res://_tasks/perf/dk_bench.gd") as GDScript).call("bench", lv, m)
		get_tree().quit()
	elif args.has("--dk-low"):
		# DK-03 第二版：寺社式矮房子 / 森 JP 塔也能拆（load()，不 preload）
		await (load("res://scripts/destruct_kit/dk_low_test.gd") as GDScript).call("run", lv, m)
		get_tree().quit()


func _auto() -> bool:
	var a := OS.get_cmdline_user_args()
	return a.has("--tt-shot") or a.has("--tt-check") or a.has("--tt-perf") or a.has("--tt-dk") or a.has("--dk-shot") or a.has("--dk-bench") or a.has("--dk-low")


func _enter(scr: GDScript) -> Node:
	m.set("_switching", true)
	m.set("_level_id", "tokyo_tower")
	var ui: Node = m.get("level_ui")
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	await ui.call("fade", 1.0, 0.45)
	ui.call("set_loading", "东京 · 东京铁塔 · 载入中")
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
	lv.name = "TokyoTower"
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
	cam.call("snap", yaw, -0.06, 9.0)
	await lv.call("prewarm")
	# 预览、自检也不能在数据损坏时误把空场景当成成功。
	if not lv.call("view_ready"):
		get_tree().quit(1)
		return null
	if hud != null:
		hud.call("set_compact", false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	ui.call("set_loading", "")
	if OS.get_cmdline_user_args().has("--tt-arena"):
		lv.call("goto_arena")
	elif OS.get_cmdline_user_args().has("--tt-boss"):
		lv.call("goto_boss")
	if bool(cam.get("capture_mouse")) and not _auto():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await ui.call("fade", 0.0, 0.5)
	m.set("_switching", false)
	return lv


## 找一个高架桥面格：板的底比地面高 4 米以上、离铁塔 150 米外（铁塔的塔身也是「板」）
func _deck_cell(lv: Node) -> Vector2:
	var d: Object = lv.get("data")
	var tp: Vector3 = lv.get("tower_pos")
	var z := 300.0
	while z < 500.0:
		var x := -480.0
		while x < 480.0:
			var sl: Vector2 = d.call("slab_at", x, z)
			if sl.x < 1.0e8 and Vector2(x - tp.x, z - tp.z).length() > 150.0 and sl.x - float(d.call("terrain", x, z)) > 4.0:
				# 四周 2 米也都是桥面（别取在桥边上）
				var ok := true
				for o: Vector2 in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
					var s2: Vector2 = d.call("slab_at", x + o.x, z + o.y)
					ok = ok and s2.x < 1.0e8 and absf(s2.y - sl.y) < 1.0
				if ok and float(d.call("solid_top", x, z)) == -INF:
					return Vector2(x, z)
			x += 3.0
		z += 3.0
	return Vector2(INF, INF)


## 数值检查：打印 [tt-check] 每项 ok / FAIL
func _check(lv: Node) -> void:
	var d: Object = lv.get("data")
	var player: Node3D = m.get("player")
	var tp: Vector3 = lv.get("tower_pos")
	var meta: Dictionary = d.get("meta")
	var tw: Dictionary = meta["tower"]
	var res := []
	# 1) 出生点：站了 2 秒脚下 = 地面
	await _secs(2.0)
	var sp: Vector3 = lv.call("spawn_point")
	var py := player.global_position.y
	var gs := float(d.call("terrain", sp.x, sp.z))
	res.append(["出生点站在增上寺前的地面上", absf(py - sp.y) < 0.6 and absf(sp.y - gs) < 0.3, "脚 %.2f 出生点 %.2f 地面 %.2f" % [py, sp.y, gs]])
	# 2) 楼顶能站：抽 200 个「实心柱」格，floor = 柱顶
	var ok_n := 0
	var all_n := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tries := 0
	while all_n < 200 and tries < 20000:
		tries += 1
		var x := rng.randf_range(-500.0, 500.0)
		var z := rng.randf_range(-500.0, 500.0)
		var st := float(d.call("solid_top", x, z))
		if st == -INF or st < float(d.call("terrain", x, z)) + 3.0:
			continue
		var sl: Vector2 = d.call("slab_at", x, z)
		if sl.x < 1.0e8:
			continue
		all_n += 1
		ok_n += 1 if absf(float(lv.call("floor_at", x, z)) - st) < 0.05 else 0
	res.append(["楼顶能站（抽 %d 格）" % all_n, ok_n == all_n and all_n > 100, "%d / %d" % [ok_n, all_n]])
	# 3) 铁塔：大展望台顶、顶层展望台顶能站；塔身底下是空地（Foot Town 12-11 拆了）
	var dp: Vector3 = lv.call("deck_point", 0, 0.0)
	var f_main := float(lv.call("floor_at", dp.x, dp.z, dp.y + 3.0))
	res.append(["大展望台顶能站", absf(f_main - dp.y) < 1.2, "floor %.1f 应 %.1f" % [f_main, dp.y]])
	var dp2: Vector3 = lv.call("deck_point", 1, 0.0)
	var f_top := float(lv.call("floor_at", dp2.x, dp2.z, dp2.y + 3.0))
	res.append(["顶层展望台顶能站", absf(f_top - dp2.y) < 1.2, "floor %.1f 应 %.1f" % [f_top, dp2.y]])
	var f_ft := float(lv.call("floor_at", tp.x, tp.z, tp.y + 30.0))
	res.append(["塔身底下是空地（裙楼拆了、塔身是板）", absf(f_ft - tp.y) < 0.3, "floor %.1f（离塔脚 %.1f 米）" % [f_ft, f_ft - tp.y]])
	var cap := float(lv.call("y_cap", Vector3(tp.x, f_ft + 0.1, tp.z)))
	res.append(["塔底往上会撞塔身底", cap < tp.y + float(tw["arch_top"]) + 1.0, "y_cap %.1f（塔身底 %.1f）" % [cap, tp.y + float(tw["arch_top"])]])
	var f_tip := float(lv.call("floor_at", tp.x, tp.z))
	res.append(["塔尖有碰撞", f_tip > tp.y + 300.0, "floor %.1f" % f_tip])
	# 3b) Boss 场：半径 86 米内除了四条塔脚（连墩子）和掩体石全是平地；楼都在场外；场边有一圈能砸的楼、彼此隔着
	var bo: Dictionary = meta["boss"]
	var bn := 0
	var bb := 0
	var uneven := 0.0
	var c0 := cos(float(bo["ang"]))
	var s0 := sin(float(bo["ang"]))
	for k in 120:
		var r := 3.0
		while r < 86.0:
			var x := tp.x + cos(TAU * k / 120.0) * r
			var z := tp.z + sin(TAU * k / 120.0) * r
			r += 3.0
			var tg0 := float(d.call("terrain", x, z))
			uneven = maxf(uneven, absf(tg0 - tp.y))
			var qu := absf((x - tp.x) * c0 + (z - tp.z) * s0)
			var qv := absf(-(x - tp.x) * s0 + (z - tp.z) * c0)
			if absf(qu - 44.0) < 10.0 and absf(qv - 44.0) < 10.0:
				continue
			bn += 1
			bb += 1 if float(lv.call("floor_at", x, z, tg0 + 2.5)) > tg0 + 0.3 else 0
	res.append(["Boss 场是平的空地（除塔脚）", uneven < 0.1 and bb * 50 < bn, "%d / %d 处有东西（掩体石），最多差 %.2f 米" % [bb, bn, uneven]])
	res.append(["楼都在 Boss 场外、又没退太远", float(bo["nearest_bldg"]) >= float(bo["r"]) + 2.0 and float(bo["nearest_bldg"]) < float(bo["r"]) + 12.0, "最近的楼离塔心 %.1f 米（场子半径 %.0f）" % [float(bo["nearest_bldg"]), float(bo["r"])]])
	var ring: Array = bo["ring"]
	var gap_min := INF
	var whole := true
	for i in ring.size():
		var a: Dictionary = ring[i]
		for q: String in ["x0", "z0", "x1", "z1", "base", "top"]:
			whole = whole and absf(float(a[q]) - roundf(float(a[q]))) < 0.02
		for j in range(i + 1, ring.size()):
			var b: Dictionary = ring[j]
			var gx := maxf(maxf(float(a["x0"]) - float(b["x1"]), float(b["x0"]) - float(a["x1"])), 0.0)
			var gz := maxf(maxf(float(a["z0"]) - float(b["z1"]), float(b["z0"]) - float(a["z1"])), 0.0)
			gap_min = minf(gap_min, Vector2(gx, gz).length())
	res.append(["场边的楼：各自独立、占地 / 地坪 / 屋顶在整米上（接破坏用）", ring.size() >= 16 and gap_min >= 7.0 and whole, "%d 栋，最近两栋隔 %.1f 米" % [ring.size(), gap_min]])
	# 4) 首都高：桥面上 floor = 桥面；桥下 floor = 地面
	var dc := _deck_cell(lv)
	if dc.x < 1.0e8:
		var sl: Vector2 = d.call("slab_at", dc.x, dc.y)
		var on := float(lv.call("floor_at", dc.x, dc.y, sl.y + 1.0))
		var under := float(lv.call("floor_at", dc.x, dc.y, float(d.call("terrain", dc.x, dc.y)) + 0.2))
		var tg := float(d.call("terrain", dc.x, dc.y))
		res.append(["首都高桥面能站", absf(on - sl.y) < 0.05, "(%.0f, %.0f) floor %.2f 桥面 %.2f" % [dc.x, dc.y, on, sl.y]])
		res.append(["首都高桥下能走", absf(under - tg) < 0.05, "floor %.2f 地面 %.2f 桥底 %.2f" % [under, tg, sl.x]])
	else:
		res.append(["首都高桥面", false, "没找到桥面格"])
	# 5) 撞墙：出生点朝铁塔走 150 米，会被增上寺大殿 / 别的楼挡住
	var f2 := Vector2(tp.x - sp.x, tp.z - sp.z).normalized()
	var bt := bool(lv.call("blocked", sp + Vector3(0, 0.05, 0), sp + Vector3(f2.x * 150.0, 0.05, f2.y * 150.0)))
	res.append(["朝铁塔 150 米之内有楼挡人", bt, str(bt)])
	# 6) 走路：背对铁塔按住「前」4 秒
	player.global_position = sp + Vector3(0, 0.5, 0)
	var yaw := float(lv.call("spawn_yaw")) + PI
	player.call("face_now", yaw)
	var rig: Node = m.get("cam")
	rig.call("snap", yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _secs(0.5)
	var p0 := player.global_position
	Input.action_press("move_forward")
	await _secs(4.0)
	Input.action_release("move_forward")
	var walked := Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	res.append(["出生点往回走得通", walked > 10.0, "4 秒走了 %.1f 米" % walked])
	# 6b) 战斗改造：擂台 30 米内没有比人高一截的东西挡路、街网每条街中线左右 5 米都空着、一棵树没有
	var ar: Dictionary = meta["arena"]
	var bad := 0
	var an := 0
	for k in 48:
		for r: float in [4.0, 12.0, 20.0, 27.0]:
			var x := float(ar["x"]) + cos(TAU * k / 48.0) * r
			var z := float(ar["z"]) + sin(TAU * k / 48.0) * r
			an += 1
			bad += 1 if float(lv.call("floor_at", x, z)) - float(d.call("terrain", x, z)) > 0.3 else 0
	res.append(["中央擂台 27 米内是空地", bad == 0, "%d / %d 处有东西" % [bad, an]])
	var stn := 0
	var stb := 0
	for st: Array in meta["streets"]:
		var a := Vector2(float(st[0]), float(st[1]))
		var b := Vector2(float(st[2]), float(st[3]))
		var u := (b - a).normalized()
		var nn := Vector2(-u.y, u.x)
		var t := 0.0
		while t < a.distance_to(b):
			var q := a + u * t
			t += 4.0
			# 只看重排区里（街网的线两头伸到区外去了）
			if q.x < -500.0 or q.x > 5.0 or q.y < 80.0 or q.y > 372.0 or q.y - 0.31 * q.x > 400.0 or q.y - 0.31 * q.x < 225.0:
				continue
			for o: float in [-5.0, 0.0, 5.0]:
				var w := q + nn * o
				stn += 1
				stb += 1 if float(lv.call("floor_at", w.x, w.y)) - float(d.call("terrain", w.x, w.y)) > 1.2 else 0
	res.append(["战斗街区的街中线左右 5 米都空着", stn > 500 and stb <= stn / 200, "%d / %d 处有东西" % [stb, stn]])
	res.append(["草地清空：一棵树没有", int(meta["trees"]) == 0, "树 %d" % int(meta["trees"])])
	var neon := lv.get_node_or_null("Neon")
	res.append(["霓虹灯牌都在", neon != null and neon.get_child_count() > 30, "%d 块" % (neon.get_child_count() if neon != null else 0)])
	# 6c) 真人走外楼梯：隔几座挑一座，站到梯脚按住「前」走到顶，再拐上屋顶
	var sts: Array = meta["stairs"]
	var up_ok := 0
	var up_n := 0
	var up_s := ""
	var si := 0
	while si < sts.size():
		var st: Dictionary = sts[si]
		si += 4
		up_n += 1
		var su := Vector3(float(st["ux"]), 0, float(st["uz"]))
		var sr := Vector3(float(st["rx"]), 0, float(st["rz"]))
		var x0 := float(st["x"])
		var z0 := float(st["z"])
		player.global_position = Vector3(x0, float(d.call("terrain", x0, z0)) + 0.3, z0)
		player.set("velocity", Vector3.ZERO)
		await _walk(player, rig, su, float(st["len"]), 6.0)
		await _walk(player, rig, sr, 4.0, 2.5)
		await _secs(0.6)
		var got := player.global_position.y
		if absf(got - float(st["roof"])) < 0.6:
			up_ok += 1
		else:
			up_s += " #%d 脚 %.1f 屋顶 %.1f" % [si - 4, got, float(st["roof"])]
	res.append(["走外楼梯上屋顶", up_ok == up_n and up_n > 2, "%d / %d 座%s" % [up_ok, up_n, up_s]])
	# 7) 出不了 1 公里
	player.global_position = Vector3(-560.0, 40.0, 560.0)
	await _secs(0.3)
	var pp := player.global_position
	res.append(["出不了数据范围", bool(d.call("in_data", pp.x, pp.z, 19.0)), "(%.0f, %.0f)" % [pp.x, pp.z]])
	player.global_position = sp + Vector3(0, 0.5, 0)
	player.call("face_now", float(lv.call("spawn_yaw")))
	rig.call("snap", float(lv.call("spawn_yaw")), -0.06, 9.0)
	var fails := 0
	for it: Array in res:
		print("[tt-check] %s %s %s" % ["ok  " if it[1] else "FAIL", it[0], it[2]])
		fails += 0 if it[1] else 1
	print("[tt-check] 共 %d 项，失败 %d" % [res.size(), fails])


## 朝 dir 按住「前」，走够 dist 米（水平）或者 limit 秒就停
func _walk(player: Node3D, rig: Node, dir: Vector3, dist: float, limit: float) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	player.call("face_now", yaw)
	rig.call("snap", yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _secs(0.2)
	var p0 := player.global_position
	var t := 0.0
	Input.action_press("move_forward")
	while t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()
		var dp := player.global_position - p0
		if dp.x * dir.x + dp.z * dir.z >= dist:
			break
	Input.action_release("move_forward")
	await _secs(0.25)


func _views(lv: Node) -> Array:
	var sp: Vector3 = lv.call("spawn_point")
	var tp: Vector3 = lv.get("tower_pos")
	var t0 := Vector3(tp.x, 0, tp.z)
	var d: Object = lv.get("data")
	var lm: Dictionary = d.get("meta")["landmarks"]
	var mori_a: Array = lm.get("麻布台ヒルズ森JPタワー", [-349.0, -258.0])
	var mori := Vector3(float(mori_a[0]), 0, float(mori_a[1]))
	var dp: Vector3 = lv.call("deck_point", 0, 0.0)
	var dc := _deck_cell(lv)
	var shuto := Vector3(dc.x, 0, dc.y) if dc.x < 1.0e8 else Vector3(-100, 0, 420)
	# 塔身正下方、四条塔脚之间：从这里仰看塔身，最像参考图的那种仰角
	var ft := Vector3(tp.x + 5.0, 0, tp.z + 13.0)
	ft.y = float(lv.call("floor_at", ft.x, ft.z, tp.y + 10.0)) + 1.7
	var bp: Vector3 = lv.call("boss_point")
	var bd := Vector3(tp.x - bp.x, 0, tp.z - bp.z).normalized()
	var bs := Vector3(-bd.z, 0, bd.x)
	var dp_dir := Vector3(dp.x - tp.x, 0, dp.z - tp.z).normalized()
	var ar: Dictionary = d.get("meta")["arena"]
	var ac := Vector3(float(ar["x"]), 0, float(ar["z"]))
	var ad := Vector3(tp.x - ac.x, 0, tp.z - ac.z).normalized()
	var g0 := float(d.call("terrain", ac.x, ac.z))
	# 街网里的一条小街（东西向 v = 62 那条，往东看）
	var th := deg_to_rad(17.5)
	var sd := Vector3(cos(th), 0, sin(th))
	var sm := ac + sd * -150.0 + Vector3(-sin(th), 0, cos(th)) * 62.0
	var gs2 := float(d.call("terrain", sm.x, sm.z))
	return [
		# 名字, 机位, 看向, 模式（> 0 = 吸到附近空着的路面上、眼高这么多米；0 = y 是离地高；< 0 = 机位和看向都是绝对坐标）
		["1zojoji", Vector3(sp.x, 0, sp.z), t0 + Vector3(0, 150, 0), 1.7],
		["2over", t0 + Vector3(380, 300, 320), t0 + Vector3(0, 140, 0), 0.0],
		["3core", Vector3(120, 600, 520), Vector3(0, 0, 0), 0.0],
		["4deck", dp + Vector3(0, 6, 0) + dp_dir * 6.0, mori + Vector3(0, 120 + tp.y, 0), -1.0],
		["5base", ft, tp + Vector3(0, 230, 0), -1.0],
		["6shuto", shuto + Vector3(-60, 35, -45), shuto + Vector3(120, 5, 60), 0.0],
		["7far", t0 + Vector3(-650, 420, 560), t0 + Vector3(0, 140, 0), 0.0],
		["8ref", t0 + Vector3(-250, 80, 200), t0 + Vector3(0, 250, 0), 0.0],
		["9street", t0 + Vector3(150, 0, 60), t0 + Vector3(0, 200, 0), 1.7],
		["a_arena", ac - ad * 36.0 + Vector3(0, g0 + 3.2, 0), ac + ad * 30.0 + Vector3(0, g0 + 12.0, 0), -1.0],
		["b_arena_top", ac - ad * 95.0 + Vector3(0, g0 + 62.0, 0), ac + ad * 40.0 + Vector3(0, g0, 0), -1.0],
		["c_blvd", ac + ad * 70.0 + Vector3(0, g0 + 2.4, 0), ac + ad * 200.0 + Vector3(0, g0 + 34.0, 0), -1.0],
		["d_grid", ac + ad * 30.0 + Vector3(-150, g0 + 120.0, 190), ac + Vector3(0, g0, -10), -1.0],
		["e_smallst", sm + Vector3(0, gs2 + 1.9, 0), sm + sd * 60.0 + Vector3(0, gs2 + 7.0, 0), -1.0],
		["f_plaza", Vector3(150, 0, 100), Vector3(tp.x, 120, tp.z), 1.7],
		["g_boss", bp + Vector3(0, 3.0, 0) - bd * 8.0, tp + Vector3(0, 26, 0), -1.0],
		["h_boss_top", tp - bd * 190.0 + Vector3(0, 120, 0), tp + Vector3(0, 5, 0), -1.0],
		["i_boss_in", tp + bd * 30.0 + bs * 8.0 + Vector3(0, 3.0, 0), tp - bd * 100.0 + Vector3(0, 12, 0), -1.0],
		["j_boss_edge", tp + bs * 84.0 + Vector3(0, 2.2, 0), tp + bs * 60.0 + bd * 90.0 + Vector3(0, 12, 0), -1.0],
		["k_boss_cam", tp - bd * 52.0 + Vector3(0, 14, 0), tp + Vector3(0, 18, 0), -1.0],
	]


## 附近空着的路面：从 p 往外一圈圈找，脚下和前后左右 4 米都没有实心，且朝 dir 平看 50 米不撞楼的点
func _street(lv: Node, p: Vector3, dir: Vector2) -> Vector3:
	var d: Object = lv.get("data")
	var r := 0.0
	while r < 160.0:
		var n := 1 if r == 0.0 else 24
		for k in n:
			var an := TAU * float(k) / float(n)
			var x := p.x + cos(an) * r
			var z := p.z + sin(an) * r
			if _open(lv, d, x, z) and _clear(lv, d, x, z, dir):
				return Vector3(x, 0, z)
		r += 3.0
	return p


func _open(lv: Node, d: Object, x: float, z: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		var t := float(d.call("terrain", x + o.x, z + o.y))
		if float(lv.call("floor_at", x + o.x, z + o.y, t + 0.5)) > t + 0.3:
			return false
	return true


func _clear(lv: Node, d: Object, x: float, z: float, dir: Vector2) -> bool:
	if dir.length() < 0.01:
		return true
	var u := dir.normalized()
	var a := 4.0
	while a <= 50.0:
		var qx := x + u.x * a
		var qz := z + u.y * a
		var t := float(d.call("terrain", qx, qz))
		if float(lv.call("floor_at", qx, qz, t + 0.5)) > t + 2.5:
			return false
		a += 3.0
	return true


func _shots(lv: Node) -> void:
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	await _secs(1.0)
	await m.call("_shot", "tt_%s_0spawn" % tag)
	var hidden: Array = []
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			hidden.append(c)
	var player: Node3D = m.get("player")
	player.visible = false
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	fc.near = 0.3
	lv.add_child(fc)
	fc.make_current()
	var vs: Array = _views(lv)
	var custom := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tt-view="):
			var f := a.get_slice("=", 1).split_floats(",")
			if not custom:
				vs = []
				custom = true
			vs.append(["v%d" % vs.size(), Vector3(f[0], maxf(f[1], 0.0), f[2]), Vector3(f[3], f[4], f[5]), -f[1] if f[1] <= 0.0 else 0.0])
	for v: Array in vs:
		_place(lv, fc, v)
		print("[tt-shot] %s 机位 %s 看 %s" % [v[0], fc.global_position.snapped(Vector3.ONE * 0.1), (v[2] as Vector3).snapped(Vector3.ONE)])
		await _secs(0.6)
		await m.call("_shot", "tt_%s_%s" % [tag, v[0]])
	cam.get("cam").make_current()
	fc.queue_free()
	player.visible = true
	for c: Node in hidden:
		(c as CanvasLayer).visible = true


func _place(lv: Node, fc: Camera3D, v: Array) -> void:
	var cp: Vector3 = v[1]
	var lp: Vector3 = v[2]
	var eye := float(v[3])
	if eye < 0.0:
		pass
	elif eye > 0.0:
		cp = _street(lv, cp, Vector2(lp.x - cp.x, lp.z - cp.z))
		cp.y = float(lv.call("ground", cp.x, cp.z)) + eye
		if lp.y < 1.0:
			lp = Vector3(lp.x, cp.y + 6.0, lp.z)
		else:
			lp.y += cp.y
	else:
		var g := float(lv.call("ground", lp.x, lp.z))
		lp.y += g
		cp.y += float(lv.call("ground", cp.x, cp.z)) if cp.y < 600.0 else 0.0
	fc.global_position = cp
	fc.look_at(lp, Vector3.UP)


func _measure(label: String, secs: float) -> void:
	await _secs(1.0)
	var ts := PackedFloat32Array()
	var a := 0.0
	while a < secs:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		ts.append(dt * 1000.0)
		a += dt
	ts.sort()
	var sum := 0.0
	for v in ts:
		sum += v
	print("[tt-perf] %s：平均 %.1f ms（%d FPS）p95 %.1f ms 最长 %.1f ms，绘制调用 %d，图元 %d" % [label, sum / ts.size(), int(1000.0 / (sum / ts.size())),
			ts[int(ts.size() * 0.95)], ts[ts.size() - 1],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _perf(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	await _measure("出生点（增上寺，朝铁塔）", 3.0)
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	lv.add_child(fc)
	fc.make_current()
	for v: Array in _views(lv):
		if str(v[0]) in ["2over", "3core", "5base", "7far", "a_arena", "d_grid", "e_smallst", "g_boss", "h_boss_top"]:
			_place(lv, fc, v)
			await _measure(str(v[0]), 3.0)
	cam.get("cam").make_current()
	fc.queue_free()
	await _measure("出生点（第二遍）", 3.0)
