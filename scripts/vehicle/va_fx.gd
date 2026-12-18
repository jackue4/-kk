extends Node3D
## VA-01 飞行器 · 特效（一个节点、跟着关卡；着色器全借车的 shaders/vehicle/：粒子池 vh_part、喷口火 vh_flame、光带 vh_ribbon、气浪圈 vh_ring）。
## 每架不一样（调研第 8 节「让每一次输入都被看见」）：
##   竹蜻蜓 —— 离地近时桨下的风把地上的尘吹成一圈；推进时桨心冒青色光屑
##   御剑   —— 剑尾一条剑光（越快越长，推进时最亮）；侧闪留一道残影；推进时剑身周围散剑气光点
##   战机   —— 两个喷口的火（油门大小 + 推进），急转时两个翼尖拉出白色涡流；破音障那一下一圈白色气浪
##   飞鸢   —— 推进时两个翼尖金色光带；悬停时机身下吹尘；起降喷口冒白汽
##   都有   —— 高速风丝、贴着水面飞的水雾、落地尘、擦墙火星、撞墙碎片
## 手机档：粒子池 160（桌面 360）、风丝只在推进时出。故意不写 class_name。

const NZ := preload("res://assets/nova_fx/nv_noise_a.png")
const SH_PART := preload("res://shaders/vehicle/vh_part.gdshader")
const SH_FLAME := preload("res://shaders/vehicle/vh_flame.gdshader")
const SH_RIBBON := preload("res://shaders/vehicle/vh_ribbon.gdshader")
const SH_RING := preload("res://shaders/vehicle/vh_ring.gdshader")
const SMOKE := 0
const SPARK := 1
const GLOW := 2
const WIND := 3
const CHIP := 4
const DROP := 6
const FAR := Transform3D(Basis.IDENTITY, Vector3(0.0, -9999.0, 0.0))
const RN := 20

var lite := false
var amb := 1.0
var now := 0.0
var _rng := RandomNumberGenerator.new()
var _pm: ShaderMaterial
var _mm: MultiMesh
var _pmi: MultiMeshInstance3D
var _cap := 360
var _head := 0
var _last_born := -99.0
var _flames: Array = []        # [节点, 材质]
var _fk := 0.0
var _ribs: Array = []          # [节点, 材质, 点]
var _ring: MeshInstance3D
var _ring_m: ShaderMaterial
var _ring_t := 9.0
var _ring_v := Vector3.ZERO
var _acc_w := 0.0
var _acc_d := 0.0
var _acc_s := 0.0
var _acc_g := 0.0


func build(is_lite: bool) -> void:
	lite = is_lite
	top_level = true
	name = "VaFx"
	_cap = 160 if lite else 360
	_pm = _mat(SH_PART)
	_pm.render_priority = 3
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = _cap
	for i in _cap:
		_mm.set_instance_transform(i, FAR)
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_pmi = MultiMeshInstance3D.new()
	_pmi.multimesh = _mm
	_pmi.material_override = _pm
	_pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pmi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	_pmi.visible = false
	add_child(_pmi)
	var cone := _cone(10 if lite else 14, 6 if lite else 8)
	for i in 2:
		var m := _mat(SH_FLAME)
		m.set_shader_parameter("seed", 0.37 * float(i))
		m.render_priority = 4
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		mi.visible = false
		add_child(mi)
		_flames.append([mi, m])
	var strip := _strip()
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = SH_RIBBON
		m.render_priority = 2
		var mi := MeshInstance3D.new()
		mi.mesh = strip
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
		mi.visible = false
		add_child(mi)
		var pts := PackedVector4Array()
		pts.resize(RN)
		_ribs.append([mi, m, pts])
	_ring = MeshInstance3D.new()
	_ring.mesh = q
	_ring_m = _mat(SH_RING)
	_ring_m.render_priority = 4
	_ring.material_override = _ring_m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func _mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz", NZ)
	return m


## 锥筒：沿 −z、长 1、半径 1（和 vh_fx 一样）
func _cone(seg: int, rows: int) -> ArrayMesh:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for j in rows + 1:
		for i in seg + 1:
			var a := float(i) / float(seg) * TAU
			P.append(Vector3(cos(a), sin(a), -float(j) / float(rows)))
			N.append(Vector3(cos(a), sin(a), 0.0))
			U.append(Vector2(float(i) / float(seg), float(j) / float(rows)))
	for j in rows:
		for i in seg:
			var o := j * (seg + 1) + i
			I.append_array(PackedInt32Array([o, o + 1, o + seg + 1, o + 1, o + seg + 2, o + seg + 1]))
	var a2: Array = []
	a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = P
	a2[Mesh.ARRAY_NORMAL] = N
	a2[Mesh.ARRAY_TEX_UV] = U
	a2[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	return m


func _strip() -> ArrayMesh:
	var P := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for i in RN:
		for s in 2:
			P.append(Vector3(float(s), 0.0, float(i)))
			U.append(Vector2(float(i), float(s)))
	for i in RN - 1:
		I.append_array(PackedInt32Array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2]))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P
	a[Mesh.ARRAY_TEX_UV] = U
	a[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ====================================================================
# 生粒子（格式同 vh_fx.emit / vh_part.gdshader）
# ====================================================================

func emit(type: int, p: Vector3, v: Vector3, life: float, s0: float, s1: float, tint: Color, drag := 0.0, acc := 0.0, stretch := 0.0, ground := -1.0e4) -> void:
	_mm.set_instance_transform(_head, Transform3D(Basis(v, Vector3(s0, s1, drag), Vector3(acc, stretch, now)), p))
	_mm.set_instance_color(_head, tint)
	_mm.set_instance_custom_data(_head, Color(life, float(type), _rng.randf(), ground - p.y if ground > -1.0e3 else -50.0))
	_head = (_head + 1) % _cap
	_last_born = maxf(_last_born, now + life)


func _r(a := 1.0) -> Vector3:
	return Vector3(_rng.randf_range(-a, a), _rng.randf_range(-a, a), _rng.randf_range(-a, a))


func smoke(p: Vector3, v: Vector3, s0: float, s1: float, life: float, tint := Color(1, 1, 1, 0.7), ground := -1.0e4) -> void:
	emit(SMOKE, p, v, life, s0, s1, tint, 1.6, 0.6, 0.0, ground)


func glow(p: Vector3, r: float, life: float, col: Color) -> void:
	emit(GLOW, p, Vector3.ZERO, life, r * 0.7, r, col)


func sparks(p: Vector3, dir: Vector3, n: int, speed: float, tint := Color(1.0, 0.62, 0.18), ground := -1.0e4) -> void:
	for i in (n + 1) / 2 if lite else n:
		var v := (dir + _r(0.55)).normalized() * speed * _rng.randf_range(0.4, 1.2) + Vector3(0, _rng.randf_range(0.5, 3.0), 0)
		emit(SPARK, p + _r(0.15), v, _rng.randf_range(0.25, 0.6), 0.06, 0.02, tint, 0.6, -16.0, 1.0, ground)


func chips(p: Vector3, dir: Vector3, n: int, speed: float, cols: Array, ground := -1.0e4) -> void:
	for i in (n + 1) / 2 if lite else n:
		var v := (dir + _r(0.8)).normalized() * speed * _rng.randf_range(0.3, 1.1) + Vector3(0, _rng.randf_range(2.0, 6.0), 0)
		emit(CHIP, p + _r(0.3), v, _rng.randf_range(0.7, 1.3), 0.16 * _rng.randf_range(0.6, 1.4), 0.13, cols[_rng.randi() % cols.size()], 0.5, -15.0, 0.0, ground)


## 落地 / 起飞：一圈尘
func dust_ring(p: Vector3, k: float) -> void:
	var n := clampi(int(8.0 + 10.0 * k), 6, 18)
	if lite:
		n = n * 2 / 3
	for i in n:
		var a := TAU * (float(i) + _rng.randf() * 0.6) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		smoke(p + d * 0.9 + Vector3(0, 0.2, 0), d * _rng.randf_range(4.0, 8.0) * (0.6 + 0.5 * k), 0.6, 2.3 + k, _rng.randf_range(0.5, 0.9), Color(0.93, 0.91, 0.88, 0.5), p.y)


## 推进点火 / 破音障：往后荡开的一圈气浪
func ring(xf: Transform3D, size: float, col: Color, carry: Vector3) -> void:
	_ring_t = 0.0
	_ring.global_transform = xf
	_ring.scale = Vector3.ONE * size
	_ring_m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	_ring_v = carry


func splash(p: Vector3, v: Vector3, k: float) -> void:
	for i in 3 if lite else 7:
		emit(DROP, p + _r(0.6), v * 0.2 + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(2.0, 7.0) * k, _rng.randf_range(-3, 3)), 0.7, 0.10, 0.24, Color.WHITE, 0.3, -14.0)
	smoke(p + Vector3(0, 0.3, 0), v * 0.15 + Vector3(0, 1.8 * k, 0), 0.6, 2.4, 0.6, Color(0.92, 0.97, 1.0, 0.5))


# ====================================================================
# 每帧
# ====================================================================

## c = va_craft、s = va_sim、on = 有人开着、dt
func tick(dt: float, c: Node3D, s: RefCounted, on: bool) -> void:
	now += dt
	var t: Dictionary = s.get("t")
	var cls := str(t["cls"])
	var xf := c.global_transform
	var vel: Vector3 = s.get("vel")
	var v := vel.length()
	var bk: float = s.get("boost_k")
	var e: float = s.get("e")
	var gc: float = s.get("gc")
	var p: Vector3 = s.get("pos")
	var gcol: Color = t["glow"]
	var gy := p.y + float(s.get("_bottom")) - gc      # 地面高
	# ---- 战机喷口火
	var nz: Array = t["nozzle"]
	var burn := 0.0
	if on and not nz.is_empty():
		burn = 0.25 + 0.35 * e + 0.85 * bk
	_fk = lerpf(_fk, burn, 1.0 - exp(-(16.0 if burn > _fk else 8.0) * dt))
	for i in 2:
		var f: MeshInstance3D = _flames[i][0]
		f.visible = _fk > 0.04 and not nz.is_empty()
		if f.visible:
			var at: Vector3 = nz[0]
			var sd := 1.0 if i == 0 else -1.0
			var ln := 0.8 + 1.6 * e + 2.6 * bk
			f.global_transform = xf * Transform3D(Basis.from_scale(Vector3(0.17, 0.17, ln)), Vector3(at.x * sd, at.y, at.z))
			var m: ShaderMaterial = _flames[i][1]
			m.set_shader_parameter("t", now)
			m.set_shader_parameter("power", clampf(_fk, 0.0, 1.2))
			m.set_shader_parameter("gold", 0.0)
	if _fk > 0.5 and not nz.is_empty():
		_acc_g += dt * 20.0
		while _acc_g > 1.0:
			_acc_g -= 1.0
			var at2: Vector3 = nz[0]
			glow(xf * Vector3(at2.x * (1.0 if _rng.randf() < 0.5 else -1.0), at2.y, at2.z - 0.4) + vel * 0.02, 0.9 * _fk, 0.08, Color(gcol.r, gcol.g, gcol.b, 0.45))
	# ---- 光带：御剑剑尾一条；战机急转 = 翼尖涡流；飞鸢推进 = 翼尖金光
	var box: Vector3 = (c.get("def") as Dictionary)["box"]
	var bank: float = s.get("bank")
	var yr: float = s.get("yaw_rate")
	if cls == "sword":
		# 剑尾一缕细光：平时淡，推进时亮一点、宽一点（不做成光柱：细、短、往后渐隐）
		var pw := clampf((v - 10.0) / 40.0, 0.0, 1.0) * 0.45 + 0.55 * bk
		_ribbon(0, xf * Vector3(0.0, 0.10, -box.y * 0.95), v, pw if on else 0.0, Vector3(gcol.r, gcol.g, gcol.b), dt, 0.045 + 0.035 * bk)
		_ribbon(1, Vector3.ZERO, 0.0, 0.0, Vector3.ZERO, dt, 0.0)
	elif cls == "jet" or cls == "vtol":
		var g_load := absf(yr) * v
		var pw := 0.0
		var col := Vector3(1.0, 1.0, 1.0)
		if cls == "jet":
			pw = clampf((g_load - 22.0) / 30.0, 0.0, 0.85) * clampf((v - 30.0) / 30.0, 0.0, 1.0)
		else:
			pw = 0.85 * bk
			col = Vector3(gcol.r, gcol.g, gcol.b)
		for i in 2:
			var sd := 1.0 if i == 0 else -1.0
			_ribbon(i, xf * Vector3(box.x * 0.96 * sd, box.z * 0.42, -0.1), v, pw if on else 0.0, col, dt, 0.06 if cls == "jet" else 0.10)
	else:
		_ribbon(0, Vector3.ZERO, 0.0, 0.0, Vector3.ZERO, dt, 0.0)
		_ribbon(1, Vector3.ZERO, 0.0, 0.0, Vector3.ZERO, dt, 0.0)
	# ---- 推进光点：御剑剑气、竹蜻蜓桨心、飞鸢机尾
	if bk > 0.2 and on:
		_acc_s += dt * (10.0 if lite else 26.0) * bk
		while _acc_s > 1.0:
			_acc_s -= 1.0
			var at3 := Vector3(_rng.randf_range(-0.35, 0.35), box.z * 0.6, _rng.randf_range(-box.y, box.y))
			if cls == "rotor":
				at3 = Vector3(_rng.randf_range(-0.2, 0.2), box.z * 0.5, 0.0)
			emit(SPARK, xf * at3, vel * 0.7 - xf.basis.z * 5.0 + _r(2.0), 0.4, 0.05, 0.015, gcol.lerp(Color.WHITE, 0.35), 0.8, 0.0, 1.0)
	# ---- 下洗气流：能悬停的机型离地近时把尘吹开（每秒最多 14 团）
	var hover := 1.0 - float(s.get("wing"))
	if on and hover > 0.3 and gc < 7.0 and not bool(s.get("over_water")):
		var k := (1.0 - gc / 7.0) * hover
		_acc_d += dt * 14.0 * k * (0.5 if lite else 1.0)
		while _acc_d > 1.0:
			_acc_d -= 1.0
			var a := _rng.randf() * TAU
			var d := Vector3(cos(a), 0.0, sin(a))
			smoke(Vector3(p.x, gy + 0.15, p.z) + d * _rng.randf_range(0.4, 1.4), d * _rng.randf_range(4.0, 8.0) + vel * 0.4, 0.5, 2.2, _rng.randf_range(0.5, 0.8), Color(0.95, 0.93, 0.90, 0.38 * k + 0.12), gy)
	# ---- 贴水面飞：水雾
	if on and bool(s.get("over_water")) and gc < 5.0 and v > 6.0:
		_acc_d += dt * (8.0 if lite else 20.0) * clampf(v / 40.0, 0.3, 1.0)
		while _acc_d > 1.0:
			_acc_d -= 1.0
			emit(DROP, Vector3(p.x, gy + 0.1, p.z) - vel * dt * _rng.randf() + _r(0.6), vel * 0.3 + Vector3(_rng.randf_range(-2, 2), _rng.randf_range(2.0, 5.0), _rng.randf_range(-2, 2)), 0.6, 0.10, 0.22, Color.WHITE, 0.3, -12.0)
			if _rng.randf() < 0.35:
				smoke(Vector3(p.x, gy + 0.3, p.z), vel * 0.25 + Vector3(0, 1.2, 0), 0.6, 2.4, 0.7, Color(0.93, 0.97, 1.0, 0.45))
	# ---- 风丝：镜头前面的空气
	if on and v > 26.0 and (not lite or bk > 0.3):
		_acc_w += dt * (6.0 + 22.0 * bk) * clampf((v - 26.0) / 30.0, 0.2, 1.4)
		while _acc_w > 1.0:
			_acc_w -= 1.0
			var dir := vel / maxf(v, 1.0)
			var rt := dir.cross(Vector3.UP).normalized()
			var up := rt.cross(dir)
			var a := _rng.randf() * TAU
			var rr := _rng.randf_range(3.0, 8.0)
			var q := c.global_position + dir * _rng.randf_range(4.0, 30.0) + (rt * cos(a) + up * sin(a)) * rr
			emit(WIND, q, -dir, 0.30, 0.022, 0.016, Color(1, 1, 1, 0.28 + 0.25 * bk), 1000.0, 0.0, 2.5 + v * 0.05)
	# ---- 气浪圈
	_ring_t += dt
	_ring.visible = _ring_t < 0.45
	if _ring.visible:
		_ring_m.set_shader_parameter("u", clampf(_ring_t / 0.45, 0.0, 1.0))
		_ring.global_position += _ring_v * dt
	_pmi.visible = now < _last_born
	if _pmi.visible:
		_pm.set_shader_parameter("now", now)
		_pm.set_shader_parameter("amb", amb)


## 不在开的时候（停着 / 收起来了）：只让还在飞的粒子播完
func idle(dt: float) -> void:
	now += dt
	for f: Array in _flames:
		(f[0] as Node3D).visible = false
	_fk = 0.0
	for i in 2:
		_ribbon(i, Vector3.ZERO, 0.0, 0.0, Vector3.ZERO, dt, 0.0)
	_ring_t += dt
	_ring.visible = _ring_t < 0.45
	_pmi.visible = now < _last_born
	if _pmi.visible:
		_pm.set_shader_parameter("now", now)
		_pm.set_shader_parameter("amb", amb)


func _ribbon(i: int, p: Vector3, v: float, pw: float, col: Vector3, dt: float, width: float) -> void:
	var r: Array = _ribs[i]
	var mi: MeshInstance3D = r[0]
	var pts: PackedVector4Array = r[2]
	if pw <= 0.02 and not mi.visible:
		pts[0] = Vector4(p.x, p.y, p.z, 0.0)
		for q in range(1, RN):
			pts[q] = pts[0]
		r[2] = pts
		return
	var seg := clampf(v * 0.012, 0.2, 1.0)      # 20 节 × 最长 1 米：尾巴不超过 20 米
	var head := Vector3(pts[0].x, pts[0].y, pts[0].z)
	if pw > 0.02 and head.distance_to(p) > 25.0:
		for q in RN:
			pts[q] = Vector4(p.x, p.y, p.z, 0.0)
	var base := Vector3(pts[1].x, pts[1].y, pts[1].z)
	var d := base.distance_to(p)
	var n := 0
	while d > seg and n < RN:
		for q in range(RN - 1, 1, -1):
			pts[q] = pts[q - 1]
		base += (p - base) * (seg / d)
		pts[1] = Vector4(base.x, base.y, base.z, pw)
		d = base.distance_to(p)
		n += 1
	if pw > 0.02:
		pts[0] = Vector4(p.x, p.y, p.z, pw)
	var live := pw > 0.02
	for q in range(0 if not live else 1, RN):
		pts[q].w = move_toward(pts[q].w, 0.0, dt * 2.2) if not live else pts[q].w
		live = live or pts[q].w > 0.02
	r[2] = pts
	mi.visible = live
	if live:
		var m: ShaderMaterial = r[1]
		m.set_shader_parameter("pts", pts)
		m.set_shader_parameter("col", col)
		if width > 0.0:
			m.set_shader_parameter("width", width)


## 循环世界整个挪了一截
func shift(off: Vector3) -> void:
	for i in _cap:
		var tf := _mm.get_instance_transform(i)
		tf.origin += off
		_mm.set_instance_transform(i, tf)
	for r: Array in _ribs:
		(r[0] as MeshInstance3D).visible = false
		var pts: PackedVector4Array = r[2]
		for q in RN:
			pts[q] = Vector4(pts[q].x + off.x, pts[q].y + off.y, pts[q].z + off.z, 0.0)
		r[2] = pts


## 预热：每样都在镜头前画一下（小到看不见）
func warm(p: Vector3) -> void:
	for ty in 7:
		emit(ty, p, Vector3(0.01, 0.0, 0.0), 0.2, 0.004, 0.004, Color(1, 1, 1, 0.02), 0.0, 0.0, 0.01 if ty == WIND or ty == SPARK else 0.0, p.y - 1.0)
	for n: Node in get_children():
		if n is Node3D:
			(n as Node3D).visible = true
	for f: Array in _flames:
		(f[0] as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p)
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p)
	_pm.set_shader_parameter("now", now)


func warm_end() -> void:
	for n: Node in get_children():
		if n is Node3D:
			(n as Node3D).visible = false
