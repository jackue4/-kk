extends "res://scripts/raid_kit/rk_geo.gd"
## 东京铁塔搜打撤（2026-12-15，TK-RAID）· 几何：哪里几级、刷什么、搜点 / 传送阵 / 巢穴在哪。通用的在 scripts/raid_kit/rk_geo.gd，这里只剩东京的表和楼顶点。
## 用户原话：「给京东部署怪物，资源，根据这关的等级来部署」。这关的档是领域者 ~ 规则者（首领烛阴的血量和遗藏就夹在这两档之间，见 tt_boss/tb_loot.gd），一圈一个段位：
##
##   圈      离铁塔        段位 / 等级            回报加成   掉的套装（raid_kit 按等级带自动配）
##   港区    ≥ 400 米      领域者 41~50 级        0          等级带 4
##   芝公园  240~400 米    法则者 51~60 级        +0.15      等级带 5
##   塔下    < 240 米      规则者 61~70 级        +0.35      等级带 5
##
## 取舍（我定的）：
##   · 整张图只有 1 公里见方（旧金山 5 公里多），三圈都窄，所以密度按「身边 100 米内 30 只」铺，比通用的 24 只密（用户嫌过大桥的怪稀）；
##   · 铁塔正底下的 Boss 场（半径 88 米）和贴着它那圈楼之间不放刷怪点 / 搜点 / 传送阵：留给烛阴；场边那三只宝舱在圈里最难的地方；
##   · 首都高桥底下不放（open_at 只认露天地面）；楼顶另放一批远程怪，从上往下打；
##   · 两只巢穴：增上寺大殿旁的镇寺牛魔（塔下）、东麻布擂台的霓虹机卫（芝公园圈）。随机降临的烛阴归 tt_boss 导演管。
## 故意不写 class_name：用 preload 引用。

const TtData := preload("res://scripts/tokyo_tower/tt_data.gd")

const R_IN := 240.0
const R_MID := 400.0
const R_OUT := 660.0               # 再远（西边两个角）一律 41 级
const FIELD_R := 112.0             # 离塔心这么近不放刷怪点 / 搜点（Boss 场 88 米 + 一圈余量）
const AREA := 484.0                # 点表范围：|x|、|z| 都不超过它（数据边是 512，关卡在 492 挡人）
const ROOF_N := 30                 # 楼顶刷怪点
const ROOF_H := [9.0, 48.0]
const ROOF_FLAT := 5.0             # 点周围这么远的楼顶都得一样平
const ROOF_GAP := 62.0
const MAP_PX := 4.0
## 小地图 / 信息牌上的地名：[名字, x, z, 半径]，从上往下第一个对上的算
const PLACES := [["铁塔脚下", 81.0, -1.0, 112.0], ["增上寺", 300.0, 115.0, 95.0], ["东麻布擂台", -215.0, 235.0, 62.0],
		["麻布台之丘", -300.0, -310.0, 130.0], ["王子饭店", 320.0, -40.0, 75.0], ["芝公园", 225.0, 440.0, 130.0],
		["御成门", 450.0, -120.0, 90.0], ["神谷町", 0.0, -440.0, 120.0], ["赤羽桥", 40.0, 440.0, 90.0], ["东麻布", -230.0, 240.0, 190.0]]


func make_spec() -> Dictionary:
	var tp: Vector3 = level.get("tower_pos")
	return {
		"id": "tokyo_tower", "name": "东京", "seed": 20261215, "scan": 8.0, "center": Vector2(tp.x, tp.z),
		"area": [[-AREA, -AREA, AREA + 1.0, AREA + 1.0]], "site_gap": 34.0, "urns": 3, "urn_heat": 0.8, "gates": 8, "spawns": 10,
		"event_boss": {"name": "烛阴", "at": tp},
		"lairs": [["tk_bull", Vector2(252.0, 150.0), "增上寺"], ["tk_warden", Vector2(-215.0, 235.0), "东麻布"]],
		"zones": [
			{"name": "港区", "lv": [41, 50], "r": [R_MID, R_OUT], "near_mobs": 30.0,
				"pool": [["tk_hound", 2.6], ["tk_merc", 2.4], ["tk_gunner", 1.5], ["tk_bat", 1.5]],
				"elite": [["tk_butcher", 0.6], ["tk_hound", 0.4]], "fly": "tk_bat", "fly_p": 0.15},
			{"name": "芝公园", "lv": [51, 60], "r": [R_IN, R_MID], "near_mobs": 30.0,
				"pool": [["tk_fox", 2.4], ["tk_shell", 2.0], ["tk_priest", 1.8], ["tk_wisp", 1.5]],
				"elite": [["tk_raptor", 0.6], ["tk_shell", 0.4]], "fly": "tk_wisp", "fly_p": 0.16},
			{"name": "塔下", "lv": [61, 70], "r": [FIELD_R, R_IN], "near_mobs": 30.0,
				"pool": [["tk_panther", 2.4], ["tk_lava", 1.8], ["tk_welder", 1.7], ["tk_priest", 1.0], ["tk_wisp", 1.2]],
				"elite": [["tk_hunter", 0.5], ["tk_phantom", 0.5]], "fly": "tk_wisp", "fly_p": 0.14},
		],
	}


func layer_name(p: Vector3) -> String:
	for e: Array in PLACES:
		if Vector2(p.x - float(e[1]), p.z - float(e[2])).length() < float(e[3]):
			return str(e[0])
	return super(p)


# ---------- 落点 ----------

## 露天、够平、四周没有楼 / 桥。直接问烘好的碰撞数据，不问 floor_at：拆过的楼不改点位
func open_at(x: float, z: float) -> Vector2:
	var d: TtData = level.get("data")
	var h := d.terrain(x, z)
	if d.solid_h(x, z) != -INF or h < d.sea + 1.5:
		return Vector2(-INF, 0.0)
	var clear := 8.0
	for r: float in [3.0, 6.0, 8.0]:
		for k in 8:
			var q := Vector2(x, z) + Vector2.from_angle(TAU * float(k) / 8.0) * r
			if d.solid_h(q.x, q.y) != -INF or absf(d.terrain(q.x, q.y) - h) > 2.4:
				if r < 3.5:
					return Vector2(-INF, 0.0)
				clear = 4.0 if r < 6.5 else 6.5
				return Vector2(h, clear)
	return Vector2(h, clear)


func _off_field(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(focus()) >= FIELD_R


func camp_cell(p: Vector3) -> bool:
	return _off_field(p)


func site_cell(p: Vector3) -> bool:
	return _off_field(p)


func spot_near(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Vector3:
	var d: TtData = level.get("data")
	for _i in 20:
		var q := c + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(r_min, r_max)
		if not d.in_data(q.x, q.z, 26.0) or bool(level.call("solid_at", q + Vector3.UP * 1.2)):
			continue
		var g := d.terrain(q.x, q.z)
		if absf(g - c.y) < 6.0 and floor_y(q.x, q.z, g + 1.0) - g < 0.6:
			return Vector3(q.x, g + 0.05, q.z)
	return Vector3.INF


## 楼顶刷怪点：平的、9 ~ 48 米高的楼顶，固定种子挑 ROOF_N 处。远程为主，从上往下打
func extra_camps(out: Array, takens: Array, r: RandomNumberGenerator) -> void:
	var d: TtData = level.get("data")
	var roofs := _grid(ROOF_GAP)
	var n := 0
	var tries := 0
	while n < ROOF_N and tries < 9000:
		tries += 1
		var x := roundf(r.randf_range(-AREA, AREA)) + 0.5
		var z := roundf(r.randf_range(-AREA, AREA)) + 0.5
		var top := d.solid_top(x, z)
		if top == -INF:
			continue
		var h := top - d.terrain(x, z)
		var p := Vector3(x, top + 0.05, z)
		if h < float(ROOF_H[0]) or h > float(ROOF_H[1]) or not _off_field(p) or not _far_from(p, roofs, ROOF_GAP) or not _flat_roof(d, x, z, top):
			continue
		_g_add(roofs, p)
		_g_add(takens[0], p)
		var t := zone_at(x, z)
		var far: String = ["tk_gunner", "tk_priest", "tk_welder"][t]
		var fly := str(zones[t]["fly"])
		var kinds: Array = [far, far, fly] if r.randf() < 0.75 else [fly]
		out.append({"id": "roof%d" % n, "pos": p, "kinds": kinds, "n": r.randi_range(2, 3), "elite": false, "r": 3.0, "layer": "surface"})
		n += 1


static func _flat_roof(d: TtData, x: float, z: float, top: float) -> bool:
	for rr: float in [2.5, ROOF_FLAT]:
		for k in 8:
			var q := Vector2(x, z) + Vector2.from_angle(TAU * float(k) / 8.0) * rr
			if absf(d.solid_top(q.x, q.y) - top) > 0.15 or d.slab_at(q.x, q.y).x < 1.0e8:
				return false
	return true


# ---------- 小地图底图（俯视：楼按高矮深靛、路浅灰蓝、三圈带底色 + 圈线、铁塔和首都高橙色）----------

func map_tex(_p: Vector3) -> Dictionary:
	var k := map_id + "|map"
	if not _pts_cache.has(k):
		var d: TtData = level.get("data")
		var n := int(1024.0 / MAP_PX)
		var buf := PackedByteArray()
		buf.resize(n * n * 3)
		var f := focus()
		var o := 0
		for j in n:
			var z := -512.0 + (float(j) + 0.5) * MAP_PX
			for i in n:
				var x := -512.0 + (float(i) + 0.5) * MAP_PX
				var top := d.solid_top(x, z)
				var t := zone_at(x, z)
				var c: Color
				if d.slab_at(x, z).x < 1.0e8:
					c = Color(1.0, 0.5, 0.3)
				elif top > -INF:
					c = Color(0.25, 0.27, 0.42).lerp(Color(0.5, 0.53, 0.74), clampf((top - d.terrain(x, z)) / 90.0, 0.0, 1.0))
				else:
					c = Color(0.72, 0.75, 0.84).lerp(TINTS[t], 0.2)
				var dd := Vector2(x, z).distance_to(f)
				if absf(dd - R_IN) < MAP_PX * 0.6:
					c = c.lerp(TINTS[2], 0.85)
				elif absf(dd - R_MID) < MAP_PX * 0.6:
					c = c.lerp(TINTS[1], 0.85)
				buf[o] = int(c.r * 255.0)
				buf[o + 1] = int(c.g * 255.0)
				buf[o + 2] = int(c.b * 255.0)
				o += 3
		_pts_cache[k] = {"tex": ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, buf)),
				"center": Vector2.ZERO, "span": 1024.0, "layer": "surface"}
	return _pts_cache[k]
