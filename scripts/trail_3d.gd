class_name Trail3D
extends MeshInstance3D
## 面向相机的细带拖尾（世界空间）。按时间留存，速度越快拖尾越长。
## 宽度曲线：头部一点起锋、瞬间到满宽，然后一路收细到尾部成尖。
## min_px 给一个屏幕像素下限：镜头拉远时线不会细到消失，也就不需要靠加宽加亮来显形。
## 挂在不移动的节点下，用 point_fn 取每帧的头部位置。

var lifetime := 0.5
var width := 0.1
var min_px := 0.0
var taper := 1.0   # 收尖指数：越大越早变细
var emitting := false
var tint := Color.WHITE
var point_fn: Callable
var min_step := 0.04
var time_scale := 1.0  # 近战剑光随顿帧一起定格
var smooth := 0        # 相邻两个采样点之间再插几个 Catmull-Rom 点：高速追踪的弹道拖尾不再折成折线

# 手机高刷新率或长寿命拖尾仍可能积下许多采样，限制实际送入网格的中心线点数。
const LITE_MAX_POINTS := 64

var _pts := PackedVector3Array()
var _born := PackedFloat32Array()
var _trail_mesh := ArrayMesh.new()
# 暂存中心线、年龄和网格属性，稳态点数不变时复用原缓冲。
var _us := PackedFloat32Array()
var _sp := PackedVector3Array()
var _su := PackedFloat32Array()
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _surface_arrays: Array = []
var _time := 0.0
var _drawn := false


func _init() -> void:
	mesh = _trail_mesh
	_surface_arrays.resize(Mesh.ARRAY_MAX)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	process_priority = 30  # 在角色/飞剑/相机之后更新


func clear() -> void:
	_pts.clear()
	_born.clear()


func _process(dt: float) -> void:
	_time += dt * time_scale
	var cut := 0
	while cut < _born.size() and _time - _born[cut] > lifetime:
		cut += 1
	if cut > 0:
		_pts = _pts.slice(cut)
		_born = _born.slice(cut)

	if emitting and point_fn.is_valid():
		var head: Vector3 = point_fn.call()
		var n0 := _pts.size()
		if n0 == 0 or _pts[n0 - 1].distance_squared_to(head) > min_step * min_step:
			_pts.append(head)
			_born.append(_time)

	_redraw()


# 单独重建网格，便于用同一组采样比较提交开销和绘制结果。
func _redraw() -> void:
	var n := _pts.size()
	var viewport := get_viewport()
	var cam := viewport.get_camera_3d()
	if n < 3 or cam == null:
		if _drawn:
			_trail_mesh.clear_surfaces()
			_drawn = false
		return
	var cpos := cam.global_position
	var cfwd := -cam.global_basis.z
	var px_k := 0.0
	if min_px > 0.0:
		var vh := maxf(viewport.get_visible_rect().size.y, 1.0)
		px_k = min_px * 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / vh

	_us.resize(n)
	for j in n:
		_us[j] = clampf((_time - _born[j]) / lifetime, 0.0, 1.0)
	var pts := _pts
	var us := _us
	var lite := Vfx.lite
	var steps := maxi(mini(smooth, 1) if lite else smooth, 0) + 1
	var dense_count := (n - 1) * steps + 1
	var draw_count := mini(dense_count, LITE_MAX_POINTS) if lite else dense_count
	if steps > 1 or draw_count < dense_count:
		_sp.resize(draw_count)
		_su.resize(draw_count)
		if draw_count < dense_count:
			_thin_points(n, steps, dense_count, draw_count)
		else:
			_smooth_points(n, steps)
		pts = _sp
		us = _su
		n = draw_count

	# 每个中心线点对应一对顶点。颜色整条相同，批量填充可省掉逐顶点的颜色调用。
	var vertex_count := n * 2
	_vertices.resize(vertex_count)
	_colors.resize(vertex_count)
	_uvs.resize(vertex_count)
	_colors.fill(tint)
	for i in n:
		var j := n - 1 - i  # 从头(最新)到尾
		var p := pts[j]
		var u := us[j]
		var tg := pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]
		var side := tg.cross(cpos - p)
		if side.length_squared() < 1e-10:
			side = Vector3.UP
		var full := maxf(width, px_k * maxf((p - cpos).dot(cfwd), 0.1))
		var w := full * 0.5 * smoothstep(0.0, 0.05, u + 0.004) * pow(1.0 - u, taper)
		side = side.normalized() * w
		var v := i * 2
		_vertices[v] = p + side
		_vertices[v + 1] = p - side
		_uvs[v] = Vector2(u, 0.0)
		_uvs[v + 1] = Vector2(u, 1.0)

	# 点数、UV 和包围盒随采样及老化变化，一次提交完整曲面。
	_surface_arrays[Mesh.ARRAY_VERTEX] = _vertices
	_surface_arrays[Mesh.ARRAY_COLOR] = _colors
	_surface_arrays[Mesh.ARRAY_TEX_UV] = _uvs
	_trail_mesh.clear_surfaces()
	_trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, _surface_arrays)
	# 提交后解除额外引用，避免下一帧写暂存数组时触发写时复制。
	_surface_arrays[Mesh.ARRAY_VERTEX] = null
	_surface_arrays[Mesh.ARRAY_COLOR] = null
	_surface_arrays[Mesh.ARRAY_TEX_UV] = null
	_drawn = true


func _smooth_points(n: int, steps: int) -> void:
	# 桌面沿用逐段的 Catmull-Rom 采样和 Float32 年龄，保持原来的曲线和收尖。
	for j in n - 1:
		var a := _pts[maxi(j - 1, 0)]
		var b := _pts[j]
		var c := _pts[j + 1]
		var d := _pts[mini(j + 2, n - 1)]
		var u0 := _us[j]
		var u1 := _us[j + 1]
		var offset := j * steps
		for s in steps:
			var f := float(s) / float(steps)
			_sp[offset + s] = b.cubic_interpolate(c, a, d, f)
			_su[offset + s] = lerpf(u0, u1, f)
	_sp[-1] = _pts[n - 1]
	_su[-1] = _us[n - 1]


func _thin_points(n: int, steps: int, dense_count: int, draw_count: int) -> void:
	# 超过 lite 上限时沿整条曲线抽样，保留首尾和原始年龄，只计算实际会显示的点。
	for i in draw_count:
		@warning_ignore("integer_division")
		var sample := i * (dense_count - 1) / (draw_count - 1)
		@warning_ignore("integer_division")
		var j := sample / steps
		var s := sample % steps
		var b := _pts[j]
		var u := _us[j]
		if s != 0:
			var a := _pts[maxi(j - 1, 0)]
			var c := _pts[j + 1]
			var d := _pts[mini(j + 2, n - 1)]
			var f := float(s) / float(steps)
			b = b.cubic_interpolate(c, a, d, f)
			u = lerpf(u, _us[j + 1], f)
		_sp[i] = b
		_su[i] = u
