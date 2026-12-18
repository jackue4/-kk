extends RefCounted
## 涩谷外圈分区（CE-01，2026-12-15）· 数据表和查询：哪几块地是什么分区、几级、刷什么、搜什么、调试传送点。
## 负责人原话（12-15）：「只有一个核心地表区域不够，要丰富布局」→ 每个分区只有一个身份、一座远处看得见的地标（借异环的做法，画面原创）。
## 12-16 负责人：「时间要统一」→ 分区不再各有各的天光，全图一个时辰（city/city_mood.gd）：
##   神宫参道（西北，外城）  大鸟居 + 石板参道 + 祭典小摊 + 石台上的社殿，开阔、一眼看得见怪和路，节奏慢、偏采集，撤离阵在参道广场
##                          （12-15 负责人看了第一版：「有大面积的树，不要这些，遮挡玩法」→ 树林整片去掉，只在边角点 11 棵樱 / 银杏，战斗区里没有树）
##   竹下通（东北，外城）    拱门 → 主街 → 中央广场 → 尽头的扭蛋塔，两侧小巷和后院；中性墙面配跳色招牌
##   道玄坂（西南）          一条向上的坡，坡顶广场立着圆筒形的屏幕塔 + Live House，精英多；暖窗、霓虹招牌（天黑才亮足）
##   异象口袋 ×3             路口上空一条盘旋上天的环状铁轨，列车还在上面开，单一红 / 蓝色调，里面一只星链宝舱 + 精英
## 做法（不重烘数据包）：载入后在内存里补丁（ce_patch.gd：挖掉分区内的外圈合成楼、加新楼、抬坡），世界建好后挂视觉节点（ce_build.gd）。
## 开关：2026-12-16 负责人定「改成默认打开」；`-- --city-districts=off`（或 `--ce-off`）退回原来的外圈，做对照用。分区的矩形都落在核心 ±512 米之外（那里的楼不能拆、DK 不认），边落在路网中线上。
## 固定点位比距离一律用 near()；点表在 ±880 以内（接缝 ±960）。故意不写 class_name。

const ARG := "--city-districts"

## 分区表。rect = Rect2(x, z, 宽, 深)；tp = 调试传送点（x, z, 朝向）；tier = 借用 city_geo 哪一圈的数值（0 外城 / 1 中城）
const DISTRICTS := [
	{"id": "shrine", "name": "神宫参道", "kind": "shrine", "rect": Rect2(-840.0, -840.0, 240.0, 240.0), "tier": 0, "lv": [1, 6],
		"tp": Vector3(-720.0, -598.0, 0.0),
		"pool": [["city_crystal", 3.0], ["city_rune", 3.0], ["city_bat", 2.0]], "elite": [["city_phantom", 1.0]], "elite_p": 0.10, "fly": "city_bat", "fly_p": 0.22,
		"sites": [["herb", 0.62], ["jar", 0.38]], "site_n": 20, "camp_gap": 50.0, "group": [2, 3]},
	{"id": "takeshita", "name": "竹下通", "kind": "street", "rect": Rect2(600.0, -720.0, 240.0, 240.0), "tier": 0, "lv": [4, 10],
		"tp": Vector3(720.0, -478.0, 0.0),
		"pool": [["city_rune", 3.0], ["city_crystal", 2.0], ["city_gunner", 1.0], ["city_bat", 1.0]], "elite": [["city_raptor", 0.6], ["city_phantom", 0.4]], "elite_p": 0.16, "fly": "city_bat", "fly_p": 0.10,
		"sites": [["jar", 0.55], ["grave", 0.30], ["herb", 0.15]], "site_n": 16, "camp_gap": 40.0, "group": [2, 3]},
	{"id": "dogenzaka", "name": "道玄坂·圆山町", "kind": "slope", "rect": Rect2(-840.0, 480.0, 240.0, 240.0), "tier": 1, "lv": [13, 20],
		"tp": Vector3(-600.0, 600.0, 1.5708),
		"pool": [["city_apostle", 2.4], ["city_gunner", 2.0], ["city_rune", 1.2], ["city_bat", 1.0]], "elite": [["city_phantom", 0.5], ["city_raptor", 0.5]], "elite_p": 0.40, "fly": "city_bat", "fly_p": 0.10,
		"sites": [["grave", 0.45], ["jar", 0.35], ["vault", 0.20]], "site_n": 16, "camp_gap": 32.0, "group": [2, 3]},
]

## 异象口袋：圆形，r 米；hue 红 / 蓝；lv 用所在位置原本的等级，里面固定一只宝舱 + 一个精英点
const POCKETS := [
	{"id": "pk_red", "name": "异象口袋·赤", "c": Vector2(720.0, 240.0), "r": 64.0, "hue": "red", "tp": Vector3(720.0, 178.0, 3.14159)},
	{"id": "pk_blue", "name": "异象口袋·蓝", "c": Vector2(-240.0, 720.0), "r": 64.0, "hue": "blue", "tp": Vector3(-240.0, 658.0, 3.14159)},
	{"id": "pk_red2", "name": "异象口袋·赤", "c": Vector2(240.0, -720.0), "r": 64.0, "hue": "red", "tp": Vector3(240.0, -658.0, 3.14159)},
]

## 神宫参道的撤离传送阵（鸟居口）：社殿前石板广场的东侧（city_geo.gd 的 gates() 拿它换掉原来的西北口）
const SHRINE_GATE := Vector2(-684.0, -727.0)

## 全城塔 / 远景地标
const TOWER_SKY_NAME := "Shibuya Scramble Square"


static func enabled() -> bool:
	var a := OS.get_cmdline_user_args()
	return not (a.has("--ce-off") or a.has(ARG + "=off"))


## 肯定不在任何分区矩形往外 pad 米以内（三个分区都在 |x| ≥ 600、|z| ≥ 480 的角上；改了 DISTRICTS 的 rect 要跟着改，--ce-test 会查）
static func away(x: float, z: float, pad: float) -> bool:
	return absf(x) < 600.0 - pad or absf(z) < 480.0 - pad


static func district(id: String) -> Dictionary:
	for d: Dictionary in DISTRICTS:
		if str(d["id"]) == id:
			return d
	return {}


## 分区里真正重铺的那一块：矩形往里收（四边原来的马路、人行道留着不动，接缝就落在人行道内侧）
static func site(d: Dictionary) -> Rect2:
	match str(d["id"]):
		"shrine": return Rect2(-832.0, -832.0, 224.0, 224.0)
		"takeshita": return Rect2(608.0, -704.0, 224.0, 208.0)
		"dogenzaka": return Rect2(-832.0, 496.0, 224.0, 208.0)
	return d["rect"]


static func site_at(x: float, z: float) -> bool:
	for d: Dictionary in DISTRICTS:
		if site(d).has_point(Vector2(x, z)):
			return true
	return false


static func center_of(d: Dictionary) -> Vector2:
	var r: Rect2 = d["rect"]
	return r.get_center()


## (x, z) 在哪个分区里（空 = 不在）。分区矩形外扩 margin 米
static func district_at(x: float, z: float, margin := 0.0) -> Dictionary:
	for d: Dictionary in DISTRICTS:
		if (d["rect"] as Rect2).grow(margin).has_point(Vector2(x, z)):
			return d
	return {}


static func pocket_at(x: float, z: float, margin := 0.0) -> Dictionary:
	for p: Dictionary in POCKETS:
		if Vector2(x, z).distance_to(p["c"]) <= float(p["r"]) + margin:
			return p
	return {}


## 分区里的难度位置 0~1：森林越往神社越高；竹下通越往北越高；道玄坂越往坡顶（西）越高
static func heat(d: Dictionary, x: float, z: float) -> float:
	var r: Rect2 = d["rect"]
	match str(d["id"]):
		"shrine":
			return clampf((r.end.y - z) / r.size.y, 0.0, 1.0)
		"takeshita":
			return clampf((r.end.y - z) / r.size.y, 0.0, 1.0)
		"dogenzaka":
			return clampf((r.end.x - x) / r.size.x, 0.0, 1.0)
	return 0.5


## 所有调试传送点：[{id, name, pos(Vector3 y 未定), yaw}]，顺序 = 键位 1..N
static func teleports() -> Array:
	var out: Array = []
	for d: Dictionary in DISTRICTS:
		var t: Vector3 = d["tp"]
		out.append({"id": d["id"], "name": d["name"], "x": t.x, "z": t.y, "yaw": t.z})
	for p: Dictionary in POCKETS:
		var t2: Vector3 = p["tp"]
		out.append({"id": p["id"], "name": p["name"], "x": t2.x, "z": t2.y, "yaw": t2.z})
	return out
