extends RefCounted
## 沧海明珠的画面库（2026-12-02；本机 kit 和远端 remote_fx 都调这里的静态函数，只管画、不判伤害）。
## 统一动漫渲染风、先复用（_tasks/vfx/传承特效手册.md）：
##   · 水：凡阶飞瀑凝霜的动漫水（fn_water.gdshader：实心饱和蓝、四档硬色阶、白速度线、锯齿白浪花、alpha 硬切、整块剥落）+ 它的网格
##     （浪头 curl / 圈 ring / 浪花冠 crown / 拧股 twist / 圆筒 column）+ 白水珠 FnSpray —— 换成沧海的配色：更深的群青海蓝 + 珍珠白浪花；
##     形状和飞瀑拉开：飞瀑是瀑布 / 冲浪 / 冰，沧海是潮环、推拉的浪、漩涡、浪墙、明珠
##   · 明珠 / 水泡：新写的 cm_pearl.gdshader（三道硬色阶珍珠光泽 / 透明水泡壁），现成的没有「珍珠光泽」和「看得见里面的人的水泡」
##   · 空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring、针 CgFx.needles、破坏 Vfx.dust（kit 另调 blast / trench）
## 颜色都是常量（source_color 着色器参数），网页兼容渲染器和桌面一样。故意不写 class_name。

const HeroFx := preload("res://scripts/hero_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")
const SH_WATER := preload("res://assets/inherit/feipu_ningshuang/fn_water.gdshader")
const SH_PEARL := preload("res://assets/inherit/canghai_mingzhu/cm_pearl.gdshader")

## 水：深 lo / 海蓝 mid / 浅 light / 珍珠白 hi / 墨 ink；珠光：粉 pink / 青 cyan；main = 波动主色
const PAL := {"lo": Color(0.01, 0.07, 0.26), "mid": Color(0.05, 0.32, 0.85), "light": Color(0.35, 0.72, 1.0), "hi": Color(0.98, 0.96, 1.0),
	"ink": Color(0.0, 0.03, 0.12), "pink": Color(1.0, 0.84, 0.9), "cyan": Color(0.78, 1.0, 0.97), "main": Color(0.25, 0.6, 1.0)}
const PAL_AW := {"lo": Color(0.0, 0.02, 0.1), "mid": Color(0.03, 0.1, 0.38), "light": Color(0.3, 1.0, 0.95), "hi": Color(0.95, 1.0, 0.98),
	"ink": Color(0.0, 0.02, 0.06), "pink": Color(0.7, 1.0, 0.95), "cyan": Color(0.3, 1.0, 0.95), "main": Color(0.3, 1.0, 0.95)}


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func floor_at(x: float, z: float) -> float:
	if not HeroFx.ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p.x, p.z), p.z)


static func cam_d(p: Vector3) -> float:
	if not HeroFx.ok():
		return 99.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


# ---------- 材质 ----------

static func water_mat(aw: bool, shell := 0.0, flow := 3.0, foam := false) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_light", p["light"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("shell", shell)
	m.set_shader_parameter("body_a", 1.0)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("foam", 1.0 if foam else 0.0)
	return m


static func set_water_pal(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_light", p["light"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_ink", p["ink"])


## mode 0 明珠 · 1 水泡
static func pearl_mat(aw: bool, mode := 0, tint := 0.0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_PEARL
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("col_white", p["hi"])
	m.set_shader_parameter("col_pink", p["pink"])
	m.set_shader_parameter("col_cyan", p["cyan"])
	m.set_shader_parameter("col_sea", p["mid"])
	m.set_shader_parameter("col_deep", p["lo"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("wobble", 0.0)
	m.render_priority = 2 if mode == 0 else 1
	return m


static func set_pearl_pal(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_white", p["hi"])
	m.set_shader_parameter("col_pink", p["pink"])
	m.set_shader_parameter("col_cyan", p["cyan"])
	m.set_shader_parameter("col_sea", p["mid"])
	m.set_shader_parameter("col_deep", p["lo"])
	m.set_shader_parameter("col_ink", p["ink"])


static func sphere() -> SphereMesh:
	if Vfx.root.has_meta("cm4_sphere"):
		return Vfx.root.get_meta("cm4_sphere")
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 20
	s.rings = 12
	Vfx.root.set_meta("cm4_sphere", s)
	return s


static func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 一颗明珠（直径 size 米），挂 Vfx.root；返回节点（meta "mat"）
static func pearl(at: Vector3, size: float, aw: bool, tint := 0.0) -> MeshInstance3D:
	if not ok():
		return null
	var m := pearl_mat(aw, 0, tint)
	var mi := _mi(sphere(), m)
	mi.set_meta("mat", m)
	Vfx.root.add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * size
	return mi


## 终结的月珠（单位直径 1，外面缩放）：一颗染了点海色的明珠 + 两道斜着绕它转的水环（一道快一道慢）。meta "mat" = 珠子的材质
static func moon(at: Vector3, aw: bool) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "CmMoon"
	Vfx.root.add_child(holder)
	holder.global_position = at
	var m := pearl_mat(aw, 0, 0.3)
	holder.add_child(_mi(sphere(), m))
	holder.set_meta("mat", m)
	var rings: Array = []
	for k in 2:
		var wm := water_mat(aw, 0.0, 6.0 if k == 0 else -8.0)
		wm.set_shader_parameter("lines", 4.0)
		var r := _mi(FnFx.ring(0.78 + 0.12 * float(k), 0.08), wm)
		holder.add_child(r)
		r.rotation = Vector3(0.5 + 0.7 * float(k), 0.0, 0.35 - 0.8 * float(k))
		rings.append(r)
	var tw := holder.create_tween()
	tw.set_loops(400)
	tw.tween_callback(func() -> void:
		for k2 in rings.size():
			(rings[k2] as Node3D).rotate_object_local(Vector3.UP, 0.09 if k2 == 0 else -0.14))
	tw.tween_interval(0.03)
	return holder


# ---------- 浪花 / 水花（照飞瀑的动漫水，换沧海配色）----------

static func foam_crown(g: Vector3, r: float, h: float, aw: bool, delay := 0.0, n := 14) -> void:
	if not ok():
		return
	var m := water_mat(aw, 0.0, 4.0, true)
	m.set_shader_parameter("jag", 0.0)
	var mi := _mi(FnFx.crown(maxf(r, 0.3), maxf(h, 0.3), n, randi() % 6), m)
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), g + Vector3.UP * 0.02)
	mi.scale = Vector3(0.8, 0.02, 0.8)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.35, 1.15, 1.35), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.42).set_delay(0.06)
	tw.chain().tween_callback(mi.queue_free)


static func foam_ring(g: Vector3, r0: float, r1: float, dur: float, aw: bool, w := 0.34) -> void:
	if not ok():
		return
	var m := water_mat(aw, 0.0, 5.0, true)
	var mi := _mi(FnFx.ring(1.0, w), m)
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.06
	mi.scale = Vector3(r0, 1.0, r0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r1, 1.0, r1), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur * 0.8).set_delay(dur * 0.3)
	tw.chain().tween_callback(mi.queue_free)


static func splash(g: Vector3, r: float, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	foam_crown(g, r * 0.7, r * 0.75 * k, aw, 0.0, 12)
	FnSpray.burst(g + Vector3.UP * 0.4, Vector3.UP, int(26.0 * k), 9.0 * k, 0.9, 0.36, aw, g.y)
	foam_ring(g, r * 0.4, r * 1.3, 0.34, aw)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.5, pal(aw)["main"], 0.4, false, 0.04 * k)


## 空中的一团水花（没贴地）：一把白水珠 + 朝镜头的一圈小波动
static func burst_air(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	FnSpray.burst(c, Vector3.UP, 22, 7.0, 1.0, 0.32, aw)
	Vfx.space_ring(c, r, pal(aw)["main"], 0.35, 0.05)


# ---------- 潮汐的浪（E / R 浪墙）----------

## 一道往外推（push）/ 往里卷（pull）的浪：起点 o、朝 dir、宽从 w0 长到 w1、走 reach 米（spd 米 / 秒）。
## 推 = 浪尖朝外卷着往前拍；拉 = 浪尖朝里（朝放招的人）卷、走到头一股回卷的白浪往回收。浪身后两条白泡沫尾浪
static func wave(o: Vector3, dir: Vector3, reach: float, spd: float, push: bool, aw: bool, w0 := 2.4, w1 := 12.0, h := 2.0) -> Node3D:
	if not ok():
		return null
	var f := _flat(dir)
	var holder := Node3D.new()
	holder.name = "CmWave"
	Vfx.root.add_child(holder)
	var g := ground(o)
	var low := o.y - g.y < 3.0
	# 从人身前 1.6 米起浪（跟随镜头在人身后：从人身上起的浪一出来就把人整个盖住）
	var base := (g if low else o - Vector3.UP * 1.2) + f * 1.6
	reach = maxf(reach - 1.6, 1.0)
	holder.global_transform = Transform3D(Basis.looking_at(f if push else -f, Vector3.UP), base)
	var m := water_mat(aw, 1.0, 7.0 if push else -7.0)
	m.set_shader_parameter("lines", 6.0)
	if push:
		# 推的浪从身后看到的是浪背：暗部提一档（浪背是浅一点的海蓝 + 白速度线，不是一整块深蓝饼）
		var p := pal(aw)
		m.set_shader_parameter("col_lo", (p["lo"] as Color).lerp(p["mid"] as Color, 0.6))
		m.set_shader_parameter("col_mid", (p["mid"] as Color).lerp(p["light"] as Color, 0.35))
	var body := _mi(FnFx.curl(1.0, h), m)
	holder.add_child(body)
	body.scale = Vector3(w0, 1.0, 1.0)
	var mf := water_mat(aw, 0.0, 4.0, true)
	var crest := _mi(FnFx.crown(0.5, h * 0.35, 9, randi() % 6), mf)
	holder.add_child(crest)
	crest.position = Vector3(0.0, h * 0.9, (-0.4 if push else -0.4))
	crest.scale = Vector3(w0 * 0.9, 1.0, 0.5)
	var dur := reach / maxf(spd, 1.0)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "global_position", base + f * reach, dur)
	tw.tween_property(body, "scale", Vector3(w1, 1.0, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(crest, "scale", Vector3(w1 * 0.9, 1.0, 0.5), dur)
	tw.chain().tween_method(func(x: float) -> void:
		m.set_shader_parameter("age", x)
		mf.set_shader_parameter("age", x), 0.0, 1.0, 0.25)
	tw.chain().tween_callback(holder.queue_free)
	# 一路：每 3.5 米两条尾浪 + 白水珠；推的浪尽头拍下一圈浪花，拉的浪尽头一股回卷的白浪往回收
	var n := int(reach / 3.5)
	var tw2 := holder.create_tween()
	for i in n:
		tw2.tween_interval(3.5 / maxf(spd, 1.0))
		tw2.tween_callback(func() -> void:
			var hp := holder.global_position
			var side := f.cross(Vector3.UP).normalized()
			var wcur := lerpf(w0, w1, float(i + 1) / float(maxi(n, 1)))
			if low:
				FnFx.foam_streak(hp + side * wcur * 0.4, -f, 3.0, 0.6, aw)
				FnFx.foam_streak(hp - side * wcur * 0.4, -f, 3.0, 0.6, aw)
			FnSpray.burst(hp + Vector3.UP * h * 0.8, (f + Vector3.UP).normalized(), 8, 6.0, 0.7, 0.3, aw))
	tw2.tween_callback(func() -> void:
		var end := base + f * reach
		if push:
			splash(end if low else end, 2.4, aw, 1.0)
		else:
			foam_ring(end, w1 * 0.35, 0.8, 0.35, aw)
			QiFx.wave(end + Vector3.UP * 0.1, 4.0, pal(aw)["main"], 0.35, true, 0.05))
	return holder


## 浪墙（涨潮 R）：身前一道 width 宽、5 米高的大浪往前推 reach 米
static func wall(o: Vector3, dir: Vector3, width: float, reach: float, aw: bool) -> void:
	if not ok():
		return
	var f := _flat(dir)
	wave(o + f * 1.0, dir, reach, 20.0, true, aw, width * 0.55, width, 3.8)
	FnSpray.burst(o + f * 3.0 + Vector3.UP * 3.0, (f + Vector3.UP * 0.6).normalized(), 26, 9.0, 0.9, 0.38, aw)
	CgFx.ring_warp(o + f * 2.0 + Vector3.UP * 1.0, f, 4.5, pal(aw)["main"], 0.45, 0.07)
	FnSpray.burst(o + f * 1.5, (f + Vector3.UP * 1.2).normalized(), 30, 11.0, 0.8, 0.4, aw)


## 起浪前摇：身后海水往上涌（一股往上拧的水 + 一圈浪花冠 + 往里收的平躺波）
static func surge(pos: Vector3, back: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := ground(pos)
	var low := pos.y - g.y < 3.0
	var base := (g if low else pos - Vector3.UP) - back * 1.2
	foam_crown(base, 1.0 if not big else 1.6, 1.4 if not big else 2.2, aw, 0.0, 9)
	FnSpray.burst(base + Vector3.UP * 0.4, Vector3.UP, 20 if not big else 34, 12.0, 0.3, 0.4, aw)
	var holder := Node3D.new()
	holder.name = "CmSurge"
	Vfx.root.add_child(holder)
	var h := 5.0 if not big else 8.0
	holder.global_position = base + Vector3.UP * h
	var m := water_mat(aw, 0.0, -11.0)
	m.set_shader_parameter("lines", 5.0)
	var band := _mi(FnFx.twist(1.1, 0.55, 0.3, h, 0.9, 0.0), m)
	holder.add_child(band)
	holder.scale = Vector3(1.0, 0.05, 1.0)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.3)
	tw.tween_callback(holder.queue_free)
	QiFx.wave((g if low else pos) + Vector3.UP * 0.1, 3.5 if not big else 6.0, pal(aw)["main"], 0.3, true, 0.05)


# ---------- 漩涡 / 水柱（落潮 R、终结）----------

## 漩涡：r 米，dur 秒 —— 三圈往里转的水环（越里越快）+ 每一拍一圈往里收的平躺波 + 地上一圈浪花冠
static func vortex(g: Vector3, r: float, dur: float, beats: int, aw: bool) -> Node3D:
	if not ok():
		return null
	var holder := Node3D.new()
	holder.name = "CmVortex"
	Vfx.root.add_child(holder)
	holder.global_position = g + Vector3.UP * 0.08
	var mats: Array = []
	var rings: Array = []
	for k in 3:
		var rk := r * (1.0 - 0.3 * float(k))
		var m := water_mat(aw, 0.0, -5.0 - 3.0 * float(k))
		m.set_shader_parameter("lines", 4.0)
		mats.append(m)
		var mi := _mi(FnFx.ring(rk, 0.9 + 0.2 * float(k)), m)
		holder.add_child(mi)
		mi.position = Vector3.UP * 0.02 * float(k)
		rings.append(mi)
	# 中间一股往下拧的深水
	var cm := water_mat(aw, 0.0, 8.0)
	mats.append(cm)
	var core := _mi(FnFx.twist(1.6, r * 0.3, 0.2, 1.2, r * 0.25, 0.0), cm)
	holder.add_child(core)
	core.position = Vector3.UP * 1.2
	holder.scale = Vector3(0.4, 1.0, 0.4)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(dur - 0.2, 0.05))
	tw.tween_method(func(x: float) -> void:
		for mm: ShaderMaterial in mats:
			mm.set_shader_parameter("age", x), 0.0, 1.0, 0.3)
	tw.tween_callback(holder.queue_free)
	var tw2 := holder.create_tween()
	tw2.set_loops(int(ceil((dur + 0.5) / 0.05)))
	tw2.tween_callback(func() -> void:
		for k2 in rings.size():
			(rings[k2] as Node3D).rotation.y -= 0.05 * (2.0 + 1.5 * float(k2))
		core.rotation.y -= 0.35)
	tw2.tween_interval(0.05)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.1, pal(aw)["main"], 0.4, true, 0.06)
	return holder


## 漩涡的一拍：一圈往里收的平躺空间波动 + 一圈往里收的白浪 + 白水珠往里甩
static func vortex_beat(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	QiFx.wave(g + Vector3.UP * 0.15, r, pal(aw)["main"], 0.36, true, 0.06)
	foam_ring(g, r * 0.95, r * 0.25, 0.34, aw, 0.5)
	FnSpray.burst(g + Vector3.UP * 0.5, Vector3.UP, 14, 5.0, 1.0, 0.3, aw, g.y)


## 水柱：漩涡中心往上冲 h 米的一股水（三股拧成一根 + 实心芯）+ 浪花冠 + 漫天白水珠
static func spout(g: Vector3, h: float, r: float, aw: bool) -> void:
	if not ok():
		return
	var holder := Node3D.new()
	holder.name = "CmSpout"
	Vfx.root.add_child(holder)
	holder.global_position = g + Vector3.UP * h
	var mats: Array = []
	var cm := water_mat(aw, 1.0, -10.0)
	cm.set_shader_parameter("lines", 8.0)
	mats.append(cm)
	holder.add_child(_mi(FnFx.column(r * 0.5, h), cm))
	for i in 3:
		var m := water_mat(aw, 0.0, -12.0 - 2.0 * float(i))
		m.set_shader_parameter("lines", 5.0)
		mats.append(m)
		holder.add_child(_mi(FnFx.twist(1.0, r * 0.9, r * 0.5, h, r * 1.2, TAU * float(i) / 3.0), m))
	holder.scale = Vector3(1.0, 0.03, 1.0)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.18)
	tw.tween_property(holder, "scale", Vector3(0.3, 1.0, 0.3), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(func(x: float) -> void:
		for mm: ShaderMaterial in mats:
			mm.set_shader_parameter("age", x), 0.0, 1.0, 0.35)
	tw.tween_callback(holder.queue_free)
	foam_crown(g, r, r * 1.3, aw, 0.0, 15)
	FnSpray.burst(g + Vector3.UP * h * 0.6, Vector3.UP, 40, 10.0, 1.0, 0.45, aw, g.y)
	CgFx.needles(g + Vector3.UP * 0.3, Vector3.UP, 3, pal(aw)["light"], false, h * 0.7, 0.36, 0.1, 16)


# ---------- 明珠弹 ----------

## 明珠打中 / 炸开：一圈浪花冠（贴地时）或空中水花 + 一圈朝镜头的波动 + 白水珠
static func pearl_pop(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := ground(c)
	if c.y - g.y < 1.6:
		splash(g, r, aw, 0.7)
	else:
		burst_air(c, r, aw)
	CgFx.needles(c, Vector3.UP, 1, pal(aw)["light"], false, r * 1.4, 0.26, 0.07, 10)


# ---------- 吃下 / 觉醒 / 结束 ----------

static func eat_burst(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := ground(c)
	var low := c.y - g.y < 4.0
	var at := g if low else c - Vector3.UP * 1.0
	foam_crown(at, 2.2, 1.8, aw, 0.0, 14)
	foam_ring(at, 0.8, 3.6, 0.4, aw)
	FnSpray.burst(at + Vector3.UP * 0.5, Vector3.UP, 30, 9.0, 0.9, 0.38, aw, g.y)
	QiFx.wave(at + Vector3.UP * 0.15, 4.5, pal(aw)["main"], 0.42, false, 0.05)


## 觉醒开场：潮环炸成 r 米的水墙往外一推
static func awk_ring(c: Vector3, r: float) -> void:
	if not ok():
		return
	var g := ground(c)
	var low := c.y - g.y < 4.0
	var at := g if low else c - Vector3.UP * 1.0
	foam_crown(at, r * 0.4, 3.0, true, 0.0, 18)
	foam_ring(at, 1.0, r, 0.45, true, 0.8)
	FnSpray.burst(at + Vector3.UP * 0.5, Vector3.UP, 44, 12.0, 1.0, 0.42, true, g.y)
	QiFx.wave(at + Vector3.UP * 0.2, r * 1.2, pal(true)["main"], 0.45, false, 0.07)
	CgFx.ring_warp(c, Vector3.UP, r * 0.9, pal(true)["main"], 0.45, 0.07)


static func end_fx(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := ground(c)
	var at := g if c.y - g.y < 4.0 else c - Vector3.UP
	foam_ring(at, 1.0, 3.0, 0.35, aw)
	FnSpray.burst(at + Vector3.UP * 0.4, Vector3.UP, 14, 6.0, 1.0, 0.3, aw, g.y)


## 终结的海啸：月珠里倒出一道巨浪砸到 g —— 两层浪花冠 + 一圈往外冲的浪墙（四道大浪）+ 漫天水珠 + 平躺波动 + 裂缝
static func tsunami(g: Vector3, r: float) -> void:
	if not ok():
		return
	var p := pal(true)
	foam_crown(g, r * 0.6, r * 0.7, true, 0.0, 20)
	foam_crown(g, r * 0.35, r * 1.0, true, 0.08, 14)
	for i in (4 if not Vfx.lite else 3):
		var a := TAU * float(i) / 4.0 + 0.4
		var d := Vector3(cos(a), 0.0, sin(a))
		wave(g + d * 1.0 + Vector3.UP * 0.1, d, r * 1.6, 26.0, true, true, 4.0, 10.0, 3.6)
	FnSpray.burst(g + Vector3.UP * 1.0, Vector3.UP, 70, 16.0, 0.8, 0.5, true, g.y)
	FnSpray.burst(g + Vector3.UP * 0.6, Vector3.UP, 40, 10.0, 1.7, 0.4, true, g.y)
	QiFx.wave(g + Vector3.UP * 0.2, r * 2.4, p["main"], 0.55, false, 0.08)
	QiFx.wave(g + Vector3.UP * 0.25, r * 1.5, p["main"], 0.4, false, 0.06, 0.1)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, r * 1.5, p["main"], 0.5, 0.08)
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 0, p["light"], false, r * 1.5, 0.42, 0.12, 22)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, Color.WHITE.lerp(p["main"] as Color, 0.4), 2.6)
	Vfx.ground_break(g + Vector3.UP * 0.05, 1.4, 3.0)
	if not Vfx.lite:
		Vfx.space_crack(g + Vector3.UP * 1.5, p["main"], 4.0, 5, 0.5, 0.4)
	Vfx.flash_light(g + Vector3.UP * 2.0, p["light"], 3.0, 18.0, 0.3)


static func manga(center_world: Vector3, dur := 0.2) -> void:
	var zp: GDScript = load("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")
	if zp != null:
		zp.call("manga", center_world, dur)


# ---------- 预热 ----------

static func warm_nodes() -> Array:
	var out: Array = []
	if not HeroFx.ok():
		return out
	for aw: bool in [false, true]:
		for mode in 2:
			var mi := _mi(sphere(), pearl_mat(aw, mode))
			mi.scale = Vector3.ONE * 0.3
			out.append(mi)
		var w := _mi(FnFx.ring(0.5, 0.2), water_mat(aw, 0.0, 3.0))
		out.append(w)
		var f := _mi(FnFx.ring(0.5, 0.2), water_mat(aw, 1.0, 3.0, true))
		out.append(f)
	return out
