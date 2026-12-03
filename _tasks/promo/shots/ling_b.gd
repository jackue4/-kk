extends "res://_tasks/promo/shots/ling_show.gd"
## 灵阶 B：紫电双斩、琉璃护体、镇岳山印


func run() -> void:
	await boot()
	await play_one("zidian_shuangzhan", "zidian")
	await play_one("liuli_huti", "liuli")
	await play_one("zhenyue_shanyin", "zhenyue")
	clip_end()
