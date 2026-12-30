extends SceneTree
## -s res://_tasks/perf/pf112_preload.gd -- --web-tier [--pf112-raid]
## 每条链单开进程，避免另一条链已经缓存依赖。只测读脚本的时间，不含大厅、合成音效或揭幕。
## 联机只排 ENTRY_PRELOAD，旧搜打撤链另测，不能把底图烘焙算进房间入口。

var _args := OS.get_cmdline_user_args()
var _keep: Array[Resource] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := load("res://scripts/main.gd") as GDScript
	if main == null or not main.can_instantiate():
		quit(1)
		return
	var c := main.get_script_constant_map()
	var raid := _args.has("--pf112-raid")
	var paths: Array = []
	if raid:
		paths.append_array(c.PF88_RAID_PRELOAD)
	paths.append_array(c.ENTRY_PRELOAD.city)
	if raid:
		paths.append_array(c.PF88_RAID_LEVELS.city)
	var rows := []
	var cached := []
	var frame := 1
	var failed := []
	# 按主脚本实际顺序和预算让帧，打印延后以免控制台 I/O 计入下一次让帧判断。
	await process_frame
	var start := Time.get_ticks_usec()
	var total := 0
	var per_frame := [0]
	for path: String in paths:
		var name := path.get_file()
		if ResourceLoader.has_cached(path):
			cached.append(name)
			continue
		if not ResourceLoader.exists(path):
			failed.append(name)
			continue
		var used := (Time.get_ticks_usec() - start) / 1000.0
		var est := float(c.ENTRY_PRELOAD_EST_MS.get(name, c.ENTRY_PRELOAD_EST_DEFAULT_MS))
		if used >= c.ENTRY_PRELOAD_BUDGET_MS or (used > 0.5 and used + est > c.ENTRY_PRELOAD_FRAME_CAP_MS):
			await process_frame
			frame += 1
			per_frame.append(0)
			start = Time.get_ticks_usec()
		var t := Time.get_ticks_usec()
		var res: Resource = load(path)
		var us := Time.get_ticks_usec() - t
		if res == null or (res is GDScript and not res.can_instantiate()):
			failed.append(name)
		_keep.append(res)
		rows.append([frame, name, us, est])
		total += us
		per_frame[frame - 1] += us
	print("PF112 PRELOAD ", JSON.stringify({"chain": "legacy_raid" if raid else "room", "cached": cached,
		"frame_file_us_est_ms": rows, "load_us": total, "per_frame_us": per_frame, "failed": failed}))
	# 独立探针没有后续关卡接手，读数收齐便释放脚本引用，让延迟销毁在退出诊断前跑完。
	_keep.clear()
	main = null
	c = {}
	await process_frame
	await process_frame
	print("PF112 PRELOAD RESULT ", "ok" if failed.is_empty() else "FAIL ", failed)
	quit(0 if failed.is_empty() else 1)
