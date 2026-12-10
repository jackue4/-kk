extends Node
## 涩谷 Boss 战的试玩 / 自检入口：scripts/city_boss/boss_test.tscn（= 主场景 + 这个节点）。**不改 main.gd 的启动流程**：
## 正常开机到主城后，这里调 main._enter_level("city") 走正式入口进涩谷（导演由 main 的钩子挂上，6 秒后开打）。
##   `Godot --path . res://scripts/city_boss/boss_test.tscn -- --max-lv`            直接进涩谷打 Boss（大乘 99 的测试存档）
##   `... -- --max-lv --cb-test[=all|die|moves]`                                     自检（cb_selftest.gd），拍 _shots/preview/cb_*.jpg、打印 [cb-test] 后退出
## 故意不写 class_name。

var m: Node


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	m.call("_enter_level", "city")
