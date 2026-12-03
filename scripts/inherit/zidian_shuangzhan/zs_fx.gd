extends RefCounted
## 上古传承「紫电双斩」的画面件（2026-12-02，灵阶 · 武；设计 _tasks/inherit/zidian_shuangzhan/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_zidian_shuangzhan）和别人机器上（remote_fx）调同一个。
## 不新写着色器：
##   · 方块件（双刀 / 雷印 / 残雷线 / 乌云 / 焦痕 / 预警环）走化龙的 dragon_half + dragon_half_outline（换配色 uniform，化龙预热里已编过）
##   · 刀光 = 苍鸿的新月网格 CgFx.crescent + blade_wave（换紫电三色：白刃线 / 电紫刀身 / 深紫暗部；觉醒白蓝 + 墨黑）
##   · 电 = 三笔锯齿（墨紫衬底 + 电紫 + 白芯，Vfx._stroke 那一路，亮地面靠墨色衬底读形）
##   · 空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring / space_crack，针 CgFx.needles，斩线 CgFx.cut
## 网格按名缓存在 Vfx.root 的 meta 上（技能脚本这一路不放 static var）；临时节点进组 GROUP（走查数有没有收干净）。
## 延时回调一律攥 weakref / 先 is_instance_valid。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")

const GROUP := "zs22_fx"

## 刀 / 雷印的配色（dragon_half）：平时银白刀身 + 深紫柄 + 电紫刃光 + 樱粉刀穗；觉醒墨黑刀 + 白蓝电
const PAL := {"hi": Color(0.86, 0.84, 0.98), "lo": Color(0.14, 0.04, 0.28), "glow": Color(0.7, 0.42, 1.0),
	"accent": Color(1.0, 0.55, 0.78), "line": Color(0.05, 0.0, 0.1)}
const PAL_AW := {"hi": Color(0.26, 0.28, 0.36), "lo": Color(0.02, 0.02, 0.04), "glow": Color(0.78, 0.92, 1.0),
	"accent": Color(0.95, 0.5, 0.7), "line": Color(0.0, 0.0, 0.0)}
## 电：[墨色衬底, 本色, 白芯]
const ELEC := [Color(0.18, 0.02, 0.32), Color(0.66, 0.36, 1.0), Color(0.98, 0.95, 1.0)]
const ELEC_AW := [Color(0.02, 0.03, 0.08), Color(0.56, 0.84, 1.0), Color(1.0, 1.0, 1.0)]
const SAKURA := Color(1.0, 0.62, 0.8)
const MAIN := Color(0.66, 0.36, 1.0)
const MAIN_AW := Color(0.6, 0.86, 1.0)


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func main(aw: bool) -> Color:
	return MAIN_AW if aw else MAIN


static func elec(aw: bool) -> Array:
	return ELEC_AW if aw else ELEC


## 刀光三色：[刃线, 刀身, 暗部]（blade_wave）
static func slash_pal(aw: bool) -> Array:
	if aw:
		return [Color(1.0, 1.0, 1.0), Color(0.62, 0.86, 1.0), Color(0.02, 0.03, 0.09)]
	return [Color(1.0, 0.97, 1.0), Color(0.68, 0.36, 1.0), Color(0.2, 0.02, 0.36)]


static func _track(n: Node) -> void:
	if n != null:
		n.add_to_group(GROUP)


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, line_w := 0.014, glow_k := -1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, glow_k)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool, glow_k := -1.0) -> void:
	if m == null:
		return
	var p: Dictionary = PAL_AW if aw else PAL
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", glow_k if glow_k > 0.0 else (4.2 if aw else 3.6))
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", p["line"])


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("fade", v)


## 鼓亮一下（≤ 0.9、自己退掉：手册第八节，pulse 久了整块刷成一片）
static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "zs22_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 一把直刀（握把在原点，刀身往 -Z 伸约 1.05 米；刀面宽在 X 方向、刃口在 +X 一侧）：
## 柄头 + 深紫缠柄 → 方镡 → 银白刀身（刃口一道电紫发光）→ 刀尖；柄头垂一条樱粉刀穗
static func blade_mesh() -> ArrayMesh:
	return _cached("blade", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var hx := Vector3(1, 0, 0)
		# 柄头 + 缠柄
		_p(st, Vector3(0, 0, 0.21), Vector3(0, 0, 0.17), 0.075, 0.075, 0.075, 0.075, hx, Vector2(0.3, 0.42), Vector2(0.15, 0.2))
		_p(st, Vector3(0, 0, 0.17), Vector3(0, 0, 0.03), 0.052, 0.05, 0.05, 0.048, hx, Vector2(0.04, 0.12), Vector2(0.0, 0.02))
		# 方镡（暗紫金属，四角一点亮）
		_p(st, Vector3(0, 0, -0.03), Vector3(0, 0, -0.075), 0.2, 0.2, 0.17, 0.17, hx, Vector2(0.32, 0.5), Vector2(0.12, 0.22))
		# 刀身：银白，根部压一点暗
		_p(st, Vector3(0, 0, -0.075), Vector3(0, 0, -0.9), 0.145, 0.12, 0.045, 0.035, hx, Vector2(0.7, 0.95), Vector2(0.04, 0.12))
		# 刃口：一道电紫发光（+X 一侧）
		_p(st, Vector3(0.078, 0, -0.1), Vector3(0.066, 0, -0.9), 0.038, 0.03, 0.03, 0.024, hx, Vector2(0.9, 1.0), Vector2(0.8, 0.95))
		# 刀背一道深线（墨，读刀面）
		_p(st, Vector3(-0.06, 0, -0.12), Vector3(-0.05, 0, -0.86), 0.016, 0.014, 0.045, 0.035, hx, Vector2(0.05, 0.08), Vector2(0.0, 0.0))
		# 刀尖
		_p(st, Vector3(0, 0, -0.9), Vector3(0.035, 0, -1.08), 0.12, 0.008, 0.03, 0.008, hx, Vector2(0.95, 1.0), Vector2(0.45, 1.0))
		# 刀穗：系绳 + 一团樱粉穗子（UV2.x = 点缀色）
		_p(st, Vector3(0, -0.02, 0.22), Vector3(0, -0.13, 0.28), 0.022, 0.02, 0.022, 0.02, Vector3(0, 0, 1), Vector2(0.4, 0.5), Vector2(0.0, 0.0), 1.0)
		_p(st, Vector3(0, -0.13, 0.28), Vector3(0, -0.36, 0.31), 0.1, 0.035, 0.1, 0.035, Vector3(0, 0, 1), Vector2(0.75, 0.95), Vector2(0.1, 0.25), 1.0)
		return st.commit())


## 雷印：菱形（上下两个方锥，0.24 米高），白芯电紫
static func mark_mesh() -> ArrayMesh:
	return _cached("mark", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var h := Vector3(1, 0, 1).normalized()
		_p(st, Vector3(0, -0.13, 0), Vector3(0, 0, 0), 0.01, 0.15, 0.01, 0.15, h, Vector2(0.4, 0.8), Vector2(0.55, 0.85))
		_p(st, Vector3(0, 0, 0), Vector3(0, 0.13, 0), 0.15, 0.01, 0.15, 0.01, h, Vector2(0.8, 1.0), Vector2(0.85, 1.0))
		return st.commit())


## 平躺的锯齿环（XZ 平面、半径 1）：外圈锯齿发光 + 内圈一道深色厚环（预警 / 雷场边）
static func jag_ring_mesh() -> ArrayMesh:
	return _cached("jring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 28
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var r0 := 1.0 if i % 2 == 0 else 0.9
			var r1 := 0.9 if i % 2 == 0 else 1.0
			_p(st, Vector3(cos(a0) * r0, 0.0, sin(a0) * r0), Vector3(cos(a1) * r1, 0.0, sin(a1) * r1), 0.07, 0.07, 0.05, 0.05,
					Vector3.UP, Vector2(0.9, 0.9), Vector2(0.9, 0.9))
			var e := (a1 - a0) * 0.1
			_p(st, Vector3(cos(a0 - e) * 0.82, 0.0, sin(a0 - e) * 0.82), Vector3(cos(a1 + e) * 0.82, 0.0, sin(a1 + e) * 0.82), 0.1, 0.1, 0.04, 0.04,
					Vector3.UP, Vector2(0.08, 0.08), Vector2(0.0, 0.0))
		return st.commit())


## 乌云盘（XZ 平面、半径约 1、厚约 0.4）：一圈圈八棱的云团（底下压暗、顶上亮 —— 有体积，不是一块黑砖）+ 云底一圈发光的电边
static func cloud_mesh() -> ArrayMesh:
	return _cached("cloud2", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var puffs: Array = []
		for i in 14:
			var a := TAU * float(i) / 14.0 + 0.2 * float(i % 2)
			puffs.append([Vector3(cos(a) * 0.82, 0.0, sin(a) * 0.82), 0.3 + 0.06 * float((i * 5) % 3)])
		for i in 7:
			var a2 := TAU * float(i) / 7.0 + 0.5
			puffs.append([Vector3(cos(a2) * 0.45, 0.08, sin(a2) * 0.45), 0.36 + 0.05 * float(i % 2)])
		puffs.append([Vector3(0.0, 0.12, 0.0), 0.42])
		for pf: Array in puffs:
			var c: Vector3 = pf[0]
			var r: float = pf[1]
			# 一团 = 下半（暗）+ 上半（亮）两截八棱，顶上收圆
			for hint: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 1).normalized()]:
				_p(st, c - Vector3(0, r * 0.45, 0), c, r * 1.5, r * 1.9, r * 1.5, r * 1.9, hint, Vector2(0.0, 0.35), Vector2(0.0, 0.0))
				_p(st, c, c + Vector3(0, r * 0.5, 0), r * 1.9, r * 1.1, r * 1.9, r * 1.1, hint, Vector2(0.35, 0.85), Vector2(0.0, 0.03))
		# 云底一圈发光（电在云里走）
		for i in 18:
			var b0 := TAU * float(i) / 18.0
			var b1 := TAU * float(i + 1) / 18.0
			_p(st, Vector3(cos(b0) * 1.02, -0.16, sin(b0) * 1.02), Vector3(cos(b1) * 1.02, -0.16, sin(b1) * 1.02), 0.05, 0.05, 0.05, 0.05,
					Vector3.UP, Vector2(0.9, 0.9), Vector2(0.85, 0.85))
		return st.commit())


## 地上的交叉焦痕（XZ 平面）：两道交叉的墨色长条，中缝一道电光（长 1、宽 0.12 的单位，按需缩放）
static func scorch_mesh() -> ArrayMesh:
	return _cached("scorch", func() -> ArrayMesh:
		var st := DragonBody._begin()
		for sgn: float in [1.0, -1.0]:
			var d := Vector3(sgn, 0.0, 1.0).normalized()
			_p(st, -d * 0.5, d * 0.5, 0.14, 0.14, 0.01, 0.01, Vector3.UP, Vector2(0.0, 0.0), Vector2(0.0, 0.0))
			_p(st, -d * 0.46 + Vector3(0, 0.006, 0), d * 0.46 + Vector3(0, 0.006, 0), 0.03, 0.03, 0.008, 0.008, Vector3.UP, Vector2(1.0, 1.0), Vector2(0.9, 0.9))
		return st.commit())


## 一条锯齿雷线（a → b，世界坐标里的折线，常驻几百毫秒的「残雷线」/ 雷场）：方截面细棒拼的折线，白芯发光 + 墨线勾边
static func zig_mesh(a: Vector3, b: Vector3, seg_len := 0.9, jit := 0.32, w := 0.085) -> ArrayMesh:
	var st := DragonBody._begin()
	var d := b - a
	var l := d.length()
	if l < 0.05:
		_p(st, a, a + Vector3.UP * 0.1, w, w, w, w, Vector3.UP, Vector2(1, 1), Vector2(1, 1))
		return st.commit()
	var dn := d / l
	var side := dn.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dn).normalized()
	var n := maxi(int(l / seg_len), 2)
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var p := a + d * t
		if i < n:
			var s := 1.0 if i % 2 == 0 else -1.0
			p += side * s * jit * randf_range(0.6, 1.0) + up * randf_range(-0.5, 0.5) * jit
		_p(st, prev, p, w, w, w, w, up, Vector2(0.95, 0.95), Vector2(0.85, 0.9))
		prev = p
	return st.commit()


# ---------------------------------------------------------------- 刀光 / 电

## 一道新月刀光（苍鸿 CgFx.slash 的网格 + 紫电三色）：圆心 center，朝 fwd 鼓出去，沿 swing 扫过
static func slash(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, span: int, aw: bool, dur := 0.24, kind := 0) -> void:
	if not ok():
		return
	var b := CgFx.arc_basis(fwd, swing)
	var y := b.y
	var m := CgFx.wave_mat(slash_pal(aw), 0.75, 4.0)
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx.crescent(span, kind)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	mi.global_transform = Transform3D(b.rotated(y, 0.55).scaled(Vector3.ONE * radius * 0.82), center)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(y, -0.18).scaled(Vector3.ONE * radius * 1.1), center), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## 锯齿电弧（动漫风三笔：墨紫衬底 + 本色 + 白芯；同一组折点画三层，亮地面上靠衬底读形）
static func bolt(a: Vector3, b: Vector3, aw: bool, w := 0.11, dur := 0.22, segs := -1, jit := 0.16) -> void:
	if not ok():
		return
	var d := b - a
	var l := d.length()
	if l < 0.05:
		return
	if segs <= 0:
		segs = clampi(int(l / 0.8), 3, 9)
	if Vfx.lite:
		segs = maxi(3, segs * 2 / 3)
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var view := cam.global_position - a if cam != null else Vector3.BACK
	var side := d.cross(view)
	if side.length_squared() < 1e-6:
		side = d.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = Vector3.RIGHT
	side = side.normalized()
	var pts: Array[Vector3] = [a]
	for i in range(1, segs):
		var t := float(i) / float(segs)
		var s := 1.0 if i % 2 == 0 else -1.0
		pts.append(a + d * t + side * s * l * jit * randf_range(0.45, 1.0) * sin(t * PI))
	pts.append(b)
	var c := elec(aw)
	for i in pts.size() - 1:
		Vfx._stroke(pts[i], pts[i + 1], c[0], w * 2.0, dur * 0.45, dur * 0.5)
		Vfx._stroke(pts[i], pts[i + 1], c[1], w, dur * 0.45, dur * 0.55, true)
		Vfx._stroke(pts[i], pts[i + 1], c[2], w * 0.36, dur * 0.4, dur * 0.4, true)


## 完美斩：刀上炸一朵樱粉电花（四面针 + 樱粉火星 + 一小圈空间波动 + 两道短电）
static func perfect_burst(pos: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var k := 1.35 if big else 1.0
	CgFx.needles(pos, Vector3.UP, 1, SAKURA, false, 1.5 * k, 0.26, 0.07, 14 if not Vfx.lite else 9)
	CgFx.needles(pos, Vector3.UP, 1, main(aw), false, 1.1 * k, 0.22, 0.05, 10 if not Vfx.lite else 6)
	Vfx.line_sparks(pos, Vector3.UP, SAKURA, 6 if Vfx.lite else 10, 6.5 * k, 170.0, 0.32)
	Vfx.glint(pos, Color.WHITE, 0.8 * k)
	Vfx.space_ring(pos, 1.0 * k, main(aw), 0.26, 0.045)
	for i in 2:
		var dv := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)).normalized()
		bolt(pos, pos + dv * randf_range(0.8, 1.3) * k, aw, 0.06, 0.16, 3, 0.2)


## M1 一刀的刀光：弧面立在镜头前（镜头在人身后，平躺 / 朝前鼓的新月从后面看只剩一条线），刀路 swing、往 bulge 那边鼓，稍微朝前倾一点出纵深；
## contact = 刀路最远那一点（人身前 1.3 米）。第四刀回旋 = 一整圈平躺的大弧（从斜上方看是一个椭圆环），第六刀 = 两道交叉（X）。觉醒大一号、多一道电弧
static func m1_slash(contact: Vector3, fwd: Vector3, step: int, aw: bool) -> void:
	if not ok():
		return
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var right := f.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(f).normalized()
	var k := 1.15 if aw else 1.0
	if step == 3:
		var r3 := 2.7 * k
		slash(contact - f * 1.2, f, right, r3, 300, aw, 0.26, 0)
		bolt(contact - f * 1.2 + right * r3 * 0.9, contact - f * 1.2 - right * r3 * 0.9 + f * 0.6, aw, 0.08, 0.2, 5)
		return
	var pairs: Array = []
	match step:
		0:
			pairs = [[Vector2(-0.94, -0.34), Vector2(-0.34, 0.94)]]
		1:
			pairs = [[Vector2(0.94, 0.34), Vector2(-0.34, 0.94)]]
		2:
			pairs = [[Vector2(0.44, 0.9), Vector2(-0.9, 0.44)]]
		4:
			pairs = [[Vector2(0.34, -0.94), Vector2(0.94, 0.34)]]
		_:
			pairs = [[Vector2(0.7, 0.7), Vector2(-0.7, 0.7)], [Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]]
	var r := (2.1 if step < 5 else 2.5) * k
	for pr: Array in pairs:
		var sv: Vector2 = pr[0]
		var bv: Vector2 = pr[1]
		var sw := (right * sv.x + up * sv.y).normalized()
		var bu := (right * bv.x + up * bv.y + f * 0.45).normalized()
		var ctr := contact - bu * r * 0.78
		slash(ctr, bu, sw, r, 150, aw, 0.22, 1 if step == 5 else 0)
		var apex := ctr + bu * r
		bolt(apex - sw * r * 0.75 - bu * r * 0.25, apex + sw * r * 0.75 - bu * r * 0.25, aw, 0.07 if not aw else 0.09, 0.18, 4, 0.12)
	if aw and not Vfx.lite:
		bolt(contact - f * 0.5, contact + Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 1.1), randf_range(-0.6, 0.6)), aw, 0.07, 0.16, 3)


## 刀砍中人：顺着刀路一道斩线 + 逆着刀路一把针 + 樱粉 / 紫电火星
static func cut_hit(pos: Vector3, swing: Vector3, fwd: Vector3, aw: bool, heavy := false) -> void:
	if not ok():
		return
	var s := swing.normalized() if swing.length_squared() > 1e-6 else Vector3.RIGHT
	CgFx.cut(pos, s, (3.6 if heavy else 2.6) * (1.2 if aw else 1.0), main(aw), false, 0.05, 1.2 if heavy else 0.9)
	CgFx.needles(pos, (s + fwd * 0.5).normalized(), 3, main(aw), false, 1.9 if heavy else 1.4, 0.24, 0.06, 12 if heavy else 8)
	Vfx.line_sparks(pos, -s, SAKURA if not aw else Color.WHITE, 4 if Vfx.lite else 7, 5.0, 60.0, 0.22)
	if heavy:
		Vfx.space_ring(pos, 1.8, main(aw), 0.35, 0.06)
		var up := s.cross(fwd).normalized() if absf(s.dot(fwd)) < 0.95 else Vector3.UP
		CgFx.cut(pos, (s * 0.35 + up).normalized(), 3.0, main(aw), false, 0.04, 0.9)


## 雷步拖尾：起点 → 终点一道拉长的电光（白紫针形 + 两道锯齿电 + 两头空间波动 + 中段立着的破空圈）
static func step_trail(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var d := b - a
	var l := d.length()
	if l < 0.3:
		return
	var dn := d / l
	var mid := (a + b) * 0.5
	var c := elec(aw)
	Vfx._stroke(a, b, c[0], 0.7, 0.06, 0.22)
	Vfx._stroke(a, b, c[1], 0.42, 0.08, 0.24)
	Vfx._stroke(a, b, c[2], 0.15, 0.1, 0.2)
	bolt(a + Vector3.UP * 0.4, b + Vector3.UP * 0.3, aw, 0.08, 0.28)
	bolt(a - Vector3.UP * 0.3, b - Vector3.UP * 0.2, aw, 0.07, 0.24)
	Vfx.space_ring(a, 1.2, main(aw), 0.3, 0.05)
	Vfx.space_ring(b, 1.5, main(aw), 0.35, 0.06)
	if l > 4.0:
		CgFx.ring_warp(mid, dn, 1.7, main(aw), 0.35, 0.05)
	CgFx.needles(b, dn, 3, main(aw), false, 2.4, 0.26, 0.07, 12)
	Vfx.line_sparks(b, -dn, SAKURA if not aw else Color.WHITE, 5 if Vfx.lite else 9, 7.0, 70.0, 0.3)


## 雷步每一帧走过的那一截：一段锯齿电带（墨紫衬底 + 电紫 + 白芯，停 0.18 秒）+ 速度线；连起来就是人化成的那道电
static func dash_ribbon(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var d := b - a
	var l := d.length()
	if l < 0.15:
		return
	var c := elec(aw)
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var view := cam.global_position - a if cam != null else Vector3.BACK
	var side := d.cross(view)
	side = side.normalized() if side.length_squared() > 1e-6 else Vector3.UP
	var n := clampi(int(l / 0.9), 1, 4)
	var prev := a
	for i in n:
		var t := float(i + 1) / float(n)
		var p := a + d * t + (side * randf_range(-0.28, 0.28) if i < n - 1 else Vector3.ZERO)
		Vfx._stroke(prev, p, c[0], 0.62, 0.16, 0.2)
		Vfx._stroke(prev, p, c[1], 0.36, 0.18, 0.2, true)
		Vfx._stroke(prev, p, c[2], 0.13, 0.2, 0.16)
		prev = p
	if not Vfx.lite:
		Vfx._slash(b + side * randf_range(-0.9, 0.9) + Vector3.UP * randf_range(-0.6, 0.6), d, Color.WHITE.lerp(main(aw), 0.4), l * 1.6, 0.1, 0.16)


## 交叉斩按下那一刻：顺着锁定的方向往前一道贴着瞄准线的细电（预告：X 会从这条线飞出去，hold 秒后散）
static func aim_line(a: Vector3, dir: Vector3, reach: float, aw: bool, hold: float) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var b := a + d * reach
	var c := elec(aw)
	Vfx._stroke(a, b, c[0], 0.16, hold, 0.1)
	Vfx._stroke(a, b, c[1], 0.08, hold, 0.1, true)
	for i in 3:
		var p := a + d * reach * (0.3 + 0.3 * float(i))
		Vfx.glint(p, main(aw), 0.35)


## 残雷线：沿 a → b 一道常驻的锯齿雷棒（方截面 + 墨线），一闪一闪越来越亮，life 秒后炸成一串小冲击（炸由调用方调 rline_burst）
static func rline(a: Vector3, b: Vector3, aw: bool, life := 0.5) -> MeshInstance3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = zig_mesh(a, b, 0.8, 0.28, 0.075)
	var m := mat(aw, 0.018, 3.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	var tw := mi.create_tween()
	var n := 5
	for i in n:
		var k := float(i + 1) / float(n)
		tw.tween_callback(func() -> void: m.set_shader_parameter("pulse", 0.15 + 0.55 * k))
		tw.tween_interval(life / float(n) * 0.6)
		tw.tween_callback(func() -> void: m.set_shader_parameter("pulse", 0.0))
		tw.tween_interval(life / float(n) * 0.4)
	tw.tween_callback(mi.queue_free)
	return mi


## 残雷线炸开：沿线一串小冲击环 + 往上窜的短电 + 火星
static func rline_burst(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var d := b - a
	var l := d.length()
	var n := clampi(int(l / (2.2 if Vfx.lite else 1.5)), 2, 7)
	for i in n:
		var p := a + d * (float(i) + 0.5) / float(n)
		Vfx.shockwave(p, Vector3.UP, main(aw), 0.55)
		bolt(p, p + Vector3(randf_range(-0.4, 0.4), randf_range(1.0, 1.8), randf_range(-0.4, 0.4)), aw, 0.07, 0.2, 3)
	Vfx.line_sparks((a + b) * 0.5, Vector3.UP, SAKURA if not aw else Color.WHITE, 6 if Vfx.lite else 12, 6.0, 120.0, 0.3)
	if l > 3.0:
		QiFx.wave((a + b) * 0.5, minf(l * 0.5, 5.0), main(aw), 0.3, false, 0.035)
	Sfx.play("thunder", -12.0, 1.5)


## 平躺的锯齿预警环（半径 r，dur 秒里收紧一点、一闪一闪）
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = jag_ring_mesh()
	var m := mat(aw, 0.02, 3.4)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	mi.global_transform = Transform3D(Basis().scaled(Vector3(r * 1.25, 1.0, r * 1.25)), g + Vector3.UP * 0.06)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r, 1.0, r), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", 0.5 * absf(sin(x * 18.0))), 0.0, 1.0, dur)
	tw.chain().tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.15)
	tw.tween_callback(mi.queue_free)
	return mi


# ---------------------------------------------------------------- X 刀光（交叉斩）

## 飞出去的 X 形双月牙：pos 出手点、dir 方向、reach 射程；speed 米 / 秒。只管画（判定在 kit 里，按同一条时间线）
static func x_wave(pos: Vector3, dir: Vector3, reach: float, speed: float, aw: bool, r := 2.2) -> Node3D:
	if not ok():
		return null
	var fwd := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() < 1e-4:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(fwd).normalized()
	var root := Node3D.new()
	Vfx.root.add_child(root)
	_track(root)
	root.global_position = pos
	var mats: Array = []
	for sgn: float in [1.0, -1.0]:
		var sw := (right + up * sgn).normalized()
		var m := CgFx.wave_mat(slash_pal(aw), 0.8, 5.0)
		var mi := MeshInstance3D.new()
		mi.mesh = CgFx.crescent(150, 1)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mi.transform = Transform3D(CgFx.arc_basis(fwd, sw).scaled(Vector3.ONE * r), -fwd * r * 0.55)
		mats.append(m)
	var dur := reach / maxf(speed, 1.0)
	var end_p := pos + fwd * reach
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "global_position", end_p, dur)
	tw.tween_property(root, "scale", Vector3.ONE * 1.35, dur)
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("age", 0.0)
		tw.tween_property(m, "shader_parameter/age", 0.55, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)
	# 沿路：每 4.5 米（手机 7 米）一圈立着的破空圈 + 两道锯齿电跟着走
	var gap := 7.0 if Vfx.lite else 4.5
	var k := 0
	var dd := gap
	var wr: WeakRef = weakref(root)
	while dd < reach:
		var at := pos + fwd * dd
		var t := dd / maxf(speed, 1.0)
		var kk := k
		var tw2 := root.create_tween()
		tw2.tween_interval(t)
		tw2.tween_callback(func() -> void:
			if wr.get_ref() == null:
				return
			CgFx.ring_warp(at, fwd, r * 1.05, main(aw), 0.35, 0.05)
			for sg: float in [1.0, -1.0]:
				var dg := (right + up * sg).normalized()
				Vfx._slash(at - fwd * 1.2 + dg * r * 0.8, fwd, main(aw), 3.2, 0.16, 0.22)
				Vfx._slash(at - fwd * 1.2 - dg * r * 0.8, fwd, main(aw), 3.2, 0.16, 0.22)
			if kk % 2 == 0:
				bolt(at + (right + up) * r * 0.75, at - (right + up) * r * 0.75, aw, 0.08, 0.16, 4)
			else:
				bolt(at + (right - up) * r * 0.75, at - (right - up) * r * 0.75, aw, 0.08, 0.16, 4))
		k += 1
		dd += gap
	return root


## 终结：乌云底下先亮出一个交叉（巨斩落下前 0.4 秒的预告）—— 两道白蓝斩线（墨色衬底）+ 云底一圈空间波动
static func cloud_x(p: Vector3, side: Vector3, r: float, hold: float) -> void:
	if not ok():
		return
	var f := Vector3(-side.x, 0.0, -side.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var right := f.cross(Vector3.UP).normalized()
	for sg: float in [1.0, -1.0]:
		var d := (right + f * sg).normalized()
		var a := p - d * r
		var b := p + d * r
		Vfx._stroke(a, b, ELEC_AW[0], 0.9, hold, 0.12)
		Vfx._stroke(a, b, ELEC_AW[1], 0.5, hold, 0.12, true)
		Vfx._stroke(a, b, ELEC_AW[2], 0.18, hold, 0.1)
	QiFx.wave(p, r * 1.3, MAIN_AW, hold, true, 0.05)
	Vfx.glint(p, Color.WHITE, 1.6)


## X 刀光打中 / 飞到头：交叉两道斩线 + 针 + 空间波动；big = 觉醒 / 终结
static func x_hit(pos: Vector3, fwd: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var right := fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	var k := 1.5 if big else 1.0
	CgFx.cut(pos, (right + up).normalized(), 4.2 * k, main(aw), false, 0.07, 1.2 * k)
	CgFx.cut(pos, (right - up).normalized(), 4.2 * k, main(aw), false, 0.07, 1.2 * k)
	CgFx.needles(pos, fwd, 3, main(aw), false, 3.0 * k, 0.3, 0.09, 14)
	CgFx.needles(pos, Vector3.UP, 1, SAKURA if not aw else Color.WHITE, false, 1.8 * k, 0.26, 0.06, 10)
	Vfx.space_ring(pos, 2.0 * k, main(aw), 0.4, 0.06)
	if big and not Vfx.lite:
		Vfx.space_crack(pos, main(aw), 1.6 * k, 3, 0.4, 0.3)


# ---------------------------------------------------------------- 雷场 / 乌云 / 焦痕

## 十字雷场（觉醒 Z）：地上两道交叉的雷棒（长 len、绕 fwd 转 ±45°）+ 边上一圈锯齿环，停 dur 秒
static func cross_field(g: Vector3, fwd: Vector3, length: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var root := Node3D.new()
	Vfx.root.add_child(root)
	_track(root)
	root.global_position = g
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var mats: Array = []
	for sgn: float in [1.0, -1.0]:
		var d := f.rotated(Vector3.UP, sgn * PI * 0.25)
		for j in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = zig_mesh(-d * length * 0.5 + Vector3.UP * (0.15 + 0.25 * float(j)), d * length * 0.5 + Vector3.UP * (0.15 + 0.25 * float(j)), 0.9, 0.35, 0.08)
			var m := mat(aw, 0.018, 3.0)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			mats.append(m)
	var tw := root.create_tween()
	tw.tween_method(func(x: float) -> void:
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("pulse", 0.25 + 0.35 * absf(sin(x * 22.0))), 0.0, 1.0, dur)
	tw.tween_method(func(fv: float) -> void:
		for m: ShaderMaterial in mats:
			set_fade(m, fv), 1.0, 0.0, 0.2)
	tw.tween_callback(root.queue_free)
	return root


## 十字雷场跳一下：两道上窜的电 + 平躺的空间波动
static func field_tick(g: Vector3, fwd: Vector3, length: float, aw: bool) -> void:
	if not ok():
		return
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	for sgn: float in [1.0, -1.0]:
		var d := f.rotated(Vector3.UP, sgn * PI * 0.25)
		var p := g + d * randf_range(-length * 0.4, length * 0.4)
		bolt(p, p + Vector3.UP * randf_range(1.6, 2.4), aw, 0.08, 0.2, 3)
	QiFx.wave(g, length * 0.45, main(aw), 0.25, false, 0.03)


## 乌云（终结）：头顶一片方块云团，radius 米；返回节点（调用方跟着目标挪），dur 后淡掉
static func cloud(pos: Vector3, radius: float, dur: float) -> Node3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = cloud_mesh()
	var m := mat(true, 0.03, 2.4)
	m.set_shader_parameter("col_hi", Color(0.52, 0.48, 0.66))
	m.set_shader_parameter("col_lo", Color(0.07, 0.05, 0.12))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	mi.global_position = pos
	mi.scale = Vector3(radius * 0.3, radius * 0.12, radius * 0.3)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(radius, radius * 0.42, radius), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(dur - 0.6, 0.05))
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.25)
	tw.tween_callback(mi.queue_free)
	return mi


## 地上的交叉焦痕（终结）：两道墨色长条 + 中缝电光，hold 秒后抖动淡掉
static func scorch(g: Vector3, fwd: Vector3, size: float, hold: float, aw: bool) -> void:
	if not ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = scorch_mesh()
	var m := mat(aw, 0.0, 3.0)
	m.set_shader_parameter("col_lo", Color(0.03, 0.02, 0.05))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	mi.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP).scaled(Vector3(size, 1.0, size)), g + Vector3.UP * 0.05)
	var tw := mi.create_tween()
	tw.tween_interval(hold)
	tw.tween_method(func(fv: float) -> void: set_fade(m, fv), 1.0, 0.0, 0.6)
	tw.tween_callback(mi.queue_free)


## 天上劈下来的一道白雷（终结 12 道 / 觉醒开场一圈）：粗三笔 + 落点冲击环 + 火星
static func sky_bolt(top: Vector3, hit: Vector3, aw: bool, w := 0.2) -> void:
	if not ok():
		return
	bolt(top, hit, aw, w, 0.26, -1, 0.12)
	Vfx.shockwave(hit, Vector3.UP, main(aw), 0.6)
	Vfx.glint(hit, Color.WHITE, 0.9)
	Vfx.line_sparks(hit, Vector3.UP, Color.WHITE.lerp(main(aw), 0.4), 4 if Vfx.lite else 7, 7.0, 90.0, 0.25)


# ---------------------------------------------------------------- 漫画冲击帧（只给本机的终结；manga_frame 在觉醒演出里已经编过）

static func manga(center_world: Vector3, dur := 0.18) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	Vfx.root.add_child(layer)
	var m := ShaderMaterial.new()
	m.shader = MANGA
	m.set_shader_parameter("k", 1.0)
	m.set_shader_parameter("invert", 1.0)
	m.set_shader_parameter("lines", 1.0)
	m.set_shader_parameter("seed", randf() * 50.0)
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	m.set_shader_parameter("bars", 0.0)
	m.set_shader_parameter("dim", 0.0)
	m.set_shader_parameter("sil", 0.0)
	var cp := Vector2(0.5, 0.55)
	if cam != null and not cam.is_position_behind(center_world):
		cp = (cam.unproject_position(center_world) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	m.set_shader_parameter("center", cp)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = m
	layer.add_child(rect)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


# ---------------------------------------------------------------- 预热

## 新材质组合各摆一份：dragon_half（刀 / 雷印 / 锯齿环 / 雷棒，两套配色）+ 紫电三色的 blade_wave（CgFx 已预热过网格 / 着色器，这里只多一套参数）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		for mesh: ArrayMesh in [blade_mesh(), mark_mesh(), jag_ring_mesh()]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat(aw)
			mi.scale = Vector3.ONE * 0.2
			out.append(mi)
		var cr := MeshInstance3D.new()
		cr.mesh = CgFx.crescent(150, 1)
		cr.material_override = CgFx.wave_mat(slash_pal(aw), 0.8, 5.0)
		cr.scale = Vector3.ONE * 0.2
		out.append(cr)
	var cl := MeshInstance3D.new()
	cl.mesh = cloud_mesh()
	cl.material_override = mat(true, 0.03, 2.4)
	cl.scale = Vector3.ONE * 0.2
	out.append(cl)
	return out
