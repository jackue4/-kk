extends RefCounted
## 上古传承「踏云步」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/tayun_bu/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/tayun_bu/：inherit_registry.gd 自动登记（名录 def 留空），号段 2320~2349，招式 / 姿势前缀 tb44_。
## 对标 Blox Fruits 的 Spring（Spring Leap / Knock）+ Rocket（Blast Off）+ 空中连跳（月步）。核心「踏 / 云势」：
##   传承中空战有重力，按跳 = 踏云（三踏，脚下留一朵能站的云），每踏 +1 云势（最多 3、4 秒不踏就散）；落云踏 / 九天踏把云势一口吃掉（每层 +0.1）。
##   E 踏云腿（飞踢，踢中踩头弹起：白送一踏）→ 流云千踏   Z 落云踏（往下猛踩、弹高）→ 天柱踏   Q 云梯（四朵能站的云、踏数回满）→ 云海   R 九天踏（跃高砸下）→ 九霄踏月（终结）
## 招式都是 "show"：判定 / 位移在 kit 里自己算（E 用框架的吸附冲刺）。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const DAWN := Color(1.0, 0.78, 0.56)       # 平时：云白镶杏色晨光（招式 / 键字的主色取杏色那一道）
const ZIXIA := Color(0.78, 0.52, 0.98)     # 觉醒：紫霞

const DEF := {
	"name": "踏云步", "title": "上古传承",
	"glyph": "踏",
	"kit": "res://scripts/inherit/tayun_bu/kit_tayun_bu.gd", "node": "TayunBuKit", "look": "res://scripts/inherit/tayun_bu/look_tayun_bu.gd",
	"palette": {"base": DAWN, "aw": ZIXIA, "ui": Color(0.78, 0.5, 0.28), "ui_aw": Color(0.55, 0.3, 0.82), "btn": DAWN, "btn_aw": ZIXIA},
	"desc": "踏云步：15 秒里空战有了重力 —— 按跳在脚下踩出一朵云、借力一蹬（三踏，落地 / 站在云上回满），每踏一下攒一层云势；四招都是腿法，踩人头还能再弹起来。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "tb44_awk",
	# 传承登场演出（inherit_cine.gd）：脚下炸开一圈云（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["腿", "落", "梯", "天"], "touch_awake": ["流", "柱", "海", "月"],
	"moves": {
		# ---- 吃下去：一脚踩出一圈云，祥云纹转起来（只摆姿势；画面在 kit 的 "eat"）----
		"tb44_eat": {"name": "踏云步", "seq": "tb44_eat", "hit": 0.25, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：原地一踏，身下炸开 4 米大云把人托起来，转紫霞 ----
		"tb44_awk": {"aw": true, "name": "紫霞", "seq": "tb44_awk", "hit": 0.2, "chain": 99.0, "cancel": 99.0, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 踏云腿：提膝 0.15 秒 → 飞踢冲 10 米（框架吸附冲刺到目标身前），0.4 秒踢中 = 踩头弹起（PvP 实测：0.2 秒就到的追人踢护体 / 闪现都来不及）----
		"tb44_e": {"name": "踏云腿", "seq": "tb44_kick", "hit": 0.4, "chain": 99.0, "cancel": 0.52, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.18, "push": 0.05, "swords": 0,
			"show": true, "lunge": true, "lunge_v": 46.0, "reach": 1.0, "dash_at": 0.15, "fx": "e"},
		# ---- Z 落云踏：身子缩一下（0.3 秒，落点影子；PvP 实测：出手到踩中要 ≥ 0.4 秒闪现才躲得开）→ 往下猛踩（kit 驱动，40 米/秒）→ 落地震波、弹高。收招由 kit 结束 ----
		"tb44_z": {"name": "落云踏", "seq": "tb44_stomp", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 1.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 云梯：往前上方一挥，身前斜上一串四朵能站的云；原地一团云炸开推人 ----
		"tb44_q": {"name": "云梯", "seq": "tb44_stair", "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 九天踏：蹲（0.2 秒蓄势，脚下大云压扁）→ 往上一跃 12 米 → 空中定 0.15 秒 → 朝起跳时定好的落点斜着砸下。整段霸体、位移由 kit 每帧给，落地后收招 ----
		"tb44_r": {"name": "九天踏", "seq": "tb44_leap", "hit": 0.2, "chain": 99.0, "cancel": 99.0, "end": 2.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 流云千踏：连环踢，踢中一个弹向下一个（kit 一脚一脚驱动；每一脚 kit 重播 tb44_kick）----
		"tb44_ae": {"aw": true, "name": "流云千踏", "seq": "tb44_kick", "hit": 0.2, "chain": 99.0, "cancel": 99.0, "end": 2.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 天柱踏：同落云踏，落地那一下目标脚下冲起一根云柱把他顶上天 ----
		"tb44_az": {"aw": true, "name": "天柱踏", "seq": "tb44_stomp", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 1.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 云海：双手往下一按，脚下铺开一片云海（上方无限踏、里面的人黏住）----
		"tb44_aq": {"aw": true, "name": "云海", "seq": "tb44_sea", "hit": 0.16, "chain": 99.0, "cancel": 0.35, "end": 0.48, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 九霄踏月（终结）：连踏三下升到 25 米、身后升起新月 → 一脚流星砸下（kit 驱动）。放完觉醒和传承一起结束 ----
		"tb44_ar": {"aw": true, "name": "九霄踏月", "seq": "tb44_moon", "hit": 0.18, "chain": 99.0, "cancel": 99.0, "end": 3.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "踏云腿", "desc": "提膝一顿，飞踢冲向 10 米内的目标（0.5，击退）。踢中 = 踩着他的头弹起来：白送一踏（+1 云势、回 1 踏数）。0.4 秒才踢到：看到提膝就护体（挡住弹不起来）或闪开", "cd": 5.0, "mp": 0.0,
			"awake_name": "流云千踏", "awake": "流云千踏：连环踢，踢中一个弹向下一个（每脚 0.4，最多三个人，同一人最多两脚），每一脚都弹起来", "awake_cd": 5.0},
		{"key": "Z", "name": "落云踏", "desc": "身子一缩（0.3 秒，落点先冒影子），猛踩到 14 米内的目标（他在空中就踩他头顶那个高度）/ 地面：3 米震波 0.6、轻挑，吃掉全部云势（每层 +0.1）；踩完弹到 8 米高（回 1 踏数）", "cd": 8.0, "mp": 0.0,
			"awake_name": "天柱踏", "awake": "天柱踏：踩下去（0.5）的同时，目标脚下冲起一根云柱把他顶上天（0.6）", "awake_cd": 8.0},
		{"key": "Q", "name": "云梯", "desc": "身前斜上一串四朵能站的云（每隔 3 米高 2 米，存在 5 秒）：踏数回满 + 2 层云势；原地一团云炸开，推开 2.5 米内的人（0.2）。云被打一下就散", "cd": 12.0, "mp": 0.0,
			"awake_name": "云海", "awake": "云海：脚下铺开 10 米宽的云海（6 秒）—— 你在云海上方无限踏；里面的人被云黏住，每 0.6 秒一顿", "awake_cd": 11.0},
		{"key": "R", "name": "九天踏", "desc": "往上一跃 12 米，在空中一顿，朝 20 米内起跳时定好的落点斜着砸下：3.5 米圈 0.7 + 0.1 × 云势（最多 0.96），上挑、砸坑。落点地上一直有预警圈；落地收招 0.4 秒", "cd": 15.0, "mp": 0.0,
			"awake_name": "九霄踏月", "awake": "终结「九霄踏月」：连踏三下升到 25 米、身后升起一轮新月，一脚流星砸下 —— 6 米圈 1.8、破防、砸坑、一圈云浪。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
