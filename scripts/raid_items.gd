extends RefCounted
## 搜打撤的物品表和局外经济（2026-11-20 搜打撤三档改造）。纯数据 + 纯函数。
## 物品就是一个能直接存进 JSON 的字典：{kind, name, tier, value, ...}
##   gear 装备（2026-12-10 起照原神圣遗物重做，字段和规则见 scripts/gear/gear.gd）：5 个部位 / 品质 / 主副词条 / 套装；局内捡到的未鉴定、死了会丢，
##     鉴定过的永远不丢（穿着进图也不丢）。老的「法宝」（fx 攻 / 守 / 识 / 养 + amt）读档时由 Gear.fix 换成新装备
##   （pill 丹药：修为丹 / 霸主精魄 / 回春丹，2026-12-04 整类删掉——修为只从杀怪来；
##    key 破境丹 / frag 破境丹残片，2026-12-10 也删了——不再渡劫，修为满了自动升境界。老存档里的这几种在 raid_profile._purge_pills 折成灵石）
##   herb 异植（原「灵草」）：region。卖灵石（2026-12-04 起丹房不再炼修为丹 / 回春丹）
##   mat  能晶（原「妖兽灵材」）：region。能量不稳，占 2 格；卖灵石
##   （2026-12-10 超能学院换皮：灵草 / 灵材的名字、模型、图标都换成异次元植物 / 能量结晶，kind 和数值不变；老存档按 RENAMED 改名）
##   tool 符箓：use = rune（破界符：原地起阵撤离）/ reveal（寻宝符：小地图标出附近的搜点）
## 价格单位是灵石（局外的钱，存在 raid_profile.gd）。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
## 2026-11-20 数值框架：丹药药力 / 品质、破境丹概率、坊市、丹方的数都从这里取（progression.gd 只 preload raid_data.gd，不会成环）
const Prog := preload("res://scripts/progression.gd")

const KIND_NAMES := {"gear": "装备", "herb": "异植", "mat": "能晶", "tool": "符箓",
		"inh_mat": "传承材料", "inh_shard": "传承碎片"}
## 2026-11-26 上古传承：局内掉的启灵材料（兽骨 / 灵晶 / 古魂，kind inh_mat）和传承碎片（kind inh_shard，按品阶）——
## 不占背包格（raid_manager._take 提前分支直接记账，结算时 InheritStore.settle），图标在 assets/inherit/mats/（不在 assets/ui/，见 icon_name）
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const UiStyle := preload("res://scripts/ui_style.gd")      # 只用它的图缓存（inh_icon）；ui_style 只 preload ui_paper_box，不成环
const Gear := preload("res://scripts/gear/gear.gd")      # 2026-12-10 装备系统；gear.gd 不 preload 本文件，不成环

# ---------- 法宝 ----------
const FX_NAMES := {"atk": "攻", "guard": "守", "seek": "识", "vital": "养"}
## 各品阶的数值（百分数）
const FX_AMT := {"atk": [6, 12, 20, 30, 45], "guard": [6, 11, 17, 24, 32], "seek": [25, 40, 60, 85, 120], "vital": [25, 40, 60, 85, 120]}
## [名字, 被动]：每个品阶四件，各管一种
const GEAR := [
	[["铁木剑", "atk"], ["青钢盾", "guard"], ["寻灵罗盘", "seek"], ["温玉佩", "vital"]],
	[["金蚨子母刃", "atk"], ["青蛟旗", "guard"], ["照妖镜", "seek"], ["神风舟", "vital"]],
	[["青竹蜂云剑", "atk"], ["玄龟甲", "guard"], ["天目灵珠", "seek"], ["风雷翅", "vital"]],
	[["血魔剑", "atk"], ["八灵尺", "guard"], ["虚天鼎残片", "seek"], ["养魂木", "vital"]],
	[["玄天斩灵剑", "atk"], ["元磁神山", "guard"], ["虚天鼎", "seek"], ["掌天瓶", "vital"]],
]

# ---------- 异植 / 能晶（按区域，下标 = 区域 = 品阶）----------
## 2026-12-10 超能学院换皮：模型来自 miniw_assets/03_道具（荧菇菌种 / 巨大荧菇菌种 / 星影果 / 虚空果实 / 星辉果；
##   元素核碎片 / 凝能晶 / 星能结晶 / 重力结晶 / 空间残片），颜色按品阶色排（灰 / 绿 / 蓝 / 紫 / 金）。图标 assets/ui/icon_herb_<区>.png / icon_mat_<区>.png
const HERBS := ["荧光菇", "粉晶菇", "星影果", "虚空果", "星辉果"]
const HERB_MODELS := ["herb_glowshroom", "herb_pinkshroom", "herb_starshadow", "herb_voidfruit", "herb_starfruit"]
const MATS := ["元素核碎片", "凝能晶", "星能结晶", "重力结晶", "空间残片"]
const MAT_MODELS := ["mat_coreshard", "mat_energycrys", "mat_starcrys", "mat_gravcrys", "mat_spaceshard"]
## 老名字 → 新名字（raid_profile 读档时把仓库 / 随身 / 储物戒里的改过来；联机里老版本掉出来的在结算入库时改）
const RENAMED := {"百年灵参": "荧光菇", "赤阳芝": "粉晶菇", "血灵花": "星影果", "天山雪莲": "虚空果", "幽冥彼岸花": "星辉果",
		"妖狼内丹": "元素核碎片", "枫木灵芯": "凝能晶", "蛟血晶": "星能结晶", "阴冥石": "重力结晶", "古魔残骨": "空间残片"}


## 老存档 / 老版本的物品：灵草 / 灵材改成新名字。改了返回 true
static func rename_old(it: Dictionary) -> bool:
	var nm := str(it.get("name", ""))
	if RENAMED.has(nm) and str(it.get("kind", "")) in ["herb", "mat"]:
		it["name"] = str(RENAMED[nm])
		return true
	return false

# ---------- 符箓 ----------
const TOOLS := {"rune": ["破界符", 1, 220], "reveal": ["寻宝符", 0, 70]}      # [名字, 品阶, 价值]


static func size_of(it: Dictionary) -> int:
	return 2 if str(it.get("kind", "")) == "mat" else 1


static func slots_used(list: Array) -> int:
	var n := 0
	for it: Dictionary in list:
		n += size_of(it)
	return n


static func tier_value(t: int) -> int:
	return int(Data.TIER_VALUE[clampi(t, 0, 4)])


# ---------- 造物品 ----------

## 2026-12-10 装备系统：品质 tier、第 idx 个部位（Gear 的 SLOTS 顺序，超出取模）的一件装备。ident = 直接鉴定好（散件补给）；
## 不鉴定的（坊市货架）买下时 Profile.buy 再鉴定。item_lv = 装备等级
static func gear(tier: int, idx: int, value := -1, item_lv := 1, ident := false) -> Dictionary:
	var slot: String = Gear.D.SLOTS[posmod(idx, Gear.D.SLOTS.size())]
	var it := Gear.make_identified(tier, slot, "", item_lv) if ident else Gear.make(tier, slot, "", item_lv)
	if value >= 0:
		it["value"] = value
		it["v0"] = value
	return it


## 随机部位 / 套装（品质够的话）的一件未鉴定装备
static func rand_gear(tier: int, rng: RandomNumberGenerator, item_lv := 1) -> Dictionary:
	return Gear.make(tier, "", "", item_lv, false, rng)


## 界面上跟在名字后面的品阶字（凡品 / 灵器……）
static func tier_word(it: Dictionary) -> String:
	if str(it.get("kind", "")).begins_with("inh_"):
		return ""      # 传承材料没有品阶；碎片的名字里已经带了「凡阶」…
	return str(Data.TIER_NAMES[clampi(int(it.get("tier", 0)), 0, Data.TIER_NAMES.size() - 1)])


## k = 价值倍数（Prog.mat_k：51 级以上共用第五种，价值按段位拉开）
static func herb(region: int, k := 1.0) -> Dictionary:
	var r := clampi(region, 0, 4)
	return {"kind": "herb", "name": str(HERBS[r]), "tier": r, "region": r, "value": int(tier_value(r) * 0.35 * k)}


static func mat(region: int, k := 1.0) -> Dictionary:
	var r := clampi(region, 0, 4)
	return {"kind": "mat", "name": str(MATS[r]), "tier": r, "region": r, "value": int(tier_value(r) * 0.6 * k)}


static func tool(use: String) -> Dictionary:
	var t: Array = TOOLS[use]
	return {"kind": "tool", "name": str(t[0]), "tier": int(t[1]), "use": use, "value": int(t[2])}


## 一次掉落：n 件。level = 区域序号（越深越好），bonus = 箱子 / 搜点的加成
## 2026-11-20 数值框架：depth = 掉落处在区域里的深度（0 边缘 → 1 巢穴一带）：品阶运气 + depth × Prog.DEPTH_LUCK
## 2026-12-04 经验丹整类删掉：原来 27% 的修为丹 / 回春丹那一档按原比例分给法宝 / 灵材 / 灵草（都能卖灵石，灵石收入大致不掉）
## 2026-12-10 破境丹也删了（原来不到 1%）：符箓 7% → 装备 44% → 能晶 25% → 异植 其余
## up = 那一圈的回报加成（geo.zone_k 的 bonus，2026-12-11），只管装备品质，见 Gear.roll_drop
static func roll(level: int, n: int, rng: RandomNumberGenerator, bonus := 0.0, depth := 0.0, up := 0.0) -> Array:
	var out: Array = []
	var dep := clampf(depth, 0.0, 1.0)
	var mk := Prog.mat_k(level, dep)
	for i in n:
		var k := rng.randf()
		if k < 0.07:
			out.append(tool("rune" if rng.randf() < 0.35 else "reveal"))
		elif k < 0.51:
			out.append(Gear.roll_drop(level, dep, bonus, rng, up))      # 2026-12-10 装备：品质按怪物等级 + 来源（bonus）查表，套装按区域
		elif k < 0.76:
			out.append(mat(level, mk))
		else:
			out.append(herb(level, mk))
	return out


# ---------- 装备的属性 ----------

## 身上的装备加起来，都是比例（0.2 = 20%）
## 2026-12-10 起转给 Gear.fx：老键 atk / guard / seek / vital 照旧（guard = 防御% + 生命 折成的等效减伤，封顶 60%），
## 另有暴击、兵器伤害、能量回复、变身充能、套装（set2 / set4）等。plv = 人物等级（固定值词条按它折；< 0 按同级）
static func fx_total(gear_list: Array, plv := -1) -> Dictionary:
	return Gear.fx(gear_list, plv)


static func fx_line(fx: String, amt: int) -> String:
	match fx:
		"atk":
			return "伤害 +%d%%" % amt
		"guard":
			return "受到的伤害 -%d%%" % amt
		"seek":
			return "搜索、开箱快 %d%%，小地图探得更远" % amt
		"vital":
			return "脱战回血、撤离读条快 %d%%" % amt
	return ""


## 一句话说明（背包 / 洞府里点中物品时显示）
static func desc(it: Dictionary) -> String:
	match str(it.get("kind", "")):
		"gear":
			return Gear.desc(it)
		"herb":
			if bool(it.get("fruit", false)):
				return "灵田种出的灵果，可在坊市卖灵石"
			return "异次元侵蚀长出的异植，可在坊市卖灵石"
		"mat":
			return "异次元能量凝成的结晶，可在坊市卖灵石；能量不稳，占 2 格"
		"tool":
			if str(it.get("use", "")) == "rune":
				return "使用：原地起阵撤离（读条 14 秒，会暴露位置）"
			return "使用：小地图标出方圆 400 米的搜点"
		"inh_mat":
			return "上古传承的启灵材料，不占背包格；回主城「传承」放入启灵"
		"inh_shard":
			return "传承碎片，不占背包格；回主城「传承 · 炼化」合成同阶的传承"
	return ""


## 格子右下角那行小字
static func badge(it: Dictionary) -> String:
	match str(it.get("kind", "")):
		"gear":
			return Gear.badge(it)
		"inh_mat", "inh_shard":
			return "×%d" % maxi(int(it.get("n", 1)), 1)
	return "%d 灵石" % int(it.get("value", 0))


## 图标名（assets/ui/icon_*.png）；图不在的话 item_view.gd 会退回去用种类的通用图标。
## 2026-12-04 修为丹 / 回春丹的图（pill_0..4 / pill_heal）、2026-12-10 破境丹的图（key / key_1..7）随丹一起删了
static func icon_name(it: Dictionary) -> String:
	var k := str(it.get("kind", ""))
	if k == "gear":
		return Gear.icon_name(it)
	if k == "inh_mat" or k == "inh_shard":
		return inh_icon(it)
	# 2026-12-10 异植 / 能晶每种一张（icon_herb_<区> / icon_mat_<区>）；灵田的灵果还用通用的 icon_herb
	if (k == "herb" and not bool(it.get("fruit", false))) or k == "mat":
		return "%s_%d" % [k, clampi(int(it.get("region", it.get("tier", 0))), 0, 4)]
	if k.begins_with("fj_"):
		# 2026-12-01 法诀的功法：图在 assets/fajue/drops/（没有就是占位卷轴），fj_world 塞进 UiStyle 的图缓存。
		# 运行时 load（fj_world → fj_store → raid_profile → 本文件，preload 会成环）
		return str((load("res://scripts/fajue/fj_world.gd") as GDScript).call("icon_name", it))
	return k


## 2026-11-26 上古传承：材料 / 碎片的图标名。图在 assets/inherit/mats/（素材那边做的），UiStyle.tex 只认 assets/ui/ ——
## 第一次用到时把那张图塞进 UiStyle 的图缓存（键 icon_inh_*），拾取卡片 / 背包 / 结算界面照常 UiStyle.icon(icon_name) 就拿得到。没有图就退回储物袋
static func inh_icon(it: Dictionary) -> String:
	var k := str(it.get("kind", ""))
	var nm := ""
	var path := ""
	if k == "inh_mat":
		var mid := str(it.get("id", ""))
		nm = "inh_" + mid
		path = str(InhDefs.MAT_ICON.get(mid, ""))
	else:
		var t := clampi(int(it.get("tier", 0)), 0, 4)
		nm = "inh_shard_%d" % t
		path = "res://assets/inherit/mats/shard_%d.png" % t
		if not ResourceLoader.exists(path):
			path = InhDefs.SHARD_ICON
	var key := "icon_" + nm
	if not UiStyle._tex.has(key):
		UiStyle._tex[key] = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else UiStyle.tex("icon_pouch")
	return nm


# ---------- 局外：坊市 ----------

## 坊市的货：{item: 买到的物品, price: 灵石}（2026-12-04 回春丹 / 修为丹下架；2026-12-10 破境丹下架、丹房整个删了）
static func shop() -> Array:
	var out: Array = []
	out.append({"item": tool("reveal"), "price": 160})
	out.append({"item": tool("rune"), "price": 520})
	# 2026-12-10 装备：普通 / 精良各五个部位的散件（未鉴定，买下时鉴定；装备等级 = 人物等级）
	var plv := int((load("res://scripts/raid_profile.gd") as GDScript).call("data").get("lv", 1))
	for i in 5:
		out.append({"item": gear(0, i, tier_value(0), plv), "price": 180})
	for i in 5:
		out.append({"item": gear(1, i, tier_value(1), plv), "price": 900})
	return out
