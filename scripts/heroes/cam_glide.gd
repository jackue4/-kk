extends RefCounted
## 打斗时镜头「稳稳地跟」（2026-12-16，剑在用；接替原来把镜头整个定住的 cam_lock.gd）。
## 负责人 2026-12-16：「剑武器现在也不跟镜头了，改一下剑武器，跟拳武器统一一点，但是要做点优化，不要那么晃动，因为剑武器的攻击也会有些位移，
## 如果很跟镜头会变的很晃动」。之前 12-14 点名不要的是「镜头跟随玩家晃来晃去」—— 所以要跟，但跟的是「打斗往哪儿挪」，不是每一下的来回。
##
## 取景中心交给一个用弹簧拽着的点（经 kit.cam_req() 的 follow 交给 camera_rig，没改 camera_rig.gd）：
##   · 人走它就跟，起步收步都平滑；绕身、后跃这种零点几秒的来回在弹簧里就抹平了；
##   · 落得越远拽得越紧（NEAR → LEASH），冲刺 / 追身不会把人甩出画面；
##   · 上下只跟一半、再慢一点：腾空 → 俯冲是最晃的；
##   · 两人相距带来的一进一出（_air_sep）放慢；
##   · 朝向：对手从镜头看快偏出画面了才慢慢转，转得也有加减速；收手以后慢慢绕回人身后；玩家自己在转就不碰。打 Boss 时 camera_rig 自己的急甩也压住。
## 打中的前推 / 视野 / 震屏都不碰：那是手感。
##
## 拳只用其中「收手后慢慢绕回来」那一截（settle），平时照 camera_rig 直接跟。
##
## 技能脚本这样用：
##   var _glide := CamGlide.new()
##   _tick 里：_glide.tick(self, player, dt, 这一帧在不在出招)
##   func cam_req() -> Dictionary: return _glide.req(player)
## 故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")

const KEEP := 0.6             # 收招之后再稳多久（连着打就一直稳着）
const KEEP_BOSS := 1.2
const CLOSE := 7.0            # 出手前追上去贴身的那几步，离对手这么近以内就已经算打斗了
const FAR := 16.0             # 一下子离得这么远（被带走 / 瞬移）：直接放开
const T_NEAR := 0.28          # 弹簧的快慢（秒，越大越拖）：人在跟前时
const T_FAR := 0.13           # 人快跑出去时
const NEAR := 1.6             # 落后这么多米以内按 T_NEAR
const LEASH := 5.5            # 落后这么多米就按 T_FAR
const T_UP := 0.5             # 上下
const UP_K := 0.5             # 上下只跟一半（另一半看对手的高度；没有对手时看起手的高度）
const VIEW := 0.5             # 对手从镜头看偏出这么多（弧度，约 29 度）才转
const VIEW_V := 0.34          # 上下偏出这么多才抬 / 压
const TURN := 0.9             # 一秒最多转多少（弧度，约 50 度）
const TURN_BOSS := 0.6
const BACK := 3.0             # 收手以后这么久内，镜头慢慢绕回人身后（camera_rig 自己转是一下甩过去，一套打完人常在对手侧面，要甩九十多度）
const BACK_DEAD := 0.35
const BACK_V := 1.3
const BACK_DEAD_BOSS := 0.12  # 打 Boss：camera_rig 接手后会一直转到正对着，留得太多它就再甩一下
const BACK_V_BOSS := 0.9

var anchor: Node3D = null
var left := 0.0               # 还要稳多久
var goal := Vector3.ZERO      # 这一帧想去的地方
var off := false              # 走查对照用：true = 什么都不管，镜头照 camera_rig 原样硬跟
var _v := Vector3.ZERO
var _sep := 0.0
var _base_y := 0.0
var _turn := Vector2.ZERO
var _back := 0.0              # 还要慢慢绕多久
var _idle := 9.0              # 玩家多久没自己转镜头了


## 出手前贴上去的那几步（按了普攻、人正往对手身上吸）：近的算打斗的一部分，从这里就开始稳
static func closing(player: Player) -> bool:
	var air := player.air
	if air.state != air.A.RUSH:
		return false
	var t: Node3D = air.target
	return t != null and is_instance_valid(t) and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) < CLOSE


static func boss_fight(player: Player) -> bool:
	var rig := player.cam
	return rig != null and bool(rig.get("lock_pitch_free")) and is_instance_valid(rig.lock)


## 打 Boss 出招时镜头该往哪边转、还差多少（弧度，0 = 不用转）。剑和拳共用。
## 「要不要转」从镜头看：Boss 快出画面了才转 —— 人贴着它打，从人看过去的方向一下一变，跟着转就一直在平移。
## 「往哪边转」从取景中心看（和 camera_rig 一致）：镜头在人身后二十米绕着人转，Boss 夹在镜头和人中间时，照「从镜头看偏哪边」转只会越转越偏，收手又整个转回来（2026-12-16 走查：6 度 → 91 度 → 6 度）
static func boss_err(cam: CameraRig) -> float:
	var at := cam._aim_of(cam.lock)
	var v := at - cam.cam.global_position
	var d := at - (cam.get("_req_piv") as Vector3)
	if Vector2(v.x, v.z).length() < 2.5 or Vector2(d.x, d.z).length() < 2.0:
		return 0.0
	var over := absf(wrapf(atan2(-v.x, -v.z) - cam.yaw, -PI, PI)) - VIEW
	if over <= 0.0:
		return 0.0
	var eb := wrapf(atan2(-d.x, -d.z) - cam.yaw, -PI, PI)
	return signf(eb) * minf(over, absf(eb))


func live() -> bool:
	return left > 0.0 and is_instance_valid(anchor)


func drop() -> void:
	left = 0.0
	_back = 0.0


## 还有事要管（技能脚本据此决定要不要继续调 tick）
func busy() -> bool:
	return left > 0.0 or _back > 0.0


func tick(host: Node, player: Player, dt: float, on: bool) -> void:
	if off or (not on and not busy()):
		drop()
		return
	var cam := player.cam
	if cam == null:
		return
	var air := player.air
	var st: int = air.state
	var hurt := st == air.A.HURT or st == air.A.BLOWN or st == air.A.CRUSH or st == air.A.DOWN or st == air.A.DEAD or st == air.A.GRABBED
	if hurt or player.st != Player.St.AIR or player.is_dashing():
		drop()
		return
	var boss := boss_fight(player)
	if on:
		if not live():
			_begin(host, player, cam)
		left = KEEP_BOSS if boss else KEEP
		_back = BACK
	elif player.velocity.length() > 4.5:
		drop()      # 收了招自己飞走了：交还给 camera_rig 照常跟
	else:
		left = maxf(left - dt, 0.0)
		_back = maxf(_back - dt, 0.0)
	if dt <= 0.0 or not busy():
		return
	if not live():
		_look(player, dt, boss, true)
		return
	var p := player.global_position
	var t: Node3D = air.target
	var y1 := _base_y
	if t != null and is_instance_valid(t) and Proj.alive(t):
		y1 = clampf(Proj.aim_of(t).y - 1.0, p.y - 6.0, p.y + 6.0)
	goal = Vector3(p.x, lerpf(y1, p.y, UP_K), p.z)
	var a := anchor.global_position
	if a.distance_to(p) > FAR:
		drop()
		return
	var gap := Vector2(goal.x - a.x, goal.z - a.z).length()
	var tm := lerpf(T_NEAR, T_FAR, smoothstep(NEAR, LEASH, gap))
	a.x = _damp(a.x, goal.x, 0, tm, dt)
	a.z = _damp(a.z, goal.z, 2, tm, dt)
	a.y = _damp(a.y, goal.y, 1, lerpf(T_UP, 0.2, smoothstep(2.0, 5.0, absf(goal.y - a.y))), dt)
	anchor.global_position = a
	# camera_rig 判到「换位」会把取景中心再往对手那边挪一截（_hold → _mix_k）：也是跟着招式一下一下晃，按掉
	cam.set("_hold", 0.0)
	var sv: Variant = cam.get("_air_sep")
	if sv != null:
		_sep = lerpf(_sep, float(sv), 1.0 - exp(-0.8 * dt))
	_look(player, dt, boss, not on)


## 只管「收手以后慢慢绕回人身后」，出招时什么都不碰（拳用：平时镜头照 camera_rig 直接跟）。on = 这一帧还在打
func settle(player: Player, dt: float, on: bool) -> void:
	var cam := player.cam
	if cam == null:
		return
	if on:
		_idle = 0.0 if float(cam.get("_mouse_idle")) < 0.1 else _idle + dt
		_back = BACK
		_turn = Vector2.ZERO
		return
	if _back <= 0.0:
		return
	var boss := boss_fight(player)
	# 普通对打：飞走 / 闪避 / 被打就交还。打 Boss 时人被掀飞、绕场飞是常事，这时交还它就急甩，所以一直管到时间到
	if player.dead or player.st != Player.St.AIR or (not boss and (player.air.state != player.air.A.IDLE or player.is_dashing() or player.velocity.length() > 4.5)):
		drop()
		return
	_back = maxf(_back - dt, 0.0)
	_look(player, dt, boss, true)


## 弹簧（临界阻尼，不回弹）：一个轴走一步
func _damp(from: float, to: float, i: int, tm: float, dt: float) -> float:
	var w := 2.0 / tm
	var x := w * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var d := from - to
	var k := (_v[i] + w * d) * dt
	_v[i] = (_v[i] - w * k) * e
	return to + (d + k) * e


## 朝向：camera_rig 自己的转向先停着，对手从镜头看快出画了才慢慢转过去
func _look(player: Player, dt: float, boss: bool, calm: bool) -> void:
	var cam := player.cam
	_idle = 0.0 if float(cam.get("_mouse_idle")) < 0.1 else _idle + dt
	cam.duel_free(0.2)
	if boss:
		cam.set("_mouse_idle", minf(float(cam.get("_mouse_idle")), 0.15))      # Boss 战的远景锁定不认 duel_free，只认「玩家多久没动镜头」
	var want := Vector2.ZERO
	if _idle > 0.6 and bool(cam.get("lock_turn")) and is_instance_valid(cam.lock) and float(cam.cine_k) < 0.01:
		var at := cam._aim_of(cam.lock)      # 木桩 / 部位 / Boss 的取景点取法各不一样，用 camera_rig 自己那个
		var v := at - cam.cam.global_position
		var h := Vector2(v.x, v.z).length()
		if h > 2.5:
			var m := TURN_BOSS if boss else TURN
			var ey := wrapf(atan2(-v.x, -v.z) - cam.yaw, -PI, PI)
			want.x = clampf((boss_err(cam) if boss else signf(ey) * maxf(absf(ey) - VIEW, 0.0)) * 2.5, -m, m)
			if calm:
				# 从取景中心看过去，和 camera_rig 自己转的方向一致：两边算的不一样，交还之后镜头就先转过去又转回来
				var d := at - (cam.get("_req_piv") as Vector3 if boss else player.center())
				if Vector2(d.x, d.z).length() > 1.0:
					var eb := wrapf(atan2(-d.x, -d.z) - cam.yaw, -PI, PI)
					var bv := BACK_V_BOSS if boss else BACK_V
					want.x = clampf(signf(eb) * maxf(absf(eb) - (BACK_DEAD_BOSS if boss else BACK_DEAD), 0.0) * 1.8, -bv, bv)
			if not boss:
				var ep := atan2(v.y, h) - cam.pitch
				want.y = clampf(signf(ep) * maxf(absf(ep) - VIEW_V, 0.0) * 2.0, -0.6, 0.6)
	_turn = _turn.move_toward(want, 3.0 * dt)
	if _idle <= 0.6:
		_turn = Vector2.ZERO
	cam.yaw += _turn.x * dt
	cam.pitch = clampf(cam.pitch + _turn.y * dt, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)


func _begin(host: Node, player: Player, cam: CameraRig) -> void:
	if not is_instance_valid(anchor):
		anchor = Node3D.new()
		anchor.top_level = true
		host.add_child(anchor)
	# 从镜头此刻跟着的地方、带着人此刻的速度起步：接手的一瞬间没有顿挫
	var p := player.global_position
	_base_y = p.y
	var fk := float(cam.get("req_follow_k"))
	if fk > 0.01:
		p = p.lerp((cam.get("_rq_follow_p") as Vector3) - Vector3(0.0, 1.45, 0.0), fk)
	anchor.global_position = p
	_v = player.velocity.limit_length(20.0)
	_v.y *= UP_K
	_turn = Vector2.ZERO
	var s0: Variant = cam.get("_air_sep")
	_sep = float(s0) if s0 != null else 0.0


## 镜头的软请求（camera_rig._req_tick 每帧问）
func req(player: Player) -> Dictionary:
	if not live():
		return {}
	var rq := {"follow": anchor, "rate": 30.0}
	var sv: Variant = player.cam.get("_air_sep") if player.cam != null else null
	if sv != null:
		rq["dist"] = (1.0 + _sep) / (1.0 + float(sv))
	return rq
