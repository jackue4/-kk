extends Node
## 烛阴镜像眼里的关卡。只借出地表、实体和塔身尺寸，拆楼、推楼入口不在这层，演出脚本查不到就不会碰破坏。

## 招式瞄准的对象。有快照采样时就摆在采样点，单机招式从这里取脚下、胸口和速度。
class Mark extends Node3D:
	var velocity := Vector3.ZERO


var real: Node
var tower_pos := Vector3.ZERO
var data: Variant = null
var sun: Variant = null
var tb_cut_y := INF:
	set(v):
		tb_cut_y = v
		if is_instance_valid(real):
			real.set("tb_cut_y", v)
var tb_solids := []:
	set(v):
		tb_solids = v
		if is_instance_valid(real):
			real.set("tb_solids", v)


func bind(lv: Node) -> Node:
	name = "RoomScene"
	real = lv
	tower_pos = lv.get("tower_pos")
	data = lv.get("data")
	sun = lv.get("sun")
	return self


func ground(x: float, z: float) -> float:
	return float(real.call("ground", x, z)) if is_instance_valid(real) else 0.0


func solid_at(p: Vector3) -> bool:
	return is_instance_valid(real) and bool(real.call("solid_at", p))


func tower_half(y: float) -> float:
	return float(real.call("tower_half", y)) if is_instance_valid(real) and real.has_method("tower_half") else 24.0


static func v3(row: Variant) -> Vector3:
	return Vector3(float(row.x), float(row.y), float(row.z)) if row is Dictionary else Vector3.ZERO
