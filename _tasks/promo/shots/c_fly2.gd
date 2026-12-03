extends "res://_tasks/promo/shots/c_base.gd"
## 飞行跟拍第二轮：广场起飞后贴身追拍、草原上空擦镜而过、空中近距离追拍、广场石道贴地疾飞（地裂碎石）、云梦山近距离追拍
## （英雄档的飞行一律是金色光剑遁光，主体就是那柄光剑：机位要贴近）

var _hug := false
var _hug_flat := Vector3.FORWARD
var _hug_h := 13.0


func _process(delta: float) -> bool:
	if _hug and lv != null and player != null:
		var a: Vector3 = player.global_position + _hug_flat * 30.0
		_fly_at = Vector3(a.x, gy(a.x, a.z) + _hug_h, a.z)
	return super._process(delta)


## 贴在光剑身后的追拍机位（不带滞后：高速下滞后会把主体甩成一个点）
func chase(back: float, up: float, side0: float, side1: float, dur: float, fov := 72.0, ahead := 40.0) -> void:
	cam_fn(func(t: float) -> Dictionary:
		var v: Vector3 = player.get("velocity")
		var f := v.normalized() if v.length() > 5.0 else _fly_dir
		var r := f.cross(Vector3.UP).normalized()
		var s := lerpf(side0, side1, ease_io(t / dur))
		return {"pos": player.global_position - f * back + Vector3(0, up, 0) + r * s, "look": player.global_position + f * ahead, "fov": fov})


func run() -> void:
	set_realm(2)
	lv = await enter_level("mulan")
	ui_hide()
	var sp: Vector3 = lv.call("spawn_point")

	# ---- 1 广场石道贴地疾飞：迎面低机位倒退着拍，光剑身后一路地裂碎石 ----
	player.global_position = sp + Vector3(0.0, 0.2, 30.0)
	player.call("face_now", 0.0)
	cam.call("snap", 0.0, -0.2, 8.0)
	await settle(10.0)
	player.call("toggle_flight")
	await wait(0.8)
	player.global_position = sp + Vector3(0.0, 1.5, 40.0)
	player.set("velocity", Vector3.ZERO)
	_hug_flat = Vector3(0, 0, -1)
	_hug_h = 1.4
	_hug = true
	fly(Vector3(0, 0, -1))
	cam_fn(func(t: float) -> Dictionary:
		var s := lerpf(3.4, 2.2, ease_io(t / 3.0))
		return {"pos": player.global_position + Vector3(s, 0.9, -8.5), "look": player.global_position + Vector3(0.0, 0.5, 3.0), "fov": 62.0})
	await frames(5)
	clip("c_dun_scrape")
	await wait(3.6)
	clip_end()

	# ---- 2 草原上空：贴身追拍，树梢在脚下掠过，前方是黄枫谷的落日 ----
	set_realm(4)
	_hug_h = 13.0
	player.global_position = Vector3(10.0, gy(10.0, -30.0) + 13.0, -30.0)
	chase(7.5, 1.8, 2.6, -2.2, 5.0, 74.0)
	await wait(0.5)
	clip("c_dun_chase")
	await wait(4.2)
	clip_end()
	fly_stop()
	_hug = false

	# ---- 3 固定空中机位：光剑迎面而来，擦着镜头过去 ----
	var z0 := -40.0
	var zc := -250.0
	ghost(Vector3(10.0, gy(10.0, zc) + 70.0, zc))
	var eye := Vector3(13.5, gy(13.5, zc) + 14.0, zc)
	cam_fix(eye, Vector3(10.0, gy(10.0, z0) + 13.0, z0), 58.0)
	await settle(12.0)
	unghost()
	player.global_position = Vector3(10.0, gy(10.0, z0 + 200.0) + 13.0, z0 + 200.0)
	player.set("velocity", Vector3.ZERO)
	_hug = true
	fly(Vector3(0, 0, -1), false, true)
	var st := {"l": player.global_position}
	cam_fn(func(_t: float) -> Dictionary:
		st["l"] = (st["l"] as Vector3).lerp(player.global_position, 0.6)
		return {"pos": eye, "look": st["l"], "fov": 58.0})
	await frames(5)
	clip("c_dun_pass")
	await wait(5.0)
	clip_end()
	fly_stop()
	_hug = false

	# ---- 4 云梦山：贴身追拍穿过石峰 ----
	set_realm(3)
	var c0 := Vector2(-60.0, 640.0)
	var cy := gy(c0.x, 720.0) + 70.0
	ghost(Vector3(c0.x, cy, c0.y + 150.0))
	cam_fix(Vector3(c0.x, cy + 20.0, c0.y), Vector3(c0.x, cy, c0.y + 200.0), 60.0)
	await settle(14.0)
	await wait(2.5)
	unghost()
	player.global_position = Vector3(c0.x, cy, c0.y)
	player.set("velocity", Vector3(0, 0, 60.0))
	fly(Vector3(0.05, -0.03, 1.0).normalized())
	chase(8.0, 2.0, -3.0, 3.0, 6.0, 70.0, 60.0)
	await wait(0.8)
	clip("c_cloud_chase")
	await wait(6.0)
	clip_end()
	fly_stop()
