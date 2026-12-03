extends SceneTree
## 万仙乱斗：把录招的几份输出（_shots/brawl/clips_*.res）合成 scripts/brawl/brawl_clips.res（片段按传承 id + 招式名去重，后来的覆盖先来的）。
## 跑法：Godot --headless --path . --script res://_tasks/brawl/merge_clips.gd

const SRC_DIR := "res://_shots/brawl"
const OUT := "res://scripts/brawl/brawl_clips.res"


func _init() -> void:
	var by := {}
	var order: Array = []
	var d := DirAccess.open(SRC_DIR)
	if d == null:
		print("[merge] 没有 %s" % SRC_DIR)
		quit(1)
		return
	var files: Array = []
	for f: String in d.get_files():
		if f.begins_with("clips_") and f.ends_with(".res"):
			files.append(f)
	files.sort()
	for f: String in files:
		var r: Resource = ResourceLoader.load(SRC_DIR + "/" + f, "", ResourceLoader.CACHE_MODE_IGNORE)
		if r == null or not r.has_meta("clips"):
			print("[merge] %s 读不出来" % f)
			continue
		var n := 0
		for c: Dictionary in r.get_meta("clips"):
			var key := "%s/%s" % [c["id"], c["act"]]
			if not by.has(key):
				order.append(key)
			by[key] = c
			n += 1
		print("[merge] %s：%d 段" % [f, n])
	var out: Array = []
	var ids := {}
	for k: String in order:
		out.append(by[k])
		ids[str((by[k] as Dictionary)["id"])] = true
	var res := Resource.new()
	res.set_meta("clips", out)
	var err := ResourceSaver.save(res, OUT, ResourceSaver.FLAG_COMPRESS)
	print("[merge] %d 段（%d 枚传承）→ %s（%s）" % [out.size(), ids.size(), OUT, error_string(err)])
	quit(0 if err == OK else 1)
