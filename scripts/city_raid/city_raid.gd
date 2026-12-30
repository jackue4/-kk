extends "res://scripts/raid_kit/rk_glue.gd"
## 涩谷搜打撤（2026-12-10，CR-01）· 挂载：给城市关卡挂上局内循环 raid_manager.gd。2026-12-11 RK-01 起通用部分在 scripts/raid_kit/rk_glue.gd
## （建管理器、随机出生点、0.4 秒刷一次所在等级带、Boss 遗藏 boss_loot），这里只剩涩谷特有的：
##   · 几何走 city_geo.gd（三圈：外城觉醒者 1~10 → 中城掌控者 11~20 → 内城共鸣者 21~30，表在它的 make_spec）；
##   · city_level._ready 最后建它（名字 "CityRaid"）；出生点由 city_level.spawn_point / spawn_yaw 转到这里；
##   · 有管理器时「往高空飞回主城」关掉（city_level._tick_exit 问 raid.running），只能走撤离传送阵 / 陨落离开——不然飞一下就把东西白带走；
##   · 打赢晶渊巨像（city_boss/cb_director._on_won 调 boss_loot）：Boss 倒下的地方爆一地高阶装备（件数 / 等级 / 修为按路口那里的等级自动配，见 raid_kit/rk_loot.gd）。
##     用户：「打赢 boss 也要爆大量的装备，给高价值的物品」。
## 开关：`-- --city-no-raid` 不挂（只看城 / 拍片用）。
## 自检：`res://scripts/city/city_test.tscn -- --max-lv --city-raid-test`（city_raid_test.gd）。故意不写 class_name。

const WildMarks := preload("res://scripts/city_raid/city_wild_marks.gd")      # CW-01 城外宝地的光柱
const EliteBar := preload("res://scripts/raid_kit/rk_elite_bar.gd")          # 野外精英 / 巢穴首领的顶部血条
const Creatures := preload("res://scripts/creature_model.gd")


func geo_path() -> String:
	return "res://scripts/city_raid/city_geo.gd"


func off_flag() -> String:
	return "--city-no-raid"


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
