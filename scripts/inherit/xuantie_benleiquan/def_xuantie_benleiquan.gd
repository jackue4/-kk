extends RefCounted
## 上古传承「玄铁奔雷拳」（2026-12-02，灵阶 · 武；设计 _tasks/inherit/xuantie_benleiquan/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/xuantie_benleiquan/：inherit_registry.gd 自动登记（名录 def 留空），号段 1090~1119，招式 / 姿势前缀 xb3_。
## 核心：雷劲 0~100（跑得越快攒得越多、冲锋 / 英雄 M1 打中也攒，站着散、挨打泄），满了 = 满雷：下一个技能换「雷爆」版。
## 招式表里全是 "show"（没有拳脚判定）：判定在 kit 的 _layer_fx（hit）/ _tick 里算。Q 奔雷冲锋不是招式表里的招（按住蹲身蓄、松手冲 = drive_move 接管）。
## 故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BASE := Color(0.25, 0.92, 1.0)      # 电青雷
const AWC := Color(1.0, 0.25, 0.12)       # 赤雷

const DEF := {
	"name": "玄铁奔雷拳", "title": "上古传承",
	"glyph": "雷",
	"kit": "res://scripts/inherit/xuantie_benleiquan/kit_xuantie_benleiquan.gd", "node": "XuantieBenleiquanKit", "look": "res://scripts/inherit/xuantie_benleiquan/look_xuantie_benleiquan.gd",
	"palette": {"base": BASE, "aw": AWC, "ui": Color(0.12, 0.62, 0.78), "ui_aw": Color(0.82, 0.18, 0.08), "btn": BASE, "btn_aw": AWC},
	"desc": "玄铁奔雷拳：身上攒「雷劲」—— 跑得越快攒得越多（冲锋、拳脚打中也攒，站着不动会散、挨打会泄），背后那道雷纹亮满 = 满雷：下一个技能换成「雷爆」版。Q 奔雷冲锋：按住蹲身蓄力、松手一头冲出去，停不下来、只能慢慢拐，撞上人就顶着走，撞上墙就是一记重砸。15 秒，结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "xb3_awk",
	"touch": ["拳", "踏", "冲", "雷"], "touch_awake": ["连", "万", "车", "殛"],
	"cine_title": "玄铁奔雷", "cine_sub": "雷劲在身 · 一往无前", "cine_col": BASE,
	"moves": {
		"xb3_eat": {"name": "玄铁奔雷拳", "seq": "xb3_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"xb3_awk": {"aw": true, "name": "觉醒", "seq": "xb3_awk", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# E 奔雷拳：拳往后一收 0.2 秒 → 冲拳突进 6 米（判定在冲到的那一下）
		"xb3_e": {"name": "奔雷拳", "seq": "xb3_punch", "hit": 0.34, "chain": 99.0, "cancel": 0.62, "end": 0.66, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# Z 雷鸣踏：抬脚 0.3 秒（落到地面、脚下一圈电火花）→ 跺地
		"xb3_z": {"name": "雷鸣踏", "seq": "xb3_stomp", "hit": 0.32, "chain": 99.0, "cancel": 0.66, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# Q 冲锋撞墙 / 急停的重砸（冲锋本身是 drive_move，不在招式表里）
		"xb3_slam": {"name": "奔雷冲锋", "seq": "xb3_slam", "hit": 0.06, "chain": 99.0, "cancel": 0.42, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "slam"},
		# R 天雷贯顶：蹬起 8 米（0.35 秒）→ 砸向落点（预警 0.45 秒）
		"xb3_r": {"name": "天雷贯顶", "seq": "xb3_sky", "hit": 0.82, "chain": 99.0, "cancel": 1.15, "end": 1.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# 觉醒 E 雷神三连：三下奔雷拳，每下 0.4 秒内接下一下（第三下必满雷版）
		"xb3_ae": {"aw": true, "name": "雷神三连", "seq": "xb3_punch3", "hit": 0.24, "chain": 99.0, "cancel": 0.5, "end": 0.52, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# 觉醒 Z 万雷踏：跺地后三道雷环往外荡
		"xb3_az": {"aw": true, "name": "万雷踏", "seq": "xb3_stomp", "hit": 0.32, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "az"},
		# 觉醒 R 九霄雷殛（终结）：冲天 → 铁雷流星砸落
		"xb3_ar": {"aw": true, "name": "九霄雷殛", "seq": "xb3_fin", "hit": 0.1, "chain": 99.0, "cancel": 3.6, "end": 3.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "奔雷拳", "desc": "拳往后一收、冲拳突进 6 米：0.8、击退。满雷：雷崩拳 —— 拳前再轰出一道 14 米雷柱（0.25，打中的人再跳一道雷到旁边的人）", "cd": 6.0, "mp": 0.0,
			"awake_name": "雷神三连", "awake": "三下奔雷拳连冲（每下 0.4 秒内接下一下、方向能改），每下 0.45；第三下必是雷崩拳", "awake_cd": 7.0},
		{"key": "Z", "name": "雷鸣踏", "desc": "抬脚（脚下一圈电火花）落地一跺：5 米圈 0.6、硬直，只打离地 2.5 米以内的人（飞高就躲开）。满雷：留一圈 7 米雷域 2 秒（每 0.5 秒 0.1）", "cd": 9.0, "mp": 0.0,
			"awake_name": "万雷踏", "awake": "跺地后三道雷环一圈接一圈往外荡（5 / 8 / 11 米），每环 0.5，一人最多吃两环", "awake_cd": 8.0},
		{"key": "Q", "name": "奔雷冲锋", "desc": "按住蹲身蓄力（0.4~1.2 秒）、松手一头冲出去：停不下来、每秒只能拐 70°。撞到人 0.35 并顶着走，撞墙 / 再按 Q 重砸 0.35。冲锋攒雷劲", "cd": 11.0, "mp": 0.0,
			"awake_name": "雷霆战车", "awake": "冲锋 3 秒、每秒能拐 110°；撞完一个人自动拐向 15 米内的下一个（最多两次），每次重砸 0.5", "awake_cd": 10.0},
		{"key": "R", "name": "天雷贯顶", "desc": "蹬起 8 米，对 16 米内的目标落点（地上 4.5 米圈预警 0.45 秒）一拳砸下：0.9、打飞。满雷：九天雷殛 —— 先劈一道天雷，再顺着雷柱砸下（1.2）", "cd": 15.0, "mp": 0.0,
			"awake_name": "九霄雷殛", "awake": "终结：冲上 30 米高空化作一颗铁雷流星，锁定目标砸落（6 米圈预警 1 秒）：2.1、打飞、大坑、六道天雷。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
