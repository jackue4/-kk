extends RefCounted
## 雷神宙斯 · 模块 lz_charge：蓄力「凝雷 · 贯空」—— 三档凝矛、定势、出膛、贯穿、末段下劈、裂隙合拢的二段判定、落地炸坑成雷桩
## （DESIGN 第五节；触屏左摇杆瞄准 3.3；裂隙见第二节）。数字全在 lz_ids 第七组（CHG_* TEAR_*）和第五组触屏（AIM_*）。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、存对象用 WeakRef、延时走 kit.after、判定不依赖画面节点）。
##
## 一、流程（_st）
##   OFF →（start()）FORM 凝结 →（松手且 ≥ 一档 / 三档到点）SETTLE 定势 →（到点把 air._t 拨到 hit）FIRE 等框架出判定
##       →（on_proj("chg")）出膛、RECOVER 收招 →（CHG_RECOVER 秒）OFF。飞出去的矛（_shots）和人的状态无关：人被打断了矛照飞，传承结束才清。
##   · 承载招 = 空壳长招 lz48_chg（start 里 air._to_idle() 后 kit_move(id, null, false, false)：不锁人、镜头自由）；
##     二档（真实 0.80 秒）起把 air._atk / move_id 换成带霸体的 lz48_chg2（_t 不动）；凝结 / 定势期间 air._t 被按在 hit 之前。
##   · 时钟：蓄了多久 / 三档 / 定势 = 真实时间 rdt；飞行位移 / 裂隙合拢 / 收招 = 战斗时钟 cdt（和画面节点 lz_spear / lz_tear 同一个钟，顿帧一起停）。
##   · 被打断：kit 在挨打那一帧调 cancel()；另外每帧自己查「还在不在这一招里」（闪现 / 护体取消 / 落地都算）→ 半成的矛散掉、发 FORM_CHG_OFF。
## 二、一发矛（造物，不动主矛状态）怎么飞：每帧把这一步切成 ≤ CHG_STEP 的小段，逐段查墙（player.solid_hit + 物理射线）、查地（floor_y）、
##   判人（线段判定、贯穿：一发对每个目标只判一次；回 -1 的不算数、穿过去）。
##   直线段的终点 = 贯穿第一个目标后 CHG_DIVE_AFTER 米 / 准星落点 / CHG_RANGE 米，三者先到的；到了就折向地面（下劈段）；
##   落地：blast + （最后一段贴地的那一截）trench + 顿帧 + 成雷桩（lz_anchor.add，桩的寿命表里记）；三档再晚 CHG_BURST_DELAY 秒补一记落点爆（单独一个命中包）。
##   裂隙：飞过的每一段记一笔 [a, b, 还剩几秒合拢]，到点对缝上（宽 TEAR_W）的敌人判 HIT["tear"]（往缝里拉；一发对每个目标只拉一次）。
## 三、给别的模块 / kit 的口
##   func start(from_s1 := true) -> bool      # 【lz_m1：kit.ask("charge", "start", [true])】进入蓄力（S1 沉身按满真实 HOLD_T 秒 / 接住召回的矛还按着）
##   func active() -> bool                    # 正在凝结 / 定势（还没出膛）
##   func busy() -> bool                      # 含出膛后的收招硬直
##   func tier() -> int / held() -> float     # 现在第几档（0~3）/ 蓄了多久（真实秒）
##   kit 分发来的：begin tick m1_press m1_release on_charge_release on_proj cam btn_text btn_ring locked_blink awaken cancel clear ·
##     static remote_fx warm_nodes
## 四、画面号：FX_FORM（FORM_CHG 起 / FORM_CHG_TIER 换档，值 = 档 / FORM_CHG_OFF 被打断）· FX_FIRE（起点 → 预计的折点，子类型 = 档，值 = 速度 ÷ 2）·
##   FX_FIRE2（实际的折点 → 落点；直接打到地上 / 墙上的也发一个短的）。雷桩的 FX_ROD 由 lz_anchor 发。
## 五、画面全是软调用（kit.vfx / kit.post / IDS.soft / IDS.call_on）：lz_spear（凝结时横在身前的矛 = 出膛后飞的那根 = 落地后交给雷桩的那根）、
##   lz_tear（直线一张 + 下劈一张）、lz_vfx 的 gather / flare / ring / bolt / impact / smoke / sparks、lz_post 的 streak / pulse。
##   节点不在 / 函数没写都不影响判定。lz_spear 有 form_hold(center, axis, k) 就用它摆凝结的矛，没有就自己写 global_basis / position。
## 自检：stat（次数）· log（[名字, kit.now(), 本模块的战斗时钟, 附带]）· last_shot（最近一发的明细）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")

enum { ST_OFF, ST_FORM, ST_SETTLE, ST_FIRE, ST_RECOVER }

# 这个模块自己的手感量（设计数字在 lz_ids；这里只是摆位 / 平滑 / 保险）
const MUZZLE := 1.1            # 出膛点：身体中心往出手方向这么远
const FORM_AHEAD := 0.95       # 凝结时矛的中点在身前多远 / 比身体中心高多少
const FORM_UP := 0.3
const T_GUARD := 0.06          # 凝结 / 定势时把 air._t 按在 hit 之前这么多
const AIM_RATE := 14.0         # 左摇杆瞄准偏移的平滑（每秒）
const AIM_PUSH := 0.2          # 摇杆推过这么多 = 自己瞄（不再无条件取起手时的目标）
const PLANT_AT := 0.85         # 摇杆下拉过这么多 = 射脚前的地面（主动立桩）
const DIVE_FWD := 0.42         # 下劈方向 = 水平前向 × 这么多 + 向下（约 23° 斜插）
const DIVE_SKIM := 2.6         # 折点离地不到 CHG_TRENCH_H：改成贴地斜插，至少往前带这么远（这一截犁出沟来）
const DIVE_MAX := 90.0         # 下劈最多走多远（保险）
const RECOIL_T := 0.10         # 后坐分摊到这么久（战斗时钟）
const TEAR_GAP := 6.0          # 裂隙画面每几米一段（= lz_tear 的缺省）
const TRENCH_MAX := 5.0        # 犁沟最长
const LOG_MAX := 96
const RFORM_GROUP := "lz48_rform"      # 远端：凝结中的那根矛
const COL := Color(0.78, 0.88, 1.0)    # 攻键量条的颜色（= def 的 BASE / AWC）
const COL_AW := Color(1.0, 0.82, 0.45)

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null
var stat := {"start": 0, "fire": 0, "hit": 0, "bend": 0, "land": 0, "blast": 0, "trench": 0, "rod": 0, "burst": 0, "tear": 0, "cancel": 0}
var log: Array = []
var last_shot := {}

var _st := ST_OFF
var _held := 0.0               # 进入蓄力以来的真实秒
var _tier := 0
var _released := false         # 已经松手了（不到一档就松：记着，到一档自动放）
var _settle := 0.0
var _settle_all := 0.0
var _wait := 0
var _rec := 0.0
var _rec_need := 0.0
var _aim := {}                 # 这一帧 / 松手那一帧锁下的 {point, dir, plant}
var _aim_t: WeakRef = null     # 瞄着的目标
var _off := Vector2.ZERO       # 左摇杆瞄准偏移（弧度：x 往右、y 往上）
var _pushed := false
var _plant := false
var _plant_k := 0.0
var _pref: WeakRef = null      # 起手时 air.target（kit_move 传 null 会把它清掉：蓄力中不锁镜头，瞄准时照样优先它，出膛后还回去）
var _form: WeakRef = null      # 凝结中的矛（画面）
var _shots: Array = []         # 飞出去的矛，每项一个字典（见 _fire）
var _recoil := {}
var _ct := 0.0                 # 本模块的战斗时钟（裂隙、走查对时）
var _cam_back := 0
var _buf_at := -10.0           # 收招硬直里按了攻（kit.now()）


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	clear()
	log.clear()
	for key: String in stat.keys():
		stat[key] = 0


# ================================================================ 给别人问的

func active() -> bool:
	return _st == ST_FORM or _st == ST_SETTLE or _st == ST_FIRE


func busy() -> bool:
	return _st != ST_OFF


func tier() -> int:
	return _tier


func held() -> float:
	return _held


func shots() -> int:
	return _shots.size()


# ================================================================ 进入

## 进入蓄力。返回进没进成（已经在蓄 / 不在空战 / 正挨打 / 别的招还没出判定 = false）
func start(_from_s1 := true) -> bool:
	if _st != ST_OFF or kit == null or not IDS.ok(player):
		return false
	var a: Variant = player.air
	if int(a.state) == int(a.A.ATTACK):
		# 只从自己这一套里转过来：S1 的沉身（判定前）/ 任何已经出过判定的招
		if not bool(a._hit_done) and str(a.move_id) != IDS.MV_S1 and str(a.move_id) != IDS.MV_FETCH:
			return false
		a._to_idle()
	var pref: Variant = a.target
	if not bool(a.kit_move(IDS.MV_CHG, null, false, false)):
		return false
	a.set("_hold_used", true)      # 这次按住不许再转框架自己的蓄力（松手才清）
	_pref = weakref(pref) if IDS.ok(pref) else null
	_st = ST_FORM
	_held = 0.0
	_tier = 0
	_released = false
	_settle = 0.0
	_wait = 0
	_off = Vector2.ZERO
	_pushed = false
	_plant = false
	_aim = {}
	_aim_t = null
	_recoil = {}
	_cam_back = 0
	_buf_at = -10.0
	_form_drop(false)
	_aim_tick(0.0)
	var aw_on := bool(kit.aw())
	var c := _form_center()
	kit.fx_send(IDS.FX_FORM, c, _aim_dir(), IDS.roll(IDS.FORM_CHG, 0, aw_on))
	kit.vfx("gather", [kit.fx_root(), c, 1.3, float(IDS.CHG_TIERS[0]), aw_on])
	Sfx.play("fist_charge", -9.0, 1.25)
	stat["start"] = int(stat["start"]) + 1
	_note("start", null)
	return true


## 框架自己的蓄力松手漏到这里（三层保险的最后一层）：直接放一档
func on_charge_release(_k: float, _kind: String) -> bool:
	if _st != ST_OFF:
		return true
	if not start(false):
		return false
	_held = float(IDS.CHG_TIERS[0])
	_released = true
	return true


## 凝结 / 定势期间再按攻：吞掉（别让 lz_m1 当成新的一下）。收招硬直里按的先记着，硬直过了还在缓冲时间内就转给 lz_m1
## （lz_m1 认「别人的招出过判定 = 能起下一招」，不拦的话这一下会把收招硬直取消掉）
func m1_press() -> bool:
	if active():
		return true
	if _st == ST_RECOVER:
		_buf_at = float(kit.now())
		return true
	return false


func m1_release() -> void:
	if _st == ST_FORM and not _released:
		_released = true
		_note("release", _held)


# ================================================================ 每帧

func tick(_dt: float, rdt: float) -> void:
	if kit == null or not IDS.ok(player):
		return
	var cdt := float(kit.cdt())
	_ct += cdt
	if _cam_back > 0:
		_cam_back -= 1
	match _st:
		ST_FORM:
			_tick_form(rdt)
		ST_SETTLE:
			_tick_settle(rdt)
		ST_FIRE:
			_tick_fire_wait()
		ST_RECOVER:
			_tick_recover(cdt)
	if not _shots.is_empty():
		_tick_shots(cdt)


## 人还在不在这一招里（被闪现 / 护体取消、落地、挨打都会离开）
func _mine() -> bool:
	if not IDS.ok(player):
		return false
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK):
		return false
	var id := str(a.move_id)
	return id == IDS.MV_CHG or id == IDS.MV_CHG2


static func _tier_of(sec: float) -> int:
	var n := 0
	for t: float in IDS.CHG_TIERS:
		if sec >= t - 0.0001:
			n += 1
	return n


func _tick_form(rdt: float) -> void:
	if not _mine():
		_abort("lost")
		return
	var a: Variant = player.air
	_held += rdt
	a._t = minf(_held, IDS.CHG_HIT - T_GUARD)      # 招式时间轴（姿势）跟着真实时间走：24 帧下架势和三档也对得上
	if not _released and not bool(kit.m1_held()):
		_released = true
		_note("release", _held)
	if _held >= IDS.CHG_ARMOR_AT and str(a.move_id) != IDS.MV_CHG2:
		# 二档起霸体：同一招带 armor 的版本，时间轴不动
		a._atk = a._mv(IDS.MV_CHG2)
		a.move_id = IDS.MV_CHG2
		_note("armor", _held)
	var nt := _tier_of(_held)
	while _tier < nt:
		_tier += 1
		_on_tier()
	_aim_tick(rdt)
	_face()
	_form_place(0.0)
	if _tier >= 3 or (_released and _tier >= 1):
		_begin_settle()


func _on_tier() -> void:
	var aw_on := bool(kit.aw())
	var c := _form_center()
	_note("tier%d" % _tier, _held)
	kit.fx_send(IDS.FX_FORM, c, _aim_dir(), IDS.roll(IDS.FORM_CHG_TIER, _tier, aw_on))
	kit.vfx("flare", [c, 0.45 + 0.25 * float(_tier), aw_on, 0.1])
	Sfx.play("perfect", -13.0, 1.05 + 0.25 * float(_tier))
	var ln := float(IDS.CHG_LEN[_tier - 1])
	var n: Variant = _form_node()
	if n == null:
		n = IDS.soft("spear", "make", [kit.fx_root(), ln, aw_on])
		_form = weakref(n) if IDS.ok(n) else null
		IDS.call_on(n, "appear", [0.18])
	else:
		IDS.call_on(n, "resize", [ln, 0.2])
		IDS.call_on(n, "surge", [0.1])


func _begin_settle() -> void:
	_st = ST_SETTLE
	_aim_tick(0.0)      # 松手这一帧锁方向，之后不再吸附
	var near: Array = kit.reals_near(IDS.SLOW_REAL_R)
	var real := not near.is_empty() or bool(kit.is_real(_aim_target()))
	_settle_all = IDS.CHG_SETTLE_REAL if real else IDS.CHG_SETTLE
	_settle = _settle_all
	IDS.call_on(_form_node(), "surge", [_settle_all + 0.05])
	_note("settle", _settle_all)


func _tick_settle(rdt: float) -> void:
	if not _mine():
		_abort("lost")
		return
	var a: Variant = player.air
	a._t = minf(float(a._t), IDS.CHG_HIT - T_GUARD)
	_settle -= rdt
	_face()
	_form_place(1.0 - clampf(_settle / maxf(_settle_all, 0.01), 0.0, 1.0))
	if _settle <= 0.0:
		a._t = IDS.CHG_HIT      # 框架下一帧出判定 → on_proj("chg") → _fire()
		_st = ST_FIRE
		_wait = 0


func _tick_fire_wait() -> void:
	if not _mine():
		_abort("lost")
		return
	_wait += 1
	if _wait >= 2:
		_fire()      # 框架没来叫（不该发生）：自己放


func on_proj(kind: String, _id: String, _t: Variant) -> bool:
	if kind != "chg":
		return false
	if active():
		_fire()
	return true


func _tick_recover(cdt: float) -> void:
	if not _mine():
		_st = ST_OFF
		_recoil = {}
		_cam_back = IDS.CAM_BACK_FRAMES
		return
	var a: Variant = player.air
	_rec += cdt
	if not _recoil.is_empty():
		# 后坐：按位置记账（这一帧该到哪 − 已经走了多少）
		var t := float(_recoil["t"]) + cdt
		var k := clampf(t / RECOIL_T, 0.0, 1.0)
		var want := IDS.CHG_RECOIL * (1.0 - (1.0 - k) * (1.0 - k))
		var fdt := maxf(float(player.get_process_delta_time()), 0.001)
		a.drive_vel = (_recoil["dir"] as Vector3) * ((want - float(_recoil["done"])) / fdt)
		_recoil["t"] = t
		_recoil["done"] = want
		if k >= 1.0:
			_recoil = {}
	if _rec >= _rec_need:
		_st = ST_OFF
		_recoil = {}
		_cam_back = IDS.CAM_BACK_FRAMES
		a._to_idle()
		_note("idle", _rec)
		if float(kit.now()) - _buf_at <= IDS.BUF:
			_buf_at = -10.0
			kit.ask("m1", "m1_press", [])
	else:
		a._t = minf(float(a._t), IDS.CHG_END - 0.1)       # 收招多久这里说了算（三档比招式表长）：别让框架先收（它一帧最多走 1/30 秒）


# ================================================================ 瞄准

func _aim_dir() -> Vector3:
	if _aim.get("dir") is Vector3:
		return _aim["dir"]
	return player.air._fwd()


func _aim_target() -> Variant:
	var t: Variant = _aim_t.get_ref() if _aim_t != null else null
	return t if IDS.ok(t) else null


func _form_center() -> Vector3:
	var d := _aim_dir()
	var f := Vector3(d.x, 0.0, d.z)
	f = f.normalized() if f.length_squared() > 0.0004 else (player.air._fwd() as Vector3)
	return (player.center() as Vector3) + f * FORM_AHEAD + Vector3.UP * FORM_UP


func _face() -> void:
	var d := _aim_dir()
	if absf(d.x) + absf(d.z) > 0.02:
		var a: Variant = player.air
		a.face_yaw = atan2(-d.x, -d.z)
		a.has_face = true


## 读左摇杆（只在触屏：桌面用鼠标瞄，WASD 不该把矛带歪）→ 偏移 / 立桩，再把这一帧的瞄准结果记进 _aim
func _aim_tick(rdt: float) -> void:
	var want := Vector2.ZERO
	_plant = false
	_pushed = false
	var cam: Variant = player.cam
	if cam != null and bool(cam.get("touch_mode")):
		var sv: Vector2 = kit.stick()
		_pushed = sv.length() > AIM_PUSH
		if sv.y >= PLANT_AT:
			_plant = true
			_plant_k = clampf((sv.y - PLANT_AT) / (1.0 - PLANT_AT), 0.0, 1.0)
		want.x = deg_to_rad(IDS.AIM_YAW_DEG) * clampf(sv.x, -1.0, 1.0)
		want.y = deg_to_rad(IDS.AIM_UP_DEG) * -sv.y if sv.y < 0.0 else -deg_to_rad(IDS.AIM_DOWN_DEG) * sv.y
	_off = want if rdt <= 0.0 and want == Vector2.ZERO else _off.lerp(want, 1.0 - exp(-AIM_RATE * maxf(rdt, 0.001)))
	var c: Vector3 = player.center()
	if _plant:
		# 下拉到底：射脚前 6~12 米的地面（拉得越满越近），横向照样能偏
		var f: Vector3 = cam.flat_forward() if cam != null else player.air._fwd()
		f = f.rotated(Vector3.UP, -_off.x)
		var p: Vector3 = (player.global_position as Vector3) + f * lerpf(IDS.AIM_GROUND_FAR, IDS.AIM_GROUND_NEAR, _plant_k)
		p.y = float(kit.floor_y(p))
		_aim = {"point": p, "dir": (p - c).normalized(), "plant": true}
		_aim_t = null
		return
	var opts := {"from": c, "range": IDS.CHG_RANGE, "off": _off, "cone_real": float(IDS.CHG_CONE_REAL_DEG[clampi(_tier, 1, 3) - 1])}
	# 起手时锁着的目标：没推摇杆就无条件取它（打真人另按档位收窄）。kit.target_or_aim 认 air.target —— 只在这一次调用里借它用一下
	var a: Variant = player.air
	var pref: Variant = _pref.get_ref() if _pref != null else null
	var borrow := not _pushed and IDS.ok(pref) and Proj.alive(pref) and not IDS.ok(a.target)
	if borrow:
		a.target = pref
	var r: Dictionary = kit.target_or_aim(opts)
	if borrow:
		a.target = null
	_aim = {"point": r["point"], "dir": r["dir"], "plant": false}
	var t: Variant = r.get("target")
	_aim_t = weakref(t) if IDS.ok(t) else null


func _restore_target() -> void:
	var pref: Variant = _pref.get_ref() if _pref != null else null
	_pref = null
	if not IDS.ok(pref) or not Proj.alive(pref) or not IDS.ok(player):
		return
	var a: Variant = player.air
	if not IDS.ok(a.target):
		a.target = pref


# ================================================================ 凝结中的矛（画面）

func _form_node() -> Variant:
	var n: Variant = _form.get_ref() if _form != null else null
	return n if IDS.ok(n) else null


## k：0 = 横在身前（与视线垂直、矛尖朝右上 CHG_TILT_DEG）· 1 = 甩正（指向出手方向）
func _form_place(k: float) -> void:
	var n: Variant = _form_node()
	if n == null or not (n is Node3D):
		return
	var d := _aim_dir()
	var right := d.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var tilt := deg_to_rad(IDS.CHG_TILT_DEG)
	var axis := (right * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
	if k > 0.0:
		axis = axis.slerp(d.normalized(), clampf(k, 0.0, 1.0)).normalized()
	var c := _form_center()
	if (n as Object).has_method("form_hold"):
		(n as Object).call("form_hold", c, axis, k)
		return
	var up := Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT
	(n as Node3D).global_basis = Basis.looking_at(axis, up)
	(n as Node3D).global_position = c
	(n as Object).set("_life", 1.0)      # lz_spear 没人管 0.8 秒自己散：凝结期间续着（没有这个属性 = 什么也不发生）


func _form_drop(burst: bool) -> void:
	var n: Variant = _form_node()
	_form = null
	if n == null:
		return
	if burst and (n as Object).has_method("pop"):
		(n as Object).call("pop")
	else:
		(n as Node).queue_free()


func awaken(on: bool) -> void:
	IDS.call_on(_form_node(), "set_aw", [on])


# ================================================================ 出膛

func _fire() -> void:
	var a: Variant = player.air
	var tier_n := clampi(_tier, 1, 3)
	if _aim.is_empty():
		_aim_tick(0.0)
	var aw_on := bool(kit.aw())
	var c: Vector3 = player.center()
	var point: Vector3 = _aim["point"]
	var dir := point - c
	dir = dir.normalized() if dir.length_squared() > 0.04 else _aim_dir().normalized()
	var from := c + dir * MUZZLE
	var tgt: Variant = _aim_target()
	var real := bool(kit.is_real(tgt)) or not (kit.reals_near(IDS.CHG_RANGE) as Array).is_empty()
	var speed: float = IDS.CHG_SPEED_REAL if real else IDS.CHG_SPEED
	var rad := float(IDS.CHG_R[tier_n - 1])
	# 直线段到哪折：有目标 = 贯穿第一个之后再定（先按射程）；没有 = 准星落点（比射程近的话）
	var bend_at: float = IDS.CHG_RANGE
	if tgt == null and _on_surface(point, dir):
		bend_at = clampf(from.distance_to(point), 0.5, IDS.CHG_RANGE)
	var shot := {
		"tier": tier_n, "aw": aw_on, "real": real, "speed": speed, "r": rad, "r_real": float(IDS.CHG_R_REAL[tier_n - 1]),
		"from": from, "pos": from, "dir": dir, "dir0": dir, "s": 0.0, "phase": 0, "bend_at": bend_at,
		"bend": Vector3.INF, "land": Vector3.INF, "landed": false, "why": "", "seg_from": from,
		"done": {}, "hits": 0, "first_s": -1.0, "segs": [], "tear_seen": {}, "tears": 0, "fire2": false,
		"target": weakref(tgt) if tgt != null else null, "point": point, "plant": bool(_aim.get("plant", false)),
		"t0": float(kit.now()), "ct0": _ct, "t_land": -1.0, "ct_land": -1.0, "rod": -1, "vis": null, "plan_end": from,
	}
	var plan_end := _plan(shot)
	shot["plan_end"] = plan_end
	_shots.append(shot)
	last_shot = shot
	stat["fire"] = int(stat["fire"]) + 1
	# ---- 画面：凝结的那根甩正飞出去 + 直线段的裂隙 + 出膛的环 / 光斑
	var vis: Variant = _form_node()
	_form = null
	if vis == null:
		vis = IDS.soft("spear", "make", [kit.fx_root(), float(IDS.CHG_LEN[tier_n - 1]), aw_on])
	IDS.call_on(vis, "fly", [from, plan_end, speed, Callable(), {"keep": 0.5}])
	shot["vis"] = weakref(vis) if IDS.ok(vis) else null
	_tear_fx(from, plan_end, speed, aw_on)
	kit.vfx("ring", [kit.fx_root(), from, dir, 0.9 + 0.35 * float(tier_n), aw_on])
	kit.vfx("flare", [from, 0.9 + 0.3 * float(tier_n), aw_on, 0.12])
	kit.post("streak", [from, 0.5 + 0.2 * float(tier_n), aw_on, 0.1])
	Sfx.play("thunder", -7.0, 1.55 - 0.15 * float(tier_n))
	var cam: Variant = player.cam
	if cam != null:
		cam.fov_punch(IDS.CHG_FOV)
		cam.add_trauma(IDS.CHG_TRAUMA * float(tier_n))
	a.rig.play(IDS.SEQ_CHG_FIRE)
	var back := Vector3(-dir.x, 0.0, -dir.z)
	_recoil = {"dir": back.normalized(), "t": 0.0, "done": 0.0} if back.length_squared() > 0.01 else {}
	# ---- 联动 / 联机
	kit.volley(tgt, point)
	kit.fx_send(IDS.FX_FIRE, from, plan_end - from, IDS.roll(tier_n, int(speed * 0.5), aw_on))
	_st = ST_RECOVER
	_rec = 0.0
	_rec_need = float(IDS.CHG_RECOVER[tier_n - 1])
	_note("fire", {"tier": tier_n, "held": _held, "real": real})
	_restore_target()


## 准星落点是不是真落在了什么东西上（地面 / 墙）；视线什么都没碰到时 kit 给的是「射程那么远的空中一点」，那种不算落点
func _on_surface(p: Vector3, dir: Vector3) -> bool:
	if p.y - float(kit.floor_y(p)) <= 0.6:
		return true
	return _solid(p - dir * 0.8, p + dir * 0.8).is_finite()


## 出膛时按现在的站位估一下直线段到哪（只给画面 / 联机用；判定还是一步步飞出来的）
func _plan(shot: Dictionary) -> Vector3:
	var from: Vector3 = shot["from"]
	var dir: Vector3 = shot["dir"]
	var end_s := float(shot["bend_at"])
	var cands: Array = kit.seg_targets(from, from + dir * end_s, float(shot["r"]))
	if not cands.is_empty() and IDS.ok(cands[0]):
		var along := (Proj.aim_of(cands[0]) - from).dot(dir)
		end_s = minf(end_s, maxf(along, 0.0) + IDS.CHG_DIVE_AFTER)
	var s := 0.0
	while s < end_s:
		var e := minf(s + IDS.CHG_STEP * 2.0, end_s)
		var stop := _stop_between(from + dir * s, from + dir * e)
		if stop.is_finite():
			return stop
		s = e
	return from + dir * end_s


# ================================================================ 飞行（判定按位移记账）

## 线段 a → b 碰到的实心（新图的方块 / 物理静态体）；没有 = INF
func _solid(a: Vector3, b: Vector3) -> Vector3:
	var s: Vector3 = player.solid_hit(a, b, 0.5)
	if s.is_finite():
		return s
	if not player.is_inside_tree():
		return Vector3.INF
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	if space == null:
		return Vector3.INF
	var ex: Array[RID] = [player.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(a, b, 1, ex)
	var r := space.intersect_ray(q)
	if r.is_empty():
		return Vector3.INF
	var col: Variant = r.get("collider")
	if col is StaticBody3D or col is GridMap or col is CSGShape3D:
		return r["position"] as Vector3
	return Vector3.INF


## a → b 这一小段先碰到的墙 / 地面；没有 = INF
func _stop_between(a: Vector3, b: Vector3) -> Vector3:
	var wall := _solid(a, b)
	if wall.is_finite():
		return wall
	var fb := float(kit.floor_y(b))
	if b.y > fb:
		return Vector3.INF
	var ha := a.y - float(kit.floor_y(a))
	var hb := b.y - fb
	var k := clampf(ha / maxf(ha - hb, 0.0001), 0.0, 1.0) if ha > 0.0 else 0.0
	var p := a.lerp(b, k)
	p.y = float(kit.floor_y(p))
	return p


func _tick_shots(cdt: float) -> void:
	var i := 0
	while i < _shots.size():
		var shot: Dictionary = _shots[i]
		if not bool(shot["landed"]):
			_advance(shot, float(shot["speed"]) * cdt)
		_tick_tears(shot, cdt)
		if bool(shot["landed"]) and (shot["segs"] as Array).is_empty():
			_shots.remove_at(i)
		else:
			i += 1


func _advance(shot: Dictionary, dist: float) -> void:
	var left := dist
	var guard := 0
	while left > 0.0005 and not bool(shot["landed"]) and guard < 96:
		guard += 1
		var step := minf(left, IDS.CHG_STEP)
		if int(shot["phase"]) == 0:
			var room := float(shot["bend_at"]) - float(shot["s"])
			if room <= 0.001:
				_bend(shot)
				continue
			step = minf(step, room)
		elif float(shot["s"]) > IDS.CHG_RANGE + DIVE_MAX:
			_land(shot, shot["pos"], "far")
			return
		var a: Vector3 = shot["pos"]
		var d: Vector3 = shot["dir"]
		var b := a + d * step
		var stop := _stop_between(a, b)
		var e := stop if stop.is_finite() else b
		_strike(shot, a, e)
		_seg_add(shot, a, e)
		shot["pos"] = e
		shot["s"] = float(shot["s"]) + a.distance_to(e)
		left -= step
		if stop.is_finite():
			_land(shot, stop, "hit")


## a → b 这一小段扫到的敌人各判一下（贯穿；一发对每个目标只判一次）
func _strike(shot: Dictionary, a: Vector3, b: Vector3) -> void:
	var cands: Array = kit.seg_targets(a, b, float(shot["r"]))
	if cands.is_empty():
		return
	var done: Dictionary = shot["done"]
	var narrow: Array = []
	var narrow_got := false
	var d: Vector3 = shot["dir"]
	for e: Variant in cands:
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if done.has(id):
			continue
		if bool(kit.is_real(e)):
			# 打真人：判定半径收窄
			if not narrow_got:
				narrow_got = true
				narrow = kit.seg_targets(a, b, float(shot["r_real"]))
			if not narrow.has(e):
				continue
		done[id] = true
		var along := clampf((Proj.aim_of(e) - a).dot(d), 0.0, a.distance_to(b))
		var info: Dictionary = (IDS.HIT["chg%d" % int(shot["tier"])] as Dictionary).duplicate()
		info["dir"] = d
		var res := int(kit.hit(e, info))
		if res < 0:
			continue      # 保护 / 无敌 / 队友：不算数，穿过去
		shot["hits"] = int(shot["hits"]) + 1
		stat["hit"] = int(stat["hit"]) + 1
		var cp := a + d * along
		kit.vfx("impact", [kit.fx_root(), cp, -d, 0.7 + 0.25 * float(shot["tier"]), bool(shot["aw"])])
		_note("hit", {"res": res, "s": float(shot["s"]) + along, "id": id})
		if float(shot["first_s"]) < 0.0:
			shot["first_s"] = float(shot["s"]) + along
			if int(shot["phase"]) == 0:
				# 贯穿第一个目标后再飞 CHG_DIVE_AFTER 米就折向地面
				shot["bend_at"] = minf(float(shot["first_s"]) + IDS.CHG_DIVE_AFTER, IDS.CHG_RANGE)


## 下劈方向往前量，落到哪（画面 / 联机用）
func _march(p: Vector3, dv: Vector3) -> Vector3:
	var s := 0.0
	while s < DIVE_MAX:
		var stop := _stop_between(p + dv * s, p + dv * (s + 1.5))
		if stop.is_finite():
			return stop
		s += 1.5
	var q := p + dv * DIVE_MAX
	q.y = float(kit.floor_y(q))
	return q


## 直线段到头：像闪电一样折向地面
func _bend(shot: Dictionary) -> void:
	var p: Vector3 = shot["pos"]
	var d: Vector3 = shot["dir"]
	var flat := Vector3(d.x, 0.0, d.z)
	flat = flat.normalized() if flat.length_squared() > 0.0004 else Vector3.ZERO
	# 高处：像闪电一样近乎垂直地劈下去；贴地（离地不到 CHG_TRENCH_H）：斜插进地里，沿这一截犁沟
	var h := maxf(p.y - float(kit.floor_y(p)), 0.05)
	var reach := maxf(DIVE_FWD * h, DIVE_SKIM if h < IDS.CHG_TRENCH_H else 0.0)
	var dv := (flat * reach + Vector3.DOWN * h).normalized()
	var aw_on := bool(shot["aw"])
	var speed := float(shot["speed"])
	_tear_patch(shot, p)
	shot["phase"] = 1
	shot["bend"] = p
	shot["dir"] = dv
	shot["seg_from"] = p
	stat["bend"] = int(stat["bend"]) + 1
	var land := _march(p, dv)
	IDS.call_on(_vis(shot), "fly", [p, land, speed, Callable(), {"keep": 1.0}])
	_tear_fx(p, land, speed, aw_on)
	kit.vfx("bolt", [kit.fx_root(), p, land, aw_on, {}])
	kit.vfx("flare", [p, 0.6, aw_on, 0.08])
	kit.fx_send(IDS.FX_FIRE2, p, land - p, IDS.roll(int(shot["tier"]), int(speed * 0.5), aw_on))
	shot["fire2"] = true
	_note("bend", {"s": float(shot["s"]), "h": h})


func _vis(shot: Dictionary) -> Variant:
	var w: Variant = shot.get("vis")
	var n: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
	return n if IDS.ok(n) else null


## 落地（地面 / 墙）：炸坑、犁沟、顿帧、成桩；三档再补一记落点爆
func _land(shot: Dictionary, pos: Vector3, why: String) -> void:
	shot["landed"] = true
	shot["land"] = pos
	shot["why"] = why
	shot["t_land"] = float(kit.now())
	shot["ct_land"] = _ct
	var tier_n := int(shot["tier"])
	var aw_on := bool(shot["aw"])
	var d: Vector3 = shot["dir"]
	var from: Vector3 = shot["seg_from"]
	if int(shot["phase"]) == 0:
		_tear_patch(shot, pos)
	if not bool(shot["fire2"]):
		# 没折就直接打到地上 / 墙上：远端也要知道落在哪
		var back := minf(2.0, from.distance_to(pos))
		kit.fx_send(IDS.FX_FIRE2, pos - d * back, d * back, IDS.roll(tier_n, int(float(shot["speed"]) * 0.5), aw_on))
		shot["fire2"] = true
	# ---- 破坏地形
	var rad := float(IDS.CHG_BLAST[tier_n - 1])
	kit.blast(pos, rad, 1.0 + 0.25 * float(tier_n - 1), d)
	stat["blast"] = int(stat["blast"]) + 1
	var seg := pos - from
	var ln := seg.length()
	var low := int(shot["phase"]) == 0 or from.y - float(kit.floor_y(from)) < IDS.CHG_TRENCH_H      # 下劈段：折点离地够近才犁（高处劈下来的不犁）
	if low and ln > 1.0:
		# 最后一段里离地不到 CHG_TRENCH_H 的那一截（从落点往回找）
		var sd := seg / ln
		var back2 := minf(ln, TRENCH_MAX)
		var q := pos - sd * back2
		while back2 > 1.0 and q.y - float(kit.floor_y(q)) >= IDS.CHG_TRENCH_H:
			back2 -= 1.0
			q = pos - sd * back2
		var g := Vector3(q.x, float(kit.floor_y(q)), q.z)
		if back2 > 1.0 and Vector2(g.x - pos.x, g.z - pos.z).length() >= 1.0:
			kit.trench(g, pos, 0.7 + 0.25 * float(tier_n))
			stat["trench"] = int(stat["trench"]) + 1
			shot["trench"] = g.distance_to(pos)
	Combat.hitstop(IDS.CHG_LAND_STOP)
	# ---- 成桩：按炸完以后的地面立（打在墙上的就钉在墙上）
	var rp := pos
	var fy := float(kit.floor_y(pos))
	if pos.y - fy <= 0.8 or pos.y < fy:
		rp.y = fy
	var rid: Variant = kit.ask("anchor", "add", [rp, float(IDS.CHG_LEN[tier_n - 1]), IDS.ROD_LIFE, {"dir": d, "spear": _vis(shot)}])
	shot["rod"] = int(rid) if rid is int else -1
	shot["rod_pos"] = rp
	if int(shot["rod"]) >= 0:
		stat["rod"] = int(stat["rod"]) + 1
	else:
		IDS.call_on(_vis(shot), "pop", [])
	stat["land"] = int(stat["land"]) + 1
	# ---- 画面
	var root: Variant = kit.fx_root()
	kit.vfx("impact", [root, rp, Vector3.UP, 1.0 + 0.5 * float(tier_n), aw_on])
	kit.vfx("smoke", [root, rp, rad * 0.6, aw_on])
	kit.vfx("sparks", [root, rp, Vector3.UP, 8 + 4 * tier_n, aw_on])
	kit.post("pulse", [rp, 0.3 + 0.2 * float(tier_n), {}])
	Sfx.play("fist_boom", -9.0 + 1.5 * float(tier_n), 1.1 - 0.1 * float(tier_n))
	var cam: Variant = player.cam
	if cam != null and rp.distance_to(player.center()) < 30.0:
		cam.add_trauma(0.12 * float(tier_n))
	_note("land", {"why": why, "s": float(shot["s"]), "rod": int(shot["rod"])})
	if tier_n >= 3:
		var me: WeakRef = weakref(self)
		kit.after(IDS.CHG_BURST_DELAY, func() -> void:
			var m: Variant = me.get_ref()
			if m != null:
				m._burst(rp, aw_on), true)


## 三档的落点爆（晚 CHG_BURST_DELAY 秒、单独一个命中包）
func _burst(pos: Vector3, aw_on: bool) -> void:
	if kit == null or not IDS.ok(player):
		return
	var got: Array = kit.area(pos, float(IDS.CHG_BLAST[2]), IDS.HIT["chg_burst"])
	stat["burst"] = int(stat["burst"]) + 1
	kit.vfx("strike", [kit.fx_root(), pos, float(IDS.CHG_BLAST[2]) * 0.6, aw_on, {"lead": 0.0, "big": 1}])
	kit.vfx("flare", [pos + Vector3.UP * 0.6, 1.2, aw_on, 0.1])
	Sfx.play("thunder", -8.0, 1.1)
	_note("burst", got.size())


# ================================================================ 裂隙

## 飞过的一小段记一笔（同一帧里同一段方向的并成一条）：[a, b, 几时合拢（本模块的战斗时钟）, 第几帧记的, 直线 0 / 下劈 1]
func _seg_add(shot: Dictionary, a: Vector3, b: Vector3) -> void:
	if a.distance_squared_to(b) < 0.0001:
		return
	var segs: Array = shot["segs"]
	var f := Engine.get_process_frames()
	var ph := int(shot["phase"])
	if not segs.is_empty():
		var last: Array = segs[segs.size() - 1]
		if int(last[3]) == f and int(last[4]) == ph:
			last[1] = b
			return
	segs.append([a, b, _ct + IDS.TEAR_CLOSE, f, ph])


func _tick_tears(shot: Dictionary, _cdt: float) -> void:
	var segs: Array = shot["segs"]
	var i := 0
	while i < segs.size():
		var g: Array = segs[i]
		if _ct >= float(g[2]) - 0.0001:
			segs.remove_at(i)
			_tear_close(shot, g[0], g[1])
		else:
			i += 1


## 一段裂隙合拢：缝上（宽 TEAR_W）的敌人挨一下轻击、往缝里拉
func _tear_close(shot: Dictionary, a: Vector3, b: Vector3) -> void:
	var seen: Dictionary = shot["tear_seen"]
	var ab := b - a
	var ln := ab.length()
	var d := ab / ln if ln > 0.0001 else Vector3.FORWARD
	if not bool(shot.get("tear_noted", false)):
		shot["tear_noted"] = true
		_note("tear_close", {"dt": _ct - float(shot["ct0"])})
	for e: Variant in kit.seg_targets(a, b, IDS.TEAR_W * 0.5):
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if seen.has(id):
			continue
		seen[id] = true
		var p: Vector3 = Proj.aim_of(e)
		var c := a + d * clampf((p - a).dot(d), 0.0, ln)
		var pull := c - p
		var info: Dictionary = (IDS.HIT["tear"] as Dictionary).duplicate()
		info["dir"] = pull.normalized() if pull.length() > 0.15 else -d      # 就站在缝上：顺着缝往回拽
		info["contact"] = p
		var res := int(kit.hit(e, info))
		if res >= 0:
			shot["tears"] = int(shot["tears"]) + 1
			stat["tear"] = int(stat["tear"]) + 1
			_note("tear", {"res": res, "id": id, "dt": _ct - float(shot["ct0"]), "side": pull.length()})


## 裂隙的画面：a → b 一张，跟在矛后面依次张开，TEAR_CLOSE 秒后依次合拢（和上面的判定同一个节拍）
func _tear_fx(a: Vector3, b: Vector3, speed: float, aw_on: bool) -> void:
	if a.distance_to(b) < 0.6:
		return
	var t: Variant = IDS.soft("tear", "make", [kit.fx_root(), a, b, aw_on, {"gap": TEAR_GAP, "life": 3.0}])
	IDS.call_on(t, "open_seq", [speed])
	IDS.call_on(t, "close_seq", [IDS.TEAR_CLOSE, TEAR_GAP / maxf(speed, 1.0)])


## 直线段实际飞得比出膛时估的远（目标躲开了 / 走了）：把多出来的那一截裂隙补画上
func _tear_patch(shot: Dictionary, end: Vector3) -> void:
	var from: Vector3 = shot["from"]
	var plan: Vector3 = shot["plan_end"]
	if from.distance_to(end) > from.distance_to(plan) + 1.0:
		_tear_fx(plan, end, float(shot["speed"]), bool(shot["aw"]))
		shot["plan_end"] = end


# ================================================================ 界面 / 镜头 / 锁

func cam() -> Dictionary:
	if active():
		return IDS.CAM_CHARGE
	if _cam_back > 0:
		return IDS.CAM_BACK
	return {}


func btn_text(id: String) -> String:
	return IDS.BTN_FIRE if id == "attack" and _st == ST_FORM else ""


## 攻键量条：蓄到第几档（填充 = 蓄了多久 / 三档时刻；颜色一档一跳）
func btn_ring(id: String) -> Array:
	if id != "attack" or not active():
		return []
	var k := clampf(_held / float(IDS.CHG_TIERS[2]), 0.0, 1.0)
	var base := COL_AW if bool(kit.aw()) else COL
	var col := base.darkened(0.45) if _tier <= 0 else (base.darkened(0.15) if _tier == 1 else (base if _tier == 2 else Color.WHITE))
	return [k, col]


## 定势到收招硬直：闪现取消不了（凝结中可以闪走 = 放弃这一发）
func locked_blink() -> bool:
	return _st == ST_SETTLE or _st == ST_FIRE or _st == ST_RECOVER


# ================================================================ 打断 / 清理

func _abort(why: String) -> void:
	if _st == ST_OFF:
		return
	var was := _st
	_st = ST_OFF
	_recoil = {}
	_cam_back = IDS.CAM_BACK_FRAMES
	if was == ST_FORM or was == ST_SETTLE or was == ST_FIRE:
		var c := _form_center()
		_form_drop(true)
		kit.fx_send(IDS.FX_FORM, c, Vector3.UP, IDS.roll(IDS.FORM_CHG_OFF, _tier, bool(kit.aw())))
		kit.vfx("sparks", [kit.fx_root(), c, Vector3.UP, 6, bool(kit.aw())])
		stat["cancel"] = int(stat["cancel"]) + 1
	_restore_target()
	_note("cancel", why)


## 挨打 / 被抓 / 倒地的那一帧（kit 调）
func cancel() -> void:
	_abort("hurt")


## 传承结束 / 重吃前：全清（幂等；不发包 —— 远端收到 EAT_END 自己清）
func clear() -> void:
	_st = ST_OFF
	_form_drop(false)
	for shot: Dictionary in _shots:
		var v: Variant = _vis(shot)
		if v != null and not bool(shot["landed"]):
			IDS.call_on(v, "pop", [])
	_shots.clear()
	_held = 0.0
	_tier = 0
	_released = false
	_settle = 0.0
	_wait = 0
	_rec = 0.0
	_aim = {}
	_aim_t = null
	_pref = null
	_off = Vector2.ZERO
	_pushed = false
	_plant = false
	_recoil = {}
	_cam_back = 0
	_buf_at = -10.0


func _note(what: String, extra: Variant) -> void:
	log.append([what, float(kit.now()) if kit != null else 0.0, _ct, extra])
	if log.size() > LOG_MAX:
		log.pop_front()


# ================================================================ 远端画面（只画，不判定、不破坏地形）

static func _remote_form_near(pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := 4.0
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(RFORM_GROUP):
		if n is Node3D and not n.is_queued_for_deletion():
			var dd := (n as Node3D).global_position.distance_to(pos)
			if dd <= bd:
				bd = dd
				best = n
	return best


static func _remote_later(sec: float, fn: Callable) -> void:
	var tw := Vfx.root.create_tween()
	tw.tween_interval(maxf(sec, 0.01))
	tw.tween_callback(fn)


static func _remote_tear(a: Vector3, b: Vector3, speed: float, aw_on: bool) -> void:
	var t: Variant = IDS.soft("tear", "make", [Vfx.root, a, b, aw_on, {"gap": TEAR_GAP, "life": IDS.REMOTE_TEAR_LIFE}])
	if IDS.ok(t) and t is Node:
		(t as Node).add_to_group(IDS.REMOTE_GROUP)
	IDS.call_on(t, "open_seq", [speed])
	IDS.call_on(t, "close_seq", [IDS.TEAR_CLOSE, TEAR_GAP / maxf(speed, 1.0)])


static func _remote_spear(a: Vector3, b: Vector3, speed: float, tier_n: int, aw_on: bool, keep: float) -> void:
	var sp: Variant = IDS.soft("spear", "make", [Vfx.root, float(IDS.CHG_LEN[tier_n - 1]), aw_on])
	if IDS.ok(sp) and sp is Node:
		(sp as Node).add_to_group(IDS.REMOTE_GROUP)
	IDS.call_on(sp, "fly", [a, b, speed, Callable(), {"keep": keep}])


static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if off != IDS.FX_FORM and off != IDS.FX_FIRE and off != IDS.FX_FIRE2:
		return false
	var r := IDS.unroll(roll)
	var aw_on := bool(r["aw"])
	var sub := int(r["sub"])
	var val := int(r["val"])
	if off == IDS.FX_FORM:
		if sub < IDS.FORM_CHG or sub > IDS.FORM_CHG_OFF:
			return false      # S5 的凝矛归 lz_m1
		var old := _remote_form_near(pos)
		match sub:
			IDS.FORM_CHG:
				IDS.soft("vfx", "gather", [Vfx.root, pos, 1.3, float(IDS.CHG_TIERS[0]), aw_on])
			IDS.FORM_CHG_TIER:
				var tier_n := clampi(val, 1, 3)
				if old != null:
					old.queue_free()
				var sp: Variant = IDS.soft("spear", "make", [Vfx.root, float(IDS.CHG_LEN[tier_n - 1]), aw_on])
				if IDS.ok(sp) and sp is Node3D:
					# 横在他身前：与出手方向垂直、矛尖朝右上（没人管 0.8 秒自己散；下一档 / 出膛 / 被打断时换掉）
					var n := sp as Node3D
					n.add_to_group(RFORM_GROUP)
					n.add_to_group(IDS.REMOTE_GROUP)
					var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
					var right := d.cross(Vector3.UP)
					right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
					var tilt := deg_to_rad(IDS.CHG_TILT_DEG)
					n.global_basis = Basis.looking_at((right * cos(tilt) + Vector3.UP * sin(tilt)).normalized(), Vector3.UP)
					n.global_position = pos
					IDS.call_on(n, "appear", [0.15])
				IDS.soft("vfx", "flare", [pos, 0.45 + 0.25 * float(tier_n), aw_on, 0.1])
			_:
				IDS.call_on(old, "pop", [])
				IDS.soft("vfx", "sparks", [Vfx.root, pos, Vector3.UP, 6, aw_on])
		return true
	var tier2 := clampi(sub, 1, 3)
	var speed := clampf(float(val) * 2.0, 40.0, 200.0)
	if off == IDS.FX_FIRE:
		var old2 := _remote_form_near(pos)
		if old2 != null:
			old2.queue_free()
		var to := pos + dir.limit_length(IDS.CHG_RANGE + 6.0)
		if pos.distance_to(to) < 0.5:
			return true
		var d2 := (to - pos).normalized()
		_remote_spear(pos, to, speed, tier2, aw_on, 0.25)
		_remote_tear(pos, to, speed, aw_on)
		IDS.soft("vfx", "ring", [Vfx.root, pos, d2, 0.9 + 0.35 * float(tier2), aw_on])
		IDS.soft("vfx", "flare", [pos, 0.9 + 0.3 * float(tier2), aw_on, 0.12])
		return true
	# FX_FIRE2：折点 → 落点（落地的坑由场景破坏自己同步，桩由 FX_ROD 立）
	var land := pos + dir.limit_length(DIVE_MAX + 6.0)
	var ln := pos.distance_to(land)
	if ln >= 0.5:
		_remote_spear(pos, land, speed, tier2, aw_on, 0.1)
		_remote_tear(pos, land, speed, aw_on)
		IDS.soft("vfx", "bolt", [Vfx.root, pos, land, aw_on, {}])
	_remote_later(ln / speed, func() -> void:
		IDS.soft("vfx", "impact", [Vfx.root, land, Vector3.UP, 1.0 + 0.5 * float(tier2), aw_on])
		IDS.soft("vfx", "smoke", [Vfx.root, land, float(IDS.CHG_BLAST[tier2 - 1]) * 0.6, aw_on]))
	if tier2 >= 3:
		_remote_later(ln / speed + IDS.CHG_BURST_DELAY, func() -> void:
			IDS.soft("vfx", "strike", [Vfx.root, land, float(IDS.CHG_BLAST[2]) * 0.6, aw_on, {"lead": 0.0, "big": 1}]))
	return true


static func warm_nodes() -> Array:
	return []
