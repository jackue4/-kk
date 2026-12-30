extends "res://_tasks/metro/ui_case.gd"
## 备战整页：三个页签、深一层的屏进去出来。每一屏自己的细节在各自的 *_test.gd
## --part=tour 走一圈 / twice 手快点了两下只算一下 / names 响的声音都有 / 不给 = 全走一遍

const Sfx := preload("res://scripts/sfx.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Data := preload("res://scripts/loadout/lo_data.gd")
const LO := "res://scripts/loadout/lo_page.gd"


func cases() -> void:
	name_ = "lo"
	f.rich()
	need(f.bind(), "假账号没被收下")
	if part in ["", "names"]:
		names()
	if part in ["", "tour"]:
		await tour()
	if part in ["", "twice"]:
		await twice()
	f.unbind()


## 名字写错的声音不会报错，只是不响
func names() -> void:
	var re := RegEx.create_from_string("Sfx\\.play\\(\"([a-z0-9_]+)\"")
	var n := 0
	for d: String in ["metro", "loadout", "shop"]:
		for p: String in DirAccess.get_files_at("res://scripts/" + d):
			if p.ends_with(".gd"):
				for m in re.search_all(FileAccess.get_file_as_string("res://scripts/%s/%s" % [d, p])):
					n += 1
					need(Sfx.has(m.get_string(1)), "%s 里要响的 %s 没有这个声音" % [p, m.get_string(1)])
	need(n > 40, "没查到几个声音：%d" % n)


func tour() -> void:
	open(LO)
	await snap("hub")
	for id: String in ["gear", "pack", "hub"]:
		await click("tab:" + id)
		await snap(id)
		need(str(pane().get("key")) == id, "没切到 " + id)
		still(id)
	for r: String in ["arms:sword", "grow:hualong"]:
		page.call("_set_tab", r)
		await snap(r.replace(":", "_"))
		still(r)
	await shut_page()
	need(not is_instance_valid(page) and not root.disable_3d, "关了没收干净")


# ==================================================================== 手快点了两下
## 原地连点两下，隔 gap 秒。返回这中间发出去了哪几笔
func _two(id: String, gap := 0.16) -> Array:
	await secs(0.6)
	var n := f.t.sent.size()
	var p := where(id)
	if p == Vector2.INF:
		need(false, "点不到 %s" % id)
		return []
	for i in 2:
		_mouse(p, true)
		await process_frame
		_mouse(p, false)
		await secs(gap)
	await wait_trade()
	await secs(0.2)
	return f.t.sent.slice(n).map(func(m: Dictionary) -> String: return str((m.get("action", {}) as Dictionary).get("op", m["op"])))


func _once(id: String, op: String, what: String, gap := 0.16) -> void:
	var ops: Array = await _two(id, gap)
	need(ops == [op], "%s：连点两下（隔 %.2f 秒）发了 %s" % [what, gap, ops])


## 回执快，第二下就会落在已经换了字的按钮上：每一处不弹确认的都试
func twice() -> void:
	f.lag = 0.03
	await _twice_gear()
	await _twice_pack()
	await _twice_arms()
	await _twice_grow()
	await _twice_boost()
	f.lag = 0.12


func _gear_at(uid: String) -> void:
	open(LO, "gear:" + uid)
	await secs(0.9)


func _spare(want: Callable) -> String:
	for it: Dictionary in f.box["stash"]:
		if Gear.is_gear(it) and want.call(it):
			return Data.uid_of(it)
	need(false, "假账号里没有合适的装备")
	return ""


func _twice_gear() -> void:
	var uid := _spare(func(it: Dictionary) -> bool: return not Gear.unid(it) and Data.need_lv(it) == 0 and Gear.slot_of(it) == "watch")
	await _gear_at(uid)
	for gap: float in [0.1, 0.16, 0.3]:
		await _once("wear", "equip", "穿上", gap)
		await _once("off", "unequip", "脱下", gap)
	var was := Gear.locked(Data.find(uid))
	await _once("lock", "gear-lock", "上锁")
	need(Gear.locked(Data.find(uid)) != was, "锁又开回去了")
	# 隔开点的两下都算
	await click("lock")
	await wait_trade()
	need(Gear.locked(Data.find(uid)) == was, "过一会儿再点锁不动了")
	# 别处马上点一下也算：只拦同一个地方的
	await click("lock")
	await wait_trade()
	var at := str(pane().get("_uid"))
	await click("g:1" if int((pane().get("_g") as Object).get("sel")) != 1 else "g:0", 0.0)
	await secs(0.2)
	need(str(pane().get("_uid")) != at, "刚锁完，点别的一件没反应")
	await shut_page()


func _twice_pack() -> void:
	open(LO, "pack")
	await secs(0.9)
	var n := Profile.carry().size()
	await _once("carry", "pack", "随身带上")
	await _once("in:4", "unpack", "从随身拿回来")
	await _once("put:carry", "pack", "点空格带上")
	await _once("in:4", "unpack", "再拿回来")
	need(Profile.carry().size() == n, "随身的件数对不上")
	await _once("ring", "to-ring", "道具放进戒指")
	await _once("in:0", "from-ring", "从戒指拿回来")
	await shut_page()


func _twice_arms() -> void:
	f.row["weapon"] = "fist"
	f.push()
	open(LO, "hub")
	await secs(1.2)
	await _once("arm:sword", "weapon", "搭配里换武器")
	need(str(pane().get("key")) == "hub", "换武器的第二下翻到武器页去了")
	await click("arm:sword")
	await secs(0.8)
	need(str(pane().get("key")) == "arms", "过一会儿再点进不去武器页")
	await click("tab:fist")
	await secs(0.4)
	await _once("hold", "weapon", "武器页拿上")
	await shut_page()


func _twice_grow() -> void:
	# 觉醒：碎片够点亮两盏，只能亮一盏。升级：份数够升两回，只喂一回
	var b := ""
	for r: Array in f.inh["owned"]:
		if Inh.playable(str(r[0])) and Store.aw(str(r[0])) == 0 and Store.lv(str(r[0])) < 20 and not Store.is_bound(str(r[0])):
			b = str(r[0])
			r[1] = 9
			r[2] = 5
			break
	need(b != "", "假账号里没有一盏都没亮的")
	f.row["shards"] = 50000
	f.push()
	for gap: float in [0.12, 0.2, 0.3, 0.5]:
		var aw := Store.aw(b)
		open(LO, "grow:%s:wake" % b)
		await secs(0.9)
		await _once("awaken", "awaken", "觉醒", gap)
		need(Store.aw(b) == aw + 1, "连点两下，亮了 %d 盏" % (Store.aw(b) - aw))
		await secs(1.0)
		need(aw + 1 == 4 or where("awaken") != Vector2.INF, "歇完觉醒键没亮回来")
		await shut_page()
	for gap: float in [0.12, 0.3, 0.5]:
		var c := Store.cnt(b)
		open(LO, "grow:" + b)
		await secs(0.9)
		await _once("train", "train", "升级", gap)
		need(Store.cnt(b) == c - 1, "连点两下，喂了 %d 份" % (c - Store.cnt(b)))
		await secs(1.0)
		need(where("train") != Vector2.INF, "歇完升级键没亮回来")
		await shut_page()
	# 搭配的「养成」和养成页的「升级」在同一个地方
	f.inh["bound"] = b
	f.push()
	open(LO, "hub")
	await secs(1.2)
	var ops: Array = await _two("grow")
	need(ops.is_empty() and str(pane().get("key")) == "grow", "点两下养成就喂了一份 %s" % [ops])
	await shut_page()


func _twice_boost() -> void:
	# 满级、校准过的传说：「去校准」和校准页的「再抽一次」在同一个地方
	var it := f.gear(4, "core", "assault", 34, 0)
	it["lv"] = Gear.max_lv(it)
	it["recal"] = {"i": 0, "n": 1}
	f.box["stash"].push_front(it)
	f.row["lingshi"] = 900000
	f.push()
	open(LO)
	await secs(0.9)
	page.call("go", "boost", {"uid": it["uid"]}, 1)
	await secs(0.9)
	var ops: Array = await _two("recal")
	need(ops.is_empty() and str(pane().get("key")) == "recal", "点两下去校准就花钱抽了 %s" % [ops])
	await shut_page()
