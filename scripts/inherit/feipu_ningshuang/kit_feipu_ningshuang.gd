extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「飞瀑凝霜」的技能脚本（2026-12-02，凡阶 · 元素；设计 _tasks/inherit/feipu_ningshuang/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 FeipuNingshuangKit），air_melee._layer_moves = def_feipu_ningshuang.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里放预警 / 霜扇 / 上浪 / 水帘 / 水漫；之后的判定（瀑布落地、结霜到点冻住、
## 浪头撞人、水帘冻墙、冰河纪三段）都在 _tick 里按时间算。画面在 fn_fx.gd（本机和联机共用），水道 fn_lane.gd，湿 / 冻 fn_mark.gd，冰墙 fn_wall.gd。
##
## 核心规则「湿 → 凝霜」：水招给「湿」WET_T 秒（fn_mark 腰上一圈水 + 滴水，远端也画）；霜招打到湿的人（不在冻结免疫里）→ 先结霜 FRZ_WARN 秒（预警），
## 到点他还在原地附近（没闪走）= 冻住（PvE FRZ_T / 真人 FRZ_PT 的硬直）+ FRZ_U，之后 FRZ_IMM 秒不再冻。水落地留水道，霜扫过的水道变冰道。
## 独有 3C「踏浪冲浪」：脚下 1.5 米内是自己的水道 / 冰道（且在动）或 Q 踏浪中 → drive_move 接管：贴地 floor_y + S_H、朝摇杆加速（S_ACC）、
## 转向角速度 S_TURN（大弧线）、松手摩擦 S_FRIC；水道 16 / 冰道 20 / 踏浪 18（觉醒 22）；按跳 = 浪尖腾跃（jump_press）；cam_req 压低放宽、按转向侧倾；
## 触屏「飞」写「跃」、发 jump（btn_text / btn_act）；net_bits 第 17 位 = 冲浪中（远端脚下浪板 + 溅水）。
## 延时的东西认 _gen；传承结束时水道 / 冰墙全清、结霜待定的作废。号段 1870~1899。故意不写 class_name。

const Def := preload("res://scripts/inherit/feipu_ningshuang/def_feipu_ningshuang.gd")
const Look := preload("res://scripts/inherit/feipu_ningshuang/look_feipu_ningshuang.gd")
const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const FnLane := preload("res://scripts/inherit/feipu_ningshuang/fn_lane.gd")
const FnMark := preload("res://scripts/inherit/feipu_ningshuang/fn_mark.gd")
const FnWall := preload("res://scripts/inherit/feipu_ningshuang/fn_wall.gd")
const FnBody := preload("res://scripts/inherit/feipu_ningshuang/fn_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1870
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_FALL := FX0 + 2      # 瀑布：pos 落点（地面），roll = 半径 × 10 + 100 × 预警秒 × 20 + 1000 × 觉醒
const FX_LANE := FX0 + 3      # 水道 / 冰道一段：pos 起点，dir = 终点 − 起点，roll = 0 水 · 1 冰 + 10 × 秒数（+1000 觉醒）
const FX_FROST := FX0 + 4     # 凝霜扇面：pos 出手点，dir = 方向 × 射程，roll = 半角 + 1000 × 觉醒
const FX_WET := FX0 + 5       # 湿 / 结霜 / 冻：pos 目标，roll = 0 湿 · 1 结霜预警 · 2 冻住 + 10 × 秒数 × 10（+1000 觉醒）
const FX_WALL := FX0 + 6      # 冰墙：pos 墙底中心，dir = 朝向，roll = 宽 + 100 × 秒数（远端也放一堵实心墙）；roll = -1 = 这堵墙碎了（远端把那堵实心墙也碎掉）
const FX_FLOOD := FX0 + 7     # 冰河纪：pos 圈心，roll = 半径
const FX_CURTAIN := FX0 + 8   # 水帘：pos 帘底中心，dir = 朝向，roll = 宽 + 100 × 落下秒 × 10（+1000 觉醒）
const FX_WAVE := FX0 + 9      # 踏浪的浪头：pos 人，dir = 朝向，roll = 秒数 + 10 × 浪高（+1000 觉醒）
const FX_SPLASH := FX0 + 10   # 水花（跃下浪头 / 大浪拍下）：pos，roll = 半径 + 1000 × 觉醒
const FX_RAISE := FX0 + 11    # 冰瀑天垂的蓄势（前摇读招）：pos 人，dir = 朝向

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const WET_T := 4.0
const FRZ_WARN := 0.3
const FRZ_T := 1.2
const FRZ_PT := 0.6
const FRZ_IMM := 3.0
const FRZ_U := 0.25
const FRZ_SLIP := 3.0
const FRZ_PVP_U := 0.05       # 0 伤害的冻（冰河纪）打真人时带的一点伤害：命中包才发得出去         # 结霜期间挪开这么远 = 闪走了，不冻
const WATER_LIFE := 6.0
const ICE_LIFE := 5.0
const E_U := 0.6
const E_RANGE := 18.0
const E_FWD := 12.0
const E_R := 2.6
const E_WARN := 0.45          # 12-03 PvP 实测 0.35 → 0.45：0.35 时横走出 2.6 米圈只差 0.25 米余量，四回里挨了一回
const AE_U := 0.45
const AE_CAP := 1.0
const AE_GAP := 4.0
const AE_STEP := 0.15
const Z_U := 0.45
const Z_RANGE := 9.0
const Z_HALF := 25.0
const AZ_U := 0.6
const AZ_SPD := 36.0
const AZ_NEAR := 2.0
const AZ_FRZ := 0.6
const Q_DUR := 3.0
const Q_U := 0.35
const Q_HIT_R := 1.9
const Q_KB := 8.0
const Q_LEAP_U := 0.25
const Q_LEAP_R := 2.5
const Q_GAP := 2.5            # 踏浪身后每这么多米铺一段水道
const AQ_DUR := 5.0
const AQ_HIT_R := 2.8
const AQ_TU := 0.1
const AQ_MAX := 5
const AQ_CRASH_U := 0.4
const AQ_CRASH_R := 3.5
const R_U := 0.65
const R_AHEAD := 6.0
const R_W := 12.0
const R_H := 4.0
const R_FALL := 0.5
const R_LIFE := 4.0
const R_DEPTH := 1.6
const AR_R := 10.0
const AR_RISE := 0.6
const AR_HOLD := 0.5
const AR_U := 1.8
const AR_FRZ := 1.5
const AR_PFRZ := 0.8
# 冲浪（DESIGN 第六节；S_ACC 起点 10 → 14：1 秒内上 12）
const S_ACC := 14.0
const S_TURN := 2.2
const S_FRIC := 3.0
const S_WATER := 16.0
const S_ICE := 20.0
const S_Q := 18.0
const S_AQ := 22.0
const S_H := 0.35
const S_JUMP := 9.0
const S_G := 22.0
const S_GRACE := 0.3
const S_NEAR := 1.5
const S_ALT := 1.5
const S_AIR := 2.5            # 12-03 空中冲浪：放踏浪时离地超过这么高 = 就在这个高度冲（不往地上拽）；升 / 降键能调高度

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_U, AE_CAP], [Z_U + FRZ_U, AZ_U + FRZ_U], [Q_U + Q_LEAP_U, AQ_TU * float(AQ_MAX) + AQ_CRASH_U], [R_U + FRZ_U, AR_U]]

var _wet := {}                # id → {"wr", "t"}
var _imm := {}                # id → 冻结免疫剩几秒
var _frz := {}                # id → {"wr", "t", "pos"}：冻着的（能挪位置的按住不动）
var _pend: Array = []         # 结霜待定：[wr, 剩几秒, 原位, aw, 冻几秒, 真人冻几秒, 伤害单位]
var _lanes: Array = []        # 自己的水道 / 冰道（FnLane 节点）
var _falls: Array = []        # 等落地的瀑布
var _runs: Array = []         # 觉醒 Z：霜浪沿水道跑（[到点秒, 水道, 批号]）
var _walls: Array = []
var _curt := {}               # 冰瀑天垂：水帘落下中
var _flood := {}              # 冰河纪
var _surf := {}               # Q 踏浪 / 觉醒怒涛
var _caps := {}
var _cast_n := 0
# 冲浪
var _son := false             # 正在冲浪（drive_move 接管中）
var _sv := 0.0                # 速度（标量）
var _sh := 0.0                # 朝向（偏航）
var _sturn := 0.0             # 这一帧的转向角速度（镜头侧倾用）
var _sair := false            # 浪尖腾跃中
var _svy := 0.0
var _sgrace := 0.0
var _skind := -1              # 0 水道 · 1 冰道 · 2 踏浪
var _s_air_y := -INF          # 空中冲浪的高度（世界 y；-INF = 贴地冲浪）
var _pose_t := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _flood.is_empty():
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("fn29_ae" if aw else "fn29_e", _tgt(E_RANGE), false, false)
		1:
			return air.kit_move("fn29_az" if aw else "fn29_z", _tgt(Z_RANGE + 6.0), false, false)
		2:
			if not _surf.is_empty():
				return false
			return air.kit_move("fn29_aq" if aw else "fn29_q", _tgt(12.0), false, false)
		3:
			return air.kit_move("fn29_ar" if aw else "fn29_r", _tgt(R_AHEAD + 6.0), false, false)
	return false


## 踏浪中：Q = 跃下浪头（不走冷却）
func press(i: int) -> void:
	if i == 2 and not _surf.is_empty() and _fruit_on():
		if not _sair:
			_leap(true)
		return
	super.press(i)


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase == "start" and tag == "r":
		# 压迫六步的「蓄势」：抬手往天上一引，身后一股水往上窜（也是给对面看的读招）
		var f := _fwd_flat(_tgt(R_AHEAD + 6.0))
		FnFx.raise_fx(player.center(), f, false)
		HeroFx.send(player, FX_RAISE, player.center(), f, 0.0)
		Sfx.play("elem_water_cast", -8.0, 1.09)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_fall_cast(false)
		"ae":
			_fall_cast(true)
		"z":
			_frost_cast(false)
		"az":
			_frost_run()
		"q":
			_surf_begin(false)
		"aq":
			_surf_begin(true)
		"r":
			_curtain_begin()
		"ar":
			_flood_begin()


# ---------- 小工具 ----------

func _tgt(r: float) -> Node3D:
	var t: Variant = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t as Node3D) and Proj.aim_of(t as Node3D).distance_to(player.center()) - Proj.body_r(t as Node3D) <= r:
		return t as Node3D
	return near_target(r)


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _fwd_flat(t: Node3D = null) -> Vector3:
	var f := _flat(aim_dir(t))
	if f.length_squared() < 1e-4:
		f = _flat(player.air._fwd())
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


func _draggable(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if e is EnemyDummy:
		return int((e as EnemyDummy).kind) == 0
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return false
	var pv: Variant = e.get("puppet")
	if pv is bool and bool(pv):
		return false
	return true


func _new_cast(tag: String) -> String:
	_cast_n += 1
	if _caps.size() > 256:
		_caps.clear()
	return "%s%d" % [tag, _cast_n]


## 打一下：u 单位；cap_key / cap：同一批同一人封顶。返回 _hit_one 的结果（-1 = 没打 / 封顶了）
func _strike(e: Node3D, u: float, info: Dictionary, cap_key := "", cap := 0.0) -> int:
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return -1
	var uu := u
	var key := ""
	if cap_key != "" and cap > 0.0:
		key = "%s_%d" % [cap_key, e.get_instance_id()]
		var done := float(_caps.get(key, 0.0))
		if done >= cap - 0.001:
			return -1
		uu = minf(u, cap - done)
	var one := info.duplicate()
	one["dmg"] = units(uu)
	var ec := Proj.aim_of(e)
	if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
		var d := ec - player.center()
		one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
	one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
	var r := _hit_one(e, one)
	if r >= 0 and key != "":
		_caps[key] = float(_caps.get(key, 0.0)) + uu
	return r


# ---------- 湿 / 结霜 / 冻 ----------

func is_wet(e: Node3D) -> bool:
	return e != null and is_instance_valid(e) and _wet.has(e.get_instance_id())


func frozen_left(e: Node3D) -> float:
	if e == null or not is_instance_valid(e):
		return 0.0
	var f: Variant = _frz.get(e.get_instance_id())
	return float((f as Dictionary)["t"]) if f is Dictionary else 0.0


func _set_wet(e: Node3D, aw: bool) -> void:
	if e == null or not is_instance_valid(e):
		return
	_wet[e.get_instance_id()] = {"wr": weakref(e), "t": WET_T}
	FnMark.wet(e, WET_T, aw)
	HeroFx.send(player, FX_WET, Proj.aim_of(e), Vector3.UP, 0.0 + 10.0 * roundf(WET_T * 10.0) + (1000.0 if aw else 0.0))
	_st("wet")


## 真人 / 联机木偶正摆着招架架势：联机里打真人 _strike 总是返回 0（挡没挡是他那台机器判的），只能看他木偶的姿势（ck_parry / cg_parry）
func _guard_pose(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e) or not e.has_method("pvp_peer"):
		return false
	var rg: Variant = e.get("rig")
	if rg == null or not is_instance_valid(rg):
		return false
	var pn := str((rg as Object).get("last_name"))
	return pn.ends_with("_parry") or pn.begins_with("f_swat")      # 招架 / 招架一拨（f_swat / _m / _w）


## 霜打到 e：湿的 + 不在免疫里 = 结霜（预警）→ FRZ_WARN 秒后冻住。direct = 不预警、当场冻（冰墙冻住 / 冰河纪）。护体挡住的不冻
func _frost(e: Node3D, aw: bool, dur := FRZ_T, pdur := FRZ_PT, direct := false, u := FRZ_U) -> bool:
	if not is_wet(e) or (not direct and _guard_pose(e)):
		return false
	var id := e.get_instance_id()
	if float(_imm.get(id, 0.0)) > 0.0 or _frz.has(id):
		return false
	for p: Array in _pend:
		if (p[0] as WeakRef).get_ref() == e:
			return false
	if direct:
		_freeze_now(e, aw, dur, pdur, u)
		return true
	_pend.append([weakref(e), FRZ_WARN, e.global_position, aw, dur, pdur, u, _gen])
	FnMark.frost_warn(e, FRZ_WARN, aw)
	HeroFx.send(player, FX_WET, Proj.aim_of(e), Vector3.UP, 1.0 + 10.0 * roundf(FRZ_WARN * 10.0) + (1000.0 if aw else 0.0))
	Sfx.play("ice_form", -10.0, 1.4)
	_st("frost_warn")
	return true


func _freeze_now(e: Node3D, aw: bool, dur: float, pdur: float, u := FRZ_U) -> void:
	var id := e.get_instance_id()
	var pvp := bool(player.air._pvp(e))
	var info := {"kb": 0.0, "stun": dur, "pstun": pdur, "heavy": false, "dir": Vector3.UP, "ranged": true}
	if pvp:
		info["freeze"] = pdur      # 真人：他那边定在原地（不被推走）、自己身上结冰（hero_fx.frozen_self）
	if u > 0.0:
		_strike(e, u, info)
	elif not pvp:
		pass      # 0 伤害的冻：PvE 只按住位置（下面），不打命中包（不冒 0 的飘字）
	else:
		# 真人：带一点伤害（12-02 PvP 实测：擂台 / 联机把 0 伤害的命中包丢掉，冰河纪那一下冻根本没冻到人）
		_strike(e, FRZ_PVP_U, info)
	var real := pdur if pvp else dur
	_frz[id] = {"wr": weakref(e), "t": real, "pos": e.global_position}
	_imm[id] = FRZ_IMM + real
	_wet.erase(id)
	FnMark.freeze(e, real, aw)
	HeroFx.send(player, FX_WET, Proj.aim_of(e), Vector3.UP, 2.0 + 10.0 * roundf(real * 10.0) + (1000.0 if aw else 0.0))
	Sfx.play("ice_form", -4.0, 0.9)
	Vfx.space_ring(Proj.aim_of(e), 1.6, FnFx.pal(aw)["ice"], 0.35, 0.05)
	_st("freeze")


func _tick_status(dt: float) -> void:
	for key: Variant in _wet.keys():
		var w: Dictionary = _wet[key]
		w["t"] = float(w["t"]) - dt
		var e: Variant = (w["wr"] as WeakRef).get_ref()
		if float(w["t"]) <= 0.0 or e == null or not is_instance_valid(e):
			_wet.erase(key)
	for key2: Variant in _imm.keys():
		_imm[key2] = float(_imm[key2]) - dt
		if float(_imm[key2]) <= 0.0:
			_imm.erase(key2)
	for key3: Variant in _frz.keys():
		var f: Dictionary = _frz[key3]
		f["t"] = float(f["t"]) - dt
		var e2: Variant = (f["wr"] as WeakRef).get_ref()
		if float(f["t"]) <= 0.0 or e2 == null or not is_instance_valid(e2):
			_frz.erase(key3)
		elif _draggable(e2 as Node3D):
			(e2 as Node3D).global_position = f["pos"]      # 冻住的野怪 / 木桩按住不动
	for k in range(_pend.size() - 1, -1, -1):
		var p: Array = _pend[k]
		p[1] = float(p[1]) - dt
		if float(p[1]) > 0.0:
			continue
		_pend.remove_at(k)
		var e3: Variant = (p[0] as WeakRef).get_ref()
		if e3 == null or not is_instance_valid(e3) or not Proj.alive(e3 as Node3D) or int(p[7]) != _gen:
			continue
		if (e3 as Node3D).global_position.distance_to(p[2]) > FRZ_SLIP:
			_st("freeze_dodged")      # 结霜的 0.3 秒里闪走了
			continue
		_freeze_now(e3 as Node3D, bool(p[3]), float(p[4]), float(p[5]), float(p[6]))


# ---------- 水道 / 冰道 ----------

func lanes() -> Array:
	_lanes = _lanes.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	return _lanes


## 铺水道（from / to 任意高度，贴到地面）；返回铺了几段
func lay_lane(from: Vector3, to: Vector3, kind := 0, aw := false) -> int:
	var life := ICE_LIFE if kind == 1 else WATER_LIFE
	var segs := FnLane.lay(_gpos(from), _gpos(to), kind, life, aw)
	for s in segs:
		_lanes.append(s)
		var a: Vector3 = s.get("a")
		var b: Vector3 = s.get("b")
		HeroFx.send(player, FX_LANE, a, b - a, float(kind) + 10.0 * life + (1000.0 if aw else 0.0))
	_st("lane", segs.size())
	return segs.size()


func _ice(lane: Node, aw: bool) -> void:
	if lane == null or not is_instance_valid(lane):
		return
	var was := int(lane.get("kind"))
	lane.call("to_ice", ICE_LIFE)
	if was == 0:
		var a: Vector3 = lane.get("a")
		var b: Vector3 = lane.get("b")
		HeroFx.send(player, FX_LANE, a, b - a, 1.0 + 10.0 * ICE_LIFE + (1000.0 if aw else 0.0))
		_st("iced")


## p 脚下（水平 S_NEAR 内、离地 S_ALT 内）是不是自己的道：-1 不是 · 0 水 · 1 冰（冰优先）
func lane_under(p: Vector3) -> int:
	if p.y - floor_y(p) > S_ALT:
		return -1
	var best := -1
	for n in lanes():
		if float(n.call("dist_to", p)) <= S_NEAR:
			best = maxi(best, int(n.get("kind")))
			if best == 1:
				break
	return best


func _clear_lanes(fast := true) -> void:
	for n in _lanes:
		if is_instance_valid(n):
			n.set("life", minf(float(n.get("life")), 0.45 if fast else 1.5))
	_lanes.clear()


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	FnFx.eat_burst(player.center(), aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_water_cast", -8.0, 1.03)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	FnFx.eat_burst(player.center(), _look_aw())


# ---------- E 飞瀑 / 觉醒 E 天河倒悬 ----------

func _fall_cast(aw: bool) -> void:
	var t := _tgt(E_RANGE)
	var f := _fwd_flat(t)
	var g: Vector3
	if t != null:
		g = _gpos(t.global_position)
	else:
		g = _gpos(player.global_position + f * E_FWD)
	var pts: Array = [g]
	if aw:
		pts = [g - f * AE_GAP, g, g + f * AE_GAP]
	var key := _new_cast("ae" if aw else "e")
	var prev := _gpos(player.global_position)
	for k in pts.size():
		var p: Vector3 = pts[k]
		p = _gpos(p)
		var warn := E_WARN + AE_STEP * float(k)
		FnFx.warn(p, E_R, warn, aw)
		FnFx.waterfall(p, E_R, warn, aw)
		HeroFx.send(player, FX_FALL, p, Vector3.UP, roundf(E_R * 10.0) + 100.0 * roundf(warn * 20.0) + (1000.0 if aw else 0.0))
		_falls.append({"g": p, "t": warn, "aw": aw, "key": key, "u": AE_U if aw else E_U, "cap": AE_CAP if aw else E_U, "gen": _gen})
		lay_lane(prev, p, 0, aw)
		prev = p
	Sfx.play("elem_water_cast", -10.0, 0.94)
	_st("ae" if aw else "e")


func _tick_falls(dt: float) -> void:
	for fl: Dictionary in _falls.duplicate():
		if int(fl["gen"]) != _gen:
			_falls.erase(fl)
			continue
		fl["t"] = float(fl["t"]) - dt
		if float(fl["t"]) > 0.0:
			continue
		_falls.erase(fl)
		var g: Vector3 = fl["g"]
		var aw := bool(fl["aw"])
		var hits := 0
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var d := _flat(ec - g)
			if d.length() > E_R + Proj.body_r(e) or ec.y - g.y > 6.0 or ec.y < g.y - 1.5:
				continue
			var out := (d.normalized() if d.length() > 0.05 else _fwd_flat()) + Vector3.UP * 0.2
			if _strike(e, float(fl["u"]), {"kb": 5.0, "stun": 0.35, "pstun": 0.25, "ranged": true, "dir": out.normalized()}, str(fl["key"]), float(fl["cap"])) >= 0:
				hits += 1
				_set_wet(e, aw)
		blast(g, 1.3, 0.3)
		_st("fall_n")
		player.cam.add_trauma(0.1 if hits == 0 else 0.18)
		Sfx.play("inh_feipu_ningshuang_sig", -1.0)
		if hits > 0:
			Combat.hitstop(0.03, 0.02)
			_st("fall_hit")


# ---------- Z 凝霜刺 / 觉醒 Z 万里凝霜 ----------

func _frost_cast(aw: bool, u := Z_U) -> void:
	var t := _tgt(Z_RANGE + 6.0)
	var f := _fwd_flat(t)
	var o := player.center()
	var key := _new_cast("z")
	var hits := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := _flat(ec - o)
		if d.length() > Z_RANGE + Proj.body_r(e) or absf(ec.y - o.y) > 4.0:
			continue
		if d.length() > 0.8 and rad_to_deg(f.angle_to(d.normalized())) > Z_HALF + rad_to_deg(atan2(Proj.body_r(e), d.length())):
			continue
		var wet := is_wet(e)
		if _strike(e, u, {"kb": 3.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": (d.normalized() + Vector3.UP * 0.2).normalized()}, key, u) >= 0:
			hits += 1
			if wet:
				_frost(e, aw)
	# 扇面里的水道变冰道
	for n in lanes():
		var m: Vector3 = n.call("mid")
		var dm := _flat(m - o)
		if dm.length() <= Z_RANGE + 1.5 and (dm.length() < 1.5 or rad_to_deg(f.angle_to(dm.normalized())) <= Z_HALF + 12.0):
			_ice(n, aw)
	FnFx.frost_fan(o, f, Z_RANGE, Z_HALF, aw)
	HeroFx.send(player, FX_FROST, o, f * Z_RANGE, Z_HALF + (1000.0 if aw else 0.0))
	player.cam.add_trauma(0.12)
	Sfx.play("ice_spike", -5.0, 1.0)
	_st("z_hit" if hits > 0 else "z_miss")


## 觉醒 Z：霜浪沿所有水道跑一遍（离人近的先到，AZ_SPD 米 / 秒）；没有水道 = 觉醒版的凝霜刺
func _frost_run() -> void:
	var ls := lanes()
	if ls.is_empty():
		_frost_cast(true, AZ_U)
		return
	var o := player.global_position
	var key := _new_cast("az")
	for n in ls:
		var m: Vector3 = n.call("mid")
		_runs.append([_flat(m - o).length() / AZ_SPD, weakref(n), key, _gen])
	QiFx.wave(_gpos(o) + Vector3.UP * 0.1, 4.0, FnFx.pal(true)["ice"], 0.4, false, 0.05)
	Sfx.play("elem_water_cast", -4.0, 0.97)
	Sfx.play("ice_spike", -6.0, 0.8)
	_st("az")


func _tick_runs(dt: float) -> void:
	if _runs.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for k in range(_runs.size() - 1, -1, -1):
		var r: Array = _runs[k]
		if int(r[3]) != _gen:
			_runs.remove_at(k)
			continue
		r[0] = float(r[0]) - dt
		if float(r[0]) > 0.0:
			continue
		_runs.remove_at(k)
		var n: Variant = (r[1] as WeakRef).get_ref()
		if n == null or not is_instance_valid(n):
			continue
		_ice(n as Node, true)
		var a: Vector3 = n.get("a")
		var b: Vector3 = n.get("b")
		FnFx.shatter(n.call("mid") + Vector3.UP * 0.4, 1.2, true, 0.6)
		for e in tg:
			if not Proj.alive(e):
				continue
			if float(n.call("dist_to", e.global_position)) > AZ_NEAR + 1.5 or e.global_position.y - floor_y(e.global_position) > 4.0:
				continue
			var wet := is_wet(e)
			if _strike(e, AZ_U, {"kb": 3.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": Vector3.UP}, str(r[2]), AZ_U) >= 0:
				_st("az_hit")
				if wet:
					_frost(e, true, AZ_FRZ, AZ_FRZ)
		Vfx.space_ring(a.lerp(b, 0.5) + Vector3.UP * 0.6, 1.4, FnFx.pal(true)["ice"], 0.3, 0.035)


# ---------- Q 踏浪 / 觉醒 Q 怒涛（冲浪的 3C 在下面 drive_move）----------

func surfing() -> bool:
	return _son


func surf_q() -> bool:
	return not _surf.is_empty()


func surf_info() -> Dictionary:
	return {"on": _son, "v": _sv, "h": _sh, "kind": _skind, "air": _sair, "turn": _sturn}


func _surf_begin(aw: bool) -> void:
	_surf = {"t": 0.0, "dur": AQ_DUR if aw else Q_DUR, "aw": aw, "key": _new_cast("aq" if aw else "q"), "hit": {}, "lp": _gpos(player.global_position),
			"carry": {}, "tick": 0.5, "leap": false, "gen": _gen}
	_sv = maxf(_flat(player.velocity).length(), 8.0)
	_sh = player.air.face_yaw if player.air.has_face else player.cam.yaw
	# 空中冲浪（12-03 用户：「如果玩家在空中，也要支持空中冲浪」）：离地够高就在当前高度冲，不往地上拽
	var gy := floor_y(player.global_position)
	_s_air_y = player.global_position.y if player.global_position.y - gy > S_AIR else -INF
	var b := FnBody.of(player.hero)
	if b != null:
		b.call("show_wave", (AQ_DUR if aw else Q_DUR), 3.5 if aw else 2.0, aw)
	HeroFx.send(player, FX_WAVE, player.center(), Vector3(-sin(_sh), 0.0, -cos(_sh)), (AQ_DUR if aw else Q_DUR) + 10.0 * (3.5 if aw else 2.0) + (1000.0 if aw else 0.0))
	FnFx.splash(_gpos(player.global_position), 2.2, aw, 0.8)
	Sfx.play("elem_water_cast", -4.0, 0.91)
	player.cam.add_trauma(0.12)
	_st("q")


func _surf_end() -> void:
	if _surf.is_empty():
		return
	var aw := bool(_surf["aw"])
	if aw:
		# 怒涛收尾：大浪拍下
		var c := player.center()
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or Proj.aim_of(e).distance_to(c) > AQ_CRASH_R + Proj.body_r(e):
				continue
			if _strike(e, AQ_CRASH_U, {"kb": 10.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "ranged": true}, str(_surf["key"]) + "c", AQ_CRASH_U) >= 0:
				_set_wet(e, true)
		var cg := _surf_ground(c)
		FnFx.splash(cg, AQ_CRASH_R, true, 1.3)
		HeroFx.send(player, FX_SPLASH, cg, Vector3.UP, AQ_CRASH_R + 1000.0)
		player.cam.add_trauma(0.3)
		Sfx.play("fist_boom", -6.0, 1.2)
		_st("aq_crash")
	var b := FnBody.of(player.hero)
	if b != null:
		b.call("show_wave", 0.0, 0.0, aw)
	_surf = {}
	_s_air_y = -INF
	_st("q_end")


## 浪拍下 / 落浪的那个「地面」：贴地冲浪 = 脚下的地；空中冲浪 = 人脚下这一片浪（就在人的高度）
func _surf_ground(c: Vector3) -> Vector3:
	if _s_air_y > -INF:
		return Vector3(c.x, minf(c.y, player.global_position.y), c.z)
	return _gpos(c)


## 冲浪贴着的那一层：贴地 = 地面 + S_H；空中冲浪 = 记下的高度（不低于贴地那一层）
func _surf_base(fy: float) -> float:
	return maxf(_s_air_y, fy + S_H) if _s_air_y > -INF else fy + S_H


## 跃下浪头 / 浪尖腾跃
func _leap(from_q: bool) -> void:
	_sair = true
	_svy = S_JUMP
	if from_q and not _surf.is_empty():
		_surf["leap"] = true
	FnFx.splash(_gpos(player.global_position), 1.4, _look_aw(), 0.6)
	Sfx.play("elem_water_cast", -8.0, 0.94)
	_st("leap")


func _leap_land() -> void:
	_sair = false
	_svy = 0.0
	_st("land")
	if not _surf.is_empty() and bool(_surf["leap"]):
		var aw := bool(_surf["aw"])
		var g := _surf_ground(player.global_position)
		for e in Proj.targets(player.get_tree()):
			var ey := Proj.aim_of(e).y - g.y
			if not Proj.alive(e) or _flat(Proj.aim_of(e) - g).length() > Q_LEAP_R + Proj.body_r(e) or ey > 4.0 or (_s_air_y > -INF and ey < -3.0):
				continue
			if _strike(e, Q_LEAP_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "ranged": true}, str(_surf["key"]) + "l", Q_LEAP_U) >= 0:
				_set_wet(e, aw)
		FnFx.splash(g, Q_LEAP_R, aw, 1.0)
		HeroFx.send(player, FX_SPLASH, g, Vector3.UP, Q_LEAP_R + (1000.0 if aw else 0.0))
		player.cam.add_trauma(0.15)
		_st("q_leap_land")
		_surf_end()
	else:
		FnFx.splash(_gpos(player.global_position), 1.2, _look_aw(), 0.5)


func _tick_surfq(dt: float) -> void:
	if _surf.is_empty():
		return
	if int(_surf["gen"]) != _gen or player.dead:
		_surf_end()
		return
	_surf["t"] = float(_surf["t"]) + dt
	var aw := bool(_surf["aw"])
	if float(_surf["t"]) >= float(_surf["dur"]) and not _sair:
		_surf_end()
		return
	var c := player.center()
	var hd := Vector3(-sin(_sh), 0.0, -cos(_sh))
	var hr := AQ_HIT_R if aw else Q_HIT_R
	var hitmap: Dictionary = _surf["hit"]
	var carry: Dictionary = _surf["carry"]
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		# 水平距离 + 上下 2.5 米的余量（冲浪贴着起伏的地走，3D 距离在坡上会擦过去）
		var dfl := _flat(ec - (c + hd * 0.6))
		if dfl.length() > hr + Proj.body_r(e) or absf(ec.y - c.y) > 2.5:
			continue
		var id := e.get_instance_id()
		if hitmap.has(id):
			continue
		hitmap[id] = true
		var side := hd.cross(Vector3.UP).normalized() * signf(hd.cross(Vector3.UP).dot(ec - c) + 0.001)
		var info := {"kb": 3.0 if aw else Q_KB, "stun": 0.45, "pstun": 0.35, "ranged": true, "dir": (hd + side * 0.6 + Vector3.UP * 0.3).normalized()}
		if _strike(e, Q_U, info, str(_surf["key"]), Q_U) >= 0:
			_set_wet(e, aw)
			_st("q_hit")
			if aw:
				carry[id] = weakref(e)
	# 怒涛：卷着走 + 每 0.5 秒一下
	if aw and not carry.is_empty():
		_surf["tick"] = float(_surf["tick"]) - dt
		var tick := float(_surf["tick"]) <= 0.0
		if tick:
			_surf["tick"] = 0.5
		var k := 0
		for id2: Variant in carry.keys():
			var e2: Variant = (carry[id2] as WeakRef).get_ref()
			if e2 == null or not is_instance_valid(e2) or not Proj.alive(e2 as Node3D):
				carry.erase(id2)
				continue
			# 真人 / 联机木偶卷不走（只能靠击退往前推）：被浪甩下了（离浪头远了）就不再算「卷着」，不能隔空一直挨
			if not _draggable(e2 as Node3D) and Proj.aim_of(e2 as Node3D).distance_to(c) > hr + 2.5:
				carry.erase(id2)
				continue
			if _draggable(e2 as Node3D):
				var side2 := hd.cross(Vector3.UP).normalized() * (float(k % 2) * 2.0 - 1.0) * 0.8
				var want := player.global_position + hd * 1.8 + side2
				want.y = maxf(floor_y(want), player.global_position.y - 0.2)
				(e2 as Node3D).global_position = (e2 as Node3D).global_position.lerp(want, minf(1.0, dt * 10.0))
			if tick:
				if _strike(e2 as Node3D, AQ_TU, {"kb": 4.0 if not _draggable(e2 as Node3D) else 0.0, "stun": 0.5, "pstun": 0.35, "ranged": true, "dir": (hd + Vector3.UP * 0.2).normalized()},
						str(_surf["key"]) + "t", AQ_TU * float(AQ_MAX)) >= 0:
					_st("aq_tick")
			k += 1
	# 身后一路水道
	var lp: Vector3 = _surf["lp"]
	var g := _gpos(player.global_position)
	if _flat(g - lp).length() >= Q_GAP:
		if player.global_position.y - g.y < 3.0:
			lay_lane(lp, g, 0, aw)
		_surf["lp"] = g


# ---------- 3C：冲浪 ----------

## 现在用什么冲浪：-1 不冲 · 0 水道 · 1 冰道 · 2 踏浪
func _surf_src(dt: float) -> int:
	if not _fruit_on() or player.dead:
		return -1
	if not _surf.is_empty():
		return 2
	var moving := stick().length() > 0.2 or _sv > 2.0
	var k := lane_under(player.global_position)
	if k >= 0 and (moving or _son):
		_sgrace = S_GRACE
		return k
	if _son and _sgrace > 0.0 and player.global_position.y - floor_y(player.global_position) < S_AIR:      # 下了水道的那点余量只在贴地时给（空中冲浪收了就放手，别往地上拽）
		_sgrace -= dt
		return _skind
	return -1


func drive_move(dt: float, _want: Vector3) -> Variant:
	var src := _surf_src(dt)
	if src < 0 and not _sair:
		if _son:
			_surf_off()
		return null
	if not _son:
		_surf_on(src)
	_skind = src if src >= 0 else _skind
	var aw := not _surf.is_empty() and bool(_surf["aw"])
	var cap := S_WATER
	match _skind:
		1:
			cap = S_ICE
		2:
			cap = S_AQ if aw else S_Q
	var sd := stick_dir(true)
	var steering := sd.length() > 0.2
	var h0 := _sh
	if steering:
		var want_h := atan2(-sd.x, -sd.z)
		var dh := wrapf(want_h - _sh, -PI, PI)
		_sh = wrapf(_sh + clampf(dh, -S_TURN * dt, S_TURN * dt), -PI, PI)
	if steering or _skind == 2:
		_sv = move_toward(_sv, cap, S_ACC * dt)
	else:
		_sv = move_toward(_sv, 0.0, S_FRIC * dt)
	_sv = minf(_sv, cap)
	_sturn = wrapf(_sh - h0, -PI, PI) / maxf(dt, 1e-4)
	var fy := floor_y(player.global_position)
	if _s_air_y > -INF and not _sair:
		# 空中冲浪：升 / 降（空战里的上下键）慢慢调高度；不低于贴地那一层
		_s_air_y = maxf(_s_air_y + clampf(_want.y / maxf(Player.AIR_SPEED, 1.0), -1.0, 1.0) * 6.0 * dt, fy + S_H)
	var base := _surf_base(fy)
	var vy: float
	if _sair:
		_svy -= S_G * dt
		vy = _svy
		if player.global_position.y + vy * dt <= base and _svy < 0.0:
			_leap_land()
			vy = (base - player.global_position.y) / maxf(dt, 1e-3)
	else:
		vy = clampf((base - player.global_position.y) * 10.0, -14.0, 14.0)
	player.air.face_yaw = _sh
	player.air.has_face = true
	_pose_t -= dt
	if _pose_t <= 0.0:
		_pose_t = 0.3
		var rig: Variant = player.air.get("rig")
		if rig != null and is_instance_valid(rig) and str((rig as Object).get("last_name")) != "fn29_surf" and int(player.air.state) == int(player.air.A.IDLE):
			(rig as Object).call("play", "fn29_surf")
	var hd := Vector3(-sin(_sh), 0.0, -cos(_sh))
	return Vector3(hd.x * _sv, vy, hd.z * _sv)


func _surf_on(src: int) -> void:
	_son = true
	_skind = src
	var hv := _flat(player.velocity)
	if hv.length() > 1.0:
		_sh = atan2(-hv.x, -hv.z)
		_sv = maxf(_sv, hv.length())
	elif _surf.is_empty():
		_sh = player.cam.yaw
	var b := FnBody.of(player.hero)
	if b != null:
		b.call("set_surf", true)
	_pose_t = 0.0
	_st("surf_on")


func _surf_off() -> void:
	_son = false
	_sair = false
	_skind = -1
	_sv = 0.0
	_sturn = 0.0
	var b := FnBody.of(player.hero)
	if b != null:
		b.call("set_surf", false)
	_st("surf_off")


func jump_press() -> bool:
	if not _fruit_on() or (not _son and _surf.is_empty()) or _sair:
		return false
	_leap(not _surf.is_empty())
	return true


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _flood.is_empty():
		return {"dist": 1.45, "height": 1.0, "fov": 6.0, "rate": 3.0}
	if _son:
		return {"height": -0.35, "dist": 1.1, "fov": 8.0, "roll": clampf(-_sturn * 0.08, -0.12, 0.12), "rate": 5.0}
	return {}


func touch_text(i: int) -> String:
	if i == 2 and not _surf.is_empty():
		return "跃"
	return super.touch_text(i)


func btn_text(id: String) -> String:
	if id == "move" and (_son or not _surf.is_empty()):
		return "跃"
	return ""


func btn_act(id: String) -> String:
	if id == "move" and (_son or not _surf.is_empty()):
		return "jump"
	return ""


func net_bits() -> int:
	return FORM_FLAG if _son else 0


# ---------- R 冰瀑天垂 ----------

func _curtain_begin() -> void:
	var t := _tgt(R_AHEAD + 6.0)
	var f := _fwd_flat(t)
	var c := _gpos(player.global_position + f * R_AHEAD)
	_curt = {"c": c, "f": f, "t": R_FALL, "aw": false, "gen": _gen}
	FnFx.curtain(c, f, R_W, 10.0, R_FALL, false)
	HeroFx.send(player, FX_CURTAIN, c, f, R_W + 100.0 * roundf(R_FALL * 10.0))
	QiFx.wave(c + Vector3.UP * 0.1, R_W * 0.55, FnFx.main(false), R_FALL, true, 0.04)
	Sfx.play("elem_water_cast", -4.0, 0.88)
	_st("r")


func _tick_curtain(dt: float) -> void:
	if _curt.is_empty():
		return
	if int(_curt["gen"]) != _gen:
		_curt = {}
		return
	_curt["t"] = float(_curt["t"]) - dt
	if float(_curt["t"]) > 0.0:
		return
	var c: Vector3 = _curt["c"]
	var f: Vector3 = _curt["f"]
	var aw := bool(_curt["aw"])
	_curt = {}
	var x := Vector3.UP.cross(f).normalized()
	var hit: Array = []
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - c
		var along := d.dot(f)
		var lat := d.dot(x)
		if absf(along) > R_DEPTH + Proj.body_r(e) or absf(lat) > R_W * 0.5 + Proj.body_r(e) or d.y > R_H + 2.0 or d.y < -1.5:
			continue
		if _strike(e, R_U, {"kb": 3.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": (f + Vector3.UP * 0.2).normalized()}) >= 0:
			_set_wet(e, aw)
			if not _guard_pose(e):
				hit.append(e)      # 护体挡住帘子的：湿了，但不在冻成墙那一下冻住
	var w := FnWall.make(c, f, R_W, R_H, R_LIFE, aw)
	if w != null:
		_walls.append(w)
	HeroFx.send(player, FX_WALL, c, f, R_W + 100.0 * R_LIFE + (1000.0 if aw else 0.0))
	for e2 in hit:
		_frost(e2 as Node3D, aw, FRZ_T, FRZ_PT, true)
	# 冻住那一下：一道白光从下往上 + 立着的空间波动沿墙排开
	var n := 2 if Vfx.lite else 4
	for i in n:
		CgFx.ring_warp(c + x * lerpf(-R_W * 0.35, R_W * 0.35, float(i) / float(n - 1)) + Vector3.UP * 2.0, f, 2.2, FnFx.pal(aw)["ice"], 0.4, 0.05)
	player.cam.add_trauma(0.3)
	if not hit.is_empty():
		Combat.hitstop(0.05, 0.03)
	Sfx.play("ice_form", -3.0, 0.7)
	_st("wall")


## 本机的冰墙全碎掉，远端那几堵实心墙也一起碎（12-02 PvP 实测：原来远端的墙要等满 4 秒才没，对面会撞上放招的人这边已经没有的墙）
func _break_walls() -> void:
	for w in walls():
		HeroFx.send(player, FX_WALL, (w as Node3D).global_position, Vector3.UP, -1.0)
		w.call("brk")


func walls() -> Array:
	_walls = _walls.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion() and not bool((n as Node).get("_broke")))
	return _walls


# ---------- 觉醒 R 冰河纪（终结）----------

func _flood_begin() -> void:
	var c := _gpos(player.global_position)
	_flood = {"t": 0.0, "c": c, "ph": 0, "gen": _gen}
	FnFx.flood(c, AR_R, AR_RISE, AR_HOLD, true)
	HeroFx.send(player, FX_FLOOD, c, Vector3.UP, AR_R)
	Sfx.play("elem_water_cast", -2.0, 0.88)
	Sfx.fin("feipu_ningshuang", AR_RISE + AR_HOLD)
	player.cam.add_trauma(0.2)
	_st("ar")


func _tick_flood(dt: float) -> void:
	if _flood.is_empty():
		return
	if int(_flood["gen"]) != _gen or player.dead:
		_flood = {}
		return
	_flood["t"] = float(_flood["t"]) + dt
	var c: Vector3 = _flood["c"]
	var t := float(_flood["t"])
	var tg := Proj.targets(player.get_tree())
	if int(_flood["ph"]) == 0 and t >= AR_RISE:
		_flood["ph"] = 1
		for e in tg:
			if not Proj.alive(e) or _flat(Proj.aim_of(e) - c).length() > AR_R + Proj.body_r(e) or Proj.aim_of(e).y - c.y > 6.0:
				continue
			_set_wet(e, true)
			_frost(e, true, AR_FRZ, AR_PFRZ, true, 0.0)
		player.cam.add_trauma(0.25)
		Sfx.play("ice_form", -2.0, 0.6)
	elif int(_flood["ph"]) == 1 and t >= AR_RISE + AR_HOLD:
		_flood = {}
		var hits := 0
		for e in tg:
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var d := ec - c
			if _flat(d).length() > AR_R + Proj.body_r(e) or d.y > 6.0:
				continue
			var info := {"dmg": units(AR_U), "kb": 14.0, "stun": 0.9, "pstun": 0.7, "heavy": true, "brk": true, "launch": "up", "ranged": true,
					"dir": (_flat(d).normalized() + Vector3.UP * 0.9).normalized(), "contact": ec}
			if _hit_one(e, info) >= 0:
				hits += 1
		blast(c, 3.5, 1.2)
		FnFx.manga(c + Vector3.UP * 1.0)
		player.cam.slam(0.8)
		player.cam.impact(0.35)
		player.cam.add_trauma(0.6)
		Combat.hitstop(0.1, 0.05)
		Sfx.play("ice_shatter", -2.0, 0.7)
		Sfx.play("quake", -6.0, 0.9)
		_st("ar_hit" if hits > 0 else "ar_miss")
		_clear_lanes(true)
		_break_walls()
		finish_all()


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	var cdt := Combat.cdt(dt)
	_tick_status(cdt)
	_tick_falls(cdt)
	_tick_runs(cdt)
	_tick_curtain(cdt)
	_tick_surfq(cdt)
	_tick_flood(cdt)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	if _son:
		_surf_off()
	_surf = {}
	_reset_state()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_clear_lanes(true)
	_break_walls()
	_walls.clear()
	_wet.clear()
	_imm.clear()
	_frz.clear()
	_pend.clear()
	_falls.clear()
	_runs.clear()
	_curt = {}
	_flood = {}
	_caps.clear()
	_sair = false
	_sv = 0.0
	_s_air_y = -INF


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套函数）----------

static func _near_body(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	var cands: Array = []
	for g in ["player", "remote_players"]:
		cands.append_array(tree.get_nodes_in_group(g))
	cands.append_array(Proj.targets(tree))
	for n in cands:
		var e := n as Node3D
		if e == null or not is_instance_valid(e) or not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(pos) - Proj.body_r(e)
		if d < bd:
			bd = d
			best = e
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not FnFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			FnFx.eat_burst(pos, aw)
		FX_END:
			FnFx.splash(pos, 1.6, false, 0.6)
		FX_FALL:
			var r := fmod(v, 100.0) / 10.0
			var warn := floorf(v / 100.0) / 20.0
			FnFx.warn(pos, maxf(r, 0.5), maxf(warn, 0.05), aw)
			FnFx.waterfall(pos, maxf(r, 0.5), maxf(warn, 0.05), aw)
		FX_LANE:
			var k := int(fmod(v, 10.0))
			var life := maxf(floorf(v / 10.0), 0.5)
			if k == 1:
				FnLane.ice_at(pos, pos + dir, life, aw)
			else:
				FnLane.make(pos, pos + dir, 0, life, aw)
		FX_FROST:
			FnFx.frost_fan(pos, dir, maxf(dir.length(), 2.0), maxf(v, 5.0), aw)
		FX_WET:
			var stt := int(fmod(v, 10.0))
			var secs := floorf(v / 10.0) / 10.0
			var host := _near_body(pos, 2.0)
			if host != null:
				match stt:
					0:
						FnMark.wet(host, secs, aw)
					1:
						FnMark.frost_warn(host, secs, aw)
					2:
						FnMark.freeze(host, secs, aw)
		FX_WALL:
			if v < 0.0:
				for n in Vfx.root.get_tree().get_nodes_in_group("fn29_wall"):
					if is_instance_valid(n) and (n as Node3D).global_position.distance_to(pos) < 1.5:
						n.call("brk")
			else:
				FnWall.make(pos, dir, maxf(fmod(v, 100.0), 1.0), R_H, maxf(floorf(v / 100.0), 0.5), aw)
		FX_FLOOD:
			FnFx.flood(pos, maxf(v, 1.0), AR_RISE, AR_HOLD, true)
		FX_CURTAIN:
			FnFx.curtain(pos, dir, maxf(fmod(v, 100.0), 1.0), 10.0, maxf(floorf(v / 100.0) / 10.0, 0.1), aw)
		FX_WAVE:
			var host2 := _near_body(pos, 2.5)
			var b := FnBody.of(host2) if host2 != null else null
			if b == null and host2 != null and host2.get("hero") is Node3D:
				b = FnBody.of(host2.get("hero") as Node3D)
			if b != null:
				b.call("show_wave", fmod(v, 10.0), maxf(floorf(v / 10.0), 1.0), aw)
		FX_SPLASH:
			FnFx.splash(pos, maxf(v, 0.5), aw, 1.0)
		FX_RAISE:
			FnFx.raise_fx(pos, dir, aw)


## 预热：水（带子 / 外壳）、冰（贴地 / 立体）
static func warm_nodes() -> Array:
	return FnFx.warm_nodes()
