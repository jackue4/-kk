extends RefCounted
## PF-182：弱显卡手机上，「每帧看一眼、多半没变」的小活隔几帧做一次。攒下的时间一起给，淡入淡出和倒计时的快慢不变。
## 间隔按 60 帧算：隔 2 帧就是每 33 毫秒一次。锁 30 帧时一帧就有 33 毫秒，照样每帧做，不会变成一秒 15 次。
## 其余设备每帧照做。故意不写 class_name。
##   var _beat := Beat.new(2)
##   func _process(dt: float) -> void:
##   	dt = _beat.due(dt)
##   	if dt < 0.0:
##   		return

const MemTier := preload("res://scripts/mem_tier.gd")
const Quality := preload("res://scripts/quality.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

static var _slow := -1
static var _seat := 0

var _every := 2
var _n := 0
var _sum := 0.0


## 这台机器要不要降频。设备信息读完之前先按不降算，读完才定下来
static func slow() -> bool:
	if _slow < 0:
		var args := OS.get_cmdline_user_args()
		if PerfFlags.baseline("PF-182", args) or args.has("--pf182-no-lite"):
			_slow = 0
		elif args.has("--pf182-lite"):
			_slow = 1
		elif not MemTier.decided:
			return false
		else:
			_slow = int(MemTier.low_mem or Quality._weak_phone())
	return _slow == 1


func _init(every := 2) -> void:
	_every = every
	# 各家错开起步，免得都挤在同一帧
	_seat += 1
	_n = _seat % every


## 轮到这一帧就返回攒下的秒数，没轮到返回 -1
func due(dt: float) -> float:
	if not slow():
		return dt
	_sum += dt
	_n += 1
	if _n < _every and _sum < float(_every) * 0.0155:
		return -1.0
	_n = 0
	var all := _sum
	_sum = 0.0
	return all
