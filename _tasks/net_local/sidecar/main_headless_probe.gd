extends SceneTree

func _initialize() -> void:
	# 用正式工程的主场景与自动加载项，探针只做操作和观测。
	_launch.call_deferred()


func _launch() -> void:
	root.add_child(preload("res://_tasks/net_local/sidecar/main_probe.gd").new())
	var error := change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	if error != OK:
		push_error("PF42A4 主场景启动失败")
		quit(1)
