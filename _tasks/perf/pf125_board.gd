extends SceneTree
## 用真实主场景自然轮播一圈，不改页号、时钟、字库或输入。模拟网页随包字，需图形窗口。
## -s res://_tasks/perf/pf125_board.gd -- --web-tier --quality=none --max-lv --profile-tag=pf125 --pf125-board-log [--pf125-board-baseline]
const Style := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Flags := preload("res://scripts/perf_flags.gd")


func _initialize() -> void:
	Style.force_bundled = true
	_run.call_deferred()


func _missing(notes: Array) -> Array[int]:
	# 仅在首次揭幕读取现有缓存和字符映射。量宽、排版、试画都会污染尚未露面的页面。
	var title := VK._msdf.get(VK._title) as Font
	var ts := TextServerManager.get_primary_interface()
	var ids := title.get_rids()
	var lists := {}
	var size := Vector2i(VK.MSDF_SIZE, 0)
	for r: RID in ids:
		if ts.font_get_size_cache_list(r).has(size):
			lists[r] = ts.font_get_glyph_list(r, size)
	var result: Array[int] = []
	for note: Dictionary in notes:
		var missing := 0
		for ch: String in str(note.get("title", "")):
			var cp := ch.unicode_at(0)
			var found := false
			for r: RID in ids:
				if ts.font_has_char(r, cp):
					found = lists.has(r) and lists[r].has(ts.font_get_glyph_index(r, VK.MSDF_SIZE, cp, 0))
					break
			if not found:
				missing += 1
		result.append(missing)
	return result


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or not args.has("--web-tier") or not VK.pf10d_enabled():
		push_error("PF125BOARD 需要图形窗口、网页档和距离场")
		quit(2)
		return
	var baseline := args.has("--pf125-board-baseline") or Flags.baseline("PF-125")
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		quit(2)
		return
	var deadline := Time.get_ticks_msec() + 150000
	var last := -1
	var flips := 0
	var prev := 0
	var before: Array[int] = []
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := now - prev
		prev = now
		if current_scene == null:
			continue
		var hub := current_scene.get("hub") as Node
		if hub == null or not bool(hub.get("active")):
			continue
		var board := hub.get("board") as Node
		if board == null:
			continue
		var page := int(board.get("_ni"))
		if last < 0:
			var ui := current_scene.get("level_ui") as Node
			if ui == null or (ui.get("_fade") as ColorRect).color.a >= 1.0 or not VK._msdf.has(VK._title):
				continue
			var notes: Array = board.get("_notes")
			if notes.size() != 5 or page != 0 or bool(current_scene.get("_server_room")):
				push_error("PF125BOARD 需要本机五页公告且揭幕时尚未翻页")
				quit(2)
				return
			before = _missing(notes)
			print("PF125BOARD reveal t_ms=%d baseline=%s snapshot=%s missing=%s" % [Time.get_ticks_msec(), baseline, board.get("_snapshot"), before])
			last = page
		elif page != last:
			# 帧间隔还含正文、动态榜单和渲染，标题自身用生产入口的可选日志分辨。
			print("PF125BOARD flip t_ms=%d page=%d frame_us=%d" % [Time.get_ticks_msec(), page + 1, dt])
			last = page
			flips += 1
			if flips == 5:
				quit(0 if baseline or before.max() == 0 else 1)
				return
	push_error("PF125BOARD 等待真实揭幕或轮播超时")
	quit(2)
