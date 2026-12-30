extends SceneTree
## 离线生成共享表和黄金用例，源数值直接来自游戏定义及公式。

const CS := preload("res://scripts/combat_stats.gd")
const Prog := preload("res://scripts/progression.gd")
const Data := preload("res://scripts/raid_data.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const RaidManager := preload("res://scripts/raid_manager.gd")
# 旧大世界已移除。离线只调用两张现役地图的分圈规则，真实地形和点表由地图包提供。
const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const SfGeo := preload("res://scripts/sf_raid/sf_raid_geo.gd")
const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")
# 离线只读现役晶渊巨像与遗藏规则，避免各端抄写阶段血线及掉落次数。
const Crystal := preload("res://scripts/city_boss/cb_boss.gd")
const CrystalDirector := preload("res://scripts/city_boss/cb_director.gd")
const EventLoot := preload("res://scripts/raid_kit/rk_loot.gd")
const GearDefs := preload("res://scripts/gear/gear_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
# 价格、上限和掉落概率只有这一张客户端表，服务端按它对照自己的副本。
const Econ := preload("res://scripts/economy/econ_rules.gd")
const ZONE_SAMPLES := {
	# 主城三圈、三区与七个野外区域各保留一个可独立重算的出生点。
	"city": [Vector2(800, 0), Vector2(450, 0), Vector2(180, 0),
		Vector2(-720, -720), Vector2(720, -600), Vector2(-720, 600),
		Vector2(0, 1085), Vector2(1015, 0), Vector2(-1015, 0), Vector2(0, -1315),
		Vector2(-1315, 0), Vector2(-1232, -1372), Vector2(-530, 1575)],
	"sfgate": [Vector2(0, 2450), Vector2(0, 1100), Vector2(-180, -1000)],
}
const Mob := preload("res://scripts/raid_mob.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
# 账号规则从现役脚本读取，避免另存一份会漂移的概率和解锁等级。
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Unlocks := preload("res://scripts/unlocks.gd")
# PF-138 武器经验曲线与技能开放等级，服务端按它入账和拦技能。
const WX := preload("res://scripts/weapon_xp/wx.gd")
const WxSkill := preload("res://scripts/weapon_xp/wx_skill.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const ZeusModules := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Ground := preload("res://scripts/player_melee.gd")
const Air := preload("res://scripts/air_melee.gd")
const OUT := "res://_tasks/net_shared/out"
# 怪物表改为现役地图的种类与圈层，旧字段无法表达分圈倍率。
const SCHEMA_VERSION := 2
const VERSION_FILE := "data_version.txt"
## 只有运行时数据表参与 dataVersion 哈希（2026-12-10 联机二次审查 R2-05）。黄金用例和源码定位清单
## （skill_inline_inventory.json，含行号）只供构建检查与一致性测试；改注释、挪代码行不该让两端握手拒连。
const VERSIONED_TABLES: Array[String] = ["boss.json", "damage_params.json", "draw.json", "economy.json", "gear.json", "monsters.json", "progression.json", "raid.json", "realms.json", "skills.json", "unlocks.json"]
const NUMBER := "([0-9]+(?:\\.[0-9]+)?)"
const REALM_FIELDS := [
	"name", "mode", "swords", "speed", "boost", "rise", "ceiling", "blink", "blink_spd",
	"atk_cd", "range", "dmg", "chain", "mp", "volley", "art",
]


class OfflinePlayer extends Player:
	# 让原飞行和受击方法可用，同时跳过 _ready 的模型、技能和存档初始化。
	func _ready() -> void:
		pass

	func _process(_dt: float) -> void:
		pass

	func _fly_basis() -> Basis:
		return Basis.IDENTITY


class OfflineMob extends "res://scripts/raid_mob.gd":
	# 要调用真实的体型初始化和 hit_radius，但离线无需创建模型与材质。
	func _build() -> void:
		pass


class OfflineCrystal extends "res://scripts/city_boss/cb_boss.gd":
	# 离线只要 add_part 的真实参数。跳过骨骼与转阶段演出，避免加载模型、播放音效和结算奖励。
	func _off(_key: String, _bone: String, _skel_off: Vector3) -> void:
		pass

	func _shift(to: int) -> void:
		phase = to

	func _die() -> void:
		state = S.DEAD


class OfflineClock extends "res://scripts/raid_manager.gd":
	# 只跑原轮换、裂隙时序。注入固定的房间秒数，不读墙钟，不建模型或访问真实地形。
	var probe_time := 0.0
	var rift_seconds := 0.0

	func world_t() -> float:
		return probe_time

	func _world_map() -> bool:
		return true

	func _room_seed() -> int:
		return WorldClock.map_seed(map_id)

	func _build_extract(_pos: Vector3, _active: bool, _beam_col := Color.WHITE) -> Node3D:
		return null

	func _open_rift(_k := 0, secs := RIFT_LEN) -> void:
		_rift_on = true
		rift_seconds = secs

	func _close_rift() -> void:
		_rift_on = false
		rift_seconds = 0.0


class OfflineLevel extends Node3D:
	# 旧金山构造时读取关卡数据。分圈只用坐标，故意不装入地形或模拟可通行性。
	var data = null
	# 现役地图通过非空海岸对象启用城外规则。这里不读烘焙几何，避免数值版本绑定地形文件。
	var coast := CityGeo.Wild.CoData.new()


var _maps := {}
var _player: OfflinePlayer
var _raid: RaidManager
var errors := PackedStringArray()
var _added_actions := PackedStringArray()


func _initialize() -> void:
	# SceneTree 的根节点进树后才运行夹具，避免全局坐标和 move_and_slide 访问未入树的身体。
	_export.call_deferred()


func _export() -> void:
	var started := Time.get_ticks_usec()
	var files := build_files()
	if files.is_empty() or not write_files(files):
		for message: String in errors:
			printerr("PF44 ", message)
		quit(1)
		return
	var size := 0
	for content: PackedByteArray in files.values():
		size += content.size()
	print("PF44 EXPORT data_version=%s files=%d bytes=%d elapsed_ms=%.3f" % [
		files[VERSION_FILE].get_string_from_utf8().strip_edges(), files.size(), size,
		(Time.get_ticks_usec() - started) / 1000.0,
	])
	quit()


func build_files() -> Dictionary:
	errors.clear()
	open_fixtures()
	var payloads := {
		"raid.json": _raid_rules(),
		"boss.json": _boss_rules(),
		"golden/raid.json": {"cases": _raid_cases()},
		"progression.json": _progression(),
		"gear.json": _gear_rules(),
		"economy.json": _constants(Econ, ["ECON", "VEHICLES", "SWORD_SKINS", "COPIES", "SHARDS", "VALID_EXIT"]),
		"unlocks.json": _unlock_rules(),
		"draw.json": _draw_rules(),
		"golden/account.json": {"cases": _account_cases()},
		"realms.json": _realms(),
		"monsters.json": _monsters(),
		"damage_params.json": _damage_params(),
		"golden/damage.json": {"cases": _damage_cases()},
		"golden/speed.json": {"cases": _speed_cases()},
		"golden/monsters.json": {"cases": _monster_cases()},
	}
	var skills := _skills()
	payloads["skills.json"] = {"rows": skills["rows"]}
	payloads["skill_inline_inventory.json"] = _inventory(skills["kits"])
	# 源码变动只触发重导检查，改注释、挪行号不应改变入房版本。
	payloads["sources.json"] = _sources(skills["rows"], payloads["skill_inline_inventory.json"]["scannedFiles"])
	close_fixtures()
	# 脚本调用中断时引擎可能返回空字典并继续执行，不能给空表或空期望签版本。
	for name: String in payloads:
		var value: Dictionary = payloads[name]
		if value.is_empty() or (value.has("rows") and value["rows"].is_empty()):
			errors.append("空表：" + name)
		if name.begins_with("golden/"):
			if value["cases"].is_empty():
				errors.append("空用例：" + name)
			for item: Dictionary in value["cases"]:
				if item["expected"].is_empty():
					errors.append("缺失期望值：" + name)
					break
	if not errors.is_empty():
		return {}

	var version := version_of(payloads)
	if version.is_empty():
		return {}
	var files := {}
	for path: String in payloads:
		var body: Dictionary = payloads[path]
		body["dataVersion"] = version
		files[path] = (encode_json(body).replace("\n", "\r\n") + "\r\n").to_utf8_buffer()
	files[VERSION_FILE] = (version + "\r\n").to_utf8_buffer()
	return files


func version_of(payloads: Dictionary) -> String:
	# 单独计算版本，方便自检验证运行时表和测试向量的边界。
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		errors.append("无法初始化 SHA-256")
		return ""
	for body: Dictionary in payloads.values():
		body["schemaVersion"] = SCHEMA_VERSION
	# 路径也计入哈希，以便发现同内容换表。白名单按字典序排列。
	for path: String in VERSIONED_TABLES:
		var chunk := "%s\n%s\n" % [path, encode_json(payloads[path])]
		if hash.update(chunk.to_utf8_buffer()) != OK:
			errors.append("SHA-256 更新失败：" + path)
			return ""
	return hash.finish().hex_encode().left(16)


# 新飞行已取消分段点火。第一批仍要回放旧服预算，冻结原三档，不能把加力冲量当成分段倍率。
const SAMPLE_CAPS := [0.42, 0.7, 1.0]
const SAMPLE_KICK := 1.15
const FlightTune := preload("res://scripts/flight/fl_tune.gd")


func _sources(skills: Dictionary, scanned: Dictionary) -> Dictionary:
	# 通过脚本资源读取基类，避免把反射方法当成首领类的静态函数。
	var crystal_script: Script = Crystal
	# 基类时间表和飞行控制已移出原脚本，变更也须触发重导。
	var paths := {"scripts/boss_kit/bk_event.gd": true, "scripts/flight/fl_ctl.gd": true,
		"scripts/flight/fl_tune.gd": true}
	for script: Script in [CS, Prog, Data, ExMobs, RaidManager, RkGeo, RkGeo.Rules, CityGeo, SfGeo,
			# 三区和城外由独立脚本提供，城内文件不变也必须触发来源复核。
			CityGeo.CeZones, CityGeo.Wild, CityGeo.Wild.CoData,
			Gear, GearDefs, Econ, Mob, Player, Ground, Air, Realm, HeroDefs, HeroDefs.DefZhenyue,
			HeroDefs.DefCanghong, InhDefs, InhStore, Unlocks, WX, WxSkill, FjDefs, ZeusModules,
			RaidManager.Search, RaidManager.Items, RaidManager.WorldClock, EventLoot, Crystal,
			crystal_script.get_base_script(), Crystal.BkPart, CrystalDirector]:
		paths[_relative(_source_path(script))] = true
	for row: Dictionary in skills.values():
		paths[row["source"]] = true
	for path: String in scanned:
		paths[path] = true
	var hashes := {}
	for path: String in paths:
		var source := FileAccess.get_file_as_string("res://" + path)
		if source.is_empty():
			errors.append("共享表依赖缺失：" + path)
		# 各平台检出行尾不同，和服务端统一按 UTF-8、LF 计算。
		hashes[path] = source.replace("\r\n", "\n").sha256_text()
	return {"sha256": hashes, "tables": VERSIONED_TABLES}


static func encode_json(value: Variant, depth := 0) -> String:
	# 使用 JSON 转义键和字符串，自己控制浮点小数位，以兼容变更比较与跨语言存档。
	match typeof(value):
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort()
			var pairs := PackedStringArray()
			for key: String in keys:
				pairs.append("%s:%s" % [JSON.stringify(key), encode_json(value[key], depth + 1)])
			return "{\n  %s\n}" % ",\n  ".join(pairs) if depth == 0 else "{" + ",".join(pairs) + "}"
		TYPE_ARRAY:
			var items := PackedStringArray()
			for item: Variant in value:
				items.append(encode_json(item, depth + 1))
			if depth == 1 and not items.is_empty():
				return "[\n    %s\n  ]" % ",\n    ".join(items)
			return "[" + ",".join(items) + "]"
		TYPE_FLOAT:
			var fixed := "%.9f" % float(value)
			return "0.000000000" if fixed == "-0.000000000" else fixed
		_:
			return JSON.stringify(value)


func write_files(files: Dictionary) -> bool:
	for path: String in files:
		var target := OUT.path_join(path)
		var err := DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if err != OK:
			errors.append("无法创建目录：%s（%d）" % [target.get_base_dir(), err])
			return false
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			errors.append("无法写入：%s（%d）" % [target, FileAccess.get_open_error()])
			return false
		file.store_buffer(files[path])
		file.flush()
		err = file.get_error()
		file.close()
		if err != OK:
			errors.append("写入失败：%s（%d）" % [target, err])
			return false
	return true


func open_fixtures() -> void:
	# 单跑 SceneTree 脚本不会走主场景的按键注册，只补原飞行入口读取的动作。
	for action: String in ["move_left", "move_right", "move_forward", "move_back", "jump"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			_added_actions.append(action)
	_player = OfflinePlayer.new()
	_player.visual = Node3D.new()
	_player.add_child(_player.visual)
	root.add_child(_player)
	# 受击入口只需要这些组件的状态。夹具保持脱离场景以免触发游戏初始化。
	_player.melee = Ground.new()
	_player.air = Air.new()
	_player.caster = Player.AirCaster.new()
	_player.ult = Player.GateArray.new()
	_player.melee.player = _player
	_player.air.player = _player
	_raid = RaidManager.new()
	_raid.level = OfflineLevel.new()
	_raid.add_child(_raid.level)
	_raid.player = _player
	_maps = {"city": CityGeo.new(_raid.level), "sfgate": SfGeo.new(_raid.level)}
	_raid._mob_root = Node3D.new()
	_raid.add_child(_raid._mob_root)


func close_fixtures() -> void:
	for action: String in _added_actions:
		InputMap.erase_action(action)
	_added_actions.clear()
	_maps.clear()
	_raid.free()
	_player.ult.free()
	_player.caster.free()
	_player.air.free()
	_player.melee.free()
	_player.free()


# 只导出当前等级和账号规则。旧档迁移、界面脚本和平台判断不在离线工具里执行。
func _constants(source: Script, names: Array) -> Dictionary:
	var definitions := source.get_script_constant_map()
	var result := {}
	for key: String in names:
		if not definitions.has(key):
			errors.append("缺少规则字段：" + _source_path(source) + " " + key)
			continue
		result[key] = definitions[key]
	return result


func _progression() -> Dictionary:
	# 离线修为只保留源表，后续是否结算和以哪个时钟为准不由导出工具决定。
	return _constants(Prog, [
		"LV_PER_REALM", "REALMS", "MAX_LV", "RANK_XP", "XP_STEP", "XP_SCALE",
		"DEPTH_LV", "REGION_REALM_MAX", "REGION_TAG_BAND", "DEPTH_LUCK",
		"KILL_BASE", "KILL_G", "KILL_CAP_N", "REALM_MOB_LV", "REALM_REGION", "SUPPRESS_DMG", "SUPPRESS_GAIN",
		"OFFLINE_XP", "OFFLINE_CAP_H", "OFFLINE_MIN_S",
	])


func _gear_rules() -> Dictionary:
	# 套装原始颜色不是 JSON 标量，复制后再转 RGBA 十六进制，避免污染游戏常量。
	var source: Script = GearDefs
	var rules := _constants(source, source.get_script_constant_map().keys()).duplicate(true)
	for id: String in GearDefs.SET_IDS:
		var row: Dictionary = rules["SETS"][id]
		var color: Color = row["col"]
		row["col"] = color.to_html(true)
	# 规范编码会给字典键排序，额外保留抽取时的权重顺序，才能按相同随机样本还原。
	var order := {}
	for slot: String in GearDefs.SLOTS:
		order[slot] = GearDefs.MAIN_W[slot].keys()
	rules["mainOrder"] = order
	rules["subOrder"] = GearDefs.SUB_W.keys()
	rules["GV"] = Gear.GV
	return rules


func _unlock_rules() -> Dictionary:
	# 只取开放表与门槛，不触发新号初始化、试用消耗或网页默认授予。
	var rules := _constants(Unlocks, ["LIST", "DOCK", "TIER_ID", "TRIAL_ID", "TIP_MAX"])
	# PF-138：技能二～四按武器等级开放，曲线与开放等级都由服务端照抄。
	var wx := _constants(WX, ["MAX_LV", "XP_BASE", "XP_GROWTH", "EXP_K", "BOSS_MULT", "SUPPRESS_MULT"])
	wx["UNLOCK"] = WxSkill.UNLOCK
	rules["WX"] = wx
	# JC-069：测试赠送没有生产入口，正式共享表只保留玩法门槛与教学数据。
	return rules


func _draw_rules() -> Dictionary:
	var rules := _constants(InhDefs, [
		"ODDS", "DRAW_TOP", "PITY_HI", "PITY_TOP", "SOFT_TOP", "SOFT_STEP", "TEN", "TEN_MIN_TIER",
		"FIRST_MIN_TIER", "PULL_PRICE", "RATE_UP", "MAX_CNT", "AWAKEN", "COPY_XP",
	])
	# 只有已开放的传承进池，顺序跟名录走。
	var pools := []
	for tier in InhDefs.ODDS.size():
		var ids := InhDefs.released_ids(tier)
		if ids.is_empty():
			errors.append("启灵品阶缺少候选：" + str(tier))
		pools.append(ids)
	rules["pools"] = pools
	return rules


func _account_cases() -> Array:
	var inputs := []
	# 大额修为写成 JSON 小数再读回可能差一个浮点刻度。两端按本级需求减去整数余量，仍精确判定升不升级。
	# 武器经验使用独立曲线，覆盖整个升级区间和怪物系数为零、压制、首领组合。
	for lv in range(1, WX.MAX_LV + 1):
		inputs.append({"kind": "wx_need", "lv": lv})
	for xp in [0.0, 0.9, 1.0, 2.4, 3.0, 9.0, 14.0]:
		for boss in [true, false]:
			for suppressed in [true, false]:
				inputs.append({"kind": "wx_gain", "xp": xp, "boss": boss, "suppressed": suppressed})
	for lv in range(1, Prog.MAX_LV + 1):
		for grant in [0, 1, 2]:
			inputs.append({"kind": "level", "lv": lv, "remaining": 1, "grant": grant})
	for q in GearDefs.Q_MAX_LV.size():
		for boss in [false, true]:
			inputs.append({"kind": "gear", "q": q, "boss": boss, "seed": 44000 + q})
	for tier in Prog.REALMS:
		for bonus in [0.0, GearDefs.SRC_ELITE_AT, GearDefs.SRC_BOSS_AT]:
			inputs.append({"kind": "drop", "tier": tier, "bonus": bonus, "seed": 44010 + tier})
	# 保底前一抽、临界抽和后一抽，并覆盖首抽、十连与更高保底相遇时的优先级。
	for top in [1, InhDefs.SOFT_TOP - 1, InhDefs.SOFT_TOP, InhDefs.SOFT_TOP + 1,
			InhDefs.PITY_TOP - 1, InhDefs.PITY_TOP, InhDefs.PITY_TOP + 1]:
		for hi in [1, InhDefs.PITY_HI - 1, InhDefs.PITY_HI, InhDefs.PITY_HI + 1]:
			for mode in ["normal", "first", "ten"]:
				inputs.append({"kind": "draw", "top": top, "hi": hi, "mode": mode})
	var cases := []
	for input: Dictionary in inputs:
		cases.append({"input": input, "expected": _account(input)})
	return cases


func _account(input: Dictionary) -> Dictionary:
	match input["kind"]:
		"wx_need":
			return {"need": WX.need(int(input["lv"]))}
		"wx_gain":
			return {"gain": WX.gain(float(input["xp"]), input["boss"], input["suppressed"])}
		"level":
			var lv := int(input["lv"])
			var tier := Prog.realm_of(lv)
			var need := int(Prog.xp_need(lv))
			var opened := []
			for row: Dictionary in Unlocks.at(lv):
				opened.append(row["id"])
			return {
				"realm": tier, "need": need, "opened": opened,
				"gain": Prog.add_xp(lv, float(need - int(input["remaining"])), float(input["grant"])),
				"insight": Prog.insight(lv, 1.0, Prog.REALM_REGION[tier]), "cap": Prog.insight_cap(tier),
			}
		"gear":
			return _gear_case(input)
		"drop":
			return _drop_case(input)
		"draw":
			var first: bool = input["mode"] == "first"
			var minimum := InhDefs.TEN_MIN_TIER if input["mode"] == "ten" else 0
			# 使用 draw 的纯概率函数，不调用实际扣星钻和写档的入口。
			return InhStore._dist(int(input["hi"]), int(input["top"]), first, minimum)
	return {}


func _gear_case(input: Dictionary) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = int(input["seed"])
	var q := int(input["q"])
	var items := []
	for slot: String in GearDefs.SLOTS:
		var item := Gear.make(q, slot, GearDefs.SET_IDS[q], Prog.MAX_LV, bool(input["boss"]), g)
		# 真实 uid 含墙钟，不能进入离线向量。鉴定与满级强化只改新建的临时字典。
		item.erase("uid")
		var cost := Gear.ident_cost(item)
		Gear.identify(item, g)
		var initial: int = item["subs"].size()
		var need := Gear.exp_to(item, Gear.max_lv(item))
		Gear.add_exp(item, need + 1, g)
		item["initial"] = initial
		item["identCost"] = cost
		items.append(item)
	return {"items": items, "stats": Gear.stats(items), "fx": Gear.fx(items)}


func _drop_case(input: Dictionary) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = int(input["seed"])
	var tier := int(input["tier"])
	var region: int = Prog.REALM_REGION[tier]
	var depth := float(Prog.REALM_MOB_LV[tier] - int(Data.REGIONS[region]["lv"])) / float(Prog.DEPTH_LV[region])
	var rolls := []
	for i in 32:
		# up 为零时首个随机数用于品质选择。记录抽样点后恢复状态，让两端独立按权重判档。
		var state := g.state
		var sample := g.randf()
		g.state = state
		var item := Gear.roll_drop(region, depth, float(input["bonus"]), g)
		rolls.append([sample, item["tier"], item["ilv"], item["set"]])
	return {"rolls": rolls}


# 读取未提成常量的字面量。只在对应函数体里匹配，源式变化时由 _number 明确报错。
func _function_body(script: Script, method: String) -> String:
	var text := FileAccess.get_file_as_string(_source_path(script)).replace("\r\n", "\n")
	return text.get_slice("func " + method + "(", 1).get_slice("\n\n", 0)


func _raid_rules() -> Dictionary:
	var maps := {}
	for key: String in _maps:
		var geo: RkGeo = _maps[key]
		var spec := geo.spec.duplicate(true)
		# 使用 fill 后实际生效的分区，矢量转成明确坐标。不调用运行时采点或访问静态点缓存。
		spec["zones"] = geo.zones
		spec["center"] = [geo.focus().x, geo.focus().y]
		spec["gates_free"] = geo.gates_free()
		spec["roomSeed"] = RaidManager.WorldClock.map_seed(key)
		if key == "city":
			# 巢穴编号和种类是规则，具体落点与地名在地图包内，不能因几何调整单独改变握手版本。
			var kinds_by_lid := []
			for lair: Array in spec["lairs"]:
				kinds_by_lid.append(lair[0])
			spec.erase("lairs")
			spec["lairKinds"] = kinds_by_lid
			var pos: Vector3 = spec["event_boss"]["at"]
			spec["event_boss"]["at"] = [pos.x, pos.y, pos.z]
		else:
			var heat := _function_body(SfGeo, "heat_at")
			var bounds := _constants(SfGeo, ["R_IN", "R_MID", "R_FAR", "MARIN_Z", "MARIN_R", "BRIDGE_Z"])
			bounds["north"] = [SfGeo.A_N.x, SfGeo.A_N.y]
			bounds["landScale"] = _number(heat, "return " + NUMBER + " \\* \\(1\\.0 - d", "南岸")
			bounds["bridgeBase"] = _number(heat, "return " + NUMBER + " \\+ [0-9.]+ \\* t", "桥头")
			bounds["bridgeScale"] = _number(heat, "return [0-9.]+ \\+ " + NUMBER + " \\* t", "桥面")
			bounds["northBase"] = _number(heat, "return " + NUMBER + " \\+ [0-9.]+ \\* clampf", "北岸起点")
			bounds["northScale"] = _number(heat, "return [0-9.]+ \\+ " + NUMBER + " \\* clampf", "北岸")
			spec["bounds"] = bounds
		maps[key] = spec
	var kinds := RaidManager.Search.KINDS.duplicate(true)
	for key: String in kinds:
		var color: Color = kinds[key]["col"]
		kinds[key]["col"] = color.to_html(true)
	var lookup := _function_body(RaidManager.Search, "_finish")
	var roll := _function_body(RaidManager.Items, "roll")
	var limits := []
	for hit: RegExMatch in RegEx.create_from_string("if k < " + NUMBER + ":").search_all(roll):
		limits.append(hit.get_string(1).to_float())
	if limits.size() != 3:
		errors.append("混合掉落分档数量变化，需重新核对")
	var clock := _constants(RaidManager, ["ROT_PERIOD", "ROT_WARN", "RIFT_PERIOD", "RIFT_PHASE", "RIFT_LEN", "EXTRACT_R"])
	var rotation := _function_body(RaidManager, "_rotate_gates")
	var rift := _function_body(RaidManager, "_open_rift")
	clock["gateStep"] = int(_number(rotation, "srng.seed = _room_seed\\(\\) \\+ " + NUMBER, "轮换种子"))
	clock["riftOffset"] = int(_number(rift, "r.seed = _room_seed\\(\\) \\+ " + NUMBER, "裂隙种子"))
	clock["riftStep"] = int(_number(rift, "r.seed = _room_seed\\(\\) \\+ [0-9]+ \\+ " + NUMBER, "裂隙周期"))
	var times := {}
	for kind: String in RaidManager.EX_KINDS:
		times[kind] = RaidManager.EX_KINDS[kind]["t"]
	clock["extractSeconds"] = times
	return {
		"maps": maps, "rules": _constants(RkGeo.Rules, ["NEAR_MOBS", "PACK", "GAP_MIN", "ELITE_RANK"]),
		"search": {"kinds": kinds, "refresh": RaidManager.Search.REFRESH,
			"herbUpgrade": _number(lookup, "ri if _rng.randf\\(\\) > " + NUMBER, "灵草升阶"),
			"extraHerb": _number(lookup, "if _rng.randf\\(\\) < " + NUMBER, "额外灵草"),
			"scavengerExtra": _number(lookup, 'has4\\(mgr.fx, "scavenger"\\) and _rng.randf\\(\\) < ' + NUMBER, "拾荒者")},
		"items": {"upperExclusive": limits, "kinds": ["tool", "gear", "mat", "herb"],
			"runeChance": _number(roll, '"rune" if rng.randf\\(\\) < ' + NUMBER, "破界符"), "tools": RaidManager.Items.TOOLS},
		"clock": clock,
	}


func _boss_rules() -> Dictionary:
	var boss := OfflineCrystal.new()
	boss._build()
	var parts := {}
	for key: String in boss.parts:
		var p: Variant = boss.parts[key]
		parts[key] = {"mult": p.mult, "ownHp": p.get_meta("own_k", 0.0)}
	# _place_parts 会写入全局坐标并要求节点进树。只读取该入口的倍率表达式，避免创建模型或注册战斗组。
	var base: Script = Crystal
	var place := _function_body(base.get_base_script(), "_place_parts")
	var down := _number(place, "\\.mult = " + NUMBER + " if state == S.DOWN", "倒地核心")
	var normal := _number(place, "if state == S.DOWN else " + NUMBER, "常态核心")
	var scale := {}
	for mode: String in ["IDLE", "DOWN", "ULT"]:
		boss.state = Crystal.S[mode]
		scale[mode] = {"dmgK": boss._dmg_k(), "core": down if mode == "DOWN" else normal}
	var hp_by_realm := []
	var chests := []
	for tier in Prog.REALMS:
		hp_by_realm.append(CS.boss_k(tier))
		chests.append(RkGeo.Rules.boss_chest(tier))
	var loot := _function_body(EventLoot, "event_boss")
	var rules := {
		"hpBase": boss.hp_base, "hpScale": Crystal.HP_K, "tier": Crystal.TIER_REALM, "phaseAt": boss.phase_at,
		"hpByRealm": hp_by_realm, "damageByRealm": CrystalDirector.DMG_BY_REALM, "parts": parts, "states": scale,
		"anchorHp": Crystal.ANCHOR_HP, "ultTime": Crystal.ULT_TIME, "chests": chests,
		"loot": {"bonus": EventLoot.BONUS, "piles": EventLoot.PILES, "radius": EventLoot.PILE_R,
			"gearMin": int(_number(loot, 'maxi\\(Gear.roll_q\\("boss".*?rng\\), ' + NUMBER, "遗藏装备")),
			"extraRounds": int(_number(loot, "for k in " + NUMBER + ":", "传承和功法轮次"))},
	}
	boss.free()
	return rules


# 生成边界两侧与边界本身。数值用真实分区计算，服务端以独立的固定坐标表核对是否漏测。
func _city_edges(points: Array) -> void:
	const WildRules := CityGeo.Wild
	var ridge: Array = WildRules.RIDGE
	var rectangles := [Rect2(ridge[0], ridge[1], ridge[2] - ridge[0], ridge[3] - ridge[1])]
	for district: Dictionary in CityGeo.CeZones.DISTRICTS:
		rectangles.append(district["rect"])
	for rect: Rect2 in rectangles:
		var c := rect.get_center()
		if not points.has(c):
			points.append(c)
		for delta: float in [-0.01, 0.0, 0.01]:
			for x: float in [rect.position.x, rect.end.x]:
				points.append(Vector2(x + delta, c.y))
			for z: float in [rect.position.y, rect.end.y]:
				points.append(Vector2(c.x, z + delta))
	var circles := [{"c": WildRules.PEAK, "r": WildRules.PEAK_R}, {"c": WildRules.ISLE, "r": WildRules.ISLE_R}]
	circles.append_array(CityGeo.CeZones.POCKETS)
	for circle: Dictionary in circles:
		var c: Vector2 = circle["c"]
		if not points.has(c):
			points.append(c)
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			for delta: float in [-0.01, 0.0, 0.01]:
				points.append(c + direction * (float(circle["r"]) + delta))
	for delta: float in [-0.01, 0.0, 0.01]:
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			points.append(direction * (WildRules.CITY + delta))
		points.append(Vector2(-WildRules.CITY - WildRules.FOOT + delta, 0))
		points.append(Vector2(0, -WildRules.CITY - WildRules.FOOT + delta))
		points.append(Vector2(-1200, WildRules.SW_Z + delta))


func _raid_cases() -> Array:
	var inputs := []
	for key: String in _maps:
		var geo: RkGeo = _maps[key]
		var points: Array = ZONE_SAMPLES[key].duplicate()
		if key == "city":
			_city_edges(points)
		# 同一套几何函数验证半径内侧、交界和外侧。旧金山还按桥头与北岸的 z 坐标切换公式。
		for delta in [-1.0, 0.0, 1.0]:
			for radius in ([CityGeo.CORE_R, CityGeo.R_IN, CityGeo.R_MID] if key == "city" else [SfGeo.R_IN, SfGeo.R_MID]):
				points.append(geo.focus() + Vector2(float(radius) + float(delta), 0.0))
			if key == "sfgate":
				points.append(Vector2(900.0, SfGeo.BRIDGE_Z + float(delta)))
				points.append(Vector2(-270.0, SfGeo.MARIN_Z + float(delta)))
			for edge in [RaidManager.ROT_PERIOD, RaidManager.RIFT_PHASE,
					RaidManager.RIFT_PHASE + RaidManager.RIFT_LEN, RaidManager.RIFT_PERIOD,
					RaidManager.RIFT_PERIOD + RaidManager.RIFT_PHASE]:
				inputs.append({"kind": "clock", "map": key, "seconds": int(float(edge) + float(delta)), "gates": 8 + CityGeo.Wild.GATES.size() if key == "city" else 8})
		for point: Vector2 in points:
			inputs.append({"kind": "zone", "map": key, "x": point.x, "z": point.y})
	for tier in Prog.REALMS:
		inputs.append({"kind": "boss", "tier": tier})
	for region in Data.REGIONS.size():
		inputs.append({"kind": "items", "region": region, "seed": 44030 + region})
	var cases := []
	for input: Dictionary in inputs:
		cases.append({"input": input, "expected": _raid_probe(input)})
	return cases


func _raid_probe(input: Dictionary) -> Dictionary:
	match input["kind"]:
		"zone":
			var geo: RkGeo = _maps[input["map"]]
			# JSON 保留九位小数，重放时还原原探针 Vector2 的单精度，避免极小坐标舍入差进入难度公式。
			var point := Vector2(float(input["x"]), float(input["z"]))
			var x := point.x
			var z := point.y
			var place := RkGeo.Rules.place(geo.level_f(x, z))
			return {"zone": geo.zone_at(x, z), "level": geo.level_at(x, z), "level_f": geo.level_f(x, z), "region": place[0], "depth": place[1],
				"bonus": geo.zone_k(Vector3(x, 0, z))["bonus"]}
		"clock":
			var raid := OfflineClock.new()
			raid.map_id = input["map"]
			raid.geo = _maps[raid.map_id]
			raid.probe_time = float(input["seconds"])
			# 合成编号只用于验证轮换，不将空坐标当作真实地图的传送阵位置。
			for i in int(input["gates"]):
				raid._extracts.append({"base": str(i), "kind": "gate", "active": false, "pos": Vector3.ZERO})
			raid._warned["rot%d" % raid._rot_k] = true
			raid._timeline()
			var active := []
			for gate: Dictionary in raid._extracts:
				active.append(gate["kind"] if gate["active"] else "")
			var result := {"round": raid._rot_k, "left": raid.rotation_left(), "active": active,
				"rift": raid._rift_on, "riftSeconds": raid.rift_seconds}
			raid.free()
			return result
		"boss":
			var tier := int(input["tier"])
			var boss := OfflineCrystal.new()
			boss._build()
			boss.setup_hp(tier)
			boss.state = Crystal.S.IDLE
			boss.visible = true
			var steps := []
			# 单次远超阶段血量，直接验证真实锁血和末阶段归零，不启动 Boss 演出。
			for i in boss.phase_at.size() + 1:
				boss.net_damage("", boss.max_hp, 0.0)
				steps.append([boss.phase, boss.hp, boss.state == Crystal.S.DEAD])
			var result := {"maxHp": boss.max_hp, "crownHp": boss.parts["crown_l"].own_max, "steps": steps,
				"damageK": CrystalDirector.DMG_BY_REALM[mini(tier, CrystalDirector.DMG_BY_REALM.size() - 1)],
				"chest": RkGeo.Rules.boss_chest(tier)}
			boss.free()
			return result
		"items":
			var g := RandomNumberGenerator.new()
			g.seed = int(input["seed"])
			var rolls := []
			for i in 64:
				var rng_state := g.state
				var sample := g.randf()
				var tool := g.randf()
				g.state = rng_state
				var item: Dictionary = RaidManager.Items.roll(int(input["region"]), 1, g)[0]
				rolls.append([sample, tool, item["kind"], item.get("use", "")])
			return {"rolls": rolls}
	return {}


func _realms() -> Dictionary:
	var rows := {}
	for tier in Realm.count():
		var d: Dictionary = Realm.LIST[tier]
		var row := {}
		for key: String in REALM_FIELDS:
			row[key] = d[key]
		row["mpUnits"] = CS.mp_max(tier)
		row["levelMin"] = tier * Prog.LV_PER_REALM + 1
		row["levelMax"] = (tier + 1) * Prog.LV_PER_REALM if tier < Realm.count() - 1 else Prog.MAX_LV
		for hero in [false, true]:
			var input := {"realm": tier, "hero": hero, "sprint": false, "surgeStage": -1}
			var normal := _speed(input)
			input["sprint"] = true
			var sprint := _speed(input)
			row["heroSpeedCaps" if hero else "speedCaps"] = {
				"cruise": normal["capMps"], "sprint": sprint["capMps"],
			}
		rows[str(tier)] = row
	return {
		"rows": rows, "heroSpeedMin": Player.HERO_SPEED_MIN,
		"burnKick": FlightTune.BURN_KICK, "surgeCaps": SAMPLE_CAPS, "surgeKick": SAMPLE_KICK,
		"airSpeed": Player.AIR_SPEED, "airSprint": Player.AIR_SPRINT,
	}


func _monsters() -> Dictionary:
	var rows := {}
	# 只保留现役两图的定义，网络编号取原表下标，不能因裁掉旧种类而重排。
	for i in ExMobs.IDS.size():
		var id := ExMobs.id_of(i)
		# 野外精英使用独立前缀，按真实定义选取，保留 ExMobs 的统一编号。
		if not (id.begins_with("city_") or id.begins_with("sf_") or ExMobs.def(id).get("field", false)):
			continue
		var num := Data.EX_BASE + i
		var key := "ex:" + id
		var d := Data.mob_def(num)
		var normal := _body(d, bool(d.get("elite_only", false)))
		var row := {
			"netId": num, "name": d["name"], "shape": d["shape"], "boss": d.get("boss", false),
			"eliteOnly": d.get("elite_only", false), "ranged": d["ranged"], "flies": normal["flies"],
			"hpMultiplier": d["hp"], "attackMultiplier": d["atk"], "size": d["size"],
			"speedMps": normal["speedMps"], "hitRadiusM": normal["hitRadiusM"],
		}
		if row["boss"]:
			# 野外精英复用首领战斗标志，但经验及刷新间隔不能套普通首领默认值。
			row["field"] = d.get("field", false)
			row["respawn"] = ExMobs.boss_respawn(id)
			row["xp_k"] = d.get("xp_k", 14.0)
		if not row["boss"]:
			var elite := _body(d, true)
			row["eliteHitRadiusM"] = elite["hitRadiusM"]
		rows[key] = row
	# 区域是等级带，和地图外中内圈不是同一个下标。保留实际填充后的倍率。
	var maps := {}
	for map_id: String in _maps:
		var geo: RkGeo = _maps[map_id]
		var zones := []
		for zone: Dictionary in geo.zones:
			zones.append({"levels": zone["lv"], "hp": zone["hp"], "attack": zone["atk"]})
		maps[map_id] = zones
	var region_levels := []
	for region: Dictionary in Data.REGIONS:
		region_levels.append(region["lv"])
	var shapes := {}
	for shape: String in Data.SHAPE_BASE:
		shapes[shape] = {"hp": Data.SHAPE_BASE[shape][0], "attack": Data.SHAPE_BASE[shape][1]}
	return {
		# 旧大世界 MOBS 不进入现行两图的编号和属性表。
		"legacyMobsIncluded": false, "maps": maps, "regionLevels": region_levels,
		"rows": rows, "shapeBase": shapes, "regionTagBands": Prog.REGION_TAG_BAND,
		"bossHpBase": Data.BOSS_HP, "bossAttackBase": Data.BOSS_DMG, "mobAttackScale": Data.MOB_DMG,
		"eliteHpScale": Data.ELITE_HP, "eliteAttackScale": Data.ELITE_DMG,
		"sizeCap": Mob.SIZE_CAP, "eliteSizeScale": Mob.ELITE_SIZE, "bossSizeScale": Mob.BOSS_SIZE,
	}


func _damage_params() -> Dictionary:
	var constants := {}
	var cs_script: Script = CS
	var declarations := cs_script.get_script_constant_map()
	for name: String in declarations:
		var v: Variant = declarations[name]
		if v is int or v is float or v is Array:
			constants[name] = v
	# 套装文案和图标会独立变化，规则只取两件数值和打怪入口的四件参数。
	var sets := {}
	for id: String in GearDefs.SET_IDS:
		sets[id] = GearDefs.SETS[id]["b2"]
	var gear_source := FileAccess.get_file_as_string(_source_path(RaidManager)).get_slice("func _gear_mult(", 1).get_slice("\nfunc ", 0)
	var bonuses := {}
	for id: String in ["assault", "ironfist", "chant", "bladedance"]:
		bonuses[id] = _number(gear_source, 'Gear\\.has4\\(fx, "' + id + '"\\)[\\s\\S]*?\\n\\s*k \\+= ' + NUMBER, id)
	var cs_source := FileAccess.get_file_as_string(_source_path(CS))
	# 这几个公式参数目前是函数里的字面量。锚点失配时停下，避免导出过期的手抄值。
	var literals := {
		"incomingDefenseWeight": _number(cs_source, NUMBER + " \\* def\\(lv\\) / \\(A_NOM", "guard_factor"),
		"outgoingDefenseWeight": _number(cs_source, NUMBER + " \\* MOB_DEF_K", "hit_factor"),
		"raidGearGuardCap": _number(cs_source, "clampf\\(guard, 0\\.0, " + NUMBER + "\\)", "to_bar"),
	}
	return {
		"constants": constants, "literals": literals, "barMax": Ground.HP_MAX,
		"levelsPerRealm": Prog.LV_PER_REALM, "criticalMode": "raid_after_gear",
		"gear": {
			"baseCritRate": GearDefs.BASE_CRIT_RATE, "baseCritDamage": GearDefs.BASE_CRIT_DMG,
			"set2": sets, "set4RaidBonus": bonuses,
			"assaultAbove": _number(gear_source, "float\\(hv\\) / float\\(hm\\) > " + NUMBER, "assault"),
			"bladedanceChance": _number(gear_source, 'has4\\(fx, "bladedance"\\).*randf\\(\\) < ' + NUMBER, "bladedance"),
		},
		"inputs": {
			"raid_hit": ["d", "realm", "lv", "gear_atk", "s_def"],
			"to_bar": ["raw", "lv", "guard", "s_atk"],
			"pvp_hit": ["raw", "my_realm", "their_realm", "gear_atk"],
			"pvp_guard": ["pts", "guard"],
			"arena_hit": ["d", "realm", "my_lv", "their_lv"],
			"arena_clamp": ["d", "used"],
			"receive_attack_fixture": ["realm", "level", "skillMultiplier", "gearGuard", "heavy"],
		},
	}


func _number(source: String, pattern: String, label: String) -> float:
	var found := RegEx.create_from_string(pattern).search(source)
	if found == null:
		errors.append("找不到公式参数：" + label)
		return 0.0
	return found.get_string(1).to_float()


func _skills() -> Dictionary:
	var rows := {}
	var kits := {}
	for id: String in HeroDefs.ids():
		# 招式名定义在各英雄脚本，汇总表只提供顺序和映射。
		var definition: Script = HeroDefs.DefZhenyue if id == "yujian" else HeroDefs.DefCanghong
		_add_skills(rows, kits, "hero:" + id, HeroDefs.def_of(id), _source_path(definition))
	for entry: Dictionary in InhDefs.ROSTER:
		var id: String = entry["id"]
		var definition := InhDefs.get_def(id)
		if not definition.is_empty() and definition.has("skills"):
			var path: String = entry["def"]
			if path.is_empty():
				path = InhDefs.conv_path(id, "def")
			_add_skills(rows, kits, "inherit:" + id, definition, path)
	# 法诀走自己的编码表，下标沿用现有顺序，避免把组件的编号误当作武器按键。
	for kind: String in ["spell", "mod"]:
		var order: Array = FjDefs.SPELL_ORDER if kind == "spell" else FjDefs.MOD_ALL
		for i in order.size():
			var id: String = order[i]
			var label: String = FjDefs.info(id)["name"]
			rows["fajue:%s:%s" % [kind, id]] = {
				"owner": "fajue:" + kind, "slot": i, "key": id, "name": label,
				"form": "base", "source": _relative(_source_path(FjDefs)),
			}
	for art in Realm.ARTS.size():
		var stages: Array = Realm.ARTS[art]["stages"]
		for i in stages.size():
			rows["realm_art:%d:%d" % [art, i]] = {
				"owner": "realm_art:%d" % art, "slot": i, "key": ["Z", "X", "C"][i],
				"name": stages[i], "form": "base", "source": _relative(_source_path(Realm)),
			}
	return {"rows": rows, "kits": kits}


func _add_skills(rows: Dictionary, kits: Dictionary, owner: String, definition: Dictionary, source: String) -> void:
	var skills: Array = definition["skills"]
	var slots := {}
	for i in skills.size():
		var row: Dictionary = skills[i]
		var key: String = row["key"]
		var id := "%s:%d" % [owner, i]
		var meta := {"owner": owner, "slot": i, "key": key, "source": _relative(source)}
		rows[id] = meta.merged({"name": row["name"], "form": "base"})
		slots[key] = [id]
		var awake: String = row.get("awake_name", "")
		if not awake.is_empty():
			rows[id + ":awake"] = meta.merged({"name": awake, "form": "awake"})
			slots[key].append(id + ":awake")
	var kit: String = definition.get("kit", "")
	if kit.is_empty():
		errors.append("已登记技能缺少 kit 路径：" + owner)
		return
	kits[kit] = {"owner": owner, "slots": slots}


func _inventory(kits: Dictionary) -> Dictionary:
	var files := kits.duplicate()
	var shared := {"owner": "shared", "slots": {}}
	files["res://scripts/kit_base.gd"] = shared
	files["res://scripts/inherit/kit_inherit.gd"] = shared
	# 苍虹现役脚本继承二代的招式实现，父脚本中的参数也会影响服务端同步。
	var sword := "res://scripts/heroes/kit_canghong3.gd"
	if kits.has(sword):
		files["res://scripts/heroes/kit_canghong2.gd"] = kits[sword]
	# 雷神技能通过模块表分发。沿用运行时的模块路径，避免只扫派发壳。
	var zeus := "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd"
	if kits.has(zeus):
		files[_source_path(ZeusModules)] = kits[zeus]
		for mod: String in ZeusModules.MODS + ["ledger"]:
			var path: String = zeus.get_base_dir().path_join(ZeusModules.SCRIPTS[mod])
			files[path] = kits[zeus]
	var paths := files.keys()
	paths.sort()
	var declaration := RegEx.create_from_string("^\\s*const\\s+([A-Z][A-Z0-9_]*)\\b")
	var function_decl := RegEx.create_from_string("^(?:static )?func\\s+(\\w+)\\(")
	var number := RegEx.create_from_string("(?<![\\w.])\\d+(?:\\.\\d+)?\\b")
	var inline := RegEx.create_from_string(
		"\"(dmg|damage|radius|reach|range|kb|width)\"\\s*:|\\b(_?[a-z0-9_]*(?:aoe|damage|hit_area|radius|blast|_hit|_dmg)[a-z0-9_]*)\\(")
	var slot := RegEx.create_from_string("^_*(?:(?:CAST|TICK|FIRE|START)_)?(A)?([EZQR])(?:_|$)")
	var rows := []
	var scanned := {}
	for path: String in paths:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("无法读取技能实现：" + path)
			continue
		var source_lines := file.get_as_text().split("\n")
		var file_rows := 0
		var info: Dictionary = files[path]
		var method := ""
		for line_index in source_lines.size():
			var line: String = source_lines[line_index].get_slice("#", 0)
			var declaration_match := declaration.search(line)
			var function_match := function_decl.search(line)
			if not line.strip_edges().is_empty() and line == line.strip_edges(true, false):
				method = function_match.get_string(1) if function_match != null else ""
			var symbol := ""
			var kind := ""
			if declaration_match != null:
				symbol = declaration_match.get_string(1)
				# 保留数值或数组候选供 PF-35 人工定位，剔除明显的表现、编号和资源引用。
				if symbol.begins_with("FX") or symbol.begins_with("META_") or line.contains("preload(") \
						or line.contains("Color(") or not (number.search(line) != null or line.strip_edges().ends_with("[")):
					continue
				kind = "constant"
			elif function_match == null and not method.is_empty() and number.search(line) != null:
				var use := inline.search(line)
				if use == null:
					continue
				var candidate := use.get_string(1) + use.get_string(2)
				symbol = "inline:" + candidate
				kind = "inline_literal"
			else:
				continue
			var slot_match := slot.search(symbol.to_upper()) if kind == "constant" else null
			if slot_match == null:
				slot_match = slot.search(method.to_upper())
			var candidates: Array = []
			if slot_match != null:
				candidates = info["slots"].get(slot_match.get_string(2), [])
				if slot_match.get_string(1) == "A" and candidates.size() == 2:
					candidates = [candidates[1]]
			# 名字无法可靠回推技能时保留到 kit 范围，避免把共享逻辑强行分配给某一招。
			rows.append({
				"file": _relative(path), "line": line_index + 1, "owner": info["owner"],
				"skillIds": candidates, "scope": "slot_candidate" if not candidates.is_empty() else "kit",
				"symbol": symbol, "kind": kind, "function": method,
			})
			file_rows += 1
		# 派发或记账模块可能只引用同套数值；显式保留零条的扫描记录。
		scanned[_relative(path)] = file_rows
	return {"rows": rows, "scannedFiles": scanned}


static func _source_path(script: Script) -> String:
	return script.resource_path


static func _relative(path: String) -> String:
	return path.trim_prefix("res://")


func _damage_cases() -> Array:
	var cases := []
	for tier in Realm.count():
		for mult in [0.35, 1.0, 2.4]:
			for heavy in [false, true]:
				var input := {
					"realm": tier, "level": tier * Prog.LV_PER_REALM + 1,
					"skillMultiplier": mult, "heavy": heavy,
					"gearGuard": 0.75 if heavy else 0.0,
					"gearAttack": 0.95 if heavy else 0.0,
					"otherRealm": clampi(tier + (2 if heavy else -1), 0, CS.MAX_REALM),
				}
				cases.append({"input": input, "expected": _damage(input)})
	return cases


func _speed_cases() -> Array:
	var cases := []
	for tier in Realm.count():
		for hero in [false, true]:
			for sprint in [false, true]:
				for stage in range(-1, SAMPLE_CAPS.size()):
					var input := {"realm": tier, "hero": hero, "sprint": sprint, "surgeStage": stage}
					cases.append({"input": input, "expected": _speed(input)})
	return cases


func _monster_cases() -> Array:
	var cases := []
	# 逐圈对照真实的等级与倍率函数。坐标只是数值探针，不是地图候选出生点。
	for map_id: String in ZONE_SAMPLES:
		var geo: RkGeo = _maps[map_id]
		var samples: Array = ZONE_SAMPLES[map_id]
		if geo.zones.size() != samples.size():
			errors.append("分圈数量变化，请更新规则探针：" + map_id)
			continue
		for zone in samples.size():
			var p: Vector2 = samples[zone]
			if geo.zone_at(p.x, p.y) != zone:
				errors.append("规则探针落错圈：" + map_id + str(zone))
			for id: String in ExMobs.IDS:
				# 野外精英与城外首领也要走真实出生函数，防止只核到了表里的倍率。
				if not id.begins_with("city_" if map_id == "city" else "sf_") and not (map_id == "city" and ExMobs.def(id).get("field", false)):
					continue
				var num := Data.ex_def(id)
				for elite in [false, true]:
					if elite and Data.mob_def(num).get("boss", false):
						continue
					var input := {"id": num, "mapId": map_id, "zone": zone, "x": p.x, "z": p.y, "elite": elite}
					cases.append({"input": input, "expected": _monster(input)})
	return cases


func evaluate(path: String, input: Dictionary) -> Dictionary:
	match path:
		"golden/raid.json":
			return _raid_probe(input)
		"golden/account.json":
			return _account(input)
		"golden/damage.json":
			return _damage(input)
		"golden/speed.json":
			return _speed(input)
		"golden/monsters.json":
			return _monster(input)
	return {}


func _damage(input: Dictionary) -> Dictionary:
	var tier := int(input["realm"])
	var lv := int(input["level"])
	var multiplier := float(input["skillMultiplier"])
	var other := int(input["otherRealm"])
	var other_lv := other * Prog.LV_PER_REALM + 1
	var gear_attack := float(input["gearAttack"])
	var gear_guard := float(input["gearGuard"])
	var raw := CS.base(tier) * multiplier
	var incoming_raw := CS.A_NOM * CS.G(lv) * multiplier
	var bar := CS.to_bar(incoming_raw, lv, gear_guard)

	# 固定正面、非远程的孤立一击，走原 _hurt 的持续伤害入口，保留扣血并跳过演出。
	_player.realm_idx = tier
	_player.realm = Realm.LIST[tier]
	_player.st = Player.St.AIR
	_player.melee.hp = Ground.HP_MAX
	_player.air.state = Air.A.IDLE
	_player.mp = CS.mp_max(tier)
	var info := {"dir": Vector3.BACK, "dmg": bar, "heavy": input["heavy"], "chip": true}
	if _player.air.receive_attack(_player, info) != 0:
		errors.append("受击夹具进入意外分支：" + str(input))
	# 命中概率固定为两端值，走实际打怪入口，验证暴击在套装增伤之后相乘。
	var target := Mob.new()
	target.region = Prog.REALM_REGION[other]
	target.lv = other_lv
	_raid.lv = lv
	_raid.fx = {"atk": gear_attack, "crit_rate": 0.0, "crit_dmg": GearDefs.BASE_CRIT_DMG, "set4": ["assault"]}
	var normal := _raid.player_dmg_vs(raw, target)
	_raid.fx["crit_rate"] = 1.0
	var critical := _raid.player_dmg_vs(raw, target)
	target.free()
	Gear.crit_flag = false
	var raw_pvp := CS.pvp_hit(raw, tier, other, gear_attack)
	var raw_arena := CS.arena_hit(raw, tier, lv, other_lv)
	return {
		"raw": raw, "incomingRaw": incoming_raw, "incomingBarBeforeDefense": bar,
		"hpLost": Ground.HP_MAX - _player.melee.hp,
		"assaultDamage": normal, "assaultCriticalDamage": critical,
		"raidHpDamage": CS.raid_hit(raw, tier, lv, gear_attack, CS.G(other_lv)),
		"pvpBarBeforeCaps": raw_pvp, "pvpBarAfterGearGuardOnly": CS.pvp_guard(raw_pvp, gear_guard),
		"arenaBarBeforeCaps": raw_arena, "arenaBarWithEmptyBudget": CS.arena_clamp(raw_arena, 0.0),
	}


func _speed(input: Dictionary) -> Dictionary:
	var tier := int(input["realm"])
	_player.realm_idx = tier
	_player.hero_def = HeroDefs.def_of(HeroDefs.DEFAULT)
	_player.realm = _player._hero_realm() if bool(input["hero"]) else Realm.LIST[tier]
	# FlCtl.tick 依赖镜头、输入与碰撞。水平稳态上限直接按其巡航和加力公式取值，不采样起步瞬时速度。
	var stage := int(input["surgeStage"])
	var cruise := _player.flight_speed()
	var top := cruise * (float(_player.realm["boost"]) if input["sprint"] else 1.0)
	return {
		"baseMps": cruise, "capMps": top * (1.0 if stage < 0 else float(SAMPLE_CAPS[stage])),
		# 当前两条飞行路径都直接取境界表的相对升限，不含脚下地面高度。
		"ceilingM": float(_player.realm["ceiling"]),
	}


func _monster(input: Dictionary) -> Dictionary:
	var id := int(input["id"])
	var geo: RkGeo = _maps[input["mapId"]]
	var pos := Vector3(input["x"], 0.0, input["z"])
	var region := geo.region_of(pos)
	_raid.geo = geo
	# 不指定等级，避免跳过 _level_in 和新图难度倍率。
	var mob: Mob = _raid._spawn_mob(id, region, pos, bool(input["elite"]))
	var result := _body(mob.def, mob.elite)
	result.merge({
		# 从出生后的怪物取经验，防止只改导出行，实际结算却仍回退成普通首领。
		"region": region, "level": mob.lv, "zone": geo.tier_of(pos), "xp_k": mob.xp_k,
		"hp": mob.hp_max, "attack": mob.atk, "realmTag": Prog.mob_tag(region, mob.lv),
		"hpScale": CS.mob_s_hp(region, mob.lv), "attackScale": CS.mob_s_atk(region, mob.lv),
	})
	mob.free()
	return result


func _body(definition: Dictionary, elite: bool) -> Dictionary:
	# 体型和速度不依赖地图等级，避免用某张图某个点的血攻冒充全局基准。
	var body := OfflineMob.new()
	body.def = definition
	body.elite = elite
	seed(44)
	root.add_child(body)
	var result := {
		"speedMps": body._spd, "bodySize": body._size, "hitRadiusM": body.hit_radius(),
		"elite": body.elite, "flies": body._float,
	}
	body.free()
	return result
