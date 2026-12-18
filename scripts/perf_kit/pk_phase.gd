extends Node
## 主线程一帧花在哪几段（2026-12-11 PK-01，网页上没有性能分析器，靠这个）：
##   phys 物理步　proc 所有节点的 _process　tween 计时器 + 补间 + 延迟调用　draw 渲染提交（3D + 界面）　rest 其余（等显卡 / 浏览器 / 音频）
## 用法：`var ph := Phase.new(); tree.root.add_child(ph)`，完了 `ph.result()` → {段: {avg, p95, max}}（毫秒）。涩谷压测自动带。
## 故意不写 class_name：用 preload 引用。

var _tail: Tail
var _t := {"fr": 0, "ps": 0, "pe": 0, "pre": 0, "post": 0, "phys": 0, "phys0": 0}
var rows := {"phys": PackedFloat32Array(), "proc": PackedFloat32Array(), "tween": PackedFloat32Array(), "draw": PackedFloat32Array(), "rest": PackedFloat32Array()}


class Tail extends Node:
	var o: Node

	func _process(_dt: float) -> void:
		(o.get("_t") as Dictionary)["pe"] = Time.get_ticks_usec()

	func _physics_process(_dt: float) -> void:
		var t: Dictionary = o.get("_t")
		t["phys"] = int(t["phys"]) + Time.get_ticks_usec() - int(t["phys0"])


func _ready() -> void:
	process_priority = -1073741824
	process_physics_priority = -1073741824
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tail = Tail.new()
	_tail.o = self
	_tail.process_priority = 1073741824
	_tail.process_physics_priority = 1073741824
	_tail.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_tail)
	RenderingServer.frame_pre_draw.connect(_pre)
	RenderingServer.frame_post_draw.connect(_post)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_pre)
	RenderingServer.frame_post_draw.disconnect(_post)


func _physics_process(_dt: float) -> void:
	_t["phys0"] = Time.get_ticks_usec()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if int(_t["post"]) > 0:
		rows["rest"].append(float(now - int(_t["post"]) - int(_t["phys"])) / 1000.0)
		rows["phys"].append(float(int(_t["phys"])) / 1000.0)
	_t["phys"] = 0
	_t["ps"] = now


func _pre() -> void:
	_t["pre"] = Time.get_ticks_usec()


func _post() -> void:
	var now := Time.get_ticks_usec()
	if int(_t["ps"]) > 0 and int(_t["pe"]) >= int(_t["ps"]):
		rows["proc"].append(float(int(_t["pe"]) - int(_t["ps"])) / 1000.0)
		rows["tween"].append(float(int(_t["pre"]) - int(_t["pe"])) / 1000.0)
		rows["draw"].append(float(now - int(_t["pre"])) / 1000.0)
	_t["post"] = now


func result() -> Dictionary:
	var o := {}
	for k: String in rows:
		var a: PackedFloat32Array = (rows[k] as PackedFloat32Array).duplicate()
		if a.is_empty():
			continue
		var s := 0.0
		for v in a:
			s += v
		a.sort()
		o[k] = {"avg": snappedf(s / float(a.size()), 0.01), "p95": snappedf(a[int(float(a.size() - 1) * 0.95)], 0.1), "max": snappedf(a[a.size() - 1], 0.1)}
	return o
