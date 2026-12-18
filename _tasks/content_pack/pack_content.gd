extends SceneTree
## PF-61：把 export_content.py 算好的文件表打成内容包 pck。用 Godot 自带的 PCKPacker，
## 文件布局和引擎导出的 pck 一致（格式、对齐、每项 md5），运行时 ProjectSettings.load_resource_pack 直接能挂。
## 由 export_content.py 调用；不进任何包（_tasks/ 被导出预设排除，本目录另有 .gdignore）。
##
## 用法：<godot 控制台版> --headless --path 游戏源码 -s res://_tasks/content_pack/pack_content.gd -- --jobs <任务.json>
## 任务文件：{"jobs": [{"out": "<pck 绝对路径>", "files": [["res://content/<包>/…", "<源文件绝对路径>"], …]}]}
##   - files 由 Python 侧决定（导入资源的 .import + .godot/imported/ 产物、免导入的 .tres/.tscn 原文件、pack.json），
##     这里只照单打包，不做取舍，避免两边各有一套规则；
##   - 包内路径保持 res://content/<包>/…（方案 3.1 节约定 1），导入产物保持 res://.godot/imported/…，
##     挂载后 .import 里的 remap 路径直接对得上。
##
## 为什么不用 --export-pack：它只能读 export_presets.cfg 里的预设，要为每个包临时改共享的预设文件；
## 而且导出的 pck 会带上 project.binary、uid 表，并按依赖把主包资源一起打进来，内容包会和主包重复。
##
## 末行打印「PF61 PACK ok=<bool> jobs=<n> files=<n>」，失败退出码 1。


func _initialize() -> void:
	var code: int = _run()
	quit(code)


func _run() -> int:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var jobs_path: String = ""
	for i: int in args.size():
		if args[i] == "--jobs" and i + 1 < args.size():
			jobs_path = args[i + 1]
	if jobs_path.is_empty():
		push_error("PF61 缺参数：-- --jobs <任务.json>")
		print("PF61 PACK ok=false jobs=0 files=0")
		return 1
	var text: String = FileAccess.get_file_as_string(jobs_path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get("jobs")) != TYPE_ARRAY:
		push_error("PF61 任务文件读不懂：%s" % jobs_path)
		print("PF61 PACK ok=false jobs=0 files=0")
		return 1
	var jobs: Array = (parsed as Dictionary)["jobs"]
	var total: int = 0
	for job_v: Variant in jobs:
		if typeof(job_v) != TYPE_DICTIONARY:
			push_error("PF61 任务条目不是对象")
			print("PF61 PACK ok=false jobs=%d files=%d" % [jobs.size(), total])
			return 1
		var job: Dictionary = job_v
		var out: String = str(job.get("out", ""))
		var files: Array = job.get("files", [])
		var packer: PCKPacker = PCKPacker.new()
		var err: Error = packer.pck_start(out)
		if err != OK:
			push_error("PF61 pck_start 失败（%s）：%s" % [error_string(err), out])
			print("PF61 PACK ok=false jobs=%d files=%d" % [jobs.size(), total])
			return 1
		for pair_v: Variant in files:
			var pair: Array = pair_v
			var target: String = str(pair[0])
			var source: String = str(pair[1])
			err = packer.add_file(target, source)
			if err != OK:
				push_error("PF61 add_file 失败（%s）：%s ← %s" % [error_string(err), target, source])
				print("PF61 PACK ok=false jobs=%d files=%d" % [jobs.size(), total])
				return 1
			total += 1
		err = packer.flush(false)
		if err != OK:
			push_error("PF61 flush 失败（%s）：%s" % [error_string(err), out])
			print("PF61 PACK ok=false jobs=%d files=%d" % [jobs.size(), total])
			return 1
		print("PF61 写好 %s（%d 项）" % [out, files.size()])
	print("PF61 PACK ok=true jobs=%d files=%d" % [jobs.size(), total])
	return 0
