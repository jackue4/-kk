extends RefCounted
## 只显示本人的已确认版本。私有分片齐全之前，旧界面不可读取半份背包或未确认的扣款。

const Items := preload("res://scripts/raid_items.gd")
const Farm := preload("res://scripts/farm_data.gd")
const Gear := preload("res://scripts/gear/gear.gd")
# 客户端仅还原服务端确认的传承条目，沿用图鉴标识和等级上限以免旧包误读。
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FRUITS := ["berry", "lotusroot", "flamemelon", "icefruit"]
const STATS := ["raids", "out", "dead", "best", "kills", "pk_kills", "arena_wins"]
const LIMITS := {"stash": 60 * 99, "gear": 5, "carry": 4, "ring": 4}
const MAX_SAFE := 9007199254740991
# 私有视图和 farm_intent.ts 使用同一固定短码。空格为零，成熟仍由服务端裁定。
const FARM_SEEDS := ["ginseng", "berry", "lingzhi", "bloodflower", "lotusroot", "snowlotus", "flamemelon", "higan", "icefruit"]
const FARM_CELLS := 96
const FARM_MAX_GROW_MS := 28800000

var revision := 0
var _view: Dictionary = {}
var _staged: Dictionary = {}
var _target := 0
var _base := 0
var _count := 0
var _parts := PackedStringArray()
var _farm_clock_ms := 0
var _farm_clock_tick := 0
var _staging_clock_ms := 0
var _staging_clock_tick := 0


func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	# 桥的 JSON 数字可能解为浮点，必须先确认无小数再转成界面读取用的整数。
	return (value is int or value is float) and is_finite(float(value)) \
			and float(value) == floorf(float(value)) and value >= minimum and value <= maximum


func _gear(item: Dictionary) -> bool:
	# 只允许显示字段。不可调用修复或鉴定逻辑，否则客户端可能给未鉴定物品补出词条。
	# 价格和投入只显示已确认结果，不在客户端按隐藏参数推算。
	if item.size() != 15 or not _integer(item.get("value"), 0, MAX_SAFE) \
			or not _integer(item.get("ident_cost"), 0, MAX_SAFE) or not _integer(item.get("xp_in"), 0, MAX_SAFE) \
			or item.get("kind") != "gear" or not item.get("uid") is String \
			or item.uid.length() != 36 or item.get("slot") not in Gear.D.SLOTS \
			or not item.get("set") is String or (item["set"] != "" and not Gear.D.SETS.has(item["set"])) \
			or not _integer(item.get("tier"), 0, 4) or not _integer(item.get("ilv"), 1, 90) \
			or not _integer(item.get("lv"), 0, 20) or not _integer(item.get("exp"), 0, MAX_SAFE) \
			or not item.get("lk") is bool or not item.get("unid") is bool or not item.get("main") is String \
			or not item.get("subs") is Array or item.subs.size() > 4:
		return false
	for sub: Variant in item.subs:
		if not sub is Dictionary or sub.size() != 2 or not sub.get("k") is String \
				or not sub.get("r") is Array or sub.r.is_empty() or sub.r.size() > 6:
			return false
		for roll: Variant in sub.r:
			if not _integer(roll, 0, 3):
				return false
	item["gv"] = Gear.GV
	item["name"] = Gear.make_name(item.slot, item["set"])
	return true


func _inventory(key: String, list: Variant) -> bool:
	if not list is Array or list.size() > int(LIMITS[key]):
		return false
	# 与服务端 account/view.ts 的编号对应。重复物品共用只在代理内部使用的显示模板，避免满仓建数千份相同字典。
	var templates := {}
	for i in list.size():
		var raw: Variant = list[i]
		if raw is Dictionary:
			if key == "carry" or not _gear(raw) or (key == "gear" and raw.unid):
				return false
			continue
		if key == "gear" or not _integer(raw, 16, MAX_SAFE):
			return false
		# 低四位为种类，其余为这件的售价。不能按种类合并不同深度的显示值。
		var packed := int(raw)
		var code := packed % 16
		if key == "carry" and code not in [10, 11]:
			return false
		if not templates.has(packed):
			var item: Dictionary
			if code < 5:
				item = Items.herb(code)
			elif code < 10:
				item = Items.mat(code - 5)
			elif code < 12:
				item = Items.tool("rune" if code == 10 else "reveal")
			else:
				item = Farm.fruit(Farm.out_name(Farm.plant(FRUITS[code - 12])))
			item["value"] = packed >> 4
			templates[packed] = item
		list[i] = templates[packed]
	return true


func _unique_fajue_ids(values: Variant, defined: Dictionary, maximum: int) -> bool:
	if not values is Array or values.size() > maximum:
		return false
	var seen := {}
	for id: Variant in values:
		if not id is String or not defined.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true


func _fajue(raw: Variant) -> bool:
	# 增量中的法诀必须是完整子段。先验证，再将精简的残谱和神通列表转换成旧界面所需的标记。
	if not raw is Dictionary or raw.size() != 6 or not raw.get("own") is Dictionary \
			or raw.own.size() > FjDefs.SPELLS.size() + FjDefs.MODS.size() \
			or not raw.get("chain") is Array or raw.chain.size() > FjDefs.SLOT_MAX:
		return false
	for id: Variant in raw.own:
		if not id is String or not (FjDefs.is_spell(id) or FjDefs.is_mod(id)) \
				or not _integer(raw.own[id], 1, FjDefs.COUNT_MAX):
			return false
	for id: Variant in raw.chain:
		if not id is String or (id != "" and not raw.own.has(id)):
			return false
	if not _unique_fajue_ids(raw.get("xinfa_owned"), FjRules.XINFA, FjRules.ORDER.size()) \
			or not _unique_fajue_ids(raw.get("xinfa"), FjRules.XINFA, 3):
		return false
	for id: String in raw.xinfa:
		if not raw.xinfa_owned.has(id):
			return false
	for flag: String in ["hints", "arts"]:
		if not _unique_fajue_ids(raw.get(flag), FjArts.ARTS, FjArts.ORDER.size()):
			return false
		var marks := {}
		for id: String in raw[flag]:
			if flag == "hints" and FjArts.STARTER_HINTS.has(id):
				return false
			marks[id] = 1
		raw[flag] = marks
	return true


func has_inherit() -> bool:
	return _view.has("inherit")


func _inherit(raw: Variant) -> bool:
	# 满图鉴采用元组控制八片预算。只在暂存区还原，任意一项错误都不能替换上一版。
	if not raw is Dictionary or raw.size() != 9 or raw.get("v") != 5 or raw.get("shard_k") != Inh.SHARD_K \
			or raw.get("granted") != true or not raw.get("bound") is String \
			or not raw.get("owned") is Array or raw.owned.size() > Inh.ROSTER.size() \
			or not raw.get("mats") is Dictionary or raw.mats.size() != 3 \
			or not raw.get("shard_tiers") is Array or raw.shard_tiers.size() != Inh.SYNTH_COST.size() \
			or not raw.get("pity") is Dictionary or raw.pity.size() != 2 or not _integer(raw.get("draws"), 0, MAX_SAFE) \
			or not _integer(raw.pity.get("since_hi"), 0, Inh.PITY_HI - 1) \
			or not _integer(raw.pity.get("since_top"), int(raw.pity.since_hi), Inh.PITY_TOP - 1) \
			or raw.pity.since_top > raw.draws:
		return false
	var entries := {}
	for row: Variant in raw.owned:
		if not row is Array or row.size() != 7 or not row[0] is String or not Inh.has(row[0]) or entries.has(row[0]) \
				or not _integer(row[1], 1, MAX_SAFE) or not _integer(row[2], 0, Inh.MAX_CNT) or not row[3] is bool \
				or not _integer(row[4], 1, Inh.MAX_LV) or not (row[5] is int or row[5] is float) \
				or not is_finite(float(row[5])) or row[5] < 0 or row[5] >= Inh.xp_need(int(row[4])) \
				or (row[4] == Inh.MAX_LV and row[5] != 0) or not _integer(row[6], 0, 4):
			return false
		entries[row[0]] = {"n": int(row[1]), "cnt": int(row[2]), "perm": row[3], "lv": int(row[4]), "xp": float(row[5]), "aw": int(row[6])}
	if raw.bound != "" and (not entries.has(raw.bound) or not Inh.playable(raw.bound)):
		return false
	for key: String in ["shougu", "lingjing", "guhun"]:
		if not _integer(raw.mats.get(key), 0, MAX_SAFE):
			return false
		raw.mats[key] = int(raw.mats[key])
	for i in raw.shard_tiers.size():
		if not _integer(raw.shard_tiers[i], 0, 9999999):
			return false
		raw.shard_tiers[i] = int(raw.shard_tiers[i])
	raw.pity.since_hi = int(raw.pity.since_hi)
	raw.pity.since_top = int(raw.pity.since_top)
	raw.draws = int(raw.draws)
	raw.owned = entries
	raw.eq = raw.bound
	return true


func _farm(raw: Variant) -> Dictionary:
	# 稀疏状态上行由服务器负责。这里只展开完整 96 格，拒绝种类与毫秒不成对的分片。
	if not raw is Array or raw.size() != 3 or not _integer(raw[0], 0, FARM_SEEDS.size()) \
			or not raw[1] is String or raw[1].length() != FARM_CELLS \
			or not raw[2] is Array or raw[2].size() != FARM_CELLS:
		return {}
	var cells: Array = []
	for i in FARM_CELLS:
		var code: int = raw[1].unicode_at(i) - 48
		var stamp: Variant = raw[2][i]
		if code < 0 or code > FARM_SEEDS.size() \
				or not _integer(stamp, 0, MAX_SAFE - FARM_MAX_GROW_MS) or (code == 0) != (int(stamp) == 0):
			return {}
		cells.append({} if code == 0 else {"id": FARM_SEEDS[code - 1], "t0": float(stamp) / 1000.0,
			"planted_at_ms": int(stamp)})
	var selected := int(raw[0])
	return {"seed": "" if selected == 0 else FARM_SEEDS[selected - 1], "cells": cells}


func _tutorial(value: Variant) -> Dictionary:
	# 三章各两位，最高位是试用消费；损坏的枚举不能替换上一版确认档。
	if not _integer(value, 0, 127):
		return {}
	var bits := int(value)
	var basic := bits & 3
	var fajue := (bits >> 2) & 3
	var inherit := (bits >> 4) & 3
	if basic not in [0, 2] or fajue > 2 or inherit > 2 or (basic == 0 and (fajue != 0 or inherit != 0)):
		return {}
	return {"basic": basic, "fajue": fajue, "inherit": inherit, "trial": (bits & 64) != 0}


func _stage(value: Variant) -> bool:
	# 每个基线及增量都强制带格式号，旧版短码绝不能按新价格编码解析。
	if not value is Dictionary or value.get("format") != 2:
		return false
	value.erase("format")
	# 只校验和替换发生变化的容器。改武器不遍历、不深复制满仓物品。
	var next := {} if _base == 0 else _view.duplicate()
	for key: String in value:
		var field_value: Variant = value[key]
		if LIMITS.has(key):
			if not _inventory(key, field_value):
				return false
		elif key == "tutorial":
			field_value = _tutorial(field_value)
			if field_value.is_empty():
				return false
		elif key == "farm":
			field_value = _farm(field_value)
			if field_value.is_empty() or _staging_clock_ms == 0:
				return false
		elif key == "inherit":
			if not _inherit(field_value):
				return false
		elif key == "fajue":
			if not _fajue(field_value):
				return false
		elif key == "offline":
			# PF-36i2 离线收益结果只用于提示，坏字段只丢这一项，不能因此拒收整份已确认账号。
			# 服务端结果形如 {id: "offline:<毫秒>", secs, gain, realmUp}；时长不超过 8 小时，数值有限非负。
			if not field_value is Dictionary or field_value.size() != 4 or not field_value.get("id") is String \
					or not field_value.id.begins_with("offline:") or field_value.id.length() > 32 \
					or not field_value.get("realmUp") is bool \
					or not (field_value.get("secs") is int or field_value.get("secs") is float) \
					or not (field_value.get("gain") is int or field_value.get("gain") is float) \
					or not is_finite(float(field_value.secs)) or float(field_value.secs) < 0.0 \
					or float(field_value.secs) > 8.0 * 3600.0 \
					or not is_finite(float(field_value.gain)) or float(field_value.gain) < 0.0:
				continue
		elif key == "stats":
			if not field_value is Dictionary or field_value.size() != STATS.size():
				return false
			for stat: String in STATS:
				if not _integer(field_value.get(stat), 0, MAX_SAFE):
					return false
				field_value[stat] = int(field_value[stat])
		elif key not in ["lv", "xp", "realm", "lingshi", "ring_cap", "weapon"]:
			return false
		next[key] = field_value
	var xp: Variant = next.get("xp")
	# 旧私有快照可能缺法诀扩展，只用于旧字段展示，法诀门面须等独立子段确认。
	if not next.has_all(["lv", "realm", "xp", "lingshi", "weapon", "stats", "ring_cap", "stash", "gear", "ring", "carry"]) \
			or not _integer(next.get("lv"), 1, 90) or not _integer(next.get("realm"), 0, 8) \
			or not _integer(next.get("lingshi"), 0, MAX_SAFE) or not _integer(next.get("ring_cap"), 1, 4) \
			or not (xp is float or xp is int) or not is_finite(float(xp)) or float(xp) < 0.0 \
			or next.get("weapon") not in ["fist", "sword", "fajue"] or next.ring.size() > next.ring_cap:
		return false
	for key: String in ["lv", "realm", "lingshi", "ring_cap"]:
		next[key] = int(next[key])
	_staged = next
	return true


func collect(piece: Dictionary, allow_same: bool) -> String:
	# 旧版与重复分片直接丢弃。主动对账或换图允许同版本完整基线重新确认，增量必须紧随上一版。
	if not _integer(piece.get("revision"), 1, MAX_SAFE) or not _integer(piece.get("baseRevision"), 0, MAX_SAFE):
		return "invalid"
	var target := int(piece.revision)
	var base := int(piece.baseRevision)
	if target < revision or target < _target or (target == revision and (base != 0 or not allow_same)):
		return "ignore"
	if not _integer(piece.get("count"), 1, 8) or not _integer(piece.get("index"), 0, int(piece.count) - 1) \
			or not piece.get("body") is String or piece.body.is_empty() or piece.body.length() > 7 * 1024:
		return "invalid"
	if base != 0 and (base != revision or target != base + 1 or _view.is_empty()):
		return "gap"
	if target != _target:
		discard()
		_target = target
		_base = base
		_count = int(piece.count)
	if base != _base or piece.count != _count or piece.index > _parts.size():
		return "gap"
	if piece.index < _parts.size():
		return "ignore"
	if piece.has("serverTimeMs"):
		if piece.index != 0 or not _integer(piece.serverTimeMs, 1, MAX_SAFE):
			return "invalid"
		_staging_clock_ms = int(piece.serverTimeMs)
		_staging_clock_tick = Time.get_ticks_msec()
	_parts.append(piece.body)
	if _parts.size() < _count:
		return "wait"
	return "staged" if _stage(JSON.parse_string("".join(_parts))) else "invalid"


func install(version: Variant, require_snapshot := false) -> bool:
	# 重放已确认的同一操作时服务端只回当前版本，不会再次发送同一增量。
	if _target == 0:
		return not require_snapshot and version == revision and not _view.is_empty()
	if _target != version or _staged.is_empty() or (require_snapshot and _base != 0):
		return false
	_view = _staged
	if _staging_clock_ms > 0:
		# 只在完整确认后安装改良时钟。显示只累计单调毫秒，改本机日期不影响倒计时。
		_farm_clock_ms = _staging_clock_ms
		_farm_clock_tick = _staging_clock_tick
	revision = _target
	discard()
	return true


func incomplete(target: int) -> bool:
	return target == _target and _parts.size() < _count


func discard() -> void:
	_staged = {}
	_target = 0
	_count = 0
	_staging_clock_ms = 0
	_staging_clock_tick = 0
	_parts.clear()


func loaded() -> bool:
	return not _view.is_empty()


func field(key: String, fallback: Variant) -> Variant:
	# 旧界面直接修改字典或词条列表，任何嵌套引用都不能泄漏给调用方。
	var result: Variant = _view.get(key, fallback)
	return result.duplicate(true) if result is Array or result is Dictionary else result


func has_farm() -> bool:
	return _view.has("farm") and _farm_clock_ms > 0


func farm_now_ms() -> int:
	return 0 if not has_farm() else _farm_clock_ms + maxi(0, Time.get_ticks_msec() - _farm_clock_tick)


func has_fajue() -> bool:
	return _view.has("fajue")


func fajue_mark(field_name: String, id: String) -> int:
	# 托盘每帧只查一个计数或标记，避免为每张卡复制整份法诀。
	if field_name not in ["own", "hints", "arts"] or not has_fajue():
		return 0
	return int((_view.fajue[field_name] as Dictionary).get(id, 0))


func item_at(key: String, index: int) -> Dictionary:
	# 发送位置意图只复制所选物品，满仓时避免每次点击都复制整列。
	if not LIMITS.has(key) or not _view.has(key) or index < 0 or index >= _view[key].size():
		return {}
	return _view[key][index].duplicate(true)


func snapshot() -> Dictionary:
	return _view.duplicate(true)


func clear() -> void:
	discard()
	_view = {}
	_farm_clock_ms = 0
	_farm_clock_tick = 0
	revision = 0
