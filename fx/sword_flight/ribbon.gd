extends RefCounted
## Parametric ribbons. A blade, a wake and an impact fan each take a single draw.
const PARTS := [4,5,6,5,6,4,6,5]
static var _meshes: Dictionary={}

static func get_sheet(style:int,pass_id:int,lite:bool=false) -> ArrayMesh:
	var slot:=style+pass_id*10+(30 if lite else 0)
	if _meshes.has(slot): return _meshes[slot]
	var pos:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var surface:=PackedVector2Array()
	var tri:=PackedInt32Array()
	var count:int=PARTS[style] if pass_id==0 else (3 if pass_id==1 else 4)
	if lite: count=mini(count,(5 if style==7 else (4 if style==2 else 3)) if pass_id==0 else 2)
	for layer in count:
		var columns:int=144
		var rows:=5
		if pass_id==1:
			columns=32
			rows=32 if layer==0 else 14
		if pass_id==2:
			columns=84
			rows=4
		if lite:
			columns=columns/2
			rows=maxi(2,rows/2)
		for i in columns+1:
			for j in rows+1:
				var u:=float(i)/columns
				var v:=float(j)/rows
				var n:=pos.size()
				pos.append(Vector3(u,v,0.))
				uv.append(Vector2(u,v))
				surface.append(Vector2(layer,pass_id))
				if i==0 or j==0:continue
				var last:=n-rows-1
				tri.append_array(PackedInt32Array([last-1,n-1,n,last-1,n,last]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=surface
	arrays[Mesh.ARRAY_INDEX]=tri
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_meshes[slot]=mesh
	return mesh
