extends Node3D
## 复用作者的骨架、动画和材质。导演、施法、拆桥、收益都留在房间，不在表现端再开一条战斗时钟。

var _eye: Variant
var _rid := 0
var _version := ""
var _last := -1
var _birth := -1
var _markers: Array[MeshInstance3D] = []
var _disc := CylinderMesh.new()
var _line := BoxMesh.new()
var _warn := StandardMaterial3D.new()
var _ray := StandardMaterial3D.new()
var _safe := StandardMaterial3D.new()
var _data: RefCounted
var _nails := {}


func setup(version: String, data: RefCounted) -> void:
	_version = version
	_data = data
	_disc.radial_segments = 24
	_disc.top_radius = 1.0
	_disc.bottom_radius = 1.0
	_disc.height = 0.09
	_line.size = Vector3.ONE
	for mat in [_warn, _ray, _safe]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warn.albedo_color = Color(0.95, 0.13, 0.43, 0.50)
	_ray.albedo_color = Color(0.63, 0.46, 1.0, 0.8)
	_safe.albedo_color = Color(0.10, 1.0, 0.62, 0.74)


func _apply_nails(rows: Array) -> void:
	# 只登记导演确认已经落稳的矮盒。战斗中的同帧恢复或重复状态不能反复登记成多层障碍。
	var keep := {}
	for row: Array in rows:
		var key := str(row[0])
		keep[key] = true
		if _nails.has(key):
			if _nails[key].row == row:
				continue
			_data.call("kill_box", _nails[key].id)
		var box := int(_data.call("add_box", Vector2(row[1], row[2]), Vector2(row[3], row[3]), 0.0, row[4], row[5]))
		_nails[key] = {"id": box, "row": row}
	for key: String in _nails.keys():
		if not keep.has(key):
			_data.call("kill_box", _nails[key].id)
			_nails.erase(key)


func _exit_tree() -> void:
	_apply_nails([])


func _hide() -> void:
	_apply_nails([])
	if is_instance_valid(_eye):
		_eye.hide()
	for marker in _markers:
		marker.hide()


func reset(rid: int) -> void:
	_rid = rid
	_last = -1
	_birth = -1
	_hide()


func _build() -> void:
	# 只在首个可见姿态到达时载入，完整图入场及活动远席不用初始化模型。
	_eye = (load("res://scripts/sf_boss/se_eye.gd") as GDScript).new()
	_eye.room_mirror = true
	_eye.mobile = true
	add_child(_eye)
	_eye.set_process(false)
	_eye.set_physics_process(false)
	# 本机索敌不能选中木偶，击中部位由当前房间样本判定。
	for part in _eye.parts.values():
		part.set_foe(false)


func receive(packet: Dictionary) -> void:
	var tick := int(packet.get("tick", -1))
	if _rid <= 0 or int(packet.get("recoveryId", 0)) != _rid or tick <= _last:
		return
	if not packet.get("eye") is Dictionary or float(packet.hp) <= 0 or packet.get("result") != null:
		_last = tick
		_hide()
		return
	var eye: Dictionary = packet.eye
	if int(eye.scene) != 4 or str(eye.mapVersion) != _version or int(eye.incarnation) < _birth:
		return
	_last = tick
	_birth = int(eye.incarnation)
	if not is_instance_valid(_eye):
		_build()
	_eye.room_pose(eye)
	_eye._pitch = float(eye.pitch)
	_eye._roll = float(eye.roll)
	_eye._pose_model()
	_eye._ly = float(eye.lookYaw)
	_eye._lp = float(eye.lookPitch)
	_eye._open = float(eye.eyelid)
	_eye._rage = float(eye.rage)
	_eye._t = tick * 0.05
	# 先重新采样动画，再覆盖离体与碎裂状态，避免断线期间晶体回位后残留上一帧的自定义骨骼。
	_eye._tick_anim(0.0)
	for shard: Array in eye.shards:
		var d: Dictionary = _eye.sh[shard[0]]
		d.broken = shard[1]
		d.free = shard.size() == 5
		if d.free:
			d.p = Vector3(shard[2], shard[3], shard[4])
			d.q = _eye._home_q()
	_eye._tick_shards(0.0)
	_eye._tick_eye(0.0, Vector3.FORWARD)
	_apply_nails(eye.nails)
	_draw_marks(eye.marks, tick)


func _draw_marks(rows: Array, tick: int) -> void:
	# 落点和射线由本轮活动给定。重进时只补仍在生效的标记，不回放历史招式。
	var n := 0
	for row: Array in rows:
		if int(row[8]) <= tick:
			continue
		if n == _markers.size():
			var next := MeshInstance3D.new()
			next.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(next)
			_markers.append(next)
		var marker := _markers[n]
		n += 1
		var at := Vector3(row[1], row[2], row[3])
		var delta := Vector3(row[4], row[5], row[6]) - at
		# 万目中的安全圈需要与伤害区分色；天眼给出的半径代表凝视范围，只画细瞄准线。
		var radius := 0.9 if row[0] == "glare" else float(row[7])
		marker.material_override = _safe if row[0] == "safe" else (_ray if row[0] == "ray" else _warn)
		if row[0] == "mark" or delta.length_squared() < 0.001:
			marker.mesh = _disc
			marker.global_transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), at + Vector3.UP * 0.1)
		else:
			marker.mesh = _line
			var rot := Basis(Quaternion(Vector3.FORWARD, delta.normalized()))
			var h := 0.14 if row[0] == "lane" else radius * 2
			marker.global_transform = Transform3D(rot * Basis.from_scale(Vector3(radius * 2, h, delta.length())), at + delta * 0.5)
		marker.show()
	for i in range(n, _markers.size()):
		_markers[i].hide()
