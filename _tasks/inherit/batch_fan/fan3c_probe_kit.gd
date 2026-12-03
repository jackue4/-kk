extends "res://scripts/inherit/kit_inherit.gd"
## 凡阶 3C 接口自检用的假传承 kit（2026-12-02，_tasks/inherit/batch_fan/fan3c_selftest.gd 挂上去）：
## 每个钩子按外面设的开关返回，同时记次数，给自检断言。不进名录、不进包。

var drive: Variant = null          # drive_move 返回什么（null = 照常）
var drive_n := 0
var last_want := Vector3.ZERO
var jump_consume := false
var jump_n := 0
var blink_consume := false
var blink_n := 0
var cam: Dictionary = {}
var btn_text_map: Dictionary = {}
var btn_act_map: Dictionary = {}
var bits := 0


func drive_move(_dt: float, want: Vector3) -> Variant:
	last_want = want
	if drive != null:
		drive_n += 1
	return drive


func jump_press() -> bool:
	jump_n += 1
	return jump_consume


func blink_press() -> bool:
	blink_n += 1
	return blink_consume


func cam_req() -> Dictionary:
	return cam


func btn_text(id: String) -> String:
	return str(btn_text_map.get(id, ""))


func btn_act(id: String) -> String:
	return str(btn_act_map.get(id, ""))


func net_bits() -> int:
	return bits
