extends "res://_tasks/metro/ui_case.gd"
## 备战 · 等级：新号、中段、刚好跨段、到顶都摆得对；点哪栋楼看哪个段位；账号升级跟着变；停着不白画。
## --part=low / mid / edge / top / act，不给就全跑

const LO := "res://scripts/loadout/lo_page.gd"
const Realm := preload("res://scripts/realm.gd")
const Prog := preload("res://scripts/progression.gd")
const Unl := preload("res://scripts/unlocks.gd")


func cases() -> void:
	name_ = "rank"
	f.rich()
	f.row["stats"] = {"raids": 128, "out": 91, "dead": 37, "best": 48210, "kills": 2214, "pk_kills": 9, "arena_wins": 12}
	need(f.bind(), "假账号没被收下")
	for p: Array in [["low", 1, 0.0], ["mid", 36, 0.62], ["edge", 40, 0.98], ["top", 90, 0.0]]:
		if part in ["", p[0]]:
			await look(str(p[0]), int(p[1]), float(p[2]))
	if part in ["", "act"]:
		await act()
	f.unbind()


func at(lv: int, k := 0.0) -> void:
	f.row["lv"] = lv
	f.row["realm"] = Prog.realm_of(lv)
	f.row["xp"] = Prog.xp_need(lv) * k
	f.push()


func s() -> Dictionary:
	return pane().get("s")


## 左边那枚徽记和它的影子本来就歪着
func calm(what: String) -> void:
	var slab: Node = pane().get("_slab")
	still(what, func(c: Node) -> bool: return c.get_parent() == slab)


func look(nm: String, lv: int, k: float) -> void:
	at(lv, k)
	open(LO, "rank")
	if nm == "mid":
		for i in 5:
			await snap("in%d" % i, [0.2, 0.05, 0.06, 0.08, 0.12][i])
	await snap(nm)
	calm(nm)
	await idle_draws(nm)
	need(int(s()["lv"]) == lv and int(pane().get("_sel")) == Prog.realm_of(lv), "%s 没停在自己那一段 %s" % [nm, s()])
	need(str(page.call("tab_key")) == "rank" and (page.get("_tablist") as Array).is_empty(), "%s 不该有页签" % nm)
	await shut_page()


## 每一栋都点一遍：牌子上写的和开放表对得上，自己那块黑牌子不变
func act() -> void:
	at(36, 0.62)
	open(LO, "rank")
	await secs(0.8)
	var said := ""
	for i in Prog.REALMS:
		await click("rank:%d" % i)
		await secs(0.4)
		need(int(pane().get("_sel")) == i, "点不动第 %d 栋" % i)
		var got := "".join((pane().get("_sign").get("e") as Array).map(func(r: Array) -> String: return str(r[1])))
		for e: Dictionary in Unl.between(i * 10, i * 10 + 10):
			need(got.contains(str(e["title"]).get_slice(" · ", 0)), "第 %d 段漏写 %s：%s" % [i, e["title"], got])
		need(got != "", "第 %d 段什么都没写" % i)
		said += got
		await snap("pick%d" % i, 0.1)
		calm("第 %d 栋" % i)
	need(int(s()["lv"]) == 36, "看别的段位，自己那块牌子跟着变了")
	await idle_draws("看着最后一栋")
	await click("rank:3:me")
	await secs(0.4)
	need(int(pane().get("_sel")) == 3, "点自己的牌子没回到自己那一段")
	# 连着点不同的楼，动到一半换人，最后都要停稳
	for i: int in [8, 0, 5, 2]:
		await click("rank:%d" % i, 0.02)
	await secs(0.7)
	need(int(pane().get("_sel")) == 2, "连点以后停在 %d" % int(pane().get("_sel")))
	calm("连点")
	# 改窗口大小会重摆，看着哪段还是哪段
	page.call("_layout")
	await secs(0.7)
	need(int(pane().get("_sel")) == 2, "重摆以后跑到 %d" % int(pane().get("_sel")))
	# 开着页升了段：看着自己那段的跟着走
	await click("rank:3:me")
	await secs(0.5)
	at(41, 0.1)
	await secs(0.7)
	need(int(s()["lv"]) == 41 and int(pane().get("_sel")) == 4, "升段没跟上 %d" % int(pane().get("_sel")))
	await snap("up")
	calm("升段")
	# 按着页眉的叉，底下哪栋楼都不许跟着缩（按下、挪开再松，不真关）
	_mouse(where("close"), true)
	await process_frame
	need(pane().get("_pressed") == null, "按着叉，有一栋楼跟着缩了")
	_mouse(Vector2(800.0, 440.0), false)
	await secs(0.3)
	# 从搭配进来的，返回回搭配；直接开的，返回就是关
	page.call("on_back")
	await secs(0.4)
	need(not is_instance_valid(page) or float(page.get("_closing")) >= 0.0, "直接开的，返回没关掉")
	await secs(0.4)
	open(LO)
	await secs(0.9)
	await click("rank")
	await secs(0.7)
	need(page.call("tab_key") == "rank", "点名牌没到等级")
	await snap("from_hub")
	page.call("on_back")
	await secs(0.7)
	need(page.call("tab_key") == "hub", "返回没回搭配")
	await shut_page()
