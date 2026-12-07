extends RefCounted
## 雷神宙斯 · 两本账（2026-12-07，DESIGN 第六节「两本账」）：所有控制和伤害都过这里，数字只在 lz_ids.gd 第十二组改。
##   麻痹账本（按目标）：PARA_WIN 秒窗、每次麻痹命中刷新；窗里第一次全额、第二次 ×0.5、第三次起不给。
##   伤害账本（按真人目标）：DMG_WIN 秒窗内累计底数超过 DMG_CAP 之后的命中 ×DMG_K。
##   chip 限流（地面状态的真人）：所有 chip 来源合计每 CHIP_GAP 秒最多一跳。
## 用实例 id 当键（不攥节点：大世界小怪死了当帧释放），每 LEDGER_SWEEP 秒清一次过期项；时钟 = 真实时间（kit 每帧 tick(rdt)）。
## 模块作者不直接用它：走 kit.hit(e, info)（伤害 + info.para + info.chip 全自动过账）/ kit.para(e, 怪秒, 真人秒, kind)。
## 走查要量就读 kit.ledger：para_n / para_k / dmg_sum / dmg_k / chip_left，或 tick(秒) 把时钟往前拨。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")

var now := 0.0                # 这本账自己的时钟（真实秒）
var _para := {}               # 实例 id -> [窗里第几次, 上一次的时刻]
var _dmg := {}                # 实例 id -> Array：每项 [时刻, 底数]
var _chip := {}               # 实例 id -> 上一跳的时刻
var _sweep_t := 0.0
var stat := {"para": 0, "para_half": 0, "para_none": 0, "dmg_half": 0, "chip_drop": 0}


## 目标的键：实例 id；对象没了返回 0（0 号不记账）
static func key(e: Variant) -> int:
	if e == null or not is_instance_valid(e):
		return 0
	return (e as Object).get_instance_id()


func tick(rdt: float) -> void:
	now += maxf(rdt, 0.0)
	_sweep_t += rdt
	if _sweep_t >= IDS.LEDGER_SWEEP:
		_sweep_t = 0.0
		_sweep()


func clear() -> void:
	_para.clear()
	_dmg.clear()
	_chip.clear()
	_sweep_t = 0.0


func _sweep() -> void:
	for id: int in _para.keys():
		if now - float((_para[id] as Array)[1]) > IDS.PARA_WIN:
			_para.erase(id)
	for id: int in _dmg.keys():
		_trim(id)
		if (_dmg[id] as Array).is_empty():
			_dmg.erase(id)
	for id: int in _chip.keys():
		if now - float(_chip[id]) > IDS.CHIP_GAP:
			_chip.erase(id)


# ---------- 麻痹账本 ----------

## 窗里已经麻痹过几次（过了窗 = 0）
func para_n(id: int) -> int:
	if id == 0 or not _para.has(id):
		return 0
	var a: Array = _para[id]
	return int(a[0]) if now - float(a[1]) <= IDS.PARA_WIN else 0


## 这一次麻痹给几成（只看不记）：1.0 / 0.5 / 0.0
func para_k(id: int) -> float:
	if id == 0:
		return 1.0
	return float(IDS.PARA_K[mini(para_n(id), IDS.PARA_K.size() - 1)])


## 记一次麻痹命中（命中确认后调）：窗刷新、次数 +1。返回这一次给了几成
func para_take(id: int) -> float:
	var k := para_k(id)
	if id == 0:
		return k
	_para[id] = [para_n(id) + 1, now]
	stat["para"] = int(stat["para"]) + 1
	if k <= 0.0:
		stat["para_none"] = int(stat["para_none"]) + 1
	elif k < 1.0:
		stat["para_half"] = int(stat["para_half"]) + 1
	return k


# ---------- 伤害账本（只给真人目标用）----------

func _trim(id: int) -> void:
	var a: Array = _dmg[id]
	while not a.is_empty() and now - float((a[0] as Array)[0]) > IDS.DMG_WIN:
		a.pop_front()


## 窗里已经累计了多少底数
func dmg_sum(id: int) -> float:
	if id == 0 or not _dmg.has(id):
		return 0.0
	_trim(id)
	var s := 0.0
	for it: Array in _dmg[id]:
		s += float(it[1])
	return s


## 这一下打几成（只看不记）：累计超过 DMG_CAP 之后 ×DMG_K
func dmg_k(id: int) -> float:
	return IDS.DMG_K if dmg_sum(id) > IDS.DMG_CAP else 1.0


## 记一下（命中确认后调；u = 没打折的底数）
func dmg_add(id: int, u: float) -> void:
	if id == 0 or u <= 0.0:
		return
	if not _dmg.has(id):
		_dmg[id] = []
	(_dmg[id] as Array).append([now, u])


func dmg_half_note() -> void:
	stat["dmg_half"] = int(stat["dmg_half"]) + 1


# ---------- chip 限流（地面状态的真人）----------

## 离下一跳还要多久（0 = 现在能跳）
func chip_left(id: int) -> float:
	if id == 0 or not _chip.has(id):
		return 0.0
	return maxf(IDS.CHIP_GAP - (now - float(_chip[id])), 0.0)


func chip_ok(id: int) -> bool:
	var ok := chip_left(id) <= 0.0
	if not ok:
		stat["chip_drop"] = int(stat["chip_drop"]) + 1
	return ok


func chip_mark(id: int) -> void:
	if id != 0:
		_chip[id] = now
