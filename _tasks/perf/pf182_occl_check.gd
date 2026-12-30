extends SceneTree
## PF-182：镜头遮挡走线整格跳过、打过的楼也沿用上次结果，这两处要和逐点现算一模一样。
## 用实房的拆楼包把城市打坏，再随机取几万条「取景中心 → 机位」对照；同一批落点在每次收包、每次补挖前后各问一遍，版本没变答案就不许变。
## 跑法：Godot --headless --path . -s res://_tasks/perf/pf182_occl_check.gd

const View := preload("res://scripts/net_v2/city_view.gd")
const SPOTS := [Vector2(116, 97), Vector2(-401, -505), Vector2(0, 0), Vector2(-45, 27), Vector2(-630, -291), Vector2(41, 297), Vector2(300, -300),
		Vector2(700, 850), Vector2(-940, 100), Vector2(60, 5), Vector2(-120, 60), Vector2(930, 940)]
var city: View
var rng := RandomNumberGenerator.new()
var bad := 0
var lines := 0
var asked := 0
var hits := 0
var us_new := 0
var us_old := 0


func _initialize() -> void:
	_run.call_deferred()


## 改动前的写法：逐点问
func _plain(start: Vector3, soff: Vector3, n: int, margin: float, from: Vector3, own: float, own_solid: bool) -> int:
	var below := city.player.global_position.y + 2.2
	for i in range(1, n + 1):
		var q := start + soff * (float(i) / float(n))
		var h := maxf(city.data.height(q.x, q.z), city.world.solid_h(q.x, q.z, below))
		if h > q.y - margin and not (own_solid and absf(h - own) < 0.01 and Vector2(q.x - from.x, q.z - from.z).length() < 2.0):
			return i
	return 0


func _lines(count: int, tag: String) -> void:
	var was := bad
	for i in count:
		var c: Vector2 = SPOTS[i % SPOTS.size()]
		var at := Vector3(c.x + rng.randf_range(-45, 45), 0, c.y + rng.randf_range(-45, 45))
		var up := rng.randf_range(0.0, 3.0) if i % 3 else rng.randf_range(3.0, 60.0)
		at.y = city.floor_at(at.x, at.z) * (1.0 if i % 5 else 0.0) + up
		city.player.global_position = at
		var from := at + Vector3(0, 1.1, 0)
		var yaw := rng.randf_range(-PI, PI)
		var pitch := rng.randf_range(-1.2, 1.2)
		var to := from + Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * rng.randf_range(1.5, 16.0)
		if i % 11 == 0:
			to.x = from.x
		var start := from + Vector3(0, 0.6, 0)
		var n := clampi(int(from.distance_to(to) / 0.25), 8, 64)
		var own := maxf(city.data.height(from.x, from.z), city.world.solid_h(from.x, from.z, at.y + 2.2))
		var t0 := Time.get_ticks_usec()
		var a: int = city.occl_march(start, to - start, n, 0.15, from, own, own > from.y)
		var t1 := Time.get_ticks_usec()
		var b := _plain(start, to - start, n, 0.15, from, own, own > from.y)
		us_new += t1 - t0
		us_old += Time.get_ticks_usec() - t1
		# 镜头那边先不管脚下那格走一遍，没挡就直接返回
		var c0: int = city.occl_march(start, to - start, n, 0.15, from, 0.0, false)
		lines += 1
		hits += 1 if b > 0 else 0
		if a != b or (c0 == 0 and b != 0):
			bad += 1
			if bad < 10:
				printerr("PF182 遮挡不一致 ", tag, " 新=", a, " 旧=", b, " from=", from, " to=", to)
	print("  ", tag, " 本轮不一致=", bad - was)


var _pts: Array = []
var _was: Array = []


## 版本没变，答案就不许变
func _same(tag: String) -> void:
	if _pts.is_empty():
		for i in 6000:
			var c: Vector2 = SPOTS[i % 3]
			_pts.append(Vector3(c.x + rng.randf_range(-40, 40), rng.randf_range(0.0, 60.0), c.y + rng.randf_range(-40, 40)))
	var now := []
	var kept := 0
	for i in _pts.size():
		var p: Vector3 = _pts[i]
		var rev: int = city.world.occl_rev(p.x, p.z, p.x, p.z)
		var v := [rev, city.world.solid_h(p.x, p.z, p.y), city.world.solid_ceil(p.x, p.z, p.y)]
		asked += 1
		if not _was.is_empty() and rev >= 0 and rev == int(_was[i][0]):
			kept += 1
			if v[1] != _was[i][1] or v[2] != _was[i][2]:
				bad += 1
				if bad < 10:
					printerr("PF182 版本没变答案变了 ", tag, " ", p, " ", _was[i], " → ", v)
		now.append(v)
	_was = now
	print("  ", tag, " 版本没变的=", kept)


func _run() -> void:
	rng.seed = 182
	city = View.new()
	root.add_child(city)
	if not await city.prepare_view():
		printerr("涩谷地图未就绪")
		quit(1)
		return
	var avatar := CharacterBody3D.new()
	root.add_child(avatar)
	avatar.set_script(load("res://scripts/player.gd"))
	city.player = avatar
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://_tasks/net_local/wreck/room_packets.json"))
	city.room_damage_reset(7, 0)
	for i in [0, 1, 2]:
		if not city.room_damage(rows[i], 7):
			bad += 1
			printerr("PF182 拆楼包没收下 ", i)
	var w: Node = city.dk_city.dk
	_same("基线")
	_same("原样再问")
	_lines(6000, "刚收包，洞还没挖")
	w.soft_us = 0
	w.blast_budget_us = 300
	for i in 40:
		w._drain_blasts()
		if i % 8 == 0:
			_same("记账 %d" % i)
	w.blast_budget_us = 1000000
	for i in 128:
		if w.collapses_pending() == 0:
			break
		w._tick_collapse()
	_same("截断完")
	for i in [4, 3, 5]:
		city.room_damage(rows[i], 7)
		_same("增量 %d" % i)
	while w.blasts_pending() > 0:
		w._drain_blasts()
	_same("记账完")
	for i in 30:
		w._process(0.016)
	_same("重排 30 帧")
	w.g.fold_pending(Time.get_ticks_usec() + 1000000)
	_same("合并旧炸点")
	_lines(30000, "打坏以后")
	print("PF182 遮挡 ", "FAIL" if bad else "PASS", " 线=", lines, " 挡住=", hits, " 点=", asked, " 不一致=", bad,
			" 每线 新=%.1f us 旧=%.1f us" % [float(us_new) / lines, float(us_old) / lines])
	avatar.free()
	city.queue_free()
	await process_frame
	quit(1 if bad else 0)
