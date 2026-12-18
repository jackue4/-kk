extends SceneTree
## 量全部音频的响度（最响 50 毫秒的均方根 / 整段均方根，分贝），写成 JSON。换音效文件前后各跑一次，拿来校 sfx.gd 的 GAIN：
##   godot --headless --path . -s res://_tasks/audio_gen/measure.gd -- <输出.json>
## proc/<名> 是程序合成的占位音：各调用点的音量当初是照它调的，同名文件都对齐到它。


func _init() -> void:
	var out := {}
	for d: String in ["res://assets/audio/sfx", "res://assets/audio/sfx/fajue", "res://assets/audio/inherit", "res://assets/audio/bgm", "res://assets/inherit/yinhun_ling"]:
		for f: String in DirAccess.get_files_at(d):
			if f.get_extension() in ["mp3", "ogg", "wav"]:
				var st: AudioStream = load(d + "/" + f)
				if st != null:
					out[(d + "/" + f).trim_prefix("res://assets/")] = _measure(st)
	var sfx: GDScript = load("res://scripts/sfx.gd")
	sfx.call("ensure")
	var proc: Dictionary = sfx.get("_proc")
	for k: String in proc.keys():
		out["proc/" + k] = _measure(proc[k])
	var a := OS.get_cmdline_user_args()
	var fa := FileAccess.open(a[0], FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "\t"))
	fa.close()
	print("[measure] %d 条" % out.size())
	quit()


func _measure(st: AudioStream) -> Array:
	var pb: AudioStreamPlayback = st.instantiate_playback()
	pb.start(0.0)
	var rate := AudioServer.get_mix_rate()
	var total := int(minf(st.get_length(), 30.0) * rate)
	var win := int(rate * 0.05)
	var acc := 0.0
	var all := 0.0
	var n := 0
	var done := 0
	var best := 0.0
	while done < total:
		var c: PackedVector2Array = pb.mix_audio(1.0, mini(4096, total - done))
		if c.is_empty():
			break
		done += c.size()
		for v: Vector2 in c:
			var e := v.length_squared() * 0.5
			acc += e
			all += e
			n += 1
			if n >= win:
				best = maxf(best, acc / float(n))
				acc = 0.0
				n = 0
	return [snappedf(linear_to_db(maxf(sqrt(best), 1e-9)), 0.1), snappedf(linear_to_db(maxf(sqrt(all / maxf(float(done), 1.0)), 1e-9)), 0.1), snappedf(st.get_length(), 0.01)]
