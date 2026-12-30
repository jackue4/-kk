extends "res://_tasks/metro/ui_case.gd"
## 局内看到的东西和商店、备战一个样：每样东西的图和叫法、状态条上的气血上限（算上装备）。假账号见 fake_acct.gd。
## --part=items 图和叫法 / hp 状态条 / look 真的局内背包、拾取卡、收获提示、结算页拍图（要带窗口）。不给就全跑
## python -I _tasks/metro/run.py _tasks/metro/raid_look_test.gd [--head] [--web] [--size 844x390] -- [--tag=xx] [--part=hp]

const CS := preload("res://scripts/combat_stats.gd")
const Data := preload("res://scripts/loadout/lo_data.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Items := preload("res://scripts/raid_items.gd")
const ItemView := preload("res://scripts/item_view.gd")
const MItem := preload("res://scripts/metro/mt_item.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Plate := preload("res://scripts/player_plate.gd")
const PlayerMelee := preload("res://scripts/player_melee.gd")
const RaidBag := preload("res://scripts/net_v2/raid_bag.gd")
const RaidFeed := preload("res://scripts/net_v2/raid_feed.gd")
const RaidHud := preload("res://scripts/raid_hud.gd")
const RaidView := preload("res://scripts/net_v2/raid_view.gd")


## 冒充主场景和关卡：状态条、局内背包只认这几个名字
class Main:
	extends Node
	var level: Node3D
	var cam: Node = Look.new()
	var touch: Variant = null
	var hud: Variant = null


class City:
	extends Node3D
	var _raid_view: Node3D


class Look:
	extends Node
	var capture_mouse := false


## 冒充单机的搜打撤管理器里状态条要读的几项
class Solo:
	extends Node3D
	var lv := 20
	var xp := 0.0
	var insight := 0.0
	var insight_shown := 0.0
	var gear: Array = []


var plate: Control
var pl: Player
var main_: Main
var _tick := 0
var _rev := 0


func cases() -> void:
	name_ = "raid"
	if part in ["", "hp"]:
		_seat()
		solo_hp()
	f.rich()
	need(f.bind(), "假账号没被收下")
	if part in ["", "items"]:
		items()
	if part in ["", "hp"]:
		await room_hp()
		plate.queue_free()
		pl.melee.free()
		pl.free()
	if part in ["", "look"] and not check:
		await look()
	if main_ != null:
		main_.cam.free()
		main_.queue_free()
	f.unbind()


# ==================================================================== 图和叫法
## 同一张图：散图比对象，图集里的比是哪张的哪一格
static func same(a: Texture2D, b: Texture2D) -> bool:
	if a is AtlasTexture and b is AtlasTexture:
		return (a as AtlasTexture).atlas == (b as AtlasTexture).atlas and (a as AtlasTexture).region == (b as AtlasTexture).region
	return a != null and a == b


func items() -> void:
	need(Items.icon_name(Items.tool("reveal")) != Items.icon_name(Items.tool("rune")), "两种道具是同一张图")
	need(str(Items.KIND_NAMES["tool"]) == "道具", "道具还叫 %s" % Items.KIND_NAMES["tool"])
	var list: Array = [Items.tool("reveal"), Items.tool("rune"), Inh.copy_item("hualong"), Inh.copy_item("jingang_fozhang")]
	for i in 5:
		list.append_array([Items.herb(i), Items.mat(i), f.gear(i, Gear.D.SLOTS[i], str(Gear.D.SET_IDS[i]) if i >= 2 else "")])
	for it: Dictionary in list:
		var want: Dictionary = MItem.of(it)
		var nm := str(it["name"])
		need(want["tex"] != null, "%s 在备战里没有图" % nm)
		need(str(want["name"]) == nm, "%s 在备战里叫 %s" % [nm, want["name"]])
		need(same(ItemView._icon_of(it), want["tex"]) and same(ItemView.ItemViewIcon.of(it), want["tex"]), "%s 在拾取卡上不是备战那张图" % nm)
		need(same(MetaKit.icon(it), want["tex"]), "%s 在局内背包里不是备战那张图" % nm)
		var res: Dictionary = RaidHud.result_res([it], {})[0]
		need(same(res["icon"], want["tex"]) and str(res["name"]) == nm, "%s 在结算页上不是备战那张图、那个名字" % nm)
	# 连服务端：地上的、收获提示和结算页各自从房间给的几个字段拼回来
	for raw: Dictionary in [{"kind": "tool", "use": "reveal"}, {"kind": "tool", "use": "rune"}, {"kind": "herb", "region": 3}, {"kind": "mat", "region": 1}]:
		var it: Dictionary = Items.tool(str(raw["use"])) if raw.has("use") else (Items.herb(3) if raw["kind"] == "herb" else Items.mat(1))
		for got: Dictionary in [RaidBag.loot_item(raw), RaidFeed.display_item(raw)]:
			need(str(got["name"]) == str(it["name"]) and int(got["tier"]) == int(it["tier"]) and Items.icon_name(got) == Items.icon_name(it), "房间给的 %s 拼成了 %s" % [it["name"], got])


# ==================================================================== 状态条上的气血
func _seat() -> void:
	plate = Plate.new()
	root.add_child(plate)
	pl = Player.new()              # 不进场景树，只借状态条要读的几项
	pl.melee = PlayerMelee.new()
	pl.weapon = "fist"


## 走 t 秒，条上「现在 / 上限」的字
func hp_text(t := 0.6) -> String:
	for i in ceili(t / 0.05):
		plate.call("refresh", pl, 0.05)
	return str((plate.get("_strip") as Control).get("hp").get("text"))


static func full(lv: int, worn: Array) -> String:
	var s := NumFmt.fmt(CS.hp(lv) * (1.0 + float(Gear.fx(worn, lv)["hp"])))
	return "%s / %s" % [s, s]


## 备战页「气血」那行写的
static func page_hp() -> String:
	for r: Dictionary in Data.stats():
		if r["k"] == "hp":
			return "%s / %s" % [r["val"], r["val"]]
	return ""


func solo_hp() -> void:
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-raid-look-%d.json" % OS.get_process_id())      # 武器经验会去读存档，别碰玩家自己的
	var mgr := Solo.new()
	mgr.gear = [f.gear(3, "badge", "", 20, 8)]
	root.add_child(mgr)
	plate.set("raid", mgr)
	need(hp_text() == full(20, mgr.gear) and full(20, mgr.gear) != full(20, []), "单机局内没算装备 %s，该是 %s" % [hp_text(), full(20, mgr.gear)])
	mgr.lv = 21
	need(hp_text(0.05) == full(21, mgr.gear), "单机升级没当场跟上 %s，该是 %s" % [hp_text(0.05), full(21, mgr.gear)])
	mgr.gear = []
	need(hp_text() == full(21, []), "单机脱了装备没跟上 %s" % hp_text())
	pl.melee.hp = PlayerMelee.HP_MAX * 0.5
	need(hp_text() == "%s / %s" % [NumFmt.fmt(ceilf(CS.hp(21) * 0.5)), NumFmt.fmt(CS.hp(21))], "半血写成了 %s" % hp_text())
	pl.melee.hp = PlayerMelee.HP_MAX
	plate.set("raid", null)
	mgr.free()
	DirAccess.remove_absolute(Profile.path_override)


func room_hp() -> void:
	var lv := int(f.row["lv"])
	need(hp_text() == page_hp() and page_hp() == full(lv, f.box["gear"]) and page_hp() != full(lv, []), "大厅里条上 %s，备战写 %s" % [hp_text(), page_hp()])
	print("[raid] %d 级，条上 %s，光身 %s" % [lv, hp_text(), full(lv, [])])
	# 账号没变就不重算：把手里那份偷偷改掉，条上不该动
	var proxy: Object = Profile.remote_actions().get("_proxy")
	var held: Dictionary = proxy.get("_view")
	var worn: Array = held["gear"]
	var was := hp_text()
	held["gear"] = []
	need(hp_text(2.0) == was, "账号没换版本还在重算")
	held["gear"] = worn
	# 脱一件
	var badge: Dictionary = f.box["gear"].pop_front()
	f.push()
	need(hp_text() == page_hp() and hp_text() != was, "脱了徽章没跟上 %s，备战写 %s" % [hp_text(), page_hp()])
	# 升级（装备的固定值按等级折，也要重算）
	f.box["gear"].push_front(badge)
	f.row["lv"] = lv + 3
	f.push()
	need(hp_text() == page_hp() and page_hp() == full(lv + 3, f.box["gear"]), "升了级没跟上 %s，备战写 %s" % [hp_text(), page_hp()])
	# 进局：换的装备只有房间知道，账号还是进图前那份
	_enter()
	need(hp_text() == page_hp(), "刚进图、背包还没到就变了 %s" % hp_text())
	var on: Array = [f.gear(4, "badge", str(Gear.D.SET_IDS[1]), 38, 16), f.gear(4, "core", str(Gear.D.SET_IDS[1]), 38, 16)]
	_pack([], on)
	need(hp_text() == full(lv + 3, on) and hp_text() != page_hp(), "局内换了装备没跟上 %s，该是 %s" % [hp_text(), full(lv + 3, on)])
	_pack([on[0]], [on[1]])
	need(hp_text() == full(lv + 3, [on[1]]), "局内脱了装备没跟上 %s，该是 %s" % [hp_text(), full(lv + 3, [on[1]])])
	f.row["lv"] = lv + 4
	f.push()
	need(hp_text() == full(lv + 4, [on[1]]), "局内升级没跟上 %s，该是 %s" % [hp_text(), full(lv + 4, [on[1]])])
	# 回城：场景撤了，回到账号里那份
	main_.level.free()
	need(hp_text() == page_hp(), "回城以后没换回账号里的 %s，备战写 %s" % [hp_text(), page_hp()])
	await process_frame
	_cost()


## 站着不动一帧多少微秒，和算一遍装备差多少。只打印，机器忙的时候不准
func _cost() -> void:
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		plate.call("refresh", pl, 0.016)
	var t1 := Time.get_ticks_usec()
	for i in 200:
		Gear.fx(f.box["gear"], 36)
	print("[raid] 状态条一帧 %.1f 微秒，算一遍装备 %.1f 微秒" % [(t1 - t0) / 2000.0, (Time.get_ticks_usec() - t1) / 200.0])


# ==================================================================== 真的局内背包
func _enter() -> void:
	if not InputMap.has_action("bag"):
		InputMap.add_action("bag")
		InputMap.add_action("pickup")
	Vfx.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")      # 平时由主场景设好
	main_ = Main.new()
	root.add_child(main_)
	current_scene = main_
	var city := City.new()
	main_.add_child(city)
	main_.level = city
	var avatar := Node3D.new()
	city.add_child(avatar)
	var v := RaidView.new()
	v.set("avatar", avatar)
	v.set("rid", 1)
	city.add_child(v)
	city._raid_view = v


## 房间发一份背包。装备、材料按账号视图那样编码
func _pack(bag: Array, gear: Array, more := {}) -> void:
	_tick += 1
	_rev += 1
	var pack := {"rev": _rev, "bag": bag.map(Fake._code), "gear": gear.map(Fake._code), "ring": [], "ringCap": 2, "copies": [], "shards": 0}
	pack.merge(more, true)
	main_.level.get("_raid_view").call("receive", "game:raid", {"recoveryId": 1, "tick": _tick, "add": [], "update": [], "remove": [], "pack": pack})
	need(int(main_.level.get("_raid_view").get("_bag_ui").get("mgr").get("rev")) == _rev, "房间发的背包没被收下")


## 拍图：拾取卡、背包（选中道具）、收获提示、撤离结算页，旁边不摆别的，拿去和商店、备战的图对着看
func look() -> void:
	if main_ == null:
		_enter()
	elif main_.level == null or not is_instance_valid(main_.level):
		main_.cam.free()
		main_.free()
		_enter()
	var bg := ColorRect.new()
	bg.color = Color("5f86a3")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	root.move_child(bg, 0)
	var on: Array = f.box["gear"]
	var bag: Array = [Items.tool("reveal"), Items.tool("rune"), Items.herb(2), Items.mat(1), f.gear(3, "core", str(Gear.D.SET_IDS[0]), 30, 6), f.gear(2, "watch", "", 28, 0, true)]
	_pack(bag, on, {"copies": ["hualong"], "shards": 12})
	var ui: CanvasLayer = main_.level.get("_raid_view").get("_bag_ui")
	ui.call("show_loot", [["d:1", 0, Items.tool("reveal")], ["d:2", 0, Items.tool("reveal")], ["d:3", 0, Items.tool("rune")], ["d:4", 0, bag[4]], ["d:5", 0, Items.mat(1)]])
	await snap("cards", 1.2)
	ui.call("toggle_bag")
	await secs(0.6)
	for i in [0, 1, 4]:
		ui.call("_select", "bag", i)
		await snap("bag%d" % i, 0.5)
	ui.call("toggle_bag")
	ui.call("show_loot", [])
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var feed := RaidFeed.new()
	layer.add_child(feed)
	feed.call("receive", {"kills": 1, "items": [{"kind": "tool", "use": "reveal"}, {"kind": "tool", "use": "rune"}, {"kind": "gear", "slot": "glove", "set": "", "tier": 3}], "copies": [], "shards": 0, "spells": 0, "mastery": 0, "insight": 0, "level": 37})
	await snap("feed", 1.0)
	layer.queue_free()
	var out: CanvasLayer = (load("res://scripts/net_v2/raid_result_view.gd") as GDScript).new()
	root.add_child(out)
	out.call("present", {"kind": "out", "kills": 23, "value": 5230, "stashed": 3, "identified": 1, "ring": 1, "sold": 2, "soldValue": 860, "paid": 750, "balance": 104500,
			"insight": 18230.0, "lv": 36, "xp": 1200.0, "items": [{"kind": "tool", "use": "reveal"}, {"kind": "tool", "use": "rune"}, {"kind": "herb", "region": 2}, {"kind": "gear", "slot": "glove", "set": "", "tier": 3}],
			"books": [], "mastery": [], "copies": [{"id": "hualong", "outcome": "copy", "aw": 1}], "lostCopies": [], "shards": 34})
	await snap("result", 6.0)
	out.free()
	bg.free()
