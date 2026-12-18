extends "res://scripts/raid_kit/rk_glue.gd"
## 旧金山搜打撤（2026-12-10 LV-90）· 挂载：在旧金山 · 金门大桥（scripts/sfgate/sf_level.gd，SF-01，不改它）上挂局内循环（raid_manager）。
## 2026-12-11 RK-01 起通用部分在 scripts/raid_kit/rk_glue.gd，这里只剩旧金山特有的：
## main._enter_level 进旧金山时，关卡 add_child 之后建它挂在关卡下（名字 "SfRaid"），跟关卡一起删；
##   · 几何走 sf_raid_geo.gd（三圈：外圈共鸣者 21~30 / 中圈超限者 31~40 / 内圈领域者 41~50，表在它的头注释）；
##   · 出生点：外圈最远那一带的候选里随机挑一个、面朝大桥。sf_level 只认自己的 _spawn / _spawn_yaw（它的 spawn_point() 就是返回它们），
##     这里直接改那两个字段，再把它脚下那块防掉落的小地板挪过来；
##   · 搜打撤进行中不许「往高空飞回主城」（东西白带走）：sf_level._tick_exit 看 _exit_sent，进行中一直顶着它、把提示藏起来；
##     局外（结算后、没开局）恢复。sf_level 以后自己加了这个判断（像 city_level 那样看 raid.running）就可以删掉 _hold_exit；
##   · 小地图底图在 geo 里烘（minimap.gd 先问 mgr.geo.map_tex）。
## 开关：`-- --sf-no-raid` 不挂（只逛）。自检：`-- --max-lv --profile-tag=sf --sf-raid-test`（sf_raid_test.gd，main.gd 的自检表进）。
## 故意不写 class_name。

var ms_map := 0.0
var _held := false
var _map_task := -1                       # 工作线程烘小地图底图（WorkerThreadPool 的任务号）
var _t0 := 0


func geo_path() -> String:
	return "res://scripts/sf_raid/sf_raid_geo.gd"


func off_flag() -> String:
	return "--sf-no-raid"


## sf_level 只认自己的 _spawn / _spawn_yaw：直接改那两个字段，再把它脚下那块防掉落的小地板挪过来
func on_spawn(p: Node3D) -> void:
	level.set("_spawn", spawn)
	level.set("_spawn_yaw", spawn_yaw)
	p.set("ground_ref", spawn.y)
	var fl: Node3D = level.get("_floor")
	if fl != null:
		fl.global_position = spawn - Vector3(0.0, 1.0, 0.0)


## 小地图底图（约 0.9 秒）放工作线程烘：只读地形数据；好了在 _process 里转成贴图，没好之前小地图是一片海色
func before_manager() -> void:
	_t0 = Time.get_ticks_usec()
	_map_task = WorkerThreadPool.add_task(Callable(geo, "bake_bytes"), false, "sf_raid map")


func _process(dt: float) -> void:
	if _map_task >= 0 and WorkerThreadPool.is_task_completed(_map_task):
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1
		geo.call("finish_map")
		ms_map = float(Time.get_ticks_usec() - _t0) / 1000.0
		print("[sf-raid] 小地图底图烘好了（工作线程，%.0f ms）" % ms_map)
	_hold_exit(running())
	super(dt)


## 关卡删掉时（回主城）底图线程还没完：等它完，别让它读到释放了的数据
func _exit_tree() -> void:
	if _map_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_map_task)
		_map_task = -1


## 搜打撤进行中顶住 sf_level 的「飞上去回主城」（见头注释），结束了放开
func _hold_exit(on: bool) -> void:
	if on:
		level.set("_exit_sent", true)
		var h: Variant = level.get("_exit_hint")
		if h is CanvasItem:
			(h as CanvasItem).visible = false
		_held = true
	elif _held:
		_held = false
		level.set("_exit_sent", false)
