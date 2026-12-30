extends SceneTree
## 把涩谷联机房的补丁结果和外圈分区网格烘成 room_city.bin / room_mesh.bin 的原料。只由 bs4s_room_bake.py 调用（它负责压缩、落盘、核对）。
## Godot --headless --path 游戏源码 -s res://_tasks/perf/bs4s_room_bake.gd -- --web-tier --touch --pf182-mid --bs-entry=old --bake=<空目录绝对路径>
## 参照物全部来自原来那条路（EffectiveCity.apply、DkSrcCity.prepare_room、各分区 build），这里只记差别，写完当场按运行时的做法贴一遍核对。

const Packs := preload("res://scripts/content/content.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const Effective := preload("res://scripts/city/city_effective.gd")
const Baked := preload("res://scripts/city/city_baked.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
const DkSrc := preload("res://scripts/destruct_kit/dk_src_city.gd")
const HALF_M := 576
const CELL := 16


class Cover extends Node:
	var _fade := ColorRect.new()
	func set_loading(_s: String) -> void:
		pass


class Stage extends Node3D:
	var level_ui := Cover.new()


var _dir := ""
var _bad := 0
var _snap := {}
var _city_head := {}
var _city_blocks := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_bad += 1
		printerr("BAKE FAIL ", why)


func _save(nm: String, head: Dictionary, blocks: Dictionary) -> void:
	# 块先不压，交给 Python 用高压缩档
	var table := {}
	var body := PackedByteArray()
	for k: String in blocks:
		table[k] = [body.size(), (blocks[k] as PackedByteArray).size()]
		body.append_array(blocks[k])
	head["blocks"] = table
	head["version"] = Baked.VERSION
	var f := FileAccess.open(_dir + "/" + nm + ".head", FileAccess.WRITE)
	f.store_buffer(var_to_bytes(head))
	f = FileAccess.open(_dir + "/" + nm + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(table))
	f = FileAccess.open(_dir + "/" + nm + ".body", FileAccess.WRITE)
	f.store_buffer(body)


## 变了的像素圈成矩形：先按 CELL 找变了的格，再横向、纵向并
static func _rects(a: PackedByteArray, b: PackedByteArray, w: int, unit: int) -> PackedInt32Array:
	var n := w / CELL
	var hit := PackedByteArray()
	hit.resize(n * n)
	for j in w:
		var r := j * w * unit
		if a.slice(r, r + w * unit) == b.slice(r, r + w * unit):
			continue
		for i in n:
			if hit[(j / CELL) * n + i] == 0 and a.slice(r + i * CELL * unit, r + (i + 1) * CELL * unit) != b.slice(r + i * CELL * unit, r + (i + 1) * CELL * unit):
				hit[(j / CELL) * n + i] = 1
	var out := PackedInt32Array()
	for j in n:
		var i := 0
		while i < n:
			if hit[j * n + i] == 0:
				i += 1
				continue
			var i1 := i
			while i1 < n and hit[j * n + i1] == 1:
				i1 += 1
			var j1 := j + 1
			while j1 < n and hit.slice(j1 * n + i, j1 * n + i1).count(1) == i1 - i:
				j1 += 1
			for q in range(j, j1):
				for p in range(i, i1):
					hit[q * n + p] = 0
			out.append_array([i * CELL, j * CELL, (i1 - i) * CELL, (j1 - j) * CELL])
			i = i1
	return out


static func _cut(px: PackedByteArray, w: int, unit: int, rects: PackedInt32Array) -> PackedByteArray:
	var out := PackedByteArray()
	for i in range(0, rects.size(), 4):
		for j in rects[i + 3]:
			var o := ((rects[i + 1] + j) * w + rects[i]) * unit
			out.append_array(px.slice(o, o + rects[i + 2] * unit))
	return out


## 新序列是旧序列删掉几段：返回保留段 [起, 止, …]（旧序列下标）；same(i, j) = 旧第 i 项等于新第 j 项
static func _kept(old_n: int, new_n: int, same: Callable, unit := 1) -> PackedInt32Array:
	var out := PackedInt32Array()
	var i := 0
	var j := 0
	while i < old_n and j < new_n:
		if not same.call(i, j):
			i += 1
			continue
		var a := i
		while i < old_n and j < new_n and same.call(i, j):
			i += 1
			j += 1
		out.append_array([a * unit, i * unit])
	return out if j == new_n else PackedInt32Array([-1])


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bake="):
			_dir = a.trim_prefix("--bake=")
	if _dir.is_empty() or Baked.on():
		printerr("BAKE 要给 --bake=<目录>，并带 --bs-entry=old")
		quit(1)
		return
	var content := root.get_node("Content")
	if not bool(content.call("ensure", Packs.CITY_ROOM)):
		await content.call("wait_ready", Packs.CITY_ROOM)
	await _city()
	if _bad == 0:
		await _mesh()
	if _bad == 0:
		_save("room_city", _city_head, _city_blocks)
	print("BAKE ", "完成" if _bad == 0 else "失败 %d" % _bad)
	quit(0 if _bad == 0 else 1)


# ---------- 城 ----------

func _city() -> void:
	var d0 := CityData.new()
	var d1 := CityData.new()
	await d0.load_all(null, self)
	await d1.load_all(null, self)
	var stamp := Baked.stamp(d0)
	var layers := await Effective.apply(d1, null)
	_check(not layers.is_empty(), "EffectiveCity 没跑通")
	var host := Node.new()
	root.add_child(host)
	var grid: PackedByteArray = await DkSrc.prepare_room(d1, HALF_M, host)
	host.free()
	var n := d1.n
	var x0 := d1.half - HALF_M
	var w := HALF_M * 2
	var raw := PackedByteArray()
	for j in w:
		var o := ((j + x0) * n + x0) * 2
		raw.append_array(d1.bid.slice(o, o + w * 2))
	var rects := {"terr": _rects(d0.terr, d1.terr, n, 2), "bid": _rects(d0.bid, d1.bid, n, 2), "ground": _rects(d0.ground, d1.ground, n, 4), "grid": _rects(raw, grid, w, 2)}
	var blocks := {"terr": _cut(d1.terr, n, 2, rects["terr"]), "bid": _cut(d1.bid, n, 2, rects["bid"]), "ground": _cut(d1.ground, n, 4, rects["ground"]), "grid": _cut(grid, w, 2, rects["grid"])}
	var c0 := d0.count
	_check(d1.b_base.slice(0, c0) == d0.b_base and d1.b_top.slice(0, c0) == d0.b_top and d1.b_floor.slice(0, c0) == d0.b_floor and d1.b_style.slice(0, c0) == d0.b_style
			and d1.b_col.slice(0, c0) == d0.b_col and d1.b_core.slice(0, c0) == d0.b_core and d1.b_seed.slice(0, c0) == d0.b_seed
			and d1.b_box.slice(0, c0 * 4) == d0.b_box and d1.b_area.slice(0, c0) == d0.b_area, "原有楼表被改过，只能接在后面")
	var rows := {"b_base": d1.b_base.slice(c0), "b_top": d1.b_top.slice(c0), "b_floor": d1.b_floor.slice(c0), "b_style": d1.b_style.slice(c0), "b_col": d1.b_col.slice(c0),
		"b_core": d1.b_core.slice(c0), "b_seed": d1.b_seed.slice(c0), "b_box": d1.b_box.slice(c0 * 4), "b_area": d1.b_area.slice(c0)}
	var tiles := []
	for i in d0.tiles.size():
		var a: Dictionary = d0.tiles[i]
		var b: Dictionary = d1.tiles[i]
		var entry := []
		if a["pos"] != b["pos"]:
			var pa: PackedVector3Array = a["pos"]
			var pb: PackedVector3Array = b["pos"]
			var ua: PackedVector2Array = a["uv2"]
			var ub: PackedVector2Array = b["uv2"]
			var keep := _kept(pa.size() / 3, pb.size() / 3, func(p: int, q: int) -> bool:
				return pa[p * 3] == pb[q * 3] and pa[p * 3 + 1] == pb[q * 3 + 1] and pa[p * 3 + 2] == pb[q * 3 + 2] and ua[p * 3] == ub[q * 3], 3)
			_check(keep != PackedInt32Array([-1]), "楼体格 %d 不是原格删几段" % i)
			entry = [i, keep]
		if a["pieces"] != b["pieces"]:
			_check(not entry.is_empty(), "楼体格 %d 只改了 pieces" % i)
			entry.append(b["pieces"])
		if not entry.is_empty():
			tiles.append(entry)
	var props := {}
	var hero: McData = d1.get_meta("hero")
	for k: String in d0.props():
		var a: Array = d0.props()[k]
		var b: Array = (d1.props()[k] as Array).duplicate()
		if k == "boards":
			b.resize(b.size() - (hero.head.get("boards", []) as Array).size())
		if a != b:
			props[k] = _kept(a.size(), b.size(), func(p: int, q: int) -> bool: return a[p] == b[q])
			_check(props[k] != PackedInt32Array([-1]), "摆点 %s 不是原表删几行" % k)
	var report: Dictionary = (d1.meta["ce"] as Dictionary).duplicate(true)
	var probe := Baked.new()
	probe.head = {"code": {}}
	var head := {"stamp": stamp, "code": probe.code_stamp(Baked.CITY_CODE), "rects": rects, "grid_from": x0, "grid_size": w, "rows": rows, "tiles": tiles, "props": props,
		"ce": report, "trim": d1.get_meta("hero_trim")}
	_city_head = head
	_city_blocks = blocks
	# 当场贴一遍
	_check(Baked.blit(d0.terr, n, Image.FORMAT_RG8, rects["terr"], blocks["terr"]) == d1.terr, "地形")
	_check(Baked.blit(d0.bid, n, Image.FORMAT_RG8, rects["bid"], blocks["bid"]) == d1.bid, "楼号")
	_check(Baked.blit(d0.ground, n, Image.FORMAT_RGBA8, rects["ground"], blocks["ground"]) == d1.ground, "地表")
	_check(Baked.blit(raw, w, Image.FORMAT_RG8, rects["grid"], blocks["grid"]) == grid, "裁剪图")
	probe.head = head
	probe._tables(d0, hero)
	for k: String in ["b_base", "b_top", "b_floor", "b_style", "b_col", "b_core", "b_seed", "b_box", "b_area", "count"]:
		_check(d0.get(k) == d1.get(k), k)
	_check(d0.tiles == d1.tiles, "楼体网格")
	_check(d0.props() == d1.props(), "摆点")
	print("BAKE 城：矩形 地形 %d 楼号 %d 地表 %d 裁剪 %d，楼体格 %d，摆点 %s" % [rects["terr"].size() / 4, rects["bid"].size() / 4, rects["ground"].size() / 4, rects["grid"].size() / 4, tiles.size(), props.keys()])


# ---------- 网格 ----------

## 地面格现在的样子：[顶点, 索引, 远档索引表, 显隐]
func _grounds(view: Node) -> Dictionary:
	var out := {}
	for ch in (view.get("world") as Node).get_children():
		if ch is MeshInstance3D and str(ch.name).begins_with("G") and (ch as MeshInstance3D).mesh != null:
			var m := (ch as MeshInstance3D).mesh as ArrayMesh
			var arr := m.surface_get_arrays(0)
			var lods := {}
			var raw: Array = (m.get("_surfaces") as Array)[0].get("lods", [])
			for i in range(0, raw.size(), 2):
				var bytes: PackedByteArray = raw[i + 1]
				var ids := PackedInt32Array()
				var wide := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65536
				for q in range(0, bytes.size(), 4 if wide else 2):
					ids.append(bytes.decode_u32(q) if wide else bytes.decode_u16(q))
				lods[float(raw[i])] = ids
			out[str(ch.name)] = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_INDEX], lods, (ch as Node3D).visible, m]
	return out


static func _tris(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	return _kept(a.size() / 3, b.size() / 3, func(p: int, q: int) -> bool:
		return a[p * 3] == b[q * 3] and a[p * 3 + 1] == b[q * 3 + 1] and a[p * 3 + 2] == b[q * 3 + 2], 3)


## 前后两次地面格的差别：{名: {n: [顶点数, 索引数], keep, low: 压低的顶点段, lod: {距离: 保留段}}}；keep 空 = 整格藏掉
func _cuts(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k: String in a:
		if not b.has(k) or (a[k][4] == b[k][4] and a[k][3] == b[k][3]):
			continue
		var pa: PackedVector3Array = a[k][0]
		var pb: PackedVector3Array = b[k][0]
		var ia: PackedInt32Array = a[k][1]
		if a[k][4] == b[k][4]:
			out[k] = {"n": [pa.size(), ia.size()], "keep": PackedInt32Array()}
			continue
		var keep := _tris(ia, b[k][1])
		_check(keep != PackedInt32Array([-1]) and pa.size() == pb.size(), "地面格 %s 不是原格删几个三角形" % k)
		var low := PackedInt32Array()
		var i := 0
		while i < pa.size():
			if pa[i] == pb[i]:
				i += 1
				continue
			var s := i
			while i < pa.size() and pa[i] != pb[i]:
				i += 1
			low.append_array([s, i])
		var lod := {}
		var joints: Dictionary = (a[k][4] as Mesh).get_meta(&"street_joint") if (a[k][4] as Mesh).has_meta(&"street_joint") else {}
		for q: float in b[k][2]:
			var from: Variant = null
			for j: float in joints:
				if is_equal_approx(j, q):
					from = j
			_check(from != null, "地面格 %s 的远档没有来源" % k)
			if from != null:
				lod[from] = _tris(joints[from], b[k][2][q])
		out[k] = {"n": [pa.size(), ia.size()], "keep": keep, "low": low, "lod": lod}
	return out


## 建好的房间用到的贴图（包内相对路径 + 类型 + 百万像素），小的在前，运行时照着先读
func _art(view: Node) -> Array:
	var walk: Array = [view]
	var mats: Array = []
	while not walk.is_empty():
		var n: Node = walk.pop_back()
		walk.append_array(n.get_children())
		if n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			mats.append_array([g.material_override, g.material_overlay])
			var m: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
			if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
				m = (g as MultiMeshInstance3D).multimesh.mesh
			for i in (m.get_surface_count() if m != null else 0):
				mats.append(m.surface_get_material(i))
	var out := {}
	var seen := {}
	while not mats.is_empty():
		var m: Material = mats.pop_back()
		if m == null or seen.has(m):
			continue
		seen[m] = true
		mats.append(m.next_pass)
		if not m is ShaderMaterial or (m as ShaderMaterial).shader == null:
			continue
		for u: Dictionary in (m as ShaderMaterial).shader.get_shader_uniform_list():
			var t: Variant = (m as ShaderMaterial).get_shader_parameter(u["name"])
			if t is Texture and (t as Texture).resource_path.begins_with("res://content/map_shibuya/"):
				var layers := (t as TextureLayered).get_layers() if t is TextureLayered else 1
				var area := float(t.call("get_width")) * float(t.call("get_height")) * layers / 1048576.0
				out[(t as Texture).resource_path.trim_prefix("res://content/map_shibuya/")] = ["TextureLayered" if t is TextureLayered else "Texture2D", snappedf(area, 0.001)]
	var names := out.keys()
	names.sort_custom(func(a: String, c: String) -> bool: return out[a][1] < out[c][1] or (out[a][1] == out[c][1] and a < c))
	return names.map(func(k: String) -> Array: return [k] + (out[k] as Array))


func _mesh() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	current_scene = stage
	stage.add_child(stage.level_ui)
	stage.level_ui.add_child(stage.level_ui._fade)
	stage.level_ui._fade.color = Color(0, 0, 0, 1)
	var view: Node = (load("res://scripts/net_v2/city_view.gd") as GDScript).new()
	view.set("mobile", true)
	stage.add_child(view)
	# 每个分区挂上来时拍一次地面，前后相减就是它挖掉的
	view.child_entered_tree.connect(func(n: Node) -> void:
		if n.get_script() != null and str((n.get_script() as Script).resource_path).get_file() in ["ce_build.gd", "co_build.gd", "mc_build.gd"]:
			_snap[str((n.get_script() as Script).resource_path).get_file()] = _grounds(view))
	_check(await view.call("prepare_view"), "房间没建好")
	if _bad > 0:
		return
	var cuts := {"ce": _cuts(_snap["ce_build.gd"], _snap["co_build.gd"]), "mc": _cuts(_snap["mc_build.gd"], _grounds(view))}
	var ext: Node = view.get("ext")
	var kit: Object = ext.get("kit")
	var mats: Dictionary = kit.get("_mats")
	var far: Node = ext.get("far")
	_check((kit.get("broadleaf") as Array).is_empty() and (kit.get("court_cars") as Array).is_empty(), "树位、停车位要另存")
	var sheets := {}
	var blocks := {}
	var rows := {"ce": [], "far": []}
	for own: Array in [["ce", ext], ["far", far]]:
		for ch in (own[1] as Node).get_children():
			if not ch is MeshInstance3D:
				continue
			var mi := ch as MeshInstance3D
			var nm := str(mi.name)
			_check(mi.transform == Transform3D.IDENTITY or nm == "TokyoTower", nm + " 有自己的摆放")
			var glow: Variant = mats.find_key(mi.mesh.surface_get_material(0))
			_check(glow != null or nm == "TokyoTower", nm + " 材质认不出")
			var list: Array = mi.mesh.get("_surfaces")
			_check(list.size() == 1 and not blocks.has(nm), nm + " 表面数或重名")
			var s: Dictionary = (list[0] as Dictionary).duplicate()
			s.erase("material")
			var body := PackedByteArray()
			for k: String in ["vertex_data", "attribute_data", "index_data"]:
				if s.has(k):
					body.append_array(s[k])
					s[k] = (s[k] as PackedByteArray).size()
			var lods := []
			var raw: Array = s.get("lods", [])
			for i in range(0, raw.size(), 2):
				body.append_array(raw[i + 1])
				lods.append([raw[i], (raw[i + 1] as PackedByteArray).size()])
			if not lods.is_empty():
				s["lods"] = lods
			sheets[nm] = s
			blocks[nm] = body
			if nm != "TokyoTower":
				rows[own[0]].append([nm, glow, mi.cast_shadow, mi.visibility_range_end])
	var co: Node = view.get("coast_view")
	var roofs := []
	var spots := PackedFloat32Array()
	var found: Dictionary = await co.call("_roof_spots")
	for k: Vector3i in found:
		roofs.append([k, (found[k] as PackedFloat32Array).size()])
		spots.append_array(found[k])
	blocks["co.roofs"] = spots.to_byte_array()
	blocks["co.zone"] = co.get("_zone")
	blocks["co.noise"] = (co.call("_noise") as Texture2D).get_image().get_data()
	_check(not roofs.is_empty() and (blocks["co.zone"] as PackedByteArray).size() == 1024 * 1024 * 3 and (blocks["co.noise"] as PackedByteArray).size() == 87381, "海岸现成件")
	_city_head["art"] = _art(view)
	var probe := Baked.new()
	probe.head = {"code": {}}
	var head := {"stamp": _city_head["stamp"], "roofs": roofs, "code": probe.code_stamp(Baked.MESH_CODE + Baked.CO_CODE), "kind": {"mobile": kit.get("mobile"), "bay": kit.get("bay"), "canopy": kit.get("canopy"), "festival": kit.get("festival")},
		"mesh": sheets, "rows": rows, "lamps": kit.get("lamps"), "cuts": cuts}
	_save("room_mesh", head, blocks)
	print("BAKE 网格 %d 件，挖地面 ce %d 格 mc %d 格" % [sheets.size(), cuts["ce"].size(), cuts["mc"].size()])
