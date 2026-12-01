extends Node3D
## 金刚佛掌 R「法天象地 · 金刚法相」（第二版，2026-11-30 晚）：不再用主角的放大副本，改用如来神掌同一个「红火金刚」模型（rulai.glb）——
## 青铜色、近乎实心、轮廓一道墨边、身上一行行往上流的金色经文，约 10.5 米高，站在人左侧偏前（第一轮截图：站在人身后时离镜头只有四五米、
## 那么宽的一尊把半个屏幕糊成一片琥珀色，墙边镜头还被顶近 —— 跟随镜头就在人身后，身后放不下一尊十米的法相）。
##   升起：身后地面一圈 30 米的金色曼荼罗慢慢铺开，法相从阵心的地里升起（0.9 秒），地面一圈圈震裂、尘浪往外推、空间波动；
##         身上的念珠飞上去、放大成法相脖子上的一串项链
##   出掌（strike）：抡臂往下拍（130040 那段动画压缩到 0.35 秒）；画面上的掌由 kit 放（sky_palm / m1_palm，从法相的手拍到目标）
##   收（dismiss）：镇地那一掌之后（或时间到）从脚往头烧成金光往上散
## 本机（kit_fozhang）和联机木偶（fozhang_look.set_form）共用：src = 跟着谁（主角 / 对面木偶的 VoxelHero）。只画、不判伤害。
## 第三版（2026-12-01）：R 改成「金刚法相 · 神识压制」—— 同一尊模型放大到 16 米、立在人身后偏左、半透一点（读得出是虚影），
## 跟着人走、压制结束化成金光散掉（phantom = true；make 的第四个参数）。出掌那套（strike / sky_palm / m1_palm）不再有人调，留着备用。
## 故意不写 class_name：用 preload 引用。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const MODEL := preload("res://assets/inherit/fozhang/rulai.glb")
const SH_BODY := preload("res://shaders/rulai_faxiang.gdshader")
const NOISE := preload("res://assets/inherit/dslv_noise_cpu.png")

const GROUP := "fz2_faxiang"
const HEIGHT := 10.5
const MODEL_H := 2.07
const AHEAD := 2.0              # 站在人前面多远（人在画面中间偏右，法相在左边整尊进画）
const SIDE := 6.2               # 往人左边挪多少（模型很宽：5 倍放大后肩宽六米，挪少了会压到人和目标）
const RISE_T := 0.9
const MANDALA_R := 15.0         # 曼荼罗半径（30 米范围）
# 第三版虚影（神识压制）：16 米、人身后偏左（跟随镜头在人身后五六米：正后方放不下，往左挪出镜头）、最实 0.72
const PH_HEIGHT := 16.0
const PH_AHEAD := -1.0
const PH_SIDE := 13.0
const PH_A := 0.6
const PH_MANDALA := 14.0        # = 压制半径
const IDLE := "100100"
const STRIKE := "130040"
const HAND_BONE := "Bone002"
const NECK_N := 12

var src: Node3D = null
var aw := false
var local := true
var phantom := false
var height := HEIGHT
var ahead := AHEAD
var side := SIDE
var max_a := 0.93
var mandala_r := MANDALA_R

var _body: Node3D = null
var _ap: AnimationPlayer = null
var _sk: Skeleton3D = null
var _hand := -1
var _neck := -1
var _mats: Array = []
var _t := 0.0
var _rise := 0.0
var _a := 0.0
var _pos := Vector3.ZERO
var _f := Vector3.FORWARD
var _strike := -1.0             # 出掌开始后过了多久（-1 = 没在出掌）
var _strike_dur := 0.42
var _dying := false
var _die_t := 0.0
var _die_dur := 0.8
var _mandala: MeshInstance3D = null
var _mmat: ShaderMaterial = null
var _neckl: MultiMeshInstance3D = null
var _neck_mat: ShaderMaterial = null
var _idle_len := 1.0
var _g0 := Vector3.ZERO
var _flash := 0.0


static func make(hero: Node3D, aw_on: bool, is_local := true, as_phantom := false) -> Node3D:
	if hero == null or not is_instance_valid(hero) or not HeroFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/fozhang/fz_faxiang.gd") as GDScript).new()
	me.name = "FzFaxiang"
	me.set("src", hero)
	me.set("aw", aw_on)
	me.set("local", is_local)
	if as_phantom:
		me.set("phantom", true)
		me.set("height", PH_HEIGHT)
		me.set("ahead", PH_AHEAD)
		me.set("side", PH_SIDE)
		me.set("max_a", PH_A)
		me.set("mandala_r", PH_MANDALA)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	add_to_group(GROUP)
	_f = _src_fwd()
	_pos = _want_pos()
	var sp := src.global_position if src != null and is_instance_valid(src) else _pos
	_g0 = Vector3(sp.x, FzFx.floor_at(sp), sp.z)      # 曼荼罗以人为心铺开，法相从阵里（人左前方）升起
	global_position = Vector3(_pos.x, _g0.y, _pos.z)
	_body = MODEL.instantiate() as Node3D
	add_child(_body)
	_mats = _apply_mats(_body, aw)
	var aps := _body.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
		_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if _ap.has_animation(IDLE):
			_idle_len = maxf(_ap.get_animation(IDLE).length, 0.1)
			_ap.play(IDLE)
	var sks := _body.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		_sk = sks[0] as Skeleton3D
		_hand = _sk.find_bone(HAND_BONE)
		_neck = _sk.find_bone("Neck")
	_build_mandala()
	_build_necklace()
	_rise_fx()
	_place(0.0)


## 法相的材质：如来神掌那个着色器，配青铜 / 赤金，加墨边和经文
static func _apply_mats(root: Node, aw_on: bool) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var src_m := mi.mesh.surface_get_material(s)
			var m := ShaderMaterial.new()
			m.shader = SH_BODY
			if src_m is BaseMaterial3D and (src_m as BaseMaterial3D).albedo_texture != null:
				m.set_shader_parameter("tex", (src_m as BaseMaterial3D).albedo_texture)
			m.set_shader_parameter("noise", NOISE)
			m.set_shader_parameter("alpha", 0.0)
			m.set_shader_parameter("ink", 1.0)
			m.set_shader_parameter("sutra", 0.2)
			m.set_shader_parameter("rim_k", 0.3)
			m.set_shader_parameter("shade_k", 0.75)
			m.set_shader_parameter("dissolve", 0.0)
			set_mat_aw(m, aw_on)
			mi.set_surface_override_material(s, m)
			out.append(m)
	return out


static func set_mat_aw(m: ShaderMaterial, aw_on: bool) -> void:
	if aw_on:
		m.set_shader_parameter("lit", Color(0.95, 0.5, 0.18))
		m.set_shader_parameter("dark", Color(0.34, 0.04, 0.015))
		m.set_shader_parameter("rim_col", Color(1.0, 0.82, 0.45))
		m.set_shader_parameter("ink_col", Color(0.14, 0.01, 0.0))
	else:
		m.set_shader_parameter("lit", Color(0.72, 0.47, 0.23))
		m.set_shader_parameter("dark", Color(0.12, 0.06, 0.025))
		m.set_shader_parameter("rim_col", Color(1.0, 0.8, 0.4))
		m.set_shader_parameter("ink_col", Color(0.05, 0.02, 0.005))


func set_aw(on: bool) -> void:
	aw = on
	for m: ShaderMaterial in _mats:
		set_mat_aw(m, on)
	FzFx.apply_pal(_neck_mat, on, "bead")
	if _mmat != null:
		var p := FzFx.pal(on)
		_mmat.set_shader_parameter("col", p["fx"])
		_mmat.set_shader_parameter("hot", p["hot"])
	_flash = 1.0


func _build_mandala() -> void:
	_mmat = FzFx.fx_mat(1, aw, 0.0)
	_mmat.set_shader_parameter("reveal", 0.0)
	_mmat.set_shader_parameter("fill", 0.1)
	_mmat.render_priority = -3
	_mandala = FzFx.ground_decal(_g0, mandala_r, _mmat, 0.07)


func _build_necklace() -> void:
	_neck_mat = FzFx.half_mat(aw, "bead", 0.03)
	_neckl = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FzFx.bead_mesh()
	mm.instance_count = NECK_N
	_neckl.multimesh = mm
	_neckl.material_override = _neck_mat
	_neckl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_neckl.extra_cull_margin = 8.0
	add_child(_neckl)
	_neckl.top_level = true
	_neckl.global_transform = Transform3D.IDENTITY


## 升起那一下：地面一圈圈震裂、尘浪往外推、空间波动（曼荼罗本身在 _process 里慢慢铺开）
func _rise_fx() -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var g := _g0
	QiFx.wave(g + Vector3.UP * 0.2, mandala_r, p["fx"], 1.0, false, 0.07)
	CgFx.ring_warp(g + Vector3.UP * 0.6, Vector3.UP, 9.0, p["fx"], 0.6, 0.06)
	FzFx.later(0.25, CgFx.ring_warp.bind(g + Vector3.UP * 3.0, Vector3.UP, 6.0, p["fx"], 0.5, 0.05))
	if not Vfx.quake(g, 4.0):
		Vfx.ground_break(g, 1.6, 1.6)
	HeroFx.block_ring(g, 4.0, FzFx.ROCK, 12, 0.8, 1.8, 0.5)
	FzFx.later(0.18, HeroFx.block_ring.bind(g, 8.0, FzFx.ROCK, 16, 0.7, 1.4, 0.4))
	for i in (6 if Vfx.lite else 10):
		var a := TAU * float(i) / (6.0 if Vfx.lite else 10.0)
		var o := Vector3(cos(a), 0.0, sin(a))
		FzFx.later(0.05 * float(i % 3), FzFx.dust_wave.bind(g + o * 3.0, o, 5, 8.0, 1.5))
	CgFx.needles(g + Vector3.UP * 0.5, Vector3.UP, 2, p["fx"], aw, 9.0, 0.5, 0.12, 28)
	Sfx.play("quake", -3.0, 0.6)
	Sfx.play("awaken", -5.0, 0.6)


func _src_fwd() -> Vector3:
	if src != null and is_instance_valid(src):
		return FzFx.facing_of(src)
	return _f


func _want_pos() -> Vector3:
	if src == null or not is_instance_valid(src):
		return _pos
	var f := _f
	var left := Vector3.UP.cross(f).normalized()
	return src.global_position + f * ahead + left * side


func _place(dt: float) -> void:
	var want := _want_pos()
	var k := 1.0 - exp(-dt * 5.0) if dt > 0.0 else 1.0
	_pos = _pos.lerp(want, k)
	var gy := FzFx.floor_at(_pos)
	var e := 1.0 - (1.0 - _rise) * (1.0 - _rise)
	var root := Vector3(_pos.x, gy - height * 0.9 * (1.0 - e), _pos.z)
	global_position = root
	var s := height / MODEL_H
	_body.transform = Transform3D(Basis.looking_at(_f, Vector3.UP).scaled(Vector3.ONE * s), Vector3.ZERO)


func _process(dt: float) -> void:
	_t += dt
	var sf := _src_fwd()
	_f = _f.slerp(sf, 1.0 - exp(-dt * 4.0)).normalized() if _f.dot(sf) > -0.95 else sf
	_rise = minf(_rise + dt / RISE_T, 1.0)
	if _dying:
		_die_t += dt
	var want_a := 0.0 if (src == null or not is_instance_valid(src)) else max_a
	_a = move_toward(_a, want_a, dt / 0.4)
	_flash = maxf(_flash - dt * 2.5, 0.0)
	_place(dt)
	_anim(dt)
	var dis := clampf(_die_t / _die_dur, 0.0, 1.0) if _dying else 0.0
	var y0 := global_position.y - 0.5
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("alpha", _a)
		m.set_shader_parameter("dissolve", dis)
		m.set_shader_parameter("y0", y0)
		m.set_shader_parameter("y1", y0 + height + 1.0)
		m.set_shader_parameter("flash", _flash)
	# 曼荼罗：1.2 秒从阵心铺开，之后慢慢转、淡到一层底
	if _mmat != null:
		var rv := clampf(_t / 1.2, 0.0, 1.0)
		var ma := (0.55 if _t < 2.0 else lerpf(0.55, 0.18, clampf((_t - 2.0) / 1.5, 0.0, 1.0))) * (1.0 - dis)
		_mmat.set_shader_parameter("reveal", 1.0 - (1.0 - rv) * (1.0 - rv))
		_mmat.set_shader_parameter("alpha", ma)
		_mmat.set_shader_parameter("spin", _t * 0.12)
	_tick_necklace(dis)
	if _dying and _die_t >= _die_dur + 0.1:
		queue_free()
	elif not _dying and (src == null or not is_instance_valid(src)) and _a <= 0.0:
		queue_free()


func _anim(dt: float) -> void:
	if _ap == null:
		return
	if _strike >= 0.0:
		_strike += dt
		var u := _strike / _strike_dur
		var at := 0.0
		if u < 0.3:
			at = lerpf(0.0, 0.29, u / 0.3)
		elif u < 0.45:
			at = lerpf(0.29, 0.4, (u - 0.3) / 0.15)
		elif u < 1.0:
			at = lerpf(0.4, 1.0, (u - 0.45) / 0.55)
		else:
			_strike = -1.0
			_ap.play(IDLE)
		if _strike >= 0.0:
			_ap.seek(at, true)
			return
	_ap.seek(fmod(_t * 0.8, _idle_len), true)


## 项链：脖子那一圈 12 颗放大的念珠（前面往下垂一点）
func _tick_necklace(dis: float) -> void:
	if _neckl == null:
		return
	var mm := _neckl.multimesh
	var c := neck_pos()
	var r := 1.35
	var bs := 0.46 * clampf(_rise * 1.4 - 0.2, 0.0, 1.0) * (1.0 - dis)
	var f := _f
	for i in NECK_N:
		var a := TAU * float(i) / float(NECK_N) + _t * 0.3
		var o := Vector3(cos(a), 0.0, sin(a))
		var front := maxf(o.dot(f), 0.0)
		var p := c + o * r * (1.0 + 0.15 * front) - Vector3.UP * (0.25 + 0.9 * front * front)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * maxf(bs * (1.3 if i % 3 == 0 else 1.0), 0.001)), p))


func neck_pos() -> Vector3:
	if _sk != null and _neck >= 0:
		return (_sk.global_transform * _sk.get_bone_global_pose(_neck)).origin
	return global_position + Vector3.UP * height * 0.72


## 出掌的那只手在哪（拍下来的巨掌从这儿起）
func hand_pos() -> Vector3:
	if _sk != null and _hand >= 0:
		return (_sk.global_transform * _sk.get_bone_global_pose(_hand)).origin
	return global_position + Vector3.UP * height * 0.8 + _f * 2.0


## 抡臂往下拍：dur 秒一整下（抬手 30% → 拍下 15% → 收）。返回几秒后拍到底
func strike(dur := 0.42) -> float:
	_strike = 0.0
	_strike_dur = maxf(dur, 0.2)
	_flash = maxf(_flash, 0.6)
	if _ap != null and _ap.has_animation(STRIKE):
		_ap.play(STRIKE)
	return _strike_dur * 0.45


func flash(v := 0.8) -> void:
	_flash = maxf(_flash, v)


## 散：从脚往头烧成金光往上飘（fade 秒）
func dismiss(fade := 0.8) -> void:
	if _dying:
		return
	_dying = true
	_die_t = 0.0
	_die_dur = maxf(fade, 0.2)
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var c := global_position + Vector3.UP * height * 0.5
	CgFx.needles(c, Vector3.UP, 1, p["fx"], aw, height * 0.5, 0.7, 0.12, 30)
	for i in (5 if Vfx.lite else 10):
		var o := Vector3(randf_range(-2.5, 2.5), randf_range(-height * 0.4, height * 0.45), randf_range(-2.5, 2.5))
		FzFx.later(0.06 * float(i), Vfx.glint.bind(c + o, p["hot"] if i % 2 == 0 else p["fx"], 2.2))
	CgFx.ring_warp(c, _f, height * 0.45, p["fx"], 0.6, 0.05)


func alive() -> bool:
	return not _dying


## 联机：离 pos 最近的那尊（对面木偶的）
static func near_of(tree: SceneTree, pos: Vector3, max_d := 30.0) -> Node3D:
	var best: Node3D = null
	var bd := max_d
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("_dying")):
			continue
		var dd := (n as Node3D).global_position.distance_to(pos)
		if dd < bd:
			bd = dd
			best = n as Node3D
	return best


# ---------- 法相拍下来的巨掌（本机 / 联机共用的画面）----------

## M1：一只 3 米的巨掌从 from（法相的手）0.08 秒拍到 at，掌心卍印按下去、地上一个小坑的画面、一圈空间波动
static func m1_palm(at: Vector3, from: Vector3, aw: bool, big := false) -> void:
	if not FzFx.ok():
		return
	var h := 3.4 if big else 2.8
	var fly := at - from
	var fd := fly.normalized() if fly.length_squared() > 0.01 else Vector3.DOWN
	var palm := FzFx.palm_node(h, aw)
	var bs := FzFx.push_basis(fd)
	FzFx.palm_place(palm, from, bs, h * 0.7)
	FzFx.palm_pulse(palm, 1.2)
	var tw := palm.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(palm):
			FzFx.palm_place(palm, from.lerp(at - fd * 0.8, v), bs, h * lerpf(0.7, 1.0, v)), 0.0, 1.0, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: _m1_land(at, fd, h, aw, big))
	tw.tween_method(func(v: float) -> void: FzFx.palm_fade(palm, v, 1.0 - v), 1.0, 0.0, 0.16)
	tw.tween_callback(palm.queue_free)


static func _m1_land(at: Vector3, fd: Vector3, h: float, aw: bool, big: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	Vfx.space_ring(at, h * 0.6, p["fx"], 0.35, 0.06 if big else 0.045)
	Vfx.shockwave(at, fd, p["hot"], 1.2 if not big else 1.7)
	CgFx.needles(at, -fd, 0, p["fx"], aw, h * 0.7, 0.32, 0.09, 12)
	var gy := FzFx.floor_at(at)
	if at.y - gy < 3.5:
		var g := Vector3(at.x, gy, at.z)
		FzFx.ground_print(g, fd, h * 0.55, aw, 0.5)
		FzFx.crater_fx(g, 1.4 if not big else 2.0, aw, big)


## 天降掌 / 镇地：一只 h 米的巨掌从 from 斜着拍到 at（fall 秒），落地：地上一枚大掌印 + 坑的画面 + 平躺的大波动 + 石环 + 尘浪；big 再裂空间
static func sky_palm(at: Vector3, from: Vector3, r: float, aw: bool, fall: float, big := false) -> void:
	if not FzFx.ok():
		return
	var h := clampf(r * 1.7, 5.0, 9.0)
	var f := Vector3(at.x - from.x, 0.0, at.z - from.z)
	f = f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD
	var palm := FzFx.palm_node(h, aw)
	var b0 := FzFx.push_basis((at - from).normalized() if (at - from).length_squared() > 0.01 else Vector3.DOWN)
	var b1 := FzFx.down_basis(f)
	var q0 := b0.get_rotation_quaternion()
	var q1 := b1.get_rotation_quaternion()
	var land := at + Vector3.UP * 0.4
	FzFx.palm_place(palm, from, b0, h * 0.6)
	FzFx.palm_pulse(palm, 1.0)
	var tw := palm.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(palm):
			var u := v * v
			FzFx.palm_place(palm, from.lerp(land, u), Basis(q0.slerp(q1, minf(u * 1.4, 1.0))), h * lerpf(0.6, 1.0, u)), 0.0, 1.0, fall)
	tw.tween_callback(func() -> void: _sky_land(at, f, r, h, aw, big))
	tw.tween_interval(0.12)
	tw.tween_method(func(v: float) -> void: FzFx.palm_fade(palm, v, 1.0 - v), 1.0, 0.0, 0.22)
	tw.tween_callback(palm.queue_free)
	# 落下的一路：两圈立着的波动跟着掌
	FzFx.later(fall * 0.4, CgFx.ring_warp.bind(from.lerp(land, 0.3), (land - from).normalized(), h * 0.4, FzFx.pal(aw)["fx"], 0.35, 0.06))


static func _sky_land(at: Vector3, f: Vector3, r: float, h: float, aw: bool, big: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var gy := FzFx.floor_at(at)
	var g := Vector3(at.x, gy, at.z)
	if at.y - gy < 6.0:
		FzFx.ground_print(g, f, h * 0.7, aw, 1.2)
		FzFx.crater_fx(g, r * 0.65, aw, true)
		QiFx.wave(g + Vector3.UP * 0.3, r * 2.2, p["fx"], 0.6, false, 0.08 if big else 0.06)
		HeroFx.block_ring(g, r * 1.2, FzFx.ROCK, 12 if big else 8, 0.8, 1.6, 0.4)
	CgFx.ring_warp(at + Vector3.UP * 1.0, Vector3.UP, r * 1.6, p["fx"], 0.5, 0.08)
	Vfx.shockwave(at + Vector3.UP * 0.6, Vector3.UP, p["hot"], 2.0 if big else 1.6)
	CgFx.needles(at + Vector3.UP * 0.4, Vector3.UP, 2, p["fx"], aw, r * 1.5, 0.45, 0.12, 24)
	Vfx.flash_light(at + Vector3.UP * 2.0, p["fx"], 2.6, r * 3.0, 0.3)
	if big and not Vfx.lite:
		Vfx.space_crack(at + Vector3.UP * 1.6, p["fx"], 3.0, 5, 0.55, 0.4)


## 预热：法相材质（带骨骼的网格 + 墨边 / 经文那一支）
static func warm_nodes() -> Array:
	var out: Array = []
	var body := MODEL.instantiate() as Node3D
	for m: ShaderMaterial in _apply_mats(body, false):
		m.set_shader_parameter("alpha", 0.4)
		m.set_shader_parameter("dissolve", 0.3)
		m.set_shader_parameter("y1", 1.0)
	body.scale = Vector3.ONE * 0.2
	out.append(body)
	return out
