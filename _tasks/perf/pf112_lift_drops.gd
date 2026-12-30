extends SceneTree
## 退场中掉落表还拿着已离树的节点。旧代码会把失效的全局变换读成原点，
## 因此除了查引擎错误，也用错误位置发出的地形查询判失败，避免仅查进程退出码漏报。

const Restore := preload("res://scripts/boss_kit/bk_restore.gd")
const BURIED := Vector3(8.0, 1.0, 7.0)
const CLEAR := Vector3(11.0, 1.0, 9.0)


class DropList extends Node3D:
	var _pickups: Array = []


class Level extends Node:
	var raid := DropList.new()
	var origin_queries := 0
	var buried_queries := 0
	var clear_queries := 0

	# 旧版读离树节点会回到原点。只埋一个真实对象，抬升后应落到同一水平位置的空面。
	func solid_at(p: Vector3) -> bool:
		if p.is_equal_approx(Vector3.UP * 0.6):
			origin_queries += 1
		elif p.is_equal_approx(BURIED + Vector3.UP * 0.6):
			buried_queries += 1
			return true
		elif p.is_equal_approx(CLEAR + Vector3.UP * 0.6):
			clear_queries += 1
		return false

	func ground(_x: float, _z: float) -> float:
		return 3.0

	func floor_at(_x: float, _z: float, _y := 0.0) -> float:
		return 3.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var level := Level.new()
	root.add_child(level)
	var raid := level.raid
	level.add_child(raid)
	# 父级平移，防止为压掉离树错误把在树内的全局坐标也换成本地坐标。
	raid.position = Vector3(5.0, 0.0, 2.0)
	var detached := Node3D.new()
	raid.add_child(detached)
	for i in 14:
		var drop := Node3D.new()
		detached.add_child(drop)
		drop.position = Vector3(float(i + 1), 2.0, 3.0)
		raid._pickups.append(drop)
	raid.remove_child(detached)
	var invalid := Node3D.new()
	raid._pickups.append(invalid)
	invalid.free()
	raid._pickups.append(null)
	var buried := Node3D.new()
	var clear := Node3D.new()
	raid.add_child(buried)
	raid.add_child(clear)
	buried.global_position = BURIED
	clear.global_position = CLEAR
	raid._pickups.append_array([buried, clear])

	Restore._lift_drops(level)
	var live_ok := level.buried_queries == 1 and level.clear_queries == 1 \
			and buried.global_position.is_equal_approx(Vector3(8.0, 3.05, 7.0)) and clear.global_position.is_equal_approx(CLEAR)
	var ok := live_ok and level.origin_queries == 0 and raid._pickups.size() == 18
	print("PF112 LIFT origin_queries=%d live_ok=%s pickups=%d ok=%s" % [level.origin_queries, live_ok, raid._pickups.size(), ok])
	detached.free()
	level.free()
	quit(0 if ok else 1)
