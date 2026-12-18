extends Node3D
## 台上所有的线（2026-12-16）。一张 MultiMesh 画完：脚本只写两头和几个状态，弯、晃、颤、拉直全在 shaders/puppet_god/pg_thread.gdshader 的顶点里算。
##   make() → Th（改它的字段就行，每帧自动写出去）；drop(th) 收掉；cut(th, k) 从 k 处断成两截，各自卷着弹开再淡掉；backdrop() 远处不动的那几百根（单独一张，只写一次）
## 故意不写 class_name。

const SH := preload("res://shaders/puppet_god/pg_thread.gdshader")
const Combat := preload("res://scripts/combat.gd")


class Th extends RefCounted:
	var a := Vector3.ZERO        # 傀儡 / 被拴住的那头
	var b := Vector3.ZERO        # 手指 / 天上那头
	var sag := 0.0               # 垂多深
	var w := 0.07                # 半宽（米；太远由着色器按像素保底）
	var wob := 0.25
	var grow := 1.0              # 从 a 长到 b 多少
	var curl := 0.0
	var taut := 0.0
	var heat := 0.0
	var al := 1.0
	var red := 0.0
	var sd := randf()
	var vis := true
	# 断头 / 定时淡出
	var life := -1.0
	var age := 0.0
	var va := Vector3.ZERO
	var vb := Vector3.ZERO


var mobile := false
var mat: ShaderMaterial
var mat_bg: ShaderMaterial
var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _bg: MultiMeshInstance3D
var _all: Array[Th] = []
var _cap := 320
var _t := 0.0
var _shown := 0
var bg_fade := 1.0               # 背景线还剩多少（终结时化掉）


func _ready() -> void:
	_cap = 200 if mobile else 320
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.render_priority = 3
	mat_bg = ShaderMaterial.new()
	mat_bg.shader = SH
	mat_bg.set_shader_parameter("min_px", 0.9)
	mat_bg.render_priority = 0
	_mm = _mk(22, _cap)
	_mm.visible_instance_count = 0
	_mi = _node(_mm, mat, "Live")


func _mk(segs: int, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _strip(segs)
	mm.instance_count = n
	return mm


func _node(mm: MultiMesh, m: Material, nm: String) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -500, -2000), Vector3(4000, 2000, 4000))
	add_child(mi)
	return mi


static func _strip(n: int) -> ArrayMesh:
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n + 1:
		var y := float(i) / float(n)
		for x in 2:
			vs.append(Vector3(float(x), y, 0.0))
			uv.append(Vector2(float(x), y))
	for i in n:
		var k := i * 2
		ix.append_array(PackedInt32Array([k, k + 1, k + 3, k, k + 3, k + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func make(a := Vector3.ZERO, b := Vector3.ZERO, w := 0.07) -> Th:
	var t := Th.new()
	t.a = a
	t.b = b
	t.w = w
	_all.append(t)
	return t


func drop(t: Th) -> void:
	_all.erase(t)


## 收掉但慢慢淡出去
func fade(t: Th, life := 0.4) -> void:
	if t.life < 0.0:
		t.life = life
		t.age = 0.0


## 从 k（0 = a 端、1 = b 端）断开：原来那根删掉，两截断头卷着弹回去
func cut(t: Th, k: float, power := 1.0) -> Vector3:
	var p := t.a.lerp(t.b, k)
	_all.erase(t)
	var d := (t.b - t.a).normalized()
	for i in 2:
		var h := Th.new()
		h.a = t.b if i == 0 else t.a
		h.b = p
		h.w = t.w * 1.5
		h.sag = 2.0 if i == 0 else 0.6
		h.red = t.red
		h.heat = 1.0
		h.life = 1.1
		h.vb = (d if i == 0 else -d) * (34.0 * power) + Vector3(randf_range(-7.0, 7.0), randf_range(2.0, 12.0), randf_range(-7.0, 7.0))
		h.curl = 0.4
		_all.append(h)
	return p


func count() -> int:
	return _all.size()


func backdrop(lines: Array) -> void:
	var mm := _mk(8, lines.size())
	for i in lines.size():
		var e: Array = lines[i]
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		mm.set_instance_transform(i, Transform3D(Basis(b - a, Vector3(0.0, float(e[2]), fposmod(float(i) * 0.618, 1.0)), Vector3(2.2, 1.0, 0.0)), a))
		mm.set_instance_color(i, Color(0.0, 0.0, float(e[3]), 0.0))
	_bg = _node(mm, mat_bg, "Backdrop")


func _process(delta: float) -> void:
	var dt := Combat.cdt(delta)
	_t += dt
	mat.set_shader_parameter("now", _t)
	mat_bg.set_shader_parameter("now", _t)
	mat_bg.set_shader_parameter("gain", bg_fade)
	if _bg != null:
		_bg.visible = bg_fade > 0.01
	var n := 0
	var i := 0
	while i < _all.size():
		var t := _all[i]
		var al := t.al
		if t.life >= 0.0:
			t.age += dt
			if t.age >= t.life:
				_all.remove_at(i)
				continue
			var u := t.age / maxf(t.life, 0.01)
			al *= 1.0 - u * u
			t.heat = maxf(t.heat - dt * 1.6, 0.0)
			if t.vb != Vector3.ZERO:
				t.vb = t.vb * exp(-2.4 * dt) + Vector3(0.0, -26.0, 0.0) * dt
				t.b += t.vb * dt
				t.curl = move_toward(t.curl, 3.0, dt * 6.0)
		i += 1
		if not t.vis or al <= 0.004 or t.grow <= 0.002 or n >= _cap:
			continue
		_mm.set_instance_transform(n, Transform3D(Basis(t.b - t.a, Vector3(t.sag, t.w, t.sd), Vector3(t.wob, t.grow, t.curl)), t.a))
		_mm.set_instance_color(n, Color(t.taut, t.heat, al, t.red))
		n += 1
	_mm.visible_instance_count = n
	_shown = n
