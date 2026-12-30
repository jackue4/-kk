extends Node3D
## Common clock for the independently usable effect scenes.
signal finished

@export var autoplay := true
@export var repeat := false
@export_range(0.05, 4.0, 0.01) var speed := 1.0
@export_range(0.0, 3.0, 0.01) var energy := 1.0
@export var random_seed := 1729
## Light energy on nearby lit 3D materials. Zero disables the local light.
@export_range(0.0, 2.0, 0.01) var light_strength := 1.0
## 接入时加的：粒子数量和笔画段数打几折（手机、旁人的用小一点）
@export var detail := 1.0
## 接入时加的：真要显示了才建，省得起手那一帧把后面几秒的东西全建出来
@export var lazy := false
var built := false
var local_light: OmniLight3D
var elapsed := 0.0
var playing := false
var duration := 8.2
var rng := RandomNumberGenerator.new()

const FlowBatch = preload("flow_batch.gd")
const JETS = preload("shaders/jets.gdshader")
const HAZE = preload("shaders/haze.gdshader")
const FLARE = preload("shaders/flare.gdshader")
const RIPPLE = preload("shaders/ripple.gdshader")
const BLADE = preload("shaders/blade.gdshader")

func illuminate(at: Vector3, brightness: float, radius: float, white := 0.0) -> void:
	if not local_light:
		local_light = OmniLight3D.new()
		local_light.name = "ReflectedLight"
		local_light.shadow_enabled = false
		local_light.light_indirect_energy = 0.
		local_light.omni_attenuation = 1.65
		add_child(local_light)
	local_light.visible = light_strength > .001 and brightness > .001
	if not local_light.visible:
		return
	var k := global_transform.basis.get_scale().abs().x
	local_light.position = at
	local_light.light_color = Color(1.,.066,.22).lerp(Color(1.,.68,.93),clampf(white,0.,1.))
	local_light.light_energy = brightness * energy * light_strength * pow(k,1.65)
	local_light.omni_range = radius*k

func _ready() -> void:
	if not lazy:
		prepare()
	stop()
	if autoplay:
		play()

func prepare() -> void:
	if built:
		return
	built = true
	rng.seed = random_seed
	_build()
	if not sprays.is_empty():
		illuminate(Vector3.ZERO,0.,1.)

func _build() -> void:
	pass

func _sample(_time: float) -> void:
	pass

func play(from := 0.0) -> void:
	playing = true
	sample_at(from)

func stop() -> void:
	playing = false
	visible = false
	elapsed = 0.0

func sample_at(seconds: float) -> void:
	elapsed = seconds
	visible = seconds >= 0.0 and seconds < duration and energy > 0.0001
	if visible:
		prepare()
		_sample(seconds)

func _process(delta: float) -> void:
	if not playing:
		return
	var next := elapsed + delta * speed
	if next < duration:
		sample_at(next)
		return
	if repeat:
		sample_at(fmod(next, duration))
	else:
		stop()
	finished.emit()

# Each mesh has its own material, so simultaneous casts are isolated.
func sheet(label: String, shader: Shader, facing := 0, priority := 0, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 32.0
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	mat.set_shader_parameter("facing", facing)
	node.material_override = mat
	parent.add_child(node)
	return node

func paint(plane: MeshInstance3D, pos: Vector3, size: Vector2, t: float, strength: float, params := Vector4.ZERO) -> void:
	plane.visible = strength * energy > 0.0005 and size.x > 0.0 and size.y > 0.0
	if not plane.visible:
		return
	plane.position = pos
	var mat := plane.material_override as ShaderMaterial
	mat.set_shader_parameter("extent", size)
	mat.set_shader_parameter("clock", t)
	mat.set_shader_parameter("power", strength * energy)
	mat.set_shader_parameter("ctrl", params)

static func rise(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)

static func window(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

static func impulse(t: float, at: float, attack: float, decay: float) -> float:
	var dt := t - at
	return 0.0 if dt <= 0.0 else smoothstep(0.0, attack, dt) * exp(-maxf(0.0, dt - attack) / decay)

static func out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)

const Spray = preload("spray.gd")
const Brush = preload("brush.gd")
const BLOOM = preload("shaders/bloom.gdshader")
const IMPACT = preload("shaders/impact.gdshader")
var sprays: Array[Spray] = []

func spray(label: String, kind: int, count: int, start: float, spread: float, life: float,
		radius: float, lift: float, gravity: float, width: float, stretch := 1.0, travel := 0.0) -> Spray:
	var cloud := Spray.new()
	cloud.name = label
	add_child(cloud)
	cloud.setup(rng, maxi(4,int(count*detail)), kind, start, spread, life, radius, lift, gravity, width, stretch, travel)
	sprays.append(cloud)
	return cloud

func particles(t: float, strength := 1.0) -> void:
	for cloud in sprays:
		cloud.sample_at(t, strength * energy)

func brush(label: String) -> Brush:
	var pen := Brush.new()
	pen.name = label
	pen.detail = detail
	add_child(pen)
	return pen
