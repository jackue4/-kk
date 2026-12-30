extends Node
## 涩谷城外会刷旧金山的几种怪（city_wild.gd），模型在下面两个包里，不在涩谷的依赖里。手机和网页不许现读，
## 包没下载就没有模型（性能问题总表 R-91）。两个包一共 6 MB：进涩谷时在后台下，不拖慢进图；离开涩谷时归还。
## 只有要下载的平台才用得着，电脑直接读工程文件。

const PACKS: Array[String] = ["mob_sf_tokyo", "mob_sfgate"]
const Models := preload("res://scripts/creature_model.gd")
# 涩谷城里城外会刷的怪。包一归还模型就跟着放掉，预热（warmup.gd）又只在头一次进图摆怪，再进来还得在黑幕里读一遍
const MOBS: Array[String] = ["crystal_imp", "rune_imp", "void_apostle", "mech_gunner", "bat_void", "phantom_swift", "raptor_mech",
		"crystal_scorpion", "panther_void", "fox_void", "eye_small", "mech_hunter", "mech_claw", "ice_guard"]

var _held: Array[String] = []
var _left: Array[String] = []


## 要不要下载由内容管理器说了算：电脑上 ensure 当场就绪，留着引用也不花什么。
func _ready() -> void:
	set_process(false)
	var content := get_node_or_null("/root/Content")
	if content == null:
		return
	if get_parent().get("mobile") == true:
		_left = MOBS.duplicate()
		set_process(true)
	# 下载失败的票内容管理器自己退掉，当场从手里划掉。等退场再问失败原因就晚了：别的图可能已经重新拿了同一个包，会把人家的还掉
	content.connect("failed", _lost)
	for pack: String in PACKS:
		_held.append(pack)
		content.call("ensure", pack)


## 手机：趁黑幕还盖着一帧读一种，包没到的往后排。揭幕时还没轮到的不读了，留到它出场
func _process(_dt: float) -> void:
	var host := get_tree().current_scene
	if _left.is_empty() or host == null or host.get("_switching") != true:
		set_process(false)
		return
	var content := get_node("/root/Content")
	for key: String in _left:
		if bool(content.call("is_ready", Models.MODEL_PACK[key])):
			_left.erase(key)
			var box := Node3D.new()
			box.visible = false
			add_child(box)
			Models.place(key, box)
			box.queue_free()
			return


## 两个包都到了没有。预热靠它决定要不要顺带把这几种怪也摆一遍
static func ready_now(tree: SceneTree) -> bool:
	var content := tree.root.get_node_or_null("Content")
	if content == null:
		return false
	for pack: String in PACKS:
		if not bool(content.call("is_ready", pack)):
			return false
	return true


func _exit_tree() -> void:
	var content := get_node_or_null("/root/Content")
	if content == null:
		return
	if content.is_connected("failed", _lost):
		content.disconnect("failed", _lost)
	for pack: String in _held:
		content.call("release", pack)
	_held.clear()


func _lost(pack: String, _reason: String) -> void:
	_held.erase(pack)
