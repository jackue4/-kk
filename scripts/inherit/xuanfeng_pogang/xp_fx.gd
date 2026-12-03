extends RefCounted
## 旋风破罡（2026-12-02）的招式画面：本机和联机共用同一套静态函数（远端 remote_fx 照调）。设计 _tasks/inherit/xuanfeng_pogang/DESIGN.md 第七节。
##   blade / blade_fan     风刃：苍鸿那片新月（CgFx.crescent + blade_wave 三层色 + 勾边）换成风色，身后两条风丝，飞的时候自转
##   orbit_volley          觉醒 E 千风刃（远端版）：八道风刃绕身转 0.6 秒再朝一个方向飞散
##   warn                  预警圈（半径 = 判定半径）：外圈风带 + 往里收的内圈 + 往里收的平躺波动
##   pillar                风柱（xp_wind 龙卷 6 米）：从地里钻出、扬尘、碎块被卷上去；可以沿 path 走（觉醒 Z 龙卷柱）
##   spear                 破罡龙卷枪：横着的龙卷从 from 钻到 to（每 4 米一圈立着的空间波动 + 两侧墨色气浪弧），身后留一道地上的风痕
##   burst                 旋风身结束一炸 / 觉醒开场：平躺的气浪往外荡 + 一圈往外甩的风刃
##   giant                 九霄巨龙卷（14 米）
##   break_fx              罡碎：护体碎裂的一圈碎光 + 空间波动
##   eat_burst             吃下：脚下一圈风往外炸开、再往上卷成一根细龙卷收进身上
## 用户 12-02：「不要用实体建模，都用虚影」—— 这里没有一个实心块，风都是 xp_wind.gdshader 的风带 + 很淡的外壳。故意不写 class_name。

const XpWind := preload("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")


static func ok() -> bool:
	return XpWind.ok()


static func pal(aw: bool) -> Dictionary:
	return XpWind.pal(aw)


static func main(aw: bool) -> Color:
	return pal(aw)["mid"]


## 地面在哪：镜头架的 floor_fn（同 dragon_breath._floor）；没有就按 y = 0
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


## 人面朝哪（VoxelHero 外面那层 visual 只管偏航：本机 Player / 联机 remote_player 都有）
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


static func _cam_d(p: Vector3) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


## 墨色夹风色的断续气浪弧（air_tear.gdshader 换色；CgFx.tear 是墨黑夹暗红，和风撞色）
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", p["ink"])
	m.set_shader_parameter("col_b", p["mid"])
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx._fx_quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var z := (dir.normalized() + Vector3(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12), randf_range(-0.12, 0.12))).normalized()
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	var b := Basis(x, z.cross(x), z).rotated(z, randf() * TAU)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r0 * 2.0), pos)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(z, randf_range(-0.5, 0.5)).scaled(Vector3.ONE * r1 * 2.0), pos), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


# ---------- 风刃 ----------

static func blade_mat(aw: bool) -> ShaderMaterial:
	var p := pal(aw)
	return CgFx.wave_mat([p["streak"], p["mid"], p["lo"]], 0.9, 5.0)


## 一片风刃（没挂树）：新月 2 × size 米宽 + 身后两条风丝。本地 -Z = 去向（鼓出去的那一边）
static func blade_node(aw: bool, size := 1.3) -> Node3D:
	var root := Node3D.new()
	root.name = "XpBlade"
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx.crescent(150, 1)
	mi.material_override = blade_mat(aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * size
	mi.name = "Arc"
	root.add_child(mi)
	var sm := XpWind.mat(aw, 0.0, 0.7, 10.0)
	for sx: float in [-1.0, 1.0]:
		var tr := MeshInstance3D.new()
		tr.mesh = XpWind.strip(2.6 * size, 0.22 * size)
		tr.material_override = sm
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 风丝从两只角往后拖（strip 沿 -Z 长，转 180° 朝后）
		tr.transform = Transform3D(Basis(Vector3.UP, PI).rotated(Vector3.FORWARD, sx * 0.5), Vector3(sx * size * 0.62, 0.0, -size * 0.35))
		root.add_child(tr)
	return root


static func _blade_basis(dir: Vector3, tilt: float) -> Basis:
	var f := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-5 else Vector3.RIGHT
	return CgFx.arc_basis(f, side.rotated(f, tilt))


## 一道飞出去的风刃（只画；判定在 kit 里按同样的直线算）：从 from 沿 dir 飞 dist 米，速度 speed，边飞边自转、最后散掉
static func blade(from: Vector3, dir: Vector3, dist: float, speed: float, tilt: float, aw: bool, size := 1.3) -> void:
	if not ok():
		return
	var n := blade_node(aw, size)
	Vfx.root.add_child(n)
	var b := _blade_basis(dir, tilt)
	var f := dir.normalized()
	var dur := maxf(dist / maxf(speed, 1.0), 0.05)
	n.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.55), from)
	var arc := n.get_node("Arc") as MeshInstance3D
	var m := arc.material_override as ShaderMaterial
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(n, "global_transform", Transform3D(b.rotated(f, 1.6 * signf(tilt + 0.001)), from + f * dist), dur)
	tw.tween_property(n, "scale", Vector3.ONE * 1.12, dur * 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur * 0.4).set_delay(dur * 0.6)
	tw.chain().tween_callback(n.queue_free)
	# 沿路每 5 米（手机 9 米）一圈立着的小空间波动（风刃劈开空气）
	var gap := 9.0 if Vfx.lite else 5.0
	var k := 1
	while float(k) * gap < dist - 1.0:
		var at := from + f * gap * float(k)
		var dl := gap * float(k) / speed
		var tw2 := Vfx.root.create_tween()
		tw2.tween_interval(dl)
		tw2.tween_callback(func() -> void:
			if ok():
				CgFx.ring_warp(at, f, size * 1.2, main(aw), 0.3, 0.045))
		k += 1


## 一扇风刃：n 道，±spread 度散开
static func blade_fan(from: Vector3, dir: Vector3, n: int, spread_deg: float, dist: float, speed: float, aw: bool) -> void:
	if not ok():
		return
	var f := dir.normalized()
	for i in n:
		var off := 0.0 if n <= 1 else lerpf(-spread_deg, spread_deg, float(i) / float(n - 1))
		var d := f.rotated(Vector3.UP, deg_to_rad(off))
		# 平躺的月牙从身后看只剩一条线：中间那道斜 0.55 弧度，两边的各往外斜 1.0（三道摆成一把扇子）
		var tilt := 0.55 if absf(off) < 0.01 else signf(off) * 1.0
		blade(from + d * 0.6, d, dist, speed, tilt + randf_range(-0.08, 0.08), aw, 1.6)
	QiFx.wave(from, 2.2, main(aw), 0.3, false, 0.04)
	Vfx.shockwave(from + f * 0.8, f, main(aw), 0.7)


## 远端版的千风刃：n 道风刃绕 pos 转 orbit_t 秒，再各自朝 dir 那边（略散开）飞出去
static func orbit_volley(pos: Vector3, dir: Vector3, n: int, orbit_t: float, aw: bool) -> void:
	if not ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var dist := clampf(dir.length(), 8.0, 30.0)
	var holder := Node3D.new()
	holder.name = "XpOrbit"
	Vfx.root.add_child(holder)
	holder.global_position = pos
	var blades: Array = []
	for i in n:
		var b := blade_node(aw, 0.85)
		holder.add_child(b)
		blades.append(b)
	var hw: WeakRef = weakref(holder)
	var tw := holder.create_tween()
	tw.tween_method(func(t: float) -> void:
		var h: Variant = hw.get_ref()
		if h == null or not is_instance_valid(h):
			return
		for i in blades.size():
			var bn := blades[i] as Node3D
			if not is_instance_valid(bn):
				continue
			var a := TAU * float(i) / float(blades.size()) + t * 9.0
			var o := Vector3(cos(a), 0.15 * sin(a * 2.0), sin(a)) * 2.4
			var tang := Vector3(-sin(a), 0.0, cos(a))
			bn.transform = Transform3D(CgFx.arc_basis(tang, Vector3.UP), o), 0.0, orbit_t, orbit_t)
	tw.tween_callback(func() -> void:
		var h: Variant = hw.get_ref()
		if h == null or not is_instance_valid(h):
			return
		var c := (h as Node3D).global_position
		for i in blades.size():
			var bn := blades[i] as Node3D
			if not is_instance_valid(bn):
				continue
			var p := bn.global_position
			var d := (c + f * dist + Vector3(randf_range(-3.0, 3.0), randf_range(-0.8, 0.8), randf_range(-3.0, 3.0)) - p)
			blade(p, d.normalized(), d.length(), 34.0, randf_range(-0.6, 0.6), aw, 0.85)
		(h as Node).queue_free())


# ---------- 预警圈 ----------

## 地上一圈预警（半径 r = 判定半径），dur 秒；内圈往里收、外圈不动；之后自己散
static func warn(g: Vector3, r: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "XpWarn"
	Vfx.root.add_child(holder)
	holder.global_position = g + Vector3.UP * 0.06
	var m := XpWind.mat(aw, 0.0, 0.85, 8.0)
	var outer := MeshInstance3D.new()
	outer.mesh = XpWind.ring(r, 0.36)
	outer.material_override = m
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(outer)
	var m2 := XpWind.mat(aw, 0.0, 0.65, -8.0)
	var inner := MeshInstance3D.new()
	inner.mesh = XpWind.ring(r, 0.26)
	inner.material_override = m2
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(inner)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(inner, "scale", Vector3(0.15, 1.0, 0.15), maxf(dur, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(holder, "rotation:y", -2.5, maxf(dur, 0.05))
	tw.chain().tween_method(func(x: float) -> void:
		m.set_shader_parameter("age", x)
		m2.set_shader_parameter("age", x), 0.0, 1.0, 0.22)
	tw.chain().tween_callback(holder.queue_free)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.15, main(aw), dur, true, 0.04)
	return holder


# ---------- 风柱 ----------

## 风柱：g（地面）拔起一根 h 米高的龙卷，hold 秒后散；path ≠ 0 时 travel 秒里沿 path 走（觉醒 Z 的龙卷柱；本机由 kit 每帧挪，远端按 path 补间）
static func pillar(g: Vector3, h: float, hold: float, aw: bool, path := Vector3.ZERO, travel := 0.0) -> Node3D:
	if not ok():
		return null
	var w := XpWind.make(h, 0.9, 2.3, aw, XpWind.K_PILLAR)
	Vfx.root.add_child(w)
	w.global_position = g
	w.call("grow", 0.2)
	var tw := w.create_tween()
	if path.length_squared() > 0.01 and travel > 0.0:
		tw.tween_property(w, "global_position", g + path, travel)
		tw.tween_interval(maxf(hold - travel, 0.0))
	else:
		tw.tween_interval(maxf(hold, 0.05))
	tw.tween_callback(func() -> void: w.call("fade", 0.45))
	erupt(g, aw)
	return w


## 风柱钻出来那一下：碎块被卷上去 + 平躺气浪 + 扬尘
static func erupt(g: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.debris(g + Vector3.UP * 0.3, Vector3.UP, [Color(0.36, 0.35, 0.33), Color(0.5, 0.48, 0.44), p["lo"]], 6 if Vfx.lite else 12, 9.0, 1.0)
	Vfx.dust(g + Vector3.UP * 0.1, 6 if Vfx.lite else 10, 5.0, 1.4)
	QiFx.wave(g + Vector3.UP * 0.1, 4.2, main(aw), 0.45, false, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, 3.0, main(aw), 0.4, 0.06)


# ---------- 破罡龙卷枪 ----------

## 一根横着的龙卷（尖朝 +dir）：从 from 钻到 to，secs 秒；沿路每 4 米（手机 7 米）一圈立着的空间波动 + 两侧墨色气浪弧；到头散，地上留风痕
static func spear(from: Vector3, to: Vector3, secs: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var d := to - from
	var f := d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	var holder := Node3D.new()
	holder.name = "XpSpear"
	Vfx.root.add_child(holder)
	# 龙卷本地 +Y = 轴：转成沿 -f（漏斗粗的那头在后、尖在前）
	var up := -f
	var ref := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	var w := XpWind.make(4.6, 0.35, 1.7, aw, XpWind.K_SPEAR)
	w.set("spin", 16.0)
	holder.add_child(w)
	w.transform = Transform3D(Basis(x, up, z), f * 2.6)
	holder.global_position = from
	var tw := holder.create_tween()
	tw.tween_property(holder, "global_position", to, maxf(secs, 0.05))
	tw.tween_callback(func() -> void:
		if is_instance_valid(w):
			w.call("fade", 0.3)
		trace(from, to, aw))
	tw.tween_interval(0.35)
	tw.tween_callback(holder.queue_free)
	# 前锋
	var gap := 7.0 if Vfx.lite else 4.0
	var len := d.length()
	var k := 0
	while float(k) * gap <= len:
		var at := from + f * (gap * float(k) + 1.5) + Vector3.UP * 0.1
		var dl := secs * clampf(gap * float(k) / maxf(len, 0.1), 0.0, 1.0)
		var tw2 := Vfx.root.create_tween()
		tw2.tween_interval(dl)
		tw2.tween_callback(func() -> void:
			if not ok() or _cam_d(at) < 4.0:
				return
			CgFx.ring_warp(at, f, 2.4, main(aw), 0.42, 0.07)
			tear(at, f, 1.6, 3.6, 0.45, aw))
		k += 1
	QiFx.wave(from, 3.0, main(aw), 0.3, false, 0.05)
	return holder


## 龙卷枪的蓄势（0.3 秒前摇 = PvP 的读招）：身前风往里收 —— 一根横着的小龙卷在手前从细长到粗、往里收的平躺气浪 + 往里吸的风刃碎丝
static func spear_windup(pos: Vector3, dir: Vector3, secs: float, aw: bool) -> void:
	if not ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var holder := Node3D.new()
	holder.name = "XpWindup"
	Vfx.root.add_child(holder)
	var up := -f
	var ref := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	var w := XpWind.make(2.4, 0.18, 1.1, aw, XpWind.K_SPEAR)
	w.set("spin", 22.0)
	holder.add_child(w)
	w.transform = Transform3D(Basis(x, up, z), f * 1.4)
	holder.global_position = pos
	holder.scale = Vector3(0.2, 1.6, 0.2)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, maxf(secs, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(w):
			w.call("fade", 0.12))
	tw.tween_interval(0.15)
	tw.tween_callback(holder.queue_free)
	QiFx.wave(pos, 3.2, main(aw), secs, true, 0.06)
	CgFx.needles(pos + f * 1.0, -f, 3, main(aw), false, 3.0, secs, 0.07, 14)


## 地上一道风痕（慢慢散）：from → to 贴地
static func trace(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	var a := Vector3(from.x, floor_at(from.x, from.z) + 0.05, from.z)
	var b := Vector3(to.x, floor_at(to.x, to.z) + 0.05, to.z)
	if from.y - a.y > 3.0 or to.y - b.y > 3.0:
		return      # 在天上钻的：地上不留
	var d := b - a
	if d.length() < 1.0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = XpWind.strip(d.length(), 1.8)
	var m := XpWind.mat(aw, 0.0, 0.6, 4.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var f := d.normalized()
	var x := Vector3.UP.cross(-f).normalized()
	mi.global_transform = Transform3D(Basis(x, Vector3.UP, -f).orthonormalized(), a)
	var tw := mi.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.9)
	tw.tween_callback(mi.queue_free)


# ---------- 一炸 / 巨龙卷 / 罡碎 / 吃下 ----------

## 旋风身结束 / 觉醒开场：平躺气浪往外荡 + 一圈往外甩的风刃 + 冲击环
static func burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	var low := pos.y - g.y < 3.0
	QiFx.wave((g if low else pos) + Vector3.UP * 0.1, r * 1.5, main(aw), 0.5, false, 0.06)
	var n := 5 if Vfx.lite else 8
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.3
		var d := Vector3(cos(a), 0.05, sin(a))
		if _cam_d(pos + d * r) < 4.0:
			continue
		blade(pos + d * 0.5, d, r * 1.4, 24.0, randf_range(-0.5, 0.5), aw, 0.9)
	Vfx.shockwave(pos, Vector3.UP, main(aw), 1.1)
	if low:
		Vfx.dust(g + Vector3.UP * 0.1, 8 if Vfx.lite else 14, 6.0, 1.3)


## 九霄巨龙卷：center 处 rise 秒长到 14 米，之后 hold 秒散
static func giant(center: Vector3, rise: float, hold: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var g := Vector3(center.x, floor_at(center.x, center.z), center.z)
	var w := XpWind.make(14.0, 2.2, 6.2, aw, XpWind.K_GIANT)
	Vfx.root.add_child(w)
	w.global_position = g
	w.call("grow", rise * 0.8)
	var tw := w.create_tween()
	tw.tween_interval(maxf(rise + hold, 0.1))
	tw.tween_callback(func() -> void: w.call("fade", 0.6))
	QiFx.wave(g + Vector3.UP * 0.1, 12.0, main(aw), rise, true, 0.06)
	erupt(g, aw)
	return w


## 罡碎：护体碎裂 —— 一圈往外迸的碎光（亮白 + 风色 + 墨）+ 朝镜头的空间波动 + 一把针
static func break_fx(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.debris(pos, Vector3.UP, [p["hi"], p["mid"], p["ink"]], 8 if Vfx.lite else 16, 8.0, 0.7)
	Vfx.space_ring(pos, 2.4, p["mid"], 0.45, 0.06)
	CgFx.needles(pos, Vector3.UP, 1, p["mid"], false, 2.6, 0.3, 0.06, 14 if Vfx.lite else 24)
	Vfx.glint(pos, p["hi"], 1.4)


## 吃下 / 觉醒开场：脚下一圈风往外炸开，再往上卷成一根细龙卷收进身上
static func eat_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	var base := g if pos.y - g.y < 2.5 else pos - Vector3.UP * 1.0
	QiFx.wave(base + Vector3.UP * 0.1, 4.5, main(aw), 0.45, false, 0.06)
	var w := XpWind.make(3.4, 0.25, 1.1, aw, XpWind.K_MINI)
	Vfx.root.add_child(w)
	w.global_position = base
	w.call("grow", 0.25)
	var tw := w.create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(w, "scale", Vector3(0.15, 0.55, 0.15), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: w.call("fade", 0.15))
	CgFx.ring_warp(pos, Vector3.UP, 2.4, main(aw), 0.4, 0.05)


## 漫画冲击帧（只本机、终结那一下）：shaders/manga_frame.gdshader，0.18 秒
static func manga(center_world: Vector3, dur := 0.18) -> void:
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
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


## 预热：风的三种材质（xp_wind）+ 风刃（blade_wave 换色，苍鸿的预热里编过同一个着色器，这里再摆一份风色的）
static func warm_nodes() -> Array:
	var out: Array = XpWind.warm_nodes()
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	out.append(blade_node(false, 0.6))
	return out
