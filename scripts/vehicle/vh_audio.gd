extends Node
## VH-01 载具 · 声音：三段转速的引擎循环交叉淡化 + 变调，胎叫、氮气、风声、刮墙几条循环，加点火 / 换挡 / 回火 / 泄压 / 撞击这些单次的。
## 素材 _tasks/vehicle/bake_audio.py 合成（assets/audio/vehicle/）。循环音一律流式播放（网页的采样播放每循环一次复制一份波形，见 sfx_loops.gd）。
## 故意不写 class_name。

const DIR := "res://assets/audio/vehicle/"
## 每辆车：三段循环录在多少转、怠速、红线、音量
const ENG := {"meteor": [[1800.0, 4600.0, 8400.0], 1150.0, 9600.0, 0.95], "wolf": [[1100.0, 2900.0, 5200.0], 720.0, 6200.0, 1.15],
	"cat": [[1700.0, 4200.0, 7200.0], 1100.0, 8200.0, 0.85], "wild": [[900.0, 2200.0, 3900.0], 650.0, 4700.0, 1.10],
	# 2026-12-17 VS-01 新四台先借现成的三段引擎录音（第 5 项 = 借谁的 eng_<车>_*，录音转速照抄那台），只换怠速 / 红线 / 音量：
	#   扭扭 / 先行者借喵喵的小四缸（扭扭转得更高更尖），观光车借流星的，南瓜车借狂野的六缸
	"twist": [[1700.0, 4200.0, 7200.0], 1300.0, 9000.0, 0.78, "cat"], "pioneer": [[1700.0, 4200.0, 7200.0], 950.0, 7600.0, 0.85, "cat"],
	"duck": [[1800.0, 4600.0, 8400.0], 1000.0, 8600.0, 0.90, "meteor"], "pump": [[900.0, 2200.0, 3900.0], 600.0, 4400.0, 1.05, "wild"]}
const PART := ["low", "mid", "high"]
const ONCE := ["start", "shift", "pop", "burst", "nitro_on", "blowoff", "crash", "bump", "tier", "horn"]
const OFF := -60.0

var _p := {}                   # 循环：名字 → 播放器
var _lin := {}                 # 现在多响（线性）
var _one: Array[AudioStreamPlayer] = []
var _bank := {}
var _next := 0
var _load := 0.0               # 油门给了几成（平滑）：声音的亮度 / 大小
var _rpm := 900.0
var _e: Array = ENG["meteor"]
var _gas_was := 0.0
var _pop_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for nm: String in ["skid", "nitro", "wind", "scrape"]:
		_p[nm] = _mk(_ring(nm))
		_lin[nm] = 0.0
	for q: String in PART:
		_p["eng_" + q] = _mk(null)
		_lin["eng_" + q] = 0.0
	engine("meteor")
	for i in 6:
		_one.append(_mk(null))
	for nm: String in ONCE:      # 单次的也先读进来，第一次响的时候不现读盘
		_wav(nm)


## 首尾相接的循环
func _ring(nm: String) -> AudioStreamWAV:
	var key := "~" + nm
	if not _bank.has(key):
		var st := _wav(nm)
		if st != null:
			st = st.duplicate() as AudioStreamWAV
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate)
		_bank[key] = st
	return _bank[key]


## 换成这辆车的引擎
func engine(id: String) -> void:
	_e = ENG.get(id, ENG["meteor"])
	var src := str(_e[4]) if _e.size() > 4 else id
	for q: String in PART:
		var pl: AudioStreamPlayer = _p["eng_" + q]
		pl.stop()
		pl.stream = _ring("eng_%s_%s" % [src, q])
		_lin["eng_" + q] = 0.0


func _mk(st: AudioStream) -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	pl.stream = st
	pl.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	pl.volume_db = OFF
	if AudioServer.get_bus_index("SFX") >= 0:
		pl.bus = "SFX"
	add_child(pl)
	return pl


func _wav(nm: String) -> AudioStreamWAV:
	if not _bank.has(nm):
		var path := DIR + nm + ".wav"
		_bank[nm] = load(path) if ResourceLoader.exists(path) else null
	return _bank[nm]


func play(nm: String, db := 0.0, pitch := 1.0) -> void:
	var st := _wav(nm)
	if st == null or not is_inside_tree():
		return
	var pl := _one[_next]
	_next = (_next + 1) % _one.size()
	pl.stream = st
	pl.volume_db = db
	pl.pitch_scale = pitch * _rng.randf_range(0.96, 1.04)
	pl.play()


func _loop(nm: String, lin: float, pitch: float, dt: float, rate := 12.0) -> void:
	if not _p.has(nm):
		return
	var pl: AudioStreamPlayer = _p[nm]
	var v := lerpf(float(_lin[nm]), lin, 1.0 - exp(-rate * dt))
	_lin[nm] = v
	if v < 0.002 and lin <= 0.0:
		if pl.playing:
			pl.stop()
		return
	if not pl.playing:
		pl.play(_rng.randf() * 0.5)
	pl.volume_db = maxf(linear_to_db(maxf(v, 0.0001)), OFF)
	pl.pitch_scale = clampf(pitch, 0.2, 3.5)


## k = 整体音量（离开了车、远了就小）
func tick(dt: float, s: RefCounted, on: bool, k := 1.0) -> void:
	var rd := dt / maxf(Engine.time_scale, 0.05)
	var gas: float = maxf(float(s.get("in_gas")), float(s.call("boost_k"))) if on else 0.0
	_load = lerpf(_load, gas, 1.0 - exp(-11.0 * rd))
	var base: Array = _e[0]
	var red := float(_e[2])
	var rpm := lerpf(float(_e[1]), red, clampf(float(s.get("rpm")), 0.0, 1.0))
	if float(s.call("boost_k")) > 0.0:
		rpm = minf(rpm * 1.05 + red * 0.03, red * 1.07)
	_rpm = lerpf(_rpm, rpm, 1.0 - exp(-20.0 * rd))
	var r := _rpm + sin(Time.get_ticks_msec() * 0.021) * 22.0
	# 三段交叉淡化：按转速的对数插
	var b0 := float(base[0])
	var b1 := float(base[1])
	var x := log(r / b0) / log(b1 / b0) if r < b1 else 1.0 + log(r / b1) / log(float(base[2]) / b1)
	var loud := (0.26 + 0.34 * _load) * k * (1.0 if on else 0.0) * float(_e[3])
	var w := [clampf(1.0 - x, 0.0, 1.0), clampf(1.0 - absf(x - 1.0), 0.0, 1.0), clampf(x - 1.0, 0.0, 1.0)]
	var g := [0.62, 0.66, 0.40]
	for i in 3:
		_loop("eng_" + str(PART[i]), sqrt(float(w[i])) * loud * float(g[i]), r / float(base[i]), rd, 22.0)
	var v: float = s.call("speed")
	var grounded: bool = s.get("grounded")
	var slip: float = s.get("slip") if grounded else 0.0
	var sk := clampf((slip - 0.3) * 1.5, 0.0, 1.0) * clampf(v / 14.0, 0.0, 1.0)
	_loop("skid", sk * 0.30 * k, 0.82 + 0.16 * slip + clampf(v / 60.0, 0.0, 1.0) * 0.14, rd, 14.0 if sk > 0.1 else 9.0)
	var b := 0.0
	if on:
		b = 1.0 if float(s.get("boost_t")) > 0.0 else (0.75 if bool(s.get("boosting")) else 0.0)
	_loop("nitro", b * 0.42 * k, 0.95 + 0.12 * b, rd, 14.0 if b > 0.0 else 7.0)
	_loop("wind", clampf((v - 18.0) / 60.0, 0.0, 1.0) * 0.40 * k * (1.0 if on else 0.0), 0.75 + v * 0.008, rd, 5.0)
	_loop("scrape", (0.34 if float(s.get("contact")) > 0.0 and v > 5.0 else 0.0) * k, 0.8 + v * 0.008, rd, 18.0)
	# 高转速松油：泄压 + 噼啪两声回火
	_pop_t -= rd
	if on and _gas_was > 0.6 and gas < 0.2 and float(s.get("rpm")) > 0.55:
		play("blowoff", -15.0)
		_pop_t = 0.16
	if _pop_t > -0.5 and _pop_t <= 0.0:
		_pop_t = -1.0
		play("pop", -13.0, 1.1)
	_gas_was = gas


func silence() -> void:
	for nm: String in _p:
		(_p[nm] as AudioStreamPlayer).stop()
		_lin[nm] = 0.0
