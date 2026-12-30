extends RefCounted
## 只筛没有投影的远处 MultiMesh 实例。移动、轮速和同一时刻的航迹由原逻辑继续更新。
## 相机突然转向时多留一圈，允许本帧相机跟随在车流之后更新。
var planes: Array[Plane] = []
var _last := Transform3D.IDENTITY
var _priming := 4


func update(cam: Camera3D) -> void:
	if not cam:
		planes.clear()
		return
	var pose := cam.global_transform
	var turn := pose.basis.z.dot(_last.basis.z) < .996 or pose.origin.distance_squared_to(_last.origin) > 81.
	_last = pose
	if turn or _priming > 0:
		planes.clear()
		if _priming > 0:
			_priming -= 1
		return
	planes = cam.get_frustum()


func covers(at: Vector3, reach: float) -> bool:
	# 视锥平面法线朝外。包含边缘跨入屏幕的车身、横幅和尾迹。
	for p: Plane in planes:
		if p.distance_to(at) > reach:
			return false
	return true
