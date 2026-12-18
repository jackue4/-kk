extends RefCounted
## CE-01 涩谷外圈分区 · 截图 / 自检 / 性能（city_boot.gd 的 `--ce-shot` / `--ce-test` / `--ce-perf` 分派到这里；这三个开关自带 `--city-districts`）
##   用法：Godot --path . res://scripts/city/city_test.tscn -- --ce-shot [--tag=名]      每个分区若干机位（一律配 --city-no-raid 跑：有怪会把人打死、关卡被换掉），拍 _shots/preview/ce_<tag>_*.jpg
##         Godot --headless --path . res://scripts/city/city_test.tscn -- --ce-test         补丁 / 碰撞 / 搜打撤投放自检（打印 [ce-test] OK / BAD，最后 PASS / FAIL）
##         Godot --path . res://scripts/city/city_test.tscn -- --ce-perf [--tag=名]         几个机位量帧时间（分区开着）；对照不带 --city-districts 的原图见 --city-perf
## 朝向换算：玩家面向 = (-sin yaw, -cos yaw)（yaw 0 = 朝北 -z），所以 yaw = atan2(-dx, -dz)。
## 故意不写 class_name。

const Zones := preload("res://scripts/city_ext/ce_zones.gd")

static var _fails := 0


static func yaw_to(a: Vector2, b: Vector2) -> float:
	return atan2(-(b.x - a.x), -(b.y - a.y))


static func _tag() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			return "_" + a.get_slice("=", 1)
	return ""


## [名, 站位 x, z, 看向 x, z, pitch, zoom, 飞行高度（<0 = 站地上）]
static func views() -> Array:
	var v: Array = []
	# 神宫参道（中轴 x = -720：南口鸟居 z -616 → 广场 z -725 → 社殿 z -813）
	v.append(["shrine_1_gate", -720.0, -588.0, -720.0, -700.0, 0.06, 9.0, -1.0])
	v.append(["shrine_2_path", -724.0, -636.0, -716.0, -770.0, 0.06, 8.0, -1.0])
	v.append(["shrine_3_plaza", -700.0, -706.0, -725.0, -800.0, 0.06, 9.0, -1.0])
	v.append(["shrine_4_pond", -770.0, -700.0, -806.0, -724.0, -0.06, 8.0, -1.0])
	v.append(["shrine_5_stage", -690.0, -736.0, -640.0, -720.0, 0.04, 8.0, -1.0])
	v.append(["shrine_7_senbon", -650.0, -618.0, -645.0, -690.0, 0.04, 8.0, -1.0])
	v.append(["shrine_8_pagoda", -762.0, -640.0, -794.0, -656.0, 0.14, 9.0, -1.0])
	v.append(["shrine_9_hall", -708.0, -752.0, -722.0, -811.0, 0.12, 9.0, -1.0])
	v.append(["shrine_6_air", -668.0, -586.0, -726.0, -740.0, -0.42, 12.0, 62.0])
	# 竹下通（中轴 x = 720：拱门 z -498 → 广场 z -606 → 扭蛋塔 z -644 → 大道 z -697）
	v.append(["take_1_arch", 720.0, -474.0, 720.0, -560.0, 0.06, 9.0, -1.0])
	v.append(["take_2_lane", 718.0, -524.0, 720.0, -640.0, 0.05, 8.0, -1.0])
	v.append(["take_3_plaza", 738.0, -592.0, 712.0, -640.0, 0.08, 9.0, -1.0])
	v.append(["take_4_alley", 648.0, -512.0, 648.0, -600.0, 0.05, 7.0, -1.0])
	v.append(["take_5_boulevard", 640.0, -695.0, 790.0, -697.0, 0.04, 8.0, -1.0])
	v.append(["take_6_air", 752.0, -478.0, 716.0, -620.0, -0.42, 12.0, 56.0])
	# 道玄坂（主路 z = 600，从东往西升坡，坡顶塔 x -806）
	v.append(["dogen_1_foot", -594.0, 601.0, -700.0, 600.0, 0.08, 9.0, -1.0])
	v.append(["dogen_2_mid", -676.0, 600.0, -790.0, 600.0, 0.10, 8.0, -1.0])
	v.append(["dogen_3_live", -676.0, 584.0, -712.0, 570.0, 0.10, 8.0, -1.0])
	v.append(["dogen_4_top", -756.0, 612.0, -806.0, 598.0, 0.16, 9.0, -1.0])
	v.append(["dogen_5_back", -650.0, 544.0, -760.0, 544.0, 0.04, 7.0, -1.0])
	v.append(["dogen_6_air", -606.0, 572.0, -760.0, 604.0, -0.34, 12.0, 58.0])
	# 异象口袋
	v.append(["pocket_1_red", 716.0, 196.0, 724.0, 250.0, 0.14, 9.0, -1.0])
	v.append(["pocket_2_blue", -236.0, 764.0, -244.0, 710.0, 0.14, 9.0, -1.0])
	v.append(["pocket_3_air", 262.0, -634.0, 236.0, -720.0, -0.30, 12.0, 44.0])
	# 远景：路口往东看东京铁塔；全城塔
	v.append(["far_1_tower", 420.0, 0.0, 1300.0, 250.0, 0.04, 12.0, 130.0])
	v.append(["far_2_sky", -60.0, 330.0, 143.0, 117.0, 0.30, 12.0, 60.0])
	return v


static func run(lv: Node, m: Node, place: Callable) -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--ce-keys"):
		await _keys(m)
	elif args.has("--ce-test"):
		await _test(lv, m, place)
	elif args.has("--ce-perf"):
		await _perf(lv, m, place)
	else:
		await _shots(lv, m, place)


## 用 F10 GM 面板「场景」页的传送按钮挨个去，看主角到没到对应分区（`--ce-test --ce-keys`，要有窗口；2026-12-17 起数字键不再传送）
static func _keys(m: Node) -> void:
	var tps: Array = Zones.teleports()
	await _secs(m, 1.0)
	for i in tps.size():
		for d: Array in (m.get("level") as Node).call("gm_places"):
			if str(d[0]) == str((tps[i] as Dictionary)["name"]):
				(d[1] as Callable).call()
		await _secs(m, 1.2)
		var t: Dictionary = tps[i]
		var p: Vector3 = (m.get("player") as Node3D).global_position
		var off := Vector2(p.x - float(t["x"]), p.z - float(t["z"])).length()
		print("[ce-keys] %s 第 %d 个 → %s，离目标 %.1f 米，脚下高 %.1f" % ["OK " if off < 12.0 else "BAD", i + 1, str(t["name"]), off, p.y])


static func _secs(m: Node, t: float) -> void:
	var a := 0.0
	while a < t:
		await m.get_tree().process_frame
		a += m.get_process_delta_time()


static func _shots(lv: Node, m: Node, place: Callable) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	if hud != null:
		hud.set("visible", false)
	for ch in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var only := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	var tag := _tag()
	var ext: Node = lv.get("ext")
	print("[ce-shot] 视觉节点 %s、统计 %s" % [ext != null, str(ext.get("stats")) if ext != null else ""])
	for v: Array in views():
		if only != "" and not str(v[0]).begins_with(only):
			continue
		var from := Vector2(float(v[1]), float(v[2]))
		var yaw := yaw_to(from, Vector2(float(v[3]), float(v[4])))
		var fly := float(v[7]) >= 0.0
		var pos := Vector3(from.x, float(v[7]) if fly else 0.0, from.y)
		place.call(lv, pos, yaw, float(v[5]), float(v[6]), fly)
		await _secs(m, 1.4)
		await m.call("_shot", "ce%s_%s" % [tag, v[0]])
		if str(v[0]).begins_with("far"):
			var tw := (ext.get("far") as Object).get("tower") as MeshInstance3D
			print("[ce-shot] 铁塔 ", tw.global_transform, " 可见 ", tw.is_visible_in_tree(), " 镜头 ", m.get_viewport().get_camera_3d().global_transform, " far ", m.get_viewport().get_camera_3d().far, " 顶点 ", (tw.mesh as ArrayMesh).surface_get_array_len(0), " haze ", tw.mesh.surface_get_material(0).get_shader_parameter("haze"))
		print("[ce-shot] ", v[0], "  口袋=", str(ext.get("mood").get("weight")) if ext != null else "")


# ---------- 自检 ----------

static func _chk(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
	print("[ce-test] %s %s" % ["OK " if ok else "BAD", msg])


static func _test(lv: Node, m: Node, place: Callable) -> void:
	_fails = 0
	var d: Object = lv.get("data")
	var w: Object = lv.get("world")
	var rep: Dictionary = (d.get("meta") as Dictionary).get("ce", {})
	_chk(not rep.is_empty(), "补丁报告在（挖 %d 栋、加 %d 栋、丢 %d 个三角形、%.0f ms）" % [int(rep.get("removed", 0)), int(rep.get("added", 0)), int(rep.get("tris_dropped", 0)), float(rep.get("ms", 0.0))])
	_chk(int(rep.get("removed", 0)) > 20 and int(rep.get("added", 0)) > 60, "挖得掉、加得上（至少挖 20 栋 / 加 60 栋）")
	# 1. 分区里没有残留的外圈合成楼；新楼是非核心
	var bad := 0
	var leak := 0
	var half: int = d.get("half")
	for z: Dictionary in Zones.DISTRICTS:
		var r: Rect2 = z["rect"]
		var seen := {}
		var x := r.position.x + 0.5
		while x < r.end.x:
			var zz := r.position.y + 0.5
			while zz < r.end.y:
				var b: int = d.call("bid_at", x, zz)
				if b != 0 and not seen.has(b):
					seen[b] = true
					if d.call("is_core", b):
						leak += 1
					elif not (rep.get("new_ids", []) as Array).has(b):
						bad += 1
				zz += 3.0
			x += 3.0
	_chk(leak == 0, "分区里没有核心（能拆）楼（%d）" % leak)
	_chk(bad == 0, "分区里没有残留的外圈合成楼（%d）" % bad)
	# 2. 碰撞：新楼里是实心、街上是空的；道玄坂的坡抬起来了
	var take: Dictionary = (rep.get("districts", {}) as Dictionary).get("takeshita", {})
	var mx: float = float(take.get("main_x", 720.0))
	var z_mid := -560.0
	_chk(not bool(w.call("solid_at", Vector3(mx, float(d.call("height", mx, z_mid)) + 1.0, z_mid))), "竹下通主街中线站得进去（不是实心）")
	var blocked := 0
	for dx in [-9.0, 9.0]:
		if bool(w.call("solid_at", Vector3(mx + dx, float(d.call("height", mx + dx, z_mid)) + 2.0, z_mid))):
			blocked += 1
	_chk(blocked >= 1, "主街两侧的楼是实心（%d / 2 个采样点）" % blocked)
	var h0: float = d.call("height", -600.0, 600.0)
	var h1: float = d.call("height", -735.0, 600.0)
	_chk(h1 - h0 > 8.0, "道玄坂的坡抬起来了（坡脚 %.1f → 坡顶 %.1f）" % [h0, h1])
	# 3. 神社碰撞
	var sh: Dictionary = (rep.get("districts", {}) as Dictionary).get("shrine", {})
	var hall: Vector3 = sh.get("hall", Vector3.ZERO)
	_chk(bool(w.call("solid_at", Vector3(hall.x, float(d.call("height", hall.x, hall.z + 6.0)) + 2.0, hall.z + 6.0))), "神社拜殿是实心")
	# 4. 搜打撤投放
	var raid: Node = lv.get("_raid_glue")
	if raid == null:
		_chk(false, "没挂搜打撤（`--city-no-raid`？）")
	else:
		var geo: Object = raid.get("geo")
		var camps: Array = geo.call("camp_points")
		var sites: Array = geo.call("search_points")
		var gates: Array = geo.call("gates")
		for z: Dictionary in Zones.DISTRICTS:
			var r2: Rect2 = z["rect"]
			var nc := 0
			var ne := 0
			var lvs := PackedInt32Array()
			var kinds := {}
			for c: Dictionary in camps:
				var p: Vector3 = c["pos"]
				if r2.has_point(Vector2(p.x, p.z)):
					nc += 1
					if bool(c.get("elite", false)):
						ne += 1
					lvs.append(int(geo.call("level_at", p.x, p.z)))
					for k in c["kinds"]:
						kinds[str(k)] = true
			var ns := 0
			var sk := {}
			for s: Dictionary in sites:
				var p2: Vector3 = s["pos"]
				if r2.has_point(Vector2(p2.x, p2.z)):
					ns += 1
					sk[str(s["kind"])] = int(sk.get(str(s["kind"]), 0)) + 1
			var lo := 999
			var hi := 0
			for l in lvs:
				lo = mini(lo, l)
				hi = maxi(hi, l)
			print("[ce-test] %s：刷怪点 %d（精英 %d）等级 %d~%d 怪种 %s；搜点 %d %s" % [z["name"], nc, ne, lo, hi, str(kinds.keys()), ns, str(sk)])
			_chk(nc >= 3 and ns >= 4, "%s 里有刷怪点 / 搜点（%d / %d）" % [z["name"], nc, ns])
			_chk(lvs.size() > 0 and lo >= int((z["lv"] as Array)[0]) - 1 and hi <= int((z["lv"] as Array)[1]) + 1, "%s 的怪等级落在 %s 内（%d~%d）" % [z["name"], str(z["lv"]), lo, hi])
		for pk: Dictionary in Zones.POCKETS:
			var np_ := 0
			var urn := false
			for c2: Dictionary in camps:
				var p3: Vector3 = c2["pos"]
				if Vector2(p3.x, p3.z).distance_to(pk["c"]) < float(pk["r"]) + 6.0:
					np_ += 1
			for s2: Dictionary in sites:
				var p4: Vector3 = s2["pos"]
				if str(s2["kind"]) == "urn" and Vector2(p4.x, p4.z).distance_to(pk["c"]) < float(pk["r"]):
					urn = true
			_chk(np_ >= 1 and urn, "%s 里有精英点（%d）和宝舱（%s）" % [pk["name"], np_, urn])
		var shrine_gate := false
		for g: Dictionary in gates:
			var gp: Vector3 = g["pos"]
			if (Zones.district("shrine")["rect"] as Rect2).has_point(Vector2(gp.x, gp.z)):
				shrine_gate = true
		_chk(shrine_gate, "神宫参道里有撤离传送阵（鸟居口）")
		# 全部点都在点表范围里、不在楼里
		var out_n := 0
		for c3: Dictionary in camps:
			if bool(c3.get("roof", false)):
				continue          # 楼顶点本来就在楼里
			var p5: Vector3 = c3["pos"]
			if absf(p5.x) > 880.0 or absf(p5.z) > 880.0 or int(d.call("bid_at", p5.x, p5.z)) != 0:
				out_n += 1
		_chk(out_n == 0, "刷怪点都在 ±880 内、不在楼里（%d 个违规）" % out_n)
		# 原来三圈的精英率 / 回报不能因为多了分区圈而变；刷怪点散开 8 米后等级不能跨界跳档
		var base: Array = (load("res://scripts/raid_kit/rk_rules.gd") as GDScript).call("fill", geo.call("_base_spec"))
		var now: Array = geo.get("zones")
		var same := true
		for zi in base.size():
			for key: String in ["heat", "bonus", "elite_p", "rank", "camp_gap", "site_n"]:
				same = same and (base[zi] as Dictionary)[key] == (now[zi] as Dictionary)[key]
		_chk(same, "原来三圈的数值没被分区改动")
		# 指纹：同一份代码每次、每台机器都该一样（联机各端各算各的）
		var fp := []
		for c8: Dictionary in camps:
			fp.append([c8["pos"], c8["kinds"], c8["n"]])
		var gh := HashingContext.new()
		gh.start(HashingContext.HASH_MD5)
		gh.update(d.get("bid"))
		print("[ce-test] 指纹：楼号 %s 布点 %d 种子 %d" % [gh.finish().hex_encode().left(12), hash(fp), int(geo.call("seed_"))])
		var away_bad := 0
		for d9: Dictionary in Zones.DISTRICTS:
			var r9: Rect2 = d9["rect"]
			for c9: Vector2 in [r9.position, r9.end - Vector2(0.01, 0.01), Vector2(r9.position.x, r9.end.y - 0.01), Vector2(r9.end.x - 0.01, r9.position.y), r9.get_center()]:
				if Zones.away(c9.x, c9.y, 0.0):
					away_bad += 1
		_chk(away_bad == 0, "分区快速排除没把分区自己排掉")
		var sp_bad := 0
		var sps: Array = geo.call("spawn_points")
		for s9: Vector3 in sps:
			if int(geo.call("level_at", s9.x, s9.z)) > 10:
				sp_bad += 1
		_chk(sps.size() >= 6 and sp_bad == 0, "出生点 %d 处，都在 10 级以内（%d 个违规）" % [sps.size(), sp_bad])
		var jump := 0
		for c4: Dictionary in camps:
			var p6: Vector3 = c4["pos"]
			if bool(c4.get("roof", false)):
				continue
			for k in 8:
				var q := p6 + Vector3(cos(TAU * float(k) / 8.0), 0.0, sin(TAU * float(k) / 8.0)) * 8.0
				if absi(int(geo.call("level_at", q.x, q.z)) - int(geo.call("level_at", p6.x, p6.z))) > 2:
					jump += 1
					break
		_chk(jump == 0, "刷怪点散开 8 米等级不跨界跳（%d 个违规）" % jump)
	print("[ce-test] %s（%d 项失败）" % ["PASS" if _fails == 0 else "FAIL", _fails])


# ---------- 性能 ----------

static func _perf(lv: Node, m: Node, place: Callable) -> void:
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	var hud: Node = m.get("hud")
	if hud != null:
		hud.set("visible", false)
	for ch in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var spots := [
		["spawn_ref", 22.0, 26.0, 0.85, 0.0, 9.0, -1.0],
		["shrine_gate", -720.0, -588.0, 0.0, 0.04, 9.0, -1.0],
		["shrine_air", -720.0, -520.0, 0.0, -0.40, 14.0, 80.0],
		["take_lane", 720.0, -520.0, 0.0, 0.06, 8.0, -1.0],
		["take_air", 720.0, -420.0, 0.0, -0.42, 14.0, 75.0],
		["dogen_mid", -680.0, 600.0, 1.5708, 0.10, 8.0, -1.0],
		["dogen_air", -540.0, 600.0, 1.5708, -0.38, 14.0, 70.0],
		["pocket_red", 720.0, 160.0, 3.14159, 0.10, 9.0, -1.0],
		["far_east", 0.0, 6.0, -1.5708, 0.10, 9.0, -1.0],
	]
	var tag := _tag()
	for s: Array in spots:
		var fly := float(s[6]) >= 0.0
		place.call(lv, Vector3(float(s[1]), float(s[6]) if fly else 0.0, float(s[2])), float(s[3]), float(s[4]), float(s[5]), fly)
		await _secs(m, 1.5)
		var acc := 0.0
		var worst := 0.0
		var n := 0
		var gpu := 0.0
		var gs: Array[float] = []
		var fs: Array[float] = []
		var cpu := 0.0
		var rid := lv.get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var t_end := 3.0
		var t := 0.0
		while t < t_end:
			await m.get_tree().process_frame
			var dt: float = m.get_process_delta_time()
			t += dt
			acc += dt
			worst = maxf(worst, dt)
			n += 1
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			gs.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			fs.append(dt * 1000.0)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		var info := RenderingServer
		gs.sort()
		fs.sort()
		print("[ce-med]%s %s 帧中位 %.2f GPU 中位 %.2f GPU 低位(10%%) %.2f" % [tag, s[0], fs[n / 2], gs[n / 2], gs[n / 10]])
		print("[ce-perf]%s %s：平均 %.2f ms（%.0f fps）、最慢 %.1f ms、GPU %.2f ms、渲染 CPU %.2f ms、绘制调用 %d、图元 %d" % [tag, s[0], acc / n * 1000.0, n / acc, worst * 1000.0, gpu / n, cpu / n,
				int(info.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)), int(info.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))])
