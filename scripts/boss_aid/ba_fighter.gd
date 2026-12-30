extends "res://scripts/brawl/brawl_fighter.gd"
## Boss 助战（BA-01，2026-12-15）：来帮忙打 Boss 的一位 AI。负责人：「ai 的智能程度要跟真人一样，能打，真人感强，不要太呆滞了」。
## 身子 / 招式回放（真人录的片段）照用万仙乱斗的 brawl_fighter；脑子在这里重写成「打大 Boss」的：
## · 走位：每人一种打法（贴脸 / 远程 / 绕背 / 护人），一直在换位置、变向、忽高忽低，冲刺有惯性，不站桩；
## · 出手：一次想好一套连招（拉近 → 短连 → 挑 → 技能；吃下传承就把四招轮着打；觉醒了攒着放终结），连招中间会挪位置，破绽时全交；
## · 躲招：看得见的预警圈 / 横扫 / 冲击波（ba_threat）过一段反应时间才躲，会贪刀、会看漏、会算错 —— 躲不掉就挨一下被打飞，能受身；
## · 残血会撤到远处回一口再回来；倒下了过几秒从远处飞回来。
## 伤害不自己算：打中了交给队伍 director.deal()（ba_squad 按 Boss 总血分配）。永远不碰主角。
## 联机：puppet = 别人机器上算的那位，这边照状态包走位、照「出招」消息把同一段片段在本机放一遍。
## 故意不写 class_name。

const Threat := preload("res://scripts/boss_aid/ba_threat.gd")

# 接在基类 M 枚举后面的几种状态（基类的 match 不认识就什么都不做）
const EVADE := 20
const REST := 21
const LEAVE := 22

enum Style { RUSH, RANGE, GHOST, GUARD }

static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")

var ally := true                 # raid_mob.sim_damage 读：自己人，打死的怪算主角这边的
var puppet := false
var style := Style.RUSH
var skill := 0.8                 # 身手：看漏 / 算错的概率 = 1 - skill
var greed := 0.4                 # 贪刀：越大越晚才躲
var react := 0.3                 # 反应时间（秒）
var flank := 0.0                 # 站位偏向（和别人错开）
var dodged := 0
var eaten := 0
var say_cd := 0.0

var _ang := 0.0
var _goal := Vector3.ZERO
var _goal_t := 0.0
var _dist := 5.0
var _lift := 0.0
var _plan: Array = []            # 想好的一套：[[招名, 英雄的?], ...]
var _seen := {}                  # 危险区 id → 我几时反应过来
var _sense_t := 0.0
var _ifr := 0.0
var _ev_to := Vector3.ZERO
var _ev_spd := 60.0
var _rest_t := 0.0
var _rest_fx := 0.0
var _ghost_at := -1.0            # 片段里没录到命中的技能：放到一半时算一下
var _fv := Vector3.ZERO          # 打的那个部位的速度（Boss 在走 / 在飞，跟着它）
var _bul := Vector3.ZERO         # 弹幕要往哪边让（ba_squad 填）
var off_view := false            # 整个人在画面外（ba_squad 每帧记，手机 / 网页才用）
var _owe := 0.0                  # 跳过的那几帧攒下的时间
var _glide := false
var _seg := 0.1                  # 这一段位移算了多久、算的那一帧自己占多久
var _lead := 0.0
var _from := Vector3.ZERO
var in_wall := false             # 上次查的时候陷在楼里、是第几帧查的（ba_squad.unstick 记）
var wall_f := -9
var _goal_fy := 0.0              # 站位那一点的地面
var _goal_f := -9                # 上次问那一点是第几帧
var _arc := 0.0
var _teched := false
var _cast_n := 0
# 镜像
var _np := Vector3.ZERO
var _nv := Vector3.ZERO
var _ny := 0.0
var _n_age := 0.0
var _n_cast := false
var _net_pn := -1


func _ready() -> void:
	super()
	mate = true
	for g: String in ["air_foes", "swordsmen", "brawl_fighters"]:
		remove_from_group(g)      # 自己人：主角的招锁不到、打不着
	_refresh()


func _refresh() -> void:
	if _tag == null:
		return
	# 和真玩家的名牌一个写法（remote_player._refresh：名字 · 境界）；传承看招式和外形就知道，不写
	_tag.text = display_name if _tag_far else "%s · %s" % [display_name, realm_tag(realm_idx, lv)]
	_tag.modulate = UiStyle.JADE.lightened(0.6)      # 头顶条 12-17 删了（见 brawl_fighter._ready），这里不再给它上色


func is_hostile() -> bool:
	return false


func air_hit(_attacker: Node3D, _info: Dictionary) -> int:
	return -1


func receive_hit(_attacker: Node3D, _info: Dictionary) -> int:
	return -1


func _hit_player(_units: float, _dir: Vector3, _kb: float, _lift: float) -> void:
	pass


func on_threat(_src: Node3D, _dur: float, _act := "") -> void:
	pass


func _foe_ok() -> bool:
	return foe != null and is_instance_valid(foe) and foe.is_inside_tree() and bool(director.call(&"ok", foe))


func _victim_ok() -> bool:
	return _cfoe != null and is_instance_valid(_cfoe) and _cfoe.is_inside_tree() and bool(director.call(&"ok", _cfoe))


func _me() -> Vector3:
	return sp + Vector3(0.0, BODY_Y, 0.0)


var _gy_f := -1
var _gy_v := 0.0

func _ground_y() -> float:
	var fr := Engine.get_process_frames()
	# 手机：离地还有八米以上，三帧问一次
	if fr != _gy_f and not (_lean and _gy_f >= 0 and fr - _gy_f < 3 and sp.y - _gy_v > 8.0):
		_gy_f = fr
		_gy_v = float(director.call(&"floor_y", sp))
	return _gy_v


## 打大家伙打的是表皮：朝着我这一侧的身体表面
func _foe_center() -> Vector3:
	return director.call(&"surface", foe, _me()) if _foe_ok() else _me()


func _say(kind: String) -> void:
	if say_cd > 0.0 or puppet:
		return
	if bool(director.call("say", self, kind)):
		say_cd = randf_range(25.0, 50.0)


func _air() -> bool:
	return sp.y - _ground_y() > 0.5


# ====================================================================
# 每帧
# ====================================================================

## 手机 / 网页：画面外的、三十米外的三帧算一次（姿势本来也是三帧摆一次），攒下的时间一起给。
## 画面里的中间两帧不停在原地：身子从刚才的位置按时间匀着滑到算好的位置。攒太久会丢时间（基类一次最多认 0.1 秒），到点就提前算
func _process(dt: float) -> void:
	_owe += dt
	if not _lean or not (off_view or lod >= 2):
		var one := _owe
		_owe = 0.0
		_glide = false
		super(one)
		return
	if (Engine.get_process_frames() + bid) % 3 != 0 and _owe < 0.067:
		if _glide:
			_slide(minf(_owe + _lead, _seg) / _seg)
		return
	_seg = maxf(_owe, 0.001)
	_lead = dt
	_owe = 0.0
	_from = global_position
	super(_seg)
	_glide = visible and not off_view and mode != M.GONE and _from.distance_squared_to(sp) < 150.0
	if _glide:
		_slide(minf(_lead, _seg) / _seg)


func _slide(k: float) -> void:
	var to := _from.lerp(sp, k)
	if _streak.visible and _streak.top_level:
		_streak.global_position += to - global_position
	global_position = to


func _brain(dt: float) -> void:
	say_cd -= dt
	if puppet:
		_brain_net(dt)
		return
	_ifr -= dt
	if is_alive() and mode != REST:
		hp = minf(hp + 1.1 * dt, 100.0)
	if _foe_ok():
		_fv = director.call(&"foe_vel", foe)
	_sense(dt)
	var was := int(mode)
	super(dt)
	var d2 := dt * (0.1 if _hs > 0.0 else 1.0)
	if int(mode) == was:
		match was:
			EVADE:
				_tick_evade(d2)
			REST:
				_tick_rest(d2)
			LEAVE:
				_tick_leave(d2)
	_post(dt)


## 收尾：别陷进地里 / 楼里 / Boss 身子里；状态位（远远飞过来 = 超人式飞行，近身打 = 空战架势，落地 = 走跑）
func _post(dt: float) -> void:
	if mode == M.GONE or mode == M.ENTER or (mode == LEAVE and _rest_t <= 0.0):
		_st = 2
		return
	var fy := _ground_y()
	if sp.y < fy:
		sp.y = fy
		sv.y = maxf(sv.y, 0.0)
	if mode != M.DEAD:
		sp = director.call(&"unstick", sp, dt, self)
	if mode != M.CAST:
		var fast := sv.length() > 34.0 and (mode == M.CHASE or mode == EVADE or mode == REST)
		_st = 2 if fast else (3 if sp.y - fy > 0.5 else 0)


func _turn_to(to: Vector3, dt: float, k := 11.0) -> void:
	var d := to - _me()
	if Vector2(d.x, d.z).length_squared() > 0.04:
		syaw = lerp_angle(syaw, _yaw_of(d), 1.0 - exp(-k * dt))


## 有惯性的走位：加速度封顶，到跟前自己收速
func _steer(dt: float, goal: Vector3, vmax: float, acc: float) -> float:
	var to := goal - sp
	var d := to.length()
	var want := to / d * minf(vmax, d * 4.0) if d > 0.05 else Vector3.ZERO
	sv = sv.move_toward(want + _fv * 0.9, acc * dt)
	sp += sv * dt
	return d


# ====================================================================
# 进场 / 退场
# ====================================================================

func enter(from: Vector3, to: Vector3) -> void:
	super(from, to)
	_plan.clear()
	_seen.clear()
	_arc = randf_range(-1.0, 1.0)
	_ang = atan2(to.z - from.z, to.x - from.x) + PI + randf_range(-0.6, 0.6)
	fruit_cd = randf_range(0.0, 9.0)
	meter = randf_range(0.0, 60.0)
	# 一开始不是直直冲着落点：先偏一点，飞着飞着兜过来
	sv = (to - from).normalized().rotated(Vector3.UP, _arc * 0.5) * 95.0
	_st = 2


func _tick_enter(dt: float) -> void:
	var to := _enter_to - sp
	var d := to.length()
	if d < 5.0 or _mt > 9.0:
		_arrive()
		return
	var spd := clampf(d * 1.5, 26.0, 115.0)
	var dir := sv.normalized() if sv.length_squared() > 1.0 else to / d
	# 转弯有限度，越近越准
	var k := 1.0 - exp(-(1.3 + 60.0 / maxf(d, 8.0)) * dt)
	dir = dir.slerp(to / d, k).normalized() if dir.dot(to / d) > -0.98 else to / d
	sv = dir * spd
	sp += sv * dt
	var fy := _ground_y()
	if sp.y < fy + 6.0 and d > 30.0:
		sp.y = lerpf(sp.y, fy + 6.0, 1.0 - exp(-6.0 * dt))      # 赶路时别擦着楼顶
	syaw = lerp_angle(syaw, _yaw_of(sv), 1.0 - exp(-10.0 * dt))


## 到了：急刹一下，然后各人各样 —— 大半直接冲上去打，有的先吃下传承，有的先绕着看一眼
func _arrive() -> void:
	_set_mode(M.SEEK)
	if fx_d < 90.0:
		Vfx.shockwave(center(), sv.normalized() if sv.length() > 1.0 else Vector3.UP, Color.WHITE.lerp(qi, 0.4), 1.5)
	_pose_to("f_idle")
	sv *= 0.35
	if randf() < 0.3:
		_say("come")
	foe = director.call("pick_foe", self)
	if not _foe_ok():
		return
	var r := randf()
	if r < 0.3 and inh != "":
		var ec := _iclip("eat")
		if not ec.is_empty():
			_start_clip(ec, foe)
			return
	if r < 0.8:
		_make_plan(true)
		_go_next()
		return
	_to_duel(randf_range(0.2, 0.7))


## 打完了：在附近晃一会儿（各看各的、去 Boss 倒下的地方转转、站着歇口气），再各走各的
func leave(after: float) -> void:
	if mode == M.GONE or mode == M.DEAD or mode == LEAVE:
		return
	if mode == M.CAST:
		_clip = {}
	foe = null
	_plan.clear()
	_set_mode(LEAVE)
	_pose_to("f_idle")
	_rest_t = after
	_lv_to = sp
	_lv_t = randf_range(0.2, 1.6)
	var a := randf() * TAU
	_goal = sp + Vector3(cos(a), 0.32, sin(a)) * 420.0


var _lv_to := Vector3.ZERO       # 晃悠的下一个落脚点
var _lv_t := 0.0                 # 还在原地站几秒
var _lv_stuck := 0.0

func _tick_leave(dt: float) -> void:
	_rest_t -= dt
	if _rest_t > 0.0:
		_fv = Vector3.ZERO
		var fy := _ground_y()
		if sp.y - fy > 0.6:      # 还在半空：先落下来
			_lv_to = Vector3(sp.x, fy, sp.z)
			_steer(dt, Vector3(sp.x, maxf(fy + 0.2, sp.y - 6.0), sp.z), 14.0, 40.0)
			return
		var flat := Vector2(_lv_to.x - sp.x, _lv_to.z - sp.z)
		if flat.length() > 1.0:
			_steer(dt, Vector3(_lv_to.x, fy, _lv_to.z), 7.5, 30.0)
			_turn_to(_lv_to + Vector3.UP, dt, 7.0)
			if sv.length() < 0.4:      # 被挡住了：算走到
				_lv_stuck += dt
				if _lv_stuck > 0.8:
					_lv_to = sp
			else:
				_lv_stuck = 0.0
			return
		sv = sv.move_toward(Vector3.ZERO, 40.0 * dt)
		_lv_t -= dt
		if _lv_t <= 0.0:
			_lv_t = randf_range(0.8, 3.5)
			_lv_stuck = 0.0
			var c: Vector3 = director.call("boss_pos")
			var b := randf() * TAU
			var pt := sp.lerp(c, randf_range(0.1, 0.5)) + Vector3(cos(b), 0.0, sin(b)) * randf_range(3.0, 10.0)
			if absf(float(director.call("floor_y", pt + Vector3.UP * 2.0)) - fy) < 3.0:      # 别往楼顶 / 桥外走
				_lv_to = pt
		return
	if _praw != "f_rush":
		_pose_to("f_rush")
		if fx_d < 90.0:
			Vfx.launch_ring(center(), (_goal - sp).normalized(), qi, 1.4)
	var to := _goal - sp
	sv = sv.move_toward(to.normalized() * 105.0, 90.0 * dt)
	sp += sv * dt
	syaw = lerp_angle(syaw, _yaw_of(sv), 1.0 - exp(-6.0 * dt))
	if _rest_t < -4.5:
		_set_mode(M.GONE)
		_respawn = INF


# ====================================================================
# 走位
# ====================================================================

func _tick_seek(dt: float) -> void:
	_fv = Vector3.ZERO
	_steer(dt, sp + Vector3(sin(_mt * 1.3 + float(bid)), 0.4 * sin(_mt * 2.1), cos(_mt * 1.1)) * 2.0, 8.0, 40.0)
	if _think > 0.0:
		return
	_think = randf_range(0.12, 0.35)
	foe = director.call("pick_foe", self)
	if _foe_ok():
		_set_mode(M.CHASE)


func _to_duel(think: float) -> void:
	_set_mode(M.DUEL)
	_goal_f = -9
	_think = think
	_goal_t = 0.0


func _tick_chase(dt: float) -> void:
	if not _foe_ok():
		foe = null
		_set_mode(M.SEEK)
		return
	var fc := _foe_center()
	var d := fc.distance_to(_me())
	var near := maxf(_dist + 4.0, 12.0)
	if d < near:
		if _praw == "f_rush":
			_pose_to("f_idle")
		if not _plan.is_empty():
			_go_next()
		else:
			_to_duel(randf_range(0.05, 0.3))
		return
	var away := (_me() - fc).normalized()
	var goal := fc + away * _dist - Vector3(0.0, BODY_Y, 0.0)
	goal += away.cross(Vector3.UP) * sin(_mt * 2.2 + float(bid)) * minf(d * 0.12, 7.0)      # 不走直线
	_steer(dt, goal, 74.0 if d > 40.0 else 46.0, 120.0)
	syaw = lerp_angle(syaw, _yaw_of(sv), 1.0 - exp(-9.0 * dt))
	if d > 24.0 and _praw != "f_rush":
		_pose_to("f_rush")
	# 远程的边追边打
	if style == Style.RANGE and d < 34.0 and _think <= 0.0:
		_think = randf_range(0.5, 1.1)
		_make_plan(false)
		_go_next()


## 换一个站位：打法不同站法不同；角度慢慢往一边绕，偶尔反向 / 大幅换边
func _new_goal() -> void:
	_goal_t = randf_range(0.45, 1.35)
	_goal_f = -9
	var boss_yaw := float(director.call("boss_yaw"))
	if randf() < 0.25:
		_orbit = -_orbit
	_ang += _orbit * randf_range(0.18, 0.6)
	match style:
		Style.RUSH:
			_dist = randf_range(2.2, 6.0)
			if randf() < 0.2:
				_dist = randf_range(8.0, 13.0)       # 拉开找机会
		Style.RANGE:
			_dist = randf_range(12.0, 23.0)
		Style.GHOST:
			_dist = randf_range(2.5, 7.0)
			# 绕到它背后：角度往背面拉
			var back := PI * 0.5 - boss_yaw + flank * 0.5      # Boss 面朝 (-sin, -cos)，背后方向的 atan2(z, x)
			_ang = lerp_angle(_ang, back, 0.55)
		Style.GUARD:
			_dist = randf_range(5.0, 11.0)
			if player != null and is_instance_valid(player) and not player.dead and _foe_ok():
				var pv := player.global_position - foe.global_position
				_ang = lerp_angle(_ang, atan2(pv.z, pv.x) + flank * 0.7, 0.6)
	# 大半时间留在镜头看得见的那一侧打（绕背的少一点也绕）：主角抬眼就看得到队友在干什么
	if randf() < (0.35 if style == Style.GHOST else 0.75):
		var v: Vector3 = director.call("view_side")
		var face := atan2(v.z, v.x)
		_ang = face + clampf(wrapf(_ang - face, -PI, PI), -1.15, 1.15)
	_lift = randf_range(-5.0, 5.0)
	if randf() < 0.16:
		_lift = randf_range(6.0, 14.0)      # 突然拔高


func _tick_duel(dt: float) -> void:
	if not _foe_ok():
		foe = director.call("pick_foe", self)
		if not _foe_ok():
			foe = null
			_set_mode(M.SEEK)
			return
	_goal_t -= dt
	if _goal_t <= 0.0:
		_new_goal()
	var c := foe.global_position
	var r := float(director.call(&"part_r", foe))
	_ang += _orbit * dt * 0.35
	_goal = c + Vector3(cos(_ang), 0.0, sin(_ang)) * (r + _dist)
	_goal.y = c.y - BODY_Y + clampf(_lift, -r, r + 8.0) + sin(_mt * 2.3 + float(bid)) * 0.8
	# 手机：站位是慢慢绕着挪的，那一点的地面四帧问一次
	var fr := Engine.get_process_frames()
	if fr - _goal_f >= 4 or not _lean:
		_goal_f = fr
		_goal_fy = float(director.call(&"floor_y", Vector3(_goal.x, maxf(sp.y, _goal.y), _goal.z)))
	_goal.y = maxf(_goal.y, _goal_fy)
	_goal += _bul
	var d := _steer(dt, _goal, 30.0, 95.0)
	_turn_to(c, dt)
	if d > 45.0:
		_set_mode(M.CHASE)
		return
	# 顿一下就变向的小冲刺：真人的「滑步」
	if d > 7.0 and randf() < 1.1 * dt:
		sv += (_goal - sp).normalized() * 24.0
		if fx_d < 40.0:
			Vfx.glint(_me(), Color.WHITE.lerp(qi, 0.5), 0.8)
	if _think > 0.0:
		return
	if hp < 34.0 and not bool(director.call("boss_open")) and randf() < 0.75:
		_begin_rest()
		return
	_think = randf_range(0.2, 0.5)
	if randf() < 0.3:
		foe = director.call("pick_foe", self)      # 换个地方打
		if not _foe_ok():
			return
	_make_plan(false)
	_go_next()


# ====================================================================
# 出手：先想好一套，再一招招往下打
# ====================================================================

func _ready_act(act: String, hero_side: bool) -> bool:
	if float(_cd.get(("h_" if hero_side else "") + act, 0.0)) > 0.0:
		return false
	return not (_hclip(act) if hero_side else _iclip(act)).is_empty()


## 一招收尾 / 躲开 / 一套打完之后要不要先走两步：真人出完一套会拉开、换边、等冷却
func _make_plan(opener: bool) -> void:
	_plan.clear()
	var open := bool(director.call("boss_open"))
	if meter >= 100.0 and awake_t <= 0.0 and (open or randf() < 0.7):
		meter = 0.0
		awake_t = AW_SECS + 3.0
		_aw_fruit = fruit_t > 4.0
		awaken_fx(awake_t)
		_plan.append(["awaken", not _aw_fruit])
		_say("awaken")
	elif fruit_t <= 0.0 and fruit_cd <= 0.0 and awake_t <= 0.0 and inh != "":
		_plan.append(["eat", false])
	var fruit := fruit_t > 0.0 or (not _plan.is_empty() and str(_plan[0][0]) == "eat")
	if awake_t > 0.0:
		var h := not (_aw_fruit and fruit)
		var sk: Array = ["ae", "az", "aq"]
		sk.shuffle()
		_plan.append(["am1", h])
		for a: String in sk:
			_plan.append([a, h])
		if h and style == Style.RANGE:
			_plan.append(["ashot", true])
		_plan.append(["fin", h])
		return
	if fruit:
		var ord: Array = ["e", "z", "q", "r"]
		ord.shuffle()
		_plan.append(["m1", false])
		_plan.append([ord[0], false])
		_plan.append([ord[1], false])
		if open or randf() < 0.6:
			_plan.append(["m1b", true] if style != Style.RANGE else ["shot", true])
			_plan.append([ord[2], false])
			_plan.append([ord[3], false])
		return
	var skl: Array = ["e", "z", "q", "r"]
	skl.shuffle()
	if style == Style.RANGE:
		match randi() % 3:
			0: _plan = [["shot", true], [skl[0], true], ["m1r", true]]
			1: _plan = [["m1r", true], ["shot", true]]
			2: _plan = [[skl[0], true], ["shot", true], [skl[1], true]]
		return
	if opener:
		_plan.append(["m1r", true])
	match randi() % 5:
		0: _plan.append_array([["m1a", true], ["m1b", true], [skl[0], true]])
		1: _plan.append_array([["m1c", true], [skl[0], true]])
		2: _plan.append_array([["m1b", true], ["m1c", true], ["m1a", true]])
		3: _plan.append_array([[skl[0], true], ["m1b", true], [skl[1], true]])
		4: _plan.append_array([["m1r", true], ["m1a", true], ["m1c", true]])
	if open:
		_plan.append_array([[skl[2], true], ["m1c", true]])


## 连招里的下一招（冷却中的跳过）；没有了 → 回去走位
func _go_next() -> void:
	while not _plan.is_empty() and _foe_ok():
		var e: Array = _plan.pop_front()
		var act := str(e[0])
		var h := bool(e[1])
		if not h and act != "eat" and fruit_t <= 0.0:
			continue      # 传承已经收了
		if (act == "awaken" or act == "eat" or _ready_act(act, h)):
			var c := _hclip(act) if h else _iclip(act)
			if not c.is_empty():
				if _foe_center().distance_to(_me()) > 42.0:
					_plan.push_front(e)
					_set_mode(M.CHASE)
					return
				_begin_step(c)
				return
	if _foe_ok():
		_to_duel(randf_range(0.15, 0.7))
	else:
		_set_mode(M.SEEK)


func _far_act(act: String) -> bool:
	return SHOT_ACTS.has(act) or act == "m1r"


func _begin_step(c: Dictionary, _fast := false) -> void:
	_next_clip = c
	var act := str(c.get("act", ""))
	var fc := _foe_center()
	var v := _me() - fc
	var d := v.length()
	var dist := float(c.get("dist", 6.0))
	if act == "eat" or act == "awaken":
		dist = maxf(d, 9.0)      # 变身：原地来，别贴着脸变
	elif _far_act(act) or style == Style.RANGE:
		dist = clampf(d, dist, 24.0)
	v.y *= 0.6
	v = v.normalized() if v.length_squared() > 0.01 else Vector3(cos(_ang), 0.0, sin(_ang))
	# 换个角度切进去，不是每次都直直地贴上去
	v = v.rotated(Vector3.UP, randf_range(-0.35, 0.35))
	_step_to = fc + v * dist - Vector3(0.0, BODY_Y, 0.0)
	_step_to.y = maxf(_step_to.y, float(director.call("floor_y", _step_to)))
	_step_yaw = _yaw_of(fc - _step_to - Vector3(0.0, BODY_Y, 0.0))
	var go := sp.distance_to(_step_to)
	_step_t = clampf(go / 62.0, 0.04, 0.6)
	_set_mode(M.STEP)
	if go > 5.0:
		_pose_to("f_rush")
		if go > 11.0 and fx_d < 40.0:
			Vfx.launch_ring(_me(), (_step_to - sp).normalized(), qi, 0.7)


func _tick_step(dt: float) -> void:
	if _fv.length() < 40.0:
		_step_to += _fv * dt      # 它在动：冲过去的落点跟着挪
	super(dt)


func _start_clip(c: Dictionary, f: Node3D) -> void:
	super(c, f)
	_cast_n += 1
	var act := str(c.get("act", ""))
	_ghost_at = -1.0
	if (c.get("hits", []) as Array).is_empty() and act != "eat" and act != "awaken":
		_ghost_at = float(c.get("dur", 1.5)) * 0.5
	if act == "fin":
		_say("fin")
	if not puppet:
		director.call("net_cast", self, c)


func _tick_cast(dt: float) -> void:
	if not puppet and _fv.length() < 18.0:
		_co += _fv * dt
	super(dt)
	if mode == M.CAST and _ghost_at >= 0.0 and _ct >= _ghost_at:
		_ghost_at = -1.0
		_land(1.4, Basis(Vector3.UP, syaw) * Vector3.FORWARD, 4.0, 0.0)


func _land(units: float, dir: Vector3, kb: float, lift: float) -> void:
	if puppet or not _victim_ok():
		return
	var act := str(_clip.get("act", ""))
	var d := (director.call("surface", _cfoe, _me()) as Vector3).distance_to(_me())
	var reach := 34.0 if _far_act(act) or style == Style.RANGE else (12.0 if (_clip_hero and MELEE_ACTS.has(act)) else 20.0)
	var ok := d < reach
	var sd: Dictionary = director.get("stat")
	var k := "land" if ok else "miss"
	sd[k] = int(sd.get(k, 0)) + 1
	if not ok:
		return
	director.call("deal", self, _cfoe, units, dir, act == "fin")
	meter = minf(meter + units * 3.0, 100.0)
	if MELEE_ACTS.has(act) or act == "m1":
		_hs = maxf(_hs, 0.06 if (kb > 9.0 or lift > 0.0) else 0.035)


## 片段里的飞剑 / 光刀：飞向身体表面，不往几十米粗的身子正中钻
func _launch_proj(e: Array, wf: Vector3) -> void:
	if player == null or not is_instance_valid(player):
		return
	var o: Dictionary = (e[5] as Dictionary).duplicate()
	var aim: Vector3 = _co + _cb * (e[3] as Vector3)
	if _victim_ok():
		aim = director.call("surface", _cfoe, _me())
	if o.has("end"):
		o["end"] = aim
	if o.has("dir0"):
		o["dir0"] = _cb * (o["dir0"] as Vector3)
	if _clip_hero:
		o["color"] = Color.WHITE.lerp(qi, 0.85)
	o.merge({"remote": true, "ghost": true, "dmg": 0.0, "trauma": 0.0, "sfx": bool(o.get("sfx", true)) and cam_d < 30.0}, true)
	Proj.launch(player, int(e[1]), wf, null, aim, o)


func _draw_ev(kind: String, wp: Vector3, heavy: bool) -> void:
	if kind == "air_crash":
		return      # 录的时候把木桩砸进地里；Boss 不会被砸下去
	if not ["air_hit", "air_launch", "air_break", "air_blocked", "air_guard"].has(kind):
		super(kind, wp, heavy)
		return
	if not _victim_ok():
		return
	var fwd := Basis(Vector3.UP, syaw) * Vector3.FORWARD
	var at: Vector3 = director.call("surface", _cfoe, _me())
	if at.distance_to(_me()) > 9.0:
		return
	Vfx.impact(at, fwd, qi, 4 if heavy else 0)
	if _blade:
		Vfx.crescent(at - fwd * 0.5, fwd, Color.WHITE.lerp(qi, 0.5), 1.9 if heavy else 1.3)
	if heavy or kind == "air_launch":
		Vfx.shockwave(at, Vector3.UP, qi, 1.3)


## 一招收尾：多半接着往下连；中间有时挪个位置再接
func _end_clip() -> void:
	var act := str(_clip.get("act", ""))
	var was_hero := _clip_hero
	_clip = {}
	_kv = Vector3.ZERO
	_pursue = null
	_pose_to("f_idle")
	if puppet:
		_set_mode(M.SEEK)
		return
	if act == "fin":
		awake_t = 0.0
		awaken_stop()
		if not was_hero and fruit_t > 0.0:
			_fruit_end()
	if not _foe_ok():
		foe = null
		_set_mode(M.SEEK)
		return
	if not _plan.is_empty() and randf() < 0.82:
		if randf() < 0.42:
			_ang += _orbit * randf_range(0.5, 1.2)      # 连招中间换一侧
			sv += Vector3(cos(_ang), 0.2, sin(_ang)).cross(Vector3.UP) * 18.0
			_to_duel(randf_range(0.12, 0.3))
			return
		_go_next()
		return
	_plan.clear()
	_to_duel(randf_range(0.5, 1.7) * (0.5 if bool(director.call("boss_open")) else 1.0))
	if style != Style.RANGE and randf() < 0.45:
		sv += (_me() - _foe_center()).normalized() * 26.0      # 打完一套往后撤一步
		_dist = randf_range(7.0, 12.0)
		_goal_t = randf_range(0.3, 0.6)


func _fruit_end() -> void:
	super()
	fruit_cd = randf_range(7.0, 15.0)


# ====================================================================
# 看招 / 躲招
# ====================================================================

func _busy_armor() -> bool:
	var act := str(_clip.get("act", "")) if mode == M.CAST else ""
	return act == "fin" or act == "awaken" or act == "eat"


func _sense(dt: float) -> void:
	_sense_t -= dt
	if _sense_t > 0.0:
		return
	_sense_t = randf_range(0.05, 0.1)
	for k: String in _cd.keys():
		if float(_cd[k]) <= 0.0:
			_cd.erase(k)      # 冷却完的拿掉（查不到就当 0），不然每帧都要把放过的招减一遍
	if mode == M.ENTER or mode == M.DEAD or mode == M.GONE or mode == LEAVE or mode == M.BLOWN or mode == M.HURT or mode == EVADE:
		return
	var p := _me()
	for z: Dictionary in Threat.zones:
		var id := int(z["id"])
		if not _seen.has(id):
			if _seen.size() > 80:
				_seen.clear()
			var late := randf() > skill
			_seen[id] = float(z["t0"]) + react * randf_range(0.8, 1.4) + (randf_range(0.35, 1.0) if late else 0.0)
		if Threat.now < float(_seen[id]) or not (Threat.inside(z, p, 1.4) or str(z["k"]) == "wave"):
			continue
		if str(z["k"]) == "wave":
			var c: Vector3 = z["c"]
			var gap := Vector2(p.x - c.x, p.z - c.z).length() - float(z["r"]) - float(z["v"]) * (Threat.now - float(z["t0"]))
			if gap < -1.0 or gap / maxf(float(z["v"]), 1.0) > 0.38 or p.y > float(z["y1"]) + 0.6 or p.y < float(z["y0"]) - 0.6:
				continue
			_evade(z, gap / maxf(float(z["v"]), 1.0))
			return
		var left := float(z["t1"]) - Threat.now
		var to := Threat.exit_of(z, p, 2.5, _orbit)
		var need := to.distance_to(p) / 50.0 + 0.12
		if left > need + (1.0 - greed) * 1.1:
			continue      # 还早：再打两下
		_evade(z, left)
		return


func _evade(z: Dictionary, left: float) -> void:
	if _busy_armor() and randf() < 0.6:
		return      # 大招放到一半：硬吃
	var to := Threat.exit_of(z, _me(), 2.5 + randf() * 3.0, _orbit) - Vector3(0.0, BODY_Y, 0.0)
	to.y = maxf(to.y, float(director.call("floor_y", to)))
	var d := to.distance_to(sp)
	if mode == M.CAST:
		_clip = {}
		_plan.clear()
	_ev_to = to
	_ev_spd = clampf(d / maxf(left - 0.08, 0.12), 42.0, 95.0)
	_set_mode(EVADE)
	_pose_to("f_rush")
	dodged += 1
	if fx_d < 60.0:
		Vfx.glint(_me(), Color.WHITE.lerp(qi, 0.5), 1.1)
	if left < 0.3:
		_say("close")


func _tick_evade(dt: float) -> void:
	var to := _ev_to - sp
	var d := to.length()
	if d < 1.2 or _mt > 1.3:
		_pose_to("f_idle")
		sv *= 0.4
		if _foe_ok():
			# 躲开了：有人马上反打，有人先拉开看一眼
			if randf() < 0.45:
				_make_plan(true)
				_go_next()
			else:
				_to_duel(randf_range(0.1, 0.45))
		else:
			_set_mode(M.SEEK)
		return
	sv = sv.move_toward(to / d * minf(_ev_spd, d * 9.0 + 12.0), 520.0 * dt)
	sp += sv * dt
	syaw = lerp_angle(syaw, _yaw_of(sv), 1.0 - exp(-12.0 * dt))


## Boss 这一下打到我了（ba_squad 按危险区结算 / 首领的 mob_hit）。pts = 百分制
func boss_hit(pts: float, from: Vector3, heavy: bool) -> void:
	if puppet or not is_alive() or _ifr > 0.0 or mode == LEAVE:
		return
	if mode == EVADE and _mt < 0.35:
		return      # 刚闪出去：无敌
	_ifr = 1.0
	eaten += 1
	_teched = false
	var dir := _me() - from
	dir.y *= 0.4
	dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP
	if fx_d < 70.0:
		Vfx.impact(_me(), dir, Color(1.0, 0.45, 0.35), 2 if heavy else 0)
	_plan.clear()
	_take(null, pts, dir, 24.0 if heavy else 6.0, 1.0 if heavy else 0.0)
	if is_alive() and hp < 40.0:
		_say("hurt")


## 首领（raid_mob / ex_boss）打人走这个接口
func mob_hit(_dmg: float, dir: Vector3, mob: Node3D = null, heavy := false) -> void:
	var from := mob.global_position if mob != null and is_instance_valid(mob) else _me() - dir
	boss_hit(randf_range(20.0, 28.0) if heavy else randf_range(9.0, 14.0), from, heavy)


func _tick_hurt(dt: float) -> void:
	super(dt)
	if mode == M.BLOWN and not _teched and _mt > 0.28:
		_teched = true
		if randf() < skill * 0.7:
			_tech()      # 受身：半路稳住


# ====================================================================
# 残血：撤出去回一口
# ====================================================================

func _begin_rest() -> void:
	_set_mode(REST)
	_plan.clear()
	_rest_t = randf_range(2.2, 3.6)
	var fc := _foe_center()
	var v := _me() - fc
	v.y = 0.0
	v = v.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6)) if v.length() > 0.2 else Vector3.RIGHT
	_goal = sp + v * randf_range(36.0, 52.0)
	_goal.y = float(director.call("floor_y", Vector3(_goal.x, INF, _goal.z))) + 0.1
	_pose_to("f_rush")
	_say("rest")


func _tick_rest(dt: float) -> void:
	_fv = Vector3.ZERO
	var d := _steer(dt, _goal, 58.0, 130.0)
	if d > 3.0 and _mt < 2.5:
		syaw = lerp_angle(syaw, _yaw_of(sv), 1.0 - exp(-9.0 * dt))
		return
	if _praw != "f_rest":
		_pose_to("f_rest")
	_rest_t -= dt
	hp = minf(hp + 19.0 * dt, 100.0)
	_rest_fx -= dt
	if _rest_fx <= 0.0 and fx_d < 60.0:
		_rest_fx = 0.35
		Vfx.ribbon_burst(sp + Vector3(0.0, 0.2, 0.0), Vector3.UP, UiStyle.JADE.lerp(Color.WHITE, 0.3), 4, 4.0, 60.0, 0.6)
	if foe != null and is_instance_valid(foe):
		_turn_to(foe.global_position, dt, 6.0)
	if _rest_t <= 0.0 or hp > 88.0:
		_pose_to("f_idle")
		_say("back")
		foe = director.call("pick_foe", self)
		_set_mode(M.CHASE if _foe_ok() else M.SEEK)


# ====================================================================
# 联机镜像
# ====================================================================

func net_state(pos: Vector3, vel: Vector3, yaw: float, st_v: int, fl: int, hp_v: float, pose: String, pn: int, casting: bool, hidden: bool) -> void:
	_np = pos
	_nv = vel
	_ny = yaw
	_n_age = 0.0
	_n_cast = casting
	hp = hp_v
	if hidden:
		if mode != M.GONE:
			if hp <= 0.0:
				Vfx.glitch_death(visual)
			_clip = {}
			_set_mode(M.GONE)
			_respawn = INF
		return
	if mode == M.GONE:
		_clip = {}
		_set_mode(M.SEEK)
		sp = pos
		visible = true
		visual.visible = true
	if pos.distance_to(sp) > 60.0:
		sp = pos
	if (fl & 32) != 0 and awake_t <= 0.0:
		awaken_fx(AW_SECS)
	elif (fl & 32) == 0 and awake_t > 0.0:
		awaken_stop()
	awake_t = 2.0 if (fl & 32) != 0 else 0.0
	fruit_t = 2.0 if (fl & 64) != 0 else 0.0
	_aw_fruit = (fl & INH_AW) != 0
	if mode != M.CAST:
		_fl = fl
		_st = st_v
		if pn != _net_pn or pose != _praw:
			_net_pn = pn
			_pose_to(pose)


func net_clip(c: Dictionary, at: Vector3, yaw: float, f: Node3D) -> void:
	if mode == M.GONE:
		return
	sp = at
	syaw = yaw
	foe = f
	_start_clip(c, f)


func _brain_net(dt: float) -> void:
	_mt += dt
	_n_age += dt
	if mode == M.CAST:
		if _hs > 0.0:
			_hs -= dt
		_tick_cast(dt)
		if mode == M.CAST and not _n_cast and _ct > 0.35:
			_end_clip()      # 那边被打断了
		return
	if mode == M.GONE:
		return
	var want := _np + _nv * minf(_n_age, 0.25)
	sp = sp.lerp(want, 1.0 - exp(-13.0 * dt))
	sv = _nv
	syaw = lerp_angle(syaw, _ny, 1.0 - exp(-12.0 * dt))


## 换了权威：镜像 ↔ 真身
func set_puppet(on: bool) -> void:
	if puppet == on:
		return
	puppet = on
	_clip = {}
	foe = null
	_np = sp
	_nv = Vector3.ZERO
	if mode == M.GONE:
		_respawn = INF if on else randf_range(1.0, 4.0)
		return
	_pose_to("f_idle")
	_set_mode(M.SEEK)


## 循环世界整体挪了 off
func shift(off: Vector3) -> void:
	sp += off
	_co += off
	_goal += off
	_step_to += off
	_ev_to += off
	_enter_to += off
	_np += off
	_from += off
	global_position = sp


# ====================================================================
# 远处也认得出是谁：名牌 / 血条随距离放大，走位和闪避也带流光
# ====================================================================

var _tag_k := 0.0
var _tag_far := false
var tag_clear := true           # 小队算的：屏幕上没和更近的人的名牌叠着（ba_squad._tick_tags）

func _show(dt: float) -> void:
	super(dt)
	if _tag == null:
		return
	var on := cam_d < 110.0 and is_alive() and tag_clear
	if on != _tag.visible:
		_tag.visible = on
		_tag_on = on
	if not on:
		return
	var far := cam_d > 14.0
	if far != _tag_far:
		_tag_far = far
		_refresh()
	var k := clampf(cam_d * 0.1, 1.0, 8.0)      # 远了按屏幕大小保持十来个像素高
	if absf(k - _tag_k) > 0.15:
		_tag_k = k
		_tag.pixel_size = 0.0055 * k
		_tag.position.y = 2.6 + 0.14 * k


func _tick_streak() -> void:
	var m := int(mode)
	if m == EVADE or m == REST or m == LEAVE or m == M.DUEL:
		mode = M.CHASE
		super()
		mode = m as M
		return
	super()
