extends RefCounted
## 上古传承「引魂铃」（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/yinhun_ling/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/yinhun_ling/：inherit_registry.gd 自动登记（名录 def 留空），号段 1150~1179，招式 / 姿势前缀 yl5_。
## 定位：中距离的「叠印 → 引爆」控制流。每一声铃给对手挂一枚「魂印」（最多 3 枚 = 离魂），R 摄魂把带印的人的魂一次扯回铃里。
##   E 震魂铃（锥形声浪）→ 三清铃   Z 引魂索（勾人拽回）→ 万魂索   Q 镇魂钟（钟笼罩人、敲响续印）→ 九幽钟狱   R 摄魂（按印数引爆）→ 万魂归铃（终结）
## 对标 Blox：Sound（叠层 / 锥形音波）、Dark（Black Hole 拉人困人）、Ghost（先标记后引爆、魂离体）。
## 招式都是 "show"：判定在 kit 的 _layer_fx 的 hit 那一下自己算（声浪按波前到达时刻延时判）。只有 R / 终结 / 开场带霸体（灵阶的取舍：E Z Q 能被打断）。
## 常量表达式里不能调方法（Color.darkened 之类），颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const JADE := Color(0.32, 0.9, 0.76)       # 平时：青玉魂光
const NETHER := Color(0.74, 0.5, 1.0)      # 觉醒：冥紫

const DEF := {
	"name": "引魂铃", "title": "上古传承",
	"glyph": "铃",
	"kit": "res://scripts/inherit/yinhun_ling/kit_yinhun_ling.gd", "node": "YinhunLingKit", "look": "res://scripts/inherit/yinhun_ling/look_yinhun_ling.gd",
	"palette": {"base": JADE, "aw": NETHER, "ui": Color(0.12, 0.56, 0.48), "ui_aw": Color(0.5, 0.28, 0.82),
		"btn": Color(0.28, 0.82, 0.7), "btn_aw": Color(0.7, 0.46, 1.0)},
	"desc": "引魂铃：15 秒里四招换成摇铃引魂 —— 每一声铃在对手身上挂一枚「魂印」（头顶一只小铃，最多三枚，三枚 = 离魂）。震魂铃推出锥形声浪，引魂索把人勾回身前，镇魂钟罩住一片、钟响续印，摄魂把所有带印的人的魂一次扯回铃里（印越多越重，离魂的还被定住拽过来）。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "yl5_awk",
	# 传承登场演出（inherit_cine.gd）：铃从掌心长出来、三魂散开、身边一圈声环（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.7, "fov": 55.0},
	"touch": ["铃", "索", "钟", "摄"], "touch_awake": ["清", "魂", "狱", "归"],
	"moves": {
		# ---- 吃下去：举铃一摇（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"yl5_eat": {"name": "引魂铃", "seq": "yl5_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：铃举过头一摇，身边一圈平躺声浪（0.3、挂 1 枚）----
		"yl5_awk": {"aw": true, "name": "魂铃九响", "seq": "yl5_awk", "hit": 0.35, "chain": 99.0, "cancel": 99.0, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 震魂铃：铃收到身侧、往前一摇（前摇 0.24），锥形声浪 ----
		"yl5_e": {"name": "震魂铃", "seq": "yl5_ring", "hit": 0.24, "chain": 99.0, "cancel": 0.5, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"yl5_ae": {"aw": true, "name": "三清铃", "seq": "yl5_ring3", "hit": 0.2, "chain": 99.0, "cancel": 0.85, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 引魂索：铃往后一抡、往前甩出（前摇 0.24 = kit.Z_HIT；按下就锁方向，出手到判定 ≥ 0.42 秒）----
		"yl5_z": {"name": "引魂索", "seq": "yl5_throw", "hit": 0.24, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"yl5_az": {"aw": true, "name": "万魂索", "seq": "yl5_throw", "hit": 0.24, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 镇魂钟：铃举起、往下一按（钟从天上罩下来）----
		"yl5_q": {"name": "镇魂钟", "seq": "yl5_press", "hit": 0.28, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"yl5_aq": {"aw": true, "name": "九幽钟狱", "seq": "yl5_press", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 摄魂：铃高举一摇（前摇 0.3：魂线连到每个带印的人）----
		"yl5_r": {"name": "摄魂", "seq": "yl5_toll", "hit": 0.3, "chain": 99.0, "cancel": 0.7, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 万魂归铃（终结）：铃往天上一抛（0.25）→ 巨铃长大、扯魂（0.9）→ 双手往下一拽，巨铃砸落 ----
		"yl5_ar": {"aw": true, "name": "万魂归铃", "seq": "yl5_fin", "hit": 0.25, "chain": 99.0, "cancel": 1.45, "end": 1.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "震魂铃", "desc": "举铃一摇，一道锥形声浪往前推 13 米（60°），波前到谁打谁：0.7、击退、挂 1 枚魂印。前摇 0.24 秒，侧移 / 闪现出锥就躲开",
			"cd": 6.0, "mp": 0.0,
			"awake_name": "三清铃", "awake": "连摇三下：左前 / 正前 / 右前三道声浪（各 15 米、0.4、各挂 1 枚魂印），三道都吃到 = 离魂", "awake_cd": 8.0},
		{"key": "Z", "name": "引魂索", "desc": "甩出勾魂索 16 米，勾住第一个碰到的人拽到身前：0.8、挂 1 枚。对身上有 2 枚以上魂印的人自动瞄准、22 米、勾魂 +0.25。打空收索 0.5 秒（不能出招、走得慢）",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "万魂索", "awake": "一次甩出三条索（扇形，18 米），各勾一人一起拽回：每人 0.8、挂 2 枚魂印", "awake_cd": 9.0},
		{"key": "Q", "name": "镇魂钟", "desc": "14 米内最近的敌人头上罩下一口青玉钟笼（地上预警 0.45 秒，半径 4.5）：落地 0.6、挂 1 枚；钟停 2 秒敲两响，钟里的人每响 0.15、挂 1 枚、往钟心拉。闪出预警圈 / 两响之间走出钟就躲开",
			"cd": 12.0, "mp": 0.0,
			"awake_name": "九幽钟狱", "awake": "钟更大（半径 5.5）、停 2.5 秒敲三响（每响 0.2、挂 1 枚），最后炸开一圈 7 米声浪 0.3", "awake_cd": 11.0},
		{"key": "R", "name": "摄魂", "desc": "16 米内带魂印的人，魂被扯回铃里：0.35 + 0.25 × 印数（三枚 1.1），印清零；离魂（三枚）的再定身 1 秒、往这边拽。身边 5 米没印的 0.4。前摇 0.3 秒，跑出 16 米就躲开",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "万魂归铃", "awake": "终结：巨铃升空，22 米内所有人的魂被扯进铃里、人往铃下拽；巨铃砸下 6.5 米圈 2.1 + 0.15 × 印数、破防。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
