extends RefCounted
## 上古传承「白幽遁形」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/baiyou_dunxing/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/baiyou_dunxing/：inherit_registry.gd 自动登记（名录 def 留空），号段 1480~1509，招式 / 姿势前缀 bd16_。
## 对标 Blox Fruits 的 Ghost（Shivering Possession / Wandering Soul）+ Smoke（一团烟里消失）+ Dark（Ghastly Step 留替身）。核心「遁形」：
##   Z 雾遁 → 隐身 3 秒、原地留一个雾影（替你挨打 / 骗走对面的自动锁定）；隐身中第一下 = 幽袭（+0.25、惊魂）；Q 幽步绕背后 1 秒内的 E = 背袭（+0.2、破架）；
##   R 吞魂把血吸回来。出手 / 挨打即现形；4.5 米内、范围招、脚下的雾都找得到你。
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const LINQING := Color(0.45, 0.95, 0.82)     # 平时：磷青（技能框 / 触屏键）；身上的雾是月白 + 深紫墨边（bd_fx.PAL）
const YOUMING := Color(0.72, 0.45, 1.0)      # 觉醒：幽冥紫

const DEF := {
	"name": "白幽遁形", "title": "上古传承",
	"glyph": "幽",
	"kit": "res://scripts/inherit/baiyou_dunxing/kit_baiyou_dunxing.gd", "node": "BaiyouDunxingKit", "look": "res://scripts/inherit/baiyou_dunxing/look_baiyou_dunxing.gd",
	"palette": {"base": LINQING, "aw": YOUMING, "ui": Color(0.18, 0.55, 0.48), "ui_aw": Color(0.45, 0.25, 0.72), "btn": LINQING, "btn_aw": YOUMING},
	"desc": "白幽遁形：15 秒里四招换成幽雾 —— 雾遁隐身 3 秒、原地留一个替你挨打的雾影；隐身中出手是「幽袭」（加伤、惊魂），幽步绕到背后再抓是「背袭」（破架），吞魂把血吸回来。隐身中移速 +25%，别人 4.5 米外看不见你、自动锁定和小地图都找不到；出手 / 挨打即现形，范围招和脚下的雾照样找得到你。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "bd16_awk",
	# 传承登场演出（inherit_cine.gd）：兜帽一甩、白雾往外荡开再收回（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["爪", "雾", "步", "吞"], "touch_awake": ["鬼", "千", "影", "墟"],
	"moves": {
		# ---- 吃下去：双手掀兜帽 → 一展，白雾往外荡开（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"bd16_eat": {"name": "白幽遁形", "seq": "bd16_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：兜帽一甩、雾荡开又被吸回、鬼火转紫 ----
		"bd16_awk": {"aw": true, "name": "幽冥", "seq": "bd16_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 幽爪：冲 7 米连抓三下（第一抓在 hit，后两抓 kit 按 0.12 秒排）----
		"bd16_e": {"name": "幽爪", "seq": "bd16_claw", "hit": 0.16, "chain": 99.0, "cancel": 0.5, "end": 0.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "lunge": true, "lunge_v": 40.0, "reach": 1.0, "fx": "e"},
		# ---- Z 雾遁：双臂交叉一收、白雾炸开 → 隐身 3 秒，原地留雾影（姿势定格在护体那一下）----
		"bd16_z": {"name": "雾遁", "seq": "bd16_mist", "hit": 0.14, "chain": 99.0, "cancel": 0.35, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 幽步：身子一沉，化雾瞬移到目标背后 ----
		"bd16_q": {"name": "幽步", "seq": "bd16_step", "hit": 0.1, "chain": 99.0, "cancel": 0.25, "end": 0.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 吞魂：爪手蓄 0.42 秒（鬼火一亮、手上聚烟 —— PvP 实测：闪现躲要 ≥ 0.4 秒）→ 伸手一抓（hit），抓到了就裹人吸 1.2 秒；抓空 0.3 秒收招 ----
		"bd16_r": {"name": "吞魂", "seq": "bd16_grab", "hit": 0.42, "chain": 99.0, "cancel": 99.0, "end": 1.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 百鬼爪：冲 9 米五连抓，每一抓留一道鬼影残像 ----
		"bd16_ae": {"aw": true, "name": "百鬼爪", "seq": "bd16_claw5", "hit": 0.14, "chain": 99.0, "cancel": 0.7, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "lunge": true, "lunge_v": 48.0, "reach": 1.0, "fx": "ae"},
		# ---- 觉醒 Z 千雾：身周 8 米铺一片雾 4 秒，雾里一直隐身 ----
		"bd16_az": {"aw": true, "name": "千雾", "seq": "bd16_mist", "hit": 0.14, "chain": 99.0, "cancel": 0.35, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.18, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 鬼影重重：幽步到背后 + 他身周三个雾影，真身隐身 1 秒 ----
		"bd16_aq": {"aw": true, "name": "鬼影重重", "seq": "bd16_step", "hit": 0.1, "chain": 99.0, "cancel": 0.25, "end": 0.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 白幽归墟（终结）：完全隐去 0.8 秒 → 三个方向各现身抓一下 → 一口吞下（位移 / 判定都在 kit 的 _tick 里排）----
		"bd16_ar": {"aw": true, "name": "白幽归墟", "seq": "bd16_fin", "hit": 0.05, "chain": 99.0, "cancel": 99.0, "end": 2.15, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "幽爪", "desc": "冲 7 米连抓三下（每下 0.18，第三下击退）。隐身中出手 = 幽袭：第一下 +0.25、惊魂 0.8 秒（真人 0.5）；幽步后 1 秒内 = 背袭：+0.2、破架。隐身中出手前鬼火先亮 0.15 秒", "cd": 6.0, "mp": 0.0,
			"awake_name": "百鬼爪", "awake": "百鬼爪：冲 9 米五连抓（每下 0.2），每一抓留一道鬼影残像；隐身中第一下 +0.3", "awake_cd": 6.0},
		{"key": "Z", "name": "雾遁", "desc": "身周 4 米炸开白雾（0.2，推开）→ 隐身 3 秒，移速 +25%；原地留一个雾影站 3 秒（野怪去打它，对面的自动锁定挑中它）。隐身中再按一下 = 提前现身。出手 / 挨打即现形；4.5 米内、范围招、脚下的雾照样找得到你", "cd": 10.0, "mp": 0.0,
			"awake_name": "千雾", "awake": "千雾：身周 8 米铺一片雾 4 秒（0.2），你在雾里一直隐身（出手后 0.6 秒重新隐去），雾里的野怪全部丢失目标", "awake_cd": 9.0},
		{"key": "Q", "name": "幽步", "desc": "化雾瞬移到 14 米内目标的背后 2.2 米（没目标往前 10 米）。隐身中用不破隐身；之后 1 秒内的幽爪 = 背袭。落点冒一团雾、一声「嘶」—— 对面听到就该转身", "cd": 7.0, "mp": 0.0,
			"awake_name": "鬼影重重", "awake": "鬼影重重：幽步到背后，同时在他身周留三个雾影，真身隐身 1 秒", "awake_cd": 7.0},
		{"key": "R", "name": "吞魂", "desc": "抓身前 3.5 米的人，白雾裹住吸 1.2 秒：四下各 0.2（被抓的人硬直），回造成伤害的 40%（真人 20%）；隐身中抓 = 第一下翻倍。前摇 0.42 秒（鬼火一亮、手上聚烟）里闪现能躲；抓空收招；吸的时候别人打你就断", "cd": 15.0, "mp": 0.0,
			"awake_name": "白幽归墟", "awake": "终结「白幽归墟」：完全隐去 0.8 秒 → 从三个方向各现身抓一下（0.3）→ 一口吞下 4 米（0.9），回造成伤害的 30%。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
