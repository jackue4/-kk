extends "res://scripts/raid_kit/rk_glue.gd"
## 东京铁塔搜打撤（2026-12-15，TK-RAID）· 挂载：给东京关卡（scripts/tokyo_tower/tt_level.gd）挂上局内循环 raid_manager。通用部分在 scripts/raid_kit/rk_glue.gd。
##   · 几何走 tokyo_geo.gd（三圈：港区 41~50 → 芝公园 51~60 → 塔下 61~70）；
##   · tt_level._ready 最后建它（名字 "TokyoRaid"）——从主城进图、tokyo_tower_test.tscn、tt_boss_test.tscn 三条路都有怪；
##   · 出生点：港区最远那一带随机一处，面朝铁塔；
##   · 「往高空飞回主城」在搜打撤进行中关掉（tt_level._tick_exit 问 raid.running）；
##   · 烛阴的遗藏由 tt_boss/tb_loot.gd 掷，搜打撤进行中撒进管理器的地面掉落（撤离才带得走）。
## 开关：`-- --tt-no-raid` 不挂（只逛 / 拍片）。自检：`-- --max-lv --tt-raid-test`（tokyo_raid_test.gd）。故意不写 class_name。


func geo_path() -> String:
	return "res://scripts/tokyo_raid/tokyo_geo.gd"


func off_flag() -> String:
	return "--tt-no-raid"


## tt_level.spawn_point() 返回自己的 _spawn：改那两个字段，再把脚下那块防掉落的小地板挪过来
func on_spawn(p: Node3D) -> void:
	level.set("_spawn", spawn)
	level.set("_spawn_yaw", spawn_yaw)
	p.set("ground_ref", spawn.y)
	var fl: Node3D = level.get("_floor")
	if fl != null:
		fl.global_position = spawn - Vector3(0.0, 1.0, 0.0)


func after_manager() -> void:
	if OS.get_cmdline_user_args().has("--tt-raid-test"):
		var tn: Node = (load("res://scripts/tokyo_raid/tokyo_raid_test.gd") as GDScript).new()
		tn.set("glue", self)
		add_child(tn)
