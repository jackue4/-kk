extends SceneTree
## 用实际入口和内容管理器验证断点恢复，避免用本地文件掩盖远端缺包。
const Packs := preload("res://scripts/content/level_pack.gd")
const SfModels := preload("res://scripts/sfgate/sf_models.gd")

var pack := "map_tokyo_tower"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):
			pack = arg.trim_prefix("--pack=")
	# 单脚本语法检查无法覆盖场景门动态加载的派生类。
	var view := load("res://scripts/net_v2/tokyo_view.gd") as GDScript
	if view == null or not view.can_instantiate():
		quit(5)
		return
	var content := root.get_node("Content")
	var remote := OS.get_cmdline_user_args().has("--content-download")
	if remote:
		content.call("_configure")
		content.get("_download").set("disk_cache_root", OS.get_cmdline_user_args()[-1])
	var message := func(_text: String) -> void: pass
	if remote:
		var failed := await Packs.acquire(self, pack, pack, message, "")
		if failed.is_valid() or content.call("refcount", pack) != 0:
			quit(1)
			return
	for i in 2:
		var release := await Packs.acquire(self, pack, pack, message, "")
		if not release.is_valid() or content.call("refcount", pack) != 1:
			print(content.call("get_failure", pack))
			quit(2)
			return
		var level := _level(view, content)
		if level == null:
			quit(3)
			return
		# 关卡实际走退树信号，手调 release 会漏掉信号失效与重复归还。
		level.tree_exited.connect(release, CONNECT_ONE_SHOT)
		root.add_child(level)
		level.free()
		if content.call("refcount", pack) != 0 or (remote and content.call("file_path", pack, "data/meta.json") != ""):
			quit(4)
			return
	print("PF108_OK pack=", pack, " remote=", remote)
	quit(0)


## 只验读包和引用归还。纽约、旧金山整关建场由各自的测试场景自检覆盖，这里用空节点代替关卡退树。
func _level(view: GDScript, content: Node) -> Node3D:
	if pack == "map_tokyo_tower":
		var tokyo := view.call("create_view", content) as Node3D
		return tokyo if tokyo != null and tokyo.get("data").get("col_s").size() == 2097152 else null
	var data := Packs.prepare(content, pack)
	if data == null:
		return null
	if pack == "map_nyc" and int(data.call("box_count")) == 0:
		return null
	if pack == "map_sfgate":
		# 道具库有静态缓存，每轮都要重新从当前包读到，离场后不能留旧表。
		var found := not SfModels.names().is_empty()
		SfModels.release()
		if not found:
			return null
	var level := Node3D.new()
	level.set_meta("data", data)
	return level
