extends SceneTree
## 分别在原版、桌面单条、禁用生成音进程中核对真实资源。
## 先取界面用的原声和拳声，再显式预热，防止测试自己先把整套音效装好。
const Sfx := preload("res://scripts/sfx.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var original := args.has("--pf112-original")
	var synth := args.has("--no-gen-sfx")
	var all_lazy := args.has("--pf112-all-lazy")
	var ok := not OS.has_feature("web") and Sfx._bank.is_empty()
	var start := Time.get_ticks_usec()
	var ui := Sfx.gen_stream("ui_click")
	var first_us := Time.get_ticks_usec() - start
	var first := Sfx._bank.size()
	ok = ok and Sfx.has("whoosh_fist") and Sfx.has("fj_cut")
	var punch: AudioStream = Sfx._bank.get("whoosh_fist")
	var spell: AudioStream = Sfx._bank.get("fj_cut")
	var partial := Sfx._bank.size()
	var full := Sfx.GEN.size() + Sfx.FJ_SFX.size()
	if synth:
		# 禁用生成音时仍保留拳声的旧占位和真实法诀文件，不自动装入生成的 MP3。
		ok = ok and ui == null and punch != null and punch == Sfx.proc_stream("whoosh_fist")
		ok = ok and Sfx.gen_stream("whoosh_fist") == null and Sfx._genned.is_empty()
	else:
		ok = ok and ui != null and ui.resource_path == Sfx.GEN_DIR + "ui_click.mp3"
		ok = ok and first == (full if original else 1) and partial == (full if original else 3)
		ok = ok and punch != null and punch == Sfx.gen_stream("whoosh_fist")
		# 名单外的循环音仍由原来的按名读取器装载，显式补库时不能丢失或混入采样预加载列表。
		ok = ok and Sfx.has("amb_hub_day") and Sfx._lazy.has("amb_hub_day")
	if all_lazy and not synth:
		# 额外进程覆盖先逐个请求完整名单的情况，默认模式只访问三项即转到显式补库。
		for key: String in Sfx.GEN + Sfx.FJ_SFX.keys():
			if not Sfx.has(key):
				ok = false
	var extra: AudioStream = Sfx._bank.get("amb_hub_day")
	start = Time.get_ticks_usec()
	Sfx.ensure()
	var ensure_us := Time.get_ticks_usec() - start
	ok = ok and Sfx._bank.get("whoosh_fist") == punch and Sfx._bank.get("fj_cut") == spell
	var streams := Sfx.all_streams()
	ok = ok and streams == Sfx.startup_streams()
	if not synth:
		ok = ok and extra != null and Sfx._bank.get("amb_hub_day") == extra and not streams.has(extra)
		ok = ok and Sfx._bank.size() == full + 1 and streams.size() == full
		for key: String in Sfx.GEN:
			var stream := Sfx.gen_stream(key)
			if stream == null or stream.resource_path != Sfx.GEN_DIR + key + ".mp3" or Sfx._bank.get(key) != stream or Sfx._lazy.has(key):
				printerr("PF112 AUDIO GEN ", key)
				ok = false
	for key: String in Sfx.FJ_SFX:
		var clip: AudioStream = Sfx._bank.get(key)
		if clip == null or clip.resource_path != Sfx.GEN_DIR + "fajue/" + key + ".wav":
			printerr("PF112 AUDIO FJ ", key)
			ok = false
	print("PF112 AUDIO original=", original, " synth=", synth, " all_lazy=", all_lazy,
		" first_us=", first_us, " first=", first, " partial=", partial, " ensure_us=", ensure_us,
		" streams=", streams.size(), " bank=", Sfx._bank.size(), " ok=", ok)
	quit(0 if ok else 1)
