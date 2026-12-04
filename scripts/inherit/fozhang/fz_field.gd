extends Node3D
## 金刚佛掌 R 神识压制的「威压场」（2026-12-01 用户给了参考图：「空间流体，空气向下压制，范围内的敌人全部行动变缓」）。只画，不判东西：
##   · 地上一圈亮金的边界线（半径 = 压制半径）+ 外面一圈淡的
##   · 圈里一层压暗 + 一层慢慢转的暗金阵纹（像一团压下来的浊气）
##   · 「空气往下压」：每一拍从十来米高往下依次落三层平躺的空间扭曲环（一层比一层低）+ 地面一圈往里收的震纹
##   · 圈里随机落下金色的细流（往下的风压线）、沿着圈切向卷的尘浪（流体在转）
## 跟着施术的人走（follow）；dur 秒后淡掉。本机 kit_fozhang._sup_wave 建、联机 remote_fx(FX_SUP) 建。故意不写 class_name。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const GROUP := "fz2_field"
const BEAT := 0.75

var follow: Node3D = null
var r := 14.0
var dur := 3.0
var aw := false

var _wr: WeakRef = null
var _t := 0.0
var _beat := 0.0
var _streak := 0.0
var _dust := 0.0
var _a := 0.0
var _ring: MeshInstance3D = null
var _ring2: MeshInstance3D = null
var _rmat: StandardMaterial3D = null
var _dark: MeshInstance3D = null
var _dmat: ShaderMaterial = null
var _swirl: MeshInstance3D = null
var _smat: ShaderMaterial = null
var _c := Vector3.ZERO


static func make(who: Node3D, radius: float, sec: float, aw_on: bool, at := Vector3.INF) -> Node3D:
	if not FzFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/fozhang/fz_field.gd") as GDScript).new()
	me.set("follow", who)
	me.set("r", radius)
	me.set("dur", sec)
	me.set("aw", aw_on)
	if at != Vector3.INF:
		me.position = at
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	add_to_group(GROUP)
	_wr = weakref(follow) if follow != null else null
	_c = _center()
	var p := FzFx.pal(aw)
	# 边界线：贴地的细圆环（加色、两面）
	_rmat = StandardMaterial3D.new()
	_rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rmat.disable_fog = true
	_rmat.albedo_color = Color(p["hot"], 0.0)
	_ring = _torus(r - 0.09, r + 0.09)
	_ring2 = _torus(r + 0.5, r + 0.62)
	# 压暗 + 暗金阵纹
	_dmat = FzFx.fx_mat(3, aw, 0.0)
	_dmat.set_shader_parameter("disc", 1.0)      # 圆的、边缘软（原来是一整张方片）
	_dmat.render_priority = -4
	_dark = FzFx.ground_decal(_ground(), r, _dmat, 0.05)
	_dark.reparent(self)
	_dark.top_level = true
	_smat = FzFx.fx_mat(1, aw, 0.0)
	_smat.set_shader_parameter("fill", 0.25)
	_smat.set_shader_parameter("reveal", 1.0)
	_smat.set_shader_parameter("col", (p["fx"] as Color).darkened(0.25))
	_smat.render_priority = -3
	_swirl = FzFx.ground_decal(_ground(), r * 0.96, _smat, 0.07)
	_swirl.reparent(self)
	_swirl.top_level = true
	_press()


func _torus(a: float, b: float) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = a
	tm.outer_radius = b
	tm.rings = 96 if not Vfx.lite else 64
	tm.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = _rmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.top_level = true
	mi.scale = Vector3(1.0, 0.25, 1.0)
	return mi


func _center() -> Vector3:
	var f: Variant = _wr.get_ref() if _wr != null else null
	if f != null and is_instance_valid(f) and (f as Node3D).is_inside_tree():
		return (f as Node3D).global_position
	return global_position


func _ground() -> Vector3:
	var gy := FzFx.floor_at(_c)
	return Vector3(_c.x, gy, _c.z) if _c.y - gy < 8.0 else _c - Vector3.UP * 1.5


## 一拍「往下压」：三层平躺的空间扭曲环从高到低依次落 + 地上一圈往里收的震纹
func _press() -> void:
	var p := FzFx.pal(aw)
	var g := _ground()
	var hs := [10.0, 6.5, 3.0] if not Vfx.lite else [8.0, 3.5]
	for i in hs.size():
		FzFx.later(0.07 * float(i), CgFx.ring_warp.bind(g + Vector3.UP * float(hs[i]), Vector3.UP, r * (0.75 - 0.08 * float(i)), p["fx"], 0.35, 0.05))
	FzFx.later(0.2, QiFx.wave.bind(g + Vector3.UP * 0.2, r, p["fx"], BEAT * 0.9, true, 0.04))
	FzFx.warp(_c + Vector3.UP * 1.0, 0.03)


func _process(dt: float) -> void:
	_t += dt
	_c = _c.lerp(_center(), 1.0 - exp(-dt * 10.0))
	var fade_in := clampf(_t / 0.35, 0.0, 1.0)
	var fade_out := clampf((dur - _t) / 0.5, 0.0, 1.0)
	_a = fade_in * fade_out
	var g := _ground()
	for m: MeshInstance3D in [_ring, _ring2]:
		m.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.25, 1.0)), g + Vector3.UP * 0.12)
	var breathe := 0.5 + 0.5 * sin(_t * TAU / BEAT)
	_rmat.albedo_color.a = (0.75 + 0.25 * breathe) * _a
	_dark.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * 2.0, 1.0, r * 2.0)), g + Vector3.UP * 0.05)
	_dmat.set_shader_parameter("alpha", 0.32 * _a)
	_swirl.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.92, 1.0, r * 1.92)), g + Vector3.UP * 0.07)
	_smat.set_shader_parameter("alpha", (0.28 + 0.12 * breathe) * _a)
	_smat.set_shader_parameter("spin", -_t * 0.35)
	if _t >= dur:
		queue_free()
		return
	if _t < dur - 0.4:
		_beat += dt
		if _beat >= BEAT:
			_beat -= BEAT
			_press()
		# 往下的风压线：圈里随机几处从高处往下落的金色细流
		_streak += dt
		var gap := 0.11 if not Vfx.lite else 0.22
		if _streak >= gap:
			_streak -= gap
			var p := FzFx.pal(aw)
			var a := randf() * TAU
			var d := sqrt(randf()) * r * 0.9
			var at := g + Vector3(cos(a) * d, randf_range(6.0, 10.0), sin(a) * d)
			Vfx.line_sparks(at, Vector3.DOWN, Color(p["hot"] as Color, 0.9), 2 if Vfx.lite else 3, 48.0, 6.0, 0.28)
		# 流体在转：沿圈切向卷起的尘浪
		_dust += dt
		var dg := 0.3 if not Vfx.lite else 0.55
		if _dust >= dg:
			_dust -= dg
			var a2 := randf() * TAU
			var o := Vector3(cos(a2), 0.0, sin(a2))
			var tan := Vector3(-o.z, 0.0, o.x)
			FzFx.dust_wave(g + o * r * randf_range(0.35, 0.85), tan, 3, 7.0, 1.1)
