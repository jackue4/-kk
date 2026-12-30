extends MeshInstance3D
## World-space triangle strips. No dependency on the scene's current camera.
## 接入时改过：原来每个顶点三次引擎调用，网页上太慢。现在一帧的笔画先攒进数组，finish() 一次提交，画出来一样。
const BRUSH = preload("shaders/brush.gdshader")
var strokes := ArrayMesh.new()
var brightness := 1.0
var detail := 1.0
var _verts := PackedVector3Array()
var _uvs := PackedVector2Array()
var _cols := PackedColorArray()
var _tris := PackedInt32Array()

func _init() -> void:
	mesh = strokes
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = BRUSH
	mat.render_priority = 4
	material_override = mat
	extra_cull_margin = 12.

func begin(strength: float) -> void:
	_verts.clear()
	_uvs.clear()
	_cols.clear()
	_tris.clear()
	brightness = strength

func stroke(points: PackedVector3Array, widths: PackedVector3Array, color: Color) -> void:
	if points.size() < 2 or color.a * brightness <= 0.001:
		return
	var col := Color(color.r,color.g,color.b,minf(color.a*brightness,1.))
	var n := _verts.size()
	for i in points.size():
		_verts.append(points[i] - widths[i])
		_verts.append(points[i] + widths[i])
		_uvs.append(Vector2.ZERO)
		_uvs.append(Vector2.RIGHT)
		_cols.append(col)
		_cols.append(col)
		if i > 0:
			var k := n + i*2
			_tris.append_array([k-2, k, k+1, k+1, k-1, k-2])

func finish() -> void:
	strokes.clear_surfaces()
	if _tris.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_TEX_UV] = _uvs
	arr[Mesh.ARRAY_COLOR] = _cols
	arr[Mesh.ARRAY_INDEX] = _tris
	strokes.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

func arc(center: Vector3, radius: float, width: float, phase: float, sweep: float, height: float,
		lean: float, tint: Color, segments := 64, upright := false) -> void:
	if radius < .001 or width < .0001 or tint.a * brightness <= .001:
		return
	segments = maxi(8,int(segments*detail))
	var pts := PackedVector3Array()
	var dirs := PackedVector3Array()
	for i in segments + 1:
		var u := float(i) / segments
		var a := phase + sweep * u
		var radial := Vector3(cos(a),0.,sin(a))
		var drift := (u - .5)*height + sin(a+.6)*lean*radius
		pts.append(center + radial*radius + Vector3.UP*drift)
		var normal := Vector3.UP if upright else radial
		dirs.append(normal*width*pow(maxf(0.,sin(PI*u)),.68))
	stroke(pts,dirs,tint)

func lightning(start: Vector3, end: Vector3, width: float, t: float, tint: Color) -> void:
	if tint.a * brightness <= .001:
		return
	var points := PackedVector3Array()
	var widths := PackedVector3Array()
	var key := floorf(t*19.)
	var length_m := start.distance_to(end)
	var dir := (end-start).normalized()
	var right := dir.cross(Vector3.BACK).normalized()
	for i in 17:
		var u := i/16.
		var fade := sin(u*PI)
		var j := float(i)+key*8.3
		var zig := sin(j*2.31)+.5*sin(j*1.21)+1.4*sin(j*.67)
		points.append(start.lerp(end,u) + right*fade*zig*length_m*.055)
		widths.append(right*width*(1.1-u)*(.77+.3*sin(j*4.)))
	stroke(points,widths,tint)
