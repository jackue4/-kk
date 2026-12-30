extends RefCounted
## 白幽遁形（2026-12-02，凡阶 · 护）的画面库：本机（kit）和联机（kit.remote_fx）调同一套 static 函数。
## 全是「虚影」（用户 12-02：不要实体建模）：雾团 = 几颗压扁的球叠成一朵云，bd_mist.gdshader 画成「中间淡、深紫墨边、月白轮廓、外沿一丝磷青」——
## 白格子地上靠墨边读形状、草地 / 沙地上靠月白轮廓。雾影 / 残像 = 英雄网格拷一份（按当前骨骼姿势烘），原样材质 + 一层雾的描边（material_overlay）。
## 不用 static var 攥网格 / 材质：缓存挂在 Vfx.root 的 meta 上（网页版换场景不留野指针）。故意不写 class_name。

const SH := preload("res://assets/inherit/baiyou_dunxing/bd_mist.gdshader")
const SH_TOON := preload("res://assets/inherit/baiyou_dunxing/bd_toon.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Drv := preload("res://scripts/inherit/baiyou_dunxing/bd_drv.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

## 三档色：暗 lo / 本色 mid / 亮 hi / 鬼火 acc / 墨线 ink（DESIGN 第二节）
const PAL := {"lo": Color(0.16, 0.14, 0.24), "mid": Color(0.78, 0.76, 0.9), "hi": Color(0.95, 0.97, 1.0),
	"acc": Color(0.35, 1.0, 0.85), "ink": Color(0.05, 0.04, 0.09), "cut": Color(0.4, 0.95, 0.85)}
const PAL_AW := {"lo": Color(0.05, 0.02, 0.08), "mid": Color(0.42, 0.3, 0.62), "hi": Color(0.9, 0.85, 1.0),
	"acc": Color(0.75, 0.45, 1.0), "ink": Color(0.0, 0.0, 0.02), "cut": Color(0.72, 0.45, 1.0)}


## 动漫风的烟（第二版）：亮面 / 中间调 / 暗面 / 鬼火边光 / 墨线
const TOON := {"hi": Color(0.96, 0.97, 1.0), "mid": Color(0.74, 0.72, 0.9), "lo": Color(0.38, 0.32, 0.58), "acc": Color(0.35, 1.0, 0.85), "ink": Color(0.08, 0.05, 0.15)}
const TOON_AW := {"hi": Color(0.86, 0.78, 1.0), "mid": Color(0.56, 0.4, 0.82), "lo": Color(0.24, 0.1, 0.4), "acc": Color(0.82, 0.5, 1.0), "ink": Color(0.03, 0.0, 0.07)}
## 常驻外形（兜帽 / 雾缕 / 雾灵）用深的一套：金发、白格子地上都压得住
const TOON_DARK := {"hi": Color(0.62, 0.58, 0.84), "mid": Color(0.34, 0.28, 0.52), "lo": Color(0.15, 0.11, 0.27), "acc": Color(0.35, 1.0, 0.85), "ink": Color(0.04, 0.02, 0.08)}
const TOON_DARK_AW := {"hi": Color(0.6, 0.42, 0.85), "mid": Color(0.3, 0.14, 0.45), "lo": Color(0.12, 0.03, 0.2), "acc": Color(0.82, 0.5, 1.0), "ink": Color(0.0, 0.0, 0.03)}


static func ok() -> bool:
	return HeroFx.ok()


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


# ---------- 材质 / 网格 ----------

static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_acc", p["acc"])
	m.set_shader_parameter("col_ink", p["ink"])


## bd_mist：mode 1 雾影描边（overlay，硬边轮廓线）· 2 鬼火芯（三档硬边）。烟 / 雾 / 外形都走 toon_mat（bd_toon）
static func mat(aw: bool, mode := 2, body_a := 0.22, alpha := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("noise_tex", NOISE)
	apply_pal(m, aw)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("flash", 0.0)
	if mode == 0:
		m.set_shader_parameter("near_fade", Vector2(2.5, 5.0))      # 手册第七条：贴着镜头的雾淡掉，别糊半屏
	if mode == 2:
		m.render_priority = 2
	return m


## 动漫风的烟材质（第二版）：赛璐璐三档平涂 + 墨线 next_pass。dark = 常驻外形用的深一档；w = 墨线宽（米）
static func _toon_p(aw: bool, dark: bool) -> Dictionary:
	if dark:
		return TOON_DARK_AW if aw else TOON_DARK
	return TOON_AW if aw else TOON


static func toon_mat(aw: bool, dark := false, w := 0.035) -> ShaderMaterial:
	var p := _toon_p(aw, dark)
	var m := ShaderMaterial.new()
	m.shader = SH_TOON
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_acc", p["acc"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("line_w", clampf(w * 6.0, 0.14, 0.26))
	m.set_shader_parameter("tone_k", 0.0)
	m.set_shader_parameter("dissolve", 0.0)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("seed", Vector2(randf() * 8.0, randf() * 8.0))
	if not dark:
		m.set_shader_parameter("near_fade", Vector2(3.2, 5.8))      # 招式的烟：离镜头 3.2~5.8 米就开始崩（手册第七条；实心的烟比软雾更挡视线）
	return m


static func toon_pal(m: ShaderMaterial, aw: bool, dark := false) -> void:
	if m == null:
		return
	var p := _toon_p(aw, dark)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_acc", p["acc"])
	m.set_shader_parameter("col_ink", p["ink"])


## 烟崩掉的进度（本体和墨线一起）
static func set_dis(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("dissolve", v)
	if m.next_pass is ShaderMaterial:
		(m.next_pass as ShaderMaterial).set_shader_parameter("dissolve", v)


static func set_param(m: ShaderMaterial, key: String, v: Variant) -> void:
	if m == null:
		return
	m.set_shader_parameter(key, v)
	if m.next_pass is ShaderMaterial:
		(m.next_pass as ShaderMaterial).set_shader_parameter(key, v)


static func sphere() -> Mesh:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta("bd_sphere"):
		return Vfx.root.get_meta("bd_sphere") as Mesh
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 12
	s.rings = 6
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta("bd_sphere", s)
	return s


static func _mi(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = sphere()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 整棵节点半透明（同 kit_inherit.ghost_alpha；远端 / 雾影用，不依赖 kit 实例）
static func ghost_alpha_set(root: Node, a: float) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).transparency = clampf(1.0 - a, 0.0, 1.0)
	for c in root.get_children():
		ghost_alpha_set(c, a)


static func drive(fn: Callable, life := 30.0) -> Node3D:
	var d: Node3D = Drv.new()
	d.set("fn", fn)
	d.set("life", life)
	Vfx.root.add_child(d)
	return d


## 人面朝哪（VoxelHero 外面那层 visual 才只管偏航；同 fz_fx.facing_of）
static func facing_of(n: Node3D) -> Vector3:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	if n == null or not is_instance_valid(n):
		return Vector3.FORWARD
	var f2 := -n.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


static func floor_at(x: float, z: float) -> float:
	if not ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func _cam_d(p: Vector3) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d() if ok() else null
	return cam.global_position.distance_to(p) if cam != null else 99.0


# ---------- 雾团 ----------

## 一朵烟（第二版动漫风）：几颗压扁的球叠成一坨，赛璐璐平涂 + 墨线。0.12 秒「嘭」地鼓出来（略过冲），慢慢飘、慢慢胀，
## 后半段按噪声一块块崩掉（不是变透明）。r = 半径，life = 秒，rise = 往上飘多少米；a / body_a 留着兼容旧调用（a < 0.7 = 薄一点的小烟：少一颗球）
static func puff(pos: Vector3, r: float, aw: bool, life := 1.2, rise := 0.5, a := 1.0, delay := 0.0, _body_a := 0.22) -> Node3D:
	if not ok() or Vfx.mute >= 1:
		return null
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.global_position = pos
	var m := toon_mat(aw, false, 0.03 + 0.01 * minf(r, 1.5))
	var n := 3 if Vfx.lite else 5
	if a < 0.7:
		n -= 1
	for k in n:
		var mi := _mi(m)
		root.add_child(mi)
		var ang := TAU * float(k) / float(n) + randf() * 0.8
		var off := Vector3(cos(ang), 0.0, sin(ang)) * r * randf_range(0.3, 0.55)
		off.y = randf_range(-0.1, 0.35) * r
		if k == 0:
			off = Vector3(0.0, 0.12 * r, 0.0)
		mi.position = off
		var sz := r * (1.2 if k == 0 else randf_range(0.7, 1.0))
		mi.scale = Vector3(sz, sz * randf_range(0.7, 0.85), sz * randf_range(0.85, 1.1))
		mi.rotation.y = randf() * TAU
	m.set_shader_parameter("unit", 1.0)
	root.scale = Vector3.ONE * 0.15
	var tw := root.create_tween()
	if delay > 0.0:
		root.visible = false
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: root.visible = true)
	tw.tween_property(root, "scale", Vector3.ONE * 1.0, minf(0.12, life * 0.2)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(root, "scale", Vector3.ONE * 1.18, life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "position:y", pos.y + rise, life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: set_dis(m, x), 0.0, 1.0, life * 0.6).set_delay(life * 0.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)
	return root


## 脚下的一小团淡雾（隐身中每 1.2 米一团；对手顺着它能找到你）
static func foot_puff(pos: Vector3, aw: bool) -> void:
	puff(pos + Vector3.UP * 0.2, 0.36, aw, 1.1, 0.25, 0.5)


## 雾遁那一下：身周一圈雾往外鼓（r 米）+ 中心一大团 + 平躺的气浪 + 朝镜头一圈波动
static func mist_burst(c: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var fy := floor_at(c.x, c.z)
	var g := Vector3(c.x, fy if c.y - fy < 4.0 else c.y - 1.0, c.z)
	# 忍者烟雾弹：一大坨烟「嘭」地把人整个吞进去（几颗大烟团挤在一起），然后一块块崩掉
	var core := 5 if Vfx.lite else 8
	for k in core:
		var d0 := Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.9), randf_range(-1.0, 1.0)).normalized()
		puff(c + d0 * r * randf_range(0.12, 0.3), r * randf_range(0.3, 0.42), aw, randf_range(0.85, 1.15), 0.45, 1.0, randf() * 0.05)
	var n := 6 if Vfx.lite else 9
	if big:
		n += 3
	for k in n:
		var a := TAU * float(k) / float(n) + randf() * 0.4
		var d := r * randf_range(0.55, 0.95)
		var p := g + Vector3(cos(a) * d, randf_range(0.4, 1.4), sin(a) * d)
		if _cam_d(p) < 2.2:
			continue
		puff(p, r * randf_range(0.22, 0.32), aw, randf_range(1.2, 1.8), 0.5, 0.9, randf() * 0.12)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.3, pal(aw)["mid"], 0.55, false, 0.045)
	Vfx.space_ring(c, r * 0.55, pal(aw)["acc"], 0.45, 0.04)
	CgFx.ring_warp(g + Vector3.UP * 0.6, Vector3.UP, r * 0.9, pal(aw)["hi"], 0.5, 0.05)


## 千雾：c 周围 r 米铺一片雾 dur 秒（每 0.5 秒补一轮慢慢飘的雾团；本机 / 远端同一个函数）
static func mist_field(c: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var fy := floor_at(c.x, c.z)
	var g := Vector3(c.x, fy if c.y - fy < 4.0 else c.y - 1.0, c.z)
	var acc := [0.0]
	var fn := func(_nd: Node3D, dt: float, t: float) -> bool:
		if t >= dur:
			return false
		acc[0] -= dt
		if acc[0] <= 0.0:
			acc[0] = 0.5
			var n := 3 if Vfx.lite else 5
			for k in n:
				var a := randf() * TAU
				var d := sqrt(randf()) * r
				var p := g + Vector3(cos(a) * d, randf_range(0.2, 0.7), sin(a) * d)
				if _cam_d(p) < 3.0:
					continue
				puff(p, randf_range(0.6, 1.0), aw, 1.6, 0.2, 0.9)
		return true
	drive(fn, dur + 0.2)
	QiFx.wave(g + Vector3.UP * 0.1, r, pal(aw)["mid"], 0.6, false, 0.04)
	CgFx.ring_warp(g + Vector3.UP * 0.8, Vector3.UP, r, pal(aw)["hi"], 0.55, 0.05)


## 隐身那一下：雾从脚往上卷过全身（0.35 秒，人在雾里淡掉）+ 一圈立着的波动 + 几点鬼火往上飘散
static func vanish_into(feet: Vector3, h: float, aw: bool) -> void:
	if not ok():
		return
	var n := 4 if Vfx.lite else 6
	for k in n:
		var u := float(k) / float(n - 1)
		var a := TAU * u * 1.5
		var p := feet + Vector3(cos(a) * 0.55, 0.2 + u * h, sin(a) * 0.55)
		puff(p, 0.55 - 0.15 * u, aw, 0.9, 0.6, 0.95, u * 0.3, 0.3)
	CgFx.ring_warp(feet + Vector3.UP * h * 0.5, Vector3.UP, 1.4, pal(aw)["hi"], 0.45, 0.05)
	var m := mat(aw, 2)
	for k in 3:
		var mi := _mi(m)
		Vfx.root.add_child(mi)
		mi.global_position = feet + Vector3(randf_range(-0.4, 0.4), h * randf_range(0.5, 0.9), randf_range(-0.4, 0.4))
		mi.scale = Vector3.ONE * 0.14
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position:y", mi.global_position.y + 1.2, 0.7).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.02, 0.7).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(mi.queue_free)


## 现形（幽袭那一下要「亮出来」）：雾往四面横着炸开、一圈立着的大波动朝出手方向、鬼火一闪、桌面档一道空间裂纹；amb = 幽袭（大），否则只一小团雾
static func reveal(c: Vector3, fwd: Vector3, aw: bool, amb: bool) -> void:
	if not ok():
		return
	if not amb:
		puff(c, 0.6, aw, 0.6, 0.3, 0.9)
		return
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var n := 6 if Vfx.lite else 10
	for k in n:
		var a := TAU * float(k) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		var pf := puff(c + d * 0.4, 0.5, aw, 0.55, 0.1, 1.0, 0.0, 0.3)
		if pf != null:
			pf.create_tween().tween_property(pf, "global_position", c + d * 2.8 + Vector3.UP * 0.2, 0.45).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	CgFx.ring_warp(c, f, 2.4, pal(aw)["acc"], 0.4, 0.08)
	Vfx.space_ring(c, 2.0, pal(aw)["hi"], 0.4, 0.05)
	var fy := floor_at(c.x, c.z)
	QiFx.wave(Vector3(c.x, fy + 0.1, c.z) if c.y - fy < 4.0 else c, 4.0, pal(aw)["mid"], 0.45, false, 0.06)
	eyes(c - Vector3.UP * 0.1, f, aw)
	if not Vfx.lite:
		Vfx.space_crack(c + f * 0.6, pal(aw)["acc"], 1.3, 3, 0.35)
	Sfx.play("elem_ghost_cast", -4.0, 0.85)


## 吞魂伸手：一股雾从手上卷出去裹住人（沿线一串雾，0.15 秒铺过去）
static func tendril(hand: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	reach_line(hand, to, aw)
	var n := 4 if Vfx.lite else 7
	for k in n:
		var u := float(k + 1) / float(n)
		puff(hand.lerp(to, u) + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.2), randf_range(-0.15, 0.15)), 0.32 + 0.12 * u, aw, 0.6, 0.1, 0.95, u * 0.15, 0.3)


## 往里收的雾（幽步起点：人被雾吸走）
static func mist_in(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	for k in (4 if Vfx.lite else 6):
		var a := TAU * float(k) / 6.0 + randf() * 0.5
		var p := c + Vector3(cos(a) * 1.6, randf_range(-0.5, 0.7), sin(a) * 1.6)
		var pf := puff(p, 0.5, aw, 0.45, 0.0, 0.9)
		if pf != null:
			var tw := pf.create_tween()
			tw.tween_property(pf, "global_position", c, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	QiFx.wave(Vector3(c.x, floor_at(c.x, c.z) + 0.1, c.z) if c.y - floor_at(c.x, c.z) < 4.0 else c, 2.6, pal(aw)["mid"], 0.3, true, 0.04)


## 幽步：起点一团往里收、落点一团往外炸，两头各一圈立着的波动；落点一声「嘶」（对手也听得到）
static func step(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	mist_in(from, aw)
	var d := to - from
	var n := d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	CgFx.ring_warp(from, n, 1.4, pal(aw)["hi"], 0.35, 0.05)
	puff(to, 0.8, aw, 0.9, 0.4, 1.0, 0.0, 0.3)
	for k in 4:
		var a := TAU * float(k) / 4.0 + randf()
		puff(to + Vector3(cos(a), randf_range(-0.3, 0.5), sin(a)) * 1.1, 0.45, aw, 0.8, 0.3, 0.85, 0.03)
	CgFx.ring_warp(to, n, 1.6, pal(aw)["acc"], 0.4, 0.05)
	Vfx.space_ring(to, 1.2, pal(aw)["acc"], 0.35, 0.035)
	Sfx.play("elem_ghost_cast", -6.0, 0.91)
	Sfx.play("elem_ghost_cast", -10.0, 1.20)


# ---------- 爪 / 鬼火 ----------

## 一抓：三道磷青爪痕（深底 + 本色 + 白芯），幽袭那一下多一圈平躺的白雾气浪
static func claw(pos: Vector3, dir: Vector3, aw: bool, amb := false, k := 1.0) -> void:
	if not ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(f).normalized()
	var slant := (side * 0.8 - up * 0.6).normalized()
	var col: Color = pal(aw)["cut"]
	for i in 3:
		var o := (float(i) - 1.0) * 0.34 * k
		CgFx.cut(pos + up.rotated(f, 0.5) * o + f * 0.1 * float(i), slant, 2.6 * k, col, false, 0.07, 1.0 * k)
	Vfx.space_ring(pos, 0.9 * k, pal(aw)["acc"], 0.3, 0.03)
	if amb:
		var fy := floor_at(pos.x, pos.z)
		QiFx.wave(Vector3(pos.x, fy + 0.1, pos.z) if pos.y - fy < 4.0 else pos, 3.6, pal(aw)["hi"], 0.45, false, 0.05)
		CgFx.ring_warp(pos, f, 2.0, pal(aw)["hi"], 0.4, 0.06)
		puff(pos, 0.7, aw, 0.8, 0.3, 1.0)


## 出手前鬼火一亮：两点磷青鬼火在眼睛那一横（pos = 人中心，fwd = 朝向）亮 0.25 秒
static func eyes(pos: Vector3, fwd: Vector3, aw: bool) -> void:
	if not ok():
		return
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var side := f.cross(Vector3.UP).normalized()
	var m := mat(aw, 2)
	for s in [-1.0, 1.0]:
		var mi := _mi(m)
		Vfx.root.add_child(mi)
		mi.global_position = pos + Vector3.UP * 0.62 + f * 0.32 + side * 0.12 * s
		mi.scale = Vector3(0.22, 0.13, 0.22)
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale", Vector3(0.5, 0.3, 0.5), 0.08)
		tw.tween_property(mi, "scale", Vector3(0.05, 0.05, 0.05), 0.22).set_delay(0.06)
		tw.tween_callback(mi.queue_free)
	Vfx.glint(pos + Vector3.UP * 0.62 + f * 0.35, pal(aw)["acc"], 0.9)


# ---------- 雾影 / 残像（英雄网格拷一份）----------

## 把 src 下所有可见的网格拷成一个静止的节点（带骨骼的配一份照抄当前姿势的骨架）。keep_mat = 用原来的材质（雾影要像「你还站在那儿」）；
## 否则整体换成雾（mode 0）。overlay = 叠一层雾的描边（mode 1）。返回 [节点, 描边材质]
static func ghost_copy(src: Node3D, aw: bool, keep_mat := true, overlay := true) -> Array:
	if not ok() or src == null or not is_instance_valid(src):
		return [null, null]
	var g := Node3D.new()
	Vfx.root.add_child(g)
	g.global_transform = Transform3D(Basis.IDENTITY, src.global_position)
	var skels := {}
	var om: ShaderMaterial = mat(aw, 1) if overlay else null
	var fill: ShaderMaterial = null if keep_mat else toon_mat(aw, false)      # 残像：赛璐璐平涂的剪影（不是半透明的雾色玻璃人）
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.has_meta("shenshi_ghost") or mi.has_meta("bd_part"):
			continue
		var anc: Node = mi.get_parent()
		var hidden := false
		while anc != null and anc != src:
			if anc is Node3D and not (anc as Node3D).visible:
				hidden = true
				break
			anc = anc.get_parent()
		if hidden:
			continue
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		var sk: Skeleton3D = _ghost_skel(mi, g, skels)
		if sk != null:
			c.skin = mi.skin
			c.skeleton = NodePath("..")
		elif mi.skin != null and DisplayServer.get_name() != "headless":
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				c.mesh = baked
		if keep_mat:
			c.material_override = mi.material_override
			if mi.material_override == null:
				for s in mi.get_surface_override_material_count():
					var sm := mi.get_surface_override_material(s)
					if sm != null:
						c.set_surface_override_material(s, sm)
		else:
			c.material_override = fill
		if om != null:
			c.material_overlay = om
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(sk if sk != null else g).add_child(c)
		c.global_transform = mi.global_transform
	return [g, om]


## 这块网格在拷贝里用的骨架（同一副只抄一次）；没骨架 / 关了 Vfx.ghost_skin 返回 null，照旧现烘。
## 不烘是因为烘一次要等显卡把顶点读回来，一道十几毫秒（PF-184，和 vfx._ghost_node 同一个办法）
static func _ghost_skel(mi: MeshInstance3D, g: Node3D, skels: Dictionary) -> Skeleton3D:
	if mi.skin == null or not Vfx.ghost_skin:
		return null
	var src := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if src == null:
		return null
	var sk: Skeleton3D = skels.get(src)
	if sk == null:
		sk = Vfx._ghost_skel(src, g)
		sk.global_transform = src.global_transform
		skels[src] = sk
	return sk


## 鬼影残像（百鬼爪每一抓留一道）：赛璐璐剪影的拷贝，dur 秒崩掉
static func afterimage(src: Node3D, aw: bool, dur := 0.45) -> void:
	var r := ghost_copy(src, aw, false, false)
	var g: Node3D = r[0]
	if g == null:
		return
	var m0: ShaderMaterial = null
	for c in g.find_children("*", "MeshInstance3D", true, false):      # 带骨架的那几块挂在骨架下面
		m0 = (c as MeshInstance3D).material_override as ShaderMaterial
		break
	# 动漫风的残像（smear）：实心的薰衣草剪影 + 墨线，按噪声一块块崩掉（不渐隐）
	var tw := g.create_tween()
	if m0 != null:
		tw.tween_method(func(x: float) -> void: set_dis(m0, x), 0.15, 1.0, dur).set_ease(Tween.EASE_IN)
	else:
		tw.tween_interval(dur)
	tw.tween_callback(g.queue_free)


# ---------- 吞魂 ----------

## 白雾裹人：雾团绕着 tgt（weakref 或位置）转 laps 圈、dur 秒；src_wr = 我（魂火往我这儿飞）
static func devour(tgt_wr: WeakRef, at: Vector3, src_wr: WeakRef, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := toon_mat(aw, false, 0.03)
	var root := Node3D.new()
	Vfx.root.add_child(root)
	var n := 6 if Vfx.lite else 10
	var parts: Array = []
	for k in n:
		var mi := _mi(m)
		root.add_child(mi)
		var s := randf_range(0.85, 1.15)
		mi.scale = Vector3(s, s * 0.75, s)
		parts.append(mi)
	m.set_shader_parameter("unit", 0.9)
	var fy0 := floor_at(at.x, at.z)
	QiFx.wave(Vector3(at.x, fy0 + 0.1, at.z) if at.y - fy0 < 4.0 else at, 3.2, pal(aw)["mid"], 0.4, true, 0.05)
	var p0 := at
	var fn := func(_nd: Node3D, _dt: float, t: float) -> bool:
		if not is_instance_valid(root):
			return false
		var tg: Variant = tgt_wr.get_ref() if tgt_wr != null else null
		var c := p0
		if tg != null and is_instance_valid(tg):
			c = Proj.aim_of(tg as Node3D)
		var u := clampf(t / dur, 0.0, 1.0)
		set_dis(m, maxf(1.0 - minf(t / 0.12, 1.0), smoothstep(0.82, 1.0, u)))      # 一下鼓出来，最后一块块崩掉
		var rr := lerpf(1.9, 1.05, u)
		for k in parts.size():
			var mi := parts[k] as MeshInstance3D
			var ang := t * 7.5 + TAU * float(k) / float(parts.size())
			# 一圈螺旋往上卷（人挡在镜头和目标之间时，上半截照样露出来）
			var hgt := fmod(float(k) * 0.37 + t * 0.9, 1.0) * 2.2 - 0.6
			mi.global_position = c + Vector3(cos(ang) * rr, hgt + sin(t * 3.0 + float(k)) * 0.15, sin(ang) * rr)
		if u >= 1.0:
			root.queue_free()
			return false
		return true
	drive(fn, dur + 0.5)


## 一缕魂火从 from 飞回 src（weakref 的人；没了就飞到 to_fallback）
static func soul(from: Vector3, src_wr: WeakRef, to_fallback: Vector3, aw: bool) -> void:
	if not ok():
		return
	var m := mat(aw, 2)
	var mi := _mi(m)
	Vfx.root.add_child(mi)
	mi.global_position = from
	mi.scale = Vector3.ONE * 0.32
	var side := Vector3(randf_range(-1.0, 1.0), randf_range(0.5, 1.2), randf_range(-1.0, 1.0))
	var acc := [0.0]
	var fn := func(_nd: Node3D, dt: float, t: float) -> bool:
		if not is_instance_valid(mi):
			return false
		var s: Variant = src_wr.get_ref() if src_wr != null else null
		var to := to_fallback
		if s != null and is_instance_valid(s):
			to = ((s as Node3D).call("center") as Vector3) if (s as Node3D).has_method("center") else (s as Node3D).global_position + Vector3.UP
		var u := clampf(t / 0.42, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		mi.global_position = from.lerp(to, e) + side * sin(u * PI) * 1.2
		acc[0] += dt
		if acc[0] > (0.08 if Vfx.lite else 0.05):
			acc[0] = 0.0
			puff(mi.global_position, 0.22, aw, 0.45, 0.1, 0.7)
		if u >= 1.0:
			mi.queue_free()
			Vfx.glint(to, pal(aw)["acc"], 0.8)
			return false
		return true
	drive(fn, 1.0)


## 吞完：雾一收 + 波动
static func devour_end(c: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	QiFx.wave(Vector3(c.x, floor_at(c.x, c.z) + 0.1, c.z) if c.y - floor_at(c.x, c.z) < 4.0 else c, 4.5 if big else 2.8, pal(aw)["mid"], 0.4, true, 0.05)
	Vfx.space_ring(c, 2.4 if big else 1.6, pal(aw)["acc"], 0.45, 0.05)
	if big:
		CgFx.ring_warp(c, Vector3.UP, 4.0, pal(aw)["hi"], 0.5, 0.07)
		mist_burst(c, 4.0, aw, true)


## 伸手一亮：鬼火从手上拉成一道线（吞魂起手）
static func reach_line(hand: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	Vfx._stroke(hand, to, pal(aw)["ink"], 0.22, 0.12, 0.12)
	Vfx._stroke(hand, to, pal(aw)["acc"], 0.11, 0.1, 0.12)
	Vfx._stroke(hand, to, pal(aw)["hi"], 0.04, 0.12, 0.1)


# ---------- 觉醒 R ----------

## 现身那一下：一道立着的大空间波动 + 雾炸开
static func appear(pos: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	CgFx.ring_warp(pos, dir, 2.6, pal(aw)["acc"], 0.45, 0.08)
	puff(pos, 0.9, aw, 0.7, 0.3, 1.0, 0.0, 0.3)
	Vfx.space_ring(pos, 1.6, pal(aw)["hi"], 0.35, 0.04)


## 漫画冲击帧（只本机，觉醒 R）
static func manga(center_world: Vector3, dur := 0.18, title := "") -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	Vfx.root.add_child(layer)
	var m := ShaderMaterial.new()
	m.shader = MANGA
	m.set_shader_parameter("k", 1.0)
	m.set_shader_parameter("invert", 1.0)
	m.set_shader_parameter("lines", 1.0)
	m.set_shader_parameter("seed", randf() * 50.0)
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	m.set_shader_parameter("bars", 0.0)
	m.set_shader_parameter("dim", 0.0)
	m.set_shader_parameter("sil", 0.0)
	var cp := Vector2(0.5, 0.55)
	if cam != null and not cam.is_position_behind(center_world):
		cp = (cam.unproject_position(center_world) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	m.set_shader_parameter("center", cp)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = m
	layer.add_child(rect)
	if title != "":
		# 竖排题字（照化龙 dragon_cine._title_show：右侧、毛笔字、反白帧上白字墨边）
		var n := title.length()
		var fs := int(vs.y * minf(0.2, 0.74 / float(n)))
		var lab := Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.add_theme_font_override("font", InkStyle.brush())
		lab.text = "
".join(title.split(""))
		lab.add_theme_font_size_override("font_size", fs)
		lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
		lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
		lab.add_theme_color_override("font_color", Color.WHITE)
		lab.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05))
		lab.size = Vector2(float(fs) * 1.6, vs.y)
		lab.position = Vector2(vs.x * 0.78 - float(fs) * 0.8, 0.0)
		layer.add_child(lab)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


# ---------- 预热 ----------

## 新着色器四种 mode × 两套配色各摆一个；动漫风的烟（bd_toon，墨线在主通道里）
static func warm_nodes() -> Array:
	var out: Array = []
	if not ok():
		return out
	for aw: bool in [false, true]:
		for mode in [1, 2]:
			out.append(_mi(mat(aw, mode)))
	# 第二版动漫风的烟：两套配色、平时 / 常驻外形两种
	for aw2: bool in [false, true]:
		for dk: bool in [false, true]:
			out.append(_mi(toon_mat(aw2, dk)))
	# 雾影描边的变体：叠在普通网格上（material_overlay）
	var b := MeshInstance3D.new()
	b.mesh = sphere()
	b.material_overlay = mat(false, 1)
	out.append(b)
	return out
