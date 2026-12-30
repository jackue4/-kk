extends Node3D
## 万仙斗法场入口的后台建场（2026-12-03 第三轮起）。用户：「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制」——
## 斗法场在主角逛主城的时候就由 main.brawl_prebuild 后台一帧一点地建好了，进门那一下只是一帧换场（main.brawl_swap_in）。
## 学院大厅（ac_hall.gd）建本节点、挂在 _root 下、名字 BrawlEntry（main.brawl_swap_out 按这个名字找它）；
## 进门由 ac_hall.enter_gate 管（六座超能传送门里的「brawl」那座，光幕是 ac_warp.gd）。
## 2026-12-12 老主城删了：灵泉台上空那扇宇宙之门（level_portal.gd）、「登上灵泉站定 → 光柱接引 / 飞进门心」、自己那层光幕、
## 老主城的摆门 / 回城落点（hub_entry / hub_return）一起删了；学院的子类 ac_brawl_gate.gd 只剩个空壳，也删了。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const PREBUILD_IDLE := 3.0       # 进了主城、闲着这么久才开始后台建斗法场（--pf10c-baseline 的旧路）
const PREBUILD_R := 60.0         # PF-10c（M-01）：主角离本节点（水平）这么近才开始后台建
const PREBUILD_NEAR_T := 1.0     # PF-10c：在这圈里待这么久才建（路过一下不算）

var hub: Node
var main: Node
var player: Player
var _idle := 0.0
# 总开关与单项对照需共用PF-10c 的取值。
var _pf10c_old := PerfFlags.baseline("PF-10c")      # 自检也要走真实门位，只有显式旧版对照才闲置预建


func _process(dt: float) -> void:
	_tick_prebuild(dt)


## 主角在主城里靠近本节点（PF-10c 起；旧路是闲着够久）：让 main 在后台开始建斗法场（建的过程中主角离开主城就停一停）
func _tick_prebuild(dt: float) -> void:
	if main == null or not main.has_method("brawl_prebuild"):
		return
	var cache: Node = main.get("brawl_cache")
	var in_hub := bool(hub.get("active")) and main.get("level") == null
	if cache != null and is_instance_valid(cache):
		# PF-10c（M-01）兜底：人已经不在主城、也不在斗法场里（进了别的关卡 / 试剑台，没走 main 的那几处入口）→ 放掉
		if not in_hub and main.get("level") != cache and not bool(main.get("_switching")) and main.has_method("brawl_release"):
			main.call("brawl_release")
			return
		if not bool(cache.get("built")):
			cache.set("hold", not in_hub and not bool(cache.get("rush")))
		return
	if not in_hub or bool(main.get("_switching")):
		_idle = 0.0
		return
	if not _pf10c_old:
		# PF-10c：邻门也在圈里，先判距离和最近的门再问 brawl_prebuild_ok（它第一次调就在后台读脚本和片段库，远着的时候也别读）
		var pp := player.global_position if player != null and is_instance_valid(player) else Vector3(1e9, 0.0, 0.0)
		var flat := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
		if flat > PREBUILD_R or not bool(hub.call("nearest_is_brawl", pp)):
			_idle = 0.0
			return
	if not bool(main.call("brawl_prebuild_ok")):
		_idle = 0.0
		return
	_idle += dt
	if _idle >= (PREBUILD_IDLE if _pf10c_old else PREBUILD_NEAR_T):
		main.call("brawl_prebuild")
