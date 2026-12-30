@tool
extends Node3D
## 可挂在角色脚底的独立蓄力。局部 +Y 为上。仅控制视觉，不接管战斗逻辑。
## play() 完整播放，start_charge() 持续蓄力，release() 收束，stop() 立即取消。
signal level_changed(level: int)
signal released
signal finished

const Loom = preload("loom.gd")
const PATCHES := preload("patches.res")
const Spectrum = preload("spectrum.gd")
const FIELD := preload("turbulence.res")
const WASH := preload("shaders/wash.gdshader")
const BREATH := preload("shaders/breath.gdshader")
const SAILS := preload("shaders/sails.gdshader")
const PLUME := preload("shaders/plume.gdshader")
const RIBBON := preload("shaders/ribbon.gdshader")
const FORGE := preload("shaders/forge.gdshader")
const THREADS := preload("shaders/threads.gdshader")
const MOTES := preload("shaders/motes.gdshader")
const UPDRAFT := preload("shaders/updraft.gdshader")
const SURGE := preload("shaders/surge.gdshader")
const RELEASE := preload("shaders/release.gdshader")
const AQUA := 0
const FIRE := 1
const ORIGINAL := 0
const RED := 1
const TINT := 2
const CUSTOM := 3

# Resolve the rendering resources during script loading instead of on a live cast.
static func _static_init() -> void:
	for shader: Shader in [WASH, BREATH, SAILS, PLUME, RIBBON, FORGE, THREADS, MOTES, UPDRAFT, SURGE, RELEASE]:
		shader.get_rid()

@export_storage var style := AQUA
@export_group("Playback")
@export var auto_play := true
@export var loop := false
@export_range(0.0, 5.0, 0.01, "or_greater") var speed := 1.0
## 单位为特效本地秒。可分别调整三级的停留时间。
@export_range(0.05, 30.0, 0.01, "or_greater", "suffix:s") var first_seconds := 1.37
@export_range(0.05, 30.0, 0.01, "or_greater", "suffix:s") var second_seconds := 2.13
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var full_seconds := 6.66
@export_group("Appearance")
## 原色 / 赤红 / 从主色建立色阶 / 完全自定义六阶。
@export_enum("原色", "赤红", "自选主色", "自定义六阶") var palette := ORIGINAL:
	set(value):
		palette = clampi(value, ORIGINAL, CUSTOM)
		_update_colors()
@export_color_no_alpha var tint := Color("ff1433"):
	set(value):
		tint = value
		_update_colors()
@export_range(0., 3., .01, "or_greater") var energy := 1.0:
	set(value):
		energy = maxf(0., value)
		_refresh()
@export_range(.1, 4., .01, "or_greater") var radius_scale := 1.0:
	set(value):
		radius_scale = maxf(.01, value)
		_refresh()
@export_range(.1, 4., .01, "or_greater") var height_scale := 1.0:
	set(value):
		height_scale = maxf(.01, value)
		_refresh()
## 关闭贴地辉光仍保留悬空的主焰与碎焰。
@export var show_ground := true:
	set(value):
		show_ground = value
		_refresh()
@export var show_motes := true:
	set(value):
		show_motes = value
		_refresh()
## 小范围无阴影点光。关闭后不会照亮场景和角色。
@export var local_light := true:
	set(value):
		local_light = value
		_refresh()
@export_subgroup("Custom ramp")
@export_color_no_alpha var tip_shadow := Color("5b063d"):
	set(value):
		tip_shadow = value
		_update_colors()
@export_color_no_alpha var tip_color := Color("af0c5f"):
	set(value):
		tip_color = value
		_update_colors()
@export_color_no_alpha var outer_color := Color("ff0030"):
	set(value):
		outer_color = value
		_update_colors()
@export_color_no_alpha var body_color := Color("ff190b"):
	set(value):
		body_color = value
		_update_colors()
@export_color_no_alpha var edge_color := Color("ff7641"):
	set(value):
		edge_color = value
		_update_colors()
@export_color_no_alpha var core_color := Color("fff0cf"):
	set(value):
		core_color = value
		_update_colors()
@export_group("Editor")
## 仅编辑器静态预览，不影响运行。
@export_range(0., 30., .01, "or_greater", "suffix:s") var editor_time := 4.6:
	set(value):
		editor_time = value
		if Engine.is_editor_hint() and is_node_ready():
			sample_at(editor_time)

var age := 0.0
var level := 0
var playing := false
var releasing := false
var _continuous := false
var _target := 0
var _from := 1.0
var _change_at := -1.0
var _release_at := -1.0
var _held_value := 1.0
var _held_pulse := 0.0
var _generation := 0
var _layers: Node3D
var _wash: MeshInstance3D
var _dust: MeshInstance3D
var _finish: MeshInstance3D
var _light: OmniLight3D
var _materials: Array[ShaderMaterial] = []
var _phase := Vector4(0., 1., 0., -1.)
var _active := false

func _ready() -> void:
	_layers = Node3D.new()
	_layers.name = "Currents"
	add_child(_layers, false, Node.INTERNAL_MODE_BACK)
	_wash = _layer("Contact", WASH, 1, 1)
	_layer("Scatter", BREATH, 2, 1)
	_layer("Flares", SAILS, 8 if style == FIRE else 5, 24, 12)
	if style == FIRE:
		_layer("HeatWave", SURGE, 8, 38, 5)
		_layer("BrokenCrests", FORGE, 9, 54, 4)
	else:
		_layer("Veils", PLUME, 7, 64, 15)
		_layer("TurningSilk", RIBBON, 3, 106, 5)
	_layer("Updraft", UPDRAFT, 12 if style == FIRE else 11, 23, 3)
	_layer("FineTrails", THREADS, 6 if style == FIRE else 5, 86, 2)
	_dust = _layer("Motes", MOTES, 116 if style == FIRE else 78, 1)
	_finish = _layer("Release", RELEASE, 14 if style == FIRE else 21, 24, 2)
	_light = OmniLight3D.new()
	_light.name = "Bounce"
	_light.shadow_enabled = false
	_light.light_specular = .38
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_layers.add_child(_light)
	_update_colors()
	if Engine.is_editor_hint():
		sample_at(editor_time)
	elif auto_play:
		play()
	else:
		stop()

func _layer(label: String, shader: Shader, count: int, u: int, v := 1) -> MeshInstance3D:
	var plane := MeshInstance3D.new()
	plane.name = label
	var patch := PATCHES.find_item_by_name(str(Vector3i(count, u, v)))
	plane.mesh = PATCHES.get_item_mesh(patch) if patch >= 0 else Loom.build(count, u, v)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	plane.custom_aabb = AABB(-Vector3(5.7, 1.0, 5.7), Vector3(11.4, 7.0, 11.4)) if shader == RELEASE else AABB(-Vector3(2.4, 1.05, 2.4), Vector3(4.8, 5.6, 4.8))
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = _materials.size()
	material.set_shader_parameter(&"field", FIELD)
	material.set_shader_parameter(&"ember", style == FIRE)
	plane.material_override = material
	_materials.append(material)
	_layers.add_child(plane)
	return plane

func set_red(enabled := true) -> void:
	palette = RED if enabled else ORIGINAL

func set_tint(color: Color) -> void:
	tint = color
	palette = TINT

func _update_colors() -> void:
	if not is_instance_valid(_light):
		return
	var manual: Array[Color] = [tip_shadow, tip_color, outer_color, body_color, edge_color, core_color]
	var colors := Spectrum.ramp(style == FIRE, palette, tint, manual)
	for i in 6:
		var c := colors[i].srgb_to_linear()
		for mat in _materials:
			mat.set_shader_parameter(Spectrum.NAMES[i], Vector3(c.r,c.g,c.b))
	_light.light_color = colors[3].lerp(colors[4], .26)

func release_time() -> float:
	return maxf(.05, first_seconds) + maxf(.05, second_seconds) + maxf(0., full_seconds)

func tail_time() -> float:
	return .57 if style == FIRE else .41

func duration() -> float:
	return release_time() + tail_time()

func play() -> void:
	_begin(false, 0)

## 0 为自动升级后维持满蓄。1 到 3 为指定档位持续播放。
func start_charge(initial_level := 0) -> void:
	_begin(true, clampi(initial_level, 0, 3))

func _begin(continuous: bool, target: int) -> void:
	_generation += 1
	_continuous = continuous
	_target = target
	_from = float(maxi(1, target))
	_change_at = -1.
	_release_at = -1.
	age = 0.
	playing = true
	releasing = false
	set_process(not Engine.is_editor_hint())
	level = maxi(1, target)
	_draw(0., _from, 0., -1.)
	level_changed.emit(level)

## 改为手动控制，保留当前相位。手动模式会一直蓄力，直到 release 或 stop。
func set_level(new_level: int) -> void:
	var n := clampi(new_level, 1, 3)
	if not playing:
		start_charge(n)
		return
	if releasing or (_target == n and _continuous):
		return
	_continuous = true
	_from = _phase.y
	_target = n
	_change_at = age
	if level != n:
		level = n
		level_changed.emit(n)

func release() -> void:
	if not playing or releasing:
		return
	_continuous = true
	_start_tail(age)

func _start_tail(at: float) -> void:
	_release_at = at
	_held_value = _phase.y
	_held_pulse = _phase.z
	releasing = true
	_draw(at, _held_value, _held_pulse, 0.)
	released.emit()

func stop() -> void:
	_generation += 1
	playing = false
	releasing = false
	level = 0
	age = 0.
	_release_at = -1.
	_change_at = -1.
	set_process(false)
	_draw(0., 1., 0., -1.)

func _step_a() -> float:
	return maxf(.05, first_seconds)

func _step_b() -> float:
	return _step_a() + maxf(.05, second_seconds)

func _stage(t: float) -> int:
	return 1 if t < _step_a() else (2 if t < _step_b() else 3)

func _strength(t: float) -> float:
	return 1.+smoothstep(_step_a(),_step_a()+.19,t)+smoothstep(_step_b(),_step_b()+.23,t)

func _accent(t: float) -> float:
	return smoothstep(0., .082, t)*(1.-smoothstep(.092,.446,t))

func _kick(t: float) -> float:
	return maxf(.61*_accent(t),maxf(.81*_accent(t-_step_a()),_accent(t-_step_b())))

func _process(delta: float) -> void:
	advance(delta)

## Play once, hold and loop all share the same clock. Signals may restart or cancel the node.
func advance(delta: float) -> void:
	if not playing or delta <= 0. or speed <= 0.:
		return
	var next := age + delta*speed
	var token := _generation
	if not releasing:
		age = minf(next,release_time()) if not _continuous else next
		if _target == 0:
			var new_level := _stage(age)
			_draw(age, _strength(age), _kick(age), -1.)
			while level < new_level:
				level += 1
				level_changed.emit(level)
				if token != _generation or releasing or _target != 0:
					return
		else:
			var elapsed := age-_change_at
			var showing := lerpf(_from, float(_target), smoothstep(0., .2, elapsed))
			_draw(age,showing,_accent(elapsed),-1.)
		if not _continuous and next >= release_time():
			_start_tail(release_time())
			if token != _generation:
				return
	if releasing:
		var end := next - _release_at
		if next + 1.0e-8 >= _release_at + tail_time():
			if loop and not _continuous:
				var extra := fposmod(maxf(0.,next-duration()), duration())
				play()
				if extra > 0. and playing:
					advance(extra/maxf(.0001,speed))
				return
			age = _release_at + tail_time()
			releasing = false
			playing = false
			set_process(false)
			_draw(age, _held_value, 0., tail_time())
			level = 0
			finished.emit()
			return
		age = next
		_draw(age,_held_value,_held_pulse*(1.-smoothstep(.0,.15,end)),end)

## Deterministic auto-timeline sample. Pauses the clock and never emits playback signals.
func sample_at(seconds: float) -> void:
	_generation += 1
	set_process(false)
	playing = false
	age = clampf(seconds,0.,duration())
	var t := minf(age,release_time())
	level = _stage(t) if age > 0. and age < duration() else 0
	releasing = age >= release_time() and age < duration()
	var tail := age-release_time() if age >= release_time() else -1.
	if age >= duration():
		tail = tail_time()
	_draw(age,_strength(t),_kick(t)*(1.-smoothstep(0.,.15,tail)),tail)

func _draw(t: float, current: float, pulse: float, tail: float) -> void:
	_phase = Vector4(t, current, pulse, tail)
	_active = t > 0. and tail + 1.0e-8 < tail_time()
	_refresh()

func _refresh() -> void:
	if not is_instance_valid(_light):
		return
	_layers.visible = _active and energy > 0.
	_wash.visible = show_ground
	_dust.visible = show_motes
	_finish.visible = _phase.w >= 0.
	_layers.scale = Vector3(radius_scale, height_scale, radius_scale)
	var t := _phase.x
	var drive := Vector4(energy, smoothstep(.0,.13,t), smoothstep(.0,.22,t), smoothstep(.0,.28,t))
	for mat in _materials:
		mat.set_shader_parameter(&"phase", _phase)
		mat.set_shader_parameter(&"drive", drive)
	var weight := (_phase.y-1.)*.5
	var finish := 1.-smoothstep(.06,.39 if style == FIRE else .29,_phase.w)
	_light.visible = local_light and _layers.visible and finish > .001
	_light.position = Vector3(.18*sin(t*5.), .29 if style == FIRE else .45, -.34)
	var size := global_basis.x.length() if is_inside_tree() else absf(scale.x)
	_light.omni_range = (1.27+.43*weight)*radius_scale*size
	_light.light_energy = (.45+.44*weight+.24*_phase.z)*drive.x*drive.y*finish*(.94+.06*sin(t*15.))
