extends RefCounted
## 雷神宙斯 · 叶子脚本（2026-12-07，设计 _tasks/inherit/leishen_zeus/DESIGN.md v2）：只放常量 + 三个不带状态的小工具。
## 规矩：这个文件自己不 preload 任何东西；kit 和所有模块都 `const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")`。
##       模块之间、模块对 kit 一律不 preload（互相通过 kit 的公开函数说话）。数字只在这里改，别在模块里再写一份。
## 目录（按组）：
##   一、基本（id / 前缀 / 路径 / 模块名 / 帧序 / 招式 id / 招式归哪个模块）
##   二、联机画面号（FX_* 偏移 + 每个号的 roll 子类型 + 远端寿命上限 + 号段归属表）+ roll(…) / unroll(…)
##   三、主矛六态（SP_*）+ 转移表用的数字
##   四、两个时钟 / 输入
##   五、3C：雷闪 / 雷影 / 回闪 / 影矛 / 镜头 / 触屏
##   六、普攻五式（S1 追矛 召矛 S2 S3 S4 S5）
##   七、蓄力（凝雷 · 贯空）+ 裂隙
##   八、雷桩
##   九、四招（E Z Q R）
##   十、觉醒（雷暴天穹 + 觉醒四招 + 自动天罚）
##   十一、终结（神王裁决）+ 登场演出
##   十二、两本账（麻痹 / 伤害 / chip 限流）
##   十三、命中属性表 HIT（kit.hit(e, IDS.HIT["s1"]) 这样用，kit 会自己 duplicate）
##   十四、占位（脚手架的四招一圈判定：各模块写完真机制就删）
##   十五、软调用小工具 scr / soft（静态函数里也能用：remote_fx / warm_nodes）
## 故意不写 class_name。

# ================================================================ 一、基本

const ID := "leishen_zeus"
const PX := "lz48_"
const NODE := "LeishenZeusKit"
const DIR := "res://scripts/inherit/leishen_zeus/"
const KIT_PATH := "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd"
const DUR := 18.0
const CD := 40.0
const WEAK := 1.5

## 模块名（文件 = DIR + "lz_" + 名 + ".gd"，都是 RefCounted，_init(kit, player)）
const MODS := ["m1", "charge", "blink", "anchor", "skills", "sky", "final"]
## 用到才 load 的模块（开机预热不读它们；登场演出里读）
const MODS_LAZY := ["final"]
## kit._tick 的固定帧序：ledger → blink → 【主矛状态机】→ m1 → charge → skills → sky → final → anchor
const TICK_HEAD := ["blink"]
const TICK_TAIL := ["m1", "charge", "skills", "sky", "final", "anchor"]
## 各种「取第一个」的顺序
const ORDER_CAM := ["final", "m1", "charge", "skills", "blink", "sky"]
const ORDER_DRIVE := ["final", "m1", "charge", "skills", "blink", "sky"]
const ORDER_HURT := ["final", "skills", "m1", "charge", "blink", "sky"]
const ORDER_INPUT := ["final", "skills", "charge", "m1", "blink", "sky", "anchor"]
const ORDER_ALL := ["final", "m1", "charge", "skills", "blink", "sky", "anchor"]
## 画面脚本（软调用的名字 → 文件；kit.vfx / post / node_script 用）
const SCRIPTS := {
	"vfx": "lz_vfx.gd", "post": "lz_post.gd", "spear": "lz_spear.gd", "shade": "lz_shade.gd", "tear": "lz_tear.gd", "rod": "lz_rod.gd",
	"look": "look_leishen_zeus.gd", "pal": "lz_pal.gd", "cine": "lz_cine.gd", "ledger": "lz_ledger.gd",
	# 2026-12-14 全远程重构（DESIGN_v3_ranged.md）：m1 / skills 换成新模块。改回 v2 = 这两项指回 "lz_m1.gd" / "lz_skills.gd"（老文件留着没删）
	"m1": "lz_m1r.gd", "charge": "lz_charge.gd", "blink": "lz_blink.gd", "anchor": "lz_anchor.gd", "skills": "lz_skr.gd", "sky": "lz_sky.gd", "final": "lz_final.gd",
	"rfx": "lz_rfx.gd", "shots": "lz_shots.gd", "host": "lz_host.gd", "grand": "lz_grand.gd",
}
## 开机预热（HeroFx.warm → kit.warm_nodes）读哪些脚本的 warm_nodes，节点由 HeroFx 摆到镜头前编一遍着色器
const WARM_BOOT := ["vfx", "post", "spear", "shade", "rod", "look", "m1", "charge", "blink", "anchor", "skills", "sky"]
## 懒加载（DESIGN 第十二节）：开机不读；吃下去 0.5 秒后（登场演出里）kit 只把脚本读进来。它们的 warm_nodes 没人替你调 ——
## 要预编着色器由 lz_final.cine_fx 在登场演出里自己摆（kit.node_script("tear").call("warm_nodes") 这样拿节点）
const WARM_LAZY := ["final", "cine", "tear"]

## 招式 id（def.moves 的键；查不到的 id 会悄悄变成冲拳，一字不能差）
const MV_EAT := "lz48_eat"
const MV_AWK := "lz48_awk"
const MV_S1 := "lz48_m1a"
const MV_FETCH := "lz48_fetch"
const MV_S2 := "lz48_m1b"
const MV_S3 := "lz48_m1c"
const MV_S4 := "lz48_m1d"
const MV_S5 := "lz48_m1e"
const MV_CHG := "lz48_chg"         # 蓄力空壳长招（不带霸体）
const MV_CHG2 := "lz48_chg2"       # 同一招带霸体的版本：二档起换成它（air._atk / move_id 直接换，_t 不动）
const MV_E := "lz48_e"
const MV_Z := "lz48_z"
const MV_Q := "lz48_q"
const MV_R := "lz48_r"
const MV_AE := "lz48_ae"
const MV_AZ := "lz48_az"
const MV_AQ := "lz48_aq"
const MV_AR := "lz48_ar"           # 终结：一条长招接住玩家
## 四招 [平时, 觉醒]
const MV := [["lz48_e", "lz48_ae"], ["lz48_z", "lz48_az"], ["lz48_q", "lz48_aq"], ["lz48_r", "lz48_ar"]]
## 招式归哪个模块：kit 的 _layer_fx / _layer_proj 先叫它（没加载的先加载），再转给其它模块
const MOVE_OWNER := {
	"lz48_eat": "final", "lz48_awk": "sky",
	"lz48_m1a": "m1", "lz48_fetch": "m1", "lz48_m1b": "m1", "lz48_m1c": "m1", "lz48_m1d": "m1", "lz48_m1e": "m1",
	"lz48_chg": "charge", "lz48_chg2": "charge",
	"lz48_e": "skills", "lz48_z": "skills", "lz48_q": "skills", "lz48_r": "skills",
	"lz48_ae": "skills", "lz48_az": "skills", "lz48_aq": "skills", "lz48_ar": "final",
	# 2026-12-14 全远程重构的新招（普攻二~五段 + 新四招 + 觉醒 E Z Q）
	"lz48_n2": "m1", "lz48_n3": "m1", "lz48_n4": "m1", "lz48_n5": "m1",
	"lz48_re": "skills", "lz48_rz": "skills", "lz48_rq": "skills", "lz48_rr": "skills",
	"lz48_rae": "skills", "lz48_raz": "skills", "lz48_raq": "skills",
}
## 姿势序列名（poses_leishen_zeus.gd，名字定死；不是招式的那几条要 rig.play 显式切）
const SEQ_CHG_FIRE := "lz48_chg_fire"
const SEQ_Z_END_A := "lz48_z_end_a"
const SEQ_Z_END_B := "lz48_z_end_b"
const SEQ_Z_END_C := "lz48_z_end_c"
const SEQ_Q_CTR := "lz48_q_ctr"
const SEQ_FIN_RISE := "lz48_fin_rise"
const SEQ_FIN_HOLD := "lz48_fin_hold"
const SEQ_FIN_THROW := "lz48_fin_throw"
const SEQ_FIN_LAND := "lz48_fin_land"
const SEQ_BLINK := "lz48_blink"

# ================================================================ 二、联机画面号（HeroFx.send 的 kind = FX0 + 偏移；一共 30 个）

const FX0 := 2440                  # = inherit_defs.fx_range("leishen_zeus")[0]
const FX_N := 30
## 模块里一律用「偏移」：kit.fx_send(IDS.FX_THROW, pos, dir, IDS.roll(子类型, 值, 觉醒))；
## 远端 static remote_fx(off, pos, dir, roll, col) 收到的也是偏移。每个包自带画面所需的全部位置（远端找不到对应物件就按包里的位置直接画）。
const FX_BLINK := 0        # 雷闪：pos 旧位置（雷影留在这）/ dir = 新位置 − 旧位置 / 子类型 BLINK_* / 值 = 雷影寿命 ×10
const FX_SHADE_USE := 1    # 雷影：pos 雷影位置 / dir = 目标点 − 雷影 / 子类型 SHADE_*
const FX_THROW := 2        # 掷矛：pos 起点 / dir = 终点 − 起点 / 子类型 THROW_* / 值 = 速度 ÷ 2（米/秒）
const FX_STICK := 3        # 主矛落定：pos 矛的位置 / dir 矛的朝向 / 子类型 STICK_* / 值 = 麻痹秒 ×10
const FX_RUSH := 4         # S2 / 追矛：pos 起点 / dir = 终点 − 起点 / 子类型 RUSH_*
const FX_MELEE := 5        # S3 / S4：pos 命中点 / dir 方向 / 子类型 0~4 = S3 第几下，MELEE_KICK / MELEE_BACK
const FX_FORM := 6         # 凝矛：pos 掌前 / dir 朝向 / 子类型 FORM_* / 值 = 档位
const FX_FIRE := 7         # 蓄力出手：pos 起点 / dir = 折点 − 起点 / 子类型 = 档位 1~3 / 值 = 速度 ÷ 2
const FX_FIRE2 := 8        # 下劈段：pos 折点 / dir = 落点 − 折点 / 子类型 = 档位 1~3
const FX_ROD := 9          # 雷桩：pos 桩 / dir 矛的朝向 / 子类型 ROD_* / 值 = 寿命秒 ×10（≤ 65）
const FX_E_MARK := 10      # E 预警圈：pos 落点 / 子类型 E_MAIN / E_SIDE / 值 = 半径 ×10
const FX_E_STRIKE := 11    # E 落雷：pos 落点 / 子类型 E_MAIN / E_SIDE / E_WALL / 值 = 半径 ×10
const FX_Z_HOP := 12       # Z 一段瞬移：pos 起 / dir = 终 − 起 / 子类型 = 第几段
const FX_Z_END := 13       # Z 终点：pos 人 / dir 突刺方向 × 距离 / 子类型 Z_END_*
const FX_Q_STANCE := 14    # Q 架势：pos 人 / 子类型 0 起 1 收 / 值 = 窗口秒 ×10
const FX_Q_SELF := 15      # Q 自引雷：pos 人 / 子类型 = 第几道 / 值 = 半径 ×10
const FX_Q_COUNTER := 16   # Q 反制：pos 我的新位置 / dir = 对方 − 我 / 子类型 0 瞬移反制 1 只无效化
const FX_R_THROW := 17     # R 掷巨矛：pos 巨矛起点 / dir = 落点 − 起点 / 值 = 预警秒 ×100
const FX_R_IMPACT := 18    # R 砸地：pos 落点 / 值 = 半径 ×10
const FX_SMITE := 19       # 自动天罚：pos 落点 / 子类型 0 预警 1 落雷 / 值 = 半径 ×10
const FX_FIN_RISE := 20    # 终结：pos 人 / 子类型 FIN_*
const FX_FIN_RETICLE := 21 # 终结落点圈（每 0.15 秒）：pos 圈心 / dir = 人 − 圈心 / 子类型 0 移动 1 锁死 / 值 = 暗度档 0~3
const FX_FIN_IMPACT := 22  # 裁决：pos 圈心 / dir = 矛的来向 / 子类型 FINI_* / 值 = 半径 ×10
const FX_FIN_CHAIN := 23   # 连锁：pos 节点 / dir = 圈心 − 节点 / 子类型 0 电丝 1 补雷引爆
const FX_EAT := 24         # 吃 / 结束 / 觉醒起手：pos 人 / 子类型 EAT_*
const FX_AW_SKY := 25      # 觉醒天色：pos 人 / 子类型 1 开 0 关
const FX_PLACE := 26       # 占位圈（脚手架四招）：pos 圈心 / 值 = 半径（各模块写完就不再发）
const FX_SPARE1 := 27
const FX_SPARE2 := 28
const FX_SPARE3 := 29

const BLINK_NORMAL := 0
const BLINK_BACK := 1      # 回闪（不留新雷影）
const BLINK_DODGE_IN := 2  # 地面闪避起
const BLINK_DODGE_OUT := 3 # 地面闪避止
const SHADE_CAST := 0      # 掷影矛
const SHADE_FADE := 1      # 寿命到 / 被踩灭
const SHADE_MARK := 2      # 被回闪选中、预亮
const THROW_S1 := 0
const THROW_S5 := 1
const THROW_SHADE := 2     # 影矛
const THROW_LINE := 3      # 归矛（E 过载 / Z：直线回手）—— kit 发
const THROW_ARC := 4       # 召矛（长按：弧线回手）—— kit 发
const THROW_AUTO := 5      # 自动回手（超时 / 宿主没了 / 太远 / 觉醒 S1 打空）—— kit 发
const STICK_FOE := 0       # 插在敌人身上（值 = 麻痹秒 ×10）
const STICK_GROUND := 1    # 插地
const STICK_HANG := 2      # 钉在小裂隙上悬着
const STICK_HAND := 3      # 回到手里（远端收掉世界里的矛）
const STICK_DROP := 4      # 真人没中（被拨 / 闪 / 保护）：掉在他脚下
const RUSH_CHARGE := 0     # S2 蓄
const RUSH_GO := 1         # S2 冲
const RUSH_SHORT := 2      # S2 短版
const RUSH_FETCH := 3      # 追矛
const RUSH_ARRIVE := 4     # 到位顿帧
const MELEE_KICK := 5      # S4 蹬
const MELEE_BACK := 6      # S4 后撤
const FORM_S5 := 0         # S5 凝矛起
const FORM_S5_HOLD := 1    # S5 悬矛
const FORM_S5_OFF := 2     # S5 被打断
const FORM_CHG := 3        # 蓄力起（掌前光屑）
const FORM_CHG_TIER := 4   # 蓄力换档（值 = 1~3）
const FORM_CHG_OFF := 5    # 蓄力被打断
const ROD_UP := 0          # 立
const ROD_POP := 1         # 寿命到 / 被挤掉
const ROD_BLOW := 2        # 终结连锁引爆
const ROD_PULSE := 3       # 被 E 劈中亮一下
const E_MAIN := 0
const E_SIDE := 1
const E_WALL := 2          # 觉醒 E 的雷墙
const Z_END_SPEAR := 0     # 持矛突刺
const Z_END_BARE := 1      # 空手（主矛飞回再刺）
const Z_END_AW := 2        # 觉醒收招
const FIN_RISE := 0
const FIN_LOCK := 1
const FIN_ABORT := 2
const FINI_SPEAR := 0      # 矛体
const FINI_GROUND := 1     # 落地冲击
const FINI_SAT := 2        # 卫星落雷
const FINI_LAND := 3       # 人矛合一落位
const FINI_HOLE := 4       # 2026-12-09 落点黑洞开裂（远端照画一个 lz_rift.hole）
const EAT_BEGIN := 0
const EAT_END := 1         # 传承结束：远端把这个人的常驻物件全清
const EAT_AWK := 2
## 号段归属：这个号的远端画面先问哪几个模块的 static remote_fx（返回 true = 画了）；都没画 = kit 的缺省画法
const FX_OWNER := {
	0: ["blink"], 1: ["blink"], 2: ["m1", "blink", "skills"], 3: [], 4: ["m1"], 5: ["m1"], 6: ["m1", "charge"],
	7: ["charge"], 8: ["charge"], 9: ["anchor"], 10: ["skills"], 11: ["skills"], 12: ["skills"], 13: ["skills"],
	14: ["skills"], 15: ["skills"], 16: ["skills"], 17: ["skills"], 18: ["skills"], 19: ["sky"],
	20: ["final"], 21: ["final"], 22: ["final"], 23: ["final"], 24: ["final"], 25: ["sky"], 26: ["skills"],
	27: ["m1"], 28: ["skills"], 29: [],
}
## 远端常驻物件自带的寿命上限（秒）：包丢了也不会留在场上
const REMOTE_ROD_LIFE := 6.5
const REMOTE_SPEAR_LIFE := 5.5
const REMOTE_SHADE_LIFE := 2.2
const REMOTE_SHADE_LIFE_AW := 3.7
const REMOTE_TEAR_LIFE := 1.2
## 远端常驻物件进这个组：收到 EAT_END（传承结束）时 kit 把发送者附近 REMOTE_SWEEP_R 米内这个组里的节点全收掉（节点有 pop() 就调 pop，没有就 queue_free）
const REMOTE_GROUP := "lz48_remote"
const REMOTE_SPEAR_GROUP := "lz48_rspear"          # 远端世界里的主矛（kit 管）
const REMOTE_ROD_GROUP := "lz48_rrod"              # 远端的雷桩（lz_anchor 管）
const REMOTE_SWEEP_R := 80.0


## roll 编码：千位 = 觉醒，十位以上 = 值（0~99），个位 = 子类型（0~9）
static func roll(sub: int, val := 0, aw := false) -> float:
	return float(clampi(sub, 0, 9) + 10 * clampi(val, 0, 99) + (1000 if aw else 0))


## 解码（一律 clamp 过）：{"sub": 0~9, "val": 0~99, "aw": bool}
static func unroll(r: float) -> Dictionary:
	var v := clampi(int(round(r)), 0, 1999)
	var aw := v >= 1000
	if aw:
		v -= 1000
	return {"sub": v % 10, "val": int(v / 10.0), "aw": aw}

# ================================================================ 三、主矛六态（只有 kit.spear_set() 能改）

const SP_HAND := 0         # 在手（竖悬在脊柱后）
const SP_FLYING := 1       # S1 飞行中（飞行记账归 lz_m1：每帧 spear_set(SP_FLYING, null, 位置)）
const SP_PENDING := 2      # 打中真人、等确认（≤ PENDING_MAX 秒）
const SP_IN_FOE := 3       # 插在敌人身上
const SP_IN_GROUND := 4    # 插在地上（含钉在小裂隙上悬着）
const SP_RETURNING := 5    # 飞回手里（飞行记账归 kit）
const SP_NAMES := ["HAND", "FLYING", "PENDING", "IN_FOE", "IN_GROUND", "RETURNING"]
## 允许的转移（表外的 spear_set 返回 false；同一个状态再 set = 只更新位置 / 宿主）
const SP_OK := {
	0: [1],
	1: [0, 2, 3, 4, 5],
	2: [0, 3, 4, 5],
	3: [0, 4, 5],
	4: [0, 5],
	5: [0],
}
const SPEAR_LEN := 2.4             # 主矛全长（米）
const SPEAR_LEN_AW := 3.0
const SPEAR_BACK := 0.45           # 悬在脊柱正后多远
const SPEAR_UP := 0.55             # 矛的中点比身体中心高多少（矛尖高出头顶约 0.9）
const SPEAR_TILT_DEG := 12.0       # 略后仰
const SPEAR_HOVER_OFF := Vector3(0.0, 1.5, 0.45)   # 外形脚本不管背后那把矛时，kit 自己悬一把：lz_spear.hover(host, 这个偏移)
const SPEAR_AWAY_MAX := 5.0        # 离手多久自动飞回（真实秒）
const SPEAR_REAL_MAX := 3.5        # 插在真人身上最多多久
const PENDING_MAX := 0.35          # 真人确认窗口
const SPEAR_FAR := 70.0            # 插地的矛离人超过这么远 = 自动飞回；追矛最远也是它
const SPEAR_FLY_MAX := 1.5         # FLYING 这么久没人更新 = 当作丢了、飞回（兜底）
const SPEAR_HANG_H := 2.5          # 停下来的地方离地 ≤ 这么高 = 插地，否则钉在小裂隙上悬着
const SPEAR_MISS_ADD := 6.0        # 打空：停在 min(SPEAR_MISS_MAX, 目标距离 + 这么多) 米处
const SPEAR_MISS_MAX := 30.0
const SPEAR_MISS_FREE := 55.0      # 没有目标时：顺着准星飞这么远（2026-12-07 用户：「周围没有敌人的话，矛的攻击朝向就跟随玩家准星的朝向，飞出去的距离可以远一点，好表现飞起来的镜头」；14 → 55，中途碰到墙 / 地面就插在那）
const RET_MIN := 0.12              # 回手飞行最短 / 最长（秒）
const RET_MAX := 0.45
const RET_AUTO_MAX := 0.35
const RET_SPEED := 70.0
const RET_SHAKE := 0.1             # 召矛：原地先抖这么久
const RET_ARC := 0.22              # 弧线回手：鼓出去的高度 = 距离 × 这么多（上限 RET_ARC_MAX 米）
const RET_ARC_MAX := 3.5
const RET_HIT_R := 0.8             # 回手路上判定的半径
const RET_U := 0.4                 # 召矛 / 归矛路上的轻击
## 真人确认的证据：木偶姿势名的前缀
const EVID_YES := ["f_hurt", "f_blown"]
const EVID_NO := ["f_guard", "f_swat"]

# ================================================================ 四、两个时钟 / 输入

## 招式时间轴和位移用 cdt（Combat.cdt(dt)，每帧封顶 1/30 秒）；按键时机、蓄力档位、寿命、S5 凝矛用真实时间 rdt（kit.rdt()）。
## rdt = min(dt / max(Engine.time_scale, 0.05), RDT_MAX)。DESIGN 3.4 写的封顶是 1/30，但那样 24 帧下真实时间会慢 20%
##（0.24 秒的门槛变 0.30），和同一节「24 帧下真实时刻相差 ≤ 0.05 秒」的断言矛盾，所以这里只挡截图存盘那种长帧。
const RDT_MAX := 0.1
const BUF := 0.30                  # 按键缓冲（真实秒）
const HOLD_T := 0.24               # 点按 / 长按的分界（真实秒，= air_melee.HOLD_T）
const HOLD_HINT := 0.12            # 按到这会儿掌前先冒光屑提示
const STICK_DEAD := 0.35           # 摇杆死区（S5 换靶）
const STICK_PUSH := 0.5            # 「推了摇杆」的门槛（回闪 / S4 方向）
const SLOW_REAL_R := 20.0          # 这么近有别的真人 = 不动时间

# ================================================================ 五、3C

# ---- 雷闪（空中 blink_press 接管；地面 / dash_n < 1 返回 false 走原版）
const BLINK_DIST := 8.0
const BLINK_DIST_AW := 9.0
const BLINK_TRY := [8.0, 6.5, 5.0, 3.5, 2.0]       # 落点沿位移方向逐个用 air._legal() 试；全不行原地闪
const BLINK_TRY_AW := [9.0, 7.5, 6.0, 4.5, 3.0]
const BLINK_CD := 0.30
const BLINK_CAM := {"lag": 0.10}                   # 镜头不用 warp_follow：软请求混 BLINK_CAM_T 秒
const BLINK_CAM_T := 0.25
const BLINK_DUEL_HOLD := 0.55
const DASH_REGEN_K := 1.25                         # 传承期间闪现回充倍率（kit 在 tick 里补差额）
const DASH_CAP := 2.0
const DASH_CAP_AW := 3.0                           # 觉醒 3 次上限（多出来的一格存在 kit 里，见 kit.dash_total()）
# ---- 雷影
const SHADE_LIFE := 2.0
const SHADE_LIFE_AW := 3.5
const SHADE_MAX := 2
const SHADE_MAX_AW := 3
const SHADE_STOMP_R := 1.5                         # 敌方真人进到这么近 / 任何命中扫到 = 提前消散
const SHADE_BAKE_MS := 4.0                         # 兼容渲染器单次烘超过这么多毫秒 = 改用登场演出里预烘的 3 张定型姿势
# ---- 影矛
const VOLLEY_T := 0.55                             # 亮起到命中
const VOLLEY_U := 0.25                             # 打怪轻击
const VOLLEY_U_REAL := 0.3                         # 打真人 chip
# ---- 回闪
const BACK_CONE_DEG := 30.0
const BACK_RANGE := 14.0
const BACK_LEAD := 0.10                            # 雷影预亮这么久人才到（按下当帧就给无敌）
const BACK_REFUND := 0.5                           # 退还半次闪现
const BACK_REFUND_GAP := 4.0                       # 这么久内最多退一次；HURT 里发动不退
const BACK_CD := 0.45
# ---- lz_blink 补的（2026-12-07，只加不改）
const BLINK_CAM_RATE := 30.0                       # 雷闪镜头软请求的 rate：闪的那一帧 lag 就要升起来（缺省 4 的话那一帧取景中心硬跳）
const BLINK_FLOOR_PAD := 0.7                       # 落点最低离地这么高（朝下闪 = 贴着地面滑出去，不因为低于地面就缩短）
const BLINK_KEEP_V := 6.0                          # 闪完沿闪现方向留一点速度（上限，米/秒）
const BLINK_FOV := 5.0
const BLINK_TRAUMA := 0.08
const SHADE_VIS_PAD := 4.5                         # 雷影画面节点的寿命比表里多这么久（终结冻结寿命时别先散了）；到点由 lz_blink 显式 fade
const SHADE_STOMP_SCAN := 80.0                     # 每帧拿这么远以内的敌方真人和雷影比距离
const SHADE_HURT_R := 2.5                          # 本人挨打时离落点这么近的雷影也算「被命中扫到」
const SHADE_TPL_N := 3                             # 预烘的定型姿势几张（单次烘 > SHADE_BAKE_MS 时用）
const SHADE_TPL_AT := [1.12, 1.42, 1.85]           # 吃下去第几秒（真实秒）各烘一张：登场招的 抄矛举过头 / 甩到肩后 / 收势；第一张顺带量耗时（> SHADE_BAKE_MS 才接着烘后两张）
const VOLLEY_GATHER := 0.30                        # 影矛：雷影汇电这么久才出手（出手那一刻锁落点），剩下的是飞行
const VOLLEY_TRACK := 3.0                          # 飞行中目标离锁定点不超过这么远就跟着修正；超过 = 闪 / 疾行躲开了，矛照锁定点飞
const VOLLEY_R := 1.2                              # 没有目标、朝落点掷时：落点这么近的第一个敌人吃这一下
const VOLLEY_SPEAR := 1.6                          # 影矛多长（画面）
const BACK_MIN := 1.0                              # 离雷影不到这么近不算回闪（人就站在上面）
const BTN_BACK := "回"                              # 触屏「闪」：摇杆正指着一个能回闪的雷影时换成这个字
# ---- 镜头（全用 cam_req 软请求；锁定开着时不带 focus；dist = 目标米数 / max(cam.zoom, cam.lock_zoom)）
const CAM_S2_CHARGE := {"dist_m": 5.0, "side": -0.5, "height": -0.25, "fov": -6.0, "rate": 14.0}
const CAM_S2_RUSH := {"dist_m": 4.4, "side": -0.3, "height": -0.3, "fov": 14.0, "lag": 0.12, "rate": 30.0}
const CAM_S3 := {"dist": 0.8, "side": 0.1, "height": -0.1, "rate": 12.0}
const CAM_S5 := {"dist": 2.0, "side": -0.8, "fov": 6.0, "rate": 14.0}      # rate 要除以 Engine.time_scale
const CAM_CHARGE := {"side": 0.35, "dist": 0.7, "fov": -6.0, "lag": 0.08, "rate": 6.0}      # （12-08 前的老蓄力机位：往前推近；现在用下面 CAM_CHG_*）
## 12-08 用户：「蓄力的时候，镜头缓慢移动到斜侧面越肩视角，并且镜头拉远，而不是拉近，能看到长矛飞出去的表现，结束后镜头恢复，迅速拉近，这样才有更强的冲击感」。
## 蓄力：按蓄了多久（CAM_CHG_RAMP 秒缓入缓出推满）绕到右后方斜侧（只转视角 yaw，瞄准照旧按原视线算）、往右让、抬高、拉远、视野略放宽；
## 出膛：先在远处定住 CAM_CHG_HOLD 秒看矛飞出去，再 CAM_CHG_SNAP 秒内猛地推回来并推过头一点（dist CAM_CHG_SNAP_DIST），之后平常速度回正。
const CAM_CHG_FAR := {"yaw": 0.42, "side": 1.3, "height": 0.45, "dist": 1.6, "fov": 4.0, "pitch": -0.04}
const CAM_CHG_RAMP := 1.1
const CAM_CHG_RATE := 6.0          # 跟着推进度走的平滑（推进度本身缓入缓出，所以整体是慢慢挪过去）
const CAM_CHG_HOLD := 0.3          # 出膛后定住多久（矛 140 米 / 秒，飞出去 40 来米）
const CAM_CHG_SNAP := 0.22         # 推回来多久
const CAM_CHG_SNAP_DIST := 0.8     # 推回来时推过头到多近（× 推满的程度）
const CAM_CHG_SNAP_RATE := 16.0
const CAM_FETCH := {"lag": 0.3, "rate": 30.0}
const CAM_FINAL := {"dist": 1.8, "height": 3.0, "pitch": -0.55, "side": -0.6, "rate": 6.0}
const CAM_BACK := {"rate": 12.0}                   # 每段结束补 CAM_BACK_FRAMES 帧回位
const CAM_BACK_FRAMES := 6
const CAM_ROUND2_K := 0.6                          # 同一次传承里第二轮连段起运镜偏移量 ×0.6
const CAM_DUEL_HOLD := 0.3                         # S2 起手到 S5 出手每帧 cam.duel_hold(这么多)
const CAM_S2_NEAR := 4.0                           # 运镜幅度 × smoothstep(4, 10, 距离)
const CAM_S2_FAR := 10.0
# ---- 触屏
const BTN_TEXT := {0: "掷", 1: "", 2: "", 3: "袭", 4: "取", 5: ""}     # 「攻」按主矛状态的缺省字（lz_m1 可以盖：踢 / 放）
const BTN_KICK := "踢"
const BTN_FIRE := "放"
const BTN_JUMP := "跳"                              # 「飞」键改成跳（btn_act("move") = "jump"）
const HINT_EATS := 3                               # 头三次吃这枚传承时屏幕中下出两个字的提示
const AIM_YAW_DEG := 25.0                          # 蓄力时左摇杆 = 瞄准偏移：横向 ±25°
const AIM_UP_DEG := 10.0                           # 纵向 +10° / −35°
const AIM_DRAG_YAW_DEG := 40.0                     # 2026-12-07 触屏攻键摇杆（按住「攻」拖）：横向 ±40°、上抬 +22°（往下同左摇杆，拖到底 = 立桩）
const AIM_DRAG_UP_DEG := 22.0
const AIM_DOWN_DEG := 35.0
const AIM_GROUND_NEAR := 6.0                       # 下拉到底 = 射脚前 6~12 米的地面
const AIM_GROUND_FAR := 12.0
const AIM_CONE_TOUCH_DEG := 32.0                   # 准星吸附锥：触屏
const AIM_CONE_DESK_DEG := 12.0                    # 桌面
const AIM_RANGE := 60.0                            # 准星射线多远
const JUMP_RISE := 3.0                             # 空战里按跳：短升这么高
const JUMP_T := 0.25

# ================================================================ 六、普攻「雷霆五式」（底数；时间 = 招式时间轴秒，标「真实」的除外）

# ---- S1 翻踢掷矛 lz48_m1a
const S1_SINK := 0.16              # 沉身到这（键已松 → 接着后空翻；还按着 → 停在这等松手 / 真实 HOLD_T 转蓄力）
const S1_LEAVE := 0.30             # 离脚（= 招式表的 hit）
const S1_END := 0.57
const S1_CANCEL := 0.40
const S1_SPEED := 70.0
const S1_RANGE := 30.0
const S1_R := 0.7
const S1_AUTO_CONE := 60.0        # 2026-12-07 自动索敌：准星这么宽的锥里（度）先挑；锥里没人再按「近 + 靠前」挑 S1_RANGE 内最合适的
const S1_AUTO_BACK_K := 1.5        # 挑人的评分 = 距离 × (1 + 偏离镜头前方的角度 / π × 这个)：正后方的敌人按 2.5 倍距离算
const S1_HOME_R := 1.6             # 追踪矛追上目标：离他身体中心这么近就算中（判定半径 S1_R 之外的补判）
const S1_HIT_STOP := 0.06          # 矛钉进敌人：顿帧（秒）
const S1_HIT_FOV := 3.0            # 矛钉进敌人：镜头一推
const S1_U := 0.35
const S1_PARA := 0.7               # 麻痹全额：真人（过账本）
const S1_PARA_PVE := 0.9
const S1_STOP := 0.03              # 脚碰矛 hitstop
const S1_FOV := 4.0
const S1_PIN_T := 0.15             # 受击方「钉入」抖多久 / 多大（由大到小）
const S1_PIN_AMP := 0.12
const S1_TRAUMA := 0.25
const S1_AW_RETURN := 0.5          # 觉醒：打空后这么久矛自己弧线飞回
# ---- 追矛 lz48_fetch
const FETCH_SINK := 0.06
const FETCH_SPEED := 110.0         # 冲 clamp(距离 / 110, FETCH_MIN, FETCH_MAX) 秒（12-07 矛飞得远了：追矛最长 0.5 秒，55 米约 0.5 秒，镜头有时间滞后再追上）
const FETCH_MIN := 0.08
const FETCH_MAX := 0.5
const FETCH_STOP := 0.03
const FETCH_TRAUMA := 0.1
# ---- 召矛（长按，真实 HOLD_T 秒）
const SUMMON_STOP := 0.03          # 接住的顿帧
# ---- S2 雷蓄猛冲 lz48_m1b
const S2_CHARGE := 0.24
const S2_CAM_FRAMES := 10          # 镜头前 10 帧到位
const S2_STILL_FRAMES := 3         # 最后 3 帧人、镜头、电弧全静
const S2_SPEED := 150.0            # 冲 clamp(距离 / 150, S2_MIN, S2_MAX) 秒
const S2_MIN := 0.07
const S2_MAX := 0.16
const S2_STOP_DIST := 1.6          # 冲到目标身前多远
const S2_SHORT_DIST := 5.0         # 比这近走短版
const S2_SHORT_CHARGE := 0.18
const S2_SHORT_RUSH := 0.07
const S2_SHORT_FOV := 6.0
const S2_RANGE := 30.0             # 超过 = 矛飞回手
const S2_FOV := 10.0
const S2_KICK := 1.2               # cam.kick_rush
const S2_TRAUMA := 0.2
const S2_ARRIVE_STOP := 0.05
const S2_ARRIVE_PUSH := 0.08
const S2_STANCE := 0.30            # 到位时真人不在硬直里：补这么久架势再拔，并发一次 air_opener（lead 同值）
const S2_KEEP := 0.8               # S2 起手时 kit.spear_keep(这么久)：别在冲的路上自动回手
# ---- S3 拔矛乱舞 lz48_m1c
const S3_T := [0.10, 0.24, 0.36, 0.50, 0.70]
const S3_U := [0.35, 0.2, 0.2, 0.2, 0.3]
const S3_STOP := [0.05, 0.03, 0.03, 0.04, 0.07]
const S3_END := 0.90
const S3_CANCEL := 0.74            # S4 可以从这起取消收招
const S3_PRE_SHAKE := 6            # 拔之前原地抖几帧
const S3_LAST_PSTUN := 0.6
const S3_LIFT := 0.6               # 末下把目标挑高多少米
const S3_KB := 2.0
const S3_MISS_DIST := 3.0          # 拔空：目标离到位点超过这么远
const S3_MISS_END := 0.5
# ---- S4 踢飞后撤 lz48_m1d
const S4_WINDOW := 0.30            # S3 结束后这么久内按攻
const S4_HIT := 0.12
const S4_BACK_END := 0.30          # 0.12~0.30 反向后撤
const S4_BACK := 7.0
const S4_FLIP := 4.0               # 摇杆往回拉 = 上挑，自己后翻这么远
const S4_END := 0.46
const S4_U := 0.6
const S4_KB := 22.0
const S4_CLAMP_DEG := 100.0        # 方向夹在「我 → 对手」水平方向 ± 这么多
const S4_UP := 0.16                # 没推摇杆：镜头水平前方 + 这么多上扬
const S4_REAL_Y_MIN := 0.10        # 打真人：方向的 y 夹在这之间（防砸地）
const S4_REAL_Y_MAX := 0.50
const S4_STOP := 0.08
# ---- S5 雷殛弹射 lz48_m1e
const S5_FORM := 0.26              # 真实时间凝矛
const S5_STILL_FRAMES := 2
const S5_HOLD_MAX := 0.6           # 按住攻：悬在掌前最多再这么久
const S5_REAL_MAX := 0.9           # 真实总时长封顶
const S5_END := 0.62
const S5_CANCEL := 0.40
const S5_SPEED := 110.0
const S5_RANGE := 45.0
const S5_R := 0.9
const S5_U := 1.0
const S5_KB := 16.0
const S5_RETARGET_DEG := 35.0
const S5_RETARGET_RANGE := 30.0
const S5_CHAIN_N := 2              # 打怪：链电弹到 8 米内另外 2 个
const S5_CHAIN_R := 8.0
const S5_CHAIN_U := 0.4
const S5_AW_U := 0.4               # 觉醒：命中追加一道落雷
const S5_ROD_H := 3.0              # 打空：离地 ≤ 这么高成雷桩，否则消散
const S5_SLOW := [0.25, 0.45, 0.12]        # Combat.slowmo(low, hold, ramp) —— 经 kit.slowmo() 调，被打断 kit 会替你 release
const S5_SLOW_OUT := 0.07                  # 出手帧 kit.slowmo_end(这么多)
const S5_DIM := 0.35               # 有真人时不动时间：lz_post.dim 压暗去色这么久
# ---- 整套 / 兜底
const COMBO_U := 3.2
const WHIFF_PEN := 0.35            # _hit_one 回 -1：air._whiff = true、_whiff_pen = 这么多

# ================================================================ 七、蓄力「凝雷 · 贯空」

const CHG_HIT := 1.5               # lz48_chg 的 hit（松手 = kit 把 air._t 拨到这）
const CHG_END := 1.9
const CHG_TIERS := [0.25, 0.55, 0.90]      # 三档（真实秒，从进入蓄力算）；三档蓄满不自动放，撑着等松手（12-07 用户）；12-07 晚用户嫌长：0.35 / 0.80 / 1.30 → 0.25 / 0.55 / 0.90
const CHG_ARMOR_AT := 0.55         # 霸体从二档才开始
const CHG_LEN := [3.0, 3.75, 4.5]  # 横在身前的矛多长
const CHG_TILT_DEG := 20.0         # 矛尖朝右上
const CHG_SETTLE := 0.05           # 松手到出膛的定势：打怪
const CHG_SETTLE_REAL := 0.20      # 附近有真人
const CHG_FOV := 10.0               # （老值，留着给别处）出膛视野按档 CHG_FOV_T
# 2026-12-07 出膛镜头后处理（照用户录屏：视野猛地拉宽一下 + 屏幕四周径向抹开 + RGB 色散 + 过曝薄纱 + 横贯光斑 + 右上 / 左下彩虹漏光，约 0.4 秒退完）
const CHG_FOV_T := [12.0, 17.0, 24.0]     # 出膛那一下视野放宽几度（按档；镜头自己 ~0.1 秒半衰回来）
const CHG_PULSE := [1.2, 1.6, 2.0]        # 脉冲强度（lz_post.pulse，按档）
const CHG_PULSE_DUR := [0.36, 0.44, 0.52]
const CHG_RUSH_T := [0.22, 0.30, 0.38]    # 脉冲之后续一段持续的径向抹开（秒，按档，线性退）
const CHG_STREAK := [1.0, 1.35, 1.7]      # 横贯光斑强度
const CHG_PRISM := [0.55, 0.75, 0.95]     # 角落彩虹漏光强度
const CHG_TRAUMA := 0.3            # × 档位
const CHG_RECOIL := 0.5            # 人后坐多少米
const CHG_SPEED := 140.0
const CHG_SPEED_REAL := 90.0
const CHG_R := [0.9, 1.1, 1.4]
const CHG_R_REAL := [0.7, 0.9, 1.2]
const CHG_CONE_REAL_DEG := [12.0, 8.0, 5.0]
const CHG_RANGE := 90.0            # 12-07 用户：「蓄力的飞矛，距离也要远一点，越远越好」45 → 90
const CHG_DIVE_AFTER := 10.0       # 贯穿第一个目标后这么远折向地面
const CHG_BLAST := [2.2, 3.0, 4.2]
const CHG_LAND_STOP := 0.12        # （老值）落地顿帧按档 CHG_LAND_STOP_T
# 2026-12-07 落地加强（用户：「破坏力度跟冲击力都不够帅，这可是帝阶」）：坑 / 顿帧 / 震屏 / 后处理按档，全套画面在 lz_charge.land_fx
const CHG_CRATER := [3.0, 4.2, 6.0]        # 落点炸坑半径（只管地形；伤害范围还是 CHG_BLAST）
const CHG_CRATER_POW := [1.4, 1.75, 2.2]
const CHG_LAND_STOP_T := [0.10, 0.14, 0.20]
const CHG_LAND_TRAUMA := [0.3, 0.45, 0.65]
const CHG_LAND_SLAM := [0.5, 0.75, 1.05]   # camera_rig.slam：压近 + 视野收窄 + 下沉
const CHG_LAND_PULSE := [1.0, 1.4, 1.85]
const CHG_TRENCH_H := 4.0          # 最后一段离地不到这么高：沿它 trench
const CHG_U := [0.9, 1.5, 1.8]
const CHG_KB := [4.0, 12.0, 14.0]
const CHG_T1_PSTUN := 0.3
const CHG_BURST_U := 0.4           # 三档落点爆
const CHG_BURST_DELAY := 0.15
# 2026-12-07 用户：觉醒时蓄力「长矛飞出去后一化三」—— 主矛照旧，飞出 CHG_TWIN_AT 米处分出两根，各自找主目标以外最近的敌人（没有就左右张开斜插地面）
const CHG_TWIN_AT := 7.0
const CHG_TWIN_CONE := 50.0          # 找副目标：离主矛方向这么多度以内
const CHG_TWIN_SPREAD := 16.0        # 没副目标：左右各张开这么多度
const CHG_TWIN_LEN_K := 0.8          # 分出来的矛长 = 主矛 × 这么多
const CHG_TWIN_R_K := 0.8            # 判定半径 = 主矛 × 这么多
const CHG_RECOVER := [0.4, 0.4, 0.6]
const CHG_STEP := 1.5              # 飞行每帧切成 ≤ 这么长的小段做判定 / 墙检
# ---- 裂隙
const TEAR_CLOSE := 0.65           # 张开后这么久依次合拢
const TEAR_W := 1.6
const TEAR_U := 0.4
const TEAR_KB := 11.0
const TEAR_PSTUN := 0.25

# ================================================================ 八、雷桩

const ROD_LIFE := 6.0
const ROD_MAX := 3                 # 超了最老的炸掉
const ROD_SIZE := 2.4

# ================================================================ 九、四招（冷却写在 def.skills 里，这里的是给模块对账用的同一份数）

# ---- E 掣电 · 引雷
const E_CD := 8.0
const E_WARN := 0.5
const E_R := 2.6
const E_U := 1.2                   # 主锚
const E_HOST_U := 0.3              # 插着矛的那人再 +0.3 并续麻痹
const E_SIDE_U := 0.6              # 其余每个；同一目标一次 E 最多吃主锚一道 + 其余合计一道
const E_PARA := 0.5
const E_SIDE_PSTUN := 0.3
const E_HIT := 0.18                # lz48_e 的 hit（抬手、圈落下）
const E_END := 0.62
# ---- Z 神速 · 雷光步
const Z_CD := 9.0
const Z_SINK := 0.22
const Z_HOPS := 3
const Z_HOP_DIST := 6.0
const Z_HOP_T := 0.10              # 每段约这么久（三段约 0.3 秒）
const Z_U := 0.9
const Z_U_BARE := 0.7
const Z_KB := 14.0
const Z_MISS_END := 0.5
const Z_END := 0.95
# ---- Q 雷返 · 埃癸斯
const Q_CD := 12.0
const Q_STANCE := 0.7
const Q_SELF_AT := 0.3
const Q_SELF_R := 3.2
const Q_SELF_U := 0.6
const Q_WIN := [0.1, 0.6]          # 这段时间里挨打 = 无效化 + 闪到对方身后
const Q_CTR_U := 0.5
const Q_PARA := 0.5
const Q_IFRAME := 0.4
const Q_RECOVER := 0.4
const Q_FAR := 12.0                # 比这远的远程只无效化不瞬移
# ---- R 雷霆万钧
const R_CD := 16.0
const R_RISE := 4.0
const R_RISE_T := 0.25
const R_HOLD := 0.3                # 横举蓄势
const R_SPEAR := 6.0               # 巨矛多长
const R_WARN_R := 5.0
const R_WARN := 0.65               # 掷出后这么久砸到
const R_U := 1.6
const R_KB := 18.0
const R_ROD_LIFE := 6.0
const R_HIT := 0.55                # lz48_r 的 hit = 掷出
const R_END := 1.0

# ================================================================ 十、觉醒「雷暴天穹」

const SKY_R := 46.0                # 压暗球半径
const SKY_DIM := 0.62
const SKY_CLOUD_H := 18.0          # 头顶雷云旋涡多高 / 多大
const SKY_CLOUD_R := 20.0
const SMITE_GAP := 2.5             # 自动天罚间隔；优先级 = 插着矛的敌人 > 最近的雷桩 > 锁定目标
const SMITE_WARN := 0.45
const SMITE_R := 2.6
const SMITE_U := 0.4               # chip
const SMITE_PSTUN := 0.25          # 真人只首跳
const AWK_HIT := 0.3
const AWK_END := 0.8
# ---- 觉醒 E 万钧 · 天罚
const AE_GAP := 0.22
const AE_R := [2.6, 3.4, 4.2]
const AE_U := [1.0, 0.5, 0.5]      # 主锚三连
const AE_SIDE_U := 0.5             # 其余每下
const AE_CAP := 2.8                # 同一目标上限
const AE_WALL_T := 1.0
const AE_WALL_U := 0.5             # 雷墙：一次穿过判定
# ---- 觉醒 Z 千雷 · 瞬狱
const AZ_LEAD := 0.4               # 五个落点先亮
const AZ_N := 5
const AZ_U := 0.35
const AZ_MARK_T := 1.0             # 余辉刻痕留多久（纯画面，不占雷影名额）
const AZ_END := 1.5
# ---- 觉醒 Q 天穹 · 雷返
const AQ_WIN := [0.1, 0.7]
const AQ_R := 7.0
const AQ_N := 3
const AQ_U := 0.8
const AQ_END := 1.2

# ================================================================ 十一、终结「神王裁决」+ 登场演出

const FIN_HIT := 2.9               # lz48_ar 的 hit（提前掷 = kit 写 air._t = hit）
const FIN_END := 7.4                # 2026-12-09 人不再追矛落地，留在空中看落点黑洞吸完、合上才收（4.4 → 7.4）
const FIN_RISE_T := 0.9
const FIN_RISE_H := 7.0
const FIN_CTRL := 2.0              # 操控最长（真实秒）
const FIN_CTRL_REAL := 1.6         # 有别的真人时
const FIN_SPEAR := 14.0            # 巨矛多长（横举）
const FIN_R := 8.0                 # 落点圈
const FIN_MOVE := 16.0             # 圈每秒移多远
const FIN_MOVE_REAL := 9.0
const FIN_REACH := 26.0            # 圈离人最远
const FIN_STEP := 0.7              # 每过这么久天暗一档、雷冠外扩一档、巨矛更亮一档
const FIN_ZAP_GAP := 0.25          # 圈里的小雷
const FIN_ZAP_U := 0.15            # chip，受地面限流
const FIN_LOCK_T := 0.5              # 锁定：举矛 0.2 + 下落 0.3
const FIN_LOCK_RAISE := 0.2
const FIN_U_SPEAR := 1.4
const FIN_U_GROUND := 1.0          # 2026-12-09 1.6 拆成：落地 1.0 + 黑洞每拍拉人 FIN_U_PULL + 合拢 FIN_U_CLOSE（合计约 1.65）
const FIN_GROUND_DELAY := 0.2
const FIN_SAT := 6                 # 卫星落雷几处（每 0.08 秒一处，离主坑心 ≥ 2.8 米）
const FIN_SAT_GAP := 0.08
const FIN_SAT_MIN := 2.8
const FIN_TRENCH_N := 6            # 放射 trench：6 条 12 米，分帧做
const FIN_TRENCH_LEN := 12.0
const FIN_CHAIN_U := 0.3           # 每个被冻结的节点向圈心补一道雷
const FIN_CHAIN_CAP := 1.5
const FIN_CHAIN_GAP := 0.12
const FIN_STOP := 0.14
const FIN_RIDE := 0.25             # 人化雷追矛
const FIN_STAND := 2.5             # 巨矛立多久
const FIN_AWAKE_PAD := 0.6         # 每帧 air.awake_t = max(air.awake_t, 剩余 + 这么多)
const FIN_RETICLE_GAP := 0.15      # FX_FIN_RETICLE 多久发一次
const FIN_KB_SPEAR := 10.0
const FIN_KB_GROUND := 20.0
# ---- 登场演出（InheritCine，2.2 秒；数字定死）
const INTRO_DUR := 2.2
const INTRO_SKY_IN := 0.3
const INTRO_PILLAR_AT := 0.35      # = lz48_eat 的 hit
const INTRO_PILLAR_H := 40.0
const INTRO_PILLAR_T := 0.25
const INTRO_BLAST := [4.0, 1.5]    # blast(半径, 力度)
const INTRO_CRACK := 6.0
const INTRO_FOV := 8.0
const INTRO_TRAUMA := 0.55
const INTRO_STOP := 0.08
const INTRO_CROWN_GAP := 0.12      # 0.35~1.3 雷冠的光弧每这么久凝出一段
const INTRO_SPEAR_AT := 1.3        # 主矛从天而降斜插到面前
const INTRO_GRAB_AT := 1.6         # 被一把抄起甩到背后

# ================================================================ 十二、两本账（lz_ledger.gd；真实时间）

const PARA_WIN := 6.0              # 麻痹账本：按目标 6 秒窗，每次麻痹命中刷新
const PARA_K := [1.0, 0.5, 0.0]    # 第一次全额、第二次 ×0.5、第三次起不给
const DMG_WIN := 3.2               # 伤害账本：按真人目标，这么长的窗里
const DMG_CAP := 3.0               # 累计底数超过这么多之后
const DMG_K := 0.5                 # 的命中 ×0.5
const CHIP_GAP := 1.5              # 地面状态的真人：所有 chip 来源合计每这么久最多一跳
const REAL_MIN_U := 0.05           # 打真人的每一下至少这么多单位（擂台丢 0 伤害包）
const LEDGER_SWEEP := 2.0          # 多久清一次过期项

# ================================================================ 十三、命中属性表（打真人；pstun 只在轻击上生效）
# 用法：kit.hit(e, IDS.HIT["s1"])，要改量就 var info := (IDS.HIT["s4"] as Dictionary).duplicate(); info["dir"] = …
# 键：u 底数（kit.hit 换算成伤害、过伤害账本）· heavy · kb · launch · ranged · chip · brk · pstun ·
#     para = [怪的秒数, 真人的秒数]（kit.hit 过麻痹账本后填进 stun / pstun，并在目标身上画麻痹电丝）
const HIT := {
	"s1": {"u": 0.35, "heavy": false, "ranged": true, "kb": 1.0, "para": [0.9, 0.7]},
	"s3": {"u": 0.2, "heavy": false, "kb": 2.0},
	"s3_last": {"u": 0.3, "heavy": false, "kb": 2.0, "pstun": 0.6},
	"s4": {"u": 0.6, "heavy": true, "kb": 22.0, "launch": "fwd"},
	"s5": {"u": 1.0, "heavy": true, "ranged": true, "kb": 16.0, "launch": "fwd"},
	"s5_chain": {"u": 0.4, "heavy": false, "ranged": true, "kb": 1.0},
	"chg1": {"u": 0.9, "heavy": false, "ranged": true, "kb": 4.0, "pstun": 0.3},
	"chg2": {"u": 1.5, "heavy": true, "ranged": true, "kb": 12.0},
	"chg3": {"u": 1.8, "heavy": true, "ranged": true, "kb": 14.0, "brk": true},
	"chg_burst": {"u": 0.4, "heavy": false, "kb": 4.0},
	"chg_twin1": {"u": 0.45, "heavy": false, "ranged": true, "kb": 4.0, "pstun": 0.2},     # 觉醒蓄力「一化三」两侧分出去的矛
	"chg_twin2": {"u": 0.75, "heavy": true, "ranged": true, "kb": 8.0},
	"chg_twin3": {"u": 0.9, "heavy": true, "ranged": true, "kb": 10.0},
	"tear": {"u": 0.4, "heavy": false, "kb": 11.0, "pstun": 0.25},
	"recall": {"u": 0.4, "heavy": false, "ranged": true, "kb": 1.0},
	"volley": {"u": 0.25, "heavy": false, "ranged": true, "kb": 0.0},
	"volley_real": {"u": 0.3, "heavy": false, "ranged": true, "kb": 0.0, "chip": true},
	"e_main": {"u": 1.2, "heavy": false, "kb": 1.0},
	"e_side": {"u": 0.6, "heavy": false, "kb": 1.0, "pstun": 0.3},
	"z": {"u": 0.9, "heavy": true, "kb": 14.0},
	"q_self": {"u": 0.6, "heavy": true, "kb": 12.0},
	"q_ctr": {"u": 0.5, "heavy": false, "kb": 1.0, "para": [0.5, 0.5]},
	"r": {"u": 1.6, "heavy": true, "kb": 18.0, "launch": "up"},
	"smite": {"u": 0.4, "heavy": false, "kb": 0.0, "chip": true},
	"fin_spear": {"u": 1.4, "heavy": true, "kb": 10.0},
	"fin_ground": {"u": 1.0, "heavy": true, "kb": 8.0},                 # 2026-12-09 不再往上掀（下一刻黑洞要往里吸），往圈心拽
	"fin_pull": {"u": 0.05, "heavy": false, "stun": 0.3, "pstun": 0.15},  # 黑洞每拍拉一下（kb 按离圈心多远现算）
	"fin_close": {"u": 0.3, "heavy": true, "kb": 16.0, "launch": "up"},   # 黑洞合上那一下把里面的人弹出去
	"fin_zap": {"u": 0.15, "heavy": false, "kb": 0.0, "chip": true},
}

# ================================================================ 十四、占位（脚手架的四招：前方 / 身周一圈判定；基线走查量的就是这几个数）
# lz_skills / lz_final 写成真机制后删掉这一组，同时把 walk_leishen_zeus.gd 的 _skill 断言改成真数字。
const PLACE_U := [[0.6, 0.9], [0.8, 1.2], [0.5, 0.8], [1.2, 2.4]]
const PLACE_RAD := [[3.0, 4.0], [4.0, 5.0], [5.0, 6.5], [6.0, 9.0]]
const PLACE_AHEAD := [[3.0, 4.0], [4.5, 5.5], [0.0, 0.0], [6.0, 9.0]]
const PLACE_FIN_AT := 0.9          # 占位终结：升空这么久就「提前掷」（air._t 拨到 hit）

# ================================================================ 十四点五、lz_skills 补的数（四招 + 觉醒 E Z Q 的细项；模块作者加的，上面的一个没动）
# ---- E
const E_AIM_RANGE := 30.0          # 没有锚点也没有目标：准星落点最远这么远
const E_CHEST := 1.0               # 落点贴地时判定球心抬到离地这么高（站着的人的胸口）
const E_TRAUMA := 0.25             # 每一批落雷震一下（不顿帧：多锚点同时落会叠）
const E_CAM := {"dist": 1.12, "rate": 6.0}
# ---- Z：下沉 Z_SINK → 三段（每段 Z_HOP_T）→ 终点 Z_T_END → 突刺 Z_HIT（= lz48_z 的 hit：判定前 kit_move 一律拒收，三段瞬移不会被别的招顶掉）
const Z_STAB_AT := 0.10            # 到终点后这么久刺出
const Z_T_END := 0.52              # = Z_SINK + Z_HOPS × Z_HOP_T
const Z_HIT := 0.62                # = Z_T_END + Z_STAB_AT
const Z_FWD := 15.0                # 三段一共最多往前这么远（没目标 / 目标太远时走满）
const Z_SIDE := 2.4                # 之字往两边摆多宽（目标很近时摆到 Z_SIDE_NEAR：每段还是约 6 米）
const Z_SIDE_NEAR := 3.0
const Z_GAP := 2.2                 # 终点停在目标身前这么远
const Z_REACH := 3.8               # 突刺够多远 / 多粗
const Z_STAB_R := 1.2
const Z_AIM_DEG := 20.0            # 方向按下时锁定；到终点时目标偏出不超过这么多才修正
const Z_RET_WAIT := 0.5            # 空手版：最多等主矛飞回这么久（真实秒），到点没回来也刺
const Z_STOP := 0.06
const Z_TRAUMA := 0.3
const Z_FOV := 6.0
const Z_CAM := {"lag": 0.7, "rate": 30.0}
# ---- Q
const Q_CTR_AT := 0.11             # 闪到身后这么久反手扫到
const Q_CTR_REACH := 4.5           # 反制那一下够多远（闪不过去时只无效化）
const Q_CAM := {"dist": 0.9, "rate": 10.0}
const Q_TRAUMA := 0.3
# ---- R
const R_BACK := 3.0                # 后跃往后多远
const R_RANGE := 30.0              # 落点离人最远
const R_COL_H := 6.0               # 砸地判定是圆柱：圈里离地这么高以内都算（对手读的是地上的圈）
const R_COL_DOWN := 1.5
const R_BLAST := 4.5               # 坑多大 / 力度
const R_BLAST_POW := 1.6
const R_STOP := 0.08
const R_TRAUMA := 0.55
const R_SPEAR_UP := 2.6            # 巨矛横举在头顶多高
const R_CAM := {"dist": 1.3, "rate": 9.0}
# ---- 觉醒 E
const HIT_AE_WALL := {"u": 0.5, "heavy": false, "kb": 1.0, "pstun": 0.3}      # 雷墙：每个目标一次 E 最多穿一次，算进 AE_CAP
const AE_WALL_UP := 3.5            # 雷墙判定：两端点往上 / 往下各多高
const AE_WALL_DOWN := 2.5
# ---- 觉醒 Z：0~AZ_LEAD 五个落点先亮 → AZ_LEAD + k × AZ_GAP 第 k 段穿斩 → AZ_HIT 回到起点（= lz48_az 的 hit）
const AZ_GAP := 0.18
const AZ_HIT := 1.30               # = AZ_LEAD + AZ_N × AZ_GAP
const AZ_RADIUS := 5.0             # 五个落点绕目标这么远一圈
const AZ_SLASH_R := 2.2            # 每段穿斩多粗（五芒的弦离圆心 0.31 × 半径）
const AZ_FREE := 7.0               # 没有目标：圆心在身前这么远
const AZ_ORDER := [0, 2, 4, 1, 3, 0]
const HIT_AZ := {"u": 0.35, "heavy": false, "kb": 1.0, "pstun": 0.25}
const AZ_STOP := 0.03
const AZ_CAM := {"dist": 1.25, "lag": 0.3, "rate": 12.0}
const Z_HOP_MARK := 9              # FX_Z_HOP 的子类型：觉醒 Z 五个落点先亮（pos 圆心 / dir = 第一个落点 − 圆心）
# ---- 觉醒 Q：三连在 Q_SELF_AT + k × AQ_GAP，架势到最后一道为止（= lz48_aq 的 hit）
const AQ_GAP := 0.22
const AQ_HIT := 0.74               # = Q_SELF_AT + (AQ_N − 1) × AQ_GAP
# ---- 画面 / 手感的零碎数（同样只有 lz_skills 用）
const E_RING_H := 4.0              # 落点离地不超过这么高：预警圈画在地上，否则画在落点那一层
const Z_GATHER_R := 1.2
const AZ_MARK_R := 1.2             # 觉醒 Z 五个落点先亮的圈多大
const AZ_TRAUMA := 0.12
const Q_NULL_RING := 1.6
const R_DIR_OUT := 0.35            # 砸地的击飞方向 = 朝上 + 往圈外这么多
const R_GATHER_R := 2.0

# ================================================================ 十四点六、lz_sky / lz_final / lz_cine 补的数（觉醒天色 + 终结 + 登场演出的细项；模块作者加的，上面的一个没动）
# ---- 天色（压暗球）
const SKY_IN := 0.5                # 觉醒：压暗球淡入 / 淡出（真实秒）
const SKY_OUT := 0.6
const SKY_OUT_FAST := 0.25         # 传承结束：立刻收
const SKY_MAX := 0.86              # 终结逐档加暗也不超过这个不透明度
const SKY_COL := Color(0.014, 0.016, 0.022)
const SKY_FIN_BASE := 1.1          # 终结升空：暗度 = SKY_DIM × 这么多，之后每档再 + SKY_FIN_STEP
const SKY_FIN_STEP := 0.1
const SKY_INTRO := 0.75            # 登场演出：暗到觉醒时的几成
const SKY_REMOTE_LIFE := 24.0      # 远端的天色自带寿命上限（关的包丢了也会自己收）
const SKY_CLOUD_GAP := 1.1         # 头顶雷云：多久补一团 / 一团留多久
const SKY_CLOUD_LIFE := 3.2
const SKY_FLICK := [0.5, 1.5]      # 云里闷闪的间隔（随机取）
const SMITE_RETRY := 0.5           # 到点了没有可劈的：这么久后再看（两道天罚之间照样 ≥ SMITE_GAP）
const SMITE_COL_UP := 6.0          # 天罚的判定是立着的圆柱：圈里离地这么高以内都算（目标悬得更高就够到他）
const SMITE_COL_DOWN := 1.0
const SMITE_TRAUMA := 0.12
# ---- 终结：神王视角（演出机位 cine_xf；机位固定在起手那一刻的朝向上，不跟圈转）
const FIN_CAM_BACK := 12.0         # 机位在人（升空后）身后多远 / 比人高多少
const FIN_CAM_UP := 14.0
const FIN_CAM_PITCH_DEG := 50.0    # 往下看多少度（人正好落在画面正中）
const FIN_CAM_FOV := 75.0
const FIN_CAM_AT := 0.4            # 升空这么久之后镜头才开始往神王视角混（之前还是跟随机位：看人拔起来）
const FIN_CAM_OUT := 0.35          # 收尾时混回跟随机位用多久
const FIN_CAM_EDGE := 0.86         # 圈心要落在屏幕这个比例以内（会出画的那一步不走）
const FIN_CAM_SOFT := {"dist": 1.8, "height": 3.0, "pitch": -0.55, "side": -0.6, "rate": 6.0}    # 演出机位被别人占着时退回的软请求（= CAM_FINAL）
const FIN_LAND_CAM := {"back": 6.0, "side": 4.5, "up": 2.4, "look_up": 2.4, "fov": 58.0}          # 人矛合一的定格机位（相对落位）
# ---- 终结：流程细项
const FIN_START_FREE := 10.0       # 没有目标：圈起始在身前这么远
const FIN_REAL_R := 40.0           # 起手时这么近有别的真人 = 用收紧的数（操控 FIN_CTRL_REAL、圈速 FIN_MOVE_REAL）
const FIN_FRAME1_AT := 0.28        # 升空这么久出冲击帧 1 + 题字（真实停 FIN_FRAME1 秒，战斗时钟停住）
const FIN_FRAME1 := 0.26
const FIN_FRAME2 := 0.2            # 裁决那一下的冲击帧 2
const FIN_THROW_LEAD := 0.12       # 掷矛姿势（lz48_fin_throw）第几秒矛离手：提前这么久起姿势，正好 FIN_LOCK_RAISE 那一刻离手
const FIN_COL_UP := 10.0           # 裁决 / 连锁的判定是立着的圆柱：圈里离地这么高以内都算（对手读的是地上的圈；空战里人多半悬着）
const FIN_COL_DOWN := 2.0
const FIN_ZAP_R := 2.2             # 圈里的小雷多大 / 判定多高
const FIN_ZAP_UP := 6.0
const FIN_ZAP_SPREAD := 0.8        # 没人可劈时小雷落在圈的这个比例以内
const FIN_WIRE_GAP := 0.4          # 节点向圈拉的电丝多久续一次（纯画面）
const FIN_BLAST_POW := 2.2
# 2026-12-07 用户：瞄准时身边盘雷龙（lz_dragon_orbit）、圈里不间断劈雷、掷出那一下强后处理 + 视野 + 速度冲击
const FIN_RAIN_GAP := [0.09, 0.04]  # 圈里落雷雨的间隔：瞄准开始 → 第 3 档（手机档 ×2）；纯画面
const FIN_THROW_PULSE := 2.0
const FIN_THROW_FOV := 28.0         # 离手那一下视野放宽几度（镜头自己 ~0.1 秒半衰）
const FIN_THROW_DOLLY := 7.0        # 镜头往圈里冲多少米（0.14 秒冲到、裁决后退回）
const FIN_THROW_RUSH := 0.4         # 离手后四周径向抹开续多久（真实秒）
const FIN_SAT_R := [3.4, 6.8]      # 卫星落雷离圈心多远（≥ FIN_SAT_MIN）
const FIN_SAT_BLAST := 2.6
const FIN_SAT_POW := 1.2
const FIN_TRENCH_FROM := 2.5       # 放射 trench 从离圈心这么远起
const FIN_TRENCH_W := 1.6
const FIN_TRENCH_POW := 1.0
const FIN_CHAIN_AT := 0.1          # 裁决后这么久开始连锁（招式时间轴）
const FIN_LAND_BACK := 1.6         # 人矛合一：落在矛身后（来的这一侧）这么远
const FIN_LAND_UP := 0.35
const FIN_KNEEL := 3.65            # 裁决后这么久（招式时间轴）finish_all；要小于 FIN_END − FIN_HIT − FIN_LOCK_T（2026-12-09 0.98 → 3.65：等黑洞合上）
# ---- 2026-12-09 落点黑洞裂缝（lz_rift.gd；用户：「落地的地方会展开一个空间裂缝，持续将周围的方块、对象吸附到里面，黑洞吸引力，过一段时间后关闭」）
const FIN_HOLE_AT := 0.1           # 裁决后这么久落点开始裂（先是十字细线，LzRift.CROSS 秒后炸开）
const FIN_HOLE_HOLD := 2.6         # 炸开后撑多久（一直吸）；合拢 LzRift.SHUT 秒
const FIN_HOLE_PULL_GAP := 0.36    # 每这么久拉一下人
const FIN_HOLE_PULL_R := 17.0      # 拉人的范围（离圈心水平）
const FIN_HOLE_PULL_UP := 12.0     # 离地这么高以内都拉
const FIN_HOLE_PULL_KB := [4.0, 11.0]   # 每拍的拉力（击退速度）：离圈心近 → 远
const FIN_U_PULL := 0.05
const FIN_U_CLOSE := 0.3
const FIN_HOLE_BLAST_GAP := 0.32   # 每这么久在圈外挖一下地（碎块被吸进去；手机档 ×2）
const FIN_HOLE_BLAST_R := [1.3, 2.1]
const FIN_HOLE_BLAST_D := [0.9, 1.9]    # 挖的地方离圈心几个 FIN_R
const FIN_HOLE_DOLLY := 4.5        # 黑洞开着时镜头慢慢往落点推近多少米
const FIN_HOLE_VIEW_D := 27.0      # 镜头离裂口中心远过这么多就先推近（最多推掉 4 成）：整个四角星（宽 3.2r）要在画面里
const FIN_SLASH_W := 3.6           # 巨矛划开的裂缝最宽处（米，单侧）
const FIN_SLASH_KEEP := 0.0        # 黑洞炸开后长裂缝再张多久才开始合（合 0.3 秒）。12-09 用户嫌「黑洞外面每次有个白色东西遮挡」= 对准黑洞的机位下长裂缝正对镜头、压成一个白边椭圆挡在前面 → 炸开那一刻就被吸进去
const FIN_FOV_PUNCH := 12.0
const FIN_TRAUMA := 0.9
const FIN_RIDE_VMAX := 260.0       # 人化雷追矛的速度上限（米 / 秒）
const HIT_FIN_CHAIN := {"u": 0.3, "heavy": false, "kb": 0.0}      # 连锁补雷：每道打圈里所有人，算进 FIN_CHAIN_CAP
# ---- 登场演出细项
const INTRO_ALT_MAX := 12.0        # 离地超过这么高：雷柱不炸地、主矛不插地（悬在面前）
const INTRO_SPEAR_FRONT := 2.2     # 主矛斜插在面前多远
const INTRO_SPEAR_FLY := 0.18      # 提前这么久从天上出发，INTRO_SPEAR_AT 正好落定
const INTRO_SPEAR_H := 26.0        # 从多高 / 身后多远的天上来
const INTRO_SPEAR_BACK := 9.0
const INTRO_SKY_OUT := 0.4         # 演出结束前这么久开始把天色还回去
const INTRO_WARM_AT := 0.9         # 这一刻把懒加载的画面（裂隙 / 冲击帧）摆到镜头底边编一遍着色器

# ================================================================ 十五、软调用小工具（别人正在改的画面文件一时编译不过也不连累你）

## 读过的脚本：名字 → GDScript（载不进来 / 编译不过的记 null，这一局不再试）
static var _scr := {}


## 画面 / 模块脚本（名字见 SCRIPTS）。载不进来返回 null
static func scr(name: String) -> GDScript:
	if _scr.has(name):
		return _scr[name] as GDScript
	var gs: GDScript = null
	var file := str(SCRIPTS.get(name, ""))
	if file != "" and ResourceLoader.exists(DIR + file):
		var r: Variant = load(DIR + file)
		if r is GDScript and (r as GDScript).can_instantiate():
			gs = r
	_scr[name] = gs
	return gs


## 软调用脚本上的 static 函数：脚本不在 / 函数还没写 = 静默跳过、返回 null
static func soft(name: String, fn: String, args: Array = []) -> Variant:
	var gs := scr(name)
	if gs == null or not gs.has_method(fn):
		return null
	return gs.callv(fn, args)


## 软调用节点 / 对象上的方法（画面节点可能已经没了、方法可能还没写）
static func call_on(o: Variant, fn: String, args: Array = []) -> Variant:
	if o == null or not is_instance_valid(o) or (o is Node and (o as Node).is_queued_for_deletion()):
		return null
	if not (o as Object).has_method(fn):
		return null
	return (o as Object).callv(fn, args)


## 已经读过的脚本（没读过 / 载不进来 = null；不会去读）：传承结束时只收「用过的」懒加载脚本
static func peek(name: String) -> GDScript:
	return _scr.get(name) as GDScript


## 存下来的敌人 / 节点还能不能用（大世界小怪死了当帧释放）
static func ok(o: Variant) -> bool:
	return o != null and is_instance_valid(o) and not (o is Node and (o as Node).is_queued_for_deletion())


# ================================================================ 十六、全远程重构（2026-12-14，_tasks/inherit/leishen_zeus/DESIGN_v3_ranged.md）
# lz_m1r（普攻「雷矢五连」）· lz_skr（新四招）· lz_shots（雷矢的飞行和判定）· lz_rfx（画面）用。模块作者加的，上面的一个没动。
## 普攻五段的招式 id。第一段沿用 lz48_m1a：lz_charge.start() 只认它的出手前可以转蓄力
const MV_N := ["lz48_m1a", "lz48_n2", "lz48_n3", "lz48_n4", "lz48_n5"]
## 新四招 [平时, 觉醒]（觉醒 R 还是 lz48_ar 终结，归 lz_final）
const MVR := [["lz48_re", "lz48_rae"], ["lz48_rz", "lz48_raz"], ["lz48_rq", "lz48_raq"], ["lz48_rr", "lz48_ar"]]

# ---- 普攻五连（时刻都是 air._t）
const RN_T := [[0.13], [0.14, 0.25], [0.16], [0.20], [0.34]]      # 每段第几秒出手（第二段左右手各一次）
const RN_SIDE := [2, 1, 0, 0, 4]   # 每次出手旁边还跟着几支陪射的小矛（2026-12-15；绕着主矢打转飞过去）
const RN_SHOTS := 29               # 整套五连一共多少支：3 + 2×2 + 7 + 10 + 5
const RN_WIND := [0.07, 0.07, 0.09, 0.11, 0.18]                   # 还按着：停在这儿等松手 / 按满转蓄力
const RN_CANCEL := [0.24, 0.34, 0.36, 0.42, 0.64]                 # 可以接下一段
const RN_END := [0.40, 0.50, 0.52, 0.60, 0.84]
const RN_KEEP := 0.55              # 能接下一段之后这么久（真实秒）没按 = 回到第一段
const RN_RANGE := 34.0             # 自动索敌 / 雷矢射程
const RN_SPEED := 130.0            # 雷矢速度（打怪）
const RN_SPEED_REAL := 85.0        # 附近有真人
const RN_TURN := 300.0             # 每秒最多拐多少度（打怪）
const RN_TURN_REAL := 70.0         # 附近有真人：每秒最多拐多少度（够它从张开的角度收回来）
const RN_TURN_MAX_REAL := 4.0      # 附近有真人：一支雷矢从出手到命中一共只能多拐这么多度（故意张开的那个角度另算）。2026-12-14 双开实测：光限每秒的度数，横着走一支都躲不掉；
                                  # 加了总量：朝你冲过来 / 站着 / 被打飘的照中，十来米外横着走的让得开单支的（扇雷、落雷雨、爆开的那一圈照吃）—— 和天羽翎射的直飞弹一个口径
const RN_R := 0.75                 # 判定半径
const RN_R_REAL := 0.5
const RN_FOV := [1.2, 1.0, 1.8, 1.5, 5.0]      # 出手那一下视野弹多少度
const RN_FAN_DEG := 9.5            # 第三段：七支，相邻两支张开这么多度
const RN_FAN_N := 7
const RN_FAN_CAP := 3              # 同一个目标一次最多吃几支
const RN_RAIN_N := 10               # 第四段：落几道
const RN_RAIN_R := 3.4             # 落在目标周围这么大一圈里
const RN_RAIN_HIT_R := 1.7         # 每道的判定半径
const RN_RAIN_CAP := 4
const RN_RAIN_UP := 9.0           # 从多高落下来
const RN_RAIN_GAP := 0.05          # 一道接一道隔多久
const RN_RAIN_LEAD := 0.14         # 掷出去多久第一道落地
const RN_RAIN_AHEAD := 12.0        # 没有目标：落在身前这么远的地面
const RN_HEAVY_SPEED := 150.0      # 第五段的大雷枪
const RN_HEAVY_SPEED_REAL := 95.0
const RN_HEAVY_R := 1.0
const RN_HEAVY_R_REAL := 0.7
const RN_BURST_R := 3.6            # 大雷枪第一个命中点爆开多大
const RN_BURST_STOP := 0.07        # 爆开那一下顿帧
const RN_BURST_TRAUMA := 0.3
const RN_LIGHT_STOP := 0.016       # 普通雷矢命中的一点点顿帧

# ---- 四招的冷却（def.skills 引用；和 v2 的 E_CD Z_CD Q_CD R_CD 同数）
# ---- E 雷门 · 连珠
const RE_HIT := 0.14               # 招式的判定点：雷门弹开
const RE_CANCEL := 0.26
const RE_END := 0.44
const RE_N := 12                    # 连射几支（最后一支是重矢）
const RE_FIRST := 0.22             # 雷门弹开后多久射第一支
const RE_GAP := 0.07
const RE_SIZE := 4.2               # 雷门多大（对角线，米）
const RE_BACK := 0.5               # 雷门开在身后多远
const RE_UP := 2.9                 # ……比身体中心高多少（整道门在头顶上方，别挡在镜头和人中间）
const RE_SIDE := 2.6               # 单枚雷门开在左肩外多远（镜头在右后方：门在画面左上，雷矢横着穿过画面射向目标）
const RE_LAST_R := 2.6             # 重矢命中处爆开多大
const RE_RANGE := 40.0
const RAE_GATES := 5               # 觉醒：五枚（平时三枚 = HX_GATES）
const RAE_N := 20
const RAE_GAP := 0.05
const RAE_SIDE := 3.2              # 两侧的雷门往两边摆多远
# ---- Z 雷遁 · 散华
const RZ_HIT := 0.10               # 脚下那一圈炸开 + 开始往后翻
const RZ_THROW := 0.30             # 半空横臂甩出
const RZ_CANCEL := 0.48
const RZ_END := 0.66
const RZ_NOVA_R := 4.5
const RZ_BACK := 3.6               # 往后翻多远（镜头这一下钉着不跟：别翻出画面，见 lz_skr 的 cam）
const RZ_UP := 1.1                 # 翻的最高点比起点高多少
const RZ_FLIP_T := 0.26            # 翻这么久到位（从 RZ_HIT 起算）
const RZ_N := 7
const RZ_ARC_R := 5.2              # 七支落在原位置前面、以原位置为心这么大的弧上
const RZ_ARC_DEG := 132.0          # 弧张多开
const RZ_HIT_R := 2.0
const RZ_CAP := 2
const RZ_FLY := 0.18               # 甩出去到落地
const RZ_FLY_REAL := 0.40          # 附近有真人：落得慢，落点先亮小星（出手到判定 ≥ 0.4 秒，往前 / 往后走开、闪现都来得及；被那一圈震住的照吃）
const RZ_STEP := 0.012             # 一支接一支隔多久
const RAZ_NOVA_R := 6.0
const RAZ_N := 9
const RAZ_ECHO := 0.25             # 觉醒：每个落点这么久之后再炸一次
const RAZ_CAP := 3
# ---- Q 天雷阵
const RQ_HIT := 0.22               # 抬手指天到位：雷圈亮
const RQ_CANCEL := 0.42
const RQ_END := 0.62
const RQ_R := 6.0
const RQ_LEAD := 0.45              # 雷圈亮多久之后开始落
const RQ_N := 10
const RQ_GAP := 0.12
const RQ_HIT_R := 2.2
const RQ_CAP := 4
const RQ_MARK := 0.22              # 每道落下前地上先亮这么久
const RQ_LAST_R := 3.6             # 收尾那一道
const RQ_LAST_WAIT := 0.22         # 最后一道小雷之后多久收尾
const RQ_RANGE := 36.0
const RQ_SEAL_UP := 12.0           # 天上的雷印挂多高
const RQ_SEAL_SIZE := 6.5
const RQ_ROD_MAX := 3              # 最多引几根雷桩
const RAQ_R := 8.0
const RAQ_N := 18
const RAQ_GAP := 0.08
const RAQ_LAST := 3                # 觉醒：收尾三道
const RAQ_CAP := 6
# ---- R 万矛 · 神罚
const RR_HIT := 0.44               # 矛翼展完、开始齐射
const RR_CANCEL := 0.86
const RR_END := 1.10
const RR_N := 14
const RR_WING_T := 0.30            # 十支一支支凝出来用多久（从按下起）
const RR_WING_R := 2.3             # 矛翼半径
const RR_GAP := 0.028              # 一支接一支射出去
const RR_FLY := 0.40               # 每支飞多久
const RR_ZONE := 5.0               # 落在多大一圈里
const RR_HIT_R := 2.0
const RR_CAP := 6
const RR_SPEAR_AT := 0.20          # 最后一支射出去之后多久巨矛出现
const RR_SPEAR_T := 0.24           # 巨矛从天上到地面（之前先悬 HX_R_HANG 秒）
const RR_SPEAR_UP := 14.0
const RR_SPEAR_R := 6.0
const RR_CRATER := 4.2
const RR_STOP := 0.10
const RR_TRAUMA := 0.55
const RR_RANGE := 34.0
const RR_ROD_LIFE := 6.0
const RR_RING_LIFE := 0.66         # 打怪：巨矛出现那一刻落点亮预告圈；附近有真人：目标区在第一支矛出手时就定死（不再跟人）、圈从那会儿亮到巨矛落地
# ---- 镜头（只拉远一点看清范围；rate 小 = 慢慢拉，不晃）
## 远程架势机位（lz_m1r.cam）：出过手 / 放过招之后的 RN_CAM_KEEP 秒里，镜头稳稳地往右肩外偏一点、抬高一点 ——
## 人在画面左下、目标在正中，雷矢飞过去的那条线看得见（参考视频一的站位）。只是换个站位：不跟招式位移、不转向、不推拉。
## 蓄力 / 四招自己的机位压在它上面（取大的），所以点按转长按不会先缩回去再推出来。不要这个机位：改成 {}
const RN_CAM := {"side": 1.2, "height": 0.7, "dist": 1.12, "rate": 2.5}
const RN_CAM_KEEP := 2.5
const RQ_CAM := {"dist": 1.3, "height": 1.3, "side": 0.9, "pitch": -0.1, "rate": 3.5}      # 天雷阵：抬高一点俯着看，地上的圈看得全
const RR_CAM := {"dist": 1.3, "height": 0.9, "side": 0.9, "rate": 3.5}
const RR_LOOK := {"dist": 1.5, "height": -0.7, "side": 0.9, "pitch": 0.3, "rate": 5.0}      # 巨矛悬在天上聚能：镜头压低抬头看
const RZ_CAM := {"rate": 30.0}      # 雷遁那一翻：取景钉在起翻的位置（lz_skr 往里加 follow），不推不拉

# ---- 命中属性（kit.hit 的 info；键同第十三组 HIT）
const RHIT := {
	"n1": {"u": 0.22, "heavy": false, "ranged": true, "kb": 1.5, "stun": 0.35},
	"n2": {"u": 0.17, "heavy": false, "ranged": true, "kb": 1.0, "stun": 0.3},
	"n3": {"u": 0.16, "heavy": false, "ranged": true, "kb": 1.0, "stun": 0.3},
	"n4": {"u": 0.15, "heavy": false, "ranged": true, "kb": 0.5, "stun": 0.3},
	"n_side": {"u": 0.05, "heavy": false, "ranged": true, "kb": 0.3, "stun": 0.25},
	"n5": {"u": 0.6, "heavy": true, "ranged": true, "kb": 15.0, "launch": "fwd"},
	"n5_burst": {"u": 0.5, "heavy": false, "ranged": true, "kb": 6.0},
	"e": {"u": 0.1, "heavy": false, "ranged": true, "kb": 0.5, "stun": 0.3},
	"e_last": {"u": 0.2, "heavy": true, "ranged": true, "kb": 10.0},
	"ae": {"u": 0.1, "heavy": false, "ranged": true, "kb": 0.5, "stun": 0.3},
	"ae_last": {"u": 0.2, "heavy": true, "ranged": true, "kb": 9.0},
	"z_nova": {"u": 0.4, "heavy": true, "kb": 13.0},
	"z_dart": {"u": 0.3, "heavy": false, "ranged": true, "kb": 3.0},
	"az_echo": {"u": 0.15, "heavy": false, "kb": 1.0, "stun": 0.3},
	"q": {"u": 0.22, "heavy": false, "kb": 0.5, "stun": 0.45},
	"q_last": {"u": 0.6, "heavy": true, "kb": 12.0, "launch": "up", "para": [0.6, 0.4]},
	"r_rain": {"u": 0.12, "heavy": false, "ranged": true, "kb": 0.5, "stun": 0.4},
	"r_spear": {"u": 1.1, "heavy": true, "kb": 18.0, "launch": "up"},
	# ---- 千矛联动（第十七组）
	"hx_sync": {"u": 0.05, "heavy": false, "ranged": true, "kb": 0.3, "stun": 0.25},
	"hx_res": {"u": 0.06, "heavy": false, "kb": 0.5, "stun": 0.3},
	"hx_cond": {"u": 0.05, "heavy": false, "kb": 0.3, "stun": 0.3},
	"hx_call": {"u": 0.07, "heavy": false, "ranged": true, "kb": 0.4, "stun": 0.35},
	"hx_burst": {"u": 0.3, "heavy": true, "kb": 11.0, "launch": "up"},
	"hx_cannon": {"u": 0.1, "heavy": false, "ranged": true, "kb": 1.0, "stun": 0.35},
	"hx_cannon_end": {"u": 0.35, "heavy": true, "ranged": true, "kb": 16.0, "launch": "fwd"},
	"hx_grove": {"u": 0.12, "heavy": false, "kb": 2.0, "stun": 0.4},
}
## 整套普攻打在一个目标上的底数（走查对这个数）：0.22 + 0.17×2 + 0.05×8（陪射）+ 0.16×3 + 0.15×4（落雷雨十道、同一个目标最多吃四）+ 0.6 + 0.5；
## 第五段爆开之后场上的矛共振另加（每支 0.06、最多四下）
const RN_COMBO_U := 3.14
## 四招单体上限 [平时, 觉醒]（走查对这个数；觉醒 R = 终结，不在这）
## E 只算连珠（再按一次的神罚炮另有 0.1×6 + 0.35）；Z 含归矛（七支 ×0.07 + 收尾 0.3）；Q 不含导电（最多 +0.2）；R 不含吸矛（最多 +0.4）和矛林（最多 +0.24）
const RSK_U := [[1.5, 2.5], [1.79, 2.31], [1.48, 3.12], [1.82, 0.0]]

# ---- 联机画面号在这一版里的含义（号还是第二组的那些；只有 lz_m1r / lz_skr 收发，画法在 lz_rfx.draw）
#   FX_THROW 子类型 6~9：雷矢 / 重矢 / 落矢（值 = 判定半径 ×10）/ 弧线矢（值 = 飞行秒 ×50）；前两种值 = 速度 ÷ 2
#   FX_RUSH：炸膛（子类型 = 大小档 0~2）        FX_MELEE：命中 / 范围爆（子类型 RB_*，值 = 大小 ×10）
#   FX_E_MARK：雷门（值 = 撑多久 ×10）          FX_Z_HOP：雷遁那一圈（值 = 半径 ×10）
#   FX_Q_STANCE：雷圈 + 天上的雷印（值 = 半径 ×10，子类型 = 持续秒 ÷ 0.5）   FX_Q_SELF：一道天雷（dir = 雷印 − 落点；子类型 0 小 1 收尾 2 预告的小星；值 = 半径 ×10）
#   FX_R_THROW：矛翼（dir = 朝向，值 = 几支）   FX_R_IMPACT：子类型 0 巨矛落下（dir = 落点 − 起点，值 = 飞行秒 ×50）1 砸地（值 = 半径 ×10）2 落点的预告圈（值 = 亮多久 ×10）
#   FX_Q_SELF 子类型 2 的值 = 小星亮多久 ×10（0 = RQ_MARK；雷遁对真人的落点预告也用它）
const THROW_DART := 6
const THROW_HEAVY := 7
const THROW_FALL := 8
const THROW_ARC2 := 9
const RB_HIT := 0                  # 雷矢命中：一朵小爆花
const RB_HIT_HEAVY := 1            # 重矢命中
const RB_STRIKE := 2               # 小范围落点爆（不带雷印）
const RB_LAND := 3                 # 大的落点爆（带菱形雷印 / 墨池）
const RB_NOVA := 4                 # 身周一圈
const RB_FIZZLE := 5               # 飞到头没打中

# ================================================================ 十七、千矛联动（2026-12-15，DESIGN_v3_ranged.md 第九节）
# 负责人：「没有气派的感觉……技能丢出去的效果也不爽，都是按一下就没有了，没有联动」。lz_host（矛阵）· lz_grand（画面件）用。
## 打出去的雷矢插在场上，后面的招拿它们共振 / 导电 / 拔起追射 / 吸上天
const HX_MAX := 24                 # 场上最多几支
const HX_FULL := 14                # 攒到这么多 = 背后的矛轮全亮、转快
const HX_LIFE := 10.0              # 插着留多久
const HX_RES_R := 1.9              # 共振 / 导电：每支炸多大一圈
const HX_RES_CAP := 4              # 一轮共振同一个人最多吃几下
const HX_RES_MAX := 12
const HX_RES_LEAD := 0.12          # 大雷枪爆开之后多久第一支响
const HX_RES_GAP := 0.045
const HX_RES_RANGE := 11.0         # 爆点多远以内的矛跟着响
const HX_COND_RANGE := 11.0
const HX_COND_CAP := 4
const HX_CALL_HANG := 0.16         # 归矛：悬在半空停多久再射（拔起 0.34 秒 + 这个 = 出手到判定 ≥ 0.5 秒）
const HX_CALL_GAP := 0.035
const HX_CALL_SPD := 95.0
const HX_CALL_CAP := 8             # 同一个人最多吃几支
const HX_CALL_CAP_REAL := 4        # 附近有真人：只吃四支
const HX_CALL_KEEP_REAL := 5.0     # 真人已经离开落矢圈这么远（闪掉了）：归矛不再去找他，原地收尾
const HX_CALL_R := 5.2             # 悬成多大一圈
const HX_CALL_UP := 4.6
const HX_CALL_BURST_R := 4.0
const HX_CALL_AT := 0.34           # 雷遁的七支落地之后多久拔矛
# ---- 雷门常驻（E）+ 再按一次 E = 神罚炮
const HX_GATE_LIFE := 5.0          # 连珠射完门不散，跟着人；这期间普攻每一段门都跟着射
const HX_GATES := 3                # 平时几道门（觉醒 5）
const HX_GATES_AW := 5
const HX_E2_AFTER := 0.5           # 开门这么久以后再按 E 才算二段
const HX_E2_UP := 4.2              # 神罚炮的炮口悬在身体中心上方多高
const HX_E2_CHARGE := 0.42         # 三道雷印叠成炮口、蓄多久
const HX_E2_T := 0.72              # 炮打多久
const HX_E2_TICK := 0.12
const HX_E2_R := 1.7               # 炮柱判定半径
const HX_E2_LEN := 34.0
const HX_E2_END_R := 4.6           # 收尾在尽头 / 目标处炸多大
# ---- 万矛 · 神罚：吸矛 + 矛林
const HX_R_U := 0.04               # 每吸一支矛，巨矛多这么多伤害
const HX_R_N := 10                 # 最多算几支
const HX_R_HANG := 0.42            # 巨矛在天上悬住聚能多久再砸
const HX_GROVE := [[3.4, 6], [6.2, 8], [9.0, 10]]      # 砸地后一圈圈往外刺出的矛林：[半径, 几支]
const HX_GROVE_GAP := 0.13
const HX_GROVE_R := 1.8
const HX_GROVE_CAP := 2
# ---- 联机画面号 FX_SPARE1（子类型）：矛阵；FX_SPARE2：神罚炮（子类型 0 炮口 1 开炮 2 尽头炸）+ 矛林一圈（3，值 = 半径 ×10）
const HXF_RES := 1
const HXF_CALL := 2
const HXF_CALL_END := 3
const HXF_RISE := 4
