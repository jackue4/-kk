extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「镇岳山印」的技能脚本（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/zhenyue_shanyin/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 ZhenyueShanyinKit），air_melee._layer_moves = def_zhenyue_shanyin.DEF.moves。
##
## 重身（3C，framework.md 第十一节）：
##   drive_move  空战里不悬停：重力 12 米/秒²，落到离地 0.6 米就站住（仍是空战状态 —— 一出手就打，不用再腾空）；水平速度 lerp 到摇杆 × 0.75
##               （1 − e^(−3.5 dt)：约 0.4 秒到速、松手滑停）；站着走每 0.45 秒一步（本机镜头一颤 + 低沉步音；脚下的尘是外形自己画的，对面也看得到）；
##               从 3 米以上落下站住 = 着地震（2.5 米 0.25、硬直 0.2、FX_LAND）。地面状态同样慢起步。
##   jump_press  山跃：竖直 13.9 米/秒（约升 8 米、慢而高），空中每 1.2 秒能再跳一次；触屏「飞」写「跃」、按下发 jump
##   cam_req     机位略低、往上看一点、慢跟（显得人重、山高）；巨印 / 大山时拉远仰起来
##   hurt_hook   击退 ×0.3（站桩：击退 0、伤害 ×0.6 / 万仞 ×0.5；破防一下打断站桩）
## 换 M1：m1_chain() = 山印三盖 zs41_m1a / m1b / m1c（觉醒 am1*），走拳脚判定（aoe 范围、第三下 launch up + 霸体）；每一盖地上一枚朱红「镇」字（FX_STAMP）。
## 山峰（sy_peak.gd，StaticBody3D，碰撞层 1）：本机建，FX_PEAK 让对面也建一座一样的（他本机的碰撞）—— 两边都撞得到、挡得住视线。
##   E 立山   0.3 前摇 → 落点（14 米内目标脚下 / 身前 8 米）地上裂一圈 0.5 秒 → 拱起 5 米山峰：圈里（3 米、离地 5 米内）0.6 + 顶飞；6 秒、最多 3 座
##   Z 山崩   0.3 前摇 → 地裂沿地面 30 米/秒跑 16 米：线上（半宽 1.5、离地 2.5 米内）0.6；碰到自己的山 → 山往前倒（0.4 秒），倒下那片 3.2 米 +0.3
##   Q 不动如山 2 秒站桩：−40%、不吃击退；所有自己的山震一下（山脚 4 米 0.3，一人最多 0.6）；第 17 位
##   R 镇岳   0.2 前摇 → 山跃升 8 米（0.5 秒）；目标点地上 8 米方影 0.6 秒 → 8 米巨印砸下：1.0 + 打飞；四角各拱一座山（4 秒，缝约 2.6 米）
##   觉醒：群峰（一排三座，各 0.5）· 山河崩（24 米、宽 2，推倒线两边 6 米内所有山，各 +0.3）· 万仞（3 秒 −50%、山长到 8 米、各震两下 0.25）·
##         泰山压顶（终结：头上 20 米一座 16 米大山，1.2 秒方影越压越大 → 压下 2.1 + 打飞 + 大坑 + 一圈 6 座小山 + 地上一方朱红「镇」字，放完 finish_all）
## 延时的判定都走 _after（认 _gen；战斗时钟）。号段 2230~2259（inherit_defs.fx_range）。故意不写 class_name。

const Def := preload("res://scripts/inherit/zhenyue_shanyin/def_zhenyue_shanyin.gd")
const Look := preload("res://scripts/inherit/zhenyue_shanyin/look_zhenyue_shanyin.gd")
const SyFx := preload("res://scripts/inherit/zhenyue_shanyin/sy_fx.gd")
const SyPeak := preload("res://scripts/inherit/zhenyue_shanyin/sy_peak.gd")
const SySeal := preload("res://scripts/inherit/zhenyue_shanyin/sy_seal.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2230
const FX_EAT := FX0 + 0          # 吃下去：pos 人（地面），roll 1000 = 觉醒配色
const FX_END := FX0 + 1          # 传承结束：pos 人
const FX_STAMP := FX0 + 2        # M1 一盖：pos 印痕点 / dir 朝向 / roll 段 + 1000 × 觉醒
const FX_PEAK_WARN := FX0 + 3    # 山峰拱起前的裂圈：pos 山心（地面）/ roll 半径 + 100 × 预警秒（取十分之一）+ 1000 × 觉醒
const FX_PEAK := FX0 + 4         # 山峰拱起：pos 山心（地面）/ roll 高 + 100 × 存在秒 + 1000 × 觉醒 + 10000 × 编号（远端建山 + 碰撞）；dir.x > 0.5 = 小山
const FX_PEAK_END := FX0 + 5     # 山峰沉下去：pos 山心 / roll 编号
const FX_FISSURE := FX0 + 6      # 地裂：pos 起点（地面）/ dir 方向 / roll 长度 + 1000 × 觉醒
const FX_TOPPLE := FX0 + 7       # 山倒：pos 山心 / dir 倒的方向 / roll 编号（远端那座跟着倒、碰撞跟着去掉）
const FX_ROOT := FX0 + 8         # 不动如山：pos 人 / roll 秒 + 1000 × 觉醒
const FX_QUAKE := FX0 + 9        # 一座山震一下：pos 山心 / roll 半径（+ 1000 × 觉醒 = 万仞长高到 8 米）
const FX_SEAL_SHADOW := FX0 + 10 # 巨印的方影：pos 落点 / roll 边长 + 100 × 秒（取十分之一）
const FX_SEAL_SLAM := FX0 + 11   # 巨印砸下：pos 落点 / dir 朝向 / roll 边长
const FX_LAND := FX0 + 12        # 着地震：pos 脚下 / roll 半径
const FX_AWK := FX0 + 13         # 觉醒开场：pos 人（地面）/ roll 半径
const FX_FIN_MOUNT := FX0 + 14   # 终结大山现形：pos 落点 / roll 秒
const FX_FIN_CRUSH := FX0 + 15   # 终结大山压下：pos 落点 / roll 半径
const FX_JUMP := FX0 + 16        # 山跃起跳：pos 脚下

## 每招 [平时, 觉醒] 的招式 id
const MV := [["zs41_e", "zs41_ae"], ["zs41_z", "zs41_az"], ["zs41_q", "zs41_aq"], ["zs41_r", "zs41_ar"]]
const M1 := ["zs41_m1a", "zs41_m1b", "zs41_m1c"]
const M1_AW := ["zs41_am1a", "zs41_am1b", "zs41_am1c"]

# ---- 重身 ----
const G := 12.0
const FALL_MAX := 26.0
const STAND := 0.6
const HEAVY_K := 0.75
const ACC := 3.5
const JUMP_V := 13.9
const JUMP_CD := 1.2
const LAND_H := 3.0
const LAND_R := 2.5
const LAND_U := 0.25
const STEP_T := 0.45
const KB_K := 0.3
# ---- 山峰 ----
const PEAK_H := 5.0
const PEAK_H_AW := 8.0
const PEAK_LIFE := 6.0
const PEAK_MAX := 3
const PEAK_MAX_AW := 6
const PEAK_R := 3.0
# ---- E 立山 / 群峰 ----
const E_RANGE := 14.0
const E_AHEAD := 8.0
const E_WARN := 0.5
const E_U := 0.6
const AE_U := 0.5
const AE_DIST := [6.0, 10.0, 14.0]
# ---- Z 山崩 / 山河崩 ----
const Z_LEN := 16.0
const AZ_LEN := 24.0
const Z_SPEED := 30.0
const Z_W := 1.5
const AZ_W := 2.0
const Z_H := 2.5
const Z_U := 0.6
const TOPPLE_U := 0.3
const TOPPLE_R := 3.5
const TOPPLE_NEAR := 2.2
const AZ_TOPPLE_NEAR := 6.0
# ---- Q 不动如山 / 万仞 ----
const Q_DUR := 2.0
const AQ_DUR := 3.0
const Q_TAKE := 0.6
const AQ_TAKE := 0.5
const Q_QUAKE_R := 4.0
const Q_U := 0.3
const AQ_U := 0.25
const Q_CAP := 0.6
const AQ_CAP := 1.0
# ---- R 镇岳 ----
const R_RANGE := 16.0
const R_AHEAD := 8.0
const R_RISE := 8.0
const R_RISE_T := 0.5
const R_SHADOW := 0.6
const R_SIZE := 8.0
const R_U := 1.0
const R_CORNER := 3.7
const R_PEAK_H := 4.0
const R_PEAK_LIFE := 4.0
# ---- 终结 泰山压顶 ----
const F_RANGE := 20.0
const F_DROP_T := 1.2
const F_R := 9.0
const F_U := 2.1
const F_RING := 8.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _pid := 0
var _evs: Array = []
var _fis: Array = []          # 在跑的地裂
var _root_t := 0.0
var _root_aw := false
var _leap: Dictionary = {}
var _seal_drop: Dictionary = {}
var _fin: Dictionary = {}
var _max_alt := 0.0
var _grounded := false
var _step_t := 0.0
var _jump_cd := 0.0
var _q_hits: Dictionary = {}


# ---------- 换 M1 ----------

func m1_chain() -> Array:
	if not _fruit_on():
		return []
	return M1_AW if _look_aw() else M1


func _is_m1(id: String) -> bool:
	return M1.has(id) or M1_AW.has(id)


func btn_text(id: String) -> String:
	if not _fruit_on():
		return ""
	if id == "attack":
		return "印"
	if id == "move":
		return "跃"
	return ""


func btn_act(id: String) -> String:
	return "jump" if id == "move" and _fruit_on() else ""


# ---------- 重身 3C ----------

func drive_move(dt: float, want: Vector3) -> Variant:
	if not _fruit_on() or player.dead or not _leap.is_empty():
		return null
	var v := player.velocity
	var hw := Vector3(want.x, 0.0, want.z) * HEAVY_K
	if _root_t > 0.0:
		hw = Vector3.ZERO
	var hv := Vector3(v.x, 0.0, v.z).lerp(hw, 1.0 - exp(-ACC * dt))
	if player.st == Player.St.AIR:
		var gp := player.global_position
		var alt_now := gp.y - floor_y(gp)
		var vy := maxf(v.y - G * dt, -FALL_MAX)
		if alt_now <= STAND + 0.03 and vy <= 0.0:
			if _max_alt >= LAND_H:
				_land_quake()
			_max_alt = 0.0
			_grounded = true
			vy = clampf((STAND - alt_now) / maxf(dt, 1e-3), -6.0, 6.0)
		else:
			_grounded = false
			_max_alt = maxf(_max_alt, alt_now)
		if hv.length() > 0.5:
			player.air.face_yaw = atan2(-hv.x, -hv.z)
			player.air.has_face = true
		_step(dt, hv.length())
		return Vector3(hv.x, vy, hv.z)
	if player.st == Player.St.GROUND:
		var gvy := -2.0 if player.is_on_floor() else v.y - 24.0 * dt
		_grounded = player.is_on_floor()
		_step(dt, hv.length())
		return Vector3(hv.x, gvy, hv.z)
	return null


func _step(dt: float, spd: float) -> void:
	if not _grounded or spd < 2.0:
		_step_t = minf(_step_t, 0.1)
		return
	_step_t -= dt
	if _step_t > 0.0:
		return
	_step_t = STEP_T
	if player.cam != null:
		player.cam.call("add_trauma", 0.035)
	Sfx.play("quake", -20.0, 1.6)
	_st("steps", 1)


func _land_quake() -> void:
	var g := Vector3(player.global_position.x, floor_y(player.global_position), player.global_position.z)
	SyFx.quake(g, LAND_R, _look_aw(), true)
	HeroFx.send(player, FX_LAND, g, Vector3.UP, LAND_R)
	if player.cam != null:
		player.cam.call("impact", 0.15)
		player.cam.call("add_trauma", 0.18)
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() <= LAND_R + Proj.body_r(e) and ep.y - g.y < 2.5:
			_strike(e, LAND_U, {"kb": 4.0, "stun": 0.3, "pstun": 0.2, "dir": Vector3.UP})
	Sfx.play("quake", -6.0, 0.8)
	_st("land_quake", 1)


## 山跃：竖直起跳（约 8 米，慢而高）；空中每 1.2 秒再跳一次
func jump_press() -> bool:
	if not _fruit_on() or player.dead or _root_t > 0.0:
		return false
	if _jump_cd > 0.0:
		return true
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	var v := player.velocity
	player.velocity = Vector3(v.x, JUMP_V, v.z)
	_jump_cd = 0.3 if _grounded else JUMP_CD
	_grounded = false
	var g := Vector3(player.global_position.x, floor_y(player.global_position), player.global_position.z)
	SyFx.quake(g, 1.8, _look_aw(), false)
	HeroFx.send(player, FX_JUMP, g, Vector3.UP, 0.0)
	Sfx.play("thud", -6.0, 0.7)
	_st("jumps", 1)
	return true


## 软镜头：机位略低、往上看一点、慢跟；巨印 / 大山时拉远仰起
func cam_req() -> Dictionary:
	if not _fin.is_empty() or not _seal_drop.is_empty():
		return {"dist": 1.5, "pitch": 0.16, "height": 1.2, "rate": 3.0}
	if not _fruit_on():
		return {}
	return {"height": -0.3, "dist": 1.1, "pitch": 0.06, "lag": 0.18, "rate": 4.0}


func move_k() -> float:
	return 0.0 if _root_t > 0.0 else 1.0


func net_bits() -> int:
	return FORM_FLAG if _root_t > 0.0 else 0


func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if not _fruit_on():
		return {}
	var i := info.duplicate()
	if _root_t > 0.0:
		if bool(info.get("brk", false)):
			_root_end(true)
		else:
			i["dmg"] = float(info.get("dmg", 0.0)) * (AQ_TAKE if _root_aw else Q_TAKE)
			i["kb"] = 0.0
			i["launch"] = ""
			_st("root_took", 1)
			return {"info": i}
	i["kb"] = float(info.get("kb", 3.0)) * KB_K
	_st("heavy_took", 1)
	return {"info": i}


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _leap.is_empty() or not _fin.is_empty():
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), air.pick_target(), false, true)


func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var aw := move_aw(id)
	if tag == "m1":
		if phase == "start":
			_m1_start(id, aw)
		elif phase == "hit":
			_m1_hit(id, aw, data)
		return
	if phase == "start":
		var b := _body()
		if b != null:
			b.call("press", 0.6)
		if tag == "r":
			QiFx.wave(player.center(), 4.0, SyFx.rock(aw), 0.25, true, 0.05)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit(aw)
		"awk":
			_awk_hit()
		"e":
			_e(id == "zs41_ae")
		"z":
			_z(id == "zs41_az")
		"q":
			_q(id == "zs41_aq")
		"r":
			if id == "zs41_ar":
				_fin_go()
			else:
				_r()


# ---------- M1 山印三盖 ----------

func _m1_start(id: String, aw: bool) -> void:
	var b := _body()
	if b != null:
		b.call("press", 0.4)
	if id.ends_with("c"):
		QiFx.wave(player.center(), 3.0, SyFx.rock(aw), 0.3, true, 0.045)


func _m1_hit(id: String, aw: bool, data: Dictionary) -> void:
	var step := maxi(M1.find(id), M1_AW.find(id))
	var f: Vector3 = player.air._fwd()
	var mv: Dictionary = player.air._mv(id)
	var c := player.center() + f * float(mv.get("aoe_fwd", 1.0))
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 1.3), c.z)
	var yaw := atan2(-f.x, -f.z)
	_stamp_fx(g, yaw, step, aw)
	HeroFx.send(player, FX_STAMP, g, f, float(step) + (1000.0 if aw else 0.0))
	var b := _body()
	if b != null:
		b.call("press", 1.0)
	if step == 2 and g.y - floor_y(g) < 0.5 and c.y - g.y < 2.5:
		blast(g, 1.6, 0.4)
	if bool(data.get("hit", false)):
		_st("m1_hits", 1)
	_cam(0.1 + 0.08 * float(step), 0.0, 0.08 * float(step))


static func _stamp_fx(g: Vector3, yaw: float, step: int, aw: bool) -> void:
	if not SyFx.ok():
		return
	var size := [2.2, 2.6, 3.4][clampi(step, 0, 2)] as float
	if aw:
		size *= 1.25
	SyFx.stamp(g, yaw, size, 0.8, aw)
	SyFx.quake(g, size * 1.1, aw, step == 2)
	Sfx.play("punch_heavy", -3.0, 0.7 - 0.05 * float(step))
	if step == 2:
		Sfx.play("quake", -4.0, 0.75)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var g := Vector3(player.global_position.x, floor_y(player.global_position), player.global_position.z)
	_eat_fx(g, aw)
	HeroFx.send(player, FX_EAT, g, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(g: Vector3, aw: bool) -> void:
	if not SyFx.ok():
		return
	SyFx.quake(g, 3.5, aw, true)
	SyFx.stamp(g, 0.0, 2.4, 0.5, aw)
	Sfx.play("elem_earth_rise", -4.0, 0.94)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("press", 1.0)
	_eat_fx(Vector3(player.global_position.x, floor_y(player.global_position), player.global_position.z), _look_aw())


func _awk_hit() -> void:
	var c := player.center()
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
	_awk_fx(g, AWK_R)
	HeroFx.send(player, FX_AWK, g, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": (d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD) + Vector3.UP * 0.4})
	_cam(0.25, 5.0, 0.2)


static func _awk_fx(g: Vector3, r: float) -> void:
	if not SyFx.ok():
		return
	SyFx.stamp(g, 0.0, 4.0, 0.8, true)
	SyFx.quake(g, r, true, true)
	HeroFx.block_ring(g, r * 0.85, [SyFx.rock(true), SyFx.PAL_AW["lo"], SyFx.CINNABAR_AW], 14 if not Vfx.lite else 8, 0.7, 1.1, 0.5)
	HeroFx.block_ring(g, r * 0.5, [SyFx.rock(true), SyFx.PAL_AW["lo"]], 10 if not Vfx.lite else 6, 0.5, 0.8, 0.4)
	Sfx.play("elem_earth_rise", -2.0, 0.91)


# ---------- 山峰 ----------

func _key() -> String:
	return "L%d" % player.get_instance_id()


func _my_peaks() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	var key := _key()
	for n: Node in player.get_tree().get_nodes_in_group(SyPeak.GROUP):
		if is_instance_valid(n) and str(n.get("owner_key")) == key:
			out.append(n)
	return out


## 拱一座山（本机 + 发给对面）：超过上限沉掉最老的
func _peak_new(g: Vector3, h: float, life: float, aw: bool, small := false, capped := true) -> Node3D:
	_pid += 1
	var mine: Array = []
	for pk0: Node3D in _my_peaks():
		if bool(pk0.get_meta("zs41_capped", true)):
			mine.append(pk0)
	var cap := PEAK_MAX_AW if _look_aw() else PEAK_MAX
	while capped and mine.size() >= cap:
		var old: Node3D = mine.pop_front()
		_peak_end(old)
	var pk := SyPeak.spawn(g, h, life, aw, _pid, _key(), small)
	if pk != null:
		pk.set_meta("zs41_capped", capped)      # 镇岳四角 / 泰山一圈的小山不占立山的上限（4 秒自己沉）
	HeroFx.send(player, FX_PEAK, g, Vector3(1.0 if small else 0.0, 1.0, 0.0), h + 100.0 * minf(life, 9.0) + (1000.0 if aw else 0.0) + 10000.0 * float(_pid % 200))
	_st("peaks", 1)
	return pk


func _peak_end(pk: Node3D) -> void:
	if pk == null or not is_instance_valid(pk):
		return
	HeroFx.send(player, FX_PEAK_END, pk.get("base"), Vector3.UP, float(int(pk.get("pid")) % 200))
	pk.call("end")


## 拱起那一下：圈里（半径 r、离地 5 米内）的人挨 u、往上顶飞
func _peak_rise_hit(g: Vector3, r: float, u: float, capd: Dictionary = {}, cap := 99.0) -> int:
	var n := 0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > r + Proj.body_r(e) or ep.y - g.y > 5.5 or ep.y < g.y - 1.5:
			continue
		var key := e.get_instance_id()
		if float(capd.get(key, 0.0)) + u > cap + 1e-4:
			continue
		if _strike(e, u, {"kb": 15.0, "stun": 0.8, "pstun": 0.6, "launch": "up", "dir": Vector3.UP}):
			capd[key] = float(capd.get(key, 0.0)) + u
			n += 1
	return n


func _target_ground(rng: float, ahead: float) -> Vector3:
	var c := player.center()
	var t: Node3D = player.air.target
	if t == null or not Proj.alive(t) or Proj.aim_of(t).distance_to(c) > rng + Proj.body_r(t):
		t = _nearest_foe(c, rng)
	var p: Vector3
	if t != null:
		p = Proj.aim_of(t)
	else:
		var f := player.air._fwd() as Vector3
		f.y = 0.0
		p = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * ahead
	return Vector3(p.x, floor_y(p), p.z)


# ---------- E 立山 / 群峰 ----------

func _e(aw: bool) -> void:
	var pts: Array = []
	if aw:
		var f := player.air._fwd() as Vector3
		var tg: Node3D = player.air.target
		if tg != null and Proj.alive(tg):
			var d := Proj.aim_of(tg) - player.center()
			d.y = 0.0
			if d.length_squared() > 0.5:
				f = d.normalized()
		f.y = 0.0
		f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
		for dist: float in AE_DIST:
			var p := player.center() + f * dist
			pts.append(Vector3(p.x, floor_y(p), p.z))
	else:
		pts.append(_target_ground(E_RANGE, E_AHEAD))
	var capd := {}
	var k := 0
	for g: Vector3 in pts:
		SyFx.crack_ring(g, PEAK_R, E_WARN, aw)
		HeroFx.send(player, FX_PEAK_WARN, g, Vector3.UP, PEAK_R + 100.0 * roundf(E_WARN * 10.0) + (1000.0 if aw else 0.0))
		var gg := g
		var kk := k
		_after(E_WARN + 0.08 * float(kk), func() -> void:
			_peak_new(gg, PEAK_H, PEAK_LIFE, aw)
			var n := _peak_rise_hit(gg, PEAK_R, AE_U if aw else E_U, capd, 1.0 if aw else E_U)
			_st("e_hits", n)
			Combat.hitstop(0.05 if n > 0 else 0.0)
			_cam(0.22, 0.0, 0.15))
		k += 1
	_st("e_cast", 1)


# ---------- Z 山崩 / 山河崩 ----------

func _z(aw: bool) -> void:
	var f := aim_dir(player.air.target)
	f.y = 0.0
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var c := player.center()
	var from := c + f * 1.2
	from = Vector3(from.x, floor_y(from), from.z)
	var length := AZ_LEN if aw else Z_LEN
	_fis.append({"from": from, "dir": f, "len": length, "d": 0.0, "w": AZ_W if aw else Z_W, "aw": aw, "hit": [], "top": [], "last_fx": 0.0, "last_tr": 0.0})
	HeroFx.send(player, FX_FISSURE, from, f, length + (1000.0 if aw else 0.0))
	Sfx.play("inh_zhenyue_shanyin_sig", 1.0)
	Sfx.play("quake", -6.0, 1.0)
	_cam(0.15, 0.0, 0.0)
	_st("z_cast", 1)


func _fis_tick(cdt: float) -> void:
	for k in range(_fis.size() - 1, -1, -1):
		var fz: Dictionary = _fis[k]
		var d0 := float(fz["d"])
		var d1 := minf(d0 + Z_SPEED * cdt, float(fz["len"]))
		fz["d"] = d1
		var from: Vector3 = fz["from"]
		var dir: Vector3 = fz["dir"]
		var aw := bool(fz["aw"])
		var w := float(fz["w"])
		var a := from + dir * d0
		var b := from + dir * d1
		b.y = floor_y(b)
		# 画面：每 1.5 米一截墨缝 + 翻石；每 5 米一圈平躺的空间波动；每 4 米犁一截沟
		if d1 - float(fz["last_fx"]) >= 1.5 or d1 >= float(fz["len"]):
			_fis_fx(from + dir * float(fz["last_fx"]), b, aw, w, int(d1 / 5.0) != int(float(fz["last_fx"]) / 5.0))
			fz["last_fx"] = d1
		if d1 - float(fz["last_tr"]) >= 4.0 or d1 >= float(fz["len"]):
			var ta := from + dir * float(fz["last_tr"])
			trench(Vector3(ta.x, floor_y(ta), ta.z), b, w * 0.9, 0.4 if not aw else 0.6)
			fz["last_tr"] = d1
		# 线上的人（离地 2.5 米内）
		for e: Node3D in _foes():
			if (fz["hit"] as Array).has(e):
				continue
			var ep := Proj.aim_of(e)
			var gy := floor_y(ep)
			if ep.y - gy > Z_H + 0.9:
				continue
			var flat := Vector3(ep.x, a.y, ep.z)
			if _seg_dist(flat, Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, b.z)) > w + Proj.body_r(e):
				continue
			(fz["hit"] as Array).append(e)
			if _strike(e, Z_U, {"kb": 8.0, "stun": 0.6, "pstun": 0.45, "dir": (dir + Vector3.UP * 0.8).normalized()}):
				_st("z_hits", 1)
				SyFx.quake(Vector3(ep.x, gy, ep.z), 1.6, aw, false)
		# 碰到自己的山 → 推倒（山河崩：线两边 6 米内的都推）
		var near := AZ_TOPPLE_NEAR if aw else TOPPLE_NEAR + w
		for pk: Node3D in _my_peaks():
			if (fz["top"] as Array).has(pk) or not is_instance_valid(pk):
				continue
			var pb: Vector3 = pk.get("base")
			if _seg_dist(Vector3(pb.x, a.y, pb.z), Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, b.z)) <= near:
				(fz["top"] as Array).append(pk)
				# 往前、斜 25° 倒向地裂那条线：正对镜头往前倒只看得见山底（一块黑板），斜着倒看得见山的侧影；倒下那片仍罩着线上前方
				var right := dir.cross(Vector3.UP).normalized()
				var off := (pb - from).dot(right)
				_topple(pk, dir.rotated(Vector3.UP, 0.44 * (1.0 if off >= 0.0 else -1.0)), aw)
		if d1 >= float(fz["len"]):
			_fis.remove_at(k)


static func _fis_fx(a: Vector3, b: Vector3, aw: bool, w: float, ring: bool) -> void:
	if not SyFx.ok():
		return
	SyFx.fissure_step(a, b, aw, w)
	if ring:
		CgFx.ring_warp(b + Vector3.UP * 0.1, Vector3.UP, w * 2.2, SyFx.rock(aw), 0.3, 0.05)


func _topple(pk: Node3D, dir: Vector3, aw: bool) -> void:
	var pb: Vector3 = pk.get("base")
	var top_y := pb.y + float(pk.get("height"))
	var pr := SyPeak.RADIUS * (0.55 if bool(pk.get("mini")) else 1.0)
	var land: Vector3 = pk.call("topple", dir)
	HeroFx.send(player, FX_TOPPLE, pb, dir, float(int(pk.get("pid")) % 200))
	_st("topples", 1)
	# 站在山顶上的人（2026-12-03）：地裂只走地面、打不到高处，但山一倒，脚下没了 —— 跟着摔下来、挨山倒那一下，往倒的方向甩出去。
	# 按倒下那一刻在山顶范围里的人算（山顶 ±，脚踩在顶上 / 贴着顶面浮着都算）；砸地那一下不再重复算他。
	var thrown := {}
	_after(0.15, func() -> void:
		var n0 := 0
		for e: Node3D in _foes():
			var ep := Proj.aim_of(e)
			var dy := ep.y - top_y
			if Vector2(ep.x - pb.x, ep.z - pb.z).length() <= pr + Proj.body_r(e) and dy > -1.2 and dy < 3.0:
				thrown[e.get_instance_id()] = true
				if _strike(e, TOPPLE_U, {"kb": 10.0, "stun": 0.6, "pstun": 0.45, "dir": (dir + Vector3.UP * 0.6).normalized()}):
					n0 += 1
		_st("topple_top", n0))
	_after(0.42, func() -> void:
		var n := 0
		for e: Node3D in _foes():
			if thrown.has(e.get_instance_id()):
				continue
			var ep := Proj.aim_of(e)
			if Vector2(ep.x - land.x, ep.z - land.z).length() <= TOPPLE_R + Proj.body_r(e) and ep.y - land.y < 5.0:
				if _strike(e, TOPPLE_U, {"kb": 10.0, "stun": 0.6, "pstun": 0.45, "dir": (dir + Vector3.UP * 0.5).normalized()}):
					n += 1
		_st("topple_hits", n)
		Combat.hitstop(0.05 if n > 0 else 0.0)
		_cam(0.25, 0.0, 0.2)
		blast(land, 2.2, 0.6))


# ---------- Q 不动如山 / 万仞 ----------

func _q(aw: bool) -> void:
	_root_t = AQ_DUR if aw else Q_DUR
	_root_aw = aw
	_q_hits = {}
	var b := _body()
	if b != null:
		b.call("root", true)
	var g := Vector3(player.global_position.x, floor_y(player.global_position), player.global_position.z)
	SyFx.quake(g, 3.0, aw, true)
	HeroFx.send(player, FX_ROOT, g, Vector3.UP, _root_t + (1000.0 if aw else 0.0))
	var n_pk := 0
	for pk: Node3D in _my_peaks():
		n_pk += 1
		if aw:
			pk.call("grow", PEAK_H_AW)
		_peak_quake(pk, aw)
		if aw:
			var wr: WeakRef = weakref(pk)
			_after(0.6, func() -> void:
				var p2: Node3D = wr.get_ref() as Node3D
				if p2 != null and is_instance_valid(p2):
					_peak_quake(p2, true))
	stat["q_peaks"] = n_pk
	_cam(0.18, 0.0, 0.1)
	_st("q_cast", 1)


func _peak_quake(pk: Node3D, aw: bool) -> void:
	pk.call("shake")
	var pb: Vector3 = pk.get("base")
	HeroFx.send(player, FX_QUAKE, pb, Vector3.UP, Q_QUAKE_R + (1000.0 if aw else 0.0))
	var u := AQ_U if aw else Q_U
	var cap := AQ_CAP if aw else Q_CAP
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - pb.x, ep.z - pb.z).length() > Q_QUAKE_R + Proj.body_r(e) or ep.y - pb.y > 6.0:
			continue
		var key := e.get_instance_id()
		if float(_q_hits.get(key, 0.0)) + u > cap + 1e-4:
			continue
		if _strike(e, u, {"kb": 6.0, "stun": 0.45, "pstun": 0.35, "dir": ((ep - pb) * Vector3(1, 0, 1)).normalized() + Vector3.UP * 0.5}):
			_q_hits[key] = float(_q_hits.get(key, 0.0)) + u
			_st("q_hits", 1)


func _root_end(broken: bool) -> void:
	if _root_t <= 0.0:
		return
	_root_t = 0.0
	var b := _body()
	if b != null:
		b.call("root", false)
	if broken:
		_st("root_broken", 1)
		Sfx.play("guard_break", -4.0, 0.8)


# ---------- R 镇岳 ----------

func _r() -> void:
	var g := _target_ground(R_RANGE, R_AHEAD)
	var f := g - player.global_position
	f.y = 0.0
	var yaw := atan2(-f.x, -f.z) if f.length_squared() > 0.01 else player.air.face_yaw
	SyFx.shadow_sq(g, R_SIZE, R_SHADOW, false)
	HeroFx.send(player, FX_SEAL_SHADOW, g, Vector3(sin(yaw), 0.0, cos(yaw)), R_SIZE + 100.0 * roundf(R_SHADOW * 10.0))
	_leap = {"t": 0.0, "y0": player.global_position.y}
	var gs := _giant_seal(g, yaw, false)
	_seal_drop = {"t": 0.0, "g": g, "yaw": yaw, "node": weakref(gs) if gs != null else null}
	Sfx.play("thud", -2.0, 0.6)
	_st("r_cast", 1)


## 巨印：手里那方印放大到 8 米，从 20 米高处落下（只画；落地的判定在 _seal_tick）
static func _giant_seal(g: Vector3, yaw: float, aw: bool) -> Node3D:
	if not SyFx.ok():
		return null
	var ms := [SyFx.mat(aw, "rock", 0.05), SyFx.mat(aw, "seal", 0.05)]
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.add_to_group(SyFx.GROUP)
	SyFx.build(SyFx.seal_mesh(), ms, root, Vector3.ONE * R_SIZE)
	root.global_transform = Transform3D(Basis(Vector3.UP, yaw), g + Vector3.UP * (R_SIZE + 14.0))
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", g + Vector3.UP * (R_SIZE + 6.0), R_SHADOW - 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "global_position", g + Vector3.UP * (R_SIZE - 0.2), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.35)
	tw.tween_method(func(fv: float) -> void:
		for m: Variant in ms:
			SyFx.set_fade(m as ShaderMaterial, fv), 1.0, 0.0, 0.3)
	tw.tween_callback(root.queue_free)
	return root


func _leap_tick(cdt: float) -> void:
	_leap["t"] = float(_leap["t"]) + cdt
	var u := clampf(float(_leap["t"]) / R_RISE_T, 0.0, 1.0)
	var e := 1.0 - (1.0 - u) * (1.0 - u)
	var p := player.global_position
	player.global_position = Vector3(p.x, float(_leap["y0"]) + R_RISE * e, p.z)
	stat["leap_rise"] = R_RISE * e
	player.velocity = Vector3.ZERO
	player.air.drive_vel = Vector3.ZERO
	if u >= 1.0:
		_leap = {}
		_max_alt = maxf(_max_alt, R_RISE)


func _seal_tick(cdt: float) -> void:
	_seal_drop["t"] = float(_seal_drop["t"]) + cdt
	if float(_seal_drop["t"]) < R_SHADOW:
		return
	var sd := _seal_drop
	_seal_drop = {}
	var g: Vector3 = sd["g"]
	var yaw := float(sd["yaw"])
	_seal_slam_fx(g, yaw, R_SIZE, false)
	HeroFx.send(player, FX_SEAL_SLAM, g, Vector3(sin(yaw), 0.0, cos(yaw)), R_SIZE)
	var b := Basis(Vector3.UP, yaw)
	var n := 0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		var rel := b.inverse() * (ep - g)
		if absf(rel.x) > R_SIZE * 0.5 + Proj.body_r(e) + 0.3 or absf(rel.z) > R_SIZE * 0.5 + Proj.body_r(e) + 0.3 or rel.y > 6.5 or rel.y < -1.5:
			continue
		if _strike(e, R_U, {"kb": 16.0, "stun": 0.9, "pstun": 0.7, "heavy": true, "launch": "up", "dir": Vector3.UP}):
			n += 1
	if g.y - floor_y(g) < 0.5:
		blast(g, 3.5, 1.0)
	# 印痕四角各拱一座山（缝约 2.6 米）
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * float(k) + yaw
		var cp := g + Vector3(sin(a), 0.0, cos(a)) * R_CORNER * 1.414
		_peak_new(Vector3(cp.x, floor_y(cp), cp.z), R_PEAK_H, R_PEAK_LIFE, false, false, false)
	Combat.hitstop(0.09)
	_cam(0.45, 7.0, 0.3)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(0.7)
	stat["r_hits"] = n
	_st("r_land", 1)


static func _seal_slam_fx(g: Vector3, yaw: float, size: float, aw: bool) -> void:
	if not SyFx.ok():
		return
	SyFx.slam(g, size * 0.6, aw)
	SyFx.stamp(g, yaw, size * 0.95, 1.6, aw)


# ---------- 终结 泰山压顶 ----------

func _fin_go() -> void:
	var g := _target_ground(F_RANGE, R_AHEAD)
	var mt := _fin_mount(g, F_DROP_T, true)
	HeroFx.send(player, FX_FIN_MOUNT, g, Vector3.UP, F_DROP_T)
	_fin = {"g": g, "t": 0.0, "node": weakref(mt) if mt != null else null}
	Sfx.fin("zhenyue_shanyin", F_DROP_T)
	_cam(0.2, 0.0, 0.0)
	_st("fin_cast", 1)


## 大山：峰网格放大（底宽约 16 米、高 16 米），头上 20 米凭空现形、方影越压越大，drop 秒后压下（只画）
static func _fin_mount(g: Vector3, drop: float, aw: bool) -> Node3D:
	if not SyFx.ok():
		return null
	SyFx.shadow_sq(g, F_R * 2.0, drop, aw)
	QiFx.wave(g + Vector3.UP * 0.3, F_R * 1.6, SyFx.rock(aw), drop, true, 0.05)
	SyFx.crack_ring(g, F_R, drop, aw)
	var ms := [SyFx.mat(aw, "rock", 0.08), SyFx.mat(aw, "seal", 0.08)]
	var root := Node3D.new()
	Vfx.root.add_child(root)
	root.add_to_group(SyFx.GROUP)
	SyFx.build(SyFx.peak_mesh(), ms, root, Vector3(13.0, 16.0, 13.0))
	root.global_position = g + Vector3.UP * 20.0
	root.scale = Vector3.ONE * 0.3
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "global_position", g + Vector3.UP * 16.0, maxf(drop - 0.55, 0.05))
	tw.tween_property(root, "global_position", g + Vector3.UP * -0.5, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.5)
	tw.tween_property(root, "global_position", g + Vector3.UP * -16.0, 0.6).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(func(fv: float) -> void:
		for m: Variant in ms:
			SyFx.set_fade(m as ShaderMaterial, fv), 1.0, 0.0, 0.6)
	tw.tween_callback(root.queue_free)
	return root


func _fin_tick(cdt: float) -> void:
	_fin["t"] = float(_fin["t"]) + cdt
	if float(_fin["t"]) < F_DROP_T + 0.2:
		return
	var g: Vector3 = _fin["g"]
	_fin = {}
	var n := 0
	var tot := 0.0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > F_R + Proj.body_r(e) or ep.y - g.y > 10.0 or ep.y < g.y - 2.0:
			continue
		var d := Vector3(ep.x - g.x, 0.0, ep.z - g.z)
		if _strike(e, F_U, {"kb": 18.0, "stun": 1.2, "pstun": 0.8, "heavy": true, "brk": true, "launch": "up",
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) + Vector3.UP * 0.8).normalized()}):
			n += 1
			tot += F_U
	_fin_crush_fx(g, F_R)
	HeroFx.send(player, FX_FIN_CRUSH, g, Vector3.UP, F_R)
	if g.y - floor_y(g) < 1.0:
		blast(g, 6.0, 1.6)
	for k in 6:
		var a := TAU * float(k) / 6.0
		var cp := g + Vector3(cos(a), 0.0, sin(a)) * F_RING
		_peak_new(Vector3(cp.x, floor_y(cp), cp.z), 3.5, 4.0, true, true, false)
	Combat.hitstop(0.13)
	_cam(0.6, 10.0, 0.4)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	SyFx.manga(g + Vector3.UP * 2.0, 0.2)
	stat["fin_hits"] = n
	stat["fin_u"] = tot
	_st("fin_land", 1)
	finish_all()


static func _fin_crush_fx(g: Vector3, r: float) -> void:
	if not SyFx.ok():
		return
	SyFx.slam(g, r, true, true)
	SyFx.stamp(g, 0.0, r * 0.9, 4.0, true)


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


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var u := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * u)


func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	d = d.normalized()
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	_jump_cd = maxf(_jump_cd - dt, 0.0)
	if _root_t > 0.0:
		_root_t = maxf(_root_t - cdt, 0.0)
		if _root_t <= 0.0:
			_root_end(false)
	if not _leap.is_empty():
		_leap_tick(cdt)
	if not _seal_drop.is_empty():
		_seal_tick(cdt)
	if not _fin.is_empty():
		_fin_tick(cdt)
	if not _fis.is_empty():
		_fis_tick(cdt)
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


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func _reset_state() -> void:
	_evs.clear()
	_fis.clear()
	_leap = {}
	_seal_drop = {}
	_fin = {}
	if _root_t > 0.0:
		_root_end(false)
	_max_alt = 0.0


func _peaks_clear() -> void:
	for pk: Node3D in _my_peaks():
		_peak_end(pk)


func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_reset_state()      # 山峰不跟着收：各自到时沉下去（泰山压顶砸完那一圈小山要留在场上）
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


static func _end_fx(c: Vector3) -> void:
	if SyFx.ok():
		QiFx.wave(c, 2.6, SyFx.rock(false), 0.25, false, 0.03)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 小工具 ----------

func _body() -> Node3D:
	return SySeal.of(player.hero) if player != null and player.hero != null else null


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
	var aw := roll >= 1000.0 and kind != FX_PEAK
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			_eat_fx(pos, aw)
		FX_END:
			_end_fx(pos)
		FX_STAMP:
			var f := Vector3(dir.x, 0.0, dir.z)
			_stamp_fx(pos, atan2(-f.x, -f.z) if f.length_squared() > 1e-4 else 0.0, int(round(v)) % 10, aw)
		FX_PEAK_WARN:
			var iv := int(round(v))
			SyFx.crack_ring(pos, float(iv % 100), float(iv / 100) * 0.1, aw)
		FX_PEAK:
			var id := int(roll / 10000.0)
			var r := fmod(roll, 10000.0)
			var paw := r >= 1000.0
			if paw:
				r -= 1000.0
			var life := float(int(r / 100.0))
			var h := fmod(r, 100.0)
			SyPeak.spawn(pos, maxf(h, 1.0), maxf(life, 1.0), paw, id, "R", dir.x > 0.5)
		FX_PEAK_END:
			var pk := SyPeak.find_near(pos, int(round(v)), 4.0)
			if pk != null:
				pk.call("end")
		FX_FISSURE:
			_fis_remote(pos, dir, v, aw)
		FX_TOPPLE:
			var pk2 := SyPeak.find_near(pos, int(round(v)), 4.0)
			if pk2 != null:
				pk2.call("topple", dir)
		FX_ROOT:
			SyFx.quake(pos, 3.0, aw, true)
		FX_QUAKE:
			var pk3 := SyPeak.find_near(pos, 0, 3.0)
			if pk3 != null:
				if aw:
					pk3.call("grow", PEAK_H_AW)
				pk3.call("shake")
			else:
				SyFx.quake(pos, v, aw, true)
		FX_SEAL_SHADOW:
			var iv2 := int(round(v))
			var sz := float(iv2 % 100)
			var tt := float(iv2 / 100) * 0.1
			SyFx.shadow_sq(pos, sz, tt, false)
			var f2 := Vector3(dir.x, 0.0, dir.z)
			_giant_seal(pos, atan2(f2.x, f2.z) if f2.length_squared() > 1e-4 else 0.0, false)
		FX_SEAL_SLAM:
			var f3 := Vector3(dir.x, 0.0, dir.z)
			_seal_slam_fx(pos, atan2(f3.x, f3.z) if f3.length_squared() > 1e-4 else 0.0, v, false)
		FX_LAND:
			SyFx.quake(pos, v, false, true)
		FX_AWK:
			_awk_fx(pos, v)
		FX_FIN_MOUNT:
			_fin_mount(pos, v, true)
		FX_FIN_CRUSH:
			_fin_crush_fx(pos, v)
		FX_JUMP:
			SyFx.quake(pos, 1.8, false, false)


## 远端的地裂：一个小节点照本机同样的速度往前画（只画）
static func _fis_remote(from: Vector3, dir: Vector3, length: float, aw: bool) -> void:
	if not SyFx.ok():
		return
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var st := {"d": 0.0, "last": 0.0}
	var drv := Node3D.new()
	drv.add_to_group(SyFx.GROUP)
	Vfx.root.add_child(drv)
	var w := AZ_W if aw else Z_W
	var tw := drv.create_tween()
	tw.tween_method(func(x: float) -> void:
		if x - float(st["last"]) >= 1.5 or x >= length - 0.01:
			_fis_fx(from + d * float(st["last"]), from + d * x, aw, w, int(x / 5.0) != int(float(st["last"]) / 5.0))
			st["last"] = x, 0.0, length, length / Z_SPEED)
	tw.tween_callback(drv.queue_free)


## 预热：岩 / 朱印两种材质（两套配色）+ 山峰网格
static func warm_nodes() -> Array:
	return SyFx.warm_nodes()
