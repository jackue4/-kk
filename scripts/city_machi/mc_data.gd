extends RefCounted
## 涩谷·樱丘街区（MC-01）· 数据：读 content/map_shibuya/data/machi.bin（MCH1，_tasks/city_machi/bake_machi.py 烘的）。
## 地形补丁、楼号清理、实心盒、网格、摆放都在这一个文件里，按块读、用完就放。规则（碰撞 / 高度）只看这里，画面分档不影响它。
## 样板间（_tasks/city_machi/lab.gd）也用它读小包。故意不写 class_name。

const PACK := "map_shibuya"
const FILE := "data/machi.bin"
const CELL := 8.0

var head := {}
var load_ms := 0.0
var x0 := 0.0                      # 实心盒索引的左上角
var z0 := 0.0
var cw := 0
var ch := 0

var own := PackedByteArray()       # 地界（1 米一格，1 = 街区自己的地）；建完画面留着，别处要问「这里归不归街区」
var rect := Rect2i()

var _f: FileAccess
var _base := 0
var _blocks := {}
var _s := PackedFloat32Array()     # 实心盒，每个 9 个数：x z ux uz 半长 半宽 头顶高 尾顶高 底（长边方向 = u，头 = −u 端）
var _cs := PackedInt32Array()
var _ci := PackedInt32Array()


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-machi=off")


func open(path: String) -> bool:
	var t0 := Time.get_ticks_usec()
	_f = FileAccess.open(path, FileAccess.READ)
	if _f == null or _f.get_buffer(4).get_string_from_ascii() != "MCH1":
		push_error("[city-machi] machi.bin 缺失或版本不对：" + path)
		return false
	var ln := _f.get_32()
	var parsed: Variant = JSON.parse_string(_f.get_buffer(ln).get_string_from_utf8())
	if not parsed is Dictionary:
		push_error("[city-machi] machi.bin 的头读不出来")
		return false
	head = parsed
	_base = 8 + ln
	for b: Array in head["blocks"]:
		_blocks[str(b[0])] = b
	if _blocks.has("solids"):
		var g: Array = head["grid"]
		x0 = float(g[0])
		z0 = float(g[1])
		cw = int(g[2])
		ch = int(g[3])
		_s = block("solids").to_float32_array()
		_cs = block("cell_start").to_int32_array()
		_ci = block("cell_idx").to_int32_array()
		if _cs.size() != cw * ch + 1:
			push_error("[city-machi] 实心盒索引大小不对")
			return false
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


## (x, z) 是不是街区的地
func owns(x: float, z: float) -> bool:
	var i := int(floor(x)) - rect.position.x
	var j := int(floor(z)) - rect.position.y
	return i >= 0 and j >= 0 and i < rect.size.x and j < rect.size.y and own[j * rect.size.x + i] != 0


func has_block(nm: String) -> bool:
	return _blocks.has(nm)


func block(nm: String) -> PackedByteArray:
	var b: Array = _blocks.get(nm, [])
	if b.is_empty() or _f == null or int(b[3]) == 0:
		return PackedByteArray()
	_f.seek(_base + int(b[1]))
	return _f.get_buffer(int(b[2])).decompress(int(b[3]), FileAccess.COMPRESSION_GZIP)


func close() -> void:
	_f = null


## 同一份文件再开一个读口，给后台线程用（PF-185）：表共用、只读，文件指针各用各的
func twin() -> RefCounted:
	var d: RefCounted = (get_script() as GDScript).new()
	d.set("_f", FileAccess.open(_f.get_path(), FileAccess.READ) if _f != null else null)
	d.set("_base", _base)
	d.set("_blocks", _blocks)
	return d


## 一块网格的六张表：位置 法线 UV 层号 颜色 索引
func mesh_tables(nm: String) -> Array:
	var lay := block(nm + ".lay").to_float32_array()
	var l2 := PackedVector2Array()
	l2.resize(lay.size())
	for i in lay.size():
		l2[i] = Vector2(lay[i], 0.0)
	var cb := block(nm + ".col")
	var col := PackedColorArray()
	col.resize(lay.size())
	for i in lay.size():
		col[i] = Color8(cb[i * 4], cb[i * 4 + 1], cb[i * 4 + 2], cb[i * 4 + 3])
	return [block(nm + ".pos").to_vector3_array(), block(nm + ".nrm").to_vector3_array(), block(nm + ".uv").to_vector2_array(), l2, col, block(nm + ".idx").to_int32_array()]


static func to_mesh(t: Array) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = t[0]
	a[Mesh.ARRAY_NORMAL] = t[1]
	a[Mesh.ARRAY_TEX_UV] = t[2]
	a[Mesh.ARRAY_TEX_UV2] = t[3]
	a[Mesh.ARRAY_COLOR] = t[4]      # 别用 CUSTOM0：网页档的 8 位自定义通道只读得出红色
	a[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ---------- 实心盒（查询口径同 co_data.gd） ----------

func _cell_of(x: float, z: float) -> int:
	var i := int(floor((x - x0) / CELL))
	var j := int(floor((z - z0) / CELL))
	if i < 0 or j < 0 or i >= cw or j >= ch:
		return -1
	return j * cw + i


## 底面低于 below 的实心段里最高那段的顶（没有 = -1e9）
func solid_h(x: float, z: float, below: float) -> float:
	var best := -1.0e9
	var c := _cell_of(x, z)
	if c < 0:
		return best
	for q in range(_cs[c], _cs[c + 1]):
		var o := _ci[q] * 9
		if _s[o + 8] >= below:
			continue
		var dx := x - _s[o]
		var dz := z - _s[o + 1]
		var u := dx * _s[o + 2] + dz * _s[o + 3]
		var hl := _s[o + 4]
		if absf(u) > hl or absf(dz * _s[o + 2] - dx * _s[o + 3]) > _s[o + 5]:
			continue
		best = maxf(best, lerpf(_s[o + 6], _s[o + 7], u / hl * 0.5 + 0.5))
	return best


## above 以上第一块实心的底（没有 = 1e9）
func solid_ceil(x: float, z: float, above: float) -> float:
	var best := 1.0e9
	var c := _cell_of(x, z)
	if c < 0:
		return best
	for q in range(_cs[c], _cs[c + 1]):
		var o := _ci[q] * 9
		if _s[o + 8] < above or _s[o + 8] >= best:
			continue
		var dx := x - _s[o]
		var dz := z - _s[o + 1]
		if absf(dx * _s[o + 2] + dz * _s[o + 3]) <= _s[o + 4] and absf(dz * _s[o + 2] - dx * _s[o + 3]) <= _s[o + 5]:
			best = _s[o + 8]
	return best


func solid_box_at(p: Vector3) -> bool:
	var c := _cell_of(p.x, p.z)
	if c < 0:
		return false
	for q in range(_cs[c], _cs[c + 1]):
		var o := _ci[q] * 9
		if p.y < _s[o + 8]:
			continue
		var dx := p.x - _s[o]
		var dz := p.z - _s[o + 1]
		var u := dx * _s[o + 2] + dz * _s[o + 3]
		var hl := _s[o + 4]
		if absf(u) <= hl and absf(dz * _s[o + 2] - dx * _s[o + 3]) <= _s[o + 5] and p.y <= lerpf(_s[o + 6], _s[o + 7], u / hl * 0.5 + 0.5):
			return true
	return false


func solid_any(x: float, z: float) -> bool:
	var c := _cell_of(x, z)
	return c >= 0 and _cs[c + 1] > _cs[c]
