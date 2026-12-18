extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「赤棘血池」的技能脚本（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/chiji_xuechi/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 ChijiXuechiKit），air_melee._layer_moves = def_chiji_xuechi.DEF.moves。招式都是 "show"。
##
## 核心：
##   血价   每招花自己的气血（E 4% / Z 5% / Q 6% / R 8%，觉醒同价）；气血 ≤ 血价 + 5% 放不出（「血竭」）。出手那一刻扣（_commit）
##   血怒   m = 失去的气血比例（觉醒中 +0.2）：移速 ×(1 + 0.35 m)、技能冷却快 40% × m、吸血 ×(1 + 0.5 m)；m ≥ 0.7 = 狂化（第 17 位、残影）
##          3C 心跳：cx_pulse 屏幕边缘红晕（只本机）+ cam_req 的 fov 随心跳鼓 1.5 m（rate 8，平滑）
##   血池   Q：5 米 5 秒（觉醒 血海 8 米 7 秒）。你在池里打中人吸回伤害的 30%（真人 15%，血海 50% / 25%）；敌人在池里每秒一根刺（0.12、硬直 0.15，≤5 下）
##   低血吸血 气血 ≤ 50%：英雄 M1 打中回伤害的 10%（真人 5%）（combat_event "air_hit"；在池里时按池子的吸血率，两个取大）
##   反刺   被近身打中（不是远程 / 持续伤害）：攻击方挨受到伤害的 15%（真人 10%）的反伤（chip：不硬直、也不会再触发对面的反刺）—— hurt_hook
##   E 棘刺突   前摇 0.25（地上一线红裂缝往前走）→ 12 米直线从近到远 0.3 秒冒出一排刺（高 4.5 米）：0.85、硬直 0.4；方向出手定死、刺到时人还在才中
##   Z 血鞭     前摇 0.2 → 10 米鞭 50 米/秒（方向定死）：0.7 + 拽 4 米；打空收鞭 0.4 秒（不能出招、移动 ×0.5）
##   R 血祭     12 米内的目标四周 6 面荆棘墙（墙缝 2 米），0.6 秒合拢一夹：1.1，回伤害的 50%（真人 20%）
##   终结 血月荆冠 血月升起、荆冠飞到目标上空长到 4.2 米罩下去（1 秒）：2.1、破防、打飞，回 30%（真人 15%），原地留 8 米血海 4 秒；finish_all
## 号段 2290~2319。故意不写 class_name。

const Def := preload("res://scripts/inherit/chiji_xuechi/def_chiji_xuechi.gd")
const Look := preload("res://scripts/inherit/chiji_xuechi/look_chiji_xuechi.gd")
const CxFx := preload("res://scripts/inherit/chiji_xuechi/cx_fx.gd")
const CxBody := preload("res://scripts/inherit/chiji_xuechi/cx_body.gd")
const CxPool := preload("res://scripts/inherit/chiji_xuechi/cx_pool.gd")
const CxPulse := preload("res://scripts/inherit/chiji_xuechi/cx_pulse.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2290
const FX_EAT := FX0 + 0           # 吃下去：pos 人 / roll 1000 = 觉醒配色
const FX_END := FX0 + 1           # 传承结束：pos 人
const FX_SPIKES := FX0 + 2        # 一排刺：pos 起点（地面）/ dir 方向 / roll 长度 + 1000 × 觉醒
const FX_WHIP := FX0 + 3          # 血鞭：pos 起点 / dir / roll 长度 × 10 + 1000 × 觉醒
const FX_DRAG := FX0 + 4          # 鞭中拽人：pos 被拽的人 / dir 指向我 / roll 米
const FX_POOL := FX0 + 5          # 血池：pos 池心（地面）/ roll 半径 × 10 + 1000 × 秒 + 10000 ×（觉醒 1 + 血海 2）
const FX_POOL_SPIKE := FX0 + 6    # 池刺：pos 刺点（地面）
const FX_CAGE_WARN := FX0 + 7     # 血祭预警：pos 中心（地面）/ roll 半径 + 1000 × 觉醒
const FX_CAGE := FX0 + 8          # 荆棘墙：pos 中心（地面）/ roll 半径 + 1000 × 觉醒
const FX_LEECH := FX0 + 9         # 吸血：pos 被吸的人 / dir 指向我 / roll 颗数
const FX_THORNS := FX0 + 10       # 反刺：pos 我 / dir 指向攻击方 / roll 距离
const FX_RAGE := FX0 + 11         # 血怒：pos 人 / roll m × 100（变一档才发）
const FX_AWK := FX0 + 12          # 觉醒开场：pos 人 / dir 地面 − 人 / roll 半径
const FX_FIN_MOON := FX0 + 13     # 血月：pos 咬合点 / roll 秒
const FX_FIN_CROWN := FX0 + 14    # 荆冠：pos 咬合点 / dir 指向放招的人头顶 / roll 距离 × 10
const FX_CRACK := FX0 + 15        # 棘刺突的红裂缝：pos 起点（地面）/ dir / roll 长度 + 1000 × 觉醒
const FX_COST := FX0 + 16         # 割血：pos 手 / dir 甩的方向

const MV := [["cx43_e", "cx43_ae"], ["cx43_z", "cx43_az"], ["cx43_q", "cx43_aq"], ["cx43_r", "cx43_ar"]]

# ---- 血价 / 血怒 ----
const COST := [4.0, 5.0, 6.0, 8.0]
const COST_KEEP := 5.0
const RAGE_MOVE := 0.35
const RAGE_CD := 0.4
const RAGE_LEECH := 0.5
const RAGE_AW := 0.2
const FRENZY := 0.7
const LOW_HP := 50.0
const LOW_LEECH := 0.1
const LOW_LEECH_PVP := 0.05
const THORN := 0.15
const THORN_PVP := 0.1
# ---- E ----
const E_U := 0.85
const E_LEN := 12.0
const E_W := 1.3
const E_H := 4.5
const E_REACH_Y := 4.8
const E_SPREAD := 0.3
const E_STEP := 1.2
const AE_U := 0.5
const AE_YAW := 0.35
const AE_MAX := 2
# ---- Z ----
const Z_U := 0.7
const Z_LEN := 10.0
const Z_SPEED := 50.0
const Z_W := 1.0
const Z_PULL := 4.0
const Z_MISS_LOCK := 0.4
const Z_MISS_MOVE := 0.5
const AZ_YAW := 0.26
# ---- Q ----
const Q_R := 5.0
const Q_LIFE := 5.0
const Q_LEECH := 0.3
const Q_LEECH_PVP := 0.15
const Q_SPIKE_U := 0.12
const Q_SPIKES := 5
const AQ_R := 8.0
const AQ_LIFE := 7.0
const AQ_LEECH := 0.5
const AQ_LEECH_PVP := 0.25
const AQ_SPIKE_U := 0.2
const AQ_SPIKES := 6
# ---- R ----
const R_RANGE := 12.0
const R_U := 1.1
const R_R0 := 3.6
const R_R1 := 0.9
const R_CLOSE := 0.6
const R_HIT_R := 2.0
const R_TOP := 5.5
const R_HEAL := 0.5
const R_HEAL_PVP := 0.2
# ---- 终结 ----
const F_RANGE := 22.0
const F_AHEAD := 9.0
const F_U := 2.1
const F_R := 4.2
const F_GROW := 0.75
const F_DROP := 0.25
const F_LOCK := 0.55
const F_HEAL := 0.3
const F_HEAL_PVP := 0.15
const F_SEA_R := 8.0
const F_SEA_LIFE := 4.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _evs: Array = []
var _pools: Array = []          # {wr, rate, rate_pvp, u, cap, chip: {iid: [acc, n]}}
var _drags: Array = []
var _e_dir := Vector3.FORWARD
var _z_dirs: Array = []
var _miss_t := 0.0
var _rage := 0.0                # 显示用（平滑）
var _rage_step := -1
var frenzy := false
var _ghost_t := 0.0
var _fin := {}
var _conn := false
var healed := 0.0               # 自检：一共吸回多少点
var bled := 0.0                 # 自检：一共花了多少点


# ---------- 出招 ----------

func press(i: int) -> void:
	if i >= 0 and i <= 3 and not slot_locked(i) and not _locked() and _cd_left(i, _aw(i)) <= 0.0 and _hp() <= float(COST[i]) + COST_KEEP:
		_deny()
		_lock_pop("血竭")
		_st("no_blood", 1)
		return
	super.press(i)


## 出手那一刻扣血（冷却 / 记账照 kit_inherit）
func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	_bleed(float(COST[i]))


func _bleed(v: float) -> void:
	if player.melee == null:
		return
	var hp0: float = player.melee.hp
	player.melee.hp = maxf(hp0 - v, 1.0)
	bled += hp0 - float(player.melee.hp)
	var b := _body()
	var hand: Vector3 = b.call("hand_pos", true) if b != null else player.center()
	var f := aim_dir(player.air.target)
	CxFx.cost(hand, f, _look_aw())
	HeroFx.send(player, FX_COST, hand, f, 0.0)
	_st("bleed_n", 1)


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or _miss_t > 0.0:
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), _pick(), false, true)


## 出招认谁：正在交战的目标（26 米内活着）优先，没有再自动索敌
func _pick() -> Node3D:
	var t: Node3D = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) <= 26.0:
		return t
	return player.air.pick_target()


func attack_locked() -> bool:
	return _miss_t > 0.0


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	var aw := move_aw(id)
	if phase == "start":
		_on_start(tag, id, aw)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit(aw)
		"awk":
			_awk_hit()
		"e":
			_e(id == "cx43_ae")
		"z":
			_z(id == "cx43_az")
		"q":
			_q(id == "cx43_aq")
		"r":
			if id == "cx43_ar":
				_fin_cast()
			else:
				_r()


func _on_start(tag: String, id: String, aw: bool) -> void:
	var la := _look_aw()
	match tag:
		"e":
			# 方向出手就定死；地上一线红裂缝先走（预警）
			var f := aim_dir(player.air.target)
			f.y = 0.0
			_e_dir = f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD
			var rows: Array = [0.0] if id != "cx43_ae" else [-AE_YAW, 0.0, AE_YAW]
			var c := player.center()
			for yaw: float in rows:
				var d := _e_dir.rotated(Vector3.UP, yaw)
				var a := _ground(c + d * 1.2)
				var b := _ground(c + d * E_LEN)
				CxFx.crack_line(a, b, 0.25, 0.5, la)
				HeroFx.send(player, FX_CRACK, a, d, E_LEN + (1000.0 if la else 0.0))
		"z":
			var f2 := aim_dir(player.air.target)
			if id != "cx43_az":
				_z_dirs = [f2]
			else:
				# 双血鞭：附近（12 米）还有第二个人 = 一鞭一个；只有一个 = 两鞭都抽他（左右各偏 4.6°，同一人吃两下）
				var c2 := player.center()
				var t0: Node3D = player.air.target
				var t2: Node3D = null
				var bd2 := 12.0
				for e: Node3D in _foes():
					if e == t0:
						continue
					var dd := Proj.aim_of(e).distance_to(c2)
					if dd < bd2:
						bd2 = dd
						t2 = e
				_z_dirs = [f2.rotated(Vector3.UP, 0.08), (Proj.aim_of(t2) - c2).normalized() if t2 != null else f2.rotated(Vector3.UP, -0.08)]
			QiFx.wave(player.center(), 2.2, CxFx.glow(la), 0.2, true, 0.04)
		"r":
			QiFx.wave(player.center(), 3.0, CxFx.glow(la), 0.15, true, 0.05)
		"q":
			var b2 := _body()
			if b2 != null:
				b2.call("flare", 1.0)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	var g := _ground(c)
	_eat_fx(c, g, aw)
	HeroFx.send(player, FX_EAT, c, g - c, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, g: Vector3, aw: bool) -> void:
	if not CxFx.ok():
		return
	var pts: Array = []
	var times: Array = []
	for k in 8:
		var a := TAU * float(k) / 8.0
		pts.append(g + Vector3(cos(a), 0.0, sin(a)) * 1.8)
		times.append(0.03 * float(k % 3))
	CxFx.spike_row(pts, times, 1.6, 0.25, aw)
	QiFx.wave(c, 3.5, CxFx.glow(aw), 0.3, false, 0.05)
	CxFx.ring(g + Vector3.UP * 0.1, Vector3.UP, 0.6, 3.5, 0.4, aw)
	CxFx.sfx("elem_wood_grow", -8.0, 0.94)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var c := player.center()
	_eat_fx(c, _ground(c), _look_aw())


func _awk_hit() -> void:
	var c := player.center()
	var g := _ground(c)
	CxFx.awk_burst(c, g, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, g - c, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	var b := _body()
	if b != null:
		b.call("flare", 1.5)
	_cam(0.2, 5.0, 0.0)
	_st("awk", 1)


# ---------- E 棘刺突 / 万棘林 ----------

func _e(aw: bool) -> void:
	var c := player.center()
	var rows: Array = [0.0] if not aw else [-AE_YAW, 0.0, AE_YAW]
	var la := _look_aw()
	var hits := {}
	for yaw: float in rows:
		var d := _e_dir.rotated(Vector3.UP, yaw)
		var start := _ground(c + d * 1.2)
		var pts: Array = []
		var times: Array = []
		var x := 1.0      # 第一丛离人 2.2 米（贴着人冒的那丛会挡住镜头）
		while x <= E_LEN - 1.2:
			var p := _ground(c + d * (1.2 + x))
			pts.append(p)
			times.append(E_SPREAD * x / E_LEN)
			x += E_STEP
		CxFx.spike_row(pts, times, E_H, 0.45, la, 0.55)
		HeroFx.send(player, FX_SPIKES, start, d, E_LEN + (1000.0 if la else 0.0))
		# 判定：每个在这排线上的人，刺冒到他那儿的那一刻还在线上才中
		for e: Node3D in _foes():
			var v := Proj.aim_of(e) - start
			var along := Vector2(v.x, v.z).dot(Vector2(d.x, d.z))
			if along < -0.5 or along > E_LEN + Proj.body_r(e):
				continue
			var wr: WeakRef = weakref(e)
			var dd := d
			var st := start
			_after(E_SPREAD * clampf(along, 0.0, E_LEN) / E_LEN + 0.03, func() -> void:
				var n: Node3D = wr.get_ref() as Node3D
				if n == null or not Proj.alive(n):
					return
				var iid := n.get_instance_id()
				if int(hits.get(iid, 0)) >= (AE_MAX if aw else 1):
					return
				var q := Proj.aim_of(n) - st
				var al := Vector2(q.x, q.z).dot(Vector2(dd.x, dd.z))
				var lat := (Vector2(q.x, q.z) - Vector2(dd.x, dd.z) * al).length()
				var top := floor_y(Proj.aim_of(n)) + E_REACH_Y
				if al < -0.8 or al > E_LEN + Proj.body_r(n) or lat > E_W + Proj.body_r(n) or Proj.aim_of(n).y > top + Proj.body_r(n):
					_st("e_dodged", 1)
					return
				hits[iid] = int(hits.get(iid, 0)) + 1
				if _strike(n, AE_U if aw else E_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.35, "launch": "up", "dir": (dd * 0.3 + Vector3.UP).normalized()}):
					_st("e_hits", 1)
					CxFx.hit_ring(Proj.aim_of(n), Vector3.UP, la)
					stat["e_hit_ms"] = Time.get_ticks_msec())
	_cam(0.15, 3.0, 0.0)
	Sfx.play("inh_chiji_xuechi_sig", 0.0)
	_st("e_cast", 1)


# ---------- Z 血鞭 / 双血鞭 ----------

func _z(aw: bool) -> void:
	var b := _body()
	var from: Vector3 = b.call("hand_pos", true) if b != null else player.center()
	var la := _look_aw()
	var travel := Z_LEN / Z_SPEED
	var any := [false]
	var n := _z_dirs.size()
	for dv: Vector3 in _z_dirs:
		var w := CxFx.whip(from, dv, Z_LEN, travel, la)
		var ww: WeakRef = weakref(w) if w != null else null
		HeroFx.send(player, FX_WHIP, from, dv, Z_LEN * 10.0 + (1000.0 if la else 0.0))
		var d2 := dv
		_after(travel, func() -> void: _whip_hit(from, d2, ww, aw, any, n))
	Sfx.play("elem_wood_grow", -7.0, 0.91)
	_st("z_cast", 1)


func _whip_hit(from: Vector3, dv: Vector3, ww: WeakRef, aw: bool, any: Array, n: int) -> void:
	var w: Node3D = ww.get_ref() as Node3D if ww != null else null
	var e := _first_on_line(from, dv, Z_LEN, Z_W)
	if e == null:
		CxFx.whip_retract(w, 0.3)
		any.append(false)
		if any.size() - 1 >= n and not any.has(true) and not aw:
			_miss_t = Z_MISS_LOCK
			_st("z_miss", 1)
		return
	CxFx.whip_retract(w, 0.22)
	var ec := Proj.aim_of(e)
	var to_me := player.center() - ec
	var dist := to_me.length()
	var pd := to_me / maxf(dist, 0.01)
	var pull := minf(Z_PULL, maxf(dist - 2.0, 0.0))
	if not _strike(e, Z_U, {"pull": true, "kb": _pull_kb(e, pull), "stun": 0.5, "pstun": 0.45, "dir": (pd + Vector3.UP * 0.12).normalized()}):
		_st("z_blocked", 1)
		any.append(true)
		return
	any.append(true)
	_drag(e, pd * pull, 0.22)
	CxFx.hit_ring(ec, -pd, _look_aw(), true)
	HeroFx.send(player, FX_DRAG, ec, pd, pull)
	var gy := floor_y(ec)
	if ec.y - gy < 2.5 and pull > 1.5:
		var a := Vector3(ec.x, gy, ec.z)
		trench(a, a + Vector3(pd.x, 0.0, pd.z).normalized() * pull, 0.8, 0.35)
	Combat.hitstop(0.05)
	_cam(0.14, 0.0, 0.0)
	Sfx.play("punch_heavy", -6.0, 0.75)
	_st("z_hit", 1)
	stat["z_pull"] = pull


# ---------- Q 血池 / 血海 ----------

func _q(aw: bool) -> void:
	var c := player.center()
	var g := _ground(c)
	var r := AQ_R if aw else Q_R
	var life := AQ_LIFE if aw else Q_LIFE
	var la := _look_aw()
	var n := CxPool.spawn(g, r, life, la, aw, true)
	if n != null:
		_pools.append({"wr": weakref(n), "rate": AQ_LEECH if aw else Q_LEECH, "rate_pvp": AQ_LEECH_PVP if aw else Q_LEECH_PVP,
				"u": AQ_SPIKE_U if aw else Q_SPIKE_U, "cap": AQ_SPIKES if aw else Q_SPIKES, "chip": {}})
	var flags := (1 if la else 0) + (2 if aw else 0)
	HeroFx.send(player, FX_POOL, g, Vector3.UP, round(r * 10.0) + 1000.0 * floorf(life) + 10000.0 * float(flags))
	QiFx.wave(g + Vector3.UP * 0.4, r * 1.2, CxFx.glow(la), 0.35, false, 0.05)
	_cam(0.1, 2.0, 0.0)
	_st("q_cast", 1)


func _spawn_sea(g: Vector3) -> void:
	var n := CxPool.spawn(g, F_SEA_R, F_SEA_LIFE, true, true, true)
	if n != null:
		_pools.append({"wr": weakref(n), "rate": AQ_LEECH, "rate_pvp": AQ_LEECH_PVP, "u": AQ_SPIKE_U, "cap": AQ_SPIKES, "chip": {}})
	HeroFx.send(player, FX_POOL, g, Vector3.UP, round(F_SEA_R * 10.0) + 1000.0 * floorf(F_SEA_LIFE) + 10000.0 * 3.0)


## 我站在哪个池里（返回那一条；没有返回 {}）
func _my_pool() -> Dictionary:
	var c := player.center()
	var best := {}
	for pd: Dictionary in _pools:
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n) and bool(n.call("contains", c, 0.2)):
			if best.is_empty() or float(pd["rate"]) > float(best["rate"]):
				best = pd
	return best


func in_pool() -> bool:
	return not _my_pool().is_empty()


func _pools_tick(cdt: float) -> void:
	var live: Array = []
	for pd: Dictionary in _pools:
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n) and not bool(n.get("ending")):
			live.append(pd)
	_pools = live
	var la := _look_aw()
	for pd: Dictionary in _pools:
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		var ch: Dictionary = pd["chip"]
		for e: Node3D in _foes():
			var iid := e.get_instance_id()
			if not bool(n.call("contains", Proj.aim_of(e), Proj.body_r(e))):
				continue
			var rec: Array = ch.get(iid, [0.5, 0])      # 进池 0.5 秒第一根、之后每秒一根
			rec[0] = float(rec[0]) + cdt
			if float(rec[0]) >= 1.0 and int(rec[1]) < int(pd["cap"]):
				rec[0] = float(rec[0]) - 1.0
				rec[1] = int(rec[1]) + 1
				var gp := _ground(Proj.aim_of(e))
				CxFx.spike_row([gp], [0.0], 2.6, 0.25, la)
				HeroFx.send(player, FX_POOL_SPIKE, gp, Vector3.UP, 0.0)
				if _strike(e, float(pd["u"]), {"kb": 2.0, "stun": 0.15, "pstun": 0.15, "dir": Vector3.UP}):
					_st("pool_spikes", 1)
			ch[iid] = rec


# ---------- R 血祭 ----------

func _r() -> void:
	var c := player.center()
	var t: Node3D = player.air.target
	if t == null or not Proj.alive(t) or Proj.aim_of(t).distance_to(c) > R_RANGE + Proj.body_r(t):
		t = _nearest_foe(c, R_RANGE)
	var at: Vector3
	if t != null:
		at = Proj.aim_of(t)
	else:
		at = c + aim_dir(null) * 8.0
	var g := _ground(at)
	var la := _look_aw()
	CxFx.warn(g + Vector3.UP * 0.06, R_R0, R_CLOSE, la)
	HeroFx.send(player, FX_CAGE_WARN, g, Vector3.UP, R_R0 + (1000.0 if la else 0.0))
	CxFx.cage(g, R_R0, R_R1, R_CLOSE, la)
	HeroFx.send(player, FX_CAGE, g, Vector3.UP, R_R0 + (1000.0 if la else 0.0))
	QiFx.wave(g + Vector3.UP * 1.0, R_R0 * 1.3, CxFx.glow(la), R_CLOSE, true, 0.05)
	_after(R_CLOSE, func() -> void: _r_crush(g))
	_st("r_cast", 1)
	stat["r_center"] = g


func _r_crush(g: Vector3) -> void:
	var la := _look_aw()
	var n := 0
	for e: Node3D in _foes():
		var p := Proj.aim_of(e)
		if Vector2(p.x - g.x, p.z - g.z).length() > R_HIT_R + Proj.body_r(e) or p.y < g.y - 0.8 or p.y > g.y + R_TOP:
			continue
		if _strike(e, R_U, {"kb": 4.0, "stun": 0.6, "pstun": 0.5, "heavy": true, "dir": Vector3.UP}):
			n += 1
			_heal_from(units(R_U), R_HEAL_PVP if bool(player.air._pvp(e)) else R_HEAL, p, false)
	CxFx.cage_crush(g + Vector3.UP * 0.2, la)
	Combat.hitstop(0.06)
	_cam(0.3, 5.0, 0.2)
	_st("r_crush", 1)
	stat["r_hits"] = n


# ---------- 终结 血月荆冠 ----------

func _fin_cast() -> void:
	Sfx.fin("chiji_xuechi", F_GROW + F_DROP)
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var at: Vector3
	if t != null:
		at = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		at = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	var b := _body()
	var from: Vector3 = b.call("crown_pos") if b != null else c + Vector3.UP
	CxFx.moon(at, F_GROW + F_DROP + 0.6, true)
	HeroFx.send(player, FX_FIN_MOON, at, Vector3.UP, F_GROW + F_DROP + 0.6)
	var dv := from - at
	HeroFx.send(player, FX_FIN_CROWN, at, dv.normalized() if dv.length_squared() > 0.01 else Vector3.UP, minf(dv.length(), 300.0) * 10.0)
	_fin = {"t": 0.0, "wr": weakref(t) if t != null else null, "at": at, "from": from, "locked": false, "stage": 0, "gen": _gen, "crown": null}
	_cam(0.15, 0.0, 0.0)
	_st("fin_cast", 1)


func _fin_tick(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen:
		_fin = {}
		return
	_fin["t"] = float(_fin["t"]) + Combat.cdt(dt)
	var t := float(_fin["t"])
	var tw: Node3D = (_fin["wr"] as WeakRef).get_ref() as Node3D if _fin["wr"] != null else null
	if not bool(_fin["locked"]) and tw != null and Proj.alive(tw):
		_fin["at"] = Proj.aim_of(tw)
	if t >= F_LOCK:
		_fin["locked"] = true
	var at: Vector3 = _fin["at"]
	var stage := int(_fin["stage"])
	if stage == 0:
		_fin["stage"] = 1
		var cr := CxFx.crown_drop(_fin["from"], at + Vector3.UP * 5.0, at + Vector3.UP * 0.4, F_R, F_GROW, F_DROP, true)
		_fin["crown"] = weakref(cr) if cr != null else null
		CxFx.warn(_ground(at) + Vector3.UP * 0.06, F_R, F_GROW + F_DROP, true)
	elif stage == 1 and t >= F_GROW + F_DROP:
		_fin["stage"] = 2
		_fin_land(at)
	elif stage == 2 and t >= F_GROW + F_DROP + 0.25:
		_fin = {}
		finish_all()


func _fin_land(at: Vector3) -> void:
	var g := _ground(at)
	var n := 0
	for e: Node3D in _foes():
		var p := Proj.aim_of(e)
		if Vector2(p.x - at.x, p.z - at.z).length() > F_R + Proj.body_r(e) or p.y < g.y - 1.0 or p.y > at.y + 4.5:
			continue
		var d := p - at
		d.y = 0.0
		if _strike(e, F_U, {"kb": 16.0, "stun": 1.0, "pstun": 0.7, "heavy": true, "brk": true, "launch": "up",
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.3 + Vector3.UP).normalized()}):
			n += 1
			_heal_from(units(F_U), F_HEAL_PVP if bool(player.air._pvp(e)) else F_HEAL, p, true)
	if at.y - g.y < 3.0:
		blast(g, 3.4, 1.3)
	CxFx.fin_land(g, F_R, true)
	_spawn_sea(g)
	CxFx.manga(at, 0.18)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	_st("fin_land", 1)
	stat["fin_hits"] = n


# ---------- 吸血 / 反刺 ----------

## 回血：base 点 × rate ×（1 + 0.5 m），血珠从 src 飞回来
func _heal_from(base: float, rate: float, src_pos: Vector3, big: bool) -> float:
	if player.melee == null or rate <= 0.0 or base <= 0.0:
		return 0.0
	var v := base * rate * (1.0 + RAGE_LEECH * _m())
	var hp0: float = player.melee.hp
	player.melee.hp = minf(hp0 + v, float(player.melee.HP_MAX))
	var got: float = float(player.melee.hp) - hp0
	healed += got
	var cnt := 6 if big else 3
	CxFx.leech(src_pos, player, cnt, 0.4, _look_aw())
	var d := player.center() - src_pos
	HeroFx.send(player, FX_LEECH, src_pos, d.normalized() if d.length_squared() > 0.01 else Vector3.UP, float(cnt))
	_st("leech_n", 1)
	return got


## 被近身打中：攻击方挨一下 chip 反伤（不硬直、对面的反刺不再接）
func hurt_hook(src: Node3D, info: Dictionary) -> Dictionary:
	if not _fruit_on() or src == null or not is_instance_valid(src) or src == player:
		return {}
	if bool(info.get("ranged", false)) or bool(info.get("chip", false)):
		return {}
	var dmg := float(info.get("dmg", 0.0))
	if dmg <= 0.0:
		return {}
	var pvp := bool(player.air._pvp(src))
	var fr := _fr()
	var fk := float(fr.call("dmg_k", pvp)) if fr != null else 1.0
	var refl := dmg * (THORN_PVP if pvp else THORN) / maxf(fk, 0.01)
	var wr: WeakRef = weakref(src)
	_after(0.0, func() -> void: _thorn_hit(wr, refl))
	return {}


func _thorn_hit(wr: WeakRef, refl: float) -> void:
	var e: Node3D = wr.get_ref() as Node3D
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return
	var ec := Proj.aim_of(e)
	var d := ec - player.center()
	var info := {"dmg": refl, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "ranged": true, "heavy": false, "launch": "",
			"dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD}
	info["contact"] = ec
	if _hit_one(e, info) >= 0:
		_st("thorns_n", 1)
		stat["thorn_dmg"] = float(stat.get("thorn_dmg", 0.0)) + refl
	var la := _look_aw()
	CxFx.thorns(player.center(), ec, la)
	var b := _body()
	if b != null:
		b.call("flare", 1.2)
	HeroFx.send(player, FX_THORNS, player.center(), d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD, d.length())


## 英雄 M1 打中：在池里按池子的吸血率；气血 ≤ 50% 再按低血吸血率；两个取大
func _on_combat(kind: String, info: Dictionary) -> void:
	if kind != "air_hit" or bool(info.get("layer", false)) or not _fruit_on():
		return
	var t: Variant = info.get("t")
	if not (t is Node3D) or not is_instance_valid(t):
		return
	var pvp := bool(player.air._pvp(t as Node3D))
	var rate := 0.0
	var pd := _my_pool()
	if not pd.is_empty():
		rate = float(pd["rate_pvp"] if pvp else pd["rate"])
	if _hp() <= LOW_HP:
		rate = maxf(rate, LOW_LEECH_PVP if pvp else LOW_LEECH)
	if rate > 0.0:
		_heal_from(float(info.get("dmg", 0.0)), rate, Proj.aim_of(t as Node3D), false)
		_st("m1_leech", 1)


# ---------- 血怒 / 3C ----------

func _hp() -> float:
	return float(player.melee.hp) if player.melee != null else 100.0


## 血怒 m：失去的气血比例（觉醒中 +0.2）
func _m() -> float:
	var mx := float(player.melee.HP_MAX) if player.melee != null else 100.0
	var m := clampf(1.0 - _hp() / maxf(mx, 1.0), 0.0, 1.0)
	if _look_aw():
		m += RAGE_AW
	return clampf(m, 0.0, 1.0)


func move_k() -> float:
	return (Z_MISS_MOVE if _miss_t > 0.0 else 1.0) * (1.0 + RAGE_MOVE * _m())


func net_bits() -> int:
	return FORM_FLAG if frenzy else 0


func cam_req() -> Dictionary:
	if _rage <= 0.02:
		return {}
	return {"fov": 1.5 * _rage * CxPulse.beat_k(), "rate": 8.0}


func _rage_tick(dt: float, cdt: float) -> void:
	var m := _m()
	_rage = move_toward(_rage, m, dt / 0.4)
	# 冷却走得快：多减 40% × m
	var extra := cdt * RAGE_CD * m
	for i in 4:
		cds[i] = maxf(cds[i] - extra, 0.0)
		cds_aw[i] = maxf(cds_aw[i] - extra, 0.0)
	var b := _body()
	if b != null:
		b.call("set_rage", _rage)
	CxPulse.set_rage(_rage)
	var step := int(floor(m * 10.0))
	if step != _rage_step:
		_rage_step = step
		HeroFx.send(player, FX_RAGE, player.center(), Vector3.UP, m * 100.0)
	var fz := m >= FRENZY
	if fz != frenzy:
		frenzy = fz
		if b != null:
			b.call("set_frenzy", fz)
		if fz:
			_st("frenzy_n", 1)
			Vfx.space_ring(player.center(), 1.8, CxFx.glow(_look_aw()), 0.35, 0.05)
	if frenzy:
		_ghost_t -= dt
		if _ghost_t <= 0.0 and player.velocity.length() > 2.5 and player.visual != null:
			_ghost_t = 0.15
			Vfx.body_ghost(player.visual, CxFx.glow(_look_aw()), 0.45, 0.32)
	stat["rage"] = snappedf(m, 0.01)


# ---------- 判定小工具 ----------

func _foes() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e):
			out.append(e)
	return out


func _foes_in(c: Vector3, r: float) -> Array:
	var out: Array = []
	for e: Node3D in _foes():
		if Proj.aim_of(e).distance_to(c) <= r + Proj.body_r(e):
			out.append(e)
	return out


func _nearest_foe(c: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in _foes():
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	return best


func _first_on_line(from: Vector3, dir: Vector3, length: float, width: float) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for e: Node3D in _foes():
		var v := Proj.aim_of(e) - from
		var along := v.dot(dir)
		if along < -1.0 or along > length + Proj.body_r(e):
			continue
		if (v - dir * along).length() > width + Proj.body_r(e):
			continue
		if along < bd:
			bd = along
			best = e
	return best


## 打一下：技能打中时如果我站在自己的池里 → 吸血
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	if bool(opt.get("ranged", false)):
		info["ranged"] = true
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	if bool(opt.get("pull", false)) and float(info["kb"]) > 0.0 and bool(player.air._pvp(e)):
		# 真人拽人：命中包的方向写成「打过去」的方向（对方护体只认正面来的），kb 取负 = 往回拽（推力 = 方向 × kb，和原来一样）
		info["dir"] = -d
		info["kb"] = -float(info["kb"])
		info["contact"] = Proj.aim_of(e) + d * minf(Proj.body_r(e), 0.8)
	var ok := _hit_one(e, info) >= 0
	if ok:
		var pd := _my_pool()
		if not pd.is_empty():
			var pvp := bool(player.air._pvp(e))
			_heal_from(units(u), float(pd["rate_pvp"] if pvp else pd["rate"]), Proj.aim_of(e), false)
			_st("pool_leech", 1)
	return ok


func _pull_kb(e: Node3D, dist: float) -> float:
	if dist <= 0.05:
		return 0.0
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) == 0:
			return 2.0
		return 5.0 * dist if dist <= 1.8 else 9.0 + (dist - 1.8) * 0.7
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return clampf(sqrt(60.0 * dist), 5.0, 26.0)
	return 3.0


func _drag(e: Node3D, delta: Vector3, dur: float) -> void:
	if e == null or not is_instance_valid(e) or delta.length_squared() < 0.04:
		return
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) != 0:
			return
	elif e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return
	else:
		var pv: Variant = e.get("puppet")
		if pv is bool and bool(pv):
			return
	var from := e.global_position
	var to := from + delta
	if from.y - floor_y(from) < 0.3:
		to.y = floor_y(to)
	_drags.append([weakref(e), from, to, 0.0, maxf(dur, 0.05)])


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	_miss_t = maxf(_miss_t - cdt, 0.0)
	if not _evs.is_empty():
		var due: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due.append(ev)
		due.reverse()
		for ev: Array in due:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()
	_rage_tick(dt, cdt)
	_pools_tick(cdt)
	_fin_tick(dt)
	for k in range(_drags.size() - 1, -1, -1):
		var dg: Array = _drags[k]
		var n: Node3D = (dg[0] as WeakRef).get_ref() as Node3D
		if n == null or not is_instance_valid(n):
			_drags.remove_at(k)
			continue
		dg[3] = float(dg[3]) + cdt
		var u := clampf(float(dg[3]) / float(dg[4]), 0.0, 1.0)
		n.global_position = (dg[1] as Vector3).lerp(dg[2] as Vector3, 1.0 - (1.0 - u) * (1.0 - u))
		if u >= 1.0:
			_drags.remove_at(k)


# ---------- 传承开始 / 结束 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_evs.clear()
	_drags.clear()
	_pools.clear()
	_fin = {}
	_miss_t = 0.0
	_rage_step = -1
	frenzy = false
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	if not _conn and player.melee != null:
		player.melee.combat_event.connect(_on_combat)
		_conn = true


func on_fruit_end() -> void:
	for pd: Dictionary in _pools:
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		if n != null and is_instance_valid(n):
			n.call("end_now")
	_pools.clear()
	_evs.clear()
	_drags.clear()
	_fin = {}
	_miss_t = 0.0
	frenzy = false
	CxPulse.set_rage(0.0)
	if _conn and player.melee != null and player.melee.combat_event.is_connected(_on_combat):
		player.melee.combat_event.disconnect(_on_combat)
	_conn = false
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if CxFx.ok():
		QiFx.wave(c, 2.6, CxFx.glow(false), 0.3, true, 0.05)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return CxBody.of(player.hero) if player != null and player.hero != null else null


func _cam(trauma: float, fov: float, impact: float) -> void:
	var cam: Node = player.cam
	if cam == null:
		return
	if trauma > 0.0 and cam.has_method("add_trauma"):
		cam.call("add_trauma", trauma)
	if fov > 0.0 and cam.has_method("fov_punch"):
		cam.call("fov_punch", fov)
	if impact > 0.0 and cam.has_method("impact"):
		cam.call("impact", impact)


func _st(k: String, add: int) -> void:
	stat[k] = int(stat.get(k, 0)) + add


# ---------- 联机画面（别人机器上）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	var aw := roll >= 1000.0
	match kind:
		FX_EAT:
			_eat_fx(pos, pos + dir, roll >= 1000.0)
		FX_END:
			_end_fx(pos + Vector3.UP)
		FX_CRACK:
			var L := fmod(roll, 1000.0)
			CxFx.crack_line(pos, pos + dir.normalized() * (L - 1.2), 0.25, 0.5, aw)
		FX_SPIKES:
			var L2 := fmod(roll, 1000.0)
			var d := dir.normalized()
			var pts: Array = []
			var times: Array = []
			var x := 1.0
			while x <= L2 - 1.2:
				var p := pos + d * x
				p.y = _ground_at(p)
				pts.append(p)
				times.append(E_SPREAD * x / L2)
				x += E_STEP
			CxFx.spike_row(pts, times, E_H, 0.45, aw, 0.55)
		FX_WHIP:
			var L3 := fmod(roll, 1000.0) / 10.0
			var w := CxFx.whip(pos, dir, L3, L3 / Z_SPEED, aw)
			if w != null:
				var ww: WeakRef = weakref(w)
				CxFx._later(L3 / Z_SPEED + 0.05, func() -> void:
					var wn: Node3D = ww.get_ref() as Node3D
					if wn != null:
						CxFx.whip_retract(wn, 0.22))
		FX_DRAG:
			CxFx.hit_ring(pos, -dir, false, true)
		FX_POOL:
			var flags := int(roll / 10000.0)
			var rest := roll - float(flags) * 10000.0
			var life := floorf(rest / 1000.0)
			var r := (rest - life * 1000.0) / 10.0
			CxPool.spawn(pos, r, life, (flags & 1) != 0, (flags & 2) != 0, false)
		FX_POOL_SPIKE:
			CxFx.spike_row([pos], [0.0], 2.6, 0.25, false)
		FX_CAGE_WARN:
			CxFx.warn(pos + Vector3.UP * 0.06, fmod(roll, 1000.0), R_CLOSE, aw)
		FX_CAGE:
			var rr := fmod(roll, 1000.0)
			CxFx.cage(pos, rr, R_R1, R_CLOSE, aw)
			var p2 := pos
			var aw2 := aw
			CxFx._later(R_CLOSE, func() -> void: CxFx.cage_crush(p2 + Vector3.UP * 0.2, aw2))
		FX_LEECH:
			CxFx.leech(pos, _node_near(pos + dir * 3.0, 30.0, pos), int(roll), 0.4, false)
		FX_THORNS:
			CxFx.thorns(pos, pos + dir * roll, false)
		FX_RAGE:
			var who := _node_near(pos, 2.5)
			if who != null:
				var hero: Variant = who.get("hero")
				if hero is Node3D:
					Look.set_rage(hero as Node3D, roll / 100.0)
		FX_AWK:
			CxFx.awk_burst(pos, pos + dir, roll, true)
		FX_FIN_MOON:
			CxFx.moon(pos, roll, true)
		FX_FIN_CROWN:
			var from := pos + dir.normalized() * (roll / 10.0)
			CxFx.crown_drop(from, pos + Vector3.UP * 5.0, pos + Vector3.UP * 0.4, F_R, F_GROW, F_DROP, true)
			var g := Vector3(pos.x, _ground_at(pos), pos.z)
			CxFx.warn(g + Vector3.UP * 0.06, F_R, F_GROW + F_DROP, true)
			CxFx._later(F_GROW + F_DROP, func() -> void: CxFx.fin_land(g, F_R, true))
		FX_COST:
			CxFx.cost(pos, dir, false)


static func _ground_at(p: Vector3) -> float:
	if not HeroFx.ok():
		return p.y
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else p.y


## 远端：离 pos 最近的人；exclude 附近的那个不要（吸血：血珠飞回放招的人，不是被吸的人）
static func _node_near(pos: Vector3, within: float, exclude := Vector3(INF, INF, INF)) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var tree := Vfx.root.get_tree()
	var cands: Array = []
	cands.append_array(tree.get_nodes_in_group("player"))
	cands.append_array(Proj.targets(tree))
	var best: Node3D = null
	var bd := within
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var nd := n as Node3D
		var p := nd.global_position + Vector3.UP * 1.0
		if nd is EnemyDummy:
			p = (nd as EnemyDummy).aim_point()
		elif nd.has_method("center"):
			p = nd.call("center")
		if exclude.x < 1e8 and p.distance_to(exclude) < 1.5:
			continue
		var d := p.distance_to(pos)
		if d < bd:
			bd = d
			best = nd
	return best


static func warm_nodes() -> Array:
	return CxFx.warm_nodes()
