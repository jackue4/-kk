extends SceneTree
## 离线只跑学院原有的跃迁判断，固定距离输入，避免真实玩家、网络和关卡下载把重复触发掩盖掉。
## godot --headless --path 游戏源码 -s res://_tasks/perf/pf108_flight.gd

const Account := preload("res://scripts/raid_profile.gd")
const Planets := preload("res://scripts/hub_planets.gd")
const Academy := preload("res://scripts/academy/ac_planets.gd")


# 正式在房检查不读本地存档。这里只提供空信号，不连接房间或发送请求。
class SilentSource extends RefCounted:
	@warning_ignore("unused_signal")
	signal received(kind: String, data: Dictionary, positions: PackedFloat32Array)


class Pilot extends Player:
	func _ready() -> void:
		pass


class Hall extends Node:
	var meditating := false
	var _ret_gate := 0
	var cam: CameraRig
	var accept := true
	var calls: Array[String] = []

	func _busy() -> bool:
		return false

	func enter_from_sky(id: String) -> bool:
		calls.append(id)
		return accept


class Tunnel extends Node3D:
	var active := false
	var opens := 0

	func busy() -> bool:
		return active

	func open(_direction: Vector3, _color: Color) -> void:
		active = true
		opens += 1

	func abort() -> void:
		active = false


var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		errors.append(why)


func _run() -> void:
	Account.bind_remote(SilentSource.new())
	var hall := Hall.new()
	var tunnel := Tunnel.new()
	var pilot := Pilot.new()
	pilot.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(pilot)
	var planets := Academy.new()
	planets.hub = hall
	planets.main = hall
	planets.jump = tunnel
	planets.player = pilot
	var title := Label3D.new()
	planets._labels.append(title)
	var city := Planets.index_of("city")
	var sf := Planets.index_of("sfgate")
	var edge := Planets.JUMP_D
	planets._jump_tick(city, edge)
	_check(tunnel.active and hall.calls == ["city"] and not title.visible, "边界首次进入未受理")
	# 失败与取消最终都中止隧道，角色仍在原圈。故意连续观察，排除只推迟一帧或短暂冷却。
	tunnel.abort()
	for i in 360:
		planets._jump_tick(city, edge if i % 2 == 0 else 162.5)
	_check(hall.calls.size() == 1 and tunnel.opens == 1 and title.visible, "圈内重入或星球名未恢复")
	planets._jump_tick(city, edge + 0.01)
	_check(hall.calls.size() == 1, "出圈时误触")
	planets._jump_tick(city, edge)
	_check(hall.calls == ["city", "city"] and tunnel.active, "原圈再次进入失效")
	tunnel.abort()
	planets._jump_tick(sf, edge)
	_check(hall.calls == ["city", "city", "sfgate"] and tunnel.active, "旧圈阻塞另一颗星球")
	tunnel.abort()
	planets._jump_tick(sf, edge - 1.0)
	_check(hall.calls.size() == 3 and not tunnel.active, "换星后仍会自动重入")
	# 成功离厅应清掉旧记录。新一轮的同步拒绝没有受理，下一帧仍须允许重新判断。
	planets.on_hub_active(false)
	hall.accept = false
	planets._jump_tick(sf, edge)
	_check(hall.calls.size() == 4 and not tunnel.active and title.visible, "离厅未复位或同步拒绝未撤场")
	hall.accept = true
	planets._jump_tick(sf, edge)
	_check(hall.calls.size() == 5 and tunnel.opens == 5 and tunnel.active, "同步拒绝错误地锁住星球")
	print("PF108_FLIGHT ", JSON.stringify({"ok": errors.is_empty(), "calls": hall.calls, "errors": errors}))
	planets.free()
	title.free()
	tunnel.free()
	hall.free()
	pilot.free()
	Account.unbind_remote()
	quit(0 if errors.is_empty() else 1)
