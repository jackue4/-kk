extends RefCounted
## CO-01 涩谷海岸 · 截图 / 自检 / 性能（city_boot.gd 的 `--co-shot` / `--co-test` / `--co-perf` / `--co-ride` 分派到这里）
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --co-shot [--tag=名] [--only=机位前缀]      拍 _shots/preview/co<名>_<机位>.jpg
##   Godot --headless --path . res://scripts/city/city_test.tscn -- --co-test        路面平整 / 列车净空 / 时刻表 / 可达 / 边界自检，最后 PASS / FAIL
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --co-perf     几个机位量帧时间
##   Godot --path . res://scripts/city/city_test.tscn -- --city-no-raid --co-ride     把人放上观景车载 40 秒，看有没有掉下去
## 故意不写 class_name。

static var _fails := 0


static func yaw_to(a: Vector2, b: Vector2) -> float:
	return atan2(-(b.x - a.x), -(b.y - a.y))


static func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


static func _secs(m: Node, t: float) -> void:
	var a := 0.0
	while a < t:
		await m.get_tree().process_frame
		a += m.get_process_delta_time()


static func _quiet(m: Node) -> void:
	(m.get("cam") as Node).set("capture_mouse", false)
	for ch in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false


## [名, 站位 x, z, 看向 x, z, pitch, zoom, 高度（<0 = 站地上）, 列车时刻（可省）：[第几列, 路线边, 沿边米]]
static func views() -> Array:
	return [
		["air_all", 1900.0, 1900.0, 0.0, 0.0, -0.42, 12.0, 520.0],
		["air_se", 1500.0, 1250.0, 900.0, 700.0, -0.30, 12.0, 190.0],
		["air_sw", -900.0, 1600.0, -1250.0, 700.0, -0.24, 12.0, 170.0],
		["air_nw", -1650.0, -700.0, -1150.0, -1400.0, -0.20, 12.0, 210.0],
		["air_ne", 1250.0, -900.0, 300.0, -1300.0, -0.26, 12.0, 220.0],
		["cross", 2.0, 1066.0, -2.0, 1104.0, 0.04, 8.0, -1.0],
		["street", 120.0, 1000.0, 118.0, 1090.0, 0.02, 8.0, -1.0],
		["town", 60.0, 1032.4, 220.0, 1032.4, 0.06, 7.0, -1.0],
		["seaside", 140.0, 1119.0, -60.0, 1124.0, 0.02, 8.0, -1.0],
		["beach", 160.0, 1150.0, -60.0, 1172.0, 0.04, 8.0, -1.0],
		["shore_air", 330.0, 1235.0, 60.0, 1120.0, -0.20, 10.0, 34.0],
		["isle", -600.0, 1290.0, -530.0, 1575.0, 0.06, 9.0, -1.0],
		["isle_air", -330.0, 1330.0, -560.0, 1600.0, -0.16, 12.0, 70.0],
		["seast", 1279.0, 34.0, 1287.0, -30.0, 0.04, 8.0, -1.0],
		["seast_air", 1225.0, 110.0, 1300.0, -20.0, -0.16, 10.0, 26.0],
		["prom", 1046.0, 340.0, 1050.0, 200.0, 0.05, 8.0, -1.0],
		["pier", 1086.0, 420.0, 1230.0, 420.0, 0.05, 9.0, -1.0],
		["wheel", 1052.0, -230.0, 1030.0, -330.0, 0.16, 9.0, -1.0],
		["@cliff", "coast", 2960.0, 60.0, 0.0, 9.0],
		["@cliff2", "coast", 3160.0, 50.0, 0.02, 9.0],
		["@tunnel_in", "coast", 3520.0, 40.0, 0.04, 8.0],
		["@tunnel", "coast", 3640.0, 40.0, 0.03, 7.0],
		["@tunnel_out", "coast", 3730.0, 30.0, 0.03, 8.0],
		["@hairpin", "touge", 820.0, 60.0, 0.0, 9.0],
		["@hairpin2", "touge", 1290.0, 50.0, 0.0, 9.0],
		["@ridge", "touge", 3000.0, 50.0, 0.0, 9.0],
		["@touge_t", "touge", 3480.0, 30.0, 0.04, 8.0],
		["@north", "north", 900.0, 50.0, 0.0, 9.0],
		["@bridge", "island", 60.0, 60.0, 0.02, 9.0],
		["hair_air", 640.0, -1010.0, 420.0, -1230.0, -0.34, 12.0, 150.0],
		["arch", -60.0, -1290.0, -150.0, -1400.0, -0.06, 12.0, 120.0],
		["summit", -1219.0, -1362.0, -1100.0, -1230.0, 0.04, 9.0, -1.0],
		["sumst", -1262.0, -1410.0, -1270.0, -1440.0, 0.04, 9.0, -1.0],
		["ave", 952.0, 300.0, 958.0, 100.0, 0.04, 9.0, -1.0],
		["core", 22.0, 26.0, -22.0, -14.0, 0.06, 9.0, -1.0],
		["jr", 60.0, -110.0, 70.0, -170.0, 0.10, 9.0, -1.0],
		# 人眼高度的街景：查街面细节（st = 城里、cs = 海边）
		["line0", 1036.0, 500.0, 1036.0, 420.0, -0.05, 4.0, -1.0],
		["line1", 1036.0, 500.0, 1036.0, 420.0, -0.05, 4.0, -1.0],
		["line2", 1036.0, 500.0, 1036.0, 420.0, -0.05, 4.0, -1.0],
		# 拍活动用：站过去以后自己找最近的一拨（_act_cam），名字最后一位是种类
		["ac_0", 360.0, 392.0, 360.0, 480.0, 0.0, 5.0, -1.0], ["ac_1", 360.0, 420.0, 360.0, 480.0, 0.0, 6.0, -1.0], ["ac_2", 22.0, 26.0, 0.0, 0.0, 0.0, 7.0, -1.0],
		["ac_3", 360.0, 480.0, 360.0, 560.0, 0.0, 5.0, -1.0], ["ac_4", 1036.0, 500.0, 1036.0, 420.0, 0.0, 5.0, -1.0], ["ac_5", 360.0, 360.0, 360.0, 300.0, 0.0, 5.0, -1.0],
		["ac_6", 1036.0, 420.0, 1036.0, 300.0, 0.0, 5.0, -1.0], ["ac_7", 40.0, 1140.0, 40.0, 1200.0, 0.0, 5.0, -1.0], ["ac_8", 520.0, 1135.0, 520.0, 1200.0, 0.0, 8.0, -1.0],
		["lf1", 360.0, 392.0, 360.0, 480.0, 0.06, 7.0, -1.0],
		["lf2", 464.5, 400.0, 466.0, 480.0, 0.04, 5.0, -1.0],
		["lf3", 452.0, 440.0, 480.0, 480.0, -0.40, 12.0, 20.0],
		["lf4", -32.0, 34.0, 0.0, -8.0, -0.30, 10.0, 13.0],
		["lf5", -52.0, -14.5, -110.0, -14.0, 0.05, 6.0, -1.0],
		["lf6", 20.0, 1138.0, 60.0, 1160.0, -0.02, 7.0, -1.0],
		["lf7", 1042.0, 386.0, 1051.0, 366.0, 0.04, 7.0, -1.0],
		["lf8", 255.0, 60.0, 258.0, 0.0, -0.10, 9.0, 8.0],
		["lf9", -355.0, 135.0, -355.0, 200.0, 0.05, 5.0, -1.0],
		# CL-02 拓宽过的商业街
		["wd1", -38.0, -38.0, -66.0, -70.0, 0.04, 6.0, -1.0],
		["wd2", -70.0, 71.0, -130.0, 98.0, 0.04, 6.0, -1.0],
		["wd3", -106.0, -120.0, -118.0, -75.0, 0.04, 6.0, -1.0],
		["wd4", -60.0, 20.0, -150.0, -70.0, -0.55, 10.0, 75.0],
		["st1", -14.0, 10.0, -60.0, -8.0, 0.10, 6.0, -1.0],
		["st2", -70.0, -30.0, -110.0, -50.0, 0.12, 6.0, -1.0],
		["st3", -20.0, 60.0, -30.0, 110.0, 0.10, 6.0, -1.0],
		["st4", 110.0, 20.0, 160.0, 10.0, 0.10, 6.0, -1.0],
		["st5", 420.0, 432.0, 420.0, 500.0, 0.10, 6.0, -1.0],
		["st6", -530.0, 300.0, -600.0, 300.0, 0.10, 6.0, -1.0],
		["st7", 560.0, -420.0, 600.0, -420.0, 0.10, 6.0, -1.0],
		["st8", 300.0, 700.0, 300.0, 780.0, 0.10, 6.0, -1.0],
		["cs1", -260.0, 1021.0, -100.0, 1021.0, 0.08, 6.0, -1.0],
		["cs2", -120.0, 1100.0, -60.0, 1098.0, 0.06, 6.0, -1.0],
		["cs3", 1030.0, 500.0, 1046.0, 420.0, 0.06, 6.0, -1.0],
		["cs4", -300.0, 1150.0, -240.0, 1150.0, 0.06, 6.0, -1.0],
	]


## 把时钟定在「第 i 列车正在某条边上走了 d 米」的那一刻
static func freeze(tr: Object, i: int, edge: String, d: float) -> bool:
	var routes: Array = tr.get("routes")
	var t0 := 1000.0 * 900.0
	for k in 400:
		var t := t0 + float(k) * 900.0 - float(i) * 300.0
		var st: Array = tr.call("state", i, t + 1.0)
		var r: Dictionary = routes[int(st[0])]
		var names: Array = r["names"]
		if not names.has(edge):
			continue
		var s := d
		for nm: String in names:
			if nm == edge:
				break
			s += float((((tr.get("data") as Object).get("head") as Dictionary)["sky"] as Dictionary)[nm]["len"])
		var u := 0.0
		while u < 900.0:
			if (tr.get_script() as GDScript).call("dist_at", r, u).x >= s:
				tr.set("freeze_t", t + u)
				return true
			u += 0.2
	return false


static func ride_views() -> Array:
	# [名, 边, 米, 镜头相对车头转多少, pitch, zoom]
	return [["ride_sea", "e2i", 560.0, 0.5, 0.0, 8.0], ["ride_cross", "e2i", 2040.0, 0.3, 0.0, 8.0], ["ride_cliff", "w2x", 300.0, -0.6, 0.0, 8.0], ["ride_climb", "w2n", 700.0, 0.7, -0.08, 9.0],
		["ride_city", "n2c", 1250.0, 0.4, -0.12, 9.0], ["ride_core", "n2c", 1800.0, 0.2, -0.02, 9.0], ["ride_tower", "c2e", 700.0, 0.4, -0.08, 9.0], ["ride_isle", "isle", 700.0, -0.5, -0.05, 9.0]]


static func run(lv: Node, m: Node, place: Callable) -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--cl-acne"):
		_quiet(m)
		await (load("res://_tasks/city_life/acne.gd") as GDScript).call("run", lv, m, place)
	elif args.has("--cl-ride"):
		_quiet(m)
		await (load("res://_tasks/city_life/ride_boot.gd") as GDScript).call("run", lv, m, place)
	elif args.has("--cl-test"):
		await (load("res://_tasks/city_life/cl_boot.gd") as GDScript).call("run", lv, m)
	elif args.has("--co-test"):
		await _test(lv, m)
	elif args.has("--co-perf"):
		await _perf(lv, m, place)
	elif args.has("--co-ride"):
		await _ride(lv, m)
	else:
		await _shots(lv, m, place)


static func _shots(lv: Node, m: Node, place: Callable) -> void:
	_quiet(m)
	var only := _arg("--only")
	var tag := _arg("--tag")
	var view: Object = lv.get("coast_view")
	var tr: Object = view.get("train")
	freeze(tr, 0, "e2i", 700.0)
	for v: Array in views():
		if only != "" and not _match(str(v[0]), only):
			continue
		match str(v[0]):
			"cross", "street", "seaside", "beach", "shore_air": freeze(tr, 0, "e2i", 2070.0)
			"isle", "isle_air": freeze(tr, 0, "isle", 900.0)
			"cliff": freeze(tr, 0, "w2x", 560.0)
			"sumst", "summit": freeze(tr, 0, "n", 90.0)
			"hair_air": freeze(tr, 0, "n2e", 1750.0)
			"core", "jr": freeze(tr, 0, "c", 90.0)
			"seast", "seast_air", "prom", "pier": freeze(tr, 0, "e2i", 790.0)
		_put(lv, m, place, v)
		await _secs(m, 1.2)
		if str(v[0]).begins_with("ac_"):
			await _act_cam(lv, m, int(str(v[0]).right(1)), float(v[6]))
		if str(v[0]).begins_with("line"):
			_lineup(lv, m, int(str(v[0]).trim_prefix("line")))
			await _secs(m, 0.3)
		if OS.get_cmdline_user_args().has("--acne"):
			var sn: DirectionalLight3D = lv.get("sun")
			var c9 := m.get_viewport().get_camera_3d()
			print("[acne] ", v[0], " bias ", sn.shadow_bias, " / ", sn.shadow_normal_bias, " dist ", sn.directional_shadow_max_distance, " mode ", sn.directional_shadow_mode, " splits ", sn.directional_shadow_split_1, " ", sn.directional_shadow_split_2, " pan ", sn.directional_shadow_pancake_size, " dir ", sn.global_basis.z, " cam ", c9.near, " ", c9.far, " ", c9.fov, " ", c9.global_position, " op ", sn.shadow_opacity, " blur ", sn.shadow_blur)
		await m.call("_shot", "co%s_%s" % [tag, str(v[0]).trim_prefix("@")])
	for v: Array in ride_views():
		if only != "" and not _match(str(v[0]), only):
			continue
		if not freeze(tr, 0, str(v[1]), float(v[2])):
			print("[co-shot] 没有这一段：", v)
			continue
		tr.call("_place_all", true)
		_board(lv, m, tr, 0, 3)
		var xf: Transform3D = ((tr.get("trains") as Array)[0]["xf"] as Array)[3]
		var f := xf.basis.z
		(m.get("cam") as Object).call("snap", atan2(-f.x, -f.z) + float(v[3]), float(v[4]), float(v[5]))
		await _secs(m, 1.2)
		await m.call("_shot", "co%s_%s" % [tag, v[0]])


## CL-01 找最近的一拨在做 kind 的人，绕到他们正面拍
static func _act_cam(lv: Node, m: Node, kind: int, far: float) -> void:
	var fk: Object = (lv.get("life") as Object).get("folk")
	var pl: Node3D = m.get("player")
	var best: Object = null
	for go in 40:
		for a: Object in fk.get("acts"):
			var d := (a.get("pos") as Vector3).distance_to(pl.global_position)
			if int(a.get("kind")) == kind and d < 52.0 and (a.get("who") as Array).size() > (1 if kind < 3 else 0) and (best == null or d < (best.get("pos") as Vector3).distance_to(pl.global_position)):
				best = a
		if best != null:
			break
		fk.call("reseed")
		await m.get_tree().process_frame
		await m.get_tree().process_frame
	if best == null:
		print("[co-shot] 附近没有这种活动：", kind)
		return
	best.set("t", 60.0)
	var p: Vector3 = best.get("pos")
	var yaw: float = float(best.get("yaw")) + (0.0 if kind == 2 or kind >= 6 else (2.5 if kind >= 3 else 0.8))
	if kind == 8:
		yaw += 1.2
	var at := p + Vector3(sin(yaw), 0, cos(yaw)) * 3.4
	at.y = float(lv.call("floor_at", at.x, at.z, p.y + 0.6)) + 0.05
	pl.global_position = at
	pl.visible = false
	(m.get("cam") as Object).call("snap", atan2(at.x - p.x, at.z - p.z), -0.12, maxf(far - 3.0, 2.0))
	await _secs(m, 2.6)


## CL-01 行人排一排拍近景：第 part 组 8 个（脸朝镜头）
static func _lineup(lv: Node, m: Node, part: int) -> void:
	var fk: Object = (lv.get("life") as Object).get("folk")
	var ks: Array = fk.get("_k")
	var fs: Array = fk.get("folk")
	var c3 := m.get_viewport().get_camera_3d()
	var f := -c3.global_basis.z
	f.y = 0.0
	f = f.normalized()
	for i in fs.size():
		var w: Object = fs[i]
		w.set("live", false)
		if i < 8 and part * 8 + i < ks.size():
			var p := c3.global_position + f * 5.2 + c3.global_basis.x * (float(i) - 3.5) * 1.15
			p.y = float(lv.call("ground", p.x, p.z)) + 0.03
			w.set("k", ks[part * 8 + i])
			w.set("live", true)
			w.set("st", 1)
			w.set("clip", 0)
			w.set("t", 99.0)
			w.set("pos", p)
			w.set("yaw", atan2(-f.x, -f.z))
	fk.set("_seeded", true)
	(m.get("player") as Node3D).visible = false


## 站到机位上。"@名" = 沿公路的机位：[名, 路, 沿路米, 往前看多远, pitch, zoom]，站在左边车道
static func _put(lv: Node, m: Node, place: Callable, v: Array) -> void:
	if str(v[0]).begins_with("@"):
		var co: Object = lv.get("coast")
		if (co.get("_f") as Variant) == null:
			co.call("open", str((lv.get("data") as Object).get("package_dir")) + "coast.bin")
		var p: PackedVector3Array = co.call("path", "road." + str(v[1]))
		var i := clampi(int(float(v[2]) / 2.0), 1, p.size() - 2)
		var j := clampi(int((float(v[2]) + float(v[3])) / 2.0), 1, p.size() - 1)
		var t := (p[i + 1] - p[i - 1]).normalized()
		var a := p[i] + Vector3(t.z, 0, -t.x) * 2.2
		var yaw := yaw_to(Vector2(a.x, a.z), Vector2(p[j].x, p[j].z))
		place.call(lv, Vector3(a.x, 0, a.z), yaw, float(v[4]), float(v[5]), false)
		var pl: Node3D = m.get("player")
		pl.global_position = Vector3(a.x, float(lv.call("floor_at", a.x, a.z, p[i].y + 0.5)) + 0.05, a.z)
		(m.get("cam") as Object).call("snap", yaw, float(v[4]), float(v[5]))
		return
	var from := Vector2(float(v[1]), float(v[2]))
	var fly := float(v[7]) >= 0.0
	place.call(lv, Vector3(from.x, float(v[7]) if fly else 0.0, from.y), yaw_to(from, Vector2(float(v[3]), float(v[4]))), float(v[5]), float(v[6]), fly)


static func _match(nm: String, only: String) -> bool:
	for o: String in only.split(","):
		if nm.trim_prefix("@").begins_with(o):
			return true
	return false


## 把人放到第 i 列第 c 节观景车的地板上
static func _board(lv: Node, m: Node, tr: Object, i: int, c: int) -> void:
	var pl: Node3D = m.get("player")
	var xf: Transform3D = ((tr.get("trains") as Array)[i]["xf"] as Array)[c]
	pl.set("st", 0)
	pl.set("velocity", Vector3.ZERO)
	pl.global_position = xf * Vector3(0.2, 1.08, 0.5)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))


static func _ride(lv: Node, m: Node) -> void:
	var tr: Object = (lv.get("coast_view") as Object).get("train")
	var pl: Node3D = m.get("player")
	for spec: Array in [["e2i", 900.0], ["n2c", 400.0], ["c2e", 1500.0], ["isle", 500.0]]:
		if not freeze(tr, 0, str(spec[0]), float(spec[1])):
			continue
		tr.call("_place_all", true)
		_board(lv, m, tr, 0, 1)
		await _secs(m, 0.5)
		var t0: float = tr.get("freeze_t")
		var s0: float = tr.get("ride_s")
		var off := 0
		var n := 0
		var worst := 0.0
		for k in 1200:
			tr.set("freeze_t", t0 + float(k) / 60.0)
			await m.get_tree().physics_frame
			await m.get_tree().process_frame
			var xf: Transform3D = ((tr.get("trains") as Array)[0]["xf"] as Array)[1]
			var q := xf.affine_inverse() * pl.global_position
			n += 1
			worst = maxf(worst, absf(q.y - 1.02))
			if absf(q.x) > 1.4 or absf(q.z) > 6.8 or absf(q.y - 1.02) > 0.5:
				off += 1
		print("[co-ride] %s %s：20 秒载了 %.0f 米，掉下去 %d / %d 帧，脚底离地板最多 %.2f 米" % ["OK " if off == 0 else "BAD", spec[0], float(tr.get("ride_s")) - s0, off, n, worst])


# ---------- 自检 ----------

static func _chk(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
	print("[co-test] %s %s" % ["OK " if ok else "BAD", msg])


static func _test(lv: Node, m: Node) -> void:
	_fails = 0
	var co: Object = lv.get("coast")
	var w: Object = lv.get("world")
	_chk(co != null, "海岸数据在")
	var tr: Object = (lv.get("coast_view") as Object).get("train")
	tr.set_physics_process(false)
	co.set("dyn", [] as Array[PackedFloat32Array])
	co.call("open", str((lv.get("data") as Object).get("package_dir")) + "coast.bin")
	# 1. 公路：中线和两边车道都平、没有坑、头顶 4.2 米没东西
	var names: Array = (co.call("roads") as Dictionary).keys()
	names.append("loop")
	for nm: String in names:
		var p: PackedVector3Array = co.call("path", "loop" if nm == "loop" else "road." + nm)
		var hw := 3.3 if nm == "loop" else float(((co.call("roads") as Dictionary)[nm] as Dictionary)["w"]) * 0.5 - 1.0
		var worst := 0.0
		var wp := Vector3.ZERO
		var hit := 0
		var hp := Vector3.ZERO
		var bump := 0.0
		var last := {}
		for i in range(1, p.size() - 1):
			var t := (p[i + 1] - p[i - 1])
			var r := Vector3(-t.z, 0, t.x).normalized()
			for o: float in [-hw, 0.0, hw]:
				var q := p[i] + r * o
				var h: float = lv.call("floor_at", q.x, q.z, p[i].y)
				if absf(h - p[i].y) > worst:
					worst = absf(h - p[i].y)
					wp = q
				if last.has(o):
					bump = maxf(bump, absf((h - float(last[o])) - (p[i].y - p[i - 1].y)))
				last[o] = h
				for up: float in [1.0, 2.4, 4.2]:
					if bool(w.call("solid_at", q + Vector3(0, up, 0))):
						hit += 1
						hp = q
		_chk(worst < 0.45 and hit == 0 and bump < 0.3, "路 %s：%d 个断面，离设计高最多 %.2f 米（%s），起伏 %.2f，挡车的 %d（%s）" % [nm, p.size(), worst, str(wp.round()), bump, hit, str(hp.round())])
	# 2. 列车：车身扫过的范围里没有楼 / 山 / 桥
	for e: String in (co.get("head") as Dictionary)["sky"]:
		var p2: PackedVector3Array = co.call("path", "sky." + e)
		var hits := 0
		var at := Vector3.ZERO
		var names_hit := {}
		for i in range(0, p2.size() - 1):
			var t2 := (p2[i + 1] - p2[i]).normalized()
			var r2 := Vector3(-t2.z, 0, t2.x).normalized()
			for o: float in [-1.36, 0.0, 1.36]:
				for up: float in [0.7, 2.2, 4.4]:
					if bool(w.call("solid_at", p2[i] + r2 * o + Vector3(0, up, 0))):
						hits += 1
						at = p2[i]
						names_hit[(p2[i] + r2 * o + Vector3(0, up, 0)).round()] = [o, up, bool(co.call("solid_box_at", p2[i] + r2 * o + Vector3(0, up, 0))), snappedf(float(lv.call("ground", p2[i].x + r2.x * o, p2[i].z + r2.z * o)), 0.1)]
		_chk(hits == 0, "列车 %s：%d 点，撞到 %d（%s）%s" % [e, p2.size(), hits, str(at.round()), str(names_hit).left(300)])
	# 3. 时刻表：三列车一天里不会碰上；位置连续
	var near := 1.0e9
	var when := 0.0
	var jump := 0.0
	var prev: Array = [null, null, null]
	var t3 := 9.0e7
	while t3 < 9.0e7 + 86400.0:
		var ps: Array[Vector3] = []
		for i in 3:
			ps.append((tr.call("_pose", i, t3, 2) as Transform3D).origin)
			if prev[i] != null:
				jump = maxf(jump, (prev[i] as Vector3).distance_to(ps[i]))
			prev[i] = ps[i]
		for a in 3:
			for b in range(a + 1, 3):
				var dd := ps[a].distance_to(ps[b])
				if dd < near:
					near = dd
					when = t3
		t3 += 2.0
	_chk(near > 75.0, "三列车一天内最近 %.0f 米（t %.0f）" % [near, when])
	_chk(jump < 90.0, "车的位置连续（2 秒最多走 %.0f 米）" % jump)
	for r3: Dictionary in tr.get("routes"):
		print("[co-test] 路线 %s：%.1f 公里，巡航 %.0f 公里/时，停 %d 站" % [str(r3["names"]), float(r3["len"]) / 1000.0, float(r3["v"]) * 3.6, (r3["stops"] as Array).size()])
	# 4. 可达：从路口出发按 4 米格走（一步最多高差 1.15 米 / 子步），看得到的地方都走得到
	var n := 1010
	var seen := PackedByteArray()
	seen.resize(n * n)
	var ys := PackedFloat32Array()
	ys.resize(n * n)
	var q4 := PackedInt32Array()
	var sp := Vector2(22, 26)
	var s0 := int((sp.y + 2020.0) / 4.0) * n + int((sp.x + 2020.0) / 4.0)
	q4.append(s0)
	seen[s0] = 1
	ys[s0] = lv.call("floor_at", 22.0, 26.0)
	var hd := 0
	var d4 := [1, -1, n, -n]
	while hd < q4.size():
		var c := q4[hd]
		hd += 1
		var cx := float(c % n) * 4.0 - 2020.0
		var cz := float(c / n) * 4.0 - 2020.0
		for k in 4:
			var c2: int = c + int(d4[k])
			if c2 < 0 or c2 >= n * n or seen[c2] == 1 or (k < 2 and c2 / n != c / n):
				continue
			var y := ys[c]
			var okk := true
			var tx := float(c2 % n) * 4.0 - 2020.0
			var tz := float(c2 / n) * 4.0 - 2020.0
			for u in range(1, 5):
				var h2: float = lv.call("floor_at", lerpf(cx, tx, u * 0.25), lerpf(cz, tz, u * 0.25), y)
				if h2 - y > 1.15 or y - h2 > 6.0:
					okk = false
					break
				y = h2
			if okk:
				seen[c2] = 1
				ys[c2] = y
				q4.append(c2)
	var reach := func(x: float, z: float) -> bool:
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var i2 := int((z + 2020.0) / 4.0) + dz
				var i1 := int((x + 2020.0) / 4.0) + dx
				if i1 >= 0 and i2 >= 0 and i1 < n and i2 < n and seen[i2 * n + i1] == 1:
					return true
		return false
	var road_n := 0
	var road_ok := 0
	var data: Object = lv.get("data")
	var miss := {}
	for z5 in range(-940, 941, 12):
		for x5 in range(-940, 941, 12):
			if float(data.call("road_cov", float(x5), float(z5))) > 0.9 and int(data.call("bid_at", float(x5), float(z5))) == 0:
				road_n += 1
				if bool(reach.call(float(x5), float(z5))):
					road_ok += 1
				else:
					miss[Vector2i(x5 / 100 * 100, z5 / 100 * 100)] = int(miss.get(Vector2i(x5 / 100 * 100, z5 / 100 * 100), 0)) + 1
	_chk(float(road_ok) / maxf(float(road_n), 1.0) > 0.985, "城里的路面走得到 %d / %d 处 %s" % [road_ok, road_n, str(miss).left(400)])
	for nm2: String in (co.call("roads") as Dictionary):
		var p6: PackedVector3Array = co.call("path", "road." + nm2)
		var bad := 0
		for v: Vector3 in p6:
			if not bool(reach.call(v.x, v.z)):
				bad += 1
		_chk(bad == 0, "路 %s 全程走得到（%d / %d 处不通）" % [nm2, bad, p6.size()])
	for spot: Array in [["海上駅", 1285.0, 0.0], ["浜町駅", 52.0, 1083.0], ["崖下駅", -1427.0, 560.0], ["星見峠駅", -1262.0, -1423.0], ["渋谷駅", 66.0, -140.0], ["码头尽头", 1225.0, 420.0], ["灯塔脚下", -514.0, 1620.0], ["沙滩", 120.0, 1160.0], ["观景台", -1225.0, -1372.0], ["摩天轮", 1030.0, -322.0]]:
		_chk(bool(reach.call(float(spot[1]), float(spot[2]))), "%s 走得到" % spot[0])
	# 5. 最远的海面走不出去
	var pl: Node3D = m.get("player")
	pl.global_position = Vector3(2300.0, 3.0, 100.0)
	lv.set("_last", pl.global_position)
	lv.call("_constrain", 0.016)
	_chk(pl.global_position.x <= float(co.get("limit")) + 0.01, "最远海面有拦截（x = %.0f）" % pl.global_position.x)
	print("[co-test] %s（%d 项失败）" % ["PASS" if _fails == 0 else "FAIL", _fails])


static func _count(m: Node) -> Vector2i:
	for _i in 4:
		await m.get_tree().process_frame
	return Vector2i(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))


static func _perf(lv: Node, m: Node, place: Callable) -> void:
	_quiet(m)
	var rid := lv.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for v: Array in views():
		if not ["cross", "town", "seaside", "shore_air", "@cliff", "@hairpin", "hair_air", "summit", "core", "air_se", "pier"].has(str(v[0])):
			continue
		_put(lv, m, place, v)
		await _secs(m, 1.5)
		if OS.get_cmdline_user_args().has("--co-who") or OS.get_cmdline_user_args().has("--co-who=life"):      # 这一眼里谁在吃三角：一类一类关掉量差值
			var groups := {}
			for ch: Node in (lv.get("coast_view") as Node).get_children():
				groups.get_or_add(str(ch.name).rstrip("0123456789_-@").left(12), []).append(ch)
			for ch: Node in (lv.get("world") as Node).get_children() + lv.get_children():
				if ch is Node3D and ch != lv.get("coast_view") and (ch as Node3D).visible:
					groups.get_or_add("城 " + str(ch.name).rstrip("0123456789_-@").left(14), []).append(ch)
			var lf: Node = lv.get("life")
			if lf != null and OS.get_cmdline_user_args().has("--co-who=life"):
				groups.clear()
				for part: String in ["props", "cars", "folk"]:
					if lf.get(part) != null:
						for ch: Node in (lf.get(part) as Node).get_children():
							if ch is MultiMeshInstance3D and (ch as Node3D).visible:
								groups.get_or_add(("人 " if part == "folk" else "") + (str(ch.name).right(1) if part == "folk" else str(ch.name)), []).append(ch)
						(lf.get(part) as Node).set_process(false)
			var base := await _count(m)
			var rows: Array = []
			for g: String in groups:
				for q: Node in groups[g]:
					if q is Node3D: (q as Node3D).visible = false
				var now := await _count(m)
				for q: Node in groups[g]:
					if q is Node3D: (q as Node3D).visible = true
				rows.append([base.y - now.y, base.x - now.x, g])
			rows.sort()
			rows.reverse()
			print("[co-perf] %s 共 %s：" % [v[0], base], rows.slice(0, 16))
			if lf != null:
				for part2: String in ["props", "cars", "folk"]:
					if lf.get(part2) != null:
						(lf.get(part2) as Node).set_process(true)
			continue
		var gs: Array[float] = []
		var fs: Array[float] = []
		for _i in 150:
			await m.get_tree().process_frame
			gs.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			fs.append(m.get_process_delta_time() * 1000.0)
		gs.sort()
		fs.sort()
		print("[co-perf]%s %-10s 帧中位 %.2f ms（p95 %.2f）GPU 中位 %.2f  绘制调用 %d 图元 %d" % [_arg("--tag"), v[0], fs[75], fs[142], gs[75],
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))])
