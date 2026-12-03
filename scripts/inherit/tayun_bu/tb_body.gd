extends Node3D
## 踏云步（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 TbBody），本机和联机木偶同一套：
##   · 脚下两朵云：每只脚底一朵 0.5 米的小积云（顶面贴着鞋底），空中更亮；走 / 飞得快时拖出小云团
##   · 腰后祥云纹：一块 0.6 米的卷云纹（白 + 杏边 + 墨线，觉醒紫霞 0.9 米），立着朝后（跟随镜头在身后，正对它）；每踏一下转 120°
##   · 云势：祥云纹外一圈三道弧，亮几道 = 几层（set_mom）
##   · 踏数：右脚踝一圈三颗小云珠（0.2 米），还剩几踏亮几颗（set_steps）
##   · 形态（第 17 位 = 踏云中）：脚下云鼓亮一点（set_form）
## 故意不写 class_name。

const TbFx := preload("res://scripts/inherit/tayun_bu/tb_fx.gd")

const NODE_NAME := "TbBody"
const FOOT_R := 0.34          # 脚下云 0.7 米宽（DESIGN 写 0.45，Q 版小人脚下看着像白鞋，放大一圈）
const SEAL := 0.85            # 祥云纹（DESIGN 0.6 → 0.85：白头发前面要读得出）
const SEAL_AW := 1.15
const BEAD := 0.22

var hero: Node3D = null
var aw := false
var form := false
var _feet: Array = []         # MeshInstance3D × 2（top_level）
var _foot_mat: ShaderMaterial = null
var _seal: MeshInstance3D = null
var _seal_mat: ShaderMaterial = null
var _segs: Array = []
var _seg_mats: Array = []
var _beads: Array = []
var _bead_mat: ShaderMaterial = null
var _steps := 3
var _mom := 0
var _spin := 0.0
var _spin_to := 0.0
var _t := 0.0
var _born := 0.0
var _dying := false
var _trail_t := 0.0
var _last_feet: Array = [Vector3.INF, Vector3.INF]
var _foot_glow := 0.0
var _seal_glow := 0.0


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/tayun_bu/tb_body.gd") as GDScript).new()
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
	_foot_mat = TbFx.cloud_mat(aw, 0.03, FOOT_R)
	_foot_mat.set_shader_parameter("rim_k", 1.3)
	for i in 2:
		var mi := TbFx.mesh_node(TbFx.cloud_mesh(), _foot_mat, self)
		mi.name = "TbFoot%d" % i
		mi.top_level = true
		mi.scale = Vector3.ONE * 0.01
		_feet.append(mi)
	_seal_mat = TbFx.cloud_mat(aw, 0.035, SEAL)
	_seal_mat.set_shader_parameter("rim_k", 1.4)
	_seal = TbFx.mesh_node(TbFx.seal_mesh(), _seal_mat, self)
	_seal.name = "TbSeal"
	_seal.top_level = true
	for i in 3:
		var m := TbFx.cloud_mat(aw, 0.02, SEAL)
		var s := TbFx.mesh_node(TbFx.seg_mesh(), m, self)
		s.name = "TbSeg%d" % i
		s.top_level = true
		_segs.append(s)
		_seg_mats.append(m)
	_bead_mat = TbFx.cloud_mat(aw, 0.02, BEAD)
	for i in 3:
		var b := TbFx.mesh_node(TbFx.chunk_mesh(), _bead_mat, self)
		b.name = "TbBead%d" % i
		b.top_level = true
		b.scale = Vector3.ONE * 0.01
		_beads.append(b)
	set_mom(0)


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	for m: ShaderMaterial in [_foot_mat, _seal_mat, _bead_mat]:
		TbFx.apply_pal(m, on)
	for m: ShaderMaterial in _seg_mats:
		TbFx.apply_pal(m, on)
	if was != on:
		burst()


func set_form(on: bool) -> void:
	form = on


func set_steps(n: int) -> void:
	_steps = clampi(n, 0, 3)


func set_mom(n: int) -> void:
	_mom = clampi(n, 0, 3)
	for i in _seg_mats.size():
		(_seg_mats[i] as ShaderMaterial).set_shader_parameter("lit", 0.85 if i < _mom else 0.0)


## 踏一下：祥云纹转 120°、脚下云鼓亮一下
func spin() -> void:
	_spin_to += TAU / 3.0
	_foot_glow = 1.0


func burst() -> void:
	_spin_to += TAU
	_seal_glow = 1.0
	if is_instance_valid(hero):
		TbFx.burst(hero.global_position + Vector3.UP * 0.3, aw, 0.9, 6, 0.3)


func steps_shown() -> int:
	var n := 0
	for b: MeshInstance3D in _beads:
		if b.visible and b.scale.x > BEAD * 0.4:
			n += 1
	return n


func mom_shown() -> int:
	return _mom


## 腰后（祥云纹的圆心）
func _back() -> Vector3:
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	var fwd := TbFx.facing_of(hero)
	var c := (up.global_position if up != null else hero.global_position + Vector3.UP * 0.65 * hy) + Vector3.UP * 0.12 * hy
	return c - fwd * 0.46 * hy


func _foot(i: int) -> Vector3:
	var f := hero.get("foot_l" if i == 0 else "foot_r") as Node3D
	if f == null:
		return hero.global_position + Vector3(0.18 * (1.0 if i == 1 else -1.0), 0.0, 0.0)
	return f.global_position


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.4, 1.0)
	var vis := hero.is_visible_in_tree()
	var hy := hero.global_basis.y.length()
	var fwd := TbFx.facing_of(hero)
	var grow := _born * _born * (3.0 - 2.0 * _born)
	# 脚下两朵云：顶面贴着脚底（脚节点在脚踝，往下 0.12）
	_foot_glow = maxf(_foot_glow - dt * 3.0, 0.32 if form else 0.0)
	_foot_mat.set_shader_parameter("glow", _foot_glow)
	var moving := false
	for i in 2:
		var mi := _feet[i] as MeshInstance3D
		var fp := _foot(i)
		var p := fp + Vector3.DOWN * 0.06 * hy
		mi.visible = vis
		var wob := 1.0 + 0.06 * sin(_t * 5.0 + float(i) * 1.7)
		mi.global_transform = Transform3D(Basis(Vector3.UP, _t * 0.6 + float(i) * 1.3).scaled(Vector3(wob, 1.0, wob) * FOOT_R * hy * maxf(grow, 0.02)), p)
		var last: Vector3 = _last_feet[i]
		if last != Vector3.INF and fp.distance_to(last) / maxf(dt, 1e-3) > 6.0:
			moving = true
		_last_feet[i] = fp
	# 走 / 飞得快：脚下拖出小云团
	_trail_t -= dt
	if (moving or form) and vis and _trail_t <= 0.0 and not _dying:
		# 走 / 飞得快：脚下拖出小云团；踏云中（空中）就算不动，脚下也慢慢往下掉几缕云丝
		_trail_t = (0.22 if Vfx.lite else 0.14) if moving else (0.4 if Vfx.lite else 0.26)
		TbFx.puff(_foot(int(_t * 7.0) % 2) + Vector3.DOWN * 0.18 * hy, aw, 0.3 if moving else 0.24, 0.45)
	# 祥云纹：立着朝后、绕自己的中心转（踏一下转 120°）
	_spin = lerpf(_spin, _spin_to, 1.0 - exp(-10.0 * dt))
	var sk := (SEAL_AW if aw else SEAL) * hy * maxf(grow, 0.02)
	var bc := _back()
	var b := Basis.looking_at(fwd, Vector3.UP)
	var bs := b * Basis(Vector3.BACK, _spin + sin(_t * 1.1) * 0.08)
	_seal.visible = vis
	_seal.global_transform = Transform3D(bs.scaled(Vector3.ONE * sk), bc)
	_seal_glow = maxf(_seal_glow - dt * 2.5, 0.0)
	_seal_mat.set_shader_parameter("glow", _seal_glow)
	for i in 3:
		var s := _segs[i] as MeshInstance3D
		s.visible = vis
		s.global_transform = Transform3D((b * Basis(Vector3.BACK, TAU * float(i) / 3.0 + _spin * 0.25)).scaled(Vector3.ONE * sk), bc - fwd * 0.01)
	# 踏数：右脚踝一圈三颗小云珠
	var ank := _foot(1) + Vector3.UP * 0.12 * hy
	for i in 3:
		var bd := _beads[i] as MeshInstance3D
		var a := _t * 2.4 + TAU * float(i) / 3.0
		var want := BEAD * hy * grow if i < _steps else 0.0
		var cur := bd.scale.x
		var sz := move_toward(cur, want, dt * 1.6)
		bd.visible = vis and sz > 0.01
		bd.global_transform = Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * maxf(sz, 0.001)), ank + Vector3(cos(a), 0.0, sin(a)) * 0.24 * hy)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if fade <= 0.0:
		queue_free()
		return
	burst()
	var tw := create_tween()
	tw.tween_method(_fade_all, 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func _fade_all(x: float) -> void:
	for m: ShaderMaterial in [_foot_mat, _seal_mat, _bead_mat]:
		TbFx.set_fade(m, x)
	for m2: ShaderMaterial in _seg_mats:
		TbFx.set_fade(m2, x)
