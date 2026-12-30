extends Node3D
## SCN-07 主城大道。只替换原树的网格，并向 CL-01 的分格道具池注册灯牌、站亭、花坛等。
## 红绿灯复用 cl_cars 的时钟和灯芯材质。破坏、复原和镜头看穿都走原道具系统。

const Props := preload("res://scripts/city_life/cl_props.gd")
const Quality := preload("res://scripts/quality.gd")
const DATA := "data/hb_boulevard.bin"
const ATLAS := "textures/hb_bv_signs.webp"
var _file: FileAccess
var _base := 0
var _blocks := {}
var _mats: Array[ShaderMaterial] = []
var _street_leaf: ShaderMaterial
var _far_leaf: ShaderMaterial
var _vista_leaf: ShaderMaterial
var _sakura := -1.0
## 同一份新树冠给晴湾沿街绿化复用。
var trees: Array[ArrayMesh] = []


func setup(lv: Node3D, sliced := false) -> void:
	name = "Boulevard"
	var life: Node3D = lv.get("life")
	var coast: Node3D = lv.get("coast_view")
	if coast == null:
		return
	# 关闭交通时晴湾与海岛仍要保留树冠。仅解两档网格，不注册城市生活器件。
	var trees_only := life == null or life.get("props") == null
	var content: Node = get_tree().root.get_node_or_null("Content")
	if content == null:
		return
	var path := str(content.call("file_path", "map_shibuya", DATA))
	_file = FileAccess.open(path, FileAccess.READ) if path != "" else null
	if _file == null or _file.get_buffer(4).get_string_from_ascii() != "CST1":
		push_warning("[boulevard] 缺少街具数据 " + DATA)
		return
	var n := _file.get_32()
	var head: Variant = JSON.parse_string(_file.get_buffer(n).get_string_from_utf8())
	if not head is Dictionary or not head.has("cells") or not head.has("blocks"):
		_file = null
		push_warning("[boulevard] 街具数据头无效")
		return
	_base = 8 + n
	for row: Array in head["blocks"]:
		_blocks[row[0]] = row
	var lite := bool(lv.get("mobile")) or bool(Quality.value("mobile", false))
	var models := {}
	var pair := 0
	for model: String in ["crown", "distant", "station", "gantry", "guide", "planter", "lens", "plaza", "akita", "pit"]:
		if trees_only and pair == 2:
			break
		if sliced and pair % 2 == 0:
			await get_tree().process_frame
			if not is_inside_tree() or not is_instance_valid(lv):
				return
		var key := model + ("@" if lite and model not in ["distant", "lens", "pit"] else "")
		models[model] = coast.call("_mesh", _block(key + ".pos").to_vector3_array(),
				_block(key + ".nrm").to_vector3_array(), _block(key + ".idx").to_int32_array(),
				_block(key + ".uv").to_vector2_array(), _block(key + ".lay").to_vector2_array(),
				_block(key + ".col").to_color_array())
		pair += 1
	trees.append(models["crown"])
	trees.append(models["distant"])
	_street_leaf = coast.get("mat_city_tree")
	var foliage: ShaderMaterial = coast.get("mat_tree")
	var machi: Node3D = lv.get("machi_view")
	if machi != null and machi.get("kit") != null:
		foliage = (machi.get("kit") as Object).get("leaf")
	if _street_leaf != null:
		var canopy: Texture2D = preload("res://scripts/city_harbor/palette.gd").fetch(content,"textures/hb_bv_canopy.webp","Texture2D") as Texture2D
		if canopy != null:
			_street_leaf.set_shader_parameter("leaf",canopy)
			_street_leaf.set_shader_parameter("urban_canopy",true)
			_street_leaf.set_shader_parameter("puff",.72)
			_street_leaf.set_shader_parameter("edge_k",.62)
			_street_leaf.set_shader_parameter("trans_k",.86)
			_street_leaf.set_shader_parameter("shade_min",.18)
	if trees_only:
		_file = null
		_blocks.clear()
		return
	var props: Props = life.get("props")
	props.footprint.grates(props,models["pit"],_street_leaf,_block("street.flags"))
	var old: Node = (lv.get("world") as Object).get("props")
	# 手机远档保留原来逐棵收缩的范围，远树与近树共享樱花比例和看穿参数。
	var old_far := old.get("_tree_far_mat") as ShaderMaterial
	if old_far != null and machi != null:
		_far_leaf = _street_leaf.duplicate() as ShaderMaterial
		for param: String in ["lod_far", "lod_fade"]:
			_far_leaf.set_shader_parameter(param, old_far.get_shader_parameter(param))
		var visibility: Node = life.get("see")
		if visibility != null:
			(visibility.get("_trees") as Array).append(_far_leaf)
	var replaced := _trees(old, models)
	var exterior: Node3D = lv.get("ext")
	if exterior!=null and exterior.get("kit")!=null:
		_district_groves(exterior.get("kit").get("broadleaf"),life)
		_slope_parking(exterior.get("kit"),life)
	if _sakura >= 0.0:
		set_sakura(_sakura)
	var signs := life.call("tex", ATLAS) as Texture2D
	if signs == null:
		push_warning("[boulevard] 缺少街具图集 " + ATLAS)
		_file = null
		_blocks.clear()
		return
	if sliced:
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(lv):
			return
	# 注册两档材质。CL-01 更新镜头位置，切看穿时仍用同一张图集。
	var start := props.mats.size()
	var distances: Array = [56.0, 104.0] if lite else [130.0, 215.0]
	for distance: float in distances:
		# 远档包含联动信号。灯芯着色器不缩放，支架也由同一圈 64 米格裁剪，以免远处悬灯。
		var fade := distance if distance == float(distances[0]) else 0.0
		for see in [false, true]:
			var mat := life.call("surf_mat", fade, see) as ShaderMaterial
			mat.set_shader_parameter("tags", signs)
			_mats.append(mat)
			if see:
				props.see_mats.append(mat)
			else:
				props.mats.append(mat)
	var count := 0
	for key: String in ["plaza", "station", "gantry", "lens", "guide", "planter", "akita"]:
		var source := "gantry" if key == "lens" else key
		var kind := Props.Kind.new()
		var far := 1 if key in ["gantry", "lens", "station"] else 0
		kind.nm = "bv_" + key
		# 让 CL-01 按灯芯、落叶的规则藏掉和复原，不发射没有对应材质的独立碎片。
		if key == "lens":
			kind.nm = "siglamp"
		elif key == "plaza" or key == "planter":
			kind.nm = "leaf"
		kind.lv = start + far
		kind.show = key != "lens" and key != "guide"
		kind.r = float(distances[far])
		kind.buf = _block(source + ".buf").to_float32_array()
		for cell: Array in head["cells"][source]:
			kind.cells[int(cell[0])] = Vector2i(int(cell[1]), int(cell[2]))
		props._mount(kind, models[key], key)
		kind.mi.name = "Boulevard_" + key
		if key == "plaza" or key == "planter":
			kind.mi.material_override = _street_leaf if key=="plaza" else foliage
			kind.mi.extra_cull_margin = 2.0
			kind.rad = 0.0
		elif key != "lens":
			kind.rad = minf(kind.rad, 1.8)
		if key != "lens":
			count += kind.buf.size() / 20
	_file = null
	_blocks.clear()
	set_night(float(life.get("night")))
	print("[boulevard] trees=%d props=%d lite=%s" % [replaced, count, lite])


func _slope_parking(kit: RefCounted, life: Node) -> void:
	# Preserve the six CE slots and their 2 x 4 m solid footprints. The asset front is +Z.
	var parking:Array=kit.get("court_cars")
	if parking.is_empty():
		return
	var fleet:Dictionary=life.get("_meshes")
	var h:Callable=kit.get("h_fn")
	var batches:Dictionary={}
	var gap:=0.
	for i in parking.size():
		var p:Vector3=parking[i][0]
		var key:String=["c_gt","c_kei","c_sedan@"][i%3]
		var car:ArrayMesh=fleet.get(key)
		if car==null:
			push_warning("[boulevard] 道玄坂车辆缺少 "+key)
			continue
		var size:=car.get_aabb().size
		var sx:float=(float(h.call(p.x+.8,p.z))-float(h.call(p.x-.8,p.z)))/1.6
		var sz:float=(float(h.call(p.x,p.z+1.45))-float(h.call(p.x,p.z-1.45)))/2.9
		var up:=Vector3(-sx,1.,-sz).normalized()
		var nose:=Vector3(0.,-sz,-1.).normalized()
		var span:=Vector3(1.79/(size.x-.31),minf(1.,1.53/size.y),3.99/size.z)
		var level:=Basis(up.cross(nose).normalized(),up,nose)
		for offset: Vector2 in [Vector2(-.77,-1.24),Vector2(.77,-1.24),Vector2(-.77,1.24),Vector2(.77,1.24)]:
			var wheel:=p+level*Vector3(offset.x,0.,offset.y)
			gap=maxf(gap,absf(wheel.y-.06-float(h.call(wheel.x,wheel.z))))
		if not batches.has(key):
			batches[key]=[]
		batches[key].append([Transform3D(level*Basis.from_scale(span),p),parking[i][1]])
	for model:String in batches:
		var row:Array=batches[model]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=fleet[model]
		mm.instance_count=row.size()
		for i in row.size():
			mm.set_instance_transform(i,row[i][0])
			mm.set_instance_color(i,row[i][1])
		var lot:=MultiMeshInstance3D.new()
		lot.name="Park_"+model.trim_suffix("@")
		lot.multimesh=mm
		lot.material_override=life.get("mat_car")
		lot.visibility_range_end=172. if bool(life.get("mobile")) else 280.
		lot.visibility_range_end_margin=15.
		add_child(lot)
	print("[boulevard] 道玄坂 ",parking.size()," 台，坡面四轮最大偏差 ",snappedf(gap,.001)," m")


func _district_groves(entries: Array, life: Node) -> void:
	if entries.is_empty() or trees.is_empty() or _street_leaf==null:
		return
	# Only the original tree holes. Keep near buildings, gameplay and vanishing points clear.
	var batches := {}
	var materials := {}
	for plant: Array in entries:
		var kind := int(plant[5])
		var key:=Vector3i(floori(float(plant[0])/480.),kind,floori(float(plant[2])/480.))
		if not batches.has(key):
			batches[key]=[]
		batches[key].append(plant)
		if not materials.has(kind):
			var m:=_street_leaf.duplicate() as ShaderMaterial
			m.set_shader_parameter("sakura",1. if kind==0 else 0.)
			m.set_shader_parameter("ginkgo",kind==1)
			materials[kind]=m
			var see:Node=life.get("see")
			if see!=null:
				(see.get("_trees") as Array).append(m)
	for cell:Vector3i in batches:
		var row:Array=batches[cell]
		var group := MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.mesh=trees[0]
		group.instance_count=row.size()
		for i in row.size():
			var item:Array=row[i]
			var p:=Vector3(item[0],item[1],item[2])
			var t:=Basis(Vector3.UP,item[4]).scaled(Vector3.ONE*float(item[3]))
			group.set_instance_transform(i,Transform3D(t,p))
		var foliage := MultiMeshInstance3D.new()
		foliage.name="WardGrove"
		foliage.multimesh=group
		foliage.material_override=materials[cell.y]
		foliage.visibility_range_end=477. if bool(get_parent().get("mobile")) else 856.
		foliage.visibility_range_end_margin=17.
		foliage.extra_cull_margin=3.6
		add_child(foliage)


func _trees(old: Node, models: Dictionary) -> int:
	var near: MultiMeshInstance3D = old.get("_tree_near")
	var groups := old.get_children()
	if near != null and not groups.has(near):
		groups.append(near)
	var total := 0
	for child: Node in groups:
		var mi := child as MultiMeshInstance3D
		if mi == null or mi.multimesh == null:
			continue
		var key := String(mi.name)
		if mi != near and key != "tree" and not key.begins_with("tree_"):
			continue
		var far := key.ends_with("_lo") or (mi != near and bool(old.get("tree_lod")))
		mi.multimesh.mesh = models["distant" if far else "crown"]
		mi.material_override = _far_leaf if far and _far_leaf != null else _street_leaf
		mi.extra_cull_margin = 2.3
		total += 1
	return total


## 氛围只改换色比例，保留樱丘街区的叶簇展开和看穿材质。分帧装载中途先记下参数。
func mount_vista(material: ShaderMaterial) -> void:
	_vista_leaf=material
	var fraction:Variant=_street_leaf.get_shader_parameter("sakura") if _street_leaf else null
	_vista_leaf.set_shader_parameter("street_blossom",float(fraction) if fraction!=null else .17)


func set_sakura(frac: float) -> bool:
	_sakura = clampf(frac, 0.0, 1.0)
	if _street_leaf == null:
		return false
	_street_leaf.set_shader_parameter("sakura", _sakura)
	if _far_leaf != null:
		_far_leaf.set_shader_parameter("sakura", _sakura)
	if _vista_leaf:
		_vista_leaf.set_shader_parameter("street_blossom",_sakura)
	return true


func _block(key: String) -> PackedByteArray:
	var entry: Array = _blocks[key]
	_file.seek(_base + int(entry[1]))
	return _file.get_buffer(int(entry[2])).decompress(int(entry[3]), FileAccess.COMPRESSION_GZIP)


func set_night(k: float) -> void:
	for mat in _mats:
		mat.set_shader_parameter("glow", lerpf(0.35, 1.0, k))
