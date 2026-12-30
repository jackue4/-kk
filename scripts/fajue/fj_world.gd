extends RefCounted
## 法诀 · 大世界接线：功法（法术 / 修饰 / 心法 / 神通残谱）作为大世界的掉落。raid_manager 在这几处调这里（都是静态函数，第一个参数是管理器）：
##   怪死 / 首领遗藏 / 修士储物袋 / 搜点 → roll()：按「哪里、什么掉的」掷几件，返回大世界物品，跟着原来的掉落一起出来；
##   拾取（_take 的提前分支）→ take()：进这一趟的功法背包（FjStore._bag，不占十二格背包）；
##   拾取光圈飞到身上（_on_orb）→ arrive()：顶部「获得」+ 左边一张功法卡（fj_card.gd）；
##   结算（_finish）→ settle()：撤离成功全部入库；身死全部从身上炸出来掉在原地（联机里别人捡得到）、自己的就没了；
##   断线（room_lost）→ lose()。
## 地上的样子：raid_pickup.gd 认 "fj_" 开头的 kind，走图标公告板那一路（同上古传承的材料：走近 4.2 米自己吸过来），图标下面多一行名字。
## 图标：assets/fajue/drops/<id>.png（一条一张；2026-12-02 起是 _tasks/fajue/icons/bake_icons.gd 代码画的：法术方玉牌 / 修饰圆钱 / 心法六角印 / 残谱古卷）→ assets/fajue/drops/kind_<item|xinfa|hint>.png（一类一张）→ 占位的卷轴图。
## 掉落表在 fj_loot.gd，设计见 _tasks/fajue/DESIGN.md 第十三节。故意不写 class_name：const FjWorld := preload("res://scripts/fajue/fj_world.gd")。

const FjLoot := preload("res://scripts/fajue/fj_loot.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjCard := preload("res://scripts/fajue/fj_card.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Sfx := preload("res://scripts/sfx.gd")

const PREFIX := "fj_"
const PLACEHOLDER := "res://assets/ui/icon_ex_scroll.png"
const ICON_DIR := "res://assets/fajue/drops/"

## 区（0 浅 … 4 深）：按这里的怪的境界档（Prog.mob_tag：草原炼气~筑基 / 黄枫谷结丹 / 血色元婴 / 云梦化神 / 坠魔谷炼虚以上；
## 沙海古墟地面结丹、地下元婴；天工秘所地面元婴、地下化神）；同一区里最深处（depth ≥ DEEP）再往下挪一区
const ZONE_OF_TAG := [0, 0, 1, 2, 3, 4, 4, 4, 4]      # 2026-12-10 LV-90 加神格者
const DEEP := 0.8

## 各地特产（fj_loot.LOCAL_W 倍）：每块地方偏出一路打法的零件
const LOCAL := {
	"mulan0": ["sword", "seek", "swift", "pierce", "tri", "focus", "chain"],                 # 木兰草原：剑修的底子
	"mulan1": ["venom", "thread", "boomer", "orbit", "extend", "pure", "flow"],              # 黄枫谷：毒、丝、回旋
	"mulan2": ["flame", "burst", "giant", "temper", "dense", "charge", "surge"],             # 血色禁地：火、爆、重
	"mulan3": ["ice", "rime", "linger", "sky", "drift", "cold", "frost", "heart"],           # 云梦山：冰、阵、天降
	"mulan4": ["thunder", "blink", "twin", "bounce", "echo", "third", "hollow"],             # 坠魔谷：雷、遁、双发
	"desert": ["flame", "burst", "sky", "giant", "dense", "sun", "charge"],                  # 沙海古墟：烈日与天降
	"lab": ["thunder", "bounce", "blink", "focus", "extend", "thread", "echo", "hollow"],    # 天工秘所：机关、雷、折光
}

static var _tex := {}


static func is_fj(it: Dictionary) -> bool:
	return str(it.get("kind", "")).begins_with(PREFIX)


## {k, id} → 大世界物品（kind = fj_item / fj_xinfa / fj_hint；tier 0 凡 … 3 天，和法宝的前四档同色）
static func item_of(fj: Dictionary) -> Dictionary:
	return {"kind": PREFIX + str(fj.get("k", "item")), "id": str(fj.get("id", "")), "name": FjLoot.name_of(fj),
			"tier": FjLoot.tier_of(fj), "n": 1, "value": 0}


static func fj_of(it: Dictionary) -> Dictionary:
	return {"k": str(it.get("kind", "fj_item")).trim_prefix(PREFIX), "id": str(it.get("id", ""))}


static func tex(it: Dictionary) -> Texture2D:
	var id := str(it.get("id", ""))
	var k := str(it.get("kind", "fj_item")).trim_prefix(PREFIX)
	var key := k + ":" + id
	# 物品材质与结算图标各自持有贴图。这里只借用仍在使用的资源，不能长期留住每种历史掉落。
	var ref := _tex.get(key) as WeakRef
	if ref != null:
		var live := ref.get_ref() as Texture2D
		if live != null:
			return live
		_tex.erase(key)
	var t: Texture2D = null
	for p: String in [ICON_DIR + id + ".png", ICON_DIR + "kind_" + k + ".png", PLACEHOLDER]:
		if ResourceLoader.exists(p):
			t = load(p) as Texture2D
			if t != null:
				break
	if t != null:
		# 当前全套掉落图 45 张。额外限制未知物品的回退键，淘汰弱索引不影响仍持图的拾取或结算页。
		if _tex.size() >= 64:
			_tex.erase(_tex.keys()[0])
		_tex[key] = weakref(t)
	return t


## raid_items.icon_name 的分支：把图塞进 UiStyle 的图缓存（键 icon_fj_<k>_<id>），拾取提示 / 结算照常 UiStyle.icon(名字) 拿得到
static func icon_name(it: Dictionary) -> String:
	var k := str(it.get("kind", "fj_item")).trim_prefix(PREFIX)
	var nm := "fj_%s_%s" % [k, str(it.get("id", ""))]
	if not UiStyle._tex.has("icon_" + nm):
		UiStyle._tex["icon_" + nm] = tex(it)
	return nm


static func zone(tag: int, dep: float) -> int:
	return mini(int(ZONE_OF_TAG[clampi(tag, 0, ZONE_OF_TAG.size() - 1)]) + (1 if dep >= DEEP else 0), FjLoot.ZONE_MAX)


static func where(mgr: Node, ri: int) -> String:
	var m := str(mgr.get("map_id"))
	return m if m != "" else "mulan%d" % clampi(ri, 0, 4)


## 掷一次：src = fj_loot.SRC 的键（mob / site / elite / chest / cache / boss）；ri / dep / tag = 掉的地方的区、深度、境界档
static func roll(mgr: Node, src: String, ri: int, dep: float, tag: int) -> Array:
	var rng: RandomNumberGenerator = mgr.get("_rng")
	var got := FjLoot.roll(src, zone(tag, dep), rng, func(id: String) -> bool: return FjStore.has_xinfa_or_bag(id),
			func(id: String) -> bool: return FjStore.has_hint_or_bag(id), LOCAL.get(where(mgr, ri), []))
	var out: Array = []
	for fj: Dictionary in got:
		out.append(item_of(fj))
	return out


## 拾到（_take 的提前分支；箱子、拾取光圈、联机房主批下来的都走这里）
static func take(mgr: Node, it: Dictionary, quiet: bool) -> void:
	FjStore.bag_add(fj_of(it))
	if not quiet:
		arrive(mgr, it)


## 拾取光圈飞到身上了：顶部「获得」+ 左边一张卡
static func arrive(mgr: Node, it: Dictionary) -> void:
	var hud: Variant = mgr.get("hud")
	if hud == null or not is_instance_valid(hud):
		return
	(hud as Node).call("feed", it, 1)
	var card := _card(hud as Node)
	if card != null:
		card.call("push", it, tex(it), FjStore.bag_size())
	var t := int(it.get("tier", 0))
	Sfx.loot(int(t), -6.0)
	if t >= 2 or str(it.get("kind", "")) != PREFIX + "item":
		Sfx.play("perfect", -10.0, 1.1 + 0.1 * float(t))


static func _card(hud: Node) -> Control:
	var root: Variant = hud.get("_root")
	if root == null or not is_instance_valid(root):
		return null
	var c := (root as Node).get_node_or_null("FjCards") as Control
	if c == null:
		c = FjCard.new()
		c.name = "FjCards"
		c.set("touch", bool(hud.get("touch")))
		(root as Node).add_child(c)
	return c


## 结算。success：全部入库；身死：从身上炸出来掉在原地（联机里登记成共享掉落，房间里的人捡得到），自己的就没了。
## 返回 {got: [{k, id, new, full, n}], lost: [{k, id}]}，结算页（raid_hud.show_result → result_lines）用
static func settle(mgr: Node, success: bool) -> Dictionary:
	if success:
		return {"got": FjStore.bank_bag(), "lost": []}
	var lost := FjStore.bag_drop_all()
	var pl: Variant = mgr.get("player")
	if not lost.is_empty() and pl != null and is_instance_valid(pl):
		var dp: Vector3 = (pl as Node3D).global_position
		var at := Vector3(dp.x, float(mgr.call("_floor", dp.x, dp.z, dp.y + 0.5)), dp.z)
		for fj: Dictionary in lost:
			mgr.call("_drop_item", at + Vector3(0.0, 0.4, 0.0), item_of(fj), 2.0)
	return {"got": [], "lost": lost}


## 断线 / 中途作废：背包里的没了（不掉地上）
static func lose() -> Array:
	return FjStore.bag_drop_all()


## 结算页上的一两行（raid_hud.show_result 调；v = 那一页的竖排容器）
static func result_lines(hud: Node, v: VBoxContainer, fj: Dictionary, success: bool) -> void:
	if fj.is_empty():
		return
	var got: Array = fj.get("got", [])
	var lost: Array = fj.get("lost", [])
	if success and not got.is_empty():
		var parts: Array = []
		var newn := 0
		for e: Dictionary in _merge(got):
			parts.append(str(e["txt"]))
			newn += int(e["new"])
		var t := "功法入库 %d 件：%s" % [got.size(), "、".join(parts)]
		if newn > 0:
			t += "（新得 %d 种）" % newn
		v.add_child(hud.call("_mk_ink", t, 19, UiStyle.QING) as Control)
		v.add_child(hud.call("_mk_ink", "回学院，在「魔法」里装上", 17, UiStyle.TEXT_SOFT) as Control)
	elif not success and not lost.is_empty():
		var parts2: Array = []
		for e: Dictionary in _merge(lost):
			parts2.append(str(e["txt"]))
		v.add_child(hud.call("_mk_ink", "身上的功法 %d 件掉在了原地：%s" % [lost.size(), "、".join(parts2)], 19, UiStyle.CINNABAR) as Control)


## 同名合并成「追魂 ×2」；new = 这一种是头一回有
static func _merge(list: Array) -> Array:
	var order: Array = []
	var by := {}
	for e: Dictionary in list:
		var key := str(e.get("k", "item")) + ":" + str(e.get("id", ""))
		if not by.has(key):
			by[key] = {"nm": FjLoot.name_of(e), "n": 0, "new": 0, "full": 0}
			order.append(key)
		by[key]["n"] = int(by[key]["n"]) + 1
		if bool(e.get("new", false)):
			by[key]["new"] = 1
		if bool(e.get("full", false)) and str(e.get("k", "item")) == "item":
			by[key]["full"] = int(by[key]["full"]) + 1
	var out: Array = []
	for key: String in order:
		var b: Dictionary = by[key]
		var txt := str(b["nm"]) + ((" ×%d" % int(b["n"])) if int(b["n"]) > 1 else "")
		if int(b["full"]) > 0:
			txt += "（已满 %d 枚）" % FjDefs.COUNT_MAX
		out.append({"txt": txt, "new": int(b["new"])})
	return out
