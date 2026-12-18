extends SceneTree

# 同名用户只能按匿名号认本人，远端榜单不能合并本机旧档或陪跑名单。
func _initialize() -> void:
	var hub := Node.new()
	hub.set_meta("server_room", true)
	hub.set_meta("room_presence", {"self": "b", "list": [
		{"id": "a", "name": "同名", "power": 500, "lv": 2, "online": false},
		{"id": "b", "name": "同名", "power": 400, "lv": 1, "online": true}]})
	var rows: Array = load("res://scripts/academy/ac_data.gd").ranking(hub)
	assert(rows.size() == 2 and rows[1].me and not rows[0].me and not rows[0].online)
	var clock = load("res://scripts/world/world_clock.gd")
	clock.sync_room(12000)
	assert(clock.now() >= 12 and clock.now() < 13)
	hub.free()
	print("PF42C1 PASS")
	quit()
