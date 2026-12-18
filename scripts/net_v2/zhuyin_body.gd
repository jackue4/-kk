extends "res://scripts/tt_boss/tb_boss.gd"
## 烛阴龙身的联机镜像。单机的招式编排照跑，位移、朝向和时刻每包对到服务端。
## 选招、算伤、锁血、拆楼的入口在这里逐个关掉，原文件不动。
## 预警圈和弹道只画快照 cues 给出的几何。缺 cues 时不按本机位置猜圈，猜错的圈会把人引进真正的落点。

const Room := preload("res://scripts/net_v2/zhuyin_scene.gd")
const STEP := 0.05            # 服务端模拟步
const LEAD := 0.3             # 两包之间最多按速度外推这么久
const TELEPORT := 260.0       # 快过这个速度（米 / 秒）就是瞬移
const SNAP := 30.0            # 位置差这么多直接跳过去
const STATES := {"rise": S.RISE, "idle": S.IDLE, "attack": S.ATTACK, "shift": S.SHIFT, "ult": S.ULT, "down": S.DOWN}
var rm_mode := ""
var rm_action := ""
var rm_serial := -1
var rm_mark := 0.0            # 当前动作起手对应的本机时刻
var rm_timed := false
var rm_shown := Vector3.ZERO
var _rm_pos := Vector3.ZERO
var _rm_vel := Vector3.ZERO
var _rm_yaw := 0.0
var _rm_now := 0.0            # 估计的服务端当前秒数
var _rm_at := -1.0            # 最近一个位置样本的服务端秒数
var _rm_acc := Vector3.ZERO
var _rm_mean := Vector3.ZERO
var _rm_gap := 0.0
var _rm_near := false
var _rm_start := 0.0          # 当前动作起手的服务端秒数
var _rm_yaw_at := -1.0
var _rm_hang := Vector3.ZERO  # 烬闪连爪：这一次显形的位置
var _rm_hang_i := -1          # 第几次显形，-1 = 还没收到
var _rm_drop := Vector2(-1.0, 9.0)      # 第几次显形，这一次扑下去多少米
var _rm_hidden := false       # 该显形了，但新位置还没到
var _rm_off := Vector3.ZERO   # 显示位置与外推位置的差，几帧内收掉
var _rm_cued := false
var _rm_shaded := false
var _rm_aim: Room.Mark
var rm_cues := {}             # 编号 → [到点步, 节点…]
var _rm_orbs := {}            # 编号 → [节点, 位置, 速度]


func _ready() -> void:
	room_mirror = true
	puppet = true             # 沿用旧镜像的约定：不想招，不自己收大招
	var scene := Room.new().bind(level)
	add_child(scene)
	level = scene
	super()
	wreck.queue_free()
	wreck = null
	roam = INF
	_rm_aim = Room.Mark.new()
	_rm_aim.top_level = true
	add_child(_rm_aim)


func _exit_tree() -> void:
	super()
	TbFx.room_mirror = false


# 服务端没有把人推出龙身的规则，本机推了会和权威位置打架。
func _physics_process(_dt: float) -> void:
	pass


# 动作钟按真实时间走。本机顿帧只停特效，不能让动作落后于服务端。
func _process(delta: float) -> void:
	_rm_now += delta
	if state == S.DORMANT or state == S.DEAD:
		return
	var dt := minf(delta, 0.1)
	if STATES.has(rm_mode):
		state = STATES[rm_mode]
	_t += dt
	_state_t += dt
	_run_jobs()
	_tick_anim(dt)
	match state:
		S.IDLE:
			_tick_mirror(dt)
		S.ATTACK:
			_tick_attack(dt)
		S.SHIFT:
			if _atk_tick_shift.is_valid():
				_atk_tick_shift.call(dt)
		S.DOWN:
			down_left -= dt
		S.ULT:
			_tick_ult(dt)
	_tick_body(dt)
	_place_parts()
	_flash = maxf(_flash - dt * 4.0, 0.0)
	_ov.set_shader_parameter("flash", _flash)
	TbFx.set_hot(heat_goal > 0.5)
	_tick_trail(dt)
	for id: int in _rm_orbs:
		var orb: Array = _rm_orbs[id]
		orb[1] += (orb[2] as Vector3) * dt
		if is_instance_valid(orb[0]):
			(orb[0] as Node3D).global_position = orb[1]


func _tick_mirror(_dt: float) -> void:
	landed = false
	f_face = 1 if phase == 1 else 0
	look_goal = 0.85 if phase == 0 else 0.9


# 一个位置样本，at 是它所属的服务端秒数。快照每 0.2 秒、实体帧约 0.1 秒各来一次，按先后并成一条。
# 速度取相邻样本的差，再用速度的变化估加速度，俯冲和急转才跟得上。given 只在没有可比样本时用。
func room_point(at: float, p: Vector3, given: Vector3, now: float) -> void:
	_rm_now = now
	var gap := at - _rm_at
	if gap < 0.001:
		return
	var near := _rm_at >= 0.0 and gap < 0.21
	var mean := (p - _rm_pos) / gap if near else given
	var acc := Vector3.ZERO
	if near and mean.length() > TELEPORT:
		# 闪袭换位不是飞行，不能按这个速度往前推。
		near = false
		mean = Vector3.ZERO
	elif near and _rm_near:
		acc = ((mean - _rm_mean) / ((gap + _rm_gap) * 0.5)).limit_length(150.0)
	_rm_vel = mean + acc * gap * 0.5 if near else mean
	_rm_acc = acc
	_rm_mean = mean
	_rm_gap = gap
	_rm_near = near
	_rm_at = at
	_rm_pos = p
	if rm_action == "rend":
		var i := _rend_i(at)
		if i >= 0 and at - _rend_from(i) < 0.501:
			if i != _rm_hang_i:
				# 换位距离短时达不到瞬移速度，这里明确清掉，免得顺着换位方向冲出去。
				_rm_vel = Vector3.ZERO
				_rm_acc = Vector3.ZERO
				_rm_mean = Vector3.ZERO
				_rm_near = false
			_rm_hang = p
			_rm_hang_i = i
			if _rm_hidden:
				_rend_show()
	_rm_off = rm_shown - _ahead()
	if _rm_off.length() > (12.0 if rm_action == "rend" else SNAP):
		_rm_off = Vector3.ZERO
		rm_shown = _ahead()
		global_position = rm_shown
		f_vel = _rm_vel


# 烬闪连爪到了第几次显形（0～2，-1 = 还没到第一次），以及那一次的服务端秒数。
func _rend_i(at: float) -> int:
	return clampi(floori((at - _rm_start - 0.299) / 1.2), -1, 2)


func _rend_from(i: int) -> float:
	return _rm_start + 1.2 * i + 0.3


# 服务端此刻应在的位置。样本断了就停在外推上限，不一直飘。
func _ahead() -> Vector3:
	if rm_action == "rend":
		# 显形后定住 0.5 秒，再沿身前 0.28 秒扑出 68 米、落 9 米，先快后慢。路线固定，直接照式子走，外推跟不上这个速度。
		# 目标很高时显形点被限高压住，落差变小甚至往上扑，按快照里的目标高度算。朝向还没更新时方向不定，退回外推。
		var i := _rend_i(_rm_now)
		var from := _rend_from(i)
		if i >= 0 and i == _rm_hang_i and _rm_yaw_at > from - 0.001 and _rm_now < from + 0.9 \
				and (int(_rm_drop.x) == i or _rm_hang.y < tower.y + FLY_CEIL - CEIL_BAND - 0.1):
			var u := clampf((_rm_now - from - 0.5) / 0.28, 0.0, 1.0)
			return _rm_hang + Vector3(-sin(_rm_yaw) * 68.0, -(_rm_drop.y if int(_rm_drop.x) == i else 9.0), -cos(_rm_yaw) * 68.0) * u * (2.0 - u)
	var t := clampf(_rm_now - _rm_at, 0.0, LEAD)
	return _rm_pos + _rm_vel * t + _rm_acc * (0.5 * t * t)


# 把显示位置当作一条停在原地的航线交给单机飞行层，俯仰、侧倾、振翅和材质都由它照旧算。
func _tick_body(dt: float) -> void:
	_rm_off *= exp(-30.0 * dt)
	rm_shown = _ahead() + _rm_off
	var at := rm_shown
	_trk = func(_u: float) -> Vector3: return at
	_trk_t = 0.0
	_trk_len = 1.0e9
	_trk_done = Callable()
	var y0 := _yaw
	super(dt)
	# 甩尾一圈只要半秒，包间采样会混叠，那一圈由本机转完再对齐。
	if _spin_left <= 0.0:
		_yaw = lerp_angle(y0, _rm_yaw, 1.0 - exp(-14.0 * dt))
		rotation.y = _yaw


func fly_to(_p: Vector3, _spd := -1.0, _acc := -1.0) -> void:
	pass


func fly_stop() -> void:
	pass


# 航线不走，落地这类到点回调仍按原时长触发。
func fly_track(_fn: Callable, dur: float, _kind := 1, done := Callable()) -> void:
	if done.is_valid():
		_at(maxf(dur, 0.05), done)


func _face_player(snap: bool) -> void:
	_yaw_goal = _rm_yaw
	if snap:
		_yaw = _rm_yaw
		rotation.y = _yaw

# ---------- 服务端结算的部分全部关掉 ----------


func _hit(_tag: String, _info: Dictionary, _from: Vector3) -> bool:
	return false


func _blast(_p: Vector3, _r: float, _power: float, _dir: Vector3, _quiet: bool) -> void:
	pass


func _trench(_a: Vector3, _b: Vector3, _r: float, _power: float) -> void:
	pass


# 以下落点取自目标的瞬时位置或随机数，本机推不出来，只由 cues 画。
func _meteor(_p: Vector3, _r: float, _fall_s: float, _tag: String, _dmg: float) -> void:
	pass


func _explode(_p: Vector3, _r: float, _tag: String, _dmg: float, _burn := 5.0, _hh := 9.0, _launch := "up", _power := 2.4) -> void:
	pass


func _pillar(_p: Vector3, _r: float, _tag: String, _dmg: float, _top := 70.0) -> void:
	pass


func _rift(_from: Vector3, _dir: Vector3, _len: float, _tag: String) -> void:
	pass


func _air_rift(_from: Vector3, _dir: Vector3, _len: float, _tag: String) -> void:
	pass


func _zone_disc(_p: Vector3, _r: float, _life: float) -> void:
	pass


func _feather_fan(_cnt: int, _row: int, _delay: float, _tag: String) -> void:
	pass


# 从龙嘴往下烧出来的火带跟着权威位置走，没有 cues 时保留画面。
func _zone_strip(a: Vector3, b: Vector3, w: float, life: float) -> void:
	if not _rm_cued:
		TbFx.burn_strip(a, b, w, life)


# 陨星砸地和焚天长啸的圆心就是龙脚下，可以照画。别的圆心取自目标。
func _shock(c: Vector3, r0: float, v: float, _tag: String, h := 3.6, _dmg := 14.0, life := 1.15) -> void:
	if not _rm_cued and (atk == "dive" or state == S.SHIFT):
		TbFx.wave(c, r0, v, h, life)


func _dive_land(_l: Vector3, r: float) -> void:
	super(over(global_position.x, global_position.z, 0.0), r)


func _lob_one(_i: int) -> void:
	auto_anim = false
	jaw_goal = 1.0
	_at(0.2, func() -> void: jaw_goal = 0.25)
	_play(A_HOP, 1.3, 0.08)
	_at(0.42, func() -> void:
		if atk == "lob":
			_loop_play(A_HOVER, 1.0, 0.2))
	Sfx.play("boss_td_fireball", 1.0)
	TbFx.flare(mouth_pos(), 2.0, 3)


func _homing(_i: int, _tag: String) -> void:
	jaw_goal = 1.0
	_at(0.1, func() -> void: jaw_goal = 0.4)
	TbFx.flare(mouth_pos(), 1.5, 2)
	Sfx.play("boss_td_fireball", -3.0, 1.15)


# 显形点和扑向由服务端瞬移后的位置、朝向给出，锁定点固定在身前 42 米。
func _rend_appear(i: int, _tag: String) -> void:
	wing_lift_goal = 0.6
	jaw_goal = 0.8
	look_goal = 1.0
	# 新位置没到就先不现身，免得在旧地方闪一下，引玩家打空。
	if _rm_hang_i == i:
		_rend_show()
	else:
		_rm_hidden = true
	Sfx.play("fj_warn", -2.0, 0.9)
	_at(0.5, func() -> void:
		if _rm_hidden:
			_rend_show()
		wing_lift_goal = -0.3
		jaw_goal = 0.2
		var d := Vector3(-sin(_rm_yaw), 0.0, -cos(_rm_yaw))
		TbFx.claw(body_center() + d * 14.0, d, d.cross(Vector3.UP) * (1.0 if i % 2 == 0 else -1.0), 6.5)
		Sfx.play("boss_td_claw", 4.0, 1.1)
		_cam(global_position, 0.35))


func _rend_show() -> void:
	_rm_hidden = false
	_m.visible = true
	TbFx.boom(_rm_pos + Vector3.UP * PIVOT.y * s, 14.0)


# 断翼只碎翼。坠地由下一段服务端状态触发，避免本机先倒一次。
func _on_part_broken(p: BkPart) -> void:
	if p.part == "suncore":
		super(p)
		return
	TbFx.shards(p.global_position, 2.6, 10 if mobile else 20, 1.3)
	TbFx.burst(p.global_position, 10.0, false)


# 大招时刻每包都会校正，跨过门槛的判断可能漏掉，改由 shadeAt 触发。
func _shade_preview(_dur: float) -> void:
	pass


func _cancel() -> void:
	super()
	_drop_cues()

# ---------- 快照 ----------


# now 是估计的服务端当前秒数，不是本包的步号。包在路上耽搁的时间要补上，否则预警会跟着晚。
func room_sync(d: Dictionary, tick: int, now: float, prey: Node3D) -> void:
	var join := rm_mode == ""
	var mode := str(d.state)
	var act := str(d.get("action", ""))
	var late := maxf(0.0, now - float(d.started) * STEP - (0.05 if mode == "rise" else 0.0))
	_rm_yaw = float(d.yaw)
	_rm_yaw_at = tick * STEP
	_rm_start = float(d.started) * STEP
	rm_action = act
	if int(d.serial) != rm_serial:
		_rm_hang_i = -1
		_rm_drop = Vector2(-1.0, 9.0)
		_rm_hidden = false
	if join:
		rm_shown = Room.v3(d.position)
		global_position = rm_shown
		_yaw = _rm_yaw
	room_point(tick * STEP, Room.v3(d.position), Room.v3(d.velocity), now)
	_aim(d, prey)
	if join and mode != "rise":
		rise(_rm_pos)
		finish_rise()
	max_hp = maxf(float(d.maxHp), 1.0)
	if float(d.hp) < hp and not join:
		_flash = maxf(_flash, 0.5)
	hp = float(d.hp)
	_rm_cued = d.has("cues")
	for row: Dictionary in d.parts:
		if parts.has(row.name) and float((parts[row.name] as BkPart).own_max) > 0.0:
			_sync_part(parts[row.name], float(row.hp), join)
	if mode != "shift":
		_adopt(d)
	if mode != rm_mode or int(d.serial) != rm_serial:
		_perform(mode, act, d, late)
	elif rm_timed:
		# now 已滤掉网络抖动，落后就立刻补齐，超前才拨回。
		var want := rm_mark + late
		if want > _t + 0.001:
			_skip(want)
		elif want < _t - 0.05:
			_t = want
	tower_cut = bool(d.towerCut)
	if mode == "ult":
		_ult_t = late
		ult_left = maxf(ULT_LEN - late, 0.0)
		cores_left = 0
		for row: Dictionary in d.parts:
			if str(row.name) != "suncore" or int(row.index) >= _cores.size():
				continue
			cores_left += 1
			_sync_part(_cores[int(row.index)][0], float(row.hp), join)
		if int(d.shadeAt) > 0 and now >= float(d.shadeAt) * STEP and not _rm_shaded:
			_rm_shaded = true
			super._shade_preview(ULT_LEN - late + 0.9)
	visible = mode != "removed"
	if _rm_cued:
		_draw_cues(d.cues, now / STEP)


func _aim(d: Dictionary, prey: Node3D) -> void:
	var row: Variant = d.get("prey")
	if row is Array and row.size() == 6:
		_rm_aim.global_position = Vector3(row[0], row[1], row[2])
		_rm_aim.velocity = Vector3(row[3], row[4], row[5])
		# 扑向的落点只在显形那一刻锁定一次，后面目标再动也不改。人身中心比脚点高 1.05 米，落点在中心下方 9 米。
		if rm_action == "rend" and _rm_hang_i >= 0 and _rm_hang_i != int(_rm_drop.x):
			var top := tower.y + FLY_CEIL - CEIL_BAND
			var y := float(row[1]) + 1.05 - 9.0
			if y > top:
				y = top + CEIL_BAND * (1.0 - exp(-(y - top) / CEIL_BAND))      # 同 _soft_top，限高处压成平缓的弧
			_rm_drop = Vector2(_rm_hang_i, 9.0 if _rm_hang.y < top - 0.1 else _rm_hang.y - y)
	elif is_instance_valid(prey):
		target = prey
		return
	else:
		var at := _rm_pos + Vector3(-sin(_rm_yaw), 0.0, -cos(_rm_yaw)) * DUEL_R
		_rm_aim.global_position = over(at.x, at.z, 0.0)
		_rm_aim.velocity = Vector3.ZERO
	target = _rm_aim


func _sync_part(p: BkPart, left: float, silent: bool) -> void:
	p.own_max = max_hp * (CORE_HP if p.part == "suncore" else WING_HP)
	p.own_hp = left
	if left > 0.0 or p.broken:
		if left <= 0.0 and p.part == "suncore":
			cores_left -= 1
		return
	if silent:
		p.broken = true
		p.set_foe(false)
		if p.part == "suncore":
			cores_left -= 1
	else:
		_break_part(p)


# 掉了转阶段的包，或中途进来：直接换到这一阶的样子，不补播转场。
func _adopt(d: Dictionary) -> void:
	if int(d.phase) != phase:
		phase = int(d.phase)
		phase_changed.emit(phase)
	if phase == 1 and bool(d.skyLit) and not sky_lit:
		sky_lit = true
		_dcall("sky_ignite", [Vector3(-0.45, 0.78, 0.43), 0.0, true])
	if phase == 2:
		heat_goal = 1.0


func _perform(mode: String, act: String, d: Dictionary, late: float) -> void:
	var was := rm_mode
	rm_mode = mode
	rm_serial = int(d.serial)
	rm_timed = mode not in ["idle", "dead", "removed"]
	# 十五招的预警取自本机猜的落点，一律不画。转阶段和大招的预警只由龙和塔决定，照画。
	if rm_timed:
		TbFx.room_mirror = mode == "attack" and act != "nova"
	if was == "ult" and act != "nova" and mode not in ["down", "dying"]:
		_cancel()
		_free_cores()
		if is_instance_valid(_sun):
			_sun.queue_free()
		_sun = null
		ult_state.emit(false)
	if mode == "idle":
		state = S.IDLE
		atk = ""
		return
	if mode == "dead" or mode == "removed":
		_m.visible = false
		state = S.DEAD
		return
	# 从起手那一刻开始排，再把已经过去的部分补完。
	var now := _t
	var old := _live_fx.duplicate()
	rm_mark = now - late
	_t = rm_mark
	match mode:
		"rise":
			super.intro_begin(_rm_pos)
		"attack":
			if act == "nova":
				_ult_end(false)
			else:
				_net_go = true
				if act == "ring":
					_ring(d.get("cues", []))
				else:
					attack(act)
				_net_go = false
		"shift":
			ult_done = true       # 转场末尾的自动接大招关掉
			_shift(int(d.phase))
		"ult":
			_rm_shaded = false
			_net_go = true
			attack("ult")
			_net_go = false
		"down":
			if was == "ult":
				_ult_end(true)
			else:
				_down(maxf((float(d.until) - float(d.started)) * STEP - 0.75, 1.0))
		"dying":
			_die()
	_age_fx(old, late)
	_skip(now)


# 火狱环的火墙由单机招式画，圆心、起始角和转向换成服务端给的。中途加入时入圈时刻会有偏差。
func _ring(rows: Array) -> void:
	var here := global_position
	for row: Array in rows:
		if str(row[0]) == "wall":
			var c := Vector3(row[1], row[2], row[3])
			var far := maxf(_hd(here, c), 1.0)
			_rm_aim.global_position = c
			target = _rm_aim
			_orb_dir = signf(float(row[5]))
			global_position = Vector3(c.x + cos(float(row[4])) * far, here.y, c.z + sin(float(row[4])) * far)
	attack("ring")
	global_position = here


# 导演的登场节点也会叫它。起手时刻由快照定，这里不能重来一遍。
func intro_begin(_at_pos: Vector3) -> void:
	pass


func _skip(to: float) -> void:
	while true:
		var best := -1
		for i in _jobs.size():
			if float(_jobs[i][0]) <= to and (best < 0 or float(_jobs[i][0]) < float(_jobs[best][0])):
				best = i
		if best < 0:
			break
		var job: Array = _jobs[best]
		_jobs.remove_at(best)
		_t = maxf(_t, float(job[0]))
		var old := _live_fx.duplicate()
		(job[1] as Callable).call()
		_age_fx(old, to - _t)
	_t = maxf(_t, to)


# 补播时才建出来的倒计时圈要从当时的进度接着走。
func _age_fx(old: Array, late: float) -> void:
	if late <= 0.0:
		return
	for n: Variant in _live_fx:
		if is_instance_valid(n) and not old.has(n) and (n as Node).get("t") != null:
			(n as Node).set("t", float((n as Node).get("t")) + late)

# ---------- 服务端几何 ----------
# 快照 dragon.cues 的行格式，PF-59c7 照此下发。前九格与渊瞳的 marks 相同，多出起始步、编号和两格附加量：
#   [类别, ax, ay, az, bx, by, bz, 半径, 到点步, 起始步, 编号, 附加 1, 附加 2]
#   disk / pillar  a 为贴地圆心，到点炸开 / 冲起火柱
#   air            半空圆柱，a 为下沿圆心，b 为上沿圆心，到点在中间炸开
#   line           a 到 b 的瞄准线，半径为线宽
#   ball           a 飞到 b 的火球，附加 1 为拱高
#   wave           a 为圆心往外扩，半径为起始半径，附加为速度、高
#   zone           a 到 b 烧着的地面，两点相同就是圆
#   orb            追踪火球，a 为当前位置，b 为速度，每包都给，不给了就是炸了
#   wall           火狱环，a 为圆心，b 依次是起始角、带方向的弧度、墙高，附加为入圈、绕圈、收拢秒数，由 _ring 取用
# 编号只画一次，重发和乱序不叠圈。


func _draw_cues(rows: Array, tick: float) -> void:
	var keep := TbFx.room_mirror
	TbFx.room_mirror = false
	var live := {}
	for row: Array in rows:
		var kind := str(row[0])
		var a := Vector3(row[1], row[2], row[3])
		var b := Vector3(row[4], row[5], row[6])
		var r := float(row[7])
		var left := (float(row[8]) - tick) * STEP
		var age := maxf((tick - float(row[9])) * STEP, 0.0)
		var id := int(row[10])
		if kind == "orb":
			live[id] = true
			if _rm_orbs.has(id):
				_rm_orbs[id][1] = a
				_rm_orbs[id][2] = b
			else:
				_rm_orbs[id] = [TbFx.fireball(1.7, a), a, b]
			continue
		if rm_cues.has(id) or left <= 0.0:
			continue
		var nodes: Array = [float(row[8])]
		rm_cues[id] = nodes
		match kind:
			"disk", "pillar":
				nodes.append(TbFx.tele(a, r, left))
				_at(left, func() -> void: _cue_burst(a, r, kind))
			"air":
				nodes.append(TbFx.warn_cyl(a, r, a.y, b.y, left))
				_at(left, func() -> void: _cue_burst((a + b) * 0.5, r, kind))
			"line":
				nodes.append(TbFx.aim_line(a, b, left, r))
			"ball":
				nodes.append(_cue_ball(a, b, float(row[11]), r, age, left))
			"wave":
				TbFx.wave(a, r + float(row[11]) * age, float(row[11]), float(row[12]), left)
			"zone":
				if a.distance_to(b) < 0.1:
					TbFx.burn_disc(a, r, left)
				else:
					TbFx.burn_strip(a, b, r * 2.0, left)
	TbFx.room_mirror = keep
	for id: int in _rm_orbs.keys():
		if not live.has(id):
			_drop_orb(id, true)
	for id: int in rm_cues.keys():
		if float(rm_cues[id][0]) < tick - 100:
			rm_cues.erase(id)


func _cue_burst(p: Vector3, r: float, kind: String) -> void:
	if kind == "pillar":
		TbFx.pillar(p, r * 1.6, 70.0, true)
	TbFx.burst(p, r * 0.8, kind != "air")
	Sfx.play_at("boss_td_firewall" if kind == "pillar" else "boss_td_fire_hit", p, 0.0, 1.0, 35.0, 240.0)
	_cam(p, 0.22)


func _cue_ball(a: Vector3, b: Vector3, arc: float, r: float, age: float, left: float) -> Node3D:
	var ball := TbFx.fireball(r, a)
	var ref: WeakRef = weakref(ball)
	BkFx.run(left, func(nd: Node3D, t: float, _dt: float) -> void:
		var n := ref.get_ref() as Node3D
		if n == null:
			nd.queue_free()
			return
		var u := clampf((age + t) / (age + left), 0.0, 1.0)
		n.global_position = a.lerp(b, u) + Vector3.UP * arc * 4.0 * u * (1.0 - u))
	_at(left, func() -> void:
		var n := ref.get_ref() as Node3D
		if n != null:
			n.queue_free())
	return ball


func _drop_orb(id: int, burst_it: bool) -> void:
	var orb: Array = _rm_orbs[id]
	_rm_orbs.erase(id)
	if is_instance_valid(orb[0]):
		(orb[0] as Node).queue_free()
	if burst_it:
		_cue_burst(orb[1], 5.5, "air")


# 服务端转阶段、坠地和击败会取消没落下的招，圈要一起收。烧着的地面不收。
func _drop_cues() -> void:
	for id: int in rm_cues:
		for n: Variant in (rm_cues[id] as Array).slice(1):
			if is_instance_valid(n):
				(n as Node).queue_free()
	for id: int in _rm_orbs.keys():
		_drop_orb(id, false)
