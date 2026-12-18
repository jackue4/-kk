extends "res://scripts/tt_boss/tb_director.gd"
## 烛阴导演的联机镜像，只留镜头、天色、断塔演出和血条。开打、脱战、胜负和复原都等快照。

const RoomBody := preload("res://scripts/net_v2/zhuyin_body.gd")
const RoomClock := preload("res://scripts/net_v2/zhuyin_clock.gd")
const Room := preload("res://scripts/net_v2/zhuyin_scene.gd")


func _ready() -> void:
	boss_script = RoomBody
	super()
	auto = false
	# 断塔的落点动画会推倒楼、炸地面，换成查不到拆楼入口的那层。
	var scene := Room.new().bind(level)
	tower.add_child(scene)
	tower.set("level", scene)
	event.free()
	event = RoomClock.new()
	event.name = "BossEvent"
	event.set("dir", self)
	add_child(event)


func _can_start() -> bool:
	return false


func hit_player(_info: Dictionary, _from: Vector3) -> int:
	return -1


func player_died() -> bool:
	return false


# 光炮烧红断口照演，真正断开只认快照。
func tower_cut_end(_dir: Vector3, _quick := false) -> void:
	pass


# 单机的天线落点会避开本机主角，联机每台机器就不一样。落点统一按塔心算，塔身碰撞才对得上服务端。
func cut_tower(dir: Vector3, quick: bool) -> void:
	tower.set("director", null)
	super.tower_cut_end(dir, quick)
	tower.set("director", self)


func _on_won() -> void:
	hole_close()
	sky_quench(Vector3.UP, 2.5)


func _arena_reset() -> void:
	pass


# 只还原塔的画面。楼和地面由服务端的破坏基线还原。
func restore() -> void:
	tower.call("reset")
	if level.has_method("dk_ember"):
		level.call("dk_ember", Color(1.0, 0.45, 0.12), 0.0)


func room_start(spot: Vector3, late: float, rising: bool) -> void:
	state = D.WAIT
	start(spot)
	if cam == null or _hd(player.global_position, spot) > wake_r + 60.0:
		_set_engaged(false)
	_st = late
	if not rising:
		for k: String in ["rise", "roar", "dive", "title", "cine_off"]:
			_fired[k] = true
		_cine_goal = 0.0
		_begin_fight()
	elif late > 1.0:
		_fired["roar"] = true
		_fired["dive"] = true      # 机位按起飞那一刻算，错过就不补


func _intro_tick(dt: float) -> void:
	super(dt)
	_intro_t0 = float(boss.get("rm_mark"))


func _begin_fight() -> void:
	var now := int(boss.get("state"))
	super()
	if now != BkBoss.S.RISE:
		boss.set("state", now)
	hud.set("_intro_done", true)


func _tick_fight(dt: float) -> void:
	if not is_instance_valid(boss):
		return
	var near := _hd(player.global_position, boss.global_position) < (flee_r if engaged else wake_r)
	var want := near and cam != null and boss.visible and not player.dead
	if want != engaged:
		_set_engaged(want)
	if engaged and bool(boss.call("alive")):
		cam.lock = _focus
		cam.duel = false
		cam.lock_pitch_free = true
		var high := float(boss.get("hover")) > 6.0 or player.global_position.y - boss.global_position.y > 20.0
		cam.lock_zoom = move_toward(cam.lock_zoom, lock_zoom_high if high else lock_zoom, 6.0 * dt)
