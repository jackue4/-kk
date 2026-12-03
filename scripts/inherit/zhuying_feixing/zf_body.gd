extends Node3D
## 逐影飞星（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 ZfBody），本机和联机木偶同一套：
##   · 腰间四枚飞星绕身转（半径 0.85 米、腰高、略斜，每枚 0.45 米四角星，90° 拉开，各自自转）：银刃 + 靛芯 + 墨线，刃尖发光。
##     亮的几枚 = E 还剩几发（set_ammo：2 发 = 2 枚亮、2 枚暗；觉醒 E 不按发数，四枚全亮）
##   · 身后一条夜靛长巾（1.2 米，八节软链，跑起来拖成一道）：墨色宽底 + 夜靛面 + 三颗星点；觉醒末端冒星火
##   · 身上一圈淡夜靛描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
##   · burst() 四枚往外一甩再收回（吃下 / 觉醒开场）· dust() 影闪后身上掉一圈星屑
## 觉醒：set_aw(true) → 星紫 + 白金星芒。故意不写 class_name。

const ZfFx := preload("res://scripts/inherit/zhuying_feixing/zf_fx.gd")
const MeshLib := preload("res://scripts/mesh_lib.gd")

const NODE_NAME := "ZfBody"
const N := 4
const ORBIT_R := 0.95
const SIZE := 0.62           # 2026-12-02 打磨：0.45 → 0.62（手机横屏 6 米外读得出一枚枚四角星，手册第一条放大一圈）
const SPIN := 1.5
const OUTLINE_K := 0.5
const SCARF_N := 10
const SCARF_SEG := 0.16

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _mat_dim: ShaderMaterial = null
var _st: Array = []
var _pos: Array = []
var _off: Array = []
var _k: Array = []
var _ammo := 2
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _line_col := Color(0.3, 0.32, 0.78)
var _owner_wr: WeakRef = null
var _scarf: MeshInstance3D = null
var _im: ImmediateMesh = null
var _sp: Array = []          # 长巾每节的位置（世界）
var _sp0: Array = []         # 上一帧（verlet）
var _spark := 0.0


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/zhuying_feixing/zf_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	_mat = ZfFx.half_mat(aw, 0.02)
	_mat_dim = ZfFx.half_mat(aw, 0.02, true)
	var c := _waist()
	for i in N:
		var mi := ZfFx.star_node(aw, SIZE, _mat)
		mi.name = "ZfStar%d" % i
		add_child(mi)
		mi.top_level = true
		mi.global_position = c
		_st.append(mi)
		_pos.append(c)
		_off.append(Vector3.ZERO)
		_k.append(0.0)
	_im = ImmediateMesh.new()
	_scarf = MeshInstance3D.new()
	_scarf.name = "ZfScarf"
	_scarf.mesh = _im
	_scarf.material_override = scarf_mat()
	_scarf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scarf.extra_cull_margin = 3.0
	add_child(_scarf)
	_scarf.top_level = true
	var a := _neck()
	for i in SCARF_N:
		var p := a + Vector3.DOWN * SCARF_SEG * float(i)
		_sp.append(p)
		_sp0.append(p)
	_line_col = (ZfFx.pal(aw)["main"] as Color)
	_find_owner()
	set_ammo(2, false)


func _exit_tree() -> void:
	_set_line(0.0)


## 长巾材质：不打光、顶点色（MeshLib.vcol 两档渲染器一样）、两面
static func scarf_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m


func _hy() -> float:
	return hero.global_basis.y.length() if is_instance_valid(hero) else 1.0


func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position + Vector3.UP * 0.02 * _hy()
	return hero.global_position + Vector3.UP * 0.95 * _hy()


## 长巾挂点：后颈下面一点（上身往后 0.22 米）
func _neck() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var fwd := ZfFx.facing_of(hero)
	var up := hero.get("upper") as Node3D
	var base := up.global_position + Vector3.UP * 0.45 * _hy() if up != null else hero.global_position + Vector3.UP * 1.4 * _hy()
	return base - fwd * 0.24 * _hy()


func set_ammo(n: int, pop := true) -> void:
	var was := _ammo
	_ammo = clampi(n, 0, N)
	for i in N:
		var mi := _st[i] as MeshInstance3D
		mi.material_override = _mat if i < _ammo else _mat_dim
	if pop and _ammo > was:
		for i in range(was, _ammo):
			_off[i] = Vector3.UP * 0.3
			_k[i] = 0.4
			ZfFx.twinkle(_pos[i], aw, 0.8, 0.25)


func ammo() -> int:
	return _ammo


func lit_n() -> int:
	return _ammo


func burst() -> void:
	for i in N:
		var a := TAU * float(i) / float(N) + _t * SPIN
		_off[i] = Vector3(cos(a), 0.4, sin(a)) * 1.2


func dust() -> void:
	ZfFx.stardust(_waist(), aw, 6)


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	ZfFx.apply_pal(_mat, on)
	ZfFx.apply_pal(_mat_dim, on, true)
	_line_col = (ZfFx.pal(on)["main"] as Color)
	_line_set = -1.0
	if was != on:
		burst()


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.45, 1.0)
	var vis := hero.is_visible_in_tree()
	var hy := _hy()
	var c := _waist()
	var fwd := ZfFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	for i in N:
		var a := _t * SPIN + TAU * float(i) / float(N)
		var o := (side * cos(a) + fwd * sin(a)) * ORBIT_R * hy
		o.y = -sin(a) * 0.16 * hy + sin(_t * 2.1 + float(i) * 1.7) * 0.04
		_off[i] = (_off[i] as Vector3).lerp(Vector3.ZERO, minf(1.0, dt * 3.5))
		var want := c + o + (_off[i] as Vector3)
		_pos[i] = (_pos[i] as Vector3).lerp(want, minf(1.0, dt * 14.0))
		_k[i] = move_toward(float(_k[i]), _born, dt * 3.0)
		var lit := i < _ammo
		var s := SIZE * float(_k[i]) * (1.0 if lit else 0.82)
		var mi := _st[i] as MeshInstance3D
		mi.visible = vis and s > 0.01
		# 星面竖着、朝圈外（从身后看是一枚枚四角星，不是一片线），各自自转
		var out := (_pos[i] as Vector3) - c
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 1e-4 else fwd
		var x := Vector3.UP.cross(out).normalized()
		mi.global_transform = Transform3D(Basis(x, Vector3.UP, out) * Basis(Vector3(0, 0, 1), _t * (5.0 if lit else 1.5) + float(i)) * Basis.from_scale(Vector3.ONE * maxf(s, 0.001)), _pos[i])
	_tick_scarf(dt, vis)
	_tick_line()


func _tick_scarf(dt: float, vis: bool) -> void:
	if _scarf == null:
		return
	_scarf.visible = vis and _born > 0.05
	var hy := _hy()
	var seg := SCARF_SEG * hy
	var a := _neck()
	var fwd := ZfFx.facing_of(hero)
	_sp[0] = a
	_sp0[0] = a
	var g := Vector3.DOWN * 6.0 * dt * dt
	# 风往身后偏右上吹：长巾斜着飘出身体轮廓（正后方的镜头才看得到一整条，不是藏在身后的一截）
	var sidev := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	var wind := (-fwd * 2.0 + sidev * 2.6 + Vector3.UP * 3.2) * dt * dt + Vector3(sin(_t * 3.1), 0.0, cos(_t * 2.6)) * 0.8 * dt * dt
	for i in range(1, SCARF_N):
		var p: Vector3 = _sp[i]
		var v: Vector3 = (p - (_sp0[i] as Vector3)) * 0.9
		_sp0[i] = p
		p += v + g + wind
		var d: Vector3 = p - (_sp[i - 1] as Vector3)
		if d.length() > seg:
			p = (_sp[i - 1] as Vector3) + d.normalized() * seg
		# 别穿进身体：往后推出去
		var back := p - a
		if back.dot(fwd) > -0.05 * hy:
			p -= fwd * (back.dot(fwd) + 0.05 * hy)
		if p.distance_to(a) > seg * float(i) * 1.05:
			p = a + (p - a).normalized() * seg * float(i)
		_sp[i] = p
	if not _scarf.visible:
		return
	var cam := ZfFx._cam()
	var eye := cam.global_position if cam != null else a + Vector3.BACK * 6.0
	var pl := ZfFx.pal(aw)
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:
		var w := (0.25 if layer == 0 else 0.17) * hy
		var lift := (eye - a).normalized() * (0.0 if layer == 0 else 0.015)
		for i in range(SCARF_N - 1):
			var p0: Vector3 = (_sp[i] as Vector3) + lift
			var p1: Vector3 = (_sp[i + 1] as Vector3) + lift
			var dd := p1 - p0
			var to_eye := (eye - p0).normalized()
			var sd := dd.cross(to_eye)
			sd = sd.normalized() if sd.length_squared() > 1e-6 else Vector3.RIGHT
			var taper0 := 1.0 - 0.35 * float(i) / float(SCARF_N - 1)
			var taper1 := 1.0 - 0.35 * float(i + 1) / float(SCARF_N - 1)
			var c0: Color
			var c1: Color
			if layer == 0:
				c0 = pl["ink"]
				c1 = pl["ink"]
			else:
				c0 = _scarf_col(i, pl)
				c1 = _scarf_col(i + 1, pl)
			_quad(p0 - sd * w * taper0, p0 + sd * w * taper0, p1 + sd * w * taper1, p1 - sd * w * taper1, c0, c1)
	_im.surface_end()
	if aw:
		_spark -= dt
		if _spark <= 0.0:
			_spark = 0.14
			ZfFx.twinkle(_sp[SCARF_N - 1], true, 0.45, 0.25)


## 长巾的颜色：夜靛，第 2 / 4 / 6 节是星点（星银）
func _scarf_col(i: int, p: Dictionary) -> Color:
	if i == 2 or i == 4 or i == 6 or i == 8:
		return p["silver"]
	return (p["mid"] as Color).lerp(p["lo"] as Color, float(i) / float(SCARF_N) * 0.6)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, c0: Color, c1: Color) -> void:
	var v0 := MeshLib.vcol(c0)
	var v1 := MeshLib.vcol(c1)
	_im.surface_set_color(v0)
	_im.surface_add_vertex(a)
	_im.surface_set_color(v0)
	_im.surface_add_vertex(b)
	_im.surface_set_color(v1)
	_im.surface_add_vertex(c)
	_im.surface_set_color(v0)
	_im.surface_add_vertex(a)
	_im.surface_set_color(v1)
	_im.surface_add_vertex(c)
	_im.surface_set_color(v1)
	_im.surface_add_vertex(d)


# ---------- 描边（照 zp_body / fz_body：觉醒描边在的时候让给它）----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, _line_col)


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


# ---------- 摘掉 ----------

func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	if fade <= 0.0:
		queue_free()
		return
	burst()
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		ZfFx.set_fade(_mat, x)
		ZfFx.set_fade(_mat_dim, x)
		if is_instance_valid(_scarf):
			_scarf.transparency = 1.0 - x, 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func stars_n() -> int:
	var n := 0
	for i in N:
		if float(_k[i]) > 0.05:
			n += 1
	return n


func has_scarf() -> bool:
	return _scarf != null and is_instance_valid(_scarf)
