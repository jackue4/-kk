extends Node
## 录制时的输入闸：隐藏窗口有时会收到用户真实的鼠标 / 键盘（用户同时在别的窗口里玩），一律吞掉；
## 镜头脚本自己发的事件 device = 29，放行。挂在 root 最后（_input 从后往前传，它最先收到）。

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(e: InputEvent) -> void:
	if e.device == 29:
		return
	if e is InputEventKey or e is InputEventMouse or e is InputEventJoypadButton or e is InputEventJoypadMotion \
			or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
