extends SceneTree
## 逐句量房间建场：把指定函数的顶层语句前插上计时点，只改内存里的那份脚本，不动磁盘。
## 用法（窗口模式）：-s res://_tasks/perf/bs4s_line_prof.gd -- --web-tier --touch --pf182-mid --prof=scripts/city_machi/mc_build.gd#setup,_groups
## 输出每句的累计脚本时间（含它里面让帧时别人干的活，让帧少时才准）。

const Packs := preload("res://scripts/content/content.gd")
var _held: Array = []
var _sum := {}
var _last := {}
var _text := {}
var _steps: Array = []


## 计时点：结掉同一函数上一句，记下这一句
func hit(fn: String, line: int) -> void:
	var now := Time.get_ticks_usec()
	if _last.has(fn):
		var p: Array = _last[fn]
		_sum[p[0]] = int(_sum.get(p[0], 0)) + now - int(p[1])
		if int(p[2]) == Engine.get_process_frames() and now - int(p[1]) > 4000:      # 同一帧里没让过的才算单步
			_steps.append([now - int(p[1]), p[2], p[0]])
	if line < 0:
		_last.erase(fn)
	else:
		_last[fn] = ["%s:%d" % [fn, line], now, Engine.get_process_frames()]


func _initialize() -> void:
	_run.call_deferred()


func _instrument(spec: String) -> void:
	var path := "res://" + spec.get_slice("#", 0)
	var funcs := spec.get_slice("#", 1).split(",")
	var out := PackedStringArray()
	var fn := ""
	var depth := 0
	var n := 0
	for line in FileAccess.get_file_as_string(path).replace("\r\n", "\n").split("\n"):
		n += 1
		if line.begins_with("func ") or line.begins_with("static func "):
			fn = line.get_slice("func ", 1).get_slice("(", 0)
			if fn not in funcs:
				fn = ""
		elif fn != "" and depth == 0 and line.begins_with("\t") and line.length() > 1 and line[1] not in ["\t", "#", "}", "]", ")"] \
				and not line.begins_with("\telse") and not line.begins_with("\telif"):
			var id := "%s/%s" % [path.get_file(), fn]
			_text["%s:%d" % [id, n]] = line.strip_edges().left(90)
			out.append("\tEngine.get_meta(\"prof\").call(\"hit\", \"%s\", %d)" % [id, n])
		if fn != "":
			for c in line.get_slice("#", 0):
				depth += 1 if c in "([{" else (-1 if c in ")]}" else 0)
		out.append(line)
	var gd := GDScript.new()
	gd.source_code = "\n".join(out)
	gd.take_over_path(path)
	print("PROF 挂上 ", spec, " ", error_string(gd.reload()))
	_held.append(gd)


func _run() -> void:
	Engine.set_meta("prof", self)
	var content := root.get_node("Content")
	if not bool(content.call("ensure", Packs.CITY_ROOM)):
		await content.call("wait_ready", Packs.CITY_ROOM)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--prof="):
			_instrument(a.trim_prefix("--prof="))
	var view: Node = (load("res://scripts/net_v2/city_view.gd") as GDScript).new()
	view.set("mobile", OS.get_cmdline_user_args().has("--web-tier"))
	root.add_child(view)
	var ok: bool = await view.call("prepare_view")
	for fn: String in _last.keys():
		hit(fn, -1)
	print("PROF 完成 ", ok)
	var keys := _sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _sum[a] > _sum[b])
	for k: String in keys:
		if _sum[k] > 1500:
			print("PROF %7.1f ms  %s  %s" % [_sum[k] / 1000.0, k, _text.get(k, "")])
	_steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for row: Array in _steps.slice(0, 25):
		print("PROF 单步 %6.1f ms  帧 %d  %s  %s" % [row[0] / 1000.0, row[1], row[2], _text.get(row[2], "")])
	quit()
