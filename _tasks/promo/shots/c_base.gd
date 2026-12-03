extends "res://_tasks/promo/promo_base.gd"
## 探索线镜头的公共部分（不是镜头，别直接录）：飞行控制、等地形载完、把主角当「加载中心」拖着走的航拍。

var lv: Node = null             # 当前关卡
var _fly_on := false
var _fly_dir := Vector3.FORWARD
var _fly_at: Variant = null     # 朝一个点飞（Vector3）时每帧重算方向
var _dolly := Callable()        # 航拍时每帧把（藏起来的）主角摆到哪：func(t) -> Vector3
var _dolly_t := 0.0


func _process(delta: float) -> bool:
	if player != null and is_instance_valid(player) and cam != null and is_instance_valid(cam):
		if _dolly.is_valid():
			_dolly_t += 1.0 / FPS
			player.global_position = _dolly.call(_dolly_t)
			player.set("velocity", Vector3.ZERO)
		if _fly_on:
			if _fly_at != null:
				var d: Vector3 = (_fly_at as Vector3) - player.global_position
				if d.length() > 1.0:
					_fly_dir = d.normalized()
			_aim(_fly_dir)
	return super._process(delta)


## 把跟随机位的 yaw / pitch 摆成「按前进键就往 dir 飞」（飞行方向跟镜头走，见 player._fly_basis）
func _aim(dir: Vector3) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	var elev := asin(clampf(dir.y, -1.0, 1.0))
	var u := clampf(elev / (PI * 0.47), -1.0, 1.0)
	var lim := 1.56 if u > 0.0 else 1.14
	cam.set("yaw", yaw)
	cam.set("pitch", u * lim - 0.26)


func hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


## 开始朝 dir（或朝一个点）飞：按住前进；boost = 同时按住疾行
func fly(dir_or_point: Vector3, is_point := false, boost := false) -> void:
	if is_point:
		_fly_at = dir_or_point
		_fly_dir = (dir_or_point - player.global_position).normalized()
	else:
		_fly_at = null
		_fly_dir = dir_or_point.normalized()
	_fly_on = true
	_aim(_fly_dir)
	hold("move_forward", true)
	hold("sprint", boost)


func fly_stop() -> void:
	_fly_on = false
	_fly_at = null
	hold("move_forward", false)
	hold("sprint", false)


## 从地面起飞并等进入飞行状态
func takeoff() -> void:
	player.call("toggle_flight")
	await wait(0.7)


func gy(x: float, z: float) -> float:
	return float(lv.call("ground", x, z))


## 等地形流式加载做完（连续 n 帧不忙），最多 timeout 秒
func settle(timeout := 14.0, calm := 24) -> void:
	var w: Variant = lv.get("world") if lv != null else null
	var n := 0
	var left := int(timeout * FPS)
	while left > 0 and n < calm:
		await process_frame
		left -= 1
		var busy := false
		if w != null and (w as Object).has_method("busy"):
			busy = bool(w.call("busy"))
			var q: Variant = w.get("_queue")
			if q is Array and not (q as Array).is_empty():
				busy = true
			var pd: Variant = w.get("_pending")
			if pd is Dictionary and not (pd as Dictionary).is_empty():
				busy = true
		n = 0 if busy else n + 1


## 航拍：主角藏起来、停掉处理，只当加载中心 / 区域氛围的取样点；at = func(t) -> Vector3 或固定点。
## 藏着的主角仍会被怪打死（一死就结算回主城、关卡被释放）：给无敌，并且摆在高处；肩侧的诀盘不是主角的子节点，单独藏。
func ghost(at: Variant) -> void:
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.call("set_invuln", 100000.0)
	_wheel_show(false)
	_dolly_t = 0.0
	if at is Callable:
		_dolly = at
	else:
		var p: Vector3 = at
		_dolly = func(_t: float) -> Vector3: return p


func _wheel_show(on: bool) -> void:
	var fj: Variant = player.get("fajue")
	if fj is Node and is_instance_valid(fj):
		var w: Variant = (fj as Node).get("wheel")
		if w is Node3D and is_instance_valid(w):
			(w as Node3D).visible = on


func unghost() -> void:
	_dolly = Callable()
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.call("set_invuln", 0.0)


## 按「主角位置 + 朝向 + 俯仰 + 距离」换算一个机位（和游戏里 cam.snap 的取景一致，便于借用 main.gd 的定妆机位）
func view(p: Vector3, yaw: float, pitch: float, dist: float, fov := 55.0) -> Dictionary:
	var f := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	return {"pos": p - f * dist, "look": p + f * 30.0, "fov": fov}


## 一个风光镜头：把（藏起来的）主角摆到 xz 上空当加载中心，等地形 / 天色到位，
## 从定妆机位（p = 地面 + h，yaw / pitch / dist，同 main.gd 的 _run_raid_vista）出发：横移 lat 米、升 rise 米、前推 push 米，
## 看的点跟着横移三成（有视差又不甩出画）。机位沿途离地不足 CLEAR 米时自动抬高，免得钻进山体。
const CLEAR := 5.0
func vista(name: String, xz: Vector2, h: float, yaw: float, pitch: float, dist: float, lat := 24.0, rise := 5.0, push := 10.0,
		dur := 5.5, fov0 := 55.0, fov1 := 52.0) -> void:
	var g := gy(xz.x, xz.y)
	var p := Vector3(xz.x, g + h, xz.y)
	ghost(Vector3(xz.x, g + maxf(h, 70.0), xz.y))
	await frames(3)
	var a := view(p, yaw, pitch, dist, fov0)
	cam_fix(a["pos"], a["look"], fov0)
	await settle(14.0)
	await wait(2.4)
	g = gy(xz.x, xz.y)
	p = Vector3(xz.x, g + h, xz.y)
	a = view(p, yaw, pitch, dist, fov0)
	var f := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var r := Vector3(cos(yaw), 0.0, -sin(yaw))
	var b := {"pos": (a["pos"] as Vector3) + r * lat + Vector3(0.0, rise, 0.0) + f * push, "look": (a["look"] as Vector3) + r * lat * 0.3, "fov": fov1}
	# 沿途离地检查：整条路径一起抬（不改运动的形状）
	var lift := 0.0
	for i in 21:
		var q: Vector3 = (a["pos"] as Vector3).lerp(b["pos"], float(i) / 20.0)
		lift = maxf(lift, gy(q.x, q.z) + CLEAR - q.y)
	if lift > 0.0:
		a["pos"] = (a["pos"] as Vector3) + Vector3(0.0, lift, 0.0)
		b["pos"] = (b["pos"] as Vector3) + Vector3(0.0, lift, 0.0)
	cam_move(a, b, dur, "io")
	await frames(4)
	clip(name)
	await wait(dur)
	clip_end()
	say("vista %s ground=%.1f lift=%.1f" % [name, g, lift])


## 绕一个点转的风光镜头（新两关用）：加载中心（藏起来的主角）摆在 hold，机位绕 c 转
func orbit_clip(name: String, hold_at: Vector3, c: Vector3, r0: float, r1: float, h0: float, h1: float, yaw0: float, yaw1: float,
		dur := 6.0, fov0 := 55.0, fov1 := 52.0, look_up := 0.0) -> void:
	ghost(hold_at)
	cam_orbit(c, r0, r0, h0, h0, yaw0, yaw0, 1.0, fov0, fov0, look_up)
	await settle(12.0)
	await wait(2.0)
	cam_orbit(c, r0, r1, h0, h1, yaw0, yaw1, dur, fov0, fov1, look_up, "io")
	await frames(4)
	clip(name)
	await wait(dur)
	clip_end()


## 沿几个机位走的风光镜头
func path_clip(name: String, hold_at: Vector3, keys: Array, dur := 6.0) -> void:
	ghost(hold_at)
	cam_fix(keys[0]["pos"], keys[0]["look"], keys[0].get("fov", 55.0))
	await settle(12.0)
	await wait(2.0)
	cam_path(keys, dur, "io")
	await frames(4)
	clip(name)
	await wait(dur)
	clip_end()
