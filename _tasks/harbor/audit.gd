extends RefCounted
## Local diagnostic. Keep per-instance and AABB estimates separate from Godot draw counters.
var _planes: Array[Plane]
var _cam: Camera3D
var _fh: FileAccess


func _on_screen(b: AABB) -> bool:
	for p: Plane in _planes:
		if p.distance_to(b.get_center()) > p.normal.abs().dot(b.size)*0.5:
			return false
	return true


func _is_pair(gg: GeometryInstance3D) -> void:
	var multimesh := gg as MultiMeshInstance3D
	var mesh3 := gg as MeshInstance3D
	if not (multimesh or mesh3):
		return
	var mm := multimesh.multimesh if multimesh else null
	var mesh: Mesh = mm.mesh if mm else (mesh3.mesh if mesh3 else null)
	if mesh == null:
		return
	var xf := gg.global_transform
	var box := gg.custom_aabb
	if box.size.is_zero_approx():
		box = gg.get_aabb()
	box = xf*box.grow(gg.extra_cull_margin)
	if not _on_screen(box):
		return
	var d := box.get_center().distance_to(_cam.global_position)
	if gg.visibility_range_end > 0. and gg.visibility_range_end < d:
		return
	if gg.visibility_range_begin > d:
		return
	var total := 0
	if mesh is ArrayMesh:
		var obj := mesh as ArrayMesh
		for i in obj.get_surface_count():
			total += maxi(obj.surface_get_array_index_len(i),obj.surface_get_array_len(i)) / 3
	else:
		total = mesh.get_faces().size()/3
	var count := 1
	var active := 1
	var seen := 1
	var near := d
	var within := [0,0,0,0,0]
	if mm:
		count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		active = 0
		seen = 0
		near = 1e6
		if mm.transform_format==MultiMesh.TRANSFORM_2D:
			# Shader-positioned particles cannot be located by a Transform3D.
			# Count all submitted instances as an upper bound, leave depth buckets blank.
			active=count
			seen=count
			near=d
		for i in (count if mm.transform_format==MultiMesh.TRANSFORM_3D else 0):
			var pose := xf*mm.get_instance_transform(i)
			if pose.basis.x.length_squared() < 1e-10:
				continue
			active += 1
			var hit := pose*mesh.get_aabb()
			if not _on_screen(hit):
				continue
			seen += 1
			var depth := hit.get_center().distance_to(_cam.global_position)
			near = minf(depth,near)
			within[0 if depth<26. else (1 if depth<64. else (2 if depth<140. else (3 if depth<280. else 4)))] += 1
	if count < 1:
		return
	var path := str(gg.get_path())
	var mat := gg.material_override
	if not mat and mesh.get_surface_count()>0:
		mat = mesh.surface_get_material(0)
	var sh := ""
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
		sh=(mat as ShaderMaterial).shader.resource_path.get_file()
	_fh.store_csv_line(PackedStringArray([path,sh,str(count),str(active),str(seen),str(total),str(total*count),str(total*seen),str(int(near)),str(int(d)),str(gg.cast_shadow),str(within)]))


func run(lv: Node, cam: Camera3D, tag: String) -> void:
	_cam = cam
	_planes = cam.get_frustum()
	_fh = FileAccess.open("res://_shots/"+tag+".csv",FileAccess.WRITE)
	_fh.store_line("node,shader,count,active,seen,tris,sent,visible,near,range,cast,buckets")
	for obj: Node in lv.find_children("*","GeometryInstance3D",true,false):
		var gg := obj as GeometryInstance3D
		if gg and gg.is_visible_in_tree() and (gg.layers & cam.cull_mask)!=0:
			_is_pair(gg)
	_fh.close()


func materials(lv: Node, tag: String) -> void:
	var mats := {}
	var refs := {}
	for obj: Node in lv.find_children("*","GeometryInstance3D",true,false):
		var gg := obj as GeometryInstance3D
		var used: Array = []
		if gg.material_override != null:
			used.append(gg.material_override)
		elif gg is MeshInstance3D and (gg as MeshInstance3D).mesh != null:
			var single := gg as MeshInstance3D
			for i in single.mesh.get_surface_count():
				used.append(single.get_active_material(i))
		elif gg is MultiMeshInstance3D:
			var mm := (gg as MultiMeshInstance3D).multimesh
			if mm and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					used.append(mm.mesh.surface_get_material(i))
		for layer: Material in used:
			_inventory(layer,str(lv.get_path_to(gg)),mats,refs)
			if layer!=null and layer.next_pass!=null:
				_inventory(layer.next_pass,str(lv.get_path_to(gg))+"/next_pass",mats,refs)
		if gg.material_overlay!=null:
			_inventory(gg.material_overlay,str(lv.get_path_to(gg))+"/overlay",mats,refs)
	var env: Environment=lv.get("env")
	if env and env.sky:
		_inventory(env.sky.sky_material,"Environment/Sky",mats,refs)
	var chart := _outer_map(lv)
	var fd := FileAccess.open("res://_shots/"+tag+"_materials.json",FileAccess.WRITE)
	fd.store_string(JSON.stringify({"textures":refs,"materials":mats.values(),"minimap":chart}," "))
	fd.close()
	print("[survey] ",mats.size()," unique materials, ",refs.size()," textures in scene (including dormant)")


func _outer_map(lv: Node) -> Dictionary:
	if lv.get("raid")==null:
		return {"status":"no_raid"}
	var sheet: RefCounted = preload("res://scripts/worldmap/map_host.gd").current.sheet
	if not sheet.ready:
		push_error("[survey] 地图底图没载好 "+str(sheet.why))
		return {"status":"failed"}
	return {"status":"ok","tiles":sheet.tiles.size(),"span":[sheet.rect.size.x,sheet.rect.size.y]}


func _inventory(layer: Material, label: String, mats: Dictionary, refs: Dictionary) -> void:
	if layer is BaseMaterial3D:
		var base := layer as BaseMaterial3D
		if mats.has(layer.get_instance_id()):
			mats[layer.get_instance_id()]["count"]+=1
			return
		var plain := {"shader":base.get_class(),"where":label,"count":1,"textures":{},"enabled":{}}
		mats[layer.get_instance_id()]=plain
		for i in BaseMaterial3D.TEXTURE_MAX:
			var tex := base.get_texture(i)
			if tex==null:
				continue
			var name_id:=str(tex.get_instance_id())
			refs[name_id]={"name":tex.resource_path,"type":tex.get_class(),"dims":[tex.get_width(),tex.get_height(),1]}
			plain.textures[str(i)]=name_id
		return
	if not (layer is ShaderMaterial):
		return
	var mat := layer as ShaderMaterial
	if mat.shader == null:
		return
	var id := mat.get_instance_id()
	if mats.has(id):
		mats[id]["count"]+=1
		return
	var key := mat.shader.resource_path
	if key=="":
		key="@"+mat.shader.code.md5_text().substr(0,9)
	var item := {"shader":key,"where":label,"count":1,"textures":{},"enabled":{}}
	mats[id]=item
	for desc: Dictionary in mat.shader.get_shader_uniform_list():
		var param := str(desc.name)
		var value: Variant = mat.get_shader_parameter(param)
		if param.ends_with("_on") or param=="hb_stock":
			item.enabled[param]=value
		if typeof(value)!=TYPE_OBJECT or value==null or not (value is Texture):
			continue
		var pic := value as Texture
		var rid := str(pic.get_instance_id())
		var dims := []
		if pic is TextureLayered:
			var planes := pic as TextureLayered
			dims=[planes.get_width(),planes.get_height(),planes.get_layers()]
		elif pic is Texture2D:
			dims=[(pic as Texture2D).get_width(),(pic as Texture2D).get_height(),1]
		item.textures[param]=rid
		refs[rid]={"name":pic.resource_path,"type":pic.get_class(),"dims":dims}
