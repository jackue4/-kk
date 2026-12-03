extends RefCounted
## 上古传承「沧海明珠」（2026-12-02，灵阶 · 元素；设计 _tasks/inherit/canghai_mingzhu/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/canghai_mingzhu/：inherit_registry.gd 自动登记（名录 def 留空），号段 1120~1149，招式 / 姿势前缀 cm4_。
## 核心：潮汐 —— 吃下去起 3 秒涨潮 / 3 秒落潮轮换（脚下潮环看得见），同一招涨潮推、落潮拉；卡在潮转（±0.3 秒）放 E = 双浪。
## Q 珠中游（3C）：钻进大水珠漂（浮力 / 惯性 / 撞墙弹），珠里 M1 换成明珠弹（cm4_p1~p3，"proj"，原地出手）。
## 招式表里全是 "show"（root）：判定在 kit 的 _layer_fx / _layer_proj / _tick 里算。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BASE := Color(0.25, 0.6, 1.0)       # 海蓝（主色）
const AWC := Color(0.3, 1.0, 0.95)        # 夜海荧光青

const DEF := {
	"name": "沧海明珠", "title": "上古传承",
	"glyph": "珠",
	"kit": "res://scripts/inherit/canghai_mingzhu/kit_canghai_mingzhu.gd", "node": "CanghaiMingzhuKit", "look": "res://scripts/inherit/canghai_mingzhu/look_canghai_mingzhu.gd",
	"palette": {"base": BASE, "aw": AWC, "ui": Color(0.1, 0.4, 0.86), "ui_aw": Color(0.1, 0.62, 0.66), "btn": BASE, "btn_aw": AWC},
	"desc": "沧海明珠：跟着潮汐打 —— 脚下潮环 3 秒涨潮、3 秒落潮轮换（谁都看得见）：同一招涨潮时往外推、落潮时往里拉（拉的更痛）；卡在潮转那一下放「沧浪」= 双浪。Q 钻进一颗大水珠里漂（浮力、惯性、撞墙会弹），珠里挡轻击、M1 换成明珠弹，重击一下就打破。15 秒，结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "cm4_awk",
	"touch": ["浪", "珠", "泡", "潮"], "touch_awake": ["涛", "连", "遗", "吞"],
	"cine_title": "沧海明珠", "cine_sub": "潮起潮落 · 一珠藏海", "cine_col": Color(0.6, 0.85, 1.0),
	"moves": {
		"cm4_eat": {"name": "沧海明珠", "seq": "cm4_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"cm4_awk": {"aw": true, "name": "觉醒", "seq": "cm4_awk", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# E 沧浪：前摇 0.3 秒（身后海水往上涌）→ 14 米锥形浪
		"cm4_e": {"name": "沧浪", "seq": "cm4_wave", "hit": 0.3, "chain": 99.0, "cancel": 0.62, "end": 0.66, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# Z 明珠弹：扔出明珠（涨潮大珠 / 落潮一分三）
		"cm4_z": {"name": "明珠弹", "seq": "cm4_throw", "hit": 0.18, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# Q 珠中游：起手 0.25 秒（身周水花一圈）→ 钻进水珠
		"cm4_q": {"name": "珠中游", "seq": "cm4_dive", "hit": 0.25, "chain": 99.0, "cancel": 0.4, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# R 潮汐：前摇 0.5 秒（身后海水往上涌、潮环闪）→ 涨潮浪墙 / 落潮漩涡
		"cm4_r": {"name": "潮汐", "seq": "cm4_tide", "hit": 0.5, "chain": 99.0, "cancel": 0.95, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# 珠中 M1：明珠弹三连（远程：proj + root，原地出手）
		"cm4_p1": {"name": "珠弹", "seq": "cm4_shot1", "hit": 0.12, "chain": 0.3, "cancel": 0.32, "end": 0.42, "next": "cm4_p2",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.02, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		"cm4_p2": {"name": "珠弹", "seq": "cm4_shot2", "hit": 0.12, "chain": 0.3, "cancel": 0.32, "end": 0.42, "next": "cm4_p3",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.05, "push": 0.02, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		"cm4_p3": {"name": "大珠弹", "seq": "cm4_shot3", "hit": 0.16, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.03, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		# 觉醒 E 怒涛：先拉后推
		"cm4_ae": {"aw": true, "name": "怒涛", "seq": "cm4_wave2", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.95, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# 觉醒 Z 九珠连环
		"cm4_az": {"aw": true, "name": "九珠连环", "seq": "cm4_throw9", "hit": 0.12, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# 觉醒 Q 沧海遗珠：同珠中游（7 秒、碰到的人挨水）
		"cm4_aq": {"aw": true, "name": "沧海遗珠", "seq": "cm4_dive", "hit": 0.25, "chain": 99.0, "cancel": 0.4, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# 觉醒珠中 M1：追人的珠弹
		"cm4_ap1": {"aw": true, "name": "追珠", "seq": "cm4_shot1", "hit": 0.12, "chain": 0.3, "cancel": 0.32, "end": 0.42, "next": "cm4_ap2",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.02, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		"cm4_ap2": {"aw": true, "name": "追珠", "seq": "cm4_shot2", "hit": 0.12, "chain": 0.3, "cancel": 0.32, "end": 0.42, "next": "cm4_ap3",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.05, "push": 0.02, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		"cm4_ap3": {"aw": true, "name": "大追珠", "seq": "cm4_shot3", "hit": 0.16, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.03, "swords": 0,
			"show": true, "root": true, "proj": "pearl", "fx": "shot"},
		# 觉醒 R 潮汐吞天（终结）
		"cm4_ar": {"aw": true, "name": "潮汐吞天", "seq": "cm4_fin", "hit": 0.1, "chain": 99.0, "cancel": 3.3, "end": 3.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "沧浪", "desc": "前方 14 米一道浪（前摇 0.3 秒）：涨潮往外推 0.6；落潮回卷往里拉到身前 0.8；卡在潮转那一下（±0.3 秒）放 = 双浪（多一道反着来的 +0.2）", "cd": 6.0, "mp": 0.0,
			"awake_name": "怒涛", "awake": "不看潮相：一道回卷浪把人拉过来（0.6）紧接一道推浪拍飞（0.7）", "awake_cd": 6.0},
		{"key": "Z", "name": "明珠弹", "desc": "扔出明珠（会在地上 / 墙上弹 3 次）：涨潮珠子变大 0.6；落潮一分三（每颗 0.3）", "cd": 8.0, "mp": 0.0,
			"awake_name": "九珠连环", "awake": "九颗小珠接连扔出、各弹 3 次，每颗 0.15（一人最多 8 颗）", "awake_cd": 8.0},
		{"key": "Q", "name": "珠中游", "desc": "钻进一颗大水珠 5 秒：漂着走（按跳上浮、松开慢慢沉、撞墙弹回）；挡轻击（伤害 ×0.6、不硬直不击退），重击 / 破防一下打破；珠里 M1 = 明珠弹三连。再按 Q 出来", "cd": 12.0, "mp": 0.0,
			"awake_name": "沧海遗珠", "awake": "水珠 7 秒；碰到珠子的人每 0.5 秒 0.2（最多 5 下）；珠里的明珠弹会追人", "awake_cd": 11.0},
		{"key": "R", "name": "潮汐", "desc": "前摇 0.5 秒：涨潮 = 身前一道 12 米宽的浪墙往前推 0.8；落潮 = 脚下 10 米漩涡，三拍往里拉（每拍 0.2）+ 中心一道水柱 0.5", "cd": 15.0, "mp": 0.0,
			"awake_name": "潮汐吞天", "awake": "终结：明珠升到头顶长成 6 米月珠，潮相锁在大潮：先一个 14 米漩涡往里拉（三拍各 0.15），再从月珠里倒出一道海啸砸下 2.1。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
