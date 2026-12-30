extends CanvasLayer
## PF-64c：大厅门、飞行和普通淡出都已经有中央跃迁演出。左下角只补真实字节和准备里程碑，
## 不另做一张遮住场景的载入页。断线、恢复与退出仍由更高层的房间授权界面接管。
const VK := preload("res://scripts/vivid/vk.gd")
const Soft := preload("res://scripts/vivid/vk_soft.gd")
const Action := preload("res://scripts/vivid/vk_soft_button.gd")
const Packs := preload("res://scripts/content/content.gd")

signal cancel_requested
signal retry_requested
signal back_requested
signal refresh
signal download_percent(percent: int)
signal local_result(ok: bool)

var cancelled := false
var target := ""
var pack := ""
var failed := false
var ready_pack := false
var done_bytes := 0
var total_bytes := 0
var milestone := 0

var _name := ""
var _note := ""
var _stage: int = Packs.Stage.CHECK
var _content: Node
# 开始时记录已命中的票号，暖缓存和共享依赖的历史下载量不算入本次。
var _cached := {}
var _root := Control.new()
var _card := Control.new()
var _cancel: Button
var _retry: Button
var _back: Button
var _restore_capture := false
var _percent := -1


func _ready() -> void:
	layer = 106
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_to_group("touch_ui")
	add_child(_root)
	_root.add_child(_card)
	_card.draw.connect(_draw_card)
	_cancel = _button("取消加载", Vector2(262, 20), "white", cancel_requested)
	_back = _button("返回大厅", Vector2(56, 146), "white", back_requested)
	_retry = _button("重试", Vector2(236, 146), "pink", retry_requested)
	_root.resized.connect(_layout)
	_layout()


func _button(label: String, pos: Vector2, kind: String, action: Signal) -> Button:
	var button := Action.make(label, 146, 60, kind, 24)
	button.position = pos
	button.name = label
	button.add_to_group("touch_ui")
	button.hide()
	button.pressed.connect(func() -> void:
		if button.is_visible_in_tree() and not button.disabled:
			action.emit()
	)
	_card.add_child(button)
	return button


func _layout() -> void:
	# 以 900 高为基准整卡缩放，给传送门的图名和底部中央状态条留出中间的区域。
	var area := _root.size
	var k := minf(1.0, minf(area.x / 1540.0, area.y / 900.0))
	_card.size = Vector2(438, 234 if failed else 212)
	_card.scale = Vector2.ONE * k
	_card.position = (area - _card.size * k) * 0.5 if failed else Vector2(56.0 * k, area.y - 282.0 * k)


func start(id: String, title: String, package: String, content: Node) -> void:
	target = id
	pack = package
	_name = title
	_content = content
	if content != null:
		_cached = content.call("ready_tickets")
		content.connect("progress", _progress)
		# 补包时可能中途才挂界面，先读当前快照，不能等下一笔网络流量。
		_progress(pack, int(content.call("stage", pack)), 0, 0)
	_card.queue_redraw()


# 本机取消可能和下载完成落在同一帧，先标记取消，迟到的完成通知就不能再移交这张票。
func cancel_local() -> void:
	if not cancelled and not ready_pack and not failed:
		cancelled = true
		local_result.emit(false)


func _unwatch() -> void:
	if is_instance_valid(_content) and _content.is_connected("progress", _progress):
		_content.disconnect("progress", _progress)
	_content = null


func _progress(changed: String, stage: int, done: int, total: int) -> void:
	# 下载器已排除命中的缓存，重试或并行校验时分母可能改变，不能按时间补百分比或把旧包进度带过来。
	if failed or ready_pack or stage in [Packs.Stage.NONE, Packs.Stage.FAILED]:
		return
	# 依赖可以先于地图包本身完成。必须用根票的状态推进准备，不能把最后一只怪的挂载当成全图就绪。
	var snapshot: Dictionary = _content.call("progress_tree", pack, changed, _cached)
	if snapshot.is_empty():
		return
	done = snapshot["done"]
	total = snapshot["total"]
	if changed != pack and stage == Packs.Stage.READY:
		stage = Packs.Stage.CHECK
	_stage = stage
	total_bytes = maxi(0, total)
	done_bytes = clampi(done, 0, total_bytes)
	if snapshot["ready"]:
		ready_pack = true
		prepare(1, "读取地图")
	elif total_bytes > 0 and stage == Packs.Stage.DOWNLOAD:
		var percent := floori(100.0 * done_bytes / total_bytes)
		if percent != _percent:
			_percent = percent
			download_percent.emit(percent)
	_card.queue_redraw()


func prepare(step: int, message: String) -> void:
	# 四个刻度只记录已完成的步骤（内容、候选、画面、预热），不把步骤数当剩余时间。
	if failed or step < milestone or (step == milestone and message == _note):
		return
	ready_pack = true
	milestone = clampi(step, 1, 4)
	_note = message
	_card.queue_redraw()


func allow_cancel(enabled: bool) -> void:
	_cancel.visible = enabled and not failed
	if _cancel.visible or failed:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_restore_capture = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _restore_capture:
		_restore_mouse()


func _restore_mouse() -> void:
	# 只恢复此卡自己临时放出的指针。若外层接手断线挡板，则不在挡板底下重抓鼠标。
	if _restore_capture and visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_restore_capture = false


func failure(reason: String) -> void:
	_unwatch()
	failed = true
	# 只翻译公开的失败分类。下载地址、服务器拒绝详情和身份信息均不放进游戏提示。
	if reason.begins_with("content:"):
		_note = "地图下载失败，请检查网络后重试"
	elif reason == "timeout":
		_note = "地图准备超时，请稍后重试"
	elif reason == "map_version" or reason.contains("MAP_VERSION"):
		_note = "地图版本不一致，请更新游戏"
	elif reason == "build":
		_note = "地图数据不完整，请重新加载"
	else:
		_note = "暂时无法进入地图，请稍后重试"
	allow_cancel(false)
	_back.show()
	_retry.show()
	_layout()
	_card.queue_redraw()


func finish() -> void:
	_unwatch()
	set_process(false)
	_restore_mouse()
	hide()
	queue_free()


func _exit_tree() -> void:
	_unwatch()
	_restore_mouse()


func _process(_dt: float) -> void:
	# 只在联机开此回调，跟随场景门提交边界而不延后原揭幕。
	refresh.emit()


func _draw_card() -> void:
	var bounds := Rect2(Vector2.ZERO, _card.size)
	Soft.panel(_card, bounds, 24.0)
	VK.text(_card, VK.title(), _name, 30, 48, 34, VK.INK)
	if failed:
		VK.text(_card, VK.title(), "加载失败", 406, 48, 25, VK.RED, 2)
		VK.text(_card, VK.body(), _note, 219, 100, 23, VK.SOFT, 1)
		return
	var desc := "检查缓存"
	# 文件大小已覆盖所有必需下载项。最后一个字节收到之后还需校验与挂载，不能当作内容已经就绪。
	if total_bytes > 0:
		desc = "%.2f / %.2f MB" % [done_bytes / 1000000.0, total_bytes / 1000000.0]
	elif ready_pack:
		desc = "无需下载"
	var fraction := float(done_bytes) / total_bytes if total_bytes > 0 else 0.0
	var pending := "等待资源"
	if _stage == Packs.Stage.VERIFY:
		pending = "校验内容"
	elif _stage == Packs.Stage.MOUNT:
		pending = "载入资源"
	_row(97, "下载", desc, 1.0 if ready_pack else fraction, VK.BLUE)
	_row(157, "准备", _note if ready_pack else pending, milestone / 4.0, VK.BLUE_D)


func _row(y: int, title: String, note: String, fraction: float, color: Color) -> void:
	VK.text(_card, VK.title(), title, 30, y, 23, VK.INK)
	VK.text(_card, VK.body(), note, 408, y, VK.fit_fs(VK.body(), note, 22, 301, 18), VK.SOFT, 2)
	var track := Rect2(30, y + 20, 378, 11)
	Soft.well(_card, track, 5.5, 0.0, VK.BLUE_L)
	if fraction > 0.0:
		track.size.x *= clampf(fraction, 0.0, 1.0)
		VK.fill(_card, Soft.rr(track, 5.5), color)
