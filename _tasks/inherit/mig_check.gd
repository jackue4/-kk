extends SceneTree
## 无界面小查：v3 存档（化龙 lv30 / aw4 / cnt99 / 本命 + 单一碎片）读进来迁成 v4 后，化龙那条不能变
const Profile = preload("res://scripts/raid_profile.gd")
const Store = preload("res://scripts/inherit/inherit_store.gd")
func _init() -> void:
	var p := "user://xiuxian_profile_migcheck.json"
	Profile.path_override = p
	var d: Dictionary = Profile._fresh()
	d["inherit"] = {"v": 3, "owned": {"hualong": {"n": 120.0, "cnt": 99.0, "perm": false, "lv": 30.0, "xp": 0.0, "aw": 4.0, "new": false},
		"tayun_bu": {"n": 3.0, "cnt": 2.0, "lv": 1.0, "aw": 2.0}}, "bound": "hualong", "eq": "hualong",
		"mats": {"shougu": 99999.0, "lingjing": 99999.0, "guhun": 99999.0}, "shard": 99999.0,
		"pity": {"since_hi": 3.0, "since_top": 40.0}, "draws": 500.0, "granted": true}
	var f := FileAccess.open(p, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	Profile._d = {}
	Profile._load()
	var o: Dictionary = Store.owned("hualong")
	var bad := 0
	if not (int(o.get("lv", 0)) == 30 and int(o.get("aw", 0)) == 4 and int(o.get("cnt", 0)) == 99 and Store.equipped() == "hualong"):
		bad += 1
	print("hualong after v4: ", o, " bound=", Store.equipped(), " shards=", [Store.shards(0), Store.shards(1), Store.shards(4)], " v=", Store.data().get("v"))
	Store.data()
	Profile._load()
	var o2: Dictionary = Store.owned("hualong")
	if int(o2.get("cnt", 0)) != 99 or Store.shards(0) != Store.shards(0):
		bad += 1
	print("[mig] bad=%d" % bad)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	quit(bad)
