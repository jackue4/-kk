extends Node
## PF-184：从头到尾盯着长帧（带 --pf184-long 才挂，走查专用）。每个长帧打一行：系统时刻、帧长、脚本 / 提交绘制各多少、人在哪。
## 配 IOLOG=1 跑 artifacts/pcwin-1226/run.sh，再用 longio.py 看那一帧里读写了几次盘；
## 配 rec.sh（引擎把逐帧函数耗时发出来）能看到停在哪个函数里。

const LONG_US := 45000

var _prev := 0
var _pre := 0
var _post := 0
var _jobs: Array[int] = []
var _far: bool = OS.get_cmdline_user_args().has("--pf184-rprof") and EngineDebugger.is_active()


static func attach(tree: SceneTree) -> void:
	if not OS.get_cmdline_user_args().has("--pf184-long") or tree.root.has_node(^"Pf184Long"):
		return
	var n: Node = (load("res://_tasks/perf/pf184_long.gd") as GDScript).new()
	n.name = "Pf184Long"
	n.process_mode = Node.PROCESS_MODE_ALWAYS
	n.process_priority = -2000001
	tree.root.add_child.call_deferred(n)


func _ready() -> void:
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _post = Time.get_ticks_usec())
	if _far:
		EngineDebugger.send_message("pf184:stage", ["long"])
		EngineDebugger.profiler_enable("servers", true, [128])


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _prev > 0 and now - _prev > LONG_US:
		var m: Node = get_tree().current_scene
		var p: Variant = m.get("player") if m != null else null
		var line := "PF184L %.3f %.1f 脚%.1f 画%.1f %s" % [Time.get_unix_time_from_system(), float(now - _prev) / 1000.0, float(_pre - _prev) / 1000.0,
				float(_post - _pre) / 1000.0, str((p as Node3D).global_position.round()) if is_instance_valid(p) else ""]
		# 电脑忙的时候写一行日志也能卡住两秒，主线程自己写就算到游戏头上了，交给后台写
		for id: int in _jobs.duplicate():
			if WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
				_jobs.erase(id)
		_jobs.append(WorkerThreadPool.add_task(_say.bind(line)))
	_prev = Time.get_ticks_usec()


static func _say(line: String) -> void:
	print(line)


## 退出前等后台那几行写完，不等的话关游戏时会崩
func _exit_tree() -> void:
	for id: int in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()
