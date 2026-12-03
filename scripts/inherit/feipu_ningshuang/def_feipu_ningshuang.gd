extends RefCounted
## 上古传承「飞瀑凝霜」（2026-12-02，凡阶 · 元素；设计 _tasks/inherit/feipu_ningshuang/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/feipu_ningshuang/：inherit_registry.gd 自动登记（名录 def 留空），号段 1870~1899，招式 / 姿势前缀 fn29_。
## 对标 Blox Fruits 的 Ice（走水留冰道 / Ice Skating / Ice Surge / Glacial Epoch）+ Blizzard（雪盖一片）+ 水（瀑布砸下）。核心规则「湿 → 凝霜」：
##   水招让人「湿」4 秒；霜招打到湿的人 = 0.3 秒结霜预警后冻住（PvE 1.2 秒 / 真人 0.6 秒，之后 3 秒不会再冻）+ 0.25。
##   水落地留水道（6 秒），霜扫过的水道变冰道（5 秒）；自己在水道 / 冰道上 = 冲浪（独有 3C）。
##   E 飞瀑 → 天河倒悬   Z 凝霜刺 → 万里凝霜（沿所有水道跑一遍）   Q 踏浪 → 怒涛   R 冰瀑天垂（冰墙）→ 冰河纪（终结）
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）和 _tick 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const PUBI := Color(0.18, 0.72, 0.82)       # 平时：瀑碧
const HANBING := Color(0.35, 0.55, 1.0)     # 觉醒：寒冰

const DEF := {
	"name": "飞瀑凝霜", "title": "上古传承",
	"glyph": "瀑",
	"kit": "res://scripts/inherit/feipu_ningshuang/kit_feipu_ningshuang.gd", "node": "FeipuNingshuangKit", "look": "res://scripts/inherit/feipu_ningshuang/look_feipu_ningshuang.gd",
	"palette": {"base": PUBI, "aw": HANBING, "ui": Color(0.08, 0.5, 0.6), "ui_aw": Color(0.2, 0.36, 0.82), "btn": PUBI, "btn_aw": HANBING},
	"desc": "飞瀑凝霜：15 秒里四招换成水与霜 —— 水招让人「湿」，霜招打到湿的人就冻住；水落地留下水道，霜扫过变成冰道。自己踩在水道 / 冰道上就是冲浪：更快、能跳、转弯有惯性。腰间一圈流水、双肩霜晶。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "fn29_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["瀑", "霜", "浪", "冰"], "touch_awake": ["河", "凝", "涛", "纪"],
	"moves": {
		# ---- 吃下去：双手往下一按（脚下水漫开）→ 一展（结一圈霜）----
		"fn29_eat": {"name": "飞瀑凝霜", "seq": "fn29_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：水环冻成冰环，脚下一圈水漫开又结霜 ----
		"fn29_awk": {"aw": true, "name": "寒冰", "seq": "fn29_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 飞瀑：右手往天上一引（预警圈 0.35 秒后瀑布砸下）----
		"fn29_e": {"name": "飞瀑", "seq": "fn29_call", "hit": 0.14, "chain": 99.0, "cancel": 0.34, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.06, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 凝霜刺：双掌往前下方一推，扇面里冰刺拱起 ----
		"fn29_z": {"name": "凝霜刺", "seq": "fn29_push", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 踏浪：一蹬，脚下涌起一道浪（之后的移动由 kit 的 drive_move 接管）----
		"fn29_q": {"name": "踏浪", "seq": "fn29_kick", "hit": 0.12, "chain": 99.0, "cancel": 0.2, "end": 0.24, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 冰瀑天垂：双手往天上一举（身后水往上飞）→ 一按，身前垂下水帘、冻成冰墙 ----
		"fn29_r": {"name": "冰瀑天垂", "seq": "fn29_curtain", "hit": 0.22, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 天河倒悬：一引一引，三道瀑布依次砸下 ----
		"fn29_ae": {"aw": true, "name": "天河倒悬", "seq": "fn29_call", "hit": 0.14, "chain": 99.0, "cancel": 0.4, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 万里凝霜：一按，霜浪沿所有水道跑一遍 ----
		"fn29_az": {"aw": true, "name": "万里凝霜", "seq": "fn29_push", "hit": 0.16, "chain": 99.0, "cancel": 0.4, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 怒涛：冲浪 5 秒、浪头 3.5 米 ----
		"fn29_aq": {"aw": true, "name": "怒涛", "seq": "fn29_kick", "hit": 0.12, "chain": 99.0, "cancel": 0.2, "end": 0.24, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 冰河纪（终结）：双掌按地 → 水漫 10 米（0.6 秒）→ 一口气全冻 → 冰面炸碎；放完觉醒和传承一起结束 ----
		"fn29_ar": {"aw": true, "name": "冰河纪", "seq": "fn29_flood", "hit": 0.15, "chain": 99.0, "cancel": 99.0, "end": 1.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "飞瀑", "desc": "目标脚下（18 米内，没有目标 = 前方 12 米）0.35 秒预警圈（半径 2.6）后一道瀑布砸下：0.6、往外推、湿 4 秒；从你脚下到落点铺一条水道（6 秒）", "cd": 7.0, "mp": 0.0,
			"awake_name": "天河倒悬", "awake": "天河倒悬：朝目标一排三道瀑布（间隔 4 米、0.15 秒依次），每道 0.45（同一人最多 1.0）、都湿、都留水道", "awake_cd": 6.0},
		{"key": "Z", "name": "凝霜刺", "desc": "身前 9 米、50° 扇面一片冰刺：0.45；湿的人 0.3 秒结霜后冻住（PvE 1.2 秒 / 真人 0.6 秒）+0.25；扇面里的水道变冰道。不湿不冻", "cd": 9.0, "mp": 0.0,
			"awake_name": "万里凝霜", "awake": "万里凝霜：一道霜浪沿你所有的水道跑一遍（36 米/秒）：水道上 / 旁边 2 米的人 0.6、湿的冻住；水道全变冰道（没有水道时 = 凝霜刺）", "awake_cd": 8.0},
		{"key": "Q", "name": "踏浪", "desc": "脚下涌起一道浪，冲浪 3 秒（不在水道上也能冲，转弯有惯性）：撞到的人 0.35 + 推开 + 湿（每人一次），身后一路水道。再按 Q 或按跳 = 跃下浪头：落点 2.5 米 0.25 + 湿", "cd": 12.0, "mp": 0.0,
			"awake_name": "怒涛", "awake": "怒涛：冲浪 5 秒、浪头 3.5 米，撞到的人被浪卷着走（每 0.5 秒 0.1、最多五下），收尾大浪拍下 0.4", "awake_cd": 11.0},
		{"key": "R", "name": "冰瀑天垂", "desc": "身前 6 米垂下一道 12 米宽的水帘（0.5 秒）：帘里的人 0.65 + 湿，随即冻成冰墙 4 秒（4 米高、实心，挡人挡飞行物），帘里湿的直接冻住 +0.25", "cd": 16.0, "mp": 0.0,
			"awake_name": "冰河纪", "awake": "终结「冰河纪」：身周 10 米水漫上来（0.6 秒，圈里全湿），一口气全冻（1.5 秒 / 真人 0.8 秒），冰面炸碎 1.8、破防。放完觉醒和传承一起结束，水道 / 冰墙全清", "awake_cd": 3.0, "finisher": true},
	],
}
