extends RefCounted
## QUEST-01 任务的名字、说明和本季剧情。只有字和图标名，目标数字在 dq_rules.gd。都市计划的任务也在这里取名。
## 加任务：服务端表和 dq_rules.gd 加一条，这里补名字。没补名字的照样能显示（用目标当名字）。
## 用词按超能学院来：不写修仙词。故意不写 class_name。
## 口气（用户 2026-12-29）：俏皮、短、好记，能逗一下就逗一下；不要书面腔、废话和重复说明。
## 逗的放名字和台词里，目标、数字、条件照实写清楚。

## 计数 → [说明（%d 是目标数）, 图标（dq_glyph.gd 的名字）, 短名]
const METRIC := {
	"kill": ["击败 %d 名敌人", "skull", "击败敌人"],
	"tkill": ["变身击败 %d 名敌人", "flame", "变身击败"],
	"elite": ["击败 %d 名精英", "star", "精英"],
	"telite": ["变身击败 %d 名精英", "bolt", "变身击败精英"],
	"fly": ["击败 %d 只会飞的敌人", "up", "飞行敌人"],
	"brute": ["击败 %d 个大块头", "fist", "大块头"],
	"site": ["搜索 %d 处地点", "search", "搜索"],
	"rich": ["打开 %d 个宝库或宝舱", "chest", "宝库宝舱"],
	"strong": ["击败 %d 个野外精英", "sword", "野外精英"],
	"lair": ["击败巢穴首领 %d 次", "trophy", "巢穴首领"],
	"wboss": ["击败降临首领 %d 次", "crown", "降临首领"],
	"ext": ["成功撤离 %d 次", "exit", "撤离"],
	"goods": ["带回 %d 件异植或能晶", "bag", "带回"],
	"run_site": ["%d 趟里搜够 3 处再撤离", "pin", "搜够再走"],
	"run_kill": ["%d 趟里击败 40 名敌人再撤离", "clock", "打够再走"],
	"run_mix": ["%d 趟里搜 2 处、击败 25 名敌人再撤离", "route", "搜打都做"],
	"run_haul": ["%d 趟里带回 2 件异植或能晶", "bag", "一趟带货"],
	"run_rich": ["%d 趟里开过宝库或宝舱再撤离", "chest", "开库再走"],
	"run_storm": ["%d 趟里击败 100 名敌人再撤离", "skull", "一趟百杀"],
	"run_elite": ["%d 趟里击败 5 名精英再撤离", "star", "一趟精英"],
	"run_boss": ["%d 趟里击败过首领再撤离", "crown", "赢了再走"],
	"run_ace": ["%d 趟里搜 2 处、击败 50 名敌人、赢 1 次首领再撤离", "route", "一趟全做"],
	"tfly": ["变身击败 %d 只会飞的敌人", "up", "变身打飞行"],
	"tbrute": ["变身击败 %d 个大块头", "fist", "变身打大块头"],
	"tstrong": ["变身击败 %d 个野外精英", "flame", "变身打野外精英"],
	"tboss": ["变身击败首领 %d 次", "flame", "变身打首领"],
	"boss": ["击败任意首领 %d 次", "crown", "首领"],
	"run_peace": ["%d 趟里搜 3 处、击败不超过 20 名敌人再撤离", "search", "少打多搜"],
	"run_morph": ["%d 趟里变身击败 30 名敌人再撤离", "flame", "一趟变身"],
	"run_tour": ["%d 趟里开过宝库或宝舱、又赢过野外精英或首领再撤离", "route", "又开又打"],
	"run_zoo": ["%d 趟里击败 5 只会飞的和 5 个大块头再撤离", "fist", "飞的大的都打"],
	"login": ["来学院报到 %d 天", "pin", "报到"],
	"sword": ["用剑击败 %d 名敌人，变身不算", "sword", "用剑"],
	"fist": ["用拳击败 %d 名敌人，变身不算", "fist", "用拳"],
	"sell": ["卖掉 %d 件东西", "coin", "卖货"],
	"tune": ["强化或鉴定装备 %d 次", "hammer", "打理装备"],
	"buy": ["在商店买 %d 次东西", "cart", "逛商店"],
	"nelite": ["不变身，击败 %d 名精英", "star", "不变身打精英"],
	"nfly": ["不变身，击败 %d 只会飞的敌人", "up", "不变身打飞行"],
	"nbrute": ["不变身，击败 %d 个大块头", "fist", "不变身打大块头"],
	"nstrong": ["不变身，击败 %d 个野外精英", "sword", "不变身打野外精英"],
	"nboss": ["不变身，击败首领 %d 次", "crown", "不变身打首领"],
	"run_plain": ["%d 趟里全程不变身、击败 20 名敌人再撤离", "fist", "全程不变身"],
	"run_pick": ["%d 趟里搜 2 处、带回 2 件异植或能晶", "bag", "边搜边装"],
	"run_scout": ["%d 趟里搜 2 处、击败 3 名精英再撤离", "search", "搜着打精英"],
	"run_rush": ["%d 趟里 10 分钟内搜 2 处、击败 25 名敌人并撤离", "clock", "十分钟速通"],
	"run_hunt": ["%d 趟里击败 2 个野外精英再撤离", "sword", "一趟双杀"],
}

## 每日、每周的名字。p_ 开头的是都市计划的今日任务，w_ 是本周任务
const NAME := {
	"site3": "放学别走！", "goods2": "不拿白不拿", "rich1": "来都来了",
	"tkill60": "我要变身了！", "strong1": "就你最拽？", "kill100": "一个一个来",
	"elite3": "叫你们老大来", "fly10": "给我下来！", "brute10": "块头大了不起？", "telite1": "单挑，敢吗？",
	"run_kill": "打完收工", "run_site": "只逛不买", "run_mix": "连吃带拿",
	"ext1": "回家吃饭！",
	"w_return": "三天打鱼", "w_mix": "吃不了兜着走", "w_pack": "打包带走", "w_stroll": "逛到关门", "w_heist": "开完就溜",
	"w_search": "这片我熟", "w_tune": "敲上瘾了", "w_sell": "清仓甩卖", "w_plain": "本色出演", "w_rush": "速去速回",
	"w_clear": "物理大扫除", "w_sword": "砍到手软", "w_brute": "减肥训练营", "w_fly": "前方禁飞", "w_pair": "买一送一",
	"w_giant": "比谁块头大",
	"w_strong": "不服来战", "w_pose": "先摆个造型", "w_elite": "老大排队见我", "w_sky": "空中管制", "w_bulk": "精英批发", "w_duel": "有种别跑！",
	"w_peace": "我就看看",
	"w_crisis": "摇人！", "w_ace": "我全都要", "w_boss": "谁是老大", "w_magic": "大变活人", "w_sorry": "老大，借过",
	"p_login": "人到就行", "p_sword": "今天用剑说话", "p_fist": "拳头更讲道理", "p_sell": "断舍离", "p_tune": "敲敲打打", "p_buy": "剁手一下",
	"p_plain": "素颜出镜", "p_zoo": "动物园半日游", "p_scout": "逛街顺便打架",
	"w_storm": "一趟管够", "w_show": "变身不收费", "w_tour": "有钱有架打", "w_zoo": "天上地下",
}

## 五个每日位置各叫什么
const SLOT := {"explore": "探索", "combat": "战斗", "hunt": "狩猎", "run": "一趟", "return": "返校"}

## 撤离怎样才算数（econ_rules.gd 的 VALID_EXIT）
const EXIT_TIP := "进门就跑不算：待满 5 分钟，再搜 2 处或击败 15 名敌人"

## 赛季主题：标题、一句话、四章 [章名, 谁说的, 说了什么]
const EVENT := {
	"winter": {"title": "末班车，等等我！", "sub": "人没到齐，谁也别想发车", "chapters": [
		["还差几个？", "阿岬", "候车室的灯我没关。电费算我的，人算你的。"],
		["借个光", "小满", "巷子太黑，我把店里的灯全搬来了。别告诉我妈。"],
		["晚点有理", "老胡", "车能晚点，人不能少。催什么催，坐好！"],
		["到齐，发车！", "阿岬", "数了三遍，就差你了。快上车！"]]},
	"seaside": {"title": "大海捞声", "sub": "潮水寄来一段录音，还是到付", "chapters": [
		["二十三遍愿意", "阿岬", "新郎说了二十三遍愿意。新娘呢？"],
		["海鸥要加钱", "美织", "海鸥也是我配的，工钱只结一半。嘎。"],
		["关键时刻没录上", "美织", "前面全录上了，就最要紧那句没有。对，就那句。"],
		["原声奉还", "阿岬", "找到就还，不收保管费。海鸥别碰。"]]},
	"crossing": {"title": "四月十二日", "sub": "一个路口，人人都说自己没记错", "chapters": [
		["鞋呢？", "千穗", "这只黄鞋是我的。另一只离家出走了。"],
		["这路谁画的？", "成濑", "我画的。画了两遍，两遍都不对。"],
		["红灯，站住！", "凛", "你，停下。对，就是你。看清楚再过。"],
		["就等一会儿", "夏麦", "他们说的一会儿，是十八分钟。够我吃顿早饭。"]]},
	"festival": {"title": "节目单飞了", "sub": "演出照常，先演哪个看风", "chapters": [
		["开场就谢幕", "小满", "节目单被风刮跑了，开场变片尾曲。先鼓掌吧！"],
		["镜子借一下", "久野", "镜子可以借，记得还。不然我剪头全凭手感。"],
		["第一排有人了", "阿岬", "第一排留了个座。别问，问就是有人。"],
		["再来一首！", "小满", "最后一首，只唱给捡节目单的人。别看了，就是你。"]]},
}

const CODES := {
	"LEVEL_LOCKED": "等级不够，再练练",
	"IN_RAID": "回学院再挑",
	"QUEST_SWAPPED": "今天换过了，别挑食",
	"QUEST_DONE": "做完的任务，概不退换",
	"QUEST_NO_PICK": "没得挑，先做任务",
	"QUEST_BAD_PICK": "这枚选不了，换个别的",
	"QUEST_NOT_DONE": "领过啦，别薅了",
	"RATE_LIMITED": "手速太快，慢点",
	"BUSY": "别急，上一步还没完",
	"ACCOUNT_REFRESHED": "进度已更新",
	"SAVE_UNCONFIRMED": "网络不稳，正在对账",
	"COMMIT_UNKNOWN": "网络不稳，正在对账",
	"LEASE_LOST": "网络不稳，正在对账",
	"NOT_READY": "网络不稳，正在对账",
}


static func goal(metric: String, need: int) -> String:
	var s := str((METRIC.get(metric, ["%d", "", ""]) as Array)[0])
	return s % need if s.contains("%d") else s


static func icon(metric: String) -> String:
	return str((METRIC.get(metric, ["", "star", ""]) as Array)[1])


static func short(metric: String) -> String:
	return str((METRIC.get(metric, ["", "", ""]) as Array)[2])


static func title(id: String, metric: String, need: int) -> String:
	return str(NAME.get(id, goal(metric, need)))


static func code(c: String) -> String:
	return str(CODES.get(c, "没成功，再试一次"))


## 还剩多久：两档就够（3 天 5 小时 / 5 小时 20 分 / 12 分）
static func left(ms: int) -> String:
	var m := maxi(int(ceilf(float(ms) / 60000.0)), 1)
	if m >= 1440:
		return "%d 天 %d 小时" % [floori(m / 1440.0), floori((m % 1440) / 60.0)]
	if m >= 60:
		return "%d 小时 %d 分" % [floori(m / 60.0), m % 60]
	return "%d 分" % m
