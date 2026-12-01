extends RefCounted
## 程序合成的占位音效：启动时用噪声/正弦即时合成，不依赖任何外部素材（无版权问题）。
## swing 挥砍  swing_heavy 重挥  hit 命中  hit_heavy 重击命中  block 格挡  clash 弹反对刃  execute 处决
## slam 下砸落地  thud 落地闷响  chip 碎块落地
## dodge 闪避  warp 瞬移斩  perfect 完美闪避  shatter 死亡碎裂  ascend 境界突破
## 2026-11-20：用户要求用生成服务给全游戏配音效。生成的文件（image-gen MCP 的 elevenlabs-sound，assets/audio/sfx/*.mp3，
## 提示词和来历见 _tasks/audio_gen/prompts.md）盖在上面这些占位合成音上：同名的换成生成的，调用点一处都不用改；
## 另外多出 levelup 升级 / realm_up 突破 / skill_sword 剑诀 / sword_array 飞剑阵 / ult 大招 / thunder 落雷 / pickup 拾取 /
## ui_click 按钮 / portal 传送 / heal 回血 / chest 开箱 / horn 号角 / boss_roar 首领 / defeat 陨落（这些由 audio_director.gd 看着游戏状态放）。
## 文件缺了（或命令行带 --no-gen-sfx）就退回占位合成音。GAIN 是每个文件的音量校正：生成的普遍比占位音响，
## 按 `-- --audio-test` 量出来的峰值对齐（同名的对齐到原来的占位音，新名字对齐到 -3 dB 上下）。
## 故意不写 class_name：用 preload 引用。

const RATE := 22050
const GEN_DIR := "res://assets/audio/sfx/"
const GEN := ["swing", "swing_heavy", "hit", "hit_heavy", "slam", "thud", "chip", "block", "clash", "execute", "dodge", "warp", "perfect",
		"shatter", "ascend", "levelup", "realm_up", "skill_sword", "sword_array", "ult", "thunder", "pickup", "ui_click", "portal", "heal",
		"chest", "horn", "boss_roar", "defeat",
		# 2026-11-25 TSB 式重做：拳脚 / 剑 / 冰三位英雄各自的声音（提示词见 _tasks/audio_gen/prompts.md）
		"punch", "punch_heavy", "whoosh_fist", "fist_charge", "fist_boom", "quake", "rock_break", "guard_break", "awaken", "ult_ready",
		"blade_draw", "blade_cut", "sheath", "cut_burst", "ice_form", "ice_shatter", "frost_wave", "ice_spike"]
## 每个生成文件的音量校正（分贝）。量法：`-- --audio-test` 把每个文件整段解出来，取「最响的 50 毫秒」的均方根，
## 同名的对齐到原来的占位合成音（各调用点的音量是照占位音调的），新名字对齐到占位音的中位数（-12 dB）；往上加的几条按不削顶收了一点。
const GAIN := {"swing_heavy": -8.5, "hit": -6.0, "hit_heavy": -3.5, "slam": -5.0, "thud": 9.0, "chip": 5.0, "block": -3.0, "execute": -5.5,
		"dodge": -5.5, "warp": 5.0, "perfect": 6.0, "shatter": 3.5, "ascend": 2.0, "realm_up": -5.0, "skill_sword": -8.5, "ult": -4.5,
		"thunder": -7.0, "pickup": 7.0, "ui_click": 6.0, "portal": -4.0, "heal": 1.5, "chest": 4.5, "horn": -7.0, "boss_roar": -6.0, "defeat": -6.0,
		"punch": -5.0, "punch_heavy": -4.0, "whoosh_fist": -6.0, "fist_charge": -6.0, "fist_boom": -4.0, "quake": -5.0, "rock_break": -6.0,
		"guard_break": -5.0, "awaken": -5.0, "ult_ready": -6.0, "blade_draw": -6.0, "blade_cut": -6.0, "sheath": -4.0, "cut_burst": -5.0,
		"ice_form": -5.0, "ice_shatter": -5.0, "frost_wave": -6.0, "ice_spike": -5.0}

static var root: Node
static var _bank: Dictionary = {}
static var _pool: Array[AudioStreamPlayer] = []
static var _next := 0
static var plays := 0          # 一共放了多少次（探针看）
static var counts := {}        # 每个名字放了几次（探针看）
static var _proc: Dictionary = {}      # 占位合成音（生成的盖上去之前留一份，自检量音量用）
static var _genned: Dictionary = {}    # 名字 → 生成的那份
static var _last: Dictionary = {}      # 名字 → 上次放的时刻（同一个音 30 毫秒内不叠放）


static func play(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	if root == null or not root.is_inside_tree():
		return
	if _bank.is_empty():
		_build()
	if not _bank.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 30:
		return
	_last[name] = now
	counts[name] = int(counts.get(name, 0)) + 1
	if _genned.has(name):
		vol_db += float(GAIN.get(name, 0.0))
	if _pool.is_empty():
		for i in 16:
			var p := AudioStreamPlayer.new()
			root.add_child(p)
			_pool.append(p)
	plays += 1
	var pl := _pool[_next]
	_next = (_next + 1) % _pool.size()
	pl.stream = _bank[name]
	pl.volume_db = vol_db
	pl.pitch_scale = pitch * randf_range(0.95, 1.05)
	pl.play()


static func _build() -> void:
	_bank["swing"] = _wav(_swing(0.2, 0.55, 3))
	_bank["swing_heavy"] = _wav(_swing(0.32, 0.35, 5))
	# 命中 = 闷响 + 刀刃切入的短促撕裂，比挥空的风声"实"得多
	_bank["hit"] = _wav(_mix(_hit(0.24, 160.0, 55.0, 0.8), _slice(0.24, 11), 0.55))
	_bank["hit_heavy"] = _wav(_mix(_hit(0.42, 125.0, 36.0, 1.1), _slice(0.42, 13), 0.5))
	_bank["slam"] = _wav(_mix(_hit(0.7, 95.0, 28.0, 1.6), _rumble(0.7, 17), 0.7))
	_bank["thud"] = _wav(_hit(0.2, 110.0, 45.0, 0.6))
	_bank["chip"] = _wav(_metal(0.09, [2350.0, 3420.0, 4980.0], [60.0, 75.0, 90.0], 0.9))
	_bank["block"] = _wav(_metal(0.26, [640.0, 1050.0, 1690.0, 2450.0], [18.0, 22.0, 28.0, 34.0], 0.6))
	_bank["clash"] = _wav(_metal(0.55, [1320.0, 2210.0, 2970.0, 3830.0, 5120.0], [8.0, 10.0, 13.0, 17.0, 22.0], 1.0))
	var ex := _hit(0.6, 100.0, 32.0, 1.0)
	var ring := _metal(0.6, [880.0, 1460.0, 2330.0], [7.0, 9.0, 12.0], 0.4)
	for i in ex.size():
		ex[i] = ex[i] * 0.85 + ring[i] * 0.4
	_bank["execute"] = _wav(_norm(ex))
	# 闪避 / 瞬移：更短更亮的风声；完美闪避：一声拉长的清鸣 + 低沉风声
	_bank["dodge"] = _wav(_swing(0.15, 0.75, 21))
	_bank["warp"] = _wav(_mix(_swing(0.16, 0.95, 23), _metal(0.16, [3100.0, 4650.0], [30.0, 40.0], 0.2), 0.35))
	_bank["perfect"] = _wav(_mix(_metal(1.1, [1980.0, 2970.0, 3960.0, 5940.0], [3.0, 3.6, 4.4, 6.0], 0.25),
			_swing(1.1, 0.25, 29), 0.6))
	_bank["shatter"] = _wav(_mix(_crumble(0.75, 31), _hit(0.75, 120.0, 40.0, 0.9), 0.45))
	_bank["ascend"] = _wav(_rise(1.6))
	# 2026-11-25 新加的名字没有占位合成音：先指到相近的老音上（生成的文件在下面盖上来；文件缺了也不至于没声）
	for pair: Array in [["punch", "thud"], ["punch_heavy", "slam"], ["whoosh_fist", "swing"], ["fist_charge", "ascend"], ["fist_boom", "slam"],
			["quake", "slam"], ["rock_break", "shatter"], ["guard_break", "shatter"], ["awaken", "ascend"], ["ult_ready", "perfect"],
			["blade_draw", "swing"], ["blade_cut", "hit"], ["sheath", "chip"], ["cut_burst", "shatter"], ["ice_form", "chip"],
			["ice_shatter", "shatter"], ["frost_wave", "swing_heavy"], ["ice_spike", "shatter"]]:
		_bank[pair[0]] = _bank[pair[1]]
	_proc = _bank.duplicate()
	if not OS.get_cmdline_user_args().has("--no-gen-sfx"):
		for name: String in GEN:
			var path := GEN_DIR + name + ".mp3"
			if ResourceLoader.exists(path):
				var st: AudioStream = load(path)
				if st != null:
					_bank[name] = st
					_genned[name] = st
	_build_fj()


## 2026-12-01 法诀斗法的音效（程序合成：_tasks/fajue/audio/make_sfx.py → assets/audio/sfx/fajue/*.wav）。
## 文件缺了就指到相近的老音上。名字 → 缺文件时用哪个老音
const FJ_SFX := {"fj_clash": "clash", "fj_clash_big": "clash", "fj_ice_clash": "ice_shatter", "fj_parry": "perfect",
		"fj_block": "block", "fj_cut": "blade_cut", "fj_warn": "portal"}


static func _build_fj() -> void:
	for name: String in FJ_SFX.keys():
		var path := GEN_DIR + "fajue/" + name + ".wav"
		var st: AudioStream = load(path) if ResourceLoader.exists(path) else null
		_bank[name] = st if st != null else _bank.get(str(FJ_SFX[name]))


## 先把音效库建好（开机 / 自检调；不调也行，第一次 play 时会建）
static func ensure() -> void:
	if _bank.is_empty():
		_build()


## 音效库里所有会被放到的音（网页版开机预先注册采样用，audio_director.gd）
static func all_streams() -> Array:
	ensure()
	return _bank.values()


static func gen_stream(name: String) -> AudioStream:
	ensure()
	return _genned.get(name)


static func proc_stream(name: String) -> AudioStream:
	ensure()
	return _proc.get(name)


static func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


static func _norm(s: PackedFloat32Array, peak := 0.85) -> PackedFloat32Array:
	var m := 1e-6
	for v in s:
		m = maxf(m, absf(v))
	for i in s.size():
		s[i] = s[i] * peak / m
	return s


## 挥砍：带通噪声，截止频率随挥速扫上去再落下，快起慢收
static func _swing(dur: float, bright: float, seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := pow(sin(PI * pow(t, 0.55)), 2.0)
		var c1 := lerpf(0.06, bright, sin(PI * pow(t, 0.7)))
		lp1 += (rng.randf_range(-1.0, 1.0) - lp1) * c1
		lp2 += (lp1 - lp2) * 0.05
		s[i] = (lp1 - lp2) * env
	return _norm(s, 0.7)


## 命中：下滑的低频闷响 + 一小段噪声撕裂
static func _hit(dur: float, f0: float, f1: float, body: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f1, f0, exp(-t * 22.0))
		ph += TAU * f / RATE
		var thump := sin(ph) * exp(-t * (14.0 / body))
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.35
		var crack := lp * exp(-t * 55.0) * 0.9
		var hiss := rng.randf_range(-1.0, 1.0) * exp(-t * 110.0) * 0.35
		s[i] = thump + crack + hiss
	return _norm(s)


## 两段等长叠加（b 截到 a 的长度）
static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, kb: float) -> PackedFloat32Array:
	for i in mini(a.size(), b.size()):
		a[i] += b[i] * kb
	return _norm(a)


## 刀刃切入：高通噪声的极短爆裂，带一点下滑的"嘶"
static func _slice(dur: float, seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp += (x - lp) * 0.25
		s[i] = (x - lp) * (exp(-t * 70.0) + 0.25 * exp(-t * 18.0))
	return _norm(s, 0.8)


## 砸地的低频隆隆 + 碎石沙沙
static func _rumble(dur: float, seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.04
		var grit := rng.randf_range(-1.0, 1.0) * (0.15 + 0.85 * float(rng.randf() < 0.04)) * exp(-t * 9.0)
		s[i] = lp * 4.0 * exp(-t * 5.0) + grit * 0.5
	return _norm(s, 0.8)


## 碎裂：一串密集、逐渐稀疏的细碎"喀啦"（随机时刻的短促高频脉冲）
static func _crumble(dur: float, seed_v: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for k in 70:
		var t0 := pow(rng.randf(), 2.2) * dur * 0.85
		var f := rng.randf_range(1800.0, 5200.0)
		var a := rng.randf_range(0.3, 1.0) * (1.0 - t0 / dur)
		var i0 := int(t0 * RATE)
		for j in int(0.025 * RATE):
			if i0 + j >= n:
				break
			var t := float(j) / RATE
			s[i0 + j] += sin(TAU * f * t) * exp(-t * 260.0) * a + rng.randf_range(-1.0, 1.0) * exp(-t * 600.0) * a * 0.5
	return _norm(s)


## 突破：几条五度/八度叠起来的正弦，音高缓缓上扬，像一声长长的清鸣
static func _rise(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := [0.0, 0.0, 0.0, 0.0]
	var base := [330.0, 495.0, 660.0, 990.0]
	for i in n:
		var t := float(i) / RATE
		var u := t / dur
		var env := minf(t / 0.05, 1.0) * pow(1.0 - u, 1.6)
		var v := 0.0
		for k in 4:
			var f: float = base[k] * (1.0 + 0.5 * smoothstep(0.0, 0.5, u))
			ph[k] += TAU * f / RATE
			v += sin(ph[k]) / (1.0 + k * 0.7)
		s[i] = v * env * (1.0 + 0.15 * sin(TAU * 6.0 * t))
	return _norm(s, 0.7)


## 金属：几条不成谐波的衰减正弦 + 起手的一下"嗒"
static func _metal(dur: float, freqs: Array, decays: Array, click: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			var a := 1.0 / (1.0 + 0.45 * k)
			v += sin(TAU * float(freqs[k]) * t + k * 1.3) * a * exp(-t * float(decays[k]))
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 260.0) * click * 1.6
		v += sin(TAU * 170.0 * t) * exp(-t * 40.0) * 0.5
		s[i] = v
	return _norm(s)
