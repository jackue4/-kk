extends RefCounted
## ECON-V4 经济数值的客户端同源表（设计：docs/数值/2026-12-28-Currency-and-Inheritance-V4-EN.md）。
## 服务端那份在 xiuxian-server/src/server/account/economy_rules.ts。经 PF-44 导出 economy.json，由 economy.test.ts 逐项对照，两边必须同时改。
## 客户端只拿它显示价格和条件。扣多少、给什么由服务端决定，已确认物品的售价看服务端下发的 value。
## 信用点的内部键仍叫 lingshi。故意不写 class_name，也不 preload 别的脚本，谁都能引用它。

const ECON := {
	"LIVE_RANK_MAX": 7,
	"START_CREDITS": 300,
	"START_DIAMONDS": 1000,
	"PULL_PRICE": 100,
	"PLANT_BASE": 130,
	"PLANT_STEP": 40,
	"CRYSTAL_K": 2.4,
	"CRYSTAL_ROUND": 10,
	"GEAR_K": [0.4, 1, 2.2, 4.5, 10],
	"GEAR_ROLL": [0.8, 1.3],
	"GEAR_XP_RESALE": 0.05,
	"TOOL_RESALE": {"reveal": 70, "rune": 220},
	"TOOL_PRICE": {"reveal": 160, "rune": 520},
	"SHOP_GEAR": [180, 900],
	"PAID_EXIT": 150,
	"IDENTIFY": [0, 0, 50, 180, 750],
	"ENHANCE_PER_XP": 0.1,
	"STASH_START": 60,
	"STASH_STEP": 10,
	"STASH_PRICE": [15000, 40000, 90000, 150000, 220000, 300000],
	"RING_PRICE": [2000, 10000, 40000],
	"ORDER": {"level": 21, "price": 6000, "legendary": 0.15, "weekly": 3},
	"RECAL": {"level": 31, "minTier": 3, "price": 500, "step": 0.2, "maxK": 3},
}
## 载具价格。喵喵人人都有，不进表。
const VEHICLES := {"meteor": 38800, "twist": 38800, "wolf": 88800, "pioneer": 88800, "wild": 328800, "duck": 328800, "pump": 328800,
	"bamboo": 128800, "sword": 258800, "jet": 258800, "kite": 488800}
## 剑光外观价格。默认的极光人人都有，不进表。名字、品质和配色在 scripts/weapon_skin/ws.gd。
const SWORD_SKINS := {"gold": 28800, "ice": 28800, "verdant": 58800, "thunder": 58800, "blaze": 108800, "nocturne": 108800, "neon": 188800}
## 局内传承份数：来源、概率、品阶权重和每周上限。客户端只用上限和来源文字，不在本机掷。
const COPIES := {
	"LEVEL": 7,
	"MAPS": ["city"],
	"WEEK_FOUND": 5,
	"WEEK_BOSS": 2,
	"SOURCES": {
		"site": {"p": 0.03, "tiers": [75, 25, 0, 0]},
		"rich": {"p": 0.1, "tiers": [60, 35, 5, 0]},
		"field_elite": {"p": 0.05, "tiers": [75, 25, 0, 0]},
		"lair": {"p": 0.25, "tiers": [75, 25, 0, 0]},
		"world_boss": {"p": 1, "tiers": [0, 60, 30, 10]},
	},
	"BOSS_T1": {
		"crystal": ["xuantie_benleiquan", "xukong_sheshi", "zhenyue_shanyin", "liuli_huti"],
		"yuantong": ["canghai_mingzhu", "baixiao_yufeng", "yinhun_ling", "youzhang_shihun"],
		"zhuyin": ["lihuo_hulu", "chiji_xuechi", "tianyu_jianjue", "zidian_shuangzhan", "jinmang_poxie"],
	},
	"BOSS_HITS": 10,
}
## 局内觉醒碎片：几级开始掉、一周入账多少以后减半、每种来源的概率和数量。客户端只用等级和那条线，不在本机掷。
const SHARDS := {
	"LEVEL": 7,
	"WEEK_FULL": 240,
	"SOURCES": {
		"mob": {"p": 0.008, "n": [1, 1]},
		"brute": {"p": 0.025, "n": [1, 1]},
		"elite": {"p": 0.08, "n": [1, 2]},
		"rival": {"p": 0.5, "n": [1, 2]},
		"site": {"p": 0.2, "n": [1, 2]},
		"rich": {"p": 1, "n": [2, 3]},
		"field_elite": {"p": 1, "n": [2, 3]},
		"lair": {"p": 1, "n": [3, 5]},
		"world_boss": {"p": 1, "n": [5, 8]},
	},
}
const VALID_EXIT := {"minutes": 5, "sites": 2, "kills": 15}
const LV_PER_RANK := 10
const STASH_MAX := 120          # 仓库扩满
const CREDITS := "信用点"
const DIAMONDS := "星钻"


## 等级 → 档位，1 到 9。产地和装备用这个，不封顶
static func rank_of(level: int) -> int:
	return ceili(float(clampi(level, 1, 90)) / float(LV_PER_RANK))


## 玩家档位：坊市、付费撤离、定制用，封顶在现网最高地图
static func player_rank(level: int) -> int:
	return mini(int(ECON.LIVE_RANK_MAX), rank_of(level))


static func plant_price(zone_rank: int) -> int:
	return int(ECON.PLANT_BASE) + int(ECON.PLANT_STEP) * zone_rank


static func crystal_price(zone_rank: int) -> int:
	var unit := int(ECON.CRYSTAL_ROUND)
	return roundi(plant_price(zone_rank) * float(ECON.CRYSTAL_K) / unit) * unit


## 装备出售基价，不含每件的随机系数
static func gear_base(tier: int, item_lv: int) -> int:
	return roundi(float(ECON.GEAR_K[clampi(tier, 0, 4)]) * plant_price(rank_of(item_lv)))


static func tool_price(use: String, level: int) -> int:
	return int(ECON.TOOL_PRICE[use]) * player_rank(level)


static func shop_gear_price(tier: int, level: int) -> int:
	return int(ECON.SHOP_GEAR[clampi(tier, 0, 1)]) * player_rank(level)


static func identify_price(tier: int, item_lv: int) -> int:
	return int(ECON.IDENTIFY[clampi(tier, 0, 4)]) * rank_of(item_lv)


static func enhance_price(xp: int, item_lv: int) -> int:
	return ceili(xp * rank_of(item_lv) * float(ECON.ENHANCE_PER_XP) - 1e-6)


static func paid_exit_price(level: int) -> int:
	return int(ECON.PAID_EXIT) * player_rank(level)


static func order_price(level: int) -> int:
	return int(ECON.ORDER.price) * player_rank(level)


## 定制装备的等级：跟玩家走，封顶在现网最高地图
static func order_level(level: int) -> int:
	return mini(level, int(ECON.LIVE_RANK_MAX) * LV_PER_RANK)


## tries = 这件装备已经校准过几次
static func recal_price(item_lv: int, tries: int) -> int:
	return roundi(int(ECON.RECAL.price) * rank_of(item_lv) * minf(float(ECON.RECAL.maxK), 1.0 + float(ECON.RECAL.step) * tries))


## 仓库再加十格的价钱，已满返回 -1
static func stash_price(cap: int) -> int:
	var i := (cap - int(ECON.STASH_START)) / int(ECON.STASH_STEP)
	return int(ECON.STASH_PRICE[i]) if cap >= int(ECON.STASH_START) and i < (ECON.STASH_PRICE as Array).size() else -1


## 储物戒从 cap 格扩一格的价钱，已满返回 -1
static func ring_price(cap: int) -> int:
	return int(ECON.RING_PRICE[cap - 1]) if cap >= 1 and cap <= (ECON.RING_PRICE as Array).size() else -1


static func vehicle_price(id: String) -> int:
	return int(VEHICLES.get(id, 0))


static func skin_price(id: String) -> int:
	return int(SWORD_SKINS.get(id, 0))
