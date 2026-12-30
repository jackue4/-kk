extends Node
## 超能飞行 · 手感（2026-12-14 FL-01）。Player 的飞行状态（St.FLY）每帧交给这里算速度；设计 _tasks/flight/DESIGN.md。
## 用户原话：「不应该再是遁光飞行，而是模拟超人飞行的效果……飞行的手感也要更加真实……达到一定段位飞行时会撞破关卡中的房子……
## 飞行的时候需要消耗蓝条」。
##
## 手感（数字都在 fl_tune.gd）：
##   · 有惯性：推着方向慢慢加到巡航速度（先猛后缓），松手不是立刻停，滑一段才收到悬停；往后拉 = 空中急刹
##   · 快了以后拐弯要画弧线（越快拐得越慢），急拐掉速，身体往弯里侧倾；慢速（悬停档）还是指哪飞哪，前后左右都能平移
##   · 长按「闪」= 加力：再往上推到加力极速，烧得最旺，也最费蓝；往下俯冲更快，垂直爬升推力打折
##   · 撞墙：没到能撞穿的段位 / 速度不够 → 撞停、震一下、停一拍；够了 → 撞出一个洞接着飞（scripts/breakable/bk.gd）
##   · 耗蓝：起飞 / 悬停 / 巡航 / 加力 / 撞楼各有各的价；蓝空了脱力掉下去
## 画面：heat（0 ~ 1）给 fl_fx.gd 画燃烧，tilt / bank 给 Player 摆飞行姿势（pose）。
## 故意不写 class_name：用 preload 引用。

const T := preload("res://scripts/flight/fl_tune.gd")
const Bk := preload("res://scripts/breakable/bk.gd")
const FlFx := preload("res://scripts/flight/fl_fx.gd")
const FlImp := preload("res://scripts/flight/fl_impact.gd")
const Sfx := preload("res://scripts/sfx.gd")

var player: Player
var heat := 0.0            # 燃烧程度 0 ~ 1（fl_fx.gd 照它画；Player 拿它定镜头变焦 / 贴地犁地）
var bank := 0.0            # 侧倾（弧度，正 = 往左倾）
var pose_k := 0.0          # 飞行姿势的程度 0 站姿 ~ 1 超人式
var burn := false          # 加力中
var fx: Node3D             # fl_fx.gd
var imp: FlImp             # fl_impact.gd：起飞蹬地 / 落地砸地的手感（2026-12-14 FL-02）
## 自检看
var stat := {"booms": 0, "rams": 0, "crashes": 0, "stalls": 0, "spent": 0.0, "top": 0.0, "dashes": 0, "kicks": 0}
var _dash_d := 0.0             # 闪现突进：离上一道速度线冲了多远
var _air_dash := 0.0           # 空战里长按「闪」的自由冲刺还在冲（air_dash 每帧续上，停了 0.15 秒归零）
var _air_dash_dir := Vector3.FORWARD

var _spd := 0.0
var _dir := Vector3.FORWARD
var _burn_was := false
var _kick_cd := 0.0
var _fx_dir := Vector3.FORWARD     # 身前的光朝哪边（visual_tick 定；没人给方向的那几帧保持上一次的）
var _v_out := Vector3.ZERO     # 上一帧算完交出去的速度（下一帧和主角身上的对一下，看有没有被别人改过 / 被墙挡住）
var _frame := -10
var _hold := 0.0               # 起飞冲出去后这么久内不给方向也不掉速
var _stun := 0.0               # 撞墙后推不动的时间
var _ram_t := 0.0              # 刚撞穿过东西：这么久内被挡住不算撞墙（洞可能晚一两帧才开出来）
var _ram_pos := Vector3.INF
var _hard_t := 0.0             # 刚探到前面是撞不动的（太硬 / 关卡里不让拆的楼）：撞停时的提示换一句
var _ignited := false
var _blazing := false
var _warned := false
var _yaw := 0.0
var _yaw_rate := 0.0
var _boom_t := INF
var _boom_k := 0.0
var _tilt := 0.0
var _say_t := 0.0
var _line_k := 0.0             # 飞行描边的程度（VoxelHero.set_fly_outline）


func _ready() -> void:
	name = "Flight"
	fx = FlFx.new()
	add_child(fx)
	imp = FlImp.new()
	imp.name = "Impact"
	imp.ctl = self
	add_child(imp)


## 现在按哪个段位算燃烧 / 撞击
func tier_idx() -> int:
	return player.realm_idx


func speed() -> float:
	return _spd


## 这一刻飞行撞不撞得穿建筑（段位够、速度也够）
func ram_ready() -> bool:
	return T.can_ram(tier_idx()) and _spd >= maxf(T.RAM_SPD_MIN, float(player.realm["speed"]) * T.RAM_SPD_K)


# ---------- 起飞 / 落下 ----------

## 能不能起飞（蓝够不够）；不够时提示一句
func can_takeoff() -> bool:
	if player.mp >= player.mp_max() * T.MP_NEED:
		return true
	say("能量不足，飞不起来")
	Sfx.play("ui_deny", -9.0)
	return false


func pay_takeoff() -> void:
	_spend(T.MP_TAKEOFF)
	_warned = false
	player.caster.hold_regen()      # 起飞上升那半秒也不回蓝（不然扣的这点当场就回满了）


## ---- 起飞蹬地 / 落地砸地：Player 的状态机经这几个转给 fl_impact.gd ----
func takeoff_begin() -> void:
	imp.takeoff_begin()


func takeoff_tick(dt: float) -> void:
	imp.takeoff_tick(dt)


func dive_begin() -> void:
	imp.dive_begin()


func slam(impact: float) -> void:
	pose_k = 0.0      # 头朝下的俯冲姿势当帧收掉：顿帧那几帧定格的是三点落地，不是脸着地
	_tilt = 0.0
	imp.slam(impact)


## 从飞行里松手掉下去（低空按落 / 蓝耗尽）
func drop() -> void:
	imp.drop()


## 身子压扁（正）/ 拉长（负）的程度；base = Player 自己算的砸地蹲伏
func squash(base: float) -> float:
	return imp.squash(base)


## 起飞中能不能闪现：下蹲蓄力那一小段不行（还没蹬出去），冲上去那段可以（直接转入飞行）
func takeoff_can_blink() -> bool:
	return imp.ph != FlImp.Ph.CROUCH


## 闪现（FL-03，Player.blink 调；哪个段位、地面空中都是这一套，老的「化光剑 / 留残影」删了）：人形音爆突进 ——
## 身后一圈破空环 + 几道放射线；空中身前的气浪 / 火顶起来（visual_tick 里保持到冲完）。ground = 地面闪避（3 米的侧身滑步）：小一号、不烧、镜头几乎不动
func dash_burst(dir: Vector3, ground := false) -> void:
	var p := player
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	stat["dashes"] = int(stat["dashes"]) + 1
	_dash_d = 0.0
	if ground:
		var gc := Color(0.92, 0.97, 1.0)
		Vfx.launch_ring(p.center() - d * 0.3, d, gc, 0.3)
		Vfx._burst_lines(p.center(), 3 if Vfx.lite else 4, gc, 0.4, 0.04, 1.1, 0.14)
		p.cam.fov_punch(3.5)
		p.cam.add_trauma(0.06)
		return
	var fxk := clampf(float(p.realm["fx"]), 0.3, 1.0)
	var cap := float(T.tier(tier_idx())["heat"])
	var col := _flame_col() if cap >= T.IGNITE else Color(0.92, 0.97, 1.0)
	heat = maxf(heat, minf(cap, T.DASH_HEAT))
	if heat >= T.IGNITE:
		_ignited = true      # 这一下自己有破空环：别再叠一次「点燃」的音爆（每闪一下镜头都震一回）
	Vfx.launch_ring(p.center() - d * 0.4, d, col, 0.5 + 0.5 * fxk)
	Vfx._burst_lines(p.center(), 4 if Vfx.lite else 6, Color.WHITE.lerp(col, 0.3), 0.5, 0.05, 1.6, 0.16)
	p.cam.fov_punch(4.0 + 6.0 * fxk)
	p.cam.add_trauma(0.08 + 0.1 * fxk)
	Sfx.play("dodge", -6.0, 1.15)
	Sfx.play("swing", -9.0, 0.6)


## 空战里长按「闪」的自由冲刺（air_melee._tick_dash 每帧调，v = 这一帧的速度）：身前顶着气浪 / 火（visual_tick），沿途甩速度线
func air_dash(v: Vector3, dt: float) -> void:
	if v.length_squared() < 1.0:
		return
	_air_dash = 0.15
	_air_dash_dir = v.normalized()
	dash_trail(v.length() * dt, _air_dash_dir)


## 突进沿途（Player._dash / air_dash 每帧调，moved = 这一帧冲了多远）：每 DASH_LINE_STEP 米甩一道贴身的速度线
func dash_trail(moved: float, dir := Vector3.ZERO) -> void:
	_dash_d += moved
	if _dash_d < T.DASH_LINE_STEP * (2.0 if Vfx.lite else 1.0):
		return
	_dash_d = 0.0
	var p := player
	var d := dir if dir != Vector3.ZERO else p._dash_dir
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.BACK
	var side := d.cross(up).normalized()
	var a := randf() * TAU
	var o := (side * cos(a) + side.cross(d).normalized() * sin(a)) * randf_range(0.5, 1.1)
	Vfx._slash(p.center() + o - d * 1.5, d, Color.WHITE, randf_range(3.0, 5.0), 0.05, 0.12)


## 起飞到顶 / 空战里按飞：朝 dir 冲出去。k = 冲出去的速度占巡航速度的几成
func launch(dir: Vector3, k := T.LAUNCH_K) -> void:
	var p := player
	var base := float(p.realm["speed"])
	_dir = dir.normalized() if dir.length_squared() > 0.01 else p.cam.flat_forward()
	_spd = maxf(base * k, minf(p.velocity.length(), base))
	_hold = T.LAUNCH_HOLD
	_stun = 0.0
	_frame = Engine.get_process_frames()
	p.velocity = _dir * _spd
	_v_out = p.velocity
	var b := float(T.tier(tier_idx())["boom"])
	var fxk := float(p.realm["fx"])
	var lc := _flame_col()
	Vfx.dash_start(p.center(), _dir, lc, 0.4 + 0.6 * fxk)
	p.cam.fov_punch(2.0 + 6.0 * fxk * b)
	p.cam.add_trauma(0.05 + 0.2 * fxk * b)
	if b > 0.0:
		p.cam.kick_rush((0.2 + 0.4 * fxk) * b)
		p.cam.warp_follow(-_dir * (0.4 + 1.6 * fxk) * b)      # 人先蹿出去，镜头慢半拍再追上
	Sfx.play("dodge", -9.0 + 4.0 * fxk, 0.9)


# ---------- 每帧（St.FLY）----------

func tick(dt: float) -> void:
	var p := player
	var fr := Engine.get_process_frames()
	if fr - _frame > 1:
		# 刚进飞行状态（闪现冲完接着飞 / 别的脚本直接把状态改成了飞行）：接过现在的速度
		_adopt(p.velocity)
		_hold = 0.3
		_stun = 0.0
	elif p.velocity.distance_to(_v_out) > 0.5:
		# 上一帧交出去的速度被改过：关卡的挡墙把撞墙那个方向的分量清掉了 / 别的东西推了一把
		var was := _spd
		if _ram_t > 0.0:
			pass      # 刚撞穿过：洞可能晚一两帧才开出来，先顶着
		else:
			_adopt(p.velocity)
			if was >= T.CRASH_SPD and _spd < was * 0.4:
				_crash(was)
	_frame = fr
	var base := float(p.realm["speed"])
	var boost := float(p.realm["boost"])
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# 飞行方向跟随镜头：前后沿镜头视线（含俯仰），左右水平平移
	var wish := p._fly_basis() * Vector3(iv.x, 0.0, iv.y)
	var wl := minf(wish.length(), 1.0)
	_stun -= dt
	_hold -= dt
	_ram_t -= dt
	_hard_t -= dt
	var has_in := wl > 0.05 and _stun <= 0.0
	var mm := p.mp_max()
	burn = has_in and p.sprinting() and p.mp > mm * (0.0 if burn else T.MP_BURN_NEED)
	# 加力踩下去那一下：先蹿一截、镜头顶一下、腰上甩一小圈水汽（2026-12-15：原来只是推力慢慢顶上去，手上没有「踩下去了」的感觉）
	_kick_cd -= dt
	if burn and not _burn_was and _kick_cd <= 0.0 and _spd > base * 0.45:
		_kick_cd = T.BURN_KICK_CD
		_spd = minf(_spd + base * T.BURN_KICK, maxf(_spd, base * boost))
		var kf := clampf(float(p.realm["fx"]), 0.3, 1.0)
		p.cam.fov_punch(2.0 + 3.0 * kf)
		p.cam.kick_rush(0.16 + 0.2 * kf)
		Sfx.play("fly_ignite", -12.0 + 4.0 * kf, 1.1)
		stat["kicks"] = int(stat["kicks"]) + 1
		if fx != null:
			fx.call("burst", 0.38)
	_burn_was = burn
	var top := base * (boost if burn else 1.0)
	var ratio := _spd / maxf(base, 1.0)
	if has_in:
		_hold = 0.0
		var wd := wish / maxf(wish.length(), 1e-4)
		var precise := 1.0 - smoothstep(T.PRECISE, T.PRECISE * 2.0, ratio)
		if _spd < 0.5:
			_dir = wd
		elif _dir.dot(wd) < -0.5 and precise < 0.5:
			# 往反方向拉：空中急刹，先把速度刹下来再掉头
			if _spd > 12.0 and Sfx.since("fly_brake") > 900:
				Sfx.play("fly_brake", -5.0)
			_spd *= exp(-T.BRAKE * dt)
		else:
			var ang := _dir.angle_to(wd)
			if ang > 1e-3:
				var turn := lerpf(lerpf(T.TURN_SLOW, T.TURN_FAST, clampf(ratio, 0.0, 1.0)), 40.0, precise)
				_dir = _toward(_dir, wd, minf(ang, turn * dt) / ang)
				_spd *= 1.0 - clampf(ang / PI, 0.0, 1.0) * T.TURN_BLEED * (1.0 - precise) * dt
		var goal := top * wl * (1.0 + T.DIVE_GAIN * maxf(-_dir.y, 0.0))
		if _spd < goal:
			var a := 0.0
			if _spd < base:
				a = base / T.ACC_T * (0.35 + 1.3 * clampf(1.0 - _spd / maxf(minf(goal, base), 1.0), 0.0, 1.0))
			else:
				a = base * maxf(boost - 1.0, 0.1) / T.ACC_T_BURN * (0.4 + 1.2 * clampf((goal - _spd) / maxf(goal - base, 1.0), 0.0, 1.0))
			a *= maxf(_dir.dot(wd), 0.0) * (1.0 - T.CLIMB_LOSS * maxf(_dir.y, 0.0))
			_spd = minf(_spd + a * dt, goal)
		else:
			_spd = maxf(goal, _spd - base * 0.9 * dt)      # 松开加力 / 摇杆没推满：慢慢落回来
	elif _hold <= 0.0:
		_spd = maxf(_spd * exp(-T.DRAG * dt) - T.DRAG_LIN * dt, 0.0)
	p.velocity = _dir * _spd
	var ceil_h: float = p.realm["ceiling"]
	if ceil_h > 0.0:
		ceil_h += p.ground_ref
	if ceil_h > 0.0 and p.global_position.y > ceil_h - 3.0:
		# 飞行高度上限（低段位）：快到了就不再往上升；已经在上限之上（脚下突然空了）只是不许再升，不往下拽
		p.velocity.y = minf(p.velocity.y, maxf((ceil_h - p.global_position.y) * 2.0, 0.0))
	if _spd >= T.CRASH_SPD and ram_ready() and Bk.any():
		_ram(dt)
	var pre := p.velocity
	var from := p.global_position
	p.move_and_slide()
	if p.global_position.y < 0.0:
		p.global_position.y = 0.0
	var post := p.velocity
	# 物理碰撞体（独栋房子 / 平台 / 墙）挡了一下。正面撞上去时引擎不改速度（悬浮模式下太正的角度不滑），所以另外按「实际只挪了几成」认
	var real := p.global_position - from
	var blocked := p.get_slide_collision_count() > 0 and pre.length() * dt > 0.02 and real.dot(_dir) < pre.length() * dt * 0.4
	if blocked or post.distance_to(pre) > 0.5:
		var was2 := _spd
		if _ram_t > 0.0:
			pass      # 刚撞穿过：那几格的碰撞体下一帧才摘掉，先顶着
		else:
			_adopt(real / maxf(dt, 1e-4) if blocked else post)
			p.velocity = _dir * _spd
			if was2 >= T.CRASH_SPD and _spd < was2 * 0.4:
				_crash(was2)
	_v_out = p.velocity
	stat["top"] = maxf(float(stat["top"]), _spd)
	# 耗蓝：悬停 / 巡航 / 加力；飞行中不回蓝
	var rate := T.MP_HOVER
	if has_in:
		rate = T.MP_BURN if burn else lerpf(T.MP_HOVER, T.MP_CRUISE, wl)
	_spend(rate * dt)
	p.caster.hold_regen()
	if p.mp <= 0.0:
		_stall()
		return
	if not _warned and p.mp < mm * T.MP_WARN:
		_warned = true
		say("能量快耗尽了")
	# 侧倾：按拐弯的快慢往弯里倾；悬停档按左右平移倾一点
	if _spd > 1.0 and Vector2(_dir.x, _dir.z).length() > 0.2:
		var yaw := atan2(-_dir.x, -_dir.z)
		_yaw_rate = lerpf(_yaw_rate, wrapf(yaw - _yaw, -PI, PI) / maxf(dt, 1e-3), 1.0 - exp(-8.0 * dt))
		_yaw = yaw
	else:
		_yaw_rate = lerpf(_yaw_rate, 0.0, 1.0 - exp(-8.0 * dt))


func _adopt(v: Vector3) -> void:
	_spd = v.length()
	if _spd > 0.3:
		_dir = v / _spd


## 把方向 a 往 b 转一个比例 t（0 ~ 1）；两个方向几乎相反时绕竖轴转
func _toward(a: Vector3, b: Vector3, t: float) -> Vector3:
	if a.dot(b) > 0.99995:
		return b      # 几乎同向：slerp 要拿两者的叉积当转轴，叉积太短时归一化不准，引擎每帧报一条「轴没归一化」
	if a.dot(b) < -0.999:
		var ax := a.cross(Vector3.UP)
		ax = ax.normalized() if ax.length_squared() > 1e-4 else Vector3.RIGHT
		return a.rotated(ax, PI * t).normalized()
	return a.slerp(b, t).normalized()


func _spend(frac: float) -> void:
	if frac <= 0.0:
		return
	var p := player
	var use := p.mp_max() * frac
	p.mp = maxf(p.mp - use, 0.0)
	stat["spent"] = float(stat["spent"]) + use


# ---------- 撞穿 / 撞墙 / 脱力 ----------

func _ram(dt: float) -> void:
	var p := player
	var tr := T.tier(tier_idx())
	var r := float(tr["ram_r"])
	var c := p.center()
	var reach := _spd * dt + T.RAM_PROBE + 0.5
	for _i in T.RAM_MAX_STEPS:
		var hit := Bk.ram(c, c + _dir * reach, 0.5, r, float(tr["ram"]))
		if not hit.is_empty() and not bool(hit["broke"]):
			_hard_t = 0.5
		if hit.is_empty() or not bool(hit["broke"]):
			return      # 路上没有 / 太硬没撞动：照常飞过去，真撞上了由撞墙那边处理
		var pos: Vector3 = hit["pos"]
		_ram_t = 0.25
		if _ram_pos.x != INF and pos.distance_to(_ram_pos) < r * 0.6:
			return      # 还是刚才那个洞（关卡把这一炸排到了后面几帧）：不重复算
		_ram_pos = pos
		_on_ram(pos, tr)
		_open_for_cam(pos, r, float(tr["ram"]))


## 撞穿以后镜头也得跟着穿过去：镜头在人身后上方好几米（段位越高拉得越远、越高），洞只开在人这条线上的话，
## 镜头会一头钻进没碎的墙 / 屋顶里 —— 整屏一片墙色闪两三帧。所以把洞朝镜头那条线再安静地补开一截（不放表现）
func _open_for_cam(pos: Vector3, r: float, power: float) -> void:
	var c3 := player.get_viewport().get_camera_3d()
	if c3 == null:
		return
	var off := c3.global_position - player.center()
	off -= _dir * off.dot(_dir)
	var h := off.length()
	if h < r * 0.6:
		return
	var n := clampi(int(ceil(h / maxf(r * 0.9, 1.0))), 1, 3)
	for i in range(1, n + 1):
		Bk.smash({"pos": pos}, pos + _dir * (r * 0.45) + off * (float(i) / float(n)), maxf(r * 0.8, 1.8), power, _dir, {"quiet": true})


func _on_ram(pos: Vector3, tr: Dictionary) -> void:
	var p := player
	stat["rams"] = int(stat["rams"]) + 1
	# 撞一下掉点速度，但不会掉到撞不穿的速度以下：低段位是一格一格硬钻过去，高段位几乎不减速
	var floor_spd := maxf(T.RAM_SPD_MIN, float(p.realm["speed"]) * T.RAM_SPD_K) + 1.0
	_spd = maxf(_spd * float(tr["keep"]), minf(_spd, floor_spd))
	_spend(T.MP_RAM)
	var fxk := float(p.realm["fx"])
	p.cam.add_trauma(0.16 + 0.18 * fxk)
	p.cam.kick_rush(0.3 + 0.3 * fxk)
	Vfx.shockwave(pos, _dir, _flame_col(), 0.7 + 0.5 * float(tr["ram"]))
	Sfx.play("fly_smash", -5.0, 0.95 + randf() * 0.12)


func _crash(was: float) -> void:
	var p := player
	stat["crashes"] = int(stat["crashes"]) + 1
	var k := clampf(was / maxf(float(p.realm["speed"]), 1.0), 0.3, 1.2)
	_spd = minf(_spd, 2.0)
	_stun = T.CRASH_STUN
	heat *= 0.4
	p.cam.add_trauma(0.18 + 0.25 * k)
	p.cam.fov_punch(-4.0 * k)
	Vfx.dust(p.center() + _dir * 0.6, 6 if Vfx.lite else 10, 4.0 + 3.0 * k, 0.9)
	Sfx.play("fly_bump", -4.0)
	if T.can_ram(tier_idx()):
		say("这栋太结实，撞不穿" if _hard_t > 0.0 else "速度不够，撞不穿")


## 蓝空了：脱力，掉下去
func _stall() -> void:
	stat["stalls"] = int(stat["stalls"]) + 1
	say("能量耗尽")
	Sfx.play("fly_empty", -6.0)
	player.flight_drop()


# ---------- 每帧（任何状态）：热度、音爆、姿势、特效 ----------

var _rest_t := 0.0


func visual_tick(dt: float) -> void:
	var p := player
	var ti := tier_idx()
	var base := maxf(float(p.realm["speed"]), 1.0)
	var spd := p.velocity.length()
	var want := 0.0
	# 身前的光朝哪边。_dir 只有飞行状态下是活的（tick 每帧更新）；不在飞行时它是「上一次飞行最后的方向」——
	# 2026-12-15：闪现 / 空战冲刺一结束，光还要亮半秒多才灭，这半秒原来掉回去用 _dir，于是每次冲完身前的光都甩向一个不相干的方向。
	# 现在：有人给方向（闪现 / 冲刺 / 俯冲 / 起飞）就用它；没人给就保持上一次的；飞行中跟 _dir，但转过去而不是跳过去
	var dir := _fx_dir
	imp.tick(dt)
	_air_dash = maxf(_air_dash - dt, 0.0)
	# PF-182：站在地上、身上的光和尾迹都收干净两秒以后，下面算出来全是零，不必每帧重算
	if p.st == Player.St.GROUND and heat <= 0.0 and _line_k <= 0.0 and _air_dash <= 0.0 and p._dash_left <= 0.0 \
			and _boom_t >= 0.42 and pose_k < 0.0005 and absf(bank) < 0.0005:
		_rest_t += dt
		if _rest_t > 2.0:
			pose_k = 0.0
			bank = 0.0
			_ignited = false
			_blazing = false
			_say_t -= dt
			return
	else:
		_rest_t = 0.0
	match p.st:
		Player.St.TAKEOFF:
			# 蹬地冲上去那一段：身前顶着气浪（够段位的是火），朝上
			if imp.ph == FlImp.Ph.RISE:
				want = minf(float(T.tier(ti)["heat"]), 0.5)
				dir = Vector3.UP
		Player.St.FLY:
			dir = _toward(_fx_dir, _dir, minf(1.0, 20.0 * dt))
			want = T.heat_for(ti, spd / base, float(p.realm["boost"]))
			if _stun > 0.0:
				want = 0.0
		Player.St.DIVE:
			# 俯冲砸地：像陨石一样烧着下去（按这一档烧得起来的上限的七成）
			want = float(T.tier(ti)["heat"]) * 0.7
			dir = p._dive_dir
		Player.St.AIR:
			if _air_dash > 0.0:
				want = minf(float(T.tier(ti)["heat"]), T.AIR_DASH_HEAT)      # 空战自由冲刺：刚点着的一小团（不挡对手）
				dir = _air_dash_dir
			elif p._boost_on and spd > Player.AIR_SPEED:
				want = minf(0.28, float(T.tier(ti)["heat"]))      # 空战疾行：只有气流
				dir = p.velocity / spd
	if p._dash_left > 0.0 and not p.dead and p.st != Player.St.GROUND:
		# 闪现突进中：身前的气浪 / 火顶着（dash_burst 起手已经抬到这个数，这里保持到冲完）
		want = maxf(want, minf(float(T.tier(ti)["heat"]), T.DASH_HEAT))
		dir = p._dash_dir
	elif p._dash_left > 0.0 or p.dead:
		want = minf(want, heat)
	if dir.length_squared() > 0.25:
		_fx_dir = dir.normalized()
	dir = _fx_dir
	heat = move_toward(heat, want, (T.HEAT_UP if want > heat else T.HEAT_DOWN) * dt)
	if p.st == Player.St.FLY:
		if not _ignited and heat >= T.IGNITE:
			_ignited = true
			_boom(0)
		if not _blazing and heat >= T.BLAZE:
			_blazing = true
			_boom(2)
	if _ignited and heat < T.BOOM_REARM:
		_ignited = false
	if _blazing and heat < T.BLAZE - 0.2:
		_blazing = false
	if _boom_t < 0.42:
		_boom_t += dt
		if _boom_k > 0.0:
			var be := 1.0 - _boom_t / 0.42
			Vfx.warp_pos = p.center()
			Vfx.warp_k = maxf(Vfx.warp_k, _boom_k * be * be)
	# 姿势的程度：飞起来有速度才趴平；起飞蹬出去以后 / 俯冲整个都是（起飞下蹲那一拍还是站姿，手脚归 fl_impact.gd 摆）
	var pk := 0.0
	var rising := p.st == Player.St.TAKEOFF and imp.ph != FlImp.Ph.CROUCH
	if p.st == Player.St.FLY:
		pk = smoothstep(0.06, 0.4, spd / base)
	elif rising or p.st == Player.St.DIVE:
		pk = 1.0
	pose_k = lerpf(pose_k, pk, 1.0 - exp(-(22.0 if rising else (9.0 if pk > pose_k else 6.0)) * dt))
	var bank_goal := 0.0
	if p.st == Player.St.FLY:
		bank_goal = clampf(_yaw_rate * 0.3 * clampf(spd / base, 0.2, 1.0), -T.BANK_MAX, T.BANK_MAX)
		if spd < base * T.PRECISE * 2.0:
			bank_goal -= Input.get_axis("move_left", "move_right") * 0.25
	bank = lerpf(bank, bank_goal, 1.0 - exp(-6.0 * dt))
	_say_t -= dt
	# 镜头：烧起来以后按段位再往后拉（越高段位越远）；不在飞行就收回去
	if p.cam != null:
		p.cam.fly_pull = float(T.tier(ti)["cam"]) * smoothstep(0.1, 0.9, heat) if p.st == Player.St.FLY else 0.0
	# 描边：飞起来就有（悬停时细，烧起来变粗）；镜头拉远了线也跟着加宽，屏幕上始终是清楚的一圈
	var line_on := (p.st == Player.St.FLY or p.st == Player.St.DIVE) and not p.dead
	_line_k = move_toward(_line_k, 1.0 if line_on else 0.0, dt / (0.18 if line_on else 0.3))
	if p.hero != null and is_instance_valid(p.hero):
		var far := 1.0
		var c3 := p.get_viewport().get_camera_3d()
		if c3 != null:
			far = clampf(c3.global_position.distance_to(p.center()) / 22.0, 1.0, 1.8)
		# 2026-12-15 FL-04：原来是压暗的墨边、烧起来加粗（背后是一团白热的硬边火，深边才分得开）；身周改成细光线以后墨边太重，
		# 换成这一档的光色、细一号 —— 人身上一圈细亮边，和身周的光是一套
		var pl: Array = T.pal(ti)
		p.hero.set_fly_outline(_line_k, (pl[2] as Color).lerp(pl[1] as Color, 0.25), snappedf(lerpf(0.022, 0.03, heat) * far, 0.002))
	if fx != null:
		var show := heat > 0.01 and p.visual.visible and not p.dead
		fx.call("drive", dt, p.center(), dir, heat, ti, spd, show)


## 音爆：点燃那一下（stage 0）/ 烧到整团那一下（stage 2）。低段位（boom = 0）不放
func _boom(stage: int) -> void:
	var p := player
	var b := float(T.tier(tier_idx())["boom"])
	if b <= 0.0:
		return
	stat["booms"] = int(stat["booms"]) + 1
	var fxk := clampf(float(p.realm["fx"]) * b, 0.0, 1.0)
	var sk := 1.0 + 0.3 * float(stage)
	Vfx.sonic_boom(p.center(), _dir, _flame_col(), fxk, stage, p)
	p.cam.add_trauma(0.1 + 0.3 * fxk + 0.06 * float(stage))
	p.cam.fov_punch(3.0 + 8.0 * fxk + 1.5 * float(stage))
	p.cam.kick_rush((0.25 + 0.55 * fxk) * sk * 0.8)
	# 整屏那一下扭得轻一点（2026-12-15：高段位原来到 0.04，柱子都拧成麻花、中间一圈彩边 —— 太重；
	# 音爆的「形」现在交给水汽锥和波动圈，整屏只留一下轻的）
	_boom_k = (0.007 + 0.017 * fxk) * (0.7 + 0.25 * float(stage))
	_boom_t = 0.0
	if stage == 2 and tier_idx() >= 3:
		p.cam.vertigo_pulse(0.5 + 0.25 * float(stage))
	if stage < 2:
		Sfx.play("fly_ignite", -10.0 + 5.0 * fxk, 0.94 + 0.08 * float(stage))
	if stage == 2:
		Sfx.play("fly_sonic", -7.0 + 5.0 * fxk)      # 冲过音障那一声闷响（水汽锥 / 空间波动圈在 fl_fx.gd 里跟着热度自己炸）
	p.surge_log.append([stage, _spd, _boom_k])


func _flame_col() -> Color:
	return T.pal(tier_idx())[2]


## 飞行姿势（Player._update_visuals 里、hero.animate 之后调）：整身朝飞行方向趴平（超人式：右拳在前、左臂贴身、两腿并拢后拖、抬头看路），
## 拐弯往弯里侧倾；起飞上升是直立举拳，俯冲是头朝下
func pose(dt: float) -> void:
	var p := player
	imp.pose()      # 起飞下蹲 / 三点落地的手脚
	var k := pose_k * pose_k * (3.0 - 2.0 * pose_k)
	if k <= 0.001:
		_tilt = 0.0
		return
	var d := _dir
	if p._dash_left > 0.0:
		d = p._dash_dir      # 飞行中闪现：朝闪现方向
	elif p.st == Player.St.DIVE:
		d = p._dive_dir
	elif p.st == Player.St.TAKEOFF:
		d = Vector3.UP
	var elev := asin(clampf(d.y, -1.0, 1.0))
	var goal := -(PI * 0.5 - elev) * 0.94
	_tilt = lerpf(_tilt, goal, 1.0 - exp(-10.0 * dt))
	p.spin.basis = Basis(Vector3.BACK, bank * k) * Basis(Vector3.RIGHT, _tilt * k)
	var h := p.hero
	h.arm_r.rotation.x = lerpf(h.arm_r.rotation.x, 3.0, k)
	h.arm_r.rotation.z = lerpf(h.arm_r.rotation.z, 0.06, k)
	h.arm_l.rotation.x = lerpf(h.arm_l.rotation.x, -0.3, k)
	h.arm_l.rotation.z = lerpf(h.arm_l.rotation.z, -0.2, k)
	h.leg_l.rotation.x = lerpf(h.leg_l.rotation.x, -0.06, k)
	h.leg_r.rotation.x = lerpf(h.leg_r.rotation.x, -0.2, k)
	h.head.rotation.x = lerpf(h.head.rotation.x, clampf(-_tilt * 0.62, 0.0, 0.95), k)


# ---------- 提示 ----------

## 给主角一句提示：有局内提示条走提示条（搜打撤的 toast / 主城的 say），都没有就在头顶飘一行字
func say(text: String, col := Color(0.5, 0.85, 1.0)) -> void:
	if _say_t > 0.0:
		return
	_say_t = 1.2
	var m := player.get_parent()
	if m != null:
		var lv: Variant = m.get("level")
		if lv != null and is_instance_valid(lv):
			var rd: Variant = (lv as Object).get("raid")
			if rd != null and is_instance_valid(rd):
				var hud: Variant = (rd as Object).get("hud")
				if hud != null and is_instance_valid(hud) and (hud as Object).has_method("toast"):
					(hud as Object).call("toast", text, col)
					return
		else:
			var hub: Variant = m.get("hub")
			if hub != null and is_instance_valid(hub) and (hub as Node).is_inside_tree() and (hub as Object).has_method("say"):
				(hub as Object).call("say", text, 1.4)
				return
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	var lab := Label3D.new()
	lab.text = text
	if Vfx.font != null:
		lab.font = Vfx.font
	lab.font_size = 56
	lab.pixel_size = 0.006
	lab.outline_size = 14
	lab.modulate = col
	lab.outline_modulate = Color(0.04, 0.08, 0.16, 0.95)
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	lab.fixed_size = false
	Vfx.root.add_child(lab)
	lab.global_position = player.center() + Vector3(0.0, 1.5, 0.0)
	var tw := lab.create_tween()
	tw.tween_property(lab, "global_position:y", lab.global_position.y + 0.9, 1.3).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lab, "modulate:a", 0.0, 0.4).set_delay(0.9)
	tw.parallel().tween_property(lab, "outline_modulate:a", 0.0, 0.4).set_delay(0.9)
	tw.tween_callback(lab.queue_free)
