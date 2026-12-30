extends RefCounted
## PF-113c：核心地形已有规则的 65×65 顶点。只给远景提供索引，不复制顶点、不改物理高度场或近景面序。
## 用原法线筛掉折角，用原边界连接任意精度的相邻块。整张图切 4 米格会抹掉高差达两米的路坎。

const ROW := 65
const SIDE := 32
const STRIDE := SIDE + 2
const HEIGHT := 0.08
const NORMAL := 0.06
# 引擎按投影尺寸和可见包围盒选取，不把相机高度误当距离，也不在 GDScript 逐帧遍历地图。
const LOD_EDGE := 0.38

var tiles := 0
var triangles := 0
var total_us := 0
var max_us := 0


static func _bent(v: PackedVector3Array, n: PackedVector3Array, i: int, step: int) -> bool:
	# 和折半前的线性插值比较，保留突变点及其所属的整组八个原始面。
	if absf(v[i].y - (v[i - step].y + v[i + step].y) * 0.5) > HEIGHT:
		return true
	return (n[i] - (n[i - step] + n[i + step]) * 0.5).length_squared() > NORMAL * NORMAL


static func indices(v: PackedVector3Array, n: PackedVector3Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	if v.size() != ROW * ROW or n.size() != v.size():
		return out
	# 补一圈精细邻居，强制保留块边界全部中点。块内共边两侧只要有一侧精细，另一侧也必须接上中点。
	var fine := PackedByteArray()
	fine.resize(STRIDE * STRIDE)
	fine.fill(1)
	for z in SIDE:
		var cell := (z + 1) * STRIDE + 1
		var i := 2 * z * ROW
		for x in SIDE:
			# 原烘焙三角斜边从右上到左下，中心点必须沿同一方向比较。
			# 已判平缓的上格、左格必然通过同一共边中点的测试。精细格可能在别处提前返回，仍须复查。
			if not ((fine[cell - STRIDE] and _bent(v, n, i + 1, 1)) or (fine[cell - 1] and _bent(v, n, i + ROW, ROW))
					or _bent(v, n, i + ROW + 1, ROW - 1) or _bent(v, n, i + ROW + 2, ROW) or _bent(v, n, i + 2 * ROW + 1, 1)):
				fine[cell] = 0
			i += 2
			cell += 1

	# 每格最多八个面，按一块上限预留后顺序写入，避免逐个索引扩容。只返回实际写入的部分。
	out.resize(SIDE * SIDE * 24)
	var pos := 0
	for z in SIDE:
		var cell := (z + 1) * STRIDE + 1
		var a := 2 * z * ROW
		for x in SIDE:
			var b := a + 2
			var c := a + 2 * ROW
			var d := c + 2
			if fine[cell]:
				# 展开原来的两行两列，省掉每个精细格临时创建的四项数组，保留原面序。
				var j := a + ROW
				pos = _pair(out, pos, a, a + 1, j, j + 1)
				pos = _pair(out, pos, a + 1, b, j + 1, j + 2)
				pos = _pair(out, pos, j, j + 1, c, c + 1)
				pos = _pair(out, pos, j + 1, j + 2, c + 1, d)
			else:
				var top := fine[cell - STRIDE]
				var right := fine[cell + 1]
				var bottom := fine[cell + STRIDE]
				var left := fine[cell - 1]
				# 平缓格和扇形接缝共用这四个邻格标记，避免沿边再次查询。
				if top or right or bottom or left:
					var mid := a + ROW + 1
					pos = _edge(out, pos, mid, a, b, top)
					pos = _edge(out, pos, mid, b, d, right)
					pos = _edge(out, pos, mid, d, c, bottom)
					pos = _edge(out, pos, mid, c, a, left)
				else:
					pos = _pair(out, pos, a, b, c, d)
			a += 2
			cell += 1
	out.resize(pos)
	return out


static func _pair(out: PackedInt32Array, pos: int, a: int, b: int, c: int, d: int) -> int:
	out[pos] = a
	out[pos + 1] = b
	out[pos + 2] = c
	out[pos + 3] = b
	out[pos + 4] = d
	out[pos + 5] = c
	return pos + 6


static func _edge(out: PackedInt32Array, pos: int, mid: int, a: int, b: int, split: int) -> int:
	out[pos] = mid
	out[pos + 1] = a
	if split:
		var k := (a + b) >> 1
		out[pos + 2] = k
		out[pos + 3] = mid
		out[pos + 4] = k
		pos += 3
	out[pos + 2] = b
	return pos + 3


func build(arrays: Array) -> Dictionary:
	var start := Time.get_ticks_usec()
	var original: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if original.size() != SIDE * SIDE * 24:
		return {}
	var reduced := indices(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL])
	var us := Time.get_ticks_usec() - start
	total_us += us
	max_us = maxi(max_us, us)
	if reduced.is_empty() or reduced.size() >= original.size():
		return {}
	tiles += 1
	triangles += reduced.size() / 3
	return {LOD_EDGE: reduced}
