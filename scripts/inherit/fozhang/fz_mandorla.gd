extends Node3D
## 金刚佛掌 Q「不动明王 · 明王火光」（第二版，2026-11-30 晚）：结印那一下身后轰地燃起一圈不动明王的火焰光背（竖着的椭圆火环，比人高一倍，
## 从身后的镜头看人正好站在火环里）、脚下一圈梵文曼荼罗、念珠围成护身圈转快（kit 调 FzBody.beads_mode("shield")）。
##   flare(dir)  被近身打中反震：火光背一涨、往来犯者那边一记短促的推掌 + 一圈立着的空间波动 + 冲击
##   finish(full) 到时间：火光背收成一道火环贴地往外扫（Q_END_R 米）；被抓 / 打断：直接散
## 本机跟着主角（follow = 主角身体）；联机那边 follow 给对面木偶，没有就钉在原地。只画、不判伤害。故意不写 class_name。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "fz2_mandorla"
const W := 3.4
const H := 4.4

var follow: Node3D = null
var fwd := Vector3.FORWARD
var aw := false
var dur := 1.2
var end_r := 5.0
var local := true

var _flame: MeshInstance3D = null
var _fmat: ShaderMaterial = null
var _floor: MeshInstance3D = null
var _gmat: ShaderMaterial = null
var _t := 0.0
var _k := 0.0
var _flare := 0.0
var _ending := false
var _end_t := 0.0
var _c := Vector3.ZERO


func _ready() -> void:
	add_to_group(GROUP)
	_c = _center()
	global_position = _c
	_fmat = FzFx.fx_mat(2, aw, 0.0)
	_fmat.set_shader_parameter("ring_r", 0.66)
	_fmat.set_shader_parameter("aspect", 1.0)
	_fmat.render_priority = 2
	_flame = MeshInstance3D.new()
	_flame.mesh = FzFx.quad()
	_flame.material_override = _fmat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	_flame.top_level = true
	_gmat = FzFx.fx_mat(1, aw, 0.0)
	_gmat.set_shader_parameter("reveal", 0.0)
	_gmat.set_shader_parameter("fill", 0.18)
	_gmat.render_priority = -2
	_floor = MeshInstance3D.new()
	_floor.mesh = FzFx.plane()
	_floor.material_override = _gmat
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)
	_floor.top_level = true
	var p := FzFx.pal(aw)
	# 轰地一下：身后一圈立着的波动 + 脚下往外荡的气 + 往上窜的火针
	CgFx.ring_warp(_c - fwd * 0.5, fwd, 2.6, p["fx"], 0.4, 0.07)
	QiFx.wave(_ground() + Vector3.UP * 0.2, 4.0, p["fx"], 0.4, false, 0.05)
	CgFx.needles(_c - fwd * 0.5, Vector3.UP, 0, p["fx"], true, 3.2, 0.4, 0.1, 18)
	Sfx.play("fist_charge", -5.0, 0.7)
	_place()


func _center() -> Vector3:
	if follow != null and is_instance_valid(follow) and follow.is_inside_tree():
		fwd = FzFx.facing_of(follow)
		return follow.global_position + Vector3.UP * 1.0
	return _c


func _ground() -> Vector3:
	return Vector3(_c.x, FzFx.floor_at(_c), _c.z)


func _place() -> void:
	var up := Vector3.UP
	var x := up.cross(fwd).normalized()
	var s := (0.35 + 0.65 * _k) * (1.0 + 0.22 * _flare)
	if _ending:
		s *= maxf(1.0 - _end_t / 0.16, 0.25)
	# 火光背：人身后半步、中心在胸口上面一点，面朝前（两面都画）
	_flame.global_transform = Transform3D(Basis(x * W * s, up * H * s, fwd), _c + Vector3.UP * 0.45 - fwd * 0.5)
	var g := _ground()
	var gr := 2.6 * minf(_k * 1.4, 1.0)
	_floor.global_transform = Transform3D(Basis(Vector3.UP, _t * 0.8).scaled(Vector3(gr * 2.0, 1.0, gr * 2.0)), g + Vector3.UP * 0.05)


func _process(dt: float) -> void:
	_t += dt
	_c = _center()
	global_position = _c
	_flare = maxf(_flare - dt * 3.5, 0.0)
	if _ending:
		_end_t += dt
		_k = maxf(_k - dt / 0.16, 0.0)
	else:
		_k = minf(_k + dt / 0.14, 1.0)
		if not local and _t > dur + 0.4:
			finish(false)
	_fmat.set_shader_parameter("alpha", _k)
	_fmat.set_shader_parameter("flare", _flare)
	_gmat.set_shader_parameter("alpha", _k * 0.9)
	_gmat.set_shader_parameter("reveal", minf(_t / 0.3, 1.0))
	_gmat.set_shader_parameter("spin", _t * 0.6)
	_place()
	if _ending and _end_t > 0.2:
		queue_free()


## 被近身打中、反震：火光背一涨 + 一记往 dir 推的短掌 + 立着的空间波动 + 冲击
func flare(dir: Vector3) -> void:
	_flare = 1.0
	counter_fx(_c, dir, aw)


static func counter_fx(c: Vector3, dir: Vector3, aw: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	var palm := FzFx.palm_node(2.4, aw)
	var a := c + d * 0.6
	FzFx.palm_place(palm, a, FzFx.push_basis(d), 2.4)
	FzFx.palm_pulse(palm, 1.3)
	var tw := palm.create_tween()
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(palm):
			FzFx.palm_place(palm, a + d * 2.4 * v, FzFx.push_basis(d), 2.4 * (1.0 + 0.2 * v)), 0.0, 1.0, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: FzFx.palm_fade(palm, v, 1.0 - v), 1.0, 0.0, 0.18)
	tw.tween_callback(palm.queue_free)
	CgFx.ring_warp(c + d * 2.0, d, 2.8, p["fx"], 0.4, 0.09)
	FzFx.tear(c + d * 2.2, d, 1.0, 2.8, 0.4, aw)
	Vfx.shockwave(c + d * 1.6, d, p["hot"], 1.6)
	Vfx.space_ring(c + d * 1.4, 1.8, p["fx"], 0.35, 0.06)


## 收：full = 到时间（火环往外扫）；否则直接散
func finish(full: bool) -> void:
	if _ending:
		return
	_ending = true
	_end_t = 0.0
	if full:
		ring_sweep(_ground(), end_r, aw)


## 火光背收成一道火环贴地往外扫到 r 米（本机 / 联机共用）
static func ring_sweep(g: Vector3, r: float, aw: bool) -> void:
	if not FzFx.ok():
		return
	var p := FzFx.pal(aw)
	var m := FzFx.fx_mat(2, aw, 1.0)
	m.set_shader_parameter("ring_r", 0.78)
	m.render_priority = 2
	var mi := FzFx.ground_decal(g, 0.6, m, 0.15)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r * 2.3, 1.0, r * 2.3), 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("alpha", v), 1.0, 0.0, 0.32).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	QiFx.wave(g + Vector3.UP * 0.3, r * 1.2, p["fx"], 0.45, false, 0.06)
	CgFx.ring_warp(g + Vector3.UP * 0.5, Vector3.UP, r, p["fx"], 0.4, 0.05)
	FzFx.dust_wave(g, Vector3.UP, 10, 6.0, 1.3)
	HeroFx.block_ring(g, r * 0.8, FzFx.ROCK, 8, 0.55, 1.0, 0.3)


## 联机：离 pos 最近的那团火光
static func remote_near(tree: SceneTree, pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := 6.0
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("_ending")):
			continue
		var dd := (n as Node3D).global_position.distance_to(pos)
		if dd < bd:
			bd = dd
			best = n as Node3D
	return best
