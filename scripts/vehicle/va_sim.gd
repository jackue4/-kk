extends RefCounted
## VA-01 飞行器 · 飞行模型（纯算，不用刚体；1/60 秒子步，快了再按 0.9 米一段扫碰撞）。档案在 va_tune.gd。
## 照调研第 3 节分层，一帧里依次：
##   输入（in_*，外面写：键盘 / 手柄 / 触屏都整形成同一组数）
##   → 意图（想往哪转、想升还是降、想快还是慢）
##   → 辅助（协调转弯、自动回正、悬停保持、软着陆、低速保护、贴地拉起；assist 0~1 调强弱）
##   → 动力学（推力 / 阻力 / 重力沿航迹 / 升力不足下沉；速度方向追机头）
##   → 碰撞（关卡的 floor_at / solid_at：落地、擦墙、正撞、升限）
## 机翼模型和悬停模型各算一份速度，按 wing（机翼程度，随速度变）混合：竹蜻蜓 0，战机 1，御剑 / 飞鸢低速悬停、快了变机翼。
## 坐标同车：yaw 0 = 机头朝 +z，左转 yaw 增大；bank 正 = 往左压（左翼朝下）；pitch 正 = 抬头。故意不写 class_name。

const T := preload("res://scripts/vehicle/va_tune.gd")
const STEP := 1.0 / 60.0
const SWEEP := 0.9

# ---------------- 档案与关卡
var id := ""
var t: Dictionary = {}
var floor_fn := Callable()     # func(x, z, y) -> y 以下的落脚高（关卡的 floor_at）
var solid_fn := Callable()     # func(p) -> 这个点是不是实心（关卡的 solid_at）
var cap_fn := Callable()       # func(p) -> 这里最高能飞多高（关卡的 y_cap，可以没有）
var water_fn := Callable()     # func(x, z) -> 海面高（不在水上 = -INF，可以没有）
var assist := 1.0              # 辅助强度：1 普通档（默认），0.5 进阶，0 专家（只留防撞地的最低保护）

# ---------------- 输入（外面写）
var in_gas := 0.0              # 0~1 前进 / 油门
var in_brake := 0.0            # 0~1 制动（悬停机型低速时 = 后退）
var in_steer := 0.0            # -1~1 转向，左正
var in_climb := 0.0            # -1~1 上升正
var in_aim := 0.0              # 「看哪飞哪」：镜头给的目标爬升角（弧度，上正；va_cam.aim_cmd）。升降键没按时用它
var aim_on := false
var climb_eff := 0.0           # 实际在用的升降量（键 / 摇杆，或者瞄准折算的），给画面用
var in_side := 0.0             # -1~1 横移，左正（只有能悬停的机型）
var in_nitro := false          # 推进
var in_dodge := 0              # 侧闪：-1 往右 / 1 往左，读完清零

# ---------------- 状态
var pos := Vector3.ZERO        # 机身原点（世界）
var vel := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var pitch := 0.0               # 机翼模型的机头俯仰（控制量）
var bank := 0.0
var bank_v := 0.0
var pitch_v := 0.0             # 机头俯仰的角速度（俯仰是有惯性的弹簧：拉杆先「顶」一下才抬起来、松手略过一点再回稳 —— 分量感）
var e := 0.0                   # 引擎输出 0~1
var wing := 0.0
var fuel := 1.0                # 推进罐 0~1
var boost_k := 0.0             # 推进力度 0~1（平滑）
var boosting := false
var lock := false              # 烧空了：回到 25% 才能再推
var grounded := false
var gc := 99.0                 # 离脚下地面多高（机身最低点）
var over_water := false
var warn := 0.0                # 前方要撞地 / 撞楼 0~1（HUD「拉起」、贴地拉起辅助）
var stall := false
var stun := 0.0                # 撞墙后失控的剩余时间
var dodge_t := 9.0
var dodge_dir := 0.0
var dodge_cd := 0.0
var roll_vis := 0.0            # 侧闪的额外滚转（桶滚一整圈 / 侧摆）
var takeoff_t := 9.0           # 快捷起飞进行了多久
var acc_f := 0.0               # 机身坐标的前后 / 左右加速度（平滑，给镜头、姿态、驾驶员）
var acc_l := 0.0
var events: Array = []         # [名字, 参数…]，外面读完清空
var safe_pos := Vector3.ZERO
var safe_yaw := 0.0
var dist := 0.0                # 自检：飞了多远
var hits := 0                  # 自检：撞了几次
var max_speed := 0.0

var _acc := 0.0
var _safe_t := 0.0
var _warn_t := 0.0
var _hc := 1.0                 # 机身中心离原点多高
var _bottom := 0.0             # 机身最低点离原点（竹蜻蜓是人脚，负的）
var _top := 1.0
var _r_front := 1.0
var _r_side := 0.0
var _odd := false
var _prev_v := Vector3.ZERO
var _was_stall := false
var _was_sonic := false
var _no_in := 0.0              # 多久没有转向 / 爬升输入（自动回正等它）
# 画面插值：模拟按 1/60 秒一步走，画面帧率不一样（144 Hz、掉帧）时，画出来的位置 / 姿态在上一步和这一步之间按剩下的时间插 —— 不然机身和镜头一跳一跳
var _p0 := Vector3.ZERO
var _y0 := 0.0
var _pt0 := 0.0
var _rl0 := 0.0
var _v0 := Vector3.ZERO
var _pt1 := 0.0
var _rl1 := 0.0
var alpha := 1.0               # 0~1：画面在上一步和这一步之间的位置


func setup(air_id: String, fl: Callable, so: Callable) -> void:
	id = air_id
	t = T.of(air_id)
	floor_fn = fl
	solid_fn = so
	var box: Vector3 = (load("res://scripts/vehicle/vh_air.gd") as GDScript).call("of", air_id)["box"]
	var seat: Vector3 = t["seat"]
	if str(t["pose"]) == "hang":
		_bottom = seat.y
		_top = box.z
	else:
		_bottom = 0.0
		_top = maxf(box.z, seat.y + 1.5 * float(t["pk"]) if str(t["pose"]) != "none" else box.z)
	_hc = (_bottom + _top) * 0.5
	_r_front = maxf(box.y * 0.85, 0.6)
	_r_side = box.x * 0.8 if box.x > 1.0 else 0.0


## 放到 p（机身原点）、朝 y、带速度 v
func place(p: Vector3, y: float, v := Vector3.ZERO) -> void:
	pos = p
	yaw = y
	vel = v
	yaw_rate = 0.0
	bank = 0.0
	bank_v = 0.0
	pitch = 0.0
	pitch_v = 0.0
	stun = 0.0
	dodge_t = 9.0
	roll_vis = 0.0
	takeoff_t = 9.0
	_prev_v = v
	acc_f = 0.0
	acc_l = 0.0
	safe_pos = p
	safe_yaw = y
	var s := v.length()
	e = clampf(pow(s / maxf(float(t["top"]), 1.0), 2.0), 0.0, 1.0)
	wing = T.wing_at(t, s)
	_ground_probe()
	grounded = gc <= 0.05 and s < 1.0
	_snap_draw()


## 瞬移（放回、换机、循环世界挪了一截）以后：画面不要从老位置插过来
func _snap_draw() -> void:
	_pt1 = vis_pitch()
	_rl1 = vis_roll()
	_p0 = pos
	_y0 = yaw
	_pt0 = _pt1
	_rl0 = _rl1
	_v0 = vel
	alpha = 1.0


## 循环世界整个挪了一截
func shift(off: Vector3) -> void:
	pos += off
	_p0 += off
	safe_pos += off


## 画面用的（插值过的）：机身原点、朝向、速度、姿态
func draw_pos() -> Vector3:
	return _p0.lerp(pos, alpha)


func draw_yaw() -> float:
	return _y0 + wrapf(yaw - _y0, -PI, PI) * alpha


func draw_vel() -> Vector3:
	return _v0.lerp(vel, alpha)


func draw_center() -> Vector3:
	return draw_pos() + Vector3(0.0, _hc, 0.0)


func draw_basis() -> Basis:
	var pt := lerpf(_pt0, _pt1, alpha)
	var rl := _rl0 + wrapf(_rl1 - _rl0, -PI, PI) * alpha
	return Basis(Vector3.UP, draw_yaw()) * Basis(Vector3.RIGHT, -pt) * Basis(Vector3.BACK, -rl)


func speed() -> float:
	return vel.length()


## 前进速度（沿机头水平方向）
func fspeed() -> float:
	return vel.dot(fwd_flat())


func fwd_flat() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func left_flat() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func nose() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## 机身画出来的俯仰：机翼模型 = 机头俯仰；悬停模型 = 往前飞时前倾、加速时再压一点、减速时抬头
func vis_pitch() -> float:
	var hp := 0.0
	if wing < 0.999:
		var hv: Array = t["hov"]
		var top_h := maxf(float(hv[0]), 1.0)
		hp = -float(t["tilt"]) * clampf(fspeed() / top_h, -0.6, 1.0) - clampf(acc_f * 0.018, -0.22, 0.22)
		hp += climb_eff * 0.06
	# 机翼：加速时机头微微上扬（被推着「坐」进去）、减速时微微点头 —— 只是画面
	return lerpf(hp, pitch + clampf(acc_f * 0.005, -0.06, 0.06), wing)


func vis_roll() -> float:
	return bank + roll_vis


## 飞行器的姿态（给画面）
func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -vis_pitch()) * Basis(Vector3.BACK, -vis_roll())


func center() -> Vector3:
	return pos + Vector3(0.0, _hc, 0.0)


## 天上的升限（档案和关卡取低的）
func ceiling() -> float:
	var c := float(t["ceil"])
	if cap_fn.is_valid():
		c = minf(c, float(cap_fn.call(pos)))
	return c


## 快捷起飞（调研 9.1）：在地上上机 → 自己离地；战机弹射出去（带够最低速度）
func takeoff() -> void:
	takeoff_t = 0.0
	grounded = false
	events.append(["takeoff"])


func step(dt: float) -> void:
	_acc += minf(dt, 0.1)
	while _acc >= STEP * 0.999:
		_acc -= STEP
		_p0 = pos
		_y0 = yaw
		_pt0 = _pt1
		_rl0 = _rl1
		_v0 = vel
		_sub(STEP)
		_pt1 = vis_pitch()
		_rl1 = vis_roll()
		# 姿态给画面用的加速度（机身坐标）：每一步算、按时间平滑（以前按画面帧算，没走步的帧是 0、走两步的帧翻倍，一抖一抖）
		var a := (vel - _prev_v) / STEP
		_prev_v = vel
		var k := 1.0 - exp(-8.0 * STEP)
		acc_f = lerpf(acc_f, a.dot(fwd_flat()), k)
		acc_l = lerpf(acc_l, a.dot(left_flat()), k)
	alpha = clampf(_acc / STEP, 0.0, 1.0)


func _sub(h: float) -> void:
	var s := vel.length()
	wing = T.wing_at(t, maxf(vel.dot(fwd_flat()), 0.0))      # 按往前飞的速度算（往下掉得快不算）
	var cls := str(t["cls"])
	var ctl := 1.0 if stun <= 0.0 else 0.25
	stun = maxf(stun - h, 0.0)
	var st := clampf(in_steer, -1.0, 1.0) * ctl
	var cl := clampf(in_climb, -1.0, 1.0) * ctl
	var gas := clampf(in_gas, 0.0, 1.0)
	var brk := clampf(in_brake, 0.0, 1.0)
	# 看哪飞哪：键 / 摇杆没在升降时，按镜头的上下角飞（机翼 = 拉到那个爬升角；悬停 = 按往前的速度折成升降速度）
	var aim := clampf(in_aim, -1.2, 1.2) * ctl if aim_on and absf(cl) < 0.05 and not grounded else 0.0
	climb_eff = cl if absf(cl) >= 0.05 else clampf(aim / 0.5, -1.0, 1.0)
	_no_in = _no_in + h if absf(st) < 0.05 and absf(cl) < 0.05 and absf(aim) < 0.03 else 0.0
	# ---------------- 推进罐
	var bt: Array = t["boost"]
	var want_b := in_nitro and not grounded
	if want_b and lock:
		want_b = false
	if in_nitro and not boosting and want_b and fuel > 0.02:
		events.append(["boost"])
	elif in_nitro and lock and not boosting and fuel < 0.25 and not _was_b_denied:
		events.append(["empty"])
	_was_b_denied = in_nitro and lock
	boosting = want_b and fuel > 0.0
	if boosting:
		fuel = maxf(fuel - h / float(bt[2]), 0.0)
		_regen_wait = float(bt[4])
		if fuel <= 0.0:
			lock = true
			boosting = false
			events.append(["empty"])
	else:
		_regen_wait -= h
		if _regen_wait <= 0.0:
			fuel = minf(fuel + h / float(bt[3]), 1.0)
		if lock and fuel >= 0.25:
			lock = false
	boost_k = move_toward(boost_k, 1.0 if boosting else 0.0, h / (0.12 if boosting else 0.38))
	# ---------------- 引擎（调研 6.5：油门目标 → 引擎输出按响应时间追上 → 推力）
	var top := float(t["top"])
	var cruise := float(t["cruise"])
	var idle := pow(cruise / top, 2.0) * smoothstep(0.3, 0.9, wing) if cruise > 0.0 else 0.0
	var et := lerpf(idle, 1.0, gas)
	if grounded:
		et = gas      # 在地上没有巡航：松手慢慢停
	if brk > 0.1:
		et = 0.0
	if boosting:
		et = 1.0
	e += (et - e) * (1.0 - exp(-3.0 * h / maxf(float(t["spool"]), 0.05)))
	# ---------------- 侧闪
	dodge_cd = maxf(dodge_cd - h, 0.0)
	var dg: Array = t["dodge"]
	if in_dodge != 0 and dodge_cd <= 0.0 and not grounded:
		dodge_dir = float(signi(in_dodge))
		dodge_t = 0.0
		dodge_cd = float(dg[2])
		vel += left_flat() * dodge_dir * float(dg[0]) * (0.55 if wing > 0.5 else 0.3)
		events.append(["dodge", dodge_dir])
	in_dodge = 0
	dodge_t += h
	var dk := 0.0
	if dodge_t < float(dg[1]):
		var u := dodge_t / float(dg[1])
		dk = sin(u * PI)
		if int(dg[3]) == 1:
			roll_vis = dodge_dir * TAU * (u * u * (3.0 - 2.0 * u))      # 桶滚：一整圈，两头慢
		else:
			roll_vis = dodge_dir * 0.62 * dk
	else:
		roll_vis = 0.0
	# ---------------- 快捷起飞
	if takeoff_t < 0.9:
		takeoff_t += h
		var lift := 1.0 - takeoff_t / 0.9
		if cls == "jet":
			var want := maxf(float(t["vmin"]) * 1.15, fspeed())
			vel = vel.move_toward(fwd_flat() * want + Vector3(0.0, 9.0 * lift, 0.0), 90.0 * h)
			pitch = lerpf(pitch, 0.16, 1.0 - exp(-6.0 * h))
		else:
			vel.y = maxf(vel.y, float(t["climb"]) * 0.85 * lift + 1.0)
	# ---------------- 姿态：侧倾（二阶弹簧，先倾斜再转弯）
	var bmax := float(t["bank"])
	var tb := 0.0
	if cls == "rotor":
		tb = st * bmax * clampf(s / 12.0, 0.25, 1.0) + clampf(in_side, -1.0, 1.0) * bmax * 0.7
	else:
		tb = st * bmax * lerpf(clampf(s / 10.0, 0.3, 1.0), 1.0, wing) + clampf(in_side, -1.0, 1.0) * bmax * 0.5 * (1.0 - wing)
	if grounded:
		tb = 0.0
	var bw := float(t["bank_w"])
	bank_v += (bw * bw * (tb - bank) - 2.0 * float(t["bank_z"]) * bw * bank_v) * h
	bank += bank_v * h
	bank = clampf(bank, -1.45, 1.45)
	# ---------------- 转向角速度（调研 6.4：起步快、松手比起步还快一点但不瞬停、反打先消掉原来的）
	var lf := 1.0
	var vmin := float(t["vmin"])
	if vmin > 0.0:
		lf = clampf(s / vmin, 0.0, 1.0)
		lf *= lf
	var protect := (0.55 * assist + 0.15) * smoothstep(0.3 * vmin, 0.8 * vmin, s)      # 低速保护只在最低速度附近（真慢到停住了照样往下掉）
	var lfe := maxf(lf, protect) if wing > 0.5 else 1.0
	var tr := 0.0
	if wing > 0.001:
		var glat := float(t["glat"])
		var drifting := brk > 0.2 and absf(st) > 0.3 and s > vmin * 1.1 and wing > 0.5
		if drifting:
			glat *= 1.45      # 刹车 + 转向 = 急转：半径小、掉速快
		var lim := minf(float(t["turn"]), glat / maxf(s, 1.0))
		var coord := lim * sin(bank) / sin(maxf(bmax, 0.1))
		# 按着：四分之一直接给（一按就有）、其余跟着侧倾（先压弯再转）；松手：大半直接归零 —— 机身还在回平，航向已经停住，不会「松了手还在转」
		tr = lerpf(coord, lim * st, 0.25 if absf(st) > 0.05 else 0.65) * lerpf(0.35, 1.0, lfe)
	var th := st * float(t["hturn"])
	var target := lerpf(th, tr, wing)
	if grounded:
		target = st * (0.9 * clampf(s / 8.0, 0.2, 1.0) if cls == "jet" else float(t["hturn"]) * 0.6)
	var building := absf(target) > absf(yaw_rate) and signf(target) == signf(yaw_rate)
	var ya := float(t["yaw_up"]) if building or absf(yaw_rate) < 0.02 else float(t["yaw_dn"])
	yaw_rate = move_toward(yaw_rate, target, ya * h)
	yaw = wrapf(yaw + yaw_rate * h, -PI, PI)
	# ---------------- 俯仰（机翼）：按住 = 拉到最大俯仰角，松手自动回平（辅助：低速压机头、贴地拉起、升限）
	var c_top := ceiling()
	if wing > 0.001:
		var pt := cl * float(t["pitch"])
		if absf(aim) > 0.0:
			pt = clampf(aim, -float(t["pitch"]), float(t["pitch"]))
		if lf < 1.0 and wing > 0.5 and not grounded:
			pt = minf(pt, lerpf(-0.30 * assist, pt, lf))      # 掉速了：机头自己往下压，换回速度（普通档不会失控）
		if warn > 0.05 and cl > -0.5:
			pt = maxf(pt, 0.42 * warn * (0.35 + 0.65 * assist))      # 前面要撞：轻轻往上带（玩家硬往下推就不管）
		if gc < 12.0 and s < vmin * 1.6 and wing > 0.5 and not grounded:
			pt = maxf(pt, lerpf(-0.05, pt, clampf(gc / 12.0, 0.0, 1.0)))      # 低速贴近地面：自动拉平，平平地落下去
		if pos.y > c_top - 25.0:
			pt = minf(pt, lerpf(pt, -0.05, clampf((pos.y - (c_top - 25.0)) / 25.0, 0.0, 1.0)))
		var rate := float(t["pitch_w"])
		if absf(cl) < 0.05 and absf(aim) < 0.03:
			var lv: Array = t["level"]
			rate = float(lv[1]) * assist * clampf((_no_in - float(lv[0])) / 0.25, 0.0, 1.0) if _no_in > float(lv[0]) else 0.0
			rate = maxf(rate, 0.6)
		if grounded:
			pt = 0.0
			rate = 8.0
		# 二阶弹簧（阻尼 0.82：几乎不过冲，但有「惯性」—— 以前是一阶追，机头一推就到、一松就停，没有重量）
		var pw := rate * 1.5
		pitch_v += (pw * pw * (pt - pitch) - 2.0 * 0.82 * pw * pitch_v) * h
		pitch += pitch_v * h
		pitch = clampf(pitch, -1.35, 1.35)
	else:
		pitch = lerpf(pitch, 0.0, 1.0 - exp(-6.0 * h))
		pitch_v = 0.0
	# ---------------- 速度：悬停模型
	var fwd := fwd_flat()
	var lft := left_flat()
	var bm := lerpf(1.0, float(bt[1]), boost_k)
	var v_h := vel
	if wing < 0.999:
		var hv: Array = t["hov"]
		var hz := Vector3(vel.x, 0.0, vel.z)
		# 转向时速度跟着机头转过去大半（不然一转弯就像在冰上横着滑出去；留一点点甩，悬停机才像悬停机）
		hz = hz.rotated(Vector3.UP, yaw_rate * h * 0.85)
		var f_now := hz.dot(fwd)
		var top_f := float(hv[0]) * bm
		var f_t := 0.0
		if brk > 0.1:
			f_t = -float(hv[1]) * brk if wing < 0.3 and f_now < 6.0 else 0.0
		elif gas > 0.01 or boosting:
			f_t = top_f * (1.0 if boosting else gas)
			if wing > 0.0 and f_now > f_t:
				f_t = f_now      # 机翼那边在加速：悬停这边不往回拽
		var side := clampf(in_side, -1.0, 1.0) * float(hv[2]) + (dodge_dir * float(dg[0]) * dk if dodge_t < float(dg[1]) else 0.0)
		var tgt := fwd * f_t + lft * side
		var d := tgt - hz
		var slowing := tgt.length() < hz.length() - 0.1 or d.dot(hz) < 0.0
		var a := float(hv[4]) if slowing else float(hv[3]) * (1.0 + 0.6 * boost_k)
		a *= lerpf(0.45, 1.0, clampf(d.length() / maxf(top_f * 0.35, 1.0), 0.0, 1.0))      # 先猛后缓：快到了慢慢贴上去
		hz += d.limit_length(a * h)
		var vy_t := cl * (float(t["climb"]) if cl > 0.0 else float(t["sink"]))
		if absf(aim) > 0.0:
			vy_t = clampf(maxf(hz.dot(fwd), 0.0) * tan(clampf(aim, -1.2, 1.2)), -float(t["sink"]), float(t["climb"]))
		if gc < 7.0 and vy_t < 0.0:
			vy_t = maxf(vy_t, -(0.9 + gc * 1.3))      # 软着陆：越近地面下降越慢
		if pos.y > c_top - 10.0 and vy_t > 0.0:
			vy_t *= clampf((c_top - pos.y) / 10.0, 0.0, 1.0)
		var vy := move_toward(vel.y, vy_t, float(t["vacc"]) * h)
		v_h = Vector3(hz.x, vy, hz.z)
	# ---------------- 速度：机翼模型
	var v_w := vel
	if wing > 0.001:
		var vd := vel / s if s > 0.5 else nose()
		var top_e := top * bm
		var extra := float(bt[0]) * boost_k
		var thrust := float(t["acc"]) * e + extra - (float(t["acc"]) + extra) * pow(s / top_e, 2.0)
		var grav := -T.G * vd.y * float(t["energy"])
		var brake := brk * float(t["brake"])
		if vmin > 0.0 and wing > 0.5:
			brake *= clampf((s - vmin * 0.95) / (vmin * 0.3), 0.0, 1.0)      # 速度保护：减速板不把飞机刹到失速
		# 诱导阻力（分量感）：转弯 / 拉起的过载越大掉速越多 —— 急转、猛拉要付出速度，推进能顶回来；以前转多急都不掉速，像在轨道上飘
		var a_lat := s * sqrt(yaw_rate * yaw_rate + 0.3 * pitch_v * pitch_v)      # 俯仰那份打折：推拉机头是常用动作，不能一动就大掉速
		var ind := float(t.get("ind", 0.0)) * a_lat * a_lat / maxf(float(t["glat"]), 1.0)
		var s2 := maxf(s + (thrust + grav - brake - ind) * h, 0.0)
		var g := float(t["grip"]) * lfe
		if brk > 0.2 and absf(st) > 0.3 and wing > 0.5:
			g *= 0.4      # 急转：机头先转过去、速度方向慢慢跟（甩尾的感觉）
		var n := nose()
		if vd.dot(n) > -0.95:
			vd = vd.slerp(n, 1.0 - exp(-g * h)).normalized()
		v_w = vd * s2
		if not grounded:
			v_w.y -= T.G * (1.0 - lfe) * h
		if takeoff_t < 0.9 and cls == "jet":
			v_w = vel
	vel = v_h.lerp(v_w, wing)
	# ---------------- 地面
	if grounded:
		var hz2 := Vector3(vel.x, 0.0, vel.z)
		if cls == "jet":
			var f2 := maxf(hz2.dot(fwd), 0.0)
			f2 += (float(t["acc"]) * e * 0.8 - 3.0 - brk * float(t["brake"])) * h
			f2 = maxf(f2, 0.0)
			hz2 = fwd * f2
		else:
			hz2 = hz2.move_toward(Vector3.ZERO, 30.0 * h)
		vel = Vector3(hz2.x, 0.0, hz2.z)
		var go := cl > 0.2 or (cls != "jet" and gas > 0.2)
		if cls == "jet":
			go = vel.length() > vmin * 0.95 and (cl > 0.1 or (gas > 0.3 and vel.length() > vmin * 1.12))
		if go:
			grounded = false
			if cls == "jet":
				pitch = 0.2
				vel.y = 3.0
			else:
				vel.y = float(t["climb"]) * 0.6
			events.append(["liftoff"])
	# ---------------- 升限
	if pos.y > c_top and vel.y > 0.0:
		vel.y = minf(vel.y, (c_top - pos.y) * 2.0)
	# ---------------- 失速（只有战机会提示）
	stall = cls == "jet" and not grounded and takeoff_t >= 0.9 and s < vmin * 0.85
	if stall and not _was_stall:
		events.append(["stall"])
	_was_stall = stall
	var sonic := s > top * 1.18
	if sonic and not _was_sonic:
		events.append(["sonic"])
	_was_sonic = sonic
	# ---------------- 走一步 + 碰撞
	_move(h)
	max_speed = maxf(max_speed, vel.length())
	# ---------------- 前方要不要撞（隔 0.1 秒看一次）
	_warn_t -= h
	if _warn_t <= 0.0:
		_warn_t = 0.1
		_probe_ahead()
	# ---------------- 记一个安全点（复位用）
	_safe_t += h
	if _safe_t > 1.0 and gc > 1.5 and stun <= 0.0 and pos.is_finite():
		_safe_t = 0.0
		safe_pos = pos
		safe_yaw = yaw


var _regen_wait := 0.0
var _was_b_denied := false


func _move(h: float) -> void:
	var mv := vel * h
	var ln := mv.length()
	var n := maxi(int(ceilf(ln / SWEEP)), 1)
	var d := mv / float(n)
	for i in n:
		var p := pos + d
		if _hit(p):
			return
		pos = p
		dist += d.length()
	_ground_probe()
	_ground(h)


## 脚下：最低点离地多高；水面也算
func _ground_probe() -> void:
	var fh := -1.0e9
	if floor_fn.is_valid():
		fh = float(floor_fn.call(pos.x, pos.z, pos.y + _top))
	over_water = false
	if water_fn.is_valid():
		var sea := float(water_fn.call(pos.x, pos.z))
		if sea > fh:
			fh = sea + 0.15
			over_water = true
	gc = pos.y + _bottom - fh


func _ground(h: float) -> void:
	if gc > 0.0:
		if grounded and gc > 0.6:
			grounded = false      # 开出楼顶边缘：掉下去
		return
	# 穿进地面了：放回地面上
	pos.y -= gc
	var imp := -vel.y
	gc = 0.0
	if grounded:
		vel.y = maxf(vel.y, 0.0)
		return
	var cls := str(t["cls"])
	var hs := Vector2(vel.x, vel.z).length()
	var soft := imp < 9.0 and hs < 14.0 if cls != "jet" else imp < 7.5 and pitch > -0.3
	if takeoff_t < 0.9:
		vel.y = maxf(vel.y, 2.0)
		return
	if soft:
		grounded = true
		vel.y = 0.0
		if cls != "jet":
			vel.x *= 0.5
			vel.z *= 0.5
		events.append(["land", imp, over_water])
	else:
		# 砸地：弹起来、掉速、震一下（不会坏）
		vel.y = imp * 0.32 + 1.5
		vel.x *= 0.62
		vel.z *= 0.62
		pitch = maxf(pitch, 0.1)
		stun = maxf(stun, 0.35 / float(t["tough"]))
		hits += 1
		events.append(["crash", pos, Vector3.UP, imp + hs * 0.3, over_water])


## 这一点撞不撞：机身中心、机头、宽的机型两个翼尖（隔帧轮流）
func _hit(p: Vector3) -> bool:
	if not solid_fn.is_valid():
		return false
	var c := p + Vector3(0.0, _hc, 0.0)
	var dv := Vector3(vel.x, vel.y * 0.3, vel.z)
	var dir := dv.normalized() if dv.length() > 0.5 else fwd_flat()
	var pts: Array[Vector3] = [c, c + dir * _r_front]
	_odd = not _odd
	if _r_side > 0.0:
		pts.append(c + left_flat() * (_r_side if _odd else -_r_side))
	var ground := pos.y + _bottom - gc      # 脚下那层地：比它低的点交给落地处理，不当成墙
	for q: Vector3 in pts:
		if q.y < ground + 0.4:
			continue
		if bool(solid_fn.call(q)):
			_bounce(q, p)
			return true
	return false


## 撞了：法线从周围哪边是空的凑出来；擦着 = 顺着墙滑走、掉一点速；正撞 = 弹回来、失控一下
func _bounce(q: Vector3, p_try: Vector3) -> void:
	var nrm := Vector3.ZERO
	for r: float in [0.9, 1.8]:
		for dv: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3.UP, Vector3.DOWN,
				Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, 0.7), Vector3(0.7, 0, -0.7), Vector3(-0.7, 0, -0.7)]:
			if not bool(solid_fn.call(q + dv * r)):
				nrm += dv
	if nrm.length() < 0.3:
		nrm = -vel.normalized() if vel.length() > 0.1 else Vector3.UP
	nrm = nrm.normalized()
	var s := vel.length()
	var vn := vel.dot(nrm)
	# 往外推，直到几个检查点都空
	var k := 0
	var c0 := pos + Vector3(0.0, _hc, 0.0)
	while k < 24 and bool(solid_fn.call(c0)):
		pos += nrm * 0.15
		c0 += nrm * 0.15
		k += 1
	if vn >= 0.0:
		return
	var tang := vel - nrm * vn
	var head := -vn / maxf(s, 0.1)      # 1 = 正撞，0 = 擦着
	var tough := float(t["tough"])
	hits += 1
	if head > 0.62:
		vel = tang * 0.30 + nrm * minf(-vn * 0.25 + 2.0, 9.0)
		stun = 0.55 / tough
		yaw_rate += (0.9 if randf() < 0.5 else -0.9) * clampf(-vn / 30.0, 0.2, 1.0)
		boost_k = 0.0
		events.append(["crash", q, nrm, -vn])
	else:
		vel = tang * lerpf(1.0, tough, head * 1.6) + nrm * minf(-vn * 0.15 + 1.0, 3.0)
		bank_v += signf(nrm.dot(left_flat())) * -2.0 * head
		events.append(["scrape", q, nrm, -vn])


## 沿着速度往前看 0.35 / 0.7 / 1.1 秒：要撞地或撞楼 → warn
func _probe_ahead() -> void:
	warn = 0.0
	var s := vel.length()
	if s < 12.0 or grounded or not floor_fn.is_valid():
		return
	# 慢慢往下落（降落、悬停下降）不算危险：那是软着陆 / 自动拉平管的
	var landing := vel.y > -1.5 or (wing > 0.5 and s < float(t["vmin"]) * 1.6) or (wing <= 0.5 and absf(vel.y) > Vector2(vel.x, vel.z).length())
	for tt: float in [0.35, 0.7, 1.1]:
		var q := pos + vel * minf(tt, 120.0 / s) + Vector3(0.0, _hc, 0.0)
		var hit := not landing and float(floor_fn.call(q.x, q.z, q.y + 2.0)) > q.y - _hc + _bottom - 0.3      # 照这样飞下去机身最低点会钻进地里
		if not hit and solid_fn.is_valid():
			hit = bool(solid_fn.call(q))
		if hit:
			warn = clampf(1.25 - tt, 0.0, 1.0)
			return
