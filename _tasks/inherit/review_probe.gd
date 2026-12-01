extends SceneTree
## 审查用的小探针（逻辑 + 经济那一份审查写的，不改游戏文件）：
##   Godot --headless --path . -s res://_tasks/inherit/review_probe.gd
## 存读档走 user://xiuxian_profile_inhprobe.json（Profile.path_override），跑完删掉，不碰玩家的档。
## 看：① 新手见面礼的那 1 个古魂在「一键放入」十连里是不是加持在了本来就保底天阶的第一抽上（白放）；
##     ② 天阶保底那一抽（since_hi = 19）放了古魂是不是也白放；③ 十连保底和加持叠在一起的情况。

const Profile := preload("res://scripts/raid_profile.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const P := "user://xiuxian_profile_inhprobe.json"


func _init() -> void:
	Profile.path_override = P
	Store.autosave = false
	Store.seed_rng(7)
	# ① 新档：见面礼 80 / 20 / 1，一键放入 = 10 抽 + 1 个古魂
	Profile._d = Profile._fresh()
	var mx := Store.draw_max()
	var bx := Store.boost_avail()
	var res := Store.draw(mx, bx)
	var r0: Dictionary = res[0]
	print("[probe] 新档一键放入：%d 抽 + 古魂 %d；第 1 抽 boosted=%s pity=%s tier=%d（首抽本来就必出天阶以上 → 这个古魂白放）" % [
			mx, bx, str(r0["boosted"]), str(r0["pity"]), int(r0["tier"])])
	print("[probe] 古魂剩 %d" % Store.mat("guhun"))
	# ② 天阶保底那一抽放古魂
	var h := Store.data()
	(h["pity"] as Dictionary)["since_hi"] = Defs.PITY_HI - 1
	Store.add_mats({"shougu": 8, "lingjing": 2, "guhun": 1}, false)
	var p_plain: Array = Store._dist(false, Defs.PITY_HI, 1, false, 0)["p"]
	var p_boost: Array = Store._dist(true, Defs.PITY_HI, 1, false, 0)["p"]
	print("[probe] 天阶保底那一抽：不加持 %s / 加持 %s（一样 → 加持白放）" % [str(p_plain), str(p_boost)])
	# ③ 平时一抽加持 vs 不加持（对照）
	print("[probe] 平时：不加持 %s / 加持 %s" % [str(Store._dist(false, 1, 1, false, 0)["p"]), str(Store._dist(true, 1, 1, false, 0)["p"])])
	# 收尾
	Profile._d = {}
	Profile.path_override = ""
	if FileAccess.file_exists(P):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(P))
	quit(0)
