extends Node3D
## 雷神宙斯 · 终结「神王裁决」的空间裂缝（2026-12-09）。
## 用户原话：「雷神之矛丢下去的时候，要有持续的空间裂缝划开效果（参考图二），然后落地的地方，会展开一个空间裂缝，
##   持续将周围的方块，对象，吸附到里面，有一种黑洞吸引力的效果，过一段时间后关闭」；落点裂口照他给的录屏（一横一竖细线 → 交点炸开成四角星）。
## 两种：
##   LzRift.hole(parent, ground, opts)    落点的四角星裂口：十字细线长出来（CROSS 秒）→ 炸开成四角星（过冲）→ 撑 hold 秒一直吸 → SHUT 秒缩回一点 + 白闪横光斑 → 余火花淡掉
##       opts：r 落点圈半径（缺省 8，裂口宽 3.2r、高 2.5r）· hold 撑多久（缺省 2.6）· aw · lite_k（手机档的量，缺省按 Vfx.lite）
##       吸：Destruct 碎块池挂一个吸引点（真炸出来的方块碎块飞着 / 落定的都被吸进去）+ 自己从圈外地面掀起同色方块往里飞 + 贴地的烟往里卷 + 唇上窜 3D 电弧
##       读：phase() 0 十字 1 开着 2 合拢 3 余火 · center() 吸引点（裂口中心）· eaten 吸进去几块（碎块池的计数差）
##   LzRift.slash(parent, from, to, opts) 巨矛飞过划开的长条裂缝：fly 秒从 from 划开到 to，之后一直张着（唇上窜电弧、里面青色碎片往落点流）；
##       close(delay, dur) = delay 秒后从 from 往 to 依次合上（像被落点吸进去），合完自己删。opts：width（最宽处，米，缺省 4.5）· fly · aw · life（保险，缺省 8 秒）
## 只管画面（本机 / 远端共用），伤害 / 拉人 / 真挖地在 lz_final。时间走战斗时钟（顿帧一起冻住）。着色器 shaders/lz_rift.gdshader，每个节点一张材质。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const LzV := preload("res://scripts/inherit/leishen_zeus/lz_vfx.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Destruct := preload("res://scripts/destruct.gd")
const SH := preload("res://shaders/lz_rift.gdshader")
const TEX_NOISE := preload("res://assets/inherit/leishen_zeus/lzv_noise.png")
const PATH := "res://scripts/inherit/leishen_zeus/lz_rift.gd"

const CROSS := 0.3             # 十字细线长出来
const BURST := 0.3             # 炸开（含过冲回落）
const SHUT := 0.32             # 缩回一点
const AFTER := 0.7             # 余火 / 烟淡掉
const STAR_N := 0.74           # 和着色器 star_r 的 n 一样（算唇上的点）
const EDGE := Color(0.55, 0.74, 1.0)

static var _quad: QuadMesh = null

var kind := 0                  # 0 落点裂口 1 长条裂缝
var aw := false
var eaten := 0

var _mat: ShaderMaterial = null
var _mi: MeshInstance3D = null
var _clock := 0.0
var _seed := 0.0
var _lite := false
# 落点裂口
var _g := Vector3.ZERO
var _r := 8.0
var _size := Vector2(21.6, 16.8)
var _hold := 2.6
var _ph := 0
var _well := -1
var _eat0 := 0
var _cube_t := 0.0
var _bolt_t := 0.0
var _smoke: CPUParticles3D = null
var _center := Vector3.ZERO
# 长条裂缝
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _fly := 0.3
var _width := 4.5
var _life := 8.0
var _close_at := -1.0
var _close_dur := 0.5
var _closed_t := -1.0


static func _ok_root(parent: Node) -> Node:
	if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
		return parent
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
		return Vfx.root
	return null


static func _new_mat(shape: int, size: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.render_priority = LzV.PR_GLOW
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("noise_tex", TEX_NOISE)
	m.set_shader_parameter("seed", randf() * 10.0)
	return m


func _mk_mesh(shape: int, size: Vector2) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	_mat = _new_mat(shape, size)
	_mi = MeshInstance3D.new()
	_mi.mesh = _quad
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 40.0
	_mi.top_level = true
	add_child(_mi)


## 落点的四角星裂口（g = 地面上的圈心）
static func hole(parent: Node, g: Vector3, opts := {}) -> Node3D:
	var root := _ok_root(parent)
	if root == null:
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("kind", 0)
	n.set("aw", bool(opts.get("aw", false)))
	n.add_to_group("lz48_fx")
	root.add_child(n)
	n.call("_hole_setup", g, opts)
	return n


## 巨矛飞过划开的长条裂缝
static func slash(parent: Node, from: Vector3, to: Vector3, opts := {}) -> Node3D:
	var root := _ok_root(parent)
	if root == null or from.distance_to(to) < 1.0:
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("kind", 1)
	n.set("aw", bool(opts.get("aw", false)))
	n.add_to_group("lz48_fx")
	root.add_child(n)
	n.call("_slash_setup", from, to, opts)
	return n


func _cam() -> Camera3D:
	var vp := get_viewport() if is_inside_tree() else null
	return vp.get_camera_3d() if vp != null else null


# ================================================================ 落点裂口

func _hole_setup(g: Vector3, opts: Dictionary) -> void:
	_g = g
	_r = maxf(float(opts.get("r", 8.0)), 2.0)
	_hold = maxf(float(opts.get("hold", 2.6)), 0.3)
	_lite = bool(opts.get("lite", Vfx.lite))
	_size = Vector2(_r * 3.2, _r * 2.5)
	_seed = randf() * 10.0
	global_position = g
	_mk_mesh(0, _size)
	_place_hole()
	_ph = 0
	Sfx.play("thunder", -8.0, 1.6)


func phase() -> int:
	return _ph


func center() -> Vector3:
	return _center


## 裂口中心：方片整张朝镜头，最下面那根臂的尖正好落在地上
func _place_hole() -> void:
	var cam := _cam()
	var bs := cam.global_transform.basis if cam != null else Basis.IDENTITY
	var up := bs.y.normalized()
	if up.y < 0.2:
		up = (up + Vector3.UP * 0.5).normalized()
	var hy := _size.y * 0.5 * 0.95
	_center = _g + up * hy + Vector3.UP * 0.15
	_mi.global_transform = Transform3D(Basis(bs.x.normalized() * _size.x, up * _size.y, bs.z.normalized()), _center)


## 唇上的一点（世界）：ang = 星形里的角度，k = 在半径的几成上
func _edge_pt(ang: float, open: float, k := 1.0) -> Vector3:
	var c := cos(ang)
	var s := sin(ang)
	var den := pow(pow(absf(c) + 1e-4, STAR_N) + pow(absf(s) + 1e-4, STAR_N), 1.0 / STAR_N)
	var rr := k / den
	var cam := _cam()
	var bs := cam.global_transform.basis if cam != null else Basis.IDENTITY
	return _center + bs.x.normalized() * c * rr * _size.x * 0.5 * 0.95 * open + bs.y.normalized() * s * rr * _size.y * 0.5 * 0.95 * open


func _burst() -> void:
	_ph = 1
	var root := _ok_root(get_parent())
	var col := EDGE
	IDS.soft("vfx", "flare", [_center, 1.8, false, 0.22])
	Vfx.space_ring(_center, _r * 2.2, col, 0.6, 0.07)
	Vfx.flash_light(_center, Color(0.55, 0.5, 1.0), 9.0, _r * 3.5, 0.4)
	IDS.soft("vfx", "sparks", [root, _center, Vector3.UP, 18 if _lite else 40, false, {"spread": 80.0, "speed": 16.0, "life": 0.7}])
	IDS.soft("vfx", "smoke", [root, _g, _r * 1.3, false, {"ground": true, "life": _hold + 0.8, "rise": 0.6, "dens": 0.55, "lit": 0.25, "swirl": 1.4}])
	Sfx.play("fist_boom", -2.0, 0.55)
	Sfx.play("thunder", -3.0, 0.8)
	# 碎块池的吸引点：圈里外 2.4r 以内的碎块（这一招炸出来的、地上原来就有的）都往裂口中心吸
	var f: Variant = Destruct.fx()
	if f != null:
		_well = int(f.call("well", _center, _r * 2.6, 36.0, _hold + 0.1, 1.2))
		_eat0 = int(f.get("eaten"))
	_smoke = _inflow()


## 贴地往里卷的烟（发射环在圈外，径向加速度往中心拉 + 切向转）
func _inflow() -> CPUParticles3D:
	var m := LzV._m_soft(false, 3, 2, LzV.PR_SMOKE)
	m.set_shader_parameter("smoke", Color(0.42, 0.44, 0.55, 0.7))
	m.set_shader_parameter("power", 0.25)
	m.set_shader_parameter("light", Color(0.6, 0.62, 1.0))
	m.set_shader_parameter("floor_y", _g.y - 0.05)
	m.set_shader_parameter("floor_soft", 0.6)
	var p := LzV._puffs(14 if _lite else 34, 1.3, _r * 0.32, 1.0, m)
	p.one_shot = false
	p.explosiveness = 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = _r * 2.0
	p.emission_ring_inner_radius = _r * 1.1
	p.emission_ring_height = 0.6
	p.radial_accel_min = -30.0
	p.radial_accel_max = -22.0
	p.tangential_accel_min = 9.0
	p.tangential_accel_max = 14.0
	p.damping_min = 0.3
	p.damping_max = 0.6
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, 0.5))
	cv.add_point(Vector2(0.3, 1.0))
	cv.add_point(Vector2(1.0, 0.15))
	p.scale_amount_curve = cv
	p.top_level = true
	add_child(p)
	p.global_position = _g + Vector3.UP * 1.2
	p.emitting = true
	return p


## 从圈外地面掀起一块方块（地面的颜色），往上一跳，之后交给碎块池的吸引点拉进去
func _cube() -> void:
	var f: Variant = Destruct.fx()
	if f == null:
		return
	var ang := randf() * TAU
	var rr := randf_range(_r * 0.9, _r * 2.2)
	var q := _g + Vector3(cos(ang), 0.0, sin(ang)) * rr
	var fy := _g.y
	var ff: Variant = f.get("floor_fn")
	if ff is Callable and (ff as Callable).is_valid():
		fy = float((ff as Callable).call(q.x, q.z, _g.y + 6.0))
	if not is_finite(fy) or absf(fy - _g.y) > 12.0:
		fy = _g.y
	var cols := Destruct.ground_cols(q)
	var s := randf_range(0.35, 0.85)
	var tang := Vector3(-sin(ang), 0.0, cos(ang))
	f.call("chunk", Vector3(q.x, fy + s * 0.5 + 0.05, q.z), Vector3.UP * randf_range(4.0, 7.5) + tang * randf_range(1.0, 3.0),
			Vector3(s, s * randf_range(0.7, 1.0), s), cols[randi() % cols.size()] as Color, fy)


## 唇上窜一道 3D 电弧（往外）
func _edge_bolt(open: float) -> void:
	var ang := randf() * TAU
	var a := _edge_pt(ang, open, randf_range(0.9, 1.02))
	var out := (a - _center)
	out = out.normalized() if out.length_squared() > 0.01 else Vector3.UP
	var b := a + out * randf_range(1.6, 4.2) + Vector3(randf_range(-1, 1), randf_range(-0.6, 1.0), randf_range(-1, 1)) * 1.2
	IDS.soft("vfx", "bolt", [Vfx.root, a, b, false, {"width": randf_range(0.035, 0.06), "life": 0.16, "flashes": 1, "forks": 2, "ends": 0, "smoke": false, "glow": 1.5}])


func _tick_hole(cdt: float) -> void:
	_clock += cdt
	_place_hole()
	var c := _clock
	var open := 0.0
	var cross := 0.0
	var flash := 0.0
	if c < CROSS:
		var u := c / CROSS
		cross = 1.0 - pow(1.0 - u, 3.0)
		flash = 0.25 * u * u
	else:
		if _ph == 0:
			_burst()
		cross = 1.0
		var b := c - CROSS
		if b < BURST:
			var u2 := b / BURST
			# 0 → 1.12（0.4）→ 1.0：炸开有过冲
			open = 1.12 * (1.0 - pow(1.0 - clampf(u2 / 0.4, 0.0, 1.0), 3.0)) if u2 < 0.4 else lerpf(1.12, 1.0, smoothstep(0.4, 1.0, u2))
			flash = 1.0 - u2
		else:
			open = 1.0 + 0.035 * sin(b * 5.3) + 0.02 * sin(b * 11.7)
		var shut_at := CROSS + _hold
		if c >= shut_at:
			if _ph == 1:
				_ph = 2
				if _smoke != null and is_instance_valid(_smoke):
					_smoke.emitting = false
				var f: Variant = Destruct.fx()
				if f != null and _well >= 0:
					f.call("drop_well", _well)
					eaten = int(f.get("eaten")) - _eat0
				_well = -1
				Sfx.play("elem_bolt_cast", -4.0, 0.85)
			var v := clampf((c - shut_at) / SHUT, 0.0, 1.0)
			open *= 1.0 - v * v * (3.0 - 2.0 * v)
			cross = 1.0 - v
			flash = v * 1.3
			if v >= 1.0 and _ph == 2:
				_ph = 3
				_shut_fx()
		if _ph == 3:
			var w := clampf((c - shut_at - SHUT) / AFTER, 0.0, 1.0)
			open = 0.0
			cross = 0.0
			flash = 1.3 * (1.0 - w) * (1.0 - w)
			if w >= 1.0:
				queue_free()
				return
		# 开着：一直从地上掀方块、唇上窜电弧
		if _ph == 1:
			var f2: Variant = Destruct.fx()
			if f2 != null:
				eaten = int(f2.get("eaten")) - _eat0
			_cube_t -= cdt
			while _cube_t <= 0.0:
				_cube_t += 0.16 if _lite else 0.06
				_cube()
			_bolt_t -= cdt
			while _bolt_t <= 0.0:
				_bolt_t += 0.16 if _lite else 0.075
				_edge_bolt(open)
	_mat.set_shader_parameter("t", _clock)
	_mat.set_shader_parameter("cross_k", cross)
	_mat.set_shader_parameter("open", open)
	_mat.set_shader_parameter("flash", flash)


## 合上那一下：一个亮点 + 横贯的镜头光斑 + 空间波动 + 一圈细火花往外弹
func _shut_fx() -> void:
	var root := _ok_root(get_parent())
	IDS.soft("vfx", "flare", [_center, 2.0, false, 0.3])
	Vfx.space_ring(_center, _r * 1.8, EDGE, 0.45, 0.06)
	IDS.soft("vfx", "sparks", [root, _center, Vector3.UP, 14 if _lite else 30, false, {"spread": 180.0, "speed": 12.0, "life": 0.9}])
	Sfx.play("thunder", -5.0, 1.3)


# ================================================================ 长条裂缝

func _slash_setup(from: Vector3, to: Vector3, opts: Dictionary) -> void:
	_from = from
	_to = to
	_fly = maxf(float(opts.get("fly", 0.3)), 0.02)
	_width = maxf(float(opts.get("width", 4.5)), 0.5)
	_life = float(opts.get("life", 8.0))
	_lite = bool(opts.get("lite", Vfx.lite))
	global_position = from
	_mk_mesh(1, Vector2(from.distance_to(to), _width * 2.0))
	_place_slash()


## delay 秒后从起点往落点依次合上（dur 秒合完）
func close(delay := 0.0, dur := 0.5) -> void:
	if kind != 1 or _close_at >= 0.0:
		return
	_close_at = _clock + maxf(delay, 0.0)
	_close_dur = maxf(dur, 0.05)


func _place_slash() -> void:
	var d := _to - _from
	var ln := d.length()
	var dir := d / maxf(ln, 0.001)
	var mid := _from + d * 0.5
	var cam := _cam()
	var cp := cam.global_position if cam != null else mid + Vector3(0, 6, 10)
	var v := cp - mid
	var nrm := v - dir * v.dot(dir)
	if nrm.length_squared() < 1e-4:
		nrm = Vector3.UP - dir * dir.y
	nrm = nrm.normalized()
	var side := nrm.cross(dir).normalized()
	var far := clampf(v.length() / 22.0, 1.0, 2.0)
	# 飞行线快正对镜头时（神王视角往下看、落点离得近）整条裂缝在画面上缩成一个亮的竖椭圆：按透视压扁的程度收窄
	var side_on := sqrt(maxf(1.0 - pow(absf(dir.dot(v.normalized())), 2.0), 0.0))
	var w := _width * 2.0 * far * clampf(side_on * 1.25, 0.14, 1.0)
	_mi.global_transform = Transform3D(Basis(dir * ln, side * w, nrm), mid)
	_mat.set_shader_parameter("size", Vector2(ln, w))


func _slash_lip(x: float, sgn: float) -> Vector3:
	var d := _to - _from
	var dir := d.normalized()
	var cam := _cam()
	var cp := cam.global_position if cam != null else _from + Vector3(0, 6, 10)
	var p := _from + d * x
	var v := cp - p
	var nrm := (v - dir * v.dot(dir)).normalized()
	var side := nrm.cross(dir).normalized()
	var prof := pow(maxf(sin(PI * x), 0.0), 0.5)
	return p + side * sgn * _width * 0.6 * prof * randf_range(0.7, 1.05)


func _tick_slash(cdt: float) -> void:
	_clock += cdt
	_place_slash()
	var c := _clock
	var rv := clampf(c / _fly, 0.0, 1.0)
	rv = 1.0 - pow(1.0 - rv, 1.6)
	var open := smoothstep(0.0, 0.18, c) * (1.0 + 0.05 * sin(c * 6.1))
	var shut := 0.0
	var flash := 0.0
	if _close_at < 0.0 and c >= _life:
		close(0.0, 0.3)
	if _close_at >= 0.0 and c >= _close_at:
		var u := clampf((c - _close_at) / _close_dur, 0.0, 1.0)
		shut = u * 1.06
		flash = 1.0
		if u >= 1.0:
			if _closed_t < 0.0:
				_closed_t = c
			var w := clampf((c - _closed_t) / 0.3, 0.0, 1.0)
			flash = 1.0 - w
			open *= 1.0 - w
			if w >= 1.0:
				queue_free()
				return
	elif shut <= 0.0 and rv > 0.05:
		_bolt_t -= cdt
		while _bolt_t <= 0.0:
			_bolt_t += 0.14 if _lite else 0.06
			var x := randf_range(0.05, rv * 0.97)
			var sg := 1.0 if randf() < 0.5 else -1.0
			var a := _slash_lip(x, sg)
			var out := (a - (_from + (_to - _from) * x)).normalized()
			var b := a + out * randf_range(1.4, 3.6) + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.8), randf_range(-1, 1))
			IDS.soft("vfx", "bolt", [Vfx.root, a, b, false, {"width": randf_range(0.03, 0.055), "life": 0.15, "flashes": 1, "forks": 2, "ends": 0, "smoke": false, "glow": 1.4}])
	_mat.set_shader_parameter("t", _clock)
	_mat.set_shader_parameter("reveal", rv)
	_mat.set_shader_parameter("open", open)
	_mat.set_shader_parameter("shut_x", shut)
	_mat.set_shader_parameter("flash", flash)


# ================================================================

func _process(dt: float) -> void:
	if _mat == null:
		return
	var cdt := Combat.cdt(dt)
	if kind == 0:
		_tick_hole(cdt)
	else:
		_tick_slash(cdt)


func _exit_tree() -> void:
	if _well >= 0:
		var f: Variant = Destruct.fx()
		if f != null:
			f.call("drop_well", _well)
		_well = -1


## 预热：两种各摆一片到镜头前（kit 开机预热收这个列表）
static func warm_nodes() -> Array:
	var out: Array = []
	for shape in 2:
		var mi := MeshInstance3D.new()
		if _quad == null:
			_quad = QuadMesh.new()
		mi.mesh = _quad
		mi.material_override = _new_mat(shape, Vector2(4.0, 3.0))
		(mi.material_override as ShaderMaterial).set_shader_parameter("open", 0.6)
		(mi.material_override as ShaderMaterial).set_shader_parameter("cross_k", 0.6)
		out.append(mi)
	return out
