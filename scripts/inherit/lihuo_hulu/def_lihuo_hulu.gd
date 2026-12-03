extends RefCounted
## 上古传承「离火葫芦」（2026-12-02，灵阶 · 元素；设计 _tasks/inherit/lihuo_hulu/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/lihuo_hulu/：inherit_registry.gd 自动登记（名录 def 留空），号段 1390~1419，招式 / 姿势前缀 lh13_（琉璃护体是 lh17_，别写混）。
## 定位：葫芦喷火 + 火候管理。M1 换成「按住喷火」（m1_press 接管：火流跟准星走、只扣血不打断 chip；点按 = 火珠），喷得越久火候越高：
## 到 100 过热（葫芦冒黑烟 1.5 秒喷不了、E / Q 被拒）；火候 ≥ 70 时放的 E / Q = 真火版。3C：喷火有反冲（往后喷 = 往前冲、往前喷 = 边喷边退）。
##   E 葫芦炮 → 真火连珠   Z 火墙 → 火海   Q 离火遁 → 火遁连爆   R 三昧真火 → 离火葫芦·葫芦收天（终结）
## 对标 Blox：Flame（Fire Bullets / Fire Column / Fire Flight）、Tiger（满槽 → 强势 → 过热）、Hellfire（点按 / 长按两种）。
## 招式都是 "show"：判定在 kit 里自己算。只有 R / 终结 / 开场带霸体。常量表达式里不能调方法，颜色写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BLAZE := Color(1.0, 0.36, 0.08)       # 平时：赤焰
const SAMADHI := Color(0.45, 0.72, 1.0)     # 觉醒：三昧真火（蓝白）

const DEF := {
	"name": "离火葫芦", "title": "上古传承",
	"glyph": "葫",
	"kit": "res://scripts/inherit/lihuo_hulu/kit_lihuo_hulu.gd", "node": "LihuoHuluKit", "look": "res://scripts/inherit/lihuo_hulu/look_lihuo_hulu.gd",
	"palette": {"base": BLAZE, "aw": SAMADHI, "ui": Color(0.78, 0.24, 0.06), "ui_aw": Color(0.24, 0.48, 0.86),
		"btn": Color(1.0, 0.46, 0.14), "btn_aw": Color(0.55, 0.78, 1.0)},
	"desc": "离火葫芦：15 秒里右手握一只琥珀葫芦。普攻换成葫芦喷火（按住喷、跟着准星走，只扣血不打断；点一下吐一颗火珠），喷火还会把你往反方向推 —— 往后喷就往前冲。喷得越久「火候」越高：火候 ≥ 70 时放的招是真火版，到 100 过热，葫芦冒黑烟 1.5 秒喷不了。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lh13_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 56.0},
	"touch": ["炮", "墙", "遁", "火"], "touch_awake": ["珠", "海", "爆", "收"],
	"moves": {
		# ---- 吃下去：葫芦从掌心长出来、嘴里喷一口火（霸体）----
		"lh13_eat": {"name": "离火葫芦", "seq": "lh13_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒：葫芦举过头喷一圈蓝火（0.3），火候清零 ----
		"lh13_awk": {"aw": true, "name": "三昧真火", "seq": "lh13_awk", "hit": 0.32, "chain": 99.0, "cancel": 99.0, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- M1 按住喷火（长招：喷到松手 / 过热 / 被打断，kit 手动收）----
		"lh13_spray": {"name": "喷火", "seq": "lh13_spray", "hit": 0.04, "chain": 99.0, "cancel": 0.06, "end": 99.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "spray"},
		# ---- M1 点按：吐一颗火珠 ----
		"lh13_pellet": {"name": "火珠", "seq": "lh13_pellet", "hit": 0.06, "chain": 99.0, "cancel": 0.2, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "pellet"},
		# ---- E 葫芦炮：葫芦往前一顿（前摇 0.25）吐火球 ----
		"lh13_e": {"name": "葫芦炮", "seq": "lh13_cannon", "hit": 0.25, "chain": 99.0, "cancel": 0.45, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"lh13_ae": {"aw": true, "name": "真火连珠", "seq": "lh13_cannon3", "hit": 0.2, "chain": 99.0, "cancel": 0.7, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 火墙：葫芦横着一扫（0.35）----
		"lh13_z": {"name": "火墙", "seq": "lh13_sweep", "hit": 0.35, "chain": 99.0, "cancel": 0.55, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"lh13_az": {"aw": true, "name": "火海", "seq": "lh13_ring", "hit": 0.35, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 离火遁：葫芦往后猛喷，反冲冲刺 14 米（0.4 秒）----
		"lh13_q": {"name": "离火遁", "seq": "lh13_dash", "hit": 0.04, "chain": 99.0, "cancel": 0.42, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"lh13_aq": {"aw": true, "name": "火遁连爆", "seq": "lh13_dash2", "hit": 0.04, "chain": 99.0, "cancel": 0.95, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 三昧真火：葫芦膨大（前摇 0.45）→ 大火柱 1.2 秒 ----
		"lh13_r": {"name": "三昧真火", "seq": "lh13_pillar", "hit": 0.45, "chain": 99.0, "cancel": 1.7, "end": 1.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 葫芦收天（终结）：葫芦长到 4 米悬在身前倒吸 1.2 秒 → 一翻，天上压下蓝白火柱 ----
		"lh13_ar": {"aw": true, "name": "葫芦收天", "seq": "lh13_fin", "hit": 0.3, "chain": 99.0, "cancel": 2.05, "end": 2.1, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "葫芦炮", "desc": "葫芦往前一顿（前摇 0.25 秒）吐出一颗火球（30 米/秒、22 米）：炸 3.5 米 0.8。火候 ≥ 70 时是真火弹：炸 4.5 米 1.05、落地留一片 3 秒的火。放出去泄火（火候 −40）",
			"cd": 6.0, "mp": 0.0,
			"awake_name": "真火连珠", "awake": "连吐三颗蓝火球（间隔 0.2 秒、略追踪），每颗 0.5；火候 −20", "awake_cd": 6.0},
		{"key": "Z", "name": "火墙", "desc": "葫芦横着一扫（0.35 秒），身前 6 米立起一道横着的火墙（10 米长、3 米高、4 秒）：穿过 0.35 + 灼烧 2 秒（每 0.5 秒 0.05），只扣血不打断。火候 ≥ 70 墙高 4.5 米、5 秒。火候 +25",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "火海", "awake": "身前一圈 9 米的蓝火圈地 4 秒：圈里每 0.5 秒 0.2（只扣血不打断，最多 1.2）", "awake_cd": 9.0},
		{"key": "Q", "name": "离火遁", "desc": "葫芦往后猛喷，反冲冲刺 14 米（往镜头 / 摇杆方向，空中任意方向，0.4 秒），身后一道火痕（碰到 0.3）。火候 ≥ 70：起冲那一下炸一圈 3 米 0.3。火候 +30",
			"cd": 7.0, "mp": 0.0,
			"awake_name": "火遁连爆", "awake": "连冲两次（第二次方向能改），每次起冲炸一圈 0.45", "awake_cd": 7.0},
		{"key": "R", "name": "三昧真火", "desc": "葫芦鼓起来（前摇 0.45 秒），喷出一道 16 米大火柱 1.2 秒（宽 2.5 米，跟着准星每秒最多转 35°）：每 0.1 秒 0.09、只扣血不打断（最多 1.08）。火候 ≥ 80 时放：+0.2、地上烧出一条火路。放完必过热",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "葫芦收天", "awake": "终结：葫芦长到 4 米悬在身前倒吸 1.2 秒（12 米内的人往葫芦口拽，三下各 0.15）→ 葫芦一翻，天上压下一柱蓝白三昧真火（6 米圈）2.1、打飞、烧出焦坑。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
