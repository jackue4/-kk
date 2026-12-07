extends RefCounted
## 雷神宙斯 · 模块 lz_blink：雷闪（空中接管闪现）· 雷影（闪现残影表）· 回闪 · 影矛（DESIGN 3.1 全部 + 第二节「雷影」；镜头 3.2；觉醒的 3 次 / 3 个 / 3.5 秒在第七节）。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、只 preload lz_ids、存对象用 WeakRef、延时走 kit.after、判定不依赖画面节点）。
## kit 每帧最先 tick 这个模块（在主矛状态机之前）。雷影在不在只看这里的表（_shades）：画面节点 lz_shade 只是跟着演，节点没了 / 载不进来不影响判定。
##
## 一、雷闪（blink_press；Player.blink() 过了常规禁闪检查、扣次数之前来问）
##   · 不在空战（地面 / 飞行 / 起飞）→ false，走原版。地面闪避不接管：只在 tick 里看 player.is_dashing() 的上升沿原地留一个雷影 + 起止电光。
##   · 空战、不是被打飞（BLOWN）而 kit.dash_total() < 1 → false（原版接着也会因为次数不够不闪）。
##   · BLOWN 里 = 受身：不扣次数、不触发回闪，照常雷闪（air.on_blink() 自己给受身的保护）。
##   · 摇杆正指着一个雷影（见三）→ 回闪；否则普通雷闪：
##       方向 = 摇杆 × 空战朝向基（带镜头俯仰；没推 = 镜头正前）→ 落点按 IDS.BLINK_TRY(_AW) 逐个用 air._legal() 试（候选点先抬到离地 BLINK_FLOOR_PAD 以上），全不行原地闪（照扣、照给无敌和雷影）
##       → 扣 1 次 → caster.cancel() → 旧位置拍雷影 → air.on_blink()（打断手上的招、给 0.25 秒无敌）→ 写位置 → 朝向（有空战目标朝它，没有朝闪现方向）
##       → 镜头（见五）→ player._blink_cd = BLINK_CD → 到达姿势 lz48_blink → 电光 / 余辉 / 联机包。
## 二、雷影表（list / drop_shade / pop / stomp）
##   · 每项 {id, feet 脚底, pos 身体中心, yaw, left 剩几秒, life, busy, node}；老的在前。上限 SHADE_MAX（觉醒 _AW）：超了挤掉最老的（正被用着的不挤）。
##   · 寿命按真实时间走，kit.life_held()（终结升空）时不走、也不被踩灭；busy（正在掷影矛 / 被回闪选中预亮）的不过期不被踩。
##   · 踩灭：敌方真人进到 SHADE_STOMP_R 米内（每帧比）；别的模块的命中想扫掉雷影调 stomp(center, radius)；本人挨打时离自己 SHADE_HURT_R 米内的雷影也算被扫到。
##   · 画面节点 = lz_shade.make(模型根, 立在哪, 觉醒, 寿命 + SHADE_VIS_PAD)，到点由这里显式 fade()。
##     烘网格的耗时：登场招里（吃下去 SHADE_TPL_AT[0] 秒，抄矛举过头那一拍）自己烘一张量一次（probe_ms）；> SHADE_BAKE_MS = 接着在登场招里再烘两张
##     （甩到肩后 / 收势），以后的雷影在这 SHADE_TPL_N 张定型姿势里轮着用、不再现烘；烘好的网格跨多次吃留着（换了模型才重烘）。
##     模板 = 一组不上渲染层、不带蒙皮的静态网格，交给 lz_shade.make 当 src：它看到没有蒙皮就不再烘。set_prebake(-1 自动 / 0 永远现烘 / 1 永远用模板)、bake_info() 读数。
## 三、回闪（摇杆推过 STICK_PUSH 且指向某个雷影 BACK_CONE_DEG 度内、距离 BACK_MIN ~ BACK_RANGE 米；几个都在锥里取夹角最小的）
##   · 夹角：水平距离 ≥ 1 米时比水平夹角（高低差不挡回闪），雷影几乎在正上 / 正下时比三维夹角。
##   · 被选中的雷影常亮（每 0.22 秒 flash 一下 + 软调用 mark(on)）、触屏「闪」换字「回」（btn_text("dash")）。
##   · 按下当帧：扣 1 次、退还 BACK_REFUND（BACK_REFUND_GAP 秒内最多退一次；HURT 里发动不退）、air.on_blink() 给无敌、_blink_cd = BACK_CD、雷影预亮；
##     BACK_LEAD 秒（真实时间）后人到雷影处，雷影消耗掉、不留新雷影。预亮期间站定（drive 返回零速度）、不能出手。被打断（kit 的 cancel）= 这次回闪作废、雷影放回。
##   · 雷影那个位置现在不合法（被堵了）= 退成普通雷闪。
## 四、影矛（volley(target, point)；kit.volley() 转到这）
##   · 每个没在用的雷影：汇电 VOLLEY_GATHER 秒 → 出手（这一刻锁落点 = 目标当前的瞄准点；没目标 = point）→ 亮起后 VOLLEY_T 秒命中（真实时间）。
##   · 出手后目标离锁定点 ≤ VOLLEY_TRACK 米就跟着修正；超过 = 闪 / 疾行躲开了，矛照锁定点飞、打空。中途有实心挡着也算打空。
##   · 命中 = kit.hit(目标, IDS.HIT["volley"] 怪 0.25 轻击 / ["volley_real"] 真人 0.3 chip)；没目标朝落点掷时落点 VOLLEY_R 米内最近的一个敌人吃这一下。出手后雷影消散。
## 五、镜头（cam）：闪后 BLINK_CAM_T 秒内返回 {lag, rate}（rate 要快：闪的那一帧 lag 就得升起来，不然那一帧取景中心硬跳），之后补 CAM_BACK_FRAMES 帧回位；
##   同一帧调 cam.warp_follow(Vector3.ZERO) 只是告诉斗法镜头「这一下不用你记瞬移滞后」（不然和 lag 叠两层）；cam.duel_hold(BLINK_DUEL_HOLD)。
##   兜底：闪的这一帧 kit.cam_req() 胜出的不是这里的表（别的模块正占着镜头请求、又没带 lag）→ 改用 cam.warp_follow(旧 − 新) 滑过去。
## 六、别的模块能调的（经 kit.ask("blink", 名, 参数)）
##   drop_shade(pos = null, yaw = null) -> int      # 留一个雷影（pos = 脚底坐标，缺省人现在的位置 / 朝向）；返回 id（0 = 没留成）。S4 后撤 / Z 起点 / Q 反制用
##   leave_shade(at = null) -> int                  # 同上（lz_m1 / lz_skills 已经在用的名字）
##   list() -> Array                                # 【kit.shades()】[{pos 身体中心, feet, yaw, ref 画面节点或 null, left, id, busy}]
##   count() -> int · pop(id, quiet := false) -> bool（收掉一个；终结连锁引爆用）· stomp(center, radius) -> int（扫掉这个球里的雷影）
##   volley(target, point) -> int                   # 【kit.volley()】
## 七、画面号：FX_BLINK（pos 旧脚底 / dir = 新 − 旧 / BLINK_* / 值 = 雷影寿命 ×10）· FX_SHADE_USE（pos 雷影脚底 / dir = 目标点 − 雷影中心 / SHADE_*）·
##   FX_THROW 的 THROW_SHADE（pos 起点 / dir = 终点 − 起点 / 值 = 速度 ÷ 2）。远端的雷影自己带寿命（≤ REMOTE_SHADE_LIFE(_AW)），进 IDS.REMOTE_GROUP。
## 数字全在 lz_ids 第五组（BLINK_* DASH_* SHADE_* VOLLEY_* BACK_*）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const UP_C := Vector3(0.0, 0.95, 0.0)        # 脚底 → 身体中心（同 player.center()）
const BODY := Vector3(0.0, 1.05, 0.0)        # 脚底 → air._legal() 探身体的那个点（air_melee.BODY_Y）
const RSHADE_GROUP := "lz48_rshade"          # 远端的雷影
const REMOTE_NEAR := 2.5                     # 远端按位置找雷影的半径
const REMOTE_OWNER_R := 16.0                 # 远端：发包的那个木偶离旧位置最多这么远
const REMOTE_SHADE_CAP := 4                  # 远端同一片地方最多留几个雷影（包乱了也不堆）
const LOG_MAX := 48

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null

var _shades: Array = []        # 雷影表，老的在前
var _next := 1
var _vol: Array = []           # 在路上的影矛
var _back := {}                # 进行中的回闪 {id, to, t, f0}
var _refund_cd := 0.0          # 回闪退还：还要等几秒才能再退
var _cam_rq := {}              # 交给镜头的那张表（同一个对象：靠它认「胜出的是不是我」）
var _cam_t := 0.0
var _cam_back := 0
var _was_dash := false
var _mark_id := 0              # 摇杆正指着的那个雷影（0 = 没有）
var _mark_t := 0.0
var _hold_t := 0.0
var _pose_ok := -1             # 到达姿势在不在（-1 没查过）
var _sfx: Variant = null

# ---- 预烘
var _tpl_data: Array = []      # 定型姿势模板：每张 = [[网格, 相对模型根的变换], ...]。只是网格资源，跨多次吃留着（不用每次吃都重烘）
var _tpl_nodes: Array = []     # 和 _tpl_data 对齐：WeakRef → 模板节点（挂在 kit.fx_root() 下，传承结束跟着释放；下次用到再照网格搭）
var _tpl_src := 0              # 这些模板是照哪个模型根烘的（instance id）
var _tpl_i := 0
var _tpl_mode := -1            # -1 自动（按 probe_ms）/ 0 永远现烘 / 1 永远用模板
var _probe_try := 0
var _probe_i := 0
var probe_ms := -1.0           # 登场招里量的：一个人所有蒙皮网格烘一遍的毫秒数（-1 = 还没量到）
var probe_n := 0               # 那一次烘了几块网格
var make_ms: Array = []        # 每次立雷影整个过程的毫秒数 [毫秒, 是不是现烘]

# ---- 自检读的
var stat := {}                 # 计数：flash / back / refund / tech / stay / dodge / shade / stomp / expire / squeeze / volley / vol_hit / vol_miss
var last := {}                 # 上一次闪现的明细 {kind, from, to, dist, shade, paid, refund, cam}
var vlog: Array = []           # 影矛落定的流水 {t, res, real, lost, blocked, had, sid}


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p
	_cam_rq = {"lag": float(IDS.BLINK_CAM["lag"]), "rate": IDS.BLINK_CAM_RATE}


# ================================================================ 生命周期

func begin() -> void:
	clear()
	_was_dash = player != null and bool(player.is_dashing())      # 冲刺到一半吃下去：不算上升沿
	_probe_try = 0
	_probe_i = 0
	_tpl_check()
	if _tpl_mode != 0 and (probe_ms < 0.0 or (_use_tpl() and _tpl_data.size() < IDS.SHADE_TPL_N)):
		kit.after(float(IDS.SHADE_TPL_AT[0]), Callable(self, "_probe"), true)


func awaken(on: bool) -> void:
	if on:
		return
	# 觉醒收了：多出来的那个雷影收掉
	while _shades.size() > IDS.SHADE_MAX and _squeeze():
		pass


## 被外部打断（挨打 / 被抓 / 倒地 / 死的那一帧）：预亮中的回闪作废，雷影放回去。已经出手的影矛照飞
func cancel() -> void:
	_back_drop()


## 全收（幂等）：雷影、在路上的影矛、回闪、标记、镜头计时。不发包（远端收到 EAT_END 自己清）
func clear() -> void:
	for sh: Dictionary in _shades:
		IDS.call_on(_node(sh), "fade")
	_shades.clear()
	for v: Dictionary in _vol:
		IDS.call_on(_ref(v.get("snode")), "fade")
		IDS.call_on(_ref(v.get("node")), "pop")
	_vol.clear()
	_back = {}
	_mark_id = 0
	_mark_t = 0.0
	_cam_t = 0.0
	_cam_back = 0
	_refund_cd = 0.0
	_hold_t = 0.0
	_was_dash = false


# ================================================================ 每帧

func tick(_dt: float, rdt: float) -> void:
	if _refund_cd > 0.0:
		_refund_cd -= rdt
	if _cam_t > 0.0:
		_cam_t -= rdt
		if _cam_t <= 0.0:
			_cam_back = IDS.CAM_BACK_FRAMES
	elif _cam_back > 0:
		_cam_back -= 1
	_tick_dash()
	_tick_back(rdt)
	_tick_shades(rdt)
	_tick_volley(rdt)
	_tick_mark(rdt)


## 原版的冲刺（地面闪避 / 没被接管的闪现）：起步那一帧原地留一个雷影 + 起电光，停下那一帧止电光。接管的雷闪不设 _dash_left，不会进这里
func _tick_dash() -> void:
	var dashing := bool(player.is_dashing())
	if dashing and not _was_dash:
		var from: Vector3 = player.global_position
		var ddir: Vector3 = player.get("_dash_dir")
		var left := float(player.get("_dash_left"))
		var aw_on := _aw()
		_add(from, float(player.get("_facing")), false)
		_bump("dodge")
		kit.vfx("flare", [from + UP_C, 0.45, aw_on, 0.1])
		kit.vfx("sparks", [kit.fx_root(), from + UP_C, -ddir, 5, aw_on, {"speed": 8.0, "life": 0.4}])
		kit.fx_send(IDS.FX_BLINK, from, ddir * left, IDS.roll(IDS.BLINK_DODGE_IN, int(_life() * 10.0), aw_on))
	elif not dashing and _was_dash:
		var at: Vector3 = player.center()
		kit.vfx("flare", [at, 0.35, _aw(), 0.08])
		kit.fx_send(IDS.FX_BLINK, player.global_position, Vector3.ZERO, IDS.roll(IDS.BLINK_DODGE_OUT, 0, _aw()))
	_was_dash = dashing


func _tick_shades(rdt: float) -> void:
	if _shades.is_empty():
		return
	if bool(kit.life_held()):
		# 终结升空：寿命冻住、不被踩；画面节点自己的寿命也顶住（隔一会儿续一次）
		_hold_t -= rdt
		if _hold_t <= 0.0:
			_hold_t = 0.5
			for sh: Dictionary in _shades:
				_keep_node(_node(sh))
		return
	_hold_t = 0.0
	var reals: Array = kit.reals_near(IDS.SHADE_STOMP_SCAN)
	var i := 0
	while i < _shades.size():
		var sh: Dictionary = _shades[i]
		if bool(sh["busy"]):
			i += 1
			continue
		sh["left"] = float(sh["left"]) - rdt
		var why := "expire" if float(sh["left"]) <= 0.0 else ""
		if why == "":
			for e: Variant in reals:
				if _real_on(e, sh):
					why = "stomp"
					break
		if why != "":
			_bump(why)
			_remove_at(i, true)
		else:
			i += 1


func _tick_mark(rdt: float) -> void:
	var id := 0
	if not _shades.is_empty() and _back.is_empty() and _can_back():
		var pick := _back_pick()
		if not pick.is_empty():
			id = int(pick["id"])
	if id != _mark_id:
		IDS.call_on(_node_of(_mark_id), "mark", [false])
		_mark_id = id
		_mark_t = 0.0
		IDS.call_on(_node_of(id), "mark", [true])
	if id != 0:
		_mark_t -= rdt
		if _mark_t <= 0.0:
			_mark_t = 0.22
			IDS.call_on(_node_of(id), "flash", [0.26])


# ================================================================ 雷闪

func blink_press() -> bool:
	if player == null or bool(player.dead) or int(player.st) != Player.St.AIR:
		return false
	if not _back.is_empty():
		return true        # 回闪预亮中又按了一下：吞掉
	var a: Variant = player.air
	var blown := int(a.state) == int(a.A.BLOWN)
	if not blown and float(kit.dash_total()) < 1.0:
		return false
	if not blown:
		var pick := _back_pick()
		if not pick.is_empty() and _back_go(pick, int(a.state) == int(a.A.HURT)):
			return true
	_flash(blown)
	return true


func _flash(blown: bool) -> void:
	var aw_on := _aw()
	var a: Variant = player.air
	var from: Vector3 = player.global_position
	var c0: Vector3 = player.center()
	var iv: Vector2 = kit.stick()
	var b: Basis = player.call("_fly_basis")
	var dir: Vector3 = b * Vector3(iv.x, 0.0, iv.y)
	dir = dir.normalized() if dir.length() >= 0.1 else (b * Vector3.FORWARD).normalized()
	var to := from
	var tries: Array = IDS.BLINK_TRY_AW if aw_on else IDS.BLINK_TRY
	for d: float in tries:
		var p := from + dir * d
		p.y = maxf(p.y, float(kit.floor_y(p)) + IDS.BLINK_FLOOR_PAD)
		if bool(a._legal(p, c0)):
			to = p
			break
	if not blown:
		_pay()
	player.caster.cancel()
	var sid := _add(from, float(player.get("_facing")), false)      # 先拍：姿势还是出发那一刻的
	a.on_blink()
	var keep := minf((player.velocity as Vector3).length() * 0.5, IDS.BLINK_KEEP_V)
	player.global_position = to
	player.velocity = dir * keep
	var move := to - from
	_face_after(to, move if _flat(move).length() > 0.3 else dir)
	player.set("_blink_cd", IDS.BLINK_CD)
	var how := _cam_jump(from, to)
	_pose()
	# 画面：出发点到落点一道细电 + 余辉线，落点一口横向光斑和几粒火花
	var c1 := to + UP_C
	var root: Variant = kit.fx_root()
	if move.length() > 0.3:
		kit.vfx("bolt", [root, c0, c1, aw_on, {"width": 0.035, "life": 0.22, "flashes": 1, "forks": 1}])
		kit.vfx("afterglow", [root, c0, c1, aw_on, 0.3])
		kit.vfx("sparks", [root, c1, dir, 6, aw_on, {"speed": 9.0, "life": 0.45}])
	kit.vfx("flare", [c1, 0.6, aw_on, 0.1])
	kit.post("streak", [c1, 0.3, aw_on, 0.1])
	_sound()
	kit.fx_send(IDS.FX_BLINK, from, move, IDS.roll(IDS.BLINK_NORMAL, int(_life() * 10.0), aw_on))
	_bump("tech" if blown else "flash")
	if move.length() < 0.05:
		_bump("stay")
	last = {"kind": "tech" if blown else "flash", "from": from, "to": to, "dist": move.length(), "shade": sid, "paid": not blown, "refund": false, "cam": how}


## 扣一次闪现（觉醒多出来的那格在 kit 里：player.dash_n 不够 1 时差额从那格扣）
func _pay() -> void:
	var short := 1.0 - float(player.dash_n)
	if short > 0.0:
		kit.set("_dash_bonus", maxf(float(kit.get("_dash_bonus")) - short, 0.0))
		player.dash_n = 0.0
	else:
		player.dash_n = float(player.dash_n) - 1.0


func _face_after(feet: Vector3, fallback: Vector3) -> void:
	var a: Variant = player.air
	var look := fallback
	var tg: Variant = a.get("target")
	if IDS.ok(tg) and tg is Node3D and _alive(tg):
		look = _aim(tg) - (feet + UP_C)
	var f := _flat(look)
	if f.length_squared() < 0.0004:
		return
	var yaw := atan2(-f.x, -f.z)
	player.face_now(yaw)
	a.face_yaw = yaw
	a.has_face = true


## 镜头跟这一下瞬移。返回怎么处理的（自检读）："lag" 软请求 / "lag2" 别的模块的 lag 正生效 / "warp" 兜底 / "" 没动
func _cam_jump(from: Vector3, to: Vector3) -> String:
	var cm: Variant = player.cam
	if cm == null:
		return ""
	var how := ""
	var ln := from.distance_to(to)
	_cam_t = IDS.BLINK_CAM_T
	_cam_back = 0
	if ln >= 0.05:
		var rq: Variant = kit.cam_req()
		var req: Variant = cm.get("req")
		var lag_live := req is Dictionary and float((req as Dictionary).get("lag", 0.0)) > 0.005
		if ln < 24.0 and rq is Dictionary and is_same(rq, _cam_rq):
			cm.warp_follow(Vector3.ZERO)
			how = "lag"
		elif ln < 24.0 and rq is Dictionary and float((rq as Dictionary).get("lag", 0.0)) > 0.005 and lag_live:
			cm.warp_follow(Vector3.ZERO)
			how = "lag2"
		else:
			cm.warp_follow(from - to)
			_cam_t = 0.0
			how = "warp"
		cm.fov_punch(IDS.BLINK_FOV)
		cm.add_trauma(IDS.BLINK_TRAUMA)
	cm.duel_hold(IDS.BLINK_DUEL_HOLD)
	return how


func cam() -> Dictionary:
	if _cam_t > 0.0:
		return _cam_rq
	if _cam_back > 0:
		return IDS.CAM_BACK
	return {}


func _pose() -> void:
	if _pose_ok < 0:
		var ps: Variant = load("res://scripts/combat_poses.gd")
		_pose_ok = 1 if ps is GDScript and (ps as GDScript).has_method("has_seq") and bool((ps as GDScript).call("has_seq", IDS.SEQ_BLINK)) else 0
	if _pose_ok != 1:
		return
	var a: Variant = player.air
	if a.rig != null:
		a.rig.play(IDS.SEQ_BLINK)
		a.set("_point_t", 0.24)      # 空闲时到点自己回 f_idle；这期间出手 = 招式自己的姿势盖掉


func _sound() -> void:
	if _sfx == null:
		_sfx = load("res://scripts/sfx.gd")
	if _sfx is GDScript and (_sfx as GDScript).has_method("play"):
		(_sfx as GDScript).call("play", "warp", -11.0, 1.3)


# ================================================================ 回闪

## 现在能不能回闪（空战、没被打飞、够一次）
func _can_back() -> bool:
	if bool(player.dead) or int(player.st) != Player.St.AIR:
		return false
	var a: Variant = player.air
	return int(a.state) != int(a.A.BLOWN) and float(kit.dash_total()) >= 1.0


## 摇杆正指着哪个雷影（表里的那一项；没有 = {}）
func _back_pick() -> Dictionary:
	if _shades.is_empty():
		return {}
	var iv: Vector2 = kit.stick()
	if iv.length() < IDS.STICK_PUSH:
		return {}
	var flat: Vector3 = kit.stick_dir(true)
	var full: Vector3 = kit.stick_dir(false)
	var c: Vector3 = player.center()
	var best := {}
	var best_a := deg_to_rad(IDS.BACK_CONE_DEG)
	var i := _shades.size() - 1
	while i >= 0:      # 新的先看：夹角一样取新的
		var sh: Dictionary = _shades[i]
		i -= 1
		if bool(sh["busy"]):
			continue
		var d: Vector3 = (sh["pos"] as Vector3) - c
		var ln := d.length()
		if ln < IDS.BACK_MIN or ln > IDS.BACK_RANGE:
			continue
		var dh := _flat(d)
		var ang := 0.0
		if dh.length() >= 1.0 and flat.length_squared() > 0.0001:
			ang = dh.angle_to(flat)
		elif full.length_squared() > 0.0001:
			ang = d.angle_to(full)
		else:
			continue
		if ang < best_a:
			best_a = ang
			best = sh
	return best


## 发动回闪。雷影那个位置现在站不了人 = false（调用方退成普通雷闪）
func _back_go(sh: Dictionary, in_hurt: bool) -> bool:
	var a: Variant = player.air
	var dest: Vector3 = sh["feet"]
	dest.y = maxf(dest.y, float(kit.floor_y(dest)) + IDS.BLINK_FLOOR_PAD)
	if not bool(a._legal(dest, dest + BODY)):
		return false
	var aw_on := _aw()
	_pay()
	var refunded := false
	if not in_hurt and _refund_cd <= 0.0:
		player.dash_n = minf(float(player.dash_n) + IDS.BACK_REFUND, Player.DASH_MAX)
		_refund_cd = IDS.BACK_REFUND_GAP
		refunded = true
		_bump("refund")
	player.caster.cancel()
	a.on_blink()
	player.velocity = Vector3.ZERO
	player.set("_blink_cd", IDS.BACK_CD)
	sh["busy"] = true
	var node: Variant = _node(sh)
	IDS.call_on(node, "flash", [IDS.BACK_LEAD + 0.06])
	var c: Vector3 = player.center()
	_face_after(player.global_position, (sh["pos"] as Vector3) - c)
	kit.vfx("flare", [c, 0.4, aw_on, 0.08])
	kit.fx_send(IDS.FX_SHADE_USE, sh["feet"], c - (sh["pos"] as Vector3), IDS.roll(IDS.SHADE_MARK, 0, aw_on))
	_back = {"id": int(sh["id"]), "to": dest, "t": IDS.BACK_LEAD, "f0": Engine.get_process_frames()}
	_bump("back")
	last = {"kind": "back", "from": player.global_position, "to": dest, "dist": (dest - (player.global_position as Vector3)).length(), "shade": int(sh["id"]),
		"paid": true, "refund": refunded, "cam": ""}
	return true


func _tick_back(rdt: float) -> void:
	if _back.is_empty():
		return
	if bool(player.dead) or int(player.st) != Player.St.AIR:
		_back_drop()
		return
	if Engine.get_process_frames() == int(_back["f0"]):
		return      # 按下的这一帧不算进预亮
	_back["t"] = float(_back["t"]) - rdt
	if float(_back["t"]) > 0.0:
		return
	var dest: Vector3 = _back["to"]
	var sid := int(_back["id"])
	_back = {}
	var aw_on := _aw()
	var from: Vector3 = player.global_position
	var c0: Vector3 = player.center()
	player.global_position = dest
	player.velocity = Vector3.ZERO
	var move := dest - from
	_face_after(dest, -move)
	last["cam"] = _cam_jump(from, dest)
	_pose()
	_take(sid, false)      # 雷影消耗掉；不留新的
	var c1 := dest + UP_C
	var root: Variant = kit.fx_root()
	kit.vfx("bolt", [root, c0, c1, aw_on, {"width": 0.04, "life": 0.24, "flashes": 2, "forks": 1}])
	kit.vfx("afterglow", [root, c0, c1, aw_on, 0.3])
	kit.vfx("flare", [c1, 0.7, aw_on, 0.1])
	kit.vfx("sparks", [root, c1, -move, 6, aw_on, {"speed": 9.0, "life": 0.45}])
	kit.post("streak", [c1, 0.3, aw_on, 0.1])
	_sound()
	kit.fx_send(IDS.FX_BLINK, from, move, IDS.roll(IDS.BLINK_BACK, 0, aw_on))


func _back_drop() -> void:
	if _back.is_empty():
		return
	var sh := _find(int(_back["id"]))
	if not sh.is_empty():
		sh["busy"] = false
	_back = {}


func drive(_dt: float, _want: Vector3) -> Variant:
	if not _back.is_empty():
		return Vector3.ZERO      # 预亮这 0.1 秒站定
	return null


func locked_attack() -> bool:
	return not _back.is_empty()


func locked_blink() -> bool:
	return not _back.is_empty()


func btn_text(id: String) -> String:
	return IDS.BTN_BACK if id == "dash" and _mark_id != 0 else ""


# ================================================================ 雷影表

## 场上的雷影：[{pos 身体中心, feet 脚底, yaw, ref 画面节点或 null, left 剩几秒, id, busy 正被用着}]
func list() -> Array:
	var out: Array = []
	for sh: Dictionary in _shades:
		out.append({"pos": sh["pos"], "feet": sh["feet"], "yaw": sh["yaw"], "ref": _node(sh), "left": maxf(float(sh["left"]), 0.0), "id": sh["id"], "busy": sh["busy"]})
	return out


func count() -> int:
	return _shades.size()


## 留一个雷影（pos = 脚底坐标，缺省人现在的位置；yaw 缺省人现在的朝向）。返回 id（0 = 没留成）
func drop_shade(pos: Variant = null, yaw: Variant = null) -> int:
	if player == null or kit == null:
		return 0
	var feet: Vector3 = pos if pos is Vector3 else player.global_position
	var y := float(yaw) if (yaw is float or yaw is int) else float(player.get("_facing"))
	return _add(feet, y, true)


func leave_shade(at: Variant = null) -> int:
	return drop_shade(at, null)


## 收掉一个雷影（终结连锁引爆 / 别的联动点名用）。quiet = 不发消散的包
func pop(id: int, quiet := false) -> bool:
	for i in _shades.size():
		if int((_shades[i] as Dictionary)["id"]) == id:
			_remove_at(i, not quiet)
			return true
	return false


## center 周围 radius 米内的雷影被命中扫到：提前消散。返回扫掉几个
func stomp(center: Vector3, radius: float) -> int:
	var n := 0
	var i := 0
	while i < _shades.size():
		var sh: Dictionary = _shades[i]
		if not bool(sh["busy"]) and ((sh["pos"] as Vector3).distance_to(center) <= radius or (sh["feet"] as Vector3).distance_to(center) <= radius):
			_remove_at(i, true)
			_bump("stomp")
			n += 1
		else:
			i += 1
	return n


## 受击钩子：只顺手把自己身边的雷影算作「被这一下扫到」，不改这次受击
func hurt(_src: Variant, _info: Dictionary) -> Variant:
	if not _shades.is_empty():
		stomp(player.center(), IDS.SHADE_HURT_R)
	return null


func _add(feet: Vector3, yaw: float, send: bool) -> int:
	var aw_on := _aw()
	var cap: int = IDS.SHADE_MAX_AW if aw_on else IDS.SHADE_MAX
	while _shades.size() >= cap:
		if not _squeeze():
			break
	var life := _life()
	var node: Variant = _make_node(feet, yaw, aw_on, life)
	var id := _next
	_next += 1
	_shades.append({"id": id, "feet": feet, "pos": feet + UP_C, "yaw": yaw, "left": life, "life": life, "busy": false, "node": _wr(node)})
	_bump("shade")
	if send:
		kit.fx_send(IDS.FX_BLINK, feet, Vector3.ZERO, IDS.roll(IDS.BLINK_NORMAL, int(life * 10.0), aw_on))
	return id


## 挤掉最老的那个没在用的雷影。都在用 = false
func _squeeze() -> bool:
	for i in _shades.size():
		if not bool((_shades[i] as Dictionary)["busy"]):
			_remove_at(i, true)
			_bump("squeeze")
			return true
	return false


func _remove_at(i: int, send: bool) -> void:
	var sh: Dictionary = _shades[i]
	_shades.remove_at(i)
	if int(sh["id"]) == _mark_id:
		_mark_id = 0
	IDS.call_on(_node(sh), "fade")
	if send:
		kit.fx_send(IDS.FX_SHADE_USE, sh["feet"], Vector3.ZERO, IDS.roll(IDS.SHADE_FADE, 0, _aw()))


## 按 id 拿走一个（回闪消耗 / 影矛出手）。keep_node = 画面节点先不散（影矛出手时节点射完自己散）
func _take(id: int, keep_node: bool) -> Dictionary:
	for i in _shades.size():
		var sh: Dictionary = _shades[i]
		if int(sh["id"]) == id:
			_shades.remove_at(i)
			if id == _mark_id:
				_mark_id = 0
			if not keep_node:
				IDS.call_on(_node(sh), "fade")
			return sh
	return {}


func _find(id: int) -> Dictionary:
	for sh: Dictionary in _shades:
		if int(sh["id"]) == id:
			return sh
	return {}


func _node(sh: Dictionary) -> Variant:
	return _ref(sh.get("node"))


func _node_of(id: int) -> Variant:
	if id == 0:
		return null
	var sh := _find(id)
	return _node(sh) if not sh.is_empty() else null


func _life() -> float:
	return IDS.SHADE_LIFE_AW if _aw() else IDS.SHADE_LIFE


func _real_on(e: Variant, sh: Dictionary) -> bool:
	if not IDS.ok(e) or not (e is Node3D):
		return false
	var r: float = IDS.SHADE_STOMP_R
	return ((e as Node3D).global_position as Vector3).distance_to(sh["feet"]) <= r or _aim(e).distance_to(sh["pos"]) <= r


## 画面节点自己的寿命顶住（终结冻结期间）：有 hold(on) 就调，没有就把它的 _life 垫到 2 秒以上
func _keep_node(n: Variant) -> void:
	if n == null:
		return
	if (n as Object).has_method("hold"):
		(n as Object).call("hold", true)
		return
	var lv: Variant = (n as Object).get("_life")
	if lv is float and float(lv) < 2.0:
		(n as Object).set("_life", 2.0)


# ================================================================ 画面节点 / 预烘

func _make_node(feet: Vector3, yaw: float, aw_on: bool, life: float) -> Variant:
	var gs: GDScript = kit.node_script("shade")
	if gs == null or not gs.has_method("make"):
		return null
	var t0 := Time.get_ticks_usec()
	var src: Variant = player.get("visual")
	var live := true
	var mv: Variant = player.get("_morph")
	var morphed := (mv is float or mv is int) and float(mv) > 0.3      # 化光中：交真人过去，lz_shade 自己改立光柱
	if _use_tpl() and not morphed:
		var tp: Variant = _tpl_next()
		if tp != null:
			live = false
		elif _tpl_data.is_empty():
			var r := _bake_pose()      # 模板还没备好（登场招被打断 / 模型当时藏着）：当场烘一张存下，后面的就不用再烘
			if not (r[0] as Array).is_empty():
				_tpl_data.append(r[0])
				_tpl_nodes.append(null)
				tp = _tpl_next()
		if tp != null:
			src = tp
	var node: Variant = gs.call("make", src if IDS.ok(src) else null, Transform3D(Basis(Vector3.UP, yaw), feet), aw_on, life + IDS.SHADE_VIS_PAD)
	make_ms.append([float(Time.get_ticks_usec() - t0) / 1000.0, live])
	if make_ms.size() > LOG_MAX:
		make_ms.remove_at(0)
	return node if IDS.ok(node) else null


## -1 自动（登场招里量到的单次烘 > SHADE_BAKE_MS 才用模板）/ 0 永远现烘（模板丢掉）/ 1 永远用模板
func set_prebake(mode: int) -> void:
	_tpl_mode = clampi(mode, -1, 1)
	if _tpl_mode == 0:
		_tpl_drop()


## 读数：probe_ms 第一张烘了多少毫秒（-1 没量到）· probe_n 几块网格 · tpl_on 现在用不用模板 · tpl_n 备了几张 · make_ms 每次立雷影整个过程的毫秒数 [毫秒, 是不是现烘]
func bake_info() -> Dictionary:
	return {"probe_ms": probe_ms, "probe_n": probe_n, "tpl_on": _use_tpl(), "tpl_n": _tpl_data.size(), "mode": _tpl_mode, "make_ms": make_ms.duplicate()}


func _use_tpl() -> bool:
	if _tpl_mode >= 0:
		return _tpl_mode == 1
	return probe_ms > IDS.SHADE_BAKE_MS


func _tpl_drop() -> void:
	for wr: Variant in _tpl_nodes:
		var n: Variant = _ref(wr)
		if n != null:
			(n as Node).queue_free()
	_tpl_nodes.clear()
	_tpl_data.clear()
	_tpl_i = 0


## 模型根换了（换了英雄 / 重建了模型）：照旧模型烘的模板作废
func _tpl_check() -> void:
	var sv: Variant = player.get("visual") if player != null else null
	var id := (sv as Object).get_instance_id() if IDS.ok(sv) else 0
	if id != _tpl_src:
		_tpl_drop()
		_tpl_src = id


## 轮着拿下一张模板的节点（节点挂在 kit.fx_root() 下，传承结束跟着释放；没了就照存着的网格再搭一个，不用重烘）。没有模板 = null
func _tpl_next() -> Variant:
	if _tpl_data.is_empty():
		return null
	_tpl_i = (_tpl_i + 1) % _tpl_data.size()
	var n: Variant = _ref(_tpl_nodes[_tpl_i])
	if n == null:
		n = _tpl_build(_tpl_data[_tpl_i])
		_tpl_nodes[_tpl_i] = _wr(n)
	return n


## 模板节点 = 一组不上渲染层、不带蒙皮的静态网格（lz_shade.make 拿它当 src：看到没有蒙皮就不再烘，直接用）
func _tpl_build(parts: Array) -> Variant:
	var root: Variant = kit.fx_root()
	if not IDS.ok(root) or not (root is Node) or root == Vfx.root:
		return null
	var tpl := Node3D.new()
	tpl.name = "ShadeTpl"
	(root as Node).add_child(tpl)
	for it: Array in parts:
		var c := MeshInstance3D.new()
		c.mesh = it[0]
		c.layers = 0
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tpl.add_child(c)
		c.transform = it[1]
	return tpl


## 登场招里：到点烘一张（第一张顺带量耗时；不用预烘就到此为止），要预烘的话按 SHADE_TPL_AT 的时刻接着烘，直到 SHADE_TPL_N 张
func _probe() -> void:
	if _tpl_mode == 0 or _tpl_data.size() >= IDS.SHADE_TPL_N:
		return
	if probe_ms >= 0.0 and not _use_tpl():
		return      # 以前量过、不用预烘
	var r := _bake_pose()
	if (r[0] as Array).is_empty():
		_probe_try += 1
		if _probe_try < 5:
			kit.after(0.3, Callable(self, "_probe"), true)
		return
	if probe_ms < 0.0:
		probe_ms = float(r[1])
		probe_n = int(r[2])
	if not _use_tpl():
		return
	_tpl_data.append(r[0])
	_tpl_nodes.append(null)
	_probe_i += 1
	if _tpl_data.size() < IDS.SHADE_TPL_N:
		var at: Array = IDS.SHADE_TPL_AT
		var gap := float(at[mini(_probe_i, at.size() - 1)]) - float(at[mini(_probe_i - 1, at.size() - 1)])
		kit.after(maxf(gap, 0.2), Callable(self, "_probe"), true)


## 把人现在的姿势烘下来。返回 [[[网格, 相对模型根的变换], ...], 烘网格用了多少毫秒, 几块网格]（烘不了 = 第一项空）。
## 挑网格的规矩同 lz_shade._copy（跳过神识影子 / 传承自己挂的零件 / 藏着的），身体被压扁时只留转动
func _bake_pose() -> Array:
	var none := [[], 0.0, 0]
	var sv: Variant = player.get("visual")
	if not IDS.ok(sv) or not (sv is Node3D) or DisplayServer.get_name() == "headless":
		return none
	var src := sv as Node3D
	if not src.is_inside_tree() or not src.is_visible_in_tree():
		return none
	var mv: Variant = player.get("_morph")
	if (mv is float or mv is int) and float(mv) > 0.3:
		return none
	var br: Node3D = null
	var brv: Variant = player.get("body_root")
	if IDS.ok(brv) and brv is Node3D:
		br = brv
	var inv := src.global_transform.affine_inverse()
	var parts: Array = []
	var us := 0
	for nd: Node in src.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.top_level or mi.mesh.get_surface_count() == 0:
			continue
		if mi.has_meta("shenshi_ghost") or mi.has_meta("lz_part") or mi.has_meta("bd_part") or mi.has_meta("fd_part"):
			continue
		var anc: Node = mi.get_parent()
		var hid := false
		while anc != null and anc != src:
			if anc is Node3D and not (anc as Node3D).visible:
				hid = true
				break
			anc = anc.get_parent()
		if hid:
			continue
		var m: Mesh = mi.mesh
		if mi.skin != null:
			var t0 := Time.get_ticks_usec()
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			us += Time.get_ticks_usec() - t0
			if baked != null and baked.get_surface_count() > 0:
				m = baked
		var rel := inv * mi.global_transform
		if br != null and br.is_ancestor_of(mi) and not br.is_ancestor_of(src) and br != src:
			var b_rel := inv * br.global_transform
			rel = Transform3D(b_rel.basis.orthonormalized(), b_rel.origin) * (br.global_transform.affine_inverse() * mi.global_transform)
		parts.append([m, rel])
		if parts.size() >= 28:
			break
	return [parts, float(us) / 1000.0, parts.size()]


# ================================================================ 影矛

## 每个没在用的雷影朝 target（null = 朝 point）掷一道影矛，掷完消散。返回掷了几道
func volley(target: Variant, point: Vector3) -> int:
	if _shades.is_empty():
		return 0
	var has_t := IDS.ok(target) and target is Node3D and _alive(target)
	if not has_t and not point.is_finite():
		return 0
	var tw: WeakRef = weakref(target) if has_t else null
	var aw_on := _aw()
	var n := 0
	for sh: Dictionary in _shades:
		if bool(sh["busy"]):
			continue
		sh["busy"] = true
		var to: Vector3 = _aim(target) if has_t else point
		var node: Variant = _node(sh)
		IDS.call_on(node, "flash", [0.1])
		IDS.call_on(node, "cast", [to, Callable(), IDS.VOLLEY_GATHER, false])
		kit.fx_send(IDS.FX_SHADE_USE, sh["feet"], to - (sh["pos"] as Vector3), IDS.roll(IDS.SHADE_CAST, 0, aw_on))
		_vol.append({"t": 0.0, "f0": Engine.get_process_frames(), "sid": int(sh["id"]), "tw": tw, "had": has_t, "point": to, "shot": false, "lost": false,
			"from": sh["pos"], "lock": to, "dest": to, "node": null, "snode": _wr(node)})
		n += 1
	if n > 0:
		stat["volley"] = int(stat.get("volley", 0)) + n
	return n


func _tick_volley(rdt: float) -> void:
	var i := 0
	while i < _vol.size():
		var v: Dictionary = _vol[i]
		if Engine.get_process_frames() != int(v["f0"]):
			v["t"] = float(v["t"]) + rdt
		var tg: Variant = _ref(v.get("tw"))
		if tg != null and not _alive(tg):
			tg = null
		if not bool(v["shot"]) and float(v["t"]) >= IDS.VOLLEY_GATHER:
			_vol_shoot(v, tg)
		elif bool(v["shot"]) and not bool(v["lost"]) and bool(v["had"]):
			if tg == null:
				v["lost"] = true
			else:
				var ap := _aim(tg)
				if ap.distance_to(v["lock"]) <= IDS.VOLLEY_TRACK:
					v["dest"] = ap
					IDS.call_on(_ref(v.get("node")), "retarget", [ap])
				else:
					v["lost"] = true      # 闪 / 疾行躲开了：矛照锁定的地方飞
		if float(v["t"]) >= IDS.VOLLEY_T:
			_vol.remove_at(i)
			_vol_land(v, tg)
		else:
			i += 1


## 出手：锁落点、放一把画面矛、雷影出表（画面节点射完自己散）
func _vol_shoot(v: Dictionary, tg: Variant) -> void:
	v["shot"] = true
	var aw_on := _aw()
	var sn: Variant = _ref(v.get("snode"))
	var from: Vector3 = v["from"]
	var hp: Variant = IDS.call_on(sn, "hand_pos")
	if hp is Vector3 and (hp as Vector3).is_finite():
		from = hp
	var lock: Vector3 = v["point"]
	if bool(v["had"]):
		if tg != null:
			lock = _aim(tg)
		else:
			v["lost"] = true
	v["from"] = from
	v["lock"] = lock
	v["dest"] = lock
	var fly_t := maxf(IDS.VOLLEY_T - float(v["t"]), 0.08)
	var speed := maxf(from.distance_to(lock) / fly_t, 8.0)
	var root: Variant = kit.fx_root()
	var gs: GDScript = kit.node_script("spear")
	if gs != null and gs.has_method("make") and IDS.ok(root):
		var sp: Variant = gs.call("make", root, IDS.VOLLEY_SPEAR, aw_on)
		if IDS.ok(sp):
			IDS.call_on(sp, "fly", [from, lock, speed, Callable(), {"ring_gap": 0.0, "keep": 0.35, "max": fly_t + 0.8}])
			v["node"] = _wr(sp)
	kit.fx_send(IDS.FX_THROW, from, lock - from, IDS.roll(IDS.THROW_SHADE, int(speed * 0.5), aw_on))
	_take(int(v["sid"]), true)
	var wr: WeakRef = _wr(sn)
	if wr != null:
		kit.after(0.6, func() -> void: IDS.call_on(wr.get_ref(), "fade"), true)      # 保险：节点没按时自己散


## 落定：有实心挡着 / 目标躲开了 = 打空
func _vol_land(v: Dictionary, tg: Variant) -> void:
	var aw_on := _aw()
	var from: Vector3 = v["from"]
	var dest: Vector3 = v["dest"]
	var dv := dest - from
	var dir := dv.normalized() if dv.length_squared() > 0.0001 else Vector3.FORWARD
	var res := -1
	var real := false
	var wall: Vector3 = player.solid_hit(from, dest, 0.5, 0.0, 0.6)
	var blocked := wall.is_finite()
	if blocked:
		dest = wall
	else:
		var who: Variant = null
		if bool(v["had"]):
			if tg != null and not bool(v["lost"]):
				who = tg
		else:
			var near: Array = kit.area_targets(dest, IDS.VOLLEY_R)
			if not near.is_empty():
				who = near[0]
		if who != null:
			real = bool(kit.is_real(who))
			var info: Dictionary = (IDS.HIT["volley_real"] if real else IDS.HIT["volley"]).duplicate()
			info["dir"] = dir
			info["contact"] = dest
			res = int(kit.hit(who, info))
	var sp: Variant = _ref(v.get("node"))
	IDS.call_on(sp, "retarget", [dest])
	IDS.call_on(sp, "pop")
	kit.vfx("impact", [kit.fx_root(), dest, -dir, 0.5 if res >= 0 else 0.35, aw_on, {"post": false, "smoke": false}])
	_bump("vol_hit" if res >= 0 else "vol_miss")
	vlog.append({"t": float(v["t"]), "res": res, "real": real, "lost": bool(v["lost"]), "blocked": blocked, "had": bool(v["had"]), "sid": int(v["sid"])})
	if vlog.size() > LOG_MAX:
		vlog.remove_at(0)


# ================================================================ 小工具

func _aw() -> bool:
	return bool(kit.aw())


func _bump(k: String) -> void:
	stat[k] = int(stat.get(k, 0)) + 1


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _wr(o: Variant) -> WeakRef:
	return weakref(o) if IDS.ok(o) else null


static func _ref(wr: Variant) -> Variant:
	if not (wr is WeakRef):
		return null
	var o: Variant = (wr as WeakRef).get_ref()
	return o if IDS.ok(o) else null


## 敌人的瞄准点（同 Proj.aim_of：木桩 aim_point()，别的 center()）
static func _aim(e: Variant) -> Vector3:
	if not IDS.ok(e) or not (e is Node3D):
		return Vector3.ZERO
	var o := e as Node3D
	if o.has_method("aim_point"):
		return o.call("aim_point")
	if o.has_method("center"):
		return o.call("center")
	return o.global_position + UP_C


static func _alive(e: Variant) -> bool:
	if not IDS.ok(e):
		return false
	if e is EnemyDummy:
		return (e as EnemyDummy).alive
	return (e as Object).has_method("is_alive") and bool((e as Object).call("is_alive"))


# ================================================================ 联机画面（远端；static）

static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if off != IDS.FX_BLINK and off != IDS.FX_SHADE_USE and off != IDS.FX_THROW:
		return false
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	var val := int(r["val"])
	var aw_on := bool(r["aw"])
	if off == IDS.FX_THROW and sub != IDS.THROW_SHADE:
		return false      # 别的掷矛：留给 lz_m1 / lz_skills / kit
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return true
	match off:
		IDS.FX_BLINK:
			_r_blink(pos, dir, sub, val, aw_on)
		IDS.FX_SHADE_USE:
			_r_use(pos, dir, sub, aw_on)
		IDS.FX_THROW:
			_r_throw(pos, dir, val, aw_on)
	return true


static func _r_blink(pos: Vector3, dir: Vector3, sub: int, val: int, aw_on: bool) -> void:
	var c0 := pos + UP_C
	var c1 := pos + dir + UP_C
	var far := dir.length() > 0.5
	match sub:
		IDS.BLINK_NORMAL, IDS.BLINK_DODGE_IN:
			_r_shade(pos, dir, aw_on, float(val) * 0.1)
			if sub == IDS.BLINK_NORMAL and far:
				IDS.soft("vfx", "bolt", [Vfx.root, c0, c1, aw_on, {"width": 0.035, "life": 0.22, "flashes": 1, "forks": 1}])
				IDS.soft("vfx", "afterglow", [Vfx.root, c0, c1, aw_on, 0.3])
				IDS.soft("vfx", "flare", [c1, 0.5, aw_on, 0.1])
			else:
				IDS.soft("vfx", "flare", [c0, 0.4, aw_on, 0.1])
		IDS.BLINK_BACK:
			var old := _r_near(pos + dir)
			if old != null:
				IDS.call_on(old, "fade")
			if far:
				IDS.soft("vfx", "bolt", [Vfx.root, c0, c1, aw_on, {"width": 0.04, "life": 0.24, "flashes": 2, "forks": 1}])
				IDS.soft("vfx", "afterglow", [Vfx.root, c0, c1, aw_on, 0.3])
			IDS.soft("vfx", "flare", [c1, 0.6, aw_on, 0.1])
		_:
			IDS.soft("vfx", "flare", [c0, 0.35, aw_on, 0.08])


## 远端立一个雷影：照发包那个人的木偶现在的姿势拍（找不到木偶 = 光柱），自己带寿命
static func _r_shade(pos: Vector3, dir: Vector3, aw_on: bool, life: float) -> void:
	var tree := Vfx.root.get_tree()
	# 同一片地方堆太多（包乱了）：先收最老的
	var mine: Array = []
	for n: Node in tree.get_nodes_in_group(RSHADE_GROUP):
		if n is Node3D and not n.is_queued_for_deletion() and (n as Node3D).global_position.distance_to(pos) <= 40.0:
			mine.append(n)
	while mine.size() >= REMOTE_SHADE_CAP:
		IDS.call_on(mine.pop_front(), "fade")
	var src: Node3D = null
	var best := REMOTE_OWNER_R
	for n: Node in tree.get_nodes_in_group("remote_players"):
		if n is Node3D and not n.is_queued_for_deletion():
			var d := (n as Node3D).global_position.distance_to(pos)
			if d <= best:
				var v: Variant = n.get("visual")
				if not (v is Node3D and is_instance_valid(v)):
					v = n.get("hero")
				if v is Node3D and is_instance_valid(v):
					best = d
					src = v
	var yaw := atan2(-dir.x, -dir.z) if Vector2(dir.x, dir.z).length() > 0.3 else 0.0
	if src != null and src.is_inside_tree():
		yaw = src.global_transform.basis.get_euler().y
	var cap: float = IDS.REMOTE_SHADE_LIFE_AW if aw_on else IDS.REMOTE_SHADE_LIFE
	var node: Variant = IDS.soft("shade", "make", [src, Transform3D(Basis(Vector3.UP, yaw), pos), aw_on, clampf(life, 0.6, cap)])
	if IDS.ok(node) and node is Node:
		(node as Node).add_to_group(RSHADE_GROUP)
		(node as Node).add_to_group(IDS.REMOTE_GROUP)


static func _r_near(pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := REMOTE_NEAR
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(RSHADE_GROUP):
		if n is Node3D and not n.is_queued_for_deletion():
			var d := (n as Node3D).global_position.distance_to(pos)
			if d <= bd:
				bd = d
				best = n
	return best


static func _r_use(pos: Vector3, dir: Vector3, sub: int, aw_on: bool) -> void:
	var n := _r_near(pos)
	match sub:
		IDS.SHADE_CAST:
			if n != null:
				IDS.call_on(n, "flash", [0.1])
				IDS.call_on(n, "cast", [pos + UP_C + dir, Callable(), IDS.VOLLEY_GATHER, false])
			else:
				IDS.soft("vfx", "flare", [pos + UP_C, 0.4, aw_on, 0.1])
		IDS.SHADE_MARK:
			IDS.call_on(n, "flash", [IDS.BACK_LEAD + 0.06])
		_:
			IDS.call_on(n, "fade")


static func _r_throw(pos: Vector3, dir: Vector3, val: int, aw_on: bool) -> void:
	var ln := dir.length()
	if ln < 0.2:
		return
	var speed := maxf(float(val) * 2.0, 16.0)
	var sp: Variant = IDS.soft("spear", "make", [Vfx.root, IDS.VOLLEY_SPEAR, aw_on])
	if IDS.ok(sp) and sp is Node3D and (sp as Node3D).has_method("fly"):
		var n := sp as Node3D
		n.add_to_group(IDS.REMOTE_GROUP)
		n.call("fly", pos, pos + dir, speed, Callable(), {"ring_gap": 0.0, "keep": 0.05, "max": ln / speed + 0.4})
		var tw := n.create_tween()
		tw.tween_interval(ln / speed + 1.2)
		tw.tween_callback(n.queue_free)
	else:
		IDS.soft("vfx", "afterglow", [Vfx.root, pos, pos + dir, aw_on, 0.3])


static func warm_nodes() -> Array:
	return []      # 雷影 / 影矛的着色器由 lz_shade / lz_spear 自己的 warm_nodes 预热
