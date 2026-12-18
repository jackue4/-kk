extends RefCounted
## VH-01 载具 · 车辆物理（纯算，不碰场景树；自检 _tasks/vehicle/sim_test.gd、track_test.gd 无头跑）。每辆车的数在 vh_tune.gd。
## 不用物理引擎的刚体：地图没有碰撞体，而且街机手感要自己说了算。车头朝向和速度方向分开记，漂移时两者有夹角。
## 一小步（1/120 秒，帧率高低手感一样）里的顺序：
##   输入 → _steer_to 打方向的快慢 → _drive / 刹车 → 前后轴各算各的侧向力（_tire：过了峰值会掉；载荷前后挪；油门刹车占掉一部分）
##   → 横摆（有惯性）+ 辅助层（resp 响应 · counter 反打 · stab 稳定 · tc 牵引）→ 速度、位置
## 漂移四段 phase：平常 NORMAL → 进入 ENTRY（后轴松开、车头甩出去）→ 维持 HOLD（姿态弹簧追目标角：方向 + 油门定角度）→ 收尾 EXIT（后轴抓地慢慢长回来）
##   起漂：手刹 + 方向；点一下刹车；松油再补油；大扭矩后驱（natural）踩狠了自己甩出去
## 氮气两罐：nitro = 按住烧的蓝罐；burst = 漂移攒的黄罐，三档，按下氮气键的那一下先放黄的
## 坐标：车头 +z，左 = +x；yaw 往左转为正；steer 左为正。pos 在四个轮子正中的地面上。故意不写 class_name。

const STEP := 1.0 / 120.0
const GRAV := 25.0
const WALL_H := 0.75           # 比车底高出这么多的算墙，矮的开得上去
const BURST_T := [0.0, 0.75, 1.15, 1.7]        # 黄氮三档：推多久
const BURST_A := [0.0, 30.0, 34.0, 40.0]
enum P { NORMAL, ENTRY, HOLD, EXIT }

var t: Dictionary = {}         # vh_tune.gd 的一项
var floor_fn := Callable()     # func(x, z, y) -> 脚在 y 时 (x, z) 的落脚高（关卡的 floor_at）

# ---- 输入（vh_ctl 每帧写）
var in_gas := 0.0
var in_brake := 0.0
var in_steer := 0.0
var in_hand := false
var in_nitro := false

# ---- 状态
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var steer := 0.0
var drift := false             # 正在漂（ENTRY / HOLD）
var phase := P.NORMAL
var rear_k := 1.0              # 后轴抓地现在剩几成（漂移时松开，收尾长回来）
var off := 0.0                 # 轮子压在草地 / 泥地上几成（vh_ctl 每帧写）
var dbg := {}                  # 调试面板看的：前后轴侧滑角、用了几成抓地、辅助力
var ddir := 1.0                # 往哪边漂（左 +1）
var ang := 0.0                 # 车头比速度方向多转多少（左为正）
var ang_v := 0.0
var drift_t := 0.0
var drift_m := 0.0             # 这一把漂了多少米
var grounded := true
var air_t := 0.0
var pitch := 0.0               # 车底跟着地面：车头朝上为正
var roll := 0.0                # 左边高为正
var wheel_h := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])      # 四个轮子下面的地面高（左前 右前 左后 右后）
var nitro := 1.0
var burst := 0.0               # 0~3
var boosting := false          # 正在烧蓝的
var boost_t := 0.0             # 黄的还推多久
var boost_tier := 0
var gear := 1
var rpm := 0.2
var shift_t := 0.0
var acc_f := 0.0               # 这一帧前后 / 左右的加速度（车身姿态、镜头用；平滑过）
var acc_l := 0.0
var wheelspin := 0.0           # 起步打滑几成
var slip := 0.0                # 轮胎在地上蹭得多厉害 0~1（烟、胎痕、尖叫声）
var contact := 0.0             # 刚蹭过墙（秒）
var top_now := 60.0
var events: Array = []         # 这一帧发生的事：[名字, …]，vh_ctl 取走清空
var safe_pos := Vector3.ZERO
var safe_yaw := 0.0

var _link := 0.0               # 反打时给了换边的信号，还管多久
var _kick := 0.0               # 起漂那一下还剩多少要甩出去
var _amp := 1.0                # 漂移角封顶几成：油门甩出来的先小后大，手刹 / 点刹的一开始就能到底
var _ax := 0.0                 # 前后加速度（平滑，载荷转移用）
var _neutral := 0.0
var _off_gas := 9.0
var _gas_was := false
var _brk_t := 0.0
var _idle_burst := 0.0
var _nitro_was := false
var _vy := 0.0
var _by := 0.0                 # 判腾空用的影子：高度、竖直速度
var _bv := 0.0
var _safe_t := 0.0
var _cand := Vector3.ZERO
var _cand_yaw := 0.0
var _tier_was := 0
var _launch := 0.0
var _v_was := Vector3.ZERO
var _wall_n := Vector3.ZERO


func setup(tune: Dictionary, f: Callable) -> void:
	t = tune
	floor_fn = f
	top_now = float(t["top"])


func place(p: Vector3, y: float, v := Vector3.ZERO) -> void:
	pos = p
	yaw = y
	vel = v
	_v_was = v
	yaw_rate = 0.0
	drift = false
	ang = 0.0
	ang_v = 0.0
	phase = P.NORMAL
	rear_k = 1.0
	_kick = 0.0
	_ax = 0.0
	pitch = 0.0
	roll = 0.0
	steer = 0.0
	_vy = 0.0
	boost_t = 0.0
	boosting = false
	grounded = true
	safe_pos = p
	safe_yaw = y
	_cand = p
	_cand_yaw = y
	_ground(0.0)
	pos.y = _avg()
	_by = pos.y
	_bv = 0.0


## 车停在 p、朝 y 放不放得下（四周不顶墙、四个轮子下面高低差不大）
func fits(p: Vector3, y: float) -> bool:
	var f := Vector3(sin(y), 0.0, cos(y))
	var l := Vector3(cos(y), 0.0, -sin(y))
	var b: Vector3 = t["box"]
	for r in RIM:
		var x := p.x + l.x * r.x * (b.x + 0.15) + f.x * r.y * (b.y + 0.15)
		var z := p.z + l.z * r.x * (b.x + 0.15) + f.z * r.y * (b.y + 0.15)
		if absf(_fl(x, z, p.y) - p.y) > 0.9:
			return false
	return true


func fwd() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func left() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func speed() -> float:
	return Vector2(vel.x, vel.z).length()


func fspeed() -> float:
	return vel.x * sin(yaw) + vel.z * cos(yaw)


func boost_k() -> float:
	return 1.0 if boosting or boost_t > 0.0 else 0.0


# ====================================================================

func step(dt: float) -> void:
	dt = clampf(dt, 0.0, 0.1)
	if dt <= 0.0:
		return
	_buttons(dt)
	var n := maxi(ceili(dt / STEP - 0.01), 1)
	var h := dt / float(n)
	var go := 0.0
	for i in n:
		if grounded:
			if drift:
				_sub_drift(h)
			else:
				_sub_grip(h)
		else:
			_sub_air(h)
		pos.x += vel.x * h
		pos.z += vel.z * h
		# 墙是 1 米一格的：走出 0.7 米或者这一帧走完才问一次，不用每小步都问
		go += sqrt(vel.x * vel.x + vel.z * vel.z) * h
		if go > 0.7 or i == n - 1:
			go = 0.0
			_walls()
	_ground(dt)
	_gears(dt)
	var dv := (vel - _v_was) / dt
	_v_was = vel
	var k := 1.0 - exp(-10.0 * dt)
	acc_f = lerpf(acc_f, clampf(dv.dot(fwd()), -45.0, 45.0), k)
	acc_l = lerpf(acc_l, clampf(dv.dot(left()), -45.0, 45.0), k)
	contact = maxf(contact - dt, 0.0)
	var s := speed()
	var want := 0.0
	if grounded:
		if drift:
			want = clampf(0.35 + absf(ang) * 1.1, 0.0, 1.0)
		elif in_hand and s > 4.0:
			want = 0.8
		elif in_brake > 0.5 and fspeed() > 14.0:
			want = 0.55
		want = maxf(want, wheelspin)
	slip = lerpf(slip, want, 1.0 - exp(-(16.0 if want > slip else 9.0) * dt))


## 按键的边沿：起漂、氮气
func _buttons(dt: float) -> void:
	var gas := in_gas > 0.3
	var s := speed()
	var turn := absf(in_steer) > 0.4 and fspeed() > 9.0 and grounded
	if not drift and turn:
		if in_hand:
			_start_drift(1.0)
		elif gas and not _gas_was and _off_gas > 0.05 and _off_gas < 0.45 and s > 17.0 and absf(steer) > 0.6:
			_start_drift(0.9)      # 松油再补油
		elif in_brake < 0.3 and _brk_t > 0.0 and _brk_t < 0.34 and s > 15.0:
			_start_drift(0.95)     # 点刹
	# 漂着的时候往反方向打 + 手刹 / 补油 / 点刹 = 想换边
	_link = maxf(_link - dt, 0.0)
	if drift and in_steer * ddir < -0.35 and (in_hand or (gas and not _gas_was and _off_gas < 0.55) or (in_brake < 0.3 and _brk_t > 0.0 and _brk_t < 0.34)):
		_link = 0.50
	_off_gas = 0.0 if gas else _off_gas + dt
	_brk_t = _brk_t + dt if in_brake > 0.3 else 0.0
	_gas_was = gas
	# 氮气
	if in_nitro and not _nitro_was:
		if burst >= 1.0:
			boost_tier = mini(int(burst), 3)
			boost_t = BURST_T[boost_tier]
			burst = 0.0
			_tier_was = 0
			events.append(["burst", boost_tier])
		elif nitro < 0.04:
			events.append(["empty"])
	_nitro_was = in_nitro
	var was := boosting
	boosting = in_nitro and nitro > (0.0 if was else 0.03)
	if boosting:
		nitro = maxf(nitro - dt / float(t["tank"]), 0.0)
		if not was:
			events.append(["nitro"])
	boost_t = maxf(boost_t - dt, 0.0)
	# 攒
	if drift and grounded:
		var q := clampf(absf(ang) / float(t["d_ang"]), 0.0, 1.2) * float(t["fill"]) * clampf(s / 34.0, 0.3, 1.4)
		gain(q * 0.085 * dt, q * 0.62 * dt)
		drift_m += s * dt
		_idle_burst = 0.0
	else:
		_idle_burst += dt
		if _idle_burst > 4.5 and burst > 0.0:
			burst = maxf(burst - 0.45 * dt, 0.0)
			_tier_was = mini(_tier_was, int(burst))
	if not boosting and s > float(t["top"]) * 0.8:
		nitro = minf(nitro + 0.02 * dt, 1.0)


## 攒氮：蓝的加 a，黄的加 b（擦车、腾空、撞飞车也叫它）
func gain(a: float, b: float) -> void:
	nitro = minf(nitro + a, 1.0)
	burst = minf(burst + b, 3.0)
	if int(burst) > _tier_was:
		_tier_was = int(burst)
		events.append(["tier", _tier_was])


func _start_drift(k: float, dir := 0.0) -> void:
	drift = true
	phase = P.ENTRY
	_amp = 1.0
	ddir = signf(in_steer) if dir == 0.0 else dir
	ang = wrapf(yaw - atan2(vel.x, vel.z), -PI, PI)
	ang_v = yaw_rate * 0.45
	_kick = ddir * 3.0 * k * float(t["d_kick"])
	drift_t = 0.0
	drift_m = 0.0
	_neutral = 0.0
	events.append(["drift", ddir])


func _end_drift(hard := false) -> void:
	if not drift:
		return
	drift = false
	phase = P.EXIT
	_kick = 0.0
	if hard:
		rear_k = maxf(rear_k, 0.7)
	yaw_rate = clampf(yaw_rate, -1.8, 1.8)
	events.append(["drift_end", drift_m, drift_t])


## 发动机往前推的加速度（v = 现在多快）
func _drive(v: float, h: float) -> float:
	var top := float(t["top"]) * lerpf(1.0, float(t["off_top"]), off)
	var want := top
	var a := 0.0
	if boost_t > 0.0:
		want = top * (float(t["nos_top"]) + 0.02 + 0.04 * float(boost_tier))
		a += float(BURST_A[boost_tier]) * clampf(1.0 - pow(v / want, 4.0), 0.0, 1.0)
	elif boosting:
		want = top * float(t["nos_top"])
		a += float(t["nos"]) * clampf(1.0 - pow(v / want, 4.0), 0.0, 1.0)
	top_now = want if want > top_now else move_toward(top_now, want, float(t["top"]) * (0.10 + 0.25 * off) * h)
	var x := clampf(v / top_now, 0.0, 1.2)
	var gas := maxf(in_gas, 1.0 if a > 0.0 else 0.0)
	var pull := float(t["acc"]) * gas * clampf(1.0 - pow(x, float(t["curve"])), 0.0, 1.0) * (1.0 + float(t["launch"]) * clampf(1.0 - v / 16.0, 0.0, 1.0))
	if shift_t > 0.0 and a <= 0.0:
		pull *= 0.25      # 换挡断一下油
	if v > top_now:
		a -= (v - top_now) * 1.4
	return a + pull


## 打方向：往里打、回正、往反方向打各有快慢
func _steer_to(h: float, up: float, back: float) -> void:
	var w := in_steer
	var r := up
	if w * steer < 0.0:
		r = back * 1.5      # 往反方向打：先飞快地回到正中，键盘左右换向不拖泥带水
	elif absf(w) < absf(steer):
		r = back
	steer = move_toward(steer, w, r * h)


## 轮胎给的侧向力（几成）：侧滑角到 peak 时最大，再滑就掉到 fall
static func _tire(slip_a: float, peak: float, fall: float) -> float:
	var x := absf(slip_a) / peak
	var y := x * (1.5 - 0.5 * x * x) if x < 1.0 else lerpf(1.0, fall, minf((x - 1.0) * 0.5, 1.0))
	return -signf(slip_a) * y


func _sub_grip(h: float) -> void:
	var f := fwd()
	var l := left()
	var vf := vel.dot(f)
	var vl := vel.dot(l)
	var s0 := sqrt(vf * vf + vl * vl)
	_steer_to(h, float(t["up"]) * lerpf(1.2, 0.85, clampf(s0 / 60.0, 0.0, 1.0)), float(t["back"]))
	# ---- 收尾：后轴抓地长回来
	if rear_k < 1.0:
		rear_k = minf(rear_k + h / maxf(float(t["d_rec"]), 0.05), 1.0)
	elif phase == P.EXIT:
		phase = P.NORMAL
	# ---- 前后：油门 / 刹车
	var eng := 0.0
	var a := 0.0
	if vf >= -0.2 or in_gas > 0.3:
		eng = _drive(maxf(vf, 0.0), h) if vf > -0.5 else 22.0 * in_gas
		a += eng
	var brk := 0.0
	if in_brake > 0.05:
		if vf > 0.6:
			brk = in_brake
			a = -float(t["brake"]) * in_brake - vf * 0.12
			eng = 0.0
		elif in_gas < 0.3:
			a = -10.0 * in_brake if vf > -13.0 else 0.0
	elif in_gas < 0.05 and boost_t <= 0.0 and not boosting:
		a -= signf(vf) * minf(2.4 + absf(vf) * 0.05, absf(vf) / maxf(h, 1e-4))
	if in_hand:
		a -= signf(vf) * minf(12.0, absf(vf) / maxf(h, 1e-4))
	if off > 0.0:
		a -= signf(vf) * minf(off * float(t["off_drag"]) * clampf(absf(vf) / 26.0, 0.0, 1.6), absf(vf) / maxf(h, 1e-4))
	if absf(pitch) > 0.015 and absf(vf) > 1.0:
		a -= GRAV * sin(pitch) * 0.30
	# ---- 前后轴
	var sg := lerpf(1.0, float(t["off_grip"]), off) * (1.0 + float(t["aero"]) * (s0 / 60.0) * (s0 / 60.0))
	var cg := float(t["cg"])
	var L := float(t["L"])
	var la := (1.0 - cg) * L
	var lb := cg * L
	_ax = lerpf(_ax, a, 1.0 - exp(-9.0 * h))
	var wf := clampf(cg - _ax * float(t["shift"]), 0.15, 0.85)      # 加速压后轮、刹车压前轮
	var ld := clampf(eng / 17.0, 0.0, 1.5)
	ld = ld * ld * (1.0 - 0.75 * float(t["tc"]))      # 牵引控制：不让油门把侧向抓地吃光
	var mf := wf * float(t["mu_f"]) * sg * clampf(1.0 - float(t["pow_f"]) * ld - 0.14 * brk, 0.2, 1.0)
	var mr := (1.0 - wf) * float(t["mu_r"]) * sg * rear_k * clampf(1.0 - float(t["pow_r"]) * ld - 0.20 * brk, 0.2, 1.0) * (0.45 if in_hand else 1.0)
	var cap := float(t["mu_f"]) * sg
	var k := smoothstep(3.0, 8.5, vf)      # 慢速按转弯半径走，快了才按轮胎力
	var lock := float(t["lock"])
	var pkf := float(t["pk_f"])
	var dm := minf(lock, L * cap / maxf(vf * vf, 1.0) + pkf * float(t["bite"]))
	var sf := maxf(absf(vf), 3.0)
	var beta := clampf(atan2(vl, sf), -0.7, 0.7)
	var dl := steer * dm + float(t["counter"]) * beta      # 反打辅助：车尾滑出去时前轮自己顺着车的去向
	var af := atan2(vl + la * yaw_rate, sf) - dl
	var ar := atan2(vl - lb * yaw_rate, sf)
	var ff := mf * _tire(af, pkf, float(t["fall_f"]))
	var fr := mr * _tire(ar, float(t["pk_r"]), float(t["fall_r"]))
	# ---- 横摆：轮胎力矩 ÷ 惯性 + 辅助
	var w_lo := vf * tan(steer * lock) / L
	var w_hi := steer * cap / maxf(s0, 4.0)
	var ref := w_lo if absf(w_lo) < absf(w_hi) else w_hi
	var ya := (la * ff * cos(dl) - lb * fr) / (float(t["inertia"]) * la * lb)
	var help := float(t["resp"]) * (ref - yaw_rate)
	if absf(ar) > float(t["pk_r"]) * 1.15:      # 后轮真滑起来了：稳定辅助往回拉
		help += float(t["stab"]) * 9.0 * (ref - yaw_rate)
	if in_hand:
		help *= 0.35
	var dyn := yaw_rate + (ya + help) * h
	var kin := lerpf(yaw_rate, w_lo * (1.7 if in_hand else 1.0), 1.0 - exp(-14.0 * h))
	yaw_rate = clampf(lerpf(kin, dyn, k), -3.6, 3.6)
	yaw = wrapf(yaw + yaw_rate * h, -PI, PI)
	# ---- 速度：侧向力只改方向，蹭掉的速度还回去大半
	var lat := (ff * cos(dl) + fr) * k
	vel += l * lat * h
	if k < 1.0:
		f = fwd()
		l = left()
		var q := vel.dot(l)
		vel -= l * q * (1.0 - exp(-13.0 * h)) * (1.0 - k)
	var s1 := sqrt(vel.x * vel.x + vel.z * vel.z)
	if s1 > 0.5 and s1 < s0 and vf > 3.0 and not in_hand:
		var g := lerpf(s1, s0, 0.72) / s1
		vel.x *= g
		vel.z *= g
	f = fwd()
	vel.x += f.x * a * h
	vel.z += f.z * a * h
	if in_gas < 0.05 and in_brake < 0.05 and absf(vf) < 0.25 and boost_k() <= 0.0:
		vel.x = 0.0
		vel.z = 0.0
	# ---- 起步打滑
	if vf < 2.0 and in_gas > 0.6 and in_brake < 0.3:
		_launch = 0.30 + 0.55 * (1.0 - float(t["tc"]))
	_launch = maxf(_launch - h, 0.0)
	wheelspin = move_toward(wheelspin, 0.85 if _launch > 0.0 and in_gas > 0.6 else 0.0, 6.0 * h)
	ang = wrapf(yaw - atan2(vel.x, vel.z), -PI, PI) if s1 > 4.0 and vf > 0.0 else 0.0
	ang_v = 0.0
	dbg["af"] = af
	dbg["ar"] = ar
	dbg["uf"] = absf(ff) / maxf(mf, 0.01)
	dbg["ur"] = absf(fr) / maxf(mr, 0.01)
	dbg["help"] = help
	# ---- 大扭矩后驱：油门踩狠了后轮自己滑出去，接着当漂移管
	if float(t["natural"]) > 0.0 and in_gas > 0.7 and s0 > 11.0 and absf(steer) > 0.55 and ang * steer > 0.0 and absf(ar) > float(t["pk_r"]) * 1.15 and ld > 0.22 and brk <= 0.0:
		_start_drift(0.35, signf(steer))
		_amp = 0.50


func _sub_drift(h: float) -> void:
	drift_t += h
	_steer_to(h, float(t["up"]) * 1.35, float(t["back"]))
	var s := speed()
	var phi := atan2(vel.x, vel.z)
	var amax := float(t["d_ang"])
	var sd := steer * ddir
	var gas := maxf(in_gas, boost_k())
	# ---- 后轴松开；起漂那一下分 0.18 秒甩出去，不是一帧转过去
	rear_k = maxf(rear_k - h * 5.0, 0.45)
	if _kick != 0.0:
		var q := move_toward(0.0, _kick, absf(float(t["d_kick"])) * 3.0 * h / 0.18)
		ang_v += q
		_kick -= q
	if phase == P.ENTRY and drift_t > 0.22:
		phase = P.HOLD
	# ---- 目标角：方向定大头，油门加减（后驱大扭矩更明显）
	var tgt := 0.0
	var lo := float(t["d_min"])
	if sd > 0.08:
		tgt = lerpf(lo, 1.0, sd)
		_neutral = 0.0
	elif sd > -0.08:
		_neutral += h * (0.4 if in_hand else 1.0)
		tgt = lo * exp(-_neutral * 2.1)
	else:
		tgt = lerpf(lo * 0.75, -0.45, clampf(-sd, 0.0, 1.0))
	tgt *= 1.0 + float(t["d_gas"]) * (gas - 0.75)
	if in_hand:
		tgt *= 1.28
	_amp = minf(_amp + (3.0 if in_hand else 0.22) * h, 1.0)
	tgt *= amax * clampf(s / 13.0, 0.45, 1.0) * ddir * _amp
	var en := clampf(0.30 + drift_t / 0.28 * 0.70, 0.0, 1.0)      # 刚起漂时弹簧先软后硬：车尾是「荡」出去的，有分量
	ang_v += ((tgt - ang) * float(t["d_k"]) * en - ang_v * float(t["d_c"])) * h
	ang += ang_v * h
	ang = clampf(ang, -1.35, 1.35)
	# ---- 反打：默认是「救车」—— 车身回正就接回抓地，不会自己又漂到另一边去（不然键盘一修方向就左右画龙）；
	# 反打的同时点一下手刹 / 重踩一脚油门 = 接着往另一边漂（连续弯）
	if ang * ddir < 0.02 and sd < -0.35:
		if _link > 0.0:
			ddir = -ddir
			_neutral = 0.0
			_link = 0.0
			sd = -sd
			_kick = ddir * 1.4 * float(t["d_kick"])
			events.append(["flip", ddir])
		else:
			_end_drift()
			rear_k = maxf(rear_k, 0.80)
			yaw_rate = clampf(yaw_rate, -0.9, 0.9)
			return
	# ---- 去向：漂移中侧向力把速度方向往弯里拐；给油拐得更急
	var dn := clampf(absf(ang) / amax, 0.0, 1.25)
	var sg := lerpf(1.0, float(t["off_grip"]), off) * (1.0 + 0.5 * float(t["aero"]) * (s / 60.0) * (s / 60.0))
	var side := float(t["d_turn"]) * sg * (0.30 + 0.70 * minf(dn, 1.0)) * (0.62 + 0.38 * clampf(sd, 0.0, 1.0)) * (0.82 + 0.18 * gas)
	if sd < 0.0:
		side *= 1.0 + sd * 0.9
	elif sd < 0.35:
		side *= exp(-_neutral * 4.5)      # 一松方向，车往前的路线马上拉直，车身再慢慢摆正：出弯不会冲过头
	if in_hand:
		side *= 1.25
	if ang * ddir < 0.0:
		side *= 0.15
	var w := ddir * minf(side / maxf(s, 9.0), 2.3)
	phi += w * h
	yaw_rate = w + ang_v
	yaw = wrapf(phi + ang, -PI, PI)
	# ---- 速度
	var eng := _drive(s, h)
	var a := eng * float(t["d_drive"])
	a -= (2.0 + float(t["d_loss"]) * sin(minf(absf(ang), 1.2))) * clampf(s / 40.0, 0.35, 1.5)
	if in_gas < 0.3 and boost_k() <= 0.0:
		a -= 5.0
	if in_hand:
		a -= 9.0
	if in_brake > 0.3:
		a -= 20.0 * in_brake
	a -= off * float(t["off_drag"]) * clampf(s / 26.0, 0.0, 1.6)
	a -= GRAV * sin(pitch) * 0.30
	_ax = lerpf(_ax, a, 1.0 - exp(-9.0 * h))
	s = maxf(s + a * h, 0.0)
	vel = Vector3(sin(phi) * s, vel.y, cos(phi) * s)
	dbg["help"] = (tgt - ang) * float(t["d_k"])
	dbg["ar"] = -ang
	dbg["ur"] = 1.0
	var lf := float(t["L"]) * (1.0 - float(t["cg"]))      # 前轴：轮子指的方向 和 前轴实际往哪走 差多少（漂移时一般是反打着的）
	dbg["af"] = steer * float(t["lock"]) * 0.5 - atan2(-s * sin(ang) + lf * yaw_rate, s * cos(ang) + 0.1)
	dbg["uf"] = clampf(side / maxf(float(t["d_turn"]) * 1.25, 0.1), 0.0, 1.0)
	if (drift_t > 0.30 and absf(ang) < 0.10 and absf(ang_v) < 1.2 and sd < 0.3) or s < 6.0 or _brk_t > 0.45:
		_end_drift()


func _sub_air(h: float) -> void:
	_steer_to(h, 4.0, 6.0)
	air_t += h
	yaw_rate = lerpf(yaw_rate, steer * 0.7, 1.0 - exp(-2.0 * h))
	yaw = wrapf(yaw + yaw_rate * h, -PI, PI)
	if boost_k() > 0.0:
		var f := fwd()
		var s := speed()
		var a := 10.0 * clampf(1.0 - s / (float(t["top"]) * 1.28), 0.0, 1.0)
		vel.x += f.x * a * h
		vel.z += f.z * a * h


# ====================================================================
# 地面
# ====================================================================

func _fl(x: float, z: float, y: float) -> float:
	return float(floor_fn.call(x, z, y))


func _avg() -> float:
	return (wheel_h[0] + wheel_h[1] + wheel_h[2] + wheel_h[3]) * 0.25


func _ground(dt: float) -> void:
	var f := fwd()
	var l := left()
	var lo := 1.0e9
	for i in 4:
		var at: Vector3 = t["wf"] if i < 2 else t["wr"]
		var sx := at.x if i % 2 == 0 else -at.x
		var ref := pos.y + (at.z * tan(pitch) + sx * tan(roll) if grounded else 0.0)
		wheel_h[i] = _fl(pos.x + l.x * sx + f.x * at.z, pos.z + l.z * sx + f.z * at.z, ref)
		lo = minf(lo, wheel_h[i])
	for i in 4:      # 有一个轮子蹭到墙根 / 高台：别把整辆车顶歪
		wheel_h[i] = minf(wheel_h[i], lo + 1.3)
	var gy := _avg()
	if dt <= 0.0:
		return
	var wb := float((t["wf"] as Vector3).z - (t["wr"] as Vector3).z)
	var tr := float((t["wf"] as Vector3).x) * 2.0
	var pt := atan2((wheel_h[0] + wheel_h[1] - wheel_h[2] - wheel_h[3]) * 0.5, wb)
	var rt := atan2((wheel_h[0] + wheel_h[2] - wheel_h[1] - wheel_h[3]) * 0.5, tr)
	if tr < 0.2:      # 三轮车（先行者，2026-12-17 VS-01）：前轮在正中、轮距是 0，侧倾只看后轴（不然一点高低差就算成 90 度翻车）
		rt = atan2(wheel_h[2] - wheel_h[3], float((t["wr"] as Vector3).x) * 2.0)
	if grounded:
		# 会不会飞起来：拿一个按「下压力 + 重力」抛着走的影子比 —— 影子离地够高才算真的坡顶；路面的小起伏吸在地上
		var vg := clampf((gy - pos.y) / dt, -25.0, 25.0)
		_bv -= (GRAV + 12.0 + speed() * 0.40) * dt
		_by += _bv * dt
		if _by <= gy:
			_by = gy
			_bv = maxf(_bv, lerpf(_vy, vg, 0.35))
		if _by - gy > 0.20 and speed() > 12.0 or pos.y - gy > 0.9:
			grounded = false
			air_t = 0.0
			vel.y = clampf(_vy, -8.0, 14.0)
			pos.y = maxf(pos.y + vel.y * dt, gy)
			if drift:
				_end_drift()
			events.append(["air"])
		else:
			_vy = lerpf(_vy, vg, 1.0 - exp(-12.0 * dt))
			pos.y = gy
			vel.y = 0.0
			var k := 1.0 - exp(-16.0 * dt)
			pitch = lerpf(pitch, pt, k)
			roll = lerpf(roll, rt, k)
	if not grounded:
		vel.y -= GRAV * dt
		pos.y += vel.y * dt
		pitch = lerpf(pitch, clampf(atan2(vel.y, maxf(speed(), 8.0)) * 0.7, -0.5, 0.4), 1.0 - exp(-2.2 * dt))
		roll = lerpf(roll, 0.0, 1.0 - exp(-2.0 * dt))
		if pos.y <= gy:
			var slope := speed() * tan(pt)
			var hit := maxf(slope - vel.y, 0.0)
			pos.y = gy
			grounded = true
			_vy = clampf(slope, -6.0, 6.0)
			_by = gy
			_bv = _vy
			vel.y = 0.0
			events.append(["land", hit, air_t])
			if air_t > 0.45:
				gain(minf(air_t * 0.07, 0.2), minf(air_t * 0.35, 0.9))
	# 记下安全的地方（翻车 / 掉海里 / 卡住时放回去）
	_safe_t += dt
	if _safe_t > 0.6 and grounded and contact <= 0.0 and absf(pitch) < 0.3 and absf(roll) < 0.2 and speed() > 4.0:
		_safe_t = 0.0
		# 上一个候选撑过了这 0.6 秒没出事才算数：开进海里 / 冲出悬崖的那一下不会被记成安全的地方
		safe_pos = _cand
		safe_yaw = _cand_yaw
		_cand = pos
		_cand_yaw = atan2(vel.x, vel.z) if fspeed() > 0.0 else yaw


# ====================================================================
# 撞墙
# ====================================================================

const RIM: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.92, 0.94), Vector2(-0.92, 0.94), Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.92, -0.94), Vector2(-0.92, -0.94), Vector2(0.0, -1.0)]


func _solid(x: float, z: float, y: float) -> bool:
	return _fl(x, z, y) - y > WALL_H


func _walls() -> void:
	var s2 := vel.x * vel.x + vel.z * vel.z
	if s2 < 0.01:
		return
	var f := fwd()
	var l := left()
	var b: Vector3 = t["box"]
	var vf := vel.dot(f)
	var vl := vel.dot(l)
	var tp := tan(pitch) if grounded else 0.0
	var ro := tan(roll) if grounded else 0.0
	for r in RIM:
		if r.x * vl / b.y + r.y * vf / b.x < -0.01:
			continue      # 背着走的那几个点不用看
		var lx := r.x * b.x
		var lz := r.y * b.y
		var x := pos.x + l.x * lx + f.x * lz
		var z := pos.z + l.z * lx + f.z * lz
		var y := pos.y + lz * tp + lx * ro
		if _solid(x, z, y):
			_hit_wall(x, z, y)
			return


func _hit_wall(x: float, z: float, y: float) -> void:
	# 墙是 1 米一格的，法线拿周围一圈空的方向凑，免得沿着斜墙一格一格地磕
	var n := Vector2.ZERO
	for rad: float in [0.8, 1.7]:
		for i in 12:
			var d := Vector2.from_angle(float(i) * TAU / 12.0)
			if not _solid(x + d.x * rad, z + d.y * rad, y):
				n += d
	if n.length() < 0.4:
		n = Vector2(pos.x - x, pos.z - z)
	n = n.normalized()
	var v2 := Vector2(vel.x, vel.z)
	if v2.dot(n) > 0.0 and contact > 0.0:
		n = (n + Vector2(_wall_n.x, _wall_n.z)).normalized()
	_wall_n = Vector3(n.x, 0.0, n.y)
	var k := 0
	while k < 14 and _solid(x, z, y):
		pos.x += n.x * 0.12
		pos.z += n.y * 0.12
		x += n.x * 0.12
		z += n.y * 0.12
		k += 1
	var vn := v2.dot(n)
	if vn >= 0.0:
		return
	var s := v2.length()
	var hit := -vn
	var tang := v2 - n * vn
	var head := hit / maxf(s, 0.1)      # 1 = 正撞，0 = 擦着
	if head > 0.80:
		v2 = tang * 0.5 + n * minf(hit * 0.30, 9.0)
		_end_drift(true)
		yaw_rate *= 0.3
		boost_t = 0.0
	else:
		v2 = tang * (1.0 - 0.30 * head) + n * minf(hit * 0.10, 1.2)
		# 车头顺着墙拨一拨：擦墙不会卡在上面
		var want := atan2(v2.x, v2.y)
		var d := wrapf(want - yaw, -PI, PI)
		if fspeed() > 0.0 and absf(d) < 1.3:
			yaw = wrapf(yaw + d * (0.30 if contact <= 0.0 else 0.10), -PI, PI)
			if drift:
				ang = wrapf(yaw - want, -PI, PI)
				if hit > 9.0:
					_end_drift(true)
	vel = Vector3(v2.x, vel.y, v2.y)
	if contact <= 0.0 or hit > 6.0:
		events.append(["wall", Vector3(x, y + 0.45, z), _wall_n, hit, head])
	contact = 0.12


## 被别的东西顶了一下（撞上车）：dv 加到速度上
func bump(dv: Vector3, keep := 1.0) -> void:
	vel.x = vel.x * keep + dv.x
	vel.z = vel.z * keep + dv.z


# ====================================================================
# 挡位（只管声音、仪表和换挡那一下的顿挫）
# ====================================================================

func _gears(dt: float) -> void:
	shift_t = maxf(shift_t - dt, 0.0)
	var v := fspeed()
	var top := float(t["top"])
	if v < -0.5:
		gear = -1
		rpm = lerpf(rpm, clampf(0.25 + absf(v) / 13.0 * 0.6, 0.0, 1.0), 1.0 - exp(-8.0 * dt))
		return
	if gear < 1:
		gear = 1
	var x := speed() / top
	var gs: Array = t["gears"]
	var last := gs.size() - 1
	if gear < last and x > float(gs[gear]) and shift_t <= 0.0:
		gear += 1
		shift_t = 0.16
		events.append(["shift", 1])
	elif gear > 1 and x < float(gs[gear - 1]) * 0.80:
		gear -= 1
		events.append(["shift", -1])
	var lo := float(gs[gear - 1]) * 0.62
	var hi := float(gs[gear]) * (1.0 if gear < last else 1.25)
	var want := clampf(0.22 + 0.78 * (x - lo) / (hi - lo), 0.16, 1.0)
	if in_gas > 0.3 and gear == 1:
		want = maxf(want, 0.35 + wheelspin * 0.6)
	if drift and in_gas > 0.3:
		want = clampf(want + 0.22, 0.0, 1.0)      # 漂移时后轮空转，转速挂高
	if shift_t > 0.0:
		want *= 0.72
	if in_gas < 0.1 and boost_k() <= 0.0:
		want *= 0.85
	rpm = lerpf(rpm, want, 1.0 - exp(-13.0 * dt))
