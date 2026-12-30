extends SceneTree
## NQ-01 新手任务 · 存档小测（无界面，几秒）。用单独的测试档，不碰真存档：
##   <Godot console> --headless --path . -s res://_tasks/newbie/store_test.gd
## 故意不写 class_name。

const PATH := "user://nq_store_test.json"

var P: GDScript
var Q: GDScript
var bad := 0


func ok(c: bool, nm: String, txt := "") -> void:
	print("[nqs] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		bad += 1


## 换成一份刚从硬盘读出来的档
func reload() -> void:
	P.set("_d", {})
	P.call("data")


func wipe() -> void:
	for f: String in [PATH, PATH + ".bak", PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	reload()


func _init() -> void:
	P = load("res://scripts/raid_profile.gd")
	Q = load("res://scripts/quest/qs_store.gd")
	P.set("path_override", PATH)
	# 新号
	wipe()
	ok(Q.call("active") and Q.call("cur") == "1-1", "新号从 1-1 开始", str(Q.call("cur")))
	# 做到一半退出，再进来接着
	Q.call("mark_done", "1-1")
	Q.call("set_cur", "2-6")
	Q.call("mark_seen", "attack")
	Q.call("mark_life", "bag")
	reload()
	ok(Q.call("cur") == "2-6" and Q.call("seen", "attack") and int(Q.call("life", "bag")) == 1 and Q.call("chapter") == 2, "退出再进：接着 2-6", str(Q.call("data")))
	# 全部跳过
	var lv0 := int(P.call("lv"))
	Q.call("skip_all")
	reload()
	ok(not Q.call("active") and int(P.call("lv")) == lv0, "全部跳过以后不再出现，等级没动")
	# 老号：没有 quest 这一项，打过几局
	for c: Array in [["打过一局", 1, 1], ["12 级", 0, 12]]:
		wipe()
		var d: Dictionary = P.call("data")
		(P.call("stats") as Dictionary)["raids"] = c[1]
		d["lv"] = c[2]
		d.erase("quest")
		P.call("save")
		reload()
		ok(not Q.call("active"), "老号不弹：" + str(c[0]), str(Q.call("cur")))
	# 任务表改过，存的 id 没了
	wipe()
	Q.call("set_cur", "9-9")
	reload()
	ok(not Q.call("active"), "旧 id 没了就当没有任务")
	for f: String in [PATH, PATH + ".bak", PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("[nqs] RESULT ", "PASS" if bad == 0 else "FAIL", " 错 ", bad)
	quit(mini(bad, 1))
