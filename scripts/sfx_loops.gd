extends Node
## 循环音的播放器（2026-12-15，Sfx.loop() 用，别处不直接碰）。
## 「叫着就响、不叫就停」：调用方每帧叫一次 hold()，超过 HOLD_MS 没人叫就淡出、停掉、放回去。关卡拆了、人死了、界面关了都不会有声音赖着不走。
## 一律走流式播放：网页版的采样播放每循环一次都要复制一份波形（见 audio_director.gd 里背景音乐那段）。
## 故意不写 class_name。

const HOLD_MS := 320
const SILENT := -60.0

var _on := {}       # key → {name, pl, db, pitch, fade, seen, lin}


func _init() -> void:
	name = "SfxLoops"
	process_mode = Node.PROCESS_MODE_ALWAYS


## 返回 true = 这一下是新起的
func hold(key: String, snd: String, st: AudioStream, db: float, pitch: float, fade: float) -> bool:
	var e: Dictionary = _on.get(key, {})
	if not e.is_empty() and str(e["name"]) != snd:
		# 同一路换了一条：旧的改个名字自己淡出去
		_on["%s~%d" % [key, Time.get_ticks_usec()]] = e
		e["seen"] = 0
		e = {}
	var fresh := e.is_empty()
	if fresh:
		var pl := AudioStreamPlayer.new()
		pl.stream = st
		pl.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		pl.volume_db = SILENT
		add_child(pl)
		pl.play(randf() * st.get_length() * 0.5 if st.get_length() > 4.5 else 0.0)
		e = {"name": snd, "pl": pl, "lin": 0.0}
		_on[key] = e
	e["db"] = db
	e["pitch"] = pitch
	e["fade"] = maxf(fade, 0.02)
	e["seen"] = Time.get_ticks_msec()
	return fresh


func active() -> Array:
	return _on.values().map(func(e: Dictionary) -> String: return str(e["name"]))


func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, 0.01), 0.1)      # 顿帧 / 慢动作不拖慢淡入淡出
	var now := Time.get_ticks_msec()
	for key: String in _on.keys():
		var e: Dictionary = _on[key]
		var pl: AudioStreamPlayer = e["pl"]
		var held := now - int(e["seen"]) < HOLD_MS
		var want := db_to_linear(float(e["db"])) if held else 0.0
		var step := dt / float(e["fade"]) * maxf(db_to_linear(float(e["db"])), 0.001)
		e["lin"] = move_toward(float(e["lin"]), want, step)
		if not held and float(e["lin"]) <= 0.0001:
			pl.stop()
			pl.queue_free()
			_on.erase(key)
			continue
		pl.volume_db = maxf(linear_to_db(maxf(float(e["lin"]), 0.00001)), SILENT)
		pl.pitch_scale = clampf(lerpf(pl.pitch_scale, float(e["pitch"]), minf(dt * 8.0, 1.0)), 0.1, 4.0)
