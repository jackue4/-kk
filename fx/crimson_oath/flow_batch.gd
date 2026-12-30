extends MultiMeshInstance3D
## Reusable GPU ribbons or particles with reproducible per-instance phases.
var mat := ShaderMaterial.new()

func setup(parent: Node3D, label: String, shader: Shader, count: int, seed_value: int, strips := false, priority := 3) -> void:
	name = label
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var plane := QuadMesh.new()
	if strips:
		plane.subdivide_depth = 29
		plane.subdivide_width = 2
	mm.mesh = plane
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color((i+random.randf()*.73)/count,random.randf(),random.randf(),random.randf()))
	mm.custom_aabb = AABB(Vector3(-22.,-7.,-22.),Vector3(44.,40.,44.))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = shader
	mat.render_priority = priority
	material_override = mat
	visible = false
	parent.add_child(self)

func update_flow(seconds: float, strength: float, options: Dictionary) -> void:
	visible = strength > .0005
	if visible:
		mat.set_shader_parameter("clock",seconds)
		mat.set_shader_parameter("power",strength)
		for key in options:
			mat.set_shader_parameter(key,options[key])
