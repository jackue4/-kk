extends SceneTree
## 对照：不经过开机演出，直接进 main.tscn，用同一条「能玩了」的判定（boot_cover.gd）计时。用 host_test.py --bare 起。


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cover: GDScript = load("res://scripts/boot_cover.gd")
	var t0 := Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	print("[boot] 载入场景 ms ", Time.get_ticks_msec() - t0)
	change_scene_to_packed(packed)
	await scene_changed
	print("[boot] 换好场 ms ", Time.get_ticks_msec() - t0)
	var frames := 0
	var warm := 0
	while Time.get_ticks_msec() - t0 < 200000:
		await process_frame
		frames += 1
		var campus := root.get_node_or_null("Main/Hub/Academy/Campus")
		if warm == 0 and campus != null and bool(campus.get("visuals_built")):
			warm = Time.get_ticks_msec() - t0
		if warm > 0 and float(cover.call("wait_left", current_scene, 0)) < 0.0:
			break
	print("[boot] 学院建齐 ms ", warm, " 能玩 ms ", Time.get_ticks_msec() - t0, " 帧数 ", frames)
	quit()
