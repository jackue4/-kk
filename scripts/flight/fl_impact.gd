extends Node
## 超能飞行 · 起飞蹬地 / 落地砸地的手感（2026-12-14 FL-02）。用户原话：「第一次起飞，跟落地时的效果很差，手感不好，
## 没有那种力量的冲击感，重点优化一下起飞时跟落地时的手感」。
## 原来：起飞 = 匀减速往上飘半秒 + 一圈细线环；落地 = 低段位直接掉下去什么都没有，高段位砸地出一道竖直剑芒（遁光时代留下的）。
## 现在（数字在 fl_tune.gd 的「起飞蹬地 / 落地砸地」一段，画面在 fl_impact_fx.gd）：
##   · 起飞：下蹲蓄力一拍（身子压低、双拳后收、镜头往里收）→ 蹬地：地面炸一圈冲击环 + 尘浪 + 地裂，顿两三帧，
##     人拉长着蹿上去（前一小半时间冲完大半高度），镜头慢半拍再追 → 冲到八成高不停，带着冲势转入飞行（推着方向就直接朝那边冲出去）
##   · 俯冲砸地（离地够高按落，哪个段位都有）：空中一顿 → 烧着扎下去 → 触地：顿帧、镜头下砸、两圈冲击环 + 尘浪 + 坑，
##     人是三点落地（单拳砸地、一腿前弓、低头），按住一拍再抬头站起来
##   · 自己掉下来（低空按落 / 蓝耗尽脱力）：触地那一下按摔得多重给土圈 / 尘浪 / 地裂，膝盖一屈
## 挂在 fl_ctl.gd 下面，Player 只经 fl_ctl 的几个转发函数碰它。故意不写 class_name：用 preload 引用。

const T := preload("res://scripts/flight/fl_tune.gd")
const Fx := preload("res://scripts/flight/fl_impact_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

enum Ph { NONE, CROUCH, RISE }

var ctl: Node                  # fl_ctl.gd（它的 player / heat / tier_idx() / launch()）
var ph := Ph.NONE
## 自检看
var stat := {"takeoffs": 0, "slams": 0, "lands": 0, "vy_top": 0.0, "slam_pow": 0.0, "land_k": 0.0, "t_crouch": 0.0, "t_rise": 0.0,
		"slam_hits": 0, "slam_dmg": 0.0, "slam_r": 0.0}

var _t := 0.0
var _h := 2.0                  # 这次蹬地要冲多高
var _grounded := true
var _under := 0.0              # 半空里起飞时脚下离地多高
var _stretch := 0.0            # 蹬出去那几帧身子拉长的程度
var _land_t := -1.0            # 触地后过了多久（-1 = 不在落地姿势里）
var _land_hold := 0.24
var _land_dur := 0.62
var _land_amp := 1.0
var _land_three := false       # 三点落地（俯冲砸地）；false = 只是屈膝
var _falling := false          # 从飞行里松手掉下来，还没着地
var _fall_v := 0.0


func _p() -> Player:
	return ctl.get("player") as Player


func _tier() -> int:
	return int(ctl.call("tier_idx"))


# ---------- 起飞 ----------

## 地面 / 半空按下「飞」（Player.toggle_flight，状态已经切成 TAKEOFF）
func takeoff_begin() -> void:
	var p := _p()
	_under = p._height_above_ground()
	_grounded = p.is_on_floor() or _under < 0.35
	_t = 0.0
	_h = (float(p.realm["rise"]) + T.TK_RISE_ADD) * (1.0 if _grounded else T.TK_AIR_K)
	_land_t = -1.0
	_falling = false
	p.velocity = Vector3.ZERO
	if not _grounded:
		_blast()
		return
	ph = Ph.CROUCH
	# 蓄力：脚边一圈往里收的细环，镜头往里收一点、视野收窄 —— 先收再放
	var col: Color = T.pal(_tier())[2]
	var ring := Vfx._sprite(p.global_position + Vector3(0.0, 0.06, 0.0), Color.WHITE.lerp(col, 0.5), 1, 2.8, false)
	ring.rotation.x = -PI * 0.5
	Vfx._fade(ring, Vector3.ONE * 0.5, T.TK_CROUCH)
	Vfx.dust(p.global_position, 4, 1.5, 0.6)
	p.cam.push_in(0.1)
	p.cam.fov_punch(-3.5)
	Sfx.play("fly_charge", -9.0)


## 蹬地那一下
func _blast() -> void:
	var p := _p()
	var ti := _tier()
	var pw := T.punch(ti)
	var tr := T.tier(ti)
	var b := float(tr["boom"])
	var fxk := float(p.realm["fx"])
	var col: Color = T.pal(ti)[2]
	stat["t_crouch"] = _t if ph == Ph.CROUCH else 0.0
	ph = Ph.RISE
	_t = 0.0
	_stretch = 1.0
	stat["takeoffs"] = int(stat["takeoffs"]) + 1
	stat["vy_top"] = 0.0
	Fx.takeoff(p.global_position, ti, _grounded, _under)
	if b > 0.0:
		Vfx.sonic_boom(p.center() + Vector3.UP * 0.6, Vector3.UP, col, clampf(fxk * b, 0.0, 1.0), 0, p)
	# 冲上去那一下身前就顶起气浪（够段位的是火）
	ctl.set("heat", maxf(float(ctl.get("heat")), minf(float(tr["heat"]), 0.5)))
	p.cam.start_dolly(T.TK_RISE * 0.8, fxk)
	p.cam.add_trauma(0.3 + 0.3 * pw if _grounded else 0.2 + 0.2 * pw)
	p.cam.fov_punch(4.0 + 5.0 * pw)
	p.cam.kick_rush(0.25 + 0.25 * pw)
	Sfx.play("fly_takeoff", -6.0 + 3.0 * pw, 1.05 - 0.1 * pw)
	if _grounded:
		Sfx.play("brk_debris", -14.0 + 2.0 * pw, 1.1)
	if Combat.slowmo_k() <= 0.0:      # 别的慢动作（完美闪避那种）正放着就不抢
		Combat.slowmo(0.06, (0.03 + 0.015 * pw) * (1.0 if _grounded else 0.6), 0.09)      # 顿两三帧：看得清脚下炸开的那一圈
	_rumble(0.5 + 0.3 * pw)


## 每帧（St.TAKEOFF，Player._takeoff 转过来）
func takeoff_tick(dt: float) -> void:
	var p := _p()
	if ph == Ph.NONE:
		# 别的脚本直接把状态改成了起飞：没有蓄力那一拍，当场蹬
		_grounded = false
		_under = 99.0
		_h = float(p.realm["rise"])
		_blast()
	_t += dt
	if ph == Ph.CROUCH:
		p.velocity = Vector3.ZERO
		if _t >= T.TK_CROUCH:
			_blast()
		return
	# 三次方缓出：一开始最快（蹬出去的），越往上越慢；冲到八成时间（已经是 99% 的高度）不等它停稳，直接转入飞行
	var u := clampf(_t / T.TK_RISE, 0.0, 1.0)
	var v := 3.0 * _h / T.TK_RISE * (1.0 - u) * (1.0 - u)
	p.velocity = Vector3.UP * v
	stat["vy_top"] = maxf(float(stat["vy_top"]), v)
	p.move_and_slide()
	if u >= 0.8:
		stat["t_rise"] = _t
		ph = Ph.NONE
		p.st = Player.St.FLY
		var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var wish := p._fly_basis() * Vector3(iv.x, 0.0, iv.y)
		if wish.length() > 0.25:
			ctl.call("launch", wish.normalized(), T.LAUNCH_K_HELD)      # 推着方向：朝那边冲出去
		else:
			ctl.call("launch", p.cam.flat_forward(), T.LAUNCH_K)


# ---------- 落地 ----------

## 开始俯冲（Player._start_dive）
func dive_begin() -> void:
	var p := _p()
	var ti := _tier()
	var pw := T.punch(ti)
	var fxk := float(p.realm["fx"])
	_falling = false
	Sfx.play("fly_dive", -5.0)
	p.cam.fov_punch(8.0 + 10.0 * fxk)
	p.cam.add_trauma(0.06)
	p.cam.kick_rush(0.35 + 0.3 * fxk)
	Vfx.launch_ring(p.center(), p._dive_dir, T.pal(ti)[2], 0.6 + 0.6 * pw)
	ctl.set("heat", maxf(float(ctl.get("heat")), float(T.tier(ti)["heat"]) * 0.5))


## 俯冲砸到地了（Player._slam）。impact = 触地时的速度（米 / 秒）
func slam(impact: float) -> void:
	var p := _p()
	var ti := _tier()
	var pw := T.punch(ti) * clampf(0.75 + impact / 240.0, 0.8, 1.15)
	stat["slams"] = int(stat["slams"]) + 1
	stat["slam_pow"] = pw
	var hits := _shock(p.global_position, pw, clampf(0.75 + impact / 240.0, 0.8, 1.15))
	_falling = false
	_land_t = 0.0
	_land_three = true
	_land_hold = T.SLAM_HOLD
	_land_dur = T.SLAM_UP
	_land_amp = 1.0
	Fx.slam(p.global_position, ti, pw)
	Sfx.play("fly_land_heavy", -2.0 + 2.0 * pw, 1.04 - 0.08 * pw)
	Sfx.play("brk_debris", -10.0 + 2.0 * pw, 0.9)
	Combat.slowmo(0.04, 0.06 + 0.03 * pw + (0.03 if hits > 0 else 0.0), 0.16)      # 顿帧：整个画面停一拍再加速回来（震到人了多停一点）
	p.cam.slam(clampf(0.75 + 0.45 * pw, 0.9, 1.5))
	ctl.set("heat", float(ctl.get("heat")) * 0.3)
	_rumble(1.0)


## 砸地的冲击波（FL-03）：落点周围的敌人各挨一下、往外上方震飞（小怪飞出去，Boss 只吃伤害和短硬直，真人按击飞算）。
## 范围 / 伤害 / 击退都在 fl_tune.gd 的 SLAM_*；离落点越近越重。走的是技能范围判定同一条路（kit_base.hit_area 的写法）：
## 有 air_hit 的走 air_hit，只有 receive_hit 的（地面刀客）走 receive_hit。返回震到几个
func _shock(pos: Vector3, pw: float, impact_k: float) -> int:
	var p := _p()
	var r := T.SLAM_R0 + T.SLAM_R_K * pw
	stat["slam_r"] = r
	stat["slam_hits"] = 0
	stat["slam_dmg"] = 0.0
	if p.air == null or not p.is_inside_tree():
		return 0
	var base := float(p.air.call("_base")) * T.SLAM_DMG * impact_k
	var c := pos + Vector3(0.0, 0.9, 0.0)
	var fwd := -p.global_basis.z
	var n := 0
	for e in Proj.targets(p.get_tree()):
		var br := Proj.body_r(e)
		var ec := Proj.aim_of(e)
		var d := ec - c
		var flat := Vector3(d.x, 0.0, d.z)
		var dist := maxf(flat.length() - br, 0.0)
		if dist > r or absf(d.y) > T.SLAM_H + br:
			continue
		var fall := lerpf(1.0, T.SLAM_EDGE, clampf(dist / r, 0.0, 1.0))
		var out := flat.normalized() if flat.length_squared() > 0.01 else Vector3(fwd.x, 0.0, fwd.z).normalized()
		var dir := (out + Vector3.UP * T.SLAM_KB_UP).normalized()
		var dmg := base * fall
		var info := {"dmg": dmg, "dir": dir, "kb": (T.SLAM_KB + T.SLAM_KB_K * pw) * fall, "stun": T.SLAM_STUN, "launch": "up", "heavy": true,
				"contact": ec - out * minf(br, 0.8), "stop": 0.0, "pst": dmg * 0.6, "step": 0, "air": false, "swing": dir, "name": "砸地"}
		var res := -1
		if e.has_method("air_hit"):
			res = int(e.call("air_hit", p, info))
		elif e.has_method("receive_hit"):
			info["dir"] = out            # 地面刀客：水平推开 + 挑起来（它的 launch 是往上的速度）
			info["launch"] = 5.0 + 2.0 * pw
			res = int(e.call("receive_hit", p, info))
		if res >= 0:
			n += 1
			stat["slam_dmg"] = float(stat["slam_dmg"]) + dmg
	stat["slam_hits"] = n
	return n


## 从飞行里松手掉下去（低空按落 / 蓝耗尽）：记着，着地那一下给落地反馈
func drop() -> void:
	_falling = true
	_fall_v = 0.0


func _touch_down() -> void:
	var p := _p()
	var ti := _tier()
	var k := clampf(_fall_v / T.LAND_V, 0.12, 1.0)
	stat["lands"] = int(stat["lands"]) + 1
	stat["land_k"] = k
	_land_t = 0.0
	_land_three = false
	_land_hold = 0.05
	_land_dur = 0.24 + 0.14 * k
	_land_amp = 0.35 + 0.55 * k
	Fx.land(p.global_position, ti, k)
	p.cam.add_trauma(0.06 + 0.3 * k)
	if k > 0.5:
		p.cam.slam(0.35 + 0.4 * k)
		Sfx.play("slam", -9.0 + 4.0 * k, 0.95)
	Sfx.play("thud", -7.0 + 5.0 * k, 1.0 - 0.2 * k)
	_rumble(0.3 + 0.6 * k)


# ---------- 每帧（任何状态；fl_ctl.visual_tick 调）----------

func tick(dt: float) -> void:
	var p := _p()
	if ph != Ph.NONE and p.st != Player.St.TAKEOFF:
		ph = Ph.NONE      # 起飞被打断（闪现 / 切进空战 / 回出生点）
	_stretch = move_toward(_stretch, 0.0, dt / 0.24)
	if _land_t >= 0.0:
		# 已经能动了、而且真的在走：姿势快点收，不拖脚
		var moving := Vector2(p.velocity.x, p.velocity.z).length() > 1.5 and _land_t > _land_hold
		_land_t += dt * (2.5 if moving else 1.0)
		if _land_t >= _land_dur or p.st != Player.St.GROUND:
			_land_t = -1.0
	if _falling:
		if p.st != Player.St.GROUND or p.dead:
			_falling = false
		elif p.is_on_floor():
			_falling = false
			_touch_down()
		else:
			_fall_v = maxf(_fall_v, -p.velocity.y)


## 蹲了几成（0 ~ 1）
func _land_k() -> float:
	if _land_t < 0.0:
		return 0.0
	if _land_three:
		# 砸地：触地当帧就蹲到底（顿帧那几帧定格的就得是这个姿势，不能还站着）
		if _land_t < _land_hold:
			return 1.0
	elif _land_t < 0.04:
		return _land_t / 0.04
	if _land_t < _land_hold:
		return 1.0
	var u := clampf((_land_t - _land_hold) / maxf(_land_dur - _land_hold, 0.01), 0.0, 1.0)
	return 1.0 - u * u * (3.0 - 2.0 * u)


func _crouch_k() -> float:
	if ph != Ph.CROUCH:
		return 0.0
	var u := clampf(_t / T.TK_CROUCH, 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u)


## 身子压扁 / 拉长的程度，给 Player._update_visuals（正 = 压扁蹲下，负 = 拉长）。base = Player 自己算的砸地蹲伏
func squash(base: float) -> float:
	# 三点落地：触地那一下压到底归 base（Player 的砸地蹲伏，自己会缓回来），这里只垫一个六成的底按住，不然整个人一直是扁的
	var k := maxf(base, maxf(_crouch_k() * 0.85, _land_k() * _land_amp * (0.6 if _land_three else 1.0)))
	if k <= 0.0 and _stretch > 0.0:
		return -0.5 * _stretch
	return k


## 起飞下蹲 / 三点落地的手脚（fl_ctl.pose 一开头调；在 hero.animate 之后）
func pose() -> void:
	var p := _p()
	var h := p.hero
	var ck := _crouch_k()
	if ck > 0.001:
		# 下蹲蓄力：双拳收到腰后、两腿一前一后屈着、抬头看天
		h.arm_l.rotation.x = lerpf(h.arm_l.rotation.x, -0.9, ck)
		h.arm_r.rotation.x = lerpf(h.arm_r.rotation.x, -1.15, ck)
		h.arm_l.rotation.z = lerpf(h.arm_l.rotation.z, -0.3, ck)
		h.arm_r.rotation.z = lerpf(h.arm_r.rotation.z, 0.3, ck)
		h.leg_l.rotation.x = lerpf(h.leg_l.rotation.x, 0.5, ck)
		h.leg_r.rotation.x = lerpf(h.leg_r.rotation.x, -0.4, ck)
		h.head.rotation.x = lerpf(h.head.rotation.x, 0.5, ck)
	var lk := _land_k()
	if lk > 0.001 and _land_three:
		# 三点落地：右拳砸在地上、左臂往后上方甩开、左腿前弓右腿后撑；先低头，起身时抬头
		h.arm_r.rotation.x = lerpf(h.arm_r.rotation.x, 0.55, lk)
		h.arm_r.rotation.z = lerpf(h.arm_r.rotation.z, 0.12, lk)
		h.arm_l.rotation.x = lerpf(h.arm_l.rotation.x, -1.5, lk)
		h.arm_l.rotation.z = lerpf(h.arm_l.rotation.z, -0.55, lk)
		h.leg_l.rotation.x = lerpf(h.leg_l.rotation.x, 1.0, lk)
		h.leg_r.rotation.x = lerpf(h.leg_r.rotation.x, -0.75, lk)
		var look := -0.22 if _land_t < _land_hold else lerpf(0.35, 0.0, 1.0 - lk)
		h.head.rotation.x = lerpf(h.head.rotation.x, look, lk)
		p.spin.rotation.x = -0.3 * lk      # 上身再往前压一点（重心压在砸地的那只拳头上）


func _rumble(k: float) -> void:
	if not T.HAPTIC:
		return
	var p := _p()
	var kk := clampf(k, 0.0, 1.0)
	if p.cam != null and p.cam.touch_mode:
		Input.vibrate_handheld(int(16.0 + 30.0 * kk))
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, 0.3 * kk, 0.75 * kk, 0.1 + 0.12 * kk)
