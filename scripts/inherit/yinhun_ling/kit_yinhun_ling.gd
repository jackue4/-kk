extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「引魂铃」的技能脚本（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/yinhun_ling/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 YinhunLingKit），air_melee._layer_moves = def_yinhun_ling.DEF.moves。
## 招式表里的招都是 "show"（没有拳脚判定）：出手那一下（_layer_fx 的 phase "hit"）由这里算判定、放画面、发联机画面。
##
## 核心：魂印（_marks）。除 R 外每一招打中挂 1 枚（觉醒 Z 2 枚），最多 3 枚（= 离魂），6 秒没新印全散；目标头顶 1~3 只小铃（YlFx.mark_set，远端 FX_MARK 也画）。
##   E 震魂铃   锥形声浪：60° / 13 米 / 30 米每秒，波前到达时才判（按距离延时，到时还在锥里才中）0.7、击退 5、+1 印
##   Z 引魂索   勾魂索 16 米（≥2 印的目标自动瞄、22 米、+0.25）：按下那一刻锁方向（地上一道细索预告），0.24 秒甩出、50 米每秒（至少飞 0.18 秒），
##              飞到时还在线上才勾中（出手到判定 ≥ 0.42 秒：闪现真躲得开），0.8、拽到身前 3 米、+1 印；打空收索 0.5 秒（不能出招、移动 ×0.4）
##   Q 镇魂钟   14 米内最近的敌人头上罩钟（预警 0.45、半径 4.5）：落地 0.6 +1 印；停 2 秒、两响（0.8 / 1.6）每响 0.15 +1 印、往钟心拉
##   R 摄魂     16 米内带印的人：0.35 + 0.25 × 印、印清零；3 印（离魂）的再定身 1 秒、往这边拽 4 米；身边 5 米没印的 0.4
##   觉醒：三清铃（三道声浪 左前 / 正前 / 右前，各 0.4 +1 印）· 万魂索（三条索各勾一人，0.8 +2 印）· 九幽钟狱（5.5、三响 0.2、炸开 7 米 0.3）·
##         万魂归铃（终结：巨铃升空扯魂、往铃下拽，0.9 秒后砸下 6.5 米 2.1 + 0.15 × 印、破防；放完 finish_all）
## 12-02 深夜：E 的方向 / Z 的方向 / Q 的落点都在按下那一刻锁（_on_start），出手那一下不再按木偶现在的位置重新瞄（联机双开实测：木偶落后 0.1~0.2 秒，重新瞄 = 闪现躲不开）。
## 延时的判定都走 _after（认 _gen：传承结束 / 重吃后过期的不再判伤害；用战斗时钟，顿帧时一起停）。拉人：真人 / AI 斗法者走击退（指向我），
## 地上的木桩 / 野怪直接拖位置（_drag；联机木偶不拖）。号段 1150~1179（inherit_defs.fx_range，名录下标定死）。故意不写 class_name。

const Def := preload("res://scripts/inherit/yinhun_ling/def_yinhun_ling.gd")
const Look := preload("res://scripts/inherit/yinhun_ling/look_yinhun_ling.gd")
const YlFx := preload("res://scripts/inherit/yinhun_ling/yl_fx.gd")
const YlBody := preload("res://scripts/inherit/yinhun_ling/yl_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1150
const FX_EAT := FX0 + 0        # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1        # 传承结束：pos 人
const FX_WAVE := FX0 + 2       # 声浪：pos 起点 / dir 方向 / roll 射程 + 1000 × 觉醒
const FX_THREAD := FX0 + 3     # 勾魂索：pos 起点 / dir / roll 长度 + 1000 × 觉醒
const FX_HOOK := FX0 + 4       # 勾中：pos 勾中点 / dir 拽向 / roll 拽多远
const FX_BELL_WARN := FX0 + 5  # 钟的预警 + 钟现形：pos 钟心（地面）/ roll 半径 + 1000 × 觉醒
const FX_BELL_LAND := FX0 + 6  # 钟落地
const FX_TOLL := FX0 + 7       # 钟响：roll 半径 + 1000 × 觉醒 + 500 = 最后一响（碎钟）
const FX_REND := FX0 + 8       # 摄魂：pos 铃 / roll 半径 + 1000 × 觉醒
const FX_SOUL := FX0 + 9       # 扯魂：pos 被扯的人 / dir 指向我 / roll 距离 + 1000 × 觉醒 + 500 = 只是前摇的魂线
const FX_MARK := FX0 + 10      # 魂印：pos 被标记的人（瞄准点）/ roll 印数 + 1000 × 觉醒（0 = 散）
const FX_AWK := FX0 + 11       # 觉醒开场：pos 人 / roll 半径
const FX_FIN_UP := FX0 + 12    # 终结巨铃升起：pos 落点（地面）
const FX_FIN_SLAM := FX0 + 13  # 终结巨铃砸下：pos 落点 / roll 半径
const FX_MISS := FX0 + 14      # 索打空：pos 索尽头 / dir
const FX_AIM := FX0 + 15       # 索的预告线（按下那一刻锁的方向）：pos 起点 / dir / roll 长度 + 1000 × 觉醒

## 每招 [平时, 觉醒] 的招式 id
const MV := [["yl5_e", "yl5_ae"], ["yl5_z", "yl5_az"], ["yl5_q", "yl5_aq"], ["yl5_r", "yl5_ar"]]

# ---- 魂印 ----
const MARK_MAX := 3
const MARK_LIFE := 6.0
# ---- E 震魂铃 / 三清铃 ----
const E_U := 0.7
const E_REACH := 13.0
const E_HALF := 0.5236          # 30°（锥口 60°）
const E_SPEED := 30.0
const E_KB := 5.0
const AE_U := 0.4
const AE_REACH := 15.0
const AE_HALF := 0.6109         # 35°
const AE_GAP := 0.2
const AE_YAW := [0.44, 0.0, -0.44]      # 左前 / 正前 / 右前（绕 UP，+ 往左）
# ---- Z 引魂索 / 万魂索 ----
const Z_U := 0.8
const Z_BONUS := 0.25
const Z_RANGE := 16.0
const Z_RANGE_MARK := 22.0
const Z_SPEED := 50.0          # 12-02 晚 80 → 50：判定往后挪，联机里闪现真躲得开（见 DESIGN 第十二节）
const Z_FLY_MIN := 0.18        # 索至少飞 0.18 秒：近身也是出手到判定 ≥ 0.42 秒
const Z_HIT := 0.24            # 甩出的时刻 = def 里 yl5_z / yl5_az 的 hit（预告线就亮这么久）
const Z_W := 1.0
const Z_TO := 3.0               # 拽到身前多远
const Z_MISS_LOCK := 0.5
const Z_MISS_MOVE := 0.4
const AZ_U := 0.8
const AZ_RANGE := 18.0
const AZ_FAN := 0.314           # 18°
const AZ_SNAP := 0.21           # 万魂索每条索按下时往 ±12° 内的人身上偏（锁在按下那一刻，闪现照样躲）
const AZ_MARKS := 2
# ---- Q 镇魂钟 / 九幽钟狱 ----
const Q_R := 4.5
const Q_RANGE := 14.0
const Q_AHEAD := 7.0
const Q_WARN := 0.45
const Q_LAND_U := 0.6
const Q_TOLL_U := 0.15
const Q_TOLLS := [0.8, 1.6]
const Q_STAY := 2.0
const Q_PULL := 4.0
const AQ_R := 5.5
const AQ_LAND_U := 0.7
const AQ_TOLL_U := 0.2
const AQ_TOLLS := [0.7, 1.4, 2.1]
const AQ_STAY := 2.5
const AQ_PULL := 5.0
const AQ_BURST_U := 0.3
const AQ_BURST_R := 7.0
# ---- R 摄魂 ----
const R_RANGE := 16.0
const R_BASE := 0.35
const R_PER := 0.25
const R_NEAR := 5.0
const R_NEAR_U := 0.4
const R_STUN := 1.0
const R_PSTUN := 0.6
const R_PULL := 4.0
# ---- 终结 万魂归铃 ----
const F_RANGE := 22.0
const F_U := 2.1
const F_PER := 0.15
const F_R := 6.5
const F_RISE := 0.9
const F_DROP := 0.18
const F_PULL := 6.0
const F_AHEAD := 8.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _marks := {}          # instance_id -> {"n": 印数, "t": 剩几秒, "wr": WeakRef}
var _evs: Array = []      # [剩几秒, _gen, Callable]
var _drags: Array = []    # [WeakRef, 起点, 终点, 已过, 时长]
var _miss_t := 0.0
var _z_aim := {}          # 按下 Z 那一刻锁的瞄准：{"dirs", "reach", "ms", "aw"}（甩出时照这个飞，不再重新瞄）
var _aims := {}           # 按下 E / Q 那一刻锁的瞄准："e" → {"dir", "ms", "aw"}；"q" → {"pos", "ms", "aw"}（出手那一下照这个，不再重新瞄）
var _pull_to := {}        # 引魂索勾中的人往哪拽：instance_id → [落点, 时刻 ms]（Q 紧接着按：钟罩在拽到的地方，不罩在半路）


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or _miss_t > 0.0:
		return false      # 打空收索的 0.5 秒：按键进缓冲（过了还按着就出）
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	match i:
		1:
			# 引魂索：身上 ≥2 枚印的人优先（自动瞄、射程 22）
			var mt: Node3D = null if aw else _marked_target(2, Z_RANGE_MARK)
			return air.kit_move(id, mt if mt != null else air.pick_target(), false, mt == null)
		2:
			var t := _nearest_foe(player.center(), Q_RANGE)
			return air.kit_move(id, t if t != null else air.pick_target(), false, t == null)
	return air.kit_move(id, air.pick_target(), false, true)


func attack_locked() -> bool:
	return _miss_t > 0.0


func move_k() -> float:
	return Z_MISS_MOVE if _miss_t > 0.0 else 1.0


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
			if id == "yl5_ae":
				_e_aw()
			else:
				_e()
		"z":
			_z(id == "yl5_az")
		"q":
			_q(id == "yl5_aq")
		"r":
			if id == "yl5_ar":
				_fin()
			else:
				_r()


## 起手：魂火飞进铃里（摇铃 / 甩索 / 按钟）；摄魂的前摇 = 每个带印的人亮一条魂线连到铃（预警）
func _on_start(tag: String, id: String, aw: bool) -> void:
	var b := _body()
	if b != null:
		b.call("gather", 0.3 if tag != "r" else 0.45)
	if tag == "e" or tag == "z":
		QiFx.wave(player.center(), 2.5, YlFx.glow(aw), 0.24, true, 0.04)
	# 12-02 晚：E / Z / Q 都在按下那一刻锁瞄准（联机里木偶落后 0.1~0.2 秒，出手那一下再瞄会把先闪开的人又瞄上；DESIGN 第十二节）
	if tag == "z":
		_z_lock(aw)
	elif tag == "e":
		_aims["e"] = {"dir": aim_dir(player.air.target), "ms": Time.get_ticks_msec(), "aw": aw}
	elif tag == "q":
		_aims["q"] = {"pos": _q_pick(), "ms": Time.get_ticks_msec(), "aw": aw}
	if tag == "r" and id == "yl5_r":
		var bp := _bell_p()
		var c := player.center()
		for e: Node3D in _foes():
			var n := _mark_n(e)
			var ec := Proj.aim_of(e)
			if n > 0 and ec.distance_to(c) <= R_RANGE + Proj.body_r(e):
				YlFx.soul_line(ec, bp, 0.32, aw)
				var dv := bp - ec
				HeroFx.send(player, FX_SOUL, ec, dv.normalized(), minf(dv.length(), 400.0) + 500.0 + (1000.0 if aw else 0.0))
		YlFx.sfx("ring", -6.0, 0.8)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	_eat_fx(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, aw: bool) -> void:
	if not YlFx.ok():
		return
	YlFx.ring(c - Vector3.UP * 0.5, Vector3.UP, 0.8, 4.5, 0.42, aw, 0.6)
	YlFx.ring(c + Vector3.UP * 0.3, Vector3.UP, 0.6, 3.2, 0.34, aw, 0.4, 0.08)
	QiFx.wave(c, 4.0, YlFx.glow(aw), 0.35, false, 0.04)
	YlFx.sfx("ring", -2.0, 1.0)


## 登场演出里的特效（def.cine_fx 指名；cine 没演时是 null）
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("ring", 1.2)
		b.call("gather", 0.5)
	var c := player.center()
	YlFx.ring(c - Vector3.UP * 0.6, Vector3.UP, 1.0, 6.0, 0.6, _look_aw(), 0.7, 0.2)
	YlFx.sfx("toll", -6.0, 1.2)


func _awk_hit() -> void:
	var c := player.center()
	YlFx.awk_burst(c - Vector3.UP * 0.4, AWK_R, true)
	HeroFx.send(player, FX_AWK, c - Vector3.UP * 0.4, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		if _strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD}):
			_mark_add(e, 1)
	_cam(0.2, 5.0, 0.0)


# ---------- E 震魂铃 / 三清铃 ----------

## 按下时锁的瞄准（拿走即清；过期 / 平时觉醒对不上 = 空 → 出手那一下现瞄，兜底）
func _aim_take(tag: String, aw: bool) -> Dictionary:
	var lk: Dictionary = _aims.get(tag, {})
	_aims.erase(tag)
	if lk.is_empty() or bool(lk.get("aw", false)) != aw or Time.get_ticks_msec() - int(lk.get("ms", 0)) > 1500:
		return {}
	return lk


func _e() -> void:
	var c := player.center()
	var lk := _aim_take("e", false)
	var fwd: Vector3 = lk["dir"] if not lk.is_empty() else aim_dir(player.air.target)
	_wave(c, fwd, E_REACH, E_HALF, E_U, false, E_KB, 1)
	_ring_body(1.0)
	YlFx.sfx("ring", -3.0, 1.0)
	Sfx.play("inh_yinhun_ling_sig", -2.0)
	_cam(0.08, 3.0, 0.0)
	_st("e_cast", 1)


func _e_aw() -> void:
	var lk := _aim_take("e", true)
	var fwd: Vector3 = lk["dir"] if not lk.is_empty() else aim_dir(player.air.target)
	for k in 3:
		var yaw := float(AE_YAW[k])
		var kk := k
		_after(AE_GAP * float(k), func() -> void:
			var d := fwd.rotated(Vector3.UP, yaw)
			_wave(player.center(), d, AE_REACH, AE_HALF, AE_U, true, 8.0 if kk == 2 else 4.0, 1)
			_ring_body(1.0)
			YlFx.sfx("ring", -3.0, 1.0 + 0.1 * float(kk))
			_cam(0.1, 3.0, 0.0))
	_st("ae_cast", 1)


## 一道声浪：画面立刻放；每个在锥里的人按「波前到他那儿」的时刻延时判 —— 到时还在锥里才中（侧移 / 闪现出锥 = 躲开）
func _wave(c: Vector3, fwd: Vector3, reach: float, half: float, u: float, aw: bool, kb: float, marks: int) -> void:
	YlFx.sound_wave(c + fwd * 0.6, fwd, reach, half, aw, E_SPEED, aw)
	HeroFx.send(player, FX_WAVE, c, fwd, reach + (1000.0 if aw else 0.0))
	for e: Node3D in _foes():
		if not _in_cone(e, c, fwd, reach, half):
			continue
		var dist := Proj.aim_of(e).distance_to(c)
		var wr: WeakRef = weakref(e)
		_after(maxf(dist - 1.0, 0.0) / E_SPEED, func() -> void:
			var n: Node3D = wr.get_ref() as Node3D
			if n == null or not Proj.alive(n):
				return
			if not _in_cone(n, c, fwd, reach + 0.8, half + 0.08):
				_st("e_dodged", 1)
				return
			var ec := Proj.aim_of(n)
			var d := ec - c
			var dn := d.normalized() if d.length_squared() > 0.01 else fwd
			if _strike(n, u, {"kb": kb, "stun": 0.4, "pstun": 0.3, "dir": dn}):
				_mark_add(n, marks)
				YlFx.hit_ring(ec, dn, aw)
				_st("e_hits", 1)
				stat["e_hit_ms"] = Time.get_ticks_msec())


# ---------- Z 引魂索 / 万魂索 ----------

## 索飞多久（本机和远端同一个算法）：50 米每秒、至少 0.18 秒
static func z_fly(length: float) -> float:
	return maxf(length / Z_SPEED, Z_FLY_MIN)


## 按下那一刻锁方向（_on_start 调）：瞄当时的目标 / ≥2 印的人；觉醒三条按扇形。地上亮一道细索预告（远端 FX_AIM 同画）
func _z_lock(aw: bool) -> void:
	var c := player.center()
	var t: Node3D = player.air.target
	var mt: Node3D = null if aw else _marked_target(2, Z_RANGE_MARK)
	var reach := AZ_RANGE if aw else Z_RANGE
	var dirs: Array = []
	if aw:
		var base := aim_dir(t)
		dirs = [base.rotated(Vector3.UP, AZ_FAN), base, base.rotated(Vector3.UP, -AZ_FAN)]
		# 每条索往自己 ±12° 里最近的人身上偏（一人只被一条索瞄）：设计是「三条索各勾一人」，光靠扇形 18° 擦边勾不稳
		var used: Array = []
		for k in dirs.size():
			var dv: Vector3 = dirs[k]
			var best: Node3D = null
			var bd := INF
			for e: Node3D in _foes():
				if used.has(e):
					continue
				var v := Proj.aim_of(e) - c
				var L := v.length()
				if L < 0.5 or L > reach + Proj.body_r(e):
					continue
				if (v / L).angle_to(dv) > AZ_SNAP:
					continue
				if L < bd:
					bd = L
					best = e
			if best != null:
				used.append(best)
				dirs[k] = (Proj.aim_of(best) - c).normalized()
	elif mt != null:
		var dm := Proj.aim_of(mt) - c
		dirs = [dm.normalized() if dm.length_squared() > 0.01 else aim_dir(t)]
		reach = Z_RANGE_MARK
	else:
		dirs = [aim_dir(t)]
	_z_aim = {"dirs": dirs, "reach": reach, "ms": Time.get_ticks_msec(), "aw": aw}
	stat["z_lock_dir"] = dirs[dirs.size() >> 1]
	for dv: Vector3 in dirs:
		var hit := _first_on_line(c, dv, reach, Z_W, [])
		var length := reach if hit == null else minf(Proj.aim_of(hit).distance_to(c) + 2.5, reach)
		YlFx.aim_line(c, dv, length, Z_HIT, aw)
		HeroFx.send(player, FX_AIM, c, dv, length + (1000.0 if aw else 0.0))


func _z(aw: bool) -> void:
	var from := _bell_p()
	var c := player.center()
	# 照按下那一刻锁的方向甩（不在这一下重新瞄木偶：联机里木偶落后 0.1~0.2 秒，重新瞄会把先闪开的人又瞄上）
	var lk := _z_aim
	_z_aim = {}
	if lk.is_empty() or bool(lk.get("aw", false)) != aw or Time.get_ticks_msec() - int(lk.get("ms", 0)) > 1500:
		_z_lock(aw)      # 兜底（没走 start 的那种）：现在锁
		lk = _z_aim
		_z_aim = {}
	var dirs: Array = lk["dirs"]
	var reach := float(lk["reach"])
	var lock_ms := int(lk["ms"])
	var taken: Array = []
	for dv: Vector3 in dirs:
		var hit := _first_on_line(c, dv, reach, Z_W, taken)
		if hit != null:
			taken.append(hit)
		var length := reach if hit == null else maxf(Proj.aim_of(hit).distance_to(from), 1.0)
		var travel := z_fly(length)
		var ch := YlFx.chain(from, dv, length, travel, aw)
		HeroFx.send(player, FX_THREAD, from, dv, length + (1000.0 if aw else 0.0))
		var chw: WeakRef = weakref(ch) if ch != null else null
		if hit != null:
			var wr: WeakRef = weakref(hit)
			_after(travel, func() -> void: _z_hook(wr, chw, from, dv, length, aw, lock_ms))
		else:
			_after(travel + 0.06, func() -> void: _z_miss(chw, from + dv * length, dv, aw, lock_ms))
	_ring_body(1.2)
	Sfx.play("elem_ghost_cast", -8.0, 0.93)
	YlFx.sfx("ring", -8.0, 0.75)
	_st("z_cast", 1)


func _z_hook(wr: WeakRef, chw: WeakRef, from: Vector3, dv: Vector3, length: float, aw: bool, lock_ms: int) -> void:
	var e: Node3D = wr.get_ref() as Node3D
	var ch: Node3D = chw.get_ref() as Node3D if chw != null else null
	stat["z_judge"] = float(Time.get_ticks_msec() - lock_ms) / 1000.0
	if e == null or not Proj.alive(e) or not _near_line(e, from, dv, length + 1.5, Z_W + 0.6):
		_z_miss(chw, from + dv * length, dv, aw, lock_ms)
		return
	var had := _mark_n(e)
	var bonus := Z_BONUS if not aw and had >= 2 else 0.0
	var ec := Proj.aim_of(e)
	var to_me := player.center() - ec
	var dist := to_me.length()
	var pd := to_me / maxf(dist, 0.01)
	var pull := maxf(dist - Z_TO, 0.0)
	var ok := _strike(e, (AZ_U if aw else Z_U) + bonus, {"kb": _pull_kb(e, pull), "stun": 0.6, "pstun": 0.45,
			"dir": (pd + Vector3.UP * 0.12).normalized()})
	if ch != null:
		YlFx.chain_retract(ch, 0.22)
	if not ok:
		_st("z_blocked", 1)
		return
	_drag(e, pd * pull, 0.22)
	# 拽到哪（真人 / AI 走击退，最多拽 ≈ 11 米）—— 紧接着按 Q 的钟罩在这里
	var eff := minf(pull, 26.0 * 26.0 / 60.0) if (e.has_method("pvp_peer") or e.has_method("time_to_hit")) else pull
	_pull_to[e.get_instance_id()] = [ec + pd * eff, Time.get_ticks_msec()]
	_mark_add(e, AZ_MARKS if aw else 1)
	YlFx.hit_ring(ec, -pd, aw, true)
	YlFx.soul_rip(e, player.center(), aw)
	HeroFx.send(player, FX_HOOK, ec, pd, pull)
	var gy := floor_y(ec)
	if ec.y - gy < 2.5 and pull > 1.5:
		var a := Vector3(ec.x, gy, ec.z)
		var b := a + Vector3(pd.x, 0.0, pd.z).normalized() * pull
		trench(a, b, 0.9, 0.35)
	Combat.hitstop(0.05)
	_cam(0.15, 0.0, 0.0)
	Sfx.play("elem_ghost_cast", -6.0, 0.94)
	_st("z_hook", 1)
	stat["z_bonus"] = bonus
	stat["z_pull"] = pull


func _z_miss(chw: WeakRef, tip: Vector3, dv: Vector3, aw: bool, lock_ms: int) -> void:
	var ch: Node3D = chw.get_ref() as Node3D if chw != null else null
	stat["z_judge"] = float(Time.get_ticks_msec() - lock_ms) / 1000.0
	if ch != null:
		YlFx.chain_retract(ch, 0.3)
	YlFx.ring(tip, dv, 0.3, 1.0, 0.2, aw, 0.8)
	HeroFx.send(player, FX_MISS, tip, dv, 0.0)
	if not aw:
		_miss_t = Z_MISS_LOCK      # 打空：收索 0.5 秒（不能出招、移动 ×0.4）
	_st("z_miss", 1)


# ---------- Q 镇魂钟 / 九幽钟狱 ----------

## 钟罩哪：刚被引魂索勾中、正往这边拽的人 → 拽到的落点；否则 14 米内最近的人；都没有 → 正前 7 米
func _q_pick() -> Vector3:
	var c := player.center()
	var now := Time.get_ticks_msec()
	var best := Vector3.INF
	var bd := Q_RANGE
	for k: Variant in _pull_to.keys():
		var pt: Array = _pull_to[k]
		if now - int(pt[1]) > 1200:
			_pull_to.erase(k)
			continue
		var d := (pt[0] as Vector3).distance_to(c)
		if d <= bd:
			bd = d
			best = pt[0]
	if best != Vector3.INF:
		return best
	var t := _nearest_foe(c, Q_RANGE)
	if t != null:
		return Proj.aim_of(t)
	var f := player.air._fwd() as Vector3
	f.y = 0.0
	return c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * Q_AHEAD


func _q(aw: bool) -> void:
	var r := AQ_R if aw else Q_R
	var lk := _aim_take("q", aw)
	var center: Vector3 = lk["pos"] if not lk.is_empty() else _q_pick()
	var base := Vector3(center.x, maxf(floor_y(center), center.y - 1.3), center.z)
	var stay := AQ_STAY if aw else Q_STAY
	YlFx.warn_ring(base, r, Q_WARN, aw)
	YlFx.cage_drop(base, r, aw, Q_WARN - 0.18, 0.18, stay)
	HeroFx.send(player, FX_BELL_WARN, base, Vector3.UP, r + (1000.0 if aw else 0.0))
	_after(Q_WARN, func() -> void: _q_land(base, r, aw))
	var tolls: Array = AQ_TOLLS if aw else Q_TOLLS
	for k in tolls.size():
		var last := k == tolls.size() - 1
		_after(Q_WARN + float(tolls[k]), func() -> void: _q_toll(base, r, aw, last))
	_ring_body(0.8)
	Sfx.play("elem_ghost_cast", -10.0, 0.88)
	stat["q_base"] = base
	_st("q_cast", 1)


## 钟里：水平距离 ≤ 半径（加体型），高度在钟口往上 1.4 个半径以内
func _in_cage(e: Node3D, base: Vector3, r: float) -> bool:
	var p := Proj.aim_of(e)
	var h := Vector2(p.x - base.x, p.z - base.z).length()
	return h <= r + Proj.body_r(e) and p.y >= base.y - 1.0 and p.y <= base.y + r * 1.4


func _q_land(base: Vector3, r: float, aw: bool) -> void:
	YlFx.cage_land_fx(base, r, aw)
	HeroFx.send(player, FX_BELL_LAND, base, Vector3.UP, r + (1000.0 if aw else 0.0))
	if base.y - floor_y(base) < 0.6:
		blast(base, 2.2, 0.5)
	Combat.hitstop(0.06)
	_cam(0.3, 0.0, 0.2)
	var n := 0
	for e: Node3D in _foes():
		if not _in_cage(e, base, r):
			continue
		var d := Proj.aim_of(e) - base
		d.y = 0.0
		if _strike(e, AQ_LAND_U if aw else Q_LAND_U, {"kb": 2.0, "stun": 0.5, "pstun": 0.4,
				"dir": (-d.normalized() if d.length_squared() > 0.04 else Vector3.DOWN)}):
			_mark_add(e, 1)
			n += 1
	_st("q_land", 1)
	stat["q_land_n"] = n


func _q_toll(base: Vector3, r: float, aw: bool, last: bool) -> void:
	YlFx.cage_toll(base, r, aw, last and not aw)
	HeroFx.send(player, FX_TOLL, base, Vector3.UP, r + (1000.0 if aw else 0.0) + (500.0 if last and not aw else 0.0))
	var mid := base + Vector3.UP * 1.0
	var n := 0
	for e: Node3D in _foes():
		if not _in_cage(e, base, r):
			continue
		var d := mid - Proj.aim_of(e)
		d.y = 0.0
		var dist := d.length()
		var pull := minf(dist * 0.6, AQ_PULL if aw else Q_PULL)
		var dn := d / dist if dist > 0.2 else Vector3.ZERO
		if _strike(e, AQ_TOLL_U if aw else Q_TOLL_U, {"kb": _pull_kb(e, pull) if dist > 0.2 else 0.0, "stun": 0.3, "pstun": 0.25,
				"dir": dn if dist > 0.2 else Vector3.DOWN}):
			_mark_add(e, 1)
			if dist > 0.2:
				_drag(e, dn * pull, 0.2)
			n += 1
	_cam(0.12, 0.0, 0.0)
	_st("q_toll", 1)
	stat["q_toll_n"] = n
	if last and aw:
		_q_burst(base, aw)


## 九幽钟狱第三响后钟炸开：一圈 7 米声浪 0.3、击退 10
func _q_burst(base: Vector3, aw: bool) -> void:
	var c := YlFx.cage_near(base)
	if c != null:
		YlFx.cage_break(c)
	HeroFx.send(player, FX_TOLL, base, Vector3.UP, AQ_R + 1000.0 + 500.0)
	var mid := base + Vector3.UP * 1.0
	for e: Node3D in _foes_in(mid, AQ_BURST_R):
		var d := Proj.aim_of(e) - mid
		d.y = 0.0
		_strike(e, AQ_BURST_U, {"kb": 10.0, "stun": 0.5, "pstun": 0.35, "dir": (d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD)})
	Combat.hitstop(0.05)
	_cam(0.25, 4.0, 0.15)
	_st("q_burst", 1)


# ---------- R 摄魂 ----------

func _r() -> void:
	var c := player.center()
	var bp := _bell_p()
	var hits := 0
	for e: Node3D in _foes():
		var ec := Proj.aim_of(e)
		var dist := ec.distance_to(c)
		var n := _mark_n(e)
		if n > 0 and dist <= R_RANGE + Proj.body_r(e):
			var u := R_BASE + R_PER * float(n)
			var pd := (c - ec) / maxf(dist, 0.01)
			var full := n >= MARK_MAX
			var opt := {"kb": _pull_kb(e, R_PULL) if full else 3.0, "stun": R_STUN if full else 0.4, "pstun": R_PSTUN if full else 0.3,
					"dir": (pd + Vector3.UP * 0.1).normalized() if full else pd}
			_mark_clear(e)
			if _strike(e, u, opt):
				hits += 1
				if full:
					_drag(e, pd * minf(R_PULL, maxf(dist - 2.5, 0.0)), 0.25)
				YlFx.soul_rip(e, c, false)
				YlFx.soul_line(ec, bp, 0.35, false)
				YlFx.soul_fly(ec, bp, 0.32, false, 2 if full else 1)
				YlFx.hit_ring(ec, pd, false, full)
				YlFx.rend_hit(ec, c, false, full)
				HeroFx.send(player, FX_SOUL, ec, pd, minf(dist, 400.0))
				stat["r_last_u"] = u
				stat["r_last_n"] = n
				_st("r_soul", 1)
		elif n == 0 and dist <= R_NEAR + Proj.body_r(e):
			var d2 := ec - c
			if _strike(e, R_NEAR_U, {"kb": 5.0, "stun": 0.4, "pstun": 0.3, "dir": d2.normalized() if d2.length_squared() > 0.01 else Vector3.FORWARD}):
				hits += 1
				_st("r_near", 1)
	_rend_fx(bp, c, R_RANGE, false)
	HeroFx.send(player, FX_REND, c, Vector3.UP, R_RANGE)
	_ring_body(1.5)
	if hits > 0:
		Combat.hitstop(0.05)
	_cam(0.2, 4.0, 0.0)
	_st("r_cast", 1)
	stat["r_hits"] = hits


static func _rend_fx(bp: Vector3, c: Vector3, r: float, aw: bool) -> void:
	if not YlFx.ok():
		return
	var g := YlFx.glow(aw)
	YlFx.ring(c - Vector3.UP * 0.4, Vector3.UP, 1.0, minf(r * 0.45, 7.0), 0.45, aw, 0.6)
	YlFx.ring(c + Vector3.UP * 0.4, Vector3.UP, 0.8, minf(r * 0.3, 5.0), 0.36, aw, 0.45, 0.08)
	QiFx.wave(c, minf(r * 0.55, 9.0), g, 0.42, false, 0.05, 0.12)
	YlFx.ring(bp, Vector3.UP, 0.3, 1.6, 0.3, aw, 1.0)
	QiFx.wave(c, 6.0, g, 0.3, true, 0.05)
	CgFx.ring_warp(bp + Vector3.UP * 0.3, Vector3.UP, 2.4, g, 0.4, 0.05)
	YlFx.sfx("toll", -2.0, 1.25)
	YlFx.sfx("ring", -4.0, 0.7)


# ---------- 终结 万魂归铃 ----------

func _fin() -> void:
	Sfx.fin("yinhun_ling", F_RISE + F_DROP)
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var center: Vector3
	if t != null:
		center = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		center = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	var base := Vector3(center.x, maxf(floor_y(center), center.y - 1.3), center.z)
	var bell := YlFx.fin_rise(base, F_RISE, true)
	if bell != null:
		Vfx.root.set_meta("yl5_fin_bell", weakref(bell))
	HeroFx.send(player, FX_FIN_UP, base, Vector3.UP, 0.0)
	_ring_body(1.5)
	_cam(0.15, 0.0, 0.0)
	# 扯魂：22 米内的人魂被扯进巨铃、人往铃下拽（一记很轻的拉，短硬直 —— 砸下前还有 ~0.5 秒能闪出 6.5 米圈）
	_after(0.2, func() -> void:
		var top := base + Vector3.UP * 12.0
		for e: Node3D in _foes_in(player.center(), F_RANGE):
			var ec := Proj.aim_of(e)
			var d := base + Vector3.UP * 1.0 - ec
			d.y *= 0.3
			var dist := d.length()
			var pull := minf(F_PULL, maxf(dist - 1.5, 0.0))
			var dn := d / maxf(dist, 0.01)
			if _strike(e, 0.1, {"kb": _pull_kb(e, pull), "stun": 0.35, "pstun": 0.35, "dir": dn}):
				_drag(e, dn * pull, 0.35)
				YlFx.soul_rip(e, top, true)
				YlFx.soul_line(ec, top, 0.5, true)
				YlFx.soul_fly(ec, top, 0.5, true, 2)
				HeroFx.send(player, FX_SOUL, ec, (top - ec).normalized(), minf(ec.distance_to(top), 400.0) + 1000.0)
				_st("fin_pull", 1)
		YlFx.sfx("ring", -3.0, 0.55))
	_after(F_RISE, func() -> void:
		var bw: Variant = Vfx.root.get_meta("yl5_fin_bell") if Vfx.root.has_meta("yl5_fin_bell") else null
		var bn: Node3D = (bw as WeakRef).get_ref() as Node3D if bw is WeakRef else null
		YlFx.fin_slam(bn, base, F_R, F_DROP, true)
		HeroFx.send(player, FX_FIN_SLAM, base, Vector3.UP, F_R))
	_after(F_RISE + F_DROP, func() -> void: _fin_land(base))
	_st("fin_cast", 1)


func _fin_land(base: Vector3) -> void:
	var n := 0
	var tot := 0.0
	for e: Node3D in _foes():
		if not _in_cage(e, base, F_R):
			continue
		var marks := _mark_n(e)
		_mark_clear(e)
		var d := Proj.aim_of(e) - base
		d.y = 0.0
		var u := F_U + F_PER * float(marks)
		if _strike(e, u, {"kb": 14.0, "stun": 1.2, "pstun": 0.8, "heavy": true, "brk": true,
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) + Vector3.UP * 0.35).normalized()}):
			n += 1
			tot += u
	if base.y - floor_y(base) < 0.8:
		blast(base, 4.5, 1.4)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	_st("fin_land", 1)
	stat["fin_hits"] = n
	stat["fin_u"] = tot
	finish_all()


# ---------- 魂印 ----------

func _mark_n(e: Node3D) -> int:
	if e == null or not is_instance_valid(e):
		return 0
	var m: Variant = _marks.get(e.get_instance_id())
	return int((m as Dictionary)["n"]) if m is Dictionary else 0


## 挂 add 枚（封顶 3），刷新 6 秒；满 3 枚那一下 = 离魂（魂被震出半个身位）
func _mark_add(e: Node3D, add: int) -> int:
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return 0
	var cur := _mark_n(e)
	var n := mini(cur + add, MARK_MAX)
	_marks[e.get_instance_id()] = {"n": n, "t": MARK_LIFE, "wr": weakref(e)}
	var aw := _look_aw()
	YlFx.mark_set(e, n, aw, MARK_LIFE + 0.2)
	HeroFx.send(player, FX_MARK, Proj.aim_of(e), Vector3.UP, float(n) + (1000.0 if aw else 0.0))
	if n >= MARK_MAX and cur < MARK_MAX:
		YlFx.soul_rip(e, Proj.aim_of(e) + Vector3.UP * 2.0, aw)
		Vfx.space_ring(Proj.aim_of(e), 1.4, YlFx.glow(aw), 0.35, 0.05)
		YlFx.sfx("ring", -8.0, 1.4)
		_st("lihun", 1)
	stat["mark_max"] = maxi(int(stat.get("mark_max", 0)), n)
	return n


func _mark_clear(e: Node3D) -> void:
	if e == null or not is_instance_valid(e):
		return
	var key := e.get_instance_id()
	if _marks.has(key):
		_marks.erase(key)
		YlFx.mark_set(e, 0, false)
		HeroFx.send(player, FX_MARK, Proj.aim_of(e), Vector3.UP, 0.0)


func _marks_clear_all() -> void:
	for key: Variant in _marks.keys():
		var e: Node3D = ((_marks[key] as Dictionary)["wr"] as WeakRef).get_ref() as Node3D
		if e != null and is_instance_valid(e):
			YlFx.mark_set(e, 0, false)
			HeroFx.send(player, FX_MARK, Proj.aim_of(e), Vector3.UP, 0.0)
	_marks.clear()


## 身上印数 ≥ need 的人里离我最近的一个（range 米内）
func _marked_target(need: int, rng: float) -> Node3D:
	var c := player.center()
	var best: Node3D = null
	var bd := rng
	for e: Node3D in _foes():
		if _mark_n(e) < need:
			continue
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	return best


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


func _in_cone(e: Node3D, origin: Vector3, dir: Vector3, reach: float, half: float) -> bool:
	var v := Proj.aim_of(e) - origin
	var dist := v.length()
	var br := Proj.body_r(e)
	if dist > reach + br:
		return false
	if dist < 1.5 + br:
		return v.dot(dir) > -0.3
	var slack := atan2(br + 0.5, dist)
	return v.normalized().dot(dir.normalized()) >= cos(minf(half + slack, PI * 0.5))


func _near_line(e: Node3D, from: Vector3, dir: Vector3, length: float, width: float) -> bool:
	var v := Proj.aim_of(e) - from
	var along := v.dot(dir)
	if along < -1.0 or along > length + Proj.body_r(e):
		return false
	return (v - dir * along).length() <= width + Proj.body_r(e)


## 线上离起点最近的那个人（skip 里的跳过）
func _first_on_line(from: Vector3, dir: Vector3, length: float, width: float, skip: Array) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for e: Node3D in _foes():
		if skip.has(e) or not _near_line(e, from, dir, length, width):
			continue
		var along := (Proj.aim_of(e) - from).dot(dir)
		if along < bd:
			bd = along
			best = e
	return best


## 打一下：伤害按单位（熟练倍率 _hit_one 里乘）；返回打中没有
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": "", "dir": d}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


## 拉人的击退速度：真人 / AI 斗法者按 air_melee 的受击（_push 每秒减 30 → 位移 = kb² / 60），
## 浮空 / 绕飞的木桩按它自己的衰减（快于 9 每秒减 0.7、慢于 9 每秒减 5），其余（地上的木桩 / 野怪）由 _drag 拖位置、只给一点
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


## 拖位置（dur 秒走完 delta）：地上的木桩、本机的野怪；联机木偶 / 真人 / 浮空桩不拖（它们靠击退）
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
	var gy := floor_y(to)
	if from.y - floor_y(from) < 0.3:
		to.y = gy      # 站在地上的就贴着地拖
	_drags.append([weakref(e), from, to, 0.0, maxf(dur, 0.05)])


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	_miss_t = maxf(_miss_t - cdt, 0.0)
	# 延时的判定 / 画面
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
	# 魂印到点散
	for key: Variant in _marks.keys():
		var m: Dictionary = _marks[key]
		var e: Node3D = (m["wr"] as WeakRef).get_ref() as Node3D
		m["t"] = float(m["t"]) - cdt
		if e == null or not is_instance_valid(e) or not Proj.alive(e):
			_marks.erase(key)
		elif float(m["t"]) <= 0.0:
			_mark_clear(e)
	# 拖位置
	for k in range(_drags.size() - 1, -1, -1):
		var dg: Array = _drags[k]
		var n: Node3D = (dg[0] as WeakRef).get_ref() as Node3D
		if n == null or not is_instance_valid(n):
			_drags.remove_at(k)
			continue
		dg[3] = float(dg[3]) + cdt
		var u := clampf(float(dg[3]) / float(dg[4]), 0.0, 1.0)
		var s := 1.0 - (1.0 - u) * (1.0 - u)
		n.global_position = (dg[1] as Vector3).lerp(dg[2] as Vector3, s)
		if u >= 1.0:
			_drags.remove_at(k)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_evs.clear()
	_drags.clear()
	_miss_t = 0.0
	_marks_clear_all()
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_marks_clear_all()
	_evs.clear()
	_drags.clear()
	_miss_t = 0.0
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if YlFx.ok():
		YlFx.ring(c - Vector3.UP * 0.4, Vector3.UP, 1.2, 2.6, 0.3, false, 0.5)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return YlBody.of(player.hero) if player != null and player.hero != null else null


func _bell_p() -> Vector3:
	var b := _body()
	if b != null:
		return b.call("bell_pos")
	return player.center() + aim_dir(player.air.target) * 0.7


func _ring_body(k: float) -> void:
	var b := _body()
	if b != null:
		b.call("ring", k)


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
	var hi := v >= 500.0
	var v2 := v - (500.0 if hi else 0.0)
	match kind:
		FX_EAT:
			_eat_fx(pos, aw)
		FX_END:
			_end_fx(pos)
		FX_WAVE:
			YlFx.sound_wave(pos + dir * 0.6, dir, v, AE_HALF if aw else E_HALF, aw, E_SPEED, aw)
			YlFx.sfx("ring", -7.0, 1.0)
		FX_AIM:
			YlFx.aim_line(pos, dir, v, Z_HIT, aw)
		FX_THREAD:
			var ch := YlFx.chain(pos, dir, v, z_fly(v), aw)
			if ch != null:
				var chw: WeakRef = weakref(ch)
				YlFx._later(z_fly(v) + 0.05, func() -> void:
					var cn: Node3D = chw.get_ref() as Node3D
					if cn != null:
						YlFx.chain_retract(cn, 0.22))
		FX_HOOK:
			YlFx.hit_ring(pos, -dir, false, true)
		FX_BELL_WARN:
			YlFx.warn_ring(pos, v, Q_WARN, aw)
			YlFx.cage_drop(pos, v, aw, Q_WARN - 0.18, 0.18, AQ_STAY if aw else Q_STAY)
		FX_BELL_LAND:
			YlFx.cage_land_fx(pos, v, aw)
		FX_TOLL:
			if hi and aw:
				var cg := YlFx.cage_near(pos)
				if cg != null:
					YlFx.cage_break(cg)
			else:
				YlFx.cage_toll(pos, v2, aw, hi)
		FX_REND:
			_rend_fx(pos + Vector3.UP * 0.6, pos, v, aw)
		FX_SOUL:
			var to := pos + dir * v2
			if hi:
				YlFx.soul_line(pos, to, 0.32, aw)
			else:
				YlFx.soul_line(pos, to, 0.35, aw)
				YlFx.soul_fly(pos, to, 0.32, aw, 1)
				YlFx.hit_ring(pos, dir, aw)
				YlFx.rend_hit(pos, to, aw, false)
				var who := _node_near(pos, 2.5)
				if who != null:
					YlFx.soul_rip(who, to, aw)
		FX_MARK:
			var who2 := _node_near(pos, 2.5)
			if who2 != null:
				YlFx.mark_set(who2, int(round(v)), aw, MARK_LIFE + 0.2)
		FX_AWK:
			YlFx.awk_burst(pos, v, true)
		FX_FIN_UP:
			var bell := YlFx.fin_rise(pos, F_RISE, true)
			if bell != null and Vfx.root != null:
				Vfx.root.set_meta("yl5_fin_bell", weakref(bell))
		FX_FIN_SLAM:
			var bw: Variant = Vfx.root.get_meta("yl5_fin_bell") if Vfx.root != null and Vfx.root.has_meta("yl5_fin_bell") else null
			var bn: Node3D = (bw as WeakRef).get_ref() as Node3D if bw is WeakRef else null
			YlFx.fin_slam(bn, pos, v, F_DROP, true)
		FX_MISS:
			YlFx.ring(pos, dir, 0.3, 1.0, 0.2, false, 0.8)


## 远端：离 pos 最近的人（本机主角 / 联机木偶 / 野怪 / 木桩），within 米内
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


## 预热：铃 / 符 / 声环 / 钟笼 / 魂火 / 索 + 气浪弧（hero_fx.warm 按号段自动调）
static func warm_nodes() -> Array:
	return YlFx.warm_nodes()
