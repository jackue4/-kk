extends RefCounted
## 涩谷搜打撤 · 城外的大世界（2026-12-16，CW-01）：城市方块（±960 米）外面那一圈海岸 / 山 / 海岛上的怪、搜点、宝地、撤离阵、巢穴。
## 用户原话：「涉谷这个关卡变大了，调整一下资源投放的范围，怪物投放，资源投放的面积扩大一点，让玩家有大世界探索的欲望」。
## 地形是 CO-01 的海岸（scripts/city_coast/co_data.gd，level.coast）；`--city-coast=off` 时没有这一圈，本文件整个不用，城里的点和以前一样。
## city_geo.gd 在圈表末尾接上 ZONES，等级 / 掉落 / 怪都照通用规则（raid_kit）走；城里原来的点一个不动。
##
##   区域（ZONES）      在哪                                等级       回报加成   去那里图什么
##   海边小镇           南边的街巷和沙滩、西南海湾           2~8        0.05      新手顺着街走到海边就有；沙滩、海湾各一只宝舱
##   滨水步道           东边一条，观览车、石栈桥             5~10       0.08      栈桥尽头、湾岸高架下各一只宝舱
##   山脚林带           北 / 西两面贴着城的一百来米          5~10       0.05      进山前的过渡
##   北山峠道           北面的山、发夹弯、北海岸公路          11~18      0.2       发夹弯金库、北岬灯塔 / 北海岸宝舱
##   西崖海岸           西面的山和断崖公路                    12~20      0.22      断崖金库
##   峠顶·风车岭        西北最高处的展望台 + 三座风车的山脊    21~27      0.38      巢穴首领「岚峠牛王」+ 金库 + 宝舱
##   灯塔岛             南边海上的小岛                        23~30      0.4       巢穴首领「潮灯巨像」+ 金库 + 宝舱
##
## 取舍（我定的）：
##   · 城里是「越往中心越难」，城外反过来「越往外越难、越值钱」：两头都有高难高收益，中间（外城 + 山脚 + 海边）是新手的地方；
##   · 每个区域至少一处「宝地」（SPOTS）：宝舱 / 金库 + 一队精英守卫，天上立一道细光柱（city_wild_marks.gd），老远看得见、搜完就灭；
##   · 城里没有的怪放在城外（林影豹、礁岩晶蝎、雾灵、雾隐灵狐、海雾晶像、寒雾巨卫，都是现成的定义），走远了能见到新东西；
##   · 落点只认「露天、够平、不在水里、不在树丛 / 公路 / 铁轨上、离房子够远、不在隧道里」，全按烘好的数据算、不碰会动的列车，各端一样；
##   · 列车 / 车流不管，怪被追到哪算哪。
## 故意不写 class_name：用 preload 引用。

const CoData := preload("res://scripts/city_coast/co_data.gd")

const CITY := 960.0
const STEP := 12.0                 # 扫空地的格子（2 米高度网格的整数倍，直接读格点）
const FOOT := 115.0                # 山脚林带的宽度（离城边）
const SW_Z := 560.0                # 西边这条线以南算西南海湾（平地），归海边小镇那一档
const ISLE := Vector2(-530.0, 1575.0)
const ISLE_R := 205.0
const PEAK := Vector2(-1232.0, -1372.0)
const PEAK_R := 190.0
const RIDGE := [-450.0, -1600.0, 320.0, -1380.0]      # 风车岭（x0, z0, x1, z1）
## 有陆地的几块（x0, z0, x1, z1），只扫这些；北边到海岸线为止
const RECTS := [[-1680.0, -1788.0, 1080.0, -972.0], [-1680.0, -960.0, -972.0, 1224.0], [972.0, -960.0, 1068.0, 1224.0],
		[-960.0, 972.0, 960.0, 1224.0], [-708.0, 1404.0, -360.0, 1740.0]]
const MW := 1024                   # 占用图边长：4 米一格

## 区域表（接在城里的圈后面）。camp_gap 是刷怪点间距，site_n 是撒在野地里的搜点数（宝地另算）
const ZONES := [
	{"id": "town", "name": "海边小镇", "lv": [2, 8], "bonus": 0.05, "elite_p": 0.09, "camp_gap": 52.0, "site_n": 26,
		"pool": [["city_crystal", 3.0], ["city_rune", 2.4], ["sf_scorp", 1.2]], "fly": "sf_bat", "fly_p": 0.16,
		"elite": [["city_raptor", 0.5], ["city_phantom", 0.5]], "sites": [["jar", 0.5], ["herb", 0.4], ["grave", 0.1]]},
	{"id": "prom", "name": "滨水步道", "lv": [5, 10], "bonus": 0.08, "elite_p": 0.1, "camp_gap": 50.0, "site_n": 15,
		"pool": [["city_rune", 2.6], ["city_crystal", 2.0], ["city_gunner", 1.0], ["city_apostle", 0.8]], "fly": "sf_bat", "fly_p": 0.16,
		"elite": [["city_phantom", 0.6], ["city_raptor", 0.4]], "sites": [["jar", 0.5], ["herb", 0.3], ["grave", 0.2]]},
	{"id": "foot", "name": "山脚林带", "lv": [5, 10], "bonus": 0.05, "elite_p": 0.1, "camp_gap": 54.0, "site_n": 20,
		"pool": [["city_rune", 2.2], ["city_crystal", 2.0], ["sf_panther", 1.3]], "fly": "city_bat", "fly_p": 0.15,
		"elite": [["sf_fox", 0.7], ["city_raptor", 0.3]], "sites": [["herb", 0.6], ["jar", 0.4]]},
	{"id": "pass", "name": "北山峠道", "lv": [11, 18], "bonus": 0.2, "elite_p": 0.16, "camp_gap": 54.0, "site_n": 34,
		"pool": [["sf_panther", 2.8], ["city_rune", 1.2], ["city_apostle", 1.4], ["sf_claw", 1.2]], "fly": "sf_wisp", "fly_p": 0.16,
		"elite": [["sf_fox", 0.6], ["city_raptor", 0.4]], "sites": [["herb", 0.35], ["jar", 0.3], ["grave", 0.35]]},
	{"id": "cliff", "name": "西崖海岸", "lv": [12, 20], "bonus": 0.22, "elite_p": 0.16, "camp_gap": 54.0, "site_n": 26,
		"pool": [["sf_scorp", 2.4], ["sf_panther", 1.4], ["city_gunner", 1.4], ["city_apostle", 1.0]], "fly": "sf_bat", "fly_p": 0.17,
		"elite": [["city_phantom", 0.5], ["sf_fox", 0.5]], "sites": [["grave", 0.4], ["jar", 0.35], ["herb", 0.25]]},
	{"id": "peak", "name": "峠顶·风车岭", "lv": [21, 27], "bonus": 0.38, "elite_p": 0.22, "camp_gap": 46.0, "group": [3, 4], "site_n": 12,
		"pool": [["sf_claw", 2.0], ["sf_golem", 1.4], ["city_gunner", 1.6], ["city_apostle", 1.6]], "fly": "sf_wisp", "fly_p": 0.18,
		"elite": [["sf_hunter", 0.5], ["sf_giant", 0.5]], "sites": [["grave", 0.6], ["jar", 0.25], ["vault", 0.15]]},
	{"id": "isle", "name": "灯塔岛", "lv": [23, 30], "bonus": 0.4, "elite_p": 0.24, "camp_gap": 40.0, "group": [3, 4], "site_n": 6,
		"pool": [["sf_scorp", 2.2], ["sf_golem", 2.0], ["city_apostle", 1.2]], "fly": "sf_wisp", "fly_p": 0.2,
		"elite": [["sf_giant", 0.7], ["sf_fox", 0.3]], "sites": [["grave", 0.7], ["jar", 0.3]]},
]

## 宝地：名字、在哪附近、放什么（宝舱 urn / 金库 vault / 保险箱 grave）、几队精英守卫。deck = 在栈桥这种实心台面上，按写的坐标放、不找空地
const SPOTS := [
	{"id": "isle", "name": "灯塔岛", "at": Vector2(-470.0, 1610.0), "sites": ["urn", "vault"], "guard": 1},
	{"id": "peak", "name": "峠顶展望台", "at": Vector2(-1196.0, -1340.0), "sites": ["urn", "vault"], "guard": 1},
	{"id": "wind1", "name": "风车岭", "at": Vector2(170.0, -1455.0), "sites": ["urn"], "guard": 1},
	{"id": "wind2", "name": "风车岭", "at": Vector2(-60.0, -1485.0), "sites": ["grave", "grave"], "guard": 1},
	{"id": "wind3", "name": "风车岭", "at": Vector2(-300.0, -1475.0), "sites": ["vault"], "guard": 1},
	{"id": "cape", "name": "北岬灯塔", "at": Vector2(920.0, -1535.0), "sites": ["urn"], "guard": 1},
	{"id": "hairpin", "name": "发夹弯", "at": Vector2(435.0, -1220.0), "sites": ["vault"], "guard": 1},
	{"id": "north", "name": "北海岸", "at": Vector2(120.0, -1690.0), "sites": ["urn"], "guard": 1},
	{"id": "cliff", "name": "西崖断崖", "at": Vector2(-1400.0, -200.0), "sites": ["vault"], "guard": 1},
	{"id": "bay", "name": "西南海湾", "at": Vector2(-1130.0, 880.0), "sites": ["urn"], "guard": 1},
	{"id": "beach", "name": "浜町沙滩", "at": Vector2(150.0, 1152.0), "sites": ["urn"], "guard": 1},
	{"id": "wheel", "name": "湾岸桥下", "at": Vector2(1036.0, -290.0), "sites": ["urn"], "guard": 1},
	{"id": "pier", "name": "石栈桥", "at": Vector2(1222.0, 420.0), "sites": ["urn"], "guard": 1, "deck": Vector2(1196.0, 420.0)},
]
const LAIRS := [["city_tide", Vector2(-560.0, 1560.0), "灯塔岛"], ["city_gale", Vector2(-1232.0, -1372.0), "峠顶"]]
## 野外精英（2026-12-16 用户：「一些空旷的大场景，可以加入精英怪」）：挑城外最空的平地（半径 34 米内几乎没有树 / 路 / 房子，高差小）。
## 和巢穴首领同一张表往后排（编号 lid 是联机用的：只往后加，别插队）；倒下 240 秒后再刷（ex_mobs 的 respawn）
const FIELD := [["field_crab", Vector2(60.0, 1164.0), "浜町沙滩"], ["field_crab", Vector2(-1008.0, 1176.0), "西南海湾"],
		["field_tricera", Vector2(-1032.0, 996.0), "西南草场"], ["field_tricera", Vector2(204.0, -1008.0), "北山山脚"],
		["field_stego", Vector2(756.0, 1044.0), "小镇东郊"], ["field_stego", Vector2(576.0, -1008.0), "峠道入口"],
		["field_dilo", Vector2(-1152.0, 720.0), "西崖南坡"], ["field_dilo", Vector2(648.0, -1344.0), "峠道半山"],
		["field_trex", Vector2(1032.0, 600.0), "滨水步道"], ["field_trex", Vector2(-1284.0, -348.0), "西崖高地"],
		["field_yeti", Vector2(120.0, -1452.0), "风车岭"], ["field_yeti", Vector2(-1092.0, -1368.0), "峠顶东坪"]]
## 城外的撤离传送阵：[编号, 名字, 大致位置]
const GATES := [["w_beach", "浜町海岸", Vector2(-60.0, 1140.0)], ["w_east", "滨水步道", Vector2(1036.0, 120.0)], ["w_north", "北山登山口", Vector2(-120.0, -1030.0)],
		["w_cliff", "西崖", Vector2(-1190.0, 60.0)], ["w_peak", "峠顶", Vector2(-1200.0, -1395.0)], ["w_isle", "灯塔岛", Vector2(-590.0, 1510.0)]]
## 地名：[名字, x, z, 半径]，从上往下第一个对上的算；都没对上就用区域名
const PLACES := [["峠顶展望台", -1240.0, -1388.0, 105.0], ["北岬灯塔", 930.0, -1545.0, 110.0], ["峠道发夹弯", 435.0, -1215.0, 175.0],
		["石栈桥", 1150.0, 420.0, 100.0], ["观览车广场", 1030.0, -474.0, 90.0], ["湾岸桥下", 1036.0, -290.0, 60.0]]

var coast: CoData
var up: RefCounted = null          # CU-01 新场地的实心盒（city_geo 挂）：海湾新城、桥、湾岸线、工地、沙排底下 / 里面不放点
var ms := 0.0
var _hb := PackedByteArray()       # coast 的高度网格（引用，不另存一份）
var _occ := PackedByteArray()      # 4 米一格：1 树丛、2 公路、4 铁轨
var _cells: Array = []             # [[落脚点, 离墙几米], …]
var _spots: Array = []
var _by := {}                      # 96 米一格 → 这一格里的空地（找「离某处最近的空地」用）


func _init(co: CoData) -> void:
	coast = co


# ---------- 这里是哪个区域 ----------

static func outside(x: float, z: float) -> bool:
	return x > CITY or x < -CITY or z > CITY or z < -CITY


## ZONES 的下标；城里 = -1
static func zone_of(x: float, z: float) -> int:
	if not outside(x, z):
		return -1
	if Vector2(x, z).distance_squared_to(ISLE) < ISLE_R * ISLE_R:
		return 6
	if Vector2(x, z).distance_squared_to(PEAK) < PEAK_R * PEAK_R or (x > float(RIDGE[0]) and z > float(RIDGE[1]) and x < float(RIDGE[2]) and z < float(RIDGE[3])):
		return 5
	if z < -CITY:
		return 2 if maxf(-z, absf(x)) < CITY + FOOT else 3
	if x < -CITY:
		if z > SW_Z:
			return 0
		return 2 if x > -CITY - FOOT else 4
	return 1 if x > CITY else 0


## 在区域里的位置：0 最容易、1 最难。城外是离城越远越难
static func heat(i: int, x: float, z: float) -> float:
	var out := maxf(absf(x), absf(z)) - CITY
	match i:
		0:
			return clampf(out / 250.0, 0.0, 1.0)
		1, 2:
			return clampf(out / 110.0, 0.0, 1.0)
		3, 4:
			return clampf((out - FOOT) / 480.0, 0.0, 1.0)
		5:
			return clampf(1.0 - Vector2(x, z).distance_to(PEAK) / 190.0, 0.0, 1.0) if x < -900.0 else 0.45
	return clampf(1.15 - Vector2(x, z).distance_to(ISLE) / 170.0, 0.0, 1.0)


static func place(x: float, z: float) -> String:
	var i := zone_of(x, z)
	if i < 0:
		return ""
	for e: Array in PLACES:
		if Vector2(x - float(e[1]), z - float(e[2])).length() < float(e[3]):
			return str(e[0])
	if i == 0:
		return "西南海湾" if x < -CITY else ("浜町沙滩" if z > 1120.0 else "海边小镇")
	if i == 5:
		return "风车岭" if x > float(RIDGE[0]) else "峠顶"
	if i == 3 and z < -1600.0:
		return "北海岸"
	return str(ZONES[i]["name"])


# ---------- 落点 ----------

## 地形高（2 米网格的格点上直接读，不插值）
func _hv(i: int, j: int) -> float:
	return (float(_hb.decode_u16((j * coast.n + i) * 2)) - 2000.0) * 0.01


## (x, z) 能不能放东西：Vector2(地面高, 离墙 / 树丛几米)；不能 = Vector2(-INF, 0)。格点对不齐 2 米的先取最近的格点看坡度
func open_at(x: float, z: float) -> Vector2:
	var no := Vector2(-INF, 0.0)
	if not outside(x, z) or absf(x) > 1980.0 or absf(z) > 1980.0:
		return no
	if _hb.is_empty():
		_hb = coast._h
	var i := clampi(int(roundf((x + coast.half) / coast.cell)), 4, coast.n - 5)
	var j := clampi(int(roundf((z + coast.half) / coast.cell)), 4, coast.n - 5)
	var h := _hv(i, j)
	if h < coast.sea + 0.5:
		return no
	if absf(_hv(i + 2, j) - h) > 1.6 or absf(_hv(i - 2, j) - h) > 1.6 or absf(_hv(i, j + 2) - h) > 1.6 or absf(_hv(i, j - 2) - h) > 1.6:
		return no
	var clear := 8.0
	if not _occ.is_empty():
		var a := (int(x + 2048.0) >> 2) + (int(z + 2048.0) >> 2) * MW
		if _occ[a] != 0:
			return no
		var round8 := _occ[a - 1] | _occ[a + 1] | _occ[a - MW] | _occ[a + MW] | _occ[a - MW - 1] | _occ[a - MW + 1] | _occ[a + MW - 1] | _occ[a + MW + 1]
		if round8 & 4:
			return no
		if round8 & 1:
			clear = 4.0
	if clear > 4.0 and (absf(_hv(i + 4, j) - h) > 3.6 or absf(_hv(i - 4, j) - h) > 3.6 or absf(_hv(i, j + 4) - h) > 3.6 or absf(_hv(i, j - 4) - h) > 3.6):
		clear = 4.0
	var g := _box_gap(x, z, h, clear)
	if g < 3.0 or coast._lid(x, z).y < 1.0e8:
		return no
	if up != null and float(up.call("solid_h", x, z, 1.0e9)) > h + 0.6:
		return no
	return Vector2(maxf(coast.bed(x, z), coast.sea), minf(clear, g))


## 离最近的房子 / 墙 / 桥墩几米（只查烘好的实心盒，不查会动的列车）；头顶压着桥面 / 站台也算 0
func _box_gap(x: float, z: float, h: float, r: float) -> float:
	var best := r
	var i0 := int(floorf((x - r + 2080.0) / 16.0))
	var i1 := int(floorf((x + r + 2080.0) / 16.0))
	var j0 := int(floorf((z - r + 2080.0) / 16.0))
	var j1 := int(floorf((z + r + 2080.0) / 16.0))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var c := j * coast._cn + i
			for q in range(coast._cs[c], coast._cs[c + 1]):
				var o := coast._ci[q] * 9
				if maxf(coast._s[o + 6], coast._s[o + 7]) < h + 0.35:
					continue
				var dx := x - coast._s[o]
				var dz := z - coast._s[o + 1]
				var u := maxf(absf(dx * coast._s[o + 2] + dz * coast._s[o + 3]) - coast._s[o + 4], 0.0)
				var v := maxf(absf(dz * coast._s[o + 2] - dx * coast._s[o + 3]) - coast._s[o + 5], 0.0)
				best = minf(best, sqrt(u * u + v * v))
	return best


## 树丛 / 公路 / 铁轨占了哪些 4 米格。海岸的数据文件在海岸建完以后会关，所以只能在挂搜打撤的时候读（那时还开着）
func _mark() -> void:
	_occ.resize(MW * MW)
	_occ.fill(0)
	for nm: String in (coast.head["inst"] as Dictionary):
		if not (nm.begins_with("clump") or nm.begins_with("fclump") or nm.begins_with("sakura") or nm == "pine" or nm == "palm" or nm == "rocks" or nm == "boat" or nm == "parasol"):
			continue
		var b := coast.block("i." + nm).to_float32_array()
		for k in range(0, b.size(), 16):
			var a := (int(b[k + 3] + 2048.0) >> 2) + (int(b[k + 11] + 2048.0) >> 2) * MW
			if a > MW and a < MW * (MW - 1):
				_occ[a] = _occ[a] | 1
	var rs := coast.roads()
	for nm: String in rs:
		_line("road." + nm, float((rs[nm] as Dictionary)["w"]) * 0.5 + 0.5, 2)
	_line("road.rail", 3.0, 4)


func _line(nm: String, hw: float, bit: int) -> void:
	if not coast.has_block(nm):
		return
	var p := coast.path(nm)
	for k in p.size() - 1:
		var a := p[k]
		var b := p[k + 1]
		var d := Vector2(b.x - a.x, b.z - a.z)
		var ln := d.length()
		if ln < 0.01 or ln > 60.0:
			continue
		var rt := Vector2(-d.y, d.x) / ln
		var n := int(ceilf(ln / 3.0))
		for s in n:
			var c := Vector2(a.x, a.z) + d * (float(s) / float(n))
			for o: float in [-hw, -hw * 0.5, 0.0, hw * 0.5, hw]:
				var q := c + rt * o
				if absf(q.x) < 2040.0 and absf(q.y) < 2040.0:
					var e := (int(q.x + 2048.0) >> 2) + (int(q.y + 2048.0) >> 2) * MW
					_occ[e] = _occ[e] | bit


## 城外所有空地，顺序固定
func cells() -> Array:
	if not _cells.is_empty():
		return _cells
	var t0 := Time.get_ticks_usec()
	_mark()
	for r: Array in RECTS:
		var z := float(r[1])
		while z < float(r[3]):
			var x := float(r[0])
			while x < float(r[2]):
				var o := open_at(x, z)
				if o.x > -INF:
					var p := Vector3(x, o.x, z)
					_cells.append([p, o.y])
					var k := Vector2i(floori(x / 96.0), floori(z / 96.0))
					if not _by.has(k):
						_by[k] = []
					(_by[k] as Array).append(_cells[-1])
				x += STEP
			z += STEP
	ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return _cells


## 点表算完以后放掉空地清单（一万多条）。宝地清单（spots）先记下来，后面路标还要用
func trim() -> void:
	spots()
	if not OS.get_cmdline_user_args().has("--wild-dump"):
		_cells.clear()
		_by.clear()


## 离 c 最近的空地：离墙 ≥ clear 米、离 off 里的点都 ≥ gap 米；r 米内没有就返回 INF
func near_cell(c: Vector2, clear: float, r := 90.0, off: Array = [], gap := 0.0) -> Vector3:
	cells()
	var best := Vector3.INF
	var bd := r * r
	for j in range(floori((c.y - r) / 96.0), floori((c.y + r) / 96.0) + 1):
		for i in range(floori((c.x - r) / 96.0), floori((c.x + r) / 96.0) + 1):
			for e: Array in _by.get(Vector2i(i, j), []):
				var p: Vector3 = e[0]
				var d := Vector2(p.x, p.z).distance_squared_to(c)
				if d >= bd or float(e[1]) < clear:
					continue
				var ok := true
				for q: Vector3 in off:
					if Vector2(p.x - q.x, p.z - q.z).length() < gap:
						ok = false
						break
				if ok:
					bd = d
					best = p
	return best


## 栈桥这种台面的高度（烘好的实心盒的顶）；没有台面 = 地面
func deck_at(c: Vector2) -> Vector3:
	var top := -1.0e9
	var k := coast._cell_of(c.x, c.y)
	if k >= 0:
		for q in range(coast._cs[k], coast._cs[k + 1]):
			var o := coast._ci[q] * 9
			var dx := c.x - coast._s[o]
			var dz := c.y - coast._s[o + 1]
			var u := dx * coast._s[o + 2] + dz * coast._s[o + 3]
			if absf(u) <= coast._s[o + 4] and absf(dz * coast._s[o + 2] - dx * coast._s[o + 3]) <= coast._s[o + 5]:
				top = maxf(top, lerpf(coast._s[o + 6], coast._s[o + 7], u / coast._s[o + 4] * 0.5 + 0.5))
	return Vector3(c.x, maxf(top, coast.height(c.x, c.y)), c.y)


## 宝地落在哪：[{id, name, sites: [[种类, 位置], …], guards: [位置, …]}]
func spots() -> Array:
	if not _spots.is_empty():
		return _spots
	var out: Array = []
	for e: Dictionary in SPOTS:
		var at: Vector2 = e["at"]
		var ss: Array = []
		var gs: Array = []
		if e.has("deck"):
			ss.append([str((e["sites"] as Array)[0]), deck_at(at)])
			gs.append(deck_at(e["deck"]))
		else:
			var used: Array = []
			for k: String in e["sites"]:
				var p := near_cell(at, 4.0, 90.0, used, 17.0)
				if p.is_finite():
					used.append(p)
					ss.append([k, p])
			for n in int(e["guard"]):
				if ss.is_empty():
					break
				var q := near_cell(Vector2((ss[0][1] as Vector3).x, (ss[0][1] as Vector3).z), 6.0, 90.0, used, 11.0)
				if q.is_finite():
					used.append(q)
					gs.append(q)
		out.append({"id": e["id"], "name": e["name"], "sites": ss, "guards": gs})
	_spots = out
	return out
