extends RefCounted
## 上古传承「旋风破罡」（2026-12-02，凡阶 · 元素；设计 _tasks/inherit/xuanfeng_pogang/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/xuanfeng_pogang/：inherit_registry.gd 自动登记（名录 def 留空），号段 2260~2289，招式 / 姿势前缀 xp42_。
## 对标 Blox Fruits 的 Spin（Razor Wind / Tornado Assault / Helicopter）+ Sand（Sand Tornado / Tornado Flight）+ Smoke（Smoke Liberation）。核心规则「破罡」：
##   每一道风打中人叠一层破罡（护体挡住也叠，5 秒没新层就散），三层后下一道风「罡碎」：破防 + 0.2，层数清零；R 龙卷枪必定破防、按层数加伤并吃掉层数。
##   E 风刃 → 千风刃   Z 卷风柱 → 龙卷柱（会追人）   Q 旋风身（独有 3C：骑着旋风贴地漂移）→ 风暴眼（能升空）   R 破罡龙卷枪 → 九霄破罡（终结）
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）和 _tick 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const FENG := Color(0.55, 0.95, 0.85)       # 平时：薄荷青风
const BAOLAN := Color(0.55, 0.60, 0.85)     # 觉醒：暴岚青灰蓝

const DEF := {
	"name": "旋风破罡", "title": "上古传承",
	"glyph": "旋",
	"kit": "res://scripts/inherit/xuanfeng_pogang/kit_xuanfeng_pogang.gd", "node": "XuanfengPogangKit", "look": "res://scripts/inherit/xuanfeng_pogang/look_xuanfeng_pogang.gd",
	"palette": {"base": FENG, "aw": BAOLAN, "ui": Color(0.16, 0.56, 0.5), "ui_aw": Color(0.3, 0.34, 0.68), "btn": FENG, "btn_aw": BAOLAN},
	"desc": "旋风破罡：15 秒里四招换成风 —— 每一道风打中人叠一层「破罡」（头顶三个小风环），三层之后下一道风罡碎、破防。Q 化身一团旋风，贴着地面漂移、把身边的人往里卷。身边绕着三股小旋风、两臂缠着风带。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "xp42_awk",
	# 传承登场演出（inherit_cine.gd）：脚下一圈风炸开、卷成细龙卷收进身上（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["刃", "柱", "旋", "枪"], "touch_awake": ["千", "卷", "暴", "霄"],
	"moves": {
		# ---- 吃下去：合手 → 原地一旋、双臂一展（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"xp42_eat": {"name": "旋风破罡", "seq": "xp42_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：脚下一圈风炸开、卷成细龙卷收进身上，转暴岚色 ----
		"xp42_awk": {"aw": true, "name": "暴岚", "seq": "xp42_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 风刃：右臂从左往右平着一扫，一扇三道月牙风刃飞出去 ----
		"xp42_e": {"name": "风刃", "seq": "xp42_sweep", "hit": 0.14, "chain": 99.0, "cancel": 0.32, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.06, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 卷风柱：右掌往上一托（风柱在目标脚下 0.4 秒后拔起）----
		"xp42_z": {"name": "卷风柱", "seq": "xp42_lift", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 旋风身：原地一旋，人化进旋风里（之后的移动由 kit 的 drive_move 接管）----
		"xp42_q": {"name": "旋风身", "seq": "xp42_spin", "hit": 0.12, "chain": 99.0, "cancel": 0.2, "end": 0.24, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 破罡龙卷枪：双掌往前一收（0.3 秒蓄势），整个人化成横着的龙卷往前钻 14 米（0.4 秒，位移由 kit 每帧给）----
		"xp42_r": {"name": "破罡龙卷枪", "seq": "xp42_drill", "hit": 0.3, "chain": 99.0, "cancel": 0.86, "end": 0.86, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 千风刃：双臂一圈，八道风刃绕身转 ----
		"xp42_ae": {"aw": true, "name": "千风刃", "seq": "xp42_sweep2", "hit": 0.12, "chain": 99.0, "cancel": 0.4, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 龙卷柱：往前一推，风柱从身前拔起去追人 ----
		"xp42_az": {"aw": true, "name": "龙卷柱", "seq": "xp42_lift", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 风暴眼：旋风身 5 秒，能升空 ----
		"xp42_aq": {"aw": true, "name": "风暴眼", "seq": "xp42_spin", "hit": 0.12, "chain": 99.0, "cancel": 0.2, "end": 0.24, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 九霄破罡（终结）：双臂上举拔起巨龙卷、升到顶（1.2 秒）→ 顺着中轴俯冲砸下；放完觉醒和传承一起结束 ----
		"xp42_ar": {"aw": true, "name": "九霄破罡", "seq": "xp42_storm", "hit": 0.1, "chain": 99.0, "cancel": 99.0, "end": 2.05, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "风刃", "desc": "一扇三道月牙风刃（±12°，20 米，40 米/秒）：每道 0.3（同一人最多吃两道 0.6），每中一道 +1 破罡（护体挡住也 +1）。破罡三层后，下一道风罡碎：破防 +0.2", "cd": 6.0, "mp": 0.0,
			"awake_name": "千风刃", "awake": "千风刃：八道风刃先绕身转 0.6 秒（碰到的人 0.1），再各自飞向最近的敌人，每道 0.25（同一人最多三道）", "awake_cd": 6.0},
		{"key": "Z", "name": "卷风柱", "desc": "16 米内的目标脚下（没有目标 = 前方 10 米）0.4 秒预警圈（半径 3）后拔起一根风柱：0.6、卷上 5 米托住 0.8 秒（真人 0.5）、+1 破罡。被托着时能闪现脱出", "cd": 10.0, "mp": 0.0,
			"awake_name": "龙卷柱", "awake": "龙卷柱：风柱从身前拔起，2.5 秒里以 7 米/秒追最近的敌人，托住每 0.5 秒 0.2（最多五下），最后往上一甩", "awake_cd": 9.0},
		{"key": "Q", "name": "旋风身", "desc": "化身一团旋风 3.5 秒：贴地漂移（最快 15 米/秒、转向慢），4.5 米内的人往里卷，2.5 米内每 0.5 秒 0.1（同一人最多 0.5）、每两下 +1 破罡；不吃击退、不免伤。再按 Q 提前散开：3 米一炸 0.2、推开", "cd": 12.0, "mp": 0.0,
			"awake_name": "风暴眼", "awake": "风暴眼：旋风身 5 秒、卷人 6.5 米，能按镜头俯仰升空（最高离地 12 米），卷住的人一起被带上去；每 0.5 秒 0.12（同一人最多 0.72）", "awake_cd": 11.0},
		{"key": "R", "name": "破罡龙卷枪", "desc": "前摇 0.3 秒，整个人化成一根横着的龙卷往前钻 14 米：路线 1.6 米内 0.66、必定破防，目标身上每层破罡 +0.1（最多 0.96），层数用掉。旋风身中按 R = 收身直接出枪", "cd": 15.0, "mp": 0.0,
			"awake_name": "九霄破罡", "awake": "终结「九霄破罡」：身周拔起一根 14 米的巨龙卷（1.2 秒，12 米内全往里卷、你升到龙卷顶），顺着中轴俯冲砸下：7.5 米 1.8、破防、全部掀飞。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
