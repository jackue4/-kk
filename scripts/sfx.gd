extends RefCounted
## AU-26：正式资源由 _tasks/audio26/ 离线制作。文件缺失时才用下面的占位声音。
## swing 挥砍  swing_heavy 重挥  hit 命中  hit_heavy 重击命中  block 格挡  clash 弹反对刃  execute 处决
## slam 下砸落地  thud 落地闷响  chip 碎块落地
## dodge 闪避  warp 瞬移斩  perfect 完美闪避  shatter 死亡碎裂  ascend 境界突破
## AU-26 正式素材由 _tasks/audio26/ 离线合成，detail.cjs 按实机录音重做高频反馈。
## 另外多出 levelup 升级 / realm_up 突破 / skill_sword 剑诀 / sword_array 飞剑阵 / ult 大招 / thunder 落雷 / pickup 拾取 /
## ui_click 按钮 / portal 传送 / heal 回血 / chest 开箱 / horn 号角 / boss_roar 首领 / defeat 陨落（这些由 audio_director.gd 看着游戏状态放）。
## 文件缺了（或命令行带 --no-gen-sfx）就退回占位合成音。GAIN 是每个文件的音量校正：生成的普遍比占位音响，
## 按 `-- --audio-test` 量出来的峰值对齐（同名的对齐到原来的占位音，新名字对齐到 -3 dB 上下）。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const RATE := 22050
const GEN_DIR := "res://assets/audio/sfx/"
const GEN := ["swing", "swing_heavy", "hit", "hit_heavy", "slam", "thud", "chip", "block", "clash", "execute", "dodge", "warp", "perfect",
		"shatter", "ascend", "levelup", "realm_up", "skill_sword", "sword_array", "ult", "thunder", "pickup", "ui_click", "portal", "heal",
		"chest", "horn", "boss_roar", "defeat",
		# 2026-11-25 TSB 式重做：拳脚 / 剑 / 冰三位英雄各自的声音（提示词见 _tasks/audio_gen/prompts.md）
		"punch", "punch_heavy", "whoosh_fist", "fist_charge", "fist_boom", "quake", "rock_break", "guard_break", "awaken", "ult_ready",
		"blade_draw", "blade_cut", "sheath", "cut_burst", "ice_form", "ice_shatter", "frost_wave", "ice_spike",
		# 2026-12-15 新增里响得最勤、又短的：跟着开机预载。其余新增（Boss / 传承 / 怪 / 环境……）第一次放到才载入，见 _fetch()
		"ui_confirm", "ui_back", "ui_deny", "ui_tab", "ui_page_open", "ui_page_close", "ui_popup", "ui_toast", "ui_count", "ui_buy", "ui_equip",
		"ui_unequip", "hit_crit", "hurt", "kill", "xp_absorb", "shield_up", "skill_ready", "lock_on", "jump", "step_hard", "step_hard_02",
		"step_hard_03", "swing_02", "swing_03", "hit_02", "hit_03", "punch_02", "punch_03", "sword_qi", "sword_sea_fire", "sword_sea_stick",
		"mag_cast", "mag_hit", "mag_burst", "fist_beam", "fist_rush", "fist_clap", "loot_drop", "loot_common", "loot_rare", "brk_concrete_s",
		"brk_glass", "brk_prop"]
## 同名变体：响得密的几条随机挑一条放，不连着放同一条
const VARIANTS := {"swing": ["swing", "swing_02", "swing_03"], "hit": ["hit", "hit_02", "hit_03"], "punch": ["punch", "punch_02", "punch_03"],
		"step_hard": ["step_hard", "step_hard_02", "step_hard_03"]}
const VOICES := 20
const Loops := preload("res://scripts/sfx_loops.gd")
## AU-26 重拳和爆破、落剑和砸地会同帧叠加，增益按实机混音预留余量。
## 每个生成文件的音量校正（分贝）。量法：`-- --audio-test` 把每个文件整段解出来，取「最响的 50 毫秒」的均方根，
## 同名的对齐到原来的占位合成音（各调用点的音量是照占位音调的），新名字对齐到占位音的中位数（-12 dB）；往上加的几条按不削顶收了一点。
const GAIN := {"ascend": 2.0, "awaken": 1.0, "blade_cut": -2.5, "blade_draw": -2.5, "block": -1.5, "chip": -5.5, "cut_burst": -1.0,
		"dodge": -1.0, "execute": 1.5, "fist_boom": -1.0, "fist_charge": -2.5, "fj_block": 1.0, "fj_clash": 1.5, "fj_ice_clash": -3.0,
		"fj_parry": 2.5, "fj_warn": 2.5, "frost_wave": -2.5, "hit_heavy": -1.0, "ice_form": -2.5, "ice_shatter": -2.5, "ice_spike": -2.5,
		"levelup": 1.0, "perfect": -1.5, "pickup": -2.5, "punch": -1.0, "punch_heavy": -1.0, "quake": 1.0, "realm_up": 1.0, "rock_break": -1.5,
		"shatter": -2.5, "sheath": -2.5, "slam": -0.5, "swing": 0.0, "ui_click": -4.5, "ult_ready": -2.0, "warp": 1.5, "whoosh_fist": -2.5}

# PF-85：只改网页音频常驻策略，保留常用短音的预注册以保护大厅操作和基础打击反馈。
# PF-102b（2026-12-11 华为实测）：起飞音爆的 slam 第一次播放时现解码，首次起飞那一帧 52 ms，所以开机就注册
const WEB_STARTUP := ["ui_click", "portal", "swing", "swing_heavy", "hit", "hit_heavy", "block", "dodge", "thud", "chip", "slam"]

# 总开关与单项对照需共用PF-85 的取值。
static var web_lazy := OS.has_feature("web") and not PerfFlags.baseline("PF-85")
static var web_probe := OS.has_feature("web") and OS.get_cmdline_user_args().has("--pf85-probe")
static var _no_gen := OS.get_cmdline_user_args().has("--no-gen-sfx")

static var root: Node
static var _bank: Dictionary = {}
static var _pool: Array[AudioStreamPlayer] = []
static var _next := 0
static var plays := 0          # 一共放了多少次（探针看）
static var counts := {}        # 每个名字放了几次（探针看）
static var _proc: Dictionary = {}      # 占位合成音（生成的盖上去之前留一份，自检量音量用）
static var _genned: Dictionary = {}    # 名字 → 生成的那份
static var _lazy: Dictionary = {}     # 开机没载、后来现载的（网页版走流式播放）
static var _var_last: Dictionary = {}
static var _loops: Node                 # 循环音（sfx_loops.gd）
# 同类连发用物理帧计时，慢机和离线录制也能辨认同一串攻击。
const RAPID_DB := {"sword_sea_fire": -4.0, "sword_sea_stick": -4.0, "hit": -3.0, "swing": -3.0,
		"blade_cut": -3.0, "punch": -2.0, "cut_burst": -5.0, "loot_drop": -3.0}
static var _rapid_frame: Dictionary = {}
static var _last: Dictionary = {}      # 名字 → 上次放的时刻（同一个音 30 毫秒内不叠放）


static func play(name: String, vol_db := 0.0, pitch := 1.0, from := 0.0) -> void:
	if root == null or not root.is_inside_tree():
		return
	if not has(name):
		return
	var now := Time.get_ticks_msec()
	# 同批掉落同档合并，不挡高品质提示。连击仍保留 30 ms 的原节奏。
	var gap := 90 if name in ["loot_common", "loot_rare", "loot_legend", "xp_absorb"] else 30
	if now - int(_last.get(name, -1000)) < gap:
		return
	_last[name] = now
	counts[name] = int(counts.get(name, 0)) + 1
	var key := _variant(name)
	if _genned.has(key):
		vol_db += float(GAIN.get(key, GAIN.get(name, 0.0)))
		if RAPID_DB.has(name):
			var frame := Engine.get_physics_frames()
			var elapsed := frame - int(_rapid_frame.get(name, -10000))
			_rapid_frame[name] = frame
			if elapsed * 1000 <= 85 * Engine.physics_ticks_per_second:
				vol_db += float(RAPID_DB[name])
	if _pool.is_empty():
		for i in VOICES:
			var p := AudioStreamPlayer.new()
			p.process_mode = Node.PROCESS_MODE_ALWAYS      # 开着页时树是暂停的：页里的音也要响（原来会憋到关页那一下才放）
			root.add_child(p)
			_pool.append(p)
	plays += 1
	# 先找空着的那一路；都占着才抢最早的（长音效不会被一串碎响顶掉）
	for i in _pool.size():
		if not _pool[_next].playing:
			break
		_next = (_next + 1) % _pool.size()
	var pl := _pool[_next]
	_next = (_next + 1) % _pool.size()
	pl.stream = _bank[key]
	# 网页版：后载入的那批走流式播放，不整段解成波形占内存（一秒约 0.4 MB，而且解过就不还）
	pl.playback_type = AudioServer.PLAYBACK_TYPE_STREAM if _lazy.has(key) else AudioServer.PLAYBACK_TYPE_DEFAULT
	pl.volume_db = vol_db
	# 终结技按 FIN_PEAK 对齐，随机变速会使两秒前摇错开约 100 ms。
	var timing_locked := name.begins_with("inh_") and name.ends_with("_fin")
	pl.pitch_scale = 1.0 if timing_locked else maxf(pitch * randf_range(0.95, 1.05), 0.05)
	pl.play(from)


## 距上次放这个音过了多少毫秒（没放过 = 很大）
static func since(name: String) -> int:
	return Time.get_ticks_msec() - int(_last.get(name, -100000))


## 传承终结音（inh_<id>_fin）里最重的那一下在第几秒
const FIN_PEAK := {"baixiao_yufeng": 1.6, "baiyou_dunxing": 1.95, "canghai_mingzhu": 1.3, "chiji_xuechi": 1.3, "feihua_dunying": 1.45, "feipu_ningshuang": 1.55,
		"fozhang": 1.2, "hongxian_tongxin": 1.6, "hualong": 1.55, "jinmang_poxie": 0.85, "kumu_huichunyin": 1.2, "leishen_zeus": 0.78, "lihuo_hulu": 1.6,
		"liuli_huti": 1.5, "liuxia_fuxianling": 1.8, "luoying_huifeng": 0.1, "rongyan_bengquan": 1.25, "tayun_bu": 1.6, "tianluo_yinsi": 1.5, "tianyu_jianjue": 1.7,
		"xuanfeng_pogang": 1.75, "xuantie_benleiquan": 1.25, "xukong_sheshi": 1.85, "yinhun_ling": 1.75, "youzhang_shihun": 1.8, "zhenyue_shanyin": 1.4,
		"zhusha_pilidan": 0.7, "zhuying_feixing": 1.85, "zidian_shuangzhan": 1.65}


## 放传承 id 的终结音，让最重的那一下正好落在 lead 秒以后（= 这招真正砸下来的时刻）：前摇长就晚点起，短就从中间切进去
static func fin(id: String, lead: float, vol_db := 2.0) -> void:
	if root == null or not root.is_inside_tree():
		return
	var name := "inh_%s_fin" % id
	var d := lead - float(FIN_PEAK.get(id, 1.5))
	if d > 0.03:
		root.get_tree().create_timer(d, false).timeout.connect(func() -> void: play(name, vol_db))
	else:
		play(name, vol_db, 1.0, -d)


## 拾到东西：按品阶分三种（0~1 白绿、2~3 蓝紫、4 金）
static func loot(tier: int, vol_db := -9.0) -> void:
	if tier >= 4:
		play("loot_legend", vol_db + 2.0)
	elif tier >= 2:
		play("loot_rare", vol_db, 1.0 if tier == 2 else 1.06)
	else:
		play("loot_common", vol_db, 1.0 + 0.06 * float(tier))


## 在世界里某个点放：离镜头 near 米以内原样响，再远每翻一倍减 6 dB，超过 far 米不放。怪、Boss、建筑破坏用这个
static func play_at(name: String, pos: Vector3, vol_db := 0.0, pitch := 1.0, near := 14.0, far := 130.0) -> void:
	var k := falloff(pos, near, far)
	if k > -60.0:
		play(name, vol_db + k, pitch)


## 这个点离镜头多远、该减多少分贝（超过 far 返回 -80）
static func falloff(pos: Vector3, near := 14.0, far := 130.0) -> float:
	if root == null or not root.is_inside_tree():
		return -80.0
	var cam := root.get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var d := cam.global_position.distance_to(pos)
	if d > far:
		return -80.0
	return -6.0 * log(maxf(d / near, 1.0)) / log(2.0)


## 循环音（飞行风声、吐息、读条、环境声……）：**每帧（或隔不到 0.3 秒）叫一次就一直响，不叫了自己淡出**，不用管停。
## key = 这一路的名字，同一个 key 只有一路；名字换了会换成新的那条。fade = 淡入淡出秒数
static func loop(key: String, name: String, vol_db := 0.0, pitch := 1.0, fade := 0.25) -> void:
	if root == null or not root.is_inside_tree() or not has(name):
		return
	if _loops == null or not is_instance_valid(_loops):
		_loops = Loops.new()
		root.add_child(_loops)
	if not _loops.call("hold", key, name, _bank[name], vol_db + float(GAIN.get(name, 0.0)), pitch, fade):
		return
	counts[name] = int(counts.get(name, 0)) + 1


## 循环音跟着世界里一个点走（离远了变小、太远就淡出）
static func loop_at(key: String, name: String, pos: Vector3, vol_db := 0.0, pitch := 1.0, near := 14.0, far := 130.0, fade := 0.25) -> void:
	var k := falloff(pos, near, far)
	if k > -60.0:
		loop(key, name, vol_db + k, pitch, fade)


# 桌面未显式预热时，第一声刺拳不应同步载入整套音效。单条读取共用已有的生成音、
# 法诀回退与增益登记，网页的开机名单、播放类型和禁用生成音的整库合成路径保持不变。
static var _desktop_partial := false


## 库里有没有这条（没有就现去 assets/audio/sfx/ 找，mp3 = 单次、ogg = 循环）
static func has(name: String) -> bool:
	if _bank.is_empty():
		if OS.has_feature("web") or _no_gen:
			_build()
		else:
			_desktop_partial = true
	if _bank.has(name):
		return _bank[name] != null
	if (web_lazy or _desktop_partial) and (GEN.has(name) or FJ_SFX.has(name)):
		_load_web_stream(name)
		# 桌面生成音缺件且没有占位时，旧版仍会查同名 ogg。网页与法诀保留原回退。
		if not _desktop_partial or not GEN.has(name) or _bank.get(name) != null:
			return _bank.get(name) != null
	_bank[name] = _fetch(name)
	return _bank[name] != null


static func _fetch(name: String) -> AudioStream:
	if OS.get_cmdline_user_args().has("--no-gen-sfx"):
		return null
	for ext: String in [".mp3", ".ogg"]:
		var path := GEN_DIR + name + ext
		if ResourceLoader.exists(path):
			var st: AudioStream = load(path)
			if st is AudioStreamOggVorbis:
				(st as AudioStreamOggVorbis).loop = true
			if st != null:
				_genned[name] = st
				_lazy[name] = true
			return st
	push_warning("[sfx] 没有这条音效：%s" % name)
	return null


static func _variant(name: String) -> String:
	if not VARIANTS.has(name):
		return name
	var list: Array = VARIANTS[name]
	var i := randi() % list.size()
	if i == int(_var_last.get(name, -1)):
		i = (i + 1) % list.size()
	_var_last[name] = i
	return list[i] if has(list[i]) else name


static func _build() -> void:
	if web_lazy:
		for name: String in WEB_STARTUP:
			_load_web_stream(name)
		return
	# PF-55e：先读生成的文件。正常情况下 GEN 全齐，下面 _synth 的占位合成音（名字都在 GEN 里）会被全部盖掉，
	# 只有 `-- --audio-test` 量音量（proc_stream）还用得到 —— 这时就不现合成了（桌面非预热档进涩谷那一帧约 225 ms 基本都是合成），
	# proc_stream 第一次要时再合成。缺任何一个文件、或带 --no-gen-sfx：照旧先合成占位音再盖，结果和改前一致。
	var gen: Dictionary = {}
	if not OS.get_cmdline_user_args().has("--no-gen-sfx"):
		for name: String in GEN:
			var path := GEN_DIR + name + ".mp3"
			if ResourceLoader.exists(path):
				var st: AudioStream = load(path)
				if st != null:
					gen[name] = st
	if gen.size() < GEN.size():
		_synth(_bank)
		_proc = _bank.duplicate()
	for name: String in gen:
		_bank[name] = gen[name]
		_genned[name] = gen[name]
	_build_fj()
	if web_probe:
		for st: Variant in _bank.values():
			_label_for_probe(st)


## 程序合成的占位音（含新名字先指到相近老音的那几条），写进 bank。
static func _synth(bank: Dictionary) -> void:
	bank["swing"] = _wav(_swing(0.2, 0.55, 3))
	bank["swing_heavy"] = _wav(_swing(0.32, 0.35, 5))
	# 命中 = 闷响 + 刀刃切入的短促撕裂，比挥空的风声"实"得多
	bank["hit"] = _wav(_mix(_hit(0.24, 160.0, 55.0, 0.8), _slice(0.24, 11), 0.55))
	bank["hit_heavy"] = _wav(_mix(_hit(0.42, 125.0, 36.0, 1.1), _slice(0.42, 13), 0.5))
	bank["slam"] = _wav(_mix(_hit(0.7, 95.0, 28.0, 1.6), _rumble(0.7, 17), 0.7))
	bank["thud"] = _wav(_hit(0.2, 110.0, 45.0, 0.6))
	bank["chip"] = _wav(_metal(0.09, [2350.0, 3420.0, 4980.0], [60.0, 75.0, 90.0], 0.9))
	bank["block"] = _wav(_metal(0.26, [640.0, 1050.0, 1690.0, 2450.0], [18.0, 22.0, 28.0, 34.0], 0.6))
	bank["clash"] = _wav(_metal(0.55, [1320.0, 2210.0, 2970.0, 3830.0, 5120.0], [8.0, 10.0, 13.0, 17.0, 22.0], 1.0))
	var ex := _hit(0.6, 100.0, 32.0, 1.0)
	var ring := _metal(0.6, [880.0, 1460.0, 2330.0], [7.0, 9.0, 12.0], 0.4)
	for i in ex.size():
		ex[i] = ex[i] * 0.85 + ring[i] * 0.4
	bank["execute"] = _wav(_norm(ex))
	# 闪避 / 瞬移：更短更亮的风声；完美闪避：一声拉长的清鸣 + 低沉风声
	bank["dodge"] = _wav(_swing(0.15, 0.75, 21))
	bank["warp"] = _wav(_mix(_swing(0.16, 0.95, 23), _metal(0.16, [3100.0, 4650.0], [30.0, 40.0], 0.2), 0.35))
	bank["perfect"] = _wav(_mix(_metal(1.1, [1980.0, 2970.0, 3960.0, 5940.0], [3.0, 3.6, 4.4, 6.0], 0.25),
			_swing(1.1, 0.25, 29), 0.6))
	bank["shatter"] = _wav(_mix(_crumble(0.75, 31), _hit(0.75, 120.0, 40.0, 0.9), 0.45))
	bank["ascend"] = _wav(_rise(1.6))
	# 2026-11-25 新加的名字没有占位合成音：先指到相近的老音上（生成的文件在下面盖上来；文件缺了也不至于没声）
	for pair: Array in [["punch", "thud"], ["punch_heavy", "slam"], ["whoosh_fist", "swing"], ["fist_charge", "ascend"], ["fist_boom", "slam"],
			["quake", "slam"], ["rock_break", "shatter"], ["guard_break", "shatter"], ["awaken", "ascend"], ["ult_ready", "perfect"],
			["blade_draw", "swing"], ["blade_cut", "hit"], ["sheath", "chip"], ["cut_burst", "shatter"], ["ice_form", "chip"],
			["ice_shatter", "shatter"], ["frost_wave", "swing_heavy"], ["ice_spike", "shatter"]]:
		bank[pair[0]] = bank[pair[1]]


## 2026-12-01 法诀斗法的音效（程序合成：_tasks/fajue/audio/make_sfx.py → assets/audio/sfx/fajue/*.wav）。
## 文件缺了就指到相近的老音上。名字 → 缺文件时用哪个老音
const FJ_SFX := {"fj_clash": "clash", "fj_clash_big": "clash", "fj_ice_clash": "ice_shatter", "fj_parry": "perfect",
		"fj_block": "block", "fj_cut": "blade_cut", "fj_warn": "portal"}


static func _build_fj() -> void:
	for name: String in FJ_SFX.keys():
		var path := GEN_DIR + "fajue/" + name + ".wav"
		var st: AudioStream = load(path) if ResourceLoader.exists(path) else null
		_bank[name] = st if st != null else _bank.get(str(FJ_SFX[name]))


# 采样注册表以流的实例 ID 为键，复用每条已加载的流，避免重读同一文件产生新的波形副本。
static func _load_web_stream(name: String) -> void:
	if _bank.has(name):
		return
	var st: AudioStream
	if GEN.has(name):
		if not _no_gen:
			var path := GEN_DIR + name + ".mp3"
			st = load(path) if ResourceLoader.exists(path) else null
		if st != null:
			_genned[name] = st
		else:
			if _proc.is_empty():
				_synth(_proc)
			st = _proc.get(name)
	elif FJ_SFX.has(name):
		var path := GEN_DIR + "fajue/" + name + ".wav"
		st = load(path) if ResourceLoader.exists(path) else null
		if st == null:
			var fallback: String = FJ_SFX[name]
			_load_web_stream(fallback)
			st = _bank.get(fallback)
	else:
		return
	_bank[name] = st
	if web_probe:
		_label_for_probe(st)


# 采样表只有引擎实例 ID，调试入口需要这份映射才能把波形读数对回原文件。
static func _label_for_probe(st: AudioStream) -> void:
	if st == null:
		return
	var probe := JavaScriptBridge.get_interface("__pf85")
	if probe != null:
		var path := st.resource_path if not st.resource_path.is_empty() else "程序合成"
		probe.label(str(st.get_instance_id()), path)


## 确保开机音效已备好，首次 play 也能走同一初始化路径。
static func ensure() -> void:
	if _desktop_partial:
		# 显式预热和音频自检仍要整套、原顺序。保留已播的资源引用让加载器复用，
		# 同时隔离名单外的流，防止它们混入缺件时生成的占位音表。
		var partial := _bank
		_bank = {}
		_desktop_partial = false
		_build()
		_bank.merge(partial, false)
	elif _bank.is_empty():
		_build()


## 保留全量对照所用的入口，网页版优化档只取当前已加载的流。
static func all_streams() -> Array:
	ensure()
	return _bank.keys().filter(func(k: String) -> bool: return not _lazy.has(k)).map(func(k: String) -> Variant: return _bank[k])


## 开机预注册单独取集合，避免顺带解码已被其他模块读入但还没播放的资源。
static func startup_streams() -> Array:
	if not web_lazy:
		return all_streams()
	ensure()
	var streams: Array = []
	for name: String in WEB_STARTUP:
		streams.append(_bank[name])
	return streams


static func gen_stream(name: String) -> AudioStream:
	# 传承界面绕过播放池取默认音时也只读这一条，避免将首拳的整库开销转移到第一次开页。
	if not OS.has_feature("web") and not _no_gen and GEN.has(name):
		has(name)
		return _genned.get(name)
	ensure()
	# 暂停菜单等模块会绕过播放池取原版生成音效，也要能按名字首次加载。
	if web_lazy and GEN.has(name):
		_load_web_stream(name)
	return _genned.get(name)


static func proc_stream(name: String) -> AudioStream:
	ensure()
	if _proc.is_empty():
		_synth(_proc)      # PF-55e：_build 走了不合成的快路径，自检第一次要占位音时补上（内容和改前开机合成的那份一样）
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
