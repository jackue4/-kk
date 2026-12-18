extends RefCounted
## 列出「楼顶以外、脚下不是地面」的投放点（和 city_raid_test 同口径），看是不是压在街区 / 新高架上。mc_test.gd 末尾调。

static func run(lv: Node) -> void:
	var mgr: Object = lv.get("raid")
	if mgr == null:
		return
	var geo: Object = mgr.get("geo")
	for kd: String in ["camp_points", "search_points", "gates"]:
		for c: Variant in geo.call(kd):
			var p: Vector3 = c["pos"] if c is Dictionary else c
			if c is Dictionary and bool((c as Dictionary).get("roof", false)):
				continue
			var top := float(lv.call("floor_at", p.x, p.z))
			var g := float(lv.call("ground", p.x, p.z))
			if top - g > 0.6 and int(geo.call("tier_of", p)) < int(geo.call("city_zones")):
				print("[mc-pts] %s %s 顶 %.1f 地 %.1f machi=%s %s" % [kd, str(p.snappedf(0.1)), top, g, str((lv.get("machi") as Object).call("solid_h", p.x, p.z, 1.0e9)) if lv.get("machi") != null else "-", str(c["id"]) if c is Dictionary and (c as Dictionary).has("id") else ""])


## 停着的车压在车道上的位置（cl_boot 的第 2 条只报数量）
static func cars(lv: Node) -> void:
	var life: Object = lv.get("life")
	var pr: Object = life.get("props")
	var cs: Object = life.get("cars")
	var pp: PackedVector3Array = cs.get("P")
	for k: Object in pr.get("kinds"):
		if not str(k.get("nm")).begins_with("c_"):
			continue
		var buf: PackedFloat32Array = k.get("buf")
		for i in buf.size() / 20:
			var v := Vector2(buf[i * 20 + 3], buf[i * 20 + 11])
			for q: Vector3 in pp:
				if Vector2(q.x, q.z).distance_to(v) < 1.6:
					print("[mc-pts] 车 ", k.get("nm"), " ", v, " 车道 ", q)
					break
