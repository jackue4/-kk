extends "res://scripts/boss_kit/bk_director.gd"
## SF-BOSS 旧金山 · 金门大桥 Boss「渊瞳」的导演（设计 _tasks/sf_boss/DESIGN.md）：main._enter_level 进旧金山时挂在关卡下（节点名 "SfBoss"），跟关卡一起删。
## 通用的在 boss_kit/bk_director.gd；这里是这一场自己的：
## · 怎么开打：随机降临（se_event.gd，和涩谷 / 东京铁塔同一套时间线）：预警倒计时到点后，有人在断口 wake_r 内就开打；打赢后冷却，再重新掷；
## · 登场（se_gate.gd，负责人 12-16）：天上一个黑洞把云和海水都卷进去 → 塌成一点、裂开 → 两只晶爪掰了三次才把空间撕开 → 天空一格格翻成另一片天、它从里面出来 → 凑近、睁眼 → 题名；
## · 三阶段三套天色；dim（按深度压暗，蓄力时只剩它和你）；大招的天裂和里面的恶魔之眼（se_rift.gd：rift_*）；
## · 塌桥（se_deck.gd）和打完的复原演出（se_restore.gd，撤离那套消融）；
## · 搜打撤里倒下归 raid_manager 管（掉包、回出生点），这里只管退场、把桥放回去；
## · 打的时候刷怪点停建、场上剩下的怪被它一眼看成碎晶。故意不写 class_name。

const SeBoss := preload("res://scripts/sf_boss/se_boss.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const Restore := preload("res://scripts/sf_boss/se_restore.gd")
const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const Rift := preload("res://scripts/sf_boss/se_rift.gd")
const Void := preload("res://scripts/sf_boss/se_void.gd")
const Gate := preload("res://scripts/sf_boss/se_gate.gd")
const Warm := preload("res://scripts/sf_boss/se_warm.gd")
const SeEvent := preload("res://scripts/sf_boss/se_event.gd")

const GAP_S := 1386.0                 # 断口正中（沿桥米数）
const HOOK_R := 420.0                 # 离断口多远以内才换成「只认桥面」的镜头避让（联机时别人在打、我在城里，避让照关卡原样）
const DMG_K: Array[float] = [1.6, 1.6, 1.6, 1.25, 1.0, 0.85, 0.7, 0.6, 0.6]     # 按主角段位缩放挨打（这一场按领域者定）

## 天空（city_sky.gdshader）按阶段：一阶 冷雾的黄昏前 → 二阶 紫红的裂天 → 三阶 夜一样的靛，地平线一线血红 → 换到另一个空间以后 暗酒红（被火眼映着）
const SKY: Array = [
	{"zenith": Color(0.05, 0.07, 0.30), "horizon": Color(0.34, 0.52, 0.88), "haze": Color(0.42, 0.62, 0.92), "ground_c": Color(0.18, 0.22, 0.50),
		"cloud_lit": Color(0.56, 0.60, 0.96), "cloud_mid": Color(0.27, 0.28, 0.68), "cloud_dark": Color(0.13, 0.12, 0.42)},
	{"zenith": Color(0.14, 0.08, 0.34), "horizon": Color(0.66, 0.34, 0.56), "haze": Color(0.56, 0.30, 0.56), "ground_c": Color(0.30, 0.20, 0.46),
		"cloud_lit": Color(0.64, 0.42, 0.68), "cloud_mid": Color(0.38, 0.22, 0.52), "cloud_dark": Color(0.19, 0.11, 0.34)},
	{"zenith": Color(0.02, 0.015, 0.08), "horizon": Color(0.62, 0.12, 0.26), "haze": Color(0.36, 0.10, 0.32), "ground_c": Color(0.08, 0.05, 0.18),
		"cloud_lit": Color(0.40, 0.16, 0.40), "cloud_mid": Color(0.18, 0.08, 0.28), "cloud_dark": Color(0.07, 0.035, 0.15)},
	{"zenith": Color(0.04, 0.01, 0.06), "horizon": Color(0.26, 0.05, 0.14), "haze": Color(0.20, 0.05, 0.14), "ground_c": Color(0.06, 0.015, 0.07),
		"cloud_lit": Color(0.30, 0.08, 0.16), "cloud_mid": Color(0.14, 0.035, 0.11), "cloud_dark": Color(0.06, 0.015, 0.06)},
]
const CEL: Array = [
	{"shadow": Color(0.31, 0.34, 0.66), "lit": Color(0.86, 0.87, 1.0), "haze": Color(0.36, 0.48, 0.84)},
	{"shadow": Color(0.38, 0.29, 0.60), "lit": Color(0.96, 0.80, 0.94), "haze": Color(0.46, 0.27, 0.52)},
	{"shadow": Color(0.25, 0.22, 0.50), "lit": Color(0.80, 0.74, 1.0), "haze": Color(0.26, 0.10, 0.32)},
	{"shadow": Color(0.40, 0.27, 0.48), "lit": Color(0.96, 0.80, 0.86), "haze": Color(0.17, 0.04, 0.13)},
	{"shadow": Color(0.27, 0.23, 0.54), "lit": Color(0.74, 0.66, 0.96), "haze": Color(0.30, 0.25, 0.60)},     # 登场：黑洞把光都吸走了（天空还是原来的，由 se_gate 的壳去画）
]
const HAZE_K: Array[float] = [0.66, 0.62, 0.80, 0.84, 0.70]
const ST_HOLE := 4


## 取景点：它常悬在十几米到四十米高处。人在地上时最多按 26° 仰角算（再高镜头会被桥面顶到脑后）；飞起来不限
class SeFocus extends Focus:
	func _cap(p: Vector3, slope: float) -> Vector3:
		if player == null or not is_instance_valid(player):
			return p
		var st := int(player.get("st"))
		if st == Player.St.AIR or st == Player.St.FLY or st == Player.St.TAKEOFF or st == Player.St.DIVE:
			return p
		var pc: Vector3 = player.call("center")
		var h := maxf(Vector2(p.x - pc.x, p.z - pc.z).length(), 6.0)
		p.y = clampf(p.y, pc.y - h * 0.5, pc.y + h * slope)
		return p

	var _dir := Vector3.FORWARD
	var gaze := Vector3.INF             # 天裂里那只眼在盯人：镜头转过去、抬起来，把它收进画面（俯仰只在它出画时才推）

	func _gz(slope: float) -> Vector3:
		var pc: Vector3 = player.call("center")
		var h := Vector3(gaze.x - pc.x, 0.0, gaze.z - pc.z).normalized()
		return pc + h * 100.0 + Vector3.UP * 100.0 * slope

	## 那只眼的仰角再抬 deg 度的正切。封顶 36.5°：镜头最多仰 8° 左右，再仰会被地面顶到主角脸上
	func _gs(deg: float) -> float:
		var pc: Vector3 = player.call("center")
		return tan(minf(asin((gaze - pc).normalized().y) + deg_to_rad(deg), 0.637))

	## 它钻到脚底下 / 顶到头顶上时水平方向会乱跳：水平近到 20 米以内就沿用刚才的方向，镜头不跟着打转
	func _steady(p: Vector3) -> Vector3:
		if player == null or not is_instance_valid(player):
			return p
		var pp := player.global_position
		var h := Vector3(p.x - pp.x, 0.0, p.z - pp.z)
		if h.length() > 20.0:
			_dir = h.normalized()
			return p
		return Vector3(pp.x, p.y, pp.z) + _dir * 20.0

	func aim_point() -> Vector3:
		if boss == null or not is_instance_valid(boss):
			return global_position
		if gaze.is_finite() and player != null and is_instance_valid(player):
			return _gz(0.3)
		return _cap(_steady(boss.global_position), 0.36)

	func frame_span() -> Array:
		if boss == null or not is_instance_valid(boss):
			return [global_position, global_position]
		if gaze.is_finite() and player != null and is_instance_valid(player):
			return [_gz(_gs(8.0)), _gz(_gs(8.0) + 0.04)]
		return [_cap(_steady(boss.global_position) + Vector3.DOWN * 8.0, 0.4), _cap(_steady(boss.global_position) + Vector3.UP * 13.0, 0.5)]


var deck: Node3D = null
var event: Node = null                # 随机降临活动（se_event.gd）
var restoring := false
var _late := false                    # 联机：打到一半才进来的，登场不演
var _intro_t0 := 0.0
var _gate: Node3D = null              # 登场的黑洞 / 裂口 / 天空翻面（se_gate.gd）
var _flipped := false                 # 天已经翻过去了
var _loot_at := Vector3.INF
var _dead_t := 0.0
var _raid_wave := -1.0
var _sea_t := 0.0
var _lift_t := -1.0
var _lift_a := Vector3.ZERO
var _lift_b := Vector3.ZERO

# 镜头
var _shot_fn := Callable()
var _shot_t := 0.0
var _shot_len := 0.0
var _shot_bt := -1.0
var _bars: Control = null
var _bars_k := 0.0
# 压暗
var _dimq: MeshInstance3D = null
var _dim := 0.0
var _dim_goal := 0.0
# 天色
var _stage := -1
var _sky_busy := false
var _sky0n := {}
var _sky_cur := {}
var _cel0n := {}
var _haze0 := 0.42
# 天上的眼
var _rifts: Array = []                # 会开火的眼（节点，可能已删）：二阶段只有裂缝里那只，三阶段换成八只火焰之眼
var _old: Node3D = null               # 三阶段：化掉的那道裂缝（还飘着晶片）
var _void: Node3D = null              # 三阶段：另一个空间的天空盒（se_void.gd）
var _rift_on := false
var _more := false
var _gz_i := -1                       # 哪只眼在蓄力
var _gz_left := 0.0
var _sky_shot := false                # 正在放抬头看天的演出机位：挡着天的桥件都剖开
var _rift_sea: Node3D = null


func _init() -> void:
	boss_script = SeBoss
	wake_delay = 1.0
	wake_r = 170.0
	flee_r = 420.0
	retry = 10.0
	lock_zoom = 12.5
	lock_zoom_high = 20.0
	intro_len = 14.2
	selftest_flag = "--sfb"
	room_id = "eye"
	room_boss = "res://scripts/boss_kit/room_eye.gd"
	selftest_path = "res://scripts/sf_boss/se_selftest.gd"


func _ready() -> void:
	if level == null:
		level = get_parent()
	super()
	deck = Deck.new()
	deck.name = "Deck"
	add_child(deck)
	deck.call("setup", level, mobile)
	if not bool(deck.get("ready_ok")):
		push_warning("[sf-boss] 桥没准备好，这一场不开")
		auto = false
		return
	center = deck.call("at", GAP_S, 0.0)
	var w := Warm.new()               # 进图黑幕里先把这一场的材质画一遍，转阶段就不卡
	w.set("deck", deck)
	w.set("mobile", mobile)
	add_child(w)
	var f := SeFocus.new()
	f.player = player
	f.name = "SeFocus"
	add_child(f)
	_focus.queue_free()
	_focus = f
	event = SeEvent.new()
	event.name = "BossEvent"
	event.set("dir", self)
	add_child(event)


func _exit_tree() -> void:
	_cam_hook(false)
	if is_instance_valid(_dimq):
		_dimq.queue_free()
	_hold_raid(false)
	super()


# ====================================================================
# 什么时候开打
# ====================================================================

func raid() -> Node:
	var r: Variant = level.get("raid")
	return r as Node if r is Node and is_instance_valid(r) else null


func raid_on() -> bool:
	var r := raid()
	return r != null and bool(r.get("running"))


func _event_allows() -> bool:
	return event != null and bool(event.call("allows")) and not restoring and bool(deck.get("ready_ok"))


## 只有降临窗口里才自己开打（自检 auto 关着、直接调 start()，不经过这里）
func _can_start() -> bool:
	return _event_allows() and super()


## 打的时候刷怪点不再建新怪（raid_manager 的自检口子：波次计时拉满）
func _hold_raid(on: bool) -> void:
	var r := raid()
	if r == null:
		return
	if on:
		if _raid_wave < 0.0:
			_raid_wave = float(r.get("_wave_t"))
		r.set("_wave_t", 1000.0)
	elif _raid_wave >= 0.0:
		r.set("_wave_t", _raid_wave)
		_raid_wave = -1.0


## 它睁眼的那一下：桥上剩下的怪全成了碎晶
func _petrify() -> void:
	var r := raid()
	if r == null:
		return
	var n := 0
	for m: Variant in (r.get("_mobs") as Array).duplicate():
		if not is_instance_valid(m) or _hd((m as Node3D).global_position, center) > 190.0:
			continue
		var c: Vector3 = (m as Node3D).call("center")
		Fx.Nv.shards(c, 10, 12.0, 0.6, 1.2, Fx.ICE)
		Fx.Nv.glints(c, 2.5, 5, 1.2, 0.6, Fx.ICE)
		(r.get("_mobs") as Array).erase(m)
		(m as Node).queue_free()
		n += 1
	if n > 0:
		Sfx.play("ice_shatter", 2.0, 0.8)
		print("[sf-boss] 桥上剩下的 %d 只怪化成碎晶" % n)


# ====================================================================
# 登场
# ====================================================================

func _pick_spot() -> Vector3:
	return deck.call("at", GAP_S, -30.0, 14.0)


func start(spot := Vector3.INF) -> void:
	if state == D.INTRO or state == D.FIGHT or not bool(deck.get("ready_ok")):
		return
	deck.call("arm")
	_late = false
	super(spot)
	_hold_raid(true)
	_dead_t = 0.0


## 联机中途加入：基类只跳过它自己的节拍，这一场的四个登场机位也跳过
func net_start(spot: Vector3, max_hp_v: float, late: bool, hp_v: float, phase_v: int) -> void:
	if state == D.INTRO or state == D.FIGHT:
		return
	super(spot, max_hp_v, late, hp_v, phase_v)
	if late and state == D.INTRO:
		_late = true
		if is_instance_valid(_gate):
			_gate.free()
		for k: String in ["a", "front", "wide", "close", "wake"]:
			_fired[k] = true


const RISE_AT := 8.5                  # 它从裂口里出来（裂口 se_gate.T_RIP 撕开之后）


## 黑洞 / 裂口在哪：断口外侧的半空，比它悬着的地方再远、再高
func _gate_spot() -> Vector3:
	return deck.call("at", GAP_S, -108.0, 60.0)


## 它从哪冒出来（se_boss.rise 问）
func gate_at() -> Vector3:
	return _gate_spot() + (deck.get("rgt") as Vector3) * 4.0 + Vector3.DOWN * 4.0


func _intro_begin() -> void:
	_flipped = false
	if not Fx.ok() or _late:
		return
	var sm: ShaderMaterial = null
	var env: Environment = level.get("env")
	if env != null and env.sky != null:
		sm = env.sky.sky_material as ShaderMaterial
	var sd := Vector3(0.35, 0.8, 0.45).normalized()
	var sun: Variant = level.get("sun")
	if sun is DirectionalLight3D:
		sd = (sun as DirectionalLight3D).global_basis.z.normalized()
	_gate = Gate.new()
	_gate.name = "Gate"
	add_child(_gate)
	_gate.call("setup", _gate_spot(), deck.get("rgt"), deck.get("dir"), 0.0, center_top().y, sm, sd, mobile)
	_gate.set("shake", func(k: float) -> void:
		if cam != null and engaged:
			cam.add_trauma(k))
	_gate.set("snd", func(n: String, db: float, pitch: float) -> void: Sfx.play_at(n, _gate_spot(), db, pitch, 150.0, 900.0))
	_gate.set("to_boss", func() -> Vector3: return boss.global_position if boss != null and is_instance_valid(boss) else _gate_spot())
	_gate.set("on_flip", _flip_sky)


## 天空一步换到一阶段的颜色（旧的天由 se_gate 那层壳接着画，一格格翻掉）
func _flip_sky() -> void:
	_flipped = true
	_stage = 0
	_sky_busy = true
	_tick_sky(0.0)                    # 还没记过原来的颜色就先记下
	var env: Environment = level.get("env")
	var sm: ShaderMaterial = env.sky.sky_material as ShaderMaterial if env != null and env.sky != null else null
	for k: String in (SKY[0] as Dictionary):
		var c: Color = (SKY[0] as Dictionary)[k]
		_sky_cur[k] = c
		if sm != null:
			sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b))


func _intro_tick(dt: float) -> void:
	# 它出来以后演出的钟跟它自己的战斗时钟走（帧率低 / 顿帧时一起慢）
	if _fired.has("rise") and not _late and boss != null and is_instance_valid(boss):
		_st = RISE_AT + float(boss.get("_t")) - _intro_t0
	if is_instance_valid(_gate):
		_gate.call("tick", dt, _st)
	var d: Vector3 = deck.get("dir")
	var r: Vector3 = deck.get("rgt")
	var hub := _gate_spot()
	if _once("a", 0.02) and engaged:
		# 一：桥面上贴地看天 —— 黑洞越长越大，镜头也被往前拽
		var e0: Vector3 = deck.call("at", GAP_S + 36.0, 11.0, 2.6)
		_shot(func(t: float) -> Array:
			_sky_shot = true
			var k := smoothstep(0.4, 3.2, t)
			return [e0 - r * 5.0 * k - d * 4.0 * k, hub + Vector3.DOWN * lerpf(22.0, 8.0, k), lerpf(76.0, 60.0, k)], 5.0)
	if _once("front", 3.5) and engaged:
		# 二：正对着裂口。掰开的时候镜头跟着推，弹回去就松开
		var e1: Vector3 = deck.call("at", GAP_S + 20.0, 17.0, 3.4)      # 低机位，下沿留一截桥面当尺子
		_shot(func(t: float) -> Array:
			_sky_shot = true
			var g := float(_gate.get("gap")) if is_instance_valid(_gate) else 0.0
			return [e1 - r * 1.6 * t - d * 1.2 * t, hub + Vector3.DOWN * 13.0, 70.0 - 9.0 * minf(g, 0.8) - 0.5 * t], 5.6)
	if _once("wide", 8.42) and engaged:
		# 三：退到桥面上拉到最宽 —— 整个空间是一间格子房，一格格翻过去；它从里面飞出来
		var e2: Vector3 = deck.call("at", GAP_S + 30.0, 14.0, 2.4)
		_shot(func(t: float) -> Array:
			_sky_shot = true
			var bp := boss.global_position
			var k := smoothstep(0.9, 2.5, t)
			return [e2 - d * 2.0 * t, hub.lerp(bp, 0.55 * k) + Vector3.UP * lerpf(6.0, 10.0, k), lerpf(94.0, 84.0, k)], 4.0)
	if _once("rise", RISE_AT):
		boss.call("rise", _spot)
		_intro_t0 = float(boss.get("_t"))
	if _once("close", 10.95) and engaged:
		# 四：凑到眼前，睁开
		_shot(func(t: float) -> Array:
			_sky_shot = false
			var bp := boss.global_position
			var f: Vector3 = boss.call("_fwd")
			var k := 1.0 - pow(1.0 - clampf(t / 1.5, 0.0, 1.0), 3.0)
			return [bp + f * lerpf(25.0, 46.0, k) + f.cross(Vector3.UP) * 3.0 + Vector3.DOWN * 2.0, bp, 54.0], 4.0)
	if _once("wake", 11.35):
		boss.call("wake")
		_petrify()
	if _once("title", 12.4) and engaged:
		hud.call("intro")
	if _once("cine_off", 12.9):
		_shot_fn = Callable()
		_cine_goal = 0.0
		if cam != null and engaged:
			var ld := boss.global_position - player.center()
			cam.yaw = atan2(-ld.x, -ld.z)
			cam.pitch = clampf(cam.pitch, -0.25, 0.1)


func _begin_fight() -> void:
	_shot_fn = Callable()
	_cine_goal = 0.0
	if is_instance_valid(_gate):
		_gate.queue_free()
	super()


func _process(delta: float) -> void:
	super(delta)
	var dt := minf(delta, 0.1)
	if deck == null or not bool(deck.get("ready_ok")):
		return
	if state == D.WAIT and player != null and _hd(player.global_position, center) < 900.0:
		deck.call("prep_step")           # 走近了先一帧建一块，开打时就不卡
	if state == D.INTRO or state == D.FIGHT:
		_hold_raid(true)
		# 联机：只是我倒下 → 自己脱离（基类 _tick_fight_net），Boss 接着跟别人打；身边没活人了由权威让它退场
		if player.dead and bn != null and bool(bn.call("on")):
			_dead_t = 0.0
		# 搜打撤里倒下：掉包、回出生点都是 raid_manager 的事，这里等它把人接走再收场
		elif player.dead and raid_on():
			_dead_t += dt
			if _dead_t > 1.6:
				hud.call("result", false)
				_retreat("dead")
		elif player.dead and not _reviving:
			_dead_t += dt
			if _dead_t > 1.6:
				_retreat("dead")
		else:
			_dead_t = 0.0
	var want := -1
	if (state == D.INTRO and _st > 0.3 or state == D.FIGHT) and engaged and boss != null and is_instance_valid(boss):
		want = 3 if _more else clampi(int(boss.get("phase")), 0, 2)
		if state == D.INTRO and not _flipped and not _late:
			want = ST_HOLE
	if want != _stage:
		_stage = want
		_sky_busy = true
	if _sky_busy:
		_tick_sky(dt)
	_tick_dim(dt)
	_tick_rift(dt)
	_tick_sea(dt)
	if bool(deck.get("armed")):
		var bp := Vector3.INF
		if boss != null and is_instance_valid(boss) and boss.visible:
			bp = boss.global_position
		var sky_r := 0.0
		var gi := maxi(_gz_i, 0)
		if _rift_on and (_sky_shot or (_focus.get("gaze") as Vector3).is_finite()) and gi < _rifts.size() and is_instance_valid(_rifts[gi]):
			bp = (_rifts[gi] as Node3D).call("eye_pos")
			sky_r = Rift.EYE_R * 2.2 if _sky_shot else 1.25 * Rift.eye_r(gi)
		if state == D.INTRO and is_instance_valid(_gate) and _sky_shot:
			bp = _gate_spot()         # 镜头和裂口之间的吊索、桁架剖开
			sky_r = 92.0
		deck.call("cutaway", get_viewport().get_camera_3d(), player.global_position, _cine > 0.5 and not _sky_shot, bp, sky_r)
	_cam_hook(bool(deck.get("armed")) and _hd(player.global_position, center) < HOOK_R)


# ====================================================================
# 镜头避让：开打时桥上的车、碎晶、悬着的桥块都会剖开，不用再把镜头往主角脸上顶；只认桥面本身。踩空往下掉时连桥面也不认
# ====================================================================

var _occl0 := Callable()      # 关卡原来的避让函数
var _floor0 := Callable()     # 关卡原来的「镜头不低于」函数
var _base := -INF             # 镜头托在多高：主角脚下那块桥面（站在桥边时镜头会伸到桥外，也按这个高度托着，不沉到桁架里）；−INF = 不托


func _cam_hook(on: bool) -> void:
	if cam == null or not is_instance_valid(cam):
		return
	if on:
		_tick_base()
	if on == _occl0.is_valid():
		return
	if on:
		if cam.occl_fn.is_valid() and cam.floor_fn.is_valid():
			_occl0 = cam.occl_fn
			_floor0 = cam.floor_fn
			cam.occl_fn = _cam_occl
			cam.floor_fn = _cam_occl
	else:
		if cam.occl_fn == Callable(self, "_cam_occl"):
			cam.occl_fn = _occl0
			cam.floor_fn = _floor0
		_occl0 = Callable()
		_floor0 = Callable()
		_base = -INF


func _tick_base() -> void:
	var p := player.global_position
	var dy := float(deck.call("deck_y", (deck.call("su", p) as Vector2).x))
	var f := float(level.call("floor_at", p.x, p.z, p.y + 0.6))
	var to := -INF
	if f > dy - 8.0:
		to = minf(f, dy + 1.0) if f < dy + 4.0 else f      # 站在车顶 / 碎晶上：还按桥面算；站在抬高的桥块上：按那一块算
	elif p.y > dy - 0.6:
		to = dy                                            # 跳过断口、飞在桥边外：别一下沉到海面
	if to == -INF or _base == -INF:
		_base = to
	else:
		_base = lerpf(_base, to, 1.0 - exp(-8.0 * get_process_delta_time()))


func _cam_occl(x: float, z: float) -> float:
	var h := float(_floor0.call(x, z))
	if _base == -INF or Vector2(x - player.global_position.x, z - player.global_position.z).length_squared() > 1600.0:
		return h
	return maxf(h, _base)


# ====================================================================
# 掉进海里：海面把人弹回最近的桥块（每次扣一点血）
# ====================================================================

func _tick_sea(dt: float) -> void:
	if state != D.FIGHT or player == null or player.dead or not engaged:
		_sea_t = 0.0
		_lift_t = -1.0
		return
	if _lift_t >= 0.0:
		_lift_t += dt
		var u := clampf(_lift_t / 1.15, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.4)
		var p := _lift_a.lerp(_lift_b, smoothstep(0.35, 1.0, u))
		p.y = lerpf(_lift_a.y, _lift_b.y + 9.0, e) - 9.0 * smoothstep(0.72, 1.0, u)
		player.global_position = p
		player.velocity = Vector3.ZERO
		if u >= 1.0:
			_lift_t = -1.0
			Fx.Nv.ring(_lift_b, 1.0, 9.0, 0.45, 2.0)
			Sfx.play("thud", 0.0, 0.8)
		return
	if player.st != Player.St.GROUND or player.global_position.y > 22.0:
		_sea_t = 0.0
		return
	_sea_t += dt
	if _sea_t < 1.0:
		return
	_sea_t = 0.0
	var to := _safe_spot()
	if not to.is_finite():
		return
	_lift_a = player.global_position
	_lift_b = to
	_lift_t = 0.0
	player.melee.hp = maxf(player.melee.hp - float(player.melee.HP_MAX) * 0.05, 1.0)
	Fx.Nv.pillar(_lift_a, 2.6, _lift_b.y + 6.0, 0.9, 1.0)
	Fx.splash(Vector3(_lift_a.x, 0.2, _lift_a.z), 10.0)
	Sfx.play("ascend", 2.0, 1.1)
	cam.add_trauma(0.3)


## 离主角最近、还站得住的桥块
func _safe_spot() -> Vector3:
	var best := Vector3.INF
	var bd := 1.0e9
	var cells: Array = deck.get("cells")
	for id in cells.size():
		var c: Dictionary = cells[id]
		var st := int(c["st"])
		if bool(c["void"]) or (st != 0 and st != 4):
			continue
		var p: Vector3 = deck.call("node_pos", id) if st == 4 else deck.call("cell_pos", id)
		var f := float(level.call("floor_at", p.x, p.z, p.y + 2.5))
		if absf(f - p.y) > 1.5:
			continue
		var d := _hd(p, player.global_position)
		if d < bd:
			bd = d
			best = Vector3(p.x, f + 0.1, p.z)
	return best


# ====================================================================
# 打主角
# ====================================================================

func hit_player(info: Dictionary, from: Vector3) -> int:
	var inf := info.duplicate()
	inf["dmg"] = float(inf.get("dmg", 0.0)) * DMG_K[clampi(player.realm_idx, 0, DMG_K.size() - 1)]
	return super(inf, from)


# ====================================================================
# 镜头
# ====================================================================

## 演出机位：fn(第几秒) → [机位, 看哪, 视野]。主角照样能动；倒下 / 脱战立刻还镜头
func _shot(fn: Callable, sec: float) -> void:
	if not engaged:
		return
	_shot_fn = fn
	_shot_t = 0.0
	_shot_bt = -1.0
	_shot_len = sec


func _tick_cine(dt: float) -> void:
	if _shot_fn.is_valid():
		# 按 Boss 的战斗时钟走：帧率低 / 顿帧时演出和动作还对得上
		if boss != null and is_instance_valid(boss) and int(boss.get("state")) != BkBoss.S.DORMANT and int(boss.get("state")) != BkBoss.S.DEAD:
			var bt := float(boss.get("_t"))
			_shot_t += clampf(bt - _shot_bt, 0.0, 0.2) if _shot_bt >= 0.0 else 0.0
			_shot_bt = bt
		else:
			_shot_t += dt
		var live := cam != null and engaged and boss != null and is_instance_valid(boss) and player != null and not player.dead
		if not live or _shot_t >= _shot_len:
			_shot_fn = Callable()
			_cine_goal = 0.0
		else:
			var r: Array = _shot_fn.call(_shot_t)
			var eye: Vector3 = r[0]
			_cine_xf = Transform3D(Basis.looking_at(((r[1] as Vector3) - eye).normalized(), Vector3.UP), eye)
			_cine = move_toward(_cine, 1.0, dt / 0.4)
			cam.cine_xf = _cine_xf
			cam.cine_fov = float(r[2])
			cam.cine_k = _cine * _cine * (3.0 - 2.0 * _cine)
			_tick_bars(dt, true)
			return
	# 基类这里会把机位摆回「主角身后仰看落点」：这一场的机位都是上面给的，只要淡出
	if cam != null and (_cine > 0.0):
		_cine = move_toward(_cine, 0.0, dt / 0.7)
		cam.cine_k = _cine * _cine * (3.0 - 2.0 * _cine)
	_tick_bars(dt, false)


func _tick_bars(dt: float, on: bool) -> void:
	_bars_k = move_toward(_bars_k, 1.0 if on else 0.0, dt / 0.4)
	if _bars == null:
		if _bars_k <= 0.0:
			return
		var layer := CanvasLayer.new()
		layer.layer = 4
		add_child(layer)
		_bars = Control.new()
		_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
		_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_bars)
		_bars.draw.connect(func() -> void:
			var sz := _bars.size
			var h := sz.y * 0.09 * _bars_k * _bars_k * (3.0 - 2.0 * _bars_k)
			_bars.draw_rect(Rect2(0.0, 0.0, sz.x, h), Color(0.02, 0.015, 0.05))
			_bars.draw_rect(Rect2(0.0, sz.y - h, sz.x, h), Color(0.02, 0.015, 0.05)))
	_bars.visible = _bars_k > 0.001
	_bars.queue_redraw()


## 一转二：从桥侧面看那一刀切下去、桥面往下掉；再切到主角身后低处仰看 —— 天撕开一道，里面那只眼睁开，左看、右看、看到你
func cine_shift(c: Vector3) -> void:
	var d: Vector3 = deck.get("dir")
	var r: Vector3 = deck.get("rgt")
	var eye := c + r * 66.0 + Vector3.UP * 24.0 + d * 16.0
	var sky := _sky_cam(0.0)
	_shot(func(t: float) -> Array:
		_sky_shot = t > SHIFT_CUT
		if _sky_shot:
			return sky.call(t - SHIFT_CUT)
		var bp := boss.global_position
		var k := smoothstep(0.6, 2.0, t)
		return [eye + Vector3.DOWN * 2.0 * t - r * 3.0 * t, bp.lerp(c, 0.45 + 0.3 * k + 0.25 * smoothstep(3.2, 3.8, t)) + Vector3.DOWN * 8.0 * smoothstep(3.2, 4.2, t), 66.0], SHIFT_LEN)


## 抬头看天的机位：人在画面右下角，那只眼压在他头上；镜头慢慢往前推。wide = 最后放宽多少度（三阶段要把别的眼也收进来）
func _sky_cam(wide: float) -> Callable:
	var mh := BkBoss._flat(Rift.eye_dir(deck.get("dir"), deck.get("rgt"), 0))
	var rt := mh.cross(Vector3.UP).normalized()
	var st := {"p": Vector3.INF}
	return func(u: float) -> Array:
		var pc := player.center()
		var p0: Vector3 = st["p"]
		st["p"] = pc if not p0.is_finite() or p0.distance_to(pc) > 8.0 else p0.lerp(pc, 0.12)
		var w := smoothstep(0.4, 2.0, u)
		var el := lerpf(0.40, 0.52, w) if wide > 0.0 else 0.40
		var e2: Vector3 = (st["p"] as Vector3) - mh * (8.6 - 0.22 * u) - rt * 3.2 + Vector3.UP * 0.9
		return [e2, e2 + (mh * cos(el) + Vector3.UP * sin(el)) * 100.0, 70.0 + (wide * w if wide > 0.0 else -1.1 * u)]


## 二转三：先看整段桥塌下去；再抬头 —— 裂缝撑开把整片天吞掉，换到另一个空间，火眼从深处冲过来，最后全看着你
func cine_ult(c: Vector3) -> void:
	var d: Vector3 = deck.get("dir")
	var r: Vector3 = deck.get("rgt")
	var eye := c + r * 120.0 + d * 62.0 + Vector3.UP * 34.0
	var sky := _sky_cam(22.0)
	_shot(func(t: float) -> Array:
		_sky_shot = t > CINE_CUT
		if _sky_shot:
			return sky.call(t - CINE_CUT)
		return [eye + r * -6.0 * t, c + Vector3.UP * lerpf(2.0, 12.0, smoothstep(0.0, 1.2, t)), 60.0], CINE_ULT)


func cine_die() -> void:
	var bp0 := boss.global_position
	var a := _flat_to(player.center(), bp0)
	var eye := bp0 - a * 62.0 + a.cross(Vector3.UP) * 18.0 + Vector3.UP * 4.0
	_shot(func(t: float) -> Array:
		return [eye + a * 4.0 * t, boss.global_position, 58.0 - 2.5 * t], 4.4)


static func _flat_to(a: Vector3, b: Vector3) -> Vector3:
	return BkBoss._flat(b - a)


# ====================================================================
# 压暗
# ====================================================================

func dim_to(k: float) -> void:
	_dim_goal = k if engaged else 0.0


func _tick_dim(dt: float) -> void:
	if state != D.INTRO and state != D.FIGHT:
		_dim_goal = 0.0
	_dim = move_toward(_dim, _dim_goal, dt * (2.6 if _dim_goal > _dim else 2.0))
	if not is_instance_valid(_dimq):
		if _dim <= 0.0:
			return
		var c0 := get_viewport().get_camera_3d()
		if c0 == null:
			return
		_dimq = Fx.dim(c0)
	_dimq.visible = _dim > 0.005
	if not _dimq.visible:
		return
	var c3 := _dimq.get_parent() as Camera3D
	var near := c3.global_position.distance_to(player.global_position) + 5.0 if _cine < 0.3 else 60.0
	var m := _dimq.material_override as ShaderMaterial
	m.set_shader_parameter("k", _dim * 0.82)
	m.set_shader_parameter("near", near)
	m.set_shader_parameter("far", near + 46.0)
	if boss != null and is_instance_valid(boss):
		var bp := boss.global_position
		m.set_shader_parameter("keep", Vector4(bp.x, bp.y, bp.z, 27.0))


# ====================================================================
# 天色
# ====================================================================

static func _v3c(v: Variant, d: Color) -> Color:
	if v is Vector3:
		return Color((v as Vector3).x, (v as Vector3).y, (v as Vector3).z)
	if v is Color:
		return v
	return d


func _tick_sky(dt: float) -> void:
	var env: Environment = level.get("env")
	var sm: ShaderMaterial = null
	if env != null and env.sky != null:
		sm = env.sky.sky_material as ShaderMaterial
	var cd: Dictionary = level.get("cel")
	if _sky0n.is_empty():
		for k: String in (SKY[0] as Dictionary):
			var v: Variant = null
			if sm != null:
				v = sm.get_shader_parameter(k)
				if v == null:
					v = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), k)
			_sky0n[k] = _v3c(v, (SKY[0] as Dictionary)[k])
			_sky_cur[k] = _sky0n[k]
		for k: String in (CEL[0] as Dictionary):
			_cel0n[k] = cd[k]
		_haze0 = float(cd["haze_k"])
	var k1 := 1.0 - exp(-dt / (1.0 if _stage >= 0 else 1.4))
	if restoring:
		k1 = 1.0 - exp(-dt / 0.5)
	var far := 0.0
	var sky_to: Dictionary = SKY[_stage] if _stage >= 0 and _stage < SKY.size() else _sky0n
	for k: String in _sky_cur:
		var to: Color = sky_to[k]
		var c: Color = (_sky_cur[k] as Color).lerp(to, k1)
		far = maxf(far, absf(c.r - to.r) + absf(c.g - to.g) + absf(c.b - to.b))
		_sky_cur[k] = c
		if sm != null:
			sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b))
	var cel_to: Dictionary = CEL[_stage] if _stage >= 0 else _cel0n
	for k: String in cel_to:
		cd[k] = (cd[k] as Color).lerp(cel_to[k], k1)
	cd["haze_k"] = lerpf(float(cd["haze_k"]), HAZE_K[_stage] if _stage >= 0 else _haze0, k1)
	if far < 0.004:
		_sky_busy = false
		for k: String in cel_to:
			cd[k] = cel_to[k]


# ====================================================================
# 天上的眼：二阶段一道裂缝一只眼（se_rift.gd），三阶段换到另一个空间、八只火焰之眼（se_void.gd）
# ====================================================================

const SHIFT_CUT := 4.4
const SHIFT_LEN := 8.6
const CINE_CUT := 3.7
const CINE_ULT := 7.2
const VOID_Y := 34.0                  # 虚空的「地」托在多高（桥面 71）
const ARRIVE := 0.95              # 吞天开始后多久第一只火眼冲过来、之后隔多久一只
const ARRIVE_STEP := 0.13


## 天上的东西按这一点排（桥面正中）：Boss 判定的光源也按它算
func center_top() -> Vector3:
	return deck.call("at", GAP_S, 0.0)


## 第 i 只大眼的光从哪来
func eye_src(i: int) -> Vector3:
	return Rift.src_at(center_top(), deck.get("dir"), deck.get("rgt"), i, not _more)


## 二阶段：撕开第一道，睁一只眼
func rift_open() -> void:
	if _rift_on:
		return
	_rift_on = true
	_rifts.clear()
	var n: Node3D = Rift.new()
	add_child(n)
	n.call("sky", center_top(), deck.get("dir"), deck.get("rgt"), mobile)
	n.call("rip")
	_rifts.append(n)
	deck.call("smoke_hide", true)


func rift_wake() -> void:
	if _rift_on and is_instance_valid(_rifts[0]):
		(_rifts[0] as Node3D).call("wake")


## 三阶段：那道裂缝撑开、把整片天（连海）吞掉，换到另一个空间；里面那只眼原地烧起来，其余七只从深处一只接一只冲过来。quick = 不演，直接到位
func rift_more(quick := false) -> void:
	rift_open()
	if _more:
		return
	_more = true
	var c := center_top()
	_void = Void.new()
	add_child(_void)
	_void.call("setup", c, deck.get("dir"), deck.get("rgt"), VOID_Y, mobile)
	_void.call("swallow", quick)
	_old = _rifts[0]
	_rifts.clear()
	for i in Rift.EYES.size():
		var n: Node3D = Rift.new()
		add_child(n)
		n.call("flame", c, deck.get("dir"), deck.get("rgt"), i, mobile)
		n.call("arrive", 0.55 if i == 0 else ARRIVE + ARRIVE_STEP * float(i), quick)     # 0 号：裂缝里那只眼淡掉的同时原地烧起来
		_rifts.append(n)
	if quick:
		_old.call("melt", true)
	else:
		get_tree().create_timer(0.75).timeout.connect(func() -> void:
			if is_instance_valid(_old):
				_old.call("melt"))


## 第 i 只眼盯住、变红，dur 秒后开火；剩下的一起盯着你。turn = 镜头转过去把它收进画面
func rift_gaze(i: int, dur: float, turn := false) -> void:
	_gz_i = i
	_gz_left = dur + 1.3
	for j in _rifts.size():
		if is_instance_valid(_rifts[j]):
			if j == i:
				(_rifts[j] as Node3D).call("gaze", dur)
			else:
				(_rifts[j] as Node3D).call("stare")
	if turn and _rift_on:
		_focus.set("gaze", eye_src(i))


func rift_calm() -> void:
	_gz_i = -1
	if is_instance_valid(_focus):
		_focus.set("gaze", Vector3.INF)
	for n: Variant in _rifts:
		if is_instance_valid(n):
			(n as Node3D).call("calm")


## 第三次凝视：火眼从脚底下的虚空里浮上来
func rift_sea(c: Vector3, dur: float) -> void:
	rift_calm()
	for n: Variant in _rifts:
		if is_instance_valid(n):
			(n as Node3D).call("stare")
	if is_instance_valid(_rift_sea):
		_rift_sea.queue_free()
	_rift_sea = Rift.new()
	add_child(_rift_sea)
	_rift_sea.call("deep", Vector3(c.x, VOID_Y, c.z), deck.get("dir"), deck.get("rgt"), mobile)
	_rift_sea.call("arrive", 0.0)
	_rift_sea.call("gaze", dur)
	# 一小段从高处往下看：桥块底下的虚空里浮上来一只眼 —— 顺便让人看清哪儿还有落脚的地方
	var d: Vector3 = deck.get("dir")
	var r: Vector3 = deck.get("rgt")
	_shot(func(t: float) -> Array:
		_sky_shot = false
		var pc := player.center()
		var at := Vector3(lerpf(c.x, pc.x, 0.3), c.y, lerpf(c.z, pc.z, 0.3))
		return [at + Vector3.UP * (165.0 - 6.0 * t) + r * (96.0 - 4.0 * t) - d * 18.0, at + Vector3.UP * 12.0 + r * 8.0, 64.0], 2.0)


func rift_sea_shut() -> void:
	if is_instance_valid(_rift_sea):
		_rift_sea.call("shut")


## 第 i 只眼的瞳孔现在在哪（还没建好就用判定的光源）
func rift_pupil(i: int) -> Vector3:
	if i < _rifts.size() and is_instance_valid(_rifts[i]):
		return (_rifts[i] as Node3D).call("pupil_pos")
	return eye_src(i)


## i < 0 = 海里那只
func rift_fire(i: int) -> void:
	var n: Variant = _rift_sea if i < 0 else (_rifts[i] if i < _rifts.size() else null)
	if is_instance_valid(n):
		(n as Node3D).call("fire")


func rift_close() -> void:
	_rift_on = false
	_more = false
	_gz_i = -1
	deck.call("smoke_hide", false)
	if is_instance_valid(_focus):
		_focus.set("gaze", Vector3.INF)
	for n: Variant in _rifts + [_rift_sea, _old]:
		if is_instance_valid(n):
			(n as Node3D).call("shut")
	if is_instance_valid(_void):
		_void.call("spit")


func _tick_rift(dt: float) -> void:
	if not _shot_fn.is_valid():
		_sky_shot = false
	if state != D.FIGHT:
		if _rift_on:
			rift_close()
	elif boss != null and is_instance_valid(boss) and int(boss.get("state")) != BkBoss.S.SHIFT and int(boss.get("state")) != BkBoss.S.ULT:
		# 半路进来的 / 演出被打断的：该有的补上
		var ph := int(boss.get("phase"))
		if ph >= 1 and not _rift_on:
			rift_open()
			rift_wake()
		if ph >= 2 and not _more:
			rift_more(true)
	if _gz_left > 0.0:
		_gz_left -= dt
		if _gz_left <= 0.0:
			rift_calm()
	var pc := player.center() if player != null and is_instance_valid(player) else center
	var rg := 0.0
	for n: Variant in _rifts + [_rift_sea, _old]:
		if is_instance_valid(n):
			(n as Node3D).call("tick", dt, pc)
			rg = maxf(rg, float((n as Node3D).get("_rage")))
	if is_instance_valid(_void):
		_void.set("rage", rg)
		_void.set("stare", 1.0 if _gz_i >= 0 or is_instance_valid(_rift_sea) else 0.0)
		_void.call("tick", dt, pc)
	elif not _rifts.is_empty() and is_instance_valid(_rifts[0]):
		(_rifts[0] as Node3D).set("crowd_rage", rg)


# ====================================================================
# 打完 / 退场
# ====================================================================

func _on_won() -> void:
	var part := float(boss.get("my_dmg")) > 0.0 or _hd(player.global_position, boss.global_position) < 220.0
	restoring = true
	# 让人看完它碎掉、天亮回来一点，再把桥拼回去
	get_tree().create_timer(3.6).timeout.connect(func() -> void: _restore(true, part))


func _on_retreat(why: String) -> void:
	rift_close()
	if is_instance_valid(_gate):
		_gate.queue_free()
	_shot_fn = Callable()
	_hold_raid(false)
	restoring = true
	_restore(not player.dead and why != "dead", false)


## show = 人就在桥上看着：走消融演出；不然直接放回去
func _restore(show: bool, loot: bool) -> void:
	if not bool(deck.get("armed")):
		restoring = false
		return
	var near := show and player != null and not player.dead and _hd(player.global_position, center) < 260.0
	var apply := func() -> void:
		deck.call("restore")
		_put_player()
	if not near:
		apply.call()
		_restored(loot)
		return
	var n := Restore.new()
	n.name = "Restore"
	n.cam = cam
	n.player = player
	n.apply = apply
	n.done.connect(func() -> void: _restored(loot))
	add_child(n)


func _restored(loot: bool) -> void:
	restoring = false
	_hold_raid(false)
	if not loot or player == null or player.dead or bool(bn.call("room")):      # 房间联机：遗藏由服务端发给参与的人
		return
	# 宝物落在断口西边的整桥面上
	var at: Vector3 = deck.call("at", GAP_S, 10.0)
	var sfr := level.get_node_or_null("SfRaid")
	if sfr != null and sfr.has_method("boss_loot"):
		var g: Variant = sfr.get("geo")
		if g is RefCounted:
			var sp: Dictionary = ((g as RefCounted).get("spec") as Dictionary).duplicate()
			sp["event_boss"] = {"name": "渊瞳", "at": at}
			(g as RefCounted).set("spec", sp)
		print("[sf-boss] 遗藏 %d 件" % int(sfr.call("boss_loot", at)))


## 桥回来的时候人别卡在桥身里：在桥面底下那一层 / 车里，就放到桥面上
func _put_player() -> void:
	if player == null or player.dead:
		return
	var p := player.global_position
	var q: Vector2 = deck.call("su", p)
	if q.x < float(deck.get("s0")) - 2.0 or q.x > float(deck.get("s1")) + 2.0 or absf(q.y) > 20.5:
		return
	var y: float = deck.call("deck_y", q.x)
	if p.y > y + 6.0 or p.y < y - 12.0:
		return                        # 飞在上面 / 还在海面：不用管
	var f := float(level.call("floor_at", p.x, p.z, y + 3.0))
	if p.y < f or (p.y < y - 0.1):
		var s1 := q.x
		var best := Vector3(p.x, maxf(f, y) + 0.1, p.z)
		for k in 12:
			var c: Vector3 = deck.call("at", s1 + float(k / 2) * 4.0 * (1.0 if k % 2 == 0 else -1.0), clampf(q.y, 5.0, 14.0))
			if absf(float(level.call("floor_at", c.x, c.z, c.y + 3.0)) - c.y) < 0.6:
				best = c + Vector3.UP * 0.1
				break
		player.global_position = best
		player.velocity = Vector3.ZERO
