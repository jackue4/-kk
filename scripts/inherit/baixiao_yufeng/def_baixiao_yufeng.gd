extends RefCounted
## 上古传承「白枭驭风」（2026-12-02，灵阶 · 兽；设计 _tasks/inherit/baixiao_yufeng/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/baixiao_yufeng/：inherit_registry.gd 自动登记（名录 def 留空），号段 1060~1089，招式 / 姿势前缀 by2_。
## 核心：势 = 你比目标高多少（高 3 米以内 0、高 15 米满）—— 扑击（Z / R / 觉醒 Z / 终结）按出手那一刻的势加伤害 / 控制；
##   风柱（Q）把自己托回高空（螺旋上升，3C）、碰到的敌人也被托上天。E 风翼一扇的同时自己往上蹿 5 米。
## 招式表里全是 "show"（root）：判定 / 位移都在 kit 里（俯冲、蹿高、升空走 air.drive_vel；锁猎 / 风柱螺旋走 drive_move）。
## 故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BASE := Color(0.88, 0.94, 1.0)      # 风的冷白（主色）
const AWC := Color(0.62, 0.74, 1.0)       # 夜枭月银风

const DEF := {
	"name": "白枭驭风", "title": "上古传承",
	"glyph": "枭",
	"kit": "res://scripts/inherit/baixiao_yufeng/kit_baixiao_yufeng.gd", "node": "BaixiaoYufengKit", "look": "res://scripts/inherit/baixiao_yufeng/look_baixiao_yufeng.gd",
	"palette": {"base": BASE, "aw": AWC, "ui": Color(0.62, 0.46, 0.3), "ui_aw": Color(0.3, 0.38, 0.66), "btn": Color(0.96, 0.82, 0.55), "btn_aw": AWC},
	"desc": "白枭驭风：高度就是势 —— 扑下去时比目标高多少，这一扑就多痛（高 15 米满势，满势的扑会把人砸进地里）。扑完人就低了，要靠风柱（上升气流）螺旋托回高空、或振翼借风往上蹿。高处按住「枭袭」镜头直往下看、锁住猎物，松手俯冲。15 秒，结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "by2_awk",
	"touch": ["翼", "袭", "风", "扑"], "touch_awake": ["暴", "群", "天", "落"],
	"cine_title": "白枭驭风", "cine_sub": "无声自高处 · 一扑定生死", "cine_col": Color(1.0, 0.72, 0.25),
	"moves": {
		"by2_eat": {"name": "白枭驭风", "seq": "by2_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"by2_awk": {"aw": true, "name": "觉醒", "seq": "by2_awk", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# E 风翼：双翼往前一扇（0.22 秒）→ 10 米锥形风刃 + 自己往上蹿 5 米
		"by2_e": {"name": "风翼", "seq": "by2_gust", "hit": 0.22, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# Z 枭袭：起扑 0.1 秒 → 0.35 秒一条弧线扑到落点（起扑时定死，只修正 2 米）
		"by2_z": {"name": "枭袭", "seq": "by2_dive", "hit": 0.45, "chain": 99.0, "cancel": 0.75, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# R 枭神扑：盯 0.45 秒（低势先蹿高 8 米、多 0.5 秒）→ 巨枭虚影一起扑下
		"by2_r": {"name": "枭神扑", "seq": "by2_rdive", "hit": 0.8, "chain": 99.0, "cancel": 1.2, "end": 1.25, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		"by2_r2": {"name": "枭神扑", "seq": "by2_rdive2", "hit": 1.3, "chain": 99.0, "cancel": 1.7, "end": 1.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# 觉醒 E 风暴翼：连扇三下（0.2 秒一下）
		"by2_ae": {"aw": true, "name": "风暴翼", "seq": "by2_gust3", "hit": 0.18, "chain": 99.0, "cancel": 0.82, "end": 0.86, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# 觉醒 Z 群枭：三只白枭虚影各扑一个目标
		"by2_az": {"aw": true, "name": "群枭", "seq": "by2_call", "hit": 0.2, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# 觉醒 R 九天枭落（终结）
		"by2_ar": {"aw": true, "name": "九天枭落", "seq": "by2_fin", "hit": 0.1, "chain": 99.0, "cancel": 3.4, "end": 3.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "风翼", "desc": "双翼往前一扇：10 米锥形风刃 0.55、往外推；同时自己往上蹿 5 米（借风升空、攒势）", "cd": 5.0, "mp": 0.0,
			"awake_name": "风暴翼", "awake": "连扇三下：三道风刃各 0.45，每下蹿高 4 米（一共 12 米）", "awake_cd": 6.0},
		{"key": "Z", "name": "枭袭", "desc": "对 22 米内的目标俯冲扑爪：0.5 + 0.35 × 势（比目标高 15 米 = 满势）；势 ≥ 0.6 砸地。比目标高 6 米以上时按住 = 锁猎（镜头往下看、盘旋），松手扑。目标脚下先出枭影（起扑时定死落点）", "cd": 7.0, "mp": 0.0,
			"awake_name": "群枭", "awake": "三只白枭虚影各扑一个目标（22 米内；只有一个目标时轮番扑它）：每只 0.5 + 0.35 × 势", "awake_cd": 7.0},
		{"key": "Q", "name": "升风柱", "desc": "立一根 8 米粗、16 米高的风柱（6 秒）：自己进柱螺旋上升（0.8 秒升 14 米）；敌人碰到 0.15、被托上天（一人一次）", "cd": 11.0, "mp": 0.0,
			"awake_name": "天风柱", "awake": "风柱 14 米粗、24 米高、8 秒；柱里的敌人每 0.5 秒挨一道风刃 0.15（最多 6 下）", "awake_cd": 10.0},
		{"key": "R", "name": "枭神扑", "desc": "盯住目标（头顶亮枭眼印 0.45 秒，他自己看得见），和身后的白枭虚影一起扑下：0.55 + 0.55 × 势、落点 4 米圈；势 ≥ 0.8 砸进地里。势不到 0.3 先自动蹿高 8 米", "cd": 15.0, "mp": 0.0,
			"awake_name": "九天枭落", "awake": "终结：风柱托上 30 米，白枭虚影长到翼展 12 米和人合成一体，锁定俯冲（6 米圈枭影 1 秒）：2.1、砸进地里、两圈石环、一圈风墙。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
