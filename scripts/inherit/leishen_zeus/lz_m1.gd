extends RefCounted
## 雷神宙斯 · 模块 lz_m1：普攻「雷霆五式」S1~S5 + 追矛 + 召矛 + 攻键的输入缓冲（DESIGN 第四节；兜底规则在该节末尾；镜头 3.2、触屏 3.3、时钟 3.4）。
## 模块规矩：RefCounted，_init(kit, player)，同一个对象跨多次吃传承复用（begin 每次吃调一次，clear 幂等）；
##   只 preload lz_ids 和两个不会变的共用脚本（spell_projectile / combat）；kit、别的模块、画面脚本一律不 preload（画面走 kit.vfx / kit.post / IDS.soft，全是软调用）；
##   存敌人 / 节点一律 WeakRef，用前 IDS.ok(x)；延时只走 kit.after，lambda 里只攥 weakref；
##   判定和状态不依赖画面节点（S1 的主矛、S5 的造物矛都是自己按位移记账，画面节点只是跟着演）。
##
## 一、输入（m1_press 一律吞掉，M1 归传承）
##   · 主矛在手        → S1（lz48_m1a）：按下当帧起招。0.16 沉身：键已松 → 接着翻、0.30 离脚；还按着 → 停在 0.16，
##                       松手立刻翻；按满真实 HOLD_T（0.24）秒 → kit.ask("charge", "start", [true]) 把控制权交给 lz_charge（它不接就照常翻踢）
##   · 插在敌人身上    → S2（lz48_m1b，一次插矛只袭一次；这次插矛已经袭过 = 改成召矛）→ 到位自动 S3（lz48_m1c）
##   · S3 里 / 收完 0.30 秒内 → S4（lz48_m1d，S3 里按的锁存到 0.74 取消点）→ 后撤完自动 S5（lz48_m1e，按住 = 悬矛）
##   · 插在地上        → 点按（松手那一下）= 追矛（lz48_fetch → 拔起来就收手，12-07 起不再自动接 S1；矛飞行中锁存的那下落地没中就作废）；长按真实 HOLD_T 秒 = 召矛（弧线飞回，路上 0.4）
##   · 飞行中 / PENDING / 回手路上 / S2 S3 里 的按键锁存一次，落定当帧消费；别的接不了的进 IDS.BUF 秒缓冲
## 二、时钟
##   招式时间轴 = air._t。框架每帧只走 min(dt, 1/30)（24 帧下只有 0.8 倍速），这里每帧给 air._t 和 rig 补差额，补到 min(dt, DT_MAX)：
##   24 帧和 60 帧的 S1 离脚、S2 到位落在同一个真实时刻。S5 凝矛期间差额按真实时间算（世界 0.25 倍、主角真实时间）。
##   按键时机（HOLD_T）、S4 窗口、S5 凝矛 / 悬矛用真实时间 rdt。有路径的位移（S2 冲 / 追矛 / S4 后撤）按「该到的位置」记账，到位那一刻补齐。
## 三、自检：marks = [[名字, 真实时刻(kit.now), air._t, 附带]]（走查读：每段的真实时刻、位移、方向）
## 四、画面号：FX_THROW（THROW_S1 / THROW_S5）· FX_RUSH（RUSH_*）· FX_MELEE（0~4、MELEE_KICK、MELEE_BACK）· FX_FORM（FORM_S5*）。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")

const PH_NONE := 0
const PH_S1 := 1
const PH_FETCH := 2
const PH_S2 := 3
const PH_S3 := 4
const PH_WIN := 5          # S3 收完之后的 S4 窗口（人已经回到待机）
const PH_S4 := 6
const PH_S5 := 7
const PH_MOVE := {1: "lz48_m1a", 2: "lz48_fetch", 3: "lz48_m1b", 4: "lz48_m1c", 6: "lz48_m1d", 7: "lz48_m1e"}

const DT_MAX := 0.05                 # 招式时钟每帧最多走这么多（= 20 帧一帧；再长的帧照旧截住，免得截图存盘那种长帧跳过判定点）
const CENTER := Vector3(0.0, 0.95, 0.0)      # player.center() − global_position
const S3_SWEEP_R := 2.8              # S3 第二下「矛杆扫整圆」：身周这么大一圈都吃这一下
const S3_LIFT_KB := 6.0              # 末下挑高：真人轻击的击退按每秒 30 收掉，6 → 0.6 米（= sqrt(2 × 30 × IDS.S3_LIFT)）
const S3_TRAUMA := [0.14, 0.1, 0.1, 0.12, 0.28]
const S2_STILL := 0.05               # 蓄的最后 3 帧（按 60 帧算）全静
const S5_STILL := 0.034              # 凝矛最后 2 帧全静
const S5_PIN := 0.05                 # S5 出手前 air._t 最多走到 hit − 这么多（判定点由这里踩，悬矛时框架不会自己出手）
const S5_OVER_T := 0.12              # 镜头急拉远：头这么久（真实秒）多拉一截再回
const S5_OVER_K := 1.25
const S5_REARM := 0.2                # 悬矛：每这么久把慢动作续一次
const FETCH_BACK := 0.6              # 追矛停在矛前多远
const FETCH_FAIL := 3.0              # 到位时离矛还有这么远（被墙挡了）= 没拿到
const FETCH_POSE_SPAN := 0.18        # 追矛冲刺段：姿势时间轴从压身末（FETCH_SINK）走到这么多之后（= lz48_fetch 的探手 0.24）
# 2026-12-07 空战飞扑运镜（camera_rig.fly_follow + fly_trail.gd）：追矛 / S2 给不给看 CameraRig.fly_worth（12-08 起目标够远 / 往上爬够高才给，原来 8 米）
const TRAIL_COL := Color(0.5, 0.78, 1.0)
const TRAIL_COL_AW := Color(1.0, 0.8, 0.42)
const RING_COL := Color(0.78, 0.88, 1.0)
const RING_COL_HOT := Color(1.0, 0.86, 0.5)
const MARK_MAX := 240
const NODE_META := "lz48_m1"         # 这个模块造的画面节点都打这个记号（走查查残留用）

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null

var marks: Array = []          # 自检：[名字, 真实时刻, air._t, 附带 Dictionary]
var rounds := 0                # 这一次传承里袭了几轮（第二轮起运镜 ×0.6）

var _ph := PH_NONE
var _mdt := 0.0                # 这一帧招式时钟走了多少
var _down := false             # 攻键按着（按下那一刻起；松了就一直 false 到下一次按下）
var _hr := 0.0                 # 这一下按了多久（真实秒）
var _want := 0.0               # 有一下按键等着消费：还剩几秒（真实）；锁存期间不走
var _want_gnd := false         # 这下按键按的时候矛已经插在地上（= 本来就是要追矛 / 召矛的；false = 飞行中锁存的，落地没中就作废）
var _gp := false               # 矛在地上、键还按着：等它松手（追矛）还是按满（召矛）
var _gp_t := 0.0
var _summon := false           # 这一趟回手是召矛：接住时顿一下、还按着就转蓄力
var _hint := false
var _rig_pin := -1.0           # 姿势按在哪个时刻（< 0 = 没按）
var _cam_back := 0             # 段结束后还要补几帧回位的镜头请求
var _stun_until := 0.0         # 插着矛的真人估计硬直到什么时候（kit.now）
var _s2_serial := -1           # 已经袭过的那次插矛
var _host: WeakRef = null      # 这一轮连段打的是谁
var _s1_nochg := false         # 这一下 S1 蓄力模块没接：照常翻踢，别再问
var _s1_hold := false          # 2026-12-07 起这一下 S1 的那次按键还没松过：只有它能把 S1 按在沉身（连按时后来的按键不再把动作拉回沉身）
var _fly := {}                 # S1 飞矛：{pos, dir, left, seen}
var _s2 := {}
var _s3 := {}
var _win := 0.0
var _s4 := {}
var _s5 := {}
var _shot := {}                # S5 出膛的那把造物矛：{pos, dir, left, seen, node, aw}
var _ft := {}


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


# ================================================================ 生命周期

func begin() -> void:
	_wipe()
	rounds = 0
	marks.clear()


## 挨打 / 被抓 / 倒地 / 死的那一帧：手上这一段、缓冲、悬着的 S5 全收（已经离手的矛接着飞；慢动作 kit 已经替我放了）
func cancel() -> void:
	_end_phase("cancel")
	_want = 0.0
	_gp = false
	_down = false


func clear() -> void:
	_end_phase("clear")
	_drop_node(_shot.get("node"))
	_wipe()


func _wipe() -> void:
	_ph = PH_NONE
	_mdt = 0.0
	_down = false
	_hr = 0.0
	_want = 0.0
	_gp = false
	_gp_t = 0.0
	_summon = false
	_hint = false
	_rig_pin = -1.0
	_cam_back = 0
	_stun_until = 0.0
	_s2_serial = -1
	_host = null
	_s1_nochg = false
	_s1_hold = false
	_fly = {}
	_s2 = {}
	_s3 = {}
	_win = 0.0
	_s4 = {}
	_s5 = {}
	_shot = {}
	_ft = {}


# ================================================================ 小工具

func _air() -> Variant:
	return player.air


func _in(id: String) -> bool:
	var a: Variant = player.air
	return int(a.state) == int(a.A.ATTACK) and str(a.move_id) == id


static func _mine(id: String) -> bool:
	return id.begins_with("lz48_m1") or id == "lz48_fetch"


func _mark(name: String, data: Dictionary = {}) -> void:
	if marks.size() >= MARK_MAX:
		marks.pop_front()
	marks.append([name, float(kit.now()), float(player.air._t), data])


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _ref(w: Variant) -> Node3D:
	if not (w is WeakRef):
		return null
	var o: Variant = (w as WeakRef).get_ref()
	if IDS.ok(o) and o is Node3D and Proj.alive(o):
		return o as Node3D
	return null


static func _wr(o: Variant) -> WeakRef:
	return weakref(o) if IDS.ok(o) else null


func _aw() -> bool:
	return bool(kit.aw())


func _root() -> Variant:
	return kit.fx_root()


func _face(dir: Vector3) -> void:
	var f := _flat(dir)
	if f.length_squared() < 0.0004:
		return
	var a: Variant = player.air
	a.face_yaw = atan2(-f.x, -f.z)
	a.has_face = true


func _fwd() -> Vector3:
	var f: Vector3 = player.air._fwd()
	return f


func _palm() -> Vector3:
	var c: Vector3 = player.center()
	return c + _fwd() * 0.9 + Vector3.UP * 0.25


func _cam_hold() -> void:
	if player.cam != null:
		player.cam.duel_hold(IDS.CAM_DUEL_HOLD)


func _vel_of(t: Node3D) -> Vector3:
	if t.has_method("velocity"):
		var v: Variant = t.call("velocity")
		if v is Vector3:
			return v
	return Vector3.ZERO


func _pin_rig() -> void:
	var rig: Variant = player.air.rig
	if _rig_pin < 0.0:
		_rig_pin = float(rig._t)
	rig._t = _rig_pin
	rig.update(0.0)


func _unpin_rig() -> void:
	_rig_pin = -1.0


## 现在能不能起下一招：没在出招，或者手上这招已经过了判定（我自己的招还要过取消点、不在打空的罚时里）
func _free() -> bool:
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK):
		return true
	if not bool(a._hit_done):
		return false
	if _mine(str(a.move_id)):
		if bool(a._whiff) and float(a._whiff_pen) > 0.0:
			return false
		return float(a._t) >= float((a._atk as Dictionary).get("cancel", 99.0))
	return true


## 起一招。手上是我自己的招（段与段之间的 0 过渡）就先收掉再起；t 可能是 null / 已释放
func _goto(id: String, t: Variant) -> bool:
	var a: Variant = player.air
	if int(a.state) == int(a.A.ATTACK) and _mine(str(a.move_id)):
		a._to_idle()
	var tn: Node3D = null
	if IDS.ok(t) and t is Node3D and Proj.alive(t):
		tn = t
	return bool(a.kit_move(id, tn, false, false))


## 打空 / 拔空的收招：从现在起再过 sec 秒才能动，其中至少 min(sec, WHIFF_PEN) 是护体和雷闪都取消不了的罚时
func _recover(sec: float) -> void:
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK):
		return
	var end8: float = float((a._atk as Dictionary)["end"]) * 0.8
	var t: float = float(a._t)
	a._whiff = true
	a._hit_done = true
	a._queued = false
	var pen := minf(sec, IDS.WHIFF_PEN)
	var t_new := end8 - (sec - pen)
	if t_new >= t:
		a._t = t_new
		a.rig.update(t_new - t)
		a._whiff_pen = pen
	else:
		a._whiff_pen = sec - (end8 - t)


## 从 a 到 b 的路上有没有墙（新图的实心格子 + 物理墙，不算敌人）：有 = 停在墙前 0.5 米的那个点，没有 = b。a b 都是身体中心
func _clip(a: Vector3, b: Vector3) -> Vector3:
	var d := b - a
	var ln := d.length()
	if ln < 0.05:
		return b
	d /= ln
	var to := b
	var lv: Vector3 = player.solid_hit(a, to, 0.4)
	if lv.is_finite():
		to = lv - d * 0.5
	var w3: Variant = player.get_world_3d()
	if w3 != null:
		var q := PhysicsRayQueryParameters3D.create(a, to + d * 0.4, int(player.collision_mask))
		q.exclude = [player.get_rid()]
		var hit: Dictionary = w3.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hc: Variant = hit.get("collider")
			if not (hc is Node and ((hc as Node).is_in_group("combatants") or (hc as Node).is_in_group("remote_players") or (hc as Node).is_in_group("enemies"))):
				to = (hit["position"] as Vector3) - d * 0.5
	if (to - a).dot(d) < 0.0:
		return a
	return to


## 有路径的位移：这一帧该到 should（脚底坐标），按位置差给速度（顿帧时框架不走速度，下一帧自然补上）
func _drive(should: Vector3, dt: float) -> void:
	var pos: Vector3 = player.global_position
	var to := _clip(pos + CENTER, should + CENTER) - CENTER
	player.air.drive_vel = (to - pos) / maxf(dt, 0.001)


## 到位那一刻按位置补齐（短窗口的冲刺按帧给速度会差一截 / 冲过头）。返回补完以后的脚底坐标
func _snap(goal: Vector3) -> Vector3:
	var pos: Vector3 = player.global_position
	var to := _clip(pos + CENTER, goal + CENTER) - CENTER
	player.global_position = to
	player.velocity = Vector3.ZERO
	player.air.drive_vel = Vector3.ZERO
	return to


func _drop_node(n: Variant) -> void:
	if n is WeakRef:
		n = (n as WeakRef).get_ref()
	if not IDS.ok(n):
		return
	if (n as Object).has_method("pop"):
		(n as Object).call("pop")
	else:
		(n as Node).queue_free()


func _ask_charge(from_s1: bool) -> bool:
	var r: Variant = kit.ask("charge", "start", [from_s1])
	return r is bool and bool(r)


## 镜头请求：src 里的 dist_m（目标机距，米）换成倍率；各偏移量 × amp（rate / lag 不乘）
func _cam_mix(src: Dictionary, amp: float) -> Dictionary:
	var out := {}
	for key: String in src.keys():
		var v := float(src[key])
		match key:
			"rate", "lag":
				out[key] = v
			"dist":
				out[key] = lerpf(1.0, v, amp)
			"dist_m":
				out["dist"] = lerpf(1.0, float(kit.cam_dist(v)), amp)
			_:
				out[key] = v * amp
	return out


func _round_k() -> float:
	return IDS.CAM_ROUND2_K if rounds >= 2 else 1.0


# ================================================================ 输入

func m1_press() -> bool:
	_down = bool(kit.m1_held())
	_hr = 0.0
	_hint = false
	_mark("press", {"ph": _ph, "sp": int(kit.spear_state())})
	if _ph == PH_S1:
		_s1_hold = false        # 新的一下：起手那下必定松过了
	if not _route(true):
		_want = IDS.BUF
		_want_gnd = int(kit.spear_state()) == IDS.SP_IN_GROUND
	else:
		_want = 0.0
	return true


func m1_release() -> void:
	_down = false


## 这一下按键现在怎么处理。true = 处理掉了（起了招 / 这会儿的按键不排队）；false = 先留着（锁存 / 缓冲）
func _route(fresh: bool) -> bool:
	match _ph:
		PH_S2, PH_S3:
			return false            # 锁存：S3 到取消点出 S4
		PH_WIN:
			return _start_s4()
		PH_S1:
			return _s1_hold         # 2026-12-07：起手那下还按着 = 同一下；松过之后再按 = 下一下，排进缓冲（离脚后按矛的状态接 S2 / 锁存）
		PH_FETCH, PH_S4, PH_S5:
			return true             # 这几段里的按键不排队（S4 后自动 S5；按住 = 悬矛，看的是 _down）
	if _gp:
		return true
	match int(kit.spear_state()):
		IDS.SP_HAND:
			return _start_s1(false, false)
		IDS.SP_IN_FOE:
			return _start_s2()
		IDS.SP_IN_GROUND:
			if not fresh and not _want_gnd:
				return true         # 2026-12-07 用户：矛还在飞时锁存 / 缓冲的那下，落地没命中就作废，不替人去追矛（要追自己再点一下）
			if _down:
				_gp = true
				if fresh:
					_gp_t = 0.0
				return true
			return _start_fetch()
	return false                    # FLYING / PENDING / RETURNING：锁存，落定当帧消费


func _tick_input(rdt: float) -> void:
	if _down:
		if bool(kit.m1_held()):
			_hr += rdt
		else:
			_down = false
	# 矛在地上、键还按着：松手 = 追矛，按满 = 召矛
	if _gp:
		if _ph != PH_NONE or int(kit.spear_state()) != IDS.SP_IN_GROUND:
			_gp = false
		elif not _down:
			_gp = false
			if not _start_fetch():
				_want = IDS.BUF
				_want_gnd = true
		else:
			_gp_t += rdt
			if _gp_t >= IDS.HOLD_T:
				_gp = false
				_summon = bool(kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_ARC, "u": IDS.RET_U, "why": "summon"}))
				_mark("summon", {"ok": _summon})
	if _want > 0.0:
		var sp := int(kit.spear_state())
		var latched := sp == IDS.SP_FLYING or sp == IDS.SP_PENDING or sp == IDS.SP_RETURNING or _ph == PH_S2 or _ph == PH_S3
		if not latched:
			_want -= rdt
		if _route(false):
			_want = 0.0


# ================================================================ 每帧

func tick(dt: float, rdt: float) -> void:
	_tick_input(rdt)
	# 这一段还在不在（被闪现取消 / 换成别的招 / 自然收完）
	if _ph == PH_S3 and not _in(IDS.MV_S3):
		var a: Variant = player.air
		if int(_s3.get("i", 0)) >= IDS.S3_T.size() and int(a.state) == int(a.A.IDLE) and not bool(_s3.get("whiff", false)):
			_ph = PH_WIN
			_win = IDS.S4_WINDOW
			_unpin_rig()
			_mark("s3_end")
		else:
			_end_phase("lost")
	elif _ph == PH_WIN:
		var a2: Variant = player.air
		_win -= rdt
		if _win <= 0.0 or int(a2.state) != int(a2.A.IDLE):
			_end_phase("win_over")
	elif _ph != PH_NONE and not _in(str(PH_MOVE[_ph])):
		_end_phase("lost")
	_tick_clock(dt, rdt)
	match _ph:
		PH_S1:
			_tick_s1()
		PH_FETCH:
			_tick_fetch(dt)
		PH_S2:
			_tick_s2(dt)
		PH_S3:
			_tick_s3()
		PH_S4:
			_tick_s4(dt)
		PH_S5:
			_tick_s5(rdt)
	_tick_fly()
	_tick_shot(rdt)
	if _ph == PH_NONE and _cam_back > 0:
		_cam_back -= 1


## 招式时钟：框架已经给 air._t 走了 cdt = min(dt, 1/30) × 顿帧倍率，这里补到 min(dt, DT_MAX)（S5 凝矛期间按真实时间）
func _tick_clock(dt: float, rdt: float) -> void:
	var hs: float = Combat.time_scale()
	var src := rdt if _ph == PH_S5 else dt
	_mdt = minf(src, DT_MAX) * hs
	# 只要手上是这一套里的招就补（离脚 / 出手之后的收招、打空的罚时也一样：24 帧下收招不会多出两成）
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK) or not _mine(str(a.move_id)) or float(a._open_hold) > 0.0:
		return
	var extra: float = _mdt - float(kit.cdt())
	if extra > 0.000001:
		a._t = float(a._t) + extra
		a.rig.update(extra)


func _end_phase(why: String) -> void:
	if _ph == PH_NONE:
		return
	var was := _ph
	_ph = PH_NONE
	_unpin_rig()
	match was:
		PH_S2:
			kit.post("rush", [0.0])
		PH_S5:
			if not bool(_s5.get("fired", false)):
				kit.slowmo_end(IDS.S5_SLOW_OUT)
				_drop_node(_s5.get("node"))
				kit.fx_send(IDS.FX_FORM, _palm(), _fwd(), IDS.roll(IDS.FORM_S5_OFF, 0, _aw()))
			_s5 = {}
	_cam_back = IDS.CAM_BACK_FRAMES
	_mark("end", {"ph": was, "why": why})


# ================================================================ 空战飞扑运镜（2026-12-07，参照 MIGHTREYA；共用的在 camera_rig.fly_follow / scripts/fly_trail.gd）

## 镜头慢半拍 + 往飞的那一侧压 + 身后一条硬边光带和白速度线（拖尾脚本按路径 load：模块不 preload 共用画面脚本）
func _fly_cine(dir: Vector3, sec: float) -> void:
	if player.cam != null and player.cam.has_method("fly_follow"):
		player.cam.fly_follow(dir, sec, 1.0)
	var ft: Variant = load("res://scripts/fly_trail.gd")
	if ft != null:
		ft.attach(player, sec, TRAIL_COL_AW if _aw() else TRAIL_COL)


func _fly_cine_end() -> void:
	if player.cam != null and player.cam.has_method("fly_stop"):
		player.cam.fly_stop()
	var ft: Variant = load("res://scripts/fly_trail.gd")
	if ft != null:
		ft.stop(player)


# ================================================================ 自动索敌（2026-12-07 打击感：丢矛不再只认准星附近，身边的敌人都能锁上）

## 先照旧问 kit（锁定的 / 准星宽锥里的），没有就在 rng 米内挑一个：越近、越靠镜头前方越优先（背后的也能挑，只是排后面）
func _auto_target(from: Vector3, rng: float) -> Node3D:
	var ta: Dictionary = kit.target_or_aim({"from": from, "range": rng, "cone": IDS.S1_AUTO_CONE})
	var t: Variant = ta.get("target")
	if IDS.ok(t) and t is Node3D and Proj.alive(t):
		return t as Node3D
	var look := _flat(-(player.cam.global_basis.z as Vector3)) if player.cam != null else _fwd()
	if look.length_squared() < 0.001:
		look = _fwd()
	look = look.normalized()
	var best: Node3D = null
	var best_s := INF
	for e: Node3D in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or Proj.hidden(e) or e == player:
			continue
		var v := Proj.aim_of(e) - from
		var dist := v.length()
		if dist > rng or dist < 0.05:
			continue
		var ang := _flat(v).normalized().angle_to(look) if _flat(v).length_squared() > 0.0001 else 0.0
		var score := dist * (1.0 + ang / PI * IDS.S1_AUTO_BACK_K)
		if score < best_s:
			best_s = score
			best = e
	return best


# ================================================================ S1 翻踢掷矛

func _start_s1(skip_sink: bool, force: bool) -> bool:
	if not force and not _free():
		return false
	var ta: Dictionary = kit.target_or_aim({"range": IDS.S1_RANGE + IDS.SPEAR_MISS_ADD})
	var t: Variant = _auto_target(player.center(), IDS.S1_RANGE)
	if t == null:
		t = ta.get("target")
	if not _goto(IDS.MV_S1, t):
		return false
	_ph = PH_S1
	_s1_nochg = false
	_s1_hold = _down
	_unpin_rig()
	if IDS.ok(t) and t is Node3D:
		_face(Proj.aim_of(t as Node3D) - player.center())      # 转向锁上的敌人：后空翻正对着他踢
	elif ta.get("dir") is Vector3:
		_face(ta["dir"])
	if skip_sink:
		var a: Variant = player.air
		a._t = IDS.S1_SINK
		a.rig.update(IDS.S1_SINK)
	_mark("s1_start", {"skip": skip_sink})
	return true


func _tick_s1() -> void:
	var a: Variant = player.air
	if bool(a._hit_done):
		_ph = PH_NONE           # 矛已经离脚：剩下的只是收招
		_unpin_rig()
		return
	if not _down:
		_s1_hold = false
	if not _s1_hold or _s1_nochg:
		_unpin_rig()
		return
	if _hr >= IDS.HOLD_T:
		# 按满了：控制权交给蓄力（它 _to_idle 后起 lz48_chg）；不接就照常翻踢
		_unpin_rig()
		if _ask_charge(true):
			_ph = PH_NONE
			_cam_back = 0
			_mark("s1_to_chg", {"hr": _hr})
			return
		_s1_nochg = true
		_mark("s1_nochg", {"hr": _hr})
		return
	if _hr >= IDS.HOLD_HINT and not _hint:
		_hint = true
		kit.vfx("gather", [_root(), _palm(), 0.5, IDS.HOLD_T - IDS.HOLD_HINT, _aw()])
	if float(a._t) >= IDS.S1_SINK:
		a._t = IDS.S1_SINK      # 沉身多停：等松手 / 按满
		_pin_rig()


## 离脚（lz48_m1a 的判定点，框架经 kit 调过来）：主矛离手，飞行由这里记账
func _s1_leave(t: Variant) -> void:
	if int(kit.spear_state()) != IDS.SP_HAND:
		return
	var fwd := _fwd()
	var c: Vector3 = player.center()
	var from := c + fwd * 0.7 + Vector3.UP * 0.35
	var dir := fwd
	var stop: float = IDS.SPEAR_MISS_FREE
	var tgt: Node3D = null
	if IDS.ok(t) and t is Node3D and Proj.alive(t):
		tgt = t
	if tgt == null:
		tgt = _auto_target(from, IDS.S1_RANGE)
	if tgt != null:
		var dv := Proj.aim_of(tgt) - from
		var dist := dv.length()
		if dist > 0.05:
			dir = dv / dist
		stop = minf(IDS.SPEAR_MISS_MAX, dist + IDS.SPEAR_MISS_ADD)
	else:
		# 2026-12-07 身边没有敌人：矛顺着准星飞出去，最远 SPEAR_MISS_FREE 米（准星指着的墙 / 地面更近就插在那）
		var ta: Dictionary = kit.target_or_aim({"from": from, "lock": false, "no_snap": true, "range": IDS.SPEAR_MISS_FREE + 12.0})
		if ta.get("dir") is Vector3:
			dir = ta["dir"]
		if ta.get("point") is Vector3:
			stop = minf(stop, maxf(from.distance_to(ta["point"] as Vector3), 1.0))
	if not bool(kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": from + dir * stop, "speed": IDS.S1_SPEED})):
		return
	_fly = {"pos": from, "dir": dir, "left": stop, "seen": [], "tgt": _wr(tgt)}
	kit.fx_send(IDS.FX_THROW, from, dir * stop, IDS.roll(IDS.THROW_S1, int(IDS.S1_SPEED * 0.5), _aw()))
	Combat.hitstop(IDS.S1_STOP)
	if player.cam != null:
		player.cam.fov_punch(IDS.S1_FOV)
	kit.vfx("impact", [_root(), from, -dir, 0.5, _aw()])
	kit.vfx("flare", [from, 0.6, _aw(), 0.08])
	_mark("s1_leave", {"from": from, "dir": dir, "stop": stop, "tgt": tgt != null})


## 线段 a → b 先碰到的墙 / 地面（没有 = INF）
func _cut(a: Vector3, b: Vector3) -> Vector3:
	var sh: Vector3 = player.solid_hit(a, b, 0.4)
	if sh.is_finite():
		return sh
	var fb: float = kit.floor_y(b)
	if b.y <= fb:
		var fa: float = kit.floor_y(a)
		var ha := a.y - fa
		var hb := b.y - fb
		var k := clampf(ha / maxf(ha - hb, 0.0001), 0.0, 1.0)
		var p := a.lerp(b, k)
		p.y = float(kit.floor_y(p))
		return p
	return Vector3.INF


static func _prune(seen: Array) -> void:
	var k := 0
	while k < seen.size():
		if IDS.ok(seen[k]):
			k += 1
		else:
			seen.remove_at(k)


func _tick_fly() -> void:
	if _fly.is_empty():
		return
	if int(kit.spear_state()) != IDS.SP_FLYING:
		_fly = {}
		return
	var a: Vector3 = _fly["pos"]
	var dir: Vector3 = _fly["dir"]
	var left := float(_fly["left"])
	# 2026-12-07 追踪：锁上的目标还活着，矛头每帧对准他（他跑也追得上），射程跟着补
	var tgt: Node3D = _ref(_fly.get("tgt"))
	if tgt != null and (_fly["seen"] as Array).has(tgt):
		tgt = null                 # 判过了（被闪开 / 保护中）：不再追，按现在的方向飞完
	var tgt_d := INF
	if tgt != null and not Proj.hidden(tgt):
		var to_t := Proj.aim_of(tgt) - a
		tgt_d = to_t.length()
		if tgt_d > 0.05:
			dir = to_t / tgt_d
			_fly["dir"] = dir
		left = clampf(maxf(left, tgt_d + 1.0), 0.0, IDS.SPEAR_MISS_MAX + 10.0)
	var step := minf(IDS.S1_SPEED * _mdt, left)
	if step <= 0.0001 and left > 0.0001:
		kit.spear_set(IDS.SP_FLYING, null, a)      # 顿帧里：只报个位置，别被当成飞丢了
		return
	var b := a + dir * step
	var cut := _cut(a, b)
	if cut.is_finite() and tgt_d <= step + IDS.S1_R:
		cut = Vector3.INF          # 目标就在眼前：别让贴地的那一截把这一下截掉
	var end := cut if cut.is_finite() else b
	var seen: Array = _fly["seen"]
	_prune(seen)
	var cands: Array = kit.seg_targets(a, end, IDS.S1_R, seen)
	if tgt != null and not seen.has(tgt) and not cands.has(tgt) and tgt_d <= step + IDS.S1_HOME_R:
		cands.push_front(tgt)      # 追上了：判定半径之外差一点的也算中（追踪矛不该擦身而过）
	for e: Variant in cands:
		if not IDS.ok(e):
			continue
		var info: Dictionary = (IDS.HIT["s1"] as Dictionary).duplicate()
		info["dir"] = dir
		var res := int(kit.hit(e, info))
		seen.append(e)
		if int(kit.spear_state()) != IDS.SP_FLYING:
			_fly = {}
			return
		if res == 0:
			var sec := float((kit.last_hit as Dictionary).get("para", 0.0))
			var p := Proj.aim_of(e as Node3D)
			_fly = {}
			_stun_until = float(kit.now()) + maxf(sec, 0.3)
			kit.spear_set(IDS.SP_IN_FOE, e, p, {"para": sec, "dir": dir})
			Combat.hitstop(IDS.S1_HIT_STOP)      # 2026-12-07 打击感：钉进去那一下顿住
			if player.cam != null:
				player.cam.add_trauma(IDS.S1_TRAUMA)
				player.cam.fov_punch(IDS.S1_HIT_FOV)
			kit.vfx("impact", [_root(), p, -dir, 0.8, _aw()])
			kit.vfx("flare", [p, 0.9, _aw(), 0.08])
			kit.vfx("sparks", [_root(), p, -dir, 8, _aw()])
			_mark("s1_hit", {"para": sec, "real": bool(kit.is_real(e)), "pos": p})
			return
		if res == 1:
			# 被挡开（AI 的护体）：矛掉在他脚下
			var fp := Proj.aim_of(e as Node3D)
			fp.y = float(kit.floor_y(fp))
			_fly = {}
			kit.spear_set(IDS.SP_IN_GROUND, null, fp, {"hang": false, "drop": true, "dir": Vector3.DOWN, "why": "guard"})
			_mark("s1_block", {"pos": fp})
			return
		# -1（保护 / 队友）、2（被瞬身闪开）：穿过去，接着飞到打空的落点
	left -= step
	if cut.is_finite() or left <= 0.0001:
		_fly = {}
		kit.spear_set(IDS.SP_IN_GROUND, null, end, {"dir": dir, "why": "miss"})
		var info2: Dictionary = kit.spear_info()
		_mark("s1_miss", {"pos": info2["pos"], "hang": bool(info2["hang"]), "wall": cut.is_finite()})
		if _aw():
			# 觉醒：打空不用追，0.5 秒后矛自己弧线飞回手
			var me: WeakRef = weakref(self)
			kit.after(IDS.S1_AW_RETURN, func() -> void:
				var m: Variant = me.get_ref()
				if m != null:
					m._aw_return()
			, true)
		return
	_fly["pos"] = b
	_fly["left"] = left
	kit.spear_set(IDS.SP_FLYING, null, b)


func _aw_return() -> void:
	if int(kit.spear_state()) == IDS.SP_IN_GROUND and _ph != PH_FETCH:
		kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_ARC, "delay": 0.0, "why": "aw_miss"})


# ================================================================ 追矛

func _fetch_goal(sp: Vector3, from: Vector3) -> Vector3:
	var d := _flat(sp - (from + CENTER))
	d = d.normalized() if d.length_squared() > 0.01 else _fwd()
	var root := Vector3(sp.x, sp.y - CENTER.y, sp.z) - d * FETCH_BACK
	root.y = maxf(root.y, float(kit.floor_y(root)) + 0.4)
	return root


func _start_fetch() -> bool:
	if not _free():
		return false
	if int(kit.spear_state()) != IDS.SP_IN_GROUND:
		return true
	var sp: Vector3 = kit.spear_pos()
	var c: Vector3 = player.center()
	var dist := sp.distance_to(c)
	if dist > IDS.SPEAR_FAR:
		return true             # 太远：kit 这一帧就让它自己飞回来
	var pref: Variant = player.air.target      # kit_move 传 null 会把锁着的目标清掉：追矛不该丢目标
	if not _goto(IDS.MV_FETCH, null):
		return false
	if IDS.ok(pref) and Proj.alive(pref):
		player.air.target = pref
	_ph = PH_FETCH
	_unpin_rig()
	kit.spear_keep(IDS.FETCH_SINK + IDS.FETCH_MAX + 0.4)
	_face(sp - c)
	_ft = {"from": player.global_position, "sp": sp, "dash": clampf(dist / IDS.FETCH_SPEED, IDS.FETCH_MIN, IDS.FETCH_MAX), "go": false, "dist": dist}
	_mark("fetch_start", {"dist": dist})
	return true


func _tick_fetch(dt: float) -> void:
	var a: Variant = player.air
	if int(kit.spear_state()) != IDS.SP_IN_GROUND:
		_recover(0.2)           # 矛被别的事收走了（E 归矛 / 自动回手）
		_end_phase("fetch_gone")
		return
	var mt: float = float(a._t)
	var sp: Vector3 = _ft["sp"]
	_face(sp - player.center())
	if mt < IDS.FETCH_SINK:
		a.drive_vel = Vector3.ZERO
		_ft["from"] = player.global_position
		return
	var from: Vector3 = _ft["from"]
	var goal := _fetch_goal(sp, from)
	if not bool(_ft["go"]):
		_ft["go"] = true
		kit.fx_send(IDS.FX_RUSH, from + CENTER, goal - from, IDS.roll(IDS.RUSH_FETCH, 0, _aw()))
		kit.vfx("streaks", [_root(), from + CENTER, (goal - from).normalized(), minf(from.distance_to(goal), 6.0), _aw(), 0.2])
		if CameraRig.fly_worth(from, goal):
			_fly_cine(goal - from, float(_ft["dash"]))
		_mark("fetch_go")
	var k := clampf((mt - IDS.FETCH_SINK) / float(_ft["dash"]), 0.0, 1.0)
	if k < 1.0:
		# 12-07 追矛最长冲 0.5 秒（矛飞得远了）：姿势按冲刺进度走（压身 → 放平前冲 → 到矛边探手），不按招式时钟提前刹住
		_rig_pin = IDS.FETCH_SINK + k * FETCH_POSE_SPAN
		a.rig._t = _rig_pin
		a.rig.update(0.0)
		_drive(from.lerp(goal, k), dt)
		return
	# 到位：补齐位置，拔起来
	_unpin_rig()
	_fly_cine_end()
	var at := _snap(goal)
	if (at + CENTER).distance_to(sp) > FETCH_FAIL:
		_recover(0.3)
		_end_phase("fetch_blocked")
		return
	kit.vfx("afterglow", [_root(), from + CENTER, at + CENTER, _aw(), 0.25])
	kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"why": "fetch"})
	Combat.hitstop(IDS.FETCH_STOP)
	if player.cam != null:
		player.cam.add_trauma(IDS.FETCH_TRAUMA)
	_mark("fetch_pull", {"moved": from.distance_to(at)})
	_ph = PH_NONE
	_cam_back = IDS.CAM_BACK_FRAMES
	# 2026-12-07 用户：「第一段没命中、过去捡矛后又自动攻击了」→ 拔起来就收手（矛回到手里 / 肩后），不再自动接 S1 后空翻、也不转蓄力；
	# 要再打再点一下「攻」。追矛时那次按键已经松过，_down 清掉，免得这下的按住被当成新的长按
	_down = false
	_want = 0.0
	_recover(0.15)


# ================================================================ S2 雷蓄猛冲

func _start_s2() -> bool:
	if not _free():
		return false
	var info: Dictionary = kit.spear_info()
	var host: Variant = info.get("host")
	if not IDS.ok(host) or not (host is Node3D) or not Proj.alive(host):
		return true             # 宿主没了：kit 会把矛收回来
	if int(info["serial"]) == _s2_serial:
		# 一次插矛只能袭一次（上一次被打断了）：这一下改成召矛
		_summon = bool(kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_ARC, "u": IDS.RET_U, "why": "summon"}))
		_mark("s2_again")
		return true
	var hn := host as Node3D
	var dist := Proj.aim_of(hn).distance_to(player.center())
	if dist > IDS.S2_RANGE:
		kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_LINE, "why": "s2_far"})
		_mark("s2_far", {"dist": dist})
		return true
	if not _goto(IDS.MV_S2, hn):
		return false
	_ph = PH_S2
	_unpin_rig()
	_s2_serial = int(info["serial"])
	_host = weakref(hn)
	rounds += 1
	kit.spear_keep(IDS.S2_KEEP)
	var short := dist < IDS.S2_SHORT_DIST
	var charge: float = IDS.S2_SHORT_CHARGE if short else IDS.S2_CHARGE
	var rush: float = IDS.S2_SHORT_RUSH if short else clampf(dist / IDS.S2_SPEED, IDS.S2_MIN, IDS.S2_MAX)
	_s2 = {"short": short, "charge": charge, "rush": rush, "dist": dist, "from": player.global_position, "go": false, "stance": -1.0, "t_arr": 0.0,
		"amp": smoothstep(IDS.CAM_S2_NEAR, IDS.CAM_S2_FAR, dist) * _round_k()}
	_face(Proj.aim_of(hn) - player.center())
	var c: Vector3 = player.center()
	kit.fx_send(IDS.FX_RUSH, c, Proj.aim_of(hn) - c, IDS.roll(IDS.RUSH_SHORT if short else IDS.RUSH_CHARGE, int(charge * 100.0), _aw()))
	kit.vfx("gather", [_root(), c, 1.4, charge - S2_STILL, _aw()])
	_mark("s2_start", {"dist": dist, "short": short, "charge": charge, "rush": rush})
	return true


func _s2_goal(hn: Node3D) -> Vector3:
	var hc := Proj.aim_of(hn)
	var from: Vector3 = _s2["from"]
	var d := hc - (from + CENTER)
	d = d.normalized() if d.length_squared() > 0.01 else _fwd()
	var root := hc - d * (IDS.S2_STOP_DIST + maxf(Proj.body_r(hn) - 0.3, 0.0)) - CENTER
	root.y = maxf(root.y, float(kit.floor_y(root)) + 0.4)      # 冲到地面目标身边：落点抬高一点，别蹭地落地
	return root


func _stunned(hn: Node3D) -> bool:
	if float(kit.now()) < _stun_until:
		return true
	var rig: Variant = hn.get("rig")
	if rig != null and is_instance_valid(rig):
		var nm := str((rig as Object).get("last_name"))
		for p: String in IDS.EVID_YES:
			if nm.begins_with(p):
				return true
	return false


func _tick_s2(dt: float) -> void:
	var a: Variant = player.air
	_cam_hold()
	var hn := _ref(_host)
	if hn == null:
		_recover(0.25)          # 冲到一半目标没了：矛由 kit 收回
		_end_phase("s2_lost")
		return
	_face(Proj.aim_of(hn) - player.center())
	var stance := float(_s2["stance"])
	if stance >= 0.0:
		# 到位时他不在硬直里：摆 S2_STANCE 秒架势再拔（对面这段时间看得到起手预告）
		a._t = float(_s2["t_arr"])
		_pin_rig()
		a.drive_vel = Vector3.ZERO
		stance -= _mdt
		_s2["stance"] = stance
		if stance <= 0.0:
			_begin_s3()
		return
	var mt: float = float(a._t)
	var charge := float(_s2["charge"])
	if mt < charge:
		a.drive_vel = Vector3.ZERO
		_s2["from"] = player.global_position
		if mt >= charge - S2_STILL:
			_pin_rig()          # 最后 3 帧：人、电弧全静（镜头这时已经到位）
		return
	_unpin_rig()
	var from: Vector3 = _s2["from"]
	var goal := _s2_goal(hn)
	var short := bool(_s2["short"])
	if not bool(_s2["go"]):
		_s2["go"] = true
		var c: Vector3 = from + CENTER
		var dv := goal - from
		if player.cam != null:
			player.cam.fov_punch(IDS.S2_SHORT_FOV if short else IDS.S2_FOV)
			if not short:
				player.cam.kick_rush(IDS.S2_KICK)
				player.cam.add_trauma(IDS.S2_TRAUMA)
		kit.fx_send(IDS.FX_RUSH, c, dv, IDS.roll(IDS.RUSH_GO, int(float(_s2["rush"]) * 100.0), _aw()))
		kit.post("pulse", [c, 0.6 if short else 1.0])
		kit.vfx("flare", [c, 1.0, _aw(), 0.1])
		kit.vfx("streaks", [_root(), c, dv.normalized() if dv.length_squared() > 0.01 else _fwd(), minf(dv.length(), 12.0), _aw(), 0.25])
		if not short and CameraRig.fly_worth(from, goal):
			_fly_cine(dv, float(_s2["rush"]))
		_mark("s2_go", {"from": from})
	var k := clampf((mt - charge) / float(_s2["rush"]), 0.0, 1.0)
	if not short:
		kit.post("rush", [sin(k * PI) * 0.6 + 0.4])
	if k < 1.0:
		_drive(from.lerp(goal, k), dt)
		return
	# 到位：补齐位置 + 顿帧（招牌时刻之一）
	_fly_cine_end()
	var at := _snap(goal)
	kit.post("rush", [0.0])
	Combat.hitstop(IDS.S2_ARRIVE_STOP)
	if player.cam != null:
		player.cam.push_in(IDS.S2_ARRIVE_PUSH)
	var hc := Proj.aim_of(hn)
	kit.fx_send(IDS.FX_RUSH, at + CENTER, hc - (at + CENTER), IDS.roll(IDS.RUSH_ARRIVE, 0, _aw()))
	kit.vfx("afterglow", [_root(), from + CENTER, at + CENTER, _aw(), 0.3])
	_s2["t_arr"] = mt
	_mark("s2_arrive", {"moved": from.distance_to(at), "gap": hc.distance_to(at + CENTER), "from": from, "at": at})
	if bool(kit.is_real(hn)) and not _stunned(hn):
		_s2["stance"] = IDS.S2_STANCE
		a._pvp_notice(IDS.S2_STANCE)
		_mark("s2_stance")
		return
	_begin_s3()


## 到位了：拔得到就进 S3；拔空（矛已经不在他身上 / 他离到位点超过 S3_MISS_DIST）= 矛回手、不伤害、S3_MISS_END 秒收招
func _begin_s3() -> void:
	var hn := _ref(_host)
	var miss := hn == null or int(kit.spear_state()) != IDS.SP_IN_FOE
	if not miss:
		var c: Vector3 = player.center()
		miss = Proj.aim_of(hn).distance_to(c) > IDS.S3_MISS_DIST + Proj.body_r(hn)
	if miss:
		_pull_miss()
		return
	if not _goto(IDS.MV_S3, hn):
		_end_phase("s3_refused")
		return
	_ph = PH_S3
	_unpin_rig()
	_s3 = {"i": 0, "whiff": false, "u": 0.0}
	_mark("s3_start")


func _pull_miss() -> void:
	if int(kit.spear_state()) == IDS.SP_IN_FOE:
		kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_LINE, "why": "pull_miss"})
	_s3["whiff"] = true
	_recover(IDS.S3_MISS_END)
	_mark("pull_miss")
	_end_phase("pull_miss")


# ================================================================ S3 拔矛乱舞

func _tick_s3() -> void:
	var a: Variant = player.air
	_cam_hold()
	var hn := _ref(_host)
	if hn == null:
		_s3["whiff"] = true
		_recover(0.25)          # 打到一半目标没了（第一下就打死了）：矛还插着的话 kit 会收
		_end_phase("s3_lost")
		return
	var hc := Proj.aim_of(hn)
	var c: Vector3 = player.center()
	var to_h := _flat(hc - c)
	var bf := to_h.normalized() if to_h.length_squared() > 0.01 else _fwd()
	_face(bf)
	# 贴住他（挨打的人会被打退一点）
	var stick := hc - bf * (IDS.S2_STOP_DIST + maxf(Proj.body_r(hn) - 0.3, 0.0)) - CENTER
	stick.y = maxf(stick.y, float(kit.floor_y(stick)) + 0.4)
	var pos: Vector3 = player.global_position
	a.drive_vel = ((stick - pos) * 8.0).limit_length(22.0)
	var mt: float = float(a._t)
	var i := int(_s3["i"])
	while i < IDS.S3_T.size() and mt >= float(IDS.S3_T[i]):
		_s3["i"] = i + 1
		_s3_hit(i, hn, bf)
		if _ph != PH_S3:
			return
		i += 1
	# S3 里按过攻：到取消点出 S4
	if _want > 0.0 and i >= IDS.S3_T.size() and mt >= IDS.S3_CANCEL:
		if _start_s4():
			_want = 0.0


func _s3_hit(i: int, hn: Node3D, bf: Vector3) -> void:
	var last := i == IDS.S3_T.size() - 1
	var info: Dictionary = (IDS.HIT["s3_last" if last else "s3"] as Dictionary).duplicate()
	info["u"] = float(IDS.S3_U[i])
	var side := bf.cross(Vector3.UP).normalized()
	var dir := bf
	match i:
		1:
			dir = (bf * 0.5 + side).normalized()                    # 回身横扫
		2:
			dir = (bf + Vector3.UP * 0.25).normalized()             # 腾身双踢
		3:
			dir = (bf + Vector3.DOWN * 0.15).normalized()           # 反手下劈（压得很浅：别把人砸进地里）
		4:
			dir = (bf * 0.25 + Vector3.UP).normalized()             # 旋身上挑：把他挑高
			info["kb"] = S3_LIFT_KB
	info["dir"] = dir
	var res := int(kit.hit(hn, info))
	var got := float((kit.last_hit as Dictionary).get("u2", 0.0)) if res >= 0 else 0.0
	if i == 0:
		# 拔：不管这一下打没打进去，矛都离开他的身体
		if res >= 0:
			if int(kit.spear_state()) == IDS.SP_IN_FOE:
				kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"why": "pull"})
		else:
			_pull_miss()
			return
	elif res < 0:
		# 打在保护上：立刻收招，罚时里护体和雷闪都取消不了
		_s3["whiff"] = true
		_recover(IDS.WHIFF_PEN)
		_mark("s3_whiff", {"i": i})
		_end_phase("s3_whiff")
		return
	if i == 1:
		var one: Dictionary = (IDS.HIT["s3"] as Dictionary).duplicate()
		one["u"] = float(IDS.S3_U[i])
		kit.area(player.center(), S3_SWEEP_R, one, [hn])           # 矛杆扫整圆：身周别的敌人也吃这一下
	_s3["u"] = float(_s3["u"]) + got
	var hc := Proj.aim_of(hn)
	var contact := hc - bf * minf(Proj.body_r(hn), 0.8)
	Combat.hitstop(float(IDS.S3_STOP[i]))
	if player.cam != null:
		player.cam.add_trauma(float(S3_TRAUMA[i]))
		if last:
			player.cam.push_in(0.05)
	kit.fx_send(IDS.FX_MELEE, contact, dir, IDS.roll(i, 0, _aw()))
	kit.vfx("impact", [_root(), contact, -dir, 0.55 + 0.1 * float(i), _aw()])
	if last:
		kit.post("pulse", [contact, 1.0])
		kit.vfx("ring", [_root(), contact, dir, 1.5, _aw()])
	else:
		kit.vfx("sparks", [_root(), contact, dir, 5, _aw()])
	_mark("s3_%d" % i, {"u": got, "res": res})


# ================================================================ S4 踢飞后撤

func _s4_sample() -> void:
	var cf: Vector3 = player.cam.flat_forward() if player.cam != null else _fwd()
	_s4["sv"] = kit.stick()
	_s4["wd"] = kit.stick_dir(true)
	_s4["cf"] = cf


func _start_s4() -> bool:
	var hn := _ref(_host)
	if hn == null:
		_end_phase("s4_nohost")
		return true
	var was_win := _ph == PH_WIN
	var t3 := float(player.air._t)
	if not _goto(IDS.MV_S4, hn):
		return false
	_ph = PH_S4
	_unpin_rig()
	_s4 = {"hit": false, "from": Vector3.ZERO, "to": Vector3.ZERO, "real": false, "up": false}
	_s4_sample()        # 起手这一帧先采一次（24 帧下判定前只有三帧）
	_mark("s4_start", {"at": t3, "win": was_win})
	return true


func _tick_s4(dt: float) -> void:
	var a: Variant = player.air
	_cam_hold()
	var mt: float = float(a._t)
	if not bool(_s4["hit"]):
		var hn := _ref(_host)
		if hn != null:
			_face(Proj.aim_of(hn) - player.center())
		if mt < IDS.S4_HIT:
			_s4_sample()        # 方向 = 判定前一帧的摇杆
			a.drive_vel = Vector3.ZERO
			return
		_s4_kick(hn)
		if _ph != PH_S4:
			return
	# 蹬完：自己反方向后撤（按位置记账）
	var k := clampf((mt - IDS.S4_HIT) / (IDS.S4_BACK_END - IDS.S4_HIT), 0.0, 1.0)
	var from: Vector3 = _s4["from"]
	var to: Vector3 = _s4["to"]
	if k < 1.0:
		_drive(from.lerp(to, 1.0 - (1.0 - k) * (1.0 - k)), dt)
		return
	var at := _snap(to)
	_mark("s4_back", {"moved": from.distance_to(at), "from": from, "at": at})
	_start_s5()


func _s4_kick(hn: Node3D) -> void:
	_s4["hit"] = true
	if hn == null:
		_recover(IDS.WHIFF_PEN)
		_end_phase("s4_lost")
		return
	var c: Vector3 = player.center()
	var hc := Proj.aim_of(hn)
	var to_h := _flat(hc - c)
	var bf := to_h.normalized() if to_h.length_squared() > 0.01 else _fwd()
	var sv: Vector2 = _s4["sv"]
	var pushed := sv.length() >= IDS.STICK_PUSH
	var fd: Vector3 = _s4["wd"] if pushed else _s4["cf"]
	fd = _flat(fd)
	fd = fd.normalized() if fd.length_squared() > 0.0001 else bf
	var lim := deg_to_rad(IDS.S4_CLAMP_DEG)
	var ang := bf.signed_angle_to(fd, Vector3.UP)
	var up := pushed and absf(ang) > lim        # 摇杆往回拉 = 上挑
	var dir: Vector3
	if up:
		dir = (bf * 0.22 + Vector3.UP).normalized()
	else:
		fd = bf.rotated(Vector3.UP, clampf(ang, -lim, lim))
		dir = (fd + Vector3.UP * IDS.S4_UP).normalized()
	var real := bool(kit.is_real(hn))
	if real:
		# 打真人：仰角夹住（往下踢会把人砸进地里，往上挑也别直上直下）
		var y := clampf(dir.y, IDS.S4_REAL_Y_MIN, IDS.S4_REAL_Y_MAX)
		var f := _flat(dir)
		f = f.normalized() if f.length_squared() > 0.0001 else bf
		dir = f * sqrt(1.0 - y * y) + Vector3.UP * y
	var info: Dictionary = (IDS.HIT["s4"] as Dictionary).duplicate()
	info["dir"] = dir
	info["launch"] = "up" if up else "fwd"
	var res := int(kit.hit(hn, info))
	_s4["real"] = real
	_s4["up"] = up
	if res < 0:
		_recover(IDS.WHIFF_PEN)
		_mark("s4_whiff")
		_end_phase("s4_whiff")
		return
	var contact := hc - bf * minf(Proj.body_r(hn), 0.8)
	Combat.hitstop(IDS.S4_STOP)
	if player.cam != null:
		player.cam.impact(0.6)
		player.cam.add_trauma(0.35)
	kit.fx_send(IDS.FX_MELEE, contact, dir, IDS.roll(IDS.MELEE_KICK, 1 if up else 0, _aw()))
	kit.vfx("impact", [_root(), contact, -dir, 1.1, _aw()])
	kit.vfx("ring", [_root(), contact, dir, 1.2, _aw()])
	# 后撤：踢的反方向（上挑 = 朝后翻），找一个站得住的落点
	var back := -_flat(dir)
	back = -bf if up or back.length_squared() < 0.01 else back.normalized()
	var want: float = IDS.S4_FLIP if up else IDS.S4_BACK
	var from: Vector3 = player.global_position
	var to := from
	for q: float in [1.0, 0.75, 0.5, 0.25]:
		var p := from + back * want * q
		p.y = maxf(p.y, float(kit.floor_y(p)) + 0.6)
		if bool(player.air._legal(p, c)):
			to = p
			break
	_s4["from"] = from
	_s4["to"] = to
	kit.ask("blink", "leave_shade", [from])                # 原地留一个雷影（lz_blink 还没写这个函数时静默跳过）
	kit.fx_send(IDS.FX_MELEE, c, to - from, IDS.roll(IDS.MELEE_BACK, 0, _aw()))
	kit.vfx("afterglow", [_root(), c, to + CENTER, _aw(), 0.3])
	_mark("s4_kick", {"dir": dir, "up": up, "pushed": pushed, "ang": rad_to_deg(ang), "u": float((kit.last_hit as Dictionary).get("u2", 0.0)), "real": real, "bf": bf})


# ================================================================ S5 雷殛弹射

func _start_s5() -> void:
	var hn := _ref(_host)
	if not _goto(IDS.MV_S5, hn):
		_end_phase("s5_refused")
		return
	_ph = PH_S5
	_unpin_rig()
	# 踢中的是真人、或者附近还有别的真人：不动时间，只压暗去色
	var slow := not bool(_s4.get("real", false)) and (kit.reals_near(IDS.SLOW_REAL_R) as Array).is_empty()
	if slow:
		kit.slowmo(float(IDS.S5_SLOW[0]), float(IDS.S5_SLOW[1]), float(IDS.S5_SLOW[2]))
	else:
		kit.post("dim", [0.6, IDS.S5_DIM])
	var palm := _palm()
	var node: Variant = IDS.soft("spear", "make", [_root(), kit.spear_len(), _aw()])
	if IDS.ok(node):
		(node as Node).set_meta(NODE_META, true)
		IDS.call_on(node, "hover", [player, Vector3(0.45, 1.25, -0.9)])
	_s5 = {"rt": 0.0, "fired": false, "hover": false, "slow": slow, "rearm": float(IDS.S5_SLOW[1]) - 0.1, "armed": true,
		"tgt": _wr(hn), "node": _wr(node), "swaps": 0}
	kit.fx_send(IDS.FX_FORM, palm, _fwd(), IDS.roll(IDS.FORM_S5, 0, _aw()))
	kit.vfx("gather", [_root(), palm, 0.9, IDS.S5_FORM - S5_STILL, _aw()])
	_mark("s5_start", {"slow": slow, "ts": Engine.time_scale})


func _tick_s5(rdt: float) -> void:
	var a: Variant = player.air
	if bool(_s5.get("fired", true)):
		_ph = PH_NONE
		return
	_cam_hold()
	var rt := float(_s5["rt"]) + rdt
	_s5["rt"] = rt
	_s5_retarget()
	var tn := _ref(_s5.get("tgt"))
	if tn != null:
		_face(Proj.aim_of(tn) - player.center())
	a.drive_vel = Vector3.ZERO
	a._t = minf(rt, IDS.S5_FORM - S5_PIN)      # 判定点由这里踩
	if rt < IDS.S5_FORM:
		if rt >= IDS.S5_FORM - S5_STILL:
			_pin_rig()          # 翻白之后全静两帧
		return
	# 凝好了：还按着 = 悬在掌前（最多 S5_HOLD_MAX 秒、真实总时长不超过 S5_REAL_MAX），松手才射
	if _down and rt - IDS.S5_FORM < IDS.S5_HOLD_MAX and rt < IDS.S5_REAL_MAX:
		_pin_rig()
		if not bool(_s5["hover"]):
			_s5["hover"] = true
			kit.fx_send(IDS.FX_FORM, _palm(), _fwd(), IDS.roll(IDS.FORM_S5_HOLD, 0, _aw()))
			_mark("s5_hover")
		if bool(_s5["slow"]) and rt >= float(_s5["rearm"]):
			_s5["rearm"] = rt + S5_REARM
			kit.slowmo(float(IDS.S5_SLOW[0]), S5_REARM + 0.1, float(IDS.S5_SLOW[2]))      # 悬矛时慢动作跟着延长
		return
	_s5_fire()


## 凝矛 / 悬矛期间推摇杆换靶：摇杆指的方向 S5_RETARGET_DEG 度内、S5_RETARGET_RANGE 米内最贴近的另一个敌人（推一次换一次）
func _s5_retarget() -> void:
	var sv: Vector2 = kit.stick()
	if sv.length() < IDS.STICK_DEAD:
		_s5["armed"] = true
		return
	if not bool(_s5["armed"]):
		return
	var wd: Vector3 = kit.stick_dir(true)
	wd = _flat(wd)
	if wd.length_squared() < 0.0001:
		return
	wd = wd.normalized()
	var c: Vector3 = player.center()
	var cur := _ref(_s5.get("tgt"))
	var best: Node3D = null
	var ba := deg_to_rad(IDS.S5_RETARGET_DEG)
	for e: Variant in kit.foes():
		if not IDS.ok(e) or not (e is Node3D) or e == cur:
			continue
		var v := Proj.aim_of(e as Node3D) - c
		if v.length() > IDS.S5_RETARGET_RANGE:
			continue
		var f := _flat(v)
		if f.length_squared() < 0.01:
			continue
		var ang := f.normalized().angle_to(wd)
		if ang < ba:
			ba = ang
			best = e
	if best == null:
		return
	_s5["armed"] = false
	_s5["tgt"] = weakref(best)
	_s5["swaps"] = int(_s5["swaps"]) + 1
	player.air.target = best
	kit.vfx("flare", [Proj.aim_of(best), 0.5, _aw(), 0.08])
	_mark("s5_retarget", {"ang": rad_to_deg(ba)})


func _s5_fire() -> void:
	if bool(_s5.get("fired", true)):
		return
	_s5["fired"] = true
	var a: Variant = player.air
	a._hit_done = true
	a._t = maxf(float(a._t), IDS.S5_FORM)
	_unpin_rig()
	kit.slowmo_end(IDS.S5_SLOW_OUT)
	var from := _palm()
	var tn := _ref(_s5.get("tgt"))
	var dir := _fwd()
	var point := from + dir * IDS.S5_RANGE
	if tn != null:
		var p := Proj.aim_of(tn)
		p += _vel_of(tn) * (from.distance_to(p) / IDS.S5_SPEED)      # 被踢飞的人还在飞：打提前量
		if p.distance_squared_to(from) > 0.01:
			dir = (p - from).normalized()
		point = p
	else:
		var ta: Dictionary = kit.target_or_aim({"from": from, "range": IDS.S5_RANGE})
		if ta.get("dir") is Vector3:
			dir = ta["dir"]
		if ta.get("point") is Vector3:
			point = ta["point"]
		var tt: Variant = ta.get("target")
		if IDS.ok(tt) and tt is Node3D:
			tn = tt
	_face(dir)
	var node: Variant = _s5.get("node")
	if node is WeakRef:
		node = (node as WeakRef).get_ref()
	IDS.call_on(node, "fly", [from, from + dir * IDS.S5_RANGE, IDS.S5_SPEED, Callable()])
	_drop_node(_shot.get("node"))
	_shot = {"pos": from, "dir": dir, "left": IDS.S5_RANGE, "seen": [], "node": _wr(node), "aw": _aw()}
	kit.volley(tn, point)       # 雷影跟着掷影矛
	kit.fx_send(IDS.FX_THROW, from, dir * IDS.S5_RANGE, IDS.roll(IDS.THROW_S5, int(IDS.S5_SPEED * 0.5), _aw()))
	if player.cam != null:
		player.cam.fov_punch(6.0)
		player.cam.add_trauma(0.3)
	kit.post("pulse", [from, 0.8])
	kit.vfx("ring", [_root(), from, dir, 1.1, _aw()])
	kit.vfx("flare", [from, 1.2, _aw(), 0.1])
	_mark("s5_fire", {"rt": float(_s5["rt"]), "hover": bool(_s5["hover"]), "slow": bool(_s5["slow"]), "swaps": int(_s5["swaps"]), "ts": Engine.time_scale, "dir": dir})
	_ph = PH_NONE
	_cam_back = IDS.CAM_BACK_FRAMES


## 出膛的 S5 矛（造物，不动主矛状态）：按真实时间飞（子弹时间收尾那几帧也是 110 米 / 秒）
func _tick_shot(rdt: float) -> void:
	if _shot.is_empty():
		return
	var a: Vector3 = _shot["pos"]
	var dir: Vector3 = _shot["dir"]
	var left := float(_shot["left"])
	var step := minf(IDS.S5_SPEED * minf(rdt, DT_MAX) * Combat.time_scale(), left)
	if step <= 0.0001:
		return
	var b := a + dir * step
	var cut := _cut(a, b)
	var end := cut if cut.is_finite() else b
	var seen: Array = _shot["seen"]
	_prune(seen)
	for e: Variant in kit.seg_targets(a, end, IDS.S5_R, seen):
		if not IDS.ok(e):
			continue
		var real := bool(kit.is_real(e))
		var info: Dictionary = (IDS.HIT["s5"] as Dictionary).duplicate()
		info["dir"] = dir
		if not real:
			info.erase("launch")        # 打怪：重击不击飞，后面接链电
		var res := int(kit.hit(e, info))
		seen.append(e)
		if _shot.is_empty():
			return
		if res == 0 or res == 1:
			_shot_impact(e as Node3D, dir, res == 0, real)
			return
	left -= step
	if cut.is_finite() or left <= 0.0001:
		_shot_miss(end)
		return
	_shot["pos"] = b
	_shot["left"] = left


func _shot_impact(e: Node3D, dir: Vector3, clean: bool, real: bool) -> void:
	var aw_on := bool(_shot.get("aw", false))
	var p := Proj.aim_of(e)
	var got := float((kit.last_hit as Dictionary).get("u2", 0.0))
	_drop_node(_shot.get("node"))
	_shot = {}
	Combat.hitstop(0.09)
	if player.cam != null:
		player.cam.add_trauma(0.45)
		player.cam.impact(0.5)
	kit.post("pulse", [p, 1.2])
	kit.vfx("impact", [_root(), p, -dir, 1.5, aw_on])
	kit.vfx("flare", [p, 1.4, aw_on, 0.12])
	var chain := 0
	if clean and not real:
		# 打怪：链电弹到 S5_CHAIN_R 米内另外 S5_CHAIN_N 个（一跳一跳来）
		for o: Variant in kit.area_targets(p, IDS.S5_CHAIN_R, [e]):
			if chain >= IDS.S5_CHAIN_N:
				break
			if not IDS.ok(o) or bool(kit.is_real(o)):
				continue
			chain += 1
			var me: WeakRef = weakref(self)
			var wo: WeakRef = weakref(o)
			kit.after(0.06 * float(chain), func() -> void:
				var m: Variant = me.get_ref()
				if m != null:
					m._chain_hit(wo, p, aw_on)
			, true)
	if clean and aw_on:
		# 觉醒：追加一道落雷
		var me2: WeakRef = weakref(self)
		var we: WeakRef = weakref(e)
		kit.vfx("strike", [_root(), p, 2.0, true, {"lead": 0.15}])
		kit.after(0.15, func() -> void:
			var m: Variant = me2.get_ref()
			if m != null:
				m._aw_strike(we)
		, true)
	_mark("s5_hit", {"u": got, "chain": chain, "real": real, "clean": clean})


func _chain_hit(wo: WeakRef, from: Vector3, aw_on: bool) -> void:
	var e := _ref(wo)
	if e == null:
		return
	var p := Proj.aim_of(e)
	var info: Dictionary = (IDS.HIT["s5_chain"] as Dictionary).duplicate()
	info["dir"] = (p - from).normalized() if p.distance_squared_to(from) > 0.01 else Vector3.UP
	var res := int(kit.hit(e, info))
	kit.vfx("bolt", [_root(), from, p, aw_on])
	kit.vfx("impact", [_root(), p, -(info["dir"] as Vector3), 0.6, aw_on])
	_mark("s5_chain", {"res": res, "u": float((kit.last_hit as Dictionary).get("u2", 0.0)) if res >= 0 else 0.0})


func _aw_strike(we: WeakRef) -> void:
	var e := _ref(we)
	if e == null:
		return
	var res := int(kit.hit(e, {"u": IDS.S5_AW_U, "heavy": false, "kb": 1.0, "dir": Vector3.DOWN}))
	_mark("s5_aw", {"res": res, "u": float((kit.last_hit as Dictionary).get("u2", 0.0)) if res >= 0 else 0.0})


## 打空：离地 ≤ S5_ROD_H 成雷桩，否则消散
func _shot_miss(p: Vector3) -> void:
	var aw_on := bool(_shot.get("aw", false))
	_drop_node(_shot.get("node"))
	_shot = {}
	var fy := float(kit.floor_y(p))
	var h := p.y - fy
	var rod := -1
	if h <= IDS.S5_ROD_H:
		var rp := Vector3(p.x, fy, p.z)
		rod = int(kit.add_rod(rp))
		kit.vfx("impact", [_root(), rp, Vector3.UP, 1.2, aw_on])
	else:
		kit.vfx("sparks", [_root(), p, Vector3.UP, 6, aw_on])
	_mark("s5_miss", {"h": h, "rod": rod, "pos": p})


# ================================================================ 框架回调

func on_proj(kind: String, _id: String, t: Variant) -> bool:
	if kind == "s1":
		_s1_leave(t)
		return true
	if kind == "s5":
		_s5_fire()
		return true
	return false


func on_event(ev: String, data: Dictionary) -> void:
	if ev != "spear":
		return
	var to := int(data.get("to", -1))
	var why := str(data.get("why", ""))
	if int(data.get("from", -1)) == IDS.SP_FLYING and to != IDS.SP_FLYING:
		_fly = {}
	if to == IDS.SP_IN_FOE:
		_host = _wr(data.get("host"))
		if why == "confirm":
			_stun_until = maxf(_stun_until, float(kit.now()) + 0.3)
	elif to == IDS.SP_HAND:
		var was := _summon
		_summon = false
		if was and why == "return":
			# 召矛：接住的那一下顿一顿；还按着就 0 过渡进凝雷架势
			Combat.hitstop(IDS.SUMMON_STOP)
			_mark("summon_catch", {"down": _down})
			if _down and _ph == PH_NONE and _free():
				_ask_charge(false)
	elif to == IDS.SP_IN_GROUND or to == IDS.SP_RETURNING:
		if to == IDS.SP_IN_GROUND:
			_summon = false


func cam() -> Dictionary:
	match _ph:
		PH_S2:
			if float(_s2.get("stance", -1.0)) >= 0.0:
				return _cam_mix(IDS.CAM_S3, _round_k())
			var amp := float(_s2.get("amp", 1.0))
			if bool(_s2.get("go", false)):
				return _cam_mix(IDS.CAM_S2_RUSH, amp)
			return _cam_mix(IDS.CAM_S2_CHARGE, amp)
		PH_S3, PH_WIN, PH_S4:
			return _cam_mix(IDS.CAM_S3, _round_k())
		PH_S5:
			# 急拉远：先过冲再回；慢动作里镜头的平滑也按游戏时间走，所以 rate 要除以 time_scale
			var out := _cam_mix(IDS.CAM_S5, _round_k())
			if float(_s5.get("rt", 0.0)) < S5_OVER_T:
				out["dist"] = lerpf(1.0, float(out["dist"]), S5_OVER_K)
			out["rate"] = float(IDS.CAM_S5["rate"]) / maxf(Engine.time_scale, 0.05)
			return out
		PH_FETCH:
			return IDS.CAM_FETCH
	if _cam_back > 0:
		return IDS.CAM_BACK
	return {}


func btn_text(id: String) -> String:
	if id != "attack":
		return ""
	match _ph:
		PH_S3, PH_WIN:
			return IDS.BTN_KICK
		PH_S5:
			return IDS.BTN_FIRE
	return ""


## 「攻」外面那圈：S3 起到窗口关上的倒计时；S5 凝矛的进度、悬矛还能悬多久
func btn_ring(id: String) -> Array:
	if id != "attack":
		return []
	match _ph:
		PH_S3:
			var total: float = IDS.S3_END + IDS.S4_WINDOW
			return [clampf((total - float(player.air._t)) / total, 0.0, 1.0), RING_COL]
		PH_WIN:
			return [clampf(_win / (IDS.S3_END + IDS.S4_WINDOW), 0.0, 1.0), RING_COL]
		PH_S5:
			var rt := float(_s5.get("rt", 0.0))
			if rt < IDS.S5_FORM:
				return [clampf(rt / IDS.S5_FORM, 0.0, 1.0), RING_COL]
			return [clampf(1.0 - (rt - IDS.S5_FORM) / IDS.S5_HOLD_MAX, 0.0, 1.0), RING_COL_HOT]
	return []


# ================================================================ 远端画面（只画，不碰本机状态）

static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	var aw_on := bool(r["aw"])
	var ln := dir.length()
	var d := dir / ln if ln > 0.001 else Vector3.FORWARD
	match off:
		IDS.FX_THROW:
			if sub != IDS.THROW_S1 and sub != IDS.THROW_S5:
				return false
			var speed := clampf(float(int(r["val"])) * 2.0, 30.0, 160.0)
			var big := sub == IDS.THROW_S5
			IDS.soft("vfx", "flare", [pos, 1.2 if big else 0.6, aw_on, 0.1])
			IDS.soft("vfx", "afterglow", [Vfx.root, pos, pos + dir, aw_on, 0.3])
			var sp: Variant = IDS.soft("spear", "make", [Vfx.root, IDS.SPEAR_LEN_AW if aw_on else IDS.SPEAR_LEN, aw_on])
			if IDS.ok(sp) and sp is Node3D:
				var n := sp as Node3D
				n.add_to_group(IDS.REMOTE_GROUP)
				n.set_meta(NODE_META, true)
				n.global_position = pos
				IDS.call_on(n, "fly", [pos, pos + dir, speed, Callable()])
				var tw := n.create_tween()
				tw.tween_interval(clampf(ln / speed, 0.03, 1.0) + 0.05)
				tw.tween_callback(n.queue_free)
			return true
		IDS.FX_RUSH:
			match sub:
				IDS.RUSH_CHARGE, IDS.RUSH_SHORT:
					IDS.soft("vfx", "gather", [Vfx.root, pos, 1.4, clampf(float(int(r["val"])) * 0.01, 0.1, 0.4), aw_on])
				IDS.RUSH_ARRIVE:
					IDS.soft("vfx", "flare", [pos, 0.9, aw_on, 0.1])
				_:
					IDS.soft("vfx", "flare", [pos, 0.8, aw_on, 0.08])
					IDS.soft("vfx", "streaks", [Vfx.root, pos, d, clampf(ln, 1.0, 12.0), aw_on, 0.25])
					IDS.soft("vfx", "afterglow", [Vfx.root, pos, pos + dir, aw_on, 0.3])
			return true
		IDS.FX_MELEE:
			if sub == IDS.MELEE_BACK:
				IDS.soft("vfx", "afterglow", [Vfx.root, pos, pos + dir, aw_on, 0.3])
			elif sub == IDS.MELEE_KICK:
				IDS.soft("vfx", "impact", [Vfx.root, pos, -d, 1.1, aw_on])
				IDS.soft("vfx", "ring", [Vfx.root, pos, d, 1.2, aw_on])
			else:
				IDS.soft("vfx", "impact", [Vfx.root, pos, -d, 0.55 + 0.1 * float(clampi(sub, 0, 4)), aw_on])
				if sub == 4:
					IDS.soft("vfx", "ring", [Vfx.root, pos, d, 1.5, aw_on])
			return true
		IDS.FX_FORM:
			match sub:
				IDS.FORM_S5:
					IDS.soft("vfx", "gather", [Vfx.root, pos, 0.9, IDS.S5_FORM, aw_on])
				IDS.FORM_S5_HOLD:
					IDS.soft("vfx", "flare", [pos, 0.7, aw_on, 0.12])
				IDS.FORM_S5_OFF:
					IDS.soft("vfx", "sparks", [Vfx.root, pos, Vector3.UP, 5, aw_on])
				_:
					return false        # 蓄力的那几种归 lz_charge
			return true
	return false


static func warm_nodes() -> Array:
	return []
