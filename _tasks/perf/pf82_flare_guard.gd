extends SceneTree
## godot --path 游戏源码 --rendering-method gl_compatibility -s res://_tasks/perf/pf82_flare_guard.gd
## 避免只核对节点数量却没真的画到。借用正式光晕、贴图和材质，在第一帧绘制信号上计次。
const Warm := preload("res://scripts/warmup.gd")
const CityEnv := preload("res://scripts/city/city_level_env.gd")
var errors := 0


class TestUI extends Node:
	var _fade := ColorRect.new()


class Room extends Node:
	var level := CityEnv.new()
	var level_ui := TestUI.new()
	var _room_round := 12
	var _room_state := "ready"
	var _room_warming := true
	var _switching := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, part: String) -> void:
	if not ok:
		push_error("PF82 FLARE " + part)
		errors += 1


func _run() -> void:
	var host := Room.new()
	root.add_child(host)
	host.add_child(host.level)
	host.add_child(host.level_ui)
	host.level_ui.add_child(host.level_ui._fade)
	host.level_ui._fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = -50
	host.add_child(layer)
	var flare := CityEnv._Flare.new()
	flare.visible = false
	host.level._flare = flare
	host.level.add_child(flare)
	var blend := flare.material
	await process_frame
	# 每一种退出都在同一个真实控件上检查，避免清空容器后才发现过期批次留下的样本。
	var base := Warm.pf82_base
	Warm.pf82_base = true
	Warm._room_flare_sample(host, host.level, 12, layer)
	Warm.pf82_base = false
	Warm._room_flare_sample(host, host.level, 11, layer)
	host._room_warming = false
	Warm._room_flare_sample(host, host.level, 12, layer)
	host._room_warming = true
	host.level_ui._fade.color.a = 0.4
	Warm._room_flare_sample(host, host.level, 12, layer)
	host.level_ui._fade.color.a = 1.0
	_check(layer.get_child_count() == 0, "基线、换轮、停止预热、遮幕不完整时不试画")
	Warm._room_flare_sample(host, host.level, 12, layer)
	var sample := layer.get_child(0) as Warm._RoomFlareSample if layer.get_child_count() == 1 else null
	_check(is_instance_valid(sample) and sample.material == blend and sample.glow == flare._glow, "只借用真实贴图和材料")
	var drawn := [0]
	if is_instance_valid(sample):
		sample.draw.connect(func() -> void: drawn[0] += 1)
	await process_frame
	host._room_round += 1
	await process_frame
	_check(drawn[0] == 1 and not is_instance_valid(sample) and layer.get_child_count() == 0, "只画一次且换轮无残留")
	_check(flare.material == blend and not flare.visible and flare.k == 0.0 and flare.sun_px == Vector2.ZERO, "真实光晕不受影响")
	Warm.pf82_base = base
	host.queue_free()
	await process_frame
	print("PF82 FLARE draws=%d errors=%d" % [drawn[0], errors])
	quit(1 if errors else 0)
