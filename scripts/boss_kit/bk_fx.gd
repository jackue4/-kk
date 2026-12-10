extends RefCounted
## boss_kit 特效库（2026-12-09 从涩谷 Boss 的 cb_fx.gd 抽出来；说明 _tasks/boss_kit/README.md）。
## 手法照负责人给的 Relink 视频（天降光柱 + 硬边预警圈、地面裂开透光、扩散的巨环、花瓣火团），画法走项目的动漫硬边风：
## 色阶硬切 + 墨线、镂空不半透明（着色器在 shaders/boss_kit/）。
## · 颜色走调色板：setup(父节点, {"core", "body", "deep", "ink", "hot"}) —— 下一个 Boss 换一套颜色就是另一种属性的特效；
## · 所有节点挂在 root 下（Boss 建、Boss 删掉一起没），动画按战斗时间走（Combat.cdt：顿帧时一起停）；
## · 同一时间只有一场 Boss 战（root / 调色板是静态的）。
## 12-09 第二版：「发出来的波是一个椭圆形，不是圆柱的效果，圆柱波的特效也不好看」→ wave() 改成有体积的圆柱波（判定带 + 速度线 + 两侧白边 +
## 内壁压暗 + 贴地一圈），横扫的预警换成立体预警筒 warn_cyl() + 刀幕 sweep()，光柱 beam() 换成五档芯 + 外圈往下流的速度线，晶体压深 + 墨描边。
## 故意不写 class_name：const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")。

const Combat := preload("res://scripts/combat.gd")
const ComicHit := preload("res://scripts/comic_hit.gd")
const SH_TELE := preload("res://shaders/boss_kit/bk_tele.gdshader")
const SH_CYL := preload("res://shaders/boss_kit/bk_cyl.gdshader")
const SH_GRING := preload("res://shaders/boss_kit/bk_gring.gdshader")
const SH_WARN := preload("res://shaders/boss_kit/bk_warn.gdshader")
const SH_SWEEP := preload("res://shaders/boss_kit/bk_sweep.gdshader")
const SH_BEAM := preload("res://shaders/boss_kit/bk_beam.gdshader")
const SH_CRACK := preload("res://shaders/boss_kit/bk_crack.gdshader")
const SH_CRYSTAL := preload("res://shaders/boss_kit/bk_crystal.gdshader")
const SH_HULL := preload("res://shaders/boss_kit/bk_hull.gdshader")
const SH_RIFT := preload("res://shaders/boss_kit/bk_rift.gdshader")
const SH_PETAL := preload("res://shaders/boss_kit/bk_petal.gdshader")

## 默认调色板（晶渊巨像的品红 / 紫）
const PAL_DEFAULT := {
	"core": Color(1.0, 0.95, 0.99),      # 白芯
	"body": Color(1.0, 0.22, 0.72),      # 本色
	"deep": Color(0.58, 0.28, 1.0),      # 暗部 / 梢
	"ink": Color(0.16, 0.04, 0.22),      # 墨线
	"hot": Color(1.0, 0.95, 0.98),       # 预警的前沿 / 呼吸
	"c_lit": Color(1.0, 0.42, 0.85),     # 晶体三档
	"c_mid": Color(0.76, 0.13, 0.6),
	"c_dark": Color(0.3, 0.07, 0.44),
}

static var root: Node3D = null
static var pal: Dictionary = PAL_DEFAULT.duplicate()
static var lite := false                 # 手机档：少画速度线 / 不套晶体描边 / 少踢碎块
static var _tube_m: ArrayMesh = null
static var _crystal_m: ArrayMesh = null
static var _plane_m: PlaneMesh = null
static var _quad_m: QuadMesh = null


## 一个按战斗时间跑的特效节点：每帧调 tick(node, t, dt)，到 life 秒自己删（life <= 0 = 不自己删）
class Fx extends Node3D:
	static var count := 0        # 自检 / 统计：现在挂着几个特效节点
	var t := 0.0
	var life := 1.0
	var tick: Callable

	func _enter_tree() -> void:
		count += 1

	func _exit_tree() -> void:
		count -= 1

	func _process(dt: float) -> void:
		var cdt: float = Combat.cdt(dt)
		t += cdt
		if tick.is_valid():
			tick.call(self, t, cdt)
		if life > 0.0 and t >= life:
			queue_free()


static func live() -> int:
	return Fx.count


## Boss 建好时调：特效根挂在 parent 下（top_level，世界坐标），换上这个 Boss 的调色板
static func setup(parent: Node, palette := {}, is_lite := false) -> void:
	pal = PAL_DEFAULT.duplicate()
	for k: String in palette:
		pal[k] = palette[k]
	lite = is_lite
	if root != null and is_instance_valid(root):
		return
	root = Node3D.new()
	root.name = "BkFx"
	root.top_level = true
	parent.add_child(root)
	root.global_transform = Transform3D.IDENTITY


static func clear() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null


static func ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


static func c(key: String) -> Color:
	return pal.get(key, PAL_DEFAULT.get(key, Color.WHITE))


static func run(life: float, tick: Callable, pos := Vector3.ZERO) -> Fx:
	var n := Fx.new()
	n.life = life
	n.tick = tick
	if ok():
		root.add_child(n)
		n.global_position = pos
	return n


static func mat(sh: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## 四色（core / body / deep / ink）都填好的材质：wave / sweep / beam / gring 共用
static func mat4(sh: Shader, params := {}) -> ShaderMaterial:
	var m := mat(sh, {"core": c("core"), "body": c("body"), "deep": c("deep"), "ink": c("ink")})
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func mesh_node(mesh: Mesh, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	parent.add_child(mi)
	return mi


## 晶体材质（三档 + 尖端白光），桌面档套一层墨描边（next_pass）。改 glow / cut 用 crystal_set
static func crystal_mat(glow := 0.0, outline := 0.14) -> ShaderMaterial:
	var m := mat(SH_CRYSTAL, {"glow": glow, "lit": c("c_lit"), "mid": c("c_mid"), "dark": c("c_dark"), "hot": c("core")})
	if not lite and outline > 0.0:
		m.next_pass = mat(SH_HULL, {"ink": c("ink"), "w": outline})
	return m


static func crystal_set(m: ShaderMaterial, key: String, v: float) -> void:
	m.set_shader_parameter(key, v)
	if key == "cut" and m.next_pass is ShaderMaterial:
		(m.next_pass as ShaderMaterial).set_shader_parameter("cut", v)


# ---------- 网格（第一次用到时搭，之后共用） ----------

## 半径 1、高 0~1 的开口圆筒（UV.x 绕一圈、UV.y 下 → 上），法线朝外
static func tube() -> ArrayMesh:
	if _tube_m != null:
		return _tube_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 96
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var quad := [[p0, u0, 0.0], [p1, u1, 0.0], [p1 + Vector3.UP, u1, 1.0], [p0, u0, 0.0], [p1 + Vector3.UP, u1, 1.0], [p0 + Vector3.UP, u0, 1.0]]
		for q: Array in quad:
			var p: Vector3 = q[0]
			st.set_normal(Vector3(p.x, 0.0, p.z).normalized())
			st.set_uv(Vector2(float(q[1]), float(q[2])))
			st.add_vertex(p)
	_tube_m = st.commit()
	return _tube_m


## 切面晶体：六棱柱（底 0、肩 0.72）+ 尖顶 1，半径 1；平面法线（每个面一个法线）
static func crystal() -> ArrayMesh:
	if _crystal_m != null:
		return _crystal_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	var rs := [1.0, 0.86, 1.0, 0.9, 1.0, 0.82]
	var bot: Array[Vector3] = []
	var sh: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / float(n) + 0.3
		var r: float = rs[i]
		bot.append(Vector3(cos(a) * r * 0.8, 0.0, sin(a) * r * 0.8))
		sh.append(Vector3(cos(a) * r, 0.72, sin(a) * r))
	var tip := Vector3(0.06, 1.0, -0.04)
	for i in n:
		var j := (i + 1) % n
		_tri(st, bot[i], bot[j], sh[j])
		_tri(st, bot[i], sh[j], sh[i])
		_tri(st, sh[i], sh[j], tip)
	_crystal_m = st.commit()
	return _crystal_m


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, cc: Vector3) -> void:
	# 外法线：从中轴往外（绕序按 Godot 的正面 = 顺时针，必要时翻过来）
	var nrm := (cc - a).cross(b - a).normalized()
	var mid := (a + b + cc) / 3.0
	if nrm.dot(Vector3(mid.x, 0.0, mid.z) + Vector3(0.0, maxf(mid.y - 0.72, 0.0), 0.0)) < 0.0:
		nrm = -nrm
		var tmp := b
		b = cc
		cc = tmp
	for p: Vector3 in [a, b, cc]:
		st.set_normal(nrm)
		st.add_vertex(p)


static func plane() -> PlaneMesh:
	if _plane_m == null:
		_plane_m = PlaneMesh.new()
		_plane_m.size = Vector2(2.0, 2.0)
	return _plane_m


static func quad() -> QuadMesh:
	if _quad_m == null:
		_quad_m = QuadMesh.new()
		_quad_m.size = Vector2(1.0, 1.0)
		_quad_m.center_offset = Vector3(0.0, 0.5, 0.0)
	return _quad_m


# ---------- 预警 ----------

## 地面圆形预警：r 米、dur 秒填满（填满 = 砸下来）。opts：sx / sz 椭圆、yaw、kind（0 预警 / 1 影子 / 2 只画圈）、col、hold（填满后再留多久）
## 返回节点：可以提前删（招被打断）
static func tele(pos: Vector3, r: float, dur: float, opts := {}) -> Fx:
	var m := mat(SH_TELE, {"col": opts.get("col", c("body")), "ink": c("ink"), "hot": c("hot"), "kind": float(opts.get("kind", 0)), "hatch": clampf(r * 1.3, 8.0, 40.0)})
	var hold := float(opts.get("hold", 0.08))
	var n := run(dur + hold, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		m.set_shader_parameter("t", t)
		if t > dur:
			nd.scale = Vector3.ONE * (1.0 + (t - dur) / maxf(hold, 0.01) * 0.06), pos + Vector3(0.0, 0.22, 0.0))
	var mi := mesh_node(plane(), m, n)
	mi.scale = Vector3(r * float(opts.get("sx", 1.0)), 1.0, r * float(opts.get("sz", 1.0)))
	mi.rotation.y = float(opts.get("yaw", 0.0))
	return n


## 立体预警筒：以 cen 为心、半径 r、离地 y0 ~ y1（世界高度）的一圈，dur 秒从下往上涨满（涨满 = 打下来）。横扫 / 「这一圈这个高度别待」用
static func warn_cyl(cen: Vector3, r: float, y0: float, y1: float, dur: float) -> Fx:
	var m := mat(SH_WARN, {"col": c("body"), "hot": c("hot"), "ink": c("ink"), "ribs": clampf(TAU * r / 5.0, 16.0, 64.0),
			"rim": clampf(1.2 / maxf(y1 - y0, 1.0), 0.02, 0.2)})
	var n := run(dur, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		var u := clampf(t / 0.18, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		nd.scale = Vector3(r * (0.7 + 0.3 * e), 1.0, r * (0.7 + 0.3 * e)), Vector3(cen.x, 0.0, cen.z))
	var mi := mesh_node(tube(), m, n)
	mi.position.y = y0
	mi.scale = Vector3(1.0, maxf(y1 - y0, 0.5), 1.0)
	return n


# ---------- 圆柱波 ----------

## 往外推的圆柱波：从 r0 开始每秒长 v 米、life 秒；h = 打得到人的那段高度（实心判定带），上面再蹿一截速度线撑体积（不判定）。
## 地面波：cen.y = 墙底；opts.air = true：空中环，cen.y = 环的中线，判定带上下各 h/2，速度线往上下两边。
## opts：vis（画出来的总高 / h，默认地面 2.6、空中 1.7）、flare（筒口外张）、ground（贴地一圈，地面波默认开）、kick（墙脚踢碎晶，默认开）。
## 当前半径写在节点的 meta "r" 里（出招的那边按它判中）
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Fx:
	var air := bool(opts.get("air", false))
	var vis := float(opts.get("vis", 1.7 if air else 2.6))
	var hv := h * vis
	var r_mid := r0 + v * life * 0.5
	# 火舌：一圈按周长每 4.5 米一列、八成的列有、根部占一列的九成宽（几乎连成一圈）—— 细了远看只剩一根根针、撑不起墙（12-09 小样 fx_lab 里比的）
	var cols := clampf(TAU * r_mid / (4.5 if not lite else 6.0), 18.0, 120.0)
	var m := mat4(SH_CYL, {"mirror": 1.0 if air else 0.0, "solid": 1.0 / vis, "flare": float(opts.get("flare", 0.06 if air else 0.12)),
			"cols": cols, "teeth": clampf(TAU * r_mid / 4.0, 20.0, 120.0), "density": 0.6 if lite else 0.8, "streak_w": 0.45, "grow": 0.0})
	var gm: ShaderMaterial = null
	var want_ground := bool(opts.get("ground", not air))
	var kick := bool(opts.get("kick", not air)) and not lite
	var st := {"kick": 0.0}
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		var r := r0 + v * t
		nd.set_meta("r", r)
		var lf := clampf((life - t) / 0.4, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("life", lf)
		m.set_shader_parameter("grow", clampf(t / 0.16, 0.0, 1.0))
		# 起势：前 0.08 秒判定带从矮往上蹿（略过冲）
		var u := clampf(t / 0.08, 0.0, 1.0)
		var pop := u * (1.0 + 0.15 * sin(u * PI))
		nd.scale = Vector3(r, maxf(hv * pop, 0.01), r)
		if gm != null:
			gm.set_shader_parameter("life", lf)
			gm.set_shader_parameter("band", clampf(5.0 / maxf(r, 1.0), 0.03, 0.6))
			var gn := nd.get_child(1) as Node3D
			gn.scale = Vector3.ONE / Vector3(1.0, maxf(hv * pop, 0.01), 1.0)
		# 墙脚踢起碎晶：按走过的距离放（不按时间），每 9 米两三块
		if kick and r >= float(st["kick"]) and t < life - 0.3:
			st["kick"] = r + 9.0
			for i in 2:
				var a := randf() * TAU
				shards(nd.global_position + Vector3(cos(a) * r, 0.3, sin(a) * r), 0.7, 2, 0.8), cen)
	n.set_meta("r", r0)
	var mi := mesh_node(tube(), m, n)
	if air:
		mi.position.y = -0.5
	mi.extra_cull_margin = 8.0
	if want_ground:
		gm = mat4(SH_GRING, {"teeth": clampf(TAU * r_mid / 5.0, 16.0, 90.0)})
		var gholder := Node3D.new()
		n.add_child(gholder)
		var gi := mesh_node(plane(), gm, gholder)
		gi.position.y = 0.25
	return n


## 回旋横扫的刀幕：以 cen 为心、半径 r、y0 ~ y1（世界高度）的一圈帘子，刀头从 from_dir（水平方向）那一侧起转一整圈（dir 1 / -1 = 转向），dur 秒
static func sweep(cen: Vector3, r: float, y0: float, y1: float, from_dir: Vector3, dur := 0.32, dir := 1.0) -> Fx:
	var m := mat4(SH_SWEEP, {"trail": 0.0, "dirn": 1.0 if dir >= 0.0 else -1.0})
	var u0 := fposmod(atan2(from_dir.z, from_dir.x) / TAU, 1.0)
	var life := dur + 0.24
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		var k := clampf(t / dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.2)
		var head := u0 + dir * e * 1.02
		m.set_shader_parameter("head", head)
		m.set_shader_parameter("t", t)
		# 拖尾：转的时候越拖越长（最长 0.4 圈），转完从尾巴往刀头收掉
		var tr := 0.4 * minf(e * 1.6, 1.0)
		if t > dur:
			tr *= clampf(1.0 - (t - dur) / 0.24, 0.0, 1.0)
		m.set_shader_parameter("trail", tr)
		var rr := r * (0.92 + 0.12 * e)
		nd.scale = Vector3(rr, 1.0, rr), Vector3(cen.x, 0.0, cen.z))
	var mi := mesh_node(tube(), m, n)
	mi.position.y = y0
	mi.scale = Vector3(1.0, maxf(y1 - y0, 0.5), 1.0)
	mi.extra_cull_margin = 8.0
	return n


# ---------- 光柱 ----------

## 天上砸下来的光柱：pos = 落点（地面），r 粗细；芯（五档）+ 外圈往下流的速度线 + 落地一圈矮波 + 火瓣 + 焦痕
static func beam(pos: Vector3, r: float, top := 220.0) -> void:
	var m := mat4(SH_BEAM, {"bands": clampf(top / 14.0, 6.0, 24.0)})
	var n := run(0.55, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		var k := 1.0 - smoothstep(0.14, 0.55, t)
		m.set_shader_parameter("k", k)
		var u := clampf(t / 0.05, 0.0, 1.0)
		var w := r * 0.5 * (0.35 + 0.85 * u - 0.2 * clampf((t - 0.05) / 0.1, 0.0, 1.0))
		nd.scale = Vector3(w, top, w), pos)
	mesh_node(tube(), m, n)
	# 外圈速度线：一圈往下砸的竖线（只有速度线，没有判定带），读得出是根柱子而不是一块白板
	var sm := mat4(SH_CYL, {"solid": 0.0, "flow": -1.0, "flare": 0.0, "cols": clampf(TAU * r / 2.2, 14.0, 48.0), "density": 0.5 if lite else 0.62,
			"streak_w": 0.16, "grow": 1.0})
	var sn := run(0.42, func(nd: Fx, t: float, _dt: float) -> void:
		sm.set_shader_parameter("t", t * 1.6)
		sm.set_shader_parameter("life", clampf((0.42 - t) / 0.3, 0.0, 1.0))
		var rr := r * (0.85 + 0.35 * clampf(t / 0.2, 0.0, 1.0))
		nd.scale = Vector3(rr, top * 0.55, rr), pos)
	mesh_node(tube(), sm, sn)
	wave(pos, r * 0.6, r * 4.0, 1.6, 0.45, {"vis": 2.2, "kick": false})
	petals(pos, r * 0.75, 3 if lite else 5)
	scorch(pos, r * 1.15)


## 地面一圈焦痕（硬边圈，0.9 秒缩没）
static func scorch(pos: Vector3, r: float) -> void:
	var m := mat(SH_TELE, {"col": c("body"), "ink": c("ink"), "hot": c("hot"), "kind": 2.0, "rim_w": 0.16, "hatch": 12.0})
	var n := run(0.9, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		var sc := 1.0 + 0.5 * minf(t / 0.15, 1.0) - maxf(t - 0.5, 0.0) * 2.4
		nd.scale = Vector3(maxf(sc, 0.01), 1.0, maxf(sc, 0.01)), pos + Vector3(0.0, 0.25, 0.0))
	var mi := mesh_node(plane(), m, n)
	mi.scale = Vector3(r, 1.0, r)


## 花瓣火团：cnt 片竖着的火瓣围一圈往外翻开，梢部一截截烧掉
static func petals(pos: Vector3, size: float, cnt := 7) -> void:
	var root_n := run(0.75, Callable(), pos)
	for i in cnt:
		var a := TAU * float(i) / float(cnt) + randf() * 0.4
		var m := mat(SH_PETAL, {"seed": randf(), "core": c("core"), "body": c("body"), "tip": c("deep"), "ink": c("ink")})
		var p := Node3D.new()
		root_n.add_child(p)
		p.rotation.y = a
		var mi := mesh_node(quad(), m, p)
		var h := size * randf_range(1.1, 1.6)
		var lean := randf_range(0.35, 0.7)
		var tw := root_n.create_tween()
		mi.scale = Vector3(size * 0.6, h * 0.2, 1.0)
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(size * 0.75, h, 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "rotation:x", -lean, 0.3)
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("burn", v), 0.0, 1.0, 0.5).set_delay(0.2)
	# 中心一团白芯星芒（共用命中星芒）
	ComicHit.burst(pos + Vector3(0.0, size * 0.5, 0.0), c("body"), true, size * 0.55)


# ---------- 地缝 / 晶刺 ----------

## 一条贴地的地缝：from 起往 dir 裂 len 米、宽 w；返回节点，调 set_meta("heat", 0~1) / ("reach", 0~1) 控制
static func crack(from: Vector3, dir: Vector3, len: float, w: float, life: float) -> Fx:
	var m := mat(SH_CRACK, {"len": len, "heat": 0.0, "reach": 0.0, "core": c("core"), "body": c("body"), "ink": c("ink")})
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("heat", float(nd.get_meta("heat", 0.0)))
		m.set_shader_parameter("reach", float(nd.get_meta("reach", 1.0))), from + Vector3(0.0, 0.2, 0.0))
	var mi := mesh_node(plane(), m, n)
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	# 方片 UV.x 沿 +X：转到 dir，再往前挪半条
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(len * 0.5, 1.0, w * 0.5)
	mi.position = d * len * 0.5
	n.set_meta("heat", 0.0)
	n.set_meta("reach", 0.0)
	return n


## 一根晶刺：从 pos 的地里 0.12 秒顶出来（略过冲、白热），停 hold 秒，再碎成几块镂空。h 高、r 粗，tilt 往 dir 歪；根上一圈小矮波
static func spike(pos: Vector3, h: float, r: float, hold: float, dir := Vector3.ZERO, tilt := 0.25) -> Fx:
	var m := crystal_mat(1.0, 0.12)
	var life := 0.12 + hold + 0.35
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		var u := clampf(t / 0.12, 0.0, 1.0)
		var grow := 1.0 + 0.18 * sin(u * PI) if u < 1.0 else 1.0
		nd.scale = Vector3(r, h * u * grow, r)
		m.set_shader_parameter("glow", maxf(1.0 - t * 3.5, 0.0))
		if t > 0.12 + hold:
			crystal_set(m, "cut", (t - 0.12 - hold) / 0.35), pos)
	n.scale = Vector3(r, 0.01, r)
	if dir.length_squared() > 1e-4:
		var side := Vector3(dir.x, 0.0, dir.z).normalized().cross(Vector3.UP)
		n.basis = Basis(side, -tilt) * Basis(Vector3.UP, randf() * TAU)
		n.scale = Vector3(r, 0.01, r)
	mesh_node(crystal(), m, n)
	return n


## 晶体碎块：从 pos 往外迸 cnt 块，带重力翻滚，1 秒内缩没（城里碎块 1 秒消失的规矩）。一次迸的共用一个材质
static func shards(pos: Vector3, size: float, cnt: int, up := 1.0) -> void:
	if not ok():
		return
	var m := crystal_mat(0.4, 0.0)
	for i in cnt:
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.2) * up, randf_range(-1.0, 1.0)).normalized() * size * randf_range(5.0, 11.0)
		var spin := Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		var s0 := size * randf_range(0.25, 0.6)
		var st := {"v": v}
		var n := run(1.0, func(nd: Fx, t: float, dt: float) -> void:
			var vv: Vector3 = st["v"]
			vv.y -= 30.0 * dt
			st["v"] = vv
			nd.position += vv * dt
			nd.rotation += spin * dt
			var k := clampf((1.0 - t) / 0.4, 0.0, 1.0)
			nd.scale = Vector3(s0, s0 * 1.6, s0) * k, pos)
		mesh_node(crystal(), m, n)


# ---------- 天上的裂隙 ----------

## 异界裂隙（面朝下的大方片，size 米长）。返回节点：set_meta("open", 0~1) 控制张开
static func rift(pos: Vector3, size: float) -> Fx:
	var m := mat(SH_RIFT, {"open": 0.0})
	var n := run(-1.0, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", float(nd.get_meta("open", 0.0))), pos)
	n.set_meta("open", 0.0)
	var mi := mesh_node(plane(), m, n)
	mi.scale = Vector3(size * 0.5, 1.0, size * 0.22)
	mi.rotation.y = 0.6
	return n


## 预热：每种特效在 pos 摆一个很小、很快消失的（登场演出里砸地那一下盖着），让第一次放冲击波 / 裂缝 / 晶刺 / 预警筒时不卡着色器编译
static func prewarm(pos: Vector3) -> void:
	if not ok():
		return
	tele(pos, 1.0, 0.2)
	tele(pos, 1.0, 0.2, {"kind": 1})
	tele(pos, 1.0, 0.2, {"kind": 2})
	warn_cyl(pos, 1.5, pos.y, pos.y + 1.0, 0.2)
	wave(pos, 0.5, 1.0, 0.5, 0.2)
	wave(pos, 0.5, 1.0, 0.5, 0.2, {"air": true})
	sweep(pos, 1.0, pos.y, pos.y + 1.0, Vector3.FORWARD, 0.1)
	crack(pos, Vector3.FORWARD, 2.0, 0.5, 0.2)
	spike(pos, 0.5, 0.2, 0.1)
	var b := bolt_node()
	b.global_position = pos + Vector3.UP
	b.scale = Vector3.ONE * 0.05
	run(0.25, func(_nd: Node3D, _t: float, _dt: float) -> void: pass).tree_exiting.connect(b.queue_free)


## 晶矢（追踪弹）：一颗细长晶体（尖朝 -Z）+ 后面一根拖尾，由出招方每帧摆位置 / 朝向
static func bolt_node() -> Node3D:
	var n := Node3D.new()
	if ok():
		root.add_child(n)
	var m := crystal_mat(0.35, 0.1)
	var head := mesh_node(crystal(), m, n)
	head.rotation.x = -PI * 0.5
	head.scale = Vector3(0.55, 2.4, 0.55)
	head.position.z = 1.2
	var tm := mat4(SH_BEAM, {"k": 0.85, "bands": 6.0})
	var tail := mesh_node(tube(), tm, n)
	tail.rotation.x = PI * 0.5
	tail.scale = Vector3(0.22, 6.0, 0.22)
	tail.position.z = 1.4
	return n


## 一圈往外扩、往上的空间波动片 + 星芒（落地 / 破绽 / 阶段转换的通用强调，不铺满屏）
static func boom(pos: Vector3, r: float, col := Color(0, 0, 0, 0)) -> void:
	var cc := c("body") if col.a <= 0.0 else col
	Vfx.space_ring(pos, r, cc, 0.55, 0.06)
	ComicHit.burst(pos + Vector3(0.0, r * 0.15, 0.0), cc, true, clampf(r * 0.18, 1.2, 4.5))
