extends Node3D
## 樱丘春日。只重绑主街沿线的 MC 分格。没有新实体或地形，原可见范围和遮挡查询仍由 MC 管。
const McData := preload("res://scripts/city_machi/mc_data.gd")
const SURFACE := preload("res://shaders/haru/surface.gdshader")
const CANOPY := preload("res://shaders/haru/canopy.gdshader")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const Quality := preload("res://scripts/quality.gd")
const PACK := "map_shibuya"
const REGION := AABB(Vector3(-32,-12,255),Vector3(125,100,203))

var _level: Node
var _env: Environment
var _sun: DirectionalLight3D
var _mobile := false
var _kit: RefCounted
var _surf: ShaderMaterial
var _leaf: ShaderMaterial
var _sky: ShaderMaterial
var _prev_day := 0.0
var _prev_night := -1.0
var _prev_rain := -1.0
var _active := false
var _saved := {}
var _slice := false
var _t := 0

func _step() -> void:
	if _slice and Time.get_ticks_usec() - _t > 5500:
		await get_tree().process_frame
		_t = Time.get_ticks_usec()

func _fork(src: ShaderMaterial, sh: Shader, keys: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	for k: String in keys:
		var v: Variant = src.get_shader_parameter(k)
		if v != null:
			m.set_shader_parameter(k,v)
	return m

func setup(mc: Node3D, sliced: bool) -> void:
	set_process(false)
	_slice = sliced
	_t = Time.get_ticks_usec()
	_level = get_parent()
	_mobile = bool(mc.get("mobile"))
	_kit = mc.get("kit")
	var content := get_node("/root/Content")
	# 建筑及树干共用全城 PBR，街道遮阴沿用按原坐标烘焙的遮罩。
	var field_tex := CityArt.fetch(content,"textures/hb_spring.webp","Texture2D") as Texture2D
	if field_tex == null:
		push_warning("[haru] 樱丘街道遮罩未挂载")
		return
	await _step()
	_env = _level.get("env")
	_sun = _level.get("sun")
	_sky = _env.sky.sky_material
	var sky_map := CityArt.fetch(content,"textures/hb_air.png","Texture2D") as Texture2D
	var old: ShaderMaterial = _kit.get("surf")
	var green: ShaderMaterial = _kit.get("leaf")
	_surf = _fork(old,SURFACE,["surf","hb_book","hb_stock","hb_machi","hb_center","hb_center_on","hb_rain","petal","srgb_in","alb","glow","night"])
	_leaf = _fork(green,CANOPY,["hb_tree","srgb_in","alb","sway","puff","edge_k","trans_k"])
	_surf.set_shader_parameter("street_map",field_tex)
	_leaf.set_shader_parameter("street_map",field_tex)
	_surf.set_shader_parameter("sky_map",sky_map)
	_surf.set_shader_parameter("shop_map",CityArt.fetch(content,"textures/hb_walk_shop.webp","Texture2D"))
	var count := 0
	for geo in mc.get_children():
		# 远景已经包含烘焙的街面和店铺，187、188 层不属于春日路标。
		if str(geo.name).begins_with("Vista_"):
			continue
		if geo is GeometryInstance3D and REGION.intersects(geo.global_transform * geo.get_aabb()):
			if geo.material_override == old:
				geo.material_override = _surf
			elif geo.material_override == green:
				geo.material_override = _leaf
			else:
				continue
			count += 1
	await _step()
	var dress := McData.new()
	if dress.open(content.call("file_path", PACK,"data/haru_dress.bin")):
		for part: Dictionary in dress.head["parts"]:
			if bool(part["mobile"]) != _mobile:
				continue
			var geo := MeshInstance3D.new()
			geo.mesh = McData.to_mesh(dress.mesh_tables(part["key"]))
			geo.material_override = _leaf if part["leaf"] else _surf
			geo.visibility_range_end = float(part["far"])
			geo.visibility_range_end_margin = 7.0
			if _mobile:
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(geo)
			await _step()
		dress.close()
	process_priority = 12
	set_process(true)
	print("[haru] ready cells=",count," parts=",get_child_count()," mobile=",_mobile)
	if sliced and not DisplayServer.get_name() == "headless":
		await _warm_materials()

# 与 DK 预热相同，在进图黑幕内使用实际顶点格式，覆盖合批几何和带实例色的树木。
# 在设置日光之前完成，避免强制切换关卡时辰或编辑摄像机。
func _warm_materials() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var p := PackedVector3Array([Vector3(-0.02,-0.02,0),Vector3(0,0.02,0),Vector3(0.02,-0.02,0)])
	var uv := PackedVector2Array([Vector2.ZERO,Vector2(0.5,1),Vector2.RIGHT])
	var mesh := McData.to_mesh([p,PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK]),uv,
		PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]),PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE]),PackedInt32Array([0,1,2])])
	for material: ShaderMaterial in [_surf,_leaf]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = material
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(0.08,0,0)))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = material
		mi.add_child(inst)
		add_child(mi)
		mi.global_transform = camera.global_transform.translated_local(Vector3(0,0,-4.0))
		await get_tree().process_frame
		mi.queue_free()

func _quality(on: bool) -> void:
	_active = on
	if _mobile or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var vp := get_viewport()
	if on:
		_saved = {"aa":vp.screen_space_aa,"blur":_sun.shadow_blur,
			"ao":_env.ssao_enabled,"radius":_env.ssao_radius,"strength":_env.ssao_intensity,"power":_env.ssao_power}
		if vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED and vp.msaa_3d == Viewport.MSAA_DISABLED:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		_sun.shadow_blur = 0.84
		_env.ssao_radius = 1.16
		_env.ssao_intensity = 1.0
		_env.ssao_power = 1.28
		_env.ssao_enabled = bool(Quality.value("ssao", true))
	else:
		vp.screen_space_aa = _saved.aa
		_sun.shadow_blur = _saved.blur
		_env.ssao_enabled = bool(_saved.ao) and bool(Quality.value("ssao", true))
		_env.ssao_radius = _saved.radius
		_env.ssao_intensity = _saved.strength
		_env.ssao_power = _saved.power

func _exit_tree() -> void:
	if _active and is_instance_valid(_sun):
		_quality(false)

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var p := cam.global_position
	var x := 3.0+54.0*(1.0-smoothstep(258.0,385.0,p.z))
	var margin := maxf(absf(x-p.x)-25.0,maxf(absf(355.0-p.z)-90.0,absf(p.y-7.0)-28.0))
	var near := margin < (53.0 if _active else 41.0)
	if near != _active:
		_quality(near)
	var wet := float(_kit.get("rain"))
	if wet != _prev_rain:
		_surf.set_shader_parameter("hb_rain",wet)
		_prev_rain=wet
	var night := float(_kit.get("night"))
	if night != _prev_night:
		_prev_night = night
		_surf.set_shader_parameter("night",night)
		_surf.set_shader_parameter("glow",(_kit.get("surf") as ShaderMaterial).get_shader_parameter("glow"))
	if near:
		_leaf.set_shader_parameter("see_p",(_kit.get("leaf") as ShaderMaterial).get_shader_parameter("see_p"))
	var day := 0.0
	var mood: Node = _level.get("_mood")
	if near and mood:
		var h := float(mood.get("hour"))
		day = (1.0-smoothstep(0.0,38.0,margin))*smoothstep(6.7,9.0,h)*(1.0-smoothstep(16.0,18.1,h))
		day *= (1.0-night)*(1.0-float(mood.get("_boss_k")))*float(mood.get("light_k"))
		if str(mood.get("mood")) in ["rain","night","dusk","dawn"]:
			day = 0.0
	day = snappedf(day,0.01)
	if day != _prev_day:
		_prev_day = day
		_level.set("haru_day",day)
		_level.set("_cel_values",{})
		_level.set("_cel_sig","")
		_sky.set_shader_parameter("haru_day",day)
		_level.call("_cel_lines")
