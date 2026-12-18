extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「虚空摄石」的技能脚本（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/xukong_sheshi/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 XukongSheshiKit），air_melee._layer_moves = def_xukong_sheshi.DEF.moves。招式都是 "show"。
##
## 核心：虚空裂隙（xs_rift.gd，本机建 local 的一对，对面 remote_fx 建同样的一对只画）+ 紫晶弹药（0~6，绕身看得见）。
##   E 虚空投石   绕身紫晶甩出 ≤3 颗（0.12 秒一颗、45 米/秒、30 米）每颗 0.3（远程，护体正面能拨）；没石头按不出（「无石」）
##                石头穿过入口 = 出口先白光一闪 0.2 秒、再从出口冲出来射向出口 12 米内的人（瞄准在进门那一刻定死、不追；从背后来：正面护体挡不住）
##                觉醒 星陨三连：6 颗、不耗石头、略追人、每颗 0.25
##   Z 裂隙       0.3 秒撕开一对门（入口身前 3 米、正面朝你；出口在目标身后 4 米、正面朝目标，没目标在前方 26 米）、在场 5 秒；
##                出口裂开那一下吸 2.2 米内的人（0.3、拉 2 米）。觉醒 虚空回廊：两对门（第二对在身侧 → 目标侧面）、8 秒、穿一次门回一次闪现
##   3C 裂隙穿行：碰到入口（1.4 米内）= 从出口外 1.6 米冲出来、速度大小原样带出（至少 12 米/秒）、0.35 秒保持冲势、镜头 warp_follow 平滑滑过去 + fov 鼓一下；
##                入口 3 米内按闪现 = 直接穿（扣一次闪现）；同一对门 0.4 秒内不重复穿；触屏「闪」写「入」
##   Q 摄石       前摇 0.3（身周一圈裂纹）→ 脚下地里扯出 3 颗紫晶（地上 3 个坑，kit.blast）+ 6 米内的人往你这边拽 3 米（0.35）。觉醒 6 颗 / 9 米 / 5 米 / 0.5
##   R 虚空坍缩   ≥2 颗才放：全扔到 18 米内的目标那儿绕成奇点（0.25 秒飞到）→ 三拍往里吸（0.27 秒一拍，每拍 0.1）→ 坍缩 0.6 + 0.03 × 石头
##   终结 归墟    目标头上 12 米撕开 6 米大裂隙，周围地里扯出 12 块大石（12 个坑）飞进裂隙 → 1.0 秒石头雨砸下 7 米圈：2.1、破防、打飞；裂隙合上；finish_all
## 延时的判定走 _after（认 _gen、战斗时钟）。号段 1630~1659。故意不写 class_name。

const Def := preload("res://scripts/inherit/xukong_sheshi/def_xukong_sheshi.gd")
const Look := preload("res://scripts/inherit/xukong_sheshi/look_xukong_sheshi.gd")
const XsFx := preload("res://scripts/inherit/xukong_sheshi/xs_fx.gd")
const XsBody := preload("res://scripts/inherit/xukong_sheshi/xs_body.gd")
const XsRift := preload("res://scripts/inherit/xukong_sheshi/xs_rift.gd")
const XsStone := preload("res://scripts/inherit/xukong_sheshi/xs_stone.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1630
const FX_EAT := FX0 + 0           # 吃下去：pos 人 / roll 1000 = 觉醒配色
const FX_END := FX0 + 1           # 传承结束：pos 人
const FX_STONE := FX0 + 2         # 甩出一颗：pos 出手点 / dir 方向 / roll 1000 × 觉醒
const FX_RIFT_IN := FX0 + 3       # 入口：pos 门心 / dir 门的朝向 / roll 存在秒 + 100 × 对编号 + 10000 × 觉醒
const FX_RIFT_OUT := FX0 + 4      # 出口：同上
const FX_RIFT_END := FX0 + 5      # 一对门提前合上：roll 对编号
const FX_PASS := FX0 + 6          # 自己穿门：pos 入口 / dir 出口 − 入口 / roll 距离
const FX_EMERGE := FX0 + 7        # 石头从出口出来前的闪：pos 出口 / dir 新方向 / roll 1000 × 觉醒
const FX_RIP := FX0 + 8           # 摄石的坑：pos 坑 / roll 颗数
const FX_STONES := FX0 + 9        # 绕身紫晶数：pos 人 / roll 颗数（变了才发）
const FX_SINGULARITY := FX0 + 10  # 奇点：pos / roll 石头数 + 1000 × 觉醒
const FX_COLLAPSE := FX0 + 11     # 坍缩：pos / roll 半径
const FX_AWK := FX0 + 12          # 觉醒开场：pos 人 / roll 半径
const FX_FIN_RIFT := FX0 + 13     # 终结大裂隙：pos 裂隙心 / roll 半径
const FX_FIN_FALL := FX0 + 14     # 终结石头雨：pos 落点（地面）/ roll 半径
const FX_QWARN := FX0 + 15        # 摄石的预警：pos 人 / dir 地面点 − 人 / roll 半径 + 1000 × 觉醒
const FX_HIT := FX0 + 16          # 石头打中：pos 命中点 / dir 石头方向 / roll 1000 × 觉醒

const MV := [["xs21_e", "xs21_ae"], ["xs21_z", "xs21_az"], ["xs21_q", "xs21_aq"], ["xs21_r", "xs21_ar"]]

# ---- 弹药 ----
const STONE_MAX := 6
const EAT_STONES := 3
# ---- E ----
const E_U := 0.3
const E_N := 3
const E_GAP := 0.12
const STONE_SPEED := 45.0
const STONE_RANGE := 30.0
const STONE_HIT_R := 0.9
const AE_U := 0.25
const AE_N := 6
const AE_GAP := 0.08
const AE_TURN := 2.5
const PORT_HIDE := 0.2
const PORT_SEEK := 12.0
const PORT_TURN := 0.0            # 穿门的石头不追：瞄准在进门那一刻定死（出口白光 0.2 秒里横闪 = 躲开；站着不动 = 从背后挨）
const PORT_RANGE := 20.0
# ---- Z / 3C ----
const Z_IN_AHEAD := 3.0
const Z_EXIT_RANGE := 26.0
const Z_BEHIND := 4.0
const Z_LIFE := 5.0
const Z_OPEN := 0.3
const Z_SUCK_R := 2.2
const Z_SUCK_U := 0.3
const Z_SUCK_PULL := 2.0
const AZ_LIFE := 8.0
const AZ_SIDE := 5.0
const RIFT_SIZE := 1.2
const DOOR_R := 1.5               # 穿门判定：离门心多近算碰到 / 石头穿过门面时离门心多近
const PASS_R := 1.4
const PASS_MIN_SPEED := 12.0
const PASS_CD := 0.4
const PASS_DRIVE := 0.35
const PASS_CAM := 0.5
const BLINK_R := 3.0
# ---- Q ----
const Q_N := 3
const Q_R := 6.0
const Q_U := 0.35
const Q_PULL := 3.0
const AQ_N := 6
const AQ_R := 9.0
const AQ_U := 0.5
const AQ_PULL := 5.0
const RIP_FLY := 0.35
# ---- R ----
const R_MIN := 2
const R_RANGE := 18.0
const R_AHEAD := 10.0
const R_FLY := 0.25
const R_PULSE_U := 0.1
const R_PULSES := [0.27, 0.54, 0.81]
const R_PULL := 1.6
const R_SING_R := 5.0
const R_COLLAPSE_AT := 0.85
const R_U := 0.6
const R_PER := 0.03
# ---- 终结 ----
const F_RANGE := 22.0
const F_AHEAD := 10.0
const F_U := 2.1
const F_R := 7.0
const F_RIFT_H := 7.0              # 大裂隙在目标上方多高（12 米在默认机位里拍不到）
const F_RIFT_S := 6.0
const F_LOCK := 0.5
const F_FALL_AT := 1.0
const F_DROP := 0.22
const F_CRATERS := 12
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var stones := 0
var _evs: Array = []
var _flying: Array = []          # {wr, u, aw, ported, gen}
var _pairs: Array = []           # {pid, in, out, cd, aw}
var _pid := 0
var _pass_t := 0.0
var _pass_vel := Vector3.ZERO
var _cam_t := 0.0
var near_in := false
var _fin := {}
var _drags: Array = []


# ---------- 出招 ----------

func press(i: int) -> void:
	if i >= 0 and i <= 3 and not slot_locked(i) and not _locked() and _need(i) > stones and _cd_left(i, _aw(i)) <= 0.0:
		_deny()
		_lock_pop("无石")
		_st("no_stone", 1)
		return
	super.press(i)


## 这一招要几颗石头（觉醒版不耗）
func _need(i: int) -> int:
	if _aw(i):
		return 0
	match i:
		0:
			return 1
		3:
			return R_MIN
	return 0


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), _pick(), false, true)


## 出招认谁：正在交战的目标（26 米内活着）优先，没有再自动索敌
func _pick() -> Node3D:
	var t: Node3D = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) <= 26.0:
		return t
	return player.air.pick_target()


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
			_e(id == "xs21_ae")
		"z":
			_z_hit()
		"q":
			_q(id == "xs21_aq")
		"r":
			if id == "xs21_ar":
				_fin_cast()
			else:
				_r()


func _on_start(tag: String, id: String, aw: bool) -> void:
	var b := _body()
	match tag:
		"z":
			_z_open(id == "xs21_az")
		"q":
			var c := player.center()
			var r := AQ_R if id == "xs21_aq" else Q_R
			var g := Vector3(c.x, floor_y(c), c.z)
			XsFx.rip_warn(c, g, r, 0.3, _look_aw())
			HeroFx.send(player, FX_QWARN, c, g - c, r + (1000.0 if _look_aw() else 0.0))
		"r", "e":
			if b != null:
				b.call("gather", 0.25)
			QiFx.wave(player.center(), 2.4, XsFx.glow(aw), 0.22, true, 0.04)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	_eat_fx(c, Vector3(c.x, floor_y(c), c.z), aw, player)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, g: Vector3, aw: bool, to: Node3D) -> void:
	if not XsFx.ok():
		return
	QiFx.wave(c, 3.5, XsFx.glow(aw), 0.3, true, 0.05)
	XsFx.ring(c, Vector3.UP, 0.3, 2.2, 0.3, aw, "white")
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.4
		var p := g + Vector3(cos(a), 0.0, sin(a)) * 2.5
		XsFx.crater_fx(p, aw)
		XsFx.rip_fly(p, to, 0.35 + 0.05 * float(k), aw)
	XsFx.sfx("elem_void_cast", -6.0, 1.06)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var c := player.center()
	XsFx.awk_burst(c, 5.0, _look_aw())


func _awk_hit() -> void:
	var c := player.center()
	XsFx.awk_burst(c, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_set_stones(STONE_MAX)
	_cam(0.2, 5.0, 0.0)
	_st("awk", 1)


# ---------- E 虚空投石 / 星陨三连 ----------

func _e(aw: bool) -> void:
	var n := AE_N if aw else mini(E_N, stones)
	if n <= 0:
		return
	var t: Node3D = player.air.target
	var twr: WeakRef = weakref(t) if t != null else null
	var b := _body()
	var froms: Array = []
	for k in n:
		froms.append(b.call("stone_pos", k) if b != null and not aw else _void_p())
	if not aw:
		_set_stones(stones - n)
	for k in n:
		var kk := k
		var from: Vector3 = froms[k]
		_after((AE_GAP if aw else E_GAP) * float(k), func() -> void: _throw_one(from, kk, aw, twr))
	_st("e_cast", 1)
	_st("e_stones", n)


func _throw_one(from: Vector3, k: int, aw: bool, twr: WeakRef) -> void:
	var t: Node3D = twr.get_ref() as Node3D if twr != null else null
	var dir: Vector3
	if t != null and Proj.alive(t):
		dir = (Proj.aim_of(t) - from).normalized()
	else:
		dir = aim_dir(null)
	if aw:
		var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.95 else Vector3.RIGHT
		dir = (dir + side * (float(k % 3) - 1.0) * 0.12 + Vector3.UP * (0.05 if k >= 3 else -0.02)).normalized()
	var v := dir * STONE_SPEED
	var s := XsStone.spawn(from, v, aw, true, STONE_RANGE / STONE_SPEED, t if aw else null, AE_TURN if aw else 0.0, 0.58 if not aw else 0.48)
	if s != null:
		_flying.append({"wr": weakref(s), "u": AE_U if aw else E_U, "aw": aw, "ported": false, "gen": _gen, "t": twr})
	HeroFx.send(player, FX_STONE, from, dir, 1000.0 if aw else 0.0)
	Sfx.play("whoosh_fist", -10.0, 1.3 + 0.05 * float(k))


## 一颗石头的线段 a → b 有没有穿过门（门心 c、朝向 n、半径 DOOR_R）
func _through(a: Vector3, b: Vector3, door: Node3D) -> bool:
	var c := door.global_position
	var n: Vector3 = door.get("normal")
	var da := (a - c).dot(n)
	var db := (b - c).dot(n)
	if b.distance_to(c) < 1.0:
		return true
	if da * db > 0.0 or absf(da - db) < 1e-5:
		return false
	var x := a + (b - a) * (da / (da - db))
	return x.distance_to(c) <= DOOR_R


func _stones_tick() -> void:
	for k in range(_flying.size() - 1, -1, -1):
		var fl: Dictionary = _flying[k]
		var s: Node3D = (fl["wr"] as WeakRef).get_ref() as Node3D
		if s == null or not is_instance_valid(s) or bool(s.get("popped")) or int(fl["gen"]) != _gen:
			if s != null and is_instance_valid(s) and int(fl["gen"]) != _gen:
				s.call("pop", false)
			_flying.remove_at(k)
			continue
		if float(s.get("hide_t")) > 0.0:
			continue
		var p := s.global_position
		var pr: Vector3 = s.get("prev")
		# 穿门：从入口进去 → 出口闪 0.2 秒 → 冲出来拐向出口 12 米内的人
		if not bool(fl["ported"]):
			var ported := false
			for pair: Dictionary in _pairs:
				var rin: Node3D = (pair["in"] as WeakRef).get_ref() as Node3D
				var rout: Node3D = (pair["out"] as WeakRef).get_ref() as Node3D
				if rin == null or rout == null or not bool(rin.call("is_open")) or not bool(rout.call("is_open")):
					continue
				if _through(pr, p, rin):
					_port(s, fl, rin, rout)
					ported = true
					break
			if ported:
				continue
		for e: Node3D in _foes():
			# 按这一帧飞过的线段判（45 米/秒：低帧率时一帧好几米，只看终点会穿过去）
			if _seg_d(pr, p, Proj.aim_of(e)) > STONE_HIT_R + Proj.body_r(e):
				continue
			var v: Vector3 = s.get("vel")
			if _strike(e, float(fl["u"]), {"kb": 4.0, "stun": 0.3, "pstun": 0.25, "ranged": true, "dir": v.normalized()}):
				_st("e_hits", 1)
				if bool(fl["ported"]):
					_st("port_hits", 1)
				stat["e_hit_ms"] = Time.get_ticks_msec()
			else:
				_st("e_blocked", 1)
			XsFx.hit_ring(Proj.aim_of(e), v.normalized(), bool(fl["aw"]))
			HeroFx.send(player, FX_HIT, Proj.aim_of(e), v.normalized(), 1000.0 if bool(fl["aw"]) else 0.0)
			s.call("pop", false)
			_flying.remove_at(k)
			break


static func _seg_d(a: Vector3, b: Vector3, q: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-8:
		return q.distance_to(a)
	return q.distance_to(a + ab * clampf((q - a).dot(ab) / l2, 0.0, 1.0))


func _port(s: Node3D, fl: Dictionary, rin: Node3D, rout: Node3D) -> void:
	var on: Vector3 = rout.get("normal")
	var at := rout.global_position + on * 0.6
	var t: Node3D = null
	var bd := PORT_SEEK
	# 先认它扔出去时瞄的那个人（在出口 12 米内）；不在再挑离出口最近的
	var tw0: Variant = fl.get("t")
	var t0: Node3D = (tw0 as WeakRef).get_ref() as Node3D if tw0 is WeakRef else null
	if t0 != null and Proj.alive(t0) and Proj.aim_of(t0).distance_to(at) <= PORT_SEEK:
		bd = -1.0
		t = t0
	for e: Node3D in _foes():
		var d := Proj.aim_of(e).distance_to(at)
		if d < bd:
			bd = d
			t = e
	var dir := on
	if t != null:
		dir = (Proj.aim_of(t) - at).normalized()      # 瞄进门这一刻他在哪（不追）
	s.call("port", at, dir * STONE_SPEED, PORT_HIDE, t, PORT_TURN, PORT_RANGE / STONE_SPEED)
	fl["ported"] = true
	rin.call("pulse_pass", false)
	rout.call("flash")
	var aw := bool(fl["aw"])
	HeroFx.send(player, FX_EMERGE, at, dir, 1000.0 if aw else 0.0)
	_st("port_n", 1)


# ---------- Z 裂隙 / 虚空回廊（门在出手那一刻撕开，0.3 秒开好）----------

func _z_open(aw: bool) -> void:
	var t: Node3D = player.air.target
	var c := player.center()
	var f := aim_dir(t)
	f.y = clampf(f.y, -0.35, 0.35)
	f = f.normalized()
	var flat := Vector3(f.x, 0.0, f.z).normalized() if Vector2(f.x, f.z).length() > 0.05 else Vector3.FORWARD
	var side := flat.cross(Vector3.UP).normalized()
	var has_t := t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(c) <= Z_EXIT_RANGE + 2.0
	var tp := Proj.aim_of(t) if has_t else Vector3.ZERO
	# 最多一对（觉醒两对）：新开顶掉旧的
	_pairs_end_all()
	var life := AZ_LIFE if aw else Z_LIFE
	var in_c := c + f * Z_IN_AHEAD
	var out_c: Vector3
	var out_n: Vector3
	if has_t:
		var tf := tp - c
		tf.y = 0.0
		tf = tf.normalized() if tf.length_squared() > 0.01 else flat
		out_c = tp + tf * Z_BEHIND
		out_n = -tf
	else:
		out_c = c + f * Z_EXIT_RANGE
		out_n = f
	_open_pair(in_c, -f, _lift(out_c), out_n, life, aw)
	if aw:
		var in2 := c + side * 3.0
		var out2: Vector3
		var out2_n: Vector3
		if has_t:
			out2 = tp + side * AZ_SIDE
			out2_n = -side
		else:
			out2 = c + flat * Z_EXIT_RANGE * 0.6 + side * 6.0
			out2_n = flat
		_open_pair(in2, -side, _lift(out2), out2_n, life, aw)
	Sfx.play("swing_heavy", -10.0, 1.2)
	_st("z_cast", 1)


## 门不进地：门心至少离地 1.4 米
func _lift(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, floor_y(p) + 1.4), p.z)


func _open_pair(in_c: Vector3, in_n: Vector3, out_c: Vector3, out_n: Vector3, life: float, aw: bool) -> void:
	_pid = (_pid + 1) % 100
	var rin := XsRift.spawn(in_c, in_n, life, aw, "in", _pid, true, Z_OPEN, RIFT_SIZE)
	var rout := XsRift.spawn(out_c, out_n, life, aw, "out", _pid, true, Z_OPEN, RIFT_SIZE)
	if rin == null or rout == null:
		return
	_pairs.append({"pid": _pid, "in": weakref(rin), "out": weakref(rout), "cd": 0.0, "aw": aw})
	var roll := floorf(life) + 100.0 * float(_pid) + (10000.0 if aw else 0.0)
	HeroFx.send(player, FX_RIFT_IN, in_c, in_n, roll)
	HeroFx.send(player, FX_RIFT_OUT, out_c, out_n, roll)
	stat["last_in"] = in_c
	stat["last_out"] = out_c


## 门开好那一下：出口吸 2.2 米内的人（0.3、往门心拉 2 米）
func _z_hit() -> void:
	for pair: Dictionary in _pairs:
		var rout: Node3D = (pair["out"] as WeakRef).get_ref() as Node3D
		if rout == null:
			continue
		var oc := rout.global_position
		if XsFx.ok():
			QiFx.wave(oc, 3.5, XsFx.glow(bool(pair["aw"])), 0.25, true, 0.05)
		for e: Node3D in _foes_in(oc, Z_SUCK_R):
			var d := oc - Proj.aim_of(e)
			var dist := d.length()
			var pull := minf(Z_SUCK_PULL, maxf(dist - 0.6, 0.0))
			var dn := d / maxf(dist, 0.01)
			if _strike(e, Z_SUCK_U, {"pull": true, "kb": _pull_kb(e, pull), "stun": 0.35, "pstun": 0.3, "dir": dn}):
				_drag(e, dn * pull, 0.2)
				_st("z_suck", 1)


func _pairs_end_all() -> void:
	for pair: Dictionary in _pairs:
		for key: String in ["in", "out"]:
			var n: Node3D = (pair[key] as WeakRef).get_ref() as Node3D
			if n != null and is_instance_valid(n):
				n.call("end_now")
		HeroFx.send(player, FX_RIFT_END, player.center(), Vector3.UP, float(pair["pid"]))
	_pairs.clear()


## 3C 裂隙穿行：每帧看自己碰没碰到入口
func _pass_tick(dt: float) -> void:
	_pass_t = maxf(_pass_t - dt, 0.0)
	_cam_t = maxf(_cam_t - dt, 0.0)
	var live: Array = []
	for pair: Dictionary in _pairs:
		var rin: Node3D = (pair["in"] as WeakRef).get_ref() as Node3D
		var rout: Node3D = (pair["out"] as WeakRef).get_ref() as Node3D
		if rin == null or rout == null or bool(rin.get("ending")) or bool(rout.get("ending")):
			continue
		pair["cd"] = maxf(float(pair["cd"]) - dt, 0.0)
		live.append(pair)
	_pairs = live
	near_in = false
	if player.dead or player.is_downed():
		return
	var pc := player.center()
	for pair: Dictionary in _pairs:
		var rin: Node3D = (pair["in"] as WeakRef).get_ref() as Node3D
		if not bool(rin.call("is_open")):
			continue
		var d := pc.distance_to(rin.global_position)
		if d <= BLINK_R:
			near_in = true
		if float(pair["cd"]) <= 0.0 and d <= PASS_R:
			_do_pass(pair)
			return


func _do_pass(pair: Dictionary) -> void:
	var rin: Node3D = (pair["in"] as WeakRef).get_ref() as Node3D
	var rout: Node3D = (pair["out"] as WeakRef).get_ref() as Node3D
	if rin == null or rout == null:
		return
	var aw := bool(pair["aw"])
	if player.visual != null:
		Vfx.body_ghost(player.visual, XsFx.glow(aw), 0.5, 0.3)      # 入口留一道残影
	var old := player.global_position
	var sp := maxf(player.velocity.length(), PASS_MIN_SPEED)
	stat["pass_from"] = player.center()
	var on: Vector3 = rout.get("normal")
	var off := player.center() - player.global_position
	var new_c := rout.global_position + on * 1.6
	player.global_position = new_c - off
	player.velocity = on * sp
	_pass_vel = on * sp
	_pass_t = PASS_DRIVE
	_cam_t = PASS_CAM
	if player.cam != null and player.cam.has_method("warp_follow"):
		player.cam.warp_follow(old - player.global_position)
	var yaw := atan2(-on.x, -on.z)
	player.air.face_yaw = yaw
	player.air.has_face = true
	pair["cd"] = PASS_CD
	rin.call("pulse_pass", false)
	rout.call("pulse_pass", true)
	if Vfx.warp_k < 0.02:
		Vfx.warp_pos = new_c
		Vfx.warp_k = 0.02
	XsFx.sfx("elem_void_cast", -4.0, 0.94)
	var dv := rout.global_position - rin.global_position
	HeroFx.send(player, FX_PASS, rin.global_position, dv.normalized() if dv.length_squared() > 0.01 else on, minf(dv.length(), 400.0))
	if aw:
		player.dash_n = minf(player.dash_n + 1.0, Player.DASH_MAX)
		_st("pass_refund", 1)
	_st("pass_n", 1)
	stat["pass_speed"] = sp
	stat["pass_ms"] = Time.get_ticks_msec()
	stat["pass_jump"] = old.distance_to(player.global_position)
	stat["pass_out_d"] = player.center().distance_to(rout.global_position)


## 入口 3 米内按闪现 = 直接穿（扣一次闪现）
func blink_press() -> bool:
	if player.dash_n < 1.0:
		return false
	var pc := player.center()
	for pair: Dictionary in _pairs:
		var rin: Node3D = (pair["in"] as WeakRef).get_ref() as Node3D
		if rin == null or not bool(rin.call("is_open")) or float(pair["cd"]) > 0.0:
			continue
		if pc.distance_to(rin.global_position) <= BLINK_R:
			player.dash_n -= 1.0
			player.set("_blink_cd", 0.35)
			_do_pass(pair)
			_st("blink_pass", 1)
			return true
	return false


## 穿门后 0.35 秒保持冲势（招式没在驱动时；地面状态不接管）
func drive_move(_dt: float, want: Vector3) -> Variant:
	if _pass_t <= 0.0 or player.st != Player.St.AIR:
		return null
	var k := _pass_t / PASS_DRIVE
	return _pass_vel.lerp(want, 1.0 - k * k)


func cam_req() -> Dictionary:
	if _cam_t <= 0.0:
		return {}
	var k := _cam_t / PASS_CAM
	return {"fov": 10.0 * k, "lag": 0.1 * k}


func btn_text(id: String) -> String:
	return "入" if id == "dash" and near_in else ""


# ---------- Q 摄石 / 万石归墟 ----------

func _q(aw: bool) -> void:
	var c := player.center()
	var n := AQ_N if aw else Q_N
	var rr := AQ_R if aw else Q_R
	var g := Vector3(c.x, floor_y(c), c.z)
	var a0 := randf() * TAU
	var la := _look_aw()
	for k in n:
		var a := a0 + TAU * float(k) / float(n) + randf_range(-0.2, 0.2)
		var dist := randf_range(3.0, 5.0) if aw else randf_range(2.4, 3.6)
		var p := g + Vector3(cos(a), 0.0, sin(a)) * dist
		p.y = floor_y(p)
		blast(p, 1.2, 0.5)
		XsFx.crater_fx(p, la)
		XsFx.rip_fly(p, player, RIP_FLY + 0.04 * float(k), la)
		HeroFx.send(player, FX_RIP, p, Vector3.UP, 1.0)
	_st("q_craters", n)
	var nn := n
	_after(RIP_FLY, func() -> void: _set_stones(mini(stones + nn, STONE_MAX)))
	for e: Node3D in _foes_in(c, rr):
		var d := c - Proj.aim_of(e)
		var dist2 := d.length()
		var pull := minf(AQ_PULL if aw else Q_PULL, maxf(dist2 - 2.0, 0.0))
		var dn := d / maxf(dist2, 0.01)
		if _strike(e, AQ_U if aw else Q_U, {"pull": true, "kb": _pull_kb(e, pull), "stun": 0.3, "pstun": 0.3, "dir": (dn + Vector3.UP * 0.08).normalized()}):
			_drag(e, dn * pull, 0.25)
			_st("q_pull", 1)
		else:
			_st("q_blocked", 1)
	_cam(0.25, 3.0, 0.15)
	Sfx.play("elem_earth_rise", -6.0, 0.94)
	_st("q_cast", 1)


# ---------- R 虚空坍缩 ----------

func _r() -> void:
	var n := stones
	var c := player.center()
	var t := _nearest_foe(c, R_RANGE)
	if player.air.target != null and Proj.alive(player.air.target) and Proj.aim_of(player.air.target).distance_to(c) <= R_RANGE + 1.0:
		t = player.air.target
	var at: Vector3
	if t != null:
		at = Proj.aim_of(t)
	else:
		at = c + aim_dir(null) * R_AHEAD
	var b := _body()
	var aw := _look_aw()
	for k in n:
		var from: Vector3 = b.call("stone_pos", k) if b != null else c
		XsFx.fly_to(from, at, R_FLY, aw, 0.45)
	_set_stones(0)
	var nn := n
	_after(R_FLY, func() -> void:
		XsFx.singularity(at, nn, R_COLLAPSE_AT, aw)
		HeroFx.send(player, FX_SINGULARITY, at, Vector3.UP, float(nn) + (1000.0 if aw else 0.0)))
	for k in R_PULSES.size():
		_after(R_FLY + float(R_PULSES[k]), func() -> void: _r_pulse(at))
	_after(R_FLY + R_COLLAPSE_AT, func() -> void: _r_collapse(at, nn, aw))
	stat["r_stones"] = n
	_st("r_cast", 1)


func _r_pulse(at: Vector3) -> void:
	for e: Node3D in _foes_in(at, R_SING_R):
		var d := at - Proj.aim_of(e)
		var dist := d.length()
		var pull := minf(R_PULL, maxf(dist - 0.8, 0.0))
		var dn := d / maxf(dist, 0.01)
		if _strike(e, R_PULSE_U, {"pull": true, "kb": _pull_kb(e, pull), "stun": 0.25, "pstun": 0.2, "dir": dn}):
			_drag(e, dn * pull, 0.15)
			_st("r_pulse", 1)


func _r_collapse(at: Vector3, n: int, aw: bool) -> void:
	var u := R_U + R_PER * float(n)
	for e: Node3D in _foes_in(at, R_SING_R):
		var d := Proj.aim_of(e) - at
		d.y = 0.0
		if _strike(e, u, {"kb": 12.0, "stun": 0.6, "pstun": 0.45, "heavy": true,
				"dir": ((d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD) + Vector3.UP * 0.3).normalized()}):
			_st("r_hits", 1)
	XsFx.collapse(at, R_SING_R, aw)
	HeroFx.send(player, FX_COLLAPSE, at, Vector3.UP, R_SING_R)
	var gy := floor_y(at)
	if at.y - gy < 2.5:
		blast(Vector3(at.x, gy, at.z), 2.4, 0.9)
	Combat.hitstop(0.06)
	_cam(0.3, 5.0, 0.2)
	stat["r_u"] = u


# ---------- 终结 归墟 ----------

func _fin_cast() -> void:
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var at: Vector3
	if t != null:
		at = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		at = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	var g := Vector3(at.x, floor_y(at), at.z)
	var rc := Vector3(at.x, maxf(g.y, at.y) + F_RIFT_H, at.z)
	HeroFx.send(player, FX_FIN_RIFT, rc, Vector3.DOWN, F_RIFT_S)      # 远端按他自己的镜头摆（big_rift_fit / normal）
	rc = XsFx.big_rift_fit(rc, F_RIFT_S)
	var rn := XsFx.big_rift_normal(rc)
	Sfx.fin("xukong_sheshi", F_FALL_AT + F_DROP)
	var rift := XsFx.big_rift(rc, F_RIFT_S, 0.4, true, rn)
	XsFx.warn(g + Vector3.UP * 0.1, F_R, F_FALL_AT + F_DROP, true, "white")
	# 周围地里扯出 12 块大石：一圈坑（错开 0.6 秒炸），石头飞进大裂隙
	var pts: Array = []
	for k in F_CRATERS:
		var a := TAU * float(k) / float(F_CRATERS) + randf_range(-0.2, 0.2)
		var p := g + Vector3(cos(a), 0.0, sin(a)) * randf_range(8.0, 16.0)
		p.y = floor_y(p)
		pts.append(p)
		var pp := p
		_after(0.05 * float(k), func() -> void:
			blast(pp, 1.6, 0.8)
			XsFx.crater_fx(pp, true))
	XsFx.stones_rise(pts, rc, 0.9, true)
	_fin = {"t": 0.0, "wr": weakref(t) if t != null else null, "at": at, "rc": rc, "locked": false, "stage": 0,
			"rift": weakref(rift) if rift != null else null, "gen": _gen}
	_cam(0.2, 0.0, 0.0)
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
	var g := Vector3(at.x, floor_y(at), at.z)
	var stage := int(_fin["stage"])
	if stage == 0 and t >= F_FALL_AT:
		_fin["stage"] = 1
		XsFx.stone_rain(_fin["rc"], g, F_R, 16, F_DROP, true)
		HeroFx.send(player, FX_FIN_FALL, g, Vector3.UP, F_R)
	elif stage == 1 and t >= F_FALL_AT + F_DROP:
		_fin["stage"] = 2
		_fin_land(at, g)
	elif stage == 2 and t >= F_FALL_AT + F_DROP + 0.25:
		var rw: Variant = _fin.get("rift")
		var rn: Node3D = (rw as WeakRef).get_ref() as Node3D if rw is WeakRef else null
		XsFx.big_rift_close(rn, _fin["rc"], F_RIFT_S, true)
		_fin = {}
		finish_all()


func _fin_land(at: Vector3, g: Vector3) -> void:
	var n := 0
	var top: float = (_fin["rc"] as Vector3).y
	for e: Node3D in _foes():
		var p := Proj.aim_of(e)
		var h := Vector2(p.x - at.x, p.z - at.z).length()
		if h > F_R + Proj.body_r(e) or p.y < g.y - 1.0 or p.y > top:
			continue
		var d := p - at
		d.y = 0.0
		if _strike(e, F_U, {"kb": 16.0, "stun": 1.0, "pstun": 0.7, "heavy": true, "brk": true, "launch": "up",
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.3 + Vector3.UP).normalized()}):
			n += 1
	blast(g, 3.8, 1.5)
	XsFx.fin_land(g, F_R * 0.6, true)
	XsFx.manga(g + Vector3.UP * 1.0, 0.18)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	_st("fin_land", 1)
	stat["fin_hits"] = n


# ---------- 弹药 ----------

func _set_stones(n: int) -> void:
	n = clampi(n, 0, STONE_MAX)
	var b := _body()
	if b != null:
		b.call("set_stones", n)
	if n == stones:
		return
	stones = n
	HeroFx.send(player, FX_STONES, player.center(), Vector3.UP, float(n))
	stat["stones"] = n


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
	return _hit_one(e, info) >= 0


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
	_stones_tick()
	_pass_tick(dt)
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
	_flying.clear()
	_drags.clear()
	_pairs.clear()
	_fin = {}
	_pass_t = 0.0
	_cam_t = 0.0
	near_in = false
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	stones = -1
	_set_stones(EAT_STONES)


func on_fruit_end() -> void:
	_pairs_end_all()
	for fl: Dictionary in _flying:
		var s: Node3D = (fl["wr"] as WeakRef).get_ref() as Node3D
		if s != null and is_instance_valid(s):
			s.call("pop", false)
	_flying.clear()
	_evs.clear()
	_drags.clear()
	_fin = {}
	_pass_t = 0.0
	_cam_t = 0.0
	near_in = false
	stones = 0
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if XsFx.ok():
		QiFx.wave(c, 2.6, XsFx.glow(false), 0.3, true, 0.05)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return XsBody.of(player.hero) if player != null and player.hero != null else null


func _void_p() -> Vector3:
	var b := _body()
	if b != null:
		return b.call("void_pos")
	return player.center() + aim_dir(player.air.target) * 0.7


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
			_eat_fx(pos, Vector3(pos.x, _ground_at(pos), pos.z), aw, _node_near(pos, 2.5))
		FX_END:
			_end_fx(pos + Vector3.UP)
		FX_STONE:
			XsStone.spawn(pos, dir.normalized() * STONE_SPEED, aw, false, STONE_RANGE / STONE_SPEED)
		FX_RIFT_IN, FX_RIFT_OUT:
			var aw2 := roll >= 10000.0
			var v := fmod(roll, 10000.0)
			var id := int(v / 100.0)
			var life := fmod(v, 100.0)
			XsRift.spawn(pos, dir, life, aw2, "in" if kind == FX_RIFT_IN else "out", id, false, Z_OPEN, RIFT_SIZE)
		FX_RIFT_END:
			if HeroFx.ok():
				for r: String in ["in", "out"]:
					var n := XsRift.find(Vfx.root.get_tree(), int(roll), r, false)
					if n != null:
						n.call("end_now")
		FX_PASS:
			var to := pos + dir.normalized() * roll
			if HeroFx.ok():
				for n: Node in XsRift.all(Vfx.root.get_tree(), false):
					if bool(n.get("local")):
						continue
					var p := (n as Node3D).global_position
					if p.distance_to(pos) < 2.0:
						n.call("pulse_pass", false)
					elif p.distance_to(to) < 2.0:
						n.call("pulse_pass", true)
				var who := _node_near(pos, 3.5)
				if who != null:
					var vis: Variant = who.get("visual")
					Vfx.body_ghost(vis as Node3D if vis is Node3D else who, XsFx.glow(false), 0.5, 0.3)
		FX_EMERGE:
			if HeroFx.ok():
				for n: Node in XsRift.all(Vfx.root.get_tree(), false):
					if not bool(n.get("local")) and str(n.get("role")) == "out" and (n as Node3D).global_position.distance_to(pos) < 2.5:
						n.call("flash")
				var dd := dir
				var aw3 := aw
				XsFx._later(PORT_HIDE, func() -> void: XsStone.spawn(pos, dd.normalized() * STONE_SPEED, aw3, false, PORT_RANGE / STONE_SPEED))
		FX_HIT:
			XsFx.hit_ring(pos, dir, aw)
			if HeroFx.ok():
				for s: Node in Vfx.root.get_tree().get_nodes_in_group(XsStone.GROUP):
					if is_instance_valid(s) and not bool(s.get("local")) and (s as Node3D).global_position.distance_to(pos) < 2.5:
						s.call("pop", false)
						break
		FX_RIP:
			XsFx.crater_fx(pos, false)
			XsFx.rip_fly(pos, _node_near(pos, 12.0), RIP_FLY, false)
		FX_QWARN:
			XsFx.rip_warn(pos, pos + dir, fmod(roll, 1000.0), 0.3, aw)
		FX_STONES:
			var who2 := _node_near(pos, 2.5)
			if who2 != null:
				var hero: Variant = who2.get("hero")
				if hero is Node3D:
					Look.set_stones(hero as Node3D, int(round(roll)))
		FX_SINGULARITY:
			XsFx.singularity(pos, int(fmod(roll, 1000.0)), R_COLLAPSE_AT, aw)
		FX_COLLAPSE:
			XsFx.collapse(pos, roll, false)
		FX_AWK:
			XsFx.awk_burst(pos, roll, true)
		FX_FIN_RIFT:
			# 按本机镜头摆：被砸的人自己的屏幕上裂隙就在头顶 7 米，镜头会钻进白边里（整屏发白）→ 推到镜头前方、正脸朝镜头
			var rc2 := XsFx.big_rift_fit(pos, roll)
			var rift := XsFx.big_rift(rc2, roll, 0.4, true, XsFx.big_rift_normal(rc2))
			if rift != null and Vfx.root != null:
				Vfx.root.set_meta("xs21_fin_rift", weakref(rift))
			var g := Vector3(pos.x, _ground_at(pos - Vector3.UP * F_RIFT_H), pos.z)
			if g.y < -1e8:
				g = pos - Vector3.UP * F_RIFT_H
			var pts: Array = []
			for k in F_CRATERS:
				var a := TAU * float(k) / float(F_CRATERS)
				pts.append(g + Vector3(cos(a), 0.0, sin(a)) * randf_range(8.0, 16.0))
			XsFx.stones_rise(pts, rc2, 0.9, true)
			XsFx.warn(g + Vector3.UP * 0.1, F_R, F_FALL_AT + F_DROP, true, "white")
		FX_FIN_FALL:
			var rw: Variant = Vfx.root.get_meta("xs21_fin_rift") if Vfx.root != null and Vfx.root.has_meta("xs21_fin_rift") else null
			var rn: Node3D = (rw as WeakRef).get_ref() as Node3D if rw is WeakRef else null
			var rc := rn.global_position if rn != null else pos + Vector3.UP * F_RIFT_H
			XsFx.stone_rain(rc, pos, roll, 16, F_DROP, true)
			var rwr: WeakRef = weakref(rn) if rn != null else null
			XsFx._later(F_DROP, func() -> void:
				XsFx.fin_land(pos, roll * 0.6, true)
				var r2: Node3D = rwr.get_ref() as Node3D if rwr != null else null
				XsFx._later(0.25, func() -> void:
					var r3: Node3D = rwr.get_ref() as Node3D if rwr != null else null
					XsFx.big_rift_close(r3, rc, F_RIFT_S, true)))


static func _ground_at(p: Vector3) -> float:
	if not HeroFx.ok():
		return -1e9
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else -1e9


static func _node_near(pos: Vector3, within: float) -> Node3D:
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
		var d := p.distance_to(pos)
		if d < bd:
			bd = d
			best = nd
	return best


static func warm_nodes() -> Array:
	return XsFx.warm_nodes()
