extends Node
## 整屏页收手指和鼠标：并成一根指针，页面只管「按下、挪、松开、断了」这四下。备战、商店、都市计划、任务页共用，做成页面的子节点。
## 手指编号可以是任何整数：苹果手机的浏览器从一个随机的大数往上加，正负都有，从来不是 0。所以按没按着另记在 _on 里，不拿编号判断。
## 只跟第一根。引擎照着第一根手指还会补一份假鼠标（桌面上拿鼠标当手指时反过来补一份假手指），补的都不算，一次点按只报一遍。
## 松开有可能收不到：断线层盖上来、切到别的窗口、系统手势。所以有这几处 drop()，下一下总能点着，不会整页卡死。
## 故意不写 class_name。

const GROUP := &"drop_press"     # 谁要盖上来收走输入，先对这一组叫一声 drop()（net_v2/auth.gd）
const QUIET := 1500              # 跟着的那根这么多毫秒没动静，又按下来一根，就换成新的：多半是松开丢了，也可能只是搭在屏幕边上

var _press: Callable             # (屏幕坐标, 按下还是松开)
var _move: Callable              # (屏幕坐标)
var _cancel: Callable            # 没松开就断了：当没按过
var _on := false
var _mouse := false              # 跟着的是真鼠标
var _id := 0
var _ms := 0


func _init(press: Callable, move: Callable, cancel: Callable) -> void:
	_press = press
	_move = move
	_cancel = cancel


func _ready() -> void:
	add_to_group(GROUP)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		drop()


## 正按着的放掉，不算点
func drop() -> void:
	if _on:
		_on = false
		_cancel.call()


## 手指按着。手指没有「停在上面」，页面拿这个把鼠标悬停的样子跳过去
func touching() -> bool:
	return _on and not _mouse


## 是手指或鼠标的事就返回 true，页面要把它吃掉，别漏给底下的战斗和界面
func read(e: InputEvent) -> bool:
	var made := e.device == InputEvent.DEVICE_ID_EMULATION
	if e is InputEventScreenTouch:
		if not made:
			_touch(e as InputEventScreenTouch)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if touching() and d.index == _id:
			_ms = Time.get_ticks_msec()
			_move.call(d.position)
	elif e is InputEventMouseButton:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_button(e as InputEventMouseButton, made)
	elif e is InputEventMouseMotion:
		if not made:
			_slide(e as InputEventMouseMotion)
	else:
		return false
	return true


func _touch(t: InputEventScreenTouch) -> void:
	if t.pressed:
		if _on and (_mouse or t.index == _id or Time.get_ticks_msec() - _ms > QUIET):
			drop()
		if not _on:
			_begin(false, t.index, t.position)
	elif touching() and t.index == _id:
		_end(t.position, t.canceled)


func _button(b: InputEventMouseButton, made: bool) -> void:
	if made:
		# 假鼠标只跟着第一根手指，而且比那根手指的按下先到。又来一次按下，说明上一根早就抬了，只是松开没传到这儿
		if b.pressed:
			drop()
	elif b.pressed:
		drop()
		_begin(true, 0, b.position)
	elif _on and _mouse:
		_end(b.position, b.canceled)


func _slide(m: InputEventMouseMotion) -> void:
	if touching():
		return
	if _on and not m.button_mask & MOUSE_BUTTON_MASK_LEFT:
		drop()                   # 键早就松了，列表别再跟着鼠标跑
	_move.call(m.position)


func _begin(mouse: bool, id: int, p: Vector2) -> void:
	_on = true
	_mouse = mouse
	_id = id
	_ms = Time.get_ticks_msec()
	_press.call(p, true)


func _end(p: Vector2, broken: bool) -> void:
	if broken:
		drop()
	else:
		_on = false
		_press.call(p, false)
