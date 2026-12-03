extends RefCounted
## 上古传承「流霞缚仙绫」（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/liuxia_fuxianling/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/liuxia_fuxianling/：inherit_registry.gd 自动登记（名录 def 留空），号段 1210~1239，招式 / 姿势前缀 lf7_。
## 对标 Blox Fruits 的 Love（Irresistible Attraction 拽人）+ Dark（Black Spiral 缠住）+ Eagle / Phoenix 的飞行（一直往前飞、靠转向）。核心规则「缚」：
##   绫带打中叠一层「缚」（4 秒没新层就散），两层 = 定身（PvE 1.0 秒 / 真人 0.6 秒，之后 2 秒不再定）；Z 打到有缚的人 = 一把拽到身前；闪现挣掉一层。
##   E 霞绫鞭 → 七彩霞绫   Z 缚仙索 → 捆仙索   Q 流霞旋 → 霞光万丈   R 飞天绫舞 → 天女散花（终结）
##   独有 3C「御绫飞天」：空战里长按疾行 + 有方向 = 惯性滑翔（不能悬停、俯冲加速、爬升减速、转弯压坡、镜头侧倾放宽）。
## 招式都是 "show"：判定在 kit 的 _layer_fx（phase "hit"）和 _tick 里自己算。标 "aw" 的是觉醒版。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const XIAZI := Color(0.78, 0.42, 0.92)      # 平时：霞紫（兰紫 + 桃红边）
const NIXIA := Color(1.0, 0.38, 0.62)       # 觉醒：霓霞（玫红 + 杏光边）

const DEF := {
	"name": "流霞缚仙绫", "title": "上古传承",
	"glyph": "绫",
	"kit": "res://scripts/inherit/liuxia_fuxianling/kit_liuxia_fuxianling.gd", "node": "LiuxiaFuxianlingKit", "look": "res://scripts/inherit/liuxia_fuxianling/look_liuxia_fuxianling.gd",
	"palette": {"base": XIAZI, "aw": NIXIA, "ui": Color(0.55, 0.25, 0.72), "ui_aw": Color(0.85, 0.22, 0.45), "btn": XIAZI, "btn_aw": NIXIA},
	"desc": "流霞缚仙绫：15 秒里四招换成绫带 —— 绫带抽到人缠一层「缚」，两层定身；缚仙索打到缠着的人 = 一把拽到脸前。空中长按疾行 = 御绫飞天（惯性滑翔，俯冲加速、爬升减速、停不下来）。身后飘着两条飞天绫。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lf7_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["鞭", "索", "旋", "舞"], "touch_awake": ["霞", "捆", "光", "花"],
	"moves": {
		"lf7_eat": {"name": "流霞缚仙绫", "seq": "lf7_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"lf7_awk": {"aw": true, "name": "霓霞", "seq": "lf7_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 霞绫鞭：前摇 0.2 秒（绫带往后一收）→ 一条 S 形绫鞭抽出去 ----
		"lf7_e": {"name": "霞绫鞭", "seq": "lf7_lash", "hit": 0.2, "chain": 99.0, "cancel": 0.4, "end": 0.48, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 缚仙索：一指，绫带直射出去 ----
		"lf7_z": {"name": "缚仙索", "seq": "lf7_shoot", "hit": 0.14, "chain": 99.0, "cancel": 0.34, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.06, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 流霞旋：原地旋身 1.2 秒，收招 0.3 秒 ----
		"lf7_q": {"name": "流霞旋", "seq": "lf7_spin", "hit": 0.08, "chain": 99.0, "cancel": 1.5, "end": 1.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "q"},
		# ---- R 飞天绫舞：前摇 0.35 秒（绫带往两边张开；12-02 PvP 实测 0.25 → 0.35：出手到打到 ≥ 0.4 秒，闪现 / 侧移才躲得开）→ 滑翔突进 18 米（0.55 秒，位移由 kit 每帧给）----
		"lf7_r": {"name": "飞天绫舞", "seq": "lf7_dance", "hit": 0.35, "chain": 99.0, "cancel": 1.0, "end": 1.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 E 七彩霞绫：左 / 中 / 右三鞭 ----
		"lf7_ae": {"aw": true, "name": "七彩霞绫", "seq": "lf7_lash3", "hit": 0.12, "chain": 99.0, "cancel": 0.58, "end": 0.66, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 捆仙索：缠住 → 吊起来转一圈 → 砸回地面 ----
		"lf7_az": {"aw": true, "name": "捆仙索", "seq": "lf7_shoot", "hit": 0.14, "chain": 99.0, "cancel": 0.5, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		# ---- 觉醒 Q 霞光万丈：旋身 1.8 秒、往里吸 ----
		"lf7_aq": {"aw": true, "name": "霞光万丈", "seq": "lf7_spin", "hit": 0.08, "chain": 99.0, "cancel": 2.1, "end": 2.1, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "aq"},
		# ---- 觉醒 R 天女散花（终结）：升空 6 米、九条绫从天上垂下（1.0 秒）→ 一起往圈心拽 + 砸；放完觉醒和传承一起结束 ----
		"lf7_ar": {"aw": true, "name": "天女散花", "seq": "lf7_sky", "hit": 0.1, "chain": 99.0, "cancel": 99.0, "end": 1.95, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "霞绫鞭", "desc": "前摇 0.2 秒，一条 S 形绫鞭抽出去 11 米（宽 2.4 米的一条线）：0.5、击退、+1 缚。护体挡得住（挡住不给缚）", "cd": 6.0, "mp": 0.0,
			"awake_name": "七彩霞绫", "awake": "七彩霞绫：0.5 秒里左 / 中 / 右三鞭，每鞭 0.4（同一人最多 1.0）、每鞭 +1 缚", "awake_cd": 6.0},
		{"key": "Z", "name": "缚仙索", "desc": "绫带直射 16 米（60 米/秒），缠住第一个人：0.4、+1 缚；他身上已经有缚 = 一把拽到身前 3 米（+0.3、硬直 0.5）。打空收绫 0.4 秒（不能出招、移动变慢）", "cd": 9.0, "mp": 0.0,
			"awake_name": "捆仙索", "awake": "捆仙索：缠住后把人吊到 5 米高、绕一圈、砸回地面（0.55 + 0.55）", "awake_cd": 8.0},
		{"key": "Q", "name": "流霞旋", "desc": "原地旋身 1.2 秒，两条绫甩成 4.5 米一圈：三下各 0.15（往外推），第一下 +1 缚；圈里飞来的东西拨开。转完收招 0.3 秒", "cd": 12.0, "mp": 0.0,
			"awake_name": "霞光万丈", "awake": "霞光万丈：旋身 1.8 秒、6.5 米，四下各 0.18、往里吸；拨开飞来的东西；收尾一圈 0.3", "awake_cd": 11.0},
		{"key": "R", "name": "飞天绫舞", "desc": "前摇 0.25 秒，沿镜头方向（有目标朝目标）滑翔突进 18 米：路线 2.2 米内 0.75、+1 缚；已经两层缚的被拖到终点放下（+0.2）。放完如果在空中，直接进飞天滑翔 1.5 秒", "cd": 15.0, "mp": 0.0,
			"awake_name": "天女散花", "awake": "终结「天女散花」：升空 6 米、身后展开九条绫（1.0 秒，地上 9 米预警圈），圈里的人全缠两层，然后九条绫一起往圈心拽 + 砸：1.8、破防、上挑。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
