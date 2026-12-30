class_name CameraRig
extends Node3D
## 第三人称跟随相机。
## 速度感：FOV 随速度加宽、镜头拉远、径向模糊强度、镜头抖动；
## 起飞：希区柯克变焦（FOV 加宽的同时推近，主体大小不变、背景被"拉走"），结束后镜头弹开拉远。
## 所有强度都乘以境界的 fx 系数，境界越高越夸张。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const BASE_FOV := 62.0
const MAX_FOV := 118.0
const SENS := 0.0025
const PITCH_MIN := -1.4
const PITCH_MAX := 1.3
const PITCH_DEFAULT := -0.26

var target: Player
var cam := Camera3D.new()
var yaw := 0.0
var pitch := PITCH_DEFAULT
## 默认跟拍距离（米）。2026-11-21 用户要求「默认游戏镜头拉远一点」：6.5 → 8.0。滚轮 3 ~ 16 米照旧；
## 正式流程里换场景（进关卡、回主城、复活）都回到这个距离（main.gd 里那几处 snap）
const ZOOM_DEFAULT := 8.0
var zoom := ZOOM_DEFAULT
var capture_mouse := true

## 供后处理读取
var blur_strength := 0.0

var _fov := BASE_FOV
var _dist := ZOOM_DEFAULT
var _k := 0.0          # 平滑后的速度比
var _k_target := 0.0
var _fx := 0.0
var _dolly_t := -1.0
var _dolly_dur := 0.5
var _dolly_fx := 0.0
var _dolly_f0 := BASE_FOV
var _dolly_d0 := 6.5
var _trauma := 0.0
var _punch := 0.0
var _noise := FastNoiseLite.new()
var _nt := 0.0

## 近战：镜头轻度偏向当前目标——取景中心移向两人之间；目标偏出视野较多时才缓慢转过去（有死区，不抢操作）
var focus: Node3D = null
var focus_mix := 0.35   # 取景中心向目标偏移的比例
var focus_yaw := true   # 是否自动转向目标（演示截图时关掉，用固定机位）
var _focus_k := 0.0
var _push := 0.0        # 命中时的镜头前推（0~1，按距离比例）
var _mouse_idle := 0.0
## 空战：持剑跳起时取景中心略抬高、略拉远；近战中竖直方向缓一点跟，下砸/跳斩时镜头不硬甩
var _air_k := 0.0
var _py := 0.0
## 法术空战（结丹起腾空）：过肩机位，角色让到画面左下，准星（画面中心）不被身体挡住
var _shoulder := 0.0
var _warp_off := Vector3.ZERO
## 技能演出镜头（R 大罡剑阵，见 gate_array.gd）：cine_k > 0 时把跟随机位按比例混到 cine_xf / cine_fov，
## cine_k = 1 即完全接管（硬切）；镜头抖动照旧叠在上面。跟随机位的 yaw / pitch 不受影响，演出结束后直接混回去
var cine_k := 0.0
var cine_xf := Transform3D.IDENTITY
var cine_fov := BASE_FOV
## 2026-12-02 凡阶 3C 接口（.claude/skills/inherit-forge/references/framework.md 第十一节）：传承 kit 的软镜头请求。
## target.kit 有 cam_req() 就每帧问一次（返回 Dictionary，只写要变的键），每个量各自按 rate 指数平滑过去 —— 不硬切；
## kit 不写 / 返回 {} / 传承结束换回英雄 kit → 平滑回到原样。演出镜头 cine_k 照样盖在最上面。
##   dist（距离倍数，1）· height（取景中心抬高，米）· side（横向偏移，米，+ = 往右）· fov（视野加，度）· roll（侧倾，弧度）
##   pitch（只歪视角的俯仰，弧度，− = 往下看；不改 yaw / pitch 本身，飞行方向不受影响）· lag（0~1，取景中心慢跟）
##   yaw（2026-12-08：只绕取景中心转视角，弧度，+ = 机位绕到右边、往左看；yaw 本身不动 —— 瞄准要按这个量扣回去，见 unyaw_ray）
##   focus（Node3D：双人取景，取景中心往两人中点挪、按距离拉远、快出画时轻轻转过去）· follow（Node3D：取景中心换成它）· rate（过渡快慢，缺省 4）
const REQ_ZERO := {"dist": 1.0, "height": 0.0, "side": 0.0, "fov": 0.0, "roll": 0.0, "pitch": 0.0, "lag": 0.0, "yaw": 0.0}
# 空闲时每帧都要问镜头请求，缺省值只读，避免反复分配空字典。
const NO_CAM_REQ := {}
var req := REQ_ZERO.duplicate()      # 平滑后正在生效的量（自检读它）
var _req_home := true                # req 是否全回到缺省值。只有 _req_tick 会改 req，改完那一帧重判，平时不必每帧比整个字典（PF-182）
var req_focus_k := 0.0               # 双人取景的权重（0~1）
var req_follow_k := 0.0              # 取景中心交给 follow 节点的程度（0~1）
var _req_piv := Vector3.ZERO         # 上一帧的取景中心（unyaw_ray 绕它转回去）
var _rq_focus_p := Vector3.ZERO      # focus / follow 最后一次的位置（节点没了也能平滑退回来）
var _rq_follow_p := Vector3.ZERO
var _rq_piv := Vector3.INF           # lag 慢跟的取景中心
## 遁光砸地（见 Player._start_dive / _slam）：俯冲时取景中心竖直方向滞后跟随（最多 DIVE_LAG 米），光剑往画面下方坠；
## 砸地那一帧镜头立刻前推、收窄视野、往下一沉再弹回（_thump），配合全屏顿帧
const DIVE_LAG := 2.6
var _dive_k := 0.0
## 2026-12-14 FL-02 起飞蹬地（scripts/flight/fl_impact.gd）：人先蹿上去，镜头竖直方向慢半拍再追（最多落后 RISE_LAG 米），转入飞行后追平
const RISE_LAG := 2.4
var _rise_k := 0.0
var _thump := -1.0      # 砸地后已过时间，-1 = 无
var _thump_a := 0.0
## 空战疾行（法术空战长按 Shift，见 Player._air_boost_tick）：前冲时镜头稍微拉远；左右平移也拉远，并往反方向落后一点；
## 视野略放宽。进出都走曲线：_boost_u 按 BOOST_IN / BOOST_OUT 匀速推进，再过 smoothstep（起步缓 → 中段快 → 到位缓），
## 前冲 / 平移之间换向时方向分量也是平滑过渡，不会一下跳过去
const BOOST_IN := 0.5       # 按住后拉远到位用时
const BOOST_OUT := 0.7      # 松开后回位用时
const BOOST_PULL_F := 0.22  # 前冲：距离加长比例
const BOOST_PULL_S := 0.16  # 左右平移：距离加长比例
const BOOST_LAG_S := 0.45   # 左右平移：镜头往反方向落后（米）
const BOOST_FOV := 6.0
var air_boost := Vector2.ZERO   # Player 每帧给：x 左右平移（-1~1，右为正），y 前冲（0~1）；不在疾行为零
var _boost_u := 0.0
var _boost_dir := Vector2.ZERO
## 2026-12-14 超能飞行（scripts/flight/fl_ctl.gd 每帧给）：烧起来以后镜头再往后拉多少（占基础距离的倍数，0 = 不拉）。
## 用户：「等级越高，镜头可以拉的更远，方便看清特效，这样速度感也会更强」—— 段位越高、烧得越旺拉得越远（fl_tune.gd 的 TIERS.cam）
var fly_pull := 0.0
## Boss 空战锁定（见 boss_arena.gd）：lock 有效时镜头拉远到 lock_zoom 以上、视野放宽，
## 鼠标停手 LOCK_IDLE 秒后自动把镜头转回 lock 的瞄准点（玩家照样可以随时用鼠标甩开）
const LOCK_IDLE := 0.45
const LOCK_FOV := 8.0
var lock: Node3D = null
var lock_zoom := 15.0
var _lock_k := 0.0
## 空战斗法（见 air_melee.gd）：duel = true 时的锁定是近身对打——取景中心往对手那边偏一些把两个人都框住，
## 镜头回正更快、不额外放宽视野；
## impact(v)：重击命中的冲击帧（黑白闪 + 放射线，由 main.gd 交给后处理），按真实时间在零点几秒内退掉；
## kick_rush(v)：突进 / 击飞瞬间的速度线和径向拖影
var duel := false
var touch_mode := false  # 手机触屏：不抓鼠标、不吃鼠标事件，转镜头由 touch_controls.gd 直接改 yaw / pitch
var lock_turn := true   # 锁定时是否自动转向目标（演示截图用固定机位时关掉）
## 2026-12-10 涩谷 Boss（bk_director 开打时打开）：远景锁定停手后只自动转左右，俯仰留给玩家 ——
## 锁定目标整个出了画面上 / 下边（目标给 frame_span() = [低点, 高点] 就按这一段算，没有就按瞄准点）才推回到边上，不拉回正中。
## 老做法连俯仰一起拉向 Boss 胸口：
## 抬头看巨像会被拽下来、飞到它上头会被往下按（负责人：「相机老自动往下拉，看起来是自动索敌的问题」）
var lock_pitch_free := false
const LOCK_FRAME_V := 0.5      # 弧度：竖直半视角约 0.68（视野 70 + LOCK_FOV），留一点边
var impact_k := 0.0
## 近身对打时，突进 / 追击 / 击飞带出来的「边缘径向拖影 + 暗角 + 速度线」只按这个比例给：
## 打斗里这些一下接一下，原样叠上去画面边缘基本一直是糊的（用户嫌打斗时模糊 / 边缘虚化太强）。赶路飞行不受影响
const DUEL_RUSH := 0.5
var rush_view := 0.0     # 实际交给后处理的速度线 / 拖影强度（= rush_k，近身对打时乘 DUEL_RUSH）
var impact_r := 0.95     # 空间破碎的范围（屏幕半径，0.95 = 冲击点周围一圈；雷劫里按段位放大到铺满全屏）
var rush_k := 0.0
var _duel_k := 0.0
## 近身斗法的锁定镜头（2026-11-20 重做，参照《电光火石》：镜头稳在主角身后偏一点，两人始终框在画面里，方向不乱甩）。
## 以前锁定时每帧按 9/秒 的速率把镜头直接转向「主角 → 对手」。高境界连段几乎每一下都瞬步换位（±120°、180°），
## 对手也会瞬身绕到背后，于是镜头这一下往左甩、下一下往右甩，境界越高越乱。现在分三层：
##   · 换位按住：主角 / 对手瞬移、两人的方位一帧里转过一大截（= 换位），镜头按住 DUEL_HOLD 秒不转，
##     只在有人快出画面时推着转一点（取景中心落在两人之间，围着对手闪来闪去都在画面里）；连段里每换一次位就续一次
##   · 平稳回正：缓下来之后，才按有上限的角速度（DUEL_VMAX，带角加速度，起步和收住都是缓的）绕回主角身后；
##     对手偏离正前方 DUEL_DEAD 以内不转，缓得越久死区越小（最后基本对正）
##   · 转向锁定：要转 SWING_COMMIT 以上时先定下往哪边转，转完前不改 —— 正对背后时不会这一帧往左、下一帧往右
## 另外取景中心遇到瞬移（任何一方）是平滑滑过去的，不硬跳（最多落后 WARP_MAX 米）；按住期间按对手的飞行速度提前一点算出不出画。
## 俯仰不按住：有死区、按指数跟（上下转不会造成左右来回甩，砸地 / 挑飞时人上下走得极快，封顶就跟丢了）
const DUEL_HOLD := 0.55       # 换位后按住多久（秒）
const DUEL_DEAD := 0.42       # 回正的死区（弧度）：刚缓下来时
const DUEL_DEAD_MIN := 0.1    # 　　　　　　　　　　缓了 DUEL_SETTLE 秒以后
const DUEL_SETTLE := 1.6
const DUEL_FRAME := 0.42      # 按住期间：对手偏出镜头正前方这么多（弧度，水平）才推着转
const FRAME_LEAD := 0.14      # 按住期间看对手往哪儿飞：按它的速度提前这么多秒算出不出画（被打飞时跟得上）
const DUEL_K := 3.5           # 回正：角速度 = 剩余角度 × DUEL_K（封顶 DUEL_VMAX）
const DUEL_VMAX := 3.2        # 　　　最大角速度（弧度 / 秒），一百八十度大约一秒转完
const DUEL_ACC := 10.0        # 　　　角加速度
const SWING_COMMIT := 2.3     # 要转这么多（弧度，约 130°）以上：先定方向再转
const SWAP_JUMP := 0.45       # 两人方位一帧里转过这么多（弧度）= 换位
const PITCH_DEAD := 0.08
const PITCH_K := 7.0          # 俯仰直接按超出死区的部分指数跟（不封顶）：砸地、挑飞时人上下走得极快，按偏航那样封顶就跟丢了
const FRAME_VMAX := 4.5       # 按住期间为了不让人出画推着转的最大角速度
const FRAME_V := 0.18         # 按住期间：对手上下偏出这么多（弧度）才推着俯仰
const FRAME_K := 6.0          # 按住期间为了不让人出画推着转：偏航按超出的部分 × FRAME_K，俯仰按 × 2 FRAME_K 指数跟
const WARP_MAX := 4.0         # 瞬移时取景中心最多落后这么远（米）：再远就先跳过去一截，免得主角一下子出了画面
var _hold := 0.0              # 换位按住还剩多久
var _free_t := 0.0            # 这么久内不自动转向对手（duel_free）
var _calm := 0.0              # 已经多久没换位了
var _yaw_v := 0.0             # 自动转向的角速度
var _swing := 0.0             # 大角度回正定下的方向（+1 / -1，0 = 没定）
var _swing_last := 0.0        # 上一次大角度回正往哪边转的（几秒内再要大转，照同一个方向，不来回）
var _swing_at := -10.0
var _ax_prev := 99.0          # 上一帧 主角 → 对手 的水平方位（99 = 没有）
var _ax_acc := 0.0            # 最近零点几秒里方位一共转了多少（联机对手的瞬移是几帧内滑过去的，单帧看不出来）
var _tp_prev := Vector3.INF   # 上一帧主角的位置（判瞬移）
var _piv_prev := Vector3.INF  # 上一帧的取景中心（不含 _warp_off，判跳变）
var _warp_since := false      # 上次算镜头以来有人显式调过 warp_follow（瞬移时自己补了偏移）：这一回不再重复算跳变
var _mix_k := 0.0             # 按住期间取景中心往两人正中挪（0~1）
var swaps := 0                # 自检用：累计判到的换位次数
var legacy_duel := false      # 自检对比用：true = 改之前的锁定镜头（每帧直接转向对手、瞬移硬跳）
var _eye := Vector3.ZERO       # 上一帧跟随机位的位置（不含演出镜头的混合）
## 2026-12-07 空战飞扑运镜（参照 MIGHTREYA 实机录像 19-08-43 的 3.4~4.5 秒，拆帧 _tasks/air_cine/ref/fly_*.jpg；
## 用户：「玩家飞到天上对敌的时候，镜头滞后，稍微倾斜侧面一点角度，然后飞过去（带点拖尾特效）」）。
## fly_follow(dir, sec)：人化作一道光飞过去的这一段 ——
##   · 取景中心慢半拍：按 FLY_LAG_RATE 指数跟，顺着视线方向最多落后 FLY_LAG_MAX 米（人在画面里往远处飞小）；
##     垂直视线的那一截只许落后 FLY_LAG_SIDE 米（人不出画）
##   · 地平线往飞的那一侧歪 FLY_ROLL，机位往反侧让 FLY_SIDE 米（落后越多让得越多，FLY_SIDE_K）、压低 FLY_DROP 米略仰拍，视野放宽 FLY_FOV
##   · 到了以后按 FLY_CATCH 追上去，侧倾 / 让位 FLY_OUT 秒缓缓回正
## 都是连续运动，不切镜头；可以续（冲刺每帧调 = 一直在飞）。几秒内再飞照同一侧歪，不左一下右一下。
## 对照开关：fly_legacy（命令行 --fly-cam-off）
const FLY_LAG_RATE := 2.4
const FLY_CATCH := 6.5
const FLY_LAG_MAX := 13.0
const FLY_LAG_SIDE := 2.5
const FLY_ROLL := 0.17         # 约 10°
const FLY_SIDE := 1.3
const FLY_SIDE_K := 0.28       # 落后越多机位往侧面让得越多（落后 13 米 → 再让 3.6 米）：飞的方向和视线错开一个角，光带斜着拉过画面，不是正对镜头的一个点
const FLY_DROP := 0.45
const FLY_LOOK_UP := 0.05      # 只歪视角的仰（弧度）
const FLY_FOV := 6.0
const FLY_IN := 0.12
const FLY_OUT := 0.55
const FLY_KEEP_SIDE := 3.0     # 这么多秒内再飞：照上次那一侧歪
## 2026-12-08 用户：「我不需要每次起来空战都要那种镜头表现，而是当攻击目标大于一定距离跟高度的时候，你再触发，平时正常的战斗距离无需」。
## 什么时候值得给飞扑运镜（fly_worth）：飞的路程 ≥ FLY_WORTH_FAR 米（远处的目标，RUSH_R 36 米以内的平常交手多在 15 米内），
## 或者要往上爬 ≥ FLY_WORTH_RISE 米且路程 ≥ FLY_WORTH_RISE_D 米（从低处起飞去打天上的目标）。平常距离的突进 / 冲刺 / 追身一律不给。
const FLY_WORTH_FAR := 22.0
const FLY_WORTH_RISE := 8.0
const FLY_WORTH_RISE_D := 14.0
static var fly_legacy := false


## 从 from 飞到 to 这一趟值不值得给飞扑运镜（见 FLY_WORTH_FAR 那段说明）。各处（空战突进 / 冲刺 / 蓄力飞扑、传承的追矛 / 猛冲）都问它
static func fly_worth(from: Vector3, to: Vector3) -> bool:
	var d := from.distance_to(to)
	return d >= FLY_WORTH_FAR or (to.y - from.y >= FLY_WORTH_RISE and d >= FLY_WORTH_RISE_D)
## 2026-12-07 空战取景（MIGHTREYA 录像：低机位 + 广角 + 两个人都框进来；_tasks/air_cine/PLAN.md 第一期）。近身斗法锁定时（_duel_k）：
## 视野 +AIR_FOV、机位压低 AIR_DROP 米并略仰 AIR_LOOK_UP（上半屏留给天空，显得场面大）、机位往右让 AIR_SIDE 米（主角落在画面左下、对手偏右），
## 跟随距离随两人相距伸缩（每米 AIR_SEP_K，最多 AIR_SEP_MAX）。只动构图和距离，换位按住 / 平稳回正那套稳定规则一点不动。
## 对照开关：air_frame_legacy（命令行 --air-frame-off）
const AIR_FOV := 10.0
const AIR_DROP := 0.55
const AIR_LOOK_UP := 0.06
const AIR_SIDE := 0.9
const AIR_SEP_K := 0.03
const AIR_SEP_MAX := 0.35
static var air_frame_legacy := false
var _air_sep := 0.0
var fly_n := 0                 # 自检：飞了几次
var fly_lag := 0.0             # 自检：取景中心现在落后多少米
var fly_roll := 0.0            # 自检：现在的侧倾（弧度）
var _fly_left := 0.0
var _fly_u := 0.0
var _fly_pow := 1.0
var _fly_s := 1.0              # 往哪一侧歪（+1 / -1）
var _fly_at := -10.0
var _fly_piv := Vector3.INF
var _fly_since := 0.0          # 落地（飞完）以后过了多久
## 遁光的希区柯克变焦（元婴起，Player 每帧给 vertigo_on，三段冲刺每段起步时调 vertigo_pulse）：
## 视野猛地放宽的同时镜头往前推——按 距离 × tan(视野 / 2) 不变来配，光剑在画面里的大小不变，身后的山河却被一下子"拉走"，纵深被拉长。
##   · 脉冲：VZ_RISE 秒冲到顶，再缓缓回落（回落时是反过来的变焦：视野收、镜头退）
##   · 常驻：按当前速度比留一点底，飞得越快纵深越夸张
## 开着的时候，「速度 → 视野」那一路让出三成给它（不然高境界巡航时视野已经顶到上限，脉冲就没有余地了）。
## 放宽多少度按境界的 fx 系数来：元婴约 26°，大乘 38°
const VZ_RISE := 0.14
const VZ_KEEP := 0.34
const VZ_FOV_MAX := 124.0
var vertigo_on := false
var _vz := 0.0
var _vz_peak := 0.0
var _vk := 0.0
var _von := 0.0
## 起伏地形（木兰草原，见 meadow_level.gd）：func(x, z) -> 地面高度，镜头不低于地面 FLOOR_GAP 米；空 = 平地 y=0
const FLOOR_GAP := 0.6
var floor_fn := Callable()
## 2026-11-21 QA BUG-02：镜头遮挡。以前只有上面「不低于脚下地面」一条：背靠高崖转视角时镜头一帧被顶上崖顶（实测单帧 40 米级）、
## 主角被崖壁挡住；主城背靠楼时镜头进到楼体里。现在沿「取景中心 → 机位」这条线采样，被挡就把镜头拉到挡住的地方之前（当帧拉近，不挡了慢慢退回）。
## occl_fn：func(x, z) -> 这一格挡镜头的最高处（地形 + 建筑实心格，主城 hub_hall.gd 给）；空 = 用 floor_fn（方块地形本身就是高度表）
var occl_fn := Callable()
## PF-98（2026-12-11）：遮挡采样步长（米）。方块世界 1 米一格要 0.25；涩谷手机档的楼是大块多边形，city_level 设 0.5（采样点减半，每点要查楼高）
var occl_step := 0.25
const OCCL_MARGIN := 0.35     # 线上的点要高出这一格的顶这么多才算没挡
const OCCL_HEAD := 0.35       # 从取景中心再往上这么多（约头顶）起算：脚边一两格的台阶不算挡
const OCCL_MIN := 0.9         # 被挡时镜头最近拉到离取景中心这么远
const OCCL_OUT := 3.5         # 不挡了以后按这个速率（1/秒，指数）退回原来的距离
var _occ_d := -1.0            # 现在允许的镜头距离（-1 = 不限制）
## PF-182：occl_fn 所属的对象可以另给两个加速入口，没给就照旧逐点问，结果一样。
##   occl_march(start, soff, n, margin, from, own, own_solid) -> int  整条线一次走完，返回第一个挡住的是第几个点（从 1 数），没挡 = 0
##   occl_rev(from, to) -> int  这条线附近会挡镜头的东西的版本号，变了就重算；-1 = 正在变（列车经过、墙刚打开），这一帧不能复用
const OCC_SAME := 1.0e-5      # 机位、取景中心、主角各挪不到 3 毫米（平方）算没动。和算结果那一帧比，不会越攒越多
var _occ_fn := Callable()     # 下面两个入口是按哪个 occl_fn 找的
var _occ_march := Callable()
var _occ_ask := Callable()
var _occ_free := Callable()   # 看穿层接管时关卡给的快查：这条线肯定没挡（city_level.gd 的 occl_clear）
var _occ_rev := -1            # 存着的结果是哪个版本的（-1 = 没有）
var _occ_at: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF]      # 当时的取景中心、机位、主角
var _occ_step := 0.0
var _occ_allow := -1.0        # 当时允许的距离（-1 = 没挡）
var _occ_off := false         # 回退对照：每帧逐点重算。镜头跨关卡常驻，换关卡（occl_fn 变了）时重读开关
## 2026-11-21 手机滑屏转镜头的平滑（用户：「手机端滑动屏幕的时候有点卡顿，没有插值过渡」）。
## 以前触屏拖动当帧把 yaw / pitch 直接加到位：手指的采样和画面帧对不齐（手机常见 120 帧画面配 60 Hz 触摸、掉到 40 多帧时一帧收两次、
## 网页里慢慢滑一次只挪一两个整像素），于是画面这一帧不动、下一帧跳两格，看着一格一格的。
## 现在 yaw / pitch 本身照旧当帧到位（移动方向、锁定回正、自检读到的都是它），只有画面上的镜头朝向按真实时间把每一步摊开播放：
## 每步先按 TOUCH_W（滑得快）~ TOUCH_W_SLOW（滑得慢）匀速摊开，再摊 TOUCH_W2（两段卷积 = 梯形），平均晚 (W + W2) / 2 秒，
## 有限时长内一定播完（停手后不会继续飘，也没有回弹），总量和输入一分不差，和帧率无关。键鼠转镜头不走这里。
## 参数是实测折中的（_tasks/touch_cam/ 的量测，W 33 / 17 毫秒更匀但多晚 8 毫秒，25 / 12 毫秒在 120 帧画面上又不够匀）：
## 快滑平均多晚约 21 毫秒，慢滑约 32 毫秒（慢的时候晚这一点角度很小，换来整像素的一格格跳被抹平）。
const TOUCH_W := 0.028
const TOUCH_W_SLOW := 0.05
const TOUCH_W2 := 0.014
const TOUCH_V_SLOW := 0.6     # 弧度 / 秒（约每秒 115 像素）以下按 TOUCH_W_SLOW 摊
const TOUCH_V_FAST := 3.6     # 　　　　　（约每秒 700 像素）以上按 TOUCH_W 摊
const TOUCH_SPD_TAU := 0.06
static var touch_raw := false  # 自检对照：true = 改之前（画面当帧转到位）；命令行 --touch-raw
var _tl: Array[Vector4] = []   # 还没播完的触屏转动：(已过时间, 偏航, 俯仰, 这一步的摊开时长)
var _tl_clock := 0.0
var _tl_prev := -1.0
var _tl_spd := 0.0             # 最近转过的量（按 TOUCH_SPD_TAU 衰减累计，÷ TOUCH_SPD_TAU ≈ 每秒转角）
var view_off := Vector2.ZERO   # 画面朝向比 yaw / pitch 还差多少（x 偏航、y 俯仰）：触屏转动还没播完的部分


func _ready() -> void:
	process_priority = 20
	add_child(cam)
	cam.current = true
	cam.near = 0.2        # 2026-11-23 原来 0.1：手机 / 网页的深度只有 24 位，近裁面远一倍、远处的深度精度就高一倍（挨得近的两个面少闪）
	cam.far = 4000.0
	cam.fov = BASE_FOV
	# 微缩模型感：只虚化远景，不碰可玩区域
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = 260.0
	attr.dof_blur_far_transition = 500.0
	attr.dof_blur_amount = 0.05
	cam.attributes = attr
	_noise.frequency = 1.0
	if OS.get_cmdline_user_args().has("--touch-raw"):
		touch_raw = true
	if OS.get_cmdline_user_args().has("--fly-cam-off"):
		fly_legacy = true
	if OS.get_cmdline_user_args().has("--air-frame-off"):
		air_frame_legacy = true
	if capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## 触屏拖动了镜头：算作玩家在动视角（锁定回正往后让）。
## dyaw / dpitch = 这一下已经加到 yaw / pitch 上的量（夹过上下限之后的）：画面按 TOUCH_W 那段说明摊开播放；不给 = 只记「在动视角」（双指缩放）
func touch_look(dyaw := 0.0, dpitch := 0.0) -> void:
	_mouse_idle = 0.0
	if touch_raw or (dyaw == 0.0 and dpitch == 0.0):
		return
	# 手指速度：最近转过的量按 TOUCH_SPD_TAU 指数衰减地累计（不按相邻两步的间隔算：采样时刻一抖，那样估出来的速度能差一倍）
	var gap := _tl_clock - _tl_prev if _tl_prev >= 0.0 else 1.0
	_tl_spd = _tl_spd * exp(-gap / TOUCH_SPD_TAU) + Vector2(dyaw, dpitch).length()
	_tl_prev = _tl_clock
	var u := clampf((_tl_spd / TOUCH_SPD_TAU - TOUCH_V_SLOW) / (TOUCH_V_FAST - TOUCH_V_SLOW), 0.0, 1.0)
	_tl.append(Vector4(0.0, dyaw, dpitch, lerpf(TOUCH_W_SLOW, TOUCH_W, u)))


## 一步触屏转动在 age 秒时播了多少（0~1）：[0, w] 和 [0, TOUCH_W2] 两段均匀分布相加的分布函数（梯形卷积）
static func _tl_played(age: float, w: float) -> float:
	var lo := minf(w, TOUCH_W2)
	var hi := maxf(w, TOUCH_W2)
	if age <= 0.0:
		return 0.0
	if age >= lo + hi:
		return 1.0
	if age < lo:
		return age * age / (2.0 * lo * hi)
	if age < hi:
		return (age - lo * 0.5) / hi
	var r := lo + hi - age
	return 1.0 - r * r / (2.0 * lo * hi)


## 画面上实际的镜头朝向（= look_basis 再退回还没播完的触屏转动）
func view_basis() -> Basis:
	return Basis.from_euler(Vector3(clampf(pitch + view_off.y, PITCH_MIN, PITCH_MAX), yaw + view_off.x, 0.0))


## 推进触屏转动的播放（按真实时间，不受慢动作影响）
func _tl_tick(real_dt: float) -> void:
	_tl_clock += real_dt
	view_off = Vector2.ZERO
	var i := 0
	while i < _tl.size():
		var e := _tl[i]
		e.x += real_dt
		var f := _tl_played(e.x, e.w)
		if f >= 1.0:
			_tl.remove_at(i)
			continue
		_tl[i] = e
		view_off -= Vector2(e.y, e.z) * (1.0 - f)
		i += 1


func _unhandled_input(e: InputEvent) -> void:
	if touch_mode:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := e as InputEventMouseMotion
		_mouse_idle = 0.0
		yaw -= mm.relative.x * SENS
		pitch = clampf(pitch - mm.relative.y * SENS, PITCH_MIN, PITCH_MAX)
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(zoom - 0.6, 3.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(zoom + 0.6, 16.0)
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func look_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


func flat_forward() -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD


## speed_ratio: 当前速度/境界遁速；fx: 境界效果系数
func set_speed(speed_ratio: float, fx: float) -> void:
	_k_target = speed_ratio
	_fx = fx


func start_dolly(dur: float, fx: float) -> void:
	_dolly_t = 0.0
	_dolly_dur = dur
	_dolly_fx = fx
	_dolly_f0 = _fov
	_dolly_d0 = _dist


## 立即切到指定机位，不走平滑（自动演示截图用；zoom 可小于滚轮下限以拍近景）
func snap(new_yaw: float, new_pitch: float, new_zoom: float) -> void:
	yaw = new_yaw
	pitch = new_pitch
	zoom = new_zoom
	_dist = new_zoom
	_warp_off = Vector3.ZERO
	_piv_prev = Vector3.INF
	_tp_prev = Vector3.INF
	_ax_prev = 99.0
	_yaw_v = 0.0
	_swing = 0.0
	_hold = 0.0
	_fly_piv = Vector3.INF
	_fly_left = 0.0
	_fly_u = 0.0
	req_follow_k = 0.0      # 招式请的「跟着这一点」是老地方的，换了地方还慢慢放开就会从那儿一路飞过来
	req_focus_k = 0.0


func add_trauma(v: float) -> void:
	_trauma = minf(_trauma + v, 1.0)


## deg > 0 加宽视野（冲刺感），deg < 0 收窄（完美闪避的一下"凝视"）
func fov_punch(deg: float) -> void:
	if absf(deg) > absf(_punch):
		_punch = deg


## 主角瞬移：取景中心从旧位置平滑追到新位置（offset = 旧位置 - 新位置），不硬切
func warp_follow(offset: Vector3) -> void:
	_warp_off += offset
	_warp_since = true


## 近身斗法：接下来 sec 秒镜头按住不自动转（瞬步换位、乱舞、瞬身这种一下接一下换位的时候，air_melee.gd 调）。
## 不调也行 —— _process 自己也会从「两人方位一帧里转过一大截 / 主角一帧挪了好几米」判出换位
func duel_hold(sec: float) -> void:
	_hold = maxf(_hold, sec)
	_calm = 0.0


## 近身斗法：接下来 sec 秒镜头不自动转向对手（御风突进自由飞的时候，air_melee.gd 每帧续）—— 往哪儿飞跟着镜头，
## 镜头一直被拽向对手的话推前就成了追人；取景（两人都照顾、离多远）照旧，松开冲刺再平稳转回去
func duel_free(sec: float) -> void:
	_free_t = maxf(_free_t, sec)


## 空战飞扑（见 FLY_LAG_RATE 那段说明）：dir = 飞的方向（世界），sec = 还要飞多久，power 0~1 侧倾 / 让位的力度
func fly_follow(dir: Vector3, sec: float, power := 1.0) -> void:
	if fly_legacy or sec <= 0.0:
		return
	if _fly_left <= 0.0:
		fly_n += 1
		var now := Time.get_ticks_msec() * 0.001
		var r := dir.normalized().dot(look_basis().x) if dir.length_squared() > 1e-6 else 0.0
		if absf(r) > 0.3 and now - _fly_at > FLY_KEEP_SIDE:
			_fly_s = signf(r)
		_fly_at = now
		_fly_pow = clampf(power, 0.0, 1.0)
	else:
		_fly_pow = maxf(_fly_pow, clampf(power, 0.0, 1.0))
	_fly_left = maxf(_fly_left, sec)


## 软镜头请求的 yaw 只转了视角：把从镜头出发的一条视线 [起点, 方向] 转回「没转视角时」那条（瞄准照旧按原来的方向算）
func unyaw_ray(o: Vector3, d: Vector3) -> Array:
	var ry := float(req["yaw"])
	if absf(ry) <= 0.0005:
		return [o, d]
	var r := Basis(Vector3.UP, -ry)
	return [_req_piv + r * (o - _req_piv), r * d]


## 飞到了（比预计早）：取景中心开始追上去、侧倾回正
func fly_stop() -> void:
	_fly_left = 0.0


## 遁光变焦的一下脉冲：v 0~1（见 vertigo_on 的说明）
func vertigo_pulse(v: float) -> void:
	_vz_peak = maxf(_vz_peak, clampf(v, 0.0, 1.0))


## 冲击帧：v 0~1
func impact(v: float) -> void:
	impact_k = maxf(impact_k, v)


## 突进 / 击飞的速度线
func kick_rush(v: float) -> void:
	rush_k = maxf(rush_k, v)


## 命中前推：镜头距离短促缩短 v（比例），随后弹回
func push_in(v: float) -> void:
	_push = maxf(_push, v)


## 砸地：压近 + 视野收窄 + 镜头下沉一下再弹回 + 震动
func slam(power: float) -> void:
	_push = maxf(_push, 0.3 * minf(power, 1.3))
	_punch = -8.0 * power
	add_trauma(0.45 * power)
	_thump = 0.0
	_thump_a = 0.45 * power


## 2026-12-02 凡阶 3C：问传承 kit 要软镜头请求，各量平滑过去（见 REQ_ZERO 那段说明）
func _req_tick(dt: float) -> void:
	var rq: Dictionary = NO_CAM_REQ
	var kt: Node = target.kit
	# 主角停着时（断线、载入）招式不走了，它那份请求停在老地方，不能听
	if kt != null and is_instance_valid(kt) and target.process_mode != Node.PROCESS_MODE_DISABLED and kt.has_method("cam_req"):
		var r: Variant = kt.call("cam_req")
		if r is Dictionary:
			rq = r
	if rq.is_empty() and req_focus_k <= 0.0 and req_follow_k <= 0.0 and _req_home:
		return      # 没人请求、也都回位了：什么都不算（结果和没有这个接口时一模一样）
	var w := 1.0 - exp(-maxf(float(rq.get("rate", 4.0)), 0.1) * dt)
	# 只改 req，常量键的顺序不变，过渡时不必每帧复制一份键数组。
	for key: String in REQ_ZERO:
		var tv := float(rq.get(key, REQ_ZERO[key]))
		var v := lerpf(float(req[key]), tv, w)
		req[key] = tv if absf(v - tv) < 0.0005 else v
	_req_home = req == REQ_ZERO
	var fn: Variant = rq.get("focus")
	var fv := is_instance_valid(fn) and fn is Node3D and (fn as Node3D).is_inside_tree()      # 先判有效：kit 交来的节点可能已经释放（对它用 is 会报错，网页版整页崩）
	if fv:
		_rq_focus_p = _aim_of(fn as Node3D)
	req_focus_k = move_toward(lerpf(req_focus_k, 1.0 if fv else 0.0, w), 1.0 if fv else 0.0, dt * 0.05)
	var gn: Variant = rq.get("follow")
	var gv := is_instance_valid(gn) and gn is Node3D and (gn as Node3D).is_inside_tree()
	if gv:
		var g := gn as Node3D
		_rq_follow_p = (g.call("center") as Vector3) + Vector3(0.0, 0.25, 0.0) if g.has_method("center") else g.global_position + Vector3(0.0, 1.45, 0.0)
	req_follow_k = move_toward(lerpf(req_follow_k, 1.0 if gv else 0.0, w), 1.0 if gv else 0.0, dt * 0.05)


# 对照只回退第二轮的同帧去重，保留 PF-98 的遮挡采样步长。
# 总开关与单项对照需共用PF-98b 的取值。
static var _pf98b_base: bool = PerfFlags.baseline("PF-98b")


func _process(dt: float) -> void:
	if target == null:
		return
	_req_tick(dt)
	_k = lerpf(_k, _k_target, 1.0 - exp(-3.5 * dt))
	var k := clampf(_k, 0.0, 1.5)
	var locked := is_instance_valid(lock) and lock.is_inside_tree()
	# 空战斗法的锁定要跟得紧：零点几秒内锁上（Boss 战那种远景锁定照旧慢慢拉开）
	_lock_k = move_toward(_lock_k, 1.0 if locked else 0.0, dt * (3.5 if locked and duel else 0.8))
	var lk := _lock_k * _lock_k * (3.0 - 2.0 * _lock_k)
	_duel_k = move_toward(_duel_k, 1.0 if locked and duel else 0.0, dt * 2.5)
	k *= 1.0 - 0.9 * _duel_k      # 近身对打时，高速带来的「拉远 + 放宽视野」基本收掉（瞬身追击、把人打飞时镜头别甩到老远）
	var real_dt := dt / maxf(Engine.time_scale, 0.05)
	_tl_tick(real_dt)
	impact_k = maxf(impact_k - real_dt * 5.0, 0.0)   # 漫画冲击帧多留一小会儿，看得清画面
	rush_k = maxf(rush_k - real_dt * 2.2, 0.0)
	# 遁光变焦：脉冲冲顶 / 回落，常驻量跟着速度走
	_von = move_toward(_von, 1.0 if vertigo_on else 0.0, dt * 2.0)
	if _vz_peak > 0.0:
		_vz = minf(_vz + dt / VZ_RISE * _vz_peak, _vz_peak)
		if _vz >= _vz_peak:
			_vz_peak = 0.0
	else:
		_vz = maxf(_vz - dt * (0.35 + 1.5 * _vz), 0.0)
	_vk = lerpf(_vk, VZ_KEEP * clampf(_k, 0.0, 1.2) * _von, 1.0 - exp(-2.2 * dt))
	var fov_t := minf(BASE_FOV + (6.0 + 44.0 * _fx) * k * (1.0 - 0.3 * _von) + LOCK_FOV * lk * (1.0 - 0.7 * _duel_k), MAX_FOV)
	var dist_t := zoom * (1.0 + (0.25 + 1.75 * _fx) * k + fly_pull * (1.0 - 0.9 * _duel_k))
	dist_t = lerpf(dist_t, maxf(dist_t, lock_zoom), lk)
	blur_strength = clampf(k * (0.12 + 0.88 * _fx), 0.0, 1.3)

	if _dolly_t >= 0.0:
		_dolly_t += dt
		var u := clampf(_dolly_t / _dolly_dur, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var widen := 12.0 + 40.0 * _dolly_fx
		_fov = lerpf(_dolly_f0, minf(_dolly_f0 + widen, MAX_FOV - 2.0), e)
		# 保持主体屏占比：dist * tan(fov/2) = 常量
		_dist = _dolly_d0 * tan(deg_to_rad(_dolly_f0) * 0.5) / tan(deg_to_rad(_fov) * 0.5)
		blur_strength = maxf(blur_strength, e * (0.15 + 0.6 * _dolly_fx))
		if u >= 1.0:
			_dolly_t = -1.0
	else:
		_fov = lerpf(_fov, fov_t, 1.0 - exp(-4.0 * dt))
		_dist = lerpf(_dist, dist_t, 1.0 - exp(-lerpf(2.6, 7.0, _duel_k) * dt))

	_punch = lerpf(_punch, 0.0, 1.0 - exp(-7.0 * dt))
	_trauma = maxf(_trauma - dt * 1.7, 0.0)
	_nt += dt * 28.0
	var shake := _trauma * _trauma + blur_strength * 0.06
	# 无镜头抖动时三个轴都是零，仍推噪声相位，下一次震动从原时刻续播。
	var sx: float = 0.0
	var sy: float = 0.0
	var sz: float = 0.0
	if _pf98b_base or shake != 0.0:
		sx = _noise.get_noise_2d(_nt, 0.0) * shake * 0.035
		sy = _noise.get_noise_2d(0.0, _nt) * shake * 0.035
		sz = _noise.get_noise_2d(_nt, _nt) * shake * 0.02

	_mouse_idle += dt
	_push = lerpf(_push, 0.0, 1.0 - exp(-9.0 * dt))
	var fv := is_instance_valid(focus) and target.st == Player.St.GROUND
	_focus_k = lerpf(_focus_k, 1.0 if fv else 0.0, 1.0 - exp(-3.0 * dt))
	var melee_on := target.st == Player.St.GROUND and target.melee != null and target.melee.engaged()
	var air := melee_on and target.melee.air_combat()
	_air_k = lerpf(_air_k, 1.0 if air else 0.0, 1.0 - exp(-4.0 * dt))
	# 近身斗法里瞬移后的取景中心滑得慢一点（约 0.25 秒滑到位），看得出人是从哪儿闪到哪儿的
	_warp_off = _warp_off.lerp(Vector3.ZERO, 1.0 - exp(-lerpf(11.0, 18.0 if legacy_duel else 12.0, _duel_k) * dt))
	var pivot := target.global_position + Vector3(0.0, 1.45 + 0.35 * _air_k, 0.0)
	_dive_k = 1.0 if target.st == Player.St.DIVE else move_toward(_dive_k, 0.0, dt * 2.5)
	_rise_k = 1.0 if target.st == Player.St.TAKEOFF else move_toward(_rise_k, 0.0, dt * 3.0)
	if melee_on:
		_py = lerpf(_py, pivot.y, 1.0 - exp(-10.0 * dt))
		pivot.y = _py
	elif _dive_k > 0.0:
		# 俯冲：竖直滞后跟随，落地后再追上去
		_py = lerpf(_py, pivot.y, 1.0 - exp(-lerpf(30.0, 8.0, _dive_k) * dt))
		_py = clampf(_py, pivot.y - 0.3, pivot.y + DIVE_LAG)
		pivot.y = _py
	elif _rise_k > 0.0:
		_py = lerpf(_py, pivot.y, 1.0 - exp(-lerpf(30.0, 6.0, _rise_k) * dt))
		_py = clampf(_py, pivot.y - RISE_LAG, pivot.y + 0.3)
		pivot.y = _py
	else:
		_py = pivot.y
	# 2026-12-02 凡阶 3C：传承 kit 的软镜头请求 —— 取景中心那几项（follow 换中心、height 抬高、focus 双人取景）
	var rq_dist := float(req["dist"])
	if req_follow_k > 0.001:
		pivot = pivot.lerp(_rq_follow_p, req_follow_k)
	pivot.y += float(req["height"])
	if req_focus_k > 0.001:
		var fsep := _rq_focus_p - pivot
		pivot += fsep.limit_length(12.0) * 0.5 * req_focus_k * (0.5 if locked and duel else 1.0)
		rq_dist *= 1.0 + clampf(fsep.length() / 20.0, 0.0, 0.7) * req_focus_k
		if not (locked and duel) and _mouse_idle > 0.6:
			var fd := _rq_focus_p - target.global_position
			fd.y = 0.0
			if fd.length() > 1.0:
				var fdiff := wrapf(atan2(-fd.x, -fd.z) - yaw, -PI, PI)
				yaw += signf(fdiff) * maxf(absf(fdiff) - 0.7, 0.0) * (1.0 - exp(-2.0 * dt)) * req_focus_k
	var opp: Node3D = null
	if locked and duel:
		opp = lock
	elif _focus_k > 0.01 and is_instance_valid(focus):
		opp = focus
	_track_swaps(opp, dt)
	if _focus_k > 0.01 and is_instance_valid(focus):
		var d := focus.global_position - target.global_position
		d.y = 0.0
		var dl := d.length()
		if dl > 0.5:
			if focus_yaw and _mouse_idle > 0.6 and _hold <= 0.0:
				var want := atan2(-d.x, -d.z)
				var diff := wrapf(want - yaw, -PI, PI)
				var over := signf(diff) * maxf(absf(diff) - 0.55, 0.0)
				yaw += over * (1.0 - exp(-2.2 * dt)) * _focus_k
			pivot += d.limit_length(3.0) * focus_mix * _focus_k
	_mix_k = move_toward(_mix_k, 1.0 if _hold > 0.0 else 0.0, dt * (4.0 if _hold > 0.0 else 1.2))
	if locked and _duel_k > 0.01:
		# 近身对打：取景中心往对手那边偏一点（对手被打飞得再远，主角也始终在画面近处）；
		# 换位按住期间挪到更靠两人正中，人绕着对手闪到哪一侧都框得住
		var dd: Vector3 = _aim_of(lock) - pivot
		pivot += dd.limit_length(5.0) * (0.3 if legacy_duel else lerpf(0.3, 0.45, _mix_k)) * _duel_k
	# 取景中心跳变（主角瞬步 / 对手瞬身，一帧挪了好几米）：记进 _warp_off，镜头从原处平滑滑过去，不硬跳
	if _duel_k > 0.01 and not legacy_duel:
		if _piv_prev != Vector3.INF and not _warp_since:
			var jump := pivot - _piv_prev
			var jl := jump.length()
			if jl > target.velocity.length() * dt * 1.8 + 1.0 and jl < 25.0:
				_warp_off -= jump
		_piv_prev = pivot
		_warp_off = _warp_off.limit_length(WARP_MAX)
	else:
		_piv_prev = Vector3.INF
	if _thump >= 0.0:
		_thump += dt
		# 当帧沉到底，随后带一点回弹地回到原位
		pivot.y -= _thump_a * exp(-_thump * 9.0) * cos(_thump * 16.0)
		if _thump > 0.6:
			_thump = -1.0
	# 2026-12-02 凡阶 3C：lag = 取景中心慢半拍跟（踏云看得出高度、倒流看得出在退）；跳变太大（换场 / 瞬移 25 米）直接跟上
	var rq_lag := float(req["lag"])
	if rq_lag > 0.005 and _rq_piv != Vector3.INF and _rq_piv.distance_to(pivot) < 25.0:
		_rq_piv = _rq_piv.lerp(pivot, 1.0 - exp(-lerpf(30.0, 2.5, clampf(rq_lag, 0.0, 1.0)) * dt))
		pivot = _rq_piv
	else:
		_rq_piv = pivot
	# 2026-12-07 空战飞扑：取景中心慢半拍（见 FLY_LAG_RATE 那段说明）
	var fly_on := _fly_left > 0.0
	if fly_on:
		_fly_left -= dt
		_fly_since = 0.0
	else:
		_fly_since += dt
	_fly_u = move_toward(_fly_u, 1.0 if fly_on else 0.0, dt / (FLY_IN if fly_on else FLY_OUT))
	var fe := _fly_u * _fly_u * (3.0 - 2.0 * _fly_u) * _fly_pow
	fly_lag = 0.0
	if fly_on or _fly_piv != Vector3.INF:
		if _fly_piv == Vector3.INF or _fly_piv.distance_to(pivot) > 45.0:
			_fly_piv = pivot
		var frate := FLY_LAG_RATE if fly_on else lerpf(FLY_LAG_RATE, FLY_CATCH, clampf(_fly_since / 0.3, 0.0, 1.0))
		_fly_piv = _fly_piv.lerp(pivot, 1.0 - exp(-frate * dt))
		var lag := _fly_piv - pivot
		var fw := -look_basis().z
		var along := clampf(lag.dot(fw), -FLY_LAG_MAX, 1.0)
		var across := (lag - fw * lag.dot(fw)).limit_length(FLY_LAG_SIDE)
		_fly_piv = pivot + fw * along + across
		fly_lag = (_fly_piv - pivot).length()
		pivot = _fly_piv
		if not fly_on and fly_lag < 0.03:
			_fly_piv = Vector3.INF
	pivot += _warp_off
	_warp_since = false
	if locked and duel and legacy_duel:
		if lock_turn and _mouse_idle > 0.25:
			var ld0 := _aim_of(lock) - pivot
			var lh0 := Vector2(ld0.x, ld0.z).length()
			if lh0 > 1.0:
				var w0 := (1.0 - exp(-9.0 * dt)) * lk * clampf((_mouse_idle - 0.25) / 0.2, 0.0, 1.0)
				yaw += wrapf(atan2(-ld0.x, -ld0.z) - yaw, -PI, PI) * w0
				pitch = lerpf(pitch, clampf(atan2(ld0.y, lh0) - 0.05, PITCH_MIN + 0.2, 0.95), w0)
	elif locked and duel:
		_duel_turn(pivot, lk, dt)
	elif locked and lock_turn and _mouse_idle > LOCK_IDLE:
		# 锁定：转向 Boss 的瞄准点（偏航 + 俯仰都转），越久没动鼠标转得越干脆
		var lp: Vector3 = _aim_of(lock)
		var ld := lp - pivot
		var lh := Vector2(ld.x, ld.z).length()
		if lh > 1.0:
			var w := (1.0 - exp(-2.4 * dt)) * lk * clampf((_mouse_idle - LOCK_IDLE) / 0.5, 0.0, 1.0)
			yaw += wrapf(atan2(-ld.x, -ld.z) - yaw, -PI, PI) * w
			if lock_pitch_free:
				var lo_p := lp
				var hi_p := lp
				if lock.has_method("frame_span"):
					var sp: Array = lock.call("frame_span")
					lo_p = sp[0]
					hi_p = sp[1]
				var a_lo := _v_ang(lo_p)
				var a_hi := _v_ang(hi_p)
				var pe := 0.0
				if a_hi < pitch - LOCK_FRAME_V:
					pe = a_hi - (pitch - LOCK_FRAME_V)      # 整个在画面下边外：往下压到高点露出来
				elif a_lo > pitch + LOCK_FRAME_V:
					pe = a_lo - (pitch + LOCK_FRAME_V)      # 整个在画面上边外：往上抬到低点露出来
				var pw := (1.0 - exp(-4.0 * dt)) * lk * clampf((_mouse_idle - LOCK_IDLE) / 0.5, 0.0, 1.0)
				pitch = clampf(pitch + pe * pw, PITCH_MIN, PITCH_MAX)
			else:
				pitch = lerpf(pitch, clampf(atan2(ld.y, lh) - 0.05, PITCH_MIN + 0.2, 0.95), w)
	_shoulder =lerpf(_shoulder, 1.0 if target.st == Player.St.AIR else 0.0, 1.0 - exp(-5.0 * dt))
	# 空战疾行：拉远 + 平移时落后 + 视野放宽，全部乘曲线后的 be
	var bon := air_boost.length() > 0.05
	_boost_u = move_toward(_boost_u, 1.0 if bon else 0.0, dt / (BOOST_IN if bon else BOOST_OUT))
	if bon:
		_boost_dir = _boost_dir.lerp(air_boost, 1.0 - exp(-5.0 * dt))  # 松开后保持最后的方向回位
	var be := _boost_u * _boost_u * (3.0 - 2.0 * _boost_u)
	var pull := be * (BOOST_PULL_F * _boost_dir.y + BOOST_PULL_S * absf(_boost_dir.x))
	var b := view_basis()      # 触屏转动还没播完的部分退回去（没有触屏转动时就是 look_basis）
	var rq_pitch := float(req["pitch"])
	if absf(rq_pitch) > 0.0005:
		b = b * Basis(Vector3.RIGHT, rq_pitch)      # 2026-12-02 凡阶 3C：只歪视角（− = 往下看，机位绕到上方），yaw / pitch 本身不动
	var rq_yaw := float(req["yaw"])
	if absf(rq_yaw) > 0.0005:
		b = Basis(Vector3.UP, rq_yaw) * b           # 2026-12-08：只绕取景中心转视角（雷神蓄力的斜侧越肩），yaw 本身不动
	_req_piv = pivot
	# 空战取景（见 AIR_FOV 那段说明）
	var ak := 0.0 if (air_frame_legacy or legacy_duel) else _duel_k * _duel_k * (3.0 - 2.0 * _duel_k)
	if ak > 0.001 and locked:
		var sep := _aim_of(lock).distance_to(target.center())
		_air_sep = lerpf(_air_sep, clampf(sep * AIR_SEP_K, 0.0, AIR_SEP_MAX), 1.0 - exp(-2.0 * dt))
	else:
		_air_sep = lerpf(_air_sep, 0.0, 1.0 - exp(-2.0 * dt))
	if fe > 0.0005 or ak > 0.001:
		b = b * Basis(Vector3.RIGHT, FLY_LOOK_UP * fe + AIR_LOOK_UP * ak)      # 空战飞扑 / 空战取景：略仰
	# 遁光变焦：在算好的视野上再放宽 vdeg 度，镜头距离按 tan(视野 / 2) 的比例收回来（主体大小不变）
	# 视野和速度线用同一个疾行幅度，省掉同帧第二次求长度。
	var boost_len: float = minf(_boost_dir.length(), 1.0)
	var fov_now := clampf(_fov + _punch + BOOST_FOV * be * boost_len + float(req["fov"]) + FLY_FOV * fe + AIR_FOV * ak, 30.0, 122.0)
	var vdist := 1.0
	var vdeg := clampf(_vz + _vk, 0.0, 1.2) * (14.0 + 24.0 * _fx)
	if vdeg > 0.05 and fov_now < VZ_FOV_MAX:
		var f1 := minf(fov_now + vdeg, VZ_FOV_MAX)
		vdist = tan(deg_to_rad(fov_now) * 0.5) / tan(deg_to_rad(f1) * 0.5)
		fov_now = f1
	var pos := pivot + b * Vector3(1.25 * _shoulder - be * BOOST_LAG_S * _boost_dir.x + float(req["side"]) - (FLY_SIDE * fe + FLY_SIDE_K * fly_lag) * _fly_s + AIR_SIDE * ak, 0.3 + 0.25 * _shoulder - FLY_DROP * fe - AIR_DROP * ak,
			_dist * (1.0 - _push) * (1.0 + 0.12 * _air_k) * (1.0 + pull) * vdist * rq_dist * (1.0 + _air_sep))
	pos = _occlude(pivot, pos, dt)
	# 站着不动时机位、转角、视野都没变，不重写：写一次就要通知整棵子树和渲染那边
	var xf := Transform3D(b, pos)
	if global_transform != xf:
		global_transform = xf
	_eye = pos
	fly_roll = FLY_ROLL * _fly_s * fe
	var tilt := Vector3(sx, sy, sz + float(req["roll"]) - fly_roll)
	if cam.rotation != tilt:
		cam.rotation = tilt      # roll：2026-12-02 凡阶 3C（滑翔压坡 / 冲浪压弯 / 旋风轻摆）；空战飞扑往飞的那一侧压
	if absf(cam.fov - fov_now) > 0.0001:
		cam.fov = fov_now
	if _pf98b_base:
		boost_len = minf(_boost_dir.length(), 1.0)
	blur_strength = maxf(blur_strength, 0.22 * be * boost_len)
	rush_view = rush_k * lerpf(1.0, DUEL_RUSH, _duel_k)
	blur_strength = maxf(blur_strength, 0.75 * rush_view)
	if cine_k > 0.001:
		var e := clampf(cine_k, 0.0, 1.0)
		e = e * e * (3.0 - 2.0 * e)
		global_transform = global_transform.interpolate_with(cine_xf, e)
		cam.fov = clampf(lerpf(cam.fov, cine_fov + _punch, e), 30.0, 122.0)



## 2026-11-21 QA BUG-02：取景中心 → 机位这条线被地形 / 建筑挡住时，把镜头拉到挡住的地方之前：被挡当帧拉近（不会看穿墙），不挡了再按 OCCL_OUT 慢慢退回。
## 采样从取景中心往上 OCCL_HEAD（约头顶）起算，脚边一两格的台阶不会让镜头突然贴脸。演出镜头（cine_k = 1）不管。
func _occlude(from: Vector3, to: Vector3, dt: float) -> Vector3:
	var fn := occl_fn if occl_fn.is_valid() else floor_fn
	var off := to - from
	var full := off.length()
	if not fn.is_valid() or full < 0.01 or cine_k >= 0.999:
		_occ_d = -1.0
		# 演出、短视线等跳过遮挡的分支仍要做最终地面限高。
		return _limit_floor(to)
	var rev := _occ_version(from, to)
	var me := target.global_position if target != null else from
	# 贴墙回缩和最终校验共用同一条视线，避免在窄缝里每退一步都重复除法。
	var dir := off / full
	var allow := full
	if rev >= 0 and rev == _occ_rev and occl_step == _occ_step and from.distance_squared_to(_occ_at[0]) < OCC_SAME \
			and to.distance_squared_to(_occ_at[1]) < OCC_SAME and me.distance_squared_to(_occ_at[2]) < OCC_SAME:
		if _occ_allow >= 0.0:
			allow = _occ_allow
	else:
		allow = _occ_scan(fn, from, to, full, dir)
		_occ_rev = rev
		_occ_step = occl_step
		_occ_at[0] = from
		_occ_at[1] = to
		_occ_at[2] = me
		_occ_allow = allow if allow != full else -1.0
	var k := 1.0 - exp(-OCCL_OUT * dt)
	if allow < full - 0.01:
		_occ_d = allow if (_occ_d < 0.0 or allow < _occ_d) else lerpf(_occ_d, allow, k)
	elif _occ_d >= 0.0:
		# 不挡了：从拉近的位置慢慢退回（平时拉远拉近不受这里影响，_occ_d = -1）
		_occ_d = lerpf(_occ_d, full, k)
		if _occ_d >= full - 0.05:
			_occ_d = -1.0
	# 最后再核一遍：不管是没挡、拉近，还是正在慢慢退回，机位只要会被下面「不低于地面」顶起 1 米以上（落在方块柱的交角、窄缝边上），
	# 就沿视线往里收到不会被顶的地方（以前这一帧会被顶上崖顶，下一帧又掉下来）
	var ff2 := floor_fn if floor_fn.is_valid() else fn
	var d_now := full if _occ_d < 0.0 else minf(_occ_d, full)
	var moved := false
	# 末次复核常落在最终机位，保留本次查询即可，跨帧或更换地块后必须重算。
	var c2 := Vector3.INF
	var floor_y := 0.0
	while d_now > 0.3:
		c2 = from + dir * d_now
		floor_y = float(ff2.call(c2.x, c2.z)) + FLOOR_GAP
		if floor_y <= c2.y + 1.0:
			break
		d_now -= 0.2
		moved = true
	if moved:
		_occ_d = maxf(d_now, 0.3)
	var pos := to if _occ_d < 0.0 or _occ_d >= full - 0.01 else from + dir * _occ_d
	return _limit_floor(pos, c2, floor_y)


## 场景版本。关卡没给 occl_rev 时一直是 -1，等于每帧都重算
func _occ_version(from: Vector3, to: Vector3) -> int:
	if occl_fn != _occ_fn:
		_occ_fn = occl_fn
		_occ_rev = -1
		_occ_off = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
		var who := occl_fn.get_object() if occl_fn.is_valid() and not _occ_off else null
		_occ_march = Callable(who, &"occl_march") if who != null and who.has_method(&"occl_march") else Callable()
		# 城里的看穿层（cl_wall.gd）接管 occl_fn 后只认地形、瓦砾和山体，自己没有版本号：问它那一关要。关卡的版本管得更宽，不会漏
		var by := who
		if who != null and not who.has_method(&"occl_rev"):
			var lv: Variant = who.get(&"level")
			by = lv as Object if is_instance_valid(lv) else null
		_occ_ask = Callable(by, &"occl_rev") if by != null and by.has_method(&"occl_rev") else Callable()
		_occ_free = Callable(by, &"occl_clear") if by != null and by != who and occl_fn.get_method() == &"_cam_h" and by.has_method(&"occl_clear") else Callable()
	return int(_occ_ask.call(from, to)) if _occ_ask.is_valid() else -1


## 沿「取景中心 → 机位」采样，返回镜头能退到多远（没挡 = full）
func _occ_scan(fn: Callable, from: Vector3, to: Vector3, full: float, dir: Vector3) -> float:
	var start := from + Vector3(0.0, OCCL_HEAD, 0.0)
	var soff := to - start
	var n := clampi(int(full / occl_step), 8, int(16.0 / occl_step))     # 每 occl_step 米采一个点（方块 1 米一格时 0.25，交角处不漏）
	var first := 1
	if _occ_march.is_valid():
		# 脚下那格只会把挡住改判成不挡。先不管它走一遍，一个点都没挡就不用再问脚下
		first = int(_occ_march.call(start, soff, n, OCCL_MARGIN, from, 0.0, false))
		if first <= 0:
			return full
	elif not _pf98b_base:
		if _occ_free.is_valid() and bool(_occ_free.call(start, to, OCCL_MARGIN)):
			return full
		# 没有整条线的入口也一样：先逐点找第一个挡住的，一路通就不用问脚下、也不用进下面那圈
		while first <= n:
			var q0 := start + soff * (float(first) / float(n))
			if float(fn.call(q0.x, q0.z)) > q0.y - OCCL_MARGIN:
				break
			first += 1
		if first > n:
			return full
	# 主城的实心格是 2 米一格、比楼的实际墙面大一圈，主角贴墙站时自己脚下那格也可能被记成实心：那一格当可通行
	var own := float(fn.call(from.x, from.z))
	var own_solid := own > from.y
	var allow := full
	if own_solid and _occ_march.is_valid():
		first = int(_occ_march.call(start, soff, n, OCCL_MARGIN, from, own, true))
		if first <= 0:
			return full
	for i in range(first, n + 1):
		var t := float(i) / float(n)
		var q := start + soff * t
		# 遮挡采样循环通常要跑几十次，直接在循环里判同一条规则，省去逐点的脚本调用。
		var hit: bool
		if _occ_march.is_valid():
			hit = true      # 整条线已经走过，第一个点就是挡住的那个
		elif _pf98b_base:
			hit = _occ_hit(fn, q, OCCL_MARGIN, from, own, own_solid)
		else:
			var h: float = float(fn.call(q.x, q.z))
			hit = not (own_solid and absf(h - own) < 0.01 and Vector2(q.x - from.x, q.z - from.z).length() < 2.0) \
					and h > q.y - OCCL_MARGIN
		if hit:
			allow = maxf(full * float(i - 1) / float(n) - 0.25, OCCL_MIN)
			# 贴墙 / 窄缝里：机位落在地面高度函数比它还高的格子上时，下面「不低于地面」会把镜头一帧顶上崖顶 —— 继续往里收到不会被顶的地方。
			# 只按 floor_fn 判：主城的楼不在 floor_fn 里（不会被顶），它的实心格又比楼的实际墙面大一圈，按 occl_fn 判会把镜头收进主角身体里
			var ff := floor_fn if floor_fn.is_valid() else fn
			while allow > 0.3:
				var c := from + dir * allow
				if float(ff.call(c.x, c.z)) + FLOOR_GAP <= c.y:
					break
				allow -= 0.2
			break
	return allow


# 只复用完全相同的水平坐标。距离还原有浮点误差，窄缝触底时也可能已退到另一个点。
func _limit_floor(pos: Vector3, sample := Vector3.INF, floor_y := 0.0) -> Vector3:
	pos.y = maxf(pos.y, 0.25)
	if floor_fn.is_valid():
		if _pf98b_base or pos.x != sample.x or pos.z != sample.z:
			floor_y = float(floor_fn.call(pos.x, pos.z)) + FLOOR_GAP
		pos.y = maxf(pos.y, floor_y)
	return pos



## 这个点挡不挡镜头：这一格挡镜头的最高处比它还高（差 margin 以内也算挡）。主角自己站的、被记成实心的那一格（主城粗格子）不算
func _occ_hit(fn: Callable, q: Vector3, margin: float, from: Vector3, own: float, own_solid: bool) -> bool:
	var h := float(fn.call(q.x, q.z))
	if own_solid and absf(h - own) < 0.01 and Vector2(q.x - from.x, q.z - from.z).length() < 2.0:
		return false
	return h > q.y - margin


func _aim_of(n: Node3D) -> Vector3:
	return n.call("aim_point") if n.has_method("aim_point") else n.global_position


## 判换位：两人的水平方位一帧里转过 SWAP_JUMP 以上（对手瞬身绕到背后、主角瞬步绕身），或主角一帧挪了远超速度能走的距离（瞬移）
func _track_swaps(opp: Node3D, dt: float) -> void:
	_hold = maxf(_hold - dt, 0.0)
	_calm += dt
	if opp == null or not is_instance_valid(opp):
		_ax_prev = 99.0
		_tp_prev = Vector3.INF
		_yaw_v = 0.0
		_swing = 0.0
		return
	var swapped := false
	var d := _aim_of(opp) - target.center()
	d.y = 0.0
	var dl := d.length()
	if dl > 1.2 and dl < 18.0:
		var ax := atan2(-d.x, -d.z)
		if _ax_prev < 98.0:
			var dax := absf(wrapf(ax - _ax_prev, -PI, PI))
			_ax_acc = _ax_acc * exp(-dt / 0.15) + dax
			if dax > SWAP_JUMP or _ax_acc > 1.3:
				swapped = true
				_ax_acc = 0.0
		_ax_prev = ax
	elif dl >= 18.0:
		_ax_prev = 99.0
	# 贴得太近（< 1.2 米）时方位不可信：先不更新，等它从哪一边出来再比
	var p := target.global_position
	if _tp_prev != Vector3.INF:
		var moved := p.distance_to(_tp_prev)
		if moved > target.velocity.length() * dt * 2.0 + 1.6 and moved < 25.0:
			swapped = true
	_tp_prev = p
	if swapped:
		if _hold <= 0.0:
			_swing = 0.0
		_hold = DUEL_HOLD
		_calm = 0.0
		swaps += 1


## 近身斗法的自动转向（见 DUEL_HOLD 那段说明）：按住期间只保证对手不出画面；缓下来后有死区、有角速度上限地绕回主角身后
func _duel_turn(pivot: Vector3, lk: float, dt: float) -> void:
	var w := clampf((_mouse_idle - 0.25) / 0.2, 0.0, 1.0) * lk if lock_turn else 0.0
	_free_t = maxf(_free_t - dt, 0.0)
	if w <= 0.0 or _free_t > 0.0:
		# 玩家自己在拖镜头（或演示固定机位、正在御风突进）：不抢
		_yaw_v = 0.0
		_swing = 0.0
		return
	var lp := _aim_of(lock)
	var d := lp - target.center()
	var dh := Vector2(d.x, d.z).length()
	var err := 0.0
	var perr := 0.0
	if _hold > 0.0:
		# 按住：谁快出画面了才推着转；两个人往两边都出画时先保主角
		var lv: Vector3 = lock.call("velocity") if lock.has_method("velocity") else Vector3.ZERO
		var eo := _frame_err(lp + lv.limit_length(60.0) * FRAME_LEAD)
		var ep := _frame_err(target.center() + target.velocity.limit_length(60.0) * FRAME_LEAD)
		err = _pick_err(ep.x, eo.x)
		perr = _pick_err(ep.y, eo.y)
		if perr == 0.0:
			# 都在框里：俯仰慢慢回到舒服的仰角（看离镜头远的那一个人的高低）——
			# 上下转不会造成左右来回甩，不用按住；不回的话砸地时压低的镜头会一直俯视着打
			var far_p := lp if lp.distance_squared_to(_eye) > target.center().distance_squared_to(_eye) else target.center()
			var ce := _comfort_pitch(far_p, pivot) - pitch
			perr = signf(ce) * maxf(absf(ce) - 0.1, 0.0) * 0.5
	elif dh > 1.0:
		var e := wrapf(atan2(-d.x, -d.z) - yaw, -PI, PI)
		if _swing == 0.0 and absf(e) > SWING_COMMIT:
			var now := Time.get_ticks_msec() * 0.001
			if absf(_yaw_v) > 1.0:
				_swing = signf(_yaw_v)
			elif _swing_last != 0.0 and now - _swing_at < 4.0:
				_swing = _swing_last     # 前后来回换位：几秒内的第二次大转照上一次的方向接着绕，不左一下右一下
			else:
				_swing = signf(e)
			_swing_last = _swing
			_swing_at = now
		if _swing != 0.0:
			if absf(e) < 1.2:
				_swing = 0.0
			elif signf(e) != _swing:
				if absf(e) > 2.9:
					e += _swing * TAU     # 正对背后附近（两边差不多远）：照定下的方向接着转，不掉头
				else:
					_swing = signf(e)     # 明显是另一边近：走近的那边
		var dead := lerpf(DUEL_DEAD, DUEL_DEAD_MIN, clampf(_calm / DUEL_SETTLE, 0.0, 1.0))
		err = signf(e) * maxf(absf(e) - dead, 0.0)
		var pe := _comfort_pitch(lp, pivot) - pitch
		perr = signf(pe) * maxf(absf(pe) - PITCH_DEAD, 0.0)
	var hk := _hold > 0.0
	var vmax := FRAME_VMAX if hk else DUEL_VMAX
	_yaw_v = move_toward(_yaw_v, clampf(err * (FRAME_K if hk else DUEL_K), -vmax, vmax) * w, DUEL_ACC * (2.0 if hk else 1.0) * dt)
	yaw += _yaw_v * dt
	pitch = clampf(pitch + perr * (1.0 - exp(-(FRAME_K * 2.0 if hk else PITCH_K) * dt)) * w, PITCH_MIN, PITCH_MAX)


## 点 p 偏出跟随机位正前方多少（按上一帧机位算）：x 水平（超过 DUEL_FRAME 的部分）、y 竖直（超过 FRAME_V 的部分），在框内为 0
func _frame_err(p: Vector3) -> Vector2:
	var o := p - _eye
	var oh := Vector2(o.x, o.z).length()
	if oh < 1.0:
		return Vector2.ZERO
	var a := wrapf(atan2(-o.x, -o.z) - yaw, -PI, PI)
	var va := atan2(o.y, oh) - pitch
	return Vector2(signf(a) * maxf(absf(a) - DUEL_FRAME, 0.0), signf(va) * maxf(absf(va) - FRAME_V, 0.0))


## 从上一帧的跟随机位看 p 的仰角（弧度，向上为正）
func _v_ang(p: Vector3) -> float:
	return atan2(p.y - _eye.y, maxf(Vector2(p.x - _eye.x, p.z - _eye.z).length(), 1.0))


## 主角 / 对手各自要转多少才回到框里：同一边取大的，分在两边先顾主角
static func _pick_err(mine: float, theirs: float) -> float:
	if mine == 0.0:
		return theirs
	if theirs == 0.0 or signf(mine) != signf(theirs):
		return mine
	return mine if absf(mine) > absf(theirs) else theirs


## 从取景中心看 p 的舒服仰角：略微俯视，对手在上 / 在下时跟着抬 / 压（近处不按真实角度压到垂直）
func _comfort_pitch(p: Vector3, pivot: Vector3) -> float:
	var h := Vector2(p.x - pivot.x, p.z - pivot.z).length()
	return clampf(atan2(p.y - pivot.y, maxf(h, 2.5)) - 0.08, PITCH_MIN + 0.2, 0.95)     # 上限同改之前：被挑飞到头顶几十米也框得住
