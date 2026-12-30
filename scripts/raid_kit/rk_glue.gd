extends Node
## 通用投放（2026-12-11，RK-01）· 挂载：给关卡挂上搜打撤管理器 raid_manager.gd。关卡 add_child 之后建它挂在关卡下，跟关卡一起删。
## 一张新图 = 继承本文件，覆盖 geo_path()；有特殊需要再覆盖下面几个。现在的用户：city_raid/city_raid.gd、sf_raid/sf_raid.gd。
## 关卡要有：player / cam / net / font / mobile 这几个字段和 floor_at(x, z, y)。故意不写 class_name。

const MANAGER := "res://scripts/raid_manager.gd"
const ROOM_MANAGER := "res://scripts/net_v2/room_raid.gd"      # NET-01 联机：世界照单机跑，奖励和背包听服务端
const Loot := preload("res://scripts/raid_kit/rk_loot.gd")
const Points := preload("res://scripts/raid_kit/rk_points.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var level: Node3D = null
var raid: Node = null
var geo: RefCounted = null
var spawn := Vector3.INF
var spawn_yaw := 0.0
var boss_drops := 0                 # 自检：活动首领的遗藏爆了几件
var ms_scan := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


## 【必须覆盖】几何脚本的路径（继承 rk_geo.gd 的那个）
func geo_path() -> String:
	return ""


## 【可覆盖】带这个启动开关就不挂搜打撤（只逛）
func off_flag() -> String:
	return ""


## 【可覆盖】出生点挑好了（spawn / spawn_yaw）：关卡不来问 spawn_override() 的，在这里塞给它
func on_spawn(_player: Node3D) -> void:
	pass


## 【可覆盖】建管理器之前 / 之后
func before_manager() -> void:
	pass


func after_manager() -> void:
	pass


func _ready() -> void:
	if level == null:
		level = get_parent()
	_rng.randomize()
	if off_flag() != "" and OS.get_cmdline_user_args().has(off_flag()):
		return
	var p: Node3D = level.get("player")
	if p == null or ("data" in level and level.get("data") == null):
		return
	var t0 := Time.get_ticks_usec()
	geo = (load(geo_path()) as GDScript).new(level)
	# 有离线点表的图先灌进扫描缓存，双端读同一份；没有或对不上就照旧扫描
	Points.prime(geo)
	var sps: Array = geo.call("spawn_points")
	ms_scan = float(Time.get_ticks_usec() - t0) / 1000.0
	if not sps.is_empty():
		spawn = sps[_rng.randi() % sps.size()]
		spawn.y = float(level.call("floor_at", spawn.x, spawn.z, spawn.y + 2.0)) + 0.05
		var f: Vector2 = geo.call("focus")
		spawn_yaw = atan2(spawn.x - f.x, spawn.z - f.y)      # 面朝最难的地方（CameraRig：前方 = (-sin yaw, 0, -cos yaw)）
		# NQ-01 新手任务没毕业：落在当前接头人旁边（scripts/quest/qs_ctl.gd 的 pick_spawn），不走随机出生点
		get_tree().call_group("newbie_quest", "pick_spawn", self)
		on_spawn(p)
	before_manager()
	var nt: Variant = level.get("net")
	var room: bool = Profile.is_remote() and nt is Object and is_instance_valid(nt) and (nt as Object).has_method("claim")
	raid = (load(ROOM_MANAGER if room else MANAGER) as GDScript).new()
	raid.name = "Raid"
	raid.set("geo", geo)
	raid.set("level", level)
	raid.set("player", p)
	raid.set("cam", level.get("cam"))
	raid.set("net", level.get("net"))
	raid.set("map_id", str(geo.get("map_id")))
	raid.set("font", level.get("font"))
	raid.set("mobile", level.get("mobile"))
	level.add_child(raid)
	level.set("raid", raid)
	after_manager()
	print("[raid-kit] %s 搜打撤：刷怪点 %d、搜点 %d、传送阵 %d、巢穴 %d、出生点候选 %d，用时 %.0f ms（扫空地 %.0f ms），出生在 %s（%d 级的地方）" % [
			str(geo.call("map_name")), (geo.call("camp_points") as Array).size(), (geo.call("search_points") as Array).size(),
			(geo.call("gates") as Array).size(), (geo.call("lairs") as Array).size(), sps.size(), float(Time.get_ticks_usec() - t0) / 1000.0,
			ms_scan, str(spawn), int(geo.call("level_at", spawn.x, spawn.z)) if spawn.is_finite() else 0])


func running() -> bool:
	return raid != null and is_instance_valid(raid) and bool(raid.get("running"))


## 管理器的 region（信息牌「妖兽 X 级」、天道压制、越档提示都按它）0.4 秒按主角所在的地方刷一次
func _process(dt: float) -> void:
	if not running():
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.4
	var p: Node3D = level.get("player")
	raid.set("region", int(geo.call("region_of", p.global_position)))


## 关卡的 spawn_point() 可以来问：没挂搜打撤 / 没找到候选时返回 INF
func spawn_override() -> Vector3:
	return spawn


## 活动首领倒下（关卡的首领导演调）：搜打撤进行中才爆。按关卡表 event_boss 写的地方（不写就是倒下的地方）的等级给。返回爆了几件
func boss_loot(pos: Vector3) -> int:
	if not running():
		return 0
	var b: Dictionary = (geo.get("spec") as Dictionary).get("event_boss", {})
	if raid.has_method("room_boss_down"):
		raid.call("room_boss_down", str(b.get("name", "首领")))      # 联机：遗藏由服务端发
		return 0
	boss_drops = Loot.event_boss(raid, level, pos, b.get("at", pos), str(b.get("name", "首领")), _rng)
	return boss_drops
