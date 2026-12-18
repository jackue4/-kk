extends RefCounted
## 上古传承「天羽剑诀」的画面件（2026-12-02，灵阶 · 武；设计 _tasks/inherit/tianyu_jianjue/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_tianyu_jianjue）和别人机器上（remote_fx）调同一个。
## 不新写着色器：方块件（剑翎 / 腰间短剑 / 巨剑 / 预警环）全部走化龙的 dragon_half + dragon_half_outline（换配色 uniform，化龙预热里已编过）；
## 针芒借 CgFx 的 needle_burst（换成本传承的三色）、刀光借 blade_wave 的新月、空间波动借 CgFx.ring_warp / QiFx.wave / Vfx.space_ring、气浪弧借 air_tear。
##   网格（按名缓存在 Vfx.root 的 meta 上，技能脚本这一路不放 static var）：
##     feather  一根剑翎（根在原点、往 -Z 伸 1 米）：墨靛翎根 + 翎杆、羽白翎面（剑身形，中间一道剑脊）、紫藤翎尖（发光）
##     sword    腰间短剑（握把在原点、往 -Y 伸 0.7 米）：墨靛柄、淡金剑镡、银白剑身、墨线
##     tassel   剑穗（紫）
##     gsword   终结的巨剑：64 根剑翎拼的剑形（剑身两排翎斜插 + 剑脊 + 镡 + 柄），往 -Y 7 米
##     ring     半径 1 的贴地厚环（预警圈 / 羽桩的拾取环）
##   成套画面：shot_flash（出手）· hit（命中）· pin（钉身：插在人身上的翎 + 身后放射裂纹）· stake / stake_pick（羽桩）·
##     aim_line（Z 的瞄准线）· warn（R 的预警圈 + 翎影）· gust（Q 起手风）· flap（悬停扇翼）· awk_burst · fin_form / fin_slam（终结巨剑）· manga
## 所有临时节点进组 GROUP（走查数它们有没有收干净）。延时回调一律先 is_instance_valid；lambda 只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const NEEDLE := preload("res://shaders/needle_burst.gdshader")
const WAVE := preload("res://shaders/blade_wave.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "tj0_fx"
const STAKE_GROUP := "tj0_stake"
const PIN_NAME := "TjPin"
const GS_K := 1.5            # 终结巨剑的放大倍数

## 平时「紫藤翎」：羽白为主体、紫只在翎尖、墨靛暗部；觉醒「朱羽」
const PAL := {"hi": Color(0.95, 0.94, 1.0), "lo": Color(0.14, 0.1, 0.3), "glow": Color(0.72, 0.5, 1.0),
	"accent": Color(0.92, 0.78, 0.4), "line": Color(0.05, 0.03, 0.12), "mid": Color(0.62, 0.46, 0.95)}
const PAL_AW := {"hi": Color(1.0, 0.97, 0.94), "lo": Color(0.3, 0.06, 0.06), "glow": Color(1.0, 0.36, 0.22),
	"accent": Color(1.0, 0.9, 0.7), "line": Color(0.12, 0.02, 0.02), "mid": Color(1.0, 0.42, 0.3)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1 and Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


## 招式的主色（空间波动 / 气浪弧的染色）
static func glow(aw: bool) -> Color:
	return (PAL_AW if aw else PAL)["glow"]


## [刃线, 刀身, 暗部]：针芒 / 新月刀光用的三层色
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
	m.set_shader_parameter("glow_k", glow_k if glow_k > 0.0 else (4.0 if aw else 3.4))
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


## 鼓亮一下（≤ 0.9、自己退掉：手册第八节，pulse 久了整块刷成柠檬色）
static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


## 共用材质（飞行的翎、羽桩、预警环这些成批出的东西共用一份，别每根新建）
static func shared_mat(aw: bool, key := "f") -> ShaderMaterial:
	var k := "tj0_mat_%s_%d" % [key, 1 if aw else 0]
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m := mat(aw, 0.02 if key == "f" else 0.03)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "tj0_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 一根剑翎：根在原点、沿 -Z 长 1 米；翎面平铺在 XZ 面（宽 X、薄 Y）+ 一道立着的剑脊（Y 向厚），从哪个角度看都有厚度
static func _feather(st: SurfaceTool, base: Transform3D, glow_tip := 1.0, vane_glow := 0.0) -> void:
	var z := func(v: float, x := 0.0, y := 0.0) -> Vector3: return base * Vector3(x, y, -v)
	var up := base.basis * Vector3.UP
	var side := base.basis * Vector3.RIGHT
	# 翎根（墨靛）+ 一道淡金箍
	_p(st, z.call(-0.02), z.call(0.1), 0.06, 0.05, 0.06, 0.05, up, Vector2(0.04, 0.12), Vector2(0.0, 0.0))
	_p(st, z.call(0.08), z.call(0.115), 0.075, 0.07, 0.07, 0.065, up, Vector2(0.7, 0.8), Vector2(0.0, 0.05), 1.0)
	# 翎杆（墨靛 → 中间色）
	_p(st, z.call(0.1), z.call(0.9), 0.034, 0.02, 0.034, 0.02, up, Vector2(0.15, 0.4), Vector2(0.0, 0.08))
	# 翎面：剑身形，先放宽再收（羽白）
	_p(st, z.call(0.13), z.call(0.48), 0.07, 0.2, 0.022, 0.026, up, Vector2(0.55, 0.92), Vector2(0.0, 0.04) + Vector2(vane_glow * 0.4, vane_glow))
	_p(st, z.call(0.48), z.call(0.83), 0.2, 0.085, 0.026, 0.02, up, Vector2(0.92, 0.82), Vector2(0.04, 0.3) + Vector2(vane_glow, vane_glow * 0.8))
	# 剑脊（立着、墨靛偏中）：从身后看到的是一条深线把白翎面分成两半
	_p(st, z.call(0.15), z.call(0.84), 0.024, 0.014, 0.07, 0.042, side, Vector2(0.3, 0.5), Vector2(0.0, 0.2))
	# 翎尖（紫藤发光，尖成一点）
	_p(st, z.call(0.81), z.call(1.0), 0.095, 0.008, 0.032, 0.006, up, Vector2(0.9, 1.0), Vector2(0.65 * glow_tip, 1.0 * glow_tip))


static func feather_mesh() -> ArrayMesh:
	return _cached("feather", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_feather(st, Transform3D.IDENTITY)
		return st.commit())


## 腰间短剑：握把在原点、往 -Y 伸（剑尖朝下）。墨靛柄 → 淡金剑镡 → 银白剑身 + 紫藤刃口
static func sword_mesh() -> ArrayMesh:
	return _cached("sword", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var y := func(v: float) -> Vector3: return Vector3(0.0, -v, 0.0)
		var f := Vector3(0, 0, 1)
		_p(st, y.call(-0.05), y.call(0.0), 0.06, 0.055, 0.06, 0.055, f, Vector2(0.7, 0.8), Vector2(0.0, 0.0), 1.0)      # 剑首
		_p(st, y.call(0.0), y.call(0.15), 0.045, 0.045, 0.045, 0.045, f, Vector2(0.08, 0.15), Vector2(0.0, 0.0))        # 柄
		_p(st, y.call(0.15), y.call(0.19), 0.2, 0.18, 0.07, 0.06, f, Vector2(0.75, 0.9), Vector2(0.05, 0.15), 1.0)       # 剑镡（淡金）
		_p(st, y.call(0.19), y.call(0.62), 0.07, 0.06, 0.022, 0.02, f, Vector2(0.85, 0.95), Vector2(0.0, 0.25))           # 剑身
		_p(st, y.call(0.2), y.call(0.6), 0.016, 0.012, 0.034, 0.03, Vector3(1, 0, 0), Vector2(0.4, 0.55), Vector2(0.0, 0.3))   # 剑脊
		_p(st, y.call(0.62), y.call(0.74), 0.06, 0.006, 0.02, 0.004, f, Vector2(0.95, 1.0), Vector2(0.6, 1.0))            # 剑尖
		return st.commit())


## 剑穗（挂在剑首下，紫）：原点是系绳点，往 -Y 垂 0.35 米
static func tassel_mesh() -> ArrayMesh:
	return _cached("tassel", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var f := Vector3(0, 0, 1)
		_p(st, Vector3(0, 0.0, 0), Vector3(0, -0.06, 0), 0.03, 0.03, 0.03, 0.03, f, Vector2(0.7, 0.8), Vector2(0.0, 0.0), 1.0)
		_p(st, Vector3(0, -0.06, 0), Vector3(0, -0.1, 0), 0.06, 0.07, 0.06, 0.07, f, Vector2(0.4, 0.5), Vector2(0.5, 0.6))
		for k in 3:
			var x := (float(k) - 1.0) * 0.025
			_p(st, Vector3(x, -0.09, 0), Vector3(x * 1.6, -0.35, 0.0), 0.025, 0.012, 0.025, 0.012, f, Vector2(0.35, 0.6), Vector2(0.55, 0.85))
		return st.commit())


## 终结的巨剑：64 根剑翎拼成（剑身两排翎斜插着往下收成剑尖 + 剑脊一溜 + 翎扇成的剑镡 + 柄），握把顶在原点、往 -Y 长 7 米（宽 ≈ 1.8 米）
static func gsword_mesh() -> ArrayMesh:
	return _cached("gsword", func() -> ArrayMesh:
		var st := DragonBody._begin()
		# 剑身：y 从 -1.4 到 -6.4，每一层左右各一根翎（斜插往外下），越往下越窄
		var layers := 22
		for i in layers:
			var u := float(i) / float(layers - 1)
			var yy := lerpf(-1.45, -6.25, u)
			var half := lerpf(0.82, 0.12, pow(u, 1.4))
			for sx: float in [-1.0, 1.0]:
				var root := Vector3(sx * half * 0.15, yy, 0.0)
				var tip := Vector3(sx * half, yy - 0.55, 0.0)
				var d := (tip - root)
				var L := d.length() + 0.35
				var b := Basis.looking_at(d.normalized(), Vector3(0, 0, 1))
				_feather(st, Transform3D(b.scaled(Vector3(1.5, 1.5, L)), root - d.normalized() * 0.2), 1.0, 0.5)
		# 剑脊（一溜竖着的翎，尖朝下）
		for i in 8:
			var y0 := lerpf(-1.3, -5.9, float(i) / 7.0)
			var b2 := Basis.looking_at(Vector3.DOWN, Vector3(0, 0, 1))
			_feather(st, Transform3D(b2.scaled(Vector3(1.3, 1.3, 0.85)), Vector3(0.0, y0, 0.02)), 0.6, 0.7)
		# 剑尖：一根大翎往下
		var bt := Basis.looking_at(Vector3.DOWN, Vector3(0, 0, 1))
		_feather(st, Transform3D(bt.scaled(Vector3(2.2, 2.2, 1.3)), Vector3(0.0, -6.0, 0.0)))
		# 剑镡：左右各三根翎扇开（往外上）
		for sx2: float in [-1.0, 1.0]:
			for k in 3:
				var a := deg_to_rad(10.0 + 22.0 * float(k))
				var d2 := Vector3(sx2 * cos(a), sin(a) * 0.6 - 0.15, 0.0).normalized()
				var b3 := Basis.looking_at(d2, Vector3(0, 0, 1))
				_feather(st, Transform3D(b3.scaled(Vector3(1.6, 1.6, 1.0 - 0.15 * float(k))), Vector3(sx2 * 0.1, -1.2, 0.0)))
		# 柄（墨靛，一截金箍）+ 剑首
		_p(st, Vector3(0, 0.2, 0), Vector3(0, -1.2, 0), 0.22, 0.2, 0.22, 0.2, Vector3(0, 0, 1), Vector2(0.06, 0.15), Vector2(0.0, 0.0))
		_p(st, Vector3(0, -0.5, 0), Vector3(0, -0.62, 0), 0.27, 0.27, 0.27, 0.27, Vector3(0, 0, 1), Vector2(0.75, 0.85), Vector2(0.0, 0.1), 1.0)
		_p(st, Vector3(0, 0.45, 0), Vector3(0, 0.15, 0), 0.34, 0.3, 0.34, 0.3, Vector3(0, 0, 1), Vector2(0.8, 0.9), Vector2(0.1, 0.4), 1.0)
		return st.commit())


## 半径 1 的厚环（XZ 平面）：外圈一道亮细环（翎尖紫）+ 内圈一道墨靛厚环
static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_ring(st, 1.0, 0.06, 0.12, 0.0, Vector2(1.0, 1.0), Vector2(0.95, 0.95), 24)
		_ring(st, 0.9, 0.12, 0.2, 0.0, Vector2(0.15, 0.2), Vector2(0.0, 0.05), 24)
		return st.commit())


static func _ring(st: SurfaceTool, r: float, w: float, h: float, y: float, shade: Vector2, gl: Vector2, n: int) -> void:
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var e := (a1 - a0) * 0.08
		_p(st, Vector3(cos(a0 - e) * r, y, sin(a0 - e) * r), Vector3(cos(a1 + e) * r, y, sin(a1 + e) * r), w, w, h, h, Vector3.UP, shade, gl)


# ---------------------------------------------------------------- 小工具

static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(GROUP)
	Vfx.root.add_child(mi)
	return mi


## -Z 指向 dir 的基（翎 / 线），vane_n = 翎面的法线大致朝哪（缺省朝上）
static func dir_basis(dir: Vector3, vane_n := Vector3.UP) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up := vane_n if absf(d.dot(vane_n.normalized())) < 0.97 else (Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD)
	return Basis.looking_at(d, up)


## 地面高度（本机 / 远端都按本机主角的镜头地面函数查；没有主角 = 0）
static func floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return 0.0
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else 0.0


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


## 兜底释放：sec 秒后一定 queue_free（计时挂在节点自己的 tween 上：节点先没了，tween 跟着没）
static func expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


## 延时回调（挂在 Vfx.root 上的计时器）。fn 里只许攥数值 / WeakRef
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


## 针芒（CgFx 的 needle_burst 网格 + 本传承三色）：kind 0 扇面 · 1 四面 · 2 贴地一圈 · 3 窄锥
static func needles(pos: Vector3, axis: Vector3, kind: int, aw: bool, reach := 3.0, dur := 0.32, width := 0.07, n := 0) -> void:
	if not ok():
		return
	if n <= 0:
		n = 20 if aw else 14
	if Vfx.lite:
		n = maxi(n * 2 / 3, 8)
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


## 一弯新月（blade_wave，本传承三色 + 墨线）：翼一振扇出去的那道气刃
static func crescent(center: Vector3, fwd: Vector3, swing: Vector3, r: float, span: int, aw: bool, dur := 0.24) -> void:
	if not ok() or _cam_d(center) < 3.0 + r * 0.4:
		return
	var b := CgFx.arc_basis(fwd, swing)
	var m := CgFx.wave_mat(tri(aw), 0.75, 5.0)
	var mi := _mi(CgFx.crescent(span, 1), m)
	var y := b.y
	mi.global_transform = Transform3D(b.rotated(y, 0.35).scaled(Vector3.ONE * r * 0.8), center)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(y, -0.1).scaled(Vector3.ONE * r * 1.12), center), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## 气浪弧（air_tear）：墨靛夹紫藤
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", (pal(aw)["line"] as Color))
	m.set_shader_parameter("col_b", (pal(aw)["mid"] as Color))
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


## 破空：一圈立着的空间波动 + （rich）一片气浪弧
static func air_split(pos: Vector3, dir: Vector3, r: float, aw: bool, rich := false) -> void:
	if not ok() or _cam_d(pos) < 4.5:
		return
	CgFx.ring_warp(pos, dir, r, glow(aw), 0.4, 0.06 if rich else 0.045)
	if rich:
		tear(pos, dir, r * 0.6, r * 1.5, 0.42, aw)


## 一圈环（ring_mesh）：在 pos、法线 normal，半径 r0 → r1、dur 秒淡掉
static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, thick := 1.0, delay := 0.0) -> void:
	if not ok():
		return
	var standing := absf(normal.normalized().dot(Vector3.UP)) < 0.7
	if standing and _cam_d(pos) < 4.0 + r0 * 0.5:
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


# ---------------------------------------------------------------- 出手 / 命中

## 出手那一下：翼尖前一圈小环 + 一把窄锥针（顺着去向）
static func shot_flash(pos: Vector3, dir: Vector3, aw: bool, n := 1, heavy := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	needles(pos + d * 0.4, d, 3, aw, 2.4 if heavy else 1.5, 0.22, 0.06, 8 + 3 * n)
	if heavy:
		air_split(pos + d * 3.5, d, 1.4, aw, true)
		needles(pos + d * 0.6, d, 0, aw, 3.6, 0.26, 0.07, 14)


## 翎打中人：朝镜头的空间波动 + 贯穿的斩线（深底 / 本色 / 白芯）+ 逆着来向迸出一把针
static func hit(pos: Vector3, dir: Vector3, aw: bool, heavy := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var g := glow(aw)
	Vfx.space_ring(pos, 1.5 if heavy else 1.0, g, 0.32, 0.05 if heavy else 0.03)
	var p := tri(aw)
	var s := d.cross(Vector3.UP)
	s = (s.normalized() if s.length_squared() > 1e-4 else Vector3.RIGHT).rotated(d, randf_range(-0.6, 0.6))
	var L := 3.4 if heavy else 2.2
	Vfx._stroke(pos - s * L * 0.5, pos + s * L * 0.5, p[2], 0.42 if heavy else 0.3, 0.07, 0.2)
	Vfx._stroke(pos - s * L * 0.5, pos + s * L * 0.5, p[1], 0.2 if heavy else 0.14, 0.05, 0.2)
	Vfx._stroke(pos - s * L * 0.5, pos + s * L * 0.5, p[0], 0.07, 0.06, 0.16)
	needles(pos, -d, 3, aw, 2.2 if heavy else 1.4, 0.26, 0.06, 12 if heavy else 8)
	if heavy:
		needles(pos, d, 3, aw, 3.0, 0.3, 0.08, 14)


## 打空的翎扎进地面 / 墙：一小圈碎屑 + 小环
static func thunk(pos: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	Vfx.dust(pos + Vector3.UP * 0.1, 3 if Vfx.lite else 5, 2.0, 0.6)
	ring(pos + Vector3.UP * 0.05, Vector3.UP, 0.2, 0.9, 0.22, aw, 0.4)
	needles(pos, -dir, 3, aw, 1.0, 0.2, 0.05, 6)


# ---------------------------------------------------------------- 钉身

## 钉身：一根翎插在人身上（顺着来向、扎穿到背后）+ 身后墙 / 地上一圈放射裂纹（停 1 秒）+ 一把往身后扎的窄锥针 + 一圈波动
static func pin(target: Node3D, at: Vector3, dir: Vector3, back: Vector3, dur: float, aw: bool) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var g := glow(aw)
	Vfx.space_ring(at, 1.7, g, 0.38, 0.06)
	needles(at, d, 3, aw, 3.2, 0.3, 0.09, 16)
	CgFx.ring_warp(at + d * 0.5, d, 1.6, g, 0.36, 0.05)
	if back != Vector3.INF:
		Vfx.ground_break(back, 0.55, maxf(dur, 1.0))
		Vfx.dust(back + Vector3.UP * 0.2, 4 if Vfx.lite else 8, 3.0, 0.8)
		ring(back + Vector3.UP * 0.06, Vector3.UP, 0.4, 1.8, 0.3, aw, 0.5)
	# 插在身上的那根翎（挂在目标下，跟着走；dur 秒后淡掉）
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		var old := target.get_node_or_null(PIN_NAME)
		if old != null:
			old.name = PIN_NAME + "_old"
			old.queue_free()
		var mi := MeshInstance3D.new()
		mi.name = PIN_NAME
		mi.mesh = feather_mesh()
		var m := mat(aw, 0.02)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_to_group(GROUP)
		target.add_child(mi)
		# 翎根留在身前、翎尖扎穿到身后 0.6 米
		var tip := at + d * 0.6
		var root := tip - d * 1.7
		mi.global_transform = Transform3D(dir_basis(d).scaled(Vector3(1.4, 1.4, 1.7)), root)
		pulse(mi, m, 0.8, 0.3)
		var tw := mi.create_tween()
		tw.tween_interval(maxf(dur - 0.2, 0.05))
		tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.2)
		tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 羽桩

## 一根插在地上的翎（羽桩）：斜插、翎尖朝下，脚下一圈慢慢转的拾取环；life 秒后淡掉。返回节点（进 STAKE_GROUP）
static func stake(pos: Vector3, dir: Vector3, aw: bool, life := 5.0, remote := false) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "TjStake"
	holder.add_to_group(STAKE_GROUP)
	holder.add_to_group(GROUP)
	holder.set_meta("aw", aw)
	holder.set_meta("remote", remote)
	Vfx.root.add_child(holder)
	holder.global_position = pos
	var d := dir
	d.y = minf(d.y, -0.55)
	d = d.normalized() if d.length_squared() > 1e-4 else Vector3.DOWN
	var mi := MeshInstance3D.new()
	mi.mesh = feather_mesh()
	mi.material_override = shared_mat(aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	# 翎尖扎进地里 0.25 米：根留在外面（1.2 米长）
	var L := 1.25
	var tip := pos + d * 0.25
	mi.global_transform = Transform3D(dir_basis(d, Vector3.UP.cross(d) if absf(d.y) < 0.98 else Vector3.RIGHT).scaled(Vector3(1.35, 1.35, L)), tip - d * L)
	var rg := MeshInstance3D.new()
	rg.mesh = ring_mesh()
	rg.material_override = shared_mat(aw, "r")
	rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(rg)
	rg.position = Vector3.UP * 0.05
	rg.scale = Vector3(0.55, 0.3, 0.55)
	holder.scale = Vector3.ONE * 0.2
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := rg.create_tween().set_loops()
	spin.tween_property(rg, "rotation:y", TAU, 2.4).from(0.0)
	var tl := holder.create_tween()
	tl.tween_interval(maxf(life - 0.3, 0.05))
	tl.tween_property(holder, "scale", Vector3(0.05, 0.05, 0.05), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tl.tween_callback(holder.queue_free)
	return holder


## 拾回一根：桩上的翎拔起来、沿一道弧飞回人身上（to_wr = 人，飞到时人在哪就飞到哪）
static func stake_pick(st: Node3D, to_wr: WeakRef, aw: bool) -> void:
	if st == null or not is_instance_valid(st):
		return
	var from := st.global_position + Vector3.UP * 0.6
	st.remove_from_group(STAKE_GROUP)
	st.queue_free()
	if not ok():
		return
	var mi := _mi(feather_mesh(), shared_mat(aw))
	mi.global_transform = Transform3D(dir_basis(Vector3.UP).scaled(Vector3.ONE * 1.1), from)
	var mid := from + Vector3.UP * 1.6
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(mi):
			return
		var who: Node3D = to_wr.get_ref() as Node3D if to_wr != null else null
		var to := (who.global_position + Vector3.UP * 1.3) if who != null and is_instance_valid(who) else from + Vector3.UP * 3.0
		var a := from.lerp(mid, t)
		var b := mid.lerp(to, t)
		var p := a.lerp(b, t)
		var v := b - a
		mi.global_transform = Transform3D(dir_basis(v if v.length_squared() > 1e-4 else Vector3.UP).scaled(Vector3.ONE * lerpf(1.1, 0.5, t)), p), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	ring(from - Vector3.UP * 0.5, Vector3.UP, 0.3, 1.2, 0.25, aw, 0.4)
	sfx("pickup", -14.0, 1.5)


## 远端：离 pos 最近的羽桩（within 米内）
static func stake_near(pos: Vector3, within := 1.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(STAKE_GROUP):
		var s := n as Node3D
		if s == null or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		var d := s.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = s
	return best


# ---------------------------------------------------------------- Z 瞄准线

## Z 的瞄准线：身前一道细紫芒（dur 秒），从 from 沿 dir 伸 length 米
static func aim_line(from: Vector3, dir: Vector3, length: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var st := DragonBody._begin()
	_p(st, Vector3.ZERO, Vector3(0, 0, -1.0), 0.09, 0.03, 0.09, 0.03, Vector3.UP, Vector2(1.0, 1.0), Vector2(1.0, 0.7))
	var m := mat(aw, 0.012)
	var mi := _mi(st.commit(), m)
	var b := dir_basis(d)
	mi.global_transform = Transform3D(b.scaled(Vector3(1, 1, 0.02)), from)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b.scaled(Vector3(1.0 + 0.6 * (1.0 - k), 1.0 + 0.6 * (1.0 - k), length * k)), from), 0.02, 1.0, dur * 0.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_interval(dur * 0.45)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.15)
	tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- R 预警 / 落翎

## R 的预警：地上一圈厚环（脉动）+ 一圈从外往里收的细环 + 圈心上空一团聚着的翎影（转着往下压）
static func warn(ground: Vector3, r: float, dur: float, aw: bool, n_shadow := 10) -> void:
	if not ok():
		return
	var p := ground + Vector3.UP * 0.06
	var m := mat(aw, 0.03)
	var mi := _mi(ring_mesh(), m)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 0.5, r)), p)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(mi):
			var k := 1.0 + 0.03 * sin(t * 28.0)
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * k, 0.5, r * k)), p)
			m.set_shader_parameter("pulse", 0.2 + 0.2 * sin(t * 28.0)), 0.0, dur, dur)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.5, dur, aw, 0.35)
	QiFx.wave(p + Vector3.UP * 0.2, r * 1.2, glow(aw), dur, true, 0.05)
	# 翎影：圈心上方 8~10 米一圈翎，尖朝下、转着往里收
	var top := ground + Vector3.UP * 9.0
	var holder := Node3D.new()
	holder.add_to_group(GROUP)
	Vfx.root.add_child(holder)
	holder.global_position = top
	var nn := n_shadow if not Vfx.lite else maxi(n_shadow * 2 / 3, 5)
	for i in nn:
		var a := TAU * float(i) / float(nn)
		var f := MeshInstance3D.new()
		f.mesh = feather_mesh()
		f.material_override = shared_mat(aw)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(f)
		var off := Vector3(cos(a), 0.0, sin(a)) * r * 0.55
		f.transform = Transform3D(dir_basis(Vector3.DOWN + off.normalized() * 0.15, off.normalized()).scaled(Vector3(1.8, 1.8, 2.2)), off)
	holder.scale = Vector3.ONE * 0.3
	var th := holder.create_tween()
	th.set_parallel(true)
	th.tween_property(holder, "scale", Vector3.ONE, dur * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	th.tween_property(holder, "rotation:y", 1.6, dur)
	th.chain().tween_callback(holder.queue_free)


## 一根翎从天上竖着落下来（dur 秒），落地扎进去 + 碎屑；big = 中心那根巨翎
static func rain_drop(from: Vector3, to: Vector3, dur: float, aw: bool, big := false, delay := 0.0) -> void:
	if not ok():
		return
	var dart: GDScript = load("res://scripts/inherit/tianyu_jianjue/tj_dart.gd")
	var n: Node3D = dart.call("make", 5 if big else 4, aw, 3.6 if big else 2.1, true)
	if n == null:
		return
	n.visible = delay <= 0.0
	var d := (to - from).normalized()
	n.call("place", from, d)
	var tw := n.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: n.visible = true)
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(n):
			n.call("place", from.lerp(to, t * t), d), 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		if is_instance_valid(n):
			n.call("finish", false)
		if big:
			big_land(to, aw)
		else:
			thunk(to, d, aw))


## 巨翎落地：浅坑的画面那一层（坑本身由 kit 的 blast 挖）+ 平躺波动 + 一圈拱起的石块 + 一把往上的针
static func big_land(ground: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(ground + Vector3.UP * 0.3, 6.0, g, 0.42, false, 0.06)
	ring(ground + Vector3.UP * 0.1, Vector3.UP, 1.0, 4.5, 0.4, aw, 0.5)
	needles(ground + Vector3.UP * 0.4, Vector3.UP, 0, aw, 3.4, 0.36, 0.09, 18)
	var p := pal(aw)
	HeroFx.block_ring(ground, 2.4, [p["lo"], Color(0.34, 0.33, 0.36), p["hi"]], 8 if not Vfx.lite else 5, 0.55, 0.9, 0.4)
	Vfx.dust(ground + Vector3.UP * 0.3, 10 if not Vfx.lite else 6, 5.0, 1.2)
	sfx("fist_boom", -6.0, 0.85)


# ---------------------------------------------------------------- Q 凌空

## 起手的一记往下的风：平躺波动 + 两圈贴地环 + 一圈贴地针 + 往外飘的羽片
static func gust(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var ground := Vector3(pos.x, minf(floor_at(pos), pos.y), pos.z)
	QiFx.wave(pos, r * 1.3, g, 0.32, false, 0.05)
	ring(ground + Vector3.UP * 0.1, Vector3.UP, 0.5, r * 1.6, 0.4, aw, 0.45)
	ring(pos - Vector3.UP * 0.6, Vector3.UP, 0.4, r * 1.1, 0.3, aw, 0.4, 0.05)
	needles(pos - Vector3.UP * 0.4, Vector3.UP, 2, aw, r * 0.9, 0.3, 0.06, 16)
	feather_chips(pos, 6 if not Vfx.lite else 4, aw, 3.0)
	if pos.y - ground.y < 6.0:
		Vfx.dust(ground + Vector3.UP * 0.2, 6 if not Vfx.lite else 3, 4.0, 1.0)
	sfx("elem_wing", -6.0, 0.91)


## 扇翼一下：脚下一小圈平躺波动 + 两片羽片
static func flap(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	QiFx.wave(pos - Vector3.UP * 0.5, 1.8, glow(aw), 0.3, false, 0.03)
	feather_chips(pos, 2, aw, 1.5)


## 几片白羽片：从 pos 往外飘、慢慢落（翎的小号，0.35 米，转着落 1.2 秒）
static func feather_chips(pos: Vector3, n: int, aw: bool, spread := 2.0) -> void:
	if not ok():
		return
	for i in n:
		var mi := _mi(feather_mesh(), shared_mat(aw))
		var a := randf() * TAU
		var out := Vector3(cos(a), randf_range(-0.2, 0.4), sin(a)) * randf_range(0.6, 1.0) * spread
		var p0 := pos + Vector3(cos(a), 0.0, sin(a)) * 0.4
		var spin := Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))
		var sc := randf_range(0.32, 0.42)
		mi.global_transform = Transform3D(Basis.from_euler(spin * 0.1).scaled(Vector3.ONE * sc), p0)
		var tw := mi.create_tween()
		tw.tween_method(func(t: float) -> void:
			if is_instance_valid(mi):
				var p := p0 + out * (1.0 - pow(1.0 - t, 2.0)) - Vector3.UP * t * t * 1.4
				mi.global_transform = Transform3D(Basis.from_euler(spin * t).scaled(Vector3.ONE * sc * (1.0 - 0.6 * t * t)), p), 0.0, 1.0, randf_range(0.9, 1.3))
		tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 觉醒开场 / 终结

## 觉醒开场：身周一圈翎环往外射（视觉，判定在 kit）+ 收放的波动
static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.5, g, 0.22, true, 0.05)
	var dart: GDScript = load("res://scripts/inherit/tianyu_jianjue/tj_dart.gd")
	var n := 12 if not Vfx.lite else 8
	for i in n:
		var a := TAU * float(i) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		var dn: Node3D = dart.call("make", 0, aw, 1.2, true)
		if dn != null:
			dn.call("fly", pos + d * 0.8, d, 34.0, r)
	later(0.12, func() -> void:
		QiFx.wave(pos, r * 1.2, g, 0.4, false, 0.05)
		ring(pos - Vector3.UP * 0.6, Vector3.UP, 1.0, r, 0.4, aw, 0.6))
	needles(pos, Vector3.UP, 2, aw, r * 0.6, 0.35, 0.08, 24)
	sfx("awaken", -8.0, 1.2)


## 终结巨剑成形：上空 pre 秒里 64 根翎（手机 32）从四面八方飞来拼成巨剑（剑尖朝下）、地上 7 米圈、往里收的平躺气浪 ×2。返回巨剑节点
static func fin_form(point: Vector3, ground: Vector3, r: float, pre: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var g := glow(aw)
	warn(ground, r, pre + 0.1, aw, 0)
	QiFx.wave(ground + Vector3.UP * 0.3, 10.0, g, pre, true, 0.06)
	# 巨剑那儿：一圈立着的空间波动往里收（朝镜头那一面），剑在里面成形
	later(pre * 0.2, func() -> void:
		var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null and Vfx.root.is_inside_tree() else null
		var n := (cam.global_position - point).normalized() if cam != null else Vector3.BACK
		CgFx.ring_warp(point - Vector3.UP * 3.0, n, 4.5, g, pre * 0.7, 0.06))
	# 飞来的翎（视觉）：从巨剑周围 12 米的球面上飞向剑身
	var dart: GDScript = load("res://scripts/inherit/tianyu_jianjue/tj_dart.gd")
	var n := 20 if not Vfx.lite else 10
	for i in n:
		var a := TAU * float(i) / float(n)
		var from := point + Vector3(cos(a) * 11.0, randf_range(-3.0, 4.0), sin(a) * 11.0)
		var to := point + Vector3(0.0, randf_range(-5.5, -1.0), 0.0)
		var dn: Node3D = dart.call("make", 0, aw, 1.3, true)
		if dn != null:
			var dl := randf_range(0.0, pre * 0.55)
			dn.visible = false
			dn.call("place", from, (to - from).normalized())
			var tw := dn.create_tween()
			tw.tween_interval(dl)
			tw.tween_callback(func() -> void: dn.visible = true)
			tw.tween_method(func(t: float) -> void:
				if is_instance_valid(dn):
					dn.call("place", from.lerp(to, t * t), (to - from).normalized()), 0.0, 1.0, maxf(pre * 0.4, 0.15))
			tw.tween_callback(dn.queue_free)
	# 巨剑：放大 1.5 倍（10.5 米长、2.5 米宽），暗部提亮（背光那一面别成一根黑棍）、墨线加粗
	# 墨线 0.07 → 0.022：64 根细翎每根都套一层墨线壳，粗了放大后黑边盖过剑身（逐帧里整把剑是一根暗线）
	var m := mat(aw, 0.022, 3.2)
	var p0 := pal(aw)
	m.set_shader_parameter("col_lo", (p0["lo"] as Color).lerp(p0["mid"], 0.8))
	m.set_shader_parameter("pulse", 0.35)
	var gs := _mi(gsword_mesh(), m)
	# 剑是平的（剑面在本地 XY）：转到剑面朝镜头（只转水平朝向），别让镜头看到的是剑的侧棱
	var cam0 := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null and Vfx.root.is_inside_tree() else null
	var to0 := (cam0.global_position - point) if cam0 != null else Vector3.BACK
	var yaw0 := atan2(to0.x, to0.z) if Vector2(to0.x, to0.z).length_squared() > 1e-4 else 0.0
	gs.global_transform = Transform3D(Basis(Vector3.UP, yaw0).scaled(Vector3.ONE * 0.05), point)
	var tw2 := gs.create_tween()
	tw2.tween_interval(pre * 0.25)
	tw2.tween_method(func(k: float) -> void:
		if is_instance_valid(gs):
			gs.global_transform = Transform3D(Basis(Vector3.UP, yaw0 + (1.0 - k) * 2.4).scaled(Vector3.ONE * maxf(k, 0.05) * GS_K), point + Vector3.UP * (1.0 - k) * 2.0), 0.05, 1.0, pre * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_callback(func() -> void:
		if is_instance_valid(gs):
			# 成形那一下鼓亮，然后一直留 0.6 的自发光：dragon_half 是受光的，镜头在剑的背光面（逐帧里 0.3 还是一根暗红棍子）
			var tp := gs.create_tween()
			tp.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), 1.1, 0.6, 0.3)
			needles(gs.global_position - Vector3.UP * 5.0, Vector3.UP, 1, aw, 6.0, 0.4, 0.1, 24))
	expire(gs, pre + 3.0)
	sfx("blade_draw", -4.0, 0.7)
	return gs


## 终结巨剑砸下：drop 秒落到 ground，落地 = 最大的一下（不闪全屏；冲击帧归 kit 本机）
static func fin_slam(gs: Node3D, ground: Vector3, r: float, drop: float, aw: bool) -> void:
	if gs != null and is_instance_valid(gs):
		var b0 := gs.global_basis
		var p0 := gs.global_position
		var m := gs.material_override as ShaderMaterial
		var land := ground + Vector3.UP * (6.2 * GS_K)      # 剑尖（本地 -6.6 × 1.5）扎进地里 0.6 米
		var tw := gs.create_tween()
		tw.tween_method(func(k: float) -> void:
			if is_instance_valid(gs):
				gs.global_transform = Transform3D(b0, p0.lerp(land, k * k)), 0.0, 1.0, drop)
		tw.tween_interval(0.45)
		tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.3)
		tw.tween_callback(gs.queue_free)
		# 下落途中：一圈竖直的拖尾
		if ok():
			var dart: GDScript = load("res://scripts/inherit/tianyu_jianjue/tj_dart.gd")
			for i in 4:
				var a := TAU * float(i) / 4.0 + 0.4
				var off := Vector3(cos(a), 0.0, sin(a)) * 1.1
				var dn: Node3D = dart.call("make", 4, aw, 2.0, true)
				if dn != null:
					var f0 := p0 + off - Vector3.UP * 2.0
					var f1 := ground + off + Vector3.UP * 0.5
					dn.call("place", f0, Vector3.DOWN)
					var td := dn.create_tween()
					td.tween_method(func(t: float) -> void:
						if is_instance_valid(dn):
							dn.call("place", f0.lerp(f1, t * t), Vector3.DOWN), 0.0, 1.0, drop)
					td.tween_callback(dn.queue_free)
	later(drop, func() -> void: fin_land(ground, r, aw))


static func fin_land(ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p := pal(aw)
	QiFx.wave(ground + Vector3.UP * 0.4, 12.0, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.4, 8.0, g, 0.42, false, 0.06, 0.08)
	CgFx.ring_warp(ground + Vector3.UP * 0.3, Vector3.UP, r * 1.6, g, 0.55, 0.08)
	for k in 3:
		ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.5 + 0.2 * float(k)), r * (1.5 + 0.5 * float(k)), 0.5 + 0.1 * float(k), aw, 0.7, 0.1 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.5, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.5)
	Vfx.dust(ground + Vector3.UP * 0.4, 22 if not Vfx.lite else 11, 9.0, 2.0)
	HeroFx.block_ring(ground, r * 0.8, [p["lo"], Color(0.34, 0.33, 0.36), p["hi"]], 14 if not Vfx.lite else 8, 0.9, 1.6, 0.5)
	later(0.1, func() -> void:
		HeroFx.block_ring(ground, r * 1.25, [p["lo"], Color(0.36, 0.35, 0.38)], 12 if not Vfx.lite else 6, 0.7, 1.2, 0.45))
	tear(ground + Vector3.UP * 1.5, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	needles(ground + Vector3.UP * 0.6, Vector3.UP, 0, aw, 6.0, 0.5, 0.12, 28)
	needles(ground + Vector3.UP * 0.3, Vector3.UP, 2, aw, r * 1.2, 0.45, 0.1, 28)
	Vfx.shockwave(ground + Vector3.UP * 0.6, Vector3.UP, g, 2.2)
	feather_chips(ground + Vector3.UP * 1.5, 10 if not Vfx.lite else 5, aw, 6.0)
	sfx("quake", -3.0, 0.8)
	sfx("fist_boom", -2.0, 0.7)


## 漫画冲击帧（只本机，终结那一下；平时不全屏闪 —— 觉醒终结是用户点名的例外）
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

## 新材质组合各摆一份：剑翎 / 短剑 / 剑穗 / 巨剑 / 环（dragon_half + 墨线）、针芒、新月、气浪弧
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for mesh: Mesh in [feather_mesh(), sword_mesh(), tassel_mesh(), ring_mesh(), gsword_mesh()]:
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
	var cr := MeshInstance3D.new()
	cr.mesh = CgFx.crescent(120, 1)
	cr.material_override = CgFx.wave_mat(tri(false))
	cr.scale = Vector3.ONE * 0.2
	out.append(cr)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
