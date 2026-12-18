extends VBoxContainer
## GM「画风」页：三渲二调参（scripts/cel/cel_tuner.gd，原来的 F9 面板）。档位和场景描线在「画面」页也有。故意不写 class_name。

var _tuner: CanvasLayer


static func _cel(host: Node) -> Node:
	return preload("res://_tasks/bigmap/map_quality.gd").cel_node(host)


static func can(host: Node, _level: Node) -> bool:
	return _cel(host) != null


func setup(p: Node) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var host: Node = p.get("_host")
	_tuner = (load("res://scripts/cel/cel_tuner.gd") as GDScript).new()
	_tuner.set("cm", _cel(host))
	_tuner.set("font", host.get("font"))
	_tuner.set("into", self)
	add_child(_tuner)
	sync()


func sync() -> void:
	_tuner.call("_sync_all")
