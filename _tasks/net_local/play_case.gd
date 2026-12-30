extends SceneTree
## NET-01 同一套动作在单机和联机各跑一遍，逐段记帧时、场景里有什么、别人看着对不对。
## 联机：mp_rig.py --client a=res://_tasks/net_local/play_case.gd --client b=…  单机：mp_rig.py --solo --client a=…
## 参数：--case=perf|look|pvp|boss|raid（缺省 perf）· --peers=2 等几个人到齐才开始 · --rdv=目录 对时用 · --shots=目录 · --map=city
## 输出：CASE <json> 每段一行；TRK 行是每 100 毫秒自己和别人的位置、动作、气血，mp_track.py 拿两边的对账。

var main: Node
var player: Node3D
var level: Node3D
var me := "a"
var dir := "user://"
var rdv := ""
var peers := 1
var kind := "perf"
var map_id := "city"
var online := false
var t0 := 0                       # 两边约好的开始时刻（系统毫秒）
var seg := ""
var _ft := PackedFloat64Array()
var _last := 0
var _trk := 0
var _fx := {}
var _pf0 := 0
var _pmax := [0.0, 0.0]          # 引擎自报的每秒最长一帧：处理、物理（毫秒）


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.trim_prefix(k + "=")
	return d


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _now() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


func _until(ms: int) -> void:
	while _now() - t0 < ms:
		await process_frame


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key, hold := 0.06) -> void:
	_key(code, true)
	await _wait(hold)
	_key(code, false)
	await _wait(0.04)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [dir, me, tag], 0.82)


## 半秒以上的长帧拆开看：脚本（帧开始到画之前）、画（画之前到画完）、其余（交换、等锁、引擎别处）
var _split := [0, 0, 0]
func _long_frames() -> void:
	RenderingServer.frame_pre_draw.connect(func() -> void: _split[1] = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _split[2] = Time.get_ticks_usec())


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if _split[0] == 0:
		_long_frames()
	elif now - int(_split[0]) > 500000 and int(_split[1]) > int(_split[0]):
		print("LONG 共 %d ms = 脚本 %d + 画 %d + 其余 %d · t %d" % [(now - _split[0]) / 1000, (_split[1] - _split[0]) / 1000, (_split[2] - _split[1]) / 1000, (now - _split[2]) / 1000, int(Time.get_unix_time_from_system() * 1000.0)])
	_split[0] = now
	if seg != "" and _last > 0:
		_ft.append(float(now - _last) / 1000.0)
	_last = now
	_pmax[0] = maxf(_pmax[0], Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_pmax[1] = maxf(_pmax[1], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if not is_instance_valid(level) or not is_instance_valid(player):
		return
	var ms := _now()
	if online and kind in ["pvp", "boss"]:
		_events(ms)
	if ms - _trk < 100:
		return
	_trk = ms
	var row := {"t": ms, "p": _v(player.global_position), "hp": snappedf(float(player.get("melee").get("hp")), 0.1), "st": int(player.get("st"))}
	row["pose"] = str(((player.get("melee") as Object).get("rig") as Object).get("last_name"))
	var net: Variant = main.get("net")
	if online and is_instance_valid(net):
		var others := {}
		var names: Dictionary = (net as Object).get("players")
		for id: int in ((net as Object).get("remotes") as Dictionary):
			var r: Variant = ((net as Object).get("remotes") as Dictionary)[id]
			if is_instance_valid(r):
				others[str((names.get(id, {}) as Dictionary).get("name", id))] = [_v((r as Node3D).global_position), snappedf(float((r as Object).get("hp")) if (r as Object).get("hp") != null else -1.0, 0.1), str((r as Object).get("rig").get("last_name")) if (r as Object).get("rig") != null else ""]
		row["o"] = others
	print("TRK ", JSON.stringify(row))


func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _begin(name: String) -> void:
	seg = name
	_ft.clear()
	_last = 0
	_pf0 = Engine.get_physics_frames()
	_pmax = [0.0, 0.0]


func _end() -> void:
	var a := _ft.duplicate()
	var name := seg
	seg = ""
	var d := {"seg": name, "n": a.size()}
	if a.size() > 5:
		a.sort()
		var sum := 0.0
		var over := [0, 0, 0]
		for v: float in a:
			sum += v
			for i in 3:
				if v > [25.0, 50.0, 100.0][i]:
					over[i] += 1
		d.merge({"fps": snappedf(1000.0 * a.size() / sum, 0.1), "avg": snappedf(sum / a.size(), 0.01), "p50": snappedf(a[a.size() / 2], 0.01),
				"p95": snappedf(a[int(a.size() * 0.95)], 0.01), "p99": snappedf(a[int(a.size() * 0.99)], 0.01), "max": snappedf(a[-1], 0.1), "over25_50_100": over})
	d["draws"] = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	d["phys"] = Engine.get_physics_frames() - _pf0
	d["proc_max"] = snappedf(_pmax[0], 0.1)
	d["phys_max"] = snappedf(_pmax[1], 0.1)
	d["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	d.merge(_scene())
	print("CASE ", JSON.stringify(d))


## 场景里现在有什么：车、行人、怪、别人
func _scene() -> Dictionary:
	var d := {}
	var raid: Variant = level.get("raid") if is_instance_valid(level) else null
	d["raid"] = is_instance_valid(raid)
	if is_instance_valid(raid):
		d["mobs"] = ((raid as Object).get("_mobs") as Array).size()
	var life: Variant = level.get("life") if is_instance_valid(level) else null
	d["life"] = is_instance_valid(life)
	if is_instance_valid(life) and (life as Object).has_method("stats_text"):
		d["life_text"] = str((life as Object).call("stats_text"))
	var net: Variant = main.get("net")
	if is_instance_valid(net):
		d["remotes"] = ((net as Object).get("remotes") as Dictionary).size()
		if (net as Object).get("stat") is Dictionary:
			d["net_stat"] = (net as Object).get("stat")
	return d


func _run() -> void:
	me = _arg("--debug-player", "a")
	dir = _arg("--shots", "user://")
	rdv = _arg("--rdv", "")
	kind = _arg("--case", "perf")
	map_id = _arg("--map", "city")
	peers = int(_arg("--peers", "1"))
	online = OS.get_cmdline_user_args().has("--xiuxian-desktop")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	var end := Time.get_ticks_msec() + 240000
	var asked := false
	while Time.get_ticks_msec() < end:
		await _wait(0.25)
		main = current_scene
		if main == null or not main.has_method("enter_from_gate"):
			continue
		if main.get("level") == null and not bool(main.get("_switching")):
			if online and not bool(main.get("_room_navigation")):
				continue
			if kind in ["spar", "hall"]:
				await call("_case_" + kind)
				quit()
				return
			var ok := bool(main.call("enter_from_gate", map_id))
			if ok and not asked:
				asked = true
				print("CASE ", JSON.stringify({"seg": "ask", "boot_ms": Time.get_ticks_msec()}))
				_last = Time.get_ticks_msec()
		if main.get("level") != null and not bool(main.get("_switching")) and is_instance_valid(main.get("level")):
			break
	level = main.get("level")
	player = main.get("player")
	if level == null:
		print("CASE ", JSON.stringify({"seg": "enter", "fail": true, "state": str(main.get("_room_state"))}))
		quit(3)
		return
	print("CASE ", JSON.stringify({"seg": "enter", "ms": Time.get_ticks_msec() - _last}))
	if OS.get_cmdline_user_args().has("--digest"):
		_digest()
	_last = 0
	Engine.max_fps = 30 if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--uncap") else 0
	process_frame.connect(_frame)
	await _meet()
	await call("_case_" + kind)
	print("CASE ", JSON.stringify({"seg": "done"}))
	await _wait(1.0)
	quit()


## 两边都进图以后约一个共同的开始时刻
func _meet() -> void:
	t0 = _now() + 3000
	if peers <= 1 or rdv == "":
		await _until(0)
		return
	var f := FileAccess.open("%s/ready_%s" % [rdv, me], FileAccess.WRITE)
	f.store_string(str(_now()))
	f.close()
	var end := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < end:
		var at := []
		for n: String in DirAccess.get_files_at(rdv):
			if n.begins_with("ready_"):
				var s := FileAccess.get_file_as_string(rdv + "/" + n)
				if s != "":
					at.append(int(s))
		if at.size() >= peers:
			t0 = int(at.max()) + 5000
			break
		await _wait(0.1)
	await _until(0)


## 两人错开几米站在起点附近，面对面
func _spot(k: int) -> Vector3:
	var p: Vector3 = level.call("spawn_point") if peers <= 1 else player.global_position
	return p + Vector3(6.0 * k, 0.0, 0.0)


func _weapon(id: String) -> void:
	await _tap({"fist": KEY_1, "sword": KEY_2, "fajue": KEY_3}[id])
	await _wait(0.6)


func _skills(tag: String, shots: bool) -> void:
	for row: Array in [["E", KEY_E], ["Z", KEY_Z], ["Q", KEY_Q], ["R", KEY_R]]:
		_tap(row[1])
		for i in 6:
			await _wait(0.35)
			if shots:
				await _shot("%s_%s%d" % [tag, row[0], i])
	for i in 6:
		await _tap(KEY_J)
		await _wait(0.22)
		if shots and i % 2 == 0:
			await _shot("%s_J%d" % [tag, i])


func _turn(rate: float, secs: float) -> void:
	var cam: Object = main.get("cam")
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		cam.set("yaw", float(cam.get("yaw")) + rate * root.get_process_delta_time())
		await process_frame


## 性能：原地转一圈 → 走路 → 拳四招 → 剑四招 → 法诀 → 高速飞 → 打最近的怪点
func _case_perf(shots := false) -> void:
	_begin("idle")
	await _turn(0.8, 8.0)
	_end()
	if shots: await _shot("idle")
	_begin("walk")
	_key(KEY_W, true)
	await _turn(0.25, 8.0)
	_key(KEY_W, false)
	_end()
	if shots: await _shot("walk")
	for w: String in ["fist", "sword"]:
		await _weapon(w)
		_begin(w)
		await _skills(w, shots)
		_end()
	await _weapon("fajue")
	_begin("fajue")
	for i in 5:
		await _tap(KEY_J)
		await _wait(0.9)
		if shots: await _shot("fajue%d" % i)
	_end()
	await _weapon("sword")
	_begin("fly")
	await _tap(KEY_F)
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _turn(0.12, 10.0)
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	_end()
	if shots: await _shot("fly")
	await _mobs(shots)


## 逐帧记自己和对方的气血、动作变化时刻，两边一对就知道一招从出手到对方掉血、再到自己看见要多久
var _seen := {}
func _events(ms: int) -> void:
	var now := {"me_hp": snappedf(float(player.get("melee").get("hp")), 0.1), "me_pose": str(player.get("melee").get("rig").get("last_name"))}
	var r := _other()
	if r != null:
		now["it_hp"] = snappedf(float(r.get("hp")), 0.1)
		now["it_pose"] = str(r.get("rig").get("last_name"))
	var cb: Variant = level.get_node_or_null("CityBoss")
	if cb != null:
		now["boss_state"] = int((cb as Object).get("state"))
		var b: Variant = (cb as Object).get("boss")
		if is_instance_valid(b):
			now["boss_hp"] = roundf(float((b as Object).get("hp")))
			now["boss_st"] = int((b as Object).get("state"))
			if ms - int(_seen.get("bp", 0)) > 200:
				_seen["bp"] = ms
				print("EV ", JSON.stringify({"t": ms, "k": "boss_pos", "v": _v((b as Node3D).global_position), "hp": now["boss_hp"], "yaw": snappedf((b as Node3D).global_rotation.y, 0.01)}))
	for k: String in now:
		if _seen.get(k) != now[k]:
			_seen[k] = now[k]
			print("EV ", JSON.stringify({"t": ms, "k": k, "v": now[k]}))


func _other() -> Node3D:
	var net: Variant = main.get("net")
	if not online or not is_instance_valid(net):
		return null
	for id: int in ((net as Object).get("remotes") as Dictionary):
		var r: Variant = ((net as Object).get("remotes") as Dictionary)[id]
		if is_instance_valid(r):
			return r
	return null


## 用每秒 60 米滑过去，不瞬移，免得服务端按越界拉回
func _glide(to: Callable, near: float, limit := 60.0) -> void:
	var end := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < end:
		var goal: Vector3 = to.call()
		var d := goal - player.global_position
		if d.length() < near:
			break
		player.global_position += d.limit_length(minf(d.length() - near * 0.5, 60.0 * root.get_process_delta_time()))
		await process_frame


## 两边都到了再往下走
func _sync(tag: String) -> void:
	if peers <= 1 or rdv == "":
		return
	FileAccess.open("%s/%s_%s" % [rdv, tag, me], FileAccess.WRITE).store_string(str(_now()))
	var end := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < end:
		var n := 0
		for f: String in DirAccess.get_files_at(rdv):
			if f.begins_with(tag + "_"):
				n += 1
		if n >= peers:
			return
		await _wait(0.05)


func _face(at: Vector3) -> void:
	var d := at - player.global_position
	(main.get("cam") as Object).set("yaw", atan2(-d.x, -d.z))


## 互殴：先凑到一起，甲打乙一轮，再换过来
func _case_pvp() -> void:
	if me == "a":
		await _glide(func() -> Vector3:
			var o := _other()
			return o.global_position + Vector3(2.0, 0.0, 0.0) if o != null else player.global_position, 2.2)
	await _sync("met")
	for turn: String in ["a", "b"]:
		for w: String in ["fist", "sword", "fajue"]:
			await _sync("%s%s" % [turn, w])
			_begin("pvp_%s_%s" % [turn, w])
			if me == turn:
				await _weapon(w)
				var end := Time.get_ticks_msec() + 7000
				var n := 0
				while Time.get_ticks_msec() < end:
					var o := _other()
					if o == null:
						await _wait(0.1)
						continue
					_face(o.global_position)
					if w != "fajue" and o.global_position.distance_to(player.global_position) > 2.6:
						_key(KEY_W, true)
						await _wait(0.06)
						_key(KEY_W, false)
					n += 1
					await _tap([KEY_E, KEY_Z, KEY_Q][n / 5 % 3] if n % 5 == 0 and w != "fajue" else KEY_J)
					await _wait(0.1)
					if n % 6 == 0: await _shot("pvp_%s_%s%d" % [turn, w, n])
			else:
				for i in 6:
					await _wait(1.2)
					var o := _other()
					if o != null: _face(o.global_position)
					await _shot("pvp_%s_%s%d" % [turn, w, i])
			_end()


## 世界首领：都到场，等它降临，一起打到时间用完
func _case_boss() -> void:
	var dir_node: Object = level.get_node({"tokyo_tower": "TtBoss", "sfgate": "SfBoss"}.get(map_id, "CityBoss"))
	var spot := func() -> Vector3:
		var b: Variant = dir_node.get("boss")
		var c: Vector3 = (b as Node3D).global_position if is_instance_valid(b) and int(dir_node.get("state")) > 0 else dir_node.get("center")
		var at := c + Vector3(9.0 if me == "a" else -9.0, 0.0, 12.0)
		return Vector3(at.x, maxf(player.global_position.y, c.y + 1.0) if absf(player.global_position.y - c.y) < 30.0 else c.y + 6.0, at.z)
	await _glide(spot, 3.0)
	await _sync("boss")
	await _shot("boss_wait")
	await _weapon("sword")
	var limit := Time.get_ticks_msec() + int(float(_arg("--boss-secs", "100")) * 1000.0)
	var n := 0
	_begin("boss")
	while Time.get_ticks_msec() < limit:
		var b: Variant = dir_node.get("boss")
		if not is_instance_valid(b) or float((b as Object).get("hp")) <= 0.0 or int(dir_node.get("state")) == 0:
			await _wait(0.25)
			n += 1
			if n % 40 == 0: await _shot("boss_idle%d" % n)
			continue
		var at := (b as Node3D).global_position
		_face(at)
		if Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() > 8.0:
			_key(KEY_W, true)
			await _wait(0.15)
			_key(KEY_W, false)
		n += 1
		await _tap([KEY_E, KEY_Z, KEY_Q, KEY_R][n / 6 % 4] if n % 6 == 0 else KEY_J)
		await _wait(0.12)
		if n % 24 == 0: await _shot("boss%d" % n)
	_end()


## 陪手机打：跟在另一个玩家身边，三把武器轮着出招，手机那边量「身边有人放技能」时的帧和画面。--side-secs=秒
func _case_side() -> void:
	var end := Time.get_ticks_msec() + int(float(_arg("--side-secs", "240")) * 1000.0)
	var n := 0
	while Time.get_ticks_msec() < end:
		var o := _other()
		if o == null:
			await _wait(0.5)
			continue
		if o.global_position.distance_to(player.global_position) > 14.0:
			await _glide(func() -> Vector3:
				var q := _other()
				return q.global_position + Vector3(5.0, 0.0, 0.0) if q != null else player.global_position, 3.0, 20.0)
		if n % 40 == 0:
			await _weapon(["sword", "fist", "fajue"][n / 40 % 3])
		_face(o.global_position + Vector3(0.0, 0.0, 6.0))
		n += 1
		await _tap([KEY_E, KEY_Z, KEY_Q, KEY_R][n / 5 % 4] if n % 5 == 0 else KEY_J)
		await _wait(0.12)
		if n % 60 == 10: await _shot("side%d" % n)


## 和手机上 --mr-net01 同一场架（sim_test/net01_fight.gd 的 Fighter）。--fight-secs=秒；--fight-split 只按脚本文件拆耗时
func _case_fight() -> void:
	var lib: GDScript = load("res://_tasks/sim_test/net01_fight.gd")
	var mgr: Object = level.get("raid")
	var home: Vector3 = level.call("spawn_point")
	var best := Vector3.INF
	for c: Dictionary in ((mgr.get("geo") as Object).call("camp_points") as Array):
		var p: Vector3 = c["pos"]
		if p.distance_to(home) < best.distance_to(home) and p.distance_to(home) > 60.0:
			best = p
	player.global_position = best + Vector3.UP * 0.3
	player.call("set_weapon", "sword", false, true)
	await _wait(3.0)
	var f: Node = (lib.get_script_constant_map()["Fighter"] as GDScript).new()
	f.set("m", main)
	f.set("pl", player)
	f.set("mgr", mgr)
	f.set("region", int((mgr.get("geo") as Object).call("region_of", best)))
	root.add_child(f)
	mgr.call("spawn_guards", player.global_position, int(f.get("region")), 8, true, true)
	var secs := float(_arg("--fight-secs", "25"))
	_begin("fight")
	if OS.get_cmdline_user_args().has("--fight-split"):
		print("SPLIT ", JSON.stringify(await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", self, secs)))
	else:
		await _wait(secs)
	_end()
	print("CASE ", JSON.stringify({"seg": "fight_done", "mobs": f.get("most"), "casts": f.get("sk")}))


## 大厅里互相看：甲走动、出招、进涩谷再回来，乙站着看。HALL 行 = 自己的位置和看到的别人
func _case_hall() -> void:
	player = main.get("player")
	var net: Object = main.get("net")
	var t0 := Time.get_ticks_msec()
	var next := [0, 0]
	var on := func() -> void:
		var now := Time.get_ticks_msec()
		if next[1] > 0:
			_ft.append(float(Time.get_ticks_usec() - next[1]) / 1000.0)
		next[1] = Time.get_ticks_usec()
		if now < next[0]:
			return
		next[0] = now + 100
		var seen := {}
		for id: int in net.get("remotes") as Dictionary:
			var o: Variant = (net.get("remotes") as Dictionary)[id]
			if is_instance_valid(o):
				seen[str(((net.get("players") as Dictionary).get(id, {}) as Dictionary).get("name", id))] = [_v((o as Node3D).global_position), str(((o as Object).get("rig") as Object).get("last_name")), bool((o as Object).call("is_hostile"))]
		print("HALL ", JSON.stringify({"t": _now(), "p": _v(player.global_position), "hp": snappedf(float((player.get("melee") as Object).get("hp")), 0.1), "pose": str((((player.get("melee") as Object).get("rig")) as Object).get("last_name")), "map": str(main.get("_level_id")), "o": seen}))
	process_frame.connect(on)
	while (net.get("remotes") as Dictionary).is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await _wait(0.2)
	print("CASE ", JSON.stringify({"seg": "hall_met", "ms": Time.get_ticks_msec() - t0, "n": (net.get("remotes") as Dictionary).size()}))
	await _wait(1.5)
	var cam: Object = main.get("cam")
	if me == "a":
		for k: int in 4:
			cam.set("yaw", float(k) * PI * 0.5)
			_key(KEY_W, true)
			await _wait(1.6)
			_key(KEY_W, false)
			await _shot("hall_walk%d" % k)
		for k: int in 12:
			await _tap(KEY_J if k % 4 != 3 else KEY_E)
			await _wait(0.35)
		await _shot("hall_hit")
		await _wait(1.0)
		print("CASE ", JSON.stringify({"seg": "hall_go", "ok": bool(main.call("enter_from_gate", "city")), "t": _now()}))
		var end := Time.get_ticks_msec() + 90000
		while Time.get_ticks_msec() < end and not (is_instance_valid(main.get("level")) and not bool(main.get("_switching"))):
			await _wait(0.25)
		await _wait(3.0)
		main.call("_return_to_hall")
		end = Time.get_ticks_msec() + 40000
		await _wait(1.0)
		while Time.get_ticks_msec() < end and (is_instance_valid(main.get("level")) or bool(main.get("_switching")) or not bool(main.get("_room_navigation"))):
			await _wait(0.25)
		print("CASE ", JSON.stringify({"seg": "hall_back", "t": _now()}))
		await _wait(8.0)
	else:
		for k: int in 9:
			for id: int in net.get("remotes") as Dictionary:
				var o: Variant = (net.get("remotes") as Dictionary)[id]
				if is_instance_valid(o):
					var d := (o as Node3D).global_position - player.global_position
					cam.set("yaw", atan2(-d.x, -d.z))
			await _wait(0.2)
			await _shot("hall_see%d" % k)
			await _wait(1.3)
		await _wait(75.0)
	process_frame.disconnect(on)
	_ft.sort()
	print("CASE ", JSON.stringify({"seg": "hall_done", "p50": _ft[_ft.size() / 2], "p99": _ft[int(_ft.size() * 0.99)], "max": _ft[-1], "stat": net.get("room_stat")}))


## 大厅擂台陪练：自己走上台、打两场，看位置有没有被服务端拽、打完在不在台上
func _case_spar() -> void:
	const Arena := preload("res://scripts/hub_arena.gd")
	player = main.get("player")
	var hub: Object = main.get("hub")
	var duel: Variant = hub.get("duel")
	print("CASE ", JSON.stringify({"seg": "spar_start", "duel": is_instance_valid(duel), "at": _v(player.global_position)}))
	if not is_instance_valid(duel):
		return
	(duel as Object).connect("duel_ended", func(r: String) -> void: print("CASE ", JSON.stringify({"seg": "spar_result", "res": r, "at": _v(player.global_position), "me": (duel as Object).call("my_ratio"), "foe": (duel as Object).call("rival_ratio")})))
	var c: Vector3 = Arena.center(0)
	var stop := Time.get_ticks_msec() + 170000
	var fights := 0
	var was := -1
	var prev := player.global_position
	var jump := 0.0
	while Time.get_ticks_msec() < stop:
		var ph := int((duel as Object).get("phase"))
		if ph != was:
			print("CASE ", JSON.stringify({"seg": "spar_phase", "from": was, "to": ph, "at": _v(player.global_position), "t": _now(), "jump": snappedf(jump, 0.1)}))
			if was == 4 and ph == 0:
				fights += 1
				await _wait(2.0)
				print("CASE ", JSON.stringify({"seg": "spar_back", "at": _v(player.global_position), "ring": Arena.arena_at(player.global_position.x, player.global_position.z)}))
				if fights >= 2:
					break
			was = ph
			jump = 0.0
		else:
			jump = maxf(jump, prev.distance_to(player.global_position))
		prev = player.global_position
		var foe: Variant = (duel as Object).get("foe")
		if ph == 0:
			# 走过去要经过斗法场的门，直接放到台上；第二场站着等，看打完回没回原处
			if fights == 0 and Arena.arena_at(player.global_position.x, player.global_position.z) != 0:
				player.call("force_ground")
				player.global_position = c + Vector3(0.0, Arena.H + 0.1, 0.0)
			_key(KEY_W, false)
		elif ph == 3 and is_instance_valid(foe):
			_key(KEY_W, false)
			var d := (foe as Node3D).global_position - player.global_position
			(main.get("cam") as Object).set("yaw", atan2(-d.x, -d.z))
			await _tap([KEY_J, KEY_J, KEY_J, KEY_E, KEY_J, KEY_Z][int(Time.get_ticks_msec() / 400) % 6])
		else:
			_key(KEY_W, false)
		await process_frame
	_key(KEY_W, false)
	print("CASE ", JSON.stringify({"seg": "spar_done", "fights": fights, "at": _v(player.global_position)}))


func _case_look() -> void:
	await _case_perf(true)


## 去最近的怪点打怪：看怪在不在、能不能打死、奖励到没到
func _mobs(shots: bool) -> void:
	var raid: Variant = level.get("raid")
	if not is_instance_valid(raid):
		return
	var kills := int((raid as Object).get("kills")) if (raid as Object).get("kills") != null else -1
	var end := Time.get_ticks_msec() + 14000
	_begin("mobs")
	var n := 0
	while Time.get_ticks_msec() < end:
		var best: Node3D = null
		var bd := 400.0
		for m: Variant in ((raid as Object).get("_mobs") as Array):
			if is_instance_valid(m) and float((m as Object).get("hp")) > 0.0 and (m as Node3D).global_position.distance_to(player.global_position) < bd:
				best = m
				bd = best.global_position.distance_to(player.global_position)
		if best == null:
			_key(KEY_W, true)
			await _wait(0.2)
			continue
		_key(KEY_W, false)
		var d := best.global_position - player.global_position
		(main.get("cam") as Object).set("yaw", atan2(-d.x, -d.z))
		if bd > 12.0:
			_key(KEY_W, true)
			await _wait(0.1)
			continue
		n += 1
		if n % 7 == 0:
			await _tap([KEY_E, KEY_Z, KEY_Q, KEY_R][(n / 7) % 4])
		await _tap(KEY_J)
		await _wait(0.12)
		if shots and n % 9 == 0:
			await _shot("mobs%d" % n)
	_key(KEY_W, false)
	_end()
	print("CASE ", JSON.stringify({"seg": "mobs_result", "kills0": kills, "kills1": int((raid as Object).get("kills")) if (raid as Object).get("kills") != null else -1,
			"bag": ((raid as Object).get("bag") as Array).size() if (raid as Object).get("bag") is Array else -1}))


## 整局走通：打怪 → 捡 → 倒下 → 再起在出生点（不许被拉回去）→ 捡回遗落 → 走亮着的阵撤离 → 回大厅 → 看账号里进了什么
func _case_raid() -> void:
	var raid: Object = level.get("raid")
	var P: GDScript = load("res://scripts/raid_profile.gd")
	var acct := func() -> Dictionary:
		return {"money": P.call("lingshi"), "stash": (P.call("stash") as Array).size(), "lv": P.call("lv")}
	var say := func(tag: String, d: Dictionary) -> void:
		print("CASE ", JSON.stringify(d.merged({"seg": tag, "bag": (raid.get("bag") as Array).size() if is_instance_valid(raid) else -1, "at": _v(player.global_position)})))
	say.call("raid_start", acct.call())
	await _weapon("sword")
	await _hunt(raid, 45.0, 3)
	say.call("raid_hunt", {"kills": raid.get("kills")})
	await _shot("raid_loot")
	var fell := player.global_position
	player.get("melee").set("hp", 0.0)
	var end := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < end and not player.get("dead"):
		player.get("melee").set("hp", 0.0)      # 真挨打会先停回血；直接写零要压住，别被同一帧的回血抬起来
		await process_frame
	var died := bool(player.get("dead"))
	while Time.get_ticks_msec() < end and player.get("dead"):
		await process_frame
	var up := player.global_position
	await _shot("raid_respawn")
	await _wait(3.0)
	say.call("raid_respawn", {"died": died, "up": not bool(player.get("dead")), "spawn_off": snappedf(up.distance_to(level.call("spawn_point")), 0.1),
			"pulled": snappedf(up.distance_to(player.global_position), 0.1), "from_death": snappedf(up.distance_to(fell), 0.1)})
	await _glide(func() -> Vector3: return fell + Vector3(0.0, 1.0, 0.0), 1.5, 40.0)
	for i in 12:
		raid.call("pick_nearest")
		await _wait(0.4)
	say.call("raid_recover", {})
	await _hunt(raid, 15.0, 2)
	var before: Dictionary = acct.call()
	end = Time.get_ticks_msec() + 75000
	var held := (raid.get("bag") as Array).size()
	while Time.get_ticks_msec() < end and is_instance_valid(raid) and bool(raid.get("running")):
		var best: Dictionary = {}
		for e: Dictionary in (raid.get("_extracts") as Array):
			if bool(e["active"]) and str(e["kind"]) in ["gate", "boss"] and (best.is_empty() or player.global_position.distance_to(e["pos"]) < player.global_position.distance_to(best["pos"])):
				best = e
		if best.is_empty():
			await _wait(0.3)
			continue
		player.get("melee").set("hp", 100.0)
		if player.global_position.distance_to(best["pos"]) > 3.0:
			await _glide(func() -> Vector3: return (best["pos"] as Vector3) + Vector3(0.0, 1.0, 0.0), 1.5, 40.0)
		await _wait(0.2)
	print("CASE ", JSON.stringify({"seg": "raid_out", "held": held, "ended": not is_instance_valid(raid) or not bool(raid.get("running")), "before": before}))
	await _shot("raid_result")
	end = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < end and is_instance_valid(level):
		await _tap(KEY_SPACE)      # 结算页点掉
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = Vector2(root.size) * Vector2(0.5, 0.92)
		for down: bool in [true, false]:
			e = e.duplicate()
			e.pressed = down
			Input.parse_input_event(e)
		await _wait(0.4)
	await _wait(2.0)
	await _shot("raid_lobby")
	print("CASE ", JSON.stringify({"seg": "raid_lobby", "back": not is_instance_valid(level), "state": str(main.get("_room_state")), "acct": acct.call()}))


## 找最近的怪打，顺手捡，直到包里有 want 件或到点
func _hunt(raid: Object, secs: float, want: int) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	var n := 0
	while Time.get_ticks_msec() < end and (raid.get("bag") as Array).size() < want:
		player.get("melee").set("hp", 100.0)
		var best: Node3D = null
		var bd := 900.0
		for m: Variant in (raid.get("_mobs") as Array):
			if is_instance_valid(m) and float((m as Object).get("hp")) > 0.0 and (m as Node3D).global_position.distance_to(player.global_position) < bd:
				best = m
				bd = best.global_position.distance_to(player.global_position)
		raid.call("pick_nearest")
		if best == null:
			await _wait(0.2)
			continue
		if bd > 4.0:
			await _glide(func() -> Vector3: return best.global_position if is_instance_valid(best) else player.global_position, 2.2, 6.0)
		if is_instance_valid(best):
			_face(best.global_position)
		n += 1
		await _tap([KEY_E, KEY_Z, KEY_Q][n / 6 % 3] if n % 6 == 0 else KEY_J)
		await _wait(0.1)


## 每个脚本每帧花多少：关掉引擎的自动调用，自己逐个调并计时。引擎自己的活（动画、粒子、骨骼）= 总数减去这里的合计
func _case_prof() -> void:
	await _wait(6.0)
	_begin("prof_base")
	var sum := 0.0
	for i in 200:
		await process_frame
		sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_end()
	var cost := {}          # 脚本 → [微秒, 调用次数]
	var held: Array = []
	var last := Time.get_ticks_usec()
	for i in 240:
		if i % 20 == 0:
			_prof_gather(root, held)
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) * 0.000001
		last = now
		for n: Variant in held:
			if not is_instance_valid(n) or not (n as Node).can_process():
				continue
			var t := Time.get_ticks_usec()
			(n as Object).call("_process", dt)
			t = Time.get_ticks_usec() - t
			if not is_instance_valid(n):
				continue
			var k: String = ((n as Object).get_script() as Script).resource_path
			var c: Array = cost.get_or_add(k, [0, 0, 0])
			c[0] += t
			c[1] += 1
			c[2] = maxi(c[2], t)
	for n: Variant in held:
		if is_instance_valid(n):
			(n as Node).set_process(true)
	var rows: Array = []
	var all := 0
	for k: String in cost:
		rows.append([cost[k][0], k, cost[k][1], cost[k][2]])
		all += int(cost[k][0])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("PROF 引擎自报 %.2f ms/帧，脚本 _process 合计 %.2f ms/帧" % [sum / 200.0, all / 240000.0])
	for r: Array in rows.slice(0, 40):
		print("PROF %7.3f ms  ×%5.1f  最长一次 %6.1f ms  %s" % [float(r[0]) / 240000.0, float(r[2]) / 240.0, float(r[3]) / 1000.0, str(r[1]).trim_prefix("res://scripts/")])


func _prof_gather(n: Node, held: Array) -> void:
	if n.get_script() != null and n.is_processing() and n.has_method("_process"):
		n.set_process(false)
		held.append(n)
	for c in n.get_children():
		_prof_gather(c, held)


## 城市数据和建好的场景摘要：现成补丁和现算的要一样
func _digest() -> void:
	var d: Object = level.get("data")
	var out := {}
	for k: String in ["terr", "bid", "ground", "b_base", "b_top", "b_floor", "b_style", "b_col", "b_core", "b_seed", "b_box", "b_area", "count"]:
		out[k] = hash(d.get(k))
	var pr: Dictionary = d.call("props")
	for k: String in pr:
		out["p_" + k] = hash(pr[k])
	var tris := 0
	var n := 0
	for mi: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is ArrayMesh:
			n += 1
			for i in mi.mesh.get_surface_count():
				tris += maxi((mi.mesh as ArrayMesh).surface_get_array_index_len(i), (mi.mesh as ArrayMesh).surface_get_array_len(i))
	out["meshes"] = n
	out["tris"] = tris
	for c in level.get_children():
		var row := [0, 0]
		for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is ArrayMesh:
				row[0] += 1
				for i in mi.mesh.get_surface_count():
					row[1] += maxi((mi.mesh as ArrayMesh).surface_get_array_index_len(i), (mi.mesh as ArrayMesh).surface_get_array_len(i))
		if row[0] > 0:
			out["n_" + str(c.name).trim_prefix("@")] = row
	print("DIGEST ", JSON.stringify(out))
