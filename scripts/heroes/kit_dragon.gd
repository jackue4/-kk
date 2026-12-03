extends "res://scripts/inherit/kit_inherit.gd"
## 化龙果实（2026-11-26，设计 / 接口 _tasks/fruit/DESIGN.md）：化龙期间顶替英雄 kit 的技能脚本（player.kit 指到这里，fruit_layer.gd 换）。
## 2026-11-26 晚 上古传承框架（_tasks/inherit/DESIGN.md）：化龙 = 名录里的「化龙 · 青龙游身」（神阶）。框架的事（技能表从 def 读、
## 熟练门控、按槽觉醒、熟练伤害倍率、转发英雄 kit、终结收尾）都抽到 scripts/inherit/kit_inherit.gd，这里只剩龙自己的招式和画面：
##   觉醒中只有已觉醒的槽换成觉醒版（_cast 收到的 aw 就是这一槽的）；外形（半龙 / 龙魂 / 爪尖焰）有任一技能觉醒才转金赤；
##   R 没觉醒 = 没有神龙降世，觉醒中放的还是召龙。
## 技能表 / 招式表在 def_dragon.gd，姿势在 poses_dragon.gd，状态机照旧是 air_melee.gd（_layer_moves 里是龙招）。
##   E 龙息 → 焚天   Z 龙爪 → 裂空爪   Q 神龙摆尾 → 龙卷   R 召龙 → 神龙降世（终结：放完觉醒和化龙一起结束）
## 不是龙招的回调（英雄 M1 的画面标签、换形那一下还在飞的英雄招、苍鸿的蓄力光刀……）原样转给 hero_kit。
## 画面：半龙外形 / 整条神龙 = DragonBody（dragon_body.gd / dragon_serpent.gd）；龙息 / 爪痕 / 龙尾 / 龙吟 / 变身 / 砸地 = DragonFx（dragon_fx.gd）；
## 终结技镜头 = dragon_cine.gd。三样都按路径现查现用（has_method），没有就退回简易画面。
## 招式（技能工作者，2026-11-26 第二轮）：
##   龙息   原地仰头一吸（霸体）→ 火流跟着镜头 / 目标慢慢转（每秒最多转 ~60°），每 0.2 秒沿火流判一次；落点在地上就一路烧出浅沟。觉醒的火球落点连环炸
##   龙爪   瞬身突进（残影 + 冲刺线）三道爪痕斜撕 → 上撩掀上天；觉醒三撕各再突进一截、爪痕往前飞，最后一爪下劈砸地
##   摆尾   一条半透明的龙尾虚影从身后贴地钻出、绕身扫一整圈（和 DragonFx.tail_sweep 同步）+ 地上划一圈沟；觉醒 = 整条龙魂绕身盘两圈，吸两下再一甩炸开
##   召龙   身后地里钻出一条 10 米的龙魂，从肩上掠过、往前冲 40 米（贯穿），一路犁沟撕空气
##   神龙降世 整个人化成实体神龙：腾空盘两圈 → 到顶一声龙吟 → 回头俯冲砸地（大坑 + 一圈连环炸 + 放射沟）；镜头 = dragon_cine.gd
## 联机画面号段 100 ~ 129（HeroFx.KITS），别人那边只画不判伤害。
## 故意不写 class_name。

const DragonDef := preload("res://scripts/heroes/def_dragon.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")

const BODY_PATH := "res://scripts/heroes/dragon_body.gd"
const FX_PATH := "res://scripts/heroes/dragon_fx.gd"
const CINE_PATH := "res://scripts/heroes/dragon_cine.gd"
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const DragonCine := preload("res://scripts/heroes/dragon_cine.gd")
## 2026-11-27 化龙二期 C（工作者 B）：觉醒驭龙 —— 化龙中觉醒，开场演完玩家变成 22 米神龙直接操控（控制器 dragon_rider.gd，_layer_awaken 建、_layer_awake_end 收）
const DragonRider := preload("res://scripts/heroes/dragon_rider.gd")
## 2026-11-30 三期 §一（工作者 P）：传承登场演出（通用；fruit_layer.eat 开演，回调 intro_cine 放巨龙登场）—— 这里只用它的预热
const InheritCine := preload("res://scripts/inherit/inherit_cine.gd")
var _rider: Node = null
## 2026-11-30 化龙三期 §四（工作者 S）：平时 R 召出的自主作战飞龙（dragon_summon.gd；_summon_fire 建、_tick 顶住 R 的冷却）
const DragonSummon := preload("res://scripts/heroes/dragon_summon.gd")
var _dsum: Node3D = null

const AZURE: Color = DragonDef.AZURE      # 配色在 def_dragon.gd（DEF.palette）；静态的联机画面也要用，这里留个别名
const GOLD: Color = DragonDef.GOLD
const ROCK: Array = [Color(0.5, 0.47, 0.42), Color(0.38, 0.36, 0.34), Color(0.62, 0.58, 0.5), Color(0.3, 0.29, 0.3)]

const CLAW_R := 12.0          # 龙爪够得着多远
const ACLAW_R := 14.0
const BREATH_REACH := 18.0
const BREATH_W := 1.6
const BREATH_DUR := 1.0
const BREATH_N := 5           # 每 0.2 秒判一次 × 5 = 1.5
const ABREATH_REACH := 28.0
const ABREATH_W := 2.2
const ABREATH_DUR := 1.5
const ABREATH_N := 8          # × 0.3 = 2.4
const BREATH_U := 0.3
const BREATH_TURN := 1.05     # 火流每秒最多转多少（弧度）：跟着镜头慢慢转
const ABREATH_TURN := 0.85
const TAIL_R := 7.0           # 龙尾虚影扫的半径（画面）；判定在招式表 dr_q 的 aoe（7.8：看着扫过的都算中）
const TAIL_LEN := 7.0         # 摆尾的龙尾虚影多长
const SUMMON_LEN := 40.0
const SUMMON_W := 2.5         # 判定半径（宽约 5 米：龙身连飘带）
const SUMMON_DMG := 1.6
const SUMMON_BODY := 10.0     # 召出的龙魂多长
const SUM_EMERGE := 0.36      # 从地里钻出来、掠过肩头（= 招式的出手时刻）
const SUM_CHARGE := 0.5       # 冲 40 米
const VORTEX_R := 10.0
const VORTEX_T := 0.86        # 盘两圈多久（之后一甩炸开）
const VORTEX_LEN := 13.0
const SL_R := 9.0             # 神龙降世：砸地一圈
const SL_DMG := 3.0
const SL_LEN := 16.0          # 神龙多长（14 → 16：盘旋那段要撑满画面，是这一招的主角）
const SL_COIL := 1.4          # 盘两圈往上窜多久
const SL_DIVE := 0.62         # 到顶回头 → 俯冲砸地
const SL_RISE := 13.0
const SL_RAD := 5.5           # 盘旋半径（7 → 5.5：镜头收近到 11 米也不会被龙身擦过）
const SL_TURNS := 2.0
const SOUL_LEN := 4.2         # 龙魂多长（米）
const SOUL_LEN_AW := 5.0
const SOUL_R := 2.0           # 龙魂绕身的半径
const SOUL_Y := 1.1           # 龙魂绕身的高度（身体中心往上：高过头顶，从身后看衬在天上）
const SOUL_W := 1.25          # 龙魂绕身的角速度（弧度 / 秒）
const SOUL_INTRO := 0.6       # （一期）化龙那一下：龙魂从脚下绕身盘上来 —— 二期起由变身演出代替，_soul_t 恒 ≥ 它
# ---- 2026-11-27 化龙二期 A（_tasks/fruit/DESIGN2.md §A）：变身演出 = 巨大的实体神龙从人身后（画面里人的后方）地里冲出、盘上天、
# 昂首龙吟，再缩小俯冲到人身侧，变成跟着人的小龙魂（同一条龙）。镜头只做一次平滑的拉远上仰（cine_k ≤ 0.7），不切、不慢放、不闪屏
const INTRO_LEN := 32.0       # 巨龙多长（米）
const INTRO_RISE := 0.85      # 冲出地面、盘到顶
const INTRO_ROAR := 1.2       # 到顶回头往人这边探下来、昂首龙吟；人摆架势、无敌到这里（= dr_eat 的收招）
const INTRO_T := 1.66         # 缩小、俯冲到人身侧（整段结束）
const INTRO_H := 19.0         # 龙头盘到离地多高
const INTRO_R := 5.5          # 盘旋半径
const INTRO_FWD := 7.0        # 盘旋的轴在人前方多远（从身后的镜头看：巨龙立在人背后的画面里）
const INTRO_CAM := 0.7        # 镜头混合上限
# 龙魂跟随（二期）：在镜头左侧（镜头架偏右肩，人在画面偏左，左边留着空）、略偏后、肩高，头朝人面对的方向；不横在镜头和人之间
const SOUL_SIDE := 1.9
const SOUL_BACK := 0.5
const SOUL_UP := 0.7
# ---- 2026-11-30 化龙三期（工作者 P，DESIGN3.md §二）：龙回到灵体（半透明、边缘发光）；登场巨龙在正面特写里从人身后冲起，缩回后绕着人盘旋 ----
const GHOST := 0.42           # 登场巨龙 / 龙魂的灵体程度（dragon_serpent.set_look 的 ghost）
const ORB_R := 2.5            # 龙魂绕身：半径（米）
const ORB_T := 4.0            # 绕一圈几秒
const ORB_Y := 0.45           # 盘旋圈比身体中心高多少
const ORB_BOB := 0.28         # 上下起伏
const ORB_CAM_UP := 1.5       # 转到镜头和人之间那一侧时抬高多少（别挡人）
const ORB_CAM_A := 0.35       # 那时淡到多少
const ORB_AIM_A := 0.6        # 龙头压在准星（画面正中）附近时淡到多少
const INTRO_F_H := 14.0       # 正面特写里的巨龙：盘到离地多高（特写机位低、往上看，再高就出画了）
const INTRO_F_AX := 7.5       # 盘旋的轴在人身后多远（从正面的镜头看：越过人的肩头）
const INTRO_F_BACK := 5.0     # 龙吟时龙头停在人身后多远、离身体中心多高（冲着镜头）
const INTRO_F_UP := 6.2
var _orb_a := 0.0             # 绕身盘旋的角度（弧度）
var _cine_wr: WeakRef = null  # 正面特写（InheritCine）还在放：巨龙按它的机位摆，镜头归它
# ---- 2026-11-27 化龙二期 B：龙息改成玩家操控（按住喷、松手停；朝向 = 触屏技能摇杆 / PC 镜头 + A D）----
const BR_FUEL := 3.0          # 一口最长（火量）
const ABR_FUEL := 4.0         # 焚天
const BR_MIN := 0.3           # 点一下最少喷这么久
const BR_TICK := 0.2          # 每 0.2 秒沿当前火流判一次
const BR_CAP := 1.5           # 一口的总伤害上限（单位，按火量时长摊到每一跳）
const ABR_CAP := 2.4
const BR_STEER := 1.309       # 朝向最多偏离出手方向 ±75°
const BR_RATE := 2.094        # 转速上限 120° / 秒
const BR_AD := 1.05           # PC：A / D 微调 60° / 秒
const BR_PITCH_RATE := 1.4
const BR_ASSIST := 0.1396     # 吸附：目标在火流 ±8° 内时轻微对准
const BR_RECOVER := 0.14      # 停火后多久收招
const AIR_AIM_H := 2.2        # 2026-12-03：吸附的目标身子中心离地超过这么高 = 悬空，火流瞄他的身子（不再瞄他身后的地面）
# ---- 2026-11-30 三期 §三（工作者 P）：龙息改成能量制 ----
## 一条能量 = BR_FUEL（焚天 ABR_FUEL）秒连续喷：按住喷、松手停，松手不进冷却，剩下的下次按住接着用（再按只有很短的点火 dr_e2 / dr_ae2，不再完整吸气）；
## 能量喷光才进冷却（技能表的 8 / 7 秒），冷却转完能量回满；不喷的时候不自己回。伤害按「每秒伤害」算：一整条喷完 = 1.5 / 2.4（× 熟练），
## 分几次喷总量一样（判定节拍跨口接着数）。能量按「池」记：E 按槽（人形和驭龙的 E 共用，e0 / e0aw），驭龙长按龙息单独一池（opts.pool = "m1"）
var _pools := {}              # 池 → {left 剩几秒, full 满几秒, tick 下一跳还差多久}
var _e_wait := false          # 人形 E 起了手、还没开喷（起手被打断 = 能量没花，冷却退回去）

## 联机画面号（FX_BASE ~ FX_BASE + 29）
const FX_BASE := 100
const FX_EAT := 100           # 吃果实化龙：pos 身上，roll 1000 = 觉醒配色
const FX_END := 101           # 化龙结束（鳞片散开）
const FX_BREATH := 102        # 龙息一口：pos 嘴，dir 方向，roll = 射程 + 1000 × 觉醒
const FX_CLAW := 103          # 爪痕：pos，dir 前方，roll = 大小 + 1000 × 觉醒
const FX_TAIL := 104          # 摆尾：pos 地面圆心，dir 前方，roll = 半径 + 1000 × 觉醒
const FX_SUMMON := 105        # 召龙：pos 人，dir 方向（龙魂钻出 → 冲锋）
const FX_ROAR := 106          # 龙吟：pos 嘴，dir 前方，roll = 力度 + 1000 × 觉醒
const FX_VORTEX := 107        # 龙卷：pos 圆心，dir 前方，roll 0 = 龙魂盘起来 / 1 = 炸
const FX_DIVE := 108          # 神龙砸地：pos 落点
const FX_TAKEOFF := 109       # 神龙降世化龙腾空：pos 人
const FX_INHALE := 110        # 龙息吸气：pos 嘴，dir 方向，roll 1000 = 觉醒
const FX_BR_STEER := 111      # 二期：喷火中每 0.2 秒一包：pos 火口，dir 现在的方向（远端按火口最近的那道更新）
const FX_BR_STOP := 112       # 二期：停火（松手 / 火量用完 / 打断）
const FX_INTRO := 113         # 二期：变身演出（巨龙现身 → 缩小）：pos 人，dir 镜头朝向（水平）

# hero_kit / _fin_pending / _gen 在 kit_inherit.gd
var _aw_look := false         # 觉醒时外形转了金赤（觉醒收掉时据此换回）
var _soul: Node3D = null      # 身后游动的小龙魂（DragonBody.make_serpent）
var _soul_t := 99.0           # 龙魂出来多久了（< SOUL_INTRO：绕身盘上来）
var _serp: Node3D = null      # 召出的龙 / 龙卷的龙魂（一次一条）
var _wave_t := 0.0
var _clock := 0.0
# 龙息
var _br_node: Node3D = null
var _br_on := false
var _br_tw: Tween = null      # 这一口的判定节拍（被别的招 / 闪现打断时一起掐掉）
var _br_lift := 0.0           # 吸气那段把人往上提的剩余量（米）：火流从高处往前下方喷，越过屏幕
var _bcam_k := 0.0            # 喷火时镜头往肩侧挪的程度（0 ~ 1，平滑）
var _bcam_own := false        # cine_k 是不是我设的（别人的演出镜头在用就不碰）
var _soul_a := 1.0            # 龙魂透明度（喷火时淡到 0.3，别挡火流起头那段；绕到镜头这一侧时淡到 0.35）
var _soul_hide := 0.0         # 喷火时往头顶后上方收的程度（0 ~ 1）
var _soul_cs := 0.0           # 龙魂这会儿在不在镜头和人之间（0 远侧 … 1 正挡在镜头前）
var _burst_done := true       # 吃果实那一下炸开过没有（变身动作被闪现打断也要补上）
var _wisp: Node3D = null     # 龙爪尖上一缕缕往上飘的龙焰（从身后也看得出手上是爪）
var _primer: Node3D = null    # 神龙降世用的实体金龙：化龙中觉醒时就先建好（透明度≈0，着色器在觉醒演出里编好），腾空时直接拿来用
var _br_aw := false
var _bdir := Vector3.FORWARD
var _bscar := Vector3.INF     # 上一口烧到地上的位置（连成浅沟）
# 召龙（龙魂冲锋中：_tick 按龙头走到哪判到哪）
var _sum := {}
# 神龙降世
var _sl := {}
var _cine: Node = null
# ---- 二期（工作者 A）----
## 停火了（reason：release 松手 / empty 火量用完 / cut 被打断 / stop / end 化龙结束）
signal breath_stopped(reason: String)
var soul_hidden := false      # 驭龙（工作者 B）期间设 true：身边的小龙魂淡出；设回 false 淡回来、直接到位
var _soul_k := 1.0            # 龙魂显隐（跟着 soul_hidden 渐变）
var _soul_p := Vector3.INF    # 龙魂头这一帧在哪（跟随的平滑状态）
var _intro := {}              # 变身演出进行中（_intro_tick 每帧驱动）
var _intro_cam_own := false
var _e_down := false          # E 按着（press / release）
var _e_input := false         # 这一下是真按键按下去的（松手丢了也能从 Input 认出来）；自检直接调 press(0) 的不算
var _e_aw := false            # 这一口记在觉醒冷却上
var _br := {}                 # 正在喷的那一口（breath_begin 建，breath_end 清）
var _br_axis := 0.0           # 触屏技能摇杆的横向（-1 左 … 1 右）
var _br_drag := false         # 这一口有没有被摇杆拖过（拖过就按摇杆走，不读镜头）
var _br_last_o := Vector3.ZERO
var _br_idle_t := -1.0        # 人形 E：停火后多久收招
var stat_br := {}             # 自检：最近一口的统计（t / fuel / reason / ticks / hits / yaw_lo / yaw_hi …）


func _init() -> void:
	stat = {"eat": 0, "breath": 0, "breath_hits": 0, "claw": 0, "tail": 0, "summon": 0, "summon_hits": 0, "vortex": 0, "vortex_hits": 0,
		"shenlong": 0, "shenlong_hits": 0, "fwd": 0, "blast": 0, "trench": 0}


# ---------- 现查现用的几个外部工具（别的线做的文件，还没有也能跑）----------

## 2026-11-26 审查：三样都已落地，改成 preload 常驻（原来每次调用都 ResourceLoader.exists + load：63 处；dragon_cine 第一次用时现编，神龙降世腾空那一帧卡 50~70 毫秒）
static func _lib(path: String) -> GDScript:
	match path:
		BODY_PATH:
			return DragonBody
		FX_PATH:
			return DragonFx
		CINE_PATH:
			return DragonCine
	if ResourceLoader.exists(path):
		var s: Variant = load(path)
		if s is GDScript:
			return s as GDScript
	return null


static func _has(path: String, fn: String) -> bool:
	var s := _lib(path)
	return s != null and s.has_method(fn)


## 调 path 脚本的静态函数 fn；没有这个文件 / 函数返回 null
static func _callv(path: String, fn: String, args: Array) -> Variant:
	var s := _lib(path)
	if s != null and s.has_method(fn):
		return s.callv(fn, args)
	return null


static func _pal_col(aw: bool) -> Color:
	return GOLD if aw else AZURE


## 地面高度（静态版：联机画面也要用）：当前镜头的 floor_fn，没有就 -INF
static func _floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return -INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):      # floor_fn 在镜头架（Camera3D 的父节点）上
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(p.x, p.z))
	return 0.0


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


# 技能表 / 按键字 / 界面信息（skill_info 的 dragon / layer / aw / locked）/ _col / _is_layer / _hero_ok / _fruit_on：kit_inherit.gd 从 def 读

# ---------- 场景破坏（kit_base 的 blast / trench + 空中的东西补炸正下方：木兰草原的地形只认贴地的爆点）----------

func _wreck(pos: Vector3, r: float, power: float, dir := Vector3.ZERO) -> void:
	stat["blast"] = int(stat["blast"]) + 1
	blast(pos, r, power, dir)
	var gy := floor_y(pos)
	var h := pos.y - gy
	if h > r * 0.6 and h <= r * 1.3 + 3.0:
		blast(Vector3(pos.x, gy + 0.3, pos.z), r, power, dir)


## 沿地面犁一道沟：两头都贴地（离地太高的那一头不犁）
func _plow(a: Vector3, b: Vector3, width: float, power: float, max_h := 4.5) -> bool:
	var ga := floor_y(a)
	var gb := floor_y(b)
	if a.y - ga > max_h and b.y - gb > max_h:
		return false
	stat["trench"] = int(stat["trench"]) + 1
	trench(Vector3(a.x, ga + 0.3, a.z), Vector3(b.x, gb + 0.3, b.z), width, power)
	return true


# ---------- 出招 ----------

## 神龙降世进行中（_locked）/ 熟练没到（slot_locked）的门控在 kit_inherit.press；aw = 这一槽觉醒了且在觉醒中
func _cast(i: int, aw: bool) -> bool:
	if _locked():
		return false
	if _intro_pose():
		return false      # 二期：变身演出的架势里（无敌）不出招 —— 按早了进缓冲，架势一收就放
	if _riding():
		return bool(_rider.call("cast", i, aw))      # 驭龙（工作者 B）：四招从龙身上放（已觉醒的槽放觉醒版）
	var air := player.air
	match i:
		0:
			# 二期：龙息由玩家操控朝向 —— 不锁目标（不然 air_melee 每帧把人转回目标），朝镜头前方出手；吸附在 _br_aim 里（±8°）
			_e_aw = aw
			# 三期 §三：能量没用完（上一口松手停的）= 很短的点火接着喷（dr_e2 / dr_ae2），不再完整吸气
			var relight := _pool_partial(_pool_key(0, aw))
			var mid := ("dr_ae2" if aw else "dr_e2") if relight else ("dr_ae" if aw else "dr_e")
			var ok0 := air.kit_move(mid, null, false, false)
			if ok0:
				_br_idle_t = -1.0
				_br_drag = false
				_e_wait = true
			return ok0
		1:
			if aw:
				return air.kit_move("dr_az", near_target(ACLAW_R), true, false)
			return air.kit_move("dr_z", near_target(CLAW_R), true, false)
		2:
			return air.kit_move("dr_aq" if aw else "dr_q", null, false, false)
		3:
			return air.kit_move("dr_ar" if aw else "dr_r", air.pick_target(), false, true)
	return false


## 二期：E 按住出火、松手停火（player._unhandled_input 转按下 / 松开；触屏键发的是同一个动作）
func press(i: int) -> void:
	if i == 0:
		_e_down = true
		_e_input = Input.is_action_pressed(str(Player.SKILL_ACTIONS[0]))
		_br_axis = 0.0
	super.press(i)


func release(i: int) -> void:
	if i == 0:
		_e_down = false
		if not _br.is_empty() and int(_br.get("slot", -1)) == 0:
			breath_release()


## 触屏技能摇杆（touch_controls 拖住技能键时调）：x = 横向 -1 … 1。龙息（第 0 槽）在喷 / 吸气时就是喷火的左右朝向
func steer_input(i: int, x: float) -> void:
	if i == 0:
		breath_steer(x)


## 触屏 / 桌面界面画技能摇杆和火量用：{} = 这一槽没在喷；否则 {axis 摇杆, off 火流现在偏了多少（-1 … 1，右正）, fuel 剩余火量, aw}
func steer_state(i: int) -> Dictionary:
	if i != 0:
		return {}
	var air := player.air
	var inhale := _br.is_empty() and air.state == air.A.ATTACK and _is_e_move(str(air.move_id)) and not bool(air._hit_done)
	if _br.is_empty() and not inhale:
		return {}
	if inhale:
		var iaw := str(air.move_id).begins_with("dr_ae")
		return {"axis": _br_axis, "off": 0.0, "fuel": maxf(skill_energy(0), 0.0), "aw": iaw, "inhale": true}
	if int(_br.get("slot", -1)) != 0:
		return {}
	var sm := maxf(float(_br["steer_max"]), 0.01)
	return {"axis": _br_axis, "off": -wrapf(float(_br["yaw"]) - float(_br["base"]), -PI, PI) / sm, "fuel": breath_fuel(), "aw": bool(_br["aw"])}


## 桌面技能框：喷火中 / 能量没用完（三期：松手不进冷却）时 E 那一格显示剩余能量（fuel 0 … 1、fuel_s 秒），不显示冷却；
## energy = 这一槽的能量（-1 = 不是能量制；喷光在冷却 = 0，冷却转完 = 1）
func skill_info(i: int) -> Dictionary:
	var d := super.skill_info(i)
	if i == 0:
		var en := skill_energy(0)
		d["energy"] = en
		var ss := steer_state(0)
		if not ss.is_empty():
			d["fuel"] = float(ss["fuel"])
			var full := ABR_FUEL if bool(ss["aw"]) else BR_FUEL
			d["fuel_s"] = float(_br["fuel"]) - float(_br["t"]) if not _br.is_empty() else full * float(ss["fuel"])
			d["cd_ratio"] = 0.0
			d["ready"] = true
		elif en > 0.0 and en < 0.995:
			var aw0 := _aw(0)
			var p: Dictionary = _pools.get(_pool_key(0, aw0), {})
			d["fuel"] = en
			d["fuel_s"] = float(p.get("left", 0.0))
	return d


## 觉醒演出（AwakenCine，挂在 player 下）还在放的话直接收掉（气浪照放）：神龙降世接在觉醒后面马上放时，两段演出别抢镜头 / 界面
func _awk_cine_cut() -> void:
	for n: Node in player.get_children():
		if n.get_script() == AwakenCine and n.has_method("_finish"):
			n.call("_finish")


# ---------- 龙（DragonBody 的蛇形神龙）的小工具 ----------

## 新建一条龙（挂 Vfx.root，不显示金鞍）：aw 金赤配色，ghost 0 实体 … 1 灵体
static func _serp_new(length_m: float, aw: bool, ghost: float) -> Node3D:
	var s: Variant = _callv(BODY_PATH, "make_serpent", [length_m])
	if not (s is Node3D):
		return null
	var n := s as Node3D
	Vfx.root.add_child(n)
	if n.has_method("set_saddle"):
		n.call("set_saddle", false)
	if n.has_method("set_look"):
		n.call("set_look", aw, ghost)
	return n


## 让龙的头沿 path(u)（u 0 … 1）走 dur 秒（实时），最后 fade 秒里淡掉、走完释放
static func _run(s: Node3D, path: Callable, dur: float, fade: float) -> void:
	if s == null or not is_instance_valid(s):
		return
	var tw := s.create_tween()
	tw.tween_method(func(u: float) -> void:
		if is_instance_valid(s) and s.is_inside_tree():
			s.call("drive", path.call(u), Vector3.UP)
	, 0.0, 1.0, dur)
	tw.tween_callback(s.queue_free)
	if fade > 0.0 and s.has_method("fade"):
		var t2 := s.create_tween()
		t2.tween_interval(maxf(dur - fade, 0.0))
		t2.tween_callback(func() -> void:
			if is_instance_valid(s):
				s.call("fade", 0.0, fade, false))


static func _bez2(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u + b * 2.0 * u * t + c * t * t


static func _bez3(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


static func _head(s: Node3D) -> Vector3:
	if s != null and is_instance_valid(s) and s.has_method("head_xf"):
		return (s.call("head_xf") as Transform3D).origin
	return s.global_position if s != null and is_instance_valid(s) else Vector3.ZERO


# ---------- 化龙 / 散去（fruit_layer 调）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()      # _gen + 1、_fin_pending 清掉
	_aw_look = false
	_sum = {}
	_sl = {}
	stat["eat"] = int(stat["eat"]) + 1
	_burst_done = false
	breath_refill()      # 三期 §三：化龙一开始龙息能量都是满的
	_e_wait = false
	var c := player.center()
	# 0.35 秒的变身动作（霸体）：先往里一收（龙魂从脚下绕身盘上来），到握拳挺胸那一下（招式的判定点）炸开、长出龙角龙爪
	var ok := player.air.kit_move("dr_eat", null, false, false)
	QiFx.wave(c - Vector3.UP * 0.8, 5.5, AZURE, 0.3, true, 0.05)
	CgFx.ring_warp(c, Vector3.UP, 2.6, AZURE, 0.3, 0.05)
	Vfx.cast_charge(c, Color.WHITE.lerp(AZURE, 0.4), 0.28)
	Sfx.play("fist_charge", -5.0, 1.35)
	_soul_drop(0.0)
	if awake_join:
		_join_begin()   # 三期 §五（工作者 G）：英雄觉醒中化龙 —— 不缩成龙魂，22 米金龙在登场特写里从身后升起、直接接驭龙（dragon_rider 的 join）
	else:
		# 二期：巨龙现身的变身演出（最后缩小成身边的龙魂）。三期 §一（工作者 P）起由传承登场演出开演：fruit_layer.eat 在 on_fruit_begin 之后
		# 调 InheritCine.play → def 的 cine_fx = intro_cine(cine) → _intro_begin(cine)（正面特写里龙在人身后冲起）
		_intro_abort(false)
	if not ok:
		_eat_burst()


## 化龙炸开的那一下（dr_eat 的判定点）
func _eat_burst() -> void:
	if not _fruit_on() or _burst_done:
		return
	_burst_done = true
	var c := player.center()
	if _has(FX_PATH, "transform_burst"):
		_callv(FX_PATH, "transform_burst", [c, _aw_look])
	else:
		_burst_fx(c, _aw_look)
	_callv(BODY_PATH, "attach_half", [player.hero, _aw_look])      # _aw_look：三期 §五 英雄觉醒中化龙（join）时已经是觉醒配色
	_wisp_start(_aw_look)
	if _soul != null and is_instance_valid(_soul) and _soul.has_method("flash"):
		_soul.call("flash", 1.0, 0.3)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if _aw_look else 0.0)
	var cam := player.cam
	cam.fov_punch(6.0)
	cam.add_trauma(0.3)
	cam.impact(0.2)
	Combat.hitstop(0.06)
	Sfx.play("awaken", -5.0, 1.25)
	Sfx.play("slam", -6.0, 1.4)
	if alt() < 3.0:
		var g := Vector3(c.x, floor_y(c), c.z)
		HeroFx.block_ring(g, 2.6, ROCK, 8 if Vfx.lite else 12, 0.4, 0.9, 0.3)


func on_fruit_end() -> void:
	_ride_drop()      # 驭龙中被强制结束（陨落 / 换英雄 / 离开空战 / 复位）：龙直接散、人身放出来
	gulp_release("abort")      # 三期 §五：嘴里还叼着人就放开
	super.on_fruit_end()      # _gen + 1
	var look_aw := _aw_look or _look_aw()
	_aw_look = false
	var c := player.center()
	_breath_stop()
	_intro_abort(false)
	_br_idle_t = -1.0
	_e_down = false
	_e_wait = false
	breath_refill()
	_sum = {}
	# 三期 §四：飞龙 —— 化龙到点 / 终结收尾就让它打完自己的时长（回来时人身边没有龙魂了，在人身边散掉）；陨落 / 倒地 / 复位 / 换英雄 / 离开空战直接散
	if _dsum != null and is_instance_valid(_dsum):
		var why := str(player.fruit.get("last_end")) if player.fruit != null else ""
		if why != "time" and why != "finisher":
			_dsum.call("dismiss")
	_dsum = null
	if not _sl.is_empty():
		_sl_abort()
	if _cine != null and is_instance_valid(_cine) and int(_cine.get("_phase")) < 3:
		_cine.queue_free()      # 神龙降世半路被打断（陨落 / 换英雄）：镜头直接还回去
	_cine = null
	_callv(BODY_PATH, "detach_half", [player.hero, 0.3])
	_soul_drop(0.4)
	_serp_drop(0.3)
	_primer_drop()
	_bcam_release()
	_wisp_stop()
	_burst_done = true
	if player.hero != null:
		player.hero.visible = true        # 终结技里藏起来的人身（砸完 / 被打断都要放出来）
		player.hero.set_glow(0.0, AZURE)
	_end_fx(c, look_aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if look_aw else 0.0)
	Sfx.play("ice_shatter", -8.0, 1.3)


static func _burst_fx(c: Vector3, aw: bool) -> void:
	var col := _pal_col(aw)
	QiFx.wave(c - Vector3.UP * 0.8, 5.0, col, 0.5, false, 0.04)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(col, 0.4), 1.6)
	Vfx.glint(c, Color.WHITE.lerp(col, 0.3), 1.6)
	Vfx.line_sparks(c, Vector3.UP, Color.WHITE.lerp(col, 0.5), 10 if Vfx.lite else 20, 16.0, 55.0, 0.45)


## 化龙结束：外形碎成鳞片光点散开（局部），身上一暗
static func _end_fx(c: Vector3, aw := false) -> void:
	if _has(FX_PATH, "shed"):
		_callv(FX_PATH, "shed", [c, aw])
		return
	Vfx.line_sparks(c, Vector3.UP, Color.WHITE.lerp(AZURE, 0.6), 10 if Vfx.lite else 22, 7.0, 160.0, 0.6)
	Vfx.debris(c, Vector3.UP, [AZURE, Color(0.3, 0.55, 0.85), Color(0.85, 0.95, 1.0)], 8 if Vfx.lite else 16, 5.0, 0.6)
	QiFx.wave(c - Vector3.UP * 0.6, 2.6, AZURE, 0.7, true, 0.03)


# ---------- 龙爪尖的龙焰 ----------

## 每 0.25 秒（手机档 0.4）两只爪尖各冒一小团龙焰往上飘；aw 换金赤（觉醒切换时重建）
func _wisp_start(aw: bool) -> void:
	_wisp_stop()
	if not DragonFx.ok() or player.hero == null:
		return
	var wr: WeakRef = weakref(self)
	var st := {"t": 0.0}
	_wisp = DragonFx._driver(aw, func(nd: Variant, dt: float, _t: float) -> bool:
		var k: Variant = wr.get_ref()
		if k == null or bool(nd.halt):
			return false
		st["t"] = float(st["t"]) - dt
		if float(st["t"]) > 0.0:
			return true
		st["t"] = 0.25 if not Vfx.lite else 0.4
		var hero: Variant = (k as Node).get("player").get("hero")
		if hero == null or not is_instance_valid(hero) or not (hero as Node3D).is_visible_in_tree():
			return true
		for w: String in ["claw_r", "claw_l"]:
			var pn: Variant = DragonBody.part_node(hero, w)
			if is_instance_valid(pn) and pn is MeshInstance3D and (pn as MeshInstance3D).mesh != null:
				var mi := pn as MeshInstance3D
				var bb := mi.mesh.get_aabb()
				var at := mi.global_transform * (bb.get_center() + Vector3(0.0, -bb.size.y * 0.3, 0.0))
				var o := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5), randf_range(-1.0, 1.0)) * 0.08
				nd.puff(at + o, Vector3.UP * randf_range(1.2, 1.8) + o * 4.0, randf_range(0.3, 0.42), 0.1, 0.32, 0.85, 1.5, 1.0, 2.0, 0.9)
		return true)


func _wisp_stop() -> void:
	if _wisp != null and is_instance_valid(_wisp) and _wisp.has_method("stop"):
		_wisp.call("stop")
	_wisp = null


# ---------- 龙魂（化龙期间身边游动的小龙）----------

## 三期：龙魂 = 灵体小龙（半透明、边缘发光，GHOST），配色跟觉醒走；直接在绕身的那一圈上出来（变身演出被打断 / 驭龙收回来时用）
func _soul_spawn(aw: bool, _intro_unused := false) -> void:
	_soul_drop(0.0)
	_soul = _serp_new(SOUL_LEN_AW if aw else SOUL_LEN, aw, GHOST)
	if _soul == null:
		return
	_soul_t = 99.0
	_soul_a = 1.0
	_soul_setup(_soul)
	var p := _soul_pos()
	_soul_p = p
	if _soul.has_method("reset"):
		_soul.call("reset", p, _soul_fwd())
	if _soul.has_method("fade"):
		_soul.call("set_alpha", 0.0)
		_soul.call("fade", 1.0, 0.25, false)


## 身边那条龙的通用设置：离镜头近了按抖动淡掉的距离（就在人身边游：别一靠近镜头就淡没了）
func _soul_setup(s: Node3D) -> void:
	if s.has_method("set_near_fade"):
		s.call("set_near_fade", 1.0, 2.6)
	s.set("swim", 0.8)


func _soul_drop(fade: float) -> void:
	if _soul != null and is_instance_valid(_soul):
		if fade > 0.0 and _soul.has_method("fade"):
			_soul.call("fade", 0.0, fade)      # 淡到 0 自己释放
		else:
			_soul.queue_free()
	_soul = null


func _serp_drop(fade: float) -> void:
	if _serp != null and is_instance_valid(_serp):
		if fade > 0.0 and _serp.has_method("fade"):
			_serp.call("fade", 0.0, fade)
		else:
			_serp.queue_free()
	_serp = null


## 龙魂的位置（三期，DESIGN3 §二）：绕着人盘旋 —— 半径 ORB_R、ORB_T 秒一圈（_orb_a 在 _tick 里转）、上下轻轻起伏；
## 转到镜头和人之间那一侧时抬高 ORB_CAM_UP（从人头顶上方掠过去，别挡人），同时按 _soul_cs 淡到 ORB_CAM_A（_tick 里）。
## 喷火时（_br_on）照旧收到头顶后上方：按火流的方向往反方向收（触屏把火流拖到哪，龙魂都别横在火里）
func _soul_pos() -> Vector3:
	var c := player.center()
	var cf := player.cam.flat_forward() if player.cam != null else _flat(player.air._fwd())
	var right := cf.cross(Vector3.UP).normalized()
	var o := Vector3(cos(_orb_a), 0.0, sin(_orb_a))
	var cs := smoothstep(0.1, 0.9, -o.dot(cf))      # 1 = 正转到镜头和人之间
	var hk := _soul_hide * _soul_hide * (3.0 - 2.0 * _soul_hide)
	_soul_cs = cs * (1.0 - hk)
	var p := c + o * ORB_R + Vector3.UP * (ORB_Y + ORB_BOB * sin(_orb_a * 2.0 + 0.7) + ORB_CAM_UP * cs)
	if _soul_hide > 0.001:
		var fd := _flat(_bdir, cf)
		var hide := c - fd * 1.5 - right * 0.5 + Vector3.UP * 2.2
		p = p.lerp(hide, hk)
	var gy := floor_y(p)
	if gy > -1e8:
		p.y = maxf(p.y, gy + 0.7)
	return p


## 龙魂的头朝哪：沿盘旋圈的切线（往前游的方向）；人动得快时往移动方向偏（身子顺着来路拖在后面）
func _soul_fwd() -> Vector3:
	var f := Vector3(-sin(_orb_a), 0.0, cos(_orb_a))
	var v := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var sp := v.length()
	if sp > 4.0:
		f = f.lerp(v / sp, clampf((sp - 4.0) / 14.0, 0.0, 0.8)).normalized()
	return (f + Vector3.UP * 0.05 * sin(_clock * 1.1)).normalized()


## 龙头压在准星（画面正中）附近时淡一点（头和身子中段都看）：1 = 不淡 … ORB_AIM_A
func _soul_aim_k() -> float:
	var rig := player.cam
	if rig == null or rig.cam == null or _soul == null or not is_instance_valid(_soul) or not _soul.has_method("body_point"):
		return 1.0
	var cam3 := rig.cam
	var vs := get_viewport().get_visible_rect().size
	var best := 9.0
	for s0: float in [0.0, 0.45]:
		var q: Vector3 = _soul.call("body_point", s0)
		if cam3.is_position_behind(q):
			continue
		best = minf(best, (cam3.unproject_position(q) - vs * 0.5).length() / maxf(vs.y, 1.0))
	return lerpf(ORB_AIM_A, 1.0, smoothstep(0.07, 0.2, best))


## 每帧驱动龙魂：头沿盘旋圈走（身子沿走过的轨迹跟着绕，dragon_serpent.drive），位置平滑跟（人动的时候龙身顺着来路拖一下）；
## 喷火收到头顶后上方时改成头朝火流（drive_facing）；人被瞬移 / 闪远了（> 6 米）直接到位，别拉一条长尾巴
func _soul_drive(dt: float) -> void:
	if _soul == null or not is_instance_valid(_soul):
		return
	var sp := _soul_pos()
	var fw := _soul_fwd()
	if _soul_p == Vector3.INF or _soul_p.distance_to(sp) > 6.0:
		_soul_p = sp
		if _soul.has_method("reset"):
			_soul.call("reset", sp, fw)
		return
	_soul_p = _soul_p.lerp(sp, 1.0 - exp(-dt * 12.0))
	_soul.set("untangle", true)      # 登场巨龙缩成的龙魂：剪圈照开（登场时关过）
	if _soul_hide > 0.5 and _soul.has_method("drive_facing"):
		_soul.call("drive_facing", _soul_p, _flat(_bdir, fw), Vector3.UP, 0.16, 1.0 - exp(-dt * 3.2))
	else:
		_soul.call("drive", _soul_p, Vector3.UP)


# ---------- 变身演出（2026-11-27 化龙二期 A，DESIGN2.md §A）----------
## 约 1.6 秒：人摆化龙架势（dr_eat，霸体 + 无敌到 INTRO_ROAR）—— 一条 28 米的实体神龙从人前方几米的地里冲出（从身后的镜头看：在人背后的画面里），
## 绕着人前方的一根轴盘一圈半冲上 18 米 → 到顶回头、昂首冲着人这边一声龙吟（声浪砸到人脚下：地面波动 + 石环 + 震屏）→
## 边缩小边俯冲到人身侧，变成跟着人的小龙魂（同一条龙，直接接上 _soul）。镜头：平滑拉远、微微上仰把巨龙框进来（cine_k ≤ 0.7，进 0.35 秒、出 0.47 秒）。
## 打断：架势被闪现等打断 → 剩下的一段两倍速收（龙直接缩小飞回身侧）；化龙结束（陨落 / 离开空战）→ 龙散掉、镜头 0.25 秒滑回。
## 别人那边（FX_INTRO）：同一条路径只画，最后缩到他身侧淡掉（远端没有常驻的龙魂）。

## 盘旋的几何（本机 / 远端共用）：c 人（身体中心），cf 朝向（水平），gy 脚下地面高度（-INF = 不知道）
## 三期 front：正面特写（InheritCine）下的那一套 —— cf 给「特写镜头往人看的方向」（= 人朝向的反方向），龙在人身后冲起、盘得低一点、龙吟时停在人身后上方冲着镜头
static func _intro_base(c: Vector3, cf: Vector3, gy: float, front := false) -> Dictionary:
	var f := _flat(cf)
	var right := f.cross(Vector3.UP).normalized()
	var high := gy < -1e8 or c.y - gy > 7.0
	var g := (c - Vector3.UP * 3.5) if high else Vector3(c.x, gy, c.z)
	g.x = c.x
	g.z = c.z
	var axis := g + f * (INTRO_F_AX if front else INTRO_FWD) + right * 0.8
	# 起点 = 盘旋圈上离人最近的那一点（角度按 right / f 这一对轴量）
	var to_p := Vector3(c.x - axis.x, 0.0, c.z - axis.z)
	var a0 := atan2(to_p.dot(f), to_p.dot(right)) + 0.7      # 离人最近那点再往右挪 40°：从人右前方冲出来、往左扫过人背后的画面（别正好盖住人）
	return {"c": c, "g": g, "f": f, "right": right, "axis": axis, "a0": a0, "high": high, "front": front,
		"h": INTRO_F_H if front else INTRO_H, "end_f": INTRO_F_BACK if front else 4.0, "end_up": INTRO_F_UP if front else 8.5}


## t 秒（0 … INTRO_ROAR）时龙头在哪
static func _intro_head(b: Dictionary, t: float) -> Vector3:
	var axis: Vector3 = b["axis"]
	var f: Vector3 = b["f"]
	var right: Vector3 = b["right"]
	if t <= INTRO_RISE:
		var u := clampf(t / INTRO_RISE, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 1.7)                   # 冲出来快、到顶慢下来
		var a := float(b["a0"]) - TAU * 1.5 * e            # 先往人左手边绕，从后面绕一圈半，停在轴的远侧（人正前方的高处）
		var r := lerpf(INTRO_R * 0.75, INTRO_R, smoothstep(0.0, 0.45, e))
		return axis + (right * cos(a) + f * sin(a)) * r + Vector3.UP * lerpf(-5.0, float(b.get("h", INTRO_H)), e)
	# 到顶回头：先往上一昂，再朝人这边探下来、停在人前上方（离地十来米、画面正中偏上），头冲着镜头 / 人 —— 龙吟就在这儿
	var top := _intro_head(b, INTRO_RISE)
	var c: Vector3 = b["c"]
	var tw := _flat(Vector3(c.x - top.x, 0.0, c.z - top.z), -f)
	var end := c + f * float(b.get("end_f", 4.0)) + Vector3.UP * float(b.get("end_up", 8.5))
	var v := clampf((t - INTRO_RISE) / (INTRO_ROAR - INTRO_RISE), 0.0, 1.0)
	var e := 1.0 - (1.0 - v) * (1.0 - v)
	return _bez3(top, top + Vector3.UP * 3.0 + tw * 0.5, end + Vector3.UP * 4.0 - tw * 2.5, end, e)


## 缩小俯冲（u 0 … 1）：从 p1 落到身侧的 a 点，最后一段顺着人面对的方向 fw 落进去（接上龙魂时头已经朝前）
static func _intro_dive(p1: Vector3, a: Vector3, fw: Vector3, u: float) -> Vector3:
	var e := u * u * (3.0 - 2.0 * u)
	return _bez3(p1, p1.lerp(a, 0.3) + Vector3.UP * 2.5, a - fw * 4.0 + Vector3.UP * 2.4, a, e)


## 巨龙冲出地面那一下（只画）：地里炸开、碎石、尘土、一圈龙色地面波动
static func _intro_fx_erupt(g: Vector3, high: bool) -> void:
	if high:
		QiFx.wave(g, 6.0, AZURE, 0.5, false, 0.035)
		return
	QiFx.wave(g + Vector3.UP * 0.2, 7.0, AZURE, 0.55, false, 0.045)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, 4.0, AZURE, 0.4, 0.03)
	HeroFx.block_ring(g, 3.2, ROCK, 8 if Vfx.lite else 14, 0.8, 2.0, 0.45)
	Vfx.dust(g, 10 if Vfx.lite else 20, 7.0, 1.8)
	Vfx.debris(g + Vector3.UP * 0.4, Vector3.UP, ROCK, 8 if Vfx.lite else 18, 12.0, 1.6)


## 龙吟（只画）：嘴冲着人这边一声 —— DragonFx.roar 的声浪一路砸到人脚下，地上一圈波动 + 石环（声浪落地错开一点）
static func _intro_fx_roar(mouth: Vector3, c: Vector3, gy: float, high: bool) -> void:
	# 冲着人这边、压到往下 18°（声浪从人头顶上方过去，别一路铺到镜头上：1.7 倍那版满屏黑黄大弧）；声浪落地另起一圈地面波动
	var fl := _flat(Vector3(c.x - mouth.x, 0.0, c.z - mouth.z))
	var d := (fl * cos(deg_to_rad(18.0)) - Vector3.UP * sin(deg_to_rad(18.0))).normalized()
	if _has(FX_PATH, "roar"):
		_callv(FX_PATH, "roar", [mouth, d, false, 0.55, true])      # 声浪圈只在龙头前几米（再大，镜头混回来时会从镜头上方扫过一大片黄白弧）
	else:
		_roar_fx(mouth, d, false, 1.0)
	CgFx.ring_warp(mouth + d * 1.5, d, 4.5, AZURE, 0.45, 0.03)
	Vfx.flash_light(mouth + d * 2.0, Color(0.55, 0.85, 1.0), 2.0, 14.0, 0.35)
	var g := Vector3(c.x, gy, c.z) if not high else c - Vector3.UP * 1.0
	DragonFx._later(0.16, func() -> void:
		QiFx.wave(g + Vector3.UP * 0.2, 11.0, AZURE, 0.6, false, 0.05)
		DragonFx._ground_ring(g, Color(0.75, 0.93, 1.0), 0.8, 9.0, 0.5)
		if not high:
			HeroFx.block_ring(g, 5.5, ROCK, 10 if Vfx.lite else 18, 0.6, 1.5, 0.35))


## 变身演出的架势还在（无敌、不出招）
func _intro_pose() -> bool:
	return not _intro.is_empty() and not bool(_intro.get("fast", false)) and float(_intro.get("t", 99.0)) < INTRO_ROAR


## 三期 §一 / §二（工作者 P）：传承登场演出的回调（def_dragon 的 cine_fx；InheritCine.play 在 fruit_layer.eat 里、on_fruit_begin 之后当场调）。
## cine = 正面特写节点（没演 = null：--no-inh-cine / 不是本机主角）。英雄觉醒中吃（§五 join，驭龙控制器已经建好）不放这一段 —— 龙由 dragon_rider 的 join 接
func intro_cine(cine: Node) -> void:
	if not _fruit_on() or (_rider != null and is_instance_valid(_rider)):
		return
	_intro_begin(cine)


## 本机：开演（intro_cine 调；cine 有特写机位 = 巨龙在人身后冲起、镜头归特写；没有 = 二期那套：龙在镜头前方的画面里、镜头自己拉远）
func _intro_begin(cine: Node = null) -> void:
	_intro_abort(false)
	var c := player.center()
	var front := cine != null and is_instance_valid(cine) and bool(cine.get("cam_ok"))
	_cine_wr = weakref(cine) if front else null
	var cf := player.cam.flat_forward() if player.cam != null else _flat(player.air._fwd())
	if front:
		cf = -(cine.get("front_dir") as Vector3)      # 特写镜头往人看的方向：龙在人身后（镜头那边看过去越过人的肩头）
	var gy := floor_y(c)
	var b := _intro_base(c, cf, gy, front)
	var s := _serp_new(INTRO_LEN, false, GHOST)
	_soul_t = 99.0
	_soul_p = Vector3.INF
	var lock := INTRO_ROAR + 0.05
	player.set_invuln(maxf(player.invuln_left(), lock))
	player.air._iframe = maxf(float(player.air._iframe), lock)
	HeroFx.send(player, FX_INTRO, c, cf, 1.0 if front else 0.0)
	if s == null:
		_soul_spawn(false)      # 模型工具不在：龙魂直接到位
		return
	if s.has_method("set_near_fade"):
		s.call("set_near_fade", 2.5, 6.0)
	var h0 := _intro_head(b, 0.0)
	if s.has_method("reset"):
		s.call("reset", h0, Vector3.UP)
	if s.has_method("set_alpha"):
		s.call("set_alpha", 0.0)
		s.call("fade", 1.0, 0.14, false)
	if s.has_method("flash"):
		s.call("flash", 0.35, 0.3)
	var tr: Variant = null
	if _has(FX_PATH, "charge_trail"):
		# 三期：正面特写里镜头离龙近，龙焰团压到一半（不然一团团蓝火糊在人脸上）
		tr = _callv(FX_PATH, "charge_trail", [s, false, 0.55, {"fire_s0": 0.78, "fire_k": 0.12 if front else 0.25, "ghost_k": 0.0, "warp": 0.012, "ring_warp": 0.5, "fire_life": 0.5, "fire_stick": 0.4}])
	_intro = {"t": 0.0, "s": s, "b": b, "gen": _gen, "roared": false, "fast": false, "trail": tr, "gy": gy}
	_intro_cam_own = false
	# 冲出地面：炸地（场景破坏）+ 碎石 + 震
	var eg := Vector3(h0.x, gy, h0.z) if not bool(b["high"]) else h0 + Vector3.UP * 4.0
	_intro_fx_erupt(eg, bool(b["high"]))
	if not bool(b["high"]):
		_wreck(eg + Vector3.UP * 0.2, 3.0, 1.2, Vector3.UP)
	player.cam.add_trauma(0.3)
	Sfx.play("quake", -4.0, 0.8)
	Sfx.play("rock_break", -6.0, 0.9)
	Sfx.play("whoosh_fist", -4.0, 0.45)


## 本机：每帧（_tick 里，化龙中）
func _intro_tick(dt: float) -> void:
	var sv: Variant = _intro.get("s")
	if sv == null or not is_instance_valid(sv) or int(_intro["gen"]) != _gen:
		_intro_abort(true)
		return
	var s := sv as Node3D
	var air := player.air
	var t := float(_intro["t"])
	if t < INTRO_ROAR and not bool(_intro["fast"]) and not (air.state == air.A.ATTACK and str(air.move_id) == "dr_eat"):
		# 架势被打断（闪现……）：剩下的两倍速收 —— 龙直接缩小飞回身侧
		_intro["fast"] = true
		t = maxf(t, INTRO_ROAR)
		player.set_invuln(0.0)      # 架势没了，演出的无敌也收掉（别拿它白打一套）
		air._iframe = minf(float(air._iframe), 0.15)
	t += dt * (2.0 if bool(_intro["fast"]) else 1.0)
	_intro["t"] = t
	var b: Dictionary = _intro["b"]
	var head := Vector3.ZERO
	if t < INTRO_ROAR:
		head = _intro_head(b, t)
		if not bool(_intro["roared"]) and t >= INTRO_RISE + 0.17:
			_intro["roared"] = true
			_intro_roar(s)
	else:
		if not _intro.has("p1"):
			_intro["p1"] = _head(s)
			var tr: Variant = _intro.get("trail")
			if is_instance_valid(tr) and tr is Node and (tr as Node).has_method("stop"):
				(tr as Node).call("stop")
			Sfx.play("whoosh_fist", -5.0, 0.8)
		var u := clampf((t - INTRO_ROAR) / (INTRO_T - INTRO_ROAR), 0.0, 1.0)
		head = _intro_dive(_intro["p1"], _soul_pos(), _soul_fwd(), u)
		s.set("length_m", lerpf(INTRO_LEN, SOUL_LEN, 1.0 - pow(1.0 - u, 2.4)))
		if u >= 1.0:
			_intro_cam(t)
			_intro_finish(s, head)
			return
	s.set_meta("curl_tag", "intro")
	s.set("untangle", false)      # 登场巨龙盘升、缩回身侧是故意盘成圈的
	s.call("drive", head, Vector3.UP)
	_intro_cam(t)


## 到顶那一声龙吟（本机：画面 + 震屏 + 人脚下的地面炸一圈）
func _intro_roar(s: Node3D) -> void:
	var hx: Transform3D = s.call("head_xf") if s.has_method("head_xf") else Transform3D(Basis.IDENTITY, _head(s))
	var c := player.center()
	var gy := float(_intro.get("gy", floor_y(c)))
	var high := bool((_intro["b"] as Dictionary)["high"])
	_intro_fx_roar(hx.origin, c, gy, high)
	var cam := player.cam
	cam.add_trauma(0.55)
	cam.fov_punch(-5.0)
	Sfx.play("boss_roar", 0.0, 0.72)
	Sfx.play("boss_roar", -6.0, 1.05)
	var gen := _gen
	var tw := player.create_tween()
	tw.tween_interval(0.16)
	tw.tween_callback(func() -> void:
		if gen != _gen or not is_instance_valid(player):
			return
		player.cam.add_trauma(0.35)
		player.cam.impact(0.22)
		Sfx.play("quake", -3.0, 0.9)
		if not high and alt() < 4.0:
			_wreck(Vector3(c.x, floor_y(c) + 0.2, c.z), 2.6, 0.9, Vector3.DOWN))


## 镜头：平滑拉远、微微上仰（不切）—— 0 … 0.35 秒混进来，INTRO_ROAR … INTRO_T 混回去；别人的演出镜头在用就不碰
func _intro_cam(t: float) -> void:
	var cam := player.cam
	if cam == null:
		return
	if bool((_intro.get("b", {}) as Dictionary).get("front", false)):
		_intro_focus(t)      # 三期：镜头归正面特写（InheritCine），这里只让它的视线往巨龙那边偏一点
		return
	if not _intro_cam_own and cam.cine_k > 0.001:
		return
	var k := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(INTRO_ROAR, INTRO_T, t))
	if bool(_intro.get("fast", false)) and t >= INTRO_ROAR:
		k = minf(k, float(_intro.get("k_last", k)))      # 打断后的收尾：只往回混
	_intro["k_last"] = k
	if k <= 0.001:
		if _intro_cam_own:
			cam.cine_k = 0.0
		_intro_cam_own = false
		return
	var b: Dictionary = _intro["b"]
	var f: Vector3 = b["f"]
	var eye: Vector3 = cam.get("_eye")
	var c := player.center()
	var e2 := eye - f * 6.0 + Vector3.UP * 1.2
	var gy := floor_y(e2)
	if gy > -1e8:
		e2.y = maxf(e2.y, gy + 1.2)
	var look := c + f * (INTRO_FWD * 0.55) + Vector3.UP * 7.5
	var fd := look - e2
	if fd.length_squared() < 1.0:
		return
	cam.cine_xf = Transform3D(Basis.looking_at(fd.normalized(), Vector3.UP), e2)
	cam.cine_fov = float(cam.get("_fov")) + 8.0
	cam.cine_k = k * INTRO_CAM
	_intro_cam_own = true


## 三期：正面特写里，特写的视线往巨龙的头偏一点（冲起来时少、龙吟时多、缩回去时收掉），镜头从正面看得到身后的龙
func _intro_focus(t: float) -> void:
	var cv: Variant = _cine_wr.get_ref() if _cine_wr != null else null
	if cv == null or not is_instance_valid(cv):
		return
	var cine := cv as Node
	var sv: Variant = _intro.get("s")
	if sv == null or not is_instance_valid(sv):
		cine.set("focus_k", 0.0)
		return
	var k := smoothstep(0.15, INTRO_RISE, t) * 0.6 + smoothstep(INTRO_RISE, INTRO_RISE + 0.2, t) * 0.3      # 特写那边最多挪 0.7 米（FOCUS_MAX）
	k *= 1.0 - smoothstep(INTRO_ROAR - 0.05, INTRO_ROAR + 0.2, t)
	cine.set("focus", _head(sv as Node3D))
	cine.set("focus_k", k)


## 演完：巨龙（已经缩成 SOUL_LEN）直接当龙魂用
func _intro_finish(s: Node3D, head: Vector3) -> void:
	_intro = {}
	_cine_wr = null
	if _intro_cam_own and player.cam != null:
		player.cam.cine_k = 0.0
	_intro_cam_own = false
	_soul_drop(0.0)
	_soul = s
	s.set("length_m", SOUL_LEN_AW if _look_aw() else SOUL_LEN)
	if s.has_method("set_look"):
		s.call("set_look", _look_aw(), GHOST)      # 三期：龙魂是灵体（半透明、边缘发光），配色跟觉醒走
	_soul_setup(s)
	_soul_p = head
	_soul_a = 1.0
	if s.has_method("set_alpha"):
		s.call("set_alpha", _soul_a * _soul_k)


## 收掉演出。to_soul：化龙还在（龙直接缩成龙魂到位）；false：化龙结束了（龙散掉）。镜头 0.25 秒滑回去
func _intro_abort(to_soul: bool) -> void:
	if _intro.is_empty():
		return
	var sv: Variant = _intro.get("s")
	var tr: Variant = _intro.get("trail")
	if is_instance_valid(tr) and tr is Node and (tr as Node).has_method("stop"):
		(tr as Node).call("stop")
	_intro = {}
	_cine_wr = null
	if _intro_cam_own and player != null and player.cam != null:
		var cam := player.cam
		var tw := cam.create_tween()
		tw.tween_property(cam, "cine_k", 0.0, 0.25)
	_intro_cam_own = false
	if is_instance_valid(sv) and sv is Node3D:
		var s := sv as Node3D
		if to_soul and _fruit_on():
			s.set("length_m", SOUL_LEN)
			_soul_drop(0.0)
			_soul = s
			_soul_setup(s)
			_soul_p = Vector3.INF      # 下一帧直接到位
		elif s.has_method("fade"):
			s.call("fade", 0.0, 0.3)
		else:
			s.queue_free()


## 远端（别人吃化龙）：同一条路径只画，最后缩到他身侧淡掉。三期 front（roll ≥ 1）：本机是正面特写那一套（龙在他身后冲起），灵体
static func _intro_remote(pos: Vector3, dir: Vector3, front := false) -> void:
	if not HeroFx.ok():
		return
	var gy := _floor_at(pos)
	var b := _intro_base(pos, dir, gy, front)
	var s := _serp_new(INTRO_LEN, false, GHOST)
	if s == null:
		return
	if s.has_method("set_near_fade"):
		s.call("set_near_fade", 2.5, 6.0)
	var f: Vector3 = b["f"]
	var right: Vector3 = b["right"]
	var a := pos - right * SOUL_SIDE - f * SOUL_BACK + Vector3.UP * SOUL_UP
	if front:
		a = pos + right * ORB_R * 0.8 + Vector3.UP * ORB_Y
	var h0 := _intro_head(b, 0.0)
	if s.has_method("reset"):
		s.call("reset", h0, Vector3.UP)
	if s.has_method("fade"):
		s.call("set_alpha", 0.0)
		s.call("fade", 1.0, 0.14, false)
	var high := bool(b["high"])
	_intro_fx_erupt(Vector3(h0.x, gy, h0.z) if not high else h0 + Vector3.UP * 4.0, high)
	var st := {"roared": false, "p1": Vector3.INF}
	var wr: WeakRef = weakref(s)
	var tw := s.create_tween()
	tw.tween_method(func(t: float) -> void:
		var sn := wr.get_ref() as Node3D
		if sn == null or not sn.is_inside_tree():
			return
		var hd := Vector3.ZERO
		if t < INTRO_ROAR:
			hd = _intro_head(b, t)
			if not bool(st["roared"]) and t >= INTRO_RISE + 0.17:
				st["roared"] = true
				var hx: Transform3D = sn.call("head_xf")
				_intro_fx_roar(hx.origin, pos, gy, high)
		else:
			if st["p1"] == Vector3.INF:
				st["p1"] = _head(sn)
			var u := clampf((t - INTRO_ROAR) / (INTRO_T - INTRO_ROAR), 0.0, 1.0)
			hd = _intro_dive(st["p1"], a, f, u)
			sn.set("length_m", lerpf(INTRO_LEN, SOUL_LEN, 1.0 - pow(1.0 - u, 2.4)))
		sn.set_meta("curl_tag", "intro_remote")
		sn.set("untangle", false)
		sn.call("drive", hd, Vector3.UP)
	, 0.0, INTRO_T, INTRO_T)
	tw.tween_callback(func() -> void:
		var sn := wr.get_ref() as Node3D
		if sn != null and sn.has_method("fade"):
			sn.call("fade", 0.0, 0.35))


func _tick(dt: float) -> void:
	_clock += dt
	_soul_t += dt
	if not _sl.is_empty():
		_sl_tick(dt)
	if not _gulp.is_empty() and _sl.is_empty() and not (_rider != null and is_instance_valid(_rider) and str(_rider.get("_act")) == "chomp"):
		gulp_release("lost")      # 三期 §五：叼着人、却既不在驭龙拔高也不在俯冲（被别的事收掉了）→ 放开
	if not _fruit_on():
		_bcam_release()
		return
	var full := bool(player.fruit.get("full_dragon"))
	if full:
		_buf_i = -1      # 神龙降世进行中：按下的技能键不记缓冲（砸完换回英雄 kit 前别补放一招）
	var air := player.air
	var in_eat := air.state == air.A.ATTACK and str(air.move_id) == "dr_eat"
	if not _burst_done and not in_eat:
		_eat_burst()     # 变身动作被闪现等打断、判定点没走到：龙角龙爪照样长出来（远端按网络位 64 本来就挂着）
	var breathing := air.state == air.A.ATTACK and _is_e_move(str(air.move_id))
	if _e_wait and _br.is_empty() and not breathing:
		# 三期 §三：E 起手被打断、还没开喷 —— 能量一点没花，起手时记上的冷却退回去（能量制只有喷光才进冷却）
		_e_wait = false
		if not _pool_spent(_pool_key(0, _e_aw)):
			if _e_aw:
				cds_aw[0] = 0.0
			else:
				cds[0] = 0.0
	# 吸气那段把人往上提一点：火流从高处往前下方喷到地上，在屏幕上是斜着穿过去的一道（不是正对镜头缩成一团）
	if _br_lift > 0.0:
		if breathing:
			var dy := minf(_br_lift, dt * 3.6)
			_br_lift -= dy
			player.global_position.y += dy
		else:
			_br_lift = 0.0
	if not _intro.is_empty():
		_intro_tick(dt)
	else:
		_bcam_tick(dt, breathing)
	_br_step(dt)
	if _br_idle_t >= 0.0:
		_br_idle_t -= dt
		if _br_idle_t < 0.0 and air.state == air.A.ATTACK and _is_e_move(str(air.move_id)) and _br.is_empty():
			air._to_idle()      # 停火后收招（招式表的 end 只是兜底）
	_soul_hide = move_toward(_soul_hide, 1.0 if _br_on else 0.0, dt * (7.0 if _br_on else 3.5))
	_orb_a = wrapf(_orb_a + dt * TAU / ORB_T, 0.0, TAU)      # 三期：龙魂绕身盘旋
	# 显隐：驭龙（soul_hidden）/ 神龙降世（full）时淡出；回来时直接在身侧
	var show := not soul_hidden and not full
	if show and _soul_k <= 0.001 and _soul != null and is_instance_valid(_soul):
		_soul_p = Vector3.INF
	_soul_k = move_toward(_soul_k, 1.0 if show else 0.0, dt / (0.25 if show else 0.3))
	# 三期：转到镜头和人之间 / 压在准星附近时淡一点（别挡人和准星）
	var sa := _soul_k * lerpf(1.0, ORB_CAM_A, _soul_cs) * (_soul_aim_k() if _soul_k > 0.5 else 1.0)
	if absf(_soul_a - sa) > 0.001:
		_soul_a = move_toward(_soul_a, sa, dt * (5.0 if sa < 0.05 or _soul_a < 0.05 else 3.0))
		if _soul != null and is_instance_valid(_soul) and _soul.has_method("set_alpha") and _intro.is_empty():
			_soul.call("set_alpha", _soul_a)
	if _intro.is_empty() and _soul != null and is_instance_valid(_soul):
		if _soul_a > 0.002:
			_soul_drive(dt)
		_soul.visible = _soul_a > 0.002
	if not _sum.is_empty():
		_sum_tick()
	_dsum_hold()      # 三期 §四：飞龙在场时 R 的冷却顶满
	if _primer != null and not is_instance_valid(_primer):
		_primer = null
	# 身周偶尔一圈很淡的地面波动（世界里、以人为中心）
	_wave_t -= dt
	if _wave_t <= 0.0 and player.st == Player.St.AIR and not full:
		_wave_t = 2.4
		QiFx.wave(player.center() - Vector3.UP * 0.7, 2.8, _col(), 1.1, false, 0.022)


## 喷火时镜头往右肩侧滑一点、稍抬高往前下看（不切镜头、不接管：0.22 秒滑过去、0.4 秒滑回来，抖动 / 视野冲击照旧叠在上面）。
## 火流从人身边斜着穿过画面、一路扫到地上，而不是正对镜头缩成一团
func _bcam_tick(dt: float, breathing: bool) -> void:
	var cam := player.cam
	if cam == null:
		return
	if not _bcam_own and cam.cine_k > 0.001:
		_bcam_k = 0.0
		return      # 别人的演出镜头（觉醒 / 终结技）在用：不碰
	_bcam_k = move_toward(_bcam_k, 1.0 if breathing else 0.0, dt / (0.22 if breathing else 0.4))
	if _bcam_k <= 0.0:
		_bcam_release()
		return
	var b: Basis = cam.view_basis()
	var eye: Vector3 = cam.get("_eye")
	var c := player.center()
	var reach := ABREATH_REACH if _br_aw else BREATH_REACH
	var end := c + _bdir * reach * 0.6
	if _br_node != null and is_instance_valid(_br_node):
		var ip: Variant = _br_node.get("impact_pos")
		if ip is Vector3 and (ip as Vector3) != Vector3.ZERO:
			end = ip
	# 复审：再抬高一点（1.3 → 2.1 米）、视线往火流落点那边多挪一点 —— 机位越高，落地后贴地往远处烧的那一路在画面上越长
	var e2 := eye + b.x * 2.8 + Vector3.UP * 2.1
	var look := c.lerp(end, 0.5)
	# 二期：PC 上喷火朝向就是鼠标转的镜头 —— 视线一半跟镜头自己的前方（不然鼠标一转，画面要等火流转过去才跟，手感发黏）；
	# 触屏的朝向是技能摇杆拖的，镜头不动：视线跟着火流走，拖到哪看到哪
	if not cam.touch_mode:
		look = look.lerp(c + (-b.z) * reach * 0.45, 0.5)
	var f := look - e2
	if f.length_squared() < 1.0:
		return
	cam.cine_xf = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), e2)
	cam.cine_fov = float(cam.get("_fov"))
	var e := _bcam_k * _bcam_k * (3.0 - 2.0 * _bcam_k)
	cam.cine_k = e * (0.7 if not cam.touch_mode else 0.85)
	_bcam_own = true


func _bcam_release() -> void:
	if _bcam_own and player != null and player.cam != null:
		player.cam.cine_k = 0.0
	_bcam_own = false
	_bcam_k = 0.0


# ---------- 觉醒（化龙中）----------

## 化龙中觉醒（kit_inherit.on_awaken 已清好冷却、转给英雄 kit）：一个技能都没觉醒 = 外形不变（开场也是英雄自己的觉醒招）；
## 有觉醒的技能 → 半龙外形 / 龙魂 / 爪尖焰转金赤、龙吟开场的演出藏掉择境门；R 觉醒了才预建神龙降世的那条实体金龙
func _layer_awaken() -> void:
	if not _fruit_on():
		return
	for pk: Variant in _pools.keys():
		if str(pk).ends_with("aw") or str(pk) == "m1":
			_pools.erase(pk)      # 三期 §三：觉醒版（焚天）/ 驭龙长按的能量每次觉醒都是满的（觉醒槽的冷却 kit_base 也清了）
	_aw_look = _look_aw()
	_primer_make()      # 二期 C：觉醒就驭龙（有没有技能觉醒都一样）—— 那条实体金龙在觉醒演出里先编好，驭龙 / 神龙降世直接拿来用
	_ride_start()
	if not _aw_look:
		return
	_callv(BODY_PATH, "set_half_aw", [player.hero, true])
	_hide_portal(2.6)
	if _wisp != null:
		_wisp_start(true)
	if _soul != null and is_instance_valid(_soul):
		_soul.set("length_m", SOUL_LEN_AW)
		if _soul.has_method("set_look"):
			_soul.call("set_look", true, GHOST)      # 三期：龙魂是灵体（配色跟觉醒走）
		if _soul.has_method("flash"):
			_soul.call("flash", 1.0, 0.4)


func _layer_awake_end() -> void:
	if _rider != null and is_instance_valid(_rider):
		_rider.call("finish")      # 驭龙：盘着缩回人形（还没变身就直接撤）
	_primer_drop()      # 觉醒收了还没放终结技：预热的那条金龙不留着
	if not _fruit_on() or not _aw_look:
		_aw_look = false
		return
	_aw_look = false
	_callv(BODY_PATH, "set_half_aw", [player.hero, false])
	if _wisp != null:
		_wisp_start(false)
	if _soul != null and is_instance_valid(_soul):
		_soul.set("length_m", SOUL_LEN)
		if _soul.has_method("set_look"):
			_soul.call("set_look", false, GHOST)


# ---------- 觉醒驭龙（2026-11-27 二期 C，工作者 B；控制器在 dragon_rider.gd）----------

## 驭龙中（变身 / 驭龙 / 缩回）：技能键归驭龙控制器
func _riding() -> bool:
	return _rider != null and is_instance_valid(_rider) and bool(_rider.call("wants_cast"))


## 化龙中觉醒：建驭龙控制器（先等开场演完，再让龙从身上长出来）。本机主角才驭龙（木偶 / AI 没有这个 kit）
func _ride_start() -> void:
	_ride_drop()
	if not _fruit_on() or player.dead:
		return
	var r: Node = DragonRider.new()
	r.set("player", player)
	r.set("kit", self)
	r.set("join", _join_ride)      # 三期 §五：英雄觉醒中化龙 —— 登场特写里龙就从身后升起，特写一收直接接驭龙
	player.add_child(r)
	_rider = r
	r.call("begin")


func _ride_drop() -> void:
	if _rider != null and is_instance_valid(_rider):
		_rider.call("drop")
	_rider = null


# ---------- 三期 §五（2026-11-30，工作者 G）：英雄觉醒中化龙 → 直接驭龙 ----------
## fruit_layer.eat：英雄觉醒中吃 → awake_join（on_fruit_begin 之前设）→ on_fruit_begin 走 _join_begin（不放巨龙缩成龙魂那段）→ on_awake_join
## （kit_inherit：觉醒槽清冷却 + _layer_awaken：预建金龙 + 驭龙控制器 join）。觉醒剩多久照旧：传承登场特写那一段 dragon_rider 把觉醒时间补回来
## （同英雄觉醒演出不算时长）。先化龙再觉醒照旧走 _layer_awaken，两种顺序最后都是驭龙中、化龙计时暂停、觉醒收了缩回半龙 + 龙魂。
var _join_ride := false


func on_awake_join() -> void:
	_join_ride = true
	super.on_awake_join()
	_join_ride = false
	awake_join = false


## 龙魂先建好藏着：驭龙收回来以后照常在身侧（和「先化龙再觉醒」一样）；变身动作照放（握拳挺胸那一下长出龙角龙爪）
func _join_begin() -> void:
	_soul_spawn(false)
	soul_hidden = true
	_soul_k = 0.0
	_soul_a = 0.0
	if _soul != null and is_instance_valid(_soul):
		if _soul.has_method("fade"):
			_soul.call("fade", 0.0, 0.0, false)
		_soul.visible = false
	stat["join"] = int(stat.get("join", 0)) + 1


## 化龙中觉醒的演出（AwakenCine 的低机位反打）正对着试剑台的择境门（紫色星空 + 方块，和金赤冲突）：演出那几秒藏掉
func _hide_portal(sec: float) -> void:
	var scene := get_tree().current_scene
	var pt: Variant = scene.get("hall_portal") if scene != null else null
	if not (pt is Node3D) or not is_instance_valid(pt):
		return
	AwakenCine.hide_node(pt as Node)      # 按计数藏（神龙降世的镜头也藏它：谁最后放手谁还回去）
	var tw := (pt as Node3D).create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(func() -> void:
		if is_instance_valid(pt):
			AwakenCine.show_node(pt as Node))


## 神龙降世的实体金龙先建好挂在人身上（透明度 0.004：抖动把像素全丢掉，但着色器 / 网格这会儿就在觉醒演出里编好、传好），
## 腾空时直接拿来用 —— 原来腾空那一帧现建，兼容渲染器上每次卡 50 ~ 70 毫秒
func _primer_make() -> void:
	if _primer != null and is_instance_valid(_primer):
		return
	var s: Variant = _callv(BODY_PATH, "make_serpent", [SL_LEN])
	if not (s is Node3D):
		return
	_primer = s as Node3D
	var par: Node = player.visual if player.visual != null else Vfx.root
	par.add_child(_primer)
	if _primer.has_method("set_saddle"):
		_primer.call("set_saddle", false)
	if _primer.has_method("set_look"):
		_primer.call("set_look", true, 0.0)
	var c := player.center()
	if _primer.has_method("reset"):
		_primer.call("reset", c + Vector3.UP * 0.3, Vector3.UP)
	if _primer.has_method("set_alpha"):
		_primer.call("set_alpha", 0.004)
	if _primer.has_method("mesh_node"):
		var mi: Variant = _primer.call("mesh_node")
		if mi is MeshInstance3D:
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # 先不投影（拿来用时 set_look 换回）


func _primer_drop() -> void:
	if _primer != null and is_instance_valid(_primer):
		_primer.queue_free()
	_primer = null


## 腾空时拿预热好的那条（挪到 Vfx.root 下、换回不透明）；没有就现建
func _primer_take() -> Node3D:
	var s: Node3D = null
	if _primer != null and is_instance_valid(_primer):
		s = _primer
		_primer = null
		var xf := s.global_transform
		s.get_parent().remove_child(s)
		Vfx.root.add_child(s)
		s.global_transform = xf
		if s.has_method("set_look"):
			s.call("set_look", true, 0.0)
		if s.has_method("set_alpha"):
			s.call("set_alpha", 1.0)
		return s
	return _serp_new(SL_LEN, true, 0.0)


# 转发给英雄 kit（不是龙招的 on_move_fx / on_proj / on_charge_release / on_parried）：kit_inherit.gd

# ---------- 招式画面 ----------

func _mouth() -> Vector3:
	return player.center() + Vector3.UP * 0.62 + player.air._fwd() * 0.35


## 龙招的画面标签（kit_inherit.on_move_fx 已把不是龙招的转给英雄 kit）。配色按这一招是不是觉醒版（招式表的 "aw"），
## 不按「是不是在觉醒中」：觉醒中放的没觉醒的槽照旧苍青
func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var air := player.air
	var c := player.center()
	var fwd: Vector3 = air._fwd()
	var aw := move_aw(id)
	var col := pal_col(aw)
	var cam := player.cam
	var hit := bool(data.get("hit", false))
	var pos: Vector3 = data.get("pos", c + fwd * 1.6)
	if phase == "start":
		match tag:
			"breath", "breath_aw":
				# 仰头一吸：气和火从四周往嘴里收
				var m := _mouth()
				_br_aw = tag == "breath_aw"      # _br_start_dir / 吸附按它挑瞄多远
				var bd := _br_start_dir()
				if _has(FX_PATH, "inhale"):
					_callv(FX_PATH, "inhale", [m, bd, tag == "breath_aw"])
				else:
					Vfx.cast_charge(m, Color.WHITE.lerp(col, 0.5), 0.24)
				HeroFx.send(player, FX_INHALE, m, bd, 1000.0 if tag == "breath_aw" else 0.0)
				QiFx.wave(c - Vector3.UP * 0.6, 4.5 if tag == "breath" else 6.5, col, 0.3, true, 0.035)
				Sfx.play("fist_charge", -6.0, 1.5)
				cam.push_in(0.06)
				if alt() < 4.0:
					_br_lift = 0.8 if tag == "breath" else 1.1      # 仰头一吸的同时往上一提：火流从高处斜着往前下方喷
			"breath2", "breath2_aw":
				# 三期 §三：能量没用完再按 E —— 很短的点火（嘴边一点火星 + 一声），不再仰头吸气
				_br_aw = tag == "breath2_aw"
				Vfx.cast_charge(_mouth(), Color.WHITE.lerp(col, 0.5), 0.08)
				Sfx.play("fist_charge", -9.0, 1.9)
			"claw", "aclaw":
				# 瞬身突进：原地留一道残影 + 冲刺线
				Vfx.body_ghost(player.visual, Color.WHITE.lerp(col, 0.3), 0.5, 0.24)
				Vfx.dash_start(c, fwd, col, 1.0 if tag == "claw" else 1.3)
				cam.kick_rush(0.35 if tag == "claw" else 0.5)
				Sfx.play("dodge", -4.0, 0.9)
			"aclaw_dn":
				Vfx.body_ghost(player.visual, Color.WHITE.lerp(col, 0.3), 0.45, 0.2)
				Sfx.play("whoosh_fist", -4.0, 0.8)
			"tail":
				# 龙尾虚影从身后的地里钻出来，绕身扫一圈（和判定点的 tail_sweep 同步）
				var g := _tail_center(c)
				_tail_serp(g, fwd, TAIL_R, false, 0.27)
				QiFx.wave(g + Vector3.UP * 0.3, 4.0, col, 0.28, true, 0.04)
				Sfx.play("fist_charge", -7.0, 1.2)
			"summon":
				_summon_begin()
			"vortex":
				QiFx.wave(c - Vector3.UP * 0.8, VORTEX_R, col, 0.3, true, 0.035)
				CgFx.ring_warp(c - Vector3.UP * 0.7, Vector3.UP, 4.0, col, 0.3, 0.03)
				Sfx.play("fist_charge", -3.0, 0.9)
			"shenlong":
				_shenlong_charge()
			"awk":
				# 觉醒演出的近景：不放 sky_ring（不测深度的横面片，横穿过人身上，人像是透明的），换贴地的细环
				var ga := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
				DragonFx._ground_ring(ga, Color(1.0, 0.9, 0.6), 0.5, 5.5, 0.45)
				QiFx.wave(c - Vector3.UP * 0.9, 7.0, GOLD, 0.3, true, 0.03)      # 觉醒演出的近景里：贴地、弱一点（叠在人身上会像半透明 / 重影）
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_burst()
		"claw", "claw_up", "aclaw", "aclaw_dn":
			stat["claw"] = int(stat["claw"]) + 1
			var big := tag.begins_with("a")
			var right := fwd.cross(Vector3.UP).normalized()
			var sw := Vector3.UP if tag == "claw_up" else (Vector3.DOWN if tag == "aclaw_dn" else (right * (1.0 if id != "dr_az2" else -1.0) + Vector3.DOWN * 0.75).normalized())
			var at := pos if hit else c + fwd * 1.6
			var sc := 1.0
			if big:
				sc = 1.35 if tag == "aclaw_dn" else 1.2
			elif tag == "claw_up":
				sc = 1.1
			_claw(at, fwd, sw, aw, sc, hit, tag == "aclaw_dn" or tag == "claw_up")
			HeroFx.send(player, FX_CLAW, at, fwd, sc + (1000.0 if aw else 0.0))
			var tg: Variant = data.get("target", null)
			if tag == "aclaw_dn":
				cam.slam(0.85)
				cam.fov_punch(9.0)
				cam.impact(0.32)
				var tp: Vector3 = Proj.aim_of(tg) if (tg != null and is_instance_valid(tg)) else at
				var g := Vector3(tp.x, floor_y(tp), tp.z)
				if tp.y - g.y < 7.0:
					# 下劈：人被砸进地里 —— 落点炸开（等他砸到地上那一下）
					var gen := _gen
					var t3 := player.create_tween()
					t3.tween_interval(clampf((tp.y - g.y) / 30.0, 0.04, 0.2))
					t3.tween_callback(func() -> void:
						if gen == _gen:
							_wreck(g + Vector3.UP * 0.2, 3.6, 1.4, Vector3.DOWN)
							QiFx.wave(g + Vector3.UP * 0.3, 6.5, col, 0.5, false, 0.05)
							HeroFx.block_ring(g, 3.2, ROCK, 8 if Vfx.lite else 12, 0.7, 1.6, 0.35)
							Sfx.play("quake", -4.0, 1.1))
			elif tag == "claw_up":
				cam.fov_punch(6.0)
				cam.impact(0.22)
				if hit and alt() < 3.0:
					var g2 := Vector3(at.x, floor_y(at), at.z)
					_wreck(g2 + Vector3.UP * 0.2, 2.2, 0.8, Vector3.UP)
			elif hit:
				cam.fov_punch(5.0 if not big else 7.0)
				if big:
					cam.impact(0.18)
		"tail":
			stat["tail"] = int(stat["tail"]) + 1
			_tail(c, fwd, TAIL_R, aw)
		"awk":
			_roar(_mouth(), fwd, true, 1.0, true)
			cam.push_in(0.25)
			cam.fov_punch(-6.0)
			if alt() < 4.0:
				_wreck(Vector3(c.x, floor_y(c), c.z), 3.2, 1.0)
				HeroFx.block_ring(Vector3(c.x, floor_y(c), c.z), 4.0, ROCK, 8 if Vfx.lite else 14, 0.6, 1.4, 0.3)


func _claw(pos: Vector3, fwd: Vector3, swing: Vector3, aw: bool, scale: float, hit: bool, heavy: bool) -> void:
	if not _has(FX_PATH, "claw"):
		_claw_fx(pos, fwd, swing, aw, scale)
	else:
		_callv(FX_PATH, "claw", [pos, fwd, swing, aw, scale])
	if hit:
		if _has(FX_PATH, "claw_hit"):
			_callv(FX_PATH, "claw_hit", [pos, fwd, aw, heavy])
		else:
			Vfx.space_ring(pos, 1.8 * scale, _pal_col(aw), 0.35, 0.05)
	Sfx.play("blade_cut", -4.0, 1.25 if not heavy else 0.85)
	if heavy:
		Sfx.play("punch_heavy", -6.0, 0.9)


## 三道平行爪痕（简易版：CgFx 刀光改色，DragonFx.claw 有了就不用这个）
static func _claw_fx(pos: Vector3, fwd: Vector3, swing: Vector3, aw: bool, scale: float) -> void:
	var col := _pal_col(aw)
	var side := swing.cross(fwd).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.UP
	for k in 3:
		CgFx.slash(pos - fwd * 1.0 + side * (float(k) - 1.0) * 0.38 * scale, fwd, swing, 1.6 * scale, 1, col, false, 0.22)
	Vfx.space_ring(pos, 1.4 * scale, col, 0.3, 0.04)


# ---------- 神龙摆尾 / 龙卷 ----------

## 摆尾贴地扫的圆心：离地不高 = 脚下地面；在高空 = 脚底下一点
func _tail_center(c: Vector3) -> Vector3:
	var gy := floor_y(c)
	if c.y - gy < 5.0:
		return Vector3(c.x, gy, c.z)
	return c - Vector3.UP * 0.9


## 龙尾虚影：从身后的地里钻出来（t_sweep 秒），绕身贴地扫一整圈（0.34 秒，方向 / 起点同 DragonFx.tail_sweep），再甩出去淡掉
static func _tail_serp(g: Vector3, fwd: Vector3, radius: float, aw: bool, t_sweep: float) -> void:
	var s := _serp_new(TAIL_LEN if not aw else TAIL_LEN * 1.4, aw, 0.3)
	if s == null:
		return
	var f := _flat(fwd)
	var ab := atan2(f.x, f.z) + PI
	var sweep := 0.34
	var out_t := 0.22
	var total := t_sweep + sweep + out_t
	var path := func(u: float) -> Vector3:
		var t := u * total
		var a := ab
		var r := 1.0
		var y := 0.55
		if t < t_sweep:
			var v := t / maxf(t_sweep, 0.01)
			a = ab - 1.7 * (1.0 - v)
			r = lerpf(0.9, 1.6, v)
			y = lerpf(-0.9, 0.9, v)
		elif t < t_sweep + sweep:
			var v2 := (t - t_sweep) / sweep
			a = ab + TAU * v2
			var e := clampf(v2 * 3.0, 0.0, 1.0)
			r = lerpf(1.6, radius * 0.72, 1.0 - (1.0 - e) * (1.0 - e))
			y = lerpf(0.9, 0.5, e)
		else:
			var v3 := (t - t_sweep - sweep) / out_t
			a = ab + TAU + v3 * 0.9
			r = radius * 0.72 + v3 * 3.0
			y = 0.5 + v3 * 2.2
		return g + Vector3(sin(a) * r, y, cos(a) * r)
	var a0 := ab - 1.7
	if s.has_method("reset"):
		s.call("reset", path.call(0.0), Vector3(cos(a0), 0.5, -sin(a0)))
	_run(s, path, total, 0.24)
	if _has(FX_PATH, "charge_trail"):
		_callv(FX_PATH, "charge_trail", [s, aw])


func _tail(c: Vector3, fwd: Vector3, radius: float, aw: bool) -> void:
	var low := alt() < 5.0
	var g := _tail_center(c)
	if _has(FX_PATH, "tail_sweep"):
		_callv(FX_PATH, "tail_sweep", [g, fwd, radius, aw, 360.0])
	else:
		_tail_fx(g, fwd, radius, aw)
	HeroFx.send(player, FX_TAIL, g, fwd, radius + (1000.0 if aw else 0.0))
	player.cam.add_trauma(0.38)
	player.cam.fov_punch(7.0)
	player.cam.impact(0.18)
	Sfx.play("whoosh_fist", -2.0, 0.6)
	Sfx.play("quake", -6.0, 1.2)
	if low:
		# 地上划一圈沟（一圈短沟拼成，跟着尾巴扫过去的方向一段段犁）
		var n := 6 if Vfx.lite else 8
		var f := _flat(fwd)
		var ab := atan2(f.x, f.z) + PI
		var gen := _gen
		for k in n:
			var a0 := ab + TAU * float(k) / float(n)
			var a1 := ab + TAU * float(k + 1) / float(n)
			var p0 := g + Vector3(sin(a0), 0.0, cos(a0)) * radius * 0.78
			var p1 := g + Vector3(sin(a1), 0.0, cos(a1)) * radius * 0.78
			var tw := player.create_tween()
			tw.tween_interval(0.32 * float(k) / float(n))
			tw.tween_callback(func() -> void:
				if gen == _gen:
					_plow(p0, p1, 1.2, 0.65))


static func _tail_fx(g: Vector3, fwd: Vector3, radius: float, aw: bool) -> void:
	var col := _pal_col(aw)
	for k in 3:
		var f := Basis(Vector3.UP, TAU * float(k) / 3.0) * fwd
		CgFx.slash(g + Vector3.UP * 0.5, f, f.cross(Vector3.UP).normalized(), radius * 0.9, 2, col, false, 0.32)
	QiFx.wave(g + Vector3.UP * 0.2, radius * 1.2, col, 0.55, false, 0.05)
	HeroFx.block_ring(g, radius * 0.75, ROCK, 10 if Vfx.lite else 16, 0.5, 1.3, 0.35)
	Vfx.dust(g, 10 if Vfx.lite else 18, 8.0, 1.6)


## 龙卷的龙魂：从外圈（6 米）绕身盘两圈越收越紧（吸），到点往上往外一甩冲天（炸）。
## 圆心往前挪 1.5 米、外圈 8.5 → 6 米：别从身后的镜头里穿过去
static func _vortex_serp(c: Vector3, fwd: Vector3) -> void:
	var s := _serp_new(VORTEX_LEN, true, 0.3)
	if s == null:
		return
	var f := _flat(fwd)
	var a0 := atan2(f.x, f.z)
	var feet := c + f * 1.5 - Vector3.UP * 0.9
	var up_t := 0.36
	var total := VORTEX_T + up_t
	var path := func(u: float) -> Vector3:
		var t := u * total
		var a := a0
		var r := 8.5
		var y := 0.0
		if t < VORTEX_T:
			var v := t / VORTEX_T
			a = a0 + 2.0 * TAU * v
			r = lerpf(6.0, 3.4, pow(v, 0.8))
			y = lerpf(-0.3, 1.6, v) + sin(v * TAU * 2.0) * 0.35
		else:
			var v2 := (t - VORTEX_T) / up_t
			a = a0 + 2.0 * TAU + v2 * 1.3
			r = 3.4 + v2 * 3.5
			y = 1.6 + v2 * v2 * 11.0
		return feet + Vector3(sin(a) * r, y, cos(a) * r)
	if s.has_method("reset"):
		s.call("reset", path.call(0.0), Vector3(cos(a0), 0.0, -sin(a0)))
	_run(s, path, total, 0.3)
	if _has(FX_PATH, "charge_trail"):
		_callv(FX_PATH, "charge_trail", [s, true, 0.5, {"fire_s0": 0.35}])


## 龙卷：神龙虚影绕身盘两圈（10 米），先吸两下（各 0.4）再一甩炸开（1.2）
func _vortex(at := Vector3.INF) -> void:
	stat["vortex"] = int(stat["vortex"]) + 1
	var c := player.center() if at == Vector3.INF else at      # 驭龙：绕着龙身盘（dragon_rider 给圆心）
	var fwd: Vector3 = player.air._fwd()
	var gen := _gen
	_vortex_serp(c, fwd)
	HeroFx.send(player, FX_VORTEX, c, fwd, 0.0)
	for k in 2:
		var t2 := player.create_tween()
		t2.tween_interval(0.12 + 0.36 * float(k))
		t2.tween_callback(_vortex_pull.bind(gen, c))
	var t3 := player.create_tween()
	t3.tween_interval(VORTEX_T)
	t3.tween_callback(_vortex_boom.bind(gen, c, fwd))
	Sfx.play("whoosh_fist", -3.0, 0.55)


func _vortex_pull(gen: int, c: Vector3) -> void:
	if gen != _gen or not is_instance_valid(player) or player.dead:
		return
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var dd := c - ec
		if dd.length() > VORTEX_R + Proj.body_r(e):
			continue
		var info := {"dmg": units(0.4), "kb": clampf(dd.length() * 1.6, 3.0, 14.0), "stun": 0.9, "heavy": false, "launch": "", "ranged": true, "dragon": true,
			"dir": dd.normalized() if dd.length_squared() > 0.01 else Vector3.UP, "contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
			Vfx.line_sparks(ec, dd.normalized(), Color.WHITE.lerp(GOLD, 0.4), 5 if Vfx.lite else 9, 12.0, 25.0, 0.3)
	stat["vortex_hits"] = int(stat["vortex_hits"]) + n
	QiFx.wave(c - Vector3.UP * 0.5, VORTEX_R, GOLD, 0.4, true, 0.05)
	player.cam.add_trauma(0.2)
	if n > 0:
		Combat.hitstop(0.03)
	Sfx.play("whoosh_fist", -6.0, 0.8)


func _vortex_boom(gen: int, c: Vector3, fwd: Vector3) -> void:
	if gen != _gen or not is_instance_valid(player) or player.dead:
		return
	var n := hit_area(c, VORTEX_R, {"dmg": units(1.2), "kb": 36.0, "stun": 1.1, "launch": "up", "heavy": true, "ranged": true, "dragon": true})
	stat["vortex_hits"] = int(stat["vortex_hits"]) + n
	var g := _tail_center(c)
	if _has(FX_PATH, "tail_sweep"):
		_callv(FX_PATH, "tail_sweep", [g, fwd, VORTEX_R, true, 360.0])
	_vortex_fx(c)
	HeroFx.send(player, FX_VORTEX, c, fwd, 1.0)
	player.cam.slam(0.9)
	player.cam.fov_punch(10.0)
	player.cam.impact(0.35)
	Combat.hitstop(0.09)
	Sfx.play("fist_boom", 0.0, 0.8)
	Sfx.play("quake", -3.0, 1.0)
	if c.y - floor_y(c) < 6.0:
		var gg := Vector3(c.x, floor_y(c), c.z)
		_wreck(gg + Vector3.UP * 0.2, 5.5, 1.4)
		# 一圈沟（尾巴甩出去的那一圈）
		var m := 6 if Vfx.lite else 10
		for k in m:
			var a0 := TAU * float(k) / float(m)
			var a1 := TAU * float(k + 1) / float(m)
			_plow(gg + Vector3(sin(a0), 0.0, cos(a0)) * 8.0, gg + Vector3(sin(a1), 0.0, cos(a1)) * 8.0, 1.5, 0.9)


## 2026-11-26 审查：气罩 1.0 → 0.3（原来涨到 11 米，把镜头整个罩住，最后一帧一面白墙）；镜头在龙卷圈里时立着的大扭曲换成贴地的一圈
## 2026-11-26 复审：气罩（QiFx.burst）去掉 —— 0.3 也还是一个 4 ~ 5 米的奶白玻璃罩 + 一圈硬白地环（用户不要白膜）
static func _vortex_fx(c: Vector3) -> void:
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(GOLD, 0.3), 3.0)
	var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null else null
	if cam != null and cam.global_position.distance_to(c) < VORTEX_R + 1.0:
		QiFx.wave(c - Vector3.UP * 0.8, VORTEX_R * 1.2, GOLD, 0.55, false, 0.04)
	else:
		CgFx.ring_warp(c, Vector3.UP, VORTEX_R, GOLD, 0.5, 0.05)
	if not _has(FX_PATH, "tail_sweep"):
		var g := c - Vector3.UP * 0.9
		HeroFx.block_ring(g, 4.0, ROCK, 10, 0.6, 1.8, 0.4)
		HeroFx.block_ring(g, 8.0, ROCK, 14 if not Vfx.lite else 8, 0.45, 1.2, 0.3)


func _roar(mouth: Vector3, fwd: Vector3, aw: bool, power: float, soft := false) -> void:
	if _has(FX_PATH, "roar"):
		_callv(FX_PATH, "roar", [mouth, fwd, aw, power, soft])
	else:
		_roar_fx(mouth, fwd, aw, power)
	HeroFx.send(player, FX_ROAR, mouth, fwd, power + (1000.0 if aw else 0.0))
	Sfx.play("boss_roar", -4.0, 1.15)


static func _roar_fx(mouth: Vector3, fwd: Vector3, aw: bool, power: float) -> void:
	var col := _pal_col(aw)
	for k in 3:
		CgFx.ring_warp(mouth + fwd * (1.5 + 2.2 * float(k)), fwd, (1.4 + 0.9 * float(k)) * power, col, 0.4 + 0.08 * float(k), 0.05)
	Vfx.shockwave(mouth, fwd, Color.WHITE.lerp(col, 0.4), 1.8 * power)
	QiFx.wave(mouth - Vector3.UP * 1.4, 4.0 * power, col, 0.5, false, 0.035)


# ---------- 飞行道具类：龙息 / 召龙 / 龙卷 / 神龙降世 ----------

func _layer_proj(kind: String, _move_id: String, t: Node3D) -> void:
	match kind:
		"breath":
			_breath(false)
		"breath_aw":
			_breath(true)
		"summon":
			_summon_fire(t)
		"vortex":
			_vortex()
		"shenlong":
			_shenlong(t)


## ---------- 可操控龙息（2026-11-27 化龙二期 B，接口写在 _tasks/fruit/DESIGN2.md「A/B 接口」）----------
## 人形 E：按下 → 招式 dr_e / dr_ae 吸气 0.25 秒（霸体）→ 判定点 on_proj("breath") → breath_begin(…) 开喷；按住一直喷、松手立刻停（最少 BR_MIN），
## 单次最长 = 火量（3 / 焚天 4 秒）；冷却从停火那一刻起算。朝向：触屏 = E 键变成技能摇杆，左右拖 = 相对出手方向 ±75°；
## PC = 镜头（鼠标）转到哪喷到哪 + A / D 微调；转速上限 120° / 秒；目标在火流 ±8° 内时轻微吸过去（不再强行锁目标）。
## 伤害每 0.2 秒沿当前火流判一次，一口的总伤害上限 = 1.5（焚天 2.4，units 已含觉醒倍率）按火量时长摊到每一跳。驭龙（工作者 B）直接调这套内核。

## 出手方向：人面对的方向（_cast 里 kit_move 已经朝向镜头前方），俯仰按镜头往下压一点（别喷到天上）
func _br_start_dir() -> Vector3:
	var yaw: float = player.air.face_yaw
	var p := _br_pitch_default()
	return ((Basis(Vector3.UP, yaw) * Vector3.FORWARD) * cos(p) + Vector3.UP * sin(p)).normalized()


## 没有吸附目标时的俯仰：镜头看的方向往下压一点（同一期）
func _br_pitch_default() -> float:
	var v := -(player.cam.look_basis().z).normalized()
	return atan2(clampf(v.y - 0.2, -0.55, 0.25), maxf(Vector2(v.x, v.z).length(), 0.3))


func _breath_dir() -> Vector3:
	return _bdir


## 火从哪出（每帧取 origin_fn；停火后留着最后一个位置给还在飞的火团）
func _br_origin() -> Vector3:
	if not _br.is_empty():
		var f: Callable = _br["origin"]
		if f.is_valid():
			var v: Variant = f.call()
			if v is Vector3:
				_br_last_o = v
	return _br_last_o


func breath_on() -> bool:
	return not _br.is_empty()


## 剩余火量 0 … 1（hud / 触屏外圈）。三期：按一整条能量算（这一口从剩下的能量接着喷：开喷时就不是满的）
func breath_fuel() -> float:
	if _br.is_empty():
		return 0.0
	var full := maxf(float(_br.get("full", _br["fuel"])), 0.01)
	return clampf((float(_br["fuel"]) - float(_br["t"])) / full, 0.0, 1.0)


# ---------- 三期 §三（工作者 P）：龙息能量池 ----------

static func _is_e_move(id: String) -> bool:
	return id == "dr_e" or id == "dr_ae" or id == "dr_e2" or id == "dr_ae2"


## 第 slot 槽（aw = 记在觉醒冷却上那一份）的能量池名
static func _pool_key(slot: int, aw: bool) -> String:
	return "e%d%s" % [slot, "aw" if aw else ""]


## 这一池用过一部分、还没喷光（再按 = 点火接着喷）
func _pool_partial(key: String) -> bool:
	var p: Dictionary = _pools.get(key, {})
	return not p.is_empty() and float(p["left"]) > 0.02 and float(p["left"]) < float(p["full"]) - 0.02


## 喷光了（等冷却）
func _pool_spent(key: String) -> bool:
	var p: Dictionary = _pools.get(key, {})
	return not p.is_empty() and float(p["left"]) <= 0.02


## 开喷时取池：没有就建满的；喷光了的（能开喷说明冷却已经转完）回满
func _pool_take(key: String, full: float) -> Dictionary:
	var p: Dictionary = _pools.get(key, {})
	if p.is_empty() or float(p["left"]) <= 0.02 or absf(float(p["full"]) - full) > 0.01:
		p = {"left": full, "full": full, "tick": BR_TICK * 0.5}
		_pools[key] = p
	return p


## 第 i 槽的能量 0 … 1（-1 = 这一槽不是能量制）：喷光了在冷却 = 0，冷却转完 = 1（下次开喷回满）；正在喷 = 实时
func skill_energy(i: int) -> float:
	if i != 0:
		return -1.0
	if not _br.is_empty() and int(_br.get("slot", -1)) == 0:
		return breath_fuel()
	var aw := _aw(0)
	var key := _pool_key(0, aw)
	if _pool_spent(key):
		return 1.0 if _cd_left(0, aw) <= 0.0 else 0.0
	var p: Dictionary = _pools.get(key, {})
	return 1.0 if p.is_empty() else clampf(float(p["left"]) / maxf(float(p["full"]), 0.01), 0.0, 1.0)


## 某一池的能量（驭龙长按龙息 "m1" 之类；没有这一池 = 1）
func breath_energy(key: String) -> float:
	var p: Dictionary = _pools.get(key, {})
	if not _br.is_empty() and str(_br.get("pool", "")) == key:
		return breath_fuel()
	return 1.0 if p.is_empty() else clampf(float(p["left"]) / maxf(float(p["full"]), 0.01), 0.0, 1.0)


## 所有能量回满（化龙开始 / 自检复位）
func breath_refill() -> void:
	_pools.clear()


func breath_dir() -> Vector3:
	return _bdir


## 触屏技能摇杆：x = 横向 -1（左）… 1（右），相对出手方向的 ±steer_max；吸气那 0.25 秒里拖的也记着
func breath_steer(x: float) -> void:
	_br_axis = clampf(x, -1.0, 1.0)
	_br_drag = true


## 松手：喷够 BR_MIN 就停（_br_step 里判），不够就喷满再停
func breath_release() -> void:
	if not _br.is_empty():
		_br["held"] = false


## 开喷（接口见文件头 / DESIGN2.md）。返回 false = 没喷起来（火口取不到 / 画面工具不在也照样判伤害）
func breath_begin(origin_fn: Callable, base_dir: Vector3, aw: bool, fuel := -1.0, opts := {}) -> bool:
	if not _br.is_empty():
		breath_end("stop")
	if not origin_fn.is_valid():
		return false
	var o: Variant = origin_fn.call()
	if not (o is Vector3):
		return false
	_br_last_o = o
	# 三期 §三：能量制 —— fuel = 一整条能量多长；这一口从池里剩下的接着喷（slot >= 0 的按槽记池，opts.pool 另给一池；都没有 = 老的一口一条）
	var full := fuel if fuel > 0.0 else (ABR_FUEL if aw else BR_FUEL)
	var slot0 := int(opts.get("slot", -1))
	var pk := str(opts.get("pool", ""))
	if pk == "" and slot0 >= 0 and slot0 < 4:
		pk = _pool_key(slot0, bool(opts.get("slot_aw", aw)))
	var tick0 := BR_TICK * 0.5
	var fu := full
	if pk != "":
		var pool := _pool_take(pk, full)
		fu = maxf(float(pool["left"]), 0.05)
		tick0 = clampf(float(pool["tick"]), 0.0, BR_TICK)
	if slot0 == 0:
		_e_wait = false
	var reach := float(opts.get("reach", ABREATH_REACH if aw else BREATH_REACH))
	var width := float(opts.get("width", ABREATH_W if aw else BREATH_W))
	var bd := base_dir.normalized() if base_dir.length_squared() > 1e-6 else player.air._fwd()
	var fl := _flat(bd, player.air._fwd())
	var yaw := atan2(-fl.x, -fl.z)
	var pitch := atan2(bd.y, maxf(Vector2(bd.x, bd.z).length(), 1e-4))
	_br_aw = aw
	_bdir = bd
	_bscar = Vector3.INF
	_br = {"origin": origin_fn, "aw": aw, "fuel": fu, "full": full, "pool": pk, "t": 0.0, "held": bool(opts.get("held", true)),
		"min": minf(float(opts.get("min", BR_MIN)), fu),
		"base": yaw, "yaw": yaw, "pitch": pitch, "want_fn": opts.get("want_fn", Callable()), "slot": int(opts.get("slot", -1)),
		"slot_aw": bool(opts.get("slot_aw", aw)), "moves": opts.get("move_ids", []), "face": bool(opts.get("face", false)),
		"cam": bool(opts.get("cam", false)), "ad": bool(opts.get("ad", true)), "ad_off": 0.0, "reach": reach, "width": width,
		"dmg": units(ABR_CAP if aw else BR_CAP) * float(opts.get("dmg_k", 1.0)) * BR_TICK / full, "tick": tick0, "n": 0, "hits": 0,
		"net": 0.2, "steer_max": float(opts.get("steer_max", BR_STEER)), "rate": float(opts.get("rate", BR_RATE)), "gen": _gen,
		"hold_action": str(opts.get("hold_action", "")), "ground": false}
	stat_br = {"t": 0.0, "fuel": fu, "full": full, "pool": pk, "aw": aw, "reason": "", "ticks": 0, "hits": 0, "yaw_lo": 0.0, "yaw_hi": 0.0,
		"dmg_tick": float(_br["dmg"]), "axis_lo": 0.0, "axis_hi": 0.0, "left": fu, "cd": false}
	var node: Node3D = null
	if _has(FX_PATH, "breath"):
		var nv: Variant = _callv(FX_PATH, "breath", [Callable(self, "_br_origin"), Callable(self, "_breath_dir"), aw, fu + 0.3, reach, width])
		if nv is Node3D:
			node = nv as Node3D
	_br_node = node
	_br_on = true
	if aw and node != null and node.has_signal("orb_burst"):
		node.connect("orb_burst", _on_orb.bind(_gen))
	_br_hold_cd()
	HeroFx.send(player, FX_BREATH, _br_last_o, bd, reach + (1000.0 if aw else 0.0))
	return true


## 停火：火流收掉、冷却从这一刻起算（slot >= 0）、远端收掉那道；人形 E 过 BR_RECOVER 收招（_tick）
func breath_end(reason := "stop") -> void:
	if _br.is_empty():
		return
	var st := _br
	_br = {}
	if _br_node != null and is_instance_valid(_br_node) and bool(_br_node.get("active")) and _br_node.has_method("stop"):
		_br_node.call("stop")
	var node := _br_node
	_br_node = null
	_br_on = false
	# 三期 §三：剩下的能量记回池里（判定节拍也接着数：分几口喷，总跳数 = 一整条的跳数）；喷光了才进冷却，松手 / 被打断都不进
	var pk := str(st.get("pool", ""))
	var spent := pk == ""
	var left := 0.0
	if pk != "":
		left = maxf(float(st["fuel"]) - float(st["t"]), 0.0)
		spent = reason == "empty" or left <= 0.02
		_pools[pk] = {"left": 0.0 if spent else left, "full": float(st.get("full", st["fuel"])), "tick": clampf(float(st["tick"]), 0.0, BR_TICK)}
	var slot := int(st["slot"])
	if slot >= 0 and slot < 4:
		var cdv := _cd_full(slot, bool(st["slot_aw"])) if spent else 0.0
		if bool(st["slot_aw"]):
			cds_aw[slot] = cdv
		else:
			cds[slot] = cdv
	stat_br["left"] = left
	stat_br["cd"] = spent and slot >= 0
	# 落点在地上：火流落地后贴地往前舔的那一路烧一道浅沟（焚天从人跟前一路犁到头）—— 只在正常停火时（被打断 / 化龙结束不犁）
	if (reason == "release" or reason == "empty") and bool(st["ground"]) and node != null and is_instance_valid(node) and float(st["t"]) > 0.25:
		var ip: Variant = node.get("impact_pos")
		if ip is Vector3 and (ip as Vector3) != Vector3.ZERO:
			var m := _br_last_o
			var d := _bdir
			var reach := float(st["reach"])
			var far := (ip as Vector3) + _flat(d) * maxf(reach - m.distance_to(ip), 2.0)
			if bool(st["aw"]):
				_plow(m + d * 4.0, ip, 2.2, 1.1, 5.0)
				_plow(ip, far, 2.0, 0.95, 5.0)
			else:
				_plow(ip, far, 1.3, 0.45, 5.0)
	stat_br["t"] = float(st["t"])
	stat_br["reason"] = reason
	stat_br["ticks"] = int(st["n"])
	stat_br["hits"] = int(st["hits"])
	stat_br["dir"] = _bdir
	HeroFx.send(player, FX_BR_STOP, _br_last_o, _bdir, 0.0)
	if not (st["moves"] as Array).is_empty() and reason != "cut" and reason != "end":
		_br_idle_t = BR_RECOVER
	if reason == "release" or reason == "empty":
		Sfx.play("whoosh_fist", -10.0, 0.7)
	breath_stopped.emit(reason)


## 一期的老名字（on_fruit_end 等处调）：化龙结束 / 被打断 → 收火
func _breath_stop(_cancel := true) -> void:
	breath_end("end")


## 喷的期间冷却顶满（停火那一刻才开始转）
func _br_hold_cd() -> void:
	var slot := int(_br.get("slot", -1))
	if slot < 0 or slot >= 4:
		return
	if bool(_br["slot_aw"]):
		cds_aw[slot] = _cd_full(slot, true)
	else:
		cds[slot] = _cd_full(slot, false)


## 每帧（_tick）：打断 / 松手 / 火量 → 朝向 → 判定 → 联机
func _br_step(dt: float) -> void:
	if _br.is_empty():
		return
	if int(_br["gen"]) != _gen or player.dead:
		breath_end("cut")
		return
	var air := player.air
	var mv: Array = _br["moves"]
	if not mv.is_empty() and (air.state != air.A.ATTACK or not mv.has(str(air.move_id))):
		breath_end("cut")      # 被闪现 / 挨打 / 别的招打断（霸体扛得住的不算）
		return
	var cdt := Combat.cdt(dt)      # 顿帧那几帧（战斗时钟停着）不耗火量、不转
	_br["t"] = float(_br["t"]) + cdt
	var t := float(_br["t"])
	var ha := str(_br["hold_action"])
	if ha != "" and bool(_br["held"]) and not Input.is_action_pressed(ha):
		_br["held"] = false      # 松开的事件丢了（切窗口 / 触屏抬指被吞）：按 Input 的现状补上
	if not bool(_br["held"]) and t >= float(_br["min"]):
		breath_end("release")
		return
	if t >= float(_br["fuel"]):
		breath_end("empty")
		return
	_br_aim(cdt)
	_br_hold_cd()
	_br["tick"] = float(_br["tick"]) - cdt
	if float(_br["tick"]) <= 0.0:
		_br["tick"] = float(_br["tick"]) + BR_TICK
		_br_hit()
		if _br.is_empty():
			return
	_br["net"] = float(_br["net"]) - dt
	if float(_br["net"]) <= 0.0:
		_br["net"] = 0.2
		HeroFx.send(player, FX_BR_STEER, _br_last_o, _bdir, 0.0)
	if bool(_br["cam"]) and player.cam != null and not player.cam.touch_mode:
		player.cam.duel_hold(0.15)      # PC：喷火时锁定镜头别自己转回目标 —— 鼠标转的才算朝向（自动锁定不替玩家瞄）
	stat_br["t"] = t
	stat_br["axis_lo"] = minf(float(stat_br["axis_lo"]), _br_axis)
	stat_br["axis_hi"] = maxf(float(stat_br["axis_hi"]), _br_axis)


## 朝向：想朝哪（want_fn / 触屏摇杆 / 镜头 + A D）→ 夹在出手方向 ±steer_max 里 → ±8° 吸附 → 转速上限
func _br_aim(dt: float) -> void:
	var base := float(_br["base"])
	var sm := float(_br["steer_max"])
	var want_yaw := float(_br["yaw"])
	var want_pitch := float(_br["pitch"])
	var wf: Callable = _br["want_fn"]
	var cam := player.cam
	var got := false
	if wf.is_valid():
		var d: Variant = wf.call()
		if d is Vector3 and (d as Vector3).length_squared() > 1e-6:
			var dv := (d as Vector3).normalized()
			if Vector2(dv.x, dv.z).length_squared() > 1e-4:
				want_yaw = atan2(-dv.x, -dv.z)
			want_pitch = atan2(dv.y, maxf(Vector2(dv.x, dv.z).length(), 1e-4))
			got = true
	if not got:
		if _br_drag or (cam != null and cam.touch_mode):
			want_yaw = base - _br_axis * sm      # 摇杆往右拖 = 往右转（yaw 往右是减）
		elif cam != null:
			var ad := Input.get_axis("move_left", "move_right") if bool(_br["ad"]) else 0.0
			_br["ad_off"] = clampf(float(_br["ad_off"]) - ad * BR_AD * dt, -sm, sm)
			want_yaw = cam.yaw + float(_br["ad_off"])
		want_pitch = _br_pitch_default()
	want_yaw = base + clampf(wrapf(want_yaw - base, -PI, PI), -sm, sm)
	var asg: Variant = _br_assist(float(_br["yaw"]))
	if asg is Vector2:
		var av := asg as Vector2
		var pull := clampf(wrapf(av.x - want_yaw, -PI, PI), -BR_ASSIST, BR_ASSIST)
		if absf(wrapf(av.x - want_yaw, -PI, PI)) <= BR_ASSIST * 1.5:
			want_yaw += pull * 0.5
			want_pitch = av.y
	var cur := float(_br["yaw"])
	var mx := float(_br["rate"]) * dt
	cur += clampf(wrapf(want_yaw - cur, -PI, PI), -mx, mx)
	_br["yaw"] = cur
	var pc := move_toward(float(_br["pitch"]), want_pitch, BR_PITCH_RATE * dt)
	_br["pitch"] = pc
	_bdir = ((Basis(Vector3.UP, cur) * Vector3.FORWARD) * cos(pc) + Vector3.UP * sin(pc)).normalized()
	var rel := wrapf(cur - base, -PI, PI)
	stat_br["yaw_lo"] = minf(float(stat_br["yaw_lo"]), rel)
	stat_br["yaw_hi"] = maxf(float(stat_br["yaw_hi"]), rel)
	if bool(_br["face"]):
		player.air.face_yaw = cur
		player.air.has_face = true


## 吸附：火流 ±8° 内最近的目标 → Vector2(它的 yaw, 穿过他落到他身后地上的俯仰)；没有 → null
func _br_assist(yaw: float) -> Variant:
	var m := _br_last_o
	var reach := float(_br["reach"])
	var best := BR_ASSIST
	var out: Variant = null
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var tc := Proj.aim_of(e)
		var d := tc - m
		var hd := Vector2(d.x, d.z).length()
		if hd < 1.0 or hd > reach + 3.0:
			continue
		var ty := atan2(-d.x, -d.z)
		var da := absf(wrapf(ty - yaw, -PI, PI))
		if da > best:
			continue
		best = da
		var pt := atan2(d.y, hd)
		var gy := floor_y(tc)
		# 2026-12-03 PvP 实测（_tasks/inherit/hualong/pvp_report.md 问题 1 / 9）：对着悬空的人（身子中心离地 AIR_AIM_H 以上）瞄他的身子 ——
		# 原来一律「穿过他落到他身后的地上」，同高悬空 12 米外火流到他那儿已经低 2~3 米，6 / 6 打空；驭龙的焚天也被这一条压低，同一站位 0.81~2.64 乱跳
		if tc.y - gy > AIR_AIM_H:
			out = Vector2(ty, pt - deg_to_rad(1.5))
			continue
		# 俯仰同一期：火流穿过他、落到他身后的地上再往前舔（比瞄身子最多低 12°、高 7° / 焚天 10°）
		var aim_d := (hd + 8.0) if not _br_aw else maxf(hd + 4.0, ABREATH_REACH * 0.7)
		var pg := atan2(gy - m.y, aim_d)
		out = Vector2(ty, clampf(pg, pt - deg_to_rad(12.0), pt + deg_to_rad(10.0 if _br_aw else 7.0)))
	return out


## 一跳：沿当前火流判一次（火流落地 = 只判到落点）、落点一路烧浅沟
func _br_hit() -> void:
	var node: Node3D = _br_node if (_br_node != null and is_instance_valid(_br_node)) else null
	var aw := bool(_br["aw"])
	var reach := float(_br["reach"])
	var width := float(_br["width"])
	var m := _br_last_o
	var d := _bdir
	var length := reach
	var ip := m + d * reach
	var on_ground := false
	if node != null:
		var v: Variant = node.get("impact_pos")
		if v is Vector3 and (v as Vector3) != Vector3.ZERO:
			ip = v
			on_ground = bool(node.get("impact_ground"))
			if on_ground:
				length = minf(reach, m.distance_to(ip) + 1.0)
	_br["ground"] = on_ground
	var info := {"dmg": float(_br["dmg"]), "kb": 4.0 if aw else 3.0, "stun": 0.5, "heavy": false, "ranged": true, "dragon": true}
	var hits := _br_line_hit(m, d, length, width, info)
	_br["n"] = int(_br["n"]) + 1
	_br["hits"] = int(_br["hits"]) + hits
	stat["breath_hits"] = int(stat["breath_hits"]) + hits
	var col := _pal_col(aw)
	if node == null:
		# 简易画面（DragonFx.breath 没有时）：沿线几团火
		for j in (2 if Vfx.lite else 3):
			Vfx.fire_explode(m + d * reach * (float(j) + 0.7) / 3.2, d, aw and j == 2)
	player.cam.add_trauma(0.05 if not aw else 0.08)
	# 落点在地上：一路烧出浅沟（这一跳和上一跳的落点连起来犁一道浅的；挪得不远就隔一跳烧一个小坑）
	var gy := floor_y(ip)
	if on_ground or ip.y - gy < 2.5:
		var g := Vector3(ip.x, gy + 0.2, ip.z)
		if _bscar != Vector3.INF and _bscar.distance_to(g) > 1.4 and _bscar.distance_to(g) < 12.0:
			_plow(_bscar, g, 1.5 if not aw else 2.1, 0.55 if not aw else 0.85)
			_bscar = g
		elif _bscar == Vector3.INF or int(_br["n"]) % 3 == 0:
			_wreck(g, 1.7 if not aw else 2.4, 0.55 if not aw else 0.9, d)
			_bscar = g
	if hits > 0:
		Combat.hitstop(0.015)
		Vfx.space_ring(m + d * minf(length * 0.5, 8.0), 1.6, col, 0.3, 0.03)


## 2026-12-03 PvP 实测（pvp_report.md 问题 5）：一口火里，真人（别的玩家的木偶 / 擂台 AI 陪练）只有第一跳给硬直，之后每跳只扣血不打断（chip）——
## 原来每 0.2 秒一跳、每跳硬直 0.5 秒，烧上就连续动不了 2.0 ~ 3.7 秒，横移走不出火。野怪 / 木桩照旧每跳硬直（刷怪手感不变）。
## 几何同 kit_base.hit_line（这里要按人换 info，hit_line 只回个数）
func _br_line_hit(from: Vector3, dir: Vector3, length: float, width: float, info: Dictionary) -> int:
	var n := 0
	var d := dir.normalized()
	var seen: Dictionary = _br.get("stunned", {})
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var along := (ec - from).dot(d)
		if along < -1.0 or along > length + Proj.body_r(e):
			continue
		if ((ec - from) - d * along).length() > width + Proj.body_r(e):
			continue
		var one := info.duplicate()
		one["dir"] = d
		one["contact"] = ec - d * minf(Proj.body_r(e), 0.8)
		var pvp := bool(player.air._pvp(e)) or e.has_meta("inh_pvp_cap")
		var id := e.get_instance_id()
		if pvp and seen.has(id):
			one["chip"] = true
			one["stun"] = 0.0
			one["pstun"] = 0.0
			one["kb"] = 0.0
		if _hit_one(e, one) >= 0:
			n += 1
			if pvp and not seen.has(id):
				seen[id] = true
				stat["br_chip_first"] = int(stat.get("br_chip_first", 0)) + 1
			elif pvp:
				stat["br_chip"] = int(stat.get("br_chip", 0)) + 1
	if not _br.is_empty():
		_br["stunned"] = seen
	return n


## 龙息开喷（招式 dr_e / dr_ae 的判定点）：人形 E 的那一口
func _breath(aw: bool) -> void:
	stat["breath"] = int(stat["breath"]) + 1
	var base := _br_start_dir()
	var ok := breath_begin(Callable(self, "_mouth"), base, aw, -1.0, {"slot": 0, "slot_aw": _e_aw, "move_ids": ["dr_e", "dr_ae", "dr_e2", "dr_ae2"],
		"face": true, "cam": true, "held": _e_down, "hold_action": str(Player.SKILL_ACTIONS[0]) if _e_input else ""})
	if not ok:
		return
	var cam := player.cam
	cam.fov_punch(4.0 if not aw else 6.5)
	cam.kick_rush(0.25 if not aw else 0.4)
	cam.add_trauma(0.18 if not aw else 0.28)
	Sfx.play("whoosh_fist", -2.0, 0.5)
	Sfx.play("fist_boom", -9.0, 0.6)


## 焚天：火流里的火球在落点炸开 —— 连环炸（只炸场景 + 镜头；伤害按火流的跳数算）
func _on_orb(pos: Vector3, gen: int) -> void:
	if gen != _gen or not is_instance_valid(player):
		return
	_wreck(pos, 2.6, 1.0, _bdir)
	player.cam.add_trauma(0.12)
	Sfx.play("fist_boom", -8.0, randf_range(0.85, 1.1))


## 召龙的龙魂（联机两边共用的画面）：从人左前方 3 ~ 4 米的地里钻出来（SUM_EMERGE 秒），竖着往上窜一截、回头往前下方扎，
## 再往 d 冲 SUMMON_LEN 米（中段往上拱 3 米多再扎下去：从身后的镜头看是一道起伏的侧影，不是正对镜头缩成一截），冲过头淡掉。
## 2026-11-26 审查：原来从人右后方、紧挨镜头的地方钻出来，又一路正对镜头往远处冲，被自己的火团和白圈挡掉
static func _summon_fx(c: Vector3, d: Vector3, aw: bool) -> Node3D:
	var s := _serp_new(SUMMON_BODY, aw, 0.35)
	if s == null:
		return null
	var df := _flat(d)
	var side := df.cross(Vector3.UP).normalized()
	var gy0 := _floor_at(c + df * 3.0 - side * 3.4)
	var sink := clampf(c.y - (gy0 if gy0 > -1e8 else c.y - 1.0) + 1.6, 1.6, 4.0)
	var p0 := c - side * 3.4 + df * 3.0 - Vector3.UP * sink
	var q := c - side * 3.9 + df * 2.4 + Vector3.UP * 5.4
	var p1 := c - side * 1.4 + df * 4.6 + Vector3.UP * 1.4
	var end := c + d * SUMMON_LEN
	var arc := p1.lerp(end, 0.45) + Vector3.UP * 7.0
	var over := 0.22
	var total := SUM_EMERGE + SUM_CHARGE + over
	var path := func(u: float) -> Vector3:
		var t := u * total
		if t < SUM_EMERGE:
			var v := t / SUM_EMERGE
			return _bez2(p0, q, p1, 1.0 - (1.0 - v) * (1.0 - v) * (1.0 - 0.4 * v))
		var w := (t - SUM_EMERGE) / SUM_CHARGE
		var we := w * (0.55 + 0.45 * w) if w <= 1.0 else 1.0 + (w - 1.0) * 1.45
		var base := _bez2(p1, arc, end, minf(we, 1.0))
		if we > 1.0:
			base = end + (end - arc).normalized() * (we - 1.0) * SUMMON_LEN * 0.6
		var wv := clampf(w, 0.0, 1.0)
		return base + side * sin(wv * PI * 2.0) * 0.9 * (1.0 - 0.6 * wv)
	if s.has_method("reset"):
		s.call("reset", p0, Vector3.UP)
	_run(s, path, total, 0.3)
	if _has(FX_PATH, "charge_trail"):
		_callv(FX_PATH, "charge_trail", [s, aw, 0.3, {"fire_s0": 0.62}])
	# 钻出来的地方：一圈往外的波动 + 碎石
	var gy := _floor_at(p0)
	var gp := Vector3(p0.x, gy if gy > -1e8 else c.y - 0.9, p0.z)
	if c.y - gp.y < 6.0:
		QiFx.wave(gp + Vector3.UP * 0.2, 4.5, _pal_col(aw), 0.45, false, 0.04)
		HeroFx.block_ring(gp, 1.8, ROCK, 6 if Vfx.lite else 10, 0.45, 1.1, 0.3)
		Vfx.dust(gp, 6 if Vfx.lite else 12, 5.0, 1.2)
	return s


## 召龙起手（招式开始）：身后聚一团龙气（2026-11-30 三期 §四：龙在出手那一下才从身后窜出，见 _summon_fire）
func _summon_begin() -> void:
	var c := player.center()
	var d := player.air._fwd()
	var cam := player.cam
	cam.push_in(0.06)
	Vfx.cast_charge(c - _flat(d) * 1.0 + Vector3.UP * 0.6, Color.WHITE.lerp(AZURE, 0.4), 0.32)
	QiFx.wave(c - _flat(d) * 1.5 - Vector3.UP * 0.6, 4.0, AZURE, 0.34, true, 0.04)
	Sfx.play("fist_charge", -4.0, 1.0)
	Sfx.play("portal", -10.0, 1.3)


## 召龙出手（推掌那一下）—— 2026-11-30 化龙三期 §四（工作者 S）：身后窜出一条 15 米的灵体大龙，飞出去在身边 35 米里自己找目标打
## dur = 6 + 0.3 × (熟练 Lv − 1) 秒，到点飞回来化进龙魂（scripts/heroes/dragon_summon.gd）。它在场的时候 R 的冷却顶满（回来后才转）
func _summon_fire(_t: Node3D) -> void:
	_sum = {}
	if _dsum != null and is_instance_valid(_dsum) and bool(_dsum.call("alive_or_coming")):
		return      # 已经有一条在外面（在场时 R 冷却顶满，只有排在缓冲里的那一下会走到这里）：不再召第二条
	stat["summon"] = int(stat["summon"]) + 1
	var mlv := int(player.fruit.get("lv")) if player.fruit != null else 1
	_dsum = DragonSummon.spawn(player, self, mlv, _look_aw())
	var cam := player.cam
	cam.fov_punch(5.0)
	cam.add_trauma(0.22)
	Sfx.play("ult", -6.0, 1.1)
	Sfx.play("boss_roar", -9.0, 1.4)


## 飞龙在场：R 的冷却顶满（回来 / 被打散后才开始转）
func _dsum_hold() -> void:
	if _dsum == null:
		return
	if not is_instance_valid(_dsum) or not bool(_dsum.call("alive_or_coming")):
		_dsum = null
		return
	cds[3] = maxf(cds[3], _cd_full(3, false))


## 现在召着的飞龙（自检 / 界面用；没有 = null）
func summon_node() -> Node3D:
	return _dsum if _dsum != null and is_instance_valid(_dsum) else null


## 龙魂冲锋中：龙头冲到哪，判到哪（贯穿：每个人只挨一下）；贴地的那一段一路犁沟
func _sum_tick() -> void:
	var sv: Variant = _sum.get("s")
	var age := (Time.get_ticks_msec() - int(_sum["t0"])) * 0.001
	if int(_sum["gen"]) != _gen or age > SUM_EMERGE + SUM_CHARGE + 0.6 or sv == null or not is_instance_valid(sv):
		if bool(_sum.get("armed", false)):
			stat["summon_hits"] = int(stat["summon_hits"]) + (_sum["done"] as Array).size()
		_sum = {}
		return
	if not bool(_sum["armed"]):
		return
	var s := sv as Node3D
	var c: Vector3 = _sum["c"]
	var d: Vector3 = _sum["d"]
	var h := _head(s)
	var along := clampf((h - c).dot(d) + 1.0, 0.0, SUMMON_LEN + 2.0)
	var done: Array = _sum["done"]
	var n0 := done.size()
	_line_once(c, d, along, SUMMON_W, {"dmg": units(SUMMON_DMG), "kb": 34.0, "stun": 1.0, "launch": "fwd", "heavy": true, "ranged": true, "dragon": true}, done)
	if done.size() > n0:
		player.cam.add_trauma(0.22)
		player.cam.impact(0.15)
	# 犁沟：每走 6 米犁一段（龙头离地不高的那段）
	var gy := floor_y(h)
	var gp := Vector3(h.x, gy, h.z)
	var pg: Vector3 = _sum["pg"]
	if pg == Vector3.INF:
		if along > 3.0:
			_sum["pg"] = gp
	elif pg.distance_to(gp) >= 6.0:
		if h.y - gy < 4.5:
			_plow(pg, gp, 2.6, 1.15)
		_sum["pg"] = gp


## 一条线上还没挨过这一下的都挨一下（贯穿：done 记着打过谁）
func _line_once(from: Vector3, dir: Vector3, length: float, width: float, info: Dictionary, done: Array) -> void:
	var d := dir.normalized()
	for e in Proj.targets(player.get_tree()):
		if done.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var along := (ec - from).dot(d)
		if along < -1.0 or along > length + Proj.body_r(e):
			continue
		if ((ec - from) - d * along).length() > width + Proj.body_r(e):
			continue
		var one := info.duplicate()
		one["dir"] = d
		one["contact"] = ec - d * minf(Proj.body_r(e), 0.8)
		done.append(e)
		if _hit_one(e, one) >= 0:
			Vfx.space_ring(one["contact"], 1.8, AZURE, 0.3, 0.04)      # 只有召龙（R 普通版）用：觉醒中放的也是苍青
			if _has(FX_PATH, "claw_hit"):
				_callv(FX_PATH, "claw_hit", [one["contact"], d, false, false])
			Combat.hitstop(0.05)


# ---------- 神龙降世（觉醒 R 终结）----------

## 起手（擎爪蓄势）：金色往身上收 + 终结技镜头开始（蓄势那段）
func _shenlong_charge() -> void:
	var c := player.center()
	# 蓄势的近景（镜头就在 4 米外）：原来的 sky_ring 是不测深度的面片，横穿过人身上（人像是透明的）—— 换成贴地的两圈细环（镜头就在 4 米外）：空间波动都压在脚下的地面上、强度低（原来 0.06 的两层叠在人身上，人像半透明 / 重影）
	var g := Vector3(c.x, maxf(floor_y(c), c.y - 3.0), c.z)
	QiFx.wave(g + Vector3.UP * 0.15, 9.0, GOLD, 0.4, true, 0.03)
	CgFx.ring_warp(g + Vector3.UP * 0.2, Vector3.UP, 5.0, GOLD, 0.4, 0.025)
	DragonFx._ground_ring(g, Color(1.0, 0.9, 0.6), 0.6, 6.5, 0.45)
	DragonFx._ground_ring(g, GOLD, 0.4, 4.5, 0.55, 0.08)
	if player.hero != null:
		player.hero.set_glow(0.1, GOLD)      # 别把人整个刷成一团奶金色（脸要留明暗；复审 0.25 → 0.1）
	Sfx.play("fist_charge", 0.0, 0.7)
	player.cam.push_in(0.1)
	if _cine != null and is_instance_valid(_cine):
		_cine.queue_free()
	_cine = null
	_awk_cine_cut()
	if not AwakenCine.enabled or DisplayServer.get_name() == "headless":
		return
	var cs := _lib(CINE_PATH)
	if cs == null:
		return
	var n: Variant = cs.new()
	if n is Node:
		(n as Node).set("player", player)
		(n as Node).set("kit", self)
		(n as Node).set("target_pos", player.center() + player.air._fwd() * 10.0)
		add_child(n as Node)
		_cine = n as Node


## 落点：锁着的目标脚下（目标在高空就砸在他身上），没有就前方 14 米的地面
func _sl_ground(t: Variant) -> Vector3:
	var c := player.center()
	var aim: Vector3 = Proj.aim_of(t) if (t != null and is_instance_valid(t) and Proj.alive(t)) else c + player.air._fwd() * 14.0
	var g := Vector3(aim.x, floor_y(aim), aim.z)
	if aim.y - g.y > 14.0:
		g = aim - Vector3.UP * 0.5
	return g


## 化龙腾空：整个人化成实体神龙（人身藏起来），盘两圈往上窜 —— 之后 _sl_tick 每帧驱动
func _shenlong(t: Node3D) -> void:
	stat["shenlong"] = int(stat["shenlong"]) + 1
	var fr: Node = player.fruit
	if fr != null:
		fr.set("full_dragon", true)
	var total := SL_COIL + SL_DIVE + 1.0
	player.set_invuln(total)
	player.air._iframe = maxf(float(player.air._iframe), total)
	var c0 := player.center()
	var f := _flat(player.air._fwd())
	_serp_drop(0.0)
	var s := _primer_take()
	var a0 := atan2(f.z, f.x)      # 盘旋起点：人前方（cos, sin 那套角）
	var coil_c := c0 - f * 1.2 - Vector3.UP * 0.3
	if s != null:
		if s.has_method("reset"):
			s.call("reset", c0, Vector3.UP)
		if s.has_method("flash"):
			s.call("flash", 1.0, 0.35)
		# 尾迹收着放：破空圈小、不放音爆，龙焰只在尾巴那三分之一（龙头到腰身的金色轮廓干干净净），屏幕扭曲减半
		_callv(FX_PATH, "charge_trail", [s, true, 0.3, {"fire_s0": 0.62, "fire_k": 0.6, "warp": 0.01, "fire_life": 0.45, "fire_stick": 0.3, "ring_warp": 0.5, "ghost_k": 0.0}])
	if player.hero != null:
		player.hero.visible = false          # 整个人变成神龙
		player.hero.set_glow(0.0, GOLD)
	_sl = {"s": s, "t": 0.0, "ph": 0, "c0": c0, "coil_c": coil_c, "a0": a0, "target": t, "gen": _gen,
		"ground": _sl_ground(t), "top": coil_c + Vector3.UP * SL_RISE, "tan": Vector3.UP, "boom_t": 0.0, "roared": false}
	# 腾空那一下（不放 QiFx.burst 的大气罩：会涨到镜头那么大，整屏一层白膜）
	if _has(FX_PATH, "transform_burst"):
		_callv(FX_PATH, "transform_burst", [c0, true])
	Vfx.shockwave(c0, Vector3.UP, Color.WHITE.lerp(GOLD, 0.4), 1.6)
	Vfx.line_sparks(c0, Vector3.UP, Color.WHITE.lerp(GOLD, 0.5), 10 if Vfx.lite else 20, 16.0, 55.0, 0.45)
	var gy := floor_y(c0)
	if c0.y - gy < 4.0:
		var g := Vector3(c0.x, gy, c0.z)
		_wreck(g + Vector3.UP * 0.2, 3.2, 1.1, Vector3.UP)
		HeroFx.block_ring(g, 3.0, ROCK, 8 if Vfx.lite else 12, 0.6, 1.5, 0.35)
	HeroFx.send(player, FX_TAKEOFF, c0, Vector3.UP, 0.0)
	if _cine != null and is_instance_valid(_cine) and _cine.has_method("take_off"):
		_cine.call("take_off", s, coil_c, coil_c + Vector3.UP * SL_RISE)
	var cam := player.cam
	cam.fov_punch(10.0)
	cam.add_trauma(0.45)
	Sfx.play("ult", -2.0, 0.85)
	Sfx.play("boss_roar", -5.0, 0.9)


## 神龙每帧：0 盘旋上升 → 1 到顶回头俯冲（三次贝塞尔：先往上一翻再扎下去）→ 砸地；人一直贴在龙头上（镜头 / 联机位置跟着）
func _sl_tick(dt: float) -> void:
	if int(_sl["gen"]) != _gen or not is_instance_valid(player) or player.dead:
		_sl_abort()
		return
	var sv: Variant = _sl["s"]
	var s: Node3D = sv as Node3D if (sv != null and is_instance_valid(sv)) else null
	var cdt := Combat.cdt(dt)      # 冲击帧那几帧（战斗时钟停着）龙也定住
	_sl["t"] = float(_sl["t"]) + cdt
	var t := float(_sl["t"])
	var head := Vector3.ZERO
	var ph := int(_sl["ph"])
	var coil_c: Vector3 = _sl["coil_c"]
	if ph == 0:
		var u := clampf(t / SL_COIL, 0.0, 1.0)
		var ue := u * u * (3.0 - 2.0 * u) * 0.4 + u * 0.6
		var a := float(_sl["a0"]) + SL_TURNS * TAU * ue
		var r := lerpf(1.2, SL_RAD, 1.0 - pow(1.0 - clampf(ue * 2.2, 0.0, 1.0), 2.0))
		head = coil_c + Vector3(cos(a) * r, SL_RISE * pow(ue, 1.1), sin(a) * r)
		# 盘一圈甩一道破空的龙吟气浪
		_sl["boom_t"] = float(_sl["boom_t"]) - cdt
		if float(_sl["boom_t"]) <= 0.0 and t > 0.25:
			_sl["boom_t"] = 0.7      # 一圈一下、只扭曲（原来 0.42 秒一圈金环，龙被环埋掉）
			CgFx.ring_warp(head, Vector3(-sin(a), 0.3, cos(a)).normalized(), 3.5, GOLD, 0.4, 0.018)      # 复审 0.03 → 0.018：龙头一圈彩虹边
			Sfx.play("whoosh_fist", -5.0, 0.55)
		if u >= 1.0:
			var tdir := Vector3(-sin(a), SL_RISE * 1.1 / (SL_TURNS * TAU * r), cos(a)).normalized()
			_sl["ph"] = 1
			_sl["t"] = 0.0
			_sl["top"] = head
			_sl["tan"] = tdir
			var tg: Variant = _sl["target"]
			_sl["ground"] = _sl_ground(tg)
			if _cine != null and is_instance_valid(_cine) and _cine.has_method("dive"):
				_cine.call("dive", _sl["ground"])
			# 到顶回头：朝落点一声龙吟
			if s != null and is_instance_valid(s):
				var hx := s.call("head_xf") as Transform3D
				var gd: Vector3 = _sl["ground"]
				_roar(hx.origin, (gd - hx.origin).normalized(), true, 1.0)
			player.cam.add_trauma(0.3)
	elif ph == 1:
		var top: Vector3 = _sl["top"]
		var tdir: Vector3 = _sl["tan"]
		var ground: Vector3 = _sl["ground"]
		var td := clampf(t / float(_sl.get("dive", SL_DIVE)), 0.0, 1.0)      # 驭龙里放的神龙降世：按离地多高给俯冲时长
		var v := td * td * (1.6 - 0.6 * td)
		var fl := Vector3(top.x - ground.x, 0.0, top.z - ground.z)
		var p1 := top + _flat(tdir, Vector3.FORWARD) * 5.0 + Vector3.UP * 4.5
		var p2 := ground + Vector3.UP * 11.0 + fl * 0.18
		var p3 := ground - Vector3.UP * 0.6
		head = _bez3(top, p1, p2, p3, v)
		if td >= 1.0 or head.y <= ground.y + 0.4 or (bool(_sl.get("gulp", false)) and gulp_rush()):
			if td < 1.0:
				stat["gulp_rush"] = int(stat.get("gulp_rush", 0)) + 1      # 攻方掉帧：按真实时间提前砸（叼住不超过 GULP_SLAM_AT）
			_sl_land(ground)
			return
	if s != null and is_instance_valid(s):
		s.set_meta("curl_tag", "shenlong/ph%d" % ph)
		s.set("untangle", false)      # 盘旋上升 / 俯冲是故意的
		s.call("drive", head, Vector3.UP)
		if bool(_sl.get("gulp", false)) and not _gulp.is_empty() and s.has_method("head_xf"):
			gulp_hold_tick(s.call("head_xf") as Transform3D)      # 三期 §五：咬着人往下砸（他贴在龙嘴上）
	player.global_position = head - Vector3.UP * 0.95
	player.velocity = Vector3.ZERO


## 被打断（陨落 / 换英雄 / 化龙被强制结束）：龙散掉、人身放出来
func _sl_abort() -> void:
	gulp_release("abort")      # 三期 §五：嘴里叼着的人放开
	var s: Variant = _sl.get("s")
	if is_instance_valid(s) and s is Node3D:
		var sn := s as Node3D
		if sn.has_method("fade"):
			sn.call("fade", 0.0, 0.3)
		else:
			sn.queue_free()
	_sl = {}
	var fr: Node = player.fruit
	if fr != null:
		fr.set("full_dragon", false)
	if player.hero != null:
		player.hero.visible = true


## 砸地：最大的一下 —— 9 米、3.0、破防；大坑 + 一圈连环炸 + 放射沟；人身在坑边现出来，觉醒和化龙一起收
func _sl_land(ground: Vector3) -> void:
	var s: Variant = _sl.get("s")
	var gen := _gen
	var ddir: Vector3 = (ground - (_sl["top"] as Vector3)).normalized()
	_sl = {}
	var info := {"dmg": units(SL_DMG), "kb": 40.0, "stun": 1.3, "launch": "up", "heavy": true, "brk": true, "ranged": true, "dragon": true}
	# 三期 §五：咬着的那个先放开（贴在坑心），单独吃终结技 × GULP_K（单体加成），范围那一下不再算他
	var skip: Array = []
	var gn := 0
	var held := gulp_holding()
	if held != null:
		gulp_release("slam", ground)
		var one := info.duplicate()
		one["dmg"] = units(SL_DMG) * GULP_K
		one["dir"] = Vector3.UP
		one["contact"] = Proj.aim_of(held)
		one["burst"] = true      # 叼在嘴里砸下来的：挡不了、闪不开（AI 陪练的护体 / 瞬身不接这一下）
		if Proj.alive(held) and _hit_one(held, one) >= 0:
			gn = 1
			stat["gulp_slam"] = int(stat.get("gulp_slam", 0)) + 1
		skip.append(held)
	var n := hit_area(ground + Vector3.UP * 1.0, SL_R, info, skip) + gn
	stat["shenlong_hits"] = int(stat["shenlong_hits"]) + n
	if _has(FX_PATH, "dive_impact"):
		_callv(FX_PATH, "dive_impact", [ground, true, 1.3])
	else:
		_dive_fx(ground)
	HeroFx.send(player, FX_DIVE, ground, Vector3.DOWN, 1.3)
	_wreck(ground + Vector3.UP * 0.2, 8.0, 2.5, Vector3.DOWN)
	# 一圈连环炸（一个个错开冒）+ 放射沟
	var rn := 4 if Vfx.lite else 6
	var a0 := randf() * TAU
	for k in rn:
		var a := a0 + TAU * float(k) / float(rn)
		var p := ground + Vector3(cos(a), 0.0, sin(a)) * 5.5
		var tw := player.create_tween()
		tw.tween_interval(0.05 + 0.055 * float(k))
		tw.tween_callback(func() -> void:
			if is_instance_valid(player):
				_wreck(Vector3(p.x, floor_y(p) + 0.2, p.z), 3.4, 1.6, Vector3.DOWN)
				if _has(FX_PATH, "claw_hit"):
					Vfx.shockwave(Vector3(p.x, floor_y(p) + 0.5, p.z), Vector3.UP, GOLD, 1.2))
	for k in rn:
		var f := Basis(Vector3.UP, a0 + TAU * (float(k) + 0.5) / float(rn)) * Vector3.FORWARD
		_plow(ground + f * 3.0, ground + f * 14.0, 1.8, 1.2, 6.0)
	if is_instance_valid(s) and s is Node3D:
		# 龙身顺着俯冲的势头钻进坑里、散成金光
		var sn := s as Node3D
		var from := _head(sn)
		var dd := ddir
		var tw2 := sn.create_tween()
		tw2.tween_method(func(u: float) -> void:
			if is_instance_valid(sn):
				sn.call("drive", from + dd * u * 5.0 - Vector3.UP * u * 2.0, Vector3.UP)
		, 0.0, 1.0, 0.4)
		tw2.tween_callback(sn.queue_free)
		if sn.has_method("fade"):
			sn.call("fade", 0.0, 0.38, false)
	if _cine != null and is_instance_valid(_cine) and _cine.has_method("split"):
		_cine.call("split")
	else:
		Combat.hitstop(0.14)
	var cam := player.cam
	cam.slam(1.5)
	cam.fov_punch(14.0)
	cam.add_trauma(0.8)
	cam.impact(0.5)
	Sfx.play("fist_boom", 3.0, 0.6)
	Sfx.play("quake", 0.0, 0.8)
	Sfx.play("rock_break", -2.0, 0.8)
	# 收：人身在坑边现出来（悬在坑上方一点）
	var back := -ddir
	back.y = 0.0
	back = back.normalized() if back.length_squared() > 1e-4 else -player.air._fwd()
	var at := ground + back * 2.5
	at.y = maxf(floor_y(at), ground.y) + 1.4
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.air.face_yaw = atan2(back.x, back.z)      # 面朝坑
	if player.hero != null:
		player.hero.visible = true
	Vfx.body_ghost(player.visual, Color.WHITE.lerp(GOLD, 0.4), 0.6, 0.3)
	var fr: Node = player.fruit
	if fr != null:
		fr.set("full_dragon", false)
	finish_all()      # 觉醒和化龙一起收（kit_inherit：end_awaken + _fin_pending，fruit_layer 等觉醒真的收掉再 end("finisher")）
	if player.air.state == player.air.A.ATTACK and _is_layer(str(player.air.move_id)):
		player.air._to_idle()


static func _dive_fx(ground: Vector3) -> void:
	Vfx.dun_slam(ground, GOLD, 1.6)
	Vfx.crater(ground, 1.6)
	QiFx.wave(ground + Vector3.UP * 0.3, 12.0, GOLD, 0.7, false, 0.06)
	QiFx.wave(ground + Vector3.UP * 0.3, 7.0, Color(1.0, 0.4, 0.2), 0.5, false, 0.05, 0.12)
	Vfx.space_crack(ground + Vector3.UP * 0.5, GOLD, 6.0, 5 if not Vfx.lite else 3, 0.5)
	Vfx.fire_lotus(ground, 1.4)
	HeroFx.block_ring(ground, 4.5, ROCK, 12, 0.7, 2.4, 0.5)
	HeroFx.block_ring(ground, 9.0, ROCK, 16 if not Vfx.lite else 9, 0.5, 1.5, 0.35)
	Vfx.debris(ground + Vector3.UP * 0.5, Vector3.UP, ROCK, 16 if Vfx.lite else 34, 14.0, 2.0)


# ---------- 三期 §五：神龙降世的索敌吞咬 —— 谁算敌方玩家 / 叼住 / 放开（2026-11-30，工作者 G；驭龙 R 的流程在 dragon_rider.gd）----------
## 叼住的三种对象：
##   remote  别的真人（remote_player 木偶）：本机画面上把木偶贴在龙嘴上（dragon_pin），net.send_dragon_hold 叫他那边把自己的角色叼住
##           （air_melee.dragon_hold：被擒 / 免控 / 贴在他那边我的木偶的龙嘴上）；砸地先发「放开 + 砸」(op 2) 再照常 _hit；打断 / 超时发 op 0
##   foe     擂台 AI 陪练（air_foe.dragon_hold：进 GRABBED、不自己松开，位置每帧 grab_hold）
##   dummy   走查里扮玩家的木桩（EnemyDummy + meta as_player）：直接摆位置
## 砸地（_sl_land）：先放开（贴在坑心上方），单独吃终结技 × GULP_K（单体加成），范围那一下跳过他；
## 打断（_sl_abort / 驭龙被撤 / 化龙结束）立刻放开；叼住超过 GULP_HOLD_MAX 秒自己放开（保险）
const GULP_K := 1.25
## 2026-12-03 PvP 实测（pvp_report.md 问题 3）：叼住按真实时间封顶。叼着拔高（CHOMP_T 0.9）+ 俯冲（0.55 ~ 1.15）本来约 2 秒战斗时间，
## 但战斗时钟一帧最多走 1/30 秒（Combat.MAX_DT）—— 攻方掉到 30 帧以下（手机网页 / 机器忙）就按真实时间拉长，实测被叼的人连续动不了到 5.66 秒。
## 现在：咬中后过 GULP_SLAM_AT 秒（真实时间）还没砸下去就立刻砸（gulp_rush）；GULP_HOLD_MAX 是两边的保险（被叼那边到点自己松开）
const GULP_HOLD_MAX := 3.0
const GULP_SLAM_AT := 2.4
const COMBAT_REG := "res://scripts/combat/combat_registry.gd"      # 工作者 S 的战斗体登记表（在的话按它的 kind 认「玩家」）
var _gulp := {}


## 敌方「玩家」：别队 / 擂台对手的真人木偶（pvp_peer、不是队友）、擂台 AI 陪练（arena_duel 挂的 inh_pvp_cap）、走查里扮玩家的木桩（meta as_player）
static func is_enemy_player(e: Variant) -> bool:
	if e == null or not is_instance_valid(e) or not (e is Node3D):
		return false
	var n := e as Node
	if n.has_method("pvp_peer"):
		return not bool(n.get("mate"))
	if n.has_meta("as_player"):
		return true
	if "ally" in n and bool(n.get("ally")):
		return false      # AI 道友（air_foe.ally）
	# S 的登记表在：照它的类别（擂台陪练 / AI 修士也算玩家，木桩挂 meta combat_kind 可改判）+ 敌对（队友不算）
	var sc := _reg()
	if sc != null and sc.has_method("kind_of"):
		if str(sc.call("kind_of", n)) != "player":
			return false
		var pl: Node = n.get_tree().get_first_node_in_group("player") if n.is_inside_tree() else null
		return pl == null or not sc.has_method("hostile") or bool(sc.call("hostile", pl, n))
	return n.has_meta("inh_pvp_cap")


static func _reg() -> GDScript:
	if not ResourceLoader.exists(COMBAT_REG):
		return null
	var sc: Variant = load(COMBAT_REG)
	return sc as GDScript if sc is GDScript else null


## 驭龙 R 的候选：活着、敌方玩家、叼得住的（dragon_rider._gulp_pick 再按扇形 / 距离挑）
func gulp_targets() -> Array:
	var out: Array = []
	for e: Node3D in Proj.targets(player.get_tree()):
		if is_enemy_player(e) and gulp_can_hold(e):
			out.append(e)
	return out


func gulp_can_hold(e: Node3D) -> bool:
	if not is_instance_valid(e) or not Proj.alive(e):
		return false
	if e.has_method("pvp_peer"):
		if (int(e.get("flags")) & 128) != 0:
			return false      # 他自己也化成了神龙 / 正在驭龙：叼不住
		return not (e.has_method("protected") and bool(e.call("protected")))
	return true


## 咬中那一下：叼住（失败 = 当扑空）
func gulp_hold(e: Node3D) -> bool:
	gulp_release("swap")
	if not gulp_can_hold(e):
		return false
	var kind := "node"
	if e.has_method("pvp_peer"):
		var nt: Variant = e.get("net")
		if nt == null or not is_instance_valid(nt) or not (nt as Node).has_method("send_dragon_hold"):
			return false
		kind = "remote"
		(nt as Node).call("send_dragon_hold", int(e.call("pvp_peer")), 1, GULP_HOLD_MAX)
	elif e.has_method("dragon_hold"):
		if not bool(e.call("dragon_hold", true)):
			return false
		kind = "foe"
	elif e is EnemyDummy:
		kind = "dummy"
	_gulp = {"e": e, "kind": kind, "t0": Time.get_ticks_msec() * 0.001, "n": 0}
	stat["gulp_hold"] = int(stat.get("gulp_hold", 0)) + 1
	return true


## 叼住已经 GULP_SLAM_AT 秒（真实时间）：别再拔高 / 俯冲了，马上砸（dragon_rider._chomp_tick 和 _sl_tick 看它）
func gulp_rush() -> bool:
	return not _gulp.is_empty() and Time.get_ticks_msec() * 0.001 - float(_gulp["t0"]) > GULP_SLAM_AT


func gulp_holding() -> Node3D:
	if _gulp.is_empty():
		return null
	var e: Variant = _gulp.get("e")
	return e as Node3D if is_instance_valid(e) else null


## 每帧摆位置（叼着拔高：dragon_rider._process；俯冲：_sl_tick）：xf = 龙头（head_xf：origin = 嘴）
func gulp_hold_tick(xf: Transform3D) -> void:
	if _gulp.is_empty():
		return
	var e: Variant = _gulp.get("e")
	if not is_instance_valid(e) or not Proj.alive(e):
		_gulp = {}      # 掉线 / 死了：没得叼了（龙照样砸下去）
		return
	if Time.get_ticks_msec() * 0.001 - float(_gulp["t0"]) > GULP_HOLD_MAX:
		gulp_release("timeout")
		return
	var at := DragonRider.hold_pos(xf)
	var n := e as Node3D
	match str(_gulp["kind"]):
		"remote":
			n.call("dragon_pin", at)
		"foe":
			n.call("grab_hold", at)
		"dummy":
			n.global_position = at - Vector3.UP * 1.15
		_:
			n.global_position = at - Vector3.UP * 0.95
	_gulp["n"] = int(_gulp["n"]) + 1
	_gulp["last"] = at


## 放开：why = slam（砸地：at = 坑心，先贴到坑心上方）/ abort / timeout / swap / lost
func gulp_release(why: String, at := Vector3.INF) -> void:
	if _gulp.is_empty():
		return
	var g := _gulp
	_gulp = {}
	stat["gulp_release"] = why
	stat["gulp_frames"] = int(g.get("n", 0))
	var e: Variant = g.get("e")
	if not is_instance_valid(e) or not (e as Node).is_inside_tree():
		return      # 已经离场（掉线 / 退出时整棵树在拆）：他那边自己会放开
	var n := e as Node3D
	var kind := str(g["kind"])
	if at != Vector3.INF:
		var p := at + Vector3.UP * 0.9
		if kind == "remote":
			n.call("dragon_pin", p)
		elif kind == "foe":
			n.call("grab_hold", p)
		elif kind == "dummy":
			n.global_position = p - Vector3.UP * 1.15
		else:
			n.global_position = p - Vector3.UP * 0.95
	match kind:
		"remote":
			var nt: Variant = n.get("net")
			if nt != null and is_instance_valid(nt) and (nt as Node).has_method("send_dragon_hold"):
				(nt as Node).call("send_dragon_hold", int(n.call("pvp_peer")), 2 if why == "slam" else 0, 0.0)
			if n.has_method("dragon_unpin"):
				n.call("dragon_unpin")
		"foe":
			n.call("dragon_hold", false)


## 他那边叼不住（net.gd 的 _dhold 回 op 3：他正闪现 / 无敌 / 也是神龙…）：本机这边松开木偶，龙照样砸下去
func net_gulp_refused(peer: int) -> void:
	var e := gulp_holding()
	if e != null and str(_gulp.get("kind")) == "remote" and int(e.call("pvp_peer")) == peer:
		_gulp = {}
		stat["gulp_refused"] = int(stat.get("gulp_refused", 0)) + 1
		if e.has_method("dragon_unpin"):
			e.call("dragon_unpin")


# ---------- 别人那边只画（net.gd → hero_fx.gd 的 remote，号段 100 ~ 129）----------

## 远端正在喷的龙息（挂 Vfx.root 的 meta：静态脚本里别用 static var）：[[WeakRef(节点), 状态字典 {p, d, dt, pt}], …]
static func _rbr_list() -> Array:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return []
	if not Vfx.root.has_meta("dk_rbr"):
		Vfx.root.set_meta("dk_rbr", [])
	return Vfx.root.get_meta("dk_rbr")


static func _rbr_add(nd: Node3D, st: Dictionary) -> void:
	var l := _rbr_list()
	for i in range(l.size() - 1, -1, -1):
		var r: Variant = ((l[i] as Array)[0] as WeakRef).get_ref()
		if r == null or not is_instance_valid(r) or not bool((r as Node).get("active")):
			l.remove_at(i)
	l.append([weakref(nd), st])


## 火口离 pos 最近（4 米内）的那道；没有 → []
static func _rbr_near(pos: Vector3) -> Array:
	var best: Array = []
	var bd := 4.0
	for e: Array in _rbr_list():
		var r: Variant = (e[0] as WeakRef).get_ref()
		if r == null or not is_instance_valid(r):
			continue
		var d := ((e[1] as Dictionary)["pt"] as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col_unused: Color) -> void:
	if kind >= 120 and kind <= 127:
		DragonRider.remote_fx(kind, pos, dir, roll, _col_unused)      # 驭龙（工作者 B）的号段
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			if _has(FX_PATH, "transform_burst"):
				_callv(FX_PATH, "transform_burst", [pos, aw])
			else:
				_burst_fx(pos, aw)
		FX_END:
			_end_fx(pos, aw)
		FX_INHALE:
			if _has(FX_PATH, "inhale"):
				_callv(FX_PATH, "inhale", [pos, dir, aw])
		FX_BREATH:
			# 别人的龙息（二期：他按住喷、左右转）：火口 / 方向先定在发的那一刻，之后 FX_BR_STEER 每 0.2 秒一包更新（方向平滑转过去），
			# FX_BR_STOP 收掉；包丢了最多喷到火量用完
			if _has(FX_PATH, "breath"):
				var d0 := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
				var st := {"p": pos, "d": d0, "dt": d0, "pt": pos}
				var mf := func() -> Vector3:
					st["p"] = (st["p"] as Vector3).lerp(st["pt"], 0.35)
					return st["p"]
				var df := func() -> Vector3:
					var cur: Vector3 = st["d"]
					var tg: Vector3 = st["dt"]
					st["d"] = cur.slerp(tg, 0.22).normalized() if cur.dot(tg) < 0.99999 else tg
					return st["d"]
				var nv: Variant = _callv(FX_PATH, "breath", [mf, df, aw, (ABR_FUEL if aw else BR_FUEL) + 0.3, clampf(v, 4.0, 40.0), ABREATH_W if aw else BREATH_W])
				if nv is Node3D:
					_rbr_add(nv as Node3D, st)
			else:
				for j in 2:
					Vfx.fire_explode(pos + dir * clampf(v, 4.0, 40.0) * (float(j) + 0.7) / 2.2, dir, aw)
		FX_BR_STEER:
			var e: Array = _rbr_near(pos)
			if not e.is_empty() and dir.length_squared() > 1e-6:
				var st2: Dictionary = e[1]
				st2["pt"] = pos
				st2["dt"] = dir.normalized()
		FX_BR_STOP:
			var e2: Array = _rbr_near(pos)
			if not e2.is_empty():
				var nd: Variant = (e2[0] as WeakRef).get_ref()
				if is_instance_valid(nd) and nd is Node and (nd as Node).has_method("stop"):
					(nd as Node).call("stop")
				_rbr_list().erase(e2)
		FX_INTRO:
			_intro_remote(pos, dir, roll >= 0.5)
		FX_CLAW:
			if _has(FX_PATH, "claw"):
				_callv(FX_PATH, "claw", [pos, dir, (dir.cross(Vector3.UP).normalized() + Vector3.DOWN * 0.75).normalized(), aw, clampf(v, 0.5, 3.0)])
			else:
				_claw_fx(pos, dir, (dir.cross(Vector3.UP).normalized() + Vector3.DOWN * 0.8).normalized(), aw, clampf(v, 0.5, 3.0))
		FX_TAIL:
			var r := clampf(v, 2.0, 14.0)
			_tail_serp(pos, dir, r, aw, 0.04)
			if _has(FX_PATH, "tail_sweep"):
				_callv(FX_PATH, "tail_sweep", [pos, dir, r, aw, 360.0])
			else:
				_tail_fx(pos, dir, r, aw)
		FX_SUMMON:
			_summon_fx(pos, dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD, aw)
		FX_ROAR:
			if _has(FX_PATH, "roar"):
				_callv(FX_PATH, "roar", [pos, dir, aw, clampf(v, 0.3, 3.0)])
			else:
				_roar_fx(pos, dir, aw, clampf(v, 0.3, 3.0))
		FX_VORTEX:
			if v > 0.5:
				var gy := _floor_at(pos)
				var g := Vector3(pos.x, gy, pos.z) if (gy > -1e8 and pos.y - gy < 5.0) else pos - Vector3.UP * 0.9
				if _has(FX_PATH, "tail_sweep"):
					_callv(FX_PATH, "tail_sweep", [g, dir, VORTEX_R, true, 360.0])
				_vortex_fx(pos)
			else:
				_vortex_serp(pos, dir)
				QiFx.wave(pos - Vector3.UP * 0.5, VORTEX_R, GOLD, 0.4, true, 0.04)
		FX_TAKEOFF:
			if _has(FX_PATH, "transform_burst"):
				_callv(FX_PATH, "transform_burst", [pos, true])
			_burst_fx(pos, true)
		FX_DIVE:
			if _has(FX_PATH, "dive_impact"):
				_callv(FX_PATH, "dive_impact", [pos, true, clampf(v, 0.5, 2.0)])
			else:
				_dive_fx(pos)


## 预热（hero_fx.warm 对 KITS 里的脚本自动调）：龙的模型 / 特效着色器各一份（DragonBody / DragonFx 自己交出来的）
## 2026-11-27 化龙二期（工作者 B，网页首次使用卡顿）：载入预热（warmup.gd「英雄招式」那批 → hero_fx.warm 对 KITS 自动调）里
## 按**真实的调用路径**把二期会用到的东西各放一次，在镜头前画出来（材质特化跟实战一致；光摆 warm_nodes 那几件静态的，网页里量到
## 变身演出 / 喷火 / 驭龙第一次用时还在现编半龙挂件、焦痕、破空弧、刀光弧、灵体龙……）：
##   实体神龙（变身巨龙 / 龙魂 / 驭龙：苍青 + 金赤，带描边、投影跟着 set_look 走）、灵体（深度底 + 半透明，召龙 / 摆尾 / 龙卷）、残影两种；
##   半龙挂件挂到主角身上一下（关节上的真挂件，0.9 秒后摘掉）；龙息内核（火团 + 地上焦痕两种 MultiMesh，手动推一帧上去）；
##   DragonFx 的变身 / 龙吟 / 爪痕 / 爪击 / 摆尾 / 吸气 / 鳞片 / 砸地 / 破空弧，变身演出的地面喷发和龙吟，驭龙的咬合 / 火球炸开 / 龙魂分身
## 节点都挂 holder / Vfx.root（_batch 冻住、画两帧后清掉）；不判伤害、不出声（预热期间静音）
static func warm(holder: Node3D, at: Vector3, right: Vector3) -> void:
	if not HeroFx.ok() or holder == null or not holder.is_inside_tree():
		return
	var up := Vector3.UP
	var fwd := up.cross(right).normalized()      # 镜头前方
	var p := at + up * 0.3
	# 三期：传承登场演出的题字（两个画布着色器 + 加色混合 + 大号毛笔字形「化龙」「传承」）
	InheritCine.warm(holder, [str(DragonDef.DEF.get("name", "化龙"))])
	# 神龙：实体两色 + 灵体两色（reset 要在进树之后：_batch 会把它们冻住，脊线只在这一下推给着色器）
	var looks: Array = [[false, 0.0], [true, 0.0], [false, 0.5], [true, 0.32]]
	var solid: Node3D = null
	for k in looks.size():
		var s := DragonBody.make_serpent(4.0)
		holder.add_child(s)
		s.call("set_saddle", false)
		s.call("set_look", bool(looks[k][0]), float(looks[k][1]))
		s.call("reset", at + right * (float(k) - 1.5) * 1.3 - up * 0.9, right)
		if k == 1:
			solid = s
	if solid != null:
		DragonFx.ghost(solid, Color(1.0, 0.72, 0.25), 0.5, 0.3)
		solid.call("afterimage", Color(1.0, 0.6, 0.2), 0.5, 0.3)
	# 半龙挂件：挂到主角（一直在镜头里）身上，过一会儿摘掉
	var pl: Node = holder.get_tree().get_first_node_in_group("player")
	var hero: Variant = pl.get("hero") if pl != null else null
	if is_instance_valid(hero) and hero is Node3D and (hero as Node3D).get_node_or_null("DragonHalf") == null:
		var hn := hero as Node3D
		DragonBody.attach_half(hn, false)
		var wr: WeakRef = weakref(hn)
		Vfx.root.create_tween().tween_callback(func() -> void:
			var h2: Variant = wr.get_ref()
			if h2 != null and is_instance_valid(h2) and (h2 as Node3D).get_node_or_null("DragonHalf") != null:
				DragonBody.detach_half(h2 as Node3D, 0.0)).set_delay(0.9)
	# 龙息内核：火团 + 焦痕（驱动节点冻住前手动推一帧）
	for aw: bool in [false, true]:
		var nd := DragonFx._driver(aw, func(_n: Variant, _dt: float, _t: float) -> bool: return false)
		var q := p + right * (1.2 if aw else -1.2)
		for i in 4:
			nd.call("puff", q + fwd * float(i) * 0.4, fwd * 2.0, 1.0, 0.4, 0.6, 0.3 + 0.2 * float(i), 1.2, 0.0, 0.0, 1.0)
		nd.call("scorch", q - up * 0.8, 1.0, 1.0)
		nd.call("_draw")
	# 画面：变身 / 龙吟 / 爪 / 摆尾 / 吸气 / 鳞片 / 砸地 / 破空弧（两套配色）
	var pal_aw := DragonFx.pal(true)
	var pal_n := DragonFx.pal(false)
	DragonFx.transform_burst(p, false)
	DragonFx.roar(p + fwd, fwd, true, 1.0, false)
	DragonFx.roar(p + fwd + right, fwd, false, 0.6, true)
	DragonFx.claw(p - right, fwd, right, true, 1.4)
	DragonFx.claw(p + right, fwd, -right, false, 1.0)
	DragonFx.claw_hit(p, fwd, true, true)
	DragonFx.claw_hit(p + up, fwd, false, false)
	DragonFx.tail_sweep(p - up * 1.0, fwd, 3.0, true, 360.0)
	DragonFx.inhale(p, fwd, true)
	DragonFx.shed(p, true)
	DragonFx.dive_impact(p - up * 1.4, true, 0.4)
	DragonFx._tear(p + fwd * 0.5, fwd, 0.6, 1.4, 0.5, pal_aw["dark"], pal_aw["edge"])
	DragonFx._tear(p + fwd * 0.5 + right, fwd, 0.6, 1.4, 0.5, pal_n["core"], pal_n["gold"], 0.75)
	_intro_fx_erupt(p - up * 1.2, false)
	_intro_fx_roar(p + fwd * 2.0 + up, p, p.y - 1.2, false)
	# 驭龙（dragon_rider.gd）：咬合、火球炸开、龙魂分身
	DragonRider.jaws_fx(p + fwd, fwd, true)
	DragonRider.orb_boom_fx(p + fwd * 1.5, fwd, p.y - 1.2)
	DragonRider.summon_fx(p - right * 2.0, fwd, 1.0, false)
	# 三期 §四（工作者 S）：召出的飞龙（亮一号的灵体 + 头顶血条）
	DragonSummon.warm(holder, at, right)


static func warm_nodes() -> Array:
	var out: Array = []
	for p: String in [BODY_PATH, FX_PATH]:
		var ns: Variant = _callv(p, "warm_nodes", [])
		if ns is Array:
			out.append_array(ns as Array)
	return out
