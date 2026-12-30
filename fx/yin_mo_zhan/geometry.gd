extends RefCounted
## Reusable topology only. Motion is evaluated in local space by the shaders.
static var grids: Dictionary = {}
static var stone: ArrayMesh

static func grid(columns: int, rows: int, layers := 1) -> ArrayMesh:
	var key := Vector3i(columns, rows, layers)
	if grids.has(key):
		return grids[key]
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var layer_ids := PackedVector2Array()
	var triangles := PackedInt32Array()
	var stride := columns + 1
	for layer in layers:
		for row in rows + 1:
			for column in columns + 1:
				var n := positions.size()
				var uv := Vector2(float(column) / columns, float(row) / rows)
				positions.append(Vector3(uv.x - 0.5, uv.y - 0.5, 0.0))
				uvs.append(uv)
				layer_ids.append(Vector2(layer, 0.0))
				if row < rows and column < columns:
					triangles.append_array(PackedInt32Array([n, n+stride, n+1, n+1, n+stride, n+stride+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = layer_ids
	arrays[Mesh.ARRAY_INDEX] = triangles
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	grids[key] = result
	return result

static func rock() -> ArrayMesh:
	if stone:
		return stone
	var corners := PackedVector3Array([
		Vector3(-0.37, 0.39,-0.54), Vector3(0.24, 0.6,-0.35), Vector3(0.57, 0.38, 0.04),
		Vector3(0.22, 0.3, 0.41), Vector3(-0.41, 0.36, 0.28), Vector3(-0.55,-0.31,-0.28),
		Vector3(0.19,-0.57,-0.53), Vector3(0.38,-0.24, 0.01), Vector3(0.22,-0.35, 0.55),
		Vector3(-0.3,-0.52, 0.38), Vector3(0.04, 0.55, 0.04), Vector3(-0.1,-0.5, 0.02)])
	var vertices := PackedVector3Array()
	for i in 5:
		var j := (i + 1) % 5
		for idx in [i,j,10, j,i,i+5, j,i+5,j+5, i+5,11,j+5]:
			vertices.append(corners[idx])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	stone = ArrayMesh.new()
	stone.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return stone

static func cloud(rng: RandomNumberGenerator, mesh: Mesh, amount: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = amount
	for i in amount:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return mm
