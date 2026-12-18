extends RefCounted
## VH-01 载具 · 追车镜头（照极品飞车的追尾机位）。开车时停掉 CameraRig 自己的 _process，机位由这里算；震动（add_trauma）、视野一顿（fov_punch）、
## 速度线 / 径向拖影（blur_strength / rush_k）照旧写在 CameraRig 上，别的系统不用管现在是不是在开车。
##   · 速度感主要靠视野：66 度 → 高速 85，氮气再往上顶；机位同时压低、拉远
##   · 加速 / 氮气那一下车先蹿出去，镜头慢半拍追上；刹车时反过来顶近
##   · 过弯车先转、镜头后转，漂移时镜头主要看「车往哪儿去」，车身侧面露出来
##   · 鼠标 / 触屏拖动 = 看四周，停手后自己转回车后
## 2026-12-17 起上车拉远、速度缓动拉远、加速蹿出、运动模糊都走载具通用件 vh_camfx.gd（飞行器镜头同一套）。
## 故意不写 class_name。

const Fx := preload("res://scripts/vehicle/vh_camfx.gd")

const FOV0 := 66.0
const FOV_V := 19.0
const FOV_BOOST := 10.0
const DIST := 6.0               # 交还镜头时从多远开始收
# 2026-12-17 VS-01 负责人：「进入载具镜头要自动拉远，速度很快时强化运动模糊」
# 机位整体拉远（far）、上车从近处拉到远处（near / pull_t）、速度拉远都在 vh_camfx.PROF_CAR
const FAR_UP := 0.80           # 跟着抬高一点，免得拉远以后车顶挡住前面的路

var rig: CameraRig
var yaw := 0.0                 # 镜头看向（和车同一套：0 = +z）
var orbit := Vector2.ZERO      # 玩家拖出来的（偏航、俯仰）
var idle := 9.0
var fov := FOV0
var blend := 1.0               # 上车后从原来的机位滑过来 0 → 1
var k := 0.0                   # 速度 0~1（平滑）
var _from := Transform3D.IDENTITY
var _from_fov := 66.0
var fx: RefCounted = Fx.new()   # 载具镜头通用件
var _odo := 0.0                # 走过的路（米）：路面颠簸按路程取噪声，越快颠得越密
var _jolt := 0.0               # 推头那一下镜头往下一沉、再弹回（弧度）
var _jolt_v := 0.0
var _y := 0.0
var _boost := 0.0
var _roll := 0.0
var _side := 0.0
var _set := Vector2.ZERO
var _occ := -1.0
var _odd := false
var _nt := 0.0
var _noise := FastNoiseLite.new()
var pfx: ShaderMaterial        # 全屏后期（main._blur_mat）：开车时写 drive，桌面档拖影更长更靠里、两档都加往外流的速度丝（交给 fx）


func start(r: CameraRig, y: float, py: float) -> void:
	rig = r
	_noise.frequency = 1.0
	yaw = y
	_y = py
	_from = rig.global_transform
	_from_fov = rig.cam.fov
	fov = FOV0
	blend = 0.0
	fx.call("start", Fx.PROF_CAR, pfx)
	k = 0.0
	orbit = Vector2.ZERO
	idle = 9.0
	_occ = -1.0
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
	rig.set_process(true)
	rig = null


## 瞬移 / 复位以后：直接到位
func jump(y: float, py: float) -> void:
	yaw = y
	_y = py
	fx.call("jump")
	_occ = -1.0


func _write_rig() -> void:
	rig.yaw = wrapf(yaw + orbit.x + PI, -PI, PI)
	rig.pitch = clampf(CameraRig.PITCH_DEFAULT + orbit.y, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
	_set = Vector2(rig.yaw, rig.pitch)


## s = vh_sim；p = 车底中心（画面上的）；size = 车半宽 / 半长 / 高
func tick(dt: float, s: RefCounted, p: Vector3, size: Vector3) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	if rig.cine_k > 0.001:      # Boss 登场一类的演出在用镜头：让给它
		rig.set_process(true)
		return
	rig.set_process(false)
	var rd := dt / maxf(Engine.time_scale, 0.05)
	# 玩家拖了镜头（rig 的鼠标输入 / 触屏层改的是 rig.yaw / pitch）
	var d := Vector2(wrapf(rig.yaw - _set.x, -PI, PI), rig.pitch - _set.y)
	if d.length() > 0.0002:
		orbit += d
		orbit.x = wrapf(orbit.x, -PI, PI)
		orbit.y = clampf(orbit.y, -0.55, 0.7)
		idle = 0.0
	idle += rd
	var v: float = s.call("speed")
	var vf: float = s.call("fspeed")
	if idle > 0.9 and v > 3.0:
		orbit = orbit.lerp(Vector2.ZERO, 1.0 - exp(-3.2 * dt))
	var td: Dictionary = s.get("t")
	var top: float = td["top"]
	var pf: Array = td["cam"]      # 这辆车的镜头：[距离, 高, 跟得多快, 视野加几度]
	k = lerpf(k, clampf(v / top, 0.0, 1.35), 1.0 - exp(-3.5 * dt))
	var boosting: float = s.call("boost_k")
	_boost = lerpf(_boost, boosting, 1.0 - exp(-(6.5 if boosting > _boost else 2.6) * dt))
	# 朝哪儿看：抓地时跟车头（慢半拍），漂移时主要跟速度方向
	var want: float = s.get("yaw")
	var rate := float(pf[2])
	if bool(s.get("drift")) and v > 4.0:
		var vel: Vector3 = s.get("vel")
		want = atan2(vel.x, vel.z) + float(s.get("ang")) * 0.42
		rate = float(pf[2]) * 0.80
	elif not bool(s.get("grounded")):
		rate = 2.2
	if vf < -1.5 and idle > 1.0:
		rate = 2.0
	yaw = wrapf(yaw + wrapf(want - yaw, -PI, PI) * (1.0 - exp(-rate * dt)), -PI, PI)
	var air := not bool(s.get("grounded"))
	_y = lerpf(_y, p.y, 1.0 - exp(-(6.0 if air else 13.0) * dt))
	_y = clampf(_y, p.y - 2.2, p.y + 1.6)
	var kk := clampf(k, 0.0, 1.0)
	# 上车拉远 + 速度缓动拉远 + 蹿出去 / 顶上来（通用件）
	fx.call("tick", rd, kk, _boost, float(s.get("acc_f")))
	var surge: float = fx.get("surge")
	var dist: float = fx.call("dist", float(pf[0]))
	var high: float = float(fx.call("high", float(pf[1]) + FAR_UP)) - 0.40 * kk + 0.10 * surge
	var a := yaw + orbit.x
	var dir := Vector3(sin(a), 0.0, cos(a))
	var rt := Vector3(-dir.z, 0.0, dir.x)      # 画面右
	var yr: float = s.get("yaw_rate")
	_side = lerpf(_side, clampf(yr * v * 0.011, -0.75, 0.75), 1.0 - exp(-3.0 * dt))
	var piv := Vector3(p.x, _y + 1.15, p.z)
	var el := orbit.y
	var back := -dir * cos(el) * dist + Vector3(0.0, high - 1.15 - sin(el) * dist, 0.0) + rt * _side * 0.8
	var eye := piv + back
	var look := piv + dir * (2.6 + 3.5 * kk) * maxf(cos(orbit.x), 0.0) + Vector3(0.0, 0.25 + (sin(el) * 3.0), 0.0) - rt * _side * 0.5
	# 挡镜头：借 rig 的采样（它自己的距离记录先换出来）
	_odd = not _odd
	if _occ >= 0.0 or _odd:      # 没挡着的时候隔一帧查一次；挡着了每帧查
		var keep: float = rig.get("_occ_d")
		rig.set("_occ_d", _occ)
		var step := rig.occl_step
		rig.occl_step = maxf(step, 0.7)      # 楼是大块的，采样稀一点看不出来，省一大半查询
		eye = rig.call("_occlude", piv, eye, dt)
		rig.occl_step = step
		_occ = rig.get("_occ_d")
		rig.set("_occ_d", keep)
	if rig.floor_fn.is_valid():
		eye.y = maxf(eye.y, float(rig.floor_fn.call(eye.x, eye.z)) + 0.55)
	# 侧倾：往弯里压一点
	_roll = lerpf(_roll, clampf(yr * v * 0.0016, -0.075, 0.075), 1.0 - exp(-4.0 * dt))
	# 视野
	var punch: float = lerpf(float(rig.get("_punch")), 0.0, 1.0 - exp(-7.0 * dt))
	rig.set("_punch", punch)
	fov = lerpf(fov, FOV0 + float(pf[3]) * kk + FOV_V * pow(kk, 1.35) + FOV_BOOST * _boost + maxf(k - 1.0, 0.0) * 10.0, 1.0 - exp(-5.0 * dt))
	# 震动：受击的 trauma + 高速的细颤
	var tr: float = maxf(float(rig.get("_trauma")) - dt * 1.7, 0.0)
	rig.set("_trauma", tr)
	_nt += rd * 30.0
	var fine := 0.07 * pow(kk, 3.0) + 0.13 * _boost + (0.10 if float(s.get("slip")) > 0.5 and v > 8.0 else 0.0)
	# 高速路感（2026-12-17 VS-01 负责人「速度很快时加一点轻微镜头晃动，模拟真实路况」）：按路程取两层噪声 ——
	# 低频的路面起伏（上下 + 一点点俯仰 / 侧倾）+ 高频的胎噪细抖；四成车速起、越快越明显，氮气再加一点，草地 / 土路翻倍多，腾空时没有
	_odo += v * rd
	var road := 0.0 if air else pow(smoothstep(0.40, 1.05, kk), 1.4) * (1.0 + 0.45 * _boost) * (1.0 + 1.5 * clampf(float(s.get("off")), 0.0, 1.0))
	var bump := Vector3.ZERO
	if road > 0.001:
		var lo := _noise.get_noise_2d(_odo * 0.11, 53.0)
		var hi := _noise.get_noise_2d(_odo * 0.47, 91.0)
		bump = Vector3(_noise.get_noise_2d(_odo * 0.15, 131.0) * 0.0055, (lo * 0.75 + hi * 0.25) * 0.045, _noise.get_noise_2d(_odo * 0.13, 171.0) * 0.0045) * road
	# 推头：往下一沉再弹回（欠阻尼弹簧）
	_jolt_v += (-_jolt * 120.0 - _jolt_v * 13.0) * minf(rd, 0.033)
	_jolt += _jolt_v * minf(rd, 0.033)
	var sh := tr * tr * 1.5 + fine * fine * 2.2
	var n := Vector3(_noise.get_noise_2d(_nt, 0.0), _noise.get_noise_2d(0.0, _nt), _noise.get_noise_2d(_nt, _nt)) * sh
	var xf := Transform3D(Basis.IDENTITY, eye).looking_at(look, Vector3.UP)
	var fv := clampf(fov + punch, 40.0, 116.0)
	blend = minf(blend + rd / 0.55, 1.0)
	if blend < 1.0:
		var e := blend * blend * (3.0 - 2.0 * blend)
		xf = _from.interpolate_with(xf, e)
		fv = lerpf(_from_fov, fv, e)
	rig.global_transform = xf
	rig.cam.rotation = Vector3(n.x * 0.045 + bump.x + _jolt * 0.06, n.y * 0.045, n.z * 0.05 + _roll + bump.z)
	rig.cam.position = Vector3(n.y, n.x, 0.0) * 0.05 + Vector3(0.0, bump.y, 0.0)
	rig.cam.fov = fv
	# 后期：径向拖影 + 速度线 + drive（通用件；拖影从五成车速就起来、到顶速接近满，氮气再往上顶）
	fx.call("post", rig, rd, kk, _boost)
	_write_rig()


## 氮气点火：推头（lv 0 = 蓝氮，1~3 = 黄氮档）。镜头被甩后、视野一顿、往下一沉再弹回；档越高越猛
func kick(lv: int) -> void:
	var k: float = [0.5, 1.0, 1.45, 1.9][clampi(lv, 0, 3)]
	fx.call("kick", k)
	_jolt_v -= 0.55 * k


## 循环世界 / 列车：整个挪了一截
func shift(off: Vector3) -> void:
	_y += off.y
	_from.origin += off
