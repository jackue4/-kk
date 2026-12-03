extends RefCounted
## 上古传承「虚空摄石」（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/xukong_sheshi/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/xukong_sheshi/：inherit_registry.gd 自动登记（名录 def 留空），号段 1630~1659，招式 / 姿势前缀 xs21_。
## 定位：绕后、换角度。一对虚空裂隙（入口 / 出口）—— 进入口的东西从出口出来、带着原来的速度：你自己能穿、你扔的石头也能穿；
##   石头（紫晶，0~6 颗绕身）是从地里「摄」出来的（Q 一扯，地上留坑）。
##   E 虚空投石（甩石头，对着入口 = 从出口出来）→ 星陨三连   Z 裂隙（开一对门）→ 虚空回廊（两对门）   Q 摄石（扯石头 + 拽人）→ 万石归墟
##   R 虚空坍缩（石头绕成奇点、三拍往里吸、坍缩一炸）→ 归墟（终结：目标头上撕开大裂隙、十二块大石从里面砸下）
## 对标 Blox：Portal（开门穿过去，收成一对门、只过自己和自己的石头、5 秒）、Gravity（奇点 / 陨石）、Magnet（收集废铁当弹药）、Dark（黑洞的吸）。
## 招式都是 "show"：判定在 kit 自己算。R / 终结 / 开场带霸体。常量表达式里不能调方法，颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const AMETHYST := Color(0.55, 0.28, 0.98)    # 平时：紫晶
const ABYSS := Color(0.28, 0.32, 1.0)        # 觉醒：星渊蓝紫

const DEF := {
	"name": "虚空摄石", "title": "上古传承",
	"glyph": "虚",
	"kit": "res://scripts/inherit/xukong_sheshi/kit_xukong_sheshi.gd", "node": "XukongSheshiKit", "look": "res://scripts/inherit/xukong_sheshi/look_xukong_sheshi.gd",
	"palette": {"base": AMETHYST, "aw": ABYSS, "ui": Color(0.36, 0.18, 0.66), "ui_aw": Color(0.2, 0.22, 0.7),
		"btn": Color(0.6, 0.36, 1.0), "btn_aw": Color(0.42, 0.46, 1.0)},
	"desc": "虚空摄石：15 秒里四招换成撕空间、摄石头 —— 开一对虚空裂隙，走进入口就带着原来的速度从出口冲出来，扔进入口的石头也从出口飞出去、拐向出口旁的人（从背后来）。石头是从地里摄出来的紫晶（绕身最多 6 颗、看得见几颗），投石 / 坍缩都要花石头。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "xs21_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.7, "fov": 55.0},
	"touch": ["石", "隙", "摄", "塌"], "touch_awake": ["陨", "廊", "墟", "渊"],
	"moves": {
		# ---- 吃下去：左掌一翻，掌心撕开小黑洞、三颗紫晶从地里被扯上来（霸体）----
		"xs21_eat": {"name": "虚空摄石", "seq": "xs21_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：身周一圈白边裂纹往外撕（0.3），紫晶补满 6 颗 ----
		"xs21_awk": {"aw": true, "name": "星渊", "seq": "xs21_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 虚空投石：右手往后一引、往前一甩（0.18），三颗紫晶接连飞出 ----
		"xs21_e": {"name": "虚空投石", "seq": "xs21_throw", "hit": 0.18, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"xs21_ae": {"aw": true, "name": "星陨三连", "seq": "xs21_throw3", "hit": 0.16, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 裂隙：右手两指往下一划（0.3：身前一道白线竖着裂开，出口同时裂）----
		"xs21_z": {"name": "裂隙", "seq": "xs21_tear", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"xs21_az": {"aw": true, "name": "虚空回廊", "seq": "xs21_tear2", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 摄石：左掌按地（0.3：身周 6 米一圈裂纹）→ 往上一扯，三颗紫晶破土 ----
		"xs21_q": {"name": "摄石", "seq": "xs21_rip", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.65, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"xs21_aq": {"aw": true, "name": "万石归墟", "seq": "xs21_rip", "hit": 0.3, "chain": 99.0, "cancel": 0.65, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 虚空坍缩：双手一合（绕身的紫晶全收到掌心）→ 往前一推 ----
		"xs21_r": {"name": "虚空坍缩", "seq": "xs21_hurl", "hit": 0.25, "chain": 99.0, "cancel": 0.55, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 归墟（终结）：左掌朝天一撕（0.2：目标头上大裂隙）→ 举着（地里的大石被扯上天）→ 往下一按（石头雨砸下）----
		"xs21_ar": {"aw": true, "name": "归墟", "seq": "xs21_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.55, "end": 1.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "虚空投石", "desc": "把绕身的紫晶一次甩出最多 3 颗（0.12 秒一颗、45 米/秒、30 米），每颗 0.3。对着裂隙入口扔 = 石头从出口飞出来、拐向出口旁 12 米内的人（出口先白光一闪）。没有石头放不出来（Q 摄石补）。直线飞：侧移躲，护体能拨开",
			"cd": 5.0, "mp": 0.0,
			"awake_name": "星陨三连", "awake": "甩出 6 颗星陨（不耗石头、略追人），每颗 0.25", "awake_cd": 5.0},
		{"key": "Z", "name": "裂隙", "desc": "撕开一对虚空裂隙（5 秒）：入口在身前 3 米，出口开在目标身后（没有目标就在前方 26 米）。走进入口 = 带着原来的速度从出口冲出来；入口 3 米内按闪现 = 直接穿过去。出口裂开那一下把出口 2 米内的人往里一吸（0.3）。出口在场 5 秒、黑洞白边看得见：别站在出口前",
			"cd": 10.0, "mp": 0.0,
			"awake_name": "虚空回廊", "awake": "两对裂隙（四个口）、在场 8 秒；每穿一次门回一次闪现", "awake_cd": 9.0},
		{"key": "Q", "name": "摄石", "desc": "左掌按地（前摇 0.3 秒、身周 6 米一圈裂纹），从地里扯出 3 颗紫晶（地上留 3 个坑），同时把 6 米内的人往你这边拽 3 米（0.35）。看见裂纹就离开 6 米；护体挡下 = 不被拽",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "万石归墟", "awake": "扯出 6 颗（6 个坑），9 米内的人拽 5 米（0.5）", "awake_cd": 9.0},
		{"key": "R", "name": "虚空坍缩", "desc": "把绕身的紫晶（至少 2 颗）全扔到 18 米内的目标那儿绕成一个奇点（0.8 秒：5 米内三拍往里吸，每拍 0.1）→ 坍缩一炸 0.6 + 每颗石头 0.03。三拍之间横闪出 5 米就只吃一拍；石头少 = 坍缩弱（看它身上几颗）",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "归墟", "awake": "终结：目标头上 12 米撕开一个 6 米的大裂隙，周围地里扯出 12 块大石从裂隙里砸下（1.2 秒：地上 7 米红圈）→ 2.1、打飞、一地大坑。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
