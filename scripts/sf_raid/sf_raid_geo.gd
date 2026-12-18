extends "res://scripts/raid_kit/rk_geo.gd"
## 旧金山搜打撤（2026-12-10 LV-90）：管理器问「这里几级、刷什么、搜点在哪」。2026-12-11 RK-01 起通用的那一大半在 scripts/raid_kit/rk_geo.gd，
## 这里只剩旧金山的表（make_spec）和特有的：三圈怎么分、怎么认空地、桥面刷怪点、地标旁的宝舱、底图。关卡本体是 scripts/sfgate/sf_level.gd（SF-01，不改它），
## 地形 / 楼 / 桥都从它的 data（SfData）读。
## 用户原话：「旧金山这个关卡是（共鸣者-领域者）来玩的关卡……结合这个区域的特性去投放对应数值的怪物跟装备」——三圈，一圈一个段位：
##
##   圈    地方                                   离南锚碇（大桥南端）   段位 / 等级            等级带 ri        回报加成   掉的套装
##   外圈  南边的城市街区（里士满方格路网）、东边码头区   ≥ 1700 米            共鸣者 21~30（越远越低）  1（21~30）       0          拾荒者 / 铁拳
##   中圈  普雷西迪奥林地 / 旧营房、克里西场             650 ~ 1700 米        超限者 31~40（越近越高）  2（31~40）       +0.15      刃舞 / 咏唱
##   内圈  Fort Point 炮台要塞一带、金门大桥桥面、       < 650 米 / 桥 / 北岸  领域者 41~50             3（41~50）       +0.35      壁垒 / 共生
##         北岸马林岬（斯宾塞炮台 / 观景台 / 最高点 50 级）
##
## 怪（ex/ex_mobs.gd 表尾 sf_*，模型都是现成的）：外圈 雾港猎犬 / 街区佣兵 / 港口炮击机 / 雾翼蝠，精英 雾隐灵狐；
##   中圈 林影豹 / 营地钳击机 / 雾灵 / 港口炮击机，精英 铁穹猎杀者；内圈 海雾晶像 / 礁岩晶蝎 / 桥梁焊修机 / 雾灵，精英 寒雾巨卫。
## 巢穴首领两只：雷鞭要塞卫（古堡炮台，Fort Point 旁，站桩远程）、雾海巨像（斯宾塞炮台，北岸，近战冲撞）。
## 取舍（我定的）：
##   · 不循环；点表只铺在「能玩的地方」：南岸 2 米精度的城区数据（x -790 ~ 2640、z -460 ~ 2960）、北岸马林岬靠桥那一片、大桥桥面；
##     在陆地上（地形高出海面 2 米）、不在楼里、四周 4 米没有楼、脚下够平；固定种子挑，同一个进程只算一遍（楼不会塌，点位不变）；
##   · 出生点在外圈最远那一带（离南锚碇 2560 ~ 3300 米，21~25 级），面朝大桥；撤离传送阵南岸撒 8 座（互相隔 600 米以上）+ 北岸 1 座；
##   · 怪的数值不另乘倍率（hp / atk ×1），只靠等级 + 段位档拉开。
## 故意不写 class_name：用 preload 引用。

const SfData := preload("res://scripts/sfgate/sf_data.gd")      # 只读（SF-01 的数据层）
const SfDeck := preload("res://scripts/sf_raid/sf_raid_deck.gd")  # 2026-12-14 DK-01：桥面的怪 / 搜点按战损段落编排

const A_S := Vector2(-82.5, -75.6)        # 南锚碇（大桥南端，meta.bridge.anchor_s）
const A_N := Vector2(-274.5, -2032.4)     # 北锚碇
const R_IN := 650.0                       # 内圈（领域者）
const R_MID := 1700.0                     # 中圈（超限者）；再往外是外圈（共鸣者）
const R_FAR := 3300.0                     # 外圈：离南锚碇这么远降到 21 级
const BRIDGE_Z := -300.0                  # 比它更北（z 更小）、比 MARIN_Z 南 = 桥面 / 海峡
const MARIN_Z := -1900.0                  # 比它更北 = 北岸马林岬
const MARIN_R := 1000.0                   # 北岸离北锚碇这么远 = 50 级
## 南岸 / 北岸能玩的范围（x0, z0, x1, z1）
const SOUTH := [-790.0, -460.0, 2640.0, 2960.0]
const NORTH := [-1600.0, -2790.0, 200.0, -1900.0]
const SCAN := 16.0                        # 扫空地的网格步长（米）：刷怪点 / 搜点都隔 58 米以上，16 米一格够挑；12 米时进图要多 0.5 秒
const LAND_H := 2.0                       # 地形高出海面这么多才算陆地
const CLEAR := 4.0                        # 四周这么远没有楼
const SLOPE := 2.9                        # 4 米外（CLEAR）高差超过它 = 太陡（崖边 / 坡），约 36°
const DECK_STEP := 110.0                  # 桥面刷怪点的间隔（沿桥）
const URN_AT := ["Fort Point", "Battery Spencer", "Vista Point", "Warming Hut"]      # 地标旁另放星链宝舱
const GATE_N := 8
const GATE_GAP := 600.0
const GATE_D := [900.0, 3200.0]
const SPAWN_N := 10
const SPAWN_D := [2560.0, 3300.0]          # 离南锚碇这么远 = 21~25 级
const SPAWN_GAP := 260.0
const MAP_PX := 8.0                       # 小地图底图一个像素几米
const MAP_CENTER := Vector2(396.0, 84.0)
const MAP_SPAN := 5800.0                  # 底图边长（南北 5.8 公里：北岸最高点到南边街区）

var data: SfData
var deck: SfDeck                          # 桥面投放（没有战损布景时 ok() = false，走老的每 110 米随机编组）
var _map := {}
var _map_bytes := PackedByteArray()       # 工作线程烘好的底图像素（sf_raid 等线程结束后 finish_map 转贴图）
var _map_n := 0


func _init(lv: Node3D) -> void:
	super(lv)
	data = lv.get("data")
	deck = SfDeck.new(lv)


func make_spec() -> Dictionary:
	return {
		"id": "sfgate", "name": "旧金山", "seed": 20261210, "scan": SCAN, "area": [SOUTH, NORTH], "center": A_S,
		"site_gap": 60.0, "own_gap": true,
		"site_look": {"grave": {"name": "营房保险箱"}, "vault": {"name": "要塞军械库", "verb": "破解军械库…别挨打"}},
		"zones": [
			{"name": "外圈", "lv": [21, 30], "pool": [["sf_hound", 3.0], ["sf_merc", 2.5], ["sf_gunner", 1.2], ["sf_bat", 1.6]],
				"elite": ["sf_fox"], "fly": "sf_bat", "fly_p": 0.14,
				"camp_gap": 72.0, "site_n": 70, "sites": [["jar", 0.55], ["herb", 0.45]]},
			{"name": "中圈", "lv": [31, 40], "pool": [["sf_panther", 2.8], ["sf_claw", 2.4], ["sf_gunner", 1.6], ["sf_wisp", 1.6], ["sf_hound", 1.0]],
				"elite": ["sf_hunter", "sf_fox"], "fly": "sf_wisp", "fly_p": 0.1,
				"camp_gap": 72.0, "site_n": 55, "sites": [["jar", 0.45], ["grave", 0.35], ["herb", 0.2]]},
			{"name": "内圈", "lv": [41, 50], "pool": [["sf_golem", 2.0], ["sf_scorp", 2.6], ["sf_welder", 2.0], ["sf_wisp", 1.8], ["sf_claw", 1.0]],
				"elite": ["sf_giant", "sf_hunter"], "fly": "sf_wisp", "fly_p": 0.1,
				"camp_gap": 58.0, "site_n": 45, "sites": [["grave", 0.45], ["jar", 0.35], ["vault", 0.2]]},
		],
	}


func on_land(x: float, z: float) -> bool:
	return data != null and x > data.lo.x and z > data.lo.y and x < data.hi.x and z < data.hi.y


# ---------- 三圈 ----------

## 0 外圈 / 1 中圈 / 2 内圈（Fort Point 一带、桥面、北岸）
func zone_at(x: float, z: float) -> int:
	if z < BRIDGE_Z:
		return 2
	var d := Vector2(x, z).distance_to(A_S)
	return 2 if d < R_IN else (1 if d < R_MID else 0)


## 圈内 0 → 这一圈最低级，1 → 最高级：
##   外圈 21（离南锚碇 3300 米以外）→ 30（1700 米）；中圈 31（1700）→ 40（650）；
##   内圈 南岸 41（650）→ 45（锚碇）、桥面 45（南端）→ 48（北端）、北岸 48（北锚碇）→ 50（离北锚碇 1000 米：斯宾塞炮台 49、最高点 50）
func heat_at(x: float, z: float) -> float:
	var q := Vector2(x, z)
	if z < MARIN_Z:
		return 0.8 + 0.2 * clampf(q.distance_to(A_N) / MARIN_R, 0.0, 1.0)
	if z < BRIDGE_Z:
		var ax := A_N - A_S
		var t := clampf((q - A_S).dot(ax) / ax.length_squared(), 0.0, 1.0)
		return 0.45 + 0.35 * t
	var d := q.distance_to(A_S)
	if d < R_IN:
		return 0.45 * (1.0 - d / R_IN)
	if d < R_MID:
		return (R_MID - d) / (R_MID - R_IN)
	return clampf((R_FAR - d) / (R_FAR - R_MID), 0.0, 1.0)


func layer_name(p: Vector3) -> String:
	if p.z < MARIN_Z:
		return "马林岬"
	if p.z < BRIDGE_Z:
		return "金门大桥"
	var t := tier_of(p)
	if t == 2:
		return "炮台要塞"
	if t == 1:
		return "克里西场" if p.x > 700.0 else "普雷西迪奥"
	return "码头区" if p.x > 1500.0 else "南区街巷"


# ---------- 落点 ----------

func spot_near(c: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator) -> Vector3:
	var dq: Variant = deck.spot_near(c, r_min, r_max, rng) if deck.ok() else null      # 桥面上：按桥面坐标找（陆地的找法在桥上全落空）
	if dq is Vector3:
		return dq
	for _i in 16:
		var q := c + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(r_min, r_max)
		if _open(q.x, q.z, 1.5):
			return Vector3(q.x, floor_y(q.x, q.z, c.y + 2.0) + 0.05, q.z)
	return Vector3.INF


## 陆地、不在楼里、四周 clear 米没有楼
func _open(x: float, z: float, clear: float) -> bool:
	if data.terrain(x, z) < data.sea + LAND_H:
		return false
	if data.solid_h(x, z) != -INF:
		return false
	for o: Vector2 in [Vector2(clear, 0.0), Vector2(-clear, 0.0), Vector2(0.0, clear), Vector2(0.0, -clear)]:
		if data.solid_h(x + o.x, z + o.y) != -INF or data.terrain(x + o.x, z + o.y) < data.sea + LAND_H:
			return false
	return true


## 扫空地用的合并检查（四邻的地形同时管「是陆地」和「够平」，少取一半样）：
func open_at(x: float, z: float) -> Vector2:
	var h := data.terrain(x, z)
	var sea_ok := data.sea + LAND_H
	if h < sea_ok or data.solid_h(x, z) != -INF:
		return Vector2(-INF, 0.0)
	for o: Vector2 in [Vector2(CLEAR, 0.0), Vector2(-CLEAR, 0.0), Vector2(0.0, CLEAR), Vector2(0.0, -CLEAR)]:
		var hn := data.terrain(x + o.x, z + o.y)
		if hn < sea_ok or absf(hn - h) > SLOPE or data.solid_h(x + o.x, z + o.y) != -INF:
			return Vector2(-INF, 0.0)
	return Vector2(h, 8.0)


# ---------- 点表 ----------

func _landmark(nm: String) -> Vector2:
	var lm: Dictionary = data.meta.get("landmarks", {})
	var a: Variant = lm.get(nm)
	return Vector2(float(a[0]), float(a[1])) if a is Array else Vector2.INF


## 出生点候选（外圈最远那一带，sf_raid 进图时随机挑一个）
func spawn_points() -> Array:
	var k := map_id + "|spawn"
	if not _pts_cache.has(k):
		var cells := _pick_cells(func(p: Vector3) -> bool:
			var d := Vector2(p.x, p.z).distance_to(A_S)
			return p.z > BRIDGE_Z and d >= float(SPAWN_D[0]) and d <= float(SPAWN_D[1]), CAMP_CLEAR, seed_() + 9)
		_pts_cache[k] = _spread(cells, SPAWN_N, SPAWN_GAP)
	return (_pts_cache[k] as Array).duplicate()


## 撤离传送阵：南岸 GATE_N 座（外圈 / 中圈，互相隔 GATE_GAP）+ 北岸观景台旁 1 座
func gates() -> Array:
	var k := map_id + "|gate"
	if not _pts_cache.has(k):
		var out: Array = []
		var cells := _pick_cells(func(p: Vector3) -> bool:
			var d := Vector2(p.x, p.z).distance_to(A_S)
			return p.z > BRIDGE_Z and d >= float(GATE_D[0]) and d <= float(GATE_D[1]), GATE_CLEAR, seed_() + 7)
		var ps := _spread(cells, GATE_N, GATE_GAP)
		for i in ps.size():
			var p: Vector3 = ps[i]
			var nm := "%s%d" % [layer_name(p), i + 1]
			out.append({"name": "%s·%s传送阵" % [map_name(), nm], "pos": p, "id": "g%d" % i})
		var vp := _cell_near(_landmark("Vista Point"), 400.0)
		if vp.is_finite():
			out.append({"name": "%s·马林岬传送阵" % map_name(), "pos": vp, "id": "gn"})
		_pts_cache[k] = out
	return (_pts_cache[k] as Array).duplicate(true)


## 巢穴：古堡炮台（Fort Point 旁，雷鞭要塞卫）、斯宾塞炮台（北岸，雾海巨像）
func lair_spots() -> Array:
	return [["sf_warden", _landmark("Fort Point"), "古堡炮台"], ["sf_colossus", _landmark("Battery Spencer"), "斯宾塞炮台"]]


## 桥上的搜点守卫 / 闲怪：内圈地面怪（不刷海雾里的飞怪）
func mob_pool(p: Vector3) -> Array:
	if deck.ok() and deck.on_deck(p):
		return deck.pool()
	return super(p)


## 桥面：有战损布景时按段落编排（sf_raid_deck.gd 的 ARENAS / EXTRA）；没有时沿桥每 DECK_STEP 米一处随机编组（桥上散得窄，r 4 米，别把怪刷到海里）
func extra_camps(out: Array, _takens: Array, r: RandomNumberGenerator) -> void:
	if deck.ok():
		deck.add_camps(out, func(pos: Vector3, id: String) -> Dictionary: return _camp(pos, 2, r, id, 4.0))
		return
	var deck: Array = (data.meta.get("bridge", {}) as Dictionary).get("deck", [])
	var acc := 0.0
	var prev := Vector2.INF
	for e: Array in deck:
		var q := Vector2(float(e[0]), float(e[1]))
		if prev.is_finite():
			acc += q.distance_to(prev)
		prev = q
		if q.y > BRIDGE_Z + 40.0 or q.y < MARIN_Z + 60.0 or acc < DECK_STEP:
			continue
		acc = 0.0
		var pos := Vector3(q.x, floor_y(q.x, q.y, float(e[2]) + 4.0), q.y)
		out.append(_camp(pos, 2, r, "deck%d" % out.size(), 4.0))


## 地标旁另放星链宝舱；桥面按段落放（sf_raid_deck.gd 的 SITES）
func extra_sites(out: Array, _cells_: Array, taken: Dictionary) -> void:
	if deck.ok():
		deck.add_sites(out, _site, taken, func(g: Dictionary, p: Vector3) -> void: _g_add(g, p))
	for nm: String in URN_AT:
		var p := _cell_near(_landmark(nm), 300.0)
		if p.is_finite() and _far_from(p, taken, 20.0):
			_g_add(taken, p)
			out.append(_site("urn", p))


# ---------- 小地图底图（minimap.gd 先问 geo.map_tex，再问关卡） ----------

## 底图还没烘好（工作线程在烘）时给一张 1 像素的海色图，minimap.gd 换贴图时会跟着换
func map_tex(_p: Vector3) -> Dictionary:
	if _map.is_empty():
		var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
		img.fill(Color(0.2, 0.42, 0.72))
		return {"tex": ImageTexture.create_from_image(img), "center": MAP_CENTER, "span": MAP_SPAN, "layer": "surface"}
	return _map


func map_tex_layer(_ln: String) -> Dictionary:
	return map_tex(Vector3.ZERO)


## 主线程一口气烘完（自检 / 量时用）。返回毫秒
func bake_map() -> float:
	var ms := bake_bytes()
	finish_map()
	return ms


## 工作线程烘完的像素转成贴图（主线程调）
func finish_map() -> void:
	if _map_n > 0 and _map.is_empty():
		var img := Image.create_from_data(_map_n, _map_n, false, Image.FORMAT_RGB8, _map_bytes)
		_map = {"tex": ImageTexture.create_from_image(img), "center": MAP_CENTER, "span": MAP_SPAN, "layer": "surface"}
		_map_bytes = PackedByteArray()


## 俯视图像素（只读 SfData 的地形 / 楼 / 桥，不碰节点，可以放工作线程）：一个像素 MAP_PX 米。海 = 深蓝，陆地按高度（低处草绿 → 高处浅黄），
## 楼 = 深靛，桥面 = 国际橘，两条圈线（中圈 / 内圈的边，以南锚碇为心），能玩的范围外压暗。返回毫秒
func bake_bytes() -> float:
	var t0 := Time.get_ticks_usec()
	var n := int(MAP_SPAN / MAP_PX)
	var buf := PackedByteArray()
	buf.resize(n * n * 3)
	var x0 := MAP_CENTER.x - MAP_SPAN * 0.5
	var z0 := MAP_CENTER.y - MAP_SPAN * 0.5
	var sea_c := Color(0.2, 0.42, 0.72)
	var lo_c := Color(0.5, 0.7, 0.46)
	var hi_c := Color(0.86, 0.84, 0.62)
	var ring_in := Color(1.0, 0.48, 0.62)
	var ring_mid := Color(1.0, 0.8, 0.45)
	var lw := MAP_PX * 0.9
	for j in n:
		var z := z0 + (float(j) + 0.5) * MAP_PX
		for i in n:
			var x := x0 + (float(i) + 0.5) * MAP_PX
			var h: float = data.terrain(x, z)
			var c: Color
			if h < data.sea + 0.6:
				c = sea_c
			else:
				c = lo_c.lerp(hi_c, clampf(h / 220.0, 0.0, 1.0))
				var d := Vector2(x, z).distance_to(A_S)
				if z > BRIDGE_Z:
					if absf(d - R_IN) < lw:
						c = c.lerp(ring_in, 0.85)
					elif absf(d - R_MID) < lw:
						c = c.lerp(ring_mid, 0.85)
			var inside := (x > float(SOUTH[0]) and x < float(SOUTH[2]) and z > float(SOUTH[1]) and z < float(SOUTH[3])) \
					or (x > float(NORTH[0]) and x < float(NORTH[2]) and z > float(NORTH[1]) and z < float(NORTH[3]))
			if not inside and h >= data.sea + 0.6:
				c = c.darkened(0.35)
			var o := (j * n + i) * 3
			buf[o] = int(c.r * 255.0)
			buf[o + 1] = int(c.g * 255.0)
			buf[o + 2] = int(c.b * 255.0)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, buf)      # 下面画楼 / 桥用 set_pixel（Image 不是节点，线程里能用）
	# 楼：meta 里的每栋按外接框画深靛（楼不大，外接框够用）
	var bl0 := Color(0.25, 0.27, 0.42)
	for b: Dictionary in data.meta.get("buildings", []):
		var hw := maxf(float(b.get("w", 8.0)), float(b.get("d", 8.0))) * 0.5
		var bx := float(b.get("x", 0.0))
		var bz := float(b.get("z", 0.0))
		var i0 := int((bx - hw - x0) / MAP_PX)
		var i1 := int((bx + hw - x0) / MAP_PX)
		var j0 := int((bz - hw - z0) / MAP_PX)
		var j1 := int((bz + hw - z0) / MAP_PX)
		for jj in range(maxi(j0, 0), mini(j1, n - 1) + 1):
			for ii in range(maxi(i0, 0), mini(i1, n - 1) + 1):
				img.set_pixel(ii, jj, bl0)
	# 桥面
	var deck: Array = (data.meta.get("bridge", {}) as Dictionary).get("deck", [])
	var orange := Color(1.0, 0.45, 0.18)
	for e: Array in deck:
		var ii2 := int((float(e[0]) - x0) / MAP_PX)
		var jj2 := int((float(e[1]) - z0) / MAP_PX)
		for dj in range(-2, 3):
			for di in range(-2, 3):
				if ii2 + di >= 0 and ii2 + di < n and jj2 + dj >= 0 and jj2 + dj < n:
					img.set_pixel(ii2 + di, jj2 + dj, orange)
	_map_bytes = img.get_data()
	_map_n = n
	return float(Time.get_ticks_usec() - t0) / 1000.0
