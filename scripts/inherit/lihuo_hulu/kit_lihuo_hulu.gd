extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「离火葫芦」的技能脚本（2026-12-02，灵阶 · 元素；设计 _tasks/inherit/lihuo_hulu/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 LihuoHuluKit），air_melee._layer_moves = def_lihuo_hulu.DEF.moves。
##
## 核心：火候（heat 0~100）。喷火每秒 +12、E −40（泄火）、Z +25、Q +30、R = 100；停喷 0.5 秒后每秒 −20。
##   ≥ 70 = 真火态（E / Q 换真火版、喷火 ×1.2、葫芦烧红裂出火纹）；到 100 = 过热 1.5 秒（觉醒中 0.8）：喷不了、E / Q 被拒，之后火候清零。
## M1 换成「按住喷火」（m1_press 接管、m1_release 松手）：按下到松开 < 0.18 秒 = 点按出一颗火珠；按住 ≥ 0.18 秒 = 喷火（长招 lh13_spray，kit 手动收）：
##   9 米锥形火流（半角 12°）沿准星（镜头正前；锁着的人在 15° 内就对准他）、每 0.1 秒一跳 0.09（真火 ×1.2）、chip：只扣血不打断；碰到地面 / 墙停住。
## 3C：喷火反冲 —— 喷火 / 火柱期间 air.drive_vel = 摇杆 × 0.6 − 喷的方向 × 反冲（空中 9、火柱 4）：往后喷 = 往前冲；Q 火遁 = 0.4 秒冲 14 米。
## 延时的判定走 _after（认 _gen、战斗时钟）。号段 1390~1419（名录下标 13）。故意不写 class_name。

const Def := preload("res://scripts/inherit/lihuo_hulu/def_lihuo_hulu.gd")
const Look := preload("res://scripts/inherit/lihuo_hulu/look_lihuo_hulu.gd")
const LhFx := preload("res://scripts/inherit/lihuo_hulu/lh_fx.gd")
const LhGourd := preload("res://scripts/inherit/lihuo_hulu/lh_gourd.gd")
const LhBall := preload("res://scripts/inherit/lihuo_hulu/lh_ball.gd")
const LhField := preload("res://scripts/inherit/lihuo_hulu/lh_field.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1390
const FX_EAT := FX0 + 0         # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1         # 传承结束：pos 人
const FX_SPRAY := FX0 + 2       # 喷火中（每 0.15 秒）：pos 葫芦嘴 / dir / roll 长度 + 100 × 真火 + 1000 × 觉醒；+500 = 火柱改方向
const FX_PELLET := FX0 + 3      # 点按火珠：pos 出手点 / dir
const FX_BALL := FX0 + 4        # E：pos 出手点 / dir / roll 1 = 真火 + 10 = 追踪 + 1000 × 觉醒
const FX_BOOM := FX0 + 5        # 炸：pos 爆心 / roll 半径 + 100 × 真火 + 1000 × 觉醒
const FX_WALL := FX0 + 6        # 火墙：pos 墙心（地面）/ dir 墙的走向 / roll 长 + 100 × 秒（5 秒 = 真火：4.5 米高）+ 1000 × 觉醒
const FX_DASH := FX0 + 7        # 火遁：pos 起点 / dir 方向 × 距离 / roll 100 × 真火（起冲炸一圈）+ 1000 × 觉醒
const FX_PILLAR := FX0 + 8      # 三昧真火开喷：pos 葫芦嘴 / dir / roll 秒 × 10 + 100 × 真火 + 1000 × 觉醒
const FX_HEAT := FX0 + 9        # 火候档变了：pos 人 / roll 0 平时 · 1 真火态 · 2 过热
const FX_AWK := FX0 + 10        # 觉醒开场：pos 人 / roll 半径
const FX_FIN_SUCK := FX0 + 11   # 终结：巨葫芦现形、倒吸：pos 葫芦嘴 / dir 葫芦嘴朝向 / roll 吸的半径
const FX_FIN_FIRE := FX0 + 12   # 终结：葫芦一翻、火柱压下：pos 落点（地面）/ roll 半径
const FX_SEA := FX0 + 13        # 觉醒火海：pos 圈心（地面）/ roll 半径 + 100 × 秒 + 1000 × 觉醒
const FX_ROAD := FX0 + 14       # 火路（真火 R）：pos 起点 / dir 终点 − 起点 / roll 秒 + 1000 × 觉醒

## 每招 [平时, 觉醒] 的招式 id
const MV := [["lh13_e", "lh13_ae"], ["lh13_z", "lh13_az"], ["lh13_q", "lh13_aq"], ["lh13_r", "lh13_ar"]]

# ---- 火候 ----
const HEAT_MAX := 100.0
const HEAT_SPRAY := 12.0
const HEAT_E := -40.0
const HEAT_AE := -20.0
const HEAT_Z := 25.0
const HEAT_Q := 30.0
const HEAT_COOL := 20.0
const HEAT_COOL_WAIT := 0.5
const TRUE_AT := 70.0
const R_TRUE_AT := 80.0
const OVER_T := 1.5
const OVER_T_AW := 0.8
# ---- M1 喷火 / 火珠 ----
const TAP_T := 0.18
const SPRAY_REACH := 9.0
const SPRAY_HALF := 0.2094      # 12°
const SPRAY_TICK := 0.1
const SPRAY_U := 0.09
const TRUE_K := 1.2
const SPRAY_MAX_N := 4
const AIM_SNAP := 0.2618        # 15°：锁着的人在镜头正前 15° 内 = 火流对准他
const AIM_FAR := 30.0            # 准星落点最远算到这么远
const AIM_DOWN := -0.08          # 贴地时（嘴离地 < 3 米）没吸附到人：火往下最多压 4.6°（镜头往下俯着，按镜头正前喷 = 两三米就扎进地里）
const RECOIL_AIR := 7.0         # 设计起点 9：9 米的火流、对着人喷 1 秒就把自己喷出射程（摇杆顶满往前 6.6 也顶不住）→ 7：不推摇杆 1 秒退 7 米、推满几乎站住
const RECOIL_PILLAR := 4.0
const MOVE_K := 0.6
const PELLET_U := 0.35
const PELLET_SPEED := 25.0
const PELLET_RANGE := 20.0
const PELLET_R := 0.25
# ---- E 葫芦炮 / 真火连珠 ----
const E_SPEED := 30.0
const E_RANGE := 22.0
const E_U := 0.8
const E_R := 3.5
const E_BALL := 0.5
const ET_U := 1.05
const ET_R := 4.5
const ET_BALL := 0.8
const ET_PATCH_R := 2.5
const ET_PATCH_T := 3.0
const ET_PATCH_U := 0.1
const AE_U := 0.5
const AE_R := 3.0
const AE_GAP := 0.2
const AE_TURN := 2.5
const AE_SPEED := 28.0
# ---- Z 火墙 / 火海 ----
const Z_AHEAD := 6.0
const Z_LEN := 10.0
const Z_H := 3.0
const Z_T := 4.0
const ZT_H := 4.5
const ZT_T := 5.0
const Z_U := 0.35
const BURN_T := 2.0
const BURN_U := 0.05
const BURN_TICK := 0.5
const AZ_R := 9.0
const AZ_T := 4.0
const AZ_U := 0.2
const AZ_MAX := 6
const AZ_AHEAD := 4.0
# ---- Q 离火遁 / 火遁连爆 ----
const Q_DIST := 14.0
const Q_T := 0.4
const Q_U := 0.3
const QT_BOOM_U := 0.3
const QT_BOOM_R := 3.0
const AQ_BOOM_U := 0.45
const AQ_GAP := 0.5
# ---- R 三昧真火 ----
const R_REACH := 16.0
const R_HALF_W := 1.25
const R_T := 1.2
const R_TURN := 0.61            # 35° / 秒（60° 时空战锁定镜头把人框在准星边上、火柱每帧都吸到他，横移的照样吃满 —— PvP r_move 量到 1.29）
const R_U := 0.09
const R_TRUE_U := 0.2
const R_MAX := 12
const ROAD_T := 4.0
const ROAD_U := 0.05
# ---- 终结 葫芦收天 ----
const F_AHEAD := 5.5
const F_SUCK_R := 12.0
const F_SUCK_U := 0.15
const F_SUCK_PULL := 3.5
const F_SUCKS := [0.3, 0.6, 0.9]
const F_FLIP := 1.2
const F_FIRE := 1.38
const F_R := 6.0
const F_U := 2.1
const F_GOURD_K := 7.0          # 巨葫芦：手里葫芦网格 × 7 ≈ 5.2 米（5.5 时逐帧里 9 米外只有一小团）
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var heat := 0.0
var _over_t := 0.0
var _cool_wait := 0.0
var _tier_sent := -1
var _m1_down := false
var _m1_down_ms := 0
var _spraying := false
var _spray_acc := 0.0
var _spray_net := 0.0
var _spray_node: WeakRef = null
var _spray_dir := Vector3.FORWARD
var _spray_reach := SPRAY_REACH
var _shake_t := 0.0
var _shots: Array = []          # 飞行中的火珠 / 火球
var _fields: Array = []         # 场上的火（墙 / 海 / 路 / 落地火）：伤害区
var _burns := {}                # instance_id -> {"t", "acc", "wr"}
var _dash := {}
var _pillar := {}
var _fin := {}
var _evs: Array = []
var _e_dir := Vector3.ZERO
var _e_hot := false
var _pop_t := -10.0


# ---------- 火候 ----------

func heat_tier() -> int:
	if _over_t > 0.0:
		return 2
	return 1 if heat >= TRUE_AT else 0


func hot() -> bool:
	return _over_t <= 0.0 and heat >= TRUE_AT


func overheated() -> bool:
	return _over_t > 0.0


func _heat_add(v: float) -> void:
	if _over_t > 0.0 and v > 0.0:
		return
	heat = clampf(heat + v, 0.0, HEAT_MAX)
	if v > 0.0:
		_cool_wait = 0.0
	if heat >= HEAT_MAX - 0.001:
		_overheat()
	_heat_sync()


## 过热：喷不了、E / Q 被拒，1.5 秒（觉醒 0.8）后火候清零
func _overheat() -> void:
	if _over_t > 0.0:
		return
	_over_t = OVER_T_AW if _look_aw() else OVER_T
	heat = HEAT_MAX
	_spray_stop("over")
	LhFx.overheat_puff(_mouth())
	Sfx.play("block", -6.0, 0.6)
	_st("overheats", 1)
	_heat_sync()


## 走查 / 剧本：直接设火候（100 = 过热）
func lh_set_heat(v: float) -> void:
	_over_t = 0.0
	heat = clampf(v, 0.0, HEAT_MAX)
	_cool_wait = 0.0
	if heat >= HEAT_MAX - 0.001:
		_overheat()
	_heat_sync()


func _heat_sync() -> void:
	var tier := heat_tier()
	var g := _gourd()
	if g != null:
		g.call("set_heat", tier, heat / HEAT_MAX)
	if tier != _tier_sent:
		_tier_sent = tier
		HeroFx.send(player, FX_HEAT, player.center(), Vector3.UP, float(tier))


func _deny_heat() -> void:
	_deny()
	_st("overheat_denied", 1)
	var now := Time.get_ticks_msec() * 0.001
	if now - _pop_t > 0.7:
		_pop_t = now
		_lock_pop("过热")


# ---------- 换 M1：按住喷火 / 点按火珠 ----------

func m1_press() -> bool:
	if not _fruit_on() or _locked():
		return false
	if _over_t > 0.0:
		_deny_heat()
		LhFx.overheat_puff(_mouth())
		return true
	if not _m1_down:
		_m1_down = true
		_m1_down_ms = Time.get_ticks_msec()
	return true


func m1_release() -> void:
	if not _m1_down:
		return
	_m1_down = false
	if _spraying:
		_spray_stop("release")
	elif Time.get_ticks_msec() - _m1_down_ms < int(TAP_T * 1000.0) + 60:
		_tap()


## 点按：吐一颗火珠（kit_move 出姿势，hit 那一下 _layer_fx "pellet" 放）
func _tap() -> void:
	if _over_t > 0.0 or not _fruit_on():
		return
	if player.air.kit_move("lh13_pellet", player.air.pick_target(), false, true):
		_st("taps", 1)


func _spray_start() -> void:
	if _spraying or _over_t > 0.0:
		return
	if not player.air.kit_move("lh13_spray", player.air.pick_target(), false, true):
		return
	_spraying = true
	_spray_acc = SPRAY_TICK * 0.5
	_spray_net = 0.0
	_spray_dir = _aim_dir()
	var aw := _look_aw()
	var node := LhFx.spray(Callable(self, "_mouth"), Callable(self, "_spray_dir_fn"), aw, hot(), SPRAY_REACH, 1.0, 60.0)
	_spray_node = weakref(node) if node != null else null
	LhFx.mouth_flare(_mouth(), _spray_dir, aw, true)
	var g := _gourd()
	if g != null:
		g.call("set_spray", true)
	Sfx.play("elem_fire_cast", -10.0, 1.12)
	_st("spray_start", 1)


func _spray_dir_fn() -> Variant:
	return _spray_dir if _spraying or not _pillar.is_empty() else null


func _spray_stop(why: String) -> void:
	if not _spraying:
		return
	_spraying = false
	var n: Node3D = _spray_node.get_ref() as Node3D if _spray_node != null else null
	if n != null and is_instance_valid(n):
		n.call("stop")
	_spray_node = null
	var g := _gourd()
	if g != null:
		g.call("set_spray", false)
	var air := player.air
	if air.state == air.A.ATTACK and air.move_id == "lh13_spray":
		air.drive_vel = Vector3.ZERO
		air._to_idle()
	_st("spray_stop_" + why, 1)


func _tick_spray(cdt: float, dt: float) -> void:
	if _m1_down and not m1_held():
		m1_release()      # 松手没走到 m1_release（输入被别的吃了）：这里兜底
	if _m1_down and not _spraying and _over_t <= 0.0 and Time.get_ticks_msec() - _m1_down_ms >= int(TAP_T * 1000.0):
		_spray_start()
	if not _spraying:
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "lh13_spray" or player.st != Player.St.AIR:
		_spray_stop("cut")      # 被打断 / 换了招
		return
	Sfx.loop("lh_spray", "elem_fire_loop", -2.0, 1.0, 0.12)
	# 准星方向；人面朝喷的方向
	_spray_dir = _aim_dir()
	air.face_yaw = atan2(-_spray_dir.x, -_spray_dir.z)
	air.has_face = true
	# 反冲：摇杆 × 0.6 − 喷的方向 × 9（往后喷 = 往前冲）
	var want := stick_dir(false) * Player.AIR_SPEED * air.move_mul() * MOVE_K
	air.drive_vel = want - _spray_dir * RECOIL_AIR * _edge_k()
	# 火候
	_heat_add(HEAT_SPRAY * cdt)
	if not _spraying:
		return
	# 伤害：每 0.1 秒一跳
	_spray_acc += cdt
	while _spray_acc >= SPRAY_TICK:
		_spray_acc -= SPRAY_TICK
		_spray_hit()
	# 联机：每 0.15 秒报一次方向
	_spray_net -= dt
	if _spray_net <= 0.0:
		_spray_net = 0.15
		HeroFx.send(player, FX_SPRAY, _mouth(), _spray_dir, _spray_reach + (100.0 if hot() else 0.0) + (1000.0 if _look_aw() else 0.0))
	# 喷的震
	_shake_t -= dt
	if _shake_t <= 0.0:
		_shake_t = 0.15
		_cam(0.03, 0.0, 0.0)


func _spray_hit() -> void:
	var m := _mouth()
	var d := _spray_dir
	_spray_reach = _blocked(m, d, SPRAY_REACH)
	var u := SPRAY_U * (TRUE_K if hot() else 1.0)
	var n := 0
	for e: Node3D in _foes():
		if n >= SPRAY_MAX_N:
			break
		var v := Proj.aim_of(e) - m
		var along := v.dot(d)
		var br := Proj.body_r(e)
		if along < 0.1 or along > _spray_reach + br + 0.4:
			continue
		var lat := (v - d * along).length()
		if lat > along * tan(SPRAY_HALF) + 0.7 + br:
			continue
		if _strike(e, u, {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": d}):
			n += 1
			_st("spray_hits", 1)
	if n > 0:
		stat["spray_last_u"] = u


func _edge_k() -> float:
	# 擂台 / 关卡边：反冲把自己喷出界之前减半（DESIGN 第十三节）
	var b := float(player.get("bound")) if player.get("bound") != null else 1e9
	var p := player.global_position
	return 0.5 if maxf(absf(p.x), absf(p.z)) > b - 6.0 else 1.0


# ---------- 出招 ----------

func press(i: int) -> void:
	if _fruit_on() and not slot_locked(i) and not _locked() and _over_t > 0.0 and (i == 0 or i == 2) and not _aw(i):
		_deny_heat()      # 过热：E / Q 被拒（Z / R 照放）
		return
	super.press(i)


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	if _spraying:
		_spray_stop("skill")      # 放技能把喷火收掉
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	if i == 0 and not aw:
		_e_dir = _aim_dir()       # 方向按键那一下就定死：看到葫芦一顿就能侧移
		_e_hot = hot()
	return air.kit_move(id, air.pick_target(), false, true)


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
		"pellet":
			_pellet()
		"e":
			if id == "lh13_ae":
				_ae()
			else:
				_e()
		"z":
			if id == "lh13_az":
				_az()
			else:
				_z()
		"q":
			_q(id == "lh13_aq")
		"r":
			if id == "lh13_ar":
				_fin_hit()
			else:
				_r()


func _on_start(tag: String, id: String, aw: bool) -> void:
	var g := _gourd()
	match tag:
		"e":
			QiFx.wave(_mouth(), 1.8, LhFx.glow(aw), 0.24, true, 0.04)
		"z":
			QiFx.wave(player.center(), 2.2, LhFx.glow(aw), 0.3, true, 0.04)
		"r":
			if id == "lh13_r":
				if g != null:
					g.call("swell", 1.0)
				QiFx.wave(_mouth(), 3.5, LhFx.glow(aw), 0.45, true, 0.06)
				Vfx.space_ring(_mouth(), 1.4, LhFx.glow(aw), 0.45, 0.04)
				Sfx.play("elem_fire_cast", -6.0, 0.94)
				stat["r_start_ms"] = Time.get_ticks_msec()


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	_eat_fx(_mouth(), aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(m: Vector3, aw: bool) -> void:
	if not LhFx.ok():
		return
	LhFx.burst(m + Vector3.UP * 0.4, 1.2, aw, false, 12, false)
	LhFx.ring(m - Vector3.UP * 1.2, Vector3.UP, 0.8, 3.6, 0.4, aw, 0.5)
	QiFx.wave(m, 3.5, LhFx.glow(aw), 0.35, false, 0.04)
	LhFx.sfx("elem_fire_cast", -8.0, 1.18)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	LhFx.burst(_mouth() + Vector3.UP * 0.5, 1.4, _look_aw(), false, 14, true)
	LhFx.ring(player.center() - Vector3.UP * 0.6, Vector3.UP, 1.0, 5.0, 0.55, _look_aw(), 0.6, 0.15)


func _awk_hit() -> void:
	var c := player.center()
	_over_t = 0.0
	heat = 0.0
	_heat_sync()
	LhFx.awk_burst(c, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_cam(0.2, 5.0, 0.0)


# ---------- M1 点按：火珠 ----------

func _pellet() -> void:
	var m := _mouth()
	var d := _aim_dir()
	_shoot_ball(m, d, {"kind": "pellet", "speed": PELLET_SPEED, "range": PELLET_RANGE, "r": PELLET_R, "u": PELLET_U, "boom_r": 0.0, "aw": _look_aw(), "hot": false})
	LhFx.mouth_flare(m, d, _look_aw(), false)
	HeroFx.send(player, FX_PELLET, m, d, 1000.0 if _look_aw() else 0.0)
	Sfx.play("elem_fire_cast", -10.0, 1.18)
	_st("pellets", 1)


# ---------- E 葫芦炮 / 真火连珠 ----------

func _e() -> void:
	var m := _mouth()
	var d := _e_dir if _e_dir.length_squared() > 0.5 else _aim_dir()
	var ht := _e_hot
	_shoot_ball(m, d, {"kind": "ball", "speed": E_SPEED, "range": E_RANGE, "r": ET_BALL if ht else E_BALL, "u": ET_U if ht else E_U,
			"boom_r": ET_R if ht else E_R, "aw": false, "hot": ht})
	_heat_add(HEAT_E)
	LhFx.mouth_flare(m, d, false, true)
	HeroFx.send(player, FX_BALL, m, d, 1.0 if ht else 0.0)
	_cam(0.12, 3.0, 0.0)
	Sfx.play("inh_lihuo_hulu_sig", -1.0)
	_st("e_cast_hot" if ht else "e_cast", 1)


func _ae() -> void:
	for k in 3:
		_after(AE_GAP * float(k), func() -> void:
			var m := _mouth()
			var d := _aim_dir()
			var t: Node3D = player.air.target if Proj.alive(player.air.target) else _nearest_foe(player.center(), 24.0)
			_shoot_ball(m, d, {"kind": "ball", "speed": AE_SPEED, "range": E_RANGE, "r": 0.55, "u": AE_U, "boom_r": AE_R, "aw": true, "hot": true,
					"home": t, "turn": AE_TURN})
			LhFx.mouth_flare(m, d, true, true)
			HeroFx.send(player, FX_BALL, m, d, 1.0 + 10.0 + 1000.0)
			_cam(0.1, 2.0, 0.0)
			Sfx.play("inh_lihuo_hulu_sig", -5.0))
	_heat_add(HEAT_AE)
	_st("ae_cast", 1)


func _shoot_ball(o: Vector3, d: Vector3, opt: Dictionary) -> void:
	var b := opt.duplicate()
	b["p"] = o
	b["d"] = d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	b["left"] = float(opt["range"])
	b["gen"] = _gen
	var h: Variant = opt.get("home")
	b["home"] = weakref(h) if h is Node3D and is_instance_valid(h) else null
	var node: Node3D = LhBall.make(bool(opt.get("aw", false)), bool(opt.get("hot", false)), float(opt["r"]) * (1.0 if str(opt["kind"]) == "ball" else 1.4), false)
	if node != null:
		node.call("place", o, b["d"])
	b["node"] = weakref(node) if node != null else null
	_shots.append(b)


func _tick_shots(cdt: float) -> void:
	if _shots.is_empty():
		return
	var foes := _foes()
	for k in range(_shots.size() - 1, -1, -1):
		var b: Dictionary = _shots[k]
		var node: Node3D = (b["node"] as WeakRef).get_ref() as Node3D if b["node"] is WeakRef else null
		if int(b["gen"]) != _gen:
			_shots.remove_at(k)
			if node != null:
				node.call("finish")
			continue
		var p0: Vector3 = b["p"]
		var d: Vector3 = b["d"]
		var hw: Variant = b.get("home")
		if hw is WeakRef:
			var hn: Node3D = (hw as WeakRef).get_ref() as Node3D
			if hn != null and Proj.alive(hn):
				var want := (Proj.aim_of(hn) - p0).normalized()
				var ang := d.angle_to(want)
				if ang > 1e-3 and ang < 1.7:
					var ax := d.cross(want)
					if ax.length_squared() > 1e-8:
						d = d.rotated(ax.normalized(), minf(ang, float(b.get("turn", 0.0)) * cdt)).normalized()
						b["d"] = d
		var step := minf(float(b["speed"]) * cdt, float(b["left"]))
		var p1 := p0 + d * step
		var hit_e: Node3D = null
		for e: Node3D in foes:
			var ec := Proj.aim_of(e)
			var s := clampf((ec - p0).dot(d), 0.0, step)
			if (p0 + d * s).distance_to(ec) <= float(b["r"]) + 0.55 + Proj.body_r(e):
				hit_e = e
				p1 = p0 + d * s
				break
		var ground := false
		var gy := floor_y(p1)
		if hit_e == null and p1.y <= gy + 0.15:
			ground = true
			p1.y = gy + 0.15
		var wall := Vector3.INF
		if hit_e == null and not ground:
			wall = _solid(p0, p1)
			if wall != Vector3.INF:
				p1 = wall
		b["p"] = p1
		b["left"] = float(b["left"]) - step
		if node != null:
			node.call("place", p1, d)
		if hit_e != null or ground or wall != Vector3.INF or float(b["left"]) <= 0.01:
			_shots.remove_at(k)
			if node != null:
				node.call("finish")
			_ball_end(b, p1, hit_e)


func _ball_end(b: Dictionary, at: Vector3, direct: Node3D) -> void:
	var aw := bool(b.get("aw", false))
	var ht := bool(b.get("hot", false))
	var d: Vector3 = b["d"]
	if str(b["kind"]) == "pellet":
		if direct != null and _strike(direct, float(b["u"]), {"kb": 3.0, "stun": 0.3, "pstun": 0.2, "ranged": true, "dir": d}):
			_st("pellet_hits", 1)
		LhFx.boom(at, 1.1, aw, false)
		return
	var r := float(b["boom_r"])
	var n := 0
	for e: Node3D in _foes_in(at, r):
		var v := Proj.aim_of(e) - at
		var out := v.normalized() if v.length_squared() > 0.04 else d
		if _strike(e, float(b["u"]), {"kb": 8.0, "stun": 0.5, "pstun": 0.35, "ranged": true, "dir": (out + Vector3.UP * 0.25).normalized()}):
			n += 1
	LhFx.boom(at, r, aw, ht)
	HeroFx.send(player, FX_BOOM, at, Vector3.UP, r + (100.0 if ht else 0.0) + (1000.0 if aw else 0.0))
	if at.y - floor_y(at) < 1.2:
		blast(Vector3(at.x, floor_y(at), at.z), r * 0.4, 0.4)
	_cam(0.18 if n > 0 else 0.1, 0.0, 0.15 if n > 0 else 0.0)
	if n > 0:
		Combat.hitstop(0.04)
	_st("boom_hits", n)
	stat["boom_last_u"] = float(b["u"])
	# 真火弹：落地留一片 3 秒的火
	if ht and not aw:
		var gy := floor_y(at)
		if at.y - gy < 3.0:
			var g := Vector3(at.x, gy, at.z)
			_add_field({"mode": "patch", "c": g, "r": ET_PATCH_R, "t": ET_PATCH_T, "u": ET_PATCH_U, "tick": 0.5, "max": 3})
			LhField.make_sea(g, ET_PATCH_R, ET_PATCH_T, false)
			HeroFx.send(player, FX_SEA, g, Vector3.UP, ET_PATCH_R + 100.0 * ET_PATCH_T)


# ---------- Z 火墙 / 火海 ----------

func _z() -> void:
	var f := _flat_fwd()
	var al := f.cross(Vector3.UP).normalized()
	var c := player.global_position + f * Z_AHEAD
	c.y = floor_y(c)
	var ht := hot()
	var h := ZT_H if ht else Z_H
	var life := ZT_T if ht else Z_T
	_add_field({"mode": "wall", "c": c, "al": al, "n": f, "L": Z_LEN, "h": h, "t": life, "u": Z_U})
	LhField.make_wall(c, al, Z_LEN, h, life, false, ht)
	HeroFx.send(player, FX_WALL, c, al, Z_LEN + 100.0 * life)
	_heat_add(HEAT_Z)
	_wall_fx(c, al, false)
	_cam(0.12, 3.0, 0.0)
	_st("z_cast_hot" if ht else "z_cast", 1)


static func _wall_fx(c: Vector3, al: Vector3, aw: bool) -> void:
	if not LhFx.ok():
		return
	QiFx.wave(c + Vector3.UP * 0.4, 6.0, LhFx.glow(aw), 0.4, false, 0.05)
	for k in 3:
		var at := c + al * (float(k) - 1.0) * 4.0
		LhFx.needles(at + Vector3.UP * 0.3, Vector3.UP, 0, aw, 3.2, 0.32, 0.08, 10)
	Vfx.dust(c + Vector3.UP * 0.3, 8 if not Vfx.lite else 4, 4.0, 1.2)
	LhFx.sfx("elem_fire_hit", -7.0, 0.91)


func _az() -> void:
	var f := _flat_fwd()
	var c := player.global_position + f * AZ_AHEAD
	c.y = floor_y(c)
	_add_field({"mode": "sea", "c": c, "r": AZ_R, "t": AZ_T, "u": AZ_U, "tick": 0.5, "max": AZ_MAX})
	LhField.make_sea(c, AZ_R, AZ_T, true)
	HeroFx.send(player, FX_SEA, c, Vector3.UP, AZ_R + 100.0 * AZ_T + 1000.0)
	QiFx.wave(c + Vector3.UP * 0.4, AZ_R * 1.4, LhFx.glow(true), 0.5, false, 0.06)
	LhFx.ring(c + Vector3.UP * 0.1, Vector3.UP, 1.0, AZ_R, 0.45, true, 0.6)
	_cam(0.18, 4.0, 0.0)
	_st("az_cast", 1)


func _add_field(f: Dictionary) -> void:
	f["gen"] = _gen
	f["hit"] = {}
	f["acc"] = 0.0
	_fields.append(f)


func _tick_fields(cdt: float) -> void:
	if _fields.is_empty() and _burns.is_empty():
		return
	var foes := _foes()
	for k in range(_fields.size() - 1, -1, -1):
		var f: Dictionary = _fields[k]
		f["t"] = float(f["t"]) - cdt
		if float(f["t"]) <= 0.0 or int(f["gen"]) != _gen:
			_fields.remove_at(k)
			continue
		var mode := str(f["mode"])
		if mode == "wall":
			# 穿墙：在墙板里（沿墙 ± L/2、离墙面 0.9 米、墙高以内）第一下 0.35，之后灼烧 2 秒
			var c: Vector3 = f["c"]
			var al: Vector3 = f["al"]
			var n: Vector3 = f["n"]
			for e: Node3D in foes:
				var rel := Proj.aim_of(e) - c
				if absf(rel.dot(al)) > float(f["L"]) * 0.5 + 0.3 or absf(rel.dot(n)) > 0.9 + Proj.body_r(e) or rel.y < -0.6 or rel.y > float(f["h"]) + 0.4:
					continue
				var id := e.get_instance_id()
				if (f["hit"] as Dictionary).has(id):
					continue
				(f["hit"] as Dictionary)[id] = 1
				if _strike(e, float(f["u"]), {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": n}):
					_st("wall_hits", 1)
					_burns[id] = {"t": BURN_T, "acc": 0.0, "wr": weakref(e)}
		else:
			# 海 / 落地火 / 火路：在里面每 tick 秒一跳，一人最多 max 跳
			f["acc"] = float(f["acc"]) + cdt
			if float(f["acc"]) < float(f.get("tick", 0.5)):
				continue
			f["acc"] = float(f["acc"]) - float(f.get("tick", 0.5))
			for e: Node3D in foes:
				if not _in_field(f, Proj.aim_of(e), Proj.body_r(e)):
					continue
				var id2 := e.get_instance_id()
				var cnt := int((f["hit"] as Dictionary).get(id2, 0))
				if cnt >= int(f.get("max", 4)):
					continue
				(f["hit"] as Dictionary)[id2] = cnt + 1
				if _strike(e, float(f["u"]), {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": Vector3.UP}):
					_st(mode + "_hits", 1)
	# 灼烧
	for key: Variant in _burns.keys():
		var bn: Dictionary = _burns[key]
		var e2: Node3D = (bn["wr"] as WeakRef).get_ref() as Node3D
		bn["t"] = float(bn["t"]) - cdt
		bn["acc"] = float(bn["acc"]) + cdt
		if e2 == null or not Proj.alive(e2) or float(bn["t"]) < -0.01:
			_burns.erase(key)
			continue
		if float(bn["acc"]) >= BURN_TICK:
			bn["acc"] = float(bn["acc"]) - BURN_TICK
			if _strike(e2, BURN_U, {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": Vector3.UP}):
				_st("burn_hits", 1)
				LhFx.burst(Proj.aim_of(e2), 0.6, _look_aw(), false, 4, false)


func _in_field(f: Dictionary, p: Vector3, br: float) -> bool:
	match str(f["mode"]):
		"sea", "patch":
			var c: Vector3 = f["c"]
			return Vector2(p.x - c.x, p.z - c.z).length() <= float(f["r"]) + br and p.y - c.y < 3.5 and p.y - c.y > -1.0
		"road":
			var a: Vector3 = f["a"]
			var b: Vector3 = f["b"]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
			var q := a + ab * t
			return Vector2(p.x - q.x, p.z - q.z).length() <= 1.2 + br and p.y - q.y < 3.0 and p.y - q.y > -1.0
	return false


# ---------- Q 离火遁 / 火遁连爆 ----------

func _q(aw: bool) -> void:
	_dash_go(aw, hot() or aw, AQ_BOOM_U if aw else QT_BOOM_U)
	if aw:
		_after(AQ_GAP, func() -> void: _dash_go(true, true, AQ_BOOM_U))
	_heat_add(HEAT_Q)
	_st("aq_cast" if aw else "q_cast", 1)


func _dash_go(aw: bool, boom: bool, boom_u: float) -> void:
	var dir := stick_dir(false)
	if dir.length() < 0.3:
		dir = -player.cam.global_basis.z if player.cam != null else player.air._fwd()
		# 锁着的人在镜头方向 25° 内：直冲他（他在空中也冲得到 —— 只压平的话会从空中的人脚下钻过去，PvP q 量到 0）
		var t: Node3D = player.air.target
		var aimed := false
		if t != null and Proj.alive(t):
			var vt := Proj.aim_of(t) - player.center()
			if vt.length_squared() > 1.0 and dir.normalized().angle_to(vt.normalized()) <= 0.44:
				dir = vt
				aimed = true
		# 没对着人、又贴地（脚离地 < 1.2 米）时压平：镜头往上 / 往下歪一点（喷火 / 火柱的镜头会抬 7~9°，回正要一会儿）不该把火遁冲上天、
		# 离了地多滑 2.5 米（走查量到 16.5 米）或者扎进地里。空中照旧按镜头方向冲
		if not aimed and player.global_position.y - floor_y(player.global_position) < 1.2 and Vector2(dir.x, dir.z).length_squared() > 0.01:
			dir.y = 0.0
	dir = dir.normalized()
	var from := player.center()
	var to := from + dir * Q_DIST
	_dash = {"dir": dir, "left": Q_DIST, "gen": _gen, "hits": [], "from": from, "aw": aw}
	LhFx.dash_trail(from, to, aw or hot(), Q_T)
	LhFx.mouth_flare(_mouth(), -dir, aw, true)
	HeroFx.send(player, FX_DASH, from, dir * Q_DIST, (100.0 if boom else 0.0) + (1000.0 if aw else 0.0))
	if boom:
		var n := 0
		for e: Node3D in _foes_in(from, QT_BOOM_R):
			var v := Proj.aim_of(e) - from
			if _strike(e, boom_u, {"kb": 10.0, "stun": 0.45, "pstun": 0.3, "dir": (v.normalized() if v.length_squared() > 0.04 else -dir)}):
				n += 1
		LhFx.boom(from - dir * 0.6, QT_BOOM_R, aw, true)
		_st("dash_boom", 1)
		stat["dash_boom_hits"] = n
	_cam(0.15, 0.0, 0.0)
	if player.cam != null and player.cam.has_method("kick_rush"):
		player.cam.call("kick_rush", 0.6)
	Sfx.play("elem_fire_cast", -4.0, 0.94)
	Sfx.play("elem_fire_hit", -10.0, 1.09)
	stat["dash_from"] = player.global_position


func _tick_dash(cdt: float) -> void:
	if _dash.is_empty():
		return
	var air := player.air
	if int(_dash["gen"]) != _gen or air.state != air.A.ATTACK or (air.move_id != "lh13_q" and air.move_id != "lh13_aq"):
		_dash = {}
		return
	var spd := Q_DIST / Q_T
	var step := minf(spd * cdt, float(_dash["left"]))
	_dash["left"] = float(_dash["left"]) - step
	var dir: Vector3 = _dash["dir"]
	air.drive_vel = dir * (step / maxf(cdt, 1e-3)) * _edge_k()
	air.face_yaw = atan2(-dir.x, -dir.z) if absf(dir.y) < 0.95 else air.face_yaw
	# 碰到的人 0.3（只扣血不打断）
	var c := player.center()
	for e: Node3D in _foes_in(c, 1.8):
		if (_dash["hits"] as Array).has(e):
			continue
		(_dash["hits"] as Array).append(e)
		if _strike(e, Q_U, {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": dir}):
			_st("dash_hits", 1)
	if float(_dash["left"]) <= 0.01:
		air.drive_vel = Vector3.ZERO
		_dash = {}


# ---------- R 三昧真火 ----------

func _r() -> void:
	var aw := false
	var ht := heat >= R_TRUE_AT and _over_t <= 0.0
	var g := _gourd()
	if g != null:
		g.call("swell", 0.6)
	_spray_dir = _aim_dir()
	_pillar = {"t": 0.0, "gen": _gen, "hot": ht, "hits": {}, "acc": 0.0, "net": 0.0, "ring": 0.0, "from": player.global_position}
	var node := LhFx.spray(Callable(self, "_mouth"), Callable(self, "_spray_dir_fn"), aw, ht, R_REACH, 2.5, R_T)
	_pillar["node"] = weakref(node) if node != null else null
	HeroFx.send(player, FX_PILLAR, _mouth(), _spray_dir, R_T * 10.0 + (100.0 if ht else 0.0))
	LhFx.mouth_flare(_mouth(), _spray_dir, aw, true)
	CgFx.ring_warp(_mouth() + _spray_dir * 2.0, _spray_dir, 2.4, LhFx.glow(aw), 0.4, 0.07)
	_cam(0.25, 6.0, 0.0)
	Sfx.play("elem_fire_hit", -4.0, 0.91)
	Sfx.play("quake", -10.0, 1.2)
	_st("r_cast_hot" if ht else "r_cast", 1)


func _tick_pillar(cdt: float, dt: float) -> void:
	if _pillar.is_empty():
		return
	var air := player.air
	if int(_pillar["gen"]) != _gen:
		_pillar = {}
		return
	_pillar["t"] = float(_pillar["t"]) + cdt
	var done := float(_pillar["t"]) >= R_T or air.state != air.A.ATTACK or air.move_id != "lh13_r"
	if done:
		_pillar_end()
		return
	# 跟准星慢慢转（每秒最多 35°，R_TURN）
	var want := _aim_dir()
	var ang := _spray_dir.angle_to(want)
	if ang > 1e-3:
		var ax := _spray_dir.cross(want)
		if ax.length_squared() > 1e-8:
			_spray_dir = _spray_dir.rotated(ax.normalized(), minf(ang, R_TURN * cdt)).normalized()
	air.face_yaw = atan2(-_spray_dir.x, -_spray_dir.z)
	air.has_face = true
	air.drive_vel = -_spray_dir * RECOIL_PILLAR * _edge_k()
	# 每 0.1 秒一跳（真火每跳多 0.2 / 12）
	_pillar["acc"] = float(_pillar["acc"]) + cdt
	var ht := bool(_pillar["hot"])
	while float(_pillar["acc"]) >= SPRAY_TICK:
		_pillar["acc"] = float(_pillar["acc"]) - SPRAY_TICK
		var m := _mouth()
		var reach := _blocked(m, _spray_dir, R_REACH)
		var u := R_U + (R_TRUE_U / float(R_MAX) if ht else 0.0)
		for e: Node3D in _foes():
			var v := Proj.aim_of(e) - m
			var along := v.dot(_spray_dir)
			if along < 0.0 or along > reach + Proj.body_r(e) + 0.5:
				continue
			if (v - _spray_dir * along).length() > R_HALF_W + 0.55 + Proj.body_r(e):
				continue
			var id := e.get_instance_id()
			var cnt := int((_pillar["hits"] as Dictionary).get(id, 0))
			if cnt >= R_MAX:
				continue
			(_pillar["hits"] as Dictionary)[id] = cnt + 1
			if _strike(e, u, {"chip": true, "ranged": true, "kb": 0.0, "stun": 0.0, "pstun": 0.0, "dir": _spray_dir}):
				_st("r_hits", 1)
	# 沿路的波动 + 联机改方向
	_pillar["ring"] = float(_pillar["ring"]) - dt
	if float(_pillar["ring"]) <= 0.0:
		_pillar["ring"] = 0.25
		LhFx.pillar_rings(_mouth(), _spray_dir, R_REACH, false)
		_cam(0.08, 0.0, 0.0)
	_pillar["net"] = float(_pillar["net"]) - dt
	if float(_pillar["net"]) <= 0.0:
		_pillar["net"] = 0.2
		HeroFx.send(player, FX_SPRAY, _mouth(), _spray_dir, 500.0 + R_REACH)


func _pillar_end() -> void:
	var ht := bool(_pillar.get("hot", false))
	var n: Variant = _pillar.get("node")
	var node: Node3D = (n as WeakRef).get_ref() as Node3D if n is WeakRef else null
	if node != null and is_instance_valid(node):
		node.call("stop")
	var m := _mouth()
	var d := _spray_dir
	_pillar = {}
	var g := _gourd()
	if g != null:
		g.call("swell", 0.0)
	player.air.drive_vel = Vector3.ZERO
	# 真火：地上烧出一条 4 秒的火路（火柱扫过的那条线落到地上）
	if ht:
		var a := Vector3(m.x, floor_y(m), m.z)
		var reach := _blocked(m, d, R_REACH)
		var e := m + d * reach
		var b := Vector3(e.x, floor_y(e), e.z)
		if a.distance_to(b) > 2.0 and m.y - a.y < 6.0:
			_add_field({"mode": "road", "a": a, "b": b, "t": ROAD_T, "u": ROAD_U, "tick": 0.5, "max": 4})
			LhField.make_road(a, b, 1.2, ROAD_T, false, true)
			HeroFx.send(player, FX_ROAD, a, b - a, ROAD_T)
	# 放完必过热
	heat = HEAT_MAX
	_overheat()
	_st("r_end", 1)


# ---------- 终结 葫芦收天 ----------

func _fin_hit() -> void:
	Sfx.fin("lihuo_hulu", F_FIRE)
	var f := _flat_fwd()
	var gp := player.center() + f * F_AHEAD + Vector3.UP * 1.2
	var mouth := gp + _fin_axis(f) * 0.37 * F_GOURD_K
	var ground := Vector3(gp.x, floor_y(gp), gp.z)
	_fin = {"gp": gp, "mouth": mouth, "f": f, "g": ground, "gen": _gen}
	var gs := _fin_gourd(gp, f, true)
	if gs != null:
		Vfx.root.set_meta("lh13_fin_gs", weakref(gs))
	HeroFx.send(player, FX_FIN_SUCK, mouth, f, F_SUCK_R)
	for k in F_SUCKS.size():
		_after(float(F_SUCKS[k]), func() -> void: _fin_suck(mouth))
	_after(F_FLIP, func() -> void:
		var gw: Variant = Vfx.root.get_meta("lh13_fin_gs") if Vfx.root.has_meta("lh13_fin_gs") else null
		var gn: Node3D = (gw as WeakRef).get_ref() as Node3D if gw is WeakRef else null
		_fin_flip(gn, ground, true)
		HeroFx.send(player, FX_FIN_FIRE, ground, Vector3.UP, F_R))
	_after(F_FIRE, func() -> void: _fin_land(ground))
	var g := _gourd()
	if g != null:
		g.call("swell", 1.0)
	_cam(0.2, 4.0, 0.0)
	_st("fin_cast", 1)


func _fin_suck(mouth: Vector3) -> void:
	_fin_suck_fx(mouth, true)
	for e: Node3D in _foes_in(mouth, F_SUCK_R):
		var ec := Proj.aim_of(e)
		var to := mouth - ec
		var dist := to.length()
		var pull := minf(F_SUCK_PULL, maxf(dist - 2.0, 0.0))
		var dn := to / maxf(dist, 0.01)
		if _strike(e, F_SUCK_U, {"kb": _pull_kb(e, pull), "stun": 0.3, "pstun": 0.3, "dir": dn}):
			_drag(e, dn * pull, 0.25)
			_st("fin_suck", 1)
	_cam(0.12, 0.0, 0.0)


func _fin_land(ground: Vector3) -> void:
	var n := 0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - ground.x, ep.z - ground.z).length() > F_R + Proj.body_r(e) or ep.y - ground.y > 10.0:
			continue
		var d := ep - ground
		d.y = 0.0
		if _strike(e, F_U, {"kb": 16.0, "stun": 1.2, "pstun": 0.8, "heavy": true, "brk": true,
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.4 + Vector3.UP).normalized()}):
			n += 1
	if ground.y - floor_y(ground) < 0.8:
		blast(ground, 4.5, 1.4)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	LhFx.manga(ground + Vector3.UP * 1.5, 0.24, "葫芦收天")
	_st("fin_land", 1)
	stat["fin_hits"] = n
	_fin = {}
	var g := _gourd()
	if g != null:
		g.call("swell", 0.0)
	finish_all()


## 巨葫芦嘴的朝向：朝右侧、略朝下、稍往前 —— 葫芦横在画面上、从身后看是完整的侧影。
## 原来嘴正朝前方：从身后的镜头看正好是葫芦屁股的八棱端面（一个暗色八角块）；改成「前 0.75 + 右 0.55」后底还是朝着后上方的镜头
static func _fin_axis(f: Vector3) -> Vector3:
	var ff := Vector3(f.x, 0.0, f.z)
	ff = ff.normalized() if ff.length_squared() > 1e-4 else Vector3.FORWARD
	var side := ff.cross(Vector3.UP).normalized()
	return (side * 0.85 + ff * 0.25 - Vector3.UP * 0.45).normalized()


## 巨葫芦：在 gp 现形、长到 5 米多，葫芦嘴朝 _fin_axis(f)（倒吸）
static func _fin_gourd(gp: Vector3, f: Vector3, aw: bool) -> Node3D:
	if not LhFx.ok():
		return null
	# 巨葫芦：暗部提亮（背光那一面别成一团黑）+ 身上一圈发光的火纹（真火葫芦）
	var gp0 := LhFx.gourd_pal(aw).duplicate()
	gp0["lo"] = (gp0["lo"] as Color).lerp(gp0["hi"], 0.6)
	var m := LhFx.mat(gp0, 0.05, 4.0)
	var mi := LhFx._mi(LhFx.gourd_mesh(), m)
	var ck := MeshInstance3D.new()
	ck.mesh = LhFx.crack_mesh()
	ck.material_override = LhFx.flame_mat(aw, 0.004)
	ck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(ck)
	# 网格的嘴朝 -Y：转到朝 _fin_axis(f)（斜躺着、嘴对着前方偏右下）
	var ax := _fin_axis(f)
	var y := -ax
	var x := Vector3.UP.cross(y).normalized() if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var b := Basis(x, y, x.cross(y))
	# 网格中心在 -0.35：放到 gp 时整只葫芦居中
	var center_off := b * Vector3(0.0, -0.35, 0.0)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.1), gp - center_off * 0.1)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(mi):
			var s := lerpf(0.1, F_GOURD_K, k)
			mi.global_transform = Transform3D(b.rotated(ax, (1.0 - k) * 1.5).scaled(Vector3.ONE * s), gp - center_off * s), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	LhFx.pulse(mi, m, 0.6, 0.3)
	QiFx.wave(gp, 6.0, LhFx.glow(aw), 0.35, false, 0.05)
	LhFx.expire(mi, F_FIRE + 1.4)
	LhFx.sfx("elem_void_cast", -6.0, 0.88)
	return mi


## 倒吸一下：葫芦口一圈往里收的空间波动 + 往葫芦口流的火团 + 一把往里窜的针
static func _fin_suck_fx(mouth: Vector3, aw: bool) -> void:
	if not LhFx.ok():
		return
	var g := LhFx.glow(aw)
	QiFx.wave(mouth, F_SUCK_R, g, 0.35, true, 0.06)
	Vfx.space_ring(mouth, 2.2, g, 0.3, 0.05)
	var nn := 14 if not Vfx.lite else 7
	LhFx.driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		for i in nn:
			var a := randf() * TAU
			var r := randf_range(5.0, F_SUCK_R)
			var p := mouth + Vector3(cos(a) * r, randf_range(-2.0, 2.5), sin(a) * r)
			nd.call("puff", p, (mouth - p) * 2.6, 0.38, 0.6, 0.25, randf_range(0.4, 0.8), 2.2, 0.0, 0.0)
		return false)
	LhFx.needles(mouth, Vector3.UP, 1, aw, 3.0, 0.3, 0.07, 12)
	LhFx.sfx("elem_void_cast", -8.0, 0.91)


## 葫芦一翻：升到落点上空、嘴朝下；随后一柱蓝白真火从葫芦嘴压到地上
static func _fin_flip(gs: Node3D, ground: Vector3, aw: bool) -> void:
	var top := ground + Vector3.UP * 11.0
	if gs != null and is_instance_valid(gs):
		var b0 := gs.global_basis
		var p0 := gs.global_position
		var s := b0.get_scale().x
		var b1 := Basis.IDENTITY.scaled(Vector3.ONE * s)      # 嘴朝 -Y = 朝下
		var tw := gs.create_tween()
		tw.tween_method(func(k: float) -> void:
			if is_instance_valid(gs):
				gs.global_transform = Transform3D(b0.orthonormalized().slerp(Basis.IDENTITY, k).scaled(Vector3.ONE * s), p0.lerp(top - b1 * Vector3(0.0, -0.35, 0.0), k * k)), 0.0, 1.0, F_FIRE - F_FLIP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(0.7)
		var m := gs.material_override as ShaderMaterial
		tw.tween_method(func(f: float) -> void: LhFx.set_fade(m, f), 1.0, 0.0, 0.3)
		tw.tween_callback(gs.queue_free)
	LhFx.later(F_FIRE - F_FLIP, func() -> void: _fin_fire_fx(ground, F_R, aw))


## 火柱压下来：竖直的一大柱真火（dragon_breath 从天往下喷）+ 落地最大的一下（不闪全屏）
static func _fin_fire_fx(ground: Vector3, r: float, aw: bool) -> void:
	if not LhFx.ok():
		return
	var top := ground + Vector3.UP * (11.0 - 0.72 * F_GOURD_K)
	var mf := func() -> Vector3: return top
	var df := func() -> Vector3: return Vector3.DOWN
	LhFx.spray(mf, df, aw, true, 12.0, r * 0.9, 0.7)
	var g := LhFx.glow(aw)
	QiFx.wave(ground + Vector3.UP * 0.4, r * 2.2, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.4, r * 1.4, g, 0.42, false, 0.06, 0.08)
	CgFx.ring_warp(ground + Vector3.UP * 0.3, Vector3.UP, r * 1.6, g, 0.55, 0.08)
	for k in 3:
		LhFx.ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.5 + 0.2 * float(k)), r * (1.6 + 0.5 * float(k)), 0.5 + 0.1 * float(k), aw, 0.7, 0.1 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.5, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.5)
	LhFx.burst(ground + Vector3.UP * 0.6, r * 0.9, aw, true, 30, true)
	HeroFx.block_ring(ground, r * 0.85, [Color(0.15, 0.1, 0.1), Color(0.34, 0.33, 0.36), (LhFx.fire(aw)["body"] as Color)], 14 if not Vfx.lite else 8, 0.9, 1.6, 0.5)
	LhFx.tear(ground + Vector3.UP * 1.5, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	LhFx.needles(ground + Vector3.UP * 0.4, Vector3.UP, 0, aw, 6.0, 0.5, 0.12, 28)
	Vfx.shockwave(ground + Vector3.UP * 0.6, Vector3.UP, g, 2.2)
	LhFx.sfx("quake", -3.0, 0.8)
	LhFx.sfx("elem_fire_hit", -2.0, 0.91)


# ---------- 3C ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _fin.is_empty():
		return {"dist": 1.5, "height": 1.2, "fov": 6.0, "lag": 0.2, "rate": 4.0}
	if not _pillar.is_empty():
		# 镜头挪到左肩后、放低、视角往上抬 9°：火柱从右手的葫芦斜着横穿画面（正后方看过去只剩一个断面，手册第八节；
		# 第一版还往上抬了 0.9 米，逐帧里俯得太陡，16 米的火柱压成人跟前一团）
		return {"fov": 8.0, "dist": 1.15, "side": -3.0, "height": 0.1, "pitch": 0.16, "lag": 0.12, "rate": 5.0}
	if not _dash.is_empty():
		var lat := (_dash["dir"] as Vector3).dot(player.cam.global_basis.x) if player.cam != null else 0.0
		return {"fov": 12.0, "roll": -lat * 0.12, "lag": 0.15, "rate": 8.0}
	if _spraying:
		return {"fov": 4.0, "dist": 1.0, "side": -2.0, "height": 0.05, "pitch": 0.12, "lag": 0.12, "rate": 5.0}
	return {}


func btn_text(id: String) -> String:
	if id != "attack" or not _fruit_on():
		return ""
	if _over_t > 0.0:
		return "烟"
	return "炽" if heat >= TRUE_AT else "喷"


## 触屏攻键外圈画火候（touch_controls._kit_ring，2026-12-03 协调会话加的接口）：[0~1, 颜色]，[] = 不画。
## 颜色跟葫芦三档一致：平时琥珀火色 · ≥ 70 真火（烧红）· 觉醒蓝白三昧；过热那 1.5 秒（觉醒 0.8）白 / 烟灰快闪、圈按剩余时间往回退
## （和攻键上的「烟」字一起：一眼看出现在喷不了）
const RING_FIRE := Color(1.0, 0.66, 0.2)
const RING_TRUE := Color(1.0, 0.24, 0.1)
const RING_AW := Color(0.36, 0.66, 1.0)
const RING_AW_TRUE := Color(0.68, 0.88, 1.0)      # 别太白：过热是纯白 / 烟灰闪（第一版 #e6f7ff 截图里和过热的白分不太开）
const RING_OVER_A := Color(1.0, 1.0, 1.0)
const RING_OVER_B := Color(0.42, 0.46, 0.54)
const RING_WARN_AT := 90.0


func btn_ring(id: String) -> Array:
	if id != "attack" or not _fruit_on():
		return []
	if _over_t > 0.0:
		var ot := OVER_T_AW if _look_aw() else OVER_T
		var blink := fmod(float(Time.get_ticks_msec()) * 0.001, 0.16) < 0.08
		return [clampf(_over_t / ot, 0.0, 1.0), RING_OVER_A if blink else RING_OVER_B]
	var k := clampf(heat / HEAT_MAX, 0.0, 1.0)
	var col := RING_FIRE
	if _look_aw():
		col = RING_AW_TRUE if heat >= TRUE_AT else RING_AW
	elif heat >= TRUE_AT:
		col = RING_TRUE
	if heat >= RING_WARN_AT:
		# 快过热了（DESIGN 第四节「≥ 95 闪」）：往白里柔和地呼吸（过热是白 / 烟灰硬闪，两种一眼分得开）
		col = col.lerp(Color.WHITE, 0.5 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.02)))
	return [k, col]


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and (_spraying or not _pillar.is_empty()) else 0


# ---------- 瞄准 / 判定小工具 ----------

## 喷的方向：镜头正前（带俯仰）；锁着的人在 15° 内就对准他
## 喷的方向：葫芦嘴 → 准星落点（镜头眼睛沿正前走，先碰到地面就停，最远 AIM_FAR）；锁着的人在这个方向 15° 内 = 对准他。
## 2026-12-02 逐帧：原来直接用镜头 rig 的正前，镜头往下俯着，火柱 / 喷火出嘴两三米就扎进地里溅开（从身后看只剩人跟前一团火）
func _aim_dir() -> Vector3:
	var m := _mouth()
	var eye := m
	var fw := player.air._fwd() as Vector3
	var c3: Camera3D = player.get_viewport().get_camera_3d() if player.is_inside_tree() else null
	if c3 != null:
		eye = c3.global_position
		fw = -c3.global_basis.z
	elif player.cam != null:
		fw = -player.cam.global_basis.z
	fw = fw.normalized()
	# 没吸到人时：葫芦嘴 → 准星落点。从角色前方 3 米处开始找：镜头俯得陡时，准星射线在人身后就碰到地面了，
	# 那样「嘴 → 落点」是往后喷（逐帧里火往镜头这边喷）
	var f := fw
	if c3 != null:
		var hit := eye + fw * AIM_FAR
		var s := maxf((m - eye).dot(fw) + 3.0, 2.0)
		while s < AIM_FAR:
			var q := eye + fw * s
			if q.y <= floor_y(q) + 0.05:
				hit = q
				break
			s += 1.0
		var v0 := hit - m
		if v0.length_squared() > 0.25:
			f = v0.normalized()
	# 吸附：锁着的人离准星 15° 内 = 从葫芦嘴直接对准他。两种量法任一满足就算：
	# 镜头眼睛 → 他 和镜头正前的夹角（准星离他多远，镜头俯得陡也准）；或者 嘴 → 落点 和 嘴 → 他 的夹角
	var t: Node3D = player.air.target
	if t != null and Proj.alive(t):
		var at := Proj.aim_of(t)
		var v := at - m
		if v.length_squared() > 0.25 and (fw.angle_to((at - eye).normalized()) <= AIM_SNAP or f.angle_to(v.normalized()) <= AIM_SNAP):
			return v.normalized()
	if f.y < AIM_DOWN and m.y - floor_y(m) < 3.0:
		var flat := Vector3(f.x, 0.0, f.z)
		if flat.length_squared() > 1e-4:
			f = (flat.normalized() * sqrt(1.0 - AIM_DOWN * AIM_DOWN) + Vector3.UP * AIM_DOWN).normalized()
	return f


func _flat_fwd() -> Vector3:
	var f := _aim_dir()
	f.y = 0.0
	if f.length_squared() < 1e-4:
		f = player.air._fwd()
		f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


## 从 m 沿 d 走 reach 米：先碰到地面 / 实心就停在那儿
func _blocked(m: Vector3, d: Vector3, reach: float) -> float:
	var s := 0.75
	while s < reach:
		var q := m + d * s
		if q.y <= floor_y(q) + 0.05:
			return s
		s += 0.75
	var w := _solid(m, m + d * reach)
	if w != Vector3.INF:
		return m.distance_to(w)
	return reach


func _solid(a: Vector3, b: Vector3) -> Vector3:
	var s: Vector3 = player.solid_hit(a, b, 0.5)
	if s != Vector3.INF:
		return s
	if not player.is_inside_tree():
		return Vector3.INF
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(a, b, 1, [player.get_rid()])
	var r := space.intersect_ray(q)
	if r.is_empty():
		return Vector3.INF
	var col: Variant = r.get("collider")
	if col is StaticBody3D or col is GridMap or col is CSGShape3D:
		return r["position"] as Vector3
	return Vector3.INF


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


## 打一下：伤害按单位（熟练倍率 _hit_one 里乘）；chip = 只扣血不打断（持续伤害）
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": "", "dir": d, "ranged": bool(opt.get("ranged", false))}
	if bool(opt.get("chip", false)):
		info["chip"] = true
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


## 拉人的击退速度（同引魂铃：真人 / AI 斗法者位移 ≈ kb² / 60）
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


var _drags: Array = []


## 拖位置（地上的木桩 / 本机的野怪；联机木偶 / 真人靠击退）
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
	if not _fruit_on():
		return
	# 火候：过热计时 / 停喷 0.5 秒后降
	if _over_t > 0.0:
		_over_t -= cdt
		if _over_t <= 0.0:
			_over_t = 0.0
			heat = 0.0
			_heat_sync()
	elif not _spraying and _pillar.is_empty():
		_cool_wait += cdt
		if _cool_wait >= HEAT_COOL_WAIT and heat > 0.0:
			heat = maxf(heat - HEAT_COOL * cdt, 0.0)
			_heat_sync()
	_tick_spray(cdt, dt)
	_tick_shots(cdt)
	_tick_fields(cdt)
	_tick_dash(cdt)
	_tick_pillar(cdt, dt)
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
	_clear_all()
	heat = 0.0
	_over_t = 0.0
	_tier_sent = -1
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	_heat_sync()


func on_fruit_end() -> void:
	_spray_stop("end")
	_clear_all()
	Look.detach_half(player.hero, 0.3)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


func _clear_all() -> void:
	for b: Dictionary in _shots:
		var node: Variant = (b["node"] as WeakRef).get_ref() if b["node"] is WeakRef else null
		if node != null and is_instance_valid(node):
			(node as Node).call("finish")
	_shots.clear()
	_fields.clear()
	_burns.clear()
	_evs.clear()
	_drags.clear()
	_dash = {}
	if not _pillar.is_empty():
		var pn: Variant = _pillar.get("node")
		var node2: Node3D = (pn as WeakRef).get_ref() as Node3D if pn is WeakRef else null
		if node2 != null and is_instance_valid(node2):
			node2.call("stop")
	_pillar = {}
	_fin = {}
	_m1_down = false


static func _end_fx(c: Vector3) -> void:
	if LhFx.ok():
		LhFx.smoke_at(c, 0.8, 3)
		LhFx.ring(c - Vector3.UP * 0.4, Vector3.UP, 1.2, 2.6, 0.3, false, 0.5)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _gourd() -> Node3D:
	return LhGourd.of(player.hero) if player != null and player.hero != null else null


## 葫芦嘴（世界坐标）：火流 / 火珠都从这里出
func _mouth() -> Vector3:
	var g := _gourd()
	if g != null:
		return g.call("mouth_pos")
	return player.center() + player.air._fwd() * 0.8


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
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			_eat_fx(pos, aw)
		FX_END:
			_end_fx(pos)
		FX_SPRAY:
			if v >= 500.0:
				_remote_stream("lh13_rp", pos, dir, aw, true, R_REACH, 2.5, 0.0)
			else:
				var ht := v >= 100.0
				_remote_stream("lh13_rs", pos, dir, aw, ht, SPRAY_REACH, 1.0, 0.0)
		FX_PELLET:
			var p: Node3D = LhBall.make(aw, false, PELLET_R * 1.4, true)
			if p != null:
				p.set("boom_r", 1.1)
				p.call("fly", pos, dir, PELLET_SPEED, PELLET_RANGE)
			LhFx.mouth_flare(pos, dir, aw, false)
		FX_BALL:
			var ht2 := int(v) % 10 == 1
			var homing := int(v / 10.0) % 10 == 1
			var home: Node3D = null
			if homing and Vfx.root != null:
				home = Vfx.root.get_tree().get_first_node_in_group("player") as Node3D
			var b: Node3D = LhBall.make(aw, ht2, (0.55 if aw else (ET_BALL if ht2 else E_BALL)), true)
			if b != null:
				b.set("boom_r", AE_R if aw else (ET_R if ht2 else E_R))
				b.call("fly", pos, dir, AE_SPEED if aw else E_SPEED, E_RANGE, home, AE_TURN if homing else 0.0)
			LhFx.mouth_flare(pos, dir, aw, true)
		FX_BOOM:
			var ht3 := v >= 100.0
			LhFx.boom(pos, v - (100.0 if ht3 else 0.0), aw, ht3)
		FX_WALL:
			var sec := floorf(v / 100.0)
			var L := v - sec * 100.0
			var ht4 := sec >= 5.0
			LhField.make_wall(pos, dir, L, ZT_H if ht4 else Z_H, sec, aw, ht4)
			_wall_fx(pos, dir, aw)
		FX_DASH:
			var boom := v >= 100.0
			var dl := dir.length()
			var dn := dir / maxf(dl, 0.01)
			LhFx.dash_trail(pos, pos + dir, aw or boom, Q_T)
			if boom:
				LhFx.boom(pos - dn * 0.6, QT_BOOM_R, aw, true)
		FX_PILLAR:
			var ht5 := int(v / 100.0) % 10 == 1
			var sec2 := fmod(v, 100.0) / 10.0
			_remote_stream("lh13_rp", pos, dir, aw, ht5, R_REACH, 2.5, sec2)
		FX_HEAT:
			var gn := _gourd_near(pos, 3.0)
			if gn != null:
				gn.call("set_heat", int(round(v)))
		FX_AWK:
			LhFx.awk_burst(pos, v, true)
		FX_FIN_SUCK:
			var gp := pos - _fin_axis(dir) * 0.37 * F_GOURD_K
			var gs := _fin_gourd(gp, dir, true)
			if gs != null and Vfx.root != null:
				Vfx.root.set_meta("lh13_fin_gs_r", weakref(gs))
			for k in F_SUCKS.size():
				LhFx.later(float(F_SUCKS[k]), func() -> void: _fin_suck_fx(pos, true))
		FX_FIN_FIRE:
			var gw: Variant = Vfx.root.get_meta("lh13_fin_gs_r") if Vfx.root != null and Vfx.root.has_meta("lh13_fin_gs_r") else null
			var gn2: Node3D = (gw as WeakRef).get_ref() as Node3D if gw is WeakRef else null
			_fin_flip(gn2, pos, true)
		FX_SEA:
			var sec3 := floorf(v / 100.0)
			var r := v - sec3 * 100.0
			LhField.make_sea(pos, r, sec3, aw)
		FX_ROAD:
			LhField.make_road(pos, pos + dir, 1.2, v, aw, true)


## 远端的一道火流 / 火柱：记在 Vfx.root 的 meta 上（位置 / 方向 / 最后一次收到的时刻），0.35 秒没新包就收
static func _remote_stream(key: String, pos: Vector3, dir: Vector3, aw: bool, ht: bool, reach: float, width: float, dur: float) -> void:
	if not LhFx.ok():
		return
	var now := Time.get_ticks_msec()
	var st: Dictionary = Vfx.root.get_meta(key, {})
	st["pos"] = pos
	st["dir"] = dir
	st["t"] = now
	if dur > 0.0:
		st["until"] = now + int(dur * 1000.0)
	Vfx.root.set_meta(key, st)
	var wr: Variant = st.get("node")
	var node: Node3D = (wr as WeakRef).get_ref() as Node3D if wr is WeakRef else null
	if node != null and is_instance_valid(node) and bool(node.get("active")):
		return
	var mf := func() -> Variant:
		if Vfx.root == null or not is_instance_valid(Vfx.root):
			return null
		var s: Dictionary = Vfx.root.get_meta(key, {})
		return s.get("pos")
	var df := func() -> Variant:
		if Vfx.root == null or not is_instance_valid(Vfx.root):
			return null
		var s: Dictionary = Vfx.root.get_meta(key, {})
		var t := Time.get_ticks_msec()
		if t - int(s.get("t", 0)) > 350 and t > int(s.get("until", 0)):
			return null
		return s.get("dir")
	var n := LhFx.spray(mf, df, aw, ht, reach, width, 30.0)
	st["node"] = weakref(n) if n != null else null
	Vfx.root.set_meta(key, st)


static func _gourd_near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(LhGourd.GROUP):
		var g := n as Node3D
		if g == null or not is_instance_valid(g) or bool(g.get("_dying")):
			continue
		var d := g.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = g
	return best


static func warm_nodes() -> Array:
	return LhFx.warm_nodes()
