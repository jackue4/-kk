extends RefCounted
## 本地仍用真实 Player 预测导航；只用本轮已执行输入的坐标差修正，不把下行延迟当作回拉。

# 海岸模式跨过旧城边界也在同一平面，重连和远端插值不能再折返到另一岸。
const CITY_WRAP := 0.0
const SAMPLE_SECONDS := 0.05
const HISTORY := 64
const TOLERANCE := 0.05
const SNAP_DISTANCE := 6.0
# 站在地上时，房间认为人在更高处超过这么多，就一步抬上去再自己落。慢慢抬会被重力逐帧抵消，两端永远差着。
const SNAP_RISE := 1.0
# 半秒托举只保存十个 50 毫秒分段的实际物理位置。等第一笔权威处理后按下行步推进，避免浏览器积压时同一步上报两米。
const RISE_SLOTS := 10
const RISE_WAIT := -2
const LIVE := -1
enum Mode { GROUND, FLY, FLY_FAST, DIVE, AIR, AIR_FAST, GROUND_FAST, TAKEOFF, DIVE_WIND, DODGE }

# 预测节点只随旧金山、东京的联机地形存活。主场景在玩家前记录本帧起点，玩家移动后、
# 地形扫掠前再取终点。这样不会把服务器校正、受击、复活或重连换位误当成自主位移。
class Wall extends Node:
	const BAND := 150.0
	var low: Vector2
	var high: Vector2
	var frame := -1
	var start: Vector3
	var avatar: Player

	static func install(level: Node, data: RefCounted) -> void:
		var wall := Wall.new()
		wall.name = "RoomWall"
		wall.process_priority = 5
		# 直接取关卡原有硬边和本包数据范围，旧金山远层不是以原点为中心的正方形。
		var edge := float((level.get_script() as GDScript).get_script_constant_map()["EDGE"])
		var lo: Vector2 = data.get("lo")
		var hi: Vector2 = data.get("hi")
		wall.low = lo + Vector2.ONE * edge
		wall.high = hi - Vector2.ONE * edge
		level.add_child(wall)

	# 与 movement_budget.wallCost 互逆。只把越过缓冲起点的朝外分量折成实际路程。
	# 单精度位置的两次写回各可能进半格，带内预留 0.25 毫米，避免满速拆帧后累计超额。
	static func axis(a: float, b: float, lo: float, hi: float) -> float:
		if a == b:
			return b
		var direction := 1.0 if b > a else -1.0
		var edge := hi if direction > 0.0 else lo
		var depth := BAND - (edge - b) * direction
		if depth <= 0.0:
			return b
		var before := maxf(0.0, BAND - (edge - a) * direction)
		var cost := depth + before * before / BAND
		var actual := (sqrt(BAND * BAND + 4.0 * BAND * cost) - BAND) * 0.5
		var distance := maxf(0.0, absf(b - a) - (depth - actual) - 0.00025)
		return clampf(a + direction * distance, lo, hi)

	func _process(_dt: float) -> void:
		if frame != Engine.get_process_frames() or not is_instance_valid(avatar) or avatar.room_forced \
				or not get_parent().is_processing():
			return
		frame = -1
		var pos := avatar.global_position
		var target := Vector3(axis(start.x, pos.x, low.x, high.x), pos.y, axis(start.z, pos.z, low.y, high.y))
		if pos != target:
			avatar.global_position = target


var round_id := 0
var wrap_period := 0.0
var _enabled := false
# 受击的开始和结束不依赖输入序号。帧坐标与私人状态分两路到达，分别记步避免倒回上一拍。
var _controlled: Player
var _force_start := -1
var _force_tick := -1
var _state_tick := -1
var _serial := 0
var _processed := 0
var _interval := 0.0
var _last_sample := Vector3.INF
var _last_mode := -1
var _first_flight_after_blink := false
# 地面或巡航按攻、御要先切到真实空战档。巡航末包不能被首个人形包覆盖。
var _air_tail := 0
var _air_first := 0
var _air_seq := 0
var entering_air := false
# 飞行末样等本机发出时，短暂保存真正走过的瞬身脚点。不能用下一帧的高速飞行位置代替。
var _blink_sample := Vector3.INF
var _blink_prior := Vector3.ZERO
var _sent_ids := PackedInt64Array()
var _sent_seqs := PackedInt64Array()
var _predicted := PackedVector3Array()
var _prior_correction := PackedVector3Array()
var _applied := Vector3.ZERO
var _remaining := Vector3.ZERO
var _rise_first := 0
var _rise_ack := 0
var _rise_limit := 0
var _rise_used := -1
var _rise_mask := 0
var _rise_pos := PackedVector3Array()
var _rise_prior := PackedVector3Array()
var _rise_mode := PackedByteArray()
# 出手走位要把看到的对手往前推一个来回，这里顺手量：送出一包到它被处理的下行帧收到，隔了多久。
var _probe_seq := 0
var _probe_at := 0
var _trip := 0.15
# 招式正在带人走：每帧都换上最新的采样，发包频率不变，房间看到的位置少旧一两帧。
var driven := false


func _init() -> void:
	# 固定历史只覆盖在途的少量预测，恢复和切图期间不会积存输入。
	_sent_ids.resize(HISTORY)
	_sent_seqs.resize(HISTORY)
	_predicted.resize(HISTORY)
	_prior_correction.resize(HISTORY)
	_rise_pos.resize(RISE_SLOTS)
	_rise_prior.resize(RISE_SLOTS)
	_rise_mode.resize(RISE_SLOTS)


func baseline(recovery_id: int, city: bool, processed: int) -> void:
	# 重连和切图都以新基线为起点，不续旧轮还没播完的击飞。
	release_control()
	_fell = false
	_force_start = -1
	_force_tick = -1
	_state_tick = -1
	round_id = recovery_id
	wrap_period = CITY_WRAP if city and recovery_id > 0 else 0.0
	_serial = 0
	_processed = processed
	_enabled = false
	_clear_prediction()


# 当前受控是不是传承带着走，决定用不用补画。
var _kit := false
# 本轮阵亡过，等再起的回执。
var _fell := false


func release_control() -> void:
	_kit = false
	_glide_to = Vector3.INF
	if is_instance_valid(_controlled):
		_controlled.room_forced = false
	_controlled = null


# 传承带人走可以持续好几秒，房间每秒只给二十个点，直接摆上去会一顿一顿。两点之间匀速补画，瞬移仍一步到位。
var _glide_from := Vector3.INF
var _glide_to := Vector3.INF
var _glide_t := 0.0
const GLIDE := 0.05


func glide_step(dt: float, avatar: Player) -> void:
	if not _glide_to.is_finite():
		return
	if not avatar.room_forced:
		_glide_to = Vector3.INF
		return
	_glide_t = minf(_glide_t + dt / GLIDE, 1.0)
	avatar.global_position = _glide_from.lerp(_glide_to, _glide_t)
	if _glide_t >= 1.0:
		_glide_to = Vector3.INF


func _place(tick: int, pos: Vector3, avatar: Player, camera: CameraRig, smooth := false) -> void:
	if tick < _force_tick or not pos.is_finite():
		return
	_force_tick = tick
	var change := nearest(pos, avatar.global_position, wrap_period) - avatar.global_position
	_glide_to = Vector3.INF
	if smooth and change.length_squared() < SNAP_DISTANCE * SNAP_DISTANCE:
		_glide_from = avatar.global_position
		_glide_to = avatar.global_position + change
		_glide_t = 0.0
		avatar.velocity = Vector3.ZERO
		return
	avatar.global_position += change
	avatar.velocity = Vector3.ZERO
	if change.length_squared() >= SNAP_DISTANCE * SNAP_DISTANCE:
		avatar.reset_physics_interpolation()
		if is_instance_valid(camera):
			camera.warp_follow(-change)


# 只有本人同一轮的完整状态能开始或解除受击。结束点也可能是第一次收到的坐标，仍要收回全部在途预测。
func force_state(header: Dictionary, avatar: Player, camera: CameraRig) -> bool:
	var tick := int(header.get("tick", -1))
	if round_id <= 0 or int(header.get("recoveryId", 0)) != round_id or tick <= _state_tick:
		return false
	var row: Variant = header.get("forced")
	var hp: Variant = header.get("hp")
	var ended: bool = header.get("result") != null or (hp is float or hp is int) and float(hp) <= 0.0
	if ended:
		_fell = true
	elif _fell:
		_fell = false
		# 再起后房间换了新的移动状态，从地面重新算，也不会补旧击飞的结束点。
		# 满血回执就是解除。空中阵亡的人同样要回到地面姿态，否则两端一个在天上一个在地上，动作全被拒。
		if row == null:
			_state_tick = tick
			_clear_prediction()
			driven = false
			avatar.st = Player.St.GROUND
			avatar.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
			avatar.velocity = Vector3.ZERO
			release_control()
			return true
	if row == null:
		# 普通私有帧可能先于较早的解除点抵达。字段缺失不代表解除，也不能挡掉正在等待的结束回执。
		if not is_instance_valid(_controlled):
			_state_tick = tick
		return false
	if not row is Dictionary or not row.get("active") is bool or not row.get("air") is bool:
		return false
	for field: String in ["start", "x", "y", "z"]:
		if typeof(row.get(field)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(row[field])):
			return false
	var start := int(row.start)
	if start < 0 or start > tick or start < _force_start or float(start) != float(row.start):
		return false
	if start == _force_start and not is_instance_valid(_controlled):
		return false
	var pos := Vector3(row.x, row.y, row.z)
	if not pos.is_finite():
		return false
	var changed: bool = start != _force_start or not row.active
	_state_tick = tick
	_force_start = start
	if changed:
		_clear_prediction()
		driven = false
		avatar.stop_dash()
		avatar._set_dun(false)
		# 命中前客户端或已按下起飞。只还原房间最后通过的姿态，不再给一段腾空托举。
		avatar.st = Player.St.AIR if row.air else Player.St.GROUND
		avatar.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING if row.air else CharacterBody3D.MOTION_MODE_GROUNDED
		avatar._air_t = Player.AIR_RISE
		avatar.velocity = Vector3.ZERO
	_kit = row.active and row.get("kit") == true
	if row.active:
		_controlled = avatar
		avatar.room_forced = true
	else:
		release_control()
	_place(tick, pos, avatar, camera, _kit)
	return changed


func set_enabled(enabled: bool) -> void:
	var active := enabled and round_id > 0
	if _enabled == active:
		return
	_enabled = active
	if not active:
		# 同轮切图失败后序号继续递增，但已收回输入权期间的预测不再用于校正。
		_clear_prediction()


func _clear_prediction() -> void:
	_air_dash = false
	_air_landed = false
	_air_tail = 0
	_air_first = 0
	_air_seq = 0
	entering_air = false
	_clear_rise()
	_sent_ids.fill(0)
	_sent_seqs.fill(0)
	_last_sample = Vector3.INF
	_last_mode = -1
	_first_flight_after_blink = false
	_blink_sample = Vector3.INF
	_blink_prior = Vector3.ZERO
	_interval = 0.0
	_applied = Vector3.ZERO
	_remaining = Vector3.ZERO
	_probe_seq = 0


func _clear_rise() -> void:
	_rise_first = 0
	_rise_ack = 0
	_rise_limit = 0
	_rise_used = -1
	_rise_mask = 0


func _rise_slot(avatar: Player) -> int:
	# 从飞行切到人形时 _air_t 已经是 AIR_RISE，没有地面托举。换档、离开空战或丢失首回执时不可永久追发旧位置。
	if avatar.st != Player.St.AIR or avatar.is_dashing() or avatar._air_t >= Player.AIR_RISE * 2.0:
		if _rise_first > 0:
			_clear_rise()
		return LIVE
	if _rise_first == 0:
		if avatar._air_t >= SAMPLE_SECONDS or (_last_mode != Mode.GROUND and _last_mode != Mode.GROUND_FAST and _last_mode != -1):
			return LIVE
		_rise_first = _serial + 1
	var slot := maxi(0, floori((avatar._air_t + 0.00001) / SAMPLE_SECONDS))
	if slot < RISE_SLOTS and (_rise_mask & (1 << slot)) == 0:
		_rise_mask |= 1 << slot
		_rise_pos[slot] = nearest(avatar.global_position, Vector3.ZERO, wrap_period)
		_rise_prior[slot] = _applied
		_rise_mode[slot] = _mode(avatar)
	# 后续只等本机发出，不逐笔等服务器往返。积压时选已解锁的最近一笔，不插值、不造坐标。
	if _rise_used >= 0 and _sent_seqs[_serial % HISTORY] == 0:
		return RISE_WAIT
	if slot >= RISE_SLOTS and _rise_limit >= RISE_SLOTS:
		_clear_rise()
		return LIVE
	var ready := mini(mini(_rise_limit, slot), RISE_SLOTS - 1)
	while ready > _rise_used:
		if (_rise_mask & (1 << ready)) != 0:
			return ready
		ready -= 1
	return RISE_WAIT


# 所有英雄都使用 LIGHT。只调用原有姿态切换，绝不调用本地 press_attack 判伤。
# 服务端在步末记录姿态，技能输入读取上一份完整记录。首个空战移动先单独交付，等本轮处理号再放行按键。
func combat_enter(rid: int, transport: RefCounted, avatar: Player) -> bool:
	if not _enabled or round_id != rid or transport == null or avatar.room_forced or avatar.dead or avatar.is_dashing() \
			or avatar.st not in [Player.St.GROUND, Player.St.FLY] or not avatar.hero_on() or not avatar.is_light_mode():
		return false
	var flight := avatar.st == Player.St.FLY
	if flight:
		# 在降速之前保存真正走过的尾程。只等本机送出，不把发包频率和位移额度叠加。
		_interval = 0.0
		step(0.0, transport, avatar)
	if not avatar.enter_air_combat():
		return false
	entering_air = true
	_air_first = 0
	_air_seq = 0
	_air_tail = _serial if flight and _last_mode in [Mode.FLY, Mode.FLY_FAST] and _sent_seqs[_serial % HISTORY] == 0 else 0
	_interval = 0.0
	step(0.0, transport, avatar)
	return true


var _air_dash := false
var _air_landed := false
var _dash_end := Vector3.INF

func step(dt: float, transport: RefCounted, avatar: Player) -> void:
	# 权威击退不能作为主动位移回报，否则本机下一次纠偏会再加一遍。
	if not _enabled or avatar.room_forced:
		return
	if not _remaining.is_zero_approx():
		var change := _remaining * (1.0 - exp(-14.0 * dt))
		if _remaining.length_squared() <= 0.0004:
			change = _remaining
		_apply(avatar, change)
		_remaining -= change
	# 由当前相机所绑定的真实地形找预测器，更新起点须晚于本帧的纠偏。没有节点的图保持原路程。
	if is_instance_valid(avatar.cam) and avatar.cam.floor_fn.is_valid():
		var terrain := avatar.cam.floor_fn.get_object() as Node
		var wall := terrain.get_node_or_null(^"RoomWall") as Wall if terrain != null else null
		if wall != null:
			wall.frame = Engine.get_process_frames()
			wall.start = avatar.global_position
			wall.avatar = avatar
	_interval -= dt
	if entering_air and (avatar.st != Player.St.AIR or avatar.is_dashing()):
		entering_air = false
	if entering_air and _air_first == 0:
		if _air_tail > 0 and _sent_seqs[_air_tail % HISTORY] == 0 and _interval > -SAMPLE_SECONDS * 2.0:
			return
		_air_tail = 0
		_interval = 0.0
	var rise := _rise_slot(avatar)
	if rise == RISE_WAIT:
		return
	if rise >= 0 or driven:
		_interval = 0.0
	# 主场景在角色位移之前运行。未消耗瞬身的那个脚点仍属于飞行，立即按原档登记最终位置。
	# 侧车只存一份待发位置，首个瞬身点不能把这一笔覆盖。这里只等本机送出，网络发包频率不变。
	var blink := false
	if avatar.st != Player.St.FLY:
		_blink_sample = Vector3.INF
	elif _last_mode == Mode.FLY or _last_mode == Mode.FLY_FAST:
		if avatar.is_dashing():
			if is_equal_approx(avatar._dash_left, float(avatar.realm["blink"])):
				_interval = 0.0
			elif not _blink_sample.is_finite() or _interval > 0.0:
				_blink_sample = nearest(avatar.global_position, Vector3.ZERO, wrap_period)
				_blink_prior = _applied
		if _blink_sample.is_finite():
			if _sent_seqs[_serial % HISTORY] == 0 and _interval > -SAMPLE_SECONDS:
				return
			blink = true
			_interval = 0.0
	# 涩谷 Web 实测瞬身结束后，两次采样若挤在同一网络步，后一笔会把首段 10.33 米覆盖成 22.83 米。
	# 首次恢复飞行就取样，等待本机送出再换下一笔。只留一个间隔，绝不加包或等待服务端往返。
	# 非循环地图也只保留一笔待发位置。东京瞬身后若首帧被覆盖，会把两步路程合成一步，引发回拉。
	if avatar.st == Player.St.FLY and not avatar.is_dashing() and not blink:
		if _last_mode == Mode.DODGE:
			if _sent_seqs[_serial % HISTORY] == 0 and _interval > -SAMPLE_SECONDS:
				return
			_interval = 0.0
		elif _first_flight_after_blink and _sent_seqs[_serial % HISTORY] == 0 and _interval > -SAMPLE_SECONDS:
			return
	# 空战闪现撞地会当帧改成步行。先用瞬身档交出最后那截，等它送出再报地面，否则余程和落差都算到步行头上，房间会一直拒。
	if avatar.is_dashing():
		_air_dash = avatar.st == Player.St.AIR
		_dash_end = Vector3.INF
	elif _air_dash and not _dash_end.is_finite():
		# 闪完到落地常差一两帧，记下闪现真正的终点，后面的滑行归步行。
		_dash_end = nearest(avatar.global_position, Vector3.ZERO, wrap_period)
	if (_air_dash and not avatar.is_dashing() and avatar.st == Player.St.GROUND or _air_landed) and _sent_seqs[_serial % HISTORY] == 0 and _interval > -SAMPLE_SECONDS:
		return
	if _air_landed:
		_interval = 0.0
	# 俯冲与瞬身共用发包队列，保留蓄势首样与地图是否循环无关。
	var diving := avatar.st == Player.St.DIVE
	if diving and _last_mode == Mode.DIVE_WIND:
		# 侧车只保留最新采样。等原蓄势样本实际随确认送出，再交第一段下坠，不能用它覆盖尚未送出的飞行尾程。
		# 最多保留两个发包间隔，不等待服务器往返，不重报，换图与重同步由 _clear_prediction 丢弃旧轮记录。
		if _sent_seqs[_serial % HISTORY] == 0 and _interval > -SAMPLE_SECONDS:
			return
		if avatar._dive_t < Player.DIVE_WIND:
			return
	elif diving and avatar._dive_t < Player.DIVE_WIND:
		# 按下俯冲时若覆盖正在排队的飞行末样，蓄势步会同时背上四帧飞行路程。
		# 只等本机发包，最多等一个网络步，在 0.08 秒蓄势结束前仍能登记首样。
		if (_last_mode == Mode.FLY or _last_mode == Mode.FLY_FAST) and _sent_seqs[_serial % HISTORY] == 0 and avatar._dive_t < SAMPLE_SECONDS:
			return
		# 蓄势仅 0.08 秒，固定间隔取样会漏过整个窗口。首帧就登记，仍只在原本的网络步发一包。
		_interval = 0.0
	if _interval > 0.0:
		return
	# 掉帧只采最新一笔，不为错过的模拟步补发本机历史。
	_interval = SAMPLE_SECONDS if diving and _last_mode == Mode.DIVE_WIND else clampf(_interval + SAMPLE_SECONDS, 0.0, SAMPLE_SECONDS)
	var pos := _rise_pos[rise] if rise >= 0 else nearest(avatar.global_position, Vector3.ZERO, wrap_period)
	var mode := int(_rise_mode[rise]) if rise >= 0 else _mode(avatar)
	if blink:
		pos = _blink_sample
		mode = Mode.DODGE
	_air_landed = _air_dash and not avatar.is_dashing() and avatar.st == Player.St.GROUND and _dash_end.is_finite()
	if _air_landed:
		pos = _dash_end
		mode = Mode.DODGE
	if not avatar.is_dashing():
		_air_dash = false
	# 主场景先于角色移动。按下瞬身的这一帧若还没有消耗距离，坐标仍属于上段飞行或步行，
	# 不能把最高速飞行的末段 18.75 米报成一次只有 8 米的瞬身。
	if mode == Mode.DODGE and _last_mode >= 0 and _last_mode != Mode.DODGE:
		var length := Player.DODGE_DIST if avatar.st == Player.St.GROUND else float(avatar.realm["blink"])
		if is_equal_approx(avatar._dash_left, length):
			mode = _last_mode
	if not pos.is_finite() or (_last_mode == mode and _last_sample.distance_squared_to(pos) < 0.0001):
		return
	var serial := _serial + 1
	if serial > 0xffffffff or not transport.call("stage_motion", round_id, serial, pos, mode):
		return
	_serial = serial
	_last_sample = pos
	_first_flight_after_blink = _last_mode == Mode.DODGE and (mode == Mode.FLY or mode == Mode.FLY_FAST)
	_last_mode = mode
	if entering_air and _air_first == 0 and mode in [Mode.AIR, Mode.AIR_FAST]:
		_air_first = serial
	var index := serial % HISTORY
	_sent_ids[index] = serial
	_sent_seqs[index] = 0
	_predicted[index] = pos
	_prior_correction[index] = _rise_prior[rise] if rise >= 0 else _applied
	if blink:
		_prior_correction[index] = _blink_prior
		_blink_sample = Vector3.INF
	if rise >= 0:
		_rise_used = rise


# 只把服务端已处理的本人采样交给当前城市，旧关卡和其他地图不接管移动校正。
func frame(header: Dictionary, authority: Variant, avatar: Player, camera: CameraRig, city: Node = null) -> void:
	if not _enabled or int(header.get("recoveryId", 0)) != round_id:
		return
	# 本人即使完全静止、没有新的操作序号，也要逐帧跟随房间扫掠后的真实脚点。
	if avatar.room_forced:
		var step_tick := int(header.get("tick", -1))
		if step_tick > _force_tick and authority is Vector3:
			_place(step_tick, authority, avatar, camera, _kit)
		_processed = maxi(_processed, int(header.get("lastProcessedInputSeq", 0)))
		return
	var sent: Variant = header.get("sentMotion")
	if sent is Dictionary:
		var serial := int(sent.get("sample", 0))
		var index := serial % HISTORY
		if serial > 0 and _sent_ids[index] == serial:
			_sent_seqs[index] = int(sent.get("inputSeq", 0))
			# 巡航转空没有托举槽，第一份待发采样也可能被更新的同档采样取代，认最终发出的那份。
			if entering_air and _air_first > 0 and serial >= _air_first and _air_seq == 0:
				_air_seq = _sent_seqs[index]
			if _probe_seq == 0:
				_probe_seq = _sent_seqs[index]
				_probe_at = Time.get_ticks_msec()
	var processed := int(header.get("lastProcessedInputSeq", 0))
	if entering_air and _air_seq > 0 and processed >= _air_seq:
		entering_air = false
	if _probe_seq > 0 and processed >= _probe_seq:
		_trip = lerpf(_trip, clampf(float(Time.get_ticks_msec() - _probe_at) * 0.001, 0.0, 0.4), 0.2)
		_probe_seq = 0
	if _rise_first > 0:
		var tick := int(header.get("tick", 0))
		var first_seq := _sent_seqs[_rise_first % HISTORY]
		if _rise_ack == 0 and first_seq > 0 and processed >= first_seq and _sent_ids[_rise_first % HISTORY] == _rise_first:
			_rise_ack = tick
		if _rise_ack > 0:
			# 首笔已处理后的下一包最早在下一模拟步到达，此后只按下行步差推进，不靠本机等待放大额度。
			_rise_limit = maxi(_rise_limit, tick - _rise_ack + 1)
	if processed <= _processed or not authority is Vector3:
		return
	var previous := _processed
	_processed = processed
	for serial in range(_serial, maxi(0, _serial - HISTORY), -1):
		var index := serial % HISTORY
		var sequence := _sent_seqs[index]
		if _sent_ids[index] != serial or sequence <= previous or sequence > processed:
			continue
		var sent_pos := _predicted[index]
		# 已实施的修正不能在其他在途采样被确认时再计入一次。跨缝用最短距离。
		var confirmed := nearest(authority, sent_pos, wrap_period)
		# 拒绝撞楼须立即退回墙外。弃用在途旧路径，避免普通插值在随后几帧再次扣除同一段位移。
		if is_instance_valid(city) and city.has_method("room_ram_ack") \
				and city.call("room_ram_ack", round_id, sent_pos, confirmed):
			_clear_prediction()
			var change := nearest(confirmed, avatar.global_position, wrap_period) - avatar.global_position
			avatar.global_position += change
			avatar.reset_physics_interpolation()
			camera.warp_follow(-change)
			return
		var error := confirmed - sent_pos - (_applied - _prior_correction[index])
		_remaining = Vector3.ZERO
		if error.length_squared() >= SNAP_DISTANCE * SNAP_DISTANCE or avatar.st == Player.St.GROUND and error.y >= SNAP_RISE:
			_apply(avatar, error)
			avatar.velocity = Vector3.ZERO
			avatar.reset_physics_interpolation()
			camera.warp_follow(-error)
		elif error.length_squared() >= TOLERANCE * TOLERANCE:
			_remaining = error
		return


# 现在看到的对手，到自己下一包被处理时已经又走了这么久（秒）。
func lead() -> float:
	return minf(_trip + SAMPLE_SECONDS, 0.35)


# 出手那一刻要马上报实时位置，腾空那半秒里存着没发完的旧位置不再补。
func take_over() -> void:
	_clear_rise()


func _apply(avatar: Player, change: Vector3) -> void:
	avatar.global_position += change
	_applied += change


static func nearest(pos: Vector3, reference: Vector3, period: float) -> Vector3:
	if period <= 0.0:
		return pos
	var half := period * 0.5
	# 同一周期内的量化坐标直接保留，避免每帧平滑及上报时绕回再减半周期引入尾差。
	if pos.x - reference.x >= -half and pos.x - reference.x < half \
			and pos.z - reference.z >= -half and pos.z - reference.z < half:
		return pos
	return Vector3(reference.x + wrapf(pos.x - reference.x, -half, half), pos.y,
			reference.z + wrapf(pos.z - reference.z, -half, half))


static func _mode(avatar: Player) -> int:
	# 档位是动作请求。瞬身优先，其后的落地、起飞或俯冲不会替客户端证明权限。
	if avatar.is_dashing():
		return Mode.DODGE
	match avatar.st:
		Player.St.GROUND:
			return Mode.GROUND_FAST if avatar.sprinting() else Mode.GROUND
		Player.St.TAKEOFF:
			return Mode.TAKEOFF
		Player.St.DIVE:
			return Mode.DIVE_WIND if avatar._dive_t < Player.DIVE_WIND else Mode.DIVE
		Player.St.FLY:
			# 高境界普通巡航也会显示遁光，不能凭光剑特效请求疾遁。
			return Mode.FLY_FAST if avatar.sprinting() else Mode.FLY
		Player.St.AIR:
			return Mode.AIR_FAST if avatar.sprinting() else Mode.AIR
	return Mode.GROUND


## 出手以后带着人走的那一段。走法和数值照 air_melee._tick_attack / _tick_rush、kit_zhenyue.move_drive、cg_m1.drive，
## 只是不碰原来的招式状态机：那边会在本地判伤害、拆楼。命中、段位和能不能走都由房间定，
## 这里让自己的人和单机一样当场动起来，不等一个来回。房间没认的位移会被普通校正拉回。
class Drive extends RefCounted:
	signal struck(dir: Vector3)                  # 超速连打打出一拳
	signal opened(move: String, stage: int)      # 一段普攻在本机打出来了，架势和画面跟着走

	enum Kind { NONE, RUSH, COMBO, BLITZ, BOOM, SUN, GLIDE, STILL }
	const Riyao := preload("res://scripts/heroes/kit_zhenyue.gd")
	const Sun := preload("res://scripts/heroes/sn_fin.gd")
	const M1 := preload("res://scripts/heroes/cg_m1.gd")
	const Moves := preload("res://scripts/air_moves.gd")
	const Hero := preload("res://scripts/hero_fx.gd")
	const Sync := preload("res://scripts/net_v2/sync.gd")
	# 选敌圈边上两端可能一个选到、一个没选到。差半米以内不抢先动，免得被拉回。
	const RIM := 0.5
	const BUFFER := 0.25
	const EXPECT := 1.0                # 本机先打出来的一段，这么久还没等到回执就不再认

	var player: Player
	var pick := Callable()             # (多远) -> 实体号，没有返回 -1
	var look := Callable()             # (实体号) -> [胸口位置, 出手间距]，人没了返回空数组
	var kind := Kind.NONE
	var facing := Vector3.ZERO         # 起手包里报的朝向，没有对手时两端都按它走
	var landed := false                # 这一招已经收到自己打中的回执
	var _id := -1
	# 目标移动期间每帧重新核对代次，不能因退场复用同一个槽而飞向下一只怪。
	var same_birth := Callable()
	var _pursuit := 0
	var _pursuit_birth := 0
	var _t := 0.0
	var _dur := 0.0
	var _spd := 0.0
	var _sword := false
	var _awake := false
	var _stage := 0
	var _row := {}
	var _hit := false
	var _lock := false
	var _queued := false
	# 方向与按键共用同一缓冲。预演只负责动作，贴地改判和终段仍等同序号服务端回执。
	var _branch := ""
	var _queued_branch := ""
	var _buffer_branch := ""
	# 远目标先等真实松手。房间还没分清点按和长按时，本机不能先冲出去。
	var wait_melee := false
	var _far := false
	var _buffer := 0.0
	var _daze := 0.0
	var _link := 0
	var _link_t := 0.0
	var _clock := 0.0
	var _expect: Array = []            # 本机已经打出来、还没等到回执的段：[段, 时刻, 方向]
	var _flurry := 0
	var _flurry_t := 0.0
	# 拳的蓄力重拳松手后先飞到目标身前，剩多久、多快。飞的路上招式时钟不走，和服务端 melee_chain 的 smash 是一对。
	var _smash_t := 0.0
	var _smash_spd := 78.0
	var _smash_move := ""
	var _n := 0
	var _from := Vector3.ZERO
	var _fwd := Vector3.FORWARD
	var _anchor := Vector3.INF
	var _apex := Vector3.ZERO
	var _land := Vector3.ZERO

	func active() -> bool:
		return kind != Kind.NONE

	# 手上这一拳还没打出去，接不了别的招。
	func winding() -> bool:
		return kind == Kind.COMBO and not _hit

	# 断招、换招、换图都走这里。招式的冲势当场收住，不带着一秒上百米的速度飞出去。
	func stop() -> void:
		wait_melee = false
		_pursuit = 0
		_pursuit_birth = 0
		_buffer = 0.0
		_branch = ""
		_queued_branch = ""
		_buffer_branch = ""
		_queued = false
		_link = 0
		if kind == Kind.NONE:
			return
		kind = Kind.NONE
		if player != null and player.st == Player.St.AIR:
			player.velocity = player.velocity.limit_length(6.0)

	func clear() -> void:
		stop()
		_expect.clear()
		_daze = 0.0

	# 挨了一下：手上的断掉，硬直里按的先留着。房间定 0.34 秒，掉血的消息最多晚到 0.2 秒，这里补剩下那截。
	func hurt() -> void:
		stop()
		_daze = 0.2

	# ---- 起手：都在起手包真正送出那一刻调，房间那边的时钟也从这一包算 ----

	# 冲刺攻击接第三段，绕身接第四段。两种都沿用原表的后续，不按复用的显示序号推断。
	static func branch_move(sword: bool, branch: String) -> String:
		if branch.begins_with("sm_"):
			return "cg_cs_" + branch.substr(3, 1) if sword else "fin_" + branch.substr(3)      # 拳和终结共用三份姿势
		if branch.begins_with("fin_"):
			return branch
		if branch in ["j1", "j2", "j3"]:
			return ("k" if sword else "") + branch
		# 瞬身后的反击使用独立剑招，不能调用听风剑盾的自动反斩。
		if branch == "counter":
			return "k_vc" if sword else "ctr"
		if branch == "dash":
			return "k_dash" if sword else "dash"
		return ("kd_" if sword else "d_") + ("fl" if branch in ["left", "right"] else "up" if branch == "up" else "dn")

	# 追身与普通突进可共用贴身与碰撞，速度、目标和时钟只受本人状态支配，等回执才出空中第一下。
	func pursue(seq: int, id: int, birth: int, age: float) -> void:
		if _pursuit == seq:
			return
		if _pursuit > 0:
			stop()
		if seq <= 0 or id < Sync.PLAYERS or age < 0.0 or age > 3.0 or player.st != Player.St.AIR or player.dead \
				or player.room_forced or _daze > 0.0 or not same_birth.is_valid() or not same_birth.call(id, birth):
			return
		stop()
		_expect.clear()
		_id = id
		_pursuit = seq
		_pursuit_birth = birth
		kind = Kind.RUSH
		_t = age
		_fwd = _toward()
		_play("f_rush")

	func _next_stage() -> int:
		if _branch == "dash":
			return 3
		return 4 if _branch in ["left", "right"] else _stage + 1

	func _can_continue() -> bool:
		return _branch in ["dash", "left", "right"] or _branch == "" and _stage < 4

	func press(sword: bool, awake: bool, stick := "") -> void:
		if player.st != Player.St.AIR or kind == Kind.RUSH:
			return
		# 空中连击和终结方向必须等服务器选择，不能再叠加一记本地普通冲刺。
		if kind == Kind.COMBO and (_branch in ["j1", "j2", "j3"] or _branch.begins_with("fin_")):
			return
		if sword != _sword or awake != _awake:
			_link = 0
		_sword = sword
		_awake = awake
		_buffer_branch = stick
		if _daze > 0.0:
			_buffer = BUFFER
		elif kind == Kind.NONE or kind == Kind.STILL and _t >= _dur:
			_begin()
		elif kind == Kind.COMBO and _can_continue() and not _lock and _t >= float(_row.get("hit", 0.1)) - 0.04:
			_queued = true
			_queued_branch = stick if _next_stage() >= 3 and _id >= 0 and (stick in ["up", "down"] or _branch in ["", "dash"] and stick in ["left", "right"]) else ""
		else:
			_buffer = BUFFER

	# 三招真的带人走的。没有够近的对手时，连打只往前挪一点，音爆朝前直冲，陨日砸在身前。
	func cast(next: Kind) -> void:
		stop()
		if player.st != Player.St.AIR or _daze > 0.0:
			return
		var reach: float = {Kind.BLITZ: Riyao.BLZ_R, Kind.BOOM: Riyao.BOOM_R, Kind.SUN: 36.0}[next]
		var near := int(pick.call(reach + RIM))
		_id = near
		if near >= 0 and _aim().distance_to(player.center()) > reach - RIM:
			return
		kind = next
		landed = false
		_t = 0.0
		_n = 0
		_fwd = _toward()
		_from = player.center()
		_anchor = Vector3.INF
		if next == Kind.SUN:
			_plan_sun()

	# 按键松开后至少放完一段再收招。释放先于起手回执时，按房间确认的招式重算，不能从回执重开时钟。
	var _glide_min := 0.0
	var _glide_rec := 0.0
	var _glide_up := -1.0

	func glide(move: String, level: int, confirm := false) -> void:
		if not confirm or kind != Kind.GLIDE:
			stop()
			if player.st != Player.St.AIR:
				return
			kind = Kind.GLIDE
			_t = 0.0
			_glide_up = -1.0
			player.air.set("_carry_v", Vector3.ZERO)
		var k := float(clampi(level, 1, 90) - 1) / 89.0
		_spd = 3.5 if move == "zy_ray" else 6.0
		match move:
			"zy_ray":
				_glide_min = Riyao.RAY_AT + Riyao.RAY_MIN
				_glide_rec = Riyao.RAY_REC
				_dur = Riyao.RAY_AT + lerpf(Riyao.RAY_T0, Riyao.RAY_T1, k) + _glide_rec
			"zy_brth":
				_glide_min = Riyao.BR_AT + Riyao.BR_MIN
				_glide_rec = Riyao.BR_REC
				_dur = Riyao.BR_AT + lerpf(Riyao.BR_T0, Riyao.BR_T1, k) + _glide_rec
			_:
				_glide_min = Riyao.HEAT_AT + Riyao.HEAT_MIN
				_glide_rec = Riyao.HEAT_REC
				_dur = Riyao.HEAT_AT + lerpf(Riyao.HEAT_T0, Riyao.HEAT_T1, k) + _glide_rec
		if _glide_up >= 0.0:
			release_glide()

	func release_glide() -> void:
		if kind != Kind.GLIDE:
			return
		if _glide_up < 0.0:
			_glide_up = _t
		_dur = minf(_dur, maxf(_glide_min, _glide_up) + _glide_rec)

	# 原地出手的招：站住这么久。
	func still(seconds: float) -> void:
		stop()
		if player.st == Player.St.AIR and seconds > 0.0:
			kind = Kind.STILL
			_t = 0.0
			_dur = seconds

	# 只在本席已获服务端扣蓝、改招确认后执行侧闪。过了判定点不补传送，落点沿用原安全点校验。
	func _flank_confirm(branch: String) -> void:
		if branch in ["left", "right"] and _branch == branch and kind == Kind.COMBO and not _hit and _id >= Sync.PLAYERS:
			_flash(PI * 0.9 * (1.0 if branch == "right" else -1.0))

	# 房间说这一段打出来了。本机早就打出来的返回真，不用再摆一遍；对不上就照房间的接着走。
	func confirm(stage: int, sword: bool, awake: bool, branch := "") -> bool:
		while not _expect.is_empty() and _clock - float(_expect[0][1]) > EXPECT:
			_expect.pop_front()
		if not _expect.is_empty() and int(_expect[0][0]) == stage and _expect[0][2] == branch:
			_expect.pop_front()
			_flank_confirm(branch)
			return true
		_expect.clear()
		if player.st == Player.St.AIR and kind in [Kind.NONE, Kind.RUSH, Kind.COMBO, Kind.GLIDE]:
			_sword = sword
			_awake = awake
			if kind != Kind.COMBO and _pursuit == 0:
				_id = int(pick.call(36.0, _id))
			_pursuit = 0
			_open(stage, false, branch)
			_flank_confirm(branch)
			_expect.clear()
		return false

	# 剑盾接住了近身的一下：闪到对方身后。落点照样要过合法性检查，找不到就不闪。
	func behind(id: int) -> void:
		stop()
		var row: Array = look.call(id)
		if row.is_empty() or player.st != Player.St.AIR:
			return
		var at: Vector3 = row[0]
		var away := _flat(at - player.center(), _toward())
		var to: Vector3 = player.air.safe_spot(at, at + away * (float(row[1]) + 0.3) - Vector3.UP * 1.05)
		if to != Vector3.INF:
			player.warp_to(to, atan2(away.x, away.z))

	# ---- 每帧 ----

	# 在角色自己的帧更新之前调：只写这一帧的速度，碰撞、夹墙、过缝都还是角色和地图原来那套。
	func step(dt: float) -> void:
		_clock += dt
		_link_t -= dt
		_daze -= dt
		if _buffer > 0.0:
			_buffer -= dt
			if kind == Kind.NONE and _daze <= 0.0 or (kind == Kind.COMBO and _can_continue() and not _lock and _t >= float(_row.get("hit", 0.1)) - 0.04):
				_buffer = 0.0
				press(_sword, _awake, _buffer_branch)
		if kind == Kind.NONE:
			return
		if player.st != Player.St.AIR or player.is_dashing() or player.dead:
			stop()
			return
		_t += dt
		var v := Vector3.ZERO
		match kind:
			Kind.RUSH:
				v = _rush(dt)
			Kind.COMBO:
				v = _combo(dt)
			Kind.BLITZ:
				v = _blitz(dt)
			Kind.BOOM:
				v = _boom(dt)
			Kind.SUN:
				v = _sun(dt)
			Kind.GLIDE:
				# 丢失抬键也不能超过原招的最大持续和收招时长。
				if _t >= _dur:
					stop()
				else:
					v = player.air.call("_glide", dt, _spd)
			Kind.STILL:
				if _t >= _dur:
					stop()
		if kind == Kind.NONE:
			return
		# 角色自己的更新会先把速度往站定方向收一截（腾空那档按三倍算），先补上，帧率越低少走得越多。
		player.velocity = v + v.normalized() * Player.AIR_ACC * 3.0 * dt
		# 出招途中贴着地也不算落地，和单机由招式接管位移时一样。借用腾空那半秒的判断，只剩最后一丝，不带托举。
		player._air_t = Player.AIR_RISE - 0.001 - dt

	# ---- 量位置 ----

	func _row_of() -> Array:
		if _id < 0 or _pursuit_birth > 0 and not same_birth.call(_id, _pursuit_birth):
			return []
		return look.call(_id)

	func _aim() -> Vector3:
		var row := _row_of()
		return row[0] if not row.is_empty() else player.center() + _fwd * 2.0

	static func _flat(d: Vector3, other: Vector3) -> Vector3:
		d.y = 0.0
		return d.normalized() if d.length_squared() > 0.01 else other

	func _front() -> Vector3:
		return _flat(facing, Basis(Vector3.UP, player.cam.yaw) * Vector3.FORWARD)

	func _toward() -> Vector3:
		var row := _row_of()
		return _front() if row.is_empty() else _flat(row[0] - player.center(), _front())

	func _far_off() -> float:
		var row := _row_of()
		return 0.0 if row.is_empty() else player.center().distance_to(row[0]) - float(row[1])

	# 目标身前的出手位置（脚底）。不低于地面：房间会拒收踩进地里的位置。
	func _stick(dir: Vector3) -> Vector3:
		var row := _row_of()
		if row.is_empty():
			return player.global_position
		return _above(row[0] - dir * float(row[1]) - Vector3.UP * 1.05, 0.02)

	func _above(p: Vector3, lift: float) -> Vector3:
		return Vector3(p.x, maxf(p.y, Hero.floor_y(player, p) + lift), p.z)

	func _to(want: Vector3, gain: float, top: float, dt: float) -> Vector3:
		return ((want - player.global_position) * minf(gain, 0.9 / maxf(dt, 0.004))).limit_length(top)

	# 这一帧有几成落在 end 之前。帧是整段走的，正好跨过时刻的那一帧也有该走的路，不能按帧尾一刀切掉。
	func _share(end: float, dt: float) -> float:
		return clampf((end - _t) / maxf(dt, 0.001) + 1.0, 0.0, 1.0)

	# 剩 left 秒赶到，一帧不走过头。帧尾已经过了时刻的，这一帧走完。
	func _arrive(want: Vector3, left: float, top: float, dt: float) -> Vector3:
		var to := want - player.global_position
		return (to / maxf(left, 0.02)).limit_length(top).limit_length(to.length() / maxf(dt, 0.001))

	func _flash(angle: float, lift := 0.0) -> void:
		var row := _row_of()
		if row.is_empty() or _far_off() > player.air.MAGNET:
			return
		# 首领部位几十米粗，绕到背后一步要跨三十多米。换位最多挪四米，和绕普通怪差不多，仍看得出身形在动。
		if _id >= 100000:
			angle = clampf(angle, -4.0 / float(row[1]), 4.0 / float(row[1]))
		var to: Vector3 = player.air.safe_spot(row[0], _stick(_toward().rotated(Vector3.UP, angle)) + Vector3.UP * lift)
		if to == Vector3.INF:
			return
		Vfx.vanish(player.center(), Realm.line_color(player.realm))
		player.global_position = to
		player.velocity = Vector3.ZERO
		player.cam.duel_hold(0.25)

	func _play(move: String) -> void:
		if player.air.rig != null:
			player.air.rig.play(move)

	# ---- 普攻 ----

	func _begin() -> void:
		_pursuit_birth = 0
		_id = int(pick.call(float(player.air.RUSH_R) - RIM, _id))
		_fwd = _toward()
		var far := _far_off()
		if far > player.air.MAGNET:
			kind = Kind.RUSH
			_t = 0.0
			_far = far > player.air.RUSH_FAR
			_play("f_rush")
			return
		_open(_link if _link > 0 and _link_t > 0.0 else 1, false)

	func _open(stage: int, chained: bool, branch := "") -> void:
		kind = Kind.COMBO
		_stage = stage
		var move := ("ca" if _awake else "cg") + str(stage) if _sword else ("za" if _awake else "zy") + str(stage)
		_branch = branch
		if branch != "":
			move = branch_move(_sword, branch)
		# 空中终结使用英雄的重击表，不进单机空战的伤害逻辑。
		_row = player.air.SMASH[move.trim_prefix("fin_")] if move.begins_with("fin_") else player.air.call("_mv", move)
		_t = 0.0
		_hit = false
		_lock = false
		_queued = false
		_flurry = 0
		_smash_t = 0.0
		_anchor = Vector3.INF
		_expect.append([stage, _clock, branch])
		# 派生无普通三四段的闪身、乱舞和剑阵，否则本机提前越过实际近战位置。
		if chained and _id >= 0 and branch == "":
			# 接段时先瞬步换位，境界越高换得越勤，合体起最后一段前先来一轮乱舞（air_melee._start_move）。
			var fl: int = player.air.flair()
			var angle := 0.0
			match fl:
				2:
					angle = PI if stage == 4 else 0.0
				3:
					angle = [0.0, 0.0, 0.0, 1.9, -2.5][stage]
				4, 5:
					angle = [0.0, 0.0, 2.1, -2.1, PI][stage]
			if angle != 0.0:
				_flash(angle)
			if stage == 4 and fl >= 4:
				_flurry = 4 if fl == 4 else 7
				_flurry_t = 0.0
		_from = player.global_position
		_fwd = _toward()
		if not _sword and branch.begins_with("sm_") and _far_off() > 1.0:
			var gap := _far_off()
			_smash_t = minf(0.32, gap / 150.0) + 0.12
			_smash_spd = clampf(gap / 0.12, 78.0, 150.0) if gap > 10.0 else 78.0
			_smash_move = move
			_play("f_rush")
			Vfx.dash_start(player.center(), _fwd, Realm.line_color(player.realm), 1.0)
			return
		opened.emit(move, stage)

	func _rush(dt: float) -> Vector3:
		if wait_melee and _pursuit == 0:
			_t = 0.0
			return Vector3.ZERO
		if _row_of().is_empty():
			stop()
			return Vector3.ZERO
		var air := player.air
		var to := _stick(_toward()) - player.global_position
		var left := to.length()
		if _pursuit > 0:
			if _t > 3.0:
				stop()
				return Vector3.ZERO
			var top: float = air.HOMING_SPD * clampf(_t / air.DASH_ACC, 0.3, 1.0)
			return to.limit_length(top * dt) / maxf(dt, 0.001)
		if left < 1.0 or _t > 1.4:
			# 到位或超时都按起步的十四米档位预演，最终以首段回执纠正。
			_open(1, false, "dash" if _far else "")
			return _combo(dt)
		var spd: float = air.RUSH_FAR_SPD * clampf(_t / air.DASH_ACC, 0.5, 1.0) if _far else air.RUSH_SPD
		return to / left * minf(spd, left / maxf(dt, 0.001))

	func _combo(dt: float) -> Vector3:
		var gone := _row_of().is_empty()
		if _flurry > 0 and not gone:
			_t = 0.0
			_flurry_t -= dt
			if _flurry_t <= 0.0:
				_flurry_t = 0.075
				_flurry -= 1
				_flash((-1.0 if _flurry % 2 == 0 else 1.0) * randf_range(1.7, 2.6), randf_range(-0.8, 1.4))
				_play(["f1", "f2", "f3", "f4"][_flurry % 4])
				if _flurry == 0:
					_flash(0.0)
					_play(str(_row.get("seq", "f_idle")))
			return Vector3.ZERO
		if _smash_t > 0.0:
			_smash_t -= dt
			var to := _stick(_toward()) - player.global_position
			if gone or to.length() < 0.9 or _smash_t <= 0.0:
				_smash_t = 0.0
				opened.emit(_smash_move, _stage)
			else:
				_t = 0.0
				return to.normalized() * minf(_smash_spd, to.length() / maxf(dt, 0.001))
		var hit := float(_row.get("hit", 0.1))
		# 跨过判定时刻的那一帧先走完，下一帧再量够不够得着，接段也等量过再说。
		if not _hit and _t - dt >= hit:
			_hit = true
			# 够不着就接不下去，房间那边也是这么判的。三、四段是放东西的招，没有这一条。
			_lock = not gone and _far_off() > 1.7 + float(_row.get("reach", 0.0)) and not _row.has("proj")
		if _hit and _queued and not _lock and _t >= float(_row.get("chain", 99.0)):
			var over := _t - float(_row["chain"])
			_open(_next_stage(), true, _queued_branch)
			_t = over
			hit = float(_row.get("hit", 0.1))
		elif _hit and _t >= float(_row.get("end", 0.5)) * ((0.75 if _branch.begins_with("fin_") or not _sword and _branch.begins_with("sm_") else 0.8) if _lock else 1.0):
			_link = _next_stage() if _can_continue() and (_branch == "" or not _awake) else 0
			_link_t = Moves.LINK
			kind = Kind.NONE
			player.velocity = Vector3.ZERO
			return Vector3.ZERO
		if _sword and _stage > 1 and _branch == "":
			return _blade(dt, gone)
		if gone or _sword and _branch.begins_with("sm_"):
			return Vector3.ZERO
		var want := _stick(_toward())
		# 苍鸿光刀原地释放，只有拳的重拳贴着目标打。
		if _branch.begins_with("sm_"):
			return _arrive(want, hit - _t, 140.0, dt) if _t - dt < hit else Vector3.ZERO
		# 终结从击飞方向的反侧贴近，判定后立即停步，不能再用普通连段的追击速度。
		if _branch.begins_with("fin_"):
			var dir := preload("res://scripts/air_melee.gd")._knock_dir(_branch.trim_prefix("fin_"), _toward())
			return _arrive(_stick(dir), hit - _t, 140.0, dt) if _t - dt < hit else Vector3.ZERO
		return _arrive(want, hit - _t, 150.0 if _branch == "dash" or _branch in ["j1", "j2", "j3"] else 80.0, dt) if _t - dt < hit else _to(want, 8.0, 22.0, dt)

	# 剑的二、三、四段自己带走位，见 cg_m1.drive。
	func _blade(dt: float, gone: bool) -> Vector3:
		var pos := player.global_position
		var want := pos if gone else _stick(_toward())
		if _stage == 2:
			if gone:
				return Vector3.ZERO
			if _t - dt < M1.S2_A:
				return _arrive(want, M1.S2_A - _t, 150.0, dt)
			if _t < M1.S2_C - 0.04:
				return _to(_stick(_fwd.rotated(Vector3.UP, 1.9 * smoothstep(M1.S2_A, M1.S2_C - 0.1, _t))), 16.0, 70.0, dt)
			return _to(want, 8.0, 22.0, dt)
		if _stage == 3:
			if _t < 0.18:
				var e := 1.0 - pow(1.0 - clampf(_t / 0.16, 0.0, 1.0), 2.0)
				return _to(_above(_from - _fwd * 1.5 * e + Vector3.UP * 0.9 * e, 0.8), 24.0, 40.0, dt)
			if _t < M1.S3_RIDE:
				if _anchor == Vector3.INF:
					_anchor = pos
				return _to(_anchor, 10.0, 12.0, dt)
			if _t - dt < M1.S3_SLASH:
				if _t - dt < M1.S3_RIDE:
					_anchor = _above(pos + _fwd * 5.0 - Vector3.UP * 0.6, 0.8)
				return _arrive(_anchor if gone else want, M1.S3_SLASH - 0.02 - _t, 150.0, dt)
			return Vector3.ZERO if gone else _to(want, 8.0, 22.0, dt)
		if _t - dt < M1.S4_A:
			return Vector3.ZERO if gone else _arrive(want, M1.S4_A - _t, 80.0, dt)
		if _anchor == Vector3.INF:
			_anchor = pos
		if _t < M1.S4_DIVE:
			var k := 1.0 - pow(1.0 - clampf((_t - M1.S4_A) / (M1.S4_APEX - M1.S4_A), 0.0, 1.0), 2.2)
			return _to(_anchor.lerp(_anchor + Vector3.UP * M1.S4_H - _fwd * 0.5, k), 22.0, 90.0, dt)
		var land := _above(_anchor if gone else want, 0.8)
		return _arrive(land, M1.S4_HIT - 0.01 - _t, 150.0, dt) if _t - dt < M1.S4_HIT else _to(land, 8.0, 22.0, dt)

	# ---- 拳的三招 ----

	func _blitz(dt: float) -> Vector3:
		# 第一拳打空就断。房间只回打中的，等过一个来回还没有就当空了。
		if _t >= 1.16 or (not landed and _id >= 0 and _t > 0.5):
			stop()
			return Vector3.ZERO
		while _n < Riyao.BLZ_N and _t >= Riyao.BLZ_AT + Riyao.BLZ_GAP * float(_n):
			_n += 1
			_play("zy_j1" if _n % 2 == 0 else "zy_j2")
			struck.emit(_toward())
		if _n == Riyao.BLZ_N and _t >= Riyao.BLZ_LAST:
			_n += 1
			_play("zy_end")
		var row := _row_of()
		if row.is_empty():
			return _fwd * 10.0 * _share(0.3, dt) if _id < 0 else Vector3.ZERO
		if _n > Riyao.BLZ_N:
			return Vector3.ZERO
		var at: Vector3 = row[0] - _fwd * float(row[1])
		if _n < Riyao.BLZ_N:
			at = row[0] - _fwd.rotated(Vector3.UP, Riyao.BLZ_ANG[_n]) * float(row[1]) + Vector3.UP * Riyao.BLZ_Y[_n]
			at.y = maxf(at.y, Hero.floor_y(player, at) + 1.0)
		return ((at - player.center()) / maxf(dt, 0.001)).limit_length(190.0)

	func _boom(dt: float) -> Vector3:
		if _t >= 0.62:
			stop()
			return Vector3.ZERO
		if _t - dt >= 0.17:
			return Vector3.ZERO
		return _fwd * 95.0 * _share(0.17, dt) if _row_of().is_empty() else _arrive(_stick(_toward()), 0.17 - _t, 150.0, dt)

	func _plan_sun() -> void:
		var c := _from
		var aim := _aim() if _id >= 0 else c + _fwd * 14.0
		aim = c + (aim - c).limit_length(Riyao.SUN_FAR)
		var g := Hero.floor_y(player, aim)
		_land = Vector3(aim.x, g, aim.z) if aim.y - g < 12.0 else aim - Vector3.UP
		var side := Vector3(_land.x - c.x, 0.0, _land.z - c.z)
		_fwd = side.normalized() if side.length_squared() > 1.0 else _fwd
		# 头顶有东西就少冲一点。
		_apex = c + Vector3.UP * Sun.APEX_H - _fwd * 2.0
		var roof: Vector3 = player.solid_hit(c, _apex, 0.6, 0.5, 0.0)
		if roof != Vector3.INF:
			_apex = c + (_apex - c).normalized() * maxf(c.distance_to(roof) - 2.0, 3.0)

	func _sun(dt: float) -> Vector3:
		if _t >= 3.9:
			stop()
			return Vector3.ZERO
		# 房间的许可到砸地后一步为止，离得特别远、限速下赶不完的用这一小截补完。
		if _t - dt >= Sun.T_HIT + 0.05:
			return Vector3.ZERO
		var want := Sun.path(_t, _from, _apex, _land)
		if _t > Sun.T_DIVE:
			# 原路线越砸越快，最后一截会超过限速，落在后头的路到点就丢了。提早一点加速，砸地那一刻正好到。
			var end := _land + Vector3.UP
			want = end + (want - end).limit_length(240.0 * maxf(Sun.T_HIT - _t, 0.0))
		return ((want - player.center()) / maxf(dt, 0.001)).limit_length(240.0)
