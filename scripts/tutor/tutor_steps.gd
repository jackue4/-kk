extends RefCounted
## 新手教学的章节 / 步骤表（2026-12-08）。界面在 tutor_ui.gd，判定在 tutor_level.gd 的 _check_*。
##
## 每一步：
##   id | kind：info 只看说明（点按钮翻页）/ task 看完说明去做一件事，做到了自动进下一步
##   badge 标题左边黄色菱形里的字 | title 标题 | sub 标题右边的小字（第几课）
##   rows 左边一行行操作：{t 文字, k 操作 id（CTRL 的键；"" = 不带按键）, hi 高亮成黄色（这一步要做的）}
##   desc 底下一段灰字（两三行以内）
##   pic 右边预览：touch 手机按键示意 / 桌面键盘示意（按 rows 里的 k 高亮）、loop 玩法循环、realms 境界阶梯、planets 主城和星球、done 完成
##   clip 右边预览换成一段循环小视频（在教学场里录的示范，录法 scripts/tutor/tutor_clip.gd）；video 整张卡左边大视频（星球介绍片）
##   weapon 这一步讲哪把兵器：卡上的招名按它取（不看手里拿的），开始 / 继续练习时换到它
##   goal / goal_pc 练习时顶上目标条的字 | need 要做到几次 | check 判定（tutor_level.gd 的 _check_<check>）| ring 手机上圈哪颗按钮
## 操作 id 带「skill:N」的按手里那把武器的第 N 招取字 / 名字（kit.touch_text / skill_name）。
## 故意不写 class_name。

## 操作 id → 手机上 / 桌面上怎么按。tc = 手机上画的样子：圆片里一个字（按钮字）/ stick 摇杆 / swipe 右半屏滑 / pinch 双指；
## btn = touch_controls.gd 的 BUTTONS id（示意图上高亮哪颗）；pc = 桌面键帽上的字；keys = 键盘示意上高亮哪几颗；mouse = 鼠标示意上亮哪里（L / R / M 滚轮 / move）
const CTRL := {
	"move": {"tc": "stick", "pc": "W A S D", "keys": ["W", "A", "S", "D"]},
	"look": {"tc": "swipe", "pc": "鼠标", "mouse": "move"},
	"zoom": {"tc": "pinch", "pc": "滚轮", "mouse": "M"},
	"jump": {"tc": "飞", "btn": "move", "pc": "Space", "keys": ["Space"], "tc_note": "点"},
	"fly": {"tc": "飞", "btn": "move", "pc": "F", "keys": ["F"], "tc_note": "按住"},
	"land": {"tc": "落", "btn": "move", "pc": "F", "keys": ["F"], "tc_note": "点"},     # 飞行中同一个钮变成「落」
	"dash": {"tc": "闪", "btn": "dash", "pc": "Shift", "keys": ["Shift"]},
	"attack": {"tc": "攻", "btn": "attack", "pc": "J / 左键", "keys": ["J"], "mouse": "L"},
	"charge": {"tc": "攻", "btn": "attack", "pc": "按住 J", "keys": ["J"], "mouse": "L", "tc_note": "按住"},
	"guard": {"tc": "御", "btn": "guard", "pc": "K / 右键", "keys": ["K"], "mouse": "R", "tc_note": "按住"},
	"skill:0": {"btn": "shot", "pc": "E", "keys": ["E"]},
	"skill:1": {"btn": "art", "pc": "Z", "keys": ["Z"]},
	"skill:2": {"btn": "summon", "pc": "Q", "keys": ["Q"]},
	"skill:3": {"btn": "ult", "pc": "R", "keys": ["R"]},
	"weapon": {"tc": "换", "btn": "weapon", "pc": "1 / 2 / 3", "keys": ["1", "2", "3"]},
	"wheel": {"tc": "换", "btn": "weapon", "pc": "Tab", "keys": ["Tab"], "tc_note": "按住"},
	"awk": {"tc": "觉", "btn": "awk", "pc": "V", "keys": ["V"]},
	"fruit": {"tc": "果", "btn": "fruit", "pc": "X", "keys": ["X"]},
}

const BASIC := [
	{"id": "hello", "kind": "info", "badge": "仙", "title": "欢迎踏上仙途", "sub": "修仙世界",
	 "rows": [{"t": "天地灵气复苏，你是一名刚入道的修士"}, {"t": "斩妖除魔、积攒修为、突破境界"}, {"t": "收集上古传承，与天下修士斗法"},
		{"t": "一路从觉醒者修到超越者，登临绝巅", "hi": true}],
	 "desc": "这里是教学场：先把基本功练熟，再去主城和星球闯荡。", "pic": "loop"},
	{"id": "rules", "kind": "info", "badge": "练", "title": "教学场里神通全开", "sub": "试用",
	 "rows": [{"t": "教学中所有神通、兵器都先借你试用"}, {"t": "正式开打后：兵器随段位开放，技能随武器等级解锁"}, {"t": "前面的木桩只挨打、不还手，放心打", "hi": true}],
	 "desc": "随时可以点右上角「跳过教学」。之后想重温，在主城「境界」页里能再进来。", "pic": "touch"},
	# ---------- 3C ----------
	{"id": "move", "kind": "task", "badge": "1", "title": "移动", "sub": "基本功 · 一",
	 "rows": [{"t": "移动", "k": "move", "hi": true}, {"t": "视角", "k": "look"}],
	 "desc": "左半屏任意处按住拖动就是摇杆。走到前方地上的金色光圈里。",
	 "desc_pc": "W A S D 移动，鼠标转视角。走到前方地上的金色光圈里。",
	 "pic": "touch", "goal": "走进金色光圈", "need": 2, "check": "ring"},
	{"id": "look", "kind": "task", "badge": "2", "title": "视角", "sub": "基本功 · 二",
	 "rows": [{"t": "转动视角", "k": "look", "hi": true}, {"t": "拉近 / 拉远", "k": "zoom"}],
	 "desc": "右半屏空白处滑动转镜头，两指捏合缩放。环顾四周一圈。",
	 "desc_pc": "移动鼠标转镜头，滚轮缩放。环顾四周一圈。",
	 "pic": "touch", "goal": "转动镜头，环顾一圈", "need": 1, "check": "look"},
	# 2026-12-17 用户：通用的 F 超能飞行先注释掉（见 Player._unhandled_input），「跳跃与超能飞行」「加力飞行与撞穿建筑」两步一起注释掉；
	# 以后飞行挂到技能系统下面再接回来。闪身的序号从 5 改成 3。
#	# 2026-12-08 第二版，用户：「起飞 + 落地都要作为教学的一轮，现在没有落地，这个教学就算结束了……飞的光圈路径多加几轮」
#	# 2026-12-14 超能飞行（FL-01）：主题改成超能学院，飞行从御剑 / 遁光换成超人式飞行（有惯性、耗蓝、能加力、高段位撞穿建筑）
#	{"id": "fly", "kind": "task", "badge": "3", "title": "跳跃与超能飞行", "sub": "基本功 · 三",
#	 "rows": [{"t": "起飞", "k": "fly", "hi": true}, {"t": "视角往上抬、往前推：朝视线方向飞", "k": "move", "hi": true},
#		{"t": "依次穿过半空的四个光环"}, {"t": "飞行中再点一下：俯冲落地", "k": "land", "hi": true}],
#	 "desc": "飞起来有惯性：松手还会滑一段，飞快了拐弯要画弧线。飞行消耗能量（蓝条），耗尽会掉下来，落地后自己回。在主城往天上一直飞，能找到通往各关卡的星球。",
#	 "desc_pc": "按 F 起飞，鼠标往上抬、按住 W 朝看的方向飞，穿过四个光环后再按 F 俯冲落地。飞起来有惯性；飞行消耗能量（蓝条），耗尽会掉下来。在主城往天上一直飞，能找到各关卡的星球。",
#	 "pic": "touch", "goal": "起飞，穿过四个光环，再降落", "need": 5, "clip": "res://assets/tutor/fly.ogv", "check": "fly", "ring": "move"},
#	# 加力 + 撞穿建筑：撞穿要到「共鸣者」，教学场里借高段位的飞行本事给新人试（tutor_level.gd 的 flight.tier_as）
#	{"id": "ram", "kind": "task", "badge": "4", "title": "加力飞行与撞穿建筑", "sub": "基本功 · 四",
#	 "rows": [{"t": "飞行中按住不放：加力，越飞越快", "k": "dash", "hi": true}, {"t": "飞得够快，身周烧起冲破大气层的火焰"},
#		{"t": "烧着撞上去：把前面那栋房子撞穿", "hi": true}, {"t": "加力最费能量，留意蓝条"}],
#	 "desc": "段位越高飞得越快、烧得越旺。撞穿建筑要修到「共鸣者」，教学场里先借你试；没到段位或飞得太慢，撞上去只会被弹停。",
#	 "pic": "touch", "goal": "飞行中按住「闪」加力，撞穿那栋房子", "goal_pc": "飞行中按住 Shift 加力，撞穿那栋房子", "need": 2,
#	 "clip": "res://assets/tutor/ram.ogv", "check": "ram", "ring": "dash"},
	{"id": "dash", "kind": "task", "badge": "3", "title": "闪身", "sub": "基本功 · 三",
	 "rows": [{"t": "闪身：瞬间挪开，躲开来招", "k": "dash", "hi": true}, {"t": "移动中闪身朝移动方向", "k": "move"},
		{"t": "空中按住不放：朝推的方向一路快冲", "k": "dash"}],
	 "desc": "被围住、看到对手蓄力时，闪身是保命的第一招。和人斗法要靠它冲到身边。",
	 "pic": "touch", "goal": "闪身两次", "need": 2, "clip": "res://assets/tutor/dash.ogv", "check": "dash", "ring": "dash"},
	# ---------- 格斗 ----------
	{"id": "combo", "kind": "task", "badge": "拳", "title": "普通攻击：连段", "sub": "格斗 · 一",
	 "rows": [{"t": "普通攻击（连点打出连段）", "k": "attack", "hi": true}, {"t": "连段中推摇杆：变招派生", "k": "move"}],
	 "desc": "靠近木桩连续点「攻」。在地上出手会直接腾空进入空战，连段最后一下把对手打飞，再点「攻」追上去打。",
	 "desc_pc": "靠近木桩连按 J（或鼠标左键）。在地上出手会直接腾空进入空战，连段最后一下把对手打飞，再按会追上去打。",
	 "pic": "touch", "goal": "对木桩打出 5 连击", "need": 5, "clip": "res://assets/tutor/combo.ogv", "check": "combo", "ring": "attack"},
	# 2026-12-08 用户：「普通攻击变招派生，我希望你也录制一个视频说明，就在这个测试场景录制」
	{"id": "derive", "kind": "task", "air": true, "badge": "变", "title": "变招派生", "sub": "格斗 · 二",
	 "rows": [{"t": "连段中前推 + 攻：挑月", "k": "move", "hi": true}, {"t": "后拉 + 攻：坠星（往下砸）"}, {"t": "左右 + 攻：绕身击（绕到背后）"},
		{"t": "贴身时后拉 + 攻：擒拿抡摔"}],
	 "desc": "先点「攻」打两下，第三下推着摇杆再点。把人挑飞后再点「攻」，飞上去接着打。",
	 "desc_pc": "先按 J 打两下，第三下按着 W / S / A D 再按 J。把人挑飞后再按 J，飞上去接着打。",
	 "pic": "touch", "clip": "res://assets/tutor/derive.ogv", "weapon": "fist",
	 "goal": "连段里推摇杆，打出两种变招", "goal_pc": "连段里按着方向键，打出两种变招", "need": 2, "check": "derive", "ring": "attack"},
	{"id": "smash", "kind": "task", "badge": "破", "title": "蓄力重击", "sub": "格斗 · 三",
	 "rows": [{"t": "按住蓄力，松手打出重击", "k": "charge", "hi": true}, {"t": "松手时推摇杆往前：挑飞", "k": "move"}],
	 "desc": "蓄满的重击能打破对手的护体、把人轰飞。对手缩在护体里时就用它。",
	 "pic": "touch", "goal": "蓄力重击打中木桩", "need": 1, "clip": "res://assets/tutor/smash.ogv", "check": "smash", "ring": "attack"},
	{"id": "guard", "kind": "task", "air": true, "badge": "御", "title": "护体", "sub": "格斗 · 四",
	 "rows": [{"t": "按住护体，挡下攻击", "k": "guard", "hi": true}, {"t": "没人打你时一直按住：聚气回灵力", "k": "guard"}, {"t": "被连打时点一下：挣脱", "k": "guard"}, {"t": "对手出招一瞬点护体：瞬身躲开，再点攻反击", "k": "guard"}],
	 "desc": "护体在空战里用（先点「攻」腾空）。能挡住大部分拳脚，但会被蓄力重击打破。",
	 "desc_pc": "护体在空战里用（先按 J 腾空）。能挡住大部分拳脚，但会被蓄力重击打破。",
	 "pic": "touch", "goal": "按住护体（会转成聚气）", "need": 1, "clip": "res://assets/tutor/guard.ogv", "check": "guard", "ring": "guard"},
	{"id": "skills", "kind": "task", "air": true, "badge": "技", "title": "四个技能", "sub": "格斗 · 五",
	 "rows": [{"t": "技能一", "k": "skill:0", "hi": true}, {"t": "技能二", "k": "skill:1", "hi": true}, {"t": "技能三", "k": "skill:2", "hi": true}, {"t": "技能四", "k": "skill:3", "hi": true}],
	 "desc": "技能键在空战中才浮出来（先点「攻」腾空）。技能一、三会持续几秒：按住就放、松手就停、再按接着放，按着拖动就能瞄准。每招有冷却。",
	 "desc_pc": "E Z Q R 四个技能，在空战中放（先按 J 腾空）。E、Q 会持续几秒：按住就放、松手就停、再按接着放，跟着准星走。每招有冷却。",
	 "pic": "touch", "goal": "四个技能各放一次", "need": 4, "check": "skills",
	 # 2026-12-08 用户：「四个技能的格斗，我希望右侧也是一个快速的视频教学，让玩家先看看」
	 "clip": "res://assets/tutor/skills.ogv", "weapon": "fist"},
	{"id": "weapon", "kind": "task", "badge": "换", "title": "兵器：拳 · 剑 · 法诀", "sub": "兵器 · 一",
	 "rows": [{"t": "切换到下一把兵器", "k": "weapon", "hi": true}, {"t": "按住出轮盘，滑到想要的那把", "k": "wheel"}],
	 "desc": "同一个人，三把兵器三套打法：拳重连段，剑远近兼顾，法诀放法术。现在换成剑。",
	 "desc_pc": "数字键 1 拳、2 剑、3 法诀，Tab 轮着换。现在按 2 换成剑。",
	 "pic": "touch", "goal": "换成剑", "need": 1, "clip": "res://assets/tutor/weapon.ogv", "check": "weapon", "ring": "weapon"},
	{"id": "sword", "kind": "task", "air": true, "badge": "剑", "title": "剑的招式", "sub": "兵器 · 二",
	 "rows": [{"t": "剑的连段", "k": "attack"}, {"t": "剑招一", "k": "skill:0", "hi": true}, {"t": "剑招二", "k": "skill:1"}, {"t": "剑招三", "k": "skill:2", "hi": true}],
	 "desc": "剑的四招和拳完全不同：刀光能隔空打远处的人，留下的剑痕最后一起引爆。",
	 "pic": "touch", "weapon": "sword", "goal": "用剑放出两种剑招", "need": 2, "clip": "res://assets/tutor/sword.ogv", "check": "sword"},
	# 2026-12-08 用户：「对波的教学也可以加入」→ 同日更正「我说的飞剑对波……是剑武器蓄力后的」：剑按住蓄力、松手放出的那道刀光
	# 和迎面来的另一道蓄力刀光撞上、强度一样 → 顶住相持、黑白一帧、一起炸碎（cg_wave → cg_clash）。木桩这一步隔一会儿蓄力朝你放一道，
	# 你放出蓄力刀光时它也立刻还一道一样强的（tutor_level._foe_wave，教学里放宽：保证对得上）
	{"id": "clash", "kind": "task", "air": true, "badge": "波", "title": "对波：蓄力刀光对冲", "sub": "兵器 · 三",
	 "rows": [{"t": "木桩身上一圈光往里收：它在蓄力"}, {"t": "你也按住「攻」蓄力", "k": "charge", "hi": true},
		{"t": "对着它松手：两道刀光迎面相撞就是对波", "hi": true}],
	 "desc": "两道一样强的蓄力刀光撞在一起会顶住、相持、一起炸碎；不一样强的，强的那道把弱的劈开接着飞。",
	 "desc_pc": "按住 J 蓄力，对着木桩松手。两道一样强的蓄力刀光撞在一起会顶住、相持、一起炸碎。",
	 "pic": "touch", "weapon": "sword", "goal": "蓄力放刀光，和木桩的刀光对冲一次", "need": 1, "clip": "res://assets/tutor/clash.ogv", "check": "clash", "ring": "attack"},
	{"id": "awaken", "kind": "task", "air": true, "badge": "觉", "title": "觉醒", "sub": "兵器 · 四",
	 "rows": [{"t": "打斗攒满觉醒槽后：觉醒", "k": "awk", "hi": true}, {"t": "觉醒后四招全部换成更强的", "k": ""}, {"t": "第四招变成终结技，放完觉醒结束", "k": "skill:3"}],
	 "desc": "正式战斗里觉醒槽要靠打出来；这里先给你攒满了。空战中「觉」才会浮出来。",
	 "desc_pc": "正式战斗里觉醒槽要靠打出来；这里先给你攒满了。空战中按 V 觉醒。",
	 "pic": "touch", "goal": "觉醒", "need": 1, "clip": "res://assets/tutor/awaken.ogv", "check": "awaken", "ring": "awk"},
	{"id": "finisher", "kind": "task", "air": true, "badge": "终", "title": "终结技", "sub": "兵器 · 五",
	 "rows": [{"t": "觉醒中放第四招：终结技", "k": "skill:3", "hi": true}],
	 "desc": "终结技是觉醒的收尾大招，伤害最高。觉醒结束了也没关系，教学里会再给你攒满。",
	 "pic": "touch", "goal": "觉醒中放出终结技", "need": 1, "clip": "res://assets/tutor/finisher.ogv", "check": "finisher"},
	# 2026-12-08 用户：「让玩家跟木头人实战一下」—— 木桩这回开 AI 还手（打得轻、气血少），打倒算过
	{"id": "spar", "kind": "task", "air": true, "badge": "战", "title": "实战：和木头人过招", "sub": "出师",
	 "rows": [{"t": "木头人这回会还手了", "hi": true}, {"t": "连段、变招、技能、护体、闪身都用上"}, {"t": "拳、剑随时换"}, {"t": "把它打倒就算出师", "hi": true}],
	 "desc": "它下手不重；就算被打倒，也会马上扶你起来接着打。",
	 "pic": "touch", "goal": "把木头人打倒", "need": 1, "check": "spar"},
	# ---------- 玩法 ----------
	{"id": "realm", "kind": "info", "badge": "境", "title": "修为与境界", "sub": "玩法 · 一",
	 "rows": [{"t": "打怪、击败修士，修为当场涨"}, {"t": "修为满了自动突破，不用丹药、不用渡劫"}, {"t": "段位越高越强，还会开放新兵器、新玩法", "hi": true}],
	 "desc": "觉醒者 → 掌控者 → 共鸣者 → 超限者 → 领域者 → 支配者 → 规则者 → 超越者，每个境界三层。", "pic": "realms"},
	# 2026-12-17 用户：「剑武器，拳头武器……这些武器的所有技能+技能属性成长……每个不同的等级阶段，解锁新的技能+技能属性成长……并且在新手教学关说明」。
	# 表在 weapon_xp/wx_skill.gd（STAGES / UNLOCK / DMG_PER_LV…），这几行字是照着写死的：改那边要同步改这里；右边阶梯图 pic wlv 直接读表（tutor_ui._pic_wlv）
	{"id": "wlv", "kind": "info", "badge": "级", "title": "武器等级：技能一招招解锁", "sub": "玩法 · 二",
	 "rows": [{"t": "拳、剑各有等级：用哪把打怪，哪把涨经验"}, {"t": "Lv1 / 5 / 10 / 15 解锁技能一 / 二 / 三 / 四", "hi": true},
		{"t": "每升一级技能伤害 +1%，时长、射程、剑数也涨"}, {"t": "Lv20 冷却 −10% · Lv25 觉醒 +3 秒 · Lv30 冷却 −20%"}],
	 "desc": "底部最长的那根细条就是手里武器的经验，换武器跟着切。教学场里四招先借你用；出去以后按武器等级一招招解锁，剑开放后从 Lv1 练起。",
	 "pic": "wlv"},
	{"id": "world", "kind": "info", "badge": "城", "title": "主城与星球", "sub": "玩法 · 三",
	 "rows": [{"t": "主城：坊市、境界、擂台、灵田都在这里"}, {"t": "头顶的星球：涩谷、旧金山、试剑台"}, {"t": "随时飞进去、随时回来，同一颗星上的人都在一起", "hi": true}],
	 "desc": "主城的擂台能和真人一对一切磋；万仙斗法场里能看到满天的修士在斗法。", "pic": "planets",
	 # 2026-12-08 用户：「你录制一个自由视角即可，介绍一下每个星球，然后将这段视频，放在新手教学里面」—— 录法见 scripts/tutor/tutor_film.gd
	 "video": "res://assets/tutor/planets.ogv"},
	{"id": "later", "kind": "info", "badge": "传", "title": "以后还会开放", "sub": "玩法 · 四",
	 "rows": [{"t": "上古传承：吃下变身，四招换成传承招式"}, {"t": "法诀：第三把兵器，排好诀链连放法术"}, {"t": "开放的时候会再请你回教学场试一试", "hi": true}],
	 "desc": "现在去主城吧。", "pic": "loop"},
	{"id": "done", "kind": "info", "badge": "✓", "title": "教学完成", "sub": "",
	 "rows": [{"t": "基本功已经练成，可以出发了", "hi": true}, {"t": "想再练一会儿：留在教学场接着打木桩"}],
	 "desc": "之后想重温，在主城「境界」页里能再进来。", "pic": "done", "end": true},
]

const FAJUE := [
	{"id": "fj_what", "kind": "info", "badge": "诀", "title": "法诀开放了", "sub": "法诀 · 一",
	 "rows": [{"t": "法诀是第三把兵器：拿着它点「攻」放法术"}, {"t": "主城「法诀」页里排诀链：法术 + 修饰"}, {"t": "「攻」按诀链一道道放出去，放完一轮回灵", "hi": true}],
	 "desc": "法诀没有觉醒和四个技能，全看你怎么排诀链。功法残谱在大世界里能捡到。", "pic": "touch"},
	{"id": "fj_switch", "kind": "task", "badge": "换", "title": "换成法诀", "sub": "法诀 · 二",
	 "rows": [{"t": "切换兵器", "k": "weapon", "hi": true}, {"t": "按住出轮盘挑法诀", "k": "wheel"}],
	 "desc": "法诀这把兵器手边会有一个风火轮：外圈的光表示这一轮还剩几发。",
	 "desc_pc": "按 3 换成法诀。法诀手边会有一个风火轮：外圈的光表示这一轮还剩几发。",
	 "pic": "touch", "goal": "换成法诀", "need": 1, "clip": "res://assets/tutor/weapon.ogv", "check": "fj_weapon", "ring": "weapon"},
	{"id": "fj_cast", "kind": "task", "badge": "法", "title": "放出法诀", "sub": "法诀 · 三",
	 "rows": [{"t": "放出诀链上的下一道", "k": "attack", "hi": true}, {"t": "边放边闪身走位", "k": "dash"}],
	 "desc": "对着木桩连放，看看你的诀链怎么打。",
	 "pic": "touch", "goal": "放出 6 道法诀", "need": 6, "clip": "res://assets/tutor/fajue.ogv", "check": "fj_cast", "ring": "attack"},
	{"id": "fj_done", "kind": "info", "badge": "✓", "title": "法诀学会了", "sub": "",
	 "rows": [{"t": "回主城点「法诀」，试试别的法术和修饰", "hi": true}],
	 "desc": "", "pic": "done", "end": true},
]

const INHERIT := [
	{"id": "inh_what", "kind": "info", "badge": "传", "title": "上古传承开放了", "sub": "传承 · 一",
	 "rows": [{"t": "主城「启灵」抽取传承，「图鉴」里收藏"}, {"t": "本命传承：战斗中吃下，一段时间里变身"}, {"t": "变身后四招全换成传承的招式", "hi": true}],
	 "desc": "品阶从凡阶到帝阶，境界够了才能用。多用会涨熟练，解锁更多招式和觉醒。", "pic": "touch"},
	{"id": "inh_eat", "kind": "task", "air": true, "badge": "果", "title": "吃下传承", "sub": "传承 · 二",
	 "rows": [{"t": "吃下本命传承", "k": "fruit", "hi": true}],
	 "desc": "「果」在空战中才浮出来（先点「攻」腾空）。",
	 "desc_pc": "空战中按 X 吃下（先按 J 腾空）。",
	 "pic": "touch", "goal": "吃下传承", "need": 1, "clip": "res://assets/tutor/inherit.ogv", "check": "eat", "ring": "fruit"},
	{"id": "inh_skill", "kind": "task", "air": true, "badge": "招", "title": "传承招式", "sub": "传承 · 三",
	 "rows": [{"t": "传承招式一", "k": "skill:0", "hi": true}, {"t": "传承招式二", "k": "skill:1", "hi": true}, {"t": "攻击也换成传承的打法", "k": "attack"}],
	 "desc": "变身时间有限，时间到了会虚弱一会儿、进入冷却。",
	 "pic": "touch", "goal": "放出两招传承招式", "need": 2, "clip": "res://assets/tutor/inherit.ogv", "check": "inh_skill"},
	{"id": "inh_done", "kind": "info", "badge": "✓", "title": "传承学会了", "sub": "",
	 "rows": [{"t": "多吃多用，熟练涨了会开放更多招式", "hi": true}],
	 "desc": "", "pic": "done", "end": true},
]


static func chapter(ch: String) -> Array:
	match ch:
		"fajue":
			return FAJUE
		"inherit":
			return INHERIT
	return BASIC
