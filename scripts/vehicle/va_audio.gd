extends Node
## VA-01 飞行器 · 声音。每架一条自己的动力循环（_tasks/vehicle_air/bake_air_audio.py 合成，assets/audio/vehicle/air_*.wav），
## 按引擎输出变调、按油门变响；加一条风声（越快越响越高）和推进的烧火循环。单次的：推进点火、侧闪、起飞、着陆、撞、擦、失速、破音障。
## 循环一律流式播放（同 vh_audio：网页的采样播放每循环一次复制一份波形）。故意不写 class_name。

const Sfx := preload("res://scripts/sfx.gd")
const DIR := "res://assets/audio/vehicle/"
const OFF := -60.0

var _p := {}
var _lin := {}
var _bank := {}
var _eng: Array = ["rotor", 0.85, 1.35, -9.0]
var _rng := RandomNumberGenerator.new()
var _pitch := 1.0
var _one: AudioStreamPlayer


func _ready() -> void:
	for nm: String in ["eng", "wind", "burn"]:
		_p[nm] = _mk()
		_lin[nm] = 0.0
	(_p["wind"] as AudioStreamPlayer).stream = _ring("air_wind")
	_one = _mk()


func _mk() -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	pl.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	pl.volume_db = OFF
	if AudioServer.get_bus_index("SFX") >= 0:
		pl.bus = "SFX"
	add_child(pl)
	return pl


func _ring(nm: String) -> AudioStream:
	if not _bank.has(nm):
		var path := DIR + nm + ".wav"
		var st: AudioStreamWAV = load(path) if ResourceLoader.exists(path) else null
		if st != null:
			st = st.duplicate() as AudioStreamWAV
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate)
		_bank[nm] = st
	return _bank[nm]


## 换成这一架的动力声
func engine(eng: Array) -> void:
	_eng = eng
	var pl: AudioStreamPlayer = _p["eng"]
	pl.stop()
	pl.stream = _ring("air_" + str(eng[0]))
	_lin["eng"] = 0.0
	var burn: AudioStreamPlayer = _p["burn"]
	if burn.stream == null:
		var st := load("res://assets/audio/sfx/fly_burn_loop.ogg") as AudioStream
		burn.stream = st


func _loop(nm: String, lin: float, pitch: float, dt: float, rate := 10.0) -> void:
	var pl: AudioStreamPlayer = _p[nm]
	if pl.stream == null:
		return
	var v := lerpf(float(_lin[nm]), lin, 1.0 - exp(-rate * dt))
	_lin[nm] = v
	if v < 0.002 and lin <= 0.0:
		if pl.playing:
			pl.stop()
		return
	if not pl.playing:
		pl.play(_rng.randf() * 0.8)
	pl.volume_db = maxf(linear_to_db(maxf(v, 0.0001)), OFF)
	pl.pitch_scale = clampf(pitch, 0.3, 3.0)


func play(nm: String, db := 0.0, pitch := 1.0) -> void:
	if nm.begins_with("air_"):
		var st: AudioStream = load(DIR + nm + ".wav") if ResourceLoader.exists(DIR + nm + ".wav") else null
		if st == null:
			return
		_one.stream = st
		_one.volume_db = db
		_one.pitch_scale = pitch * _rng.randf_range(0.96, 1.04)
		_one.play()
		return
	Sfx.play(nm, db, pitch * _rng.randf_range(0.95, 1.05))


## k = 整体音量
func tick(dt: float, s: RefCounted, on: bool, k := 1.0) -> void:
	var rd := dt / maxf(Engine.time_scale, 0.05)
	var e: float = s.get("e")
	var bk: float = s.get("boost_k")
	var v: float = s.call("speed")
	var t: Dictionary = s.get("t")
	var top := float(t["top"])
	var gas: float = s.get("in_gas")
	var climb: float = absf(float(s.get("in_climb")))
	var w: float = s.get("wing")
	# 悬停机型：引擎声跟「要出多少力」走（上升 / 横移也算）；机翼：跟引擎输出走
	var load_k := clampf(maxf(e, maxf(gas, climb) * (1.0 - w)) + 0.4 * bk, 0.0, 1.3)
	var p := lerpf(float(_eng[1]), float(_eng[2]), clampf(load_k * 0.7 + 0.3 * clampf(v / top, 0.0, 1.3), 0.0, 1.3))
	if bool(s.get("stall")):
		p *= 0.92
	_pitch = lerpf(_pitch, p, 1.0 - exp(-5.0 * rd))
	var loud := db_to_linear(float(_eng[3])) * (0.55 + 0.45 * clampf(load_k, 0.0, 1.0)) * k
	_loop("eng", loud if on else 0.0, _pitch + sin(Time.get_ticks_msec() * 0.004) * 0.006, rd, 6.0)
	var wk := clampf((v - 8.0) / 70.0, 0.0, 1.0)
	_loop("wind", (wk * 0.55 + 0.2 * bk) * k * (1.0 if on else 0.0), 0.7 + 0.6 * wk + 0.1 * bk, rd, 4.0)
	_loop("burn", 0.40 * bk * k if on else 0.0, 0.95 + 0.15 * bk, rd, 12.0 if bk > 0.0 else 5.0)


## 一帧的事件（va_sim.events）
func event(ev: Array, cls: String) -> void:
	match str(ev[0]):
		"boost":
			play("air_burst", -6.0, 1.15 if cls == "rotor" else (0.9 if cls == "jet" else 1.0))
			play("fly_ignite", -9.0)
		"empty":
			play("fly_empty", -10.0)
		"dodge":
			play("whoosh_fist", -7.0, 1.2 if cls == "sword" else 0.95)
		"takeoff", "liftoff":
			play("fly_takeoff", -10.0, 1.1 if cls == "rotor" else 1.0)
		"land":
			var imp := float(ev[1])
			if imp > 3.0:
				play("fly_land_heavy", clampf(-22.0 + imp * 1.2, -20.0, -6.0))
		"crash":
			var imp2 := float(ev[3])
			play("fly_smash" if imp2 > 12.0 else "fly_bump", clampf(-18.0 + imp2 * 0.6, -16.0, -3.0))
		"scrape":
			play("fly_bump", -16.0, 1.4)
		"stall":
			play("fly_brake", -12.0, 0.8)
		"sonic":
			play("fly_sonic", -4.0)


func silence() -> void:
	for nm: String in _p:
		(_p[nm] as AudioStreamPlayer).stop()
		_lin[nm] = 0.0
