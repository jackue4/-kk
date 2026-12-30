extends RefCounted
## 葬神剑主自己的几样特效（别的都用 NovaFx）：月牙剑气、闪电、落雷、掠影、碎剑。全是静态函数。故意不写 class_name。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Vfx0 := preload("res://scripts/vfx.gd")
const SH_BOLT := preload("res://shaders/sword_god/sg_bolt.gdshader")
const SH_ARC := preload("res://shaders/sword_god/sg_arc.gdshader")
const SH_TEAR := preload("res://shaders/sword_god/sg_tear.gdshader")
const SH_TELL := preload("res://shaders/sword_god/sg_tell.gdshader")
const SH_ROCK := preload("res://shaders/sword_god/sg_rock.gdshader")
const SH_SMASH := preload("res://shaders/sword_god/sg_smash.gdshader")
const SH_REND := preload("res://shaders/sword_god/sg_rend.gdshader")

## 虚空的紫：裂缝、二阶段、大招都用它
const PAL_RIFT := {"c_core": Color(1.0, 0.98, 1.0), "c_hot": Color(0.98, 0.76, 1.0), "c_body": Color(0.70, 0.28, 1.0), "c_deep": Color(0.30, 0.08, 0.74), "c_dark": Color(0.055, 0.01, 0.19), "band": 0.5}

static var _rock: ArrayMesh = null
static var _strip: ArrayMesh = null
static var _smash: ArrayMesh = null


## 出刀平面：朝 fwd 站，刀从右往左平扫 = roll 0；从上往下劈 = roll -90
static func plane(fwd: Vector3, roll_deg: float) -> Basis:
	var z := -fwd.normalized()
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 1e-4:
		x = Vector3.RIGHT
	x = x.normalized()
	var b := Basis(x, z.cross(x).normalized(), z)
	return Basis(fwd.normalized(), deg_to_rad(roll_deg)) * b


## 一弯飞出去的月牙：tick(节点, 走了几秒, dt) 每帧给调用方判命中。返回节点，global_basis 的 -Z = 飞的方向、X = 弯的横向
static func crescent(from: Vector3, dir: Vector3, roll_deg: float, r: float, v: float, life: float, pal: Dictionary, tick: Callable) -> Nv.Fx:
	var m := Nv.mat(Nv.SH_SLASH, {"seed": randf() * 10.0, "urep": 1.6, "head": 1.04, "tail": 2.2, "k": 0.0}, pal)
	m.render_priority = 1
	var d := dir.normalized()
	var n := Nv.run(life, func(nd: Nv.Fx, t: float, dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf((t - life * 0.78) / (life * 0.22), 0.0, 1.0))
		if not nd.has_meta("hold"):                      # 碰到人、等晚按的弹反（sg_volley.hold）：停在那儿
			nd.global_position += d * v * dt
		if randf() < (0.35 if Nv.lite else 0.8):
			var o := nd.global_basis.x.normalized() * randf_range(-r, r)
			Nv.emit(Nv.SPARK, nd.global_position + o, -d * randf_range(2.0, 8.0), 0.35, 0.28, 0.05, 0.8, 1.0, 0.0, 2.0, 0.0, pal["c_hot"])
		if tick.is_valid():
			tick.call(nd, t, dt), from)
	n.global_basis = plane(d, roll_deg)
	# 弯月：弧心退到后面，弧顶正好在节点原点
	var mi := Nv.mesh_node(Nv.arc_mesh(2.1, 0.52), m, n, r * 2.0)
	var rr := r / sin(1.05)
	mi.scale = Vector3.ONE * rr
	mi.rotation.y = (PI - 2.1) * 0.5
	mi.position = Vector3(0.0, 0.0, rr)
	return n


## 月牙扫到没有：c = 主角中心；half = 弯的半宽
static func crescent_near(nd: Node3D, c: Vector3, half: float, thick := 1.15) -> bool:
	var l := nd.global_transform.affine_inverse() * c
	var bend := 0.35 * l.x * l.x / maxf(half, 0.1)
	return absf(l.x) < half + 0.35 and absf(l.y) < thick and absf(l.z - bend) < 1.5


## 一道折线闪电
static func bolt(a: Vector3, b: Vector3, w: float, life: float, col: Color, jag := 0.12, seg := 11) -> Nv.Fx:
	var im := ImmediateMesh.new()
	var m := ShaderMaterial.new()
	m.shader = SH_BOLT
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.render_priority = 3
	var d := b - a
	var l := d.length()
	var y := d / maxf(l, 0.01)
	var s := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var s2 := y.cross(s)
	var pts: Array[Vector3] = []
	for i in seg + 1:
		var u := float(i) / float(seg)
		var j := jag * l / float(seg) * 3.0 * sin(u * PI) if i > 0 and i < seg else 0.0
		pts.append(y * l * u + s * randf_range(-j, j) + s2 * randf_range(-j, j))
	for o: Vector3 in [s, s2]:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var u := float(i) / float(seg)
			im.surface_set_uv(Vector2(u, 0.0))
			im.surface_add_vertex(pts[i] - o * w)
			im.surface_set_uv(Vector2(u, 1.0))
			im.surface_add_vertex(pts[i] + o * w)
		im.surface_end()
	var n := Nv.run(life, func(_nd: Nv.Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)), a)
	Nv.mesh_node(im, m, n, 4.0)
	return n


## 落雷
static func thunder(p: Vector3, r: float, pal: Dictionary) -> void:
	var c: Color = pal["c_body"]
	for i in 2 if Nv.lite else 3:
		bolt(p + Vector3(randf_range(-6, 6), 70.0, randf_range(-6, 6)), p, 0.9 - 0.25 * float(i), 0.30 + 0.06 * float(i), c, 0.16, 15)
	Nv.flare(p + Vector3.UP * 1.0, r * 1.7, 0.26, {"power": 0.5, "pal": pal})
	Nv.ring(p, 0.5, r * 1.25, 0.45)
	Nv.sparks(p + Vector3.UP * 0.4, 16, 20.0, 0.3, Vector3.UP, 0.9, 0.5, -26.0, pal["c_hot"])
	Nv.light(p, r * 1.6, 0.5, c, 0.8)
	for i in 3:
		var a := randf() * TAU
		bolt(p + Vector3.UP * 0.3, p + Vector3(cos(a) * r, randf_range(0.2, 1.6), sin(a) * r), 0.18, 0.28, c, 0.25, 7)


## 瞬步掠过的影：沿路一把平行的速度线
static func streak(a: Vector3, b: Vector3, pal: Dictionary) -> void:
	var d := b - a
	var l := d.length()
	if l < 1.5:
		return
	var y := d / l
	for i in Nv.cnt(int(clampf(l * 1.6, 8.0, 40.0))):
		var p := a + d * randf() + Nv.rand_dir() * randf_range(0.2, 1.1) + Vector3.UP * 0.3
		Nv.emit(Nv.SPARK, p, y * randf_range(8.0, 22.0), randf_range(0.16, 0.36), randf_range(0.16, 0.4), 0.04, randf_range(0.6, 1.0), 2.0, 0.0, 3.2, 0.0, pal["c_hot"])


## 一柄剑碎掉
static func shatter(p: Vector3, up: Vector3, l: float, pal: Dictionary) -> void:
	for i in Nv.cnt(26):
		var q := p + up * l * randf()
		Nv.emit(Nv.SHARD, q, Nv.rand_dir() * randf_range(3.0, 13.0) + Vector3.UP * 4.0, randf_range(0.6, 1.2), randf_range(0.3, 0.8), 0.1, 0.9, 0.5, -24.0, 0.0, randf_range(-9.0, 9.0), pal["c_hot"])
	Nv.glints(p + up * l * 0.5, l * 0.5, 7, 1.6, 0.7, pal["c_hot"])
	Nv.flare(p + up * l * 0.4, l * 1.4, 0.3, {"power": 0.5, "pal": pal})
	Nv.ring(p, 0.5, l * 1.5, 0.5)


## 剑碰剑
static func clash(p: Vector3, dir: Vector3, k: float, pal: Dictionary) -> void:
	Nv.flare(p, 1.3 + 1.6 * k, 0.16, {"power": 0.35 + 0.25 * k, "pal": pal, "spike_n": 4.0, "ring": 0.0, "streak": 1.0})
	Nv.sparks(p, int(8 + 12 * k), 11.0 + 9.0 * k, 0.2, dir, 0.9, 0.4, -20.0, pal["c_hot"])


## 地上裂出去一道：reach 秒裂到头，life 秒里慢慢凉下去
static func rip(p: Vector3, dir: Vector3, l: float, w: float, life: float, reach := 0.6) -> void:
	# 只要 Nv.crack 的那条地面发光裂纹，不要它沿路拔的火舌
	var m := Nv.mat(Nv.SH_CRACK, {"seed": randf() * 10.0, "len": l, "wid": w})
	m.render_priority = -1
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var n := Nv.run(life, func(_nd: Nv.Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("reach", clampf(t / reach, 0.0, 1.0))
		m.set_shader_parameter("heat", clampf(1.0 - (t - life * 0.35) / (life * 0.6), 0.0, 1.0)), p + Vector3(0.0, 0.2, 0.0))
	var mi := Nv.mesh_node(Nv.plane(), m, n, l)
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(l * 0.5, 1.0, w * 0.5)
	mi.position = d * l * 0.5


# ====================================================================
# 2026-12-17 重做的一批：厚刀光、空间裂缝、收缩红圈、掀石头、裂地剑气、命中
# ====================================================================

## 一大弯厚刀光（参考图二）：以 cen 为圆心、半径 r、在 basis 的 XZ 平面上从 basis.x 起扫 span 弧度。fat 厚薄（1 = 很厚）
static func arc(cen: Vector3, basis: Basis, r: float, span: float, sweep: float, fade: float, pal: Dictionary, dirn := 1.0, fat := 1.0) -> Nv.Fx:
	var m := Nv.mat(SH_ARC, {"seed": randf() * 10.0, "head": 0.0, "tail": 1.0, "fat": fat}, pal)
	m.render_priority = 2
	var n := Nv.run(sweep + fade, func(_nd: Nv.Fx, t: float, _dt: float) -> void:
		var u := clampf(t / maxf(sweep, 0.01), 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("head", (1.0 - pow(1.0 - u, 2.0)) * 1.03)
		m.set_shader_parameter("k", clampf((t - sweep) / maxf(fade, 0.01), 0.0, 1.0)), cen)
	var b := basis.orthonormalized()
	if dirn < 0.0:
		b = Basis(b.x, b.y, -b.z)
	n.global_basis = b
	n.scale = Vector3.ONE * r
	Nv.mesh_node(Nv.arc_mesh(span, 0.36), m, n, r)
	return n


## 空间裂缝。cen 正中、face = 裂口朝哪边（看的人在那头）、w × h 米、roll 斜多少度。
## 返回节点：meta "goal" 0~1 要张到多大（调用方改）、"surge" 里面多亮；spd = 一秒张多少。life > 0 到点自己合上再删
static func tear(cen: Vector3, face: Vector3, w: float, h: float, roll_deg := 0.0, life := -1.0, spd := 2.2, opts := {}) -> Nv.Fx:
	var m := Nv.mat(SH_TEAR, {"sd": randf() * 10.0, "asp": w / h, "open": 0.0, "wide": float(opts.get("wide", 0.30)), "crack": float(opts.get("crack", 1.0)), "zk": float(opts.get("zk", 1.0))}, {"c_body": Color.WHITE})
	m.render_priority = int(opts.get("pri", -4))
	var st := {"o": 0.0, "sg": 0.0}
	var n := Nv.run(life + 0.5 if life > 0.0 else -1.0, func(nd: Nv.Fx, t: float, dt: float) -> void:
		var g := float(nd.get_meta("goal", 1.0))
		if life > 0.0 and t > life:
			g = 0.0
		var o := float(st["o"])
		# 一顿一顿地裂开：先猛撕，再慢慢张
		o = move_toward(o, g, dt * spd * (1.0 if g < o else (1.7 if o < 0.3 else 0.75)))
		st["o"] = o
		st["sg"] = lerpf(float(st["sg"]), float(nd.get_meta("surge", 0.0)), 1.0 - exp(-9.0 * dt))
		nd.visible = o > 0.001
		m.set_shader_parameter("open", clampf(o + sin(t * 31.0) * 0.006 * o, 0.0, 1.0))
		m.set_shader_parameter("surge", st["sg"])
		m.set_shader_parameter("t", t), cen)
	var z := face.normalized()
	var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length_squared() > 1e-4 else Vector3.RIGHT
	n.global_basis = Basis(z, deg_to_rad(roll_deg)) * Basis(x, z.cross(x).normalized(), z)
	var mi := Nv.mesh_node(Nv.quad1(), m, n, w)
	mi.scale = Vector3(w, h, 1.0)
	return n


## 裂开那一下炸出来的：玻璃碴、闪电、空间波动
static func tear_burst(cen: Vector3, face: Vector3, r: float, pal := PAL_RIFT) -> void:
	for i in Nv.cnt(34):
		var d := (Nv.rand_dir() + face * 0.9).normalized()
		Nv.emit(Nv.SHARD, cen + Nv.rand_dir() * r * 0.35, d * r * randf_range(0.5, 1.8), randf_range(0.7, 1.5), r * randf_range(0.02, 0.07), r * 0.01, 1.0, 0.8, -9.0, 0.0, randf_range(-9.0, 9.0), pal["c_hot"])
	Nv.flare(cen, r * 1.5, 0.35, {"power": 0.5, "pal": pal, "spike_n": 4.0, "streak": 1.3, "rays": 0.8})
	for i in 5:
		bolt(cen, cen + (Nv.rand_dir() - face * 0.1).normalized() * r * randf_range(0.8, 1.5), r * 0.012 + 0.05, 0.32, pal["c_body"], 0.24, 9)
	ripple(cen, r * 1.5, 0.6, 0.045)


## 空间波动一圈（电脑上真的把画面折一下，网页上画明暗波纹）
## 兼容档（网页）在虚空里不放屏幕扭曲：那边的屏幕贴图会采到换场景前的城市，糊一块楼在天上（sg_void 进出时开关）
static var no_warp := false


static func ripple(p: Vector3, r: float, life := 0.6, k := 0.06, col := Color(0.82, 0.66, 1.0)) -> void:
	if no_warp:
		return
	Vfx0.space_ring(p, r, col, life, k)


## 一圈立着的气浪：法线朝 nrm（飞剑破空、剑气穿过）。r0 > r1 = 往里收的提示圈：一直亮到收完
static func hoop(p: Vector3, nrm: Vector3, r0: float, r1: float, life: float, pal := PAL_RIFT) -> void:
	var m := Nv.mat(Nv.SH_RING, {"seed": randf() * 10.0, "turns": float(clampi(int(TAU * r1 / 9.0), 3, 12)), "heat": 0.9}, pal)
	var big := maxf(r0, r1) * 1.08                            # 网格按大的那头铺：只按 r1 铺的话往里收的圈画在网格外面，看不见
	var shrink := r0 > r1
	var n := Nv.run(life, func(_nd: Nv.Fx, t: float, _dt: float) -> void:
		var u := clampf(t / life, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.6)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("r", lerpf(r0, r1, u if shrink else e) / big)
		m.set_shader_parameter("w", maxf((r1 - r0) * 0.30, 0.6) / big)
		m.set_shader_parameter("k", smoothstep(0.80 if shrink else 0.25, 1.0, u)), p)
	n.global_basis = Nv.ybasis(nrm)
	Nv.mesh_node(Nv.plane(), m, n, big).scale = Vector3(big, 1.0, big)


## 出招提示：红圈从外面缩进来，缩到位 = 打下来。at() 给圈心（跟着它走）；heavy = 格不住的红招；stay = 缩到位以后再亮多久（弹反黄圈用）。返回节点（打断时删）
static func tell(at: Callable, lead: float, heavy := false, r := 3.4, stay := 0.0) -> Nv.Fx:
	var m := ShaderMaterial.new()
	m.shader = SH_TELL
	m.render_priority = 20
	m.set_shader_parameter("heavy", 1.0 if heavy else 0.0)
	var n := Nv.run(lead + stay + 0.2, func(nd: Nv.Fx, t: float, _dt: float) -> void:
		nd.global_position = at.call()
		m.set_shader_parameter("k", clampf(t / lead, 0.0, 1.0))
		m.set_shader_parameter("done", clampf((t - lead - stay) / 0.2, 0.0, 1.0)), at.call())
	n.scale = Vector3.ONE * r * (1.25 if heavy else 1.0)
	Nv.mesh_node(Nv.quad2(), m, n, 200.0)
	return n


static func _rock_mesh() -> ArrayMesh:
	if _rock != null:
		return _rock
	var c: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]:
		c.append(v * 0.5 * Vector3(0.75 + 0.4 * absf(sin(v.x * 3.1 + v.y * 5.3 + v.z)), 0.7 + 0.35 * absf(sin(v.z * 7.7 + v.x)), 0.7 + 0.5 * absf(cos(v.x * 2.0 + v.z * 4.1 + v.y))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in [[0, 1, 2, 3], [7, 6, 5, 4], [4, 5, 1, 0], [5, 6, 2, 1], [6, 7, 3, 2], [7, 4, 0, 3]]:
		for t: Array in [[0, 1, 2], [0, 2, 3]]:
			var a: Vector3 = c[f[t[0]]]
			var b: Vector3 = c[f[t[1]]]
			var d: Vector3 = c[f[t[2]]]
			var nn := (d - a).cross(b - a).normalized()
			for q: Vector3 in [a, b, d]:
				st.set_normal(nn)
				st.add_vertex(q)
	_rock = st.commit()
	return _rock


## 掀起来的石块。pts = 每块从哪起飞；vel(i) 给速度；delay(i) 晚几秒；size 米
static func rocks(n: int, at: Callable, vel: Callable, delay: Callable, s0: float, s1: float, life := 1.6, fall := -0.3) -> void:
	s1 = minf(s1, 2.4)
	if not Nv.ok():
		return
	n = Nv.cnt(n)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _rock_mesh()
	mm.instance_count = n
	var org: Vector3 = at.call(0)
	var mx := 0.0
	for i in n:
		var p: Vector3 = at.call(i)
		var v: Vector3 = vel.call(i)
		v = v.clamp(Vector3.ONE * -39.0, Vector3.ONE * 39.0)
		var d := float(delay.call(i))
		mx = maxf(mx, d)
		var s := lerpf(s0, s1, pow(randf(), 2.5))
		mm.set_instance_transform(i, Transform3D(Basis(Nv.rand_dir(), randf() * TAU).scaled(Vector3(s, s * randf_range(0.6, 1.1), s)), p - org))
		mm.set_instance_color(i, Color(v.x / 80.0 + 0.5, v.y / 80.0 + 0.5, v.z / 80.0 + 0.5, randf()))
		mm.set_instance_custom_data(i, Color(d, life * randf_range(0.7, 1.1), fall, randf()))
	var m := ShaderMaterial.new()
	m.shader = SH_ROCK
	m.set_shader_parameter("c_rim", Nv.pal["c_body"])
	var nd := Nv.run(life * 1.1 + mx, func(_nd: Nv.Fx, t: float, _dt: float) -> void: m.set_shader_parameter("t", t), org)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -120.0, Vector3.ONE * 240.0)
	nd.add_child(mi)


## 一圈炸开的石头
static func burst_rocks(p: Vector3, n: int, spd: float, s0: float, s1: float, dir := Vector3.UP, spread := 1.0) -> void:
	rocks(n, func(_i: int) -> Vector3: return p + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * spd * 0.06,
			func(_i: int) -> Vector3: return (Nv.rand_dir() * Vector3(1.0, 0.5, 1.0) * spread + dir * randf_range(0.5, 1.2)) * spd * randf_range(0.4, 1.0),
			func(_i: int) -> float: return randf() * 0.06, s0, s1, clampf(spd * 0.11, 0.9, 2.4))


static func _strip_mesh() -> ArrayMesh:
	if _strip != null:
		return _strip
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var n := 28
	for i in n + 1:
		var u := float(i) / float(n)
		var wob := sin(u * 17.0) * 0.5 + sin(u * 41.0) * 0.3
		for y in 2:
			vs.append(Vector3(wob * (0.5 + 0.5 * float(y)), float(y), -u))      # x 是左右歪多少（再乘宽），-Z 往前
			uv.append(Vector2(u, float(y)))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 3, k, k + 3, k + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_strip = ArrayMesh.new()
	_strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _strip


## 撕着地面冲出去的剑气（参考图三）：从 p 朝 dir 冲 l 米、高 h 米，reach 秒到头；头上顶着一道月牙刃，一路掀石头、拖丝、打闪。
## tick(剑锋位置, 走了几秒, dt) 每帧给调用方判命中
static func rend(p: Vector3, dir: Vector3, l: float, h: float, reach: float, pal: Dictionary, tick := Callable()) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var s := d.cross(Vector3.UP).normalized()
	var ms: Array[ShaderMaterial] = []
	var fade := 0.55
	var n := Nv.run(reach + fade, Callable(), p)
	n.global_basis = Basis(s, Vector3.UP, -d)
	for i in 2 if Nv.lite else 3:
		var m := Nv.mat(SH_REND, {"seed": randf() * 10.0, "len": l}, pal)
		m.render_priority = 1
		ms.append(m)
		var mi := Nv.mesh_node(_strip_mesh(), m, n, l)
		mi.scale = Vector3(h * 0.16 * (1.0 if i != 1 else -1.0), h * [1.0, 0.82, 0.62][i], l)
		mi.rotation.z = [0.0, 0.42, -0.42][i]
	# 头上那道月牙刃
	var cm := Nv.mat(SH_ARC, {"seed": randf() * 10.0, "head": 1.04, "tail": 2.2, "k": 0.0, "fat": 0.85}, pal)
	cm.render_priority = 2
	var bl := Nv.run(reach + 0.22, Callable(), p)
	bl.global_basis = plane(d, -90.0)
	var rr := h * 0.72
	var am := Nv.mesh_node(Nv.arc_mesh(2.3, 0.36), cm, bl, h * 2.0)
	am.scale = Vector3.ONE * rr
	am.rotation.y = (PI - 2.3) * 0.5
	am.position = Vector3(0.0, 0.0, rr * 0.8)
	var st := {"x": 0.0}
	var wb: WeakRef = weakref(bl)
	n.tick = func(_nd: Nv.Fx, t: float, dt: float) -> void:
		var u := clampf(t / reach, 0.0, 1.0)
		var x := (1.0 - pow(1.0 - u, 1.35)) * l
		for m in ms:
			m.set_shader_parameter("t", t)
			m.set_shader_parameter("reach", x / l * 1.01)
			m.set_shader_parameter("k", clampf((t - reach * 0.75) / (fade + reach * 0.25), 0.0, 1.0))
		var q := p + d * x
		var bd := wb.get_ref() as Node3D
		if bd != null:
			bd.global_position = q + Vector3.UP * h * 0.50
			cm.set_shader_parameter("t", t)
			cm.set_shader_parameter("k", clampf((t - reach) / 0.22, 0.0, 1.0))
		while u < 1.0 and float(st["x"]) < x:
			st["x"] = float(st["x"]) + (2.6 if Nv.lite else 1.3)
			var g := p + d * float(st["x"]) + s * randf_range(-1.0, 1.0)
			Nv.emit(Nv.SPARK, g, (Vector3.UP * randf_range(6, 18) + s * randf_range(-9, 9) - d * 5.0), randf_range(0.3, 0.6), 0.34, 0.05, 1.0, 1.2, -18.0, 2.4, 0.0, pal["c_hot"])
			if randf() < 0.45:
				Nv.emit(Nv.GLOW, g + Vector3.UP * 0.6, Vector3.UP * 2.0, 0.35, minf(h * 0.5, 2.6), minf(h * 0.8, 4.0), 0.30, 0.0, 0.0, 0.0, 0.0, pal["c_body"])
			if randf() < 0.16:
				bolt(g, g + s * randf_range(-5, 5) + Vector3.UP * randf_range(1.0, 4.0) - d * 3.0, 0.14, 0.22, pal["c_hot"], 0.28, 7)
		if tick.is_valid() and t <= reach + 0.05:
			tick.call(q, t, dt)
	rip(p, d, l, minf(h * 0.55, 2.4), reach + 2.2, reach)      # 裂纹自己带一道火墙，宽了就是一堵白火
	rocks(int(l * 1.7), func(_i: int) -> Vector3: return p + d * randf() * l + s * randf_range(-1.6, 1.6),
			func(_i: int) -> Vector3: return Vector3.UP * randf_range(7, 19) + s * randf_range(-9, 9) + d * randf_range(0, 9),
			func(_i: int) -> float: return randf() * reach, 0.2, 0.95, 1.5)


## 砍中：一道顺着刀的细长十字光 + 碎星 + 空间抖一下。k 0.5 轻 / 1 重 / 1.6 大
static func impact(c: Vector3, dir: Vector3, k: float, pal: Dictionary) -> void:
	Nv.flare(c, 1.5 + 2.6 * k, 0.12 + 0.10 * k, {"power": 0.30 + 0.22 * k, "pal": pal, "spike_n": 4.0, "ring": 0.0, "streak": 1.5, "rays": 0.4, "core_r": 0.05})
	Nv.sparks(c, int(6 + 12 * k), 13.0 + 11.0 * k, 0.24 + 0.1 * k, dir, 0.75, 0.42, -20.0, pal["c_hot"])
	if k >= 0.9:
		hoop(c, dir, 0.4, 2.6 + 2.4 * k, 0.28, pal)
		for i in Nv.cnt(int(8 * k)):
			Nv.emit(Nv.SHARD, c, (dir + Nv.rand_dir() * 0.8) * randf_range(6.0, 17.0) * k, randf_range(0.4, 0.8), 0.34, 0.06, 1.0, 1.0, -22.0, 0.0, randf_range(-9, 9), pal["c_hot"])
		ripple(c, 3.0 + 3.0 * k, 0.32, 0.05)


## 飞弹打中主角（2026-12-22 照负责人给的图，sg_smash.gdshader）：白热亮核 + 炸开的半透明冰晶片 + 穿过去往后卷的能量丝 + 橙色小方框 + 蓝色短光线。
## p 打中的地方；dir 飞弹飞的方向；k 大小；col 飞弹的颜色
static func smash(p: Vector3, dir: Vector3, k: float, col: Color) -> void:
	if _smash == null:
		_smash = _smash_mesh()
	var life := 0.62
	var m := ShaderMaterial.new()
	m.shader = SH_SMASH
	m.render_priority = 5
	m.set_shader_parameter("nz_a", Nv.NZ_A)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("life", life)
	# 挨打那一刻主角有顿帧、特效的钟也跟着停：从 0.05 秒那一格起步，定住时晶片已经炸开了，不是一个还没长出来的点
	m.set_shader_parameter("t", 0.05)
	var n := Nv.run(life - 0.05, func(_nd: Nv.Fx, t: float, _dt: float) -> void: m.set_shader_parameter("t", t + 0.05), p)
	n.global_basis = (Nv.ybasis(dir) * Basis(Vector3.UP, randf() * TAU)).scaled(Vector3.ONE * k)
	Nv.mesh_node(_smash, m, n, 8.0)
	ripple(p, 4.0 * k, 0.30, 0.045, col.lerp(Color.WHITE, 0.4))


static func _smash_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(v: Vector3, nrm: Vector3, ax: Vector3, rnd: float, uv: Vector2, kind: float, l: float) -> void:
		st.set_normal(nrm)
		st.set_color(Color(ax.x * 0.5 + 0.5, ax.y * 0.5 + 0.5, ax.z * 0.5 + 0.5, rnd))
		st.set_uv(uv)
		st.set_uv2(Vector2(kind, l))
		st.add_vertex(v)
	var quad := func(kind: float, ax: Vector3, rnd: float, l: float) -> void:
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			put.call(Vector3(c.x, c.y, 0.0), Vector3.UP, ax, rnd, c * 0.5 + Vector2(0.5, 0.5), kind, l)
	quad.call(4.0, Vector3.UP, 0.3, 1.0)
	# 能量丝
	var segs := 10 if Nv.lite else 18
	for i in 2 if Nv.lite else 4:
		var ph := TAU * float(i) / (2.0 if Nv.lite else 4.0) + rng.randf_range(-0.4, 0.4)
		var l := rng.randf_range(2.2, 3.6)
		var r := rng.randf()
		for j in segs:
			for c: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, -1), Vector2(1, 1), Vector2(0, 1)]:
				var e := (float(j) + c.x) / float(segs)
				put.call(Vector3(e, c.y, ph), Vector3.UP, Vector3.UP, r, Vector2(e, c.y * 0.5 + 0.5), 1.0, l)
	# 晶片：四棱、最宽处靠根；大致垂直于飞的方向炸开，偏前；长短差得大才像碎晶
	var cnt := 9 if Nv.lite else 17
	for i in cnt:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(cnt)
		var ax := Vector3(cos(a), rng.randf_range(-0.30, 0.75), sin(a)).normalized()
		var big := i % 4 == 0
		var l := rng.randf_range(1.5, 2.1) if big else rng.randf_range(0.55, 1.15)
		var r := rng.randf()
		var w := rng.randf_range(0.075, 0.105) if big else rng.randf_range(0.09, 0.15)
		var tw := rng.randf() * TAU
		var y1 := rng.randf_range(0.25, 0.42)
		for j in 4:
			var a0 := tw + TAU * float(j) / 4.0
			var a1 := a0 + TAU / 4.0
			var f0 := 1.0 if j % 2 == 0 else 0.5                    # 扁一点的菱形截面
			var f1 := 0.5 if j % 2 == 0 else 1.0
			var p0 := Vector3(cos(a0) * w * f0, y1, sin(a0) * w * f0)
			var p1 := Vector3(cos(a1) * w * f1, y1, sin(a1) * w * f1)
			for tip: float in [1.0, 0.0]:
				var q := Vector3(0.0, tip, 0.0)
				var nr := (p1 - p0).cross(q - p0).normalized()
				put.call(p0, nr, ax, r, Vector2(0.0, y1), 0.0, l)
				put.call(p1, nr, ax, r, Vector2(1.0, y1), 0.0, l)
				put.call(q, nr, ax, r, Vector2(0.5, tip), 0.0, l)
	for i in 4 if Nv.lite else 8:
		quad.call(2.0, Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 1.1), rng.randf_range(-1, 1)).normalized(), rng.randf(), rng.randf_range(4.0, 12.0))
	for i in 12 if Nv.lite else 26:
		quad.call(3.0, Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.2, 1.3), rng.randf_range(-0.8, 0.8)).normalized(), rng.randf(), rng.randf_range(8.0, 26.0))
	return st.commit()
