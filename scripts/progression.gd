extends RefCounted
## 修为成长的数值中枢（2026-11-20 新框架。用户定的方向：搜打撤是核心——局内杀怪攒「心得」、撤离成功才结算；
## 带出来的修为丹回洞府吃（丹毒限速）；洞府打坐挂机（含离线）；突破要 修为满 + 破境丹 + 灵石。怪和掉落看「地点」不看局内时间）。
## **2026-12-04 改成大世界打怪升级（照 Blox Fruits）**：用户原话「我不要做吃丹这种玩法了……唯一可以保留的丹药就是突破用的，经验丹不存在了」
## 「打坐挂机也不要了，离线挂机可以保留」。所以：修为只从杀怪来（杀一只当场进修为、死了不丢，见 raid_manager.add_insight），外加离线收益；
## 修为丹 / 霸主精魄 / 回春丹 / 丹毒 / 打坐全删，丹药只剩破境丹。下面的老注释里讲丹 / 打坐的比例是当年的，节奏以 KILL_BASE 那段为准。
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
## 反过来：raid_items / raid_profile / raid_manager / hub_hall / hall_pills 都可以 preload 这里；只有 raid_data.gd 不能（它要用就运行时 load）。


static func _prof() -> GDScript:
	return load("res://scripts/raid_profile.gd")

# ---------- 修为曲线 ----------
## 升到 L 级的累计修为 = XP_BASE × (XP_GROWTH^(L-1) - 1) / (XP_GROWTH - 1)，再乘所在境界的折扣（炼气、筑基打折，新手第一局就能筑基）
const LV_PER_REALM := 3
const REALMS := 8
const MAX_LV := 99                 # 大乘以后没有瓶颈，一路涨到 99
const XP_BASE := 2000.0
const XP_GROWTH := 1.4
const REALM_XP_MULT: Array[float] = [0.3, 0.75, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
## 2026-11-23 数值重构（对标 Hammer）：修为的单位按境界放大，让各境界总量 = Hammer（炼气 3208 / 筑基 5.11万 / 结丹 79.8万 / 元婴 1245万 /
## 化神 1.94亿 / 炼虚 45.4亿 / 合体 1418亿 / 大乘 6.63万亿）。所有来源（心得按怪的境界档、丹按丹的境界、打坐按自己的境界）同乘同一个数，节奏不变
const XP_SCALE: Array[float] = [1.2272, 2.8547, 12.146, 69.167, 392.71, 3345.6, 38097.8, 649363.4]


static func realm_of(lv: int) -> int:
	return clampi(int(floorf(float(lv - 1) / float(LV_PER_REALM))), 0, REALMS - 1)


static func _raw_total(lv: int) -> float:
	return floorf(XP_BASE * (pow(XP_GROWTH, float(lv - 1)) - 1.0) / (XP_GROWTH - 1.0))


## 第 lv 级升到下一级要的修为
static func xp_need(lv: int) -> float:
	var r := realm_of(lv)
	return floorf((_raw_total(lv + 1) - _raw_total(lv)) * REALM_XP_MULT[r] * XP_SCALE[r])


## 2026-11-23 改版前的每级需求（老存档迁移用：同一级的进度比例不变）
static func xp_need_v2(lv: int) -> float:
	return floorf((_raw_total(lv + 1) - _raw_total(lv)) * REALM_XP_MULT[realm_of(lv)])


## 一个大境界三级加起来要的修为
static func realm_total(realm: int) -> float:
	var s := 0.0
	for l in range(realm * LV_PER_REALM + 1, realm * LV_PER_REALM + LV_PER_REALM + 1):
		s += xp_need(l)
	return s


## 这个境界能升到的最高一级（到了还要再攒满一级经验 = 瓶颈）；大乘没有上限
static func top_lv(realm: int) -> int:
	return MAX_LV if realm >= REALMS - 1 else realm * LV_PER_REALM + LV_PER_REALM


static func at_cap(lv: int, xp: float, realm: int) -> bool:
	return realm < REALMS - 1 and lv >= top_lv(realm) and xp >= xp_need(lv) - 0.01


## 跨境结转的换算：本境界单位的修为带进下一境界时 × 这个（各境界修为单位不一样大，见 XP_SCALE）
static func carry_k(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 2)
	return XP_SCALE[r + 1] / XP_SCALE[r]


## 2026-11-23 照 Hammer：到了瓶颈修为照收、突破时结转到下一境界（按 carry_k 换算）。最多存到「瓶颈那一级 + 一整个下一境界」（防一次屯好几个境界）
static func overflow_cap(realm: int) -> float:
	if realm >= REALMS - 1:
		return 0.0
	return xp_need(top_lv(realm)) + realm_total(realm + 1) / carry_k(realm)


## 突破成功时带进新境界的修为（新境界单位）：瓶颈那一级之外多出来的部分 × carry_k
static func carry_over(lv: int, xp: float, realm: int) -> float:
	return overflow_of(lv, xp, realm) * carry_k(realm)


## 瓶颈时已经结转了多少（超过瓶颈那一级需求的部分）
static func overflow_of(lv: int, xp: float, realm: int) -> float:
	if realm >= REALMS - 1 or lv < top_lv(realm):
		return 0.0
	return maxf(xp - xp_need(lv), 0.0)


## 还能再收多少修为（2026-11-23）：一路升到瓶颈、再存满结转上限为止（和 add_xp 收得进的一样多）。大乘没有瓶颈：99 级以前不限。
## 服丹前先查：<= 0 时别扣丹，提示「修为已满，先去渡劫」（add_xp 这时 used == 0）
static func room_left(lv: int, xp: float, realm: int) -> float:
	if realm >= REALMS - 1:
		return INF if lv < MAX_LV else 0.0
	var top := top_lv(realm)
	var room := overflow_cap(realm) - xp
	for l in range(lv, top):
		room += xp_need(l)
	return maxf(room, 0.0)


## 修为 +v：小级满了自动升；到大境界瓶颈照收（结转，见 overflow_cap）。返回 [lv, xp, 实际用上的, 升了几级]
static func add_xp(lv: int, xp: float, realm: int, v: float) -> Array:
	var used := 0.0
	var ups := 0
	var left := maxf(v, 0.0)
	var top := top_lv(realm)
	while left > 0.0 and lv <= top:
		var need := xp_need(lv)
		if lv >= top:
			var take := minf(maxf(overflow_cap(realm) - xp, 0.0), left)
			xp += take
			used += take
			break
		if xp + left >= need:
			var t2 := need - xp
			used += t2
			left -= t2
			xp = 0.0
			lv += 1
			ups += 1
		else:
			xp += left
			used += left
			left = 0.0
	return [lv, xp, used, ups]


# ---------- 区域和深度（怪的等级、掉落品质都看地点，不看局内时间） ----------
## 区域内的深度 0（边缘）→ 1（巢穴一带及更远）。草原从出生点往外量；四个扇区从草原边上（R0）往巢穴（1020 米）量
const DEPTH_LV: Array[int] = [4, 4, 4, 4, 8]          # 深度 1 时怪比区域基础等级高几级（坠魔谷最深处是魔渊，多一倍）
const REGION_REALM_MAX: Array[int] = [1, 2, 3, 4, 7]  # 各区域「不压制」的最高境界（草原收炼气 / 筑基，坠魔谷收炼虚到大乘）
const LAIR_R := 1020.0
const MEADOW_DEPTH_R := 480.0      # 2026-11-23：380 → 480，炼气的出生圈（110 ~ 300 米）里全是炼气档的怪，筑基档（4 级）从 300 米起
## 2026-11-23 区域境界档（对标 Hammer「一块区域一个等级」）：怪的量级按「档」走（见 combat_stats.gd 的 mob_scale），档内按深度线性
const REGION_TAG_BAND := [[0, 1], [2, 2], [3, 3], [4, 4], [5, 7]]   # 草原 炼气~筑基 / 黄枫谷 结丹 / 血色 元婴 / 云梦 化神 / 坠魔谷 炼虚~大乘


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


## 巢穴首领的境界档：正好是「要它掉的那颗破境丹残片」的人（草原炼气、黄枫谷结丹、血色元婴、云梦化神、坠魔谷炼虚）
static func lair_tag(ri: int) -> int:
	return frag_to(ri) - 1


## 首领的等级：想要的等级夹在档 t 的三级里（首领一律先定档、再夹等级，这样任何怪的档都 = mob_tag(区域, 等级)）
static func boss_level(t: int, want: int) -> int:
	return clampi(want, 3 * t + 1, 3 * t + 3)


## 越深东西越值钱
const DEPTH_VALUE := 0.8
const DEPTH_LUCK := 1.0            # 越深掉落品阶的运气越好（加在 roll_tier 的加成上）


static func value_mult(depth: float) -> float:
	return 1.0 + DEPTH_VALUE * clampf(depth, 0.0, 1.0)


# ---------- 杀怪修为（2026-12-04 起杀一只当场进修为；变量 / 函数名还叫 insight「心得」，是老名字） ----------
## 每杀一只 = KILL_BASE × KILL_G^(怪等级-1) × 经验系数（体型：兽 1 / 浮空 0.9 / 巨汉 2.4；精英 ×3；首领 14）。
## 2026-11-20 晚按实测重调（_tasks/numbers_sim/life_sim.gd，杀怪速度用 raid_pace_test.gd 在大世界里量的）：原来 16.5 × 1.14^(等级-1)，
## 是按「每分钟杀 4 只」配的，实测加密以后每分钟十几二十只，心得一下子占了七八成。KILL_G 定 1.19：每个境界的怪高 3 级左右 → 一局心得 ×1.7，
## 和每个境界多花 1.6 倍的局数、修为丹 / 打坐各自每境界 ×1.6 ~ 1.8 对得上，越往后杀怪的分量不掉也不涨
## 2026-11-20 夜：用户要「整体升级节奏稍微快点」，心得 / 修为丹 / 打坐三条来源一起 ×1.2（占比不变），普通玩家到大乘 18.8 → 16 小时
## 2026-11-21：战斗数值机制把血色禁地 / 坠魔谷的巨汉、裂风兽血量调低（杀得快了），普通玩家到大乘 16 → 14.8 小时，心得每只 9.6 → 8.4 拉回 16 小时上下
## 2026-12-04 丹药改版：修为丹（原来占四成多）和打坐删了，只剩杀怪 + 离线，9.07 → 18 把节奏拉回原样（life_sim：普通 16.0 / 休闲 16.2 / 肝帝 13.6 小时到大乘，
##   改版前 16.0 / 16.5 / 14.4；来源 杀怪八成、离线两成；本局上限一次没碰到）
const KILL_BASE := 18.0           # 2026-11-23 是 9.07（8.4 × 1.08）；2026-12-04 丹药改版后 18.0
const KILL_G := 1.19
## 每局心得上限：按「这个境界常打的怪」算，相当于杀 KILL_CAP_N 只那么多（普通玩家一局两百只上下，碰不到；只拦住一局刷到天荒地老的）
const KILL_CAP_N := 800.0      # 2026-11-23：480 → 800（新曲线下境内升级杀得更快，肝帝一局三百多只，480 会截掉一成多）
## 2026-11-23：各境界常打的怪的等级都落在自己的境界档里（原来炼虚 19 / 合体 22 / 大乘 24 在新曲线下是高一档的怪）
const REALM_MOB_LV: Array[int] = [2, 4, 8, 11, 14, 17, 20, 23]


## 杀一只区域 ri 里 mob_lv 级、经验系数 k 的怪的心得：修为单位跟着怪的境界档（mob_tag）放大。ri 必填（同一个等级在不同区域可能是不同的档）
static func insight(mob_lv: int, k: float, ri: int) -> float:
	var t := mob_tag(ri, mob_lv)
	return KILL_BASE * pow(KILL_G, float(clampi(mob_lv, 1, MAX_LV) - 1)) * k * XP_SCALE[t]


## 各境界在自己常去的区域（同 life_sim / 探针）
const REALM_REGION: Array[int] = [0, 0, 1, 2, 3, 4, 4, 4]


static func insight_cap(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 1)
	return insight(REALM_MOB_LV[r], 1.0, REALM_REGION[r]) * KILL_CAP_N


# ---------- 离线挂机（2026-12-04：打坐挂机去掉了，只留离线收益；最多 8 小时，到瓶颈为止） ----------
## 离线每秒的修为（旧单位，按境界；× XP_SCALE 才是真数）。= 原来「修炼场打坐速度 × 离线折半」，离线收益和改版前一样多
const OFFLINE_XP: Array[float] = [0.215, 0.355, 0.57, 0.92, 1.49, 2.4, 3.875, 6.26]
const OFFLINE_CAP_H := 8.0
const OFFLINE_MIN_S := 120.0       # 离开不到两分钟不算离线


static func offline_rate(realm: int) -> float:
	var r := clampi(realm, 0, REALMS - 1)
	return OFFLINE_XP[r] * XP_SCALE[r]


# ---------- 突破 ----------
## 修为满 + 对应的破境丹 + 灵石（按要去的境界）。破境丹在渡劫成功时才服下；灵石起劫时就扣（布阵的花费，失败不退）
## 2026-11-20 晚：实测一个境界带出来的灵石是突破价的七到十倍（灵石没压力），结丹往后提到约 3 倍；筑基、结丹两道留得轻，新人别卡在钱上
const BREAK_COST: Array[int] = [0, 500, 2500, 12000, 50000, 160000, 330000, 720000]
const KEY_CRAFT_COST: Array[int] = [0, 100, 400, 1500, 5000, 14000, 36000, 90000]   # 丹房用碎片合破境丹另收的灵石
const FRAG_N := 3                  # 几片碎片合一颗
const SHOP_KEY := {1: 300, 2: 1200}   # 坊市只卖筑基丹、降尘丹（新人解卡），往上的只能在禁地里拿


static func break_cost(to: int) -> int:
	return BREAK_COST[clampi(to, 0, REALMS - 1)]


# ---------- 破境丹掉落 ----------
## 每件掉落是破境丹的概率 KEY_P + KEY_PB × 加成；禁制宝库另有 VAULT_KEY 送一颗；巢穴首领必掉一片本区的碎片
const KEY_P := 0.006
const KEY_PB := 0.006
const VAULT_KEY := 0.15
## 各区域出哪几阶破境丹（通往的境界: 权重）——按「在这里刷的人下一步要什么」配
const REGION_KEYS := [{1: 0.6, 2: 0.4}, {3: 0.75, 4: 0.25}, {4: 0.75, 5: 0.25}, {5: 0.75, 6: 0.25}, {6: 0.6, 7: 0.4}]


static func roll_key_to(ri: int, rng: RandomNumberGenerator, depth := 0.0) -> int:
	var tab: Dictionary = REGION_KEYS[clampi(ri, 0, 4)]
	var keys: Array = tab.keys()
	keys.sort()
	# 越深，高一阶的那颗越常见
	var ws: Array[float] = []
	var acc := 0.0
	for i in keys.size():
		var w := float(tab[keys[i]]) * (1.0 + clampf(depth, 0.0, 1.0) * float(i))
		ws.append(w)
		acc += w
	var x := rng.randf() * acc
	for i in keys.size():
		x -= ws[i]
		if x <= 0.0:
			return int(keys[i])
	return int(keys[0])


## 巢穴首领掉的碎片通往哪一阶（本区主出的那一阶）
static func frag_to(ri: int) -> int:
	var tab: Dictionary = REGION_KEYS[clampi(ri, 0, 4)]
	var best := 0
	var bw := -1.0
	for k: Variant in tab.keys():
		if float(tab[k]) > bw:
			bw = float(tab[k])
			best = int(k)
	return best


# ---------- 天道压制（境界高出区域上限的人进低阶区域） ----------
## 2026-11-23 重构（用户拍板）：不再压伤害——高境界回低区就是一刀一片（新曲线下高一境出手 ×6.6、挨打 ÷20）；只保留心得打折 SUPPRESS_GAIN。
## 联机分心得时，出手的人自己被压制（境界高出该区）的，别人分到的也按 SUPPRESS_GAIN 打折（防「带人」）
const SUPPRESS_DMG := 1.0          # 停用（原 0.55）
const SUPPRESS_GAIN := 0.25


static func suppress_gap(realm: int, ri: int) -> int:
	return maxi(realm - REGION_REALM_MAX[clampi(ri, 0, 4)], 0)


# ---------- 存档里的修为 / 离线（都记在 raid_profile.gd 的 data() 里） ----------
## 修为 +v（杀怪、离线、渡劫结转共用）：按存档里的境界算瓶颈。返回 {used, ups, lv}
static func profile_add_xp(v: float) -> Dictionary:
	var d: Dictionary = _prof().data()
	var realm: int = _prof().realm()
	var cu: Array = _prof().cult(realm)
	var res := add_xp(int(cu[0]), float(cu[1]), realm, v)
	d["lv"] = int(res[0])
	d["xp"] = float(res[1])
	return {"used": float(res[2]), "ups": int(res[3]), "lv": int(res[0])}


static func profile_at_cap() -> bool:
	var realm: int = _prof().realm()
	var cu: Array = _prof().cult(realm)
	return at_cap(int(cu[0]), float(cu[1]), realm)


## 2026-12-03 第一次到瓶颈（炼气三层修为满）送一颗筑基丹：坊市要筑基二层才开，新人的第一道瓶颈手上没丹、也没处买，
## 不知道怎么突破（用户：「第一次直接送」）。每个存档只送一次（存档里记 gift_key1）；仓库 / 随身 / 储物戒里已经有筑基丹的只记一笔、不再送。
## 丹放进洞府仓库并存档（局内调也放仓库：背包里的东西身死会掉）。返回 true = 这次真的送了一颗
static func gift_first_key() -> bool:
	var pf := _prof()
	var d: Dictionary = pf.data()
	if bool(d.get("gift_key1", false)) or int(pf.realm()) != 0 or not profile_at_cap():
		return false
	d["gift_key1"] = true
	var has := false
	for k: String in ["stash", "carry", "ring"]:
		for it: Variant in (d.get(k, []) as Array):
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == 1:
				has = true
	if not has:
		var items: GDScript = load("res://scripts/raid_items.gd")
		(d["stash"] as Array).append(items.key(1))
	pf.save()
	return not has


## 存档还能再收多少修为（2026-11-23，见 room_left）：<= 0 = 瓶颈结转也存满了，再杀怪也涨不上去
static func profile_room() -> float:
	var realm: int = _prof().realm()
	var cu: Array = _prof().cult(realm)
	return room_left(int(cu[0]), float(cu[1]), realm)


## 存档在瓶颈时突破后能带进下一境界多少修为（新境界单位，见 carry_over）：修为条满格时写「已满 · 结转 +X」用
static func profile_carry() -> float:
	var realm: int = _prof().realm()
	var cu: Array = _prof().cult(realm)
	return carry_over(int(cu[0]), float(cu[1]), realm)


static func _now() -> float:
	return Time.get_unix_time_from_system()


## 记一下「最后在线」的时间（raid_profile.gd 的 save() 每次存档都会记；这里给切后台时手动记用）
static func touch_seen() -> void:
	_prof().data()["seen"] = _now()


## 结算离线收益：从 since（unix 秒；开机时用 Profile.take_boot_seen()，手机切回前台时用切走那一刻）到现在的时长
## （最多 8 小时）× offline_rate，到瓶颈为止（瓶颈后照 Hammer 结转，存满为止）。
## 返回 {secs, gain, capped}；since <= 0（第一次开游戏）或不到两分钟返回 secs = 0
static func settle_offline(since: float) -> Dictionary:
	var now := _now()
	if since <= 0.0 or now - since < OFFLINE_MIN_S:
		return {"secs": 0.0, "gain": 0.0, "capped": false}
	var secs := minf(now - since, OFFLINE_CAP_H * 3600.0)
	var r := profile_add_xp(offline_rate(_prof().realm()) * secs)
	_prof().save()
	return {"secs": secs, "gain": float(r["used"]), "capped": profile_at_cap()}


## 「1.2万」这样的短写（界面上的大数）；2026-11-23 起转调 num_fmt.gd（4 位有效数字，到万亿）
static func short_num(v: float) -> String:
	return NumFmt.fmt(v)
