extends SceneTree
## PF-111：在没有 DK 世界、碰撞、粒子池的独立场景逐次检查真实绘制样本。只验证接线和回收，不能代替图形设备的首次编译测试。
const City := preload("res://scripts/city/city_dk.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const Debris := preload("res://scripts/destruct_kit/dk_debris.gd")
const PACK := "map_shibuya"
var _failures := 0


class Geometry extends Node3D:
	var mat_bldg := ShaderMaterial.new()
	var _bdata_tex: Texture2D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
		push_error("PF111 DRAW " + detail)


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if not await content.call("wait_ready", PACK):
		quit(1)
		return
	var geometry := Geometry.new()
	geometry.mat_bldg.shader = City.CityWarm.city_shader("city_bldg.gdshader")
	geometry.mat_bldg.set_shader_parameter("far_win", Vector2(111, 222))
	geometry._bdata_tex = ImageTexture.create_from_image(Image.create(256, 3, false, Image.FORMAT_RGBAF))
	root.add_child(geometry)
	var eye := Camera3D.new()
	geometry.add_child(eye)
	eye.make_current()
	var state := [false]
	var guard := func() -> bool: return bool(state[0])
	_check(City.warm_room_draws(geometry, eye, guard, geometry, true).is_empty(), "无黑幕不应建样本")
	state[0] = true
	var programs := [City.SH_BLDG_DK, City.SH_QUAD, Debris.SH_DEBRIS, Debris.SH_DUST]
	# 仅在测试进程内重放固定种子，并在一个调用栈内检查，避免其他系统跨帧消耗随机数造成误报。
	seed(111002)
	var expected := randi()
	seed(111002)
	var report := City.warm_room_draws(geometry, eye, guard, geometry, true)
	var batch := geometry.get_node_or_null("DkWarmDraws") as World.DrawSamples
	if batch == null:
		printerr("PF111 DRAW 未创建样本")
		geometry.free()
		content.call("release", PACK)
		quit(1)
		return
	_check(City.warm_room_draws(geometry, eye, guard, geometry, true).is_empty(), "重复建样")
	for i in 4:
		batch._process(0.016)
		var mi := batch.sample
		if mi == null:
			_check(false, "缺第 %d 张样本" % i)
			break
		var mat := mi.material_override as ShaderMaterial
		_check(mat != null and mat.shader == programs[i], "着色器或顺序错误")
		_check(geometry.get_child_count() == 2 and mi.is_visible_in_tree(), "额外节点或不可见")
		_check(batch.find_children("*", "CollisionObject3D", true, false).is_empty(), "样本建了碰撞")
		if i < 2:
			_check(mat.get_shader_parameter("far_win") == Vector2(111, 222), "窗格参数不同")
		if i > 0:
			var mm := (mi as MultiMeshInstance3D).multimesh
			_check(mm.instance_count == (6 if i == 1 else 1), "实例数量")
			_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "手机实例投影错误")
			if i >= 2:
				# 无头后端可能不回读实例缓冲，仍检查其类型及寿命采样时间。在有图形设备时加验完整数据长度。
				_check(mm.transform_format == MultiMesh.TRANSFORM_3D and is_equal_approx(mat.get_shader_parameter("t_now"), 0.05), "实例缓冲配置")
				if DisplayServer.get_name() != "headless":
					_check(mm.buffer.size() == 12, "碎块或烟尘缓冲")
	batch._process(0.016)
	_check(expected == randi(), "消耗了真实随机序列")
	_check(report.get("completed", 0) == 4 and batch.is_queued_for_deletion(), "四帧回收")
	await process_frame
	await process_frame
	_check(geometry.get_child_count() == 1, "样本残留")
	# 真实调度下中途揭幕，验证下一帧不再提交，也不能残留可见节点。
	var aborted := City.warm_room_draws(geometry, eye, guard, geometry, false)
	for _wait in 3:
		await process_frame
		if int(aborted.get("submitted", 0)) > 0:
			break
	state[0] = false
	await process_frame
	await process_frame
	_check(int(aborted.get("completed", -1)) == 1 and geometry.get_child_count() == 1, "提前揭幕未停")
	state[0] = true
	var last := City.warm_room_draws(geometry, eye, guard, geometry, true)
	geometry.free()
	await process_frame
	_check(last.get("submitted", -1) == 0, "退树后仍提交")
	content.call("release", PACK)
	_check(content.call("held_count", PACK) == 0, "内容包仍持有程序")
	print("PF111 DRAW errors=", _failures, " submitted=", report.get("submitted", 0))
	quit(0 if _failures == 0 else 1)
