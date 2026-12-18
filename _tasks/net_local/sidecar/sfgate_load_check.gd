extends SceneTree
## 旧金山父脚本依赖自动加载项。按正式进图时序动态加载，再检查未授权候选不会启动单机房间或持有角色。

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 区分父类自身加载失败与子类解析失败，保留父类引用到检查结束。
	var parent := load("res://scripts/sfgate/sf_level.gd") as GDScript
	if parent == null or not parent.can_instantiate():
		push_error("旧金山关卡父类无法加载")
		quit(1)
		return
	var script := load("res://scripts/net_v2/sfgate_view.gd") as GDScript
	if script == null or not script.can_instantiate():
		push_error("旧金山联机场景脚本不可实例化")
		quit(1)
		return
	var view := script.new() as Node
	root.add_child(view)
	await process_frame
	# 防止连接中断或切图失败时，在正式授权前自建本地玩家和搜撤。
	var safe: bool = view.get("_room_active") == false and view.get("raid") == null and view.get("player") == null \
		and view.get("_raid_view") == null and view.has_method("activate_view") and view.has_method("room_raid_reset")
	view.queue_free()
	await process_frame
	print("PF42A4 SFGATE CANDIDATE ", "PASS" if safe else "FAIL")
	quit(0 if safe else 1)
