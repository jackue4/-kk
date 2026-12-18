extends CanvasLayer
## 学院大厅两个全屏界面（公告 / 排行榜）的壳（2026-12-11）：晴空漫画亮色底 + 左上返回 + 大标题；开着时游戏暂停，关掉恢复。
## 子类只管在 body（BODY 大小、居中、放不下整块缩）里摆东西：覆写 _fill()。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")
const VKBg := preload("res://scripts/vivid/vk_bg.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const Data := preload("res://scripts/academy/ac_data.gd")
const BODY := Vector2(1480.0, 690.0)

var hub: Node
var title := ""
var en := ""
var _root: Control
var body: Control
var _head: Control
var _was_paused := false
var _closing := false


func _ready() -> void:
	layer = 58
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = Theme.new()
	_root.theme.default_font = VK.body()
	add_child(_root)
	var bg := VKBg.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.set("code", "ACADEMY // " + en)
	_root.add_child(bg)
	_head = Control.new()
	_head.position = Vector2(60.0, 34.0)
	_head.size = Vector2(900.0, 100.0)
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.draw.connect(_draw_head)
	_root.add_child(_head)
	var back: Button = VKSoftButton.make("", 92.0, 76.0, "white", 28)
	back.set("icon_name", "back")
	back.name = "Back"
	back.position = Vector2(60.0, 44.0)
	back.add_to_group("touch_ui")
	back.pressed.connect(close)
	_root.add_child(back)
	body = Control.new()
	body.size = BODY
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(body)
	_fit()
	_root.resized.connect(_fit)
	_fill()
	VKFx.fade_in(_root, 0.0, 0.16)
	SfxLib.play("ui_page_open", -8.0)


func _fill() -> void:
	pass


func _fit() -> void:
	var s := _root.size
	if s.x < 10.0:
		s = get_viewport().get_visible_rect().size
	var k := minf(1.0, minf((s.x - 80.0) / BODY.x, (s.y - 190.0) / BODY.y))
	body.scale = Vector2(k, k)
	body.position = Vector2((s.x - BODY.x * k) * 0.5, 146.0 + maxf(0.0, (s.y - 190.0 - BODY.y * k) * 0.5))


func _draw_head() -> void:
	var w := VK.text(_head, VK.title(), title, 120.0, 46.0, 58, VK.INK)
	VK.text(_head, VK.title(), en, 120.0 + w + 20.0, 58.0, 24, VK.MUTE)
	VK.slashes(_head, Vector2(120.0 + w + 20.0, 20.0), 18.0, 3)


func close() -> void:
	if _closing:
		return
	_closing = true
	SfxLib.play("ui_page_close", -8.0)
	get_tree().paused = _was_paused
	var cam: Variant = hub.get("cam") if hub != null else null
	if is_instance_valid(cam) and bool(cam.get("capture_mouse")):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()


func _exit_tree() -> void:
	if not _closing:
		get_tree().paused = _was_paused


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") or (e.is_action_pressed("hub_use") and not e.is_echo()):
		get_viewport().set_input_as_handled()
		close()


func _drawer(parent: Control, r: Rect2, fn: Callable) -> Control:
	var c := Control.new()
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(fn.bind(c))
	parent.add_child(c)
	return c
