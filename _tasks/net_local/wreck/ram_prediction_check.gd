extends SceneTree
## 固定真实涩谷 20 号楼，60 帧飞行、每三帧一笔上行，九帧后交付原确认和楼况，模拟 150 毫秒往返。
const View := preload("res://scripts/net_v2/city_view.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const Tune := preload("res://scripts/flight/fl_tune.gd")
const START := Vector3(98.0, 19.0, -139.5)
const STEP := Vector3(3.0, 0.0, 0.0)
const DT := 1.0 / 60.0
# 由 DamageRoom("ram") 的 ramPath（8 档、每步 9 米、+X）和 packets 生成，确认须经过正式解码器。
const PACKETS := {
	0: [0, 0, ""],
	3: [0, 5, "AQEAAAB3GOYDweT0AfwIfwAABAIAAAAUAA8B7voEAwAAABQADwLuCwQEAAAAFAAPAu+qBAUAAAAUABAC7ts="],
	4: [3, 10, "AQYAAADuGeYDweT0AfwIfwAABAcAAAAUABAB7vsECAAAABQAEALuJAQJAAAAFAAQAu+/BAoAAAAUABEC7uo="],
	5: [4, 14, "AQsAAABlG+YDweT0AfwIfwAABAwAAAAUABEC7hUEDQAAABQAEQLvvwUOAAAAFAACBw4AAAAUAAIFAAAAMQAAAPwI1IB+8Q=="],
}


class Pilot extends Player:
	func _ready() -> void:
		# 仅隔离真实角色的自动驱动，保留飞行控制器和身体尺寸。
		process_mode = Node.PROCESS_MODE_DISABLED
		flight = FlCtl.new()
		flight.player = self
		add_child(flight)


class Outbox extends RefCounted:
	var samples := {}
	func stage_motion(_round: int, serial: int, pos: Vector3, _mode: int) -> bool:
		samples[serial] = pos
		return true


var city := View.new()
var pilot := Pilot.new()
var camera := CameraRig.new()
var motion := Motion.new()
var link := Outbox.new()
var failed := false


func check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error(why)


func packet(tick: int) -> Dictionary:
	var row: Array = PACKETS[tick]
	# 预测回放必须与当前伤害基线匹配，避免过期常量在撞楼前中止。
	const Versions := preload("res://scripts/net_v2/map_geometry_versions.gd")
	return {"recoveryId": 7, "mapVersion": Versions.CITY_MAP, "geometryVersion": Versions.CITY_GEOMETRY,
		"roomSeed": 1241455715, "base": 0, "tick": tick, "previous": row[0], "full": tick == 0,
		"part": 0, "count": 1, "lastSeq": row[1], "data": row[2]}


func setup() -> void:
	city.room_damage_reset(7, 0)
	check(city.room_damage(packet(0), 7), "空基线")
	pilot.realm_idx = 8
	pilot.realm = {"speed": 180.0}
	pilot.flight._spd = 180.0
	pilot.velocity = Vector3.RIGHT * 180.0
	pilot.mp = pilot.mp_max()
	pilot.st = Player.St.FLY
	pilot.global_position = START
	city._last = START
	motion.baseline(7, true, 0)
	motion.set_enabled(true)
	link.samples.clear()


func fly(n: int) -> void:
	pilot.global_position += STEP
	city._constrain(DT)
	city._physics_process(DT)
	if n % 3 == 0:
		motion.step(DT * 3.0, link, pilot)


func ack(seq: int, position: Vector3) -> void:
	motion.frame({"recoveryId": 7, "sentMotion": {"sample": seq, "inputSeq": seq}, "lastProcessedInputSeq": seq},
		position, pilot, camera, city)


func check_low_mana() -> void:
	# H-10b 按剩余灵力决定下一洞资格，等于整次消耗时不能多开，零头也不能被抹掉。
	var cost := pilot.mp_max() * Tune.MP_RAM
	var tiny := 0.000001
	var pools: Array[float] = [0.0, tiny, cost - tiny, cost, cost + tiny, 2.0 * cost, 2.0 * cost + tiny]
	var allowed: Array[int] = [0, 1, 1, 1, 2, 2, 3]
	for i in pools.size():
		setup()
		pilot.mp = pools[i]
		# 全程不发确认，前几帧的临时洞仍须占用额度，预测层不能自行扣蓝或写真实楼况。
		for n in range(1, 17):
			fly(n)
		check(city._ram.holes.size() == allowed[i], "在途余蓝 %d 预期 %d 洞，实际 %d" % [i, allowed[i], city._ram.holes.size()])
		check(pilot.mp == pools[i] and city.dk_city.g.op_c.is_empty(), "在途预测写入蓝量或楼况 %d" % i)
	# 合并成一个长物理步，防止只在每帧开始核对一次余量，让同帧第二、三洞越过门槛。
	for i in [3, 4]:
		setup()
		pilot.mp = pools[i]
		for n in range(1, 8):
			fly(n)
		var prior := pilot.global_position
		pilot.global_position += STEP * 9.0
		city._ram.probe(city, pilot, prior, 9.0 * DT)
		check(city._ram.holes.size() == allowed[i] and pilot.mp == pools[i], "同帧余蓝 %d" % i)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 这里不启动相机的 _ready，须手动建立所有权才能在释放测试相机时回收独立的 Camera3D。
	camera.add_child(camera.cam)
	root.add_child(city)
	root.add_child(pilot)
	city.player = pilot
	city._floor = StaticBody3D.new()
	city.add_child(city._floor)
	if not await city.prepare_view():
		camera.free()
		quit(1)
		return
	# 段位、速度、蓝量和瞬身任一不符都不应生成预览，墙前仍由原挡墙截停。
	for mode in 4:
		setup()
		match mode:
			0: pilot.realm_idx = 1
			1: pilot.flight._spd = 12.0
			2: pilot.mp = 0.0
			3: pilot._dash_left = 2.0
		for n in range(1, 10):
			fly(n)
		check(city._ram.holes.is_empty() and city.dk_city == null and pilot.position.x < 123.0, "资格 %d" % mode)
		pilot._dash_left = 0.0
	setup()
	var start := Time.get_ticks_usec()
	for n in range(1, 10):
		fly(n)
	var first := Time.get_ticks_usec() - start
	if city.dk_city == null or city._ram.holes.is_empty():
		printerr("PF59B8 未出现首个预测洞 ", pilot.position)
		camera.free()
		quit(1)
		return
	var w := city.dk_city.dk
	var g := w.g
	var wall := Vector3(123.5, 19.95, -139.5)
	w._ram_draw(Time.get_ticks_usec() + 1000000)
	w.render.flush()
	check(not w._ram_restore.is_empty() and not w._ram_tiles.is_empty(), "预览未替换可见面")
	check(city.world.solid_at(wall) and not g.ram_local, "非导航查询不得借洞")
	check(g.op_c.is_empty() and g.mat.is_empty() and g.lat.is_empty() and g.b_lost.is_empty() and w.shown.is_empty(), "预测污染楼况")
	check(not city.room_ram_ack(8, pilot.position, START) and not city._ram.holes.is_empty(), "跨轮拒绝")
	# 本人处理结果为墙前旧坐标，必须立即撤回，迟到的旧预测也不得重复扣位移。
	var safe: Vector3 = link.samples[2]
	ack(3, safe)
	ack(3, safe)
	check(pilot.position == safe and pilot.velocity == Vector3.ZERO and city._ram.holes.is_empty(), "拒绝后退回原位")
	check(g.ram_cells.is_empty() and w._ram_restore.is_empty() and w._ram_tiles.is_empty() and w.render.chunk_q.is_empty() \
			and city.world.solid_at(wall) and g.op_c.is_empty(), "拒绝后无假洞或临时面")
	setup()
	for n in range(1, 10):
		fly(n)
	var back := city._ram.fallback
	city._constrain(0.7)
	check(city._ram.holes.is_empty() and pilot.position == back, "包丢失超时回退")
	setup()
	for n in range(1, 10):
		fly(n)
	city.room_damage_reset(8, 0)
	check(g.ram_cells.is_empty() and not city.room_damage(packet(3), 7), "重连清空临时表面")
	# 前探开洞后转身，未穿过的洞到期只撤面，不应把人拉回接触点。
	setup()
	for n in range(1, 9):
		fly(n)
	check(not city._ram.holes.is_empty(), "提前量")
	pilot.position.x -= 3.0
	pilot.velocity = Vector3.LEFT * 180.0
	city._constrain(DT)
	var turn := pilot.position
	city._constrain(0.7)
	check(city._ram.holes.is_empty() and pilot.position == turn, "转身后不回拉")
	check_low_mana()
	# 连续九帧无任何楼况也须飞过正面。之后交替先交付个人回执或先补齐原始爆点。
	setup()
	var mana := pilot.mp
	var times: Array[int] = []
	for n in range(1, 25):
		start = Time.get_ticks_usec()
		fly(n)
		times.append(Time.get_ticks_usec() - start)
		check(pilot.position.distance_to(START + STEP * n) < 0.01, "第 %d 帧撞停 %s" % [n, pilot.position])
		if n % 3 == 0 and n > 9:
			var seq := n / 3 - 3
			if seq == 4:
				check(city.room_damage(packet(seq), 7), "楼况先于本人确认")
				check(not city._ram.holes.is_empty(), "附近爆点不替代本人确认")
			ack(seq, link.samples[seq])
			if PACKETS.has(seq) and seq != 4:
				check(city.room_damage(packet(seq), 7), "正式楼况 %d" % seq)
		w._process(DT)
	for i in 12:
		w._process(DT)
		city._ram.advance(city, DT)
	check(city._ram.holes.is_empty() and g.ram_cells.is_empty() and g.op_c.size() == 3, "三洞移交权威")
	check(not city.world.solid_at(wall) and pilot.mp == mana and city._room_damage.last_seq == 14, "真洞和蓝量")
	check(not city.room_damage(packet(5), 7) and g.op_c.size() == 3, "迟到重复确认")
	# 同一格已授权的真实表面不随新预览的撤销一起消失。
	for i in 32:
		if w.backlog() == 0:
			break
		w._process(DT)
	var committed := w.render.chunk_q.duplicate(true)
	var confirmed_cols := w._cols.duplicate()
	w.ram_preview([Vector4(125.0, 18.0, -139.5, 4.0)])
	w._ram_draw(Time.get_ticks_usec() + 1000000)
	w.ram_preview([])
	check(w.render.chunk_q == committed and w._cols == confirmed_cols and g.op_c.size() == 3, "重叠回撤保留真实楼况")
	times.sort()
	print("PF59B8 ", "FAIL" if failed else "PASS", " RTT=150ms x=", pilot.position.x, " ops=", g.op_c.size(),
		" H10b=7+2 first9_us=", first, " p50/p95/max_us=", [times[11], times[22], times[23]])
	camera.free()
	city.queue_free()
	pilot.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
