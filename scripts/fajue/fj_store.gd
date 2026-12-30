extends RefCounted
## 法诀 · 存档：玩家排好的那条诀链。记在存档的 "fajue" 键下（Profile 会原样保留不认识的顶层键，主干读这份存档不受影响）。
## 2026-12-01 起功法要在大世界里捡（掉落表 fj_loot.gd，地上的样子 fj_drop.gd，接线 fj_world.gd）。存档里：
##   chain：诀链；own：{法术 / 修饰 id: 枚数}（入了库的，诀链里同一种最多排这么多枚）；
##   xinfa_owned：[心法 id]；xinfa：装着的心法；hints：{神通 id: 1} 残谱；arts：{神通 id: 1} 悟得的神通；
## 这一趟在大世界捡了、还没带回去的功法（背包 _bag）不进存档：撤离成功入库、身死掉在原地、断线 / 中途关游戏就没了
## （和大世界背包一个规矩：Profile.begin_raid 的 live 只还带进去的东西，局里捡的留不住）。
## 见面礼（头一回读到没有 own 的存档时发）：飞剑 ×2、玄冰锥、一化三、穿云、回旋 —— 正好排得出界面左边那两套入门诀谱；
## 老存档（掉落之前全开的那一期）：诀链里排着的、装着的心法照样算你的。
## 自检：命令行 `--fj-chain=tri,sword,ice` 直接指定诀链、`--fj-slots=N` 指定诀位数（不写存档）；
## `--fj-own-all` 全部功法当作都有（每种 COUNT_MAX 枚、心法全有、残谱全有，不写存档）。

const Profile := preload("res://scripts/raid_profile.gd")
const RoomMode := preload("res://scripts/net_v2/room_mode.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")

## 评审期十二条心法全开过；掉落接好了（2026-12-01）改回 false，只认存档里 owned 的
const XINFA_ALL := false
## 见面礼
const STARTER_OWN := {"sword": 2, "ice": 1, "tri": 1, "pierce": 1, "boomer": 1}

static var _forced: Array = []
static var _forced_slots := -1
static var _args_read := false
static var _forced_xinfa: Array = []
static var _has_forced_xinfa := false
static var _know_all := false
static var _own_all := false
static var _bag: Array = []       # 这一趟背着的 [{k, id}]，不进存档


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
		elif a == "--fj-own-all":
			_own_all = true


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
	# 远端读取副本，首档礼和存量兼容均由服务端处理，本机不得因此建档或补发。
	if Profile.is_remote():
		return Profile.remote_fajue()
	var d := Profile.data()
	if not (d.get("fajue") is Dictionary):
		d["fajue"] = {}
	var h: Dictionary = d["fajue"]
	if not (h.get("own") is Dictionary):
		_migrate(h)
	return h


## 头一回：发见面礼；老存档里诀链排着的、装着的心法算成你的
static func _migrate(h: Dictionary) -> void:
	var own := {}
	for id: String in STARTER_OWN:
		own[id] = int(STARTER_OWN[id])
	var raw: Variant = h.get("chain")
	if raw is Array:
		var cnt := {}
		for v: Variant in raw:
			var id := str(v)
			if FjDefs.is_spell(id) or FjDefs.is_mod(id):
				cnt[id] = int(cnt.get(id, 0)) + 1
		for id: String in cnt:
			own[id] = mini(maxi(int(own.get(id, 0)), int(cnt[id])), FjDefs.COUNT_MAX)
	h["own"] = own
	var xo: Array = []
	var xr: Variant = h.get("xinfa_owned")
	if xr is Array:
		xo = (xr as Array).duplicate()
	var xe: Variant = h.get("xinfa")
	if xe is Array:
		for v: Variant in xe:
			if FjRules.XINFA.has(str(v)) and not xo.has(str(v)):
				xo.append(str(v))
	h["xinfa_owned"] = xo


## 自检里临时切「全都有」（不写存档）
static func set_own_all(on: bool) -> void:
	_read_args()
	_own_all = on


static func own_all() -> bool:
	if Profile.is_remote():
		return false
	_read_args()
	return _own_all


# ------------------------------------------------------------------ 法术 / 修饰的枚数

## 入了库的有几枚
static func own_count(id: String) -> int:
	if Profile.is_remote():
		return Profile.remote_fajue_mark("own", id)
	_read_args()
	if not (FjDefs.is_spell(id) or FjDefs.is_mod(id)):
		return 0
	if _own_all:
		return FjDefs.COUNT_MAX
	return int((_node()["own"] as Dictionary).get(id, 0))


## 一条诀链里这一种排了几枚
static func used_in(c: Array, id: String) -> int:
	var n := 0
	for v: Variant in c:
		if str(v) == id:
			n += 1
	return n


## 入库一枚。返回 {"n": 入库后几枚, "new": 头一回有, "full": 已经满 COUNT_MAX 了（没加上）}
static func grant_item(id: String, do_save := true) -> Dictionary:
	# 远端只有服务器的撤离事务能入库，旧版场景奖励入口不能改变私人视图。
	if Profile.is_remote() or not (FjDefs.is_spell(id) or FjDefs.is_mod(id)):
		return {"n": 0, "new": false, "full": false}
	var own: Dictionary = _node()["own"]
	var n := int(own.get(id, 0))
	if n >= FjDefs.COUNT_MAX:
		return {"n": n, "new": false, "full": true}
	own[id] = n + 1
	if do_save:
		Profile.save()
	return {"n": n + 1, "new": n == 0, "full": false}


## 把诀链按手里的枚数修一遍：超出的那几枚（从后往前数）空出来。返回修过的新数组
static func fit(c: Array) -> Array:
	var out: Array = c.duplicate()
	if own_all():
		return out
	var seen := {}
	for i in out.size():
		var id := str(out[i])
		if id == "":
			continue
		var k := int(seen.get(id, 0)) + 1
		seen[id] = k
		if k > own_count(id):
			out[i] = ""
	return out


# ------------------------------------------------------------------ 这一趟背着的（没入库）

## 旧的服务端模拟没有这份背包。野外图（NET-01）记着这一趟捡了几件给卡片显示，入库仍由服务端结算
static func _bag_off() -> bool:
	return Profile.is_remote() and not RoomMode.on


static func bag() -> Array:
	return [] if _bag_off() else _bag.duplicate(true)


static func bag_size() -> int:
	return 0 if _bag_off() else _bag.size()


## 进图：清空（上一趟没结算干净的不带过来）
static func bag_reset() -> void:
	_bag.clear()


## 捡到一件
static func bag_add(it: Dictionary) -> void:
	if _bag_off():
		return
	_bag.append({"k": str(it.get("k", "item")), "id": str(it.get("id", ""))})


## 身死 / 断线：背包倒空，返回倒出来的那些（身死的摆回地上）
static func bag_drop_all() -> Array:
	var out := bag()
	_bag.clear()
	return out


## 撤离成功：背包里的全部入库。返回每件的结果 [{k, id, new, full, n}]
static func bank_bag(do_save := true) -> Array:
	if Profile.is_remote():
		return []
	var out: Array = []
	for it: Dictionary in bag():
		var r := bank(it, false)
		var e := it.duplicate()
		e.merge(r, true)
		out.append(e)
	_bag.clear()
	if do_save:
		Profile.save()
	return out


## 一件入库
static func bank(it: Dictionary, do_save := true) -> Dictionary:
	if Profile.is_remote():
		return {"new": false, "full": false, "n": 0}
	var id := str(it.get("id", ""))
	var r := {"new": false, "full": false, "n": 1}
	match str(it.get("k", "item")):
		"xinfa":
			r["new"] = grant_xinfa(id, false)
			r["full"] = not bool(r["new"])
		"hint":
			r["new"] = grant_hint(id, false)
			r["full"] = not bool(r["new"])
		_:
			r = grant_item(id, false)
	if do_save:
		Profile.save()
	return r


## 心法 / 残谱：有了、或者这一趟已经背着一份 —— 掉落表就别再掉这一条
static func has_xinfa_or_bag(id: String) -> bool:
	return xinfa_owned().has(id) or _bag_has("xinfa", id)


static func has_hint_or_bag(id: String) -> bool:
	return has_hint(id) or knows(id) or _bag_has("hint", id)


static func _bag_has(k: String, id: String) -> bool:
	for it: Variant in _bag:
		if it is Dictionary and str((it as Dictionary).get("k", "")) == k and str((it as Dictionary).get("id", "")) == id:
			return true
	return false


## 现在有几个诀位（realm_idx < 0 = 按存档境界）
static func slots(realm_idx := -1) -> int:
	if Profile.is_remote():
		return FjDefs.slots_of(Profile.realm())
	_read_args()
	if _forced_slots > 0:
		return _forced_slots
	return FjDefs.slots_of(Profile.realm() if realm_idx < 0 else realm_idx)


## 当前生效的诀链（长度 = 诀位数；存档里更长的部分留着不丢，境界回来了还在）
static func chain(realm_idx := -1) -> Array:
	_read_args()
	var n := slots(realm_idx)
	if Profile.is_remote():
		# 未收到本人确认档时只显示空位，临时调试配置也不能变成联机施法装配。
		var confirmed := _node()
		var equipped: Array = confirmed.get("chain", [])
		if equipped.is_empty() and not confirmed.is_empty():
			equipped = FjDefs.default_chain(n)
		var result: Array = []
		for i in n:
			result.append(equipped[i] if i < equipped.size() else "")
		return fit(result)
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
	return out if not _forced.is_empty() else fit(out)


## 存一条诀链（只覆盖前 n 个诀位，后面原来存着的不动）
static func set_chain(new_chain: Array, do_save := true) -> void:
	if Profile.is_remote():
		return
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
	return FjRules.slots_of(Profile.realm() if Profile.is_remote() or realm_idx < 0 else realm_idx)


static func submit_configuration(new_chain: Array, new_xinfa: Array) -> bool:
	# 远端页的两组槽位必须共用一次提交，以同一确认版本更新装配和神通。
	var actions := Profile.remote_actions()
	return Profile.is_remote() and actions != null and actions.configure_fajue(new_chain, new_xinfa)


## 自检里临时换心法（不写存档）
static func force_xinfa(list: Array) -> void:
	_read_args()
	_has_forced_xinfa = true
	_forced_xinfa = list.duplicate()


## 手里有哪些心法（按名录顺序）
static func xinfa_owned() -> Array:
	_read_args()
	if not Profile.is_remote() and (XINFA_ALL or _own_all):
		return FjRules.ORDER.duplicate()
	var out: Array = []
	var own: Variant = _node().get("xinfa_owned")
	for id: String in FjRules.ORDER:
		if own is Array and (own as Array).has(id):
			out.append(id)
	return out


static func grant_xinfa(id: String, do_save := true) -> bool:
	if Profile.is_remote() or not FjRules.XINFA.has(id):
		return false
	var h := _node()
	if not (h.get("xinfa_owned") is Array):
		h["xinfa_owned"] = []
	if (h["xinfa_owned"] as Array).has(id):
		return false
	(h["xinfa_owned"] as Array).append(id)
	if do_save:
		Profile.save()
	return true


## 装着的心法（不超过心法位数）
static func xinfa(realm_idx := -1) -> Array:
	_read_args()
	var n := xinfa_slots(realm_idx)
	if Profile.is_remote():
		var equipped: Array = _node().get("xinfa", [])
		return equipped.slice(0, n)
	var src: Array = _forced_xinfa
	if not _has_forced_xinfa:
		var raw: Variant = _node().get("xinfa")
		src = raw if raw is Array else []
	var own := xinfa_owned()
	var out: Array = []
	for v: Variant in src:
		# 自检指定的心法（--fj-xinfa / force_xinfa）不看有没有
		if out.size() < n and (_has_forced_xinfa or own.has(str(v))) and not out.has(str(v)):
			out.append(str(v))
	return out


static func set_xinfa(list: Array, do_save := true) -> void:
	if Profile.is_remote():
		return
	_read_args()
	if _has_forced_xinfa:
		_forced_xinfa = list.duplicate()
		return
	_node()["xinfa"] = list.duplicate()
	if do_save:
		Profile.save()


# ------------------------------------------------------------------ 神通

static func knows(id: String) -> bool:
	if Profile.is_remote():
		return Profile.remote_fajue_mark("arts", id) > 0
	_read_args()
	if _know_all:
		return true
	var k: Variant = _node().get("arts")
	return k is Dictionary and (k as Dictionary).has(id)


## 悟得一道神通。返回 true = 这是头一回
static func learn(id: String, do_save := true) -> bool:
	if Profile.is_remote() or not FjArts.has(id) or knows(id):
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
	if Profile.is_remote():
		return (FjArts.STARTER_HINTS.has(id) and Profile.has_remote_fajue()) or Profile.remote_fajue_mark("hints", id) > 0
	_read_args()
	if FjArts.STARTER_HINTS.has(id) or _own_all:
		return true
	var k: Variant = _node().get("hints")
	return k is Dictionary and (k as Dictionary).has(id)


## 得一张残谱（大世界掉落接这里）。返回 true = 新的
static func grant_hint(id: String, do_save := true) -> bool:
	if Profile.is_remote() or not FjArts.has(id) or has_hint(id) or knows(id):
		return false
	var h := _node()
	if not (h.get("hints") is Dictionary):
		h["hints"] = {}
	(h["hints"] as Dictionary)[id] = 1
	if do_save:
		Profile.save()
	return true
