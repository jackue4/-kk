extends "res://scripts/boss_kit/bk_director.gd"
## TB-01 东京铁塔 Boss 战的导演（设计 _tasks/tt_boss/DESIGN.md）：挂在东京铁塔关卡下（节点名 "TtBoss"），跟关卡一起删。
## 通用的（什么时候开打 / 远景锁定 / 打主角 / 倒下再起 / 脱战）在 boss_kit 的 bk_director.gd；这里是这场自己的：
## · 场心 = 塔心；登场：龙踞在大展望台上长啸 → 绕塔盘旋而下 → 扑在主角这一面的拱门口（镜头一路跟着它）；
## · 三个阶段三套天色：夜（原样带一点火气）→ 赤霞 → 瞑夜（深靛的夜，冷白的光）；三阶天上张开一个黑洞（tb_hole）、四周一圈往天上流的光（tb_veil）；
## · 断塔（tb_tower.gd）、外圈楼的断面余烬、重打时把塔和楼复原。
## main._on_player_dead 先问 level.player_died()，关卡转给这里（基类实现）。故意不写 class_name。

const TbBoss := preload("res://scripts/tt_boss/tb_boss.gd")
const TbTower := preload("res://scripts/tt_boss/tb_tower.gd")
const TbFx := preload("res://scripts/tt_boss/tb_fx.gd")
const TbLoot := preload("res://scripts/tt_boss/tb_loot.gd")      # 2026-12-15 TB-LT 打赢的遗藏
const TbEvent := preload("res://scripts/tt_boss/tb_event.gd")    # 2026-12-15 随机降临（和涩谷同一套）
const Restore := preload("res://scripts/boss_kit/bk_restore.gd")      # 2026-12-15 打完场景复原（通用）
const SH_VEIL := preload("res://shaders/tt_boss/tb_veil.gdshader")
const SH_FIRESKY := preload("res://shaders/tt_boss/tb_firesky.gdshader")
const FIRE_DIST := 3300.0        # 火云天幕那个球壳多大（比天上的黑洞远、比镜头远裁面 4000 近）
const FIRE_OPEN := 2.8           # 烧开整片天要几秒
const HOLE_DIST := 2600.0        # 天上那个黑洞离镜头多远（镜头远裁面 4000）
const HOLE_SIZE := 1150.0        # 面片半宽（米）：视界约占 3.8°，吸积盘连流光铺开二十多度
const HOLE_ELEV := 0.50          # 仰角（弧度）

## 天空着色器（shaders/tokyo_tower/tt_sky.gdshader）的颜色，按阶段
const SKY: Array = [
	{"zenith": Color(0.10, 0.045, 0.18), "upper": Color(0.30, 0.09, 0.34), "low": Color(0.72, 0.20, 0.42), "horizon": Color(1.0, 0.50, 0.44),
		"cloud_lit": Color(1.0, 0.62, 0.62), "cloud_mid": Color(0.70, 0.32, 0.58), "cloud_dark": Color(0.30, 0.14, 0.40)},
	{"zenith": Color(0.20, 0.03, 0.10), "upper": Color(0.48, 0.07, 0.14), "low": Color(0.88, 0.22, 0.16), "horizon": Color(1.0, 0.62, 0.24),
		"cloud_lit": Color(1.0, 0.72, 0.36), "cloud_mid": Color(0.86, 0.30, 0.22), "cloud_dark": Color(0.40, 0.08, 0.16)},
	{"zenith": Color(0.012, 0.014, 0.05), "upper": Color(0.04, 0.055, 0.18), "low": Color(0.10, 0.17, 0.44), "horizon": Color(0.40, 0.58, 0.98),
		"cloud_lit": Color(0.22, 0.32, 0.66), "cloud_mid": Color(0.10, 0.15, 0.40), "cloud_dark": Color(0.035, 0.05, 0.16)},
]
const STARS: Array[float] = [0.9, 0.45, 1.5]
## 关卡三渲二的明暗 / 雾色（tt_level.cel），按阶段
const CEL: Array = [
	{"shadow": Color(0.44, 0.31, 0.58), "lit": Color(0.80, 0.60, 0.86), "haze": Color(0.70, 0.30, 0.50)},
	{"shadow": Color(0.52, 0.27, 0.42), "lit": Color(1.0, 0.68, 0.64), "haze": Color(0.90, 0.32, 0.26)},
	{"shadow": Color(0.25, 0.27, 0.54), "lit": Color(0.76, 0.85, 1.0), "haze": Color(0.20, 0.30, 0.68)},
]

## 这场的取景点（基类 Focus 是给站在地上的巨像用的）：龙常在一两百米高处，人在地上时镜头硬抬头去找它会被地面顶到主角脑后，
## 所以人在地上最多按 37° 仰角算（再高就让它出画，地上的落点圈才是这时该看的），飞起来不限；蓄大招（黑洞）时盯最近的一枚日核。
class TbFocus extends Focus:
	func _cap(p: Vector3, slope := 0.75) -> Vector3:
		if player == null or not is_instance_valid(player):
			return p
		var st: int = int(player.get("st"))
		if st == Player.St.AIR or st == Player.St.FLY or st == Player.St.TAKEOFF or st == Player.St.DIVE:
			return p
		var pc: Vector3 = player.call("center")
		var h := Vector2(p.x - pc.x, p.z - pc.z).length()
		p.y = minf(p.y, pc.y + maxf(h, 6.0) * slope)
		return p

	func aim_point() -> Vector3:
		if boss != null and is_instance_valid(boss) and player != null and is_instance_valid(player):
			var cp: Variant = boss.call("core_focus", player.call("center"))
			if cp is Vector3:
				var pc: Vector3 = player.call("center")
				var v: Vector3 = cp
				var h := Vector2(v.x - pc.x, v.z - pc.z).length()
				v.y = clampf(v.y, pc.y - h * 0.5, pc.y + maxf(h, 6.0) * 0.62)
				return v
		return super()

	func frame_span() -> Array:
		if boss == null or not is_instance_valid(boss):
			return [global_position, global_position]
		var cp: Variant = boss.call("core_focus", player.call("center")) if player != null and is_instance_valid(player) else null
		if cp is Vector3:
			return [_cap((cp as Vector3) + Vector3.DOWN * 4.0), _cap((cp as Vector3) + Vector3.UP * 4.0)]
		var h: float = float(boss.get("height"))
		var b := boss.global_position
		# 一阶它就悬在主角面前的半空：低点报到头顶（镜头只抬到这个点进画面为止 = 整条龙刚好都在画面里），不然人在地上只看得见它的脚
		if int(boss.get("phase")) == 0:
			# 报得比头顶再高一点：龙头落在血条底下一点，不顶出画面。
			# 不能靠把镜头抬得更高来解决（抬过 0.15 弧度镜头就被地面顶到主角脑后）——龙悬多远多高是按这个取景定的（tb_boss.DUEL_R / DUEL_ALT）
			var top := _cap(b + Vector3.UP * h * 1.15)
			return [top, top]
		return [_cap(b + Vector3.UP * h * 0.15), _cap(b + Vector3.UP * h * 0.9)]


## 归墟蓄满时的天 / 明暗（按蓄了多少从三阶那套往这套走）：黑洞越来越亮，整个场子被照成冷白
const SKY_BLAZE := {"zenith": Color(0.03, 0.05, 0.17), "upper": Color(0.12, 0.20, 0.52), "low": Color(0.36, 0.52, 0.96), "horizon": Color(0.86, 0.94, 1.0),
		"cloud_lit": Color(0.62, 0.74, 1.0), "cloud_mid": Color(0.30, 0.42, 0.82), "cloud_dark": Color(0.10, 0.14, 0.38)}
const CEL_BLAZE := {"shadow": Color(0.22, 0.24, 0.56), "lit": Color(0.93, 0.97, 1.0), "haze": Color(0.46, 0.60, 1.0)}

var tower: Node3D = null
## 2026-12-15 改成随机降临的活动（tb_event.gd）：什么时候允许开打 + 顶部倒计时播报都归它
var event: Node = null
var _ult_k := 0.0
## 演出镜头（几个固定机位，过场级的才用：登场的近景、断塔、张开黑洞；主角照样能动，倒下 / 脱战立刻还镜头）
var _shot_fn := Callable()       # (t) -> [机位, 看哪, 视野]
var _shot_t := 0.0
var _shot_len := 0.0
var _bars: Control = null        # 上下黑边
var _bars_k := 0.0
var _sky_orig := {}
var _sky_cur := {}
var _star_orig := 1.0
var _star_cur := 1.0
var _cel_orig := {}
var _stage := -1                 # 现在的天色是哪一阶的（-1 = 关卡原样）
var _sky_busy := false
## 天上的黑洞（一张很远的面片，每帧摆到镜头的固定方位上）+ 四周的流光幕
var _hole: MeshInstance3D = null
var _hole_mat: ShaderMaterial = null
var _hole_on := false
var _hole_age := -1.0            # 张开后过了几秒（< 0 = 还在等）
var _hole_k := 0.0               # 在不在（收场时 1 → 0）
var _hole_kick := 0.0            # 一下一下的胀缩（炸开 / 日核碎）
var _hole_dir := Vector3(-0.5, 0.48, -0.72)
var _veil: MeshInstance3D = null
var _veil_mat: ShaderMaterial = null
var _veil_k := 0.0
# 二阶的火云天幕（龙对天喷的光柱把天烧开；三阶黑洞张开时再被烧掉）
var _fire: MeshInstance3D = null
var _fire_mat: ShaderMaterial = null
var _fire_on := false
var _fire_age := 0.0
var _fire_dir := Vector3.UP
var _fire_out := -1.0            # 退场烧了几秒（< 0 = 没在退）
var _fire_out_len := 3.0
var _fire_glow := 1.0
var _fire_beam := 0.0            # 光柱还要打几秒（天眼更亮）
var _intro_t0 := 0.0


func _init() -> void:
	boss_script = TbBoss
	wake_delay = 3.0
	wake_r = 100.0
	flee_r = 460.0
	retry = 8.0
	lock_zoom = 26.0
	lock_zoom_high = 34.0
	intro_len = 8.9
	selftest_flag = "--ttb"
	room_id = "zhuyin"
	room_boss = "res://scripts/boss_kit/room_dragon.gd"
	selftest_path = "res://scripts/tt_boss/tb_selftest.gd"


func _ready() -> void:
	if level == null:
		level = get_parent()
	var tp: Vector3 = level.get("tower_pos")
	center = Vector3(tp.x, tp.y, tp.z)
	super()
	var f := TbFocus.new()
	f.player = player
	f.name = "TbFocus"
	add_child(f)
	_focus.queue_free()
	_focus = f
	tower = TbTower.new()
	tower.name = "Tower"
	add_child(tower)
	tower.call("setup", level, self, mobile)
	event = TbEvent.new()
	event.name = "BossEvent"
	event.set("dir", self)
	add_child(event)


func _event_allows() -> bool:
	return event == null or bool(event.call("allows"))


## 只有降临窗口里才自己开打（自检 auto 关着、直接调 start()，不经过这里）
func _can_start() -> bool:
	return _event_allows() and super()


## 下一次降临的预警开始：上一场打断的塔、拆掉的楼复原
func event_clear() -> void:
	_arena_reset()


## 龙一开始踞在大展望台上、主角这一面
func _pick_spot() -> Vector3:
	var d := BkBoss._flat(player.global_position - center) if player != null else Vector3.RIGHT
	return Vector3(center.x + d.x * 17.0, center.y + 160.0, center.z + d.z * 17.0)


## 房间联机中途加入：登场的钟跟龙走，基类只跳它自己的节拍会从头演一遍；天色和断塔也按阶段直接摆好
func net_start(spot: Vector3, max_hp_v: float, late: bool, hp_v: float, phase_v: int) -> void:
	if state == D.INTRO or state == D.FIGHT:
		return
	super(spot, max_hp_v, late, hp_v, phase_v)
	if not late or state != D.INTRO or not bool(bn.call("room")):
		return
	_fired["dive"] = true
	_intro_t0 = float(boss.get("_t")) + 0.05 - intro_len
	TbFx.prewarm(_spot)
	if phase_v == 1:
		sky_ignite(Vector3(-0.45, 0.78, 0.43), 0.0, true)
		boss.set("sky_lit", true)
	elif phase_v >= 2:
		boss.set("heat_goal", 1.0)
		boss.set("tower_cut", true)
		tower_cut_end(Vector3.RIGHT, true)


func _intro_tick(_dt: float) -> void:
	# 演出的钟跟龙自己的战斗时钟走（帧率低 / 顿帧时龙的钟慢，镜头、题名、开打都等它飞到位）
	if _fired.has("rise") and boss != null and is_instance_valid(boss):
		_st = 0.05 + float(boss.get("_t")) - _intro_t0
	if _once("rise", 0.05):
		boss.call("intro_begin", _spot)
		_intro_t0 = float(boss.get("_t"))
		if engaged:
			# 第一个机位：贴着大展望台的近景，看它昂首喷火（之后切回基类那个「主角身后仰看」的机位，跟着它俯冲、掠过、兜回来）
			var out := BkBoss._flat(_spot - center)
			var eye := _spot + out * 62.0 + out.cross(Vector3.UP) * 30.0 + Vector3.UP * -4.0
			_shot(func(t: float) -> Array:
				var to: Vector3 = _spot + Vector3.UP * (20.0 + 3.0 * t)
				return [eye + out * -5.0 * t, to, 56.0], 1.95)
	if _once("roar", 0.6) and cam != null and engaged:
		cam.add_trauma(0.5)
	if _once("dive", 1.95) and engaged:
		# 第二个机位：跟拍它贴着塔身盘旋俯冲 —— 镜头在它外侧（比它离塔远）、略靠前，塔在它身后飞快地掠过去；
		# 它绕到塔脚改平时切回「主角身后仰看」，看它低空兜过来、在面前刹住
		var st := {"eye": Vector3.INF, "t": 0.0}
		_shot(func(t: float) -> Array:
			var bc: Vector3 = boss.call("body_center")
			var th := atan2(bc.z - center.z, bc.x - center.x) + 0.34 * float(boss.get("_orb_dir"))
			var r := _hd(bc, center) + 52.0
			var want := Vector3(center.x + cos(th) * r, bc.y + 9.0, center.z + sin(th) * r)
			want.y = maxf(want.y, _gy(want.x, want.z) + 5.0)
			var e: Vector3 = st["eye"]
			var dt := clampf(t - float(st["t"]), 0.0, 0.1)
			st["t"] = t
			e = want if not e.is_finite() else e.lerp(want, 1.0 - exp(-5.0 * dt))
			st["eye"] = e
			return [e, bc, 58.0], 2.75)
	if _once("title", 7.1) and engaged:
		hud.call("intro")
	if _once("cine_off", 8.1):
		_cine_goal = 0.0
		# 交回镜头：先替玩家把视角抬到龙身上（它悬在半空，平视看不见）
		if cam != null and engaged and boss != null and is_instance_valid(boss):
			var ld: Vector3 = ((_focus.call("frame_span") as Array)[0] as Vector3) - player.center()
			var lh := Vector2(ld.x, ld.z).length()
			if lh > 1.0:
				cam.yaw = atan2(-ld.x, -ld.z)
				cam.pitch = clampf(atan2(ld.y, lh) - 0.5, -0.2, 0.6)


func _process(delta: float) -> void:
	super(delta)
	var dt := minf(delta, 0.1)
	var want := -1
	if (state == D.INTRO or state == D.FIGHT) and boss != null and is_instance_valid(boss) and bool(boss.call("alive")):
		want = clampi(int(boss.get("phase")), 0, 2)
		if want == 1 and not _fire_on:
			want = 0             # 二阶的天色等光柱把天烧开了再换（转场头两秒还是原来的天）
	if want != _stage:
		_stage = want
		_sky_busy = true
	if want < 0:
		_ult_k = 0.0
	if _sky_busy:
		_tick_sky(dt)
	_tick_hole(dt)
	_tick_fire(dt)


# ====================================================================
# 演出镜头
# ====================================================================

func _shot(fn: Callable, sec: float) -> void:
	_shot_fn = fn
	_shot_t = 0.0
	_shot_len = sec


func _tick_cine(dt: float) -> void:
	if _shot_fn.is_valid():
		_shot_t += dt
		var live := cam != null and engaged and boss != null and is_instance_valid(boss) and player != null and not player.dead
		if not live or _shot_t >= _shot_len:
			_shot_fn = Callable()
			_cine_goal = 1.0 if state == D.INTRO and live else 0.0
		else:
			var r: Array = _shot_fn.call(_shot_t)
			var eye: Vector3 = r[0]
			var to: Vector3 = r[1]
			_cine_xf = Transform3D(Basis.looking_at((to - eye).normalized(), Vector3.UP), eye)
			_cine = move_toward(_cine, 1.0, dt / 0.45)
			cam.cine_xf = _cine_xf
			cam.cine_fov = float(r[2])
			cam.cine_k = _cine * _cine * (3.0 - 2.0 * _cine)
			_tick_bars(dt, true)
			return
	super(dt)
	_tick_bars(dt, state == D.INTRO and _cine_goal > 0.0)


## 上下两条黑边（演出镜头时收进来）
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
			_bars.draw_rect(Rect2(0.0, 0.0, sz.x, h), Color(0.04, 0.015, 0.05))
			_bars.draw_rect(Rect2(0.0, sz.y - h, sz.x, h), Color(0.04, 0.015, 0.05)))
	_bars.visible = _bars_k > 0.001
	_bars.queue_redraw()


## 断塔的机位：从主角这一侧、塔外一百来米的地面仰看断口，光炮横着切过去、上半截歪下来；
## 接着切到塔下仰看龙飞上断塔、头顶张开黑洞（cine_ult 叫了之后再留 2.5 秒，镜头跟着抬上去把洞收全）
func cine_cut(beam: float) -> void:
	if not engaged or cam == null or player == null or player.dead:
		return
	var pp := player.global_position
	var out := BkBoss._flat(pp - center)
	var d := clampf(_hd(pp, center), 40.0, 110.0)
	var side := out.cross(Vector3.UP)
	var eye_a := center + out * maxf(d + 26.0, 104.0) + side * 16.0
	eye_a.y = _gy(eye_a.x, eye_a.z) + 5.0
	var eye_b := center + out * 80.0 - side * 10.0
	eye_b.y = _gy(eye_b.x, eye_b.z) + 2.5
	var len_a := 0.5 + beam + 3.3
	var st := {"k": 0.0, "t": 0.0}
	_shot(func(t: float) -> Array:
		if t < len_a:
			var u := t / len_a
			st["t"] = t
			return [eye_a - out * 7.0 * u, center + Vector3.UP * lerpf(122.0, 96.0, u * u * (3.0 - 2.0 * u)), 66.0]
		# 第二个镜头：塔下仰看龙；它头顶的黑洞一张开，镜头跟着抬上去把整个洞收进来
		var dt := clampf(t - float(st["t"]), 0.0, 0.1)
		st["t"] = t
		var to: Vector3 = boss.call("body_center")
		st["k"] = move_toward(float(st["k"]), 1.0 if float(boss.get("ult_left")) > 0.0 else 0.0, dt * 1.7)
		var kk := float(st["k"])
		kk = kk * kk * (3.0 - 2.0 * kk)
		var sp: Vector3 = boss.call("sun_pos")
		return [eye_b, (to + Vector3.UP * 14.0).lerp(to.lerp(sp, 0.62), kk), lerpf(62.0, 70.0, kk)], len_a + 7.0)


func cine_ult() -> void:
	if _shot_fn.is_valid():
		_shot_len = minf(_shot_len, _shot_t + 2.5)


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
	var cel: Variant = level.get("cel")
	if _sky_orig.is_empty():
		for k: String in (SKY[0] as Dictionary):
			_sky_orig[k] = _v3c(sm.get_shader_parameter(k) if sm != null else null, (SKY[0] as Dictionary)[k])
			_sky_cur[k] = _sky_orig[k]
		var sv: Variant = sm.get_shader_parameter("star_k") if sm != null else null
		_star_orig = float(sv) if sv != null else 1.0
		_star_cur = _star_orig
		if cel is Dictionary:
			for k: String in (CEL[0] as Dictionary):
				_cel_orig[k] = (cel as Dictionary)[k]
	var k1 := 1.0 - exp(-dt / (1.1 if _stage >= 0 else 2.0))
	var far := 0.0
	var sky_to: Dictionary = SKY[_stage] if _stage >= 0 else _sky_orig
	var bz := _ult_k * _ult_k if _stage >= 0 else 0.0
	for k: String in _sky_cur:
		var to: Color = (sky_to[k] as Color).lerp(SKY_BLAZE[k], bz)
		var c: Color = (_sky_cur[k] as Color).lerp(to, k1)
		far = maxf(far, absf(c.r - to.r) + absf(c.g - to.g) + absf(c.b - to.b))
		_sky_cur[k] = c
		if sm != null:
			sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b))
	_star_cur = lerpf(_star_cur, STARS[_stage] if _stage >= 0 else _star_orig, k1)
	if sm != null:
		sm.set_shader_parameter("star_k", _star_cur)
	if cel is Dictionary:
		var cd: Dictionary = cel
		var cel_to: Dictionary = CEL[_stage] if _stage >= 0 else _cel_orig
		for k: String in cel_to:
			cd[k] = (cd[k] as Color).lerp((cel_to[k] as Color).lerp(CEL_BLAZE[k], bz), k1)
	if far < 0.004:
		_sky_busy = false


## 天上的黑洞张开：dir = 它在哪个方位（水平方向），delay 秒后开始；quick = 自检直接摆成张好的样子
func hole_open(dir: Vector3, delay := 0.0, quick := false) -> void:
	var f := BkBoss._flat(dir)
	_hole_dir = (f * cos(HOLE_ELEV) + Vector3.UP * sin(HOLE_ELEV)).normalized()
	_hole_on = true
	_hole_age = 99.0 if quick else -delay
	_hole_k = 1.0
	_hole_kick = 0.0


func hole_close() -> void:
	_hole_on = false


## 四周流光幕的网格：一个没盖的圆筒（半径 1、高 1，底在 y = 0），UV.x 绕一圈、UV.y 0 顶 … 1 底
static func _veil_mesh() -> ArrayMesh:
	var n := 72
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		vs.append(Vector3(cos(a), 1.0, sin(a)))
		vs.append(Vector3(cos(a), 0.0, sin(a)))
		uv.append(Vector2(float(i) / float(n), 0.0))
		uv.append(Vector2(float(i) / float(n), 1.0))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 1, k + 1, k + 2, k + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _tick_hole(dt: float) -> void:
	if not _hole_on and _hole_k <= 0.0:
		if _hole != null:
			_hole.visible = false
		if _veil != null:
			_veil.visible = false
		return
	if _hole == null:
		_hole_mat = TbFx.hole_mat(false)
		_hole_mat.render_priority = 2
		_hole = MeshInstance3D.new()
		_hole.mesh = TbFx.quad2()
		_hole.material_override = _hole_mat
		_hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hole.top_level = true
		_hole.extra_cull_margin = 16000.0
		add_child(_hole)
		_veil_mat = ShaderMaterial.new()
		_veil_mat.shader = SH_VEIL
		_veil_mat.set_shader_parameter("noise_tex", TbFx.NOISE)
		_veil_mat.render_priority = -2
		_veil = MeshInstance3D.new()
		_veil.mesh = _veil_mesh()
		_veil.material_override = _veil_mat
		_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_veil.top_level = true
		_veil.extra_cull_margin = 16000.0
		add_child(_veil)
		_veil.global_transform = Transform3D(Basis.from_scale(Vector3(1700.0, 1500.0, 1700.0)), Vector3(center.x, center.y - 140.0, center.z))
	if _hole_on:
		_hole_age += dt
		_hole_k = 1.0
	else:
		_hole_k = move_toward(_hole_k, 0.0, dt / 1.4)
	_hole_kick = move_toward(_hole_kick, 0.0, dt * 0.9)
	var age := maxf(_hole_age, 0.0)
	var shown := _hole_age >= 0.0
	_hole.visible = shown
	_veil.visible = shown
	if not shown:
		return
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	# 大小：张开时先冲大再缩回（2.4 秒）；蓄归墟时慢慢胀；炸开 / 日核碎时胀一下再缩回；收场时缩成一个点
	var sc := HOLE_SIZE * TbFx.pop(age / 2.4) * (1.0 + 0.30 * _ult_k * _ult_k) * (1.0 + 0.016 * sin(_t * 0.9))
	sc *= 1.0 + 0.5 * sin(clampf(_hole_kick, 0.0, 1.0) * PI)
	sc *= lerpf(0.05, 1.0, _hole_k * _hole_k)
	var pos := c3.global_position + _hole_dir * HOLE_DIST
	_hole.global_transform = Transform3D(Basis.looking_at(-_hole_dir, Vector3.UP).scaled(Vector3.ONE * sc), pos)
	_hole_mat.set_shader_parameter("k", minf(clampf(age / 1.7, 0.0, 1.0), _hole_k))
	_hole_mat.set_shader_parameter("wave", age * 0.8)
	_hole_mat.set_shader_parameter("t", _t)
	_hole_mat.set_shader_parameter("power", 1.0 + 1.3 * _ult_k + 1.2 * sin(clampf(_hole_kick, 0.0, 1.0) * PI))
	_veil_k = move_toward(_veil_k, 1.0 if _hole_on and age > 0.8 else 0.0, dt / 2.5)
	_veil_mat.set_shader_parameter("k", _veil_k)
	_veil_mat.set_shader_parameter("t", _t)
	_veil_mat.set_shader_parameter("power", 1.0 + 1.2 * _ult_k)
	_veil_mat.set_shader_parameter("toward", fposmod(atan2(_hole_dir.z, _hole_dir.x) / TAU, 1.0))


# ====================================================================
# 火云天幕
# ====================================================================

## 光柱打上天了：从 dir 那一点把天烧开（beam = 光柱还要打几秒）；quick = 自检直接摆成烧完的样子
func sky_ignite(dir: Vector3, beam := 0.0, quick := false) -> void:
	_fire_dir = dir.normalized()
	_fire_on = true
	_fire_age = FIRE_OPEN if quick else 0.0
	_fire_out = -1.0
	_fire_beam = beam
	_sky_busy = true
	if cam != null and engaged and not quick:
		cam.add_trauma(0.45)
		cam.fov_punch(4.0)


## 火云天幕退场：从 dir 那边烧掉，len 秒
func sky_quench(dir: Vector3, len := 3.0) -> void:
	if not _fire_on or _fire_out >= 0.0:
		return
	_fire_out = 0.0
	_fire_out_len = len
	if _fire_mat != null:
		_fire_mat.set_shader_parameter("out_dir", dir.normalized())


## 天眼在哪个方向（天火从那边落下来）
func fire_dir() -> Vector3:
	return _fire_dir


func _tick_fire(dt: float) -> void:
	if not _fire_on:
		if _fire != null:
			_fire.visible = false
		return
	if _fire == null:
		_fire_mat = ShaderMaterial.new()
		_fire_mat.shader = SH_FIRESKY
		_fire_mat.set_shader_parameter("noise_tex", TbFx.NOISE)
		_fire_mat.set_shader_parameter("lite", 1.0 if mobile else 0.0)
		_fire_mat.render_priority = -3
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 32
		sm.rings = 16
		_fire = MeshInstance3D.new()
		_fire.mesh = sm
		_fire.material_override = _fire_mat
		_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fire.top_level = true
		_fire.extra_cull_margin = 16000.0
		add_child(_fire)
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	_fire_age += dt
	_fire_beam = maxf(_fire_beam - dt, 0.0)
	if _fire_out >= 0.0:
		_fire_out += dt
		if _fire_out >= _fire_out_len:
			_fire_on = false
			_fire_out = -1.0
			_fire.visible = false
			return
	_fire.visible = true
	_fire.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * FIRE_DIST), c3.global_position)
	var u := clampf(_fire_age / FIRE_OPEN, 0.0, 1.0)
	_fire_glow = lerpf(_fire_glow, 1.9 if _fire_beam > 0.0 else 1.0, 1.0 - exp(-3.0 * dt))
	_fire_mat.set_shader_parameter("k", 1.0 - (1.0 - u) * (1.0 - u))       # 一开始窜得快，越往天边越慢
	_fire_mat.set_shader_parameter("out_k", clampf(_fire_out / _fire_out_len, 0.0, 1.0) if _fire_out >= 0.0 else 0.0)
	_fire_mat.set_shader_parameter("hit_dir", _fire_dir)
	_fire_mat.set_shader_parameter("cam_pos", c3.global_position)
	_fire_mat.set_shader_parameter("t", _t)
	_fire_mat.set_shader_parameter("glow", _fire_glow)


## 一转二的机位：主角身后贴地仰看 —— 龙、它嘴里那道光柱、光柱打着的那片天都在画面里，看着天被烧开
func cine_sky(sec: float) -> void:
	if not engaged or cam == null or player == null or player.dead or boss == null or not is_instance_valid(boss):
		return
	var pc := player.center()
	var bc0: Vector3 = boss.call("body_center")
	var back := BkBoss._flat(pc - bc0)
	var eye := pc + back * 13.0 + back.cross(Vector3.UP) * 6.5 + Vector3.UP * 1.0
	eye.y = maxf(eye.y, _gy(eye.x, eye.z) + 1.2)
	_shot(func(t: float) -> Array:
		var bc: Vector3 = boss.call("body_center")
		var u := clampf((t - 0.5) / 1.6, 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		var far := eye + _fire_dir * 400.0
		return [eye, (bc + Vector3.UP * 10.0).lerp(far, 0.55 * u), lerpf(60.0, 74.0, u)], sec)


# ====================================================================
# Boss 那边叫的
# ====================================================================

## 光炮开始切塔
func tower_cut_begin(_from: Vector3, dur: float) -> void:
	if tower != null:
		tower.call("cut_begin", dur)


## 切完：塔的上半截朝 dir 倒下去；天上黑洞张开（主角隔着塔看过去的那片天，偏开塔倒的那一边）；外圈楼的断面开始发红
func tower_cut_end(dir: Vector3, quick := false) -> void:
	if tower != null:
		tower.call("cut_end", dir, quick)
	var out := BkBoss._flat(player.global_position - center) if player != null else Vector3.BACK
	var fall := BkBoss._flat(dir)
	var side := 1.0 if out.cross(fall).y > 0.0 else -1.0
	hole_open((-out).rotated(Vector3.UP, 0.62 * side), 0.5, quick)
	if quick:
		_fire_on = false
		_fire_out = -1.0
	else:
		sky_quench(_hole_dir, 3.2)          # 火云天幕从黑洞那边被吸走 / 烧掉
	if level.has_method("dk_ember"):
		level.call("dk_ember", Color(1.0, 0.45, 0.12), 1.0)


## 大招的黑洞蓄到几成了（0 ~ 1，Boss 每帧报；炸完 / 被打断报 0）：天光跟着亮
func ult_k(k: float) -> void:
	if absf(k - _ult_k) > 0.002:
		_ult_k = k
		_sky_busy = true


## 黑洞炸开（归墟）
func nova(_sp: Vector3) -> void:
	_hole_kick = 1.0
	if cam != null and engaged:
		cam.fov_punch(6.0)


## a → b 被倒下来的塔挡住没有（大招的黑洞照不照得到）
func los_blocked(a: Vector3, b: Vector3) -> bool:
	return tower != null and bool(tower.call("blocks", a, b))


func _on_won() -> void:
	# 2026-12-15 打赢先把断塔和拆掉的楼放回去（boss_kit/bk_restore.gd，撤离那套消融），遗藏等复原完再爆：先爆的话会被长回来的楼 / 塔脚埋住。
	# 全图都看得见铁塔，所以人在图里哪儿都演。遗藏联机每人各爆一份，只给参与的：打出过伤害，或者倒下时人在 220 米内（同涩谷 cb_director）
	var b_ok := boss != null and is_instance_valid(boss) and player != null
	var mine := b_ok and (float(boss.get("my_dmg")) > 0.0 or _hd(player.global_position, boss.global_position) < 220.0)
	var at: Vector3 = boss.global_position if b_ok else center
	var nm := str(boss.get("boss_name")) if b_ok else ""
	Restore.after_fight(self, {"center": center, "near": 900.0, "apply": _arena_reset, "after": func() -> void: _drop_loot(mine, at, nm)})
	hole_close()
	sky_quench(Vector3.UP, 2.5)
	if level.has_method("dk_ember"):
		level.call("dk_ember", Color(1.0, 0.45, 0.12), 0.0)


## 2026-12-15 TB-LT 打赢：倒下的地方爆一地遗藏（tb_loot.gd）
func _drop_loot(mine: bool, at: Vector3, nm: String) -> void:
	if bool(bn.call("room")):
		return      # 房间联机：遗藏由服务端发给参与的人
	if not mine or player == null:
		return
	var q := Restore.open_near(level, at)
	var n := TbLoot.new()
	n.name = "TbLoot"
	n.level = level
	n.player = player
	n.cam = cam
	n.mobile = mobile
	level.add_child(n)
	n.drop(q if q.is_finite() else at, nm)


## 退场（主角倒下 / 跑远）：塔和楼复原，下一场从头来
func _on_retreat(_why: String) -> void:
	hole_close()
	sky_quench(Vector3.UP, 1.6)
	_arena_reset()


func _arena_reset() -> void:
	if tower != null:
		tower.call("reset")
	if level.has_method("dk_reset"):
		level.call("dk_reset")
	if level.has_method("dk_ember"):
		level.call("dk_ember", Color(1.0, 0.45, 0.12), 0.0)
