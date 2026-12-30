extends Node3D
## Reusable 3D cast. Put the origin on the ground and aim local -Z down the cut.
## The built-in clock emits gameplay hooks. sample_at() is deterministic and silent.
signal launched
signal swept(from_world: Vector3, to_world: Vector3)
signal impacted(point_world: Vector3)
signal finished

const Geo = preload("geometry.gd")
const EYE = preload("shaders/eye.gdshader")
const BLADE = preload("shaders/blade.gdshader")
const STREAM = preload("shaders/stream.gdshader")
const RINGS = preload("shaders/rings.gdshader")
const REFRACT = preload("shaders/refraction.gdshader")
const FISSURE = preload("shaders/fissure.gdshader")
const ROCK = preload("shaders/rock.gdshader")
const SMOKE = preload("shaders/smoke.gdshader")
const TUNNEL = preload("shaders/tunnel.gdshader")
const TENDRILS = preload("shaders/tendrils.gdshader")
const CINDERS = preload("shaders/cinders.gdshader")
const ERUPTION = preload("shaders/eruption.gdshader")
const WASH = preload("shaders/wash.gdshader")
const PIERCE = preload("shaders/pierce.gdshader")
const AFTERMATH := 2.36

@export_group("Flight")
## Distance along local -Z. All measurements use unscaled local units.
@export_range(1.0, 120.0, 0.1, "or_greater") var reach := 27.0
@export_range(0.0, 4.0, 0.01) var charge_time := 0.78
@export_range(0.1, 8.0, 0.01, "or_greater") var flight_time := 0.64
## Share of the fifth-power term. Higher values concentrate the dash near impact.
@export_range(0.0, 0.93, 0.01) var burst_weight := 0.67
@export_range(0.5, 32.0, 0.1) var blade_height := 8.0
@export_group("Layers")
@export_range(0.0, 4.0, 0.01) var energy := 1.0
@export_color_no_alpha var pigment := Color("ff0c1b")
@export_range(0.0, 2.0, 0.01) var distortion := 1.0
@export_range(0.0, 2.0, 0.01) var wake_strength := 1.0
@export_range(0.0, 3.0, 0.01) var light_strength := 1.0
## Ground marks, rubble and dust assume a flat local XZ plane at y = 0.
@export var ground_enabled := true
@export var debris_enabled := true
## Disable on projects where the airborne chips don't need real-time shadows.
@export var debris_shadows := true
## Set this before adding the instance to the scene tree.
@export var random_seed := 283
## Share of the particles to build. Set this before adding the instance to the scene tree.
@export_range(0.05, 1.0, 0.01) var detail := 1.0
## Layers that are never drawn (weak phones).
var hush: Array[StringName] = []
@export_group("Playback")
@export var autoplay := true
@export var repeat := false
@export_range(0.0, 4.0, 0.01) var speed := 1.0

var elapsed := 0.0
var playing := false
var impact_time: float:
	get: return maxf(charge_time, 0.0) + maxf(flight_time, 0.01)
var duration: float:
	get: return impact_time + AFTERMATH

var _rng := RandomNumberGenerator.new()
var _layers: Dictionary[StringName, GeometryInstance3D] = {}
var _space := Node3D.new()
var _head := Node3D.new()
var _origin := Node3D.new()
var _end := Node3D.new()
var _light := OmniLight3D.new()
var _timeline := Vector4.ZERO
var _appearance := Vector4.ONE
var _last_range := -1.0
var _last_burst := -1.0
var _serial := 0

func _ready() -> void:
	_rng.seed = random_seed
	_space.name = "Path"
	add_child(_space)
	_head.name = "Edge"
	_space.add_child(_head)
	_origin.name = "Release"
	_space.add_child(_origin)
	_end.name = "Impact"
	_space.add_child(_end)
	_light.name = "ReflectedLight"
	_light.shadow_enabled = false
	_light.light_indirect_energy = 0.0
	_light.omni_attenuation = 1.42
	_space.add_child(_light)
	_mesh(_head,&"VelocityWake",WASH,5,66,53,2)
	_mesh(_end,&"ThroughCut",PIERCE,21,1,1).set_shader_parameter("length_m",8.35)
	_mesh(_head, &"Crescent", BLADE, 14, 124, 14, 3)
	_mesh(_head, &"Silk", STREAM, 8, 93, 5, 14)
	_mesh(_head, &"Iris", EYE, 18, 1, 1)
	_mesh(_head,&"Vapor",ERUPTION,6,1,1).set_shader_parameter("kind",0)
	_mesh(_origin,&"ExitFlare",ERUPTION,7,1,1).set_shader_parameter("kind",1)
	_mesh(_end,&"ImpactFlare",ERUPTION,13,1,1).set_shader_parameter("kind",2)
	_mesh(_space,&"Cyclone",TUNNEL,2,88,54)
	_mesh(_head,&"Convergence",TENDRILS,10,64,1,25).set_shader_parameter("kind",0)
	_mesh(_head,&"Filaments",TENDRILS,11,56,1,36).set_shader_parameter("kind",1)
	_cloud(_head,&"Ink",CINDERS,16,216).set_shader_parameter("kind",0)
	_cloud(_head,&"Streaks",CINDERS,17,182).set_shader_parameter("kind",1)
	_cloud(_origin,&"LaunchSparks",CINDERS,19,167).set_shader_parameter("kind",2)
	_cloud(_end,&"ImpactSparks",CINDERS,19,264).set_shader_parameter("kind",3)
	_shell(_head, "Bow", 0)
	_shell(_space, "Wake", 1)
	_shell(_origin, "Recoil", 2)
	_shell(_end, "Rupture", 2)
	_mesh(_space,&"Fault",FISSURE,-24,1,1)
	_cloud(_space,&"RaisedLip",ROCK,0,194,true).set_shader_parameter("kind",0)
	_cloud(_space,&"Chips",ROCK,0,309,true).set_shader_parameter("kind",1)
	_cloud(_space,&"BlastRocks",ROCK,0,108,true).set_shader_parameter("kind",2)
	_cloud(_space,&"Dust",SMOKE,1,142).set_shader_parameter("kind",0)
	_cloud(_space,&"BlastDust",SMOKE,1,44).set_shader_parameter("kind",1)
	stop()
	if autoplay:
		play()

func _material(parent: Node3D, part: GeometryInstance3D, label: StringName, shader: Shader, priority: int) -> ShaderMaterial:
	part.name = label
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	part.material_override = m
	parent.add_child(part)
	_layers[label] = part
	return m

func _mesh(parent: Node3D, label: StringName, shader: Shader, priority: int, steps: int, rows: int, copies := 1) -> ShaderMaterial:
	var obj := MeshInstance3D.new()
	obj.mesh = Geo.grid(steps, rows, copies)
	return _material(parent, obj, label, shader, priority)

func _cloud(parent: Node3D, label: StringName, shader: Shader, priority: int, amount: int, stone := false) -> ShaderMaterial:
	var obj := MultiMeshInstance3D.new()
	obj.multimesh = Geo.cloud(_rng, Geo.rock() if stone else Geo.grid(1, 1), maxi(4, int(amount * detail)))
	return _material(parent, obj, label, shader, priority)

func _shell(parent: Node3D, prefix: String, mode: int) -> void:
	var copies: Array[int] = [1,10,3]
	for warp in [false,true]:
		var label := prefix + ("Glass" if warp else "Arcs")
		var m := _mesh(parent,label,REFRACT if warp else RINGS,-80 if warp else 3,96,11,copies[mode])
		m.set_shader_parameter("mode",mode)

func _paint(label: StringName, amount: float) -> ShaderMaterial:
	var part := _layers[label]
	part.visible = amount > 0.0005 and not hush.has(label)
	var m := part.material_override as ShaderMaterial
	if part.visible:
		_appearance.x = amount
		m.set_shader_parameter("path",_timeline)
		m.set_shader_parameter("look",_appearance)
		m.set_shader_parameter("pigment",pigment)
	return m

func _flare(label: StringName, seconds: float, life: float, radius: float) -> void:
	var u := clampf(seconds/life,0.0,1.0)
	var mat := _paint(label,smoothstep(0.0,0.063,u)*(1.0-smoothstep(0.24,1.0,u)))
	mat.set_shader_parameter("age",u)
	mat.set_shader_parameter("span",radius*(1.0-pow(1.0-u,3.9)))

func _pressure(prefix: String, amount: float, age := 0.0) -> void:
	var refract := _paint(prefix+"Glass",amount if distortion > 0.0 else 0.0)
	refract.set_shader_parameter("warp",distortion)
	refract.set_shader_parameter("pulse_age",age)
	_paint(prefix+"Arcs",amount*wake_strength).set_shader_parameter("pulse_age",age)

func _update_bounds(length_m: float) -> void:
	if is_equal_approx(length_m,_last_range):
		return
	_last_range = length_m
	for part in _layers.values():
		var back := length_m if part.get_parent() == _space else 0.0
		var tail := maxf(38.0,length_m+12.0) if part.name in [&"Streaks",&"VelocityWake"] else 38.0
		part.custom_aabb = AABB(Vector3(-18.0,-16.0,-back-22.0),Vector3(36.0,34.0,back+22.0+tail))

# The same two polynomials drive the inverse trajectory in common.gdshaderinc.
func _run(p: float) -> float:
	var v := clampf(p,0.0,1.0)
	var w := clampf(burst_weight,0.0,0.93)
	return v*(0.07+v*(0.93-w+w*v*v*v))

func _slope(u: float) -> float:
	var w := clampf(burst_weight,0.0,0.93)
	return 0.07+2.0*(0.93-w)*u+5.0*w*u*u*u*u

## Derivative in local units per second, before playback speed and parent scale.
func velocity_at(seconds: float) -> float:
	var t := seconds-maxf(charge_time,0.0)
	var length_s := maxf(flight_time,0.01)
	if t<0.0 or t>length_s+0.0000001: return 0.0
	var u := clampf(t/length_s,0.0,1.0)
	return maxf(reach,0.01)/length_s*_slope(u)

func distance_at(seconds: float) -> float:
	return maxf(reach,0.01)*_run((seconds-maxf(charge_time,0.0))/maxf(flight_time,0.01))

func time_at_distance(meters: float) -> float:
	var target := clampf(meters/maxf(reach,0.01),0.0,1.0)
	var u: float = pow(target,0.2)
	for i in 7:
		u -= (_run(u)-target)/_slope(u)
	return maxf(charge_time,0.0)+u*maxf(flight_time,0.01)

func point_at(seconds: float) -> Vector3:
	return to_global(Vector3.FORWARD*distance_at(seconds))

## Sets the local -Z axis along the requested world segment and starts the cast.
## The endpoints are on the floor of the effect. Keep the parent stationary.
## A uniform world scale is preserved. Zero-length segments leave the cast unchanged.
func play_between(start_world: Vector3, end_world: Vector3, up := Vector3.UP) -> bool:
	if not is_node_ready() or not start_world.is_finite() or not end_world.is_finite() or not up.is_finite():
		return false
	var segment := end_world-start_world
	var k := global_basis.x.length()
	if k<0.0001 or segment.length()<maxf(0.0001,k*0.01):
		return false
	var forward := segment.normalized()
	var normal := up.normalized()
	if normal.is_zero_approx() or absf(normal.dot(forward))>0.9999:
		normal = Vector3.BACK if absf(forward.y)>0.99 else Vector3.UP
	global_transform = Transform3D(Basis.looking_at(forward,normal).scaled(Vector3.ONE*k),start_world)
	reach = segment.length()/k
	play()
	return true

func play(from_seconds := 0.0) -> void:
	_serial += 1
	playing = true
	sample_at(clampf(from_seconds,0.0,duration))
	if elapsed == 0.0 and charge_time <= 0.0:
		launched.emit()

func stop() -> void:
	_serial += 1
	playing = false
	visible = false
	elapsed = 0.0

func _process(delta: float) -> void:
	if not playing or speed <= 0.0:
		return
	var left := delta*speed
	while left > 0.0:
		var token := _serial
		var previous := elapsed
		var next := minf(previous+left,duration)
		left -= maxf(0.0,next-previous)
		sample_at(next)
		if previous < charge_time and next >= charge_time:
			launched.emit()
			if token != _serial: return
		if previous < impact_time and next > charge_time:
			swept.emit(point_at(previous),point_at(next))
			if token != _serial: return
		if previous < impact_time and next >= impact_time:
			impacted.emit(point_at(impact_time))
			if token != _serial: return
		if next < duration:
			return
		playing = repeat
		finished.emit()
		if token != _serial or not playing or is_queued_for_deletion():
			return
		sample_at(0.0)
		if charge_time <= 0.0:
			launched.emit()
			if token != _serial: return

## Scrub without emitting gameplay events. This doesn't pause an active clock.
func sample_at(seconds: float) -> void:
	elapsed = seconds
	visible = seconds >= 0.0 and seconds < duration and energy > 0.0001
	if not visible or not is_node_ready():
		return
	var factor := maxf(0.01,blade_height/8.0)
	var t := seconds-maxf(charge_time,0.0)
	var dt := seconds-impact_time
	var length_m := maxf(0.01,reach)/factor
	var front := distance_at(seconds)/factor
	var charge := clampf(seconds/maxf(charge_time,0.0001),0.0,1.0) if charge_time > 0.0 else 1.0
	_timeline = Vector4(t,maxf(0.01,flight_time),front,length_m)
	_appearance = Vector4(1.0,energy,float(random_seed % 107)*0.17,charge)
	_update_bounds(length_m)
	if _last_burst != burst_weight:
		_last_burst = burst_weight
		for part in _layers.values():
			part.material_override.set_shader_parameter("burst_weight",clampf(burst_weight,0.0,0.93))
	_space.scale = Vector3.ONE*factor
	var lift := smoothstep(-0.07,0.121,t)
	var dip := smoothstep(0.048,0.38,dt)
	var center := 1.94+lift*1.57+0.083*sin(t*8.0)-dip*0.86
	_head.position = Vector3(0.0,center,-front)
	_head.rotation.z = lift*(0.071+0.063*sin(t*4.3))
	_origin.position = Vector3(0.0,2.79,0.0)
	_end.position = Vector3(0.0,3.36,-length_m)
	var squeeze := smoothstep(0.69,0.99,charge)*(1.0-smoothstep(0.0,0.076,t))
	var release := smoothstep(-0.024,0.034,t)*exp(-maxf(0.0,t-0.034)*6.8)
	var burst := smoothstep(-0.04,0.038,dt)*exp(-maxf(0.0,dt-0.038)*6.0)
	var open := smoothstep(-0.012,0.086,t)*(1.0-smoothstep(0.029,0.164,dt))
	var live := smoothstep(0.0,0.09,charge)*(1.0-smoothstep(0.021,0.139,dt))
	var trace := smoothstep(0.18,0.83,t/_timeline.y)*float(dt<0.21)
	_paint(&"VelocityWake",trace)
	var cut := _paint(&"ThroughCut",smoothstep(-0.017,0.012,dt)*(1.0-smoothstep(0.035,0.241,dt)))
	cut.set_shader_parameter("age",dt)
	var iris := _paint(&"Iris",live)
	iris.set_shader_parameter("compression",squeeze+burst*0.82+release*0.6)
	iris.set_shader_parameter("radius",maxf(0.02,0.24+0.92*smoothstep(0.0,0.72,charge)-0.86*squeeze+0.36*release+0.76*burst+0.06*sin(13.0*t)))
	_layers[&"Iris"].position = Vector3.BACK*(lift*1.13-0.91*smoothstep(-0.04,0.085,dt))
	_paint(&"Crescent",open).set_shader_parameter("unfold",open*(1.0+0.095*release+0.11*burst))
	# No common opacity ramp on the trail. Each section lives from the instant
	# the accelerating edge crossed it. Only cull after the last section dies.
	_paint(&"Silk",smoothstep(0.0,0.105,t)*float(dt<0.42))
	_paint(&"Cyclone",wake_strength*float(t>0.0 and dt<1.86))
	var vapor := _paint(&"Vapor",live*(0.94-0.21*open))
	vapor.set_shader_parameter("age",charge*0.86+t*0.34)
	vapor.set_shader_parameter("span",1.9+1.87*charge-2.27*squeeze+0.68*open)
	_layers[&"Vapor"].position.z = lift*1.14
	_flare(&"ExitFlare",t,0.68,5.9)
	_flare(&"ImpactFlare",dt,0.61,9.44)
	_paint(&"Convergence",float(t<0.07))
	_paint(&"Ink",smoothstep(0.0,0.12,charge)*(1.0-smoothstep(0.72,1.0,charge)))
	_paint(&"Filaments",0.77*smoothstep(0.0,0.09,t)*float(dt<0.49))
	_paint(&"Streaks",float(t>0.0 and dt<0.94))
	_paint(&"LaunchSparks",float(t>0.0 and t<1.45))
	_paint(&"ImpactSparks",float(dt>0.0 and dt<1.45))
	_pressure("Bow",open)
	_pressure("Wake",float(t>0.0 and dt<1.78))
	_pressure("Recoil",float(t>=0.0 and t<1.01),t*1.22)
	_pressure("Rupture",float(dt>=0.0 and dt<1.25),dt*1.39)
	var ground := float(ground_enabled)
	var debris := float(ground_enabled and debris_enabled and t>0.0)
	_paint(&"Fault",ground)
	var shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if debris_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for label in [&"RaisedLip",&"Chips",&"BlastRocks"]:
		if _layers[label].cast_shadow!=shadows:
			_layers[label].cast_shadow = shadows
	_paint(&"RaisedLip",debris)
	_paint(&"Chips",debris)
	_paint(&"BlastRocks",debris if dt>0.0 else 0.0)
	_paint(&"Dust",debris*0.67 if dt<1.91 else 0.0)
	_paint(&"BlastDust",debris*0.62 if dt>0.0 and dt<2.13 else 0.0)
	var glow := 1.34*live+4.0*release+10.2*burst+open
	var k := _space.global_basis.get_scale().abs().x
	_light.visible = light_strength*glow>0.001
	_light.light_color = pigment.lerp(Color(1.0,0.39,0.32),burst*0.5)
	_light.light_energy = 6.5*glow*energy*light_strength*pow(k,1.42)
	_light.omni_range = k*(7.7+3.7*burst)
	_light.position = _head.position+Vector3(0.0,-lift*1.75,0.44)
