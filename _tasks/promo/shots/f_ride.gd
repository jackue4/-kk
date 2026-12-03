extends "res://_tasks/promo/shots/f_lib.gd"
## 传承线 · 驭龙镜头的公共部分（在 f_lib 之上）：按镜头朝向驾龙、把龙瞬移到某处、按住 / 松开动作键。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT
var ride_yaw := INF          # 每帧把跟随机位的朝向钉在这（驭龙按镜头朝向转弯）；INF = 不管
var ride_pitch := -0.44      # dragon_rider.P0 = 平飞；往上抬 = 爬升，往下压 = 俯冲


func _process(delta: float) -> bool:
	if ride_yaw != INF and P != null and is_instance_valid(P) and rider() != null:
		P.cam.yaw = ride_yaw
		P.cam.pitch = ride_pitch
	return super._process(delta)


func head() -> Vector3:
	return P.center()


func hv() -> Vector3:
	var r := rider()
	return dir_of(float(r.get("h_yaw"))) if r != null else f


func riding() -> bool:
	return rider() != null and int(rider().get("ph")) == 2


## 驭龙中把龙头瞬移到 at、朝 dir
func ride_place(at: Vector3, dir: Vector3) -> void:
	var r := rider()
	P.global_position = at - Vector3.UP * 0.95
	P.velocity = Vector3.ZERO
	if r != null:
		r.set("h_yaw", yaw_of(dir))
		r.set("h_pitch", 0.0)
		r.set("spd", 0.0)
		r.call("warp_reset")
	ride_yaw = yaw_of(dir)
	ride_pitch = -0.44
	P.cam.snap(ride_yaw, ride_pitch, P.cam.zoom)


func keys(list: Array, on: bool) -> void:
	for a: String in list:
		if on:
			Input.action_press(a)
		else:
			Input.action_release(a)


## 在 dur 秒里把驾龙朝向转 dyaw 弧度（正 = 往左）
func ride_turn(dyaw: float, dur: float) -> void:
	var y0 := ride_yaw
	var n := maxi(int(dur * FPS), 1)
	for i in n:
		ride_yaw = y0 + dyaw * ease_io(float(i + 1) / float(n))
		await frames(1)


## 英雄觉醒 → 觉醒中开传承 → 等骑上神龙（都用游戏自己的镜头）。返回骑没骑上
func join_ride() -> bool:
	awaken()
	await wait(2.3)
	to_idle()
	eat()
	var ok := await wait_until(func() -> bool: return riding(), 7.0)
	if ok:
		ride_yaw = float(rider().get("h_yaw"))
	return ok
