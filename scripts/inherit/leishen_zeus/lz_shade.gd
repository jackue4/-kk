extends Node3D
## 上古传承「雷神宙斯」的雷影（2026-12-07 第二版外观；方向 _tasks/inherit/leishen_zeus/ART_DIRECTION.md，照 ref1 里人物的处理）：
## 闪现时留在原地的那个「自己」。只管样子，联动 / 判定在 kit。
## 画法：把出发那一刻的姿势烘成静止的人 →
##   · 身体 = 近黑的去色剪影（shaders/lzn_body.gdshader mode 0）：掠射的面泛一点冷白，身上隔一会儿窜过几道细电丝；
##   · 轮廓 = 同一个网格撑大一圈、深度往后推的白边（mode 1）+ 左右各错开一点的红 / 蓝色散边（mode 2；手机档不画）；
##   · 背光 = 身后垫一团柔光（深度后推，只从剪影外面露出来：暗背景上是辉光，亮背景上是一圈薄霭）+ 脚下一小片贴地的白光；
##   · 被用到前（flash）整个人烧成白、背光鼓亮；cast = 身上的细电往右手汇、手心亮起一团光 → 射出去一道 → 消散；
##   · 消失 = 从脚往头化掉（噪声定先后、边沿白热、柔边），原地升起一蓬光屑和一缕灰烟。不是硬边剥落。
## 用法（接口和第一版一样）：
##   var sh := LzShade.make(player.visual, Transform3D(Basis(Vector3.UP, 朝向角), 脚底), aw, 2.0)
##       src_visual = 被拍的那个人的模型根（本机 player.visual / 联机木偶 hero 都行）；at = 影子立在哪（原点 = 脚底，basis 只取朝向）
##       只在 make 的这一帧烘一次骨骼（别每帧造）；上限个数由 kit 管（≤ 3，手机 2）。
##   sh.flash(sec)                          # 预闪：整个人烧白（被联动技点到名 / 要引爆之前的预告）
##   sh.cast(to, on_shot := Callable(), gather := 0.18, bolt := true)
##                                          # 电往右手汇 gather 秒 → 从手里射出去一道 → 随后消散。射出那一帧 shot(from, to) 信号 + 回调（可收一个参数 = 手的位置）
##   sh.fade()                              # 现在就消散（FADE_SEC 秒）；不调的话 life 到了自己散
##   读：hand_pos() · center() · feet() · left()（还剩几秒）· pillar（是不是雷柱）  信号：shot(from, to) · gone
## 拍不了人形的时候（化遁光 _morph > 0.3 / 模型藏着 / headless）改立一道人形高度的光柱，接口一样。body_root 的压扁缩放在拷贝时除掉。
## 着色器：身体三种用法 lzn_body；其余的光全是 lz_spear.gd 的公用件（lzn_light）。故意不写 class_name。

const Sp := preload("res://scripts/inherit/leishen_zeus/lz_spear.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const SHB := preload("res://shaders/lzn_body.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/leishen_zeus/lz_shade.gd"
const FADE_SEC := 0.42
const MAX_MESH := 28

signal shot(from: Vector3, to: Vector3)
signal gone

var aw := false
var pillar := false

var _life := 2.0
var _age := 0.0
var _mats: Array = []              # 身体 / 白边 / 红边 / 蓝边
var _parts: Array = []
var _h := 1.55
var _r := 0.3
var _hand := Vector3(0.3, 0.8, -0.12)
var _fading := false
var _fade := 1.0
var _flash_t := 0.0
var _flash_v := 0.0
var _arc_t := 0.12
var _cast_t := -1.0
var _cast_len := 0.18
var _cast_to := Vector3.ZERO
var _cast_cb := Callable()
var _cast_bolt := true
var _gather_t := 0.0
var _after := -1.0
var _bolts: Array = []
var _bolt_t := 0.0
var _dead := false
var _seed := 0.0
var _back: MeshInstance3D = null    # 身后的背光
var _gnd: MeshInstance3D = null     # 脚下的贴地白光
var _handc: MeshInstance3D = null   # 汇电时手心的光
var _col: MeshInstance3D = null     # 光柱（拍不了人形时）


static func make(src_visual: Node3D, at: Transform3D, aw_on := false, life := 2.0) -> Node3D:
	var root: Node = Vfx.root
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return null
	var me: Node3D = (load(PATH) as GDScript).new()
	me.set("aw", aw_on)
	me.set("_life", maxf(life, FADE_SEC + 0.05))
	me.add_to_group(Sp.GROUP)
	root.add_child(me)
	me.global_transform = Transform3D(at.basis.orthonormalized(), at.origin)
	me.call("_bake", src_visual)
	return me


func hand_pos() -> Vector3:
	return to_global(_hand) if is_inside_tree() else global_position


func center() -> Vector3:
	return global_position + Vector3.UP * _h * 0.55


func feet() -> Vector3:
	return global_position


func left() -> float:
	return maxf(_life, 0.0)


# ---------------------------------------------------------------- 烘

func _bake(src: Node3D) -> void:
	_seed = randf() * 9.0
	var ok := src != null and is_instance_valid(src) and src.is_inside_tree() and src.is_visible_in_tree() and DisplayServer.get_name() != "headless"
	if ok:
		var own := Sp.base_of(src)
		var mv: Variant = own.get("_morph")
		if (mv is float or mv is int) and float(mv) > 0.3:
			ok = false
	var n := _copy(src) if ok else 0
	pillar = n == 0
	if pillar:
		_build_pillar()
	_build_aura()
	# 刚立起来的那一下：先是一个白的人，再沉成剪影
	_flash_t = 0.07
	_flash_v = 1.0
	_push()


func _mk(mode: int, prio: int, o: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHB
	m.render_priority = prio
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("noise_tex", Sp.NOISE)
	m.set_shader_parameter("seed", _seed)
	m.set_shader_parameter("feet_y", global_position.y)
	for k: String in o:
		m.set_shader_parameter(k, o[k])
	return m


func _copy(src: Node3D) -> int:
	var inv := src.global_transform.affine_inverse()
	var own := Sp.base_of(src)
	var br: Node3D = null
	var brv: Variant = own.get("body_root")
	if brv is Node3D and is_instance_valid(brv):
		br = brv
	# 画的先后靠 render_priority：色散边最先（最靠后）→ 白边 → 身体盖在最上面。几块网格之间也不会互相露边
	var body := _mk(0, 0, {"rim_k": 0.85})
	var hull := _mk(1, -1, {"hull": 0.017, "push": 0.14})
	body.next_pass = hull
	_mats = [body, hull]
	if not Vfx.lite:
		var fl := _mk(2, -2, {"hull": 0.008, "shift": -0.022, "push": 0.26})
		var fr := _mk(2, -2, {"hull": 0.008, "shift": 0.022, "push": 0.26})
		hull.next_pass = fl
		fl.next_pass = fr
		_mats.append(fl)
		_mats.append(fr)
	_pal()
	var box := AABB()
	var first := true
	var n := 0
	for nd: Node in src.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.has_meta("shenshi_ghost") or mi.has_meta("lz_part") or mi.has_meta("bd_part") or mi.has_meta("fd_part"):
			continue
		if mi.top_level or mi.mesh.get_surface_count() == 0:
			continue
		var anc: Node = mi.get_parent()
		var hid := false
		while anc != null and anc != src:
			if anc is Node3D and not (anc as Node3D).visible:
				hid = true
				break
			anc = anc.get_parent()
		if hid:
			continue
		var m: Mesh = mi.mesh
		if mi.skin != null:
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				m = baked
		var rel := inv * mi.global_transform
		if br != null and br.is_ancestor_of(mi) and not br.is_ancestor_of(src) and br != src:
			# 身体被压扁 / 拉长（化遁光的过渡、受击形变）：只留它的转动，缩放除掉
			var b_rel := inv * br.global_transform
			rel = Transform3D(b_rel.basis.orthonormalized(), b_rel.origin) * (br.global_transform.affine_inverse() * mi.global_transform)
		var c := MeshInstance3D.new()
		c.mesh = m
		c.material_override = body
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.set_meta("lz_part", true)
		c.extra_cull_margin = 0.5
		add_child(c)
		c.transform = rel
		_parts.append(c)
		var bb := rel * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		n += 1
		if n >= MAX_MESH:
			break
	if n > 0:
		_h = clampf(box.position.y + box.size.y, 0.8, 4.0)
		_r = clampf(maxf(box.size.x, box.size.z) * 0.36, 0.2, 1.2)
		_hand = Vector3(_r * 0.95, _h * 0.52, -_r * 0.5)
		var hero: Variant = own.get("hero")
		if not (hero is Node3D):
			hero = src
		if hero is Node3D and is_instance_valid(hero):
			var hr: Variant = (hero as Node3D).get("hand_r")
			if hr is Node3D and is_instance_valid(hr) and (hr as Node3D).is_inside_tree():
				var hp: Vector3 = inv * (hr as Node3D).global_position
				if hp.length() < _h * 1.5:
					_hand = hp
		for mm: ShaderMaterial in _mats:
			mm.set_shader_parameter("height", _h)
	return n


func _pal() -> void:
	if _mats.is_empty():
		return
	for mm: ShaderMaterial in _mats:
		mm.set_shader_parameter("col_dark", P.dark(aw))
		mm.set_shader_parameter("col_rim", P.core(aw))
		mm.set_shader_parameter("col_glow", P.glow(aw))
	if _mats.size() >= 4:
		(_mats[2] as ShaderMaterial).set_shader_parameter("col_glow", P.fr_l(aw))
		(_mats[3] as ShaderMaterial).set_shader_parameter("col_glow", P.fr_r(aw))


## 背光 + 脚下的贴地白光（人形 / 光柱都有）
func _build_aura() -> void:
	_back = Sp._mi(Sp.quad(), Sp.shared_mat("backglow", aw, {"shape": 1, "kind": 1, "core_w": 0.0, "glow_k": 0.62, "shade": 0.5, "push": 0.9}), self)
	_back.position = Vector3(0.0, _h * 0.56, 0.0)
	_back.scale = Vector3(_h * 0.95 + _r * 2.0, _h * 2.1, 1.0)
	_back.extra_cull_margin = _h
	_back.set_instance_shader_parameter("fade", 0.0)
	_gnd = Sp._mi(Sp.quad(), Sp.shared_mat("gglow", aw, {"shape": 2, "kind": 1, "core_w": 0.0, "glow_k": 0.6, "shade": 0.32}), self)
	_gnd.position = Vector3(0.0, 0.04, 0.0)
	_gnd.rotation.x = -PI * 0.5
	_gnd.scale = Vector3.ONE * (_r * 8.0 + 0.8)
	_gnd.set_instance_shader_parameter("fade", 0.0)


## 光柱：一道人那么高的竖光（芯 + 柔光晕）+ 两道缠着它的细电，隔一会儿换形状
func _build_pillar() -> void:
	_h = 1.7
	_r = 0.3
	_hand = Vector3(0.25, 1.0, -0.2)
	var m := Sp.light_mat(aw, {"width": 0.3, "core_w": 0.16, "glow_k": 0.8, "shade": 0.6, "fringe": 0.3, "flow": 0.9, "noise_k": 0.4, "noise_scale": 1.4, "px_min": 2.0})
	_col = Sp._mi(Sp.line_mesh(0), m, self)
	_col.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP * _h), Vector3(0.0, 0.02, 0.0))
	_col.extra_cull_margin = 1.0
	_col.set_instance_shader_parameter("seed", _seed)
	for i in 2:
		var top := global_position + Vector3.UP * _h
		var a := Sp.arc(self, global_position + Vector3.UP * 0.03, top, 0.03 if i == 0 else 0.018, aw, -1.0, 0.12 if i == 0 else 0.26, 1, false)
		if a != null:
			_bolts.append(a)


func _pillar_shape() -> void:
	for i in _bolts.size():
		var a: Variant = _bolts[i]
		if a != null and is_instance_valid(a):
			var k := 1.5 if _flash_t > 0.0 else 1.0
			Sp.arc_place(a as MeshInstance3D, global_position + Vector3.UP * 0.03, global_position + Vector3.UP * _h, (0.12 if i == 0 else 0.26) * k)


# ---------------------------------------------------------------- 动作

func flash(sec := 0.12) -> void:
	if _dead:
		return
	_flash_t = maxf(_flash_t, sec)
	if is_inside_tree() and Sp._root_ok():
		Sp.star(Vfx.root, center() + Vector3.UP * _h * 0.12, _h * 1.3, aw, 0.9, maxf(sec, 0.14) + 0.06)
		Sp.ground_bloom(Vfx.root, feet(), _r * 2.0 + 0.55, aw, 0.85, maxf(sec, 0.14) + 0.3)      # 脚下一摊压得很低的过曝白光（ref1）
		if not Vfx.lite:
			_spark(2)


## 电往手上汇 gather 秒 → 射向 to → 0.12 秒后消散。bolt = 射出时自己画一道电（kit 自己从 hand_pos() 放矛的话传 false）
func cast(to: Vector3, on_shot := Callable(), gather := 0.18, bolt := true) -> void:
	if _dead or _fading:
		return
	_cast_to = to
	_cast_cb = on_shot
	_cast_len = maxf(gather, 0.02)
	_cast_t = _cast_len
	_cast_bolt = bolt
	_gather_t = 0.0
	_life = maxf(_life, _cast_len + 0.12 + FADE_SEC)
	if _handc == null and Sp._root_ok():
		_handc = Sp.glow_card(self, hand_pos(), 0.75, aw, 0.0)


func _fire() -> void:
	var from := hand_pos()
	var d := _cast_to - from
	var ln := d.length()
	_flash_t = maxf(_flash_t, 0.07)
	if Sp._root_ok():
		if ln > 0.2:
			var dir := d / ln
			if _cast_bolt:
				Sp.bolt(Vfx.root, from, _cast_to, 0.05 if ln < 20.0 else 0.07, aw, 0.26)
			CgFx.ring_warp(from + dir * 0.3, dir, 0.55, P.glow(aw), 0.3, 0.05)
			Sp.sparks(Vfx.root, from, dir, 5 if Vfx.lite else 10, aw, 7.0, 34.0, 0.45)
		Sp.flare(Vfx.root, from, 3.2, aw, 0.9, 0.14)
	if _handc != null and is_instance_valid(_handc):
		_handc.queue_free()
	_handc = null
	shot.emit(from, _cast_to)
	if _cast_cb.is_valid():
		if _cast_cb.get_argument_count() >= 1:
			_cast_cb.call(from)
		else:
			_cast_cb.call()
	_cast_cb = Callable()
	_after = 0.12


func fade() -> void:
	if _dead or _fading:
		return
	_fading = true
	_cast_t = -1.0
	if _handc != null and is_instance_valid(_handc):
		_handc.queue_free()
	_handc = null
	if not is_inside_tree() or not Sp._root_ok():
		return
	# 化成往上飘的光屑和一缕灰烟（发射器挂在特效根上：人散完了它们还在飘）
	var p := Sp.motes_emitter(aw, 14 if Vfx.lite else 34, Vector3(_r * 1.1, _h * 0.48, _r * 1.1), 1.0, 0.085)
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.0, 1.2, 0.0)
	p.add_to_group(Sp.GROUP)
	Vfx.root.add_child(p)
	p.global_position = center()
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(FADE_SEC * 0.9)
	tw.tween_callback(p.set_emitting.bind(false))
	tw.tween_interval(1.2)
	tw.tween_callback(p.queue_free)
	Sp.smoke(Vfx.root, global_position + Vector3.UP * _h * 0.4, 2 if Vfx.lite else 4, aw, _h * 0.6, 0.7, 0.95, _r)


func _spark(n: int) -> void:
	for i in n:
		var a := randf() * TAU
		var p0 := global_position + Vector3(cos(a) * _r, randf_range(0.2, 0.95) * _h, sin(a) * _r)
		var out := Vector3(cos(a), randf_range(0.2, 1.1), sin(a)).normalized()
		Sp.arc(Vfx.root, p0, p0 + out * randf_range(0.35, 0.7), 0.018, aw, 0.12, 0.1, 2)


func _body_pt(yk0 := 0.12, yk1 := 0.96) -> Vector3:
	var a := randf() * TAU
	return global_position + Vector3(cos(a) * _r * 0.9, randf_range(yk0, yk1) * _h, sin(a) * _r * 0.9)


func _cam_d() -> float:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position.distance_to(global_position) if c != null else 99.0


## 把这一帧的强度推到材质上
func _push() -> void:
	var fd := clampf(_fade, 0.0, 1.0)
	var gather := 0.0
	if _cast_t >= 0.0:
		gather = 1.0 - clampf(_cast_t / _cast_len, 0.0, 1.0)
	for i in _mats.size():
		var mm := _mats[i] as ShaderMaterial
		mm.set_shader_parameter("fade", fd)
		if i == 0:
			mm.set_shader_parameter("flash", _flash_v)
			mm.set_shader_parameter("crawl", 0.0 if _flash_v > 0.5 else (2.4 if gather > 0.0 or _fading else 1.0))
	var rise := smoothstep(0.0, 0.12, _age)
	var breathe := 0.82 + 0.1 * sin(_age * 5.1 + _seed)
	var bk := (breathe * rise + _flash_v * 0.9 + gather * 0.45) * smoothstep(0.0, 0.6, fd)
	if _back != null:
		_back.set_instance_shader_parameter("fade", bk)
	if _gnd != null:
		_gnd.set_instance_shader_parameter("fade", (0.85 * rise + _flash_v * 0.8) * fd)
	if _col != null:
		_col.set_instance_shader_parameter("fade", (1.0 + _flash_v * 0.6) * fd)
		_col.set_instance_shader_parameter("wk", 0.7 + 0.3 * fd + _flash_v * 0.5)
	if _handc != null and is_instance_valid(_handc):
		_handc.global_position = hand_pos()
		_handc.set_instance_shader_parameter("fade", gather * gather * 1.3)


func _process(dt: float) -> void:
	if _dead:
		return
	var cdt := Combat.cdt(dt)
	dt = minf(dt, 0.05)
	_age += dt
	_life -= cdt
	if _flash_t > 0.0:
		_flash_t -= dt
	var want := 1.0 if _flash_t > 0.0 else 0.0
	_flash_v = move_toward(_flash_v, want, dt / (0.03 if want > _flash_v else 0.15))
	# 汇电 → 射
	if _cast_t >= 0.0:
		_cast_t -= cdt
		_gather_t -= dt
		if _gather_t <= 0.0 and _cam_d() > 2.5:
			_gather_t = 0.06 if Vfx.lite else 0.032
			Sp.arc(Vfx.root, _body_pt(), hand_pos(), 0.018, aw, 0.08, 0.09, 1)
		if _cast_t <= 0.05:
			_flash_t = maxf(_flash_t, 0.05)
		if _cast_t <= 0.0:
			_cast_t = -1.0
			_fire()
	if _after >= 0.0:
		_after -= cdt
		if _after < 0.0:
			fade()
	if not _fading and _life <= FADE_SEC and _cast_t < 0.0 and _after < 0.0:
		fade()
	if pillar:
		_bolt_t -= dt
		if _bolt_t <= 0.0:
			_bolt_t = 1.0 / 9.0
			_pillar_shape()
			for a: Variant in _bolts:
				if a != null and is_instance_valid(a):
					(a as MeshInstance3D).set_instance_shader_parameter("fade", clampf(_fade, 0.0, 1.0) * randf_range(0.5, 1.1))
	if _fading:
		_fade -= dt / FADE_SEC
		_push()
		if _fade <= 0.0:
			_dead = true
			gone.emit()
			queue_free()
		return
	_push()
	# 身上窜的小电（真的折线：细、带辉光，闪一下就没）
	_arc_t -= dt
	if _arc_t <= 0.0 and _flash_t <= 0.0:
		_arc_t = randf_range(0.4, 0.7) if Vfx.lite else randf_range(0.16, 0.36)
		if _cam_d() > 2.5:
			var a := _body_pt(0.1, 0.8)
			var b := a + Vector3(randf_range(-0.16, 0.16), randf_range(0.25, 0.5), randf_range(-0.16, 0.16))
			Sp.arc(Vfx.root, a, b, 0.014, aw, 0.1, 0.08, 1)


## 预热：身体着色器的三种用法（身体 / 白边 / 色散边）。其余的光是 lz_spear.warm_nodes() 里那一个着色器
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var prev: ShaderMaterial = null
	var first: ShaderMaterial = null
	for mode in 3:
		var m := ShaderMaterial.new()
		m.shader = SHB
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("noise_tex", Sp.NOISE)
		m.set_shader_parameter("hull", 0.01 * float(mode))
		m.set_shader_parameter("push", 0.1 * float(mode))
		m.render_priority = -mode
		if prev != null:
			prev.next_pass = m
		else:
			first = m
		prev = m
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.2
	mi.mesh = bm
	mi.material_override = first
	out.append(mi)
	return out
