extends SceneTree
## PF-76 从本地主场景打开真实调试面板，避免只验证解析器，遗漏业务读取点或页面信号。
## --pf76-expect=none|five|all，五项依次为 PF-10c、10e、88、52d、104。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const PanelScript := preload("res://_tasks/bigmap/map_debug_panel.gd")
const Fonts := preload("res://scripts/pf104_font_cache.gd")
const FIVE := ["PF-10c", "PF-10e", "PF-88", "PF-52d", "PF-104"]

var _errors := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_errors.append(why)


func _run() -> void:
	var expected := "none"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf76-expect="):
			expected = arg.trim_prefix("--pf76-expect=")
	if OS.has_feature("web") or OS.get_cmdline_user_args().has("--xiuxian-desktop") or expected not in ["none", "five", "all"]:
		_errors.append("仅供本机三组对照运行")
		_finish()
		return
	var legacy := PackedStringArray()
	for id: String in PerfFlags.ITEMS:
		legacy.append("--pf" + id.substr(3) + "-baseline")
	var all_old := PerfFlags.parse(legacy)
	_check(all_old.size() == PerfFlags.ITEMS.size() and all_old == PerfFlags.parse(PackedStringArray(["--perf-baseline=all"])), "旧参数与全选不一致")
	var mixed := PerfFlags.parse(PackedStringArray(["--perf-baseline=PF-55i,PF-14g,PF-62b,PF-134", "--pf55i-baseline", "--pf14f-baseline", "--pf55h-baseline-c"]))
	_check(mixed == {"PF-55i": true, "PF-14g": true, "PF-14f": true}, "单项、重复或受限参数被错误合并")
	_check(PerfFlags.parse(PackedStringArray(["--pf62b-baseline"])).has("PF-62b"), "显式旧入口失效")
	for id: String in PerfFlags.ITEMS:
		_check(PerfFlags.baseline(id) == (expected == "all" or (expected == "five" and id in FIVE)), "启动值 " + id)
	_check(not PerfFlags.baseline("PF-62b") and not PerfFlags.baseline("PF-134"), "总开关越界")
	# 切换 PF-111 只应影响遮幕内的样本。先用真实启动值验总开关，再验两个专用对照不会叠加。
	var dk_default := expected != "all"
	_check(PerfFlags.parse(PackedStringArray(["--pf111-baseline"])) == {"PF-111": true}, "旧单项 PF-111")
	_check(PerfFlags.parse(PackedStringArray(["--perf-baseline=PF-111"])) == {"PF-111": true}, "组合单项 PF-111")
	_check(PerfFlags.room_dk_draw(true, PackedStringArray()) == dk_default, "移动 Web 预绘默认值")
	_check(not PerfFlags.room_dk_draw(false, PackedStringArray()), "其他平台误开预绘")
	_check(PerfFlags.room_dk_draw(false, PackedStringArray(["--pf111-draw"])) == dk_default, "显式预绘或回退优先级")
	_check(not PerfFlags.room_dk_draw(true, PackedStringArray(["--pf111-warm"])), "旧池误叠加预绘")
	_check(not PerfFlags.room_dk_draw(true, PackedStringArray(["--pf111-baseline"])), "单项回退未生效")
	_check(PerfFlags.room_dk_draw(true, PackedStringArray(["--pf134-baseline"])) == dk_default, "误改 PF-134 独立配置")
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		_errors.append("主场景不可用")
		_finish()
		return
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var host := current_scene
		if host == null or host.get("player") == null or host.get("hub") == null or host.get("hud") == null:
			continue
		if bool(host.get("_switching")) or paused:
			continue
		var want := expected != "none"
		for key: String in ["_pf10c_base", "_pf10e_base", "_pf88_base", "_pfx_base"]:
			_check(host.get(key) == want, "主场景读取错误 " + key)
		_check(Fonts.baseline == want, "字形缓存入口")
		var panel := PanelScript.new()
		panel.setup(host.get("hub"), "全局", "", Callable(), host)
		host.add_child(panel)
		panel.toggle_panel()
		if panel._tabs == null:
			_errors.append("调试入口未打开")
			break
		panel._tabs.current_tab = panel._tabs.get_tab_idx_from_control(panel._flags_page.get_parent() as Control)
		await process_frame
		if panel._flags_checks.size() != PerfFlags.ITEMS.size():
			_errors.append("清单未完整显示")
			break
		var check: CheckBox = panel._flags_checks["PF-104"]
		check.button_pressed = not want
		_check(Fonts.baseline != want, "即时项未生效")
		panel._choose_all(true)
		_check(panel._flags_command.text == "--perf-baseline=all" and PerfFlags.baseline("PF-55i") and Fonts.baseline, "全选未生效")
		_check(PerfFlags.baseline("PF-10c") == want, "重启项提前生效")
		panel._choose_all(false)
		_check(panel._flags_command.text == "--perf-baseline=none" and not PerfFlags.baseline("PF-55i") and not Fonts.baseline, "清空未生效")
		_check(PerfFlags.baseline("PF-10c") == want, "清空影响本次启动缓存")
		# 用临时节点模拟旧图销毁，验证切换不会混入旧图，且面板先释放也能应用。
		var level := Node.new()
		host.add_child(level)
		panel._external_entry = false
		panel._level = level
		var cel: CheckBox = panel._flags_checks["PF-55i"]
		cel.button_pressed = true
		# 旧图存活期间保留上一次配置，不给已揭幕的场景重画。
		var dk_check: CheckBox = panel._flags_checks["PF-111"]
		dk_check.button_pressed = true
		_check(PerfFlags.room_dk_draw(true, PackedStringArray()), "PF-111 重进设置提前应用")
		_check(not PerfFlags.baseline("PF-55i"), "重进项提前生效")
		panel.close_panel()
		panel.free()
		level.free()
		_check(PerfFlags.baseline("PF-55i"), "退出后未提交重进项")
		_check(not PerfFlags.room_dk_draw(true, PackedStringArray()), "PF-111 退出后未回退")
		print("[PF76] expected=", expected, " count=", PerfFlags.ITEMS.size(), " five=", want)
		_finish()
		return
	_errors.append("主场景或面板未就绪")
	_finish()


func _finish() -> void:
	print("[PF76] ok=", _errors.is_empty(), " errors=", _errors)
	quit(0 if _errors.is_empty() else 1)
