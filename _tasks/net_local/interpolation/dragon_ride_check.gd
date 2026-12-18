extends SceneTree
## 实际骑乘显示只吃已确认的数据。隔离场景不运行单机战斗控制器，避免离线时钟替房间推进判定。

const View := preload("res://scripts/net_v2/dragon_view.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")


class Pilot extends Player:
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED


var checks := 0
var errors := 0
var sync := Sync.new()
var view := View.new()
var pilot := Pilot.new()
var peer := Pilot.new()
var camera := CameraRig.new()
var fx := Node3D.new()


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(why)


func _initialize() -> void:
	call_deferred("_run")


func _advance() -> void:
	view.advance(fx, sync, pilot, camera, {1: peer}, 0.05)


func _cast(id: int, born: int, key: int, tick: int, ok := true) -> void:
	view.cast({"kind": Sync.Event.CAST, "id": id, "incarnation": born, "skill": Sync.DRAGON_E + key,
			"tick": tick, "ok": ok}, sync)


func _run() -> void:
	root.add_child(fx)
	Vfx.root = fx
	Vfx.lite = true
	Vfx.lights = false
	for actor: Pilot in [pilot, peer]:
		fx.add_child(actor)
		actor.visual = Node3D.new()
		actor.add_child(actor.visual)
	var actors := [{"id": 0, "incarnation": 42}, {"id": 1, "incarnation": 7}]
	check(sync.baseline({"combat": true, "recoveryId": 1, "selfEntityId": 0, "baselineTick": 10, "tickMs": 50,
			"entityCount": 2, "lastReceivedInputSeq": 1, "actors": actors},
			PackedFloat32Array([0, 0, 0, 0, 1, 3, 0, 0])), "双席基线")
	sync.control("state", {"state": "ready"})
	sync.displayed(null)
	var row := {"kind": "player", "id": 1, "incarnation": 7, "alive": true, "riding": true}
	view.models({"tick": 10, "recoveryId": 1, "rows": [row]}, sync)
	var zoom: float = camera.zoom
	_advance()
	check(view._self == null and view._live.has(1) and not peer.visual.visible and pilot.visual.visible, "旁观造型没有本人权限")
	var header := {"recoveryId": 1, "tick": 10, "hp": 100, "mp": 30, "inherit": "hualong", "awake": 10.0,
			"forced": {"active": true, "air": true, "start": 6, "x": 0.0, "y": 5.0, "z": 0.0},
			"ride": {"phase": "ready", "yaw": 0.1, "pitch": 0.3, "flame": {"kind": "m1", "tick": 9, "yaw": 0.0, "pitch": 0.2},
			"strike": {"kind": "orb", "tick": 10, "yaw": 0.0, "pitch": 0.0, "reach": 60.0}}}
	check(sync.raid_state(header), "本人状态")
	_advance()
	check(view._self == null, "未强制移动时不抢本人")
	pilot.room_forced = true
	_advance()
	check(view._self != null and not pilot.visual.visible and camera.zoom == View.CAM_D, "本人上座后收起人身")
	var mine: View.ImageState = view._self
	var other: View.ImageState = view._live[1]
	var flame := mine.fire
	var orb := mine.orb
	check(is_instance_valid(flame) and not orb.is_empty() and not is_instance_valid(other.fire) and other.orb.is_empty(), "火流与攻键只给本人")
	var travel := mine.travel
	_advance()
	check(mine.fire == flame and mine.travel < travel and not orb.get("dead", true), "重复显示不重复出手")
	_cast(0, 41, 1, 11)
	_cast(0, 42, 1, 11, false)
	_cast(1, 6, 1, 11)
	check(mine.cast_tick < 0 and other.cast_tick < 0, "错代和失败回执无效")
	_cast(0, 42, 5, 11)
	_cast(1, 7, 1, 11)
	mine.effect_step(14)
	check(mine.stage == 0 and mine.awake and not other.awake, "觉醒爪击未到判定步")
	mine.effect_step(15)
	_cast(0, 42, 5, 11)
	check(mine.stage == 1, "重复回执不重开第一段")
	mine.effect_step(30)
	other.effect_step(21)
	check(mine.stage == 4 and other.stage == 2, "跳帧追到各自末段")
	_cast(0, 42, 3, 31)
	check(is_instance_valid(mine.clone), "普通召龙实体")
	_cast(1, 7, 7, 32)
	check(other.slot == 3 and other.awake and not is_instance_valid(other.clone), "终结没有提前生成分身")
	# 间隔两个快照替换同号木偶，保留上一轮造型会把隐藏标记和攻击时序带给新角色。
	check(sync.frame({"tick": 33, "recoveryId": 1, "state": true, "events": [
			{"kind": Sync.Event.REMOVE, "id": 0}, {"kind": Sync.Event.REMOVE, "id": 1}]}, PackedFloat32Array()), "同帧移除")
	check(sync.ride == "" and sync.ride_strike.is_empty() and sync.ride_flame.is_empty(), "移除立即撤销本人控制")
	check(sync.frame({"tick": 34, "recoveryId": 1, "state": true, "actors": [{"id": 1, "incarnation": 8}]},
			PackedFloat32Array([1, 3, 0, 0])), "新生旁观者")
	row.incarnation = 8
	view.models({"tick": 34, "recoveryId": 1, "rows": [row]}, sync)
	_advance()
	check(view._self == null and pilot.visual.visible and camera.zoom == zoom, "退座归还人身和镜头")
	check(mine.fire == null and orb.get("dead") == true and mine.clone.is_queued_for_deletion(), "旧轨道和分身已释放")
	check(view._live[1] != other and other.body.is_queued_for_deletion() and not peer.visual.visible, "同槽新代替换旧造型")
	_cast(1, 7, 5, 35)
	check(view._live[1].cast_tick < 0, "旧回执不能投影到下一代")
	view.clear()
	check(view._live.is_empty() and peer.visual.visible, "切图归还旁观人身")
	camera.cam.free()
	camera.free()
	Vfx.root = null
	fx.free()
	await process_frame
	await process_frame
	print("dragon_ride_check ", checks - errors, "/", checks)
	quit(1 if errors else 0)
