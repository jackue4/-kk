extends SceneTree
## 通过命令行读取当次房间桥录制，避免把本机夹具或用户目录编进模拟包。
const Probe := preload("res://_tasks/sim_test/sv22_room.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not FileAccess.file_exists(args[0]):
		quit(2)
		return
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not rows is Array:
		quit(2)
		return
	var report := Probe.replay(rows)
	print("SV22 ", JSON.stringify(report))
	quit(0 if report.valid else 1)
