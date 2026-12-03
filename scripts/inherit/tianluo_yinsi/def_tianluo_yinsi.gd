extends RefCounted
## 上古传承「天罗银丝」（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/tianluo_yinsi/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/tianluo_yinsi/：inherit_registry.gd 自动登记（名录 def 留空），号段 1990~2019，招式 / 姿势前缀 ty33_。
## 对标 Blox Fruits 的 Spider（Multi-string / Spider Path / Ultimate Thread / 茧）。核心「缠」：
##   银丝 / 网打中各给一层缠（4 秒不续就散），两层 = 定身（野怪 0.9 秒 / 真人 0.55 秒，之后 2 秒不再被定）；闪现挣掉一层。
##   射空的丝钉在地上变「绊丝」（8 米、离地 1 米、5 秒），踩过去 +1 缠、绊一下，丝断。空中按跳 = 射丝荡过去（钟摆）。
##   E 银丝射（三根一扇）→ 千丝   Z 牵丝（拽自己过去 / 定住的拽过来）→ 傀儡丝   Q 天罗网（罩下去两层）→ 天罗地网   R 收网（缠多少层吃多少）→ 万丝归茧（终结）
## 招式都是 "show"：判定 / 位移在 kit 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const MOON := Color(0.62, 0.74, 0.95)      # 平时：月银里偏一点钢蓝（键字 / 招式主色）
const FROST := Color(0.72, 0.55, 1.0)      # 觉醒：霜银冷紫

const DEF := {
	"name": "天罗银丝", "title": "上古传承",
	"glyph": "丝",
	"kit": "res://scripts/inherit/tianluo_yinsi/kit_tianluo_yinsi.gd", "node": "TianluoYinsiKit", "look": "res://scripts/inherit/tianluo_yinsi/look_tianluo_yinsi.gd",
	"palette": {"base": MOON, "aw": FROST, "ui": Color(0.36, 0.48, 0.72), "ui_aw": Color(0.5, 0.34, 0.8), "btn": MOON, "btn_aw": FROST},
	"desc": "天罗银丝：15 秒里四招换成布网 —— 银丝打中缠一层，两层就定身；射空的丝钉在地上变成绊丝，网罩下去直接两层；收网把缠着的人一把拽到一起。空中按跳射丝荡过去。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "ty33_awk",
	# 传承登场演出（inherit_cine.gd）：背后网盘张开（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["射", "牵", "网", "收"], "touch_awake": ["千", "傀", "罗", "茧"],
	"moves": {
		# ---- 吃下去：双手一展，背后网盘张开（只摆姿势；画面在 kit 的 "eat"）----
		"ty33_eat": {"name": "天罗银丝", "seq": "ty33_eat", "hit": 0.25, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：网盘张到 4 米再收回，四周射出一圈银丝钉在地上（变绊丝）----
		"ty33_awk": {"aw": true, "name": "霜丝", "seq": "ty33_awk", "hit": 0.2, "chain": 99.0, "cancel": 99.0, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 银丝射：双手往前一弹，一扇三根丝（kit 按飞行算）----
		"ty33_e": {"name": "银丝射", "seq": "ty33_shoot", "hit": 0.1, "chain": 99.0, "cancel": 0.28, "end": 0.38, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 牵丝：一根丝钉住目标 → 把自己拽过去一脚（霸体）/ 定住的人拽过来。收招由 kit 结束 ----
		"ty33_z": {"name": "牵丝", "seq": "ty33_pull", "hit": 0.12, "chain": 99.0, "cancel": 99.0, "end": 1.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "z"},
		# ---- Q 天罗网：双手往前上方一抛，网 0.4 秒后罩到落点 ----
		"ty33_q": {"name": "天罗网", "seq": "ty33_toss", "hit": 0.16, "chain": 99.0, "cancel": 0.34, "end": 0.44, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 收网：双手往回一拽（前 0.3 秒所有丝一起发亮）----
		"ty33_r": {"name": "收网", "seq": "ty33_reel", "hit": 0.3, "chain": 99.0, "cancel": 0.55, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 千丝：一扇七根 ----
		"ty33_ae": {"aw": true, "name": "千丝", "seq": "ty33_shoot", "hit": 0.1, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 傀儡丝：钉住 → 从头顶抡过去砸到身后（两下）----
		"ty33_az": {"aw": true, "name": "傀儡丝", "seq": "ty33_pull", "hit": 0.12, "chain": 99.0, "cancel": 99.0, "end": 1.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "az"},
		# ---- 觉醒 Q 天罗地网：目标点罩一个 9 米的半球网，网边是墙 ----
		"ty33_aq": {"aw": true, "name": "天罗地网", "seq": "ty33_toss", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.48, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 万丝归茧（终结）：四面八方的丝把人裹成茧 → 绕着茧荡两圈 → 一脚踏碎。放完觉醒和传承一起结束 ----
		"ty33_ar": {"aw": true, "name": "万丝归茧", "seq": "ty33_cocoon", "hit": 0.1, "chain": 99.0, "cancel": 99.0, "end": 3.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "银丝射", "desc": "一扇三根银丝（±8°，24 米）：每根 0.22 + 一层缠（同一人最多吃两根）；射空的丝钉在地上，往回拉一根 8 米的绊丝（5 秒，踩到 +1 缠、绊一下、丝断）。侧移出扇就躲开", "cd": 6.0, "mp": 0.0,
			"awake_name": "千丝", "awake": "千丝：一扇七根（±25°），每根 0.18（同一人最多三根），射空的全变绊丝", "awake_cd": 6.0},
		{"key": "Z", "name": "牵丝", "desc": "一根丝钉住 20 米内的目标，把自己拽过去（0.35 秒，霸体）落地一脚 0.65；目标已经被定身 = 反过来把他拽到身前。丝是直线，侧移躲得开", "cd": 8.0, "mp": 0.0,
			"awake_name": "傀儡丝", "awake": "傀儡丝：钉住目标，把他从头顶抡过去砸到身后（0.55 + 0.55）", "awake_cd": 8.0},
		{"key": "Q", "name": "天罗网", "desc": "往 16 米内的目标点抛一张网（0.4 秒后罩下，地上先有落点圈）：半径 3.5，0.35 + 两层缠（直接定身）；网留 4 秒，里面的人每秒 +1 缠。飞高过去不黏", "cd": 13.0, "mp": 0.0,
			"awake_name": "天罗地网", "awake": "天罗地网：目标点罩下 9 米的半球网（5 秒）：落下 0.3；网边是墙，里面的人往外撞 = +2 缠、弹回去", "awake_cd": 11.0},
		{"key": "R", "name": "收网", "desc": "所有绊丝 / 网 / 缠着的人一起往回收：缠着的人被拽向网心（没网 = 拽向你），0.45 + 0.15 × 缠层（最多 0.75）、硬直 0.5；缠层清零。没被缠的不受影响；收之前 0.3 秒所有丝一起发亮", "cd": 14.0, "mp": 0.0,
			"awake_name": "万丝归茧", "awake": "终结「万丝归茧」：四面八方的丝把 20 米内最近的人裹成茧，你绕着茧荡两圈，一脚踏碎 1.8、破防；茧边 4 米 0.6。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
