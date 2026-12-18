extends RefCounted
## 涩谷 · 场景破坏自检 / 压测（city_boot 转进来；楼的破坏只有 DK 一条路，2026-12-12 老体素系统和 `--city-old-destruct` 对照删掉）。
##   `-- --dk-shot [--tag=名]`   路口边一栋能拆的楼：打 6 个洞 → 拍；查洞里能进、洞外的墙还挡；把底下一层整层打穿 → 塌的过程拍两张、塌完拍一张
##                               （_shots/preview/dk_city_<名>_*.jpg；名默认 new）
##   `-- --dk-bench [--dk-players=100 --dk-secs=30 --dk-period=1.8 --dk-noblast --tag=名]`
##       百人同场：100 个虚拟玩家（30 个在路口 110 米内、70 个散在核心区 ±500 米）各自每 1.2~2.4 秒朝身边 60 米内的楼来一炸（半径 3~8，
##       走 Destruct.blast remote），本机玩家在镜头前 0.4 秒一炸。关垂直同步量真实帧时间，打印 [dk-bench] 一行 JSON：
##       帧时间分位数、每炸同步耗时、每帧花在爆破上的同步时间、GPU / 渲染 CPU / 脚本、绘制调用、DK 调度 / 积压
##   `-- --city-debris`（转到这里的 debris()）：碎块 1 秒消失、地标塔拦腰打断 → 瓦砾堆塌完 1 秒后沉没、断口封顶能站
## 故意不写 class_name。

const Destruct := preload("res://scripts/destruct.gd")
const Warm := preload("res://scripts/warmup.gd")
const DkBench := preload("res://scripts/destruct_kit/dk_bench.gd")

const SPAWN := Vector3(22.0, 0.0, 26.0)


## (x, z) 这一格能拆的楼号（0 = 没有 / 外圈楼）
static func _bld(d: Object, x: float, z: float) -> int:
	var b := int(d.call("bid_at", x, z))
	return b if b != 0 and bool(d.call("is_core", b)) else 0


static func _cut_of(lv: Node, b: int) -> float:
	return float((lv.get("dk") as Node).call("cut_of", b))


## 塌的还没完（DK 排队 / 下落动画 / 演出）。city_boot 的 --city-perf / --city-web-perf 也用它等塌完
static func _collapsing(lv: Node) -> bool:
	var dk: Node = lv.get("dk")
	var glue: Node = lv.get("dk_city")
	return int(dk.call("collapses_pending")) > 0 or not (dk.get("_falls") as Array).is_empty() or not (glue.get("_live") as Dictionary).is_empty()


## DK 积压清完、也没有在塌的楼（city_boot 的 --city-perf / --city-web-perf 等破坏排空用）
static func idle(lv: Node) -> bool:
	return int((lv.get("dk") as Node).call("backlog")) == 0 and not _collapsing(lv)


static func _hide_ui(m: Node) -> Array:
	var hidden: Array = []
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			hidden.append(c)
	return hidden


# ---------- 画面自检 ----------

static func shot(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var d: Object = lv.get("data")
	var tag := "city_" + DkBench._arg("--tag", "new")
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	var hidden := _hide_ui(m)
	var player: Node3D = m.get("player")
	player.visible = false
	var sp := Vector3(SPAWN.x, float(lv.call("floor_at", SPAWN.x, SPAWN.z)), SPAWN.z)
	# 路口往东找第一栋能拆的楼（找不到往西）
	# 要 30 米以上高的楼（矮楼打 3 排洞就打到楼顶外面了）；挡在前面的矮楼跳过
	var f := Vector3(INF, 0, 0)
	var side := 1.0
	var pb0: PackedFloat32Array = d.get("b_base")
	var pt0: PackedFloat32Array = d.get("b_top")
	for sx: float in [1.0, -1.0]:
		for dz: float in [30.0, 0.0, 60.0, -30.0, 90.0, -60.0]:
			var dd := 0.0
			while dd < 160.0:
				var q := sp + Vector3(sx * dd, 0, dz)
				var bq := _bld(d, q.x, q.z)
				if bq != 0:
					if pt0[bq] - pb0[bq] >= 30.0:
						f = q
					break
				dd += 0.5
			if f.x != INF:
				break
		if f.x != INF:
			side = sx
			break
	if f.x == INF:
		print("[dk-shot] 路口附近找不到能拆的楼")
		return
	var b := _bld(d, f.x + 0.6 * side, f.z)
	var base := float((d.get("b_base") as PackedFloat32Array)[b]) + 2.0
	var top := float((d.get("b_top") as PackedFloat32Array)[b])
	var back := 4.0
	while back < 30.0 and not bool(lv.call("solid_at", Vector3(f.x - side * (back + 2.0), base + 14.0, f.z + 6.0))):
		back += 2.0
	var fc := DkBench._cam(lv, Vector3(f.x - side * back, base + 14.0, f.z + 6.0 - back * 0.35), Vector3(f.x, base + 14.0, f.z + 6.0))
	var glue: Node = lv.get("dk_city")
	if glue != null:
		glue.call("warm", fc.global_position + (-fc.global_transform.basis.z) * 6.0)
	await DkBench._secs(tree, 0.8)
	await m.call("_shot", "dk_%s_0before" % tag)
	print("[dk-shot] 楼面 %s 楼 %d 楼脚 %.1f 楼顶 %.1f" % [f.snapped(Vector3.ONE * 0.1), b, base, top])
	var t_bl := 0
	for i in 6:
		var hp := Vector3(f.x + side * 1.0, base + 6.0 + float(i % 3) * 9.0, f.z + float(i / 3) * 16.0 - 2.0)
		var t0 := Time.get_ticks_usec()
		Destruct.blast(hp, 5.5, 1.2, Vector3(side, 0, 0))
		t_bl = maxi(t_bl, Time.get_ticks_usec() - t0)
		await DkBench._secs(tree, 0.12)
	print("[dk-shot] 6 炸里最慢一炸（同步）%.2f ms" % (float(t_bl) / 1000.0))
	await DkBench._secs(tree, 0.25)
	await m.call("_shot", "dk_%s_1blast" % tag)
	var hole := Vector3(f.x + side * 1.5, base + 15.0, f.z - 2.0)
	# 洞外 12 米那一排的外墙（立面不一定平：沿 x 找这一排第一格楼，往里 0.25 米）
	var wall := Vector3(f.x + side * 0.25, base + 15.0, f.z - 14.0)
	for wi in 24:
		var wq := Vector3(f.x - side * 4.0 + side * 0.5 * float(wi), base + 15.0, f.z - 14.0)
		if _bld(d, wq.x, wq.z) != 0:
			wall = Vector3(floorf(wq.x) + 0.5, wq.y, wq.z)
			break
	var ok_hole := not bool(lv.call("solid_at", hole))
	var ok_wall := bool(lv.call("solid_at", wall))
	print("[dk-check] %s 洞里能进（solid_at = %s）" % ["ok  " if ok_hole else "FAIL", not ok_hole])
	print("[dk-check] %s 洞外的墙还挡（solid_at = %s）" % ["ok  " if ok_wall else "FAIL", ok_wall])
	if not ok_wall:
		var dkn: Node = lv.get("dk")
		var row := ""
		for xi in [-1.0, 0.0, 0.25, 0.75, 1.25, 2.0, 3.0]:
			var q := Vector3(f.x + side * xi, wall.y, wall.z)
			row += " x%+.2f:b%d/v%s" % [xi, _bld(d, q.x, q.z), str(dkn.call("vox", q)) if dkn != null else "-"]
		print("[dk-dbg] 墙那一排（z %.1f）%s" % [wall.z, row])
	await DkBench._secs(tree, 1.6)
	await m.call("_shot", "dk_%s_2holes" % tag)
	fc.global_position = Vector3(f.x - side * 7.0, base + 16.0, f.z + 1.0)
	fc.look_at(Vector3(f.x + side * 3.0, base + 14.0, f.z - 2.0), Vector3.UP)
	await DkBench._secs(tree, 0.3)
	await m.call("_shot", "dk_%s_2close" % tag)
	# 底下一层整层打穿 → 上面整段塌
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var y := floorf((base + 4.0) / 8.0) * 8.0 + 4.0
	var n := 0
	var tb := Time.get_ticks_usec()
	var x := x0 + 3.0
	while x < x1:
		var z := z0 + 3.0
		while z < z1:
			Destruct.blast(Vector3(x, y, z), 7.5, 1.0, Vector3.ZERO, {"remote": true})
			n += 1
			z += 9.0
		x += 9.0
	print("[dk-shot] 楼 %d（%.0f×%.0f 米）第 %.0f 米那层打了 %d 炸，同步共 %.1f ms" % [b, x1 - x0, z1 - z0, y, n, float(Time.get_ticks_usec() - tb) / 1000.0])
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var hh := top - base
	fc.global_position = Vector3(cx - side * (70.0 + hh * 0.5), base + hh * 0.9 + 40.0, cz - (70.0 + hh * 0.5))
	fc.look_at(Vector3(cx, base + hh * 0.35, cz), Vector3.UP)
	await DkBench._secs(tree, 0.7)
	await m.call("_shot", "dk_%s_3fall_a" % tag)
	await DkBench._secs(tree, 1.0)
	await m.call("_shot", "dk_%s_4fall_b" % tag)
	var tw := Time.get_ticks_msec()
	while _collapsing(lv) and Time.get_ticks_msec() - tw < 15000:
		await tree.process_frame
	await DkBench._secs(tree, 2.2)
	await m.call("_shot", "dk_%s_5after" % tag)
	var cut := _cut_of(lv, b)
	var fl := float(lv.call("floor_at", cx, cz, top + 20.0))
	print("[dk-check] %s 塌了以后从上面落到断口（楼顶原 %.1f、断口 %.1f、落脚 %.1f）" % ["ok  " if cut < 1.0e5 and fl <= cut + 1.01 and fl < top - 10.0 else "FAIL", top, cut, fl])
	# 邻格（循环世界）里同一栋楼：拉远从接缝那边看过去（DK 模式邻格也要有洞 / 截断）
	var P := float(lv.call("period"))
	if P > 0.0:
		fc.global_position = Vector3(cx - side * (70.0 + hh * 0.5) + P, base + hh * 0.9 + 40.0, cz - (70.0 + hh * 0.5))
		fc.look_at(Vector3(cx + P, base + hh * 0.35, cz), Vector3.UP)
		await DkBench._secs(tree, 0.5)
		await m.call("_shot", "dk_%s_6mirror" % tag)
	print("[dk-shot] ", str(lv.call("stats_text")).replace("\n", " | "))
	fc.queue_free()
	(cam_rig.get("cam") as Camera3D).make_current()
	player.visible = true
	for c: Node in hidden:
		(c as CanvasLayer).visible = true


# ---------- 百人压测 ----------

## 玩家 p 身边 60 米内随便一栋能拆的楼上的一点（楼脚以上 2 米到 min(楼顶, 楼脚 + 70)）
static func _target(d: Object, p: Vector3, rng: RandomNumberGenerator, pbase: PackedFloat32Array, ptop: PackedFloat32Array) -> Vector3:
	for _i in 12:
		var q := p + Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))
		var b := _bld(d, q.x, q.z)
		if b <= 0:
			continue
		var b0 := pbase[b] + 2.0
		var y1 := minf(ptop[b], b0 + 70.0)
		if y1 <= b0 + 2.0:
			continue
		return Vector3(q.x, rng.randf_range(b0 + 2.0, y1), q.z)
	return Vector3(INF, 0, 0)


## `--pk-audit`：压测那个机位，逐项开关量画面开销（scripts/perf_kit/pk_audit.gd）
static func audit(lv: Node, m: Node) -> void:
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	var sp := Vector3(SPAWN.x, float(lv.call("floor_at", SPAWN.x, SPAWN.z)), SPAWN.z)
	var raid: Node = lv.get("raid")
	if OS.get_cmdline_user_args().has("--pk-draws"):       # 谁在每帧重画界面（搜打撤照跑）
		await (load("res://scripts/perf_kit/pk_audit.gd") as GDScript).call("draws", lv.get_tree(), 120)
		return
	if raid != null and is_instance_valid(raid):
		raid.process_mode = Node.PROCESS_MODE_DISABLED
	if bool(m.get("_warm")):
		var tw := Time.get_ticks_msec()
		while not Warm.done and Time.get_ticks_msec() - tw < 60000:
			await lv.get_tree().process_frame
	if OS.get_cmdline_user_args().has("--pk-player"):      # 主角身后的正常视角（不放压测镜头）
		pass
	else:
		DkBench._cam(lv, sp + Vector3(40, 30, 70), sp + Vector3(-30, 12, -90))
	if OS.get_cmdline_user_args().has("--pk-blocks"):      # 大块轮流关（网页上看帧间隔）
		print("[dk-bench] 开始")
		await (load("res://scripts/perf_kit/pk_audit.gd") as GDScript).call("blocks", lv)
		return
	if OS.get_cmdline_user_args().has("--pk-calls"):       # 绘制调用花在哪（只数数、不计时）
		await (load("res://scripts/perf_kit/pk_audit.gd") as GDScript).call("calls", lv)
		return
	await (load("res://scripts/perf_kit/pk_audit.gd") as GDScript).call("run", lv, DkBench._arg("--tag", "city"))


static func bench(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var d: Object = lv.get("data")
	var dk: Node = lv.get("dk")
	var players := int(DkBench._arg("--dk-players", "100"))
	var secs := float(DkBench._arg("--dk-secs", "30"))
	var period := float(DkBench._arg("--dk-period", "1.8"))
	var tag := DkBench._arg("--tag", "new")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp_rid := lv.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var noblast := OS.get_cmdline_user_args().has("--dk-noblast")
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	var player: Node3D = m.get("player")
	var sp := Vector3(SPAWN.x, float(lv.call("floor_at", SPAWN.x, SPAWN.z)), SPAWN.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	# 搜打撤（刷怪 / 搜点 / HUD）压测时停掉：怪围着藏起来的主角打，帧时间跟着怪的多少乱跳，前后对照量不准。`--dk-raid` = 照常跑
	var raid: Node = lv.get("raid")
	if raid != null and is_instance_valid(raid) and not OS.get_cmdline_user_args().has("--dk-raid"):
		raid.process_mode = Node.PROCESS_MODE_DISABLED
		if raid is Node3D:
			(raid as Node3D).visible = false
		for c: Node in raid.get_children():
			if c is CanvasLayer:
				(c as CanvasLayer).visible = false
	# 镜头：路口东南 30 米高、朝西北看过路口（站前那一片楼 + 远处的塔）
	var fc := DkBench._cam(lv, sp + Vector3(40, 30, 70), sp + Vector3(-30, 12, -90))
	var glue: Node = lv.get("dk_city")
	if glue != null:
		glue.call("warm", fc.global_position + (-fc.global_transform.basis.z) * 6.0)
	player.visible = false
	var pbase: PackedFloat32Array = d.get("b_base")
	var ptop: PackedFloat32Array = d.get("b_top")
	var pos: Array = []
	var next := PackedFloat32Array()
	for i in players:
		var p := Vector3.ZERO
		if i < players * 3 / 10:
			p = sp + Vector3(rng.randf_range(-110, 110), 0, rng.randf_range(-110, 110))
		else:
			p = Vector3(rng.randf_range(-500.0, 500.0), 0, rng.randf_range(-500.0, 500.0))
		pos.append(p)
		next.append(rng.randf_range(0.0, period))
	if bool(m.get("_warm")) and not Warm.done:
		var tw := Time.get_ticks_msec()
		while not Warm.done and Time.get_ticks_msec() - tw < 60000:
			await tree.process_frame
		print("[dk-bench] 等开机预热做完 %d ms（正式开机是黑幕后面做的，不算进压测）" % (Time.get_ticks_msec() - tw))
	# 技能齐放：--pk-storm=16（镜头前 14~82 米里 16 个人一招接一招；不加 = 只炸楼）
	var storm: Node = null
	var sn := int(DkBench._arg("--pk-storm", "0"))
	if sn > 0:
		storm = (load("res://scripts/perf_kit/pk_storm.gd") as GDScript).call("start", lv, player, fc.global_position + Vector3(-fc.global_basis.z.x, 0.0, -fc.global_basis.z.z).normalized() * 48.0, sn, 34.0,
			func(x: float, z: float) -> float: return float(d.call("height", x, z)))
		await storm.call("warm", fc.global_position + (-fc.global_transform.basis.z) * 25.0)
	await DkBench._secs(tree, 2.0)
	fc.make_current()      # 开机预热的环视做完会把镜头还给主角（慢机器上它比这里晚结束）
	if storm != null:
		storm.set("on", true)
	var perf: Node = lv.get_node_or_null("PkLevel")
	dk.call("reset_stats")
	var ts := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var rcpu := PackedFloat32Array()
	var tproc := PackedFloat32Array()
	var tphys := PackedFloat32Array()
	var bl_frame := PackedFloat32Array()   # 每帧花在爆破同步调用上的毫秒
	var bl_one := PackedFloat32Array()     # 每炸同步毫秒
	var dc_max := 0
	var prim_max := 0
	var t := 0.0
	var t_local := 0.0
	var n_try := 0
	var n_hit := 0
	var fx_audit := OS.get_cmdline_user_args().has("--pk-fx")      # 技能特效画了多少、有没有白画的（pk_audit.fx_sample）
	var fx_acc := {}
	var prof: Node = null
	if OS.get_cmdline_user_args().has("--pk-prof"):      # 哪个脚本的 _process 最费
		prof = (load("res://scripts/perf_kit/pk_prof.gd") as GDScript).new()
		tree.root.add_child(prof)
	var phase: Node = (load("res://scripts/perf_kit/pk_phase.gd") as GDScript).new()      # 主线程一帧花在哪几段
	tree.root.add_child(phase)
	var pk_audit: GDScript = load("res://scripts/perf_kit/pk_audit.gd")
	print("[dk-bench] 开始")
	var t_wall0 := Time.get_ticks_usec()
	var last := Time.get_ticks_usec()
	while t < secs:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1.0e6
		last = now
		ts.append(dt * 1000.0)
		t += dt
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu())
		tproc.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		tphys.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		if dt > 0.06:
			# 长帧：上一帧里爆破同步花了多少、DK 那帧调度多少、塌了几栋（找卡顿出在哪）
			var fh0: PackedInt32Array = dk.call("frame_hist")
			print("[dk-bench] 长帧 %.1f ms @%.2f 秒 · 上一帧爆破同步 %.1f ms · DK 调度 %.2f ms · 累计塌 %d · 演出 %s" % [dt * 1000.0, t, bl_frame[bl_frame.size() - 1] if not bl_frame.is_empty() else 0.0,
				float(fh0[fh0.size() - 1]) / 1000.0 if not fh0.is_empty() else 0.0, int((dk.get("stats") as Dictionary)["collapses"]), str(glue.get("stats"))])
		if fx_audit and ts.size() % 10 == 0:
			pk_audit.call("fx_sample", fx_acc)
		if noblast:
			continue
		dc_max = maxi(dc_max, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prim_max = maxi(prim_max, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var fus := 0
		t_local -= dt
		if t_local <= 0.0:
			t_local = 0.4
			var lp := sp + Vector3(rng.randf_range(-70, 50), 0, rng.randf_range(-120, -10))
			var tgt := _target(d, lp, rng, pbase, ptop)
			if tgt.x != INF:
				n_try += 1
				var t0 := Time.get_ticks_usec()
				if Destruct.blast(tgt, rng.randf_range(4.0, 8.0), 1.2, Vector3.ZERO):
					n_hit += 1
				var us := Time.get_ticks_usec() - t0
				fus += us
				bl_one.append(float(us) / 1000.0)
		for i in players:
			next[i] -= dt
			if next[i] > 0.0:
				continue
			next[i] += rng.randf_range(period * 0.66, period * 1.33)
			var tgt2 := _target(d, pos[i], rng, pbase, ptop)
			if tgt2.x == INF:
				continue
			n_try += 1
			var t1 := Time.get_ticks_usec()
			if Destruct.blast(tgt2, rng.randf_range(3.0, 8.0), 1.0, Vector3.ZERO, {"remote": true}):
				n_hit += 1
			var us2 := Time.get_ticks_usec() - t1
			fus += us2
			bl_one.append(float(us2) / 1000.0)
		bl_frame.append(float(fus) / 1000.0)
	var wall := float(Time.get_ticks_usec() - t_wall0) / 1.0e6
	var n_frames := ts.size()
	if storm != null:
		storm.set("on", false)
	if fx_audit:
		pk_audit.call("fx_print", fx_acc)
	var phases: Dictionary = phase.call("result")
	if prof != null:
		prof.call("report")
	phase.queue_free()
	var perf_out := {"lv": int(perf.get("lv")), "stats": (perf.get("stats") as Dictionary).duplicate()} if perf != null else {}
	# 停火：量积压清完要多久（最多等 40 秒）
	var t_d0 := Time.get_ticks_usec()
	var drain := -1.0
	var drain_near := -1.0
	while true:
		var el := float(Time.get_ticks_usec() - t_d0) / 1.0e6
		if drain_near < 0.0 and int(dk.call("backlog_near", 144.0)) == 0:
			drain_near = el
		if not (int(dk.call("backlog")) > 0 or _collapsing(lv)):
			drain = el
			break
		if el > 40.0:
			break
		await tree.process_frame
	var out := {
		"tag": tag, "mode": "new", "renderer": RenderingServer.get_current_rendering_method(),
		"res": "%dx%d" % [lv.get_viewport().get_visible_rect().size.x, lv.get_viewport().get_visible_rect().size.y],
		"players": players, "secs": snappedf(wall, 0.1), "frames": n_frames,
		"blasts_try": n_try, "blasts_hit": n_hit, "blasts_per_s": snappedf(float(n_try) / wall, 0.1),
		"fps_avg": snappedf(float(n_frames) / wall, 0.1),
		"frame_ms": DkBench._pct(ts), "frames_over_16_7": DkBench._over(ts, 16.7), "frames_over_20": DkBench._over(ts, 20.0), "frames_over_33": DkBench._over(ts, 33.3),
		"frames_over_100": DkBench._over(ts, 100.0),
		"blast_sync_ms": DkBench._pct(bl_one), "blast_ms_per_frame": DkBench._pct(bl_frame),
		"gpu_ms": DkBench._pct(gpu), "render_cpu_ms": DkBench._pct(rcpu), "process_ms": DkBench._pct(tproc), "physics_ms": DkBench._pct(tphys),
		"drain_s": snappedf(drain, 0.01),
		"draw_calls_max": dc_max, "prims_max": prim_max,
		"mem_static_mb": snappedf(float(OS.get_static_memory_usage()) / 1048576.0, 0.1),
	}
	out["phases"] = phases
	if storm != null:
		out["storm"] = storm.get("stats")
	if not perf_out.is_empty():
		out["perf"] = perf_out
	var st: Dictionary = dk.get("stats")
	out["deferred"] = int(st.get("deferred", 0))
	var fh: PackedInt32Array = dk.call("frame_hist")
	var dkf := PackedFloat32Array()
	for v in fh:
		dkf.append(float(v) / 1000.0)
	out["tier"] = int(dk.get("tier"))
	out["dk_ms"] = DkBench._pct(dkf)
	out["sync_us_avg"] = snappedf(float(st["sync_us"]) / maxf(float(st["blasts"]), 1.0), 1.0)
	out["sync_us_max"] = int(st["sync_max_us"])
	out["collapse_frame_us_max"] = int(st["colf_max_us"])
	out["collapses"] = int(st["collapses"])
	out["collapse_anim"] = int(st["collapses"]) - int(st["collapse_inst"])
	out["processed"] = int(st["processed"])
	out["backlog_max"] = int(st["backlog_max"])
	out["drain_near_s"] = snappedf(drain_near, 0.01)
	out["shown"] = (dk.get("shown") as Dictionary).size()
	out["quads"] = int((dk.get("render") as Node).get("stats")["quads"])
	out["regions"] = ((dk.get("render") as Node).get("regions") as Dictionary).size()
	out["render_stats"] = (dk.get("render") as Node).get("stats")
	out["show"] = glue.get("stats")
	print("[dk-bench] ", JSON.stringify(out))
	await m.call("_shot", "dk_city_bench_%s" % tag)
	fc.queue_free()
	(cam_rig.get("cam") as Camera3D).make_current()
	player.visible = true


# ---------- 碎块 / 瓦砾 / 封顶（DK 版的 --city-debris） ----------

static func _count_named(w: Node, prefix: String) -> int:
	var n := 0
	for ch: Node in w.get_children():
		if String(ch.name).begins_with(prefix) and not ch.is_queued_for_deletion():
			n += 1
	return n


static func debris(lv: Node, m: Node, place: Callable) -> void:
	var tree := lv.get_tree()
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var w: Node = lv.get("world")
	var d: Object = lv.get("data")
	var dk: Node = lv.get("dk")
	var ddeb: Node = dk.get("debris")
	var odeb: Node = w.get("debris")      # 街景（广告牌 / 灯杆）的碎块还是老的 city_debris
	var ok := true
	# ① 碎块寿命
	var p1 := Vector3(-60, 6, 60)
	var b1 := 0
	for rr in range(0, 80, 2):
		for k in 16:
			var q := Vector3(-60.0 + cos(k * TAU / 16.0) * rr, 6.0, 60.0 + sin(k * TAU / 16.0) * rr)
			var bq := _bld(d, q.x, q.z)
			# 站的地方（打点正南 30 米）要在街上：站上楼顶的话镜头高出打点几十米，打点在画面外（DK 会推迟到看过去才做）
			var street := float(lv.call("floor_at", q.x, q.z + 30.0)) - float(d.call("height", q.x, q.z + 30.0)) < 1.0
			if bq != 0 and street:
				p1 = q
				b1 = bq
				break
		if b1 != 0:
			break
	place.call(lv, p1 + Vector3(0, 0, 30), 0.0, 0.05, 9.0, false)
	await DkBench._secs(tree, 0.5)
	var sp0 := int((ddeb.get("stats") as Dictionary)["chips"])
	var hit1 := bool(Destruct.blast(p1, 6.0, 1.4, Vector3(0, 0, -1)))
	var t0 := Time.get_ticks_msec()
	var seen := []
	for at: float in [0.3, 0.9, 1.3]:
		while (Time.get_ticks_msec() - t0) / 1000.0 < at:
			await tree.process_frame
		seen.append(int(ddeb.call("live_chips")) + int(odeb.get("live")))
	print("[city-debris] 打楼 %d @ %s：打中 %s、DK 碎块新生成 %d、DK 积压 %d" % [b1, str(p1.snapped(Vector3.ONE * 0.1)), hit1, int((ddeb.get("stats") as Dictionary)["chips"]) - sp0, int(dk.call("backlog"))])
	print("[city-debris] DK 状态 %s · 视野内积压 %d · 镜头 %s" % [str(dk.call("stats_text")), int(dk.call("backlog_view")), str(lv.get_viewport().get_camera_3d().global_position.snapped(Vector3.ONE * 0.1))])
	var ok1: bool = int(seen[0]) > 0 and int(seen[2]) == 0
	ok = ok and ok1
	print("[city-debris] %s 打楼 %d 一下：0.3 秒碎块 %d · 0.9 秒 %d · 1.3 秒 %d（要 >0 … 0）（DK）" % ["OK " if ok1 else "BAD", b1, seen[0], seen[1], seen[2]])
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
	var ex := float(box[b * 4 + 2] - box[b * 4]) * 0.5 + 1.0
	var ez := float(box[b * 4 + 3] - box[b * 4 + 1]) * 0.5 + 1.0
	var cy := float((d.get("b_base") as PackedFloat32Array)[b]) + 60.0
	place.call(lv, c + Vector3(0, cy + 10.0, ez + 70.0), 0.0, -0.1, 12.0, true)
	await DkBench._secs(tree, 0.5)
	var n_hit := 0
	for ring: float in [0.95, 0.65, 0.35, 0.1]:
		for i in 16:
			var a := float(i) / 16.0 * TAU
			var pp := Vector3(c.x + cos(a) * ex * ring, cy + float(i % 2) * 3.0, c.z + sin(a) * ez * ring)
			Destruct.blast(pp, 7.0, 1.6, Vector3(cos(a), 0, sin(a)))
			n_hit += 1
			await tree.process_frame
			await tree.process_frame
		if _collapsing(lv) or _cut_of(lv, b) < 1.0e5:
			break
	print("[city-debris] 地标塔 %d（%.0f×%.0f 米）打了 %d 下开始塌" % [b, ex * 2.0 - 2.0, ez * 2.0 - 2.0, n_hit])
	await m.call("_shot", "debris_dk_1_cut")
	var t1 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t1) < 20000:
		await tree.process_frame
		if not _collapsing(lv) and Time.get_ticks_msec() - t1 > 800:
			break
	var fin_s := (Time.get_ticks_msec() - t1) / 1000.0
	await DkBench._secs(tree, 0.5)
	var h_mid := _count_named(w, "Rubble")
	await m.call("_shot", "debris_dk_2_heap")
	await DkBench._secs(tree, 1.6)
	var h_end := _count_named(w, "Rubble")
	var cut := _cut_of(lv, b)
	# 断口封顶：断口以下实、以上空，截断那层的块换成了 DK 体素（顶上有「断面」），从上面落下来站在断口上
	var g: Object = dk.get("g")
	var shown: Dictionary = dk.get("shown")
	var kk: int = g.call("key", int(floor(c.x / 8.0)), int(floor((cut - 0.5) / 8.0)), int(floor(c.z / 8.0)))
	var below := int(dk.call("vox", Vector3(c.x + 0.5, cut - 0.5, c.z + 0.5)))
	var above := int(dk.call("vox", Vector3(c.x + 0.5, cut + 0.5, c.z + 0.5)))
	var fl := float(lv.call("floor_at", c.x + 0.5, c.z + 0.5, cut + 60.0))
	var capped := shown.has(kk) and below == 1 and above == 0 and absf(fl - cut) < 1.01
	var rub := float(w.call("rubble_at", c.x + ex + 2.0, c.z))
	var ok2: bool = cut < 1.0e5 and h_mid >= 1 and h_end == 0 and capped and int(ddeb.call("live_chips")) == 0 and rub < -999.0
	ok = ok and ok2
	print("[city-debris] %s 地标塔 %d 拦腰打断：塌了 %.1f 秒 · 塌完 0.5 秒瓦砾堆 %d · 2.1 秒 %d · 断口 %.1f 米（断口块换体素 %s、下实 %d 上空 %d、落脚 %.1f）· 碎块 %d · 瓦砾可踩高度已清 %s" % [
		"OK " if ok2 else "BAD", b, fin_s, h_mid, h_end, cut, shown.has(kk), below, above, fl, int(ddeb.call("live_chips")), rub < -999.0])
	place.call(lv, c + Vector3(0, cut + 40.0, 40.0), 0.0, -1.1, 14.0, true)
	await DkBench._secs(tree, 1.0)
	await m.call("_shot", "debris_dk_3_stump_top")
	print("[city-debris] ", "全部 OK" if ok else "有问题", " | ", str(lv.call("stats_text")).replace("\n", " | "))


# ---------- 下落副本的四边形跨楼边界（`--dk-line`：2026-12-11 用户报的「快速破坏时网格拉成一条长线」） ----------

## 一块四边形码的四个角（世界坐标）：和 dk_quad.gdshaderinc 的 dk_decode 同一套拆法
static func _quad_corners(code: int, org: Vector3) -> Array:
	var u0 := float((code >> 4) & 7)
	var v0 := float((code >> 7) & 7)
	var w := float(((code >> 10) & 7) + 1)
	var h := float(((code >> 13) & 7) + 1)
	var dir := (code >> 16) & 7
	var cr := (code >> 21) & 255
	var o := org + Vector3(float(cr & 7), float((cr >> 3) & 3), float((cr >> 5) & 7)) * 8.0
	var pl := float(code & 15)
	var out: Array = []
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var fu := u0 + c.x * w
		var fv := v0 + c.y * h
		var lp := Vector3(pl, fv, fu) if (dir >> 1) == 0 else (Vector3(fu, pl, fv) if (dir >> 1) == 1 else Vector3(fu, fv, pl))
		out.append(o + lp)
	return out


## 塌的那一刻：这栋楼的下落副本里，有多少四边形「一部分角在楼外接框里、一部分在外」（老写法按顶点决定留不留 → 这些就拉成长线）
static func _count_straddle(dk: Node, b: int, cut: float) -> Vector2i:
	var g: Object = dk.get("g")
	var rc: PackedInt32Array = g.get("b_rect")
	var x0 := float(rc[b * 4])
	var z0 := float(rc[b * 4 + 1])
	var x1 := float(rc[b * 4 + 2]) + 1.0
	var z1 := float(rc[b * 4 + 3]) + 1.0
	var ren: Node = dk.get("render")
	var n_all := 0
	var n_mix := 0
	var q_all: Dictionary = ren.get("chunk_q")
	for rk: int in (ren.get("regions") as Dictionary):
		var r: Object = (ren.get("regions") as Dictionary)[rk]
		var org: Vector3 = r.get("org")
		if org.y + 32.0 < cut or org.x > x1 + 1.0 or org.x + 64.0 < x0 or org.z > z1 + 1.0 or org.z + 64.0 < z0:
			continue
		for k: int in (r.get("keys") as Dictionary):
			var q: Variant = q_all.get(k)
			if q == null:
				continue
			for code: int in (q as PackedInt32Array):
				var inside := 0
				for p: Vector3 in _quad_corners(code, org):
					if p.x >= x0 - 0.01 and p.x <= x1 + 0.01 and p.z >= z0 - 0.01 and p.z <= z1 + 0.01 and p.y >= cut - 0.01:
						inside += 1
				n_all += 1 if inside > 0 else 0
				n_mix += 1 if inside > 0 and inside < 4 else 0
	return Vector2i(n_mix, n_all)


static func line(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var d: Object = lv.get("data")
	var dk: Node = lv.get("dk")
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	(m.get("player") as Node3D).visible = false
	for n: Node in m.get_children():
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
	var raid: Node = lv.get("raid")
	if raid != null and is_instance_valid(raid):
		raid.process_mode = Node.PROCESS_MODE_DISABLED
		for c: Node in raid.get_children():
			if c is CanvasLayer:
				(c as CanvasLayer).visible = false
	var sp := Vector3(SPAWN.x, float(lv.call("floor_at", SPAWN.x, SPAWN.z)), SPAWN.z)
	var fc := DkBench._cam(lv, sp + Vector3(40, 30, 70), sp + Vector3(-30, 12, -90))
	var home := fc.global_transform
	var hit := {"falls": 0, "mix": 0, "all": 0, "with": 0}
	dk.connect("collapse_begin", func(b: int, cut: float, anim: bool) -> void:
		if not anim:
			return
		var v := _count_straddle(dk, b, cut)
		hit["falls"] = int(hit["falls"]) + 1
		hit["mix"] = int(hit["mix"]) + v.x
		hit["all"] = int(hit["all"]) + v.y
		hit["with"] = int(hit["with"]) + (1 if v.x > 0 else 0)
		if v.x > 50:
			hit["b"] = b
			hit["bt"] = 0.0
			hit["cut"] = cut
		print("[dk-line] 楼 %d 塌：下落副本里 %d 个四边形，跨楼边界的 %d 个" % [b, v.y, v.x]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	var pbase: PackedFloat32Array = d.get("b_base")
	var ptop: PackedFloat32Array = d.get("b_top")
	var t := 0.0
	var shots := 0
	var acc := 0.0
	await DkBench._secs(tree, 1.5)
	while t < 22.0:
		await tree.process_frame
		var dt := tree.root.get_process_delta_time()
		t += dt
		acc -= dt
		if acc <= 0.0 and t < 18.0:
			acc = 0.06       # 快速破坏：每秒十几炸，全打在镜头前那一片的楼脚
			var tgt := _target(d, sp + Vector3(rng.randf_range(-90, 40), 0, rng.randf_range(-130, -20)), rng, pbase, ptop)
			if tgt.x != INF:
				var bid := _bld(d, tgt.x, tgt.z)
				tgt.y = pbase[bid] + rng.randf_range(2.0, 12.0)
				Destruct.blast(tgt, rng.randf_range(6.0, 9.0), 1.2, Vector3.ZERO)
		if hit.has("b") and shots < 8:
			# 有跨界四边形的楼倒到第 1.1 秒：镜头对着它拍一张
			hit["bt"] = float(hit["bt"]) + dt
			var fb := int(hit["b"])
			var rc: PackedInt32Array = (dk.get("g") as Object).get("b_rect")
			var ctr := Vector3((float(rc[fb * 4]) + float(rc[fb * 4 + 2])) * 0.5, float(hit["cut"]) + 6.0, (float(rc[fb * 4 + 1]) + float(rc[fb * 4 + 3])) * 0.5)
			if float(hit["bt"]) > 1.1 or (dk.call("fall_state", fb) as Dictionary).is_empty():
				if not (dk.call("fall_state", fb) as Dictionary).is_empty():
					shots += 1
					fc.look_at_from_position(ctr + Vector3(46, 26, 60), ctr)
					await tree.process_frame
					await tree.process_frame
					await m.call("_shot", "dk_line_%s_%d" % [DkBench._arg("--tag", "a"), shots])
					fc.global_transform = home
				hit.erase("b")
	print("[dk-line] 合计：%d 栋带动画倒下，其中 %d 栋的下落副本里有跨界四边形，%d / %d 个" % [hit["falls"], hit["with"], hit["mix"], hit["all"]])
