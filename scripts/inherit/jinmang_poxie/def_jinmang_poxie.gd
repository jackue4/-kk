extends RefCounted
## 上古传承「金芒破邪」（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/jinmang_poxie/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/jinmang_poxie/：inherit_registry.gd 自动登记（名录 def 留空），号段 1780~1809，招式 / 姿势前缀 jp26_。
## 定位：反制专家、多目标。星芒一律带「破邪」（破防：护体挡不住、各传承的壳一下敲开，能扫中隐身的人）；按住 E 扫视画面给敌人「点星」，
## 松手一齐追踪射出；打空的星芒钉在地上，钉子之间连成星链（贴地的绊线）。伤害不高，专门克靠架势 / 壳 / 隐身活着的人。M1 不换。
##   E 星芒锁 → 天罡星锁   Z 破邪钉 → 镇邪七星   Q 星链 → 星河链   R 天罡破邪 → 金芒破邪·诛邪万芒（终结）
## 对标 Blox：Light（Divine Arrow 多发、追踪）、Diamond（Shimmering Disruption 干扰）、Spike / Spider（刺阵 / 丝阵）+ Ace Combat 式多目标锁定。
## 招式都是 "show"：判定在 kit 里自己算。E 是按住类：按下开始点星（不出招）、松手 kit_move 出手 + 进冷却。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const TALISMAN := Color(0.98, 0.86, 0.45)    # 平时：符纸黄
const SUN := Color(0.72, 0.96, 1.0)          # 觉醒：日曜（白炽 + 青边）

const DEF := {
	"name": "金芒破邪", "title": "上古传承",
	"glyph": "芒",
	"kit": "res://scripts/inherit/jinmang_poxie/kit_jinmang_poxie.gd", "node": "JinmangPoxieKit", "look": "res://scripts/inherit/jinmang_poxie/look_jinmang_poxie.gd",
	"palette": {"base": TALISMAN, "aw": SUN, "ui": Color(0.74, 0.56, 0.12), "ui_aw": Color(0.3, 0.66, 0.82),
		"btn": Color(1.0, 0.86, 0.45), "btn_aw": Color(0.75, 0.96, 1.0)},
	"desc": "金芒破邪：15 秒里背后展开一面七芒星盘。所有星芒都带「破邪」：护体挡不住、各家的壳一下敲开，连隐身的人也扫得到。按住星芒锁扫视画面给敌人点星（被点的人头上亮一颗星），松手一齐追踪射出；打空的星芒钉在地上，钉子连成星链绊人。伤害不高，专克架势、壳和隐身。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "jp26_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 56.0},
	"touch": ["锁", "钉", "链", "罡"], "touch_awake": ["天", "七", "河", "诛"],
	"moves": {
		"jp26_eat": {"name": "金芒破邪", "seq": "jp26_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"jp26_awk": {"aw": true, "name": "日曜", "seq": "jp26_awk", "hit": 0.32, "chain": 99.0, "cancel": 99.0, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 星芒锁：松手那一下（剑指一挥，星盘上的星芒一齐射出）----
		"jp26_e": {"name": "星芒锁", "seq": "jp26_shot", "hit": 0.06, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"jp26_ae": {"aw": true, "name": "天罡星锁", "seq": "jp26_shot", "hit": 0.06, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 破邪钉：大星芒往前上方一抛（0.3）→ 弧线 0.5 秒落下 ----
		"jp26_z": {"name": "破邪钉", "seq": "jp26_throw", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.58, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"jp26_az": {"aw": true, "name": "镇邪七星", "seq": "jp26_throw", "hit": 0.3, "chain": 99.0, "cancel": 0.55, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 星链：一拍手（0.25）----
		"jp26_q": {"name": "星链", "seq": "jp26_clap", "hit": 0.25, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"jp26_aq": {"aw": true, "name": "星河链", "seq": "jp26_clap", "hit": 0.25, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 天罡破邪：抬手一指（前摇 0.35；地上的星阵按键那一下就亮）----
		"jp26_r": {"name": "天罡破邪", "seq": "jp26_point", "hit": 0.35, "chain": 99.0, "cancel": 0.75, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 诛邪万芒（终结）：双手托天（日曜星成形 1.0 秒）→ 往下一按（万芒齐落、星印砸下）----
		"jp26_ar": {"aw": true, "name": "诛邪万芒", "seq": "jp26_fin", "hit": 0.3, "chain": 99.0, "cancel": 2.25, "end": 2.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "星芒锁", "desc": "按住：镜头收窄成望远镜，准星扫过的敌人头上点一颗星（最多 4 枚、一人最多 2 枚，隐身的也扫得到）；松手每颗星射出一道追踪星芒（32 米/秒）：每道 0.3、破防。没点星就点按 = 往前射 3 道。打空的钉在地上",
			"cd": 7.0, "mp": 0.0,
			"awake_name": "天罡星锁", "awake": "最多点 8 枚、一人 3 枚，每道 0.25、拐弯更快", "awake_cd": 7.0},
		{"key": "Z", "name": "破邪钉", "desc": "把一枚大星芒掷向 18 米内的敌人（弧线 0.5 秒、落点先亮一圈朱砂符阵）：落地钉住，3 米内 0.6、破防，敲碎壳、隐身的现形。钉子也算星芒钉",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "镇邪七星", "awake": "在目标周围 4 米一次钉 7 枚，立刻连成七芒星阵 3 秒：阵里每 0.5 秒 0.15、破防（最多 6 下）", "awake_cd": 9.0},
		{"key": "Q", "name": "星链", "desc": "一拍手：场上所有星芒钉两两连链（10 米内）、存在 3 秒；链边 1.5 米内的人往链上拽：0.25 + 拽 2 米、破防。链离地 1 米，人穿过就挨 0.15 —— 飞高 2 米以上不碰",
			"cd": 10.0, "mp": 0.0,
			"awake_name": "星河链", "awake": "链存在 5 秒、拽 3 米、穿链 0.2", "awake_cd": 10.0},
		{"key": "R", "name": "天罡破邪", "desc": "抬手一指（前摇 0.35 秒）：16 米内的敌人脚下亮起 6 米七芒星阵，0.5 秒后天上落下一枚星印：1.0、破防、打飞；15 米内的星芒钉各补射一道（0.03）。护体挡不住，只能走出阵",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "诛邪万芒", "awake": "终结：天上开一颗 12 米的日曜星（1 秒：14 米内所有敌人自动点星）→ 白芒齐落（每人最多 1.2）→ 最后一记星印 0.9、破防、打飞，钉子全炸开。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
