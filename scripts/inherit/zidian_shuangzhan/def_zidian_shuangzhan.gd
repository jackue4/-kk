extends RefCounted
## 上古传承「紫电双斩」（2026-12-02，灵阶 · 武；设计 _tasks/inherit/zidian_shuangzhan/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/zidian_shuangzhan/：inherit_registry.gd 自动登记（名录 def 留空），号段 1660~1689，招式 / 姿势前缀 zs22_。
## 定位：贴身连斩，按节拍打。M1 换成双刀六连斩（m1_chain），每一刀判定后 beat 秒是「电闪」节拍点，那 ±0.06 秒里按下一刀 = 完美斩：
##   下一刀 +25%、攒一枚雷印（最多 5）；连着完美 3 刀以上第六刀变雷闪终（穿身）。雷印驱动 E（折返）/ Z（加伤）/ R（多几刀）。
##   E 雷步（穿身冲 9 米、留残雷线 0.5 秒后炸）→ 雷霆步   Z 交叉斩（X 形刀光 16 米）→ 十字雷狱   Q 紫电缠身（节拍变宽、完美斩跳电）→ 紫电缠身·极
##   R 紫电千斩（绕身斩 3 + 印数刀 + 交叉）→ 万雷归一（终结）
## 对标 Blox：Blade（Blade Dance / Tap M1）· Tiger（Afterimage Assault）· Lightning（Electric Flash）· Control 双持。
## M1 每招的 beat 字段只给 kit 读（air_melee 不认识的字段不管）。M1 走拳脚判定（dmg / pstun，熟练倍率照乘、连段衰减照算），fx "m1" 画刀光；
## 技能招都是 "show"（判定在 kit 里）。常量表达式里不能调方法（Color.darkened 之类），颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const ELEC := Color(0.62, 0.3, 1.0)        # 平时：电紫
const WHITE_BOLT := Color(0.66, 0.86, 1.0) # 觉醒：白雷（白蓝电）

const DEF := {
	"name": "紫电双斩", "title": "上古传承",
	"glyph": "斩",
	"kit": "res://scripts/inherit/zidian_shuangzhan/kit_zidian_shuangzhan.gd", "node": "ZidianShuangzhanKit",
	"look": "res://scripts/inherit/zidian_shuangzhan/look_zidian_shuangzhan.gd",
	"palette": {"base": ELEC, "aw": WHITE_BOLT, "ui": Color(0.42, 0.18, 0.74), "ui_aw": Color(0.3, 0.42, 0.62),
		"btn": Color(0.6, 0.32, 0.96), "btn_aw": Color(0.62, 0.82, 1.0)},
	"desc": "紫电双斩：15 秒里双手各握一把紫电直刀，普攻换成双刀六连斩 —— 每一刀之后刀身一闪（攻键外的节拍环收到最小、叮一声），那一下按下一刀 = 完美斩：这一刀更痛、攒一枚雷印（腰后的菱形，最多五枚）。连着完美三刀，第六刀化成雷闪穿身而过。雷印让雷步折返、交叉斩加伤、千斩多斩几刀。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "zs22_awk",
	# 传承登场演出（inherit_cine.gd）：两道紫电劈进双手、刀从电光里成形（kit 的 intro_cine）
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 52.0},
	"touch": ["雷", "叉", "缠", "千"], "touch_awake": ["霆", "狱", "极", "万"],
	"moves": {
		# ---- 吃下去：双手往两边一摊，两道紫电劈进掌心、刀成形（霸体，只摆姿势）----
		"zs22_eat": {"name": "紫电双斩", "seq": "zs22_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：双刀交叉一甩，身周 8 米一圈白雷（0.3），雷印给满 ----
		"zs22_awk": {"aw": true, "name": "白雷", "seq": "zs22_awk", "hit": 0.32, "chain": 99.0, "cancel": 99.0, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- M1 紫电六斩：左右交替（a1 左反斩 → a2 右横斩 → a3 左上撩 → a4 右回旋 → a5 左下劈 → a6 双刀交叉突刺），合计 2.9 ----
		# beat = 判定后几秒是电闪节拍点；pstun 照镇岳 zy1~zy4（快刀对真人的硬直要够连上）
		"zs22_a1": {"name": "紫电·反斩", "seq": "zs22_a1", "hit": 0.08, "chain": 0.17, "cancel": 0.14, "end": 0.42, "next": "zs22_a2",
			"dmg": 0.35, "kb": 2.5, "stun": 0.46, "gd": 1.0, "stop": 0.04, "limb": "lh", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"pstun": 0.36, "beat": 0.13, "fx": "m1"},
		"zs22_a2": {"name": "紫电·横斩", "seq": "zs22_a2", "hit": 0.08, "chain": 0.17, "cancel": 0.14, "end": 0.42, "next": "zs22_a3",
			"dmg": 0.35, "kb": 2.5, "stun": 0.46, "gd": 1.0, "stop": 0.04, "limb": "rh", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"pstun": 0.36, "beat": 0.13, "fx": "m1"},
		"zs22_a3": {"name": "紫电·上撩", "seq": "zs22_a3", "hit": 0.09, "chain": 0.18, "cancel": 0.15, "end": 0.44, "next": "zs22_a4",
			"dmg": 0.4, "kb": 3.0, "stun": 0.48, "gd": 1.0, "stop": 0.045, "limb": "lh", "tier": 0, "trauma": 0.14, "push": 0.025, "swords": 0,
			"pstun": 0.38, "beat": 0.13, "fx": "m1"},
		"zs22_a4": {"name": "紫电·回旋", "seq": "zs22_a4", "hit": 0.09, "chain": 0.18, "cancel": 0.15, "end": 0.44, "next": "zs22_a5",
			"dmg": 0.4, "kb": 3.0, "stun": 0.48, "gd": 1.0, "stop": 0.045, "limb": "rh", "tier": 0, "trauma": 0.14, "push": 0.025, "swords": 0,
			"pstun": 0.38, "beat": 0.13, "fx": "m1"},
		"zs22_a5": {"name": "紫电·下劈", "seq": "zs22_a5", "hit": 0.1, "chain": 0.2, "cancel": 0.16, "end": 0.48, "next": "zs22_a6",
			"dmg": 0.5, "kb": 4.0, "stun": 0.55, "gd": 1.5, "stop": 0.06, "limb": "lh", "tier": 0, "trauma": 0.18, "push": 0.035, "swords": 0,
			"pstun": 0.46, "beat": 0.15, "fx": "m1"},
		"zs22_a6": {"name": "紫电·交叉", "seq": "zs22_a6", "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.62, "next": "",
			"dmg": 0.9, "kb": 28.0, "stun": 0.9, "gd": 2.0, "stop": 0.11, "limb": "rh", "tier": 1, "trauma": 0.4, "push": 0.08, "swords": 0,
			"launch": "fwd", "fx": "m1"},
		# ---- 觉醒 M1 白雷六斩：同样的节奏，刀光大一号、每刀多一道电弧（kit 画）----
		"zs22_b1": {"aw": true, "name": "白雷·反斩", "seq": "zs22_a1", "hit": 0.08, "chain": 0.17, "cancel": 0.14, "end": 0.42, "next": "zs22_b2",
			"dmg": 0.35, "kb": 2.5, "stun": 0.46, "gd": 1.0, "stop": 0.045, "limb": "lh", "tier": 0, "trauma": 0.14, "push": 0.02, "swords": 0,
			"pstun": 0.36, "beat": 0.13, "reach": 0.4, "fx": "m1"},
		"zs22_b2": {"aw": true, "name": "白雷·横斩", "seq": "zs22_a2", "hit": 0.08, "chain": 0.17, "cancel": 0.14, "end": 0.42, "next": "zs22_b3",
			"dmg": 0.35, "kb": 2.5, "stun": 0.46, "gd": 1.0, "stop": 0.045, "limb": "rh", "tier": 0, "trauma": 0.14, "push": 0.02, "swords": 0,
			"pstun": 0.36, "beat": 0.13, "reach": 0.4, "fx": "m1"},
		"zs22_b3": {"aw": true, "name": "白雷·上撩", "seq": "zs22_a3", "hit": 0.09, "chain": 0.18, "cancel": 0.15, "end": 0.44, "next": "zs22_b4",
			"dmg": 0.4, "kb": 3.0, "stun": 0.48, "gd": 1.0, "stop": 0.05, "limb": "lh", "tier": 0, "trauma": 0.16, "push": 0.025, "swords": 0,
			"pstun": 0.38, "beat": 0.13, "reach": 0.4, "fx": "m1"},
		"zs22_b4": {"aw": true, "name": "白雷·回旋", "seq": "zs22_a4", "hit": 0.09, "chain": 0.18, "cancel": 0.15, "end": 0.44, "next": "zs22_b5",
			"dmg": 0.4, "kb": 3.0, "stun": 0.48, "gd": 1.0, "stop": 0.05, "limb": "rh", "tier": 0, "trauma": 0.16, "push": 0.025, "swords": 0,
			"pstun": 0.38, "beat": 0.13, "reach": 0.4, "fx": "m1"},
		"zs22_b5": {"aw": true, "name": "白雷·下劈", "seq": "zs22_a5", "hit": 0.1, "chain": 0.2, "cancel": 0.16, "end": 0.48, "next": "zs22_b6",
			"dmg": 0.5, "kb": 4.0, "stun": 0.55, "gd": 1.5, "stop": 0.065, "limb": "lh", "tier": 0, "trauma": 0.2, "push": 0.035, "swords": 0,
			"pstun": 0.46, "beat": 0.15, "reach": 0.4, "fx": "m1"},
		"zs22_b6": {"aw": true, "name": "白雷·交叉", "seq": "zs22_a6", "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.62, "next": "",
			"dmg": 0.9, "kb": 30.0, "stun": 0.9, "gd": 2.0, "stop": 0.12, "limb": "rh", "tier": 1, "trauma": 0.45, "push": 0.09, "swords": 0,
			"launch": "fwd", "reach": 0.4, "fx": "m1"},
		# ---- E 雷步：双刀胸前一交（0.15）→ 化一道紫电穿身冲 9 米；雷印 ≥ 2 折返再穿一次 ----
		"zs22_e": {"name": "雷步", "seq": "zs22_step", "hit": 0.15, "chain": 99.0, "cancel": 0.62, "end": 0.66, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"zs22_ae": {"aw": true, "name": "雷霆步", "seq": "zs22_step3", "hit": 0.15, "chain": 99.0, "cancel": 1.0, "end": 1.05, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "e"},
		# ---- Z 交叉斩：双刀在胸前交叉、电光汇聚（0.25）→ 往外一甩，一道 X 形双月牙刀光飞出 16 米 ----
		"zs22_z": {"name": "交叉斩", "seq": "zs22_cross", "hit": 0.25, "chain": 99.0, "cancel": 0.5, "end": 0.58, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"zs22_az": {"aw": true, "name": "十字雷狱", "seq": "zs22_cross", "hit": 0.25, "chain": 99.0, "cancel": 0.5, "end": 0.58, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 紫电缠身：双刀举过头一交、一道雷劈进刀里（0.2）----
		"zs22_q": {"name": "紫电缠身", "seq": "zs22_aura", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		"zs22_aq": {"aw": true, "name": "紫电缠身·极", "seq": "zs22_aura", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.45, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 紫电千斩：双刀往两边一甩、目标脚下紫电预警（0.4：闪现躲的招出手到判定 ≥ 0.4 秒）→ 化电光绕着他斩 3 + 印数刀 → 交叉收尾（kit 斩完提前收招）----
		"zs22_r": {"name": "紫电千斩", "seq": "zs22_fl", "hit": 0.4, "chain": 99.0, "cancel": 1.6, "end": 1.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 万雷归一（终结）：人化一道白雷消失（乌云 + 12 道白雷）→ 天上一记交叉巨斩落下 ----
		"zs22_ar": {"aw": true, "name": "万雷归一", "seq": "zs22_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.95, "end": 2.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "雷步", "desc": "双刀一交，化一道紫电穿身冲出 9 米：穿过的人 0.5；冲过的路上留一道残雷线，0.75 秒后炸 0.3（离开那条线 1.3 米就躲开）。雷印 ≥ 2 时花两枚，冲完折回再穿一次（+0.4）",
			"cd": 6.0, "mp": 0.0,
			"awake_name": "雷霆步", "awake": "连穿三段（每段重新瞄准）：每段 0.4、各留一道残雷线（0.15）", "awake_cd": 6.0},
		{"key": "Z", "name": "交叉斩", "desc": "按下那一刻锁定方向（一道细电预告线），双刀胸前交叉 0.25 秒，甩出一道 X 形双月牙刀光（16 米、宽 4 米）：0.75；每花一枚雷印 +0.08（最多两枚）。X 的左右上下是空的：横移 / 上下闪就躲开",
			"cd": 8.0, "mp": 0.0,
			"awake_name": "十字雷狱", "awake": "X 刀光落地后留一个十字雷场 1.5 秒（每 0.5 秒 0.2）", "awake_cd": 8.0},
		{"key": "Q", "name": "紫电缠身", "desc": "2.5 秒刀上缠满紫电：节拍窗口变宽（±0.1 秒）、每次完美斩跳一道电弧打 6 米内最近的另一个人（0.1）、移速 +15%",
			"cd": 12.0, "mp": 0.0,
			"awake_name": "紫电缠身·极", "awake": "4 秒：每一刀都算完美（不用按节拍）、电弧 0.15", "awake_cd": 11.0},
		{"key": "R", "name": "紫电千斩", "desc": "对 10 米内的目标：起手 0.4 秒（脚下紫电预警）后化成电光绕着他从各个方向斩 3 + 雷印数刀（每刀 0.1），最后一记交叉 0.3，花光雷印。起手时闪出 10 米就落空",
			"cd": 15.0, "mp": 0.0,
			"awake_name": "万雷归一", "awake": "终结：人化一道白雷消失，目标头上乌云、十二道白雷从四面劈下（每道 0.1，只扣血不打断），随后天上一记交叉巨斩落下 0.9 + 每枚雷印 0.1、打飞。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
