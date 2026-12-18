extends RefCounted
## 旧金山搜打撤 · 金门大桥桥面的怪和资源（2026-12-14 DK-01）。sf_raid_geo.gd 在 extra_camps / extra_sites / spot_near / mob_pool 里问它。
## 用户原话：「金门大桥这关，桥上还没有进行怪物部署，你针对这个关卡的等级定位，进行一些怪物、资源的投放」。
##
## 等级定位（没改，沿用 sf_raid_geo 的三圈）：桥面属内圈·领域者（41~50）：南引桥（还在陆地上空）43~45，跨海那段从南往北 45 → 48，北岸马林岬 48 → 50。
## 所以桥是「从炮台要塞往马林岬顶上推」的一条走廊，越往北越难；怪只用内圈的四种（晶像 / 晶蝎 / 焊修机 / 钳击机）+ 雾灵 + 两种精英。
##
## 怪（以前：每 110 米一个空场随机抽 3~5 只同一种）：照战损大桥（scripts/sfgate/sf_wreck.gd，SF-02）的段落一处处编：
##   · 空场位置直接用布景的 wreck.camps（两边同一套算法，布景在那一圈留了 8 米空地），每个空场按 ARENAS 表配「一组一种怪」，
##     一组 = 一个刷怪点（raid_camps 的点，单一种类、只数定死；精英单独一个点，免得随从轮回成第二只精英）；
##   · 三处精英：伏击车队（铁穹猎杀者）、断桥南头（寒雾巨卫）、前沿阵地（铁穹猎杀者）；断桥 / 南塔 / 西侧缺口有雾灵在空中；
##   · 布景没留空场的三段（南锚碇、收费站检查站、北锚碇）在 EXTRA 里另找空地（问布景的占位表 clear_at，找不到就不放）。
## 资源（以前桥上一个搜点都没有：搜点只扫陆地）：SITES 按段落放 10 处 —— 急救补给（救援现场 / 堵车 / 前沿阵地 / 北锚碇）、
##   营房保险箱（检查站 / 集装箱街垒 / 岩柱林 / 北塔街垒）、要塞军械库（伏击车队，破解时引守卫）、星链宝舱（坠机点）。
##   掉什么照搜点规则按「这里几级」掷，不另加倍率。落点同样问 clear_at（不压车 / 不压刷怪空场 / 不在洞上）+ 脚下要是桥面（不站车顶）。
## 另外：桥上的守卫 / 闲怪落点（spot_near）以前只认陆地，桥上开军械库刷不出守卫 —— 这里按桥面坐标 (s, u) 找；怪池换成 BRIDGE_POOL。
## 自检：`-- --max-lv --profile-tag=sf --sf-raid-test`（sf_raid_test.gd 的桥面那几项）。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")

## 空场编组：[空场弧长（约）, 名字, [[怪, 只数], …]]。弧长从北锚碇外算起（s 小 = 北），对不上 ±40 米的空场走老的随机编组
const ARENAS := [
	[2156.0, "南边跨·翻车路段", [["sf_claw", 5], ["sf_welder", 3]]],
	[2036.0, "南塔断梁", [["sf_golem", 4], ["sf_wisp", 4]]],
	[1916.0, "救援现场", [["sf_scorp", 5], ["sf_claw", 3]]],
	[1796.0, "伏击车队", [["sf_hunter", 1], ["sf_claw", 5], ["sf_welder", 3]]],
	[1676.0, "车队尾", [["sf_welder", 5], ["sf_scorp", 3]]],
	[1556.0, "集装箱街垒", [["sf_welder", 4], ["sf_golem", 4]]],
	[1436.0, "断桥南头", [["sf_giant", 1], ["sf_golem", 4], ["sf_wisp", 4]]],
	[1316.0, "断桥北头", [["sf_scorp", 5], ["sf_claw", 3]]],
	[1196.0, "岩柱林", [["sf_golem", 5], ["sf_scorp", 3]]],
	[1075.0, "西侧缺口", [["sf_wisp", 5], ["sf_scorp", 4]]],
	[955.0, "前沿阵地", [["sf_hunter", 1], ["sf_welder", 5], ["sf_claw", 3]]],
	[835.0, "二号弹坑", [["sf_scorp", 5], ["sf_claw", 3]]],
	[715.0, "北塔街垒", [["sf_welder", 5], ["sf_claw", 3]]],
	[595.0, "北边跨", [["sf_golem", 5], ["sf_claw", 3]]],
]
## 布景没留空场的段落另找空地放：[目标弧长, 前后找多远, 名字, [[怪, 只数], …]]
## 12-14 用户试玩后「怪有点少，再密一点」：空场每处 5 只 → 8 只上下，空场之间（约 120 米）再各补一队巡逻，
## 引桥 / 锚碇段也多两处。同屏上限（raid_manager.MOB_CAP 22）没动：走到哪都是身边最近的先建。
const EXTRA := [
	[2625.0, 45.0, "收费站检查站", [["sf_welder", 4], ["sf_claw", 3]]],
	[2550.0, 35.0, "收费站北·堵车", [["sf_scorp", 3], ["sf_claw", 2]]],
	[2440.0, 40.0, "南引桥车阵", [["sf_claw", 3], ["sf_golem", 2]]],
	[2350.0, 40.0, "南锚碇路障", [["sf_claw", 4], ["sf_welder", 3]]],
	[2250.0, 35.0, "南边跨入口", [["sf_welder", 3], ["sf_scorp", 2]]],
	# 空场之间的巡逻队（两个空场正中间，前后找 30 米）
	[2096.0, 30.0, "南塔前巡逻", [["sf_claw", 3], ["sf_scorp", 2]]],
	[1976.0, 30.0, "南塔后巡逻", [["sf_welder", 3], ["sf_golem", 1]]],
	[1856.0, 30.0, "车队前巡逻", [["sf_scorp", 3], ["sf_claw", 2]]],
	[1736.0, 30.0, "车队中巡逻", [["sf_claw", 3], ["sf_welder", 2]]],
	[1616.0, 30.0, "街垒前巡逻", [["sf_golem", 2], ["sf_scorp", 3]]],
	[1496.0, 30.0, "坠机点巡逻", [["sf_welder", 3], ["sf_wisp", 2]]],
	[1376.0, 30.0, "断口巡逻", [["sf_wisp", 3], ["sf_claw", 2]]],
	[1256.0, 30.0, "岩柱林南巡逻", [["sf_scorp", 3], ["sf_golem", 2]]],
	[1136.0, 30.0, "缺口南巡逻", [["sf_claw", 3], ["sf_welder", 2]]],
	[1015.0, 30.0, "阵地前巡逻", [["sf_welder", 3], ["sf_scorp", 2]]],
	[895.0, 30.0, "弹坑南巡逻", [["sf_claw", 3], ["sf_golem", 2]]],
	[775.0, 30.0, "北塔前巡逻", [["sf_scorp", 3], ["sf_welder", 2]]],
	[655.0, 30.0, "北边跨巡逻", [["sf_golem", 2], ["sf_claw", 3]]],
	[520.0, 40.0, "北锚碇前车阵", [["sf_scorp", 3], ["sf_welder", 2]]],
	[430.0, 60.0, "北锚碇路障", [["sf_scorp", 4], ["sf_golem", 3]]],
]
## 搜点：[目标弧长, 种类, 名字（只给自检 / 注释看，游戏里按种类显示）, 前后找多远]
const SITES := [
	[2625.0, "grave", "检查站保险箱", 40.0],
	[2480.0, "herb", "堵车里的急救补给", 50.0],
	[1975.0, "herb", "救援现场急救补给", 35.0],
	[1735.0, "vault", "伏击车队军械库", 35.0],
	[1600.0, "grave", "集装箱街垒保险箱", 30.0],
	[1497.0, "urn", "坠机点星链宝舱", 30.0],
	[1250.0, "grave", "岩柱林保险箱", 40.0],
	[1024.0, "herb", "前沿阵地急救补给", 30.0],
	[765.0, "grave", "北塔街垒保险箱", 35.0],
	[450.0, "herb", "北锚碇急救补给", 60.0],
]
## 桥上搜点守卫 / 闲怪的怪池（内圈的四种地面怪）
const BRIDGE_POOL := ["sf_welder", "sf_claw", "sf_scorp", "sf_golem"]
const ELITES := ["sf_hunter", "sf_giant"]
const FLYERS := ["sf_wisp"]
const ARENA_R := 6.0           # 空场里一组怪散多开（布景留了 8 米）
const EXTRA_R := 5.0
const SITE_R := {"vault": 4.6, "urn": 3.6, "grave": 3.2, "herb": 3.4}

var level: Node3D
var bridge: Node3D = null
var wreck: Node3D = null
var deck_hw := 13.7
var road_hw := 9.7
var placed: Array = []         # 自检：[名字, 弧长, 位置]（空场 / 另找的点 / 搜点）
var missed: Array = []         # 自检：没找到地方放的
var _taken: Array = []         # 这里已经放下的点 [位置, 半径]：另找的刷怪点 / 搜点互相让开（布景的占位表不知道它们）


func _init(lv: Node3D) -> void:
	level = lv
	var b: Variant = lv.get("bridge")
	if b is Node3D:
		bridge = b
		var w: Variant = bridge.get("wreck")
		if w is Node3D:
			wreck = w
		deck_hw = float(bridge.get("deck_w")) * 0.5
		road_hw = float(bridge.call("road_hw"))


func ok() -> bool:
	return bridge != null and wreck != null


# ---------- 桥面坐标 ----------

## 世界坐标 → [弧长 s, 横向 u（正 = 西）, 桥面中线高]
func su_of(p: Vector3) -> Vector3:
	var s := float(bridge.call("s_of", Vector2(p.x, p.z)))
	for _i in 2:
		var q: Array = bridge.call("at_s", s)
		var c: Vector3 = q[0]
		var d: Vector2 = q[1]
		s += (p.x - c.x) * d.x + (p.z - c.z) * d.y
	var q2: Array = bridge.call("at_s", s)
	var c2: Vector3 = q2[0]
	var d2: Vector2 = q2[1]
	return Vector3(s, (p.x - c2.x) * -d2.y + (p.z - c2.z) * d2.x, c2.y)


## 这一点在桥面上（横向在桥宽里、高度贴着桥面）
func on_deck(p: Vector3) -> bool:
	if not ok():
		return false
	var su := su_of(p)
	var total: PackedFloat32Array = bridge.get("deck_s")
	return su.x > 1.0 and su.x < total[total.size() - 1] - 1.0 and absf(su.y) < deck_hw + 0.5 and absf(p.y - su.z) < 8.0


func pt(s: float, u: float) -> Vector3:
	return wreck.call("pt", s, u)


## (s, u) 脚下是桥面本身（不是车顶 / 洞），周围 rr 米也是
func _flat(s: float, u: float, rr: float) -> Vector3:
	var c := pt(s, u)
	for o: Vector2 in [Vector2.ZERO, Vector2(rr, 0.0), Vector2(-rr, 0.0), Vector2(0.0, rr), Vector2(0.0, -rr)]:
		var q := pt(s + o.x, u + o.y)
		var y := float(level.call("floor_at", q.x, q.z, q.y + 1.0))
		if absf(y - q.y) > 0.35:
			return Vector3.INF
	return Vector3(c.x, float(level.call("floor_at", c.x, c.z, c.y + 1.0)), c.z)


## s0 前后 span 米里找一块半径 rr 的空地（问布景的占位表：不压车 / 刷怪空场 / 洞；脚下是桥面）。
## 先找离 s0 近的，同一个 s 先找靠两边的（贴着护栏、车阵边上，不堵路中间）。找不到返回 INF
func free_spot(s0: float, span: float, rr: float) -> Vector3:
	var us: Array = []
	var u := road_hw - rr * 0.6 - 0.3
	while u > 0.0:
		us.append(u)
		us.append(-u)
		u -= 2.5
	us.append(0.0)
	var k := 0
	while float(k) * 3.0 <= span:
		for sg: float in ([1.0] if k == 0 else [1.0, -1.0]):
			var s := s0 + sg * float(k) * 3.0
			for uu: float in us:
				if not bool(wreck.call("clear_at", s, uu, rr)):
					continue
				if _near_taken(pt(s, uu), rr):
					continue
				var p := _flat(s, uu, rr * 0.7)
				if p.is_finite():
					return p
		k += 1
	return Vector3.INF


func _near_taken(p: Vector3, rr: float) -> bool:
	for e: Array in _taken:
		var q: Vector3 = e[0]
		if Vector2(p.x - q.x, p.z - q.z).length() < rr + float(e[1]) + 3.0:
			return true
	return false


# ---------- 刷怪点 ----------

## out = 刷怪点表（接着往后加）；fallback(pos, id) = 对不上表的空场走老的随机编组
func add_camps(out: Array, fallback: Callable) -> void:
	var arenas: Array = wreck.get("camps")
	for s: float in arenas:
		var row: Array = []
		for a: Array in ARENAS:
			if absf(float(a[0]) - s) < 40.0:
				row = a
				break
		var c := pt(s, 0.0)
		var pos := Vector3(c.x, float(level.call("floor_at", c.x, c.z, c.y + 4.0)), c.z)
		if row.is_empty():
			out.append(fallback.call(pos, "deck%d" % out.size()))
			missed.append(["空场 s %.0f 不在编组表里，随机编组" % s, s])
			continue
		_groups(out, pos, str(row[1]), row[2], ARENA_R)
		_taken.append([pos, ARENA_R])
		placed.append([str(row[1]), s, pos])
	for e: Array in EXTRA:
		var p := free_spot(float(e[0]), float(e[1]), EXTRA_R + 1.0)
		if not p.is_finite():
			missed.append([str(e[2]), float(e[0])])
			continue
		_groups(out, p, str(e[2]), e[3], EXTRA_R)
		_taken.append([p, EXTRA_R])
		placed.append([str(e[2]), su_of(p).x, p])


## 一个地方的几组怪：一组一个刷怪点（同一个中心）
func _groups(out: Array, pos: Vector3, title: String, groups: Array, rr: float) -> void:
	for g: Array in groups:
		var kind := str(g[0])
		out.append({"id": "deck%d" % out.size(), "pos": pos, "kinds": [kind], "n": int(g[1]), "elite": kind in ELITES,
				"r": rr, "layer": "surface", "title": title})


# ---------- 搜点 ----------

## out = 搜点表；mk(kind, pos) = sf_raid_geo 的 _site；taken = 搜点间距网格（这里放的也登记进去）；add(taken, p) = _g_add
func add_sites(out: Array, mk: Callable, taken: Dictionary, add: Callable) -> void:
	for e: Array in SITES:
		var kind := str(e[1])
		var p := free_spot(float(e[0]), float(e[3]), float(SITE_R.get(kind, 3.4)))
		if not p.is_finite():
			missed.append([str(e[2]), float(e[0])])
			continue
		_taken.append([p, float(SITE_R.get(kind, 3.4))])
		p.y += 0.02
		add.call(taken, p)
		var st: Dictionary = mk.call(kind, p)
		st["title"] = str(e[2])
		out.append(st)
		placed.append([str(e[2]), su_of(p).x, p])


# ---------- 守卫 / 闲怪落点 ----------

## c 在桥面上：c 附近 r_min ~ r_max 米找桥面上能站的地方（路面里、不在洞边、脚下高度和 c 差不多）。不在桥面上返回 null（走陆地的找法）
func spot_near(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Variant:
	if not on_deck(c):
		return null
	var su := su_of(c)
	for _i in 16:
		var a := rng.randf() * TAU
		var d := rng.randf_range(r_min, r_max)
		var s := su.x + cos(a) * d
		var u := clampf(su.y + sin(a) * d, -road_hw + 0.8, road_hw - 0.8)
		if bool(bridge.call("in_hole", s, u, 1.5)):
			continue
		var q := pt(s, u)
		var y := float(level.call("floor_at", q.x, q.z, c.y + 2.0))
		if absf(y - c.y) < 3.0:
			return Vector3(q.x, y + 0.05, q.z)
	return Vector3.INF


func pool() -> Array:
	var out: Array = []
	for id: String in BRIDGE_POOL:
		out.append(Data.ex_def(id))
	return out
