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
const ComicSfx := preload("res://scripts/comic_sfx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Comic := preload("res://scripts/inherit/leishen_zeus/lz_comic.gd")      # 2026-12-14 漫画风画面（NovaComic）；Comic.xxx 返回 true = 漫画版画过了，老的电影感那份不画

enum { ST_OFF, ST_FORM, ST_SETTLE, ST_FIRE, ST_RECOVER }

# 这个模块自己的手感量（设计数字在 lz_ids；这里只是摆位 / 平滑 / 保险）
const MUZZLE := 1.1            # 出膛点：身体中心往出手方向这么远
const FORM_AHEAD := 0.95       # （老摆位，远端旧包兼容用）
const FORM_UP := 0.35          # 2026-12-07 凝矛摆位：矛在身体中心右上方、正对出手方向，矛尾离胸口 FORM_GAP 米
const FORM_SIDE := 0.2
const FORM_GAP := 0.9
const FORM_LEN0 := 2.7         # 刚开始凝的那根有多长；蓄到三档长到 CHG_LEN[2]（12-07 起一开始就是整根长矛，靠消融幻化显出来）
const FORM_DISSOLVE := 0.42    # 消融幻化：从矛尾烧到矛尖要多久（真实秒；一档 0.25 秒就能放，放的时候没烧完直接成形）
const FULL_RAMP := 0.25        # 蓄满后「蓄势」画面多久推满
const FULL_DIM := 0.32
const FULL_RUSH := 0.16
const FULL_RUSH_BREATH := 0.10
const FULL_BREATH_HZ := 2.2
const FULL_FOV := 0.0          # 视野收几度（12-08 起 0：用户要蓄力时镜头拉远，不要往里收）
const FORM_ZAP := 0.16         # 四周往矛身上打的细电弧，平均每这么久一道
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
var _form_len := 0.0           # 凝结中的矛现在多长（米）
var _zap_t := 0.0
var _full_t := 0.0             # 蓄满后又撑了多久（真实秒）
var _full_beat := 0.0
var _rush_left := 0.0          # 出膛后续的径向抹开还剩几秒（_release_post 起、_tick_recover 退）
var _rush_need := 0.3
var _gath: WeakRef = null      # 往矛上收拢的光屑（出膛 / 打断时收掉）
var _shots: Array = []         # 飞出去的矛，每项一个字典（见 _fire）
var _twins: Array = []         # 觉醒「一化三」分出去的两根（见 _split）：{pos, dir, left, ground, speed, tier, r, r_real, done, aw, vis, end}
var _recoil := {}
var _ct := 0.0                 # 本模块的战斗时钟（裂隙、走查对时）
var _cam_back := 0
var _cam_p := 0.0              # 12-08 蓄力机位推到几成（0~1，按蓄了多久）
var _fire_rt := -10.0          # 出膛的真实时刻（秒）：之后 CAM_CHG_HOLD 定住 → CAM_CHG_SNAP 推回来
var _fire_p := 0.0             # 出膛时机位推到几成
var _buf_at := -10.0           # 收招硬直里按了攻（kit.now()）
var _cfx: Variant = null       # 漫画风的蓄力气焰（Comic.charge 的节点）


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
	return _shots.size() + _twins.size()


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
	_full_t = 0.0
	_full_beat = 0.0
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
	_cam_p = 0.0
	_fire_rt = -10.0
	_buf_at = -10.0
	_form_drop(false)
	_aim_tick(0.0)
	var aw_on := bool(kit.aw())
	# 2026-12-07 第二版（用户：「凝聚武器的效果不明显，用消融的表现幻化出一个雷电长矛」）：一按下身前就是一整根长矛的位置，
	# 从矛尾到矛尖沿噪声一块块烧出来（白热齿口边 + 火星），烧到矛尖整根亮一拍成形；之后随蓄力再拉长
	_form_len = FORM_LEN0
	_zap_t = 0.05
	var n: Variant = IDS.soft("spear", "make", [kit.fx_root(), float(IDS.CHG_LEN[2]), aw_on])
	if IDS.ok(n):
		_form = weakref(n)
		IDS.call_on(n, "resize", [FORM_LEN0, 0.0])
		if (n as Object).has_method("dissolve_in"):
			IDS.call_on(n, "dissolve_in", [FORM_DISSOLVE])
		else:
			IDS.call_on(n, "appear", [0.3])
		_form_place(0.0)
	var c := _form_center()
	kit.fx_send(IDS.FX_FORM, c, _aim_dir(), IDS.roll(IDS.FORM_CHG, 0, aw_on))
	var g: Variant = kit.vfx("gather", [kit.fx_root(), c + _aim_dir().normalized() * float(IDS.CHG_LEN[2]) * 0.35, 1.5, float(IDS.CHG_TIERS[2]), aw_on, {"axis": _aim_dir(), "len": float(IDS.CHG_LEN[2]) * 0.8, "n": 40}])
	_gath = weakref(g) if IDS.ok(g) else null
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
	_comic_tick()
	if not _shots.is_empty():
		_tick_shots(cdt)
	if not _twins.is_empty():
		_tick_twins(cdt)


## 漫画风的蓄力气焰：凝矛 / 定势期间挂在矛尖上（锯齿气焰、墨方块、速度线、脚下的火丝），别的时候收掉
func _comic_tick() -> void:
	if _st != ST_FORM and _st != ST_SETTLE and _st != ST_FIRE:
		if _cfx != null:
			Comic.charge_end(_cfx)
			_cfx = null
		return
	var n: Variant = _form_node()
	var d := _aim_dir().normalized()
	var tip := _form_center() + d * maxf(_form_len, FORM_LEN0) * 0.5
	if n is Node3D:
		d = -((n as Node3D).global_basis.z).normalized()
		if (n as Object).has_method("tip_pos"):
			tip = (n as Object).call("tip_pos")
	var c: Vector3 = player.center()
	var fy := float(kit.floor_y(c))
	_cfx = Comic.charge(_cfx, tip, d, _tier, Vector3(c.x, fy, c.z) if c.y - fy < 2.5 else Vector3.INF, bool(kit.aw()))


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
	_form_grow(rdt)
	_form_place(0.0)
	if _tier >= 3 and not _released:
		_hold_full(rdt)          # 2026-12-07 用户：蓄满不自动放，进「后处理」蓄势、松手才放
	elif _tier >= 3 or (_released and _tier >= 1):
		_begin_settle()


## 蓄满还按着：一直撑着，画面进「蓄势」—— 屏幕微压暗去色 + 暗角、四周一层轻的径向抹开（随一口呼吸起伏）、视野略收，
## 矛一下下鼓亮；松手（_tick_form 里记 _released）才出膛，出膛那一下 _release_post 的炸开盖过这些。全都不调就自己退，不用收尾。
func _hold_full(rdt: float) -> void:
	_full_t += rdt
	var c := _form_center()
	var ramp := clampf(_full_t / FULL_RAMP, 0.0, 1.0)
	var breath := 0.5 + 0.5 * sin(_full_t * TAU * FULL_BREATH_HZ)
	kit.post("dim", [FULL_DIM * ramp, 0.12, {"fade_in": 0.2, "fade_out": 0.12, "keep_pos": c, "aw": bool(kit.aw()), "desat": 0.85, "vig": 1.3}])
	kit.post("rush", [(FULL_RUSH + FULL_RUSH_BREATH * breath) * ramp, c])
	var cam: Variant = player.cam
	if cam != null:
		cam.fov_punch(-FULL_FOV * ramp)
	_full_beat -= rdt
	if _full_beat <= 0.0:
		_full_beat = 1.0 / FULL_BREATH_HZ
		IDS.call_on(_form_node(), "surge", [0.1])
		IDS.call_on(_form_node(), "flash", [0.5])
		if not Comic.ready():
			kit.vfx("sparks", [kit.fx_root(), c, _aim_dir(), 5, bool(kit.aw())])
	if _full_t - rdt <= 0.0:
		_note("full_hold", _held)


func _on_tier() -> void:
	var aw_on := bool(kit.aw())
	var c := _form_center()
	_note("tier%d" % _tier, _held)
	kit.fx_send(IDS.FX_FORM, c, _aim_dir(), IDS.roll(IDS.FORM_CHG_TIER, _tier, aw_on))
	var comic := Comic.tier_up(c + _aim_dir().normalized() * maxf(_form_len, FORM_LEN0) * 0.5, _aim_dir(), _tier, aw_on)
	if not comic:
		kit.vfx("flare", [c, 0.45 + 0.25 * float(_tier), aw_on, 0.1])
	Sfx.play("perfect", -13.0, 1.05 + 0.25 * float(_tier))
	var n: Variant = _form_node()
	if n == null:
		n = IDS.soft("spear", "make", [kit.fx_root(), float(IDS.CHG_LEN[2]), aw_on])
		_form = weakref(n) if IDS.ok(n) else null
		IDS.call_on(n, "resize", [_form_len, 0.0])
		IDS.call_on(n, "appear", [0.18])
	IDS.call_on(n, "surge", [0.12])
	IDS.call_on(n, "flash", [0.6 + 0.2 * float(_tier)])
	if not comic:
		kit.vfx("sparks", [kit.fx_root(), c, _aim_dir(), 6 + 3 * _tier, aw_on])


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
	if _rush_left > 0.0:
		# 出膛后续一段四周径向抹开（真实时间走，不吃顿帧），线性退到 0
		_rush_left = maxf(_rush_left - float(player.get_process_delta_time()), 0.0)
		kit.post("rush", [_rush_left / maxf(_rush_need, 0.01)])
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
		if float(kit.now()) - _buf_at <= IDS.BUF or bool(kit.m1_held()):
			# 2026-12-07 打击感：收招时键还按着 = 接着打（S1 起手，按满再转蓄力），长按不会停在原地发呆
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


## 凝结中的矛的中点：身体中心右上方一点，沿出手方向往前 —— 矛尾离胸口 FORM_GAP 米，矛越长中点越往前
func _form_center() -> Vector3:
	var d := _aim_dir().normalized()
	var f := Vector3(d.x, 0.0, d.z)
	f = f.normalized() if f.length_squared() > 0.0004 else (player.air._fwd() as Vector3)
	var right := f.cross(Vector3.UP).normalized()
	var ln := _form_len if _form_len > 0.0 else FORM_LEN0
	return (player.center() as Vector3) + right * FORM_SIDE + Vector3.UP * FORM_UP + d * (FORM_GAP + ln * 0.5)


## 凝结：按蓄了多久把矛拉长（先快后慢），四周不时打一道细电弧到矛身上
func _form_grow(rdt: float) -> void:
	var n: Variant = _form_node()
	var p := clampf(_held / float(IDS.CHG_TIERS[2]), 0.0, 1.0)
	p = 1.0 - (1.0 - p) * (1.0 - p)
	_form_len = lerpf(FORM_LEN0, float(IDS.CHG_LEN[2]), p)
	if n == null:
		return
	IDS.call_on(n, "resize", [_form_len, 0.0])
	_zap_t -= rdt
	if _zap_t <= 0.0:
		_zap_t = FORM_ZAP * randf_range(0.6, 1.4) * (2.0 if Vfx.lite else 1.0)
		if (n as Object).has_method("shaft_pos") and not Comic.ready():      # 漫画风：折线细电由 Comic.charge 自己打
			var c := _form_center()
			var r := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0), randf_range(-1.0, 1.0))
			if r.length_squared() < 0.01:
				r = Vector3.UP
			var a := c + r.normalized() * randf_range(0.9, 1.7)
			var b: Vector3 = (n as Object).call("shaft_pos", randf_range(0.1, 0.9))
			kit.vfx("bolt", [kit.fx_root(), a, b, bool(kit.aw())])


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
		# 2026-12-07 用户：「长按蓄力的时候希望可以通过攻击摇杆调整角度」—— 按住「攻」的手指拖出去就是瞄准摇杆（优先于左摇杆，左右 / 上抬的幅度更大）
		var av: Vector2 = kit.atk_stick() if (kit as Object).has_method("atk_stick") else Vector2.ZERO
		var drag := av.length() > 0.05
		if drag:
			sv = av
		_pushed = sv.length() > AIM_PUSH
		if sv.y >= PLANT_AT:
			_plant = true
			_plant_k = clampf((sv.y - PLANT_AT) / (1.0 - PLANT_AT), 0.0, 1.0)
		want.x = deg_to_rad(IDS.AIM_DRAG_YAW_DEG if drag else IDS.AIM_YAW_DEG) * clampf(sv.x, -1.0, 1.0)
		var up_deg: float = IDS.AIM_DRAG_UP_DEG if drag else IDS.AIM_UP_DEG
		want.y = deg_to_rad(up_deg) * -sv.y if sv.y < 0.0 else -deg_to_rad(IDS.AIM_DOWN_DEG) * sv.y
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


## 2026-12-07：凝结的矛从头到尾正对出手方向（矛尖指准星 / 目标），k 不再管甩正
func _form_place(k: float) -> void:
	var n: Variant = _form_node()
	if n == null or not (n is Node3D):
		return
	var c := _form_center()
	var axis := _aim_dir().normalized()
	if _aim.get("point") is Vector3:
		var to := (_aim["point"] as Vector3) - c
		if to.length_squared() > 1.0:
			axis = to.normalized()      # 矛尖对准落点（矛在右肩前，和视线差一点角度）
	if (n as Object).has_method("form_hold"):
		(n as Object).call("form_hold", c, axis, k)
		return
	var up := Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT
	(n as Node3D).global_basis = Basis.looking_at(axis, up)
	(n as Node3D).global_position = c
	(n as Object).set("_life", 1.0)      # lz_spear 没人管 0.8 秒自己散：凝结期间续着（没有这个属性 = 什么也不发生）


func _form_drop(burst: bool) -> void:
	var g: Variant = _gath.get_ref() if _gath != null else null
	_gath = null
	if IDS.ok(g):
		(g as Node).queue_free()
	var n: Variant = _form_node()
	_form = null
	_form_len = 0.0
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
	var gg: Variant = _gath.get_ref() if _gath != null else null
	_gath = null
	if IDS.ok(gg):
		(gg as Node).queue_free()
	var vis_from := from
	if vis == null:
		vis = IDS.soft("spear", "make", [kit.fx_root(), float(IDS.CHG_LEN[tier_n - 1]), aw_on])
	elif (vis as Object).has_method("tip_pos"):
		vis_from = (vis as Object).call("tip_pos")      # 凝好的那根就在身前：从它现在的矛尖射出去，别先跳回出膛点
	_form_len = 0.0
	IDS.call_on(vis, "fly", [vis_from, plan_end, speed, Callable(), {"keep": 0.5}])
	shot["vis"] = weakref(vis) if IDS.ok(vis) else null
	_tear_fx(from, plan_end, speed, aw_on)
	if not Comic.launch(vis_from, dir, tier_n, aw_on, float(kit.floor_y(from))):
		kit.vfx("ring", [kit.fx_root(), from, dir, 0.9 + 0.35 * float(tier_n), aw_on])
		kit.vfx("flare", [from, 0.9 + 0.3 * float(tier_n), aw_on, 0.12])
	var kk: Variant = kit
	shot["cfx"] = Comic.lance(tier_n, aw_on, func(p: Vector3) -> float: return float(kk.floor_y(p)) if is_instance_valid(kk) else p.y - 100.0)
	Comic.lance_at(shot["cfx"], vis_from, dir)
	_release_post(from, tier_n, aw_on)
	Sfx.play("thunder", -7.0, 1.55 - 0.15 * float(tier_n))
	_fire_rt = Time.get_ticks_msec() * 0.001      # 12-08 镜头：先定在远处看矛飞出去，再猛地推回来（cam()）
	_fire_p = _cam_p
	var cam: Variant = player.cam
	if cam != null:
		cam.fov_punch(float(IDS.CHG_FOV_T[tier_n - 1]))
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


## 2026-12-07 出膛的镜头后处理（照用户录屏逐帧：第 0 帧横贯光斑 + 右上 / 左下彩虹漏光 + 视野拉宽，
## 第 2~3 帧过曝发灰，第 3~6 帧屏幕四周强烈径向抹开带 RGB 色散，之后 ~0.4 秒退掉）。中心以出膛点为心：人和准星那块清楚、四周抹开。
## 只给本机自己的屏幕（别人出膛不糊我的屏）。持续抹开在 _tick_recover 里按 _rush_left 续。
func _release_post(from: Vector3, tier_n: int, aw_on: bool) -> void:
	var i := tier_n - 1
	kit.post("pulse", [from, float(IDS.CHG_PULSE[i]), {"blur": 1.6, "chroma": 1.5, "dur": float(IDS.CHG_PULSE_DUR[i]),
			"aw": aw_on, "veil": 0.45 if Comic.on else 1.4, "flat": true, "fresh": true}])      # 漫画风：不要过曝发灰那一下
	kit.post("streak", [from, float(IDS.CHG_STREAK[i]), aw_on, 0.16 + 0.05 * float(tier_n)])
	kit.post("prism", [float(IDS.CHG_PRISM[i]), 0.35 + 0.1 * float(tier_n), 2 | 4])
	_rush_need = float(IDS.CHG_RUSH_T[i])
	_rush_left = _rush_need
	kit.post("rush", [1.0])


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
			Comic.lance_at(shot.get("cfx"), shot["pos"], shot["dir"])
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
		if bool(shot["aw"]) and not shot.has("split") and float(shot["s"]) >= IDS.CHG_TWIN_AT and not stop.is_finite():
			_split(shot)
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
		if not Comic.hit(Proj.aim_of(e), d, int(shot["tier"]), bool(shot["aw"])):
			kit.vfx("impact", [kit.fx_root(), cp, -d, 0.7 + 0.25 * float(shot["tier"]), bool(shot["aw"])])
		_note("hit", {"res": res, "s": float(shot["s"]) + along, "id": id})
		if float(shot["first_s"]) < 0.0:
			shot["first_s"] = float(shot["s"]) + along
			if int(shot["phase"]) == 0:
				# 贯穿第一个目标后再飞 CHG_DIVE_AFTER 米就折向地面
				shot["bend_at"] = minf(float(shot["first_s"]) + IDS.CHG_DIVE_AFTER, IDS.CHG_RANGE)


# ================================================================ 觉醒「一化三」（2026-12-07 用户）

## 主矛飞出 CHG_TWIN_AT 米：分出两根。各找一个主目标以外的敌人（主矛方向 CHG_TWIN_CONE 度以内，左右各一个优先），
## 没有就往左右张开 CHG_TWIN_SPREAD 度、朝主矛大致落点那一片地面斜插。判定按自己那条直线一步步走（贯穿、对每人一次），落地小一号的全套落地画面
func _split(shot: Dictionary) -> void:
	shot["split"] = true
	var p: Vector3 = shot["pos"]
	var d: Vector3 = shot["dir"]
	var aw_on := bool(shot["aw"])
	var tier_n := int(shot["tier"])
	var speed := float(shot["speed"])
	var main_t: Variant = (shot["target"] as WeakRef).get_ref() if shot["target"] is WeakRef else null
	var flat := Vector3(d.x, 0.0, d.z)
	flat = flat.normalized() if flat.length_squared() > 0.0004 else (-(player.global_basis.z as Vector3))
	var side := Vector3.UP.cross(flat).normalized()      # 左
	# 副目标：左右两边各挑最顺的一个
	var pick := [null, null]
	var best := [INF, INF]
	var cos_max := cos(deg_to_rad(IDS.CHG_TWIN_CONE))
	for e: Node3D in Proj.targets(player.get_tree()):
		if e == player or e == main_t or not Proj.alive(e) or Proj.hidden(e):
			continue
		var v := Proj.aim_of(e) - p
		var dist := v.length()
		if dist < 1.0 or dist > IDS.CHG_RANGE:
			continue
		var c := v.normalized().dot(d)
		if c < cos_max:
			continue
		var k := 0 if v.dot(side) >= 0.0 else 1
		var sc := dist * (2.0 - c)
		if sc < float(best[k]):
			best[k] = sc
			pick[k] = e
	# 主矛大致落在哪一片（地面）：没副目标时两根往这一片的左右斜插
	var plan_end: Vector3 = shot.get("plan_end", p + d * 20.0)
	var reach := clampf(Vector2(plan_end.x - p.x, plan_end.z - p.z).length(), 10.0, IDS.CHG_RANGE)
	for k in 2:
		var td: Vector3
		if pick[k] != null:
			td = (Proj.aim_of(pick[k]) - p).normalized()
		else:
			var sgn := 1.0 if k == 0 else -1.0
			var fl := flat.rotated(Vector3.UP, deg_to_rad(IDS.CHG_TWIN_SPREAD) * sgn)
			var gp := p + fl * reach
			gp.y = float(kit.floor_y(gp))
			td = (gp - p).normalized()
		# 沿这条线量到哪落地（穿过目标后继续往前，最远 CHG_RANGE + DIVE_MAX）
		var end := Vector3.INF
		var ss := 0.0
		var lim := IDS.CHG_RANGE + DIVE_MAX * 0.5
		while ss < lim:
			var stop := _stop_between(p + td * ss, p + td * minf(ss + 1.5, lim))
			if stop.is_finite():
				end = stop
				break
			ss += 1.5
		var ground := end.is_finite()
		if not ground:
			end = p + td * IDS.CHG_RANGE
		var vis: Variant = IDS.soft("spear", "make", [kit.fx_root(), float(IDS.CHG_LEN[tier_n - 1]) * IDS.CHG_TWIN_LEN_K, aw_on])
		IDS.call_on(vis, "fly", [p, end, speed, Callable(), {"keep": 0.6}])
		var tcfx: Variant = Comic.lance(maxi(tier_n - 1, 1), aw_on, Callable(), 0.75)
		Comic.lance_at(tcfx, p, td)
		_twins.append({"cfx": tcfx, "pos": p, "dir": td, "left": p.distance_to(end), "ground": ground, "end": end, "speed": speed, "tier": tier_n,
			"r": float(shot["r"]) * IDS.CHG_TWIN_R_K, "r_real": float(shot["r_real"]) * IDS.CHG_TWIN_R_K, "done": {}, "aw": aw_on,
			"vis": weakref(vis) if IDS.ok(vis) else null})
		if not Comic.ready():
			kit.vfx("bolt", [kit.fx_root(), p, p + td * 5.0, aw_on, {"width": 0.06, "life": 0.25, "forks": 2, "ends": 0, "smoke": false, "glow": 1.5}])
		kit.fx_send(IDS.FX_FIRE2, p, end - p, IDS.roll(maxi(tier_n - 1, 1), int(speed * 0.5), aw_on))
	# 分叉那一下：一团光 + 一圈环 + 雷声
	if not Comic.bend(p, d, aw_on):
		kit.vfx("flare", [p, 1.1 + 0.2 * float(tier_n), aw_on, 0.12])
		kit.vfx("ring", [kit.fx_root(), p, d, 1.4 + 0.3 * float(tier_n), aw_on, {"life": 0.35, "flare": false}])
	kit.post("streak", [p, 0.8, aw_on, 0.12])
	Sfx.play("thunder", -9.0, 1.4)
	stat["split"] = int(stat.get("split", 0)) + 1
	_note("split", {"s": float(shot["s"]), "picked": int(pick[0] != null) + int(pick[1] != null)})


func _tick_twins(cdt: float) -> void:
	var i := 0
	while i < _twins.size():
		var tw: Dictionary = _twins[i]
		var step := minf(float(tw["speed"]) * cdt, float(tw["left"]))
		while step > 0.0005:
			var st := minf(step, IDS.CHG_STEP)
			var a: Vector3 = tw["pos"]
			var b := a + (tw["dir"] as Vector3) * st
			_twin_strike(tw, a, b)
			tw["pos"] = b
			tw["left"] = float(tw["left"]) - st
			step -= st
		Comic.lance_at(tw.get("cfx"), tw["pos"], tw["dir"])
		if float(tw["left"]) <= 0.0005:
			_twin_land(tw)
			_twins.remove_at(i)
		else:
			i += 1


func _twin_strike(tw: Dictionary, a: Vector3, b: Vector3) -> void:
	var cands: Array = kit.seg_targets(a, b, float(tw["r"]))
	if cands.is_empty():
		return
	var done: Dictionary = tw["done"]
	var d: Vector3 = tw["dir"]
	var narrow: Array = []
	var narrow_got := false
	for e: Variant in cands:
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if done.has(id):
			continue
		if bool(kit.is_real(e)):
			if not narrow_got:
				narrow_got = true
				narrow = kit.seg_targets(a, b, float(tw["r_real"]))
			if not narrow.has(e):
				continue
		done[id] = true
		var info: Dictionary = (IDS.HIT["chg_twin%d" % int(tw["tier"])] as Dictionary).duplicate()
		info["dir"] = d
		var res := int(kit.hit(e, info))
		if res < 0:
			continue
		stat["twin_hit"] = int(stat.get("twin_hit", 0)) + 1
		var cp := a + d * clampf((Proj.aim_of(e) - a).dot(d), 0.0, a.distance_to(b))
		if not Comic.hit(Proj.aim_of(e), d, maxi(int(tw["tier"]) - 1, 1), bool(tw["aw"])):
			kit.vfx("impact", [kit.fx_root(), cp, -d, 0.8 + 0.25 * float(tw["tier"]), bool(tw["aw"])])
		_note("twin_hit", {"res": res, "id": id})


func _twin_land(tw: Dictionary) -> void:
	var end: Vector3 = tw["end"]
	var aw_on := bool(tw["aw"])
	var tier_n := int(tw["tier"])
	var vis: Variant = (tw["vis"] as WeakRef).get_ref() if tw["vis"] is WeakRef else null
	Comic.lance_end(tw.get("cfx"))
	if not bool(tw["ground"]):
		if not Comic.bend(end, tw["dir"], aw_on):
			kit.vfx("flare", [end, 0.9, aw_on, 0.1])
		if IDS.ok(vis):
			IDS.call_on(vis, "vanish", [0.15, true])
		return
	var t2 := maxi(tier_n - 1, 1)
	kit.blast(end, float(IDS.CHG_CRATER[t2 - 1]) * 0.8, float(IDS.CHG_CRATER_POW[t2 - 1]), tw["dir"])
	var got: Array = kit.area(end, float(IDS.CHG_BLAST[t2 - 1]) * 0.8, IDS.HIT["chg_burst"])
	land_fx(end, tw["dir"], t2, aw_on, kit.fx_root())
	if IDS.ok(vis):
		IDS.call_on(vis, "vanish", [0.6, true])
	var cam: Variant = player.cam
	if cam != null and end.distance_to(player.center()) < 35.0:
		cam.add_trauma(0.2)
	stat["twin_land"] = int(stat.get("twin_land", 0)) + 1
	_note("twin_land", got.size())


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
	if not Comic.bend(p, dv, aw_on):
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
	Comic.lance_end(shot.get("cfx"))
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
	kit.blast(pos, float(IDS.CHG_CRATER[tier_n - 1]), float(IDS.CHG_CRATER_POW[tier_n - 1]), d)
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
	Combat.hitstop(float(IDS.CHG_LAND_STOP_T[tier_n - 1]))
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
	# ---- 画面（全套在 land_fx：远端同一份）+ 本机镜头
	land_fx(rp, d, tier_n, aw_on, kit.fx_root())
	var cam: Variant = player.cam
	var near_k := clampf(1.0 - (rp.distance_to(player.center()) - 12.0) / 30.0, 0.0, 1.0)
	if cam != null and near_k > 0.0:
		cam.add_trauma(float(IDS.CHG_LAND_TRAUMA[tier_n - 1]) * near_k)
		if cam.has_method("slam"):
			cam.slam(float(IDS.CHG_LAND_SLAM[tier_n - 1]) * near_k)
	kit.post("pulse", [rp, float(IDS.CHG_LAND_PULSE[tier_n - 1]), {"blur": 1.3, "chroma": 1.4, "veil": 1.6, "dur": 0.42 + 0.06 * float(tier_n), "aw": aw_on, "fresh": true}])
	kit.post("streak", [rp + Vector3.UP * 0.8, 0.9 + 0.35 * float(tier_n), aw_on, 0.2])
	if tier_n >= 3:
		kit.post("prism", [0.8, 0.6, 0])
	_note("land", {"why": why, "s": float(shot["s"]), "rod": int(shot["rod"])})
	if tier_n >= 3:
		var me: WeakRef = weakref(self)
		kit.after(IDS.CHG_BURST_DELAY, func() -> void:
			var m: Variant = me.get_ref()
			if m != null:
				m._burst(rp, aw_on), true)


## 2026-12-07 落地全套画面（用户：「破坏力度跟冲击力都不够帅，这可是帝阶」）。本机 _land 和远端 FX_FIRE2 落地共用这一份；镜头 / 顿帧 / 后处理本机另算。
## 照参考图的电影感白炽雷光走（不走动漫硬边）：一根从天上砸下来的雷柱 + 白炽爆心 → 贴地两圈厚光环往外推 + 空间波动 →
## 沿地面往四周爬的放射状地裂电弧（过 0.1 秒再闪一遍）→ 大块碎石翻飞 + 灰色尘墙 + 烟柱 → 细长火花喷泉 → 坑里余电乱窜 1 秒多。
## 档位只调份量：一档 ~55%、二档 ~75%、三档全量（三档另有 CHG_BURST_DELAY 后的落点爆 _burst 和外圈三道落雷）。
static func land_fx(rp: Vector3, d: Vector3, tier_n: int, aw_on: bool, root: Variant = null) -> void:
	if Vfx.root == null:
		return
	if root == null:
		root = Vfx.root
	var t := clampi(tier_n, 1, 3)
	var k: float = [0.55, 0.75, 1.0][t - 1]
	var rad := float(IDS.CHG_CRATER[t - 1])
	var lite := Vfx.lite
	var g := rp + Vector3.UP * 0.06
	var col := Color(1.0, 0.86, 0.55) if aw_on else Color(0.82, 0.9, 1.0)
	# 2026-12-14 漫画风（负责人：「漫画的感觉不够，有点太写实了」）：锯齿爆花 + 菱形雷印 + 墨池火丝 + 墨方块，整套在 Comic.land；
	# 老的雷柱 / 光环 / 尘墙 / 烟柱 / 火花不画，只留拟声字、空间波动、场景打光、碎石和声音
	if Comic.land(rp, d, t, aw_on, rad):
		Vfx.flash_light(rp + Vector3.UP * 1.5, col, 5.0 + 3.0 * float(t), rad * 3.0, 0.3)
		ComicSfx.pop(rp + Vector3.UP * 3.0, "BUMP!", {"size": 0.9 + 0.12 * float(t), "life": 0.8 + 0.05 * float(t)})
		Vfx.space_ring(rp + Vector3.UP * 0.5, rad * (2.6 + 0.4 * float(t)), col, 0.55 + 0.1 * float(t), 0.05 + 0.02 * float(t))
		Vfx.debris(rp + Vector3.UP * 0.3, Vector3.UP, [Color(0.2, 0.22, 0.6), Color(0.12, 0.1, 0.34), Color(0.44, 0.43, 0.5), Color(0.95, 0.95, 1.0)], int(float(8 + 6 * t) * (0.5 if lite else 1.0)), 10.0 + 4.0 * float(t), 1.1 + 0.3 * float(t))
		Sfx.play("fist_boom", -6.0 + 1.5 * float(t), 1.0 - 0.1 * float(t))
		Sfx.play("thunder", -5.0 + 1.0 * float(t), 0.9 - 0.08 * float(t))
		return
	# 1 天上砸下来的雷柱（lead 0 = 和矛同一刻到）+ 白炽爆心
	IDS.soft("vfx", "strike", [root, rp, rad * 0.55, aw_on, {"lead": 0.0, "big": t - 1, "height": 10.0 + 4.0 * float(t)}])
	IDS.soft("vfx", "impact", [root, rp, Vector3.UP, 1.8 + 1.0 * float(t), aw_on])
	IDS.soft("vfx", "flare", [rp + Vector3.UP * 0.8, 1.2 + 0.4 * float(t), aw_on, 0.16 + 0.03 * float(t)])
	Vfx.flash_light(rp + Vector3.UP * 1.5, col, 6.0 + 4.0 * float(t), rad * 3.0, 0.35)
	# 2026-12-09 漫画拟声字「BUMP!」（用户参考图，异次元学院战斗风）：场景里的 3D 公告板，档越高越大
	ComicSfx.pop(rp + Vector3.UP * 3.0 + Vector3(0.0, 0.0, 0.0), "BUMP!", {"size": 0.9 + 0.12 * float(t), "life": 0.8 + 0.05 * float(t)})      # 场景里的公告板，三档约 4.3 米宽；抬到 3 米高，别和伤害数字 / 血条叠在一起
	# 2 贴地两圈厚光环 + 空间波动
	IDS.soft("vfx", "ring", [root, g + Vector3.UP * 0.1, Vector3.UP, rad * 1.5, aw_on, {"thick": 1.6, "life": 0.5, "flare": false}])
	Vfx.space_ring(rp + Vector3.UP * 0.5, rad * (2.6 + 0.4 * float(t)), col, 0.55 + 0.1 * float(t), 0.05 + 0.02 * float(t))
	_remote_later(0.07, func() -> void:
		IDS.soft("vfx", "ring", [root if is_instance_valid(root) else Vfx.root, g + Vector3.UP * 0.25, Vector3.UP, rad * 2.0, aw_on, {"thick": 0.7, "life": 0.7, "flare": false}]))
	# 3 放射状地裂电弧：贴地往外爬，0.1 秒后同一批再闪一遍（像地面裂开、雷在缝里跑）
	var n_crack := int(float(6 + 3 * t) * (0.6 if lite else 1.0))
	var a0 := randf() * TAU
	var lines: Array = []
	for i in n_crack:
		var ang := a0 + TAU * (float(i) + randf_range(-0.3, 0.3)) / float(n_crack)
		var ln := rad * randf_range(1.2, 2.1)
		var e := g + Vector3(cos(ang), 0.0, sin(ang)) * ln
		lines.append([g + Vector3(cos(ang), 0.0, sin(ang)) * rad * 0.2, e])
	for ab: Array in lines:
		IDS.soft("vfx", "bolt", [root, ab[0], ab[1], aw_on, {"width": 0.08 + 0.025 * float(t), "rough": 0.12, "amp": 0.55, "forks": 3, "life": 0.6, "smoke": false, "ends": 0, "glow": 1.7}])
	_remote_later(0.11, func() -> void:
		for ab2: Array in lines:
			if randf() < 0.7:
				IDS.soft("vfx", "bolt", [Vfx.root, ab2[0], ab2[1], aw_on, {"width": 0.06 + 0.015 * float(t), "rough": 0.14, "amp": 0.6, "forks": 2, "life": 0.45, "smoke": false, "ends": 0, "glow": 1.3}]))
	# 4 碎石翻飞 + 尘墙 + 烟柱
	var stones := [Color(0.58, 0.56, 0.54), Color(0.44, 0.43, 0.42), Color(0.7, 0.68, 0.65), Color(0.33, 0.32, 0.32), Color(0.95, 0.95, 0.97)]
	Vfx.debris(rp + Vector3.UP * 0.3, Vector3.UP, stones, int(float(14 + 10 * t) * (0.5 if lite else 1.0)), 10.0 + 4.0 * float(t), 1.3 + 0.35 * float(t))
	Vfx.dust(g + Vector3.UP * 0.1, int(float(14 + 8 * t) * (0.5 if lite else 1.0)), 6.0 + 2.5 * float(t), 1.5 + 0.45 * float(t))
	IDS.soft("vfx", "smoke", [root, rp, rad * 1.1, aw_on, {"ground": true, "life": 2.4 + 0.4 * float(t), "rise": 1.6, "dens": 0.8, "lit": 0.7, "swirl": 0.9}])
	IDS.soft("vfx", "smoke", [root, g, rad * 1.9, aw_on, {"ground": true, "life": 2.0 + 0.3 * float(t), "rise": 0.35, "dens": 0.6, "lit": 0.3, "swirl": 0.5}])     # 贴地往外滚的尘墙
	# 5 细长火花：往上的喷泉 + 贴地四散
	IDS.soft("vfx", "sparks", [root, rp + Vector3.UP * 0.1, Vector3.UP, int(24.0 + 16.0 * float(t)), aw_on, {"spread": 28.0, "speed": 20.0 + 5.0 * float(t), "life": 0.9 + 0.15 * float(t)}])
	IDS.soft("vfx", "sparks", [root, rp + Vector3.UP * 0.15, Vector3.UP, int(16.0 + 12.0 * float(t)), aw_on, {"spread": 86.0, "speed": 15.0 + 3.0 * float(t), "life": 0.7}])
	# 6 坑里余电乱窜（2 秒，越来越稀）
	var n_res := int(float(8 + 5 * t) * (0.6 if lite else 1.0))
	for i in n_res:
		_remote_later(0.2 + 1.9 * pow(float(i) / float(maxi(n_res, 1)), 1.4) + randf() * 0.08, func() -> void:
			var ang2 := randf() * TAU
			var p0 := g + Vector3(cos(ang2), 0.0, sin(ang2)) * rad * randf_range(0.1, 0.5)
			var ang3 := ang2 + randf_range(1.6, 4.6)
			var p1 := g + Vector3(cos(ang3), 0.0, sin(ang3)) * rad * randf_range(0.3, 0.8)
			IDS.soft("vfx", "bolt", [Vfx.root, p0, p1, aw_on, {"width": 0.05, "rough": 0.15, "amp": 0.5, "forks": 2, "life": 0.3, "smoke": false, "ends": 0, "glow": 1.1}]))
	# 7 三档：外圈三道落雷跟着砸（晚 0.12~0.3 秒，一圈排开）
	if t >= 3:
		var b0 := randf() * TAU
		for i in 3:
			var ang4 := b0 + TAU * float(i) / 3.0
			var q := rp + Vector3(cos(ang4), 0.0, sin(ang4)) * rad * 1.25
			_remote_later(0.12 + 0.08 * float(i), func() -> void:
				IDS.soft("vfx", "strike", [Vfx.root, q, rad * 0.3, aw_on, {"lead": 0.0, "big": 0, "cloud": false}]))
	Sfx.play("fist_boom", -6.0 + 1.5 * float(t), 1.0 - 0.1 * float(t))
	Sfx.play("thunder", -5.0 + 1.0 * float(t), 0.9 - 0.08 * float(t))


## 三档的落点爆（晚 CHG_BURST_DELAY 秒、单独一个命中包）
func _burst(pos: Vector3, aw_on: bool) -> void:
	if kit == null or not IDS.ok(player):
		return
	var got: Array = kit.area(pos, float(IDS.CHG_BLAST[2]), IDS.HIT["chg_burst"])
	stat["burst"] = int(stat["burst"]) + 1
	if not Comic.blast(pos, aw_on, float(IDS.CHG_BLAST[2])):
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
		_cam_p = smoothstep(0.0, 1.0, clampf(_held / IDS.CAM_CHG_RAMP, 0.0, 1.0))
		return _cam_far(_cam_p, IDS.CAM_CHG_RATE)
	var since := Time.get_ticks_msec() * 0.001 - _fire_rt
	if since < IDS.CAM_CHG_HOLD:
		return _cam_far(_fire_p, 30.0)      # 出膛：定在远处看矛飞出去
	if since < IDS.CAM_CHG_HOLD + IDS.CAM_CHG_SNAP:
		return {"dist": lerpf(1.0, IDS.CAM_CHG_SNAP_DIST, _fire_p), "rate": IDS.CAM_CHG_SNAP_RATE}      # 猛地推回来，推过头一点
	if _cam_back > 0:
		return IDS.CAM_BACK
	return {}


## 蓄力机位（CAM_CHG_FAR 按 p 成推过去）：斜侧越肩 + 拉远
func _cam_far(p: float, rate: float) -> Dictionary:
	var out := {"rate": rate}
	for k: String in IDS.CAM_CHG_FAR:
		var v := float(IDS.CAM_CHG_FAR[k])
		out[k] = lerpf(1.0, v, p) if k == "dist" else v * p
	return out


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
		if not Comic.fizzle(c, bool(kit.aw())):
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
	Comic.charge_end(_cfx)
	_cfx = null
	for shot: Dictionary in _shots:
		Comic.lance_end(shot.get("cfx"))
		var v: Variant = _vis(shot)
		if v != null and not bool(shot["landed"]):
			IDS.call_on(v, "pop", [])
	_shots.clear()
	for tw: Dictionary in _twins:
		Comic.lance_end(tw.get("cfx"))
		var tv: Variant = (tw["vis"] as WeakRef).get_ref() if tw["vis"] is WeakRef else null
		if IDS.ok(tv):
			IDS.call_on(tv, "pop", [])
	_twins.clear()
	_held = 0.0
	_tier = 0
	_full_t = 0.0
	_full_beat = 0.0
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
	_fire_rt = -10.0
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
				IDS.soft("vfx", "gather", [Vfx.root, pos, 1.9, float(IDS.CHG_TIERS[2]), aw_on, {"axis": dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP, "len": float(IDS.CHG_LEN[2]) * 0.8}])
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
					n.global_basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)      # 2026-12-07 正对出手方向
					n.global_position = pos + d * (float(IDS.CHG_LEN[tier_n - 1]) * 0.5 - FORM_LEN0 * 0.5)
					if tier_n == 1 and n.has_method("dissolve_in"):
						IDS.call_on(n, "dissolve_in", [0.3])      # 远端：一档出来的那根也是消融幻化出来
					else:
						IDS.call_on(n, "appear", [0.15])
				if not Comic.tier_up(pos + dir.normalized() * float(IDS.CHG_LEN[tier_n - 1]) * 0.5, dir, tier_n, aw_on):
					IDS.soft("vfx", "flare", [pos, 0.45 + 0.25 * float(tier_n), aw_on, 0.1])
			_:
				IDS.call_on(old, "pop", [])
				if not Comic.fizzle(pos, aw_on):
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
		Comic.lance_fly(pos, to, speed, tier2, aw_on)
		if not Comic.launch(pos, d2, tier2, aw_on, NAN):
			IDS.soft("vfx", "ring", [Vfx.root, pos, d2, 0.9 + 0.35 * float(tier2), aw_on])
			IDS.soft("vfx", "flare", [pos, 0.9 + 0.3 * float(tier2), aw_on, 0.12])
		return true
	# FX_FIRE2：折点 → 落点（落地的坑由场景破坏自己同步，桩由 FX_ROD 立）
	var land := pos + dir.limit_length(DIVE_MAX + 6.0)
	var ln := pos.distance_to(land)
	if ln >= 0.5:
		_remote_spear(pos, land, speed, tier2, aw_on, 0.1)
		_remote_tear(pos, land, speed, aw_on)
		if not Comic.lance_fly(pos, land, speed, tier2, aw_on):
			IDS.soft("vfx", "bolt", [Vfx.root, pos, land, aw_on, {}])
	_remote_later(ln / speed, func() -> void:
		land_fx(land, dir.normalized() if dir.length_squared() > 1e-6 else Vector3.DOWN, tier2, aw_on, null)
		IDS.soft("post", "pulse", [land, float(IDS.CHG_LAND_PULSE[tier2 - 1]) * 0.6, {"aw": aw_on}]))
	if tier2 >= 3:
		_remote_later(ln / speed + IDS.CHG_BURST_DELAY, func() -> void:
			if not Comic.blast(land, aw_on, float(IDS.CHG_BLAST[2])):
				IDS.soft("vfx", "strike", [Vfx.root, land, float(IDS.CHG_BLAST[2]) * 0.6, aw_on, {"lead": 0.0, "big": 1}]))
	return true


static func warm_nodes() -> Array:
	return Comic.warm_nodes()      # 漫画风着色器开机先编好，免得第一次出膛那一帧卡
