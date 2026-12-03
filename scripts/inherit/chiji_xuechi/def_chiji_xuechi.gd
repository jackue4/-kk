extends RefCounted
## 上古传承「赤棘血池」（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/chiji_xuechi/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/chiji_xuechi/：inherit_registry.gd 自动登记（名录 def 留空），号段 2290~2319，招式 / 姿势前缀 cx43_。
## 定位：狂战、以血换力。技能花自己的气血（4~8%）；站在自己的血池里打中人吸血；血越少越狂（移速 / 冷却 / 吸血往上走）；被近身打会反刺。
##   E 棘刺突（地上一线红裂缝 → 一排荆棘刺从近到远冒出来）→ 万棘林   Z 血鞭（荆棘鞭拽人）→ 双血鞭   Q 血池（脚下洒一片血池）→ 血海
##   R 血祭（目标四周六面荆棘墙合拢一夹，回血）→ 血月荆冠（终结）
## 对标 Blox：Pain（以血换力 / Last Stand）、Spike（刺 / 刺阵）、Dark（拉人）、Ghost（濒死翻盘的心气）。
## 招式都是 "show"：判定在 kit 自己算。R / 终结 / 开场带霸体。常量表达式里不能调方法，颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BLOOD := Color(0.86, 0.08, 0.16)       # 平时：血红
const MOON := Color(1.0, 0.16, 0.2)          # 觉醒：血月

const DEF := {
	"name": "赤棘血池", "title": "上古传承",
	"glyph": "棘",
	"kit": "res://scripts/inherit/chiji_xuechi/kit_chiji_xuechi.gd", "node": "ChijiXuechiKit", "look": "res://scripts/inherit/chiji_xuechi/look_chiji_xuechi.gd",
	"palette": {"base": BLOOD, "aw": MOON, "ui": Color(0.6, 0.06, 0.1), "ui_aw": Color(0.7, 0.04, 0.08),
		"btn": Color(0.85, 0.14, 0.2), "btn_aw": Color(1.0, 0.22, 0.26)},
	"desc": "赤棘血池：15 秒里四招换成以血换力 —— 每招都花自己一点气血（4~8%），血越少越狂：跑得更快、冷却走得更快、吸血更多；站在自己的血池里打中人吸回血；被近身打会反刺回去。棘刺突一排荆棘从地里冒出来，血鞭把人拽进血池，血祭用六面荆棘墙夹人回一大口血。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "cx43_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.7, "fov": 55.0},
	"touch": ["棘", "鞭", "池", "祭"], "touch_awake": ["林", "双", "海", "月"],
	"moves": {
		# ---- 吃下去：双手往下一甩（荆棘从地里钻出来缠上手臂、冠从头顶长出来）----
		"cx43_eat": {"name": "赤棘血池", "seq": "cx43_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：荆冠一亮，身周 8 米冒一圈刺 ----
		"cx43_awk": {"aw": true, "name": "血月", "seq": "cx43_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 棘刺突：右手往后一引（地上一线红裂缝往前走 0.25 秒）→ 往前下方一挥，一排刺从近到远冒出来 ----
		"cx43_e": {"name": "棘刺突", "seq": "cx43_sweep", "hit": 0.25, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"cx43_ae": {"aw": true, "name": "万棘林", "seq": "cx43_sweep", "hit": 0.25, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 血鞭：右手往后一抡（0.2）→ 往前甩出 → 往回一拽 ----
		"cx43_z": {"name": "血鞭", "seq": "cx43_whip", "hit": 0.2, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"cx43_az": {"aw": true, "name": "双血鞭", "seq": "cx43_whip2", "hit": 0.2, "chain": 99.0, "cancel": 0.65, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 血池：左手掌往右手腕一割（0.3）→ 往下一洒 ----
		"cx43_q": {"name": "血池", "seq": "cx43_cut", "hit": 0.3, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"cx43_aq": {"aw": true, "name": "血海", "seq": "cx43_cut", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 血祭：割血举手（地上一圈红纹）→ 双手一合（六面荆棘墙合拢）----
		"cx43_r": {"name": "血祭", "seq": "cx43_rite", "hit": 0.15, "chain": 99.0, "cancel": 0.75, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 血月荆冠（终结）：双手举天（血月升起、荆冠飞上去长大）→ 往下一按（荆冠罩下夹碎）----
		"cx43_ar": {"aw": true, "name": "血月荆冠", "seq": "cx43_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.45, "end": 1.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "棘刺突", "desc": "花 4% 气血：往前一挥，地上一线红裂缝先走 0.25 秒，随后 12 米直线的地面从近到远冒出一排荆棘刺（刺高约 4.5 米）：0.85、硬直 0.4。看见红裂缝就横移；飞高过 5 米刺够不着；护体挡得住",
			"cd": 4.0, "mp": 0.0,
			"awake_name": "万棘林", "awake": "扇形三排刺（左右各偏 20°），每排 0.5，一个人最多吃两排", "awake_cd": 4.0},
		{"key": "Z", "name": "血鞭", "desc": "花 5% 气血：前摇 0.2 秒甩出 10 米荆棘鞭（方向出手就定死）：0.7、把人往你这边拽 4 米（拽进血池）。侧移 / 闪现躲开；护体挡下 = 不被拽；打空收鞭 0.4 秒（不能出招、走得慢）",
			"cd": 6.0, "mp": 0.0,
			"awake_name": "双血鞭", "awake": "左右各甩一鞭（各 0.7，同一个人能吃两下）", "awake_cd": 6.0},
		{"key": "Q", "name": "血池", "desc": "花 6% 气血：往脚下一割手，洒出一片 5 米血池（5 秒）。你站在池里打中人吸回伤害的 30%（真人对打 15%）；敌人在池里每秒被池里扎出的刺扎一下（0.12、硬直 0.15，最多 5 下）。地上一大片红、边界清楚：别在池里和它打",
			"cd": 11.0, "mp": 0.0,
			"awake_name": "血海", "awake": "8 米、7 秒的血海：吸血 50%（真人 25%），池刺 0.2、最多 6 下", "awake_cd": 10.0},
		{"key": "R", "name": "血祭", "desc": "花 8% 气血：12 米内的目标四周冒出六面荆棘墙（墙间留 2 米缝，地上先一圈红纹），0.6 秒合拢一夹：1.1，你回伤害的 50%（真人 20%）。合拢前从缝里走 / 闪现出去就落空 —— 它白花了 8% 的血",
			"cd": 14.0, "mp": 0.0,
			"awake_name": "血月荆冠", "awake": "终结（花 8% 气血）：天上升起一轮血月，荆冠从头上飞起长到 8 米罩下去（1 秒，地上 8 米红圈）→ 夹碎 2.1、打飞，回这一下的 30%（真人 15%），原地留一片血海 4 秒。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
