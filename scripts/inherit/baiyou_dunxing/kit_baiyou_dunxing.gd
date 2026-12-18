extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「白幽遁形」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/baiyou_dunxing/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 BaiyouDunxingKit），air_melee._layer_moves = def_baiyou_dunxing.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里算判定、放画面、发联机画面；后续的几抓 / 吞魂四吸 / 终结三现身在 _tick 里按时间排。
##
## 核心「遁形」（隐身）：_st_t 秒（Z / 觉醒 Q / 觉醒 R 进），觉醒 Z 的雾里一直算隐身（出手后 AZ_RE 秒重新隐去）。隐身中：
##   · net_bits 带 STEALTH_FLAG（第 18 位：对面 4.5 米外淡没、名牌藏起、自动锁定 / 镜头锁定 / 小地图跳过）+ FORM_FLAG（第 17 位：远端 look 画脚下雾、雾缕拉长）
##   · 自己半透明（ghost_alpha(player.visual, 0.35)）、四角冷色暗角 + 正中倒计时、cam_req 收窄 / 飘一点、move_k ×1.25
##   · 破隐身：出手（第一抓 / 吞魂第一吸 / 英雄 M1 打中）、挨打（hurt_hook）、到时；Z 隐身中再按 = 提前现身
## 幽袭：隐身中出手的第一下 +AMB_U、惊魂（stun 0.8 / 真人 pstun 0.5）。背袭：幽步后 BACK_T 秒内的幽爪第一下 +BACK_U、破架。
## 野怪：进隐身时 MOB_R 米内的怪改追雾影（raid_mob.decoy），雾影散了自己回来找你。AI 修士不受影响。
## 延时的东西一律认 _gen（吃 / 结束 +1）。号段 1480~1509。故意不写 class_name。

const Def := preload("res://scripts/inherit/baiyou_dunxing/def_baiyou_dunxing.gd")
const Look := preload("res://scripts/inherit/baiyou_dunxing/look_baiyou_dunxing.gd")
const BdFx := preload("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")
const BdDecoy := preload("res://scripts/inherit/baiyou_dunxing/bd_decoy.gd")
const BdBody := preload("res://scripts/inherit/baiyou_dunxing/bd_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1480
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_MIST := FX0 + 2      # 雾遁 / 千雾：pos 中心，roll = 半径 + 100 × 秒数（0 = 只炸一下）+ 1000 × 觉醒
const FX_DECOY := FX0 + 3     # 雾影：pos 脚底，dir = 朝向，roll = 秒数 + 1000 × 觉醒（远端拷他木偶的模型站着，进对面的索敌）
const FX_STEP := FX0 + 4      # 幽步：pos 起点，dir = 落点 − 起点，roll 1000 = 觉醒
const FX_CLAW := FX0 + 5      # 一抓：pos，dir 方向，roll = 幽袭 1 / 0 + 1000 × 觉醒
const FX_EYES := FX0 + 6      # 出手前鬼火一亮：pos 人中心，dir 朝向（隐身中出手前发：对面提前看到两点鬼火）
const FX_DEVOUR := FX0 + 7    # 吞魂：pos 目标，dir = 我 − 目标，roll = 秒数 + 10 × 大（觉醒 R 最后一口）+ 1000 × 觉醒
const FX_VANISH := FX0 + 8    # 觉醒 R 完全隐去：pos 人，roll = 秒数（远端把他的木偶整个藏起来这么久，近身也看不见）
const FX_APPEAR := FX0 + 9    # 觉醒 R 现身：pos，dir = 朝向，roll 1000 = 觉醒
const FX_REVEAL := FX0 + 10   # 幽袭现形：pos 人中心，dir = 出手方向，roll 1000 = 觉醒（雾横着炸开 + 立着的大波动 + 鬼火一闪）

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.18
const E_N := 3
const E_GAP := 0.12
const E_RANGE := 7.0
const E_REACH := 2.3          # 每一抓的判定：身前 1.4 米处半径 2.3
const AMB_U := 0.25           # 幽袭
const AMB_STUN := 0.8
const AMB_PSTUN := 0.5
const BACK_U := 0.2           # 背袭
const BACK_T := 1.0
const AE_U := 0.2
const AE_N := 5
const AE_GAP := 0.11
const AE_RANGE := 9.0
const AE_AMB_U := 0.3
const Z_U := 0.2
const Z_R := 4.0
const ST_DUR := 3.0           # 隐身秒数
const DECOY_LIFE := 3.0
const MOB_R := 25.0           # 多远的野怪改追雾影
const AZ_U := 0.2
const AZ_R := 8.0
const AZ_DUR := 4.0
const AZ_RE := 0.6            # 千雾里出手后多久重新隐去
const Q_RANGE := 14.0
const Q_BACK := 2.2
const Q_FWD := 10.0
const AQ_N := 3
const AQ_RING := 2.6
const AQ_ST := 1.0
const R_U := 0.2
const R_N := 4
const R_REACH := 3.5
const R_DUR := 1.2
const R_HEAL := 0.4
const R_HEAL_PVP := 0.2
const R_MISS := 0.5            # 抓空：判定后 R_MISS - 0.2 秒收招
const AR_VANISH := 0.8
const AR_U := 0.3
const AR_N := 3
const AR_GAP := 0.25
const AR_FIN_U := 0.9
const AR_FIN_R := 4.0
const AR_FIN_AT := 1.6
const AR_HEAL := 0.3
const U2HP := 10.0            # 回血换算：1 单位伤害 ≈ 气血条（百分制）10 点
const MOVE_K := 1.25
const SELF_A := 0.35          # 隐身中自己多实
const VANISH_A := 0.12        # 觉醒 R 完全隐去时自己多实

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位）
const U := [[E_U * E_N, AE_U * AE_N], [Z_U, AZ_U], [0.0, 0.0], [R_U * R_N, AR_U * AR_N + AR_FIN_U]]

var _st_t := 0.0              # 隐身还剩几秒
var _st_src := ""             # 谁开的（z / aq / ar）
var _field := {}              # 千雾：{c, t, re}
var _vanish_t := 0.0          # 觉醒 R 完全隐去
var _hid := false             # 上一帧算不算隐身（边沿）
var _ghost_k := 1.0           # 自己现在多实
var _ghost_tick := 0.0
var _amb_armed := false       # 这一招的第一下带幽袭
var _back_t := 0.0            # 幽步后背袭窗口
var _back_armed := false
var _claws: Array = []        # [剩几秒, 第几抓, 觉醒, 招式 id, gen]
var _devour := {}             # 吞魂：{tgt, t, n, aw, amb, dealt, gen, pvp}
var _miss_t := -1.0           # 吞魂抓空：多久后收招
var _fin := {}                # 觉醒 R
var _decoys: Array = []
var _vig: CanvasLayer = null
var _vig_rect: TextureRect = null
var _vig_lbl: Label = null
var _vig_k := 0.0
var _ev_cb: Callable
var healed := 0.0             # 自检：吞魂回了多少血（气血条点数）


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 隐身 ----------

func stealthed() -> bool:
	if not _fruit_on():
		return false
	if _st_t > 0.0 or _vanish_t > 0.0:
		return true
	return _in_field() and float(_field.get("re", 0.0)) <= 0.0


func _in_field() -> bool:
	if _field.is_empty() or float(_field["t"]) <= 0.0:
		return false
	var c: Vector3 = _field["c"]
	var p := player.global_position
	return Vector2(p.x - c.x, p.z - c.z).length() <= AZ_R and absf(p.y - c.y) < 6.0


func _enter_stealth(sec: float, src: String) -> void:
	_st_t = maxf(_st_t, sec)
	_st_src = src
	_st("stealth_" + src)


## 现身（why：strike 出手 · hurt 挨打 · time 到时 · press 再按 Z · end 传承结束）。千雾里：出手 / 挨打后 AZ_RE 秒重新隐去
func reveal(why: String) -> void:
	var was := stealthed()
	_st_t = 0.0
	_vanish_t = 0.0
	if not _field.is_empty():
		_field["re"] = AZ_RE
	if was:
		_st("reveal_" + why)
		var amb := why == "strike"
		var f := BdFx.facing_of(player)
		BdFx.reveal(player.center(), f, _look_aw(), amb)
		if amb:
			HeroFx.send(player, FX_REVEAL, player.center(), f, 1000.0 if _look_aw() else 0.0)
			player.cam.add_trauma(0.15)
		var b := _body()
		if b != null:
			b.call("pulse_line", 1.2 if amb else 0.5)


func net_bits() -> int:
	return (STEALTH_FLAG | FORM_FLAG) if stealthed() else 0


func move_k() -> float:
	return MOVE_K if stealthed() else 1.0


## 软镜头：隐身中收窄视野、取景中心慢半拍飘一点、略抬高（进出都平滑，不切）
func cam_req() -> Dictionary:
	if stealthed():
		return {"fov": -6.0, "lag": 0.2, "height": 0.2, "rate": 4.0}
	return {}


## Z 隐身中写「现」（再按一下提前现身）
func touch_text(i: int) -> String:
	if i == 1 and _st_t > 0.0 and _st_src == "z":
		return "现"
	return super.touch_text(i)


## Z 隐身中再按一下 = 提前现身（不走冷却 / 不记一次出手）
func press(i: int) -> void:
	if i == 1 and _fruit_on() and _st_t > 0.0 and _st_src == "z" and not slot_locked(1):
		reveal("press")
		return
	super.press(i)


## 受击钩子：挨打即现形；吞魂吸的时候别人（不是被吸的那个）打我 = 断
func hurt_hook(src: Node3D, _info: Dictionary) -> Dictionary:
	if not _devour.is_empty():
		var tg: Variant = (_devour["tgt"] as WeakRef).get_ref()
		if src == null or tg == null or src != tg:
			_st("devour_broken")
			_devour_end(false)
	if stealthed():
		reveal("hurt")
	return {}


func _on_combat(ev: String, _data: Dictionary) -> void:
	if ev == "air_hit" and stealthed() and _vanish_t <= 0.0:
		reveal("strike")      # 英雄的 M1 打中人：出手即现形


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _fin.is_empty():
		return false
	var air := player.air
	match i:
		0:
			var t := near_target(AE_RANGE if aw else E_RANGE)
			return air.kit_move("bd16_ae" if aw else "bd16_e", t, t != null, false)
		1:
			return air.kit_move("bd16_az" if aw else "bd16_z", null, false, false)
		2:
			return air.kit_move("bd16_aq" if aw else "bd16_q", near_target(Q_RANGE), false, false)
		3:
			if aw:
				return air.kit_move("bd16_ar", near_target(12.0), false, false)
			return air.kit_move("bd16_r", near_target(R_REACH + 1.0), false, false)
	return false


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase == "start":
		if tag == "r":
			# 吞魂的前摇（0.42 秒）要看得见：鬼火一亮 + 手上聚一团烟（对面也看得到鬼火）—— PvP 实测：闪现躲要 ≥ 0.4 秒的预告
			BdFx.eyes(player.center(), BdFx.facing_of(player), _look_aw())
			HeroFx.send(player, FX_EYES, player.center(), BdFx.facing_of(player), 0.0)
			BdFx.puff(_hand(), 0.35, _look_aw(), 0.5, 0.05, 1.0)
		if tag == "e" or tag == "ae" or tag == "r":
			_amb_armed = stealthed()
			_back_armed = _back_t > 0.0 and tag != "r"
			if _amb_armed:
				# 隐身中出手前鬼火先亮（对面也看得到：提前 0.15 秒的预警）
				BdFx.eyes(player.center(), BdFx.facing_of(player), _look_aw())
				HeroFx.send(player, FX_EYES, player.center(), BdFx.facing_of(player), 0.0)
				_st("eyes")
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_claw_start(false, id)
		"ae":
			_claw_start(true, id)
		"z":
			_mist(false)
		"az":
			_mist(true)
		"q":
			_step(false)
		"aq":
			_step(true)
		"r":
			_grab()
		"ar":
			_fin_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return BdBody.of(player.hero)


func _hand() -> Vector3:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("hand_pos"):
		return (rig as Object).call("hand_pos")
	return player.center() + aim_dir() * 0.5 + Vector3.UP * 0.3


func _tgt(r: float) -> Node3D:
	var t: Variant = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t as Node3D) and Proj.aim_of(t as Node3D).distance_to(player.center()) - Proj.body_r(t as Node3D) <= r:
		return t as Node3D
	return near_target(r)


func _c_off() -> Vector3:
	return player.center() - player.global_position


## 瞬移（不切镜头：取景中心从原处滑过去）
func _warp(to_feet: Vector3, face: Vector3) -> void:
	var old := player.global_position
	to_feet.y = maxf(to_feet.y, floor_y(to_feet))
	player.global_position = to_feet
	player.velocity = Vector3.ZERO
	player.cam.warp_follow(old - to_feet)
	var f := Vector3(face.x, 0.0, face.z)
	if f.length_squared() > 1e-4:
		player.air.face_yaw = atan2(-f.x, -f.z)
		player.air.has_face = true


## 他背后在哪（有朝向的人按朝向；木桩这种没朝向的按「从我看过去的另一边」）
func _behind(t: Node3D, dist: float) -> Vector3:
	var tc := Proj.aim_of(t)
	var f := Vector3.ZERO
	if t.get("visual") is Node3D:
		f = BdFx.facing_of(t)
	if f.length_squared() < 0.01:
		f = tc - player.center()
		f.y = 0.0
		f = -f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	return tc - f * (dist + Proj.body_r(t))


func _lure_mobs(d: Node3D, r: float) -> int:
	if d == null:
		return 0
	var n := 0
	var c := player.global_position
	for e in player.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not ("decoy" in e):
			continue
		if bool(e.get("puppet")) if "puppet" in e else false:
			continue
		if not Proj.alive(e as Node3D) or (e as Node3D).global_position.distance_to(c) > r:
			continue
		e.set("decoy", d)
		n += 1
	if n > 0:
		_st("lured", n)
	return n


func _new_decoy(at_feet: Vector3, face: Vector3, life: float, aw: bool) -> Node3D:
	if player.hero == null:
		return null
	var d := BdDecoy.make(player.hero, aw, life, false, "", _c_off())
	if d == null:
		return null
	# 拷贝是按现在的位置拷的：挪到要站的地方（朝向跟着转）
	var rot := 0.0
	var f0 := BdFx.facing_of(player)
	var f1 := Vector3(face.x, 0.0, face.z)
	if f1.length_squared() > 1e-4:
		rot = atan2(-f1.x, -f1.z) - atan2(-f0.x, -f0.z)
	var body: Node3D = d.get("_body")
	if body != null and absf(rot) > 1e-3:
		var piv := d.global_position
		body.global_transform = Transform3D(Basis(Vector3.UP, rot), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -piv) * body.global_transform
		body.global_position += piv
	d.global_position = at_feet
	_decoys.append(d)
	HeroFx.send(player, FX_DECOY, at_feet, f1 if f1.length_squared() > 1e-4 else f0, life + (1000.0 if aw else 0.0))
	_st("decoy")
	return d


func decoys() -> Array:
	return _decoys.filter(func(d: Variant) -> bool: return is_instance_valid(d) and bool((d as Node).call("is_alive")))


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	BdFx.mist_burst(player.center(), 3.2, aw)
	var b := _body()
	if b != null:
		b.call("burst")
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("burst")
	BdFx.mist_burst(player.center(), 3.2, _look_aw())


# ---------- E 幽爪 / 觉醒 E 百鬼爪 ----------

func _claw_start(aw: bool, id: String) -> void:
	_claws.clear()
	_claw_hit(0, aw, id)
	var n := AE_N if aw else E_N
	var gap := AE_GAP if aw else E_GAP
	for k in range(1, n):
		_claws.append([gap * float(k), k, aw, id, _gen])


func _claw_hit(k: int, aw: bool, id: String) -> void:
	var t := _tgt(E_REACH + 2.0)
	var fwd := aim_dir(t)
	var c := player.center() + fwd * 1.4
	var first := k == 0
	var u := AE_U if aw else E_U
	var amb := first and _amb_armed
	var back := first and _back_armed
	if amb:
		u += AE_AMB_U if aw else AMB_U
	if back:
		u += BACK_U
	var last := k == (AE_N if aw else E_N) - 1
	var info := {"dmg": units(u), "kb": 5.0 if last else 1.5, "stun": AMB_STUN if amb else 0.3, "pstun": AMB_PSTUN if amb else 0.22,
		"heavy": last, "brk": back, "dir": (fwd + Vector3.UP * 0.1).normalized()}
	var n := hit_area(c, E_REACH, info)
	var swing := fwd.rotated(Vector3.UP, 0.5 if k % 2 == 0 else -0.5)
	BdFx.claw(c, swing, aw, amb, 1.15 if aw else 1.0)
	HeroFx.send(player, FX_CLAW, c, swing, (1.0 if amb else 0.0) + (1000.0 if aw else 0.0))
	if aw and player.hero != null:
		BdFx.afterimage(player.hero, true, 0.45)
	if n > 0:
		_st("claw_hit")
		player.cam.add_trauma(0.12 if not last else 0.2)
		if amb:
			_st("ambush")
			Combat.hitstop(0.05, 0.03)
			player.cam.impact(0.15)
		if back:
			_st("backstab")
		if last:
			Combat.hitstop(0.04, 0.03)
	Sfx.play("swing", -8.0, 1.5 + 0.1 * float(k))
	if first:
		_amb_armed = false
		_back_armed = false
		_back_t = 0.0
		if stealthed() and _vanish_t <= 0.0:
			reveal("strike")      # 出手即现形（第一抓打完那一下）
	_st("claws")


func _tick_claws(dt: float) -> void:
	if _claws.is_empty():
		return
	var air := player.air
	for e: Array in _claws.duplicate():
		e[0] = float(e[0]) - dt
		if float(e[0]) > 0.0:
			continue
		_claws.erase(e)
		if int(e[4]) != _gen or air.state != air.A.ATTACK or air.move_id != str(e[3]):
			continue      # 招被打断了：后面的抓不出
		_claw_hit(int(e[1]), bool(e[2]), str(e[3]))


# ---------- Z 雾遁 / 觉醒 Z 千雾 ----------

func _mist(aw: bool) -> void:
	var c := player.center()
	var feet := player.global_position
	var f := BdFx.facing_of(player)
	var r := AZ_R if aw else Z_R
	var n := hit_area(c, r, {"dmg": units(AZ_U if aw else Z_U), "kb": 4.0, "stun": 0.3, "pstun": 0.22, "heavy": false})
	# 雾影先拷（姿势定格在护体那一下、还没变透明）
	var d := _new_decoy(feet, f, AZ_DUR if aw else DECOY_LIFE, aw)
	if aw:
		BdFx.mist_field(c, r, AZ_DUR, true)
		_field = {"c": feet, "t": AZ_DUR, "re": 0.0}
		HeroFx.send(player, FX_MIST, c, Vector3.UP, r + 100.0 * AZ_DUR + 1000.0)
		_lure_mobs(d, r + 4.0)
		_st("field")
	else:
		BdFx.mist_burst(c, r, false)
		HeroFx.send(player, FX_MIST, c, Vector3.UP, r)
		_enter_stealth(ST_DUR, "z")
		_lure_mobs(d, MOB_R)
	if n > 0:
		_st("mist_hit")
	player.cam.add_trauma(0.12)
	player.cam.fov_punch(-3.0)
	Sfx.play("inh_baiyou_dunxing_sig", -1.0)


# ---------- Q 幽步 / 觉醒 Q 鬼影重重 ----------

func _step(aw: bool) -> void:
	var t := _tgt(Q_RANGE)
	var from := player.center()
	var to_c: Vector3
	var face: Vector3
	if t != null:
		to_c = _behind(t, Q_BACK)
		face = Proj.aim_of(t) - to_c
	else:
		var fw := player.cam.flat_forward() as Vector3
		to_c = from + fw * Q_FWD
		face = fw
	var to_feet := to_c - _c_off()
	_warp(to_feet, face)
	var land := player.center()
	BdFx.step(from, land, aw)
	HeroFx.send(player, FX_STEP, from, land - from, 1000.0 if aw else 0.0)
	_back_t = BACK_T
	_st("step")
	if aw:
		var c := Proj.aim_of(t) if t != null else land + face.normalized() * 2.5
		var a0 := atan2(land.z - c.z, land.x - c.x)
		for k in AQ_N:
			var a := a0 + TAU * float(k + 1) / float(AQ_N + 1)
			var p := c + Vector3(cos(a), 0.0, sin(a)) * AQ_RING
			p.y = player.global_position.y
			_new_decoy(p, c - p, DECOY_LIFE, true)
		_enter_stealth(AQ_ST, "aq")
		_lure_mobs(_decoys.back() if not _decoys.is_empty() else null, 12.0)
	player.cam.fov_punch(4.0)


# ---------- R 吞魂 ----------

func _grab() -> void:
	var t := _tgt(R_REACH + 0.6)
	var fwd := aim_dir(t)
	if t != null:
		var d := Proj.aim_of(t) - player.center()
		if d.length() - Proj.body_r(t) > R_REACH + 0.6 or (d.length() > 1.2 and d.normalized().dot(fwd) < 0.2):
			t = null
	var hand := _hand()
	if t == null:
		BdFx.reach_line(hand, hand + fwd * R_REACH, false)
		_miss_t = R_MISS - 0.2
		_st("devour_miss")
		if stealthed():
			reveal("strike")
		return
	var aw := false
	var amb := _amb_armed
	_amb_armed = false
	_devour = {"tgt": weakref(t), "t": 0.0, "n": 0, "aw": aw, "amb": amb, "dealt": 0.0, "gen": _gen, "pvp": bool(player.air._pvp(t))}
	BdFx.tendril(hand, Proj.aim_of(t), aw)
	BdFx.devour(weakref(t), Proj.aim_of(t), weakref(player), R_DUR, aw)
	HeroFx.send(player, FX_DEVOUR, Proj.aim_of(t), player.center() - Proj.aim_of(t), R_DUR)
	Sfx.play("elem_ghost_cast", -5.0, 0.85)
	_st("devour")


func _tick_devour(dt: float) -> void:
	if _miss_t >= 0.0:
		_miss_t -= dt
		if _miss_t < 0.0:
			var air := player.air
			if air.state == air.A.ATTACK and air.move_id == "bd16_r":
				air.call("_to_idle")      # 抓空：0.5 秒就收招（招式表的 end 是给抓到的 1.2 秒留的）
	if _devour.is_empty():
		return
	if int(_devour["gen"]) != _gen or player.dead:
		_devour_end(false)
		return
	var tg: Variant = (_devour["tgt"] as WeakRef).get_ref()
	var air2 := player.air
	if tg == null or not is_instance_valid(tg) or not Proj.alive(tg as Node3D) or air2.state != air2.A.ATTACK or air2.move_id != "bd16_r" \
			or Proj.aim_of(tg as Node3D).distance_to(player.center()) > R_REACH + 3.0:
		_devour_end(false)
		return
	_devour["t"] = float(_devour["t"]) + dt
	var n := int(_devour["n"])
	var due := 0.15 + float(n) * (R_DUR - 0.15) / float(R_N - 1)
	if n < R_N and float(_devour["t"]) >= due:
		var first := n == 0
		var u := R_U * (2.0 if first and bool(_devour["amb"]) else 1.0)
		var e := tg as Node3D
		var dir := (player.center() - Proj.aim_of(e))
		dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP
		var res := _hit_one(e, {"dmg": units(u), "kb": 0.6, "stun": 0.5, "pstun": 0.45, "heavy": false, "dir": dir, "contact": Proj.aim_of(e)})
		if res >= 0:
			_devour["dealt"] = float(_devour["dealt"]) + u
			var heal := u * U2HP * (R_HEAL_PVP if bool(_devour["pvp"]) else R_HEAL)
			_heal(heal)
			if first and bool(_devour["amb"]):
				_st("ambush")
		BdFx.soul(Proj.aim_of(e), weakref(player), player.center(), false)
		CgFx.ring_warp(Proj.aim_of(e), dir, 1.3, BdFx.PAL["acc"], 0.3, 0.04)
		player.cam.add_trauma(0.08)
		Sfx.play("punch", -12.0, 0.7 + 0.1 * float(n))
		_devour["n"] = n + 1
		_st("devour_tick")
		if first and stealthed():
			reveal("strike")
	if int(_devour["n"]) >= R_N and float(_devour["t"]) >= R_DUR + 0.05:
		BdFx.devour_end(Proj.aim_of(tg as Node3D), false)
		Combat.hitstop(0.05, 0.03)
		player.cam.impact(0.15)
		_devour_end(true)


func _devour_end(done: bool) -> void:
	if _devour.is_empty():
		return
	_st("devour_done" if done else "devour_cut")
	_devour = {}
	var air := player.air
	if air.state == air.A.ATTACK and air.move_id == "bd16_r":
		air.call("_to_idle")


func _heal(v: float) -> void:
	if v <= 0.0 or player.melee == null:
		return
	var hp0: float = player.melee.hp
	player.melee.hp = minf(hp0 + v, player.melee.HP_MAX)
	healed += float(player.melee.hp) - hp0


# ---------- 觉醒 R 白幽归墟（终结）----------

func _fin_begin() -> void:
	var t := _tgt(12.0)
	var c := Proj.aim_of(t) if t != null else player.center() + aim_dir() * 4.0
	var base := player.center() - c
	base.y = 0.0
	base = base.normalized() if base.length_squared() > 1e-4 else -aim_dir()
	_fin = {"t": 0.0, "tgt": weakref(t) if t != null else null, "c": c, "base": base, "k": 0, "done": false, "gen": _gen, "dealt": 0.0,
		"pvp": t != null and bool(player.air._pvp(t))}
	_vanish_t = AR_VANISH
	BdFx.mist_burst(player.center(), 3.0, true)
	HeroFx.send(player, FX_MIST, player.center(), Vector3.UP, 3.0 + 1000.0)
	HeroFx.send(player, FX_VANISH, player.center(), Vector3.UP, AR_VANISH)
	QiFx.wave(Vector3(c.x, floor_y(c) + 0.1, c.z), 6.0, BdFx.PAL_AW["mid"], AR_VANISH, true, 0.05)
	Sfx.fin("baiyou_dunxing", AR_FIN_AT)
	Sfx.play("elem_ghost_cast", -4.0, 0.83)
	_st("fin")


func _fin_center() -> Vector3:
	var w: Variant = _fin.get("tgt")
	if w is WeakRef:
		var tg: Variant = (w as WeakRef).get_ref()
		if tg != null and is_instance_valid(tg) and Proj.alive(tg as Node3D):
			_fin["c"] = Proj.aim_of(tg as Node3D)
	return _fin["c"]


func _tick_fin(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen or player.dead:
		_fin = {}
		return
	_fin["t"] = float(_fin["t"]) + dt
	var t := float(_fin["t"])
	var k := int(_fin["k"])
	var c := _fin_center()
	if k < AR_N and t >= AR_VANISH + AR_GAP * float(k):
		# 第 k 次现身：绕他一圈三个方向（120° 拉开），现身即抓
		var dir := (_fin["base"] as Vector3).rotated(Vector3.UP, TAU * float(k) / float(AR_N) + 0.35)
		var p := c + dir * 2.0
		_warp(p - _c_off(), c - p)
		if k == 0:
			_vanish_t = 0.0
			_st_t = 0.0
		BdFx.appear(player.center(), -dir, true)
		HeroFx.send(player, FX_APPEAR, player.center(), -dir, 1000.0)
		blast(Vector3(p.x, floor_y(p), p.z), 1.0, 0.35)
		var n := hit_area(c, 2.2, {"dmg": units(AR_U), "kb": 2.0, "stun": 0.6, "pstun": 0.4, "heavy": false, "dir": -dir})
		if n > 0:
			_fin["dealt"] = float(_fin["dealt"]) + AR_U
		BdFx.claw(c - dir * 0.3, (-dir).rotated(Vector3.UP, 0.6), true, false, 1.3)
		HeroFx.send(player, FX_CLAW, c - dir * 0.3, (-dir).rotated(Vector3.UP, 0.6), 1000.0)
		player.cam.add_trauma(0.2)
		Sfx.play("elem_ghost_cast", -6.0, 1.06)
		_fin["k"] = k + 1
		_st("fin_claw")
	elif k >= AR_N and not bool(_fin["done"]) and t >= AR_FIN_AT:
		_fin["done"] = true
		var n2 := hit_area(c, AR_FIN_R, {"dmg": units(AR_FIN_U), "kb": 14.0, "stun": 1.0, "pstun": 0.8, "heavy": true, "brk": true, "launch": "up"})
		if n2 > 0:
			_fin["dealt"] = float(_fin["dealt"]) + AR_FIN_U
		_heal(float(_fin["dealt"]) * U2HP * (R_HEAL_PVP if bool(_fin["pvp"]) else AR_HEAL))
		BdFx.devour_end(c, true, true)
		HeroFx.send(player, FX_DEVOUR, c, player.center() - c, 0.3 + 10.0 + 1000.0)
		BdFx.manga(c, 0.32, "白幽归墟")
		blast(Vector3(c.x, floor_y(c), c.z), 2.6, 0.9)
		Combat.hitstop(0.1, 0.05)
		player.cam.slam(0.6)
		player.cam.impact(0.35)
		player.cam.add_trauma(0.6)
		Sfx.play("fist_boom", -3.0, 0.7)
		_st("fin_hit" if n2 > 0 else "fin_miss")
		finish_all()


func finishing() -> bool:
	return not _fin.is_empty()


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_back_t = maxf(_back_t - dt, 0.0)
	if _st_t > 0.0:
		_st_t -= dt
		if _st_t <= 0.0:
			_st_t = 0.0
			if not stealthed():
				_st("reveal_time")
	if _vanish_t > 0.0:
		_vanish_t = maxf(_vanish_t - dt, 0.0)
	if not _field.is_empty():
		_field["t"] = float(_field["t"]) - dt
		_field["re"] = maxf(float(_field["re"]) - dt, 0.0)
		if float(_field["t"]) <= 0.0:
			_field = {}
	_tick_claws(dt)
	_tick_devour(dt)
	_tick_fin(dt)
	_tick_hide(dt)


## 隐身的本机表现：自己半透明、外形形态、暗角 + 倒计时
func _tick_hide(dt: float) -> void:
	var hid := stealthed()
	if hid != _hid:
		_hid = hid
		Look.set_form(player.hero, hid, _look_aw())
		if hid:
			_st("hide_on")
			BdFx.vanish_into(player.global_position, (player.center() - player.global_position).y * 1.7, _look_aw())
	var want := 1.0
	if hid:
		Sfx.loop("bd_hide", "elem_ghost_loop", -9.0, 1.0, 0.4)
		want = VANISH_A if _vanish_t > 0.0 else SELF_A
	var was := _ghost_k
	_ghost_k = move_toward(_ghost_k, want, dt * 4.0)
	_ghost_tick -= dt
	if player.visual != null and (absf(_ghost_k - was) > 1e-4 or (_ghost_k < 1.0 and _ghost_tick <= 0.0)):
		ghost_alpha(player.visual, _ghost_k)      # 每 0.1 秒重刷一次：隐身中才挂上来的东西也跟着淡
		_ghost_tick = 0.1
	_vig_k = move_toward(_vig_k, 1.0 if hid else 0.0, dt * 3.0)
	_tick_vignette()


func _tick_vignette() -> void:
	if _vig_k <= 0.001:
		if _vig != null and is_instance_valid(_vig):
			_vig.visible = false
		return
	if _vig == null or not is_instance_valid(_vig):
		_build_vignette()
	_vig.visible = true
	_vig_rect.modulate.a = _vig_k
	var left := _st_t
	if not _field.is_empty():
		left = maxf(left, float(_field["t"]))
	_vig_lbl.text = "遁形 %.1f" % left if left > 0.05 else "遁形"
	_vig_lbl.modulate.a = 0.6 * _vig_k


## 四角冷色暗角（月白 → 深紫的径向渐变贴图，不读屏幕）+ 正中一行很淡的倒计时
func _build_vignette() -> void:
	_vig = CanvasLayer.new()
	_vig.layer = 4
	_vig.name = "BdVignette"
	add_child(_vig)
	var g := Gradient.new()
	# 动漫风（统一画风）：两道硬边的网点色带压四角，不是一团柔光；中间 62% 完全透明
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.84])
	g.colors = PackedColorArray([Color(0.9, 0.92, 1.0, 0.0), Color(0.3, 0.24, 0.45, 0.26), Color(0.08, 0.05, 0.14, 0.52)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, -0.2)
	gt.width = 128
	gt.height = 128
	_vig_rect = TextureRect.new()
	_vig_rect.texture = gt
	_vig_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vig_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vig_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig.add_child(_vig_rect)
	_vig_lbl = Label.new()
	if Vfx.font != null:
		_vig_lbl.add_theme_font_override("font", Vfx.font)
	_vig_lbl.add_theme_font_size_override("font_size", 26)
	_vig_lbl.add_theme_color_override("font_color", Color(0.86, 0.9, 1.0))
	_vig_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.12, 0.85))
	_vig_lbl.add_theme_constant_override("outline_size", 6)
	_vig_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 正中偏上（准星上方、顶上一排图标下面）：手机横屏也看得到还剩多久
	_vig_lbl.anchor_left = 0.5
	_vig_lbl.anchor_right = 0.5
	_vig_lbl.anchor_top = 0.3
	_vig_lbl.anchor_bottom = 0.3
	_vig_lbl.offset_left = -120.0
	_vig_lbl.offset_right = 120.0
	_vig_lbl.offset_top = -18.0
	_vig_lbl.offset_bottom = 18.0
	_vig_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig.add_child(_vig_lbl)


## 自检读：暗角现在多浓
func vignette_k() -> float:
	return _vig_k if _vig != null and is_instance_valid(_vig) and _vig.visible else 0.0


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())
	_ev_cb = _on_combat
	if player.melee != null and not player.melee.combat_event.is_connected(_ev_cb):
		player.melee.combat_event.connect(_ev_cb)


func on_fruit_end() -> void:
	if _ev_cb.is_valid() and player.melee != null and player.melee.combat_event.is_connected(_ev_cb):
		player.melee.combat_event.disconnect(_ev_cb)
	var was := stealthed()
	_reset_state()
	for d: Variant in _decoys:
		if is_instance_valid(d):
			(d as Node).call("clear", true)
	_decoys.clear()
	if player.visual != null:
		ghost_alpha(player.visual, 1.0)
	_ghost_k = 1.0
	_vig_k = 0.0
	if _vig != null and is_instance_valid(_vig):
		_vig.visible = false
	if was:
		Look.set_form(player.hero, false, false)
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_st_t = 0.0
	_st_src = ""
	_field = {}
	_vanish_t = 0.0
	_hid = false
	_amb_armed = false
	_back_t = 0.0
	_back_armed = false
	_claws.clear()
	_devour = {}
	_miss_t = -1.0
	_fin = {}


## 走查：状态清干净（雾影收掉、冷却清、自己不透明）
func bd_reset() -> void:
	_reset_state()
	for d: Variant in _decoys:
		if is_instance_valid(d):
			(d as Node).call("clear", false)
	_decoys.clear()
	healed = 0.0
	for i in 4:
		cds[i] = 0.0
		cds_aw[i] = 0.0
	if player.visual != null:
		ghost_alpha(player.visual, 1.0)
	_ghost_k = 1.0


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 BdFx 函数）----------

static func _near_body(pos: Vector3, r: float, groups: Array = ["player", "remote_players"], with_targets := true) -> Node3D:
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
		if e == null or not is_instance_valid(e) or not e.has_method("center"):
			continue
		var d := (e.call("center") as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best


## 远端：发画面的那个人的木偶（离 pos 最近的 remote_player）
static func _puppet_at(pos: Vector3, r := 4.0) -> Node3D:
	return _near_body(pos, r, ["remote_players"], false)


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not BdFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			BdFx.mist_burst(pos, 3.2, aw)
		FX_END:
			BdFx.puff(pos, 0.8, false, 0.8, 0.4, 0.9)
		FX_MIST:
			var secs := floorf(v / 100.0)
			var r := fmod(v, 100.0)
			if secs > 0.0:
				BdFx.mist_field(pos, r, secs, aw)
			else:
				BdFx.mist_burst(pos, r, aw)
		FX_DECOY:
			var pp := _puppet_at(pos + Vector3.UP * 1.0)
			var src: Node3D = (pp.get("hero") as Node3D) if pp != null and pp.get("hero") is Node3D else null
			if src == null:
				BdFx.puff(pos + Vector3.UP * 1.0, 0.8, aw, 1.0, 0.3, 0.9)
				return
			var nm := str(pp.get("display_name")) if pp != null else ""
			var d := BdDecoy.make(src, aw, maxf(v, 0.5), true, nm, (pp.call("center") as Vector3) - pp.global_position)
			if d != null:
				d.global_position = pos
		FX_STEP:
			BdFx.step(pos, pos + dir, aw)
		FX_CLAW:
			BdFx.claw(pos, dir, aw, v >= 0.5, 1.15 if aw else 1.0)
		FX_EYES:
			BdFx.eyes(pos, dir, aw)
		FX_DEVOUR:
			var big := v >= 10.0
			var secs2 := fmod(v, 10.0)
			if big:
				BdFx.devour_end(pos, aw, true)
			else:
				var tgt := _near_body(pos, 1.8)
				var me := _near_body(pos + dir, 2.5)
				BdFx.devour(weakref(tgt) if tgt != null else null, pos, weakref(me) if me != null else null, maxf(secs2, 0.2), aw)
				var me_wr: WeakRef = weakref(me) if me != null else null
				for k in R_N:
					var at := pos
					var tw := Vfx.root.create_tween()
					tw.tween_interval(0.15 + float(k) * (secs2 - 0.15) / float(R_N - 1))
					tw.tween_callback(func() -> void:
						if BdFx.ok():
							BdFx.soul(at, me_wr, at + dir, aw))
		FX_VANISH:
			var pv := _puppet_at(pos, 3.0)
			if pv != null and pv.get("hero") is Node3D:
				var h := pv.get("hero") as Node3D
				h.visible = false
				var hw: WeakRef = weakref(h)
				var tw2 := Vfx.root.create_tween()
				tw2.tween_interval(maxf(v, 0.1))
				tw2.tween_callback(func() -> void:
					var hh: Variant = hw.get_ref()
					if hh != null and is_instance_valid(hh):
						(hh as Node3D).visible = true)
			BdFx.mist_burst(pos, 3.0, true)
		FX_APPEAR:
			BdFx.appear(pos, dir, aw)
		FX_REVEAL:
			BdFx.reveal(pos, dir, aw, true)


## 预热：bd_mist 三种 mode × 两套配色 + 叠加描边那一种
static func warm_nodes() -> Array:
	return BdFx.warm_nodes()
