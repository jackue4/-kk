extends Node3D
## 落英回风（2026-12-02）的花瓣群：一个 MultiMesh 画一群花瓣（每片 = 一张方片 + lh_petal 着色器，CPU 积分），挂 Vfx.root（top_level 在原点）。
## 落英轨迹、落英障的花瓣风暴、倒流的花河、风墙、镖的尾巴都用它；手机档数量砍半（调用方按 Vfx.lite 少发）。
## emit(位置, 速度, 寿命, 大小, 自转, 阻力, 重力) 发一片；attract(点, 力度) 让所有花瓣往一个点吸（倒流时「吸回来」）；
## orbit(中心, 角速度) 让花瓣绕一个中心转（风暴）。persistent = false 时花瓣落完自己删。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/luoying_huifeng/lh_fx.gd")

var aw := false
var cap := 64
var persistent := false
var _mm: MultiMesh = null
var _mi: MultiMeshInstance3D = null
var _p: PackedVector3Array = PackedVector3Array()
var _v: PackedVector3Array = PackedVector3Array()
var _ax: PackedVector3Array = PackedVector3Array()
var _f: PackedFloat32Array = PackedFloat32Array()      # 每片 8 个数：age life size ang spin drag grav fade_in
var _n := 0
var _att := Vector3.INF
var _att_k := 0.0
var _orb := Vector3.INF
var _orb_w := 0.0
var _orb_r := 0.0
var _born := 0.0


static func make(aw_on: bool, n := 64, keep := false) -> Node3D:
	if not LhFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/luoying_huifeng/lh_petals.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("cap", maxi(n, 4))
	me.set("persistent", keep)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = LhFx.petal_quad()
	_mm.instance_count = cap
	_mm.visible_instance_count = 0
	_mi = MultiMeshInstance3D.new()
	_mi.multimesh = _mm
	_mi.material_override = LhFx.petal_mat(aw, true)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 40.0
	add_child(_mi)
	_p.resize(cap)
	_v.resize(cap)
	_ax.resize(cap)
	_f.resize(cap * 8)


func count() -> int:
	return _n


## 发一片：满了就顶掉最老的
func emit(p: Vector3, v: Vector3, life: float, size: float, spin := 6.0, drag := 1.2, grav := 1.2) -> void:
	var i := _n
	if _n >= cap:
		var oldest := 0
		var best := -1.0
		for k in _n:
			if _f[k * 8] / maxf(_f[k * 8 + 1], 0.01) > best:
				best = _f[k * 8] / maxf(_f[k * 8 + 1], 0.01)
				oldest = k
		i = oldest
	else:
		_n += 1
	_p[i] = p
	_v[i] = v
	_ax[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var b := i * 8
	_f[b] = 0.0
	_f[b + 1] = maxf(life, 0.05)
	_f[b + 2] = size
	_f[b + 3] = randf() * TAU
	_f[b + 4] = spin * randf_range(0.6, 1.3) * (1.0 if randf() < 0.5 else -1.0)
	_f[b + 5] = drag
	_f[b + 6] = grav
	_f[b + 7] = 0.12


func attract(to: Vector3, k: float) -> void:
	_att = to
	_att_k = k


func orbit(c: Vector3, w: float, r: float) -> void:
	_orb = c
	_orb_w = w
	_orb_r = r


## 全部花瓣一下子变老（倒流 / 收招：0.3 秒内淡掉）
func wither(left := 0.3) -> void:
	for k in _n:
		var b := k * 8
		_f[b] = maxf(_f[b], _f[b + 1] - left)


func _process(dt: float) -> void:
	_born += dt
	var k := 0
	while k < _n:
		var b := k * 8
		_f[b] += dt
		if _f[b] >= _f[b + 1]:
			# 删掉：拿最后一片补到这个位置
			var last := _n - 1
			if k != last:
				_p[k] = _p[last]
				_v[k] = _v[last]
				_ax[k] = _ax[last]
				for j in 8:
					_f[b + j] = _f[last * 8 + j]
			_n -= 1
			continue
		var v := _v[k]
		v.y -= _f[b + 6] * dt
		v = v * maxf(0.0, 1.0 - _f[b + 5] * dt)
		if _att != Vector3.INF and _att_k > 0.0:
			var to := _att - _p[k]
			v = v.lerp(to.normalized() * minf(to.length() * 6.0, 26.0), minf(1.0, _att_k * dt))
		if _orb != Vector3.INF and _orb_w != 0.0:
			var rel := _p[k] - _orb
			rel.y = 0.0
			var tang := Vector3(-rel.z, 0.0, rel.x).normalized() * _orb_w * maxf(rel.length(), 0.5)
			var pull := -rel.normalized() * (rel.length() - _orb_r) * 3.0
			v = v.lerp(tang + pull + Vector3.UP * v.y, minf(1.0, 6.0 * dt))
		_v[k] = v
		_p[k] += v * dt
		_f[b + 3] += _f[b + 4] * dt
		var u := _f[b] / _f[b + 1]
		# 动漫风：出生弹出来、到期收成一点（不做半透明淡入淡出）
		var a := 1.0
		var s := _f[b + 2] * clampf(_f[b] / _f[b + 7], 0.05, 1.0) * clampf((1.0 - u) / 0.3, 0.02, 1.0)
		var xf := Transform3D(Basis(_ax[k], _f[b + 3]) * Basis.from_scale(Vector3.ONE * s), _p[k])
		_mm.set_instance_transform(k, xf)
		_mm.set_instance_color(k, Color(1, 1, 1, a))
		k += 1
	_mm.visible_instance_count = _n
	if not persistent and _n == 0 and _born > 0.2:
		queue_free()
