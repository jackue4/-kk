extends "res://scripts/kit_base.gd"
## 拳武器（英雄 id "yujian"，文件名沿用老的 zhenyue）的四个技能 —— 2026-12-15 重做成超级英雄式的能力「日曜」（_tasks/fist_skills/DESIGN.md）。
##   E 热视线 → 觉醒 日冕射线        Z 超速连打 → 光速乱拳
##   Q 极寒吐息 → 音爆冲撞           R 雷霆拍掌 → 陨日（终结）
## 按住持续的三招（负责人 2026-12-15：「激光眼，极寒，都改为可以持续释放的技能，跟随玩家准星位置释放」）：热视线 / 日冕射线 / 极寒吐息。
##   2026-12-16 改成和剑 E「无限剑气」一样的「持续时间」（负责人：「改为时间范围内，可以持续释放，允许玩家中断，但还在持续时间，可以继续放」）：
##   按下开一段持续时间（hold_max，随等级涨，脚下光圈 + 技能键上写还剩几秒），里面按着就放、松手就停、再按接着放，次数不限，
##   中间照常能走能出别的招；时间是一直走的。到点那一刻还在放 = 收尾那一下重的；冷却从时间到了才开始转。窗的状态都在 _w_* 里（槽 0 = E，槽 2 = Q）。
##   日冕射线按得越久 _pw 越高（RAY_RAMP 秒攒满）：光束、伤害、破坏半径、震屏、屏幕层一起往上加，中间有两次「又上一级」；停手慢慢退（PW_DECAY），接着放从剩下的往上攒。
## 招式数据在 def_zhenyue.gd；标 show 的招状态机（air_melee.gd）只管姿势和时钟，判定 / 走位 / 破坏在这里按招式时钟（air._t）一下一下来：
##   _job = 正在放的那一招，招被打断（状态机已经不在那一招上）就 _job_drop。
## 画面：heroes/sn_fx.gd（四个技能）、sn_fin.gd（终结）、sn_cine.gd（终结的镜头）。
## 场景破坏：每一招都接（负责人：「所有技能都要接入破坏系统」），普攻 / 派生 / 空连 / 蓄力也接 —— 拳头前面有墙就打穿（_ram），贴地的重手翻地（_dent）。
## 镜头：跟着拳走，打中往前推、重手视野一张（负责人 2026-12-15：「拳武器的镜头还是要跟着动，这样战斗体验才爽」）。
##   打 Boss 也一样跟着（2026-12-15 定住过一版，负责人 2026-12-16：「拳头打boss的时候，镜头要是要跟着，不然手感好差，非常软，改回去」），只把朝向的急甩换成慢慢转（_boss_cam_tick）；收手后慢慢绕回人身后（cam_glide.settle）。激光另有越肩机位（cam_req）。
## 联机：HeroFx.send(kind …) → 别人那边 remote_fx 只画不判（号段 10 ~ 39）。故意不写 class_name。

const CamGlide := preload("res://scripts/heroes/cam_glide.gd")
const Fx := preload("res://scripts/heroes/sn_fx.gd")
const HitFx := preload("res://scripts/heroes/sn_hit.gd")
const Fin := preload("res://scripts/heroes/sn_fin.gd")
const FinCine := preload("res://scripts/heroes/sn_cine.gd")
const ScreenFx := preload("res://scripts/heroes/cg_screen.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Bk := preload("res://scripts/breakable/bk.gd")
const ChargeFx := preload("res://scripts/weapon_skin/charge_fx.gd")      # 蓄力时脚下的气旋
const QiFx := preload("res://scripts/heroes/cg_qi_fx.gd")      # 脚下的持续时间光圈，和剑的 E 同一个
const M1Fx := preload("res://scripts/heroes/cg_m1_fx.gd")

const GOLD := Color(1.0, 0.74, 0.28)
const COLD := Color(0.35, 0.78, 1.0)

# ---- E 热视线 / 日冕射线 ----
const HEAT_AT := 0.2          # = 英雄表 zy_heat 的 hit
const HEAT_MIN := 0.2         # 点一下也至少放这么久
const HEAT_T0 := 3.0          # 持续时间：1 级 → 90 级（和剑的 E 一样长）
const HEAT_T1 := 6.0
const HEAT_R := [32.0, 60.0]  # 打多远：1 级 → 90 级（负责人 2026-12-15：「随着等级提升，激光能飞的更远」）
const HEAT_W := 0.9           # 光束多粗（判定半径）
const HEAT_DPS := 1.0         # 每秒几个单位
const HEAT_END := 0.4         # 收的那一下
const HEAT_REC := 0.24        # 收完多久能动
const RAY_AT := 0.35
const RAY_MIN := 0.3
const RAY_T0 := 4.0
const RAY_T1 := 7.0
const RAY_RAMP := 1.8         # 按多久攒满（1 级也攒得满）
const RAY_R := [60.0, 120.0]
const BEAM_V := 260.0         # 光头往前窜多快（米 / 秒）：看得见它飞出去
const RAY_W := [1.2, 2.6]     # 下面几个都是 [刚放, 攒满]
const RAY_DPS := [0.6, 1.5]
const RAY_END := [0.4, 1.4]
const RAY_HOLE := [2.2, 4.8]  # 烧穿的洞多大
const RAY_REC := 0.42
const RAY_POP := 0.3          # 扫过去之后多久炸开
const BEAM_GAP := 0.2         # 同一个人隔这么久挨一下
const DUEL_GAP := 0.5         # 真人：隔久一点、一下重一点 —— 中间留出能闪 / 能护体的空当，不是按着就锁死
const NET_GAP := 0.1          # 隔多久告诉别人一次光束朝哪
# ---- Z 超速连打 / 光速乱拳 ----
const BLZ_R := 6.0
const BLZ_AT := 0.07
const BLZ_GAP := 0.085
const BLZ_WAIT := 0.2         # 卡帧时第一拳最多往后等这么久
const BLZ_LEAD := 0.14        # 真人斗法、人还没贴上：先直冲这么久再出第一拳
const BLZ_N := 8
const BLZ_LAST := 0.86        # 最后一拳
const BLZ_DMG := 0.13
const BLZ_END := 0.76
const BLZ_ANG: Array[float] = [0.0, 2.5, -1.7, 0.9, 3.14, -0.8, 1.7, -2.5]      # 每一拳站在对手的哪一侧（0 = 来的那一侧）
const BLZ_Y: Array[float] = [0.0, 0.4, 0.1, 0.9, 0.2, 0.7, -0.1, 0.5]
const FLR_AT := 0.1
const FLR_GAP := 0.1
const FLR_N := 10
const FLR_LAST := 1.2
const FLR_DMG := 0.14
const FLR_END := 0.9
# ---- Q 极寒吐息 / 音爆冲撞 ----
const BR_AT := 0.22
const BR_MIN := 0.25
const BR_T0 := 2.5
const BR_T1 := 5.0
const BR_DPS := 0.5
const BR_R := 24.0
const BR_COS := 0.93          # 锥形半角约 21 度（24 米处半宽 9 米）
const BR_FRZ := 0.4           # 吹够这么久就冻住
const BR_FRZ_T := 1.0         # 冻多久
const BR_REC := 0.26
const BOOM_R := 18.0
# 持续时间里断开 / 接着放
const BOSS_KEEP := 1.2         # 打 Boss 收手之后再管这么久镜头的朝向
const BOSS_LAG := 0.65         # 打 Boss：镜头滑过去的快慢（0 = 硬跟，1 = 很拖）
const HOLD_TURN := 1.2         # 激光 / 寒气对准目标，镜头一秒最多转多少（弧度，约 69 度）
const HOLD_ACC := 7.0
const BOSS_TURN := 0.6         # 打 Boss 时镜头一秒最多转多少（弧度，约 34 度）
const CUT_REC := 0.12          # 松手之后多久能动
const RE_AT := 0.07            # 接着放：不再摆起手，这么久就出来
const PW_DECAY := 2.5          # 日冕射线停着：攒满的力多久退光
const SHOULDER_KEEP := 0.5     # 停手之后越肩机位多留一会儿：一断一续镜头不来回抽
const PSTUN_FULL := 2.0        # 真人：同一段时间里累计挨够这么多秒，之后每一下的硬直减到 PSTUN_LATE（时间变长了，不能一直按着人动不了）
const PSTUN_LATE := 0.2
const W_RING := [1.25, 0.0, 0.95]    # 脚下光圈多大：E / - / Q（两段能同时开着，大小错开）。比剑的小：越肩机位离得近，大了抢画面
# ---- 觉醒 R 陨日 ----
const SUN_FAR := 40.0         # 落点最远多远
const SUN_HIT := 1.9          # 砸地的那一拳（Fin.HIT_R 米内）
const SUN_BURST := 0.6        # 日冕爆发（Fin.AOE_R 米内）
const SUN_AFTER := 0.06       # 之后接连几下，每下
const SUN_STOP := 0.13
const SUN_RUIN_UP := [10.0, 18.0]                                      # 落点上空跟着火柱炸这几层
const SUN_RUIN_RINGS := [[11.0, 6, 2], [21.0, 10, 2], [30.0, 12, 1]]   # [离落点多远, 炸几处, 几层高（每层 8 米）]

# ---- 联机画面号 ----
const FX_PUNCH := 10          # 锥形激波：roll = 大小 × 100
const FX_HEAT := 11           # 光束（每 0.1 秒一次）：dir = 眼睛到打中处（不归一），roll = 几成力，+10 = 日冕射线，+100 = 收了
const FX_POP := 12            # 日冕射线炸开的一处
const FX_STRIKE := 13
const FX_FLURRY := 14
const FX_BREATH := 15         # 寒气（每 0.1 秒一次）：dir = 朝向 × 距离，roll = 离地多高，-1000 = 收了
const FX_CLAP := 16           # roll = 离地多高
const FX_BOOM := 17           # roll = 冲多远
const FX_AWK := 18
const FX_SUN := 19            # dir = 落点 - 起点（不归一）、roll = 冲多高
const FX_FLOW := 20           # 命中流光：pos = 挨打的圈心，dir = 拳劲 × 体型半径，roll = 配色 × 100 + 多重 × 60

var _job := ""                # 正在放哪一招（招式 id）
var _n := 0                   # 判到第几下了
var _blz_lead := 0.0          # 超速连打往后挪多少秒（只有真人斗法要先冲过去时才有）
var _blz_v := Vector3.ZERO    # 那一段直冲的速度：按下那一刻定死，不拐弯
var _tgt: Node3D = null
var _dir := Vector3.FORWARD   # 这一招朝哪
var _from := Vector3.ZERO
var _node: Node3D = null      # 这一招的画面
var _dealt := {}              # 光束 / 寒气：每个人 [下一下该在什么时刻（_clk）, 吹到了多久, 冻到什么时刻, 冻过几回, 累计挨了几秒]；指着 _w_dealt 里的一份，断开再接不清
# 按住持续
var _held := [false, false, false, false]
var _held_in := [false, false, false, false]      # 这一下是不是真的按键按下的（自检直接调 press 的不算）
var _hold_i := -1             # 正在放的持续技能是哪一槽
var _hold_aw := false
var _hold_t0 := -1.0          # 几时开始放的（招式时钟）
var _hold_end := -1.0         # 几时收的
var _hold_min := 0.3
var _hold_rec := 0.2          # 这回收了之后多久能动
var _chg: Node3D = null       # 正按着的蓄力气旋
var _clk := 0.0               # 技能脚本自己的时钟：隔多久挨一下按它算（招式时钟每接一次就从头走）
var _w_on := [false, false, false, false]      # 这一槽的持续时间开着没有
var _w_t := [0.0, 0.0, 0.0, 0.0]               # 还剩多久
var _w_dur := [1.0, 1.0, 1.0, 1.0]
var _w_buf := [0.0, 0.0, 0.0, 0.0]             # 这会儿接不上（上一拳还没打出去）：先记着
var _w_dealt := [{}, {}, {}, {}]
var _w_ring: Array = [null, null, null, null]
var _shoulder_t := 0.0
var _pw := 0.0                # 日冕射线攒到几成
var _stage := 0
var _free := false            # 玩家自己动过视角了：完全跟准星，镜头也不再自动转回对手
var _net_t := 0.0
var _pop_t := 0.0
var _end_at := Vector3.ZERO   # 光束这会儿打在哪
var _reach := 32.0            # 这一道打多远（按等级，起手那一刻定）
var _flow_at := {}            # 命中流光：目标 → 上一回是什么时候
var _scr: CanvasLayer = null  # 日冕射线的屏幕层
var _scr_on := false
var _lv_dbg := -1             # 自检：--sn-lv=N 当成 N 级
var _wreck_t := 0.0           # 光束：离下一次能炸还有多久
var _pops: Array = []         # 日冕射线：扫过的、等着炸开的 [位置, 时刻, 炸过没有]
var _smash_seen := false
# 陨日
var _fin: Node3D = null
var _cine: Node = null
var _sun_hit := false
var _apex := Vector3.ZERO
var _land := Vector3.ZERO


func _init() -> void:
	stat = {"punch": 0, "heat": 0, "ray": 0, "blitz": 0, "flurry": 0, "breath": 0, "boom": 0, "clap": 0, "sun": 0, "hits": 0, "wreck": 0}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sn-lv="):
			_lv_dbg = int(a.substr(8))


## 电脑上进场没有预热那一屏（warmup.gd 只在手机 / 网页跑）：拿到拳的头几帧把这一套材质缩成看不见的小点画一遍，第一次放招就不卡
static var _warmed := false
var _warm_n: Node3D = null
var _warm_f := 0

func _warm_tick() -> void:
	if _warm_n != null:
		_warm_f += 1
		if _warm_f > 4:
			_warm_n.queue_free()
			_warm_n = null
		return
	if _warmed or not HeroFx.ok():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_warmed = true
	_warm_n = Node3D.new()
	cam.add_child(_warm_n)
	_warm_n.position = Vector3(0.0, 0.0, -3.0)
	var i := 0
	for n: Variant in warm_nodes():
		if n is Node3D:
			_warm_n.add_child(n)
			(n as Node3D).position = Vector3(0.01 * float(i % 8), 0.01 * float(i / 8), 0.0)
			(n as Node3D).scale = Vector3.ONE * 0.004
			i += 1


func detach() -> void:
	if is_instance_valid(_warm_n):
		_warm_n.queue_free()
	if is_instance_valid(_fin):
		_fin.call("abort")
	if is_instance_valid(_node):
		_node.call("abort")
	if is_instance_valid(_cine):
		_cine.queue_free()
	if is_instance_valid(_scr):
		_scr.queue_free()
	for r: Variant in _w_ring:
		if is_instance_valid(r):
			(r as Node).queue_free()


## 换成传承 / 吃了果子：这一份要停一阵，开着的持续时间当场算完
func suspend() -> void:
	for i: int in [0, 2]:
		_w_close(i)
	if _hold_i >= 0:
		_job_drop()


func _cast(i: int, aw: bool) -> bool:
	var air := player.air
	match i:
		0:
			if aw:
				return air.kit_move("zy_ray", _seen_target(beam_reach(true)), false, true)
			return air.kit_move("zy_heat", _seen_target(beam_reach(false)), false, false)
		1:
			if aw:
				return air.kit_move("zy_flr", air.pick_target(), false, true)
			return air.kit_move("zy_blz", near_target(BLZ_R), false, false)
		2:
			if aw:
				return air.kit_move("zy_zhuang", near_target(BOOM_R), true, false)
			return air.kit_move("zy_brth", _seen_target(BR_R), false, false)
		3:
			if aw:
				return air.kit_move("zy_sun", air.pick_target(), false, true)
			return air.kit_move("zy_clap", null, false, false)
	return false


## 统一索敌先挑「正在打我的」，挑中的那个可能在老远 —— 够不着就当没目标的话，身前站着人也会空放。够不着时改打身前最近的
func near_target(r: float) -> Node3D:
	var t := super.near_target(r)
	if t != null:
		return t
	return _front(r)


## 镜头前方最近的一个
func _front(r: float) -> Node3D:
	for e: Node3D in Proj.nearest(get_tree(), player.center(), r, 8):
		if _ahead(e):
			return e
	return null


func _ahead(e: Node3D) -> bool:
	var v := Proj.aim_of(e) - player.center()
	var f: Vector3 = player.cam.flat_forward()
	return Vector2(v.x, v.z).normalized().dot(Vector2(f.x, f.z)) > 0.4


## 持续放的招跟准星走：正在打我的那个要是在身后，别挑他（镜头会整个甩过去），改挑前方的；前方没人才算他
func _seen_target(r: float) -> Node3D:
	var t := near_target(r)
	if t == null or _ahead(t):
		return t
	var q := _front(r)
	return q if q != null else t


## 觉醒：平时那两段当场算完（那边开始转冷却），觉醒的 E 是全新的一段
func on_awaken() -> void:
	for i: int in [0, 2]:
		_w_close(i)
	super.on_awaken()


func on_awake_end() -> void:
	player.hero.set_glow(0.0, GOLD)


## Boss（首领级的大家伙）：自己标了 boss 的 / 巨型 Boss 身上的部位（bk_part 有 host）/ 体型特别大的
static func boss_like(v: Variant) -> bool:
	if not is_instance_valid(v) or not (v is Node3D):      # 目标可能刚被打没：先判再转
		return false
	var n: Node3D = v
	var b: Variant = n.get("boss")
	if (b is bool and bool(b)) or n.has_meta("boss"):      # meta：走查脚本把木桩标成首领
		return true
	var h: Variant = n.get("host")
	return (is_instance_valid(h) and h is Node and (h as Node).has_method("part_hit")) or Proj.body_r(n) > 2.5


## 在打 Boss：锁着的就是它，或者 Boss 战的远景镜头正开着（boss_kit/bk_director.gd：锁着 Boss 的取景点、俯仰归玩家）
func _boss_fight() -> bool:
	var rig := player.cam
	return boss_like(player.air.target) or (rig != null and bool(rig.get("lock_pitch_free")) and is_instance_valid(rig.lock))


var _boss_t := 0.0
var _look_idle := 0.0
var _boss_v := 0.0
var _glide := CamGlide.new()      # 收手后镜头慢慢绕回人身后（cam_glide.settle）；出招时不归它管，镜头照常直接跟
var _hold_v := Vector2.ZERO       # 激光 / 寒气对准目标时镜头这会儿转多快

## 打 Boss：镜头照常跟着人、前推、震，什么都不按；只管一样 —— 朝向别急甩。
## Boss 战的远景镜头会自己转去对着 Boss（camera_rig 的 lock_turn），拳绕着它打、一拳换一边，方向半秒里来回甩四五十度，
## 镜头离人二十米，就一下抡出去十来米（2026-12-16 真 Boss 走查量到的）。还在打的时候不许它转，换成这里管：Boss 快出画面了才慢慢转回来（从镜头看偏出 29 度以上，一秒最多 BOSS_TURN），还在画面里就一度不转；玩家自己在转就不碰。
## 往哪边转、什么时候转：cam_glide.gd 的 boss_err，剑也用它
func _boss_cam_tick(dt: float) -> void:
	var rig := player.cam
	if rig == null:
		return
	_look_idle = 0.0 if float(rig.get("_mouse_idle")) < 0.1 else _look_idle + dt
	var fight := _boss_fight()
	_boss_t = BOSS_KEEP if fight and player.air.state != player.air.A.IDLE else maxf(_boss_t - dt, 0.0)
	if player.air.state == player.air.A.IDLE or not fight or _boss_t <= 0.0:      # 收了手归 _glide.settle
		return
	rig.set("_mouse_idle", minf(float(rig.get("_mouse_idle")), 0.15))      # 门槛是 0.45 秒没动镜头才自动转；不压到 0：0 = 玩家正在转
	if _look_idle < 0.8 or _hold_i >= 0 or float(rig.cine_k) > 0.01 or not bool(rig.get("lock_turn")) or not is_instance_valid(rig.lock):
		_boss_v = 0.0
		return
	_boss_v = move_toward(_boss_v, clampf(CamGlide.boss_err(rig) * 1.5, -BOSS_TURN, BOSS_TURN), 3.0 * dt)
	rig.yaw += _boss_v * dt


## 镜头的软请求（camera_rig 每帧问）。
## 激光：越肩机位 —— 镜头贴到右肩后面，人在画面左边、准星正对着光去的地方；觉醒的越攒视野越开、慢慢往后退一点，给越来越粗的光让出画面。
## 起手瞪眼那一下就开始往前凑，收了再平滑退回去
func cam_req() -> Dictionary:
	var rig := player.cam
	if _job == "zy_heat" or _job == "zy_ray" or (_job == "" and _shoulder_t > 0.0 and player.air.state != player.air.A.ATTACK):
		if _shoulder_t <= 0.0:
			return {}
		var aw := _hold_aw
		# dist 是倍数：Boss 战里基础距离有二三十米，这里按「离肩膀几米」换算
		# 近身锁定时 camera_rig 会把取景中心往对手那边挪一两米：不补回来镜头就贴到人脸上，人被切出画面左边
		var want := (lerpf(3.5, 4.6, _pw) if aw else 3.9) + 1.1 * float(rig.get("_duel_k"))
		var side := 0.6 - 0.9 * float(rig.get("_duel_k"))      # 近身锁定时 camera_rig 自己已经往右让了 0.9 米
		return {"dist": want / maxf(float(rig.get("_dist")) * (1.0 + float(rig.get("_air_sep"))), 1.0), "side": side + (0.25 * _pw if aw else 0.0), "height": 0.12,
				"fov": (lerpf(-3.0, 13.0, _pw) if aw else 1.0), "rate": 8.0}
	if _job == "zy_brth" and _hold_t0 >= 0.0 and _hold_end < 0.0:
		return {"fov": 4.0, "rate": 5.0}
	if _boss_t > 0.0 and _job != "zy_sun":
		# 打 Boss：拳一拳换一边，人一帧就挪好几米。普通对打 camera_rig 会平滑滑过去（_warp_off），Boss 战的远景锁定没有这一层，镜头跟着硬跳 ——
		# 用「慢半拍跟」补上，跟普通对打滑得一样快（每秒 12，约 0.2 秒到位）。rate 大 = 立刻生效
		return {"lag": BOSS_LAG, "rate": 30.0}
	return {}


# ---------- 持续时间：按着放，松手停，再按接着放 ----------

func press(i: int) -> void:
	_held[i] = true
	_held_in[i] = Input.is_action_pressed(Player.SKILL_ACTIONS[i])
	if bool(_w_on[i]):
		if player.dead or player.is_downed() or player.ult.active or (_hold_i == i and _hold_end < 0.0):
			return
		if not _resume(i):
			_w_buf[i] = BUFFER
		return
	super.press(i)


func release(i: int) -> void:
	_held[i] = false


## 按出来了：E / 极寒吐息开一段持续时间，冷却先不转（时间到了 _w_close 才转）
func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	if i == 0 or (i == 2 and not aw):
		_w_open(i, aw)


func _w_open(i: int, aw: bool) -> void:
	cds[i] = 0.0
	if i == 0:      # 觉醒的 Q 是另一招（音爆冲撞），它的冷却别动
		cds_aw[i] = 0.0
	_w_on[i] = true
	_w_dur[i] = hold_max("zy_brth" if i == 2 else ("zy_ray" if aw else "zy_heat"))
	_w_t[i] = float(_w_dur[i]) + (BR_AT if i == 2 else (RAY_AT if aw else HEAT_AT))      # 起手那一下不算在里面
	_w_buf[i] = 0.0
	(_w_dealt[i] as Dictionary).clear()
	if i == 0:
		_pw = 0.0
		_stage = 0
	stat["win"] = int(stat.get("win", 0)) + 1
	stat["segs"] = 0
	if is_instance_valid(_w_ring[i]):
		(_w_ring[i] as Node).queue_free()
	_w_ring[i] = null
	if HeroFx.ok():
		var ring := QiFx.gauge(float(W_RING[i]), M1Fx.pal4(COLD if i == 2 else GOLD, false, 0.25))
		Vfx.root.add_child(ring)
		_w_ring[i] = ring
		_w_ring_place(i)


## 光圈跟着脚走，剩多少亮多少；最后一秒一闪一闪
func _w_ring_place(i: int) -> void:
	if not is_instance_valid(_w_ring[i]):
		return
	var ring: MeshInstance3D = _w_ring[i]
	var left := float(_w_t[i])
	ring.global_transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 0.07, 0.0))
	var m := ring.material_override as ShaderMaterial
	m.set_shader_parameter("frac", clampf(left / maxf(float(_w_dur[i]), 0.01), 0.0, 1.0))
	m.set_shader_parameter("fade", 1.0 if left > 1.0 else 0.55 + 0.45 * absf(sin(left * 18.0)))


## 这一段算完：平时和觉醒的冷却一起从这会儿开始转（同剑的 E：不然觉醒一完就能再开一段）
func _w_close(i: int) -> void:
	if not bool(_w_on[i]):
		return
	_w_on[i] = false
	_w_t[i] = 0.0
	_w_buf[i] = 0.0
	cds[i] = _cd_full(i, false)
	if i == 0:
		cds_aw[i] = _cd_full(i, true)
	if is_instance_valid(_w_ring[i]):
		var ring: MeshInstance3D = _w_ring[i]
		var tw := ring.create_tween()
		tw.tween_property(ring.material_override, "shader_parameter/fade", 0.0, 0.25)
		tw.tween_callback(ring.queue_free)
	_w_ring[i] = null


## 每帧：时间一直走；到点了没在放就安静地结束（正在放的由 _heat_tick / _breath_tick 收尾）。
## 按着键却停了（挨了打、闪了一下、中间插了别的招）：一空下来自己接着放
func _w_tick(dt: float) -> void:
	for i: int in [0, 2]:
		if not bool(_w_on[i]):
			continue
		_w_t[i] = maxf(float(_w_t[i]) - dt, 0.0)
		_w_ring_place(i)
		if player.dead or player.is_downed() or player.st != Player.St.AIR:
			_w_close(i)
			continue
		if _hold_i == i and _hold_end < 0.0:
			_w_buf[i] = 0.0
			continue
		if float(_w_t[i]) <= 0.0:
			_w_close(i)
			continue
		if i == 0:
			_pw = maxf(_pw - dt / PW_DECAY, 0.0)
			_stage = mini(_stage, int(_pw * 2.999))
		if float(_w_t[i]) < 0.15:
			continue
		if float(_w_buf[i]) > 0.0:
			_w_buf[i] = float(_w_buf[i]) - dt
			if _resume(i):
				_w_buf[i] = 0.0
		elif _hold_i < 0 and player.air.state == player.air.A.IDLE and _holding(i):
			_resume(i)


## 接着放。刚松手、还没收完势：当场接上；已经在干别的：跳过起手那一截
func _resume(i: int) -> bool:
	var aw := _awake()
	var id := "zy_brth" if i == 2 else ("zy_ray" if aw else "zy_heat")
	if _hold_i == i and _job == id and _hold_end >= 0.0:
		_n = 0
		_hold_begin(id)
		return true
	if not _cast(i, aw):
		return false
	player.air.set("_t", (BR_AT if i == 2 else (RAY_AT if aw else HEAT_AT)) - RE_AT)
	return true


## 这一槽还按着吗。真按键的再看一眼键：切窗口 / 弹出界面时松手那一下可能收不到
func _holding(i: int) -> bool:
	return bool(_held[i]) and (not bool(_held_in[i]) or Input.is_action_pressed(Player.SKILL_ACTIONS[i]))


## 成长进度 0 ~ 1：2026-12-17 起跟拳自己的武器等级走（weapon_xp/wx_skill.gd：Lv1 = 0，Lv30 = 1；原来跟玩家总等级 1 ~ 90）。
## 自检 --sn-lv=N / _lv_dbg 还是老口径：当成玩家 N 级（1 ~ 90）
func lvk() -> float:
	if _lv_dbg > 0:
		return clampf(float(clampi(_lv_dbg, 1, 90) - 1) / 89.0, 0.0, 1.0)
	return grow_k()


## 激光打多远：跟着等级走
func beam_reach(aw: bool) -> float:
	var r: Array = RAY_R if aw else HEAT_R
	return lerpf(float(r[0]), float(r[1]), lvk())


func hold_max(id: String) -> float:
	match id:
		"zy_heat":
			return lerpf(HEAT_T0, HEAT_T1, lvk())
		"zy_ray":
			return lerpf(RAY_T0, RAY_T1, lvk())
		"zy_brth":
			return lerpf(BR_T0, BR_T1, lvk())
	return 0.0


## 触屏：按着这颗技能键的手指拖动算不算转视角（touch_controls.gd 问）
func hold_aim(i: int) -> bool:
	return _hold_i == i and _hold_end < 0.0


## 这一段还剩几秒（没开着 = 0）
func win_left(i: int) -> float:
	return clampf(float(_w_t[i]), 0.0, float(_w_dur[i])) if bool(_w_on[i]) else 0.0


## 界面（同剑的 E）：桌面技能框底下写「还剩几秒 / 一共几秒」，触屏键上一排小块 + 键上写秒数
func skill_charges(i: int) -> Vector2i:
	if bool(_w_on[i]):
		return Vector2i(int(ceilf(win_left(i))), maxi(int(ceilf(float(_w_dur[i]))), 2))
	return Vector2i(-1, -1)


func _aw(_i: int) -> bool:
	return _awake()


func touch_text(i: int) -> String:
	if bool(_w_on[i]):
		return str(int(ceilf(win_left(i))))
	return super.touch_text(i)


func _hold_begin(id: String) -> void:
	_hold_i = 2 if id == "zy_brth" else 0
	_hold_aw = id == "zy_ray"
	_hold_t0 = -1.0
	_hold_end = -1.0
	_dealt = _w_dealt[_hold_i]
	_hold_min = HEAT_MIN if id == "zy_heat" else (RAY_MIN if id == "zy_ray" else BR_MIN)
	_free = false
	_reach = beam_reach(_hold_aw)
	_net_t = 0.0


## 该停了没有：松手（至少放够 _hold_min）/ 时间到了
func _hold_over(t: float) -> bool:
	var h := t - _hold_t0
	if float(_w_t[_hold_i]) <= 0.0:
		return h >= 0.12
	return h >= _hold_min and not _holding(_hold_i)


## 停。返回是不是时间到了（到点还在放 = 收尾那一下，顺便开始转冷却）；松手停的只停，随时能接着放
func _hold_stop(t: float, rec: float) -> bool:
	var done := float(_w_t[_hold_i]) <= 0.0
	_hold_rec = rec if done else CUT_REC
	_hold_close(t)
	if done:
		_w_close(_hold_i)
		_shoulder_t = 0.0
	return done


## 收画面
func _hold_close(t: float) -> void:
	if _hold_i < 0 or _hold_t0 < 0.0 or _hold_end >= 0.0:
		return
	_hold_end = t
	stat["hold"] = t - _hold_t0
	stat["segs"] = int(stat.get("segs", 0)) + 1
	if is_instance_valid(_node):
		_node.call("stop")
	var c := player.center()
	if _job == "zy_brth":
		HeroFx.send(player, FX_BREATH, c, _dir, -1000.0)
	else:
		HeroFx.send(player, FX_HEAT, c, _dir, 110.0 if _hold_aw else 100.0)


## 准星指着哪：屏幕正中那条线先碰到谁 / 哪面墙 / 哪块地；都没有就是 reach 米外。
## 玩家没动过视角时（按下就放、没拖鼠标）交战的对手在画面里就直接瞄它 —— 过肩机位的正中不一定压在人身上
func _cross_at(eye: Vector3, reach: float) -> Vector3:
	var rig := player.cam
	if not _free and float(rig.get("_mouse_idle")) < 0.1:
		_free = true
	if _free:
		rig.touch_look()      # 一直算「玩家在动视角」：镜头不抢着转回去
	var d := -rig.look_basis().z
	var o := rig.cam.global_position
	var ur: Array = rig.unyaw_ray(o, d)
	o = ur[0]
	d = ur[1]
	if not _free and _target_ok():
		var at := Proj.aim_of(_tgt)
		# 镜头被演出 / 录像接管时（cine_k）屏幕正中不是玩家的准星，直接瞄对手
		if at.distance_to(eye) < reach + Proj.body_r(_tgt) and (float(rig.cine_k) > 0.5 or d.angle_to(at - o) < 0.6):
			if _job == "zy_heat" and at.y - floor_y(at) < 2.5:
				at.y -= 0.45      # 贴着地的对手往腰下瞄一点：光从身上穿过去，接着烧到后面的地上
			elif _job == "zy_ray":
				at.y += 0.4       # 粗光柱：瞄胸口，穿过去一直烧到远处
			return at
	var s0 := maxf((player.center() - o).dot(d), 0.0) + 0.6
	var best := INF
	var out := Vector3.INF
	var slack := 0.05 if rig.touch_mode else 0.022      # 准星差一点点也算指着他（手机上松一些）
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		var s := (ep - o).dot(d)
		if s < s0 or ep.distance_to(eye) > reach + Proj.body_r(e):
			continue
		var miss := ep - o - d * s
		miss.y *= 0.55      # 上下放宽些：准星平时压在对手脚边
		var off := miss.length() / (Proj.body_r(e) + 0.3 + s * slack)
		if off < 1.0 and off < best:
			best = off
			out = ep
	if out != Vector3.INF:
		return out
	var a := o + d * s0
	var b := o + d * (s0 + reach)
	var w := player.solid_hit(a, b, 0.6)
	if w != Vector3.INF:
		b = w
	var g := _floor_hit(a, d, a.distance_to(b))
	return g if g != Vector3.INF else b


## 沿 d 走 ln 米，先碰到地面的那一点（INF = 没碰到）。离地越高步子越大
func _floor_hit(a: Vector3, d: Vector3, ln: float) -> Vector3:
	if d.y > -0.004:
		return Vector3.INF
	var s := 0.0
	while s < ln:
		var p := a + d * s
		var h := p.y - floor_y(p)
		if h <= 0.06:
			return Vector3(p.x, p.y - h, p.z)
		s += clampf(h * 0.5, 0.5, 6.0)
	return Vector3.INF


## 每帧：光 / 寒气往准星那边转（快，但不是瞬间到），人也跟着转身
func _hold_turn(eye: Vector3, reach: float, rate: float, dt: float) -> void:
	_hold_look(dt)
	var want := _cross_at(eye, reach) - eye
	if want.length_squared() > 0.25:
		want = want.normalized()
		if _hold_t0 < 0.0:
			_dir = want
		elif _dir.dot(want) > -0.98:
			_dir = _dir.slerp(want, 1.0 - exp(-rate * dt)).normalized()
		else:
			_dir = _dir.rotated(Vector3.UP, 0.2)
	var air := player.air
	if Vector2(_dir.x, _dir.z).length_squared() > 0.01:
		air.face_yaw = atan2(-_dir.x, -_dir.z)
		air.has_face = true


## 持续放的时候镜头归谁：玩家动过视角 = 全归玩家（_cross_at 里一直算「在动」）；没动过 = 稳稳把交战对手对到准星上。
## 不能交给 camera_rig 的近身自动转向：它会绕去侧面找角度，一甩八十多度，光束跟着偏出去（2026-12-15 走查抓到的）
func _hold_look(dt: float) -> void:
	var rig := player.cam
	if _free or float(rig.cine_k) > 0.01 or not _target_ok() or float(rig.get("_mouse_idle")) < 0.1:
		_hold_v = Vector2.ZERO
		return
	rig.duel_free(0.2)
	rig.set("_mouse_idle", 0.15)      # Boss 战的远景锁定也别抢（门槛是 0.45 秒没动）
	var v := Proj.aim_of(_tgt) - rig.cam.global_position
	var h := Vector2(v.x, v.z).length()
	if h < 2.0 or not _ahead(_tgt):      # 在身后 / 偏得太多：不甩镜头，按准星打
		_hold_v = Vector2.ZERO
		return
	var ey := wrapf(atan2(-v.x, -v.z) - rig.yaw, -PI, PI)
	var ep := atan2(v.y, h) - rig.pitch
	if _job == "zy_brth" and _boss_fight():      # 打 Boss 吹寒气镜头在二十米外：对手在画面里就不转，免得绕着人扫一大圈（_cross_at 半个弧度以内本来就瞄得到他）
		ey = signf(ey) * maxf(absf(ey) - 0.4, 0.0)
		ep = signf(ep) * maxf(absf(ep) - 0.3, 0.0)
	# 起步收步都带缓冲，转速有上限：目标偏着四五十度时一起手就甩过去很刺眼（2026-12-16 打 Boss 走查量到一秒一百多度）
	_hold_v = _hold_v.move_toward(Vector2(clampf(ey * 5.0, -HOLD_TURN, HOLD_TURN), clampf(ep * 5.0, -HOLD_TURN, HOLD_TURN)), HOLD_ACC * dt)
	var sx := _hold_v.x * dt
	var sy := _hold_v.y * dt
	rig.yaw += clampf(sx, -absf(ey), absf(ey))
	rig.pitch = clampf(rig.pitch + clampf(sy, -absf(ep), absf(ep)), rig.PITCH_MIN, rig.PITCH_MAX)


## 这个人这一帧该不该挨一下，挨多少秒的份（0 = 还没到）。按 _clk 算：一下一下地点也不会比按着打得多
func _hold_due(e: Node3D) -> float:
	var gap := DUEL_GAP if player.air._duel(e) else BEAM_GAP
	var rec: Array = _dealt.get(e, [-1.0, 0.0, -1.0, 0, 0.0])
	_dealt[e] = rec
	if _clk < float(rec[0]):
		return 0.0
	rec[0] = _clk + gap if _clk - float(rec[0]) > gap else float(rec[0]) + gap
	rec[4] = float(rec[4]) + gap
	return gap


## 真人挨这一下硬直多久：累计挨久了就减下来
func _pstun(e: Node3D, most: float) -> float:
	var rec: Array = _dealt.get(e, [])
	return minf(most, PSTUN_LATE) if rec.size() > 4 and float(rec[4]) > PSTUN_FULL else most


## 日冕射线的屏幕层：越攒，画面越往里收、四周越冲（整屏染色只给一点点，多了发灰）；收了慢慢退
## 放射模糊（surge）只给一点点：越肩机位是为了看得清，糊了就白拉近了
func _scr_tick(dt: float) -> void:
	if not is_instance_valid(_scr):
		_scr = null
		return
	var on := _scr_on and _job == "zy_ray" and _hold_end < 0.0
	var v := dt * (1.6 if on else 2.6)
	var p := _pw
	_scr.set("tension", move_toward(float(_scr.get("tension")), 0.08 + 0.22 * p if on else 0.0, v))
	_scr.set("surge", move_toward(float(_scr.get("surge")), 0.0, v))
	_scr.set("grade", move_toward(float(_scr.get("grade")), 0.07 * p if on else 0.0, v))
	if on:
		_scr.set("world", _end_at)
	elif float(_scr.get("tension")) <= 0.001 and float(_scr.get("surge")) <= 0.001 and float(_scr.get("grade")) <= 0.001:
		_scr.set("keep", false)      # 最后那一下的余波它自己放完再收
		if int(_scr.get("_hit_us")) < 0:
			_scr.queue_free()
		_scr = null


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	var air := player.air
	var st: int = air.state
	_clk += dt
	_chg = ChargeFx.step(_chg, player, ChargeFx.Kind.FIST, st == air.A.CHARGE, air.charge_k(), ChargeFx.lost(st, air.A))
	_wreck_t = maxf(_wreck_t - dt, 0.0)
	_shoulder_t = SHOULDER_KEEP if (_job == "zy_heat" or _job == "zy_ray") and _hold_end < 0.0 else maxf(_shoulder_t - dt, 0.0)
	if not _warmed or _warm_n != null:
		_warm_tick()
	if _awake() and player.st == Player.St.AIR and not player.dead:
		# 日曜：身上一层淡淡的暖光，一呼一吸
		player.hero.set_glow(0.2 + 0.06 * sin(Time.get_ticks_msec() * 0.006), GOLD)
	if _job != "":
		if st != air.A.ATTACK or air.move_id != _job or player.dead:
			_job_drop()
		else:
			_job_tick(float(air.get("_t")), dt)
	_w_tick(dt)
	_boss_cam_tick(dt)
	_glide.settle(player, dt, st != air.A.IDLE)
	# 终结重击和蓄力重拳（拳头那一下由 air_melee 判）：打出去的那一刻补上激波和破坏
	if st == air.A.SMASH:
		if bool(air.get("_hit_done")) and not _smash_seen:
			_smash_seen = true
			_smash_fx(str(air.get("_smash_kind")), float(air.get("_smash_k")))
	else:
		_smash_seen = false
	_pops_tick()
	_scr_tick(dt)


func _job_begin(id: String) -> void:
	_job_drop()
	_job = id
	_n = 0
	_blz_lead = 0.0
	_blz_v = Vector3.ZERO
	_tgt = player.air.target
	_dealt = {}
	_from = player.center()
	_dir = player.air._fwd()
	if id == "zy_heat" or id == "zy_ray" or id == "zy_brth":
		_hold_begin(id)


func _job_drop() -> void:
	if (_job == "zy_blz" or _job == "zy_sun") and (player.air.state == player.air.A.IDLE or player.air.state == player.air.A.PARRY):
		# 这两招的走位一秒一百多米：招一断 / 一完，冲势当场收住，不然人带着这个速度飞出去上百米（被打飞的不归这里，别抢了击退）
		player.velocity = player.velocity.limit_length(6.0)
	if _job == "zy_sun" and not _sun_hit:
		# 还没砸下来就被打断了：太阳当场暗掉，镜头马上还回去
		if is_instance_valid(_fin):
			_fin.call("abort")
		if is_instance_valid(_cine):
			_cine.call("hold_end")
	elif _job == "zy_flr" and is_instance_valid(_node):
		_node.call("abort")
	elif _hold_i >= 0:
		_hold_close(_hold_t0 + maxf(float(stat.get("hold_now", 0.0)), 0.0))      # 被打断 / 换了别的招：当场收
	_hold_i = -1
	_hold_t0 = -1.0
	_node = null
	_job = ""


func _job_tick(t: float, dt: float) -> void:
	match _job:
		"zy_heat":
			_heat_tick(t, dt, false)
		"zy_ray":
			_heat_tick(t, dt, true)
		"zy_blz":
			_blitz_tick(t)
		"zy_flr":
			_flurry_tick(t)
		"zy_brth":
			_breath_tick(t, dt)
		"zy_sun":
			if is_instance_valid(_fin):
				_fin.call("set_t", t)
			if is_instance_valid(_cine):
				_cine.call("set_t", t)
			if not _sun_hit and t >= Fin.T_HIT:
				_sun_strike()


func _target_ok() -> bool:
	return _tgt != null and is_instance_valid(_tgt) and Proj.alive(_tgt)


## 招式自己带走位的（英雄表 kdrive）：air_melee._tick_attack 每帧问
func move_drive(id: String, cdt: float) -> Vector3:
	var t := float(player.air.get("_t"))
	if id == "zy_sun" and _job == id:
		if t >= Fin.T_HIT:
			return Vector3.ZERO
		var want: Vector3 = Fin.path(t, _from, _apex, _land)
		return ((want - player.center()) / maxf(cdt, 1e-3)).limit_length(240.0)
	if id == "zy_blz" and _job == id:
		return _blitz_drive(t, cdt)
	if _hold_i >= 0 and _job == id:
		return player.air._glide(cdt, 3.5 if id == "zy_ray" else 6.0)      # 边放边慢慢挪
	return Vector3.INF


## 射线 / 乱拳 / 陨日：打出去之后也扛得住；热视线 / 寒气只扛轻的，重手照样打断
## （判定之前的霸体是英雄表的 armor；能打死的那一下不扛）
func hurt_hook(_src: Variant, info: Dictionary) -> Dictionary:
	var air := player.air
	if air.state != air.A.ATTACK or not bool(air.get("_hit_done")) or player.melee.hp <= float(info.get("dmg", 8.0)) * 0.5 + 0.5:
		return {}
	var heavy := bool(info.get("heavy", false))
	var soft := (air.move_id == "zy_heat" or air.move_id == "zy_brth") and not heavy and _hold_end < 0.0
	if not soft and not ["zy_ray", "zy_flr", "zy_sun"].has(air.move_id):
		return {}
	air._armor_hit(info, info.get("dir", Vector3.FORWARD), heavy)
	return {"res": 0}


# ---------- 打人 ----------

## e 挨一下，u 个单位。o：heavy / launch / brk / kb / stun / pstun / freeze / at / gd / stop / trauma / meter。
## 重的走 air_melee 那一整套命中反馈（顿帧、漫画星芒、碎块），轻的只记连击、震一点。返回打没打中（被挡住不算）
func _hit(e: Node3D, u: float, d: Vector3, o := {}) -> bool:
	var air := player.air
	var heavy := bool(o.get("heavy", false))
	var dmg := sk_units(u)      # 2026-12-17 武器等级：技能伤害 × 1 + 0.01 × (Lv − 1)（_hit 只给四个技能用）
	var ec := Proj.aim_of(e)
	var at: Vector3 = o.get("at", ec - d * minf(Proj.body_r(e), 0.8))
	var info := {"dmg": dmg, "dir": d, "kb": float(o.get("kb", 2.0)), "stun": float(o.get("stun", 0.5)), "launch": str(o.get("launch", "")), "heavy": heavy, "brk": bool(o.get("brk", false)),
			"ranged": bool(o.get("ranged", false)), "contact": at, "pstun": float(o.get("pstun", 0.36)), "freeze": float(o.get("freeze", 0.0)), "gd": float(o.get("gd", 0.6)), "stop": 0.0, "air": true}
	var res := _hit_one(e, info)
	air.stat_hits.append([air.move_id, dmg, res])
	if air.stat_hits.size() > 96:
		air.stat_hits.pop_front()
	if res != 0 and res != 2:
		return false
	stat["hits"] = int(stat["hits"]) + 1
	_flow(e, d, 1.1 if heavy else 0.45)
	if heavy:
		air._fx_hit(e, {"tier": 1, "heavy": true, "limb": "rh", "stop": float(o.get("stop", 0.1)), "trauma": float(o.get("trauma", 0.42)), "push": float(o.get("push", 0.08))}, at, d, dmg, res == 2)
		if str(o.get("launch", "")) != "" and e.has_method("is_launched") and bool(e.call("is_launched")):
			air._on_launch(e, str(o["launch"]), at, d, 0.1)
	else:
		var before: float = air.awaken
		air._add_combo(dmg)
		if air.awake_t <= 0.0:
			air.awaken = minf(before + float(o.get("meter", 1.6)), 100.0)
		player.cam.add_trauma(float(o.get("trauma", 0.06)))
	return true


## 挨打的身上过一道流光（heroes/sn_hit.gd；负责人 2026-12-15）。同一个目标隔一小会儿才再来一份：激光、连打一秒好多下，叠多了就糊了
func _flow(v: Variant, d: Vector3, k: float) -> void:
	if not is_instance_valid(v) or not (v is Node3D) or not (v as Node3D).is_inside_tree():
		return
	var e: Node3D = v
	var id := e.get_instance_id()
	var now := Time.get_ticks_msec()
	if now - int(_flow_at.get(id, -9999)) < (90 if k >= 0.9 else 200):
		return
	if _flow_at.size() > 64:
		_flow_at.clear()
	_flow_at[id] = now
	stat["flow"] = int(stat.get("flow", 0)) + 1
	var mv := str(player.air.move_id)
	var pal := 2 if mv == "zy_brth" else (1 if mv == "zy_heat" else (3 if _awake() else 0))
	var c := Proj.aim_of(e)
	var r := clampf(Proj.body_r(e) * 1.1, 1.0, 5.0)
	var dn := d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	if Proj.body_r(e) > 2.2:      # Boss 的部位：圈心在身子里头，画在那儿全被挡住 —— 挪到朝着我的那一面上
		var to := c - player.center()
		var l := to.length()
		if l > 0.5:
			c = player.center() + to / l * maxf(l - Proj.body_r(e) * 0.85, minf(l, 3.2))
		r = 2.6
	HitFx.hit(e, c, r, dn, pal, k)
	HeroFx.send(player, FX_FLOW, c, dn * r, float(pal) * 100.0 + k * 60.0)


## 圈里的都过一道（范围招的判定在 air_melee 里，这边只知道打中了）
func _flow_area(c: Vector3, r: float, k: float) -> void:
	for e: Node3D in _foes():
		var off := Proj.aim_of(e) - c
		if off.length() < r + Proj.body_r(e):
			_flow(e, off, k)


func _foes() -> Array:
	return Proj.targets(get_tree()).filter(func(e: Node3D) -> bool: return Proj.alive(e))


## 圈里的都挨一下，返回打中几个。o 里有 dir = 都朝那边，没有 = 从圈心往外
func _area(ctr: Vector3, r: float, u: float, o: Dictionary) -> int:
	var n := 0
	for e: Node3D in _foes():
		var off := Proj.aim_of(e) - ctr
		if off.length() > r + Proj.body_r(e):
			continue
		var d := off.normalized() if off.length_squared() > 0.01 else Vector3.UP
		if o.has("dir"):
			d = o["dir"]
		if _hit(e, u, d, o):
			n += 1
	return n


# ---------- 场景破坏 ----------

## 从 a 朝 d 探 reach 米，碰到能拆的就在那儿炸开（半径 r、力度 pw）。返回碰到的地方（INF = 前面没有）
func _ram(a: Vector3, d: Vector3, reach: float, r: float, pw: float) -> Vector3:
	if not Bk.any():
		return Vector3.INF
	var h := Bk.probe(a, a + d * reach, 0.5)
	if h.is_empty():
		return Vector3.INF
	var p: Vector3 = h["pos"]
	stat["wreck"] = int(stat["wreck"]) + 1
	Bk.smash(h, p + d * r * 0.45, r, pw, d)
	return p


## 一路往前打穿：碰到一处炸一处，最多 n 处
func _bore(a: Vector3, d: Vector3, reach: float, r: float, pw: float, n: int) -> void:
	var gone := 0.0
	for i in n:
		var p := _ram(a + d * gone, d, reach - gone, r, pw)
		if p == Vector3.INF:
			return
		gone = (p - a).dot(d) + r * 1.5
		if gone >= reach:
			return


## 地上翻一块（贴着地打的才翻）。deep = 真的砸出坑，不然只翻浅浅一层
func _dent(p: Vector3, r: float, pw: float, deep := false, max_h := 3.5) -> void:
	var g := floor_y(p)
	if p.y - g > max_h:
		return
	stat["wreck"] = int(stat["wreck"]) + 1
	var dx := _destruct()
	if dx == null or deep:
		blast(Vector3(p.x, g, p.z), r, pw)
	else:
		dx.call("blast", Vector3(p.x, g, p.z), r, pw, Vector3.ZERO, {"depth_k": 0.3})


func _punch(pos: Vector3, d: Vector3, size: float) -> void:
	stat["punch"] = int(stat["punch"]) + 1
	Fx.punch(pos, d, size)
	HeroFx.send(player, FX_PUNCH, pos, d, size * 100.0)


# ---------- 招式的 起手 / 判定 ----------

func on_move_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var c := player.center()
	var fwd: Vector3 = player.air._fwd()
	var hit := bool(data.get("hit", false))
	var pos: Vector3 = data.get("pos", c + fwd * 1.6)
	if phase == "start":
		match tag:
			"heat", "ray":
				_job_begin(id)
				var big := tag == "ray"
				Vfx.glint(_eye(fwd), Color(1.0, 0.35, 0.2), 1.8 if big else 1.0)
				Sfx.play("fist_charge", -1.0 if big else -5.0, 1.1 if big else 1.7)
				if big:
					Vfx.space_ring(_eye(fwd), 3.0, Color(1.0, 0.16, 0.06), 0.4, 0.07)
			"blz":
				_job_begin(id)
				_blitz_start()
				Sfx.play("fist_sonic_dash", -3.0, 1.1)
			"flr":
				_job_begin(id)
				Sfx.play("fist_charge", -3.0, 1.4)
			"brth":
				_job_begin(id)
				Sfx.play("whoosh_fist", -4.0, 0.6)
			"sun":
				_sun_begin(id)
			"zhuang":
				_boom_begin(c, fwd)
				player.cam.fov_punch(9.0)
				player.cam.kick_rush(1.0)
			"clap":
				Vfx.space_ring(c + fwd * 0.6, 3.0, GOLD, 0.28, 0.07)
				Sfx.play("fist_charge", -5.0, 1.5)
			"awk":
				Fx.sun_up(c, fwd)
				HeroFx.send(player, FX_AWK, c, fwd)
		return
	if phase != "hit":
		return
	if hit:
		match tag:
			"clap":
				_flow_area(c + fwd * 0.6, 7.0, 1.1)
			"zhuang":
				_flow_area(pos, 4.5, 1.3)
			"m", "m4", "am", "am4", "hv":
				_flow(player.air.target, data.get("dir", fwd), float({"m": 0.5, "am": 0.75, "am4": 1.4}.get(tag, 1.0)))
	match tag:
		"m":
			_ram(c, fwd, 2.6, 1.3, 0.6)
		"m4":
			player.cam.fov_punch(5.0)
			_punch(pos if hit else c + fwd * 1.4, fwd, 1.0)
			_ram(c, fwd, 5.5, 2.4, 1.1)
			_dent(c + fwd * 2.2, 1.8, 0.8)
		"am":
			_punch(pos if hit else c + fwd * 1.5, fwd, 0.85)
			_ram(c, fwd, 5.0, 2.0, 1.0)
		"am4":
			player.cam.fov_punch(8.0)
			_punch(pos if hit else c + fwd * 1.6, fwd, 1.7)
			_bore(c, fwd, 11.0, 3.4, 1.5, 2)
			_dent(c + fwd * 3.0, 2.8, 1.1, true)
		"hv":
			var d: Vector3 = data.get("dir", fwd)
			d = d.normalized() if d.length_squared() > 0.01 else fwd
			_punch(pos, d, 1.0 if _awake() else 0.75)
			_ram(c, d if d.y > -0.5 else fwd, 5.0, 2.2, 1.0)
			if d.y < -0.4:
				_dent(pos, 2.4, 1.0, true, 6.0)
		"clap":
			_clap(c, fwd)
		"zhuang":
			player.cam.fov_punch(10.0)
			_boom_hit(c, fwd, pos, hit)
		"awk":
			Sfx.play("clash", -3.0, 0.7)
			_dent(c, 3.0, 0.9, true, 4.0)


## 接了这个才能按住攻击蓄力。返回假 = 走 air_melee 的重拳：飞到目标身前打出去
func on_charge_release(_k: float, _kind: String) -> bool:
	return false


func _smash_fx(kind: String, k: float) -> void:
	var c := player.center()
	var fwd: Vector3 = player.air._fwd()
	var aw := 1.3 if _awake() else 1.0
	var d := fwd
	if kind == "up":
		d = (Vector3.UP + fwd * 0.35).normalized()
	elif kind == "down":
		d = (Vector3.DOWN + fwd * 0.35).normalized()
	_punch(c + d * 1.3, d, (1.0 + 1.0 * k) * aw)
	var tg: Variant = player.air.target
	if Proj.alive(tg) and Proj.aim_of(tg).distance_to(c) < 4.0 + Proj.body_r(tg):
		_flow(tg, d, 1.0 + 0.4 * k)
	_bore(c, d if kind != "down" else fwd, (5.0 + 6.0 * k) * aw, (2.2 + 1.6 * k) * aw, (1.0 + 0.8 * k) * aw, 1 + int(k * 1.99))
	_dent(c + (d * 3.0 if kind == "down" else fwd * 2.4), (2.0 + 1.8 * k) * aw, 1.0 + 0.6 * k, true, 6.0 if kind == "down" else 3.0)


# ---------- E 热视线 / 日冕射线 ----------

## 眼睛在哪：头那一块的位置往前一点
func _eye(d: Vector3) -> Vector3:
	var h: Node3D = player.hero.head
	var base := h.global_position if h != null and is_instance_valid(h) and h.is_inside_tree() else player.center() + Vector3.UP * 0.6
	return base + Vector3.UP * 0.14 + d * 0.2


func _heat_tick(t: float, dt: float, aw: bool) -> void:
	var at := RAY_AT if aw else HEAT_AT
	var reach := _reach
	var eye := _eye(_dir)
	if t < at:
		_hold_turn(eye, reach, 1.0, dt)
		return
	if _hold_end >= 0.0:
		if t >= _hold_end + _hold_rec:
			player.air._to_idle()
			_job_drop()
		return
	_hold_turn(eye, reach, 11.0 if aw else 20.0, dt)
	if _n == 0:
		_n = 1
		_hold_t0 = t
		_node = Fx.heat(eye, _dir, aw, reach)
		if is_instance_valid(_node):
			_node.set("ground", floor_y(eye))
			_node.set("floor_fn", Callable(self, "floor_y"))
			if DisplayServer.get_name() != "headless":
				_node.call("dusk")
		var key := "ray" if aw else "heat"
		stat[key] = int(stat[key]) + 1
		Sfx.play("fist_beam_wide" if aw else "fist_beam", -1.0)
		player.cam.fov_punch(6.0 if aw else 4.0)
		if aw:
			_scr_open()
	var h := t - _hold_t0
	stat["hold_now"] = h
	_pw = minf(_pw + dt / RAY_RAMP, 1.0) if aw else 0.0
	reach = minf(reach, 8.0 + BEAM_V * h)      # 光头往前窜：刚出来那零点几秒还没到头
	_end_at = _beam_end(eye, _dir, reach, aw)
	if aw:
		# 参考图：激光是金的，人身上是蓝白的
		player.hero.set_glow(0.1 + 0.12 * _pw + 0.03 * sin(h * 40.0), COLD)
	if is_instance_valid(_node):
		_node.call("aim", eye, _dir, _end_at, _pw)
	_net_t -= dt
	if _net_t <= 0.0:
		_net_t = NET_GAP
		HeroFx.send(player, FX_HEAT, eye, _end_at - eye, _pw + (10.0 if aw else 0.0))
	# 震感稳在一个小量上（原来每秒加得比回落得快，越按越抖，越肩看着晕）
	var tr := float(player.cam.get("_trauma"))
	var keep := lerpf(0.12, 0.3, _pw) if aw else 0.1
	if tr < keep:
		player.cam.add_trauma(keep - tr)
	Sfx.loop("zy_beam", "elem_fire_loop", lerpf(-7.0, -2.0, _pw), lerpf(1.1, 1.4, _pw) if aw else 1.3, 0.12)
	if aw:
		_ray_hits(eye, _dir)
		_ray_crack(eye, dt)
		var st := int(_pw * 2.999)
		if st > _stage:
			_stage = st
			_ray_up(eye)
	else:
		_beam_hits(eye, _dir, eye.distance_to(_end_at) + 1.5, HEAT_W, HEAT_DPS, {"kb": 1.0, "stun": 0.5, "ranged": true, "pstun": 0.3, "trauma": 0.04})
	if _hold_over(t) and _hold_stop(t, RAY_REC if aw else HEAT_REC):
		if aw:
			_ray_finish(eye)
		else:
			_heat_finish(eye)


func _heat_finish(eye: Vector3) -> void:
	for e: Node3D in _in_beam(eye, _dir, eye.distance_to(_end_at) + 1.5, HEAT_W):
		_hit(e, HEAT_END, _dir, {"heavy": true, "launch": "fwd", "kb": 26.0, "stun": 0.9, "ranged": true, "gd": 2.0, "stop": 0.08})
	_punch(_end_at - _dir * 0.6, _dir, 1.1)
	_ram(eye, _dir, _reach, 2.6, 1.2)
	player.cam.fov_punch(5.0)


func _scr_open() -> void:
	_scr_on = DisplayServer.get_name() != "headless" and HeroFx.ok()
	if not _scr_on:
		return
	if not is_instance_valid(_scr):
		_scr = ScreenFx.new()
		get_tree().root.add_child(_scr)
	_scr.set("keep", true)
	_scr.set("tint", Color(1.0, 0.42, 0.14))
	_scr.set("world", _end_at)


## 日冕射线又上一级：屏幕一缩一弹、视野一张、声音更沉
func _ray_up(eye: Vector3) -> void:
	stat["stage"] = maxi(int(stat.get("stage", 0)), _stage)
	if is_instance_valid(_scr):
		_scr.call("impact", eye + _dir * 8.0, 0.07 + 0.05 * float(_stage), false)
	player.cam.fov_punch(4.0 + 3.0 * float(_stage))
	player.cam.add_trauma(0.18 + 0.1 * float(_stage))
	Sfx.play("fist_boom", -5.0 + 2.5 * float(_stage), 1.25 - 0.15 * float(_stage))
	Sfx.play("fist_charge", -3.0, 1.2 + 0.2 * float(_stage))


## 光束这一刻烧到哪：墙（当场烧穿一个洞，光就接着往里钻）、地面，都没有就到头
func _beam_end(eye: Vector3, d: Vector3, reach: float, aw: bool) -> Vector3:
	var end := eye + d * reach
	var hole := lerpf(RAY_HOLE[0], RAY_HOLE[1], _pw) if aw else 1.7
	var g := _floor_hit(eye, d, reach)
	if g != Vector3.INF:
		end = g
	if Bk.any():
		var h := Bk.probe(eye, end, 0.2, 0.6)
		if not h.is_empty():
			end = h["pos"]
			if _wreck_t <= 0.0:
				_wreck_t = 0.08
				stat["wreck"] = int(stat["wreck"]) + 1
				Bk.smash(h, end + d * hole * 0.44, hole, lerpf(1.4, 2.4, _pw) if aw else 1.0, d)
				if aw:
					_pop_at(end)
			if is_instance_valid(_node):
				_node.call("burn", end, -d)
			return end
	if g != Vector3.INF:
		if is_instance_valid(_node):
			_node.call("burn", end, Vector3.UP)
		if _wreck_t <= 0.0:
			_wreck_t = 0.1
			_dent(end, lerpf(1.6, 3.0, _pw) if aw else 1.3, lerpf(1.0, 1.6, _pw) if aw else 0.8)
		if aw:
			_pop_at(end)
	return end


## 日冕射线底下的地跟着裂开：沿着光束挑一处，过一会儿炸起来；越攒炸得越密
func _ray_crack(eye: Vector3, dt: float) -> void:
	_pop_t -= dt
	if _pop_t > 0.0:
		return
	_pop_t = lerpf(0.3, 0.1, _pw)
	var far := eye.distance_to(_end_at)
	if far < 9.0:
		return
	var m := eye + _dir * randf_range(8.0, minf(far, 42.0))
	var gy := floor_y(m)
	if m.y - gy < 7.0:
		_pop_at(Vector3(m.x, gy, m.z))


## 光束上的人（离光束不超过 w 加体型）
func _in_beam(eye: Vector3, d: Vector3, reach: float, w: float) -> Array:
	return _foes().filter(func(e: Node3D) -> bool:
		var off := Proj.aim_of(e) - eye
		var al := off.dot(d)
		return al >= 0.0 and al <= reach + Proj.body_r(e) and (off - d * al).length() <= w + Proj.body_r(e))


func _beam_hits(eye: Vector3, d: Vector3, reach: float, w: float, dps: float, o: Dictionary) -> void:
	var most := float(o["pstun"])
	for e: Node3D in _in_beam(eye, d, reach, w):
		var due := _hold_due(e)
		if due > 0.0:
			o["pstun"] = _pstun(e, most)
			_hit(e, dps * due, d, o)


func _ray_hits(eye: Vector3, d: Vector3) -> void:
	_beam_hits(eye, d, eye.distance_to(_end_at) + 1.5, lerpf(RAY_W[0], RAY_W[1], _pw), lerpf(RAY_DPS[0], RAY_DPS[1], _pw),
			{"kb": 1.0, "stun": 0.7, "brk": true, "ranged": true, "pstun": 0.4, "trauma": lerpf(0.04, 0.09, _pw)})


## 收的那一下：攒了几成就炸几成。光束上的人轰飞，打中的地方炸开一大团，屏幕一缩一弹
func _ray_finish(eye: Vector3) -> void:
	var p := _pw
	for e: Node3D in _in_beam(eye, _dir, _reach, lerpf(RAY_W[0], RAY_W[1], p) + 0.6):
		_hit(e, lerpf(RAY_END[0], RAY_END[1], p), _dir, {"heavy": true, "launch": "fwd", "kb": lerpf(30.0, 50.0, p), "stun": 1.1, "brk": true, "ranged": true, "gd": 9.0, "stop": lerpf(0.08, 0.17, p), "trauma": lerpf(0.35, 0.7, p)})
	if is_instance_valid(_scr):
		_scr.call("impact", _end_at, 0.3 + 0.7 * p, false)      # 不带黑白帧：对着浅色场景那一帧几乎全白
	player.cam.fov_punch(6.0 + 9.0 * p)
	player.cam.add_trauma(0.25 + 0.35 * p)
	Sfx.play("fist_boom", 0.0 + 2.0 * p, 0.95 - 0.25 * p)
	Sfx.play("quake", -4.0 + 3.0 * p, 1.0)
	_punch(eye + _dir * 2.0, _dir, 1.2 + 1.8 * p)
	var size := 1.2 + 1.6 * p
	Fx.eruption(_end_at, size)
	HeroFx.send(player, FX_POP, _end_at, Vector3.UP, size)
	blast(_end_at, lerpf(4.0, 8.0, p), lerpf(1.6, 2.5, p), _dir)
	_bore(eye, _dir, _reach, lerpf(3.0, 6.5, p), lerpf(1.6, 2.4, p), 2 + int(p * 3.0))


func _pop_at(p: Vector3) -> void:
	if _pops.size() >= 14:
		return
	for q: Array in _pops:
		if (q[0] as Vector3).distance_to(p) < 3.2:
			return
	_pops.append([p, Combat.now() + RAY_POP, 0.9 + 1.0 * _pw, false])


func _pops_tick() -> void:
	if _pops.is_empty():
		return
	var now := Combat.now()
	for i in range(_pops.size() - 1, -1, -1):
		var q: Array = _pops[i]
		if bool(q[3]):
			if now > float(q[1]) + 0.7:
				_pops.remove_at(i)      # 炸过的地方过一会儿才能再炸（停在一处烧就一轮一轮地炸）
			continue
		if now < float(q[1]):
			continue
		q[3] = true
		var p: Vector3 = q[0]
		var size := float(q[2])
		Fx.eruption(p, size)
		HeroFx.send(player, FX_POP, p, Vector3.UP, size)
		blast(p + Vector3.UP * 0.5, 2.2 + 1.3 * size, 1.0 + 0.5 * size, Vector3.UP)
		stat["wreck"] = int(stat["wreck"]) + 1
		player.cam.add_trauma(0.06 * size)
		Sfx.play("fist_boom", -8.0 + 2.0 * size, randf_range(0.9, 1.15))


# ---------- Z 超速连打 ----------

## 真人斗法里没贴上就不许闪过去（air_moves.gd「真人斗法的近身」）：原地打，够得着才算
func _blitz_free() -> bool:
	var air := player.air
	return _target_ok() and (not air._duel(_tgt) or air._stuck(_tgt))


## 真人斗法的规矩：不追身。人还没贴上（也没被打进硬直）就照带突进的招那样，朝按下那一刻的方向直冲，最多 BLZ_R 米、不拐弯；冲空了第一拳打空就断
func _blitz_start() -> void:
	if not _target_ok() or _blitz_free():
		return
	var d := Proj.aim_of(_tgt) - player.center()
	var far := clampf(d.length() - float(player.air._gap(_tgt)), 0.0, BLZ_R)
	_blz_lead = BLZ_LEAD
	_blz_v = d.normalized() * far / (BLZ_AT + BLZ_LEAD)


func _blitz_at(i: int) -> Vector3:
	var gap: float = player.air._gap(_tgt)
	var tc := Proj.aim_of(_tgt)
	if i >= BLZ_N:
		return tc - _dir * gap
	var p := tc - _dir.rotated(Vector3.UP, BLZ_ANG[i]) * gap + Vector3.UP * BLZ_Y[i]
	p.y = maxf(p.y, floor_y(p) + 1.0)
	return p


func _blitz_drive(t: float, cdt: float) -> Vector3:
	if t < BLZ_AT + _blz_lead and _blz_v != Vector3.ZERO:
		var left := BLZ_AT + _blz_lead - t
		return _blz_v * clampf(left / maxf(cdt, 1e-3), 0.0, 1.0)
	if not _blitz_free():
		return _dir * 10.0 if _tgt == null and t < 0.3 else Vector3.ZERO
	var air := player.air
	var to := Proj.aim_of(_tgt) - player.center()
	if Vector2(to.x, to.z).length_squared() > 0.01:
		air.face_yaw = atan2(-to.x, -to.z)
		air.has_face = true
	if _n > BLZ_N:
		return Vector3.ZERO      # 最后一拳打完：站住，看着人飞出去
	return ((_blitz_at(_n) - player.center()) / maxf(cdt, 1e-3)).limit_length(190.0)


func _blitz_tick(t: float) -> void:
	var air := player.air
	if _n == 0 and _blitz_free() and t >= BLZ_AT + _blz_lead and _blz_lead < BLZ_WAIT \
			and Proj.aim_of(_tgt).distance_to(player.center()) > float(air._gap(_tgt)) + 2.4:
		# 这一帧卡了一下（网页 / 手机第一次放）：时钟到了人还没冲到。等人到了再出拳，后面几拳跟着往后挪
		_blz_lead = t - BLZ_AT + 0.001
		return
	while _n < BLZ_N and t >= BLZ_AT + _blz_lead + BLZ_GAP * float(_n):
		var d := _to_target()
		Vfx.body_ghost(player.visual, Color(1.0, 0.8, 0.45), 0.55, 0.26)
		air.rig.play("zy_j1" if _n % 2 == 0 else "zy_j2")
		var landed := false
		if _target_ok():
			if Proj.aim_of(_tgt).distance_to(player.center()) <= float(air._gap(_tgt)) + 2.4:
				landed = _hit(_tgt, BLZ_DMG, d, {"kb": 0.5, "stun": 0.5, "pstun": 0.45, "trauma": 0.07})
		else:
			landed = _area(player.center() + d * 2.0, 2.2, BLZ_DMG, {"dir": d, "kb": 0.5, "stun": 0.5, "pstun": 0.45}) > 0
		var at := player.center() + d * 1.3
		Fx.strike(at, d, 1.0)
		HeroFx.send(player, FX_STRIKE, at, d, 1.0)
		Sfx.play("punch" if landed else "whoosh_fist", -3.0, randf_range(1.05, 1.3))
		_ram(player.center(), d, 3.2, 1.5, 0.8)
		if _n == 0:
			stat["blitz"] = int(stat["blitz"]) + 1
			if not landed:
				air._to_idle()      # 第一拳打空就断
				_job_drop()
				return
		_n += 1
	if _n == BLZ_N and t >= BLZ_LAST + _blz_lead:
		_n += 1
		air.rig.play("zy_end")
		var c := player.center()
		var d2 := _to_target()
		if _target_ok() and Proj.aim_of(_tgt).distance_to(c) <= float(air._gap(_tgt)) + 3.0:
			_hit(_tgt, BLZ_END, d2, {"heavy": true, "launch": "fwd", "kb": 30.0, "stun": 0.95, "gd": 2.0, "stop": 0.13, "trauma": 0.4})
		_punch(c + d2 * 1.3, d2, 1.8)
		player.cam.fov_punch(8.0)
		Sfx.play("fist_boom", -1.0, 1.0)
		_bore(c, d2, 9.0, 3.2, 1.4, 2)
		_dent(c + d2 * 2.5, 2.8, 1.1, true)


func _to_target() -> Vector3:
	if _target_ok():
		var v := Proj.aim_of(_tgt) - player.center()
		if v.length_squared() > 0.01:
			return v.normalized()
	return _dir


# ---------- 觉醒 Z 光速乱拳 ----------

func _flurry_tick(t: float) -> void:
	var air := player.air
	var c := player.center()
	if _n == 0 and t >= FLR_AT:
		stat["flurry"] = int(stat["flurry"]) + 1
		Sfx.play("fist_rush", 0.0)
		_node = Fx.flurry(c, _dir, FLR_GAP * float(FLR_N))
		HeroFx.send(player, FX_FLURRY, c, _dir)
	var side := _dir.cross(Vector3.UP).normalized()
	while _n < FLR_N and t >= FLR_AT + FLR_GAP * float(_n):
		_area(c + _dir * 3.6, 5.6, FLR_DMG, {"dir": _dir, "kb": 0.4, "stun": 0.55, "pstun": 0.45, "gd": 0.7, "trauma": 0.05})
		Vfx.body_ghost(player.visual, Color(1.0, 0.8, 0.45), 0.4, 0.18)
		air.rig.play("zy_j1" if _n % 2 == 0 else "zy_j2")
		Sfx.play("punch", -9.0, randf_range(1.0, 1.15))
		# 每一下朝锥形里换一个方向打：墙被一片一片打烂
		_ram(c, (_dir + side * 0.45 * sin(float(_n) * 2.4) + Vector3.UP * 0.25 * cos(float(_n) * 1.7)).normalized(), 9.0, 2.2, 1.1)
		if _n % 3 == 1:
			_dent(c + _dir * (3.0 + float(_n) * 0.5), 2.0, 0.9)
		_n += 1
	if _n == FLR_N and t >= FLR_LAST:
		_n += 1
		air.rig.play("zy_end")
		_area(c + _dir * 3.8, 6.4, FLR_END, {"dir": _dir, "heavy": true, "launch": "fwd", "kb": 34.0, "stun": 0.95, "gd": 3.0, "stop": 0.14, "trauma": 0.5})
		_punch(c + _dir * 1.6, _dir, 3.2)
		player.cam.fov_punch(11.0)
		ScreenFx.kick(self, c + _dir * 5.0, 0.45, false, Color(1.0, 0.6, 0.2))
		Sfx.play("fist_boom", 2.0, 0.8)
		Sfx.play("quake", -3.0, 1.1)
		for k: float in [-0.5, 0.0, 0.5]:
			_bore(c, (_dir + side * k).normalized(), 15.0, 4.2, 1.8, 2)
		if alt() < 4.0:
			var g := Vector3(c.x, floor_y(c) + 0.4, c.z)
			trench(g + _dir * 2.5, g + _dir * 15.0, 5.0, 1.5)


# ---------- Q 极寒吐息 ----------

func _breath_tick(t: float, dt: float) -> void:
	var mouth := _eye(_dir) - Vector3.UP * 0.16
	if t < BR_AT:
		_hold_turn(mouth, BR_R, 1.0, dt)
		return
	if _hold_end >= 0.0:
		if t >= _hold_end + _hold_rec:
			player.air._to_idle()
			_job_drop()
		return
	_hold_turn(mouth, BR_R, 13.0, dt)
	if _n == 0:
		_n = 1
		_hold_t0 = t
		stat["breath"] = int(stat["breath"]) + 1
		_node = Fx.breath(mouth, _dir, BR_R, floor_y(mouth))
		if is_instance_valid(_node):
			_node.set("floor_fn", Callable(self, "floor_y"))
		Sfx.play("fist_frost", 1.0)
		player.cam.fov_punch(5.0)
	stat["hold_now"] = t - _hold_t0
	if is_instance_valid(_node):
		_node.call("blow", mouth, _dir)
	_net_t -= dt
	if _net_t <= 0.0:
		_net_t = NET_GAP
		HeroFx.send(player, FX_BREATH, mouth, _dir * BR_R, alt())
	Sfx.loop("zy_breath", "elem_wind_loop", -3.0, 1.1, 0.15)
	player.cam.add_trauma(0.7 * dt)
	# 吹到的墙一块块崩掉，地上翻起一层
	if _wreck_t <= 0.0:
		_wreck_t = 0.12
		var side := _dir.cross(Vector3.UP).normalized()
		var k := float(_n)
		_n += 1
		_ram(mouth, (_dir + side * 0.3 * sin(k * 2.4) + Vector3.UP * 0.18 * cos(k * 1.7)).normalized(), BR_R, 2.6, 1.1)
		if _n % 3 == 0:
			_dent(mouth + _dir * (5.0 + 5.0 * float(_n % 4)) + side * 2.0 * sin(k * 1.3), 2.4, 0.7)
	for e: Node3D in _in_cone(mouth):
		var due := _hold_due(e)
		var rec: Array = _dealt[e]
		rec[1] = float(rec[1]) + dt
		if float(rec[1]) >= BR_FRZ and _clk >= float(rec[2]) and (int(rec[3]) == 0 or not player.air._duel(e)):
			_freeze(e)
		elif due > 0.0 and _clk >= float(rec[2]):
			_hit(e, BR_DPS * due, _dir, {"kb": 2.0, "stun": 0.6, "brk": true, "ranged": true, "pstun": _pstun(e, 0.4), "gd": 0.0, "trauma": 0.03, "meter": 1.4})
	if _hold_over(t) and _hold_stop(t, BR_REC):
		# 时间到了的最后一口：吹着的、还没冻上的当场冻住
		for e: Node3D in _in_cone(mouth):
			var rec: Array = _dealt.get(e, [0.0, 0.0, -1.0, 0, 0.0])
			if float(rec[1]) > 0.15 and _clk >= float(rec[2]) and (int(rec[3]) == 0 or not player.air._duel(e)):
				_dealt[e] = rec
				_freeze(e)


func _in_cone(mouth: Vector3) -> Array:
	return _foes().filter(func(e: Node3D) -> bool:
		var off := Proj.aim_of(e) - mouth
		var ln := off.length()
		var br := Proj.body_r(e)
		return ln <= BR_R + br and (ln < 1.5 + br or off.normalized().dot(_dir) >= BR_COS))


## 冻住：这一下带着冻住那段时间的伤害（冻着的时候不再一下下地跳）
func _freeze(e: Node3D) -> void:
	var rec: Array = _dealt[e]
	if not _hit(e, BR_DPS * BR_FRZ_T, _dir, {"kb": 0.5, "stun": BR_FRZ_T + 0.2, "brk": true, "ranged": true, "pstun": BR_FRZ_T, "freeze": BR_FRZ_T, "gd": 0.0, "trauma": 0.12, "meter": 3.0}):
		return
	rec[2] = _clk + BR_FRZ_T
	rec[3] = int(rec[3]) + 1
	stat["frozen"] = int(stat.get("frozen", 0)) + 1
	Sfx.play("ice_form", -2.0, 1.1)
	Vfx.space_ring(Proj.aim_of(e), 1.8, Color(0.42, 0.78, 1.0), 0.35, 0.05)


# ---------- 觉醒 Q 音爆冲撞 ----------

func _boom_begin(c: Vector3, fwd: Vector3) -> void:
	stat["boom"] = int(stat["boom"]) + 1
	var t: Node3D = player.air.target
	var d := fwd
	var dist := 16.0
	if t != null and is_instance_valid(t) and Proj.alive(t):
		var v := Proj.aim_of(t) - c
		d = v.normalized() if v.length_squared() > 0.01 else fwd
		dist = clampf(v.length(), 4.0, BOOM_R + 4.0)
	_dir = d
	_from = c
	Fx.boom(c, d, dist, 0.17)
	HeroFx.send(player, FX_BOOM, c, d, dist)
	Sfx.play("fist_sonic_dash", 1.0, 0.95)
	# 拦路的墙先撞开，人才过得去
	_bore(c, d, dist, 3.4, 1.6, 5)


func _boom_hit(c: Vector3, fwd: Vector3, pos: Vector3, hit: bool) -> void:
	var at := pos if hit else c + _dir * 1.5
	ScreenFx.kick(self, at, 0.4, false, Color(1.0, 0.6, 0.2))
	Sfx.play("fist_boom", 1.0, 0.85)
	_bore(c, _dir, 12.0, 4.2, 1.8, 3)
	_dent(c + fwd * 2.0, 3.8, 1.3, true)
	if alt() < 4.0 and _from.distance_to(c) > 4.0:
		trench(Vector3(_from.x, floor_y(_from) + 0.4, _from.z) + _dir * 2.0, Vector3(c.x, floor_y(c) + 0.4, c.z), 3.0, 1.2)


# ---------- R 雷霆拍掌 ----------

func _clap(c: Vector3, fwd: Vector3) -> void:
	stat["clap"] = int(stat["clap"]) + 1
	var h := alt()
	var low := h < 5.0
	var p := c + fwd * 0.75 + Vector3.UP * 0.25
	var g := Vector3(c.x, floor_y(c), c.z) if low else c - Vector3.UP * 0.95
	Fx.clap(p, fwd, g, low)
	HeroFx.send(player, FX_CLAP, p, fwd, h)
	Sfx.play("fist_clap", 3.0)
	Sfx.play("quake", -5.0)
	ScreenFx.kick(self, p, 0.35, false, Color(1.0, 0.75, 0.4))
	player.cam.slam(1.0)
	player.cam.fov_punch(8.0)
	# 一圈震波把四周的墙和地一起掀了
	if low:
		blast(g, 4.2, 1.2)
	var side := fwd.cross(Vector3.UP).normalized()
	for i in 8:
		var a := TAU * float(i) / 8.0
		var out := fwd * cos(a) + side * sin(a)
		_ram(c, out, 9.0, 2.8, 1.3)
		if low and i % 2 == 0:
			_dent(c + out * 6.0, 2.6, 1.0)


# ---------- 觉醒 R 陨日 ----------

func _sun_begin(id: String) -> void:
	_job_begin(id)
	stat["sun"] = int(stat["sun"]) + 1
	_sun_hit = false
	var c := player.center()
	var f: Vector3 = player.air._fwd()
	var aim := c + f * 14.0
	if _target_ok():
		aim = Proj.aim_of(_tgt)
	aim = c + (aim - c).limit_length(SUN_FAR)
	var g := floor_y(aim)
	# 目标离地不远就砸在地上，在高空就砸在它身上
	_land = Vector3(aim.x, g, aim.z) if aim.y - g < 12.0 else aim - Vector3.UP
	var flat := Vector3(_land.x - c.x, 0.0, _land.z - c.z)
	_dir = flat.normalized() if flat.length_squared() > 1.0 else Vector3(f.x, 0.0, f.z).normalized()
	_from = c
	# 头顶有东西就少冲一点
	var up := c + Vector3.UP * Fin.APEX_H - _dir * 2.0
	var roof := player.solid_hit(c, up, 0.6, 0.5, 0.0)
	_apex = up if roof == Vector3.INF else c + (up - c).normalized() * maxf(c.distance_to(roof) - 2.0, 3.0)
	if HeroFx.ok():
		if is_instance_valid(_fin):
			_fin.call("abort")
		_fin = Fin.make(c, _apex, _land, _dir, true)
		_fin.set("floor_fn", Callable(self, "floor_y"))
		_fin.set("body", Callable(player, "center"))
		Vfx.root.add_child(_fin)
	DmgPop.mark_ult(Fin.T_BURST + 1.2)
	HeroFx.send(player, FX_SUN, c, _land - c, _apex.y - c.y)
	if AwakenCine.enabled and DisplayServer.get_name() != "headless":
		if is_instance_valid(_cine):
			_cine.queue_free()
		var n: Node = FinCine.new()
		for kv: Array in [["player", player], ["c", c], ["apex", _apex], ["land", _land], ["fwd", _dir]]:
			n.set(str(kv[0]), kv[1])
		_cine = n
		add_child(n)


func _sun_strike() -> void:
	_sun_hit = true
	# 判定这一帧画面就要砸到底：画面和镜头的时钟当场对到那一刻（下面的顿帧会把这一帧冻住）
	for n: Variant in [_fin, _cine]:
		if is_instance_valid(n):
			(n as Node).call("set_t", Fin.T_HIT + 0.001)
			(n as Node).call("_process", 0.0)
	_area(_land + Vector3.UP, Fin.HIT_R, SUN_HIT, {"heavy": true, "kb": 8.0, "stun": 1.3, "brk": true, "ranged": true, "pstun": 0.9, "gd": 9.0, "stop": 0.0, "trauma": 0.5})
	blast(_land, 8.0, 2.2)
	stat["wreck"] = int(stat["wreck"]) + 1
	Combat.hitstop(SUN_STOP, 0.0)
	if is_instance_valid(_cine):
		_cine.call("hit")
	else:
		ScreenFx.kick(self, _land + Vector3.UP * 2.0, 1.0, true, Color(1.0, 0.5, 0.16))
	var tw := create_tween()
	tw.tween_interval(Fin.T_BURST - Fin.T_HIT)
	tw.tween_callback(_sun_burst)
	for i in Fin.AFTER_N:
		tw.tween_interval(Fin.AFTER_GAP)
		tw.tween_callback(_sun_after)
	tw.tween_interval(0.1)
	tw.tween_callback(_sun_end)


## 日冕爆发：一大圈人掀上天；场景从落点往上炸两层，再一圈圈往外炸出去（跟着地上荡出去的冲击环）。
## 方位跟着砸的方向定、不随机：同一处再放一次，联机的破坏记录里是同一批
func _sun_burst() -> void:
	if not is_instance_valid(player) or player.dead:
		return
	_area(_land + Vector3.UP, Fin.AOE_R, SUN_BURST, {"heavy": true, "launch": "up", "kb": 36.0, "stun": 1.2, "brk": true, "ranged": true, "pstun": 0.9, "gd": 9.0, "stop": 0.0, "trauma": 0.7})
	blast(_land + Vector3.UP * 2.0, 8.0, 2.5)
	var side := _dir.cross(Vector3.UP).normalized()
	var rt := create_tween()
	for h: float in SUN_RUIN_UP:
		rt.tween_callback(blast.bind(_land + Vector3.UP * h, 8.0, 2.2, Vector3.UP))
	rt.tween_interval(0.04)
	for ring: Array in SUN_RUIN_RINGS:
		var n := int(ring[1])
		for i in n:
			var a := TAU * (float(i) + 0.5) / float(n)
			var out := _dir * cos(a) + side * sin(a)
			for lv in int(ring[2]):
				rt.tween_callback(blast.bind(_land + out * float(ring[0]) + Vector3.UP * (3.0 + 8.0 * float(lv)), 8.0, 2.0, out))
			if i % 3 == 2:
				rt.tween_interval(0.016)
		rt.tween_interval(0.05)


func _sun_after() -> void:
	if is_instance_valid(player) and not player.dead:
		_area(_land + Vector3.UP * 3.0, Fin.AOE_R + 4.0, SUN_AFTER, {"dir": Vector3.UP, "kb": 2.0, "stun": 0.6, "ranged": true, "pstun": 0.4, "meter": 0.3})


func _sun_end() -> void:
	if is_instance_valid(player) and not player.dead:
		player.air.end_awaken()


# ---------- 别人那边只画（net.gd → hero_fx.gd 的 remote）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _line_col: Color) -> void:
	if not HeroFx.ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	match kind:
		FX_PUNCH:
			Fx.punch(pos, d, clampf(roll * 0.01, 0.3, 4.0))
		FX_HEAT:
			var over := roll >= 99.0
			var r := roll - 100.0 if over else roll
			Fx.remote_hold("ray" if r >= 9.9 else "heat", pos, dir, r - 10.0 if r >= 9.9 else r, over)
		FX_POP:
			Fx.eruption(pos, clampf(roll, 0.6, 3.0))
		FX_STRIKE:
			Fx.strike(pos, d, 1.0)
		FX_FLURRY:
			Fx.flurry(pos, d, FLR_GAP * float(FLR_N))
		FX_BREATH:
			Fx.remote_hold("breath", pos, dir, roll, roll < -500.0)
		FX_CLAP:
			Fx.clap(pos, d, pos - Vector3.UP * (1.2 + (maxf(roll, 0.0) if roll < 5.0 else 0.0)), roll < 5.0)
			Sfx.play("fist_clap", -2.0)
		FX_BOOM:
			Fx.boom(pos, d, clampf(roll, 4.0, 24.0), 0.17)
		FX_AWK:
			Fx.sun_up(pos, d)
		FX_FLOW:
			HitFx.remote(pos, dir, roll)
		FX_SUN:
			var land := pos + dir.limit_length(SUN_FAR + 30.0)
			var flat := Vector3(dir.x, 0.0, dir.z)
			var f := flat.normalized() if flat.length_squared() > 1.0 else Vector3.FORWARD
			Vfx.root.add_child(Fin.make(pos, pos + Vector3.UP * clampf(roll, 3.0, 30.0) - f * 2.0, land, f, false))


## 载入时预热（hero_fx.gd 的 warm 摆到镜头前）
static func warm_nodes() -> Array:
	var out: Array = (load("res://scripts/heroes/sn_art.gd") as GDScript).call("warm_nodes")
	out.append_array(Fx.warm_nodes())
	out.append_array(Fin.warm_nodes())
	out.append_array(QiFx.warm_nodes())
	out.append_array(ChargeFx.warm_nodes([ChargeFx.Kind.FIST]))
	return out
