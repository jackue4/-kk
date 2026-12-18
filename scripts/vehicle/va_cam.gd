extends RefCounted
## VA-01 飞行器 · 追尾镜头（调研第 7 节「镜头就是手感的一半」）。载具引导的弹簧镜头（Vehicle-led Sprung Camera）。
## 2026-12-17 第二版（负责人试玩：「镜头上下滑动的时候位置会偏、整个镜头没有插值过渡、左右手感不好」）：
##   · 机身位置 / 朝向 / 姿态全用模拟的「画面插值」值（va_sim.draw_*）：模拟 1/60 秒一步，画面帧率不同步时不再一跳一跳
##   · 镜头绕一个固定的支点转：支点 = 机身中心往上一点；机位 = 支点往后退、看点 = 支点往前看。上下左右拖镜头只是绕支点转，
##     机身在画面上的位置不变（以前看点是「机身前方 + 速度前视」，拖过一定角度前视被一刀切掉，画面一下跳开）
##   · 所有量都是连续的弹簧 / 指数平滑：拖镜头的输入先进目标、镜头追上去（不再按鼠标事件一格一格跳）；距离、高度、视野、侧倾、
##     贴地抬高都平滑
##   · 左右：航向弹簧带「滞后补偿」—— 稳定转弯时镜头不再落后二十多度（以前机身在画面里横着甩），只留一个小的、固定的「机头朝弯里」
##     的角度（看得出在转、又看得见前面）；速度方向只取一小部分、先滤过，侧闪时镜头不跟着甩
##   · 俯仰：跟一部分航迹角（俯冲时低头看得见要冲去的地方）；爬升 / 下降时支点在竖直方向慢半拍（看得出在升降）
##   · 侧倾只跟机身的一小部分（档案 cam[4]）；速度感：越快视野越宽，推进再宽、镜头抖、速度线
##   · 鼠标 / 右摇杆 / 拖屏幕 = 绕着看，停手 1 秒后平滑转回机尾；不改飞行方向
## 2026-12-17 第三版（负责人：「还是有点轻飘飘」「进入载具镜头要拉远、快速移动要有运动模糊、跟汽车一样的系统；往前飞镜头缓动拉远、减速缓动恢复」）：
##   · 上车拉远、速度缓动拉远、加速蹿出、运动模糊（径向拖影 + drive 速度丝 + 速度线）都走载具通用件 vh_camfx.gd（和车同一套，参数 PROF_AIR）
##   · 分量感：竖直方向的过载让支点慢半拍（拉起时镜头被「压」下去、机身在画面里往上走；俯冲反过来）；转弯 / 拉起的过载越大，镜头的低频颤越明显
## 开着飞行器时停掉 CameraRig 自己的 _process；震动（add_trauma）、视野一顿（fov_punch）、速度线 / 拖影照旧写在 CameraRig 上。故意不写 class_name。

const FOV0 := 68.0
const FOV_BOOST := 11.0
const DIST := 6.0
const LOOK_DOWN := -0.10       # 平时镜头往下看一点（机身在画面中间偏下，看得见前面的地）
const Fx := preload("res://scripts/vehicle/vh_camfx.gd")
# 看哪飞哪（12-17 负责人：「上升下降可以通过玩家镜头的方向来调整，不用按其他的按键」）：镜头往上看 = 爬升、往下看 = 俯冲，
# 上下角就是目标爬升角；镜头不再自己回到水平（松手后保持你瞄的角度，想平飞就把镜头放回水平）。左右照旧是看四周 + 自动回正。
const AIM_DEAD := 0.045        # 水平附近这么多（约 2.6°）不算：平飞好拿
const AIM_GAIN := 1.1
const AIM_UP := 0.85           # 镜头最多往上瞄 / 往下瞄（弧度）
const AIM_DN := -0.95

var rig: CameraRig
var yaw := 0.0
var yaw_v := 0.0
var pit := LOOK_DOWN
var pit_v := 0.0
var orbit := Vector2.ZERO      # 玩家拖出来的角（x 左右、y 上下：正 = 往上看）—— 平滑过的
var orbit_t := Vector2.ZERO    # 目标
var aim_on := true             # va_ctl 给（--va-aim=off 关掉，回到「拖镜头只是看四周」）
var idle := 9.0
var fov := FOV0
var blend := 1.0
var k := 0.0
var roll := 0.0
var roll_v := 0.0
var fx: RefCounted = Fx.new()   # 载具镜头通用件
var pfx: ShaderMaterial        # 全屏后期（main._blur_mat），va_ctl 在 start 之前给
var _vy := 0.0
var _ay := 0.0                 # 竖直加速度（平滑过的）
var _gl := 0.0                 # 过载 0~1（平滑过的）
var _from := Transform3D.IDENTITY
var _from_rel := false          # _from 已换成「相对机身」的（上机过渡跟着机身走，机身飞走了镜头不会被落在原地）
var _from_fov := 66.0
var _boost := 0.0
var _low := 0.0
var _set := Vector2.ZERO
var _occ := -1.0
var _nt := 0.0
var _hover := 0.0
var _slip := 0.0
var _vlag := 0.0
var _lift := 0.0
var _lead := Vector3.ZERO
var _yr := 0.0                 # 滤过的转向角速度（滞后补偿用：直接用会在反打时让镜头甩一下）
var _occ_k := 1.0
var _pv := 0.0                 # 画面上的「视野一顿」：rig 给的是一下跳到位，这里 0.04 秒左右推上去（不再一帧硬切）              # 遮挡时机位收进来的比例（平滑过的）
var _noise := FastNoiseLite.new()


func start(r: CameraRig, y: float, py: float) -> void:
	rig = r
	_noise.frequency = 1.0
	_from = rig.global_transform
	_from_fov = rig.cam.fov
	blend = 0.0
	_from_rel = false
	k = 0.0
	fov = FOV0
	fx.call("start", Fx.PROF_AIR, pfx)
	var tg: Variant = rig.get("target")
	if tg is Node3D:
		fx.set("from_d", rig.cam.global_position.distance_to((tg as Node3D).global_position + Vector3(0.0, 1.45, 0.0)))      # 步行镜头离人（取景中心）多远
	jump(y, py)
	idle = 9.0
	rig.set_process(false)
	rig.view_off = Vector2.ZERO
	_write_rig()


func stop() -> void:
	if rig == null or not is_instance_valid(rig):
		return
	rig.snap(rig.yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	rig.set("_fov", rig.cam.fov)
	rig.set("_dist", DIST + 1.0)
	rig.set("_rq_piv", Vector3.INF)
	rig.set("_occ_d", -1.0)
	fx.call("stop", rig)
	rig.cam.rotation = Vector3.ZERO
	rig.cam.position = Vector3.ZERO
	rig.set_process(true)
	rig = null


## 瞬移以后（放回、换机）：弹簧全部归位
func jump(y: float, _py: float) -> void:
	yaw = y
	yaw_v = 0.0
	pit = LOOK_DOWN
	pit_v = 0.0
	orbit = Vector2.ZERO
	orbit_t = Vector2.ZERO
	roll = 0.0
	roll_v = 0.0
	fx.call("jump")
	_vy = 0.0
	_ay = 0.0
	_gl = 0.0
	_slip = 0.0
	_vlag = 0.0
	_lift = 0.0
	_lead = Vector3.ZERO
	_yr = 0.0
	_occ_k = 1.0
	_pv = 0.0
	_occ = -1.0


func shift(off: Vector3) -> void:
	if not _from_rel:
		_from.origin += off


## 看哪飞哪：镜头上下角折成目标爬升角（弧度，上正）；回头 / 侧着看的时候不算
func aim_cmd() -> float:
	if not aim_on:
		return 0.0
	var o := orbit.y
	var a := signf(o) * maxf(absf(o) - AIM_DEAD, 0.0) * AIM_GAIN
	return a * (1.0 - smoothstep(0.6, 1.2, absf(wrapf(orbit.x, -PI, PI))))


func _write_rig() -> void:
	rig.yaw = wrapf(yaw + orbit_t.x + PI, -PI, PI)
	rig.pitch = clampf(CameraRig.PITCH_DEFAULT + orbit_t.y, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
	_set = Vector2(rig.yaw, rig.pitch)


## 临界阻尼弹簧走一步（x 追 to，频率 w）；返回 (x, v)
static func _spring(x: float, v: float, to: float, w: float, h: float) -> Vector2:
	v += (w * w * (to - x) - 2.0 * w * v) * h
	return Vector2(x + v * h, v)


func tick(dt: float, s: RefCounted) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	if rig.cine_k > 0.001:      # Boss 登场一类的演出在用镜头：让给它
		rig.set_process(true)
		return
	rig.set_process(false)
	var rd := dt / maxf(Engine.time_scale, 0.05)
	var hh := minf(rd, 0.067)
	var n_sub := clampi(int(ceil(hh / 0.0084)), 1, 8)      # 弹簧按小步走（帧时长了也稳）
	var h := hh / float(n_sub)
	# ---- 玩家拖镜头：只改目标，镜头追上去
	var d := Vector2(wrapf(rig.yaw - _set.x, -PI, PI), rig.pitch - _set.y)
	if d.length() > 0.0002:
		orbit_t += d
		orbit_t.x = wrapf(orbit_t.x, -PI, PI)
		orbit_t.y = clampf(orbit_t.y, AIM_DN if aim_on else -0.55, AIM_UP if aim_on else 0.8)
		idle = 0.0
	idle += rd
	var t: Dictionary = s.get("t")
	var pf: Array = t["cam"]      # [距离, 高, 跟随快慢, 高速加几度视野, 跟侧倾的比例]
	var vel: Vector3 = s.call("draw_vel")
	var v := vel.length()
	var hv := Vector2(vel.x, vel.z).length()
	var top := float(t["top"])
	var wing: float = s.get("wing")
	var grounded: bool = s.get("grounded")
	# 停手一秒：平滑转回机尾（悬停时多等一会儿，方便停在空中四处看）
	if idle > 1.0 and (v > 3.0 or idle > 2.5):
		var back := 1.0 - exp(-2.2 * hh)
		orbit_t.x = wrapf(orbit_t.x - orbit_t.x * back, -PI, PI)
		if not aim_on or absf(orbit_t.y) < AIM_DEAD * 1.3:
			orbit_t.y -= orbit_t.y * back      # 瞄准时上下角留着（那是你要的爬升角）；已经在水平附近的才吸回水平
	var od := Vector2(wrapf(orbit_t.x - orbit.x, -PI, PI), orbit_t.y - orbit.y)
	orbit += od * (1.0 - exp(-16.0 * hh))
	orbit.x = wrapf(orbit.x, -PI, PI)
	k = lerpf(k, clampf(v / top, 0.0, 1.45), 1.0 - exp(-3.0 * hh))
	var kk := clampf(k, 0.0, 1.0)
	var boosting: float = s.get("boost_k")
	_boost = lerpf(_boost, boosting, 1.0 - exp(-(7.0 if boosting > _boost else 2.4) * hh))
	_hover = lerpf(_hover, 1.0 - clampf(hv / 9.0, 0.0, 1.0), 1.0 - exp(-3.0 * hh))
	# ---- 航向：临界阻尼弹簧 + 滞后补偿（稳定转弯时只落后 turn_show 那么多）
	var syaw: float = s.call("draw_yaw")
	_yr = lerpf(_yr, float(s.get("yaw_rate")), 1.0 - exp(-7.0 * hh))
	var yr := _yr
	var dodging := float(s.get("dodge_t")) < float((t["dodge"] as Array)[1])
	if hv > 6.0 and not dodging:
		var sl := clampf(wrapf(atan2(vel.x, vel.z) - syaw, -PI, PI), -0.5, 0.5) * 0.45 * wing
		_slip = lerpf(_slip, sl, 1.0 - exp(-3.0 * hh))
	elif hv <= 6.0:
		_slip = lerpf(_slip, 0.0, 1.0 - exp(-3.0 * hh))
	var w_y := float(pf[2])
	if grounded and hv < 2.0:
		w_y *= 0.6
	var turn_show := clampf(yr * 0.085, -0.15, 0.15)      # 机头朝弯里偏这么多：看得出在转
	var want := syaw + _slip + yr * (2.0 / w_y) - turn_show
	# ---- 俯仰：跟一部分航迹角
	var path := atan2(vel.y, maxf(hv, 4.0)) if v > 4.0 else 0.0
	# 瞄着角度飞的时候镜头就看你瞄的方向，不再叠一份航迹角（不然越爬镜头越往上翻）；镜头水平、用键升降时照旧跟一部分航迹
	var pw := 1.0 - smoothstep(0.03, 0.15, absf(orbit.y)) if aim_on else 1.0
	var p_want := LOOK_DOWN + clampf(path * lerpf(0.18, 0.62, wing), -0.62, 0.45) * pw
	# ---- 侧倾：只跟机身的一小部分
	var r_want := clampf(float(s.get("bank")) * float(pf[4]) + yr * v * 0.0006, -0.22, 0.22)
	for i in n_sub:
		var sp := _spring(0.0, yaw_v, wrapf(want - yaw, -PI, PI), w_y, h)
		yaw = wrapf(yaw + sp.x, -PI, PI)
		yaw_v = sp.y
		var pp := _spring(pit, pit_v, p_want, 4.2, h)
		pit = pp.x
		pit_v = pp.y
		var rr := _spring(roll, roll_v, r_want, 5.5, h)
		roll = rr.x
		roll_v = rr.y
	# ---- 低空：机位抬高一点、看远一点
	var gcl: float = s.get("gc")
	_low = lerpf(_low, clampf(1.0 - gcl / 16.0, 0.0, 1.0) * clampf(v / 15.0, 0.0, 1.0), 1.0 - exp(-2.5 * hh))
	# ---- 分量感：竖直方向慢半拍 —— 升降速度一部分、竖直过载一部分（拉起时镜头被「压」下去、机身在画面里往上走），连续、有上限
	_ay = lerpf(_ay, (vel.y - _vy) / maxf(hh, 0.004), 1.0 - exp(-6.0 * hh))
	_vy = vel.y
	_vlag = lerpf(_vlag, clampf(-vel.y * 0.025 - _ay * 0.035, -1.1, 1.1), 1.0 - exp(-4.0 * hh))
	var g_now := clampf((absf(float(s.get("acc_l"))) + absf(_ay)) / 45.0, 0.0, 1.0) * wing
	_gl = lerpf(_gl, g_now, 1.0 - exp(-5.0 * hh))
	# ---- 距离：上车拉远、速度缓动拉远、加速蹿出（载具通用件）；悬停时近一点
	fx.call("tick", rd, kk, _boost, float(s.get("acc_f")))
	var dd := maxf(float(fx.call("dist", float(pf[0]) - 0.3 * _hover)), 2.5)
	var hp: float = float(fx.call("high", float(pf[1]) * 0.7)) + 0.45 * _low - 0.2 * kk
	# ---- 机位：绕支点转
	var a := yaw + orbit.x
	var el := clampf(pit + orbit.y, -1.15, 0.95)
	var dir := Vector3(sin(a) * cos(el), sin(el), cos(a) * cos(el))      # 镜头朝前
	var dir_h := Vector3(sin(a), 0.0, cos(a))
	var center: Vector3 = s.call("draw_center")
	# 支点在机身上方、沿「镜头的上方」偏：上下拖镜头时机身在画面上的位置不变
	var cup := (Vector3.UP - dir * dir.y).normalized()
	var piv := center + cup * hp + Vector3(0.0, _vlag, 0.0)
	# 前视：只取速度里「镜头方向以外」的那部分（横向 / 竖向），小、连续；拖镜头越多越弱（平滑，没有一刀切）
	var lat := vel - dir * vel.dot(dir)
	var wf := 1.0 - smoothstep(0.12, 0.55, orbit.length())
	_lead = _lead.lerp(lat.limit_length(30.0) * 0.06 * wf, 1.0 - exp(-4.0 * hh))
	var eye := piv - dir * dd
	var look := piv + dir * (6.0 + 6.0 * kk + 3.0 * _low) + _lead
	# ---- 挡镜头：借 rig 的采样（被挡住马上收进来，不挡了慢慢退回）
	var keep: float = rig.get("_occ_d")
	rig.set("_occ_d", _occ)
	var step := rig.occl_step
	rig.occl_step = maxf(step, 0.7)
	var eye_o: Vector3 = rig.call("_occlude", piv, eye, rd)
	rig.occl_step = step
	_occ = rig.get("_occ_d")
	rig.set("_occ_d", keep)
	# 收进来很快（约 0.05 秒，不会久久地穿在楼里）、退回去慢，中间都是平滑的，不再一帧跳过去
	var ok := clampf(eye_o.distance_to(piv) / maxf(dd, 0.1), 0.05, 1.0)
	_occ_k = lerpf(_occ_k, ok, 1.0 - exp(-(20.0 if ok < _occ_k else 3.0) * hh))
	eye = piv - dir * dd * _occ_k
	# ---- 不钻地：贴地时抬高，抬起来快、放下去慢（都平滑）
	if rig.floor_fn.is_valid():
		var need := maxf(float(rig.floor_fn.call(eye.x, eye.z)) + 0.9 - eye.y, 0.0)
		_lift = lerpf(_lift, need, 1.0 - exp(-(22.0 if need > _lift else 3.0) * hh))
		eye.y += _lift
	# ---- 视野
	var punch: float = lerpf(float(rig.get("_punch")), 0.0, 1.0 - exp(-7.0 * hh))
	rig.set("_punch", punch)
	_pv = lerpf(_pv, punch, 1.0 - exp(-(26.0 if absf(punch) > absf(_pv) else 12.0) * hh))
	fov = lerpf(fov, FOV0 + float(pf[3]) * pow(kk, 1.2) + FOV_BOOST * _boost + maxf(k - 1.0, 0.0) * 12.0 - 3.0 * _hover, 1.0 - exp(-4.0 * hh))
	# ---- 震动：受击 trauma + 高速细颤 + 推进的抖
	var tr: float = maxf(float(rig.get("_trauma")) - rd * 1.6, 0.0)
	rig.set("_trauma", tr)
	_nt += rd * 22.0
	var stall: bool = s.get("stall")
	var fine := 0.06 * pow(kk, 3.0) + 0.12 * _boost + (0.12 if stall else 0.0) + 0.05 * float(s.get("warn")) + 0.09 * _gl * _gl
	var sh := tr * tr * 1.5 + fine * fine * 2.0
	var n := Vector3(_noise.get_noise_2d(_nt, 0.0), _noise.get_noise_2d(0.0, _nt), _noise.get_noise_2d(_nt, _nt)) * sh
	var up := Vector3.UP.rotated(dir_h, -roll)
	var xf := Transform3D(Basis.IDENTITY, eye).looking_at(look, up)
	var fv := clampf(fov + _pv, 40.0, 118.0)
	blend = minf(blend + rd / 0.6, 1.0)
	if blend < 1.0:
		if not _from_rel:
			_from.origin -= center
			_from_rel = true
		var e2 := blend * blend * (3.0 - 2.0 * blend)
		xf = Transform3D(_from.basis, _from.origin + center).interpolate_with(xf, e2)
		fv = lerpf(_from_fov, fv, e2)
	rig.global_transform = xf
	rig.cam.rotation = Vector3(n.x * 0.04, n.y * 0.04, n.z * 0.045)
	rig.cam.position = Vector3(n.y, n.x, 0.0) * 0.04
	rig.cam.fov = fv
	# ---- 后期：径向拖影 + drive 速度丝 + 速度线（载具通用件，和车同一套）。给模糊的速度一半按本机极速、一半按绝对速度（竹蜻蜓到顶也不会糊成战机那样）
	var kb := clampf(0.6 * kk + 0.4 * v / 70.0, 0.0, 1.1)
	fx.call("post", rig, rd, kb, _boost)
	_write_rig()
