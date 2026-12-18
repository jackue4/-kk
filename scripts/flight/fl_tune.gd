extends RefCounted
## 超能飞行 · 调参表（2026-12-14 FL-01）。手感在 fl_ctl.gd，画面在 fl_fx.gd，设计 _tasks/flight/DESIGN.md。
## 所有数字集中在这里；改段位档只动 TIERS 的一行。故意不写 class_name：用 preload 引用。

# ---------- 手感 ----------
const ACC_T := 1.15            # 从悬停推到巡航速度大约要多久（秒）
const ACC_T_BURN := 0.9        # 巡航速度再推到加力极速要多久
const ACC_MIN := 0.22          # 快到顶时推力剩几成（不然最后一点速度永远到不了）
const DRAG := 1.5              # 松手：每秒按这个比例掉速（越快掉得越多，先急后缓）
const DRAG_LIN := 5.0          # 松手：另外每秒固定再掉这么多（米 / 秒），收到悬停
const BRAKE := 4.2             # 往后拉 = 空中急刹：掉速的比例
const TURN_SLOW := 7.5         # 慢速时每秒能拐多少弧度（几乎指哪飞哪）
const TURN_FAST := 2.3         # 极速时每秒能拐多少弧度（要画弧线）
const TURN_BLEED := 1.3        # 急拐掉速：方向差 180° 时每秒掉这个比例
const PRECISE := 0.3           # 速度不到巡航的这么多成：悬停档，前后左右都能平移
const DIVE_GAIN := 0.2         # 往下俯冲：极速多这么多成
const CLIMB_LOSS := 0.3        # 垂直爬升：推力少这么多成
const LAUNCH_K := 0.38         # 起飞冲出去那一下的速度（占巡航速度）
const LAUNCH_HOLD := 0.55      # 起飞后这么久内不给方向也不掉速
const BANK_MAX := 0.75         # 拐弯时身体最多侧倾多少弧度
const BURN_KICK := 0.14        # 按下加力那一下先蹿出去多少（占巡航速度）：不等推力慢慢顶上去，手上先有「踩下去了」的反馈
const BURN_KICK_CD := 1.0      # 这一蹿至少隔多久才再给（别靠连点刷速度）
const CRASH_SPD := 22.0        # 撞墙时快过这个速度：算「撞上了」（震一下、停一拍）
const CRASH_STUN := 0.28       # 撞墙后多久推不动

# ---------- 起飞蹬地 / 落地砸地（fl_impact.gd；2026-12-14 FL-02）----------
const TK_CROUCH := 0.16        # 起飞前下蹲蓄力多久（秒）：先收一下再炸出去，才有「蹬」的感觉
const TK_RISE := 0.36          # 蹬地后冲到顶的时间尺度（前一小半就冲完大半高度；实际冲到八成就转入飞行，不在顶上飘）
const TK_RISE_ADD := 1.5       # 蹬地比段位表的 rise 再多冲这么高（米）：低段位 rise 只有 2 ~ 3 米，太矮看不出是蹬出去的
const TK_AIR_K := 0.6          # 半空里起飞（跳起来再按飞）：没地可蹬，冲的高度打这么多折
const TK_LAG := 2.4            # 蹬地那一下镜头最多慢人这么多米（CameraRig.RISE_LAG 同值，改这里记得改那边）
const LAUNCH_K_HELD := 0.62    # 推着方向起飞：到顶直接朝那个方向冲出去的速度（占巡航速度）
const PUNCH_LO := 0.7          # 冲击力度：最低段位（觉醒者）
const PUNCH_HI := 1.7          # 　　　　　最高段位（神格者）；中间线性
const SLAM_HOLD := 0.24        # 砸地后三点落地的姿势按住多久（秒）
const SLAM_UP := 0.62          # 从触地到完全站直一共多久
const LAND_V := 22.0           # 自己掉下来（低空按落 / 蓝耗尽）：触地速度到这个数算最重的一档落地
## 砸地的冲击波（FL-03）：落点周围的敌人挨一下、往外上方震飞。只有俯冲砸地有，自己掉下来的落地没有
const SLAM_R0 := 2.5           # 范围（米）= SLAM_R0 + SLAM_R_K × 力度（力度见 punch：觉醒者 0.8 上下 → 约 5 米，神格者 1.95 → 约 8 米；比画面上最外一圈冲击环略小）
const SLAM_R_K := 3.0
const SLAM_H := 3.0            # 上下各管这么高（米，另加目标体型）：飞在头顶上的不算
const SLAM_DMG := 1.5          # 伤害 = 段位基础伤害（realm["dmg"]，含觉醒加成）× 这个数 × 俯冲多猛（0.8 ~ 1.15）× 离落点多近
const SLAM_EDGE := 0.5         # 　　　　范围边上的打几折（落点正中 = 1）
const SLAM_KB := 14.0          # 击退速度（米 / 秒）= SLAM_KB + SLAM_KB_K × 力度，边上按 SLAM_EDGE 同样打折（小怪被震飞；Boss 只吃伤害和短硬直）
const SLAM_KB_K := 8.0
const SLAM_KB_UP := 0.75       # 　　　　往外的同时往上抬多少（1 = 45 度）
const SLAM_STUN := 0.9         # 　　　　挨了之后硬直多久（秒）
## 飞行中的闪现（FL-03）：人形音爆突进，不留残影
const DASH_HEAT := 0.6         # 突进那一下身前的燃烧顶到多少（封顶在这个段位烧得起来的上限）
const AIR_DASH_HEAT := 0.45    # 空战里长按「闪」的自由冲刺：身前的燃烧顶到多少（同样封顶在段位上限）
const DASH_LINE_STEP := 2.2    # 沿途每冲过这么远甩一道速度线（米）
const HAPTIC := true           # 起飞 / 落地那一下手机震一下、手柄抖一下

# ---------- 燃烧（heat 0 ~ 1：气流 → 点燃 → 整团燃烧）----------
const HEAT_FROM := 0.5         # 速度到巡航的这么多成开始起热
const HEAT_UP := 1.6           # 每秒最多升多少
const HEAT_DOWN := 0.9         # 每秒最多降多少（慢下来以后还烧一会儿）
const IGNITE := 0.36           # heat 过了这个数算「点燃」：鼻锥出火、播一次音爆
const BLAZE := 0.72            # 过了这个数算「整团燃烧」
const BOOM_REARM := 0.2        # heat 掉回这个数以下，下一次点燃才再播音爆

# ---------- 耗蓝（每秒占蓝条上限的比例；起飞 / 撞楼是一次性的）----------
const MP_TAKEOFF := 0.03
const MP_HOVER := 0.005
const MP_CRUISE := 0.02
const MP_BURN := 0.055
const MP_RAM := 0.02
const MP_NEED := 0.06          # 蓝不到这么多：起飞不了
const MP_BURN_NEED := 0.04     # 蓝不到这么多：开不了加力
const MP_WARN := 0.18          # 飞行中蓝掉到这以下提示一次

# ---------- 撞穿建筑 ----------
const RAM_TIER := 2            # 第几个段位起能撞穿建筑（0 起算：2 = 共鸣者）
const RAM_SPD_K := 0.55        # 要飞到巡航速度的这么多成才撞得穿
const RAM_SPD_MIN := 24.0      # 且不低于这个速度（米 / 秒）
const RAM_PROBE := 1.3         # 往前多探这么远（米），赶在关卡的挡墙之前把洞开出来
const RAM_MAX_STEPS := 3       # 一帧最多连开几个洞（极速时一帧能飞好几米）

## 段位档（下标 = 段位：觉醒者 掌控者 共鸣者 超限者 领域者 支配者 规则者 超越者 神格者）
##   heat   这一档烧得起来的上限（0.3 只有气流、0.55 鼻锥一点火、1 整团燃烧）
##   size   燃烧罩 / 尾焰的大小倍率
##   boom   音爆、镜头冲击的强度（0 = 不放：低段位平稳加速）
##   ram    撞击力度（0 = 撞不穿）   ram_r 撞出来的洞半径（米）   keep 撞穿一下还剩几成速度
##   cam    烧到最旺时镜头再往后拉多少（占基础距离的倍数；CameraRig.fly_pull）：段位越高拉得越远，看得清整团火、速度感也更强
##   pal    燃烧的配色（PALS 的下标）：越高段位温度越高，橙红 → 金白 → 蓝白 → 紫白 → 白金
const TIERS := [
	{"heat": 0.30, "size": 0.80, "boom": 0.0, "ram": 0.0, "ram_r": 0.0, "keep": 0.0, "cam": 0.00, "pal": 0},
	{"heat": 0.55, "size": 0.90, "boom": 0.45, "ram": 0.0, "ram_r": 0.0, "keep": 0.0, "cam": 0.15, "pal": 1},
	{"heat": 0.82, "size": 1.00, "boom": 0.65, "ram": 0.85, "ram_r": 2.3, "keep": 0.55, "cam": 0.30, "pal": 1},
	{"heat": 0.92, "size": 1.14, "boom": 0.8, "ram": 1.0, "ram_r": 2.6, "keep": 0.68, "cam": 0.45, "pal": 1},
	{"heat": 1.00, "size": 1.28, "boom": 0.9, "ram": 1.2, "ram_r": 3.0, "keep": 0.78, "cam": 0.65, "pal": 2},
	{"heat": 1.00, "size": 1.42, "boom": 1.0, "ram": 1.45, "ram_r": 3.4, "keep": 0.86, "cam": 0.85, "pal": 3},
	{"heat": 1.00, "size": 1.58, "boom": 1.1, "ram": 1.7, "ram_r": 3.9, "keep": 0.92, "cam": 1.05, "pal": 4},
	{"heat": 1.00, "size": 1.76, "boom": 1.2, "ram": 2.0, "ram_r": 4.4, "keep": 0.96, "cam": 1.30, "pal": 5},
	{"heat": 1.00, "size": 1.95, "boom": 1.3, "ram": 2.3, "ram_r": 5.0, "keep": 1.0, "cam": 1.50, "pal": 6},
]

## 燃烧配色：[白芯, 焰色, 焰身, 墨边]（硬色阶四段，同 dragon_fire.gdshader 的画法）
const PALS := [
	[Color(1.0, 1.0, 1.0), Color(0.86, 0.93, 1.0), Color(0.62, 0.76, 0.95), Color(0.25, 0.36, 0.58)],      # 0 气流：白 / 淡蓝
	[Color(1.0, 0.97, 0.82), Color(1.0, 0.74, 0.2), Color(1.0, 0.36, 0.08), Color(0.42, 0.07, 0.03)],      # 1 橙红
	[Color(1.0, 1.0, 0.92), Color(1.0, 0.88, 0.36), Color(1.0, 0.52, 0.1), Color(0.5, 0.12, 0.02)],        # 2 金白
	[Color(1.0, 1.0, 1.0), Color(0.72, 0.95, 1.0), Color(0.16, 0.6, 1.0), Color(0.03, 0.12, 0.42)],        # 3 蓝白
	[Color(1.0, 1.0, 1.0), Color(0.78, 0.82, 1.0), Color(0.46, 0.34, 1.0), Color(0.12, 0.05, 0.42)],       # 4 蓝紫
	[Color(1.0, 1.0, 1.0), Color(0.96, 0.78, 1.0), Color(0.86, 0.28, 1.0), Color(0.3, 0.03, 0.4)],         # 5 紫白
	[Color(1.0, 1.0, 1.0), Color(1.0, 0.96, 0.72), Color(1.0, 0.76, 0.22), Color(0.55, 0.26, 0.02)],       # 6 白金
]


static func tier(idx: int) -> Dictionary:
	return TIERS[clampi(idx, 0, TIERS.size() - 1)]


static func pal(idx: int) -> Array:
	return PALS[clampi(int(tier(idx)["pal"]), 0, PALS.size() - 1)]


## 这个段位起飞蹬地 / 落地砸地的力度（PUNCH_LO ~ PUNCH_HI）：地裂多大、尘浪多高、镜头震多狠都按它放大
static func punch(idx: int) -> float:
	return lerpf(PUNCH_LO, PUNCH_HI, clampf(float(idx) / float(TIERS.size() - 1), 0.0, 1.0))


## 这个段位飞行撞不撞得穿建筑
static func can_ram(idx: int) -> bool:
	return float(tier(idx)["ram"]) > 0.0


## 速度 → 这一档该烧到多热（0 ~ 这一档的上限）。ratio = 当前速度 / 巡航速度，boost = 加力极速是巡航的几倍
static func heat_for(idx: int, ratio: float, boost: float) -> float:
	var cruise := smoothstep(HEAT_FROM, 1.0, ratio) * 0.7
	var burn := smoothstep(1.0, maxf(boost, 1.05), ratio) * 0.3
	return minf(cruise + burn, 1.0) * float(tier(idx)["heat"])
