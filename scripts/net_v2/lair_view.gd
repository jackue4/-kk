extends Node3D
## 仅投影服务器锁定的技能范围。镇守实体由通用怪物视图维护，这里不启动本地首领、计时和掉落。

# 与通用怪物视图共用作者名称，不另建同名表。
const Data := preload("res://scripts/raid_data.gd")
const ACTIONS := {"rush": "冲锋", "chain": "锁链", "whip": "电鞭", "storm": "雷暴", "slam": "震地", "bomb": "轰击"}
const POUNCE := {"wind": "蓄势", "strike": "扑击", "recover": "收招"}
# 一轮给场内每人一发，机卫和冥冠双龙最多重叠两轮，其余精英更少，按满房人数一次分配。
const SEATS := preload("res://scripts/net_v2/sync.gd").PLAYERS
const CAP := SEATS * 2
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
	# 收弹时血条和预警可能仍在，等断流或出视野后再停掉全部刷新。
	set_process(_stale > 0.0)


# 房间只交付已经在场的实体。普通营地怪也带 city_ 前缀，不能仅按前缀认作镇守。
const CITY := ["city_gale", "city_tide", "field_crab", "field_tricera", "field_stego", "field_dilo", "field_trex", "field_yeti"]
const GUIDED := {"field_stego": 14.0, "field_dilo": 16.0}
var _speed := 30.0
var _life := 2.0
var _guided := false
var _hp: ProgressBar
var _hit: Label
var _hit_left := 0.0
var _stale := 0.0
var _warn_left := 0.0
var _birth := -1
var _target := -1
var _kind := ""


func _city_hp(row: Dictionary) -> void:
	if _hp == null:
		# 与搜撤提示分行，避免血量数字与地图按钮争点。视图整轮只持有一个血条和一个受击提示。
		var layer := CanvasLayer.new()
		add_child(layer)
		_hp = ProgressBar.new()
		layer.add_child(_hp)
		_hp.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_hp.offset_left = -136
		_hp.offset_right = 136
		_hp.offset_top = 68
		_hp.offset_bottom = 78
		_hp.show_percentage = false
		_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hit = Label.new()
		_hp.add_child(_hit)
		_hit.position = Vector2(280, -9)
		_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if Vfx.font != null:
			_hit.add_theme_font_override("font", Vfx.font)
		_hit.add_theme_font_size_override("font_size", 21)
		_hit.add_theme_color_override("font_color", Color(1, 0.62, 0.27))
		_hit.add_theme_constant_override("outline_size", 4)
		_hit.hide()
	# 只提示同一实体、同一血量上限下的实扣总量，不能归功给本人或从换代、扩容推伤害。
	if _hp.visible and _stale > 0.0 and _hp.max_value == float(row.maxHp) and _hp.value > float(row.hp):
		_hit.text = "−%d" % int(_hp.value - float(row.hp))
		_hit.show()
		_hit_left = 0.45
	_hp.max_value = float(row.maxHp)
	_hp.value = float(row.hp)
	_hp.show()
	_stale = 0.6
	set_process(true)


func _add_shot(origin: Vector3, d: Vector3, age: float) -> void:
	if _count >= CAP or not origin.is_finite() or not d.is_finite() or absf(d.length_squared() - 1.0) > 0.004:
		return
	if _needles == null:
		_prepare()
	_origin[_count] = origin
	_flight[_count] = d.normalized()
	_age[_count] = age
	_count += 1


# 转向弹每步改向，须从服务器量化的当步位置续画，不能把现方向乘总弹龄。只有直线针沿用起点外推。
func _shots(rows: Array, tick: int, kind: String) -> void:
	_count = 0
	_elapsed = 0.0
	_guided = GUIDED.has(kind)
	_speed = float(GUIDED.get(kind, 24.0 if kind == "field_trex" else 30.0))
	_life = 3.5 if _guided else (2.2 if kind == "field_trex" else 2.0)
	for volley in rows:
		if not volley is Array or volley.size() < 5 or volley.size() > 4 + SEATS * 3 or _count >= CAP:
			continue
		if not _numbers(volley, 4 if _guided else volley.size()):
			continue
		var age := (tick - int(volley[0])) * 0.05
		if age < 0.0 or age >= _life:
			continue
		var origin := Vector3(volley[1], volley[2], volley[3]) * 0.01
		if _guided:
			# 服务端每四十发拆一段，每弹六个小端有符号短数，前三个是相对起点厘米，后三个是方向千分位。
			if volley.size() != 5 or not volley[4] is String or volley[4].length() > 640 or volley[4].length() % 16 != 0:
				continue
			var raw := Marshalls.base64_to_raw(volley[4])
			if raw.size() % 12 != 0:
				continue
			for j in range(0, raw.size(), 12):
				var p := origin + Vector3(raw.decode_s16(j), raw.decode_s16(j + 2), raw.decode_s16(j + 4)) * 0.01
				var d := Vector3(raw.decode_s16(j + 6), raw.decode_s16(j + 8), raw.decode_s16(j + 10)) * 0.001
				_add_shot(p, d, age)
		elif volley.size() >= 7 and (volley.size() - 4) % 3 == 0:
			for j in range(4, volley.size(), 3):
				_add_shot(origin, Vector3(volley[j], volley[j + 1], volley[j + 2]) * 0.001, age)
	if not _count:
		_stop()
		return
	set_process(true)
	_process(0.0)


static func _numbers(values: Array, count: int) -> bool:
	for i in count:
		if not (values[i] is int or values[i] is float) or not is_finite(float(values[i])):
			return false
	return true


func _process(dt: float) -> void:
	# 仅在两次状态之间按原速平移。断流三次状态间隔就隐藏，恢复后只认服务端当前步。
	if _stale > 0.0:
		_stale -= dt
		if _stale <= 0.0:
			clear()
			return
		if _hit.visible:
			_hit_left -= dt
			if _hit_left <= 0.0:
				_hit.hide()
		if _start >= 0:
			_warn_left -= dt
			if _warn_left <= 0.0:
				_clear_warning()
	if _count == 0:
		return
	_elapsed += dt
	if _elapsed >= 0.6:
		_stop()
		return
	var n := 0
	for i in _count:
		var age := _age[i] + _elapsed
		if age >= _life:
			continue
		var d := _flight[i]
		var p := _origin[i] + d * ((_elapsed if _guided else age) * _speed)
		var k := n * STRIDE
		n += 1
		var rise := minf(age / 0.12, 1.0)
		_buffer[k + 3] = p.x
		_buffer[k + 7] = p.y
		_buffer[k + 11] = p.z
		_buffer[k + 15] = rise * clampf((_life - age) / 0.25, 0.0, 1.0)
		_buffer[k + 16] = d.x
		_buffer[k + 17] = d.y
		_buffer[k + 18] = d.z
		_buffer[k + 19] = (0.7 if _guided else 0.55) * (0.55 + 0.45 * rise)
	if not n:
		_stop()
		return
	_needles.buffer = _buffer
	_needles.visible_instance_count = n


func clear() -> void:
	# 退场、死亡与断流都要清掉旧实体，重入近区只从本次血量起算。
	_birth = -1
	_target = -1
	_kind = ""
	_stale = 0.0
	if _hp != null:
		_hp.hide()
		_hit.hide()
	_stop()
	_clear_warning()


func _clear_warning() -> void:
	_incarnation = -1
	_start = -1
	for marker in _markers:
		marker.hide()


func update_state(row: Dictionary, tick: int) -> String:
	# 恢复轮号和递增步号先由 RaidView 验证。两图同席交替到达时还要核对实体所属地图。
	var kind := str(row.get("kind", ""))
	var scene := int(row.get("scene", -1))
	var city := scene == 1 and kind in CITY
	if (not city and not (scene == 2 and kind in ["tk_warden", "tk_bull"])) or not _numbers(
			[row.get("id"), row.get("incarnation"), row.get("hp"), row.get("maxHp"), row.get("level")], 5) \
			or int(row.hp) <= 0 or float(row.maxHp) < float(row.hp):
		clear()
		return ""
	if _target != int(row.id) or _birth != int(row.incarnation) or _kind != kind:
		clear()
		_target = int(row.id)
		_birth = int(row.incarnation)
		_kind = kind
	if city:
		_city_hp(row)
	var caption := "   %s Lv.%d  %d%%" % [Data.mob_def(Data.ex_def(kind)).name, int(row.level),
			ceili(100.0 * float(row.hp) / maxf(1.0, float(row.maxHp)))]
	# 城外两首领与六种精英也共用近战扑击；弹道与地面预警分别收放，换代不能继承旧轮。
	if kind != "tk_warden" and POUNCE.has(row.get("pounce")):
		caption += "  " + str(POUNCE[row.pounce])
	if GUIDED.has(kind) and row.get("guided") is Array:
		_shots(row.guided, tick, kind)
	elif kind in ["tk_warden", "field_trex"] and row.get("shots") is Array:
		_shots(row.shots, tick, kind)
	elif _count:
		_stop()
	var cue: Dictionary = row.warning if row.get("warning") is Dictionary else {}
	if not ACTIONS.has(cue.get("name")) or not _numbers([cue.get("start"), cue.get("until")], 2) \
			or int(cue.start) > tick or int(cue.until) <= tick or not cue.get("shapes") is Array or cue.shapes.is_empty():
		_clear_warning()
		return caption
	_warn_left = (int(cue.until) - tick) * 0.05
	caption += "  " + str(ACTIONS[cue.name])
	if _incarnation == int(row.incarnation) and _start == int(cue.start):
		return caption
	_clear_warning()
	_incarnation = int(row.incarnation)
	_start = int(cue.start)
	var n := 0
	for shape in cue.shapes:
		if n >= 9 or not shape is Array or shape.size() not in [4, 6] or not _numbers(shape, shape.size()):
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
