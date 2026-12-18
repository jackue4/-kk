extends SceneTree
## 把存档拉满（2026-12-14 用户：「将我存档所有等级开满，所有技能都有，技能等级全部满级，方便我以后测试」）。
## 用游戏自己的存档接口改（Profile / InhStore / FjStore / Gear），不手写 JSON，读档时的核对 / 迁移照常走。
## 用法（先关掉游戏，不然游戏退出时会把旧数据存回去）：
##   & "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://_tasks/dev_tools/max_save.gd
## 默认改玩家正式存档 user://xiuxian_profile.json，改之前自动备份成 xiuxian_profile.before_max_<时间>.json。
## 改哪些：
##   · 境界 / 等级：最高境界、Lv.90（MAX_LV）；兵器 / 功能解锁都是按等级开的，一起全开
##   · 上古传承：名录里每一枚都有，熟练 Lv.30、四招全觉醒、份数至少 99；装配的那枚不动
##   · 法诀：每种法术 / 修饰各 COUNT_MAX 枚、心法全有、神通全部悟得；诀链不动
##   · 装备：身上 / 仓库 / 储物戒里鉴定过的全部强化到满级（走 Gear.add_exp，副词条照常长）；储物戒扩到最大格
## 不动：灵石、材料、仓库物品、灵田、战绩、教程进度。

const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const Gear := preload("res://scripts/gear/gear.gd")

const INH_CNT := 99


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := Profile.PATH
	if not FileAccess.file_exists(path):
		printerr("[max-save] 没找到存档 %s（先正常开一次游戏）" % path)
		quit(1)
		return
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var bak := path.replace(".json", ".before_max_%s.json" % stamp)
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bak)) != OK:
		printerr("[max-save] 备份失败，不改了")
		quit(1)
		return
	print("[max-save] 已备份 → ", ProjectSettings.globalize_path(bak))
	Profile.path_override = path
	var d := Profile.data()

	# 境界 / 等级
	d["realm"] = Prog.REALMS - 1
	d["lv"] = Prog.MAX_LV
	d["xp"] = 0.0
	d["ring_cap"] = Profile.RING_MAX

	# 上古传承
	var own: Dictionary = InhStore.data()["owned"]
	var eq := str(InhStore.data().get("eq", ""))
	var bound := str(InhStore.data().get("bound", ""))
	var n_inh := 0
	for id: String in InhDefs.ids():
		var cnt := INH_CNT
		if own.get(id) is Dictionary:
			cnt = maxi(int((own[id] as Dictionary).get("cnt", 0)), INH_CNT)
		InhStore.grant(id, InhDefs.MAX_LV, 4, false, cnt)
		n_inh += 1
	InhStore.data()["eq"] = eq
	InhStore.data()["bound"] = bound

	# 法诀
	var fj: Dictionary = FjStore._node()
	var fown: Dictionary = fj["own"]
	for id: String in FjDefs.SPELLS.keys() + FjDefs.MODS.keys():
		fown[id] = FjDefs.COUNT_MAX
	for id: String in FjRules.XINFA.keys():
		FjStore.grant_xinfa(id, false)
	for id: String in FjArts.ARTS.keys():
		FjStore.learn(id, false)

	# 装备强化
	var n_gear := 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for k: String in ["gear", "stash", "ring", "carry"]:
		for it: Variant in d.get(k, []):
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "gear" and not Gear.unid(it):
				if Gear.lv(it) < Gear.max_lv(it):
					Gear.add_exp(it, 100000000, rng)
					n_gear += 1

	Profile.save()
	print("[max-save] 境界 %d / Lv.%d；传承 %d 枚 Lv.%d 全觉醒（装配 %s）；法诀 法术修饰 %d 种 ×%d、心法 %d、神通 %d；装备强化 %d 件；储物戒 %d 格" % [
			int(d["realm"]) + 1, int(d["lv"]), n_inh, InhDefs.MAX_LV, eq, FjDefs.SPELLS.size() + FjDefs.MODS.size(), FjDefs.COUNT_MAX,
			FjRules.XINFA.size(), FjArts.ARTS.size(), n_gear, int(d["ring_cap"])])
	quit(0)
