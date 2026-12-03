extends "res://_tasks/promo/shots/ling_show.gd"
## 灵阶 A：天羽剑诀、离火葫芦、金芒破邪


func run() -> void:
	await boot()
	await play_one("tianyu_jianjue", "tianyu")
	await play_one("lihuo_hulu", "lihuo")
	await play_one("jinmang_poxie", "jinmang")
	clip_end()
