extends RefCounted
## SEASON-01 都市计划的字：页名、档位、按钮、说明、提示。任务名和本季剧情在 dq_text.gd，数字在 sp_rules.gd。
## 用词按超能学院来：不写修仙词。口气照任务系统（用户 2026-12-29）：俏皮、短、好记；目标、数字、条件照实写。
## 故意不写 class_name。

const Q := preload("res://scripts/dailyquest/dq_text.gd")

const NAME := "都市计划"
const TABS: Array[String] = ["等级回馈", "都市任务", "都市赠礼"]
const TIER: Array[String] = ["普通", "成长计划", "典藏计划"]
const SUB: Array[String] = ["今日", "本周", "本季"]

## 购买页：每档的好处。花括号里是数字
const PERK_PLUS: Array[String] = ["进阶档 60 级奖励全开，再多抽 {pull} 次", "外加都市赠礼六选一"]
const PERK_MAX: Array[String] = ["成长计划有的全都有", "当场升 {lv} 级", "满级了，折成 {box} 箱补给"]

## 规则页，一条一行
const RULES: Array[String] = [
	"每季 {days} 天，周一 04:00 换季。等级和经验清零。",
	"做都市任务拿经验，每周最多计入 {cap}，多做的存着，下周一自动补上。",
	"最后一周没有下周可存，多做的季末折成信用点。",
	"到了等级才能领对应奖励。普通档人人都有，进阶档要解锁都市计划。",
	"满级以后每 {box} 经验换一个补给箱，里面是信用点。",
	"没领的奖励换季后还在，回这里领就行。没选的赠礼也一样。",
	"买来的等级不占每周经验。",
]

## 开季介绍的三条
const INTRO: Array[String] = ["做任务，攒经验，升级领奖", "满 60 级，普通档送 10 次抽取", "五周一季，周一换新"]

## 没有赠礼说明的退回传承自己的介绍
const GIFT_LINE := {
	"jingang_fozhang": "一巴掌的事，绝不用第二巴掌。",
	"rongyan_bengquan": "拳头烫手，别人更烫手。",
	"zidian_shuangzhan": "刀快到自己都没看清。",
	"tianyu_jianjue": "羽毛是假的，疼是真的。",
	"canghai_mingzhu": "海没来，浪先到了。",
	"yinhun_ling": "铃一响，全场安静。",
	"baixiao_yufeng": "风大，站稳。",
	"xuantie_benleiquan": "雷声大，拳头更大。",
	"lihuo_hulu": "别晃，真的会喷火。",
	"liuli_huti": "看着脆，敲着响。",
	"jinmang_poxie": "专治各种不服。",
	"chiji_xuechi": "一对赤翼，说走就走。",
	"xukong_sheshi": "蛇没有恶意，牙有。",
	"youzhang_shihun": "帐子一落，谁也别想走。",
	"zhenyue_shanyin": "盖个章，就算收到。",
}

## 发出去了但没等到准信：可能成了也可能没成，等账号重取一次才知道
const UNSURE: Array[String] = ["SAVE_UNCONFIRMED", "COMMIT_UNKNOWN", "LEASE_LOST", "NOT_READY"]

const CODES := {
	"IN_RAID": "回学院再弄",
	"PAY_CLOSED": "还没开卖，先攒着",
	"SEASON_LOCKED": "先解锁都市计划",
	"SEASON_CLAIMED": "领过啦，别薅了",
	"SEASON_NOT_REACHED": "等级还没到",
	"SEASON_NOTHING": "没东西可领了",
	"SEASON_MAX": "已经满级，买不动了",
	"SEASON_OWNED": "这档已经有了",
	"SEASON_NO_ORDER": "单子过期了，重新下单",
	"STASH_FULL": "背包满了，先腾点地方",
}


static func code(c: String) -> String:
	return str(CODES[c]) if CODES.has(c) else Q.code(c)


static func fill(s: String, v: Dictionary) -> String:
	return s.format(v)


## 第几季 · 主题名
static func season(n: int) -> String:
	return "第 %d 季" % (n + 1)


static func theme(id: String) -> Dictionary:
	return Q.EVENT.get(id, {"title": "", "sub": "", "chapters": []})


static func yuan(fen: int) -> String:
	return "¥%d" % floori(fen / 100.0) if fen % 100 == 0 else "¥%.2f" % (fen / 100.0)
