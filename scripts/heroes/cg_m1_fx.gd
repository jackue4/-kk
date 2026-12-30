extends RefCounted
## 苍鸿（剑）M1 四段重做（2026-12-14，_tasks/sword_m1/DESIGN.md）的画面零件。负责人给了参考视频，原话：
## 「动作跟特效设计要完美还原……第三段分散出来的飞剑攻击重点打磨……打击感一定要强」。
## 这里只管画（都是静态函数，本机和别人机器上都调它）；什么时候画、判不判伤害在 cg_m1.gd。
##   sword_node / sword_place   一柄飞剑的剪影（shaders/cg_sword.gdshader：绕轴朝镜头的面片 + 射出去时的光尾）
##   beam / star / reticle      光柱（三笔：深底 + 剑色 + 白芯）· 四芒星（带一道横向的拉丝）· 剑身上的瞄准环
##   stab_fx / land_fx / crack  飞剑刺中人 · 飞剑钉进地面（或钉在剑阵上）· 钉住之后地上烧红的裂纹
##   trail / fly_trail / petals  分层的刀光拖尾（shaders/cg_trail.gdshader：刀头扫过去、身后拖一条越来越细的尾巴，亮芯 / 色带 / 流丝 / 细丝线 / 刃外柔光）
##                               + 两道不共面的细副弧 + 甩出去的碎瓣（shaders/cg_petal.gdshader）。负责人 12-14：「刀光的拖尾还是不够细腻，没有层次感」
##   big_cut / ring_slash / wind / flare / plume   二段的贯屏斜斩 · 一圈回旋斩 · 放射的白风线 · 升到顶的那一团火 · 俯冲时身后的焰羽
## 配色照参考视频：白热的芯 + 橙金的剑、一二段的斩线是绯红、收尾的回旋斩是冷的蓝白，剑雨里夹一柄紫剑；
## 觉醒「赤霄」整套换成赤红 + 墨黑（和 cg_fx.pal 的觉醒色一致）。
## 网格缓存挂在 Vfx.root 的 meta 上（技能脚本这一路不放 static var）。故意不写 class_name。

const SWORD := preload("res://shaders/cg_sword.gdshader")
const TRAIL := preload("res://shaders/cg_trail.gdshader")
const PETAL := preload("res://shaders/cg_petal.gdshader")
const HeroFx := preload("res://scripts/hero_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const Blade := preload("res://scripts/nova_fx/fx_blade.gd")      # 手机合批：放一个只写一格，不建节点

const HOT := Color(1.0, 0.97, 0.9)
const GOLD := Color(1.0, 0.6, 0.16)
const EMBER := Color(0.58, 0.1, 0.02)
const ROSE := Color(1.0, 0.34, 0.42)
const VIOLET := Color(0.72, 0.45, 1.0)
const VIOLET_RIM := Color(0.2, 0.05, 0.5)
const FROST := Color(0.6, 0.86, 1.0)
const CRIMSON := Color(1.0, 0.13, 0.1)
const INK := Color(0.2, 0.0, 0.03)

const SWORD_LEN := 1.9          # 飞剑多长（米）
const SWORD_HW := 0.2           # 剑身半宽
const ARC_IN := 0.42            # 刀光的刀身往圆心方向占半径的多少（着色器 thick = 1 时）
const ARC_OUT := 0.07           # 刃外柔光那一圈占半径的多少
const ARC_EDGE := 0.86          # 刃口在 UV.y 的哪里（和 cg_trail.gdshader 的 EDGE 一致）


## 飞剑的三色 [芯, 剑身, 勾边]。kind 0 = 橙金的 · 1 = 夹在里面的那柄紫剑；觉醒 = 赤红 + 墨黑
static func sword_cols(kind: int, aw: bool) -> Array:
	if aw:
		return [Color(1.0, 0.9, 0.82), CRIMSON, INK] if kind == 0 else [Color.WHITE, Color(1.0, 0.45, 0.2), INK]
	return [HOT, GOLD, EMBER] if kind == 0 else [Color.WHITE, VIOLET, VIOLET_RIM]


## 这一段的斩线 / 弧光用什么色（交给 cg_fx 的 pal 去配三色）：1 2 段绯红、3 4 段橙金、5 = 收尾回旋斩的蓝白
static func slash_col(stage: int) -> Color:
	match stage:
		1, 2:
			return ROSE
		5:
			return FROST
	return GOLD


# ---------- 分层的刀光拖尾 ----------

## 刀光的四色 [白热的芯, 浅色, 刀色, 深色]。pale > 0 = 往白里提（二段那两道几乎全白的横扫）；觉醒照赤霄色
static func pal4(col: Color, aw: bool, pale := 0.0) -> Array:
	var p: Array
	if aw:
		p = [Color(1.0, 0.94, 0.88), Color(1.0, 0.56, 0.42), CRIMSON, Color(0.3, 0.0, 0.05)]
	else:
		var warm := col.h < 0.2 or col.h > 0.85
		p = [Color.from_hsv(col.h, 0.05, 1.0),
				Color.from_hsv(fposmod(col.h + (0.02 if warm else -0.02), 1.0), clampf(col.s * 0.5, 0.0, 1.0), 1.0),
				Color.from_hsv(col.h, clampf(col.s * 1.2 + 0.12, 0.0, 0.95), 1.0),
				Color.from_hsv(fposmod(col.h + (-0.02 if warm else 0.06), 1.0), 0.88, 0.45)]
	if pale > 0.0:
		p[1] = (p[1] as Color).lerp(Color.WHITE, pale)
		p[2] = (p[2] as Color).lerp(p[1], pale * 0.55)
	return p


## 一段转身下劈的那一弯：白刃 + 压暗的钢色 + 墨底（参考视频里那道深色的大弧）；觉醒照赤霄色
static func steel4(aw: bool) -> Array:
	if aw:
		return pal4(CRIMSON, true)
	return [Color.WHITE, Color(0.84, 0.9, 1.0), Color(0.5, 0.58, 0.8), Color(0.1, 0.11, 0.22)]


## 刀光的网格：躺在 XZ 平面上、朝 -Z 鼓出去，从 -X 一侧扫到 +X 一侧（和 cg_fx.crescent 同一个摆法，arc_basis 通用）。
## 三排点：刃外（半径 1 + ARC_OUT）· 刃口（半径 1）· 刀身内缘（半径 1 - ARC_IN，本地 +Y 抬高 1）。UV.x 沿弧，UV.y 1 / ARC_EDGE / 0。
## 内缘抬高的那一截由节点的 Y 缩放决定翘多少（_arc_xf 的 tilt）：平躺的一片从侧面看只剩一条线，翘起来就有了厚度（见 _view_tilt）
static func arc_mesh(span: int) -> ArrayMesh:
	var key := "cgm1_arc_%d" % span
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := clampi(int(ceil(float(span) / 6.0)), 16, 60)
	var half := deg_to_rad(float(span)) * 0.5
	var rows: Array = []
	for i in seg + 1:
		var u := float(i) / float(seg)
		var a := lerpf(-half, half, u)
		var dirv := Vector3(sin(a), 0.0, -cos(a))
		rows.append([u, dirv * (1.0 + ARC_OUT) - Vector3.UP * (ARC_OUT / ARC_IN), dirv, dirv * (1.0 - ARC_IN) + Vector3.UP])
	for i in seg:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		var u0 := float(r0[0])
		var u1 := float(r1[0])
		var quad: Array = [[r0[1], Vector2(u0, 1.0)], [r1[1], Vector2(u1, 1.0)], [r1[2], Vector2(u1, ARC_EDGE)],
				[r0[1], Vector2(u0, 1.0)], [r1[2], Vector2(u1, ARC_EDGE)], [r0[2], Vector2(u0, ARC_EDGE)],
				[r0[2], Vector2(u0, ARC_EDGE)], [r1[2], Vector2(u1, ARC_EDGE)], [r1[3], Vector2(u1, 0.0)],
				[r0[2], Vector2(u0, ARC_EDGE)], [r1[3], Vector2(u1, 0.0)], [r0[3], Vector2(u0, 0.0)]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(q[1])
			st.add_vertex(q[0])
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


static func _arc_xf(b: Basis, r: float, tilt: float, at: Vector3) -> Transform3D:
	var t := tilt if absf(tilt) > 0.02 else 0.02
	return Transform3D(Basis(b.x * r, b.y * r * t, b.z * r), at)


## 刀身的内缘往哪边翘、翘多少：镜头正好侧对着刀光那个面的时候（人身后看一道竖劈）多翘一点，本来就看得见面的少翘；
## 往背着镜头的那一侧翘 —— 弧鼓出去的那一头（离镜头远的一头）才是面朝镜头的。整圈的回旋斩两头都要顾，基本放平
static func _view_tilt(center: Vector3, b: Basis, span: int) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam == null:
		return 0.12
	var to := cam.global_position - center
	if to.length_squared() < 0.01:
		return 0.12
	var e := to.normalized().dot(b.y)
	var sgn := -1.0 if e >= 0.0 else 1.0
	if span > 270:
		return sgn * 0.05
	return sgn * lerpf(0.42, 0.1, clampf(absf(e) / 0.6, 0.0, 1.0))


## 镜头在人身后：竖劈 / 斜劈的刀光那个面正好侧对着镜头，只剩一条线（第一版一段的两刀就是这样看不出弧）。
## 绕挥剑的方向把整个面朝镜头转过来一截：越是侧对着转得越多（最多 0.65 弧度），本来就看得见面的不动。挥剑的方向不变
static func _face_cam(b: Basis, center: Vector3, k: float) -> Basis:
	if k <= 0.0:
		return b
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam == null:
		return b
	var to := cam.global_position - center
	var t := to - b.x * to.dot(b.x)
	if t.length_squared() < 0.01:
		return b
	t = t.normalized()
	if t.dot(b.y) < 0.0:
		t = -t
	var rot := clampf((acos(clampf(t.dot(b.y), -1.0, 1.0)) - 0.8) * 0.85, 0.0, 0.65) * k
	if rot <= 0.001:
		return b
	return b.rotated(b.x, rot * (1.0 if b.y.cross(t).dot(b.x) >= 0.0 else -1.0))


## 画一条（主弧 / 副弧都是它）。o：thick threads halo sweep linger sym alpha tilt spin grow move delay
static func _arc(b: Basis, center: Vector3, radius: float, span: int, p: Array, dur: float, o: Dictionary) -> void:
	if Blade.arc(b, center, radius, span, p, dur, o, (o.get("move", Vector3.ZERO) as Vector3).length()):
		return
	var m := ShaderMaterial.new()
	m.shader = TRAIL
	m.set_shader_parameter("col_hot", p[0])
	m.set_shader_parameter("col_light", p[1])
	m.set_shader_parameter("col_body", p[2])
	m.set_shader_parameter("col_deep", p[3])
	m.set_shader_parameter("arc_len", deg_to_rad(float(span)))
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("age", 0.0)
	for k: String in ["thick", "threads", "halo", "sweep", "linger", "sym", "alpha"]:
		if o.has(k):
			m.set_shader_parameter(k, float(o[k]))
	var mi := MeshInstance3D.new()
	mi.mesh = arc_mesh(span)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = radius
	Vfx.root.add_child(mi)
	var tilt := float(o.get("tilt", 0.12))
	var spin := float(o.get("spin", 0.1))
	var grow := float(o.get("grow", 0.05))
	var move: Vector3 = o.get("move", Vector3.ZERO)
	var delay := float(o.get("delay", 0.0))
	var y := b.y
	mi.global_transform = _arc_xf(b.rotated(y, spin), radius * (1.0 - grow), tilt, center)
	# 顺着刀路再转过一小截、略放大（位置用回调摆：这个矩阵带翻面和不等比缩放，直接补间会被拆坏）
	var place := func(k: float) -> void:
		mi.global_transform = _arc_xf(b.rotated(y, lerpf(spin, -spin * 0.4, k)), radius * lerpf(1.0 - grow, 1.0 + grow, k), tilt, center + move * k)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_method(place, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_delay(delay)
	tw.chain().tween_callback(mi.queue_free)


## 一道分层的刀光：圆心 center，朝 fwd 鼓出去，沿 swing 扫过，半径 radius，张角 span 度，p = pal4 的四色。
## 主弧（亮芯 / 色带 / 流丝拖尾 / 丝线 / 柔光）+ 两道不和它共面的细副弧（一道在外、白热，慢半拍；一道在内、压暗，再慢半拍）+ 一把碎瓣。
## o 给主弧改参数（thick sweep linger spin grow …）；echo = 0 不要副弧，petals = 几片（0 = 不要），face = 面朝镜头转多少（缺省 1，见 _face_cam）
static func trail(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, span: int, p: Array, dur := 0.3, o := {}) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var b := _face_cam(CgFx.arc_basis(fwd, swing), center, float(o.get("face", 1.0)))
	var tilt := float(o.get("tilt", _view_tilt(center, b, span)))
	var main: Dictionary = o.duplicate()
	main["tilt"] = tilt
	_arc(b, center, radius, span, p, dur, main)
	if Vfx.lite:
		return
	var sg := signf(tilt) if tilt != 0.0 else 1.0
	if int(o.get("echo", 2)) >= 1:
		_arc(b.rotated(b.z, 0.07 * sg), center, radius * 1.07, span, [p[0], p[0], p[1], p[2]], dur * 0.9,
				{"thick": 0.2, "threads": 0.0, "halo": 0.3, "tilt": -tilt * 0.5 - sg * 0.06, "delay": dur * 0.05, "sweep": 0.34, "linger": 0.8, "spin": 0.17})
	if int(o.get("echo", 2)) >= 2:
		_arc(b.rotated(b.x, -0.1 * sg), center, radius * 0.8, span, [p[1], p[1], p[2], p[3]], dur,
				{"thick": 0.16, "threads": 0.0, "halo": 0.0, "tilt": tilt * 1.7, "delay": dur * 0.11, "sweep": 0.4, "linger": 0.7, "spin": 0.04, "alpha": 0.85})
	var n := int(o.get("petals", 9 if span < 270 else 14))
	if n > 0:
		petals(center, b, radius, span, p, dur * 2.1, n)


## 一弯往前飞的剑气（四段上挑甩出去的那一道）：两头对称、没有头尾，从 center 朝 fwd 飞 dist 米，边飞边从内侧散
static func fly_trail(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, span: int, p: Array, dist: float, dur := 0.3) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var b := CgFx.arc_basis(fwd, swing)
	var f := fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var tilt := _view_tilt(center, b, span)
	_arc(b, center, radius, span, p, dur, {"sym": 1.0, "thick": 1.0, "tilt": tilt, "spin": 0.0, "grow": 0.22, "move": f * dist, "halo": 0.7})
	if not Vfx.lite:
		_arc(b, center - f * 0.5, radius * 0.86, span, [p[1], p[1], p[2], p[3]], dur * 1.1,
				{"sym": 1.0, "thick": 0.22, "threads": 0.0, "halo": 0.0, "tilt": -tilt, "spin": 0.0, "grow": 0.2, "move": f * dist * 0.8, "delay": 0.03, "alpha": 0.85})


## 碎瓣的网格：n 片，每片六个点都叠在弧上的同一处（挪开、转、飞都在 cg_petal.gdshader 的顶点里）。
## 往挥剑的方向甩出去、带一点往外和上下的散；三套随机排布轮着用（不然每一刀的碎瓣都长一样）
static func petal_mesh(n: int, span: int, variant: int) -> ArrayMesh:
	var key := "cgm1_petal_%d_%d_%d" % [n, span, variant]
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var half := deg_to_rad(float(span)) * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var corners: Array = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in n:
		var u := rng.randf()
		var a := lerpf(-half, half, u)
		var dirv := Vector3(sin(a), 0.0, -cos(a))
		var tang := Vector3(cos(a), 0.0, sin(a))
		var start := dirv * rng.randf_range(0.78, 1.02)
		var vel := (tang * rng.randf_range(0.5, 1.0) + dirv * rng.randf_range(0.05, 0.7) + Vector3.UP * rng.randf_range(-0.45, 0.45)).normalized()
		var rnd := rng.randf()
		for c: Vector2 in corners:
			verts.append(start)
			norms.append(vel)
			uvs.append(c)
			uv2.append(Vector2(u, rnd))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-2.2, -1.4, -2.2), Vector3(4.4, 2.8, 4.4))      # 点都是在着色器里挪开的：包围盒给够
	Vfx.root.set_meta(key, m)
	return m


## 沿一道弧甩出去的一把碎瓣（b = arc_basis 出来的朝向）。刀头扫到哪、哪里的才冒出来
static func petals(center: Vector3, b: Basis, radius: float, span: int, p: Array, dur: float, n: int) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1 or n <= 0:
		return
	var m := ShaderMaterial.new()
	m.shader = PETAL
	m.set_shader_parameter("col_hot", p[0])
	m.set_shader_parameter("col_body", p[2])
	m.set_shader_parameter("col_deep", p[3])
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("size", 0.13)
	var mi := MeshInstance3D.new()
	mi.mesh = petal_mesh(n, span, randi() % 3)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * radius), center)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.tween_callback(mi.queue_free)


static func sword_mesh() -> ArrayMesh:
	var key := "cgm1_sword"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 先光尾后剑身：同一张网格里按三角形顺序画，剑压在光尾上面
	for part: int in [1, 0]:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var along := -q.y if part == 1 else q.y
			st.set_normal(Vector3.BACK)
			st.set_uv(q)
			st.set_uv2(Vector2(float(part), along))
			st.add_vertex(Vector3(0.0, along, 0.0))
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


static func sword_mat(cols: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SWORD
	m.set_shader_parameter("col_core", cols[0])
	m.set_shader_parameter("col_body", cols[1])
	m.set_shader_parameter("col_rim", cols[2])
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("hot", 0.0)
	m.set_shader_parameter("tail", 0.0)
	return m


## 一柄飞剑（已经挂到 Vfx.root 下，调用方自己摆位、自己释放）
static func sword_node(cols: Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = sword_mesh()
	mi.material_override = sword_mat(cols)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 12.0
	Vfx.root.add_child(mi)
	return mi


## 把剑摆好：hilt = 剑柄末端，dir = 剑尖朝哪，k = 大小倍数
static func sword_place(mi: MeshInstance3D, hilt: Vector3, dir: Vector3, k := 1.0) -> void:
	var y := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.UP
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x * SWORD_HW * k, y * SWORD_LEN * k, z), hilt)


## 飞剑往 dir 指时剑柄在 hilt：合批那边要的摆法（dir 单位长、剑长、半宽），和 sword_place 是同一个样子
static func cell_place(cell: int, hilt: Vector3, dir: Vector3, k: float, hot: float, tail: float) -> void:
	var y := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.UP
	Blade.sword_pose(cell, hilt, y, SWORD_LEN * k, SWORD_HW * k, hot, tail)


## 一道光带 a → b（飞剑射过去留在路上的那一道、四段冲上天的剑光）：朝着镜头的一条面片，用刀光拖尾的着色器画（mirror）——
## 光头从 a 冲到 b，中线一根白热的芯、两边是剑色 → 深色的流丝，尾巴从 a 那头追上来收成一根针。cols = [芯, 剑色, 深色]，w = 老的三笔里剑色那一笔的宽
static func beam(a: Vector3, b: Vector3, cols: Array, w: float, hold: float, fade: float) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1 or a.distance_to(b) < 0.3:
		return
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam == null:
		Vfx._stroke(a, b, cols[1], w, hold, fade)
		return
	var axis := b - a
	var l := axis.length()
	axis /= l
	var mid := (a + b) * 0.5
	var side := axis.cross(cam.global_position - mid)
	side = side.normalized() if side.length_squared() > 1e-6 else axis.cross(Vector3.UP).normalized()
	if Blade.beam(mid, axis, l, side, w * 1.7, cols, hold + fade + 0.08):
		return
	var m := ShaderMaterial.new()
	m.shader = TRAIL
	m.set_shader_parameter("col_hot", cols[0])
	m.set_shader_parameter("col_light", (cols[0] as Color).lerp(cols[1], 0.4))
	m.set_shader_parameter("col_body", cols[1])
	m.set_shader_parameter("col_deep", cols[2])
	m.set_shader_parameter("mirror", 1.0)
	m.set_shader_parameter("arc_len", l)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("sweep", 0.2)
	m.set_shader_parameter("thick", 1.0)
	m.set_shader_parameter("threads", 0.0)
	m.set_shader_parameter("halo", 0.0)
	m.set_shader_parameter("linger", 0.8)
	m.set_shader_parameter("age", 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _beam_quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(Basis(axis * l, side * w * 1.7, axis.cross(side)), mid)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/age", 1.0, hold + fade + 0.08)
	tw.tween_callback(mi.queue_free)


## 光带的面片：X -0.5 ~ 0.5 = 沿着光带（UV.x 0 → 1），Y -1 ~ 1 = 横向（UV.y 0 → 1）
static func _beam_quad() -> ArrayMesh:
	var key := "cgm1_beam_quad"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in [[-0.5, -1.0], [0.5, -1.0], [0.5, 1.0], [-0.5, -1.0], [0.5, 1.0], [-0.5, 1.0]]:
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(float(q[0]) + 0.5, float(q[1]) * 0.5 + 0.5))
		st.add_vertex(Vector3(float(q[0]), float(q[1]), 0.0))
	var mesh := st.commit()
	Vfx.root.set_meta(key, mesh)
	return mesh


## 四芒星一闪；streak > 0 再带一道横着的拉丝（镜头的左右方向，半长 streak 米）
static func star(pos: Vector3, col: Color, size: float, streak := 0.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	Vfx.glint(pos, Color.WHITE.lerp(col, 0.25), size)
	if streak <= 0.0:
		return
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var rx := cam.global_basis.x if cam != null else Vector3.RIGHT
	Vfx._stroke(pos - rx * streak, pos + rx * streak, Color.WHITE.lerp(col, 0.55), 0.16, 0.04, 0.2)
	Vfx._stroke(pos - rx * streak * 0.6, pos + rx * streak * 0.6, Color.WHITE, 0.06, 0.07, 0.14)


## 瞄准环：一圈细环从大收到 r、定一下、淡掉（飞剑凝出来时套在剑身上）
static func reticle(pos: Vector3, col: Color, r: float, dur := 0.3) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	if Vfx._reticle(pos, col, r * 3.4, r * 2.0, dur * 0.5, dur * 0.5):
		return
	var ring := Vfx._sprite(pos, col, 1, r * 3.4)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * r * 2.0, dur * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring.material_override, "shader_parameter/alpha", 0.0, dur * 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(ring.queue_free)


## 飞剑刺中人：迎着来路迸一把针 + 一粒星 + 一圈小环。k = 这一下多重
static func stab_fx(pos: Vector3, dir: Vector3, col: Color, aw: bool, k := 1.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	CgFx.needles(pos, -d, 3, col, aw, 1.9 * k, 0.24, 0.06, 8)
	Vfx.glint(pos, Color.WHITE.lerp(col, 0.2), 0.75 * k)
	if not Vfx.lite:
		var ring := Vfx._sprite(pos, Color.WHITE.lerp(col, 0.5), 1, 0.3)
		Vfx._fade(ring, Vector3.ONE * 1.7 * k, 0.16)


## 飞剑钉下来的落点：贴着那个面的一圈环 + 朝上迸的针；ground = 真的地面（多一把尘）；light = 带不带那一下点光（离镜头远的落点不带：照不出什么）
static func land_fx(pos: Vector3, col: Color, aw: bool, k: float, ground: bool, light := true) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	Vfx._floor_ring(pos + Vector3(0.0, 0.06, 0.0), Color.WHITE.lerp(col, 0.6), 0.3, 2.8 * k, 0.26)
	CgFx.needles(pos, Vector3.UP, 0, col, aw, 2.3 * k, 0.3, 0.07, 10)
	if light:
		Vfx.flash_light(pos + Vector3.UP * 0.4, col, 1.3 * k, 5.0, 0.16)
	if ground and not Vfx.lite:
		Vfx.dust(pos, 4, 3.0, 0.8)


## 钉住的剑脚下烧红的裂纹：从 pos 贴着地往外几道折线，亮 hold 秒
static func crack(pos: Vector3, col: Color, r: float, hold: float) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1 or Vfx.lite:
		return
	var a0 := randf() * TAU
	for i in 3:
		var a := a0 + TAU * float(i) / 3.0 + randf_range(-0.4, 0.4)
		var mid := pos + Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.4, 0.6) + Vector3(0.0, 0.05, 0.0)
		var a2 := a + randf_range(-0.7, 0.7)
		var tip := mid + Vector3(cos(a2), 0.0, sin(a2)) * r * randf_range(0.35, 0.6)
		Vfx._stroke(pos + Vector3(0.0, 0.05, 0.0), mid, col, 0.09, hold, 0.3)
		Vfx._stroke(mid, tip, Color.WHITE.lerp(col, 0.7), 0.05, hold, 0.25, true)


## 二段收尾的贯屏斜斩：一道又长又粗的白热斩线（深底 + 绯红 + 白芯）+ 顺着刀路的一弯大弧光 + 沿线两头迸出去的针
static func big_cut(pos: Vector3, dir: Vector3, fwd: Vector3, col: Color, aw: bool, k := 1.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.RIGHT
	# 靠里的那道先画：手机合批按先后叠，不按远近排，反过来它的深底会盖住外面这道的白芯
	CgFx.cut(pos + fwd * 0.3, d, 9.0 * k, Color.WHITE, aw, 0.05, 1.1 * k)
	CgFx.cut(pos, d, 15.0 * k, col, aw, 0.09, 2.6 * k)
	trail(pos - fwd * 0.6, fwd, d, 3.8 * k, 170, pal4(col, aw), 0.4, {"thick": 1.0, "petals": 14})
	CgFx.needles(pos, d, 3, col, aw, 4.6 * k, 0.34, 0.1, 12)
	CgFx.needles(pos, -d, 3, col, aw, 4.6 * k, 0.34, 0.1, 12)
	Vfx.flash_light(pos, col, 2.2, 9.0, 0.2)


## 一圈回旋斩（人转一整圈带出来的那道环形刀光）：圆心 center，刀头从身后绕一整圈回到身后，留一圈越拖越细的尾巴；
## 整个面朝镜头那边斜过来一点（平躺的圈从人身后看过去太扁）。里面再套一道反着转的小圈
static func ring_slash(center: Vector3, fwd: Vector3, r: float, col: Color, aw: bool, dur := 0.32) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD
	var side := f.cross(Vector3.UP).normalized()
	var up := Vector3.UP
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam != null:
		var to := cam.global_position - center
		to.y = 0.0
		if to.length_squared() > 0.01:
			var ax := Vector3.UP.cross(to.normalized())
			f = f.rotated(ax, 0.2)
			side = side.rotated(ax, 0.2)
			up = up.rotated(ax, 0.2)
	var p := pal4(col, aw)
	trail(center, f, side, r, 330, p, dur * 1.25, {"thick": 0.9, "sweep": 0.36, "linger": 1.15, "spin": 0.3, "petals": 16, "face": 0.0})
	if not Vfx.lite:
		trail(center + up * 0.14, -f, -side, r * 0.7, 250, pal4(col, aw, 0.5), dur, {"thick": 0.6, "echo": 0, "petals": 0, "spin": 0.22, "halo": 0.35, "alpha": 0.85, "face": 0.0})


## 放射的白风线（御剑冲到、回旋斩荡开的那一下）
static func wind(pos: Vector3, n: int, col: Color, k := 1.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	Vfx._burst_lines(pos, n, Color.WHITE.lerp(col, 0.25), 1.5 * k, 0.07, 3.2 * k, 0.22)


## 升到最高处的那一团火光：大四芒星 + 横向拉丝 + 往四面迸的针 + 一圈空间波动
static func flare(pos: Vector3, col: Color, aw: bool, k := 1.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	star(pos, col, 2.6 * k, 3.4 * k)
	CgFx.needles(pos, Vector3.UP, 1, col, aw, 3.0 * k, 0.36, 0.09, 16)
	Vfx.space_ring(pos, 2.4 * k, CgFx.main_col(col, aw), 0.36, 0.05)
	Vfx.flash_light(pos, col, 2.4, 10.0, 0.25)


## 俯冲途中身后拖的焰羽：朝来路（上方）喷的一把又宽又长的针
static func plume(pos: Vector3, back: Vector3, col: Color, aw: bool, k := 1.0) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	CgFx.needles(pos, back, 3, col, aw, 4.2 * k, 0.3, 0.16, 12)
	if not Vfx.lite:
		CgFx.needles(pos, back, 0, Color.WHITE.lerp(col, 0.5), aw, 2.4 * k, 0.24, 0.1, 8)


## 载入时预热：飞剑、刀光拖尾、碎瓣的材质各摆一个（新着色器就这三个）
static func warm_nodes() -> Array:
	var out: Array = []
	if not HeroFx.ok():
		return out
	var mi := MeshInstance3D.new()
	mi.mesh = sword_mesh()
	var m := sword_mat(sword_cols(0, false))
	m.set_shader_parameter("tail", 0.5)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	out.append(mi)
	var p := pal4(ROSE, false)
	var ti := MeshInstance3D.new()
	ti.mesh = arc_mesh(150)
	var tm := ShaderMaterial.new()
	tm.shader = TRAIL
	tm.set_shader_parameter("age", 0.4)
	ti.material_override = tm
	ti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(ti)
	var pi := MeshInstance3D.new()
	pi.mesh = petal_mesh(9, 150, 0)
	var pm := ShaderMaterial.new()
	pm.shader = PETAL
	pm.set_shader_parameter("col_body", p[2])
	pm.set_shader_parameter("age", 0.5)
	pi.material_override = pm
	pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(pi)
	return out
