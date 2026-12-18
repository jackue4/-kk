extends RefCounted
## 本人低频快照供两套界面共用。没有本地倒计时、目标或令牌，界面也不会修改实际技能时钟。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const STEP := 0.05
var id := ""
var active := false
var fruit_t := 0.0
var weak_t := 0.0
var cd_t := 0.0
var attack_ticks := -1
var attack_wait := 0
# 攻键火候、蓄力与四槽的能量分开绘制，不能共用当前按键状态。
var attack_ring := -1.0
var ring_mode := 0
var _span := 0.0
var _aw := 0
var _charges := Vector2i.ZERO
var _slots: Array[Dictionary] = []


func clear() -> void:
	id = ""
	active = false
	fruit_t = 0.0
	weak_t = 0.0
	cd_t = 0.0
	_span = 0.0
	_aw = 0
	attack_ticks = -1
	attack_wait = 0
	attack_ring = -1.0
	ring_mode = 0
	_charges = Vector2i.ZERO
	_slots.clear()


static func _count(v: Variant, limit: int) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= 0 and v <= limit and int(v) == v


static func _pair(v: Variant, limit: int) -> bool:
	return v is Array and v.size() == 2 and _count(v[0], limit) and _count(v[1], limit) and v[1] > 0 and v[0] <= v[1]


func receive(row: Variant, current: String, awake: bool, fire: Variant, mp: float, allowed: Array) -> void:
	# 缺字段的是旧端，坏字段也不得沿用上一口火量或上一次变身。只接受白名单里的本命。
	clear()
	if not row is Dictionary or not row.get("id") is String or row.id not in allowed:
		return
	var time: Variant = row.get("time")
	if not time is Array or time.size() != 4:
		return
	for v: Variant in time:
		if not _count(v, 2400):
			return
	if time[1] <= 0 or time[2] > time[1] or time[3] > 30:
		return
	if current == "":
		if row.has("skills") or time[0] != 0 or (time[2] == 0 and time[3] == 0):
			return
		id = row.id
		_span = float(time[1]) * STEP
		cd_t = float(time[2]) * STEP
		weak_t = float(time[3]) * STEP
		return
	var s: Variant = row.get("skills")
	if row.id != current or time[2] != 0 or time[3] != 0 or not _count(row.get("lv"), Defs.MAX_LV) or row.lv < 1 \
			or not s is Dictionary or not _count(s.get("aw"), 4) or (not awake and s.aw > 0):
		return
	var bars: Variant = s.get("slots")
	if not bars is Array or bars.size() != 12:
		return
	for i in 4:
		var cost: Variant = bars[i * 3 + 2]
		if not _count(bars[i * 3], 2400) or not _count(bars[i * 3 + 1], 2400) \
				or not (cost is int or cost is float) or not is_finite(cost) or cost < 0 or cost > 10000:
			return
	var fuel: Variant = s.get("fuel")
	if current == "hualong":
		if not _pair(fuel, 80) or fuel[1] != (80 if s.aw > 0 else 60):
			return
		if fire is Array and fire.size() == 2 and _count(fire[0], 48) and _count(fire[1], 24):
			attack_ticks = int(fire[0])
			attack_wait = int(fire[1])
	elif s.has("fuel"):
		return
	# 分段掌取三掌或五掌，弹药型只有常态 E 有库存。不能混用两种回转。
	if s.has("charges"):
		var capacity := 0
		if current == "jingang_fozhang":
			capacity = 5 if s.aw > 0 else 3
		elif current in ["zhusha_pilidan", "zhuying_feixing"] and s.aw == 0:
			capacity = 2 if current == "zhuying_feixing" else 3
		if capacity == 0 or not _pair(s.charges, capacity) or s.charges[1] != capacity:
			clear()
			return
		_charges = Vector2i(int(s.charges[0]), int(s.charges[1]))
	# 攻键取真实蓄力或过热，专属技能格只用本人的本轮量条，客户端不从目标身高估算。
	var gauge: Variant = row.get("gauge")
	var energy_slot := -1
	if gauge is Array and gauge.size() == 2 and _count(gauge[0], 1000) and _count(gauge[1], 3):
		if current == "leishen_zeus" or current == "lihuo_hulu" and gauge[1] <= 2:
			attack_ring = float(gauge[0]) / 1000.0
			ring_mode = int(gauge[1])
		elif current in ["xuantie_benleiquan", "canghai_mingzhu", "baixiao_yufeng"] and gauge[1] == 0:
			energy_slot = 1 if current == "baixiao_yufeng" else 0
	id = current
	active = true
	_span = float(time[1]) * STEP
	fruit_t = float(time[0]) * STEP
	_aw = int(s.aw)
	# 每次收到状态只合成四格，后续重绘不重复查表或拼装资源字典。
	for i in 4:
		var def := Defs.skill_row(id, i)
		var cost := float(bars[i * 3 + 2])
		var left := float(bars[i * 3])
		var locked: bool = row.lv < def.unlock
		var name: String = def.awake_name if i < _aw and def.awake_name != "" else def.name
		var slot := {"name": name, "dragon": true, "aw": i < _aw, "locked": locked, "unlock_lv": def.unlock,
				"mp": cost, "left": left * STEP, "ready": not locked and left == 0 and mp >= cost,
				"cd_ratio": minf(1.0, left / maxf(1.0, float(bars[i * 3 + 1])))}
		if i == energy_slot:
			slot["energy"] = float(gauge[0]) / 1000.0
		if i == 0 and fuel is Array:
			slot["energy"] = float(fuel[0]) / float(fuel[1])
			if fuel[0] > 0 and fuel[0] < fuel[1]:
				slot["fuel"] = slot.energy
				slot["fuel_s"] = float(fuel[0]) * STEP
		_slots.append(slot)


func skill_info(i: int) -> Dictionary:
	return _slots[i] if active and i >= 0 and i < 4 else {}


func skill_charges(i: int) -> Vector2i:
	return _charges if i == 0 else Vector2i.ZERO


# 颜色沿用 lz_charge.btn_ring 与 kit_lihuo_hulu.btn_ring，本地时间只驱动颜色闪动。
func ring_color() -> Color:
	if id == "leishen_zeus":
		var col := Color(1.0, 0.82, 0.45) if _aw > 0 else Color(0.78, 0.88, 1.0)
		if ring_mode == 3:
			return Color.WHITE
		return col.darkened(0.45 if ring_mode == 0 else 0.15 if ring_mode == 1 else 0.0)
	var now := Time.get_ticks_msec()
	if ring_mode == 2:
		return Color.WHITE if now % 160 < 80 else Color(0.42, 0.46, 0.54)
	var color := Color(1.0, 0.24, 0.1) if ring_mode == 1 else Color(1.0, 0.66, 0.2)
	if _aw > 0:
		color = Color(0.68, 0.88, 1.0) if ring_mode == 1 else Color(0.36, 0.66, 1.0)
	if attack_ring >= 0.9:
		color = color.lerp(Color.WHITE, 0.25 * (1.0 + sin(now * 0.02)))
	return color


func ratio() -> float:
	return minf(1.0, fruit_t / _span) if active else 0.0


func cd_ratio() -> float:
	return cd_t / _span if _span > 0.0 else 0.0


func display_name() -> String:
	return Defs.name_of(id)


func any_awakened() -> bool:
	return _aw > 0
