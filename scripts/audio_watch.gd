extends Node
## 持续响的声音和「状态变了」的小提示音（2026-12-15 超能学院音频接入）。audio_director.gd 开机时把它挂在自己下面。
## 没有合适调用点、或者要一直响的都在这里：每帧看一眼主角 / 关卡 / 主城的状态，用 Sfx.loop 续着循环音（不续了自己淡出），
## 状态一变放一声。只读别人的状态，不改任何玩法。
##   主角：脚步、飞行风声 + 加力火焰、残血心跳、冷却好了、锁定目标、原地复活
##   关卡：场景环境声、搜刮读条、撤离读条
##   主城：日夜环境声、能量核心、传送门、跃迁载入、擂台圆环、学生气泡、匹配中
## 距离按镜头算（Sfx.falloff）。故意不写 class_name。

const Sfx := preload("res://scripts/sfx.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")

const ST_GROUND := 0         # Player.St.GROUND / FLY
const ST_FLY := 2
const AMB := {"city": "amb_shibuya", "sfgate": "amb_sf", "tokyo_tower": "amb_tokyo", "nyc": "amb_nyc", "brawl": "amb_brawl"}
const AMB_DB := -15.0
const SEARCH := {"jar": "search_junk_loop", "herb": "search_med_loop", "grave": "search_safe_loop", "vault": "search_vault_loop", "urn": "search_pod_loop"}
const LOW_HP := 0.25

var main: Node
var stat := {"steps": 0, "ready": 0, "lock": 0, "respawn": 0}      # 自检看

static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _beat := Beat.new(2)
var _held := 0.0
var _loop_t := 0.0
var _step_d := 0.0
var _lock: Object
# [剑诀共用, 普通四槽, 觉醒四槽]，每格记录上一帧剩余时间和本轮最长值。
var _cds := PackedVector2Array()
var _kit_id := 0
var _air_id := 0
var _dead := false
var _ring := false
var _tag := -1


func _ready() -> void:
	_cds.resize(9)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	dt = _beat.due(dt)
	if dt < 0.0:
		return
	# 手机 / 网页：脚步、锁定这些隔帧看一次，循环音 50 毫秒续一次（断 320 毫秒才会停）
	var loops := true
	if _lean:
		_held += dt
		if (Engine.get_process_frames() & 1) == 1 and _held < 0.031:
			return
		dt = _held
		_held = 0.0
		_loop_t -= dt
		loops = _loop_t <= 0.0
		if loops:
			_loop_t = 0.05
	if main == null:
		return
	var player: Variant = main.get("player")
	if player == null or not is_instance_valid(player):
		return
	var level: Variant = main.get("level")
	if level != null and not is_instance_valid(level):
		level = null
	var hub: Variant = main.get("hub")
	if hub != null and not is_instance_valid(hub):
		hub = null
	if loops:
		if level != null:
			_level(level)
		elif hub != null and bool(hub.get("active")):
			_hub(hub, player)
		if hub != null:
			_warp(hub)
	if get_tree().paused:
		return
	_body(player, hub if level == null else null, dt)


# ---------- 主角 ----------

func _body(p: Variant, hub: Variant, dt: float) -> void:
	var dead := bool(p.get("dead"))
	if _dead and not dead:
		stat["respawn"] = int(stat["respawn"]) + 1
		Sfx.play("respawn", -6.0)
	_dead = dead
	if dead:
		_lock = null
		_cds.fill(Vector2.ZERO)
		return
	var st := int(p.get("st"))
	_steps(p, st, dt)
	var fl: Variant = p.get("flight")
	if st == ST_FLY and fl != null:
		# 风声跟着速度变大变尖；加力再叠一层火焰
		var base := maxf(float((p.get("realm") as Dictionary).get("speed", 30.0)), 1.0)
		var k := clampf(float(fl.call("speed")) / base, 0.0, 2.2)
		if k > 0.12:
			Sfx.loop("fly", "fly_loop", lerpf(-24.0, -10.0, minf(k / 1.4, 1.0)), 0.85 + 0.2 * k, 0.3)
		var heat := float(fl.get("heat"))
		if bool(fl.get("burn")) or heat > 0.55:
			Sfx.loop("fly_burn", "fly_burn_loop", lerpf(-20.0, -10.0, clampf(heat, 0.0, 1.0)), 0.95 + 0.12 * heat, 0.35)
	var ml: Variant = p.get("melee")
	if ml != null:
		var hk := float(ml.get("hp")) / 100.0
		if hk > 0.0 and hk < LOW_HP:
			Sfx.loop("low_hp", "low_hp_loop", lerpf(-8.0, -14.0, hk / LOW_HP), 1.0, 0.5)
	# 锁定换了目标
	var cam: Variant = p.get("cam")
	var lk: Variant = cam.get("lock") if cam != null else null
	var lo: Object = lk if is_instance_valid(lk) else null
	if lo != null and lo != _lock:
		stat["lock"] = int(stat["lock"]) + 1
		Sfx.play("lock_on", -17.0)
	_lock = lo
	_cooldowns(p)


## 技能冷却好了：只报 3 秒以上的冷却（短的会一直叮）
func _just_ready(slot: int, left: float) -> bool:
	var last := _cds[slot]
	if left > 0.0:
		_cds[slot] = Vector2(left, maxf(left, last.y))
		return false
	if last.x <= 0.0:
		return false
	_cds[slot] = Vector2.ZERO
	return last.x < 0.5 and last.y >= 3.0


func _cooldowns(p: Variant) -> void:
	var rdy := false
	var air: Variant = p.get("air")
	var aid := int(air.get_instance_id()) if is_instance_valid(air) else 0
	if aid != _air_id:
		_air_id = aid
		_cds[0] = Vector2.ZERO
	if aid != 0 and not air.cds.is_empty():
		rdy = _just_ready(0, float(air.cds[0]))
	var kit: Variant = p.get("kit")
	var kid := int(kit.get_instance_id()) if is_instance_valid(kit) else 0
	if kid != _kit_id:
		_kit_id = kid
		for slot in range(1, 9):
			_cds[slot] = Vector2.ZERO
	if kid != 0:
		var normal: Variant = kit.get("cds")
		var awake: Variant = kit.get("cds_aw")
		if normal is Array:
			for i in mini(normal.size(), 4):
				var base := _just_ready(1 + i, float(normal[i]))
				if not (awake is Array) or i >= awake.size():
					rdy = rdy or base
					continue
				var adv := _just_ready(5 + i, float(awake[i]))
				if base or adv:
					# 传承可逐槽觉醒。只在归零时查询当前槽，避免每帧查技能表。
					var use_aw := bool(kit.call("_aw", i)) if kit.has_method("_aw") else bool(kit.call("_awake"))
					if (adv if use_aw else base):
						rdy = true
	if rdy:
		stat["ready"] = int(stat["ready"]) + 1
		Sfx.play("skill_ready", -19.0)


## 脚步：按走过的路程算，一步多长跟着速度走
func _steps(p: Variant, st: int, dt: float) -> void:
	if st != ST_GROUND or not bool(p.call("is_on_floor")) or p.process_mode == Node.PROCESS_MODE_DISABLED:
		_step_d = 0.6
		return
	var v: Vector3 = p.velocity
	var spd := Vector2(v.x, v.z).length()
	if spd < 1.0:
		_step_d = 0.6
		return
	var stride := clampf(0.9 + spd * 0.13, 1.1, 4.5)
	_step_d += spd * dt / stride
	if _step_d < 1.0:
		return
	_step_d = fmod(_step_d, 1.0)
	stat["steps"] = int(stat["steps"]) + 1
	Sfx.play("step_hard", -21.0 + minf(spd * 0.3, 4.0), 1.0)


# ---------- 关卡 ----------

func _level(level: Variant) -> void:
	var id := str(main.get("_level_id"))
	var amb := str(AMB.get(id, ""))
	if amb != "":
		Sfx.loop("amb", amb, AMB_DB, 1.0, 1.5)
	if get_tree().paused:
		return
	var rd: Variant = level.get("raid")
	if rd == null or not is_instance_valid(rd):
		return
	var ek := float(rd.get("extract_k"))
	if ek > 0.02 and ek < 1.0:
		Sfx.loop("extract", "extract_loop", -11.0 + 5.0 * ek, 0.9 + 0.45 * ek, 0.3)
	if float(rd.get("search_k")) > 0.01:
		var sr: Variant = rd.get("search")
		if sr != null and is_instance_valid(sr):
			var act: Dictionary = sr.get("active")
			var snd := str(SEARCH.get(str(act.get("kind", "")), ""))
			if snd != "":
				Sfx.loop("search", snd, -8.0, 1.0, 0.15)


# ---------- 主城 ----------

func _hub(hub: Variant, player: Variant) -> void:
	var dn: Variant = hub.get("daynight")
	var night := float(dn.get("night")) if dn != null and is_instance_valid(dn) else 0.0
	# 黄昏两条叠着过渡
	if night < 0.95:
		Sfx.loop("amb", "amb_hub_day", AMB_DB + linear_to_db(maxf(1.0 - night, 0.05)), 1.0, 1.5)
	if night > 0.05:
		Sfx.loop("amb_n", "amb_hub_night", AMB_DB + linear_to_db(maxf(night, 0.05)), 1.0, 1.5)
	var campus: Variant = hub.get("campus")
	if campus != null and is_instance_valid(campus):
		var core: Variant = campus.get("_core_x")
		if core != null and is_instance_valid(core):
			Sfx.loop_at("core", "hub_core_loop", (core as Node3D).global_position, -12.0, 1.0, 12.0, 70.0, 0.6)
	var g := _near_gate(hub, player)
	if g.is_finite():
		Sfx.loop_at("gate", "hub_gate_loop", g, -11.0, 1.0, 9.0, 45.0, 0.5)
	var duel: Variant = hub.get("duel")
	if duel != null and is_instance_valid(duel):
		var ph := int(duel.get("phase"))
		if ph == 1:
			Sfx.loop("match", "duel_match_loop", -14.0, 1.0, 0.5)
		if ph > 0 and not _ring:
			Sfx.play("hub_ring_on", -8.0)
		_ring = ph > 0
	if get_tree().paused:
		return
	var people: Variant = hub.get("people")
	if people != null and is_instance_valid(people):
		var ti := int(people.get("_tag_i"))
		if ti >= 0 and ti != _tag:
			Sfx.play("hub_npc_pop", -15.0)
		_tag = ti


## 最近的那座传送门在哪
func _near_gate(hub: Variant, player: Variant) -> Vector3:
	var xs: Variant = hub.get("_gate_xf")
	var best := Vector3.INF
	if not (xs is Array):
		return best
	var pp: Vector3 = player.global_position
	var bd := 60.0
	for xf: Transform3D in xs:
		var d := xf.origin.distance_to(pp)
		if d < bd:
			bd = d
			best = xf.origin + Vector3.UP * 4.0
	return best


## 跃迁载入画面盖着的时候（进了关卡还会盖一小会儿，所以不看 hub.active）
func _warp(hub: Variant) -> void:
	var w: Variant = hub.get("warp")
	if w != null and is_instance_valid(w) and bool(w.visible):
		Sfx.loop("warp", "hub_warp_loop", -9.0, 1.0, 0.4)
