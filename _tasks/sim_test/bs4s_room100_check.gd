extends SceneTree
## bs4s_room100.gd 的本机入口。--web-tier 用手机档的名额（近处五个完整模型），缺省按电脑档。
## 无头时骨骼表烘不出来，百人只会有 64 个完整模型。要看低模假人的真实开销用带窗口的方式跑（_tasks/trailer/run_hidden.py）。


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Vfx.lite = OS.get_cmdline_user_args().has("--web-tier")
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.global_position = Vector3(0.0, 13.0, 6.0)
	eye.look_at(Vector3(0.0, 0.0, -26.0), Vector3.UP)
	eye.make_current()
	# 带窗口跑时能看清人
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	floor_.mesh = plane
	root.add_child(floor_)
	# 不限帧，整帧间隔才等于脚本加引擎的实际耗时
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# 无头时引擎每帧固定歇 6.9 毫秒，不关掉整帧间隔全是它
	OS.low_processor_usage_mode_sleep_usec = 1
	await process_frame
	var d: Dictionary = await (load("res://_tasks/sim_test/bs4s_room100.gd") as GDScript).call("run", null, null, self)
	print("ROOM100 ", JSON.stringify(d))
	quit(0 if d.valid else 1)
