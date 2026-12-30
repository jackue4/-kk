extends RefCounted
## 远两档的叶丛每格只有几十个三角形。先按原方式配对及套用樱丘材质，
## 再按片区合并。保留每格本来的中心、风摆原点和显示区间，合并不改变近档切换。
const MAX_ROWS := 48
const Data := preload("res://scripts/city_machi/mc_data.gd")

var _groups: Array = []


func offer(mi: MeshInstance3D, arrays: Array) -> void:
	_groups.append([mi,arrays])


func pack(parent: Node3D) -> int:
	var tables := {}
	var batches := {}
	for row: Array in _groups:
		var old: MeshInstance3D = row[0]
		if not old.custom_aabb.has_volume() or old.basis != Basis.IDENTITY:
			continue
		var material := old.material_override as ShaderMaterial
		if material == null or not preload("res://scripts/city/city_lite.gd").file_of(material.shader) in ["canopy.gdshader","mc_leaf.gdshader"]:
			continue
		var lists: Array = tables.get_or_add(material,[PackedVector4Array(),PackedVector4Array()])
		if lists[0].size() >= MAX_ROWS:
			continue
		var pivot := old.position
		var box := old.transform * old.custom_aabb
		var c := box.get_center()
		var idx: int = lists[0].size()
		lists[0].append(Vector4(pivot.x,pivot.y,pivot.z,old.visibility_range_begin))
		lists[1].append(Vector4(c.x,c.y,c.z,old.visibility_range_end))
		var square := Vector3i(floori((c.x+72.)/144.),floori((c.z-252.)/112.),int(old.visibility_range_end>0.))
		var by_region: Dictionary = batches.get_or_add(material,{})
		by_region.get_or_add(square,[]).append([old,row[1],idx,box])
	var removed := 0
	for mat: ShaderMaterial in tables:
		var lists: Array=tables[mat]
		lists[0].resize(MAX_ROWS)
		lists[1].resize(MAX_ROWS)
		mat.set_shader_parameter("hb_branch",lists[0])
		mat.set_shader_parameter("hb_limit",lists[1])
		for area: Array in batches[mat].values():
			if area.size()>1:
				_combine(parent,mat,area)
				removed+=area.size()-1
	_groups.clear()
	return removed


static func _combine(parent: Node3D, mat: ShaderMaterial, area: Array) -> void:
	var out := [PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedVector2Array(),PackedColorArray(),PackedInt32Array()]
	var bounds: AABB = area[0][3]
	for row: Array in area:
		var src: Array = row[1]
		var offset: int = out[0].size()
		for i in [0,1,2,4]:
			out[i].append_array(src[i])
		var flags := src[3] as PackedVector2Array
		for i in flags.size():
			flags[i].y = -1025.-float(row[2])
		out[3].append_array(flags)
		var indices := src[5] as PackedInt32Array
		for i in indices.size():
			indices[i]+=offset
		out[5].append_array(indices)
		bounds=bounds.merge(row[3])
	var mi := MeshInstance3D.new()
	mi.name="b_tree2_grove_"+str(area[0][0].name)
	mi.mesh=Data.to_mesh(out)
	mi.custom_aabb=bounds
	mi.extra_cull_margin=2.5
	# 各小格仍在着色器里准确换档。若整组都尚未到达或都已离开区间，交给引擎跳过。
	var farthest:=0.
	var closest:=INF
	for row: Array in area:
		var old:MeshInstance3D=row[0]
		var dx:=bounds.get_center().distance_to((row[3] as AABB).get_center())
		closest=minf(closest,old.visibility_range_begin-dx-1.)
		farthest=maxf(farthest,old.visibility_range_end+dx+1. if old.visibility_range_end>0. else INF)
	mi.visibility_range_begin=maxf(0.,closest)
	mi.visibility_range_end=0. if is_inf(farthest) else farthest
	mi.material_override=mat
	parent.add_child(mi)
	for row: Array in area:
		var old: MeshInstance3D = row[0]
		parent.remove_child(old)
		old.queue_free()
