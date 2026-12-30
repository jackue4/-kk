extends RefCounted
## 街车与海岸环线共用。只在初始化时分配，原有自定义属性的 zw 两路仍是车漆。
## x 的步长 1/32 与看穿共存，在 0～42 的半精度缓冲里也能完整保留。
var inv_circumference := 0.
var id := 0.
var turn := 0.
var brake := 0.
var previous := Vector3.ZERO
var speed := -1.


func setup(metres_per_turn: float, number: int) -> void:
	inv_circumference = 1./metres_per_turn if metres_per_turn > .1 else 0.
	id = float(posmod(number,61)+1)/32.


func sample(position: Vector3, velocity: float, dt: float, flying: bool) -> Vector2:
	if inv_circumference <= 0.:
		return Vector2.ZERO
	# 路口切车道、坡道和横移都用最终落点。急停回滚、静止、重生和掀飞不空转。
	var span := previous.distance_to(position)
	if speed >= 0. and not flying and span < 9.:
		if span>.00025:
			turn = fposmod(turn+span*inv_circumference,1.)
		if velocity < speed-.035 or velocity < .25:
			brake=.186
		else:
			brake=maxf(0.,brake-dt)
	else:
		brake=0.
	speed=velocity if not flying else -1.
	previous=position
	return Vector2(id,(-1. if brake>0. else 1.)*(1.+turn))
