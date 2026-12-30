extends RefCounted
## 樱丘手机远档。只替换完整的一组屋面或地面，保留独立的投影、碰撞、灯光和店内逻辑。
## 远景组只在黑场落地一次。画面由同一份昼夜材质处理，进场前校验近景顶点与索引。

const Data := preload("res://scripts/city_machi/mc_data.gd")
const Lookup := preload("res://scripts/city_harbor/distance_mesh.gd")
const Art := preload("res://scripts/city_harbor/palette.gd")
const DISTANCE := 164.
const MARGIN := 11.
var _book: Data
var _groups: Array = []
var _expected := {}
var _found := {}
var _batches: Array[MeshInstance3D] = []
var _members: Array = []
var _nodes: Array[AABB] = []
var _eye := Vector3.INF


func prepare(content: Node, mat: ShaderMaterial) -> void:
	if not content:
		return
	var path := str(content.call("file_path","map_shibuya","data/hb_incline.bin"))
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var page := Art.fetch(content, "textures/hb_incline.png","Texture2D") as Texture2D
	if not page or not page.get_width() in [768,1024] or page.get_width()!=page.get_height():
		return
	_book=Data.new()
	if not _book.open(path):
		_book=null
		return
	mat.set_shader_parameter("hb_incline",page)
	_groups=_book.head.get("area",[])
	for group: Array in _groups:
		_expected.merge(group[1])


func accept(key: String, mi:MeshInstance3D, positions:PackedVector3Array, index:PackedInt32Array) -> void:
	if _expected.has(key) and Lookup.matches(_expected[key],positions,index):
		_found[key]=mi


func bake_in(root:Node3D, mat:ShaderMaterial, step:Callable) -> int:
	if not _book:
		return 0
	for group: Array in _groups:
		var members: Array[MeshInstance3D]=[]
		var bounds:=AABB()
		for key: String in group[1]:
			var src := _found.get(key) as MeshInstance3D
			if not src:
				break
			var box := src.transform*src.get_aabb()
			bounds = box if members.is_empty() else bounds.merge(box)
			members.append(src)
		if not members.size() or members.size()!=group[1].size():
			push_warning("[harbor] 樱丘远档未匹配，保留原网格 "+str(group[0]))
			continue
		var name := str(group[0])
		var points:=_book.block(name+".pos").to_vector3_array()
		var normal:=_book.block(name+".nrm").to_vector3_array()
		var uv:=_book.block(name+".uv").to_vector2_array()
		var aux:=_book.block(name+".aux").to_vector2_array()
		var index:=_book.block(name+".idx").to_int32_array()
		var count:=int(group[2])
		if points.size()!=count or normal.size()!=count or uv.size()!=count or aux.size()!=count or index.size()!=int(group[3]):
			push_warning("[harbor] 樱丘远档数据不全 "+name)
			continue
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=points
		a[Mesh.ARRAY_NORMAL]=normal
		a[Mesh.ARRAY_TEX_UV]=uv
		a[Mesh.ARRAY_TEX_UV2]=aux
		a[Mesh.ARRAY_INDEX]=index
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		if mesh.get_surface_count()!=1:
			continue
		var mi:=MeshInstance3D.new()
		mi.name="Vista_"+name
		mi.mesh=mesh
		mi.material_override=mat
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible=false
		root.add_child(mi)
		_batches.append(mi)
		_nodes.append(bounds.merge(mesh.get_aabb()))
		_members.append(members)
		await step.call()
	_book.close()
	_book=null
	_groups=[]
	_found.clear()
	_expected.clear()
	return _batches.size()


func update(cam: Camera3D) -> void:
	if not cam or _batches.is_empty():
		return
	var eye:=cam.global_position
	if eye.distance_squared_to(_eye)<1.:
		return
	_eye=eye
	for i in _batches.size():
		var current:=_batches[i]
		var b:=_nodes[i]
		var r:=DISTANCE + (-MARGIN if current.visible else MARGIN)
		# 正俯视比同样远的平视看到更多地面，给空中飞行留更长的清晰距离。
		var delta:=eye-eye.clamp(b.position,b.end)
		# 远处向下能看清标线与屋顶，先保留细节。近地时优先用遮挡内的简化街景。
		r+=smoothstep(18.,56.,absf(delta.y))*33.
		delta.y*=.465
		var away:=delta.length_squared()>r*r
		if away==current.visible:
			continue
		for item: MeshInstance3D in _members[i]:
			item.visible=not away
		current.visible=away
