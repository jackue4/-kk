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
	"desc": "雷神宙斯：18 秒里换一整套远程打法，雷矛一直悬在背后，手里掷出去的全是现凝的雷矢。"
		+ "普攻变成「雷矢五连」：主矛带着陪射的小矛 → 左右手连掷 → 一把七支成扇 → 朝天一掷、目标头顶张开雷印落下一阵矛 → 凝一杆大雷枪掷出去，命中处炸开一大圈。雷矢会追人，出手时还能慢慢挪。"
		+ "【千矛】打出去的雷矛会插在场上（最多 24 支、10 秒）：大雷枪和蓄力飞矛落地让它们连锁共振；雷遁把它们全拔起来追射；天雷阵顺着它们导电；万矛神罚把它们吸上天喂给巨矛。"
		+ "任何一段按住攻 = 蓄力凝雷，分三档，松手射出，雷矛贯穿后劈向地面，留下一根雷桩；三档能破护体。"
		+ "四招全是远程：雷门连珠（再按一次 = 神罚炮）、后翻散华接万矛归宗、天雷阵、万矛神罚。"
		+ "空中闪现变成雷闪：瞬移 8 米，原地留一道 2 秒的雷影；出招时雷影会跟着掷出影矛，推着摇杆指向雷影再闪 = 闪回去。闪现回充加快。"
		+ "空战里能跳（手机上多一颗跳键）。结束后虚弱 1.5 秒，冷却 40 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lz48_awk",
	"cine_title": "雷神宙斯", "cine_sub": "神王雷霆", "cine_col": BASE, "cine_dur": IDS.INTRO_DUR, "cine_fx": "cine_fx",
	"touch": ["门", "遁", "阵", "矛"], "touch_awake": ["罚", "散", "狱", "裁"],
	"moves": {
		# ---------- 登场 / 觉醒起手 ----------
		"lz48_eat": {"name": "雷神宙斯", "seq": "lz48_eat", "limb": "rh", "tier": 1, "hit": IDS.INTRO_PILLAR_AT, "chain": 99.0, "cancel": 1.8, "end": IDS.INTRO_DUR, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "eat"},
		"lz48_awk": {"aw": true, "name": "神王降世", "seq": "lz48_awk", "limb": "rh", "tier": 1, "hit": IDS.AWK_HIT, "chain": 99.0, "cancel": IDS.AWK_END, "end": IDS.AWK_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "awk"},
		# ---------- 老普攻「雷霆五式」（lz_m1；2026-12-14 起只有 lz48_m1a 还在用，其余留着备改回）----------
		# S1 翻踢掷矛：hit = 离脚（"s1" 的 on_proj）；沉身停留 / 转蓄力由 lz_m1 管
		# 2026-12-14 全远程重构（DESIGN_v3_ranged.md）：一段换成「掷雷」。id 还叫 lz48_m1a —— 蓄力模块（lz_charge.start）只认这个 id 从预备里转蓄力。
		# 要改回老的「雷霆五式」：把下面这条换回注释里的老条目，并把 lz_ids.SCRIPTS 的 "m1" / "skills" 指回 lz_m1.gd / lz_skills.gd。
		#   "lz48_m1a": {"name": "翻踢掷矛", "seq": "lz48_m1a", "limb": "rf", "tier": 1, "hit": IDS.S1_LEAVE, "chain": 99.0, "cancel": IDS.S1_CANCEL, "end": IDS.S1_END, "next": "", …同下… "proj": "s1", "root": true, "noghost": true, "fx": "m1a"},
		"lz48_m1a": {"name": "掷雷", "seq": "lz48_n1", "limb": "rh", "tier": 1, "hit": IDS.RN_T[0][0], "chain": 99.0, "cancel": IDS.RN_CANCEL[0], "end": IDS.RN_END[0], "next": "",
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
		# ---------- 普攻「雷矢五连」（lz_m1r；一段 = 上面的 lz48_m1a）：hit = 这一段第一支出手（on_proj），其余几支 lz_m1r 按 IDS.RN_T 自己出 ----------
		"lz48_n2": {"name": "连掷", "seq": "lz48_n2", "limb": "rh", "tier": 1, "hit": IDS.RN_T[1][0], "chain": 99.0, "cancel": IDS.RN_CANCEL[1], "end": IDS.RN_END[1], "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "n2", "root": true, "noghost": true, "fx": "n2"},
		"lz48_n3": {"name": "散华", "seq": "lz48_n3", "limb": "rh", "tier": 1, "hit": IDS.RN_T[2][0], "chain": 99.0, "cancel": IDS.RN_CANCEL[2], "end": IDS.RN_END[2], "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "n3", "root": true, "noghost": true, "fx": "n3"},
		"lz48_n4": {"name": "落雷", "seq": "lz48_n4", "limb": "rh", "tier": 1, "hit": IDS.RN_T[3][0], "chain": 99.0, "cancel": IDS.RN_CANCEL[3], "end": IDS.RN_END[3], "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "n4", "root": true, "noghost": true, "fx": "n4"},
		"lz48_n5": {"name": "贯雷", "seq": "lz48_n5", "limb": "rh", "tier": 1, "hit": IDS.RN_T[4][0], "chain": 99.0, "cancel": IDS.RN_CANCEL[4], "end": IDS.RN_END[4], "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "n5", "root": true, "noghost": true, "fx": "n5"},
		# ---------- 四招（lz_skr）：全是原地出手的空壳招，判定 / 位移 / 画面归 lz_skr（Z 的后翻由它写速度）；觉醒版同一套动作 ----------
		"lz48_re": {"name": "雷门 · 连珠", "seq": "lz48_re", "limb": "rh", "tier": 1, "hit": IDS.RE_HIT, "chain": 99.0, "cancel": IDS.RE_CANCEL, "end": IDS.RE_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "re"},
		"lz48_rz": {"name": "雷遁 · 散华", "seq": "lz48_rz", "limb": "rh", "tier": 1, "hit": IDS.RZ_HIT, "chain": 99.0, "cancel": IDS.RZ_CANCEL, "end": IDS.RZ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "rz"},
		"lz48_rq": {"name": "天雷阵", "seq": "lz48_rq", "limb": "rh", "tier": 1, "hit": IDS.RQ_HIT, "chain": 99.0, "cancel": IDS.RQ_CANCEL, "end": IDS.RQ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "rq"},
		"lz48_rr": {"name": "万矛 · 神罚", "seq": "lz48_rr", "limb": "rh", "tier": 1, "hit": IDS.RR_HIT, "chain": 99.0, "cancel": IDS.RR_CANCEL, "end": IDS.RR_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "rr"},
		"lz48_rae": {"aw": true, "name": "五门 · 天罚", "seq": "lz48_re", "limb": "rh", "tier": 1, "hit": IDS.RE_HIT, "chain": 99.0, "cancel": IDS.RE_CANCEL, "end": IDS.RE_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "re"},
		"lz48_raz": {"aw": true, "name": "千雷 · 散华", "seq": "lz48_rz", "limb": "rh", "tier": 1, "hit": IDS.RZ_HIT, "chain": 99.0, "cancel": IDS.RZ_CANCEL, "end": IDS.RZ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "rz"},
		"lz48_raq": {"aw": true, "name": "天穹 · 雷狱", "seq": "lz48_rq", "limb": "rh", "tier": 1, "hit": IDS.RQ_HIT, "chain": 99.0, "cancel": IDS.RQ_CANCEL, "end": IDS.RQ_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "noghost": true, "fx": "rq"},
		# ---------- 蓄力「凝雷 · 贯空」（lz_charge）：一条空壳长招，松手 = 把 air._t 拨到 hit；chg2 = 同一招带霸体（二档起换成它）----------
		"lz48_chg": {"name": "凝雷 · 贯空", "seq": "lz48_chg", "limb": "rh", "tier": 1, "hit": IDS.CHG_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.CHG_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "chg", "root": true, "noghost": true, "fx": "chg"},
		"lz48_chg2": {"name": "凝雷 · 贯空", "seq": "lz48_chg", "limb": "rh", "tier": 1, "hit": IDS.CHG_HIT, "chain": 99.0, "cancel": 99.0, "end": IDS.CHG_END, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"proj": "chg", "root": true, "armor": true, "noghost": true, "fx": "chg"},
		# ---------- 老四招（lz_skills；2026-12-14 起不用了，留着备改回）----------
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
		{"key": "E", "name": "雷门 · 连珠", "cd": IDS.E_CD, "mp": 0.0,
			"desc": "在头顶张开三道雷门，十二支雷矢连珠射向目标（会追人），每支 0.1；最后三支是重矢，命中处各炸一圈（0.2）。射完门不散，跟着人 5 秒，普攻每一段门都跟着射一轮（每支 0.05）。门还开着时再按一次 = 神罚炮：雷门收成炮口，蓄 0.42 秒轰出一道粗雷柱（六跳、每跳 0.1），尽头再炸一圈（0.35）。",
			"awake_name": "五门 · 天罚", "awake_cd": IDS.E_CD,
			"awake": "五道雷门一起开，二十支雷矢轮着射，每支 0.1；每道门最后一支重矢各炸一圈（0.2）。"},
		{"key": "Z", "name": "雷遁 · 散华", "cd": IDS.Z_CD, "mp": 0.0,
			"desc": "脚下炸开一圈雷把贴身的敌人震飞（4.5 米，0.4），同时往后翻出去（推着摇杆 = 往摇杆方向），半空甩出七支成扇的雷矢，各自落点炸一小圈（每支 0.3，同一个人最多吃两支）。落地后场上的雷矛全部拔起、悬成一圈依次追射（每支 0.07，最多吃八支；打真人四支），最后炸一圈（0.3）。",
			"awake_name": "千雷 · 散华", "awake_cd": IDS.Z_CD,
			"awake": "震开的圈更大（6 米），甩出九支（同一个人最多三支），每个落点随后再落一道雷（0.15）。"},
		{"key": "Q", "name": "天雷阵", "cd": IDS.Q_CD, "mp": 0.0,
			"desc": "在目标脚下铺开 6 米的雷圈、天上亮起雷印，圈里连落十道天雷：追着圈里的人劈，落点先亮一下再劈（每道 0.22，同一个人最多四道），最后圈心一道大的（0.6，震飞并麻痹）。场上的雷桩各引一道，插着的雷矛会跟着导电（每下 0.05，最多四下）。放完就能动。",
			"awake_name": "天穹 · 雷狱", "awake_cd": IDS.Q_CD,
			"awake": "雷圈变成 8 米，十八道天雷（同一个人最多六道），收尾连落三道大的。"},
		{"key": "R", "name": "万矛 · 神罚", "cd": IDS.R_CD, "mp": 0.0,
			"desc": "身后凝出十四支雷矛展开成翼，齐射成弧线落进目标周围 5 米（每支 0.12，同一个人最多六支）；场上的雷矛全部升天喂给巨矛，巨矛悬住一下再砸下来，6 米内 1.1（每吸一支多 0.04，最多十支）并把人震飞、砸出大坑，再往外刺出三圈矛林（每圈 0.12，最多吃两下），矛林留在场上接着联动。凝矛的 0.44 秒里没有霸体，被打断矛翼就散了。",
			"awake_name": "神王裁决", "awake_cd": 3.0, "finisher": true,
			"awake": "终结：升到半空举起 14 米的巨矛，用摇杆移动地上的落点圈（最多 2 秒，再按一次立刻掷出）。矛身 1.4 + 落地冲击 1.6，场上的雷桩和雷影会一起引爆、每个再补 0.3。放完觉醒和传承一起结束。"},
	],
}
