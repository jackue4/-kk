extends "res://_tasks/promo/shots/f_lib.gd"
## 灵阶传承实机演示：试剑台开传承，普通四招、觉醒、觉醒三招、终结各放一遍。


func boot() -> void:
	lib_init()
	cam_force = false
	set_realm(4)
	await goto_test_hall()
	await wait(1.2)
	var origin: Vector3 = P.global_position
	var fwd := Vector3(0, 0, -1)
	for i in 3:
		var side := (float(i) - 1.0) * 2.4
		spawn_dummy(on_floor(origin + fwd * (6.5 + float(i) * 0.4) + Vector3(side, 0, 0), 0.0), false, true)
	say("hall dummies=%d" % dummies.size())


func play_one(id: String, clip_name: String) -> void:
	if dummies.is_empty():
		say("FAIL no dummy " + id)
		return
	clip(clip_name)
	inh_set(id, 30, 4)
	dummies_reset()
	var target: Node3D = dummies[1] if dummies.size() > 1 else dummies[0]
	park(target, 7.0, Vector3(0, 0, -1), 0.6)
	await wait(0.2)
	air_on()
	to_idle()
	var ate := eat()
	say("%s eat=%s kit=%s eq=%s block=%s" % [id, str(ate), str(P.kit.name), str(P.fruit.call("equipped_id")), str(P.fruit.call("lv_block"))])
	await wait_until(func() -> bool: return not cine_busy(), 6.5)
	await wait(0.45)
	for slot in 4:
		await _cast(target, slot, 3.0)
	var aw := awaken()
	say("%s awaken=%s" % [id, str(aw)])
	await wait_until(func() -> bool: return not cine_busy(), 5.5)
	await wait(0.4)
	for slot in 3:
		await _cast(target, slot, 3.0)
	keep_awake = false
	keep_fruit = false
	if P.air != null:
		P.air.awake_t = 12.0
	P.fruit.set("fruit_t", 12.0)
	await _cast(target, 3, 4.4)
	if bool(P.fruit.get("active")):
		P.fruit.call("end", "reset")
	await wait(0.35)
	say("%s done" % id)


func _cast(target: Node3D, slot: int, after: float) -> void:
	cds_clear()
	dummies_reset()
	park(target, 7.0, Vector3(0, 0, -1), 0.6)
	skill(slot)
	await wait(0.6)
	skill_up(slot)
	await wait_move_done(after)
	await wait(0.25)
