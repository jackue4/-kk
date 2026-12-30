extends RefCounted
## QUEST-01 任务数值的客户端同源表。服务端那份在 xiuxian-server/src/server/account/quest_rules_data.ts。
## tests/quest_rules.test.ts 把 RULES 当 JSON 逐项对照，所以 RULES 里不能写注释、尾逗号和表达式，两边必须同时改。
## 客户端只拿它显示目标和奖励。进度、完成和发奖都由服务端决定。故意不写 class_name，也不 preload 别的脚本。

const RULES := {
	"LEVEL": 7,
	"RUN": {
		"site": 3,
		"kill": 40,
		"mixSite": 2,
		"mixKill": 25,
		"haul": 2,
		"storm": 100,
		"elite": 5,
		"aceSite": 2,
		"aceKill": 50,
		"peaceSite": 3,
		"peaceKill": 20,
		"morph": 30,
		"zoo": 5,
		"plain": 20,
		"scout": 3,
		"rush": 10,
		"hunt": 2
	},
	"DAILY": {"diamonds": 12, "credits": 300, "shards": 5},
	"DAILY_SLOTS": [
		{"slot": "explore", "swap": true, "pool": [{"id": "site3", "goals": [["site", 3]]}, {"id": "goods2", "goals": [["goods", 2]]}, {"id": "rich1", "goals": [["rich", 1]]}]},
		{"slot": "combat", "swap": true, "pool": [{"id": "tkill60", "goals": [["tkill", 60]]}, {"id": "strong1", "goals": [["strong", 1]]}, {"id": "kill100", "goals": [["kill", 100]]}]},
		{
			"slot": "hunt",
			"swap": true,
			"pool": [{"id": "elite3", "goals": [["elite", 3]]}, {"id": "fly10", "goals": [["fly", 10]]}, {"id": "brute10", "goals": [["brute", 10]]}, {"id": "telite1", "goals": [["telite", 1]]}]
		},
		{"slot": "run", "swap": true, "pool": [{"id": "run_kill", "goals": [["run_kill", 1]]}, {"id": "run_site", "goals": [["run_site", 1]]}, {"id": "run_mix", "goals": [["run_mix", 1]]}]},
		{"slot": "return", "swap": false, "pool": [{"id": "ext1", "goals": [["ext", 1]]}]}
	],
	"WEEKLY": [
		{
			"pool": [
				{"id": "w_pack", "goals": [["run_haul", 3]]},
				{"id": "w_tune", "goals": [["tune", 5]]},
				{"id": "w_heist", "goals": [["run_rich", 2]]},
				{"id": "w_sell", "goals": [["sell", 20]]},
				{"id": "w_tour", "goals": [["run_tour", 2]]},
				{"id": "w_return", "goals": [["login", 3]]}
			]
		},
		{
			"pool": [
				{"id": "w_peace", "goals": [["run_peace", 2]]},
				{"id": "w_mix", "goals": [["run_pick", 3]]},
				{"id": "w_plain", "goals": [["run_plain", 3]]},
				{"id": "w_search", "goals": [["run_scout", 3]]},
				{"id": "w_stroll", "goals": [["buy", 3]]},
				{"id": "w_rush", "goals": [["run_rush", 2]]}
			]
		},
		{
			"pool": [
				{"id": "w_pose", "goals": [["tstrong", 2], ["tboss", 1]]},
				{"id": "w_elite", "goals": [["nelite", 20]]},
				{"id": "w_fly", "goals": [["nfly", 40]]},
				{"id": "w_bulk", "goals": [["run_elite", 3]]},
				{"id": "w_strong", "goals": [["nstrong", 3]]},
				{"id": "w_pair", "goals": [["run_hunt", 1]]}
			]
		},
		{
			"pool": [
				{"id": "w_ace", "goals": [["run_ace", 2]]},
				{"id": "w_brute", "goals": [["nbrute", 40]]},
				{"id": "w_sword", "goals": [["sword", 500]]},
				{"id": "w_sky", "goals": [["tfly", 25]]},
				{"id": "w_storm", "goals": [["run_storm", 3]]},
				{"id": "w_clear", "goals": [["fist", 500]]},
				{"id": "w_giant", "goals": [["tbrute", 25]]}
			]
		},
		{
			"pool": [
				{"id": "w_duel", "goals": [["nboss", 2]]},
				{"id": "w_show", "goals": [["run_morph", 1]]},
				{"id": "w_boss", "goals": [["boss", 4]]},
				{"id": "w_zoo", "goals": [["run_zoo", 3]]},
				{"id": "w_crisis", "goals": [["wboss", 2], ["lair", 3]]},
				{"id": "w_sorry", "goals": [["run_boss", 2]]},
				{"id": "w_magic", "goals": [["tboss", 2], ["wboss", 2]]}
			]
		}
	],
	"FIRST": ["baiyou_dunxing", "feipu_ningshuang", "tayun_bu"],
	"EVENT": {"start": "2026-12-28T04:00:00+08:00", "weeks": 5, "chapters": 4, "perWeek": 3},
	"EVENTS": [
		{
			"id": "winter",
			"goals": [["login", 3], ["run_haul", 2], ["fist", 200], ["run_rich", 3], ["nelite", 30], ["sell", 30], ["run_scout", 6], ["login", 10], ["boss", 8], ["run_elite", 12], ["sword", 1500], ["run_haul", 14]]
		},
		{
			"id": "seaside",
			"goals": [["run_pick", 2], ["tfly", 15], ["buy", 3], ["nfly", 60], ["run_rich", 3], ["sword", 600], ["run_zoo", 6], ["boss", 8], ["run_pick", 9], ["nfly", 250], ["tboss", 3], ["run_haul", 14]]
		},
		{
			"id": "crossing",
			"goals": [["fist", 200], ["login", 3], ["nelite", 10], ["nbrute", 60], ["run_boss", 3], ["tune", 10], ["sword", 1000], ["run_morph", 3], ["lair", 4], ["nelite", 100], ["wboss", 6], ["run_scout", 12]]
		},
		{
			"id": "festival",
			"goals": [["tbrute", 15], ["run_plain", 2], ["login", 3], ["run_morph", 2], ["nbrute", 80], ["sell", 40], ["run_zoo", 8], ["tstrong", 4], ["run_haul", 8], ["run_morph", 4], ["fist", 1500], ["boss", 12]]
		}
	]
}
