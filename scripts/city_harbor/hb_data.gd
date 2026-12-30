extends "res://scripts/city_machi/mc_data.gd"
## SCN-05。沿用 MCH1 实心盒和 8 m 索引。地图包读完就关闭，运行时只保留地形和碰撞。

var surface := Rect2()
var _step := 8.0
var _nx := 0
var _nz := 0
var _dem := PackedByteArray()


func attach(path: String) -> bool:
	if not open(path):
		return false
	var ext: Array = head.get("ext", [])
	if ext.size() != 5 or not has_block("dem"):
		return false
	surface = Rect2(float(ext[0]), float(ext[1]), float(ext[2]), float(ext[3]))
	_step = float(ext[4])
	if _step < 0.1:
		return false
	_nx = roundi(surface.size.x / _step) + 1
	_nz = roundi(surface.size.y / _step) + 1
	_dem = block("dem")
	return _nx >= 2 and _nz >= 2 and _dem.size() == 2 * _nx * _nz


func contains(x: float, z: float) -> bool:
	return z >= surface.position.y and z <= surface.end.y and x >= surface.position.x and x <= surface.end.x


## 与 _tasks/harbor/roads.py 的地形索引使用同一条对角线。
func ground(x: float, z: float) -> float:
	var sx := clampf((x - surface.position.x) / _step, 0.0, float(_nx - 1))
	var sz := clampf((z - surface.position.y) / _step, 0.0, float(_nz - 1))
	var i := mini(int(sx), _nx - 2)
	var j := mini(int(sz), _nz - 2)
	var u := sx - i
	var v := sz - j
	var k := (j * _nx + i) * 2
	var a := float(_dem.decode_u16(k))
	var b := float(_dem.decode_u16(k + 2))
	var c := float(_dem.decode_u16(k + 2 * _nx))
	var d := float(_dem.decode_u16(k + 2 * _nx + 2))
	return (a + (b - a) * u + (c - a) * v + (a + d - b - c) * maxf(u + v - 1.0, 0.0)) * 0.01


## 追加 CL 的邻接表，原节点编号保持不变。旧包若重烘过，全部长度对齐才追加。
func compatible(lookup: Dictionary) -> bool:
	var spec: Dictionary = head.get("life_size", {})
	for key: String in spec:
		var item: Array = lookup.get(key, [])
		if item.size() < 4 or int(item[3]) != int(spec[key]) or not has_block("extra." + key):
			push_warning("[harbor] 车道表版本不同，保留原城车流。重烘 _tasks/harbor/bake.py")
			return false
	return spec.size() == 7


func mesh_of(nm: String) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = block(nm + ".pos").to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = block(nm + ".nrm").to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = block(nm + ".uv").to_vector2_array()
	arrays[Mesh.ARRAY_TEX_UV2] = block(nm + ".mix").to_vector2_array()
	arrays[Mesh.ARRAY_INDEX] = block(nm + ".idx").to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
