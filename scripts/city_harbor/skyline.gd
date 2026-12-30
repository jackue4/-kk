extends Node3D
## 远岸真实楼高和地形按水平分区。整块转到镜头后方或位于近景内才跳过。
## 远景顶点沿相机射线压到裁剪面内，保留视差。对俯视和街景采用同一组坐标。

const PACK := "map_shibuya"
const CityArt := preload("res://scripts/city_harbor/palette.gd")
var mat: ShaderMaterial
var near_limit := 665.
var _sections: Array[MeshInstance3D] = []
var _bounds: Array[AABB] = []
var _exterior := PackedByteArray()
var _far := 0.
var _cut := 630.
var _pose := Transform3D.IDENTITY
var _tan := Vector2.ZERO
var _sun: DirectionalLight3D
var _street: ShaderMaterial
var _leaf: ShaderMaterial
var _foliage: MultiMeshInstance3D
var _city_trees: MultiMeshInstance3D
var _city_leaf: ShaderMaterial
var _start := 400.0


func setup(lv:Node, content:Node, city:ShaderMaterial) -> bool:
	name="Skyline"
	_street=city
	_sun=lv.get("sun") as DirectionalLight3D
	mat=ShaderMaterial.new()
	mat.shader=content.call("load_res",PACK,"shaders/hb_skyline.gdshader","Shader")
	if mat.shader==null:
		push_error("[harbor] 缺少远岸材质")
		return false
	for slot in ["zones","grain","bounce_map"]:
		mat.set_shader_parameter(slot,city.get_shader_parameter(slot))
	var crowns:=CityArt.fetch(content,"textures/hb_grove.png","Texture2D") as Texture2D
	if crowns==null:
		push_error("[harbor] 缺少林冠贴图")
		return false
	mat.set_shader_parameter("grove",crowns)
	_leaf=ShaderMaterial.new()
	_leaf.shader=content.call("load_res",PACK,"shaders/hb_canopy.gdshader","Shader")
	if _leaf.shader==null:
		push_error("[harbor] 缺少远景树冠材质")
		return false
	_leaf.set_shader_parameter("grove",crowns)
	var boulevard:=lv.get("boulevard") as Node
	if bool(lv.get("mobile")) and boulevard:
		var props:Node=(lv.get("world") as Node).get("props")
		var row:MultiMesh=props.call("tree_vista") if props else null
		if row:
			_city_leaf=_leaf.duplicate() as ShaderMaterial
			boulevard.call("mount_vista",_city_leaf)
			_city_trees=MultiMeshInstance3D.new()
			_city_trees.name="AvenueCrowns"
			_city_trees.multimesh=row
			_city_trees.material_override=_city_leaf
			_city_trees.visible=false
			_city_trees.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_city_trees)
	var cam:=get_viewport().get_camera_3d()
	_radius(cam.far if cam else 700.)
	return true


## Share the packed transforms with the near foliage. No GDScript sorting or
## per-frame instance writes. Only the active bay and high flights see this layer.
func treeline(poses: PackedFloat32Array, first: float) -> void:
	_start=first
	_leaf.set_shader_parameter("horizon",Vector2(first,_far))
	var trees := MultiMesh.new()
	trees.transform_format=MultiMesh.TRANSFORM_3D
	trees.mesh=QuadMesh.new()
	trees.instance_count=poses.size()/12
	trees.buffer=poses
	trees.custom_aabb=AABB(Vector3(-288.,0.,1232.),Vector3(2288.,146.,768.))
	_foliage=MultiMeshInstance3D.new()
	_foliage.name="FarZelkova"
	_foliage.multimesh=trees
	_foliage.material_override=_leaf
	_foliage.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foliage.extra_cull_margin=2048.
	add_child(_foliage)
	_tan=Vector2.ZERO


func section(mi:MeshInstance3D, outside:=false) -> void:
	mi.material_override=mat
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_sections.append(mi)
	var bounds := mi.custom_aabb if mi.custom_aabb.has_volume() else mi.get_aabb()
	_bounds.append((mi.global_transform*bounds).grow(2.))
	_exterior.append(1 if outside else 0)
	mi.extra_cull_margin=16384. if outside else 8192.
	_tan=Vector2.ZERO


func range_for(view_m:float) -> float:
	if not is_equal_approx(view_m,_far):
		_radius(view_m)
		_tan=Vector2.ZERO
	return near_limit


func _radius(view_m:float) -> void:
	_far=view_m
	_cut=minf(1280.,view_m*.928)
	mat.set_shader_parameter("range_m",_far)
	mat.set_shader_parameter("start_m",_cut)
	_leaf.set_shader_parameter("horizon",Vector2(_start,_far))
	if _city_leaf:
		_city_leaf.set_shader_parameter("horizon",Vector2(400.,_far))
	# 允许相机在两次近景查询间最多移动 24 米。
	near_limit=_cut+25.


func light(k:float,haze:Color,lit:Color,shade:Color) -> void:
	for surface:ShaderMaterial in [mat,_leaf,_city_leaf]:
		if not surface:
			continue
		surface.set_shader_parameter("night",k)
		surface.set_shader_parameter("mist",Vector3(haze.r,haze.g,haze.b))
		surface.set_shader_parameter("lit",Vector3(lit.r,lit.g,lit.b))
		surface.set_shader_parameter("shade",Vector3(shade.r,shade.g,shade.b))
	if is_instance_valid(_sun):
		var solar:=_sun.global_basis.z.normalized()
		mat.set_shader_parameter("sun_dir",solar)
		_leaf.set_shader_parameter("sun_dir",solar)
		if _city_leaf:
			_city_leaf.set_shader_parameter("sun_dir",solar)
		_street.set_shader_parameter("solar_beam",Vector4(solar.x,solar.y,solar.z,_sun.directional_shadow_max_distance))


func _process(_dt:float) -> void:
	var camera:=get_viewport().get_camera_3d()
	if camera==null or not mat:
		return
	var size:=get_viewport().get_visible_rect().size
	var lens:=Vector2(camera.fov,size.aspect())
	var pose:=camera.global_transform
	if is_equal_approx(_far,camera.far) and _pose==pose and _tan==lens:
		return
	_pose=pose
	_tan=lens
	if not is_equal_approx(_far,camera.far):
		_radius(camera.far)
	var eye:=pose.origin
	var planes:=camera.get_frustum()
	if _city_trees:
		var flyover:=eye.y>36. and absf(eye.x)<2100. and absf(eye.z)<2100.
		if _city_trees.visible!=flyover:
			_city_trees.visible=flyover
	if _foliage:
		var bay:=_foliage.multimesh.custom_aabb
		# Towers in the centre hide the entire opposite shore from ground level.
		var fly:=eye.y>70. and eye.z> -584.
		var show:=fly or (eye.z>720. and eye.z<2480.)
		if show and camera.projection==Camera3D.PROJECTION_PERSPECTIVE:
			for j in range(2,planes.size()):
				if planes[j].distance_to(bay.get_center())>planes[j].normal.abs().dot(bay.size)*.5:
					show=false
					break
		if _foliage.visible!=show:
			_foliage.visible=show
	for i in _sections.size():
		var box:=_bounds[i]
		var visible_part:=true
		# 上、下、左、右四个面经过观察点，沿射线压缩后仍在同一侧。
		if camera.projection==Camera3D.PROJECTION_PERSPECTIVE:
			for j in range(2,planes.size()):
				var plane:Plane=planes[j]
				if plane.distance_to(box.get_center())>plane.normal.abs().dot(box.size)*.5+1.:
					visible_part=false
					break
		if visible_part and _exterior[i]==0:
			var corner:=(eye-box.get_center()).abs()+box.size*.5
			visible_part=corner.length_squared()>_cut*_cut
		if _sections[i].visible!=visible_part:
			_sections[i].visible=visible_part
