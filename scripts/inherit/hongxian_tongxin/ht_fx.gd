extends RefCounted
## 红线同心（2026-12-02，凡阶 · 护）的画面库：本机（kit）和联机（kit.remote_fx）调同一套 static 函数。
## 全是线带 / 面片上画出来的虚影（ht_thread.gdshader 按 mode 画：红线 / 心 / 金铃 / 同心结）。颜色：胭脂红线 + 一点金（铃、穗），觉醒转酒红。
## 白格子地上靠墨边读形状；线是粗的（0.1 米，三层色 + 墨边），不是一根像素线。缓存挂 Vfx.root 的 meta。故意不写 class_name。

const SH := preload("res://assets/inherit/hongxian_tongxin/ht_thread.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

## 暗 lo / 本色 mid / 亮 hi / 金 gold / 墨 ink（DESIGN 第二节）
const PAL := {"lo": Color(0.3, 0.02, 0.08), "mid": Color(0.92, 0.12, 0.28), "hi": Color(1.0, 0.7, 0.75), "gold": Color(1.0, 0.82, 0.45), "ink": Color(0.1, 0.0, 0.03)}
const PAL_AW := {"lo": Color(0.2, 0.02, 0.12), "mid": Color(0.62, 0.08, 0.35), "hi": Color(1.0, 0.6, 0.8), "gold": Color(1.0, 0.86, 0.5), "ink": Color(0.06, 0.0, 0.03)}


static func ok() -> bool:
	return HeroFx.ok()


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_gold", p["gold"])
	m.set_shader_parameter("col_ink", p["ink"])


## mode 0 线 · 1 心 · 2 金铃 · 3 同心结；面片（1~3）一律朝镜头
static func mat(aw: bool, mode := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, aw)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("taut", 0.0)
	m.set_shader_parameter("pulse", -1.0)
	m.set_shader_parameter("flow", 1.0)
	m.set_shader_parameter("bb", mode != 0)
	return m


static func quad() -> Mesh:
	if Vfx.root.has_meta("ht_quad"):
		return Vfx.root.get_meta("ht_quad") as Mesh
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("ht_quad", q)
	return q


static func _cam() -> Camera3D:
	return Vfx.root.get_viewport().get_camera_3d() if ok() else null


static func _cam_d(p: Vector3) -> float:
	var cam := _cam()
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func floor_at(x: float, z: float) -> float:
	if not ok():
		return 0.0
	var cam := _cam()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func _ground(p: Vector3) -> Vector3:
	var fy := floor_at(p.x, p.z)
	return Vector3(p.x, fy if p.y - fy < 4.0 else p.y - 1.0, p.z)


## 人的右手（小指那根线拴在这儿）：本机主角 / 远端木偶都有 hero.hand_r；没有就用身体中心
static func hand_of(n: Node3D) -> Vector3:
	if n == null or not is_instance_valid(n):
		return Vector3.INF
	var h: Variant = n.get("hero")
	if h is Node3D and is_instance_valid(h):
		var hr: Variant = (h as Node3D).get("hand_r")
		if hr is Node3D and is_instance_valid(hr) and (hr as Node3D).is_visible_in_tree():
			return (hr as Node3D).global_position
		return (h as Node3D).global_position + Vector3.UP * 1.0
	if n.has_method("center"):
		return n.call("center") as Vector3
	if n is Node3D and Proj.alive(n):
		return Proj.aim_of(n)
	return n.global_position + Vector3.UP


## 线带（ImmediateMesh 三角带）：pts 世界坐标，w 宽；朝镜头展开
static func ribbon(im: ImmediateMesh, pts: PackedVector3Array, w: float) -> void:
	im.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var cam := _cam()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n:
		var p := pts[i]
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		var v := eye - p
		var sd := t.cross(v)
		sd = sd.normalized() if sd.length_squared() > 1e-8 else Vector3.UP
		var u := float(i) / float(n - 1)
		# 远处保底宽度：按离镜头的距离放宽（14 米外的线也有几个像素粗，不缩成一根头发丝）
		var wi := maxf(w, v.length() * 0.016)
		im.surface_set_uv(Vector2(u, 0.0))
		im.surface_add_vertex(p - sd * wi * 0.5)
		im.surface_set_uv(Vector2(u, 1.0))
		im.surface_add_vertex(p + sd * wi * 0.5)
	im.surface_end()


## 一个朝镜头的面片（心 / 铃 / 结），dur 秒后自己淡掉；vel 飞出去
static func sprite(pos: Vector3, size: float, mode: int, aw: bool, dur := 0.6, vel := Vector3.ZERO, grav := 0.0) -> MeshInstance3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = quad()
	var m := mat(aw, mode)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * 0.4
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, minf(0.12, dur * 0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if vel != Vector3.ZERO or grav != 0.0:
		var end := pos + vel * dur + Vector3.DOWN * grav * dur * dur * 0.5
		tw.tween_property(mi, "global_position", end, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/alpha", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.chain().tween_callback(mi.queue_free)
	return mi


# ---------- 招式画面 ----------

## 心结炸开：一颗大心一鼓 → 十几片心形碎片飞出去 + 平躺气浪 + 立着的波动 + 朝镜头一圈
static func knot(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	sprite(c, 1.4, 3, aw, 0.35)
	var n := 8 if Vfx.lite else 14
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.3
		var d := Vector3(cos(a), randf_range(-0.2, 0.7), sin(a)).normalized()
		sprite(c + d * 0.3, randf_range(0.35, 0.55), 1, aw, randf_range(0.45, 0.65), d * r * 1.6, 2.0)
	var g := _ground(c)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.25, pal(aw)["mid"], 0.45, false, 0.05)
	CgFx.ring_warp(c, Vector3.UP, r * 0.8, pal(aw)["hi"], 0.4, 0.06)
	Vfx.space_ring(c, r * 0.45, pal(aw)["mid"], 0.4, 0.04)
	Sfx.play("punch_heavy", -6.0, 1.2)


## 命中那一下（线连上）：对方小指炸一圈心形光
static func link_pop(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	sprite(c, 0.9, 1, aw, 0.5)
	for i in (4 if Vfx.lite else 7):
		var a := TAU * float(i) / 7.0
		sprite(c, 0.3, 1, aw, 0.4, Vector3(cos(a), 0.5, sin(a)) * 3.0, 1.0)
	Vfx.space_ring(c, 0.9, pal(aw)["mid"], 0.35, 0.03)
	Sfx.play("chip", -8.0, 1.8)


## 鹊桥：沿路每 3 米一圈立着的波动 + 几颗心
static func bridge(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var d := b - a
	var l := d.length()
	if l < 0.5:
		return
	var n := int(clampf(l / (6.0 if Vfx.lite else 3.0), 1.0, 6.0))
	for i in n:
		var p := a.lerp(b, (float(i) + 0.5) / float(n))
		if _cam_d(p) < 4.5:
			continue
		CgFx.ring_warp(p, d / l, 1.5, pal(aw)["mid"], 0.35, 0.05)
		sprite(p, 0.45, 1, aw, 0.4, Vector3.UP * 1.0)
	Sfx.play("elem_thread_cast", -8.0, 1.03)


## 鹊桥落地那一脚
static func stomp(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := _ground(c)
	Vfx.space_ring(c, 1.6, pal(aw)["mid"], 0.4, 0.05)
	QiFx.wave(g + Vector3.UP * 0.1, 3.2, pal(aw)["mid"], 0.4, false, 0.05)
	sprite(c, 1.0, 1, aw, 0.4)
	Sfx.play("fist_boom", -8.0, 1.2)


## 抡甩：一圈红线光弧（6 米）+ 甩出去的方向一串立着的波动
static func swing(c: Vector3, out: Vector3, aw: bool) -> void:
	if not ok():
		return
	var f := out.normalized() if out.length_squared() > 1e-4 else Vector3.FORWARD
	CgFx.slash(c, f, f.cross(Vector3.UP), 6.0, 300, pal(aw)["mid"], false, 0.35)
	for i in (3 if Vfx.lite else 5):
		var p := c + f * (3.0 + 4.0 * float(i))
		CgFx.ring_warp(p, f, 1.8 + 0.2 * float(i), pal(aw)["mid"], 0.35, 0.05)
	Sfx.play("elem_thread_cast", -4.0, 0.94)


## 线断：两截线头往下飘、一声脆响
static func snap_fx(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var m := a.lerp(b, 0.5)
	sprite(m, 0.6, 1, aw, 0.4)
	for i in 5:
		sprite(a.lerp(b, randf()), 0.28, 1, aw, 0.6, Vector3(randf_range(-1, 1), 0.5, randf_range(-1, 1)), 3.0)
	Sfx.play("chip", -6.0, 2.2)


## 生死契：我身上一颗大心，心跳似的一鼓一鼓
static func pact(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	sprite(c + Vector3.UP * 0.8, 1.3, 1, aw, 0.5)
	QiFx.wave(_ground(c) + Vector3.UP * 0.1, 4.0, pal(aw)["mid"], 0.5, true, 0.05)
	Sfx.fin("hongxian_tongxin", 2.5)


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

static func warm_nodes() -> Array:
	var out: Array = []
	if not ok():
		return out
	for aw: bool in [false, true]:
		for mode in 4:
			var mi := MeshInstance3D.new()
			mi.mesh = quad()
			mi.material_override = mat(aw, mode)
			out.append(mi)
	# 线带是 ImmediateMesh（另一种网格）：摆一条
	var im := ImmediateMesh.new()
	var pts := PackedVector3Array([Vector3.ZERO, Vector3(0.5, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)])
	ribbon(im, pts, 0.1)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = im
	mi2.material_override = mat(false, 0)
	out.append(mi2)
	return out
