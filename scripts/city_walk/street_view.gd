extends Node
## 涩谷步行街景。相机正常计算跟拍，最后只覆盖眼位与视角。
## 隐藏 body_root 而非 visual，后者由载具、死亡等系统接管。

const EYE := 1.62
const STREET_FOV := 57.0
var active := false
var _rig: CameraRig
var _body: Player
var _hud: CanvasLayer
var _main: Node
var _show_body := false
var _show_hud := false
var _height := 0.0
var _last_pos := Vector3.ZERO
var _phase := 0.0
var _weight := 0.0
var _entry_pitch := 0.0
var _raised := false
var _last_tap := -1000
var _tap_pos := Vector2.ZERO


func _ready() -> void:
	var city := get_parent()
	_main = city.get_parent()
	_rig = city.get("cam") as CameraRig
	_body = city.get("player") as Player
	_hud = _main.get("hud") as CanvasLayer
	if is_instance_valid(_rig):
		process_priority = _rig.process_priority + 1
	set_process(false)


func _can_walk() -> bool:
	if not is_instance_valid(_body) or not is_instance_valid(_rig) or not _rig.is_processing():
		return false
	if _body.dead or _body.st != Player.St.GROUND or _body.dun_active or _body.mp_busy:
		return false
	if not _body.is_processing() or not _body.visual.is_visible_in_tree() or not _rig.cam.current:
		return false
	if _rig.cine_k > 0.001 or is_instance_valid(_rig.lock) or _body.melee_k > 0.05:
		return false
	var vehicle := _main.get("_veh") as Node
	return not (is_instance_valid(vehicle) and bool(vehicle.get("driving")))


func set_active(on: bool) -> void:
	if on == active or (on and not _can_walk()):
		return
	active = on
	set_process(on)
	if on:
		_entry_pitch = _rig.pitch
		_raised = _entry_pitch < -0.14
		if _raised:
			_rig.pitch = 0.035
		_last_pos = _body.global_position
		_height = _last_pos.y + EYE
		_phase = 0.0
		_weight = 0.0
		_show_body = _body.body_root.visible
		_body.body_root.hide()
		_show_hud = is_instance_valid(_hud) and _hud.visible
		if _show_hud:
			_hud.hide()
	else:
		if _raised and is_instance_valid(_rig) and absf(_rig.pitch - 0.035) < 0.01:
			_rig.pitch = _entry_pitch
		if _show_body and is_instance_valid(_body) and is_instance_valid(_body.body_root):
			_body.body_root.show()
		if _show_hud and is_instance_valid(_hud):
			_hud.show()


func _input(event: InputEvent) -> void:
	# 横屏顶部中间的空区，不挡摇杆、技能、地图和左右两侧按钮。
	if event is InputEventScreenTouch and event.pressed:
		var uv: Vector2 = event.position / get_viewport().get_visible_rect().size
		if uv.y > 0.155 or absf(uv.x - 0.5) > 0.13 or bool(_main.get("_switching")):
			_last_tap = -1000
			return
		if not active and (not is_instance_valid(_hud) or not _hud.visible):
			return
		# 部分触屏浏览器不报 double_tap，按两次按下的间距和时间判断。
		var now := Time.get_ticks_msec()
		if event.double_tap or (now - _last_tap < 340 and uv.distance_to(_tap_pos) < 0.04):
			_last_tap = -1000
			set_active(not active)
		else:
			_last_tap = now
			_tap_pos = uv


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_P or event.physical_keycode == KEY_P:
			if get_viewport().gui_get_focus_owner() is LineEdit or bool(_main.get("_switching")):
				return
			set_active(not active)
			get_viewport().set_input_as_handled()
		elif active and event.keycode in [KEY_J, KEY_K, KEY_V, KEY_E, KEY_Z, KEY_Q, KEY_R, KEY_SPACE, KEY_ESCAPE, KEY_B]:
			set_active(false)
	if active and event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_DOWN]:
			set_active(false)


func _process(dt: float) -> void:
	if not _can_walk() or _body.melee != null and _body.melee.engaged():
		set_active(false)
		return
	var pos := _body.global_position
	var step := pos - _last_pos
	_last_pos = pos
	var travel := Vector2(step.x, step.z).length()
	if absf(step.y) > 0.45 or travel > 2.0:
		_height = pos.y + EYE
		_weight = 0.0
	else:
		_height = lerpf(_height, pos.y + EYE, 1.0 - exp(-19.0 * dt))
		_weight = move_toward(_weight, clampf(travel / maxf(0.001, dt * 3.0), 0.0, 1.0), dt * 6.0)
		_phase = fmod(_phase + minf(travel * 3.5, dt * 8.5), TAU)
	pos.y = _height + sin(_phase * 2.0) * 0.012 * _weight
	_rig.global_transform = Transform3D(_rig.view_basis(), pos)
	_rig.cam.rotation = Vector3.ZERO
	_rig.cam.fov = STREET_FOV
	_rig.blur_strength = 0.0


func _exit_tree() -> void:
	set_active(false)
