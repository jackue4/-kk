extends Node3D
## 仅投影服务器锁定的技能范围。镇守实体由通用怪物视图维护，这里不启动本地首领、计时和掉落。

# 与通用怪物视图共用作者名称，不另建同名表。
const Data := preload("res://scripts/raid_data.gd")
const ACTIONS := {"rush": "冲锋", "chain": "锁链", "whip": "电鞭", "storm": "雷暴", "slam": "震地"}
const POUNCE := {"wind": "蓄势", "strike": "扑击", "recover": "收招"}
# 机卫每 1.8 秒对每人一发，寿命 2 秒。最多两轮同屏，按房间 40 席一次分配。
const CAP := 80
const STRIDE := 20
const BULLET := preload("res://shaders/boss_bullet.gdshader")
var _needles: MultiMesh
var _buffer := PackedFloat32Array()
var _origin := PackedVector3Array()
var _flight := PackedVector3Array()
var _age := PackedFloat32Array()
var _elapsed := 0.0
var _count := 0
var _incarnation := -1
var _start := -1
var _markers: Array[MeshInstance3D] = []
var _disc := CylinderMesh.new()
var _lane := BoxMesh.new()


func _ready() -> void:
	set_process(false)
	# 九处落雷共用一套低边数网格和材质，重复状态包不重新建节点。
	_disc.radial_segments = 24
	_disc.top_radius = 1.0
	_disc.bottom_radius = 1.0
	_disc.height = 0.045
	_lane.size = Vector3(1.0, 0.045, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.16, 0.04, 0.46)
	_disc.material = mat
	_lane.material = mat


# 复用原针弹着色器和颜色约定，只给实际有针弹的近席分配一次批次，不给每颗针挂节点。
func _prepare() -> void:
	var material := ShaderMaterial.new()
	material.shader = BULLET
	material.set_shader_parameter("stretch", 3.2)
	material.set_shader_parameter("core", 0.3)
	material.set_shader_parameter("max_ang", 0.05)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_needles = MultiMesh.new()
	_needles.transform_format = MultiMesh.TRANSFORM_3D
	_needles.use_colors = true
	_needles.use_custom_data = true
	_needles.mesh = quad
	_needles.instance_count = CAP
	_needles.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = _needles
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.top_level = true
	add_child(batch)
	batch.global_transform = Transform3D.IDENTITY
	_buffer.resize(CAP * STRIDE)
	_origin.resize(CAP)
	_flight.resize(CAP)
	_age.resize(CAP)
	var col := MeshLib.vcol(Color(1.0, 0.5, 0.85))
	for i in CAP:
		var k := STRIDE * i
		_buffer[k] = 1.0
		_buffer[k + 5] = 1.0
		_buffer[k + 10] = 1.0
		_buffer[k + 12] = col.r
		_buffer[k + 13] = col.g
		_buffer[k + 14] = col.b


func _stop() -> void:
	_count = 0
	if _needles != null:
		_needles.visible_instance_count = 0
	set_process(false)


func _shots(rows: Array, tick: int) -> void:
	# 状态携带的只是在飞弹，直接替换本批；命中、换代和重连都不能从旧方向补发。
	_count = 0
	_elapsed = 0.0
	for volley: Array in rows:
		if volley.size() < 7 or volley.size() > 124 or (volley.size() - 4) % 3 != 0:
			continue
		var age := (tick - int(volley[0])) * 0.05
		if age < 0.0 or age >= 2.0:
			continue
		var origin := Vector3(volley[1], volley[2], volley[3]) * 0.01
		for j in range(4, volley.size(), 3):
			if _count >= CAP:
				break
			var d := Vector3(volley[j], volley[j + 1], volley[j + 2]) * 0.001
			if absf(d.length_squared() - 1.0) > 0.004:
				continue
			if _needles == null:
				_prepare()
			_origin[_count] = origin
			_flight[_count] = d.normalized()
			_age[_count] = age
			_count += 1
	if not _count:
		_stop()
		return
	set_process(true)
	_process(0.0)


func _process(dt: float) -> void:
	# 仅在两次状态之间按原速平移。断流三次状态间隔就隐藏，恢复后只认服务端当前步。
	_elapsed += dt
	if _elapsed >= 0.6 or _count == 0:
		_stop()
		return
	var n := 0
	for i in _count:
		var age := _age[i] + _elapsed
		if age >= 2.0:
			continue
		var d := _flight[i]
		var p := _origin[i] + d * (age * 30.0)
		var k := n * STRIDE
		n += 1
		var rise := minf(age / 0.12, 1.0)
		_buffer[k + 3] = p.x
		_buffer[k + 7] = p.y
		_buffer[k + 11] = p.z
		_buffer[k + 15] = rise * clampf((2.0 - age) / 0.25, 0.0, 1.0)
		_buffer[k + 16] = d.x
		_buffer[k + 17] = d.y
		_buffer[k + 18] = d.z
		_buffer[k + 19] = 0.55 * (0.55 + 0.45 * rise)
	if not n:
		_stop()
		return
	_needles.buffer = _buffer
	_needles.visible_instance_count = n


func clear() -> void:
	_stop()
	_clear_warning()


func _clear_warning() -> void:
	_incarnation = -1
	_start = -1
	for marker in _markers:
		marker.hide()


func update_state(row: Dictionary, tick: int) -> String:
	# 战斗区外、倒地和换代均从空状态恢复，不能把旧一轮残留的预警放到新生首领身上。
	if int(row.get("scene", -1)) != 2 or row.get("kind") not in ["tk_warden", "tk_bull"] or int(row.get("hp", 0)) <= 0:
		clear()
		return ""
	var caption := "   %s Lv.%d  %d%%" % [Data.mob_def(Data.ex_def(str(row.kind))).name, int(row.level),
			ceili(100.0 * float(row.hp) / maxf(1.0, float(row.maxHp)))]
	# 扑击的位置由实体帧驱动；针弹可与电鞭并存，撤销任一预警不能误删另一种表现。
	if row.kind == "tk_bull" and POUNCE.has(row.get("pounce")):
		caption += "  " + str(POUNCE[row.pounce])
	if row.kind == "tk_warden" and row.get("shots") is Array:
		_shots(row.shots, tick)
	elif _count:
		_stop()
	var cue: Dictionary = row.get("warning", {})
	if not ACTIONS.has(cue.get("name")) or int(cue.start) > tick or int(cue.until) <= tick:
		_clear_warning()
		return caption
	caption += "  " + str(ACTIONS[cue.name])
	if _incarnation == int(row.incarnation) and _start == int(cue.start):
		return caption
	_clear_warning()
	_incarnation = int(row.incarnation)
	_start = int(cue.start)
	var n := 0
	for shape: Array in cue.shapes:
		if n >= 9 or shape.size() not in [4, 6]:
			break
		if n == _markers.size():
			var new_marker := MeshInstance3D.new()
			new_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(new_marker)
			_markers.append(new_marker)
		var marker := _markers[n]
		n += 1
		var at := Vector3(shape[0], shape[1] + 0.08, shape[2])
		if shape.size() == 4:
			marker.mesh = _disc
			marker.rotation.y = 0
			marker.scale = Vector3(shape[3], 1.0, shape[3])
			marker.global_position = at
		else:
			var delta := Vector3(shape[3] - shape[0], 0.0, shape[4] - shape[2])
			marker.mesh = _lane
			marker.rotation.y = atan2(delta.x, delta.z)
			marker.scale = Vector3(shape[5], 1.0, maxf(0.01, delta.length()))
			marker.global_position = at + delta * 0.5
		marker.show()
	return caption
