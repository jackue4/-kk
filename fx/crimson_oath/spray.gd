extends MultiMeshInstance3D
## Deterministic mesh particles. No fixed-step warmup is needed for slow motion or seeking.
const TORRENT = preload("shaders/torrent.gdshader")
const SPARK = preload("shaders/spark.gdshader")
const STONE = preload("shaders/stone.gdshader")
var mat: ShaderMaterial
var end_time: float
var start_time: float

func setup(rng: RandomNumberGenerator, count: int, kind: int, start: float, spread: float, life: float,
		radius: float, lift: float, gravity: float, scale_m: float, stretch: float = 1.0, travel := 0.0) -> void:
	start_time = start
	end_time = start + spread + life
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	if kind == 3:
		mm.mesh = _rock()
	else:
		mm.mesh = QuadMesh.new()
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	mm.custom_aabb = AABB(Vector3(-35, -15, -40), Vector3(70, 60, 80))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat = ShaderMaterial.new()
	mat.shader = STONE if kind == 3 else (TORRENT if kind == 6 else SPARK)
	mat.render_priority = 5 if kind == 3 else 7
	if kind != 6:
		mat.set_shader_parameter("kind",kind)
		mat.set_shader_parameter("timing",Vector2(spread, life))
		mat.set_shader_parameter("motion",Vector4(radius, lift, gravity, travel))
		mat.set_shader_parameter("size_m",Vector2(scale_m, stretch))
	material_override = mat

func sample_at(t: float, intensity := 1.0) -> void:
	visible = t >= start_time and t < end_time and intensity > 0.0001
	if visible:
		mat.set_shader_parameter("elapsed",t-start_time)
		mat.set_shader_parameter("intensity",intensity)

static func _rock() -> ArrayMesh:
	var points := PackedVector3Array([
		Vector3(-.39,.63,-.23),Vector3(.7,.32,-.42),Vector3(.36,.31,.39),Vector3(-.42,.54,.25),
		Vector3(-.57,-.29,-.47),Vector3(.19,-.56,-.31),Vector3(.27,-.21,.31),Vector3(-.33,-.44,.37)])
	var flat := PackedVector3Array()
	for i in [0,1,2,2,3,0,4,7,6,6,5,4,0,4,5,5,1,0,1,5,6,6,2,1,2,6,7,7,3,2,3,7,4,4,0,3]:
		flat.append(points[i])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = flat
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh
