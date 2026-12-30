extends RefCounted
## NQ-01 新手任务 · 任务表和教学卡表（设计 _tasks/newbie/DESIGN.md，负责人 2026-12-22 审过）。
## 只放数据和取字的小函数：改文案、次数、顺序只动这里。编号记在存档里，中间空着的（2-5）别拿来给新任务用。界面在 qs_track.gd（追踪条）、qs_card.gd（教学卡）。
##
## 任务字段：
##   id | ch 第几章 | title 任务名 | goal 追踪条上那一行 | who 谁发的 | say 发任务时说的话 | card 接到时弹哪张教学卡（"" = 不弹）
##   kind：reach 走到 at / act 把 acts 里的动作都做够 / level 升到 need 级 / talk 和 at 的接头人说话
##   at：地点名（qs_anchor 把名字换成坐标；关卡还在改，这里不写坐标）。"mob" "site" "elite" "gate" = 最近一个怪群 / 搜点 / 精英 / 亮着的传送阵；"" = 不指路
##   acts：[[动作, 次数], …]，追踪条显示第一项没做够的
##   btn：手机上圈哪颗按钮（touch_controls.gd 的 BUTTONS id）；空 = 不圈
##   hall：在学院里做的（人在涩谷时，追踪条先指回传送阵）；first：看完教学卡才算数（开背包这种，之前随手点过也要看一眼）
##   hi：当面接的任务，说正事之前先打个招呼（写了 hi = 接头人当面说，要点「接受」）；hint：[手机, 电脑] 对话条底下一行操作提示
##   clear：打怪的任务。次数 / 等级够了还不算完，交过手的那几群怪全倒下才收尾（qs_ctl._left，负责人 2026-12-23）；没写的任务只等「追着我的怪」打掉
##   tip：圈按钮时圈旁边那几个字；bye：talk 类走到跟前才说的话
##   srv：完成与否服务端自己判断得出来。以后发奖励只能挂在 srv = true 的任务上（DESIGN 第 10 节）
##
## 文案记号：【词】= 粉色关键词；{键} = 按手机 / 电脑换成对应按键（KEYS）。
## 故意不写 class_name：const QD := preload("res://scripts/quest/qs_defs.gd")。

const CHAPTERS := ["鸟居下的集合", "开车去竹下通", "海边的摩天轮"]

## 接头人（暂名）
const WHO := {"rin": "凛", "komachi": "小满", "misaki": "阿岬"}

const QUESTS := [
	# ---- 第一章 神宫参道 ----
	{"id": "1-1", "ch": 1, "title": "鸟居下集合", "goal": "到鸟居下集合", "kind": "reach", "at": "rin", "who": "rin", "card": "", "btn": "", "srv": true,
	 "say": "新来的？往前走，我在鸟居下面。", "hint": ["左边摇杆走路，右边滑动转视角", "WASD 走路，鼠标转视角"]},
	{"id": "1-2", "ch": 1, "title": "穿过祭典街", "goal": "跑到石板广场", "kind": "reach", "at": "plaza", "who": "rin", "card": "", "btn": "dash", "srv": true,
	 "hi": "到了？我是凛，带新生的。", "say": "广场那边有晶石怪，跑起来，跟上。", "hint": ["长按闪避键疾跑", "长按 Shift 疾跑"], "tip": "长按疾跑"},
	{"id": "1-3", "ch": 1, "title": "第一场架", "goal": "打倒附近的怪", "kind": "act", "at": "mob", "acts": [["kill", 3], ["combo", 1]], "who": "rin", "card": "attack", "btn": "attack", "srv": false, "clear": true,
	 "say": "就它们。连着打，别停手。", "tip": "连着点"},
	{"id": "1-4", "ch": 1, "title": "别站着挨打", "goal": "闪开攻击", "kind": "act", "at": "mob", "acts": [["dodge", 3]], "who": "rin", "card": "dodge", "btn": "dash", "srv": false, "clear": true,
	 "say": "它抬手的时候，闪开。", "tip": "看它抬手就点"},
	{"id": "1-5", "ch": 1, "title": "放一招", "goal": "用技能打中敌人", "kind": "act", "at": "mob", "acts": [["skill", 2]], "who": "rin", "card": "skill", "btn": "shot", "srv": false, "clear": true,
	 "say": "你自己的超能，用出来看看。", "tip": "点这里放技能"},
	{"id": "1-6", "ch": 1, "title": "翻翻看", "goal": "搜两处箱子", "kind": "act", "at": "site", "acts": [["search", 2], ["pick", 1]], "who": "rin", "card": "search", "btn": "", "srv": true,
	 "say": "摊位边上常有别人落下的东西。"},
	{"id": "1-7", "ch": 1, "title": "看看背包", "goal": "打开背包", "kind": "act", "at": "", "acts": [["bag", 1]], "who": "rin", "card": "bag", "btn": "", "srv": false, "first": true,
	 "say": "先别急，还没带回去。"},
	{"id": "1-8", "ch": 1, "title": "化身巨龙", "goal": "变身打倒石台上的精英", "kind": "act", "at": "shrine", "acts": [["trial", 1], ["elite", 1]], "who": "rin", "card": "dragon", "btn": "fruit", "srv": true, "clear": true,
	 "say": "上面那只不好打。这次让你用一回真本事。", "tip": "走近了再点，变身"},
	{"id": "1-9", "ch": 1, "title": "带回去", "goal": "去鸟居传送阵撤离", "kind": "act", "at": "torii_gate", "acts": [["extract", 1]], "who": "rin", "card": "extract", "btn": "", "srv": true,
	 "say": "站进传送阵，别被打断。"},
	{"id": "1-10", "ch": 1, "title": "穿上它", "goal": "在备战里穿一件装备", "kind": "act", "at": "", "acts": [["equip", 1]], "who": "rin", "card": "gear", "btn": "", "srv": true, "hall": true,
	 "say": "带回来的才是你的。穿上试试。", "hint": ["点右上角的「备战」", "点右上角的「备战」，或按 B"]},
	# ---- 第二章 竹下通 ----
	{"id": "2-1", "ch": 2, "title": "再出发", "goal": "走进超能传送门", "kind": "reach", "at": "city", "who": "komachi", "card": "", "btn": "", "srv": true, "hall": true,
	 "say": "小满在竹下通等你，有点远。"},
	{"id": "2-2", "ch": 2, "title": "你的第一辆车", "goal": "召唤载具，坐上去", "kind": "act", "at": "", "acts": [["ride", 1]], "who": "komachi", "card": "car", "btn": "car", "srv": false,
	 "say": "打开手机，里面有辆车是你的。", "tip": "点这里召唤载具"},
	{"id": "2-3", "ch": 2, "title": "沿外圈开过去", "goal": "去竹下通找小满", "kind": "reach", "at": "komachi", "via": ["ring_1", "ring_2", "ring_3"], "who": "komachi", "card": "", "btn": "", "srv": true,
	 "say": "走外圈，别往市中心拐。"},
	{"id": "2-4", "ch": 2, "title": "商店街清场", "goal": "升到 4 级", "kind": "level", "need": 4, "at": "mob", "who": "komachi", "card": "", "btn": "", "srv": true, "clear": true,
	 "hi": "你就是凛说的新生？我是小满。", "say": "店都不敢开门了，帮个忙。"},
	{"id": "2-6", "ch": 2, "title": "扫一扫", "goal": "扫描后打开一个箱子", "kind": "act", "at": "site", "acts": [["scan", 1], ["search", 1]], "who": "komachi", "card": "scan", "btn": "", "srv": false,
	 "say": "后巷里藏着东西，扫一下就看见了。"},
	{"id": "2-7", "ch": 2, "title": "扭蛋塔下的大块头", "goal": "打倒扭蛋塔下的精英", "kind": "act", "at": "gacha_tower", "acts": [["elite", 1]], "who": "komachi", "card": "", "btn": "", "srv": true, "clear": true,
	 "say": "学过的都用上。"},
	{"id": "2-8", "ch": 2, "title": "自己找门", "goal": "找一座亮着的传送阵撤离", "kind": "act", "at": "", "acts": [["extract", 1]], "who": "komachi", "card": "gates", "btn": "", "srv": true,
	 "say": "哪座门亮着，点开小地图看。"},
	# ---- 第三章 滨水步道 ----
	{"id": "3-1", "ch": 3, "title": "去看海", "goal": "去摩天轮下找阿岬", "kind": "reach", "at": "misaki", "who": "misaki", "card": "", "btn": "", "srv": true,
	 "say": "看见那个摩天轮没？往那走。"},
	{"id": "3-2", "ch": 3, "title": "海边热身", "goal": "升到 7 级", "kind": "level", "need": 7, "at": "mob", "who": "misaki", "card": "", "btn": "", "srv": true, "clear": true,
	 "hi": "你来啦，我是阿岬。", "say": "再练练，就能碰上古传承了。"},
	{"id": "3-3", "ch": 3, "title": "带回去", "goal": "撤离回学院", "kind": "act", "at": "", "acts": [["extract", 1]], "who": "misaki", "card": "", "btn": "", "srv": true,
	 "say": "该回去了，路你认识。"},
	{"id": "3-4", "ch": 3, "title": "十连一发", "goal": "抽一次十连", "kind": "act", "at": "", "acts": [["draw10", 1]], "who": "misaki", "card": "inherit", "btn": "", "srv": true, "hall": true,
	 "say": "右上角「抽传承」。星钻够十次，一起抽。"},
	{"id": "3-5", "ch": 3, "title": "选一枚本命", "goal": "带上一枚凡阶传承", "kind": "act", "at": "", "acts": [["bind", 1]], "who": "misaki", "card": "", "btn": "", "srv": true, "hall": true,
	 "say": "去备战里挑一枚现在就能用的。"},
	{"id": "3-6", "ch": 3, "title": "用出来", "goal": "用传承招式打中敌人", "kind": "act", "at": "mob", "acts": [["fruit", 1], ["fruit_hit", 3]], "who": "misaki", "card": "inherit_use", "btn": "fruit", "srv": false, "clear": true,
	 "say": "去试试手感。", "tip": "点这里变身"},
	{"id": "3-7", "ch": 3, "title": "毕业", "goal": "回摩天轮找阿岬", "kind": "talk", "at": "misaki", "who": "misaki", "card": "danger", "btn": "", "srv": true, "first": true,
	 "say": "都学会了？回来找我。", "bye": ["不错，你能自己闯了。", "往市中心走，越近越危险。准备好了再去。"]},
]

## 一个任务里有好几件事时，做到这件追踪条换成这句（没写的照用 goal）
const ACT_GOAL := {"combo": "连着打，别停手", "pick": "捡起掉出来的东西", "fruit_hit": "用传承招式打中敌人"}

## 按键写法：[手机, 电脑]。手机按键 12-22 起是通用图标、键上没有字，照 docs/10 第 5 节写看图认得出的说法；
## 只开放了一把武器时，切换键就是果实（闪电图标），新手期一直是这样
const KEYS := {
	"attack": ["点【攻击键】", "按【J】或左键"],
	"dash": ["点【闪避键】", "按【Shift】"],
	"skill": ["点【1】键", "按【E】"],
	"fruit": ["点【闪电键】", "按【X】"],
	"scan": ["点小地图旁的【扫描键】", "按【C】"],
	"phone": ["点右上角的【手机】", "按【Esc】打开手机"],
	"board": ["点【载具键】", "按【F】"],
	"pick": ["点右侧的卡片", "按【T】"],
}

## 教学卡：id → name 视频下面的名签 | icon 没有视频时画的图标（vk_icons）| clip 左边循环播的实机小视频（内容包 data/<clip>.ogv）| pages 每页一段
## 视频是游戏里真录的（负责人 2026-12-22：「嵌入一小段实际游戏画面的视频即可」，不用生图），录法 `python _tasks/newbie/rec.py <名>`
const CARDS := {
	"attack": {"name": "普通攻击", "icon": "fist", "clip": "attack", "pages": [
		"{attack}出拳。连着点会打出【连段】，最后一下最重。",
		"出手会把你带到半空，这就是【空战】。打完会自己落地。"]},
	"dodge": {"name": "闪避", "icon": "bolt", "clip": "dodge", "pages": [
		"看到敌人【抬手】，马上{dash}躲开。闪的一瞬间【不会受伤】。",
		"推着方向闪，就往那边躲。长按可以【疾跑】。"]},
	"skill": {"name": "超能技能", "icon": "spark", "clip": "skill", "pages": [
		"{skill}，放出你的超能。用完要等它【冷却】。",
		"其余三个技能会随【武器等级】解锁，多用这把武器就会升。"]},
	"search": {"name": "搜索", "icon": "chest", "clip": "search", "pages": [
		"走到发光的箱子旁【站着别动】，会自己翻开。被打会【倒退】。",
		"掉出来的东西走近，{pick}捡起来。"]},
	"bag": {"name": "背包", "icon": "bag", "clip": "bag", "pages": [
		"这里装着你这趟找到的东西，一共【12 格】。",
		"倒下时背包会【掉在原地】，可以回去捡。【带出去】才真正归你。"]},
	"dragon": {"name": "化龙", "icon": "inherit", "clip": "dragon", "pages": [
		"{fruit}，变身成【化龙】。变身时四个招式会一起换掉。",
		"这次是【试用】，只有一回，用在最难打的敌人身上。"]},
	"extract": {"name": "撤离", "icon": "exit", "clip": "extract", "pages": [
		"站进亮着的【传送阵】，等 6 秒就能带着东西回学院。",
		"走出圈就要重来。先把附近的敌人清掉。"]},
	"gear": {"name": "装备", "icon": "shield", "clip": "gear", "pages": [
		"带回来的装备在【备战】里穿。穿上才有效果。",
		"普通和精良会自动鉴定，更好的要花信用点【鉴定】。"]},
	"car": {"name": "手机和载具", "icon": "map", "clip": "car", "pages": [
		"{phone}，进【载具】，点召唤。",
		"走到车旁{board}上车。开起来试试【加速】和【漂移】。"]},
	"scan": {"name": "扫描", "icon": "eye", "clip": "scan", "pages": [
		"{scan}，扫一遍周围。",
		"箱子和藏起来的敌人会被【标出来】。"]},
	"gates": {"name": "传送阵", "icon": "exit", "clip": "gates", "pages": [
		"传送阵【隔几分钟轮换】，只有亮着的能用。",
		"点开【小地图】，亮着的门都在上面。东西多了就早点走。"]},
	"inherit": {"name": "上古传承", "icon": "draw", "clip": "inherit", "pages": [
		"点右上角【抽传承】，花星钻抽。先来一次【十连】。",
		"传承分品阶，【等级够了才能用】。先去【备战】挑一枚【凡阶】带上。"]},
	"inherit_use": {"name": "传承招式", "icon": "inherit", "clip": "inherit_use", "pages": [
		"{fruit}变身，四个技能键换成【传承招式】。",
		"变身有时间，结束后要等【冷却】。用得越多越熟练。"]},
	"danger": {"name": "危险分区", "icon": "flag", "clip": "danger", "pages": [
		"越靠近【市中心】，敌人越强，东西也越好。",
		"不够强就先留在外圈。首领降临时，可以和【别的玩家一起】打。"]},
}

const CLIP_PACK := "common_newbie"      # 教学视频的内容包：data/ 原样外置，网页端看哪张才下哪张


static func quest(id: String) -> Dictionary:
	for q: Dictionary in QUESTS:
		if str(q["id"]) == id:
			return q
	return {}


## 下一个任务的 id（"" = 全做完了）
static func next_id(id: String) -> String:
	for i in QUESTS.size() - 1:
		if str(QUESTS[i]["id"]) == id:
			return str(QUESTS[i + 1]["id"])
	return ""


static func pages(card: String) -> int:
	return (CARDS[card]["pages"] as Array).size() if CARDS.has(card) else 0


## 某一页的原文（按键已换好，【】还在）
static func page_raw(card: String, i: int, touch: bool) -> String:
	if i < 0 or i >= pages(card):
		return ""
	var s := str((CARDS[card]["pages"] as Array)[i])
	for k: String in KEYS:
		s = s.replace("{%s}" % k, str((KEYS[k] as Array)[0 if touch else 1]))
	return s


## 某一页的富文本：【词】→ 染色的词（RichTextLabel 用）
static func page_bb(card: String, i: int, touch: bool, col: Color) -> String:
	return page_raw(card, i, touch).replace("【", "[color=#%s]" % col.to_html(false)).replace("】", "[/color]")


## 去掉记号的字（自检数字数用）
static func page_plain(card: String, i: int, touch: bool) -> String:
	return page_raw(card, i, touch).replace("【", "").replace("】", "")
