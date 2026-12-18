extends RefCounted
## 灵田种植（2026-11-23）：灵植表、数值、产出。纯数据 + 纯函数；灵田的场景 / 存档 / 界面在 farm_plots.gd。
## 和游戏玩法怎么接：
##   · 五种异植（荧光菇 / 粉晶菇 / 星影果 / 虚空果 / 星辉果；2026-12-10 前是百年灵参等五味灵草，id 没改、存档照用）种出来就是搜打撤里掉的那几样异植（raid_items.gd 的 herb()），
##     进仓库 → 坊市卖灵石（2026-12-04 起没有修为丹了，丹房不再炼丹、2026-12-10 丹房删了；用户：灵田产出「只卖灵石」）
##   · 四种灵果（七彩灵莓 / 玉髓灵藕 / 炎阳灵瓜 / 冰魄灵果）是灵田独有的，同样卖灵石（原来是中品修为丹的辅药，2026-12-04 丹方删了）
##   · 灵种按品阶分境界：高品阶的灵草要到对应境界才种得了（和各区域的境界档对齐）；灵种拿灵石在田边直接买
##   · 生长按真实时间算，下线也照样长；品阶越高长得越久（几分钟到八小时）；灵田块数随境界开垦（一块灵田 4×4 = 16 格，一格种一株）
## 数值是第一版，要并进数值框架（_tasks/numbers_sim/life_sim.gd）里一起校准；这里的数都集中在 PLANTS / FIELD_REALM 几张表里。
## 故意不写 class_name：用 preload 引用。

const Items := preload("res://scripts/raid_items.gd")
const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")

## 模型：plants/<名> = res://assets/plants/<名>.glb（_tasks/farm_plants/make_plants.py 生成）；creatures/<名> = 搜打撤掉落物用的那几种异植
## stages：生长中的各段 [模型, 相对大小]；ripe：成熟可收的样子；size：成熟时最大边长（米，同一株的各段按它统一缩放；
##   2026-11-23 一块灵田改成 4×4 格、一格 2.4 米，成熟 2.35~3.0 米（用户嫌小，铺满一格、大的几样略探出格子）；生长中的各段另有最小尺寸，见 farm_plots.gd 的 MIN_SEEN）
## out：产出 —— "herb" = 同品阶的异植，否则是灵果的名字；n：一次收几个（含两端）
const PLANTS := [
	{"id": "ginseng", "name": "荧光菇", "tier": 0, "realm": 0, "grow": 360.0, "price": 4, "out": "herb", "n": [1, 2], "size": 2.35,
	 "stages": [["plants/sprout_s0", 0.9], ["creatures/herb_glowshroom", 0.6], ["creatures/herb_glowshroom", 0.82]], "ripe": ["creatures/herb_glowshroom", 1.0]},
	{"id": "berry", "name": "七彩灵莓", "tier": 0, "realm": 0, "grow": 720.0, "price": 6, "out": "七彩灵莓", "n": [1, 2], "size": 2.35,
	 "stages": [["plants/berry_s0", 1.0], ["plants/berry_s1", 1.0], ["plants/berry_s2", 1.0], ["plants/berry_s3", 1.0]], "ripe": ["plants/berry_ripe", 1.0]},
	{"id": "lingzhi", "name": "粉晶菇", "tier": 1, "realm": 1, "grow": 1200.0, "price": 16, "out": "herb", "n": [1, 2], "size": 2.45,
	 "stages": [["plants/sprout_s0", 0.9], ["creatures/herb_pinkshroom", 0.6], ["creatures/herb_pinkshroom", 0.82]], "ripe": ["creatures/herb_pinkshroom", 1.0]},
	{"id": "bloodflower", "name": "星影果", "tier": 2, "realm": 2, "grow": 3600.0, "price": 64, "out": "herb", "n": [1, 2], "size": 2.8,
	 "stages": [["plants/sprout_s0", 0.9], ["creatures/herb_starshadow", 0.6], ["creatures/herb_starshadow", 0.82]], "ripe": ["creatures/herb_starshadow", 1.0]},
	{"id": "lotusroot", "name": "玉髓灵藕", "tier": 2, "realm": 2, "grow": 5400.0, "price": 80, "out": "玉髓灵藕", "n": [1, 2], "size": 2.7,
	 "stages": [["plants/lotusroot_s0", 1.0], ["plants/lotusroot_s1", 1.0], ["plants/lotusroot_s2", 1.0]], "ripe": ["plants/lotusroot_ripe", 1.0]},
	{"id": "snowlotus", "name": "虚空果", "tier": 3, "realm": 3, "grow": 10800.0, "price": 240, "out": "herb", "n": [1, 2], "size": 2.6,
	 "stages": [["plants/sprout_s0", 0.9], ["creatures/herb_voidfruit", 0.6], ["creatures/herb_voidfruit", 0.82]], "ripe": ["creatures/herb_voidfruit", 1.0]},
	{"id": "flamemelon", "name": "炎阳灵瓜", "tier": 3, "realm": 3, "grow": 14400.0, "price": 300, "out": "炎阳灵瓜", "n": [1, 1], "size": 2.8,
	 "stages": [["plants/flamemelon_s0", 1.0], ["plants/flamemelon_s1", 1.0], ["plants/flamemelon_s2", 1.0], ["plants/flamemelon_s3", 1.0]], "ripe": ["plants/flamemelon_ripe", 1.0]},
	{"id": "higan", "name": "星辉果", "tier": 4, "realm": 4, "grow": 21600.0, "price": 1000, "out": "herb", "n": [1, 2], "size": 2.6,
	 "stages": [["plants/sprout_s0", 0.9], ["creatures/herb_starfruit", 0.6], ["creatures/herb_starfruit", 0.82]], "ripe": ["creatures/herb_starfruit", 1.0]},
	{"id": "icefruit", "name": "冰魄灵果", "tier": 4, "realm": 4, "grow": 28800.0, "price": 1200, "out": "冰魄灵果", "n": [1, 1], "size": 3.0,
	 "stages": [["plants/icefruit_s0", 1.0], ["plants/icefruit_s1", 1.0], ["plants/icefruit_s2", 1.0], ["plants/icefruit_s3", 1.0]], "ripe": ["plants/icefruit_ripe", 1.0]},
]

## 一块灵田几行几列（2026-11-23 用户：「一块田地可以种 4*4 块植物」）
const GRID := 4
## 六块灵田各自要到的境界才开垦（炼气 1 块 16 格，筑基 2 块，结丹 3，元婴 4，化神 6 块 96 格）。原来是十二块单格的地（PLOT_REALM）
const FIELD_REALM := [0, 1, 2, 3, 4, 4]
const ICON_DIR := "res://assets/plants/icons/"
static var _icons := {}


static func plant(id: String) -> Dictionary:
	for p: Dictionary in PLANTS:
		if str(p["id"]) == id:
			return p
	return {}


## 选种背包、收获提示用的图标：成熟模型拍的透明底小图（_tasks/farm_plants/plant_icons.gd 拍、make_icons.py 加墨边）
static func icon(p: Dictionary) -> Texture2D:
	var id := str(p.get("id", ""))
	if not _icons.has(id):
		var path := ICON_DIR + id + ".png"
		_icons[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[id]


## 收到的东西叫这个名字的是哪种灵植（收获提示配图用）
static func plant_of_out(item_name: String) -> Dictionary:
	for p: Dictionary in PLANTS:
		if out_name(p) == item_name:
			return p
	return {}


## 灵果这件物品（kind 沿用 herb：仓库、坊市卖出都不用改）
static func fruit(name: String) -> Dictionary:
	for p: Dictionary in PLANTS:
		if str(p["out"]) == name:
			var t := int(p["tier"])
			return {"kind": "herb", "name": name, "tier": t, "region": t, "value": int(float(Items.tier_value(t)) * 0.4), "fruit": true}
	return {}


## 收一次得到的物品（n 个）
static func harvest_items(p: Dictionary, rng: RandomNumberGenerator) -> Array:
	var n: Array = p["n"]
	var k := rng.randi_range(int(n[0]), int(n[1]))
	var out: Array = []
	for i in k:
		out.append(Items.herb(int(p["tier"])) if str(p["out"]) == "herb" else fruit(str(p["out"])))
	return out


## 产出叫什么（界面用）
static func out_name(p: Dictionary) -> String:
	return str(Items.HERBS[int(p["tier"])]) if str(p["out"]) == "herb" else str(p["out"])


## 这株种出来以后拿去干什么（选种界面上的一行说明）
## 2026-12-04：没有修为丹了，灵草灵果都只卖灵石
static func use_line(p: Dictionary) -> String:
	var t := clampi(int(p["tier"]), 0, Items.HERBS.size() - 1)
	if str(p["out"]) == "herb":
		return "坊市可卖 %d 灵石" % int(Items.herb(t)["value"])
	return "灵田独有的灵果；坊市可卖 %d 灵石" % int(fruit(str(p["out"]))["value"])


## 时长写成「5 分」「1 时 30 分」「8 时」
static func dur_text(secs: float) -> String:
	var s := maxi(int(ceilf(secs)), 0)
	if s < 60:
		return "%d 秒" % s
	var m := s / 60
	if m < 60:
		return "%d 分 %02d 秒" % [m, s % 60] if (m < 10 and s % 60 != 0) else "%d 分" % m
	var h := m / 60
	return ("%d 时" % h) if m % 60 == 0 else ("%d 时 %d 分" % [h, m % 60])
