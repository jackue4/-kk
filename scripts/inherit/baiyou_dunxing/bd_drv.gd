extends Node3D
## 白幽遁形（2026-12-02）的「每帧回调」小节点：挂在 Vfx.root 下，每帧调 fn(self, dt, t)，返回 false 就自己释放。
## 雾团的长大 / 淡掉、吞魂的雾绕人、魂火飞回、雾影散开都靠它跑（lambda 里只攥 weakref，过期的自己收手）。故意不写 class_name。

var fn: Callable
var t := 0.0
var life := 30.0      # 兜底：最多跑这么久


func _process(dt: float) -> void:
	t += dt
	if not fn.is_valid() or t > life:
		queue_free()
		return
	if not bool(fn.call(self, dt, t)):
		queue_free()
