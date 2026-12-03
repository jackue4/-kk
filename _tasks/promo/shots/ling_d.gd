extends "res://_tasks/promo/shots/ling_show.gd"
## 灵阶 D：幽瘴噬魂、虚空摄石、赤棘血池


func run() -> void:
	await boot()
	await play_one("youzhang_shihun", "youzhang")
	await play_one("xukong_sheshi", "xukong")
	await play_one("chiji_xuechi", "chiji")
	clip_end()
