extends SceneTree

# 两端独立消费同一时钟，回退与本地命中均不得变更结果。
func _initialize() -> void:
	var a = load("res://scripts/city_boss/cb_event.gd").new()
	var b = load("res://scripts/city_boss/cb_event.gd").new()
	var boss = load("res://scripts/city_boss/cb_boss.gd").new()
	var warn := {"tick": 600, "phase": "WARN", "endsAt": 90000}
	for ev in [a, b]:
		ev.room_mirror = true
		assert(ev.room_apply(warn) and ev.left() == 60.0)
		ev._process(120.0)
		assert(ev.room_apply({"tick": 1801, "phase": "OPEN", "endsAt": 270000, "director": "INTRO"}))
		assert(not ev.room_apply(warn))
	assert(a.phase == b.phase and a.left() == b.left())
	boss.room_mirror = true
	boss.hp = 100
	boss._process(5.0)
	boss.net_damage("core", 90.0, 90.0)
	assert(boss.part_hit(null, {"dmg": 1000}, null) == -1 and boss.hp == 100)
	a.free()
	b.free()
	boss.free()
	print("PF38 PASS")
	quit()
