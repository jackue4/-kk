extends RefCounted
## 载具镜头通用件（车 vh_cam / 飞行器 va_cam 共用）。2026-12-17 负责人：「进入载具镜头要拉远，快速移动要有运动模糊，跟汽车接入一样的系统；
## 往前飞镜头要缓动拉远，速度降低后缓动恢复 —— 这些都要作为载具系统通用的体系模块」。
## 各载具的镜头自己算朝向 / 支点 / 看点（车看车头、飞行器绕机身支点），**距离和后期统一过这里**：
##   · 上车拉远：pull 0 → 1（prof.pull_t 秒，三次缓出），距离从 near 倍滑到 far 倍 —— 一上车镜头先在身后、再往后退开
##   · 速度缓动拉远：zoom 是一根临界阻尼弹簧，追「越快越远」的目标（速度在 out_from~1 之间按 smoothstep，推进再加）；
##     加速时用 w_out 慢慢退开，减速时用 w_in 慢慢收回，两头都是缓入缓出，没有一下跳
##   · 加速蹿出 / 刹车顶近：surge 弹簧（加速度驱动，载具先蹿出去、镜头慢半拍追上）
##   · 运动模糊：blur_strength（径向拖影，两档都有）+ drive（桌面档拖影范围 / 长度、两档往外流的速度丝）+ rush（速度线）
## 参数：一份 prof 字典（PROF_CAR / PROF_AIR），每台载具自己的档案只给基础距离 / 高度。故意不写 class_name。

const PROF_CAR := {
	"far": 1.55, "near": 0.70, "pull_t": 1.25,                 # 上车拉远：正常距离的 near 倍 → far 倍
	"out": 0.14, "out_from": 0.30, "out_boost": 0.30,          # 速度拉远：极速时再远 out 倍；从 out_from 成速度开始；推进再加
	"w_out": 1.5, "w_in": 2.1,                                 # 拉远 / 收回的弹簧频率（越小越缓）
	"surge": [0.042, -1.0, 1.35, 0.15, 46.0, 10.5],            # [加速度系数, 下限, 上限, 推进加, 刚度, 阻尼]
	"blur": [1.6, 0.80, 0.50, 1.25], "drive": [0.35, 0.45], "rush": [0.34, 0.10, 0.75],
}
const PROF_AIR := {
	"far": 1.5, "near": 0.72, "pull_t": 1.5, "near_from_cam": true,      # 从上机前镜头的实际距离开始往后退（步行镜头 8 米，上机后都比它远）
	"out": 0.20, "out_from": 0.15, "out_boost": 0.30,
	"w_out": 1.3, "w_in": 1.9,
	"surge": [0.024, -0.6, 0.9, 0.35, 40.0, 11.0],
	"blur": [1.7, 0.72, 0.50, 1.2], "drive": [0.40, 0.45], "rush": [0.36, 0.12, 0.70],
}

var prof: Dictionary = PROF_CAR
var pfx: ShaderMaterial          # 全屏后期（main._blur_mat）：写 drive
var pull := 0.0                  # 上车拉远 0 → 1
var zoom := 0.0                  # 速度拉远（弹簧）
var zoom_v := 0.0
var surge := 0.0
var surge_v := 0.0
var _rush := 0.0
var _drive := -1.0
var from_d := -1.0               # 上车前镜头离载具多远（prof.near_from_cam 时，拉远从这里起步）
var _near := -1.0


func start(p: Dictionary, mat: ShaderMaterial) -> void:
	prof = p
	pfx = mat
	pull = 0.0
	zoom = 0.0
	zoom_v = 0.0
	surge = 0.0
	surge_v = 0.0
	_rush = 0.0
	_near = -1.0


## 瞬移 / 复位：弹簧归位（拉远进度不动）
func jump() -> void:
	surge = 0.0
	surge_v = 0.0
	zoom_v = 0.0


func stop(rig: CameraRig) -> void:
	if rig != null and is_instance_valid(rig):
		rig.blur_strength = 0.0
	set_drive(0.0)


## 每帧：rd = 不受慢动作影响的帧时；kk = 速度 0~1；boost = 推进 0~1（平滑过的）；acc_f = 往前的加速度（平滑过的）
func tick(rd: float, kk: float, boost: float, acc_f: float) -> void:
	var hh := minf(rd, 0.067)
	var n := clampi(int(ceil(hh / 0.0084)), 1, 8)
	var h := hh / float(n)
	pull = minf(pull + rd / float(prof["pull_t"]), 1.0)
	var zt := smoothstep(float(prof["out_from"]), 1.0, kk) + float(prof["out_boost"]) * boost
	var w := float(prof["w_out"]) if zt > zoom else float(prof["w_in"])
	var sg: Array = prof["surge"]
	var st := clampf(acc_f * float(sg[0]), float(sg[1]), float(sg[2])) + float(sg[3]) * boost
	for i in n:
		zoom_v += (w * w * (zt - zoom) - 2.0 * w * zoom_v) * h
		zoom += zoom_v * h
		surge_v += ((st - surge) * float(sg[4]) - surge_v * float(sg[5])) * h
		surge += surge_v * h


## 推头（2026-12-17 VS-01 负责人「氮气加速的时候有个推头的表现，按氮气档分层」）：给蹿出弹簧一脚速度，
## 载具先猛地窜出去、镜头被甩在后面再追上来。k：蓝氮起火 ~0.5，黄氮一二三档 ~1.0 / 1.45 / 1.9
func kick(k: float) -> void:
	surge_v += 3.6 * k      # 三档峰值大约往后甩 0.6 米、半秒内追回；再大车就小得看不清了


## 上车拉远的倍数（near → far，三次缓出）
func far() -> float:
	var pe := 1.0 - pow(1.0 - pull, 3.0)
	return lerpf(_near if _near > 0.0 else float(prof["near"]), 1.0, pe) * float(prof["far"])


## 镜头距离：基础 × 上车拉远 × 速度拉远 + 蹿出
func dist(base: float) -> float:
	if _near < 0.0 and bool(prof.get("near_from_cam", false)) and from_d > 0.0:
		_near = clampf(from_d / maxf(base * float(prof["far"]), 0.1), 0.6, 1.0)      # 第一帧定下：从原来的距离起步，只往后退
	return base * far() * (1.0 + float(prof["out"]) * zoom) + surge


## 镜头高度：跟着拉远抬一点，俯角大致不变
func high(base: float) -> float:
	return base * lerpf(0.85, 1.0, 1.0 - pow(1.0 - pull, 3.0)) * (1.0 + 0.5 * float(prof["out"]) * zoom)


## 运动模糊 + 速度线（kb = 给模糊用的速度 0~1，各载具自己定怎么算）
func post(rig: CameraRig, rd: float, kb: float, boost: float) -> void:
	var bl: Array = prof["blur"]
	var dr: Array = prof["drive"]
	var ru: Array = prof["rush"]
	rig.impact_k = maxf(rig.impact_k - rd * 5.0, 0.0)
	_rush = lerpf(_rush, float(ru[0]) * boost + float(ru[1]) * maxf(kb - float(ru[2]), 0.0) / maxf(1.0 - float(ru[2]), 0.05), 1.0 - exp(-5.0 * minf(rd, 0.067)))
	rig.rush_k = maxf(rig.rush_k - rd * 2.2, 0.0)
	rig.rush_view = maxf(rig.rush_k, _rush)
	rig.blur_strength = clampf(pow(kb, float(bl[0])) * float(bl[1]) + float(bl[2]) * boost, 0.0, float(bl[3]))
	set_drive(clampf(smoothstep(float(dr[0]), 1.0, kb) + float(dr[1]) * boost, 0.0, 1.3))


## 写进后期材质；变化不到 0.01 不写（材质参数每写一次都要同步到渲染线程）
func set_drive(v: float) -> void:
	if pfx == null or not is_instance_valid(pfx):
		return
	if absf(v - _drive) < 0.01 and not (v == 0.0 and _drive != 0.0):
		return
	_drive = v
	pfx.set_shader_parameter(&"drive", v)
