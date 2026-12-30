extends "res://scripts/raid_kit/rk_geo.gd"
## 涩谷搜打撤（2026-12-10，CR-01）· 几何：管理器问「这里几级、刷什么、搜点在哪」。2026-12-11 RK-01 起通用的那一大半在 scripts/raid_kit/rk_geo.gd，
## 这里只剩涩谷的表（make_spec）和涩谷特有的：怎么认空地、楼顶刷怪点、撤离口的名字。
## 用户原话：「在涩谷这关，投放一些怪物，让玩家能在里面搜打撤」，怪按候选图里推荐的那套（定义在 ex/ex_mobs.gd 表尾）；
## 「房顶上也要布置一点怪物」→ 楼顶刷怪点；「怪物的分布有点太稀疏了……周边的街区也要有分布……作为新手来玩的关卡……越接近市中心，难度越大」→ 全城铺点 + 三圈；
## 2026-12-10 LV-90：「涩谷关卡是前三个挡位（觉醒者-共鸣者）玩家来探索的区域」→ 每圈正好一个段位：
##
##   圈      离路口      段位 / 等级                                 回报加成   掉的套装
##   外城    ≥ 600 米    觉醒者 1~10 级（四角 1 级，越往里越高）        0          突击 / 归途
##   中城    300~600 米  掌控者 11~20 级                              +0.15      突击 / 归途
##   内城    < 300 米    共鸣者 21~30 级（路口 110 米内 30 级）         +0.35      拾荒者 / 铁拳
##   （路口 = 晶渊巨像降临处，Boss 是共鸣者档，见 city_boss/cb_boss.gd 的 TIER_REALM）
##
## 取舍（我定的）：
##   · 不循环：涩谷是 1920 米一圈的循环世界（接缝在 ±960），点表全在 |x|、|z| ≤ EDGE 的方块里，离接缝 80 米开外；人飞过接缝 = 甩掉身后的怪；
##   · 点表都在空地上（楼号 0、离楼距离够、脚下就是地面），同一个进程只按第一次（楼都完好）算一遍（拆过的楼不改点位）；
##   · 精英比例 / 回报加成 / 一群几只走通用规则（rk_rules：8% / 14% / 22%、0 / 0.15 / 0.35），间距、搜点数、搜点种类是手调的；
##   · 城里没有巢穴首领：涩谷的首领是随机降临的晶渊巨像（scripts/city_boss/，导演自己管）。
##   · 2026-12-16 CW-01：城外那一圈（海边小镇、滨水步道、山脚、北山峠道、西崖、峠顶、灯塔岛）的表和落点在 city_wild.gd，接在圈表最末尾；
##     城里 880~960 米那条空带也补上。城里原来的点一个不动（先按老样子铺完城里，再接着铺外面）。`--city-coast=off` 时只有城里。
## 故意不写 class_name：用 preload 引用。

const CityData := preload("res://scripts/city/city_data.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const CeZones := preload("res://scripts/city_ext/ce_zones.gd")      # CE-01 外圈分区（默认开，`-- --city-districts=off` 关；见 scripts/city_ext/）

const DIR8: Array[Vector2] = [Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0, 1), Vector2(-0.7, 0.7), Vector2(-1, 0), Vector2(-0.7, -0.7), Vector2(0, -1), Vector2(0.7, -0.7)]      # 写死不用三角函数：格子正好压在分区边线上，sin / cos 的末位误差各平台不一样，会让联机两端的点表对不上
const Wild := preload("res://scripts/city_raid/city_wild.gd")      # CW-01 城外大世界的投放表
const McData := preload("res://scripts/city_machi/mc_data.gd")      # CU-01 新场地（cu_sites.bin）的实心盒：扫点时就要避开，不等新场地建好
const HbData := preload("res://scripts/city_harbor/hb_data.gd")    # SCN-11 晴湾 / 绿道广场 / 岛上集市的实心盒
const YARDS := {"harbor": ["hb_city.bin", 232.0], "plaza": ["hb_plaza.bin", -1.0e9], "fair": ["hb_fair.bin", -1.0e9]}      # 关卡海岸数据里的成员 → [文件, 只管 z 不小于它的地方]，范围同 co_data.solid_h
const RIM := 956.0                 # 接了海岸以后，EDGE ~ RIM 这条城边空带也铺（外城那一档）
const PROM_X := 1040.0              # 滨水步道的刷怪点只放到这条线（护岸在 1060 左右）
const RIM_SITES := 12
const SITE_LAIR_OFF := 20.0        # SCN-11：搜点别压在城外首领脚下（搜点的守卫会和首领挤在一处）
const EDGE_PAD := 9.0              # CE-01：刷怪点离分区边界至少这么远（怪最多散开 8 米）
const EDGE := 880.0                # 点表范围：|x|、|z| 都不超过它（接缝在 ±960）
const R_IN := 300.0                # 内城
const R_MID := 600.0               # 中城；再往外是外城
const CORE_R := 110.0              # 全向十字路口（Boss 降临处）
const OUTER_FADE := 1150.0         # 外城：离路口这么远（四角）怪降到 1 级
const ROOF_N := 40                 # 楼顶刷怪点：远程为主，从上往下打
const ROOF_H := [9.0, 75.0]        # 楼高范围（太矮不像楼顶，太高飞上去费劲）
const ROOF_FLAT := 6.0             # 点周围这么远的楼顶都得是平的（刷怪散布半径 ROOF_R 再留余量，别散到楼外掉下街）
const ROOF_R := 3.0
const ROOF_GAP := 75.0
const GATE_R := [650.0, 840.0]     # 撤离传送阵：外城一圈按方位均分
const SPAWN_R := [700.0, 860.0]    # 出生点候选：外城一圈


var wild: Wild = null              # 没接海岸（--city-coast=off）= 空
var _up: RefCounted = null         # CU-01 新场地的实心盒（world.up_sites；扫点比新场地建模早，这里先读进来挂上，cu_sites.gd 再复用）
var wz := 1 << 20                  # 城外的区域从圈表第几个开始


func make_spec() -> Dictionary:
	var sp := _base_spec()
	var co: Variant = level.get("coast")
	_up = _load_up()
	if co != null:
		wild = Wild.new(co)
		wild.up = _up
		sp["site_look"] = {"jar": {"name": "杂物堆"}, "grave": {"name": "保险箱"}}      # 山里 / 沙滩上也有，不叫「街角」「店铺」
		sp["gates_free"] = 5      # 传送阵从 8 座加到 14 座，同时亮的也多两座
		sp["lairs"] = Wild.LAIRS + Wild.FIELD
	if CeZones.enabled():
		# CE-01：每个分区 = 往圈表末尾加一圈（各自的等级 / 怪 / 搜点 / 间距；zone_at / heat_at 按位置认）。
		# 精英率 / 回报加成没写的会按「第几圈 ÷ 总圈数」推：先把原来三圈按三圈补齐、再加分区，不然内城的回报会跟着圈数变多往下掉
		sp["zones"] = Rules.fill(sp)
		for d: Dictionary in CeZones.DISTRICTS:
			(sp["zones"] as Array).append({"name": d["name"], "lv": d["lv"], "r": [0.0, 0.0], "pool": d["pool"], "elite": d["elite"], "elite_p": d["elite_p"],
					"fly": d["fly"], "fly_p": d["fly_p"], "camp_gap": d["camp_gap"], "site_n": d["site_n"], "sites": d["sites"], "group": d["group"],
					"bonus": 0.0 if str(d["id"]) == "shrine" else (0.08 if str(d["id"]) == "takeshita" else 0.22), "district": d["id"]})
	if wild != null:
		if not CeZones.enabled():
			sp["zones"] = Rules.fill(sp)
		wz = (sp["zones"] as Array).size()
		for d: Dictionary in Wild.ZONES:
			(sp["zones"] as Array).append(d.merged({"r": [0.0, 0.0]}))
	return sp


## 搜点仍用通用布置和同一组随机数，只换涩谷这张图的模型。保留位置、尺寸和搜完收走的标记。
func site_props(kind: String, r: RandomNumberGenerator) -> Dictionary:
	var skin := super.site_props(kind, r)
	for part: Array in skin.get("props", []):
		var key := str(part[0])
		if key in ["cprop_trash", "cprop_crate", "cprop_fridge", "cprop_medkit", "cprop_pc",
				"cprop_safe", "cprop_safe_big", "cprop_cone", "cprop_cargo"]:
			part[0] = "map_shibuya/hb_stock_" + key.trim_prefix("cprop_")
	return skin


## 圈表里属于城里的有几个（三圈 + CE-01 分区）
func city_zones() -> int:
	return mini(wz, zones.size())


static func _ce() -> bool:
	return CeZones.enabled()


func _base_spec() -> Dictionary:
	return {
		"id": "city", "name": "涩谷", "seed": 20261210, "scan": 8.0, "area": [[-EDGE, -EDGE, EDGE + 1.0, EDGE + 1.0]],
		"site_gap": 52.0, "urns": 3, "urn_heat": 1.0,
		"event_boss": {"name": "晶渊巨像", "at": Vector3.ZERO},
		# 外城近战小怪为主、少量远程；越往里远程 / 重型越多。camp_gap 原来 62 米、只铺路口 540 米内，用户嫌稀；收到 42 米后又嫌挤（12-16「可以分散点」），现在 46~50
		"zones": [
			{"name": "外城", "lv": [1, 10], "r": [R_MID, OUTER_FADE],
				"pool": [["city_crystal", 4.0], ["city_rune", 3.0], ["city_bat", 1.5], ["city_gunner", 0.6]],
				"elite": [["city_phantom", 0.65], ["city_raptor", 0.35]], "fly": "city_bat", "fly_p": 0.14,
				"camp_gap": 50.0, "site_n": 46, "sites": [["herb", 0.45], ["jar", 0.55]]},
			{"name": "中城", "lv": [11, 20], "r": [R_IN, R_MID],
				"pool": [["city_crystal", 2.5], ["city_rune", 2.5], ["city_apostle", 1.6], ["city_gunner", 1.4], ["city_bat", 1.6]],
				"elite": [["city_phantom", 0.5], ["city_raptor", 0.5]], "fly": "city_bat", "fly_p": 0.18,
				"camp_gap": 48.0, "site_n": 38, "sites": [["jar", 0.5], ["grave", 0.35], ["herb", 0.15]]},
			# 内城约八分之一是珠宝金库（读条 9 秒、破解就亮光柱招守卫）
			{"name": "内城", "lv": [21, 30], "r": [CORE_R, R_IN],
				"pool": [["city_rune", 2.0], ["city_apostle", 2.6], ["city_gunner", 2.4], ["city_crystal", 1.0], ["city_bat", 1.4]],
				"elite": [["city_phantom", 0.5], ["city_raptor", 0.5]], "fly": "city_bat", "fly_p": 0.2,
				"camp_gap": 46.0, "group": [3, 4], "site_n": 30, "sites": [["grave", 0.5], ["jar", 0.38], ["vault", 0.12]]},
		],
	}


## CE-01：分区里按分区认（圈表末尾那几圈），分区外还是原来三圈
func zone_at(x: float, z: float) -> int:
	if wild != null:
		var w := Wild.zone_of(x, z)
		if w >= 0:
			return wz + w
	if _ce() and not CeZones.away(x, z, 0.0):
		for i in CeZones.DISTRICTS.size():
			if (CeZones.DISTRICTS[i]["rect"] as Rect2).has_point(Vector2(x, z)):
				return 3 + i
	return super(x, z)


func heat_at(x: float, z: float) -> float:
	var i := zone_at(x, z)
	if i >= wz:
		return Wild.heat(i - wz, x, z)
	if i >= 3:
		return CeZones.heat(CeZones.DISTRICTS[i - 3], x, z)
	return super(x, z)


## 异象口袋里怪比外面凶：高 6 级（污染区）
func level_f(x: float, z: float) -> float:
	var lv := super(x, z)
	if _ce() and not CeZones.pocket_at(x, z).is_empty():
		lv += 6.0
	return lv


func layer_name(p: Vector3) -> String:
	if Vector2(p.x, p.z).length() < CORE_R:
		return "全向十字路口"
	if wild != null and Wild.outside(p.x, p.z):
		return Wild.place(p.x, p.z)
	return super(p)


## 管理器拿它判断「换地方了」，换了就题一次字：城里照旧整张算一层，城外按地名（走到灯塔岛、石栈桥这些地方题地名）。
## 隔 5 秒才认下一个，沿着边界飞不会一直弹
var _lay := "surface"
var _lay_ms := -100000
func layer_of(p: Vector3) -> String:
	if wild == null:
		return "surface"
	var now := Time.get_ticks_msec()
	var l := Wild.place(p.x, p.z) if Wild.outside(p.x, p.z) else "surface"
	if l != _lay and now - _lay_ms > 5000:
		_lay = l
		_lay_ms = now
	return _lay


## 能不能起破界符阵：城外的海面上不行（栈桥 / 大桥上可以）
func on_land(x: float, z: float) -> bool:
	if wild == null:
		return super(x, z)
	if absf(x) > 1960.0 or absf(z) > 1960.0:
		return false
	return not wild.coast.in_water(x, z) or floor_y(x, z) > wild.coast.sea + 1.0


func spot_near(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Vector3:
	if wild != null and Wild.outside(c.x, c.z):
		return _wild_spot(c, r_min, r_max, rng)
	var q: Vector3 = level.call("find_spawn_near", c, r_min, r_max, rng)
	if wild != null and Wild.outside(q.x, q.z) and wild.open_at(q.x, q.z).x == -INF:
		return Vector3.INF      # 站在城边往外找，落进海里 / 陡坡上了
	if r_min > 0.5 and Vector2(q.x - c.x, q.z - c.z).length() < 0.01:
		return Vector3.INF
	var sp: Vector3 = level.call("spawn_point")
	if q.is_equal_approx(sp) and c.distance_to(sp) > r_max + 1.0:
		return Vector3.INF          # find_spawn_near 找不到时退回出生点：当没找到
	return q


func _wild_spot(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Vector3:
	var deck := c.y > wild.coast.height(c.x, c.z) + 1.0      # 在栈桥这种台面上
	for _i in 28:
		var q := c + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(r_min, r_max)
		if deck:
			var t := wild.deck_at(Vector2(q.x, q.z))
			if absf(t.y - c.y) < 0.8:
				return t + Vector3(0.0, 0.05, 0.0)
			continue
		if not Wild.outside(q.x, q.z):
			# 在城边往外找又跨回了城里：进图后地面层的「离楼距离」已经被释放（compact_ground），别走 open_at，直接问楼号和落脚高
			var data: CityData = level.get("data")
			if data == null or data.bid_at(q.x, q.z) != 0 or data.bid_at(q.x + 3.0, q.z) != 0 or data.bid_at(q.x - 3.0, q.z) != 0 \
					or data.bid_at(q.x, q.z + 3.0) != 0 or data.bid_at(q.x, q.z - 3.0) != 0:
				continue
			var fy := floor_y(q.x, q.z)
			if absf(fy - c.y) < 14.0 and absf(fy - data.height(q.x, q.z)) < 1.0:
				return Vector3(q.x, fy + 0.05, q.z)
			continue
		var o := open_at(q.x, q.z)
		if o.x > -INF and absf(o.x - c.y) < 14.0:
			return Vector3(q.x, o.x + 0.05, q.z)
	return Vector3.INF


## CU-01 新场地的实心盒：world 上已经挂了就用；没有就现读 cu_sites.bin（同步、只读头和实心盒）挂上去。`--city-up=off` = 空
func _load_up() -> RefCounted:
	if OS.get_cmdline_user_args().has("--city-up=off"):
		return null
	var w: Object = level.get("world")
	if w != null and w.get("up_sites") != null:
		return w.get("up_sites")
	var data: Object = level.get("data")
	if data == null:
		return null
	var d := McData.new()
	if not d.open(str(data.get("package_dir")) + "cu_sites.bin"):
		return null
	if w != null:
		w.set("up_sites", d)
	return d


## SCN-11：脚下或头顶有晴湾、绿道广场、集市的实心盒（花坛、长椅、平台）就不放点。
## 关卡挂着这些盒子就用现成的；离线扫点表时没挂（服务端几何也还没收它们），这里单独读进来只查盒子，不动地形，两边扫出同一份点表
var _yards: Dictionary = {}


func _yard_free(p: Vector3) -> bool:
	if _yards.is_empty():
		var co: Variant = level.get("coast")
		var hung: bool = co != null and co.get("harbor") != null
		for key: String in YARDS:
			var box: RefCounted = co.get(key) if hung else null
			if co != null and not hung:
				var f := HbData.new()
				box = f if f.open(str((level.get("data") as Object).get("package_dir")) + str(YARDS[key][0])) else null
				f.close()
			_yards[key] = box
	for key: String in YARDS:
		if _yards[key] != null and p.z >= float(YARDS[key][1]) and float(_yards[key].call("solid_h", p.x, p.z, 1.0e9)) > p.y + 0.6:
			return false
	return true


## 先按老样子洗牌再剔，别的点一个不动。薄铺面（工地 8 厘米垫层这类实心盒）按盒顶落脚，点表的高度才和服务端的地面一致
func _pick_cells(keep: Callable, clear: float, sd: int) -> Array:
	var out := super._pick_cells(keep, clear, sd).filter(_yard_free)
	if _up != null:
		for i in out.size():
			var p: Vector3 = out[i]
			out[i] = Vector3(p.x, maxf(p.y, float(_up.call("solid_h", p.x, p.z, 1.0e9))), p.z)
	return out


## 空地：楼号 0、离楼 ≥ 3 米（烘好的地面层 B 通道，不一格格问楼号）、脚下就是地面（没有高架 / 瓦砾台）
func open_at(x: float, z: float) -> Vector2:
	var no := Vector2(-INF, 0.0)
	if wild != null and Wild.outside(x, z):
		return wild.open_at(x, z)
	var data: CityData = level.get("data")
	if data == null:
		return no
	var i := data._idx(x, z)
	if data.bid.decode_u16(i * 2) != 0:
		return no
	# PF-114：压缩后 RG 的下一字节已是下个像素的地类，缺表重扫仍须读取本像素的 B（米 × 32）。
	var clear := float(data.ground_clear_byte(i)) / 32.0
	if clear < SITE_CLEAR:
		return no
	# 距离场再保险一次：四个方向按这个距离问楼号
	if data.bid_at(x + clear, z) != 0 or data.bid_at(x - clear, z) != 0 or data.bid_at(x, z + clear) != 0 or data.bid_at(x, z - clear) != 0:
		return no
	# 不在楼里的格子，落脚 = 地形 / 高架 / 瓦砾里最高的（city_world.solid_h）；扫的时候楼都完好、没有瓦砾，高架底下不要
	if not (level.get("world") as CityWorld)._elev_at(x, z).is_empty():
		return no
	var mc: Variant = level.get("machi")      # MC-01：樱丘街区的房子 / 树 / 新高架底下同样不要
	if mc != null and float((mc as Object).call("solid_h", x, z, 1.0e9)) > data.height(x, z) + 0.6:
		return no
	if _up != null and float(_up.call("solid_h", x, z, 1.0e9)) > data.height(x, z) + 0.6:      # CU-01：工地 / 沙排赛场 / 桥底下同样不要
		return no
	return Vector2(data.height(x, z), clear)


static func _ring(p: Vector3, r0: float, r1: float) -> bool:
	var d := Vector2(p.x, p.z).length()
	return d >= r0 and d <= r1


## 路口正中不放刷怪点 / 搜点（Boss 降临处；中心另有三只宝舱）
func camp_cell(p: Vector3) -> bool:
	if _ce() and _straddles(p):
		return false      # CE-01：贴着分区边界的不要 —— 怪散开站位会跨到界外，等级按界外算（20 级的点里冒出 4 级的怪）
	return _ring(p, CORE_R * 0.6, EDGE * 1.5)


func site_cell(p: Vector3) -> bool:
	return _ring(p, CORE_R * 0.5, EDGE * 1.5)


func _spawn_cell(p: Vector3) -> bool:
	if not _ring(p, float(SPAWN_R[0]), float(SPAWN_R[1])):
		return false
	# CE-01：别出生在异象口袋（高 6 级）和它边上、也别出生在道玄坂（13 级起）
	return not _ce() or (CeZones.pocket_at(p.x, p.z, 40.0).is_empty() and level_f(p.x, p.z) <= 10.5)


## 出生点候选：外城一圈按方位均分 10 处
func spawn_points() -> Array:
	var k := map_id + "|spawn"
	if not _pts_cache.has(k):
		_pts_cache[k] = _by_sector(_pick_cells(_spawn_cell, CAMP_CLEAR, seed_() + 9), 10, 0.5)
	return (_pts_cache[k] as Array).duplicate()


## 撤离传送阵：外城一圈按方位均分 8 座（300 秒轮换，亮 3 座免费 + 1 座灵石阵）
func gates() -> Array:
	var k := map_id + "|gate"
	if not _pts_cache.has(k):
		var names := ["北口", "东北口", "东口", "东南口", "南口", "西南口", "西口", "西北口"]
		var out: Array = []
		var ps := _by_sector(_pick_cells(_ring.bind(float(GATE_R[0]), float(GATE_R[1])), GATE_CLEAR, seed_() + 7), names.size())
		for i in ps.size():
			var nm: String = names[i % names.size()]
			out.append({"name": "%s·%s传送阵" % [map_name(), nm], "pos": ps[i], "id": nm})
		if _ce():
			# CE-01：西北口换成神宫参道的鸟居口（撤离点放在神社前）
			var sg := Vector3(CeZones.SHRINE_GATE.x, floor_y(CeZones.SHRINE_GATE.x, CeZones.SHRINE_GATE.y), CeZones.SHRINE_GATE.y)
			for gi in out.size():
				if str((out[gi] as Dictionary)["id"]) == "西北口":
					out[gi] = {"name": "神宫参道·鸟居传送阵", "pos": sg, "id": "西北口"}
		if wild != null:
			for e: Array in Wild.GATES:
				var gp := wild.near_cell(e[2], GATE_CLEAR, 110.0)
				if gp.is_finite():
					out.append({"name": "%s传送阵" % str(e[1]), "pos": gp, "id": str(e[0])})
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


## 楼顶刷怪点：点表范围内、楼高合适、楼顶中间一块够平的楼，固定种子挑 ROOF_N 栋；
## 怪以远程为主（炮击兵 / 虚空使徒，偶尔一窝蝙蝠或符文怪），两三只、散得很近。外城的楼顶点少放远程（新手先学近战）
func extra_camps(all: Array, takens: Array, r: RandomNumberGenerator) -> void:
	var taken: Dictionary = takens[0]
	var data: CityData = level.get("data")
	var out: Array = []
	if data == null:
		return
	var cand: Array = []
	for b in range(1, data.count):
		var h := data.b_top[b] - data.b_base[b]
		if h < float(ROOF_H[0]) or h > float(ROOF_H[1]):
			continue
		var x0 := data.b_box[b * 4]
		var z0 := data.b_box[b * 4 + 1]
		var x1 := data.b_box[b * 4 + 2]
		var z1 := data.b_box[b * 4 + 3]
		if mini(x1 - x0, z1 - z0) < int(ROOF_FLAT * 2.0 + 4.0):
			continue
		var cx := float(x0 + x1) * 0.5 - float(data.half) + 0.5
		var cz := float(z0 + z1) * 0.5 - float(data.half) + 0.5
		if Vector2(cx, cz).length() < CORE_R * 0.6 or absf(cx) > EDGE or absf(cz) > EDGE:
			continue
		cand.append(Vector3(cx, float(b), cz))
	for i in range(cand.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = cand[i]
		cand[i] = cand[j]
		cand[j] = t
	var roofs := _grid(ROOF_GAP)
	for c: Vector3 in cand:
		if out.size() >= ROOF_N:
			break
		var p := _flat_roof(data, int(c.y), c.x, c.z)
		if not p.is_finite() or not _far_from(p, roofs, ROOF_GAP) or not _far_from(p, taken, 20.0):
			continue
		_g_add(roofs, p)
		var tier := tier_of(p)
		var kinds: Array
		var n := r.randi_range(2, 3)
		var u := r.randf()
		if tier == 0 and u < 0.5:
			kinds = ["city_rune", "city_crystal"]
		elif u < 0.45:
			kinds = ["city_gunner"]
		elif u < 0.75:
			kinds = ["city_apostle", "city_gunner"]
		elif u < 0.88:
			kinds = ["city_bat"]
			n = 3
		else:
			kinds = ["city_rune", "city_apostle"]
		out.append({"id": "roof%d" % out.size(), "pos": p, "kinds": kinds, "n": n, "elite": false, "r": ROOF_R, "layer": "surface", "roof": true})
	if _ce():
		for pk: Dictionary in CeZones.POCKETS:
			var pc := _pocket_spot(pk, 0.0)
			if pc.is_finite():
				var mate := "city_apostle" if r.randf() < 0.5 else "city_gunner"
				var ek := "city_phantom" if r.randf() < 0.5 else "city_raptor"
				out.append({"id": "pk_%s" % str(pk["id"]), "pos": pc, "kinds": [ek, mate, mate, mate, mate, mate, mate, mate], "n": 4, "elite": true, "r": 8.0, "layer": "surface"})
	all.append_array(out)
	if wild != null:
		_wild_camps(all, taken)


## CE-01：这一点周围 EDGE_PAD 米内是不是跨着分区 / 口袋的边界
func _straddles(p: Vector3) -> bool:
	# 绝大多数空地离分区和口袋都远，先排掉（整城几万格，逐格查 16 次布点要多花近一秒）
	if CeZones.away(p.x, p.z, EDGE_PAD) and CeZones.pocket_at(p.x, p.z, EDGE_PAD).is_empty():
		return false
	var z0 := zone_at(p.x, p.z)
	var k0 := CeZones.pocket_at(p.x, p.z).is_empty()
	for u: Vector2 in DIR8:
		var d := u * EDGE_PAD
		var z1 := zone_at(p.x + d.x, p.z + d.y)
		if (z1 != z0 and maxi(z0, z1) >= 3) or CeZones.pocket_at(p.x + d.x, p.z + d.y).is_empty() != k0:
			return true
	return false


## CE-01 异象口袋里一块空地（离墙够远）：从中心往外一圈圈找，a0 = 起始方位角
func _pocket_spot(pk: Dictionary, a0: float) -> Vector3:
	var c: Vector2 = pk["c"]
	for ring: float in [0.0, 14.0, 24.0, 34.0]:
		for k in 8:
			var a := a0 + TAU * float(k) / 8.0
			var x := c.x + cos(a) * ring
			var z := c.y + sin(a) * ring
			var o := open_at(x, z)
			if o.x > -INF and o.y >= CAMP_CLEAR:
				return Vector3(x, floor_y(x, z), z)
	return Vector3.INF


## 默认的宝舱放在最里一圈最难的地方（zones.size() - 1）；CE-01 开了以后圈表末尾多了分区圈，所以这里固定按内城（2）放，另在每个异象口袋里放一只
func extra_sites(out: Array, cells: Array, taken: Dictionary) -> void:
	var left := int(spec.get("urns", 3))
	var hot := float(spec.get("urn_heat", 0.85))
	for p: Vector3 in cells:
		if left <= 0:
			break
		if zone_at(p.x, p.z) == 2 and heat_at(p.x, p.z) >= hot and _far_from(p, taken, 26.0):
			_g_add(taken, p)
			out.append(_site("urn", p))
			left -= 1
	if _ce():
		for pk: Dictionary in CeZones.POCKETS:
			var q := _pocket_spot(pk, 0.4)
			if q.is_finite():
				_g_add(taken, q)
				out.append(_site("urn", q))
	if wild != null:
		_wild_sites(out, taken)


# ---------- CW-01 城外 ----------

## 城边 EDGE ~ RIM 那条空带 + 城外的空地，固定种子洗过
func _wild_cells(clear: float, sd: int) -> Array:
	var k := map_id + "|rim"
	if not _pts_cache.has(k):
		var rim: Array = []
		var a := EDGE + 4.0
		for b: Array in [[-RIM, -RIM, RIM, -a], [-RIM, a, RIM, RIM], [-RIM, -a, -a, a], [a, -a, RIM, a]]:
			var z := float(b[1])
			while z <= float(b[3]):
				var x := float(b[0])
				while x <= float(b[2]):
					var o := open_at(x, z)
					if o.x > -INF:
						rim.append([Vector3(x, o.x, z), o.y])
					x += 8.0
				z += 8.0
		_pts_cache[k] = rim
	var out: Array = []
	for c: Array in (_pts_cache[k] as Array) + wild.cells():
		if float(c[1]) >= clear:
			out.append(c[0])
	var r := RandomNumberGenerator.new()
	r.seed = sd
	for i in range(out.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out.filter(_yard_free)


## 先放宝地的精英守卫，再按各区域的间距撒
func _wild_camps(all: Array, taken: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_() + 501
	var off: Array = []
	for lr: Dictionary in lairs():
		off.append(lr["pos"])
	for s: Dictionary in wild.spots():
		for g: Vector3 in s["guards"]:
			var c := _camp(g, tier_of(g), r, "wg_%s" % str(s["id"]), 7.0, true)
			c["n"] = 5
			all.append(c)
			_g_add(taken, g)
	var n := 0
	for p: Vector3 in _wild_cells(CAMP_CLEAR, seed_() + 503):
		var t := tier_of(p)
		if _near_any(p, off, LAIR_OFF) or not _far_from(p, taken, float(zones[t]["camp_gap"])) or (t < wz and not camp_cell(p)):
			continue
		if t == wz + 1 and p.x > PROM_X:
			continue      # 滨水步道：离护岸太近，怪一散步就掉到海里去了
		_g_add(taken, p)
		all.append(_camp(p, t, r, "w%d" % n, 8.0))
		n += 1


func _wild_sites(out: Array, taken: Dictionary) -> void:
	for s: Dictionary in wild.spots():
		for e: Array in s["sites"]:
			_g_add(taken, e[1])
			out.append(_site(str(e[0]), e[1]))
	var r := RandomNumberGenerator.new()
	r.seed = seed_() + 505
	var left: Array = []
	for i in zones.size():
		left.append(int(zones[i]["site_n"]) if i >= wz else (RIM_SITES if i == 0 else 0))
	var gap := float(spec.get("site_gap", 52.0))
	var dens: Array = lairs().map(func(l: Dictionary) -> Vector3: return l["pos"])
	for p: Vector3 in _wild_cells(SITE_CLEAR, seed_() + 507):
		var t := tier_of(p)
		if int(left[t]) <= 0 or _near_any(p, dens, SITE_LAIR_OFF) or not _far_from(p, taken, gap * (0.75 if t == wz + 6 else 1.0)):
			continue
		_g_add(taken, p)
		out.append(_site(_pick(zones[t]["sites"], r), p))
		left[t] = int(left[t]) - 1


## 巢穴 / 找最近空地：城外的在城外找
func _cell_near(c: Vector2, r_max := 260.0) -> Vector3:
	if wild != null and Wild.outside(c.x, c.y):
		return wild.near_cell(c, CAMP_CLEAR, minf(r_max, 120.0))
	return super(c, r_max)


## 楼 b 在 (cx, cz) 附近的楼顶够不够平：中心和周围两圈 ROOF_FLAT 米内都是这栋楼、落脚高差不过 0.8 米；够平返回落脚点，否则 INF
func _flat_roof(data: CityData, b: int, cx: float, cz: float) -> Vector3:
	if data.bid_at(cx, cz) != b:
		return Vector3.INF
	var y := floor_y(cx, cz)
	if y - data.height(cx, cz) < float(ROOF_H[0]) - 1.0:
		return Vector3.INF      # 楼顶镂空 / 只剩外墙（落脚落到了街上）
	for ring: float in [ROOF_FLAT * 0.5, ROOF_FLAT]:
		for k in 8:
			var a := TAU * float(k) / 8.0
			var x := cx + cos(a) * ring
			var z := cz + sin(a) * ring
			if data.bid_at(x, z) != b or absf(floor_y(x, z) - y) > 0.8:
				return Vector3.INF
	return Vector3(cx, y, cz)
