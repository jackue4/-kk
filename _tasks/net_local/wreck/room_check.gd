extends SceneTree
# 冻结正式房 probe 的原包，确保客户端没有用自身解码逻辑反推答案。
const View := preload("res://scripts/net_v2/city_view.gd")
const City := preload("res://scripts/city/city_dk.gd")
var failed := false


func check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error(why)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := View.new()
	root.add_child(city)
	if not await city.prepare_view():
		push_error("涩谷地图未就绪")
		quit(1)
		return
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://_tasks/net_local/wreck/room_packets.json"))
	city.room_damage_reset(7, 0)
	# 双片历史和实时增量交叉，坏尾项与重复片均不得提前建楼或落地。
	var bad: Dictionary = rows[0].duplicate()
	bad.geometryVersion = "old"
	check(not city.room_damage(bad, 7), "几何版本")
	bad = rows[0].duplicate()
	bad.tick = INF
	check(not city.room_damage(bad, 7), "非有限步")
	check(city.room_damage(rows[0], 7) and not city.room_damage(rows[0], 7), "重复首片")
	check(city.room_damage(rows[1], 7), "增量先到")
	bad = rows[2].duplicate()
	bad.data += "AAAA"
	check(not city.room_damage(bad, 7) and city.dk_city == null, "坏尾片无副作用")
	check(city.room_damage(rows[2], 7), "基线补齐")
	if city.dk_city == null:
		quit(1)
		return
	var w := city.dk_city.dk
	var g := w.g
	var key := Vector4i(499, -51, 1, -64)
	check(int(g.room_blocks.get(key, -1)) == 239, "负坐标受损块")
	check(city.world.cut[1] == -8.0 and city._room_damage.last_seq == 107, "断面先于表现生效")
	check(not w.blast(Vector3(116, 0, 97), 4.0) and not city.dk_city.show.get("o").chain, "禁止本地拆楼连锁")
	# 模拟低档槽满，先跑截断，再挖排队的洞。连锁必须仍来自两次房间增量。
	w.max_falls = 0
	for i in 128:
		if w.collapses_pending() == 0:
			break
		w._tick_collapse()
	check(g.b_cut[1] == -8.0 and w.fall_state(1).is_empty(), "满槽仍截断")
	check(city.room_damage(rows[4], 7) and city._room_damage.last_seq == 107, "后一次连锁等待")
	check(city.room_damage(rows[3], 7) and city._room_damage.last_seq == 118, "两次连锁追平")
	check(city.room_damage(rows[5], 7) and is_equal_approx(city.world.rubble_at(116, 97), 3.45), "落地站面")
	check(is_equal_approx(city.world.rubble_at(116 + city.data.period, 97), 3.45), "环绕站面")
	w.soft_us = 0
	w.blast_budget_us = 1000000
	while w.blasts_pending() > 0:
		w._drain_blasts()
	check(g.op_s.has(City.replay_seed(2112007601, 1)), "首发种子")
	check(g.op_s.has(City.replay_seed(2112007601, 108)) and g.op_s.has(City.replay_seed(2112007601, 113)), "连锁外部种子")
	var ops := g.op_s.size()
	# 同房重连重发三片压缩历史，混入旧轮的消退不得影响本轮。
	city.room_damage_reset(8, 45)
	check(not city.room_damage(rows[6], 8) and not city.room_damage(rows[6], 7), "旧轮隔离")
	for i in [9, 7, 8]:
		check(city.room_damage(rows[i], 8), "重连分片 %d" % i)
	check(city._room_damage.last_seq == 118 and g.op_s.size() == ops and w.blasts_pending() == 0, "重连历史不重复挖洞")
	var clear: Dictionary = rows[6].duplicate()
	clear.recoveryId = 8
	clear.base = 46
	check(city.room_damage(clear, 8) and city.world.rubble_at(116, 97) < -999.0, "无新操作号的消退")
	check(not city.room_damage(clear, 8), "重复消退")
	# 预备表逐字节对照原始逐格过滤。远景和低档近景使用同一份正式房历史。
	var reference := City.DkGrid.new()
	City.DkSrcCity.fill(reference, city.data, City.HALF_M)
	check(g.raster == reference.raster, "分帧栅格和逐格过滤一致")
	for near_view: bool in [false, true]:
		city.dk_city.reset()
		city.room_damage_reset(7, 0)
		check(city.room_damage(rows[2], 7) and city.room_damage(rows[0], 7), "重返地图倒序基线")
		w = city.dk_city.dk
		w._cam = Vector3(116, 15, 97) if near_view else Vector3(-500, 15, -500)
		w.tier = 1
		w.max_falls = 1
		w.anim_dist = 100.0
		check(city.room_damage(rows[1], 7), "重返地图断面")
		for i in 128:
			if w.collapses_pending() == 0:
				break
			w._tick_collapse()
		check(w.fall_state(1).is_empty() != near_view, "按近远选择动画")
		for i in [3, 4, 5]:
			city.room_damage_tick(int(rows[i].tick))
			check(city.room_damage(rows[i], 7), "低档近远追平")
			if near_view and i == 3:
				w._tick_falls(0.01)
				check(is_equal_approx(float(w.fall_state(1).get("t", -1)), 1.25), "按绝对步恢复下落")
		check(city.world.cut[1] == -8.0 and city._room_damage.last_seq == 118 and is_equal_approx(city.floor_at(116, 97), 3.45), "低档近远断面、连锁和站面一致")
	print("PF40 ", "FAIL" if failed else "PASS", " seq=", city._room_damage.last_seq, " ops=", ops, " cut=", city.world.cut[1])
	city.queue_free()
	await process_frame
	quit(1 if failed else 0)
