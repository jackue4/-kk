extends "res://scripts/nyc/ny_data.gd"
## 虚空的碰撞数据：一面平的水，半径 rad 之内。换场景时临时塞给纽约关卡的 data（不改关卡代码），走的时候换回原来那份。故意不写 class_name。

var y0 := 0.0
var c0 := Vector2.ZERO
var rad := 170.0


func copy_from(o: RefCounted) -> void:
	meta = o.get("meta")
	lo = o.get("lo")
	hi = o.get("hi")
	sea = -1.0e5


func terrain(_x: float, _z: float) -> float:
	return y0


func height(_x: float, _z: float) -> float:
	return y0


func in_core(_x: float, _z: float) -> bool:
	return true


func tier(_x: float, _z: float) -> int:
	return 0


func in_data(x: float, z: float, _edge: float) -> bool:
	return Vector2(x, z).distance_to(c0) < rad


func clamp_in(x: float, z: float, _edge: float) -> Vector2:
	var v := Vector2(x, z) - c0
	# 没出界就原样还回去：减了再加会差一个最低位，关卡见坐标变了就当撞边，把主角速度清零
	return Vector2(x, z) if v.length() <= rad else c0 + v.limit_length(rad)


func box_count() -> int:
	return 0


func solid_h(_x: float, _z: float, _below := 1.0e9) -> float:
	return -INF


func solid_ceil(_x: float, _z: float, _y: float) -> float:
	return INF


func solid_h_dk(_x: float, _z: float, _below: float, _cut: PackedFloat32Array) -> float:
	return -INF


func solid_ceil_dk(_x: float, _z: float, _y: float, _cut: PackedFloat32Array) -> float:
	return INF


func solid_at_dk(p: Vector3, _cut: PackedFloat32Array) -> bool:
	return p.y < y0


func solid_any(_x: float, _z: float, _r: float) -> bool:
	return false


func solid_at(p: Vector3) -> bool:
	return p.y < y0
