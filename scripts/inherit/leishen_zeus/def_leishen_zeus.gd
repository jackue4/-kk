extends RefCounted
## 上古传承「雷神宙斯」（2026-12-07，帝阶 · 元素；设计 _tasks/inherit/leishen_zeus/DESIGN.md v2）：技能表 + 招式表。
## 按约定放在 scripts/inherit/leishen_zeus/：inherit_registry.gd 自动登记（名录 def 留空），号段 2440~2469，招式 / 姿势前缀 lz48_。
## 招式全是 show / proj + root + noghost：没有内建判定、没有内建的境界色画面（noghost 关掉起手的境界色残影；身上的境界色气场由 kit.aura_off 关），
##   判定走 kit.hit → _hit_one，位移、顿帧、镜头全归各模块。数值键（dmg kb stun gd stop trauma push swords）用不上也填 0，别缺键。
## 时间轴的数（hit / end / cancel）和 lz_ids.gd 是同一份：这里直接引用 IDS 的常量，改数只改 lz_ids。
## tier 一律 1（tier 0 的 show / proj 招判定前被近身轻击打到会进「拳劲对拼」：投矛、凝矛进对拼很怪）。
## 招式归哪个模块见 lz_ids.MOVE_OWNER；fx 标签 = 招式 id 去掉前缀（觉醒版四招和平时版同一个标签，模块按 id 分）。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")

const DUR := IDS.DUR
const CD := IDS.CD
const WEAK := IDS.WEAK

# 配色照抄 lz_pal.gd（def 是 const，调不了函数；lz_pal 改了这里跟着改）：平时 = 电青白（GLOW），觉醒 = 暖白淡金（GLOW_AW）；界面色取 MID / MID_AW
const BASE := Color(0.78, 0.88, 1.0)
const AWC := Color(1.0, 0.82, 0.45)
const UI := Color(0.5, 0.62, 0.85)
const UI_AW := Color(0.9, 0.6, 0.25)

const DEF := {
	"name": "雷神宙斯", "title": "上古传承",
	"glyph": "雷",
	"kit": "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd", "node": "LeishenZeusKit", "look": "res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd",
	"palette": {"base": BASE, "aw": AWC, "ui": UI, "ui_aw": UI_AW, "btn": BASE, "btn_aw": AWC},
	"desc": "雷神宙斯：18 秒里换一整套打法，背后悬着一把雷矛。"
		+ "普攻变成「雷霆五式」：翻身把雷矛踢出去（插中的敌人会麻痹）→ 再按攻，瞬间冲到他面前 → 拔矛连打五下 → 按攻把他踢飞、自己后撤 → 凝一把新的雷矛追射（按住攻可以多悬一会儿再放）。"
		+ "矛没踢中会插在地上：点攻冲过去拔，长按攻让它飞回手里。"
		+ "矛在手时按住攻 = 蓄力凝雷，分三档，松手射出，雷矛贯穿后劈向地面，留下一根雷桩；三档能破护体。"
		+ "空中闪现变成雷闪：瞬移 8 米，原地留一道 2 秒的雷影；出招时雷影会跟着掷出影矛，推着摇杆指向雷影再闪 = 闪回去。闪现回充加快。"
		+ "空战里「飞」键变成跳。结束后虚弱 1.5 秒，冷却 40 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lz48_awk",
	"cine_title": "雷神宙斯", "cine_sub": "神王雷霆", "cine_col": BASE, "cine_dur": IDS.INTRO_DUR, "cine_fx": "cine_fx",
	"touch": ["引", "步", "返", "钧"], "touch_awake": ["罚", "狱", "穹", "裁"],
	"moves": {
		# ---------- 登场 / 觉醒起手 ----------
		"lz48_eat": {"name": "雷神宙斯", "seq": "lz48_eat", "limb": "rh", "tier": 1, "hit": IDS.INTRO_PILLAR_AT, "chain": 99.0, "cancel": 1.8, "end": IDS.INTRO_DUR, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "eat"},
		"lz48_awk": {"aw": true, "name": "神王降世", "seq": "lz48_awk", "limb": "rh", "tier": 1, "hit": IDS.AWK_HIT, "chain": 99.0, "cancel": IDS.AWK_END, "end": IDS.AWK_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "awk"},
		# ---------- 普攻「雷霆五式」（lz_m1）----------
		# S1 翻踢掷矛：hit = 离脚（"s1" 的 on_proj）；沉身停留 / 转蓄力由 lz_m1 管
		"lz48_m1a": {"name": "翻踢掷矛", "seq": "lz48_m1a", "limb": "rf", "tier": 1, "hit": IDS.S1_LEAVE, "chain": 99.0, "cancel": IDS.S1_CANCEL, "end": IDS.S1_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "s1", "root": true, "noghost": true, "fx": "m1a"},
		# 追矛：压身 → 冲到矛边拔起（时长按距离，lz_m1 驱动位移、到位后自己接 S1）；全程无霸体无无敌
		"lz48_fetch": {"name": "追矛", "seq": "lz48_fetch", "limb": "rh", "tier": 1, "hit": IDS.FETCH_SINK + IDS.FETCH_MAX, "chain": 99.0, "cancel": 99.0, "end": IDS.FETCH_SINK + IDS.FETCH_MAX + 0.14, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "fetch"},
		# S2 雷蓄猛冲：蓄 0.24 + 冲 ≤ 0.16（hit = 最晚到位）；霸体；无伤害
		"lz48_m1b": {"name": "雷蓄猛冲", "seq": "lz48_m1b", "limb": "rh", "tier": 1, "hit": IDS.S2_CHARGE + IDS.S2_MAX, "chain": 99.0, "cancel": 99.0, "end": 0.60, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "m1b"},
		# S3 拔矛乱舞：五下的时刻在 IDS.S3_T（lz_m1 按时间轴自己判），hit = 第一下
		"lz48_m1c": {"name": "拔矛乱舞", "seq": "lz48_m1c", "limb": "rh", "tier": 1, "hit": 0.10, "chain": 99.0, "cancel": IDS.S3_CANCEL, "end": IDS.S3_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "m1c"},
		# S4 踢飞后撤：0.12 蹬中、0.12~0.30 后撤（故意不写 launch 键：击飞由 lz_m1 的命中包带）
		"lz48_m1d": {"name": "踢飞后撤", "seq": "lz48_m1d", "limb": "rf", "tier": 1, "hit": IDS.S4_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.S4_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "m1d"},
		# S5 雷殛弹射：真实时间 0.26 秒凝矛（子弹时间里 lz_m1 给 air._t 补差额），hit = 出手（"s5" 的 on_proj）；悬矛 = lz_m1 把 _t 按住
		"lz48_m1e": {"name": "雷殛弹射", "seq": "lz48_m1e", "limb": "rh", "tier": 1, "hit": IDS.S5_FORM, "chain": 99.0, "cancel": IDS.S5_CANCEL, "end": IDS.S5_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "s5", "root": true, "noghost": true, "fx": "m1e"},
		# ---------- 蓄力「凝雷 · 贯空」（lz_charge）：一条空壳长招，松手 = 把 air._t 拨到 hit；chg2 = 同一招带霸体（二档起换成它）----------
		"lz48_chg": {"name": "凝雷 · 贯空", "seq": "lz48_chg", "limb": "rh", "tier": 1, "hit": IDS.CHG_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.CHG_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "chg", "root": true, "noghost": true, "fx": "chg"},
		"lz48_chg2": {"name": "凝雷 · 贯空", "seq": "lz48_chg", "limb": "rh", "tier": 1, "hit": IDS.CHG_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.CHG_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "chg", "root": true, "armor": true, "noghost": true, "fx": "chg"},
		# ---------- 四招（lz_skills）----------
		"lz48_e": {"name": "掣电 · 引雷", "seq": "lz48_e", "limb": "rh", "tier": 1, "hit": IDS.E_HIT, "chain": 99.0, "cancel": 0.45, "end": IDS.E_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "e"},
		"lz48_z": {"name": "神速 · 雷光步", "seq": "lz48_z", "limb": "rh", "tier": 1, "hit": IDS.Z_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.Z_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "z"},
		"lz48_q": {"name": "雷返 · 埃癸斯", "seq": "lz48_q", "limb": "rh", "tier": 1, "hit": IDS.Q_STANCE, "chain": 99.0, "cancel": 99.0, "end": IDS.Q_STANCE + IDS.Q_RECOVER, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "q"},
		# R：后跃升高不带霸体、可打断
		"lz48_r": {"name": "雷霆万钧", "seq": "lz48_r", "limb": "rh", "tier": 1, "hit": IDS.R_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.R_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "r"},
		# ---------- 觉醒四招（E Z Q 归 lz_skills，R = 终结归 lz_final）----------
		"lz48_ae": {"aw": true, "name": "万钧 · 天罚", "seq": "lz48_e", "limb": "rh", "tier": 1, "hit": IDS.E_HIT, "chain": 99.0, "cancel": 0.45, "end": IDS.E_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "e"},
		"lz48_az": {"aw": true, "name": "千雷 · 瞬狱", "seq": "lz48_z", "limb": "rh", "tier": 1, "hit": IDS.AZ_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.AZ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "z"},
		"lz48_aq": {"aw": true, "name": "天穹 · 雷返", "seq": "lz48_q", "limb": "rh", "tier": 1, "hit": IDS.AQ_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.AQ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "q"},
		# 终结「神王裁决」：一条长招接住玩家（hit = 到时自动掷；提前掷 = lz_final 把 air._t 拨到 hit）；全程霸体 + lz_final 给无敌
		"lz48_ar": {"aw": true, "name": "神王裁决", "seq": "lz48_fin_rise", "limb": "rh", "tier": 1, "hit": IDS.FIN_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.FIN_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "fin", "root": true, "armor": true, "noghost": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "掣电 · 引雷", "cd": IDS.E_CD, "mp": 0.0,
			"desc": "对场上每个锚点（插出去的雷矛、每根雷桩）各落一道天雷，先亮 0.5 秒预警圈。没有锚点就劈锁定目标的脚下。主落点 1.2，其余每处 0.6；身上插着矛的敌人多吃 0.3 并继续麻痹。雷矛被劈之后自己飞回手里。",
			"awake_name": "万钧 · 天罚", "awake_cd": IDS.E_CD,
			"awake": "每个锚点三连落雷，一圈比一圈大，锚点之间还会拉出雷墙。主落点 1.0 + 0.5 + 0.5，其余每下 0.5，穿过雷墙 0.5。"},
		{"key": "Z", "name": "神速 · 雷光步", "cd": IDS.Z_CD, "mp": 0.0,
			"desc": "下沉蓄势 0.2 秒，化成雷光连闪三段（每段约 6 米），到终点一记突刺 0.9。雷矛不在手时先把它召回来再刺（0.7）。起点留一道雷影。",
			"awake_name": "千雷 · 瞬狱", "awake_cd": IDS.Z_CD,
			"awake": "先亮出五个落点，再绕着目标连斩五段，每段 0.35，打完回到出发的位置。"},
		{"key": "Q", "name": "雷返 · 埃癸斯", "cd": IDS.Q_CD, "mp": 0.0,
			"desc": "摆 0.7 秒架势，引一道天雷劈在自己身周 3 米（0.6）。架势里挨打 = 这一下不算数，瞬间闪到对方身后反击 0.5 并麻痹他。破防的招式能打穿架势。",
			"awake_name": "天穹 · 雷返", "awake_cd": IDS.Q_CD,
			"awake": "能反制的时间更长；引来的天雷变成 7 米的三连，每道 0.8。"},
		{"key": "R", "name": "雷霆万钧", "cd": IDS.R_CD, "mp": 0.0,
			"desc": "后跃升空，在头顶凝出一把 6 米巨矛掷向落点：地上先亮 5 米预警圈，0.65 秒后砸下，1.6 并把人震飞，砸出大坑。巨矛留在原地成为雷桩 6 秒。升空时没有霸体，会被打断。",
			"awake_name": "神王裁决", "awake_cd": 3.0, "finisher": true,
			"awake": "终结：升到半空举起 14 米的巨矛，用摇杆移动地上的落点圈（最多 2 秒，再按一次立刻掷出）。矛身 1.4 + 落地冲击 1.6，场上的雷桩和雷影会一起引爆、每个再补 0.3。放完觉醒和传承一起结束。"},
	],
}
