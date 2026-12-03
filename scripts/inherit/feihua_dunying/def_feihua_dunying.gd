extends RefCounted
## 上古传承「飞花遁影」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/feihua_dunying/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/feihua_dunying/：inherit_registry.gd 自动登记（名录 def 留空），号段 2110~2139，招式 / 姿势前缀 fd37_。
## 对标 Blox Fruits 的 Dark（觉醒 Ghastly Step：瞬移并留下替身）+ Ghost（Ghost Busters：分身照着出招）。核心「花影」：
##   身边一个梨花瓣聚成的你（一碰就散），你放 E / R 它也在它那儿照放一遍（×0.6）；Z 和它换位；Q 出窍：身子结花茧，你操控花影跑出去打。
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const YANZHI := Color(0.95, 0.35, 0.5)       # 平时：胭脂（技能框 / 触屏键）；身上是墨影 + 梨白花（fd_fx.PAL）
const XUEYING := Color(0.9, 0.12, 0.25)      # 觉醒：血樱

const DEF := {
	"name": "飞花遁影", "title": "上古传承",
	"glyph": "花",
	"kit": "res://scripts/inherit/feihua_dunying/kit_feihua_dunying.gd", "node": "FeihuaDunyingKit", "look": "res://scripts/inherit/feihua_dunying/look_feihua_dunying.gd",
	"palette": {"base": YANZHI, "aw": XUEYING, "ui": Color(0.6, 0.18, 0.3), "ui_aw": Color(0.55, 0.06, 0.15), "btn": YANZHI, "btn_aw": XUEYING},
	"desc": "飞花遁影：15 秒里身边多一个梨花聚成的「花影」—— 你放飞花刃、落花如雨，它也在它那儿照放一遍；遁影和它瞬间换位；花影出窍：身子原地结花茧，你直接操控花影跑出去打（镜头跟过去），再按一下遁到它那里，按闪回神。花影一碰就散；出窍时打花茧伤害 ×1.5 并打断出窍。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "fd37_awk",
	# 传承登场演出（inherit_cine.gd）：袖口一甩、身后的墨影一下子站成一排再收回（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["刃", "遁", "窍", "雨"], "touch_awake": ["花", "幻", "双", "葬"],
	"moves": {
		# ---- 吃下去：合手 → 袖口一甩，一团梨花炸开、花影第一次走出来（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"fd37_eat": {"name": "飞花遁影", "seq": "fd37_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：身后的残影一下子站成四个、再收回来，花瓣转血红 ----
		"fd37_awk": {"aw": true, "name": "血樱", "seq": "fd37_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 飞花刃：袖子往前一挥，身前 9 米 60° 一扇花瓣刃（花影照放）----
		"fd37_e": {"name": "飞花刃", "seq": "fd37_fan", "hit": 0.16, "chain": 99.0, "cancel": 0.38, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 遁影：有花影 = 和它换位；没有 = 原地留一个花影、往前冲 10 米（冲刺由 kit 每帧给 drive_vel）----
		"fd37_z": {"name": "遁影", "seq": "fd37_dash", "hit": 0.08, "chain": 99.0, "cancel": 0.3, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 花影出窍：合掌一坐，身子结花茧、花影走出来（之后操控在 kit：drive_move 钉住身子、cam_req 跟花影）----
		"fd37_q": {"name": "花影出窍", "seq": "fd37_seal", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 落花如雨：双手上举，你和花影两处各起一圈预警（0.6 秒后落）----
		"fd37_r": {"name": "落花如雨", "seq": "fd37_rain", "hit": 0.12, "chain": 99.0, "cancel": 0.6, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "r"},
		# ---- 觉醒 E 漫天飞花：左右袖连挥三阵（0.2 秒一阵，后两阵 kit 排）----
		"fd37_ae": {"aw": true, "name": "漫天飞花", "seq": "fd37_fan3", "hit": 0.12, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 花影千幻：目标身边一圈三个花影，你换到他背后那个，另外两个炸开 ----
		"fd37_az": {"aw": true, "name": "花影千幻", "seq": "fd37_dash", "hit": 0.08, "chain": 99.0, "cancel": 0.3, "end": 0.35, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 双生花：出窍 5 秒，身子不结茧、跟着照放 ----
		"fd37_aq": {"aw": true, "name": "双生花", "seq": "fd37_seal", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 花葬（终结）：你和三个花影四面围住（0.6 秒就位）→ 四面斩进去 → 花冢合拢炸开（位移 / 判定在 kit 的 _tick 排）----
		"fd37_ar": {"aw": true, "name": "花葬", "seq": "fd37_tomb", "hit": 0.05, "chain": 99.0, "cancel": 99.0, "end": 1.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "飞花刃", "desc": "身前 9 米、60° 扇面一阵花瓣刃（0.5，推开）。花影在场时它也朝它最近的敌人照放一遍（0.3）。扇面：侧后方躲得开；花影一碰就散，先打掉它", "cd": 6.0, "mp": 0.0,
			"awake_name": "漫天飞花", "awake": "漫天飞花：你和花影各连放三阵（每阵 0.3，同一人一次最多 0.9）", "awake_cd": 6.0},
		{"key": "Z", "name": "遁影", "desc": "有花影 = 和它瞬间换位（两处各炸一团花 2.5 米 0.2）；没有 = 原地留一个花影（站 6 秒），你往前冲 10 米。换位那一下两处都冒花：看清他从哪出来", "cd": 7.0, "mp": 0.0,
			"awake_name": "花影千幻", "awake": "花影千幻：在目标身边一圈放三个花影，你换到他背后那个；另外两个各炸一团花（0.35）", "awake_cd": 7.0},
		{"key": "Q", "name": "花影出窍", "desc": "身子原地结花茧（不能动，受到的伤害 ×1.5），你操控花影跑 4 秒（15 米/秒、镜头跟过去），E / R 从花影放（全额）。再按 Q = 遁到花影那里；按闪 = 回神（花影留下当诱饵 4 秒）；身子挨打 = 强制回神。冷却 12 秒（出窍结束时起算）", "cd": 12.0, "mp": 0.0,
			"awake_name": "双生花", "awake": "双生花：出窍 5 秒，身子不结茧、跟着照放花影的招（两个身子都打）", "awake_cd": 11.0},
		{"key": "R", "name": "落花如雨", "desc": "你和花影两处同时落一阵花雨（各 4.5 米，0.6 秒预警，0.65）；两处之间的连线上一道花瀑（宽 1.5，0.25）；同一人一次最多 0.9。没有花影 = 只落在你这儿，顺手留一个花影", "cd": 15.0, "mp": 0.0,
			"awake_name": "花葬", "awake": "终结「花葬」：你和三个花影把目标四面围住（0.6 秒就位）→ 四个方向依次斩进去（0.3 × 4）→ 花瓣合拢成花冢炸开（0.6）。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
