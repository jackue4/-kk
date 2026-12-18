extends RefCounted
## 涩谷 Boss「晶渊巨像」的特效（2026-12-15 第三版，说明 _tasks/city_boss/DESIGN.md「特效第三版」）。
## 负责人：「优化一下涉谷 boss 的激光特效，金门大桥的 boss 已经设计了一套类似的……做一些外表上的差异，不要一样，其它特效也按照这个风格化来调整」。
## 两套词汇：热 = 画出来的光道（激光 / 冲击环 / 刀幕 / 晶体里的火，着色器公用 cb_inc.gdshaderinc）；冷 = 天裂（黑蓝的裂口 + 蓝白电边）。
## 预警是冷的（裂开一道缝），打下来那一下是热的 —— 一眼分得出「快来了」和「正在打」。
## 只管看的，不判伤害；细碎（火星 / 余烬 / 碎片 / 光池）用 NovaFx（nv.gd）的粒子池；预警顺手登记给助战 AI（ba_threat.gd）。
## 节点挂在 Nv.root 下（Boss 删掉一起没），按战斗时间走。故意不写 class_name：const CbFx := preload("res://scripts/city_boss/cb_fx.gd")。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Threat := preload("res://scripts/boss_aid/ba_threat.gd")
const SH_RAY := preload("res://shaders/city_boss/cb_ray.gdshader")
const SH_BURST := preload("res://shaders/city_boss/cb_burst.gdshader")
const SH_WALL := preload("res://shaders/city_boss/cb_wall.gdshader")
const SH_GRING := preload("res://shaders/city_boss/cb_gring.gdshader")
const SH_SWEEP := preload("res://shaders/city_boss/cb_sweep.gdshader")
const SH_TELE := preload("res://shaders/city_boss/cb_tele.gdshader")
const SH_CAGE := preload("res://shaders/city_boss/cb_cage.gdshader")
const SH_CRACK := preload("res://shaders/city_boss/cb_crack.gdshader")
const SH_CRYSTAL := preload("res://shaders/city_boss/cb_crystal.gdshader")
const SH_RIFT := preload("res://shaders/city_boss/cb_rift.gdshader")
const SH_SCAR := preload("res://shaders/city_boss/cb_scar.gdshader")

## NovaFx 那边的五色温度：黄白 → 黄 → 珊瑚 → 绛红 → 靛蓝
const PAL := {
	"c_core": Color(1.0, 0.98, 0.86), "c_hot": Color(1.0, 0.80, 0.24), "c_body": Color(1.0, 0.34, 0.26),
	"c_deep": Color(0.62, 0.04, 0.34), "c_dark": Color(0.10, 0.05, 0.28), "band": 0.75,
}
## 冷的一套：白 → 冰蓝 → 蓝 → 品红紫 → 墨
const PAL_COLD := {
	"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.72, 0.87, 1.0), "c_body": Color(0.24, 0.36, 1.0),
	"c_deep": Color(0.62, 0.10, 0.66), "c_dark": Color(0.04, 0.02, 0.13), "band": 0.6,
}
const LAV := Color(0.86, 0.76, 1.0)
const YEL := Color(1.0, 0.88, 0.45)
const COR := Color(1.0, 0.42, 0.40)
const VIO := Color(0.62, 0.34, 1.0)
const ICE := Color(0.72, 0.88, 1.0)
## NovaFx 的粒子全场共用一套调色板（暖的），要冷色的火星 / 碎片就用染色硬扳过来：目标色 ÷ 调色板的「亮」色，芯自然还是白的
const ICE_T := Color(0.72, 1.10, 4.2)
const VIO_T := Color(0.62, 0.42, 4.2)
const LAV_T := Color(0.86, 0.95, 4.2)

static var lite := false
static var _tube_m: ArrayMesh = null
static var _cry_m: Dictionary = {}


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


## 沿长度分段的开口圆筒（半径 1、高 0~1，UV.x 绕一圈、UV.y 下 → 上）：炮口收细、刃往外甩都靠顶点
static func tube() -> ArrayMesh:
	if _tube_m != null:
		return _tube_m
	var n := 20 if lite else 32
	var rows := 24 if lite else 56
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows + 1:
		# 靠炮口（v = 0）那头密一点：收细的喇叭口在那儿
		var v := pow(float(j) / float(rows), 1.35)
		for i in n + 1:
			var a := TAU * float(i) / float(n)
			var d := Vector3(cos(a), 0.0, sin(a))
			vs.append(d + Vector3.UP * v)
			ns.append(d)
			uv.append(Vector2(float(i) / float(n), v))
	for j in rows:
		for i in n:
			var k := j * (n + 1) + i
			idx.append_array(PackedInt32Array([k, k + n + 2, k + 1, k, k + n + 1, k + n + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_tube_m = ArrayMesh.new()
	_tube_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _tube_m


# ====================================================================
# 光团 / 激光
# ====================================================================

## 一颗黄白的热球（正对镜头），r = 面片半宽（球本身约四成），life 秒里胀开、蚀掉；life < 0 = 一直亮着（调用方每帧改 scale、自己删）。
## opts：power（外面的软光）、smoke（紫烟）、cold（1 = 蓝白那一套）、pull
static func burst(pos: Vector3, r: float, life: float, opts := {}) -> Node3D:
	var m := mat(SH_BURST, {"seed": randf() * 10.0, "hold": 1.0 if life < 0.0 else 0.0, "power": float(opts.get("power", 1.0)),
			"smoke": float(opts.get("smoke", 1.0)), "cold": float(opts.get("cold", 0.0)), "pull": float(opts.get("pull", 0.6))})
	m.render_priority = 5
	var n := Nv.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if life > 0.0:
			var u := clampf(t / life, 0.0, 1.0)
			m.set_shader_parameter("k", u)
			nd.scale = Vector3.ONE * r * (0.55 + 0.45 * (1.0 - pow(1.0 - minf(u / 0.25, 1.0), 3.0)) + 0.12 * u), pos)
	n.scale = Vector3.ONE * r * 0.55
	var mi := Nv.mesh_node(Nv.quad2(), m, n, r * 2.0)
	mi.sorting_offset = 25.0
	return n


## 激光：每帧问 from_fn() / to_fn()（世界坐标），r = 光身半径（米）。头 0.07 秒从一根细线胀到 1.45 倍再落回，收的时候细成一根线。
## 三层：光身（硬边光道）+ 剥离的紫刃 + 品红软光；炮口一颗热球。返回节点：meta "stop" = true 提前收。
## opts：mouth（炮口球多大，× r；0 不画）、foot（落点那头撑开）、neck（炮口收细）、lean（少一层软光）
static func ray(from_fn: Callable, to_fn: Callable, r: float, life: float, opts := {}) -> Node3D:
	var sd := randf() * 10.0
	var foot := float(opts.get("foot", 0.0))
	var neck := float(opts.get("neck", 1.0))
	var layers := [[2, 2.9, 0], [0, 1.0, 2], [1, 1.45, 3], [1, 1.95, 1]]
	if lite or bool(opts.get("lean", false)):
		layers = [[2, 2.6, 0], [0, 1.0, 2], [1, 1.6, 3]]
	var ms: Array[ShaderMaterial] = []
	var mis: Array[MeshInstance3D] = []
	var n := Nv.run(life, Callable())
	for e: Array in layers:
		var m := mat(SH_RAY, {"mode": int(e[0]), "seed": sd + float(ms.size()) * 1.37, "foot": foot, "neck": neck})
		m.render_priority = int(e[2])
		ms.append(m)
		mis.append(Nv.mesh_node(tube(), m, n, 400.0))
	var mr := float(opts.get("mouth", 3.4))
	var ball: Node3D = null
	if mr > 0.0:
		ball = burst(from_fn.call(), r * mr, -1.0)
		ball.reparent(n)
		ball.top_level = true
	var st := {"acc": 0.0, "out": -1.0}
	n.tick = func(nd: Node3D, t: float, dt: float) -> void:
		var a: Vector3 = from_fn.call()
		var b: Vector3 = to_fn.call()
		var d := b - a
		var l := maxf(d.length(), 0.5)
		var dir := d / l
		if bool(nd.get_meta("stop", false)) and float(st["out"]) < 0.0:
			st["out"] = t
		var tail := clampf((life - t) / 0.26, 0.0, 1.0)
		if float(st["out"]) >= 0.0:
			tail = minf(tail, 1.0 - clampf((t - float(st["out"])) / 0.22, 0.0, 1.0))
			if tail <= 0.0:
				nd.queue_free()
				return
		var k := clampf(t / 0.07, 0.0, 1.0) * tail
		var fat := (0.06 + 0.94 * k * k) * (1.0 + 0.45 * maxf(1.0 - t / 0.2, 0.0)) * (1.0 + 0.035 * sin(t * 57.0))
		nd.global_transform = Transform3D(Nv.ybasis(d), a)
		for i in ms.size():
			var rr := r * float((layers[i] as Array)[1]) * fat
			ms[i].set_shader_parameter("t", t)
			ms[i].set_shader_parameter("k", k)
			ms[i].set_shader_parameter("zl", l / maxf(r, 0.1))
			mis[i].scale = Vector3(rr, l, rr)
		if ball != null and is_instance_valid(ball):
			ball.global_position = a
			ball.scale = Vector3.ONE * r * mr * (0.35 + 0.65 * k) * (1.0 + 0.5 * maxf(1.0 - t / 0.18, 0.0))
		# 沿炮身飞的细火星（黄的多，淡紫的少）
		st["acc"] = float(st["acc"]) + dt * (16.0 if lite else 48.0) * k
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var side := Nv.rand_dir().cross(dir).normalized()
			var u := randf()
			var at := a + dir * l * u * u + side * r * randf_range(0.9, 1.7)
			Nv.emit(Nv.SPARK, at, dir * randf_range(50.0, 130.0) + side * randf_range(4.0, 22.0), randf_range(0.18, 0.4), r * 0.24, r * 0.05, 1.0, 1.0, 0.0, 2.0, 0.0,
					Color.WHITE if randf() < 0.65 else LAV_T)
	return n


## 把一个世界坐标钉在特效根上（循环世界整体挪的时候一起挪）：ray() 的两头要不动的点就用它
static func fix(p: Vector3) -> Callable:
	var l := p - Nv.root.global_position
	return func() -> Vector3: return Nv.root.global_position + l if Nv.ok() else p


## 天上砸下来的一道激光：pos = 落点（地面），r = 判定半径，top = 从多高打下来。光身 + 落点一颗热球 + 一圈往外翻的光冠 + 火星 / 碎晶 / 烧痕
static func beam(pos: Vector3, r: float, top := 120.0, life := 0.62) -> void:
	if not ok():
		return
	ray(fix(pos + Vector3.UP * top), fix(pos + Vector3.UP * 0.2), r * 0.60, life, {"mouth": 0.0, "foot": 1.0, "neck": 1.0})
	burst(pos + Vector3.UP * r * 0.35, r * 1.75, life * 0.9, {"pull": 0.35, "smoke": 1.0})
	splash(pos, r * 0.75, r * 1.25, life * 0.95)
	gring(pos, r * 0.5, r * 3.0, 0.5, r * 1.3)
	Nv.sparks(pos + Vector3.UP, 16, r * 9.0, clampf(r * 0.13, 0.3, 0.9), Vector3.UP, 1.1, 0.7, -26.0)
	shards(pos + Vector3.UP, r * 0.10, 7)
	scorch(pos, r * 1.15, 1.6)


## 落点的光冠：一圈往外翻的短光道（cb_wall 起落很快的用法）。r 圈的半径、h 高
static func splash(pos: Vector3, r: float, h: float, life := 0.55) -> Node3D:
	var m := mat(SH_WALL, {"seed": randf() * 10.0, "solid": 0.30, "flare": 0.75, "circ": TAU * r * 1.4 / (h * 0.15), "grow": 0.02, "spin": 1.0 if randf() < 0.5 else -1.0})
	var n := Nv.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / life, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("grow", 0.25 + 0.75 * minf(t / 0.09, 1.0))
		m.set_shader_parameter("life", 1.0 - smoothstep(0.35, 1.0, u))
		nd.scale = Vector3(r * (0.75 + 0.75 * e), h * (0.55 + 0.45 * e) * (1.0 - 0.35 * u * u), r * (0.75 + 0.75 * e)), pos)
	n.scale = Vector3(r, h, r)
	Nv.mesh_node(Nv.tube(), m, n, maxf(r, h))
	return n


## 贴地冲击环：r0 → r1（米），life 秒（先快后慢）；w 拖尾宽
static func gring(pos: Vector3, r0: float, r1: float, life: float, w: float) -> Node3D:
	var m := mat(SH_GRING, {"seed": randf() * 10.0, "turns": float(clampi(int(TAU * (r0 + r1) * 0.5 / 18.0), 3, 14))})
	m.render_priority = -1
	var n := Nv.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / life, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.4)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("r", lerpf(r0, r1, e) / (r1 * 1.05))
		m.set_shader_parameter("w", w * (0.6 + 0.4 * e) / (r1 * 1.05))
		m.set_shader_parameter("k", smoothstep(0.35, 1.0, u)), pos + Vector3(0.0, 0.30, 0.0))
	var mi := Nv.mesh_node(Nv.plane(), m, n, r1)
	mi.scale = Vector3(r1 * 1.05, 1.0, r1 * 1.05)
	return n


## 砸过的地面：一片星形裂纹，缝里烧着，慢慢凉掉合上
static func scorch(pos: Vector3, r: float, life := 2.2) -> void:
	if not ok():
		return
	var m := mat(SH_SCAR, {"seed": randf() * 10.0})
	m.render_priority = -3
	var n := Nv.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)), pos + Vector3(0.0, 0.20, 0.0))
	n.rotation.y = randf() * TAU
	var mi := Nv.mesh_node(Nv.plane(), m, n, r)
	mi.scale = Vector3(r * 1.5, 1.0, r * 1.5)


## 碎晶：靛紫的亮片带着火星往外迸
static func shards(pos: Vector3, size: float, n: int, up := 1.0) -> void:
	if not ok():
		return
	Nv.shards(pos, n, size * 9.0 + 10.0, size * 0.75 + 0.25, up, VIO_T)
	Nv.shards(pos, maxi(n / 3, 1), size * 8.0 + 8.0, size * 0.6 + 0.2, up)


# ====================================================================
# 预警（都登记给助战 AI）
# ====================================================================

## 地面预警：r 米、dur 秒填满（填满 = 打下来）。opts：kind（0 整枚 / 1 影子 / 2 只画圈）、hold（填满后再留多久）。返回节点：可以提前删（招被打断）
static func tele(pos: Vector3, r: float, dur: float, opts := {}) -> Node3D:
	var kind := int(opts.get("kind", 0))
	var hold := float(opts.get("hold", 0.12))
	var m := mat(SH_TELE, {"seed": randf() * 10.0, "kind": float(kind), "lw": clampf(0.15 / maxf(r, 0.5), 0.0035, 0.03)})
	m.render_priority = -2
	var n := Nv.run(dur + hold, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		m.set_shader_parameter("appear", 1.0 - pow(1.0 - clampf(t / minf(0.3, dur * 0.4), 0.0, 1.0), 3.0))
		if t > dur:
			var u := (t - dur) / maxf(hold, 0.01)
			m.set_shader_parameter("fade", u)
			nd.scale = Vector3.ONE * (1.0 + u * 0.06), pos + Vector3(0.0, 0.24, 0.0))
	var mi := Nv.mesh_node(Nv.plane(), m, n, r)
	mi.scale = Vector3(r, 1.0, r)
	if kind != 2:
		Threat.disc(pos, r, dur, n)
	return n


## 立体预警筒：以 cen 为心、半径 r、世界高度 y0 ~ y1 的一圈，dur 秒从底涨到顶
static func warn_cyl(cen: Vector3, r: float, y0: float, y1: float, dur: float) -> Node3D:
	var h := maxf(y1 - y0, 0.5)
	var m := mat(SH_CAGE, {"seed": randf() * 10.0, "hgt": h, "circ": TAU * r})
	var n := Nv.run(dur, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		var e := 1.0 - pow(1.0 - clampf(t / 0.2, 0.0, 1.0), 3.0)
		nd.scale = Vector3(r * (0.7 + 0.3 * e), 1.0, r * (0.7 + 0.3 * e)), Vector3(cen.x, 0.0, cen.z))
	var mi := Nv.mesh_node(Nv.tube(), m, n, maxf(r, h))
	mi.position.y = y0
	mi.scale = Vector3(1.0, h, 1.0)
	Threat.cyl(cen, r, y0, y1, dur, n)
	return n


## 头顶裂开的一颗小天裂（正对镜头）：dur 秒里撕开、攒热，到点喷出激光再合上。half = 半宽
static func gate(pos: Vector3, half: float, dur: float) -> Node3D:
	var asp := 0.9
	var m := mat(SH_RIFT, {"bill": true, "asp": asp, "lite": true, "seed": randf() * 10.0, "open": 0.0, "tear": 0.0, "smoke": 0.6})
	var life := dur + 0.75
	var n := Nv.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var u := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
		var shut := 1.0 - smoothstep(dur + 0.30, life, t)
		# 先一道缝，后半程弹开；开火那一下再鼓一下
		var op := 0.06 + 0.94 * smoothstep(0.45, 0.80, u) + 0.25 * maxf(1.0 - absf(t - dur) / 0.14, 0.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("tear", smoothstep(0.0, 0.45, u) * (0.4 + 0.6 * shut))
		m.set_shader_parameter("open", op * shut)
		m.set_shader_parameter("heart", smoothstep(0.55, 1.0, u) * shut)
		m.set_shader_parameter("power", 1.0 + 1.2 * maxf(1.0 - absf(t - dur) / 0.2, 0.0)), pos)
	n.scale = Vector3(half, half * asp, 1.0)
	var mi := Nv.mesh_node(Nv.quad2(), m, n, half * 2.0)
	mi.sorting_offset = -8.0
	return n


# ====================================================================
# 圆柱波 / 刀幕
# ====================================================================

## 往外推的圆柱波（和 BkFx.wave 同一个接口）：从 r0 开始每秒长 v 米、life 秒；h = 打得到人的那段高度，上面再甩一截刃撑体积（不判定）。
## 地面波：cen.y = 墙底；opts.air = true：空中环，cen.y = 环的中线，判定带上下各 h/2。opts：vis（画出来的总高 / h）、flare、ground、kick。
## 当前半径写在 meta "r"
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Node3D:
	var air := bool(opts.get("air", false))
	var vis := float(opts.get("vis", 1.7 if air else 2.6))
	var hv := h * vis
	var r_ref := r0 + v * life * 0.4
	var m := mat(SH_WALL, {"seed": randf() * 10.0, "mirror": 1.0 if air else 0.0, "solid": 1.0 / vis, "flare": float(opts.get("flare", 0.05 if air else 0.14)),
			"circ": TAU * r_ref / maxf(h * 0.5, 0.2), "grow": 0.02, "spin": 1.0 if randf() < 0.5 else -1.0})
	var kick := bool(opts.get("kick", not air)) and not lite
	var want_ground := bool(opts.get("ground", not air))
	var gm: ShaderMaterial = null
	var r1 := r0 + v * life
	if want_ground:
		gm = mat(SH_GRING, {"seed": randf() * 10.0, "turns": float(clampi(int(TAU * r_ref / 20.0), 3, 16))})
		gm.render_priority = -1
	var st := {"kick": r0 + 4.0}
	var n := Nv.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		nd.set_meta("r", r)
		var lf := clampf((life - t) / 0.4, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("life", lf)
		m.set_shader_parameter("grow", 0.2 + 0.8 * clampf(t / 0.14, 0.0, 1.0))
		# 起势：前 0.08 秒从矮往上蹿（略过冲）
		var u := clampf(t / 0.08, 0.0, 1.0)
		var pop := u * (1.0 + 0.15 * sin(u * PI))
		nd.scale = Vector3(r, maxf(hv * pop, 0.01), r)
		if gm != null:
			gm.set_shader_parameter("t", t)
			gm.set_shader_parameter("r", r / (r1 * 1.03))
			gm.set_shader_parameter("w", minf(r * 0.5, 4.0 + h * 1.6) / (r1 * 1.03))
			gm.set_shader_parameter("k", 1.0 - lf)
		# 墙脚踢起碎晶和火星：按走过的距离放
		if kick and r >= float(st["kick"]) and t < life - 0.3:
			st["kick"] = r + 8.0
			for i in 3:
				var a := randf() * TAU
				var p := nd.global_position + Vector3(cos(a) * r, 0.4, sin(a) * r)
				shards(p, 0.5, 3, 1.0)
				Nv.sparks(p, 4, 14.0, 0.35, Vector3(cos(a), 0.9, sin(a)), 0.5, 0.5, -20.0), cen)
	n.set_meta("r", r0)
	n.scale = Vector3(r0, 0.01, r0)
	var mi := Nv.mesh_node(Nv.tube(), m, n, maxf(r1, hv))
	if air:
		mi.position.y = -0.5
	if gm != null:
		# 贴地那圈不跟着墙缩放：单独一个节点，跟波一起没
		var gn := Nv.run(life, Callable(), cen + Vector3(0.0, 0.28, 0.0))
		var gi := Nv.mesh_node(Nv.plane(), gm, gn, r1)
		gi.scale = Vector3(r1 * 1.03, 1.0, r1 * 1.03)
	Threat.wave(cen, r0, v, h, life, air, n)
	return n


## 回旋横扫的刀幕（接口同 BkFx.sweep）：刀头从 from_dir 那一侧起转一整圈，dur 秒
static func sweep(cen: Vector3, r: float, y0: float, y1: float, from_dir: Vector3, dur := 0.32, dir := 1.0) -> Node3D:
	var h := maxf(y1 - y0, 0.5)
	var dn := 1.0 if dir >= 0.0 else -1.0
	var m := mat(SH_SWEEP, {"seed": randf() * 10.0, "trail": 0.0, "dirn": dn, "aspect": TAU * r / h})
	m.render_priority = 2
	var u0 := fposmod(atan2(from_dir.z, from_dir.x) / TAU, 1.0)
	var fade := 0.30
	var st := {"a": 0.0}
	var n := Nv.run(dur + fade, func(nd: Node3D, t: float, dt: float) -> void:
		var k := clampf(t / dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.0)
		var head := u0 + dn * e * 1.02
		m.set_shader_parameter("head", head)
		m.set_shader_parameter("t", t)
		var tr := 0.55 * minf(e * 1.6, 1.0)
		if t > dur:
			tr *= clampf(1.0 - (t - dur) / fade, 0.0, 1.0)
		m.set_shader_parameter("trail", tr)
		var rr := r * (0.92 + 0.12 * e)
		nd.scale = Vector3(rr, 1.0, rr)
		# 刀头甩出去的火星
		if t < dur:
			st["a"] = float(st["a"]) + dt * (120.0 if lite else 340.0)
			var ha := head * TAU
			var rd := Vector3(cos(ha), 0.0, sin(ha))
			var tg := Vector3(-sin(ha), 0.0, cos(ha)) * dn
			while float(st["a"]) >= 1.0:
				st["a"] = float(st["a"]) - 1.0
				var p := nd.global_position + rd * rr + Vector3.UP * lerpf(y0, y1, randf())
				Nv.emit(Nv.SPARK, p, (tg + rd * randf_range(0.1, 0.8)) * randf_range(40.0, 100.0), randf_range(0.2, 0.5), 1.1, 0.2, 1.0, 1.4, -10.0, 1.6, 0.0,
						Color.WHITE if randf() < 0.7 else LAV_T), Vector3(cen.x, 0.0, cen.z))
	var mi := Nv.mesh_node(Nv.tube(), m, n, maxf(r, h))
	mi.position.y = y0
	mi.scale = Vector3(1.0, h, 1.0)
	return n


# ====================================================================
# 地缝 / 晶体
# ====================================================================

## 地缝：从 from 起往 dir 裂 len 米、宽 w 米。meta "reach"（0~1 裂到哪）/ "heat"（0 冷 → 1 冒热光）由出招那边控制，最后 0.45 秒自己合上
static func crack(from: Vector3, dir: Vector3, len: float, w: float, life: float) -> Node3D:
	var m := mat(SH_CRACK, {"seed": randf() * 10.0, "len": len, "wid": w, "reach": 0.0})
	m.render_priority = -2
	var n := Nv.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("heat", float(nd.get_meta("heat", 0.0)))
		m.set_shader_parameter("reach", float(nd.get_meta("reach", 1.0)))
		m.set_shader_parameter("fade", smoothstep(life - 0.45, life, t)), from + Vector3(0.0, 0.22, 0.0))
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var mi := Nv.mesh_node(Nv.plane(), m, n, len * 0.5)
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(len * 0.5, 1.0, w * 0.5)
	mi.position = d * len * 0.5
	n.set_meta("heat", 0.0)
	n.set_meta("reach", 0.0)
	return n


## 晶体网格（半径 1、高 1，底在原点、尖朝上；平面法线，UV.x 横过这个面 0~1、UV.y 底 → 尖）。cluster = 主晶旁边再斜着长两三根小的
static func crystal(cluster := false) -> ArrayMesh:
	var key := 1 if cluster else 0
	if _cry_m.has(key):
		return _cry_m[key]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var pieces: Array = [[Vector3.ZERO, Vector3(0.06, 1.0, -0.05), 1.0, 0.70, 6]]
	if cluster:
		pieces = [[Vector3(0.0, 0.0, 0.0), Vector3(0.05, 1.0, -0.04), 0.78, 0.66, 6],
				[Vector3(0.55, 0.0, 0.25), Vector3(1.25, 0.60, 0.45), 0.42, 0.62, 5],
				[Vector3(-0.45, 0.0, -0.35), Vector3(-1.15, 0.50, -0.75), 0.38, 0.60, 5],
				[Vector3(-0.15, 0.0, 0.55), Vector3(-0.45, 0.40, 1.20), 0.32, 0.60, 5]]
	for e: Array in pieces:
		var b: Vector3 = e[0]
		var tip: Vector3 = e[1]
		var rad: float = e[2]
		var sh: float = e[3]
		var sides: int = e[4]
		var ax := tip - b
		# 截面垂直于地面方向就行（高和粗后面还要各自缩放，别按轴转）
		var bot: Array[Vector3] = []
		var top: Array[Vector3] = []
		for i in sides:
			var a := TAU * (float(i) + 0.35 * sin(float(i) * 2.3)) / float(sides) + 0.3
			var rr := rad * (0.86 + 0.14 * sin(float(i) * 4.1 + rad * 9.0))
			bot.append(b + Vector3(cos(a), 0.0, sin(a)) * rr * 0.74)
			top.append(b + ax * (sh + 0.05 * sin(float(i) * 3.3)) + Vector3(cos(a), 0.0, sin(a)) * rr)
		for i in sides:
			var j := (i + 1) % sides
			var mid := (b + tip) * 0.5
			_tri(vs, ns, uv, [bot[i], bot[j], top[j]], [Vector2(0, 0), Vector2(1, 0), Vector2(1, sh)], mid)
			_tri(vs, ns, uv, [bot[i], top[j], top[i]], [Vector2(0, 0), Vector2(1, sh), Vector2(0, sh)], mid)
			_tri(vs, ns, uv, [top[i], top[j], tip], [Vector2(0, sh), Vector2(1, sh), Vector2(0.5, 1)], mid)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cry_m[key] = me
	return me


static func _tri(vs: PackedVector3Array, ns: PackedVector3Array, uv: PackedVector2Array, p: Array, q: Array, mid: Vector3) -> void:
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var c: Vector3 = p[2]
	# Godot 的正面 = 顺时针：法线朝外，不对就换两个点
	var nrm := (c - a).cross(b - a).normalized()
	var flip := nrm.dot((a + b + c) / 3.0 - mid) < 0.0
	if flip:
		nrm = -nrm
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		vs.append(p[i])
		ns.append(nrm)
		uv.append(q[i])


static func crystal_mat(heat := 0.6, glow := 0.0) -> ShaderMaterial:
	return mat(SH_CRYSTAL, {"heat": heat, "glow": glow, "seed": randf() * 10.0})


## 一排晶刺（一道地缝共用一个 MultiMesh，顶出 / 停 / 碎全在着色器里算）：先建空的，再用 row_spike() 一根根放
static func spike_row(at: Vector3, cap: int, life: float, span: float) -> Node3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = crystal(true)
	mm.instance_count = cap
	for i in cap:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, -9999.0, 0.0)))
		mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	var m := mat(SH_CRYSTAL, {"row": 1.0, "heat": 0.75})
	var n := Nv.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		nd.set_meta("t", t)
		m.set_shader_parameter("t", t), at)
	n.set_meta("t", 0.0)
	n.set_meta("i", 0)
	n.set_meta("mm", mm)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-span, -10.0, -span), Vector3(span * 2.0, 40.0, span * 2.0))
	n.add_child(mi)
	return n


## 在这一排里顶出一根：h 高、r 粗、停 hold 秒再碎；tilt 往 dir 歪
static func row_spike(row: Node3D, pos: Vector3, h: float, r: float, hold: float, dir: Vector3, tilt := 0.3) -> void:
	var mm := row.get_meta("mm") as MultiMesh
	var i := int(row.get_meta("i"))
	if mm == null or i >= mm.instance_count:
		return
	row.set_meta("i", i + 1)
	var side := Vector3(dir.x, 0.0, dir.z).normalized().cross(Vector3.UP)
	var b := Basis(side, -tilt) * Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(r, h, r))
	mm.set_instance_transform(i, Transform3D(b, pos - row.global_position - Vector3.UP * 0.4))
	mm.set_instance_custom_data(i, Color(float(row.get_meta("t")), hold, randf(), h))
	# 顶出来那一下：几条往上蹿的火舌 + 火星 + 碎晶
	for i2 in Nv.cnt(2):
		Nv.emit(Nv.TONGUE, pos + Vector3(randf_range(-1.0, 1.0), 0.3, randf_range(-1.0, 1.0)) * r, Vector3(dir.x * 6.0, h * randf_range(2.4, 3.6), dir.z * 6.0), 0.28, r * 1.1, r * 1.3, 0.55, 2.0, 0.0, 2.0)
	Nv.sparks(pos + Vector3.UP, 5, h * 3.0, 0.42, Vector3.UP + dir * 0.5, 0.5, 0.5, -26.0)
	if not lite:
		shards(pos + Vector3.UP, 0.5, 3)


# ====================================================================
# 晶矢 / 界钉 / 电索
# ====================================================================

## 晶矢（追踪弹）：一颗细长的晶体（尖朝 -Z）+ 一颗小热球 + 一条往后收尖的光道。位置 / 朝向由出招方每帧摆，出招方删
static func bolt_node() -> Node3D:
	var tm := mat(SH_RAY, {"mode": 0, "seed": randf() * 10.0, "zl": 19.0, "neck": 0.0, "foot": -1.7, "near_fade": 1.0})
	var hm := crystal_mat(0.55, 0.15)
	var n := Nv.run(-1.0, func(nd: Node3D, t: float, dt: float) -> void:
		tm.set_shader_parameter("t", t)
		hm.set_shader_parameter("t", t)
		var last: Vector3 = nd.get_meta("last", nd.global_position)
		var v := (nd.global_position - last) / maxf(dt, 0.001)
		nd.set_meta("last", nd.global_position)
		# 没射出去之前尾巴短短一截，飞起来拖长
		var tl := nd.get_meta("tail") as MeshInstance3D
		var want := 3.0 if v.length() < 12.0 else 16.0
		tl.scale.y = lerpf(tl.scale.y, want, clampf(dt * 9.0, 0.0, 1.0))
		tm.set_shader_parameter("zl", tl.scale.y / 0.9)
		if v.length() > 12.0 and randf() < dt * (14.0 if lite else 40.0):
			Nv.emit(Nv.SPARK, nd.global_position, v * 0.2 + Nv.rand_dir() * 5.0, 0.35, 0.4, 0.1, 1.0, 2.0, -4.0, 1.4, 0.0, Color.WHITE if randf() < 0.6 else VIO_T))
	var head := Nv.mesh_node(crystal(), hm, n)
	head.rotation.x = -PI * 0.5
	head.scale = Vector3(1.15, 5.8, 1.15)
	head.position.z = 2.0
	var tail := Nv.mesh_node(tube(), tm, n, 8.0)
	tail.rotation.x = PI * 0.5
	tail.scale = Vector3(0.9, 3.0, 0.9)
	tail.position.z = 1.2
	n.set_meta("tail", tail)
	var bm := mat(SH_BURST, {"hold": 1.0, "power": 0.5, "smoke": 0.35, "pull": 0.2, "seed": randf() * 10.0})
	bm.render_priority = 4
	var ball := Nv.mesh_node(Nv.quad2(), bm, n, 3.0)
	ball.scale = Vector3.ONE * 2.6
	ball.position.z = 1.8
	return n


## 打空 / 打中：一小团热光 + 碎晶
static func bolt_pop(pos: Vector3) -> void:
	if not ok():
		return
	burst(pos, 3.2, 0.34, {"smoke": 0.6, "power": 0.7})
	shards(pos, 0.5, 5)
	Nv.sparks(pos, 8, 22.0, 0.4)


## 两头都会动的一根电索（靛蓝的芯，蓝白电丝缠着跳）。一直在，调用方删
static func tether(from_fn: Callable, to_fn: Callable, r: float) -> Node3D:
	var m := mat(SH_RAY, {"mode": 3, "seed": randf() * 10.0, "near_fade": 1.0})
	var n := Nv.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
		var a: Vector3 = from_fn.call()
		var b: Vector3 = to_fn.call()
		var d := b - a
		var l := maxf(d.length(), 0.5)
		var g := minf(t / 0.35, 1.0)
		nd.global_transform = Transform3D(Nv.ybasis(d) * Basis.from_scale(Vector3(r, l * g, r)), a)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("zl", l / maxf(r, 0.05)))
	Nv.mesh_node(Nv.tube(), m, n, 200.0)
	return n


## 崩界的界钉：一根倒插的大晶体，悬着慢慢转，底下一圈标高度的环。一直在，调用方删
static func anchor(pos: Vector3, h := 10.0) -> Node3D:
	var m := crystal_mat(0.45, 0.0)
	var n := Nv.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("heat", 0.42 + 0.12 * sin(t * 5.0))
		nd.rotation.y = t * 0.8
		nd.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 5.0)), pos)
	var mi := Nv.mesh_node(crystal(true), m, n, h)
	mi.scale = Vector3(2.9, h, 2.9)
	mi.position.y = h * 0.28
	mi.rotation.x = PI
	# 背面再接一截短的：两头都是尖，不露平底
	var mb := Nv.mesh_node(crystal(), m, n, h)
	mb.scale = Vector3(2.4, h * 0.5, 2.4)
	mb.position.y = h * 0.26
	var rm := mat(SH_TELE, {"kind": 2.0, "seed": randf() * 10.0, "lw": 0.02, "fill": 0.35})
	var ri := Nv.mesh_node(Nv.plane(), rm, n, 6.0)
	ri.scale = Vector3(6.0, 1.0, 6.0)
	return n


# ====================================================================
# 组合：爆开 / 砸地
# ====================================================================

## 一下爆开（阶段转换 / 破部位 / 界钉出现）：热球 + 空间波动 + 火星碎晶。cold = 用天裂那套冷色
static func boom(pos: Vector3, r: float, cold := false) -> void:
	if not ok():
		return
	burst(pos, r * 1.15, 0.48, {"cold": 1.0 if cold else 0.0})
	Nv.flare(pos, r * 1.6, 0.26, {"rays": 1.2, "spikes": 0.8, "spike_n": 7.0, "streak": 1.2, "ring": 0.8, "core_r": 0.06, "power": 0.5, "pal": PAL_COLD if cold else PAL})
	Nv.sparks(pos, 16, r * 6.0, clampf(r * 0.10, 0.35, 1.4), Vector3.ZERO, 2.0, 0.7, -20.0, ICE_T if cold else Color.WHITE)
	shards(pos, clampf(r * 0.10, 0.4, 2.2), 9)


## 砸地 / 落地的一整套：热球 + 翻起来的光冠 + 贴地环 + 往上蹿的火舌 + 碎晶 + 紫烟 + 烧着的一摊
static func impact(p: Vector3, r: float, power := 1.0) -> void:
	if not ok():
		return
	burst(p + Vector3.UP * r * 0.22, r * (0.75 + 0.25 * power), 0.55, {"pull": 0.3, "smoke": 1.0})
	Nv.flare(p + Vector3.UP * r * 0.2, r * 1.5, 0.24, {"rays": 1.3, "spikes": 0.8, "spike_n": 7.0, "streak": 0.9, "ring": 0.0, "core_r": 0.06, "power": 0.45})
	splash(p, r * 0.62, r * 0.85 * power, 0.6)
	gring(p, r * 0.4, r * (1.7 + 0.6 * power), 0.55, r * 0.8)
	for i in Nv.cnt(int(12.0 + 12.0 * power)):
		var a := randf() * TAU
		var d := Vector3(cos(a), 0.0, sin(a))
		Nv.emit(Nv.TONGUE, p + d * r * randf_range(0.2, 0.7), (d * randf_range(0.8, 2.2) + Vector3.UP * randf_range(1.8, 3.8)) * r, randf_range(0.3, 0.55),
				r * 0.15, r * 0.20, randf_range(0.45, 0.75), 2.2, -4.0, 2.2)
	for i in Nv.cnt(6):
		var a2 := randf() * TAU
		var d2 := Vector3(cos(a2), 0.35, sin(a2))
		Nv.emit(Nv.SMOKE, p + d2 * r * 0.5, d2 * r * randf_range(0.9, 1.6), randf_range(0.7, 1.1), r * 0.5, r * randf_range(0.9, 1.3), 0.9, 1.8, 1.0, 0.0,
				randf_range(-0.5, 0.5))
	Nv.sparks(p + Vector3.UP, int(22.0 * power), r * 4.2, clampf(r * 0.045, 0.4, 1.2), Vector3.UP, 1.2, 0.9, -28.0)
	shards(p + Vector3.UP, clampf(r * 0.06, 0.6, 2.0), int(12.0 * power))
	scorch(p, r * 0.95, 2.6)
