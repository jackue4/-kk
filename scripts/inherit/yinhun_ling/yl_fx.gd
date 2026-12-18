extends RefCounted
## 上古传承「引魂铃」的画面件（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/yinhun_ling/DESIGN.md 第六节）。
## 都是静态函数：本机（kit_yinhun_ling）和别人机器上（remote_fx）调同一个。
## 不新写着色器：方块件全部走化龙的 dragon_half + dragon_half_outline（换配色 uniform，化龙预热里已编过），
## 空间波动 / 气浪弧借 CgFx.ring_warp / air_tear、QiFx.wave、Vfx.space_ring。
##   网格（按名缓存在 Vfx.root 的 meta 上，技能脚本这一路不放 static var）：
##     bell   手铃（握把在原点、往 -Y 伸：柄 → 金钮 → 铃肩 → 八棱铃身 → 金口 → 发光魂舌），约 0.64 米
##     paper  柄上垂的黄符（朱砂一道）
##     wisp   幽魂火（方块火苗，深根亮尖，往 +Y）
##     ring   声环：XZ 平面、半径 1 的厚环（外圈亮细环 + 内圈深色厚环 + 墨线）；立着 = 声浪，平躺 = 钟响
##     cage   钟笼：钟口厚环 + 金唇 + 腰箍 + 冠箍 + 8 根竖肋 + 钟顶 + 钟钮（镂空，罩着的人看得见），半径 1、高 1.55
##   成套画面：sound_wave（锥形声浪）· hit_ring（命中）· warn_ring（钟的预警）· cage_drop / cage_land_fx / cage_toll / cage_break（钟）·
##     chain / chain_retract（勾魂索）· soul_fly / soul_line（扯魂）· mark_set（魂印小铃）· awk_burst · fin_rise / fin_slam（终结巨铃）· sfx（合成铃声）
## 所有临时节点进组 GROUP（走查数它们有没有收干净）。延时回调一律先 is_instance_valid。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "yl5_fx"
const CAGE_GROUP := "yl5_cage"
const MARK_NAME := "YlMark"
const SND := "res://assets/inherit/yinhun_ling/%s.wav"
const FIN_S := 11.0          # 终结巨铃的缩放（手铃网格 × 11 ≈ 7 米高）
const FIN_HANG := 2.5        # 升起后铃口离地多高

## 平时青玉（深底 + 魂青光 + 古金铃口），觉醒冥紫；黄符单独一套
const PAL := {"hi": Color(0.2, 0.68, 0.6), "lo": Color(0.02, 0.11, 0.12), "glow": Color(0.5, 1.0, 0.86),
	"accent": Color(0.96, 0.74, 0.3), "line": Color(0.01, 0.05, 0.05)}
const PAL_AW := {"hi": Color(0.62, 0.42, 0.95), "lo": Color(0.1, 0.02, 0.2), "glow": Color(0.82, 0.56, 1.0),
	"accent": Color(1.0, 0.86, 0.5), "line": Color(0.06, 0.01, 0.09)}
const PAPER := {"hi": Color(0.98, 0.86, 0.42), "lo": Color(0.55, 0.38, 0.1), "glow": Color(1.0, 0.9, 0.55),
	"accent": Color(0.78, 0.07, 0.04), "line": Color(0.16, 0.08, 0.02)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


## 招式的主色（空间波动 / 气浪弧的染色、飘字之类）
static func glow(aw: bool) -> Color:
	return (PAL_AW if aw else PAL)["glow"]


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, kind := "jade", line_w := 0.014) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, kind)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "jade") -> void:
	if m == null:
		return
	var p: Dictionary = PAPER if kind == "paper" else pal(aw)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 1.0 if kind == "paper" else (4.2 if aw else 3.6))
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
	var k := "yl5_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 八棱的一段（两条方锥台错开 45°）
static func _p8(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	_p(st, a, b, wa, wb, wa, wb, Vector3(0, 0, 1), shade, gl, acc)
	_p(st, a, b, wa, wb, wa, wb, Vector3(1, 0, 1).normalized(), shade, gl, acc)


static func bell_mesh() -> ArrayMesh:
	return _cached("bell", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var k := 1.2
		var y := func(v: float) -> Vector3: return Vector3(0.0, -v * k, 0.0)
		# 柄（深青玉）→ 金钮
		_p(st, y.call(-0.02), y.call(0.13), 0.05 * k, 0.055 * k, 0.05 * k, 0.055 * k, Vector3(0, 0, 1), Vector2(0.2, 0.35), Vector2(0.0, 0.05))
		_p8(st, y.call(0.12), y.call(0.17), 0.1 * k, 0.12 * k, Vector2(0.7, 0.9), Vector2(0.1, 0.2), 1.0)
		# 铃肩 → 铃身（八棱，往下撇开）
		_p8(st, y.call(0.17), y.call(0.24), 0.12 * k, 0.21 * k, Vector2(0.25, 0.45), Vector2(0.0, 0.05))
		_p8(st, y.call(0.24), y.call(0.47), 0.21 * k, 0.3 * k, Vector2(0.45, 0.8), Vector2(0.05, 0.22))
		# 腰上一道细金箍（符纹）
		_p8(st, y.call(0.335), y.call(0.355), 0.262 * k, 0.266 * k, Vector2(0.8, 0.9), Vector2(0.3, 0.4), 1.0)
		# 铃口金唇
		_p8(st, y.call(0.46), y.call(0.53), 0.31 * k, 0.345 * k, Vector2(0.75, 1.0), Vector2(0.25, 0.45), 1.0)
		# 魂舌：一团从铃口里探出来的魂火（亮）
		_p8(st, y.call(0.4), y.call(0.53), 0.07 * k, 0.09 * k, Vector2(0.9, 1.0), Vector2(0.8, 1.0))
		_p(st, y.call(0.53), y.call(0.64), 0.09 * k, 0.012, 0.09 * k, 0.012, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		return st.commit())


static func paper_mesh() -> ArrayMesh:
	return _cached("paper", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var k := 1.2
		var top := Vector3(0.05, -0.08, 0.0) * k
		var knot := Vector3(0.2, -0.2, 0.0) * k
		var bot := Vector3(0.22, -0.62, 0.03) * k
		# 系绳 + 符纸 + 一道朱砂（UV2.x = 金饰位 = 朱砂色）
		_p(st, top, knot, 0.02 * k, 0.02 * k, 0.02 * k, 0.02 * k, Vector3(0, 0, 1), Vector2(0.1, 0.2), Vector2(0.0, 0.0), 1.0)
		_p(st, knot, bot, 0.11 * k, 0.12 * k, 0.014 * k, 0.014 * k, Vector3(0, 0, 1), Vector2(0.75, 0.95), Vector2(0.05, 0.1))
		var g0 := knot.lerp(bot, 0.2) + Vector3(0, 0, 0.0)
		var g1 := knot.lerp(bot, 0.78)
		_p(st, g0, g1, 0.035 * k, 0.03 * k, 0.022 * k, 0.022 * k, Vector3(0, 0, 1), Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)
		_p(st, g0.lerp(g1, 0.35) + Vector3(-0.035, 0, 0) * k, g0.lerp(g1, 0.35) + Vector3(0.035, 0, 0) * k,
				0.022 * k, 0.022 * k, 0.022 * k, 0.022 * k, Vector3(0, 0, 1), Vector2(0.6, 0.6), Vector2(0.0, 0.0), 1.0)
		return st.commit())


static func wisp_mesh() -> ArrayMesh:
	return _cached("wisp", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p8(st, Vector3(0, -0.07, 0), Vector3(0, 0.06, 0), 0.13, 0.18, Vector2(0.1, 0.45), Vector2(0.2, 0.5))
		_p8(st, Vector3(0, 0.06, 0), Vector3(0, 0.19, 0), 0.18, 0.1, Vector2(0.45, 0.85), Vector2(0.5, 0.85))
		_p(st, Vector3(0, 0.19, 0), Vector3(0.025, 0.36, 0.0), 0.1, 0.008, 0.1, 0.008, Vector3(0, 0, 1), Vector2(0.85, 1.0), Vector2(0.85, 1.0))
		_p(st, Vector3(0.05, 0.1, 0), Vector3(0.1, 0.23, 0.0), 0.06, 0.006, 0.06, 0.006, Vector3(0, 0, 1), Vector2(0.7, 1.0), Vector2(0.6, 1.0))
		_p(st, Vector3(-0.05, 0.08, 0.02), Vector3(-0.09, 0.2, 0.02), 0.05, 0.005, 0.05, 0.005, Vector3(0, 0, 1), Vector2(0.7, 1.0), Vector2(0.6, 1.0))
		return st.commit())


## 半径 1 的厚环（XZ 平面，绕 Y）：外圈一道亮细环、内圈一道深色厚环
static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_ring(st, 1.0, 0.07, 0.16, 0.0, Vector2(1.0, 1.0), Vector2(0.95, 0.95), 0.0, 28)
		_ring(st, 0.88, 0.16, 0.26, 0.0, Vector2(0.22, 0.22), Vector2(0.06, 0.06), 0.0, 28)
		return st.commit())


static func _ring(st: SurfaceTool, r: float, w: float, h: float, y: float, shade: Vector2, gl: Vector2, acc: float, n: int) -> void:
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		# 每段两头各多伸一点，接缝不露
		var e := (a1 - a0) * 0.08
		var p0 := Vector3(cos(a0 - e) * r, y, sin(a0 - e) * r)
		var p1 := Vector3(cos(a1 + e) * r, y, sin(a1 + e) * r)
		_p(st, p0, p1, w, w, h, h, Vector3.UP, shade, gl, acc)


static func cage_mesh() -> ArrayMesh:
	return _cached("cage", func() -> ArrayMesh:
		var st := DragonBody._begin()
		# 钟口：深色厚环 + 亮边 + 金唇
		_ring(st, 0.97, 0.13, 0.16, 0.08, Vector2(0.25, 0.5), Vector2(0.05, 0.2), 0.0, 32)
		_ring(st, 1.04, 0.05, 0.07, 0.03, Vector2(0.9, 0.9), Vector2(0.3, 0.3), 1.0, 32)
		_ring(st, 0.93, 0.03, 0.05, 0.17, Vector2(1.0, 1.0), Vector2(1.0, 1.0), 0.0, 32)
		# 腰箍（发光）/ 冠箍
		_ring(st, 0.86, 0.06, 0.07, 0.74, Vector2(0.8, 0.8), Vector2(0.75, 0.75), 0.0, 28)
		_ring(st, 0.56, 0.07, 0.08, 1.14, Vector2(0.6, 0.6), Vector2(0.3, 0.3), 1.0, 24)
		# 8 根竖肋：钟口 → 腰 → 肩 → 顶
		for i in 8:
			var a := TAU * float(i) / 8.0 + PI / 8.0
			var rd := Vector3(cos(a), 0.0, sin(a))
			var p0 := rd * 0.98 + Vector3.UP * 0.12
			var p1 := rd * 0.88 + Vector3.UP * 0.74
			var p2 := rd * 0.62 + Vector3.UP * 1.12
			var p3 := rd * 0.26 + Vector3.UP * 1.3
			_p(st, p0, p1, 0.075, 0.07, 0.075, 0.07, rd, Vector2(0.3, 0.6), Vector2(0.15, 0.45))
			_p(st, p1, p2, 0.07, 0.065, 0.07, 0.065, rd, Vector2(0.6, 0.75), Vector2(0.45, 0.6))
			_p(st, p2, p3, 0.065, 0.06, 0.065, 0.06, rd, Vector2(0.75, 0.85), Vector2(0.6, 0.7))
		# 钟顶 + 钟钮 + 钮环
		_p8(st, Vector3(0, 1.24, 0), Vector3(0, 1.38, 0), 0.62, 0.34, Vector2(0.3, 0.55), Vector2(0.0, 0.15))
		_p8(st, Vector3(0, 1.38, 0), Vector3(0, 1.5, 0), 0.2, 0.17, Vector2(0.8, 0.9), Vector2(0.15, 0.3), 1.0)
		_p(st, Vector3(-0.12, 1.48, 0), Vector3(-0.08, 1.62, 0), 0.06, 0.06, 0.06, 0.06, Vector3(0, 0, 1), Vector2(0.8, 0.9), Vector2(0.2, 0.3), 1.0)
		_p(st, Vector3(0.12, 1.48, 0), Vector3(0.08, 1.62, 0), 0.06, 0.06, 0.06, 0.06, Vector3(0, 0, 1), Vector2(0.8, 0.9), Vector2(0.2, 0.3), 1.0)
		_p(st, Vector3(-0.1, 1.62, 0), Vector3(0.1, 1.62, 0), 0.06, 0.06, 0.06, 0.06, Vector3(0, 1, 0), Vector2(0.9, 0.9), Vector2(0.3, 0.3), 1.0)
		return st.commit())


## 勾魂索：沿 -Z 从 0 到 -length，一节一节的魂扣（0.42 米一节，错开 45°）+ 一根贯穿的亮芯；按长度现搭（不缓存）
static func chain_mesh(length: float, thin := 1.0) -> ArrayMesh:
	var st := DragonBody._begin()
	var link := 0.42
	var n := maxi(int(ceil(length / link)), 1)
	for i in n:
		var z0 := -float(i) * link
		var z1 := -minf(float(i + 1) * link, length + 0.05)
		var hint := Vector3(0, 1, 0) if i % 2 == 0 else Vector3(1, 1, 0).normalized()
		var bright := i % 2 == 0
		_p(st, Vector3(0, 0, z0 - 0.02), Vector3(0, 0, z1 + 0.02), 0.14 * thin, 0.12 * thin, 0.1 * thin, 0.09 * thin, hint,
				Vector2(0.35, 0.55) if bright else Vector2(0.15, 0.3), Vector2(0.35, 0.55) if bright else Vector2(0.05, 0.15))
	_p(st, Vector3(0, 0, 0.05), Vector3(0, 0, -length), 0.05 * thin, 0.05 * thin, 0.05 * thin, 0.05 * thin, Vector3.UP, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
	return st.commit()


# ---------------------------------------------------------------- 小工具

static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(GROUP)
	Vfx.root.add_child(mi)
	return mi


## 以 normal 为 Y 轴的基（声环立着 = normal 是去向；平躺 = UP）
static func _basis_y(normal: Vector3) -> Basis:
	var y := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


## 一圈声环：在 pos、法线 normal，半径 r0 → r1、dur 秒；thick = 沿法线的厚度倍数；delay 秒后才出现
static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, thick := 1.0, delay := 0.0, line_w := 0.03) -> void:
	if not ok():
		return
	var standing := absf(normal.normalized().dot(Vector3.UP)) < 0.7
	if standing and _cam_d(pos) < 4.5 + r0 * 0.5:
		return      # 手册第七条：贴着镜头的立环不画（糊满屏、形状反而看不出来）
	var m := mat(aw, "jade", line_w)
	var mi := _mi(ring_mesh(), m)
	var b := _basis_y(normal)
	var th := clampf(thick, 0.3, 4.0)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r0, th, r0)), pos)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: mi.visible = true)
	tw.tween_method(func(r: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, th, r)), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.5)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.5)
	tf.tween_callback(mi.queue_free)


## 合成铃声（assets/inherit/yinhun_ling/*.wav，_tasks/inherit/yinhun_ling/make_bell_sfx.py 出的）：ring 手铃 · toll 钟响 · gong 巨钟
static func sfx(name: String, db := 0.0, pitch := 1.0) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var key := "yl5_snd_" + name
	var stream: AudioStream = null
	if Vfx.root.has_meta(key):
		stream = Vfx.root.get_meta(key)
	else:
		var path := SND % ("yl_" + name)
		if not ResourceLoader.exists(path):
			return
		stream = load(path) as AudioStream
		Vfx.root.set_meta(key, stream)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db + 3.0      # 2026-12-15 换的新铃声比原来轻 3 dB
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	Vfx.root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# ---------------------------------------------------------------- E 声浪

## 一道锥形声浪：三圈立着的声环从 origin 沿 dir 推到 reach（半径跟着锥口张开，≤ 5.5 米），每 4 米一圈立着的空间波动，尾端两片气浪弧
static func sound_wave(origin: Vector3, dir: Vector3, reach: float, half: float, aw: bool, speed := 30.0, big := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var g := glow(aw)
	var dur := reach / maxf(speed, 1.0)
	var tn := tan(half)
	for k in 3:
		var lag := 0.06 * float(k)
		var shrink := 1.0 - 0.14 * float(k)
		var thick := (2.2 if big else 1.6) * shrink
		var m := mat(aw, "jade", 0.035)
		var mi := _mi(ring_mesh(), m)
		var b := _basis_y(d)
		mi.visible = false
		var at := func(x: float) -> void:
			if not is_instance_valid(mi):
				return
			var p := origin + d * x
			var r := clampf(x * tn, 0.9, 5.5) * shrink
			mi.visible = _cam_d(p) > 4.5 + r * 0.3
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, thick, r)), p)
		var tw := mi.create_tween()
		tw.tween_interval(lag)
		tw.tween_method(at, 1.0, reach, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		var tf := mi.create_tween()
		tf.tween_interval(lag + dur * 0.62)
		tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.38 + 0.08)
		tf.tween_callback(mi.queue_free)
	# 前锋劈开空气：每 4 米（手机 7 米）一圈立着的空间波动，按距离放
	var gap := 7.0 if Vfx.lite else 4.0
	var x := 3.0
	while x < reach:
		var px := origin + d * x
		var rr := clampf(x * tn, 1.0, 5.0)
		_later(x / speed, func() -> void:
			if _cam_d(px) > 5.0:
				CgFx.ring_warp(px, d, rr * 1.15, g, 0.42, 0.06 if big else 0.045))
		x += gap
	# 尾端：两片墨黑夹青玉的气浪弧
	var tail := origin + d * reach * 0.85
	_later(dur * 0.8, func() -> void:
		tear(tail, d, 1.5, clampf(reach * tn, 2.5, 5.5), 0.5, aw)
		if big and not Vfx.lite:
			tear(tail - d * 1.2, d, 1.2, clampf(reach * tn, 2.0, 4.5), 0.4, aw))
	# 起手：铃口一圈小声环 + 收气
	ring(origin + d * 0.6, d, 0.35, 1.3, 0.22, aw, 1.2)


## 兜底释放：sec 秒后一定 queue_free。计时挂在节点自己的 tween 上（节点先没了，tween 跟着没，不会再调）——
## 2026-12-02 修：原来用 SceneTree 计时器 + 攥着节点的 lambda，节点按正常流程先释放后计时器照响，
## 引擎报「Lambda capture at index 0 was freed」（网页发布版碰已释放对象可能整页崩）
static func _expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


## 延时回调（挂在 Vfx.root 上的计时器；Vfx.root 是常驻的）。fn 里只许攥数值 / WeakRef，别直接攥节点
## （计时器比节点活得久时引擎会报 Lambda capture freed）
static func _later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	if sec <= 0.0:
		fn.call()
		return
	var t := Vfx.root.get_tree().create_timer(sec, false)
	t.timeout.connect(func() -> void:
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			fn.call())


## 气浪弧（air_tear）：墨黑夹本色
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", (pal(aw)["line"] as Color))
	m.set_shader_parameter("col_b", (pal(aw)["hi"] as Color))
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


## 命中：朝镜头的空间波动 + 一圈立着的小声环 + 火星
static func hit_ring(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	Vfx.space_ring(pos, 1.6 if big else 1.2, g, 0.36, 0.05 if big else 0.035)
	ring(pos, dir, 0.4, 1.5 if big else 1.1, 0.24, aw, 1.0)
	Vfx.hit(pos, dir, g, 1.1 if big else 0.8)


# ---------------------------------------------------------------- Q 钟

## 钟的预警：落点一圈贴地的厚环（脉动）+ 一圈从外往里收的细环（收到中心 = 落地）
static func warn_ring(ground: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var p := ground + Vector3.UP * 0.06
	var m := mat(aw, "jade", 0.03)
	var mi := _mi(ring_mesh(), m)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 0.5, r)), p)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(mi):
			var k := 1.0 + 0.035 * sin(t * 30.0)
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * k, 0.5, r * k)), p)
			m.set_shader_parameter("pulse", 0.25 + 0.25 * sin(t * 30.0)), 0.0, dur, dur)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.4, dur, aw, 0.35)


## 一口钟从高处罩下来：fall_at 秒后开始落、fall 秒落地，落地后停 stay 秒，再碎掉（cage_break）。返回钟节点（进 CAGE_GROUP）
static func cage_drop(ground: Vector3, r: float, aw: bool, fall_at: float, fall: float, stay: float) -> Node3D:
	if not ok():
		return null
	var m := mat(aw, "jade", 0.06)
	var mi := _mi(cage_mesh(), m)
	mi.add_to_group(CAGE_GROUP)
	mi.set_meta("r", r)
	mi.set_meta("aw", aw)
	mi.set_meta("ground", ground)
	var hi := ground + Vector3.UP * (6.0 + r * 1.2)
	var sc := Vector3.ONE * r
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(sc * 0.05), hi)
	var tw := mi.create_tween()
	# 先在高处现形（弹出来，慢慢转）→ 砸下来
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(Basis(Vector3.UP, k * 0.6).scaled(sc * maxf(k, 0.05)), hi), 0.05, 1.0, maxf(fall_at, 0.12)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(Basis(Vector3.UP, 0.6).scaled(sc), hi.lerp(ground, k * k)), 0.0, 1.0, fall)
	tw.tween_interval(stay)
	tw.tween_callback(func() -> void:
		if is_instance_valid(mi):
			cage_break(mi))
	# 兜底：不管怎样 stay + 3 秒后一定没了
	_expire(mi, fall_at + fall + stay + 3.0)
	return mi


## 钟落地那一下：平躺空间波动 + 两圈贴地声环 + 扬尘 + 拱起一圈石块 + 钟响
static func cage_land_fx(ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(ground + Vector3.UP * 0.3, r * 1.55, g, 0.42, false, 0.06)
	ring(ground + Vector3.UP * 0.1, Vector3.UP, r * 0.95, r * 1.7, 0.4, aw, 0.5)
	ring(ground + Vector3.UP * 0.1, Vector3.UP, r * 0.8, r * 1.35, 0.32, aw, 0.4, 0.06)
	Vfx.dust(ground + Vector3.UP * 0.3, 16 if not Vfx.lite else 9, 6.0, 1.4)
	var p: Dictionary = pal(aw)
	HeroFx.block_ring(ground, r * 1.08, [p["lo"], p["hi"], Color(0.3, 0.3, 0.32)], 10 if not Vfx.lite else 6, 0.6, 1.0, 0.45)
	Vfx.shockwave(ground + Vector3.UP * 0.4, Vector3.UP, g, 1.4)
	sfx("toll", -2.0, 0.92)
	Sfx_play("slam", -6.0, 0.7)


static func Sfx_play(name: String, db: float, pitch: float) -> void:
	var s: GDScript = load("res://scripts/sfx.gd")
	if s != null:
		s.call("play", name, db, pitch)


## 离 ground 最近的那口钟（本机 / 远端都按位置找）
static func cage_near(ground: Vector3, within := 3.0) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(CAGE_GROUP):
		var c := n as Node3D
		if c == null or not is_instance_valid(c) or c.has_meta("broken"):
			continue
		var d := (c.get_meta("ground", c.global_position) as Vector3).distance_to(ground)
		if d < bd:
			bd = d
			best = c
	return best


## 钟响一下：钟身一缩一胀 + 一圈平躺声环往外荡 + 朝镜头的波动 + 钟声
static func cage_toll(ground: Vector3, r: float, aw: bool, last := false) -> void:
	if not ok():
		return
	var c := cage_near(ground)
	if c != null:
		var m := c.material_override as ShaderMaterial
		pulse(c, m, 0.8, 0.3)
		var b0 := c.global_basis
		var p0 := c.global_position
		var tw := c.create_tween()
		tw.tween_method(func(t: float) -> void:
			if is_instance_valid(c) and not c.has_meta("broken"):
				var k := 1.0 + 0.06 * sin(t * 40.0) * (1.0 - t)
				c.global_transform = Transform3D(b0.scaled(Vector3(k, 1.0 / k, k)), p0), 0.0, 1.0, 0.35)
	var g := glow(aw)
	ring(ground + Vector3.UP * 0.4, Vector3.UP, r * 0.5, r * 1.25, 0.4, aw, 0.45)
	ring(ground + Vector3.UP * (r * 0.75), Vector3.UP, r * 0.8, r * 1.1, 0.3, aw, 0.35, 0.05)
	Vfx.space_ring(ground + Vector3.UP * (r * 0.5), r * 0.9, g, 0.4, 0.04)
	sfx("toll", -4.0 if not last else -1.0, 1.0 if not last else 0.85)
	if last and c != null:
		cage_break(c)


## 钟碎：散成一圈往外推的声浪 + 平躺波动 + 碎块
static func cage_break(c: Node3D) -> void:
	if c == null or not is_instance_valid(c) or c.has_meta("broken"):
		return
	c.set_meta("broken", true)
	var r := float(c.get_meta("r", 4.0))
	var aw := bool(c.get_meta("aw", false))
	var ground: Vector3 = c.get_meta("ground", c.global_position)
	var m := c.material_override as ShaderMaterial
	var b0 := c.global_basis
	var p0 := c.global_position
	var tw := c.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(c):
			c.global_transform = Transform3D(b0.scaled(Vector3.ONE * (1.0 + 0.25 * t)), p0)
			set_fade(m, 1.0 - t), 0.0, 1.0, 0.3)
	tw.tween_callback(c.queue_free)
	if ok():
		ring(ground + Vector3.UP * 0.5, Vector3.UP, r, r * 1.9, 0.45, aw, 0.6)
		QiFx.wave(ground + Vector3.UP * 0.3, r * 1.7, glow(aw), 0.4, false, 0.05)
		var p: Dictionary = pal(aw)
		Vfx.debris(ground + Vector3.UP * r * 0.6, Vector3.UP, [p["lo"], p["hi"], p["accent"]], 10 if not Vfx.lite else 5, 7.0, 1.2)


# ---------------------------------------------------------------- Z 勾魂索

## 一条勾魂索从 from 沿 dir 射到 length（travel 秒），头上一盏小魂铃；返回节点（kit 再 chain_retract）
static func chain(from: Vector3, dir: Vector3, length: float, travel: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var m := mat(aw, "jade", 0.02)
	var mi := _mi(chain_mesh(length), m)
	var b := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, 0.02)), from)
	var head := MeshInstance3D.new()
	head.mesh = bell_mesh()
	head.material_override = m
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(head)
	mi.set_meta("head", head)
	mi.set_meta("len", length)
	mi.set_meta("b", b)
	_head_at(mi, 0.02)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, k)), mi.global_position)
			_head_at(mi, k), 0.02, 1.0, maxf(travel, 0.05))
	pulse(mi, m, 0.6, 0.25)
	ring(from + d * 0.4, d, 0.3, 0.9, 0.2, aw, 1.0)
	_expire(mi, travel + 2.5)
	return mi


## 索头的小魂铃：放在索尽头，铃口朝前（scale.z 被拉长的父节点下，反着缩回来）
static func _head_at(mi: Node3D, k: float) -> void:
	var head: Variant = mi.get_meta("head") if mi.has_meta("head") else null
	if not (head is Node3D) or not is_instance_valid(head):
		return
	var length := float(mi.get_meta("len", 1.0))
	# 父节点沿本地 z 缩成 k：铃本身要保持原大 → 先在父空间把 z 反着放大 1/k；铃网格往 -Y 伸，转 90° 让铃口朝索的前方（-Z）
	(head as Node3D).transform = Transform3D(Basis.from_scale(Vector3(1, 1, 1.0 / maxf(k, 0.02))) * Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 1.6),
			Vector3(0, 0, -length))


## 收索：dur 秒缩回 from（勾中时人跟着被拽回来）
static func chain_retract(c: Node3D, dur: float) -> void:
	if c == null or not is_instance_valid(c):
		return
	var b: Basis = c.get_meta("b", c.global_basis)
	var m := c.material_override as ShaderMaterial
	var p := c.global_position
	var tw := c.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(c):
			c.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, maxf(k, 0.02))), p)
			_head_at(c, maxf(k, 0.02)), 1.0, 0.02, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.12)
	tw.tween_callback(c.queue_free)


## 索的预告（12-02 晚）：按下 Z 那一刻沿锁定的方向「嗖」地铺出一道细魂索（0.07 秒铺满），亮到甩出那一下就散；
## 前方 3 米再立一圈正对索的方向、往里收的环（1.4 → 0.5 米；近了会被「贴镜头的立环不画」吃掉）—— 被瞄的人迎面看是一个正圆在收（线迎面看只是个点）。
## 对面看得见往哪勾、方向已经锁死，横闪就能让开。线细（主索的 0.45 倍）、低亮，不抢主索的戏
static func aim_line(from: Vector3, dir: Vector3, length: float, dur: float, aw: bool) -> void:
	if not ok() or length < 0.5:
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var m := mat(aw, "jade", 0.008)
	var mi := _mi(chain_mesh(length, 0.45), m)
	var b := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, 0.02)), from)
	var p0 := from
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, k)), p0), 0.02, 1.0, 0.07).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(dur - 0.13, 0.02))
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.06)
	tw.tween_callback(mi.queue_free)
	pulse(mi, m, 0.35, maxf(dur, 0.1))
	ring(from + d * minf(3.0, length * 0.5), d, 1.4, 0.5, maxf(dur, 0.1), aw, 0.9)


# ---------------------------------------------------------------- R 摄魂

## 魂线：from（被扯魂的人）连到 to（铃），一闪即收
static func soul_line(from: Vector3, to: Vector3, dur: float, aw: bool) -> void:
	if not ok():
		return
	var d := to - from
	var L := d.length()
	if L < 0.3:
		return
	var m := mat(aw, "jade", 0.012)
	var mi := _mi(chain_mesh(L, 0.85), m)
	var dn := d / L
	mi.global_transform = Transform3D(Basis.looking_at(dn, Vector3.UP if absf(dn.y) < 0.95 else Vector3.RIGHT), from)
	pulse(mi, m, 0.7, dur)
	var tw := mi.create_tween()
	tw.tween_interval(dur * 0.6)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.4)
	tw.tween_callback(mi.queue_free)


## 魂火从 from 沿一道弧飞到 to（dur 秒），到了一圈小声环
static func soul_fly(from: Vector3, to: Vector3, dur: float, aw: bool, n := 2) -> void:
	if not ok():
		return
	for k in n:
		var m := mat(aw, "jade", 0.012)
		var mi := _mi(wisp_mesh(), m)
		var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * randf_range(0.6, 1.6)
		var mid := from.lerp(to, 0.5) + Vector3.UP * (1.2 + 0.5 * float(k)) + side
		var sc := 2.6 - 0.5 * float(k)
		mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), from)
		var tw := mi.create_tween()
		tw.tween_interval(0.06 * float(k))
		tw.tween_method(func(t: float) -> void:
			if is_instance_valid(mi):
				var a := from.lerp(mid, t)
				var b := mid.lerp(to, t)
				var p := a.lerp(b, t)
				var v := (b - a)
				var up := v.normalized() if v.length_squared() > 1e-4 else Vector3.UP
				mi.global_transform = Transform3D(_basis_y(-up).scaled(Vector3.ONE * sc * (1.0 - 0.4 * t)), p), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	_later(dur, func() -> void: ring(to, Vector3.UP, 0.3, 1.0, 0.2, aw, 0.8))


## 摄魂命中：人身上一圈朝我立着的声环 + 立着的空间波动（离魂的更大）
static func rend_hit(pos: Vector3, toward: Vector3, aw: bool, full: bool) -> void:
	if not ok():
		return
	var d := toward - pos
	var dn := d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	ring(pos, dn, 0.5, 2.4 if full else 1.7, 0.32, aw, 1.2)
	ring(pos, dn, 0.4, 1.6 if full else 1.2, 0.26, aw, 0.9, 0.07)
	CgFx.ring_warp(pos, dn, 2.6 if full else 1.8, glow(aw), 0.4, 0.06)


## 魂被扯出体外的那一下：目标身上一个魂影（被扯出半个身位）+ 朝镜头的波动
static func soul_rip(src: Node3D, toward: Vector3, aw: bool) -> void:
	if not ok() or src == null or not is_instance_valid(src) or not src.is_inside_tree():
		return
	var vis: Variant = src.get("visual")
	var body: Node3D = vis as Node3D if vis is Node3D and is_instance_valid(vis) else src
	var g := glow(aw)
	var gh := Vfx._ghost_node(body, Color(g.r, g.g, g.b), 0.62, body.global_position)
	if gh != null:
		gh.add_to_group(GROUP)
		var d := toward - body.global_position
		d.y = 0.0
		var off := d.normalized() * 1.1 if d.length_squared() > 1e-4 else Vector3.ZERO
		var tw := gh.create_tween()
		tw.set_parallel(true)
		tw.tween_property(gh, "global_position", body.global_position + off + Vector3.UP * 0.25, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(gh.get_meta("mat"), "albedo_color:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(gh.queue_free)


# ---------------------------------------------------------------- 魂印

## 目标头顶的魂印：n 只小青玉铃绕一圈慢转（离魂 = 3 只 + 一团魂火、转快）；n = 0 摘掉。6.2 秒没刷新自己散（远端也一样）
static func mark_set(target: Node3D, n: int, aw: bool, life := 6.2) -> void:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return
	var old := target.get_node_or_null(MARK_NAME) as Node3D
	if n <= 0:
		if old != null:
			old.queue_free()
		return
	if old != null and int(old.get_meta("n", 0)) == n and bool(old.get_meta("aw", false)) == aw:
		_mark_life(old, life)
		return
	if old != null:
		old.name = MARK_NAME + "_old"
		old.queue_free()
	if not ok():
		return
	var h := Node3D.new()
	h.name = MARK_NAME
	h.set_meta("n", n)
	h.set_meta("aw", aw)
	h.add_to_group(GROUP)
	target.add_child(h)
	# 高度：瞄准点往上 1.25 米（木桩 / 野怪 / 真人都按各自的瞄准点）
	var aim := target.global_position + Vector3.UP * 1.2
	if target.has_method("aim_point"):
		aim = target.call("aim_point")
	elif target.has_method("center"):
		aim = target.call("center")
	h.global_position = aim + Vector3.UP * 1.4
	var m := mat(aw, "jade", 0.012)
	var full := n >= 3
	for i in n:
		var bi := MeshInstance3D.new()
		bi.mesh = bell_mesh()
		bi.material_override = m
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * float(i) / float(maxi(n, 1))
		bi.position = Vector3(cos(a), 0.0, sin(a)) * (0.0 if n == 1 else 0.5) + Vector3.UP * 0.45
		bi.scale = Vector3.ONE * 0.85
		h.add_child(bi)
	if full:
		var w := MeshInstance3D.new()
		w.mesh = wisp_mesh()
		w.material_override = m
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.position = Vector3.UP * 0.42
		w.scale = Vector3.ONE * 1.3
		h.add_child(w)
	pulse(h, m, 0.7, 0.3)
	h.scale = Vector3.ONE * 0.2
	var tp := h.create_tween()
	tp.tween_property(h, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var spin := h.create_tween().set_loops()
	spin.tween_property(h, "rotation:y", TAU, 1.1 if full else 2.6).from(0.0)
	_mark_life(h, life)


static func _mark_life(h: Node3D, life: float) -> void:
	if h.has_meta("life_tw"):
		var old: Variant = h.get_meta("life_tw")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	var tw := h.create_tween()
	tw.tween_interval(life)
	tw.tween_property(h, "scale", Vector3.ONE * 0.05, 0.2)
	tw.tween_callback(h.queue_free)
	h.set_meta("life_tw", tw)


static func mark_count(target: Node3D) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var h := target.get_node_or_null(MARK_NAME)
	return int(h.get_meta("n", 0)) if h != null and not h.is_queued_for_deletion() else 0


# ---------------------------------------------------------------- 觉醒 / 终结

## 魂铃九响：身边一圈平躺声浪 + 收放的波动
static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.6, g, 0.25, true, 0.05)
	ring(pos, Vector3.UP, 0.8, r, 0.45, aw, 0.8, 0.12)
	ring(pos + Vector3.UP * 0.6, Vector3.UP, 0.6, r * 0.8, 0.38, aw, 0.6, 0.2)
	_later(0.14, func() -> void:
		QiFx.wave(pos, r * 1.2, g, 0.4, false, 0.05)
		Vfx.space_ring(pos + Vector3.UP * 1.0, r * 0.5, g, 0.45, 0.05))
	sfx("toll", -3.0, 1.15)


## 终结：巨铃在落点上空现形、长大（rise 秒），返回巨铃节点（fin_slam 砸下）
static func fin_rise(ground: Vector3, rise: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var m := mat(aw, "jade", 0.09)
	var mi := _mi(bell_mesh(), m)
	mi.add_to_group(CAGE_GROUP)
	mi.set_meta("ground", ground)
	mi.set_meta("broken", true)      # 不当成 Q 的钟（cage_near 跳过）
	# 手铃网格的铃口在本地 -0.636 处（× 缩放）：长到 FIN_S 倍时铃口离地 FIN_HANG 米，整口铃（约 7 米高）都在默认机位里
	var hang := ground + Vector3.UP * (0.636 * FIN_S + FIN_HANG)
	var top := hang + Vector3.UP * 6.0
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.5), top)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			var s := lerpf(0.5, FIN_S, k)
			mi.global_transform = Transform3D(Basis(Vector3.UP, k * 0.8).scaled(Vector3.ONE * s), top.lerp(hang, k) + Vector3.UP * sin(k * PI) * 1.0), 0.0, 1.0, rise).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var g := glow(aw)
	QiFx.wave(ground + Vector3.UP * 0.5, 12.0, g, rise, true, 0.06)
	warn_ring(ground, 6.5, rise + 0.12, aw)
	sfx("ring", -2.0, 0.6)
	_expire(mi, rise + 3.0)
	return mi


## 终结：巨铃砸下（drop 秒），落地 = 最大的一下（不闪全屏）
static func fin_slam(bell: Node3D, ground: Vector3, r: float, drop: float, aw: bool) -> void:
	if bell != null and is_instance_valid(bell):
		var b0 := bell.global_basis
		var p0 := bell.global_position
		var m := bell.material_override as ShaderMaterial
		var tw := bell.create_tween()
		# 铃口贴地：手铃网格的铃口在本地 -0.64 × 1.2 米处
		var land := ground + Vector3.UP * (0.62 * b0.get_scale().y)
		tw.tween_method(func(k: float) -> void:
			if is_instance_valid(bell):
				bell.global_transform = Transform3D(b0, p0.lerp(land, k * k)), 0.0, 1.0, drop)
		tw.tween_interval(0.5)
		tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.35)
		tw.tween_callback(bell.queue_free)
	_later(drop, func() -> void: fin_land_fx(ground, r, aw))


static func fin_land_fx(ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw)
	QiFx.wave(ground + Vector3.UP * 0.4, r * 2.3, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.4, r * 1.45, g, 0.4, false, 0.06, 0.08)
	CgFx.ring_warp(ground + Vector3.UP * 0.3, Vector3.UP, r * 1.6, g, 0.55, 0.08)
	for k in 3:
		ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.6 + 0.2 * float(k)), r * (1.6 + 0.6 * float(k)), 0.5 + 0.1 * float(k), aw, 0.7, 0.1 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.5, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.5)
	Vfx.dust(ground + Vector3.UP * 0.4, 24 if not Vfx.lite else 12, 9.0, 2.0)
	HeroFx.block_ring(ground, r * 0.95, [p["lo"], p["hi"], Color(0.3, 0.3, 0.32)], 14 if not Vfx.lite else 8, 0.9, 1.6, 0.5)
	_later(0.1, func() -> void:
		HeroFx.block_ring(ground, r * 1.4, [p["lo"], Color(0.35, 0.35, 0.37)], 12 if not Vfx.lite else 6, 0.7, 1.2, 0.45))
	tear(ground + Vector3.UP * 1.5, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	Vfx.shockwave(ground + Vector3.UP * 0.6, Vector3.UP, g, 2.2)
	sfx("gong", 0.0, 1.0)
	Sfx_play("quake", -3.0, 0.8)


# ---------------------------------------------------------------- 预热

## 新材质组合各摆一份：铃（玉 / 符）、声环、钟笼、魂火、索；气浪弧 / 空间波动着色器（CgFx 的 warm 也会摆，这里兜底）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for pair: Array in [[bell_mesh(), "jade"], [paper_mesh(), "paper"], [ring_mesh(), "jade"], [cage_mesh(), "jade"], [wisp_mesh(), "jade"], [chain_mesh(1.0), "jade"]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = mat(false, str(pair[1]))
		mi.scale = Vector3.ONE * 0.3
		out.append(mi)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
