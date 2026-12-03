extends Node3D
## 红线同心（2026-12-02）的一根红线：从 src 的右手连到 dst 的右手（或 b_fixed 这个点：飞出去的线头），悬链线（两人越近垂得越低）、
## 朝镜头展开的线带（ImmediateMesh，ht_thread.gdshader mode 0：墨边 / 胭脂 / 亮芯 + 一道流光）。
##   · taut：绷直、发亮、抖（收线 / 拔河）· pulse()：一颗心形光从我这头冲到他那头（回响 / 同伤）· cut()：断成两截往下垂、淡掉
## 端点没了（人走了 / 死了）自己断。本机和联机同一个节点（kit 建 / remote_fx 建）。故意不写 class_name。

const HtFx := preload("res://scripts/inherit/hongxian_tongxin/ht_fx.gd")
const SEG := 20

var src_wr: WeakRef = null
var dst_wr: WeakRef = null
var b_fixed := Vector3.INF
var aw := false
var width := 0.1
var taut := 0.0
var shake := 0.0
var len_now := 0.0                # 自检：现在多长
var pulses := 0                   # 自检：冲过几颗心
var _im: ImmediateMesh = null
var _mi: MeshInstance3D = null
var _m: ShaderMaterial = null
var _pulse_t := -1.0
var _dying := false
var _die_t := 0.0
var _a := Vector3.INF
var _b := Vector3.INF
var _t := 0.0
var deco := true                  # 线中间挂一只金铃、他那头一个小心结（连上的那根才挂；飞出去的线头不挂）
var _bell: MeshInstance3D = null
var _tip: MeshInstance3D = null


static func make(src: Node3D, dst: Node3D, aw_on: bool, w := 0.1, with_deco := true) -> Node3D:
	if not HtFx.ok():
		return null
	var n: Node3D = (load("res://scripts/inherit/hongxian_tongxin/ht_thread.gd") as GDScript).new()
	n.set("deco", with_deco)
	n.set("src_wr", weakref(src) if src != null else null)
	n.set("dst_wr", weakref(dst) if dst != null else null)
	n.set("aw", aw_on)
	n.set("width", w)
	n.name = "HtThread"
	Vfx.root.add_child(n)
	return n


func _ready() -> void:
	_im = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_m = HtFx.mat(aw, 0)
	_mi.material_override = _m
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_mi.top_level = true
	_mi.global_transform = Transform3D.IDENTITY
	_mi.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
	if deco:
		for k in 2:
			var q := MeshInstance3D.new()
			q.mesh = HtFx.quad()
			q.material_override = HtFx.mat(aw, 2 if k == 0 else 1)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(q)
			q.top_level = true
			if k == 0:
				_bell = q
			else:
				_tip = q


func set_aw(on: bool) -> void:
	aw = on
	if _m != null:
		HtFx.apply_pal(_m, on)
	for q: Variant in [_bell, _tip]:
		if q != null and is_instance_valid(q):
			HtFx.apply_pal((q as MeshInstance3D).material_override as ShaderMaterial, on)


func set_b(p: Vector3) -> void:
	b_fixed = p


func pulse() -> void:
	_pulse_t = 0.0
	pulses += 1


func cut() -> void:
	if _dying:
		return
	_dying = true
	_die_t = 0.0
	if _a != Vector3.INF and _b != Vector3.INF:
		HtFx.snap_fx(_a, _b, aw)


func alive() -> bool:
	return not _dying


func ends() -> Array:
	return [_a, _b]


func _end(wr: WeakRef) -> Vector3:
	if wr == null:
		return Vector3.INF
	var n: Variant = wr.get_ref()
	if n == null or not is_instance_valid(n):
		return Vector3.INF
	return HtFx.hand_of(n as Node3D)


func _process(dt: float) -> void:
	_t += dt
	var a := _end(src_wr)
	var b := b_fixed if b_fixed != Vector3.INF else _end(dst_wr)
	if a == Vector3.INF or b == Vector3.INF:
		if not _dying:
			cut()
		if a == Vector3.INF:
			a = _a
		if b == Vector3.INF:
			b = _b
	if a == Vector3.INF or b == Vector3.INF:
		queue_free()
		return
	_a = a
	_b = b
	var d := a.distance_to(b)
	len_now = d
	var sag := (1.0 - taut) * clampf((15.0 - d) * 0.09, 0.06, 1.2)
	if _dying:
		_die_t += dt
		sag += _die_t * 6.0
		_m.set_shader_parameter("alpha", clampf(1.0 - _die_t / 0.4, 0.0, 1.0))
		if _die_t >= 0.4:
			queue_free()
			return
	var pts := PackedVector3Array()
	pts.resize(SEG + 1)
	var side := (b - a).cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	for i in SEG + 1:
		var u := float(i) / float(SEG)
		var p := a.lerp(b, u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
		if _dying:
			# 断成两截：中间裂开、两头各自往下垂
			var k := clampf(_die_t / 0.4, 0.0, 1.0)
			p += (a - b).normalized() * (0.5 - u) * k * d * 0.25 * (1.0 if u < 0.5 else -1.0) * -1.0
		if shake > 0.0 or taut > 0.5:
			var s := maxf(shake, (taut - 0.5) * 0.12)
			p += (side * sin(_t * 47.0 + u * 23.0) + Vector3.UP * cos(_t * 39.0 + u * 17.0)) * s * sin(u * PI)
		pts[i] = p
	HtFx.ribbon(_im, pts, width * (1.0 + 0.4 * taut))
	if _bell != null:
		# 金铃挂在线最低的地方（悬链线中点），一晃一晃；远了按距离放大一点（14 米外也读得出一颗金点）
		var cam := get_viewport().get_camera_3d()
		var far_k := clampf((cam.global_position.distance_to(pts[SEG / 2]) if cam != null else d) / 9.0, 1.0, 2.2)
		var mid := pts[SEG / 2] + Vector3.DOWN * 0.16 + Vector3(sin(_t * 3.3), 0.0, cos(_t * 2.7)) * 0.04
		_bell.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.5 * far_k), mid)
		_bell.visible = not _dying or _die_t < 0.15
		_tip.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.36 * far_k * (1.0 + 0.15 * sin(_t * 6.0))), b)
		_tip.visible = not _dying
	_m.set_shader_parameter("taut", taut)
	if _pulse_t >= 0.0:
		_pulse_t += dt / 0.25
		_m.set_shader_parameter("pulse", _pulse_t)
		if _pulse_t >= 1.0:
			_pulse_t = -1.0
			_m.set_shader_parameter("pulse", -1.0)
			HtFx.sprite(b, 0.55, 1, aw, 0.35)
