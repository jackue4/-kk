extends "res://_tasks/promo/shots/ling_show.gd"
## 灵阶 C：玄铁奔雷拳、白枭驭风、沧海明珠


func run() -> void:
	await boot()
	await play_one("xuantie_benleiquan", "xuantie")
	await play_one("baixiao_yufeng", "baixiao")
	await play_one("canghai_mingzhu", "canghai")
	clip_end()
