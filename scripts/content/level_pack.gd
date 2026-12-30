extends RefCounted
## 进图前统一取得内容包引用。失败时下载器自行回滚，成功后由调用方移交关卡。
## 先在大厅做必需数据校验，避免黑场之后才发现地形或碰撞缺失。

const ContentNode := preload("res://scripts/content/content.gd")
# 这几张图没有主包副本，进场前要在大厅把必需数据读进来并交给关卡。
const MAP_DATA: Dictionary[String, String] = {
	"map_tokyo_tower": "res://scripts/tokyo_tower/tt_data.gd",
	"map_nyc": "res://scripts/nyc/ny_data.gd",
	"map_sfgate": "res://scripts/sfgate/sf_data.gd",
}


# 单机大厅和独立试图入口走同一个组合，房间场景门仍只申请当前能建的基础城市。
static func local_ticket(pack: String) -> String:
	return ContentNode.CITY_LOCAL if pack == "map_shibuya" else pack


static func acquire(tree: SceneTree, pack: String, title: String, set_loading: Callable, resume_text: String) -> Callable:
	pack = local_ticket(pack)
	var content: Node = tree.root.get_node_or_null("Content")
	if content != null:
		var release_pack: Callable = Callable(content, "release").bind(pack)
		if bool(content.call("ensure", pack)):
			return release_pack
		# 远端才需要订阅，且只显示当前关卡的字节进度；桌面就绪时不让帧。
		var update: Callable = func(changed_pack: String, _stage: int, done: int, total: int) -> void:
			if changed_pack == pack and total > 0:
				var percent: int = clampi(floori(100.0 * float(done) / float(total)), 0, 100)
				set_loading.call("%s · 下载中 %d%%" % [title, percent])
		content.connect("progress", update)
		var ready: bool = bool(await content.call("wait_ready", pack))
		content.disconnect("progress", update)
		if ready:
			set_loading.call(resume_text)
			return release_pack
	var reason: String = String(content.call("get_failure", pack)) if content != null else ""
	if reason.is_empty():
		reason = "内容包未就绪"
	set_loading.call("%s · 下载失败：%s" % [title, reason])
	await tree.create_timer(1.2).timeout
	set_loading.call(resume_text)
	return Callable()


## 取包、校验、读入一次做完。失败时已提示并归还引用，返回空字典；成功后由调用方把 release 接到关卡退树。
static func open(tree: SceneTree, pack: String, title: String, set_loading: Callable) -> Dictionary:
	var release_pack: Callable = await acquire(tree, pack, title, set_loading, "")
	if not release_pack.is_valid():
		return {}
	var data := prepare(tree.root.get_node("Content"), pack)
	if data == null:
		release_pack.call()
		set_loading.call("%s数据不完整，请重试" % title)
		await tree.create_timer(1.2).timeout
		set_loading.call("")
		return {}
	return {"data": data, "release": release_pack}


## 门口按内容包状态给提示，空串表示能进。下载失败不锁门，再走进去就是重试。
static func lock_text(content: Node, pack: String, title: String) -> String:
	if content == null or not pack.begins_with("map_"):
		return ""
	var stage := int(content.call("stage", pack))
	if stage in [ContentNode.Stage.CHECK, ContentNode.Stage.DOWNLOAD, ContentNode.Stage.VERIFY, ContentNode.Stage.MOUNT]:
		return "%s · 正在准备，请稍候" % title
	# 先查路径让内容管理器认清本地或远端。远端未下载时路径也为空，只有本地缺文件和清单未收录才算没开放。
	var missing := str(content.call("file_path", pack, "data/meta.json")).is_empty()
	if (missing and not bool(content.get("_remote"))) or str(content.call("get_failure", pack)) == "内容清单未列出该包":
		return "%s · 这个版本还没有开放" % title
	return ""


static func prepare_tokyo(content: Node) -> RefCounted:
	return prepare(content, "map_tokyo_tower")


static func prepare(content: Node, pack: String) -> RefCounted:
	var desc: Dictionary = content.call("get_desc", pack)
	var required := PackedStringArray(desc.get("required", []))
	if required.is_empty():
		return null
	# 桌面调试的 ensure 只解析描述文件，没有下载阶段的逐文件校验。
	for rel: String in required:
		# 远端清单也列出已挂载的描述文件包，它不是可用 file_path 打开的数据文件。
		if rel == pack + ".pck":
			continue
		if str(content.call("file_path", pack, rel)).is_empty():
			return null
	var data := (load(MAP_DATA[pack]) as GDScript).new() as RefCounted
	return data if bool(data.call("load_all")) else null
