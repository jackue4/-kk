extends RefCounted
## 上古传承「镇岳山印」（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/zhenyue_shanyin/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/zhenyue_shanyin/：inherit_registry.gd 自动登记（名录 def 留空），号段 2230~2259，招式 / 姿势前缀 zs41_。
## 定位：阵地重炮。手里一方山印，变身后身子变重（不吃击退、慢起步、每步震地、山跃慢而高、落地一震）；M1 换成山印三盖（慢、重、范围，第三下霸体）；
##   E 立山（地上先裂一圈 0.5 秒 → 拱起山峰：实心地形，两边都撞得到）→ 群峰   Z 山崩（地裂沿地面跑，碰到自己的山 → 山往前倒砸人）→ 山河崩
##   Q 不动如山（站桩减伤、所有山峰震一下）→ 万仞   R 镇岳（山跃 → 8 米巨印砸下、四角各拱一座小山）→ 泰山压顶（终结）
## 全身不带一点金（和英雄镇岳的亮金拉开）：岩青灰 + 雪 + 松绿 + 朱印红。对标 Blox：Buddha（大而重）· Quake（Erupt）· Creation（Fortify）· Mammoth。
## 常量表达式里不能调方法，颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const ROCK := Color(0.5, 0.58, 0.68)        # 平时：岩青灰（界面 / 招式主色）
const INK := Color(0.92, 0.3, 0.22)         # 觉醒：墨岳的亮朱印

const DEF := {
	"name": "镇岳山印", "title": "上古传承",
	"glyph": "岳",
	"kit": "res://scripts/inherit/zhenyue_shanyin/kit_zhenyue_shanyin.gd", "node": "ZhenyueShanyinKit",
	"look": "res://scripts/inherit/zhenyue_shanyin/look_zhenyue_shanyin.gd",
	"palette": {"base": ROCK, "aw": INK, "ui": Color(0.32, 0.38, 0.46), "ui_aw": Color(0.6, 0.14, 0.1),
		"btn": Color(0.52, 0.6, 0.7), "btn_aw": Color(0.9, 0.3, 0.22)},
	"desc": "镇岳山印：15 秒里右手托一方山印，身子变重 —— 推不动、起步慢、每一步地都在震，跳得慢而高、落地砸一下。普攻换成山印三盖（慢、重、一片），技能能在地上拱起山峰：山是实心的，挡路、挡视线、把站在上面的人顶上天；地裂碰到自己的山，山会往前倒下砸人。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "zs41_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.5, "fov": 54.0},
	"touch": ["山", "崩", "定", "岳"], "touch_awake": ["峰", "河", "仞", "泰"],
	"moves": {
		# ---- 吃下去：山印往地上一按（地面一拱、石块飞上来拼成护肩和印）----
		"zs41_eat": {"name": "镇岳山印", "seq": "zs41_eat", "hit": 0.32, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：山印往地上一盖，身周 8 米一圈石笋冒出（0.3）----
		"zs41_awk": {"aw": true, "name": "墨岳", "seq": "zs41_m1c", "hit": 0.38, "chain": 99.0, "cancel": 99.0, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- M1 山印三盖：印压 0.8（身前一片）→ 横印 0.9（横扫一大片）→ 镇岳 1.4（脚下一圈、挑飞、霸体）= 3.1。慢、重、范围 ----
		"zs41_m1a": {"name": "印压", "seq": "zs41_m1a", "hit": 0.24, "chain": 0.4, "cancel": 0.34, "end": 0.66, "next": "zs41_m1b",
			"dmg": 0.8, "kb": 4.0, "stun": 0.6, "gd": 1.5, "stop": 0.08, "limb": "rh", "tier": 1, "trauma": 0.24, "push": 0.05, "swords": 0,
			"pstun": 0.55, "aoe": 2.4, "aoe_fwd": 1.6, "fx": "m1"},
		"zs41_m1b": {"name": "横印", "seq": "zs41_m1b", "hit": 0.28, "chain": 0.44, "cancel": 0.38, "end": 0.7, "next": "zs41_m1c",
			"dmg": 0.9, "kb": 6.0, "stun": 0.62, "gd": 1.5, "stop": 0.09, "limb": "rh", "tier": 1, "trauma": 0.26, "push": 0.05, "swords": 0,
			"pstun": 0.58, "aoe": 3.0, "aoe_fwd": 1.4, "fx": "m1"},
		"zs41_m1c": {"name": "镇岳", "seq": "zs41_m1c", "hit": 0.38, "chain": 99.0, "cancel": 0.55, "end": 0.86, "next": "",
			"dmg": 1.4, "kb": 20.0, "stun": 1.0, "gd": 2.5, "stop": 0.13, "limb": "rh", "tier": 1, "trauma": 0.45, "push": 0.1, "swords": 0,
			"pstun": 0.7, "aoe": 3.5, "aoe_fwd": 0.6, "launch": "up", "armor": true, "fx": "m1"},
		"zs41_am1a": {"aw": true, "name": "墨印压", "seq": "zs41_m1a", "hit": 0.24, "chain": 0.4, "cancel": 0.34, "end": 0.66, "next": "zs41_am1b",
			"dmg": 0.8, "kb": 4.0, "stun": 0.6, "gd": 1.5, "stop": 0.085, "limb": "rh", "tier": 1, "trauma": 0.26, "push": 0.05, "swords": 0,
			"pstun": 0.55, "aoe": 3.0, "aoe_fwd": 1.8, "fx": "m1"},
		"zs41_am1b": {"aw": true, "name": "墨横印", "seq": "zs41_m1b", "hit": 0.28, "chain": 0.44, "cancel": 0.38, "end": 0.7, "next": "zs41_am1c",
			"dmg": 0.9, "kb": 6.0, "stun": 0.62, "gd": 1.5, "stop": 0.095, "limb": "rh", "tier": 1, "trauma": 0.28, "push": 0.05, "swords": 0,
			"pstun": 0.58, "aoe": 3.6, "aoe_fwd": 1.6, "fx": "m1"},
		"zs41_am1c": {"aw": true, "name": "墨镇岳", "seq": "zs41_m1c", "hit": 0.38, "chain": 99.0, "cancel": 0.55, "end": 0.86, "next": "",
			"dmg": 1.4, "kb": 22.0, "stun": 1.0, "gd": 2.5, "stop": 0.14, "limb": "rh", "tier": 1, "trauma": 0.5, "push": 0.11, "swords": 0,
			"pstun": 0.7, "aoe": 4.1, "aoe_fwd": 0.6, "launch": "up", "armor": true, "fx": "m1"},
		# ---- E 立山：山印往前下方一按（0.3）→ 落点地上裂一圈 0.5 秒 → 山拱起 ----
		"zs41_e": {"name": "立山", "seq": "zs41_press", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"zs41_ae": {"aw": true, "name": "群峰", "seq": "zs41_press", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 山崩：山印往前一推（0.3）→ 一道地裂沿地面往前跑 ----
		"zs41_z": {"name": "山崩", "seq": "zs41_push", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"zs41_az": {"aw": true, "name": "山河崩", "seq": "zs41_push", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 不动如山：双脚一沉、山印按在身前（0.2）----
		"zs41_q": {"name": "不动如山", "seq": "zs41_root", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		"zs41_aq": {"aw": true, "name": "万仞", "seq": "zs41_root", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		# ---- R 镇岳：沉身（0.2）→ 山跃升 8 米、山印高举（巨印在目标头上落下，方形影子 0.6 秒）----
		"zs41_r": {"name": "镇岳", "seq": "zs41_leap", "hit": 0.2, "chain": 99.0, "cancel": 0.95, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 泰山压顶（终结）：山印举过头（目标头上 20 米凭空一座大山，1.2 秒）→ 双手往下一按，大山压下 ----
		"zs41_ar": {"aw": true, "name": "泰山压顶", "seq": "zs41_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.75, "end": 1.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "立山", "desc": "山印往地上一按：14 米内的落点地上先裂一圈（0.5 秒），然后拱起一座 5 米的山峰 —— 圈里的人 0.6、顶上天。山是实心的地形（6 秒、最多 3 座）：挡路、挡视线、站得上去。前摇加裂圈共 0.8 秒：走出圈 / 飞高就躲开",
			"cd": 7.0, "mp": 0.0,
			"awake_name": "群峰", "awake": "往前一排三座山（6 / 10 / 14 米），每座 0.5 + 顶飞；觉醒中山峰上限 6 座", "awake_cd": 7.0},
		{"key": "Z", "name": "山崩", "desc": "山印往前一推：一道地裂沿地面往前跑 16 米（30 米/秒）：线上（离地 2.5 米内）的人 0.6。地裂碰到自己的山 → 山往前倒（0.4 秒），倒下那片 4 米 +0.3。地裂只走地面：飞高就不中",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "山河崩", "awake": "地裂 24 米、宽 2 米；推倒线两边 6 米内所有自己的山（每座 +0.3）", "awake_cd": 9.0},
		{"key": "Q", "name": "不动如山", "desc": "站桩 2 秒：不吃击退、不被打飞、受到的伤害 −40%；所有自己的山峰同时震一下（山脚 4 米 0.3，一人最多 0.6）。破防一下打断站桩",
			"cd": 12.0, "mp": 0.0,
			"awake_name": "万仞", "awake": "站桩 3 秒、−50%；山峰长到 8 米，每座山震两下（各 0.25）", "awake_cd": 11.0},
		{"key": "R", "name": "镇岳", "desc": "往上一跃（升 8 米）→ 一方 8 米见方的巨大山印从天上砸向 16 米内的目标点（地上方形影子 0.6 秒）：1.0、打飞；印痕四角各拱一座小山（4 秒，山与山之间留 2.5 米缝）。看见影子走出 6 米就躲开",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "泰山压顶", "awake": "终结：目标头上 20 米凭空出现一座 16 米的大山（1.2 秒：地上方影越压越大），压下：2.1、打飞、砸出大坑和一圈小山，地上留一方朱红「镇」字。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
