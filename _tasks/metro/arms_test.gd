extends "res://_tasks/metro/ui_case.gd"
## 备战 · 武器屏。--part=data 核对招式的数和技能脚本一样 / look 三把来回翻、点招式、进场和翻面中间连拍 / act 拿上、换剑光、去商店、排魔法 /
## none 没开放、新号、满级、八套都有、魔法空着 / cut 发出去没回音 / 空 = 都走。每段一分钟以内。

const Moves := preload("res://scripts/loadout/lo_moves.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const LO := "res://scripts/loadout/lo_page.gd"


func cases() -> void:
	name_ = "arms"
	if part in ["", "data"]:
		data()
	f.rich()
	magic(["tri", "ice", "seek", "sword", "sky", ""])
	need(f.bind(), "假账号没被收下")
	if part in ["", "look"]:
		await look()
	if part in ["", "act"]:
		await act()
	if part in ["", "cut"]:
		await cut()
	if part in ["", "none"]:
		await none()
	f.unbind()


func magic(chain: Array) -> void:
	var own := {}
	for s: String in chain:
		if s != "":
			own[s] = 1
	f.row["fajue"] = {"own": own, "chain": chain, "hints": [], "arts": [], "xinfa_owned": [], "xinfa": []}


## 界面抄的数和技能脚本顶上的常量对一遍
func data() -> void:
	var z := (load("res://scripts/heroes/kit_zhenyue.gd") as GDScript).get_script_constant_map()
	var c := (load("res://scripts/heroes/kit_canghong3.gd") as GDScript).get_script_constant_map()
	for e: Array in [
		[Moves.HEAT_T, [z["HEAT_T0"], z["HEAT_T1"]]], [Moves.HEAT_R, z["HEAT_R"]], [[Moves.HEAT_DPS], [z["HEAT_DPS"]]],
		[Moves.BLZ, [z["BLZ_DMG"], z["BLZ_N"], z["BLZ_END"]]],
		[Moves.BREATH_T, [z["BR_T0"], z["BR_T1"]]], [Moves.BREATH, [z["BR_DPS"], z["BR_R"]]],
		[Moves.QI_T, [c["QI_T0"], c["QI_T1"]]], [Moves.QI, [c["QI_DMG"], c["QI_REACH"]]], [[Moves.SHIELD[0]], [c["SH_T"]]],
		[Moves.DROP, [c["DROP_CUT"], c["DROP_EACH"], c["DROP_N"], c["DROP_BIG"], c["DROP_R"]]],
		[Moves.SEA_N, [c["SEA_N0"], c["SEA_N1"]]], [[Moves.SEA_LITE], [c["SEA_LITE"]]], [Moves.SEA_DMG, [c["SEA_DMG0"], c["SEA_DMG1"]]],
	]:
		for i in (e[0] as Array).size():
			need(is_equal_approx(float(e[0][i]), float(e[1][i])), "招式的数对不上 %s %s" % [e[0], e[1]])
	need(float(z["BR_FRZ"]) == 0.4 and int(c["SH_N"]) == 6, "说明里写死的数变了")
	for id: String in ["fist", "sword"]:
		for i in 4:
			var a := Moves.stats(id, i, 1)
			var b := Moves.stats(id, i, 30)
			need(a.size() >= 4 and a != b and not str(a[-1][1]).is_empty() and not str(a[-2][1]).begins_with("0"), "%s 第 %d 招的数不对 %s" % [id, i, a])


func look() -> void:
	open(LO, "arms:fist")
	for i in 5:
		await snap("in%d" % i, 0.06)
	await snap("fist", 1.0)
	calm("拳")
	await idle_draws("拳")
	await click("m:1")
	await snap("pick0", 0.05)
	await snap("fist_1", 0.6)
	await click("m:3")
	await snap("fist_3", 0.6)
	need(int(pane().get("sel")["fist"]) == 3, "没选中第四招")
	await click("tab:sword")
	for i in 6:
		await snap("turn%d" % i, 0.04)
	await snap("sword", 0.7)
	calm("剑")
	await click("m:2")
	await snap("sword_2", 0.6)
	await click("tab:fajue")
	for i in 4:
		await snap("magic%d" % i, 0.05)
	await snap("fajue", 0.8)
	need(not str(page.get("_foot_s")).contains("经验"), "魔法的武器等级没用处，底下别劝人去练：" + str(page.get("_foot_s")))
	calm("魔法")
	await idle_draws("魔法")
	await click("m:1")
	await snap("fajue_1", 0.6)
	await click("m:4")
	await snap("fajue_4", 0.6)
	await click("m:8")
	await snap("fajue_8", 0.6)
	# 一口气连翻，最后停在哪把就是哪把
	for w: String in ["fist", "sword", "fajue", "sword", "fist", "sword"]:
		await click("tab:" + w, 0.05)
	await snap("spam", 1.0)
	calm("连翻")
	need(str(pane().get("id")) == "sword", "连翻完不是剑")
	need(where("m:3") != Vector2.INF and where("m:4") == Vector2.INF, "连翻完技能块不是四块")
	need(int(pane().get("sel")["fist"]) == 3, "拳选的那招没记住")
	await idle_draws("剑")
	# 翻到一半点在还没换过来的旧块上：不能把第九格当成剑的第九招
	await click("tab:fajue")
	await click("tab:sword", 0.9)
	await click("m:8", 0.0)
	await secs(0.8)
	need(int(pane().get("sel")["sword"]) < 4, "点在旧块上，选到剑没有的招")
	await shut_page()
	# 进场没走完就翻
	open(LO, "arms:fist")
	await click("tab:fajue", 0.12)
	await click("tab:sword", 0.1)
	await snap("hasty", 1.0)
	calm("进场就翻")
	await shut_page()


func act() -> void:
	open(LO, "arms:sword")
	await snap("act", 1.2)
	need(where("hold") != Vector2.INF, "剑不在手里，该有「拿上」")
	# 头一回被挡住：说明白，什么都不变
	f.fail = "WEAPON_BLOCKED"
	await click("hold")
	await wait_trade()
	await snap("blocked", 0.3)
	need(Profile.weapon() == "fist", "没换成却变了")
	await click("hold", 0.8)
	await wait_trade()
	await snap("held0", 0.1)
	await snap("held", 0.8)
	need(Profile.weapon() == "sword" and where("hold") == Vector2.INF, "没换上剑")
	calm("拿上")
	# 换剑光：成了刷一道；没成不动；点正戴着的不发
	var n := f.t.sent.size()
	await click("skin:ice")
	await secs(0.3)
	need(f.t.sent.size() == n, "点正戴着的也发了")
	f.fail = "NOT_OWNED"
	await click("skin:gold")
	await wait_trade()
	await snap("skin_no", 0.3)
	need(Ws.worn() == "ice", "没换成剑光却变了")
	await click("skin:gold", 0.8)
	await wait_trade()
	for i in 4:
		await snap("wear%d" % i, 0.05)
	await snap("wear", 0.8)
	need(Ws.worn() == "gold", "没换上鎏金")
	calm("换剑光")
	await click("skin:aurora")
	await wait_trade()
	await snap("aurora", 1.0)
	need(Ws.worn() == "aurora", "没换上极光")
	# 点得飞快：一笔还没回来又点另一把，不能乱
	await click("skin:ice")
	await click("tab:fist", 0.0)
	await wait_trade()
	await snap("cross", 0.8)
	need(Ws.worn() == "ice", "切走了，剑光还是该换上")
	calm("切走")
	await click("tab:sword")
	await click("to_shop", 0.8)
	await secs(0.6)
	need(not is_instance_valid(page) or str(page.get("next")) == "shop:blade", "没去商店剑光")
	await shut_page()
	open(LO, "arms:fajue")
	await secs(0.8)
	await click("spell")
	await secs(0.6)
	need(not is_instance_valid(page) or str(page.get("next")) == "fajue", "没去排魔法")
	await shut_page()


## 断线：发出去没回音。等的时候什么都不先改，核对完还是老样子，连上以后照常能换
func cut() -> void:
	open(LO, "arms:sword")
	await secs(1.0)
	var was := Ws.worn()
	var to := "gold" if was != "gold" else "aurora"
	f.mute = true
	await click("skin:" + to)
	await snap("cut_wait", 0.6)
	need(Ws.worn() == was and bool((page.get("trade") as Object).call("busy")), "还没回音就有结果了")
	var t := 0.0
	while bool((page.get("trade") as Object).call("busy")) and t < 40.0:
		await secs(0.25)
		t += 0.25
	need(t < 40.0, "一直没等到结果")
	await snap("cut_back", 0.3)
	need(Ws.worn() == was, "没换成却变了")
	calm("断线核对完")
	f.mute = false
	await click("skin:" + to, 0.8)
	await wait_trade()
	await secs(1.0)
	need(Ws.worn() == to, "连上以后换不了")
	calm("连上以后")
	await shut_page()


func none() -> void:
	# 八套都有：没有「去商店看看」；武器满级
	f.row["blade"] = ["neon"] + Ws.ORDER.slice(1)
	f.row["wxp"] = {"fist": [30, 0], "sword": [30, 0], "fajue": [22, 900]}
	magic([])
	f.push()
	open(LO, "arms:sword")
	await snap("full", 1.3)
	need(where("to_shop") == Vector2.INF and where("skin:neon") != Vector2.INF, "八套都有了还劝人去商店")
	need(WxSk.lv("sword") == 30, "没到满级")
	await click("tab:fajue")
	await snap("fajue_none", 0.9)
	await shut_page()
	# 新号：剑和魔法都没开放
	f.fresh(7)
	f.row["wxp"] = {"fist": [1, 0], "sword": [1, 0], "fajue": [1, 0]}
	f.row["blade"] = ["aurora"]
	f.push()
	open(LO, "arms:fist")
	await snap("new_fist", 1.2)
	await click("m:2")
	await snap("new_fist_2", 0.6)
	await click("tab:sword")
	await snap("new_sword", 0.9)
	need(where("hold") == Vector2.INF, "没开放还能拿上")
	need(where("to_shop") == Vector2.INF, "商店还没开就叫人去买剑光")
	calm("没开放的剑")
	await click("tab:fajue")
	await snap("new_fajue", 0.9)
	need(where("hold") == Vector2.INF and where("spell") == Vector2.INF, "没开放还能排魔法")
	await shut_page()


func calm(what: String) -> void:
	still(what)
