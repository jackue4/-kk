extends CanvasLayer
## 电脑上的切换盘（2026-12-28）：点一下 Tab = 下一把（和原来一样，改成松手时换），按住 Tab = 展开切换盘。
## 盘开着时放出鼠标：按住左键拖 / 滚轮挑，松开 Tab 用正中那一项，点哪颗直接用哪颗，右键或 Esc 不换了。
## 盘和可选项同手机（pick_wheel.gd / switch_opts.gd）。数字键 1 2 3、X、技能键都照旧。main.gd 在非触屏时挂上来。
## 只接真键盘的 Tab：自检和触屏发的 weapon_next 动作照走 player / main 原来那条。
## 故意不写 class_name：const PickPc := preload("res://scripts/vivid/pick_pc.gd")

const PickWheel := preload("res://scripts/vivid/pick_wheel.gd")
const SwOpts := preload("res://scripts/switch_opts.gd")

const HOLD := 0.22
const AT := Vector2(0.72, 0.42)      # 盘心在屏幕的哪儿：偏右，不挡主角
const DRAG := 8.0                    # 拖过这么多像素才算拖

var main: Node
var player: Player
var wheel: PickWheel
var _t := -1.0                       # Tab 按了多久（< 0 = 没按）
var _spent := false                  # 这一次按住已经选过 / 取消了：等松开 Tab，不再开也不换
var _moved := false                  # 开盘以后挑过没有
var _lmb := false
var _drag := false
var _o := Vector2.ZERO
var _mouse := Input.MOUSE_MODE_CAPTURED
var _others: Array = []


func _init() -> void:
	layer = 21
	wheel = PickWheel.new()
	add_child(wheel)


func _ready() -> void:
	set_process(false)      # 写在 _init 里没用：进场时引擎会重新打开


func _room() -> bool:
	return bool(main.call("room_sim"))


## 这会儿能不能开：没在菜单里、活着、没在变身（变身中兵器和传承都锁着）、没在开车
func _can() -> bool:
	if player == null or player.hero_id == "" or player.kit == null or player.dead or player.is_downed() or get_tree().paused:
		return false
	if is_instance_valid(main.get("_map_loading")):      # 载入页盖着
		return false
	var veh: Variant = main.get("_veh")
	if veh != null and is_instance_valid(veh) and bool(veh.get("driving")):
		return false
	if _room():
		var rc: Variant = main.get("_room_combat")
		return bool(main.call("_room_combat_allowed")) and str(rc.active_inherit) == ""
	return not (player.fruit != null and bool(player.fruit.get("active")))


func _opts() -> Array:
	var room := _room()
	var fruit := false
	if room:
		var rc: Variant = main.get("_room_combat")
		fruit = bool(rc.has_transform) and bool(main.call("_room_fruit_ready"))
	return SwOpts.build({"player": player, "room": room,
			"room_fruit": fruit, "meter": (main.get("hud") as Node).get("room_meter"), "others": _others})


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		var k := e as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		if code == KEY_TAB:
			_tab(k)
		elif wheel.live and k.pressed and code == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()
		return
	if wheel.live and e is InputEventMouse:
		_on_mouse(e as InputEventMouse)
		get_viewport().set_input_as_handled()


func _tab(k: InputEventKey) -> void:
	if k.pressed:
		if _t >= 0.0:
			get_viewport().set_input_as_handled()      # 连发
			return
		if k.echo or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not _can():
			return      # 菜单开着 / 变身中……照原来的走
		_t = 0.0
		_spent = false
		_moved = false
		set_process(true)
		get_viewport().set_input_as_handled()
		return
	if _t < 0.0:
		return
	_t = -1.0
	set_process(false)
	get_viewport().set_input_as_handled()
	if wheel.live:
		if _moved:
			var id := wheel.focus
			wheel.flick()
			_use(id)
		_close()
	elif not _spent and _can():
		var ids := player.weapons_open()
		if ids.size() > 1:
			SwOpts.run(player, str(ids[(ids.find(player.weapon) + 1) % ids.size()]), _room())


func _on_mouse(e: InputEventMouse) -> void:
	if e is InputEventMouseMotion:
		if not _lmb:
			return
		if not _drag and e.position.distance_to(_o) > DRAG:
			_drag = true
			_moved = true
			wheel.drag(e.position - _o)
		elif _drag:
			wheel.drag((e as InputEventMouseMotion).relative)
		return
	var b := e as InputEventMouseButton
	if b.button_index == MOUSE_BUTTON_LEFT:
		if b.pressed:
			_lmb = true
			_drag = false
			_o = b.position
		elif _lmb:
			_lmb = false
			if _drag:
				wheel.flick()
			else:
				var id := wheel.tap(b.position - wheel.position)
				if id != "":
					_use(id)
					_close()
	elif b.pressed and b.button_index == MOUSE_BUTTON_RIGHT:
		_close()
	elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_moved = true
		wheel.step(-1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func _use(id: String) -> void:
	wheel.refresh()
	if wheel.is_ok(id) and _can():
		SwOpts.run(player, id, _room())


func _process(dt: float) -> void:
	if wheel.live:
		if not _can():
			_close()
		return
	if _t < 0.0 or _spent:
		return
	_t += dt
	if _t >= HOLD and _can():
		_open()


func _open() -> void:
	_others = SwOpts.other_inherits(_room() or main.get("level") != null)
	var vs := get_viewport().get_visible_rect().size
	_mouse = Input.mouse_mode
	_lmb = false
	wheel.open(_opts, (vs * AT).round())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().warp_mouse(wheel.position)


func _close() -> void:
	if not wheel.live:
		return
	wheel.close()
	_lmb = false
	_spent = true
	if not get_tree().paused:
		Input.mouse_mode = _mouse


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_inside_tree():
		_close()
		_t = -1.0
		set_process(false)
