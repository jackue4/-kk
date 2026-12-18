extends RefCounted
## 修为成长的数值中枢（2026-11-20 新框架。用户定的方向：搜打撤是核心——局内杀怪攒「心得」、撤离成功才结算；
## 带出来的修为丹回洞府吃（丹毒限速）；洞府打坐挂机（含离线）；突破要 修为满 + 破境丹 + 灵石。怪和掉落看「地点」不看局内时间）。
## **2026-12-04 改成大世界打怪升级（照 Blox Fruits）**：用户原话「我不要做吃丹这种玩法了……唯一可以保留的丹药就是突破用的，经验丹不存在了」
## 「打坐挂机也不要了，离线挂机可以保留」。所以：修为只从杀怪来（杀一只当场进修为、死了不丢，见 raid_manager.add_insight），外加离线收益；
## 修为丹 / 霸主精魄 / 回春丹 / 丹毒 / 打坐全删，丹药只剩破境丹。下面的老注释里讲丹 / 打坐的比例是当年的，节奏以 KILL_BASE 那段为准。
## **2026-12-10 渡劫 / 破境丹也删了**（用户：「玩家不需要渡劫，吃突破丹，玩家就在大世界杀怪升级」）：修为满了直接升下一级，
##   跨大境界也不卡瓶颈（add_xp 里换算修为单位），境界 = realm_of(lv)。破境丹 / 残片 / 丹房 / 布阵灵石 / 雷劫整套没有了，
##   老存档里的丹和残片按价值折灵石（raid_profile._purge_pills）。life_sim / sim2 这些校准工具还是按渡劫写的，节奏要重新量。
## 数都和模拟器 _tasks/numbers_sim/sim2.js 的 P 一一对应：改这里要同步改那边，再跑
##   node _tasks/numbers_sim/try.js '{"profs":["casual","normal","hardcore"]}'
## 目标节奏（普通玩家：每天 4 局、每局 14 分钟、陨落率 15%）：第 1 局筑基、第 4 局结丹、8 局元婴、13 局化神、22 局炼虚、38 局合体、
##   63 局大乘（约第 16 天，实际在玩约 16 小时）；修为来源 心得 ~37% / 丹药 ~42% / 打坐（含离线）~21%。休闲（每天 2 局）约第 40 天，肝帝（每天 12 局）约第 5 天，
##   三种人到大乘都是实际在玩 15 ~ 17 小时（2026-11-20 夜整体加快一成五，之前是 19 ~ 21 小时）。
## 2026-11-20 晚起用 _tasks/numbers_sim/life_sim.gd 校准（直接调这里和 raid_items.gd 的真代码；杀怪速度是 raid_pace_test.gd 在大世界里实测的 × 0.7）：
##   godot --headless --path . -s res://_tasks/numbers_sim/life_sim.gd -- [--prof=casual,normal,hardcore] [--real=0.7] [--o=kb:12,pill:1,...]
##   sim2.js 是更早的 JS 版，假设每分钟杀 4 只（实测是十几二十只），已经对不上了
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
## 依赖关系：这里只 preload raid_data.gd；存档 raid_profile.gd 在运行时 load（raid_profile → raid_items → 这里，preload 会成环）。
## 反过来：raid_items / raid_profile / raid_manager / hub_hall 都可以 preload 这里；只有 raid_data.gd 不能（它要用就运行时 load）。


static func _prof() -> GDScript:
	return load("res://scripts/raid_profile.gd")

# ---------- 修为曲线 ----------
## 2026-12-10 LV-90（用户：「改成 90 级」）：9 个段位 × 每段 10 级 = 1 ~ 90 级（觉醒者 1~10 / 掌控者 11~20 / 共鸣者 21~30 / 超限者 31~40 /
##   领域者 41~50 / 支配者 51~60 / 规则者 61~70 / 超越者 71~80 / **神格者 81~90（新加的第 9 段位）**），怪最高也是 90 级。
##   原来每境 3 级、最高 99。各段位总修为 RANK_XP 照搬原来各境界的总量（Hammer 那套），杀怪修为按「段位中段的怪」对齐原来的「常打的怪」，
##   所以前 8 个段位每段要杀的怪数和原来一样（122 / 497 / 1079 / 1756 / 2859 / 4654 / 7576 / 12333 只），只是拆成 10 级、升级更勤；
##   神格者按「每段多杀 1.63 倍」往后推（约 2 万只）。数值表 / 推算见仓库 xiuxian-RPG/docs/数值/90级数值表.md（_tasks/lv90/lv90_table.gd 打印）。
##   老存档（3 级一境）读档时按 from_old 换算（raid_profile._migrate_v6），老公式留在下面「老曲线」一节只给迁移用。
const LV_PER_REALM := 10
const REALMS := 9
const MAX_LV := 90
## 各段位 10 级加起来的修为（绝对值）。前 8 档 = 原来三级一境时各境界的总量（炼气 3208 / 筑基 5.12万 / 结丹 79.7万 / 元婴 1246万 /
## 化神 1.94亿 / 炼虚 45.4亿 / 合体 1418亿 / 大乘 6.63万亿），第 9 档神格者 = 2.01 万只 × 那一档的杀怪修为
const RANK_XP: Array[float] = [3208.0, 51228.0, 797480.0, 1.2461e7, 1.9414e8, 4.5385e9, 1.4181e11, 6.6327e12, 4.6471e14]
const XP_STEP := 1.1               # 段位内每升一级，下一级的需求 ×1.1（第 10 级是第 1 级的 2.36 倍）
## 修为的「单位」按段位放大（2026-11-23 对标 Hammer 定的，杀怪 / 离线同乘这一档的数，跨段位时剩下的修为按比例换算，见 carry_k）；神格者按倍率的增速往后推 ×25.5
const XP_SCALE: Array[float] = [1.2272, 2.8547, 12.146, 69.167, 392.71, 3345.6, 38097.8, 649363.4, 1.65588e7]


static func realm_of(lv: int) -> int:
	return clampi(int(floorf(float(lv - 1) / float(LV_PER_REALM))), 0, REALMS - 1)


## 第 lv 级升到下一级要的修为：段位总量按 XP_STEP 的等比摊到 10 级上
static func xp_need(lv: int) -> float:
	var l := clampi(lv, 1, MAX_LV)
	var r := realm_of(l)
	var i := l - (r * LV_PER_REALM + 1)
	return floorf(RANK_XP[r] * pow(XP_STEP, float(i)) * (XP_STEP - 1.0) / (pow(XP_STEP, float(LV_PER_REALM)) - 1.0))


## 一个段位 10 级加起来要的修为
static func realm_total(realm: int) -> float:
	var s := 0.0
	for l in range(realm * LV_PER_REALM + 1, realm * LV_PER_REALM + LV_PER_REALM + 1):
		s += xp_need(l)
	return s


## 这个段位的最后一级（再升一级就进下一段位）；神格者到 MAX_LV（= 90，正好是第 9 段的末级）
static func top_lv(realm: int) -> int:
	return MAX_LV if realm >= REALMS - 1 else realm * LV_PER_REALM + LV_PER_REALM


# ---------- 老曲线（2026-12-10 LV-90 之前：每境 3 级、8 境、最高 99。只给老存档迁移用） ----------
const OLD_LV_PER_REALM := 3
const OLD_MAX_LV := 99
const OLD_XP_BASE := 2000.0
const OLD_XP_GROWTH := 1.4
const OLD_XP_MULT: Array[float] = [0.3, 0.75, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]


static func old_realm_of(lv: int) -> int:
	return clampi(int(floorf(float(lv - 1) / 3.0)), 0, 7)


static func old_top_lv(realm: int) -> int:
	return OLD_MAX_LV if realm >= 7 else realm * 3 + 3


static func _old_raw(lv: int) -> float:
	return floorf(OLD_XP_BASE * (pow(OLD_XP_GROWTH, float(lv - 1)) - 1.0) / (OLD_XP_GROWTH - 1.0))


## 老曲线第 lv 级的需求（2026-11-23 ~ 12-10）
static func old_xp_need(lv: int) -> float:
	var r := old_realm_of(lv)
	return floorf((_old_raw(lv + 1) - _old_raw(lv)) * OLD_XP_MULT[r] * XP_SCALE[r])


## 2026-11-23 改版前的每级需求（VER 2 → 3 迁移用：同一级的进度比例不变）
static func xp_need_v2(lv: int) -> float:
	return floorf((_old_raw(lv + 1) - _old_raw(lv)) * OLD_XP_MULT[old_realm_of(lv)])


## 老等级 → 新等级（只换等级，装备等级 / 老表用）：同一段位里第 1 / 2 / 3 层 → 第 1 / 5 / 10 级；老大乘 24 级以后都算 80
static func lv_from_old(old_lv: int) -> int:
	var l := maxi(old_lv, 1)
	if l > 24:
		return 80
	var r := old_realm_of(l)
	return r * LV_PER_REALM + 1 + [0, 4, 9][(l - 1) % 3]


## 老存档的 [lv, xp]（老曲线）→ 新的 [lv, xp]：把这一境里已经攒下的修为（同一单位）原样加进新段位的第 1 级，
## 一路升上去（前 7 境的总量和新段位一样，落在同一段位里；老大乘 25 级以后的会升进神格者，最多 90 级）
static func from_old(old_lv: int, old_xp: float) -> Array:
	var l := clampi(old_lv, 1, OLD_MAX_LV)
	var r := old_realm_of(l)
	var acc := maxf(old_xp, 0.0)
	for k in range(r * 3 + 1, l):
		acc += old_xp_need(k)
	var res := add_xp(r * LV_PER_REALM + 1, 0.0, acc)
	return [int(res[0]), float(res[1])]


## 跨境的换算：本境界单位的修为带进下一境界时 × 这个（各境界修为单位不一样大，见 XP_SCALE）
static func carry_k(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 2)
	return XP_SCALE[r + 1] / XP_SCALE[r]


## 修为 +v：一级满了自动升，跨大境界也不卡（2026-12-10 起没有瓶颈 / 渡劫）；跨境时剩下的那点按 carry_k 换成新境界的单位。
## MAX_LV 级以后不再收。返回 [lv, xp, 实际用上的（按 v 的单位）, 升了几级]；升完在哪个境界用 realm_of(lv)
static func add_xp(lv: int, xp: float, v: float) -> Array:
	var used := 0.0
	var ups := 0
	var left := maxf(v, 0.0)
	var k := 1.0      # left 的单位 ÷ v 的单位（跨过几次境界就乘几次 carry_k）
	while left > 0.0 and lv < MAX_LV:
		var need := xp_need(lv)
		if xp + left < need:
			xp += left
			used += left / k
			break
		var t := maxf(need - xp, 0.0)
		used += t / k
		left -= t
		xp = 0.0
		var r0 := realm_of(lv)
		lv += 1
		ups += 1
		if realm_of(lv) != r0:
			left *= carry_k(r0)
			k *= carry_k(r0)
	return [lv, xp, used, ups]


# ---------- 区域和深度（怪的等级、掉落品质都看地点，不看局内时间） ----------
## 2026-12-10 LV-90：五个「区域」槽位（raid_data.REGIONS 的下标 ri）不再是五张老地图，改成五个等级带，各张图的几何（geo.region_of / depth_of）
## 按地方把点归到某个带、给 0~1 的深度，怪的等级 = 带的起始级 + 深度 × DEPTH_LV：
##   ri 0  1 ~ 20 级（觉醒者 / 掌控者）     涩谷外城、中城
##   ri 1  21 ~ 30 级（共鸣者）              涩谷内城、旧金山外圈（南边街区 / 码头区）
##   ri 2  31 ~ 40 级（超限者）              旧金山中圈（普雷西迪奥 / 克里西场）
##   ri 3  41 ~ 50 级（领域者）              旧金山内圈（Fort Point / 金门大桥 / 马林岬）
##   ri 4  51 ~ 90 级（支配者 ~ 神格者）      以后的新图（数值已经配好，见 xiuxian-RPG/docs/数值/90级数值表.md 第 8 节）
## 下面四张表的老值（草原 / 黄枫谷 / 血色 / 云梦 / 坠魔谷）2026-12-10 一起换掉
const DEPTH_LV: Array[int] = [19, 9, 9, 9, 39]        # 深度 1 时怪比带的起始级高几级（= 带宽 − 1）
const REGION_REALM_MAX: Array[int] = [1, 2, 3, 4, 8]  # 各带「不压制」的最高段位（高出的人杀怪修为 ×SUPPRESS_GAIN）
const LAIR_R := 1020.0
const MEADOW_DEPTH_R := 480.0      # 老大世界（已删）的出生圈半径，depth_at 还留着
## 各带的段位档（怪的量级按「档」走，见 combat_stats.gd 的 mob_scale）；带内等级都落在自己的档里，夹档只是兜底
const REGION_TAG_BAND := [[0, 1], [2, 2], [3, 3], [4, 4], [5, 8]]


static func depth_at(ri: int, x: float, z: float) -> float:
	if ri <= 0:
		var wx := wrapf(x, -Data.HALF, Data.HALF)
		var wz := wrapf(z, -Data.HALF, Data.HALF)
		return clampf(sqrt(wx * wx + wz * wz) / MEADOW_DEPTH_R, 0.0, 1.0)
	return clampf((Data.land_r(x, z) - Data.R0) / (LAIR_R - Data.R0), 0.0, 1.0)


## 区域 ri、深度 depth 处的怪是几级
static func mob_level(ri: int, depth: float) -> int:
	var r := clampi(ri, 0, 4)
	return int(Data.REGIONS[r]["lv"]) + roundi(clampf(depth, 0.0, 1.0) * float(DEPTH_LV[r]))


## 区域 ri 里 lv 级的怪属于哪个境界档
static func mob_tag(ri: int, lv: int) -> int:
	var b: Array = REGION_TAG_BAND[clampi(ri, 0, 4)]
	return clampi(realm_of(lv), int(b[0]), int(b[1]))


## 首领的等级：想要的等级夹在档 t 的 10 级里（首领一律先定档、再夹等级，这样任何怪的档都 = mob_tag(区域, 等级)）
static func boss_level(t: int, want: int) -> int:
	return clampi(want, LV_PER_REALM * t + 1, LV_PER_REALM * t + LV_PER_REALM)


## 越深东西越值钱
const DEPTH_VALUE := 0.8
const DEPTH_LUCK := 1.0            # 越深掉落品阶的运气越好（加在 roll_tier 的加成上）


static func value_mult(depth: float) -> float:
	return 1.0 + DEPTH_VALUE * clampf(depth, 0.0, 1.0)


## 材料（能晶 / 异植）的价值再乘多少（2026-12-11）：21~50 级一带一种材料，每带 ×4 上下、带内再涨到 ×1.8；51~90 级四个段位共用第五种，
## 原来整段只涨 ×1.8——这里补成和前面一样：每个段位 ×MAT_RANK_G、段位内 ×1.8（已经除掉了掉落处另乘的 value_mult）
const MAT_RANK_G := 4.0


static func mat_k(ri: int, depth: float) -> float:
	if ri < 4:
		return 1.0
	var lv := mob_level(ri, depth)
	var rank := realm_of(lv)
	var t := float(lv - 1 - rank * LV_PER_REALM) / float(LV_PER_REALM - 1)
	return pow(MAT_RANK_G, float(rank - realm_of(int(Data.REGIONS[4]["lv"])))) * (1.0 + DEPTH_VALUE * t) / value_mult(depth)


# ---------- 杀怪修为（2026-12-04 起杀一只当场进修为；变量 / 函数名还叫 insight「心得」，是老名字） ----------
## 每杀一只 = KILL_BASE × KILL_G^(怪等级-1) × 经验系数（体型：兽 1 / 浮空 0.9 / 巨汉 2.4；精英 ×3；首领 14）。
## 2026-11-20 晚按实测重调（_tasks/numbers_sim/life_sim.gd，杀怪速度用 raid_pace_test.gd 在大世界里量的）：原来 16.5 × 1.14^(等级-1)，
## 是按「每分钟杀 4 只」配的，实测加密以后每分钟十几二十只，心得一下子占了七八成。KILL_G 定 1.19：每个境界的怪高 3 级左右 → 一局心得 ×1.7，
## 和每个境界多花 1.6 倍的局数、修为丹 / 打坐各自每境界 ×1.6 ~ 1.8 对得上，越往后杀怪的分量不掉也不涨
## 2026-11-20 夜：用户要「整体升级节奏稍微快点」，心得 / 修为丹 / 打坐三条来源一起 ×1.2（占比不变），普通玩家到大乘 18.8 → 16 小时
## 2026-11-21：战斗数值机制把血色禁地 / 坠魔谷的巨汉、裂风兽血量调低（杀得快了），普通玩家到大乘 16 → 14.8 小时，心得每只 9.6 → 8.4 拉回 16 小时上下
## 2026-12-04 丹药改版：修为丹（原来占四成多）和打坐删了，只剩杀怪 + 离线，9.07 → 18 把节奏拉回原样（life_sim：普通 16.0 / 休闲 16.2 / 肝帝 13.6 小时到大乘，
##   改版前 16.0 / 16.5 / 14.4；来源 杀怪八成、离线两成；本局上限一次没碰到）
## 2026-12-10 LV-90：一档 10 级，每级 ×KILL_G = 1.19^(3/10)（每个段位的增长和原来一样 ×1.69）；KILL_BASE 18 → 17.38，
##   让段位中段（第 5 级）的怪 = 原来「常打的怪」（同一个段位的中间那层），每段要杀的怪数不变
const KILL_BASE := 17.38
const KILL_G := 1.0536
## 每局心得上限：按「这个境界常打的怪」算，相当于杀 KILL_CAP_N 只那么多（普通玩家一局两百只上下，碰不到；只拦住一局刷到天荒地老的）
const KILL_CAP_N := 800.0      # 2026-11-23：480 → 800（新曲线下境内升级杀得更快，肝帝一局三百多只，480 会截掉一成多）
## 各段位常打的怪的等级（段位中段）
const REALM_MOB_LV: Array[int] = [5, 15, 25, 35, 45, 55, 65, 75, 85]


## 杀一只区域 ri 里 mob_lv 级、经验系数 k 的怪的心得：修为单位跟着怪的境界档（mob_tag）放大。ri 必填（同一个等级在不同区域可能是不同的档）
static func insight(mob_lv: int, k: float, ri: int) -> float:
	var t := mob_tag(ri, mob_lv)
	return KILL_BASE * pow(KILL_G, float(clampi(mob_lv, 1, MAX_LV) - 1)) * k * XP_SCALE[t]


## 各段位常去的等级带（ri）
const REALM_REGION: Array[int] = [0, 0, 1, 2, 3, 4, 4, 4, 4]


static func insight_cap(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 1)
	return insight(REALM_MOB_LV[r], 1.0, REALM_REGION[r]) * KILL_CAP_N


# ---------- 离线挂机（2026-12-04：打坐挂机去掉了，只留离线收益；最多 8 小时） ----------
## 离线每秒的修为（旧单位，按境界；× XP_SCALE 才是真数）。= 原来「修炼场打坐速度 × 离线折半」，离线收益和改版前一样多
const OFFLINE_XP: Array[float] = [0.215, 0.355, 0.57, 0.92, 1.49, 2.4, 3.875, 6.26, 10.1]      # 神格者按每档 ×1.6 往后推
const OFFLINE_CAP_H := 8.0
const OFFLINE_MIN_S := 120.0       # 离开不到两分钟不算离线


static func offline_rate(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 1)
	return OFFLINE_XP[r] * XP_SCALE[r]


# ---------- 天道压制（境界高出区域上限的人进低阶区域） ----------
## 2026-11-23 重构（用户拍板）：不再压伤害——高境界回低区就是一刀一片（新曲线下高一境出手 ×6.6、挨打 ÷20）；只保留心得打折 SUPPRESS_GAIN。
## 联机分心得时，出手的人自己被压制（境界高出该区）的，别人分到的也按 SUPPRESS_GAIN 打折（防「带人」）
const SUPPRESS_DMG := 1.0          # 停用（原 0.55）
const SUPPRESS_GAIN := 0.25


static func suppress_gap(realm: int, ri: int) -> int:
	return maxi(realm - REGION_REALM_MAX[clampi(ri, 0, 4)], 0)


# ---------- 存档里的修为 / 离线（都记在 raid_profile.gd 的 data() 里） ----------
## 修为 +v（杀怪、离线共用）：写进存档，境界跟着等级走（只升不降）。
## 返回 {used: 实际用上的, ups: 升了几级, lv, realm: 升完的境界, realm_up: 这次跨进了新境界}
static func profile_add_xp(v: float) -> Dictionary:
	var d: Dictionary = _prof().data()
	var r0: int = _prof().realm()
	var cu: Array = _prof().cult(r0)
	var res := add_xp(int(cu[0]), float(cu[1]), v)
	var lv := int(res[0])
	d["lv"] = lv
	d["xp"] = float(res[1])
	var r1 := maxi(r0, realm_of(lv))
	d["realm"] = r1
	return {"used": float(res[2]), "ups": int(res[3]), "lv": lv, "realm": r1, "realm_up": r1 > r0}


static func _now() -> float:
	return Time.get_unix_time_from_system()


## 记一下「最后在线」的时间（raid_profile.gd 的 save() 每次存档都会记；这里给切后台时手动记用）
static func touch_seen() -> void:
	_prof().data()["seen"] = _now()


## 结算离线收益：从 since（unix 秒；开机时用 Profile.take_boot_seen()，手机切回前台时用切走那一刻）到现在的时长
## （最多 8 小时）× offline_rate；够了照常升级、跨境界（2026-12-10 起没有瓶颈）。
## 返回 {secs, gain, realm_up}；since <= 0（第一次开游戏）或不到两分钟返回 secs = 0
static func settle_offline(since: float) -> Dictionary:
	var now := _now()
	if since <= 0.0 or now - since < OFFLINE_MIN_S:
		return {"secs": 0.0, "gain": 0.0, "realm_up": false}
	var secs := minf(now - since, OFFLINE_CAP_H * 3600.0)
	var r := profile_add_xp(offline_rate(_prof().realm()) * secs)
	_prof().save()
	return {"secs": secs, "gain": float(r["used"]), "realm_up": bool(r["realm_up"])}


## 「1.2万」这样的短写（界面上的大数）；2026-11-23 起转调 num_fmt.gd（4 位有效数字，到万亿）
static func short_num(v: float) -> String:
	return NumFmt.fmt(v)
