extends RefCounted
## 上古传承「红线同心」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/hongxian_tongxin/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/hongxian_tongxin/：inherit_registry.gd 自动登记（名录 def 留空），号段 1930~1959，招式 / 姿势前缀 ht31_。
## 对标 Blox Fruits 的 Love（Heart Shot / Irresistible Attraction / Besto Friendo）+ Pain（Last Stand 同归）。核心「红线」：
##   E 射中一个人 = 连上 6 秒：我挨的打 25%（真人 20%）同步给他、我的招打中别人时他也挨 30%（一次连结合计封顶 0.6）；线长 14 米，他跑不掉、我背着他推摇杆 = 拔河。
## 招式都是 "show"：判定在 kit 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const YANZHI := Color(0.92, 0.12, 0.28)      # 平时：胭脂红
const JIANGZI := Color(0.62, 0.08, 0.35)     # 觉醒：绛紫（酒红）

const DEF := {
	"name": "红线同心", "title": "上古传承",
	"glyph": "缘",
	"kit": "res://scripts/inherit/hongxian_tongxin/kit_hongxian_tongxin.gd", "node": "HongxianTongxinKit", "look": "res://scripts/inherit/hongxian_tongxin/look_hongxian_tongxin.gd",
	"palette": {"base": YANZHI, "aw": JIANGZI, "ui": Color(0.6, 0.08, 0.18), "ui_aw": Color(0.42, 0.05, 0.25), "btn": YANZHI, "btn_aw": JIANGZI},
	"desc": "红线同心：15 秒里四招换成一根红线 —— 牵丝红线射中一个人就连上 6 秒：我挨的打 25% 同步到他身上，我的招打中别人时他也挨 30%；线长 14 米，他往外跑会被拽回来，我背着他推摇杆就是拔河；镜头把两人框在一起。被连的人连闪两次就能扯断。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "ht31_awk",
	# 传承登场演出（inherit_cine.gd）：身后那圈线一甩，金铃一响（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["线", "结", "桥", "劫"], "touch_awake": ["姻", "印", "仙", "契"],
	"moves": {
		"ht31_eat": {"name": "红线同心", "seq": "ht31_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"ht31_awk": {"aw": true, "name": "绛紫", "seq": "ht31_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.18, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 牵丝红线：右手一甩，线头金铃飞出去（飞行 / 命中在 kit 的 _tick）；已经连着 = 拽线 ----
		"ht31_e": {"name": "牵丝红线", "seq": "ht31_flick", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.38, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 同心结：双手一合、往前一推，心形结炸开 ----
		"ht31_z": {"name": "同心结", "seq": "ht31_push", "hit": 0.18, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 鹊桥：顺着红线冲过去（位移由 kit 每帧给 drive_vel），落地一脚 ----
		"ht31_q": {"name": "鹊桥", "seq": "ht31_dash", "hit": 0.06, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		# ---- R 红线劫：收线 0.3 秒（线绷直发亮）→ 拽过来 → 抡 → 甩出去 ----
		"ht31_r": {"name": "红线劫", "seq": "ht31_reel", "hit": 0.1, "chain": 99.0, "cancel": 99.0, "end": 1.05, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 千里姻缘：一扇三根红线，最多连 3 个人 ----
		"ht31_ae": {"aw": true, "name": "千里姻缘", "seq": "ht31_flick", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 心心相印：心结在我身上和每个连着的人身上同时炸开 ----
		"ht31_az": {"aw": true, "name": "心心相印", "seq": "ht31_push", "hit": 0.18, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 鹊桥仙：冲过去一脚 → 再冲回起点，把他一起拖回来 ----
		"ht31_aq": {"aw": true, "name": "鹊桥仙", "seq": "ht31_dash2", "hit": 0.06, "chain": 99.0, "cancel": 0.85, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "aq"},
		# ---- 觉醒 R 生死同心（终结）：结生死契（之后 2.5 秒是 kit 的状态，人能动），到时线一紧一断 ----
		"ht31_ar": {"aw": true, "name": "生死同心", "seq": "ht31_pact", "hit": 0.2, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "牵丝红线", "desc": "射一根红线（55 米/秒、22 米、自动瞄）：0.3 + 连上 6 秒。已经连着 = 拽线：把他往我这边拽 6 米 + 0.3、硬直 0.3（冷却 5 秒）。线是飞行物：护体挡住 = 没连上；远处（15 米外）侧闪躲得开，近了躲不开；连上后 1.5 秒内连闪两次扯断", "cd": 6.0, "mp": 0.0,
			"awake_name": "千里姻缘", "awake": "千里姻缘：一扇三根红线（±20°），最多同时连 3 个人（同伤 / 回响按人平分）", "awake_cd": 6.0},
		{"key": "Z", "name": "同心结", "desc": "身前一个心形结炸开（3.5 米，0.55）。连着人时：打中别人，他也挨 30%（回响）；他就在圈里 = 多 +0.15。近身招：拉开 3.5 米就躲开了", "cd": 8.0, "mp": 0.0,
			"awake_name": "心心相印", "awake": "心心相印：心结同时在我身上和每个连着的人身上炸开（各 4 米，0.5）", "awake_cd": 8.0},
		{"key": "Q", "name": "鹊桥", "desc": "顺着红线冲到他身上（≤ 14 米、0.3 秒、霸体），落地一脚 0.55、硬直 0.4。没连着 = 往前冲 9 米。冲的路线就是红线：站在线外侧、他落地那一下护体", "cd": 10.0, "mp": 0.0,
			"awake_name": "鹊桥仙", "awake": "鹊桥仙：冲到他身上一脚（0.5）→ 再冲回起点、把他一起拖回来（0.3）", "awake_cd": 9.0},
		{"key": "R", "name": "红线劫", "desc": "收线（线绷直发亮 0.45 秒）→ 把他一把拽到身边（0.35）→ 抡一圈甩出去（0.55，击飞）；线断。没连着 = 先射一根线，连上就接着收。收线那 0.45 秒里他闪现一下线就绷断", "cd": 15.0, "mp": 0.0,
			"awake_name": "生死同心", "awake": "终结「生死同心」：结生死契 2.5 秒 —— 我受到的伤害 100%（真人 50%）同步给所有连着的人、我减伤 30%；到时线一紧一断，每个连着的人 1.8（心结在他身上碎开）。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
