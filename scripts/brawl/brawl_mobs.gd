extends Node3D
## 万仙乱斗（2026-12-03）：大批量野兽（模拟大世界杀怪升级）。
## 用户：「场景中除了真人 ai 互相斗法外，还需要有随机出现的大批量野生生物，模拟大世界杀怪升级，合理利用对象池等技术，保证场景丝滑，性能稳定」
##   · 对象池：开场按上限把模型一次建好（每种若干只），死了不释放、收回池里；新的一群从池里取出来摆到随机地点（从地里冒出来 / 从天上飞下来）
##   · 成群：一群 5~9 只围着群心游荡，群心慢慢挪；挨打的那只（和附近的）会逃 / 反扑主角
##   · 远近分档：AnimationPlayer 改成手动推进，近处每帧、远处隔几帧推一次（推的时候把攒下的时间一起推）；再远只挪位置不推动画；
##     太远（VIS_FAR）整只隐藏
##   · 谁打死的给谁修为（AI 的 gain_xp、主角的 level.on_player_kill）
## 故意不写 class_name。

const CM := preload("res://scripts/creature_model.gd")
const Crit := preload("res://scripts/crit.gd")      # 2026-12-14 通用暴击

const KINDS := [
	{"key": "wolf_sand", "name": "沙狼", "h": 1.35, "walk": 3.2, "run": 10.0, "hp": 26.0, "fly": false, "herd": [5, 8], "w": 3.0},
	{"key": "scorpion", "name": "岩蝎", "h": 1.05, "walk": 2.6, "run": 7.5, "hp": 34.0, "fly": false, "herd": [4, 7], "w": 2.0},
	{"key": "gel_mutant", "name": "灵胶怪", "h": 1.5, "walk": 2.0, "run": 6.0, "hp": 40.0, "fly": false, "herd": [3, 6], "w": 1.5},
	{"key": "bat", "name": "血蝠", "h": 0.95, "walk": 5.0, "run": 13.0, "hp": 16.0, "fly": true, "herd": [6, 9], "w": 2.0},
]
const FIELD_R := 150.0
const VIS_FAR := 230.0
const RESPAWN_GAP := 1.2         # 两群之间至少隔多久补一群

var level: Node3D
var player: Player
var director: Node
var mobile := false
var cap := 64
var live: Array = []             # 场上活着的（含正在死的）
var stat := {"kills": 0, "spawned": 0, "herds": 0, "anim_steps": 0}
var ready_done := false          # 池子建好了（这之前 _process 不补群）
var _old_shadows := true


func _exit_tree() -> void:
	CM.shadows = _old_shadows

var _pool := {}                  # key → Array[Mob]（收着的）
var _herds: Array = []           # {c: 群心, v: 群心速度, kind, mobs: []}
var _spawn_t := 0.0
var _cam_pos := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _frame := 0
var _lod_far := [35.0, 80.0, 150.0]
var _vis_far := VIS_FAR


class Mob extends Node3D:
	var mgr: Node
	var kind: Dictionary
	var key := ""
	var h := 1.0
	var hp := 30.0
	var hp_max := 30.0
	var alive := false
	var model: Node3D
	var anim: AnimationPlayer
	var clips: Dictionary = {}
	var meshes: Array = []
	var herd: Dictionary = {}
	var off := Vector3.ZERO      # 在群里的站位（相对群心）
	var vel := Vector3.ZERO
	var state := 0               # 0 游荡 · 1 逃 · 2 扑主角 · 3 受击 · 4 死 · 5 冒出来
	var st_t := 0.0
	var cur := ""
	var lod := 0
	var acc := 0.0
	var yaw := 0.0
	var flash := 0.0
	var flash_mat: StandardMaterial3D
	var foe: Node3D = null
	var bite_cd := 0.0
	var fly_h := 0.0

	func is_alive() -> bool:
		return alive and state != 4
	func is_hostile() -> bool:
		return true
	func is_broken() -> bool:
		return false
	func is_downed() -> bool:
		return false
	func is_player() -> bool:
		return false
	func is_airborne() -> bool:
		return fly_h > 1.0
	func is_launched() -> bool:
		return false
	func center() -> Vector3:
		return global_position + Vector3(0.0, h * 0.5, 0.0)
	func aim_point() -> Vector3:
		return center()
	func hit_radius() -> float:
		return h * 0.35
	func velocity() -> Vector3:
		return vel
	func hp_ratio() -> float:
		return hp / hp_max
	func posture_ratio() -> float:
		return 0.0
	func state_name() -> String:
		return str(kind.get("name", "野兽"))
	func begin_deathblow() -> void:
		pass
	func deathblow_hit(_d: Vector3) -> void:
		pass
	func chip_colors() -> Array:
		return [Color(0.6, 0.5, 0.4), Color(0.4, 0.32, 0.26)]
	func air_hit(a: Node3D, info: Dictionary) -> int:
		return mgr.call("player_hit", self, a, info)
	func receive_hit(a: Node3D, info: Dictionary) -> int:
		return mgr.call("player_hit", self, a, info)
	func brawl_hit(src: Node3D, units: float, dir: Vector3, _kb: float, _lift: float, _fin := false) -> void:
		mgr.call("hurt", self, units * 16.0, dir, src)      # 修士一两招就能收掉一只（野兽是给人刷的）


var slice_us := 14000            # 建池子时一帧最多花多久（载入时分帧建，见 brawl_director）
var build_ms := 0.0
var slice_max_us := 0           # 分帧建的时候最长的一片（自检看后台建场会不会卡一下）
var _slice_t0 := 0


func _slice() -> void:
	if Time.get_ticks_usec() - _slice_t0 > slice_us:
		slice_max_us = maxi(slice_max_us, Time.get_ticks_usec() - _slice_t0)
		await get_tree().process_frame
		while level != null and is_instance_valid(level) and bool(level.get("hold")):
			await get_tree().process_frame
		_slice_t0 = Time.get_ticks_usec()


## 协程（brawl_level.prewarm 里 await）：一次把池子建满，再铺开场的几群
func setup(n: int) -> void:
	var t0 := Time.get_ticks_usec()
	_slice_t0 = t0
	_rng.randomize()
	cap = n
	if mobile:
		_lod_far = [28.0, 60.0, 110.0]
	else:
		# 2026-12-03 第三轮：电脑档拉远（用户：「pc端不要做限制，lod拉远点」）
		_lod_far = [80.0, 170.0, 320.0]
		_vis_far = 520.0
	_old_shadows = CM.shadows
	CM.shadows = not mobile
	# 按权重分配各种的池子大小，一次建好
	var wsum := 0.0
	for k: Dictionary in KINDS:
		wsum += float(k["w"])
	for k: Dictionary in KINDS:
		if not CM.has(str(k["key"])):
			continue
		var cnt := int(ceil(float(cap) * float(k["w"]) / wsum)) + 2
		var arr: Array = []
		_pool[str(k["key"])] = arr
		for i in cnt:
			var m := _build(k)
			if m != null:
				arr.append(m)
			await _slice()
	# 开场就铺满大半
	var tries := 0
	while live.size() < int(cap * 0.85) and tries < 40:
		tries += 1
		_spawn_herd(true)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	ready_done = true
	# 投不投影是建模型那一刻读的全局开关：建完就还原（2026-12-03 第三轮起这一关在主城里后台建、建完一直留着，别改着别人的）
	CM.shadows = _old_shadows


func _build(k: Dictionary) -> Mob:
	var m := Mob.new()
	m.mgr = self
	m.kind = k
	m.key = str(k["key"])
	m.h = float(k["h"])
	m.name = "Mob_%s_%d" % [m.key, get_child_count()]
	add_child(m)
	var holder := Node3D.new()
	m.add_child(holder)
	var pd := CM.place(m.key, holder, not mobile)
	if pd.is_empty():
		m.queue_free()
		return null
	m.model = holder
	m.anim = pd["anim"]
	m.clips = pd["clips"]
	m.meshes = pd["meshes"]
	var bb: AABB = pd["aabb"]
	var sc := m.h / maxf(bb.size.y, 0.05)
	holder.scale = Vector3.ONE * sc
	holder.position.y = -bb.position.y * sc
	if m.anim != null:
		m.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	m.flash_mat = StandardMaterial3D.new()
	m.flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	m.visible = false
	m.process_mode = Node.PROCESS_MODE_DISABLED
	return m


func _take(key: String) -> Mob:
	var arr: Array = _pool.get(key, [])
	return arr.pop_back() if not arr.is_empty() else null


func _give_back(m: Mob) -> void:
	m.alive = false
	m.visible = false
	m.process_mode = Node.PROCESS_MODE_DISABLED
	m.remove_from_group("enemies")
	live.erase(m)
	(_pool[m.key] as Array).append(m)


func _pick_kind() -> Dictionary:
	var tot := 0.0
	for k: Dictionary in KINDS:
		if (_pool.get(str(k["key"]), []) as Array).size() > 0:
			tot += float(k["w"])
	if tot <= 0.0:
		return {}
	var r := _rng.randf() * tot
	for k: Dictionary in KINDS:
		if (_pool.get(str(k["key"]), []) as Array).size() > 0:
			r -= float(k["w"])
			if r <= 0.0:
				return k
	return {}


## 补一群：随机一处（离主角不太近，开场的可以在视野里）
func _spawn_herd(instant: bool) -> void:
	var k := _pick_kind()
	if k.is_empty():
		return
	var room := cap - live.size()
	var want := _rng.randi_range(int(k["herd"][0]), int(k["herd"][1]))
	var n := mini(want, mini(room, (_pool[str(k["key"])] as Array).size()))
	if n < 3:
		return
	var c := Vector3.ZERO
	for _t in 12:
		var ang := _rng.randf() * TAU
		c = Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(22.0, FIELD_R * 0.75)      # 离乱战近些：猎妖的修士和主角都看得见（手机档野兽少，撒满一百五十米就太稀）
		if player == null or Vector2(c.x - player.global_position.x, c.z - player.global_position.z).length() > 30.0:
			break
	var herd := {"c": c, "v": Vector3.ZERO, "t": 0.0, "kind": k, "mobs": [], "fly": bool(k["fly"])}
	for i in n:
		var m := _take(str(k["key"]))
		if m == null:
			break
		var ang2 := float(i) / float(n) * TAU + _rng.randf_range(-0.3, 0.3)
		m.off = Vector3(cos(ang2), 0.0, sin(ang2)) * _rng.randf_range(1.6, 4.5)
		m.herd = herd
		m.hp_max = float(k["hp"])
		m.hp = m.hp_max
		m.alive = true
		m.state = 0 if instant else 5
		m.st_t = 0.0
		m.foe = null
		m.flash = 0.0
		m.vel = Vector3.ZERO
		m.fly_h = _rng.randf_range(3.5, 7.0) if bool(k["fly"]) else 0.0
		m.yaw = _rng.randf() * TAU
		m.process_mode = Node.PROCESS_MODE_INHERIT
		m.visible = true
		m.add_to_group("enemies")
		var p := c + m.off
		p.y = m.fly_h
		if not instant:
			p.y = (m.fly_h + 25.0) if bool(k["fly"]) else -m.h * 1.2      # 飞的从天上落下来、走的从地里冒出来
		m.global_position = p
		m.rotation.y = m.yaw
		m.model.scale = m.model.scale.abs()
		_play(m, "idle")
		(herd["mobs"] as Array).append(m)
		live.append(m)
		stat["spawned"] = int(stat["spawned"]) + 1
	if not instant and director != null and n > 0 and c.distance_to(_cam_pos) < 90.0:
		Vfx.shockwave(c + Vector3(0.0, 0.3, 0.0), Vector3.UP, Color(0.8, 0.6, 1.0), 2.4)
	_herds.append(herd)
	stat["herds"] = int(stat["herds"]) + 1


func _play(m: Mob, role: String, speed := 1.0) -> void:
	if m.anim == null or not m.clips.has(role):
		return
	var nm := str(m.clips[role])
	if m.cur == nm:
		m.anim.speed_scale = speed
		return
	m.cur = nm
	m.anim.play(nm, 0.15)
	m.anim.speed_scale = speed
	if role == "death" or role == "hurt":
		m.anim.seek(0.0, true)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	var t_us := Time.get_ticks_usec()
	_tick_all(dt)
	stat["us_m"] = int(stat.get("us_m", 0)) + Time.get_ticks_usec() - t_us


func _tick_all(dt: float) -> void:
	dt = minf(dt, 0.1)
	_frame += 1
	var c3 := get_viewport().get_camera_3d()
	if c3 != null:
		_cam_pos = c3.global_position
	_spawn_t -= dt
	if ready_done and _spawn_t <= 0.0 and live.size() < cap - 3:
		_spawn_t = RESPAWN_GAP
		_spawn_herd(false)
	for hd: Dictionary in _herds.duplicate():
		_tick_herd(hd, dt)
	for m: Mob in live.duplicate():
		_tick_mob(m, dt)


func _tick_herd(hd: Dictionary, dt: float) -> void:
	var ms: Array = hd["mobs"]
	ms = ms.filter(func(x: Mob) -> bool: return x.herd == hd and x.alive)
	hd["mobs"] = ms
	if ms.is_empty():
		_herds.erase(hd)
		return
	hd["t"] = float(hd["t"]) - dt
	if float(hd["t"]) <= 0.0:
		hd["t"] = _rng.randf_range(3.0, 7.0)
		var c: Vector3 = hd["c"]
		var tgt := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
		if c.length() > FIELD_R * 0.85:
			tgt = (-c).normalized()
		var k: Dictionary = hd["kind"]
		hd["v"] = tgt * float(k["walk"]) * (0.0 if _rng.randf() < 0.25 else 1.0)
	hd["c"] = (hd["c"] as Vector3) + (hd["v"] as Vector3) * dt


func _tick_mob(m: Mob, dt: float) -> void:
	m.st_t += dt
	m.bite_cd -= dt
	var d := m.global_position.distance_to(_cam_pos)
	var l := 3
	for i in 3:
		if d < float(_lod_far[i]):
			l = i
			break
	m.lod = l
	var vis := d < _vis_far and m.state != 4
	if m.visible != vis:
		m.visible = vis
	var k: Dictionary = m.kind
	var p := m.global_position
	match m.state:
		5:      # 冒出来 / 落下来
			var goal := m.fly_h
			p.y = move_toward(p.y, goal, dt * (22.0 if m.fly_h > 0.0 else 3.2))
			if absf(p.y - goal) < 0.02:
				m.state = 0
			m.global_position = p
		0, 1, 2:
			var want := Vector3.ZERO
			var spd := float(k["walk"])
			if m.state == 2 and _foe_ok(m):
				var to: Vector3 = m.foe.global_position - p
				var dy := absf(to.y - p.y) if m.fly_h <= 0.0 else 0.0
				to.y = 0.0
				spd = float(k["run"])
				if to.length() < 1.8 + m.h * 0.4 and dy < 4.0:
					want = Vector3.ZERO
					if m.bite_cd <= 0.0:
						m.bite_cd = 1.4
						_bite(m)
				else:
					want = to.normalized() * spd
				if m.st_t > 9.0 or to.length() > 40.0:
					m.state = 0
			elif m.state == 1:
				spd = float(k["run"])
				var away := p - (m.foe.global_position if m.foe != null and is_instance_valid(m.foe) else p - Vector3.FORWARD)
				away.y = 0.0
				want = away.normalized() * spd
				if m.st_t > 2.5:
					m.state = 0
			else:
				var home: Vector3 = (m.herd.get("c", p) as Vector3) + m.off
				var to2 := home - p
				to2.y = 0.0
				if to2.length() > 0.6:
					want = to2.normalized() * minf(spd * (1.0 + to2.length() * 0.15), float(k["run"]))
			m.vel = m.vel.lerp(want, 1.0 - exp(-5.0 * dt))
			p += m.vel * dt
			if p.length() > FIELD_R + 30.0:
				p = p.normalized() * (FIELD_R + 30.0)
			var hv := Vector2(m.vel.x, m.vel.z)
			if m.fly_h > 0.0:
				p.y = m.fly_h + sin(m.st_t * 3.0 + float(m.get_instance_id() % 7)) * 0.5
			else:
				p.y = 0.0
			m.global_position = p
			if hv.length() > 0.3:
				m.yaw = lerp_angle(m.yaw, atan2(-m.vel.x, -m.vel.z) + PI, 1.0 - exp(-8.0 * dt))
				m.rotation.y = m.yaw
			var sp := hv.length()
			if m.fly_h > 0.0:
				_play(m, "run" if sp > 2.0 else "idle", 1.0)
			elif sp > float(k["walk"]) * 1.3:
				_play(m, "run", clampf(sp / float(k["run"]), 0.7, 1.4))
			elif sp > 0.4:
				_play(m, "walk", clampf(sp / float(k["walk"]), 0.6, 1.5))
			else:
				_play(m, "idle")
		3:      # 受击
			p += m.vel * dt
			m.vel = m.vel.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * dt))
			p.y = m.fly_h if m.fly_h > 0.0 else 0.0
			m.global_position = p
			if m.st_t > 0.35:
				m.state = 2 if _foe_ok(m) else 1      # 挨了打：扑回去咬（主角也好、修士也好）
				m.st_t = 0.0
		4:      # 死
			p += m.vel * dt
			m.vel = m.vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * dt))
			if m.fly_h > 0.0:
				p.y = maxf(p.y - dt * 9.0 * m.st_t * 2.0, 0.0)
			elif m.st_t > 1.1:
				p.y -= dt * 1.6      # 沉进地里
			m.global_position = p
			if m.st_t > 2.0:
				_give_back(m)
				return
	# 受击闪
	if m.flash > 0.0:
		m.flash = maxf(m.flash - dt * 6.0, 0.0)
		m.flash_mat.albedo_color.a = m.flash * 0.8
		if m.flash <= 0.0:
			for mi: MeshInstance3D in m.meshes:
				mi.material_overlay = null
	# 动画：手动推进（远处隔几帧推一次）
	if m.anim != null and m.visible:
		m.acc += dt
		var every: int = [1, 2, 4, 8][l]
		if (_frame + m.get_instance_id()) % every == 0:
			m.anim.advance(m.acc)
			m.acc = 0.0
			stat["anim_steps"] = int(stat["anim_steps"]) + 1


## 野兽在追的人还在不在（主角没死 / 修士没倒）
func _foe_ok(m: Mob) -> bool:
	var f: Node3D = m.foe
	if f == null or not is_instance_valid(f) or not f.is_inside_tree():
		return false
	if f == player:
		return not player.dead
	return not f.has_method("is_alive") or bool(f.call("is_alive"))


func _bite(m: Mob) -> void:
	_play(m, "attack")
	m.cur = ""
	if m.foe != player:
		# 咬修士：一口小伤（修士那边谁咬我打谁，就近收拾野兽）
		var f: Node3D = m.foe
		if f != null and is_instance_valid(f) and f.has_method("brawl_hit") and m.global_position.distance_to(f.global_position) < 4.5 + m.h * 0.4:
			var d2 := f.global_position - m.global_position
			d2.y = 0.0
			f.call("brawl_hit", m, 0.12, d2.normalized() if d2.length_squared() > 1e-4 else Vector3.FORWARD, 2.0, 0.0)
		return
	if player == null or player.dead or m.global_position.distance_to(player.global_position) > 3.2 + m.h * 0.4:
		return
	var dir := (player.global_position - m.global_position)
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var info := {"dmg": 2.2, "dir": dir, "kb": 3.0, "heavy": false, "ranged": false, "contact": player.center(), "launch": "", "air": false, "stop": 0.04}
	if player.st == Player.St.AIR:
		player.air.receive_attack(m, info)
	else:
		player.melee.receive_attack(m, info)


# ====================================================================
# 挨打 / 死
# ====================================================================

## 主角打的：info.dmg 按主角境界的 base 折成单位再换成野兽的血
func player_hit(m: Mob, a: Node3D, info: Dictionary) -> int:
	if not m.is_alive():
		return -1
	var base := maxf(player.hero_base(), 1.0) if player != null else 1.0
	var raw := float(info.get("dmg", 8.0))
	var crit := false
	if Crit.mine(a):      # 2026-12-14 通用暴击：本机主角打的才掷
		raw = Crit.hit(raw)
		crit = Crit.take()
	var units := raw / base
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	Vfx.damage_number(m.center() + Vector3(0.0, 0.6, 0.0), EnemyDummy.shown_dmg(m, raw),
			Color(1.0, 0.85, 0.5) if bool(info.get("heavy", false)) else Color.WHITE, {"crit": crit})
	hurt(m, units * 14.0, dir, a)
	return 0


func hurt(m: Mob, pts: float, dir: Vector3, src: Node3D) -> void:
	if not m.is_alive():
		return
	stat["hurt"] = int(stat.get("hurt", 0)) + 1
	m.hp -= pts
	m.flash = 1.0
	for mi: MeshInstance3D in m.meshes:
		mi.material_overlay = m.flash_mat
	var fd := Vector3(dir.x, 0.0, dir.z)
	fd = fd.normalized() if fd.length_squared() > 1e-4 else Vector3.FORWARD
	if m.hp <= 0.0:
		_kill(m, fd, src)
		return
	m.vel = fd * 5.0
	m.state = 3
	m.st_t = 0.0
	m.foe = src
	_play(m, "hurt")
	# 同群的：一起扑上去（AI 打的也一样：修士被一群狼围着砍，才像在大世界里杀怪）；胆小的散开逃
	for o: Mob in (m.herd.get("mobs", []) as Array):
		if o != m and o.is_alive() and o.state <= 1:
			o.foe = src
			o.state = 2 if (src == player or _rng.randf() < 0.75) else 1
			o.st_t = 0.0


func _kill(m: Mob, dir: Vector3, src: Node3D) -> void:
	m.state = 4
	m.st_t = 0.0
	m.vel = dir * 4.0
	m.remove_from_group("enemies")
	_play(m, "death")
	stat["kills"] = int(stat["kills"]) + 1
	if m.global_position.distance_to(_cam_pos) < 90.0:
		# 2026-12-15 死亡换成彩色闪烁 + 电子分解：拍替身放，本体藏着走完原来的 2 秒再回池（_lod 不会把死的重新显出来）
		if Vfx.glitch_death(m):
			m.visible = false
		else:
			Vfx.ribbon_burst(m.center(), Vector3.UP, Color(0.75, 0.9, 1.0), 6, 5.0, 120.0, 0.35)
	if src == player:
		if level != null and level.has_method("on_player_kill"):
			level.call("on_player_kill", "mob", m)
	elif src != null and is_instance_valid(src) and src.has_method("gain_xp"):
		src.call("gain_xp", 22.0)


## AI 的招式顺带打到的（brawl_fighter._land）：pos 半径 r 以内的都挨（skip = 那一下的主目标，已经单独结算过）
func area_hit(pos: Vector3, r: float, units: float, dir: Vector3, src: Node3D, skip: Node3D = null) -> void:
	var r2 := (r + 1.0) * (r + 1.0)
	for m: Mob in live.duplicate():
		if m == skip or not m.is_alive():
			continue
		if m.center().distance_squared_to(pos) < r2:
			hurt(m, units * 16.0, (m.center() - pos).normalized() if m.center().distance_squared_to(pos) > 0.01 else dir, src)


## 离 p 最近的一只（AI 猎妖用）
func nearest(p: Vector3, max_d: float) -> Node3D:
	var best: Node3D = null
	var bd := max_d * max_d
	for m: Mob in live:
		if not m.is_alive() or m.state == 5:
			continue
		var d2 := m.global_position.distance_squared_to(p)
		if d2 < bd:
			bd = d2
			best = m
	return best


func alive_count() -> int:
	var n := 0
	for m: Mob in live:
		if m.is_alive():
			n += 1
	return n
