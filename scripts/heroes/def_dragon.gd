extends RefCounted
## 化龙果实（2026-11-26）：龙的技能表 + 招式表。不是一位英雄（不进 hero_defs.gd 的 HEROES）——英雄档按「果」（键盘 X）吃下去，
## 15 秒里 E / Z / Q / R 换成这四招（scripts/fruit_layer.gd 换 player.kit → kit_dragon.gd、air_melee._layer_moves → 下面的 moves）；
## 化龙中觉醒 = 四招换成觉醒版（金赤），觉醒 R「神龙降世」放完觉醒和化龙一起结束。
## 字段同 def_zhenyue.gd（招式字段见那个文件头）；技能条目 {key, name, desc, cd, awake_name, awake, awake_cd, finisher}。
## 招式的 fx 标签 → kit_dragon.on_move_fx(tag, phase, id, data)；proj 标签 → kit_dragon.on_proj(kind, move_id, t)。
## 时间轴（seq）都在 poses_dragon.gd（combat_poses.gd 的 PACKS 里登记过）。
## 故意不写 class_name。

const DUR := 15.0           # 化龙持续（秒；觉醒中暂停）
const CD := 35.0            # 冷却（从化龙结束算）
const WEAK := 1.5           # 结束后的虚弱（不能闪现）

const AZURE := Color(0.45, 0.82, 1.0)     # 平时：苍青龙焰
const GOLD := Color(1.0, 0.72, 0.25)      # 觉醒：金赤神焰

## 2026-11-26 晚 上古传承框架（_tasks/inherit/DESIGN.md）：名录 inherit_defs.gd 的「hualong」指到这里（get_def 读 DEF）。
## 框架读的字段：dur / cd / weak（fruit_layer：时长 / 冷却 / 虚弱，熟练里程碑另加）、glyph（触屏果键上的字）、palette（招式 / 外形 / 界面配色）、
## kit（技能脚本，extends scripts/inherit/kit_inherit.gd）、node（kit 节点名，自检认它）、look（联机木偶挂外形的静态工具）、
## awake_move（有技能觉醒时的觉醒开场招）、可选 unlock（四个技能的解锁等级，缺省 inherit_defs.UNLOCK = 1 / 3 / 6 / 10）。
## 招式里标 "aw": true 的是觉醒版（kit 按它挑配色）。
const DEF := {
	"name": "化龙", "title": "上古传承",
	"glyph": "龙",
	"kit": "res://scripts/heroes/kit_dragon.gd", "node": "DragonKit", "look": "res://scripts/heroes/dragon_body.gd",
	# base / aw = 招式和外形（苍青龙焰 / 金赤神焰）；ui / ui_aw = 桌面技能框的键字和第 5 格底色；btn / btn_aw = 触屏果键的外圈和底
	"palette": {"base": AZURE, "aw": GOLD, "ui": Color(0.16, 0.5, 0.78), "ui_aw": Color(0.86, 0.42, 0.08),
		"btn": Color(0.3, 0.68, 0.95), "btn_aw": Color(1.0, 0.62, 0.22)},
	"desc": "吞下化龙果实：15 秒里化作半龙，四招换成龙招；结束后虚弱 1.5 秒（不能闪现），冷却 35 秒。化龙中觉醒，四招换成神龙的觉醒版，终结「神龙降世」放完觉醒和化龙一起结束。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "dr_awk",
	# 2026-11-30 三期 §一（工作者 P）：传承登场演出（scripts/inherit/inherit_cine.gd 读）—— 题字「传承 · 化龙」（名录名）、品阶色（神阶金）；
	# 架势是 kit 自己在 on_fruit_begin 起的 dr_eat；cine_fx = kit 的 intro_cine（正面特写里巨龙在人身后冲起、龙吟、缩回绕身的龙魂）；
	# 机位比通用的视野宽一点、视线高一点（身后的巨龙要入画）
	"cine_dur": 1.7, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.8, "fov": 55.0},
	"touch": ["息", "爪", "尾", "龙"], "touch_awake": ["焚", "裂", "卷", "神"],
	"moves": {
		# ---- 吃果实：双手一握、仰头（霸体；只摆姿势）。2026-11-27 二期：架势一直摆到巨龙到顶龙吟完（1.2 秒，期间无敌），演出在 kit_dragon 的 _intro_* ----
		"dr_eat": {"name": "化龙", "seq": "dr_eat", "hit": 0.3, "chain": 99.0, "cancel": 1.17, "end": 1.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 化龙中觉醒的开场：龙吟（AwakenCine 的题字取这个 name）----
		"dr_awk": {"aw": true, "name": "龙魂", "seq": "dr_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 龙息：仰头一吸 0.25 秒（霸体）→ 按住一直喷、松手停（最长 3 秒、18 米，每 0.2 秒判一次，一口合计最多 1.5）。判定 / 画面 / 朝向在 kit 的 breath_*；
		# 2026-11-27 二期：end 只是兜底（停火后 kit 自己收招），cancel = end（喷的期间不能用护体取消，闪现照样打断）----
		"dr_e": {"name": "龙息", "seq": "dr_e", "hit": 0.25, "chain": 99.0, "cancel": 3.9, "end": 3.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.04, "swords": 0,
			"proj": "breath", "root": true, "armor": true, "fx": "breath"},
		# ---- 2026-11-30 三期 §三（工作者 P）：龙息改成能量制 —— 能量没喷光（上一口松手停的）再按 E = 很短的点火接着喷（0.08 秒，不再仰头吸气）----
		"dr_e2": {"name": "龙息", "seq": "dr_e2", "hit": 0.08, "chain": 99.0, "cancel": 3.9, "end": 3.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.02, "swords": 0,
			"proj": "breath", "root": true, "armor": true, "fx": "breath2"},
		"dr_ae2": {"aw": true, "name": "焚天", "seq": "dr_ae2", "hit": 0.08, "chain": 99.0, "cancel": 4.9, "end": 4.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.03, "swords": 0,
			"proj": "breath_aw", "root": true, "armor": true, "fx": "breath2_aw"},
		# ---- Z 龙爪：瞬身突进（12 米内）三道爪痕斜撕（0.6）→ 接上撩把人掀上天（0.7）----
		"dr_z": {"name": "龙爪", "seq": "dr_z", "hit": 0.16, "chain": 0.26, "cancel": 0.3, "end": 0.42, "next": "dr_z2",
			"dmg": 0.6, "kb": 4.0, "stun": 0.85, "gd": 2.0, "stop": 0.09, "limb": "rh", "tier": 1, "trauma": 0.35, "push": 0.07, "swords": 0,
			"auto": true, "lunge": true, "lunge_v": 70.0, "reach": 1.0, "pstun": 0.7, "fx": "claw"},
		"dr_z2": {"name": "龙爪·撩", "seq": "dr_z2", "hit": 0.13, "chain": 99.0, "cancel": 0.32, "end": 0.55, "next": "",
			"dmg": 0.7, "kb": 26.0, "stun": 1.0, "gd": 2.0, "stop": 0.12, "limb": "rh", "tier": 1, "trauma": 0.45, "push": 0.09, "swords": 0,
			"launch": "up", "reach": 1.0, "fx": "claw_up"},
		# ---- Q 神龙摆尾：原地一转，龙尾虚影贴地横扫 360°（7 米，1.0），把人扫开，霸体 ----
		"dr_q": {"name": "神龙摆尾", "seq": "dr_q", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.7, "next": "",
			"dmg": 1.0, "kb": 30.0, "stun": 0.95, "gd": 3.0, "stop": 0.13, "limb": "rf", "tier": 1, "trauma": 0.55, "push": 0.1, "swords": 0,
			"launch": "fwd", "aoe": 7.8, "radial": true, "root": true, "armor": true, "fx": "tail"},
		# ---- R 召龙：推掌，身后召出半透明神龙往前冲 40 米（宽 4 米，1.6，贯穿）。判定在 kit 的 on_proj("summon") ----
		"dr_r": {"name": "召龙", "seq": "dr_r", "hit": 0.34, "chain": 99.0, "cancel": 0.7, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.06, "swords": 0,
			"proj": "summon", "root": true, "armor": true, "fx": "summon"},
		# ---- 觉醒 E 焚天：按住喷（最长 4 秒、28 米），火流裹火球（一口合计最多 2.4）----
		"dr_ae": {"aw": true, "name": "焚天", "seq": "dr_ae", "hit": 0.3, "chain": 99.0, "cancel": 4.9, "end": 4.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.06, "swords": 0,
			"proj": "breath_aw", "root": true, "armor": true, "fx": "breath_aw"},
		# ---- 觉醒 Z 裂空爪：连撕三次（每次再突进一小段），最后一爪下劈砸地（合计约 2.4）----
		"dr_az": {"aw": true, "name": "裂空爪", "seq": "dr_z", "hit": 0.14, "chain": 0.22, "cancel": 0.3, "end": 0.4, "next": "dr_az2",
			"dmg": 0.5, "kb": 3.0, "stun": 0.85, "gd": 2.0, "stop": 0.08, "limb": "rh", "tier": 1, "trauma": 0.38, "push": 0.07, "swords": 0,
			"auto": true, "lunge": true, "lunge_v": 80.0, "reach": 1.4, "pstun": 0.7, "armor": true, "fx": "aclaw"},
		"dr_az2": {"aw": true, "name": "裂空爪", "seq": "dr_az2", "hit": 0.12, "chain": 0.2, "cancel": 0.3, "end": 0.4, "next": "dr_az3",
			"dmg": 0.5, "kb": 3.0, "stun": 0.85, "gd": 2.0, "stop": 0.08, "limb": "lh", "tier": 1, "trauma": 0.38, "push": 0.07, "swords": 0,
			"auto": true, "lunge": true, "lunge_v": 40.0, "reach": 1.4, "pstun": 0.7, "armor": true, "fx": "aclaw"},
		"dr_az3": {"aw": true, "name": "裂空爪", "seq": "dr_z", "hit": 0.12, "chain": 0.2, "cancel": 0.3, "end": 0.4, "next": "dr_az4",
			"dmg": 0.5, "kb": 3.0, "stun": 0.9, "gd": 2.0, "stop": 0.08, "limb": "rh", "tier": 1, "trauma": 0.4, "push": 0.07, "swords": 0,
			"auto": true, "lunge": true, "lunge_v": 40.0, "reach": 1.4, "pstun": 0.75, "armor": true, "fx": "aclaw"},
		"dr_az4": {"aw": true, "name": "裂空爪·坠", "seq": "dr_az4", "hit": 0.18, "chain": 99.0, "cancel": 0.4, "end": 0.66, "next": "",
			"dmg": 0.9, "kb": 34.0, "stun": 1.1, "gd": 4.0, "stop": 0.15, "limb": "rh", "tier": 1, "trauma": 0.7, "push": 0.12, "swords": 0,
			"launch": "down", "heavy": true, "brk": true, "reach": 1.4, "armor": true, "fx": "aclaw_dn"},
		# ---- 觉醒 Q 龙卷：神龙虚影绕身盘两圈（10 米），先吸进来再一甩炸开（合计约 2.0）。判定在 kit 的 on_proj("vortex") ----
		"dr_aq": {"aw": true, "name": "龙卷", "seq": "dr_aq", "hit": 0.26, "chain": 99.0, "cancel": 1.3, "end": 1.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rf", "tier": 1, "trauma": 0.3, "push": 0.06, "swords": 0,
			"proj": "vortex", "root": true, "armor": true, "fx": "vortex"},
		# ---- 觉醒 R 神龙降世（终结）：化成整条神龙腾空盘旋 → 俯冲砸地（9 米，3.0，破防）。整段由 kit 的 on_proj("shenlong") 接管，全程无敌 ----
		"dr_ar": {"aw": true, "name": "神龙降世", "seq": "dr_ar", "hit": 0.42, "chain": 99.0, "cancel": 99.0, "end": 3.4, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"proj": "shenlong", "root": true, "armor": true, "fx": "shenlong"},
	},
	"skills": [
		{"key": "E", "name": "龙息", "desc": "仰头一吸，按住喷出 18 米的龙焰火流、松手停（最长 3 秒，合计最多 1.5）；触屏按住 E 左右拖转向，电脑跟着镜头转、A / D 微调。对着空中的人瞄身子、对着地上的人烧到他身后。对真人只有第一下硬直，之后只扣血（走得出火）；护体正面拨得开。落点烧出浅沟，起手霸体", "cd": 8.0, "mp": 0.0,
			"awake_name": "焚天", "awake": "焚天：按住喷（最长 4 秒）、28 米，火流裹火球，落点连环炸（合计最多 2.4），一路犁沟", "awake_cd": 7.0},
		{"key": "Z", "name": "龙爪", "desc": "瞬身突进 12 米，三道爪痕斜撕（0.6），接上撩把人掀上天（0.7）。突进追身：闪现躲不开，只有护体挡得住。把人掀飞二三十米 —— 收尾用，先龙息烧住再爪", "cd": 7.0, "mp": 0.0,
			"awake_name": "裂空爪", "awake": "裂空爪：连撕三次、每次再突进一截，最后一爪下劈砸地（合计约 2.4），霸体", "awake_cd": 6.0},
		{"key": "Q", "name": "神龙摆尾", "desc": "原地一转，龙尾虚影贴地横扫一圈（7 米，1.0），把人扫开，地上划一圈沟。霸体", "cd": 9.0, "mp": 0.0,
			"awake_name": "龙卷", "awake": "龙卷：神龙虚影绕身盘两圈（10 米），先吸进来再一甩炸开（合计约 2.0），石环拔地", "awake_cd": 8.0},
		{"key": "R", "name": "召龙", "desc": "推掌，身后窜出一条灵体飞龙，在身边 35 米里自己找敌人打（先灵宠、再玩家、后野怪）：冲撞 / 扑咬 / 甩尾 / 龙息，合计约 1.6；持续 6 秒，熟练每级 +0.3 秒。飞龙能被打散，回来后才转冷却", "cd": 14.0, "mp": 0.0,
			"awake_name": "神龙降世", "awake": "终结「神龙降世」：化作神龙腾空盘旋，俯冲砸地（9 米，3.0，破防），砸出大坑。驭龙中放：冲向按下那一刻前方最近的敌人（0.5 秒冲到，这时闪开就扑空），叼住拔高砸地（叼住最多 2.4 秒）。放完觉醒和化龙一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
