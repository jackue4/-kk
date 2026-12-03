extends "res://_tasks/promo/shots/g_lib.gd"
## 星界试诀台全景（界面收起）：各道神通 / 招牌组合各演一轮

const LIST := [
	["wanjian33", ["tri", "tri", "tri", "tri", "seek", "sword"], 5.6],
	["tianjian", ["sky", "giant", "sword"], 4.4],
	["jianlun", ["boomer", "giant", "sword"], 5.2],
	["jiuxiao", ["sky", "tri", "tri", "ice"], 5.4],
	["bingyu", ["sky", "linger", "ice"], 5.6],
	["shenzhen", ["tri", "swift", "ice"], 4.2],
	["hebi", ["twin", "sword", "ice"], 4.4],
	["jianzhong", ["linger", "sword"], 6.0],
	["thunder", ["sky", "thunder", "tri", "ice"], 4.8],
	["tianfa", ["twin", "sky", "giant", "sword", "sky", "burst", "ice"], 5.4],
	["zhoutian", ["orbit", "tri", "sword"], 8.6],
]

func run() -> void:
	fj_init()
	set_realm(7)
	await wait(1.0)
	for id: String in ["wanjian", "tianjian", "jianlun", "zhoutian", "bingyu", "shenzhen", "jiuxiao", "hebi"]:
		FjStore.call("learn", id, false)
	FjStore.call("set_chain", ["tri", "tri", "tri", "tri", "seek", "sword", "", "", "", ""], false)
	await open_page()
	if page == null:
		return
	await wait(0.8)
	page.call("_toggle_ui")
	await wait(1.4)
	for e: Array in LIST:
		page.call("_apply_preset", [e[0], e[1]])
		page.set("_note", "")
		await frames(3)
		clip("g_stage_" + str(e[0]))
		await wait(float(e[2]))
		clip_end()
