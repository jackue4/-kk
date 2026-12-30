extends "res://scripts/tt_boss/tb_dragon.gd"
## TB-01 东京铁塔 Boss「烛阴 · 焚塔龙皇」（设计 _tasks/tt_boss/DESIGN.md）。身体（模型 / 飞行 / 骨骼）在 tb_dragon.gd，这里是它自己的：
## 配置、三阶段的站位、全部招式、大招「衔烛·归墟」、两次转场、破绽、击败。
## 招式的 dmg = 扣主角气血条的点数（满 100）；时间都是 Boss 自己的战斗时钟（顿帧时一起停）。
## 故意不写 class_name：const TbBoss := preload("res://scripts/tt_boss/tb_boss.gd")。

const TbFx := preload("res://scripts/tt_boss/tb_fx.gd")

const FIRE := Color(1.0, 0.56, 0.16)
const CRIMSON := Color(0.95, 0.2, 0.3)
const REALM_LO := 4              # 领域者
const REALM_HI := 6              # 规则者
const P1_ALT := 1.5              # 贴地出招时原点离地（脚离地 8 米上下、头顶 30 米出头）
const DUEL_R := 64.0             # 一阶：悬在离主角这么远的半空（和 DUEL_ALT 一起按「人站在地上、镜头几乎不用抬就能看全整条龙」定的）
const DUEL_ALT := 9.0            # 一阶：原点最低离地（脚离地 15 米上下）；主角飞高了跟着升
const DUEL_TOP := 30.0           # 一阶：跟着主角升，原点最高离地这么多（身子中段 45 米、头顶 60 米出头）
const HUNT_ALT := 30.0           # 三阶：缠着主角绕时原点离地的下限 / 上限
const HUNT_TOP := 46.0
const BODY_MID := 15.0           # 原点到身子中段（主角锁定打的那一带）大约多高
const FLY_CEIL := 84.0           # 限高（负责人 2026-12-15：打着打着会飞很高）：开打以后原点最高离塔脚这么多，哪一招的航线都压在这以下。
                                 # 只有踞塔流星（落在 160 米的大展望台上）和转阶段 / 大招的演出不受限
const TOWER_KEEP := 54.0         # 一阶悬停离塔心至少这么远（塔底半宽 44）
const BREATH_REACH := 105.0
const BREATH_SPD := 95.0

var tower := Vector3.ZERO        # 塔心（地面）
var tower_ang := -0.9676         # 塔转了多少（四个拱门朝 tower_ang + k × 90°）
var _moving_court := false       # 正在闪身换位（这时不想招）
var _dash_ready := false         # 一阶：上一招刚打完（下一口气里定这次待在哪）
var _duel_anchor := Vector3.INF   # 一阶：现在悬停的那一点（钉在世界里，不跟着主角每一步挪）
var _duel_still := 0             # 一阶：连着几招没挪过窝了
var _duel_h := DUEL_ALT          # 一阶：现在悬多高（原点离地）
const P1_LUNGE: Array[String] = ["slam", "tail", "rush"]      # 一阶里整条龙冲过来的那几招
var sky_lit := false             # 二阶的火云天幕烧开了没有
var _sky_t := 3.0                # 二阶：下一颗天火还有几秒
var _sky_n := 0
var _zones: Array = []           # 地上烧着的：[a, b, r, 到几时]
var _zone_n := 0
var _spin_left := 0.0            # 龙尾回旋：还要转多少
var _spin_w := 0.0
var _br := {}                    # 吐息进行中的参数
var _jet: Node3D = null          # 吐息的那股喷流（招被打断要收掉）
var _jet_end := Vector3.ZERO
var _has_solid := false
var _atk_tick := Callable()      # 这一招每帧要跑的（(dt) -> void）
var _orb_dir := 1.0              # 二阶绕塔的方向
var _hunt_a := 0.0               # 三阶绕着主角转到哪了
var deck_y := 160.0              # 大展望台顶面（离塔脚）
var cut_y := 120.0               # 三阶把塔从这个高度熔断
var tower_cut := false
var cores_left := 0              # 大招：还剩几枚日核
var _cores: Array = []           # [BkPart, 画面节点, 光束节点]
var _sun: Node3D = null
var _ult_t := 0.0
var _trail_t := 0.0


func _init() -> void:
	boss_name = "烛阴"
	snd_roar = "boss_td_roar"
	snd_die = "boss_td_die"
	snd_ult = "boss_td_hole_loop"
	boss_title = "衔火照夜 · 焚塔龙皇"
	eng_tag = "BOSS // TOKYO TOWER"
	height = MODEL_H * SCALE
	hp_base = 26000.0
	phase_at = [0.68, 0.34]
	phase_names = ["一阶 · 凌空", "二阶 · 焚城", "三阶 · 瞑夜"]
	speed = [0.85, 1.08, 1.12]
	gap = [2.4, 0.8, 0.8]       # 一阶慢（一招一招看得清、招与招之间有空档），二阶起才连着压
	turn = [0.9, 1.3, 1.7]
	roam = 320.0
	approach = 1.0e9
	push_r = 0.62
	push_h = 2.5
	body_r = 0.8
	anim = {"idle": A_HOVER, "walk": A_FLY, "hurt": A_HURT, "down": A_LAND, "roar": A_LAND}
	pip_parts = ["wing_l", "wing_r"]
	col_main = FIRE
	col_alt = CRIMSON
	fx_palette = {
		"core": Color(1.0, 0.97, 0.82), "body": Color(1.0, 0.5, 0.1), "deep": Color(0.92, 0.14, 0.1), "ink": Color(0.26, 0.03, 0.1),
		"hot": Color(1.0, 0.95, 0.7), "c_lit": Color(1.0, 0.78, 0.3), "c_mid": Color(0.95, 0.35, 0.1), "c_dark": Color(0.4, 0.06, 0.1),
	}


func _ready() -> void:
	super()
	TbFx.setup(mobile)
	_has_solid = level != null and level.has_method("solid_at")
	if level != null:
		var tp: Variant = level.get("tower_pos")
		if tp is Vector3:
			tower = tp
		var data: Variant = level.get("data")
		if data is Object:
			var meta: Variant = (data as Object).get("meta")
			if meta is Dictionary and (meta as Dictionary).has("tower"):
				tower_ang = float(((meta as Dictionary)["tower"] as Dictionary).get("ang", tower_ang))


func _exit_tree() -> void:
	TbFx.clear()


## 血量按主角段位，夹在领域者 ~ 规则者之间（这关就是给这个段位打的）
func setup_hp(realm: int) -> void:
	super(clampi(realm, REALM_LO, REALM_HI))


func moves() -> Array[String]:
	return ["slam", "tail", "breath", "lob", "feathers", "rush", "strafe", "dive", "perch", "barrage", "swoop", "ring", "rend", "ray", "pillars"]


func _weights(d: float, alt: float) -> Dictionary:
	var opts := {}
	match phase:
		0:
			# 全在半空里打：主角在地上还是在天上，每一招都够得着。
			# 节奏：以原地放的招为主（吐息 / 流火 / 金翎）；整条龙冲过来的招（爪 / 尾 / 撞）不连着出——冲一次，至少隔一招原地的
			if d < 120.0:
				opts["breath"] = 2.4
			opts["lob"] = 2.2
			opts["feathers"] = 2.2
			if not P1_LUNGE.has(_last_atk) and _last_atk != "" and not _tgt_over():        # 开场第一招也是原地的
				if d < 110.0:
					opts["slam"] = 2.2
					opts["tail"] = 1.6
				opts["rush"] = 1.5
		1:
			opts["strafe"] = 2.6
			opts["dive"] = 2.2
			opts["barrage"] = 2.4
			if not _tgt_over():
				opts["swoop"] = 2.6
			else:
				opts["feathers"] = 2.4        # 主角躲到限高以上：换成追得上天的招，别让他在上面白看
				opts["lob"] = 2.0
			opts["ring"] = 2.6
			if not tower_cut:
				opts["perch"] = 1.8
		_:
			if not _tgt_over():
				opts["rend"] = 2.8
			opts["ray"] = 2.6
			opts["pillars"] = 2.2
			opts["strafe"] = 1.5
			opts["dive"] = 1.7
			opts["barrage"] = 1.8
			opts["ring"] = 1.5
			opts["feathers"] = 1.2
			opts["lob"] = 1.0
	return opts


## 主角飞到限高以上、整条龙扑过去也够不着了：这时候不出贴身的招（扑空很傻），只用打得到的（吐息 / 弹幕 / 地面招）
func _tgt_over() -> bool:
	return tgt_pos().y - tower.y > FLY_CEIL + 4.0


## 现在限不限高：平常飞和出招都限；踞塔流星、登场 / 转阶段 / 大招 / 倒地 / 死的演出不限
func _ceil_on() -> bool:
	if state != S.IDLE and state != S.MOVE and state != S.ATTACK:
		return false
	return not (state == S.ATTACK and atk == "perch") and not _on_deck()


func _process(delta: float) -> void:
	f_ceil_y = (tower.y + FLY_CEIL) if _ceil_on() else INF
	super(delta)
	if state == S.DORMANT:
		return
	var dt := Combat.cdt(delta)
	TbFx.set_hot(heat_goal > 0.5)
	_tick_zones(dt)
	_tick_trail(dt)
	_tick_skyfire(dt)
	if state == S.SHIFT and _atk_tick_shift.is_valid():
		_atk_tick_shift.call(dt)


# ====================================================================
# 登场（导演的演出调）：踞在大展望台上长啸 → 纵身跃下、贴着塔身俯冲 → 贴地改平、从主角眼前横掠过去（身后拖一道火）→
# 拉起来兜一个弯 → 在主角面前的半空张翼刹住、迎面一啸。全程身子跟着航线转、过弯侧倾
# ====================================================================

func intro_begin(at: Vector3) -> void:
	_duel_anchor = Vector3.INF
	_duel_still = 0
	_duel_h = DUEL_ALT
	sky_lit = false
	_sky_t = 3.0
	_sky_n = 0
	rise(at)
	TbFx.prewarm(at)
	landed = true
	auto_anim = false
	f_face = 0
	look_goal = 0.0
	_hold(A_LAND, 2.2)
	_at(0.5, func() -> void:
		jaw_goal = 1.0
		thr_goal = 1.0
		neck_pitch_add = 0.75
		wing_lift_goal = 0.55
		Sfx.play("boss_td_roar", 3.0)
		var st := {"em": 0.0}
		BkFx.run(1.3, func(_nd: Node3D, _t2: float, dt: float) -> void:
			var em := float(st["em"]) + dt * (10.0 if TbFx.lite else 24.0)
			var mouth := mouth_pos()
			var md := (mouth_dir() * 0.5 + Vector3.UP).normalized()
			while em >= 1.0:
				em -= 1.0
				TbFx.puff(mouth + md * 2.0, md * randf_range(70.0, 95.0) + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0)), randf_range(0.7, 1.0),
						2.6, randf_range(7.0, 10.0), randf_range(0.6, 1.0), 1.8, 0.4, 0.0)
			st["em"] = em))
	_at(1.4, _intro_plan)
	_at(1.9, _intro_fly)


const INTRO_FLY := 5.3
var _intro_pts: Array[Vector3] = []


## 起跳前半秒：定好航线，身子先转到起飞的方向上（长啸还没收，头还仰着）
func _intro_plan() -> void:
	var p0 := global_position
	var P := tgt_pos() if tgt() != null else p0 + Vector3(90.0, -160.0, 0.0)
	var out := _flat(P - tower)
	_hunt_a = _duel_pick(P, atan2(-out.z, -out.x))        # 最好停在主角和塔之间：塔当背景
	var E := _duel_pt(P, _hunt_a)
	_duel_anchor = E
	# 航线按「绕塔转了多少」来排：从展望台（半径 17 米、高 160）一边绕塔一边往外、往下，绕到塔脚外面贴地改平，最后一段从主角这一侧低空兜到 E。
	# 两个方向里挑绕的圈数最接近 0.9 圈的（最少半圈）
	var th0 := atan2(p0.z - tower.z, p0.x - tower.x)
	var r_end := maxf(_hd(E, tower), TOWER_KEEP)
	var s_ccw := fposmod(atan2(E.z - tower.z, E.x - tower.x) - th0, TAU)
	var sweep := 0.0
	var sgn := 1.0
	var best := 1.0e9
	for cand: Array in [[s_ccw, 1.0], [s_ccw + TAU, 1.0], [TAU - s_ccw, -1.0], [TAU * 2.0 - s_ccw, -1.0]]:
		var sw := float(cand[0])
		if sw >= 2.6 and absf(sw - 5.6) < best:
			best = absf(sw - 5.6)
			sweep = sw
			sgn = float(cand[1])
	_orb_dir = sgn
	var r_low := clampf(r_end + 14.0, 68.0, 96.0)
	var h0 := p0.y - _gy(p0.x, p0.z)
	var h_end := E.y - _gy(E.x, E.z)
	var pts: Array[Vector3] = []
	var n := 14
	for k in n + 1:
		var u := float(k) / float(n)
		var th := th0 + sgn * sweep * u
		var r := lerpf(17.0, r_low, smoothstep(0.0, 0.5, u))
		r = lerpf(r, r_end, smoothstep(0.78, 1.0, u))
		var h := lerpf(h0, 15.0, smoothstep(0.03, 0.6, u))
		if u < 0.1:
			h += 10.0 * sin(u / 0.1 * PI)                # 跃起来再栽下去
		if u > 0.84:
			h = lerpf(15.0, h_end, smoothstep(0.84, 1.0, u)) + 7.0 * sin((u - 0.84) / 0.16 * PI)        # 拉起来，略冲过头再落回悬停的高度
		var x := tower.x + cos(th) * r
		var z := tower.z + sin(th) * r
		pts.append(Vector3(x, _gy(x, z) + h, z))
	pts[0] = p0
	pts[n] = E
	_intro_pts = pts
	var d0 := pts[1] - p0
	f_face = 2
	_turn = 3.6
	_yaw_goal = atan2(-d0.x, -d0.z)


func _intro_fly() -> void:
	var pts := _intro_pts
	if pts.size() < 2:
		return
	var p0 := global_position
	_pose_reset()
	landed = false
	look_goal = 0.2
	f_face = 1
	_loop_play(A_FLY, 1.25, 0.25)
	Sfx.play("boss_td_wing", 4.0)
	TbFx.burst(p0 + Vector3.UP * 4.0, 9.0, false)
	_cam(p0, 0.3)
	fly_path(pts, INTRO_FLY, 4, _intro_arrive)
	# 贴地掠过的那一段：身子底下的地面卷起一道火浪、留一条烧着的痕（只是画面，不伤人）
	var st := {"em": 0.0, "lay": 0.0, "last": Vector3.INF, "ring": false, "pass": false}
	BkFx.run(INTRO_FLY, func(nd: Node3D, _t2: float, dt: float) -> void:
		if state != S.RISE or not on_track():
			nd.queue_free()
			return
		var bc := body_center()
		var g := Vector3(bc.x, _gy(bc.x, bc.z), bc.z)
		if global_position.y - g.y > 30.0:
			return
		if not bool(st["ring"]):
			st["ring"] = true
			Vfx.space_ring(bc, 26.0, col_main, 0.55, 0.06)
			Sfx.play("whoosh_fist", 1.0, 0.4)
		var fv := _flat(f_vel)
		var sv := fv.cross(Vector3.UP)
		var em := float(st["em"]) + dt * (14.0 if TbFx.lite else 34.0)
		while em >= 1.0:
			em -= 1.0
			TbFx.puff(g + sv * randf_range(-9.0, 9.0) + Vector3.UP * randf_range(0.5, 2.5), fv * randf_range(18.0, 40.0) + Vector3.UP * randf_range(4.0, 14.0),
					randf_range(0.5, 0.85), 4.0, randf_range(7.0, 10.0), randf_range(0.45, 0.9), 1.4, 1.2, 3.0)
		st["em"] = em
		var lt := float(st["lay"]) - dt
		if lt <= 0.0:
			lt = 0.14
			var lg: Vector3 = st["last"]
			if lg.is_finite() and lg.distance_to(g) > 2.0:
				TbFx.burn_strip(lg, g, 9.0, 3.2)
				TbFx.flare(g, 3.0, 3)
			st["last"] = g
		st["lay"] = lt
		if not bool(st["pass"]) and tgt() != null and _hd(bc, tgt_pos()) < 40.0:
			st["pass"] = true
			_cam(tgt_pos(), 0.55)
			Sfx.play("boss_td_flyby", 4.0)
			TbFx.wave(g, 6.0, 46.0, 2.6, 0.7, {"vis": 2.0, "kick": false}))


## 到位：张翼仰身刹住，对着主角一啸（一圈空间波动 + 嘴里一口火）
func _intro_arrive() -> void:
	f_face = 0
	_turn = 3.2
	auto_anim = false
	_play(A_HOP, 1.1, 0.12)
	f_auto = false
	f_pitch_goal = 0.42
	f_roll_goal = 0.0
	wing_lift_goal = 0.6
	look_goal = 0.6
	fly_to(global_position, 20.0, 40.0)
	Sfx.play("boss_td_wing", 3.0, 0.9)
	_at(0.3, func() -> void:
		_loop_play(A_HOVER, 1.0, 0.3)
		jaw_goal = 1.0
		thr_goal = 1.0
		neck_pitch_add = 0.3
		Sfx.play("boss_td_roar", 4.0, 0.95)
		var bc := body_center()
		TbFx.boom(bc, 30.0)
		for i in 3:
			_at(0.16 * float(i), func() -> void: Vfx.space_ring(body_center(), (1.4 + 0.7 * float(i)) * s, col_main, 0.6, 0.07))
		_cam(bc, 0.6)
		var st := {"em": 0.0}
		BkFx.run(0.8, func(_nd: Node3D, _t2: float, dt: float) -> void:
			var em := float(st["em"]) + dt * (10.0 if TbFx.lite else 22.0)
			var mouth := mouth_pos()
			var md := (mouth_dir() + Vector3.UP * 0.25).normalized()
			while em >= 1.0:
				em -= 1.0
				TbFx.puff(mouth + md * 2.0, md * randf_range(40.0, 60.0) + Vector3(randf_range(-5.0, 5.0), randf_range(-3.0, 5.0), randf_range(-5.0, 5.0)), randf_range(0.4, 0.6),
						2.4, randf_range(5.0, 7.5), randf_range(0.6, 1.0), 1.7, 1.2, 0.0)
			st["em"] = em))
	_at(1.25, func() -> void:
		_pose_reset()
		_loop_play(A_HOVER, 1.0, 0.4))


# ====================================================================
# 站位（不出招的时候待在哪）
# ====================================================================

func _begin(nm: String, cd: float) -> void:
	super(nm, cd)
	_dash_ready = true


func _tick_brain(dt: float) -> void:
	if tgt() == null:
		return
	_turn = turn[mini(phase, turn.size() - 1)]
	if _moving_court and not on_track():
		_moving_court = false
	match phase:
		0:
			_station_duel(dt)
		1:
			_station_orbit(dt)
		_:
			_station_hunt(dt)
	_gap -= dt
	if _gap <= 0.0 and not _moving_court:
		_choose()


## 一阶悬停的那一点：主角的 a 方向上 r 米；离塔太近就沿塔心往外推；高度至少离地 DUEL_ALT，主角飞高了跟着升（身子大致和他齐平）
func _duel_pt(tp: Vector3, a: float, r := DUEL_R) -> Vector3:
	var p := tp + Vector3(cos(a), 0.0, sin(a)) * r
	var off := Vector3(p.x - tower.x, 0.0, p.z - tower.z)
	if off.length() < TOWER_KEEP:
		off = (off.normalized() if off.length() > 0.5 else Vector3.RIGHT) * TOWER_KEEP
		p = Vector3(tower.x + off.x, 0.0, tower.z + off.z)
	p.y = _gy(p.x, p.z) + _duel_h
	return p


## 一阶悬多高（原点离地）：主角在它脚到头这一段里怎么上下都不动；飞到头顶以上才升、落到脚下以下才降，
## 升也只升到 DUEL_TOP。以前是一直贴着「主角脚下 10 米」追，主角飞上去打头 → 它升 → 再追 → 一路爬到两百多米
func _duel_level(tp: Vector3) -> void:
	var ph := tp.y - _gy(tp.x, tp.z)
	if ph < _duel_h - 4.0 or ph > _duel_h + 31.0:
		_duel_h = clampf(ph - BODY_MID, DUEL_ALT, DUEL_TOP)


## 那个方向上的悬停点会不会被塔挤走
func _duel_free(tp: Vector3, a: float) -> bool:
	var p := tp + Vector3(cos(a), 0.0, sin(a)) * DUEL_R
	return _hd(p, tower) >= TOWER_KEEP - 9.0


## 离 a0 最近的、不被塔挤的方向
func _duel_pick(tp: Vector3, a0: float) -> float:
	for k in 9:
		for sg: float in [1.0, -1.0]:
			var a := a0 + sg * 0.4 * float(k)
			if _duel_free(tp, a):
				return a
	return a0


## 一阶：悬在主角面前的半空（离他 64 米、脚离地至少 15 米；主角飞起来了就升到和他差不多高），**钉在那一点上不动**，只是脸跟着主角转。
## 挪窝只有三种情况：整条龙冲过来的招打完（就地在冲到的那一侧慢慢升回去）；主角自己跑远 / 贴太近了（慢慢滑到新的点）；连着三招没挪过（侧身换一次方位）
func _station_duel(_dt: float) -> void:
	landed = false
	if _moving_court:
		return
	f_face = 0
	look_goal = 0.85
	var tp := tgt_pos()
	_duel_level(tp)
	if _dash_ready:
		_dash_ready = false
		if P1_LUNGE.has(_last_atk):
			# 冲过来的招：留在冲到的这一侧，不折回原来那边；多喘一口气（它离得近，是还手的空档）
			_duel_still = 0
			_gap += 1.0
			_hunt_a = _duel_pick(tp, atan2(global_position.z - tp.z, global_position.x - tp.x))
			_duel_anchor = _duel_pt(tp, _hunt_a)
		else:
			_duel_still += 1
			if _duel_still >= 3:
				_duel_still = 0
				_duel_dash()
				if _moving_court:
					return
	var hd := _hd(tp, _duel_anchor) if _duel_anchor.is_finite() else -1.0
	if hd < 42.0 or hd > 86.0:
		# 主角跑远 / 贴上来了：沿现在这个方位退 / 跟到 64 米
		if hd > 0.5:
			_hunt_a = _duel_pick(tp, atan2(_duel_anchor.z - tp.z, _duel_anchor.x - tp.x))
		_duel_anchor = _duel_pt(tp, _hunt_a)
	var p := _duel_anchor
	p.y = _gy(p.x, p.z) + _duel_h + 2.0 * sin(_t * 1.1)
	fly_to(p, 20.0, 14.0)


## 换方位：侧着身子划一道弧，换到主角的另一个角度上（脸一直朝着他）
func _duel_dash() -> void:
	var tp := tgt_pos()
	if randf() < 0.35:
		_orb_dir = -_orb_dir
	var a := _duel_pick(tp, _hunt_a + _orb_dir * randf_range(0.6, 0.95))
	var p0 := global_position
	var p2 := _duel_pt(tp, a)
	_hunt_a = a
	_duel_anchor = p2
	if p0.distance_to(p2) < 16.0:
		return
	_moving_court = true
	var mid := (p0 + p2) * 0.5
	var c := mid + _flat(mid - tp) * 12.0 + Vector3.UP * randf_range(-3.0, 7.0)
	wing_sweep_goal = 0.35
	Sfx.play_at("boss_td_wing", global_position, -1.0, 1.0, 50.0, 260.0)
	fly_track(func(u: float) -> Vector3: return p0.lerp(c, u).lerp(c.lerp(p2, u), u), clampf(p0.distance_to(p2) / 46.0, 0.9, 1.5), 1, func() -> void:
		_moving_court = false
		wing_sweep_goal = 0.0)


# ====================================================================
# 公共：地上的火 / 视线 / 爆
# ====================================================================

func _zone_disc(p: Vector3, r: float, life: float) -> void:
	_zones.append([p, p, r, _t + life])
	TbFx.burn_disc(p, r, life)


func _zone_strip(a: Vector3, b: Vector3, w: float, life: float) -> void:
	_zones.append([a, b, w * 0.5, _t + life])
	TbFx.burn_strip(a, b, w, life)


## 站在烧着的地上：每 0.6 秒烧一下（离地 4 米以上烧不到）
func _tick_zones(_dt: float) -> void:
	if _zones.is_empty() or player == null:
		return
	var pp := player.global_position
	var i := 0
	while i < _zones.size():
		var z: Array = _zones[i]
		if _t >= float(z[3]):
			_zones.remove_at(i)
			continue
		i += 1
		var a: Vector3 = z[0]
		var b: Vector3 = z[1]
		if pp.y - a.y > 4.0 or pp.y - a.y < -3.0:
			continue
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(pp.x - a.x, pp.z - a.z)
		var u := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		if (ap - ab * u).length() < float(z[2]) * 0.9:
			if _hit("zone%d" % int(_t / 0.6), {"dmg": 4.0, "heavy": false, "kb": 0.0, "launch": ""}, pp + Vector3.DOWN):
				TbFx.flare(pp, 1.2, 3)


## 从 a 朝 b 看：走多远被实心（塔腿 / 楼）挡住（没挡 = 全长）。头 skip 米不查（自己身子里）
func _los(a: Vector3, b: Vector3, skip := 8.0, step := 3.0) -> float:
	var d := b - a
	var l := d.length()
	if not _has_solid or l <= skip:
		return l
	d /= l
	var x := skip
	while x < l:
		var p := a + d * x
		if bool(level.call("solid_at", p)):
			return x
		x += step
	return l


## 一颗火球 / 流星落地炸开：r 米内挨打（离地 hh 米以上打不到），掀一下场景、留一块火
func _explode(p: Vector3, r: float, tag: String, dmg: float, burn := 5.0, hh := 9.0, launch := "up", power := 2.4) -> void:
	TbFx.burst(p, r * 0.8)
	Sfx.play_at("boss_td_fire_hit", p, 0.0, randf_range(0.9, 1.08), 35.0, 240.0)
	_cam(p, 0.22)
	var pc := player.center()
	if _hd(pc, p) < r + 0.5 and pc.y - p.y < hh and pc.y - p.y > -3.0:
		_hit(tag, {"dmg": dmg, "heavy": true, "kb": 16.0, "launch": launch}, p)
	_blast(p + Vector3.UP * 2.0, r * 0.8, power, Vector3.DOWN, true)
	if burn > 0.0:
		_zone_disc(p, r * 0.7, burn)


## 冲击波（覆盖基类 bk_boss 的同名函数：判定 / 掀楼原样，画面换成 NovaFx 的火浪）
func _shock(c: Vector3, r0: float, v: float, tag: String, h := 3.6, dmg := 14.0, life := 1.15) -> void:
	TbFx.wave(c, r0, v, h, life)
	var st := {"next": 0.0}
	BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		var pp := player.global_position
		if absf(_hd(pp, c) - r) < 1.7 and pp.y - c.y < h - 0.4 and pp.y > c.y - 2.0:
			_hit(tag, {"dmg": dmg, "heavy": false, "kb": 14.0, "launch": "up", "jump": true}, Vector3(c.x, pp.y, c.z))
		if r >= float(st["next"]):
			st["next"] = r + 6.0
			if wreck != null:
				wreck.call("ring", c, r, c.y + 2.5, 8.0, 5.0, 2.4))


## 砸地 / 落地的一整套（覆盖基类：镜头 / 声音 / 拟声字原样，画面换成 NovaFx）
func _impact_fx(p: Vector3, r: float, power: float, word: String) -> void:
	TbFx.impact(p, r)
	_cam(p, 0.6 * power)
	Sfx.play("slam", 3.0, 0.55)
	Sfx.play("quake", 0.0, 0.75)
	Sfx.play("rock_break", -2.0, 0.7)
	if word != "":
		ComicSfx.pop(p + Vector3.UP * r * 0.55, word, {"size": 1.5, "tilt": -0.1})


func shift_world(off: Vector3) -> void:
	super(off)
	TbFx.shift(off)


func _pose_reset() -> void:
	jaw_goal = 0.0
	thr_goal = 0.0
	neck_yaw_add = 0.0
	neck_pitch_add = 0.0
	wing_lift_goal = 0.0
	wing_sweep_goal = 0.0
	tail_yaw_goal = 0.0
	look_goal = 0.85
	f_auto = true
	f_pitch_goal = 0.0
	f_roll_goal = 0.0


func _cancel() -> void:
	super()
	_spin_left = 0.0
	_br = {}
	if _jet != null and is_instance_valid(_jet):
		_jet.queue_free()
	_jet = null
	_atk_tick = Callable()
	_trk = Callable()
	_trk_done = Callable()
	f_goal = global_position
	_moving_court = false
	_m.visible = true
	_pose_reset()


func _tick_attack(dt: float) -> void:
	if _spin_left > 0.0:
		var st := minf(_spin_w * dt, _spin_left)
		_spin_left -= st
		_yaw += st
		_yaw_goal = _yaw
	if not _br.is_empty():
		_tick_breath(dt)
	if _atk_tick.is_valid():
		_atk_tick.call(dt)


# ====================================================================
# 一阶 · 凌空（悬在主角面前的半空里打：扑击 / 甩尾 / 撞过去 / 吐息 / 火弹 / 金翎，主角在地上还是天上都够得着）
# ====================================================================

## 裂空爪：半空里人立蓄势 → 朝主角扑过去双爪砸下。主角在地上 = 砸地（预警圈 = 落点；贴地火环 + 三道裂地火痕）；
## 主角在天上 = 凌空一爪（立体预警圈；三道爪风往前撕 60 米）。砸完马上拉起来，不在地上待着
func _a_slam() -> void:
	_begin("slam", 7.0)
	auto_anim = false
	var sp := _spd()
	var tv := tgt_vel()
	var tp := tgt_pos() + _flat(tv) * minf(tv.length(), 10.0) * 0.35
	var p0 := global_position
	var gy := _gy(tp.x, tp.z)
	var air := tgt_pos().y - gy > 7.0
	var d := _flat(tp - p0)
	var hdist := minf(_hd(tp, p0), 80.0)
	var imp := Vector3(p0.x + d.x * hdist, gy, p0.z + d.z * hdist)
	if air:
		imp.y = maxf(tgt_center().y + tv.y * 0.3, gy + 6.0)
	var land := imp - d * 19.0 + Vector3.UP * 1.5         # 原点停在这，双爪正好落在 imp
	land.y = maxf(land.y, _gy(land.x, land.z) + P1_ALT)
	f_face = 2
	_yaw_goal = atan2(-d.x, -d.z)
	_turn = 3.0
	look_goal = 0.3
	var t_imp := 1.17 / sp
	var t_go := 0.5 / sp
	var r := 13.0
	_play(A_ACT, sp)
	jaw_goal = 0.6
	wing_lift_goal = 0.4
	if air:
		_live(TbFx.tele(imp, r, t_imp, {"kind": 2}))
		_live(TbFx.warn_cyl(imp, r, imp.y - 7.0, imp.y + 7.0, t_imp))
	else:
		_live(TbFx.tele(imp, r, t_imp))
	_warn(imp)
	fly_to(p0 - d * 7.0 + Vector3.UP * 6.0, 16.0, 44.0)       # 蓄势：先往后上方缩一下
	var tag := "slam%d" % _n
	_at(t_go, func() -> void:
		var q0 := global_position
		wing_lift_goal = 0.0
		wing_sweep_goal = 0.55
		Sfx.play("boss_td_claw", 3.0)
		fly_track(func(u: float) -> Vector3: return q0.lerp(land, u), t_imp - t_go, 3))
	_at(t_imp, func() -> void:
		_live_fx.clear()
		_turn = 0.4
		jaw_goal = 0.0
		wing_sweep_goal = 0.0
		var pc := player.center()
		if air:
			var d3 := (imp - p0).normalized()
			if pc.distance_to(imp) < r + 0.6:
				_hit(tag, {"dmg": 24.0, "heavy": true, "kb": 30.0, "launch": "fwd", "dir": (d3 + Vector3.UP * 0.2).normalized()}, imp - d3 * 4.0)
			TbFx.burst(imp, r * 0.75, false)
			TbFx.boom(imp, r * 1.4)
			TbFx.claw(imp, d, d.cross(Vector3.UP), 6.5)
			TbFx.wave(imp + Vector3.DOWN * 1.5, r * 0.5, 42.0, 3.0, 0.55, {"air": true, "vis": 2.0})
			_cam(imp, 0.6)
			Sfx.play("slam", 2.0, 0.6)
			ComicSfx.pop(imp + Vector3.UP * 7.0, "SLASH!", {"size": 1.5, "tilt": -0.1})
			_blast(imp, r * 0.9, 3.0, d3, true)
			for i in 3:
				_air_rift(imp, d3.rotated(Vector3.UP, float(i - 1) * 0.34), 62.0, tag + "r")
		else:
			if _hd(pc, imp) < r + 0.6 and pc.y - imp.y < 11.0:
				_hit(tag, {"dmg": 24.0, "heavy": true, "kb": 30.0, "launch": "up"}, imp)
			_shock(imp, r * 0.6, 38.0, tag, 3.6, 12.0)      # 和直击共用一个判定标签：砸中了波就不再补一下
			_impact_fx(imp, r, 1.0, "DOOM!")
			TbFx.burst(imp, r * 0.7)
			TbFx.claw(imp + Vector3.UP * 4.0, d, d.cross(Vector3.UP), 5.0)
			_blast(imp + Vector3.UP * 3.0, r * 0.9, 3.0, d, false)
			for i in 3:
				_rift(imp, d.rotated(Vector3.UP, float(i - 1) * 0.34), 62.0, tag + "r")
			_zone_disc(imp, r * 0.6, 5.0))
	_at(t_imp + 0.45, func() -> void:
		_loop_play(A_HOVER, 1.0, 0.5)
		wing_lift_goal = 0.3
		fly_to(global_position - d * 10.0 + Vector3.UP * 20.0, 34.0, 46.0))        # 砸完就拉起来
	_at(t_imp + 0.95, func() -> void: wing_lift_goal = 0.0)
	_end_at(t_imp + 1.15)


## 一道爪风：从 from 沿 dir（立体方向）一路窜出去 len 米（每秒 75 米），一串凌空炸开的火；擦到挨打，撞到楼就撕开，碰到地面就停
func _air_rift(from: Vector3, dir: Vector3, len: float, tag: String) -> void:
	TbFx.aim_line(from, from + dir * len, 0.3, 0.4, 0.2)
	var step := 6.0
	var st := {"dead": false}
	for j in int(len / step):
		_at(float(j) * step / 75.0, func() -> void:
			if bool(st["dead"]):
				return
			var p := from + dir * (float(j) + 0.5) * step
			if p.y <= _gy(p.x, p.z) + 0.6:
				st["dead"] = true
				p.y = _gy(p.x, p.z)
				TbFx.burst(p, 5.0)
				_zone_disc(p, 4.0, 3.0)
				return
			TbFx.flare(p, randf_range(2.4, 3.6), 3)
			if j % 3 == 1:
				TbFx.burst(p, 3.6, false)
				Sfx.play_at("boss_td_fire_hit", p, -8.0, randf_range(1.1, 1.3), 30.0, 160.0)
			if wreck != null:
				wreck.call("hit", p, 5.0, 2.2, dir, j % 2 == 1, true)
			if player.center().distance_to(p) < 4.6:
				_hit(tag, {"dmg": 14.0, "heavy": true, "kb": 12.0, "launch": "fwd", "dir": dir}, p - dir * 2.0))


## 一道裂地火痕：从 from 沿 dir 一路窜出去 len 米（每秒 75 米），地上一条发亮的缝 + 一簇簇拔起来的火；踩到挨打、留火、掀楼脚
func _rift(from: Vector3, dir: Vector3, len: float, tag: String) -> void:
	var ck := TbFx.crack(from, dir, len, 5.0, 1.9)
	ck.set_meta("heat", 1.0)
	var ck_ref: WeakRef = weakref(ck)
	BkFx.run(1.9, func(nd: Node3D, t: float, _dt: float) -> void:
		var c := ck_ref.get_ref() as Node3D
		if c == null:
			nd.queue_free()
			return
		c.set_meta("reach", clampf(t * 75.0 / len, 0.0, 1.0))
		c.set_meta("heat", 1.0 if t < 1.3 else maxf(1.0 - (t - 1.3) / 0.6, 0.02)))
	var step := 5.0
	var cnt := int(len / step)
	for j in cnt:
		_at(float(j) * step / 75.0, func() -> void:
			var p := from + dir * (float(j) + 0.5) * step
			p.y = _gy(p.x, p.z)
			TbFx.flare(p, randf_range(2.2, 3.4), 3)
			if j % 4 == 1:
				TbFx.petals(p, 2.6, 3)
				Sfx.play_at("boss_td_fire_hit", p, -8.0, randf_range(1.1, 1.3), 30.0, 160.0)
			if wreck != null:
				wreck.call("hit", p + Vector3.UP * 3.0, 5.0, 2.2, Vector3.UP, j % 2 == 1, true)
			var pc := player.center()
			if _hd(pc, p) < 3.8 and pc.y - p.y < 9.0:
				_hit(tag, {"dmg": 14.0, "heavy": true, "kb": 9.0, "launch": "up", "dir": (dir + Vector3.UP).normalized()}, p - dir * 2.0))
	_zone_strip(from + dir * 4.0, from + dir * (len - 2.0), 4.5, 4.0)


## 龙尾回旋：立体预警筒先亮在主角身边 → 龙一个闪身贴过去 → 整个身子抡一圈，尾巴扫过身边 R 米（飞到它上面 / 钻到下面 / 退出去）；扫到的楼拦腰断
func _a_tail() -> void:
	_begin("tail", 9.0)
	var R := 30.0
	var t0 := 0.95 / _spd()
	var tc := tgt_center()
	var p0 := global_position
	var d := _flat(tc - p0)
	# 贴到离主角 15 米的地方，让他的高度落在尾巴扫的那一层中间
	var c := Vector3(tc.x - d.x * 15.0, 0.0, tc.z - d.z * 15.0)
	c.y = maxf(tc.y - 11.0, _gy(c.x, c.z) + P1_ALT)
	if p0.distance_to(c) > 72.0:
		c = p0 + (c - p0).normalized() * 72.0
	var y0 := c.y - 2.0
	var y1 := c.y + 25.0
	f_face = 2
	_yaw_goal = atan2(-d.x, -d.z)
	_turn = 3.0
	look_goal = 0.2
	_live(TbFx.warn_cyl(c, R, y0, y1, t0))
	var gc := _gy(c.x, c.z)
	if c.y - gc < 14.0:
		_live(TbFx.tele(Vector3(c.x, gc, c.z), R, t0))
	_warn(c)
	tail_yaw_goal = -1.3
	wing_sweep_goal = 0.45
	if p0.distance_to(c) > 6.0:
		Sfx.play("boss_td_wing", 0.0)
		fly_track(func(u: float) -> Vector3: return p0.lerp(c, u), t0 * 0.82, 2)
	var tag := "tail%d" % _n
	var chk := func() -> void:
		var pc := player.center()
		var g := global_position
		if _hd(pc, g) < R + 0.5 and pc.y > y0 and pc.y < y1:
			var out := _flat(pc - g)
			_hit(tag, {"dmg": 20.0, "heavy": true, "kb": 34.0, "launch": "fwd", "dir": (out + out.cross(Vector3.UP) * 0.6 + Vector3.UP * 0.25).normalized()}, g + Vector3.UP * (pc.y - g.y))
	_at(maxf(t0 - 0.6, 0.0), func() -> void: Sfx.play("boss_td_tail", 5.0))      # 抡 0.6 秒才到最响的那一下
	_at(t0, func() -> void:
		_live_fx.clear()
		_spin_left = TAU
		_spin_w = TAU / 0.55
		tail_yaw_goal = 1.2
		var g := global_position
		TbFx.sweep(g, R, y0, y1, -_fwd(), 0.5, -1.0)
		TbFx.wave(g + Vector3.UP * 12.0, R * 0.6, R * 1.5, 3.0, 0.42, {"air": true, "vis": 2.0})
		if g.y - _gy(g.x, g.z) < 14.0:
			TbFx.tail_ring(Vector3(g.x, _gy(g.x, g.z), g.z), R * 0.8)
		_cam(g, 0.4)
		if wreck != null:
			wreck.call("ring", g, R * 0.9, g.y + 10.0, 8.0, 7.0, 2.8)
			wreck.call("ring", g, R * 0.6, g.y + 10.0, 8.0, 7.0, 2.8))
	for k in 7:
		_at(t0 + 0.08 * float(k), chk)
	_at(t0 + 0.6, func() -> void:
		tail_yaw_goal = 0.0
		wing_sweep_goal = 0.0)
	_end_at(t0 + 1.3)


## 穿云撞（一阶）：盯住主角（一根线，穿过他再往后 70 米）→ 收翼、整个身子打着旋撞过去 → 拉起来兜回头。往侧面闪 / 换个高度
func _a_rush() -> void:
	_begin("rush", 10.0)
	f_face = 0
	_turn = 3.0
	look_goal = 1.0
	wing_lift_goal = 0.5
	jaw_goal = 0.5
	thr_goal = 0.6
	fly_to(global_position - _fwd() * 8.0 + Vector3.UP * 4.0, 14.0, 30.0)
	_warn(global_position)
	Sfx.play("boss_td_roar_short", 0.0, 1.05)
	var t_go := 0.9
	var bc := body_center()
	var tc0 := tgt_center()
	_live(TbFx.aim_line(bc, tc0 + (tc0 - bc).normalized() * 70.0, t_go, 0.6))
	_at(t_go, func() -> void:
		_live_fx.clear()
		var tc := tgt_center() + tgt_vel() * 0.22
		var T := Vector3(tc.x, maxf(tc.y - PIVOT.y * s * 0.7, _gy(tc.x, tc.z) + 0.6), tc.z)        # 原点从这过 = 胸口撞在主角身上
		var p0 := global_position
		var d3 := (T - p0).normalized()
		var d := _flat(T - p0)
		var sd := d.cross(Vector3.UP) * _orb_dir
		var p2 := T + d3 * 60.0
		p2.y = maxf(p2.y, _gy(p2.x, p2.z) + 6.0)
		var p3 := T + d * 96.0 + sd * 26.0 + Vector3.UP * 20.0        # 撞过去以后只略微拉起（以前拉 34 米，加上余速能冲到五十多米高）
		p3.y = maxf(p3.y, _gy(p3.x, p3.z) + DUEL_ALT + 10.0)
		var pts: Array[Vector3] = [p0, T, p2, p3]
		var dur := clampf((p0.distance_to(T) + 60.0 + p2.distance_to(p3)) / 92.0, 1.5, 2.6)
		f_face = 1
		look_goal = 0.0
		wing_lift_goal = 0.0
		wing_sweep_goal = 0.85
		jaw_goal = 0.25
		Sfx.play("boss_td_flyby", 4.0)
		Vfx.space_ring(body_center(), 22.0, col_main, 0.5, 0.06)
		var tag := "rush%d" % _n
		var t0 := _t
		var st := {"prev": p0, "ring": 0.0, "fx": false}
		fly_path(pts, dur, 0)
		_atk_tick = func(dt: float) -> void:
			var u := (_t - t0) / dur
			var prev: Vector3 = st["prev"]
			st["prev"] = global_position
			# 打着旋：0.08 ~ 0.62 这一段绕自己的前后轴滚一整圈（之后交回自动侧倾）
			var k := clampf((u - 0.08) / 0.54, 0.0, 1.0)
			if k < 1.0:
				f_auto = false
				f_roll = TAU * k * k * (3.0 - 2.0 * k) * _orb_dir
				f_roll_goal = f_roll
				f_pitch_goal = clampf(atan2(f_vel.y, maxf(Vector2(f_vel.x, f_vel.z).length(), 0.1)) * 0.9, -1.2, 1.0)
			elif not f_auto:
				f_auto = true
				f_roll = 0.0
				wing_sweep_goal = 0.3
			if u < 0.7:
				var pc := player.center()
				var q := Geometry3D.get_closest_point_to_segment(pc, prev, global_position)
				if _hd(pc, q) < 11.0 and pc.y > q.y - 3.0 and pc.y < q.y + 26.0:
					_hit(tag, {"dmg": 20.0, "heavy": true, "kb": 36.0, "launch": "fwd", "dir": (d3 + Vector3.UP * 0.35).normalized()}, q + Vector3.UP * 12.0 - d * 6.0)
				# 一路的空间波动圈
				var rt := float(st["ring"]) - dt
				if rt <= 0.0:
					rt = 0.11
					Vfx.space_ring(body_center(), 15.0, col_main, 0.4, 0.05)
				st["ring"] = rt
			if not bool(st["fx"]) and global_position.distance_to(T) < 14.0:
				st["fx"] = true
				_cam(T, 0.45)
				TbFx.wave(body_center(), 8.0, 46.0, 3.0, 0.5, {"air": true, "vis": 2.0})
				var g := Vector3(T.x, _gy(T.x, T.z), T.z)
				if T.y - g.y < 12.0:
					TbFx.wave(g, 6.0, 50.0, 2.4, 0.5, {"vis": 2.0, "kick": false})
					_trench(g - d * 10.0, g + d * 30.0, 8.0, 3.0)
		_at(dur, func() -> void:
			_atk_tick = Callable()
			_pose_reset())
		_end_at(dur + 0.15))


## 焚风吐息：半空里仰身吸气（喉火从胸口爬到嘴）→ 压低喷出 100 米长的火流、横扫 110°（主角在天上就平着扫过去）；
## 落地的那一截贴着地往前卷，留一路烧 6 秒的火，扫到的楼被犁穿。绕到它身后 / 冲过扫的方向 / 换个高度 / 躲到塔腿后面（火流被实心挡住）
func _a_breath() -> void:
	_begin("breath", 12.0)
	auto_anim = false
	var sp := _spd()
	var d := _flat(tgt_pos() - global_position)
	var aim := atan2(-d.x, -d.z)
	var side := 1.0 if _dice() < 0.5 else -1.0
	var a0 := aim + side * 0.9
	var a1 := aim - side * 1.0
	f_face = 2
	_yaw_goal = a0
	_turn = 2.8
	look_goal = 0.0
	_play(A_ACT, sp)
	jaw_goal = 0.3
	thr_goal = 1.0
	wing_lift_goal = 0.3
	_warn(global_position)
	Sfx.play("boss_td_roar_short", -2.0, 1.1)
	var t_fire := 1.5 / sp
	var dur := 2.5
	# 预警：贴地两条线 —— 从哪边起、扫到哪边
	var o := global_position + Vector3.UP * 1.0
	o.y = _gy(o.x, o.z) + 0.6
	for k in 2:
		var ang := a0 if k == 0 else a1
		var dv := Vector3(-sin(ang), 0.0, -cos(ang))
		_live(TbFx.aim_line(o + dv * 22.0, o + dv * BREATH_REACH, t_fire, 0.5 if k == 0 else 0.3))
	_at(t_fire * 0.45, func() -> void: TbFx.inhale(mouth_pos, t_fire * 0.55))
	_at(maxf(t_fire - 0.95, 0.0), func() -> void: Sfx.play("boss_td_inhale", 2.0))
	_at(t_fire, func() -> void:
		_live_fx.clear()
		jaw_goal = 1.0
		wing_lift_goal = -0.1
		var m0 := mouth_pos()
		var tc0 := tgt_center()
		_br = {"t": 0.0, "dur": dur, "a0": a0, "a1": a1, "pitch": clampf(atan2(tc0.y - m0.y, maxf(_hd(tc0, m0), 12.0)), -0.95, 0.6),
				"emit": 0.0, "burn": 0.0, "wr": 0.0, "last_g": Vector3.INF, "n": _n}
		_jet_end = mouth_pos() + mouth_dir() * 20.0
		_jet = TbFx.beam(mouth_pos, func() -> Vector3: return _jet_end, 4.4, dur, {"taper": 0.3, "heat": 0.55, "mouth": false})
		Sfx.play("boss_td_fireball", 1.0, 0.8))
	_at(t_fire + dur, func() -> void:
		_br = {}
		jaw_goal = 0.0
		thr_goal = 0.0
		wing_lift_goal = 0.0
		neck_pitch_add = 0.0
		f_auto = true
		_turn = 0.5
		_loop_play(A_HOVER, 1.0, 0.5))
	_end_at(t_fire + dur + 1.1)


func _tick_breath(dt: float) -> void:
	var t := float(_br["t"]) + dt
	_br["t"] = t
	Sfx.loop("td_breath", "boss_td_breath_loop", 2.0, 1.0, 0.2)
	var u := clampf(t / float(_br["dur"]), 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	_yaw_goal = lerp_angle(float(_br["a0"]), float(_br["a1"]), e)
	_turn = 8.0
	var mouth := mouth_pos()
	# 俯仰慢慢跟主角的高度（最多抬 35°、压 55°：它在半空，主角多半在下面）；身子和脖子各出一半；水平按嘴实际的朝向
	var md := mouth_dir()
	var fl := _flat(md)
	var tc := tgt_center()
	var want := clampf(atan2(tc.y - mouth.y, maxf(_hd(tc, mouth), 12.0)), -0.95, 0.6)
	var pitch := move_toward(float(_br["pitch"]), want, 0.7 * dt)
	_br["pitch"] = pitch
	neck_pitch_add = clampf(pitch * 0.5 + 0.1, -0.45, 0.5)
	f_auto = false
	f_pitch_goal = clampf(pitch * 0.55, -0.55, 0.3)
	f_roll_goal = 0.0
	var dir := (fl * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	# 火流走多远：被实心挡住 / 落到地上 / 喷到头。落到地上的不停：贴着地面接着往前卷，卷满 BREATH_REACH
	var reach := _los(mouth, mouth + dir * BREATH_REACH, 10.0, 3.5)
	var ground := false
	if dir.y < -0.02:
		var x := 6.0
		while x < reach:
			var p := mouth + dir * x
			if p.y <= _gy(p.x, p.z) + 0.4:
				reach = x
				ground = true
				break
			x += 4.0
	var end := mouth + dir * reach
	_jet_end = end
	var g0 := Vector3(end.x, _gy(end.x, end.z), end.z)
	var glen := 0.0
	if ground:
		glen = _los(g0 + Vector3.UP * 3.0, g0 + Vector3.UP * 3.0 + fl * (BREATH_REACH - reach), 2.0, 4.0)
	var g1 := g0 + fl * glen
	g1.y = _gy(g1.x, g1.z)
	# 画：一串火团从嘴里喷出去，越飞越大；落地的那一截贴着地翻滚着往前卷
	var lite := TbFx.lite
	var rate := 30.0 if lite else 64.0
	var em := float(_br["emit"]) + dt * rate
	var life := reach / BREATH_SPD
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	while em >= 1.0:
		em -= 1.0
		var j := side * randf_range(-1.0, 1.0) + up * randf_range(-1.0, 1.0)
		TbFx.puff(mouth + dir * 2.5 + j * 0.8, dir * BREATH_SPD * randf_range(0.9, 1.08) + j * 7.0, life * randf_range(0.95, 1.1),
				2.4, randf_range(7.5, 10.0) * clampf(reach / 60.0, 0.55, 1.0), randf_range(0.55, 1.0), 1.7, 0.0, 0.0)
		if glen > 6.0:
			var gs := 72.0
			var gj := side * randf_range(-3.5, 3.5)
			TbFx.puff(g0 + gj + Vector3.UP * randf_range(1.5, 3.5), fl * gs * randf_range(0.85, 1.1) + gj * 1.5, glen / gs * randf_range(0.8, 1.05),
					6.0, randf_range(8.0, 11.0), randf_range(0.45, 0.95), 1.5, 0.0, 2.0)
		elif randf() < 0.5:
			var out := (-dir * 0.3 + side * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(0.5, 1.4)).normalized()
			TbFx.puff(end + out * 1.5, out * randf_range(10.0, 18.0), randf_range(0.45, 0.7), 2.5, randf_range(5.0, 7.5), randf_range(0.5, 0.9), 1.5, 1.6, 4.0)
	_br["emit"] = em
	# 打主角：空中那一截是一根越来越粗的柱子（嘴边 3 米 → 尽头 8 米）；贴地那一截宽 13 米、高 9 米
	var pc := player.center()
	var ap := pc - mouth
	var along := clampf(ap.dot(dir), 0.0, reach)
	var rad := 3.0 + 5.0 * (along / BREATH_REACH)
	var in_fire := along > 4.0 and (ap - dir * along).length() < rad + 0.8
	if not in_fire and glen > 1.0 and pc.y - g0.y < 9.0:
		var ga := clampf(Vector2(pc.x - g0.x, pc.z - g0.z).dot(Vector2(fl.x, fl.z)), -5.0, glen)
		in_fire = _hd(pc, g0 + fl * ga) < 6.5
	if in_fire:
		_hit("br%d_%d" % [int(_br["n"]), int(t / 0.4)], {"dmg": 9.0, "heavy": false, "kb": 12.0, "launch": "", "ranged": true, "dir": dir}, mouth)
	# 地上留火：每 0.22 秒按当时贴地的那一截留一条（一条条挨着就是一个烧着的扇面）
	var bt := float(_br["burn"]) - dt
	if bt <= 0.0 and glen > 8.0:
		bt = 0.4 if lite else 0.22
		_zone_strip(g0, g1, 12.0, 6.0)
		TbFx.char_mark(g0, 9.0)
	_br["burn"] = bt
	# 火流扫进楼里就犁开（落点 / 空中的尽头 / 贴地那一截的头上）
	var wt := float(_br["wr"]) - dt
	if wt <= 0.0 and wreck != null:
		wt = 0.1
		if ground:
			wreck.call("hit", g1 + fl * 4.0 + Vector3.UP * 4.0, 7.0, 2.6, fl, true, true)
			wreck.call("hit", g0.lerp(g1, randf()) + Vector3.UP * 4.0, 6.0, 2.4, fl, true, true)
		elif reach < BREATH_REACH - 1.0:
			wreck.call("hit", end + dir * 3.0, 6.5, 2.6, dir, true, true)
			wreck.call("hit", end + dir * 9.0, 6.5, 2.6, dir, true, true)
	_br["wr"] = wt


## 流火弹：仰头连吐几颗抛物线火球，落点预警圈（一半追脚下、一半追走位）；主角在天上就直着打过去、在他身边凌空炸
func _a_lob() -> void:
	_begin("lob", 9.0)
	var n: int = [4, 5, 6][mini(phase, 2)]
	f_face = 0
	look_goal = 0.5
	neck_pitch_add = 0.4
	wing_lift_goal = 0.3
	thr_goal = 0.7
	jaw_goal = 0.25
	_warn(global_position)
	for i in n:
		_at(0.6 + 0.42 * float(i), func() -> void: _lob_one(i))
	var t_end := 0.6 + 0.42 * float(n)
	_at(t_end + 0.2, func() -> void:
		_pose_reset()
		_loop_play(A_HOVER, 1.0, 0.3))
	_end_at(t_end + 1.1)


func _lob_one(i: int) -> void:
	auto_anim = false
	jaw_goal = 1.0
	_at(0.2, func() -> void: jaw_goal = 0.25)
	_play(A_HOP, 1.3, 0.08)
	_at(0.42, func() -> void:
		if atk == "lob":
			_loop_play(A_HOVER, 1.0, 0.2))
	var tp := tgt_pos()
	var tv := tgt_vel()
	var airborne := tp.y - _gy(tp.x, tp.z) > 6.0
	var from := mouth_pos()
	var p := tp
	if i % 2 == 1:
		p += Vector3(tv.x, tv.y if airborne else 0.0, tv.z) * 0.9
	p += Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
	var r := 8.0
	var tag := "lob%d_%d" % [_n, i]
	var fly := 1.25
	var arc := clampf(from.distance_to(p) * 0.22, 6.0, 26.0)
	if airborne:
		p.y = maxf(p.y, _gy(p.x, p.z) + 4.0) + 1.0
		fly = clampf(from.distance_to(p) / 80.0, 0.55, 1.4)
		arc = 3.0
		TbFx.tele(p, r, fly, {"kind": 2})
	else:
		p.y = _gy(p.x, p.z)
		TbFx.tele(p, r, fly)
	Sfx.play("boss_td_fireball", 1.0)
	TbFx.flare(from, 2.0, 3)
	var ball := TbFx.fireball(2.5, from)
	var ball_ref: WeakRef = weakref(ball)
	BkFx.run(fly + 0.1, func(nd: Node3D, t: float, _dt: float) -> void:
		var b := ball_ref.get_ref() as Node3D
		if b == null:
			nd.queue_free()
			return
		var u := clampf(t / fly, 0.0, 1.0)
		b.global_position = from.lerp(p, u) + Vector3.UP * arc * 4.0 * u * (1.0 - u)
		if u >= 1.0:
			b.queue_free()
			nd.queue_free()
			if airborne:
				TbFx.burst(p, r * 0.8, false)
				Sfx.play_at("boss_td_fire_hit", p, 0.0, 1.1, 35.0, 240.0)
				var pc := player.center()
				if pc.distance_to(p) < r + 0.5:
					_hit(tag, {"dmg": 13.0, "heavy": true, "kb": 18.0, "launch": "fwd"}, p)
			else:
				_explode(p, r, tag, 13.0))


## 金翎剑雨：展翼蓄势 → 一振，两排金翎扇形射出（先画瞄准线，第二排补第一排的缝）；插在地上的 1.1 秒后爆
func _a_feathers() -> void:
	_begin("feathers", 10.0)
	var n: int = [9, 11, 13][mini(phase, 2)]
	f_face = 0
	look_goal = 0.6
	wing_lift_goal = 0.62
	_warn(global_position)
	var t0 := 0.85
	var tag := "fe%d" % _n
	for row in 2:
		_at(0.42 * float(row), func() -> void:
			_feather_fan(n - row, row, t0, tag)
			Sfx.play("ice_form", -4.0, 1.3))
		_at(0.42 * float(row) + t0, func() -> void:
			auto_anim = false
			wing_lift_goal = -0.5
			_play(A_HOP, 1.5, 0.06)
			Sfx.play("boss_td_feather", 3.0)
			Sfx.play("boss_td_wing", 0.0, 1.15))
		_at(0.42 * float(row) + t0 + 0.3, func() -> void: wing_lift_goal = 0.62 if row == 0 else 0.0)
	_at(0.42 + t0 + 0.5, func() -> void: _loop_play(A_HOVER, 1.0, 0.3))
	_end_at(0.42 + t0 + 1.5)


func _feather_fan(n: int, row: int, delay: float, tag: String) -> void:
	var c := body_center() + Vector3.UP * 5.0
	var tc := tgt_center()
	var to := tc - c
	var dist := maxf(Vector2(to.x, to.z).length(), 20.0)
	var base := atan2(to.z, to.x)
	for k in n:
		var off := (float(k) - float(n - 1) * 0.5) * 0.13
		var a := base + off
		# 线从翼尖出发，穿过主角那个距离、那个高度上的一点，再往前延 30 米（碰到地面 / 实心就停）
		var from := pt("wtip_l" if k % 2 == 0 else "wtip_r").lerp(c, 0.45)
		var through := Vector3(c.x + cos(a) * dist, tc.y, c.z + sin(a) * dist)
		var dir := (through - from).normalized()
		var len := from.distance_to(through) + 30.0
		var stick := false
		var x := 8.0
		while x < len:
			var p := from + dir * x
			if p.y <= _gy(p.x, p.z) + 0.3:
				len = x
				stick = true
				break
			x += 3.0
		len = minf(len, _los(from, from + dir * len, 10.0, 4.0))
		var end := from + dir * len
		_live(TbFx.aim_line(from, end, delay, 0.22))
		_at(delay, func() -> void: _feather_fly(from, end, stick, "%s_%d_%d" % [tag, row, k]))


func _feather_fly(from: Vector3, end: Vector3, stick: bool, tag: String) -> void:
	var b := TbFx.bolt_node()
	b.global_position = from
	b.scale = Vector3(1.6, 1.6, 1.8)
	var dir := (end - from).normalized()
	b.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD).scaled(Vector3(1.6, 1.6, 1.8))
	var len := from.distance_to(end)
	var spd := 150.0
	var b_ref: WeakRef = weakref(b)
	BkFx.run(len / spd + 0.05, func(nd: Node3D, t: float, _dt: float) -> void:
		var bn := b_ref.get_ref() as Node3D
		if bn == null:
			nd.queue_free()
			return
		var x := minf(t * spd, len)
		var p := from + dir * x
		bn.global_position = p
		if player.center().distance_to(p) < 2.6:
			_hit(tag, {"dmg": 9.0, "heavy": false, "ranged": true, "kb": 8.0, "dir": dir}, p - dir * 2.0)
		if x >= len:
			nd.queue_free()
			if not stick:
				TbFx.shards(p, 0.6, 3)
				if wreck != null:
					wreck.call("hit", p, 4.0, 1.8, dir, true, true)
				bn.queue_free()
				return
			# 插在地上：一圈小预警，1.1 秒后爆
			TbFx.tele(p, 5.5, 1.1)
			TbFx.shards(p, 0.5, 2)
			_at(1.1, func() -> void:
				var bb := b_ref.get_ref() as Node3D
				if bb != null:
					bb.queue_free()
				_explode(p, 5.5, tag + "x", 12.0, 2.5)))


# ====================================================================
# 二阶 · 焚城（绕塔盘旋，从天上打）
# ====================================================================

## 绕着塔盘旋：半径 104 米、离地 64 米上下，头一直盯着主角
func _station_orbit(_dt: float) -> void:
	f_face = 1
	look_goal = 0.9
	landed = false
	var cur := atan2(global_position.z - tower.z, global_position.x - tower.x)
	var a := cur + _orb_dir * 0.3
	fly_to(Vector3(tower.x + cos(a) * 104.0, tower.y + 64.0 + 9.0 * sin(_t * 0.6), tower.z + sin(a) * 104.0), 24.0, 22.0)


## 飞得快的时候翼尖 / 尾尖拖火；三阶全身一直掉火星
func _tick_trail(dt: float) -> void:
	if state == S.DEAD or not _m.visible:
		return
	_trail_t -= dt
	if _trail_t > 0.0:
		return
	_trail_t = 0.07 if mobile else 0.04
	var sp := f_vel.length()
	if sp > (30.0 if phase >= 1 else 42.0):
		for k: String in ["wtip_l", "wtip_r", "tail_tip"]:
			TbFx.puff(pt(k), f_vel * 0.12, randf_range(0.35, 0.55), 2.6, 0.5, randf_range(0.5, 0.9), 1.6, 0.6, 1.0)
	if _heat > 0.3 and randf() < 0.5:
		var keys: Array[String] = ["wing_l", "wing_r", "tail", "body", "wtip_l", "wtip_r"]
		TbFx.embers(pt(keys[randi() % keys.size()]), 3.0, 1)


## 一颗从 from 飞到 to 的火球：走 fly 秒、抛物线拱高 arc 米、球半径 r；到了调 on_land.call(to)
func _shoot(from: Vector3, to: Vector3, fly: float, arc: float, r: float, on_land: Callable) -> void:
	var ball := TbFx.fireball(r, from)
	var ball_ref: WeakRef = weakref(ball)
	BkFx.run(fly + 0.1, func(nd: Node3D, t: float, _dt: float) -> void:
		var b := ball_ref.get_ref() as Node3D
		if b == null:
			nd.queue_free()
			return
		var u := clampf(t / fly, 0.0, 1.0)
		b.global_position = from.lerp(to, u) + Vector3.UP * arc * 4.0 * u * (1.0 - u)
		if u >= 1.0:
			b.queue_free()
			nd.queue_free()
			on_land.call(to))


## 天上掉下来的一颗流星：落点 p（贴地）、预警圈 r、fall 秒后砸到
func _meteor(p: Vector3, r: float, fall: float, tag: String, dmg: float) -> void:
	p.y = _gy(p.x, p.z)
	TbFx.tele(p, r, fall)
	var from := p + Vector3(randf_range(-55.0, 55.0), 190.0, randf_range(-55.0, 55.0))
	if sky_lit and phase == 1:
		# 二阶：从天眼（光柱烧开的那一点）那个方向斜着落下来
		var fd: Variant = _dcall("fire_dir")
		if fd is Vector3:
			from = p + (fd as Vector3) * 260.0 + Vector3(randf_range(-30.0, 30.0), randf_range(-10.0, 30.0), randf_range(-30.0, 30.0))
	_shoot(from, p, fall, 0.0, 3.4, func(q: Vector3) -> void: _explode(q, r, tag, dmg, 5.0, 12.0, "up", 3.4))


## 半空 / 落点的小爆（追踪火球用）：r 米内（立体距离）挨打
func _pop(p: Vector3, r: float, tag: String, dmg: float) -> void:
	var on_ground := p.y - _gy(p.x, p.z) < 2.0
	TbFx.burst(p, r * 0.8, on_ground)
	Sfx.play_at("boss_td_fire_hit", p, -4.0, randf_range(1.05, 1.2), 30.0, 200.0)
	_cam(p, 0.12)
	if player.center().distance_to(p) < r + 0.5:
		_hit(tag, {"dmg": dmg, "heavy": true, "kb": 14.0, "launch": "fwd"}, p)
	if wreck != null:
		wreck.call("hit", p, r, 2.2, Vector3.DOWN, true, true)
	if on_ground:
		_zone_disc(Vector3(p.x, _gy(p.x, p.z), p.z), r * 0.6, 3.0)


## 焚城掠袭：拉开 → 沿一条直线贴着楼顶俯冲过去，一路往下喷火（地上两条线 = 火带的两边）；火带留 7 秒、路上的楼被犁开。
## 往两边躲 / 飞到它上面；别站在线里。来回两趟：第二趟斜着切回来，两条火带在主角脚下交叉；每趟飞过去 0.9 秒后火带从头到尾一路炸开
func _a_strafe() -> void:
	_begin("strafe", 12.0)
	_strafe_run(2, false)


## 从左还是右切进来，挑离 p0 近的那一侧。两侧本来就对称，单机等于看末位误差；联机要两边挑成一样，room_dragon.gd 另写
func _near_side(tp: Vector3, p0: Vector3, d: Vector3, ang: float) -> Vector3:
	var da := d.rotated(Vector3.UP, ang)
	var db := d.rotated(Vector3.UP, -ang)
	return da if (tp - da * 100.0).distance_to(p0) < (tp - db * 100.0).distance_to(p0) else db


## 从 p0 看目标的水平方向。单机就是照位置算；联机贴脸打时两边差几米方向就全变，room_dragon.gd 用真身报的
func _bearing(tp: Vector3, p0: Vector3) -> Vector3:
	return _flat(tp - p0)


## 决定往哪边扫、从哪边出来的随机数（0 ~ 1）。单机就是 randf；联机两边要掷出同一个数，room_dragon.gd 另写
func _dice(_k := 0) -> float:
	return randf()


func _strafe_run(left: int, cross: bool) -> void:
	var tp := tgt_pos() + _flat(tgt_vel()) * minf(tgt_vel().length(), 12.0) * 0.5
	var p0 := global_position
	var d := _bearing(tp, p0)
	if cross:
		# 第二趟：不原路折回去，斜 65° 切过来
		d = _near_side(tp, p0, d, 1.13)
	elif _hd(tp, p0) < 80.0:
		# 离得太近：兜个弯再进来（挑离现在位置近的那一侧）
		d = _near_side(tp, p0, d, 1.3)
	var low := 15.0
	var p_in := over(tp.x - d.x * 105.0, tp.z - d.z * 105.0, low)
	var p_out := over(tp.x + d.x * 110.0, tp.z + d.z * 110.0, low)
	var y := maxf(maxf(p_in.y, p_out.y), _gy(tp.x, tp.z) + low)
	p_in.y = y
	p_out.y = y
	var c1 := p_in - d * 70.0 + Vector3.UP * 45.0
	var t_in := clampf((p0.distance_to(c1) + c1.distance_to(p_in)) / 70.0, 1.5, 2.8)
	var t_pass := p_in.distance_to(p_out) / 82.0
	f_face = 1
	look_goal = 0.2
	thr_goal = 1.0
	jaw_goal = 0.3
	_warn(p0)
	Sfx.play("boss_td_roar_short", 1.0)
	# 预警：火带两边的线
	var sd := d.cross(Vector3.UP)
	for k in 2:
		var o := sd * (8.5 if k == 0 else -8.5)
		var a := tp - d * 90.0 + o
		var b := tp + d * 105.0 + o
		a.y = _gy(a.x, a.z) + 0.5
		b.y = _gy(b.x, b.z) + 0.5
		_live(TbFx.aim_line(a, b, t_in, 0.5, 0.3))
	fly_track(func(u: float) -> Vector3: return p0.lerp(c1, u).lerp(c1.lerp(p_in, u), u), t_in, 3)
	var tag := "strafe%d_%d" % [_n, left]
	var st := {"em": 0.0, "burn": 0.0, "wr": 0.0, "last": Vector3.INF, "on": false}
	_at(t_in, func() -> void:
		_live_fx.clear()
		st["on"] = true
		jaw_goal = 1.0
		neck_pitch_add = -0.5
		look_goal = 0.0
		Sfx.play("boss_td_flyby", 3.0)
		fly_track(func(u: float) -> Vector3: return p_in.lerp(p_out, u), t_pass, 0))
	_atk_tick = func(dt: float) -> void:
		if not bool(st["on"]):
			return
		Sfx.loop("td_breath", "boss_td_breath_loop", 1.0, 1.0, 0.2)
		var mouth := mouth_pos()
		var fdir := (d * 0.62 + Vector3.DOWN * 0.78).normalized()
		var gh := _gy(mouth.x, mouth.z)
		var reach := maxf((mouth.y - gh) / 0.78, 6.0)
		var g := mouth + fdir * reach
		g.y = _gy(g.x, g.z)
		# 画：往下喷的火柱 + 落地往前卷的一截
		var em := float(st["em"]) + dt * (26.0 if TbFx.lite else 56.0)
		while em >= 1.0:
			em -= 1.0
			var j := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
			TbFx.puff(mouth + fdir * 2.0 + j, fdir * 110.0 + d * 30.0 + j * 6.0, reach / 110.0, 2.6, randf_range(7.0, 9.0), randf_range(0.6, 1.0), 1.7, 0.0, 0.0)
			TbFx.puff(g + sd * randf_range(-5.0, 5.0) + Vector3.UP * randf_range(1.0, 4.0), d * randf_range(30.0, 60.0) + Vector3.UP * randf_range(2.0, 12.0),
					randf_range(0.5, 0.8), 6.0, randf_range(8.0, 12.0), randf_range(0.45, 0.95), 1.4, 1.0, 3.0)
		st["em"] = em
		# 打主角：火柱 / 落地那一片 / 龙身子本身
		var pc := player.center()
		var ap := pc - mouth
		var al := clampf(ap.dot(fdir), 0.0, reach)
		# 落地那一片按「火带坐标」判：横向 8.5 米内、纵向从上一帧的落点后 6 米到这一帧落点前 26 米（帧率低也不会漏过去）
		var sg := (g - p_in).dot(d)
		var sp := (pc - p_in).dot(d)
		var s_prev := float(st.get("sg", sg))
		st["sg"] = sg
		var hit_fire := (ap - fdir * al).length() < 5.5 or (pc.y - g.y < 11.0 and absf((pc - p_in).dot(sd)) < 8.5 and sp > minf(s_prev, sg) - 6.0 and sp < sg + 26.0)
		if hit_fire:
			_hit("%s_%d" % [tag, int(_t / 0.5)], {"dmg": 15.0, "heavy": true, "kb": 16.0, "launch": "up", "ranged": true}, g - d * 4.0)
		elif pc.distance_to(body_center()) < 12.0:
			_hit(tag + "b", {"dmg": 18.0, "heavy": true, "kb": 34.0, "launch": "fwd", "dir": (d + Vector3.UP * 0.4).normalized()}, body_center())
		# 火带：一段段接起来
		var bt := float(st["burn"]) - dt
		if bt <= 0.0:
			bt = 0.2
			var lg: Vector3 = st["last"]
			if lg.is_finite() and lg.distance_to(g) > 2.0:
				_zone_strip(lg, g + d * 8.0, 15.0, 7.0)
			st["last"] = g
		st["burn"] = bt
		# 犁楼
		var wt := float(st["wr"]) - dt
		if wt <= 0.0:
			wt = 0.08
			_trench(g - d * 6.0, g + d * 22.0, 8.0, 3.2)
		st["wr"] = wt
	_at(t_in + t_pass, func() -> void:
		st["on"] = false
		jaw_goal = 0.0
		neck_pitch_add = 0.0
		# 火带引爆：沿着刚烧过的那条线，一串预警圈，0.9 秒后从头到尾依次炸开
		var ne := 4 if mobile else 7
		for i in ne:
			var ep := tp + d * lerpf(-70.0, 86.0, float(i) / float(ne - 1))
			ep.y = _gy(ep.x, ep.z)
			_at(0.06 * float(i), func() -> void: TbFx.tele(ep, 8.0, 0.9))
			_at(0.9 + 0.06 * float(i), func() -> void: _explode(ep, 8.0, "%s_e%d" % [tag, i], 12.0, 3.0, 12.0))
		if left > 1:
			_strafe_run(left - 1, true)
			return
		thr_goal = 0.0
		look_goal = 0.85
		_atk_tick = Callable()
		fly_to(global_position + d * 40.0 + Vector3.UP * 40.0, 60.0, 50.0))
	if left <= 1:
		_end_at(t_in + t_pass + 0.5)


## 沿 a → b 犁一道（关卡有 dx_city_trench 就用它，没有就一个个点炸过去）
func _trench(a: Vector3, b: Vector3, r: float, power: float) -> void:
	if level != null and level.has_method("dx_city_trench"):
		level.call("dx_city_trench", a + Vector3.UP * 5.0, b + Vector3.UP * 5.0, r, power)
		return
	if wreck == null:
		return
	var n := maxi(int(a.distance_to(b) / (r * 1.2)), 1)
	for i in n + 1:
		wreck.call("hit", a.lerp(b, float(i) / float(n)) + Vector3.UP * 5.0, r, power, _flat(b - a), true, true)


## 陨星坠（红招，格挡不住）：拔高到主角头顶 150 米 → 红圈锁定落点 → 裹着火砸下来。砸中 34，落点往四周撕出八道裂地火痕；砸完趴地上 2.6 秒（空门）
func _a_dive() -> void:
	_begin("dive", 17.0)
	var R := 22.0
	var lock_t := 1.3
	var drop_t := 2.3
	var fall := 0.7
	var t0 := _t
	f_face = 1
	look_goal = 1.0
	thr_goal = 1.0
	_warn(global_position)
	Sfx.play("boss_td_roar_short", 1.0, 0.95)
	var st := {"L": Vector3.ZERO, "em": 0.0}
	_atk_tick = func(dt: float) -> void:
		var t := _t - t0
		if t < lock_t:
			var tp := tgt_pos()
			fly_to(over(tp.x, tp.z, 150.0), 85.0, 90.0)
		elif t > drop_t and on_track():
			var em := float(st["em"]) + dt * (30.0 if TbFx.lite else 60.0)
			while em >= 1.0:
				em -= 1.0
				var j := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 9.0
				TbFx.puff(body_center() + j + Vector3.UP * 10.0, Vector3(j.x, 40.0, j.z), randf_range(0.4, 0.7), 8.0, randf_range(3.0, 5.0), randf_range(0.6, 1.0), 2.4, 1.0, 0.0)
			st["em"] = em
	_at(lock_t, func() -> void:
		var tp := tgt_pos() + _flat(tgt_vel()) * minf(tgt_vel().length(), 14.0) * 0.3
		var L := Vector3(tp.x, _gy(tp.x, tp.z), tp.z)
		st["L"] = L
		_live(TbFx.tele(L, R, drop_t - lock_t + fall, {"col": CRIMSON}))
		_live(TbFx.warn_cyl(L, R, L.y, L.y + 26.0, drop_t - lock_t + fall))
		fly_to(over(L.x, L.z, 150.0), 95.0, 160.0)
		Sfx.play("fj_warn", 0.0, 0.4))
	_at(maxf(drop_t + fall - 1.05, 0.0), func() -> void: Sfx.play("boss_td_dive", 5.0))      # 1.05 秒处砸地
	_at(drop_t, func() -> void:
		var L: Vector3 = st["L"]
		var p0 := global_position
		var p1 := L + Vector3.UP * 0.4
		f_face = 2
		_yaw_goal = _yaw
		f_auto = false
		f_pitch_goal = -1.2
		f_roll_goal = 0.0
		wing_sweep_goal = 0.9
		jaw_goal = 1.0
		fly_track(func(u: float) -> Vector3: return p0.lerp(p1, u), fall, 3, func() -> void: _dive_land(L, R)))


func _dive_land(L: Vector3, R: float) -> void:
	_live_fx.clear()
	_atk_tick = Callable()
	f_auto = true
	f_pitch_goal = 0.0
	f_pitch = -0.25
	wing_sweep_goal = 0.0
	jaw_goal = 0.0
	thr_goal = 0.0
	look_goal = 0.0
	landed = true
	auto_anim = false
	_play(A_LAND, 1.0, 0.06, 1.3)
	var tag := "dive%d" % _n
	var pc := player.center()
	if _hd(pc, L) < R + 0.8 and pc.y - L.y < 30.0:
		_hit(tag, {"dmg": 34.0, "heavy": true, "kb": 42.0, "launch": "up", "brk": true}, L)
	_impact_fx(L, R, 1.3, "KA-BOOM!")
	TbFx.burst(L, R * 0.7)
	for i in (4 if mobile else 8):
		var a := TAU * float(i) / 8.0
		TbFx.burst(L + Vector3(cos(a), 0.0, sin(a)) * R * 0.62, R * 0.32)
	TbFx.pillar(L, R * 0.5, 120.0)
	_shock(L, R * 0.5, 46.0, tag + "w", 3.8, 14.0, 1.3)
	_at(0.3, func() -> void: _shock(L, R * 0.3, 34.0, tag + "v", 3.8, 12.0, 1.3))
	_blast(L + Vector3.UP * 4.0, R * 1.1, 4.0, Vector3.DOWN, false)
	if wreck != null:
		wreck.call("ring", L, R * 0.9, L.y + 6.0, 9.0, 8.0, 3.2)
	_zone_disc(L, R * 0.6, 7.0)
	# 八道裂地火痕从落点往四周撕出去（共用一个判定标签：最多挨一道）
	var nr := 5 if mobile else 8
	var a_r := randf() * TAU
	for i in nr:
		var rd := Vector3(cos(a_r + TAU * float(i) / float(nr)), 0.0, sin(a_r + TAU * float(i) / float(nr)))
		_rift(L + rd * R * 0.55, rd, 46.0, tag + "r")
	Combat.hitstop(0.1, 0.0)
	downed.emit(-2.6)
	_at(2.6, func() -> void:
		landed = false
		_play(A_LAND, 1.15, 0.15, 4.96)
		f_face = 0
		fly_to(over(L.x, L.z, 44.0), 34.0, 30.0))
	_at(3.2, func() -> void: _loop_play(A_HOVER, 1.0, 0.3))
	_end_at(3.3)


## 大展望台顶面上、朝 toward 那一边的落脚点
func deck_pt(toward: Vector3) -> Vector3:
	var d := _flat(toward - tower)
	return Vector3(tower.x + d.x * 17.0, tower.y + deck_y, tower.z + d.z * 17.0)


func _on_deck() -> bool:
	return landed and _hd(global_position, tower) < 30.0 and global_position.y > tower.y + deck_y - 6.0


## 踞塔流星：落到大展望台上仰天长啸，流星一颗颗砸下来（一半追人、一半砸楼）。这时候它不动，两翼露着 —— 飞上去打
func _a_perch() -> void:
	_begin("perch", 24.0)
	if _on_deck():
		_perch_land(false)
		return
	var D := deck_pt(tgt_pos())
	var p0 := global_position
	var c1 := D + _flat(p0 - D) * 40.0 + Vector3.UP * 55.0
	f_face = 1
	look_goal = 0.4
	fly_track(func(u: float) -> Vector3: return p0.lerp(c1, u).lerp(c1.lerp(D, u), u),
			clampf(p0.distance_to(D) / 50.0, 1.6, 3.6), 1, func() -> void: _perch_land(true))


func _perch_land(fresh: bool) -> void:
	landed = true
	f_face = 0
	auto_anim = false
	if fresh:
		_play(A_LAND, 1.0, 0.15, 1.2)
		_cam(global_position, 0.3)
		Sfx.play("slam", 0.0, 0.6)
		TbFx.boom(global_position + Vector3.UP * 4.0, 18.0)
		TbFx.burst(global_position, 9.0, false)
	var n := 16
	var tag := "met%d" % _n
	var st := {"em": 0.0, "on": false}
	_at(0.7, func() -> void:
		st["on"] = true
		jaw_goal = 1.0
		thr_goal = 1.0
		neck_pitch_add = 0.75
		wing_lift_goal = 0.55
		look_goal = 0.0
		Sfx.play("boss_td_roar", 3.0)
		_warn(global_position)
		_hold(A_LAND, 2.2))
	_atk_tick = func(dt: float) -> void:
		if not bool(st["on"]):
			return
		# 仰着头往天上喷一柱火
		var em := float(st["em"]) + dt * (10.0 if TbFx.lite else 24.0)
		var mouth := mouth_pos()
		var md := (mouth_dir() * 0.5 + Vector3.UP).normalized()
		while em >= 1.0:
			em -= 1.0
			TbFx.puff(mouth + md * 2.0, md * randf_range(70.0, 95.0) + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0)), randf_range(0.7, 1.0),
					2.6, randf_range(7.0, 10.0), randf_range(0.6, 1.0), 1.8, 0.4, 0.0)
		st["em"] = em
	for i in n:
		_at(1.3 + 0.3 * float(i), func() -> void:
			var tp := tgt_pos()
			var p := tp
			match i % 3:
				1:
					p = tp + _flat(tgt_vel()) * minf(tgt_vel().length(), 14.0) + Vector3(randf_range(-7.0, 7.0), 0.0, randf_range(-7.0, 7.0))
				2:
					p = _rand_ring_spot(tp)
			_meteor(p, 9.0, 1.5, "%s_%d" % [tag, i], 15.0))
	var t_end := 1.3 + 0.3 * float(n) + 0.7
	_at(t_end, func() -> void:
		st["on"] = false
		_atk_tick = Callable()
		_pose_reset()
		landed = false
		_play(A_LAND, 1.15, 0.15, 4.96)
		fly_to(global_position + Vector3.UP * 22.0 + _fwd() * 30.0, 30.0, 26.0))
	_at(t_end + 0.65, func() -> void: _loop_play(A_HOVER, 1.0, 0.3))
	_end_at(t_end + 0.75)


## 砸楼用的落点：外圈的一栋楼（关卡有 dk_ring 就挑还立着的），没有就主角附近随便一点
func _rand_ring_spot(tp: Vector3) -> Vector3:
	if level != null and level.has_method("dk_ring"):
		var ring: Array = level.call("dk_ring")
		var alive: Array = []
		for e: Dictionary in ring:
			if bool(e.get("alive", true)):
				alive.append(e)
		if not alive.is_empty():
			var e: Dictionary = alive[randi() % alive.size()]
			return Vector3(randf_range(float(e["x0"]), float(e["x1"])), 0.0, randf_range(float(e["z0"]), float(e["z1"])))
	var a := randf() * TAU
	return tp + Vector3(cos(a), 0.0, sin(a)) * randf_range(14.0, 30.0)


## 流火连星：悬停着连吐十二颗会拐弯的火球（头 2.4 秒追人，之后直飞）；绕着柱子 / 楼跑能让它们撞上去
func _a_barrage() -> void:
	_begin("barrage", 13.0)
	var n := 12 if phase < 2 else 14
	f_face = 0
	look_goal = 1.0
	fly_to(global_position, 20.0, 30.0)
	jaw_goal = 0.4
	thr_goal = 1.0
	wing_lift_goal = 0.4
	_warn(global_position)
	var tag := "bar%d" % _n
	for i in n:
		_at(0.7 + 0.17 * float(i), func() -> void: _homing(i, "%s_%d" % [tag, i]))
	var te := 0.7 + 0.17 * float(n)
	_at(te + 0.2, _pose_reset)
	_end_at(te + 1.0)


func _homing(i: int, tag: String) -> void:
	jaw_goal = 1.0
	_at(0.1, func() -> void: jaw_goal = 0.4)
	var from := mouth_pos()
	var md := mouth_dir()
	var side := md.cross(Vector3.UP).normalized()
	var a := float(i) * 2.4
	var spd := 56.0
	var st := {"p": from, "v": (md + side * cos(a) * 0.7 + Vector3.UP * (0.3 + 0.45 * sin(a))).normalized() * spd}
	var ball := TbFx.fireball(1.7, from)
	var ball_ref: WeakRef = weakref(ball)
	TbFx.flare(from, 1.5, 2)
	Sfx.play("boss_td_fireball", -3.0, 1.15)
	BkFx.run(4.5, func(nd: Node3D, t: float, dt: float) -> void:
		var b := ball_ref.get_ref() as Node3D
		if b == null:
			nd.queue_free()
			return
		var p: Vector3 = st["p"]
		var v: Vector3 = st["v"]
		var pc := player.center()
		if t > 0.25 and t < 2.4:
			v = v.move_toward((pc - p).normalized() * spd, 100.0 * dt).normalized() * spd
		p += v * dt
		st["p"] = p
		st["v"] = v
		b.global_position = p
		var hit := p.distance_to(pc) < 3.4 or p.y <= _gy(p.x, p.z) + 0.5 or t > 4.3
		if not hit and _has_solid and t > 0.35:
			hit = bool(level.call("solid_at", p))
		if hit:
			b.queue_free()
			nd.queue_free()
			_pop(p, 5.5, tag, 9.0))


## 掠爪：盯住主角（一根线）→ 俯冲下来从主角身上掠过去、爪子带一下，再拉起来；紧接着回身再来一趟。往侧面闪
func _a_swoop() -> void:
	_begin("swoop", 9.0)
	_swoop_run(2, 0.95)


func _swoop_run(left: int, t_go: float) -> void:
	f_face = 0
	_turn = 4.2
	look_goal = 1.0
	wing_lift_goal = 0.5
	jaw_goal = 0.5
	fly_to(global_position, 20.0, 30.0)
	_warn(global_position)
	Sfx.play("boss_td_roar_short", 0.0, 1.0 if left > 1 else 1.1)
	_live(TbFx.aim_line(body_center(), tgt_center(), t_go, 0.6))
	var n0 := _n
	_at(t_go, func() -> void:
		_live_fx.clear()
		var tc := tgt_center() + tgt_vel() * 0.25
		var T := Vector3(tc.x, maxf(tc.y - 9.0, _gy(tc.x, tc.z) + 0.6), tc.z)       # 原点从这过 = 爪子从主角身上过
		var p0 := global_position
		var d := _bearing(T, p0)
		var p2 := T + d * 95.0 + Vector3.UP * 55.0
		var c := T * 2.0 - (p0 + p2) * 0.5
		var dur := clampf((p0.distance_to(T) + T.distance_to(p2)) / 78.0, 1.5, 2.8)
		f_face = 1
		wing_lift_goal = 0.0
		wing_sweep_goal = 0.5
		jaw_goal = 0.2
		Sfx.play("boss_td_flyby", 3.0, 1.05)
		var tag := "swoop%d_%d" % [n0, left]
		var t0 := _t
		var st := {"fx": false, "prev": p0}
		fly_track(func(u: float) -> Vector3: return p0.lerp(c, u).lerp(c.lerp(p2, u), u), dur, 0)
		_atk_tick = func(_dt: float) -> void:
			var u := (_t - t0) / dur
			var prev: Vector3 = st["prev"]
			st["prev"] = global_position
			if u > 0.28 and u < 0.72:
				# 身子扫过的那一条：这一帧原点走过的线段周围 11 米、原点往上 24 米以内
				var pc := player.center()
				var q := Geometry3D.get_closest_point_to_segment(pc, prev, global_position)
				if _hd(pc, q) < 11.0 and pc.y > q.y - 3.0 and pc.y < q.y + 24.0:
					_hit(tag, {"dmg": 22.0, "heavy": true, "kb": 36.0, "launch": "fwd", "dir": (d + Vector3.UP * 0.4).normalized()}, q + Vector3.UP * 9.0 - d * 6.0)
			if not bool(st["fx"]) and u >= 0.46:
				st["fx"] = true
				TbFx.claw(T + Vector3.UP * 9.0, d, d.cross(Vector3.UP), 6.0)
				TbFx.wave(Vector3(T.x, _gy(T.x, T.z), T.z), 6.0, 50.0, 2.4, 0.5, {"vis": 2.0, "kick": false})
				Sfx.play("boss_td_claw", 4.0)
				_cam(T, 0.4)
				if T.y - _gy(T.x, T.z) < 10.0:
					_trench(T - d * 8.0, T + d * 26.0, 7.0, 2.8)
		_at(dur * (0.8 if left > 1 else 1.0), func() -> void:
			_atk_tick = Callable()
			_pose_reset()
			if left > 1:
				fly_stop()
				_swoop_run(left - 1, 0.62))
		if left <= 1:
			_end_at(dur + 0.2))


## 火狱环（二阶新招）：地上先亮一个大圈（圆心 = 主角脚下）→ 龙贴着圈低空飞一整圈、一路往下喷火，飞过的地方立起一道 24 米高的火墙 →
## 圈合上，火墙往圈心收，收到头圈心拔起一根冲天火柱。趁圈没合上冲出去 / 飞到火墙上面；关在里面就等墙收到身边的一瞬闪过去，别待在圈心
func _a_ring() -> void:
	_begin("ring", 22.0)
	var R := 42.0
	var wall_h := 24.0
	var low := 15.0
	var tp := tgt_pos()
	var C := Vector3(tp.x, _gy(tp.x, tp.z), tp.z)
	var p0 := global_position
	var back := -_bearing(C, p0)
	var a0 := atan2(back.z, back.x)
	var sgn := _orb_dir
	var p_in := Vector3(C.x + cos(a0) * R, C.y + low, C.z + sin(a0) * R)
	var tan := Vector3(-sin(a0), 0.0, cos(a0)) * sgn
	var c1 := p_in - tan * 70.0 + Vector3.UP * 36.0
	var t_in := clampf((p0.distance_to(c1) + c1.distance_to(p_in)) / 84.0, 1.3, 2.5)
	var t_lap := 3.0
	var t_close := 1.5
	var lap := TAU * 1.03
	f_face = 1
	look_goal = 0.2
	thr_goal = 1.0
	jaw_goal = 0.3
	_warn(p0)
	Sfx.play("boss_td_roar_short", 1.0)
	_live(TbFx.tele(C, R, t_in + t_lap, {"kind": 2, "col": CRIMSON}))
	fly_track(func(u: float) -> Vector3: return p0.lerp(c1, u).lerp(c1.lerp(p_in, u), u), t_in, 3)
	var tag := "ring%d" % _n
	var t0 := _t
	var st := {"on": false, "em": 0.0, "lay": 0.0, "wr": 0.0, "last": Vector3.INF, "close": false}
	_at(t_in, func() -> void:
		st["on"] = true
		jaw_goal = 1.0
		neck_pitch_add = -0.5
		look_goal = 0.0
		Sfx.play("boss_td_firewall", 3.0)
		Sfx.play("boss_td_flyby", 2.0)
		fly_track(func(u: float) -> Vector3:
			var a := a0 + sgn * lap * u
			return Vector3(C.x + cos(a) * R, C.y + low, C.z + sin(a) * R), t_lap, 0))
	_atk_tick = func(dt: float) -> void:
		var t := _t - t0
		var pc := player.center()
		var lite := TbFx.lite
		if bool(st["on"]):
			Sfx.loop("td_breath", "boss_td_breath_loop", 1.0, 1.0, 0.2)
			var sw := clampf((t - t_in) / t_lap, 0.0, 1.0) * lap           # 已经画了多少弧度
			# 嘴里往下喷的那一股
			var mouth := mouth_pos()
			var fw := _flat(f_vel)
			var fdir := (fw * 0.45 + Vector3.DOWN * 0.9).normalized()
			var reach := maxf((mouth.y - C.y) / 0.9, 6.0)
			var g := mouth + fdir * reach
			g.y = _gy(g.x, g.z)
			var em := float(st["em"]) + dt * (22.0 if lite else 48.0)
			while em >= 1.0:
				em -= 1.0
				var j := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
				TbFx.puff(mouth + fdir * 2.0 + j, fdir * 105.0 + fw * 26.0 + j * 6.0, reach / 105.0, 2.6, randf_range(6.5, 8.5), randf_range(0.6, 1.0), 1.7, 0.0, 0.0)
				# 已经立起来的那段火墙：随便挑一处往上窜一团
				for _i in (1 if lite else 2):
					var aw := a0 + sgn * randf() * sw
					var wp := Vector3(C.x + cos(aw) * (R + randf_range(-2.0, 2.0)), C.y + randf_range(0.0, 5.0), C.z + sin(aw) * (R + randf_range(-2.0, 2.0)))
					TbFx.puff(wp, Vector3(randf_range(-2.0, 2.0), randf_range(20.0, 32.0), randf_range(-2.0, 2.0)), randf_range(0.6, 0.85), 5.0, randf_range(7.0, 10.0), randf_range(0.45, 0.95), 1.9, 0.6, 2.0)
			st["em"] = em
			# 火墙：主角在已经画好的那段弧上、离圈 4.5 米内、不比墙高
			var ang := fposmod((atan2(pc.z - C.z, pc.x - C.x) - a0) * sgn, TAU)
			if (ang <= sw or sw >= TAU) and absf(_hd(pc, C) - R) < 4.5 and pc.y - C.y < wall_h and pc.y > C.y - 3.0:
				_hit("%s_w%d" % [tag, int(_t / 0.7)], {"dmg": 12.0, "heavy": true, "kb": 14.0, "launch": "up", "ranged": true}, Vector3(C.x, pc.y, C.z).lerp(pc, 1.2))
			elif pc.distance_to(body_center()) < 12.0:
				_hit(tag + "b", {"dmg": 18.0, "heavy": true, "kb": 34.0, "launch": "fwd", "dir": (fw + Vector3.UP * 0.4).normalized()}, body_center())
			# 地上烧着的一圈（一段段接起来）+ 沿圈犁楼
			var lt := float(st["lay"]) - dt
			if lt <= 0.0:
				lt = 0.16
				var lg: Vector3 = st["last"]
				if lg.is_finite() and lg.distance_to(g) > 2.0:
					_zone_strip(lg, g, 8.0, maxf(t_in + t_lap - t, 0.2) + t_close)
				st["last"] = g
			st["lay"] = lt
			var wt := float(st["wr"]) - dt
			if wt <= 0.0:
				wt = 0.1
				_trench(g - fw * 5.0, g + fw * 12.0, 7.0, 3.0)
			st["wr"] = wt
		elif bool(st["close"]):
			# 火墙往圈心收
			var e := clampf((t - t_in - t_lap) / t_close, 0.0, 1.0)
			var r := R * (1.0 - e)
			var em2 := float(st["em"]) + dt * (40.0 if lite else 110.0) * (0.35 + 0.65 * (1.0 - e))
			while em2 >= 1.0:
				em2 -= 1.0
				var aw2 := randf() * TAU
				var wp2 := Vector3(C.x + cos(aw2) * r, C.y + randf_range(0.0, 5.0), C.z + sin(aw2) * r)
				TbFx.puff(wp2, Vector3(-cos(aw2) * 14.0, randf_range(20.0, 32.0), -sin(aw2) * 14.0), randf_range(0.5, 0.75), 5.0, randf_range(7.0, 10.0), randf_range(0.5, 1.0), 1.9, 0.6, 2.0)
			st["em"] = em2
			if absf(_hd(pc, C) - r) < 3.6 and pc.y - C.y < wall_h and pc.y > C.y - 3.0:
				_hit(tag + "c", {"dmg": 16.0, "heavy": true, "kb": 16.0, "launch": "up", "ranged": true}, Vector3(C.x, pc.y, C.z).lerp(pc, 1.3))
	_at(t_in + t_lap, func() -> void:
		st["on"] = false
		st["close"] = true
		st["em"] = 0.0
		jaw_goal = 0.0
		neck_pitch_add = 0.0
		thr_goal = 0.0
		f_face = 0
		look_goal = 0.85
		var up := global_position + _flat(global_position - C) * 26.0 + Vector3.UP * 44.0
		fly_to(up, 60.0, 56.0)
		TbFx.tele(C, 12.0, t_close, {"col": CRIMSON})
		Sfx.play("fj_warn", 0.0, 0.5)
		Sfx.play("whoosh_fist", 2.0, 0.3))
	_at(t_in + t_lap + t_close, func() -> void:
		st["close"] = false
		_atk_tick = Callable()
		_pillar(C, 12.0, tag + "p", 20.0, 90.0)
		_impact_fx(C, 15.0, 1.0, "FWOOM!")
		_shock(C, 8.0, 42.0, tag + "s", 3.6, 10.0, 1.1)
		if wreck != null:
			wreck.call("ring", C, 14.0, C.y + 5.0, 9.0, 8.0, 3.0))
	_end_at(t_in + t_lap + t_close + 0.5)


# ====================================================================
# 三阶 · 瞑夜（塔断了，天上张开黑洞，龙身烧成白金；低空贴着主角打）
# ====================================================================

## 低空缠着主角：离主角 62 米慢慢绕，高度跟着主角（最低离地 30 米）；别撞进断塔里
func _station_hunt(dt: float) -> void:
	f_face = 0
	look_goal = 0.9
	landed = false
	_hunt_a += dt * 0.22 * _orb_dir
	var tp := tgt_pos()
	var p := tp + Vector3(cos(_hunt_a), 0.0, sin(_hunt_a)) * 62.0
	var off := Vector3(p.x - tower.x, 0.0, p.z - tower.z)
	if off.length() < 60.0:
		off = (off.normalized() if off.length() > 0.5 else Vector3.RIGHT) * 60.0
		p = Vector3(tower.x + off.x, 0.0, tower.z + off.z)
	var g := _gy(p.x, p.z)
	p.y = clampf(tp.y - BODY_MID, g + HUNT_ALT, g + HUNT_TOP)       # 身子中段和主角齐平；有上限，不跟着主角一路往上爬
	fly_to(p, 30.0, 28.0)


## 烬闪连爪：身子散成一把火星 → 在主角身边另一个方向重新烧出来 → 扑过去一爪，连三次。看圈和线，每次往侧面闪
func _a_rend() -> void:
	_begin("rend", 12.0)
	var tag := "rend%d" % _n
	for i in 3:
		var tb := 1.2 * float(i)
		_at(tb, _rend_vanish)
		_at(tb + 0.3, func() -> void: _rend_appear(i, tag))
	_at(3.6 + 0.5, _pose_reset)
	_end_at(3.6 + 0.9)


func _rend_vanish() -> void:
	for k: String in ["head", "body", "tail", "wing_l", "wing_r", "wtip_l", "wtip_r"]:
		TbFx.flare(pt(k), 4.0, 3)
		TbFx.embers(pt(k), 5.0, 4)
	_m.visible = false
	_trk = Callable()
	f_vel = Vector3.ZERO
	Sfx.play("boss_td_blink", 2.0)


func _rend_appear(i: int, tag: String) -> void:
	var tc := tgt_center()
	var a := _dice(i) * TAU
	var from_dir := Vector3(cos(a), 0.0, sin(a))
	for _k in 6:
		if _hd(tc + from_dir * 42.0, tower) > 50.0:
			break
		from_dir = from_dir.rotated(Vector3.UP, 1.05)
	var T := Vector3(tc.x, maxf(tc.y - 9.0, _gy(tc.x, tc.z) + 0.6), tc.z)
	var ap := Vector3(tc.x + from_dir.x * 42.0, minf(T.y + 9.0, tower.y + FLY_CEIL - CEIL_BAND), tc.z + from_dir.z * 42.0)        # 这里是直接挪位置，限高得自己压
	var d := -from_dir
	global_position = ap
	f_goal = ap
	f_vel = Vector3.ZERO
	f_face = 2
	_yaw = atan2(-d.x, -d.z)
	_yaw_goal = _yaw
	rotation.y = _yaw
	_m.visible = true
	wing_lift_goal = 0.6
	jaw_goal = 0.8
	look_goal = 1.0
	for k: String in ["head", "body", "wing_l", "wing_r"]:
		TbFx.flare(Vector3(ap.x, ap.y + 12.0, ap.z) + Vector3(randf_range(-10.0, 10.0), randf_range(-6.0, 8.0), randf_range(-10.0, 10.0)), 5.0, 3)
	TbFx.boom(ap + Vector3.UP * 14.0, 14.0)
	var gp := Vector3(tc.x, _gy(tc.x, tc.z), tc.z)
	if tc.y - gp.y < 10.0:
		_live(TbFx.tele(gp, 11.0, 0.5))
	_live(TbFx.aim_line(ap + Vector3.UP * 12.0, tc, 0.45, 0.5, 0.05))
	Sfx.play("fj_warn", -2.0, 0.9)
	_at(0.5, func() -> void:
		_live_fx.clear()
		var p2 := T + d * 26.0
		wing_lift_goal = -0.3
		jaw_goal = 0.2
		fly_track(func(u: float) -> Vector3: return ap.lerp(p2, u), 0.28, 2)
		TbFx.claw(tc, d, d.cross(Vector3.UP) * (1.0 if i % 2 == 0 else -1.0), 6.5)
		Sfx.play("boss_td_claw", 4.0, 1.1)
		_cam(tc, 0.35))
	for k in 6:
		_at(0.52 + 0.05 * float(k), func() -> void:
			var pc := player.center()
			if pc.distance_to(tc) < 10.0 or pt("hand_l").distance_to(pc) < 8.0 or pt("hand_r").distance_to(pc) < 8.0 or pt("head").distance_to(pc) < 8.0:
				_hit("%s_%d" % [tag, i], {"dmg": 16.0, "heavy": true, "kb": 26.0, "launch": "fwd", "dir": (d + Vector3.UP * 0.35).normalized()}, tc - d * 6.0))


## 焚天光炮：蓄力（地上一串小圈 = 光炮要扫过的路）→ 一道光炮沿那条弧扫过去 → 扫过的地方 0.9 秒后一路炸起火柱。
## 光炮本身要躲（冲到圈的另一边 / 飞高），地上那一串圈也别站
func _a_ray() -> void:
	_begin("ray", 15.0)
	var tp := tgt_pos()
	var d := _flat(tp - global_position)
	var aim := atan2(-d.x, -d.z)
	var o := global_position
	var D := clampf(_hd(tp, o), 34.0, 115.0)
	var air := tp.y - _gy(tp.x, tp.z) > 8.0
	var side := 1.0 if _dice() < 0.5 else -1.0
	var charge := 1.25
	var dur := 1.7
	var gpt := func(u: float) -> Vector3:
		var a := aim + side * lerpf(0.85, -0.85, u)
		var p := Vector3(o.x - sin(a) * D, 0.0, o.z - cos(a) * D)
		p.y = tp.y + 1.0 if air else _gy(p.x, p.z)
		return p
	f_face = 2
	_yaw_goal = aim + side * 0.85
	_turn = 2.6
	look_goal = 0.0
	fly_to(o, 20.0, 40.0)
	jaw_goal = 0.35
	thr_goal = 1.0
	wing_lift_goal = 0.5
	_warn(o)
	Sfx.play("boss_td_roar_short", 0.0, 1.1)
	_at(0.35, func() -> void: TbFx.inhale(mouth_pos, charge - 0.35, 20.0))
	var tag := "ray%d" % _n
	# 预警：一串小圈沿着弧铺过去
	var marks := 13
	if not air:
		for k in marks:
			var p: Vector3 = gpt.call(float(k) / float(marks - 1))
			_live(TbFx.tele(p, 5.5, charge + dur * float(k) / float(marks - 1) + 0.9))
	_live(TbFx.aim_line(mouth_pos(), gpt.call(0.0), charge, 0.4))
	var st := {"on": false, "k": 0, "wr": 0.0, "em": 0.0, "end": Vector3.ZERO}
	var t0 := _t
	var end_of := func(u: float) -> Vector3:
		var m := mouth_pos()
		var g: Vector3 = gpt.call(u)
		if not air:
			return g
		var dir := (g - m).normalized()
		return m + dir * _los(m, m + dir * 220.0, 12.0, 5.0)
	_at(maxf(charge - 0.6, 0.0), func() -> void: Sfx.play("boss_td_laser", 4.0))      # 前 0.6 秒聚能
	_at(charge, func() -> void:
		st["on"] = true
		st["end"] = end_of.call(0.0)
		jaw_goal = 1.0
		wing_lift_goal = -0.1
		_cam(global_position, 0.5)
		TbFx.beam(mouth_pos, func() -> Vector3: return st["end"], 3.4, dur))
	_atk_tick = func(dt: float) -> void:
		if not bool(st["on"]):
			return
		var u := clampf((_t - t0 - charge) / dur, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		_yaw_goal = aim + side * lerpf(0.85, -0.85, e)
		_turn = 8.0
		var m := mouth_pos()
		var end: Vector3 = end_of.call(e)
		st["end"] = end
		neck_pitch_add = clampf(atan2(end.y - m.y, maxf(_hd(end, m), 8.0)) + 0.15, -0.7, 0.5)
		# 落点的火
		var em := float(st["em"]) + dt * (14.0 if TbFx.lite else 30.0)
		while em >= 1.0:
			em -= 1.0
			var out := Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.5), randf_range(-1.0, 1.0)).normalized()
			TbFx.puff(end + out * 2.0, out * randf_range(14.0, 26.0), randf_range(0.4, 0.7), 3.0, randf_range(6.0, 9.0), randf_range(0.6, 1.0), 1.5, 1.5, 3.0)
		st["em"] = em
		# 打主角：光炮是一根粗 4.5 米的柱子
		var pc := player.center()
		var ab := end - m
		var uu := clampf((pc - m).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
		if (m + ab * uu).distance_to(pc) < 4.8:
			_hit(tag, {"dmg": 22.0, "heavy": true, "kb": 26.0, "launch": "fwd", "ranged": true, "dir": (ab.normalized() + Vector3.UP * 0.3).normalized()}, m)
		# 扫过的地方：0.9 秒后炸
		if not air:
			while int(st["k"]) < marks and float(int(st["k"])) / float(marks - 1) <= e + 0.001:
				var k := int(st["k"])
				st["k"] = k + 1
				var p: Vector3 = gpt.call(float(k) / float(marks - 1))
				TbFx.char_mark(p, 7.0)
				_at(0.9, func() -> void: _pillar(p, 6.0, "%s_x%d" % [tag, k], 16.0, 45.0))
		var wt := float(st["wr"]) - dt
		if wt <= 0.0 and wreck != null:
			wt = 0.08
			wreck.call("hit", end + Vector3.UP * 3.0, 8.0, 3.2, ab.normalized(), true, true)
		st["wr"] = wt
	_at(charge + dur, func() -> void:
		st["on"] = false
		_atk_tick = Callable()
		_pose_reset()
		_turn = 1.0)
	_end_at(charge + dur + 1.3)


## 一根从地里冲上来的火柱：r 米内、离地 top 米以下挨打
func _pillar(p: Vector3, r: float, tag: String, dmg: float, top := 70.0) -> void:
	TbFx.pillar(p, r * 1.6, top, true)
	TbFx.burst(p, r * 0.9)
	Sfx.play_at("boss_td_firewall", p, 0.0, randf_range(0.95, 1.1), 30.0, 220.0)
	_cam(p, 0.18)
	var pc := player.center()
	if _hd(pc, p) < r + 0.5 and pc.y - p.y < top and pc.y - p.y > -3.0:
		_hit(tag, {"dmg": dmg, "heavy": true, "kb": 18.0, "launch": "up"}, p)
	_blast(p + Vector3.UP * 4.0, r, 2.6, Vector3.UP, true)
	_zone_disc(p, r * 0.6, 3.0)


## 天火阵：仰天一啸，主角脚下和周围一圈六个预警圈，1 秒后火柱冲天；连三波，每波重新对着主角。一直走别停
func _a_pillars() -> void:
	_begin("pillars", 14.0)
	f_face = 0
	look_goal = 0.3
	neck_pitch_add = 0.6
	jaw_goal = 0.8
	wing_lift_goal = 0.6
	thr_goal = 1.0
	fly_to(global_position, 20.0, 30.0)
	_warn(global_position)
	Sfx.play("boss_td_roar_short", 2.0, 0.9)
	var tag := "pil%d" % _n
	for w in 3:
		_at(0.5 + 0.95 * float(w), func() -> void:
			var tp := tgt_pos() + _flat(tgt_vel()) * minf(tgt_vel().length(), 12.0) * 0.4
			var rot := randf() * TAU
			Sfx.play("fj_warn", -4.0, 0.8)
			for k in 7:
				var p := tp
				if k > 0:
					p += Vector3(cos(rot + float(k) * TAU / 6.0), 0.0, sin(rot + float(k) * TAU / 6.0)) * 17.0
				p.y = _gy(p.x, p.z)
				TbFx.tele(p, 7.0, 1.0)
				_at(1.0, func() -> void: _pillar(p, 7.0, "%s_%d_%d" % [tag, w, k], 15.0)))
	_at(0.5 + 0.95 * 2.0 + 1.1, _pose_reset)
	_end_at(0.5 + 0.95 * 2.0 + 1.9)


# ====================================================================
# 大招「衔烛·归墟」（三阶开场放一次）：龙在断塔上头顶撑开一个黑洞，三枚日核绕着塔转、被它一点点吸进去；
# 16 秒里打碎三枚日核 → 黑洞塌回它自己身上、坠地长破绽；没打完 → 黑洞先胀后缩、炸开，全场挨打（塔底下 / 断塔背后照不到）。
# 变量名里的 sun 是早先「日轮」那版留下的，现在指这个黑洞
# ====================================================================

const ULT_LEN := 16.0
const CORE_HP := 0.022           # 每枚日核的血 = 总血 × 这个


## 断塔的顶面（没断 = 大展望台顶）离塔脚多高
func stump_y() -> float:
	return cut_y if tower_cut else deck_y


## 黑洞在哪（龙头上方；越大抬得越高，光环别压到头）
func sun_pos() -> Vector3:
	return global_position + Vector3.UP * (height + 12.0 + _sun_r * 2.8)


var _sun_r := 7.0                # 黑洞现在多大（视界半径，米）


func _ult_begin() -> void:
	ult_done = true
	ult_left = ULT_LEN
	_ult_t = 0.0
	ult_state.emit(true)
	_pose_reset()
	landed = false
	auto_anim = true
	f_face = 0
	look_goal = 0.0
	fly_to(tower + Vector3.UP * (stump_y() + 52.0), 40.0, 40.0)
	_dcall("cine_ult")
	neck_pitch_add = 0.8
	jaw_goal = 1.0
	thr_goal = 1.0
	wing_lift_goal = 0.6
	Sfx.play("boss_td_roar", 4.0, 0.92)
	Sfx.play("elem_void_cast", 2.0, 0.7)
	_warn(global_position)
	_sun_r = 7.0
	_sun = TbFx.hole(sun_pos(), _sun_r)
	Vfx.space_ring(sun_pos(), 60.0, Color(0.7, 0.85, 1.0), 0.9, 0.1)
	# 整个场子的倒计时圈：填满 = 黑洞炸开
	var g := Vector3(tower.x, _gy(tower.x + 60.0, tower.z), tower.z)
	_live(TbFx.tele(g + Vector3.UP * 0.3, 88.0, ULT_LEN, {"kind": 2.0}))
	_free_cores()
	for i in 3:
		var p := BkPart.new()
		p.host = self
		p.part = "suncore"
		p.display_name = "日核"
		p.body_r = 4.5
		p.own_max = max_hp * CORE_HP
		p.own_hp = p.own_max
		p.chips = [FIRE, CRIMSON, Color(1.0, 0.95, 0.8), Color(0.3, 0.05, 0.1)]
		p.top_level = true
		p.name = "SunCore%d" % i
		p.set_meta("detached", true)
		add_child(p)
		p.global_position = _core_pos(i, 0.0)
		var e: Array = [p, null, null]
		_cores.append(e)
		# 先让黑洞自己张开（头 1.2 秒画面里只有它），三枚日核再一枚接一枚点着、各牵一道光喂上去
		_at(1.2 + 0.3 * float(i), func() -> void:
			if state != S.ULT or not is_instance_valid(p) or p.broken:
				return
			e[1] = TbFx.star(p.global_position, 5.5)
			var p_ref: WeakRef = weakref(p)
			e[2] = TbFx.beam(func() -> Vector3:
				var pp := p_ref.get_ref() as Node3D
				return pp.global_position if pp != null else sun_pos(), sun_pos, 0.7, ULT_LEN + 1.0 - _ult_t, {"mouth": false})
			Sfx.play("ice_form", 0.0, 0.7 + 0.12 * float(i)))
	cores_left = 3


## 第 i 枚日核绕着塔转到哪了（半径 58 米，三枚高度不一样：16 / 34 / 52 米）
func _core_pos(i: int, t: float) -> Vector3:
	var a := t * 0.3 + float(i) * TAU / 3.0
	return Vector3(tower.x + cos(a) * 58.0, tower.y + 16.0 + 18.0 * float(i) + 3.0 * sin(t * 1.3 + float(i)), tower.z + sin(a) * 58.0)


## 蓄归墟时镜头该盯哪：离 pc 最近的一枚还没碎的日核；不在蓄 / 都碎了 → null（导演的取景点调）
func core_focus(pc: Vector3) -> Variant:
	if state != S.ULT or _cores.is_empty():
		return null
	var best: Variant = null
	var bd := 1.0e9
	for e: Array in _cores:
		var p := e[0] as BkPart
		if p == null or not is_instance_valid(p) or p.broken:
			continue
		var d := p.global_position.distance_to(pc)
		if d < bd:
			bd = d
			best = p.global_position
	return best


func _free_cores() -> void:
	for e: Array in _cores:
		for n: Variant in e:
			if n != null and is_instance_valid(n):
				if n is BkPart:
					(n as BkPart).broken = true
					(n as BkPart).set_foe(false)
				(n as Node).queue_free()
	_cores.clear()


func _tick_ult(dt: float) -> void:
	_ult_t += dt
	var k := clampf(_ult_t / ULT_LEN, 0.0, 1.0)
	if _sun != null and is_instance_valid(_sun):
		_sun.global_position = sun_pos()
		_sun_r = lerpf(7.0, 16.0, k)
		_sun.set_meta("r", _sun_r)
		_sun.set_meta("power", 1.0 + 1.3 * k)
	for i in _cores.size():
		var e: Array = _cores[i]
		var p := e[0] as BkPart
		if p == null or not is_instance_valid(p) or p.broken:
			continue
		p.global_position = _core_pos(i, _ult_t)
		if e[1] != null and is_instance_valid(e[1]):
			(e[1] as Node3D).global_position = p.global_position
	_dcall("ult_k", [k])
	# 还剩 6 秒：把黑洞照不到的地方标在地上（塔底下、倒插的天线背后）
	if _ult_t >= ULT_LEN - 6.0 and _ult_t - dt < ULT_LEN - 6.0:
		_shade_preview(ULT_LEN - _ult_t + 0.9)
	# 蓄的时候也不闲着：隔一会儿往主角身上砸一颗
	if not puppet and int(_ult_t / 1.8) != int((_ult_t - dt) / 1.8) and _ult_t > 2.8 and _ult_t < ULT_LEN - 1.6:
		var tp := tgt_pos() + _flat(tgt_vel()) * minf(tgt_vel().length(), 12.0) * 0.6
		_meteor(tp, 8.0, 1.4, "um%d" % int(_ult_t / 1.8), 13.0)
	super(dt)


## 黑洞照不到的地方：沿场子一圈圈采样，被塔 / 断塔挡住的点落一块冷色的影子（留到炸完）
func _shade_preview(dur: float) -> void:
	var sp := sun_pos()
	var na := 12 if mobile else 22
	for ai in na:
		var a := TAU * float(ai) / float(na)
		_at(0.03 * float(ai), func() -> void:
			if state != S.ULT:
				return
			var r := 9.0
			while r < 87.0:
				var p := Vector3(tower.x + cos(a) * r, 0.0, tower.z + sin(a) * r)
				p.y = _gy(p.x, p.z)
				var c := p + Vector3.UP * 1.6
				if _los(sp, c, 20.0, 3.0) < sp.distance_to(c) - 3.0 or _dcall("los_blocked", [sp, c]) == true:
					_live(TbFx.tele(p + Vector3.UP * 0.1, maxf(5.0, r * TAU / float(na) * 0.62), 0.5, {"kind": 1.0, "col": Color(0.2, 0.95, 0.7), "hold": dur}))
				r += 9.0)


func _ult_end(cleared: bool) -> void:
	_dcall("ult_k", [0.0])
	ult_left = -1.0
	ult_state.emit(false)
	var sp := sun_pos()
	var left := cores_left
	_free_cores()
	_live_fx.clear()
	_pose_reset()
	if cleared:
		# 三枚日核都碎了：黑洞没了吃的，塌回它自己身上 → 坠地，长破绽
		_hole_end(_sun, 0.45, false)
		_sun = null
		TbFx.star(sp, 46.0, true, 0.6)
		TbFx.burst(sp, 22.0, false)
		TbFx.boom(sp, 40.0)
		TbFx.shards(sp, 3.0, 12 if mobile else 26, 1.4)
		ComicSfx.pop(sp, "BREAK!", {"size": 2.0, "tilt": -0.08})
		Sfx.play("boss_td_core_break", 5.0, 0.8)
		Combat.hitstop(0.18, 0.0)
		_cam(sp, 0.9)
		_down(9.0)
		return
	# 没打完：黑洞炸开，全场挨打；躲在塔腿 / 断塔 / 楼后面（黑洞照不到）只吃四分之一
	state = S.ATTACK
	atk = "nova"
	_n += 1
	var n := _n
	var sun_ref: WeakRef = weakref(_sun) if _sun != null else null
	_sun = null
	jaw_goal = 1.0
	neck_pitch_add = 0.8
	wing_lift_goal = 0.7
	Sfx.play("boss_td_hole_boom", 6.0, 1.15)
	_hole_end(sun_ref.get_ref() as Node3D if sun_ref != null else null, 0.9, true)
	_at(0.9, func() -> void:
		var pc := player.center()
		var dmg := 45.0 + 10.0 * float(left)
		var shade: bool = _los(sp, pc, 20.0, 3.0) < sp.distance_to(pc) - 3.0 or _dcall("los_blocked", [sp, pc]) == true
		if shade:
			dmg *= 0.25
			ComicSfx.pop(pc + Vector3.UP * 3.0, "SAFE!", {"size": 1.0})
		_hit("nova%d" % n, {"dmg": dmg, "heavy": true, "kb": 10.0 if shade else 44.0, "launch": "" if shade else "fwd", "brk": not shade}, sp)
		_nova_fx(sp))
	_at(1.6, _pose_reset)
	_end_at(2.6)


## 黑洞收场（dur 秒，演完自己删）：swell = 先胀到一倍半再塌成一个点（要炸了），否则直接塌掉
func _hole_end(sn: Node3D, dur: float, swell: bool) -> void:
	if sn == null or not is_instance_valid(sn):
		return
	var r0 := float(sn.get_meta("r", 10.0))
	var ref: WeakRef = weakref(sn)
	BkFx.run(dur + 0.05, func(_nd: Node3D, t: float, _dt: float) -> void:
		var h := ref.get_ref() as Node3D
		if h == null:
			return
		var u := clampf(t / dur, 0.0, 1.0)
		if u >= 1.0:
			h.queue_free()
			return
		var k := 1.0
		if swell and u < 0.4:
			var a := u / 0.4
			k = lerpf(1.0, 1.5, 1.0 - (1.0 - a) * (1.0 - a))
		else:
			var b := (u - 0.4) / 0.6 if swell else u
			k = lerpf(1.5 if swell else 1.0, 0.06, b * b)
		h.set_meta("r", r0 * k)
		h.set_meta("power", 2.3 + 2.0 * u))


## 黑洞炸开的画面 + 把外圈还立着的楼全掀了
func _nova_fx(sp: Vector3) -> void:
	var g := Vector3(tower.x, _gy(tower.x + 60.0, tower.z), tower.z)
	TbFx.star(sp, 130.0, true, 0.7)
	TbFx.burst(sp, 34.0, false)
	TbFx.boom(sp, 60.0)
	TbFx.wave(g, 12.0, 150.0, 30.0, 1.1, {"vis": 3.0, "kick": false})
	TbFx.wave(Vector3(g.x, sp.y, g.z), 12.0, 190.0, 14.0, 0.9, {"air": true, "vis": 3.0})
	Vfx.space_ring(sp, 90.0, Color(0.7, 0.85, 1.0), 0.9, 0.1)
	Combat.hitstop(0.14, 0.0)
	_cam(player.global_position, 1.0)
	Sfx.play("fist_boom", 2.0, 0.5)
	Sfx.play("quake", 4.0, 0.6)
	ComicSfx.pop(sp + Vector3.DOWN * 30.0, "归墟", {"size": 3.0, "tilt": -0.05})
	for i in (10 if mobile else 20):
		var a := TAU * float(i) / 20.0 + randf() * 0.2
		var rr := randf_range(40.0, 84.0)
		_at(0.05 + rr / 150.0, func() -> void:
			var p := Vector3(tower.x + cos(a) * rr, 0.0, tower.z + sin(a) * rr)
			p.y = _gy(p.x, p.z)
			TbFx.burst(p, randf_range(6.0, 10.0))
			_zone_disc(p, 5.0, 4.0))
	_dcall("nova", [sp])
	# 外圈还立着的楼一栋接一栋倒下去：从黑洞正下方那一侧起，两路沿着圈往对面合拢（一栋隔 0.2 秒——关卡同时演的倒塌有上限，
	# 一起推会有一半直接没掉）。不挂在招式的定时器上（大招收了也要倒完）；中途退场（塔和楼复原了）就停
	if level != null and level.has_method("dk_ring") and level.has_method("dk_flatten"):
		var ring: Array = level.call("dk_ring")
		var a0 := atan2(sp.z - tower.z, sp.x - tower.x) + randf_range(-0.5, 0.5)
		var order: Array = []
		for e: Dictionary in ring:
			if not bool(e.get("alive", true)):
				continue
			var c := Vector3((float(e["x0"]) + float(e["x1"])) * 0.5, 0.0, (float(e["z0"]) + float(e["z1"])) * 0.5)
			order.append([absf(angle_difference(a0, atan2(c.z - tower.z, c.x - tower.x))), int(e["i"]), _flat(c - tower)])
		order.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		var lv := level
		var dr := director
		var st := {"i": 0}
		BkFx.run(0.6 + 0.2 * float(order.size()), func(_nd: Node3D, t: float, _dt: float) -> void:
			if not is_instance_valid(lv) or not is_instance_valid(dr) or int(dr.get("state")) != 2:
				return
			while int(st["i"]) < order.size() and t >= 0.25 + 0.2 * float(st["i"]):
				var o: Array = order[int(st["i"])]
				st["i"] = int(st["i"]) + 1
				lv.call("dk_flatten", int(o[1]), o[2]), sp)


func _dcall(m: String, args: Array = []) -> Variant:
	if director != null and director.has_method(m):
		return director.callv(m, args)
	return null


# ====================================================================
# 转阶段
# ====================================================================

func _on_shift(to: int) -> void:
	_pose_reset()
	landed = false
	if to == 1:
		_shift_sky()
	else:
		_shift_sun()


## 一 → 二「焚天」：半空里人立长啸（一圈火浪把人推开）→ 仰头吸气 → 一道光柱打上天，落点烧开一圈白炽的锋面、把暮色天一路烧成翻滚的火云天幕 →
## 天眼里落下第一阵天火（砸人、砸楼）→ 升上去绕塔盘旋。二阶全程天上隔一会儿落一颗天火
const SKY_BEAM := 2.9

func _shift_sky() -> void:
	auto_anim = false
	f_face = 0
	_turn = 2.4
	fly_to(global_position + Vector3.UP * 6.0, 14.0, 30.0)
	_play(A_ACT, 0.9, 0.2)
	jaw_goal = 1.0
	thr_goal = 1.0
	wing_lift_goal = 0.6
	neck_pitch_add = 0.4
	look_goal = 0.0
	_at(0.62, func() -> void:
		_hold(A_ACT, 0.58)
		var g := Vector3(global_position.x, _gy(global_position.x, global_position.z), global_position.z)
		_shock(g, 10.0, 52.0, "sh1_%d" % _n, 3.6, 8.0, 1.5)
		TbFx.boom(body_center(), 30.0)
		TbFx.wave(body_center(), 10.0, 60.0, 3.0, 0.7, {"air": true, "vis": 2.0})
		Sfx.play("fist_boom", 3.0, 0.5))
	# 仰头吸气
	var t_fire := 1.75
	_at(0.95, func() -> void:
		jaw_goal = 0.5
		neck_pitch_add = 0.8
		f_auto = false
		f_pitch_goal = 0.5
		f_roll_goal = 0.0
		TbFx.inhale(mouth_pos, t_fire - 0.95, 20.0)
		_warn(global_position)
		_dcall("cine_sky", [t_fire - 0.95 + SKY_BEAM + 0.6]))
	_at(t_fire, func() -> void:
		jaw_goal = 1.0
		# 光柱往它身后的天上打（从主角这边看：越过龙、落在它后上方那片天）
		var away := _flat(global_position - tgt_pos()) if tgt() != null else _fwd()
		var hd := (away * 0.62 + Vector3.UP * 0.78).normalized()
		_jet_end = mouth_pos() + hd * 1400.0
		_jet = TbFx.beam(mouth_pos, func() -> Vector3: return mouth_pos() + hd * 1400.0, 2.6, SKY_BEAM, {"heat": 1.0})
		Sfx.play("boss_td_laser", 4.0, 0.9)
		Sfx.play("fist_boom", 2.0, 0.4)
		_cam(global_position, 0.7)
		TbFx.boom(mouth_pos(), 16.0)
		_dcall("sky_ignite", [hd, SKY_BEAM])
		sky_lit = true
		# 光柱打着的时候：身上一圈圈空间波动、嘴边往上卷的火
		var st := {"em": 0.0, "ring": 0.0}
		_atk_tick_shift = func(dt: float) -> void:
			var em := float(st["em"]) + dt * (8.0 if TbFx.lite else 18.0)
			var mouth := mouth_pos()
			while em >= 1.0:
				em -= 1.0
				var j := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
				TbFx.puff(mouth + hd * 3.0 + j * 2.0, hd * randf_range(50.0, 80.0) + j * 9.0, randf_range(0.45, 0.7), 2.6, randf_range(5.0, 8.0), randf_range(0.6, 1.0), 1.8, 0.6, 0.0)
			st["em"] = em
			var rt := float(st["ring"]) - dt
			if rt <= 0.0:
				rt = 0.42
				Vfx.space_ring(mouth, 12.0, col_main, 0.5, 0.06)
				_cam(global_position, 0.18)
			st["ring"] = rt)
	# 第一阵天火：天烧开一半就开始落（一半追人、一半砸外圈的楼）
	var n := 8 if mobile else 14
	for i in n:
		_at(t_fire + 1.3 + 0.24 * float(i), func() -> void:
			var tp := tgt_pos()
			var p := _rand_ring_spot(tp)
			if i % 3 == 0:
				p = tp + _flat(tgt_vel()) * minf(tgt_vel().length(), 12.0) * 0.8 + Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0))
			_meteor(p, 9.0, 1.6, "sf%d_%d" % [_n, i], 14.0))
	_at(t_fire + SKY_BEAM, func() -> void:
		_atk_tick_shift = Callable()
		_jet = null
		_pose_reset()
		_loop_play(A_HOVER, 1.0, 0.4)
		Sfx.play("boss_td_roar", 2.0))
	_at(t_fire + SKY_BEAM + 0.5, func() -> void:
		if state == S.SHIFT:      # 跟演的一边慢半拍时，下一招可能已经开了
			state = S.IDLE
		_sky_t = 2.0
		_gap = 0.5)


## 二阶：天上隔一会儿落一颗天火（追着主角的走位，带预警圈），外圈的楼也挨一颗。龙趴在地上露破绽的时候停
func _tick_skyfire(dt: float) -> void:
	if phase != 1 or not sky_lit or puppet or tgt() == null:
		return
	if state != S.IDLE and state != S.ATTACK:
		return
	_sky_t -= dt
	if _sky_t > 0.0:
		return
	_sky_t = randf_range(2.6, 3.6)
	_sky_n += 1
	var tp := tgt_pos()
	var tv := tgt_vel()
	# 火狱环把人关在圈里的时候不再往他头上补（圈里已经没多少地方能躲），只砸场边
	if not (state == S.ATTACK and atk == "ring"):
		_meteor(tp + _flat(tv) * minf(tv.length(), 14.0) * 1.1 + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)), 8.5, 1.6, "sky%d" % _sky_n, 13.0)
	if not mobile or _sky_n % 2 == 0:
		_at(0.5, func() -> void: _meteor(_rand_ring_spot(tp), 9.0, 1.6, "skyb%d" % _sky_n, 13.0))


## 二 → 三：飞到塔外 → 蓄力 → 一道光炮横着把塔熔断，上半截倒下来 → 全身烧成白金 → 回到断塔上空接大招
func _shift_sun() -> void:
	auto_anim = true
	f_face = 1
	look_goal = 0.0
	_loop_play(A_FLY, 1.2, 0.3)
	var tp := tgt_pos()
	# 开炮的位置：从主角看过去，塔的侧面 150 米外（光炮横着从主角眼前切过去）
	var pd := _flat(tp - tower)
	var sd := pd.rotated(Vector3.UP, 1.15 * _orb_dir)
	var P := Vector3(tower.x + sd.x * 150.0, tower.y + cut_y + 14.0, tower.z + sd.z * 150.0)
	var p0 := global_position
	var c1 := (p0 + P) * 0.5 + Vector3.UP * 40.0 + _flat(p0 - tower) * 40.0
	var t_fly := clampf(p0.distance_to(P) / 70.0, 1.8, 3.2)
	fly_track(func(u: float) -> Vector3: return p0.lerp(c1, u).lerp(c1.lerp(P, u), u), t_fly, 1)
	var charge := 1.5
	var dur := 1.6
	var cut := tower + Vector3.UP * cut_y
	var to_t := _flat(cut - P)
	var st := {"on": false, "end": cut}
	var t0 := _t
	_at(t_fly, func() -> void:
		f_face = 2
		_yaw_goal = atan2(-to_t.x, -to_t.z)
		_turn = 3.0
		jaw_goal = 0.35
		thr_goal = 1.0
		wing_lift_goal = 0.6
		Sfx.play("boss_td_roar_short", 3.0)
		_warn(P)
		TbFx.inhale(mouth_pos, charge, 26.0)
		_live(TbFx.aim_line(mouth_pos(), cut + to_t * 120.0, charge, 0.8)))
	_at(t_fly + charge - 0.5, func() -> void: _dcall("cine_cut", [dur]))
	_at(t_fly + charge, func() -> void:
		_live_fx.clear()
		st["on"] = true
		jaw_goal = 1.0
		wing_lift_goal = -0.1
		Sfx.play("boss_td_laser", 5.0, 0.95)
		Sfx.play("fist_boom", 2.0, 0.45)
		_cam(player.global_position, 0.6)
		TbFx.beam(mouth_pos, func() -> Vector3: return st["end"], 4.6, dur)
		_dcall("tower_cut_begin", [P, dur]))
	# 光炮：从塔的一边扫到另一边（塔在 120 米高处宽 50 米上下），穿过去再打 150 米
	var sw := to_t.cross(Vector3.UP)
	_atk_tick_shift = func(dt: float) -> void:
		if not bool(st["on"]):
			return
		var u := clampf((_t - t0 - t_fly - charge) / dur, 0.0, 1.0)
		var through := cut + sw * lerpf(-34.0, 34.0, u * u * (3.0 - 2.0 * u))
		var m := mouth_pos()
		var dir := (through - m).normalized()
		st["end"] = m + dir * (m.distance_to(through) + 150.0)
		_yaw_goal = atan2(-dir.x, -dir.z)
		_turn = 6.0
		if randf() < dt * 40.0:
			var out := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0), randf_range(-1.0, 1.0)).normalized()
			TbFx.puff(through + out * 3.0, out * randf_range(16.0, 30.0), randf_range(0.5, 0.8), 4.0, randf_range(8.0, 12.0), randf_range(0.6, 1.0), 1.5, 1.4, 2.0)
		var pc := player.center()
		var ab: Vector3 = (st["end"] as Vector3) - m
		var uu := clampf((pc - m).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
		if (m + ab * uu).distance_to(pc) < 6.0:
			_hit("cut%d" % _n, {"dmg": 24.0, "heavy": true, "kb": 30.0, "launch": "fwd", "ranged": true}, m)
	_at(t_fly + charge + dur, func() -> void:
		st["on"] = false
		_atk_tick_shift = Callable()
		tower_cut = true
		_pose_reset()
		heat_goal = 1.0
		_dcall("tower_cut_end", [to_t])
		_cam(player.global_position, 0.8)
		Sfx.play("boss_td_roar", 4.0)
		jaw_goal = 1.0
		neck_pitch_add = 0.5
		wing_lift_goal = 0.6
		TbFx.boom(body_center(), 40.0))
	var t_back := t_fly + charge + dur + 1.6
	_at(t_back, func() -> void:
		_pose_reset()
		f_face = 1
		fly_to(tower + Vector3.UP * (cut_y + 52.0), 50.0, 40.0))
	_at(t_back + 3.4, func() -> void:
		if state == S.SHIFT:      # 跟演的一边慢半拍时，下一招可能已经开了
			state = S.IDLE
		_gap = 0.3
		if not puppet and not ult_done:
			attack("ult"))


var _atk_tick_shift := Callable()     # 转阶段时每帧要跑的（SHIFT 状态不走 _tick_attack）


# ====================================================================
# 破绽 / 击败
# ====================================================================

func _on_part_broken(p: BkPart) -> void:
	if p.part == "suncore":
		cores_left = maxi(cores_left - 1, 0)
		Sfx.play("boss_td_core_break", 4.0)
		TbFx.burst(p.global_position, 9.0, false)
		for e: Array in _cores:
			if e[0] == p:
				for j in [1, 2]:
					if e[j] != null and is_instance_valid(e[j]):
						(e[j] as Node).queue_free()
		if cores_left == 0 and state == S.ULT and not puppet:
			net_event.emit("ue", [])
			_ult_end(true)
		return
	if p.part.begins_with("wing") and state != S.DOWN and state != S.DYING and state != S.SHIFT and state != S.ULT:
		TbFx.shards(p.global_position, 2.6, 10 if mobile else 20, 1.3)
		TbFx.burst(p.global_position, 10.0, false)
		_down(7.0 if hover > 12.0 else 5.0)


## 从 p0 掉下去落在哪：正下方；在塔肚子里 / 塔顶上就挪到主角那一面的塔前空地，出了场子就拉回来
func _crash_point(p0: Vector3) -> Vector3:
	var off := Vector3(p0.x - tower.x, 0.0, p0.z - tower.z)
	if off.length() < 58.0:
		off = _flat(tgt_pos() - tower) * 62.0 if tgt() != null else Vector3.RIGHT * 62.0
	elif off.length() > 82.0:
		off = off.normalized() * 82.0
	return over(tower.x + off.x, tower.z + off.z, 0.0)


## 往下栽（破绽 / 击败共用）：返回落地要几秒
func _fall(g_acc: float) -> float:
	var p0 := global_position
	var gp := _crash_point(p0)
	if p0.y - gp.y < 5.0 and _hd(p0, gp) < 6.0:
		fly_to(gp, 30.0, 80.0)
		return 0.3
	var fall := clampf(sqrt(2.0 * maxf(p0.y - gp.y, 4.0) / g_acc), 0.6, 2.6)
	f_auto = false
	f_pitch_goal = -0.55
	f_roll_goal = 0.6
	fly_track(func(u: float) -> Vector3: return Vector3(lerpf(p0.x, gp.x, u), p0.y + (gp.y - p0.y) * u * u, lerpf(p0.z, gp.z, u)), fall, 0)
	return fall


func _crash_fx(word: String) -> void:
	var g := Vector3(global_position.x, _gy(global_position.x, global_position.z), global_position.z)
	_impact_fx(g, 18.0, 1.1, word)
	TbFx.burst(g, 12.0)
	_blast(g + Vector3.UP * 3.0, 16.0, 3.4, Vector3.DOWN, false)
	if wreck != null:
		wreck.call("ring", g, 16.0, g.y + 6.0, 9.0, 8.0, 3.0)


## 破绽：折翼 / 黑洞反噬 → 栽到地上趴着（炉心 ×1.6）→ sec 秒后重新飞起来
func _down(sec: float) -> void:
	_cancel()
	state = S.DOWN
	down_left = sec
	downed.emit(sec)
	auto_anim = false
	landed = false
	f_face = 2
	_yaw_goal = _yaw
	jaw_goal = 0.7
	Sfx.play("boss_td_roar_short", 2.0, 1.1)
	_play(A_HURT, 1.0, 0.1)
	_loop = A_HURT
	var fall := _fall(70.0)
	_at(maxf(fall - 1.0, 0.0), func() -> void: Sfx.play("boss_td_fall", 4.0))      # 1 秒处砸地
	_at(fall, func() -> void:
		f_auto = true
		f_pitch_goal = 0.0
		f_roll_goal = 0.0
		landed = true
		jaw_goal = 0.0
		_play(A_LAND, 1.0, 0.12, 1.3)
		if fall > 0.45:
			_crash_fx("CRASH!"))
	_at(fall + 1.9, func() -> void: _hold(A_LAND, 3.5))
	_at(maxf(sec, fall + 2.2), func() -> void:
		_play(A_LAND, 1.0, 0.25, 4.9)
		Sfx.play("boss_td_wing", 3.0))
	_at(maxf(sec, fall + 2.2) + 0.75, func() -> void:
		landed = false
		state = S.IDLE
		_gap = 0.8
		auto_anim = true
		_loop_play(A_HOVER, 1.0, 0.3))


## 击败：慢镜头里栽下来 → 趴在地上，火从尾巴烧到头，烧成一地火星和往天上卷的金翎
func _die() -> void:
	if not puppet:
		net_event.emit("die", [])
	_cancel()
	state = S.DYING
	hp = 0.0
	for p: BkPart in parts.values():
		p.set_foe(false)
	_free_cores()
	if _sun != null and is_instance_valid(_sun):
		_sun.queue_free()
	_sun = null
	_atk_tick_shift = Callable()
	Combat.hitstop(0.25, 0.0)
	Combat.slowmo(0.25, 0.6, 0.7)
	Sfx.play("boss_td_roar_short", 3.0, 0.8)
	auto_anim = false
	landed = false
	f_face = 2
	_yaw_goal = _yaw
	jaw_goal = 1.0
	neck_pitch_add = 0.4
	heat_goal = 1.0
	_play(A_HURT, 0.8, 0.1)
	_loop = A_HURT
	var fall := _fall(40.0)
	_at(fall, func() -> void:
		f_auto = true
		f_pitch_goal = 0.0
		f_roll_goal = 0.0
		landed = true
		_play(A_LAND, 0.9, 0.12, 1.3)
		if fall > 0.45:
			_crash_fx(""))
	_at(fall + 1.7, func() -> void:
		_hold(A_LAND, 3.6)
		jaw_goal = 0.0
		neck_pitch_add = 0.0)
	var t_b := fall + 2.0
	var burn_len := 3.4
	_at(t_b, func() -> void:
		Sfx.play("boss_td_die", 5.0)
		var st := {"acc": 0.0}
		# 2026-12-15 负责人：角色死亡「都替换」成彩色闪烁 + 电子分解 —— 这一段原来是身子从尾到头烧没（burn 0 → 1），
		# 现在只留沿身子窜的余火（身子不烧），最后 GLITCH_LEN 秒整条龙电子分解掉（下面那个 _at）
		BkFx.run(burn_len + 0.05, func(_nd: Node3D, t: float, dt: float) -> void:
			var along := clampf(t / burn_len, 0.0, 1.0)
			st["acc"] = float(st["acc"]) + dt
			if float(st["acc"]) > (0.09 if mobile else 0.05) and _m.visible:
				st["acc"] = 0.0
				var fr := pt("tail_tip").lerp(pt("head"), along)
				TbFx.embers(fr + Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0)), 6.0, 3)
				TbFx.flare(fr + Vector3(randf_range(-10.0, 10.0), randf_range(0.0, 6.0), randf_range(-10.0, 10.0)), 3.5, 2)))
	_at(t_b + burn_len - GLITCH_LEN, func() -> void:
		if Vfx.glitch_death(_m, {"big": true, "dur": GLITCH_LEN}):
			_m.visible = false)
	_at(t_b + burn_len, func() -> void:
		_on_shatter(body_center())
		died.emit())
	_at(t_b + burn_len + 0.6, func() -> void:
		state = S.DEAD
		set_physics_process(false))


const GLITCH_LEN := 1.2      # 击败收尾：整条龙电子分解多久（2026-12-15）

func _on_shatter(c: Vector3) -> void:
	var glitched := not _m.visible      # 已经电子分解掉了（_die 里提前 GLITCH_LEN 秒放的）：不再撒老的碎片
	_m.visible = false
	burn = 1.0
	TbFx.burst(c, 16.0, false)
	for i in (6 if mobile else 14):
		TbFx.embers(c + Vector3(randf_range(-18.0, 18.0), randf_range(-6.0, 8.0), randf_range(-18.0, 18.0)), 8.0, 6)
	if not glitched:
		TbFx.shards(c, 3.0, 14 if mobile else 30, 1.8)
	TbFx.boom(c, 30.0)
	ComicSfx.pop(c + Vector3.UP * 6.0, "DEFEAT!", {"size": 1.9, "tilt": -0.06})
	Sfx.play("brk_debris", 0.0, 0.9)
	_cam(c, 0.8)


# ====================================================================
# HUD / 自检
# ====================================================================

func hud_info() -> Dictionary:
	var d := super()
	if state == S.ULT:
		d["counter"] = "日核 %d/3" % cores_left
	return d


func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"part":
			if str(arg).begins_with("wing"):
				return ["金翎翼折断", Color(0.75, 1.0, 0.3), "坠地 · 炉心伤害提升", "破"]
			return []
		"ult":
			return ["衔烛 · 归墟", Color(0.72, 0.86, 1.0), "击碎三枚日核，或躲进塔影", ""]
		"won":
			return ["%s　击破" % boss_name, Color(1.0, 0.86, 0.2), "焚塔龙皇 · 已镇伏", "胜"]
		"lost":
			return ["败退", FIRE, "片刻后在塔下重整", ""]
		"flee":
			return ["脱离战斗", Color.WHITE, "龙皇回到塔上", ""]
	return super(ev, arg)


## 自检：直接切到第 ph 阶段（不演转场）；ult = false 时三阶不自动放大招
func test_phase(ph: int, with_cut := true) -> void:
	_cancel()
	phase = ph
	hp = minf(hp, max_hp * (phase_at[ph - 1] if ph > 0 else 1.0))
	phase_changed.emit(ph)
	state = S.IDLE
	landed = false
	auto_anim = true
	_gap = 99.0
	sky_lit = ph == 1
	if ph == 1:
		_dcall("sky_ignite", [Vector3(-0.45, 0.78, 0.43), 0.0, true])
	if ph >= 2:
		heat_goal = 1.0
		ult_done = true
		if with_cut and not tower_cut:
			tower_cut = true
			_dcall("tower_cut_end", [Vector3.RIGHT])
