extends RefCounted
## MC-01 樱丘街区 · 漫游 / 碰撞 / 投放自检（mc_boot.gd 的 `--mc-test` 调）：
##   1 路线：街道、人行道、台阶、神社参道、便利店门口到柜台，按人的身位（半径 0.35、高 1.7）一步步走，碰到实心或一步抬 0.6 米以上都报；
##   2 街区里的刷怪点 / 搜点 / 传送阵不在实心盒里；3 真人走一段：按住前进从坡顶走到坡底；4 进店顶棚高度对、没有卡住。

static var _bad := 0


static func _ck(ok: bool, s: String) -> void:
	print("[mc-test] %s %s" % ["OK  " if ok else "FAIL", s])
	if not ok:
		_bad += 1


static func _body_hit(w: Object, x: float, y: float, z: float) -> bool:
	for a in 8:
		var o := Vector2.from_angle(float(a) * TAU / 8.0) * 0.35
		for h: float in [0.75, 1.2, 1.6]:
			if bool(w.call("solid_box_at", Vector3(x + o.x, y + h, z + o.y))):
				return true
	return false


static func _walk(w: Object, pts: Array) -> Array:
	var y := float(w.call("floor_at", float(pts[0][0]), float(pts[0][1]), float(w.call("height", float(pts[0][0]), float(pts[0][1]))) + 0.5))
	var hits: Array = []
	var steps := 0
	for i in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
		var n := maxi(1, ceili(a.distance_to(b) / 0.25))
		for k in n:
			var p := a.lerp(b, float(k + 1) / float(n))
			var ny := float(w.call("floor_at", p.x, p.y, y))
			if ny - y > 0.6 or _body_hit(w, p.x, ny, p.y):      # 正中有树 / 街边小件：左右让一让能过就算通
				var side := (b - a).normalized().orthogonal()
				for o: float in [0.6, -0.6, 1.1, -1.1, 1.6, -1.6, 2.0, -2.0]:
					var q := p + side * o
					var qy := float(w.call("floor_at", q.x, q.y, y))
					if qy - y <= 0.6 and absf(qy - y) < 1.0 and not _body_hit(w, q.x, qy, q.y):
						p = q
						ny = qy
						break
			steps += 1
			if ny - y > 0.6 or _body_hit(w, p.x, ny, p.y):
				if hits.is_empty() or Vector2(hits[-1][0], hits[-1][1]).distance_to(p) > 1.5:
					hits.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(ny - y, 0.01)])
			y = ny
	return [steps, hits]


static func run(lv: Node, m: Node) -> void:
	_bad = 0
	var w: Object = lv.get("world")
	var mc: Object = lv.get("machi")
	_ck(mc != null and lv.get("machi_view") != null, "街区建好了")
	var f := FileAccess.open("res://_tasks/city_machi/routes.json", FileAccess.READ)
	var rt: Dictionary = JSON.parse_string(f.get_as_text())
	(load("res://_tasks/city_machi/mc_pts.gd") as GDScript).call("run", lv)
	(load("res://_tasks/city_machi/mc_pts.gd") as GDScript).call("cars", lv)
	for mk: Array in (mc.get("head") as Dictionary)["marks"]:
		if str(mk[0]) == "konbini":
			var t := Transform3D(Basis(Vector3.UP, float(mk[4])), Vector3(float(mk[1]), float(mk[2]), float(mk[3])))
			var q: Array = []
			for l: Vector3 in [Vector3(3.6, 0, 2.0), Vector3(3.6, 0, -3.0)]:
				var g := t * l
				q.append([g.x, g.z])
			print("[mc-test] 便利店位置 ", t.origin, " 朝向 ", mk[4])
			rt["konbini"] = q
	for k: String in rt:
		var r := _walk(w, rt[k])
		_ck((r[1] as Array).is_empty(), "%s：%d 步，挡住 / 太高的地方 %s" % [k, r[0], str((r[1] as Array).slice(0, 8))])
	# ---------- 投放点
	var mgr: Object = lv.get("raid")
	if mgr == null:
		print("[mc-test] 没开搜打撤，投放点不查")
	else:
		var geo: Object = mgr.get("geo")
		for kd: String in ["camp_points", "search_points", "gates"]:
			var n := 0
			var bad: Array = []
			for c: Variant in geo.call(kd):
				var p: Vector3 = c["pos"] if c is Dictionary else c
				if not bool(mc.call("owns", p.x, p.z)):
					continue
				n += 1
				var fy := float(w.call("floor_at", p.x, p.z, p.y + 0.5))
				if _body_hit(w, p.x, fy, p.z) or absf(fy - p.y) > 0.6:
					bad.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1), snappedf(fy - p.y, 0.01)])
			_ck(bad.is_empty(), "%s：街区里 %d 个，落在实心里 / 悬空的 %s" % [kd, n, str(bad)])
	# ---------- 真人走一段：坡上一头到另一头
	var pl: Node3D = m.get("player")
	var cam: Node = m.get("cam")
	var way: Array = rt["main_side_w"]
	var i0 := 4
	pl.global_position = Vector3(float(way[i0][0]), float(w.call("height", float(way[i0][0]), float(way[i0][1]))) + 0.1, float(way[i0][1]))
	var goal := i0
	var t0 := Time.get_ticks_msec()
	var stuck := 0.0
	var low := 0.0
	Input.action_press("move_forward")
	while goal < way.size() - 4 and Time.get_ticks_msec() - t0 < 90000 and stuck < 4.0:
		var g := Vector2(float(way[goal][0]), float(way[goal][1]))
		var p2 := Vector2(pl.global_position.x, pl.global_position.z)
		if p2.distance_to(g) < 1.5:
			goal += 1
			stuck = 0.0
			continue
		var yaw := atan2(-(g.x - p2.x), -(g.y - p2.y))
		cam.set("yaw", yaw)
		await m.get_tree().process_frame
		stuck += m.get_process_delta_time()
		low = minf(low, pl.global_position.y - float(w.call("height", pl.global_position.x, pl.global_position.z)))
	Input.action_release("move_forward")
	_ck(goal >= way.size() - 4, "真人从坡顶人行道走到底：到第 %d / %d 个点，停在 %s，最深陷进地面 %.2f 米" % [goal, way.size(), str(pl.global_position), low])
	_ck(low > -0.25, "没有陷进地里")
	print("[mc-test] %s（%d 处不对）" % ["PASS" if _bad == 0 else "FAIL", _bad])
