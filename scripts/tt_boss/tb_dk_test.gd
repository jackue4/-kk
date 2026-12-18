extends Node
## TB-01 环形楼破坏自检（东京铁塔 Boss 场外面那圈 22 栋楼 × DK，接线 scripts/tt_boss/tb_dk.gd）。
## 跑法：`… res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --tt-dk [--tag=名]`（tt_boot.gd 进图后 load() 这里；两档渲染器、--touch 各跑一遍）。
## 做什么：一栋楼炸三个洞（门洞 / 墙 / 屋顶）、一栋竖着犁成两半、一栋整栋推倒（dk_flatten）、一栋从楼脚打穿承重自己塌，
## 每步查 floor_at / solid_at / blocked / 真人走进洞里，然后 dk_reset 查全部复原、节点没多；整套再来一遍（Boss 重打）。
## 打印 [tt-dk] PASS / FAIL 和每一炸的毫秒数、最长帧；截图 _shots/preview/tt_dk_<名>_*.jpg。
## 故意不写 class_name。

var m: Node                      # main
var lv: Node                     # tt_level
var tb: Node                     # tb_dk.gd
var tag := "a"
var res: Array = []              # [名字, 过没过, 说明]
var fc: Camera3D
var _worst := 0.0                # 这一段里最长的一帧（毫秒）
var _ev: Array = []              # dk_collapsed 收到的 [i, centre, cut, alive]
var _ev2: Array = []             # dk_settled 收到的 [i, centre, cut]
var _blast_ms: Array = []
var _base_floor := {}            # 抽样点 → 没打之前的 floor_at
var _probe: Array = []           # 不能拆的楼上的抽样点
var _ring0: Array = []


func run(main: Node, level: Node) -> void:
	m = main
	lv = level
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
	tb = lv.get("_tb")
	var rm := RenderingServer.get_current_rendering_method()
	print("[tt-dk] 渲染器 %s · 手机档 %s" % [rm, str(bool(lv.get("mobile")))])
	_ok("DK 接上了（tb_dk.gd 建好、关卡有 dk）", tb != null and lv.get("dk") != null, "")
	if tb == null or lv.get("dk") == null:
		_report()
		return
	lv.connect("dk_collapsed", func(i: int, c: Vector3, cut: float, alive: bool) -> void: _ev.append([i, c, cut, alive]))
	lv.connect("dk_settled", func(i: int, c: Vector3, cut: float) -> void: _ev2.append([i, c, cut]))
	var st: Dictionary = tb.get("stats")
	var dkw: Node = lv.get("dk")
	print("[tt-dk] 建：共 %.0f ms（DK 世界 %.0f ms）· 档 %d · 完整楼网格 %d 块" % [float(st["build_ms"]), float(st["attach_ms"]), int(dkw.get("tier")), int(st["meshes"])])
	lv.call("goto_boss")
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hidden: Array = []
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			hidden.append(c)
	var player: Node3D = m.get("player")
	player.visible = false
	fc = Camera3D.new()
	fc.fov = 60.0
	fc.far = 7000.0
	fc.near = 0.3
	lv.add_child(fc)
	fc.make_current()
	await _secs(1.0)
	# ---- 没打之前
	_ring0 = lv.call("dk_ring")
	var alive_n := 0
	var roof_n := 0
	var d: Object = lv.get("data")
	for e: Dictionary in _ring0:
		alive_n += 1 if bool(e["alive"]) else 0
		var cx := (float(e["x0"]) + float(e["x1"])) * 0.5
		var cz := (float(e["z0"]) + float(e["z1"])) * 0.5
		for o: Vector2 in [Vector2.ZERO, Vector2(3.3, 2.3), Vector2(-4.4, -3.1), Vector2(5.2, -4.6)]:
			var k := Vector2(floorf(cx + o.x) + 0.5, floorf(cz + o.y) + 0.5)
			var f := float(lv.call("floor_at", k.x, k.y))
			_base_floor[k] = f
			roof_n += 1 if absf(f - float(d.call("solid_top", k.x, k.y))) < 0.01 and f >= float(e["top"]) - 0.01 and bool(lv.call("solid_at", Vector3(k.x, (float(e["base"]) + float(e["top"])) * 0.5, k.y))) else 0
	_ok("dk_ring：22 栋都立着", _ring0.size() == 22 and alive_n == 22, "%d 栋、立着 %d" % [_ring0.size(), alive_n])
	_ok("没打之前：楼顶能站、楼里是实心", roof_n == _base_floor.size(), "%d / %d 点" % [roof_n, _base_floor.size()])
	_pick_probes(d)
	var n0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_view_wide()
	await _secs(0.5)
	var draw0 := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await m.call("_shot", "tt_dk_%s_1intact" % tag)
	_view_close(_e(452))
	await _secs(0.4)
	await m.call("_shot", "tt_dk_%s_1intact_close" % tag)
	# 打不到环形楼的地方：返回 false、别的楼不变
	var tp: Vector3 = lv.get("tower_pos")
	var miss := bool(lv.call("dx_city_blast", Vector3(tp.x, tp.y + 12.0, tp.z), 4.0, 1.0, Vector3.ZERO, {}))
	var miss2 := false
	if not _probe.is_empty():
		var pv: Vector2 = _probe[0]
		miss2 = bool(lv.call("dx_city_blast", Vector3(pv.x, float(_base_floor[pv]) - 2.0, pv.y), 5.0, 1.0, Vector3.ZERO, {}))
	_ok("炸塔底 / 炸不能拆的楼：返回 false", not miss and not miss2, "塔底 %s 别的楼 %s" % [str(miss), str(miss2)])
	# ---- 两遍（第二遍 = Boss 重打）
	var counts: Array = [n0]
	for k in [1, 2]:
		await _cycle(k, draw0)
		await _secs(1.2)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	_ok("复原两遍节点没多（场景树节点数）", int(counts[2]) <= int(counts[1]) and int(counts[1]) <= n0 + 2, "开始 %d → 第一遍后 %d → 第二遍后 %d" % [counts[0], counts[1], counts[2]])
	# ---- 全圈一起推倒（Boss 转阶段的用法）：第一遍只量帧，第二遍先打塌半栋再推、截图
	await _mass(false)
	await _mass(true)
	# ---- 玩家自己的技能走 Destruct.blast（模式 4）
	var dx: GDScript = load("res://scripts/destruct.gd")
	var e0 := _e(450)
	var wp := Vector3(float(e0["x1"]) - 0.5, float(e0["base"]) + 5.0, (float(e0["z0"]) + float(e0["z1"])) * 0.5)
	var mode := int(dx.call("mode"))
	var did := bool(dx.call("blast", wp, 3.0, 1.0, Vector3(-1, 0, 0)))
	await _settle()
	_ok("Destruct 模式 4：技能的 Destruct.blast 打得动环形楼", mode == 4 and did and not bool(lv.call("solid_at", wp)), "模式 %d 打到 %s 洞里实心 %s" % [mode, str(did), str(bool(lv.call("solid_at", wp)))])
	lv.call("dk_ember", Color(1.0, 0.42, 0.10), 1.0)
	fc.global_position = wp + Vector3(13.0, 3.0, 4.0)
	fc.look_at(wp, Vector3.UP)
	await _secs(2.6)        # 等烟散
	await m.call("_shot", "tt_dk_%s_9ember" % tag)
	lv.call("dk_ember", Color(1.0, 0.42, 0.10), 0.0)
	lv.call("dk_reset")
	await _secs(0.3)
	_ok("最后再复原一次", _all_back() == "", _all_back())
	await _mem()
	# 调试版每句 print 都刷一次盘（日志文件）：载入 / dk_reset 里 DK 套件各打一句「[dk] 接上」，上面那些毫秒数里含着它
	var tp0 := Time.get_ticks_usec()
	for i in 5:
		print("[tt-dk] （量 print 要多久 %d）" % i)
	print("[tt-dk] 这台机器上一句 print 平均 %.1f ms" % (float(Time.get_ticks_usec() - tp0) / 5000.0))
	# ---- 收尾
	var cc: Node = cam.get("cam")
	(cc as Camera3D).make_current()
	fc.queue_free()
	player.visible = true
	lv.call("goto_boss")
	for c: Node in hidden:
		(c as CanvasLayer).visible = true
	_report()


func _cycle(k: int, draw0: int) -> void:
	var sfx := "" if k == 1 else "_retry"
	var H := _e(452)
	var T := _e(451)
	var F := _e(453)
	var N := _e(454)
	var player: Node3D = m.get("player")
	_ev.clear()
	_ev2.clear()
	_blast_ms.clear()
	await _frames(2)        # 上一步截图存盘的那一帧别算进来
	_worst = 0.0
	var dkw: Node = lv.get("dk")
	dkw.call("reset_stats")
	# ---- 1) 炸洞：朝广场那面墙（+z）的门洞、墙上一个、屋顶角上一个
	var base := float(H["base"])
	var top := float(H["top"])
	var hz := float(H["z1"])
	var hx := float(H["x0"]) + 4.0
	var p_door := Vector3(hx, base + 1.6, hz - 0.6)
	var p_wall := Vector3(float(H["x1"]) - 5.0, base + 6.5, hz - 0.3)
	var p_roof := Vector3(float(H["x1"]) - 3.0, top - 0.4, hz - 3.0)
	var out_a := Vector3(hx, base + 0.05, hz + 4.0)
	var in_b := Vector3(hx, base + 0.05, hz - 3.5)
	var was_blocked := bool(lv.call("blocked", out_a, in_b))
	var was_solid := bool(lv.call("solid_at", p_door))
	var roof0 := float(lv.call("floor_at", p_roof.x, p_roof.z))
	var hits := 0
	for it: Array in [[p_door, 3.0], [p_wall, 2.6], [p_roof, 3.2]]:
		hits += 1 if _blast(it[0], it[1], Vector3(0, 0, -1)) else 0
	await _settle()
	var hole_worst := _worst
	var roof1 := float(lv.call("floor_at", p_roof.x, p_roof.z))
	var in_floor := float(lv.call("floor_at", in_b.x, in_b.z, base + 0.5))
	_ok("炸洞%s：三炸都打到了楼" % sfx, hits == 3, "%d / 3" % hits)
	_ok("炸洞%s：洞里 solid_at 变假" % sfx, was_solid and not bool(lv.call("solid_at", p_door)) and not bool(lv.call("solid_at", p_wall)), "门洞 之前 %s 之后 %s" % [str(was_solid), str(bool(lv.call("solid_at", p_door)))])
	_ok("炸洞%s：屋顶的洞 floor_at 掉下去了" % sfx, roof0 >= top - 0.01 and roof1 < top - 0.9, "之前 %.1f 之后 %.1f（楼顶 %.0f）" % [roof0, roof1, top])
	_ok("炸洞%s：门洞能走进去（blocked / _clip / 楼里的地面）" % sfx,
			was_blocked and not bool(lv.call("blocked", out_a, in_b)) and (lv.call("_clip", Vector2(out_a.x, out_a.z), Vector2(in_b.x, in_b.z), out_a.y, false) as Vector2).distance_to(Vector2(in_b.x, in_b.z)) < 0.01 and absf(in_floor - base) < 0.05,
			"blocked 之前 %s 之后 %s · 楼里脚下 %.2f（地面 %.0f）· 头顶上限 %.1f" % [str(was_blocked), str(bool(lv.call("blocked", out_a, in_b))), in_floor, base, float(lv.call("y_cap", Vector3(in_b.x, base + 0.1, in_b.z)))])
	var wall_x := float(H["x1"]) - 8.0
	_ok("炸洞%s：旁边没打到的墙照样挡人" % sfx, bool(lv.call("blocked", Vector3(wall_x, base + 0.05, hz + 4.0), Vector3(wall_x, base + 0.05, hz - 3.5))), "")
	# 真人走：对着门洞走进楼里；对着完整的墙走不进去
	player.visible = true
	await _walk(out_a, Vector3(0, 0, -1), 9.0, 3.5)
	var pz1 := player.global_position.z
	await _walk(Vector3(wall_x, base + 0.05, hz + 4.0), Vector3(0, 0, -1), 9.0, 2.5)
	var pz2 := player.global_position.z
	player.visible = false
	lv.call("goto_boss")
	_ok("炸洞%s：人真的从门洞走进了楼里、撞完整的墙进不去" % sfx, pz1 < hz - 1.5 and pz2 > hz + 0.2, "走门洞停在 z %.1f、撞墙停在 z %.1f（墙在 z %.0f）" % [pz1, pz2, hz])
	if k == 1:
		_view_wide()
		await _secs(0.4)
		await m.call("_shot", "tt_dk_%s_2holes" % tag)
		_view_close(H)
		await _secs(0.4)
		await m.call("_shot", "tt_dk_%s_2holes_close" % tag)
		# 从屋顶上往下看屋顶的洞
		fc.global_position = Vector3(p_roof.x + 9.0, top + 9.0, p_roof.z + 12.0)
		fc.look_at(Vector3(p_roof.x - 2.0, top - 1.0, p_roof.z), Vector3.UP)
		await _secs(0.4)
		await m.call("_shot", "tt_dk_%s_2holes_roof" % tag)
	# ---- 2) 犁成两半：从屋顶到地面竖着切一道 5 米宽的缝
	var xm := (float(T["x0"]) + float(T["x1"])) * 0.5
	var zm := (float(T["z0"]) + float(T["z1"])) * 0.5
	var tt := float(T["top"])
	var tr_hit := 0
	var tr_n := 0
	await _frames(2)
	_worst = 0.0
	var y := float(T["base"]) + 1.0
	while y < tt + 1.5:
		var t0 := Time.get_ticks_usec()
		tr_hit += 1 if bool(lv.call("dx_city_trench", Vector3(xm, y, float(T["z1"]) + 3.0), Vector3(xm, y, float(T["z0"]) - 3.0), 5.0, 1.0)) else 0
		_blast_ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		tr_n += 1
		y += 3.0
		await _frames(1)
	await _settle(8.0)
	var trench_worst := _worst
	var slot_open := 0
	for yy: float in [float(T["base"]) + 2.0, float(T["base"]) + 7.0, tt - 1.0]:
		slot_open += 0 if bool(lv.call("solid_at", Vector3(xm, yy, zm))) else 1
	var ti := int(T["i"])
	var t_now: Dictionary = (lv.call("dk_ring") as Array)[ti]
	_ok("犁沟%s：每道都打到了、缝里从上到下是空的、缝里脚下 = 地面" % sfx, tr_hit == tr_n and slot_open == 3 and absf(float(lv.call("floor_at", xm, zm)) - float(T["base"])) < 0.05,
			"%d / %d 道 · 缝里空 %d / 3 · 脚下 %.2f" % [tr_hit, tr_n, slot_open, float(lv.call("floor_at", xm, zm))])
	_ok("犁沟%s：两半都还立着（没塌、两边还是实心、屋顶还能站）" % sfx,
			bool(t_now["alive"]) and bool(lv.call("solid_at", Vector3(float(T["x0"]) + 0.5, float(T["base"]) + 6.0, zm))) and bool(lv.call("solid_at", Vector3(float(T["x1"]) - 0.5, float(T["base"]) + 6.0, zm)))
			and absf(float(lv.call("floor_at", float(T["x0"]) + 2.5, zm)) - tt) < 0.01, "alive %s · 左半屋顶 %.1f" % [str(t_now["alive"]), float(lv.call("floor_at", float(T["x0"]) + 2.5, zm))])
	if k == 1:
		_view_wide()
		await _secs(0.4)
		await m.call("_shot", "tt_dk_%s_3trench" % tag)
		_view_close(T)
		await _secs(2.6)        # 等烟散
		await m.call("_shot", "tt_dk_%s_3trench_close" % tag)
	# ---- 3) 整栋推倒
	_view_wide()
	await _secs(0.3)
	_worst = 0.0
	var fi := int(F["i"])
	var tf := Time.get_ticks_usec()
	lv.call("dk_flatten", fi, Vector3(0, 0, -1))
	var flat_ms := float(Time.get_ticks_usec() - tf) / 1000.0
	var got := await _wait_ev(_ev, fi, 1.5)
	if k == 1:
		await _secs(0.9)
		await m.call("_shot", "tt_dk_%s_4falling" % tag)
	var done := await _wait_ev(_ev2, fi, 9.0)
	await _settle()
	var fall_worst := _worst
	var fcx := (float(F["x0"]) + float(F["x1"])) * 0.5
	var fcz := (float(F["z0"]) + float(F["z1"])) * 0.5
	var f_now: Dictionary = (lv.call("dk_ring") as Array)[fi]
	var ev: Array = _find_ev(_ev, fi)
	_ok("推倒%s：收到 dk_collapsed（序号 / 中心对）和 dk_settled" % sfx, got and done and not ev.is_empty() and (ev[1] as Vector3).distance_to(Vector3(fcx, float(F["base"]), fcz)) < 0.6 and not bool(ev[3]),
			"开塌 %s 落定 %s 中心 %s" % [str(got), str(done), str(ev[1]) if not ev.is_empty() else "-"])
	_ok("推倒%s：dk_ring 里不算立着了、占地上脚下 = 地面、原来楼里是空的、能直接走过去" % sfx,
			not bool(f_now["alive"]) and absf(float(lv.call("floor_at", fcx, fcz)) - float(F["base"])) < 0.05 and not bool(lv.call("solid_at", Vector3(fcx, float(F["base"]) + 8.0, fcz)))
			and not bool(lv.call("blocked", Vector3(fcx, float(F["base"]) + 0.05, float(F["z1"]) + 3.0), Vector3(fcx, float(F["base"]) + 0.05, float(F["z0"]) - 3.0))),
			"alive %s · 脚下 %.2f · cut %.1f" % [str(f_now["alive"]), float(lv.call("floor_at", fcx, fcz)), float(f_now["cut"])])
	var gone: PackedByteArray = tb.get("_gone")
	_ok("推倒%s：这栋的霓虹牌标成不画、别的楼的没动" % sfx, gone[int(F["bid"])] == 255 and gone[int(H["bid"])] == 0 and gone[int(T["bid"])] == 0, "")
	_ok("推倒%s：下落副本删干净了" % sfx, (lv.get("dk") as Node).call("fall_state", fi + 1).is_empty() and int((lv.get("dk") as Node).call("collapses_pending")) == 0, "")
	# ---- 4) 从楼脚打穿承重：自己塌
	var ni := int(N["i"])
	var ncx := (float(N["x0"]) + float(N["x1"])) * 0.5
	var ncz := (float(N["z0"]) + float(N["z1"])) * 0.5
	_blast(Vector3(ncx, float(N["base"]) + 2.0, ncz), 7.5, Vector3(1, 0, 0))
	var got_n := await _wait_ev(_ev, ni, 2.0)
	if not got_n:
		_blast(Vector3(ncx + 3.0, float(N["base"]) + 2.0, ncz), 7.5, Vector3(1, 0, 0))
		got_n = await _wait_ev(_ev, ni, 2.0)
	var done_n := await _wait_ev(_ev2, ni, 9.0)
	await _settle()
	var n_now: Dictionary = (lv.call("dk_ring") as Array)[ni]
	_ok("打穿楼脚%s：承重没了自己塌（收到信号、不算立着、占地能走）" % sfx, got_n and done_n and not bool(n_now["alive"]) and absf(float(lv.call("floor_at", ncx, ncz)) - float(N["base"])) < 0.05,
			"开塌 %s 落定 %s alive %s 脚下 %.2f" % [str(got_n), str(done_n), str(n_now["alive"]), float(lv.call("floor_at", ncx, ncz))])
	# ---- 不能拆的楼没受影响
	var same := 0
	for pv: Vector2 in _probe:
		same += 1 if absf(float(lv.call("floor_at", pv.x, pv.y)) - float(_base_floor[pv])) < 0.001 else 0
	var alive_n := 0
	for e: Dictionary in (lv.call("dk_ring") as Array):
		alive_n += 1 if bool(e["alive"]) else 0
	_ok("别的楼%s：不能拆的楼脚下高度没变、环形楼只少了推倒 / 打塌的那两栋" % sfx, same == _probe.size() and alive_n == 20, "%d / %d 点 · 立着 %d 栋" % [same, _probe.size(), alive_n])
	_view_wide()
	await _secs(0.5)
	var draw1 := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await m.call("_shot", "tt_dk_%s_%s" % [tag, "5collapsed" if k == 1 else "7retry"])
	# ---- 花销
	var st: Dictionary = (lv.get("dk") as Node).get("stats")
	var mx := 0.0
	var sum := 0.0
	for v: float in _blast_ms:
		mx = maxf(mx, v)
		sum += v
	print("[tt-dk] 花销%s：%d 次调用（炸 / 犁）平均 %.2f ms、最大 %.2f ms · dk_flatten 调用 %.2f ms · DK 同步最大 %.2f ms · DK 调度最大 %.2f ms/帧 · 最长帧：炸洞那几帧 %.1f ms、犁沟 %.1f ms、推倒到落定 %.1f ms%s · 绘制调用 %d → %d" % [
			sfx, _blast_ms.size(), sum / maxf(float(_blast_ms.size()), 1.0), mx, flat_ms, float(int(st["sync_max_us"])) / 1000.0, float(int(st["frame_max_us"])) / 1000.0, hole_worst, trench_worst, fall_worst,
			"（中间截了一张图，那一帧不算数，看第二遍）" if k == 1 else "", draw0, draw1])
	print("[tt-dk] %s" % str((lv.get("dk") as Node).call("stats_text")))
	# ---- 5) 复原
	var old: Node = lv.get("dk")
	var tr := Time.get_ticks_usec()
	lv.call("dk_reset")
	var reset_ms := float(Time.get_ticks_usec() - tr) / 1000.0
	_worst = 0.0
	await _frames(3)
	var back := _all_back()
	_ok("复原%s：22 栋都立着、抽样点脚下 / 实心都回来了、别的楼没变" % sfx, back == "", back)
	var mats_ok := 0
	var ints: Array = tb.get("_intact")
	for e: Array in ints:
		mats_ok += 1 if (e[0] as MeshInstance3D).material_override == e[1] else 0
	var gz: PackedByteArray = tb.get("_gone")
	_ok("复原%s：楼网格换回平时的材质、霓虹牌亮回来、老的 DK 世界删了换了新的" % sfx, mats_ok == ints.size() and gz.count(255) == 0 and not is_instance_valid(old) and lv.get("dk") != null,
			"材质 %d / %d · 老世界还在 %s" % [mats_ok, ints.size(), str(is_instance_valid(old))])
	print("[tt-dk] 复原%s：dk_reset %.1f ms（之后 3 帧里最长 %.1f ms）" % [sfx, reset_ms, _worst])
	_view_wide()
	await _secs(0.5)
	await m.call("_shot", "tt_dk_%s_%s" % [tag, "6reset" if k == 1 else "8retry_reset"])


## 全圈 22 栋按离塔远近先后推倒（0.1 + 距离 / 150 秒，同 tb_boss 转阶段的用法），往背着塔的方向倒。
## shots = false：只量帧（最长帧、多久全落定）；true：先把一栋的上半截打塌（正往下掉的时候再推）、中途和落定各截一张
func _mass(shots: bool) -> void:
	var sfx := "_再来" if shots else ""
	var tp: Vector3 = lv.get("tower_pos")
	var ring: Array = lv.call("dk_ring")
	var dkw: Node = lv.get("dk")
	dkw.call("reset_stats")
	_ev.clear()
	_ev2.clear()
	fc.global_position = Vector3(tp.x - 150.0, 150.0, tp.z + 215.0)
	fc.look_at(Vector3(tp.x + 15.0, 20.0, tp.z - 10.0), Vector3.UP)
	if shots:
		var N := _e(454)
		_blast(Vector3((float(N["x0"]) + float(N["x1"])) * 0.5, float(N["base"]) + 7.0, (float(N["z0"]) + float(N["z1"])) * 0.5), 9.0, Vector3(1, 0, 0))
		await _secs(0.5)
	var jobs: Array = []
	for e: Dictionary in ring:
		var d := Vector3((float(e["x0"]) + float(e["x1"])) * 0.5 - tp.x, 0.0, (float(e["z0"]) + float(e["z1"])) * 0.5 - tp.z)
		jobs.append([0.1 + d.length() / 150.0, int(e["i"]), d.normalized()])
	await _frames(2)
	_worst = 0.0
	var t := 0.0
	var call_ms := 0.0
	var shot_mid := false
	var done_t := -1.0
	while t < 16.0:
		for j: Array in jobs:
			if float(j[0]) >= 0.0 and t >= float(j[0]):
				j[0] = -1.0
				var t0 := Time.get_ticks_usec()
				lv.call("dk_flatten", int(j[1]), j[2])
				call_ms = maxf(call_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		await get_tree().process_frame
		var dt := get_process_delta_time()
		_worst = maxf(_worst, dt * 1000.0)
		t += dt
		if shots and not shot_mid and t > 1.9:
			shot_mid = true
			await m.call("_shot", "tt_dk_%s_10mass_mid" % tag)
		if _ev2.size() >= 22 and int(dkw.call("collapses_pending")) == 0 and t > 1.5 and (tb.get("_flat") as Dictionary).is_empty():
			var live := 0
			for i in 22:
				live += 0 if (dkw.call("fall_state", i + 1) as Dictionary).is_empty() else 1
			if live == 0:
				done_t = t
				break
	var mass_worst := _worst
	await _settle()
	var now: Array = lv.call("dk_ring")
	var dead := 0
	var flat := 0
	var seen := {}
	for e: Array in _ev:
		seen[int(e[0])] = true
	for e: Dictionary in now:
		dead += 0 if bool(e["alive"]) else 1
		var cx := (float(e["x0"]) + float(e["x1"])) * 0.5
		var cz := (float(e["z0"]) + float(e["z1"])) * 0.5
		var okf := true
		for o: Vector2 in [Vector2.ZERO, Vector2(3.5, 2.5), Vector2(-5.5, -4.5), Vector2(6.5, -5.5)]:
			okf = okf and absf(float(lv.call("floor_at", cx + o.x, cz + o.y)) - float(e["base"])) < 0.05 and not bool(lv.call("solid_at", Vector3(cx + o.x, float(e["base"]) + 1.0, cz + o.y)))
		flat += 1 if okf else 0
	var st: Dictionary = dkw.get("stats")
	var gone: PackedByteArray = tb.get("_gone")
	_ok("全圈推倒%s：22 栋都收到 dk_collapsed / dk_settled、都不算立着、占地都成了平地" % sfx, seen.size() == 22 and _ev2.size() >= 22 and dead == 22 and flat == 22 and done_t > 0.0,
			"信号 %d 栋 / 落定 %d 次 · 不立着 %d · 平地 %d · %.1f 秒全落定" % [seen.size(), _ev2.size(), dead, flat, done_t])
	_ok("全圈推倒%s：22 栋的霓虹牌都标成不画" % sfx, gone.count(255) == 22, "%d" % gone.count(255))
	print("[tt-dk] 全圈推倒%s：dk_flatten 单次最大 %.2f ms · 最长帧 %.1f ms%s · DK 调度最大 %.2f ms/帧 · 带下落动画 %d 栋（上限同时 %d 栋）、直接没了 %d 栋 · %s" % [
			sfx, call_ms, mass_worst, "（含截图那一帧，不算数）" if shots else "", float(int(st["frame_max_us"])) / 1000.0, int(st["collapses"]) - int(st["collapse_inst"]), int(dkw.get("max_falls")), int(st["collapse_inst"]), str(dkw.call("stats_text"))])
	if shots:
		await _secs(1.5)
		await m.call("_shot", "tt_dk_%s_11mass_done" % tag)
	var tr := Time.get_ticks_usec()
	lv.call("dk_reset")
	var reset_ms := float(Time.get_ticks_usec() - tr) / 1000.0
	await _frames(3)
	var back := _all_back()
	_ok("全圈推倒%s：复原后 22 栋都回来了" % sfx, back == "", "%sdk_reset %.1f ms" % [back + " · " if back != "" else "", reset_ms])
	if shots:
		await _secs(0.5)
		await m.call("_shot", "tt_dk_%s_12mass_reset" % tag)


# ---------- 小工具 ----------

func _ok(nm: String, pass_: bool, info: String) -> void:
	res.append([nm, pass_, info])
	print("[tt-dk] %s %s %s" % ["PASS" if pass_ else "FAIL", nm, info])


func _report() -> void:
	var fails := 0
	for it: Array in res:
		fails += 0 if it[1] else 1
	print("[tt-dk] 共 %d 项，失败 %d" % [res.size(), fails])


func _e(bid: int) -> Dictionary:
	for e: Dictionary in _ring0:
		if int(e["bid"]) == bid:
			return e
	return _ring0[0]


func _blast(p: Vector3, r: float, dir: Vector3) -> bool:
	var t0 := Time.get_ticks_usec()
	var did := bool(lv.call("dx_city_blast", p, r, 1.0, dir, {}))
	_blast_ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	return did


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame
		_worst = maxf(_worst, get_process_delta_time() * 1000.0)


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


## 等 DK 把画面里排着的活干完（爆破 / 重排 / 坍塌）
func _settle(limit := 5.0) -> void:
	var a := 0.0
	while a < limit:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		_worst = maxf(_worst, dt * 1000.0)
		a += dt
		var w: Node = lv.get("dk")
		if int(w.call("backlog_view")) == 0 and int(w.call("blasts_pending")) == 0 and int(w.call("collapses_pending")) == 0:
			break
	await _frames(2)


func _find_ev(list: Array, i: int) -> Array:
	for e: Array in list:
		if int(e[0]) == i:
			return e
	return []


func _wait_ev(list: Array, i: int, limit: float) -> bool:
	var a := 0.0
	while a < limit:
		if not _find_ev(list, i).is_empty():
			return true
		await get_tree().process_frame
		var dt := get_process_delta_time()
		_worst = maxf(_worst, dt * 1000.0)
		a += dt
	return not _find_ev(list, i).is_empty()


## 把人放到 from、朝 dir 按住「前」走 dist 米或 limit 秒（同 tt_boot._walk）
func _walk(from: Vector3, dir: Vector3, dist: float, limit: float) -> void:
	var player: Node3D = m.get("player")
	var rig: Node = m.get("cam")
	var yaw := atan2(-dir.x, -dir.z)
	player.global_position = from
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	rig.call("snap", yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _secs(0.4)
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
	await _secs(0.3)


## 环形楼附近不能拆的楼上抽 30 个点（实心柱、不在任何一栋环形楼的占地里）
## DK-03 起城里的楼也能拆：只抽 DK 栅格里没楼的点（寺社 / 塔脚 / 高架桥墩这些）
func _pick_probes(d: Object) -> void:
	var dkw: Object = lv.get("dk")
	var g: Object = dkw.get("g") if dkw != null else null
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	var tries := 0
	while _probe.size() < 30 and tries < 40000:
		tries += 1
		var x := floorf(rng.randf_range(-110.0, 250.0)) + 0.5
		var z := floorf(rng.randf_range(-200.0, 200.0)) + 0.5
		var st := float(d.call("solid_top", x, z))
		if st == -INF or st < float(d.call("terrain", x, z)) + 3.0:
			continue
		var inside := false
		for e: Dictionary in _ring0:
			if x > float(e["x0"]) - 1.0 and x < float(e["x1"]) + 1.0 and z > float(e["z0"]) - 1.0 and z < float(e["z1"]) + 1.0:
				inside = true
				break
		if inside or (g != null and int(g.call("part_at", x, z)) > 0):
			continue
		var k := Vector2(x, z)
		_probe.append(k)
		_base_floor[k] = float(lv.call("floor_at", x, z))


## 全部复原了没：22 栋都立着、每个抽样点 floor_at 和没打之前一样、楼里是实心。有不对的返回说明
func _all_back() -> String:
	var ring: Array = lv.call("dk_ring")
	var alive_n := 0
	for e: Dictionary in ring:
		alive_n += 1 if bool(e["alive"]) and float(e["cut"]) >= float(e["top"]) - 0.01 else 0
	var bad := 0
	for k: Vector2 in _base_floor:
		bad += 0 if absf(float(lv.call("floor_at", k.x, k.y)) - float(_base_floor[k])) < 0.001 else 1
	var hollow := 0
	for e: Dictionary in ring:
		var c := Vector3((float(e["x0"]) + float(e["x1"])) * 0.5, (float(e["base"]) + float(e["top"])) * 0.5, (float(e["z0"]) + float(e["z1"])) * 0.5)
		hollow += 0 if bool(lv.call("solid_at", c)) else 1
	if alive_n == 22 and bad == 0 and hollow == 0:
		return ""
	return "立着 %d / 22 · 脚下不对 %d 点 · 楼里不实心 %d 栋" % [alive_n, bad, hollow]


## 从塔底广场北边往北看：451（犁）452（洞）453（推倒）454（打塌）一排，后面是第二排
func _view_wide() -> void:
	fc.global_position = Vector3(105.0, 44.0, -44.0)
	fc.look_at(Vector3(105.0, 24.0, -100.0), Vector3.UP)


## 贴近看一栋楼朝广场的那面墙（+z）
func _view_close(e: Dictionary) -> void:
	var cx := (float(e["x0"]) + float(e["x1"])) * 0.5
	fc.global_position = Vector3(cx + 3.0, float(e["base"]) + 7.0, float(e["z1"]) + 15.0)
	fc.look_at(Vector3(cx, float(e["base"]) + 5.5, float(e["z1"])), Vector3.UP)


## DK 自己占多少：把 DkWorld 整个删掉量一次显存 / 内存，再建回去
func _mem() -> void:
	await _frames(3)
	var tex1 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var buf1 := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var st1 := Performance.get_monitor(Performance.MEMORY_STATIC)
	var nd1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var w: Node = lv.get("dk")
	w.get_parent().remove_child(w)
	w.free()
	lv.set("dk", null)
	tb.set("dk", null)
	await _frames(4)
	var tex0 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var buf0 := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var st0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	var nd0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var t0 := Time.get_ticks_usec()
	tb.call("_attach")
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	await _frames(3)
	print("[tt-dk] DK 世界自己占：贴图显存 %.1f MB · 缓冲显存 %.1f MB · 内存 %.1f MB · 节点 %d 个 · 重建一次 %.1f ms" % [
			(tex1 - tex0) / 1048576.0, (buf1 - buf0) / 1048576.0, (st1 - st0) / 1048576.0, nd1 - nd0, ms])
