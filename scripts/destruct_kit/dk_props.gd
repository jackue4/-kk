extends RefCounted
## DK 通用场景破坏 · 街上的小东西（路灯 / 树 / 牌子 / 车 …）的空间索引：一炸下去只看爆点附近那几格，不扫全城。
## （涩谷原来每一炸把 6400 多个道具从头扫一遍：网页上 1.4 毫秒一炸，比挖楼本身还贵；2026-12-11 PK-01 改成查格子，任何关卡都能用。）
## 用法：id = add(种类号, 种类里第几个, 位置, 半径)；query(爆点, 半径) → 附近还活着的 id；打掉了调 kill(id)；会走的（车）调 move(id, 新位置)。
##   kind[id] / index[id] / pos[id] 直接读。故意不写 class_name：用 preload 引用。

const CELL := 16.0

var kind := PackedInt32Array()
var index := PackedInt32Array()
var pos := PackedVector3Array()
var alive := PackedByteArray()
var _cell := PackedInt64Array()
var _cells := {}               # 格号 → PackedInt32Array(id)
var _rmax := 0.0


static func _key(x: float, z: float) -> int:
	return ((int(floor(x / CELL)) + 0x100000) << 24) | (int(floor(z / CELL)) + 0x400000)


func add(k: int, i: int, p: Vector3, r := 0.0) -> int:
	var id := kind.size()
	kind.append(k)
	index.append(i)
	pos.append(p)
	alive.append(1)
	var c := _key(p.x, p.z)
	_cell.append(c)
	_put(c, id)
	_rmax = maxf(_rmax, r)
	return id


func _put(c: int, id: int) -> void:
	var a: PackedInt32Array = _cells.get(c, PackedInt32Array())
	a.append(id)
	_cells[c] = a


func kill(id: int) -> void:
	alive[id] = 0


func move(id: int, p: Vector3) -> void:
	pos[id] = p
	var c := _key(p.x, p.z)
	var o := _cell[id]
	if c == o:
		return
	var a: PackedInt32Array = _cells[o]
	var at := a.find(id)
	if at >= 0:
		a.remove_at(at)
		_cells[o] = a
	_cell[id] = c
	_put(c, id)


## 离爆点水平 r + 最大半径以内的格子里、还活着的 id（粗筛：准不准由调用的人再判一次）
func query(c: Vector3, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var rr := r + _rmax
	var x0 := int(floor((c.x - rr) / CELL))
	var x1 := int(floor((c.x + rr) / CELL))
	var z0 := int(floor((c.z - rr) / CELL))
	var z1 := int(floor((c.z + rr) / CELL))
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var a: Variant = _cells.get(((x + 0x100000) << 24) | (z + 0x400000))
			if a == null:
				continue
			for id: int in (a as PackedInt32Array):
				if alive[id] == 1:
					out.append(id)
	return out
