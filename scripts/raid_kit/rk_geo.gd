extends RefCounted
## 通用投放（2026-12-11，RK-01）· 几何：搜打撤管理器（raid_manager / raid_camps / raid_search / minimap）问关卡「这里几级、刷什么、搜点在哪」都问这里。
## 一张新图 = 继承本文件，写一张表（make_spec），够用的话一个函数都不用再写；地方特殊的再覆盖下面标着【可覆盖】的几个。用法见 README.md。
## 现在的用户：scripts/city_raid/city_geo.gd（涩谷）、scripts/sf_raid/sf_raid_geo.gd（旧金山）。
##
## 怎么铺：把能玩的范围按 scan 米一格扫一遍空地 → 固定种子洗牌 → 隔够距离就放（所有人、每一局同一份；同一个进程只算一遍）。
## 数值全由「这里几级」决定：level_f(x, z) = 所在圈的 [低, 高] 按圈内位置取；怪的血攻 / 修为 / 装备等级 / 掉落品质都跟着走，关卡不用管。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const Rules := preload("res://scripts/raid_kit/rk_rules.gd")
const Skins := preload("res://scripts/raid_kit/rk_skins.gd")

const CAMP_CLEAR := 6.0            # 刷怪点 / 出生点离墙至少几米
const SITE_CLEAR := 3.0            # 搜点可以贴着墙脚
const GATE_CLEAR := 7.5
const LAIR_OFF := 45.0             # 巢穴首领这么近不放刷怪点
const TINTS := [Color(0.55, 0.8, 0.62), Color(1.0, 0.8, 0.45), Color(1.0, 0.48, 0.62), Color(0.72, 0.55, 1.0)]   # 小地图：外 → 内

var loop := false
var fixed := true
var own_atmo := true
var map_id := ""
var level: Node3D
var spec := {}
var zones: Array = []              # 补齐过的分圈表（Rules.fill），从外到里

static var _pts_cache := {}


func _init(lv: Node3D) -> void:
	level = lv
	spec = make_spec()
	map_id = str(spec["id"])
	zones = Rules.fill(spec)


# ====================================================================
# 【可覆盖】关卡表和地形
# ====================================================================

## 关卡表，必须给。字段见 README.md
func make_spec() -> Dictionary:
	return {}


## (x, z) 是空地的话返回 Vector2(地面高, 离墙几米)，不是返回 Vector2(-INF, 0)。
## 默认：脚下最高的东西就是地面（上头没有楼）、四周 clear 米内也是、而且不陡、高出海面
func open_at(x: float, z: float) -> Vector2:
	var h := _bare(x, z)
	if h == -INF or h < float(spec.get("sea", -INF)) + 2.0:
		return Vector2(-INF, 0.0)
	var slope := float(spec.get("slope", 2.9))
	var far := true
	for k in 8:
		var dir := Vector2.from_angle(TAU * float(k) / 8.0)
		var q := Vector2(x, z) + dir * 4.0
		var hn := _bare(q.x, q.y)
		if hn == -INF or absf(hn - h) > slope:
			return Vector2(-INF, 0.0)
		if far and _bare(x + dir.x * 8.0, z + dir.y * 8.0) == -INF:
			far = false
	return Vector2(h, 8.0 if far else 4.0)


## 露天地面的高度；上面压着楼返回 -INF
func _bare(x: float, z: float) -> float:
	var top := floor_y(x, z)
	if level.has_method("ground"):
		var g := float(level.call("ground", x, z))
		return g if top - g < 0.6 else -INF
	return top


## 这一点在第几圈（0 = 最外）。默认：以 spec.center 为圆心，各圈写 r: [近, 远]
func zone_at(x: float, z: float) -> int:
	var d := Vector2(x, z).distance_to(focus())
	for i in range(zones.size() - 1, 0, -1):
		if d < float((zones[i]["r"] as Array)[1]):
			return i
	return 0


## 在圈里的位置：0 = 这一圈最容易的地方，1 = 最难的地方。默认：离圆心越近越难
func heat_at(x: float, z: float) -> float:
	var r: Array = zones[zone_at(x, z)]["r"]
	return clampf((float(r[1]) - Vector2(x, z).distance_to(focus())) / maxf(float(r[1]) - float(r[0]), 0.1), 0.0, 1.0)


## 最难的地方在哪（圆心；出生时面朝它）
func focus() -> Vector2:
	return spec.get("center", Vector2.ZERO)


func on_land(x: float, z: float) -> bool:
	for b: Array in spec["area"]:
		if x > float(b[0]) - 60.0 and z > float(b[1]) - 60.0 and x < float(b[2]) + 60.0 and z < float(b[3]) + 60.0:
			return true
	return false


func layer_name(p: Vector3) -> String:
	return str(zones[tier_of(p)]["name"])


func floor_y(x: float, z: float, y := INF) -> float:
	return float(level.call("floor_at", x, z, y))


## c 附近 r_min ~ r_max 米找个能站的地方，找不到返回 INF
func spot_near(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Vector3:
	for _i in 16:
		var q := c + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(r_min, r_max)
		var h := _bare(q.x, q.z)
		if h > -INF and h >= float(spec.get("sea", -INF)) + 2.0 and absf(h - c.y) < 8.0:
			return Vector3(q.x, h + 0.05, q.z)
	return Vector3.INF


## 哪些空地能放刷怪点 / 搜点（洗牌之前筛）
func camp_cell(_p: Vector3) -> bool:
	return true


func site_cell(_p: Vector3) -> bool:
	return true


## 除了撒在空地上的，另外加几个刷怪点（楼顶、桥面…）。takens = 各圈的间距网格，r = 接着用的随机数
func extra_camps(_out: Array, _takens: Array, _r: RandomNumberGenerator) -> void:
	pass


## 另外加几个搜点。默认：最难的那一小块放 spec.urns 只宝舱（不写就 3 只）
func extra_sites(out: Array, cells: Array, taken: Dictionary) -> void:
	var left := int(spec.get("urns", 3))
	var hot := float(spec.get("urn_heat", 0.85))
	for p: Vector3 in cells:
		if left <= 0:
			break
		if zone_at(p.x, p.z) == zones.size() - 1 and heat_at(p.x, p.z) >= hot and _far_from(p, taken, 26.0):
			_g_add(taken, p)
			out.append(_site("urn", p))
			left -= 1


## 巢穴首领在哪：[[ex_boss 的 id, Vector2 位置, 称号], …]
func lair_spots() -> Array:
	return spec.get("lairs", [])


## 出生点候选：最外圈里等级最低的三成空地，挑 10 处隔开的
func spawn_points() -> Array:
	var k := map_id + "|spawn"
	if not _pts_cache.has(k):
		var keep := _pick_cells(func(p: Vector3) -> bool: return zone_at(p.x, p.z) == 0, CAMP_CLEAR, seed_() + 9)
		var hs: Array = keep.map(func(p: Vector3) -> float: return heat_at(p.x, p.z))
		hs.sort()
		var top: float = hs[int(float(hs.size()) * 0.3)] if not hs.is_empty() else 1.0
		keep = keep.filter(func(p: Vector3) -> bool: return heat_at(p.x, p.z) <= top)
		_pts_cache[k] = _spread_n(keep, int(spec.get("spawns", 10)))
	return (_pts_cache[k] as Array).duplicate()


## 撤离传送阵：默认外圈（有三圈的话连中圈）撒 8 座，尽量隔开
func gates() -> Array:
	var k := map_id + "|gate"
	if not _pts_cache.has(k):
		var last := maxi(zones.size() - 2, 0)
		var ps := _spread_n(_pick_cells(func(p: Vector3) -> bool: return zone_at(p.x, p.z) <= last, GATE_CLEAR, seed_() + 7), int(spec.get("gates", 8)))
		var out: Array = []
		for i in ps.size():
			out.append({"name": "%s·%s%d传送阵" % [map_name(), layer_name(ps[i]), i + 1], "pos": ps[i], "id": "g%d" % i})
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


# ====================================================================
# 这里几级（不用覆盖）
# ====================================================================

func tier_of(p: Vector3) -> int:
	return zone_at(p.x, p.z)


func level_f(x: float, z: float) -> float:
	var lv: Array = zones[zone_at(x, z)]["lv"]
	return lerpf(float(lv[0]), float(lv[1]), heat_at(x, z))


## 这一点的怪是几级
func level_at(x: float, z: float) -> int:
	var rd := Rules.place(level_f(x, z))
	return Prog.mob_level(int(rd[0]), float(rd[1]))


func region_of(p: Vector3) -> int:
	return int(Rules.place(level_f(p.x, p.z))[0])


func depth_of(_ri: int, p: Vector3) -> float:
	return float(Rules.place(level_f(p.x, p.z))[1])


func zone_k(p: Vector3) -> Dictionary:
	var z: Dictionary = zones[tier_of(p)]
	return {"hp": float(z["hp"]), "atk": float(z["atk"]), "bonus": float(z["bonus"]), "xp": float(z["xp"])}


func min_realm() -> int:
	return Prog.realm_of(int((zones[0]["lv"] as Array)[0]))


func mob_pool(p: Vector3) -> Array:
	var out: Array = []
	for e: Array in zones[tier_of(p)]["pool"]:
		out.append(Data.ex_def(str(e[0])))
	return out


# ---------- 不循环：恒等 ----------

func near(base: Vector3, _ref: Vector3) -> Vector3:
	return base


func near2(base: Vector2, _ref: Vector2) -> Vector2:
	return base


func layer_of(_p: Vector3) -> String:
	return "surface"


func gates_free() -> int:
	return int(spec.get("gates_free", 3))


func map_name() -> String:
	return str(spec["name"])


func where_name(_ri: int, p: Vector3) -> String:
	return "%s·%s" % [map_name(), layer_name(p)]


func no_cine(_p: Vector3) -> bool:
	return false


func seed_() -> int:
	return int(spec["seed"]) if spec.has("seed") else hash(map_id) & 0x3fffffff


# ---------- 搜点的样子（raid_search 来问）----------

func site_look(kind: String) -> Dictionary:
	return Skins.look(str(spec.get("skin", "city")), kind).merged((spec.get("site_look", {}) as Dictionary).get(kind, {}), true)


func site_props(kind: String, r: RandomNumberGenerator) -> Dictionary:
	return Skins.props(str(spec.get("skin", "city")), kind, r)


## 搜点每人一份（2026-12-10 用户：「改成每人独立」）：联机时谁搜都不影响别人
func site_personal() -> bool:
	return true


# ====================================================================
# 扫空地、铺点（不用覆盖）
# ====================================================================

func scan_step() -> float:
	return float(spec.get("scan", 12.0))


## [[落脚点, 离墙几米], …]，按网格顺序
func _cells() -> Array:
	var k := map_id + "|cells"
	if _pts_cache.has(k):
		return _pts_cache[k]
	var out: Array = []
	var st := scan_step()
	for b: Array in spec["area"]:
		var z := float(b[1])
		while z < float(b[3]):
			var x := float(b[0])
			while x < float(b[2]):
				var o := open_at(x, z)
				if o.x > -INF:
					out.append([Vector3(x, o.x, z), o.y])
				x += st
			z += st
	_pts_cache[k] = out
	return out


## 各圈的面积（公顷）：[[空地, 全部], …]
func zone_ha() -> Array:
	var k := map_id + "|ha"
	if not _pts_cache.has(k):
		var out: Array = []
		for i in zones.size():
			out.append([0.0, 0.0])
		var st := scan_step()
		var ha := st * st / 10000.0
		for c: Array in _cells():
			var p: Vector3 = c[0]
			out[zone_at(p.x, p.z)][0] += ha
		for b: Array in spec["area"]:
			var z := float(b[1])
			while z < float(b[3]):
				var x := float(b[0])
				while x < float(b[2]):
					out[zone_at(x, z)][1] += ha
					x += st
				z += st
		_pts_cache[k] = out
	return _pts_cache[k]


## 固定种子洗过的空地：离墙 ≥ clear 米、keep(p) 为真
func _pick_cells(keep: Callable, clear: float, sd: int) -> Array:
	var out: Array = []
	for c: Array in _cells():
		if float(c[1]) >= clear and keep.call(c[0]):
			out.append(c[0])
	var r := RandomNumberGenerator.new()
	r.seed = sd
	for i in range(out.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## 刷怪点（raid_camps 的点表模式）：{id, pos, kinds, n, elite, r, layer}
func camp_points() -> Array:
	var k := map_id + "|camp"
	if not _pts_cache.has(k):
		var gap: Array = []
		var cap: Array = []
		for i in zones.size():
			var z: Dictionary = zones[i]
			if z.has("camp_gap"):
				gap.append(float(z["camp_gap"]))
				cap.append(1 << 30)
			else:
				var ha: Array = zone_ha()[i]
				var n := Rules.camp_n(float(z["near_mobs"]), float(ha[1]), z["group"], float(z["elite_p"]))
				gap.append(Rules.camp_gap(n, float(ha[0])))
				cap.append(n)
		# 默认各圈共用一张间距网格；own_gap = 各圈只和自己圈里的比（旧金山）
		var own := bool(spec.get("own_gap", false))
		var takens: Array = []
		for i in zones.size():
			takens.append(_grid(float(gap[i])) if own or i == 0 else takens[0])
		var keep_off: Array = []
		for lr: Dictionary in lairs():
			keep_off.append(lr["pos"])
		var r := RandomNumberGenerator.new()
		r.seed = seed_() + 101
		var out: Array = []
		for c: Vector3 in _pick_cells(camp_cell, CAMP_CLEAR, seed_()):
			var t := tier_of(c)
			if int(cap[t]) <= 0 or _near_any(c, keep_off, LAIR_OFF) or not _far_from(c, takens[t], float(gap[t])):
				continue
			cap[t] = int(cap[t]) - 1
			_g_add(takens[t], c)
			out.append(_camp(c, t, r, "c%d" % out.size(), 8.0))
		extra_camps(out, takens, r)
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


## 一个刷怪点：精英点（一只精英 + 随从）/ 一窝飞的 / 普通一群。force_elite = 一定是精英点（宝地的守卫）
func _camp(c: Vector3, t: int, r: RandomNumberGenerator, id: String, rad: float, force_elite := false) -> Dictionary:
	var z: Dictionary = zones[t]
	var fly := str(z["fly"])
	var ground_pool: Array = (z["pool"] as Array).filter(func(e: Array) -> bool: return str(e[0]) != fly)
	var kinds: Array = []
	var n := 3
	var elite := false
	var u := r.randf()
	if force_elite or u < float(z["elite_p"]):
		elite = true
		if int(z["rank"]) <= 0:
			n = 2      # 新手段：精英只带一只随从
		# 随从多写几遍：raid_camps 的精英点按 kinds[k % 种数]（七成）/ 随便一种（三成）排随从，
		# 只写一两个的话随从常轮回成精英那种（只当精英的怪会被强制成精英 → 一个点两只精英）
		var mate := _pick(ground_pool, r)
		var ek: Array = z["elite"]
		kinds = [_pick(ek, r) if ek[0] is Array else str(ek[r.randi() % ek.size()]), mate, mate, mate, mate, mate, mate, mate]
	elif u < float(z["elite_p"]) + float(z["fly_p"]):
		kinds = [fly]
		n = r.randi_range(2, 3) if int(z["rank"]) <= 1 else r.randi_range(3, 4)
	else:
		var a := _pick(ground_pool, r)
		var b := _pick(ground_pool, r)
		kinds = [a, b] if b != a else [a]
		n = r.randi_range(int(z["group"][0]), int(z["group"][1]))
	return {"id": id, "pos": c, "kinds": kinds, "n": n, "elite": elite, "r": rad, "layer": "surface"}


## 搜点：{kind, ri, pos, depth}，顺序固定
func search_points() -> Array:
	var k := map_id + "|site"
	if not _pts_cache.has(k):
		var gap := float(spec.get("site_gap", 55.0))
		var cells := _pick_cells(site_cell, SITE_CLEAR, seed_() + 3)
		var out: Array = []
		var taken := _grid(gap)
		var left: Array = []
		for i in zones.size():
			left.append(int(zones[i]["site_n"]) if zones[i].has("site_n") else Rules.site_n(float(zones[i]["heat"]), float(zone_ha()[i][0])))
		var r := RandomNumberGenerator.new()
		r.seed = seed_() + 33
		for c: Vector3 in cells:
			var t := tier_of(c)
			if int(left[t]) <= 0 or not _far_from(c, taken, gap):
				continue
			_g_add(taken, c)
			out.append(_site(_pick(zones[t]["sites"], r), c))
			left[t] = int(left[t]) - 1
		extra_sites(out, cells, taken)
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


func _site(kind: String, p: Vector3) -> Dictionary:
	var ri := region_of(p)
	return {"kind": kind, "ri": ri, "pos": p, "depth": depth_of(ri, p)}


## 巢穴：lair_spots() 给的地方最近的空地
func lairs() -> Array:
	var k := map_id + "|lair"
	if not _pts_cache.has(k):
		var out: Array = []
		var spots := lair_spots()
		for i in spots.size():
			var e: Array = spots[i]
			var p := _cell_near(e[1], 300.0)
			if not p.is_finite():
				continue
			var y := floor_y(p.x, p.z, p.y + 2.0)
			var pos := Vector3(p.x, y, p.z)
			out.append({"lid": i, "id": str(e[0]), "key2": "", "name": ExMobs.boss_name(str(e[0])), "title": str(e[2]),
					"pos": pos, "pos2": pos, "arena": Rect2(p.x - 34.0, p.z - 34.0, 68.0, 68.0), "yr": Vector2(y - 8.0, y + 40.0),
					"ri": region_of(pos), "respawn": ExMobs.boss_respawn(str(e[0])), "layer": "surface",
					"field": bool(ExMobs.def(str(e[0])).get("field", false))})
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


func boss_gate_at(lair: Dictionary) -> Vector3:
	var r := RandomNumberGenerator.new()
	r.seed = hash(map_id) + 31 * int(lair["lid"]) + 4099
	var q := spot_near(lair["pos"], 8.0, 15.0, r)
	return q if q.is_finite() else (lair["pos"] as Vector3)


## 空间裂隙：挑一处刷怪点旁边 14 ~ 24 米
func rift_spot(rng: RandomNumberGenerator) -> Vector3:
	var cs := camp_points()
	if cs.is_empty():
		return level.call("spawn_point")
	var c0: Vector3 = (cs[rng.randi() % cs.size()] as Dictionary)["pos"]
	var q := spot_near(c0, 14.0, 24.0, rng)
	return q if q.is_finite() else c0


## 离 c 最近的空地（r_max 米内；找不到返回 INF）
func _cell_near(c: Vector2, r_max := 260.0) -> Vector3:
	var best := Vector3.INF
	if not c.is_finite():
		return best
	var bd := r_max
	for e: Array in _cells():
		var p: Vector3 = e[0]
		var d := Vector2(p.x, p.z).distance_to(c)
		if d < bd:
			bd = d
			best = p
	return best


# ---------- 小地图底图（关卡自己没有就用这张：空地按圈上色，别的压暗）----------

func map_tex(_p: Vector3) -> Dictionary:
	var k := map_id + "|map"
	if not _pts_cache.has(k):
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for b: Array in spec["area"]:
			lo = lo.min(Vector2(float(b[0]), float(b[1])))
			hi = hi.max(Vector2(float(b[2]), float(b[3])))
		var st := scan_step()
		var span := maxf(hi.x - lo.x, hi.y - lo.y) + st * 4.0
		var mid := (lo + hi) * 0.5
		var n := maxi(int(ceilf(span / st)), 1)
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		img.fill(Color(0.24, 0.27, 0.42))
		for c: Array in _cells():
			var p: Vector3 = c[0]
			var col := Color(0.74, 0.77, 0.85).lerp(TINTS[mini(zone_at(p.x, p.z), TINTS.size() - 1)], 0.3)
			img.set_pixel(clampi(int((p.x - mid.x + span * 0.5) / st), 0, n - 1), clampi(int((p.z - mid.y + span * 0.5) / st), 0, n - 1), col)
		_pts_cache[k] = {"tex": ImageTexture.create_from_image(img), "center": mid, "span": float(n) * st, "layer": "surface"}
	return _pts_cache[k]


func map_tex_layer(_ln: String) -> Dictionary:
	return map_tex(Vector3.ZERO)


# ---------- 小工具 ----------

## 间距查询用的网格（几千个候选 × 近千个已选点，挨个比太慢）：{"_c": 格子边长, Vector2i: [Vector3, …]}
static func _grid(cell: float) -> Dictionary:
	return {"_c": cell}


static func _g_add(g: Dictionary, p: Vector3) -> void:
	var c: float = g["_c"]
	var k := Vector2i(floori(p.x / c), floori(p.z / c))
	if not g.has(k):
		g[k] = []
	(g[k] as Array).append(p)


static func _far_from(p: Vector3, g: Dictionary, gap: float) -> bool:
	var c: float = g["_c"]
	var rr := int(ceilf(gap / c))
	var kx := floori(p.x / c)
	var kz := floori(p.z / c)
	for dz in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			var L: Variant = g.get(Vector2i(kx + dx, kz + dz))
			if L == null:
				continue
			for q: Vector3 in L:
				if Vector2(q.x - p.x, q.z - p.z).length() < gap:
					return false
	return true


static func _near_any(p: Vector3, list: Array, r: float) -> bool:
	for q: Vector3 in list:
		if Vector2(q.x - p.x, q.z - p.z).length() < r:
			return true
	return false


## 从洗过的空地里挑，互相隔 gap 米，最多 n 个
static func _spread(cells: Array, n: int, gap: float) -> Array:
	var out: Array = []
	var g := _grid(gap)
	for c: Vector3 in cells:
		if out.size() >= n:
			break
		if _far_from(c, g, gap):
			_g_add(g, c)
			out.append(c)
	return out


## 挑 n 个尽量隔开的：间距从大往小试，试到够数为止
static func _spread_n(cells: Array, n: int) -> Array:
	if cells.is_empty():
		return []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector3 in cells:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	var gap := maxf((hi - lo).length() * 0.5, 20.0)
	var out: Array = []
	while gap > 8.0:
		out = _spread(cells, n, gap)
		if out.size() >= n:
			break
		gap *= 0.85
	return out


## 按方位均分挑 n 个：每个扇区挑离扇区中线最近的那格（0 = 北（-Z），顺时针）
static func _by_sector(cells: Array, n: int, off := 0.0) -> Array:
	var out: Array = []
	for i in n:
		var want := TAU * (float(i) + off) / float(n)
		var best := Vector3.INF
		var bd := INF
		for c: Vector3 in cells:
			var da := absf(wrapf(atan2(c.x, -c.z) - want, -PI, PI))
			if da < bd:
				bd = da
				best = c
		if best.is_finite():
			out.append(best)
	return out


static func _pick(pool: Array, rng: RandomNumberGenerator) -> String:
	var tot := 0.0
	for e: Array in pool:
		tot += float(e[1])
	var x := rng.randf() * tot
	for e: Array in pool:
		x -= float(e[1])
		if x <= 0.0:
			return str(e[0])
	return str((pool.back() as Array)[0])
