extends Node
## 调试面板的「性能」页（PF-58）：独立的「收集性能数据」开关、状态读数和全屏性能分析入口。
## 采样器在第一次打开开关时才建；收起面板后照常采集正常游玩；全屏页按需创建、返回即释放。

const Sampler := preload("res://_tasks/bigmap/map_perf_sampler.gd")
const View := preload("res://_tasks/bigmap/map_perf_view.gd")

## 全屏页关闭后要回到的界面（调试面板的 _set_open）
var reopen: Callable

var _level: Node
var _font: Font
var _sampler: Sampler
var _switch: CheckButton
var _status: Label
var _layer: CanvasLayer
var _view: View
var _timer: Timer
var _badge: Label
var _safe: Rect2
var _ui_scale := 1.0
var _layout_theme: Theme
var _touch_layout := false


func setup(page: VBoxContainer, level: Node, font: Font) -> void:
	_level = level
	_font = font
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "按墙钟记录每帧间隔，默认关闭。打开后收起面板也会继续采集；关掉即停止采样和图表刷新，保留上一段记录。正式帧时判定请关掉本开关，用独立探针。"
	page.add_child(note)
	_switch = CheckButton.new()
	_switch.name = "CollectPerf"
	_switch.text = "收集性能数据"
	_switch.toggled.connect(_set_collect)
	page.add_child(_switch)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_status)
	var open := Button.new()
	open.name = "OpenPerfView"
	open.text = "全屏性能分析"
	open.pressed.connect(open_view)
	page.add_child(open)
	# 状态行只在面板可见时 2 Hz 刷新
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.timeout.connect(_refresh_status)
	add_child(_timer)
	page.visibility_changed.connect(func() -> void:
		if page.is_visible_in_tree():
			_refresh_status()
			_timer.start()
		else:
			_timer.stop())
	_refresh_status()


## 页内控件继承主面板主题，独立画布上的状态和曲线复用同一套安全区与字号。
func layout_display(safe: Rect2, factor: float, skin: Theme, touch: bool) -> void:
	_safe = safe
	_ui_scale = factor
	_layout_theme = skin
	_touch_layout = touch
	if _badge != null:
		_layout_badge()
	if _view != null:
		_view.layout_display(safe, factor, skin, touch)


func sampler() -> Sampler:
	return _sampler


func _ensure_sampler() -> Sampler:
	if _sampler == null:
		_sampler = Sampler.new()
		_sampler.name = "PerfSampler"
		_sampler.setup(_level)
		add_child(_sampler)
	return _sampler


func _set_collect(on: bool) -> void:
	if on:
		_ensure_sampler().set_enabled(true)
	elif _sampler != null:
		_sampler.set_enabled(false)
	_refresh_status()


## 采集中时在屏幕顶部挂一行小字提醒（面板收起后也看得到），停了就藏；只在开关变化时改，不逐帧刷新
func _sync_badge() -> void:
	var on := _sampler != null and _sampler.enabled
	if on and _badge == null:
		var layer := CanvasLayer.new()
		layer.layer = 39
		add_child(layer)
		_badge = Label.new()
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
		_badge.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06))
		_badge.add_theme_constant_override("outline_size", 4)
		if _font != null:
			_badge.add_theme_font_override("font", _font)
		layer.add_child(_badge)
		_layout_badge()
	if _badge != null:
		_badge.visible = on


func _layout_badge() -> void:
	# 触屏只保留状态短句，顶栏不盖住状态条和刘海。
	_badge.text = "● 正在收集性能数据" if _touch_layout else "● 正在收集性能数据（F10 → 性能 → 全屏性能分析）"
	_badge.theme = _layout_theme
	_badge.add_theme_font_size_override("font_size", roundi(15.0 * _ui_scale))
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.position = _safe.position + Vector2(0.0, 8.0 * _ui_scale)
	_badge.size = Vector2(_safe.size.x, 0.0)


func _refresh_status() -> void:
	_sync_badge()
	if _status == null:
		return
	if _sampler == null:
		_status.text = "状态：未采集（还没有记录）"
		return
	_switch.set_pressed_no_signal(_sampler.enabled)
	var s := Sampler.stats_of(_sampler.snapshot()["ms"] as PackedFloat32Array) if not _sampler.enabled else {}
	if _sampler.enabled:
		_status.text = "状态：采集中 · 已记 %d 帧（上限 %d，满了覆盖最早的）" % [_sampler.sample_count(), Sampler.CAP]
	else:
		_status.text = "状态：已停止 · 上一段：" + Sampler.describe(s)


## 打开全屏分析页：只读已有记录，不会自动开始采样
func open_view() -> void:
	if _view != null:
		return
	_ensure_sampler()
	_layer = CanvasLayer.new()
	_layer.layer = 45
	add_child(_layer)
	_view = View.new()
	_view.setup(_sampler, _font)
	_view.closed.connect(close_view)
	_layer.add_child(_view)
	_view.layout_display(_safe, _ui_scale, _layout_theme, _touch_layout)


func close_view() -> void:
	if _layer != null:
		_layer.queue_free()
	_layer = null
	_view = null
	_refresh_status()
	if reopen.is_valid():
		reopen.call()


func view_open() -> bool:
	return _view != null
