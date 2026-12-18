extends SceneTree
## 实际俯冲曾在落地一帧后跌穿楼顶。用同一格验证本机特效不改联机碰撞，不依赖随机出生点。

const Tower := preload("res://scripts/tokyo_tower/tt_level.gd")
const Fx := preload("res://scripts/vfx.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var level := Tower.new()
	level.room_candidate = true
	root.add_child(level)
	# 正式场景挂好特效根后才会触发真实爆破回调；缺根会使错误路径也返回没命中。
	Fx.root = level
	level.activate_view(null, null)
	var contact := Vector3(-351.21695, 32.98, 210.72855)
	var height: float = level._fl(contact.x, contact.z, contact.y)
	contact.y = height
	var ready := Fx.terrain_hook.is_valid() and is_instance_valid(preload("res://scripts/destruct.gd").fx())
	var started := Fx.quake(contact, 5.1)
	var trench := level.dx_city_trench(contact - Vector3.RIGHT * 3.0, contact + Vector3.RIGHT * 3.0, 4.0, 1.0)
	for i in 20:
		await physics_frame
	var after: float = level._fl(contact.x, contact.z, contact.y)
	var local := level.has_node("TtBoss") or level.has_node("TokyoRaid")
	var touched := is_instance_valid(level.dk) and bool(level.dk.call("touched", contact.x, contact.z))
	var ok := ready and not trench and is_instance_valid(level.dk) and height > level.data.height(contact.x, contact.z) + 1.0 and is_equal_approx(height, after) and not started and not touched and not local
	print("PF42A4 ROOF ", "PASS" if ok else "FAIL", " height=", height, " after=", after, " blast=", started, " touched=", touched, " local=", local)
	level.queue_free()
	await process_frame
	quit(0 if ok else 1)
