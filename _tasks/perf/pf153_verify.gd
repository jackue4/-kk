extends SceneTree
## PF-153：仅用 --headless --script res://_tasks/perf/pf153_verify.gd 独立回放。
## 使用内存夹具提供网页观测，不存盘、不伪造真实设备的帧时与峰值。旧版同脚本加 -- --pf153-before。

const Quality := preload("res://scripts/quality.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const Hall := preload("res://scripts/test_hall.gd")

# 观测值、是否移动、是否低内存。显式给出期望，避免拿正式判定结果当测试答案。
const CASES := [
	["桌面 UA iPad", {"ua":"Macintosh", "platform":"MacIntel", "touch":5, "gpu":"Apple GPU", "cores":4}, true, false],
	["Mac 单触点", {"ua":"Macintosh", "platform":"MacIntel", "touch":1, "mem":4}, false, false],
	["Windows 多触点", {"ua":"Windows", "platform":"Win32", "touch":10, "gpu":"Software", "mem":4}, false, false],
	["iPhone 14 Pro 横屏", {"ua":"iPhone", "sw":852, "sh":393, "gpu":"Apple GPU"}, true, true],
	["iPhone 402", {"ua":"iPhone", "sw":402, "sh":874, "cores":4}, true, false],
	["鸿蒙", {"ua":"OpenHarmony", "gpu":"Maleoon 910", "mem":8, "cores":8}, true, false],
	["鸿蒙小内存", {"ua":"HarmonyOS", "gpu":"Maleoon 910", "mem":4, "cores":8}, true, true],
	["仅有显卡名", {"gpu":"Maleoon 910"}, false, false],
	["安卓 618", {"ua":"Android", "gpu":"Adreno (TM) 618", "mem":8}, true, true],
	["安卓 629", {"ua":"Android", "gpu":"Adreno 629"}, true, true],
	["安卓 630", {"ua":"Android", "gpu":"Adreno 630"}, true, false],
	["安卓 650", {"ua":"Android", "gpu":"Adreno (TM) 650", "mem":8, "cores":8}, true, false],
	["安卓 719", {"ua":"Android", "gpu":"Adreno 719"}, true, true],
	["安卓 720", {"ua":"Android", "gpu":"Adreno 720"}, true, false],
	["安卓未知四核", {"ua":"Android", "gpu":"", "cores":4}, true, true],
	["移动未知", {"ua":"Mobile", "gpu":"WebGL Renderer"}, true, false],
	["未知设备", {}, false, false],
]

var before := OS.get_cmdline_user_args().has("--pf153-before")
var checks := 0
var failures := 0


class Trial extends Node:
	var sun: DirectionalLight3D


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PF153 " + label)


func _device(row: Array) -> void:
	var label := str(row[0])
	var observation: Dictionary = row[1]
	var actual := MemTier.classify(observation)
	_check(label + " 移动识别", actual.mobile == row[2])
	_check(label + " 内存识别", actual.low == row[3])
	# 用同一份观测喂给启动时的自动画质。无窗口进程没有 web_ios 等标记，正好覆盖宿主遗漏的情况。
	MemTier.info = observation
	MemTier.decided = true
	MemTier.low_mem = bool(actual.low)
	var target := Quality.auto_target()
	var expected := "low" if row[3] else ("mid" if row[2] and not before else "high")
	_check(label + " 自动档", target == expected)
	print("PF153 DEVICE ", label, " auto=", target, " ", " | ".join(actual.why as PackedStringArray))


func _round(selection: String, low: bool) -> void:
	# 模拟载入相同选档的两次建场。只替换启动读数和配置缓存，避免写入本机 quality.cfg。
	var title := "%s low_mem=%s" % [selection, low]
	MemTier.info = {"ua":"Macintosh", "platform":"MacIntel", "touch":5}
	MemTier.low_mem = low
	MemTier.decided = true
	var expected := selection
	if selection == "auto":
		expected = "low" if low else ("high" if before else "mid")
	for visit in 2:
		Quality._id = selection
		Quality._preset = Quality.PRESETS.get(Quality.effective(), {})
		var limits := Quality.dk_limits(2, 780.0)
		var compact := expected == "low"
		_check(title + " 选择与上限", Quality.current() == selection and Quality.effective() == expected)
		_check(title + " 手选保护", Quality.dynamic_allowed() == (selection in ["", "auto"]))
		_check(title + " 破坏档", bool(limits.compact) == compact and int(limits.chips) == (48 if compact else 500)
				and int(limits.dust) == (130 if compact else 256) and float(limits.mirror) == (500.0 if compact else 780.0))
		_check(title + " 保护优先", MemTier.glow_off() == low and MemTier.dpr_cap_default() == (1.5 if low else 2.0)
				and Quality._shadow_atlas(root, 2048) == (1024 if low else 2048))
		# 取正式试剑台工厂，避免拿单级联的候选距离代替当前默认。
		var level := Trial.new()
		level.sun = Hall.make_sun()
		level.add_child(level.sun)
		root.add_child(level)
		if not selection.is_empty():
			Quality._set_shadow(root, level, int(Quality.value("shadow", 0)))
		_check(title + " 试剑台距离", is_equal_approx(level.sun.directional_shadow_max_distance, 220.0))
		if visit == 0:
			print("PF153 ROUND ", title, " effective=", Quality.effective(), " compact=", compact,
					" chips=", limits.chips, " shadow_m=", level.sun.directional_shadow_max_distance)
		level.free()


func _run() -> void:
	# 用现有触屏参数排除原生 PC 专属极高档，保留网页桌面回退值。
	Quality._args = PackedStringArray(["--touch"])
	Quality.baseline = false
	Quality._items.clear()
	MemTier._args = PackedStringArray()
	MemTier.baseline = false
	for row: Array in CASES:
		_device(row)
	for low in [false, true]:
		for selection: String in ["", "auto", "low", "mid", "high"]:
			_round(selection, low)
	print("PF153 RESULT before=%s devices=%d checks=%d failures=%d" % [before, CASES.size(), checks, failures])
	quit(0 if failures == 0 else 1)
