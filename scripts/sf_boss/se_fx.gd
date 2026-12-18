extends RefCounted
## SF-BOSS 旧金山 Boss「渊瞳」的特效：激光（照负责人给的参考图）、蓄力黑球、画出来的眼睛、压暗、预警、海面水柱。
## 只管看的，不判伤害。细碎（火星 / 余烬 / 光晕 / 冲击环）全用 NovaFx（nv.gd，说明 _tasks/nova_fx/README.md）；预警顺手登记给助战 AI（ba_threat.gd）。
## 节点挂在 Nv.root 下（Boss 删掉一起没），按战斗时间走。故意不写 class_name：const Fx := preload("res://scripts/sf_boss/se_fx.gd")。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Threat := preload("res://scripts/boss_aid/ba_threat.gd")
const SH_RAY := preload("res://shaders/sf_boss/sf_ray.gdshader")
const SH_ORB := preload("res://shaders/sf_boss/sf_orb.gdshader")
const SH_LANE := preload("res://shaders/sf_boss/sf_lane.gdshader")
const SH_IRIS := preload("res://shaders/sf_boss/sf_iris.gdshader")
const SH_DIM := preload("res://shaders/sf_boss/sf_dim.gdshader")
const SH_HALO := preload("res://shaders/sf_boss/sf_halo.gdshader")

## 虚空：白 → 冰蓝 → 蓝紫 → 品红紫 → 墨
const PAL := {
	"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.76, 0.91, 1.0), "c_body": Color(0.42, 0.42, 1.0),
	"c_deep": Color(0.78, 0.13, 0.80), "c_dark": Color(0.07, 0.02, 0.16), "band": 0.45,
}
## 预警：瞳孔的金 → 快打下来了
const PAL_LOOK := {
	"c_core": Color(1.0, 0.98, 0.88), "c_hot": Color(1.0, 0.86, 0.42), "c_body": Color(1.0, 0.62, 0.12),
	"c_deep": Color(0.86, 0.12, 0.36), "c_dark": Color(0.16, 0.02, 0.14), "band": 0.5,
}
const MAG := Color(1.0, 0.45, 0.9)
const ICE := Color(0.72, 0.9, 1.0)

static var lite := false
static var _tube: ArrayMesh = null


static func setup(parent: Node, is_lite: bool) -> void:
	lite = is_lite
	Nv.setup(parent, is_lite, PAL)
	Nv.set_palette(PAL)


static func ok() -> bool:
	return Nv.ok()


static func mat(sh: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", Nv.NZ_A)
	m.set_shader_parameter("nz_b", Nv.NZ_B)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## 沿长度分很多段的开口圆筒（半径 1、高 0~1）：激光的火舌要靠顶点甩出来
static func tube() -> ArrayMesh:
	if _tube != null:
		return _tube
	var n := 18 if lite else 30
	var rows := 30 if lite else 72
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows + 1:
		var v := float(j) / float(rows)
		for i in n + 1:
			var a := TAU * float(i) / float(n)
			var d := Vector3(cos(a), 0.0, sin(a))
			vs.append(d + Vector3.UP * v)
			ns.append(d)
			uv.append(Vector2(float(i) / float(n), v))
	for j in rows:
		for i in n:
			var k := j * (n + 1) + i
			idx.append_array(PackedInt32Array([k, k + 1, k + n + 2, k, k + n + 2, k + n + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_tube = ArrayMesh.new()
	_tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _tube


# ====================================================================
# 激光
# ====================================================================

## 激光：每帧问 from_fn() / to_fn()（世界坐标）。r = 芯的半径（米）。头 0.07 秒从一根细线胀到 1.5 倍再落回，尾 0.3 秒收回细线。
## 五层：深色暗套 → 撕成一段段的白炽芯 → 甩火舌的流丝鞘 → 速度线 → 炮口爆亮的蓝白团；另有沿炮身飞的火星、冰屑。
## 返回节点：meta "stop" = true 提前收；落点的效果由 sear() 放（knows 打在什么上）。opts：mouth（炮口团多大，0 不画）、slim（细激光：少两层）
static func ray(from_fn: Callable, to_fn: Callable, r: float, life: float, opts := {}) -> Node3D:
	var slim := bool(opts.get("slim", false))
	var sd := randf() * 10.0
	var ms: Array[ShaderMaterial] = []
	var mis: Array[MeshInstance3D] = []
	var n := Nv.run(life, Callable())
	var layers := [[3, 1.7, 0], [0, 1.0, 3], [1, 2.3, 2], [1, 3.6, 1], [2, 4.6, 1]]
	if slim:
		layers = [[3, 1.6, 0], [0, 1.0, 3], [1, 2.4, 2]]
	for e: Array in layers:
		var m := mat(SH_RAY, {"mode": int(e[0]), "seed": sd + float(ms.size()) * 1.37})
		m.render_priority = int(e[2])
		ms.append(m)
		mis.append(Nv.mesh_node(tube(), m, n, 400.0))
	var mr := float(opts.get("mouth", 4.6))
	var orb: Node3D = null
	var om: ShaderMaterial = null
	if mr > 0.0:
		orb = Node3D.new()
		n.add_child(orb)
		orb.top_level = true
		om = mat(SH_ORB, {"seed": sd, "k": 0.0})
		om.render_priority = 5
		var qi := Nv.mesh_node(Nv.quad2(), om, orb, r * mr * 2.0)
		qi.sorting_offset = 30.0
		Nv.flare(from_fn.call(), r * mr * 1.15, 0.3, {"rays": 1.2, "spikes": 1.0, "spike_n": 8.0, "streak": 1.4, "ring": 0.6, "core_r": 0.09, "power": 0.75})
	var st := {"acc": 0.0, "out": -1.0}
	n.tick = func(nd: Node3D, t: float, dt: float) -> void:
		var a: Vector3 = from_fn.call()
		var b: Vector3 = to_fn.call()
		var d := b - a
		var l := maxf(d.length(), 0.5)
		var dir := d / l
		if bool(nd.get_meta("stop", false)) and float(st["out"]) < 0.0:
			st["out"] = t
		var tail := clampf((life - t) / 0.3, 0.0, 1.0)
		if float(st["out"]) >= 0.0:
			tail = minf(tail, 1.0 - clampf((t - float(st["out"])) / 0.25, 0.0, 1.0))
			if tail <= 0.0:
				nd.queue_free()
				return
		var k := clampf(t / 0.07, 0.0, 1.0) * tail
		# 放出来那一下胀到一倍半，再落回；之后一直细细地抖
		var fat := (0.12 + 0.88 * k) * (1.0 + 0.55 * maxf(1.0 - t / 0.22, 0.0)) * (1.0 + 0.05 * sin(t * 61.0) + 0.04 * sin(t * 37.0))
		nd.global_transform = Transform3D(Nv.ybasis(d), a)
		for i in ms.size():
			var rr := r * float((layers[i] as Array)[1]) * fat
			ms[i].set_shader_parameter("t", t)
			ms[i].set_shader_parameter("k", k)
			ms[i].set_shader_parameter("zl", l / maxf(r, 0.1))
			mis[i].scale = Vector3(rr, l, rr)
		if orb != null:
			orb.global_position = a + dir * r * 0.6
			orb.scale = Vector3.ONE * r * mr * (1.0 + 0.6 * maxf(1.0 - t / 0.2, 0.0))
			om.set_shader_parameter("t", t)
			om.set_shader_parameter("burst", clampf(0.42 + 0.06 * sin(t * 47.0) + (1.0 - tail) * 0.55, 0.05, 1.0))
		st["acc"] = float(st["acc"]) + dt * (20.0 if lite else 60.0) * k * (0.4 if slim else 1.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var side := Nv.rand_dir().cross(dir).normalized()
			var u := randf()
			var at := a + dir * l * u * u + side * r * randf_range(0.8, 2.0)
			var q := randf()
			if q < 0.55:
				Nv.emit(Nv.SPARK, at, dir * randf_range(70.0, 170.0) + side * randf_range(3.0, 14.0), randf_range(0.16, 0.36), r * 0.34, r * 0.06, 1.0, 1.0, 0.0, 2.2, 0.0,
						MAG if randf() < 0.5 else ICE)
			elif q < 0.8:
				Nv.emit(Nv.TONGUE, at, dir * randf_range(30.0, 60.0) + side * randf_range(10.0, 24.0), randf_range(0.16, 0.3), r * 0.9, r * 0.2, 0.75, 1.0, 0.0, 1.2, 0.0, MAG)
			else:
				Nv.emit(Nv.EMBER, at, side * randf_range(4.0, 12.0) + dir * randf_range(6.0, 24.0), randf_range(0.4, 0.9), r * 0.2, r * 0.08, 1.0, 1.5, 2.0)
	return n


## 激光烧在地上 / 东西上的那一点：p 每帧给。一团往回溅的火星 + 光晕（调用方每 0.03~0.05 秒叫一次）
static func sear(p: Vector3, back: Vector3, r: float) -> void:
	if not ok():
		return
	Nv.emit(Nv.GLOW, p, Vector3.ZERO, 0.12, r * 5.5, r * 3.0, 0.7)
	Nv.sparks(p, 5, r * 16.0, clampf(r * 0.22, 0.25, 0.8), (back + Vector3.UP * 1.2).normalized(), 0.8, 0.55, -26.0, MAG if randf() < 0.45 else Color.WHITE)
	for i in Nv.cnt(2):
		Nv.emit(Nv.TONGUE, p, Vector3(randf_range(-1.0, 1.0), randf_range(1.2, 2.4), randf_range(-1.0, 1.0)) * r * 6.0, randf_range(0.2, 0.36), r * 0.7, r * 1.3, 0.5, 1.5, 0.0, 1.1)


## 蓄力黑球：跟着 pos_fn 走，dur 秒从一点长到 r（面片半宽，黑球本身约是它的四分之一）；四周的流光往里收。到点不自己炸，ray() 的炮口团接上
static func orb(pos_fn: Callable, r: float, dur: float) -> Node3D:
	var m := mat(SH_ORB, {"seed": randf() * 10.0})
	m.render_priority = 6
	var g := Nv.gather(pos_fn.call(), r * 2.4, dur, ICE, false)
	var gw: WeakRef = weakref(g)
	var n := Nv.run(dur + 0.04, func(nd: Node3D, t: float, _dt: float) -> void:
		var p: Vector3 = pos_fn.call()
		nd.global_position = p
		var gg := gw.get_ref() as Node3D
		if gg != null:
			gg.global_position = p
		var u := clampf(t / dur, 0.0, 1.0)
		# 最后一小截往里一缩，再放：手上有「扣住」的那一下
		var pinch := 1.0 - 0.42 * smoothstep(0.86, 1.0, u)
		nd.scale = Vector3.ONE * r * (0.35 + 0.65 * u) * pinch * (1.0 + 0.03 * sin(t * 40.0) * u)
		m.set_shader_parameter("k", 1.0 - pow(1.0 - u, 2.0))
		m.set_shader_parameter("t", t), pos_fn.call())
	n.tree_exiting.connect(func() -> void:
		var gg := gw.get_ref() as Node3D
		if gg != null:
			gg.queue_free())
	var mi := Nv.mesh_node(Nv.quad2(), m, n, r * 2.0)
	mi.sorting_offset = 30.0
	return n


# ====================================================================
# 眼睛 / 虚影 / 压暗
# ====================================================================

## 一只画出来的眼睛（正对镜头），r = 半宽。meta：open / rage / look（世界坐标）/ power；不自己删
static func iris(pos: Vector3, r: float, slit := 0.16) -> Node3D:
	var m := mat(SH_IRIS, {"bill": true, "open": 0.0, "seed": randf() * 10.0, "slit": slit})
	m.render_priority = 1
	var n := Nv.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", float(nd.get_meta("open", 1.0)))
		m.set_shader_parameter("rage", float(nd.get_meta("rage", 0.0)))
		m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
		m.set_shader_parameter("look_w", nd.get_meta("look", Vector3.ZERO)), pos)
	n.scale = Vector3.ONE * r
	n.set_meta("open", 0.0)
	Nv.mesh_node(Nv.quad2(), m, n, r * 1.5)
	return n


## 贴地 / 贴海面的一只眼（r = 半宽）：meta open / rage / look2（Vector2）/ power；y 抬一点免得和地面打架
static func iris_flat(pos: Vector3, r: float, yaw := 0.0, slit := 0.16) -> Node3D:
	var m := mat(SH_IRIS, {"bill": false, "open": 0.0, "seed": randf() * 10.0, "slit": slit})
	m.render_priority = -1
	var n := Nv.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", float(nd.get_meta("open", 1.0)))
		m.set_shader_parameter("rage", float(nd.get_meta("rage", 0.0)))
		m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
		m.set_shader_parameter("look", nd.get_meta("look2", Vector2.ZERO)), pos)
	n.scale = Vector3.ONE * r
	n.rotation.y = yaw
	n.set_meta("open", 0.0)
	Nv.mesh_node(Nv.plane(), m, n, r)
	return n


## 地上的瞳印：贴地一只眼，dur 秒睁开 + 从金变红，红透了就打下来
static func mark(pos: Vector3, r: float, dur: float) -> Node3D:
	Threat.disc(pos, r, dur)
	Nv.sigil(pos, r, dur, {"pal": PAL_LOOK, "hold": 0.1, "kind": 2})
	var m := mat(SH_IRIS, {"bill": false, "seed": randf() * 10.0, "slit": 0.2})
	m.render_priority = -1
	var n := Nv.run(dur + 0.12, func(_nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / dur, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", smoothstep(0.0, 0.35, u))
		m.set_shader_parameter("rage", smoothstep(0.55, 1.0, u))
		m.set_shader_parameter("power", 0.95), pos + Vector3.UP * 0.34)
	n.rotation.y = randf() * TAU
	n.scale = Vector3.ONE * r
	Nv.mesh_node(Nv.plane(), m, n, r)
	return n


## 地面圆圈预警（金 → 红）
static func tele(pos: Vector3, r: float, dur: float, opts := {}) -> Node3D:
	if int(opts.get("kind", 0)) == 0:
		Threat.disc(pos, r, dur)
	if not opts.has("pal"):
		opts["pal"] = PAL_LOOK
	return Nv.sigil(pos, r, dur, opts)


## 瞄准线（金）+ 登记一条危险线。w = 打得到人的半宽
static func aim(a: Vector3, b: Vector3, dur: float, w := 1.6, thick := 0.35) -> Node3D:
	Threat.line(a, b, w, dur)
	return Nv.line(a, b, dur, thick, 0.08, PAL_LOOK)


## 贴地的一条道（w 米宽），dur 秒从 a 涨到 b，涨满 = 打下来
static func lane(a: Vector3, b: Vector3, dur: float, w := 4.0) -> Node3D:
	Threat.line(a, b, w * 0.5, dur)
	var d := b - a
	var l := maxf(d.length(), 1.0)
	var m := mat(SH_LANE, {"w": w, "len": l})
	m.render_priority = -1
	var n := Nv.run(dur + 0.15, func(_nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / dur, 0.0, 1.0))
		m.set_shader_parameter("fade", clampf((t - dur) / 0.15, 0.0, 1.0)), (a + b) * 0.5 + Vector3.UP * 0.3)
	var z := d / l
	var x := Vector3.UP.cross(z).normalized()
	n.global_basis = Basis(x, z.cross(x), z)
	var mi := Nv.mesh_node(Nv.plane(), m, n, l)
	mi.scale = Vector3(w * 0.5, 1.0, l * 0.5)
	return n


## 往外推的一圈虚空火浪（登记给 AI）
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Node3D:
	Threat.wave(cen, r0, v, h, life, bool(opts.get("air", false)))
	return Nv.wave(cen, r0, v, h, life, opts)


## 砸地 / 炸开：爆炸 + 光池 + 星闪
static func blast(p: Vector3, r: float, ground := true) -> void:
	Nv.explosion(p, r, ground, {"smoke": not lite})
	Nv.glints(p + Vector3.UP * r * 0.4, r * 1.3, 6, clampf(r * 0.28, 0.8, 2.6), 0.5, ICE)


## 贴着主镜头的压暗面片：meta "k" 目标强度，自己缓过去。挂在镜头上，调用方删
static func dim(cam: Camera3D) -> MeshInstance3D:
	var qi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	qi.mesh = qm
	var m := ShaderMaterial.new()
	m.shader = SH_DIM
	m.render_priority = -100
	qi.material_override = m
	qi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	qi.extra_cull_margin = 16384.0
	qi.position = Vector3(0.0, 0.0, -1.0)
	qi.visible = false
	qi.sorting_offset = -4000.0
	cam.add_child(qi)
	return qi


static func halo_mat() -> ShaderMaterial:
	var m := mat(SH_HALO)
	m.render_priority = -3
	return m


# ====================================================================
# 海
# ====================================================================

## 东西掉进海里：一圈白浪 + 往上冲的水柱（白 / 浅青的水花，不发光）
static func splash(p: Vector3, r: float) -> void:
	if not ok():
		return
	var w := Color(0.86, 0.95, 1.0)
	for i in Nv.cnt(int(9.0 + r)):
		var a := randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a)) * randf() * r * 0.7
		Nv.emit(Nv.SPARK, p + o, Vector3(o.x * 0.8, r * randf_range(2.6, 5.4), o.z * 0.8), randf_range(0.9, 1.7), r * 0.26, r * 0.1, 0.8, 0.5, -22.0, 1.6, 0.0, w)
	for i in Nv.cnt(6):
		var a2 := TAU * float(i) / 6.0 + randf()
		var o2 := Vector3(cos(a2), 0.0, sin(a2))
		Nv.emit(Nv.GLOW, p + o2 * r * 0.5 + Vector3.UP, o2 * r * 1.4 + Vector3.UP * r * 1.5, randf_range(0.8, 1.3), r * 0.9, r * 2.2, 0.22, 1.2, -5.0, 0.0, 0.0, w)
	Nv.ring(p + Vector3.UP * 0.4, r * 0.4, r * 2.8, 1.1, r * 0.8, 0.8)
