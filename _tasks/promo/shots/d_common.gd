extends "res://_tasks/promo/promo_base.gd"
## 「大世界战斗线」各镜头共用的辅助（前缀 d_）：静场、摆怪、让主角自己打、保命。

var rd: Node                 # raid_manager（level.raid）
var Data: GDScript
var quiet := false           # 每帧压住导演 / 精英 / 天地异动 / 对手修士的自动刷新
var no_rival := true
var god := false             # 主角不掉血（气血每帧拉回）
var mp_full := true
var _fight_on := false


func _process(delta: float) -> bool:
	if rd != null and is_instance_valid(rd):
		if quiet:
			rd.set("_credits", 0.0)
			rd.set("_wave_t", 999.0)
			rd.set("_elite_t", 999.0)
			rd.set("_event_t", 999.0)
		if no_rival:
			rd.set("_rival_t", 999.0)
	if player != null and is_instance_valid(player):
		if god and player.get("melee") != null:
			player.melee.hp = maxf(player.melee.hp, 80.0)
		if mp_full and player.get("realm") != null:
			player.mp = maxf(player.mp, float((player.realm as Dictionary).get("mp", 100.0)) * 0.9)
	return super(delta)


func boot_raid(level_id: String, realm: int, hero: String) -> void:
	Data = load("res://scripts/raid_data.gd")
	set_realm(realm)
	set_hero(hero)
	var lv := await enter_level(level_id)
	rd = lv.get("raid")
	quiet = true
	say("raid ok level=%s realm=%d hero=%s pos=%s" % [level_id, realm, hero, str(player.global_position)])


func ground(x: float, z: float) -> float:
	return float(rd.call("_ground", x, z))


func on_ground(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, ground(x, z) + up, z)


func clear_mobs() -> void:
	for mb: Variant in (rd.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mb as Node).queue_free()
	(rd.get("_mobs") as Array).clear()
	for f: Variant in (rd.get("_rivals") as Array).duplicate():
		if is_instance_valid(f):
			(f as Node).queue_free()
	(rd.get("_rivals") as Array).clear()


func spawn(idx: int, pos: Vector3, elite := false, hp_k := 1.0, ri := -1) -> Node3D:
	if ri < 0:
		ri = int(Data.call("region_at", pos.x, pos.z))
	var p := on_ground(pos.x, pos.z)
	var mb: Node3D = rd.call("_spawn_mob", idx, ri, p, elite, -1, hp_k)
	(rd.get("_mobs") as Array).append(mb)
	return mb


## 定住一只怪（不追不扑），受击表现照常
func hold(mb: Variant) -> void:
	if is_instance_valid(mb):
		mb.set("_cd", 99.0)
		mb.set("_slam_cd", 99.0)


## 传送主角并等地形加载
func tp(pos: Vector3, yaw := 0.0, settle := 2.5) -> void:
	player.call("force_ground")
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.set("yaw", yaw)
	await wait(settle)
	var gy := ground(pos.x, pos.z)
	player.global_position = Vector3(pos.x, gy + 0.2, pos.z)
	await wait(0.4)


func air_up() -> void:
	for _k in 6:
		if int(player.get("st")) == 3 or bool(player.call("is_air_combat")):
			break
		player.call("enter_air_combat")
		await wait(0.5)


func alive(n: Variant) -> bool:
	if not is_instance_valid(n):
		return false
	if n.has_method("is_alive"):
		return bool(n.call("is_alive"))
	return true


func nearest(list: Array) -> Node3D:
	var best: Node3D = null
	var bd := 1.0e9
	for n: Variant in list:
		if alive(n):
			var d: float = (n as Node3D).global_position.distance_to(player.global_position)
			if d < bd:
				bd = d
				best = n
	return best


## 让主角自己打 list 里的东西 secs 秒：连点攻击，skills = [[时刻, 技能序号], …]（-1 = 觉醒）
func brawl(list: Array, secs: float, skills: Array = [], gap := 0.24, dodge_every := 0.0) -> void:
	var air: Node = player.get("air")
	var t := 0.0
	var next_atk := 0.0
	var next_dodge := dodge_every
	var si := 0
	while t < secs:
		var tg := nearest(list)
		if tg == null:
			break
		if not bool(player.call("is_air_combat")):
			player.call("enter_air_combat")
		air.set("target", tg)
		air.set("_engage", 99.0)
		if si < skills.size() and t >= float(skills[si][0]):
			var k := int(skills[si][1])
			si += 1
			if k < 0:
				air.set("awaken", 100.0)
				air.call("press_awaken")
			elif player.get("kit") != null:
				(player.get("kit") as Node).call("press", k)
			next_atk = t + 0.5
		elif dodge_every > 0.0 and t >= next_dodge:
			next_dodge = t + dodge_every
			Input.action_press("move_right" if randf() < 0.5 else "move_left")
			player.call("request_blink")
			await frames(6)
			Input.action_release("move_right")
			Input.action_release("move_left")
			t += 6.0 / FPS
		elif t >= next_atk:
			air.call("press_attack")
			next_atk = t + gap
		await process_frame
		t += 1.0 / FPS


## 走到某处（地面，按住前进键；镜头跟随机位平滑转向目标，turn = 每秒最多转多少弧度）
func walk_to(pos: Vector3, stop_r := 1.4, timeout := 6.0, turn := 3.2) -> void:
	var n := int(timeout * FPS)
	Input.action_press("move_forward")
	while n > 0:
		var d := pos - player.global_position
		d.y = 0.0
		if d.length() < stop_r:
			break
		var want := atan2(-d.x, -d.z)
		var cur := float(cam.get("yaw"))
		var diff := wrapf(want - cur, -PI, PI)
		cam.set("yaw", cur + clampf(diff, -turn / FPS, turn / FPS))
		await process_frame
		n -= 1
	Input.action_release("move_forward")


## 两个人对打时的机位：以两人中点为心，机位绕着走（yaw0 起、每秒转 rate 弧度），距离跟着两人的间距放开
func cam_two(a: Node3D, b: Node3D, yaw0: float, rate := 0.12, h := 1.6, fov := 46.0, dmin := 7.5, spread := 0.95, blend := 0.0) -> void:
	var st := {"m": Vector3.INF, "d": dmin}
	cam_fn(func(t: float) -> Dictionary:
		if not is_instance_valid(a) or not is_instance_valid(b):
			return {}
		var pa := a.global_position + Vector3(0, 1.0, 0)
		var pb := b.global_position + Vector3(0, 1.0, 0)
		var mid := (pa + pb) * 0.5
		var want := maxf(dmin, pa.distance_to(pb) * spread + 4.0)
		if (st["m"] as Vector3) == Vector3.INF:
			st["m"] = mid
			st["d"] = want
		st["m"] = (st["m"] as Vector3).lerp(mid, 1.0 - exp(-(1.0 / FPS) / 0.18))
		var dn: float = st["d"]
		st["d"] = lerpf(dn, want, 1.0 - exp(-(1.0 / FPS) / (0.25 if want > dn else 0.9)))
		var yaw := yaw0 + rate * t
		var dd: float = st["d"]
		return guard({"pos": (st["m"] as Vector3) + Vector3(sin(yaw) * dd, h, cos(yaw) * dd), "look": st["m"], "fov": fov}, st), blend)


## （AirMelee.A：IDLE 0 / ATTACK 2 / SMASH 4 / DASH 11；AirFoe.S.DEAD = 11）
## 主角按规则自己和 e 对打 secs 秒（照 main._spark_duel 的假玩家简化）：冲上去连点、偶尔护体 / 蓄力 / 带方向、
## 看到提示有几成会瞬身、被打飞会受身；skills = [[时刻, 技能序号], …]（-1 = 觉醒）。e 死了提前结束
var duel_stop := false
func duel(e: Node3D, secs: float, skills: Array = [], keep_e := 0.0) -> void:
	var air: Node = player.get("air")
	var t := 0.0
	var think := 0.0
	var guard_until := -1.0
	var dir_until := -1.0
	var si := 0
	duel_stop = false
	e.set("ai_enabled", true)
	while t < secs and not duel_stop and is_instance_valid(e) and int(e.get("state")) != 11:
		t += 1.0 / FPS
		think -= 1.0 / FPS
		if keep_e > 0.0 and float(e.get("hp")) < float(e.get("hp_max")) * keep_e:
			e.set("hp", float(e.get("hp_max")) * keep_e)
		if not bool(player.call("is_air_combat")):
			player.call("enter_air_combat")
		air.set("target", e)
		air.set("_engage", 99.0)
		var st := int(air.get("state"))
		if guard_until > 0.0 and t >= guard_until:
			guard_until = -1.0
			air.call("release_guard")
		if dir_until > 0.0 and t >= dir_until:
			dir_until = -1.0
			Input.action_release("move_forward")
			Input.action_release("move_right")
		if si < skills.size() and t >= float(skills[si][0]) and (st == 0 or st == 2):
			var k := int(skills[si][1])
			si += 1
			if k < 0:
				air.set("awaken", 100.0)
				air.call("press_awaken")
			elif player.get("kit") != null:
				(player.get("kit") as Node).call("press", k)
			think = 0.5
		elif think <= 0.0:
			think = 0.12
			var d: float = (player.call("center") as Vector3).distance_to(e.call("center"))
			if bool(air.call("can_burst")):
				if randf() < 0.3:
					air.call("press_guard")
					air.call("release_guard")
			elif bool(air.call("vanish_cue")) and guard_until < 0.0:
				if randf() < 0.45:
					air.call("try_vanish_press")
			elif bool(air.call("counter_ready")):
				air.call("press_attack")
			elif bool(air.call("is_blown")):
				if bool(air.call("can_blink")) and randf() < 0.3:
					player.call("request_blink")
			elif st == 11:
				if d < 16.0 and randf() < 0.4:
					air.call("press_attack")
			elif st == 0 and d > 9.0 and not bool(e.call("is_launched")):
				air.set("demo_dash", true)
			elif st == 0 or st == 2 or st == 4:
				air.set("demo_dash", false)
				var r := randf()
				if st == 0 and r < 0.06 and not bool(e.call("is_launched")):
					air.call("press_guard")
					guard_until = t + 0.6
				elif st == 0 and r < 0.16 and not bool(e.call("is_launched")):
					air.call("demo_heavy", ["fwd", "up", "down"][randi() % 3], 0.45)
				else:
					if r > 0.8 and dir_until < 0.0:
						Input.action_press("move_forward" if r > 0.9 else "move_right")
						dir_until = t + 0.25
					air.call("press_attack")
		await process_frame
	air.set("demo_dash", false)
	air.call("release_guard")
	Input.action_release("move_forward")
	Input.action_release("move_right")


## 新图（沙海 / 天工）里的传送：高度问 _floor（有洞窟 / 多层）
func tp3(pos: Vector3, yaw := 0.0, settle := 2.0) -> void:
	player.call("force_ground")
	player.global_position = pos + Vector3(0, 0.3, 0)
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.set("yaw", yaw)
	await wait(settle)
	player.global_position = Vector3(pos.x, float(rd.call("_floor", pos.x, pos.z, pos.y + 1.0)) + 0.1, pos.z)
	await wait(0.3)


func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## 地面高差：(x, z) 周围 r 米内最高 − 最低（只看地形）
func flat_at(x: float, z: float, r: float) -> float:
	var lo := 1.0e9
	var hi := -1.0e9
	var s := -r
	while s <= r:
		var t := -r
		while t <= r:
			var h := ground(x + s, z + t)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			t += 4.0
		s += 4.0
	return hi - lo


## 周围 r 米内方块摆出来的东西（墙 / 殿 / 大石）最高高出地面多少（要地块已经加载）
func solid_over(x: float, z: float, r: float) -> float:
	var worst := 0.0
	var s := -r
	while s <= r:
		var t := -r
		while t <= r:
			var g := ground(x + s, z + t)
			worst = maxf(worst, float(rd.call("_floor", x + s, z + t, g + 40.0)) - g)
			t += 3.0
		s += 3.0
	return worst


## 在第 ri 个区域里找一块平整、没有建筑的开阔地（先按地形粗筛，再传过去等地块加载后查实心盒子），把主角放过去，返回场地中心
func find_site(ri: int, seed_v := 7, tries := 6) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var dir: Vector2 = Data.REGIONS[ri]["dir"]
	var cands: Array = []
	for _i in 600:
		var q: Vector2
		if ri == 0:
			var a := rng.randf() * TAU
			q = Vector2(cos(a), sin(a)) * rng.randf_range(130.0, 330.0)
		else:
			q = dir * rng.randf_range(540.0, 880.0) + dir.orthogonal() * rng.randf_range(-240.0, 240.0)
		if int(Data.call("region_at", q.x, q.y)) != ri:
			continue
		var f := flat_at(q.x, q.y, 24.0)
		if f < 2.6:
			cands.append([f, q])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := Vector3.INF
	var best_s := 1.0e9
	var n := 0
	for c: Array in cands:
		var q2: Vector2 = c[1]
		var p := on_ground(q2.x, q2.y)
		await tp(p, 0.0, 2.6)
		var so := solid_over(q2.x, q2.y, 24.0)
		say("site r%d cand (%.0f, %.1f, %.0f) flat=%.2f solid=%.1f" % [ri, p.x, p.y, p.z, float(c[0]), so])
		if so < best_s:
			best_s = so
			best = p
		n += 1
		if so < 1.6 or n >= tries:
			break
	if best == Vector3.INF:
		best = on_ground(dir.x * 650.0, dir.y * 650.0)
	say("site r%d -> (%.0f, %.1f, %.0f) solid=%.1f" % [ri, best.x, best.y, best.z, best_s])
	return best


# ---------- 遮挡 ----------

func _world() -> Object:
	var lv: Variant = m.get("level")
	if lv == null or not is_instance_valid(lv):
		return null
	return (lv as Node).get("world")


## a → b 这条线有没有被地形 / 方块摆的东西（柱子、墙、台基）挡住
func seg_blocked(a: Vector3, b: Vector3) -> bool:
	var w := _world()
	for i in range(1, 9):
		var p := a.lerp(b, float(i) / 8.0)
		if ground(p.x, p.z) > p.y - 0.15:
			return true
		if w != null and float(w.call("solid_h", p.x, p.z, p.y + 0.1)) > p.y:
			return true
	return false


## (x, z) 周围 r 米内方块摆的东西最高高出地面多少（要地块已加载；大世界用 world.solid_h）
func solids_near(x: float, z: float, r: float) -> float:
	var w := _world()
	if w == null:
		return 0.0
	var worst := 0.0
	var s := -r
	while s <= r:
		var t := -r
		while t <= r:
			var g := ground(x + s, z + t)
			worst = maxf(worst, float(w.call("solid_h", x + s, z + t, g + 30.0)) - g)
			t += 2.0
		s += 2.0
	return worst


## 机位被挡住时往看的点收（st 是这条镜头程序自己的状态字典，存平滑后的收缩比例）
func guard(d: Dictionary, st: Dictionary) -> Dictionary:
	if d.is_empty():
		return d
	var pos: Vector3 = d["pos"]
	var look: Vector3 = d["look"]
	var want := 1.0
	if seg_blocked(look, pos):
		want = 0.35
		for t: float in [0.85, 0.7, 0.55, 0.42]:
			var q := look + (pos - look) * t + Vector3(0, (1.0 - t) * 2.5, 0)
			if not seg_blocked(look, q):
				want = t
				break
	var k: float = st.get("gk", 1.0)
	k = lerpf(k, want, 1.0 - exp(-(1.0 / FPS) / (0.1 if want < k else 0.7)))
	st["gk"] = k
	if k < 0.995:
		d["pos"] = look + (pos - look) * k + Vector3(0, (1.0 - k) * 2.5, 0)
	return d


## 带遮挡回避的环绕（参数同 cam_orbit）
func orbit_g(center: Variant, r0: float, r1: float, h0: float, h1: float, yaw0: float, yaw1: float, dur: float,
		fov0 := 55.0, fov1 := 55.0, look_up := 1.0, mode := "io", blend := 0.0) -> void:
	var st := {}
	cam_fn(func(t: float) -> Dictionary:
		var u := _ez(t / maxf(dur, 0.001), mode)
		# 基类的 _pt 对已释放的节点会报错（怪死后尸身被回收）：这里自己取，节点没了就停在它最后的位置
		var c: Vector3 = st.get("c", Vector3.ZERO)
		if typeof(center) == TYPE_VECTOR3:
			c = center
		elif is_instance_valid(center):
			c = (center as Node3D).global_position
		st["c"] = c
		var r := lerpf(r0, r1, u)
		var yaw := lerpf(yaw0, yaw1, u)
		return guard({"pos": c + Vector3(sin(yaw) * r, lerpf(h0, h1, u), cos(yaw) * r), "look": c + Vector3(0, look_up, 0), "fov": lerpf(fov0, fov1, u)}, st), blend)
