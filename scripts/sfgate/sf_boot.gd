extends Node
## SF-01 金门大桥关卡的入口。**不改 main.gd**：单独一个场景 scripts/sfgate/sfgate_test.tscn（= 主场景 + 这个节点），
## `Godot --path . res://scripts/sfgate/sfgate_test.tscn` 启动：正常开机到主城后，这里把人送进金门大桥（照 city_boot._enter 做一遍）。
## 自检：
##   `-- --sf-shot [--tag=名]`  进图后拍一张玩家视角，再用自由镜头拍几个机位（_shots/preview/sf_<名>_*.jpg），打印 [sf-check] 后退出
##   `-- --sf-check`            只跑数值检查（桥面能站、桥下飞不穿桥面、塔腿是墙、出生点落在桥面上），打印后退出
##   `-- --sf-perf`             出生点（玩家镜头）/ 远景全桥 / 核心区俯视 各量 3 秒帧时间（平均 / p95 / 最长），打印 [sf-perf] 后退出
##   `-- --sf-stats`            一直显示统计（J 键开关）；K 回出生点
##   `-- --sf-wreck [--tag=名]` SF-02 战损大桥：先跑战损那几项检查（[sf-wreck]：刷怪点空场、桥面不跳不飞南北走得通、破洞能掉下去也能飞上来、
##                              加宽后的桥边能站），再沿桥每个段落拍一张平视 + 每 150 米一张俯视（_shots/preview/sfw_<名>_*.jpg），退出
##   `-- --sf-wreck-check`      只跑上面的检查（可以 --headless）
##   `-- --dk-shot [--tag=名]`  DK-02 场景破坏画面自检：Letterman 园区打洞 + 打塌一栋楼，拍 _shots/preview/dk_<名>_*.jpg，退出（_tasks/perf/dk_bench.gd）
##   `-- --dk-bench [--dk-players=100 --dk-secs=30]`  百人同场破坏压测，打印 [dk-bench] 一行 JSON，退出
##   `-- --brk-shot [--tag=名]`  DK-04 桥上整件道具打碎自检：车（碰撞 / 连锁）、相邻路障、叠着的集装箱，打印 [brk-check]、拍 brk_<名>_*.jpg，退出

var m: Node

const STREET := Vector2(892.0, 2928.0)        # 城区街景机位：Richmond 一条南北向的街（烘焙后按地类图挑的）
const STREET_D := Vector2(0.0, -1.0)
const LEVEL := "res://scripts/sfgate/sf_level.gd"
const LevelPack := preload("res://scripts/content/level_pack.gd")
# 压测只由开发场景触发，随自检脚本移出正式包。
const DkBench := preload("res://_tasks/perf/dk_bench.gd")


func _ready() -> void:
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
		push_error("[sfgate] 关卡脚本载入失败")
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
		push_error("[sfgate] 没进去")
		return
	print("[sfgate] 已进入 | ", str(lv.call("stats_text")).replace("\n", " | "))
	if args.has("--sf-shot"):
		await _check(lv)
		await _shots(lv)
		get_tree().quit()
	elif args.has("--sf-check"):
		await _check(lv)
		get_tree().quit()
	elif args.has("--sf-perf"):
		await _perf(lv)
		get_tree().quit()
	elif args.has("--sf-wreck") or args.has("--sf-wreck-check"):
		await _wreck_check(lv)
		if args.has("--sf-wreck"):
			await _wreck_shots(lv)
		get_tree().quit()
	elif args.has("--dk-shot"):
		await DkBench.shot(lv, m)
		get_tree().quit()
	elif args.has("--dk-bench"):
		await DkBench.bench(lv, m)
		get_tree().quit()
	elif args.has("--brk-shot"):
		# DK-04 桥上整件道具打碎（load()，不 preload）
		await (load("res://scripts/destruct_kit/dk_break_test.gd") as GDScript).call("run", lv, m)
		get_tree().quit()


func _enter(scr: GDScript) -> Node:
	m.set("_switching", true)
	m.set("_level_id", "sfgate")
	var ui: Node = m.get("level_ui")
	var player: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var hud: Node = m.get("hud")
	# 测试场景同样先等必需包，失败时还没动大厅，直接交还即可。
	var prepared: Dictionary = await LevelPack.open(get_tree(), "map_sfgate", "旧金山", Callable(ui, "set_loading"))
	if prepared.is_empty():
		m.set("_switching", false)
		return null
	await ui.call("fade", 1.0, 0.45)
	ui.call("set_loading", "旧金山 · 金门大桥 · 载入中")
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
	lv.name = "SfGate"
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
	var ua := OS.get_cmdline_user_args()
	var auto := ua.has("--sf-shot") or ua.has("--sf-check") or ua.has("--sf-wreck") or ua.has("--sf-wreck-check") or ua.has("--sf-perf") or ua.has("--dk-shot") or ua.has("--dk-bench") or ua.has("--brk-shot")
	if bool(cam.get("capture_mouse")) and not auto:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await ui.call("fade", 0.0, 0.5)
	m.set("_switching", false)
	return lv


## 数值检查：打印 [sf-check] 每项 ok / FAIL
func _check(lv: Node) -> void:
	var d = lv.get("data")
	var br: Node = lv.get("bridge")
	var player: Node3D = m.get("player")
	var res := []
	# 1) 出生点：人站了 2 秒，脚下 = 桥面
	await _secs(2.0)
	var sp: Vector3 = lv.call("spawn_point")
	var py := player.global_position.y
	res.append(["出生点站在桥面上", absf(py - sp.y) < 0.6, "脚 %.2f 桥面 %.2f" % [py, sp.y]])
	# 2) 主跨中点：桥面高 ≈ 71、桥下水面 0、桥下往上飞被桥底挡住
	var dss: PackedFloat32Array = br.get("deck_s")
	var total: float = dss[dss.size() - 1]
	var tn: Array = d.meta["bridge"]["tower_n"]
	var ts: Array = d.meta["bridge"]["tower_s"]
	var mid := (Vector2(float(tn[0]), float(tn[1])) + Vector2(float(ts[0]), float(ts[1]))) * 0.5
	var smid := float(br.call("s_of", mid))
	var q: Array = br.call("at_s", smid)
	var c: Vector3 = q[0]
	# 战损版主跨正中的东半幅是塌掉的大洞：改在西半幅（+u 8 米）量
	var qd: Vector2 = q[1]
	c += Vector3(-qd.y, 0, qd.x) * 8.0
	var fa := float(lv.call("floor_at", c.x, c.z, c.y + 0.5))
	res.append(["主跨中点桥面", absf(fa - c.y) < 0.3 and c.y > 65.0, "floor %.2f 桥面 %.2f" % [fa, c.y]])
	var fw := float(lv.call("floor_at", c.x, c.z, 1.0))
	res.append(["桥下是海面", absf(fw - 0.0) < 0.3, "floor %.2f" % fw])
	var cap := float(lv.call("y_cap", Vector3(c.x, 10.0, c.z)))
	res.append(["桥下往上飞顶到桥底", cap < c.y - 7.0 and cap > 40.0, "y_cap %.1f" % cap])
	# 3) 塔腿是实心的、塔门中间是空的
	var ax := Vector2(float(d.meta["bridge"]["axis"][0]), float(d.meta["bridge"]["axis"][1]))
	var r := Vector2(-ax.y, ax.x)
	var leg := Vector2(float(ts[0]), float(ts[1])) + r * (float(br.get("cable_gap")) * 0.5)
	res.append(["南塔腿是实心", bool(lv.call("solid_at", Vector3(leg.x, 120.0, leg.y))), ""])
	var gate := Vector2(float(ts[0]), float(ts[1]))
	res.append(["南塔门洞能穿", not bool(lv.call("solid_at", Vector3(gate.x, 100.0, gate.y))), ""])
	# 4) 楼：有楼的地方 floor 抬高
	var b0: Dictionary = (d.meta["buildings"] as Array)[0]
	var fb := float(lv.call("floor_at", float(b0["x"]), float(b0["z"])))
	res.append(["楼顶能站", fb >= float(b0["base"]) + float(b0["h"]) - 0.5, "floor %.1f 楼顶 %.1f" % [fb, float(b0["base"]) + float(b0["h"])]])
	# 5) 桥面连续：沿桥每 5 米查 floor，相邻差 < 1.2（走得过去）。SF-02 起桥面上摆了车和掩体：中线上正好压着东西的那一步不算
	#    （「绕得过去」另有 --sf-wreck-check 的整桥寻路）
	var worst := 0.0
	var prev := NAN
	var s := 5.0
	while s < total - 5.0:
		var qq: Array = br.call("at_s", s)
		var cc: Vector3 = qq[0]
		var f := float(lv.call("floor_at", cc.x, cc.z, cc.y + 0.5))
		if absf(f - cc.y) > 0.3:
			prev = NAN
		else:
			if not is_nan(prev):
				worst = maxf(worst, absf(f - prev))
			prev = f
		s += 5.0
	res.append(["桥面沿线高差（5 米一步）", worst < 1.2, "最大 %.2f 米、全长 %.0f 米" % [worst, total]])
	# 6) 第二版城区：三层高度在交界处接得上（核心 ↔ 城区、城区 ↔ 远景，交界两侧各 0.2 米比一下）
	var core: Dictionary = d.meta["core"]
	var md: Dictionary = d.meta["mid"]
	var seams := [[float(core["x0"]), float(core["z0"]), float(core["size"])], [float(md["x0"]), float(md["z0"]), float(md["size"]) - 4.0]]
	var seam_w := 0.0
	for sm: Array in seams:
		var x0: float = sm[0]
		var z0: float = sm[1]
		var sz: float = sm[2]
		var t := 3.0
		while t < sz - 3.0:
			for e: Array in [[x0 + t, z0, 0.0, 1.0], [x0 + t, z0 + sz, 0.0, 1.0], [x0, z0 + t, 1.0, 0.0], [x0 + sz, z0 + t, 1.0, 0.0]]:
				var ex: float = e[0]
				var ez: float = e[1]
				var ha: float = d.terrain(ex - float(e[2]) * 0.2, ez - float(e[3]) * 0.2)
				var hb: float = d.terrain(ex + float(e[2]) * 0.2, ez + float(e[3]) * 0.2)
				if ha > 0.5 or hb > 0.5:
					seam_w = maxf(seam_w, absf(ha - hb))
			t += 7.0
	res.append(["三层地形交界接得上", seam_w < 1.5, "最大差 %.2f 米" % seam_w])
	# 7) 城区：街区里的楼（u = 1）楼顶能站、街上是地面、在城区精细层
	var bu: Dictionary = {}
	for bb: Dictionary in d.meta["buildings"]:
		if int(bb.get("u", 0)) == 1 and not bb.has("parts") and float(bb["w"]) > 8.0 and float(bb["d"]) > 8.0:
			bu = bb
			break
	var fu := float(lv.call("floor_at", float(bu["x"]), float(bu["z"])))
	var top_u := float(bu["base"]) + float(bu["h"])
	res.append(["城区联排楼顶能站", absf(fu - top_u) < 0.6, "floor %.1f 楼顶 %.1f" % [fu, top_u]])
	var fs := float(lv.call("floor_at", STREET.x, STREET.y))
	var gs: float = d.terrain(STREET.x, STREET.y)
	res.append(["城区街上是地面", absf(fs - gs) < 0.3 and int(d.tier(STREET.x, STREET.y)) == 1, "floor %.2f 地面 %.2f 层 %d" % [fs, gs, int(d.tier(STREET.x, STREET.y))]])
	# 8) 城区街上走得通：人放到街上、镜头朝北（yaw 0 = 朝 -z），按住「前」4 秒
	player.global_position = Vector3(STREET.x, gs + 1.0, STREET.y)
	player.call("face_now", 0.0)
	var rig: Node = m.get("cam")
	rig.call("snap", 0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _secs(0.5)
	var p0 := player.global_position
	Input.action_press("move_forward")
	await _secs(4.0)
	Input.action_release("move_forward")
	var walked := Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	res.append(["城区街上走得通", walked > 12.0, "4 秒走了 %.1f 米" % walked])
	var fails := 0
	for it: Array in res:
		print("[sf-check] %s %s %s" % ["ok  " if it[1] else "FAIL", it[0], it[2]])
		fails += 0 if it[1] else 1
	print("[sf-check] 共 %d 项，失败 %d" % [res.size(), fails])


func _shots(lv: Node) -> void:
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	# 玩家视角（出生点）
	await _secs(1.0)
	await m.call("_shot", "sf_%s_0spawn" % tag)
	var hud: Node = m.get("hud")
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var d = lv.get("data")
	var ts: Array = d.meta["bridge"]["tower_s"]
	var tn: Array = d.meta["bridge"]["tower_n"]
	var TS := Vector3(float(ts[0]), 0, float(ts[1]))
	var TN := Vector3(float(tn[0]), 0, float(tn[1]))
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	fc.near = 0.3
	lv.add_child(fc)
	fc.make_current()
	var views := [
		# 名字, 机位, 看向
		["1wide", Vector3(760, 70, 380), (TS + TN) * 0.5 + Vector3(0, 70, 0)],
		["2tower", TS + Vector3(260, 110, 170), TS + Vector3(0, 120, -60)],
		["3core", Vector3(120, 520, 820), Vector3(-40, 0, 40)],
		["4under", TS + Vector3(90, 6, -260), TS + Vector3(-10, 55, -40)],
		["5deck", TS + Vector3(-4, 72, 170), TS + Vector3(0, 150, 0)],
		["6fort", Vector3(120, 26, 40), Vector3(-50, 30, -30)],
		["7north", TN + Vector3(420, 160, 300), TN + Vector3(-200, 60, -300)],
		# 第二版接进来的普雷西迪奥城区（合并图像素 → 关卡坐标 = 像素 − (1856, 2808)）
		["8city", Vector3(744, 300, 1850), Vector3(744, 40, 2650)],
		["9street", Vector3(STREET.x, 0, STREET.y), Vector3(STREET.x + STREET_D.x * 200.0, 0, STREET.y + STREET_D.y * 200.0)],
		["10post", Vector3(2100, 140, 700), Vector3(2450, 40, 1150)],
		["11back", Vector3(700, 160, 2300), TS + Vector3(0, 120, 0)],
	]
	for v: Array in views:
		var cp: Vector3 = v[1]
		if cp.y < 1.0:
			# 街上平视：站在地面 1.7 米高，看向同高的远处
			cp.y = float(lv.call("ground", cp.x, cp.z)) + 1.7
			var lp: Vector3 = v[2]
			v[2] = Vector3(lp.x, cp.y + 4.0, lp.z)
		fc.global_position = cp
		fc.look_at(v[2], Vector3.UP)
		await _secs(0.6)
		await m.call("_shot", "sf_%s_%s" % [tag, v[0]])
	cam.get("cam").make_current()
	fc.queue_free()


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
	print("[sf-perf] %s：平均 %.1f ms（%d FPS）p95 %.1f ms 最长 %.1f ms，绘制调用 %d，图元 %d" % [label, sum / ts.size(), int(1000.0 / (sum / ts.size())),
			ts[int(ts.size() * 0.95)], ts[ts.size() - 1],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _perf(lv: Node) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	await _measure("出生点（桥面，朝北）", 3.0)
	var d = lv.get("data")
	var ts: Array = d.meta["bridge"]["tower_s"]
	var tn: Array = d.meta["bridge"]["tower_n"]
	var mid := (Vector3(float(ts[0]), 0, float(ts[1])) + Vector3(float(tn[0]), 0, float(tn[1]))) * 0.5
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	lv.add_child(fc)
	fc.make_current()
	fc.global_position = Vector3(760, 70, 380)
	fc.look_at(mid + Vector3(0, 70, 0), Vector3.UP)
	await _measure("远景全桥（东南岸）", 3.0)
	fc.global_position = Vector3(120, 520, 820)
	fc.look_at(Vector3(-40, 0, 40), Vector3.UP)
	await _measure("核心区俯视", 3.0)
	# 第二版的城区：Presidio 上空往南看 Richmond，和街上平视
	fc.global_position = Vector3(744, 300, 1850)
	fc.look_at(Vector3(744, 40, 2650), Vector3.UP)
	await _measure("城区俯瞰（往南）", 3.0)
	var gy := float(lv.call("ground", STREET.x, STREET.y)) + 1.7
	fc.global_position = Vector3(STREET.x, gy, STREET.y)
	fc.look_at(Vector3(STREET.x + STREET_D.x * 200.0, gy + 4.0, STREET.y + STREET_D.y * 200.0), Vector3.UP)
	await _measure("城区街上", 3.0)
	# 桥面上的固定机位（2026-12-14）：出生点那两项用的是主角的镜头，隐藏窗口偶尔会收到真人的鼠标、镜头一转数字就没法前后比
	# （转去看城区时绘制调用 / 图元直接翻倍）。量桥面布景的开销看这两项：南锚碇朝北 = 出生点那个视角，主跨中朝北 = 模型最密的一段
	var br: Node = lv.get("bridge")
	for e: Array in [["桥面南锚碇朝北（固定机位）", 2400.0], ["桥面主跨中朝北（固定机位）", 1520.0]]:
		var bq: Array = br.call("at_s", float(e[1]))
		var bq2: Array = br.call("at_s", float(e[1]) - 120.0)
		fc.global_position = (bq[0] as Vector3) + Vector3(0.0, 3.0, 0.0)
		fc.look_at((bq2[0] as Vector3) + Vector3(0.0, 2.0, 0.0), Vector3.UP)
		await _measure(str(e[0]), 3.0)
	cam.get("cam").make_current()
	fc.queue_free()
	# 出生点再量一遍：第一遍刚进图，着色器 / 阴影图还在热身，数字偏高
	await _measure("出生点（第二遍）", 3.0)


# ---------- SF-02 战损大桥：检查 + 定妆 ----------

## 这一点是不是「光桥面」（没压着东西、不在洞上）：脚下 = 桥面（人行道高 0.25）
func _bare(lv: Node, br: Node, s: float, u: float) -> bool:
	var q: Array = br.call("at_s", s)
	var c: Vector3 = q[0]
	var d: Vector2 = q[1]
	var x := c.x - d.y * u
	var z := c.z + d.x * u
	var f := float(lv.call("floor_at", x, z, c.y + 0.5))
	return f - c.y > -0.3 and f - c.y < 0.4


func _wreck_check(lv: Node) -> void:
	var br: Node = lv.get("bridge")
	var wr: Node = br.get("wreck")
	var d = lv.get("data")
	var res := []
	var dss: PackedFloat32Array = br.get("deck_s")
	var total: float = dss[dss.size() - 1]
	var hw := float(br.get("deck_w")) * 0.5
	var rw := float(br.call("road_hw"))
	# 1) 加宽：主跨中点两侧人行道外沿能站、再往外就是海
	var smid := total * 0.5
	var q: Array = br.call("at_s", smid)
	var c: Vector3 = q[0]
	var dv: Vector2 = q[1]
	var okw := true
	for sd: float in [-1.0, 1.0]:
		var fx := float(lv.call("floor_at", c.x - dv.y * sd * (hw - 0.6), c.z + dv.x * sd * (hw - 0.6), c.y + 0.5))
		var fo := float(lv.call("floor_at", c.x - dv.y * sd * (hw + 1.0), c.z + dv.x * sd * (hw + 1.0), c.y + 0.5))
		okw = okw and absf(fx - c.y) < 0.5 and fo < 1.0
	res.append(["桥面宽 %.0f 米（路面 %.0f）：两侧外沿能站、再往外是海" % [hw * 2.0, rw * 2.0], okw, ""])
	# 2) 刷怪点空场：每个点周围 6 米一圈都是光桥面
	var camps: Array = wr.get("camps")
	var bad := 0
	for cs: float in camps:
		for k in 12:
			var an := TAU * float(k) / 12.0
			for rr: float in [0.0, 3.0, 6.0]:
				if not _bare(lv, br, cs + cos(an) * rr, sin(an) * rr):
					bad += 1
	res.append(["桥面刷怪点 %d 处周围 6 米是空场" % camps.size(), bad == 0 and camps.size() >= 10, "被占的采样点 %d" % bad])
	# 3) 只逛模式的出生点周围是空的
	var ks: PackedFloat32Array = br.call("key_s")
	var sp_bad := 0
	for k in 8:
		if not _bare(lv, br, ks[3] + 40.0 + cos(TAU * float(k) / 8.0) * 5.0, sin(TAU * float(k) / 8.0) * 5.0):
			sp_bad += 1
	res.append(["出生点周围 5 米是空的", sp_bad == 0, "被占 %d" % sp_bad])
	# 4) 整座桥不跳不飞南北走得通：1.5 米一格，格子和它四周 0.5 米都是光桥面才算能站，四邻连通，从南头搜到北头
	var t0 := Time.get_ticks_msec()
	var step := 1.5
	var ns := int((total - 16.0) / step)
	var nu := int((rw * 2.0 - 1.0) / step)
	var ok := PackedByteArray()
	ok.resize(ns * nu)
	for i in ns:
		for j in nu:
			var s := 8.0 + float(i) * step
			var u := -rw + 0.5 + (float(j) + 0.5) * step
			var good := _bare(lv, br, s, u)
			if good:
				for o: Vector2 in [Vector2(0.5, 0.0), Vector2(-0.5, 0.0), Vector2(0.0, 0.5), Vector2(0.0, -0.5)]:
					if not _bare(lv, br, s + o.x, u + o.y):
						good = false
						break
			ok[i * nu + j] = 1 if good else 0
	var seen := PackedByteArray()
	seen.resize(ns * nu)
	var queue := PackedInt32Array()
	for j in nu:
		var k0 := (ns - 1) * nu + j
		if ok[k0] == 1:
			seen[k0] = 1
			queue.append(k0)
	var head := 0
	var far_i := ns - 1
	while head < queue.size():
		var k1 := queue[head]
		head += 1
		var i1 := k1 / nu
		var j1 := k1 % nu
		far_i = mini(far_i, i1)
		for o2: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var i2 := i1 + o2.x
			var j2 := j1 + o2.y
			if i2 < 0 or i2 >= ns or j2 < 0 or j2 >= nu:
				continue
			var k2 := i2 * nu + j2
			if ok[k2] == 1 and seen[k2] == 0:
				seen[k2] = 1
				queue.append(k2)
	# 每一排能走的最窄处（瓶颈有多窄）
	var narrow := 999
	var narrow_s := 0.0
	for i in ns:
		var cnt := 0
		for j in nu:
			if seen[i * nu + j] == 1:
				cnt += 1
		if cnt < narrow:
			narrow = cnt
			narrow_s = 8.0 + float(i) * step
	# `--walk-map=<png 路径>`：把「能站 / 走得到」的格子存成一张图（横 = 沿桥，左北右南；白 = 走得到、黄 = 能站但走不到、黑 = 挡住 / 洞）
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--walk-map="):
			var img := Image.create(ns, nu, false, Image.FORMAT_RGB8)
			for i in ns:
				for j in nu:
					var k3 := i * nu + j
					img.set_pixel(i, j, Color.WHITE if seen[k3] == 1 else (Color(1.0, 0.8, 0.1) if ok[k3] == 1 else Color(0.1, 0.1, 0.14)))
			img.save_png(arg.get_slice("=", 1))
	res.append(["桥面不跳不飞从南头走到北头", far_i == 0, "最北到 s=%.0f；最窄处约 %.1f 米（s=%.0f）；寻路 %d ms" % [8.0 + float(far_i) * step, float(narrow) * step, narrow_s, Time.get_ticks_msec() - t0]])
	# 5) 破洞：洞中心从桥面高度看脚下是海、从海面往上飞不会被桥底挡住；洞边一步之外是桥面
	var holes: Array = br.get("holes")
	var hbad := 0
	for h: Array in holes:
		var hs := (float(h[0]) + float(h[1])) * 0.5
		var hu := (float(h[2]) + float(h[3])) * 0.5
		if absf(hu) > hw - 1.0:
			hu = signf(hu) * (hw - 1.0)
		var q2: Array = br.call("at_s", hs)
		var c2: Vector3 = q2[0]
		var d2: Vector2 = q2[1]
		var hx := c2.x - d2.y * hu
		var hz := c2.z + d2.x * hu
		# 洞里可能正好有一根能走的钢梁（顶面在桥面下 0.4 米）：那也算「不是桥面」
		var fl := float(lv.call("floor_at", hx, hz, c2.y + 0.5))
		if fl > c2.y - 0.2:
			hbad += 1
	var hq: Array = br.call("at_s", 1857.0)
	var hc: Vector3 = hq[0]
	var hd: Vector2 = hq[1]
	var cap := float(lv.call("y_cap", Vector3(hc.x - hd.y * -9.5, 10.0, hc.z + hd.x * -9.5)))
	var cap2 := float(lv.call("y_cap", Vector3(hc.x - hd.y * 6.0, 10.0, hc.z + hd.x * 6.0)))
	res.append(["破洞 %d 块：洞里脚下不是桥面；一号弹坑能从海面飞上来、旁边的桥底照样挡头" % holes.size(), hbad == 0 and cap > hc.y + 5.0 and cap2 < hc.y - 5.0,
			"没挖穿的 %d；洞下 y_cap %.0f、洞旁 y_cap %.0f（桥面 %.0f）" % [hbad, cap, cap2, hc.y]])
	# 6) 断桥上的钢梁能站（顶面在桥面下半米左右）
	var gq: Array = br.call("at_s", 1385.0)
	var gc: Vector3 = gq[0]
	var gd: Vector2 = gq[1]
	var gf := float(lv.call("floor_at", gc.x - gd.y * -6.0, gc.z + gd.x * -6.0, gc.y + 0.5))
	res.append(["断桥上的钢梁能站", absf(gf - (gc.y - 0.42)) < 0.2, "钢梁顶 %.2f 桥面 %.2f" % [gf, gc.y]])
	# 7) 统计
	print("[sf-wreck] 战损布景：实心盒子 %d、三角形 %d、烟 / 火 %d；全关实心盒子 %d" % [int(wr.get("solids")), int(wr.get("tris")), (wr.get("burns") as Array).size(), int(d.box_count())])
	var fails := 0
	for it: Array in res:
		print("[sf-wreck] %s %s %s" % ["ok  " if it[1] else "FAIL", it[0], it[2]])
		fails += 0 if it[1] else 1
	print("[sf-wreck] 共 %d 项，失败 %d" % [res.size(), fails])


func _wreck_shots(lv: Node) -> void:
	var tag := "a"
	var only := ""                # --only=2 → 只拍名字以它开头的段落（改布局时快看，不拍俯视和全桥）
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	await _secs(1.0)
	if only == "":
		await m.call("_shot", "sfw_%s_00spawn" % tag)
	var hud: Node = m.get("hud")
	if hud != null and hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var br: Node = lv.get("bridge")
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	fc.near = 0.3
	lv.add_child(fc)
	fc.make_current()
	# 段落：名字, s, 机位在它南边多远（负的 = 从北往南看）, 机位横向, 机位高
	var beats := [["01toll", 2650.0, 44.0, -6.0, 13.0], ["02jam", 2500.0, 40.0, -2.0, 11.0], ["03anchor", 2356.0, 40.0, -6.0, 12.0],
		["04rig", 2288.0, 34.0, -8.0, 10.0], ["05bus", 2248.0, -34.0, 2.0, 9.0], ["06pillarA", 2100.0, 38.0, -4.0, 9.0],
		["07towerS", 2021.0, 46.0, -9.0, 10.0], ["08rescue", 1978.0, 34.0, 0.0, 10.0], ["09craterA", 1857.0, 34.0, 2.0, 13.0],
		["10convoy", 1738.0, 40.0, 4.0, 10.0], ["11boxes", 1615.0, 40.0, 0.0, 11.0], ["12heli", 1497.0, 36.0, 3.0, 11.0],
		["13break", 1385.0, 44.0, 6.0, 15.0], ["14breakN", 1385.0, -40.0, -8.0, 9.0], ["15pillarB", 1257.0, 40.0, 0.0, 10.0],
		["16edgeB", 1133.0, 34.0, 0.0, 11.0], ["17post", 1010.0, 42.0, 0.0, 11.0], ["18craterC", 895.0, 34.0, -4.0, 12.0],
		["19towerN", 775.0, 44.0, 0.0, 11.0], ["20north", 540.0, 40.0, 0.0, 10.0], ["21gantry", 312.0, 40.0, 0.0, 10.0],
		["22pillarC", 628.0, 38.0, -3.0, 10.0], ["23rigN", 470.0, 36.0, 0.0, 10.0],
		# 第二轮的模型道具：巨像、坠机、阵地北面的铁穹残骸（近一点、低一点看模型）
		["24titan", 1462.0, 30.0, 6.0, 8.0], ["25titanN", 1462.0, -26.0, 2.0, 5.0], ["26jet", 1538.0, 24.0, -2.0, 7.0],
		["27fallen", 975.0, 26.0, 2.0, 6.0], ["28drill", 2118.0, 22.0, 2.0, 6.0], ["29mech", 2606.0, -22.0, 0.0, 5.0],
		["2Afence", 1044.0, 24.0, 0.0, 6.0], ["2Bsteel", 1414.0, 20.0, -8.0, 5.0], ["2Cpillar", 1257.0, 16.0, 2.0, 3.0]]
	for b: Array in beats:
		if only != "" and not str(b[0]).begins_with(only):
			continue
		var q: Array = br.call("at_s", float(b[1]))
		var c: Vector3 = q[0]
		var q2: Array = br.call("at_s", float(b[1]) + float(b[2]))
		var c2: Vector3 = q2[0]
		var d2: Vector2 = q2[1]
		fc.global_position = c2 + Vector3(-d2.y, 0.0, d2.x) * float(b[3]) + Vector3(0.0, float(b[4]), 0.0)
		fc.look_at(c + Vector3(0.0, 1.5, 0.0), Vector3.UP)
		await _secs(0.5)
		await m.call("_shot", "sfw_%s_%s" % [tag, b[0]])
	if only != "":
		cam.get("cam").make_current()
		fc.queue_free()
		return
	# 人的高度：站在断桥南边往北看
	var pq: Array = br.call("at_s", 1420.0)
	var pc: Vector3 = pq[0]
	var pq2: Array = br.call("at_s", 1385.0)
	fc.global_position = pc + Vector3(0.0, 2.4, 0.0)
	fc.look_at((pq2[0] as Vector3) + Vector3(0.0, 2.0, 0.0), Vector3.UP)
	await _secs(0.5)
	await m.call("_shot", "sfw_%s_30eye" % tag)
	# 俯视：每 150 米一张，桥横在画面里（左北右南）
	var s := 2625.0
	var n := 0
	while s > 60.0:
		var tq: Array = br.call("at_s", s)
		var tc: Vector3 = tq[0]
		var td: Vector2 = tq[1]
		fc.global_position = tc + Vector3(0.0, 88.0, 0.0)
		fc.look_at(tc, Vector3(-td.y, 0.0, td.x))
		await _secs(0.4)
		await m.call("_shot", "sfw_%s_p%02d_%d" % [tag, n, int(s)])
		s -= 150.0
		n += 1
	# 全桥
	var d = lv.get("data")
	var ts: Array = d.meta["bridge"]["tower_s"]
	var tn: Array = d.meta["bridge"]["tower_n"]
	var TS := Vector3(float(ts[0]), 0, float(ts[1]))
	var TN := Vector3(float(tn[0]), 0, float(tn[1]))
	for v: Array in [["40wide", Vector3(760, 70, 380), (TS + TN) * 0.5 + Vector3(0, 70, 0)], ["41mid", (TS + TN) * 0.5 + Vector3(330, 170, 120), (TS + TN) * 0.5 + Vector3(0, 60, 0)],
			["42south", TS + Vector3(210, 130, 260), TS + Vector3(0, 60, 60)]]:
		fc.global_position = v[1]
		fc.look_at(v[2], Vector3.UP)
		await _secs(0.5)
		await m.call("_shot", "sfw_%s_%s" % [tag, v[0]])
	cam.get("cam").make_current()
	fc.queue_free()
