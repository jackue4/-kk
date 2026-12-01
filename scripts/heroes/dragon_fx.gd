extends RefCounted
## 化龙果实的画面库（2026-11-26，特效工作者；接口见 _tasks/fruit/DESIGN.md 的 DragonFx 段）。只管看的：
## 不炸场景（blast / trench 由 kit 调）、不动镜头（fov_punch / trauma / impact 由 kit 调）、不放声音。
## 两套颜色（pal(aw)）：平时 = 苍青龙焰（白芯 / 青 / 深蓝 / 墨蓝边，配神龙模型的蓝白金）；觉醒 = 金赤神焰（白芯 / 金 / 赤 / 墨红边）。
## 都带一道深色的勾边：亮地面（试剑台的白石地）、暗天空上都读得出形状。
##   breath           龙息：一串离散的火团（dragon_breath.gd + dragon_fire.gdshader），不是粗光柱
##   claw / claw_hit  龙爪：三道平行的爪痕（新月刀光的配色版 + 细一号的网格）+ 往前撕开的一道 + 针芒 + 爪上的龙焰
##   tail_sweep       神龙摆尾：贴地扫一圈的平躺大月弧 + 扫过处的龙焰 + 地面空间波动 + 拱起的石环 + 尘土
##   roar             龙吟：往前一串立着的世界空间波动圈 + 金白的破空弧 + 冲击环 + 声浪针芒（+ 桌面档的空间裂缝）
##   transform_burst  吃果实化龙：体内炸开的龙色气罩 + 地面波动 + 往上窜的细光 + 绕身盘上去的龙焰 + 鳞片似的光点
##   charge_trail     召出来的龙冲锋 / 飞行：沿身体的残影、龙焰、破空弧、音爆（跟着节点，节点没了自己停）
##   dive_impact      神龙砸地：最大的一下 —— 落地冲击 + 碎石 + 两圈地面波动 + 平躺的空间波动 + 空间裂纹 + 火莲 + 拔地的焰舌 + 石环 + 焦痕
## 不放 static var（缓存挂 Vfx.root 的 meta）。故意不写 class_name：用 preload 引用。

const Breath := preload("res://scripts/heroes/dragon_breath.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const WAVE := preload("res://shaders/blade_wave.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")

const ROCK := [Color(0.42, 0.43, 0.47), Color(0.32, 0.33, 0.37), Color(0.55, 0.55, 0.58), Color(0.25, 0.26, 0.3)]


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


# ---------- 颜色 ----------

## {core 白芯, edge 焰色（亮）, body 焰身（深）, dark 墨边} + main（空间波动 / 灯光的主色）、gold（神龙的金）
static func pal(aw: bool) -> Dictionary:
	var p: Dictionary = Breath.default_pal(aw)
	p["main"] = Color(1.0, 0.5, 0.14) if aw else Color(0.36, 0.78, 1.0)
	p["gold"] = Color(1.0, 0.82, 0.32)
	return p


## 新月刀光着色器（blade_wave）用的三层：[刃线, 刀身, 暗部]
static func blade3(aw: bool) -> Array:
	if aw:
		return [Color(1.0, 0.93, 0.66), Color(1.0, 0.42, 0.08), Color(0.24, 0.02, 0.02)]
	return [Color(0.9, 0.99, 1.0), Color(0.12, 0.5, 1.0), Color(0.01, 0.04, 0.2)]


# ---------- 内部小件 ----------

## 一个画面驱动节点（dragon_breath.gd，不喷）：tick(节点, dt, t) -> bool 每帧调，返回 false 就停
static func _driver(aw: bool, tick: Callable) -> Node3D:
	var nd: Node3D = Breath.new()
	nd.set("pal", pal(aw))
	nd.set("aw", aw)
	nd.set("tick_fn", tick)
	Vfx.root.add_child(nd)
	return nd


## 爪痕的网格：比刀光细得多的一弯（两头尖、偏后段最粗），沿外缘同样立着一道光幕（不然从身后看只剩一条线）
static func _claw_mesh() -> ArrayMesh:
	var key := "dfx_claw"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 22
	var half := deg_to_rad(120.0) * 0.5
	var rows: Array = []
	for i in seg + 1:
		var u := float(i) / float(seg)
		var a := lerpf(-half, half, u)
		var w := 0.2 * pow(sin(PI * u), 0.8) * (0.35 + 0.65 * u)
		var h := w * 0.7
		var dirv := Vector3(sin(a), 0.0, -cos(a))
		rows.append([dirv, dirv * (1.0 - maxf(w, 0.01)), u, dirv * (1.0 - w * 0.15) + Vector3.UP * h, dirv * (1.0 - w * 0.15) - Vector3.UP * h])
	for i in seg:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		var u0 := float(r0[2])
		var u1 := float(r1[2])
		var quad: Array = [[r0[0], Vector2(u0, 1.0)], [r1[0], Vector2(u1, 1.0)], [r1[1], Vector2(u1, 0.0)],
				[r0[0], Vector2(u0, 1.0)], [r1[1], Vector2(u1, 0.0)], [r0[1], Vector2(u0, 0.0)],
				[r0[0], Vector2(u0, 0.88)], [r1[0], Vector2(u1, 0.88)], [r1[3], Vector2(u1, 0.1)],
				[r0[0], Vector2(u0, 0.88)], [r1[3], Vector2(u1, 0.1)], [r0[3], Vector2(u0, 0.1)],
				[r0[0], Vector2(u0, 0.88)], [r1[4], Vector2(u1, 0.1)], [r1[0], Vector2(u1, 0.88)],
				[r0[0], Vector2(u0, 0.88)], [r0[4], Vector2(u0, 0.1)], [r1[4], Vector2(u1, 0.1)]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(q[1])
			st.add_vertex(q[0])
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 一弯新月（CgFx.slash 的配色版）：圆心 center、朝 fwd 鼓出去、沿 swing 扫过；mesh = 新月 / 爪痕网格
static func _arc(mesh: Mesh, center: Vector3, fwd: Vector3, swing: Vector3, radius: float, b3: Array, dur := 0.26, fly := 0.0, spin := 0.66) -> void:
	var b := CgFx.arc_basis(fwd, swing)
	var y := b.y
	var m := CgFx.wave_mat(b3, 0.8, 4.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var f := fwd.normalized()
	mi.global_transform = Transform3D(b.rotated(y, spin * 0.76).scaled(Vector3.ONE * radius * 0.82), center)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(y, -spin * 0.24).scaled(Vector3.ONE * radius * 1.1), center + f * fly), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## 一道长斩线（CgFx.cut 的配色版）：墨色衬底 + 焰色 + 白芯
static func _cut(pos: Vector3, dir: Vector3, length: float, p: Dictionary, hold := 0.05, k := 1.0) -> void:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.RIGHT
	var a := pos - d * length * 0.5
	var b := pos + d * length * 0.5
	Vfx._stroke(a, b, p["dark"], 0.46 * k, hold + 0.05, 0.2)
	Vfx._stroke(a, b, p["edge"], 0.24 * k, hold, 0.22)
	Vfx._stroke(a, b, p["core"], 0.08 * k, hold + 0.02, 0.16)


## 破空的气浪圈（CgFx.tear 的配色版：air_tear.gdshader 的 col_a 主色 / col_b 夹色）
static func _tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, ca: Color, cb: Color, a := 0.92) -> void:
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", a)
	m.set_shader_parameter("col_a", ca)
	m.set_shader_parameter("col_b", cb)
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


## 碎石 / 尘土（落在 pos.y 的地面上：Vfx.debris / dust 默认落到 y = 0）
static func _rocks(pos: Vector3, dir: Vector3, n: int, speed: float, size: float, dust := false) -> void:
	if Vfx.mute >= 2:
		return
	var d: Node = Vfx.DEBRIS.new()
	d.set("floor_y", pos.y)
	Vfx.root.add_child(d)
	if Vfx.lite:
		n = maxi(n / 2, 4)
	if dust:
		d.call("dust", pos, n, speed, size)
	else:
		d.call("burst", pos + Vector3.UP * 0.3, dir, ROCK, n, speed, size)


## 贴地的一圈细环（Vfx 的线环面片）
static func _ground_ring(pos: Vector3, color: Color, r0: float, r1: float, dur: float, delay := 0.0) -> void:
	var ring := Vfx._sprite(pos + Vector3.UP * 0.07, color, 1, r0, false)
	ring.rotation.x = -PI * 0.5
	Vfx._fade(ring, Vector3.ONE * r1, dur, delay)


## 拱起来的石块：石头色为主，掺两块被龙焰映了色的（别用纯色方块，像玩具）
static func _stones(p: Dictionary) -> Array:
	var out: Array = ROCK.duplicate()
	out.append((ROCK[0] as Color).lerp(p["edge"], 0.12))
	out.append((ROCK[1] as Color).lerp(p["body"], 0.1))
	return out


## 镜头离 p 多远（没有镜头 = 很远）
static func _cam_d(p: Vector3) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null else null
	return cam.global_position.distance_to(p) if cam != null else 1e9


## 拱起来的一圈石块（HeroFx.block_ring 的照抄版）：离镜头 near 米以内的那几块不放（贴着镜头冒出来的石块会糊满半个屏幕）
static func block_ring_cam(pos: Vector3, r: float, colors: Array, n: int, size := 0.7, rise := 1.2, hold := 0.5, near := 4.0) -> void:
	if not HeroFx.ok() or colors.is_empty():
		return
	if Vfx.lite:
		n = int(ceil(float(n) * 0.6))
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.12, 0.12)
		var o := Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.9, 1.08)
		if _cam_d(pos + o + Vector3.UP * 0.5) < near:
			continue
		var sz := size * randf_range(0.7, 1.35)
		var col: Color = colors[i % colors.size()]
		var mi := HeroFx.block(HeroFx.cube_mesh(), pos + o + Vector3(0.0, -sz, 0.0), Vector3(cos(a + 0.6), 0.0, sin(a + 0.6)), col, sz, 1.0)
		mi.rotation.x = randf_range(-0.5, 0.5)
		mi.rotation.z = randf_range(-0.5, 0.5)
		var top := pos + o + Vector3(0.0, rise * randf_range(0.55, 1.0) - sz * 0.3, 0.0)
		var tw := mi.create_tween()
		tw.tween_property(mi, "global_position", top, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(hold * randf_range(0.7, 1.2))
		tw.tween_property(mi, "global_position", pos + o + Vector3(0.0, -sz * 1.2, 0.0), 0.5).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


static func _later(sec: float, fn: Callable) -> void:
	if sec <= 0.0:
		fn.call()
		return
	var tw := Vfx.root.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(fn)


static func _warp(pos: Vector3, k: float) -> void:
	if Vfx.warp_k < k:
		Vfx.warp_pos = pos
		Vfx.warp_k = k


# ---------- 龙息 ----------

## 龙息：mouth_fn() -> Vector3 嘴在哪、dir_fn() -> Vector3 往哪喷（每帧取，可以边喷边转）；dur 秒后自己收。
## 返回 dragon_breath.gd 节点：kit 读它的 impact_pos / impact_ground（这一帧火流打到哪）判伤害、犁沟；
## 觉醒的火流里裹着火球（fireballs），每个火球到落点炸开时发 orb_burst(pos) 信号；提前收调 stop()；喷完发 finished。
## 想让火流在人身上溅开：给节点设 hit_fn = (from, to) -> Vector3 或 null；地面高度默认借镜头的 floor_fn（可以设 floor_fn 覆盖）。
static func breath(mouth_fn: Callable, dir_fn: Callable, aw: bool, dur: float, reach: float, width: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var nd: Node3D = Breath.new()
	nd.set("pal", pal(aw))
	nd.set("aw", aw)
	nd.set("stream", true)
	nd.set("mouth_fn", mouth_fn)
	nd.set("dir_fn", dir_fn)
	nd.set("dur", dur)
	nd.set("reach", reach)
	nd.set("width", width)
	nd.set("fireballs", aw)
	Vfx.root.add_child(nd)
	return nd


## 吸气那一下（喷之前 0.25 秒的「仰头一吸」）：嘴前一圈往里收的空间波动 + 往嘴里收的细光
static func inhale(mouth: Vector3, fwd: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	QiFx.wave(mouth + f * 0.4, 4.5, p["main"], 0.3, true, 0.07)
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var rx := cam.global_basis.x if cam != null else Vector3.RIGHT
	var uy := cam.global_basis.y if cam != null else Vector3.UP
	var n := 12 if not Vfx.lite else 6
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.2, 0.2)
		var d := rx * cos(a) + uy * sin(a)
		var from := mouth + f * 1.6 + d * randf_range(2.2, 3.4)
		var c: Color = p["dark"] if i % 3 == 0 else p["edge"]
		Vfx._ray(from, (mouth - from).normalized(), c, 1.1, 0.12 if i % 3 == 0 else 0.08, from.distance_to(mouth) - 0.8, 0.24)
	CgFx.ring_warp(mouth + f * 0.8, f, 2.2, p["main"], 0.3, 0.06)
	# 往嘴里收的几缕火：从外圈飞进来、越收越小
	var m := 14 if not Vfx.lite else 7
	var tick := func(nd: Variant, _dt: float, _t: float) -> bool:
		for i in m:
			var a := TAU * float(i) / float(m) + randf() * 0.4
			var d := rx * cos(a) + uy * sin(a)
			var from := mouth + f * randf_range(1.2, 2.2) + d * randf_range(2.0, 3.0)
			var life := randf_range(0.2, 0.26)
			nd.puff(from, (mouth - from) / life, life, 0.55, 0.12, 0.9, 1.6, 0.0, 0.0, 0.95)
		return false
	_driver(aw, tick)
	Vfx.glint(mouth, p["core"], 1.1)


# ---------- 龙爪 ----------

## 一记龙爪：三道平行的爪痕（沿 swing 斜撕，朝 fwd 鼓出去）+ 往前撕开的三道细线 + 针芒 + 爪上燃着的龙焰 + 一小圈空间波动。
## scale 1 = 人形的爪（爪痕半径约 2 米）；觉醒的爪痕更大，还往前飞出一截
static func claw(pos: Vector3, fwd: Vector3, swing: Vector3, aw: bool, scale := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var b3 := blade3(aw)
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var b := CgFx.arc_basis(f, swing)
	var nrm := b.y
	var sx := b.x
	var r := (2.7 if aw else 2.35) * scale
	var gap := (0.62 if aw else 0.55) * scale
	var mesh := _claw_mesh()
	for i in 3:
		var off := nrm * gap * float(i - 1)
		var c := pos + off - f * r * 0.55
		_later(0.025 * float(i), _arc.bind(mesh, c, f, sx, r, b3, 0.24 + 0.03 * float(i), 0.0, 0.8))
		if aw:
			_later(0.06 + 0.025 * float(i), _arc.bind(mesh, c + f * 0.4, f, sx, r * 1.15, b3, 0.34, 6.5 * scale, 0.2))
		# 往前撕开的一道细线（墨色衬底 + 焰色）
		var s0 := pos + off + f * 0.2
		Vfx._ray(s0, f, p["dark"], 2.4 * scale, 0.13 * scale, (6.0 if aw else 3.8) * scale, 0.26)
		Vfx._ray(s0, f, p["edge"], 2.2 * scale, 0.06 * scale, (6.0 if aw else 3.8) * scale, 0.24)
	Breath.needles_p(pos + f * 0.6, (sx + f * 0.7).normalized(), 3, p, 2.6 * scale, 0.32, 0.07, 14)
	CgFx.ring_warp(pos + f * 1.2, f, 1.7 * scale, p["main"], 0.36, 0.06)
	# 爪上燃着的龙焰：沿三道爪痕各几团，顺着撕的方向甩出去
	var licks := 4 if not Vfx.lite else 2
	var tick := func(nd: Variant, _dt: float, t: float) -> bool:
		if t > 0.0:
			for i in 3:
				var off := nrm * gap * float(i - 1)
				for k in licks:
					var u := (float(k) + 0.5) / float(licks) - 0.5
					var at := pos + off + sx * u * r * 1.3 + f * (0.3 + absf(u) * -0.4) * r
					nd.puff(at, (sx * 0.6 + f).normalized() * randf_range(5.0, 8.0) * scale + Vector3.UP * 1.0, randf_range(0.28, 0.38),
							0.25 * scale, 0.75 * scale, 0.75, 1.4, 2.0, 2.0, 0.95)
		return false
	_driver(aw, tick)
	if aw:
		Vfx.space_ring(pos + f * 2.0, 2.4 * scale, p["main"], 0.4, 0.06)


## 爪子撕中人的那一下：三道平行的斜斩线（墨衬 + 焰色 + 白芯）+ 迸开的针芒 + 一小把龙焰 + 一小圈立着的空间波动。
## heavy（收尾 / 下劈）：再来交叉的一道、针更多更长、冲击环、热浪、桌面档的空间裂纹、破空弧。镜头的事 kit 自己做
static func claw_hit(pos: Vector3, dir: Vector3, aw: bool, heavy := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var side := d.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(d).normalized()
	# 斜着撕：从右上到左下
	var s := (side * 0.62 - up * 0.78).normalized()
	var perp := s.cross(d).normalized()
	var k := (1.25 if aw else 1.0) * (1.25 if heavy else 1.0)
	for i in 3:
		_cut(pos + perp * 0.42 * k * float(i - 1), s, 3.4 * k, p, 0.05 + 0.015 * float(i), 1.1 * k)
	Breath.needles_p(pos, (d + up * 0.3).normalized(), 3, p, 2.8 * k, 0.32, 0.08, 16)
	Breath.needles_p(pos, -s, 3, p, 1.8 * k, 0.28, 0.06, 10)
	var star := Vfx._sprite(pos, p["core"], 0, 1.0 * k)
	Vfx._fade(star, Vector3.ONE * 3.6 * k, 0.18)
	CgFx.ring_warp(pos, d, 1.6 * k, p["main"], 0.36, 0.07)
	Vfx.flash_light(pos, p["edge"], 1.4 * k, 6.0, 0.18)
	var n := 6 if not heavy else 12
	if Vfx.lite:
		n /= 2
	var tick := func(nd: Variant, _dt: float, _t: float) -> bool:
		for i in n:
			var a := TAU * float(i) / float(n) + randf() * 0.6
			var o := (side * cos(a) + up * sin(a))
			nd.puff(pos + o * 0.3, (o * 0.8 + d * 0.7).normalized() * randf_range(5.0, 9.0) * k, randf_range(0.3, 0.42),
					0.3 * k, 0.9 * k, 0.8, 1.4, 3.0, 3.0, 1.0)
		return false
	_driver(aw, tick)
	if heavy:
		_cut(pos, (up * 0.8 + side * 0.35).normalized(), 3.8 * k, p, 0.04, 0.9 * k)
		Breath.needles_p(pos, d, 1, p, 3.4 * k, 0.4, 0.08, 22)
		Vfx.shockwave(pos, d, p["main"], 1.5 * k)
		Vfx.space_ring(pos, 2.4 * k, p["main"], 0.42, 0.07)
		_tear(pos, d, 0.8 * k, 2.8 * k, 0.42, p["dark"], p["edge"])
		if not Vfx.lite:
			Vfx.space_crack(pos, p["main"], 1.4 * k, 4 if aw else 3, 0.42, 0.3)


# ---------- 神龙摆尾 ----------

## 贴地横扫：center = 地面上的圆心（脚下），从身后起扫 span_deg 度（360 = 一整圈，0.32 秒扫完）。
## 一路是平躺的大月弧（尾巴扫过的刃）+ 贴地卷起的龙焰 + 尘土，扫完地面一圈空间波动、石环拱起、地上一圈针芒
static func tail_sweep(center: Vector3, fwd: Vector3, radius: float, aw: bool, span_deg := 360.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var b3 := blade3(aw)
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD
	var span := deg_to_rad(clampf(span_deg, 30.0, 720.0))
	var a0 := atan2(f.x, f.z) + PI - span * 0.5 if span_deg < 359.0 else atan2(f.x, f.z) + PI
	var dur := 0.32 * clampf(span_deg / 360.0, 0.45, 2.0)
	var steps := maxi(int(ceil(span_deg / 40.0)), 2)
	var st := {"done": 0, "fire": 0.0}
	var lite := Vfx.lite
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		var u := clampf(t / dur, 0.0, 1.0)
		var a := a0 + span * u
		var rd := Vector3(sin(a), 0.0, cos(a))
		var tg := Vector3(cos(a), 0.0, -sin(a))
		# 平躺的月弧：每扫过 40 度放一弯，前后叠着连成一圈
		var want := int(floor(u * float(steps)))
		while int(st["done"]) <= mini(want, steps - 1):
			var i := int(st["done"])
			var ua := (float(i) + 0.5) / float(steps)
			var aa := a0 + span * ua
			var rr := Vector3(sin(aa), 0.0, cos(aa))
			var tt := Vector3(cos(aa), 0.0, -sin(aa))
			# 扫到镜头跟前的那一段不放月弧 / 尘土（贴着镜头的一大弯会糊满下半个屏幕，尾巴的形状反倒看不出来）
			var near := _cam_d(center + rr * radius * 0.9 + Vector3.UP * 0.4) < 4.5
			var cam3 := Vfx.root.get_viewport().get_camera_3d()
			if cam3 != null:
				var tc := cam3.global_position - center
				tc.y = 0.0
				if tc.length() < radius * 1.6 + 2.0 and tc.normalized().dot(rr) > 0.2:
					near = true      # 镜头那一侧的半圈（镜头离圆心不远时）：一大弯贴着镜头扫过去，只剩满屏的蓝弧
			if not near:
				_arc(CgFx.crescent(70, 0), center + Vector3.UP * 0.35, rr, tt, radius * 1.05, b3, 0.3, 0.0, 0.5)
			if i % 2 == 0 and not near:
				_rocks(center + rr * radius * 0.85, rr + Vector3.UP * 0.4, 6, 5.0, 1.1, true)
			if i % 3 == 0:
				nd.scorch(center + rr * radius * randf_range(0.6, 0.85), radius * 0.38, 0.8)
			st["done"] = i + 1
		# 扫过处的龙焰：贴地、顺着扫的方向卷出去
		st["fire"] = float(st["fire"]) + dt * (110.0 if not lite else 50.0)
		while float(st["fire"]) >= 1.0 and u < 1.0:
			st["fire"] = float(st["fire"]) - 1.0
			var rk := randf_range(0.5, 1.05)
			var ab := a - randf_range(0.0, 0.25)
			var rb := Vector3(sin(ab), 0.0, cos(ab))
			var at := center + rb * radius * rk + Vector3.UP * randf_range(0.15, 0.5)
			if _cam_d(at) < 3.0:
				continue
			nd.puff(at, tg * randf_range(4.0, 8.0) + rb * randf_range(1.0, 3.5) + Vector3.UP * randf_range(1.0, 3.0),
					randf_range(0.42, 0.62), radius * 0.08, radius * randf_range(0.17, 0.26), randf_range(0.5, 0.9), 1.7, 2.4, 4.5, 1.0)
		return u < 1.0
	_driver(aw, tick)
	var g := center + Vector3.UP * 0.12
	QiFx.wave(g, radius * 1.55, p["main"], 0.6, false, 0.09, 0.05, 0.7)
	_ground_ring(g, p["core"], radius * 0.4, radius * 2.3, 0.4, 0.04)
	_ground_ring(g, p["edge"], radius * 0.3, radius * 1.8, 0.5, 0.1)
	Breath.needles_p(center + Vector3.UP * 0.45, Vector3.UP, 2, p, radius * 1.25, 0.42, 0.1, 28)
	var stones := _stones(p)
	_later(dur * 0.5, block_ring_cam.bind(center, radius * 0.82, stones, 14, 0.85, 1.5, 0.35))
	if radius >= 8.0:
		_later(dur * 0.85, block_ring_cam.bind(center, radius * 1.15, stones, 16, 1.0, 1.9, 0.3))
	Vfx.flash_light(center + Vector3.UP, p["edge"], 1.6, radius * 1.6, 0.3)


# ---------- 龙吟 ----------

## 龙吟：从 mouth 朝 fwd 一串立着的世界空间波动圈一圈比一圈大、一圈比一圈远（声浪往前推）+ 破空的金白气浪弧 +
## 嘴前的冲击环 + 往前迸的一把声浪针芒 + 嘴里喷出的一小口龙焰；桌面档再裂两道空间裂纹。power 1 = 普通的一吼（往前约 12 米）
## soft（2026-11-26 审查）：近景里放（化龙中觉醒的龙吟开场，镜头就贴在人跟前）—— 空间波动从嘴前 1.5 米才起、强度压到 0.035，
## 不叠屏幕扭曲：好几层扭曲叠在人身上时人像是半透明 / 重影
static func roar(mouth: Vector3, fwd: Vector3, aw: bool, power := 1.0, soft := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var n := 5 if not Vfx.lite else 3
	var ca: Color = Color(1.0, 0.97, 0.88) if not aw else Color(1.0, 0.86, 0.4)
	var cb: Color = p["gold"] if not aw else p["body"]
	var o0 := 1.5 if soft else 0.0
	for i in n:
		var at := mouth + f * (o0 + (1.2 + 2.9 * float(i)) * power)
		var r := (1.8 + 1.5 * float(i)) * power
		_later(0.065 * float(i), CgFx.ring_warp.bind(at, f, r, p["main"], 0.5, 0.035 if soft else 0.085))
		if i < 3 or not Vfx.lite:
			_later(0.065 * float(i), _tear.bind(at, f, r * 0.5, r * 1.15, 0.5, ca if i % 2 == 0 else p["dark"], cb, 0.9))
	Vfx.shockwave(mouth + f * 0.8, f, p["main"], 1.6 * power)
	Breath.needles_p(mouth + f * 0.6, f, 0, p, 7.0 * power, 0.42, 0.1, 22)
	Breath.needles_p(mouth + f * 0.6, f, 3, p, 10.0 * power, 0.36, 0.08, 14)
	var star := Vfx._sprite(mouth + f * 0.5, p["core"], 0, 1.4 * power)
	Vfx._fade(star, Vector3.ONE * 5.0 * power, 0.22)
	if soft:
		# 复审：近景里 2.2 的灯就贴在脸前 1 米，人整个刷成奶黄、脸没有明暗 —— 灯放到嘴前 3 米、弱一半多
		Vfx.flash_light(mouth + f * 3.0 + Vector3.UP * 0.5, p["main"], 0.9 * power, 7.0 * power, 0.3)
	else:
		Vfx.flash_light(mouth + f, p["main"], 2.2 * power, 10.0 * power, 0.3)
	if not soft:
		_warp(mouth + f * 3.0, 0.03 if aw else 0.022)
	if not Vfx.lite:
		Vfx.space_crack(mouth + f * (2.2 + o0), p["main"], 1.5 * power, 3 if aw else 2, 0.5, 0.35)
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(f).normalized()
	var m := 9 if not Vfx.lite else 5
	var tick := func(nd: Variant, _dt: float, _t: float) -> bool:
		for i in m:
			var a := TAU * float(i) / float(m) + randf() * 0.5
			var o := side * cos(a) + up * sin(a)
			nd.puff(mouth + f * 0.4 + o * 0.3, (f * 0.8 + o * 0.75).normalized() * randf_range(10.0, 15.0) * power, randf_range(0.26, 0.34),
					0.2 * power, 0.7 * power, 0.9, 2.2, 4.0, 0.5, 0.9)
		return false
	_driver(aw, tick)


# ---------- 化龙 ----------

## 吃果实化龙的那一下：pos = 身体中心（胸口）。龙色的气罩从体内炸开 + 脚下一圈地面波动 + 一圈往上窜的细光 +
## 一缕龙焰绕着身子盘上去 + 鳞片似的光点迸开
static func transform_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	# 2026-11-26 审查：气罩 0.72 → 0.28（原来涨到 ~8 米、把跟随镜头罩在里面，兼容渲染器里整屏一层白膜）；地面波动 8 米 / 0.09 → 6 米 / 0.04（整片地都在扭）
	# 复审：气罩（QiFx.burst）整个去掉 —— 0.28 也还是 4 ~ 5 米高的奶白玻璃罩；贴地的环从白芯色换成焰色（软、不是一圈硬白线）
	var feet := pos - Vector3.UP * 0.9
	QiFx.wave(feet, 6.0, p["main"], 0.6, false, 0.04, 0.08, 0.7)
	CgFx.ring_warp(feet + Vector3.UP * 0.2, Vector3.UP, 4.5, p["main"], 0.45, 0.03)
	_ground_ring(feet, (p["edge"] as Color).lerp(p["body"], 0.35), 0.6, 5.0, 0.45)
	var n := 12 if not Vfx.lite else 7
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.2, 0.2)
		var o := Vector3(cos(a), 0.0, sin(a)) * randf_range(0.5, 1.3)
		var c: Color = p["core"] if i % 3 == 0 else (p["edge"] if i % 3 == 1 else p["dark"])
		var w := 0.12 if i % 3 == 2 else 0.07
		_later(0.02 * float(i % 5), Vfx._ray.bind(feet + o, Vector3.UP, c, randf_range(1.2, 2.2), w * 1.3, randf_range(2.2, 3.4), randf_range(0.36, 0.48)))
	Breath.needles_p(pos, Vector3.UP, 1, p, 3.4, 0.45, 0.09, 26)
	Breath.needles_p(feet + Vector3.UP * 0.2, Vector3.UP, 2, p, 4.0, 0.4, 0.08, 20)
	var gl := 8 if not Vfx.lite else 4
	for i in gl:
		var a := TAU * float(i) / float(gl) * 1.5
		var at := feet + Vector3(cos(a) * 1.2, 0.3 + 0.35 * float(i), sin(a) * 1.2)
		_later(0.03 * float(i), Vfx.glint.bind(at, p["core"] if i % 2 == 0 else p["gold"], 0.9))
	Vfx.flash_light(pos, p["main"], 2.6, 10.0, 0.35)
	_warp(pos, 0.022)
	# 一缕龙焰绕着身子盘上去（约 0.5 秒，一圈半）
	var lite := Vfx.lite
	var st := {"acc": 0.0}
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		var u := t / 0.5
		if u > 1.0:
			return false
		st["acc"] = float(st["acc"]) + dt * (120.0 if not lite else 55.0)
		var cnt := 0.0
		var tot := floorf(float(st["acc"]))
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			# 这一帧里的几团沿着走过的那段弧摊开（不然一帧一坨）
			var uu := u - (dt / 0.5) * (1.0 - cnt / maxf(tot, 1.0))
			cnt += 1.0
			var a := uu * TAU * 1.5
			var rr := lerpf(1.45, 0.75, uu)
			var at := feet + Vector3(cos(a) * rr, 0.15 + 2.5 * uu, sin(a) * rr)
			var tg := Vector3(-sin(a), 0.4, cos(a))
			nd.puff(at, tg * 1.5 + Vector3.UP * 0.6, randf_range(0.3, 0.42), 0.32, 0.62, lerpf(0.95, 0.5, uu), 1.4, 1.0, 1.5, 1.0)
		# 龙头：领头那一团大一号、最热
		var ah := u * TAU * 1.5
		var rh := lerpf(1.45, 0.75, u)
		nd.puff(feet + Vector3(cos(ah) * rh, 0.15 + 2.5 * u, sin(ah) * rh), Vector3(-sin(ah), 0.4, cos(ah)) * 3.0, 0.12, 0.7, 0.9, 1.0, 1.6, 0.0, 0.0, 1.0)
		return true
	_driver(aw, tick)


## 化龙结束：外形碎成鳞片光点散开（局部）+ 一小圈收拢的波动（虚弱）。pos = 身体中心
static func shed(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Breath.needles_p(pos, Vector3.UP, 1, p, 2.8, 0.5, 0.08, 22)
	var gl := 10 if not Vfx.lite else 5
	for i in gl:
		var o := Vector3(randf_range(-0.8, 0.8), randf_range(-0.9, 0.9), randf_range(-0.8, 0.8))
		_later(0.025 * float(i), Vfx.glint.bind(pos + o, p["core"] if i % 2 == 0 else p["gold"], 1.2))
	QiFx.wave(pos - Vector3.UP * 0.85, 4.0, p["main"], 0.45, true, 0.06)
	# 鳞片似的碎焰：从身上一片片剥下来、往外往上飘散、冷掉
	var m := 16 if not Vfx.lite else 8
	var tick := func(nd: Variant, _dt: float, _t: float) -> bool:
		for i in m:
			var o := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
			o.y *= 1.4
			nd.puff(pos + o * 0.45, o.normalized() * randf_range(1.5, 3.0) + Vector3.UP * 1.2, randf_range(0.5, 0.75),
					0.4, 0.18, randf_range(0.5, 0.9), 1.0, 1.5, 1.5, 1.0)
		return false
	_driver(aw, tick)


# ---------- 召出来的龙：冲锋 / 飞行的尾迹 ----------

## 跟着 serpent（召出的神龙 / 整条神龙；有 body_point(s) / head_xf() 就用，没有就按它的位置）：
## 沿身体留残影、身上一路带着龙焰、每飞几米甩出一圈破空弧 + 立着的空间波动。
## ring_k：破空圈的大小倍率（0 = 不放）；opts（2026-11-26 审查）：
##   fire_s0  龙焰从身上哪一段起冒（0 头 … 1 尾；默认 0.02 = 整条身子；召龙 / 神龙降世给 0.62：只在尾巴那三分之一，龙头到腰身的金色轮廓干干净净）
##   fire_k   龙焰多少倍（默认 1）
##   warp     龙头那一点的屏幕扭曲（默认 0.02 / 0.016；终结技镜头里给 0.01）
## 原来快的时候一路放的白色空心音爆圈（Vfx.sonic_boom）去掉了：像界面上的圆圈、还把龙挡住；改成只扭曲不出图的 ring_warp（0.03）
##   fire_life / fire_stick  龙焰寿命倍率 / 带走几成龙身速度（神龙降世：短命、贴着龙身，不在半空留一串掉队的火团）
## 返回驱动节点（dragon_breath.gd）：提前收调 stop()；serpent 被释放 / 隐藏了自己停
static func charge_trail(serpent: Node3D, aw: bool, ring_k := 1.0, opts := {}) -> Node:
	if not ok() or serpent == null or not is_instance_valid(serpent):
		return null
	var p := pal(aw)
	var lite := Vfx.lite
	var st := {"last": _head_of(serpent), "went": 0.0, "ring": 2.0, "ghost": 0.0, "boom": 0.0, "fire": 0.0, "first": true}
	var lm: Variant = serpent.get("length_m")
	var bk := clampf(float(lm) / 10.0, 0.5, 3.0) if (lm is float or lm is int) else 1.0      # 龙有多大：火团 / 破空圈跟着放大
	var fs0 := clampf(float(opts.get("fire_s0", 0.02)), 0.0, 0.95)
	var fk := float(opts.get("fire_k", 1.0)) * clampf((1.0 - fs0) / 0.88, 0.35, 1.0)
	var wk := float(opts.get("warp", 0.02 if aw else 0.016))
	var flife := float(opts.get("fire_life", 1.0))     # 2026-11-26 复审：龙焰寿命倍率（神龙降世给 0.45：龙飞得快，留在世界里的火团会被甩在半空、离龙身好几米）
	var rwk := float(opts.get("ring_warp", 1.0))       # 破空圈 / 音爆扭曲的强度倍率（终结技 0.5：aura_warp 的分色叠多了龙头一圈彩虹边）
	var fstick := float(opts.get("fire_stick", 0.0))
	var gk := float(opts.get("ghost_k", 1.0))          # 残影透明度倍率（0 = 不放）。2026-11-26 复审：神龙降世的龙身沿自己的轨迹走，残影全叠在身子上，
	                                                   # 0.07 秒一层、0.62 的橙色半透明盖了好几层 —— 整条龙看着是一根平平的橘色塑料，鳞片 / 明暗全被盖掉   # 火团带走龙身速度的几成（跟着龙身走一小段再散，不是原地掉队）
	# 2026-11-26 技能工作者：只攥弱引用（龙被释放后这个 lambda 再被调一次时，直接攥着的捕获会报「Lambda capture was freed」）
	var wr: WeakRef = weakref(serpent)
	var tick := func(nd: Variant, dt: float, _t: float) -> bool:
		var sp: Node3D = wr.get_ref() as Node3D
		if bool(nd.halt) or sp == null or not is_instance_valid(sp) or not sp.is_inside_tree() or not sp.is_visible_in_tree():
			return false
		var h := _head_of(sp)
		var last: Vector3 = st["last"]
		var mv := h - last
		st["last"] = h
		if bool(st["first"]):
			st["first"] = false
			return true
		var spd := mv.length() / maxf(dt, 1e-4)
		var vd := mv.normalized() if mv.length_squared() > 1e-6 else _head_dir(sp)
		st["went"] = float(st["went"]) + mv.length()
		var has_bp := sp.has_method("body_point")
		# 残影
		st["ghost"] = float(st["ghost"]) - dt
		if float(st["ghost"]) <= 0.0 and spd > 4.0 and gk > 0.0:
			st["ghost"] = 0.07 if not lite else 0.14
			ghost(sp, p["edge"], 0.62 * gk, 0.3)
		# 身上一路带着的龙焰：沿身体（fire_s0 往后那段）随机几处冒出来、往身后飘
		st["fire"] = float(st["fire"]) + dt * (40.0 if not lite else 18.0) * fk
		while float(st["fire"]) >= 1.0:
			st["fire"] = float(st["fire"]) - 1.0
			var at := h
			var su := randf_range(fs0, 0.9 if fs0 < 0.5 else 0.98)
			if has_bp:
				at = sp.call("body_point", su)
			elif fs0 > 0.3:
				at = h - vd * (float(lm) if (lm is float or lm is int) else 10.0) * su
			var o := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.6
			var tail_k := lerpf(1.0, 0.7, clampf((su - 0.6) / 0.4, 0.0, 1.0)) if fs0 > 0.3 else 1.0
			nd.puff(at + o * bk, vd * spd * fstick - vd * minf(spd * 0.08, 6.0) + o * 2.0 + Vector3.UP * 0.8, randf_range(0.32, 0.48) * flife,
					0.45 * bk * tail_k, randf_range(1.1, 1.7) * bk * tail_k, randf_range(0.3, 0.75), 1.4, 2.0, 2.0, 0.9)
		# 每飞几米：破空弧 + 立着的空间波动
		var cam := Vfx.root.get_viewport().get_camera_3d()
		var near_cam := cam != null and cam.global_position.distance_to(h) < 5.0 * bk
		# ring_k（技能工作者 2026-11-26 加）：破空圈的大小倍率，0 = 不放；小了也离镜头远一点才放（往镜头正前方冲时别糊满屏）
		var ring_far := cam == null or cam.global_position.distance_to(h) >= 5.0 * bk / clampf(ring_k, 0.3, 1.0)
		if float(st["went"]) >= float(st["ring"]) and not near_cam and ring_k > 0.0 and ring_far:
			st["ring"] = float(st["went"]) + (5.0 if not lite else 9.0) / clampf(ring_k, 0.4, 1.0)
			var at := h - vd * 1.2
			CgFx.ring_warp(at, vd, 3.2 * bk * ring_k, p["main"], 0.45, (0.075 if ring_k >= 0.8 else 0.035) * rwk)
			_tear(at, vd, 1.6 * bk * ring_k, 4.4 * bk * ring_k, 0.5, p["dark"], p["edge"])
			if not lite and ring_k >= 0.8:
				_tear(at - vd * 0.8, vd, 1.2 * bk * ring_k, 3.2 * bk * ring_k, 0.42, p["core"], p["gold"], 0.75)
		# 快的时候：只扭曲、不出图的一圈（原来的白色音爆圈太像界面圆圈）
		st["boom"] = float(st["boom"]) - dt
		if float(st["boom"]) <= 0.0 and spd > 16.0 and not near_cam and cam != null and cam.global_position.distance_to(h) >= 10.0:
			st["boom"] = 0.5 if not lite else 0.8
			CgFx.ring_warp(h, vd, 2.2 * bk, p["main"], 0.4, 0.03 * rwk)
		if wk > 0.0:
			_warp(h, wk)
		return true
	return _driver(aw, tick)


static func _head_of(s: Node3D) -> Vector3:
	if s.has_method("head_xf"):
		var xf: Variant = s.call("head_xf")
		if xf is Transform3D:
			return (xf as Transform3D).origin
	return s.global_position


static func _head_dir(s: Node3D) -> Vector3:
	if s.has_method("head_xf"):
		var xf: Variant = s.call("head_xf")
		if xf is Transform3D:
			return -(xf as Transform3D).basis.z.normalized()
	return -s.global_basis.z.normalized()


## 残影：把 src 按现在的样子拍一份、染成 color、dur 秒淡掉。
## 神龙（dragon_serpent.gd，有 mesh_node()）：沿脊线弯的网格只能用它自己的着色器画 —— 拿灵体那版（dragon_bend_ghost）
## 新建一份材质、把脊线 / 贴图等参数从现在的材质上抄过来（= 定格在这一帧的弯法），只画颜色不写深度，alpha 淡掉；
## 别的（人）走 Vfx.body_ghost
static func ghost(src: Node3D, color: Color, alpha := 0.42, dur := 0.3) -> void:
	if not ok() or src == null or not is_instance_valid(src):
		return
	var gpath := "res://shaders/dragon_bend_ghost.gdshader"
	if src.has_method("mesh_node") and ResourceLoader.exists(gpath):
		var mi: Variant = src.call("mesh_node")
		if is_instance_valid(mi) and mi is MeshInstance3D and (mi as MeshInstance3D).is_visible_in_tree():
			var m0 := (mi as MeshInstance3D).material_override as ShaderMaterial
			if m0 != null:
				var gs: Shader = load(gpath)
				var m := ShaderMaterial.new()
				m.shader = gs
				var want := {}
				for u: Dictionary in gs.get_shader_uniform_list():
					want[str(u.get("name", ""))] = true
				var src_m: Material = m0
				while src_m is ShaderMaterial:
					var sm := src_m as ShaderMaterial
					if sm.shader != null:
						for u: Dictionary in sm.shader.get_shader_uniform_list():
							var nm := str(u.get("name", ""))
							if want.has(nm) and sm.get_shader_parameter(nm) != null:
								m.set_shader_parameter(nm, sm.get_shader_parameter(nm))
					src_m = sm.next_pass
				m.set_shader_parameter("ghost", 0.6)
				m.set_shader_parameter("spirit", color)
				m.set_shader_parameter("alpha", alpha)
				var c := MeshInstance3D.new()
				c.mesh = (mi as MeshInstance3D).mesh
				c.material_override = m
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				c.custom_aabb = (mi as MeshInstance3D).custom_aabb
				Vfx.root.add_child(c)
				c.global_transform = (mi as MeshInstance3D).global_transform
				var tw := c.create_tween()
				tw.tween_property(m, "shader_parameter/alpha", 0.0, dur).set_ease(Tween.EASE_IN)
				tw.tween_callback(c.queue_free)
		return
	Vfx.body_ghost(src, color, alpha * 0.8, dur)


# ---------- 神龙砸地 ----------

## 神龙俯冲砸地（觉醒终结技的最后一下）：ground = 地面上的落点。最大的一下：
## 落地冲击（竖直剑芒 + 贴地环 + 放射线）+ 碎石翻起 + 两圈地面空间波动 + 平躺的大空间波动 + 空间裂纹（桌面档）+ 火莲 +
## 一圈拔地而起的焰舌 + 贴地往外冲的龙焰 + 两圈石环 + 焦痕 + 往上的针芒 / 音爆。不闪全屏（漫画帧是终结技镜头那边的事）
static func dive_impact(ground: Vector3, aw: bool, power := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var pw := clampf(power, 0.3, 2.5)
	var g := ground + Vector3.UP * 0.05
	Vfx.dun_slam(g, p["main"], 2.0 * pw)
	_rocks(g, Vector3.UP, int(30 * pw), 10.0 * pw, 2.0)
	for i in 6:
		var a := TAU * float(i) / 6.0 + randf() * 0.4
		var o := Vector3(cos(a), 0.0, sin(a)) * 2.0 * pw
		_rocks(g + o, o.normalized() + Vector3.UP * 1.5, 5, 7.0 * pw, 1.6)
	_rocks(g, Vector3.UP, int(16 * pw), 7.0 * pw, 1.4, true)
	QiFx.wave(g + Vector3.UP * 0.15, 16.0 * pw, p["main"], 0.9, false, 0.12, 0.0, 0.7)
	QiFx.wave(g + Vector3.UP * 1.1, 11.0 * pw, p["main"], 0.8, false, 0.1, 0.12, 0.7)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, 12.0 * pw, p["main"], 0.6, 0.1)
	_ground_ring(g, p["core"], 1.0, 15.0 * pw, 0.5)
	_ground_ring(g, p["edge"], 0.8, 11.0 * pw, 0.6, 0.06)
	_ground_ring(g, p["dark"], 0.6, 8.0 * pw, 0.7, 0.1)
	_tear(g + Vector3.UP * 0.6, Vector3.UP, 3.0 * pw, 12.0 * pw, 0.6, p["dark"], p["edge"])
	if not Vfx.lite:
		_tear(g + Vector3.UP * 1.4, Vector3.UP, 2.0 * pw, 8.0 * pw, 0.5, p["core"], p["gold"], 0.8)
		Vfx.space_crack(g + Vector3.UP * 2.0, p["main"], 3.0 * pw, 6, 0.6, 0.45)
	if aw:
		Vfx.fire_lotus(g + Vector3.UP * 0.6, 1.4 * pw)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, p["main"], 2.4 * pw)
	Vfx.sonic_boom(g + Vector3.UP * 0.5, Vector3.UP, p["main"], 1.0, 2)
	Breath.needles_p(g + Vector3.UP * 0.4, Vector3.UP, 0, p, 9.0 * pw, 0.55, 0.14, 30)
	Breath.needles_p(g + Vector3.UP * 0.4, Vector3.UP, 2, p, 12.0 * pw, 0.5, 0.12, 32)
	var star := Vfx._sprite(g + Vector3.UP * 1.0, p["core"], 0, 2.4 * pw)
	Vfx._fade(star, Vector3.ONE * 11.0 * pw, 0.26)
	Vfx.flash_light(g + Vector3.UP * 2.0, p["main"], 4.0 * pw, 22.0 * pw, 0.5)
	_warp(g + Vector3.UP, 0.03)
	var stones := _stones(p)
	_later(0.05, HeroFx.block_ring.bind(g, 5.0 * pw, stones, 12, 0.8, 1.9, 0.35))
	_later(0.16, HeroFx.block_ring.bind(g, 8.5 * pw, stones, 16, 0.95, 2.3, 0.3))
	# 龙焰：贴地往外冲的一圈 + 一圈拔地而起的焰舌（错开一点一根根冒出来）+ 焦痕
	var lite := Vfx.lite
	var tongues := 12 if not lite else 7
	var ang0 := randf() * TAU
	var st := {"burst": false, "acc": 0.0}
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		if not bool(st["burst"]):
			st["burst"] = true
			var m := 20 if not lite else 10
			for i in m:
				var a := TAU * float(i) / float(m) + randf() * 0.3
				var d := Vector3(cos(a), 0.0, sin(a))
				nd.puff(g + d * 0.8 + Vector3.UP * 0.5, d * randf_range(18.0, 28.0) * pw + Vector3.UP * 2.5, randf_range(0.55, 0.75),
						1.2 * pw, 3.4 * pw, 0.85, 1.7, 2.4, 4.0, 1.0)
			# 正中间往上窜的一簇焰舌（细高的几条，不是一根粗柱子）
			for i in (7 if not lite else 4):
				var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 1.2 * pw
				nd.puff(g + o + Vector3.UP * 0.5, Vector3(o.x * 1.5, randf_range(16.0, 24.0) * sqrt(pw), o.z * 1.5), randf_range(0.5, 0.7),
						0.9 * pw, randf_range(1.8, 2.6) * pw, 1.0, 2.4, 1.8, 1.0, 1.0)
			nd.scorch(g, 9.0 * pw, 1.0)
			for i in 6:
				var a := TAU * float(i) / 6.0 + randf() * 0.5
				nd.scorch(g + Vector3(cos(a), 0.0, sin(a)) * randf_range(4.0, 7.0) * pw, randf_range(3.0, 4.5) * pw, 0.8)
		if t > 0.7:
			return false
		# 焰舌：每根在 0 ~ 0.3 秒之间冒出来，冒的时候往上窜一串
		st["acc"] = float(st["acc"]) + dt * (90.0 if not lite else 40.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var i := randi() % tongues
			var born := 0.3 * float(i) / float(tongues)
			if t < born or t > born + 0.38:
				continue
			var a := ang0 + TAU * float(i) / float(tongues)
			var r := (3.4 + 2.4 * float(i % 3) / 2.0) * pw
			var at := g + Vector3(cos(a), 0.0, sin(a)) * r + Vector3.UP * 0.3
			nd.puff(at + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)), Vector3(cos(a) * 1.5, randf_range(11.0, 17.0) * sqrt(pw), sin(a) * 1.5),
					randf_range(0.42, 0.6), 0.6 * pw, randf_range(1.3, 1.9) * pw, randf_range(0.5, 1.0), 2.0, 1.6, 2.0, 1.0)
		return true
	_driver(aw, tick)


# ---------- 预热 ----------

## 载入时预热：新着色器 / 新网格各摆一个（火团、焦痕两种 MultiMesh、爪痕网格的刀光材质、改了颜色的破空弧）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var p := pal(false)
	var fm := MultiMeshInstance3D.new()
	fm.multimesh = Breath._make_mm(Breath._quad(), 1)
	fm.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), Vector3.ZERO))
	fm.multimesh.set_instance_custom_data(0, Color(0.3, 0.5, 0.7, 1.0))
	fm.multimesh.visible_instance_count = 1
	fm.material_override = Breath.fire_mat(p)
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fm.custom_aabb = AABB(Vector3(-2.0, -2.0, -2.0), Vector3(4.0, 4.0, 4.0))
	out.append(fm)
	var sm := MultiMeshInstance3D.new()
	sm.multimesh = Breath._make_mm(Breath._plane(), 1)
	sm.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	sm.multimesh.set_instance_custom_data(0, Color(0.3, 0.5, 0.7, 1.0))
	sm.multimesh.visible_instance_count = 1
	sm.material_override = Breath.scorch_mat(p)
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(sm)
	var cm := MeshInstance3D.new()
	cm.mesh = _claw_mesh()
	cm.material_override = CgFx.wave_mat(blade3(true), 0.8, 4.0)
	cm.material_override.set("shader_parameter/age", 0.3)
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(cm)
	var tq := MeshInstance3D.new()
	tq.mesh = CgFx._fx_quad()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tm.set_shader_parameter("col_a", p["core"])
	tm.set_shader_parameter("col_b", p["gold"])
	tq.material_override = tm
	out.append(tq)
	return out
