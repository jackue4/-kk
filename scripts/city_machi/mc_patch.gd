extends RefCounted
## 涩谷·樱丘街区（MC-01）· 数据补丁：数据包载入、外圈分区补丁之后，世界搭建之前，在内存里改 CityData。
## 要改成什么样全部离线烘在 machi.bin 里（地形高、地类、要清的楼号、地界），这里只贴回去：确定性、各端一样。
## 碰撞的实心盒不进楼表，走 city_world 的查询并进来（mc_data.solid_h 等）。故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")


## 地界外的匝道脚下也要清树
static func _near(c: Array, x: float, z: float) -> bool:
	for q: Array in c:
		if absf(float(q[0]) - x) < float(q[2]) and absf(float(q[1]) - z) < float(q[2]):
			return true
	return false


static func apply(d: Object, mc: McData, tree: SceneTree = null) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var r: Array = mc.head["rect"]
	var rx := int(r[0])
	var rz := int(r[1])
	var rw := int(r[2])
	var rh := int(r[3])
	var half: int = d.get("half")
	var n: int = d.get("n")
	var own := mc.block("own")
	mc.own = own
	mc.rect = Rect2i(rx, rz, rw, rh)
	var rep := {"removed": 0, "tris": 0, "props": 0}
	# 1. 清楼：楼号像素归零 + 楼体网格按 UV2.x 丢三角形
	var kill := {}
	for k in mc.head["kill"]:
		kill[int(k)] = true
	var bid: PackedByteArray = d.get("bid")
	var box: PackedInt32Array = PackedInt32Array(d.get("b_box"))
	d.set("bid", PackedByteArray())
	for b: int in kill:
		for pz in range(box[b * 4 + 1], box[b * 4 + 3] + 1):
			for px in range(box[b * 4], box[b * 4 + 2] + 1):
				var i := (pz * n + px) * 2
				if bid.decode_u16(i) == b:
					bid.encode_u16(i, 0)
		rep["removed"] += 1
	d.set("bid", bid)
	if tree != null:
		await tree.process_frame
	for t: Dictionary in d.get("tiles"):
		var pos: PackedVector3Array = t["pos"]
		if pos.is_empty() or bool(t["core"]) or not Rect2(rx, rz, rw, rh).grow(300.0).has_point(Vector2(pos[0].x, pos[0].z)):
			continue
		var uv: PackedVector2Array = t["uv2"]
		var nrm: PackedVector3Array = t["nrm"]
		var np := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		for i in range(0, pos.size(), 3):
			if kill.has(int(uv[i].x + 0.5)):
				rep["tris"] += 1
				continue
			for k in 3:
				np.append(pos[i + k])
				nn.append(nrm[i + k])
				nu.append(uv[i + k])
		if np.size() != pos.size():
			t["pos"] = np
			t["nrm"] = nn
			t["uv2"] = nu
	if tree != null:
		await tree.process_frame
	# 2. 地形高、地类
	var tr := mc.block("terr")
	var gr := mc.block("ground")
	var terr: PackedByteArray = d.get("terr")
	var ground: PackedByteArray = d.get("ground")
	var rgba: bool = int(d.get("ground_stride")) == 4
	d.set("terr", PackedByteArray())
	d.set("ground", PackedByteArray())
	for j in rh:
		var o := ((rz + half + j) * n + rx + half)
		for i in rw:
			var s := j * rw + i
			if own[s] == 0:
				continue
			terr.encode_u16((o + i) * 2, tr.decode_u16(s * 2))
			if rgba:
				ground.encode_u32((o + i) * 4, gr.decode_u32(s * 4))
		if tree != null and j % 120 == 119:
			d.set("terr", terr)
			d.set("ground", ground)
			await tree.process_frame
			d.set("terr", PackedByteArray())
			d.set("ground", PackedByteArray())
	d.set("terr", terr)
	d.set("ground", ground)
	# 3. 摆点表：地界里原来的路灯、行道树、信号灯、绿篱、停着的车、广告牌、屋顶件都去掉
	var clear: Array = mc.head.get("clear", [])
	var pr: Variant = (d.get("meta") as Dictionary).get("props")
	if pr is Dictionary:
		# 首都高（类型 1）整条换成 machi.bin 里的新桥
		var el: Array = []
		for row: Array in (pr as Dictionary).get("elevated", []):
			if int(row[6]) != 1:
				el.append(row)
		pr["elevated"] = el
		for k: String in ["lamps", "trees", "poles", "signals", "hedges", "dashes", "car_dashes", "boards", "roof"]:
			if not (pr as Dictionary).has(k):
				continue
			var by_id := k == "boards" or k == "roof"
			var keep: Array = []
			for row: Array in pr[k]:
				if by_id:
					if not kill.has(int(row[0])):
						keep.append(row)
				elif not mc.owns(float(row[0]), float(row[2])) and not _near(clear, float(row[0]), float(row[2])):
					keep.append(row)
			rep["props"] += (pr[k] as Array).size() - keep.size()
			pr[k] = keep
	print("[city-machi] 补丁：清楼 %d 栋（%d 个三角形）、摆点 %d 处、%.0f ms" % [int(rep["removed"]), int(rep["tris"]), int(rep["props"]), float(Time.get_ticks_usec() - t0) / 1000.0])
	return rep
