extends SceneTree
## 给负责人试玩装备系统备一份「试玩存档」（不碰正式档——H 盘 RPG 工程和 D 盘老工程共用「超能学院」的 user:// 目录，
## 正式档一读进新代码就会把老法宝迁成新装备，老工程再读会不认识）：
##   godot --headless --path . -s res://_tasks/gear/gear_try_save.gd -- --profile-tag=try --keep-profile
## 然后开游戏：godot --path . -- --profile-tag=try --keep-profile --max-lv
## 内容：满级；身上 4 件突击传说（+20）+ 1 件精良护目镜；仓库里未鉴定的稀有 / 史诗 / 传说各几件、几件普通 / 精良当强化材料、
## 一件鉴定好的史诗刃舞核心；能晶 / 灵石 20 万。

const Gear := preload("res://scripts/gear/gear.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")


func _init() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 20261210
	var d := Profile.data()
	d["realm"] = Prog.REALMS - 1
	d["lv"] = Prog.MAX_LV
	d["xp"] = 0.0
	d["lingshi"] = 200000
	var ilv := int(d["lv"])
	d["gear"] = []
	for sl: String in ["badge", "glove", "watch", "core"]:
		var it := Gear.make_identified(4, sl, "assault", ilv, r)
		Gear.add_exp(it, 999999, r)
		(d["gear"] as Array).append(it)
	(d["gear"] as Array).append(Gear.make_identified(1, "goggle", "", ilv, r))
	var st: Array = []
	for q: int in [2, 2, 3, 3, 4]:
		st.append(Gear.make(q, "", "", ilv, false, r))
	var blade := Gear.make_identified(3, "core", "bladedance", ilv, r)
	Gear.add_exp(blade, 6000, r)
	st.append(blade)
	for q: int in [0, 0, 1, 1, 1]:
		st.append(Gear.make_identified(q, "", "", ilv, r))
	d["stash"] = st
	d["carry"] = []
	d["ring"] = []
	d["live"] = null
	Profile._tidy_worn()
	Profile.save()
	print("[gear-try] 试玩存档已写：%s　身上 %d 件　仓库 %d 件" % [Profile._path(), Profile.gear().size(), Profile.stash().size()])
	quit(0)
