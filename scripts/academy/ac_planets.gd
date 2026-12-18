extends "res://scripts/hub_planets.gd"
## 学院大厅头顶的几颗星球（2026-12-11）：玩法照旧（飞上去进图；2026-12-17 起不再有空间跳跃，走盖场 + 载入页），只是低处看不见——学院的天空留给蓝天 / 夜空和天际线，
## 镜头飞到 SHOW_Y 以上才露面；天空混成宇宙走 ac_daynight 的 space_k（不碰环境，环境归昼夜管）。

const SHOW_Y := 62.0


func _process(dt: float) -> void:
	super(dt)
	if visible and cam != null and not _entering:
		visible = cam.cam.global_position.y > SHOW_Y


func _jump_tick(best: int, best_d: float) -> void:
	if hub != null and best >= 0 and best_d <= JUMP_D:
		hub.set("_ret_gate", -1)      # 从天上走的：回来落在迎宾台
	super(best, best_d)


func _sky_by_height() -> void:
	var cy: float = cam.cam.global_position.y if cam != null else player.global_position.y
	var k := clampf((cy - SPACE_Y0) / (SPACE_Y1 - SPACE_Y0), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	if cam != null:
		cam.cam.far = 4000.0 if cy < 100.0 else 9000.0
	_space_k = k
	var dn: Variant = hub.get("daynight")
	if dn != null:
		(dn as Node).set("space_k", k)


func _frame_sky() -> void:
	if cam != null and hub != null and bool(hub.get("active")):
		cam.snap(cam.yaw, -0.10, CameraRig.ZOOM_DEFAULT)
