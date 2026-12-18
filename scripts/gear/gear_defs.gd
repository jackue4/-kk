extends RefCounted
## 装备系统（2026-12-10，参考原神圣遗物）的常量表：部位 / 品质 / 主词条 / 副词条 / 套装 / 掉落概率 / 强化经验。
## 数字全部照 docs/装备系统方案/2026-12-10-装备数据表（草案）.md，改数先改那份文档。逻辑在 gear.gd。
## 用词：装备 / 品质（普通 精良 稀有 史诗 传说）/ 部位 / 套装；不出现修仙词。部位名、套装名是占位名，英文 id 不变（美术按 id 交图）。
## 故意不写 class_name：用 preload 引用。

# ---------- 部位 ----------
const SLOTS: Array[String] = ["badge", "glove", "watch", "core", "goggle"]
const SLOT_NAMES := {"badge": "徽章", "glove": "手套", "watch": "腕表", "core": "核心", "goggle": "护目镜"}
const SLOT_EN := {"badge": "BADGE", "glove": "GLOVE", "watch": "WATCH", "core": "CORE", "goggle": "GOGGLE"}

# ---------- 品质 ----------
const Q_NAMES: Array[String] = ["普通", "精良", "稀有", "史诗", "传说"]
const Q_MAX_LV: Array[int] = [4, 8, 12, 16, 20]
## 初始副词条 [少, 多]；P_MORE = 取「多」的概率（传说从首领 / Boss / 星链宝舱出：0.35）
const Q_INIT := [[0, 1], [1, 2], [2, 3], [3, 4], [3, 4]]
const Q_P_MORE: Array[float] = [0.5, 0.5, 0.5, 0.2, 0.2]
const P_MORE_BOSS := 0.35
## 强度系数：满级主词条、每次副词条强化 = 传说的数值 × 它
const Q_COEF: Array[float] = [0.3, 0.45, 0.6, 0.8, 1.0]
## 稀有起才属于套装（白 / 绿是散件）
const SET_MIN_Q := 2

# ---------- 词条 ----------
## 词条 id → 名字（固定值和百分比同名，显示时百分比带 %）
const STAT_NAMES := {
	"hp_flat": "生命", "atk_flat": "攻击", "hp_pct": "生命", "atk_pct": "攻击", "def_pct": "防御",
	"energy": "能量回复", "morph": "变身充能", "heal": "治疗加成", "crit_rate": "暴击率", "crit_dmg": "暴击伤害",
	"dmg_fist": "拳伤害", "dmg_sword": "剑伤害", "dmg_spell": "法术伤害", "dmg_morph": "变身伤害",
}
## 界面上的小图标（scripts/vivid/vk_icons.gd 的名字）
const STAT_ICON := {
	"hp_flat": "heart", "hp_pct": "heart", "atk_flat": "sword", "atk_pct": "sword", "def_pct": "shield",
	"energy": "wave", "morph": "power", "heal": "plus", "crit_rate": "star", "crit_dmg": "flame",
	"dmg_fist": "fist", "dmg_sword": "sword", "dmg_spell": "fajue", "dmg_morph": "inherit",
}
## 固定值词条：数值存的是「这件装备等级下的人物光身攻击 / 生命」的比例，显示时换成实数
const FLAT := {"hp_flat": "hp", "atk_flat": "atk"}

## 各部位主词条的出现权重（%）
const MAIN_W := {
	"badge": {"hp_flat": 100.0},
	"glove": {"atk_flat": 100.0},
	"watch": {"atk_pct": 26.7, "hp_pct": 26.7, "def_pct": 26.6, "energy": 10.0, "morph": 10.0},
	"core": {"atk_pct": 16.0, "hp_pct": 16.0, "def_pct": 16.0, "dmg_fist": 13.0, "dmg_sword": 13.0, "dmg_spell": 13.0, "dmg_morph": 13.0},
	"goggle": {"crit_rate": 10.0, "crit_dmg": 10.0, "heal": 10.0, "atk_pct": 23.0, "hp_pct": 23.0, "def_pct": 24.0},
}
## 主词条满级值（传说 +20）；+0 时是它的 MAIN_START，之后按强化等级线性涨
const MAIN_MAX := {
	"hp_flat": 0.20, "atk_flat": 0.20, "atk_pct": 0.20, "hp_pct": 0.20, "def_pct": 0.25,
	"energy": 0.22, "morph": 0.22, "heal": 0.15, "crit_rate": 0.12, "crit_dmg": 0.24,
	"dmg_fist": 0.20, "dmg_sword": 0.20, "dmg_spell": 0.20, "dmg_morph": 0.20,
}
const MAIN_START := 0.2

## 副词条池：出现权重
const SUB_W := {"atk_flat": 6.0, "hp_flat": 6.0, "atk_pct": 4.0, "hp_pct": 4.0, "def_pct": 4.0, "energy": 4.0, "morph": 4.0,
		"crit_rate": 3.0, "crit_dmg": 3.0}
## 副词条一次强化的数值（传说、100% 档）
const SUB_ROLL := {"atk_flat": 0.015, "hp_flat": 0.015, "atk_pct": 0.025, "hp_pct": 0.025, "def_pct": 0.031, "energy": 0.027,
		"morph": 0.027, "crit_rate": 0.016, "crit_dmg": 0.032}
## 四档成色：下标 0..3 → 70 / 80 / 90 / 100%
const ROLL_K: Array[float] = [0.7, 0.8, 0.9, 1.0]
const SUB_STEP := 4              # 每强化 4 级一次副词条成长
const SUB_MAX_N := 4

## 人物的基础暴击（装备系统一起加进来的）
const BASE_CRIT_RATE := 0.05
const BASE_CRIT_DMG := 0.5

# ---------- 套装 ----------
## two / four：说明文字；b2：2 件的数值（和词条同一套 id，另有 seek 搜点快 / vital 脱战回血）；4 件效果由 raid_manager 等处按 id 挂
const SET_IDS: Array[String] = ["assault", "homebound", "scavenger", "ironfist", "bladedance", "chant", "symbiosis", "bulwark"]
const SETS := {
	"assault": {"name": "突击", "en": "ASSAULT", "col": Color("ff7a2f"),
		"two": "攻击 +12%", "four": "对生命高于 70% 的目标伤害 +25%", "b2": {"atk_pct": 0.12}},
	"homebound": {"name": "归途", "en": "HOMEBOUND", "col": Color("3cc8ff"),
		"two": "脱战回血 +50%", "four": "撤离读条 −35%，读条中受到的伤害减半", "b2": {"vital": 0.5}},
	"scavenger": {"name": "拾荒者", "en": "SCAVENGER", "col": Color("9ccf1f"),
		"two": "搜点、开箱快 40%", "four": "小地图探测半径 +50%，搜点 15% 多出一件", "b2": {"seek": 0.4}},
	"ironfist": {"name": "铁拳", "en": "IRON FIST", "col": Color("ffb02e"),
		"two": "拳伤害 +15%", "four": "拳的重击伤害 +40%", "b2": {"dmg_fist": 0.15}},
	"bladedance": {"name": "刃舞", "en": "BLADE DANCE", "col": Color("2f6bff"),
		"two": "剑伤害 +15%", "four": "剑命中后 30% 几率追斩一次（50% 伤害）", "b2": {"dmg_sword": 0.15}},
	"chant": {"name": "咏唱", "en": "CHANT", "col": Color("9b5cff"),
		"two": "法术伤害 +15%", "four": "法术一轮放完后回转快 30%，回转完 3 秒内法术伤害 +35%", "b2": {"dmg_spell": 0.15}},
	"symbiosis": {"name": "共生", "en": "SYMBIOSIS", "col": Color("ff3d8b"),
		"two": "变身充能 +20%", "four": "变身时长 +3 秒；变身中每击败一个敌人再 +1 秒（最多 +5）", "b2": {"morph": 0.2}},
	"bulwark": {"name": "壁垒", "en": "BULWARK", "col": Color("27b7d8"),
		"two": "防御 +25%", "four": "格挡 / 护体成功后 4 秒内受到的伤害 −30%", "b2": {"def_pct": 0.25}},
}
## 各等级带（raid 的区域下标 ri 0..4，见 progression.gd 区域一节）掉哪两套；51 级以后八套都掉。2026-12-10 LV-90 按地图特点重排：
##   ri 0  1~20  涩谷外城 / 中城：突击 + 归途（新手先学会打和撤）
##   ri 1  21~30 涩谷内城、旧金山外圈街区：拾荒者 + 铁拳（城市街区搜刮、近身巷战）
##   ri 2  31~40 旧金山普雷西迪奥（林地 + 旧军营）：刃舞 + 咏唱（剑 / 法术两条路）
##   ri 3  41~50 旧金山 Fort Point / 金门大桥 / 马林岬（要塞、桥面）：壁垒 + 共生（硬仗、变身）
const REGION_SETS := [["assault", "homebound"], ["scavenger", "ironfist"], ["bladedance", "chant"], ["bulwark", "symbiosis"], []]
## 白 / 绿散件的名字前缀
const PLAIN_NAME := "制式"

# ---------- 掉落 ----------
## 品质概率（%）：按怪物等级所在的段位分档（Prog.realm_of(怪物等级)，0 觉醒者 … 8 神格者），每档 [普通, 精良, 稀有, 史诗, 传说]
## mob = 普通怪 / 搜点 1~2；elite = 精英 / 敌对学员 / 搜点 3~4；boss = 首领 / 搜点 5 / Boss 活动
const Q_TABLE := {
	"mob": [[70, 25, 5, 0, 0], [60, 28, 10, 2, 0], [52, 30, 14, 3.6, 0.4], [49, 30, 16.5, 4.0, 0.5], [47, 30, 17.5, 4.8, 0.7],
		[45, 30, 19, 5.3, 0.7], [43, 30, 20, 6.1, 0.9], [41, 30, 21.5, 6.6, 0.9], [40, 30, 22, 7, 1.0]],
	"elite": [[35, 45, 20, 0, 0], [25, 43, 26, 6, 0], [18, 40, 30, 10, 2], [16, 39, 32, 10.8, 2.2], [14, 37, 34, 12.2, 2.8],
		[13, 36, 36, 12.2, 2.8], [11, 34, 38, 13.8, 3.2], [10.5, 33, 39, 14.2, 3.3], [10, 32, 40, 14.5, 3.5]],
	"boss": [[0, 40, 60, 0, 0], [0, 0, 75, 25, 0], [0, 0, 60, 32, 8], [0, 0, 57, 34, 9], [0, 0, 53, 36, 11],
		[0, 0, 51, 37, 12], [0, 0, 49, 38, 13], [0, 0, 47, 39, 14], [0, 0, 45, 40, 15]],
}
## 掉落加成（raid_items.roll 的 bonus：普通怪 0、精英 0.5、游荡首领 0.8、敌对学员 0.9、巢穴首领 1.3+；搜点 0 / 0 / 0.5 / 1.0 / 1.4）→ 来源档
const SRC_ELITE_AT := 0.3
const SRC_BOSS_AT := 1.2

# ---------- 强化 / 鉴定 ----------
## 传说每级要的经验：第 n 级 → n+1 级 = EXP_BASE + EXP_STEP × n；别的品质 × Q_COEF
const EXP_BASE := 400
const EXP_STEP := 100
## 当材料吃掉给的经验（按品质）+ 它已经投进去的经验 × FEED_KEEP
const FODDER_EXP: Array[int] = [200, 500, 1200, 3000, 7500]
const FEED_KEEP := 0.8
## 强化花的钱 = 吃进去的经验 × 它（向上取整）
const COIN_PER_EXP := 0.1
## 鉴定花的钱 = 价值 × 它；普通 / 精良撤离时自动鉴定、不花钱
const IDENT_K := 0.1
const AUTO_IDENT_MAX_Q := 1
## 一键强化默认拿来当材料的最高品质（史诗 / 传说要玩家自己点）
const AUTO_FEED_MAX_Q := 2
