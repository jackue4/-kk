extends RefCounted
## 适用于 Godot 4.7.2 单线程 Web。客户端持有一个实例，画质档位和具体特效由游戏维护。

const PerfFlags := preload("res://scripts/perf_flags.gd")
# 兼容版与现代版可能共用 PCK 和同样的精简模块，因此只能根据实际构建标识判定。
const COMPAT_BUILDS := [
	"magnolia.1.compat89size", "magnolia.1.compat89balanced", "magnolia.1.compat89slim",
	"magnolia.1.compat89", # 兼顾旧实验包的回退，不推荐用它新发版。
]
const COMPAT_CAP := 30
const COMPAT_THRESHOLD := 26
const WINDOW_US := 6_000_000
const MAX_GAP_US := 500_000
# 网页限 30 / 60 帧改由浏览器的动画帧来数（PF-182、PF-183）。引擎按自己的时钟限帧，和屏幕刷新差一两毫秒就错过一拍：
# 60 Hz 屏限 30 是 50、17 毫秒交替，120 Hz 屏限 60 是 25、8 毫秒交替。平均没变，看着却一顿一顿，稳帧器还会误判成显卡跟不上，
# 把分辨率一路收到底（黑鲨 4S 飞行时，2026-12-28）。动画帧的时间戳就是屏幕节拍，没到点的跳过，不会错。
# next 是下一次该画的时刻，早 4 毫秒以内都算到点；晚了就从这一刻重新数，不追帧。90、144 Hz 这类除不尽的屏幕长短相间，平均仍是上限。
# 只拦引擎主循环（emscripten 里叫 MainLoop_runner），下载校验等别的回调照走。升级引擎后用 window.__pace.hit 核对还拦得到。
const PACE_JS := """(function(gap){var p=window.__pace;if(!p){if(!gap)return;p=window.__pace={gap:0,next:0,hit:0};var raf=window.requestAnimationFrame;
window.requestAnimationFrame=function(f){if(f.name!=='MainLoop_runner')return raf.call(window,f);
return raf.call(window,function step(t){if(p.gap){if(t<p.next-4&&p.next-t<=p.gap){p.hit++;raf.call(window,step);return}
p.next+=p.gap;if(p.next<t+p.gap*.6||p.next>t+p.gap*1.5)p.next=t+p.gap}f(t)})}}p.gap=gap})(%s)"""

var build_id := str(Engine.get_version_info().get("build", ""))
var compat := false
var cap := 0                   # 现在的帧率上限，0 = 不限。网页限 30 / 60 时引擎自己的 max_fps 不是它，要看上限就看这里
var _gap := 0.0
var _rush := false
var _previous_us := -1
var _elapsed_us := 0
var _intervals := 0


func _init() -> void:
	compat = is_compat_build(OS.has_feature("web"), build_id)


static func is_compat_build(web: bool, actual_build: String) -> bool:
	return web and actual_build in COMPAT_BUILDS


func apply_cap(normal_cap: int, backgrounded: bool) -> void:
	# 前台兼容档始终限 30，后台保留游戏更低的省电上限。现代档完全沿用调用方策略。
	var target := normal_cap
	if compat:
		target = mini(COMPAT_CAP, normal_cap) if backgrounded and normal_cap > 0 else COMPAT_CAP
	cap = target
	_apply_pace()
	reset()


## 黑幕盖严的时候放开限帧，建场一步步走得快些。收幕前关掉。
func rush(on: bool) -> void:
	if _rush != on:
		_rush = on
		_apply_pace()


func _apply_pace() -> void:
	var paced := by_browser(cap)
	# 引擎那道往上留一倍兜底，动画帧那道一旦没拦住也不会跑满高刷屏。黑幕盖严时两道都放开，建场的小步不用陪着等
	Engine.max_fps = (0 if _rush else cap * 2) if paced else cap
	var gap := 1000.0 / cap if paced and not _rush else 0.0
	if gap != _gap:
		_gap = gap
		JavaScriptBridge.eval(PACE_JS % gap, true)


## 这个上限是不是由浏览器的动画帧来数。--bs-pace=old 限 60 时退回引擎自己限（对照用）
static func by_browser(fps: int) -> bool:
	if not OS.has_feature("web") or (fps != 30 and fps != 60):
		return false
	var args := OS.get_cmdline_user_args()
	return not PerfFlags.baseline("PF-182", args) and (fps == 30 or not args.has("--bs-pace=old"))


func reset() -> void:
	# 暂停、切换画质、失焦和载入会打断有效窗口，恢复后先记起点。
	_previous_us = -1
	_elapsed_us = 0
	_intervals = 0


func observe(now_us: int, eligible: bool, normal_threshold: int) -> bool:
	# 每帧调用一次。调用方传入能否降档，避免误触发强制档、最低档或预热期间的降级。
	if not eligible:
		reset()
		return false
	var gap := now_us - _previous_us
	if _previous_us < 0 or gap <= 0 or gap > MAX_GAP_US:
		reset()
		_previous_us = now_us
		return false
	_previous_us = now_us
	_elapsed_us += gap
	_intervals += 1
	if _elapsed_us < WINDOW_US:
		return false
	# 用微秒整数交叉相乘，精确等于阈值时保留原档。每个完整窗口最多触发一次。
	var threshold := COMPAT_THRESHOLD if compat else normal_threshold
	var lower := _intervals * 1_000_000 < threshold * _elapsed_us
	_elapsed_us = 0
	_intervals = 0
	return lower
