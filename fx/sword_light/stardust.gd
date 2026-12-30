extends MultiMeshInstance3D
## One instanced pass for independent glints, speed lines and tumbling splinters.
const DUST_SHADER = preload("stardust.gdshader")
const CAPACITY := 480
var used := 0
var power := 1.0
var high_water := 0

func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-45.,-36.,-36.),Vector3(90.,72.,72.))
	var mat := ShaderMaterial.new()
	mat.shader = DUST_SHADER
	mat.render_priority = 10
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func begin(gain: float) -> void:
	used = 0
	power = gain

func finish() -> void:
	multimesh.visible_instance_count = used
	high_water = maxi(high_water,used)
	visible = used > 0

func spark(k: int, p: Vector3, extent: Vector2, rgb: Color, gain: float, rot := 0.0, basis3d := Basis.IDENTITY) -> void:
	if gain*power < .00005 or extent.x < .0001 or extent.y < .0001: return
	if used >= CAPACITY:
		push_error("SwordLight burst exceeded its budget")
		return
	var axes := basis3d.scaled_local(Vector3(extent.x,extent.y,1.))
	multimesh.set_instance_transform(used,Transform3D(axes,p))
	multimesh.set_instance_color(used,rgb)
	multimesh.set_instance_custom_data(used,Color(k,rot,gain*power,0.))
	used+=1

static func rnd(i: int, lane: int) -> float:
	return fposmod(sin((i+7.321)*97.173+(lane+2.2)*33.718)*35463.6,1.)
