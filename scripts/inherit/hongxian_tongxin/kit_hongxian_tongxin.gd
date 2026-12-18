extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「红线同心」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/hongxian_tongxin/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 HongxianTongxinKit），air_melee._layer_moves = def_hongxian_tongxin.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里起飞行物 / 冲刺 / 收线 / 结契；之后都在 _tick 里按状态算。
##
## 核心「红线」（_links，一条 = {tgt, t, used, blinks, last, grace, thread, pvp, tug}）：E 射中 = 连上 LINK_T 秒（觉醒 E 最多 3 个）。连着的时候：
##   · 同伤（hurt_hook）：我受到的伤害（气血条点数 ÷ U2HP = 单位）× 25%（真人 20%）同时打在他身上（连了几个人就平分）
##   · 回响：我的招打中别人时，他也挨 30%（_hit_e）；打中的就是他本人则不回响（同心结改成 +0.15）。同伤 + 回响一次连结合计封顶 LINK_CAP 单位
##   · 线长（drive_move）：离他 ≥ 13 米时去掉往外的速度；摇杆往外推 = 拔河（我按 ×0.4 往外挪，每 0.4 秒把他拽 1.5 米）；他超过 14 米被拽回来
##   · 扯断：被连的人 1.5 秒内连闪两次（位置一帧跳 4 米 / 速度 ≥ 30，朝我冲过来的不算）；或到时
## 真人（PLAN 第四节的退路，2026-12-02 实测）：0 伤害的拽人脉冲在对面会进受击硬直（air_melee.receive_attack → _hurt），所以对真人不发脉冲 ——
##   拔河只是我走不出去；他跑出 14.5 米 = 线自己断 + 线弹回去抽他一下（WHIP_U，轻硬直）。设计里的「减速 1 秒」没有通用接口（ext.sup 会带上佛掌神识压制的画面），见 DESIGN「待补接口」。
## 3C：cam_req.focus = 连着的人（取景中心往两人中点挪、按距离拉远）。联机：第 17 位 = 连着人；连谁 / 断由 FX_LINK 定。号段 1930~1959。故意不写 class_name。

const Def := preload("res://scripts/inherit/hongxian_tongxin/def_hongxian_tongxin.gd")
const Look := preload("res://scripts/inherit/hongxian_tongxin/look_hongxian_tongxin.gd")
const HtFx := preload("res://scripts/inherit/hongxian_tongxin/ht_fx.gd")
const HtThread := preload("res://scripts/inherit/hongxian_tongxin/ht_thread.gd")
const HtBody := preload("res://scripts/inherit/hongxian_tongxin/ht_body.gd")

const FX0 := 1930
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_SHOT := FX0 + 2      # 红线飞行：pos 出手点，dir = 终点 − 出手点，roll = 秒数 + 1000 × 觉醒
const FX_LINK := FX0 + 3      # 连上 / 断开：pos 被连的人，dir = 我 − 他，roll = 1 连 · 0 断 · 2 扯断 + 1000 × 觉醒
const FX_KNOT := FX0 + 4      # 心结：pos，roll = 半径 + 1000 × 觉醒
const FX_BRIDGE := FX0 + 5    # 鹊桥：pos 起点，dir = 终点 − 起点，roll = 秒数 + 1000 × 觉醒
const FX_SWING := FX0 + 6     # 抡甩：pos 中心，dir 甩出方向，roll 1000 = 觉醒
const FX_PULSE := FX0 + 7     # 回响 / 同伤的心形光：pos 我，dir = 他 − 我，roll 0 回响 · 1 同伤
const FX_PACT := FX0 + 8      # 生死契：pos 我，roll = 秒数

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.3
const E_SPD := 55.0
const E_RANGE := 22.0
const E_W := 0.8
const LINK_T := 6.0
const PULL_U := 0.3
const PULL_D := 6.0
const PULL_CD := 5.0
const AE_N := 3
const AE_SPREAD := 0.349      # ±20°
const AE_MAX := 3
const Z_U := 0.55
const Z_R := 3.5
const Z_AHEAD := 2.0
const Z_BONUS := 0.15
const AZ_U := 0.5
const AZ_R := 4.0
const Q_U := 0.55
const Q_RANGE := 14.0
const Q_T := 0.3
const Q_FWD := 9.0
const AQ_U := 0.5
const AQ_BACK_U := 0.3
const AQ_BACK_T := 0.35
const R_REEL := 0.45           # 收线（线绷直发亮、铃响）—— 这一段里他闪现一次就扯断（PvP 实测：躲的窗口要 ≥ 0.4 秒）
const R_PULL_U := 0.35
const R_FLING_U := 0.55
const R_FLING_D := 11.0
const AR_T := 2.5
const AR_SYNC := 1.0
const AR_SYNC_PVP := 0.5
const AR_DR := 0.3
const AR_U := 1.8
const AR_R := 4.0
const PACT_CAP := 1.5         # 生死契里同伤每人封顶（单位）
const ECHO_K := 0.3
const SYNC_K := 0.25
const SYNC_PVP := 0.2
const LINK_CAP := 0.6
const U2HP := 10.0            # 同伤换算：1 单位 ≈ 气血条（百分制）10 点（同白幽遁形）
const TETHER := 14.0
const TETHER_SOFT := 13.0
const TUG_K := 0.4
const TUG_GAP := 0.4
const TUG_PULL := 1.5
const BLINK_V := 30.0
const BLINK_WIN := 1.5
const BLINK_SPAN := 0.15       # 按这么长一段的位移认「闪」
const BLINK_D := 5.0
const BLINK_HURT := 0.8        # 他刚打过我：这段时间里他的突进 / 追身都是在进攻，不是往外闪
const WHIP_U := 0.1

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位）
const U := [[E_U, E_U], [Z_U, AZ_U], [Q_U, AQ_U + AQ_BACK_U], [R_PULL_U + R_FLING_U, AR_U]]

var _links: Array = []
var _shots: Array = []
var _yanks: Array = []        # 拽线 / 拉回：[目标, 剩几米, gen]
var _dash := {}
var _reel := {}
var _pact := {}
var _e_mode := ""             # 这一下 E 是 shoot 还是 yank（_cast 时定，_commit 改冷却）
var _flings: Array = []       # 甩飞：[目标, 起点, 方向, 已过秒, gen]
var _tug_frame := -10
var _tug_t := 0.0
var _hurt_at := -10.0          # 我上一次挨打（本机钟）：挨打后 BLINK_HURT 秒里他的快速位移不算「闪」


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


func _pvp(e: Node3D) -> bool:
	return is_instance_valid(e) and bool(player.air._pvp(e))


# ---------- 红线（连结）----------

func linked() -> Array:
	var out: Array = []
	for L: Dictionary in _links:
		if is_instance_valid(L["tgt"]) and Proj.alive(L["tgt"]):
			out.append(L["tgt"])
	return out


func _link_of(e: Node3D) -> Dictionary:
	for L: Dictionary in _links:
		if L["tgt"] == e:
			return L
	return {}


## 镜头 / 线长看最近的那一个
func _primary() -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for L: Dictionary in _links:
		var e: Variant = L["tgt"]
		if not is_instance_valid(e):
			continue
		var d := (e as Node3D).global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = L
	return best


func _link(e: Node3D, aw: bool) -> void:
	var L := _link_of(e)
	if not L.is_empty():
		L["t"] = LINK_T
		return
	var cap := AE_MAX if aw else 1
	while _links.size() >= cap:
		_unlink(_links[0], "replace")
	var th := HtThread.make(player, e, aw, 0.16)
	_links.append({"tgt": e, "t": LINK_T, "used": 0.0, "pact_used": 0.0, "blinks": [], "last": Proj.aim_of(e), "grace": 0.3,
		"thread": th, "pvp": _pvp(e), "aw": aw})
	HtFx.link_pop(Proj.aim_of(e), aw)
	HeroFx.send(player, FX_LINK, Proj.aim_of(e), player.center() - Proj.aim_of(e), 1.0 + (1000.0 if aw else 0.0))
	Look.set_form(player.hero, true, _look_aw())
	_st("link")


## why：time 到时 · blink 他连闪两次扯断 · far 真人跑出线长 · fling 红线劫甩出去 · pact 生死契到时 · replace 被新的顶掉 · end 传承结束
func _unlink(L: Dictionary, why: String) -> void:
	if not _links.has(L):
		return
	_links.erase(L)
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node).call("cut")
	var e: Variant = L["tgt"]
	if is_instance_valid(e):
		var snap := why == "blink" or why == "far"
		HeroFx.send(player, FX_LINK, Proj.aim_of(e as Node3D), player.center() - Proj.aim_of(e as Node3D), (2.0 if snap else 0.0))
	if _links.is_empty() and player.hero != null:
		Look.set_form(player.hero, false, false)
	_st("unlink_" + why)


func _unlink_all(why: String) -> void:
	for L: Dictionary in _links.duplicate():
		_unlink(L, why)


## 不受熟练 / 觉醒影响的「单位」伤害（同伤用：按我掉的血换算，不该再乘一遍熟练）
func _raw_hit(e: Node3D, su: float, extra := {}) -> int:
	var k := float(player.fruit.call("dmg_k", _pvp(e)))
	var d := player.center() - Proj.aim_of(e)
	var info := {"dmg": float(player.call("hero_base")) * su / maxf(k, 0.01), "kb": 0.5, "stun": 0.15, "pstun": 0.1, "heavy": false,
		"dir": (-d.normalized() if d.length_squared() > 0.01 else Vector3.UP), "contact": Proj.aim_of(e), "echo": true}
	info.merge(extra, true)
	return _hit_one(e, info)


## 我的招打中 e：打完之后，连着的别的人各挨 ECHO_K（回响，一次连结合计封顶 LINK_CAP）
func _hit_e(e: Node3D, u: float, info: Dictionary) -> int:
	var one := info.duplicate()
	one["dmg"] = units(u)
	if not one.has("contact"):
		one["contact"] = Proj.aim_of(e)
	var r := _hit_one(e, one)
	if r < 0:
		return r
	var others := 0
	for L0: Dictionary in _links:
		if L0["tgt"] != e:
			others += 1
	for L: Dictionary in _links:
		var t: Variant = L["tgt"]
		if t == e or not is_instance_valid(t) or not Proj.alive(t as Node3D):
			continue
		var eu := minf(u * ECHO_K / float(maxi(others, 1)), LINK_CAP - float(L["used"]))      # 连了几个人按人平分
		if eu <= 0.001:
			continue
		_hit_one(t as Node3D, {"dmg": units(eu), "kb": 0.5, "stun": 0.15, "pstun": 0.1, "heavy": false, "dir": Vector3.UP, "contact": Proj.aim_of(t as Node3D), "echo": true})
		L["used"] = float(L["used"]) + eu
		var th: Variant = L.get("thread")
		if th != null and is_instance_valid(th):
			(th as Node).call("pulse")
		HeroFx.send(player, FX_PULSE, player.center(), Proj.aim_of(t as Node3D) - player.center(), 0.0)
		_st("echo")
	return r


## 拽真人的击退速度：对面 air_melee 受击的 _push 每秒减 30 → 位移 ≈ kb² / 60（同引魂铃 _pull_kb）。拽线拉近 min(6, 距离 − 2) 米、收线拽到身前 2 米左右
## （PvP 实测第一版拽线定死 kb 14 = 只拉近 3.3 米、收线 16 = 4.3 米，和设计的「拽 6 米 / 一把拽到身边」差太多）
static func _pull_kb(dist: float) -> float:
	return clampf(sqrt(60.0 * maxf(dist, 0.0)), 5.0, 26.0)


## 把非真人目标挪到 to（木桩 / 野怪：直接拉；不低于地面）
func _move_to(e: Node3D, to: Vector3) -> void:
	if not is_instance_valid(e) or _pvp(e):
		return
	var feet_off := e.global_position - Proj.aim_of(e)
	var p := to + feet_off
	p.y = maxf(p.y, floor_y(p))
	e.global_position = p


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _reel.is_empty() or not _dash.is_empty():
		return false
	var air := player.air
	match i:
		0:
			_e_mode = "yank" if not aw and not _links.is_empty() else "shoot"
			return air.kit_move("ht31_ae" if aw else "ht31_e", near_target(E_RANGE), false, false)
		1:
			return air.kit_move("ht31_az" if aw else "ht31_z", near_target(6.0), false, false)
		2:
			var p := _primary()
			return air.kit_move("ht31_aq" if aw else "ht31_q", p["tgt"] if not p.is_empty() else null, false, false)
		3:
			if aw:
				return air.kit_move("ht31_ar", near_target(E_RANGE), false, false)
			var p2 := _primary()
			return air.kit_move("ht31_r", p2["tgt"] if not p2.is_empty() else near_target(E_RANGE), false, false)
	return false


## 拽线的冷却短一点（5 秒）
func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	if i == 0 and not aw and _e_mode == "yank":
		cds[0] = PULL_CD


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			if _e_mode == "yank" and not _links.is_empty():
				_yank()
			else:
				_shoot(aim_dir(near_target(E_RANGE)), false, "")
		"ae":
			var f := aim_dir(near_target(E_RANGE))
			for k in AE_N:
				_shoot(f.rotated(Vector3.UP, AE_SPREAD * float(k - 1)), true, "")
		"z":
			_knot_cast(false)
		"az":
			_knot_cast(true)
		"q":
			_bridge_cast(false)
		"aq":
			_bridge_cast(true)
		"r":
			var p := _primary()
			if p.is_empty():
				_shoot(aim_dir(near_target(E_RANGE)), false, "reel")      # 没连着：先射一根，连上就接着收线
			else:
				_reel_begin(p)
		"ar":
			_pact_begin()


# ---------- 小工具 ----------

func _hand() -> Vector3:
	var h := HtFx.hand_of(player)
	return h if h != Vector3.INF else player.center()


func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return HtBody.of(player.hero)


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	HtFx.knot(player.center(), 2.5, aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	HtFx.knot(player.center(), 2.5, _look_aw())


# ---------- E 牵丝红线（飞行物）/ 拽线 ----------

func _shoot(dir: Vector3, aw: bool, then: String) -> void:
	var from := _hand()
	var f := dir.normalized() if dir.length_squared() > 1e-4 else player.air._fwd()
	var bell := HtFx.sprite(from, 0.45, 2, aw, 3.0)
	var th := HtThread.make(player, null, aw, 0.09, false)
	if th != null:
		th.call("set_b", from)
	_shots.append({"p": from, "dir": f, "left": E_RANGE, "aw": aw, "gen": _gen, "bell": bell, "thread": th, "then": then, "hint": _cone_target(from, f, E_RANGE, 0.26)})
	HeroFx.send(player, FX_SHOT, from, f * E_RANGE, E_RANGE / E_SPD + (1000.0 if aw else 0.0))
	Sfx.play("inh_hongxian_tongxin_sig", -3.0)
	_st("shot")


## 这根线朝着的那个人（自己的 ±half 弧度锥里、最近的；千里姻缘三根各找各的）
func _cone_target(from: Vector3, f: Vector3, r: float, half: float) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or Proj.hidden(e):
			continue
		var d := Proj.aim_of(e) - from
		var l := d.length()
		if l > r + Proj.body_r(e) or l < 0.01:
			continue
		var a := Vector2(f.x, f.z).angle_to(Vector2(d.x, d.z))
		if absf(a) > half:
			continue
		if l < bd:
			bd = l
			best = e
	return best


func _tick_shots(dt: float) -> void:
	for s: Dictionary in _shots.duplicate():
		if int(s["gen"]) != _gen:
			_shot_end(s)
			continue
		var p: Vector3 = s["p"]
		var dir: Vector3 = s["dir"]
		var h: Variant = s.get("hint")
		if h != null and is_instance_valid(h) and Proj.alive(h as Node3D):
			dir = dir.slerp((Proj.aim_of(h as Node3D) - p).normalized(), minf(1.0, dt * 1.5)).normalized()      # 只轻轻追（远处侧闪躲得开）
			s["dir"] = dir
		var step := minf(E_SPD * dt, float(s["left"]))
		var q := p + dir * step
		var hit: Node3D = null
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var t := clampf((ec - p).dot(dir) / maxf(step, 1e-4), 0.0, 1.0)
			if ec.distance_to(p + dir * step * t) <= E_W + Proj.body_r(e):
				hit = e
				break
		s["p"] = q
		s["left"] = float(s["left"]) - step
		var bell: Variant = s.get("bell")
		if bell != null and is_instance_valid(bell):
			(bell as Node3D).global_position = q
		var th: Variant = s.get("thread")
		if th != null and is_instance_valid(th):
			(th as Node).call("set_b", q)
		if hit != null:
			var aw := bool(s["aw"])
			var guarded := _guarding(hit, dir)      # 联机木偶：本机的 _hit_one 只拿得到 0，挡没挡要自己看
			var r := _hit_e(hit, E_U, {"kb": 2.0, "stun": 0.3, "pstun": 0.2, "heavy": false, "dir": dir})
			if r == 0 and not guarded:
				_link(hit, aw)
				if str(s["then"]) == "reel":
					_reel_begin(_link_of(hit))
			else:
				_st("shot_blocked")
			_shot_end(s)
		elif float(s["left"]) <= 0.01:
			_st("shot_miss")
			_shot_end(s)


## 真人（联机木偶）正举着护体、正面朝着这根线：他那边的受击结算会判「挡下」（掉一点血、不硬直），线不连上。
## 本机这边 remote_player.air_hit 只回 0（结算在对面），所以照他同步过来的姿势名（f_guard / 各英雄的 xx_guard）和朝向自己判，
## 朝向规则同 air_melee.receive_attack 的 front（_fwd · 来向 < 0.3）
func _guarding(e: Node3D, dir: Vector3) -> bool:
	if not is_instance_valid(e) or not e.has_method("pvp_peer"):
		return false
	var rg: Variant = e.get("rig")
	if rg == null or not str((rg as Object).get("last_name")).contains("guard"):
		return false
	var vis: Variant = e.get("visual")
	if not (vis is Node3D):
		return true
	var fwd := Basis(Vector3.UP, (vis as Node3D).rotation.y) * Vector3.FORWARD
	var fl := Vector3(dir.x, 0.0, dir.z)
	return fl.length_squared() < 1e-4 or fwd.dot(fl.normalized()) < 0.3


func _shot_end(s: Dictionary) -> void:
	_shots.erase(s)
	var bell: Variant = s.get("bell")
	if bell != null and is_instance_valid(bell):
		(bell as Node).queue_free()
	var th: Variant = s.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node).call("cut")


## 拽线：把最近那个连着的人往我这边拽 PULL_D 米 + PULL_U、硬直 0.3
func _yank() -> void:
	var L := _primary()
	if L.is_empty():
		return
	var e: Node3D = L["tgt"]
	var to_me := player.center() - Proj.aim_of(e)
	_hit_e(e, PULL_U, {"kb": _pull_kb(minf(PULL_D, to_me.length() - 2.0)) if L["pvp"] else 2.0, "stun": 0.3, "pstun": 0.3, "heavy": false,
			"dir": to_me.normalized() if to_me.length_squared() > 0.01 else Vector3.UP})
	if not bool(L["pvp"]):
		_yanks.append([e, minf(PULL_D, maxf(to_me.length() - 1.6, 0.0)), _gen, 0.15])
	L["grace"] = 0.5
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node3D).set("taut", 1.0)
		var tw := (th as Node3D).create_tween()
		tw.tween_property(th, "taut", 0.0, 0.4).set_delay(0.15)
	Sfx.play("elem_thread_cast", -6.0, 0.97)
	_st("yank")


func _tick_yanks(dt: float) -> void:
	for y: Array in _yanks.duplicate():
		var e: Variant = y[0]
		if int(y[2]) != _gen or not is_instance_valid(e) or float(y[1]) <= 0.01:
			_yanks.erase(y)
			continue
		var c := Proj.aim_of(e as Node3D)
		var to_me := player.center() - c
		var step := minf(float(y[1]), float(y[1]) * dt / maxf(float(y[3]), 0.01) + 0.0001)
		step = minf(step, PULL_D / 0.15 * dt)
		y[1] = float(y[1]) - step
		_move_to(e as Node3D, c + to_me.normalized() * step)


# ---------- Z 同心结 / 觉醒 Z 心心相印 ----------

func _knot_cast(aw: bool) -> void:
	if aw:
		var centers: Array = [player.center()]
		for t in linked():
			centers.append(Proj.aim_of(t))
		for c: Vector3 in centers:
			var n := hit_area(c, AZ_R, {"dmg": units(AZ_U), "kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": false})
			HtFx.knot(c, AZ_R, true)
			HeroFx.send(player, FX_KNOT, c, Vector3.UP, AZ_R + 1000.0)
			if n > 0:
				_st("knot_hit", n)
		player.cam.add_trauma(0.2)
		_st("knot")
		return
	var fwd := aim_dir(near_target(6.0))
	var c2 := player.center() + Vector3(fwd.x, 0.0, fwd.z).normalized() * Z_AHEAD
	var n2 := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or Proj.aim_of(e).distance_to(c2) > Z_R + Proj.body_r(e):
			continue
		var d := Proj.aim_of(e) - c2
		var info := {"kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "dir": (d.normalized() if d.length_squared() > 0.01 else fwd)}
		var u := Z_U
		if not _link_of(e).is_empty():
			u += Z_BONUS      # 他就在圈里：同心加成，不回响
			_st("knot_bonus")
		if _hit_e(e, u, info) >= 0:
			n2 += 1
	HtFx.knot(c2, Z_R, false)
	HeroFx.send(player, FX_KNOT, c2, Vector3.UP, Z_R)
	player.cam.add_trauma(0.15)
	if n2 > 0:
		Combat.hitstop(0.04, 0.03)
		_st("knot_hit", n2)
	_st("knot")


# ---------- Q 鹊桥 / 觉醒 Q 鹊桥仙 ----------

func _bridge_cast(aw: bool) -> void:
	var L := _primary()
	var from := player.global_position
	if L.is_empty():
		var f := player.cam.flat_forward() as Vector3
		_dash = {"kind": "free", "from": from, "dir": f, "left": Q_FWD, "t": 0.0, "gen": _gen, "aw": aw}
		HeroFx.send(player, FX_BRIDGE, player.center(), f * Q_FWD, Q_T + (1000.0 if aw else 0.0))
		HtFx.bridge(player.center(), player.center() + f * Q_FWD, aw)
		_st("bridge_free")
		return
	var e: Node3D = L["tgt"]
	_dash = {"kind": "to", "tgt": e, "from": from, "t": 0.0, "gen": _gen, "aw": aw, "L": L}
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node3D).set("taut", 1.0)
	HeroFx.send(player, FX_BRIDGE, player.center(), Proj.aim_of(e) - player.center(), Q_T + (1000.0 if aw else 0.0))
	HtFx.bridge(player.center(), Proj.aim_of(e), aw)
	_st("bridge")


func _tick_dash(dt: float) -> void:
	if _dash.is_empty():
		return
	var air := player.air
	var mid := air.move_id
	if int(_dash["gen"]) != _gen or air.state != air.A.ATTACK or (mid != "ht31_q" and mid != "ht31_aq"):
		_dash_end()
		return
	_dash["t"] = float(_dash["t"]) + dt
	var t := float(_dash["t"])
	match str(_dash["kind"]):
		"free":
			# 按真实走了多远算（帧率低时最后一帧那一大步当帧就清零、没走 —— 飞花遁影 PvP 实测踩到的坑，这里同样改掉）
			var dir: Vector3 = _dash["dir"]
			var moved := (player.global_position - (_dash["from"] as Vector3)).dot(dir)
			if moved >= Q_FWD - 0.05:
				if moved > Q_FWD + 0.05:
					player.global_position -= dir * (moved - Q_FWD)
				_dash_end()
			else:
				_dash["left"] = Q_FWD - moved
				air.drive_vel = dir * (Q_FWD / Q_T)
		"to":
			var e: Variant = _dash.get("tgt")
			if not is_instance_valid(e) or not Proj.alive(e as Node3D):
				_dash_end()
				return
			var ec := Proj.aim_of(e as Node3D)
			var me := player.center()
			var flat := Vector3(ec.x - me.x, 0.0, ec.z - me.z)
			var goal := ec - (flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD) * 1.3
			var left_t := maxf(Q_T - t, dt)
			air.drive_vel = ((goal - me) / left_t).limit_length(70.0)
			if t >= Q_T or me.distance_to(goal) < 0.5:
				air.drive_vel = Vector3.ZERO
				if me.distance_to(goal) > 0.6:
					_snap_by(goal - me)      # 帧率低时时间到了还没冲到：剩下的一下补齐（落脚那一脚要踩在他身上）
				var aw := bool(_dash["aw"])
				var r := _hit_e(e as Node3D, AQ_U if aw else Q_U, {"kb": 4.0, "stun": 0.4, "pstun": 0.4, "heavy": true, "dir": flat.normalized() if flat.length_squared() > 1e-4 else Vector3.UP})
				HtFx.stomp(ec, aw)
				blast(Vector3(ec.x, floor_y(ec), ec.z), 1.4, 0.4)
				player.cam.add_trauma(0.22)
				if r >= 0:
					Combat.hitstop(0.05, 0.03)
					_st("bridge_hit")
				var L: Dictionary = _dash.get("L", {})
				var th: Variant = L.get("thread")
				if th != null and is_instance_valid(th):
					(th as Node3D).set("taut", 0.0)
				if aw:
					# 鹊桥仙：再冲回起点，把他一起拖回来
					_dash = {"kind": "back", "tgt": e, "from": player.global_position, "to": _dash["from"], "t": 0.0, "gen": _gen, "aw": true, "L": L,
						"off": Proj.aim_of(e as Node3D) - player.center()}
					if not L.is_empty():
						L["grace"] = AQ_BACK_T + 0.4
					HeroFx.send(player, FX_BRIDGE, player.center(), (_dash["to"] as Vector3) - player.global_position, AQ_BACK_T + 1000.0)
				else:
					_dash_end()
		"back":
			var e2: Variant = _dash.get("tgt")
			var to: Vector3 = _dash["to"]
			var me2 := player.global_position
			var left_t2 := maxf(AQ_BACK_T - t, dt)
			air.drive_vel = ((to - me2) / left_t2).limit_length(70.0)
			if is_instance_valid(e2) and Proj.alive(e2 as Node3D) and not _pvp(e2 as Node3D):
				_move_to(e2 as Node3D, player.center() + (_dash["off"] as Vector3) * 0.6)
			if t >= AQ_BACK_T or me2.distance_to(to) < 0.5:
				air.drive_vel = Vector3.ZERO
				if me2.distance_to(to) > 0.6:
					_snap_by(to - me2)
				if is_instance_valid(e2) and Proj.alive(e2 as Node3D):
					var back := (to - (_dash["from"] as Vector3))
					_hit_e(e2 as Node3D, AQ_BACK_U, {"kb": 16.0 if _pvp(e2 as Node3D) else 2.0, "stun": 0.5, "pstun": 0.4, "heavy": false,
						"dir": back.normalized() if back.length_squared() > 0.01 else Vector3.UP})
					HtFx.stomp(Proj.aim_of(e2 as Node3D), true)
				_st("bridge_back")
				_dash_end()


## 冲刺补齐：人整个挪 delta（不低于地面）
func _snap_by(delta: Vector3) -> void:
	var p := player.global_position + delta
	p.y = maxf(p.y, floor_y(p) + 0.1)
	player.global_position = p


func _dash_end() -> void:
	if _dash.is_empty():
		return
	var L: Dictionary = _dash.get("L", {})
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node3D).set("taut", 0.0)
	_dash = {}
	if player != null and is_instance_valid(player):
		player.air.drive_vel = Vector3.ZERO


# ---------- R 红线劫 ----------

func _reel_begin(L: Dictionary) -> void:
	if L.is_empty():
		return
	_reel = {"L": L, "tgt": L["tgt"], "t": 0.0, "ph": 0, "gen": _gen, "dir": player.cam.flat_forward(), "p0": Proj.aim_of(L["tgt"] as Node3D)}
	L["grace"] = 1.2
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node3D).set("taut", 1.0)
		(th as Node3D).set("shake", 0.05)
	Sfx.play("chip", -6.0, 2.6)
	_st("reel")


func _tick_reel(dt: float) -> void:
	if _reel.is_empty():
		return
	var e: Variant = _reel.get("tgt")
	var L: Dictionary = _reel["L"]
	if int(_reel["gen"]) != _gen or not is_instance_valid(e) or not Proj.alive(e as Node3D) or not _links.has(L):
		_reel_end()
		return
	_reel["t"] = float(_reel["t"]) + dt
	var t := float(_reel["t"])
	var ph := int(_reel["ph"])
	var pvp := _pvp(e as Node3D)
	var me := player.center()
	if ph == 0 and Proj.aim_of(e as Node3D).distance_to(_reel["p0"]) > 3.0:
		# 收线那一下最脆：他一闪（挪出 3 米）线就绷断
		_st("reel_snap")
		_reel_end()
		_unlink(L, "blink")
		return
	if ph == 0 and t >= R_REEL:
		# 拽过来
		_reel["ph"] = 1
		var to_me := me - Proj.aim_of(e as Node3D)
		_hit_e(e as Node3D, R_PULL_U, {"kb": _pull_kb(to_me.length() - 2.0) if pvp else 1.0, "stun": 0.9, "pstun": 0.5, "heavy": false,
				"dir": to_me.normalized() if to_me.length_squared() > 0.01 else Vector3.UP})
		if not pvp:
			_move_to(e as Node3D, me + (_reel["dir"] as Vector3) * 1.8)
		var th: Variant = L.get("thread")
		if th != null and is_instance_valid(th):
			(th as Node3D).set("shake", 0.0)
		Sfx.play("elem_thread_cast", -5.0, 0.94)
		_st("reel_pull")
	elif ph == 1 and t >= R_REEL + 0.12 and t < R_REEL + 0.5:
		# 抡：绕我一圈
		if not pvp:
			var u := (t - R_REEL - 0.12) / 0.38
			var f: Vector3 = _reel["dir"]
			_move_to(e as Node3D, me + f.rotated(Vector3.UP, TAU * u) * 2.2 + Vector3.UP * 0.3)
	elif ph == 1 and t >= R_REEL + 0.5:
		# 甩出去
		_reel["ph"] = 2
		var f2: Vector3 = _reel["dir"]
		_hit_e(e as Node3D, R_FLING_U, {"kb": 20.0, "stun": 1.0, "pstun": 0.7, "heavy": true, "launch": "up", "dir": (f2 + Vector3.UP * 0.35).normalized()})
		if not pvp:
			_flings.append([e, me, f2, 0.0, _gen])
		HtFx.swing(me, f2, false)
		HeroFx.send(player, FX_SWING, me, f2, 0.0)
		player.cam.add_trauma(0.35)
		player.cam.impact(0.2)
		Combat.hitstop(0.06, 0.04)
		Sfx.play("fist_boom", -5.0, 1.0)
		_unlink(L, "fling")
		_st("fling")
		_reel_end()


func _tick_flings(dt: float) -> void:
	for f: Array in _flings.duplicate():
		var e: Variant = f[0]
		if int(f[4]) != _gen or not is_instance_valid(e):
			_flings.erase(f)
			continue
		f[3] = float(f[3]) + dt
		var u := clampf(float(f[3]) / 0.32, 0.0, 1.0)
		var p: Vector3 = (f[1] as Vector3) + (f[2] as Vector3) * R_FLING_D * (1.0 - (1.0 - u) * (1.0 - u)) + Vector3.UP * 2.0 * sin(u * PI)
		_move_to(e as Node3D, p)
		if u >= 1.0:
			var c := Proj.aim_of(e as Node3D)
			blast(Vector3(c.x, floor_y(c), c.z), 1.8, 0.6)
			HtFx.stomp(c, false)
			_flings.erase(f)


func _reel_end() -> void:
	if _reel.is_empty():
		return
	var L: Dictionary = _reel.get("L", {})
	var th: Variant = L.get("thread")
	if th != null and is_instance_valid(th):
		(th as Node3D).set("taut", 0.0)
		(th as Node3D).set("shake", 0.0)
	_reel = {}


func reeling() -> bool:
	return not _reel.is_empty()


# ---------- 觉醒 R 生死同心（终结）----------

func _pact_begin() -> void:
	if _links.is_empty():
		var f := aim_dir(near_target(E_RANGE))
		for k in AE_N:
			_shoot(f.rotated(Vector3.UP, AE_SPREAD * float(k - 1)), true, "")
	_pact = {"t": 0.0, "gen": _gen, "beat": 0.0}
	for L: Dictionary in _links:
		L["t"] = maxf(float(L["t"]), AR_T + 0.5)
	HtFx.pact(player.center(), true)
	HeroFx.send(player, FX_PACT, player.center(), Vector3.UP, AR_T)
	_st("pact")


func _tick_pact(dt: float) -> void:
	if _pact.is_empty():
		return
	if int(_pact["gen"]) != _gen or player.dead:
		_pact = {}
		return
	_pact["t"] = float(_pact["t"]) + dt
	_pact["beat"] = float(_pact["beat"]) - dt
	for L: Dictionary in _links:
		L["t"] = maxf(float(L["t"]), 0.5)
		var th: Variant = L.get("thread")
		if th != null and is_instance_valid(th):
			(th as Node3D).set("width", 0.3)
	if float(_pact["beat"]) <= 0.0:
		_pact["beat"] = 0.5
		HtFx.sprite(player.center() + Vector3.UP * 0.9, 1.0, 1, true, 0.4)
		for L2: Dictionary in _links:
			var th2: Variant = L2.get("thread")
			if th2 != null and is_instance_valid(th2):
				(th2 as Node).call("pulse")
		Sfx.play("punch", -16.0, 0.6)
	if float(_pact["t"]) >= AR_T:
		_pact_end()


func _pact_end() -> void:
	var n := 0
	var any := Vector3.INF
	for L: Dictionary in _links.duplicate():
		var e: Variant = L["tgt"]
		if is_instance_valid(e) and Proj.alive(e as Node3D):
			var c := Proj.aim_of(e as Node3D)
			var d := c - player.center()
			if _hit_one(e as Node3D, {"dmg": units(AR_U), "kb": 12.0, "stun": 1.0, "pstun": 0.8, "heavy": true, "brk": true, "launch": "up",
					"dir": (d.normalized() + Vector3.UP * 0.3).normalized() if d.length_squared() > 0.01 else Vector3.UP, "contact": c}) >= 0:
				n += 1
			HtFx.knot(c, AR_R, true)
			HeroFx.send(player, FX_KNOT, c, Vector3.UP, AR_R + 1000.0)
			any = c
		_unlink(L, "pact")
	_pact = {}
	if any != Vector3.INF:
		HtFx.manga(any, 0.32, "生死同心")
	player.cam.slam(0.5)
	player.cam.impact(0.3)
	player.cam.add_trauma(0.5)
	Combat.hitstop(0.1, 0.05)
	Sfx.play("fist_boom", -3.0, 0.9)
	_st("pact_hit" if n > 0 else "pact_miss")
	finish_all()


func pacting() -> bool:
	return not _pact.is_empty()


# ---------- 同伤 / 线长 / 拔河 ----------

## 同伤：我受到的伤害（气血条点数）换成单位 × 25%（真人 20%）打在连着的人身上（多人平分）；生死契里 100%（真人 50%）、我减伤 30%
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	_hurt_at = Time.get_ticks_msec() * 0.001
	if _links.is_empty():
		return {}
	var d := float(info.get("dmg", 0.0))
	if d <= 0.0:
		return {}
	var pact := not _pact.is_empty()
	var n := _links.size()
	for L: Dictionary in _links.duplicate():
		var e: Variant = L["tgt"]
		if not is_instance_valid(e) or not Proj.alive(e as Node3D):
			continue
		var pvp := bool(L["pvp"])
		var su := d / U2HP
		if pact:
			su = minf(su * (AR_SYNC_PVP if pvp else AR_SYNC), PACT_CAP - float(L["pact_used"]))
			L["pact_used"] = float(L["pact_used"]) + maxf(su, 0.0)
		else:
			su = minf(su * (SYNC_PVP if pvp else SYNC_K) / float(n), LINK_CAP - float(L["used"]))
			L["used"] = float(L["used"]) + maxf(su, 0.0)
		if su <= 0.001:
			continue
		_raw_hit(e as Node3D, su)
		var th: Variant = L.get("thread")
		if th != null and is_instance_valid(th):
			(th as Node).call("pulse")
		HeroFx.send(player, FX_PULSE, player.center(), Proj.aim_of(e as Node3D) - player.center(), 1.0)
		_st("sync")
	if pact:
		var one := info.duplicate()
		one["dmg"] = d * (1.0 - AR_DR)
		return {"info": one}
	return {}


## 线长：离他 ≥ 13 米时去掉往外的速度；摇杆往外推 = 拔河（×0.4 往外挪）；≥ 14 米往回收
func drive_move(dt: float, want: Vector3) -> Variant:
	var L := _primary()
	if L.is_empty() or not _dash.is_empty():
		return null
	var e: Node3D = L["tgt"]
	var to := e.global_position - player.global_position
	to.y = 0.0
	var d := to.length()
	if d < TETHER_SOFT or d < 0.01:
		return null
	var out := -to / d
	var v := want
	var radial := Vector3(v.x, 0.0, v.z).dot(out)
	if radial > 0.0:
		var pushing := stick().length() > 0.3 and radial > Vector3(want.x, 0.0, want.z).length() * 0.3
		if pushing and d < TETHER + 0.5:
			v -= out * radial * (1.0 - TUG_K)
			_tug_frame = Engine.get_process_frames()
		else:
			v -= out * radial
	if d > TETHER and not bool(L["pvp"]):
		v -= out * (d - TETHER) * 4.0      # 野怪 / 木桩被打远了：把我往回收（真人不收：他跑出 14.5 米线自己断，见 _tick_links）
	if player.st != Player.St.AIR:
		v.y = -2.0 if player.is_on_floor() else player.velocity.y - 20.0 * dt
	return v


func tugging() -> bool:
	return Engine.get_process_frames() - _tug_frame <= 2


func _tick_links(dt: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var tug := tugging()
	var prim := _primary()
	_tug_t -= dt
	for L: Dictionary in _links.duplicate():
		var e: Variant = L["tgt"]
		if not is_instance_valid(e) or not Proj.alive(e as Node3D):
			_unlink(L, "gone")
			continue
		if _pact.is_empty():
			L["t"] = float(L["t"]) - dt
			if float(L["t"]) <= 0.0:
				_unlink(L, "time")
				continue
		var c := Proj.aim_of(e as Node3D)
		L["grace"] = maxf(float(L["grace"]) - dt, 0.0)
		# 扯断：他 1.5 秒内连闪两次；我自己拽 / 甩他的那一会儿不算（grace）。一次闪现只记一下（「快」从无到有才记）。
		# 「闪」怎么认：0.15 秒内挪了 ≥ 5 米（≈ 33 米/秒以上；空战平飞 ≤ 18、闪现 80~100）—— 不按单帧算：网络卡一下、木偶追位置的那一帧会被当成闪；
		#   真人（联机木偶）再看他那边同步过来的速度（≥ 30 也算）。本机木桩被瞬间挪走（一帧跳 4 米）也算。
		# 朝我冲过来的（他追身 / 近身出手的突进、缩地过来的木偶）不算：扯断是「往外闪」的破法（PvP 实测 sync / fin 里 b 连按攻击被误判扯断）
		var last: Vector3 = L["last"]
		var hist: Array = L.get("hist", [])
		hist.append([now, c, player.center()])
		while hist.size() > 1 and now - float(hist[0][0]) > BLINK_SPAN:
			hist.pop_front()
		L["hist"] = hist
		var mv: Vector3 = c - (hist[0][1] as Vector3)
		var fast := Vector2(mv.x, mv.z).length() >= BLINK_D or c.distance_to(last) >= 4.0
		if not fast and (e as Node3D).has_method("pvp_peer") and (e as Node3D).has_method("velocity"):
			var rv: Vector3 = (e as Node3D).call("velocity")
			if Vector2(rv.x, rv.z).length() >= BLINK_V:
				fast = true
				mv = Vector3(rv.x, 0.0, rv.z)
		# 方向 / 远近都按这一段开头时「我」的位置算：我被他打飞时离他越来越远，不能算成他在往外闪
		var me0: Vector3 = hist[0][2]
		var tm := me0 - c
		var toward := mv.length_squared() > 1e-4 and tm.length_squared() > 0.01 and mv.dot(tm.normalized()) > mv.length() * 0.8
		# 还要真的是在拉开：闪完离我 ≥ 4 米、没在靠近（贴身对打时他追身 / 绕身的突进很快，方向也不一定正对我 —— PvP 实测 fin 里 b 连按攻击被误判扯断）
		var d_now := tm.length()
		var d_then := me0.distance_to(hist[0][1] as Vector3)
		var away := d_now >= 4.0 and d_now >= d_then - 1.5      # 侧闪会稍微靠近一点（走查里木桩闪回原位近了 1 米）
		# 他刚打过我（我 0.8 秒内挨过打）：他在进攻，突进 / 追身再快也不是闪（12-03 总回归第二遍 fin：生死契里 b 连按攻击、我被打飞，又被误判扯断 → 契打空 0.51）
		var busy := now - _hurt_at < BLINK_HURT
		var flee := float(L["grace"]) <= 0.0 and fast and not toward and away and not busy
		var was := bool(L.get("flee", false))
		L["flee"] = flee
		if flee and not was:      # 「快」从无到有算一次（一次闪现前后 0.25 秒都是快的）
			var bl: Array = L["blinks"]
			bl.append(now)
			while not bl.is_empty() and now - float(bl[0]) > BLINK_WIN:
				bl.pop_front()
			_st("blink_seen")
			if bl.size() >= 2:
				_unlink(L, "blink")
				continue
		L["last"] = c
		var to := c - player.center()
		var fd := Vector2(to.x, to.z).length()
		var pvp := bool(L["pvp"])
		var th: Variant = L.get("thread")
		if th != null and is_instance_valid(th) and _reel.is_empty() and _dash.is_empty():
			(th as Node3D).set("taut", 1.0 if (tug and is_same(L, prim)) or fd > TETHER - 0.3 else 0.0)
		if fd > TETHER and _reel.is_empty() and _flings.is_empty():
			if pvp:
				if fd > TETHER + 0.5:
					# 真人跑出线长：线自己断 + 弹回去抽他一下（PLAN 第四节退路；减速 1 秒没有通用接口）
					_hit_one(e as Node3D, {"dmg": units(WHIP_U), "kb": 3.0, "stun": 0.3, "pstun": 0.3, "heavy": false, "dir": -to.normalized(), "contact": c})
					_st("whip")
					_unlink(L, "far")
					continue
			else:
				# 野怪 / 木桩：直接拽回来
				var back := minf(fd - (TETHER - 0.2), 16.0 * dt)
				_move_to(e as Node3D, c - Vector3(to.x, 0.0, to.z).normalized() * back)
				L["last"] = Proj.aim_of(e as Node3D)
				L["grace"] = 0.2
				_st("pull_back")
		# 拔河：每 0.4 秒把他拽 1.5 米（真人不发脉冲：会进受击硬直）
		if tug and is_same(L, prim) and _tug_t <= 0.0:
			_tug_t = TUG_GAP
			if not pvp:
				_move_to(e as Node3D, c - Vector3(to.x, 0.0, to.z).normalized() * TUG_PULL)
				L["last"] = Proj.aim_of(e as Node3D)
				L["grace"] = 0.2
			_st("tug")


## 软镜头：把两人框在一起（框架按距离拉远、快出画时轻转）
func cam_req() -> Dictionary:
	var L := _primary()
	if L.is_empty():
		return {}
	return {"focus": L["tgt"], "rate": 3.0}


## 连着人：第 17 位（远端 look 收起身后那圈线；连谁由 FX_LINK 定）
func net_bits() -> int:
	return FORM_FLAG if not _links.is_empty() else 0


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_shots(dt)
	_tick_yanks(dt)
	_tick_flings(dt)
	_tick_dash(dt)
	_tick_reel(dt)
	_tick_links(dt)
	_tick_pact(dt)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_unlink_all("end")
	for s: Dictionary in _shots.duplicate():
		_shot_end(s)
	_reset_state()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_dash_end()
	_reel = {}
	_pact = {}
	_yanks.clear()
	_flings.clear()
	_e_mode = ""


## 走查：状态清干净（线断掉、冷却清）
func ht_reset() -> void:
	_unlink_all("end")
	for s: Dictionary in _shots.duplicate():
		_shot_end(s)
	_reset_state()
	for i in 4:
		cds[i] = 0.0
		cds_aw[i] = 0.0


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 HtFx 函数）----------

static func _near_body(pos: Vector3, r: float, groups: Array = ["player", "remote_players"], with_targets := true, skip: Node3D = null) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	var cands: Array = []
	for g in groups:
		cands.append_array(tree.get_nodes_in_group(g))
	if with_targets:
		cands.append_array(Proj.targets(tree))
	for n in cands:
		var e := n as Node3D
		if e == null or e == skip or not is_instance_valid(e) or not e.has_method("center"):
			continue
		var d := (e.call("center") as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best


static func _rlinks() -> Array:
	if not Vfx.root.has_meta("ht_rlinks"):
		Vfx.root.set_meta("ht_rlinks", [])
	var a: Array = Vfx.root.get_meta("ht_rlinks")
	for i in range(a.size() - 1, -1, -1):
		if not is_instance_valid(a[i]) or not bool((a[i] as Node).call("alive")):
			a.remove_at(i)
	return a


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not HtFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			HtFx.knot(pos, 2.5, aw)
		FX_END:
			HtFx.sprite(pos, 0.8, 1, false, 0.4)
		FX_SHOT:
			var src := _near_body(pos, 3.0, ["remote_players"], false)
			var bell := HtFx.sprite(pos, 0.45, 2, aw, maxf(v, 0.1) + 0.1)
			var th := HtThread.make(src, null, aw, 0.09, false) if src != null else null
			if th != null:
				th.call("set_b", pos)
			var bw: WeakRef = weakref(bell) if bell != null else null
			var tw: WeakRef = weakref(th) if th != null else null
			var dur := maxf(v, 0.1)
			# 本机这个人（挨这根线的那一端）：线头飞到他身上就停在那儿（命中 / 被护体挡下），不再穿过去飞满 22 米（PvP 实测 b 那端的画面）
			var me := _near_body(pos + dir * 0.5, dir.length() + 4.0, ["player"], false)
			var mw: WeakRef = weakref(me) if me != null else null
			var hit_at := {}
			var tt := Vfx.root.create_tween()
			tt.tween_method(func(u: float) -> void:
				var p := pos + dir * u
				if hit_at.has("p"):
					p = hit_at["p"]
				else:
					var m: Variant = mw.get_ref() if mw != null else null
					if m != null and is_instance_valid(m) and p.distance_to((m as Node3D).call("center")) <= E_W + 0.6:
						hit_at["p"] = p
				var b: Variant = bw.get_ref() if bw != null else null
				if b != null and is_instance_valid(b):
					(b as Node3D).global_position = p
				var t2: Variant = tw.get_ref() if tw != null else null
				if t2 != null and is_instance_valid(t2):
					(t2 as Node).call("set_b", p), 0.0, 1.0, dur)
			tt.tween_callback(func() -> void:
				var t3: Variant = tw.get_ref() if tw != null else null
				if t3 != null and is_instance_valid(t3):
					(t3 as Node).call("cut"))
		FX_LINK:
			var op := int(v)
			if op == 1:
				var tgt := _near_body(pos, 1.8)
				var src2 := _near_body(pos + dir, 3.0, ["remote_players"], false, tgt)
				if tgt == null or src2 == null:
					HtFx.link_pop(pos, aw)
					return
				var th2 := HtThread.make(src2, tgt, aw, 0.16)
				if th2 != null:
					_rlinks().append(th2)
				HtFx.link_pop(pos, aw)
			else:
				var best: Node3D = null
				var bd := 3.0
				for t4: Variant in _rlinks():
					var ends: Array = (t4 as Node).call("ends")
					var b2: Vector3 = ends[1]
					if b2 != Vector3.INF and b2.distance_to(pos) < bd:
						bd = b2.distance_to(pos)
						best = t4
				if best != null:
					best.call("cut")
				elif op == 2:
					HtFx.snap_fx(pos, pos + dir, aw)
		FX_KNOT:
			HtFx.knot(pos, fmod(v, 100.0), aw)
		FX_BRIDGE:
			HtFx.bridge(pos, pos + dir, aw)
			var tw3 := Vfx.root.create_tween()
			tw3.tween_interval(maxf(v, 0.05))
			tw3.tween_callback(func() -> void:
				if HtFx.ok():
					HtFx.stomp(pos + dir, aw))
		FX_SWING:
			HtFx.swing(pos, dir, aw)
		FX_PULSE:
			for t5: Variant in _rlinks():
				var ends2: Array = (t5 as Node).call("ends")
				if (ends2[0] as Vector3) != Vector3.INF and (ends2[0] as Vector3).distance_to(pos) < 3.0:
					(t5 as Node).call("pulse")
			HtFx.sprite(pos + dir, 0.5, 1, false, 0.35)
		FX_PACT:
			HtFx.pact(pos, true)
			for t6: Variant in _rlinks():
				var ends3: Array = (t6 as Node).call("ends")
				if (ends3[0] as Vector3) != Vector3.INF and (ends3[0] as Vector3).distance_to(pos) < 3.0:
					(t6 as Node3D).set("width", 0.3)


## 预热：线 / 心 / 铃 / 结四种 mode × 两套配色 + 线带的 ImmediateMesh
static func warm_nodes() -> Array:
	return HtFx.warm_nodes()
