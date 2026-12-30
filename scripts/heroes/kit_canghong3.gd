extends "res://scripts/heroes/kit_canghong2.gd"
## 苍鸿（剑）四个技能的重做（2026-12-14，负责人给的参考视频 20261214-113158.mp4；设计在 _tasks/sword_skills/DESIGN.md）。
## 写成 kit_canghong2.gd 的子类：M1 四段、剑痕 / 归剑、蓄力光刀、觉醒那些都照旧用上面那一份，这里只换四个技能键。
##
##   E 无限剑气：按下进入剑气状态（4 秒，随等级涨到 8 秒；觉醒再 +1.5），状态里每按一下就是一道贯穿的剑气，不限次数，
##       手快出得多（最快约每秒 10 道），按住不放自动连发（慢一半）；到点收势：交叉的两道大剑气。冷却从状态结束才开始转。
##   Z 剑盾：一圈高过人的光剑绕身飞旋（招架架势照旧；觉醒 = 剑域 6 米），贴上来的被剑锋刮；收势时光剑往外迸出去，钉在地上，一秒后消融。
##   Q 断空·剑落：隔空一挑，目标头顶凝出一圈悬剑 → 交叉两斩 → 悬剑一柄一柄落下来 → 正中一柄巨剑坠下把人掀起来。觉醒 = 天裂：更大更多。
##   R 无量剑海（视频里的「无限剑制」）：近景 → 镜头升降拉远，身周凝出几圈飞剑（柄数随等级 40 → 240），一柄一柄射出去，每一柄单独结算；
##       有首领就全落在首领身上，否则随机落在场上的敌人 / 生灵身上；钉在身上或地上，一秒后消融。
##   觉醒 R 一剑开天门（终结）：天幕被划开，一柄四十多米的巨剑从口子里现形，后仰蓄势、抡圆了劈到底；放完觉醒结束。
##
## 画面件：heroes/cg_swarm.gd（飞剑群，一个 MultiMesh）· heroes/cg_oath.gd（觉醒终结，本体在 fx/crimson_oath）· heroes/cg_cine3.gd（两招大招的镜头）。
## 故意不写 class_name。

const K2 := preload("res://scripts/heroes/kit_canghong2.gd")
const Swarm := preload("res://scripts/heroes/cg_swarm.gd")
const Gate := preload("res://scripts/heroes/cg_oath.gd")
const YinFx := preload("res://scripts/heroes/cg_yin.gd")      # 觉醒的蓄力「阴魔斩」，这里只管预热，放在 kit_canghong2.gd
const Cine3 := preload("res://scripts/heroes/cg_cine3.gd")
const M1Fx := preload("res://scripts/heroes/cg_m1_fx.gd")
const QiFx := preload("res://scripts/heroes/cg_qi_fx.gd")
const Look := preload("res://scripts/weapon_skin/ws.gd")            # 剑光外观：配色和买到哪几套
const ChargeWarm := preload("res://scripts/weapon_skin/charge_fx.gd")   # 蓄力气旋，预热按这个名字找
const SkinFx := preload("res://scripts/weapon_skin/ws_stage.gd")     # 剑光外观：画面
const ScreenFx := preload("res://scripts/heroes/cg_screen.gd")

# ---- R 无量剑海 ----
const SEA_N0 := 40            # 一级时几柄
const SEA_N1 := 240           # 满级（90 级）时几柄
const SEA_LITE := 0.6         # 手机 / 网页档打几折
const SEA_CROWN := 10         # 贴身的那一圈（大一号，最后射，一柄顶三柄）
const SEA_CROWN_W := 3.0
const SEA_FIRE := 1.5         # 起手之后多久开始射（= 英雄表 cg_sea 的 hit；剑阵在这之前凝完）
const SEA_DUR0 := 1.3         # 一级：全部射完用多久
const SEA_DUR1 := 2.6         # 满级
const SEA_TAIL := 0.5         # 最后一柄射出去之后人再定多久
const SEA_DMG0 := 3.0         # 一级：全部命中合计几个单位
const SEA_DMG1 := 6.0         # 满级
const SEA_RANGE := 70.0       # 多远以内的算「场上的」
# 飞远了也打得到、看得见（2026-12-14 深夜，负责人：「当玩家飞远后，就看不到技能释放命中的表现了，优化一下这块的逻辑，增加可视距离」）
const SEA_RANGE_FAR := 160.0  # 镜头正对着的：这么远以内都算；近处一个都没有时，这么远以内的也都算
# 2026-12-15 负责人：「离 boss 远了之后，就没办法命中」—— 首领战（boss_kit）跑出 320 米才算脱战，原来首领也只认到 160 米，中间这一段剑全撒在自己脚前
const SEA_RANGE_BOSS := 400.0 # 首领 / 镜头锁着的 / 正打着的：这么远以内都算（比 bk_director.flee_r 320 大）
const SEA_AIM_COS := 0.9      # 「镜头正对着的」：和镜头朝向的夹角在 26 度以内（俯视图上量）
const SEA_FAR_REF := 38.0     # 离镜头超过这么远的剑、轨迹线、落点的光按距离放大（不然只剩几个像素）；
                              # 定在 38：近处放招时远景镜头离剑阵最远那一侧三十几米，那个取景不能变
const SEA_FAR_MAX := 10.5     # 最多放大几倍（400 米以外封顶；原来 3.5 = 133 米，首领放宽到 400 米后跟着放宽）
const SEA_FAR_POW := 1.0      # 1 = 超过 SEA_FAR_REF 之后在屏幕上一样大
const SEA_RING0 := 2.6        # 第一圈的半径
const SEA_RING_GAP := 1.3     # 圈和圈隔多远
const SEA_SPACING := 0.95     # 一圈里剑和剑隔多远
const SEA_SHOW0 := 0.5        # 外面几圈从这一刻起凝（= 镜头近景结束）
const SEA_METER := 15.0       # 整招一共涨多少觉醒槽
const SEA_CAM_HOLD := 0.4     # 开射之后远景再定多久（占整段的比例），之后交回跟随机位
                              # 目标离得远（Cine3.SEA_FAR_AT 米以外）时不提前交回：镜头在身后望着远处的落点，一直到收招
# ---- E 无限剑气 ----
const QI_T0 := 3.0            # 一级：状态持续几秒（2026-12-14 负责人：「现在能一直放，有问题，要在一定时间范围内可以持续放」—— 窗口收短、脚下有量表）
const QI_T1 := 6.0            # 满级
const QI_T_AW := 1.0          # 觉醒再加
const QI_GAP := 0.09          # 两道之间最少隔这么久
const QI_AUTO := 0.2          # 按住不放：隔这么久自动出一道
const QI_BUF := 0.14          # 按早了记这么久
const QI_DMG := 0.14          # 每道几个单位
const QI_DMG_AW := 0.17
const QI_END := 0.6           # 收势的交叉两道
const QI_END_AW := 0.9
const QI_REACH := 30.0
const QI_REACH_AW := 38.0
const QI_SPEED := 58.0        # 三十米飞半秒：看得见一道道光刃往前推
const QI_R := 2.7             # 新月半径（弦长约 1.8 倍；蓄力剑光是 2.8 ~ 4.0）
const QI_R_AW := 3.7          # 觉醒 = 血刃（蓄力的血刃是 5 ~ 7.5，这里一秒九道，小一号）
const QI_RING_GAP := 11.0     # 沿途每隔这么远立一圈破空的波动（大的那一道一半）
const QI_BIG_EVERY := 4       # 每第几道大一号
const QI_BIG_K := 1.32
const QI_RING_R := 1.9        # 脚下量表多大
## E 的场景破坏（2026-12-14 负责人：「e技能我希望也是可以破坏场景的，接入通用的破坏接口，觉醒后的e能破坏的强度更高」）。
## 每道剑气飞的路上探「能拆的东西」（scripts/breakable/bk.gd 的 Bk.probe：关卡体素楼 + 登记在册的房子），碰到了就在那儿走 Destruct.blast 开一个洞。
## 每组两个数：[平时, 觉醒]
const QI_WK_R := [2.2, 3.6]          # 一个洞多大（米）；每第四道大的那一道 × QI_WK_BIG
const QI_WK_POW := [0.9, 1.8]        # 力度（Destruct：1 = 普通重手，1.5 以上 = 大招）
const QI_WK_N := [1, 3]              # 一道剑气最多开几个洞：平时碰到就打一个，觉醒一路切进去
const QI_WK_N_BIG := [2, 5]
const QI_WK_BIG := 1.35
const QI_WK_RATE := [6.0, 11.0]      # 一秒最多炸几处（每处联机要发一条，连按的时候得有个上限）
const QI_WK_GND := [0.0, 0.5]        # 贴着地飞的时候把地也犁一下的机会：平时只有每第四道大的那一道犁（浅坑），觉醒另外每两道犁一道
const QI_WK_END_R := [4.0, 7.0]      # 收势交叉那两道：平时开一个大洞（再往里一个），觉醒沿整条线犁一道这么宽的沟
const QI_WK_END_POW := [1.4, 2.2]
const QI_MOVES: Array[String] = ["cg_q1", "cg_q2", "cg_q3", "cg_q4"]
const QI_ANG: Array[float] = [0.3, 2.75, -0.55, 3.6, 1.2, 2.1, -0.2, 3.3]      # 每一道的刀路角度（弧度，0 = 朝右平着，往上为正）
# ---- Z 剑盾 ----
const SH_T := 1.0
const SH_T_AW := 1.8
const SH_N := 6
const SH_N_AW := 9
const SH_R := 1.9
const SH_R_AW := 2.4
const SH_K := 1.55            # 光剑放大多少（1.9 × 1.55 ≈ 2.9 米，比人高）
const SH_GRIND := 0.06        # 贴上来的每 0.2 秒刮一下
const SH_BURST := 0.5         # 收势迸出去的那一下
const SH_BURST_AW := 0.8
const SH_BURST_R := 5.0
const SH_BURST_R_AW := 6.5
# ---- Q 断空·剑落 ----
const DROP_N := 10
const DROP_N_AW := 16
const DROP_R := 3.6
const DROP_H := 7.0           # 悬剑的剑尖离地多高
const DROP_GAP := 0.028       # 一柄一柄落下来的间隔
const DROP_CUT := 0.35        # 交叉的两斩，每斩
const DROP_CUT_AW := 0.4
const DROP_EACH := 0.06       # 每柄落剑
const DROP_BIG := 0.5         # 正中的巨剑
const DROP_BIG_AW := 0.8
# ---- 觉醒 R 一剑开天门 ----
const TM_DMG := 2.8           # 劈到底的那一下
const TM_AFTER := 0.07        # 之后那一大片接连炸六下，每下
const TM_W := 9.0             # 那一线多宽（半宽）；正中另有一大圈（Gate.AOE_R）
const TM_STOP := 0.13         # 砸到底的那一下画面停多久（真实时间）
## 场景破坏（2026-12-14 负责人：「觉醒大招没有场景破坏，要大面积，大破坏」）。每一处的半径都是 Destruct 的上限 8 米（各机一样大，手机档也不少炸）
const TM_CUT_H := [1.5, 8.5, 15.5, 22.5, 29.5]      # 劈开一切：那一线从地面一层一层切到这么高（每层一道 8 米宽的沟）
const TM_RUIN_UP := [10.0, 18.0, 26.0]              # 地爆天星：落点正上方跟着火柱再炸这几层
const TM_RUIN_RINGS := [[11.0, 6, 2], [21.0, 10, 2], [30.0, 13, 1]]      # 四周：[离落点多远, 这一圈炸几处, 炸几层高（每层 8 米）]
const TM_AIR := 14.0          # 离地超过这么高：算在空中放（劈到脚下 6 米的那一层）
# ---- 联机画面号（40 ~ 52 上一份在用；53 起是这一份的）----
const FX_SEA := 53            # 剑海：pos 脚下，dir × 距离 = 往哪射，roll = 柄数 + 1000 × 射出去多远（米）
const FX_QI := 54             # 一道剑气：pos 起点，dir 方向，roll = 刀路角度（百分之一弧度 + 1000）+ 10000 × 觉醒
const FX_QIX := 55            # 收势的交叉两道
const FX_SH := 56             # 剑盾：pos 脚下，roll = 1 觉醒
const FX_DROP := 57           # 剑落：pos 落点（地面），roll = 1 觉醒
const FX_GATE := 58           # 开天门：pos 人在哪，dir 朝向，roll = 人比劈到的地面高多少

var _lv_dbg := -1                        # 自检：--cg3-lv=N 当成 N 级
# 剑海
var _sea: Swarm = null
var _sea_on := false                     # 这一招正放着（人定着）
var _sea_fired := false                  # 开始射了
var _sea_t := 0.0                        # 开射之后过了多久
var _sea_dur := 1.0
var _sea_n := 0
var _sea_next := 0                       # 已经射出去几柄
var _sea_order := PackedInt32Array()     # 射的顺序（外圈 → 内圈 → 贴身那一圈）
var _sea_unit := 0.0                     # 普通一柄几个单位
var _sea_pool: Array[Node3D] = []        # 场上的
var _sea_boss: Array[Node3D] = []        # 其中的首领
var _sea_pool_t := 0.0
var _sea_cnt := {}                       # 目标 id → 中了几柄
var _sea_mark_every := 8
var _sea_fx_at := 0.0
var _sea_sfx_at := 0.0
var _sea_cam := false                    # 远景已经交回去了
var _sea_far := false                    # 这一回目标离得远：镜头望着远处的落点，到收招才交回
var _sea_age := 0.0                      # 起手之后过了多久（自己计时开射：招式被闪现打断了也到点照射）
var _sea_left := false                   # 人已经不在这一招里了（闪现 / 别的招打断了姿势）：剑阵照放，演出镜头已经还回去
# 剑气
var _qi_t := 0.0                         # 状态还剩多久（0 = 不在状态里）
var _qi_aw := false
var _qi_gap := 0.0
var _qi_buf := 0.0
var _qi_held := false
var _qi_hold_t := 0.0
var _qi_k := 0                           # 这一回已经出了几道
var _qi_cnt := {}
var _qi_dur := 1.0                       # 这一回状态一共多久
var _qi_ring: MeshInstance3D = null      # 脚下的量表
var _qi_wisp := 0.0
var _qi_shots: Array = []                # 飞着的每一道（只管场景破坏）：[位置, 去向, 还能飞多远, 速度, 洞多大, 力度, 还能开几个洞, 下一个洞至少再飞多远, 第几米犁地（< 0 = 不犁）, 觉醒]
var _qi_wk := 3.0                        # 还能炸几处（按 QI_WK_RATE 慢慢回）
var _qi_stop_ms := 0                     # 上一回剑气顿帧是什么时候（毫秒）
# 剑盾
var _sh: Swarm = null
var _sh_on := false
var _sh_aw := false
var _sh_tick := 0.0
# 开天门
var _gate: Node3D = null
var _gate_on := false
var _gate_struck := false                # 这一剑劈到底了没有
var _gate_c := Vector3.ZERO              # 起手那一刻：人在哪 / 朝哪 / 劈到的地面多高
var _gate_fwd := Vector3.FORWARD
var _gate_gy := 0.0


func _init() -> void:
	if not stat.has("marks"):
		super._init()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cg3-lv="):
			_lv_dbg = int(a.substr(9))
	stat.merge({"sea": 0, "sea_n": 0, "sea_hits": 0, "sea_dmg": 0.0, "qi": 0, "qi_waves": 0, "qi_hits": 0, "sh": 0, "sh_hits": 0,
			"drop": 0, "drop_hits": 0, "gate": 0, "gate_hits": 0, "qi_wrecks": 0})


func detach() -> void:
	super.detach()
	_sea_on = false
	_qi_t = 0.0
	_qi_shots.clear()
	if is_instance_valid(_qi_ring):
		_qi_ring.queue_free()
	_qi_ring = null
	_sh_on = false
	_gate_on = false
	if is_instance_valid(_sea):
		_sea.scatter()
	if is_instance_valid(_sh):
		_sh.scatter()
	if is_instance_valid(_gate):
		_gate.call("abort")


func suspend() -> void:
	super.suspend()
	if _qi_t > 0.0:
		_qi_close(false)


# ---------- 等级 ----------

## 成长进度 0 ~ 1：2026-12-17 起跟剑自己的武器等级走（weapon_xp/wx_skill.gd：Lv1 = 0，Lv30 = 1；原来跟玩家总等级 1 ~ 90；
## 练功房全开时当满级）。自检 --cg3-lv=N / _lv_dbg 还是老口径：当成玩家 N 级（1 ~ 90）
func lvk() -> float:
	if _lv_dbg > 0:
		return clampf(float(clampi(_lv_dbg, 1, 90) - 1) / 89.0, 0.0, 1.0)
	return grow_k()


func sea_count() -> int:
	var n := lerpf(float(SEA_N0), float(SEA_N1), lvk())
	if Vfx.lite:
		n *= SEA_LITE
	return maxi(int(round(n)), SEA_CROWN + 12)


func qi_dur(aw: bool) -> float:
	return lerpf(QI_T0, QI_T1, lvk()) + (QI_T_AW if aw else 0.0)


# ---------- 出招 ----------

func press(i: int) -> void:
	if i == 0:
		_qi_held = true
		_qi_hold_t = 0.0
		if _qi_t > 0.0:
			if not _qi_fire():
				_qi_buf = QI_BUF      # 上一道还没出手：先记着
			return
	# 下面是 kit_base.press 的原样（上一份的 press 里有落英「身边无人」和飞光连按，这一份都不要）
	if player.dead or player.is_downed() or player.ult.active:
		return
	if lv_locked(i):
		_deny_lv(i)
		return
	if not _pay(i) or not _air():
		return
	var aw := _awake()
	if _cast(i, aw):
		_commit(i, aw)
		_buf_i = -1
	else:
		_buf_i = i
		_buf_t = BUFFER


func release(i: int) -> void:
	if i == 0:
		_qi_held = false
	super.release(i)


func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	if i == 0 and _qi_t > 0.0:
		# 剑气状态里不转冷却：状态结束才开始转
		if aw:
			cds_aw[0] = 0.0
		else:
			cds[0] = 0.0


func _cast(i: int, aw: bool) -> bool:
	var air := player.air
	match i:
		0:
			_qi_gap = 0.0
			_qi_k = 0
			if not air.kit_move(QI_MOVES[0], air.pick_target(), false, true):
				return false
			_qi_k = 1
			_qi_gap = QI_GAP
			_qi_open(aw)
			return true
		1:
			var okp: bool = air.start_parry(SH_T_AW if aw else SH_T, DOMAIN_R if aw else 0.0, 4 if aw else 1)
			if okp:
				_dom_live = aw
				Sfx.play("blade_draw", -6.0, 1.2)
				if aw:
					_domain_fx()
					HeroFx.send(player, FX_DOM, player.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP, 0.0)
				_shield_begin(aw)
			return okp
		2:
			return air.kit_move("cg_tl" if aw else "cg_lk", air.pick_target(), false, true)
		3:
			return air.kit_move("cg_tm" if aw else "cg_sea", air.pick_target(), false, true)
	return false


## 桌面技能框那一格底下的小字：状态里写「还剩几秒 / 一共几秒」
func skill_charges(i: int) -> Vector2i:
	if i == 0 and _qi_t > 0.0:
		return Vector2i(int(ceil(_qi_t)), maxi(int(ceil(_qi_dur)), 2))
	return Vector2i(-1, -1)


## 触屏按钮画段数小块时问「这一格现在是不是觉醒版」（touch_controls.gd；有 skill_charges 的技能脚本都得有它）
func _aw(_i: int) -> bool:
	return _awake()


func touch_text(i: int) -> String:
	if i == 0 and _qi_t > 0.0:
		return str(int(ceil(_qi_t)))
	var key := "touch_awake" if _awake() and player.hero_def.has("touch_awake") else "touch"
	var t: Array = player.hero_def.get(key, [])
	return str(t[i]) if i < t.size() else ""


func on_move_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	match tag:
		"sea":
			if phase == "start":
				_sea_begin()
			elif phase == "hit":
				_sea_fire()
		"tm":
			if phase == "start":
				_gate_begin()
			elif phase == "hit":
				_gate_hit()
		"qi":
			pass
		_:
			super.on_move_fx(tag, phase, id, data)


func on_proj(kind: String, move_id: String, t: Node3D) -> void:
	match kind:
		"qi":
			_qi_wave(t)
		"qx":
			_qi_cross(t)
		"lk", "tl":
			_drop_cast(kind == "tl", t)
		_:
			super.on_proj(kind, move_id, t)


## 剑海放着的时候（开射之后）和开天门劈下去的那一小段：霸体（掉血减半、不硬直不被打飞；能打死的那一下不扛）
func hurt_hook(_src: Variant, info: Dictionary) -> Dictionary:
	var air := player.air
	if air.state != air.A.ATTACK or not bool(air.get("_hit_done")):
		return {}
	var ok: bool = air.move_id == "cg_sea" or (air.move_id == "cg_tm" and float(air.get("_t")) < Gate.T_HIT + 0.5)
	if not ok or player.melee.hp <= float(info.get("dmg", 8.0)) * 0.5 + 0.5:
		return {}
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	air._armor_hit(info, dir, bool(info.get("heavy", false)))
	return {"res": 0}


func cam_req() -> Dictionary:
	if _sea_on and _sea_fired:
		return {"dist": 1.55, "height": 1.0, "fov": 5.0, "rate": 5.0}      # 剑一柄柄射出去的那一段：跟随机位退远一点，定着看
	return super.cam_req()


func _tick(dt: float) -> void:
	super._tick(dt)
	var air := player.air
	var st: int = air.state
	_qi_gap = maxf(_qi_gap - dt, 0.0)
	_qi_wreck_tick(dt)
	if _qi_t > 0.0:
		_qi_t -= dt
		_qi_aw = _awake()      # 状态里觉醒 / 觉醒到点：这一回状态带过去接着用，不重开
		_qi_aura(dt)
		if _qi_buf > 0.0:
			_qi_buf -= dt
			_qi_fire()
		elif _qi_held:
			_qi_hold_t += dt
			if _qi_hold_t >= QI_AUTO and _qi_fire():
				_qi_hold_t = 0.0
		if _qi_t <= 0.0 or player.dead or player.is_downed() or player.st != Player.St.AIR:
			_qi_close(_qi_t <= 0.0 and not player.dead)
	if _sea_on:
		_sea_tick(dt, st == air.A.ATTACK and air.move_id == "cg_sea")
	if _sh_on:
		_shield_tick(dt)
	if _gate_on:
		if st == air.A.ATTACK and air.move_id == "cg_tm":
			# 巨剑和镜头跟着招式时钟走（招式一走它们自己接着走：镜头不会卡在半路不还回来）
			var mt := float(air.get("_t"))
			if is_instance_valid(_gate):
				_gate.call("set_t", mt)
			if is_instance_valid(_cine) and _cine.has_method("set_t"):
				_cine.call("set_t", mt)
		else:
			_gate_on = false
			if not _gate_struck:
				# 还没劈下来就被打断了：巨剑当场消融，镜头马上还回去
				if is_instance_valid(_gate):
					_gate.call("abort")
				if is_instance_valid(_cine) and _cine.has_method("hold_end"):
					_cine.call("hold_end")


## 这一下算小段：连击数照涨，觉醒槽只涨 meter
func _combo_small(dmg: float, meter: float) -> void:
	var air := player.air
	var before: float = air.awaken
	air._add_combo(dmg)
	if air.awake_t <= 0.0:
		air.awaken = minf(before + meter, 100.0)


## 圈里的敌方各挨一下（同 hit_area），另外给打中的留 marks 道剑痕、按小段记连击。返回打中几个
func _area(center: Vector3, radius: float, info: Dictionary, marks := 0, meter := 0.4) -> int:
	if not is_instance_valid(player) or player.dead:
		return 0
	var n := 0
	for e in Proj.targets(get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - center
		if d.length() > radius + Proj.body_r(e):
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
		var res := _hit_one(e, one)
		if res == 0 or res == 2:
			n += 1
			_combo_small(float(one["dmg"]), meter)
			if marks > 0:
				add_mark(e, marks)
	return n


static func is_boss(n: Node3D) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	var b: Variant = n.get("boss")
	if (b is bool and bool(b)) or n.has_meta("boss"):      # meta：走查脚本把木桩标成首领
		return true
	return Proj.body_r(n) > 2.5


func _cine3(mode: String, title: String, reach: float, look: Vector3) -> void:
	if not AwakenCine.enabled or DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(_cine):
		_cine.queue_free()
	var n: Node = Cine3.new()
	n.set("player", player)
	n.set("air", player.air)
	n.set("mode", mode)
	n.set("title", title)
	n.set("col", CgFx.main_col(_col(), mode == "gate"))
	n.set("reach", reach)
	n.set("look_at", look)
	_cine = n
	add_child(n)


# ---------- R 无量剑海 ----------

## 把 n 柄摆成剑阵：贴身一圈大的 + 往外一圈圈升起来、越往外越往外倒的同心圆。返回 [最外圈半径, 射的顺序]
static func sea_build(sw: Swarm, n: int) -> Array:
	var crown := mini(SEA_CROWN, n)
	for j in crown:
		var a := TAU * float(j) / float(crown)
		var o := Vector3(cos(a), 0.0, sin(a))
		sw.slot(j, o * 1.55 + Vector3(0.0, 0.2, 0.0), Vector3.UP + o * 0.1, 0.08 + 0.036 * float(j), 1.5, 1.15, j % 5 == 0)
	var left := n - crown
	var caps: Array[int] = []
	var tot := 0
	while tot < left and caps.size() < 14:
		var cnt := int(floor(TAU * (SEA_RING0 + SEA_RING_GAP * float(caps.size())) / SEA_SPACING))
		caps.append(cnt)
		tot += cnt
	var idx := crown
	var rings := caps.size()
	var starts: Array[int] = []
	var outer := 1.6
	for rk in rings:
		var cnt2 := (n - idx) if rk == rings - 1 else int(round(float(caps[rk]) * float(left) / float(maxi(tot, 1))))
		cnt2 = clampi(cnt2, 0, n - idx)
		starts.append(idx)
		if cnt2 <= 0:
			continue
		var r := SEA_RING0 + SEA_RING_GAP * float(rk)
		outer = r
		var tilt := deg_to_rad(14.0 + 9.0 * float(rk))
		var h := 0.4 + 0.62 * float(rk)
		var spin := (0.42 - 0.045 * float(rk)) * (1.0 if rk % 2 == 0 else -1.0)
		for j in cnt2:
			var a2 := TAU * (float(j) + 0.5 * float(rk % 2)) / float(cnt2)
			var o2 := Vector3(cos(a2), 0.0, sin(a2))
			var dir := Vector3.UP * cos(tilt) + o2 * sin(tilt)
			sw.slot(idx, o2 * r + Vector3(0.0, h + 0.16 * sin(float(j) * 2.4), 0.0), dir, SEA_SHOW0 + 0.12 * float(rk) + 0.3 * float(j) / float(cnt2),
					spin, 1.0 + 0.05 * float(rk), (j + rk * 3) % 7 == 0)
			idx += 1
	# 射的顺序：最外圈先走，一圈圈往里收，贴身那一圈压轴
	# （2026-12-14 夜，负责人：「飞出去的效果太规律了，没有那种乱舞的效果」）大体还是外圈先走，但前后打乱：同一刻各圈、各个方向都有剑在走
	var keyed: Array = []
	for rk2 in range(rings - 1, -1, -1):
		var e := n if rk2 == rings - 1 else starts[rk2 + 1]
		for j2 in range(starts[rk2], e):
			keyed.append([float(keyed.size()) + randf() * float(left) * 0.45, j2])
	keyed.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var order := PackedInt32Array()
	for kv: Array in keyed:
		order.append(int(kv[1]))
	for j3 in crown:
		order.append(j3)
	return [outer, order]


func _sea_begin() -> void:
	var air := player.air
	var c := player.center()
	var col := _col()
	var mc := CgFx.main_col(col, false)
	var k := lvk()
	_sea_n = sea_count()
	_sea_dur = lerpf(SEA_DUR0, SEA_DUR1, k)
	var total := lerpf(SEA_DMG0, SEA_DMG1, k)
	_sea_unit = total / (float(_sea_n - SEA_CROWN) + SEA_CROWN_W * float(SEA_CROWN))
	_sea_mark_every = maxi(_sea_n / 6, 4)
	_sea_on = true
	_sea_fired = false
	_sea_cam = false
	_sea_age = 0.0
	_sea_left = false
	_sea_t = 0.0
	_sea_next = 0
	_sea_cnt.clear()
	_sea_pool_t = 0.0
	# 这一回定多久：凝阵 + 全部射完 + 收势（招式表是共用的，改自己这一份拷贝）
	var a: Dictionary = (air._atk as Dictionary).duplicate()
	a["end"] = SEA_FIRE + _sea_dur + SEA_TAIL
	air._atk = a
	if is_instance_valid(_sea):
		_sea.scatter()
	_sea = null
	var reach := 9.0
	if HeroFx.ok():
		_sea = Swarm.new()
		Vfx.root.add_child(_sea)
		_sea.setup(_sea_n, {"trail": true, "far": SEA_FAR_REF, "far_max": SEA_FAR_MAX, "far_pow": SEA_FAR_POW})
		_sea.anchor = player.global_position
		var built := sea_build(_sea, _sea_n)
		reach = float(built[0])
		_sea_order = built[1]
		_sea.on_land = _sea_land
	else:
		_sea_order = PackedInt32Array()
	stat["sea"] = int(stat["sea"]) + 1
	stat["sea_n"] = _sea_n
	DmgPop.mark_skill(SEA_FIRE + _sea_dur + 1.2)
	_sea_refresh()
	var look := Vector3.INF
	var first := _sea_pick()
	if first != null:
		look = Proj.aim_of(first)
	_sea_far = first != null and Vector2(look.x - c.x, look.z - c.z).length() > Cine3.SEA_FAR_AT
	_cine3("sea", "无量剑海", reach + 1.5, look)
	Vfx.space_ring(c, 3.0, mc, 0.5, 0.06)
	Vfx.sky_ring(c, mc, reach * 0.8, 0.9)
	Sfx.play("sword_sea_call", 0.0)
	var fwd: Vector3 = air._fwd()
	var far := 16.0
	if first != null:
		var to := Proj.aim_of(first) - c
		far = clampf(to.length(), 4.0, SEA_RANGE_BOSS)
		if to.length_squared() > 0.01:
			fwd = to.normalized()
	HeroFx.send(player, FX_SEA, player.global_position, fwd, float(_sea_n) + 1000.0 * floorf(far))


func _sea_fire() -> void:
	if not _sea_on or _sea_fired:
		return
	_sea_fired = true
	_sea_t = 0.0
	var c := player.center()
	var mc := CgFx.main_col(_col(), false)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(mc, 0.4), 1.6)
	Vfx.space_ring(c, 5.0, mc, 0.45, 0.07)
	player.cam.add_trauma(0.3)
	Sfx.play("skill_sword", -3.0, 0.85)


func _sea_refresh() -> void:
	_sea_pool.clear()
	_sea_boss.clear()
	var c := player.center()
	var lock: Variant = player.cam.lock
	var cur: Variant = player.air.target
	var far_pool: Array[Node3D] = []
	var near_n := 0
	var aim: Vector3 = player.cam.flat_forward()
	for e in Proj.targets(get_tree()):
		var to := Proj.aim_of(e) - c
		var d := to.length() - Proj.body_r(e)
		if d > SEA_RANGE_BOSS:
			continue
		var boss := is_boss(e)
		if d > SEA_RANGE_FAR and not boss and not is_same(e, lock) and not is_same(e, cur):
			continue
		if d <= SEA_RANGE:
			near_n += 1
		elif not boss and not is_same(e, lock) and not is_same(e, cur) and Vector3(to.x, 0.0, to.z).normalized().dot(aim) < SEA_AIM_COS:
			far_pool.append(e)      # 远处的杂兵：近处有人打就不分给它们
			continue
		_sea_pool.append(e)
		if boss:
			_sea_boss.append(e)
	if near_n == 0:
		_sea_pool.append_array(far_pool)      # 近处一个都没有：远处的都算


## 这一柄射谁：有首领就在首领里挑，否则场上随机一个；没人返回 null
func _sea_pick() -> Node3D:
	var from: Array[Node3D] = _sea_boss if not _sea_boss.is_empty() else _sea_pool
	var n := from.size()
	if n <= 0:
		return null
	var s := randi() % n
	for j in n:
		var e := from[(s + j) % n]
		if Proj.alive(e):
			return e
	return null


## mv：人还在这一招里（招式没被打断）。
## 2026-12-15 负责人：「放技能后冲刺，就会导致技能失效」—— 原来招式一断（闪现是最高优先级，任何招都能打断）就把剑阵整个散掉，
## 正在飞的剑也当场消融、一点不算，冷却照转。现在剑阵一凝出来就自己跑完：闪现 / 接别的招只打断姿势和演出镜头，
## 剑阵跟着人走、到点照射、每一柄照常结算；只有死了 / 倒地才作废
func _sea_tick(dt: float, mv: bool) -> void:
	if player.dead or player.is_downed():
		_sea_on = false
		if is_instance_valid(_sea) and _sea_next < _sea_order.size():
			_sea.scatter()
		if is_instance_valid(_cine) and _cine.has_method("hold_end"):
			_cine.call("hold_end")
		return
	_sea_age += dt
	if is_instance_valid(_sea):
		_sea.anchor = player.global_position
	if not mv and not _sea_left:
		_sea_left = true
		_sea_cam = true
		if is_instance_valid(_cine) and _cine.has_method("hold_end"):
			_cine.call("hold_end")       # 人闪走了：演出机位（起手那一刻定死的）马上还回跟随镜头
	if not _sea_fired:
		if _sea_age < SEA_FIRE:
			return
		_sea_fire()
	if _sea_next >= _sea_order.size():
		if not mv:
			# 全射完、人也收招了：收势，身上的剑痕一起炸（剑还在飞的照样落地结算：Swarm 自己飞完回调 _sea_land）
			_sea_on = false
			if is_instance_valid(_cine) and _cine.has_method("hold_end"):
				_cine.call("hold_end")
			if _any_marks():
				_gj_on = true
				_gj_t = 0.12
		return
	_sea_t += dt
	_sea_pool_t -= dt
	if _sea_pool_t <= 0.0:
		_sea_pool_t = 0.12
		_sea_refresh()
	if not _sea_cam and not _sea_far and _sea_t >= _sea_dur * SEA_CAM_HOLD:
		_sea_cam = true
		if is_instance_valid(_cine) and _cine.has_method("hold_end"):
			_cine.call("hold_end")
	# 一阵一阵地射（一阵密、歇半拍、又一阵），不是匀速一柄接一柄
	var sf := clampf(_sea_t / maxf(_sea_dur, 0.1), 0.0, 1.0)
	sf = clampf(sf + 0.03 * sin(sf * TAU * 6.0), 0.0, 1.0) if sf < 1.0 else 1.0
	var want := mini(int(floor(float(_sea_order.size()) * sf)) + 1, _sea_order.size())
	while _sea_next < want:
		_sea_launch(_sea_order[_sea_next])
		_sea_next += 1


func _sea_launch(i: int) -> void:
	if not is_instance_valid(_sea):
		return
	var c := player.center()
	if Sfx.since("sword_sea_fire") > 45:
		Sfx.play("sword_sea_fire", -10.0, randf_range(0.92, 1.12))
	var e := _sea_pick()
	if e == null:
		# 场上没人：往身前的地上撒
		var fwd: Vector3 = player.air._fwd()
		var a := randf() * TAU
		var r := sqrt(randf()) * 9.0
		var p := c + Vector3(fwd.x, 0.0, fwd.z).normalized() * 15.0 + Vector3(cos(a), 0.0, sin(a)) * r
		p.y = floor_y(p)
		_sea.launch(i, null, p, {"ground": true, "depth": 0.3, "wild": 1.0, "from": sea_from_above()})
		return
	var ec := Proj.aim_of(e)
	var br := Proj.body_r(e)
	var fy := floor_y(ec)
	var boss := is_boss(e)
	var o := {"home": true, "wild": 1.0}
	var to := ec
	if ec.y - fy > 3.5 or randf() < (0.9 if boss else 0.3):
		# 钉在它身上，跟着它走。（2026-12-14 夜，负责人：「看不到插到 boss 身上的表现」—— 原来落点在它身子里面随便一处，整柄剑都埋进模型里了。）
		# 现在：从哪一侧扎进去，就钉在它朝着那一侧的表面上，只进去两成，大半柄露在外面；来的方向四面八方都有，偏朝着放招的人这一侧（背面的看不见）
		var inc := sea_from(c - ec)
		to = ec + inc * maxf(br * randf_range(0.5, 0.78), 0.3)
		o["from"] = inc
		o["attach"] = true
		o["depth"] = 0.2
	else:
		# 穿过它钉在脚边的地上
		var a2 := randf() * TAU
		var r2 := (br * 0.5 + 0.2) + sqrt(randf()) * (br * 0.6 + 1.3)
		to = Vector3(ec.x + cos(a2) * r2, fy, ec.z + sin(a2) * r2)
		o["ground"] = true
		o["depth"] = 0.3
		o["from"] = sea_from_above()
	# 远处的：路上后半程飞快一点（不然最后几柄要飞将近两秒，人都收招了还没到）
	var dist := to.distance_to(c)
	if dist > 60.0:
		o["dur"] = randf_range(0.5, 0.85) + 60.0 / 160.0 + (dist - 60.0) / 400.0
	_sea.launch(i, e, to, o)


## 这个点离现在的镜头远不远：远了它那里的光放大几倍（1 = 不放大；和剑的着色器 far_ref / far_max 同一条曲线）
static func sea_far_k(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return 1.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam == null:
		return 1.0
	return clampf(pow(cam.global_position.distance_to(p) / SEA_FAR_REF, SEA_FAR_POW), 1.0, SEA_FAR_MAX)


## 剑从目标的哪一侧扎进去（指向来路的单位向量）：绕着它一圈都有，偏朝着 toward（放招的人）这一侧，也偏上
static func sea_from(toward: Vector3) -> Vector3:
	var f := Vector3(toward.x, 0.0, toward.z)
	f = f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD
	var ang := randf_range(-1.0, 1.0) * randf_range(0.35, 1.0) * PI * 0.8
	var el := randf_range(-0.12, 1.15)
	return (f.rotated(Vector3.UP, ang) * cos(el) + Vector3.UP * sin(el)).normalized()


## 钉在地上的：从斜上方随便一侧落下来
static func sea_from_above() -> Vector3:
	var a := randf() * TAU
	var k := randf_range(0.15, 0.8)
	return Vector3(cos(a) * k, 1.0, sin(a) * k).normalized()


## 一柄射到了：这一柄单独结算
func _sea_land(i: int, tgt: Variant, tip: Vector3, dir: Vector3) -> void:
	if not is_instance_valid(player) or player.dead:
		return
	var air := player.air
	var crown := i < SEA_CROWN
	var col := _col()
	var now := Time.get_ticks_msec() * 0.001
	var near := tip.distance_to(player.center()) < 60.0
	var on_ground := absf(tip.y - floor_y(tip)) < 0.5
	if crown or now - _sea_fx_at >= (0.06 if Vfx.lite else 0.024):
		_sea_fx_at = now
		# 落点离镜头远：光也按距离放大（和剑一样的倍数），再补一颗亮星 —— 远处一圈小环看不见
		var fk := sea_far_k(tip)
		M1Fx.land_fx(tip, col, false, (1.5 if crown else 0.75) * fk, on_ground, fk <= 1.01)
		if fk > 1.25:
			Vfx.glint(tip + Vector3(0.0, 0.3 * fk, 0.0), Color.WHITE.lerp(col, 0.25), (1.5 if crown else 0.9) * fk)
	if crown or now - _sea_sfx_at >= 0.055:
		_sea_sfx_at = now
		Sfx.play("sword_sea_stick", -5.0 if crown else -11.0, randf_range(0.92, 1.12))
	if tgt == null or not Proj.alive(tgt):
		return
	var e := tgt as Node3D
	var ec := Proj.aim_of(e)
	var br := Proj.body_r(e)
	if tip.distance_to(ec) > br + 3.4:
		return        # 它躲开了
	var dmg := sk_units(_sea_unit * (SEA_CROWN_W if crown else 1.0))
	var d: Vector3 = air._flat(dir)
	d = d.normalized() if d.length_squared() > 0.01 else air._fwd()
	var info := {"dmg": dmg, "dir": d, "kb": 5.0 if crown else 0.4, "stun": 0.6 if crown else 0.4, "launch": "", "heavy": crown,
			"ranged": true, "contact": ec + (tip - ec).limit_length(br + 0.7), "pstun": 0.3,
			"arena_free": true}   # 2026-12-15：搜打撤巢穴首领「站在战斗区外打的不算」，飞出圈放剑海整招全被吞（raid_mob._take）；这一招不受这条限制
	var res := _hit_one(e, info)
	if res != 0 and res != 2:
		return
	stat["sea_hits"] = int(stat["sea_hits"]) + 1
	stat["sea_dmg"] = float(stat["sea_dmg"]) + dmg
	_combo_small(dmg, SEA_METER / float(maxi(_sea_n, 1)) * (SEA_CROWN_W if crown else 1.0))
	var id := e.get_instance_id()
	var k := int(_sea_cnt.get(id, 0)) + 1
	_sea_cnt[id] = k
	if k % _sea_mark_every == 0 or (crown and k % 3 == 0):
		add_mark(e, 1)
	if crown:
		M1Fx.stab_fx(info["contact"] as Vector3, d, col, false, 1.3 * sea_far_k(tip))
	if near:
		player.cam.add_trauma(0.09 if crown else 0.012)


# ---------- E 无限剑气 ----------

func _qi_fire() -> bool:
	if _qi_t <= 0.0 or _qi_gap > 0.0 or player.dead or player.is_downed() or player.ult.active:
		return false
	var air := player.air
	if not air.kit_move(QI_MOVES[_qi_k % QI_MOVES.size()], air.pick_target(), false, true):
		return false
	_qi_k += 1
	_qi_gap = QI_GAP
	_qi_buf = 0.0
	return true


## 进状态：脚下亮起量表（一圈，剩多少亮多少），身上起剑气
func _qi_open(aw: bool) -> void:
	_qi_dur = qi_dur(aw)
	_qi_t = _qi_dur
	_qi_aw = aw
	_qi_buf = 0.0
	_qi_wisp = 0.0
	_qi_cnt.clear()
	stat["qi"] = int(stat["qi"]) + 1
	player.set_blade_glow(1.0)
	var c := player.center()
	var col := _col()
	var mc := Look.col(Look.own_index())
	var p := Look.pal4(Look.own_index())
	if is_instance_valid(_qi_ring):
		_qi_ring.queue_free()
	_qi_ring = null
	if HeroFx.ok():
		_qi_ring = QiFx.gauge(QI_RING_R, p)
		Vfx.root.add_child(_qi_ring)
		_qi_ring_place()
		# 开状态的那一下：一圈空间波动往外荡、脚下一圈环、几道剑气从脚边窜上去
		Vfx.space_ring(c, 3.0, mc, 0.45, 0.07)
		Vfx.sky_ring(player.global_position + Vector3(0.0, 0.1, 0.0), mc, 2.6, 0.5)
		M1Fx.star(c + Vector3(0.0, 0.5, 0.0), p[1], 1.8, 2.6)
		for i in 8:
			var a := TAU * float(i) / 8.0 + randf_range(-0.2, 0.2)
			var foot := player.global_position + Vector3(cos(a) * 1.3, 0.05, sin(a) * 1.3)
			Vfx._stroke(foot, foot + Vector3(0.0, randf_range(2.4, 3.8), 0.0), p[1] if i % 2 == 0 else p[2], 0.09, 0.03 + 0.012 * float(i), 0.24)
	player.cam.fov_punch(3.0)
	Sfx.play("skill_sword", -4.0, 1.25)
	Sfx.play("blade_draw", -5.0, 0.9)


func _qi_ring_place() -> void:
	if not is_instance_valid(_qi_ring):
		return
	_qi_ring.global_transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 0.07, 0.0))
	(_qi_ring.material_override as ShaderMaterial).set_shader_parameter("frac", clampf(_qi_t / maxf(_qi_dur, 0.01), 0.0, 1.0))


## 状态里：量表跟着走，身边隔一会儿窜一缕剑气；最后一秒量表一闪一闪
func _qi_aura(dt: float) -> void:
	_qi_ring_place()
	if is_instance_valid(_qi_ring):
		var blink := 1.0 if _qi_t > 1.0 else 0.55 + 0.45 * absf(sin(_qi_t * 18.0))
		(_qi_ring.material_override as ShaderMaterial).set_shader_parameter("fade", blink)
	_qi_wisp -= dt
	if _qi_wisp > 0.0 or not HeroFx.ok():
		return
	_qi_wisp = 0.16 if Vfx.lite else 0.085
	var p := Look.pal4(Look.own_index())
	var a := randf() * TAU
	var r := randf_range(0.7, 1.5)
	var foot := player.global_position + Vector3(cos(a) * r, randf_range(0.0, 0.6), sin(a) * r)
	Vfx._stroke(foot, foot + Vector3(0.0, randf_range(1.2, 2.4), 0.0), p[1] if randf() < 0.5 else p[2], 0.06, 0.02, 0.2)


## 状态结束：平时版和觉醒版的冷却一起开始转（不然觉醒一开一关能把两段状态接起来，等于一直放）；
## flourish = 到点自然结束的（不是被打断）：收势的交叉两道
func _qi_close(flourish: bool) -> void:
	_qi_t = 0.0
	_qi_buf = 0.0
	cds[0] = _cd_full(0, false)
	cds_aw[0] = _cd_full(0, true)
	if not _awake():
		player.set_blade_glow(0.0)
	if is_instance_valid(_qi_ring):
		var ring := _qi_ring
		var tw := ring.create_tween()
		tw.tween_property(ring.material_override, "shader_parameter/fade", 0.0, 0.25)
		tw.tween_callback(ring.queue_free)
	_qi_ring = null
	if flourish and player.st == Player.St.AIR:
		var air := player.air
		air.kit_move("cg_qx", air.pick_target(), false, true)


static func qi_swing(d: Vector3, ang: float) -> Vector3:
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(d).normalized()
	return (side * cos(ang) + up * sin(ang)).normalized()


static func qi_radius(aw: bool, big: bool) -> float:
	return (QI_R_AW if aw else QI_R) * (QI_BIG_K if big else 1.0)


## 一道剑气 —— 第三版（2026-12-14 晚，负责人：「剑气的效果还是不好看，你看一下蓄力剑光怎么做的，我要这种效果」）。
## 整套换成光刀那一套（cg_wave.gd；当时参照的蓄力剑光 2026-12-23 随长按蓄力去掉了）：出手一弯大弧 + 立在世界里的一圈破空波动 + 一把针；
## 飞出去的是那道新月光刃（身后拖一线光，沿途一圈圈破空）；觉醒 = 血刃（外面裹暗红的影，大的那一道带黑红的气浪）。
## who / cb：放的人和打中回调（别人机器上不给：只画）；cross = 收势交叉的那两道
static func qi_fx(from: Vector3, d: Vector3, ang: float, aw: bool, big: bool, _col: Color, who: Node3D = null, cb := Callable(), cross := false, quiet := false, skin := 0, mine := false) -> void:
	if not HeroFx.ok():
		return
	var sw := qi_swing(d, ang)
	var r := qi_radius(aw, big) * (1.25 if cross else 1.0)
	var heavy := big or cross
	# 觉醒只比平时大一圈、亮一截，颜色跟着剑光外观走
	var tint := Look.col(skin)
	# 出手那一下
	if heavy and not quiet:
		CgFx.air_split(from, d, r * 0.7, tint, false, false)
	if not quiet and (heavy or not Vfx.lite):
		CgFx.needles(from, d, 3, tint, false, r * 1.1, 0.3, 0.07, 10 if heavy else 6)
	# 飞出去的那一道
	var w: Node3D = Wave.new()
	w.set("dir", d)
	w.set("swing", sw)
	w.set("aw", false)
	w.set("big", heavy)
	w.set("col", tint)
	w.set("skin", skin)
	w.set("mine", mine)
	w.set("pierce", true)
	w.set("quiet", quiet)
	w.set("radius", r)
	w.set("hit_r", r * 0.9)
	w.set("speed", QI_SPEED * (0.9 if cross else 1.0))
	w.set("reach", (QI_REACH_AW if aw else QI_REACH) + (4.0 if cross else 0.0))
	w.set("split", 1)      # 不要墨黑暗红的气浪圈，会盖住剑光的颜色
	w.set("ring_gap", QI_RING_GAP * (0.5 if heavy else 1.0))
	w.set("ring_r", r * (0.9 if aw else 0.8))
	w.set("skim", true)
	w.set("grow_far", 1.3 if aw else 1.12)
	w.set("skip", who)
	w.set("on_hit", cb)
	w.position = from
	Vfx.root.add_child(w)


func _qi_wave(t: Node3D) -> void:
	var aw := _qi_aw if _qi_t > 0.0 else _awake()
	var c := player.center()
	var d := aim_dir(t)
	var ang: float = QI_ANG[_qi_k % QI_ANG.size()] + randf_range(-0.22, 0.22)
	var big := _qi_k > 0 and _qi_k % QI_BIG_EVERY == 0      # 每第四道大一号：连按有个轻重
	var from := c + d * 1.6
	var col := _col()
	var sw := qi_swing(d, ang)
	stat["qi_waves"] = int(stat["qi_waves"]) + 1
	var skin := Look.own_index()
	qi_fx(from, d, ang, aw, big, col, player, _qi_on_hit.bind(d, sw, aw, big), false, false, skin, true)
	_qi_wreck_add(from, d, aw, big)
	var sword := player.melee.sword
	if sword != null and is_instance_valid(sword) and sword.has_method("strike"):
		sword.call("strike", c + d * 1.6, d, sw, 150.0, 0.0)
	HeroFx.send(player, FX_QI, from, d, roundf(ang * 100.0) + 1000.0 + (10000.0 if aw else 0.0) + (100000.0 if big else 0.0) + Look.pack(skin, false))
	Vfx.glint(_blade_tip(), Color.WHITE, 1.1 if big else 0.7)
	player.cam.fov_punch(3.6 if big else 1.8)
	if big:
		player.cam.add_trauma(0.14)
	Sfx.play("sword_qi", -4.0, randf_range(0.95, 1.1))
	if big:
		Sfx.play("swing_heavy", -2.0, randf_range(1.0, 1.2))


# ---- E 的场景破坏 ----

## 能拆的房子的通用接口（scripts/breakable/bk.gd；用 load：那边没有 / 坏了就当没有能拆的）
static func _bk() -> GDScript:
	if ResourceLoader.exists("res://scripts/breakable/bk.gd"):
		return load("res://scripts/breakable/bk.gd") as GDScript
	return null


## 记下刚放出去的这一道：之后每帧跟着它往前探（_qi_wreck_tick）
func _qi_wreck_add(from: Vector3, d: Vector3, aw: bool, big: bool) -> void:
	var k := 1 if aw else 0
	var bk := QI_WK_BIG if big else 1.0
	var gnd := -1.0
	if big or randf() < float(QI_WK_GND[k]):
		gnd = randf_range(7.0, 20.0)
	_qi_shots.append([from - d * 1.6, d, (QI_REACH_AW if aw else QI_REACH) + 1.6, QI_SPEED, float(QI_WK_R[k]) * bk, float(QI_WK_POW[k]) * (1.25 if big else 1.0),
			int(QI_WK_N_BIG[k] if big else QI_WK_N[k]), 0.0, gnd, aw])


## 每帧：飞着的每一道往前走一步，这一步里碰到能拆的东西就开洞；贴着地飞到该犁地的那一米时犁一下
func _qi_wreck_tick(dt: float) -> void:
	_qi_wk = minf(_qi_wk + dt * float(QI_WK_RATE[1 if _awake() else 0]), 4.0)
	if _qi_shots.is_empty():
		return
	var bk := _bk()
	var any := bk != null and bk.has_method("probe") and bool(bk.call("any"))
	for i in range(_qi_shots.size() - 1, -1, -1):
		var s: Array = _qi_shots[i]
		var a: Vector3 = s[0]
		var d: Vector3 = s[1]
		var step := minf(float(s[3]) * dt, float(s[2]))
		var b := a + d * step
		var flown := (QI_REACH_AW if bool(s[9]) else QI_REACH) + 1.6 - float(s[2])
		s[0] = b
		s[2] = float(s[2]) - step
		s[7] = float(s[7]) - step
		if any and int(s[6]) > 0 and float(s[7]) <= 0.0 and _qi_wk >= 1.0:
			var hit: Dictionary = bk.call("probe", a, b, 0.6, 0.6)
			if not hit.is_empty():
				var r := float(s[4])
				blast((hit["pos"] as Vector3) + d * r * 0.45, r, float(s[5]), d)
				_qi_wk -= 1.0
				s[6] = int(s[6]) - 1
				s[7] = r * 1.3
				stat["qi_wrecks"] = int(stat["qi_wrecks"]) + 1
		# 犁地：飞到那一米、离地不超过洞那么高
		if float(s[8]) >= 0.0 and flown >= float(s[8]) and _qi_wk >= 1.0:
			s[8] = -1.0
			var fy := floor_y(b)
			if b.y - fy <= float(s[4]) + 0.8 and b.y - fy > -1.0:
				var ds := _destruct()
				if ds != null and ds.has_method("blast"):
					ds.call("blast", Vector3(b.x, fy + 0.3, b.z), float(s[4]) * 0.8, float(s[5]), d, {} if bool(s[9]) else {"depth_k": 0.3})
					_qi_wk -= 1.0
					stat["qi_wrecks"] = int(stat["qi_wrecks"]) + 1
		if float(s[2]) <= 0.0 or (int(s[6]) <= 0 and float(s[8]) < 0.0):
			_qi_shots.remove_at(i)


## 收势交叉的那两道：平时在这条线上最先碰到的东西上开一个大洞、再往里一个；觉醒沿整条线犁一道沟（一条线上的都劈开）
func _qi_wreck_cross(c: Vector3, d: Vector3, aw: bool, reach: float) -> void:
	var k := 1 if aw else 0
	var r := float(QI_WK_END_R[k])
	var pw := float(QI_WK_END_POW[k])
	if aw:
		trench(c + d * 2.0, c + d * reach, r, pw)
		stat["qi_wrecks"] = int(stat["qi_wrecks"]) + 1
		return
	var bk := _bk()
	if bk == null or not bk.has_method("probe") or not bool(bk.call("any")):
		# 没有能拆的房子：线的尽头贴着地的话，地上留一个浅坑
		var e := c + d * reach
		var fy := floor_y(e)
		var ds := _destruct()
		if e.y - fy <= r and ds != null and ds.has_method("blast"):
			ds.call("blast", Vector3(e.x, fy + 0.3, e.z), r * 0.7, pw, d, {"depth_k": 0.3})
			stat["qi_wrecks"] = int(stat["qi_wrecks"]) + 1
		return
	var a := c + d * 1.0
	for n in 2:
		var hit: Dictionary = bk.call("probe", a, c + d * reach, 0.6, 0.6)
		if hit.is_empty():
			break
		var at := (hit["pos"] as Vector3) + d * r * 0.45
		blast(at, r, pw, d)
		stat["qi_wrecks"] = int(stat["qi_wrecks"]) + 1
		a = at + d * r * 0.9
		if (a - c).dot(d) >= reach:
			break


## 飞着的那一道碰到人了（cg_wave.gd 回调：碰到谁、在哪）
func _qi_on_hit(e: Node3D, _cp: Vector3, d: Vector3, sw: Vector3, aw: bool, big: bool) -> void:
	if not is_instance_valid(e) or not Proj.alive(e):
		return
	_qi_hit(e, Proj.aim_of(e), d, sw, aw, big)


## 一道剑气打中一个人：每一下都有斩线、针、星和一小下顿帧；大的那一道更重、把人往后推一截
func _qi_hit(e: Node3D, ec: Vector3, d: Vector3, sw: Vector3, aw: bool, big: bool) -> void:
	if not is_instance_valid(player) or player.dead:
		return
	var dmg := sk_units(QI_DMG_AW if aw else QI_DMG)
	var br := Proj.body_r(e)
	var contact := ec - d * minf(br, 0.8) + sw * randf_range(-0.5, 0.5)
	var info := {"dmg": dmg, "dir": d, "kb": 5.0 if big else 1.6, "stun": 0.5, "launch": "", "heavy": big, "ranged": true, "contact": contact, "pstun": 0.32}
	var res := _hit_one(e, info)
	if res != 0 and res != 2:
		return
	stat["qi_hits"] = int(stat["qi_hits"]) + 1
	_combo_small(dmg, 0.6)
	var id := e.get_instance_id()
	var k := int(_qi_cnt.get(id, 0)) + 1
	_qi_cnt[id] = k
	if k % 4 == 0:
		add_mark(e, 1)
	# 画面：贯穿的斩线 + 针是 cg_wave.gd 自己出的（CgFx.hit_fx）；大的那一道在人身上再炸开一下（蓄力剑光打中人的那一套）
	if big:
		CgFx.wave_hit(contact, d, sw, Look.col(Look.own_index()), false, false)
	# 顿帧：一道剑气贯穿好几个人时只顿一下（每个人都顿的话，人一多出手就被拖慢了）
	var now := Time.get_ticks_msec()
	if ec.distance_to(player.center()) < 45.0 and now - _qi_stop_ms > 80:
		_qi_stop_ms = now
		player.cam.add_trauma(0.16 if big else 0.07)
		Combat.hitstop(0.045 if big else 0.02)
	Sfx.play("blade_cut", -3.0 if big else -7.0, randf_range(0.95, 1.2) if big else randf_range(1.15, 1.5))
	if big:
		Sfx.play("cut_burst", -6.0, randf_range(1.1, 1.3))


static func qi_cross_fx(from: Vector3, d: Vector3, aw: bool, col: Color, who: Node3D = null, skin := 0, mine := false) -> void:
	if not HeroFx.ok():
		return
	qi_fx(from, d, 0.72, aw, true, col, who, Callable(), true, false, skin, mine)
	qi_fx(from, d, PI - 0.72, aw, true, col, who, Callable(), true, true, skin, mine)
	Vfx.space_ring(from + d * 1.5, 3.0, Look.col(skin), 0.4, 0.07)


## 收势：交叉的两道大剑气（一条线上的都挨一下）
func _qi_cross(t: Node3D) -> void:
	var aw := _awake()
	var c := player.center()
	var d := aim_dir(t)
	var col := _col()
	var from := c + d * 1.6
	var skin := Look.own_index()
	qi_cross_fx(from, d, aw, col, player, skin, true)
	HeroFx.send(player, FX_QIX, from, d, (1.0 if aw else 0.0) + Look.pack(skin, false))
	var reach := (QI_REACH_AW if aw else QI_REACH) + 4.0
	_qi_wreck_cross(c, d, aw, reach)
	var dmg := sk_units(QI_END_AW if aw else QI_END)
	var hits := 0
	for e in Proj.targets(get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var br := Proj.body_r(e)
		var along := (ec - c).dot(d)
		if along < -1.0 or along > reach + br or ((ec - c) - d * along).length() > 4.2 + br:
			continue
		var info := {"dmg": dmg, "dir": d, "kb": 30.0 if aw else 20.0, "stun": 0.85, "launch": "fwd" if aw else "", "heavy": true, "ranged": true,
				"contact": ec - d * minf(br, 0.8), "pstun": 0.6}
		var res := _hit_one(e, info)
		if res != 0 and res != 2:
			continue
		hits += 1
		stat["qi_hits"] = int(stat["qi_hits"]) + 1
		player.air._add_combo(dmg)
		add_mark(e, 1)
		CgFx.wave_hit(ec, d, qi_swing(d, 0.72), Look.col(skin), false, true)
		if aw and e.has_method("is_launched") and bool(e.call("is_launched")):
			player.air._on_launch(e, "fwd", ec, d, 0.1)
	player.cam.add_trauma(0.4)
	player.cam.fov_punch(6.0)
	Combat.hitstop(0.09 if hits > 0 else 0.03)
	if hits > 0:
		ScreenFx.kick(self, c + d * 6.0, 0.5)
	Sfx.play("sword_qi_end", 2.0)


# ---------- Z 剑盾 ----------

static func shield_build(sw: Swarm, n: int, r: float) -> void:
	for j in n:
		var a := TAU * float(j) / float(n)
		var o := Vector3(cos(a), 0.0, sin(a))
		sw.slot(j, o * r + Vector3(0.0, 0.1, 0.0), Vector3.UP + o * 0.07, 0.025 * float(j), 3.4, SH_K, j % 3 == 0)


func _shield_begin(aw: bool) -> void:
	if is_instance_valid(_sh):
		_sh.scatter()
	_sh = null
	_sh_on = true
	_sh_aw = aw
	_sh_tick = 0.0
	stat["sh"] = int(stat["sh"]) + 1
	var n := SH_N_AW if aw else SH_N
	var feet := player.global_position
	var mc := CgFx.main_col(_col(), aw)
	if HeroFx.ok():
		_sh = Swarm.new()
		Vfx.root.add_child(_sh)
		_sh.setup(n, {"aw": aw})
		_sh.anchor = feet
		shield_build(_sh, n, SH_R_AW if aw else SH_R)
		_sh.on_land = _shield_land
	Vfx.space_ring(player.center(), (SH_R_AW if aw else SH_R) + 0.6, mc, 0.4, 0.06)
	Sfx.play("sword_array", -7.0, 1.3)
	HeroFx.send(player, FX_SH, feet, Vector3.UP, 1.0 if aw else 0.0)


var _sh_ctr := false      # 上一帧是不是在反斩


func _shield_tick(dt: float) -> void:
	var air := player.air
	var up: bool = air.parry_t > 0.0 or (air.state == air.A.ATTACK and air.move_id == "cg_ctr")
	if not up or player.dead or player.st != Player.St.AIR:
		_sh_on = false
		_shield_burst(not player.dead)
		return
	if is_instance_valid(_sh):
		_sh.anchor = player.global_position
	Sfx.loop("cg_shield", "sword_shield_loop", -6.0, 1.0, 0.15)
	var ctr: bool = air.state == air.A.ATTACK and air.move_id == "cg_ctr"
	if ctr and not _sh_ctr:
		Sfx.play("sword_counter", 0.0)      # 听风·反斩
	_sh_ctr = ctr
	_sh_tick -= dt
	if _sh_tick <= 0.0:
		_sh_tick = 0.2
		var n := _area(player.center(), (SH_R_AW if _sh_aw else SH_R) + 0.9, {"dmg": sk_units(SH_GRIND), "kb": 0.6, "stun": 0.3, "ranged": true, "pstun": 0.2}, 0, 0.3)
		if n > 0:
			stat["sh_hits"] = int(stat["sh_hits"]) + n
			Sfx.play("blade_cut", -13.0, 1.6)


## 收势：光剑往外迸出去钉在地上，圈里的挨一下
func _shield_burst(hit: bool) -> void:
	var aw := _sh_aw
	var r := SH_BURST_R_AW if aw else SH_BURST_R
	var feet := player.global_position
	var c := player.center()
	var col := _col()
	var mc := CgFx.main_col(col, aw)
	if is_instance_valid(_sh):
		shield_burst_fx(_sh, feet, r, floor_y(feet))
	if not hit:
		return
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(mc, 0.4), 1.5)
	Vfx.space_ring(feet + Vector3(0.0, 0.4, 0.0), r, mc, 0.4, 0.06)
	M1Fx.ring_slash(c, player.air._fwd(), r * 0.62, col, aw, 0.3)
	Sfx.play("swing_heavy", -4.0, 1.1)
	Sfx.play("cut_burst", -7.0, 1.3)
	var n := _area(c, r + 0.5, {"dmg": sk_units(SH_BURST_AW if aw else SH_BURST), "kb": 18.0, "stun": 0.75, "heavy": true, "ranged": true, "pstun": 0.5}, 1, 1.5)
	stat["sh_hits"] = int(stat["sh_hits"]) + n
	if n > 0:
		player.cam.add_trauma(0.3)
		Combat.hitstop(0.05)


static func shield_burst_fx(sw: Swarm, feet: Vector3, r: float, fy: float) -> void:
	if not is_instance_valid(sw):
		return
	var air_cast := feet.y - fy > 8.0
	for j in sw.count():
		if sw.state_of(j) != Swarm.S.HOVER and sw.state_of(j) != Swarm.S.WAIT:
			continue
		var p := sw.slot_pos(j) - feet
		var o := Vector3(p.x, 0.0, p.z)
		o = o.normalized() if o.length_squared() > 1e-4 else Vector3.RIGHT
		var to := feet + o * r * randf_range(0.8, 1.0)
		to.y = feet.y - 1.5 if air_cast else fy
		sw.launch(j, null, to, {"ground": not air_cast, "stick": -1.0 if air_cast else 1.0, "dur": 0.24, "depth": 0.3})


func _shield_land(_i: int, _tgt: Variant, tip: Vector3, _dir: Vector3) -> void:
	M1Fx.land_fx(tip, _col(), _sh_aw, 1.2, absf(tip.y - floor_y(tip)) < 0.5)


# ---------- Q 断空·剑落 ----------

## 剑落的画面（本机和别人眼里是同一份）：落点一圈收拢的预告 → 头顶凝一圈悬剑 + 正中一柄巨剑 → 到点交叉两斩 → 悬剑挨个落 → 巨剑坠下。
## land = 每一柄钉下来时的回调（本机在里面结算；别人给空的）
static func drop_fx(base: Vector3, aw: bool, col: Color, land: Callable) -> void:
	if not HeroFx.ok():
		return
	var n := DROP_N_AW if aw else DROP_N
	if Vfx.lite:
		n = n * 2 / 3
	var r := TL_R if aw else DROP_R
	var mc := CgFx.main_col(col, aw)
	var sw := Swarm.new()
	Vfx.root.add_child(sw)
	sw.setup(n + 1, {"aw": aw})
	sw.anchor = base
	sw.on_land = land
	for j in n:
		var a := TAU * float(j) / float(n) + 0.3
		var o := Vector3(cos(a), 0.0, sin(a))
		sw.slot(j, o * r * 0.8 + Vector3(0.0, DROP_H + 0.5 * sin(float(j) * 1.9) + Swarm.LEN * 1.15, 0.0), Vector3.DOWN + o * 0.05, 0.02 * float(j), 0.6, 1.15, j % 4 == 0)
	var bk := 3.4 if aw else 2.8
	sw.slot(n, Vector3(0.0, DROP_H + 2.5 + Swarm.LEN * bk, 0.0), Vector3.DOWN, 0.1, 0.0, bk, false)
	# 预告：圈多大，落下来的范围就多大
	if not Vfx._reticle(base + Vector3(0.0, 0.25, 0.0), Color.WHITE.lerp(mc, 0.4), r * 2.9, r * 2.1, LK_DELAY, 0.12, true):
		var ring := Vfx._sprite(base + Vector3(0.0, 0.25, 0.0), Color.WHITE.lerp(mc, 0.4), 1, r * 2.9)
		var tr := ring.create_tween()
		tr.tween_property(ring, "scale", Vector3.ONE * r * 2.1, LK_DELAY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tr.tween_property(ring.material_override, "shader_parameter/alpha", 0.0, 0.12)
		tr.tween_callback(ring.queue_free)
	Vfx.space_ring(base + Vector3(0.0, 0.3, 0.0), r * 0.9, mc, LK_DELAY, 0.05)
	Vfx.glint(base + Vector3(0.0, DROP_H + 2.0, 0.0), Color.WHITE.lerp(mc, 0.3), 1.4)
	var tw := sw.create_tween()
	tw.tween_interval(LK_DELAY)
	tw.tween_callback(drop_cross_fx.bind(base + Vector3(0.0, 1.0, 0.0), r, col, aw))
	tw.tween_interval(0.09)
	for j2 in n:
		tw.tween_callback(_drop_launch.bind(sw, j2, base))
		tw.tween_interval(DROP_GAP)
	tw.tween_interval(0.1)
	tw.tween_callback(_drop_launch.bind(sw, n, base))


static func _drop_launch(sw: Swarm, j: int, base: Vector3) -> void:
	if not is_instance_valid(sw):
		return
	var big := j == sw.count() - 1
	var hp := sw.slot_pos(j)
	var to := base if big else Vector3(lerpf(hp.x, base.x, 0.22), base.y, lerpf(hp.z, base.z, 0.22))
	sw.launch(j, null, to, {"ground": true, "dur": 0.2 if big else 0.15, "depth": 0.3})
	if big:
		Sfx.play("swing_heavy", -5.0, 0.8)


## 交叉的两斩：顺着镜头的左右各斜一道
static func drop_cross_fx(p: Vector3, r: float, col: Color, aw: bool) -> void:
	if not HeroFx.ok():
		return
	var right := Vector3.RIGHT
	var fwd := Vector3.FORWARD
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam != null:
		right = cam.global_transform.basis.x
		fwd = -cam.global_transform.basis.z
	var k := clampf(r / 6.2, 0.5, 1.0)
	M1Fx.big_cut(p, right * 0.8 + Vector3.UP * 0.6, fwd, col, aw, k)
	M1Fx.big_cut(p, -right * 0.8 + Vector3.UP * 0.6, fwd, col, aw, k)
	Sfx.play("blade_cut", -3.0, 0.9)
	Sfx.play("cut_burst", -6.0, 1.3)


func _drop_cast(aw: bool, t: Node3D) -> void:
	var c := player.center()
	var pos: Vector3 = Proj.aim_of(t) if t != null and Proj.alive(t) else c + player.air._fwd() * 12.0
	var fy := floor_y(pos)
	var base := Vector3(pos.x, fy if pos.y - fy < 9.0 else pos.y - 1.2, pos.z)
	var col := _col()
	var n := DROP_N_AW if aw else DROP_N
	if Vfx.lite:
		n = n * 2 / 3
	var r := TL_R if aw else DROP_R
	stat["drop"] = int(stat["drop"]) + 1
	stat["rift"] = int(stat["rift"]) + 1
	drop_fx(base, aw, col, _drop_land.bind(n, aw, r))
	HeroFx.send(player, FX_DROP, base, Vector3.UP, 1.0 if aw else 0.0)
	var tip := player.melee.rig.tip_pos()
	Vfx.warp_line(tip, tip + (pos - c).normalized() * 2.2, CgFx.main_col(col, aw))
	var tw := create_tween()
	tw.tween_interval(LK_DELAY)
	tw.tween_callback(_drop_cut.bind(base, r, aw, true))
	tw.tween_interval(0.07)
	tw.tween_callback(_drop_cut.bind(base, r, aw, false))


func _drop_cut(base: Vector3, r: float, aw: bool, first: bool) -> void:
	var n := _area(base + Vector3(0.0, 1.0, 0.0), r, {"dmg": sk_units(DROP_CUT_AW if aw else DROP_CUT), "kb": 1.5, "stun": 0.6, "ranged": true, "pstun": 0.45},
			1 if first else 0, 1.2)
	stat["drop_hits"] = int(stat["drop_hits"]) + n
	stat["rift_hits"] = int(stat["rift_hits"]) + n
	if n > 0 and base.distance_to(player.center()) < 45.0:
		player.cam.add_trauma(0.22)
		Combat.hitstop(0.04)


func _drop_land(i: int, _tgt: Variant, tip: Vector3, _dir: Vector3, n: int, aw: bool, r: float) -> void:
	if not is_instance_valid(player):
		return
	var col := _col()
	var mc := CgFx.main_col(col, aw)
	var near := tip.distance_to(player.center()) < 50.0
	if i < n:
		M1Fx.land_fx(tip, col, aw, 0.9, true)
		if i % 2 == 0:
			Sfx.play("blade_cut", -12.0, randf_range(1.2, 1.6))
		var k := _area(tip + Vector3(0.0, 0.9, 0.0), 2.3, {"dmg": sk_units(DROP_EACH), "kb": 0.5, "stun": 0.4, "ranged": true, "pstun": 0.3}, 0, 0.3)
		stat["drop_hits"] = int(stat["drop_hits"]) + k
		if near:
			player.cam.add_trauma(0.03)
		return
	# 正中的巨剑
	M1Fx.land_fx(tip, col, aw, 2.6, true)
	M1Fx.crack(tip, mc, r * 0.9, 0.8)
	Vfx.shockwave(tip + Vector3(0.0, 0.3, 0.0), Vector3.UP, Color.WHITE.lerp(mc, 0.4), 2.0)
	Vfx.space_ring(tip + Vector3(0.0, 0.5, 0.0), r, mc, 0.45, 0.08)
	Vfx.dust(tip, 16, 6.0, 1.3)
	Sfx.play("slam", -2.0, 0.85)
	Sfx.play("cut_burst", -4.0, 0.9)
	blast(tip, r * 0.6, 1.2)
	var k2 := _area(tip + Vector3(0.0, 1.0, 0.0), r + 0.8, {"dmg": sk_units(DROP_BIG_AW if aw else DROP_BIG), "kb": 24.0, "stun": 0.9, "launch": "up", "heavy": true,
			"ranged": true, "pstun": 0.7}, 2 if aw else 1, 2.5)
	stat["drop_hits"] = int(stat["drop_hits"]) + k2
	if near:
		player.cam.add_trauma(0.5 if k2 > 0 else 0.3)
		player.cam.fov_punch(5.0)
		if k2 > 0:
			Combat.hitstop(0.08)


# ---------- 觉醒 R 一剑开天门 ----------

func _gate_ground(c: Vector3, fwd: Vector3) -> float:
	var fy := floor_y(c + fwd * 10.0)
	return fy if c.y - fy < TM_AIR else c.y - 6.0


func _gate_begin() -> void:
	var air := player.air
	var c := player.center()
	var f: Vector3 = air._fwd()
	var fwd := Vector3(f.x, 0.0, f.z)
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var ground := _gate_ground(c, fwd)
	if is_instance_valid(_gate):
		_gate.call("abort")
	_gate = null
	_gate_on = true
	_gate_struck = false
	_gate_c = c
	_gate_fwd = fwd
	_gate_gy = ground
	stat["gate"] = int(stat["gate"]) + 1
	if HeroFx.ok():
		_gate = Gate.make(c, fwd, ground, true)
		Vfx.root.add_child(_gate)
	_cine3("gate", "一剑开天门", 9.0, Vector3.INF)
	DmgPop.mark_ult(Gate.T_BURST + 1.5)
	HeroFx.send(player, FX_GATE, c, fwd, c.y - ground)


## 这一剑管到的地方：身前那一线（两边各 TM_W）+ 正中的一大圈（Gate.AOE_R）
static func gate_in(ec: Vector3, br: float, c: Vector3, fwd: Vector3, ground: float, far: float) -> bool:
	if ec.y < ground - 3.0 - br or ec.y > maxf(c.y, ground) + 30.0 + br:
		return false
	var rel := ec - c
	var along := rel.dot(fwd)
	var side := (Vector3(rel.x, 0.0, rel.z) - fwd * along).length()
	if along >= -3.0 - br and along <= far + 2.0 + br and side <= TM_W + br:
		return true
	return Vector2(along - minf(Gate.AOE_AT, far * 0.55), side).length() <= Gate.AOE_R + br


func _gate_hit() -> void:
	var air := player.air
	var c := _gate_c
	var fwd := _gate_fwd
	var ground := _gate_gy
	_gate_struck = true
	# 判定这一帧画面就要劈到底：巨剑和镜头的时钟当场对到命中那一刻（它们平时晚一帧才拿到招式时钟，而下面的顿帧会把这一帧冻住）
	if is_instance_valid(_gate):
		_gate.call("set_t", Gate.T_HIT + 0.001)
		_gate.call("_process", 0.0)      # 这一帧它可能已经摆过姿势了（还在半空）：当场再摆一次，黑闪的头一帧里剑就是落了地的
	if is_instance_valid(_cine) and _cine.has_method("set_t"):
		_cine.call("set_t", Gate.T_HIT + 0.001)
	var far: float = Gate.far_of(c, ground)
	var g0 := Vector3(c.x, ground, c.z)
	var ctr := g0 + fwd * minf(Gate.AOE_AT, far * 0.55)
	var dmg := sk_units(TM_DMG)
	var hits := 0
	for e in Proj.targets(get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var br := Proj.body_r(e)
		if not gate_in(ec, br, c, fwd, ground, far):
			continue
		add_mark(e, 3)
		var info := {"dmg": dmg, "dir": (fwd + Vector3(0.0, -0.35, 0.0)).normalized(), "kb": 42.0, "stun": 1.2, "launch": "fwd", "heavy": true, "brk": true,
				"ranged": true, "contact": ec + Vector3(0.0, minf(br, 1.0), 0.0), "pstun": 0.9}
		var res := _hit_one(e, info)
		if res != 0 and res != 2:
			continue
		hits += 1
		air._add_combo(dmg)
		CgFx.hit_fx(ec, Vector3.DOWN, fwd, _col(), true, true)
		if e.has_method("is_launched") and bool(e.call("is_launched")):
			air._on_launch(e, "fwd", ec, fwd, 0.1)
	stat["gate_hits"] = int(stat["gate_hits"]) + hits
	stat["yx"] = int(stat["yx"]) + 1
	stat["yx_hits"] = int(stat["yx_hits"]) + hits
	# 劈开一切：那一线上的东西从地面一层一层切到三十多米高（一帧多一点切一层，从下往上）
	blast(ctr, 6.0, 1.8)
	var cut := create_tween()
	for h: float in TM_CUT_H:
		cut.tween_callback(trench.bind(g0 + fwd * 3.0 + Vector3.UP * h, g0 + fwd * (far + 6.0) + Vector3.UP * h, 8.0, 2.0))
		cut.tween_interval(0.03)
	player.cam.add_trauma(1.0)
	player.cam.fov_punch(10.0)
	# 砸到底的那一下整个画面停住（屏幕层的黑闪按真实时间在这一停里闪完）
	Combat.hitstop(TM_STOP, 0.0)
	if is_instance_valid(_cine) and _cine.has_method("hit"):
		_cine.call("hit", ctr + Vector3(0.0, 2.0, 0.0))
	else:
		ScreenFx.kick(self, ctr + Vector3(0.0, 2.0, 0.0), 1.0, true)
	# 劈完一静，然后地爆天星：那一大片接连炸几下（画面在 cg_oath.gd 里，这里只管判定）+ 收势引爆剑痕
	var tw := create_tween()
	tw.tween_interval(Gate.T_BURST - Gate.T_HIT)
	tw.tween_callback(_gate_burst.bind(ctr))
	for i in Gate.AFTER_N:
		tw.tween_callback(_gate_after.bind(c, fwd, ground, far))
		tw.tween_interval(Gate.AFTER_GAP)
	tw.tween_interval(0.1)
	tw.tween_callback(_gate_end)


## 地爆天星炸开的那一下：只管震和把地炸开（伤害是紧跟着的那几下 _gate_after）
func _gate_burst(ctr: Vector3) -> void:
	if not is_instance_valid(player) or player.dead:
		return
	# 大面积的破坏：落点一炸、跟着火柱往上三层，再一圈一圈往外炸出去（三分之一秒里炸完，跟着地上荡出去的冲击环）。
	# 方位跟着劈的方向定、不随机：同一处再放一次，联机的破坏记录里是同一批（net.gd 的 _dx_note 会并掉）
	blast(ctr + Vector3.UP * 2.0, 8.0, 2.5)
	var side := _gate_fwd.cross(Vector3.UP).normalized()
	var rt := create_tween()
	for h: float in TM_RUIN_UP:
		rt.tween_callback(blast.bind(ctr + Vector3.UP * h, 8.0, 2.2, Vector3.UP))
	rt.tween_interval(0.04)
	for ring: Array in TM_RUIN_RINGS:
		var n := int(ring[1])
		for i in n:
			var a := TAU * (float(i) + 0.5) / float(n)
			var out := _gate_fwd * cos(a) + side * sin(a)
			for lv in int(ring[2]):
				rt.tween_callback(blast.bind(ctr + out * float(ring[0]) + Vector3.UP * (3.0 + 8.0 * float(lv)), 8.0, 2.0, out))
			if i % 3 == 2:
				rt.tween_interval(0.016)
		rt.tween_interval(0.05)
	player.cam.add_trauma(1.0)
	player.cam.fov_punch(10.0)


func _gate_after(c: Vector3, fwd: Vector3, ground: float, far: float) -> void:
	if not is_instance_valid(player) or player.dead:
		return
	var dmg := sk_units(TM_AFTER)
	var n := 0
	for e in Proj.targets(get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var br := Proj.body_r(e)
		if not gate_in(ec, br, c, fwd, ground, far):
			continue
		var res := _hit_one(e, {"dmg": dmg, "dir": Vector3.UP, "kb": 3.0, "stun": 0.6, "ranged": true, "pstun": 0.4, "contact": ec + Vector3(randf_range(-0.6, 0.6), minf(br, 1.0), randf_range(-0.6, 0.6))})
		if res == 0 or res == 2:
			n += 1
			_combo_small(dmg, 0.3)
	stat["gate_hits"] = int(stat["gate_hits"]) + n
	player.cam.add_trauma(0.22)


func _gate_end() -> void:
	if not is_instance_valid(player) or player.dead:
		return
	_detonate()
	player.air.end_awaken()


# ---------- 别人放的（只画，不判定）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	if kind < FX_SEA:
		K2.remote_fx(kind, pos, dir, roll, col)
		return
	if not HeroFx.ok():
		return
	match kind:
		FX_SEA:
			var n := clampi(int(fmod(roll, 1000.0)), 12, SEA_N1)
			var far := clampf(floorf(roll / 1000.0), 4.0, SEA_RANGE_BOSS)
			var sw := Swarm.new()
			Vfx.root.add_child(sw)
			sw.setup(n, {"trail": true, "far": SEA_FAR_REF, "far_max": SEA_FAR_MAX, "far_pow": SEA_FAR_POW})
			sw.anchor = pos
			var built := sea_build(sw, n)
			var order: PackedInt32Array = built[1]
			var k := clampf(float(n - SEA_N0) / float(SEA_N1 - SEA_N0), 0.0, 1.0)
			var gap := lerpf(SEA_DUR0, SEA_DUR1, k) / float(maxi(order.size(), 1))
			var at := pos + Vector3(dir.x, 0.0, dir.z).normalized() * far
			var tw := sw.create_tween()
			tw.tween_interval(SEA_FIRE)
			var batch := maxi(int(ceil(0.016 / maxf(gap, 0.0005))), 1)
			var j := 0
			while j < order.size():
				tw.tween_callback(_remote_sea_launch.bind(sw, order, j, mini(j + batch, order.size()), at))
				tw.tween_interval(gap * float(batch))
				j += batch
		FX_QI:
			var look := Look.unpack(roll)
			var r: float = look[2]
			var aw := fmod(r, 100000.0) >= 10000.0
			qi_fx(pos, dir, (fmod(r, 10000.0) - 1000.0) * 0.01, aw, r >= 100000.0, col, null, Callable(), false, false, look[0], look[1])
		FX_QIX:
			var lx := Look.unpack(roll)
			qi_cross_fx(pos, dir, float(lx[2]) > 0.5, col, null, lx[0], lx[1])
		FX_SH:
			var saw := roll > 0.5
			var sn := SH_N_AW if saw else SH_N
			var sh := Swarm.new()
			Vfx.root.add_child(sh)
			sh.setup(sn, {"aw": saw})
			sh.anchor = pos
			shield_build(sh, sn, SH_R_AW if saw else SH_R)
			var ts := sh.create_tween()
			ts.tween_interval(SH_T_AW if saw else SH_T)
			ts.tween_callback(shield_burst_fx.bind(sh, pos, SH_BURST_R_AW if saw else SH_BURST_R, pos.y))
		FX_DROP:
			drop_fx(pos, roll > 0.5, col, Callable())
		FX_GATE:
			# 房间模式里自己放的那一下多加 1000：照单机的满档画（压暗四周、点灯），旁人看到的还是减量版
			Vfx.root.add_child(Gate.make(pos, dir, pos.y - fmod(roll, 1000.0), roll >= 1000.0))


static func _remote_sea_launch(sw: Swarm, order: PackedInt32Array, a: int, b: int, at: Vector3) -> void:
	if not is_instance_valid(sw):
		return
	for j in range(a, b):
		var ang := randf() * TAU
		var r := sqrt(randf()) * 4.5
		sw.launch(order[j], null, at + Vector3(cos(ang) * r, randf_range(-0.6, 0.4), sin(ang) * r), {"ground": true, "depth": 0.3, "wild": 1.0, "from": sea_from_above()})


static func warm_nodes() -> Array:
	var out: Array = K2.warm_nodes()
	out.append_array(Swarm.warm_nodes())
	out.append_array(QiFx.warm_nodes())
	out.append_array(Gate.warm_nodes())
	out.append_array(YinFx.warm_nodes())
	out.append_array(SkinFx.warm_nodes())
	out.append_array(ChargeWarm.warm_nodes())
	out.append(ScreenFx.warm_node())
	return out
