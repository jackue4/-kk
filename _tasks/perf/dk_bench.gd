extends RefCounted
## 只供自检入口按需加载，移到开发目录避免随正式包常驻分发。
## DK 通用场景破坏 · 自检 / 压测（关卡入口转进来：纽约 ny_boot `--dk-shot` / `--dk-bench`，涩谷 city_boot 同名开关）。
##   shot：镜头对着一栋楼，打几个洞 → 拍；再把底下一层打穿 → 塌的过程拍两张、塌完拍一张（_shots/preview/dk_<标签>_*.jpg）
##   bench：百人同场压测。100 个虚拟玩家（30 个在镜头 150 米内、70 个散在全城）各自每 1.2~2.4 秒朝身边的楼来一炸（半径 3~8），
##          走 Destruct.blast（远端的按联机同步来的走 remote），另有本机玩家在镜头前 0.4 秒一炸。关垂直同步量真实帧时间，
##          打印 [dk-bench] 一行 JSON：帧时间分位数、DK 每帧 CPU、同步记账、碎块 / 显示块 / 四边形 / 绘制调用、坍塌数。
## 故意不写 class_name。

const Destruct := preload("res://scripts/destruct.gd")
const Warm := preload("res://scripts/warmup.gd")


static func _secs(tree: SceneTree, t: float) -> void:
	var a := 0.0
	while a < t:
		await tree.process_frame
		a += tree.root.get_process_delta_time()


static func _arg(name: String, def: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.get_slice("=", 1)
	return def


## 从 p 沿水平方向 dir 找第一格能拆的楼（返回楼面上的点；找不到返回 INF）
static func _facade(dk: Object, p: Vector3, dir: Vector3, maxd: float) -> Vector3:
	var g: Object = dk.get("g")
	var d := 0.0
	while d < maxd:
		var q := p + dir * d
		if int(g.call("part_at", q.x, q.z)) > 0:
			return q
		d += 0.5
	return Vector3(INF, 0, 0)


static func _cam(lv: Node, pos: Vector3, look: Vector3) -> Camera3D:
	var fc := Camera3D.new()
	fc.fov = 62.0
	fc.far = 7000.0
	fc.near = 0.3
	lv.add_child(fc)
	fc.global_position = pos
	fc.look_at(look, Vector3.UP)
	fc.make_current()
	return fc


static func shot(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var dk: Node = lv.get("dk")
	if dk == null:
		print("[dk-shot] 这关没接 DK")
		return
	var tag := _arg("--tag", "a")
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	var hidden: Array = []
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible and not c.name.begins_with("Dk"):
			(c as CanvasLayer).visible = false
			hidden.append(c)
	var player: Node3D = m.get("player")
	player.visible = false
	var sp: Vector3 = lv.call("dk_test_point") if lv.has_method("dk_test_point") else lv.call("spawn_point")   # 关卡可以另给一个楼多的测试点
	# 出生点往东找第一栋能拆的楼
	var f := _facade(dk, sp + Vector3(0, 0, 30), Vector3.RIGHT, 120.0)
	if f.x == INF:
		f = _facade(dk, sp + Vector3(0, 0, 30), Vector3.LEFT, 120.0)
	if f.x == INF:
		print("[dk-shot] 出生点附近找不到能拆的楼")
		return
	var g: Object = dk.get("g")
	var part := int(g.call("part_at", f.x + 0.6 * signf(f.x - sp.x), f.z))
	var pbase: PackedFloat32Array = g.get("p_base")
	var ptop: PackedFloat32Array = g.get("p_top")
	var base := pbase[part] + 2.0 if part > 0 else f.y
	var top := ptop[part] if part > 0 else base + 30.0
	var side := signf(f.x - sp.x)
	# 正对楼面：往街对面退，退到碰到对面的楼为止（最多 30 米）
	var back := 4.0
	while back < 30.0 and not bool(lv.call("solid_at", Vector3(f.x - side * (back + 2.0), base + 14.0, f.z + 6.0))):
		back += 2.0
	var fc := _cam(lv, Vector3(f.x - side * back, base + 14.0, f.z + 6.0 - back * 0.35), Vector3(f.x, base + 14.0, f.z + 6.0))
	(dk.call("warm", fc.global_position + (-fc.global_transform.basis.z) * 6.0))
	await _secs(tree, 0.8)
	await m.call("_shot", "dk_%s_0before" % tag)
	print("[dk-shot] 楼面 %s 部件 %d 楼脚 %.1f 楼顶 %.1f" % [f.snapped(Vector3.ONE * 0.1), part, base, top])
	for i in 6:
		var hp := Vector3(f.x + side * 1.0, base + 6.0 + float(i % 3) * 9.0, f.z + float(i / 3) * 16.0 - 2.0)
		Destruct.blast(hp, 5.5, 1.2, Vector3(side, 0, 0))
		await _secs(tree, 0.12)
	await _secs(tree, 0.25)
	await m.call("_shot", "dk_%s_1blast" % tag)
	# 碰撞跟着坏：洞的中心空了、洞外的墙还挡
	var hole := Vector3(f.x + side * 1.5, base + 15.0, f.z - 2.0)
	var wall := Vector3(f.x + side * 0.5, base + 15.0, f.z - 14.0)   # 外墙那一层（楼里面是空心的房间，能从洞走进去）
	# 楼面不是一整面直墙（旧金山的楼有错台）：在洞区外面沿同一方向重新找这一排的楼面
	for dz: float in [-14.0, 24.0, -18.0, 28.0]:
		var wf := _facade(dk, Vector3(f.x - side * 15.0, 0.0, f.z + dz), Vector3(side, 0, 0), 40.0)
		if wf.x != INF and int(g.call("part_at", wf.x + side * 0.6, wf.z)) == part:
			wall = Vector3(wf.x + side * 0.5, base + 15.0, wf.z)
			break
	print("[dk-check] %s 洞里能进（solid_at = %s）" % ["ok  " if not bool(lv.call("solid_at", hole)) else "FAIL", lv.call("solid_at", hole)])
	print("[dk-check] %s 洞外的墙还挡（solid_at = %s）" % ["ok  " if bool(lv.call("solid_at", wall)) else "FAIL", lv.call("solid_at", wall)])
	await _secs(tree, 1.6)
	await m.call("_shot", "dk_%s_2holes" % tag)
	# 凑近一个洞看里面（楼板 / 隔墙 / 断面）
	fc.global_position = Vector3(f.x - side * 7.0, base + 16.0, f.z + 1.0)
	fc.look_at(Vector3(f.x + side * 3.0, base + 14.0, f.z - 2.0), Vector3.UP)
	await _secs(tree, 0.3)
	await m.call("_shot", "dk_%s_2close" % tag)
	if OS.get_cmdline_user_args().has("--dk-dbg"):
		# 排查：只看体素（完整楼网格全藏）/ 只看完整楼（体素层藏）
		var ints: Array = dk.get("_intact")
		for e: Array in ints:
			(e[0] as Node3D).visible = false
		fc.global_position = Vector3(f.x - side * 20.0, base + 16.0, f.z + 6.0)
		fc.look_at(Vector3(f.x, base + 14.0, f.z + 6.0), Vector3.UP)
		await _secs(tree, 0.3)
		await m.call("_shot", "dk_%s_dbg_vox" % tag)
		for e: Array in ints:
			(e[0] as Node3D).visible = true
		(dk.get("render") as Node3D).visible = false
		await _secs(tree, 0.3)
		await m.call("_shot", "dk_%s_dbg_int" % tag)
		(dk.get("render") as Node3D).visible = true
		await _secs(tree, 0.3)
		await m.call("_shot", "dk_%s_dbg_both" % tag)
		var sw := 0
		for e: Array in ints:
			if bool(e[4]):
				sw += 1
		print("[dk-shot] 完整楼块 %d 个、换了 DK 材质的 %d 个" % [ints.size(), sw])
		var shown: Dictionary = dk.get("shown")
		var pbl: PackedInt32Array = g.get("p_bld")
		var yy := base + 14.0
		for zi in range(-16, 24, 2):
			var z := f.z + float(zi)
			var row := ""
			for xi in [-1, 0, 1, 2, 4, 6]:
				var x := f.x + float(xi) * side
				var pp := int(g.call("part_at", x, z))
				var vv := int(g.call("vox_at", int(floor(x)), int(floor(yy)), int(floor(z))))
				var kk: int = g.call("key", int(floor(x / 8.0)), int(floor(yy / 8.0)), int(floor(z / 8.0)))
				row += " x%+d:p%d/b%d/v%d/%s" % [xi, pp, pbl[pp] if pp > 0 else 0, vv, "S" if shown.has(kk) else "-"]
			print("[dk-dbg] z %.0f%s" % [z, row])
		var lvd: Object = lv.get("data")
		var bp: PackedInt32Array = lvd.get("bpart")
		var bx: PackedFloat32Array = lvd.get("bxd")
		for k in bp.size():
			var o := k * 6
			if bx[o] < f.x + 40.0 and bx[o + 2] > f.x - 4.0 and bx[o + 1] < f.z + 24.0 and bx[o + 3] > f.z - 20.0 and bx[o + 5] > yy and bx[o + 4] < yy:
				print("[dk-dbg] 盒子 %d x %.1f..%.1f z %.1f..%.1f y %.1f..%.1f part %d" % [k, bx[o], bx[o + 2], bx[o + 1], bx[o + 3], bx[o + 4], bx[o + 5], bp[k]])
	print("[dk-shot] ", dk.call("stats_text"))
	# 楼里第一层（楼脚往上 2~8 米）整层打穿 → 上面整段塌
	var b := 0
	var pb: PackedInt32Array = g.get("p_bld")
	if part > 0:
		b = pb[part]
	var rect: PackedInt32Array = g.get("b_rect")
	if b > 0:
		var x0 := float(rect[b * 4])
		var z0 := float(rect[b * 4 + 1])
		var x1 := float(rect[b * 4 + 2]) + 1.0
		var z1 := float(rect[b * 4 + 3]) + 1.0
		var y := floorf((base + 4.0) / 8.0) * 8.0 + 4.0
		var n := 0
		var x := x0 + 3.0
		while x < x1:
			var z := z0 + 3.0
			while z < z1:
				Destruct.blast(Vector3(x, y, z), 7.5, 1.0, Vector3.ZERO, {"remote": true})
				n += 1
				z += 9.0
			x += 9.0
		print("[dk-shot] 楼 %d（%.0f×%.0f 米）第 %.0f 米那层打了 %d 炸" % [b, x1 - x0, z1 - z0, y, n])
		# 高处斜看：楼脚和楼顶都在画面里
		var cx := (x0 + x1) * 0.5
		var cz := (z0 + z1) * 0.5
		var hh := top - base
		fc.global_position = Vector3(cx - side * (70.0 + hh * 0.5), base + hh * 0.9 + 40.0, cz - (70.0 + hh * 0.5))
		fc.look_at(Vector3(cx, base + hh * 0.35, cz), Vector3.UP)
		await _secs(tree, 0.7)
		await m.call("_shot", "dk_%s_3fall_a" % tag)
		await _secs(tree, 1.0)
		await m.call("_shot", "dk_%s_4fall_b" % tag)
		await _secs(tree, 4.0)
		await m.call("_shot", "dk_%s_5after" % tag)
		var cut := float(dk.call("cut_of", b))
		var fl := float(lv.call("floor_at", (x0 + x1) * 0.5, (z0 + z1) * 0.5, top + 20.0))
		print("[dk-check] %s 塌了以后从上面落到断口（楼顶原 %.1f、断口 %.1f、落脚 %.1f）" % ["ok  " if fl <= cut + 1.01 and fl < top - 10.0 else "FAIL", top, cut, fl])
		if not (fl <= cut + 1.01 and fl < top - 10.0):
			var pc := int(g.call("part_at", (x0 + x1) * 0.5, (z0 + z1) * 0.5))
			print("[dk-check]      落脚点：部件 %d 楼 %d、DK 体素顶 %.1f（楼外接框中心落在别的楼 / 不归 DK 管的盒子上也会这样）" % [pc, pb[pc] if pc > 0 else 0, float(dk.call("top_below", (x0 + x1) * 0.5, (z0 + z1) * 0.5, top + 20.0))])
	print("[dk-shot] ", dk.call("stats_text"))
	fc.queue_free()
	(cam_rig.get("cam") as Camera3D).make_current()
	player.visible = true
	for c: Node in hidden:
		(c as CanvasLayer).visible = true


## 百人压测。opts 走命令行：--dk-players=100 --dk-secs=30 --dk-period=1.8
static func bench(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var dk: Node = lv.get("dk")
	if dk == null:
		print("[dk-bench] 这关没接 DK")
		return
	var players := int(_arg("--dk-players", "100"))
	var secs := float(_arg("--dk-secs", "30"))
	var period := float(_arg("--dk-period", "1.8"))
	var tag := _arg("--tag", "a")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp_rid := lv.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var noblast := OS.get_cmdline_user_args().has("--dk-noblast")
	var cam_rig: Node = m.get("cam")
	cam_rig.set("capture_mouse", false)
	var player: Node3D = m.get("player")
	var g: Object = dk.get("g")
	var sp: Vector3 = lv.call("dk_test_point") if lv.has_method("dk_test_point") else lv.call("spawn_point")   # 关卡可以另给一个楼多的测试点
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	# 镜头：出生点后上方 30 米、朝下城看（第五大道两边的楼 + 远处帝国大厦）
	var fc := _cam(lv, sp + Vector3(0, 30, -50), sp + Vector3(0, 12, 120))
	dk.call("warm", fc.global_position + (-fc.global_transform.basis.z) * 6.0)
	player.visible = false
	var x0: int = g.get("r_x0")
	var z0: int = g.get("r_z0")
	var w: int = g.get("r_w")
	var h: int = g.get("r_h")
	var pbase: PackedFloat32Array = g.get("p_base")
	var ptop: PackedFloat32Array = g.get("p_top")
	# 虚拟玩家：位置 + 下一炸的时间
	var pos: Array = []
	var next := PackedFloat32Array()
	for i in players:
		var p := Vector3.ZERO
		if i < players * 3 / 10:
			p = sp + Vector3(rng.randf_range(-110, 110), 0, rng.randf_range(-20, 150))
		elif bool(g.get("tiled")):
			# 稀疏栅格（旧金山：楼散在海 / 公园里）：撒在随便一栋楼边上，不然七成人站在海上找不到楼打
			var rc: PackedInt32Array = g.get("b_rect")
			var bi := rng.randi_range(1, rc.size() / 4 - 1)
			p = Vector3((rc[bi * 4] + rc[bi * 4 + 2]) * 0.5 + rng.randf_range(-40, 40), 0, (rc[bi * 4 + 1] + rc[bi * 4 + 3]) * 0.5 + rng.randf_range(-40, 40))
		else:
			p = Vector3(rng.randf_range(float(x0) + 40.0, float(x0 + w) - 40.0), 0, rng.randf_range(float(z0) + 40.0, float(z0 + h) - 40.0))
		pos.append(p)
		next.append(rng.randf_range(0.0, period))
	# 手机 / 网页档主场景会做开机预热（warmup.gd，正式开机在黑幕后面做完才能玩）；测试启动时它和压测撞在一起，等它做完再量
	if bool(m.get("_warm")) and not Warm.done:
		var tw := Time.get_ticks_msec()
		while not Warm.done and Time.get_ticks_msec() - tw < 60000:
			await tree.process_frame
		print("[dk-bench] 等开机预热做完 %d ms（正式开机是黑幕后面做的，不算进压测）" % (Time.get_ticks_msec() - tw))
	await _secs(tree, 2.0)
	dk.call("reset_stats")
	var ts := PackedFloat32Array()
	var dc_max := 0
	var prim_max := 0
	var t := 0.0
	var t_local := 0.0
	var n_try := 0
	var n_hit := 0
	var chips_max := 0
	var near_sum := 0
	var near_max := 0
	var gpu := PackedFloat32Array()
	var rcpu := PackedFloat32Array()
	var tproc := PackedFloat32Array()
	var tphys := PackedFloat32Array()
	var t_wall0 := Time.get_ticks_usec()
	var last := Time.get_ticks_usec()
	var paused_n := 0
	while t < secs:
		await tree.process_frame
		# 有界面把游戏暂停了（解锁卡 / 洞府页之类，开局弹出来的）：破坏系统的 _process 不跑，整轮数字作废。掀掉并记下来
		if tree.paused:
			tree.paused = false
			paused_n += 1
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1.0e6
		last = now
		ts.append(dt * 1000.0)
		t += dt
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu())
		tproc.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		tphys.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		if noblast:
			continue
		dc_max = maxi(dc_max, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prim_max = maxi(prim_max, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		# 本机玩家：镜头前 0.4 秒一炸
		t_local -= dt
		if t_local <= 0.0:
			t_local = 0.4
			var lp := sp + Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(20, 110))
			var tgt := _target(g, lp, rng, pbase, ptop)
			if tgt.x != INF:
				n_try += 1
				if Destruct.blast(tgt, rng.randf_range(4.0, 8.0), 1.2, Vector3.ZERO):
					n_hit += 1
		for i in players:
			next[i] -= dt
			if next[i] > 0.0:
				continue
			next[i] += rng.randf_range(period * 0.66, period * 1.33)
			var tgt2 := _target(g, pos[i], rng, pbase, ptop)
			if tgt2.x == INF:
				continue
			n_try += 1
			if Destruct.blast(tgt2, rng.randf_range(3.0, 8.0), 1.0, Vector3.ZERO, {"remote": true}):
				n_hit += 1
		var deb: Node = dk.get("debris")
		var cs: Dictionary = deb.get("stats")
		chips_max = maxi(chips_max, int(cs.get("chips", 0)))
		var nb := int(dk.call("backlog_near", 144.0))
		near_sum += nb
		near_max = maxi(near_max, nb)
	var wall := float(Time.get_ticks_usec() - t_wall0) / 1.0e6
	var n_frames := ts.size()
	var fh: PackedInt32Array = (dk.call("frame_hist") as PackedInt32Array).duplicate()
	# 停火：量积压清完要多久（镜头 144 米内 / 全部，最多等 30 秒）
	var backlog_stop := int(dk.call("backlog"))
	var near_stop := int(dk.call("backlog_near", 144.0))
	var t_d0 := Time.get_ticks_usec()
	var drain_near := -1.0
	var drain_all := -1.0
	while true:
		var el := float(Time.get_ticks_usec() - t_d0) / 1.0e6
		if drain_near < 0.0 and int(dk.call("backlog_near", 144.0)) == 0:
			drain_near = el
		if int(dk.call("backlog")) == 0:
			drain_all = el
			break
		if el > 30.0:
			break
		await tree.process_frame
	var st: Dictionary = dk.get("stats")
	var dkf := PackedFloat32Array()
	for v in fh:
		dkf.append(float(v) / 1000.0)
	var out := {
		"tag": tag, "renderer": RenderingServer.get_current_rendering_method(), "tier": int(dk.get("tier")),
		"res": "%dx%d" % [lv.get_viewport().get_visible_rect().size.x, lv.get_viewport().get_visible_rect().size.y],
		"players": players, "paused_frames": paused_n, "secs": snappedf(wall, 0.1), "frames": n_frames,
		"blasts_try": n_try, "blasts_hit": n_hit, "blasts_per_s": snappedf(float(n_try) / wall, 0.1),
		"fps_avg": snappedf(float(n_frames) / wall, 0.1),
		"frame_ms": _pct(ts), "frames_over_16_7": _over(ts, 16.7), "frames_over_20": _over(ts, 20.0), "frames_over_33": _over(ts, 33.3),
		"dk_ms": _pct(dkf), "gpu_ms": _pct(gpu), "render_cpu_ms": _pct(rcpu), "process_ms": _pct(tproc), "physics_ms": _pct(tphys),
		"collapse_frame_us_max": int(st["colf_max_us"]), "sched_us_max": int(st["sched_max_us"]), "falls_us_max": int(st["fallt_max_us"]),
		"flush_us_max": int(st["flush_max_us"]), "flush_us_avg": snappedf(float(st["flush_us"]) / maxf(float(st["frames"]), 1.0), 1.0),
		"tex_us_max": int(st["tex_max_us"]), "tex_us_avg": snappedf(float(st["tex_us"]) / maxf(float(st["frames"]), 1.0), 1.0),
		"sched_us_avg": snappedf(float(st["sched_us"]) / maxf(float(st["frames"]), 1.0), 1.0), "integ_us_max": int(st["integ_max_us"]), "fall_us_max": int(st["fall_max_us"]), "cut_us_max": int(st["cut_max_us"]), "prep_us_max": int(st.get("prep_max_us", 0)),
		"grid_us_max": int(st["grid_max_us"]), "struct_us_max": int(st["struct_max_us"]), "dust_us_max": int(st["dust_max_us"]),
		"grid_us_avg": snappedf(float(st["grid_us"]) / maxf(float(st["blasts"]), 1.0), 1.0), "dust_us_avg": snappedf(float(st["dust_us"]) / maxf(float(st["blasts"]), 1.0), 1.0),
		"sync_us_avg": snappedf(float(st["sync_us"]) / maxf(float(st["blasts"]), 1.0), 1.0), "sync_us_max": int(st["sync_max_us"]),
		"processed": int(st["processed"]), "meshed": int(st["meshed"]), "skipped": int(st["skipped"]),
		"backlog_at_stop": backlog_stop, "backlog_max": int(st["backlog_max"]),
		"near144_backlog_avg": snappedf(float(near_sum) / maxf(float(n_frames), 1.0), 0.1), "near144_backlog_max": near_max, "near144_at_stop": near_stop,
		"drain_near_s": snappedf(drain_near, 0.01), "drain_all_s": snappedf(drain_all, 0.01),
		"shown": (dk.get("shown") as Dictionary).size(), "quads": int((dk.get("render") as Node).get("stats")["quads"]),
		"regions": ((dk.get("render") as Node).get("regions") as Dictionary).size(),
		"collapses": int(st["collapses"]), "collapse_anim": int(st["collapses"]) - int(st["collapse_inst"]),
		"chips_spawned": chips_max, "chip_cap": int(dk.get("chip_cap")),
		"render_stats": (dk.get("render") as Node).get("stats"),
		"draw_calls_max": dc_max, "prims_max": prim_max,
		"mem_static_mb": snappedf(float(OS.get_static_memory_usage()) / 1048576.0, 0.1),
	}
	print("[dk-bench] ", JSON.stringify(out))
	await m.call("_shot", "dk_bench_%s" % tag)
	fc.queue_free()
	(cam_rig.get("cam") as Camera3D).make_current()
	player.visible = true


## 玩家 p 身边 60 米内随便一栋能拆的楼上的一点（楼面里 1 米、楼脚以上 2 米到 min(楼顶, 楼脚 + 70)）
static func _target(g: Object, p: Vector3, rng: RandomNumberGenerator, pbase: PackedFloat32Array, ptop: PackedFloat32Array) -> Vector3:
	for _i in 12:
		var q := p + Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))
		var part := int(g.call("part_at", q.x, q.z))
		if part <= 0:
			continue
		var b0 := pbase[part] + 2.0
		var y1 := minf(ptop[part], b0 + 70.0)
		if y1 <= b0 + 2.0:
			continue
		return Vector3(q.x, rng.randf_range(b0 + 2.0, y1), q.z)
	return Vector3(INF, 0, 0)


static func _pct(a: PackedFloat32Array) -> Dictionary:
	if a.is_empty():
		return {}
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	var n := s.size()
	return {"avg": snappedf(sum / float(n), 0.01), "p50": snappedf(s[n / 2], 0.01), "p95": snappedf(s[int(n * 0.95)], 0.01),
		"p99": snappedf(s[mini(int(n * 0.99), n - 1)], 0.01), "max": snappedf(s[n - 1], 0.01)}


static func _over(a: PackedFloat32Array, lim: float) -> float:
	var c := 0
	for v in a:
		if v > lim:
			c += 1
	return snappedf(100.0 * float(c) / maxf(float(a.size()), 1.0), 0.01)
