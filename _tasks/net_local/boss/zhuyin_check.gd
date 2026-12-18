extends SceneTree
## 烛阴镜像回放自检。读 zhuyin_sample.mjs 导出的真实服务端快照，逐包比对。
## 必须带 --fixed-fps 20，一帧就是服务端一步：
##   godot --headless --fixed-fps 20 --path 游戏源码 -s res://_tasks/net_local/boss/zhuyin_check.gd -- --sample=<样本目录>
## 几何预警（cues）服务端还没下发，最后一项用手写数据，只证明客户端接口，不代表联通。

const View := preload("res://scripts/net_v2/zhuyin_view.gd")
const Combat := preload("res://scripts/combat.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const TbFx := preload("res://scripts/tt_boss/tb_fx.gd")
const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")
const STEP := 0.05

var fails := 0
var drift := {}               # 动作 → [显示位置离服务端同一步最远多少米, 连续超过 5 米的最长步数]
var offs := []
var run := 0


class Quiet extends Player:
	func _ready() -> void:
		pass

	func _process(_dt: float) -> void:
		pass

	func _physics_process(_dt: float) -> void:
		pass


class World extends Node3D:
	var player: Player
	var cam: CameraRig = null
	var font: Font = null
	var mobile := true
	var env: Environment = null
	var cel := {"shadow": Color.BLACK, "lit": Color.WHITE, "haze": Color.GRAY}
	var net: Node = null
	var data: Variant = null
	var sun: Variant = null
	var tower_pos := Vector3.ZERO
	var tb_cut_y := INF
	var tb_solids := []
	var touched := []             # 本地碰了哪些拆楼 / 复原入口，必须一直为空

	func ground(_x: float, _z: float) -> float:
		return tower_pos.y

	func solid_at(_p: Vector3) -> bool:
		return false

	func tower_half(_y: float) -> float:
		return 24.0

	func spawn_point() -> Vector3:
		return tower_pos

	func dk_ring() -> Array:
		return [{"i": 0, "alive": true, "x0": tower_pos.x + 100.0, "x1": tower_pos.x + 130.0, "z0": tower_pos.z - 15.0, "z1": tower_pos.z + 15.0}]

	func dk_flatten(_i: int, _dir: Vector3) -> void:
		touched.append("flatten")

	func dk_reset() -> void:
		touched.append("reset")

	func dk_ember(_col: Color, _k: float) -> void:
		pass

	func dx_city_blast(_p: Vector3, _r: float, _power: float, _dir: Vector3, _opts := {}) -> bool:
		touched.append("blast")
		return false

	func dx_city_trench(_a: Vector3, _b: Vector3, _w: float, _power: float) -> bool:
		touched.append("trench")
		return false


# 楼况接收器的替身，只提供换代号。
class City extends Node:
	var _generation := 3

	func room_publish(_batch: Dictionary) -> bool:
		return true


func check(ok: bool, why: String) -> void:
	if not ok:
		fails += 1
		if fails <= 40:
			push_error(why)


func _initialize() -> void:
	_run.call_deferred()


func _read(dir: String, name: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(name + ".json")))
	return v if v is Dictionary else {}


func _world(meta: Dictionary) -> World:
	var w := World.new()
	var foot: Dictionary = meta.tower.foot
	w.tower_pos = Vector3(foot.x, foot.y, foot.z)
	w.font = ThemeDB.fallback_font
	var tower := Node3D.new()
	tower.name = "TokyoTower"
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = StandardMaterial3D.new()
	tower.add_child(mesh)
	w.add_child(tower)
	w.player = Quiet.new()
	w.add_child(w.player)
	root.add_child(w)
	w.player.global_position = w.tower_pos + Vector3(45.0, 0.0, 0.0)
	var view := View.new()
	view.name = "View"
	view.level = w
	w.add_child(view)
	return w


func _view(w: World) -> View:
	return w.get_node("View") as View


func _frames(n: int) -> void:
	for i in n:
		Combat.tick(STEP)
		await process_frame


# 每收下一包就和原样本比。now 是服务端真实的当前步，动作钟和它比，不和迟到包的步号比。
# slack 是最近各个两秒窗里最快一包耽搁的秒数，客户端不可能比它更早知道。
func _same(w: World, p: Dictionary, tag: String, now: int, slack := 0.0) -> void:
	var view := _view(w)
	var line: Dictionary = p.timeline
	var tick := int(line.tick)
	var at := "%s 步 %d " % [tag, tick]
	var clock: Node = view.stage.event
	check(int(clock.phase) == ["IDLE", "WARN", "OPEN", "COOL"].find(line.phase), at + "降临阶段")
	if line.phase in ["WARN", "OPEN"]:
		check(absf(float(clock.left()) - maxf(0.0, float(line.endsAt) * 0.001 - tick * STEP)) < 0.01, at + "倒计时")
	if not p.has("dragon") or line.director == "OUT":
		check(view.body == null, at + "没有龙却留着模型")
		return
	var d: Dictionary = p.dragon
	if view.body == null:
		check(d.state == "dead", at + "模型没建")
		return
	var b: Node3D = view.body
	var act := str(d.get("action", ""))
	var late := maxf((now - float(d.started)) * STEP - (0.05 if d.state == "rise" else 0.0), 0.0)
	check(b.rm_mode == d.state and b.rm_serial == int(d.serial), at + "动作段 %s/%d" % [b.rm_mode, b.rm_serial])
	check(int(b.phase) == int(d.phase), at + "阶段")
	check(is_equal_approx(b.hp, float(d.hp)) and is_equal_approx(b.max_hp, float(d.maxHp)), at + "血量")
	check(b.tower_cut == d.towerCut and is_finite(w.tb_cut_y) == d.towerCut, at + "断塔")
	if b.rm_timed:
		check(b.rm_action == act, at + "招式")
		var gap: float = b._t - b.rm_mark - late
		check(gap < 0.06 and gap > -0.06 - slack, at + "动作时刻差 %.2f，路上最少耽搁 %.2f" % [gap, slack])
	if d.state == "attack":
		check(TbFx.room_mirror == (act != "nova"), at + "本机猜的预警没关")
	var cores := 0
	for row: Dictionary in d.parts:
		var name := str(row.name)
		if name.begins_with("wing"):
			check(is_equal_approx(b.parts[name].own_hp, float(row.hp)) and b.parts[name].broken == (float(row.hp) <= 0.0), at + name)
		elif name == "suncore":
			var i := int(row.index)
			cores += 1 if float(row.hp) > 0.0 else 0
			check(i < b._cores.size() and is_equal_approx(b._cores[i][0].own_hp, float(row.hp)), at + "日核血量")
			if row.get("center") is Dictionary:
				# 中心是本包那一步的，按那一步的时刻比。显示位置另在每帧和服务端同一步比，见 _core_gap。
				check((b._core_pos(i, (tick - float(d.started)) * STEP) as Vector3).distance_to(Vector3(row.center.x, row.center.y, row.center.z)) < 0.2, at + "日核位置")
	if d.state == "ult":
		check(b.cores_left == cores, at + "日核余数")


# 本机不算伤、不拆楼、不掉遗藏、不动存档。
func _clean(w: World, saved: int, tag: String) -> void:
	var view := _view(w)
	check(w.touched.is_empty(), tag + " 本地拆楼或复原 " + str(w.touched.slice(0, 5)))
	check((view.stage.log_hits as Array).is_empty(), tag + " 本地伤害")
	check(w.get_node_or_null("TbLoot") == null, tag + " 本地遗藏")
	check(Profile._d.hash() == saved, tag + " 写了存档")


func _run() -> void:
	var dir := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sample="):
			dir = a.substr(9)
	var nova := _read(dir, "nova")
	var core := _read(dir, "core")
	if nova.is_empty() or core.is_empty():
		push_error("缺样本，先运行 zhuyin_sample.mjs，再用 --sample= 指定目录")
		quit(2)
		return
	Profile._remote_mode = true       # 和正式房间一样，助战不在本机生成
	Combat.set_room_clock(true)
	Combat.fixed_dt = STEP
	var saved: int = Profile._d.hash()
	for s: Dictionary in [nova, core]:
		await _full(s, saved)
	if offs.is_empty():
		push_error("样本缺 track，量不了位置误差")
		quit(2)
		return
	offs.sort()
	var p99: float = offs[int(offs.size() * 0.99)]
	print("PF59c6 位置误差 p50 %.1f p95 %.1f p99 %.1f 米" % [offs[offs.size() / 2], offs[int(offs.size() * 0.95)], p99])
	print("PF59c6 各动作 [最远米, 连续超 5 米步数] ", drift)
	check(p99 < 4.0, "位置误差 p99 %.1f 米" % p99)
	for k: String in drift:
		check(int(drift[k][1]) <= 4, "%s 连续偏离 %d 步" % [k, int(drift[k][1])])
	await _faults(core, saved)
	for s: Dictionary in [nova, core]:
		await _join(s, saved)
	await _rounds(nova)
	await _cues(nova)
	check(not TbFx.room_mirror, "退场后单机预警没恢复")
	Combat.fixed_dt = 0.0
	Combat.set_room_clock(false)
	print("PF59c6 PASS" if fails == 0 else "PF59c6 FAIL %d" % fails)
	quit(0 if fails == 0 else 1)


# 全流程。按步号逐帧播，每包比对。
func _full(s: Dictionary, saved: int) -> void:
	var w := _world(s.meta)
	var view := _view(w)
	var rows: Array = s.packets
	var tick := int(rows[0].timeline.tick)
	var i := 0
	var seen := {}
	var truth := _by_tick(s)
	var real := {}
	for row: Array in s.get("track", []):
		real[int(row[0])] = Vector3(row[1], row[2], row[3])
	while i < rows.size():
		while i < rows.size() and int(rows[i].timeline.tick) <= tick:
			check(view.receive(rows[i]), "%s 第 %d 包被拒" % [s.meta.name, i])
			_same(w, rows[i], s.meta.name, tick)
			if view.body != null:
				seen[view.body.rm_mode + ":" + view.body.rm_action] = true
				var before: float = view.body.hp
				check(view.body.part_hit(view.body.parts["body"], {"dmg": 1.0e6}, null) == -1 and view.body.hp == before, "本机命中扣了血")
				check(int(view.body.stat["hits"]) + int(view.body.stat["blocked"]) == 0, "本机判了命中")
			i += 1
		# 实体帧每两步带一次龙的位置，和 150 米内的真实下发一致。
		if tick % 2 == 0 and real.has(tick):
			var at: Vector3 = real[tick]
			view.room_frame(tick, PackedFloat32Array([float(view._birth.x), at.x, at.y, at.z]))
		await _frames(1)
		tick += 1
		check(_core_gap(view, truth.get(tick)) < 0.2, "%s 步 %d 日核显示位置" % [s.meta.name, tick])
		# 化成火星、看不见的那几步不算，玩家没有可瞄的东西。
		if is_instance_valid(view.body) and view.body._m.visible and real.has(tick):
			_gauge(view.body.rm_action if view.body.rm_action != "" else view.body.rm_mode, view.body.rm_shown.distance_to(real[tick]))
	var want := {}
	for p: Dictionary in rows:
		if p.has("dragon") and p.timeline.director != "OUT":
			want[str(p.dragon.state) + ":" + str(p.dragon.get("action", ""))] = true
	for k: String in want:
		check(seen.has(k), "%s 没演 %s" % [s.meta.name, k])
	check(view.stage.wins == 1, s.meta.name + " 击破演出")
	_clean(w, saved, s.meta.name)
	print("PF59c6 全流程 %s：%d 包，%d 种动作段" % [s.meta.name, rows.size(), seen.size()])
	w.free()
	await _frames(2)


# 场上日核节点离服务端同一步的真实位置最远多少米。truth 是没经过乱序的原始包。
func _core_gap(view: View, truth: Variant) -> float:
	var far := 0.0
	if view.body == null or view.body.rm_mode != "ult" or not truth is Dictionary or str(truth.dragon.state) != "ult":
		return far
	for row: Dictionary in truth.dragon.parts:
		if str(row.name) != "suncore" or not row.get("center") is Dictionary or int(row.index) >= view.body._cores.size():
			continue
		var core: Node3D = view.body._cores[int(row.index)][0]
		if not core.broken:
			far = maxf(far, core.global_position.distance_to(Vector3(row.center.x, row.center.y, row.center.z)))
	return far


func _by_tick(s: Dictionary) -> Dictionary:
	var out := {}
	for p: Dictionary in s.packets:
		if p.has("dragon"):
			out[int(p.timeline.tick)] = p
	return out


func _gauge(act: String, gap: float) -> void:
	var row: Array = drift.get_or_add(act, [0.0, 0])
	row[0] = maxf(row[0], gap)
	run = run + 1 if gap > 5.0 else 0
	row[1] = maxi(row[1], run)
	offs.append(gap)


# 掉两成，其余迟到零到六步、部分重复，并混进旧轮的包。只有比已收更新的才许生效。
func _faults(s: Dictionary, saved: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 59
	var due := {}
	var end := 0
	for p: Dictionary in s.packets:
		var tick := int(p.timeline.tick)
		end = maxi(end, tick)
		var mine := p.duplicate()
		mine.recoveryId = 2
		var copies := 0 if rng.randf() < 0.2 else (2 if rng.randf() < 0.15 else 1)
		for c in copies:
			(due.get_or_add(tick + rng.randi_range(0, 6), []) as Array).append(mine)
		if rng.randf() < 0.1 and p.has("dragon"):
			var stale := p.duplicate(true)
			stale.timeline.tick = tick + 1000
			stale.dragon.hp = 1.0
			(due.get_or_add(tick + 3, []) as Array).append(stale)
	var w := _world(s.meta)
	var view := _view(w)
	var best := -1
	var refused := 0
	var truth := _by_tick(s)
	var slack := 0
	var core_far := 0.0
	var heard := []               # [收到时的步, 耽搁步数]
	for tick in range(int(s.packets[0].timeline.tick), end + 8):
		for p: Dictionary in due.get(tick, []):
			# 首包之前还没有绑定轮次，旧轮判定从绑定后算起。
			if best < 0 and int(p.recoveryId) != 2:
				continue
			var fresh := int(p.recoveryId) == 2 and int(p.timeline.tick) > best
			check(view.receive(p) == fresh, "乱序包判定错 步 %d" % int(p.timeline.tick))
			if fresh:
				best = int(p.timeline.tick)
				heard.append([tick, tick - best])
				while int(heard[0][0]) < tick - 80:
					heard.pop_front()
				# 客户端每两秒按最快的一包校一次钟，允许的落后就是最近各个两秒窗里最快一包的耽搁。
				slack = 0
				for e in range(tick - 40, tick + 1):
					var least := 99
					for h: Array in heard:
						if int(h[0]) > e - 40 and int(h[0]) <= e:
							least = mini(least, int(h[1]))
					if least < 99:
						slack = maxi(slack, least)
				_same(w, p, "乱序", tick, slack * STEP)
			else:
				refused += 1
		await _frames(1)
		# 日核绕塔每秒最多走 17.9 米。消息都在路上时，落后的只能是那段耽搁。
		var off := _core_gap(view, truth.get(tick + 1))
		core_far = maxf(core_far, off)
		check(off < 0.2 + 17.9 * slack * STEP, "乱序 步 %d 日核显示位置差 %.1f 米" % [tick + 1, off])
	check(refused > 0, "没有造出乱序和重复")
	_clean(w, saved, "乱序")
	print("PF59c6 乱序掉包：拒收 %d 包，日核显示位置最多差 %.1f 米" % [refused, core_far])
	w.free()
	await _frames(2)


# 每种动作段各挑一个已经演到一半的包，从空场直接接上。
func _join(s: Dictionary, saved: int) -> void:
	var done := {}
	for p: Dictionary in s.packets:
		if not p.has("dragon") or p.timeline.director == "OUT":
			continue
		var d: Dictionary = p.dragon
		var key := "%d:%s:%s" % [int(d.phase), d.state, d.get("action", "")]
		if done.has(key) or (float(p.timeline.tick) - float(d.started)) * STEP < 1.5:
			continue
		done[key] = true
		var w := _world(s.meta)
		check(_view(w).receive(p), "中途加入被拒 " + key)
		_same(w, p, "中途 " + key, int(p.timeline.tick))
		await _frames(4)
		_clean(w, saved, "中途 " + key)
		w.free()
		await _frames(1)
	check(done.size() >= 12, "中途加入覆盖不足 %d" % done.size())
	print("PF59c6 中途加入 %s：%d 种" % [s.meta.name, done.size()])


# 重连换轮、换代、断流。
func _rounds(s: Dictionary) -> void:
	var fight: Array = (s.packets as Array).filter(func(p: Dictionary) -> bool: return p.has("dragon") and str(p.dragon.state) == "attack")
	var w := _world(s.meta)
	var view := _view(w)
	check(view.receive(fight[0]), "首包")
	var first := view.body
	var mark: float = first.rm_mark
	await _frames(2)
	var again: Dictionary = fight[0].duplicate(true)
	again.recoveryId = 2
	check(view.receive(again) and view.body == first and first.rm_mark == mark, "重连重播了动作")
	check(not view.receive(fight[1]), "旧轮包生效")
	await _frames(int(View.STALE / STEP) + 3)
	check(not first.visible and not first.alive(), "断流没隐藏")
	var back: Dictionary = fight[1].duplicate(true)
	back.recoveryId = 2
	check(view.receive(back) and view.body == first and first.visible, "断流后没接回")
	var next: Dictionary = fight[2].duplicate(true)
	next.recoveryId = 2
	next.dragon.incarnation = int(next.dragon.incarnation) + 1
	check(view.receive(next) and view.body != null and not is_instance_valid(first), "换代没重建")
	var gone := {"recoveryId": 2, "dragon": null, "timeline": (fight[3].timeline as Dictionary).duplicate()}
	gone.timeline.director = "WAIT"
	check(view.receive(gone) and view.body == null, "退场没回收")
	w.free()
	await _frames(2)
	# 断塔后楼况换代：塔跟着还原，龙的尸体仍写着断塔也不能再断一次。
	var ends: Array = (s.packets as Array).filter(func(p: Dictionary) -> bool: return p.has("dragon") and p.dragon.towerCut and str(p.dragon.state) == "dying")
	w = _world(s.meta)
	var city := City.new()
	w.add_child(city)
	view = _view(w)
	view.version = str(ends[0].timeline.mapVersion)
	var alien: Dictionary = ends[0].duplicate(true)
	alien.timeline.mapVersion = "other"
	check(not view.receive(alien), "异版地图包生效")
	check(view.receive(ends[0]) and is_finite(w.tb_cut_y), "断塔没还原到快照")
	await _frames(2)
	check(w.tb_solids.size() == 1, "天线落点没登记")
	city._generation = 4
	await _frames(2)
	check(not is_finite(w.tb_cut_y) and w.tb_solids.is_empty(), "楼况换代后塔没复原")
	check(view.receive(ends[1]) and not is_finite(w.tb_cut_y), "复原后又断了一次")
	w.free()
	await _frames(2)


# 手写几何，只验证客户端接口：位置、半径、剩余时间、编号去重、被打断一起收。
func _cues(s: Dictionary) -> void:
	var rows: Array = s.packets
	var i := 0
	while not rows[i].has("dragon") or str(rows[i].dragon.get("action", "")) != "slam":
		i += 1
	var now := int(rows[i].timeline.tick)
	var spot := Vector3(600.0, 21.0, -350.0)
	var geo := [["disk", spot.x, spot.y, spot.z, spot.x, spot.y, spot.z, 13.6, now + 20, now - 4, 1],
		["ball", spot.x, spot.y + 60.0, spot.z, spot.x, spot.y, spot.z, 2.5, now + 24, now, 2, 4.0],
		["orb", spot.x, spot.y + 9.0, spot.z, 10.0, 0.0, 0.0, 1.7, now + 80, now, 3]]
	var w := _world(s.meta)
	var view := _view(w)
	var p: Dictionary = rows[i].duplicate(true)
	p.dragon["cues"] = geo
	check(view.receive(p), "几何首包")
	var circle: Node3D = view.body.rm_cues[1][1]
	check(is_instance_valid(circle) and Vector2(circle.global_position.x - spot.x, circle.global_position.z - spot.z).length() < 0.01, "落点圈位置")
	check(absf(float(circle.get("life")) - 1.1) < 0.02, "落点圈剩余时间")
	await _frames(4)
	var q: Dictionary = rows[i + 1].duplicate(true)
	q.dragon["cues"] = geo
	check(view.receive(q) and view.body.rm_cues[1][1] == circle and view.body.rm_cues.size() == 2, "重发叠圈")
	var r: Dictionary = rows[i + 2].duplicate(true)
	r.dragon.state = "down"
	r.dragon.action = "fall"
	r.dragon.serial = int(r.dragon.serial) + 1
	r.dragon.started = r.timeline.tick
	r.dragon.until = int(r.timeline.tick) + 115
	check(view.receive(r) and circle.is_queued_for_deletion(), "打断后圈还在")
	w.free()
	await _frames(2)
