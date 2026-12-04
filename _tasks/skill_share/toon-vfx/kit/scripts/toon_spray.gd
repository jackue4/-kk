class_name ToonSpray
extends MultiMeshInstance3D
## 一把溅出去的硬边点（水珠 / 火星 / 碎屑 / 花瓣碎）：一个 MultiMesh 画完整把（别一颗一个节点），抛物线飞、越飞越小，飞完自己删。
## 往上溅的会拉成竖条。用 ToonSpray.burst(...) 或 ToonFx.spray(...)。

const SH := preload("../shaders/toon_drop.gdshader")
const G := 16.0

var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _life := PackedFloat32Array()
var _life0 := PackedFloat32Array()
var _size := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _floor_y := -INF


## pos 起点，dir 主方向（按 spread 0~1 散开），n 颗，speed 初速，size 每颗多大（米），col 主色（白芯 + 迎光 + 本色自动推），
## floor_y 落到这个高度就没
static func burst(pos: Vector3, dir: Vector3, n: int, speed: float, spread: float, size: float, col: Color, floor_y := -INF) -> ToonSpray:
	var host := ToonFx.host()
	if host == null:
		return null
	if ToonFx.lite:
		n = maxi(n / 2, 4)
	var me := ToonSpray.new()
	me._floor_y = floor_y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	me.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("col_hi", Color(0.98, 1.0, 1.0).lerp(col, 0.08))
	m.set_shader_parameter("col_light", Color.from_hsv(col.h, maxf(col.s, 0.2) * 0.45, 1.0))
	m.set_shader_parameter("col_mid", Color.from_hsv(col.h, maxf(col.s, 0.5), 0.95))
	me.material_override = m
	me.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(me)
	me.global_transform = Transform3D.IDENTITY
	var d := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.UP
	var ref := Vector3.RIGHT if absf(d.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := d.cross(ref).normalized()
	var y := d.cross(x).normalized()
	me._init_drops(pos, d, x, y, n, speed, spread, size)
	return me


func _init_drops(pos: Vector3, d: Vector3, x: Vector3, y: Vector3, n: int, speed: float, spread: float, size: float) -> void:
	_p.resize(n)
	_v.resize(n)
	_life.resize(n)
	_life0.resize(n)
	_size.resize(n)
	_seed.resize(n)
	for i in n:
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var dir := (d + (x * cos(a) + y * sin(a)) * r * 1.6).normalized()
		_p[i] = pos + (x * cos(a) + y * sin(a)) * randf() * 0.4
		_v[i] = dir * speed * randf_range(0.45, 1.15)
		var l := randf_range(0.45, 0.9)
		_life[i] = l
		_life0[i] = l
		_size[i] = size * randf_range(0.5, 1.4)
		_seed[i] = randf()
	_apply()


func _process(dt: float) -> void:
	var alive := 0
	for i in _p.size():
		if _life[i] <= 0.0:
			continue
		_life[i] -= dt
		_v[i] = _v[i] + Vector3.DOWN * G * dt
		_v[i] = _v[i] * (1.0 - minf(1.0, dt * 0.8))
		_p[i] = _p[i] + _v[i] * dt
		if _p[i].y < _floor_y:
			_life[i] = 0.0
		if _life[i] > 0.0:
			alive += 1
	_apply()
	if alive == 0:
		queue_free()


func _apply() -> void:
	var mm := multimesh
	for i in _p.size():
		var k := clampf(_life[i] / maxf(_life0[i], 0.01), 0.0, 1.0)
		var s := _size[i] * (0.35 + 0.65 * k)
		if _life[i] <= 0.0:
			s = 0.0
		# 速度快、往上走的拉成竖条
		var stretch := 1.0 + clampf(_v[i].y / 8.0, 0.0, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s * stretch, s)), _p[i]))
		mm.set_instance_custom_data(i, Color(_seed[i], k, 0.0, 0.0))
