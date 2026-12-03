extends RefCounted
## 上古传承「幽瘴噬魂」（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/youzhang_shihun/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/youzhang_shihun/：inherit_registry.gd 自动登记（名录 def 留空），号段 1240~1269，招式 / 姿势前缀 ys8_。
## 定位：区域压制、控视野。瘴雾是场地 —— 雾里的敌人看不清（他自己屏幕边缘压暗、10 米外蒙一层灰紫），你看得穿（雾里的敌人透出品红描边、你在雾里走得快）；
##   在雾里打中人「噬」一缕魂（身上绕的小骷髅，0~5 颗），R 把魂放成一群追人的鬼头。
##   E 瘴弹（弧线瘴弹，落地炸雾）→ 万瘴弹   Z 噬魂爪（鬼爪扑抓，雾里加伤 + 扯魂 + 偷冷却）→ 噬魂连爪   Q 瘴域（身周 8 米瘴域）→ 瘴海   R 魂潮（放魂）→ 百鬼夜噬（终结）
## 对标 Blox：Smoke（烟雾场地）、Diamond（致盲 → 收成边缘压暗）、Ghost（鬼头 / 扯魂）、Gas（毒气场持续掉血）。
## 招式都是 "show"：判定在 kit 的 _layer_fx 的 hit 那一下自己算。R / 终结 / 开场带霸体（E Z Q 能被打断）。
## 常量表达式里不能调方法（Color.darkened 之类），颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const MIASMA := Color(0.75, 0.18, 0.82)     # 平时：瘴紫（品红紫）
const SOULEAT := Color(0.95, 0.1, 0.45)     # 觉醒：噬魂（血品红）

const DEF := {
	"name": "幽瘴噬魂", "title": "上古传承",
	"glyph": "幽",
	"kit": "res://scripts/inherit/youzhang_shihun/kit_youzhang_shihun.gd", "node": "YouzhangShihunKit", "look": "res://scripts/inherit/youzhang_shihun/look_youzhang_shihun.gd",
	"palette": {"base": MIASMA, "aw": SOULEAT, "ui": Color(0.5, 0.12, 0.55), "ui_aw": Color(0.62, 0.06, 0.28),
		"btn": Color(0.72, 0.22, 0.8), "btn_aw": Color(0.9, 0.16, 0.42)},
	"desc": "幽瘴噬魂：15 秒里四招换成放瘴噬魂 —— 瘴雾是场地：雾里的敌人看不清（屏幕边缘压暗、远处蒙灰），你在雾里看得穿（透出描边）、走得快 25%。在雾里打中人会噬走一缕魂（身上绕的小骷髅，最多 5 颗），魂潮把攒的魂放成一群追人的鬼头。瘴弹抛一颗瘴弹落地炸雾，噬魂爪扑过去抓一把，瘴域以自己为中心呼出一大片雾。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "ys8_awk",
	# 传承登场演出（inherit_cine.gd）：脚下呼地冒起一团瘴雾、瘴气带缠上身（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.7, "fov": 55.0},
	"touch": ["瘴", "噬", "域", "魂"], "touch_awake": ["万", "连", "海", "鬼"],
	"moves": {
		# ---- 吃下去：仰头一呼（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"ys8_eat": {"name": "幽瘴噬魂", "seq": "ys8_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：双臂一展，身周一圈 8 米瘴雾炸开（0.3）----
		"ys8_awk": {"aw": true, "name": "噬魂", "seq": "ys8_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 瘴弹：右手往后一收、往前上方一甩（前摇 0.22），一颗骷髅瘴弹弧线飞出 ----
		"ys8_e": {"name": "瘴弹", "seq": "ys8_lob", "hit": 0.22, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"ys8_ae": {"aw": true, "name": "万瘴弹", "seq": "ys8_lob3", "hit": 0.22, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 噬魂爪：右手拉到身后凝爪（0.25）→ 扑出去 7 米（0.16）→ 一抓（0.42 判定）----
		"ys8_z": {"name": "噬魂爪", "seq": "ys8_claw", "hit": 0.42, "chain": 99.0, "cancel": 0.62, "end": 0.68, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"ys8_az": {"aw": true, "name": "噬魂连爪", "seq": "ys8_claw2", "hit": 0.42, "chain": 99.0, "cancel": 0.95, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 瘴域：抱拳吸气（0.4，身周的雾往里卷）→ 双臂一展，呼出一大片瘴域 ----
		"ys8_q": {"name": "瘴域", "seq": "ys8_exhale", "hit": 0.4, "chain": 99.0, "cancel": 0.62, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"ys8_aq": {"aw": true, "name": "瘴海", "seq": "ys8_exhale", "hit": 0.4, "chain": 99.0, "cancel": 0.65, "end": 0.72, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 魂潮：双手收到胸前（绕身的骷髅往掌心聚）→ 往前一推，鬼头一群飞出去 ----
		"ys8_r": {"name": "魂潮", "seq": "ys8_release", "hit": 0.28, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 百鬼夜噬（终结）：人化成瘴雾（0.2）→ 雾在目标头顶聚成大骷髅（0.65）→ 一口咬下（1.15）----
		"ys8_ar": {"aw": true, "name": "百鬼夜噬", "seq": "ys8_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.45, "end": 1.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "瘴弹", "desc": "往前上方抛一颗骷髅瘴弹（弧线、26 米/秒、20 米，落点先有一圈紫影）：直接砸中 0.6；落地炸成一团 4.5 米瘴雾（5 秒）。雾里的敌人每秒掉一点血（只扣血不打断）、看不清；你在雾里透视、走得快。弧线慢、落点有影：横移躲，护体能拨开",
			"cd": 7.0, "mp": 0.0,
			"awake_name": "万瘴弹", "awake": "三颗瘴弹扇形抛出（每颗 0.45），落地三团 5 米瘴雾连成一片（6 秒）", "awake_cd": 7.0},
		{"key": "Z", "name": "噬魂爪", "desc": "瘴气凝成鬼爪，前摇 0.25 秒后扑出 7 米一抓：0.65。对方在你的雾里：+0.2、扯出一缕魂（魂 +1），你的瘴弹 / 瘴域冷却各快 1.5 秒。直线扑：侧移就扑空；出了雾就没加成",
			"cd": 8.0, "mp": 0.0,
			"awake_name": "噬魂连爪", "awake": "扑抓两下：第一下抓中自动接第二下、把人往回拖 3 米，每下 0.6、各噬一缕魂", "awake_cd": 8.0},
		{"key": "Q", "name": "瘴域", "desc": "吸一口气（0.4 秒）、以自己为中心呼出一片 8 米瘴域（6 秒）：你在域里透视、走得快 25%；敌人在域里每秒 0.05（最多 0.3，只扣血不打断）、视野压暗。边界看得清：离开瘴域就没事",
			"cd": 13.0, "mp": 0.0,
			"awake_name": "瘴海", "awake": "12 米、8 秒的瘴海：每秒 0.08（最多 0.5），雾里对手的视野压得更暗", "awake_cd": 12.0},
		{"key": "R", "name": "魂潮", "desc": "把身上攒的魂全放出去：每颗魂一只追人的骨白鬼头（14 米/秒、会拐弯、先追雾里的人），每只 0.22；没有魂时只吐一只 0.3。每放一颗魂回 2% 气血（真人对打 1%）。鬼头慢：急闪拉开就甩掉",
			"cd": 14.0, "mp": 0.0,
			"awake_name": "百鬼夜噬", "awake": "终结：整个人化成瘴雾，在 22 米内的目标头顶聚成一只 6 米的瘴气骷髅，一口咬下 2.1 + 每颗魂 0.1（最多 2.6）、往上打飞，原地留 10 米瘴雾 6 秒。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
