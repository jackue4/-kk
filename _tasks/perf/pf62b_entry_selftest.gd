extends SceneTree
## 用真实主场景走三个入口，验证下载等待、回退和离场引用；网络由 Python 回环夹具控制。

const MAIN_SCENE: String = "res://scenes/main.tscn"
const CITY: String = "map_shibuya"
const TUTOR: String = "level_tutor"
const BRAWL: String = "level_brawl"

var _main: Node
var _content: Node
var _loading: Label
var _mode: String = "remote"
var _pack: String = ""
var _saw_progress: bool = false
var _failure_text: String = ""
var _saw_ready: bool = false
var _checks: int = 0
var _fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cache: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf62b-mode="):
			_mode = arg.trim_prefix("--pf62b-mode=")
		elif arg.begins_with("--pf62b-cache="):
			cache = arg.trim_prefix("--pf62b-cache=")
	create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		push_error("PF62B 自检超时，当前内容包：" + _pack)
		quit(1)
	)
	_content = root.get_node("Content")
	if _mode == "remote" or _mode == "offline":
		# 测试缓存放临时目录，保证每个进程独立，且不碰开发机已下载的包。
		_content.call("_configure")
		var download: Node = _content.get("_download")
		download.set("disk_cache_root", cache)
	if change_scene_to_file(MAIN_SCENE) != OK:
		push_error("PF62B 主场景载入失败")
		quit(1)
		return
	await scene_changed
	_main = current_scene
	if _main == null or _main.get("hub") == null:
		push_error("PF62B 主城未启动")
		quit(1)
		return
	var level_ui: Node = _main.get("level_ui")
	_loading = level_ui.get("_loading") as Label
	process_frame.connect(_track_loading)
	node_added.connect(_track_entry)

	var baked: bool = _mode != "offline"
	await _test_city(baked)
	if _mode == "remote":
		_watch(TUTOR)
		_check(bool(_main.call("enter_tutorial", "fajue")), "教学法诀章接受进场请求")
		await _wait_entry()
		_check(_saw_progress and _saw_ready, "教学篇章映射到同一内容包并显示下载进度")
		_check_assets(TUTOR, true)
		await _back_to_hub(TUTOR)
		await _test_brawl()
	process_frame.disconnect(_track_loading)
	node_added.disconnect(_track_entry)
	# 先走正常的缓存回收并卸下主场景，让渲染资源清理有时间跑完，再结束进程。
	_main.call("brawl_release")
	await process_frame
	unload_current_scene()
	await process_frame
	await process_frame
	print("PF62B RESULT mode=%s pass=%s checks=%d failed=%d" % [_mode, _fails == 0, _checks, _fails])
	quit(0 if _fails == 0 else 1)


func _test_city(baked: bool) -> void:
	_watch(CITY)
	await _main.call("_enter_level", "city")
	await process_frame
	if _mode == "remote":
		_check(_saw_progress and _saw_ready, "涩谷进场前完成挂载并显示下载进度")
	elif _mode == "offline":
		var reason: String = String(_content.call("get_failure", CITY))
		# 涩谷地图数据已外置，下载失败时由关卡沿用加载失败的回城流程。
		while bool(_main.get("_switching")):
			await process_frame
		_check(not reason.is_empty() and _failure_text.contains(reason) and not _saw_ready,
			"断网后显示后端原因")
		_check(_main.get("level") == null, "涩谷数据未就绪时回城")
		_check_released(CITY)
		return
	else:
		_check(not _saw_progress and (_saw_ready or _mode == "baseline"), "桌面直读内容包")
	var static_ok: bool = _check_assets(CITY, baked)
	var lv: Node = _main.get("level")
	var world: Node = lv.get("world") if lv != null else null
	var props: Node = world.get("props") if world != null else null
	var atlas: Texture2D = props.get("atlas") as Texture2D if props != null else null
	var atlas_path: String = String(_content.call("path", CITY, "textures/boards_atlas.png"))
	var offline_atlas: bool = atlas is CompressedTexture2D and atlas.resource_path == atlas_path
	_check(offline_atlas if baked else atlas is ImageTexture, "涩谷广告图集来源正确")
	if _mode == "remote":
		_check(int(_content.call("held_count", CITY)) == 2, "涩谷由同一包持有底图和广告图集")
	print("PF62B CITY static_ok=%s atlas_offline=%s fallback_text=%s" % [static_ok, offline_atlas, _failure_text])
	await _back_to_hub(CITY)


func _test_brawl() -> void:
	# 用实际的替换入口与光幕标签，覆盖保留场景的两条离场路径。
	var veil: Label = Label.new()
	root.add_child(veil)
	_loading = veil
	var cached: Node
	for i: int in range(2):
		_watch(BRAWL)
		_check(bool(await _main.call("brawl_swap_in", veil)), "斗法场第 %d 次进场完成" % (i + 1))
		await process_frame
		_check(_saw_ready and (_saw_progress if i == 0 else not _saw_progress), "斗法场冷热路径各自就绪")
		_check_assets(BRAWL, true)
		var lv: Node = _main.get("level")
		if i == 0:
			cached = lv
			_main.call("brawl_swap_out", Transform3D.IDENTITY, 0.0)
			await process_frame
			_check(_main.get("level") == null and _main.get("brawl_cache") == cached,
				"飞过天窗回城后场地继续缓存")
			_check_released(BRAWL)
		else:
			_check(lv != null and lv == cached, "重进复用后台场地")
			await _back_to_hub(BRAWL)
	veil.queue_free()


func _watch(pack: String) -> void:
	_pack = pack
	_saw_progress = false
	_saw_ready = false
	_failure_text = ""


func _track_loading() -> void:
	if _loading.text.contains("下载中 ") and _loading.text.ends_with("%"):
		_saw_progress = true
	if _loading.text.contains("下载失败："):
		_failure_text = _loading.text


func _track_entry(node: Node) -> void:
	# 检查关卡刚挂树的时刻，避免误把进场后才准备好的包算成通过。
	if not _pack.is_empty() and node == _main.get("level"):
		_saw_ready = bool(_content.call("is_ready", _pack))
	elif node is Node3D and node.has_signal("exit_through"):
		# 斗法场先挂空场，真正进场以重新亮起、开始跑玩法的时刻为准。
		var lv: Node3D = node as Node3D
		lv.visibility_changed.connect(func() -> void:
			if lv.visible and lv == _main.get("level"):
				_saw_ready = bool(_content.call("is_ready", BRAWL))
		)


func _wait_entry() -> void:
	while bool(_main.get("_switching")):
		await process_frame
	await process_frame


func _check_assets(pack: String, baked: bool) -> bool:
	var hud: Node = _main.get("hud")
	var lm: Node = hud.get("_lvmap")
	var static_ok: bool = lm != null and bool(lm.get("static_ok"))
	_check(lm != null and static_ok == baked, pack + " 小地图来源正确")
	if lm != null:
		_check((lm.get("_vp") == null) == baked, pack + " 小地图实拍视口符合预期")
		if baked:
			var info: Dictionary = lm.get("_tex_info")
			var tex: Texture2D = info.get("tex") as Texture2D
			_check(tex != null and tex.resource_path == _content.call("path", pack, "textures/minimap.png"),
				pack + " 挂载的底图路径正确")
	if _mode != "baseline":
		_check(int(_content.call("refcount", pack)) == (1 if baked else 0), pack + " 只由入口持有引用")
	return static_ok


func _back_to_hub(pack: String) -> void:
	await _main.call("_return_to_hall")
	await process_frame
	_check(_main.get("level") == null, "已离开 " + pack)
	_check_released(pack)


func _check_released(pack: String) -> void:
	_check(int(_content.call("refcount", pack)) == 0 and int(_content.call("held_count", pack)) == 0,
		pack + " 离场后引用与持有资源清空")


func _check(ok: bool, note: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("PF62B %s %s" % ["PASS" if ok else "FAIL", note])
