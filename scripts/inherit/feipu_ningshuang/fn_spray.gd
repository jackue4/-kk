extends MultiMeshInstance3D
## 飞瀑凝霜（2026-12-02 动漫版）的水珠：一次溅出一把（MultiMesh 一次画完，不是一颗一个节点），抛物线飞、越飞越小，飞完自己删。
## 往上溅的拉成竖条（参考图里溅起来的水条）。burst(pos, dir, n, speed, spread, size, aw)：dir = 主要往哪溅（UP = 往上一圈炸开）。
## 名字 "FnSpray"。故意不写 class_name。

const SH := preload("res://assets/inherit/feipu_ningshuang/fn_drop.gdshader")
const G := 16.0

var _p: PackedVector3Array = PackedVector3Array()
var _v: PackedVector3Array = PackedVector3Array()
var _life: PackedFloat32Array = PackedFloat32Array()
var _life0: PackedFloat32Array = PackedFloat32Array()
var _size: PackedFloat32Array = PackedFloat32Array()
var _seed: PackedFloat32Array = PackedFloat32Array()
var _floor_y := -INF


static func _mat(aw: bool) -> ShaderMaterial:
	var key := StringName("fn29_drop_m%d" % (1 if aw else 0))
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var m := ShaderMaterial.new()
	m.shader = SH
	if aw:
		m.set_shader_parameter("col_light", Color(0.8, 0.95, 1.0))
		m.set_shader_parameter("col_mid", Color(0.45, 0.75, 1.0))
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


## 溅一把：pos 起点，dir 主方向（会按 spread 0~1 散开），n 颗，speed 初速，size 每颗多大（米），floor_y 落到这个高度就没
static func burst(pos: Vector3, dir: Vector3, n: int, speed: float, spread: float, size: float, aw: bool, floor_y := -INF) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or Vfx.mute >= 1:
		return null
	if Vfx.lite:
		n = maxi(n / 2, 4)
	var me: MultiMeshInstance3D = (load("res://scripts/inherit/feipu_ningshuang/fn_spray.gd") as GDScript).new()
	me.name = "FnSpray"
	me.set("_floor_y", floor_y)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	me.multimesh = mm
	me.material_override = _mat(aw)
	me.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(me)
	me.global_transform = Transform3D.IDENTITY
	var d := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.UP
	var ref := Vector3.RIGHT if absf(d.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := d.cross(ref).normalized()
	var y := d.cross(x).normalized()
	me.call("_init_drops", pos, d, x, y, n, speed, spread, size)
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
		var s := _size[i] * (0.35 + 0.65 * k) if _life[i] > 0.0 else 0.0
		# 往上飞得快的拉成竖条
		var stretch := 1.0 + clampf(_v[i].y / 9.0, 0.0, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s * stretch, s)), _p[i]))
		mm.set_instance_custom_data(i, Color(_seed[i], k, 0.0, 0.0))
