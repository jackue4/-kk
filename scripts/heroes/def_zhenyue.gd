extends RefCounted
## 拳武器的整张表（英雄 id 仍是 "yujian"、文件名仍是 zhenyue：存档 / 联机握手里记的是这个，不改）。
## 2026-12-15 重做成超级英雄式的能力「日曜」：热视线 / 超速连打 / 极寒吐息 / 雷霆拍掌，觉醒 日冕射线 / 光速乱拳 / 音爆冲撞 / 陨日
## （原来是体修「镇岳」：崩山 / 连环 / 靠山 / 震岳）。设计和负责人原话在 _tasks/fist_skills/DESIGN.md。
## 字段说明见 hero_defs.gd 文件头；2026-11-25 新加的招式字段（air_melee.gd 认）：
##   aoe 判定是一个圈（米，圈心 = 自己胸口往前 aoe_fwd 米）· radial 击退方向从圈心往外 · line 判定是一条线（长度，粗细用 aoe）·
##   root 原地出手不往目标身上吸 · armor 判定前霸体（挨打不硬直，伤害减半）· dash_at 这个时刻之前原地蓄势、之后才冲 ·
##   fx 这一招的画面标签（起手 / 判定 / 收招时调技能脚本的 on_move_fx）
## 故意不写 class_name。

const GOLD := Color(1.0, 0.74, 0.28)
const AMBER := Color(1.0, 0.55, 0.16)

const DEF := {
	"name": "日曜", "title": "力量系",
	"desc": "阳光就是力气：四段重拳把人轰飞，双眼射出热视线，化成残影从四面八方连打，一口寒气冻住一片，双掌一拍掀翻全场；觉醒「日曜」四式全变，终结「陨日」背着太阳从天上砸下来。",
	"skin": "aladeng", "blade": "fist", "blade_always": false, "volley": false, "no_swords": true,
	"art": 2, "flair": 1,
	"chain": ["zy1", "zy2", "zy3", "zy4"], "chain_awake": ["za1", "za2", "za3", "za4"],
	"juggle": ["j1", "j2", "j3"],
	"derive": {"up": "d_up", "down": "d_dn", "side": "d_fl"},
	"counter": "ctr", "dash_move": "dash",
	"smash": {}, "pose_map": {},
	"awake_dur": 16.0, "awake_move": "zy_awk",
	"moves": {
		# 2026-12-15 拳武器重做（_tasks/fist_skills/DESIGN.md）。镜头跟着拳走、打中往前推（负责人：「拳武器的镜头还是要跟着动，这样战斗体验才爽」；定住镜头的只有剑）。
		# 每一招都带 fx：画面和场景破坏都在 kit_zhenyue.gd 的 on_move_fx 里
		# ---- M1 四段：刺拳 0.5 → 重拳 0.6 → 顶膝 0.7 → 钢拳 1.2（把人轰飞，带锥形激波）= 3.0 单位 ----
		# pstun = 打在真人身上的硬直（秒）：真人的轻硬直本来固定 0.34 秒，而出手方每一下还有自己的顿帧（对面不跟着顿），
		# 不给长一点的话第三下到第四下之间对面能动 —— 四段就不是一套实打实的连段了
		"zy1": {"name": "刺拳", "seq": "zy1", "hit": 0.085, "chain": 0.21, "cancel": 0.15, "end": 0.42, "next": "zy2",
			"dmg": 0.5, "kb": 3.0, "stun": 0.5, "gd": 1.0, "stop": 0.05, "limb": "lh", "tier": 0, "trauma": 0.17, "push": 0.03, "swords": 0,
			"pstun": 0.36, "fx": "m"},
		"zy2": {"name": "重拳", "seq": "zy2", "hit": 0.1, "chain": 0.23, "cancel": 0.17, "end": 0.45, "next": "zy3",
			"dmg": 0.6, "kb": 3.5, "stun": 0.52, "gd": 1.0, "stop": 0.06, "limb": "rh", "tier": 0, "trauma": 0.2, "push": 0.035, "swords": 0,
			"pstun": 0.38, "fx": "m"},
		"zy3": {"name": "顶膝", "seq": "zy3", "hit": 0.11, "chain": 0.26, "cancel": 0.2, "end": 0.5, "next": "zy4",
			"dmg": 0.7, "kb": 5.0, "stun": 0.6, "gd": 1.5, "stop": 0.08, "limb": "rf", "tier": 0, "trauma": 0.26, "push": 0.05, "swords": 0,
			"pstun": 0.5, "heavy": false, "fx": "m"},
		"zy4": {"name": "钢拳", "seq": "zy4", "hit": 0.16, "chain": 99.0, "cancel": 0.3, "end": 0.64, "next": "",
			"dmg": 1.2, "kb": 30.0, "stun": 0.95, "gd": 2.0, "stop": 0.13, "limb": "rh", "tier": 1, "trauma": 0.42, "push": 0.09, "swords": 0,
			"launch": "fwd", "fx": "m4"},
		# ---- 觉醒 M1「日曜」：同样四段，每一拳都推出一道激波（多够 0.8 米）----
		"za1": {"name": "日曜·刺", "seq": "zy1", "hit": 0.085, "chain": 0.21, "cancel": 0.15, "end": 0.42, "next": "za2",
			"dmg": 0.5, "kb": 3.0, "stun": 0.5, "gd": 1.0, "stop": 0.055, "limb": "lh", "tier": 0, "trauma": 0.2, "push": 0.035, "swords": 0,
			"pstun": 0.36, "reach": 0.8, "fx": "am"},
		"za2": {"name": "日曜·重", "seq": "zy2", "hit": 0.1, "chain": 0.23, "cancel": 0.17, "end": 0.45, "next": "za3",
			"dmg": 0.6, "kb": 3.5, "stun": 0.52, "gd": 1.0, "stop": 0.065, "limb": "rh", "tier": 0, "trauma": 0.23, "push": 0.04, "swords": 0,
			"pstun": 0.38, "reach": 0.8, "fx": "am"},
		"za3": {"name": "日曜·膝", "seq": "zy3", "hit": 0.11, "chain": 0.26, "cancel": 0.2, "end": 0.5, "next": "za4",
			"dmg": 0.7, "kb": 5.0, "stun": 0.6, "gd": 1.5, "stop": 0.085, "limb": "rf", "tier": 1, "trauma": 0.28, "push": 0.05, "swords": 0,
			"pstun": 0.5, "reach": 0.8, "heavy": false, "fx": "am"},
		"za4": {"name": "日曜·钢拳", "seq": "zy4", "hit": 0.16, "chain": 99.0, "cancel": 0.3, "end": 0.64, "next": "",
			"dmg": 1.2, "kb": 34.0, "stun": 0.95, "gd": 2.0, "stop": 0.15, "limb": "rh", "tier": 1, "trauma": 0.48, "push": 0.1, "swords": 0,
			"launch": "fwd", "reach": 0.8, "fx": "am4"},
		# ---- 空中连击 / 方向派生 / 瞬身反击 / 冲刺攻击：数值照 air_moves.gd 的老表，换掉推镜、接上破坏 ----
		"j1": {"name": "追击·截", "seq": "f3", "hit": 0.07, "chain": 0.16, "cancel": 0.13, "end": 0.38, "next": "j2",
			"dmg": 0.4, "kb": 2.0, "stun": 0.62, "gd": 0.0, "stop": 0.05, "limb": "rf", "tier": 0, "trauma": 0.2, "push": 0.04, "swords": 0,
			"fx": "m"},
		"j2": {"name": "追击·连", "seq": "f1", "hit": 0.075, "chain": 0.16, "cancel": 0.13, "end": 0.38, "next": "j3",
			"dmg": 0.4, "kb": 2.0, "stun": 0.62, "gd": 0.0, "stop": 0.05, "limb": "rh", "tier": 0, "trauma": 0.2, "push": 0.04, "swords": 0,
			"fx": "m"},
		"j3": {"name": "追击·旋", "seq": "f4", "hit": 0.13, "chain": 0.25, "cancel": 0.2, "end": 0.5, "next": "",
			"dmg": 0.6, "kb": 3.0, "stun": 0.7, "gd": 0.0, "stop": 0.07, "limb": "lf", "tier": 1, "trauma": 0.26, "push": 0.05, "swords": 0,
			"fx": "m"},
		"d_up": {"name": "冲天拳", "seq": "f_up", "hit": 0.11, "chain": 99.0, "cancel": 0.24, "end": 0.5, "next": "",
			"dmg": 0.9, "kb": 31.0, "stun": 0.9, "gd": 2.0, "stop": 0.1, "limb": "rf", "tier": 1, "trauma": 0.34, "push": 0.07, "swords": 0,
			"launch": "up", "fx": "hv"},
		"d_dn": {"name": "坠地拳", "seq": "f_dn", "hit": 0.12, "chain": 99.0, "cancel": 0.24, "end": 0.52, "next": "",
			"dmg": 1.0, "kb": 40.0, "stun": 0.9, "gd": 2.0, "stop": 0.1, "limb": "rh", "tier": 1, "trauma": 0.36, "push": 0.07, "swords": 0,
			"launch": "down", "fx": "hv"},
		"d_fl": {"name": "绕身击", "seq": "f4", "hit": 0.14, "chain": 0.28, "cancel": 0.24, "end": 0.56, "next": "zy4",
			"dmg": 0.85, "kb": 8.0, "stun": 0.75, "gd": 0.0, "stop": 0.08, "limb": "lf", "tier": 1, "trauma": 0.28, "push": 0.05, "swords": 0,
			"rear": true, "mp": 4.0, "fx": "hv"},
		"dash": {"name": "破空蹬", "seq": "f_dk", "hit": 0.09, "chain": 0.22, "cancel": 0.2, "end": 0.5, "next": "zy3",
			"dmg": 1.1, "kb": 15.0, "stun": 0.8, "gd": 3.0, "stop": 0.1, "limb": "rf", "tier": 1, "trauma": 0.36, "push": 0.08, "swords": 0,
			"fx": "hv"},
		"ctr": {"name": "瞬身反击", "seq": "f_sm", "hit": 0.06, "chain": 99.0, "cancel": 0.24, "end": 0.46, "next": "",
			"dmg": 1.6, "kb": 34.0, "stun": 1.0, "gd": 0.0, "stop": 0.13, "limb": "rh", "tier": 1, "trauma": 0.45, "push": 0.1, "swords": 0,
			"launch": "fwd", "brk": true, "fx": "hv"},
		# 觉醒起手：张开双臂接住阳光（只摆姿势，没有判定；震开身边的人是 air_melee._awaken 做的）
		"zy_awk": {"name": "日曜", "seq": "zy_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- 下面标 show 的：招式只摆姿势，判定 / 走位 / 破坏在 kit_zhenyue.gd 里按招式时钟一下一下来 ----
		# 持续时间里能断能续的三招（热视线 / 日冕射线 / 极寒吐息）：一条 = 按着的一截，end 写得很长只是兜底，什么时候停由 kit 定（松手 / 时间到）；kdrive = 边放边能慢慢挪
		# E 热视线：瞪 0.2 秒 → 按住一直烧（1 级 32 米 → 90 级 60 米，每秒 1.0），时间到的那一刻还在放：最后一下 0.4 轰飞
		"zy_heat": {"name": "热视线", "seq": "sn_eye", "hit": 0.2, "chain": 99.0, "cancel": 0.55, "end": 12.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "kdrive": true, "armor": true, "fx": "heat"},
		# 觉醒 E 日冕射线：瞪 0.35 秒 → 按住一直射（1 级 60 米 → 90 级 120 米，护体挡不住），越按越强（每秒 0.6 → 1.5），扫过的地方接连炸开，时间到的最后一下 0.4 → 1.4
		"zy_ray": {"name": "日冕射线", "seq": "sn_eye", "hit": 0.35, "chain": 99.0, "cancel": 0.95, "end": 12.0, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "kdrive": true, "armor": true, "fx": "ray"},
		# Z 超速连打：绕着对手八个方向各一拳（各 0.13），最后一拳轰飞（0.76）。第一拳打空就断
		"zy_blz": {"name": "超速连打", "seq": "zy_j1", "hit": 0.07, "chain": 99.0, "cancel": 99.0, "end": 1.16, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "kdrive": true, "noghost": true, "fx": "blz"},
		# 觉醒 Z 光速乱拳：原地 1 秒，面前一大片挨十下（各 0.14），最后一拳全轰飞（0.9）。全程霸体
		"zy_flr": {"name": "光速乱拳", "seq": "zy_j1", "hit": 0.08, "chain": 99.0, "cancel": 99.0, "end": 1.62, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "noghost": true, "fx": "flr"},
		# Q 极寒吐息：吸一口气 → 按住一直吹（24 米的锥形，每秒 0.5，破护体），吹够 0.4 秒就冻住，能接 M1
		"zy_brth": {"name": "极寒吐息", "seq": "sn_br", "hit": 0.22, "chain": 0.72, "cancel": 0.6, "end": 12.0, "next": "zy1",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "kdrive": true, "fx": "brth"},
		# ---- 觉醒 Q 音爆冲撞：18 米内一路撞穿（1.5，护体挡不住），撞中把人连同身边 4.5 米内的一起轰飞 ----
		"zy_zhuang": {"name": "音爆冲撞", "seq": "sn_fly", "hit": 0.17, "chain": 99.0, "cancel": 0.4, "end": 0.62, "next": "",
			"dmg": 1.5, "kb": 42.0, "stun": 1.0, "gd": 0.0, "stop": 0.16, "limb": "rh", "tier": 1, "trauma": 0.55, "push": 0.11, "swords": 0,
			"launch": "fwd", "brk": true, "lunge": true, "lunge_v": 95.0, "reach": 1.0, "aoe": 4.5, "armor": true, "fx": "zhuang"},
		# ---- R 雷霆拍掌：双掌一合，身周 7 米震波把人掀上天（0.9），能接空中追击。蓄势中霸体 ----
		"zy_clap": {"name": "雷霆拍掌", "seq": "sn_clap", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.72, "next": "",
			"dmg": 0.9, "kb": 30.0, "stun": 0.9, "gd": 2.5, "stop": 0.12, "limb": "rh", "tier": 1, "trauma": 0.5, "push": 0.1, "swords": 0,
			"launch": "up", "aoe": 7.0, "radial": true, "root": true, "armor": true, "fx": "clap"},
		# ---- 觉醒 R 陨日（终结）：时刻表在 heroes/sn_fin.gd（hit = 那边的 T_HIT）。放完觉醒结束 ----
		"zy_sun": {"name": "陨日", "seq": "sn_sun", "hit": 2.2, "chain": 99.0, "cancel": 99.0, "end": 3.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "kdrive": true, "noghost": true, "fx": "sun"},
	},
	"follow_k": 0.0,
	"skill_cd": [],
	"skills": [
		{"key": "E", "name": "热视线", "desc": "持续 3 秒（随武器等级涨到 6 秒，脚下的光圈走完就结束）：这段时间里按住就从双眼射出两道热束（每秒 1.0），跟着准星走，烧穿墙、地上烧出一道印子；松手就停、再按接着放，次数不限，中间照常能出别的招。时间到的那一刻还在放，最后一下把人轰飞（0.4）。武器等级越高打得越远（32 → 60 米）；放的时候轻击打不断。冷却从时间到了才开始转", "cd": 7.0, "mp": 0.0,
			"awake_name": "日冕射线", "awake": "日冕射线：持续 4 秒（随武器等级涨到 7 秒），一样能随时停、随时接着放。跟着准星走（护体挡不住），按得越久光越粗、伤害和破坏越大（每秒 0.6 → 1.5；停手慢慢退，接着放从剩下的往上攒），扫过的地方接连炸开，时间到的那一刻还在放，最后再炸一下（0.4 → 1.4）。武器等级越高打得越远（60 → 120 米），放的时候霸体", "awake_cd": 9.0},
		{"key": "Z", "name": "超速连打", "desc": "化成残影绕着对手从八个方向各一拳，最后一拳轰飞（合计 1.8）。第一拳打空就断", "cd": 11.0, "mp": 0.0,
			"awake_name": "光速乱拳", "awake": "光速乱拳：1 秒里面前一大片全挨打，最后一拳全轰飞（合计 2.3），全程霸体", "awake_cd": 10.0},
		{"key": "Q", "name": "极寒吐息", "desc": "持续 2.5 秒（随武器等级涨到 5 秒）：这段时间里按住就吹出一口寒气（24 米的锥形，每秒 0.5），跟着准星走，护体挡不住，吹够 0.4 秒就冻住；松手就停、再按接着吹，冻住了可以先上去打、再接着吹。冷却从时间到了才开始转", "cd": 9.0, "mp": 0.0,
			"awake_name": "音爆冲撞", "awake": "音爆冲撞：18 米内一路撞穿（1.5），拦路的墙一起撞碎，连同身边的人轰飞", "awake_cd": 8.0},
		{"key": "R", "name": "雷霆拍掌", "desc": "双掌一拍：身周 7 米震波把人掀上天（0.9），可接空中追击。蓄势中霸体", "cd": 14.0, "mp": 0.0,
			"awake_name": "陨日", "awake": "终结「陨日」：冲上半空背着太阳蓄满，化成流星砸下来（9 米，1.9），随后日冕爆发（15 米，0.9），把一大片地炸翻。放完觉醒结束", "awake_cd": 3.0, "finisher": true},
	],
	"awaken": "日曜 16 秒：伤害 ×1.3，每一拳带激波（多够 0.8 米）；热视线 → 日冕射线、超速连打 → 光速乱拳、极寒吐息 → 音爆冲撞、雷霆拍掌 → 陨日。",
	"touch": ["热", "速", "寒", "拍"], "touch_awake": ["冕", "光", "撞", "陨"],
	"fly_speed": 28.0, "blink": 8.0, "blink_spd": 60.0,
	"realm": {"lines": [GOLD, Color(1.0, 0.9, 0.6)], "col_a": Color(1.0, 0.92, 0.7), "col_b": AMBER,
		"style": 2, "motes": 2, "boost": 1.4, "rise": 7.0, "swords": 0},
	"kit": "res://scripts/heroes/kit_zhenyue.gd",
}
