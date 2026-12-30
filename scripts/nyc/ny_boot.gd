extends Node
## NY-01 纽约曼哈顿中城关卡的入口。**不改 main.gd**：单独一个场景 scripts/nyc/nyc_test.tscn（= 主场景 + 这个节点），
## `Godot --path . res://scripts/nyc/nyc_test.tscn` 启动：正常开机到主城后，这里把人送进纽约（照 sf_boot._enter 做一遍）。
## 自检：
##   `-- --ny-shot [--tag=名]`  进图后先跑数值检查，再拍玩家视角 + 自由镜头的几个机位（_shots/preview/ny_<名>_*.jpg），退出
##   `-- --ny-check`            只跑数值检查（出生点、楼顶、帝国大厦收分、撞墙、走路、地形交界、河面、出界、车顶），打印 [ny-check] 后退出
##   `-- --ny-perf`             几个机位各量 3 秒帧时间（平均 / p95 / 最长、绘制调用、图元），打印 [ny-perf] 后退出
##   `-- --ny-stats`            一直显示统计（J 键开关）；K 回出生点、L 去时代广场
##   `-- --dk-shot [--tag=名]`  DK 破坏画面自检：打洞 + 打塌一栋楼，拍 _shots/preview/dk_<名>_*.jpg，退出（_tasks/perf/dk_bench.gd）
##   `-- --dk-bench [--dk-players=100 --dk-secs=30]`  百人同场破坏压测，打印 [dk-bench] 一行 JSON，退出

var m: Node

const NyData := preload("res://scripts/nyc/ny_data.gd")
const LEVEL := "res://scripts/nyc/ny_level.gd"
const LevelPack := preload("res://scripts/content/level_pack.gd")
# 压测只由开发场景触发，随自检脚本移出正式包。
const DkBench := preload("res://_tasks/perf/dk_bench.gd")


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
		push_error("[nyc] 关卡脚本载入失败")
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
		push_error("[nyc] 没进去")
		return
	print("[nyc] 已进入 | ", str(lv.call("stats_text")).replace("\n", " | "))
	if args.has("--ny-shot"):
		await _check(lv)
		await _shots(lv)
		get_tree().quit()
	elif args.has("--ny-check"):
		await _check(lv)
		get_tree().quit()
	elif args.has("--ny-perf"):
		await _perf(lv)
		get_tree().quit()
	elif args.has("--dk-shot"):
		await DkBench.shot(lv, m)
		get_tree().quit()
	elif args.has("--dk-bench"):
		await DkBench.bench(lv, m)
		get_tree().quit()


func _enter(scr: GDScript) -> Node:
	m.set("_switching", true)
	m.set("_level_id", "nyc")
	var ui: Node = m.get("level_ui")
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	# 测试场景同样先等必需包，失败时还没动大厅，直接交还即可。
	var prepared: Dictionary = await LevelPack.open(get_tree(), "map_nyc", "纽约", Callable(ui, "set_loading"))
	if prepared.is_empty():
		m.set("_switching", false)
		return null
	await ui.call("fade", 1.0, 0.45)
	ui.call("set_loading", "纽约 · 曼哈顿中城 · 载入中")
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
	lv.name = "NewYork"
	lv.set("data", prepared["data"])
	lv.tree_exited.connect(prepared["release"], CONNECT_ONE_SHOT)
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
	if hud != null:
		hud.call("set_compact", false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	ui.call("set_loading", "")
	var auto := OS.get_cmdline_user_args().has("--ny-shot") or OS.get_cmdline_user_args().has("--ny-check") or OS.get_cmdline_user_args().has("--dk-shot") or OS.get_cmdline_user_args().has("--dk-bench")
	if bool(cam.get("capture_mouse")) and not auto:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await ui.call("fade", 0.0, 0.5)
	m.set("_switching", false)
	return lv


func _lm(d: Object, name: String) -> Vector2:
	var lm: Dictionary = d.get("meta")["landmarks"]
	var v: Array = lm.get(name, [0.0, 0.0])
	return Vector2(float(v[0]), float(v[1]))


## 哈德逊河上一点：从 z = zz 起往下城几排，每排从西往东找第一个在数据里、地形在水下的格
func _river(d: Object, zz: float) -> Vector2:
	for k in 8:
		var z := zz + 150.0 * k
		var x := -2600.0
		while x < -900.0:
			if bool(d.call("in_data", x, z, 40.0)) and float(d.call("terrain", x, z)) < -2.0 \
					and float(d.call("terrain", x + 30.0, z)) < -2.0:
				return Vector2(x + 30.0, z)
			x += 10.0
	return Vector2(INF, INF)


## 数值检查：打印 [ny-check] 每项 ok / FAIL
func _check(lv: Node) -> void:
	var d: Object = lv.get("data")
	var player: Node3D = m.get("player")
	var meta: Dictionary = d.get("meta")
	var res := []
	# 1) 出生点：第五大道上、站了 2 秒脚下 = 路面
	await _secs(2.0)
	var sp: Vector3 = lv.call("spawn_point")
	var py := player.global_position.y
	var gs := float(d.call("terrain", sp.x, sp.z))
	res.append(["出生点站在第五大道路面上", absf(py - sp.y) < 0.6 and absf(sp.y - gs) < 0.3, "脚 %.2f 出生点 %.2f 路面 %.2f" % [py, sp.y, gs]])
	# 2) 帝国大厦：系泊塔顶（尖顶外侧）能站在 底 + 373、裙楼（收进以外）在 底 + 25
	var lmm: Dictionary = meta["landmark_models"]
	var esb: Dictionary = lmm.get("Empire State Building", {})
	if not esb.is_empty():
		var ex := float(esb["x"])
		var ez := float(esb["z"])
		var b0 := float(esb["base"])
		var f_mast := float(lv.call("floor_at", ex + 4.0, ez, b0 + 380.0))
		res.append(["帝国大厦系泊塔顶能站", absf(f_mast - (b0 + 373.0)) < 0.6, "floor %.1f 应 %.1f" % [f_mast, b0 + 373.0]])
		var f_pod := float(lv.call("floor_at", ex + float(esb["w"]) * 0.46, ez, b0 + 30.0))
		res.append(["帝国大厦裙楼收进", absf(f_pod - (b0 + 25.0)) < 0.6, "floor %.1f 应 %.1f" % [f_pod, b0 + 25.0]])
		var f_tip := float(lv.call("floor_at", ex, ez))
		res.append(["帝国大厦尖顶有碰撞", f_tip > b0 + 400.0, "floor %.1f" % f_tip])
	# 3) 普通楼：第一个实心盒子的中心 floor = 盒子顶
	var bx: PackedFloat32Array = d.get("bxd")
	var top_ok := 0
	var top_n := 0
	var k := 0
	while k < bx.size() and top_n < 200:
		var cx := (bx[k] + bx[k + 2]) * 0.5
		var cz := (bx[k + 1] + bx[k + 3]) * 0.5
		var f := float(lv.call("floor_at", cx, cz))
		top_n += 1
		top_ok += 1 if f >= bx[k + 5] - 0.05 else 0
		k += 6 * 211
	res.append(["楼顶能站（抽 %d 个盒子）" % top_n, top_ok == top_n, "%d / %d" % [top_ok, top_n]])
	# 4) 撞墙：出生点往东、往西 45 米，至少一边被楼挡住（第五大道两边都是楼）
	var be := bool(lv.call("blocked", sp + Vector3(0, 0.05, 0), sp + Vector3(45.0, 0.05, 0)))
	var bw := bool(lv.call("blocked", sp + Vector3(0, 0.05, 0), sp + Vector3(-45.0, 0.05, 0)))
	res.append(["大道两边的楼挡人", be and bw, "东 %s 西 %s" % [be, bw]])
	# 5) 核心 / 外圈地形交界接得上
	var seam := 0.0
	var tt := -508.0
	while tt < 508.0:
		for e: Array in [[tt, -512.0, 0.0, 1.0], [tt, 512.0, 0.0, 1.0], [-512.0, tt, 1.0, 0.0], [512.0, tt, 1.0, 0.0]]:
			var ha := float(d.call("terrain", float(e[0]) - float(e[2]) * 0.3, float(e[1]) - float(e[3]) * 0.3))
			var hb := float(d.call("terrain", float(e[0]) + float(e[2]) * 0.3, float(e[1]) + float(e[3]) * 0.3))
			seam = maxf(seam, absf(ha - hb))
		tt += 7.0
	res.append(["核心 / 外圈地形交界接得上", seam < 1.0, "最大差 %.2f 米" % seam])
	# 6) 河面：哈德逊河上 floor = 水面
	var rv := _river(d, -900.0)
	if rv.x < 1.0e8:
		var fr := float(lv.call("floor_at", rv.x, rv.y))
		res.append(["哈德逊河面能站", absf(fr - float(meta["sea"])) < 0.05, "(%.0f, %.0f) floor %.2f" % [rv.x, rv.y, fr]])
	else:
		res.append(["哈德逊河面能站", false, "没找到河"])
	# 7) 车顶：第一辆车的位置 floor = 车顶
	var raw := FileAccess.get_file_as_bytes(NyData.file_path("cars.bin"))
	if raw.size() > 24:
		var cf := raw.slice(4, 24).to_float32_array()
		var fc := float(lv.call("floor_at", cf[0], cf[2]))
		res.append(["车顶能站", absf(fc - (cf[1] + 1.5)) < 0.1, "floor %.2f 车顶 %.2f" % [fc, cf[1] + 1.5]])
	# 8) 大道上走得通：出生点朝下城（yaw π）按住「前」4 秒
	player.global_position = sp + Vector3(0, 0.5, 0)
	player.call("face_now", PI)
	var rig: Node = m.get("cam")
	rig.call("snap", PI, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _secs(0.5)
	var p0 := player.global_position
	Input.action_press("move_forward")
	await _secs(4.0)
	Input.action_release("move_forward")
	var walked := Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	var dz := player.global_position.z - p0.z
	res.append(["第五大道上走得通（朝下城）", walked > 12.0 and dz > 8.0, "4 秒走了 %.1f 米（z %+.1f）" % [walked, dz]])
	# 9) 出不了数据范围：放到数据外，几帧后被夹回来
	var cr := Vector2(float(d.get("lo").x) + 20.0, float(d.get("lo").y) + 20.0)
	player.global_position = Vector3(cr.x, 30.0, cr.y)
	await _secs(0.3)
	var pp := player.global_position
	res.append(["出不了数据范围", bool(d.call("in_data", pp.x, pp.z, 25.0)), "(%.0f, %.0f)" % [pp.x, pp.z]])
	player.global_position = sp + Vector3(0, 0.5, 0)
	var fails := 0
	for it: Array in res:
		print("[ny-check] %s %s %s" % ["ok  " if it[1] else "FAIL", it[0], it[2]])
		fails += 0 if it[1] else 1
	print("[ny-check] 共 %d 项，失败 %d" % [res.size(), fails])


func _views(lv: Node) -> Array:
	var d: Object = lv.get("data")
	var sp: Vector3 = lv.call("spawn_point")
	var lmm: Dictionary = d.get("meta")["landmark_models"]
	var esb := Vector3(float(lmm["Empire State Building"]["x"]), 0, float(lmm["Empire State Building"]["z"]))
	var chr := Vector3(float(lmm["Chrysler Building"]["x"]), 0, float(lmm["Chrysler Building"]["z"]))
	var onev := Vector3(float(lmm["One Vanderbilt"]["x"]), 0, float(lmm["One Vanderbilt"]["z"]))
	var tsq2 := _lm(d, "Times Square")
	var tsq := Vector3(tsq2.x, 0, tsq2.y)
	var cpt2 := _lm(d, "Central Park Tower")
	var cpt := Vector3(cpt2.x, 0, cpt2.y)
	var rv := _river(d, -900.0)
	var hud := Vector3(rv.x, 0, rv.y) if rv.x < 1.0e8 else Vector3(-1800, 0, -900)
	return [
		# 名字, 机位, 看向, 街上（> 0 = 吸到附近空着的路面上、眼高这么多米；看向的 y < 1 = 平视）
		["1fifth", Vector3(sp.x, 0, sp.z + 6.0), Vector3(sp.x - 30.0, 0, sp.z + 400.0), 1.7],
		["2over", Vector3(sp.x - 160.0, 330.0, sp.z - 380.0), esb + Vector3(0, 120, 0), 0.0],
		["3core", Vector3(120.0, 1150.0, 900.0), Vector3(0, 0, 0), 0.0],
		["4tsq", tsq + Vector3(0, 0, 110.0), tsq + Vector3(-10.0, 30.0, -200.0), 1.7],
		["5esbtop", esb + Vector3(150.0, 430.0, -160.0), esb + Vector3(0, 380.0, 0), 0.0],
		["6chrysler", chr + Vector3(-150.0, 300.0, -170.0), chr + Vector3(0, 255.0, 0), 0.0],
		["7onev", onev + Vector3(-120.0, 0, 90.0), onev + Vector3(0, 260.0, 0), 1.7],
		["8hudson", hud + Vector3(-150.0, 40.0, 300.0), hud + Vector3(1400.0, 120.0, 300.0), 0.0],
		["9cpark", cpt + Vector3(200.0, 380.0, -900.0), cpt + Vector3(0, 80.0, 700.0), 0.0],
		["10street", Vector3(sp.x - 140.0, 0, sp.z + 40.0), Vector3(sp.x - 400.0, 0, sp.z + 30.0), 1.7],
	]


## 附近空着的路面：从 p 往外一圈圈找，脚下和前后左右 4 米都没有盒子（楼 / 车 / 设备），且朝 dir 平看 70 米不撞楼的点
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
		if float(lv.call("floor_at", x + o.x, z + o.y)) > t + 0.3:
			return false
	return true


func _clear(lv: Node, d: Object, x: float, z: float, dir: Vector2) -> bool:
	if dir.length() < 0.01:
		return true
	var u := dir.normalized()
	var a := 4.0
	while a <= 70.0:
		var qx := x + u.x * a
		var qz := z + u.y * a
		var t := float(d.call("terrain", qx, qz))
		if float(lv.call("floor_at", qx, qz)) > t + 2.5:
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
	await m.call("_shot", "ny_%s_0spawn" % tag)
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
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ny-view="):
			# 调试：只拍一个自定义机位 --ny-view=x,y,z,lx,ly,lz（y ≤ 0 = 吸到街上、眼高 -y）
			var f := a.get_slice("=", 1).split_floats(",")
			vs = [["v", Vector3(f[0], maxf(f[1], 0.0), f[2]), Vector3(f[3], f[4], f[5]), -f[1] if f[1] <= 0.0 else 0.0]]
	for v: Array in vs:
		_place(lv, fc, v)
		print("[ny-shot] %s 机位 %s 看 %s" % [v[0], fc.global_position.snapped(Vector3.ONE * 0.1), (v[2] as Vector3).snapped(Vector3.ONE)])
		await _secs(0.6)
		await m.call("_shot", "ny_%s_%s" % [tag, v[0]])
	cam.get("cam").make_current()
	fc.queue_free()
	player.visible = true
	for c: Node in hidden:
		(c as CanvasLayer).visible = true


func _place(lv: Node, fc: Camera3D, v: Array) -> void:
	var cp: Vector3 = v[1]
	var lp: Vector3 = v[2]
	var eye := float(v[3])
	if eye > 0.0:
		cp = _street(lv, cp, Vector2(lp.x - cp.x, lp.z - cp.z))
		cp.y = float(lv.call("ground", cp.x, cp.z)) + eye
		if lp.y < 1.0:
			lp = Vector3(lp.x, cp.y + 6.0, lp.z)
		else:
			lp.y += cp.y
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
	print("[ny-perf] %s：平均 %.1f ms（%d FPS）p95 %.1f ms 最长 %.1f ms，绘制调用 %d，图元 %d" % [label, sum / ts.size(), int(1000.0 / (sum / ts.size())),
			ts[int(ts.size() * 0.95)], ts[ts.size() - 1],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _perf(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	await _measure("出生点（第五大道，朝帝国大厦）", 3.0)
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	lv.add_child(fc)
	fc.make_current()
	var vs := _views(lv)
	for v: Array in vs:
		if str(v[0]) in ["2over", "3core", "4tsq", "9cpark", "10street"]:
			_place(lv, fc, v)
			await _measure(str(v[0]), 3.0)
	cam.get("cam").make_current()
	fc.queue_free()
	await _measure("出生点（第二遍）", 3.0)
