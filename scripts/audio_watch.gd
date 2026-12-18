extends Node
## 持续响的声音和「状态变了」的小提示音（2026-12-15 超能学院音频接入）。audio_director.gd 开机时把它挂在自己下面。
## 没有合适调用点、或者要一直响的都在这里：每帧看一眼主角 / 关卡 / 主城的状态，用 Sfx.loop 续着循环音（不续了自己淡出），
## 状态一变放一声。只读别人的状态，不改任何玩法。
##   主角：脚步、飞行风声 + 加力火焰、残血心跳、冷却好了、锁定目标、原地复活
##   关卡：场景环境声、搜刮读条、撤离读条
##   主城：日夜环境声、温室、能量核心、传送门、跃迁载入、擂台圆环、学生气泡、匹配中
## 距离按镜头算（Sfx.falloff）。故意不写 class_name。

const Sfx := preload("res://scripts/sfx.gd")

const ST_GROUND := 0         # Player.St.GROUND / FLY
const ST_FLY := 2
const AMB := {"city": "amb_shibuya", "sfgate": "amb_sf", "tokyo_tower": "amb_tokyo", "nyc": "amb_nyc", "brawl": "amb_brawl"}
const AMB_DB := -15.0
const SEARCH := {"jar": "search_junk_loop", "herb": "search_med_loop", "grave": "search_safe_loop", "vault": "search_vault_loop", "urn": "search_pod_loop"}
const LOW_HP := 0.25

var main: Node
var stat := {"steps": 0, "ready": 0, "lock": 0, "respawn": 0}      # 自检看

var _step_d := 0.0
var _lock: Object
var _cds := {}               # 冷却名 → 上一帧剩多少
var _dead := false
var _ring := false
var _tag := -1
var _soft := false
var _soft_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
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
		_cds.clear()
		return
	var st := int(p.get("st"))
	_steps(p, hub, st, dt)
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
func _cooldowns(p: Variant) -> void:
	var rdy := false
	for nm: String in ["air", "kit"]:
		var o: Variant = p.get(nm)
		if o == null or not is_instance_valid(o):
			continue
		var cds: Variant = o.get("cds")
		if not (cds is Array):
			continue
		# 剑诀三式共用一个冷却：只看第一个
		var n := mini((cds as Array).size(), 1 if nm == "air" else 4)
		for i in n:
			var key := nm + str(i)
			var left := float((cds as Array)[i])
			var e: Array = _cds.get(key, [0.0, 0.0])      # [上一帧剩多少, 这一轮最长]
			if left > float(e[0]):
				e[1] = left
			if left <= 0.0 and float(e[0]) > 0.0 and float(e[0]) < 0.5 and float(e[1]) >= 3.0:
				rdy = true
			e[0] = left
			if left <= 0.0:
				e[1] = 0.0
			_cds[key] = e
	if rdy:
		stat["ready"] = int(stat["ready"]) + 1
		Sfx.play("skill_ready", -19.0)


## 脚步：按走过的路程算，一步多长跟着速度走
func _steps(p: Variant, hub: Variant, st: int, dt: float) -> void:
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
	_soft_t -= dt
	if _step_d < 1.0:
		return
	_step_d = fmod(_step_d, 1.0)
	stat["steps"] = int(stat["steps"]) + 1
	if _soft_t <= 0.0:
		_soft_t = 0.5
		_soft = hub != null and str(hub.get("area")) == "farm"
	Sfx.play("step_soft" if _soft else "step_hard", -21.0 + minf(spd * 0.3, 4.0), 1.0)


# ---------- 关卡 ----------

func _level(level: Variant) -> void:
	var id := str(main.get("_level_id"))
	var amb := str(AMB.get(id, "amb_sim" if id.begins_with("tutor") else ""))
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
	if str(hub.get("area")) == "farm" or (hub as Node).has_method("_abode_open") and bool(hub.call("_abode_open")):
		Sfx.loop("amb", "amb_greenhouse", AMB_DB, 1.0, 1.2)
	else:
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
