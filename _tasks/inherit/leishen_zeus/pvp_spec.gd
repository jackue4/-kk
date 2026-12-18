extends RefCounted
## 雷神宙斯（leishen_zeus）v3 全远程重构的双开 PvP 实测剧本（2026-12-14，DESIGN_v3_ranged.md 第三节的「PvP 怎么破」逐条对）。
## 跑法：python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py --pvp leishen_zeus [--only=e,z,...] [--shots]
##      （= 排着显卡队跑 _tasks/inherit/pvp/run_inh_pvp.py）
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（lz_ids 的 RN_COMBO_U / RSK_U，未乘熟练 / 觉醒）。
## 画面号（相对号段起点）：2 雷矢 · 4 炸膛 · 5 命中 / 范围爆 · 10 雷门 · 12 雷遁那一圈 · 14 雷圈 · 15 天雷 · 17 矛翼 · 18 巨矛。
## b 默认浮在离地 3 米（空战的常态）：落点类的招（Z 的落矢、Q 的天雷、R 的矛雨 / 巨矛）够不够得着悬空的人，就看这里。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# ---- 普攻「雷矢五连」：站在 12 米外连点五下，整套 2.94；姿势是这一套自己的（lz48_ 打头）
	{"name": "m1", "do": "m1", "n": 5, "gap": 0.42, "dist": 12.0, "expect": "hit", "u": 2.94, "lo": 0.45, "hi": 1.3, "wait": 3.2, "fx": [2, 4, 5], "pose": "lz48_"},
	{"name": "m1_guard", "do": "m1", "n": 3, "gap": 0.42, "dist": 12.0, "b": "guard", "expect": "miss", "wait": 2.4},      # 前三段全是轻的远程：护体单手拨飞（air_melee._swat，不掉血、不发 air_guard 事件），所以看「没掉血」
	# 横移：附近有真人时雷矢 85 米 / 秒、一支一共只能多拐 4°（RN_TURN_MAX_REAL）—— 十来米外横着走，前两段单支的让得开；第三段扇雷抓得住，抓住之后硬直里的照吃。
	# b 先横着走 0.6 秒（已经在全速）、a 再连点五下。上限 0.86 倍 = 至少让开了第一支（全中是 1.0 倍）
	{"name": "m1_move", "do": "seq", "seq": [["wait", 0.6], ["m1", 5, 0.42]], "dist": 14.0, "b": "move", "b_at": 0.0, "expect": "hit", "u": 2.94, "lo": 0.2, "hi": 0.86, "wait": 3.8},
	# 迎面冲过来：不用拐弯，照吃
	{"name": "m1_approach", "do": "seq", "seq": [["wait", 0.5], ["m1", 5, 0.42]], "dist": 22.0, "b": "approach", "b_at": 0.0, "expect": "hit", "u": 2.94, "lo": 0.7, "hi": 1.3, "wait": 3.7},
	# 长按 = 蓄力飞矛（凝雷 · 贯空，lz_charge 没动）：按 1.5 秒松手。这一步验的是「普攻预备里按住 → 蓄力模块接手」在联机下成立：对面要收到凝矛（6）和出膛（7）。
	# 伤害只记数：蓄力对真人的自动瞄准按档位收窄（CHG_CONE_REAL_DEG）、蓄力机位又斜着 24°，要人手动瞄；剧本里没人瞄，矛是顺着镜头飞出去的
	{"name": "chg", "do": "m1_hold", "hold": 1.5, "dist": 14.0, "expect": "any", "wait": 2.6, "fx": [6, 7]},
	# ---- E 雷门 · 连珠：8 支每支现瞄；护体全挡；闪现只躲得开已经在路上的那一两支（记数）
	{"name": "e", "do": "skill", "slot": 0, "dist": 12.0, "expect": "hit", "u": 1.5, "lo": 0.5, "hi": 1.3, "wait": 2.6, "fx": [10, 2]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 12.0, "b": "guard", "expect": "block", "u": 1.5, "wait": 2.6, "pre_wait": 6.0},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 12.0, "b": "blink", "b_at": 0.3, "expect": "any", "wait": 2.6, "pre_wait": 6.0},
	# 横移：门里出来的雷矢对真人带提前量（lz_shots 的 lead）—— 横着走躲不开连珠，要护体 / 闪现
	{"name": "e_move", "do": "skill", "slot": 0, "dist": 14.0, "b": "move", "b_at": 0.0, "expect": "hit", "u": 1.5, "lo": 0.6, "hi": 1.3, "wait": 2.6, "pre_wait": 6.0},
	# ---- Z 雷遁 · 散华：贴身的吃那一圈（0.4）+ 往后翻着甩的落矢（被震住的照吃，共 1.0）
	# 神罚炮（雷门开着时再按一次 E）：站着吃满；开炮前闪开 = 只吃到前面连珠的
	{"name": "e2", "do": "seq", "seq": [["skill", 0], ["wait", 1.3], ["skill", 0]], "dist": 10.0, "expect": "hit", "u": 2.45, "lo": 0.4, "hi": 1.3, "wait": 3.2, "pre_wait": 7.0, "fx": [10, 28]},
	{"name": "e2_blink", "do": "seq", "seq": [["skill", 0], ["wait", 1.3], ["skill", 0]], "dist": 10.0, "b": "blink", "b_at": 1.75, "expect": "any", "wait": 3.2, "pre_wait": 7.0},
	{"name": "z", "do": "skill", "slot": 1, "dist": 3.0, "expect": "hit", "u": 1.58, "lo": 0.3, "hi": 1.4, "disp": 1.5, "wait": 2.4, "fx": [12]},
	# 远处的人只吃落矢（0.3 × 2）；落点在甩出那一刻（按下 0.30 秒）定死，对真人落得慢（0.40 秒）+ 落点先亮小星（画面号 15）：看到小星闪现 = 躲开
	{"name": "z_far", "do": "skill", "slot": 1, "dist": 10.0, "expect": "hit", "u": 1.18, "lo": 0.5, "hi": 1.3, "wait": 2.4, "pre_wait": 7.0, "fx": [12, 15]},
	{"name": "z_far_blink", "do": "skill", "slot": 1, "dist": 10.0, "b": "blink", "b_at": 0.42, "expect": "miss", "wait": 2.4, "pre_wait": 7.0},
	# ---- Q 天雷阵：雷圈先亮 0.45 秒 + 每道 0.22 秒预告；站着吃满 1.48；0.15 秒闪出圈（记数：圈边那一道会不会蹭到）
	{"name": "q", "do": "skill", "slot": 2, "dist": 12.0, "expect": "hit", "u": 1.48, "lo": 0.45, "hi": 1.3, "wait": 3.4, "fx": [14, 15]},
	{"name": "q_dodge", "do": "skill", "slot": 2, "dist": 12.0, "b": "blink", "b_at": 0.15, "expect": "any", "wait": 3.4, "pre_wait": 9.0},
	{"name": "q_guard", "do": "skill", "slot": 2, "dist": 12.0, "b": "guard", "expect": "any", "wait": 3.4, "pre_wait": 9.0},
	# ---- R 万矛 · 神罚：十支矛雨 + 巨矛，站着吃满 1.82。对真人：目标区在第一支矛出手那一刻（按下 0.44 秒）定死、地上亮圈到巨矛落地（1.41 秒）
	{"name": "r", "do": "skill", "slot": 3, "dist": 12.0, "expect": "hit", "u": 1.82, "lo": 0.45, "hi": 1.3, "wait": 3.6, "fx": [17, 18]},
	# 看到圈亮了 0.6 秒闪出去 = 矛雨和巨矛都落空
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 12.0, "b": "blink", "b_at": 0.6, "expect": "miss", "wait": 3.6, "pre_wait": 13.0},
	# 展翼 0.42 秒没有霸体：b 贴身连按攻（记数：a 那边矛翼散没散）
	{"name": "r_break", "do": "skill", "slot": 3, "dist": 2.5, "b": "attack", "b_at": 0.0, "b_secs": 1.2, "expect": "any", "wait": 3.6, "pre_wait": 13.0},
	# ---- 串联：Q 封走位 → E 雷门追着射 → 普攻
	{"name": "combo", "do": "seq", "seq": [["skill", 2], ["wait", 0.5], ["skill", 0], ["wait", 0.5], ["m1", 3]], "dist": 12.0, "expect": "hit", "u": 4.2, "lo": 0.3, "hi": 1.3,
		"wait": 3.6, "pre_wait": 9.0},
	# ---- 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 12.0, "expect": "hit", "u": 2.34, "lo": 0.4, "hi": 1.45, "wait": 3.0},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 3.0, "expect": "hit", "u": 2.03, "lo": 0.3, "hi": 1.5, "wait": 2.8},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 12.0, "expect": "hit", "u": 3.12, "lo": 0.35, "hi": 1.45, "wait": 4.4},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "expect": "hit", "u": 3.0, "lo": 0.2, "hi": 3.0, "wait": 9.0},
	# ---- 无限控：9 秒里普攻连按 + 四招冷却一好就放，b 最长连续动不了 ≤ 4.6 秒
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 10.0, "expect": "lock"},
]
