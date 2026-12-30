extends SceneTree
## 进一关、等小地图出来。map_cost / map_shot / map_test 都接在它后面。
## 参数：--at=关卡（city / nyc / sfgate / tokyo_tower / brawl）、--keep = 留着上次自检的探索进度

const Store := preload("res://scripts/worldmap/map_store.gd")
var enter_limit := 170.0       # 进关给多久：别的会话也在用这台机器时，涩谷要一分多钟
var limit := 90.0              # 进去以后做事给多久

var _m: Node
var _mm: Node                  # minimap.gd
var _id := ""
var _entered := false


func _initialize() -> void:
	# 脚本半路出错时协程会断，没人叫退出：到点自己退
	_watch(enter_limit + 5.0)
	if not OS.get_cmdline_user_args().has("--keep") and FileAccess.file_exists(Store.path()):
		assert(Store.path().contains("selftest"))      # 只删自检那份，玩家的不碰
		DirAccess.remove_absolute(Store.path())
	_go.call_deferred()


func _go() -> void:
	if await _enter():
		_entered = true
		_watch(limit)
		await _run()
	else:
		print("[map] 失败：没等到小地图")
		quit(1)


func _watch(secs: float) -> void:
	var was := _entered
	create_timer(secs, true, false, true).timeout.connect(func() -> void:
		if was == _entered:
			print("[map] 失败：超过 %d 秒" % int(secs))
			quit(2))


## 子脚本写要做的事，做完自己 quit
func _run() -> void:
	pass


func _secs(t: float) -> void:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.trim_prefix(k + "=")
	return d


func _find() -> Node:
	var lv: Variant = _m.get("level")
	if lv == null or not is_instance_valid(lv):
		return null
	var rd: Variant = (lv as Node).get("raid")
	if rd != null and is_instance_valid(rd):
		var h: Variant = (rd as Node).get("hud")
		return h.get("minimap") if is_instance_valid(h) else null
	var hud: Variant = _m.get("hud")
	var lm: Variant = hud.get("_lvmap") if is_instance_valid(hud) else null
	return lm.get("map") if is_instance_valid(lm) else null


func _enter() -> bool:
	var end := Time.get_ticks_msec() + int(enter_limit * 1000.0)
	change_scene_to_file("res://scenes/main.tscn")
	while Time.get_ticks_msec() < end:
		await process_frame
		_m = current_scene
		if is_instance_valid(_m) and _m.get("level_ui") != null and _m.get("player") != null:
			break
	await _secs(1.5)
	while bool(_m.get("_switching")):
		await process_frame
	_id = _arg("--at", "city")
	_m.call("_enter_level", _id)
	while Time.get_ticks_msec() < end:
		await process_frame
		if not bool(_m.get("_switching")) and is_instance_valid(_find()):
			_mm = _find()
			_m.get("cam").set("capture_mouse", false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return true
	return false


func _player() -> Node3D:
	return _m.get("player") as Node3D


func _put(p: Vector3) -> void:
	_player().global_position = p
	if "velocity" in _player():
		_player().set("velocity", Vector3.ZERO)
