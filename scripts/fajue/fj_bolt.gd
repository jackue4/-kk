extends Node3D
## 法诀 · 雷。三样东西都是这一个节点：
##   kind 0 落雷（修饰「引雷」）：天上先开一只雷眼 → 一道细的先导从上往下长出来（0.11 秒）→ 主击：整条变粗鼓亮、带两三根分叉，
##     地上同时炸开（一圈平躺的波、一片焦痕带紫色裂纹、五道贴地爬开的电纹、往上窜的针、一点扬尘、一闪紫光）并结算伤害、给人挂「感电」
##     → 再闪两下（每下换一个形状，像真的雷在抖）→ 淡掉。
##   kind 1 小电弧：两点之间一道很短很细的折线，闪一下就没（感电的人身上一直在窜、地上爬的电纹也是它）。
## 形状是中点位移的折线（两端固定、每一层往横里随机推一点、一层比一层推得少），画成朝镜头的带子（fj_bolt.gdshader 三层色）。
## 用真实时间推进；伤害通过 ctx 结算（别人放的只画）。故意不写 class_name。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const SHADER := preload("res://shaders/fj_bolt.gdshader")
const FROST := preload("res://shaders/fj_frost.gdshader")
const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")

const CORE := Color(1.0, 0.98, 1.0)
const GLOW := Color(0.56, 0.48, 1.0)
const DARK := Color(0.08, 0.02, 0.24)
const LEAD := 0.11
const LIFE := 0.46

var kind := 0
var a := Vector3.ZERO
var b := Vector3.ZERO
var width := 0.8
var life := LIFE
var rough := 0.13
var ctx: RefCounted
var dmg_u := 0.0
var radius := 2.4
var shock_t := 3.0

var _t := 0.0
var _mi: MeshInstance3D
var _im: ImmediateMesh
var _mat: ShaderMaterial
var _paths: Array = []        # 每一条：[折线点, 宽, UV 起, UV 止, 浓淡]
var _struck := false
var _flicks := [0.07, 0.16]
var _rng := RandomNumberGenerator.new()


## 落雷：at = 落点（地上）；dmg_u = 每个被劈到的人吃几个招式单位（0 = 只画）
static func strike(c: RefCounted, at: Vector3, r: float, units: float) -> void:
	if not FjFx.ok():
		return
	var n: Node3D = (load("res://scripts/fajue/fj_bolt.gd") as GDScript).new()
	n.set("kind", 0)
	n.set("ctx", c)
	n.set("b", at)
	n.set("a", at + Vector3(randf_range(-1.6, 1.6), 13.0, randf_range(-1.6, 1.6)))
	n.set("radius", r)
	n.set("dmg_u", units)
	Vfx.root.add_child(n)


## 小电弧（闪一下就没）
static func arc(from: Vector3, to: Vector3, w := 0.09, dur := 0.08, rgh := 0.2) -> void:
	if not FjFx.ok():
		return
	var n: Node3D = (load("res://scripts/fajue/fj_bolt.gd") as GDScript).new()
	n.set("kind", 1)
	n.set("a", from)
	n.set("b", to)
	n.set("width", w)
	n.set("life", dur)
	n.set("rough", rgh)
	Vfx.root.add_child(n)


## 两端固定的中点位移折线
static func jag(p0: Vector3, p1: Vector3, rgh: float, levels: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var pts := PackedVector3Array([p0, p1])
	var amp := p0.distance_to(p1) * rgh
	var d := (p1 - p0).normalized()
	var u := d.cross(Vector3.UP)
	if u.length_squared() < 1e-4:
		u = d.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := d.cross(u).normalized()
	for _l in levels:
		var np := PackedVector3Array()
		for i in pts.size() - 1:
			np.append(pts[i])
			var m := (pts[i] + pts[i + 1]) * 0.5
			np.append(m + (u * rng.randf_range(-1.0, 1.0) + v * rng.randf_range(-0.6, 0.6)) * amp)
		np.append(pts[pts.size() - 1])
		pts = np
		amp *= 0.52
	return pts


func _ready() -> void:
	_rng.randomize()
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 16.0
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 4
	_mat.set_shader_parameter("col_core", CORE)
	_mat.set_shader_parameter("col_glow", GLOW)
	_mat.set_shader_parameter("col_dark", DARK)
	_mat.set_shader_parameter("alpha", 1.0)
	_mat.set_shader_parameter("glow", 0.0)
	_mi.material_override = _mat
	add_child(_mi)
	if kind == 0:
		_shape(0.45)
		_mat.set_shader_parameter("reveal", 0.0)
		# 雷眼：落雷之前天上先开一只眼（墨紫的洞，紫线的盘）
		FjFx.rune_flash(a + Vector3(0.0, 0.4, 0.0), Vector3.DOWN, 1.5, "sword", LEAD + 0.22,
				{"taiji": 0.0, "hole": 1.0, "fill": 0.7, "line": GLOW.lerp(CORE, 0.4), "turn": 4.0})
		Vfx.flash_light(a, GLOW, 1.2, 10.0, 0.15)
	else:
		_shape(1.0)
		_mat.set_shader_parameter("reveal", 1.0)
		_mat.set_shader_parameter("glow", 0.6)


## 搭（或重搭）形状。wk = 宽度倍数（先导细、主击粗）
func _shape(wk: float) -> void:
	_paths.clear()
	var main := jag(a, b, rough, 5 if kind == 0 else 3, _rng)
	if kind == 0:
		_paths.append([main, width * wk * 3.4, 0.0, 1.0, 1.0, true])      # 外面一层宽而淡的紫辉（先画，压在底下）
	_paths.append([main, width * wk, 0.0, 1.0, 1.0])
	if kind == 0:
		# 分叉：从主干上半段的某一点岔出去、往下斜着走一截
		var nb := 3 if not Vfx.lite else 2
		for i in nb:
			var k := _rng.randi_range(int(main.size() * 0.2), int(main.size() * 0.7))
			var from := main[k]
			var u0 := float(k) / float(main.size() - 1)
			var side := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
			var drop := a.distance_to(b) * _rng.randf_range(0.18, 0.32)
			var to := from + side * drop * 0.7 + Vector3.DOWN * drop
			_paths.append([jag(from, to, 0.18, 3, _rng), width * wk * 0.42, u0, u0 + 0.3, 0.8])
	_rebuild()


func _rebuild() -> void:
	_im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	var cpos := cam.global_position if cam != null else (a + b) * 0.5 + Vector3(0.0, 0.0, 10.0)
	for pw: Array in _paths:
		var pts: PackedVector3Array = pw[0]
		var w: float = pw[1]
		var u0: float = pw[2]
		var u1: float = pw[3]
		var fade: float = pw[4]
		var halo: bool = pw.size() > 5 and bool(pw[5])
		var n := pts.size()
		if n < 2:
			continue
		var cum := PackedFloat32Array()
		cum.resize(n)
		cum[0] = 0.0
		for i in range(1, n):
			cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])
		var total := maxf(cum[n - 1], 0.001)
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var p := pts[i]
			var tg := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
			var side := tg.cross(cpos - p)
			if side.length_squared() < 1e-8:
				side = Vector3.RIGHT
			var t := cum[i] / total
			var ww := w * (1.0 - 0.45 * t * (1.0 if fade < 1.0 else 0.4))
			side = side.normalized() * ww * 0.5
			var ca := Color(0.0 if halo else 1.0, 1, 1, fade * (1.0 - smoothstep(0.7, 1.0, t) * (1.0 if fade < 1.0 else 0.0)))
			var uu := lerpf(u0, u1, t)
			_im.surface_set_color(ca)
			_im.surface_set_uv(Vector2(uu, 0.0))
			_im.surface_add_vertex(to_local(p + side))
			_im.surface_set_color(ca)
			_im.surface_set_uv(Vector2(uu, 1.0))
			_im.surface_add_vertex(to_local(p - side))
		_im.surface_end()


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	if kind == 1:
		if _t > life * 0.5 and _flicks.size() > 1:
			_flicks = [0.0]
			_shape(1.0)
		_mat.set_shader_parameter("alpha", 1.0 - smoothstep(life * 0.5, life, _t))
		if _t >= life:
			queue_free()
		return
	if not _struck:
		_mat.set_shader_parameter("reveal", clampf(_t / LEAD, 0.0, 1.0))
		_mat.set_shader_parameter("glow", 0.25)
		if _t >= LEAD:
			_struck = true
			_shape(1.0)
			_mat.set_shader_parameter("reveal", 1.0)
			_mat.set_shader_parameter("glow", 1.0)
			_impact()
		return
	var st := _t - LEAD
	if not _flicks.is_empty() and st >= float(_flicks[0]):
		_flicks.pop_front()
		_shape(1.0)
		_mat.set_shader_parameter("glow", 1.0)
		Vfx.flash_light(b + Vector3(0.0, 2.0, 0.0), GLOW, 1.3, 10.0, 0.08)
	_mat.set_shader_parameter("glow", maxf(float(_mat.get_shader_parameter("glow")) - dt * 7.0, 0.0))
	_mat.set_shader_parameter("alpha", 1.0 - smoothstep(0.2, life - LEAD, st))
	if _t >= life:
		queue_free()


## 主击：地上炸开 + 结算
func _impact() -> void:
	var at := b
	var r := radius
	Vfx.flash_light(at + Vector3(0.0, 2.0, 0.0), GLOW, 3.0, 12.0, 0.22)
	QiFx.wave(at + Vector3(0.0, 0.12, 0.0), r * 1.2, GLOW, 0.36, false, 0.05)
	CgFx.needles(at + Vector3(0.0, 0.1, 0.0), Vector3.UP, 0, GLOW, false, r * 1.5, 0.36, 0.1, 14)
	_scorch(at, r * 0.95)
	# 地上爬开的电纹：六道（手机四道），贴地往外窜、比范围再长一截
	var nc := 6 if not Vfx.lite else 4
	var a0 := _rng.randf() * TAU
	for i in nc:
		var ang := a0 + TAU * (float(i) + _rng.randf() * 0.5) / float(nc)
		var to := at + Vector3(cos(ang), 0.0, sin(ang)) * r * _rng.randf_range(1.0, 1.4) + Vector3(0.0, 0.12, 0.0)
		arc(at + Vector3(0.0, 0.15, 0.0), to, 0.24, _rng.randf_range(0.2, 0.32), 0.3)
	Vfx.shockwave(at + Vector3(0.0, 0.3, 0.0), Vector3.UP, GLOW, 1.1)
	Vfx.dust(at, 6 if not Vfx.lite else 3, 3.0, 0.8)
	if ctx == null:
		return
	ctx.call("sfx", "mag_thunder", -3.0, _rng.randf_range(0.92, 1.08))
	ctx.call("trauma", 0.24)
	ctx.call("punch", 1.5)
	if bool(ctx.get("ghost")) or dmg_u <= 0.0:
		return
	var FjElem: GDScript = load("res://scripts/fajue/fj_elem.gd")
	for e: Node3D in (ctx.call("targets") as Array):
		var ec: Vector3 = ctx.call("aim_of", e)
		var flat := Vector2(ec.x - at.x, ec.z - at.z).length()
		if flat > r + float(ctx.call("body_r", e)) or absf(ec.y - at.y) > 4.0:
			continue
		var away := ec - at
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 1e-4 else Vector3.FORWARD
		var dmg := float(ctx.call("base")) * dmg_u * float(FjElem.call("shock_k", e))
		var info := {"dmg": dmg, "dir": away, "kb": 1.5, "stun": 0.3, "heavy": false, "contact": ec,
				"col": GLOW, "elem": "shock"}
		if int(ctx.call("hit", e, info)) == 0:
			FjElem.call("shock", e, shock_t)
			# 被劈到的人身上再窜一道
			arc(ec + Vector3(0.0, 0.9, 0.0), ec - Vector3(0.0, 0.7, 0.0), 0.14, 0.12, 0.3)


## 焦痕：一片焦黑的星形、紫色的裂纹往外放
func _scorch(at: Vector3, r: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = FROST
	m.render_priority = 1
	m.set_shader_parameter("col_hi", GLOW.lerp(CORE, 0.3))
	m.set_shader_parameter("col_body", Color(0.12, 0.07, 0.2))
	m.set_shader_parameter("col_deep", Color(0.02, 0.01, 0.05))
	m.set_shader_parameter("grow", 0.0)
	m.set_shader_parameter("fade", 0.9)
	m.set_shader_parameter("seed", _rng.randf() * 10.0)
	m.set_shader_parameter("noise_tex", MeshLib.noise_tex())
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(FjFx.face_basis(Vector3.UP).scaled(Vector3.ONE * r * 2.6), at + Vector3(0.0, 0.05, 0.0))
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/grow", 1.0, 0.1).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.9)
	tw.tween_property(m, "shader_parameter/fade", 0.0, 0.5)
	tw.tween_callback(mi.queue_free)
