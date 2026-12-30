extends RefCounted
## 只用同一出生代次的权威脚点画龙。表演节点不碰空战时钟、碰撞、目标表和掉落。

const Body := preload("res://scripts/heroes/dragon_body.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
# 复用单机纯画面函数，不实例化会推进命中和自动摇杆的英雄控制器。
const Fx := preload("res://scripts/heroes/dragon_fx.gd")
const Rider := preload("res://scripts/heroes/dragon_rider.gd")
const Kit := preload("res://scripts/heroes/kit_dragon.gd")
const LENGTH := 22.0
const CAM_D := 34.0

class ImageState:
	var anchor: Node3D
	var body: Node3D
	var hidden: Array[Node3D] = []
	var previous := Vector3.INF
	var axis := Vector3.FORWARD
	var length_m := LENGTH
	var birth := -1
	var strike_tick := -1
	var fire_tick := -1
	var fire_axis := Vector3.FORWARD
	var fire: Node3D
	var orb := {}
	var travel := 0.0
	var clone: Node3D
	var cast_tick := -1
	var stage := 0
	var beats: Array = []
	var slot := -1
	var awake := false
	var center := Vector3.ZERO

	func mouth() -> Vector3:
		if not is_instance_valid(body):
			return previous
		var xf := body.call("head_xf") as Transform3D
		return xf.origin - xf.basis.z * 0.6

	func flame_axis() -> Vector3:
		return fire_axis

	func stop_fire() -> void:
		# 持续特效挂在公共特效根下，骑乘中断时要主动解除回调。
		if is_instance_valid(fire):
			fire.call("stop")
		fire = null

	func stop_orb() -> void:
		if not orb.is_empty():
			orb.dead = true
			orb = {}

	func private_effects(sync: Sync, dt: float) -> void:
		# 攻键判定与按下并不同步。慢频状态可重复携带同一次短轨道，只播一次，不凭按键猜段位。
		var strike := sync.ride_strike
		if not strike.is_empty() and int(strike.tick) > strike_tick:
			strike_tick = int(strike.tick)
			if Fx.ok() and sync.render_tick - strike_tick < 4:
				var d := -Basis.from_euler(Vector3(float(strike.pitch), float(strike.yaw), 0.0)).z
				match str(strike.kind):
					"bite":
						Rider.remote_fx(Rider.FX_BITE, mouth() + d * 1.4, d, 0.0, Color.WHITE)
					"lash":
						Rider.remote_fx(Rider.FX_LASH, body.call("body_point", 0.45), -d, 11.0, Color.WHITE)
					"orb":
						# 没有命中原件时只飞到准星，不在客户端补炸点和击中反馈。
						stop_orb()
						travel = float(strike.reach)
						orb = {"p": mouth(), "v": d * Rider.ORB_SPD, "dead": false}
						Rider.orb_visual(orb)
		if not orb.is_empty():
			travel -= dt * Rider.ORB_SPD
			if travel <= 0.0 or sync.ride != "ready":
				stop_orb()
			else:
				orb.p = (orb.p as Vector3) + (orb.v as Vector3) * dt
		var flame := sync.ride_flame
		if flame.is_empty() or not Fx.ok():
			stop_fire()
			return
		fire_axis = -Basis.from_euler(Vector3(float(flame.pitch), float(flame.yaw), 0.0)).z
		if int(flame.tick) <= fire_tick:
			return
		stop_fire()
		fire_tick = int(flame.tick)
		var attack := str(flame.kind) == "m1"
		var gold := str(flame.kind) != "e"
		var duration := 2.4 if attack else 4.0 if gold else 3.0
		var reach := 26.0 if attack else 36.4 if gold else 23.4
		var width := 2.6 if attack else 3.08 if gold else 2.24
		fire = Fx.breath(Callable(self, "mouth"), Callable(self, "flame_axis"), gold, duration, reach, width)

	func open_skill(key: int, tick: int) -> void:
		if tick <= cast_tick or not is_instance_valid(body) or not Fx.ok():
			return
		# 公开回执仅决定招式与起始步，不带目标、命中或本人方向。旁观沿木偶当前朝向播放。
		cast_tick = tick
		slot = key % 4
		awake = key >= 4
		stage = 0
		beats = []
		match slot:
			0:
				Fx.inhale(mouth(), axis, awake)
			1:
				beats = [4, 8, 13, 19] if awake else [4, 10]
			2:
				beats = [18] if awake else [6, 13]
				if awake:
					center = mouth() + Vector3(axis.x, 0.0, axis.z).normalized() * 3.0 + Vector3.UP * 0.5
					Kit.remote_fx(Kit.FX_VORTEX, center, axis, 0.0, Color.WHITE)
			3:
				if awake:
					# 楼墙可能中断俯冲，施放成功只能证明起飞，不能直接播放落地。
					Fx.roar(mouth(), axis, true)
				else:
					var start := (body.call("body_point", 0.4) as Vector3) + axis.cross(Vector3.UP).normalized() * 3.5 + Vector3.UP * 1.2
					var result := Rider.summon_fx(start, axis, 1.0, false)
					if not result.is_empty():
						clone = result[0] as Node3D

	func effect_step(tick: int) -> void:
		# 用显示步驱动，不注册延迟回调。跳帧时只补最新一段，避免掉线恢复集中重放。
		var previous_stage := stage
		while stage < beats.size() and tick >= cast_tick + int(beats[stage]):
			stage += 1
		if stage == previous_stage or not Fx.ok() or tick - cast_tick - int(beats[stage - 1]) >= 4:
			return
		if slot == 1:
			var last := stage == beats.size()
			var side := axis.cross(Vector3.UP).normalized()
			var swing := (side * (1.0 if stage % 2 == 1 else -1.0) + Vector3.DOWN * 0.75).normalized()
			if last:
				swing = Vector3.DOWN if awake else Vector3.UP
			var scale_k := (1.35 if last else 1.2) if awake else (1.1 if last else 1.0)
			Fx.claw(mouth() + axis * 2.4, axis, swing, awake, scale_k * 1.7)
		elif awake:
			Kit.remote_fx(Kit.FX_VORTEX, center, axis, 1.0, Color.WHITE)
		else:
			Fx.tail_sweep(body.call("body_point", 0.45), -axis, 11.0, false, 200.0)

	func end() -> void:
		# 换代前释放原木偶，不能把“已隐藏”留给对象池的下一席。
		stop_fire()
		stop_orb()
		if is_instance_valid(clone):
			clone.queue_free()
		for child in hidden:
			if is_instance_valid(child):
				child.visible = true
		if is_instance_valid(body):
			body.queue_free()

	func show_at(parent: Node3D, actor: Node3D, phase: String, facing: Vector3, dt: float) -> void:
		var head := actor.global_position + Vector3.UP * 0.95
		var fresh := not is_instance_valid(body)
		var delta := Vector3.ZERO if previous == Vector3.INF else head - previous
		var warp := delta.length_squared() > 32.0 * 32.0
		if fresh:
			anchor = actor
			body = Body.make_serpent(LENGTH)
			parent.add_child(body)
			body.call("set_saddle", false)
			body.call("set_look", true, 0.0)
			body.call("set_near_fade", 3.0, 6.0)
			axis = facing if facing != Vector3.ZERO else -actor.global_basis.z
			length_m = 0.18 * LENGTH if phase == "grow" else LENGTH
		# 只隐藏真实可见的人身；木偶会因远近或换装重新创建外形，不能持续依赖旧节点。
		for key in ["hero", "visual"]:
			var child := actor.get(key) as Node3D
			if is_instance_valid(child) and child.visible:
				if child not in hidden:
					hidden.append(child)
				child.visible = false
		if facing == Vector3.ZERO and not warp and delta.length_squared() > 0.01:
			facing = delta.normalized()
		if facing != Vector3.ZERO:
			axis = axis.slerp(facing, 1.0 - exp(-12.0 * dt)).normalized()
		if fresh or warp:
			body.call("reset", head, axis)
		previous = head
		# 登场用原 0.9 秒，收束用 0.8 秒。迟到或恢复直接接已成龙的身长，不重播上座。
		if phase == "grow":
			length_m = move_toward(length_m, LENGTH, 0.82 * LENGTH * dt / 0.9)
		elif phase == "shrink":
			length_m = move_toward(length_m, 1.0, (LENGTH - 1.0) * dt / 0.8)
		else:
			length_m = LENGTH
		body.set("length_m", length_m)
		body.set("swim", 1.2 + 1.1 * clampf(delta.length() / maxf(dt * 22.0, 0.01), 0.0, 1.0))
		body.call("drive", head, Vector3.UP, axis)


var _self: ImageState
var _camera: CameraRig
var _zoom := 0.0
var _peers := {}
var _live := {}
var _seen := -1


# 本人退座只回收本地幻身和特效并归还镜头，明确标示表现职责，避免与旧结算入口重名。
func _clear_local_ride_view() -> void:
	if _self != null:
		_self.end()
		_self = null
		if is_instance_valid(_camera):
			_camera.zoom = _zoom
		_camera = null


func clear() -> void:
	_clear_local_ride_view()
	for state: ImageState in _live.values():
		state.end()
	_live.clear()
	_peers.clear()
	_seen = -1


func models(header: Dictionary, sync: Sync) -> void:
	# 与木偶的出生表同轮核对；公开标记不能进入本人的操控通道。
	var tick := int(header.get("tick", -1))
	if int(header.get("recoveryId", -1)) != sync.round_id or tick <= _seen or not header.get("rows") is Array:
		return
	_seen = tick
	_peers.clear()
	for row: Dictionary in header.rows:
		if row.get("kind") == "player" and row.get("riding") == true and row.get("alive") == true:
			var id := int(row.get("id", -1))
			if id != sync.self_id:
				_peers[id] = int(row.get("incarnation", -1))


func cast(event: Dictionary, sync: Sync) -> void:
	# 主流程已经校验出生表。木偶仍可能在同一步刚失效，不能把旧回执发给新建的造型。
	var id := int(event.get("id", -1))
	var birth := int(event.get("incarnation", -1))
	var tick := int(event.get("tick", -1))
	var key := int(event.get("skill", -1)) - Sync.DRAGON_E
	if key < 0 or key >= 8 or event.get("ok") != true or tick < 0 or not sync.matches_birth(id, birth):
		return
	var state: ImageState = _self if id == sync.self_id else _live.get(id)
	if state == null or not is_instance_valid(state.anchor) or not state.anchor.visible:
		return
	if id == sync.self_id:
		if sync.ride != "ready":
			return
	elif state.birth != birth or int(_peers.get(id, -1)) != birth:
		return
	state.open_skill(key, tick)


func advance(parent: Node3D, sync: Sync, player: Player, camera: CameraRig, nodes: Dictionary, dt: float) -> void:
	if not is_instance_valid(parent):
		if _self != null or not _live.is_empty():
			clear()
		return
	if sync.ride == "" or not player.room_forced or not sync.known(sync.self_id):
		_clear_local_ride_view()
	else:
		if _self == null:
			_self = ImageState.new()
			_camera = camera
			_zoom = camera.zoom
		camera.zoom = CAM_D
		var facing := -Basis.from_euler(Vector3(sync.ride_pitch, sync.ride_yaw, 0.0)).z
		_self.show_at(parent, player, sync.ride, facing, dt)
		_self.private_effects(sync, dt)
		if sync.ride == "ready":
			_self.effect_step(sync.render_tick)
	if _live.is_empty() and _peers.is_empty():
		return
	# 只跟随原有近景木偶。出视野、死亡、旧代或木偶重建当帧回收；每帧最多新建一条旁观龙。
	for id: int in _live.keys():
		var state: ImageState = _live[id]
		if not _peers.has(id) or state.birth != _peers[id] or not sync.matches_birth(id, state.birth) or not is_instance_valid(state.anchor) \
				or state.anchor != nodes.get(id) or not state.anchor.visible:
			state.end()
			_live.erase(id)
	var made := false
	for id: int in _peers:
		var actor := nodes.get(id) as Node3D
		if not sync.matches_birth(id, _peers[id]) or not is_instance_valid(actor) or not actor.visible:
			continue
		if not _live.has(id):
			if made:
				continue
			_live[id] = ImageState.new()
			(_live[id] as ImageState).birth = int(_peers[id])
			made = true
		(_live[id] as ImageState).show_at(parent, actor, "ready", Vector3.ZERO, dt)
		(_live[id] as ImageState).effect_step(sync.render_tick)
