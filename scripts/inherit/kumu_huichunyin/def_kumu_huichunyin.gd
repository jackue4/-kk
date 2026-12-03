extends RefCounted
## 上古传承「枯木回春印」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/kumu_huichunyin/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/kumu_huichunyin/：inherit_registry.gd 自动登记（名录 def 留空），号段 1900~1929，招式 / 姿势前缀 kh30_。
## 对标 Blox Fruits 的 Phoenix（Regeneration Flames）+ Diamond（Encrust 减伤）+ Buddha（站桩打法）。核心「扎根 + 春意」：
##   Q 扎根：不能动、不能闪（按闪 = 拔根）、减伤、不吃击退、慢慢回血；挨一下 +1 春意、站满 1.5 秒 +1（最多 5）；摇杆改推地上的准星圈，E / R 从准星圈放。
##   E 枯藤缚 → 千藤林   Z 回春 → 万木回春   Q 扎根 → 神木（8 米灵木、树枝自己抽人）   R 枯木逢春（吃春意开花）→ 一树春风（终结）
## 招式都是 "show"：判定在 kit。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const XINLV := Color(0.42, 0.82, 0.3)       # 平时：新绿（主体是枯褐树皮，新绿只在叶 / 缝）
const CHUNHUA := Color(1.0, 0.66, 0.78)     # 觉醒：春华（桃花）

const DEF := {
	"name": "枯木回春印", "title": "上古传承",
	"glyph": "枯",
	"kit": "res://scripts/inherit/kumu_huichunyin/kit_kumu_huichunyin.gd", "node": "KumuHuichunyinKit", "look": "res://scripts/inherit/kumu_huichunyin/look_kumu_huichunyin.gd",
	"palette": {"base": XINLV, "aw": CHUNHUA, "ui": Color(0.26, 0.5, 0.16), "ui_aw": Color(0.78, 0.36, 0.5), "btn": XINLV, "btn_aw": CHUNHUA},
	"desc": "枯木回春印：15 秒里四招换成扎根的老树 —— Q 扎下去不能动、减伤、不吃击退、慢慢回血，挨打攒「春意」（头顶的叶子，最多五片）；扎根时摇杆改推地上的准星圈，藤蔓从准星圈里钻出来打人；R 把春意一口气开成花：伤害 + 回血。按闪 = 拔根。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "kh30_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["藤", "春", "根", "花"], "touch_awake": ["林", "万", "木", "风"],
	"moves": {
		# ---- 吃下去：双手往下一按，脚下一圈新绿气浪，枯枝冠抽芽 ----
		"kh30_eat": {"name": "枯木回春印", "seq": "kh30_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		# ---- 觉醒开场：枯枝冠一下子抽芽开花，脚下一圈花瓣气浪 ----
		"kh30_awk": {"aw": true, "name": "春华", "seq": "kh30_awk", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 枯藤缚：右手往目标点一指（地面裂开 0.45 秒后枯藤钻出来；画面 / 判定在 kit）----
		"kh30_e": {"name": "枯藤缚", "seq": "kh30_point", "hit": 0.12, "chain": 99.0, "cancel": 0.3, "end": 0.36, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.04, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 回春：双手往外一推（回血 1.5 秒回完 + 一圈新绿气浪推人）----
		"kh30_z": {"name": "回春", "seq": "kh30_push", "hit": 0.14, "chain": 99.0, "cancel": 0.36, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.12, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- Q 扎根：蹲下双手按地（0.25 秒扎下去，之后是扎根状态，不是招式）----
		"kh30_q": {"name": "扎根", "seq": "kh30_plant", "hit": 0.22, "chain": 99.0, "cancel": 0.32, "end": 0.36, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "q"},
		# ---- R 枯木逢春：双手往上一托（花苞 0.4 秒后一起开）----
		"kh30_r": {"name": "枯木逢春", "seq": "kh30_lift", "hit": 0.1, "chain": 99.0, "cancel": 0.5, "end": 0.56, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.1, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "r"},
		"kh30_ae": {"aw": true, "name": "千藤林", "seq": "kh30_point", "hit": 0.12, "chain": 99.0, "cancel": 0.32, "end": 0.38, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.06, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		"kh30_az": {"aw": true, "name": "万木回春", "seq": "kh30_push", "hit": 0.14, "chain": 99.0, "cancel": 0.36, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "az"},
		"kh30_aq": {"aw": true, "name": "神木", "seq": "kh30_plant", "hit": 0.22, "chain": 99.0, "cancel": 0.32, "end": 0.36, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.25, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "aq"},
		# ---- 觉醒 R 一树春风（终结）：灵木满树开花（蓄 1 秒）→ 三阵花雨；放完觉醒和传承一起结束 ----
		"kh30_ar": {"aw": true, "name": "一树春风", "seq": "kh30_bloom", "hit": 0.08, "chain": 99.0, "cancel": 99.0, "end": 2.2, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.3, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "ar"},
	},
	"skills": [
		{"key": "E", "name": "枯藤缚", "desc": "目标点（平时 14 米内最近的人脚下；扎根时 = 准星圈，22 米内）地面裂开 0.45 秒（预警圈 2.4 米）→ 一丛枯藤钻出来：0.5、绊住、轻挑。看到地上裂纹就走出圈", "cd": 6.0, "mp": 0.0,
			"awake_name": "千藤林", "awake": "千藤林：从你（扎根 = 从准星圈往回）到目标一排 5 丛藤，一丛接一丛钻出来（每丛 0.3，同一人最多 0.9）", "awake_cd": 6.0},
		{"key": "Z", "name": "回春", "desc": "1.5 秒回 10% 气血（真人对打 5%）+ 身周 4 米一圈新绿气浪：0.25、往外推；扎根中回 15%（真人 7%）、圈 5.5 米。回血打不断，但回的时候挨的打比回的多就白回", "cd": 11.0, "mp": 0.0,
			"awake_name": "万木回春", "awake": "万木回春：自己回 15%（真人 7%），身周 5 米一圈气浪 0.35、往外推", "awake_cd": 10.0},
		{"key": "Q", "name": "扎根", "desc": "扎下去（脚下一圈树根炸开 3 米：0.2）→ 扎根最长 6 秒：不能动、减伤 35%（真人 25%）、不吃击退、每秒回 1.5%；挨一下 +1 春意、站满 1.5 秒 +1（最多 5）；摇杆推地上的准星圈（22 米）。再按 Q / 按闪 / 到时 = 拔根（0.3 秒收招），冷却从拔根算。破法：拉开距离风筝、绕背", "cd": 10.0, "mp": 0.0,
			"awake_name": "神木", "awake": "神木：扎根成一棵 8 米的灵木 4 秒：减伤 50%（真人 35%），树枝自己抽 7 米内的人（每 0.8 秒 0.15）", "awake_cd": 11.0},
		{"key": "R", "name": "枯木逢春", "desc": "春意开花：身周 6 米一圈花开（先冒 0.4 秒花苞）：0.5 + 0.08 × 春意（最多 0.9）、回 2% × 春意；扎根中在准星圈放（4.5 米），圈里的人被树根定 0.8 秒（真人 0.5）。春意少时很弱", "cd": 14.0, "mp": 0.0,
			"awake_name": "一树春风", "awake": "终结「一树春风」：灵木满树开花（蓄 1 秒，9 米预警圈）→ 三阵花雨（每阵 0.6），圈里的人定 1 秒；自己回 25%（真人 12%）。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
