extends MultiMeshInstance3D
## 飞花遁影（2026-12-02）的花瓣发射器：一个 MultiMesh 环形缓冲（手册第六节：一路连着出的东西别一片一个节点）。
## 每片：位置 / 速度 / 自转轴 / 角度 / 大小 / 寿命，每帧积分（阻尼 + 轻重力 + 左右飘），透明度走实例色的 alpha（进场 0.08 秒、最后 35% 淡出）。
## flat = 平躺（预警圈上的梨花、地上的落瓣）：只绕 Y 转。hold = 不动（悬在原地，用于预警圈）。
## 挂在 Vfx.root 下、按配色 + 形状共用一个（fd_fx.emitter 管）。全空了就藏起来、不跑循环。故意不写 class_name。

var cap := 192
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _ax := PackedVector3Array()
var _ang := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _s := PackedFloat32Array()
var _life := PackedFloat32Array()
var _age := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _flat := PackedByteArray()
var _n := 0
var _alive := 0
var emitted := 0          # 自检：一共发了几片


func setup(mat: Material, mesh_: Mesh, n: int) -> void:
	cap = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh_
	mm.instance_count = cap
	multimesh = mm
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Packed 数组是值类型：得一个一个 resize（放进数组里循环改的是副本）
	_p.resize(cap)
	_v.resize(cap)
	_ax.resize(cap)
	_ang.resize(cap)
	_spin.resize(cap)
	_s.resize(cap)
	_life.resize(cap)
	_age.resize(cap)
	_grav.resize(cap)
	_flat.resize(cap)
	var zero := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO)
	for i in cap:
		_life[i] = 0.0
		_age[i] = 1.0
		mm.set_instance_transform(i, zero)
		mm.set_instance_color(i, Color(1, 1, 1, 0))
	visible = false
	# 包围盒交给每帧算太贵：给一个够大的（花瓣都在人附近）
	custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))


func emit(pos: Vector3, vel: Vector3, size: float, life: float, grav := 1.6, spin := 6.0, flat := false) -> void:
	var i := _n % cap
	_n += 1
	if _age[i] < _life[i]:
		_alive -= 1
	_p[i] = pos
	_v[i] = vel
	var ax := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	_ax[i] = Vector3.UP if flat else (ax.normalized() if ax.length_squared() > 0.01 else Vector3.UP)
	_ang[i] = randf() * TAU
	_spin[i] = spin * randf_range(0.6, 1.3) * (1.0 if randf() < 0.5 else -1.0)
	_s[i] = size
	_life[i] = life
	_age[i] = 0.0
	_grav[i] = grav
	_flat[i] = 1 if flat else 0
	_alive += 1
	emitted += 1
	visible = true


func _process(dt: float) -> void:
	if _alive <= 0:
		visible = false
		return
	var mm := multimesh
	var t := Time.get_ticks_msec() * 0.001
	var flatb := Basis(Vector3.RIGHT, -PI * 0.5)
	for i in cap:
		if _age[i] >= _life[i]:
			continue
		_age[i] += dt
		if _age[i] >= _life[i]:
			_alive -= 1
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _p[i]))
			mm.set_instance_color(i, Color(1, 1, 1, 0))
			continue
		var v := _v[i]
		v *= exp(-1.8 * dt)
		v.y -= _grav[i] * dt
		_v[i] = v
		var p := _p[i] + v * dt
		if _flat[i] == 0:
			p += Vector3(sin(t * 3.1 + float(i)), 0.0, cos(t * 2.7 + float(i) * 1.3)) * 0.35 * dt
		_p[i] = p
		_ang[i] += _spin[i] * dt
		var u := _age[i] / _life[i]
		var a := minf(_age[i] / 0.08, 1.0) * (1.0 - smoothstep(0.65, 1.0, u))
		var b: Basis
		if _flat[i] == 1:
			b = Basis(Vector3.UP, _ang[i]) * flatb
		else:
			b = Basis(_ax[i], _ang[i])
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * _s[i]), p))
		mm.set_instance_color(i, Color(1, 1, 1, a))


func alive_n() -> int:
	return maxi(_alive, 0)
