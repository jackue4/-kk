extends Node3D
## 金刚佛掌 Z「金刚擒拿手」（第二版，2026-11-30 晚）：人身后上方撕开一道空间裂口，一条巨大的金刚手臂从里面伸出去抓人 ——
## 一节节青铜臂铠（金箍发光）连成整条胳膊，节与节之间是一颗放大的念珠当关节（身上的念珠收起来、「串成」这条胳膊），末端一只金刚巨掌；
## 手臂沿路是实的，从裂口一直连到手上，看得见有多长。
## （第三轮截图：臂骨是一长串念珠、只在前臂套四节铠的时候，从镜头里看像一根金色的钻头 —— 改成铠为主、念珠只做关节）
##   伸（reaching）：reach_t 秒里手从裂口伸到目标（人同时瞬身扑过去：机制同第一版，投技判定在 kit）
##   抓中（catch）：张开的掌换成握紧的金刚拳，拳从头顶揪住人、跟着人走
##   砸（slam）：拳往下一掼砸到地上（坑 / 放射裂纹 / 空间波动由 kit 的 _slam_fx 放），随后手臂缩回裂口、裂口合上
##   抓空（whiff）：手捏空成拳、顿一下，整条胳膊碎成念珠哗啦啦掉下去、淡掉
## 本机 local = true；联机那边同样的节点（remote_fx 的 FX_ARM 建、FX_CATCH / FX_SLAM 找最近的一条接着演，过时没抓到就当抓空）。
## 只画、不判伤害。故意不写 class_name：用 preload 引用。

const FzFx := preload("res://scripts/inherit/fozhang/fz_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Sfx := preload("res://scripts/sfx.gd")

const GROUP := "fz2_arm"
const SEG_LEN := 2.3            # 一节臂铠多长（米；复审：1.5 一节、节节一样 = 蜈蚣，加长、少几节，读得出「一条胳膊」）
const SEG_MAX := 12

var root_pos := Vector3.ZERO     # 裂口
var root_fn := Callable()        # 法相中：臂根跟着法相的手（() -> Vector3）
var aim := Vector3.ZERO          # 伸向哪（没目标时）
var target: Node3D = null
var reach_t := 0.2
var aw := false
var local := true
var hand_h := 2.6                # 巨掌多长（米）

var _wr: WeakRef = null
var _state := 0                  # 0 伸 · 1 抓着 · 2 砸 · 3 缩回 · 4 碎 · 5 没了
var _t := 0.0
var _hand := Vector3.ZERO
var _hd := Vector3.FORWARD
var _slam_to := Vector3.ZERO
var _beads: MultiMeshInstance3D = null
var _bmat: ShaderMaterial = null
var _segs: MultiMeshInstance3D = null
var _smat: ShaderMaterial = null
var _open: Node3D = null
var _fist: Node3D = null
var _rift: MeshInstance3D = null
var _rmat: ShaderMaterial = null
var _rift_k := 0.0
var _fall: Array = []            # 碎的时候每颗念珠：[位置, 速度]
var _fade := 1.0
var _rel := 0.0                  # 缩回的进度
var _hk := 0.3                   # 手现在是 hand_h 的几成：从裂口里钻出来时小、伸到头才是整只（复审：一出来就是 4 米的整只掌，手腕往镜头那边折，头两帧右半屏一块黑）


func _ready() -> void:
	add_to_group(GROUP)
	_wr = weakref(target) if target != null else null
	if root_fn.is_valid():
		var rp: Variant = root_fn.call()
		if rp is Vector3:
			root_pos = rp
	global_position = root_pos
	_hand = root_pos
	var p := FzFx.pal(aw)
	# 空间裂口：竖着、正对去向（从身后的镜头看是一道张开的椭圆缝）
	_rmat = FzFx.fx_mat(4, aw, 1.0)
	_rmat.set_shader_parameter("aspect", 0.42)
	_rmat.set_shader_parameter("reveal", 0.02)
	_rift = MeshInstance3D.new()
	_rift.mesh = FzFx.quad()
	_rift.material_override = _rmat
	_rift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rift)
	_rift.top_level = true
	var dir := (_aim_pos() - root_pos)
	_hd = dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
	_place_rift()
	if not Vfx.lite:
		Vfx.space_crack(root_pos, p["fx"], 1.6, 3, 0.4, 0.3)
	else:
		Vfx.space_ring(root_pos, 1.6, p["fx"], 0.35, 0.05)
	CgFx.ring_warp(root_pos, _hd, 2.2, p["fx"], 0.35, 0.07)
	# 臂骨：一串放大的念珠
	_bmat = FzFx.half_mat(aw, "bead", 0.03)
	_beads = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FzFx.bead_mesh()
	mm.instance_count = SEG_MAX + 1
	mm.visible_instance_count = 0
	_beads.multimesh = mm
	_beads.material_override = _bmat
	_beads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beads.extra_cull_margin = 30.0
	add_child(_beads)
	_beads.top_level = true
	_beads.global_transform = Transform3D.IDENTITY
	# 一节节臂铠（一个 MultiMesh 画完）
	_smat = FzFx.half_mat(aw, "armor", 0.035)
	_segs = MultiMeshInstance3D.new()
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.mesh = FzFx.arm_seg_mesh()
	sm.instance_count = SEG_MAX
	sm.visible_instance_count = 0
	_segs.multimesh = sm
	_segs.material_override = _smat
	_segs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_segs.extra_cull_margin = 30.0
	add_child(_segs)
	_segs.top_level = true
	_segs.global_transform = Transform3D.IDENTITY
	_open = FzFx.palm_node(hand_h, aw)
	_open.reparent(self)
	_fist = FzFx.palm_node(hand_h * 0.95, aw, true)
	_fist.reparent(self)
	_fist.visible = false
	# 2026-12-01「都改成幽灵佛掌」：臂铠一节节 / 念珠关节（实体件）不画，裂口里伸出去的只有一只幽灵巨掌，身后一路留掌影
	_segs.visible = false
	_beads.visible = false
	Sfx.play("whoosh_fist", -3.0, 0.6)


func _place_rift() -> void:
	if not is_instance_valid(_rift):
		return
	var z := _hd
	var up := Vector3.UP - z * z.dot(Vector3.UP)
	up = up.normalized() if up.length_squared() > 1e-4 else Vector3.UP
	var x := up.cross(z).normalized()
	_rift.global_transform = Transform3D(Basis(x * 1.7, up * 2.7, z), root_pos)


func _aim_pos() -> Vector3:
	var t: Variant = _wr.get_ref() if _wr != null else null
	if t != null and is_instance_valid(t) and (t as Node3D).is_inside_tree():
		return Proj.aim_of(t as Node3D)
	return aim


func catch_target(t: Node3D) -> void:
	if _state > 1:
		return
	if t != null:
		_wr = weakref(t)
	_state = 1
	_t = 0.0
	_open.visible = false
	_fist.visible = true
	var p := FzFx.pal(aw)
	Vfx.shockwave(_hand, _hd, p["hot"], 1.3)
	CgFx.ring_warp(_hand, _hd, 2.4, p["fx"], 0.35, 0.07)
	FzFx.palm_pulse(_fist, 0.6, 0.25)


## 联机：在 pos 抓住了（没有那个人的节点，拳就停在那儿）
func catch_at(pos: Vector3) -> void:
	if _state > 1:
		return
	_wr = null
	aim = pos
	catch_target(null)


func slam(at: Vector3) -> void:
	if _state >= 2:
		return
	_state = 2
	_t = 0.0
	_slam_to = at


func whiff() -> void:
	if _state >= 2:
		return
	_open.visible = false
	_fist.visible = true
	_state = 4
	_t = 0.0
	var mm := _beads.multimesh
	_fall.clear()
	for i in mm.visible_instance_count:
		var xf := mm.get_instance_transform(i)
		_fall.append([xf.origin, Vector3(randf_range(-3.0, 3.0), randf_range(1.0, 5.0), randf_range(-3.0, 3.0)), xf.basis.get_scale().x])
	var p := FzFx.pal(aw)
	CgFx.needles(_hand, Vector3.UP, 1, p["fx"], aw, 2.6, 0.4, 0.08, 16)
	Sfx.play("ice_shatter", -8.0, 0.7)


func state() -> int:
	return _state


var _ghost_at := Vector3.INF


## 伸出去的一路留一枚掌影（0.18 秒淡掉）：从裂口到手连成一条「掌影隧道」，读得出伸了多远
func _ghost() -> void:
	if not FzFx.ok() or (Vfx.lite and randf() < 0.4):
		return
	var hh := hand_h * _hk
	var g := FzFx.ghost_palm(hh * 0.72, aw, 0.55)
	FzFx._ghost_set(g, FzFx.ghost_basis(-_hd, Vector3.UP), _hand)
	var m := g.get_meta("mat") as ShaderMaterial
	var tw := g.create_tween()
	tw.tween_method(func(a: float) -> void: m.set_shader_parameter("alpha", a), 0.55, 0.0, 0.18)
	tw.tween_callback(g.queue_free)


func _process(dt: float) -> void:
	_t += dt
	if root_fn.is_valid():
		var rp: Variant = root_fn.call()
		if rp is Vector3:
			root_pos = rp
	var tgt := _aim_pos()
	match _state:
		0:
			var u := clampf(_t / maxf(reach_t, 0.05), 0.0, 1.0)
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			var mid := root_pos.lerp(tgt, 0.5) + Vector3.UP * 1.5
			_hand = _bez(root_pos, mid, tgt, e)
			_hk = 0.3 + 0.7 * e
			var dd := tgt - _hand
			if dd.length_squared() > 0.05:
				_hd = dd.normalized()
			if _hand.distance_to(_ghost_at) > hand_h * 0.45:
				_ghost_at = _hand
				_ghost()
			if not local and _t > reach_t + 0.3:
				whiff()      # 联机：过时没等到「抓住」= 抓空
		1:
			_hk = 1.0
			_hand = tgt + Vector3.UP * (0.7 + hand_h * 0.22)      # 拳从头顶整个罩住人（拳大了，抬一点别把人全埋进去）
		2:
			var u2 := clampf(_t / 0.1, 0.0, 1.0)
			_hand = _hand.lerp(_slam_to + Vector3.UP * 0.6, u2 * u2)
			if _t >= 0.22:
				_state = 3
				_t = 0.0
		3:
			_rel = clampf(_t / 0.32, 0.0, 1.0)
			_hand = _hand.lerp(root_pos, 1.0 - exp(-dt * 9.0))
			if _rel >= 1.0:
				_close()
		4:
			_crumble(dt)
			return
		_:
			return
	_rift_k = move_toward(_rift_k, 0.0 if _state == 3 and _rel > 0.6 else 1.0, dt / 0.12)
	_rmat.set_shader_parameter("reveal", maxf(_rift_k, 0.02))
	_place_rift()
	_pose_arm()


static func _bez(a: Vector3, b: Vector3, c: Vector3, u: float) -> Vector3:
	return a.lerp(b, u).lerp(b.lerp(c, u), u)


## 摆臂：臂根 → 腕的弧线上排一节节臂铠（越近手越粗），节间一颗念珠当关节；末端的掌 / 拳
func _pose_arm() -> void:
	var hb := FzFx.push_basis(Vector3(_hd.x, _hd.y - 0.45, _hd.z).normalized())
	var hh := hand_h * (_hk if _state == 0 else 1.0)
	var wrist := _hand - _hd * hh * 0.45
	if _state == 0 and wrist.distance_to(_hand) > _hand.distance_to(root_pos):
		wrist = root_pos.lerp(_hand, 0.15)      # 刚钻出来还没伸远：腕别折回裂口后面（那边就是镜头）
	var span := wrist - root_pos
	var ln := span.length()
	var mid := root_pos.lerp(wrist, 0.5) + Vector3.UP * minf(ln * 0.12, 2.2) * (1.0 - _rel)
	var n := clampi(int(ceil(ln / SEG_LEN)), 1 if ln > 0.6 else 0, SEG_MAX)
	var sm := _segs.multimesh
	var mm := _beads.multimesh
	sm.visible_instance_count = n
	mm.visible_instance_count = n + 1 if n > 0 else 0
	var shrink := 1.0 - _rel * 0.55
	for i in n:
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var a := _bez(root_pos, mid, wrist, u0)
		var b := _bez(root_pos, mid, wrist, u1)
		var dv := b - a
		var z := dv.normalized() if dv.length_squared() > 1e-6 else _hd
		var up := Vector3.UP - z * z.dot(Vector3.UP)
		up = up.normalized() if up.length_squared() > 1e-4 else Vector3.RIGHT
		var thick := lerpf(1.05, 1.5, (u0 + u1) * 0.5) * shrink
		var sl := maxf(dv.length() - thick * 0.35, 0.05)      # 节与节之间留一点缝给念珠关节
		sm.set_instance_transform(i, Transform3D(Basis(up.cross(z).normalized() * thick, up * thick, z * sl), (a + b) * 0.5))
	for i in (n + 1 if n > 0 else 0):
		var u := float(i) / float(n)
		var p := _bez(root_pos, mid, wrist, u)
		var bsz := lerpf(0.85, 1.25, u) * shrink
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 0.7).scaled(Vector3.ONE * bsz), p))
	if _open.visible:
		FzFx.palm_place(_open, _hand, hb, hh)
	if _fist.visible:
		var fb := FzFx.down_basis(_hd)
		FzFx.palm_place(_fist, _hand, Basis(fb.x, fb.z, -fb.y) if _state >= 2 else fb, hh * 0.8)


## 手臂缩回去、裂口合上
func _close() -> void:
	_state = 5
	var p := FzFx.pal(aw)
	Vfx.space_ring(root_pos, 1.8, p["fx"], 0.3, 0.04)
	queue_free()


## 碎成念珠：一颗颗往下掉、缩小；臂铠和拳抖动淡掉；裂口合上
func _crumble(dt: float) -> void:
	_fade = maxf(_fade - dt / 0.6, 0.0)
	FzFx.set_fade(_smat, _fade)
	FzFx.palm_fade(_fist, _fade)
	var sm := _segs.multimesh
	for j in sm.visible_instance_count:
		var sx := sm.get_instance_transform(j)
		sm.set_instance_transform(j, Transform3D(sx.basis, sx.origin + Vector3.DOWN * dt * (2.0 + 9.0 * (1.0 - _fade))))
	var mm := _beads.multimesh
	for i in _fall.size():
		var e: Array = _fall[i]
		var v: Vector3 = e[1]
		v.y -= 22.0 * dt
		e[1] = v
		e[0] = (e[0] as Vector3) + v * dt
		mm.set_instance_transform(i, Transform3D(Basis(Vector3(1, 1, 0).normalized(), _t * 6.0 + float(i)).scaled(Vector3.ONE * float(e[2]) * maxf(_fade, 0.001)), e[0]))
	_rift_k = move_toward(_rift_k, 0.0, dt / 0.2)
	_rmat.set_shader_parameter("reveal", maxf(_rift_k, 0.02))
	_rmat.set_shader_parameter("alpha", _rift_k)
	if _fade <= 0.0:
		queue_free()


## 联机：找离 pos 最近、还在伸 / 抓着的那条远端手臂
static func remote_near(tree: SceneTree, pos: Vector3, max_state: int) -> Node3D:
	var best: Node3D = null
	var bd := 14.0
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("local")) or int(n.call("state")) > max_state:
			continue
		var h: Vector3 = n.get("_hand")
		var dd := h.distance_to(pos)
		if dd < bd:
			bd = dd
			best = n as Node3D
	return best
