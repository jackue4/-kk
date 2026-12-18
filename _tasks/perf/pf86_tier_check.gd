extends SceneTree
## PF-86 低内存档探针：打印最终档位、各子项状态和判定依据，末行 PF86 RESULT。自检代码只放 _tasks/，不进导出包。
## 两段：
##   A 规则表（headless 也能跑）：拿一组设备样本直接测 mem_tier.classify()（桌面不能被判低端、中低端 GPU / 小内存 / 6 GB 及以下 iPhone 要判低端），
##     再打印本次命令行下 decide() 的结果。
##       godot --headless --path . -s res://_tasks/perf/pf86_tier_check.gd
##       godot --headless --path . -s res://_tasks/perf/pf86_tier_check.gd -- --low-mem
##   B 实机子项（要窗口；加 --pf86-live）：开主城，读各子项实际状态（Warm.low_mem、透视门实时 / 静态、阴影图集、DPR 封顶、
##     当前环境辉光、辉光守卫、主城后台补建开关），可选 --pf86-city 进一次涩谷看那边的环境辉光再回城。
##       默认档：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf86_tier_check.gd -- --web-tier --pf86-live
##       低内存：同上再加 --low-mem（期望：门静态、阴影 1024、DPR 封顶 1.5、辉光关、后台补建关）
##       对照：  同上再加 --low-mem --pf86-baseline（期望：门静态、阴影 1024、DPR 2、辉光开 —— 即 PF-86 之前的 --low-mem）
## 网页上跑不了 SceneTree 探针：看浏览器控制台的 [PF86] 两行（判定来源 / 依据 / 组合）。
## 输出：PF86 RULE（逐条样本）/ PF86 TIER（本次判定）/ PF86 ITEM（各子项）/ 末行 PF86 RESULT

const MAIN_SCENE := "res://scenes/main.tscn"
const MemTier := preload("res://scripts/mem_tier.gd")
const WATCHDOG_S := 420.0

const UA_WIN := "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36"
const UA_MAC := "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
const UA_AND := "Mozilla/5.0 (Linux; Android 12; XX) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.6834.79 Mobile Safari/537.36"
const UA_HW := "Mozilla/5.0 (Linux; Android 12; HarmonyOS; CET-AL00) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/132.0.6834.79 HuaweiBrowser/17.10.3.302 Mobile Safari/537.36"
const UA_IPH := "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1"

## [名字, 期望低端, info]
var SAMPLES: Array = [
	["桌面 RTX3060", false, {"ua": UA_WIN, "gpu": "ANGLE (NVIDIA, NVIDIA GeForce RTX 3060 (0x00002504) Direct3D11 vs_5_0 ps_5_0, D3D11)", "mem": 8, "cores": 16, "sw": 1920, "sh": 1080}],
	["桌面 Intel 核显 4G 4 核", false, {"ua": UA_WIN, "gpu": "ANGLE (Intel, Intel(R) UHD Graphics 620 Direct3D11 vs_5_0 ps_5_0, D3D11)", "mem": 4, "cores": 4, "sw": 1366, "sh": 768}],
	["桌面 SwiftShader", false, {"ua": UA_WIN, "gpu": "ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)), SwiftShader driver)", "mem": 8, "cores": 8, "sw": 1920, "sh": 1080}],
	["Mac Safari", false, {"ua": UA_MAC, "platform": "MacIntel", "touch": 0, "gpu": "Apple GPU", "cores": 8, "sw": 1512, "sh": 982}],
	["华为 CET-AL00 Adreno 730", false, {"ua": UA_HW, "gpu": "Adreno (TM) 730", "mem": 8, "cores": 8, "sw": 360, "sh": 780}],
	["安卓 Adreno 650", false, {"ua": UA_AND, "gpu": "Adreno (TM) 650", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Adreno 720", false, {"ua": UA_AND, "gpu": "Adreno (TM) 720", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Mali-G610", false, {"ua": UA_AND, "gpu": "Mali-G610 MC6", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Mali-G78", false, {"ua": UA_AND, "gpu": "Mali-G78 MP24", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Adreno 610 4G", true, {"ua": UA_AND, "gpu": "Adreno (TM) 610", "mem": 4, "cores": 8, "sw": 360, "sh": 800}],
	["安卓 Adreno 619 8G", true, {"ua": UA_AND, "gpu": "Adreno (TM) 619", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Adreno 710", true, {"ua": UA_AND, "gpu": "Adreno (TM) 710", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Adreno 506", true, {"ua": UA_AND, "gpu": "Adreno (TM) 506", "mem": 8, "cores": 8, "sw": 360, "sh": 640}],
	["安卓 Mali-G52", true, {"ua": UA_AND, "gpu": "Mali-G52 MC2", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Mali-G57", true, {"ua": UA_AND, "gpu": "Mali-G57 MC2", "mem": 8, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 Mali-400", true, {"ua": UA_AND, "gpu": "Mali-400 MP", "mem": 1, "cores": 4, "sw": 320, "sh": 640}],
	["安卓 PowerVR", true, {"ua": UA_AND, "gpu": "PowerVR Rogue GE8320", "mem": 2, "cores": 8, "sw": 360, "sh": 760}],
	["安卓 未知 GPU 内存 4", true, {"ua": UA_AND, "gpu": "", "mem": 4, "cores": 8, "sw": 393, "sh": 873}],
	["安卓 4 核", true, {"ua": UA_AND, "gpu": "Adreno (TM) 660", "mem": 8, "cores": 4, "sw": 393, "sh": 873}],
	["iPhone 14 Pro（6 GB）", true, {"ua": UA_IPH, "platform": "iPhone", "touch": 5, "gpu": "Apple GPU", "cores": 6, "sw": 393, "sh": 852}],
	["iPhone 13（4 GB）", true, {"ua": UA_IPH, "platform": "iPhone", "touch": 5, "gpu": "Apple GPU", "cores": 6, "sw": 390, "sh": 844}],
	["iPhone 16 Pro（8 GB）", false, {"ua": UA_IPH, "platform": "iPhone", "touch": 5, "gpu": "Apple GPU", "cores": 6, "sw": 402, "sh": 874}],
	["iPhone 16 Pro Max（8 GB）", false, {"ua": UA_IPH, "platform": "iPhone", "touch": 5, "gpu": "Apple GPU", "cores": 6, "sw": 440, "sh": 956}],
	["iPad（桌面 UA）", false, {"ua": UA_MAC, "platform": "MacIntel", "touch": 5, "gpu": "Apple GPU", "cores": 8, "sw": 820, "sh": 1180}],
]

var _args := OS.get_cmdline_user_args()
var _pass := true
var _fails: Array = []
var _done_flag := false
var m: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_pass = false
		_fails.append(what)


func _run() -> void:
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	# ---- A 规则表 ----
	var n_ok := 0
	for s: Array in SAMPLES:
		var c: Dictionary = MemTier.classify(s[2] as Dictionary)
		var ok := bool(c["low"]) == bool(s[1])
		n_ok += 1 if ok else 0
		_check(ok, "rule:" + str(s[0]))
		print("PF86 RULE %s %s 期望=%s 实得=%s 依据=%s" % ["OK " if ok else "BAD", s[0], "低" if s[1] else "常", "低" if c["low"] else "常",
			" | ".join(c["why"] as PackedStringArray)])
	var low := MemTier.decide()
	var wgd := load("res://scripts/warmup.gd") as GDScript
	print("PF86 TIER low_mem=%s source=%s baseline=%s glow_off=%s dpr_cap_default=%.1f warm_low_mem=%s 依据=%s info=%s" % [str(low), MemTier.source,
		str(MemTier.baseline), str(MemTier.glow_off()), MemTier.dpr_cap_default(), str(wgd.get("low_mem")) if wgd != null else "?",
		" | ".join(MemTier.reasons), JSON.stringify(MemTier.info)])
	var summary := "rules=%d/%d low_mem=%s source=%s" % [n_ok, SAMPLES.size(), str(low), MemTier.source]
	if not _args.has("--pf86-live"):
		_done("pass=%s %s%s" % [str(_pass), summary, _fail_str()])
		return
	# ---- B 实机子项 ----
	if DisplayServer.get_name() == "headless":
		_done("pass=%s %s live=skipped（headless：要窗口跑）%s" % [str(_pass), summary, _fail_str()])
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("reason=scene")
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var fade: Variant = (m.get("level_ui") as Node).get("_fade") if m.get("level_ui") != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null or m.get("hub") == null:
		_done("reason=no_hub（主城没开：别带会走老大厅的自检参数）")
		return
	await _settle(2.0)
	var live_low := bool(wgd.get("low_mem"))
	var base := MemTier.baseline
	var hub: Node = m.get("hub")
	var pt: Node = hub.get("_portal_town")
	var portal_live := pt != null and pt.get_node_or_null("PortalView") != null
	var shadow := int(m.get_meta("pf84_shadow_atlas", -1))
	var dpr_cap := float(m.get_meta("pf84_dpr_cap", -1.0))
	var hub_glow := _glow_now()
	var guard := m.get_node_or_null("PF86GlowGuard") != null
	var mobile := bool(m.get("_mobile"))
	var bg_off := live_low and not _args.has("--pf82-baseline")
	print("PF86 ITEM 低内存档 Warm.low_mem=%s MemTier.low_mem=%s 来源=%s" % [str(live_low), str(MemTier.low_mem), MemTier.source])
	print("PF86 ITEM 透视门 %s" % ("实时" if portal_live else "静态门面"))
	print("PF86 ITEM 阴影图集 %s（手机档才设；-1 = 非手机档，用项目设置）" % str(shadow))
	print("PF86 ITEM DPR 封顶 %s（只网页生效；-1 = 非手机档）" % str(dpr_cap))
	print("PF86 ITEM 主城辉光 %s · 守卫节点 %s · 守卫已关 %d 次" % ["开" if hub_glow else "关", "有" if guard else "无", MemTier.glow_offs])
	print("PF86 ITEM 主城停手后台补建 %s（warmup H3 读 Warm.low_mem）" % ("关" if bg_off else "开"))
	print("PF86 ITEM 丢失兜底 %s（只网页挂）" % ("已挂" if MemTier.lost_hook else "未挂"))
	_check(live_low == MemTier.low_mem, "warm_synced")
	if live_low:
		_check(not portal_live, "portal_static")
		if mobile:
			var want_shadow := 2048 if _args.has("--pf84-baseline") else 1024
			if not _has_prefix("--pf84-shadow="):
				_check(shadow == want_shadow, "shadow_%d" % want_shadow)
			if not _has_prefix("--dpr-cap="):
				_check(is_equal_approx(dpr_cap, 2.0 if base or _args.has("--pf84-baseline") else 1.5), "dpr_cap")
		_check(hub_glow == (base or _args.has("--pf86-glow-on")), "hub_glow")
	else:
		_check(not guard, "no_guard_default")
		if mobile and not _has_prefix("--dpr-cap="):
			_check(is_equal_approx(dpr_cap, 2.0), "dpr_cap_default")
	var city_glow := "未测"
	if _args.has("--pf86-city"):
		(m.get("level_ui") as Node).set("mode", "solo")
		var td := Time.get_ticks_msec()
		m.call("_enter_level", "city")
		var ok := false
		while Time.get_ticks_msec() - td < 300_000:
			await process_frame
			var lv: Variant = m.get("level")
			if lv != null and is_instance_valid(lv) and not bool(m.get("_switching")):
				ok = true
				break
		if ok:
			await _settle(3.0)
			var lv2: Node = m.get("level")
			var env: Variant = lv2.get("env")
			var env_glow := env is Environment and (env as Environment).glow_enabled
			city_glow = "开" if _glow_now() else "关"
			print("PF86 ITEM 涩谷辉光 当前=%s city_level_env.env.glow_enabled=%s 守卫已关 %d 次" % [city_glow, str(env_glow), MemTier.glow_offs])
			if live_low:
				_check(_glow_now() == (base or _args.has("--pf86-glow-on")), "city_glow")
			await m.call("_return_to_hall")
			await _settle(3.0)
			print("PF86 ITEM 回城辉光 %s" % ("开" if _glow_now() else "关"))
		else:
			_check(false, "enter_city")
	_done("pass=%s %s portal=%s shadow=%d dpr_cap=%.1f hub_glow=%s city_glow=%s guard=%s bg_warm=%s lost_hook=%s%s" % [str(_pass), summary,
		"live" if portal_live else "static", shadow, dpr_cap, "on" if hub_glow else "off", city_glow, str(guard), "off" if bg_off else "on",
		str(MemTier.lost_hook), _fail_str()])


func _glow_now() -> bool:
	var w := root.find_world_3d()
	var on := w != null and w.environment != null and w.environment.glow_enabled
	var c := root.get_camera_3d()
	if c != null and c.environment != null and c.environment.glow_enabled:
		on = true
	return on


func _has_prefix(p: String) -> bool:
	for a: String in _args:
		if a.begins_with(p):
			return true
	return false


func _fail_str() -> String:
	return (" fails=" + ",".join(PackedStringArray(_fails))) if not _fails.is_empty() else ""


func _settle(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout
	await process_frame
	await process_frame


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF86 RESULT " + msg)
	quit(0)
