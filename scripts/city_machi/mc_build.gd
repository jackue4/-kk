extends Node3D
## 涩谷·樱丘街区（MC-01）· 画面：地面和挡墙（48 米一块）、房子 / 小件 / 树（MultiMesh，按格分组）、挖掉原来的地面。
## 高度和碰撞全在 mc_data（规则层），这里怎么分档都不影响玩法。手机档：远近分档的距离收短、细节件少画、只有主日光投影。故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const McKit := preload("res://scripts/city_machi/mc_kit.gd")

var data: McData
var kit: McKit
var mobile := false
var level: Node3D
var stats := {"nodes": 0, "cut": 0}
var build_ms := 0.0
var _tree: SceneTree
var _t := 0
var _roof: Array[Node3D] = []        # 便利店的屋顶：人在店里时藏起来
var _shop: Transform3D
var _has_shop := false
var _in_shop := false
var _meshes := {}
var _tables := {}


func _step() -> void:
	if _tree != null and Time.get_ticks_usec() - _t > 12000:
		await _tree.process_frame
		_t = Time.get_ticks_usec()


func setup(lv: Node3D, sliced := false) -> void:
	level = lv
	name = "CityMachi"
	var t0 := Time.get_ticks_usec()
	_t = t0
	data = lv.get("machi")
	mobile = bool(lv.get("mobile"))
	_tree = get_tree() if sliced else null
	kit = McKit.new(mobile)
	await kit.load_all(get_tree().root.get_node_or_null("Content"), _step)
	await _cut_ground(lv.get("world"))
	await _statics()
	await _groups()
	_city_trees()
	for m: Array in data.head["marks"]:
		if str(m[0]) == "konbini":
			_shop = Transform3D(Basis(Vector3.UP, float(m[4])), Vector3(float(m[1]), float(m[2]), float(m[3]))).affine_inverse()
			_has_shop = true
	data.close()
	_meshes.clear()
	_tables.clear()
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-machi] 建好：%.0f ms，节点 %d，原地面去掉 %d 个三角形，换树 %d 处（数据 %.0f ms）" % [build_ms, int(stats["nodes"]), int(stats["cut"]), int(stats.get("city_tree", 0)), data.load_ms])


## 原地面网格：细网格（2 米）里整个落在地界内的三角形去掉；粗网格（8 米，远处才画）把地界内的顶点压低，藏到新地面下面
func _cut_ground(world: Node) -> void:
	var node := data.block("node")
	var w := data.rect.size.x + 1
	for ch in world.get_children():
		if not (ch is MeshInstance3D) or not str(ch.name).begins_with("G"):
			continue
		var mi := ch as MeshInstance3D
		if mi.mesh == null or not Rect2(mi.position.x - 64.0, mi.position.z - 64.0, 128.0, 128.0).intersects(Rect2(data.rect)):
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var ins := PackedByteArray()
		ins.resize(pos.size())
		var any := false
		for i in pos.size():
			var x := roundi(pos[i].x + mi.position.x) - data.rect.position.x
			var z := roundi(pos[i].z + mi.position.z) - data.rect.position.y
			if x >= 0 and z >= 0 and x < w and z <= data.rect.size.y and node[z * w + x] != 0:
				ins[i] = 1
				any = true
		if not any:
			continue
		var coarse := idx.size() < 10000
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			if ins[idx[i]] + ins[idx[i + 1]] + ins[idx[i + 2]] == 3:
				stats["cut"] += 1
			else:
				keep.append(idx[i])
				keep.append(idx[i + 1])
				keep.append(idx[i + 2])
		if keep.is_empty():
			mi.visible = false
			continue
		if coarse:
			for i in pos.size():
				if ins[i] == 1:
					pos[i].y -= 1.2
			arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, mi.mesh.surface_get_material(0))
		mi.mesh = am
		await _step()


func _statics() -> void:
	var b := data.mesh_tables("st")
	await _step()
	for t: Array in data.head["st"]:
		var v0 := int(t[2])
		var v1 := v0 + int(t[3])
		var mi := MeshInstance3D.new()
		mi.name = "st_%d_%d" % [int(t[0]), int(t[1])]
		mi.mesh = McData.to_mesh([(b[0] as PackedVector3Array).slice(v0, v1), (b[1] as PackedVector3Array).slice(v0, v1), (b[2] as PackedVector2Array).slice(v0, v1),
			(b[3] as PackedVector2Array).slice(v0, v1), (b[4] as PackedColorArray).slice(v0, v1), (b[5] as PackedInt32Array).slice(int(t[4]), int(t[4]) + int(t[5]))])
		mi.material_override = kit.surf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		stats["nodes"] += 1
		await _step()


## 每组：[模型, 起, 个数, 近界, 远界, 投影, 类别, 格]。同一格、同一档距离、同一材质的并成一个网格，少很多次绘制；
## 面多的近景（树的两档近景；手机档的小件、房子细节）不并，留 MultiMesh 省内存
func _groups() -> void:
	var buf := data.block("inst").to_float32_array()
	var protos: Dictionary = data.head["protos"]
	var bag := {}
	for g: Array in data.head["groups"]:
		var cls := str(g[6])
		var v0 := float(g[3])
		var v1 := float(g[4])
		if mobile:
			if cls == "tree0" or cls == "via":      # 手机档不画最细的一档树、高架只用简模
				if not (cls == "via" and v1 == 0.0):
					continue
			if cls == "via":
				cls = "viafar"      # 和远档并成一件
			var k := 0.55
			if cls == "det":
				k = 0.32
			elif cls == "plant":
				k = 0.45
			v0 = 0.0 if cls == "tree1" or cls == "viafar" else v0 * k
			v1 *= k
		var shadow := int(g[5]) != 0 and (not mobile or cls in ["main", "mainfar", "tree1", "via", "viafar"])
		var solo := cls in ["roof", "inner"] or (cls in (["prop", "det"] if mobile else ["tree0", "tree1", "via", "viafar"]))
		for s: Array in protos[g[0]]:
			var key := str(g[0]) + str(s[0])
			var lf := str(s[0]) == "~"
			if not _tables.has(key):
				_tables[key] = data.mesh_tables("p." + key)
				await _step()
			if not solo:
				var bk := "%s|%s|%d|%d|%s|%s" % [cls, g[7], int(v0), int(v1), lf, shadow]
				if not bag.has(bk):
					bag[bk] = [cls, v0, v1, lf, shadow, []]
				(bag[bk][5] as Array).append([key, int(g[1]), int(g[2])])
				continue
			if not _meshes.has(key):
				_meshes[key] = McData.to_mesh(_tables[key])
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _meshes[key]
			mm.instance_count = int(g[2])
			mm.buffer = buf.slice(int(g[1]) * 16, (int(g[1]) + int(g[2])) * 16)
			var mi := MultiMeshInstance3D.new()
			mi.name = "m_" + key.replace(".", "_").replace("~", "L")
			mi.multimesh = mm
			_dress_node(mi, v0, v1, lf, shadow)
			if cls == "roof":
				_roof.append(mi)
		await _step()
	for bk: String in bag:
		var r: Array = bag[bk]
		var org := Vector3.INF
		var mg: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
		for q: Array in r[5]:
			var tb: Array = _tables[q[0]]
			for i in range(int(q[1]), int(q[1]) + int(q[2])):
				var o := i * 16
				var p := Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
				if org == Vector3.INF:
					org = p
				var bs := Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))
				var base := (mg[0] as PackedVector3Array).size()
				mg[0].append_array(Transform3D(bs, p - org) * (tb[0] as PackedVector3Array))
				mg[1].append_array(Transform3D(bs, Vector3.ZERO) * (tb[1] as PackedVector3Array))
				for k in [2, 3, 4]:
					mg[k].append_array(tb[k])
				var ix := (tb[5] as PackedInt32Array).duplicate()
				for k in ix.size():
					ix[k] += base
				mg[5].append_array(ix)
			await _step()
		var mi := MeshInstance3D.new()
		mi.name = "b_" + str(r[0])
		mi.mesh = McData.to_mesh(mg)
		mi.position = org
		_dress_node(mi, float(r[1]), float(r[2]), bool(r[3]), bool(r[4]))
		await _step()


func _dress_node(mi: GeometryInstance3D, v0: float, v1: float, lf: bool, shadow: bool) -> void:
	mi.material_override = kit.leaf if lf else kit.surf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	if lf:
		mi.extra_cull_margin = 2.5
	add_child(mi)
	stats["nodes"] += 1


func _process(_dt: float) -> void:
	if not _has_shop or _roof.is_empty():
		return
	var pl: Node3D = level.get("player")
	var c3 := get_viewport().get_camera_3d()
	var room := func(q: Vector3) -> bool: return absf(q.x) < 6.9 and q.z < -2.2 and q.z > -11.8 and q.y > -0.5 and q.y < 3.4
	# 人在店里、镜头被挤到店外 / 屋顶上时才藏屋顶；镜头也在店里就照常看见天花板
	var hide: bool = pl != null and c3 != null and room.call(_shop * pl.global_position) and not room.call(_shop * c3.global_position)
	if hide != _in_shop:
		_in_shop = hide
		for r: GeometryInstance3D in _roof:      # 只藏画面、影子照投，不然整个店一下子被太阳晒亮
			r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hide else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 全城的行道树换成和街区里同一种树叶（材质换，网格、位置、能不能打掉都不动）；挡镜头变网点的名单也登记上
func _city_trees() -> void:
	var co: Object = level.get("coast_view")
	var old: ShaderMaterial = co.get("mat_city_tree") if co != null else null
	var see: Object = (level.get("life") as Object).get("see") if level.get("life") != null else null
	var reg: Array = see.get("_trees") if see != null else []
	reg.append(kit.leaf)
	if old == null:
		return
	var props: Node = (level.get("world") as Node).get("props")
	var list: Array = props.get_children() if props != null else []
	var near: Variant = props.get("_tree_near") if props != null else null
	if near is MultiMeshInstance3D and not list.has(near):
		list.append(near)
	var m := kit.leaf.duplicate() as ShaderMaterial
	m.set_shader_parameter("sakura", 0.42)
	for ch: Variant in list:
		if ch is MultiMeshInstance3D and (ch as MultiMeshInstance3D).material_override == old:
			(ch as MultiMeshInstance3D).material_override = m
			stats["city_tree"] = int(stats.get("city_tree", 0)) + 1
	co.set("mat_city_tree", m)
	reg.erase(old)
	reg.append(m)


## 入夜几成（city_mood.gd 调）
func set_night(n: float, _lit := Color.WHITE, _shadow := Color.BLACK) -> void:
	if kit != null:
		kit.set_night(n)
