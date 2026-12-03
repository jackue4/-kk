extends RefCounted
## 上古传承「落英回风」（2026-12-02，凡阶 · 护；设计 _tasks/inherit/luoying_huifeng/DESIGN.md）：技能表 + 招式表。
## 按约定放在 scripts/inherit/luoying_huifeng/：inherit_registry.gd 自动登记（名录 def 留空），号段 1300~1329，招式 / 姿势前缀 lh10_。
## 对标 Blox Fruits 的 Portal（Parallel Escape 回到原处）+ Spin（Razor Wind）；倒流借 Tracer 的 Recall。核心「回」字诀：
##   传承中一直记着自己 3 秒走过的路（落英轨迹，终点有旋花标着）：E 花瓣镖飞出去会飞回来、Z 斩过去 0.8 秒后被风拽回起点、R 沿轨迹倒流回 3 秒前并找回一截血。
##   E 落英镖 → 千英回旋   Z 回风斩 → 三回斩   Q 落英障（拨开飞来的东西）→ 落英阵   R 回风（倒流 3 秒）→ 风回花落（终结：倒流 5 秒 + 风墙）
## E / Z / 觉醒 E / 觉醒 Z 是招式表里的 "show" 招（判定在 kit）；Q / R 不走招式表（Q 起架势、R 倒流由 kit 的 drive_move 接管移动）。故意不写 class_name。

const DUR := 15.0
const CD := 35.0
const WEAK := 1.5

const YINGFEN := Color(1.0, 0.55, 0.74)     # 平时：樱粉（嫩绿只做风线）
const FEIYING := Color(0.92, 0.2, 0.44)     # 觉醒：绯樱夜

const DEF := {
	"name": "落英回风", "title": "上古传承",
	"glyph": "落",
	"kit": "res://scripts/inherit/luoying_huifeng/kit_luoying_huifeng.gd", "node": "LuoyingHuifengKit", "look": "res://scripts/inherit/luoying_huifeng/look_luoying_huifeng.gd",
	"palette": {"base": YINGFEN, "aw": FEIYING, "ui": Color(0.78, 0.3, 0.48), "ui_aw": Color(0.66, 0.1, 0.28), "btn": YINGFEN, "btn_aw": FEIYING},
	"desc": "落英回风：15 秒里四招换成「回」字诀 —— 身后 3 秒走过的路上落着花瓣（终点一团旋花），花瓣镖飞出去还会飞回来、回风斩斩过去 0.8 秒后被风拽回起点、回风沿轨迹倒流回 3 秒前并找回这 3 秒掉的血的四成。打了就跑、守在终点能等到他。结束后虚弱 1.5 秒，冷却 35 秒。",
	"dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lh10_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"touch": ["镖", "斩", "障", "回"], "touch_awake": ["旋", "三", "阵", "落"],
	"moves": {
		# ---- 吃下去：樱枝一抖，花瓣往外卷再倒卷回来（霸体，只摆姿势；画面在 kit 的 "eat"）----
		"lh10_eat": {"name": "落英回风", "seq": "lh10_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.9, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.15, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "eat"},
		"lh10_awk": {"aw": true, "name": "落英", "seq": "lh10_eat", "hit": 0.3, "chain": 99.0, "cancel": 99.0, "end": 0.9, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "awk"},
		# ---- E 落英镖：右手横着一扫，一扇五片花瓣刃飞出去（镖自己飞回来，人马上能动）----
		"lh10_e": {"name": "落英镖", "seq": "lh10_fan", "hit": 0.12, "chain": 99.0, "cancel": 0.28, "end": 0.36, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.05, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "e"},
		# ---- Z 回风斩：冲刺一斩 9 米（位移由 kit 每帧给）；0.8 秒后被风拽回起点（kit 的 drive_move）----
		"lh10_z": {"name": "回风斩", "seq": "lh10_slash", "hit": 0.08, "chain": 99.0, "cancel": 0.38, "end": 0.42, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.18, "push": 0.05, "swords": 0,
			"show": true, "root": true, "fx": "z"},
		# ---- 觉醒 E 千英回旋：花瓣先在身周绕三圈（1 秒），再飞向最近的三个人、飞回来 ----
		"lh10_ae": {"aw": true, "name": "千英回旋", "seq": "lh10_spin", "hit": 0.1, "chain": 99.0, "cancel": 0.5, "end": 0.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.08, "push": 0.0, "swords": 0,
			"show": true, "root": true, "fx": "ae"},
		# ---- 觉醒 Z 三回斩：1.5 秒里从三个方向冲过去斩、每次都被拽回起点（位移由 kit 每帧给）----
		"lh10_az": {"aw": true, "name": "三回斩", "seq": "lh10_slash3", "hit": 0.06, "chain": 99.0, "cancel": 1.55, "end": 1.6, "next": "",
			"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
			"show": true, "root": true, "armor": true, "fx": "az"},
	},
	"skills": [
		{"key": "E", "name": "落英镖", "desc": "一扇五片花瓣刃（50°）飞出去 12 米再拐弯飞回手上（来回 0.9 秒）：去程每片 0.2、回程每片 0.18，同一人一次最多 0.55。回程是朝你飞的直线：别站在你和刃中间。护体挡得住", "cd": 6.0, "mp": 0.0,
			"awake_name": "千英回旋", "awake": "千英回旋：花瓣先在身周绕三圈（1 秒，碰到 0.1），再飞向最近的三个人、飞回来（去 0.3 + 回 0.3，同一人最多 0.9）", "awake_cd": 6.0},
		{"key": "Z", "name": "回风斩", "desc": "冲刺一斩 9 米（0.6、击退）；0.8 秒后被风拽回起点（0.25 秒，霸体不无敌），回程路上再斩一下 0.25。起点那 0.8 秒里有一团旋风标着：追到起点等他", "cd": 8.0, "mp": 0.0,
			"awake_name": "三回斩", "awake": "三回斩：1.5 秒里从三个方向冲过去斩、每次都被拽回起点（每段 0.3 + 回程 0.12，最多 1.2）", "awake_cd": 8.0},
		{"key": "Q", "name": "落英障", "desc": "身周 3.5 米一圈花瓣风暴 2 秒：拨开飞来的东西（最多 4 下）；进圈的人每 0.4 秒 0.12、往外推（最多三下）；自己移动 ×0.6。圈外等 2 秒再打", "cd": 12.0, "mp": 0.0,
			"awake_name": "落英阵", "awake": "落英阵：3 秒、5 米；进圈的人被花瓣黏住（一下一顿）、每 0.5 秒 0.15（最多四下），拨开飞来的东西（最多 6 下）", "awake_cd": 11.0},
		{"key": "R", "name": "回风", "desc": "倒流：沿落英轨迹倒放回 3 秒前的位置（0.45 秒，无敌），找回这 3 秒掉的血的四成（真人对打 25%，一次最多 20% 血量）；轨迹边 1.8 米的人被花瓣割 0.35，到站一圈 3 米 0.45。终点一直有旋花标着：守在终点等他", "cd": 14.0, "mp": 0.0,
			"awake_name": "风回花落", "awake": "终结「风回花落」：倒流 5 秒的轨迹（0.8 秒），整条轨迹炸成一道花瓣风墙（2.5 米内 1.0）+ 到站 4 米 0.8；找回 5 秒掉的血的六成（真人 35%）。放完觉醒和传承一起结束", "awake_cd": 3.0, "finisher": true},
	],
}
