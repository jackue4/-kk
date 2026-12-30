extends SceneTree
## godot --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/perf/pf125_badge_guard.gd -- --web-tier --msdf-live
## 只装配显示节点和假模型，避免进入主场景后真实快照、预烘字库或其他文字污染首字时序。
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Style := preload("res://scripts/ui_style.gd")
var _errors := 0


class Room:
	extends Node
	var _room_round := 1
	var _room_state := "ready"
	var _switching := true
	var _room_warming := true
	var _room_people := {}
	var _room_actors := Actors.new()
	var level := Node3D.new()
	var veil := ColorRect.new()
	var finished := false

	func watch() -> void:
		# 等正式协程真正返回，避免把旧任务暂停一帧当作已退出。
		await _room_actors.warm_city_badges(level, self, veil)
		finished = true


func _initialize() -> void:
	Style.force_bundled = true
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error("PF125GUARD " + detail)
		_errors += 1


func _cached(font: Font, sample: String) -> String:
	# 只读已有缓存，不量宽、不排版；后备字库也要查，避免漏掉意外生成的字。
	var ts := TextServerManager.get_primary_interface()
	var sz := Vector2i(VK.MSDF_SIZE, 0)
	var result := ""
	for ch: String in sample:
		var cp := ch.unicode_at(0)
		for rid: RID in font.get_rids():
			if ts.font_has_char(rid, cp) and ts.font_get_size_cache_list(rid).has(sz):
				if ts.font_get_glyph_list(rid, sz).has(ts.font_get_glyph_index(rid, sz.x, cp, 0)):
					result += ch
					break
	return result


func _case(reason: String, kind: String, label: String) -> void:
	var room := Room.new()
	root.add_child(room)
	room.add_child(room.level)
	room.add_child(room.veil)
	room.add_child(room._room_actors)
	var refs: Array[WeakRef] = [weakref(room), weakref(room.level), weakref(room._room_actors)]
	for id in [7, 40, 41, 42]:
		var tag := Label3D.new()
		tag.visible = false
		tag.font = VK.body()
		room.add_child(tag)
		room._room_people[id] = tag
		refs.append(weakref(tag))
	var font := VK.msdf(VK.body())
	var sample := "ABC" + label
	room.watch()
	await process_frame
	await process_frame
	_check(not room.finished and _cached(font, sample).is_empty(), reason + " 等候迟到模型")
	# 故意让真人槽也写入城市种类。依次排除真人、助战和未知城市种类，唯一合法的放最后。
	room._room_actors._models = {7: {"kind": kind}, 40: {"kind": "aid"}, 41: {"kind": "city_missing"}, 42: {"kind": kind}}
	room._room_actors._labels = {7: "A", 40: "B", 41: "C", 42: label}
	await process_frame
	var first := label.left(1)
	_check(not room.finished and _cached(font, sample) == first, reason + " 只排合法首字")
	var old := room.level
	match reason:
		"换轮": room._room_round += 1
		"换图":
			room.level = Node3D.new()
			room.add_child(room.level)
		"揭幕": room.veil.color.a = 0.5
		"结束": room._room_warming = false
	await process_frame
	_check(room.finished and _cached(font, sample) == first, reason + " 当帧停止")
	# 恢复原条件再等两帧，确认旧任务不会重启。最后检查容器和全部标签已随场景释放。
	room.level = old
	room._room_round = 1
	room.veil.color.a = 1.0
	room._room_warming = true
	await process_frame
	await process_frame
	_check(_cached(font, sample) == first, reason + " 退出后不再排字")
	room.queue_free()
	await process_frame
	for ref: WeakRef in refs:
		_check(ref.get_ref() == null, reason + " 节点残留")


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--msdf-live") or not VK.pf10d_enabled():
		push_error("PF125GUARD 需要 --msdf-live 和距离场")
		quit(2)
		return
	# 四组本地怪物名称没有共字，不清字库也可验证独立冷字。
	await _case("换轮", "city_rune", "符文怪")
	await _case("换图", "city_apostle", "虚空使徒")
	await _case("揭幕", "city_gunner", "铁穹炮击兵")
	await _case("结束", "city_raptor", "武装迅猛龙")
	print("PF125GUARD cases=4 errors=%d" % _errors)
	quit(1 if _errors else 0)
