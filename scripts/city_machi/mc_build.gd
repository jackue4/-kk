extends Node3D
## 涩谷·樱丘街区（MC-01）· 画面：地面和挡墙（48 米一块）、房子 / 小件 / 树（MultiMesh，按格分组）、挖掉原来的地面。
## 高度和碰撞全在 mc_data（规则层），这里怎么分档都不影响玩法。手机档：远近分档的距离收短、细节件少画、只有主日光投影。故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const SpanIndex := preload("res://scripts/city_harbor/distance_mesh.gd")
const McKit := preload("res://scripts/city_machi/mc_kit.gd")
const CityBaked := preload("res://scripts/city/city_baked.gd")

## SCN-06：樱丘车位按原宽、长缩放，对齐已有车位和实心盒。每格每车型共用车流网格。
const PARKING := {
	"delivery_van": ["c_van", "e4e9ef", 1.56, 3.60],
	"sedan_old": ["c_sedan@", "d86642", 1.70, 4.30],
	"sedan_blue": ["c_sedan@", "849ebd", 1.70, 4.30],
	"kei_car_a": ["c_kei", "f2dc9f", 1.50, 3.36],
	"kei_car_b": ["c_kei", "92ccb9", 1.50, 3.36],
	"kei_car_c": ["c_kei", "e3ebef", 1.50, 3.36],
	"taxi": ["c_taxi", "ffffff", 1.72, 4.60],
}

var data: McData
var kit: McKit
var mobile := false
var level: Node3D
var stats := {"nodes": 0, "cut": 0}
var build_ms := 0.0
var _tree: SceneTree
var _t := 0
var _slice := 12000
var _quick := CityBaked.on()      # PF-182：逐顶点、逐索引的换算改走引擎整批转换，结果逐字节相同
var _roof: Array[Node3D] = []        # 便利店的屋顶：人在店里时藏起来
var _shop: Transform3D
var _has_shop := false
var _in_shop := false
var _meshes := {}
var _tables := {}
var _spans := SpanIndex.new()
var _distant := preload("res://scripts/city_harbor/distant.gd").new()
var _grove := preload("res://scripts/city_harbor/grove.gd").new()


func finish_trees() -> void:
	var saved := _grove.pack(self)
	stats["grove"] = saved
	stats["nodes"] -= saved


func _step() -> void:
	if _tree != null and Time.get_ticks_usec() - _t > _slice:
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
	_slice = maxi(_slice, CityBaked.slice_us(lv))
	kit = McKit.new(mobile)
	await kit.load_all(get_tree().root.get_node_or_null("Content"), _step)
	# PF-182：联机房的地面怎么挖离线算好了，只按段拼索引
	var ready: RefCounted = lv.get("baked_mesh")
	if ready != null:
		var cuts: Dictionary = ready.get("head")["cuts"]["mc"]
		var done := {}
		stats["cut"] = await CityBaked.cut_ground(lv.get("world"), cuts, _step, done)
		if done.size() < cuts.size():
			await _cut_ground(lv.get("world"), done)
	else:
		await _cut_ground(lv.get("world"))
	if mobile:
		_spans.open(lv,"hb_spans.bin")
		_distant.prepare(get_node_or_null("/root/Content"),kit.surf)
	if sliced and OS.has_feature("web"):
		# 切掉旧地面后，远景也需要坡街地表。最初的进场朝向看不到这个分区。
		await preload("res://scripts/city_harbor/early_surface.gd").draw(self,[kit.surf],[kit.surf])
	await _statics()
	await _groups()
	_spans.close()
	if mobile:
		stats["vista"] = await _distant.bake_in(self,kit.surf,_step)
		stats["nodes"] += int(stats["vista"])
	stats["spans"] = _spans.applied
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


static func _outside(idx: PackedInt32Array, ins: PackedByteArray) -> PackedInt32Array:
	var keep := PackedInt32Array()
	for i in range(0, idx.size(), 3):
		if ins[idx[i]] + ins[idx[i + 1]] + ins[idx[i + 2]] != 3:
			keep.append(idx[i])
			keep.append(idx[i + 1])
			keep.append(idx[i + 2])
	return keep


## 原地面网格：细网格（2 米）里整个落在地界内的三角形去掉；粗网格（8 米，远处才画）把地界内的顶点压低，藏到新地面下面
func _cut_ground(world: Node, done := {}) -> void:
	var node := data.block("node")
	var w := data.rect.size.x + 1
	for ch in world.get_children():
		if not (ch is MeshInstance3D) or not str(ch.name).begins_with("G") or done.has(str(ch.name)):
			continue
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		var bounds := mi.transform * mi.mesh.get_aabb()
		if not Rect2(bounds.position.x,bounds.position.z,bounds.size.x,bounds.size.z).intersects(Rect2(data.rect)):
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
		var coarse := str(mi.name).ends_with("_8")  # 两档都可能简化或合批，按分辨率区分。
		var keep := _outside(idx,ins)
		stats["cut"] += (idx.size()-keep.size())/3
		if keep.is_empty():
			mi.visible = false
			continue
		# 保留地界外轮廓，压低交叠区顶点，挡住高架下被原地表刺穿的接边。
		# 8 米格只有近处另有 2 米格盖着时才压 1.2 米；城南边（z ≥ 576）那排只有 8 米格，压下去街面就塌一条沟（SCN-11）。
		for i in pos.size():
			if ins[i] == 1:
				pos[i].y -= 1.2 if coarse and CityBaked.paired(mi, arr, i) else .085
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		var lods := {}
		if mi.mesh.has_meta(&"street_joint"):
			var joints: Dictionary=mi.mesh.get_meta(&"street_joint")
			for boundary:float in joints:
				var trimmed:=_outside(joints[boundary],ins)
				if not trimmed.is_empty() and trimmed.size()<keep.size():
					lods[boundary]=trimmed
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		am.surface_set_material(0, mi.mesh.surface_get_material(0))
		mi.mesh = am
		await _step()


# 原表不变。桥面、墙体、线缆的远景级别只追加索引，仍用同一套顶点和材质。
func _landscape(key: String, table: Array) -> ArrayMesh:
	if not mobile:
		return McData.to_mesh(table)
	var lods := _spans.indices(key, table[0], table[5])
	if lods.is_empty():
		return McData.to_mesh(table)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = table[0]
	arrays[Mesh.ARRAY_NORMAL] = table[1]
	arrays[Mesh.ARRAY_TEX_UV] = table[2]
	arrays[Mesh.ARRAY_TEX_UV2] = table[3]
	arrays[Mesh.ARRAY_COLOR] = table[4]
	arrays[Mesh.ARRAY_INDEX] = table[5]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh


func _statics() -> void:
	var b := _table("st")
	await _step()
	var rows: Array = data.head["st"]
	var spans := _spans.street_ranges(rows) if mobile else []
	var joined:=not spans.is_empty()
	if not joined:
		for i in rows.size():
			spans.append([i,1])
	var wires: Array = data.head.get("wires", []) if not mobile else []
	for span: Array in spans:
		var i:=int(span[0])
		var count:=int(span[1])
		var t: Array=rows[i]
		var last: Array=rows[i+count-1]
		var v0 := int(t[2])
		var v1 := int(last[2])+int(last[3])
		var mi := MeshInstance3D.new()
		mi.name = ("st_%d_%d" % [int(t[0]), int(t[1])]) + ("_"+str(count) if joined else "")
		var idx := (b[5] as PackedInt32Array).slice(int(t[4]),int(last[4])+int(last[5]))
		# 贴图、坡度、花瓣和边缘顶点保持原样。只有索引从格内基址移到合并后的基址。
		for part in range(i+1,i+count):
			var cell: Array=rows[part]
			var base := int(cell[2])-v0
			var start := int(cell[4])-int(t[4])
			for k in range(start,start+int(cell[5])):
				idx[k]+=base
			await _step()
		var surface := [(b[0] as PackedVector3Array).slice(v0, v1), (b[1] as PackedVector3Array).slice(v0, v1), (b[2] as PackedVector2Array).slice(v0, v1),
			(b[3] as PackedVector2Array).slice(v0, v1), (b[4] as PackedColorArray).slice(v0, v1), idx]
		# 电线太细，投在地上断成一串黑点：单独成一件，不投影（SCN-12）。手机整格都不投影，不用拆
		if i < wires.size() and int(wires[i][0]) > 0 and int(wires[i][1]) < idx.size():
			_wires(surface, int(wires[i][0]), int(wires[i][1]))
		mi.mesh = _landscape(str(mi.name),surface)
		if mobile:
			_distant.accept(str(mi.name),mi,surface[0],surface[5])
		mi.material_override = kit.surf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		stats["nodes"] += 1
		await _step()


## 从一格的表里拿走排在最后的电线（顶点从 v 起，索引从 k 起），另建一件
func _wires(surface: Array, v: int, k: int) -> void:
	var part := []
	for n in 5:
		part.append(surface[n].slice(v))
		surface[n] = surface[n].slice(0, v)
	var ids := (surface[5] as PackedInt32Array).slice(k)
	for n in ids.size():
		ids[n] -= v
	part.append(ids)
	surface[5] = (surface[5] as PackedInt32Array).slice(0, k)
	var mi := MeshInstance3D.new()
	mi.name = "wires_%d" % get_child_count()
	mi.mesh = McData.to_mesh(part)
	mi.material_override = kit.surf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	stats["nodes"] += 1


## 同 McData.mesh_tables。层号补零、字节转颜色借图像格式转换，手机上比脚本逐顶点快得多
func _table(nm: String) -> Array:
	var lay := data.block(nm + ".lay") if _quick else PackedByteArray()
	var n := lay.size() / 4
	if n == 0:
		return data.mesh_tables(nm)
	var tint := data.block(nm + ".col")
	var w := mini(n, 16384)      # 图像单边有上限，长表折成多行，尾巴补齐后再裁掉
	if n > w:
		var full := (n + w - 1) / w * w
		lay.resize(full * 4)
		tint.resize(full * 4)
	var layers := Image.create_from_data(w, lay.size() / 4 / w, false, Image.FORMAT_RF, lay)
	layers.convert(Image.FORMAT_RGF)
	var shades := Image.create_from_data(w, tint.size() / 4 / w, false, Image.FORMAT_RGBA8, tint)
	shades.convert(Image.FORMAT_RGBAF)
	return [data.block(nm + ".pos").to_vector3_array(), data.block(nm + ".nrm").to_vector3_array(), data.block(nm + ".uv").to_vector2_array(),
		layers.get_data().to_vector2_array().slice(0, n), shades.get_data().to_color_array().slice(0, n), data.block(nm + ".idx").to_int32_array()]


## 每组：[模型, 起, 个数, 近界, 远界, 投影, 类别, 格]。同一格、同一档距离、同一材质的并成一个网格，少很多次绘制；
## 面多的近景（树的两档近景；手机档的小件、房子细节）不并，留 MultiMesh 省内存
func _groups() -> void:
	var buf := data.block("inst").to_float32_array()
	var protos: Dictionary = data.head["protos"]
	var life: Node3D = level.get("life")
	var fleet: Dictionary = life.get("_meshes") if life != null else {}
	var rides:={}
	if life!=null and life.get("mat_car")!=null:
		rides=preload("res://scripts/city_harbor/retail.gd").hill_cycles(get_node_or_null("/root/Content"),mobile,buf)
	var bag := {}
	var tree_cells := {}
	var shop_cells := {}
	var silhouettes := {}
	var trios := {}      # 模型索引按三角形装成三维向量，移基址时整批平移（一千六百万以内的整数用单精度没有误差）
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
		# 远档树仅几十个三角形。保留它们的投影，让日光距离统一淡出，避免换档时整排树影消失。
		var shadow := cls.begins_with("tree") or (int(g[5]) != 0 and (not mobile or cls in ["main", "mainfar", "via", "viafar"]))
		var model := str(g[0]).trim_suffix(".far")
		if cls=="prop" and rides.has(model):
			# 同站位、车向、距离和 16 个实例分量。街具材质支持镂空轮辐、搪瓷与镀铬反光。
			var rack:=MultiMesh.new()
			rack.transform_format=MultiMesh.TRANSFORM_3D
			rack.use_colors=true
			rack.mesh=rides[model]
			rack.instance_count=int(g[2])
			rack.buffer=buf.slice(int(g[1])*16,(int(g[1])+int(g[2]))*16)
			var bike:=MultiMeshInstance3D.new()
			bike.name="m_"+model
			bike.multimesh=rack
			_dress_node(bike,v0,v1,false,shadow)
			bike.material_override=life.get("mat_car")
			continue
		if fleet.has("c_sedan@") and PARKING.has(model):
			# 近、远两份表是同一批车位。保留远档的最大距离，整段只提交一次。
			if str(g[0]).ends_with(".far") or not protos.has(model + ".far"):
				var spec: Array = PARKING[model]
				var mesh: ArrayMesh = fleet[spec[0]]
				var size := mesh.get_aabb().size
				var scale_basis := Basis.from_scale(Vector3(float(spec[2]) / (size.x - 0.31), 1.0, float(spec[3]) / size.z))
				var parked := MultiMesh.new()
				parked.transform_format = MultiMesh.TRANSFORM_3D
				parked.use_colors = true
				parked.mesh = mesh
				parked.instance_count = int(g[2])
				parked.buffer = buf.slice(int(g[1]) * 16, (int(g[1]) + int(g[2])) * 16)
				for i in parked.instance_count:
					var xf := parked.get_instance_transform(i)
					xf.basis = xf.basis * scale_basis
					parked.set_instance_transform(i, xf)
					parked.set_instance_color(i, Color(spec[1]))
				var node := MultiMeshInstance3D.new()
				node.name = "m_" + model + "_" + str(g[7])
				node.multimesh = parked
				_dress_node(node, 0.0, v1, false, shadow)
				node.material_override = life.get("mat_car")
			continue
		var solo := cls in ["roof", "inner"] or (cls in (["prop", "det"] if mobile else ["tree0", "tree1", "via", "viafar"]))
		for s: Array in protos[g[0]]:
			var key := str(g[0]) + str(s[0])
			var lf := str(s[0]) == "~"
			if not _tables.has(key):
				var replacement := _spans.fixture(key)
				_tables[key] = replacement if not replacement.is_empty() else _table("p." + key)
				await _step()
			if not solo:
				var bk := "%s|%s|%d|%d|%s|%s" % [cls, g[7], int(v0), int(v1), lf, shadow]
				if not bag.has(bk):
					bag[bk] = [cls, v0, v1, lf, shadow, [], g[7]]
				(bag[bk][5] as Array).append([key, int(g[1]), int(g[2])])
				continue
			if not _meshes.has(key):
				_meshes[key] = _landscape("prop_"+key, _tables[key])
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
			if cls.begins_with("tree"):
				tree_cells.get_or_add(g[7], []).append(mi)
			if cls == "roof":
				_roof.append(mi)
		await _step()
	for bk: String in bag:
		var r: Array = bag[bk]
		var org := Vector3.INF
		var mg: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
		var tris := PackedVector3Array()
		for q: Array in r[5]:
			var tb: Array = _tables[q[0]]
			if _quick and not trios.has(q[0]):
				trios[q[0]] = PackedFloat32Array(Array(tb[5] as PackedInt32Array)).to_byte_array().to_vector3_array()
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
				if _quick:
					tris.append_array(Transform3D(Basis.IDENTITY, Vector3.ONE * base) * (trios[q[0]] as PackedVector3Array))
					continue
				var ix := (tb[5] as PackedInt32Array).duplicate()
				for k in ix.size():
					ix[k] += base
				mg[5].append_array(ix)
			await _step()
		if _quick:
			mg[5] = PackedInt32Array(Array(tris.to_byte_array().to_float32_array()))
		var mi := MeshInstance3D.new()
		mi.name = "b_%s_%d" % [str(r[0]), int(stats["nodes"])]
		mi.mesh = _landscape(str(r[0])+"_"+str(r[6]),mg)
		mi.position = org
		if mobile and str(r[0])=="mainfar":
			_distant.accept("mainfar_"+str(r[6]),mi,mg[0],mg[5])
		_dress_node(mi, float(r[1]), float(r[2]), bool(r[3]), bool(r[4]))
		if str(r[0]).begins_with("tree"):
			tree_cells.get_or_add(r[6], []).append(mi)
			if mobile and bool(r[3]) and str(r[0]) in ["tree2","tree3"]:
				_grove.offer(mi,mg)
		elif str(r[0]) in ["main","mainfar"]:
			var pair: Array = shop_cells.get_or_add(r[6],[])
			pair.append(mi)
		if mobile and bool(r[4]) and str(r[0]) in ["main","mainfar","viafar"]:
			var key := str(r[0])+"_"+str(r[6])
			var subset := _spans.indices("cast_"+key,mg[0],mg[5])
			if subset.has(1.):
				# 只在阴影图里合并同平面窗、墙和连续桥跨。几何来自原索引，画面本身继续独立选档。
				var shape := []
				shape.resize(Mesh.ARRAY_MAX)
				shape[Mesh.ARRAY_VERTEX] = mg[0]
				shape[Mesh.ARRAY_NORMAL] = mg[1]
				shape[Mesh.ARRAY_INDEX] = subset[1.]
				var outline := ArrayMesh.new()
				outline.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shape)
				var caster := MeshInstance3D.new()
				caster.name = "b_cast_"+key
				caster.position = org
				caster.mesh = outline
				caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				add_child(caster)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				silhouettes[mi] = caster
				stats["nodes"] += 1
		await _step()
	for cell: Array in tree_cells.values():
		_align_lods(cell)
	for cell: Array in shop_cells.values():
		_align_lods(cell)
	# 先对齐两档包围盒。否则阴影换档会错开几帧。
	for mi: MeshInstance3D in silhouettes:
		var caster: MeshInstance3D = silhouettes[mi]
		caster.custom_aabb = mi.custom_aabb
		caster.visibility_range_begin = mi.visibility_range_begin
		caster.visibility_range_end = mi.visibility_range_end


## Godot 按包围盒中心判断距离。近档按树种实例化、远档按格合并，原中心可相差二十多米。
## 同格全部档位共享一个中心和包围范围，仍由引擎做距离与视锥剔除。叶簇另有 2.5 米展开余量。
func _align_lods(cell: Array) -> void:
	var first: GeometryInstance3D = cell[0]
	var bounds := first.transform * first.get_aabb()
	for mi: GeometryInstance3D in cell:
		bounds = bounds.merge(mi.transform * mi.get_aabb())
	for mi: GeometryInstance3D in cell:
		mi.custom_aabb = mi.transform.affine_inverse() * bounds


func _dress_node(mi: GeometryInstance3D, v0: float, v1: float, lf: bool, shadow: bool) -> void:
	mi.material_override = kit.leaf if lf else kit.surf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	if lf:
		mi.extra_cull_margin = 2.5
	add_child(mi)
	stats["nodes"] += 1


static func _in_room(q: Vector3) -> bool:
	return absf(q.x) < 6.9 and q.z < -2.2 and q.z > -11.8 and q.y > -0.5 and q.y < 3.4


func _process(_dt: float) -> void:
	if mobile:
		_distant.update(get_viewport().get_camera_3d())
	if not _has_shop or _roof.is_empty():
		return
	var pl: Node3D = level.get("player")
	var c3 := get_viewport().get_camera_3d()
	# 人在店里、镜头被挤到店外 / 屋顶上时才藏屋顶；镜头也在店里就照常看见天花板
	var hide: bool = pl != null and c3 != null and _in_room(_shop * pl.global_position) and not _in_room(_shop * c3.global_position)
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
func set_night(n: float, _lit := Color.WHITE, _shadow := Color.BLACK, wet := 0.) -> void:
	if kit != null:
		kit.set_night(n)
		if kit.surf and wet!=kit.rain:
			kit.rain=wet
			McKit.CityArea.put(kit.surf,"hb_rain",wet)
