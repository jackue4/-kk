extends "res://_tasks/perf/pf125_badge_guard.gd"
## godot --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/perf/pf134_badge_guard.gd -- --web-tier --msdf-live
## 沿用涩谷的只读字形检查和房间外壳，隔离其他界面的首字渲染，实际标签、模型赋值和网格都走正式实现。
const Mob := preload("res://scripts/raid_mob.gd")
const Data := preload("res://scripts/raid_data.gd")


func _watch_map(room: Room, map_id: String) -> void:
	await room._room_actors.warm_city_badges(room.level, room, room.veil, map_id)
	room.finished = true


func _row(id: int, kind: String) -> Dictionary:
	return {"id": id, "kind": kind, "incarnation": 1, "size": 1.0, "elite": false}


func _map_case(map_id: String, kind: String, other: String, stop_early: bool) -> void:
	var room := Room.new()
	root.add_child(room)
	room.add_child(room.level)
	room.add_child(room.veil)
	var actors := room._room_actors
	room.add_child(actors)
	var label := str(Data.mob_def(Data.ex_def(kind)).name)
	var font := VK.msdf(VK.body())
	var sample := "ABC" + label
	for id in [7, 40, 41, 42, 43, 44]:
		var badge := actors.take_badge()
		badge.visible = false
		badge.font = VK.body()
		room.add_child(badge)
		room._room_people[id] = badge
		_check(badge.has_meta(&"pf10d") and badge.font == font, map_id + " 标签入树换字体")
	var tag: Label3D = room._room_people[43]
	var warm := Data.mob_def(Data.ex_def(kind.left(3) + "merc"))
	var shared := Mob._meshes(warm)
	var before := Mob._mesh_cache.size()
	_watch_map(room, map_id)
	await process_frame
	_check(not room.finished and Mob._mesh_cache.size() == before, map_id + " 等待可见集")
	# 未配标签、其他地图和真人都不能排字或占缓存，重复种类也不该多花一帧。
	actors.models({"rows": [_row(7, kind), _row(40, "aid"), _row(41, "rival"),
			_row(42, other), _row(45, kind.left(3) + "hound"), _row(43, kind), _row(44, kind)]})
	actors._labels[40] = "A"
	actors._labels[41] = "B"
	actors._labels[42] = "C"
	_check(actors._labels[43] == label and tag.text.is_empty(), map_id + " 真实本地名称")
	await process_frame
	_check(Mob._mesh_cache.size() == before + 1 and Mob._mesh_cache.has(label)
			and _cached(font, sample).is_empty(), map_id + " 仅一种网格")
	await process_frame
	_check(_cached(font, sample) == label.left(1), map_id + " 下一帧只排首字")
	if stop_early:
		room._room_round += 1
	else:
		for i in label.length() - 1:
			await process_frame
	await process_frame
	_check(room.finished and _cached(font, sample) == (label.left(1) if stop_early else label), map_id + " 按时停止")
	_check(actors._nodes.is_empty() and actors._pending.is_empty() and actors.get_child_count() == 0
			and tag.text.is_empty() and not tag.visible, map_id + " 不改名牌或安排出场")
	# 只有在检查完副作用后才造一只镜像，确认实际绘制复用的是预热所得网格。
	var meshes: Array = Mob._mesh_cache.get(label, [])
	var puppet := actors._make(actors._models[43])
	# PF-182：镜像把三块网格合成一块画，接在同一份缓存的第六项
	_check(meshes.size() == 6 and puppet.get_child_count() == 1
			and (puppet.get_child(0) as MeshInstance3D).mesh == meshes[5], map_id + " 复用网格")
	puppet.free()
	room.queue_free()
	await process_frame
	_check(not Mob._mesh_cache.has(label) and Mob._mesh_cache.size() == before
			and is_same(Mob._mesh_cache.get(warm.name), shared), map_id + " 退树只清本轮新增网格")


# 用真实视口和实际入树字体核对试画与冷字。无相机的两张图仍要保持原来的排字和网格时序。
func _sample_case(stop_early: bool) -> void:
	var room := Room.new()
	root.add_child(room)
	room.add_child(room.level)
	room.add_child(room.veil)
	var actors := room._room_actors
	room.add_child(actors)
	var eye := Camera3D.new()
	room.level.add_child(eye)
	eye.position = Vector3(8.0, 3.0, -10.0)
	eye.rotation.y = 1.0
	eye.make_current()
	for id in [40, 41, 42]:
		var badge := actors.take_badge()
		badge.visible = false
		badge.font = VK.body()
		room.add_child(badge)
		room._room_people[id] = badge
	var font := VK.msdf(VK.body())
	var rival := "敌对修士"
	var tag: Label3D = room._room_people[41]
	var meshes := Mob._meshes(Data.mob_def(Data.ex_def("city_rune")))
	actors.models({"rows": [_row(40, "city_rune"), _row(41, "rival"), _row(42, "aid")]})
	actors._labels[42] = "ABC"
	_check(actors._labels[41] == rival and _cached(font, rival).is_empty(), "修士只取本地冷字")
	room.watch()
	await process_frame
	var sample := actors.get_child(0) as MeshInstance3D if actors.get_child_count() == 1 else null
	_check(is_instance_valid(sample) and sample.mesh == meshes[0] and sample.material_override == actors._material
			and eye.is_position_in_frustum(sample.global_transform * sample.mesh.get_aabb().get_center())
			and sample.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "遮幕内只画镜头前的一块实际躯干")
	if stop_early:
		room.veil.color.a = 0.5
	await process_frame
	_check(not is_instance_valid(sample) and actors.get_child_count() == 0, "下一帧先清掉样本")
	for i in 16:
		if room.finished:
			break
		await process_frame
	_check(room.finished and _cached(font, rival + "ABC") == ("" if stop_early else rival), "揭幕即停或仅补修士本地字")
	_check(tag.text.is_empty() and not tag.visible and actors.get_child_count() == 0
			and actors._nodes.is_empty() and actors._pending.is_empty(), "不提前显示名牌或生成出场队列")
	var puppet := actors._make(actors._models[40])
	_check((puppet.get_child(0) as MeshInstance3D).material_override == actors._material, "正式镜像共用试画材质")
	puppet.free()
	room.queue_free()
	await process_frame


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--msdf-live") or not VK.pf10d_enabled():
		push_error("PF134BADGE 需要 --msdf-live 和距离场")
		quit(2)
		return
	# 两个名称均在随包字库中且没有共字，避免环境后备字体和上一场字形影响结果。
	await _map_case("sfgate", "sf_golem", "tk_bat", true)
	await _map_case("tokyo_tower", "tk_wisp", "sf_bat", false)
	# 先中途揭幕，才能在不清空字体缓存的情况下检查第二次仍有冷字。
	await _sample_case(true)
	await _sample_case(false)
	print("PF134BADGE cases=4 errors=%d" % _errors)
	quit(1 if _errors else 0)
