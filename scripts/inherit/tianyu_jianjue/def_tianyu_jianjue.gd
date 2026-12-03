extends RefCounted
## 上古传承「天羽剑诀」（2026-12-02，灵阶 · 武；设计 _tasks/inherit/tianyu_jianjue/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/tianyu_jianjue/：inherit_registry.gd 自动登记（名录 def 留空），号段 1000~1029，招式 / 姿势前缀 tj0_。
## 定位：空中射手。背上一对剑翎翅膀，12 根剑翎 = 弹药（翼上看得见剩几根）；重翎打中「身后有实心 / 贴地」的人 = 钉身（钉着挨翎 +30%）；
## 射空的翎插在地上成羽桩，飞过去捡回来。M1 换成「翎射」（远程三段，proj + root：远处原地出手），长按 = 剑翎贯日；Q 凌空 = 肩后视角 + 准星（独有 3C）。
##   E 剑羽风暴 → 千翎   Z 剑翎钉 → 贯日长翎   Q 凌空 → 天翼   R 天羽穿云 → 天羽剑诀·九天落翎（终结）
## 对标 Blox：Eagle（羽毛槽 M1 / Feather Storm）、Light（Divine Arrow / Sky Beam Barrage）、Spike（刺阵落地插着）。
## 招式都是 "show" / "proj"：判定在 kit 里自己算（翎逐帧推进）。只有 R / 终结 / 开场带霸体（E Z Q 能被打断）。
## 常量表达式里不能调方法（Color.darkened 之类），颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const WISTERIA := Color(0.72, 0.5, 1.0)     # 平时：紫藤翎尖
const CINNABAR := Color(1.0, 0.36, 0.22)    # 觉醒：朱羽

const DEF := {
	"name": "天羽剑诀", "title": "上古传承",
	"glyph": "羽",
	"kit": "res://scripts/inherit/tianyu_jianjue/kit_tianyu_jianjue.gd", "node": "TianyuJianjueKit", "look": "res://scripts/inherit/tianyu_jianjue/look_tianyu_jianjue.gd",
	"palette": {"base": WISTERIA, "aw": CINNABAR, "ui": Color(0.42, 0.28, 0.74), "ui_aw": Color(0.8, 0.22, 0.12),
		"btn": Color(0.74, 0.56, 1.0), "btn_aw": Color(1.0, 0.44, 0.3)},
	"desc": "天羽剑诀：15 秒里背上长出一对剑翎翅膀，12 根剑翎就是弹药（翅膀上看得见还剩几根）。普攻换成翎射（远程三段），按住蓄力 = 剑翎贯日；重翎打中身后有墙 / 贴着地面的人会把他钉住（钉着挨翎 +30%）；射空的翎插在地上，飞过去捡回来。凌空：悬停、肩后视角 + 准星，普攻打准星。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "tj0_awk",
	# 传承登场演出（inherit_cine.gd）：翼从肩胛一根接一根绽开、扇一下（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 56.0},
	"touch": ["羽", "钉", "凌", "云"], "touch_awake": ["千", "贯", "翼", "落"],
	"moves": {
		# ---- 吃下去：双翼从肩胛绽开、往上一振（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"tj0_eat": {"name": "天羽剑诀", "seq": "tj0_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：双翼一振，身周 8 米一圈翎环往外射（0.3，不钉），换朱羽 ----
		"tj0_awk": {"aw": true, "name": "朱羽", "seq": "tj0_awk", "hit": 0.32, "chain": 99.0, "cancel": 99.0, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- M1 翎射（远程三段；proj + root = 远处原地出手）。判定在 kit 的 _layer_proj（逐帧推进的剑翎）----
		"tj0_m1a": {"name": "翎射", "seq": "tj0_m1a", "hit": 0.1, "chain": 0.24, "cancel": 0.2, "end": 0.42, "next": "tj0_m1b",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		"tj0_m1b": {"name": "翎射·双", "seq": "tj0_m1b", "hit": 0.1, "chain": 0.24, "cancel": 0.2, "end": 0.42, "next": "tj0_m1c",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		"tj0_m1c": {"name": "翎射·三", "seq": "tj0_m1c", "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		"tj0_am1a": {"aw": true, "name": "朱翎射", "seq": "tj0_m1a", "hit": 0.1, "chain": 0.24, "cancel": 0.2, "end": 0.42, "next": "tj0_am1b",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		"tj0_am1b": {"aw": true, "name": "朱翎射·双", "seq": "tj0_m1b", "hit": 0.1, "chain": 0.24, "cancel": 0.2, "end": 0.42, "next": "tj0_am1c",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		"tj0_am1c": {"aw": true, "name": "朱翎射·三", "seq": "tj0_m1c", "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "feather", "root": true, "fx": "m1"},
		# ---- 长按蓄力松手：剑翎贯日（一根 2.5 米重翎、穿透、身后 4 米有实心必钉）----
		"tj0_cshot": {"name": "剑翎贯日", "seq": "tj0_cshot", "hit": 0.12, "chain": 99.0, "cancel": 0.35, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "lance", "root": true, "fx": "m1"},
		# ---- E 剑羽风暴：双翼往后收、翎尖齐亮（前摇 0.3）→ 8 根剑翎扇形射出 ----
		"tj0_e": {"name": "剑羽风暴", "seq": "tj0_fan", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"tj0_ae": {"aw": true, "name": "千翎", "seq": "tj0_fan2", "hit": 0.28, "chain": 99.0, "cancel": 0.85, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 剑翎钉：双翼合成一线 + 瞄准线（前摇 0.35）→ 一根 3 米重翎 ----
		"tj0_z": {"name": "剑翎钉", "seq": "tj0_spike", "hit": 0.35, "chain": 99.0, "cancel": 0.55, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"tj0_az": {"aw": true, "name": "贯日长翎", "seq": "tj0_spike", "hit": 0.35, "chain": 99.0, "cancel": 0.6, "end": 0.68, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 凌空：双翼猛地展开往下一扇（起手风）→ 进悬停 ----
		"tj0_q": {"name": "凌空", "seq": "tj0_hover", "hit": 0.18, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"tj0_aq": {"aw": true, "name": "天翼", "seq": "tj0_hover", "hit": 0.18, "chain": 99.0, "cancel": 0.3, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 天羽穿云：抽剑往天上一指（前摇 0.45，地上的圈按键那一下就出）----
		"tj0_r": {"name": "天羽穿云", "seq": "tj0_point", "hit": 0.45, "chain": 99.0, "cancel": 0.8, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 九天落翎（终结）：飞上 10 米、双翼展成 8 米、剑指天（巨剑成形 1.2 秒）→ 剑往下一劈（巨剑砸落）----
		"tj0_ar": {"aw": true, "name": "九天落翎", "seq": "tj0_fin", "hit": 0.3, "chain": 99.0, "cancel": 1.95, "end": 2.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "剑羽风暴", "desc": "双翼一振（前摇 0.3 秒），8 根剑翎扇形射出（50°、24 米）：每根 0.16、一人最多吃 5 根，钉着的人 +30%。耗 4 根翎；射空的插在地上成羽桩。远了扇缝大，横移只吃一两根",
			"cd": 7.0, "mp": 0.0,
			"awake_name": "千翎", "awake": "两波各 12 根、略追踪，第二波追着第一波的落点；每根 0.1、不耗翎", "awake_cd": 8.0},
		{"key": "Z", "name": "剑翎钉", "desc": "双翼合成一线（瞄准线 + 前摇 0.35 秒），射出一根 3 米重翎（34 米）：0.75 + 钉身 —— 身后 3 米有墙 / 他贴着地面就被钉住 1 秒（钉着挨翎 +30%）；钉不住就把他往后推开。耗 2 根翎",
			"cd": 9.0, "mp": 0.0,
			"awake_name": "贯日长翎", "awake": "一根 6 米长翎贯穿一线：线上每个人 1.3、都判钉身（身后 4 米有实心就钉），翎尾一路留 20 米紫芒", "awake_cd": 9.0},
		{"key": "Q", "name": "凌空", "desc": "双翼往下一扇（身周 2.5 米 0.2、推开），进悬停 4 秒：肩后视角 + 准星、普攻打准星（翎速 +15%）、跳 = 振翼上升、挨打击退减半。每秒耗 1.5 根翎，再按 Q / 闪现提前落；破防 / 重击打断",
			"cd": 10.0, "mp": 0.0,
			"awake_name": "天翼", "awake": "悬停 6 秒、翼展 4 米，悬停中不耗翎反而每秒回 1 根；起手风 0.3", "awake_cd": 11.0},
		{"key": "R", "name": "天羽穿云", "desc": "抽剑往天上一指（前摇 0.45 秒），20 米内最近的敌人脚下出 6 米圈 + 翎影，0.5 秒后 16 根剑翎从天落下：每根 0.1（一人最多 6 根），中心一根巨翎 0.4 + 钉身。落地的翎变 8 根羽桩。走出圈 / 闪现就躲开",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "九天落翎", "awake": "终结：飞上 10 米、双翼展成 8 米，64 根剑翎在目标上空拼成一把 7 米巨剑（预警 1.2 秒）→ 巨剑砸下 7 米圈 2.1、钉身、大坑，碎成翎往外插一圈。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
