@tool
extends RefCounted
## Unit patches. UV runs down/across each strip, UV2 identifies the strip.
## Uploaded once and shared. All deformation happens in the local vertex shader.
static var _cache: Dictionary = {}

static func build(count: int, along: int, across: int = 1) -> ArrayMesh:
	var key := Vector3i(count, along, across)
	if _cache.has(key):
		return _cache[key]
	var points := PackedVector3Array()
	var tex := PackedVector2Array()
	var meta := PackedVector2Array()
	var indices := PackedInt32Array()
	var stride := across + 1
	for i in count:
		var tag := Vector2(float(i), fposmod(0.3967 + 0.61803398875 * i, 1.0))
		for u in along + 1:
			for v in across + 1:
				var uv := Vector2(float(u) / along, float(v) / across)
				var p := points.size()
				points.append(Vector3(uv.x, uv.y, 0.0))
				tex.append(uv)
				meta.append(tag)
				if u < along and v < across:
					indices.append(p)
					indices.append(p + stride)
					indices.append(p + 1)
					indices.append(p + 1)
					indices.append(p + stride)
					indices.append(p + stride + 1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = tex
	arrays[Mesh.ARRAY_TEX_UV2] = meta
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = mesh
	return mesh
