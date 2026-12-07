extends MeshInstance3D
## 2026-12-07 空战飞扑拖尾（参照 MIGHTREYA 录像：人化作一道蓝白光飞过去，身后一条长光带 + 几道白速度线；
## 用户：「镜头滞后，稍微倾斜侧面一点角度，然后飞过去（带点拖尾特效）」）。镜头那一半见 camera_rig.gd 的 fly_follow。
## 一条朝向镜头的光带，沿人的身体中心每帧落点，KEEP 秒内从头到尾按年龄变窄、锯齿剥落（shaders/fly_trail.gdshader，动漫风硬边、不半透明）；
## 飞的时候身边每 LINE_GAP 秒甩出一道细白速度线。手机档（Vfx.lite）点数和速度线减半。
##   FlyTrail.attach(node, sec, color)   node 身上挂一条（已经挂着就续时间），sec 秒后不再落新点、尾巴褪完自删
## 节点：挂在 Vfx.root 下，世界坐标顶点（top_level），自己算包围盒。

const SHADER := preload("res://shaders/fly_trail.gdshader")
const KEEP := 0.3              # 一个点活多久（秒）
const MAX_LEN := 16.0          # 光带最长多少米（飞得再快也不拖到镜头脚下：飞扑时镜头落后 20 米，光带从镜头底下穿过去会糊成一大块）
const WIDTH := 1.3             # 光带最宽处（米，约半个身高）
const NEAR_CUT := 3.0          # 离镜头这么近以内不画，NEAR_CUT ~ NEAR_CUT + NEAR_FADE 米之间收细
const NEAR_FADE := 7.0
const STEP := 0.25             # 落点间距下限（米）
const LINE_GAP := 0.035
const META := "fly_trail"

var _ref: WeakRef = null
var _left := 0.0
var _pts := PackedVector3Array()
var _ages := PackedFloat32Array()
var _im := ImmediateMesh.new()
var _mat := ShaderMaterial.new()
var _col := Color(0.45, 0.75, 1.0)
var _line_t := 0.0
var _width := WIDTH


static func attach(node: Node3D, sec: float, col := Color(0.45, 0.75, 1.0), width := WIDTH) -> Node3D:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree() or Vfx.root == null:
		return null
	if node.has_meta(META):
		var wr: Variant = node.get_meta(META)
		var old: Variant = wr.get_ref() if wr is WeakRef else null
		if old != null and is_instance_valid(old) and not (old as Node).is_queued_for_deletion():
			old.call("extend", sec)
			return old
	var t := MeshInstance3D.new()
	t.set_script(load("res://scripts/fly_trail.gd"))
	t.set("_ref", weakref(node))
	t.set("_left", sec)
	t.set("_col", col)
	t.set("_width", width)
	Vfx.root.add_child(t)
	node.set_meta(META, weakref(t))
	return t


func extend(sec: float) -> void:
	_left = maxf(_left, sec)


## 到了：node 身上的拖尾不再落新点（尾巴照常褪完）
static func stop(node: Node3D) -> void:
	if node == null or not is_instance_valid(node) or not node.has_meta(META):
		return
	var wr: Variant = node.get_meta(META)
	var t: Variant = wr.get_ref() if wr is WeakRef else null
	if t != null and is_instance_valid(t):
		t.set("_left", 0.0)


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _im
	_mat.shader = SHADER
	_mat.set_shader_parameter("edge_col", _col)
	_mat.set_shader_parameter("core_col", Color(1.0, 1.0, 1.0).lerp(_col, 0.08))
	_mat.set_shader_parameter("ink_col", Color(_col.r * 0.12, _col.g * 0.14, _col.b * 0.3))


func _head() -> Variant:
	var n: Variant = _ref.get_ref() if _ref != null else null
	if n == null or not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
		return null
	if (n as Object).has_method("center"):
		return n.call("center")
	return (n as Node3D).global_position + Vector3(0.0, 0.95, 0.0)


func _process(dt: float) -> void:
	_left -= dt
	for i in _ages.size():
		_ages[i] += dt
	var drop := 0
	while drop < _ages.size() and _ages[drop] > KEEP:
		drop += 1
	# 按长度截：从头往回量，超过 MAX_LEN 的老点丢掉
	var acc := 0.0
	var keep_from := 0
	for i in range(_pts.size() - 1, drop, -1):
		acc += _pts[i].distance_to(_pts[i - 1])
		if acc > MAX_LEN:
			keep_from = i - 1
			break
	drop = maxi(drop, keep_from)
	if drop > 0:
		_pts = _pts.slice(drop)
		_ages = _ages.slice(drop)
	var hv: Variant = _head() if _left > 0.0 else null
	if hv != null:
		var h: Vector3 = hv
		var lite := Vfx.lite
		var step := STEP * (2.0 if lite else 1.0)
		if _pts.is_empty() or _pts[_pts.size() - 1].distance_to(h) >= step:
			_pts.append(h)
			_ages.append(0.0)
		# 速度线：身边甩出几道细白线，顺着飞的方向
		_line_t -= dt
		if _line_t <= 0.0 and _pts.size() >= 2:
			_line_t = LINE_GAP * (2.0 if lite else 1.0)
			var d := h - _pts[maxi(_pts.size() - 3, 0)]
			if d.length_squared() > 0.04:
				d = d.normalized()
				var side := d.cross(Vector3.UP)
				if side.length_squared() < 1e-4:
					side = Vector3.RIGHT
				side = side.normalized()
				var up := side.cross(d).normalized()
				var a := randf() * TAU
				var o := (side * cos(a) + up * sin(a)) * randf_range(0.7, 2.2)
				Vfx._slash(h + o - d * randf_range(1.0, 4.0), d, Color(1.0, 1.0, 1.0), randf_range(3.5, 7.5), 0.06, 0.16)
	elif _pts.size() < 2:
		var n: Variant = _ref.get_ref() if _ref != null else null
		if n != null and is_instance_valid(n) and (n as Node).has_meta(META):
			(n as Node).remove_meta(META)
		queue_free()
		return
	_build(hv)


func _build(hv: Variant) -> void:
	_im.clear_surfaces()
	var pts := _pts.duplicate()
	var ages := _ages.duplicate()
	if hv != null and (pts.is_empty() or pts[pts.size() - 1].distance_to(hv) > 0.02):
		pts.append(hv)
		ages.append(0.0)
	var n := pts.size()
	if n < 2:
		return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else pts[n - 1] + Vector3(0.0, 2.0, 6.0)
	var lo := pts[0]
	var hi := pts[0]
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _mat)
	for i in n:
		var p := pts[i]
		var tg := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var side := tg.cross(eye - p)
		var nk := clampf((p.distance_to(eye) - NEAR_CUT) / NEAR_FADE, 0.0, 1.0)
		var ww := _width * 0.5 * nk * nk
		side = side.normalized() * ww if side.length_squared() > 1e-8 else Vector3.UP * ww
		var u := clampf(ages[i] / KEEP, 0.0, 1.0)
		# 按长度也往尾巴收：离头 MAX_LEN 处剥光（和年龄取大的）
		var from_head := 0.0
		for j in range(i, n - 1):
			from_head += pts[j].distance_to(pts[j + 1])
		u = maxf(u, clampf(from_head / MAX_LEN, 0.0, 1.0))
		_im.surface_set_uv(Vector2(u, 0.0))
		_im.surface_add_vertex(p - side)
		_im.surface_set_uv(Vector2(u, 1.0))
		_im.surface_add_vertex(p + side)
		lo = lo.min(p)
		hi = hi.max(p)
	_im.surface_end()
	custom_aabb = AABB(lo - Vector3.ONE * _width, hi - lo + Vector3.ONE * _width * 2.0)
