extends RefCounted
## 流霞缚仙绫（2026-12-02）的零碎画面（本机和联机共用的静态函数；绫带本身在 lf_ribbon.gd）：
##   eat_burst   吃下 / 觉醒开场：两条绫往外炸成一圈再收回 + 平躺的霞光气浪
##   warn_ring   天女散花的地上预警圈（半径 = 判定半径，一条贴地的绫圈慢慢收紧）
##   dash_wake   飞天绫舞的前锋：沿路每 5 米（手机 9 米）一圈立着的空间波动 + 两侧墨紫夹桃红的气浪弧
##   smash       天女散花砸下：平躺 / 立着的空间波动 + 冲击环 + 扬尘
##   manga       终结的漫画冲击帧（只本机）
## 故意不写 class_name。

const LfRibbon := preload("res://scripts/inherit/liuxia_fuxianling/lf_ribbon.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const TEAR := preload("res://shaders/air_tear.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")


static func ok() -> bool:
	return LfRibbon.ok()


static func pal(aw: bool) -> Dictionary:
	return LfRibbon.pal(aw)


static func main(aw: bool) -> Color:
	return pal(aw)["mid"]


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
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func eat_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	LfRibbon.whirl(null, pos, 3.0, 0.5, aw)
	var g := Vector3(pos.x, floor_at(pos.x, pos.z), pos.z)
	QiFx.wave((g if pos.y - g.y < 2.5 else pos - Vector3.UP) + Vector3.UP * 0.1, 4.5, main(aw), 0.45, false, 0.06)
	CgFx.ring_warp(pos, Vector3.UP, 2.4, main(aw), 0.4, 0.05)


## 地上一条绫圈（半径 r），secs 秒里慢慢转、往里收一点、最后剥落
static func warn_ring(g: Vector3, r: float, secs: float, aw: bool) -> void:
	if not ok():
		return
	var rb := LfRibbon.make(aw, 0.55)
	Vfx.root.add_child(rb)
	var wr: WeakRef = weakref(rb)
	var tw := rb.create_tween()
	tw.tween_method(func(x: float) -> void:
		var o: Variant = wr.get_ref()
		if o == null or not is_instance_valid(o):
			return
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var rr := r * (1.0 - 0.06 * x)
		for i in 40:
			var a := TAU * float(i) / 40.0 + x * 1.5
			pts.append(g + Vector3(cos(a) * rr, 0.08, sin(a) * rr))
			ws.append(1.0)
		(o as Node).call("draw", pts, 0.55, ws, true)
		(o as Node).call("set_glow", x)
		(o as Node).call("set_age", clampf((x - 0.9) / 0.1, 0.0, 1.0)), 0.0, 1.0, maxf(secs, 0.05))
	tw.tween_callback(rb.queue_free)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.05, main(aw), secs, true, 0.05)


## 墨紫夹桃红的断续气浪弧（air_tear 换色）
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
	m.set_shader_parameter("col_b", p["edge"])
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


## 飞天绫舞的前锋：from → to，secs 秒里按距离放立着的空间波动 + 气浪弧（离镜头太近的不放）
static func dash_wake(from: Vector3, to: Vector3, secs: float, aw: bool) -> void:
	if not ok():
		return
	var d := to - from
	var f := d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	var gap := 9.0 if Vfx.lite else 5.0
	var k := 1
	while float(k) * gap < d.length():
		var at := from + f * gap * float(k) + Vector3.UP * 0.9
		var dl := secs * gap * float(k) / maxf(d.length(), 0.1)
		var tw := Vfx.root.create_tween()
		tw.tween_interval(dl)
		tw.tween_callback(func() -> void:
			if not ok() or _cam_d(at) < 4.0:
				return
			CgFx.ring_warp(at, f, 2.2, main(aw), 0.4, 0.06)
			tear(at, f, 1.4, 3.2, 0.42, aw))
		k += 1
	QiFx.wave(from, 3.0, main(aw), 0.3, true, 0.05)


## 飞天绫舞的蓄势（0.25 秒前摇 = PvP 读招）：两条绫往两边张开成一对大翼 + 往里收的平躺波动
static func dance_windup(c: Vector3, f: Vector3, secs: float, aw: bool) -> void:
	if not ok():
		return
	var ff := Vector3(f.x, 0.0, f.z)
	ff = ff.normalized() if ff.length_squared() > 1e-4 else Vector3.FORWARD
	var side := ff.cross(Vector3.UP).normalized()
	for sx: float in [-1.0, 1.0]:
		var rb := LfRibbon.make(aw, 0.9)
		Vfx.root.add_child(rb)
		var wr: WeakRef = weakref(rb)
		var tw := rb.create_tween()
		tw.tween_method(func(x: float) -> void:
			var o: Variant = wr.get_ref()
			if o == null or not is_instance_valid(o):
				return
			var pts := PackedVector3Array()
			for i in 9:
				var k := float(i) / 8.0
				var spread := 4.2 * x
				pts.append(c + side * sx * (0.3 + spread * k) - ff * (0.4 + 1.2 * k * k) + Vector3.UP * (0.4 * sin(k * PI) + 0.6 * k * x))
			(o as Node).call("set_glow", x)
			(o as Node).call("draw", pts, 0.9), 0.0, 1.0, maxf(secs, 0.05))
		tw.tween_method(func(x: float) -> void:
			var o2: Variant = wr.get_ref()
			if o2 != null and is_instance_valid(o2):
				(o2 as Node).call("set_age", x), 0.0, 1.0, 0.15)
		tw.tween_callback(rb.queue_free)
	QiFx.wave(c, 3.6, main(aw), secs, true, 0.06)


## 天女散花砸下
static func smash(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.3, main(aw), 0.55, false, 0.07)
	CgFx.ring_warp(g + Vector3.UP * 0.3, Vector3.UP, r, main(aw), 0.5, 0.07)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, main(aw), 1.6)
	Vfx.dust(g + Vector3.UP * 0.1, 10 if Vfx.lite else 18, 7.0, 1.6)
	var p := pal(aw)
	Vfx.debris(g + Vector3.UP * 0.5, Vector3.UP, [p["edge"], p["mid"], p["hi"]], 8 if Vfx.lite else 16, 9.0, 0.8)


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


## 预热：绫带材质（两套配色各一条，画一小段）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for on: bool in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = QuadMesh.new()
		mi.material_override = LfRibbon.make_mat(on)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out
