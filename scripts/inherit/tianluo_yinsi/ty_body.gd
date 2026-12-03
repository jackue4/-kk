extends Node3D
## 天罗银丝（2026-12-02）的常驻外形（身份证）。挂在 VoxelHero 下（名 TyBody），本机和联机木偶同一套：
##   · 背后蛛网光轮：一片 1.0 米的六角蛛网（六辐 + 三圈，钢蓝芯 + 银边 + 墨边），立着朝后慢转 —— 6 米外看得到背后一个「网盘」
##   · 双腕丝轮：两只 0.3 米的银色纺锤挂在手腕外侧，每只垂下两根 1.4 米的银丝随手飘（单根丝远了加宽）
##   · 荡丝次数：网盘外圈三颗小网心，还剩几次亮几颗（set_swings）
##   · 觉醒：网盘转冷紫、多一圈（四圈）、丝轮发亮
##   · 形态（第 17 位 = 荡丝中）：网盘转快、垂丝收起（手里那根绳由 FX_SWING 画）
## 故意不写 class_name。

const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")

const NODE_NAME := "TyBody"
const WHEEL := 0.68           # 半径（1.36 米宽；DESIGN 写 1.0，Q 版小人背后 1 米的网盘被身子挡掉大半，看着像背上一块网纹，放大一圈）
const WHEEL_AW := 0.82
const SPOOL := 0.3
const DANGLE := 1.4

var hero: Node3D = null
var aw := false
var form := false
var _wheel: MeshInstance3D = null
var _wheel_mat: ShaderMaterial = null
var _spools: Array = []
var _spool_mat: ShaderMaterial = null
var _dangles: Array = []
var _dangle_mat: ShaderMaterial = null
var _dots: Array = []
var _swings := 3
var _t := 0.0
var _born := 0.0
var _dying := false
var _glow := 0.0


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/tianluo_yinsi/ty_body.gd") as GDScript).new()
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
	_wheel_mat = TyFx.silk_mat(aw)
	_wheel = TyFx.mesh_node(TyFx.wheel_mesh(4 if aw else 3), _wheel_mat, self)
	_wheel.name = "TyWheel"
	_wheel.top_level = true
	_wheel.scale = Vector3.ONE * 0.01
	_spool_mat = TyFx.silk_mat(aw)
	for i in 2:
		var sp := TyFx.mesh_node(TyFx.spindle_mesh(), _spool_mat, self)
		sp.name = "TySpool%d" % i
		sp.top_level = true
		sp.scale = Vector3.ONE * 0.01
		_spools.append(sp)
	_dangle_mat = TyFx.silk_mat(aw, true)
	_dangle_mat.set_shader_parameter("flow", 0.4)
	for i in 4:
		var d := TyFx.mesh_node(TyFx.strand_mesh(), _dangle_mat, self)
		d.top_level = true
		d.visible = false
		_dangles.append(d)
	for i in 3:
		var dot := TyFx.mesh_node(TyFx.strand_mesh(), _wheel_mat, self)
		dot.name = "TyDot%d" % i
		dot.top_level = true
		_dots.append(dot)


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	for m: ShaderMaterial in [_wheel_mat, _spool_mat, _dangle_mat]:
		TyFx.apply_pal(m, on)
	if was != on and _wheel != null:
		_wheel.mesh = TyFx.wheel_mesh(4 if on else 3)
		burst()


func set_form(on: bool) -> void:
	form = on


func set_swings(n: int) -> void:
	_swings = clampi(n, 0, 3)


func swings_shown() -> int:
	var c := 0
	for d: MeshInstance3D in _dots:
		if d.visible:
			c += 1
	return c


## 网盘张开一下（吃下 / 觉醒开场）
func burst() -> void:
	_glow = 1.0
	_born = minf(_born, 0.6)


func _back() -> Vector3:
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	var fwd := TyFx.facing_of(hero)
	var c := (up.global_position if up != null else hero.global_position + Vector3.UP * 0.65 * hy) + Vector3.UP * 0.5 * hy
	return c - fwd * 0.62 * hy


func _hand(i: int) -> Node3D:
	return hero.get("hand_l" if i == 0 else "hand_r") as Node3D


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.45, 1.0)
	var vis := hero.is_visible_in_tree()
	var hy := hero.global_basis.y.length()
	var fwd := TyFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	var grow := _born * _born * (3.0 - 2.0 * _born)
	_glow = maxf(_glow - dt * 1.5, 0.35 if aw else 0.0)
	_wheel_mat.set_shader_parameter("glow", _glow)
	_spool_mat.set_shader_parameter("glow", 0.5 if aw else 0.0)
	# 背后网盘：立着朝后、慢转（荡丝中转快）；张开一下的时候先胀到 4 倍再收
	var spin := _t * (2.4 if form else 0.5)
	var open := 1.0 + 3.0 * maxf(_glow - 0.5, 0.0) * 2.0 * (1.0 - grow * 0.0)
	var wr := (WHEEL_AW if aw else WHEEL) * hy * maxf(grow, 0.02) * minf(open, 4.0)
	var bc := _back()
	var b := Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.BACK, spin)
	_wheel.visible = vis
	_wheel.global_transform = Transform3D(b.scaled(Vector3(wr, wr, wr * 0.6)), bc)
	# 荡丝次数：网盘外圈三颗小网心
	for i in 3:
		var d := _dots[i] as MeshInstance3D
		var a := PI * 0.5 + (float(i) - 1.0) * 0.55
		var p := bc + (side * cos(a) + Vector3.UP * sin(a)) * (wr + 0.12 * hy)
		d.visible = vis and i < _swings and grow > 0.5
		if d.visible:
			TyFx.place(d, p + fwd * 0.05, p - fwd * 0.05, 0.13 * hy)
	# 双腕丝轮 + 垂下来的丝
	for i in 2:
		var h := _hand(i)
		var sp := _spools[i] as MeshInstance3D
		var hp := h.global_position if h != null else hero.global_position + Vector3.UP * 0.6 * hy + side * (0.3 if i == 1 else -0.3)
		var out := side * (0.12 if i == 1 else -0.12) * hy
		var sc := SPOOL * hy * maxf(grow, 0.02)
		sp.visible = vis
		sp.global_transform = Transform3D(Basis(Vector3.UP, _t * 3.0 * (1.0 if i == 0 else -1.0)).scaled(Vector3(sc * 0.8, sc, sc * 0.8)), hp + out + Vector3.UP * 0.04 * hy)
		for k in 2:
			var dg := _dangles[i * 2 + k] as MeshInstance3D
			if form or not vis or grow < 0.5:
				dg.visible = false
				continue
			var sway := Vector3(sin(_t * 2.1 + float(i * 2 + k) * 1.7), 0.0, cos(_t * 1.7 + float(k) * 2.3)) * 0.22 * hy
			var top := hp + out + side * (0.05 * (float(k) - 0.5)) * hy
			TyFx.place(dg, top, top + Vector3.DOWN * DANGLE * hy * (0.85 + 0.15 * float(k)) + sway, 0.045 * hy)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_method(_fade_all, 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func _fade_all(x: float) -> void:
	for m: ShaderMaterial in [_wheel_mat, _spool_mat, _dangle_mat]:
		TyFx.set_fade(m, x)
