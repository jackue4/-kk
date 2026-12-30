extends RefCounted
## 停车位接触影共用行车 MultiMesh 前段。仅可见车位分格刷新时更新这段，
## 行驶车辆每帧从其后写入。仅存放变换，不持有节点或场景资源。
const CAP := 96
const R2 := 98.0*98.0
var _batches := {}
var _changed := false
var _count := 0


func stationary(key: String, contacts: Array[Transform3D]) -> void:
	if contacts.is_empty() and not _batches.has(key):
		return
	_batches[key] = contacts
	_changed = true


func roadside(key: String, origin: Vector2, rows: PackedFloat32Array, size: Vector3) -> void:
	var visible: Array[Transform3D] = []
	var scale := Vector3(size.x*1.46,1.,size.z*1.30)
	for j in range(0,rows.size(),20):
		# 被击飞的实例基向量已清零。变换来自 CPU 队列，避免读取渲染线程的缓存。
		var p := Vector3(rows[j+3],rows[j+7],rows[j+11])
		if rows[j+5] < .5 or origin.distance_squared_to(Vector2(p.x,p.z))>R2:
			continue
		var x := Vector3(rows[j],rows[j+4],rows[j+8])
		var y := Vector3(rows[j+1],rows[j+5],rows[j+9])
		var z := Vector3(rows[j+2],rows[j+6],rows[j+10])
		visible.append(Transform3D(Basis(x,y,z).scaled_local(scale),p+y*.031))
	stationary(key,visible)


func submit(batch: MultiMesh) -> int:
	if not _changed:
		return _count
	_changed = false
	_count = 0
	for key: String in _batches:
		for foot: Transform3D in _batches[key]:
			if _count >= CAP:
				return _count
			batch.set_instance_transform(_count,foot)
			_count+=1
	return _count
