extends RefCounted
## CL-01 城市生活 · 自检（co_boot.gd 的 `--cl-test` 分派到这里）
##   Godot --headless --path . res://scripts/city/city_test.tscn -- --city-no-raid --co-shot --cl-test
## 车道不撞楼、路面平；行人路线不穿墙；落地小件不压车道；车流跑 90 秒不堵死、不重叠；炸一下 + 复原。最后 PASS / FAIL。故意不写 class_name。

static var _fails := 0


static func _chk(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
	print("[cl-test] %s %s" % ["OK " if ok else "BAD", msg])


static func _go(lv: Node, m: Node, x: float, z: float) -> void:
	var p := Vector3(x, float(lv.call("ground", x, z)) + 0.1, z)
	(m.get("player") as Node3D).global_position = p
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	(m.get("cam") as Object).call("snap", 0.0, -0.1, 6.0)
	for i in 4:
		await m.get_tree().process_frame
	print("[cl-test] 镜头在 %s" % str(m.get_viewport().get_camera_3d().global_position.round()))


## x = 不是一拨却贴到 0.45 米以内的有几对；y = 一个人 2 米内最多有几个不相干的人
static func _press(folk: Object) -> Vector2i:
	var fs: Array = folk.get("folk")
	var t := 0
	var mx := 0
	for i in fs.size():
		var a: Object = fs[i]
		if not bool(a.get("live")) or int(a.get("st")) == 8:
			continue
		var n := 0
		for j in fs.size():
			var b: Object = fs[j]
			if i == j or not bool(b.get("live")) or int(b.get("st")) == 8 or (a.get("act") != null and a.get("act") == b.get("act")) or a.get("boss") == b or b.get("boss") == a:
				continue
			var d := (a.get("pos") as Vector3).distance_to(b.get("pos") as Vector3)
			if d < 2.0:
				n += 1
			if d < 0.45 and j > i:
				t += 1
		mx = maxi(mx, n)
	return Vector2i(t, mx)


static func run(lv: Node, m: Node) -> void:
	_fails = 0
	var life: Object = lv.get("life")
	var w: Object = lv.get("world")
	_chk(life != null and life.get("cars") != null and life.get("folk") != null and life.get("props") != null, "城市生活建好了（%.0f ms）" % float(life.get("build_ms")))
	var cars: Object = life.get("cars")
	var folk: Object = life.get("folk")
	var props: Object = life.get("props")
	# 1. 车道
	var P: PackedVector3Array = cars.get("P")
	var st: PackedInt32Array = cars.get("st")
	var cnt: PackedInt32Array = cars.get("cnt")
	var hit := 0
	var at := Vector3.ZERO
	var worst := 0.0
	var step := 0.0
	var sat := Vector3.ZERO
	var wat := Vector3.ZERO
	var grid := {}
	for l in st.size():
		for i in range(st[l], st[l] + cnt[l]):
			var p := P[i]
			var t := (P[mini(i + 1, st[l] + cnt[l] - 1)] - P[maxi(i - 1, st[l])]).normalized()
			var r := Vector3(t.z, 0, -t.x)
			for o: float in [-0.95, 0.95]:
				for up: float in [0.8, 1.8]:
					if bool(w.call("solid_at", p + r * o + Vector3(0, up, 0))):
						hit += 1
						at = p
			var gy := float(lv.call("floor_at", p.x, p.z, p.y + 0.3))      # 路面：地面，或高架 / 桥 / 海湾新城的实心盒面（CU-01）
			if absf(gy - p.y) > worst:
				worst = absf(gy - p.y)
				wat = p
			if i > st[l]:
				var sl := absf(p.y - P[i - 1].y) / maxf(0.1, Vector2(p.x - P[i - 1].x, p.z - P[i - 1].z).length())
				if sl > step:
					step = sl
					sat = p
			if p.y - float(lv.call("ground", p.x, p.z)) < 2.5:      # 高架 / 桥上的车道不算（底下的步道摆小件没事）
				grid[Vector2i(int(floorf(p.x)), int(floorf(p.z)))] = true
	_chk(hit == 0 and worst < 0.1 and step < 0.5, "车道 %d 条 %d 点：撞到实心 %d（%s），离路面最多 %.2f 米（%s），最陡 %.0f%%（%s）" % [st.size(), P.size(), hit, str(at.round()), worst, str(wat.round()), step * 100.0, str(sat.round())])
	# 2. 小件不压车道
	var on := {}
	var on_at: Array[Vector2i] = []
	var total := 0
	for k: Object in props.get("kinds"):
		var nm: String = k.get("nm")
		var buf: PackedFloat32Array = k.get("buf")
		total += buf.size() / 20
		if nm in ["hole", "arr0", "arrl", "arrr", "petal", "leaf", "bunt", "lstr", "sdir", "siglamp", "bl", "awn", "acw"]:
			continue
		for i in buf.size() / 20:
			var c := Vector2i(int(floorf(buf[i * 20 + 3])), int(floorf(buf[i * 20 + 11])))
			for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if grid.has(c + d):
					on[nm] = int(on.get(nm, 0)) + 1
					on_at.append(Vector2i(c.x, c.y))
					break
	_chk(on.is_empty(), "小件 %d 件：压在车道上的 %s（%s）" % [total, str(on), str(on_at.slice(0, 6))])
	# 3. 行人路线
	var np: PackedVector2Array = folk.get("_p")
	var ns: PackedInt32Array = folk.get("_s")
	var nt: PackedInt32Array = folk.get("_to")
	var bad := 0
	var e := 0
	for a in np.size():
		for q in range(ns[a], ns[a + 1]):
			if nt[q] < a:
				continue
			e += 1
			var n := int(np[a].distance_to(np[nt[q]]))
			for u in n + 1:
				var p2 := np[a].lerp(np[nt[q]], float(u) / float(maxi(n, 1)))
				var y: float = folk.call("_y", p2.x, p2.y)      # 行人站的高度（海湾新城岛面 6.15，同 cl_folk._y）
				if bool(w.call("solid_at", Vector3(p2.x, y + 1.0, p2.y))):
					bad += 1
					at = Vector3(p2.x, y, p2.y)
					break
	_chk(bad <= e / 400, "行人路线 %d 段：穿墙 %d（%s）" % [e, bad, str(at.round())])
	# 4. 车流跑 90 秒
	var t0 := Time.get_ticks_msec()
	var cost := 0
	var still := 0
	var lap := 0
	var sum := 0.0
	var num := 0
	var fr := 0
	for s in 900:
		var u0 := Time.get_ticks_usec()
		cars.set("t_off", float(s) * 0.1)
		cars.call("_process", 0.1)
		cost += Time.get_ticks_usec() - u0
		fr += 1
		if s % 100 == 99:
			var cs: Array = cars.get("cars")
			for i in cs.size():
				var a: Object = cs[i]
				if int(a.get("lane")) < 0:
					continue
				num += 1
				sum += float(a.get("v"))
				if float(a.get("v")) < 0.1:
					still += 1
				for j in range(i + 1, cs.size()):
					var b: Object = cs[j]
					if int(b.get("lane")) >= 0 and (a.get("xf") as Transform3D).origin.distance_to((b.get("xf") as Transform3D).origin) < 2.0:
						lap += 1
	_chk(num > 0 and still < num * 0.6 and lap <= num / 25, "车流 90 秒：平均 %.1f 米/秒，停着的 %d / %d，叠在一起 %d，每帧 %.2f ms" % [sum / maxf(num, 1), still, num, lap, float(cost) / 1000.0 / fr])
	# 5. 行人：三处地方各过两分钟，看都在干什么、有没有挤在一起、有没有满街乱跑
	var pl0: Vector3 = (m.get("player") as Node3D).global_position
	for place: Array in [["市中心", 22.0, 26.0], ["街区", 360.0, 392.0], ["海滨", 1036.0, 500.0], ["沙滩", 40.0, 1140.0]]:
		await _go(lv, m, float(place[1]), float(place[2]))
		await m.get_tree().process_frame
		await m.get_tree().process_frame
		folk.call("reseed")
		cost = 0
		var sum2 := {}
		var tight := 0
		var crowd := 0
		var samp := 0
		for s in 2400:
			var u1 := Time.get_ticks_usec()
			cars.set("t_off", float(s) * 0.05)
			folk.call("_process", 0.05)
			cost += Time.get_ticks_usec() - u1
			if s % 200 == 199:
				samp += 1
				var o: Dictionary = folk.call("stats")
				for k2: String in o:
					sum2[k2] = int(sum2.get(k2, 0)) + int(o[k2])
				var r3 := _press(folk)
				tight += r3.x
				crowd = maxi(crowd, r3.y)
		var line := ""
		for k3: String in sum2:
			if int(sum2[k3]) > 0:
				line += " %s %.1f" % [k3, float(sum2[k3]) / samp]
		var live := float(sum2["在场"]) / samp
		_chk(live > 5.0 and float(sum2["跑"]) < float(sum2["在场"]) * 0.1 and float(tight) / samp < live * 0.04 and crowd <= 6,
			"行人 · %s：%s；贴到一起的 %.1f 对，互不相干的人 2 米内最多 %d 个，每帧 %.2f ms" % [place[0], line, float(tight) / samp, crowd, float(cost) / 2400000.0])
	await _go(lv, m, 360.0, 392.0)
	await m.get_tree().process_frame
	folk.call("reseed")
	for s in 200:
		folk.call("_process", 0.05)
	folk.call("on_blast", Vector3(360.0, 0.0, 392.0), 10.0)
	var run := 0
	var gaze := 0
	for f: Object in folk.get("folk"):
		run += 1 if bool(f.get("live")) and float(f.get("run")) > 0.0 else 0
		gaze += 1 if bool(f.get("live")) and float(f.get("look")) > 0.0 and float(f.get("run")) <= 0.0 else 0
	for s in 300:
		folk.call("_process", 0.05)
	var still2 := 0
	for f: Object in folk.get("folk"):
		still2 += 1 if bool(f.get("live")) and float(f.get("run")) > 0.0 else 0
	cars.set("t_off", 0.0)
	_chk(run > 0 and still2 == 0, "附近开打：跑开 %d 个，停下来看 %d 个；15 秒后还在跑的 %d 个" % [run, gaze, still2])
	await _go(lv, m, pl0.x, pl0.z)
	await m.get_tree().process_frame
	# 6. 炸 + 复原
	var pos: Vector3 = (m.get("player") as Node3D).global_position
	var u2 := Time.get_ticks_usec()
	life.call("on_blast", pos, 14.0, Vector3.FORWARD, 1.0)
	var bt := float(Time.get_ticks_usec() - u2) / 1000.0
	var dead := 0
	for k: Object in props.get("kinds"):
		dead += (k.get("dead") as Dictionary).size()
	var back := int(props.call("restore"))
	_chk(dead > 0 and back == dead, "炸 14 米：打掉 %d 件（%.2f ms），复原 %d 件" % [dead, bt, back])
	# 7. CL-02：飙车不撞车、飞机不穿楼、网点半透明判得对
	var race: Object = cars.get("race")
	if OS.get_cmdline_user_args().has("--cl-dbg"):
		# 加压：全城 7×7 个地方各放一拨飙车跑 40 秒，数穿墙（正常自检只在玩家脚下跑一处，碰不碰得上看运气）
		var hits := 0
		var frames := 0
		var where := {}
		for gx in range(-3, 4):
			for gz in range(-3, 4):
				await _go(lv, m, float(gx) * 190.0 + 20.0, float(gz) * 190.0 + 15.0)
				race.call("reseed")
				race.set("wait", 0.0)
				for s in 800:
					cars.set("t_off", float(s) * 0.05)
					cars.call("_process", 0.05)
					for c: Object in race.get("list"):
						if float(c.get("fly")) > 0.0:
							continue
						frames += 1
						var o3: Vector3 = (c.get("xf") as Transform3D).origin
						if bool(w.call("solid_at", o3 + Vector3(0, 1.0, 0))):
							hits += 1
							where[Vector3i(o3.round() / 10.0) * 10] = int(c.get("lane"))
		print("[cl-dbg] 飙车加压：%d 帧里穿墙 %d，地方 %s" % [frames, hits, str(where)])
		await _go(lv, m, pl0.x, pl0.z)
		race.call("reseed")
	var bump := 0
	var wall := 0
	var wall_at: Array[Vector3i] = []
	var top := 0.0
	var seen := 0
	for s in 2400:
		cars.set("t_off", float(s) * 0.05)
		cars.call("_process", 0.05)
		top = maxf(top, float(race.get("top_v")))
		for c: Object in race.get("list"):
			if float(c.get("fly")) > 0.0:
				continue
			seen += 1
			var xf: Transform3D = c.get("xf")
			if bool(w.call("solid_at", xf.origin + Vector3(0, 1.0, 0))):
				wall += 1
				if wall_at.size() < 6:
					wall_at.append(Vector3i(xf.origin.round()))
				if OS.get_cmdline_user_args().has("--cl-dbg"):
					var ln: int = c.get("lane")
					var Pz: PackedVector3Array = cars.get("P")
					var s0: int = (cars.get("st") as PackedInt32Array)[ln]
					var n0: int = (cars.get("cnt") as PackedInt32Array)[ln]
					print("[cl-dbg] 穿墙 lane %d (%s→%s) s %.1f off %.2f at %s gnd %.2f floor %.2f solid_lane %s" % [ln, str(Pz[s0].round()), str(Pz[s0 + n0 - 1].round()), float(c.get("s")), float(c.get("off")), str(xf.origin), float(lv.call("ground", xf.origin.x, xf.origin.z)), float(lv.call("floor_at", xf.origin.x, xf.origin.z, xf.origin.y + 0.3)), str(bool(w.call("solid_at", (cars.call("_at", ln, float(c.get("s"))) as Vector3) + Vector3(0, 1.0, 0))))])
			for o: Object in (cars.get("cars") as Array) + (race.get("list") as Array):
				if o != c and int(o.get("lane")) >= 0 and (o.get("xf") as Transform3D).origin.distance_to(xf.origin) < 1.7:
					bump += 1
	_chk(int(race.get("runs")) >= 2 and seen > 400 and top > 24.0 and wall == 0 and bump < seen / 50, "飙车 2 分钟：来了 %d 拨，最快 %.0f 米/秒，穿墙 %d（%s），蹭到别的车 %d / %d 帧" % [int(race.get("runs")), top, wall, str(wall_at), bump, seen])
	cars.set("t_off", 0.0)
	var sky: GDScript = load("res://scripts/city_life/cl_sky.gd")
	var low := 1.0e9
	for i in (sky.get_script_constant_map()["FLY"] as Array).size():
		for q in 720:
			var x2: Transform3D = sky.call("pose", i, float(q) * 0.5)
			var z2 := 1.8 if i > 2 else 1.0
			for w8: Vector3 in [Vector3.ZERO, Vector3(8, 0, 0) * z2, Vector3(-8, 0, 0) * z2, Vector3(0, -2.5, 4), Vector3(0, -2.5, -30)]:
				var p3 := x2.origin + x2.basis.orthonormalized() * w8
				if maxf(absf(p3.x), absf(p3.z)) > 1400.0:
					continue
				low = minf(low, p3.y - float(lv.call("ground", p3.x, p3.z)))
				if bool(w.call("solid_at", p3)):
					low = -1.0
	_chk(low > 20.0, "飞机：离地最低 %.0f 米，不穿楼" % low)
	var see: Object = life.get("see")
	see.set("ok", true)
	see.set("cam", Vector3(0, 2.6, 6.0))
	see.set("feet", Vector3.ZERO)
	see.set("chest", Vector3(0, 0.95, 0))
	see.set("reach", 7.0)
	var got: Array = [see.call("man", Vector3(0, 0, 3.0), 1.5), see.call("man", Vector3(0.4, 0, 0.2), 1.5), see.call("man", Vector3(2.0, 0, 3.0), 1.5), see.call("man", Vector3(0, 0, -2.0), 1.5), see.call("man", Vector3(0, 0, 3.5), 0.35),
		see.call("box", Transform3D(Basis(Vector3.UP, 1.2), Vector3(0, 0, 2.5)), 2.2), see.call("box", Transform3D(Basis.IDENTITY, Vector3(4.5, 0, 2.5)), 2.2), see.call("box", Transform3D(Basis.IDENTITY, Vector3(0.6, 0, 0.5)), 2.2)]
	_chk(got == [true, true, false, false, false, true, false, true], "网点半透明：中间的人、叠着的人、旁边的、身后的、脚边的猫、中间的车、旁边的车、叠着的车 = %s" % str(got))
	# 8. CL-03：房子变网点
	var wl: Object = see.get("wall")
	for s in 900:
		if (wl.get("_todo") as Array).is_empty() and (wl.get("_first") as Dictionary).is_empty() and s > 60:
			break
		await m.get_tree().process_frame
	_chk(int(wl.get("kinds")) > 800 and (wl.get("bad") as PackedStringArray).is_empty() and (wl.get("_var") as Dictionary).size() >= 7, "房子网点：登记 %d 块、%d 种着色器都拼得出看穿版，坏的 %s" % [int(wl.get("kinds")), (wl.get("_var") as Dictionary).size(), str(wl.get("bad"))])
	var rg := RandomNumberGenerator.new()
	rg.seed = 5
	var tried := 0
	var okn := 0
	var left := 0
	var dirty := 0
	see.set_process(false)
	for s in 4000:
		if tried >= 40:
			break
		var c8 := Vector3(rg.randf_range(-900, 900), 0, rg.randf_range(-900, 900))
		c8.y = float(lv.call("ground", c8.x, c8.z)) + 0.95
		var k8 := c8 + Vector3(0, 2.5, 8.0).rotated(Vector3.UP, rg.randf() * TAU)
		if bool(w.call("solid_box_at", c8)) or bool(w.call("solid_any", c8.x, c8.z, 0.5)) or not bool(w.call("solid_box_at", c8.lerp(k8, 0.6))):
			continue
		tried += 1
		for q in 20:
			wl.call("tick", true, k8, c8, 0.02)
		okn += 1 if float(wl.get("zone")) > 0.9 and not (wl.get("active") as Dictionary).is_empty() else 0
		var was: Dictionary = (wl.get("active") as Dictionary).duplicate()
		for q in 40:
			wl.call("tick", false, k8, c8, 0.02)
		left += (wl.get("active") as Dictionary).size()
		for g: GeometryInstance3D in was:
			dirty += 1 if g.material_override != (was[g] as Array)[0] else 0
	see.set_process(true)
	_chk(tried >= 30 and okn == tried and left == 0 and dirty == 0, "房子网点：%d 处被墙挡住的地方变了 %d 处，走开以后没换回来的 %d 块、材质不对的 %d 块" % [tried, okn, left, dirty])
	_chk((m.get("cam") as Object).get("occl_fn") == Callable(wl, "_cam_h"), "镜头只认地形往前收，楼不收")
	print("[cl-test] %s（用时 %d ms）" % ["PASS" if _fails == 0 else "FAIL %d" % _fails, Time.get_ticks_msec() - t0])
