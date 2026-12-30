extends RefCounted
## 近水完全沿用 CO 原格。周边的平水面用环带接到天际线，内城完全在
## co_sea 的 discard 正方形中时，空出中心洞，避免提交和着色隐藏的水面。
const AXIS_LIMIT := 418.75
const ZONES := [536.,685.,880.,1160.,1520.,2200.,3450.,5840.,8800.,11150.]
var surf: ArrayMesh
var rim: ArrayMesh
var _inside := false


func apply(mi: MeshInstance3D) -> void:
	var p := mi.position
	var inside := maxf(absf(p.x),absf(p.z)) + AXIS_LIMIT < (955.0 if _inside else 939.0)
	if inside != _inside:
		mi.mesh = rim if inside else surf
		_inside = inside


func _mesh(pos: PackedVector3Array, idx: PackedInt32Array) -> ArrayMesh:
	var n := PackedVector3Array()
	n.resize(pos.size())
	n.fill(Vector3.UP)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return mesh


func build(lite: bool) -> void:
	var k := 38 if lite else 84
	var step := 16 if lite else 30
	var n := k/2
	var ax := PackedFloat32Array()
	var prior := PackedFloat32Array()
	for i in k+1:
		var u := float(i-n)/float(k)
		var x := signf(u)*(absf(u)*150.+pow(absf(u),5.)*11000.)
		ax.append(x)
		prior.append(x/AXIS_LIMIT)
	var edge := PackedVector3Array()
	var ends := PackedInt32Array()
	# 第一圈与正方形边缘逐点对齐。之后收至等间隔，保留视距末端的曲率。
	var span := AXIS_LIMIT
	var start := 0
	for slice in ZONES.size()+1:
		var points := PackedFloat32Array()
		if slice == 0:
			points = prior
		else:
			span = ZONES[slice-1]
			for i in step+1:
				points.append(2.0*float(i)/float(step)-1.0)
		var base := edge.size()
		var count := points.size()-1
		for side in 4:
			for i in count:
				var a := points[i]*span
				match side:
					0: edge.append(Vector3(a,0,-span))
					1: edge.append(Vector3(span,0,a))
					2: edge.append(Vector3(-a,0,span))
					3: edge.append(Vector3(-span,0,-a))
			if slice == 0:
				continue
			var last := prior.size()-1
			var j := 0
			var h := 0
			while j < last or h < count:
				ends.append(start+(last*side+j)%(4*last))
				ends.append(base+(count*side+h)%(4*count))
				if h==count or (j<last and prior[j+1] <= points[h+1]):
					j += 1
					ends.append(start+(last*side+j)%(4*last))
				else:
					h += 1
					ends.append(base+(count*side+h)%(4*count))
		start = base
		prior = points
	rim = _mesh(edge,ends)
	var grid := edge.size()
	for z in ax:
		for x in ax:
			edge.append(Vector3(x,0,z))
	var row := k+1
	for j in k:
		for i in k:
			var o := grid + j*row + i
			ends.append_array(PackedInt32Array([o,o+1,o+row,o+1,o+row+1,o+row]))
	surf = _mesh(edge,ends)
