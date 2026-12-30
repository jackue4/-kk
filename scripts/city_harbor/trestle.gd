extends RefCounted
## 原高架的可见网格。电铁和步行廊沿各段自身的方向铺纹，使用老城店面已有的材质和时钟。
const Data := preload("res://scripts/city_harbor/hb_data.gd")
const Art := preload("res://scripts/city_harbor/palette.gd")


static func _matches(actual: Array, anchors: PackedFloat32Array) -> bool:
	if anchors.size() != actual.size()*7:
		return false
	for i in actual.size():
		var r: Array = actual[i]
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var fields := [a.x,a.y,b.x,b.y,r[2],r[3],r[4]]
		for j in 7:
			if absf(anchors[i*7+j] - float(fields[j])) > .002:
				return false
	return true


static func span(data:Data, part:Array, mobile:bool) -> ArrayMesh:
	var key := str(part[0])
	var counts: Array=part[1]
	var indices:=data.block(key+".idx").to_int32_array()
	var table:=[]
	table.resize(Mesh.ARRAY_MAX)
	var count:=int(part[2]) if mobile else -1
	for r:Array in [[Mesh.ARRAY_VERTEX,".pos",12],[Mesh.ARRAY_NORMAL,".nrm",12],[Mesh.ARRAY_TEX_UV,".uv",8],[Mesh.ARRAY_TEX_UV2,".mix",8]]:
		var payload:=data.block(key+r[1])
		if mobile:
			payload=payload.slice(0,count*int(r[2]))
		table[r[0]]=payload.to_vector3_array() if int(r[2])==12 else payload.to_vector2_array()
	table[Mesh.ARRAY_INDEX]=indices.slice(0,int(counts[3])) if mobile else indices
	var lods:={}
	var levels:=[.196,.094,.036] if mobile else [.384,.193,.095,.051]
	var previous:=0
	for i in levels.size():
		var amount:=int(counts[i])
		# A small run of steps can use the same geometry at two distances.
		if amount>previous and amount<(table[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
			lods[levels[i]]=indices.slice(0,amount)
			previous=amount
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,table,[],lods)
	return mesh


static func attach(city: Node, content: Node, materials:Array[ShaderMaterial], lite:bool, sliced:bool, dk:Node) -> void:
	var view:=city.get_node_or_null("Elevated") as MeshInstance3D
	if not view or OS.get_cmdline_user_args().has("--pf55k-baseline"):
		return
	var data:=Data.new()
	var path:=str(content.call("file_path","map_shibuya","data/hb_girder.bin"))
	if path.is_empty() or not data.open(path):
		return
	var anchors:=data.block("anchors").to_float32_array()
	if not _matches(city.get("_elev"),anchors):
		# 关闭樱丘的自检关卡仍有首都高旧段。不可把新桥墩套到不对应的实心索引。
		data.close()
		return
	var panels:=Art.fetch(content,"textures/hb_girder.png","TextureLayered") as TextureLayered
	if not panels or panels.get_layers()!=12:
		push_error("[harbor] 高架板材图层数不符")
		data.close()
		return
	for m:ShaderMaterial in materials:
		m.set_shader_parameter("girders",panels)
	var doors:=MeshInstance3D.new()
	doors.name="ElevatedGates"
	doors.mesh=data.mesh_of("gates")
	doors.material_override=materials[0]
	doors.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(doors)
	if dk:
		dk.call("add_extra_intact",doors,materials[1])

	var groups: Array=data.head["parts"]
	var meshes: Array[ArrayMesh]=[]
	for part:Array in groups:
		meshes.append(span(data,part,lite))
		if sliced:
			await city.get_tree().process_frame
			if not is_instance_valid(city) or not city.is_inside_tree():
				data.close()
				return
	data.close()
	# 原实心段、碰撞哈希和枢纽天桥不变。全部可见子段就绪后一次替换。
	for i in groups.size():
		var section:=view if i==0 else MeshInstance3D.new()
		section.mesh=meshes[i]
		section.material_override=materials[0]
		section.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if i>0:
			section.name="Elevated_"+str(groups[i][0])
			city.add_child(section)
	print("[Girder] ",anchors.size()/7," anchors ",data.head.get("metrics",{})," groups ",groups.size())
