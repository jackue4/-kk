extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「天羽剑诀」的技能脚本（2026-12-02，灵阶 · 武；设计 _tasks/inherit/tianyu_jianjue/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 TianyuJianjueKit），air_melee._layer_moves = def_tianyu_jianjue.DEF.moves。
##
## 核心：剑翎（ammo，0~12，背上翼上看得见）。M1 / E / Z / 悬停 / 蓄射都耗；停手 0.6 秒后每秒回 2 根（离地 < 1 米 ×2），拾羽桩 +1。
##   剑翎是逐帧推进的飞行物（_darts，判定在 _tick：这一帧走过的那一段碰到谁 / 地 / 墙），画面是 tj_dart 节点（本机由这里每帧摆）。
##   钉身：重翎（Z / M1 第三段 / 蓄射 / R 中心巨翎 / 终结）打中人时看身后 —— 目标离地 < 1.2 米（贴地）或身后 back 米碰到实心（新图 solid_hit / 物理静态体）
##        → 钉住（木桩 1 秒、真人 pstun 0.5、几乎不推），钉着的人挨翎（M1 / E / 千翎）+30%；钉不住 = 普通击退（Z 往后推 14）。
##   羽桩：打空的翎（扎地 / 扎墙 / 飞满射程落下）插在落点 5 秒（最多 8 根），人靠近 1.5 米拾回 +1。
## M1 换成翎射（m1_chain：远程三段 proj + root；翎不够退回英雄拳脚），长按蓄力 = 剑翎贯日（on_charge_release）。
## Q 凌空（3C）：悬停 + 肩后视角（cam_req）+ 屏幕准星（tj_aim），M1 打准星中心；跳 = 振翼上升；再按 Q / 闪现退出；破防 / 重击打断。
## 延时的判定走 _after（认 _gen、战斗时钟）。号段 1000~1029（inherit_defs.fx_range，名录下标 0）。故意不写 class_name。

const Def := preload("res://scripts/inherit/tianyu_jianjue/def_tianyu_jianjue.gd")
const Look := preload("res://scripts/inherit/tianyu_jianjue/look_tianyu_jianjue.gd")
const TjFx := preload("res://scripts/inherit/tianyu_jianjue/tj_fx.gd")
const TjWings := preload("res://scripts/inherit/tianyu_jianjue/tj_wings.gd")
const TjDart := preload("res://scripts/inherit/tianyu_jianjue/tj_dart.gd")
const TjAim := preload("res://scripts/inherit/tianyu_jianjue/tj_aim.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1000
const FX_EAT := FX0 + 0         # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1         # 传承结束：pos 人
const FX_SHOT := FX0 + 2        # M1 / 蓄射：pos 出手点 / dir / roll 根数 + 10 × 段（9 = 蓄射）+ 1000 × 觉醒
const FX_FAN := FX0 + 3         # E：pos 出手点 / dir / roll 根数 + 100 × 波次 + 1000 × 觉醒
const FX_SPIKE := FX0 + 4       # Z：pos 出手点 / dir / roll 射程 + 500 × 贯日
const FX_PIN := FX0 + 5         # 钉身：pos 被钉的人（瞄准点）/ dir 翎的来向 / roll 钉多久（秒 × 100）+ 1000 × 觉醒
const FX_STAKE := FX0 + 6       # 插桩：pos 插桩点（地面）/ dir 翎的朝向 / roll 1000 = 觉醒
const FX_PICK := FX0 + 7        # 拾起 / 收掉：pos 桩 / dir 指向人 / roll 0 = 拾回（翎飞回人身上）· 1 = 只收掉
const FX_RAIN_WARN := FX0 + 8   # R 预警：pos 圈心（地面）/ roll 半径 + 1000 × 觉醒
const FX_RAIN := FX0 + 9        # R 落翎：pos 圈心 / roll 根数
const FX_GUST := FX0 + 10       # Q 起手风：pos 人 / roll 半径 + 1000 × 觉醒
const FX_AWK := FX0 + 11        # 觉醒开场：pos 人 / roll 半径
const FX_FIN_FORM := FX0 + 12   # 终结巨剑成形：pos 落点（地面）/ roll 预警秒
const FX_FIN_SLAM := FX0 + 13   # 终结巨剑砸下：pos 落点 / roll 半径
const FX_AMMO := FX0 + 14       # 翼上翎数：pos 人 / roll 剩几根（变了才发，远端木偶的翼跟着增减）

## 每招 [平时, 觉醒] 的招式 id
const MV := [["tj0_e", "tj0_ae"], ["tj0_z", "tj0_az"], ["tj0_q", "tj0_aq"], ["tj0_r", "tj0_ar"]]
const M1_BASE := ["tj0_m1a", "tj0_m1b", "tj0_m1c"]
const M1_AW := ["tj0_am1a", "tj0_am1b", "tj0_am1c"]

# ---- 剑翎（弹药）----
const AMMO_MAX := 12
const REGEN_WAIT := 0.6
const REGEN := 2.0
const REGEN_GROUND_K := 2.0
const GROUND_H := 1.0
const BODY_R := 0.55            # 人的半个身宽（木桩 / 真人的 body_r 是 0，翎按瞄准点 ± 这么宽判）
# ---- M1 翎射 ----
const M1_U := [0.45, 0.3, 0.25]
const M1_N := [1, 2, 3]
const M1_COST := [1, 1, 2]
const M1_SPEED := 60.0
const M1_RANGE := 30.0
const M1_W := 0.35
const M1_KB := [2.5, 2.5, 6.0]
const M1_SPREAD := 0.26         # 两根 / 三根并排时的横向间距（米，出手点错开、略收拢）
const HOVER_SPEED_K := 1.15
# ---- 蓄射 剑翎贯日 ----
const CS_U0 := 0.4
const CS_UK := 0.3
const CS_COST := 3
const CS_SPEED := 78.0
const CS_RANGE := 36.0
const CS_W := 0.45
const CS_BACK := 4.0
# ---- E 剑羽风暴 / 千翎 ----
const E_U := 0.16
const E_ANG := [-24.0, -11.0, -5.0, -1.5, 1.5, 5.0, 11.0, 24.0]
const E_RANGE := 24.0
const E_SPEED := 55.0
const E_MAX := 5
const E_COST := 4
const E_W := 0.3
const AE_U := 0.1
const AE_N := 12
const AE_HALF := 30.0           # 千翎：每波 ±30° 扇开
const AE_TURN := 4.0
const AE_GAP := 0.27
const AE_RANGE := 26.0
const AE_SPEED := 46.0
const AE_MAX := 12
# ---- Z 剑翎钉 / 贯日长翎 ----
const Z_U := 0.75
const Z_SPEED := 70.0
const Z_RANGE := 34.0
const Z_W := 0.45
const Z_KB := 19.0          # 真人受击位移 ≈ kb² / 60：19 → 约 6 米（14 只有 3.3 米，双开实测）
const Z_COST := 2
const Z_BACK := 3.0
const Z_RING := 5.0
const AZ_U := 1.3
const AZ_BACK := 4.0
const AZ_RANGE := 36.0
const AZ_W := 0.55
# ---- 钉身 ----
const PIN_T := 1.0
const PIN_PSTUN := 0.5
const PIN_BONUS := 1.3
const PIN_GROUND := 1.2
# ---- Q 凌空 / 天翼 ----
const Q_DUR := 4.0
const AQ_DUR := 6.0
const Q_DRAIN := 1.5
const AQ_REGEN := 1.0
const Q_GUST_R := 2.5
const Q_GUST_U := 0.2
const AQ_GUST_U := 0.3
const Q_PUSH := 6.0
const Q_MOVE_K := 0.35
const Q_VERT_K := 0.2
const Q_RISE := 3.0
const Q_RISE_T := 0.25
const Q_KB_K := 0.5
# ---- R 天羽穿云 ----
const R_RANGE := 20.0
const R_AHEAD := 12.0
const R_R := 6.0
const R_WARN := 0.5
const R_N := 16
const R_U := 0.1
const R_MAX := 6
const R_BIG_U := 0.4
const R_BIG_R := 2.2
const R_STAKES := 8
const R_FALL := 0.22
const R_SPAN := 0.3             # 16 根在这么长的时间里先后落完（巨翎最后）
# ---- 终结 九天落翎 ----
const F_RANGE := 22.0
const F_AHEAD := 10.0
const F_UP := 4.5              # 飞上去的高度：太高了镜头变成俯拍、竖着的巨剑只剩一个点（第一版 10 米被走查截图否掉）
const F_RISE_T := 0.5
const F_PRE := 1.2
const F_R := 7.0
const F_U := 2.1
const F_DROP := 0.2
const F_PIN := 1.2
const F_PPIN := 0.6
const F_SWORD_H := 17.5         # 巨剑握把顶在地面上方多高（剑放大 1.5 倍：剑尖在 -9.9，离地 7.6 米）
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3
# ---- 羽桩 ----
const STAKE_LIFE := 5.0
const STAKE_MAX := 8
const PICK_R := 1.5
const PICK_H := 2.2

var ammo := float(AMMO_MAX)
var _spend_t := 9.0
var _darts: Array = []          # 飞行中的剑翎（字典，见 _shoot）
var _evs: Array = []            # [剩几秒, _gen, Callable]
var _pins := {}                 # instance_id -> {"t": 剩几秒, "wr": WeakRef}
var _stakes: Array = []         # [WeakRef 节点, 位置, 剩几秒]
var _volley := {}               # 一次出手的命中计数：key -> {instance_id: 次数}
var _vkey := 0
var _hover := 0.0
var _hover_aw := false
var _hover_flap := 0.0
var _rise_t := 0.0
var _z_dir := Vector3.ZERO
var _r_center := Vector3.INF
var _cs_k := 0.0
var _fin := {}
var _aim: CanvasLayer = null
var _ammo_sent := -1
var _ammo_send_t := 0.0
var _pop_t := -10.0
var _aim_lock: Node3D = null


# ---------- 剑翎 ----------

func ammo_n() -> int:
	return int(floor(ammo + 1e-4))


func _spend(n: float) -> void:
	ammo = maxf(ammo - n, 0.0)
	_spend_t = 0.0
	_ammo_sync()


func _gain(n: float) -> void:
	ammo = minf(ammo + n, float(AMMO_MAX))
	_ammo_sync()


func _ammo_sync() -> void:
	var w := _wings()
	if w != null:
		w.call("set_ammo", ammo_n())


## 走查 / 剧本：直接设翎数
func tj_set_ammo(n: float) -> void:
	ammo = clampf(n, 0.0, float(AMMO_MAX))
	_spend_t = 0.0
	_ammo_sync()


func _deny_ammo() -> void:
	_deny()
	_st("denied_ammo", 1)
	var now := Time.get_ticks_msec() * 0.001
	if now - _pop_t > 0.7:
		_pop_t = now
		_lock_pop("翎尽")


# ---------- 换 M1：翎射 ----------

func m1_chain() -> Array:
	if not _fruit_on() or _locked() or ammo < 1.0:
		return []
	return M1_AW if _look_aw() else M1_BASE


## 长按蓄力松手：剑翎贯日（翎不够 = 交给英雄的蓄力重击）
func on_charge_release(k: float, kind: String) -> bool:
	if not _fruit_on() or _locked() or ammo < float(CS_COST):
		return super.on_charge_release(k, kind)
	_cs_k = clampf(k, 0.0, 1.0)
	return player.air.kit_move("tj0_cshot", player.air.target, false, true)


func _layer_proj(kind: String, move_id: String, t: Node3D) -> void:
	var aw := move_aw(move_id)
	match kind:
		"feather":
			var seg := 0
			for i in 3:
				if str(M1_BASE[i]) == move_id or str(M1_AW[i]) == move_id:
					seg = i
			_m1_volley(seg, aw, t)
		"lance":
			_lance(aw, t)


func _m1_volley(seg: int, aw: bool, t: Node3D) -> void:
	var n := int(M1_N[seg])
	var cost := float(M1_COST[seg])
	if ammo < 1.0:
		return
	_spend(minf(cost, ammo))
	var from := _muzzle(seg % 2)
	var to := _aim_at(from, t)
	var d := (to - from).normalized() if (to - from).length_squared() > 0.01 else player.air._fwd()
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var spd := M1_SPEED * (HOVER_SPEED_K if _hover > 0.0 else 1.0)
	var key := _new_volley()
	var heavy := seg == 2
	var dist := (to - from).length()
	var extra := 2 if aw else 0
	for k in n + extra:
		var off := 0.0
		var dk := d
		if k < n:
			off = (float(k) - float(n - 1) * 0.5) * M1_SPREAD
		else:
			# 觉醒多出来的两根侧翎：往两边扇开 6°（伤害同、只多打几个人 / 更好中）
			dk = d.rotated(Vector3.UP, deg_to_rad(6.0) * (1.0 if k == n else -1.0))
		var o := from + side * off
		# 并排的几根略收拢：飞到瞄准点时汇到一处
		if absf(off) > 0.01 and dist > 2.0:
			dk = (to - o).normalized()
		_shoot(o, dk, {"u": float(M1_U[seg]), "speed": spd, "range": M1_RANGE, "w": M1_W, "kb": float(M1_KB[seg]),
				"stun": 0.35, "pstun": 0.26, "heavy": heavy, "back": Z_BACK, "bonus": true, "key": key, "cap": n, "aw": aw,
				"vis": 0, "len": 1.15 if not heavy else 1.35, "tag": "m1"})
	TjFx.shot_flash(from, d, aw, n, heavy)
	HeroFx.send(player, FX_SHOT, from, d, float(n + extra) + 10.0 * float(seg) + (1000.0 if aw else 0.0))
	var w := _wings()
	if w != null:
		w.call("flap", 0.5 + 0.25 * float(seg))
	if _aim != null and is_instance_valid(_aim):
		_aim.call("shot")
	Sfx.play("swing", -9.0, 1.45 + 0.08 * float(seg))
	_st("m1_shots", 1)
	_st("m1_feathers", n)
	stat["m1_dir"] = d


func _lance(aw: bool, t: Node3D) -> void:
	if ammo < 1.0:
		return
	_spend(minf(float(CS_COST), ammo))
	var from := _muzzle(1)
	var to := _aim_at(from, t)
	var d := (to - from).normalized() if (to - from).length_squared() > 0.01 else player.air._fwd()
	_shoot(from, d, {"u": CS_U0 + CS_UK * _cs_k, "speed": CS_SPEED, "range": CS_RANGE, "w": CS_W, "kb": 10.0, "stun": 0.6, "pstun": 0.45,
			"heavy": true, "back": CS_BACK, "pierce": true, "bonus": false, "key": _new_volley(), "cap": 1, "aw": aw, "vis": 3, "len": 2.5,
			"ring": 6.0, "tag": "cs"})
	TjFx.shot_flash(from, d, aw, 3, true)
	HeroFx.send(player, FX_SHOT, from, d, 1.0 + 90.0 + (1000.0 if aw else 0.0))
	_cam(0.22, 5.0, 0.0)
	Sfx.play("blade_draw", -6.0, 1.2)
	Sfx.play("elem_wind_cast", -7.0, 0.94)
	_st("cs_shots", 1)
	stat["cs_k"] = _cs_k


# ---------- 出招 ----------

func press(i: int) -> void:
	if i == 2 and _hover > 0.0 and not _locked():
		_hover_end("q")      # 悬停中再按 Q = 提前落
		return
	if _fruit_on() and not slot_locked(i) and not _locked():
		var need := 0
		if i == 0 and not _aw(0):
			need = E_COST
		elif i == 1:
			need = Z_COST
		if need > 0 and ammo < float(need) and _cd_left(i, _aw(i)) <= 0.0:
			_deny_ammo()
			return
	super.press(i)


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	match i:
		1:
			var t1: Node3D = air.target if Proj.alive(air.target) else air.pick_target()
			_z_dir = _aim_dir(_chest(), t1)      # 瞄准方向按键那一下就定死（瞄准线照着画；出手 0.35 秒后照这条线射）
			return air.kit_move(id, t1, false, true)
		3:
			if not aw:
				_r_center = _r_pick()            # 圈心按键那一下就定死：0.95 秒后才落，看到圈就走得出去
			return air.kit_move(id, air.pick_target(), false, true)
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
		"e":
			if id == "tj0_ae":
				_ae()
			else:
				_e()
		"z":
			_z(id == "tj0_az")
		"q":
			_q(id == "tj0_aq")
		"r":
			if id == "tj0_ar":
				_fin_hit()
			else:
				_r()


func _on_start(tag: String, id: String, aw: bool) -> void:
	var w := _wings()
	match tag:
		"m1":
			if w != null:
				w.call("flap", 0.35)
		"e":
			if w != null:
				w.call("pose_fx", "flare", 0.3)
			QiFx.wave(player.center(), 2.2, TjFx.glow(aw), 0.28, true, 0.04)
		"z":
			if w != null:
				w.call("pose_fx", "line", 0.4)
			var from := _chest()
			TjFx.aim_line(from + _z_dir * 0.6, _z_dir, 14.0, 0.34, aw)
			QiFx.wave(player.center(), 1.8, TjFx.glow(aw), 0.3, true, 0.035)
			Sfx.play("blade_draw", -9.0, 1.3)
		"q":
			if w != null:
				w.call("set_open", 1.0, 1.18 if aw else 1.0)
				w.call("flap", 1.0)
		"r":
			if w != null:
				w.call("draw_sword", true)
				w.call("pose_fx", "spread", 0.9)
			if id == "tj0_r" and _r_center != Vector3.INF:
				TjFx.warn(_r_center, R_R, 0.45 + R_WARN, false)
				HeroFx.send(player, FX_RAIN_WARN, _r_center, Vector3.UP, R_R)
				Sfx.play("blade_draw", -5.0, 0.9)
				_st("r_warn", 1)
				stat["r_warn_ms"] = Time.get_ticks_msec()
			elif id == "tj0_ar":
				_fin_start()


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	_eat_fx(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
	var w := _wings()
	if w != null:
		w.call("flap", 1.2)


static func _eat_fx(c: Vector3, aw: bool) -> void:
	if not TjFx.ok():
		return
	TjFx.ring(c - Vector3.UP * 0.5, Vector3.UP, 0.8, 4.0, 0.4, aw, 0.5)
	QiFx.wave(c, 4.0, TjFx.glow(aw), 0.35, false, 0.04)
	TjFx.needles(c + Vector3.UP * 0.3, Vector3.UP, 0, aw, 3.0, 0.4, 0.07, 18)
	TjFx.feather_chips(c + Vector3.UP * 0.4, 6 if not Vfx.lite else 3, aw, 2.5)
	TjFx.sfx("ascend", -8.0, 1.5)


## 登场演出里的特效（def.cine_fx 指名）：翼扇一下、羽片散开
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var w := _wings()
	if w != null:
		w.call("pose_fx", "spread", 0.8)
		w.call("flap", 1.2)
	TjFx.feather_chips(player.center() + Vector3.UP * 0.5, 8 if not Vfx.lite else 4, _look_aw(), 3.0)
	TjFx.ring(player.center() - Vector3.UP * 0.6, Vector3.UP, 1.0, 5.0, 0.55, _look_aw(), 0.6, 0.15)


func _awk_hit() -> void:
	var c := player.center()
	TjFx.awk_burst(c, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	var w := _wings()
	if w != null:
		w.call("set_aw", true)
		w.call("pose_fx", "spread", 0.6)
		w.call("flap", 1.2)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_cam(0.2, 5.0, 0.0)


# ---------- E 剑羽风暴 / 千翎 ----------

func _e() -> void:
	var from := _chest()
	var d := _aim_dir(from, player.air.target)
	_spend(minf(float(E_COST), ammo))
	var key := _new_volley()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var ax := d.cross(up).cross(d).normalized()      # 扇面的法线（大致朝上）：绕它把翎扇开
	var side := d.cross(ax).normalized()
	var n := E_ANG.size()
	for k in n:
		var dk := d.rotated(ax, deg_to_rad(float(E_ANG[k])))
		# 翎从翼上出手：左边四根出自左翼、右边四根出自右翼（越外的越靠翼尖、越高）
		var sg := -1.0 if k < n / 2 else 1.0
		var outer := absf(float(k) - float(n - 1) * 0.5) / (float(n) * 0.5)
		var o := from + side * sg * (0.5 + 0.9 * outer) + ax * (0.25 + 0.35 * outer) - d * 0.2
		_shoot(o, dk, {"u": E_U, "speed": E_SPEED, "range": E_RANGE, "w": E_W, "kb": 2.0, "stun": 0.25, "pstun": 0.18,
				"heavy": false, "bonus": true, "key": key, "cap": E_MAX, "aw": false, "vis": 0, "len": 1.9, "tag": "e"})
	_fan_fx(from, d, false, n)
	HeroFx.send(player, FX_FAN, from, d, float(n))
	_cam(0.1, 3.0, 0.0)
	_st("e_cast", 1)


func _ae() -> void:
	var key := _new_volley()
	stat["ae_key"] = key
	for wave in 2:
		var wv := wave
		_after(AE_GAP * float(wave), func() -> void:
			var from := _chest()
			var d := _aim_dir(from, player.air.target)
			var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
			var ax := d.cross(up).cross(d).normalized()
			var homes: Array = []
			if wv == 1:
				homes = _volley_hit_nodes(key)      # 第二波追着第一波打中的人
			if homes.is_empty():
				for e: Node3D in _foes_in(player.center(), AE_RANGE):
					homes.append(e)
			for k in AE_N:
				var a := lerpf(-AE_HALF, AE_HALF, float(k) / float(AE_N - 1))
				var dk := d.rotated(ax, deg_to_rad(a))
				var h: Node3D = _home_for(dk, from, homes)
				_shoot(from + dk * 0.5, dk, {"u": AE_U, "speed": AE_SPEED, "range": AE_RANGE, "w": 0.3, "kb": 1.5, "stun": 0.2, "pstun": 0.14,
						"heavy": false, "bonus": true, "key": key, "cap": AE_MAX, "aw": true, "vis": 0, "len": 1.15, "tag": "ae",
						"home": h, "turn": AE_TURN})
			_fan_fx(from, d, true, AE_N)
			HeroFx.send(player, FX_FAN, from, d, float(AE_N) + 100.0 * float(wv) + 1000.0)
			var w := _wings()
			if w != null:
				w.call("pose_fx", "flare", 0.18)
			_cam(0.12, 3.0, 0.0))
	_st("ae_cast", 1)


## 扇面出手的画面：翼一振的新月气刃 + 扇面针芒 + 每 6 米一处破空
static func _fan_fx(from: Vector3, d: Vector3, aw: bool, n: int) -> void:
	if not TjFx.ok():
		return
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	# 双翼一振：左右各一弯新月气刃（从翼尖往前扫）+ 扇面针芒 + 胸前一圈往外荡的环
	TjFx.crescent(from + d * 1.4 - side * 0.8, d, side, 2.8, 120, aw, 0.26)
	TjFx.crescent(from + d * 1.4 + side * 0.8, d, -side, 2.8, 120, aw, 0.26)
	TjFx.needles(from + d * 0.6, d, 0, aw, 5.5, 0.32, 0.08, 12 + n)
	for k in 3:
		var dist := 6.0 + 6.0 * float(k)
		var at := from + d * dist
		TjFx.later(dist / E_SPEED, func() -> void: TjFx.air_split(at, d, 1.8 + 0.6 * float(k), aw, k == 0))
	TjFx.sfx("inh_tianyu_jianjue_sig", -1.0, 1.0)


# ---------- Z 剑翎钉 / 贯日长翎 ----------

func _z(aw: bool) -> void:
	var from := _chest()
	var d := _z_dir if _z_dir.length_squared() > 0.5 else _aim_dir(from, player.air.target)
	_spend(minf(float(Z_COST), ammo))
	if aw:
		_shoot(from, d, {"u": AZ_U, "speed": Z_SPEED, "range": AZ_RANGE, "w": AZ_W, "kb": Z_KB, "stun": 0.7, "pstun": 0.5,
				"heavy": true, "back": AZ_BACK, "pierce": true, "bonus": false, "key": _new_volley(), "cap": 1, "aw": true, "vis": 3, "len": 6.0,
				"ring": Z_RING, "scar": true, "tag": "az"})
	else:
		_shoot(from, d, {"u": Z_U, "speed": Z_SPEED, "range": Z_RANGE, "w": Z_W, "kb": Z_KB, "stun": 0.6, "pstun": 0.42,
				"heavy": true, "back": Z_BACK, "pierce": false, "bonus": false, "key": _new_volley(), "cap": 1, "aw": false, "vis": 2, "len": 3.4,
				"ring": Z_RING, "scar": true, "tag": "z"})
	TjFx.shot_flash(from, d, aw, 2, true)
	HeroFx.send(player, FX_SPIKE, from, d, (AZ_RANGE if aw else Z_RANGE) + (500.0 if aw else 0.0))
	var w := _wings()
	if w != null:
		w.call("flap", 0.9)
	_cam(0.18, 4.0, 0.0)
	if player.cam != null and player.cam.has_method("kick_rush"):
		player.cam.call("kick_rush", 0.35)
	Sfx.play("elem_wind_cast", -5.0, 0.95)
	Sfx.play("cut_burst", -8.0, 1.2)
	_st("az_cast" if aw else "z_cast", 1)


# ---------- Q 凌空 / 天翼 ----------

func _q(aw: bool) -> void:
	var c := player.center()
	TjFx.gust(c, Q_GUST_R, aw)
	HeroFx.send(player, FX_GUST, c, Vector3.UP, Q_GUST_R + (1000.0 if aw else 0.0))
	for e: Node3D in _foes_in(c, Q_GUST_R):
		var d := Proj.aim_of(e) - c
		d.y = maxf(d.y, 0.0) * 0.3
		_strike(e, AQ_GUST_U if aw else Q_GUST_U, {"kb": Q_PUSH, "stun": 0.3, "pstun": 0.25, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_hover = AQ_DUR if aw else Q_DUR
	_hover_aw = aw
	_hover_flap = 0.0
	var w := _wings()
	if w != null:
		w.call("set_open", 1.0, 1.18 if aw else 1.0)
		w.call("set_beat", true)
	if _aim == null or not is_instance_valid(_aim):
		_aim = TjAim.make()
	if _aim != null:
		_aim.set("aw", aw)
		_aim.call("show_aim", true)
	_cam(0.1, 0.0, 0.0)
	_st("q_cast", 1)


func _hover_end(why: String) -> void:
	if _hover <= 0.0:
		return
	_hover = 0.0
	_rise_t = 0.0
	var w := _wings()
	if w != null:
		w.call("set_open", 0.0)
		w.call("set_beat", false)
	if _aim != null and is_instance_valid(_aim):
		_aim.call("show_aim", false)
	# 冷却从悬停结束起算（DESIGN 第四节）
	if _hover_aw:
		cds_aw[2] = _cd_full(2, true)
	else:
		cds[2] = _cd_full(2, false)
	_st("hover_end_" + why, 1)


func hovering() -> bool:
	return _hover > 0.0


# ---------- R 天羽穿云 ----------

## 圈心：20 米内最近的敌人脚下，没有就正前 12 米（地面）
func _r_pick() -> Vector3:
	var c := player.center()
	var t := _nearest_foe(c, R_RANGE)
	var p: Vector3
	if t != null:
		p = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		p = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * R_AHEAD
	return Vector3(p.x, floor_y(p), p.z)


func _r() -> void:
	var g := _r_center if _r_center != Vector3.INF else _r_pick()
	_r_center = Vector3.INF
	# 16 个落点：圈里的人各先分 6 个（落在他身边 0.7 米内），其余散在圈里；散着的那些里前 8 个落地变羽桩
	var spots: Array = []
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > R_R + 0.5:
			continue
		for k in R_MAX:
			if spots.size() >= R_N - R_STAKES:
				break
			var a := randf() * TAU
			spots.append([Vector3(ep.x, g.y, ep.z) + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 0.7), false])
	var free_n := 0
	while spots.size() < R_N:
		var a2 := randf() * TAU
		var r2 := lerpf(1.6, R_R - 0.4, sqrt(randf()))
		spots.append([g + Vector3(cos(a2), 0.0, sin(a2)) * r2, free_n < R_STAKES])
		free_n += 1
	spots.shuffle()
	var key := _new_volley()
	stat["r_hit_ms"] = 0
	for k in spots.size():
		var sp: Vector3 = (spots[k] as Array)[0]
		var stake := bool((spots[k] as Array)[1])
		sp.y = floor_y(sp)
		var land_t := R_WARN + R_SPAN * float(k) / float(spots.size())
		var from := sp + Vector3(randf_range(-1.2, 1.2), 11.0, randf_range(-1.2, 1.2))
		TjFx.rain_drop(from, sp, R_FALL, false, false, land_t - R_FALL)
		_after(land_t, func() -> void: _rain_land(sp, key, stake))
	# 中心巨翎（最后落）
	var big_t := R_WARN + R_SPAN + 0.08
	TjFx.rain_drop(g + Vector3(0.0, 13.0, 0.0), g, R_FALL + 0.05, false, true, big_t - R_FALL - 0.05)
	_after(big_t, func() -> void: _rain_big(g))
	HeroFx.send(player, FX_RAIN, g, Vector3.UP, float(R_N))
	_cam(0.15, 3.0, 0.0)
	Sfx.play("blade_draw", -4.0, 0.75)
	_after(0.5, func() -> void:
		var w := _wings()
		if w != null:
			w.call("draw_sword", false))
	_st("r_cast", 1)
	stat["r_center"] = g


func _rain_land(sp: Vector3, key: int, stake: bool) -> void:
	var hit := false
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - sp.x, ep.z - sp.z).length() > 1.0 + Proj.body_r(e) or ep.y - sp.y > 10.5:
			continue
		if not _volley_take(key, e, R_MAX):
			continue
		if _strike(e, R_U, {"kb": 1.0, "stun": 0.25, "pstun": 0.16, "dir": Vector3.DOWN, "ranged": true}):
			hit = true
			_st("r_hits", 1)
			if int(stat.get("r_hit_ms", 0)) == 0:
				stat["r_hit_ms"] = Time.get_ticks_msec()
			TjFx.hit(ep, Vector3.DOWN, false, false)
	if stake and not hit:
		_stake_add(sp, Vector3.DOWN, false)


func _rain_big(g: Vector3) -> void:
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > R_BIG_R + Proj.body_r(e) or ep.y - g.y > 12.0:
			continue
		var alt_e := e.global_position.y - floor_y(e.global_position)
		var pinned := alt_e < PIN_GROUND
		if _strike(e, R_BIG_U, {"kb": 0.3 if pinned else 6.0, "stun": PIN_T if pinned else 0.5, "pstun": PIN_PSTUN if pinned else 0.35,
				"dir": Vector3.DOWN if pinned else (ep - g).normalized(), "ranged": true, "heavy": true}):
			_st("r_big", 1)
			if pinned:
				_pin_set(e, ep, Vector3.DOWN, Vector3(ep.x, floor_y(ep), ep.z), PIN_T, false)
	if g.y - floor_y(g) < 0.6:
		blast(g, 1.6, 0.45)
	TjFx.big_land(g, false)
	Combat.hitstop(0.05)
	_cam(0.3, 0.0, 0.2)


# ---------- 终结 九天落翎 ----------

func _fin_start() -> void:
	var c := player.center()
	var t := _nearest_foe(c, F_RANGE)
	var p: Vector3
	if t != null:
		p = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		p = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * F_AHEAD
	var g := Vector3(p.x, floor_y(p), p.z)
	_fin = {"g": g, "t": 0.0, "gen": _gen, "y0": player.global_position.y, "up": maxf(F_UP - alt(), 0.0)}
	var w := _wings()
	if w != null:
		w.call("set_open", 1.0, 2.3)
		w.call("flap", 1.2)
	_st("fin_start", 1)


func _fin_hit() -> void:
	if _fin.is_empty():
		_fin_start()
	var g: Vector3 = _fin["g"]
	Sfx.fin("tianyu_jianjue", F_PRE + F_DROP)
	var gs := TjFx.fin_form(g + Vector3.UP * F_SWORD_H, g, F_R, F_PRE, true)
	_st("fin_form", 1)
	if gs != null:
		Vfx.root.set_meta("tj0_fin_gs", weakref(gs))
	HeroFx.send(player, FX_FIN_FORM, g, Vector3.UP, F_PRE)
	_after(F_PRE, func() -> void:
		var gw: Variant = Vfx.root.get_meta("tj0_fin_gs") if Vfx.root.has_meta("tj0_fin_gs") else null
		var gn: Node3D = (gw as WeakRef).get_ref() as Node3D if gw is WeakRef else null
		TjFx.fin_slam(gn, g, F_R, F_DROP, true)
		HeroFx.send(player, FX_FIN_SLAM, g, Vector3.UP, F_R))
	_after(F_PRE + F_DROP, func() -> void: _fin_land(g))
	_cam(0.15, 4.0, 0.0)
	_st("fin_cast", 1)


func _fin_land(g: Vector3) -> void:
	var n := 0
	var tot := 0.0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > F_R + Proj.body_r(e) or ep.y - g.y > 7.0:
			continue
		var alt_e := e.global_position.y - floor_y(e.global_position)
		var pinned := alt_e < PIN_GROUND
		var d := ep - g
		d.y = 0.0
		var out := (d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD)
		if _strike(e, F_U, {"kb": 1.0 if pinned else 14.0, "stun": F_PIN if pinned else 1.0, "pstun": F_PPIN if pinned else 0.6,
				"heavy": true, "brk": true, "dir": Vector3.DOWN if pinned else (out + Vector3.UP * 0.4).normalized()}):
			n += 1
			tot += F_U
			if pinned:
				_pin_set(e, ep, Vector3.DOWN, Vector3(ep.x, floor_y(ep), ep.z), F_PIN, true)
	if g.y - floor_y(g) < 0.8:
		blast(g, 4.5, 1.4)
	# 巨剑碎成翎往外插一圈
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.2
		var sp := g + Vector3(cos(a), 0.0, sin(a)) * (F_R * 0.8)
		sp.y = floor_y(sp)
		TjFx.rain_drop(g + Vector3.UP * 4.0, sp, 0.28, true, false)
		var spp := sp
		var dd := (sp - g - Vector3.UP * 4.0).normalized()
		_after(0.28, func() -> void: _stake_add(spp, dd, true))
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	TjFx.manga(g + Vector3.UP * 1.5, 0.24, "九天落翎")
	_st("fin_land", 1)
	stat["fin_hits"] = n
	stat["fin_u"] = tot
	_fin = {}
	var w := _wings()
	if w != null:
		w.call("draw_sword", false)
		w.call("set_open", 0.0)
	finish_all()


# ---------- 剑翎飞行 / 命中 ----------

func _new_volley() -> int:
	_vkey += 1
	_volley[_vkey] = {}
	if _volley.size() > 24:
		var ks := _volley.keys()
		ks.sort()
		_volley.erase(ks[0])
	return _vkey


## 这一次出手还能不能再打这个人（一次出手一人最多 cap 下）
func _volley_take(key: int, e: Node3D, cap: int) -> bool:
	if not _volley.has(key):
		_volley[key] = {}
	var m: Dictionary = _volley[key]
	var id := e.get_instance_id()
	var n := int(m.get(id, 0))
	if n >= cap:
		return false
	m[id] = n + 1
	return true


func _volley_hit_nodes(key: int) -> Array:
	var out: Array = []
	if not _volley.has(key):
		return out
	for e: Node3D in _foes():
		if int((_volley[key] as Dictionary).get(e.get_instance_id(), 0)) > 0:
			out.append(e)
	return out


## 这根翎追谁：方向 dk 前方 40° 锥里离得最近的那个
func _home_for(dk: Vector3, from: Vector3, homes: Array) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for e: Variant in homes:
		if not (e is Node3D) or not Proj.alive(e):
			continue
		var v := Proj.aim_of(e) - from
		var dist := v.length()
		if dist < 0.5 or dk.dot(v / dist) < cos(deg_to_rad(40.0)):
			continue
		if dist < bd:
			bd = dist
			best = e
	return best


## 射出一根剑翎：o 起点、d 方向；opt 见下（u 单位 / speed / range / w 半粗 / kb / stun / pstun / heavy 能钉 / back 身后探多远 / pierce 穿透 /
## bonus 钉着的人 +30% / key + cap 一次出手一人最多几下 / aw / vis 画面种类 / len 翎长 / ring 每几米一圈破空 / scar 尾迹 / home + turn 追踪 / tag）
func _shoot(o: Vector3, d: Vector3, opt: Dictionary) -> void:
	var dn := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	var dart := opt.duplicate()
	dart["p"] = o
	dart["d"] = dn
	dart["o"] = o
	dart["left"] = float(opt.get("range", 30.0))
	dart["hits"] = []
	dart["gen"] = _gen
	dart["ring_at"] = float(opt.get("ring", 0.0))
	dart["trav"] = 0.0
	dart["at"] = Time.get_ticks_msec()
	var h: Variant = opt.get("home")
	dart["home"] = weakref(h) if h is Node3D and is_instance_valid(h) else null
	var node: Node3D = TjDart.make(int(opt.get("vis", 0)), bool(opt.get("aw", false)), float(opt.get("len", 1.1)), false)
	if node != null:
		node.call("place", o, dn)
	dart["node"] = weakref(node) if node != null else null
	_darts.append(dart)


func _tick_darts(cdt: float) -> void:
	if _darts.is_empty():
		return
	var foes := _foes()
	for k in range(_darts.size() - 1, -1, -1):
		var dt_: Dictionary = _darts[k]
		var node: Node3D = (dt_["node"] as WeakRef).get_ref() as Node3D if dt_["node"] is WeakRef else null
		if int(dt_["gen"]) != _gen:
			_dart_end(k, dt_, node, false, Vector3.INF)
			continue
		var p0: Vector3 = dt_["p"]
		var d: Vector3 = dt_["d"]
		# 追踪（千翎）
		var hw: Variant = dt_.get("home")
		if hw is WeakRef:
			var hn: Node3D = (hw as WeakRef).get_ref() as Node3D
			if hn != null and Proj.alive(hn):
				var want := (Proj.aim_of(hn) - p0).normalized()
				var ang := d.angle_to(want)
				if ang > 1e-3 and ang < 1.7:
					var axv := d.cross(want)
					if axv.length_squared() > 1e-8:
						d = d.rotated(axv.normalized(), minf(ang, float(dt_.get("turn", 0.0)) * cdt)).normalized()
						dt_["d"] = d
		var step := minf(float(dt_["speed"]) * cdt, float(dt_["left"]))
		var p1 := p0 + d * step
		# 碰人：这一帧走过的线段离瞄准点多近
		var w := float(dt_["w"])
		var best: Node3D = null
		var best_s := INF
		for e: Node3D in foes:
			if (dt_["hits"] as Array).has(e):
				continue
			var ec := Proj.aim_of(e)
			var s := clampf((ec - p0).dot(d), 0.0, step)
			var q := p0 + d * s
			if q.distance_to(ec) <= w + BODY_R + Proj.body_r(e):
				if bool(dt_.get("pierce", false)):
					(dt_["hits"] as Array).append(e)
					_dart_hit(dt_, e)
				elif s < best_s:
					best_s = s
					best = e
		if best != null:
			(dt_["hits"] as Array).append(best)
			var hp := p0 + d * best_s
			dt_["p"] = hp
			if node != null:
				node.call("place", hp, d)
			_dart_hit(dt_, best)
			_dart_end(k, dt_, node, false, Vector3.INF)
			continue
		# 碰地 / 碰墙
		var wall := _solid(p0, p1)
		if wall != Vector3.INF:
			dt_["p"] = wall
			if node != null:
				node.call("place", wall, d)
			_dart_end(k, dt_, node, true, wall)
			continue
		var gy := floor_y(p1)
		if p1.y <= gy + 0.05:
			var gp := Vector3(p1.x, gy, p1.z)
			if node != null:
				node.call("place", gp, d)
			_dart_end(k, dt_, node, true, gp)
			continue
		dt_["p"] = p1
		dt_["left"] = float(dt_["left"]) - step
		dt_["trav"] = float(dt_["trav"]) + step
		if node != null:
			node.call("place", p1, d)
		# 沿路每几米一圈破空（Z / 蓄射）
		var rg := float(dt_.get("ring", 0.0))
		if rg > 0.0 and float(dt_["trav"]) >= float(dt_["ring_at"]):
			dt_["ring_at"] = float(dt_["ring_at"]) + rg * (1.8 if Vfx.lite else 1.0)
			TjFx.air_split(p1, d, 1.5 if str(dt_.get("tag", "")) == "z" else 2.0, bool(dt_.get("aw", false)), str(dt_.get("tag", "")) != "z")
		if float(dt_["left"]) <= 0.01:
			# 飞满射程：往下落、插在正下方的地上（离地太高就只收掉）
			var below := Vector3(p1.x, floor_y(p1), p1.z)
			_dart_end(k, dt_, node, p1.y - below.y < 22.0, below)


## 翎收掉：stake = 在 at 插一根羽桩
func _dart_end(k: int, dt_: Dictionary, node: Node3D, stake: bool, at: Vector3) -> void:
	_darts.remove_at(k)
	if bool(dt_.get("scar", false)):
		var sa: Vector3 = dt_["o"]
		var sb: Vector3 = dt_["p"]
		var saw := bool(dt_.get("aw", false))
		TjFx.later(0.0, func() -> void: _scar_fx(sa, sb, saw))
	if node != null and is_instance_valid(node):
		node.call("finish", false)
	if stake and at != Vector3.INF and int(dt_["gen"]) == _gen:
		_stake_add(at, dt_["d"] as Vector3, bool(dt_.get("aw", false)))
		TjFx.thunk(at, dt_["d"] as Vector3, bool(dt_.get("aw", false)))
		_st("miss_" + str(dt_.get("tag", "")), 1)


## 贯日长翎飞过的那条线：一线紫芒停一拍再淡（20 米）
static func _scar_fx(a: Vector3, b: Vector3, aw: bool) -> void:
	if not TjFx.ok() or a.distance_to(b) < 1.0:
		return
	var p := TjFx.tri(aw)
	var L := minf(a.distance_to(b), 20.0)
	var bb := a + (b - a).normalized() * L
	var k := 1.0 if aw else 0.6
	Vfx._stroke(a, bb, p[2], 0.42 * k, 0.22 * k, 0.3)
	Vfx._stroke(a, bb, p[1], 0.2 * k, 0.26 * k, 0.3)
	Vfx._stroke(a, bb, p[0], 0.07, 0.2 * k, 0.26)


func _dart_hit(dt_: Dictionary, e: Node3D) -> void:
	if not Proj.alive(e):
		return
	if not _volley_take(int(dt_.get("key", 0)), e, int(dt_.get("cap", 1))):
		return
	var d: Vector3 = dt_["d"]
	var ep := Proj.aim_of(e)
	var aw := bool(dt_.get("aw", false))
	# 钉身加成只认「射出这根翎之前就钉着」的（第三段自己那根钉上的，同一把里的另两根不算）
	var pinned_now := pinned(e) and int(((_pins[e.get_instance_id()]) as Dictionary).get("at", 0)) < int(dt_.get("at", 0))
	var u := float(dt_["u"]) * (PIN_BONUS if bool(dt_.get("bonus", false)) and pinned_now else 1.0)
	var back := Vector3.INF
	if bool(dt_.get("heavy", false)):
		back = _pin_back(e, d, float(dt_.get("back", Z_BACK)))
	var info := {"ranged": true, "dir": d}
	if back != Vector3.INF:
		info["kb"] = 0.3
		info["stun"] = PIN_T
		info["pstun"] = PIN_PSTUN
		info["heavy"] = false
	else:
		info["kb"] = float(dt_.get("kb", 2.0))
		info["stun"] = float(dt_.get("stun", 0.3))
		info["pstun"] = float(dt_.get("pstun", 0.2))
		info["heavy"] = false
	if _strike(e, u, info):
		var tag := str(dt_.get("tag", ""))
		_st(tag + "_hits", 1)
		stat[tag + "_last_u"] = u
		if pinned_now and bool(dt_.get("bonus", false)):
			_st("pin_bonus_hits", 1)
		TjFx.hit(ep, d, aw, bool(dt_.get("heavy", false)))
		if back != Vector3.INF:
			_pin_set(e, ep, d, back, PIN_T, aw)
			Combat.hitstop(0.06)
			_cam(0.25, 0.0, 0.2)
		elif bool(dt_.get("heavy", false)) and (tag == "z" or tag == "az" or tag == "cs"):
			Combat.hitstop(0.04)
			_cam(0.18, 0.0, 0.0)
			_st("push", 1)


## 身后有没有东西：贴地（离地 < 1.2）→ 地面那一点；身后 back 米碰到实心 → 碰到的那一点；都没有 → INF
func _pin_back(e: Node3D, d: Vector3, back: float) -> Vector3:
	var ep := Proj.aim_of(e)
	var feet := e.global_position
	var gy := floor_y(feet)
	if feet.y - gy < PIN_GROUND:
		return Vector3(ep.x, gy, ep.z)
	var to := ep + d * back
	var hit := _solid(ep + d * 0.4, to, e)
	if hit != Vector3.INF:
		return hit
	if to.y <= floor_y(to) + 0.05:
		return Vector3(to.x, floor_y(to), to.z)
	return Vector3.INF


## 线段 a → b 碰到的实心（新图的方块盒子 / 物理静态体）；没有返回 INF
func _solid(a: Vector3, b: Vector3, skip: Node3D = null) -> Vector3:
	var s: Vector3 = player.solid_hit(a, b, 0.4)
	if s != Vector3.INF:
		return s
	if not player.is_inside_tree():
		return Vector3.INF
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return Vector3.INF
	var ex: Array[RID] = [player.get_rid()]
	if skip is CollisionObject3D:
		ex.append((skip as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(a, b, 1, ex)
	var r := space.intersect_ray(q)
	if r.is_empty():
		return Vector3.INF
	var col: Variant = r.get("collider")
	if col is StaticBody3D or col is GridMap or col is CSGShape3D:
		return r["position"] as Vector3
	return Vector3.INF


func pinned(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	var m: Variant = _pins.get(e.get_instance_id())
	return m is Dictionary and float((m as Dictionary)["t"]) > 0.0


func pin_left(e: Node3D) -> float:
	if e == null or not is_instance_valid(e):
		return 0.0
	var m: Variant = _pins.get(e.get_instance_id())
	return float((m as Dictionary)["t"]) if m is Dictionary else 0.0


func _pin_set(e: Node3D, at: Vector3, d: Vector3, back: Vector3, dur: float, aw: bool) -> void:
	_pins[e.get_instance_id()] = {"t": dur, "wr": weakref(e), "at": Time.get_ticks_msec()}
	TjFx.pin(e, at, d, back, dur, aw)
	HeroFx.send(player, FX_PIN, at, d, dur * 100.0 + (1000.0 if aw else 0.0))
	_st("pins", 1)
	stat["pin_t"] = dur
	Sfx.play("punch_heavy", -6.0, 1.3)
	Sfx.play("rock_break", -10.0, 1.2)


# ---------- 羽桩 ----------

func _stake_add(at: Vector3, d: Vector3, aw: bool) -> void:
	var n := TjFx.stake(at, d, aw, STAKE_LIFE)
	_stakes.append([weakref(n) if n != null else null, at, STAKE_LIFE])
	HeroFx.send(player, FX_STAKE, at, d, 1000.0 if aw else 0.0)
	while _stakes.size() > STAKE_MAX:
		var old: Array = _stakes.pop_front()
		var on: Node3D = (old[0] as WeakRef).get_ref() as Node3D if old[0] is WeakRef else null
		if on != null and is_instance_valid(on):
			on.queue_free()
		HeroFx.send(player, FX_PICK, old[1] as Vector3, Vector3.UP, 1.0)
	_st("stakes", 1)


func stakes_n() -> int:
	return _stakes.size()


func _tick_stakes(cdt: float) -> void:
	var feet := player.global_position
	for k in range(_stakes.size() - 1, -1, -1):
		var sk: Array = _stakes[k]
		sk[2] = float(sk[2]) - cdt
		var sp: Vector3 = sk[1]
		var node: Node3D = (sk[0] as WeakRef).get_ref() as Node3D if sk[0] is WeakRef else null
		if float(sk[2]) <= 0.0:
			_stakes.remove_at(k)
			continue
		if Vector2(feet.x - sp.x, feet.z - sp.z).length() <= PICK_R and feet.y - sp.y <= PICK_H and feet.y - sp.y >= -1.0:
			_stakes.remove_at(k)
			_gain(1.0)
			if node != null:
				TjFx.stake_pick(node, weakref(player), _look_aw())
			HeroFx.send(player, FX_PICK, sp, (player.center() - sp).normalized(), 0.0)
			_st("picks", 1)


# ---------- 3C：凌空瞄准 ----------

func drive_move(dt: float, want: Vector3) -> Variant:
	if _hover <= 0.0 or not _fruit_on() or player.st != Player.St.AIR or player.dead:
		return null
	var v := Vector3(want.x * Q_MOVE_K, want.y * Q_VERT_K, want.z * Q_MOVE_K)
	if _rise_t > 0.0:
		_rise_t = maxf(_rise_t - dt, 0.0)
		v.y = Q_RISE / Q_RISE_T
	return v


func jump_press() -> bool:
	if _hover <= 0.0 or not _fruit_on() or player.st != Player.St.AIR or player.dead or _locked():
		return false
	if not _hover_aw:
		if ammo < 1.0:
			_deny_ammo()
			return true
		_spend(1.0)
	_rise_t = Q_RISE_T
	var w := _wings()
	if w != null:
		w.call("flap", 1.2)
	TjFx.flap(player.center(), _look_aw())
	TjFx.gust(player.center(), 1.4, _look_aw())
	Sfx.play("elem_wing", -8.0, 1.06)
	_st("rise", 1)
	return true


func blink_press() -> bool:
	if _hover > 0.0:
		_hover_end("blink")      # 闪现 = 提前退出悬停，闪现照常
	return false


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _fin.is_empty():
		# 终结：往后拉、抬高、视角往上歪 —— 目标上空那把 7 米巨剑整个进画面（砸下那一刻回正）
		if float(_fin.get("t", 0.0)) < F_PRE + 0.3:
			return {"dist": 1.85, "height": 2.2, "pitch": 0.3, "fov": 6.0, "lag": 0.2, "rate": 3.5}
		return {"dist": 1.6, "height": 1.2, "lag": 0.2, "fov": 4.0, "rate": 6.0}
	if _hover > 0.0:
		return {"side": 1.1, "height": 0.4, "dist": 0.7 if _hover_aw else 0.62, "fov": -6.0, "lag": 0.08, "rate": 6.0}
	return {}


func btn_text(id: String) -> String:
	if not _fruit_on():
		return ""
	match id:
		"attack":
			return "射" if ammo >= 1.0 else ""
		"move":
			return "振" if _hover > 0.0 else ""
	return ""


func btn_act(id: String) -> String:
	if id == "move" and _fruit_on() and _hover > 0.0:
		return "jump"
	return ""


func touch_text(i: int) -> String:
	if i == 2 and _hover > 0.0:
		return "落"
	return super.touch_text(i)


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and _hover > 0.0 else 0


## 悬停中：挨打击退减半（翼稳）；破防 / 重击打断悬停（掉下来）
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if _hover <= 0.0:
		return {}
	if bool(info.get("heavy", false)) or bool(info.get("brk", false)):
		_hover_end("break")
		return {}
	var one := info.duplicate()
	one["kb"] = float(one.get("kb", 6.0)) * Q_KB_K
	return {"info": one}


## 准星打到哪：镜头过屏幕正中的射线，60 米内离射线最近（≈ 2° 锥里）的敌人的瞄准点；没有就射线 60 米处 / 碰地处
func aim_point() -> Vector3:
	_aim_lock = null
	var vp := player.get_viewport()
	var c3 := vp.get_camera_3d() if vp != null else null
	if c3 == null:
		return player.center() + player.air._fwd() * 40.0
	var sc := vp.get_visible_rect().size * 0.5
	var o := c3.project_ray_origin(sc)
	var d := c3.project_ray_normal(sc)
	var best: Node3D = null
	var bd := INF
	for e: Node3D in _foes():
		var v := Proj.aim_of(e) - o
		var along := v.dot(d)
		if along < 2.0 or along > 60.0:
			continue
		var off := (v - d * along).length()
		if off <= 0.7 + along * 0.025 + Proj.body_r(e) and along < bd:
			bd = along
			best = e
	if best != null:
		_aim_lock = best
		return Proj.aim_of(best)
	var p := o + d * 60.0
	if d.y < -0.02:
		var s := 2.0
		while s < 60.0:
			var q := o + d * s
			if q.y <= floor_y(q):
				return q
			s += 2.0
	return p


## 朝哪射：悬停 = 准星；有目标 = 目标的瞄准点；没目标 = 镜头正前（带俯仰）
func _aim_at(from: Vector3, t: Node3D) -> Vector3:
	if _hover > 0.0:
		return aim_point()
	if t != null and Proj.alive(t):
		return Proj.aim_of(t)
	var cf := -player.cam.global_basis.z if player.cam != null else player.air._fwd()
	return from + cf.normalized() * 30.0


func _aim_dir(from: Vector3, t: Node3D) -> Vector3:
	var to := _aim_at(from, t)
	var d := to - from
	return d.normalized() if d.length_squared() > 0.01 else player.air._fwd()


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
	_tick_darts(cdt)
	_tick_stakes(cdt)
	# 钉身计时
	for key: Variant in _pins.keys():
		var m: Dictionary = _pins[key]
		m["t"] = float(m["t"]) - cdt
		var pe: Variant = (m["wr"] as WeakRef).get_ref()
		if float(m["t"]) <= 0.0 or pe == null or not is_instance_valid(pe):
			_pins.erase(key)
	# 剑翎：停手 0.6 秒后回（贴地 ×2）；天翼悬停中每秒回 1 根；凌空每秒耗 1.5 根
	_spend_t += cdt
	if _hover > 0.0:
		if _hover_aw:
			_gain(AQ_REGEN * cdt)
		else:
			ammo = maxf(ammo - Q_DRAIN * cdt, 0.0)
			_ammo_sync()
	elif _spend_t >= REGEN_WAIT and ammo < float(AMMO_MAX):
		_gain(REGEN * (REGEN_GROUND_K if alt() < GROUND_H else 1.0) * cdt)
	_ammo_net(dt)
	# 悬停
	if _hover > 0.0:
		_hover -= cdt
		if player.st != Player.St.AIR or player.dead or player.is_downed():
			_hover_end("land")
		elif _hover <= 0.0:
			_hover = 0.001
			_hover_end("time")
		elif not _hover_aw and ammo <= 0.0:
			_hover_end("ammo")
		else:
			# 人永远面朝准星方向
			player.air.face_yaw = player.cam.yaw
			player.air.has_face = true
			var ap := aim_point()
			if _aim != null and is_instance_valid(_aim):
				_aim.call("set_lock", _aim_lock != null)
			stat["aim_p"] = ap
	# 终结：飞上 10 米
	if not _fin.is_empty():
		_fin["t"] = float(_fin["t"]) + cdt
		var air := player.air
		if int(_fin["gen"]) != _gen or air.move_id != "tj0_ar" or air.state != air.A.ATTACK:
			_fin = {} if int(_fin["gen"]) != _gen else _fin
		elif float(_fin["t"]) < F_RISE_T:
			air.drive_vel = Vector3.UP * (float(_fin["up"]) / F_RISE_T)
		else:
			air.drive_vel = Vector3.ZERO


## 翼上翎数变了：远端跟着（一秒最多发 6 次）
func _ammo_net(dt: float) -> void:
	_ammo_send_t = maxf(_ammo_send_t - dt, 0.0)
	var n := ammo_n()
	if n != _ammo_sent and _ammo_send_t <= 0.0:
		_ammo_sent = n
		_ammo_send_t = 0.16
		HeroFx.send(player, FX_AMMO, player.center(), Vector3.UP, float(n))


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_all()
	ammo = float(AMMO_MAX)
	_spend_t = 9.0
	_ammo_sent = -1
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	_ammo_sync()


func on_fruit_end() -> void:
	_hover_end("end")
	_clear_all()
	if _aim != null and is_instance_valid(_aim):
		_aim.queue_free()
	_aim = null
	Look.detach_half(player.hero, 0.3)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


func _clear_all() -> void:
	for dt_: Dictionary in _darts:
		var node: Variant = (dt_["node"] as WeakRef).get_ref() if dt_["node"] is WeakRef else null
		if node != null and is_instance_valid(node):
			(node as Node).call("finish", false)
	_darts.clear()
	for sk: Array in _stakes:
		var on: Variant = (sk[0] as WeakRef).get_ref() if sk[0] is WeakRef else null
		if on != null and is_instance_valid(on):
			(on as Node).queue_free()
	_stakes.clear()
	_evs.clear()
	_pins.clear()
	_volley.clear()
	_fin = {}
	_hover = 0.0
	_rise_t = 0.0
	_r_center = Vector3.INF


static func _end_fx(c: Vector3) -> void:
	if TjFx.ok():
		TjFx.ring(c - Vector3.UP * 0.4, Vector3.UP, 1.2, 2.6, 0.3, false, 0.5)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _wings() -> Node3D:
	return TjWings.of(player.hero) if player != null and player.hero != null else null


## 胸口（E / Z / R 的出手点）
func _chest() -> Vector3:
	return player.center() + Vector3.UP * 0.3


## M1 的出手点：左 / 右翼根上方
func _muzzle(side: int) -> Vector3:
	var f := player.air._fwd() as Vector3
	var s := f.cross(Vector3.UP)
	s = s.normalized() if s.length_squared() > 1e-4 else Vector3.RIGHT
	return player.center() + Vector3.UP * 0.45 + s * (0.45 if side == 1 else -0.45) + f * 0.3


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


## 打一下：伤害按单位（熟练倍率 _hit_one 里乘）；返回打中没有
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": "", "dir": d, "ranged": bool(opt.get("ranged", false))}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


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
		FX_SHOT:
			var seg := int(v / 10.0)
			var n := int(round(v - 10.0 * float(seg)))
			_remote_shot(pos, dir, n, seg, aw)
		FX_FAN:
			var wave := int(v / 100.0)
			var n2 := int(round(v - 100.0 * float(wave)))
			_remote_fan(pos, dir, n2, aw)
		FX_SPIKE:
			var big := v >= 500.0
			var rng := v - (500.0 if big else 0.0)
			_remote_spike(pos, dir, rng, big)
		FX_PIN:
			var dur := v / 100.0
			var who := _node_near(pos, 2.5)
			var gy := TjFx.floor_at(pos)
			var back := Vector3(pos.x, gy, pos.z) if pos.y - gy < 2.6 else pos + dir * 2.0
			TjFx.pin(who, pos, dir, back, dur, aw)
		FX_STAKE:
			TjFx.stake(pos, dir, aw, STAKE_LIFE + 0.2, true)
		FX_PICK:
			var st := TjFx.stake_near(pos, 1.2)
			if st != null:
				if v >= 1.0:
					st.queue_free()
				else:
					TjFx.stake_pick(st, weakref(_node_near(pos + dir * 2.0, 3.5)), aw)
		FX_RAIN_WARN:
			TjFx.warn(pos, v, 0.45 + R_WARN, aw)
		FX_RAIN:
			_remote_rain(pos, int(v), aw)
		FX_GUST:
			TjFx.gust(pos, v, aw)
		FX_AWK:
			TjFx.awk_burst(pos, v, true)
		FX_FIN_FORM:
			var gs := TjFx.fin_form(pos + Vector3.UP * F_SWORD_H, pos, F_R, v, true)
			if gs != null and Vfx.root != null:
				Vfx.root.set_meta("tj0_fin_gs_r", weakref(gs))
		FX_FIN_SLAM:
			var gw: Variant = Vfx.root.get_meta("tj0_fin_gs_r") if Vfx.root != null and Vfx.root.has_meta("tj0_fin_gs_r") else null
			var gn: Node3D = (gw as WeakRef).get_ref() as Node3D if gw is WeakRef else null
			TjFx.fin_slam(gn, pos, v, F_DROP, true)
		FX_AMMO:
			var wn := _wings_near(pos, 3.0)
			if wn != null:
				wn.call("set_ammo", int(round(v)))


static func _remote_shot(pos: Vector3, dir: Vector3, n: int, seg: int, aw: bool) -> void:
	if not TjFx.ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	if seg == 9:
		var ln: Node3D = TjDart.make(3, aw, 2.5, true)
		if ln != null:
			ln.call("fly", pos, d, CS_SPEED, CS_RANGE)
		TjFx.shot_flash(pos, d, aw, 3, true)
		for k in 5:
			var dist := 6.0 * float(k + 1)
			var at := pos + d * dist
			TjFx.later(dist / CS_SPEED, func() -> void: TjFx.air_split(at, d, 2.0, aw, true))
		return
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var base := mini(n, 3)
	for k in n:
		var o := pos
		var dk := d
		if k < base:
			o += side * (float(k) - float(base - 1) * 0.5) * M1_SPREAD
		else:
			dk = d.rotated(Vector3.UP, deg_to_rad(6.0) * (1.0 if k == base else -1.0))
		var f: Node3D = TjDart.make(0, aw, 1.15 if seg < 2 else 1.35, true)
		if f != null:
			f.call("fly", o, dk, M1_SPEED, M1_RANGE)
	TjFx.shot_flash(pos, d, aw, n, seg == 2)


static func _remote_fan(pos: Vector3, dir: Vector3, n: int, aw: bool) -> void:
	if not TjFx.ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var ax := d.cross(up).cross(d).normalized()
	var home: Node3D = null
	if aw and Vfx.root != null:
		home = Vfx.root.get_tree().get_first_node_in_group("player") as Node3D
	for k in n:
		var a := float(E_ANG[k]) if not aw and k < E_ANG.size() else lerpf(-AE_HALF, AE_HALF, float(k) / float(maxi(n - 1, 1)))
		var dk := d.rotated(ax, deg_to_rad(a))
		var f: Node3D = TjDart.make(0, aw, 1.2, true)
		if f != null:
			f.call("fly", pos + dk * 0.5, dk, AE_SPEED if aw else E_SPEED, AE_RANGE if aw else E_RANGE, home, AE_TURN if aw else 0.0)
	_fan_fx(pos, d, aw, n)


static func _remote_spike(pos: Vector3, dir: Vector3, rng: float, big: bool) -> void:
	if not TjFx.ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var f: Node3D = TjDart.make(3 if big else 2, big, 6.0 if big else 3.0, true)
	if f != null:
		f.call("fly", pos, d, Z_SPEED, rng)
	TjFx.shot_flash(pos, d, big, 2, true)
	var k := 1
	while float(k) * Z_RING < rng:
		var dist := float(k) * Z_RING * (1.8 if Vfx.lite else 1.0)
		if dist >= rng:
			break
		var at := pos + d * dist
		TjFx.later(dist / Z_SPEED, func() -> void: TjFx.air_split(at, d, 2.0 if big else 1.5, big, big))
		k += 1
	if big:
		TjFx.later(rng / Z_SPEED, func() -> void: _scar_fx(pos, pos + d * rng, true))
	else:
		TjFx.later(minf(rng, 14.0) / Z_SPEED, func() -> void: _scar_fx(pos, pos + d * minf(rng, 14.0), false))


static func _remote_rain(g: Vector3, n: int, aw: bool) -> void:
	if not TjFx.ok():
		return
	for k in n:
		var a := randf() * TAU
		var r := sqrt(randf()) * (R_R - 0.4)
		var sp := g + Vector3(cos(a), 0.0, sin(a)) * r
		sp.y = TjFx.floor_at(sp)
		var land_t := R_WARN - 0.45 + R_SPAN * float(k) / float(maxi(n, 1))
		TjFx.rain_drop(sp + Vector3(randf_range(-1.2, 1.2), 11.0, randf_range(-1.2, 1.2)), sp, R_FALL, aw, false, maxf(land_t - R_FALL, 0.0))
	TjFx.rain_drop(g + Vector3.UP * 13.0, g, R_FALL + 0.05, aw, true, maxf(R_WARN - 0.45 + R_SPAN + 0.08 - R_FALL - 0.05, 0.0))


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


## 远端：离 pos 最近的一副剑翎翅膀（联机木偶身上的）
static func _wings_near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(TjWings.GROUP):
		var w := n as Node3D
		if w == null or not is_instance_valid(w) or bool(w.get("_dying")):
			continue
		var d := w.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = w
	return best


## 预热：剑翎 / 短剑 / 剑穗 / 巨剑 / 环 + 针芒 / 新月 / 气浪弧（hero_fx.warm 按号段自动调）
static func warm_nodes() -> Array:
	return TjFx.warm_nodes()
