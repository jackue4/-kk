extends RefCounted
## 每类只提交一批近处软接触影，实例跟随原有可见性筛选。离开地图时跟随父节点释放。
static func batch(root: Node3D, count: int, lite: bool, people: bool, street: bool = false) -> MultiMeshInstance3D:
	var content := root.get_node_or_null("/root/Content")
	if content == null or not bool(content.call("is_ready", "map_shibuya")):
		return null
	var shader := content.call("load_res", "map_shibuya", "shaders/hb_tread.gdshader", "Shader") as Shader
	if shader == null:
		return null
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lite", lite)
	mat.set_shader_parameter("walker", people)
	mat.set_shader_parameter("street", street)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.use_custom_data = street
	mm.instance_count = count
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.name = "Contact"
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inst)
	return inst
