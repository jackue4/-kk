extends RefCounted
## 上古传承「金芒破邪」的画面件（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/jinmang_poxie/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_jinmang_poxie）和别人机器上（remote_fx）调同一个。
## 不新写着色器：方块件（七芒星 / 符 / 星芒针 / 星链 / 星印）走化龙的 dragon_half + dragon_half_outline（换配色）；
## 针芒 needle_burst（本传承三色）、空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring、气浪弧 air_tear、拖尾 Vfx 针形面片（墨 / 淡金 / 白芯三层）。
## 「符纸的淡黄 + 朱砂红字 + 墨线」（道家符箓），星芒是白芒针 —— 不是金属金（和镇岳英雄的亮金拉开）。觉醒「日曜」：白炽 + 青边。
##   网格：star7（平放的七芒星，朱砂符文一圈）· talisman（黄符）· needle（星芒针）· link（星链：沿 -Z 一节）· seal（星印：七芒星 + 双圈符文）· ring
##   成套画面：dart 节点（jp_dart.gd）· hit（破邪命中：碎符 + 破防圈）· nail / nail_end（星芒钉）· link_flash · warn（星阵预警）· seal_drop（星印落下）·
##     paint_star（被点的人头顶一颗星）· awk_burst · fin_sun / fin_rain · manga
## 所有临时节点进组 GROUP。延时回调先 is_instance_valid；lambda 只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const NEEDLE := preload("res://shaders/needle_burst.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "jp26_fx"
const NAIL_GROUP := "jp26_nail"
const LINK_GROUP := "jp26_link"
const PAINT_NAME := "JpPaint"

## 平时「符黄金芒」/ 觉醒「日曜」
const PAL := {"hi": Color(0.98, 0.86, 0.45), "lo": Color(0.36, 0.22, 0.06), "glow": Color(1.0, 0.98, 0.88),
	"accent": Color(0.85, 0.14, 0.08), "line": Color(0.08, 0.04, 0.0), "mid": Color(1.0, 0.82, 0.36)}
const PAL_AW := {"hi": Color(1.0, 0.99, 0.94), "lo": Color(0.2, 0.28, 0.4), "glow": Color(1.0, 1.0, 1.0),
	"accent": Color(0.4, 0.9, 1.0), "line": Color(0.02, 0.04, 0.08), "mid": Color(0.62, 0.92, 1.0)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1 and Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func glow(aw: bool) -> Color:
	return Color(0.6, 0.95, 1.0) if aw else Color(1.0, 0.85, 0.4)


## [白芯, 本色, 暗部]
static func tri(aw: bool) -> Array:
	var p := pal(aw)
	return [Color.WHITE, p["mid"], p["lo"]]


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
	var p := pal(aw)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", glow_k if glow_k > 0.0 else (4.2 if aw else 3.4))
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


static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


static func shared_mat(aw: bool, key := "s") -> ShaderMaterial:
	var k := "jp26_mat_%s_%d" % [key, 1 if aw else 0]
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m := mat(aw, 0.018 if key == "s" else 0.012)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "jp26_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 七芒星：平放在 XZ 面上、半径 1、厚 0.12；七根尖（符纸黄、尖上白芒）+ 中心一块深色 + 一圈朱砂符文（accent）
static func _star7(st: SurfaceTool, xf: Transform3D, rune := true, tip_glow := 1.0, bright_core := false) -> void:
	var up := xf.basis * Vector3.UP
	for k in 7:
		var a := TAU * float(k) / 7.0 - PI * 0.5
		var tip := xf * Vector3(cos(a), 0.0, sin(a))
		var mid := xf * (Vector3(cos(a), 0.0, sin(a)) * 0.42)
		var c := xf * Vector3.ZERO
		# 星尖要粗：从身后 8 米看，细尖只剩中间一团（第一版被走查截图否掉）
		_p(st, c, mid, 0.62, 0.5, 0.14, 0.12, up, Vector2(0.62, 0.9), Vector2(0.0, 0.12))
		_p(st, mid, tip, 0.5, 0.05, 0.12, 0.03, up, Vector2(0.9, 1.0), Vector2(0.25 * tip_glow, 1.0 * tip_glow))
	# 中心墨点 + 白芯（bright_core：终结的日曜星正对着镜头，墨点放大 6 倍就是一块黑方块 —— 换成白炽的芯）
	if bright_core:
		# 三根平躺在星面上的短棱柱交叉成六角白芯（不能用沿法线方向的棱柱：_prism 端面的法线按轴心算、是横着的，
		# 正对镜头那一面受光全暗 —— 第一次改完逐帧里还是一块黑方块）
		for k in 3:
			var ang := PI * float(k) / 3.0
			var dd := Vector3(cos(ang), 0.0, sin(ang)) * 0.27
			_p(st, xf * (Vector3(0, 0.03, 0) - dd), xf * (Vector3(0, 0.03, 0) + dd), 0.22, 0.22, 0.16, 0.16, up, Vector2(1.0, 1.0), Vector2(0.9, 0.9))
	else:
		# 墨点 + 白芯：同样用平躺的交叉棱柱（白芯比墨点高出一点、冒在上面）
		for k in 3:
			var ang := PI * float(k) / 3.0
			var dd := Vector3(cos(ang), 0.0, sin(ang))
			_p(st, xf * (dd * -0.2), xf * (dd * 0.2), 0.17, 0.17, 0.17, 0.17, up, Vector2(0.15, 0.35), Vector2(0.0, 0.3))
			_p(st, xf * (Vector3(0, 0.03, 0) - dd * 0.09), xf * (Vector3(0, 0.03, 0) + dd * 0.09), 0.08, 0.08, 0.2, 0.2, up, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
	if rune:
		for i in 21:
			var a0 := TAU * float(i) / 21.0
			var a1 := TAU * float(i + 1) / 21.0
			if i % 3 == 2:
				continue      # 断开的符文环（一段一段的朱砂字）
			_p(st, xf * Vector3(cos(a0) * 0.62, 0.08, sin(a0) * 0.62), xf * Vector3(cos(a1) * 0.62, 0.08, sin(a1) * 0.62), 0.05, 0.05, 0.03, 0.03, up,
					Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)


static func star7_mesh() -> ArrayMesh:
	return _cached("star7", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_star7(st, Transform3D.IDENTITY)
		return st.commit())


## 黄符：原点在顶边中点、往 -Y 垂 1 米（宽 0.36）；朱砂一竖 + 一横（accent）+ 墨线
static func talisman_mesh() -> ArrayMesh:
	return _cached("talisman", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var f := Vector3(0, 0, 1)
		_p(st, Vector3(0, 0.0, 0), Vector3(0, -1.0, 0), 0.36, 0.34, 0.02, 0.02, f, Vector2(0.75, 0.95), Vector2(0.05, 0.15))
		_p(st, Vector3(0, -0.12, 0.012), Vector3(0, -0.86, 0.012), 0.06, 0.05, 0.02, 0.02, f, Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)
		_p(st, Vector3(-0.11, -0.3, 0.014), Vector3(0.11, -0.3, 0.014), 0.05, 0.05, 0.02, 0.02, f, Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)
		_p(st, Vector3(-0.09, -0.55, 0.014), Vector3(0.09, -0.6, 0.014), 0.045, 0.045, 0.02, 0.02, f, Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)
		return st.commit())


## 星芒针：根在原点、往 -Z 长 1 米：墨色针尾 → 淡金针身 → 白芒针尖（四棱，细长硬边）
static func needle_mesh() -> ArrayMesh:
	return _cached("needle", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p(st, Vector3(0, 0, 0.02), Vector3(0, 0, -0.2), 0.05, 0.09, 0.05, 0.09, Vector3.UP, Vector2(0.05, 0.3), Vector2(0.0, 0.0))
		_p(st, Vector3(0, 0, -0.2), Vector3(0, 0, -0.62), 0.09, 0.08, 0.09, 0.08, Vector3(1, 1, 0).normalized(), Vector2(0.6, 0.9), Vector2(0.1, 0.4))
		_p(st, Vector3(0, 0, -0.62), Vector3(0, 0, -1.0), 0.08, 0.006, 0.08, 0.006, Vector3.UP, Vector2(0.95, 1.0), Vector2(0.7, 1.0))
		# 针身两侧各一小翼（像符箓里画的星芒）
		_p(st, Vector3(0, 0, -0.38), Vector3(0.13, 0, -0.52), 0.05, 0.005, 0.02, 0.005, Vector3.UP, Vector2(0.8, 1.0), Vector2(0.4, 0.9))
		_p(st, Vector3(0, 0, -0.38), Vector3(-0.13, 0, -0.52), 0.05, 0.005, 0.02, 0.005, Vector3.UP, Vector2(0.8, 1.0), Vector2(0.4, 0.9))
		return st.commit())


## 星链：沿 -Z 一节单位长：白芯 + 淡金外皮 + 墨线（缩放到两钉之间的长度）
static func link_mesh() -> ArrayMesh:
	return _cached("link", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p(st, Vector3(0, 0, 0), Vector3(0, 0, -1.0), 0.09, 0.09, 0.09, 0.09, Vector3.UP, Vector2(0.75, 0.75), Vector2(0.55, 0.55))
		_p(st, Vector3(0, 0, -0.02), Vector3(0, 0, -0.98), 0.035, 0.035, 0.14, 0.14, Vector3(1, 0, 0), Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		return st.commit())


## 星印（R / 终结）：大七芒星 + 外面两圈朱砂符文环
static func seal_mesh(sun := false) -> ArrayMesh:
	return _cached("sun" if sun else "seal", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_star7(st, Transform3D.IDENTITY, true, 1.0, sun)
		var up := Vector3.UP
		for ring: float in [1.12, 1.28]:
			for i in 28:
				if i % 4 == 3:
					continue
				var a0 := TAU * float(i) / 28.0
				var a1 := TAU * float(i + 1) / 28.0
				_p(st, Vector3(cos(a0) * ring, 0.0, sin(a0) * ring), Vector3(cos(a1) * ring, 0.0, sin(a1) * ring), 0.05, 0.05, 0.05, 0.05, up,
						Vector2(0.6, 0.6), Vector2(0.0, 0.1), 1.0)
		return st.commit())


## 半径 1 的贴地厚环
static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		for i in 28:
			var a0 := TAU * float(i) / 28.0
			var a1 := TAU * float(i + 1) / 28.0
			var e := (a1 - a0) * 0.08
			_p(st, Vector3(cos(a0 - e), 0, sin(a0 - e)), Vector3(cos(a1 + e), 0, sin(a1 + e)), 0.06, 0.06, 0.12, 0.12, Vector3.UP, Vector2(1.0, 1.0), Vector2(0.9, 0.9))
			_p(st, Vector3(cos(a0 - e), 0, sin(a0 - e)) * 0.92, Vector3(cos(a1 + e), 0, sin(a1 + e)) * 0.92, 0.07, 0.07, 0.16, 0.16, Vector3.UP,
					Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0 if i % 2 == 0 else 0.0)
		return st.commit())


# ---------------------------------------------------------------- 小工具

static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(GROUP)
	Vfx.root.add_child(mi)
	return mi


static func dir_basis(dir: Vector3, up_hint := Vector3.UP) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up := up_hint if absf(d.dot(up_hint.normalized())) < 0.97 else (Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD)
	return Basis.looking_at(d, up)


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


static func floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return 0.0
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else 0.0


static func expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


static func later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	if sec <= 0.0:
		fn.call()
		return
	var t := Vfx.root.get_tree().create_timer(sec, false)
	t.timeout.connect(func() -> void:
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			fn.call())


static func sfx(name: String, db: float, pitch: float) -> void:
	var s: GDScript = load("res://scripts/sfx.gd")
	if s != null:
		s.call("play", name, db, pitch)


static func needles(pos: Vector3, axis: Vector3, kind: int, aw: bool, reach := 3.0, dur := 0.32, width := 0.07, n := 14) -> void:
	if not ok():
		return
	if Vfx.lite:
		n = maxi(n * 2 / 3, 6)
	var p := tri(aw)
	var m := ShaderMaterial.new()
	m.shader = NEEDLE
	m.set_shader_parameter("col_hot", p[0])
	m.set_shader_parameter("col_body", p[1])
	m.set_shader_parameter("col_dark", p[2])
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("alpha", 1.0)
	var mi := _mi(CgFx.needle_mesh(kind, n), m)
	mi.extra_cull_margin = reach + 1.0
	var y := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, randf() * TAU), pos)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)


static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", (pal(aw)["line"] as Color))
	m.set_shader_parameter("col_b", (pal(aw)["accent"] as Color))
	var mi := _mi(CgFx._fx_quad(), m)
	var z := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var xx := ref.cross(z).normalized()
	var b := Basis(xx, z.cross(xx), z).rotated(z, randf() * TAU)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r0 * 2.0), pos)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * r1 * 2.0), pos), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, thick := 1.0, delay := 0.0) -> void:
	if not ok():
		return
	if absf(normal.normalized().dot(Vector3.UP)) < 0.7 and _cam_d(pos) < 4.0 + r0 * 0.5:
		return
	var m := mat(aw, 0.03)
	var mi := _mi(ring_mesh(), m)
	var y := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var b := Basis(x, y, x.cross(y))
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r0, thick, r0)), pos)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: mi.visible = true)
	tw.tween_method(func(r: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, thick, r)), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.55)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.45)
	tf.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 命中 / 钉 / 链

## 破邪命中：朝镜头的波动（淡金）+ 一圈破防冲击环 + 碎符纸片（黄 + 朱砂）+ 一把白芒针
static func hit(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p := pal(aw)
	Vfx.space_ring(pos, 1.6 if big else 1.1, g, 0.34, 0.05 if big else 0.035)
	Vfx.shockwave(pos, -dir, g, 1.0 if big else 0.7)
	Vfx.debris(pos, -dir + Vector3.UP * 0.3, [p["hi"], p["accent"], p["hi"]], 8 if not Vfx.lite else 4, 5.0, 0.7)
	needles(pos, -dir, 3, aw, 2.2 if big else 1.5, 0.26, 0.06, 12 if big else 8)


## 星芒追丢（目标急闪甩掉）：针尖一小圈淡金空间波 + 往前一小撮白芒（读得出「它不追了」，别太亮）
static func lose_spark(pos: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	Vfx.space_ring(pos, 0.55, glow(aw), 0.22, 0.025)
	needles(pos, dir, 1, aw, 0.9, 0.2, 0.045, 5)


## 一枚星芒钉在地上：一颗竖着半插进地里的七芒星（慢转）+ 头上一点白光；life 秒后缩没。返回节点（进 NAIL_GROUP）
static func nail(pos: Vector3, aw: bool, life := 4.0, big := false) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "JpNail"
	holder.add_to_group(NAIL_GROUP)
	holder.add_to_group(GROUP)
	holder.set_meta("aw", aw)
	Vfx.root.add_child(holder)
	holder.global_position = pos
	var mi := MeshInstance3D.new()
	mi.mesh = star7_mesh()
	mi.material_override = shared_mat(aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	var s := 0.75 if big else 0.5
	mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * s), Vector3.UP * (0.45 if big else 0.3))
	holder.set_meta("star", mi)
	holder.scale = Vector3.ONE * 0.1
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := holder.create_tween().set_loops()
	spin.tween_property(holder, "rotation:y", TAU, 3.0).from(0.0)
	var tl := holder.create_tween()
	tl.tween_interval(maxf(life - 0.25, 0.05))
	tl.tween_property(holder, "scale", Vector3.ONE * 0.05, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tl.tween_callback(holder.queue_free)
	ring(pos + Vector3.UP * 0.05, Vector3.UP, 0.2, 1.1, 0.28, aw, 0.4)
	needles(pos + Vector3.UP * 0.3, Vector3.UP, 0, aw, 1.6, 0.26, 0.05, 8)
	return holder


static func nail_near(pos: Vector3, within := 1.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(NAIL_GROUP):
		var s := n as Node3D
		if s == null or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		var d := s.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = s
	return best


## 一枚钉子收掉 / 炸开（终结）
static func nail_pop(n: Node3D, aw: bool, burst := false) -> void:
	if n == null or not is_instance_valid(n):
		return
	var p := n.global_position
	n.remove_from_group(NAIL_GROUP)
	n.queue_free()
	if burst and ok():
		hit(p + Vector3.UP * 0.5, Vector3.UP, aw, true)
		QiFx.wave(p + Vector3.UP * 0.3, 2.5, glow(aw), 0.3, false, 0.04)


## 一根星链：a → b（离地 1 米），life 秒；连上那一下沿线一串小波动。返回节点（进 LINK_GROUP）
static func link(a: Vector3, b: Vector3, aw: bool, life := 3.0, flash := true) -> Node3D:
	if not ok():
		return null
	var d := b - a
	var L := d.length()
	if L < 0.3:
		return null
	var m := mat(aw, 0.012, 4.0)
	var mi := _mi(link_mesh(), m)
	mi.add_to_group(LINK_GROUP)
	mi.set_meta("a", a)
	mi.set_meta("b", b)
	var bs := dir_basis(d / L)
	mi.global_transform = Transform3D(bs.scaled(Vector3(1.0, 1.0, 0.02)), a)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(bs.scaled(Vector3(1.0, 1.0, L * k)), a), 0.02, 1.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(life - 0.35, 0.05))
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.2)
	tw.tween_callback(mi.queue_free)
	if flash:
		pulse(mi, m, 0.7, 0.3)
		var n := clampi(int(L / 2.5), 1, 5)
		for i in n:
			var at := a.lerp(b, (float(i) + 0.5) / float(n))
			later(0.04 * float(i), func() -> void: Vfx.space_ring(at, 0.8, glow(aw), 0.26, 0.03))
	return mi


## 星链上流动的一颗光点（kit 在链存在时偶尔放，读得出「这根线是活的」）
static func link_spark(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var s := Vfx._sprite(a, pal(aw)["glow"], 0, 0.5)
	s.add_to_group(GROUP)
	var tw := s.create_tween()
	tw.tween_property(s, "global_position", b, a.distance_to(b) / 8.0)
	tw.tween_callback(s.queue_free)


# ---------------------------------------------------------------- 点星

## 被点的人头顶：n 颗白芒小星（转着，满了转快）；n = 0 摘掉；life 秒没刷新自己散（远端也一样）
static func paint_star(target: Node3D, n: int, aw: bool, life := 3.5) -> void:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return
	var old := target.get_node_or_null(PAINT_NAME) as Node3D
	if old != null:
		old.name = PAINT_NAME + "_old"
		old.queue_free()
	if n <= 0 or not ok():
		return
	var h := Node3D.new()
	h.name = PAINT_NAME
	h.add_to_group(GROUP)
	h.set_meta("n", n)
	target.add_child(h)
	var aim := target.global_position + Vector3.UP * 1.2
	if target.has_method("aim_point"):
		aim = target.call("aim_point")
	elif target.has_method("center"):
		aim = target.call("center")
	h.global_position = aim + Vector3.UP * 1.35
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = star7_mesh()
		mi.material_override = shared_mat(aw)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * float(i) / float(n)
		mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 0.24), Vector3(cos(a), 0.0, sin(a)) * (0.0 if n == 1 else 0.42))
		h.add_child(mi)
	h.scale = Vector3.ONE * 0.2
	var tp := h.create_tween()
	tp.tween_property(h, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := h.create_tween().set_loops()
	spin.tween_property(h, "rotation:y", TAU, 1.2 if n >= 2 else 2.4).from(0.0)
	var tl := h.create_tween()
	tl.tween_interval(life)
	tl.tween_property(h, "scale", Vector3.ONE * 0.05, 0.18)
	tl.tween_callback(h.queue_free)
	Vfx.space_ring(aim + Vector3.UP * 1.35, 0.6, glow(aw), 0.22, 0.03)


static func paint_count(target: Node3D) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var h := target.get_node_or_null(PAINT_NAME)
	return int(h.get_meta("n", 0)) if h != null and not h.is_queued_for_deletion() else 0


# ---------------------------------------------------------------- 星阵 / 星印

## 地上的七芒星阵预警（朱砂符阵）：贴地的大七芒星（慢转、脉动）+ 往里收的细环 + 平躺往里收的波动
static func warn(ground: Vector3, r: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var p := ground + Vector3.UP * 0.06
	var m := mat(aw, 0.03, 2.5)
	var mi := _mi(seal_mesh(), m)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.78, 0.25, r * 0.78)), p)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(Basis(Vector3.UP, t * 0.8).scaled(Vector3(r * 0.78, 0.25, r * 0.78) * (1.0 + 0.025 * sin(t * 30.0))), p)
			m.set_shader_parameter("pulse", 0.15 + 0.15 * sin(t * 30.0)), 0.0, dur, dur)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.25)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.4, dur, aw, 0.35)
	QiFx.wave(p + Vector3.UP * 0.2, r * 1.2, glow(aw), dur, true, 0.05)
	return mi


## 星印从天上落下（dur 秒）：大七芒星（平放、转着）+ 竖直的白芒拖尾；落地 = 平躺波动 + 浅坑那层 + 石环 + 碎符 + 针
static func seal_drop(ground: Vector3, r: float, dur: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var m := mat(aw, 0.06, 4.0)
	var pp := pal(aw)
	m.set_shader_parameter("col_lo", (pp["lo"] as Color).lerp(pp["hi"], 0.55))      # 从下往上看的是背光面：别成一块黑盘
	var mi := _mi(seal_mesh(), m)
	var top := ground + Vector3.UP * (14.0 if big else 10.0)
	var sc := r * 0.8
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc * 0.3), top)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(Basis(Vector3.UP, k * 2.0).scaled(Vector3(sc, sc * 0.5, sc) * lerpf(0.3, 1.0, k)), top.lerp(ground + Vector3.UP * 0.3, k * k)), 0.0, 1.0, dur)
	tw.tween_interval(0.35)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.3)
	tw.tween_callback(mi.queue_free)
	# 竖直的拖尾：几道白芒跟着落
	for i in 5:
		var a := TAU * float(i) / 5.0
		var off := Vector3(cos(a), 0.0, sin(a)) * r * 0.55
		var s := Vfx.persistent_sprite(pal(aw)["glow"], 2)
		s.add_to_group(GROUP)
		var t2 := s.create_tween()
		t2.tween_method(func(k: float) -> void:
			if is_instance_valid(s):
				var y := top.lerp(ground, k * k) + off
				Vfx.place_streak(s, y + Vector3.UP * 2.5, Vector3.DOWN, 5.0, 0.22), 0.0, 1.0, dur)
		t2.tween_callback(s.queue_free)
	later(dur, func() -> void: seal_land(ground, r, aw, big))
	sfx("elem_light_cast", -6.0, 0.94)


static func seal_land(ground: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p := pal(aw)
	QiFx.wave(ground + Vector3.UP * 0.4, r * (2.0 if big else 1.6), g, 0.5, false, 0.07 if big else 0.06)
	CgFx.ring_warp(ground + Vector3.UP * 0.3, Vector3.UP, r * 1.4, g, 0.5, 0.07)
	for k in (3 if big else 2):
		ring(ground + Vector3.UP * 0.12, Vector3.UP, r * (0.5 + 0.2 * float(k)), r * (1.4 + 0.5 * float(k)), 0.45 + 0.1 * float(k), aw, 0.6, 0.08 * float(k))
	Vfx.dun_slam(ground, g, 1.4 if big else 1.0)
	Vfx.dust(ground + Vector3.UP * 0.3, 16 if not Vfx.lite else 8, 7.0, 1.6)
	HeroFx.block_ring(ground, r * 0.85, [p["lo"], Color(0.34, 0.33, 0.36), p["hi"]], 12 if not Vfx.lite else 7, 0.8, 1.3, 0.45)
	Vfx.debris(ground + Vector3.UP * 0.8, Vector3.UP, [p["hi"], p["accent"], p["hi"]], 14 if not Vfx.lite else 7, 7.0, 1.0)
	needles(ground + Vector3.UP * 0.4, Vector3.UP, 0, aw, r, 0.42, 0.1, 22)
	tear(ground + Vector3.UP * 1.2, Vector3.UP, r * 0.5, r * 1.3, 0.5, aw)
	if big and not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.4, 3, 0.5)
	Vfx.shockwave(ground + Vector3.UP * 0.5, Vector3.UP, g, 1.8 if big else 1.3)
	sfx("fist_boom", -3.0, 0.8)
	sfx("quake", -8.0, 1.0)


## 觉醒开场：星盘一转，身周一圈白芒往外射（视觉）+ 收放的波动
static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.5, g, 0.22, true, 0.05)
	needles(pos, Vector3.UP, 2, aw, r, 0.4, 0.1, 28)
	later(0.12, func() -> void:
		QiFx.wave(pos, r * 1.2, g, 0.4, false, 0.05)
		ring(pos - Vector3.UP * 0.6, Vector3.UP, 1.0, r, 0.4, aw, 0.6))
	sfx("awaken", -8.0, 1.3)


## 终结：上空一颗 12 米的日曜星（大七芒星 + 一圈立着的空间波动），pre 秒后炸开
static func fin_sun(point: Vector3, pre: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var m := mat(aw, 0.08, 4.8)
	var pp := pal(aw)
	m.set_shader_parameter("col_lo", (pp["lo"] as Color).lerp(pp["hi"], 0.6))      # 背光那面别成一块黑
	var mi := _mi(seal_mesh(true), m)
	mi.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 0.2), point)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null and Vfx.root.is_inside_tree() else null
			var to := (cam.global_position - point).normalized() if cam != null else Vector3.BACK
			var b := Basis.looking_at(-to, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			mi.global_transform = Transform3D(b.rotated(to, k * 1.4).scaled(Vector3.ONE * lerpf(0.2, 6.0, minf(k * 1.6, 1.0))), point), 0.0, 1.0, pre).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.25)
	tw.tween_callback(mi.queue_free)
	later(pre * 0.3, func() -> void:
		var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null and Vfx.root.is_inside_tree() else null
		var n := (cam.global_position - point).normalized() if cam != null else Vector3.BACK
		CgFx.ring_warp(point, n, 7.0, glow(aw), pre * 0.7, 0.07))
	QiFx.wave(point, 12.0, glow(aw), pre, true, 0.06)
	sfx("elem_light_cast", -4.0, 0.91)
	return mi


## 终结：64 道白芒从日曜星齐落（这里只画；判定在 kit）
static func fin_rain(point: Vector3, ground: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var n := 32 if not Vfx.lite else 16
	for i in n:
		var a := randf() * TAU
		var rr := sqrt(randf()) * r
		var to := ground + Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var from := point + Vector3(randf_range(-2.0, 2.0), randf_range(-1.0, 1.0), randf_range(-2.0, 2.0))
		var dl := randf() * dur * 0.7
		var dart: GDScript = load("res://scripts/inherit/jinmang_poxie/jp_dart.gd")
		var dn: Node3D = dart.call("make", aw, 1.4, true)
		if dn == null:
			continue
		dn.visible = false
		dn.call("place", from, (to - from).normalized())
		var tw := dn.create_tween()
		tw.tween_interval(dl)
		tw.tween_callback(func() -> void: dn.visible = true)
		tw.tween_method(func(t: float) -> void:
			if is_instance_valid(dn):
				dn.call("place", from.lerp(to, t), (to - from).normalized()), 0.0, 1.0, 0.18)
		tw.tween_callback(func() -> void:
			if is_instance_valid(dn):
				dn.call("finish")
			if randf() < 0.35:
				Vfx.space_ring(to + Vector3.UP * 0.3, 0.7, glow(aw), 0.2, 0.025))


## 漫画冲击帧（只本机，终结那一下）
static func manga(center_world: Vector3, dur := 0.22, title := "") -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_to_group(GROUP)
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
	if title != "":
		var n := title.length()
		var fs := int(vs.y * minf(0.2, 0.74 / float(n)))
		var lab := Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.add_theme_font_override("font", InkStyle.brush())
		lab.text = "\n".join(title.split(""))
		lab.add_theme_font_size_override("font_size", fs)
		lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
		lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
		lab.add_theme_color_override("font_color", Color.WHITE)
		lab.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05))
		lab.size = Vector2(float(fs) * 1.6, vs.y)
		lab.position = Vector2(vs.x * 0.78 - float(fs) * 0.8, 0.0)
		layer.add_child(lab)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


# ---------------------------------------------------------------- 预热

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for mesh: Mesh in [star7_mesh(), talisman_mesh(), needle_mesh(), link_mesh(), seal_mesh(), seal_mesh(true), ring_mesh()]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat(false)
		mi.scale = Vector3.ONE * 0.2
		out.append(mi)
	var nd := MeshInstance3D.new()
	nd.mesh = CgFx.needle_mesh(3, 8)
	var nm := ShaderMaterial.new()
	nm.shader = NEEDLE
	nm.set_shader_parameter("age", 0.5)
	nm.set_shader_parameter("reach", 0.3)
	nd.material_override = nm
	out.append(nd)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
