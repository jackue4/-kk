extends RefCounted
## 上古传承「逐影飞星」（2026-12-02，凡阶 · 武；设计 _tasks/inherit/zhuying_feixing/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/zhuying_feixing/：inherit_registry.gd 自动登记（名录 def 留空），号段 2410~2439，招式 / 姿势前缀 zf47_。
## 对标 Blox Fruits 的 Blizzard（Snowflake Shuriken）+ Light（Reflection Kick）+ Portal（Portal Dash）+ Tiger（Body Flicker）。核心「影位 / 影闪」：
##   每颗扎住的飞星（扎人 / 扎地 / 飞满悬停）都是影位；传承中按闪现 = 瞬移到最新那颗星（星在人身上 = 落在他背后，1 秒内下一击背刺 +0.2）。
##   E 飞星（两发）→ 七星连珠   Z 星斩（有星在人身上 = 瞬到他身边 X 斩）→ 影分身斩   Q 星落（抛五颗落进圈）→ 星陨   R 千影步（依次瞬过所有影位）→ 逐影·流星雨（终结）
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）/ _tick 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const YEDIAN := Color(0.3, 0.32, 0.78)      # 平时：夜靛（星银只做刃尖 / 星点）
const XINGZI := Color(0.6, 0.34, 0.92)      # 觉醒：星紫（白金只做星芒尖）

const DEF := {
	"name": "逐影飞星", "title": "上古传承",
	"glyph": "逐",
	"kit": "res://scripts/inherit/zhuying_feixing/kit_zhuying_feixing.gd", "node": "ZhuyingFeixingKit", "look": "res://scripts/inherit/zhuying_feixing/look_zhuying_feixing.gd",
	"palette": {"base": YEDIAN, "aw": XINGZI, "ui": Color(0.2, 0.2, 0.55), "ui_aw": Color(0.42, 0.2, 0.7), "btn": YEDIAN, "btn_aw": XINGZI},
	"desc": "逐影飞星：15 秒里四招换成飞星 —— 扎住的飞星（扎在人身上、地上，或飞满悬在空中）都是「影位」，闪现改成瞬移到最新那颗星；星在人身上就闪到他背后，1 秒内的下一击背刺 +0.2。扔、闪、扔、闪 = 空中接力。腰间四枚飞星亮几枚 = E 还剩几发。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "zf47_awk",
	# 传承登场演出（inherit_cine.gd）：腰间飞星甩出去排成北斗再收回（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["星", "斩", "落", "影"], "touch_awake": ["珠", "分", "陨", "雨"],
	"moves": {
		# ---- 吃下去：抬手一甩，腰间四枚飞星往外甩开（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"zf47_eat": {"name": "逐影飞星", "seq": "zf47_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：飞星排成北斗七星再收回 ----
		"zf47_awk": {"aw": true, "name": "北斗", "seq": "zf47_awk", "hit": 0.25, "chain": 99.0, "cancel": 99.0, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 飞星：右手从左肩往前一甩（快、两发能连着扔；星在 hit 那一下飞出去）----
		"zf47_e": {"name": "飞星", "seq": "zf47_throw", "hit": 0.1, "chain": 99.0, "cancel": 0.22, "end": 0.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.04, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 星斩：两手交叉一记 X 斩（有星在人身上 = 先瞬过去；没有 = 冲斩 9 米，位移由 kit 每帧给）----
		"zf47_z": {"name": "星斩", "seq": "zf47_xcut", "hit": 0.14, "chain": 99.0, "cancel": 0.45, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 星落：双手往上一抛，五颗星飞上去再落进目标身边 4 米的圈 ----
		"zf47_q": {"name": "星落", "seq": "zf47_toss", "hit": 0.16, "chain": 99.0, "cancel": 0.38, "end": 0.48, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.06, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 千影步：依次瞬过所有影位（每跳 0.12 秒，位置由 kit 摆），放完 kit 收招 ----
		"zf47_r": {"name": "千影步", "seq": "zf47_hops", "hit": 0.08, "chain": 99.0, "cancel": 1.4, "end": 1.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 七星连珠：0.6 秒里左右手连掷七枚（kit 在 _tick 里一枚枚放）----
		"zf47_ae": {"aw": true, "name": "七星连珠", "seq": "zf47_throw7", "hit": 0.06, "chain": 99.0, "cancel": 0.7, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 影分身斩：瞬到他背后，原地的影分身同时冲过来，两面夹击 ----
		"zf47_az": {"aw": true, "name": "影分身斩", "seq": "zf47_xcut", "hit": 0.16, "chain": 99.0, "cancel": 0.5, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.06, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 星陨：七颗、6 米圈，落地定身 ----
		"zf47_aq": {"aw": true, "name": "星陨", "seq": "zf47_toss", "hit": 0.16, "chain": 99.0, "cancel": 0.42, "end": 0.52, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 逐影·流星雨（终结）：瞬过所有影位 → 冲上 15 米 → 往下撒一场流星雨；放完觉醒和传承一起结束 ----
		"zf47_ar": {"aw": true, "name": "逐影·流星雨", "seq": "zf47_rain", "hit": 0.08, "chain": 99.0, "cancel": 99.0, "end": 3.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "飞星", "desc": "掷出一枚四角飞星（45 米 / 秒、28 米、自动瞄）：扎在人身上 0.4、跟着他 3 秒；没中就扎进地里 / 飞满悬停 —— 都是影位。两发，每发 3.5 秒回。护体挡得住（挡下的星掉在他脚边）", "cd": 3.5, "mp": 0.0,
			"awake_name": "七星连珠", "awake": "七星连珠：0.6 秒里连掷七枚（一条线），每枚 0.18、每枚都是影位（同一人最多吃 0.9）", "awake_cd": 5.0},
		{"key": "Z", "name": "星斩", "desc": "有星扎在人身上：那颗星先亮 0.12 秒，瞬到他身边一记 X 斩穿过去（0.7、击退，星收回）；没有：往前冲斩 9 米（0.55）", "cd": 8.0, "mp": 0.0,
			"awake_name": "影分身斩", "awake": "影分身斩：瞬到他背后，原地留一个影分身同时冲过来，两面夹击 X 斩（0.55 + 0.55）", "awake_cd": 8.0},
		{"key": "Q", "name": "星落", "desc": "往上抛五颗星，0.7 秒后落进目标身边 4 米的圈（地上预警）：每颗 0.15（同一人最多 0.45）；落下的星全是影位", "cd": 12.0, "mp": 0.0,
			"awake_name": "星陨", "awake": "星陨：七颗、6 米圈，每颗 0.2（同一人最多 0.6），落地定身 0.4 秒（真人 0.25）", "awake_cd": 11.0},
		{"key": "R", "name": "千影步", "desc": "依次瞬过所有影位（最多 5 个，每跳 0.12 秒）：每到一处 2.5 米内的人 0.22（同一人最多 0.66），最后一处一圈 0.3；没有影位就先抛三颗再跳。影位都是公开的：别站在星旁边", "cd": 15.0, "mp": 0.0,
			"awake_name": "逐影·流星雨", "awake": "终结「逐影·流星雨」：瞬过所有影位（每处 0.1，同一人最多 0.6）→ 冲上 15 米 → 往下撒一场流星雨（8 米圈、1 秒，1.2）。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
