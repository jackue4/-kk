extends Node
## 传承线：把镜头程序的机位在「技能脚本 / 驭龙控制器之后、CameraRig 之前」再写一遍。
## 驭龙（dragon_rider，优先级 10）和龙息的肩后机位每帧都写 cine_xf，会盖掉基类在帧头写的机位；要用外部机位拍它们时靠这个节点压回来。

var fn := Callable()

func _ready() -> void:
	process_priority = 15
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_dt: float) -> void:
	if fn.is_valid():
		fn.call()
