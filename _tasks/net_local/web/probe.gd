extends Node

# 用独立场景验证真实 Web 桥，避免修改主游戏的存档和启动入口。
var net := preload("res://transport.gd").new()
var count := 0
var round_id := 0
var applied_count := 0
var tick := 0
var seen := {}
var ready_ms := 0.0
var first_ms := 0.0
var last_ms := 0.0


func _ready() -> void:
	net.received.connect(_packet)
	if not net.start():
		push_error("联机桥不可用")


func _packet(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
	if kind == "baseline":
		round_id = int(header.recoveryId)
		seen.clear()
		for i in range(0, positions.size(), 4):
			seen[int(positions[i])] = true
		if not seen.has(int(header.selfEntityId)):
			push_error("基线没有自己")
			return
		net.applied.call_deferred(round_id)
	elif kind == "applied":
		applied_count += 1
		ready_ms = header.opened - header.requested
		first_ms = header.first - header.requested
		last_ms = header.last - header.requested
	elif kind == "error":
		push_error(str(header))
	elif kind == "frame":
		for i in range(0, positions.size(), 4):
			seen[int(positions[i])] = true
		tick = int(header.tick)
		count += 1


func _process(_delta: float) -> void:
	var page := JavaScriptBridge.get_interface("Probe")
	if page == null:
		return
	# 由测试页面控制恢复时机，断言旧轮次无法被再次确认。
	if page.call("resync") and net.ready:
		net.resync()
	if page.call("done"):
		net.leave()
		set_process(false)
		page.call("left")
		return
	if net.ready and count > 0:
		page.call("sample", seen.size(), count, tick, applied_count, ready_ms, first_ms, last_ms)
