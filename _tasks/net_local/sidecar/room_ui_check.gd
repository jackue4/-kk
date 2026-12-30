extends SceneTree
## 正常就绪不能留下鼠标遮挡；临时提示的计时器也不能吞掉后续重试。

const Auth := preload("res://scripts/net_v2/auth.gd")


## 顶替整屏页：断线层盖上来时，按着的要先放掉
class Page:
	extends Node
	var dropped := 0

	func drop() -> void:
		dropped += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var panel := Auth.new()
	root.add_child(panel)
	var manual := OS.get_cmdline_user_args().has("--room-shortcuts")
	assert(not panel.visible)
	panel.update_status("正在授权并进入大厅…")
	assert(panel.visible and panel._status.visible)
	panel.room_ready(true)
	assert(panel.visible == manual)
	if manual:
		assert(panel._enter.visible and not panel._back.visible and not panel._status.visible)
		assert(panel._enter.text == ("进入东京铁塔" if Auth.desktop_tower() else "进入涩谷"))
	else:
		assert(panel._enter == null and panel._back == null)
	panel.update_status("正在准备场景…", false, true)
	assert(panel.visible and panel._cancel.visible and not panel._retry.visible)
	panel.room_ready(false)
	assert(panel.visible == manual)
	if manual:
		assert(not panel._enter.visible and panel._back.visible)
	# 两种回滚同时验证，模拟短提示尚未结束就收到断线消息。
	var other := Auth.new()
	root.add_child(other)
	other.transition_notice("已取消加载", true)
	panel.transition_notice("切图未完成", false)
	panel.update_status("房间已断开", true)
	await create_timer(2.8, true, false, true).timeout
	assert(other.visible == manual)
	if manual:
		assert(other._enter.visible and not other._status.visible)
	assert(panel.visible and panel._retry.visible and not panel._cancel.visible)
	panel.update_status("正在恢复原房间…")
	assert(panel.visible and not panel._retry.visible)
	panel.room_ready(false)
	assert(panel.visible == manual)
	await _check_recovery(panel, manual)
	print("PF42C UI PASS manual=", manual)
	quit()


func _check_recovery(panel: Auth, manual: bool) -> void:
	# 初次登录、切图与一次真正的中断有相同的同步回调，不能只看同步状态就盖住画面。
	var login := Auth.new()
	root.add_child(login)
	login.connection_state("reconnecting")
	login.connection_state("closed")
	assert(not login.blocking())
	# 头一次没连上：提示在大厅右上那排入口（最低到 130）底下，按钮够手指按，字没出屏。
	login.connection_error("room ended (4409)")
	login.connection_error("Error: room ended (4409)")
	await process_frame
	await process_frame
	var bar := login._placement.get_global_rect()
	var again := login._retry.get_global_rect()
	assert(login._status.text == "上一局还没退干净，过几分钟再试" and login._retry.is_visible_in_tree())
	assert(bar.position.y >= 130.0 and root.get_visible_rect().encloses(bar) and bar.encloses(again))
	assert(again.size.x >= 120.0 and again.size.y >= 58.0)
	login.queue_free()
	panel.connection_state("synchronizing")
	assert(not panel.blocking() and panel._shade == null)
	var behind := Button.new()
	var calls := [0, 0, 0]
	behind.pressed.connect(func(): calls[0] += 1)
	behind.size = Vector2(120, 90)
	root.add_child(behind)
	behind.grab_focus()
	panel.retry_requested.connect(func(): calls[1] += 1)
	panel.exit_requested.connect(func(): calls[2] += 1)
	panel.transition_notice("过期提示", true)
	Input.action_press("ui_right")
	var page := Page.new()
	root.add_child(page)
	page.add_to_group(&"drop_press")
	panel.connection_state("reconnecting")
	assert(page.dropped == 1)
	page.free()
	var shade := panel._shade
	await process_frame
	assert(not Input.is_action_pressed("ui_right") and not behind.has_focus())
	assert(panel.blocking() and shade.is_visible_in_tree() and panel._progress.indeterminate)
	assert(shade.size.is_equal_approx(root.get_visible_rect().size))
	assert(panel._message.text == "网络连接中断，正在重新连接…")
	await _measure_overlay(panel, "reconnecting")
	_click(Vector2(30, 30))
	# 触摸和手柄走不同事件类型，底层焦点即使原先在按钮上也不能误点。
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = Vector2(30, 30)
		touch.pressed = down
		root.push_input(touch, true)
		assert(root.is_input_handled())
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_A
		pad.pressed = down
		root.push_input(pad)
		assert(root.is_input_handled())
	assert(calls == [0, 0, 0])
	panel.connection_state("synchronizing")
	panel.update_status("重新校验地图")
	panel.room_ready(false)
	assert(panel._message.text == "正在恢复游戏…" and panel.blocking())
	await _measure_overlay(panel, "sync")
	panel.connection_state("reconnecting")
	panel.connection_state("reconnecting")
	assert(panel._shade == shade and panel._message.text.begins_with("网络连接中断"))
	panel.connection_state("closed")
	panel.update_status("原始错误文本", true)
	# 不能按包含数字或任意服务端文案判定席位失效。失败时保持按钮与原焦点，不再建一层提示。
	panel.connection_error("内部错误 4409")
	assert(panel._message.text == "连接失败，请检查网络" and not panel._progress.indeterminate)
	assert(panel._choices.visible and panel._rejoin.has_focus())
	panel.finish_recovery(false)
	assert(panel.blocking())
	await process_frame
	await process_frame
	await _measure_overlay(panel, "failed")
	_click(panel._rejoin.get_global_rect().get_center())
	panel._rejoin.pressed.emit()
	assert(calls == [0, 1, 0] and not panel._choices.visible)
	# 重新入房已启动时，旧失败原因不能把连线中状态改回可重试。
	panel.connection_error("room ended (4409)")
	assert(not panel._choices.visible and panel._message.text.begins_with("网络连接中断"))
	panel.connection_state("synchronizing")
	panel.finish_recovery(false)
	assert(not panel.blocking() and not shade.visible and panel.visible == manual)
	assert(behind.has_focus())
	_click(Vector2(30, 30))
	assert(calls[0] == 1)
	# 模拟失效席位和连点。旧提示计时器不能关掉失败或离房遮罩。
	panel.connection_state("closed")
	panel.connection_error("room ended (4408)")
	assert(panel._message.text == "房间同步超时，请重新连接")
	panel.connection_error("room ended (4409)")
	var held := "上一局还没退干净，过几分钟再试"
	assert(panel._message.text == held and panel._rejoin.has_focus())
	# 传输层随后把同一个原因再报一遍，前面多一截，不能把说清楚的话改回网络问题。
	panel.connection_error("Error: room ended (4409)")
	assert(panel._message.text == held)
	await _measure_overlay(panel, "expired")
	await create_timer(2.8, true, false, true).timeout
	assert(panel._choices.is_visible_in_tree())
	var key := InputEventAction.new()
	key.action = "ui_right"
	key.pressed = true
	root.push_input(key)
	assert(panel._quit.has_focus())
	key.action = "ui_accept"
	root.push_input(key)
	panel._quit.pressed.emit()
	panel.connection_state("closed")
	panel.connection_error("LEASE_LOST")
	assert(panel._message.text == "正在退出游戏…")
	assert(calls == [1, 1, 1] and not panel._choices.visible)
	print("PF42 RECOVERY PASS manual=", manual)


func _click(point: Vector2) -> void:
	# 用视口派发真按下和松开，避免直接发按钮信号漏掉点击穿透。
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _measure_overlay(panel: Auth, state: String) -> void:
	# 截图和几何验收只在隔离测试里启用，普通无窗口自检不等待渲染线程。
	if not OS.get_cmdline_user_args().has("--room-capture"):
		return
	await process_frame
	await process_frame
	var view := root.get_visible_rect()
	assert(panel._shade.get_global_rect().encloses(view))
	# 横屏边缘可能被圆角或打孔遮住，文字和两个选择都应落在居中区域。这里只是模拟预留区。
	var safe := view.grow_individual(-view.size.x * 0.08, -view.size.y * 0.06, -view.size.x * 0.08, -view.size.y * 0.06)
	for widget: Control in [panel._message, panel._progress, panel._rejoin, panel._quit]:
		if widget.is_visible_in_tree():
			assert(safe.encloses(widget.get_global_rect()))
	if panel._choices.visible:
		assert(not panel._rejoin.get_global_rect().intersects(panel._quit.get_global_rect()))
	print("PF42 OVERLAY ", state, " pixels=", root.size, " view=", view, " safe=", safe)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	assert(picture != null and not picture.is_empty())
	var folder := ProjectSettings.globalize_path("res://../artifacts/pf42-room-ui").simplify_path()
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var path := folder.path_join("%dx%d-%s.png" % [picture.get_width(), picture.get_height(), state])
	assert(picture.save_png(path) == OK)
	print("PF42 CAPTURE ", path)
