extends RefCounted
## 上古传承「熔岩崩拳」（2026-12-02，玄阶 · 元素；设计 _tasks/inherit/rongyan_bengquan/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/rongyan_bengquan/：inherit_registry.gd 自动登记（名录 def 留空），号段 2140~2169，招式 / 姿势前缀 rb38_。
## 定位：中距离的布场 / 引爆 —— E / Z 在地上留熔池 / 熔脉，Q 从熔池钻地冒出，R 把所有熔池引爆成火山喷泉。对标 Blox 的 Magma（主）/ Quake / Portal。
##   E 熔岩崩拳 → 熔岩流星   Z 地脉崩 → 熔河决   Q 熔遁 → 地涌巨拳   R 火山崩 → 火山降世（终结）
## 招式全是 "show"（没有拳脚判定）：判定 / 画面 / 联机画面都在 kit 的 _layer_fx 的 hit 那一下。Q 是两段（钻地 rb38_q → 冒出 rb38_q2，kit 自己接）。
## 常量表达式里不能调方法（darkened 之类）。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const LAVA := Color(1.0, 0.42, 0.06)        # 平时：赤熔
const GOLD := Color(1.0, 0.74, 0.25)        # 觉醒：金熔

const DEF := {
	"name": "熔岩崩拳", "title": "上古传承",
	"glyph": "熔",
	"kit": "res://scripts/inherit/rongyan_bengquan/kit_rongyan_bengquan.gd", "node": "RongyanBengquanKit", "look": "res://scripts/inherit/rongyan_bengquan/look_rongyan_bengquan.gd",
	"palette": {"base": LAVA, "aw": GOLD, "ui": Color(0.72, 0.24, 0.04), "ui_aw": Color(0.9, 0.55, 0.1), "btn": Color(0.95, 0.4, 0.08), "btn_aw": Color(1.0, 0.72, 0.24)},
	"desc": "熔岩崩拳：15 秒里双拳裹上玄武岩、拳到之处留下熔岩 —— 熔岩崩拳扔出玄武岩巨拳、落点留一滩熔池，地脉崩一拳砸出 18 米地裂、把线上的人震上天、留一条熔脉，熔遁钻进地里从离敌人最近的熔池冒出来上勾，火山崩把场上所有熔池一起引爆成熔岩喷泉。站在自己的熔池里受伤 −20%（熔躯）。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "rb38_awk",
	"touch": ["拳", "裂", "遁", "崩"], "touch_awake": ["星", "河", "涌", "山"],
	"moves": {
		# ---- 吃下去：双拳一撞、砸向地面（霸体，只摆姿势；画面 / 脚下第一滩熔池在 kit 的 "eat"）----
		"rb38_eat": {"name": "熔岩崩拳", "seq": "rb38_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.85, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场「熔心」：合拳 → 展臂，身上的熔岩缝全亮（AwakenCine 的题字取 name）----
		"rb38_awk": {"aw": true, "name": "熔心", "seq": "rb38_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 熔岩崩拳：收拳 0.3 秒（不霸体：能被打断）→ 甩出玄武岩巨拳（飞行 / 判定在 kit 的 _fists）----
		"rb38_e": {"name": "熔岩崩拳", "seq": "rb38_throw", "hit": 0.3, "chain": 99.0, "cancel": 0.55, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "fist"},
		# ---- Z 地脉崩：举拳 → 砸地，裂缝沿地面往前跑（kit 的 _cracks）----
		"rb38_z": {"name": "地脉崩", "seq": "rb38_quake", "hit": 0.32, "chain": 99.0, "cancel": 0.6, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "quake"},
		# ---- Q 熔遁：蹲身没入（hit = 钻进地里；之后 kit 藏人、算出口，DIVE_T 秒后接 rb38_q2）----
		"rb38_q": {"name": "熔遁", "seq": "rb38_dive", "hit": 0.08, "chain": 99.0, "cancel": 99.0, "end": 0.95, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "dive"},
		"rb38_q2": {"name": "熔遁", "seq": "rb38_rise", "hit": 0.06, "chain": 99.0, "cancel": 0.42, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "rise"},
		# ---- R 火山崩：双拳高举（霸体）→ 砸地；身周一圈 + 所有熔池冒泡后接连喷发（kit 的 _erupt_all）----
		"rb38_r": {"name": "火山崩", "seq": "rb38_erupt", "hit": 0.42, "chain": 99.0, "cancel": 0.85, "end": 0.95, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.35, "push": 0.08, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "erupt"},
		# ---- 觉醒 E 熔岩流星：右拳指天，6 颗陨石一颗接一颗砸下（kit 的 _meteors）----
		"rb38_ae": {"aw": true, "name": "熔岩流星", "seq": "rb38_storm", "hit": 0.2, "chain": 99.0, "cancel": 0.5, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "storm"},
		# ---- 觉醒 Z 熔河决：双拳砸地，26 米熔岩河 + 岩浆浪 ----
		"rb38_az": {"aw": true, "name": "熔河决", "seq": "rb38_river", "hit": 0.32, "chain": 99.0, "cancel": 0.65, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.35, "push": 0.08, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "river"},
		# ---- 觉醒 Q 地涌巨拳：钻地更远，冒出来的是一只 5 米的玄武岩巨拳 ----
		"rb38_aq": {"aw": true, "name": "地涌巨拳", "seq": "rb38_dive", "hit": 0.08, "chain": 99.0, "cancel": 99.0, "end": 0.95, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "dive"},
		"rb38_aq2": {"aw": true, "name": "地涌巨拳", "seq": "rb38_rise", "hit": 0.06, "chain": 99.0, "cancel": 0.45, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.45, "push": 0.08, "swords": 0,
			"show": true, "root": true, "fx": "rise"},
		# ---- 觉醒 R 火山降世（终结）：双拳高举 → 砸地，目标脚下拱起火山喷发（kit 的 _volcano_*；全程无敌，放完 finish_all）----
		"rb38_ar": {"aw": true, "name": "火山降世", "seq": "rb38_volc", "hit": 0.45, "chain": 99.0, "cancel": 99.0, "end": 2.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "volcano"},
	},
	"skills": [
		{"key": "E", "name": "熔岩崩拳", "desc": "收拳 0.3 秒，扔出一只 2.2 米的玄武岩巨拳，直飞 26 米：砸中 1.0、轻推（人留在脚下的熔池里），炸开波及 3 米（0.3），落点留一滩熔池（3 米、6 秒）。扔空也会在落点留池。熔池里的敌人每 0.5 秒烫 0.08", "cd": 7.0, "mp": 0.0,
			"awake_name": "熔岩流星", "awake": "熔岩流星：右拳指天，6 颗熔岩陨石在 1.2 秒里一颗接一颗砸向目标（每颗落下前 0.5 秒地上有红光预警），每颗 2.6 米圈 0.32、留一滩熔池", "awake_cd": 9.0},
		{"key": "Z", "name": "地脉崩", "desc": "一拳砸地，裂缝沿地面往前跑 18 米，把线上（半宽 2 米、离地 4.5 米内）的人震上天（0.9），身后留一条熔脉（5 秒）。只走地面：飞高 5 米以上躲得开", "cd": 10.0, "mp": 0.0,
			"awake_name": "熔河决", "awake": "熔河决：裂成一条 26 米、4 米宽的熔岩河，岩浆浪沿河推过去：1.6、破防、把人推飞；河留 7 秒", "awake_cd": 9.0},
		{"key": "Q", "name": "熔遁", "desc": "钻进地里（0.45 秒无敌），从离目标最近的熔池冒出来（30 米内；没熔池朝目标钻 14 米），一记熔岩上勾：2.8 米圈 0.7、挑空；从熔池冒出更大（3.6 米、0.9）。出口提前 0.3 秒冒泡预警", "cd": 9.0, "mp": 0.0,
			"awake_name": "地涌巨拳", "awake": "地涌巨拳：钻地 30 米（没熔池 22 米），冒出来是一只 5 米的玄武岩巨拳往上一拳：4 米圈 1.6、破防、高高挑飞，留一滩熔池", "awake_cd": 8.0},
		{"key": "R", "name": "火山崩", "desc": "双拳砸地：身周 5 米 0.5、挑空；30 米内自己所有的熔池 / 熔脉冒泡 0.35 秒后接连喷发成熔岩喷泉，池里的人 0.8、挑空。没布池时只有身周一圈", "cd": 16.0, "mp": 0.0,
			"awake_name": "火山降世", "awake": "终结「火山降世」：40 米内最近的敌人脚下红光预警 1.1 秒，一座九米高的火山拱出地面喷发：9 米圈 2.4、破防、挑空，熔岩弹落一圈、场上熔池一起喷。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
