extends RefCounted
## 上古传承「琉璃护体」（2026-12-02，灵阶 · 护；设计 _tasks/inherit/liuli_huti/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/liuli_huti/：inherit_registry.gd 自动登记（名录 def 留空），号段 1510~1539，招式 / 姿势前缀 lh17_。
## 定位：防守阵地。左臂一面琉璃晶盾，M1 换成晶盾三击（起手到判定那几帧正面挡远程、近战减半）；
##   E 琉璃镜（按住看落点和折射预览线、拖动转角度，松手立镜）→ 双镜   Z 棱光弹（穿过自己的镜子一分三）→ 七彩棱光
##   Q 琉璃金身（−60% 伤害、不吃击退，到时碎开炸人；破防一下提前碎）→ 琉璃不坏   R 万象琉璃（六面镜围牢、光束来回折）→ 万华镜狱（终结）
## 对标 Blox：Diamond（Encrust / Prismatic Reflection / Radiant Lunge）· Barrier 立墙 · Light（光束 / 反射）。
## 护类：伤害再低一档，靠挡和折射赢。M1 走拳脚判定（dmg / aoe / launch，熟练倍率照乘）；技能招都是 "show"（判定在 kit 里）。
## 常量表达式里不能调方法，颜色一律写死。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const GLASS := Color(0.62, 0.9, 1.0)        # 平时：清透琉璃（浅青白）
const SMOKE := Color(0.8, 0.72, 1.0)        # 觉醒：墨琉璃（烟晶 + 更亮的棱彩）

const DEF := {
	"name": "琉璃护体", "title": "上古传承",
	"glyph": "璃",
	"kit": "res://scripts/inherit/liuli_huti/kit_liuli_huti.gd", "node": "LiuliHutiKit",
	"look": "res://scripts/inherit/liuli_huti/look_liuli_huti.gd",
	"palette": {"base": GLASS, "aw": SMOKE, "ui": Color(0.24, 0.52, 0.7), "ui_aw": Color(0.42, 0.32, 0.66),
		"btn": Color(0.56, 0.86, 1.0), "btn_aw": Color(0.72, 0.6, 1.0)},
	"desc": "琉璃护体：15 秒里左臂长出一面琉璃晶盾，普攻换成盾推 / 盾扫 / 盾砸 —— 盾举起来那几帧正面的远程直接挡下。技能在场上立琉璃镜：自己的棱光弹穿过镜子一分为三，对面的远程穿过你的镜子打你会被挡下；金身让你几乎打不动、到时碎开把人炸开；万象琉璃六面镜围成牢，一道光在里面来回折。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lh17_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 52.0},
	"touch": ["镜", "棱", "身", "万"], "touch_awake": ["双", "彩", "坏", "华"],
	"moves": {
		# ---- 吃下去：左臂往身前一横，晶体一片片长出来拼成盾（霸体，只摆姿势）----
		"lh17_eat": {"name": "琉璃护体", "seq": "lh17_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：盾往地上一砸，一圈 8 米晶刺冒出（0.3）----
		"lh17_awk": {"aw": true, "name": "墨琉璃", "seq": "lh17_slam", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- M1 晶盾三击：盾推 0.6 → 盾扫 0.7（身前一片）→ 盾砸 1.0（霸体、打飞）= 2.3。起手到判定那几帧正面挡远程（kit 的 hurt_hook）----
		"lh17_m1a": {"name": "盾推", "seq": "lh17_m1a", "hit": 0.12, "chain": 0.26, "cancel": 0.2, "end": 0.5, "next": "lh17_m1b",
			"dmg": 0.6, "kb": 6.0, "stun": 0.5, "gd": 1.0, "stop": 0.06, "limb": "lh", "tier": 0, "trauma": 0.16, "push": 0.03, "swords": 0,
			"pstun": 0.42, "reach": 0.4, "fx": "m1"},
		"lh17_m1b": {"name": "盾扫", "seq": "lh17_m1b", "hit": 0.14, "chain": 0.3, "cancel": 0.22, "end": 0.54, "next": "lh17_m1c",
			"dmg": 0.7, "kb": 5.0, "stun": 0.55, "gd": 1.2, "stop": 0.07, "limb": "lh", "tier": 0, "trauma": 0.18, "push": 0.03, "swords": 0,
			"pstun": 0.46, "aoe": 2.2, "aoe_fwd": 1.4, "fx": "m1"},
		"lh17_m1c": {"name": "盾砸", "seq": "lh17_m1c", "hit": 0.2, "chain": 99.0, "cancel": 0.34, "end": 0.66, "next": "",
			"dmg": 1.0, "kb": 24.0, "stun": 0.9, "gd": 2.0, "stop": 0.11, "limb": "lh", "tier": 1, "trauma": 0.36, "push": 0.08, "swords": 0,
			"pstun": 0.6, "launch": "fwd", "armor": true, "fx": "m1"},
		"lh17_am1a": {"aw": true, "name": "墨盾推", "seq": "lh17_m1a", "hit": 0.12, "chain": 0.26, "cancel": 0.2, "end": 0.5, "next": "lh17_am1b",
			"dmg": 0.7, "kb": 6.5, "stun": 0.5, "gd": 1.0, "stop": 0.065, "limb": "lh", "tier": 0, "trauma": 0.18, "push": 0.03, "swords": 0,
			"pstun": 0.42, "reach": 0.7, "fx": "m1"},
		"lh17_am1b": {"aw": true, "name": "墨盾扫", "seq": "lh17_m1b", "hit": 0.14, "chain": 0.3, "cancel": 0.22, "end": 0.54, "next": "lh17_am1c",
			"dmg": 0.8, "kb": 5.5, "stun": 0.55, "gd": 1.2, "stop": 0.075, "limb": "lh", "tier": 0, "trauma": 0.2, "push": 0.03, "swords": 0,
			"pstun": 0.46, "aoe": 2.8, "aoe_fwd": 1.6, "fx": "m1"},
		"lh17_am1c": {"aw": true, "name": "墨盾砸", "seq": "lh17_m1c", "hit": 0.2, "chain": 99.0, "cancel": 0.34, "end": 0.66, "next": "",
			"dmg": 1.1, "kb": 26.0, "stun": 0.9, "gd": 2.0, "stop": 0.12, "limb": "lh", "tier": 1, "trauma": 0.4, "push": 0.09, "swords": 0,
			"pstun": 0.6, "launch": "fwd", "armor": true, "aoe": 2.0, "aoe_fwd": 1.2, "fx": "m1"},
		# ---- E 琉璃镜：盾往下一按（镜子从地里长出来，0.3）----
		"lh17_e": {"name": "琉璃镜", "seq": "lh17_plant", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		"lh17_ae": {"aw": true, "name": "双镜", "seq": "lh17_plant", "hit": 0.3, "chain": 99.0, "cancel": 0.5, "end": 0.55, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 棱光弹：盾平举、盾心一亮（0.22）→ 射出 ----
		"lh17_z": {"name": "棱光弹", "seq": "lh17_shot", "hit": 0.22, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		"lh17_az": {"aw": true, "name": "七彩棱光", "seq": "lh17_shot", "hit": 0.22, "chain": 99.0, "cancel": 0.45, "end": 0.5, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 琉璃金身：双臂一收、沉身（全身结晶，0.2）----
		"lh17_q": {"name": "琉璃金身", "seq": "lh17_shell", "hit": 0.2, "chain": 99.0, "cancel": 0.38, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		"lh17_aq": {"aw": true, "name": "琉璃不坏", "seq": "lh17_shell", "hit": 0.2, "chain": 99.0, "cancel": 0.38, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		# ---- R 万象琉璃：盾高举（六面镜在目标四周长出来，0.6）→ 盾平举、盾心射出光束在镜子间折六次 ----
		"lh17_r": {"name": "万象琉璃", "seq": "lh17_cage", "hit": 0.3, "chain": 99.0, "cancel": 1.55, "end": 1.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
		# ---- 觉醒 R 万华镜狱（终结）：十二面镜在目标头上合成镜穹、光折十二次 → 镜穹往里塌 ----
		"lh17_ar": {"aw": true, "name": "万华镜狱", "seq": "lh17_fin", "hit": 0.25, "chain": 99.0, "cancel": 2.55, "end": 2.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 2, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "r"},
	},
	"skills": [
		{"key": "E", "name": "琉璃镜", "desc": "按住看镜子落点（12 米内）和折射预览线，拖动转镜子角度，松手立镜（点一下 = 立在身前 4 米）：镜子落下 1.5 米内 0.4、推开。镜子 6 秒、最多两面：自己的棱光弹穿镜一分三，对面的远程穿过你的镜子打你会被挡下（不挡近战、不挡人）",
			"cd": 5.0, "mp": 0.0,
			"awake_name": "双镜", "awake": "一次立两面（±30° 斜着），落下各 0.5；觉醒中镜子上限 4 面", "awake_cd": 5.0},
		{"key": "Z", "name": "棱光弹", "desc": "盾心射出一颗棱光弹（30 米）：0.55。穿过自己的镜子 → 一分三（±20°，每道 0.3、穿透，一人最多吃两道）。直线：侧移就躲开，护体能拨开",
			"cd": 6.0, "mp": 0.0,
			"awake_name": "七彩棱光", "awake": "穿镜分七道（每道 0.22，一人最多四道）；分出来的光碰到另一面镜再分一次", "awake_cd": 6.0},
		{"key": "Q", "name": "琉璃金身", "desc": "全身结晶 2.5 秒：受到的伤害 −60%、不吃击退、走得慢（还能盾击）；到时或再按 Q 碎开：身周 4.5 米 0.6 + 击退（碎前 0.3 秒全身发亮）。破防一下直接敲碎（只炸一半）",
			"cd": 12.0, "mp": 0.0,
			"awake_name": "琉璃不坏", "awake": "4 秒、−75%；碎开 1.0，地上留一片晶刺 2 秒", "awake_cd": 11.0},
		{"key": "R", "name": "万象琉璃", "desc": "在 16 米内的目标四周围一圈六面镜（半径 6 米，0.6 秒长出来，镜与镜之间留 2 米缝），盾心射一道光进去，在镜子之间来回折六次，每次穿过圈内 0.18。镜子长出来的时候从缝里出去就没事；镜牢 4 秒里照样挡远程、照样折射棱光弹",
			"cd": 16.0, "mp": 0.0,
			"awake_name": "万华镜狱", "awake": "终结：十二面镜在目标头上合成一座镜穹，光在里面折十二次（每次 0.1），然后镜穹往里塌（0.9、打飞、一地彩色晶块）。放完觉醒和传承一起结束",
			"awake_cd": 3.0, "finisher": true},
	],
}
