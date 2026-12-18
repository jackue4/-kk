extends RefCounted
## 雷神宙斯 · 模块 lz_final：终结「神王裁决」（觉醒 R）+ 登场演出的自定义画面 cine_fx（DESIGN 第七节「终结流程」、第八节）。
## 这个模块是懒加载的（lz_ids.MODS_LAZY）：登场演出那一下 kit.cine_fx → ask("final") 才把它建出来，开机预热不读它。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、存对象用 WeakRef、判定不依赖画面节点）。
## 这里不用 kit.after：整套流程是自己的状态机，每帧在 tick 里走（传承被清 / 招被打断时一个 abort() 全收，不留延时回调）。
## 这个模块在所有「取第一个」的顺序里排第一（按键 / 镜头 / 位移 / 受击都先问它）。
##
## 一、终结流程（一条长招 lz48_ar 接住玩家；全程 player.set_invuln + air._iframe，每帧把 air.awake_t 续到「剩余 + FIN_AWAKE_PAD」）
##   RISE 升空（战斗时钟，FIN_RISE_T 秒升 FIN_RISE_H 米，缓出）：kit.hold_life(true) 冻结锚点 / 雷影寿命、挂起主矛自动回手；记下起手朝向 yaw0；
##        cm.lock_turn = false（结束还原）；天色再暗一档；FIN_FRAME1_AT 出冲击帧 1 + 题字「神王裁决」；头顶凝出 14 米巨矛（纯画面，不动主矛状态）。
##   CTRL 操控（真实时间，最长 FIN_CTRL 秒；起手时 FIN_REAL_R 米内有别的真人 = FIN_CTRL_REAL）：左摇杆按 yaw0 的方向移地上的落点圈
##        （FIN_MOVE 米 / 秒，有真人 FIN_MOVE_REAL；离人水平最远 FIN_REACH；会把圈心移出画面的那一步不走）；每 FIN_STEP 秒天再暗一档、巨矛亮一下；
##        每 FIN_ZAP_GAP 秒圈里落一道小雷（chip 0.15：单数道劈圈里的人，双数道随机落点）；场上每个锚点 / 雷影向圈拉电丝；
##        再按 R / 攻 = 提前掷；到时自动掷。这一段把 air._t 按在判定点之前（判定归这里的真实时钟管）。
##   LOCK 锁定（战斗时钟 FIN_LOCK_T = 举矛 FIN_LOCK_RAISE + 下落）：圈锁死、节点快照定下来；FIN_LOCK_RAISE 那一刻巨矛离手飞向圈心。
##   裁决（锁定满 FIN_LOCK_T）：矛体 1.4（圈里立着的圆柱，离地 FIN_COL_UP 米以内，往下砸）→ FIN_GROUND_DELAY 后落地冲击 1.6（往上掀）；
##        blast 半径 FIN_R + FIN_SAT 处卫星落雷（每 FIN_SAT_GAP 秒一处，离圈心 ≥ FIN_SAT_MIN）+ FIN_TRENCH_N 条放射 trench（一帧一条）；
##        每个冻结的节点每 FIN_CHAIN_GAP 秒向圈心补一道雷（圈里每人 +0.3，最多 FIN_CHAIN_CAP ÷ 0.3 道带伤害），雷桩引爆、雷影踩灭；
##        冲击帧 2 + hitstop FIN_STOP + fov_punch。
##   2026-12-09 改版（用户：「大招是丢下去，人不会跟着下去；雷神之矛丢下去的时候要有持续的空间裂缝划开效果，落地的地方展开一个空间裂缝，
##        持续将周围的方块、对象吸附到里面，有一种黑洞吸引力的效果，过一段时间后关闭」）：
##        人留在空中（不再人化雷追矛 / 跪压巨矛）；巨矛离手那一刻沿矛路划开一条长裂缝（lz_rift.slash，参考图二）；
##        裁决后 FIN_HOLE_AT 秒落点开裂（lz_rift.hole，照用户录屏：十字细线 → 炸开成四角星），炸开那一下巨矛被吞进去；
##        撑 FIN_HOLE_HOLD 秒：每 FIN_HOLE_PULL_GAP 秒把 FIN_HOLE_PULL_R 米里的人往圈心拉一下（fin_pull，力道按远近）、
##        每 FIN_HOLE_BLAST_GAP 秒在圈外挖一下地（真炸出来的方块碎块被碎块池的吸引点吸进裂口）；长裂缝在合拢前从人这头往落点依次合上；
##        合拢那一下 fin_close 把里面的人弹出去。镜头一直是神王视角，黑洞开着时慢慢往落点推近 FIN_HOLE_DOLLY 米。
##   收尾：裁决后 FIN_KNEEL 秒（黑洞合上之后）kit.finish_all()（觉醒收掉 → 传承结束 → kit 调所有模块的 clear）。
##   镜头「神王视角」：演出机位（cm.cine_xf）—— 固定在起手朝向上：人身后 FIN_CAM_BACK、上方 FIN_CAM_UP、俯 FIN_CAM_PITCH_DEG 度，不跟圈转；
##        人在画面正中，圈心保证在画面里（见 _vis）。演出机位被别人占着（觉醒演出还在放开）时退回软请求 IDS.FIN_CAM_SOFT。
##   abort()：统一出口（传承被清 / 招被外面结束 / 挨打倒地）：还原 cm.lock_turn / 演出机位 / 天色 / 寿命冻结，收落点圈和巨矛，发 FIN_ABORT。幂等。
## 二、登场演出 cine_fx(cine)（InheritCine 2.2 秒；cine 可能是 null：关了演出 / 没机位，特效照放）—— 时间线按真实时间在 tick 里走：
##   0 天色暗下来（借 lz_sky 的压暗球）、肩后的矛先收起 → INTRO_PILLAR_AT 贯天雷柱（高 INTRO_PILLAR_H）+ 炸地 + 地裂 + fov / 震 / 顿帧 →
##   之后每 INTRO_CROWN_GAP 秒雷冠处跳一段细弧 → INTRO_SPEAR_AT 一把矛从天上斜插到面前 → INTRO_GRAB_AT 交还肩后（look.adopt_spear）→ INTRO_DUR 结束。
##   主矛状态全程是 HAND（演的是画面）；中途主矛被真的用掉（闪现打断演出后出 S1）= 演出用的那把当场散掉，不抢。
##   INTRO_WARM_AT 把懒加载的画面（裂隙 / 冲击帧）摆到镜头底边编一遍着色器。
## 三、kit 会调的函数：begin · tick · cast · press · m1_press · jump_press · blink_press · on_proj · on_fx · cine_fx · cam · btn_text · btn_ring · touch_text ·
##   locked_attack · locked_blink · abort · cancel · clear · static remote_fx（FX_FIN_* 和 FX_EAT 的 EAT_BEGIN）· static warm_nodes
## 四、走查读：probe() -> {ph, t, ret, top, step, real, ctrl_max, cine, k, giant, nodes} · stat（上一次终结 / 登场量到的数）
## 数字全在 lz_ids 第十一组（FIN_* INTRO_*）和十四点六组。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Combat := preload("res://scripts/combat.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LzDragon := preload("res://scripts/inherit/leishen_zeus/lz_dragon_orbit.gd")
const LzRift := preload("res://scripts/inherit/leishen_zeus/lz_rift.gd")
const Rfx := preload("res://scripts/inherit/leishen_zeus/lz_rfx.gd")

const PH_NONE := 0
const PH_RISE := 1
const PH_CTRL := 2
const PH_LOCK := 3
const PH_POST := 4
const PH_DONE := 5         # finish_all 调过了，等框架把传承收掉

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null
var stat := {}                 # 自检：上一次终结 / 登场演出量到的数

var _ph := PH_NONE
var _t := 0.0                  # 这一段走了多久（升空 / 锁定 / 收尾 = 战斗时钟；操控 = 真实秒）
var _all := 0.0                # 起手以来的真实秒
var _p0 := Vector3.ZERO        # 起手位置
var _top := Vector3.ZERO       # 升到哪
var _fwd0 := Vector3.FORWARD   # 起手朝向（摇杆和机位都按它）
var _right0 := Vector3.RIGHT
var _ret := Vector3.ZERO       # 落点圈心（地面）
var _real := false             # 起手时附近有别的真人（用收紧的数）
var _ctrl_max := 2.0
var _move_v := 16.0
var _step := 0                 # 暗度档 0~3
var _zap_t := 0.0
var _zap_n := 0
var _send_t := 0.0
var _wire_t := 0.0
var _f1 := false               # 冲击帧 1 出过了
var _posed := false            # 掷矛姿势起了
var _thrown := false           # 巨矛离手了
var _judged := false
var _ground_done := false
var _landed := false
var _sat_i := 0
var _trench_i := 0
var _chain_i := 0
var _chain_dmg := 0
var _nodes: Array = []         # 锁定那一刻的节点快照 [{pos, kind, id}]
var _lock_ms := 0
var _in := Vector3.FORWARD     # 掷出那一刻 人 → 圈心 的水平方向
var _ride0 := Vector3.ZERO     # 人化雷的起点
var _land := Vector3.ZERO      # 人矛合一的落位
var _lock_turn0: Variant = null    # 起手前的 cm.lock_turn（null = 没动过）
var _cine_mine := false
var _cam_k := 0.0
var _god := Transform3D.IDENTITY
var _land_xf := Transform3D.IDENTITY
var _warn: WeakRef = null      # 落点圈的画面节点
var _giant: WeakRef = null     # 14 米巨矛（画面）
var _rng := RandomNumberGenerator.new()
# ---- 2026-12-07 用户：瞄准时身边盘一条雷龙、圈里不间断地劈雷、掷出那一下强后处理 + 视野 + 速度冲击
var _dragon: WeakRef = null    # lz_dragon_orbit 节点
var _rain_t := 0.0
var _throw_rt := -1.0          # 巨矛离手后过了多久（真实秒；< 0 = 还没离手）
var _slash: WeakRef = null     # 巨矛划开的长裂缝（画面）
var _hole: WeakRef = null      # 落点的黑洞裂口（画面）
var _hole_ph := 0              # 0 还没裂 1 十字 2 开着（吸）3 合上了
var _pull_t := 0.0
var _dig_t := 0.0
var _held_pose := false
static var _r_dragon: WeakRef = null   # 远端：别人放终结时那条龙

# ---- 登场演出
var _in_on := false
var _in_t := 0.0
var _in_aw := false
var _in_cine: WeakRef = null
var _in_pillar := false
var _in_crown_t := 0.0
var _in_hid := false           # 肩后的矛被我收起来了（还没交还）
var _in_spear: WeakRef = null  # 从天而降的那把（画面）
var _in_sp_to := Vector3.ZERO
var _in_sp_dir := Vector3.DOWN
var _in_sp_near := true
var _in_sp_ph := 0             # 0 没出发 1 在飞 2 落定 3 交还了 / 不演了
var _in_warm := false
var _in_skyout := false


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	pass      # 懒加载：第一次吃的时候这个模块可能还没建，状态都在 cast / cine_fx 里起


# ================================================================ 小工具

func active() -> bool:
	return _ph != PH_NONE and _ph != PH_DONE


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, float(kit.floor_y(p)), p.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _drive_to(want: Vector3, dt: float, vmax := 80.0) -> void:
	player.air.drive_vel = ((want - player.global_position) / maxf(dt, 0.001)).limit_length(vmax)


func _face(p: Vector3) -> void:
	var d := _flat(p - player.global_position)
	if d.length_squared() < 0.25:
		d = _fwd0
	player.air.face_yaw = atan2(-d.x, -d.z)
	player.air.has_face = true


func _rig_play(seq: String) -> bool:
	if not Poses.has_seq(seq):
		return false
	var rig: Variant = player.air.get("rig")
	if rig == null or not is_instance_valid(rig):
		return false
	rig.play(seq)
	return true


func _ref(w: WeakRef) -> Node3D:
	if w == null:
		return null
	var n: Variant = w.get_ref()
	if n == null or not is_instance_valid(n) or (n as Node).is_queued_for_deletion():
		return null
	return n as Node3D


func _vfx_root() -> Node:
	return Vfx.root if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() else null


## 圈里（立着的圆柱：半径 r、离地 down 以下到 up 以上不算）的敌方
func _column(c: Vector3, r: float, up: float) -> Array:
	var out: Array = []
	for e: Variant in kit.seg_targets(c - Vector3.UP * IDS.FIN_COL_DOWN, c + Vector3.UP * up, r):
		if not IDS.ok(e) or not (e is Node3D):
			continue
		var y: float = (e as Node3D).global_position.y
		if y < c.y - IDS.FIN_COL_DOWN - 1.0 or y > c.y + up + 0.5:
			continue
		out.append(e)
	return out


## 圆柱里每人打一下。mode 0 = 往下砸（略往外）· 1 = 往上掀 · 2 = 正上方劈下来（不带方向的小雷 / 连锁）· 3 = 往圈心拽
func _col_hit(c: Vector3, r: float, up: float, base: Dictionary, mode: int) -> int:
	var n := 0
	for e: Variant in _column(c, r, up):
		var one := base.duplicate()
		var d := _flat((e as Node3D).global_position - c)
		var out := d.normalized() if d.length_squared() > 0.04 else _in
		match mode:
			0:
				one["dir"] = (out * 0.6 + Vector3.DOWN).normalized()
			1:
				one["dir"] = (out * 0.5 + Vector3.UP).normalized()
			3:
				one["dir"] = (-out + Vector3.UP * 0.15).normalized()
			_:
				one["dir"] = Vector3.DOWN
		if int(kit.hit(e, one)) >= 0:
			n += 1
	return n


func _remain() -> float:
	match _ph:
		PH_RISE:
			return maxf(IDS.FIN_RISE_T - _t, 0.0) + _ctrl_max + IDS.FIN_LOCK_T + IDS.FIN_KNEEL
		PH_CTRL:
			return maxf(_ctrl_max - _t, 0.0) + IDS.FIN_LOCK_T + IDS.FIN_KNEEL
		PH_LOCK:
			return maxf(IDS.FIN_LOCK_T - _t, 0.0) + IDS.FIN_KNEEL
		PH_POST:
			return maxf(IDS.FIN_KNEEL - _t, 0.0)
	return 0.0


# ================================================================ 起手

func cast(i: int, aw: bool) -> bool:
	if i != 3 or not aw or _ph != PH_NONE:
		return false
	var air: Variant = player.air
	# 起始落点：锁定 / 准星吸到的目标脚下；没有就身前 FIN_START_FREE 米
	var ta: Dictionary = kit.target_or_aim({"range": IDS.AIM_RANGE})
	var start := Vector3.INF
	if IDS.ok(ta.get("target")) and ta.get("point") is Vector3:
		start = ta["point"]
	if not bool(air.kit_move(IDS.MV_AR, null, false, false)):
		return false
	_begin_fin(start)
	return true


func _begin_fin(start: Vector3) -> void:
	var air: Variant = player.air
	var cm: Variant = player.cam
	_ph = PH_RISE
	_t = 0.0
	_all = 0.0
	_step = 0
	_zap_n = 0
	_f1 = false
	_posed = false
	_thrown = false
	_judged = false
	_ground_done = false
	_landed = false
	_sat_i = 0
	_trench_i = 0
	_chain_i = 0
	_chain_dmg = 0
	_nodes.clear()
	_cine_mine = false
	_cam_k = 0.0
	_rng.seed = int(Time.get_ticks_usec())
	_p0 = player.global_position
	_top = _p0 + Vector3.UP * IDS.FIN_RISE_H
	var f := Vector3.ZERO
	if start.is_finite():
		f = _flat(start - _p0)
	if f.length_squared() < 1.0:
		f = cm.flat_forward() if cm != null and is_instance_valid(cm) else (air._fwd() as Vector3)
		f = _flat(f)
		start = Vector3.INF
	_fwd0 = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	_right0 = _fwd0.cross(Vector3.UP).normalized()
	_in = _fwd0
	var dist := clampf(_flat(start - _p0).length(), 0.0, IDS.FIN_REACH) if start.is_finite() else IDS.FIN_START_FREE
	_god = _god_xf()
	_ret = _ground(_p0 + _fwd0 * dist)
	# 起始圈心要在画面里（人飞得很高 / 地形落差大时往人脚下收）
	var tries := 0
	while tries < 6 and not _vis(_ret):
		dist *= 0.6
		_ret = _ground(_p0 + _fwd0 * dist)
		tries += 1
	_real = not (kit.reals_near(IDS.FIN_REAL_R) as Array).is_empty()
	_ctrl_max = IDS.FIN_CTRL_REAL if _real else IDS.FIN_CTRL
	_move_v = IDS.FIN_MOVE_REAL if _real else IDS.FIN_MOVE
	kit.hold_life(true)
	_lock_turn0 = null
	if cm != null and is_instance_valid(cm):
		_lock_turn0 = bool(cm.lock_turn)
		cm.lock_turn = false
	_face(_ret)
	kit.ask("sky", "dim", ["fin", IDS.SKY_FIN_BASE, 0.4])
	kit.fx_send(IDS.FX_FIN_RISE, _p0, Vector3.UP * IDS.FIN_RISE_H, IDS.roll(IDS.FIN_RISE, 0, true))
	kit.vfx("ring", [kit.fx_root(), _p0 + Vector3.UP * 0.3, Vector3.UP, 3.2, true, {"life": 0.5}])
	kit.vfx("bolt", [kit.fx_root(), _p0 + Vector3.UP * (IDS.FIN_RISE_H + 16.0), _p0, true, {"width": 0.08, "life": 0.4, "flashes": 2, "forks": 2, "ends": 0}])
	Rfx.final_rise(_p0, _top)
	var host: Variant = kit.ask("m1", "host_ref", [])
	if host != null:
		host.ascend(_top + Vector3.UP * 12.0, true)      # 场上攒的矛全部升天，归进那支巨矛
	Sfx.play("awaken", -6.0, 0.8)
	_giant_make()
	_throw_rt = -1.0
	_rain_t = 0.0
	_hole_ph = 0
	_pull_t = 0.0
	_dig_t = 0.0
	_held_pose = false
	_slash = null
	_hole = null
	_dragon_drop(0.1)
	var dn: Node3D = LzDragon.make(_vfx_root(), player.global_position + Vector3.UP, true)
	if dn != null:
		dn.set("follow", weakref(player))
		dn.set("life_cap", IDS.FIN_RISE_T + IDS.FIN_CTRL + 3.0)
		_dragon = weakref(dn)
	stat = {"done": false, "aborted": false, "early": false, "real": _real, "ctrl_max": _ctrl_max, "move_v": _move_v, "rise_h": 0.0, "ctrl_t": 0.0,
		"lock_real": 0.0, "spear_hits": 0, "ground_hits": 0, "sat": 0, "trench": 0, "zaps": 0, "zap_hits": 0, "nodes": 0, "chain": 0, "chain_dmg": 0,
		"chain_hits": 0, "pull_n": 0, "pull_hits": 0, "pull_by": {}, "dig": 0, "close_hits": 0, "hole": false, "hole_open_t": -1.0, "hole_eaten": 0, "slash": false, "frame1": false, "frame2": false, "cine": false, "ret": _ret, "land": Vector3.ZERO, "t_all": 0.0,
		"intro_t": stat.get("intro_t", 0.0), "intro_blast": stat.get("intro_blast", 0), "intro_pillar_at": stat.get("intro_pillar_at", -1.0),
		"intro_spear": stat.get("intro_spear", ""), "intro_arcs": stat.get("intro_arcs", 0), "warm_n": stat.get("warm_n", 0)}


# ================================================================ 每帧

func tick(dt: float, rdt: float) -> void:
	if _in_on:
		_tick_intro(rdt)
	var air: Variant = player.air
	if _ph == PH_DONE and (int(air.state) != int(air.A.ATTACK) or str(air.move_id) != IDS.MV_AR):
		_ph = PH_NONE      # 收尾过了、招也收了（传承一般这一两帧里就结束；没结束也别把 R 锁死）
	if not active():
		return
	if int(air.state) != int(air.A.ATTACK) or str(air.move_id) != IDS.MV_AR:
		# 招被外面结束了（传承被清走的是 clear → abort，不到这）：裁决已经打出去 = 正常收尾，否则中止
		if _ph == PH_POST and _judged:
			_finish()
		else:
			abort()
		return
	_all += rdt
	var cdt := float(kit.cdt())
	player.set_invuln(maxf(float(player.invuln_left()), 0.3))
	air._iframe = maxf(float(air._iframe), 0.3)
	match _ph:
		PH_RISE:
			_tick_rise(dt, cdt)
		PH_CTRL:
			_tick_ctrl(dt, rdt)
		PH_LOCK:
			_tick_lock(dt, cdt)
		PH_POST:
			_tick_post(dt, cdt)
	if active():
		air.awake_t = maxf(float(air.awake_t), _remain() + IDS.FIN_AWAKE_PAD)
		if _throw_rt >= 0.0:
			_throw_rt += rdt
			if _throw_rt < IDS.FIN_THROW_RUSH:
				kit.post("rush", [1.0 - _throw_rt / IDS.FIN_THROW_RUSH, _ret])
		_tick_cam(rdt)
		_tick_giant()


func _tick_rise(dt: float, cdt: float) -> void:
	_t += cdt
	var u := clampf(_t / IDS.FIN_RISE_T, 0.0, 1.0)
	_drive_to(_p0.lerp(_top, 1.0 - pow(1.0 - u, 3.0)), dt)
	_face(_ret)
	if not _f1 and _t >= IDS.FIN_FRAME1_AT:
		_f1 = true
		var fr: Variant = IDS.soft("cine", "frame", ["神王裁决", "", true, {"sec": IDS.FIN_FRAME1, "focus": player.center() + Vector3.UP * 0.5, "neg": true}])
		if fr != null:
			stat["frame1"] = true
			Combat.hitstop(IDS.FIN_FRAME1 * 0.8, 0.0)      # 冲击帧里战斗时钟停住（姿势定格）
		Sfx.play("thunder", -4.0, 0.7)
	if _t >= IDS.FIN_RISE_T:
		_ctrl_begin()


func _ctrl_begin() -> void:
	_ph = PH_CTRL
	_t = 0.0
	_step = 0
	_zap_t = IDS.FIN_ZAP_GAP
	_send_t = 0.0
	_wire_t = 0.15
	stat["rise_h"] = float(player.global_position.y - _p0.y)
	_rig_play(IDS.SEQ_FIN_HOLD)
	var wn: Variant = kit.vfx("warn", [kit.fx_root(), _ret, IDS.FIN_R, 0.0, true])
	_warn = weakref(wn) if IDS.ok(wn) and wn is Node3D else null


func _tick_ctrl(dt: float, rdt: float) -> void:
	var air: Variant = player.air
	_t += rdt
	air._t = minf(float(air._t), IDS.FIN_HIT - 0.06)      # 判定归这里的真实时钟管：招式时间轴按在判定点之前
	_drive_to(_top, dt)
	if _t >= _ctrl_max:
		_throw(false)      # 到时自动掷（这一帧不再移圈 / 落小雷）
		return
	# 摇杆移圈：按起手那一刻的朝向（推前 = 圈往远处走），不跟镜头
	var iv: Vector2 = kit.stick()
	if iv.length() > 0.12:
		_move_ret((_right0 * iv.x - _fwd0 * iv.y).limit_length(1.0) * _move_v * rdt)
	_face(_ret)
	var w := _ref(_warn)
	if w != null:
		w.global_position = _ret + Vector3.UP * 0.05
	# 每 FIN_STEP 秒：天再暗一档、巨矛亮一下、人身周一圈光环往外扩一档
	var ns := mini(int(_t / IDS.FIN_STEP), 3)
	if ns > _step:
		_step = ns
		kit.ask("sky", "dim", ["fin", IDS.SKY_FIN_BASE + IDS.SKY_FIN_STEP * float(_step), 0.25])
		IDS.call_on(_ref(_giant), "surge", [0.2])
		kit.vfx("ring", [kit.fx_root(), player.center(), Vector3.UP, 1.4 + 0.7 * float(_step), true, {"life": 0.4, "flare": false, "drops": false}])
		kit.post("prism", [0.3 + 0.12 * float(_step), 0.4, 0])
	_zap_t -= rdt
	if _zap_t <= 0.0:
		_zap_t += IDS.FIN_ZAP_GAP
		_zap()
	_rain_t -= rdt
	while _rain_t <= 0.0:
		_rain_t += lerpf(IDS.FIN_RAIN_GAP[0], IDS.FIN_RAIN_GAP[1], float(_step) / 3.0) * (2.0 if Vfx.lite else 1.0)
		_rain()
	_wire_t -= rdt
	if _wire_t <= 0.0:
		_wire_t = IDS.FIN_WIRE_GAP
		_wires()
	_send_t -= rdt
	if _send_t <= 0.0:
		_send_t = IDS.FIN_RETICLE_GAP
		kit.fx_send(IDS.FX_FIN_RETICLE, _ret, player.global_position - _ret, IDS.roll(0, _step, true))


## 圈走一步：离人水平不超过 FIN_REACH；会把圈心移出画面的那一步不走（先试整步，再只走横向 / 只走纵向）
func _move_ret(mv: Vector3) -> void:
	var tries: Array = [mv, _right0 * mv.dot(_right0), _fwd0 * mv.dot(_fwd0)]
	for one: Vector3 in tries:
		if one.length_squared() < 0.000001:
			continue
		var d := _flat(_ret + one - _top)
		var c := _ground(Vector3(_top.x, 0.0, _top.z) + d.limit_length(IDS.FIN_REACH))
		if _flat(c - _ret).length_squared() < 0.000001:
			continue
		if _vis(c):
			_ret = c
			return


## 这个点在不在神王视角的画面里（按机位自己算，不依赖当前相机；演出机位不归我时只管距离）
func _vis(p: Vector3) -> bool:
	var l := _god.affine_inverse() * p
	if l.z > -1.0:
		return false
	var vp: Viewport = player.get_viewport()
	var vs := vp.get_visible_rect().size if vp != null else Vector2(16.0, 9.0)
	var th := tan(deg_to_rad(IDS.FIN_CAM_FOV * 0.5))
	var ny := (l.y / -l.z) / th
	var nx := (l.x / -l.z) / (th * vs.x / maxf(vs.y, 1.0))
	return absf(nx) <= IDS.FIN_CAM_EDGE and absf(ny) <= IDS.FIN_CAM_EDGE


## 圈里落一道小雷（chip 0.15；地面状态真人的限流 kit 自动做）：单数道劈圈里的人（轮着来），双数道 / 圈里没人 = 随机落点
func _zap() -> void:
	_zap_n += 1
	var q := Vector3.INF
	if _zap_n % 2 == 1:
		var foes := _column(_ret, IDS.FIN_R, IDS.FIN_COL_UP)
		if not foes.is_empty():
			q = (foes[(_zap_n >> 1) % foes.size()] as Node3D).global_position
	if not q.is_finite():
		var ang := _rng.randf() * TAU
		q = _ret + Vector3(cos(ang), 0.0, sin(ang)) * sqrt(_rng.randf()) * IDS.FIN_R * IDS.FIN_ZAP_SPREAD
	var g := _ground(q)
	stat["zaps"] = int(stat.get("zaps", 0)) + 1
	stat["zap_hits"] = int(stat.get("zap_hits", 0)) + _col_hit(g, IDS.FIN_ZAP_R, IDS.FIN_ZAP_UP, IDS.HIT["fin_zap"], 2)
	kit.vfx("strike", [kit.fx_root(), g, IDS.FIN_ZAP_R, true, {"lead": 0.0, "cloud": false, "post": false, "height": 22.0, "big": 1 if _zap_n % 2 == 1 else 0}])


## 圈里不间断的落雷（纯画面；伤害只走 _zap）：细雷从天上劈进圈里随机一点，每几道里有一道带地面冲击；越往后越密
func _rain() -> void:
	var root: Node = kit.fx_root()
	var ang := _rng.randf() * TAU
	var q := _ret + Vector3(cos(ang), 0.0, sin(ang)) * sqrt(_rng.randf()) * IDS.FIN_R * 0.95
	var g := _ground(q)
	var top := g + Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(20.0, 28.0), _rng.randf_range(-3.0, 3.0))
	kit.vfx("bolt", [root, top, g, true, {"width": _rng.randf_range(0.05, 0.09), "life": 0.26, "flashes": 2, "forks": 2, "ends": 1, "smoke": false, "glow": 1.6}])
	stat["rain"] = int(stat.get("rain", 0)) + 1
	if int(stat["rain"]) % 3 == 0:
		kit.vfx("impact", [root, g, Vector3.UP, 1.2, true, {"post": false, "smoke": int(stat["rain"]) % 6 == 0}])


## 场上的节点（锚点 + 雷影）现在都在哪：[{pos, kind, id}]
func _live_nodes() -> Array:
	var out: Array = []
	for av: Variant in kit.anchors():
		if av is Dictionary and (av as Dictionary).get("pos") is Vector3:
			out.append({"pos": av["pos"], "kind": str((av as Dictionary).get("kind", "rod")), "id": int((av as Dictionary).get("id", 0))})
	for sv: Variant in kit.shades():
		if sv is Dictionary and (sv as Dictionary).get("pos") is Vector3:
			out.append({"pos": sv["pos"], "kind": "shade", "id": int((sv as Dictionary).get("id", 0))})
	return out


## 每个节点向圈拉一道细电丝（纯画面）
func _wires() -> void:
	var to := _ret + Vector3.UP * 0.4
	for nd: Dictionary in _live_nodes():
		kit.vfx("bolt", [kit.fx_root(), nd["pos"], to, true, {"width": 0.03, "life": 0.32, "flashes": 2, "forks": 0, "ends": 0, "smoke": false, "glow": 0.7}])
		kit.fx_send(IDS.FX_FIN_CHAIN, nd["pos"], to - (nd["pos"] as Vector3), IDS.roll(0, 0, true))


# ================================================================ 掷 → 锁定 → 裁决

func _throw(early: bool) -> void:
	if _ph != PH_CTRL:
		return
	var air: Variant = player.air
	stat["ctrl_t"] = _t
	stat["early"] = early
	stat["ret"] = _ret
	_ph = PH_LOCK
	_t = 0.0
	_lock_ms = Time.get_ticks_msec()
	_posed = false
	_thrown = false
	air._t = maxf(float(air._t), IDS.FIN_HIT)      # 框架的判定点下一帧过（on_proj("fin") 回来时已经在锁定段，不重复）
	_nodes = _live_nodes()
	stat["nodes"] = _nodes.size()
	var d := _flat(_ret - player.global_position)
	_in = d.normalized() if d.length_squared() > 0.25 else _fwd0
	var w := _ref(_warn)
	if w != null:
		w.queue_free()
	_warn = null
	kit.vfx("warn", [kit.fx_root(), _ret, IDS.FIN_R, IDS.FIN_LOCK_T, true])
	kit.fx_send(IDS.FX_FIN_RISE, player.global_position, _ret - player.global_position, IDS.roll(IDS.FIN_LOCK, 0, true))
	kit.fx_send(IDS.FX_FIN_RETICLE, _ret, player.global_position - _ret, IDS.roll(1, _step, true))
	Sfx.fin("leishen_zeus", 0.5, 4.0)


func _tick_lock(dt: float, cdt: float) -> void:
	_t += cdt
	_drive_to(_top, dt)
	_face(_ret)
	if not _posed and _t >= IDS.FIN_LOCK_RAISE - IDS.FIN_THROW_LEAD:
		_posed = true
		_rig_play(IDS.SEQ_FIN_THROW)
	if not _thrown and _t >= IDS.FIN_LOCK_RAISE:
		_thrown = true
		var sp := _ref(_giant)
		if sp != null:
			var from: Vector3 = sp.global_position
			var fly_t := maxf(IDS.FIN_LOCK_T - IDS.FIN_LOCK_RAISE, 0.05)
			IDS.call_on(sp, "fly", [from, _ret, maxf(from.distance_to(_ret) / fly_t, 20.0), Callable(), {"keep": IDS.FIN_STAND + 0.6}])
			# 矛路上划开一条长裂缝（跟着矛尖往前撕，一直张到黑洞要合上）
			var sl: Variant = LzRift.slash(_vfx_root(), from, _ground(_ret) + Vector3.UP * 0.4, {"fly": fly_t, "width": IDS.FIN_SLASH_W, "aw": true, "life": IDS.FIN_KNEEL + 2.0})
			if sl != null:
				_slash = weakref(sl)
				stat["slash"] = true
		kit.vfx("flare", [player.center() + Vector3.UP * 1.6, 1.2, true, 0.14])
		Sfx.play("elem_bolt_cast", -3.0, 0.88)
		_throw_burst()
	if _t >= IDS.FIN_LOCK_T:
		_judge()


## 巨矛离手那一下（提前掷 / 到时自动掷都走这）：强后处理 + 视野猛拉 + 镜头往圈里冲（_tick_cam 的 dolly）+ 雷龙跟着矛扑下去。
## 用户 12-07：「镜头来个强力的后处理 + fov 变化，要有速度冲击感」
func _throw_burst() -> void:
	_throw_rt = 0.0
	var from: Vector3 = player.center() + Vector3.UP * 1.6
	kit.post("pulse", [from, IDS.FIN_THROW_PULSE, {"blur": 1.9, "chroma": 1.7, "dur": 0.55, "aw": true, "veil": 1.5, "flat": true, "fresh": true}])
	kit.post("streak", [from, 1.9, true, 0.3])
	kit.post("prism", [1.1, 0.7, 15])
	kit.post("rush", [1.0, _ret])
	var cm: Variant = player.cam
	if cm != null and is_instance_valid(cm):
		cm.fov_punch(IDS.FIN_THROW_FOV)
		cm.add_trauma(0.35)
	Combat.hitstop(0.04)
	Sfx.play("thunder", -2.0, 0.65)
	var dn: Variant = _dragon.get_ref() if _dragon != null else null
	if dn != null and is_instance_valid(dn):
		(dn as Node).call("dive", _ret, maxf(IDS.FIN_LOCK_T - IDS.FIN_LOCK_RAISE, 0.12) + 0.05)
	_dragon = null


func _dragon_drop(dur: float) -> void:
	var dn: Variant = _dragon.get_ref() if _dragon != null else null
	if dn != null and is_instance_valid(dn):
		(dn as Node).call("dismiss", dur)
	_dragon = null


## 裁决：矛体那一下 + 炸坑 + 冲击帧 2；之后的落地冲击 / 卫星落雷 / trench / 连锁 / 人矛合一在 _tick_post 里按时间走
func _judge() -> void:
	_ph = PH_POST
	_t = 0.0
	_judged = true
	var c := _ret
	stat["lock_real"] = float(Time.get_ticks_msec() - _lock_ms) * 0.001
	stat["spear_hits"] = _col_hit(c, IDS.FIN_R, IDS.FIN_COL_UP, IDS.HIT["fin_spear"], 0)
	kit.blast(c, IDS.FIN_R, IDS.FIN_BLAST_POW, Vector3.DOWN)
	_ride0 = player.global_position
	_land = player.global_position      # 2026-12-09 人留在空中（不再追矛落地）
	var sp := _ref(_giant)
	if sp != null:
		IDS.call_on(sp, "stick_ground", [_ground(c), (_in + Vector3.DOWN * 2.2).normalized(), IDS.FIN_STAND])
	var root: Node = kit.fx_root()
	kit.vfx("strike", [root, c, IDS.FIN_R, true, {"lead": 0.0, "height": 40.0, "big": 2}])
	kit.vfx("impact", [root, c + Vector3.UP * 0.2, Vector3.UP, IDS.FIN_R, true, {}])
	kit.vfx("ring", [root, c + Vector3.UP * 0.4, Vector3.UP, IDS.FIN_R, true, {"life": 0.6}])
	Rfx.final_crash(c, IDS.FIN_R)
	kit.post("pulse", [c, 1.4, {"aw": true, "flat": true}])
	var fr: Variant = IDS.soft("cine", "frame", ["", "", true, {"sec": IDS.FIN_FRAME2, "focus": c + Vector3.UP * 1.0, "neg": true, "fade": 0.12}])
	stat["frame2"] = fr != null
	Combat.hitstop(IDS.FIN_STOP)
	var cm: Variant = player.cam
	if cm != null and is_instance_valid(cm):
		cm.fov_punch(IDS.FIN_FOV_PUNCH)
		cm.add_trauma(IDS.FIN_TRAUMA)
	kit.fx_send(IDS.FX_FIN_IMPACT, c, _top - c, IDS.roll(IDS.FINI_SPEAR, int(round(IDS.FIN_R * 10.0)), true))
	Sfx.play("thunder", 2.0, 0.55)
	Sfx.play("fist_boom", 1.0, 0.5)
	Sfx.play("rock_break", -2.0, 0.8)


func _tick_post(dt: float, cdt: float) -> void:
	_t += cdt
	var c := _ret
	var root: Node = kit.fx_root()
	# 落地冲击（往上掀）
	if not _ground_done and _t >= IDS.FIN_GROUND_DELAY:
		_ground_done = true
		stat["ground_hits"] = _col_hit(c, IDS.FIN_R, IDS.FIN_COL_UP, IDS.HIT["fin_ground"], 3)
		kit.vfx("ring", [root, c + Vector3.UP * 0.3, Vector3.UP, IDS.FIN_R * 1.25, true, {"life": 0.7, "grow": 0.5}])
		kit.vfx("smoke", [root, c, IDS.FIN_R * 0.8, true, {"life": 1.6, "ground": true, "n": 8, "lit": 0.4}])
		kit.fx_send(IDS.FX_FIN_IMPACT, c, Vector3.UP, IDS.roll(IDS.FINI_GROUND, int(round(IDS.FIN_R * 10.0)), true))
		if player.cam != null:
			player.cam.add_trauma(0.5)
		Sfx.play("quake", 0.0, 0.7)
	# 卫星落雷：每 FIN_SAT_GAP 秒一处，离圈心 ≥ FIN_SAT_MIN（比这近的会被 Destruct 并进主坑）
	while _sat_i < IDS.FIN_SAT and _t >= IDS.FIN_SAT_GAP * float(_sat_i + 1):
		var ang := TAU * (float(_sat_i) + 0.25) / float(IDS.FIN_SAT) + _rng.randf_range(-0.2, 0.2)
		var rr := maxf(lerpf(float(IDS.FIN_SAT_R[0]), float(IDS.FIN_SAT_R[1]), _rng.randf()), IDS.FIN_SAT_MIN + 0.2)
		var sp := _ground(c + Vector3(cos(ang), 0.0, sin(ang)) * rr)
		kit.blast(sp, IDS.FIN_SAT_BLAST, IDS.FIN_SAT_POW, Vector3.DOWN)
		kit.vfx("strike", [root, sp, IDS.FIN_SAT_BLAST, true, {"lead": 0.0, "cloud": false, "post": false, "height": 30.0}])
		kit.fx_send(IDS.FX_FIN_IMPACT, sp, Vector3.UP, IDS.roll(IDS.FINI_SAT, int(round(IDS.FIN_SAT_BLAST * 10.0)), true))
		_sat_i += 1
		stat["sat"] = _sat_i
	# 放射 trench：一帧一条
	if _ground_done and _trench_i < IDS.FIN_TRENCH_N:
		var ta := TAU * (float(_trench_i) + 0.75) / float(IDS.FIN_TRENCH_N)
		var td := Vector3(cos(ta), 0.0, sin(ta))
		kit.trench(_ground(c + td * IDS.FIN_TRENCH_FROM), _ground(c + td * IDS.FIN_TRENCH_LEN), IDS.FIN_TRENCH_W, IDS.FIN_TRENCH_POW)
		_trench_i += 1
		stat["trench"] = _trench_i
	# 连锁：每个冻结的节点向圈心补一道雷
	while _chain_i < _nodes.size() and _t >= IDS.FIN_CHAIN_AT + IDS.FIN_CHAIN_GAP * float(_chain_i):
		_chain_one()
	# 人留在空中看（2026-12-09：不再人化雷追矛落地）
	_drive_to(_top, dt)
	_face(c)
	if not _held_pose and _t >= 0.45:
		_held_pose = true
		_rig_play(IDS.SEQ_FIN_HOLD)
	_tick_hole(cdt)
	if _t >= IDS.FIN_KNEEL:
		stat["land"] = player.global_position
		_finish()


## 落点黑洞：FIN_HOLE_AT 开裂 → 十字 LzRift.CROSS 秒后炸开（吞掉巨矛）→ 撑 FIN_HOLE_HOLD 秒一直拉人 / 挖地 → 合拢弹人
func _tick_hole(cdt: float) -> void:
	var c := _ret
	var t_open := IDS.FIN_HOLE_AT + LzRift.CROSS
	var t_shut := t_open + IDS.FIN_HOLE_HOLD
	if _hole_ph == 0 and _t >= IDS.FIN_HOLE_AT:
		_hole_ph = 1
		var hn: Variant = LzRift.hole(_vfx_root(), _ground(c), {"r": IDS.FIN_R, "hold": IDS.FIN_HOLE_HOLD, "aw": true})
		_hole = weakref(hn) if hn != null else null
		stat["hole"] = hn != null
		kit.fx_send(IDS.FX_FIN_IMPACT, _ground(c), Vector3.UP, IDS.roll(IDS.FINI_HOLE, int(round(IDS.FIN_R * 10.0)), true))
	if _hole_ph == 1 and _t >= t_open:
		_hole_ph = 2
		stat["hole_open_t"] = _t
		_pull_t = 0.0
		_dig_t = IDS.FIN_HOLE_BLAST_GAP * 0.5
		var sp := _ref(_giant)
		if sp != null:
			IDS.call_on(sp, "vanish", [0.25, true])      # 巨矛被裂口吞进去
		_giant = null
		var cm: Variant = player.cam
		if cm != null and is_instance_valid(cm):
			cm.add_trauma(0.45)
			cm.fov_punch(8.0)
		kit.post("pulse", [c + Vector3.UP * IDS.FIN_R * 0.8, 1.3, {"aw": true, "flat": true}])
		Combat.hitstop(0.06)
	if _hole_ph == 2:
		_pull_t -= cdt
		while _pull_t <= 0.0:
			_pull_t += IDS.FIN_HOLE_PULL_GAP
			_hole_pull()
		_dig_t -= cdt
		while _dig_t <= 0.0:
			_dig_t += IDS.FIN_HOLE_BLAST_GAP * (2.0 if Vfx.lite else 1.0)
			_hole_dig()
		# 长裂缝在黑洞炸开 FIN_SLASH_KEEP 秒后从人这头往落点依次合上（像被吸进去；别一直挡在黑洞前面）
		var sl := _ref(_slash)
		if sl != null and _t >= t_open + IDS.FIN_SLASH_KEEP:
			sl.call("close", 0.0, 0.3)
			_slash = null
		if _t >= t_shut + LzRift.SHUT:
			_hole_ph = 3
			var hn2 := _ref(_hole)
			if hn2 != null:
				stat["hole_eaten"] = int(hn2.get("eaten"))
			stat["close_hits"] = _col_hit(c, IDS.FIN_HOLE_PULL_R * 0.6, IDS.FIN_COL_UP, IDS.HIT["fin_close"], 1)
			kit.vfx("ring", [kit.fx_root(), c + Vector3.UP * 2.0, Vector3.UP, IDS.FIN_R * 1.3, true, {"life": 0.5, "flare": false}])
			if player.cam != null:
				player.cam.add_trauma(0.4)
			Sfx.play("fist_boom", 0.0, 0.7)


## 黑洞拉一拍：圈心 FIN_HOLE_PULL_R 米 / 离地 FIN_HOLE_PULL_UP 米以内的人往圈心拽（离得越远拽得越狠，近处不会被甩过头）
func _hole_pull() -> void:
	var c := _ret
	var base: Dictionary = IDS.HIT["fin_pull"]
	var n := 0
	var kb0 := float(IDS.FIN_HOLE_PULL_KB[0])
	var kb1 := float(IDS.FIN_HOLE_PULL_KB[1])
	for e: Variant in kit.seg_targets(c - Vector3.UP * IDS.FIN_COL_DOWN, c + Vector3.UP * IDS.FIN_HOLE_PULL_UP, IDS.FIN_HOLE_PULL_R):
		if not IDS.ok(e) or not (e is Node3D):
			continue
		var ep := (e as Node3D).global_position
		if ep.y > c.y + IDS.FIN_HOLE_PULL_UP + 0.5:
			continue
		var d := _flat(c - ep)
		var dist := d.length()
		var one := base.duplicate()
		one["dir"] = (d.normalized() + Vector3.UP * 0.25).normalized() if dist > 0.4 else Vector3.UP
		one["kb"] = lerpf(kb0, kb1, clampf(dist / IDS.FIN_HOLE_PULL_R, 0.0, 1.0)) if dist > 1.2 else 1.0
		if int(kit.hit(e, one)) >= 0:
			n += 1
			var pb: Dictionary = stat.get("pull_by", {})
			var iid := (e as Node3D).get_instance_id()
			pb[iid] = int(pb.get(iid, 0)) + 1
			stat["pull_by"] = pb
	stat["pull_n"] = int(stat.get("pull_n", 0)) + 1
	stat["pull_hits"] = int(stat.get("pull_hits", 0)) + n


## 圈外挖一下地：真炸出来的方块碎块往里飞（碎块池的吸引点会把它们吸进裂口）
func _hole_dig() -> void:
	var c := _ret
	var ang := _rng.randf() * TAU
	var rr := IDS.FIN_R * _rng.randf_range(float(IDS.FIN_HOLE_BLAST_D[0]), float(IDS.FIN_HOLE_BLAST_D[1]))
	var q := _ground(c + Vector3(cos(ang), 0.0, sin(ang)) * rr)
	var inward := _flat(c - q).normalized() + Vector3.UP * 0.8
	kit.blast(q, _rng.randf_range(float(IDS.FIN_HOLE_BLAST_R[0]), float(IDS.FIN_HOLE_BLAST_R[1])), 0.8, inward.normalized())
	stat["dig"] = int(stat.get("dig", 0)) + 1


func _chain_one() -> void:
	var nd: Dictionary = _nodes[_chain_i]
	_chain_i += 1
	var c := _ret
	var from: Vector3 = nd["pos"]
	var with_dmg := float(_chain_dmg + 1) * float(IDS.HIT_FIN_CHAIN["u"]) <= IDS.FIN_CHAIN_CAP + 0.0001
	if with_dmg:
		_chain_dmg += 1
		stat["chain_hits"] = int(stat.get("chain_hits", 0)) + _col_hit(c, IDS.FIN_R, IDS.FIN_COL_UP, IDS.HIT_FIN_CHAIN, 2)
	stat["chain"] = _chain_i
	stat["chain_dmg"] = _chain_dmg
	var root: Node = kit.fx_root()
	kit.vfx("bolt", [root, from, c + Vector3.UP * 0.8, true, {"width": 0.07, "life": 0.34, "flashes": 2, "forks": 2, "ends": 2, "glow": 1.4}])
	kit.vfx("impact", [root, from, Vector3.UP, 1.8, true, {"post": false}])
	kit.fx_send(IDS.FX_FIN_CHAIN, from, c - from, IDS.roll(1, 0, true))
	match str(nd["kind"]):
		"rod":
			kit.ask("anchor", "pop", [int(nd["id"]), IDS.ROD_BLOW])
		"shade":
			kit.ask("blink", "stomp", [from, 0.5])


## 正常收尾：先把自己这边还原，再 finish_all（觉醒收掉 → 传承结束 → kit 调 clear）
func _finish() -> void:
	if not active():
		return
	while _chain_i < _nodes.size():
		_chain_one()      # 节点多、还没补完的：收尾前一次补齐
	stat["done"] = true
	stat["t_all"] = _all
	_release()
	_ph = PH_DONE
	kit.finish_all()


## 还原镜头 / 天色 / 寿命冻结，收落点圈（巨矛不在这收：正常收尾它自己立满 FIN_STAND 秒）
func _release() -> void:
	var cm: Variant = player.cam if player != null and is_instance_valid(player) else null
	if cm != null and is_instance_valid(cm):
		if _lock_turn0 != null:
			cm.lock_turn = bool(_lock_turn0)
		if _cine_mine:
			cm.cine_k = 0.0
	_lock_turn0 = null
	_cine_mine = false
	_cam_k = 0.0
	var w := _ref(_warn)
	if w != null:
		w.queue_free()
	_warn = null
	kit.hold_life(false)
	kit.ask("sky", "dim", ["fin", 0.0, 0.4])


## 统一出口（幂等）：传承被清 / 招被外面结束 / 挨打倒地
func abort() -> void:
	if _ph == PH_NONE:
		return
	var was := _ph
	_ph = PH_NONE
	if was == PH_DONE:
		return      # 正常收尾过了：_finish 里已经还原
	stat["aborted"] = true
	stat["t_all"] = _all
	_dragon_drop(0.25)
	_throw_rt = -1.0
	_release()
	var sp := _ref(_giant)
	if sp != null and not _judged:
		IDS.call_on(sp, "vanish", [0.15, true])
	_giant = null
	var sl := _ref(_slash)
	if sl != null:
		sl.call("close", 0.0, 0.25)
	_slash = null
	_hole = null      # 已经开了的黑洞自己按时间合上（只是画面；拉人 / 挖地跟着停）
	if IDS.peek("cine") != null:
		IDS.soft("cine", "clear", [])
	if player != null and is_instance_valid(player):
		kit.fx_send(IDS.FX_FIN_RISE, player.global_position, Vector3.UP, IDS.roll(IDS.FIN_ABORT, 0, true))


func cancel() -> void:
	if active():
		abort()


func clear() -> void:
	abort()
	_intro_end(true)
	_nodes.clear()


# ================================================================ 镜头 / 巨矛（画面）

func _god_xf() -> Transform3D:
	var eye := _top - _fwd0 * IDS.FIN_CAM_BACK + Vector3.UP * IDS.FIN_CAM_UP
	var pitch := deg_to_rad(IDS.FIN_CAM_PITCH_DEG)
	var f := (_fwd0 * cos(pitch) + Vector3.DOWN * sin(pitch)).normalized()
	return Transform3D(Basis.looking_at(f, Vector3.UP), eye)


func _tick_cam(rdt: float) -> void:
	var cm: Variant = player.cam
	if cm == null or not is_instance_valid(cm):
		return
	if not _cine_mine:
		if float(cm.cine_k) > 0.001:
			return      # 别人占着演出机位（觉醒演出还在放开）：不碰，cam() 退回软请求
		if _ph == PH_RISE and _t < IDS.FIN_CAM_AT:
			return
		_cine_mine = true
		_cam_k = 0.0
		stat["cine"] = true
	var xf := _god
	var fov: float = IDS.FIN_CAM_FOV
	var k := 1.0
	match _ph:
		PH_RISE:
			var u := clampf((_t - IDS.FIN_CAM_AT) / maxf(IDS.FIN_RISE_T - IDS.FIN_CAM_AT, 0.05), 0.0, 1.0)
			k = u * u * (3.0 - 2.0 * u)
			_cam_k = maxf(_cam_k, k)
		PH_POST:
			# 2026-12-09 黑洞：机位转去对准裂口中心（整个四角星要在画面里）、离得太远先推近，之后一直慢慢往里推（原来的人矛合一定格机位删了）
			var hn := _ref(_hole)
			var hc: Vector3 = hn.call("center") if hn != null else _ret + Vector3.UP * IDS.FIN_R * 0.75
			var d0 := xf.origin.distance_to(hc)
			if d0 > 1.0:
				var kk := smoothstep(0.0, 0.45, _t)
				var push := smoothstep(0.0, IDS.FIN_HOLE_AT + LzRift.CROSS + 0.8, _t)
				var ho := clampf((_t - IDS.FIN_HOLE_AT - LzRift.CROSS) / IDS.FIN_HOLE_HOLD, 0.0, 1.0)
				var mv := maxf(d0 - maxf(IDS.FIN_HOLE_VIEW_D, d0 * 0.6), 0.0) * push + IDS.FIN_HOLE_DOLLY * ho * ho * (3.0 - 2.0 * ho)
				xf.origin += (hc - xf.origin) / d0 * mv
				var f0 := -xf.basis.z
				var f1 := (hc - xf.origin).normalized()
				var f := f0.slerp(f1, kk).normalized()
				if absf(f.dot(Vector3.UP)) < 0.98:
					xf.basis = Basis.looking_at(f, Vector3.UP)
			if _t > IDS.FIN_KNEEL - IDS.FIN_CAM_OUT:
				_cam_k = minf(_cam_k, clampf((IDS.FIN_KNEEL - _t) / IDS.FIN_CAM_OUT, 0.0, 1.0))      # 收尾前混回跟随机位
			else:
				_cam_k = move_toward(_cam_k, 1.0, rdt * 4.0)
		_:
			_cam_k = move_toward(_cam_k, 1.0, rdt * 4.0)
	if _throw_rt >= 0.0:
		# 掷出：镜头跟着矛往圈里冲一截（0.14 秒冲到、裁决后退回），配上视野猛拉 = 速度冲击
		var tt := _throw_rt
		var dk := (1.0 - pow(1.0 - clampf(tt / 0.14, 0.0, 1.0), 3.0)) * (1.0 - smoothstep(0.45, 0.95, tt))
		var to := (_ret - xf.origin)
		if to.length_squared() > 1.0:
			xf.origin += to.normalized() * IDS.FIN_THROW_DOLLY * dk
	cm.cine_xf = xf
	cm.cine_fov = fov
	cm.cine_k = _cam_k


## 演出机位不归我的时候（被别人占着）退回软请求
func cam() -> Dictionary:
	if active() and not _cine_mine and (_ph != PH_RISE or _t >= IDS.FIN_CAM_AT):
		return (IDS.FIN_CAM_SOFT as Dictionary).duplicate()
	return {}


func _giant_dir() -> Vector3:
	var d := _flat(_ret - player.global_position)
	d = d.normalized() if d.length_squared() > 0.25 else _fwd0
	return (d * cos(0.2) + Vector3.DOWN * sin(0.2)).normalized()


## 14 米巨矛（纯画面；挂 Vfx.root、自带寿命 —— 传承结束后它还要立 FIN_STAND 秒）
func _giant_make() -> void:
	_giant = null
	var root := _vfx_root()
	if root == null:
		return
	var sp: Variant = IDS.soft("spear", "make", [root, IDS.FIN_SPEAR, true])
	if not IDS.ok(sp) or not (sp is Node3D):
		return
	_giant = weakref(sp)
	var d := _giant_dir()
	var tip: Vector3 = player.center() + Vector3.UP * 1.9 + d * IDS.FIN_SPEAR * 0.5
	IDS.call_on(sp, "fly", [tip - d * 0.3, tip, 30.0, Callable(), {"keep": 60.0, "ring_gap": 0.0, "trail": false}])
	IDS.call_on(sp, "appear", [IDS.FIN_RISE_T * 0.7])


## 离手之前巨矛横举在头顶、矛尖朝着落点圈
func _tick_giant() -> void:
	if _thrown or (_ph != PH_RISE and _ph != PH_CTRL and _ph != PH_LOCK):
		return
	var sp := _ref(_giant)
	if sp == null:
		return
	var d := _giant_dir()
	var lift := 1.9
	if _ph == PH_LOCK:
		lift += 0.6 * clampf(_t / IDS.FIN_LOCK_RAISE, 0.0, 1.0)      # 举矛
	sp.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), player.center() + Vector3.UP * lift + d * IDS.FIN_SPEAR * 0.5)


# ================================================================ 输入 / 界面

func press(i: int) -> bool:
	if not active():
		return false
	if i == 3 and _ph == PH_CTRL:
		_throw(true)
	return true      # 终结期间技能键全吞（不进缓冲、不响拒绝音）


func m1_press() -> bool:
	if not active():
		return false
	if _ph == PH_CTRL:
		_throw(true)
	return true


func jump_press() -> bool:
	return active()


func blink_press() -> bool:
	return active()


func locked_attack() -> bool:
	return active()


func locked_blink() -> bool:
	return active()


func btn_text(id: String) -> String:
	return "掷" if id == "attack" and _ph == PH_CTRL else ""


func btn_ring(id: String) -> Array:
	if id == "attack" and _ph == PH_CTRL:
		return [clampf(1.0 - _t / maxf(_ctrl_max, 0.01), 0.0, 1.0), Color(1.0, 0.98, 0.9)]
	return []


func touch_text(i: int) -> String:
	return "掷" if i == 3 and _ph == PH_CTRL else ""


## lz48_ar 的判定点（招式时间轴自己走到 hit）：操控段我按着 _t，一般到不了这；真到了 = 当作到时自动掷
func on_proj(kind: String, id: String, _tv: Variant) -> bool:
	if kind != "fin" or id != IDS.MV_AR:
		return false
	if _ph == PH_RISE:
		_ctrl_begin()
	if _ph == PH_CTRL:
		_throw(false)
	return true


func on_fx(tag: String, phase: String, _id: String, _data: Dictionary) -> void:
	if tag == "eat" and phase == "hit" and _in_on and not _in_pillar:
		_intro_pillar()


## 走查读
func probe() -> Dictionary:
	return {"ph": _ph, "t": _t, "all": _all, "ret": _ret, "top": _top, "p0": _p0, "step": _step, "real": _real, "ctrl_max": _ctrl_max, "move_v": _move_v,
		"cine": _cine_mine, "k": _cam_k, "giant": _ref(_giant) != null, "warn": _ref(_warn) != null, "nodes": _nodes.size(), "fwd": _fwd0,
		"intro": _in_on, "intro_t": _in_t, "landed": _landed, "hole_ph": _hole_ph}


# ================================================================ 登场演出

func cine_fx(cine: Variant) -> void:
	_intro_end(true)
	_in_on = true
	_in_t = 0.0
	_in_aw = bool(kit.aw())
	_in_cine = weakref(cine) if IDS.ok(cine) else null
	_in_pillar = false
	_in_crown_t = 0.0
	_in_warm = false
	_in_skyout = false
	_in_spear = null
	_in_sp_ph = 0
	_in_hid = false
	stat["intro_t"] = 0.0
	stat["intro_blast"] = 0
	stat["intro_pillar_at"] = -1.0
	stat["intro_spear"] = ""
	stat["intro_arcs"] = 0
	kit.ask("sky", "dim", ["intro", IDS.SKY_INTRO, IDS.INTRO_SKY_IN])
	# 肩后的矛先收起：等会儿从天上落下来的那把交还给肩后（外形脚本不管矛 / 矛脚本载不进来 = 不演这一段）
	var lk: GDScript = IDS.scr("look")
	if int(kit.spear_state()) == IDS.SP_HAND and lk != null and lk.has_method("adopt_spear") and lk.has_method("set_form") and IDS.scr("spear") != null:
		lk.call("set_form", player, true, _in_aw)
		_in_hid = true
	else:
		_in_sp_ph = 3
		stat["intro_spear"] = "skip"


func _tick_intro(rdt: float) -> void:
	_in_t += rdt
	var t := _in_t
	if not _in_pillar and t >= IDS.INTRO_PILLAR_AT:
		_intro_pillar()
	# 雷冠的光弧一段一段凝出来
	if _in_pillar and t < IDS.INTRO_SPEAR_AT:
		_in_crown_t -= rdt
		if _in_crown_t <= 0.0:
			_in_crown_t += IDS.INTRO_CROWN_GAP
			_intro_arc()
	# 从天而降的主矛
	if _in_sp_ph < 3:
		if int(kit.spear_state()) != IDS.SP_HAND:
			_intro_spear_drop("used")      # 主矛被真的用掉了：演出用的那把不抢
		elif _in_sp_ph == 0 and t >= IDS.INTRO_SPEAR_AT - IDS.INTRO_SPEAR_FLY:
			_intro_spear_launch()
		elif _in_sp_ph == 1 and t >= IDS.INTRO_SPEAR_AT:
			_intro_spear_stick()
		elif _in_sp_ph == 2 and t >= IDS.INTRO_GRAB_AT:
			_intro_spear_grab()
	var cn: Variant = _in_cine.get_ref() if _in_cine != null else null
	if cn != null and is_instance_valid(cn):
		# 视线：雷柱那一拍往上带一点，矛落下来时往落点带一点
		if t < IDS.INTRO_PILLAR_AT + 0.4:
			cn.set("focus", player.center() + Vector3.UP * 2.5)
			cn.set("focus_k", 0.35 * clampf((t - IDS.INTRO_PILLAR_AT + 0.15) / 0.15, 0.0, 1.0))
		elif _in_sp_ph == 1 or _in_sp_ph == 2:
			cn.set("focus", _in_sp_to + Vector3.UP * 0.8)
			cn.set("focus_k", 0.4)
		else:
			cn.set("focus_k", move_toward(float(cn.get("focus_k")), 0.0, rdt * 2.0))
	if not _in_warm and t >= IDS.INTRO_WARM_AT:
		_in_warm = true
		_warm()
	if not _in_skyout and t >= IDS.INTRO_DUR - IDS.INTRO_SKY_OUT:
		_in_skyout = true
		kit.ask("sky", "dim", ["intro", 0.0, IDS.INTRO_SKY_OUT])
	if t >= IDS.INTRO_DUR:
		stat["intro_t"] = t
		_intro_end(false)


## 贯天雷柱：人被光吞掉一拍 + 脚下炸地 / 地裂（离地太高就不炸）
func _intro_pillar() -> void:
	_in_pillar = true
	stat["intro_pillar_at"] = _in_t
	var p: Vector3 = player.global_position
	var g := _ground(p)
	var near := p.y - g.y <= IDS.INTRO_ALT_MAX
	var base := g if near else p - Vector3.UP * 4.0
	var root: Node = kit.fx_root()
	kit.vfx("strike", [root, base, 3.0, _in_aw, {"height": IDS.INTRO_PILLAR_H, "lead": 0.0, "big": 2}])
	kit.vfx("bolt", [root, base + Vector3.UP * IDS.INTRO_PILLAR_H, base, _in_aw,
		{"width": 0.16, "life": IDS.INTRO_PILLAR_T, "flashes": 3, "forks": 3, "glow": 2.2, "ends": 2}])
	kit.vfx("flare", [player.center(), 1.4, _in_aw, 0.12])
	kit.post("pulse", [player.center(), 1.0, {"aw": _in_aw}])
	if near:
		kit.blast(g, float(IDS.INTRO_BLAST[0]), float(IDS.INTRO_BLAST[1]), Vector3.DOWN)
		stat["intro_blast"] = int(stat.get("intro_blast", 0)) + 1
		if _vfx_root() != null:
			Vfx.ground_break(g, IDS.INTRO_CRACK / 4.8, 5.0)
	var cm: Variant = player.cam
	if cm != null and is_instance_valid(cm):
		cm.fov_punch(IDS.INTRO_FOV)
		cm.add_trauma(IDS.INTRO_TRAUMA)
	Combat.hitstop(IDS.INTRO_STOP)
	Sfx.play("thunder", 0.0, 0.8)


func _intro_arc() -> void:
	var cv: Variant = IDS.soft("look", "crown_pos", [player])
	var c: Vector3 = cv if cv is Vector3 else (player.center() + Vector3.UP * 0.6)
	var a0 := _rng.randf() * TAU
	var a1 := a0 + _rng.randf_range(0.9, 1.9)
	var p0 := c + Vector3(cos(a0), _rng.randf_range(-0.2, 0.3), sin(a0)) * 0.95
	var p1 := c + Vector3(cos(a1), _rng.randf_range(-0.1, 0.2), sin(a1)) * 0.6
	kit.vfx("bolt", [kit.fx_root(), p0, p1, _in_aw, {"width": 0.02, "life": 0.18, "flashes": 1, "forks": 0, "ends": 1, "smoke": false, "amp": 0.22, "glow": 0.8}])
	stat["intro_arcs"] = int(stat.get("intro_arcs", 0)) + 1


func _intro_spear_launch() -> void:
	var root := _vfx_root()
	var f := _flat(player.air._fwd() as Vector3)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	var p: Vector3 = player.global_position
	var to := p + f * IDS.INTRO_SPEAR_FRONT
	var gy := float(kit.floor_y(to))
	_in_sp_near = p.y - gy <= IDS.INTRO_ALT_MAX and gy <= p.y + 0.6
	to.y = gy if _in_sp_near else p.y + 0.3
	var from := to - f * IDS.INTRO_SPEAR_BACK + Vector3.UP * IDS.INTRO_SPEAR_H
	_in_sp_to = to
	_in_sp_dir = (to - from).normalized()
	var sp: Variant = IDS.soft("spear", "make", [root, IDS.SPEAR_LEN_AW if _in_aw else IDS.SPEAR_LEN, _in_aw]) if root != null else null
	if not IDS.ok(sp) or not (sp is Node3D):
		_intro_spear_drop("nospear")
		return
	_in_spear = weakref(sp)
	_in_sp_ph = 1
	IDS.call_on(sp, "fly", [from, to, from.distance_to(to) / IDS.INTRO_SPEAR_FLY, Callable(), {"keep": 1.6, "ring_gap": 0.0}])


func _intro_spear_stick() -> void:
	_in_sp_ph = 2
	var sp := _ref(_in_spear)
	if sp == null:
		_intro_spear_drop("lost")
		return
	if _in_sp_near:
		IDS.call_on(sp, "stick_ground", [_in_sp_to, _in_sp_dir, 1.6])
		kit.vfx("smoke", [kit.fx_root(), _in_sp_to, 1.6, _in_aw, {"ground": true, "life": 0.8, "n": 5}])
		if player.cam != null:
			player.cam.add_trauma(0.18)
		Sfx.play("slam", -8.0, 1.3)


## 一把抄起甩到背后：交还给外形脚本（它自己把矛悬回肩后）
func _intro_spear_grab() -> void:
	_in_sp_ph = 3
	var sp := _ref(_in_spear)
	_in_spear = null
	_in_hid = false
	if sp != null:
		IDS.soft("look", "adopt_spear", [player, sp])
		stat["intro_spear"] = "adopt"
	else:
		IDS.soft("look", "set_form", [player, false, bool(kit.aw())])
		stat["intro_spear"] = "reform"
	kit.vfx("flare", [player.center() + Vector3.UP * 0.6, 0.7, _in_aw, 0.1])


## 这一段不演了：演出用的矛散掉；肩后的矛还归 kit 管（主矛被用掉时 kit 自己会 take / adopt）
func _intro_spear_drop(why: String) -> void:
	_in_sp_ph = 3
	var sp := _ref(_in_spear)
	_in_spear = null
	if sp != null:
		IDS.call_on(sp, "pop", [false])
	if _in_hid and why != "used" and int(kit.spear_state()) == IDS.SP_HAND:
		IDS.soft("look", "set_form", [player, false, bool(kit.aw())])
	_in_hid = false
	stat["intro_spear"] = why


## hard = 传承结束 / 重吃（外形要被摘掉了，不用还矛）
func _intro_end(hard: bool) -> void:
	if not _in_on:
		return
	_in_on = false
	if _in_sp_ph < 3:
		if hard:
			var sp := _ref(_in_spear)
			if sp != null:
				IDS.call_on(sp, "pop", [false])
			_in_spear = null
			_in_hid = false
			_in_sp_ph = 3
		elif _ref(_in_spear) != null and int(kit.spear_state()) == IDS.SP_HAND:
			_intro_spear_grab()
		else:
			_intro_spear_drop("end")
	if not _in_skyout:
		_in_skyout = true
		kit.ask("sky", "dim", ["intro", 0.0, IDS.SKY_OUT_FAST if hard else IDS.INTRO_SKY_OUT])
	_in_cine = null


## 懒加载的画面（裂隙 / 冲击帧）：节点摆到镜头底边（电影黑边盖着的那一条）编一遍着色器，零点一秒后收掉
func _warm() -> void:
	var root := _vfx_root()
	var vp: Viewport = player.get_viewport()
	var cam3: Camera3D = vp.get_camera_3d() if vp != null else null
	if root == null or cam3 == null or DisplayServer.get_name() == "headless":
		return
	var nodes: Array = []
	for n: String in ["tear", "cine"]:
		var r: Variant = IDS.soft(n, "warm_nodes", [])
		if r is Array:
			nodes.append_array(r)
	nodes.append_array(LzRift.warm_nodes())
	if nodes.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Lz48Warm"
	root.add_child(holder)
	var b := cam3.global_basis
	var a := deg_to_rad(cam3.fov * 0.5) * 0.96
	var at := cam3.global_position + (-b.z * cos(a) - b.y * sin(a)) * 2.5
	var i := 0
	for nv: Variant in nodes:
		if not (nv is Node) or not is_instance_valid(nv):
			continue
		if not (nv is Node3D):
			if (nv as Node).get_parent() == null:
				(nv as Node).free()
			continue
		var n3 := nv as Node3D
		if n3.get_parent() == null:
			holder.add_child(n3)
		n3.global_position = at + b.x * (float(i % 8) - 3.5) * 0.12
		n3.scale = Vector3.ONE * 0.03
		i += 1
	stat["warm_n"] = i
	var tw := holder.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(holder.queue_free)


# ================================================================ 远端画面（只画，不判定 / 不炸地 / 不动镜头）

static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return false
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	var val := int(r["val"])
	var aw_on := bool(r["aw"])
	match off:
		IDS.FX_EAT:
			if sub != IDS.EAT_BEGIN:
				return false      # 结束 / 觉醒起手：kit 的缺省画法
			# 简化版登场：一道贯天雷柱 + 人身上一团光
			IDS.soft("vfx", "strike", [null, pos, 3.0, aw_on, {"height": IDS.INTRO_PILLAR_H, "lead": 0.0, "big": 2, "post": false}])
			IDS.soft("vfx", "flare", [pos + Vector3.UP * 1.0, 1.0, aw_on, 0.12])
			return true
		IDS.FX_FIN_RISE:
			var rd: Variant = _r_dragon.get_ref() if _r_dragon != null else null
			if sub == IDS.FIN_LOCK and dir.length_squared() > 1.0:
				LzRift.slash(Vfx.root, pos + Vector3.UP * 3.4, pos + dir + Vector3.UP * 0.4, {"fly": IDS.FIN_LOCK_T, "width": IDS.FIN_SLASH_W, "aw": true,
						"life": IDS.FIN_LOCK_T + IDS.FIN_HOLE_AT + LzRift.CROSS + IDS.FIN_SLASH_KEEP})
			if sub == IDS.FIN_RISE:
				Rfx.final_rise(pos, pos + dir)
				IDS.soft("vfx", "ring", [null, pos + Vector3.UP * 0.3, Vector3.UP, 3.2, true, {"life": 0.5}])
				IDS.soft("vfx", "bolt", [null, pos + dir + Vector3.UP * 16.0, pos, true, {"width": 0.08, "life": 0.4, "flashes": 2, "forks": 2, "ends": 0}])
				if rd != null and is_instance_valid(rd):
					(rd as Node).call("dismiss", 0.1)
				var dn: Node3D = LzDragon.make(Vfx.root, pos + dir + Vector3.UP * 1.0, true)
				if dn != null:
					dn.add_to_group(IDS.REMOTE_GROUP)
					dn.set("life_cap", IDS.FIN_RISE_T + IDS.FIN_CTRL + 1.0)
					_r_dragon = weakref(dn)
			elif sub == IDS.FIN_LOCK:
				IDS.soft("vfx", "flare", [pos + Vector3.UP * 1.6, 1.2, true, 0.14])
				if rd != null and is_instance_valid(rd):
					(rd as Node).call("dive", pos + dir, maxf(IDS.FIN_LOCK_T, 0.2))
				_r_dragon = null
			elif sub == IDS.FIN_ABORT:
				if rd != null and is_instance_valid(rd):
					(rd as Node).call("dismiss", 0.25)
				_r_dragon = null
			return true
		IDS.FX_FIN_RETICLE:
			# 每 FIN_RETICLE_GAP 秒一包：各画一个短命的圈（包丢了圈自己没）；锁死的那包画倒计时圈
			IDS.soft("vfx", "warn", [null, pos, IDS.FIN_R, IDS.FIN_LOCK_T if sub == 1 else IDS.FIN_RETICLE_GAP * 1.6, true])
			if sub == 0:
				# 圈里的落雷雨（远端每包补两道，纯画面）
				for i in (1 if Vfx.lite else 2):
					var ang := randf() * TAU
					var q := pos + Vector3(cos(ang), 0.0, sin(ang)) * sqrt(randf()) * IDS.FIN_R * 0.95
					IDS.soft("vfx", "bolt", [null, q + Vector3(randf_range(-3.0, 3.0), randf_range(20.0, 28.0), randf_range(-3.0, 3.0)), q, true,
							{"width": 0.07, "life": 0.26, "flashes": 2, "forks": 2, "ends": 1, "smoke": false, "glow": 1.6}])
			return true
		IDS.FX_FIN_IMPACT:
			var rad := maxf(float(val) * 0.1, 1.0)
			match sub:
				IDS.FINI_SPEAR:
					Rfx.final_crash(pos, rad)
					IDS.soft("vfx", "bolt", [null, pos + dir, pos, true, {"width": 0.14, "life": 0.4, "flashes": 3, "forks": 3, "ends": 1, "glow": 2.0}])
					IDS.soft("vfx", "strike", [null, pos, rad, true, {"lead": 0.0, "height": 40.0, "big": 2}])
					IDS.soft("vfx", "impact", [null, pos + Vector3.UP * 0.2, Vector3.UP, rad, true, {}])
				IDS.FINI_GROUND:
					IDS.soft("vfx", "ring", [null, pos + Vector3.UP * 0.3, Vector3.UP, rad * 1.25, true, {"life": 0.7, "grow": 0.5}])
					IDS.soft("vfx", "smoke", [null, pos, rad * 0.8, true, {"life": 1.6, "ground": true, "n": 8, "lit": 0.4}])
				IDS.FINI_SAT:
					IDS.soft("vfx", "strike", [null, pos, rad, true, {"lead": 0.0, "cloud": false, "post": false, "height": 30.0}])
				IDS.FINI_HOLE:
					LzRift.hole(Vfx.root, pos, {"r": rad, "hold": IDS.FIN_HOLE_HOLD, "aw": true})
				IDS.FINI_LAND:
					IDS.soft("vfx", "bolt", [null, pos + dir, pos + Vector3.UP * 0.9, true, {"width": 0.1, "life": 0.3, "flashes": 2, "forks": 1, "ends": 1, "glow": 1.6}])
					IDS.soft("vfx", "impact", [null, pos, Vector3.UP, 2.2, true, {"post": false}])
			return true
		IDS.FX_FIN_CHAIN:
			if sub == 0:
				IDS.soft("vfx", "bolt", [null, pos, pos + dir, true, {"width": 0.03, "life": 0.32, "flashes": 2, "forks": 0, "ends": 0, "smoke": false, "glow": 0.7}])
			else:
				IDS.soft("vfx", "bolt", [null, pos, pos + dir + Vector3.UP * 0.8, true, {"width": 0.07, "life": 0.34, "flashes": 2, "forks": 2, "ends": 2, "glow": 1.4}])
				IDS.soft("vfx", "impact", [null, pos, Vector3.UP, 1.8, true, {"post": false}])
			return true
	return false


static func warm_nodes() -> Array:
	return []
