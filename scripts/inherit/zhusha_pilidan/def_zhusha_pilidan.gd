extends RefCounted
## 上古传承「朱砂霹雳弹」（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/zhusha_pilidan/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/zhusha_pilidan/：inherit_registry.gd 自动登记（名录 def 留空），号段 2080~2109，招式 / 姿势前缀 zp36_。
## 对标 Blox Fruits 的 Bomb（粘弹 / 地雷 / 自爆）+ Rocket（Missile Fist / Rocket Crash）+ Spike（刺雷）。核心规则「引信 / 连爆」：
##   朱砂弹粘在人身上 1.6 秒后自己炸；你的任何一次爆炸都会把范围里还没炸的朱砂弹 / 地雷当场点着（每颗 +0.15、再炸一圈）。
##   E 朱砂弹（腰间三颗 = 三发）→ 连珠紫霄   Z 霹雳掌（冲刺一按、上挑）→ 霹雳擒拿   Q 地雷阵 → 千雷阵   R 霹雳冲天（自崩起跳砸下）→ 霹雳朱砂劫（终结自爆）
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const ZHUSHA := Color(0.92, 0.22, 0.08)     # 平时：朱砂朱红
const ZIXIAO := Color(0.82, 0.36, 1.0)      # 觉醒：紫霄雷紫

const DEF := {
	"name": "朱砂霹雳弹", "title": "上古传承",
	"glyph": "朱",
	"kit": "res://scripts/inherit/zhusha_pilidan/kit_zhusha_pilidan.gd", "node": "ZhushaPilidanKit", "look": "res://scripts/inherit/zhusha_pilidan/look_zhusha_pilidan.gd",
	"palette": {"base": ZHUSHA, "aw": ZIXIAO, "ui": Color(0.72, 0.16, 0.06), "ui_aw": Color(0.6, 0.24, 0.85), "btn": ZHUSHA, "btn_aw": ZIXIAO},
	"desc": "朱砂霹雳弹：15 秒里四招换成爆破 —— 扔出去的朱砂弹粘在人身上，冒着引信 1.6 秒后自己炸；霹雳掌、地雷、霹雳冲天的爆炸会把范围里的朱砂弹一起点爆（连爆）。腰间三颗雷珠就是弹药。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "zp36_awk",
	# 传承登场演出（inherit_cine.gd）：腰间雷珠往外一炸再收回（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["弹", "掌", "雷", "冲"], "touch_awake": ["珠", "擒", "阵", "劫"],
	"moves": {
		# ---- 吃下去：合手 → 一展，腰间三颗雷珠炸开再收回（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"zp36_eat": {"name": "朱砂霹雳弹", "seq": "zp36_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：雷珠转紫、身上一圈紫电弧 ----
		"zp36_awk": {"aw": true, "name": "紫霄", "seq": "zp36_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 朱砂弹：右手举到肩后一甩（快、可以连着按；弹在 hit 那一下飞出去）----
		"zp36_e": {"name": "朱砂弹", "seq": "zp36_toss", "hit": 0.12, "chain": 99.0, "cancel": 0.24, "end": 0.34, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 霹雳掌：冲刺贴上去（10 米内的目标；没目标往前冲）一掌按出一团爆炸 ----
		"zp36_z": {"name": "霹雳掌", "seq": "zp36_palm", "hit": 0.22, "chain": 99.0, "cancel": 0.55, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "lunge": true, "lunge_v": 40.0, "reach": 1.0, "fx": "z"},
		# ---- Q 地雷阵：双手往两侧一撒，身周一圈六颗悬空的刺雷 ----
		"zp36_q": {"name": "地雷阵", "seq": "zp36_scatter", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 霹雳冲天：脚下一炸崩起来（hit = 起跳），沿弧线 0.6 秒飞到落点砸下；整段霸体、位移由 kit 每帧给 ----
		"zp36_r": {"name": "霹雳冲天", "seq": "zp36_leap", "hit": 0.1, "chain": 99.0, "cancel": 1.15, "end": 1.15, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 连珠紫霄：左右手连甩，一次三颗会追人的紫雷珠 ----
		"zp36_ae": {"aw": true, "name": "连珠紫霄", "seq": "zp36_toss3", "hit": 0.12, "chain": 99.0, "cancel": 0.35, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 霹雳擒拿：冲 12 米抓住人，一掌炸飞 + 种一颗大雷，1 秒后雷链把人拽回来 ----
		"zp36_az": {"aw": true, "name": "霹雳擒拿", "seq": "zp36_palm", "hit": 0.24, "chain": 99.0, "cancel": 0.55, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.06, "swords": 0,
			"show": true, "lunge": true, "lunge_v": 55.0, "reach": 1.0, "fx": "az"},
		# ---- 觉醒 Q 千雷阵：八颗追人的雷一圈，一颗炸其余的沿电弧连环炸 ----
		"zp36_aq": {"aw": true, "name": "千雷阵", "seq": "zp36_scatter", "hit": 0.2, "chain": 99.0, "cancel": 0.45, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 霹雳朱砂劫（终结）：三颗雷珠合成巨雷托过头顶，蓄 1 秒自爆（9 米），放完觉醒和传承一起结束 ----
		"zp36_ar": {"aw": true, "name": "霹雳朱砂劫", "seq": "zp36_jie", "hit": 0.1, "chain": 99.0, "cancel": 99.0, "end": 1.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "朱砂弹", "desc": "抛出一颗朱砂弹（22 米内锁人），粘在碰到的人身上，引信 1.6 秒后炸（0.35，半径 2.4）。腰间三颗雷珠 = 三发，两发最短隔 0.3 秒，每 2.6 秒回一颗。被粘的人闪现能把弹甩掉", "cd": 2.6, "mp": 0.0,
			"awake_name": "连珠紫霄", "awake": "连珠紫霄：一次甩出三颗会追人的紫雷珠（每颗 0.4，引信 1.0 秒），炸的时候电弧点着 6 米内别的雷", "awake_cd": 6.0},
		{"key": "Z", "name": "霹雳掌", "desc": "冲到 10 米内的目标身前一掌按爆（0.75，半径 2.4，上挑浮空），把他身上粘着的朱砂弹全部点爆（每颗 +0.15）。护体挡得住；打空收招 0.6 秒", "cd": 8.0, "mp": 0.0,
			"awake_name": "霹雳擒拿", "awake": "霹雳擒拿：冲 12 米抓住人一掌炸飞（0.55）并种一颗大雷，1 秒后大雷炸响、雷链把人拽回身前（0.55）", "awake_cd": 8.0},
		{"key": "Q", "name": "地雷阵", "desc": "身周 3.5 米撒一圈六颗悬空刺雷，0.5 秒上膛、留 8 秒；敌人靠近 1.4 米咔一声 0.2 秒后炸（0.3，半径 2.2，弹起）。雷也会被你的爆炸连爆", "cd": 12.0, "mp": 0.0,
			"awake_name": "千雷阵", "awake": "千雷阵：八颗雷一圈（4.5 米），会飘向 8 米内的敌人；一颗炸响，其余沿电弧一颗接一颗全炸（同一人最多吃三颗）", "awake_cd": 11.0},
		{"key": "R", "name": "霹雳冲天", "desc": "脚下一炸把自己崩起来（0.15，震开贴身的人），弧线飞向 18 米内的目标、0.6 秒后砸下：落地爆炸 0.85（半径 4，击飞）。落点起跳时就定死、地上红圈预警", "cd": 15.0, "mp": 0.0,
			"awake_name": "霹雳朱砂劫", "awake": "终结「霹雳朱砂劫」：三颗雷珠合成巨雷托过头顶，蓄 1 秒后自爆 —— 9 米圈 1.8、破防、击飞，点爆圈里所有的雷。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
