extends Node
## 2026-12-09 游戏改名「超能学院」后的存档搬家（工程名决定 user:// 目录：%APPDATA%/Godot/app_userdata/<工程名>/）。
## 挂在 project.godot 的 [autoload] 最前面：自动加载的节点在主场景之前建好，这里在 _init 里同步搬完，后面谁读档都已经在新目录了。
## 规则：只在桌面端搬（网页版的 user:// 是固定的浏览器存储，跟工程名无关）；新目录里还没有搬家记号 → 把老目录顶层的文件
## （存档 / 自检存档 / 三渲二调参 cel_tune.json 等）逐个拷过来，新目录已有的同名文件不盖；子目录（logs / shader_cache / vulkan 等缓存）不搬。
## 老目录原样留着当备份。故意不写 class_name。

const OLD_NAMES: Array[String] = ["修仙3C测试"]
const MARK := "user://.migrated_from_old_name"


func _init() -> void:
	if OS.has_feature("web"):
		# PF-182：这里是网页版最早能跑脚本的地方，后面主线程要连着编译几十秒脚本，显卡线程正好空着编大厅的着色器
		(load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("warm", "hub", 999)
		return
	if FileAccess.file_exists(MARK):
		return
	var new_dir := OS.get_user_data_dir()
	var parent := new_dir.get_base_dir()
	var moved := 0
	var from := ""
	for nm: String in OLD_NAMES:
		var old_dir := parent.path_join(nm)
		if old_dir == new_dir or not DirAccess.dir_exists_absolute(old_dir):
			continue
		var d := DirAccess.open(old_dir)
		if d == null:
			continue
		for f: String in d.get_files():
			var dst := new_dir.path_join(f)
			if FileAccess.file_exists(dst):
				continue
			if DirAccess.copy_absolute(old_dir.path_join(f), dst) == OK:
				moved += 1
		from = old_dir
		break
	var fa := FileAccess.open(MARK, FileAccess.WRITE)
	if fa != null:
		fa.store_string("%s\n%d files\n%s\n" % [from, moved, Time.get_datetime_string_from_system()])
		fa.close()
	if moved > 0:
		print("[save] 存档从 %s 搬到 %s（%d 个文件）" % [from, new_dir, moved])
