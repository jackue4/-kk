extends RefCounted
## 法诀 · 存档：玩家排好的那条诀链。记在存档的 "fajue" 键下（Profile 会原样保留不认识的顶层键，主干读这份存档不受影响）。
## 这一期所有法术 / 修饰全部解锁、数量不限（掉落和「会不会丢」以后再做），所以只存诀链。
## 自检：命令行 `--fj-chain=tri,sword,ice` 直接指定诀链、`--fj-slots=N` 指定诀位数（不写存档）。

const Profile := preload("res://scripts/raid_profile.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")

## 评审期：十二条心法全开（掉落接好之后改成 false，只认存档里 owned 的）
const XINFA_ALL := true

static var _forced: Array = []
static var _forced_slots := -1
static var _args_read := false
static var _forced_xinfa: Array = []
static var _has_forced_xinfa := false
static var _know_all := false


static func _read_args() -> void:
	if _args_read:
		return
	_args_read = true
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fj-chain="):
			_forced = parse(a.get_slice("=", 1))
		elif a.begins_with("--fj-slots="):
			_forced_slots = clampi(int(a.get_slice("=", 1)), 1, FjDefs.SLOT_MAX)
		elif a.begins_with("--fj-xinfa="):
			_has_forced_xinfa = true
			for p: String in a.get_slice("=", 1).split(",", false):
				_forced_xinfa.append(p.strip_edges())
		elif a == "--fj-know-all":
			_know_all = true


static func parse(text: String) -> Array:
	var out: Array = []
	for p: String in text.split(",", true):
		var id := p.strip_edges()
		out.append(id if (id == "" or FjDefs.is_spell(id) or FjDefs.is_mod(id)) else "")
	return out


## 自检里临时换诀链（不写存档）；传空数组 = 取消
static func force(chain: Array, slots := -1) -> void:
	_read_args()
	_forced = chain.duplicate()
	_forced_slots = slots


static func _node() -> Dictionary:
	var d := Profile.data()
	if not (d.get("fajue") is Dictionary):
		d["fajue"] = {}
	return d["fajue"]


## 现在有几个诀位（realm_idx < 0 = 按存档境界）
static func slots(realm_idx := -1) -> int:
	_read_args()
	if _forced_slots > 0:
		return _forced_slots
	return FjDefs.slots_of(Profile.realm() if realm_idx < 0 else realm_idx)


## 当前生效的诀链（长度 = 诀位数；存档里更长的部分留着不丢，境界回来了还在）
static func chain(realm_idx := -1) -> Array:
	_read_args()
	var n := slots(realm_idx)
	var src: Array = _forced
	if src.is_empty():
		var h := _node()
		var raw: Variant = h.get("chain")
		if raw is Array and not (raw as Array).is_empty():
			src = raw
		else:
			src = FjDefs.default_chain(n)
	var out: Array = []
	for i in n:
		var id := str(src[i]) if i < src.size() else ""
		out.append(id if (FjDefs.is_spell(id) or FjDefs.is_mod(id)) else "")
	return out


## 存一条诀链（只覆盖前 n 个诀位，后面原来存着的不动）
static func set_chain(new_chain: Array, do_save := true) -> void:
	_read_args()
	if not _forced.is_empty():
		_forced = new_chain.duplicate()
		return
	var h := _node()
	var old: Array = []
	var raw: Variant = h.get("chain")
	if raw is Array:
		old = (raw as Array).duplicate()
	while old.size() < new_chain.size():
		old.append("")
	for i in new_chain.size():
		old[i] = str(new_chain[i])
	h["chain"] = old
	if do_save:
		Profile.save()


# ------------------------------------------------------------------ 心法

static func xinfa_slots(realm_idx := -1) -> int:
	return FjRules.slots_of(Profile.realm() if realm_idx < 0 else realm_idx)


## 自检里临时换心法（不写存档）
static func force_xinfa(list: Array) -> void:
	_read_args()
	_has_forced_xinfa = true
	_forced_xinfa = list.duplicate()


## 手里有哪些心法（按名录顺序）
static func xinfa_owned() -> Array:
	if XINFA_ALL:
		return FjRules.ORDER.duplicate()
	var out: Array = []
	var own: Variant = _node().get("xinfa_owned")
	for id: String in FjRules.ORDER:
		if own is Array and (own as Array).has(id):
			out.append(id)
	return out


static func grant_xinfa(id: String) -> bool:
	if not FjRules.XINFA.has(id):
		return false
	var h := _node()
	if not (h.get("xinfa_owned") is Array):
		h["xinfa_owned"] = []
	if (h["xinfa_owned"] as Array).has(id):
		return false
	(h["xinfa_owned"] as Array).append(id)
	Profile.save()
	return true


## 装着的心法（不超过心法位数）
static func xinfa(realm_idx := -1) -> Array:
	_read_args()
	var n := xinfa_slots(realm_idx)
	var src: Array = _forced_xinfa
	if not _has_forced_xinfa:
		var raw: Variant = _node().get("xinfa")
		src = raw if raw is Array else []
	var own := xinfa_owned()
	var out: Array = []
	for v: Variant in src:
		if out.size() < n and own.has(str(v)) and not out.has(str(v)):
			out.append(str(v))
	return out


static func set_xinfa(list: Array, do_save := true) -> void:
	_read_args()
	if _has_forced_xinfa:
		_forced_xinfa = list.duplicate()
		return
	_node()["xinfa"] = list.duplicate()
	if do_save:
		Profile.save()


# ------------------------------------------------------------------ 神通

static func knows(id: String) -> bool:
	_read_args()
	if _know_all:
		return true
	var k: Variant = _node().get("arts")
	return k is Dictionary and (k as Dictionary).has(id)


## 悟得一道神通。返回 true = 这是头一回
static func learn(id: String, do_save := true) -> bool:
	if not FjArts.has(id) or knows(id):
		return false
	var h := _node()
	if not (h.get("arts") is Dictionary):
		h["arts"] = {}
	(h["arts"] as Dictionary)[id] = 1
	if do_save:
		Profile.save()
	return true


## 有没有这道神通的残谱（配方露一半）
static func has_hint(id: String) -> bool:
	if FjArts.STARTER_HINTS.has(id):
		return true
	var k: Variant = _node().get("hints")
	return k is Dictionary and (k as Dictionary).has(id)


## 得一张残谱（大世界掉落接这里）。返回 true = 新的
static func grant_hint(id: String) -> bool:
	if not FjArts.has(id) or has_hint(id) or knows(id):
		return false
	var h := _node()
	if not (h.get("hints") is Dictionary):
		h["hints"] = {}
	(h["hints"] as Dictionary)[id] = 1
	Profile.save()
	return true
