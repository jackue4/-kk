extends "res://scripts/raid_kit/rk_glue.gd"
## 涩谷搜打撤（2026-12-10，CR-01）· 挂载：给城市关卡挂上局内循环 raid_manager.gd。2026-12-11 RK-01 起通用部分在 scripts/raid_kit/rk_glue.gd
## （建管理器、随机出生点、0.4 秒刷一次所在等级带、Boss 遗藏 boss_loot），这里只剩涩谷特有的：
##   · 几何走 city_geo.gd（三圈：外城觉醒者 1~10 → 中城掌控者 11~20 → 内城共鸣者 21~30，表在它的 make_spec）；
##   · city_level._ready 最后建它（名字 "CityRaid"）；出生点由 city_level.spawn_point / spawn_yaw 转到这里；
##   · 小地图的固定底图：载入时烘整张城（楼 = 深靛按楼高提亮、路 = 浅灰蓝、三圈各带一点底色 + 圈线），city_level.map_tex() 转到这里；
##   · 有管理器时「往高空飞回主城」关掉（city_level._tick_exit 问 raid.running），只能走撤离传送阵 / 陨落离开——不然飞一下就把东西白带走；
##   · 打赢晶渊巨像（city_boss/cb_director._on_won 调 boss_loot）：Boss 倒下的地方爆一地高阶装备（件数 / 等级 / 修为按路口那里的等级自动配，见 raid_kit/rk_loot.gd）。
##     用户：「打赢 boss 也要爆大量的装备，给高价值的物品」。
## 开关：`-- --city-no-raid` 不挂（只看城 / 拍片用）。
## 自检：`res://scripts/city/city_test.tscn -- --max-lv --city-raid-test`（city_raid_test.gd）。故意不写 class_name。

const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const WildMarks := preload("res://scripts/city_raid/city_wild_marks.gd")      # CW-01 城外宝地的光柱
const EliteBar := preload("res://scripts/raid_kit/rk_elite_bar.gd")          # 野外精英 / 巢穴首领的顶部血条
const Creatures := preload("res://scripts/creature_model.gd")
const MAP_PX := 4.0                 # 底图一个像素几米
const MAP_SPAN := 1920.0            # 底图边长 = 一整格循环世界，以路口为中心
const TIER_TINT := [Color(0.55, 0.8, 0.62), Color(1.0, 0.8, 0.45), Color(1.0, 0.48, 0.62)]   # 外 / 中 / 内城（底图底色）

var _map := {}


func geo_path() -> String:
	return "res://scripts/city_raid/city_geo.gd"


func off_flag() -> String:
	return "--city-no-raid"


func before_manager() -> void:
	_bake_map()


func _exit_tree() -> void:
	Creatures.drop_pack("map_shibuya")      # 野外精英的模型在涩谷内容包里：离场放掉


func after_manager() -> void:
	if geo.get("wild") != null:
		(geo.get("wild") as RefCounted).call("trim")      # 点表都算完了，空地清单放掉
		# CW-01：城外的宝地立光柱（city_wild_marks.gd）
		var mk: Node3D = WildMarks.new()
		mk.call("setup", raid, geo)
		add_child(mk)
		# 野外精英 / 城外巢穴首领的顶部血条
		var eb: Node = EliteBar.new()
		eb.call("setup", raid, level)
		add_child(eb)
	if OS.get_cmdline_user_args().has("--city-raid-test"):
		var tn: Node = (load("res://scripts/city_raid/city_raid_test.gd") as GDScript).new()
		tn.set("cr", self)
		add_child(tn)
	if OS.get_cmdline_user_args().has("--city-wild-test") and ResourceLoader.exists("res://_tasks/city_raid/city_wild_test.gd"):
		var tw: Node = (load("res://_tasks/city_raid/city_wild_test.gd") as GDScript).new()
		tw.set("cr", self)
		add_child(tw)
	if OS.get_cmdline_user_args().has("--mob-mass-test") and ResourceLoader.exists("res://_tasks/city_raid/mob_mass_test.gd"):
		var tm: Node = (load("res://_tasks/city_raid/mob_mass_test.gd") as GDScript).new()
		tm.set("cr", self)
		add_child(tm)


## 小地图的固定底图（minimap.gd 的固定底图模式）：{tex, center, span, layer}
func map_tex(_p: Vector3) -> Dictionary:
	return _map


## 俯视图：一个像素 MAP_PX 米；楼 = 深靛按楼高提亮，路 / 空地 = 浅灰蓝（路面覆盖高的再亮一点）并按所在圈带一点底色，
## 两条圈线（中城 / 内城的边）、点表范围外压暗。直接按下标读楼号 / 地面层（整张 23 万像素，别走 bid_at 的取模）
func _bake_map() -> void:
	var data: CityData = level.get("data")
	if data == null:
		return
	var n := int(MAP_SPAN / MAP_PX)
	var buf := PackedByteArray()
	buf.resize(n * n * 3)
	var x0 := -MAP_SPAN * 0.5
	var top: PackedFloat32Array = data.b_top
	var base: PackedFloat32Array = data.b_base
	var bid: PackedByteArray = data.bid
	var gr: PackedByteArray = data.ground
	var dn: int = data.n
	var half: int = data.half
	var road := Color(0.66, 0.7, 0.78)
	var road2 := Color(0.82, 0.85, 0.9)
	var bl0 := Color(0.25, 0.27, 0.42)
	var bl1 := Color(0.5, 0.53, 0.74)
	var line_w := MAP_PX * 0.8
	var rim := CityGeo.EDGE + 40.0 if level.get("coast") == null else 1.0e9      # 接了海岸：城边不是尽头，不压暗
	var o := 0
	for j in n:
		var z := x0 + (float(j) + 0.5) * MAP_PX
		var dj := clampi(int(floorf(z)) + half, 0, dn - 1)
		for i in n:
			var x := x0 + (float(i) + 0.5) * MAP_PX
			var di := clampi(int(floorf(x)) + half, 0, dn - 1)
			var idx := dj * dn + di
			var b := bid.decode_u16(idx * 2)
			var d := sqrt(x * x + z * z)
			var t := 2 if d < CityGeo.R_IN else (1 if d < CityGeo.R_MID else 0)
			var c: Color
			if b != 0 and b < top.size():
				c = bl0.lerp(bl1, clampf((top[b] - base[b]) / 120.0, 0.0, 1.0))
			else:
				c = road.lerp(road2, float(gr[idx * 4 + 1]) / 255.0).lerp(TIER_TINT[t], 0.16)
			if absf(d - CityGeo.R_IN) < line_w:
				c = c.lerp(TIER_TINT[2], 0.85)
			elif absf(d - CityGeo.R_MID) < line_w:
				c = c.lerp(TIER_TINT[1], 0.85)
			if absf(x) > rim or absf(z) > rim:
				c = c.darkened(0.45)
			buf[o] = int(c.r * 255.0)
			buf[o + 1] = int(c.g * 255.0)
			buf[o + 2] = int(c.b * 255.0)
			o += 3
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, buf)
	var span := MAP_SPAN
	if level.get("coast") != null:
		# CO-01：城外接了海岸，底图换成整张 4096 米的海岸图，城市这一块贴在正中
		# 2026-12-16 CW-01 修：原来问 level.coast_view 要贴图，但搜打撤挂上的时候海岸还没搭好（它在后面才建），一直拿不到，出了城小地图是空的；直接从内容包读
		var ct: Texture2D = _pack_tex("textures/co_map.webp")
		var big: Image = ct.get_image() if ct != null else null
		if big != null:
			if big.is_compressed():
				big.decompress()
			big.clear_mipmaps()
			big.convert(Image.FORMAT_RGB8)
			big.blit_rect(img, Rect2i(0, 0, n, n), Vector2i((big.get_width() - n) / 2, (big.get_height() - n) / 2))
			img = big
			span = float(big.get_width()) * MAP_PX
	_map = {"tex": ImageTexture.create_from_image(img), "center": Vector2.ZERO, "span": span, "layer": "surface"}


func _pack_tex(rel: String) -> Texture2D:
	var c: Node = get_tree().root.get_node_or_null("Content")
	if c == null:
		return null
	# 正式入口进来时包已经就绪；试玩场景（city_test.tscn）没人 ensure，自己拿一份、用完归还
	var own := not bool(c.call("is_ready", "map_shibuya"))
	if own and not bool(c.call("ensure", "map_shibuya")):
		return null
	var t := c.call("load_res", "map_shibuya", rel, "Texture2D") as Texture2D
	if own:
		c.call("release", "map_shibuya")
	return t
