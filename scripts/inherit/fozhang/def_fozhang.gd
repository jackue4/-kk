extends RefCounted
## 上古传承「金刚佛掌」（2026-11-30，天阶 · 武；设计 _tasks/inherit/fozhang/DESIGN.md）：技能表 + 招式表。
## 框架照化龙（scripts/heroes/def_dragon.gd）：名录 inherit_defs.gd 的 jingang_fozhang 指到这里（get_def 读 DEF），
## fruit_layer 吃下去时把 player.kit 换成 kit_fozhang.gd、air_melee._layer_moves = 下面的 moves。
## 定位：近中距离的重手 / 抓投；出手慢半拍、每一下沉、判定大；「佛印」把四招串起来（E / 法相第四掌挂印 → Z 拉远抓 / 法相印爆）。
##   E 佛光掌（按住蓄力）→ 千手佛光   Z 金刚伏魔（投技）→ 伏魔金刚   Q 不动明王（架势反震）→ 金钟罩   R 法天象地（10 秒法相）→ 如来神掌（终结）
## 招式里标 "aw": true 的是觉醒版（kit 按它挑配色）；"show" = 没有拳脚判定、命中由 kit 在画面标签的 hit 那一下自己算（抓投）。
## 法相期间 M1 的五段由 kit 现拼一份覆盖（同名招式塞进 _layer_moves，见 kit_fozhang._fx_moves），不写在这里。
## 时间轴（seq）在 poses_fozhang.gd（combat_poses.gd 的 PACKS 里登记过）。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const BRONZE := Color(0.78, 0.55, 0.32)     # 平时：青铜（不是镇岳的亮金）
const CHIJIN := Color(1.0, 0.62, 0.2)       # 觉醒：赤金佛光
const TANZI := Color(0.46, 0.24, 0.44)      # 檀紫（法相的内光 / 佛印的底）

const DEF := {
	"name": "金刚佛掌", "title": "上古传承",
	"glyph": "佛",
	"kit": "res://scripts/inherit/fozhang/kit_fozhang.gd", "node": "FozhangKit", "look": "res://scripts/inherit/fozhang/fozhang_look.gd",
	"palette": {"base": BRONZE, "aw": CHIJIN, "ui": Color(0.56, 0.36, 0.18), "ui_aw": Color(0.86, 0.42, 0.08),
		"btn": Color(0.74, 0.52, 0.3), "btn_aw": Color(1.0, 0.62, 0.22)},
	"desc": "金刚佛掌：15 秒里四招换成佛门重手 —— 佛光掌挂「佛印」，金刚伏魔对有佛印的人隔 16 米拽回来摔，不动明王架住近身反震，法天象地召出 10 秒的青铜法相。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "fz_awk",
	# 传承登场演出（inherit_cine.gd）：法相在人身后一现即隐（kit 的 intro_cine）
	"cine_dur": 1.6, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.7, "fov": 55.0},
	"touch": ["掌", "擒", "印", "相"], "touch_awake": ["千", "伏", "钟", "如"],
	"moves": {
		# ---- 吃下去：双掌合十、一推（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"fz_eat": {"name": "金刚佛掌", "seq": "fz_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.85, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 传承中觉醒的开场：合十 → 双臂一展（AwakenCine 的题字取 name）----
		"fz_awk": {"aw": true, "name": "佛光", "seq": "fz_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 佛光掌：右掌收到腰后蓄（霸体），松手推出（按住最多蓄 0.8 秒；hit = 蓄满自动推）。掌印的判定 / 蓄力档在 kit 的 on_proj("palm") ----
		"fz_e": {"name": "佛光掌", "seq": "fz_e", "hit": 0.8, "chain": 99.0, "cancel": 1.15, "end": 1.15, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"proj": "palm", "root": true, "armor": true, "fx": "palm"},
		# ---- 法相中的 E 天降掌：抬手一按，掌印从天上拍在目标那里（4 米圈）----
		"fz_e_sky": {"name": "天降掌", "seq": "fz_sky", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"proj": "sky", "root": true, "armor": true, "fx": "sky"},
		# ---- Z 金刚伏魔：瞬身前扑探手（抓取由 kit 判：投技、无视护体）→ 抓中自动接提起翻身砸地；抓空收招慢（kit 加罚时、不能闪现取消）----
		"fz_z": {"name": "金刚伏魔", "seq": "fz_z", "hit": 0.22, "chain": 0.3, "cancel": 0.35, "end": 0.5, "next": "fz_z2",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.04, "swords": 0,
			"show": true, "auto": true, "lunge": true, "lunge_v": 80.0, "reach": 1.0, "fx": "grab"},
		"fz_z2": {"name": "金刚伏魔", "seq": "fz_z2", "hit": 0.36, "chain": 99.0, "cancel": 0.55, "end": 0.75, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.5, "push": 0.1, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "slam"},
		# ---- R 法天象地：合十举过头顶 → 双掌一分，身后升起法相（10 秒，kit 的 _fx_*）----
		"fz_r": {"name": "法天象地", "seq": "fz_r", "hit": 0.35, "chain": 99.0, "cancel": 0.75, "end": 0.8, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "faxiang"},
		# ---- 法相中再按 R：法相一掌镇地（6 米圈 0.9）收法相 ----
		"fz_r_end": {"name": "镇", "seq": "fz_r_end", "hit": 0.3, "chain": 99.0, "cancel": 0.6, "end": 0.7, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.5, "push": 0.08, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "fx_end"},
		# ---- 觉醒 E 千手佛光：身后一圈千手，扇形连拍 6 掌（每掌 0.35，最后一掌推飞），每掌挂佛印 ----
		"fz_ae": {"aw": true, "name": "千手佛光", "seq": "fz_ae", "hit": 0.2, "chain": 99.0, "cancel": 1.2, "end": 1.25, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"proj": "qianshou", "root": true, "armor": true, "fx": "qianshou"},
		# ---- 觉醒 Z 伏魔金刚：抓中后连摔三次（左、右、高举砸穿地面），合计 2.4、最后一下破防 ----
		"fz_az": {"aw": true, "name": "伏魔金刚", "seq": "fz_z", "hit": 0.22, "chain": 0.3, "cancel": 0.35, "end": 0.5, "next": "fz_az2",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.04, "swords": 0,
			"show": true, "auto": true, "lunge": true, "lunge_v": 90.0, "reach": 1.2, "fx": "agrab"},
		"fz_az2": {"aw": true, "name": "伏魔金刚", "seq": "fz_az2", "hit": 0.22, "chain": 0.3, "cancel": 0.4, "end": 0.45, "next": "fz_az3",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.4, "push": 0.08, "swords": 0,
			"show": true, "auto": true, "root": true, "armor": true, "fx": "aslam"},
		"fz_az3": {"aw": true, "name": "伏魔金刚", "seq": "fz_az3", "hit": 0.22, "chain": 0.3, "cancel": 0.4, "end": 0.45, "next": "fz_az4",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "lh", "tier": 1, "trauma": 0.4, "push": 0.08, "swords": 0,
			"show": true, "auto": true, "root": true, "armor": true, "fx": "aslam"},
		"fz_az4": {"aw": true, "name": "伏魔金刚", "seq": "fz_z2", "hit": 0.4, "chain": 99.0, "cancel": 0.7, "end": 0.85, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.7, "push": 0.12, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "aslam_big"},
		# ---- 觉醒 R 如来神掌（终结）：右掌擎天，天上一尊赤金法相俯身一掌拍下；整段由 kit 的 on_proj("rulai") 接管（rulai_palm.gd），全程无敌 ----
		"fz_ar": {"aw": true, "name": "如来神掌", "seq": "fz_ar", "hit": 0.4, "chain": 99.0, "cancel": 99.0, "end": 3.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"proj": "rulai", "root": true, "armor": true, "fx": "rulai"},
	},
	"skills": [
		{"key": "E", "name": "佛光掌", "desc": "推掌打出一枚青铜掌印，直飞 22 米（宽约 3 米，0.8，击退 + 硬直），中了挂「佛印」5 秒。按住蓄力最多 0.8 秒：掌印变大（宽 4.5 米、1.2、破防），蓄力中霸体。法相中变「天降掌」：掌印从天上拍在目标那里（4 米圈）", "cd": 7.0, "mp": 0.0,
			"awake_name": "千手佛光", "awake": "千手佛光：身后展开千手虚影，扇形连拍 6 掌（每掌 0.35，最后一掌推飞），每掌都挂佛印", "awake_cd": 7.0},
		{"key": "Z", "name": "金刚伏魔", "desc": "瞬身前扑 10 米抓人（对有佛印的 16 米，金色手臂把人拽回来），抓中提起来翻身砸地（合计 1.4，有佛印 +0.3）。投技：护体挡不住；抓空收招 0.6 秒、不能闪现取消。法相中再远 4 米", "cd": 9.0, "mp": 0.0,
			"awake_name": "伏魔金刚", "awake": "伏魔金刚：抓中后连摔三次（左、右、高高举起砸穿地面），合计 2.4，最后一下破防、砸出裂地", "awake_cd": 8.0},
		{"key": "Q", "name": "不动明王", "desc": "原地结印 1.2 秒：受到伤害 −60%，期间被近身打中就反震（0.6，震开 + 硬直 0.8）；结束时身周 5 米一圈小震波（0.4）。飞来的只减伤不反；能被抓、被破防的重手直接破架；架势中不能动。法相中反震变成一圈", "cd": 11.0, "mp": 0.0,
			"awake_name": "金钟罩", "awake": "金钟罩：青铜大钟罩下来（5 米，2 秒），钟内受伤 −70%、钟外飞进来的全部弹回；结束时钟鸣震开（1.0）。钟承受 3.0 就碎", "awake_cd": 10.0},
		{"key": "R", "name": "法天象地", "desc": "身后升起一尊 3.5 倍高的青铜法相，跟着你出招（10 秒）：M1 换成法相掌击（判定 +60%、每下 +0.15，第四掌挂佛印，打有佛印的人「印爆」+0.4）、E 变天降掌、Z 远 4 米、Q 反震成圈；受伤 −20%，但不能闪现、移动 −25%、更容易被擦到。再按 R 法相一掌镇地（6 米，0.9）提前收。冷却从法相结束算", "cd": 16.0, "mp": 0.0,
			"awake_name": "如来神掌", "awake": "终结「如来神掌」：天上云开，巨大的赤金法相俯身一掌拍向面前 40 米内最近的敌人（掌影预警 1 秒，能跑），9 米圈 3.0、破防。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
