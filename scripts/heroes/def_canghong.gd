extends RefCounted
## 英雄「苍鸿」（剑修）的整张表（2026-11-25 TSB 式重做：藏锋 / 拔剑术 + 剑痕引爆）。字段说明见 hero_defs.gd 文件头、def_zhenyue.gd 文件头。
##
## 打法循环「先划后爆」：
##   · 剑痕：每一剑命中在对手身上留一道悬着的细白青剑痕（上限 5 道、觉醒 8 道；6 秒不补就散）。招式的 marks 字段 = 这一下留几道（缺省 1）。
##   · 归剑：M1 第四段 / 落英收尾 / 听风反斩之后 / 剑域收势 / 一线天 —— 剑一振、转过身去背在身后定住半拍，目标身上所有剑痕依次炸亮、一起结算：
##     每道 0.25 单位；3 道以上把人炸飞（算重击）；满痕再加 0.25。护体能拨开没满 3 道的（当飞来的东西算），所以身上痕多了该拉开 / 防。
##     归剑定住的半拍里自己挨了打（硬直 / 被打飞）就炸不出来，剑痕留着。
##   · M1 四段（2026-12-14 照参考视频重做，连上顿帧约 4.2 秒一套）：起 0.85（两下）→ 承 1.25（三下）→ 转·万剑 2.5（十二柄飞剑逐柄结算 1.7 + 御剑回旋斩 0.8）
##     → 合·归剑 2.4（上挑 0.3 + 俯冲砸落 0.75 + 八柄剑雨 1.0 + 回旋斩 0.35）= 7.0 单位，途中留 5 道剑痕，收尾归剑引爆 1.5 = 8.5 单位。
##     老的四段是 2.0 + 归剑 1.0 = 3.0 单位 / 约 1.55 秒 ≈ 1.9 单位每秒；新的 ≈ 2.0（秒伤持平）。多段的时间轴和判定在 heroes/cg_m1.gd。
## 四个技能 2026-12-14 重做（无限剑气 / 剑盾 / 断空 / 无量剑海，觉醒 R = 一剑开天门）：判定和画面在 kit_canghong3.gd（kit_canghong2.gd 的子类）。
## 画面（斩击的弧光、剑痕）都在 kit_canghong2.gd；招式的 arc 字段 = 这一斩的弧光用哪个预设（见那边的 ARCS）。
## 故意不写 class_name。

const CYAN := Color(0.45, 0.85, 1.0)

const DEF := {
	"name": "苍鸿", "title": "剑修",
	"desc": "藏锋不露的拔剑修士：每一剑在对手身上留一道剑痕，归剑的那一刻所有剑痕一起炸开；远了连放剑气，大招唤出漫天飞剑。觉醒「赤霄」剑光转赤，终结一剑开天门。",
	"skin": "aladeng", "blade": "sword", "blade_always": true, "volley": false, "no_swords": true,
	"sword_col": Color(0.2, 0.26, 0.48), "sword_glow": CYAN, "sword_scale": 1.15,
	"art": 1, "flair": 1,
	"chain": ["cg1", "cg2", "cg3", "cg4"], "chain_awake": ["ca1", "ca2", "ca3", "ca4"],
	"juggle": ["kj1", "kj2", "kj3"],
	"derive": {"up": "kd_up", "down": "kd_dn", "side": "kd_fl"},
	"counter": "k_vc", "dash_move": "k_dash",
	"smash": {
		"fwd": {"name": "破山斩", "seq": "ck_sm", "hit": 0.055, "end": 0.5, "limb": "sw", "spd": 42.0},
		"up": {"name": "挑天", "seq": "ck_up", "hit": 0.11, "end": 0.56, "limb": "sw", "spd": 36.0},
		"down": {"name": "坠岳", "seq": "ck_dn", "hit": 0.12, "end": 0.56, "limb": "sw", "spd": 50.0},
	},
	"pose_map": {"f_idle": "cg_idle", "f_guard": "cg_guard", "f_chg": "cg_chg", "ck_parry": "cg_parry"},
	"awake_dur": 16.0, "awake_move": "cg_awk",
	"parry_move": "cg_ctr",
	"moves": {
		# ---- M1 四段（2026-12-14 照负责人给的参考视频重做；编排在 heroes/cg_m1.gd，设计在 _tasks/sword_m1/DESIGN.md）----
		#   起（双燕）上撩 + 转身下劈 · 承（掠影）两道横扫 + 贯屏斜斩 · 转（万剑朝宗）飞剑齐射 + 御剑回旋斩 · 合（天坠归剑）上挑 → 腾空 → 俯冲砸落 → 剑雨 → 回旋斩归剑
		# 表里的 hit / dmg 只是每段的第一下（一、二段走拳脚判定）；后面的多段由编排器照招式时钟自己判，合计写在 dmg_more（只给总览 / 自检算总量）。
		# 三、四段是「放东西」的招（proj：人不吸过去），走位交给编排器（kdrive，air_melee._tick_attack 每帧问 kit.move_drive）。
		# marks 0 = 剑痕由编排器在指定的那几下留（一套正好 5 道）。改时间轴时两边一起改：这里的 hit / chain / end ↔ cg_m1.gd 顶上的 S1_ ~ S4_。
		"cg1": {"name": "起", "seq": "cgs1", "hit": 0.09, "chain": 0.32, "cancel": 0.2, "end": 0.56, "next": "cg2",
			"dmg": 0.4, "dmg_more": 0.45, "kb": 1.5, "stun": 0.6, "gd": 1.0, "stop": 0.045, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0, "pstun": 0.4,
			"reach": 0.5, "marks": 0, "fx": "m1x"},
		"cg2": {"name": "承", "seq": "cgs2", "hit": 0.1, "chain": 0.46, "cancel": 0.3, "end": 0.72, "next": "cg3", "lunge": true, "kdrive": true,
			"dmg": 0.3, "dmg_more": 0.95, "kb": 1.0, "stun": 0.7, "gd": 1.0, "stop": 0.04, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0, "pstun": 0.45,
			"reach": 0.7, "marks": 0, "fx": "m1x"},
		"cg3": {"name": "转·万剑", "seq": "cgs3", "hit": 0.4, "chain": 1.0, "cancel": 0.5, "end": 1.3, "next": "cg4", "proj": "m3", "kdrive": true,
			"dmg": 0.0, "dmg_more": 2.5, "kb": 0.0, "stun": 0.6, "gd": 1.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "pstun": 0.4,
			"marks": 0, "fx": "m1x"},
		"cg4": {"name": "合·归剑", "seq": "cgs4", "hit": 0.1, "chain": 99.0, "cancel": 0.7, "end": 1.5, "next": "", "proj": "m4", "kdrive": true,
			"dmg": 0.0, "dmg_more": 2.4, "kb": 0.0, "stun": 0.8, "gd": 1.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "pstun": 0.6,
			"marks": 0, "fx": "m1x"},
		# ---- 觉醒 M1「赤霄」：同一套四段，剑光转赤红 + 墨黑、飞剑多两柄、剑气多够 1.2 米（编排器按招式名 ca 开头认觉醒）----
		"ca1": {"name": "赤霄·起", "seq": "cgs1", "hit": 0.09, "chain": 0.32, "cancel": 0.2, "end": 0.56, "next": "ca2",
			"dmg": 0.4, "dmg_more": 0.45, "kb": 1.5, "stun": 0.6, "gd": 1.0, "stop": 0.045, "limb": "sw", "tier": 0, "trauma": 0.17, "push": 0.03, "swords": 0, "pstun": 0.4,
			"reach": 1.7, "marks": 0, "fx": "m1x"},
		"ca2": {"name": "赤霄·承", "seq": "cgs2", "hit": 0.1, "chain": 0.46, "cancel": 0.3, "end": 0.72, "next": "ca3", "lunge": true, "kdrive": true,
			"dmg": 0.3, "dmg_more": 0.95, "kb": 1.0, "stun": 0.7, "gd": 1.0, "stop": 0.04, "limb": "sw", "tier": 0, "trauma": 0.17, "push": 0.03, "swords": 0, "pstun": 0.45,
			"reach": 1.7, "marks": 0, "fx": "m1x"},
		"ca3": {"name": "赤霄·万剑", "seq": "cgs3", "hit": 0.4, "chain": 1.0, "cancel": 0.5, "end": 1.3, "next": "ca4", "proj": "m3", "kdrive": true,
			"dmg": 0.0, "dmg_more": 2.5, "kb": 0.0, "stun": 0.6, "gd": 1.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "pstun": 0.4,
			"marks": 0, "fx": "m1x"},
		"ca4": {"name": "赤霄·归剑", "seq": "cgs4", "hit": 0.1, "chain": 99.0, "cancel": 0.7, "end": 1.5, "next": "", "proj": "m4", "kdrive": true,
			"dmg": 0.0, "dmg_more": 2.4, "kb": 0.0, "stun": 0.8, "gd": 1.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "pstun": 0.6,
			"marks": 0, "fx": "m1x"},
		# ---- 方向派生（第二斩起）：前 = 挑空 · 后 = 下劈 · 左右 = 绕身斩 ----
		"kd_up": {"name": "挑空", "seq": "ck_up", "hit": 0.11, "chain": 99.0, "cancel": 0.24, "end": 0.5, "next": "",
			"dmg": 0.9, "kb": 31.0, "stun": 0.9, "gd": 2.0, "stop": 0.1, "limb": "sw", "tier": 1, "trauma": 0.34, "push": 0.07, "swords": 0,
			"launch": "up", "reach": 0.5, "arc": 4, "fx": "c"},
		"kd_dn": {"name": "下劈", "seq": "ck_dn", "hit": 0.12, "chain": 99.0, "cancel": 0.24, "end": 0.52, "next": "",
			"dmg": 1.0, "kb": 40.0, "stun": 0.9, "gd": 2.0, "stop": 0.1, "limb": "sw", "tier": 1, "trauma": 0.36, "push": 0.07, "swords": 0,
			"launch": "down", "reach": 0.5, "arc": 5, "fx": "c"},
		"kd_fl": {"name": "绕身斩", "seq": "cg2", "hit": 0.12, "chain": 0.26, "cancel": 0.22, "end": 0.52, "next": "cg4",
			"dmg": 0.85, "kb": 6.0, "stun": 0.75, "gd": 0.0, "stop": 0.08, "limb": "sw", "tier": 1, "trauma": 0.28, "push": 0.05, "swords": 0,
			"heavy": false, "rear": true, "mp": 4.0, "reach": 0.5, "arc": 1, "fx": "c"},
		# ---- 空中连击 / 瞬身反击 / 冲刺攻击 ----
		"kj1": {"name": "追斩·截", "seq": "cg_f1", "hit": 0.06, "chain": 0.16, "cancel": 0.13, "end": 0.38, "next": "kj2",
			"dmg": 0.4, "kb": 2.0, "stun": 0.62, "gd": 0.0, "stop": 0.05, "limb": "sw", "tier": 0, "trauma": 0.2, "push": 0.04, "swords": 0, "arc": 0, "fx": "c"},
		"kj2": {"name": "追斩·连", "seq": "cg_f2", "hit": 0.06, "chain": 0.16, "cancel": 0.13, "end": 0.38, "next": "kj3",
			"dmg": 0.4, "kb": 2.0, "stun": 0.62, "gd": 0.0, "stop": 0.05, "limb": "sw", "tier": 0, "trauma": 0.2, "push": 0.04, "swords": 0, "arc": 1, "fx": "c"},
		"kj3": {"name": "追斩·旋", "seq": "cg3", "hit": 0.13, "chain": 0.25, "cancel": 0.2, "end": 0.5, "next": "",
			"dmg": 0.6, "kb": 3.0, "stun": 0.7, "gd": 0.0, "stop": 0.07, "limb": "sw", "tier": 1, "trauma": 0.26, "push": 0.05, "swords": 0, "arc": 2, "fx": "c"},
		"k_vc": {"name": "瞬身反斩", "seq": "ck_sm", "hit": 0.06, "chain": 99.0, "cancel": 0.24, "end": 0.46, "next": "",
			"dmg": 1.6, "kb": 34.0, "stun": 1.0, "gd": 0.0, "stop": 0.13, "limb": "sw", "tier": 1, "trauma": 0.45, "push": 0.1, "swords": 0,
			"launch": "fwd", "brk": true, "arc": 5, "fx": "c"},
		"k_dash": {"name": "破风刺", "seq": "ck_th", "hit": 0.09, "chain": 0.22, "cancel": 0.2, "end": 0.5, "next": "cg3",
			"dmg": 1.1, "kb": 15.0, "stun": 0.8, "gd": 3.0, "stop": 0.1, "limb": "sw", "tier": 1, "trauma": 0.36, "push": 0.08, "swords": 0, "reach": 0.6},
		# ---- 蓄力（2026-11-25 第五轮，用户：「蓄力的时候是释放一个光刀飞出去，不要复用之前的蓄力重击」）：长按「攻」蓄力，松手原地挥一剑、
		#      放一道飞出去的光刀（判定和画面在技能脚本 on_proj("cs")）。松手时的方向照旧：不推 = 平斩（击退）· 前 / 跳 = 上挑 · 后 = 下劈 ----
		"cg_cs_f": {"name": "蓄·断空", "seq": "cg_cs", "hit": 0.1, "chain": 99.0, "cancel": 0.34, "end": 0.56, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.3, "push": 0.07, "swords": 0,
			"proj": "cs", "fx": "w"},
		"cg_cs_u": {"name": "蓄·挑月", "seq": "cg_w2", "hit": 0.1, "chain": 99.0, "cancel": 0.34, "end": 0.56, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.3, "push": 0.07, "swords": 0,
			"proj": "cs", "fx": "w"},
		"cg_cs_d": {"name": "蓄·坠星", "seq": "cg_w3", "hit": 0.13, "chain": 99.0, "cancel": 0.36, "end": 0.58, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.3, "push": 0.07, "swords": 0,
			"proj": "cs", "fx": "w"},
		# ---- E 飞光（2026-11-25 第三轮，用户：「E技能改为释放刀光，远程工作，最多可以连续攻击3下，觉醒后6次」）：
		#      每按一下挥一剑、放一道飞出去的刀光（判定和画面在技能脚本 on_proj("w")），三下各是一个架势：横 → 逆 → 纵 ----
		"cg_w1": {"name": "飞光·横", "seq": "cg_w1", "hit": 0.1, "chain": 99.0, "cancel": 0.24, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.14, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_w2": {"name": "飞光·逆", "seq": "cg_w2", "hit": 0.1, "chain": 99.0, "cancel": 0.24, "end": 0.46, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.14, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_w3": {"name": "飞光·纵", "seq": "cg_w3", "hit": 0.13, "chain": 99.0, "cancel": 0.3, "end": 0.54, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.22, "push": 0.05, "swords": 0,
			"proj": "w", "fx": "w"},
		# 觉醒 E 赤霄：六下，一下一个架势（旋 → 掠 → 逆 → 落 → 纵 → 藏锋拔剑放交叉的两道）
		"cg_x1": {"name": "赤霄·旋", "seq": "cg_x1", "hit": 0.11, "chain": 99.0, "cancel": 0.22, "end": 0.44, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_x2": {"name": "赤霄·掠", "seq": "cg_x2", "hit": 0.09, "chain": 99.0, "cancel": 0.2, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_x3": {"name": "赤霄·逆", "seq": "cg_x3", "hit": 0.09, "chain": 99.0, "cancel": 0.2, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_x4": {"name": "赤霄·落", "seq": "cg_x4", "hit": 0.09, "chain": 99.0, "cancel": 0.2, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_x5": {"name": "赤霄·纵", "seq": "cg_x5", "hit": 0.1, "chain": 99.0, "cancel": 0.22, "end": 0.44, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.18, "push": 0.04, "swords": 0,
			"proj": "w", "fx": "w"},
		"cg_x6": {"name": "赤霄·断", "seq": "cg_x6", "hit": 0.26, "chain": 99.0, "cancel": 0.5, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.34, "push": 0.08, "swords": 0,
			"proj": "w", "fx": "w"},
		# （下面的惊鸿 / 瞬狱是第二轮的 E，第三轮换成飞光之后不再用；表留着，老的自检还按名字查它们）
		# ---- E 惊鸿：藏锋蓄势 0.13 秒 → 一剑平掠，14 米内穿到对手身后（1.0，短硬直），留两道剑痕 ----
		"cg_jh": {"name": "惊鸿", "seq": "cg_jh", "hit": 0.24, "chain": 99.0, "cancel": 0.42, "end": 0.6, "next": "",
			"dmg": 1.0, "kb": 4.0, "stun": 0.7, "gd": 2.0, "stop": 0.09, "limb": "sw", "tier": 0, "trauma": 0.32, "push": 0.06, "swords": 0,
			"heavy": false, "lunge": true, "lunge_v": 110.0, "pass": true, "reach": 0.9, "dash_at": 0.13, "pstun": 0.6, "marks": 2, "arc": 6, "fx": "jh"},
		# 觉醒 E 瞬狱：连着三次穿身斩（各 0.6，自动接），每次一道剑痕
		"cg_sy1": {"name": "瞬狱·一", "seq": "cg_sy", "hit": 0.12, "chain": 0.2, "cancel": 0.3, "end": 0.42, "next": "cg_sy2",
			"dmg": 0.6, "kb": 4.0, "stun": 0.6, "gd": 2.0, "stop": 0.05, "limb": "sw", "tier": 0, "trauma": 0.26, "push": 0.05, "swords": 0,
			"heavy": false, "lunge": true, "lunge_v": 110.0, "pass": true, "reach": 0.9, "auto": true, "arc": 6, "fx": "jh"},
		"cg_sy2": {"name": "瞬狱·二", "seq": "cg_sy", "hit": 0.11, "chain": 0.2, "cancel": 0.3, "end": 0.42, "next": "cg_sy3",
			"dmg": 0.6, "kb": 4.0, "stun": 0.6, "gd": 2.0, "stop": 0.05, "limb": "sw", "tier": 0, "trauma": 0.26, "push": 0.05, "swords": 0,
			"heavy": false, "lunge": true, "lunge_v": 110.0, "pass": true, "reach": 0.9, "auto": true, "arc": 6, "fx": "jh"},
		"cg_sy3": {"name": "瞬狱·终", "seq": "cg_sy", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.52, "next": "",
			"dmg": 0.6, "kb": 5.0, "stun": 0.8, "gd": 2.0, "stop": 0.09, "limb": "sw", "tier": 0, "trauma": 0.34, "push": 0.07, "swords": 0,
			"heavy": false, "lunge": true, "lunge_v": 110.0, "pass": true, "reach": 0.9, "pstun": 0.6, "arc": 6, "fx": "jh"},
		# ---- Z 听风：招架成功后闪到对手身后的那一斩（0.8，两道剑痕，卸掉护体），随后归剑引爆（技能脚本接）----
		"cg_ctr": {"name": "听风·反斩", "seq": "cg_f2", "hit": 0.06, "chain": 99.0, "cancel": 0.3, "end": 0.4, "next": "",
			"dmg": 0.8, "kb": 2.0, "stun": 0.95, "gd": 0.0, "stop": 0.12, "limb": "sw", "tier": 1, "trauma": 0.4, "push": 0.08, "swords": 0,
			"heavy": false, "brk": true, "pstun": 0.8, "reach": 0.8, "marks": 2, "arc": 1, "fx": "ctr"},
		# 归剑（单独的收势：听风 / 剑域 / 落英之后）：只摆姿势，剑痕在定住之后炸
		"cg_gj": {"name": "归剑", "seq": "cg_gj", "hit": 0.06, "chain": 99.0, "cancel": 0.32, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "gj"},
		# ---- Q 裂空：隔空一挑；0.42 秒后对手那个位置凭空裂开三道斩痕（判定和画面在技能脚本）。觉醒 = 天裂 ----
		"cg_lk": {"name": "裂空", "seq": "cg_lk", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.1, "push": 0.02, "swords": 0,
			"proj": "lk", "arc": 4, "fx": "lk"},
		"cg_tl": {"name": "天裂", "seq": "cg_lk", "hit": 0.16, "chain": 99.0, "cancel": 0.36, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.2, "push": 0.04, "swords": 0,
			"proj": "tl", "arc": 4, "fx": "lk"},
		# ---- R 落英：绕着对手五次闪身斩（各 0.1、各留一道剑痕），落定归剑（五痕齐爆 1.5），合计 2.0 ----
		"cg_ly1": {"name": "落英", "seq": "cg_f1", "hit": 0.06, "chain": 0.13, "cancel": 0.5, "end": 0.3, "next": "cg_ly2",
			"dmg": 0.1, "kb": 0.5, "stun": 0.5, "gd": 0.6, "stop": 0.02, "limb": "sw", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"auto": true, "reach": 0.8, "arc": 0, "fx": "ly"},
		"cg_ly2": {"name": "落英", "seq": "cg_f2", "hit": 0.06, "chain": 0.13, "cancel": 0.5, "end": 0.3, "next": "cg_ly3",
			"dmg": 0.1, "kb": 0.5, "stun": 0.5, "gd": 0.6, "stop": 0.02, "limb": "sw", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"auto": true, "reach": 0.8, "arc": 1, "fx": "ly"},
		"cg_ly3": {"name": "落英", "seq": "cg_f1", "hit": 0.06, "chain": 0.13, "cancel": 0.5, "end": 0.3, "next": "cg_ly4",
			"dmg": 0.1, "kb": 0.5, "stun": 0.5, "gd": 0.6, "stop": 0.02, "limb": "sw", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"auto": true, "reach": 0.8, "arc": 5, "fx": "ly"},
		"cg_ly4": {"name": "落英", "seq": "cg_f2", "hit": 0.06, "chain": 0.13, "cancel": 0.5, "end": 0.3, "next": "cg_ly5",
			"dmg": 0.1, "kb": 0.5, "stun": 0.5, "gd": 0.6, "stop": 0.02, "limb": "sw", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0,
			"auto": true, "reach": 0.8, "arc": 4, "fx": "ly"},
		"cg_ly5": {"name": "落英", "seq": "cg_f1", "hit": 0.06, "chain": 0.14, "cancel": 0.5, "end": 0.3, "next": "cg_ly6",
			"dmg": 0.1, "kb": 0.5, "stun": 0.7, "gd": 0.6, "stop": 0.03, "limb": "sw", "tier": 0, "trauma": 0.14, "push": 0.02, "swords": 0,
			"auto": true, "reach": 0.8, "pstun": 0.6, "arc": 1, "fx": "ly"},
		"cg_ly6": {"name": "落英·归剑", "seq": "cg_gj", "hit": 0.06, "chain": 99.0, "cancel": 0.32, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "lyg"},
		# ---- 觉醒 R 一线天（终结）：藏锋 0.5 秒（霸体）→ 横抹一剑（放出一道飞 70 米的大刀光，扫到的留痕）→ 归剑定住，一线齐断。判定和画面在技能脚本 ----
		"cg_yx": {"name": "一线天", "seq": "cg_yx", "hit": 0.56, "chain": 99.0, "cancel": 99.0, "end": 2.3, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.5, "push": 0.1, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "yx"},
		# ==== 2026-12-14 四个技能重做（负责人给的参考视频；判定和画面在 kit_canghong3.gd，设计在 _tasks/sword_skills/DESIGN.md）====
		# ---- E 无限剑气：剑气状态里每按一下出一道（四个架势轮着来），不限次数；hit 很短，下一道马上能接。收势 cg_qx = 交叉的两道 ----
		"cg_q1": {"name": "剑气", "seq": "cg_q1", "hit": 0.05, "chain": 99.0, "cancel": 0.14, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "proj": "qi", "fx": "qi", "noghost": true},
		"cg_q2": {"name": "剑气", "seq": "cg_q2", "hit": 0.05, "chain": 99.0, "cancel": 0.14, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "proj": "qi", "fx": "qi", "noghost": true},
		"cg_q3": {"name": "剑气", "seq": "cg_q3", "hit": 0.05, "chain": 99.0, "cancel": 0.14, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "proj": "qi", "fx": "qi", "noghost": true},
		"cg_q4": {"name": "剑气", "seq": "cg_q4", "hit": 0.05, "chain": 99.0, "cancel": 0.14, "end": 0.32, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "proj": "qi", "fx": "qi", "noghost": true},
		"cg_qx": {"name": "剑气·收", "seq": "cg_x6", "hit": 0.26, "chain": 99.0, "cancel": 0.5, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.3, "push": 0.07, "swords": 0, "proj": "qx", "fx": "qi"},
		# ---- R 无量剑海：剑竖在面前 → 张臂（剑阵凝出来）→ 1.5 秒一指，飞剑一柄柄射出去。end 只是上限：技能脚本按这一回的柄数改（等级越高射得越久）；
		#      开射之后的霸体在技能脚本的 hurt_hook 里 ----
		"cg_sea": {"name": "无量剑海", "seq": "cg_sea", "hit": 1.5, "chain": 99.0, "cancel": 99.0, "end": 4.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "sea"},
		# ---- 觉醒 R 一剑开天门（终结，2026-12-14 第六版）：三段蓄力（0.2 / 0.58 / 0.98）→ 1.36 一段喷射 → 2.16 二段喷射、巨剑凝出来 → 3.0 长光波冲上天、举住 → 3.34 甩下去 → 3.54 劈到底 → 3.9 一静、光往落点收 → 4.3 地爆天星。时刻和 heroes/cg_gate.gd 顶上的 T_ 对着 ----
		"cg_tm": {"name": "一剑开天门", "seq": "cg_gate", "hit": 3.54, "chain": 99.0, "cancel": 99.0, "end": 4.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "tm"},
		# 觉醒起手：剑竖在面前一照，再一振（只摆姿势）
		"cg_awk": {"name": "赤霄", "seq": "cg_awk", "hit": 0.32, "chain": 99.0, "cancel": 99.0, "end": 0.78, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "sw", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
	},
	"follow_k": 0.0,
	"skill_cd": [],
	"skills": [
		# 2026-12-14 四个技能重做（kit_canghong3.gd）。数值写在那边顶上的常量里，这里的说明跟着它
		{"key": "E", "name": "无限剑气", "desc": "进入剑气状态 3 秒（随武器等级涨到 6 秒，脚下的光圈走完就结束）：状态里每按一下就是一道贯穿的月牙剑气（每道 0.14，30 米），不限次数，手越快出得越多，每第四道大一号；按住不放自动连发。到点收势：交叉的两道大剑气（0.6）。冷却从状态结束才开始转", "cd": 10.0, "mp": 0.0,
			"awake_name": "赤霄剑气", "awake": "赤霄剑气：状态再长 1 秒，剑气转赤、更大更远（每道 0.17，38 米），收势的两道把人击飞（0.9）", "awake_cd": 10.0},
		{"key": "Z", "name": "剑盾", "desc": "六柄高过人的光剑绕身飞旋 1 秒：架势中被近身打中 → 闪到对方身后反斩（0.8，两道剑痕）并归剑引爆；贴上来的被剑锋刮。收势时光剑往外迸出去（5 米，0.5），钉在地上", "cd": 11.0, "mp": 0.0,
			"awake_name": "剑域", "awake": "剑域：九柄光剑、身周 6 米的招架圈 1.8 秒，来犯者一律反斩留痕、飞来的东西拨开；收势迸得更远更重（6.5 米，0.8），随后归剑", "awake_cd": 10.0},
		{"key": "Q", "name": "断空", "desc": "隔空一挑：对手头顶凝出一圈悬剑，0.4 秒后交叉两斩（2 × 0.35），悬剑一柄柄落下来（10 × 0.06），正中一柄巨剑坠下把人掀起来（0.5）；看见光圈能躲开", "cd": 10.0, "mp": 0.0,
			"awake_name": "天裂", "awake": "天裂：范围更大（6 米）、十六柄悬剑，巨剑更重（0.8），留三道剑痕", "awake_cd": 9.0},
		{"key": "R", "name": "无量剑海", "desc": "身周凝出几圈飞剑（柄数随武器等级 40 → 240），一柄一柄射出去、每一柄单独结算（合计 3.0 → 6.0）：有首领就全落在首领身上，否则随机落在场上的敌人身上；飞剑钉在身上或地上，一秒后消融。放的时候霸体", "cd": 18.0, "mp": 0.0,
			"awake_name": "一剑开天门", "awake": "终结「一剑开天门」：举剑蓄力，四下压暗、光往剑上收，一道光喷上天、凝成四十多米的巨剑，举定一拍后一瞬劈到底 —— 身前 44 米一线（两边各 9 米）加正中 15 米的一大圈全部劈飞（2.8 + 接连炸六下 + 所有剑痕）。放完觉醒结束",
			"awake_cd": 3.0, "finisher": true},
	],
	"awaken": "赤霄 16 秒：剑光转赤，伤害 ×1.3，平砍换成另一套四式、每一斩往前送出一道短刀光（多够 1.2 米），剑痕上限 5 → 8；无限剑气 → 赤霄剑气、剑盾 → 剑域、断空 → 天裂、无量剑海 → 一剑开天门。",
	"touch": ["气", "盾", "断", "海"], "touch_awake": ["霄", "域", "裂", "门"],
	"fly_speed": 28.0, "blink": 8.0, "blink_spd": 60.0,
	"realm": {"lines": [CYAN, Color(0.9, 0.96, 1.0)], "col_a": Color(0.85, 0.97, 1.0), "col_b": Color(0.3, 0.7, 0.95),
		"style": 0, "motes": 2, "boost": 1.4, "rise": 7.0, "swords": 0},
	"kit": "res://scripts/heroes/kit_canghong3.gd",      # 2026-12-14：四个技能重做的那一份（kit_canghong2.gd 的子类，M1 / 剑痕 / 蓄力照旧在上面那一份）
}
