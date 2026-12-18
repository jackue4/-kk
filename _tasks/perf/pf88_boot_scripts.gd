extends SceneTree
## PF-88 开机读了哪些脚本的探针（主控执行；_tasks/ 不进导出包）。
## 在 游戏源码/ 下：
##   改后：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf88_boot_scripts.gd -- --web-tier
##   改前：同上再加 --pf88-baseline（main.gd 开机照旧读进演示模块和关卡脚本并拿着）
## 可选：--pf88-settle=20（揭幕后静置秒数，默认 20）· --pf88-csv=<绝对路径>（全部已读脚本另存一份 CSV）· --pf88-all（逐行列出全部，默认只列前 80 大 + 非「运行必需」的全部）
## 不要带 legacy 参数（--shot / --raid-shot / --duel-shot …）：那些会换成演示模块、进老大厅，量的就不是正式开机了。
##
## 做法：开机前先列出 res:// 下全部 .gd；R1 读 main.tscn（main.gd 和整条 preload 链编译）→ R3 主城建场（_ready 完）→ R4 揭幕（开机预热完）
## → R5 静置后。每个读数点用 ResourceLoader.has_cached 判断哪些 .gd 已读进来（GDScriptCache 对已读脚本是强引用，读过就常驻到退出）。
## 最后读一遍全部源码，给每个已读脚本找「被谁 preload / extends」「被谁 load」「class_name 被谁引用」，并按路径规则归类：
##   运行必需 / 演示自检 / 只在某关卡用（启发式，按下面 LEVEL_RULES / DEMO_RE，最后以人工复核为准）。
## 输出：PF88 STAGE（各读数点静态内存与已读个数）、PF88 SCRIPT（逐个脚本）、PF88 CLASS（三类合计）、PF88 FIRST（各段新读的最大几个）。
## 末行 PF88 RESULT。故意不写 class_name。

const MAIN_SCENE := "res://scenes/main.tscn"
const DEV := "res://scripts/dev/main_dev.gd"
const MB := 1048576.0
const WATCHDOG_S := 900.0
## 只在某关卡用：路径前缀 → 关卡（先匹配先得）。scripts/tutor/ 里 tutor_hub / tutor_ui / tutor_store / tutor_steps 是主城这边的，不算
const LEVEL_RULES := [
	["res://scripts/city_boss/", "涩谷 Boss"], ["res://scripts/boss_kit/", "涩谷 Boss"], ["res://scripts/city/", "涩谷"],
	["res://scripts/brawl/", "斗法场"], ["res://scripts/lab/", "秘境"], ["res://scripts/tutor/tutor_level", "教学场"],
	["res://scripts/meadow_", "木兰草原"],
	["res://scripts/ex/ex_level", "沙海 / 天工"], ["res://scripts/ex/ex_boss", "搜打撤关卡"], ["res://scripts/ex/ex_worm", "搜打撤关卡"],
	["res://scripts/ex/ex_geo", "搜打撤关卡"], ["res://scripts/ex/grid_world", "沙海 / 天工（体素）"], ["res://scripts/block_world", "体素地图"],
	["res://scripts/block_preview", "体素地图"], ["res://scripts/job_pool", "体素地图"],
	["res://scripts/raid_manager", "搜打撤关卡"], ["res://scripts/raid_mob", "搜打撤关卡"], ["res://scripts/raid_hud", "搜打撤关卡"],
	["res://scripts/raid_camps", "搜打撤关卡"], ["res://scripts/raid_pickup", "搜打撤关卡"], ["res://scripts/raid_search", "搜打撤关卡"],
	["res://scripts/raid_geo", "搜打撤关卡"], ["res://scripts/raid_result_fx", "搜打撤关卡"], ["res://scripts/shen_shi", "搜打撤关卡"],
	["res://scripts/ally_", "搜打撤关卡"], ["res://scripts/loot_orb", "搜打撤关卡"], ["res://scripts/realm_broadcast", "搜打撤关卡"],
	["res://scripts/vivid/hud_kit_raid_nodes", "搜打撤关卡"], ["res://scripts/fajue/fj_world", "搜打撤关卡"], ["res://scripts/fajue/fj_loot", "搜打撤关卡"],
	["res://scripts/fajue/fj_card", "搜打撤关卡"],
	["res://scripts/boss_arena", "试剑台 · 剑冢"], ["res://scripts/boss_demon", "试剑台 · 剑冢"], ["res://scripts/boss_bullets", "试剑台 · 剑冢"],
	["res://scripts/boss_hud", "试剑台 · 剑冢"],
]
## 演示自检：文件名规则；另外 res://_tasks/、res://scripts/dev/ 整个目录都算
const DEMO_RE := "(selftest|_test\\.gd$|_shot\\.gd$|_show\\.gd$|probe|_demo\\.gd$|^demo_|trailer|gallery|_rec\\.gd$)"      # test_hall / boss_demon 不算

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _size: Dictionary = {}       # .gd 路径 → 源码字节
var _first: Dictionary = {}      # .gd 路径 → 第一次见到已读的读数点
var _stages: Array = []          # [tag, Dictionary 读数]
var _done_flag := false


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _run() -> void:
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	_scan("res://")
	print("PF88 SETUP mode=%s gd_total=%d web_tier=%s touch=%s renderer=%s display=%s" % ["baseline" if _args.has("--pf88-baseline") else "new",
		_size.size(), str(_args.has("--web-tier")), str(_args.has("--touch")), RenderingServer.get_current_rendering_method(), DisplayServer.get_name()])
	_stage("R0 引擎起步")
	var ps := load(MAIN_SCENE) as PackedScene
	if ps == null:
		_done("reason=scene")
		return
	_stage("R1 读 main.tscn（脚本预读）")
	if change_scene_to_packed(ps) != OK:
		_done("reason=scene_change")
		return
	ps = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60_000:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	m = current_scene
	_stage("R3 主城建场（_ready 完）")
	var unveiled := false
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var lu: Node = m.get("level_ui")
		var fade: Variant = lu.get("_fade") if lu != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			unveiled = true
			break
	if not unveiled:
		_done("reason=no_hub（300 秒内主城没揭幕：别带会走老大厅的演示 / 自检参数）")
		return
	var boot_s := float(Time.get_ticks_msec() - t0) / 1000.0
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_stage("R4 揭幕（开机预热完）")
	var settle := maxf(0.0, float(_arg("--pf88-settle=", "20")))
	var ts := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - ts) / 1000.0 < settle:
		await process_frame
	_stage("R5 静置 %ds" % int(settle))
	_report(boot_s)


## 列出全部 .gd（跳过 .godot 缓存）；只记大小，源码最后才读（读源码本身占内存，别算进读数）
func _scan(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f: String in da.get_files():
		if f.get_extension() == "gd":
			var p := dir.path_join(f)
			_size[p] = FileAccess.get_file_as_bytes(p).size()
	for sub: String in da.get_directories():
		if sub.begins_with("."):
			continue
		_scan(dir.path_join(sub))


func _stage(tag: String) -> void:
	var n := 0
	var kb := 0.0
	var fresh: Array = []
	for p: String in _size:
		if ResourceLoader.has_cached(p):
			n += 1
			kb += float(_size[p]) / 1024.0
			if not _first.has(p):
				_first[p] = tag.get_slice(" ", 0)
				fresh.append([p, int(_size[p])])
	var d := {"static": OS.get_static_memory_usage() / MB, "peak": OS.get_static_memory_peak_usage() / MB,
		"n": n, "kb": kb, "fresh_n": fresh.size(), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"res": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)}
	var prev: Dictionary = _stages[-1][1] if not _stages.is_empty() else d
	_stages.append([tag, d])
	fresh.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var fkb := 0.0
	for f: Array in fresh:
		fkb += float(f[1]) / 1024.0
	var top := PackedStringArray()
	for i in mini(10, fresh.size()):
		top.append("%s %.0fK" % [str(fresh[i][0]).trim_prefix("res://"), float(fresh[i][1]) / 1024.0])
	print("PF88 STAGE %s｜静态 %.1f MB（%+.1f）峰值 %.1f MB｜已读 %d 个 .gd 源码 %.0f KB｜本段新读 %d 个 %.0f KB｜节点 %d 资源 %d" % [tag, d["static"],
		float(d["static"]) - float(prev["static"]), d["peak"], n, kb, fresh.size(), fkb, int(d["nodes"]), int(d["res"])])
	if not top.is_empty():
		print("PF88 FIRST %s 最大：%s" % [tag.get_slice(" ", 0), " · ".join(top)])


func _classify(p: String) -> String:
	if p.begins_with("res://_tasks/") or p.begins_with("res://scripts/dev/"):
		return "演示自检"
	var re := RegEx.new()
	re.compile(DEMO_RE)
	if re.search(p.get_file()) != null:
		return "演示自检"
	for r: Array in LEVEL_RULES:
		if p.begins_with(String(r[0])):
			return "关卡:" + String(r[1])
	return "运行必需"


func _report(boot_s: float) -> void:
	# ---- 读全部源码，建索引（这之后的内存不再读数） ----
	var src: Dictionary = {}
	for p: String in _size:
		src[p] = FileAccess.get_file_as_string(p)
	var re_pre := RegEx.new()
	re_pre.compile("preload\\(\\s*\"(res://[^\"]+\\.gd)\"\\s*\\)|^extends\\s+\"(res://[^\"]+\\.gd)\"")
	var re_load := RegEx.new()
	re_load.compile("(?<!pre)load\\(\\s*\"(res://[^\"]+\\.gd)\"")
	var re_cls := RegEx.new()
	re_cls.compile("(?m)^class_name\\s+(\\w+)")
	var pre_by: Dictionary = {}
	var load_by: Dictionary = {}
	var cls_of: Dictionary = {}      # 类名 → 路径
	for p: String in src:
		var s: String = src[p]
		for mt: RegExMatch in re_pre.search_all(s):
			var t := mt.get_string(1) if mt.get_string(1) != "" else mt.get_string(2)
			_push(pre_by, t, p)
		for mt: RegExMatch in re_load.search_all(s):
			_push(load_by, mt.get_string(1), p)
		var cm := re_cls.search(s)
		if cm != null:
			cls_of[cm.get_string(1)] = p
	var cls_by: Dictionary = {}      # 路径（带 class_name 的）→ 引用它的已读脚本
	for cn: String in cls_of:
		var re_w := RegEx.new()
		re_w.compile("\\b" + cn + "\\b")
		for p: String in src:
			if p != cls_of[cn] and ResourceLoader.has_cached(p) and re_w.search(String(src[p])) != null:
				_push(cls_by, String(cls_of[cn]), p)
	# ---- 逐个列出 ----
	var rows: Array = []
	for p: String in _first:
		var lines := String(src.get(p, "")).count("\n")
		rows.append({"p": p, "kb": float(_size[p]) / 1024.0, "lines": lines, "cls": _classify(p), "at": _first[p],
			"pre": pre_by.get(p, []), "load": load_by.get(p, []), "cref": cls_by.get(p, [])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["kb"]) > float(b["kb"]))
	var sums: Dictionary = {}
	var all := _args.has("--pf88-all")
	var csv := PackedStringArray(["path,class,first_stage,kb,lines,preload_by,load_by,class_ref_by"])
	for i in rows.size():
		var r: Dictionary = rows[i]
		var key := "关卡" if String(r["cls"]).begins_with("关卡:") else String(r["cls"])
		if not sums.has(key):
			sums[key] = [0, 0.0, 0]
		sums[key][0] += 1
		sums[key][1] += float(r["kb"])
		sums[key][2] += int(r["lines"])
		if all or i < 80 or String(r["cls"]) != "运行必需":
			print("PF88 SCRIPT %-14s %6.1f KB %5d 行 @%s %s｜preload：%s｜load：%s｜class：%s" % [r["cls"], r["kb"], r["lines"], r["at"],
				String(r["p"]).trim_prefix("res://"), _brief(r["pre"]), _brief(r["load"]), _brief(r["cref"])])
		csv.append("%s,%s,%s,%.1f,%d,%s,%s,%s" % [r["p"], r["cls"], r["at"], r["kb"], r["lines"], " ".join(r["pre"]), " ".join(r["load"]), " ".join(r["cref"])])
	for k: String in ["运行必需", "关卡", "演示自检"]:
		var s: Array = sums.get(k, [0, 0.0, 0])
		print("PF88 CLASS %s：%d 个，源码 %.0f KB，%d 行" % [k, s[0], s[1], s[2]])
	var csv_path := _arg("--pf88-csv=", "")
	if csv_path != "":
		var f := FileAccess.open(csv_path, FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(csv) + "\n")
			print("PF88 CSV ", csv_path)
	# ---- 末行 ----
	var d1: Dictionary = _stages[1][1]
	var d0: Dictionary = _stages[0][1]
	var dl: Dictionary = _stages[-1][1]
	var dv: Array = sums.get("演示自检", [0, 0.0, 0])
	var lv: Array = sums.get("关卡", [0, 0.0, 0])
	var co: Array = sums.get("运行必需", [0, 0.0, 0])
	var main_scr := ""
	if m != null and is_instance_valid(m) and m.get_script() != null:
		main_scr = (m.get_script() as Script).resource_path.get_file()
	_done("mode=%s boot_s=%.1f scripts=%d kb=%.0f lines=%d core=%d/%.0fKB level=%d/%.0fKB demo=%d/%.0fKB r1_static=%+.1fMB end_static=%.1fMB peak=%.1fMB dev_loaded=%s main_script=%s" % [
		"baseline" if _args.has("--pf88-baseline") else "new", boot_s, rows.size(), float(dl["kb"]), int(co[2]) + int(lv[2]) + int(dv[2]),
		co[0], co[1], lv[0], lv[1], dv[0], dv[1], float(d1["static"]) - float(d0["static"]), dl["static"], dl["peak"],
		str(ResourceLoader.has_cached(DEV)), main_scr])


func _push(d: Dictionary, k: String, v: String) -> void:
	if not d.has(k):
		d[k] = []
	if not (d[k] as Array).has(v):
		(d[k] as Array).append(v)


func _brief(a: Array) -> String:
	if a.is_empty():
		return "-"
	var out := PackedStringArray()
	for i in mini(4, a.size()):
		out.append(String(a[i]).trim_prefix("res://").trim_prefix("scripts/"))
	return ", ".join(out) + ("（+%d）" % (a.size() - 4) if a.size() > 4 else "")


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF88 RESULT ", msg)
	quit()
