extends SceneTree
## PF-116 只用实桥材质验证样本、切换保护和归还。是否确实免去首次链接仍以同包冷启动的网页追踪为准。

const View := preload("res://scripts/net_v2/sfgate_view.gd")
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const Pack := preload("res://scripts/content/level_pack.gd")

class Room extends Node3D:
	var level: Node3D
	var _room_warming := true
	var _switching := true
	var _room_round := 1
	var _room_state := "ready"


class Scene extends Node3D:
	var bridge: Node3D


var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		printerr("PF116_SF FAIL ", what)


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	# 不进房、不运行导演。用真实内容包装配桥上的两种道具和烟，探针只换遮幕条件。
	var room := Room.new()
	root.add_child(room)
	var eye := Camera3D.new()
	room.add_child(eye)
	eye.make_current()
	eye.global_transform = Transform3D(Basis(Vector3.UP, 0.6), Vector3(42, 27, -31))
	var veil := ColorRect.new()
	room.add_child(veil)
	var view := View.new()
	room.add_child(view)
	room.level = view
	var scene := Scene.new()
	view.add_child(scene)
	view._scene = scene
	var bridge := Bridge.new()
	scene.add_child(bridge)
	scene.bridge = bridge
	bridge.mobile = true
	bridge.build(Pack.prepare(content, "map_sfgate"))
	view._complete = true
	var mats: Array = bridge.wreck.get("brk_mats")
	var source := bridge.wreck.get("_smoke") as MultiMeshInstance3D
	if mats.size() != 2 or source == null:
		printerr("PF116_SF 缺少真实材质")
		room.free()
		content.call("release", "map_sfgate")
		quit(1)
		return
	var saved := source.multimesh.buffer
	var xf := eye.global_transform
	var before := view.get_child_count()
	for mode: String in ["完整", "揭幕", "换轮", "换镜头", "断线", "停预热", "换图", "退树"]:
		view._warm_bridge(room, veil)
		view._warm_bridge(room, veil)
		_check(view.get_child_count() == before + 1, "重复建样")
		var batch := view.get_node("BridgeWarm") as View.BridgeWarm
		# 无头环境手动驱动每帧，避免依赖渲染线程和自动调度顺序。
		batch.set_process(false)
		var limit := 6 if mode == "完整" else 1
		var mesh_ref: WeakRef
		for i in limit:
			batch._process(0.016)
			_check(batch.frame == i + 1 and batch.is_visible_in_tree(), "未提交 " + mode)
			_check(batch.global_position.is_equal_approx(eye.global_position - eye.global_basis.z * 4.0), "样本脱离相机")
			if i < 4:
				var prop := batch.prop
				_check(prop.material_override == mats[0 if i < 2 else 1] and prop.visible, "材质或连续帧不符")
				_check(prop.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "投影未开")
				mesh_ref = weakref(prop.mesh)
			else:
				var smoke := batch.get_child(-1) as MultiMeshInstance3D
				_check(smoke.multimesh != source.multimesh and smoke.multimesh.mesh == source.multimesh.mesh, "烟网格来源")
				_check(smoke.multimesh.use_custom_data and smoke.multimesh.instance_count == 1, "烟实例格式")
				_check(smoke.material_override == source.material_override and smoke.cast_shadow == source.cast_shadow, "烟材质")
				mesh_ref = weakref(smoke.multimesh)
			await process_frame
		var other := Camera3D.new()
		match mode:
			"揭幕": veil.color.a = 0.5
			"换轮": room._room_round += 1
			"换镜头":
				room.add_child(other)
				other.make_current()
			"断线": room._room_state = "reconnecting"
			"停预热": room._room_warming = false
			"换图": room.level = null
		if mode == "退树":
			view.free()
		else:
			batch._process(0.016)
			_check(not batch.visible and batch.is_queued_for_deletion(), "未及时清理 " + mode)
		eye.make_current()
		other.free()
		await process_frame
		_check(not is_instance_valid(batch) and mesh_ref.get_ref() == null, "临时节点或网格残留 " + mode)
		if mode == "退树":
			break
		_check(xf == eye.global_transform and saved == source.multimesh.buffer, "改动实景相机或烟柱")
		veil.color.a = 1.0
		room._room_warming = true
		room._room_state = "ready"
		room.level = view
	room.free()
	content.call("release", "map_sfgate")
	print("PF116_SF cases=8 errors=", _bad)
	quit(0 if _bad == 0 else 1)
