extends Node3D
## 旋风破罡（2026-12-02）的「破罡」层数：挂在被打的人头顶 —— 三个立着的小风环排成一排（朝镜头），亮几个 = 几层；
## 第三层亮起来时三个环一起转快、发白（下一道风罡碎）。本机（kit 记账）和远端（FX_GUARD）同一个节点。
## 节点挂在 Vfx.root 下（top_level 跟着宿主走），宿主的 meta "xp42_badge" 存它的 weakref；宿主没了 / 层数 0 / 超时就淡掉删掉。
## 一个环 0.24 米半径（手机 6 米外三颗 ≈ 1.5 米宽一排，读得出）。故意不写 class_name。

const XpWind := preload("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
const META := "xp42_badge"
const LIFE := 5.0
const R := 0.3

var host_wr: WeakRef = null
var n := 0
var aw := false
var life := LIFE
var _rings: Array = []
var _on_m: ShaderMaterial = null
var _off_m: ShaderMaterial = null
var _t := 0.0
var _k := 0.0


## 宿主头顶的层数显示：n 层（0 = 收掉）。返回节点（可能是 null）
static func show_on(host: Node3D, stacks: int, on: bool) -> Node3D:
	if host == null or not is_instance_valid(host) or not XpWind.ok():
		return null
	var b := of(host)
	if b == null:
		if stacks <= 0:
			return null
		b = (load("res://scripts/inherit/xuanfeng_pogang/xp_badge.gd") as GDScript).new()
		b.name = "XpBadge"
		b.set("host_wr", weakref(host))
		b.set("aw", on)
		Vfx.root.add_child(b)
		host.set_meta(META, weakref(b))
	b.call("set_n", stacks, on)
	return b


static func of(host: Node3D) -> Node3D:
	if host == null or not is_instance_valid(host) or not host.has_meta(META):
		return null
	var wr: Variant = host.get_meta(META)
	var b: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
	if b != null and is_instance_valid(b) and not (b as Node).is_queued_for_deletion():
		return b as Node3D
	return null


func _ready() -> void:
	top_level = true
	_on_m = XpWind.mat(aw, 0.0, 0.9, 6.0)
	_off_m = XpWind.mat(aw, 0.0, 0.35, 1.0, true)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = XpWind.ring(R, 0.14)
		mi.material_override = _off_m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_rings.append(mi)
	scale = Vector3.ONE * 0.05


func set_n(stacks: int, on: bool) -> void:
	n = clampi(stacks, 0, 3)
	if on != aw:
		aw = on
		XpWind.apply_pal(_on_m, on)
		XpWind.apply_pal(_off_m, on, true)
	life = LIFE
	for i in _rings.size():
		var mi := _rings[i] as MeshInstance3D
		var lit := i < n
		mi.material_override = _on_m if lit else _off_m
		if lit and i == n - 1:
			mi.scale = Vector3.ONE * 1.6      # 新亮的那颗鼓一下
	_on_m.set_shader_parameter("flash", 0.6 if n >= 3 else 0.0)


func _process(dt: float) -> void:
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	life -= dt
	if h == null or not is_instance_valid(h) or not (h as Node3D).is_inside_tree() or n <= 0 or life <= 0.0:
		_k = move_toward(_k, 0.0, dt * 5.0)
		scale = Vector3.ONE * maxf(_k, 0.01)
		if _k <= 0.0:
			queue_free()
		return
	_t += dt
	_k = move_toward(_k, 1.0, dt * 6.0)
	scale = Vector3.ONE
	var hn := h as Node3D
	var top := hn.global_position + Vector3.UP * 2.55
	if hn.has_method("aim_point"):
		top = (hn.call("aim_point") as Vector3) + Vector3.UP * 1.45
	elif hn.has_method("center"):
		top = (hn.call("center") as Vector3) + Vector3.UP * 1.35
	var cam := get_viewport().get_camera_3d()
	var right := Vector3.RIGHT
	var to_cam := Vector3.BACK
	if cam != null:
		right = cam.global_basis.x
		to_cam = (cam.global_position - top).normalized()
	global_position = top
	var spin := 9.0 if n >= 3 else 3.0
	for i in _rings.size():
		var mi := _rings[i] as MeshInstance3D
		mi.scale = mi.scale.lerp(Vector3.ONE, minf(1.0, dt * 8.0))
		# 环立起来朝着镜头（环面法线 = 朝镜头），自己绕法线转
		var nrm := to_cam
		var zz := right.cross(nrm).normalized()
		var b := Basis(right, nrm, zz).orthonormalized().rotated(nrm, _t * spin + float(i))
		mi.global_transform = Transform3D(b.scaled(mi.scale * _k), top + right * (float(i) - 1.0) * R * 2.6)


## 罡碎：环一起炸开收掉
func pop() -> void:
	n = 0
	life = 0.0
