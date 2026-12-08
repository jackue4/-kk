extends RefCounted
## 上古传承「雷神宙斯」的常驻外形（2026-12-07 第二版外观；方向 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）：def 的 "look" 指到这里。
## 本机：kit_leishen_zeus.on_fruit_begin / on_fruit_end 调；联机木偶：remote_player 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 set_form）。
## 接口同化龙 dragon_body.gd / 佛掌 fozhang_look.gd：attach_half / detach_half / set_half_aw / set_form。hero 传 Player / 木偶 / VoxelHero 都行（自己找到模型那一层）。
## 三件（全是「光」：细的白芯 + 柔光晕，不是实心件，也不是一张发光圆盘 —— 用户否过贴图光环）：
##   雷冠（2026-12-07 改成三道闪电）：后脑 0.5 米处扇形立着三道「⚡」形折线光（中间一道 1.18 米朝上，两侧 0.98 米各斜 50°、往后掠），
##         各自呼吸着明暗；每 0.9 ~ 1.9 秒重新劈一次（换一种折法、亮一拍）；每 1.5 ~ 2.5 秒一个尖上闪星芒，常在两个尖之间跳一道细电。
##         觉醒：三道闪电拉长 1.25 倍、两侧张开、每道折角甩出分叉，转暖白金；背后凝出一圈锯齿雷环（粗细两圈反着转，闪电从环里穿出去），
##         觉醒那一下三个尖各炸一颗星芒、尖与尖连跳一圈电；之后劈得更勤、尖之间几乎每次都跳电。
##   肩后雷矛：lz_spear.hover（弹簧滞后、晃着转、矛尖往肩上跳电）。平时 2.4 米，觉醒 3.0 米。
##   前臂雷纹：两只前臂各绕一圈细电丝（一整圈 + 半圈，绕着小臂慢转）。
## 接口：
##   attach_half(hero, aw) -> Node3D      # 挂上（已经挂着就只换配色）；光弧一段接一段从散开的柔光里凝细
##   detach_half(hero, fade := 0.25)      # 摘掉：光弧 / 雷纹散成柔光熄掉，肩后的矛消散
##   set_half_aw(hero, aw)                # 觉醒 / 觉醒结束：三道闪电 ↔ 分叉闪电 + 锯齿雷环、冷白 ↔ 暖白金、矛 2.4 ↔ 3.0
##   set_form(hero, on, aw)               # on = 主矛不在手（扔出去了 / 插着）：肩后的矛散掉；off = 重新凝出来
##   给写招式的人：spear_of(hero) 肩后那根矛的节点 · take_spear(hero) 把它拿走自己飞（外形不再管它，等于 set_form on）
##               · adopt_spear(hero, spear) 把一根矛交还给肩后（recall 回来的那根）· spear_anchor(hero) 肩后悬停位 · crown_pos(hero) 雷冠中心
## 着色器只用 lzn_light（lz_spear.gd 的公用件）。故意不写 class_name。

const Sp := preload("res://scripts/inherit/leishen_zeus/lz_spear.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const META := "lz48_look"
const FORM_META := "lz48_form"
const NODE := "Lz48Look"


static func _hero_of(x: Node3D) -> Node3D:
	if x == null or not is_instance_valid(x):
		return null
	var h: Variant = x.get("hero")
	if h is Node3D and is_instance_valid(h):
		return h
	return x


static func _rig_of(x: Node3D) -> Node3D:
	var h := _hero_of(x)
	if h == null:
		return null
	return h.get_node_or_null(NODE) as Node3D


static func attach_half(hero: Node3D, aw: bool) -> Node3D:
	var h := _hero_of(hero)
	if h == null or not h.is_inside_tree():
		return null
	hero.set_meta(META, true)
	h.set_meta(META, true)
	var old := h.get_node_or_null(NODE) as Node3D
	if old != null:
		old.call("set_aw", aw)
		return old
	var rig := Rig.new()
	rig.name = NODE
	rig.aw = aw
	rig.form = bool(h.get_meta(FORM_META, false))
	h.add_child(rig)
	return rig


static func set_half_aw(hero: Node3D, aw: bool) -> void:
	var rig := _rig_of(hero)
	if rig != null:
		rig.call("set_aw", aw)


static func detach_half(hero: Node3D, fade := 0.25) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var h := _hero_of(hero)
	for n: Node3D in [hero, h]:
		if n != null and n.has_meta(META):
			n.remove_meta(META)
		if n != null and n.has_meta(FORM_META):
			n.remove_meta(FORM_META)
	var rig := _rig_of(hero)
	var keep: Variant = rig.call("spear") if rig != null else null
	if rig != null:
		rig.name = NODE + "_out"
		rig.call("leave", fade)
	# 2026-12-07 收尾：传承结束时，悬在这个人身边的雷矛一根不留（外形交出去又没交回来的、招式自己悬的都算），
	# 否则每吃一次漏一根，一直跟着人飘（走查 lz48_3c「结束-全清」量到过 5 根）
	if hero.is_inside_tree():
		for n: Node in hero.get_tree().get_nodes_in_group(Sp.GROUP):
			if n == keep or not is_instance_valid(n) or n.is_queued_for_deletion() or not n.has_method("host"):
				continue
			if int(n.get("state")) != Sp.S.HOVER:
				continue
			var hn: Variant = n.call("host")
			if hn != null and (hn == hero or hn == h):
				n.call("vanish", maxf(fade, 0.05), true)


static func set_form(hero: Node3D, on: bool, aw: bool) -> void:
	var h := _hero_of(hero)
	if h == null:
		return
	h.set_meta(FORM_META, on)
	var rig := _rig_of(hero)
	if rig != null:
		rig.call("set_aw", aw)
		rig.call("set_form", on)


static func spear_of(hero: Node3D) -> Node3D:
	var rig := _rig_of(hero)
	return rig.call("spear") if rig != null else null


## 把肩后的矛拿走（调用的人接着 fly 它）；外形记成「矛不在手」，之后 set_form(off) / adopt_spear 再还回来
static func take_spear(hero: Node3D) -> Node3D:
	var rig := _rig_of(hero)
	if rig == null:
		return null
	var h := _hero_of(hero)
	if h != null:
		h.set_meta(FORM_META, true)
	return rig.call("take_spear")


static func adopt_spear(hero: Node3D, spear: Node3D) -> void:
	var rig := _rig_of(hero)
	var h := _hero_of(hero)
	if h != null:
		h.set_meta(FORM_META, false)
	if rig != null:
		rig.call("adopt_spear", spear)


static func spear_anchor(hero: Node3D, aw := false) -> Vector3:
	var h := _hero_of(hero)
	return Sp.hover_anchor(h, Sp.HOVER_OFF_AW if aw else Sp.HOVER_OFF) if h != null else Vector3.ZERO


static func crown_pos(hero: Node3D) -> Vector3:
	var rig := _rig_of(hero)
	if rig != null:
		return rig.call("crown_pos")
	var h := _hero_of(hero)
	return h.global_position + Vector3.UP * 1.4 if h != null else Vector3.ZERO


# ================================================================ 网格 / 材质

## 一段光弧（单位半径，躺在 XY 面，从 0 度逆时针画 span 度）：中间粗两头细，有一处细到快断，半径和前后都微微起伏（不是圆规画的）。variant 0..4
static func arc_mesh(span_deg: float, variant: int) -> Mesh:
	var key := int(round(span_deg))
	return Sp._cached("crown_%d_%d" % [key, variant], func() -> Mesh:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9241 * (variant + 3) + key
		var n := maxi(int(float(key) / 5.0), 8)
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var brs := PackedFloat32Array()
		var peak := rng.randf_range(0.3, 0.55)
		var nick := rng.randf_range(0.62, 0.8) if peak < 0.45 else rng.randf_range(0.18, 0.3)
		var p1 := rng.randf() * TAU
		for i in n + 1:
			var t := float(i) / float(n)
			var a := deg_to_rad(float(key)) * t
			# 一头收得快、一头拖得长（像一笔甩出去的光）
			var prof := pow(sin(PI * pow(t, lerpf(0.75, 1.3, peak))), 0.55)
			var cut := 1.0 - 0.8 * exp(-pow((t - nick) / 0.045, 2.0))
			var w := prof * cut
			var r := 1.0 + 0.03 * sin(a * 4.0 + p1) + 0.015 * sin(a * 11.0 + p1 * 2.0)
			pts.append(Vector3(cos(a) * r, sin(a) * r, 0.035 * sin(a * 2.5 + p1)))
			ws.append(w)
			brs.append(0.7 + 0.6 * w)
		var strips: Array = [[pts, ws, brs]]
		# 贴着主弧外侧的一缕细丝（只有长的几段有）
		if key >= 70:
			var tp := PackedVector3Array()
			var tw := PackedFloat32Array()
			var tb := PackedFloat32Array()
			var a0 := deg_to_rad(float(key)) * rng.randf_range(0.2, 0.4)
			var m := 10
			for j in m + 1:
				var t2 := float(j) / float(m)
				var a2 := a0 + deg_to_rad(float(key)) * 0.42 * t2
				var r2 := 1.07 + 0.06 * sin(t2 * PI)
				tp.append(Vector3(cos(a2) * r2, sin(a2) * r2, 0.03))
				tw.append(0.3 * sin(PI * t2))
				tb.append(0.7)
			strips.append([tp, tw, tb])
		return Sp.beam_mesh(strips))


## 2026-12-07 雷冠改成三道闪电（用户：「后面的装饰改为三个雷电造型」）：一道「⚡」形的折线光（单位长，根在原点、尖在 +Y 1，躺在 XY 面）。
## 两处利落的回折（往一边冲 → 折回 → 再冲 → 折回 → 收成针尖），中段最粗、根细、尖收没；fork = 觉醒版：两处折角各甩出一根细分叉。variant 0..3
static func bolt_mesh(variant: int, fork: bool) -> Mesh:
	return Sp._cached("bolt_%d_%d" % [variant, 1 if fork else 0], func() -> Mesh:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7717 * (variant + 5) + (31 if fork else 0)
		var sg := 1.0 if variant % 2 == 0 else -1.0
		var ks: Array = [Vector2(0.0, 0.0), Vector2(0.02, 0.12), Vector2(0.12, 0.33), Vector2(-0.07, 0.4), Vector2(0.06, 0.63), Vector2(-0.09, 0.7), Vector2(0.0, 1.0)]
		for i in range(1, ks.size() - 1):
			var v: Vector2 = ks[i]
			ks[i] = Vector2((v.x + rng.randf_range(-0.025, 0.025)) * sg, v.y + rng.randf_range(-0.025, 0.025))
		# 每段切几刀（直段还是直的，宽度沿长度走得顺）
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var brs := PackedFloat32Array()
		for i in ks.size() - 1:
			var a: Vector2 = ks[i]
			var b: Vector2 = ks[i + 1]
			var cuts := 3
			for j in cuts:
				var p := a.lerp(b, float(j) / float(cuts))
				pts.append(Vector3(p.x, p.y, 0.02 * sin(p.y * 7.0 + float(variant))))
		pts.append(Vector3(0.0, 1.0, 0.0))
		for p: Vector3 in pts:
			var t := p.y
			var w := lerpf(0.4, 1.0, t / 0.35) if t < 0.35 else lerpf(1.0, 0.0, pow((t - 0.35) / 0.65, 1.3))
			ws.append(maxf(w, 0.0))
			brs.append(0.8 + 0.55 * w)
		var strips: Array = [[pts, ws, brs]]
		if fork:
			# 觉醒：两处折角各甩出一根细分叉（朝外上方，带一个小折）
			for fi: int in [2, 4]:
				var o: Vector2 = ks[fi]
				var side := signf(o.x) if absf(o.x) > 0.01 else sg
				var d := Vector2(side * 0.75, 0.66).normalized()
				var ln := rng.randf_range(0.2, 0.28)
				var mid := o + d * ln * 0.55 + Vector2(-side * 0.04, 0.02)
				var end := o + d * ln
				var fp := PackedVector3Array([Vector3(o.x, o.y, 0.0), Vector3(mid.x, mid.y, 0.01), Vector3(end.x, end.y, 0.0)])
				strips.append([fp, PackedFloat32Array([0.55, 0.45, 0.0]), PackedFloat32Array([1.0, 0.9, 0.6])])
		return Sp.beam_mesh(strips))


## 觉醒时三道闪电后面凝出来的一圈锯齿雷环（单位半径、闭合，半径一里一外地跳，不是圆规画的光圈）。variant 0 粗 / 1 细
static func jag_ring_mesh(variant: int) -> Mesh:
	return Sp._cached("jagring_%d" % variant, func() -> Mesh:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5531 + variant * 97
		var n := 30 if variant == 0 else 44
		var amp := 0.075 if variant == 0 else 0.045
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var brs := PackedFloat32Array()
		for i in n:
			var a := TAU * float(i) / float(n) + rng.randf_range(-0.04, 0.04)
			var r := 1.0 + amp * (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(0.5, 1.2)
			pts.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(-0.02, 0.02)))
			var w := rng.randf_range(0.55, 1.0)
			ws.append(w)
			brs.append(0.75 + 0.45 * w)
		return Sp.beam_mesh([[pts, ws, brs, true]]))


static func crown_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("crown", aw_on, {"width": 0.1, "core_w": 0.28, "glow_k": 0.85, "shade": 0.58, "fringe": 0.3, "flow": 0.45, "noise_k": 0.3, "noise_scale": 1.6, "px_min": 2.0})


static func crown_ring_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("crownring", aw_on, {"width": 0.16, "core_w": 0.28, "glow_k": 0.72, "shade": 0.3, "fringe": 0.4, "flow": 0.6, "noise_k": 0.32, "noise_scale": 2.0, "px_min": 1.6})


static func band_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("band", aw_on, {"width": 0.018, "core_w": 0.3, "glow_k": 0.65, "shade": 0.25, "fringe": 0.15, "flow": 1.2, "noise_k": 0.5, "noise_scale": 3.0, "px_min": 1.3})


## 前臂的细电丝：绕 Y 轴的一整圈（8 个小折，半径 0.12 米）+ 高一点的半圈
static func band_mesh() -> Mesh:
	return Sp._cached("band", func() -> Mesh:
		var strips: Array = []
		for k in 2:
			var pts := PackedVector3Array()
			var ws := PackedFloat32Array()
			var n := 24 if k == 0 else 12
			var span := TAU if k == 0 else PI * 0.9
			var R := 0.12 if k == 0 else 0.128
			for i in n + 1:
				var t := float(i) / float(n)
				var a := span * t + (0.0 if k == 0 else 1.1)
				var zig := 0.02 * (1.0 if i % 3 == 0 else (-0.6 if i % 3 == 1 else 0.2))
				pts.append(Vector3(cos(a) * R, zig + (0.0 if k == 0 else 0.055), sin(a) * R))
				ws.append(1.0 if k == 0 else sin(PI * t))
			if k == 0:
				pts[n] = pts[0]
			strips.append([pts, ws, PackedFloat32Array()])
		return Sp.beam_mesh(strips))


## 预热：外形用的全是 lz_spear.warm_nodes() 里那个着色器；这里把光弧 / 光环 / 雷纹的网格和材质先建好
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var mi := Sp._mi(bolt_mesh(0, false), crown_mat(false), null)
	mi.scale = Vector3.ONE * 0.2
	out.append(mi)
	var ri := Sp._mi(jag_ring_mesh(0), crown_ring_mat(true), null)
	ri.scale = Vector3.ONE * 0.1
	out.append(ri)
	out.append(Sp._mi(band_mesh(), band_mat(false), null))
	return out


# ================================================================ 挂在人身上的那个节点

class Rig extends Node3D:
	const SpR := preload("res://scripts/inherit/leishen_zeus/lz_spear.gd")
	const PR := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
	const LookS := "res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd"
	# 2026-12-07 三道闪电（用户：「后面的装饰改为三个雷电造型，觉醒后要有更帅的变化」）。
	# 每道：朝向（度，90 = 正上，逆时针）· 长（米）· 觉醒时的朝向 · 绕 Y 倾（侧面两道往后掠，给纵深）· 第几个凝出来
	const ARCS := [
		[90.0, 1.18, 90.0, 0.0, 0],
		[140.0, 0.98, 150.0, 0.3, 1],
		[40.0, 0.98, 30.0, -0.3, 2],
	]
	const BOLT_O := Vector3(0.0, -0.12, 0.0)     # 三道闪电的根（冠心往下一点，藏在后脑勺后面）
	const BOLT_R0 := 0.16                        # 根离中心多远（三道不糊成一团）
	const AW_LEN := 1.25                         # 觉醒：闪电拉长这么多、分叉
	const BOLT_VARS := 4
	const BACK := 0.5
	const UP := 0.62             # 冠心在脖子（head 关节）上面多高：大头娃娃的头顶附近，光弧衬在背景上而不是压在头发上
	const R_RING := 0.72         # 觉醒锯齿雷环的半径（直径 1.44 米：闪电从环里穿出去）
	const CROWN_LAG_DEG := 8.0   # 12-08：冠的朝向最多落后身体几度（原来慢跟，出招猛转时落后 100° 多 = 光冠甩成侧面「扭一下」）
	const CROWN_LAG_M := 0.12    # 位置最多落后几米

	var aw := false
	var form := false
	var leaving := false

	var _hero: Node3D = null
	var _crown: Node3D = null
	var _arcs: Array = []
	var _rings: Array = []
	var _halo: MeshInstance3D = null
	var _bands: Array = []
	var _spear: WeakRef = null
	var _mode := 0.0
	var _age := 0.0
	var _glint_at := 1.1
	var _flash := 0.0
	var _leave := 1.0
	var _leave_rate := 4.0
	var _pos := Vector3.ZERO
	var _q := Quaternion.IDENTITY
	var _has := false
	var _k := 1.0
	var _aw_burst := -1.0        # 觉醒那一下：过这么久在三个闪电尖上炸星芒、尖与尖跳电（等闪电换成觉醒的折法、摆到位）
	var _aw_root: WeakRef = null
	var lag_peak := Vector2.ZERO  # 走查读：冠落后头部的最大角度（度）/ 距离（米）

	func _ready() -> void:
		_hero = get_parent() as Node3D
		_mode = 1.0 if aw else 0.0
		_build_crown()
		_build_bands()
		if not form:
			_make_spear(true)
		_flash = 1.0

	func _exit_tree() -> void:
		var s := spear()
		if s != null:
			s.queue_free()

	func _build_crown() -> void:
		_crown = Node3D.new()
		_crown.top_level = true
		add_child(_crown)
		var look: GDScript = load(LookS)
		var mat: ShaderMaterial = look.call("crown_mat", aw)
		for i in ARCS.size():
			var d: Array = ARCS[i]
			var v := (i * 2 + randi() % 2) % BOLT_VARS
			var mi := SpR._mi(look.call("bolt_mesh", v, aw), mat, _crown)
			mi.extra_cull_margin = 1.0
			mi.visible = false
			SpR.own_mat(mi)
			SpR.ip(mi, "seed", randf() * 9.0)
			# k = 凝出来几成；boost = 亮一下还剩多少；v = 现在用哪一种折法；swap = 多久后重新劈一次（换折法 + 亮一拍）
			_arcs.append({"mi": mi, "k": 0.0, "delay": 0.08 * float(d[4]), "ph": randf() * TAU, "boost": 0.0, "v": v, "fork": aw,
					"swap": randf_range(0.6, 1.4)})
		# 觉醒的锯齿雷环：粗的一圈 + 细的一圈，一快一慢反着转
		var rmat: ShaderMaterial = look.call("crown_ring_mat", aw)
		for j in 2:
			var ri := SpR._mi(look.call("jag_ring_mesh", j), rmat, _crown)
			ri.extra_cull_margin = 1.5
			ri.visible = false
			SpR.own_mat(ri)
			SpR.ip(ri, "seed", randf() * 9.0)
			_rings.append(ri)
		if not Vfx.lite:
			_halo = SpR._mi(SpR.quad(), SpR.shared_mat("backglow", aw, {"shape": 1, "kind": 1, "core_w": 0.0, "glow_k": 0.62, "shade": 0.5, "push": 0.9}), _crown)
			_halo.visible = false
			SpR.own_mat(_halo)

	func _build_bands() -> void:
		var look: GDScript = load(LookS)
		for jn: String in ["fore_r", "fore_l"]:
			var j: Variant = _hero.get(jn)
			if not (j is Node3D) or not is_instance_valid(j):
				continue
			var mi := SpR._mi(look.call("band_mesh"), look.call("band_mat", aw), j as Node3D)
			mi.position = Vector3(0.0, -0.085, 0.0)
			mi.extra_cull_margin = 0.3
			SpR.own_mat(mi)
			SpR.ip(mi, "seed", randf() * 9.0)
			SpR.ip(mi, "fade", 0.0)
			_bands.append(mi)

	func _make_spear(condense: bool) -> void:
		var root: Node = Vfx.root if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() else self
		var s := SpR.make(root, 3.0 if aw else 2.4, aw)
		if s == null:
			return
		_spear = weakref(s)
		s.call("hover", _hero, SpR.HOVER_OFF_AW if aw else SpR.HOVER_OFF)
		if condense:
			s.call("appear", 0.22)

	func spear() -> Node3D:
		if _spear == null:
			return null
		var s: Variant = _spear.get_ref()
		if s == null or not is_instance_valid(s) or int((s as Node3D).get("state")) == SpR.S.DEAD:
			return null
		return s as Node3D

	func take_spear() -> Node3D:
		var s := spear()
		_spear = null
		form = true
		if s != null and not bool(s.call("shown")):
			s.call("appear", 0.08)
		return s

	func adopt_spear(s: Node3D) -> void:
		var old := spear()
		if old != null and old != s:
			old.call("vanish", 0.1, true)
		form = false
		if s == null or not is_instance_valid(s) or int(s.get("state")) == SpR.S.DEAD:
			_spear = null
			_make_spear(true)
			return
		_spear = weakref(s)
		s.call("set_aw", aw)
		if int(s.get("state")) != SpR.S.HOVER:
			s.call("hover", _hero, SpR.HOVER_OFF_AW if aw else SpR.HOVER_OFF)

	func set_form(on: bool) -> void:
		if leaving or form == on:
			return
		form = on
		var s := spear()
		if on:
			if s != null:
				s.call("vanish", 0.12, false)
		elif s != null:
			s.call("appear", 0.18)
		else:
			_make_spear(true)

	## 换一件的材质（觉醒换色）：兼容渲染器上这几件用的是自己的材质（SpR.own_mat，网页的逐实例参数会串位），换完再复制一张、种子带过去
	func _swap_mat(gi: MeshInstance3D, m: Material) -> void:
		if gi == null or not is_instance_valid(gi):
			return
		var old := gi.material_override
		var sd: Variant = (old as ShaderMaterial).get_shader_parameter("seed") if old is ShaderMaterial and old.has_meta("lzp") else null
		gi.material_override = m
		SpR.own_mat(gi)
		if sd != null:
			SpR.ip(gi, "seed", sd)

	func set_aw(aw_on: bool) -> void:
		if aw == aw_on or leaving:
			return
		aw = aw_on
		var look: GDScript = load(LookS)
		var mat: ShaderMaterial = look.call("crown_mat", aw)
		for e: Dictionary in _arcs:
			_swap_mat(e["mi"] as MeshInstance3D, mat)
		if aw:
			# 整环只在觉醒时亮着：暖白金；退觉醒时让它带着金色化掉
			var rmat: ShaderMaterial = look.call("crown_ring_mat", true)
			for ri: MeshInstance3D in _rings:
				_swap_mat(ri, rmat)
			if _halo != null:
				_swap_mat(_halo, SpR.shared_mat("backglow", true, {"shape": 1, "kind": 1, "core_w": 0.0, "glow_k": 0.62, "shade": 0.5, "push": 0.9}))
		for b: Variant in _bands:
			if b != null and is_instance_valid(b):
				_swap_mat(b as MeshInstance3D, look.call("band_mat", aw))
		_flash = 1.0
		_glint_at = 0.25
		# 三道闪电当场重劈：换成（不）带分叉的折法、各亮一拍；觉醒时三个尖各炸一颗星芒，尖与尖之间连跳两道电
		for e: Dictionary in _arcs:
			e["swap"] = 0.0
			e["boost"] = 1.0
		if aw and _crown != null and _crown.is_inside_tree() and _hero != null and _hero.is_visible_in_tree():
			var root: Node = Vfx.root if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() else self
			_aw_burst = 0.12
			_aw_root = weakref(root)
		var s := spear()
		if s != null:
			s.call("set_aw", aw)
			s.call("resize", 3.0 if aw else 2.4)
			if int(s.get("state")) == SpR.S.HOVER:
				s.call("hover", _hero, SpR.HOVER_OFF_AW if aw else SpR.HOVER_OFF)

	func leave(sec: float) -> void:
		if leaving:
			return
		leaving = true
		var s := spear()
		_spear = null
		if sec <= 0.0:
			if s != null:
				s.queue_free()
			visible = false
			if _crown != null:
				_crown.visible = false
			for b: Variant in _bands:
				if b != null and is_instance_valid(b):
					(b as Node).queue_free()
			queue_free()
			return
		if s != null:
			s.call("vanish", sec, true)
		_leave_rate = 1.0 / sec

	func crown_pos() -> Vector3:
		return _pos if _has else (_hero.global_position + Vector3.UP * 1.4 if _hero != null and is_instance_valid(_hero) else Vector3.ZERO)

	## 第 i 道闪电的一头（which 0 根 / 1 尖）的世界坐标
	func _tip(i: int, which: int) -> Vector3:
		var mi := (_arcs[i] as Dictionary)["mi"] as MeshInstance3D
		return mi.to_global(Vector3(0.0, float(which), 0.0))

	func _process(dt: float) -> void:
		if _hero == null or not is_instance_valid(_hero):
			return
		dt = minf(dt, 0.05)
		_age += dt
		var shown := _hero.is_visible_in_tree()
		_crown.visible = shown
		if leaving:
			_leave -= dt * _leave_rate
			if _leave <= 0.0:
				for b: Variant in _bands:
					if b != null and is_instance_valid(b):
						(b as Node).queue_free()
				queue_free()
				return
		var lv := clampf(_leave, 0.0, 1.0)
		# ---- 雷冠跟着头：位置跟得紧、朝向慢半拍（身体猛转时冠拖着走）
		var hb := _hero.global_basis
		_k = clampf(hb.get_scale().y, 0.4, 3.0)
		var ob := hb.orthonormalized()
		var hp := _hero.global_position + ob.y * 1.1 * _k
		var hd: Variant = _hero.get("head")
		if hd is Node3D and is_instance_valid(hd) and (hd as Node3D).is_inside_tree():
			hp = (hd as Node3D).global_position
		var want := hp + ob.y * (UP * _k) + ob.z * (BACK * _k)
		var wq := ob.get_rotation_quaternion()
		if not _has or _pos.distance_to(want) > 2.5:
			_pos = want
			_q = wq
			_has = true
		else:
			# 12-08 修（用户：「移动端背后的闪电装饰会突然扭曲一下然后恢复」）：原来朝向按 13/秒 慢跟、位置 30/秒 —— 出招时身体一帧转向目标，
			# 冠落后身体 60~116°（整个光冠被甩成侧面再转回来），冲刺时落后 0.5~0.7 米。现在紧跟，只留一点点拖曳（最多 CROWN_LAG_DEG / CROWN_LAG_M）
			_pos = _pos.lerp(want, 1.0 - exp(-45.0 * dt))
			var off := _pos - want
			if off.length() > CROWN_LAG_M:
				_pos = want + off.normalized() * CROWN_LAG_M
			_q = _q.slerp(wq, 1.0 - exp(-28.0 * dt))
			var qa := _q.angle_to(wq)
			if qa > deg_to_rad(CROWN_LAG_DEG):
				_q = wq.slerp(_q, deg_to_rad(CROWN_LAG_DEG) / qa)
		lag_peak = Vector2(maxf(lag_peak.x, rad_to_deg(_q.angle_to(wq))), maxf(lag_peak.y, _pos.distance_to(want)))
		# 整个冠往后仰一点（像光背，不是贴在后脑勺上的盘子）
		_crown.global_transform = Transform3D(Basis(_q) * Basis(Vector3.RIGHT, 0.2) * Basis.from_scale(Vector3.ONE * _k), _pos)
		if _flash > 0.0:
			_flash = maxf(_flash - dt * 3.6, 0.0)
		# ---- 隔一会儿有一段亮一下：弧梢一颗小星芒，偶尔两段之间跳一道细电
		if not leaving:
			_glint_at -= dt
			if _glint_at <= 0.0:
				_glint_at = randf_range(0.7, 1.3) if aw else randf_range(1.5, 2.5)
				if shown:
					_glint()
		# ---- 三道闪电
		_mode = move_toward(_mode, 1.0 if aw else 0.0, dt / 0.36)
		var m := _mode * _mode * (3.0 - 2.0 * _mode)
		var look: GDScript = null
		for i in _arcs.size():
			var e: Dictionary = _arcs[i]
			var d: Array = ARCS[i]
			var mi := e["mi"] as MeshInstance3D
			var dl := float(e["delay"])
			if dl > 0.0:
				e["delay"] = dl - dt
			else:
				e["k"] = move_toward(float(e["k"]), 1.0, dt / 0.26)
			var k := float(e["k"])
			mi.visible = k > 0.01 and lv > 0.0
			e["boost"] = maxf(float(e["boost"]) - dt * 5.0, 0.0)
			# 隔一会儿重新劈一次：换一种折法、亮一拍（觉醒时劈得更勤）
			e["swap"] = float(e["swap"]) - dt
			if float(e["swap"]) <= 0.0 and not leaving:
				e["swap"] = randf_range(0.45, 0.9) if aw else randf_range(0.9, 1.9)
				var nv := (int(e["v"]) + 1 + randi() % (BOLT_VARS - 1)) % BOLT_VARS
				if look == null:
					look = load(LookS)
				e["v"] = nv
				e["fork"] = aw
				mi.mesh = look.call("bolt_mesh", nv, aw)
				e["boost"] = maxf(float(e["boost"]), 0.55 if aw else 0.4)
			if not mi.visible:
				continue
			var ph := float(e["ph"])
			var ang := deg_to_rad(lerpf(float(d[0]), float(d[2]), m) + 2.5 * sin(_age * 1.1 + ph))
			var ln := float(d[1]) * lerpf(1.0, AW_LEN, m) * (1.0 + 0.03 * sin(_age * 2.3 + ph)) * lerpf(0.55, 1.0, k)
			var dir := Vector3(cos(ang), sin(ang), 0.0)
			var bs := Basis(Vector3.UP, float(d[3])) * Basis(Vector3(0, 0, 1), ang - PI * 0.5)
			mi.transform = Transform3D(bs * Basis.from_scale(Vector3.ONE * ln), BOLT_O + dir * BOLT_R0)
			var breathe := 0.82 + 0.18 * sin(_age * 2.1 + ph)
			var bo := float(e["boost"])
			var ek := k * k * (3.0 - 2.0 * k)
			SpR.ip(mi, "fade", ek * lv * (breathe + 1.0 * bo + 0.6 * _flash))
			# 凝出来：从一团散开的柔光收细；散掉：反过来；闪电比原来的细弧粗一档
			SpR.ip(mi, "wk", (lerpf(2.6, 1.0, ek) + (1.0 - lv) * 2.0 + 0.6 * bo) * (1.75 + 0.2 * m) * ln / 0.95)
		# ---- 觉醒的锯齿雷环（闪电从环里穿出去）
		for j in _rings.size():
			var ri := _rings[j] as MeshInstance3D
			ri.visible = m > 0.02 and lv > 0.0
			if not ri.visible:
				continue
			var pop := m * (1.0 + 0.25 * sin(m * PI))
			var rr := R_RING * (0.5 + 0.5 * pop) * (1.0 if j == 0 else 1.08)
			ri.transform = Transform3D(Basis(Vector3(0, 0, 1), _age * (0.7 if j == 0 else -1.1) + float(j) * 2.0) * Basis.from_scale(Vector3.ONE * rr),
					Vector3(0.0, 0.0, 0.04 if j == 0 else 0.08))
			var flick := 0.86 + 0.14 * sin(_age * 17.0 + float(j) * 2.3) * sin(_age * 5.3)
			SpR.ip(ri, "fade", m * lv * (flick + 0.6 * _flash) * (1.0 if j == 0 else 0.65))
			SpR.ip(ri, "wk", rr * (0.34 if j == 0 else 0.2) * (1.0 + (1.0 - m) * 1.2 + (1.0 - lv) * 1.5))
		if _aw_burst >= 0.0:
			_aw_burst -= dt
			if _aw_burst < 0.0:
				_burst_tips()
		if _halo != null:
			_halo.visible = m > 0.02 and lv > 0.0
			if _halo.visible:
				_halo.scale = Vector3.ONE * 2.5
				SpR.ip(_halo, "fade", 0.2 * m * lv)
		# ---- 前臂雷纹：绕着小臂慢转，凝出来 / 亮一下时鼓一点
		var bk := smoothstep(0.1, 0.5, _age) * lv
		for b: Variant in _bands:
			if b != null and is_instance_valid(b):
				var bm := b as MeshInstance3D
				bm.rotation.y = _age * 1.7
				SpR.ip(bm, "fade", bk * (0.75 + 0.2 * sin(_age * 4.3) + 0.7 * _flash))
				SpR.ip(bm, "wk", 1.0 + (1.0 - bk) * 2.0 + 0.5 * _flash)

	func _glint() -> void:
		var idx: Array = []
		for i in _arcs.size():
			var e: Dictionary = _arcs[i]
			if float(e["k"]) > 0.9 and (e["mi"] as MeshInstance3D).visible:
				idx.append(i)
		if idx.is_empty():
			return
		var root: Node = Vfx.root if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() else self
		var a := int(idx[randi() % idx.size()])
		(_arcs[a] as Dictionary)["boost"] = 1.0
		var pa := _tip(a, 1)
		SpR.star(root, pa, (0.5 if aw else 0.4) * _k, aw, 0.75, 0.2)
		if idx.size() >= 2 and randf() < (0.8 if aw else 0.45):
			# 闪电尖之间跳一道细电（觉醒时几乎每次都跳）
			var b := int(idx[(idx.find(a) + 1) % idx.size()])
			var pb := _tip(b, 1)
			(_arcs[b] as Dictionary)["boost"] = 0.7
			SpR.arc(root, pa, pb, 0.014 if aw else 0.011, aw, 0.12, clampf(pa.distance_to(pb) * 0.16, 0.04, 0.18), 3 if aw else 2)
		elif aw and not Vfx.lite:
			# 觉醒：闪电尖上甩下来一小滴光
			SpR.sparks(root, pa, Vector3.UP, 3, aw, 1.6, 70.0, 0.5, 0.7)

	## 觉醒那一下：三个闪电尖各炸一颗星芒，尖与尖连跳一圈电
	func _burst_tips() -> void:
		var rv: Variant = _aw_root.get_ref() if _aw_root != null else null
		if rv == null or not is_instance_valid(rv) or not aw or leaving or _arcs.size() < 3:
			return
		var root := rv as Node
		for i in _arcs.size():
			var pa := _tip(i, 1)
			SpR.star(root, pa, 0.7 * _k, true, 0.9, 0.26)
			var pb := _tip((i + 1) % _arcs.size(), 1)
			SpR.arc(root, pa, pb, 0.016, true, 0.16, clampf(pa.distance_to(pb) * 0.18, 0.05, 0.2), 3)
