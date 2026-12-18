extends Control
## 全屏性能分析页（PF-58）：盖住游戏视口，画帧时波动曲线、FPS 刻度、p50/p95/p99/最长帧和事件标记。
## - 只读采样器已有的记录，打开本页不会自动开始采样；「开始采样」是显式操作；
## - 可见且正在采样时按 REDRAW_S 限频重绘，采样已停时只在打开 / 切换视窗时画一次；隐藏或释放后不画；
## - 由 map_perf_page.gd 按需创建，返回时释放。

signal closed

const Sampler := preload("res://_tasks/bigmap/map_perf_sampler.gd")
const Tier := preload("res://_tasks/bigmap/map_tier.gd")
const Mem := preload("res://_tasks/bigmap/map_perf_mem.gd")
## 内存曲线可选的序列（采样器 MEM_SERIES 的下标）；「堆」在网页优先 wasm 堆，拿不到时用静态内存
const MEM_VIEWS := [["堆（wasm / 静态）", -1], ["显存", 2], ["节点数", 3], ["关闭", -2]]
const REDRAW_S := 0.25
const WINDOWS := [[0, "全部"], [1800, "最近 30 秒"], [600, "最近 10 秒"]]
const GRID_MS := [16.7, 33.3, 66.0, 100.0]
const MARK_COLORS := {"蓄力": Color(0.45, 0.8, 1.0), "出手": Color(0.6, 0.9, 1.0), "撞楼": Color(1.0, 0.75, 0.3),
		"引爆": Color(1.0, 0.35, 0.3), "坍塌": Color(0.95, 0.5, 0.95), "队列排空": Color(0.5, 1.0, 0.55)}

var sampler: Node
var _font: Font
var _window := 0
var _timer: Timer
var _head: Label
var _toggle: Button
var _span: Button
var _snap: Dictionary = {}
var _stats: Dictionary = {}
var _cols_hi := PackedVector2Array()
var _cols_lo := PackedVector2Array()
var _mem_view := 0
var _mem_btn: Button
var _mem_label: Label
var _mem_line := PackedVector2Array()
var _scroll: ScrollContainer
var _plot: Control
var _return_button: Button
var _ui_scale := 1.0
var _touch_layout := false


func setup(source: Node, font: Font) -> void:
	sampler = source
	_font = font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 工具栏可换行，图表放进同一滚动区，窄屏或横屏高度不足时仍能看完整曲线。
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	add_child(_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	var bar := HFlowContainer.new()
	content.add_child(bar)
	_toggle = _button(bar, "", _toggle_sampling)
	_button(bar, "清空记录", func() -> void:
		sampler.call("clear")
		_refresh())
	_span = _button(bar, "", _next_window)
	_mem_btn = _button(bar, "", func() -> void:
		_mem_view = (_mem_view + 1) % MEM_VIEWS.size()
		_refresh())
	_button(bar, "打标记", func() -> void:
		sampler.call("mark", "手动")
		_refresh())
	_head = Label.new()
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_head.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	content.add_child(_head)
	_mem_label = Label.new()
	_mem_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mem_label.add_theme_color_override("font_color", Color(0.8, 0.95, 0.75))
	content.add_child(_mem_label)
	_plot = Control.new()
	_plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plot.draw.connect(_draw_chart)
	_plot.resized.connect(_plot.queue_redraw)
	content.add_child(_plot)
	_timer = Timer.new()
	_timer.wait_time = REDRAW_S
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	visibility_changed.connect(_sync_timer)
	resized.connect(queue_redraw)
	# 返回键在滚动容器之外，滚到曲线底部仍能直接关闭全屏页。
	_return_button = _button(self, "返回", func() -> void: closed.emit())
	_return_button.name = "ClosePerfView"
	_refresh()
	_sync_timer()


## 用面板测到的安全区，旋转时重算位置和标签尺寸，不重新创建采样器或清空数据。
func layout_display(safe: Rect2, factor: float, skin: Theme, touch: bool) -> void:
	_ui_scale = factor
	_touch_layout = touch
	theme = skin
	var edge := 10.0 * factor
	var close_size := Vector2(80.0, 48.0) * factor
	_return_button.position = Vector2(safe.end.x - edge - close_size.x, safe.position.y + edge)
	_return_button.size = close_size
	var reserved := close_size.y + 6.0 * factor
	_scroll.position = safe.position + Vector2(edge, edge + reserved)
	_scroll.size = (safe.size - Vector2(2.0 * edge, 2.0 * edge + reserved)).max(Vector2.ONE)
	_scroll.scroll_deadzone = roundi(6.0 * factor)
	_plot.custom_minimum_size.y = (268.0 if touch else 240.0) * factor
	_update_tool_labels()
	_plot.queue_redraw()


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _toggle_sampling() -> void:
	sampler.call("set_enabled", not bool(sampler.get("enabled")))
	_refresh()
	_sync_timer()


func _next_window() -> void:
	_window = (_window + 1) % WINDOWS.size()
	_refresh()


func _sync_timer() -> void:
	# 图表关闭（隐藏）或采样已停时不挂定时器，静止画面不重复计算
	if is_visible_in_tree() and is_instance_valid(sampler) and bool(sampler.get("enabled")):
		if _timer.is_stopped():
			_timer.start()
	else:
		_timer.stop()


func _refresh() -> void:
	if not is_instance_valid(sampler) or not is_visible_in_tree():
		return
	_update_tool_labels()
	_snap = sampler.call("snapshot", int(WINDOWS[_window][0]))
	_stats = Sampler.stats_of(_snap["ms"] as PackedFloat32Array)
	_head.text = "%s · %s · %s" % [Tier.label(get_tree()), "采集中" if bool(sampler.get("enabled")) else "已停止（显示上一段记录）", Sampler.describe(_stats)]
	_mem_label.text = _mem_text()
	_plot.queue_redraw()


func _update_tool_labels() -> void:
	_toggle.text = "停止采样" if bool(sampler.get("enabled")) else "开始采样"
	_span.text = ("视窗：" if not _touch_layout else "") + str(WINDOWS[_window][1])
	# 窄屏用短名称留出更多图表空间，完整的读数名称仍在内存曲线里标注。
	var mem_name := str(["堆", "显存", "节点", "关闭"][_mem_view]) if _touch_layout else str(MEM_VIEWS[_mem_view][0])
	_mem_btn.text = ("内存：" if _touch_layout else "内存曲线：") + mem_name


## 内存一行：当前 / 峰值 / 相对本段起点的增量（采样器每 0.5 s 读一次）
func _mem_text() -> String:
	var last: Dictionary = sampler.get("mem_last")
	if last.is_empty():
		return "内存：开采集后每 0.5 s 读一次"
	var first: Dictionary = sampler.get("mem_first")
	var peak: Dictionary = sampler.get("mem_peak")
	var parts := PackedStringArray()
	var keys := [["wasm", "wasm 堆"], ["js", "JS 堆"], ["static", "静态内存"], ["vram", "显存" + ("（估）" if bool(last.get("est", false)) else "")]]
	for pair: Array in keys:
		var key: String = pair[0]
		var v := float(last.get(key, -1.0))
		if v < 0.0:
			if key == "wasm" and OS.has_feature("web"):
				parts.append("wasm 堆 —（页面没装钩子，看静态内存）")
			continue
		parts.append("%s %.1f MB（峰 %.1f，增 %+.1f）" % [pair[1], v, float(peak.get(key, v)), v - float(first.get(key, v))])
	parts.append("节点 %d（增 %+d）" % [int(last.get("nodes", 0)), int(last.get("nodes", 0)) - int(first.get("nodes", 0))])
	return "内存：" + " · ".join(parts)


func _chart_rect() -> Rect2:
	var side := 56.0 * _ui_scale
	var top := 18.0 * _ui_scale
	var bottom := 30.0 * _ui_scale
	var full := Rect2(Vector2(side, top), (_plot.size - Vector2(2.0 * side, top + bottom)).max(Vector2.ONE))
	if int(MEM_VIEWS[_mem_view][1]) == -2:
		return full
	# 下方给内存曲线留出空间，帧时和内存仍对齐同一横轴。
	return Rect2(full.position, Vector2(full.size.x, full.size.y * 0.68))


func _mem_rect() -> Rect2:
	var r := _chart_rect()
	var top := r.end.y + 12.0 * _ui_scale
	return Rect2(Vector2(r.position.x, top), Vector2(r.size.x, maxf(_plot.size.y - 30.0 * _ui_scale - top, 1.0)))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.06, 0.96))


func _draw_chart() -> void:
	var r := _chart_rect()
	_plot.draw_rect(r, Color(0.08, 0.1, 0.13, 1.0))
	var font := _font if _font != null else ThemeDB.fallback_font
	var axis_font := roundi(13.0 * _ui_scale)
	var ms: PackedFloat32Array = _snap.get("ms", PackedFloat32Array())
	var n := ms.size()
	var top_ms := 120.0
	if not _stats.is_empty() and int(_stats["n"]) > 0:
		top_ms = clampf(maxf(float(_stats["p99"]) * 1.3, 120.0), 120.0, 400.0)
	var to_y := func(v: float) -> float: return r.end.y - clampf(v / top_ms, 0.0, 1.0) * r.size.y
	# 刻度：左侧 ms，右侧对应 FPS
	for g: float in GRID_MS:
		var y: float = to_y.call(g)
		var c := Color(1.0, 0.35, 0.3, 0.6) if g >= 66.0 else Color(0.6, 0.7, 0.85, 0.35)
		_plot.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), c, 1.0)
		_plot.draw_string(font, Vector2(2.0 * _ui_scale, y + 5.0 * _ui_scale), "%.0f ms" % g,
				HORIZONTAL_ALIGNMENT_LEFT, r.position.x, axis_font, c.lightened(0.3))
		_plot.draw_string(font, Vector2(r.end.x + 4.0 * _ui_scale, y + 5.0 * _ui_scale), "%.0f fps" % (1000.0 / g),
				HORIZONTAL_ALIGNMENT_LEFT, _plot.size.x - r.end.x - 4.0 * _ui_scale, axis_font, c.lightened(0.3))
	if n == 0:
		_plot.draw_string(font, Vector2(r.position.x, r.get_center().y), "暂无样本 · 开始采样",
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, axis_font, Color(0.8, 0.85, 0.95))
		return
	# 每个像素列取该列样本的最大 / 最小，尖刺不会被降采样吃掉
	# 按屏幕逻辑显示列分桶，避免高 DPR 手机为了同样的图宽多发几倍顶点。
	var cols := maxi(1, roundi(r.size.x / _ui_scale))
	_cols_hi.resize(mini(cols, n))
	_cols_lo.resize(mini(cols, n))
	var used := mini(cols, n)
	for c in used:
		var a := c * n / used
		var b := maxi((c + 1) * n / used, a + 1)
		var hi := 0.0
		var lo := 1.0e9
		for i in range(a, b):
			var v := ms[i]
			hi = maxf(hi, v)
			lo = minf(lo, v)
		var x := r.position.x + (float(c) + 0.5) * r.size.x / float(used)
		_cols_hi[c] = Vector2(x, to_y.call(hi))
		_cols_lo[c] = Vector2(x, to_y.call(lo))
	if used >= 2:
		_plot.draw_polyline(_cols_lo, Color(0.35, 0.75, 1.0, 0.45), 1.0)
		_plot.draw_polyline(_cols_hi, Color(0.55, 0.9, 1.0, 0.95), 1.5)
	# 事件标记：竖线 + 名称，名称错开两行防重叠
	var first := int(_snap.get("first", 0))
	var row := 0
	for m: Array in _snap.get("marks", []):
		var idx := int(m[0]) - first
		var x := r.position.x + clampf(float(idx) / float(maxi(n, 1)), 0.0, 1.0) * r.size.x
		var kind := str(m[1])
		var c: Color = MARK_COLORS.get(kind.trim_suffix("·首次"), Color(0.9, 0.9, 0.9))
		_plot.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(c, 0.7), 1.0)
		# 右缘预留常见事件名的宽度，避免每次刷新都逐个测量字符串。
		var label_x := clampf(x + 3.0 * _ui_scale, r.position.x, maxf(r.position.x, r.end.x - 88.0 * _ui_scale))
		_plot.draw_string(font, Vector2(label_x, r.position.y + (14.0 + 16.0 * row) * _ui_scale),
				kind, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - label_x, axis_font, c)
		row = (row + 1) % 3
	# 统计线
	for key: String in ["p50", "p95", "p99"]:
		var y: float = to_y.call(float(_stats[key]))
		_plot.draw_dashed_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1.0, 0.9, 0.4, 0.5), 1.0, 6.0)
		_plot.draw_string(font, Vector2(r.end.x - 36.0 * _ui_scale, y - 3.0 * _ui_scale), key, HORIZONTAL_ALIGNMENT_LEFT, -1, axis_font, Color(1.0, 0.9, 0.4, 0.8))
	if int(MEM_VIEWS[_mem_view][1]) != -2:
		_draw_mem(font, first, n)
	else:
		var footer := "%d 帧 · 上限 %.0f ms" % [n, top_ms]
		_plot.draw_string(font, Vector2(r.position.x, r.end.y + 22.0 * _ui_scale), footer,
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x, axis_font, Color(0.7, 0.75, 0.85))


## 内存曲线：横轴和帧时同一套样本序号，事件竖线延伸下来对齐
func _draw_mem(font: Font, first: int, n: int) -> void:
	var r := _mem_rect()
	var axis_font := roundi(13.0 * _ui_scale)
	_plot.draw_rect(r, Color(0.07, 0.11, 0.09, 1.0))
	var at: PackedInt64Array = _snap.get("mem_at", PackedInt64Array())
	var mem: Array = _snap.get("mem", [])
	if at.is_empty() or mem.is_empty():
		_plot.draw_string(font, r.position + Vector2(6, 18) * _ui_scale, "内存：还没有样本", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0 * _ui_scale, axis_font, Color(0.7, 0.85, 0.7))
		return
	var which := int(MEM_VIEWS[_mem_view][1])
	var name := str(MEM_VIEWS[_mem_view][0])
	if which == -1:
		var wasm: PackedFloat32Array = mem[0]
		which = 0 if not wasm.is_empty() and wasm[wasm.size() - 1] >= 0.0 else 1
		name = "wasm 堆 MB" if which == 0 else "静态内存 MB"
	var vals: PackedFloat32Array = mem[which]
	var lo := INF
	var hi := -INF
	for v: float in vals:
		if v >= 0.0:
			lo = minf(lo, v)
			hi = maxf(hi, v)
	if hi < lo:
		_plot.draw_string(font, r.position + Vector2(6, 18) * _ui_scale, name + "：拿不到（—）", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0 * _ui_scale, axis_font, Color(0.7, 0.85, 0.7))
		return
	var span := maxf(hi - lo, 1.0)
	_mem_line.resize(0)
	for i in vals.size():
		if vals[i] < 0.0:
			continue
		var x := r.position.x + clampf(float(at[i] - first) / float(maxi(n, 1)), 0.0, 1.0) * r.size.x
		var y := r.end.y - (vals[i] - lo) / span * (r.size.y - 4.0) - 2.0
		_mem_line.append(Vector2(x, y))
	if _mem_line.size() >= 2:
		_plot.draw_polyline(_mem_line, Color(0.55, 1.0, 0.6, 0.95), 1.5)
	for m: Array in _snap.get("marks", []):
		var x := r.position.x + clampf(float(int(m[0]) - first) / float(maxi(n, 1)), 0.0, 1.0) * r.size.x
		var c: Color = MARK_COLORS.get(str(m[1]).trim_suffix("·首次"), Color(0.9, 0.9, 0.9))
		_plot.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(c, 0.5), 1.0)
	var unit := "" if which == 3 else " MB"
	_plot.draw_string(font, r.position + Vector2(6, 16) * _ui_scale, "%s：%.1f～%.1f%s" % [name, lo, hi, unit], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0 * _ui_scale, axis_font, Color(0.75, 0.95, 0.75))
