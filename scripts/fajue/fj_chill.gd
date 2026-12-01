extends Node
## 法诀 · 寒意 / 冻住 / 碎冰。玄冰锥命中叠一层寒意（目标身边转着几颗冰晶），三层冻住（裹一层冰壳）；
## 飞剑斩中冻住的目标 = 碎冰（伤害翻倍、冰壳炸开）。冻过之后几秒内叠不上寒意（免得一直冻着）。
## 状态记在这个节点里（挂在 Vfx.root 下，全场一个），按目标的实例号查；目标没了自己清。
## 只管本机这一侧的状态和画面：真人被冻是靠命中信息里的 freeze 过网，在对方机器上生效（和霜华同一条路）。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Sfx := preload("res://scripts/sfx.gd")

const MAX := 3
const FREEZE_PVP := 0.8      # 斗法（真人 / AI 修士）：冻得短
const KEEP := 6.0          # 寒意多久不续就散
const FREEZE_T := 1.6
const IMMUNE := 4.5        # 解冻后这么久叠不上
const NODE_NAME := "FjChill"

var _st := {}              # 实例号 → {e, n, t, fz, imm, pips: Array, cage}


static func inst() -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = (load("res://scripts/fajue/fj_chill.gd") as GDScript).new()
		n.name = NODE_NAME
		Vfx.root.add_child(n)
	return n


## 斗法对手：联机的真人木偶、AI 修士（air_foe）、被 AI 打的本机主角。对他们用斗法规则（冻得短、碎冰和倍率打折）
static func is_duelist(e: Node) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if e is Player or e.has_method("pvp_peer"):
		return true
	var sc: Variant = e.get_script()
	return sc is Script and str((sc as Script).resource_path).ends_with("air_foe.gd")


## 冻多久
static func freeze_t(e: Node) -> float:
	return FREEZE_PVP if is_duelist(e) else FREEZE_T


static func _state(e: Node3D) -> Dictionary:
	var c := inst()
	if c == null or not is_instance_valid(e):
		return {}
	var all: Dictionary = c.get("_st")
	var s: Variant = all.get(e.get_instance_id())
	if s is Dictionary:
		return s
	return {}


static func stacks(e: Node3D) -> int:
	return int(_state(e).get("n", 0))


static func is_frozen(e: Node3D) -> bool:
	return float(_state(e).get("fz", 0.0)) > 0.0


## 再叠 add 层会不会冻住（出手前先问：要冻的话这一下的硬直改成冻结时长）
static func would_freeze(e: Node3D, add_n: int) -> bool:
	if add_n <= 0 or not is_instance_valid(e) or inst() == null:
		return false
	var s := _state(e)
	if float(s.get("fz", 0.0)) > 0.0 or float(s.get("imm", 0.0)) > 0.0:
		return false
	return int(s.get("n", 0)) + add_n >= MAX


## 叠寒意。返回这一下有没有冻住
static func add(e: Node3D, n: int) -> bool:
	var c := inst()
	if c == null or not is_instance_valid(e) or n <= 0:
		return false
	return bool(c.call("_add", e, n))


## 不管寒意几层，当场冻住（玄冰狱 / 剑冰合璧）；刚解冻还在免疫期的不冻。返回冻没冻上
static func force_freeze(e: Node3D) -> bool:
	var c := inst()
	if c == null or not is_instance_valid(e):
		return false
	var s := _state(e)
	if float(s.get("fz", 0.0)) > 0.0 or float(s.get("imm", 0.0)) > 0.0:
		return false
	return bool(c.call("_add", e, MAX))


## 全场的寒意 / 冻结都清掉（自检换用例时用）
static func clear_all() -> void:
	var c := inst()
	if c != null:
		c.call("_exit_tree")


## 碎冰之后马上能再冻，并带上一层寒意（心法「剑心」）
static func rechill(e: Node3D) -> void:
	var c := inst()
	if c == null or not is_instance_valid(e):
		return
	var all: Dictionary = c.get("_st")
	var s: Variant = all.get(e.get_instance_id())
	if s is Dictionary:
		(s as Dictionary)["imm"] = 0.0
	c.call("_add", e, 1)


## 碎冰：冻着的话炸开、返回 true
static func shatter(e: Node3D, dir: Vector3) -> bool:
	var c := inst()
	if c == null or not is_instance_valid(e):
		return false
	return bool(c.call("_shatter", e, dir))


func _ready() -> void:
	process_priority = 20


func _entry(e: Node3D) -> Dictionary:
	var id := e.get_instance_id()
	if not _st.has(id):
		_st[id] = {"e": e, "n": 0, "t": 0.0, "fz": 0.0, "imm": 0.0, "pips": [], "cage": null, "spin": randf() * TAU}
	return _st[id]


func _add(e: Node3D, n: int) -> bool:
	var s := _entry(e)
	if float(s["fz"]) > 0.0 or float(s["imm"]) > 0.0:
		return false
	s["n"] = mini(int(s["n"]) + n, MAX)
	s["t"] = KEEP
	if int(s["n"]) >= MAX:
		_freeze(e, s)
		return true
	_sync_pips(s)
	return false


func _freeze(e: Node3D, s: Dictionary) -> void:
	s["n"] = 0
	s["fz"] = freeze_t(e)
	_sync_pips(s)
	var c := Proj.aim_of(e)
	var w := 1.5 + Proj.body_r(e) * 1.6
	var h := 2.3 + Proj.body_r(e) * 1.4
	s["cage"] = FjFx.ice_block(c - Vector3(0.0, h * 0.5, 0.0), w, h)
	s["h"] = h
	FjFx.freeze_fx(c, false)
	Sfx.play("ice_form", -3.0, 1.0)


func _shatter(e: Node3D, dir: Vector3) -> bool:
	var id := e.get_instance_id()
	if not _st.has(id):
		return false
	var s: Dictionary = _st[id]
	if float(s["fz"]) <= 0.0:
		return false
	s["fz"] = 0.0
	s["imm"] = IMMUNE
	_drop_cage(s)
	FjFx.shatter_fx(Proj.aim_of(e), dir)
	Sfx.play("ice_shatter", 0.0, 0.92)
	return true


func _drop_cage(s: Dictionary) -> void:
	var cage: Variant = s.get("cage")
	if is_instance_valid(cage):
		(cage as Node).queue_free()
	s["cage"] = null


func _sync_pips(s: Dictionary) -> void:
	var pips: Array = s["pips"]
	var want := int(s["n"])
	while pips.size() > want:
		var p: Variant = pips.pop_back()
		if is_instance_valid(p):
			(p as Node).queue_free()
	while pips.size() < want:
		var mi := MeshInstance3D.new()
		mi.mesh = FjMesh.shard()
		mi.material_override = FjFx.ice_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Vfx.root.add_child(mi)
		mi.scale = Vector3.ONE * 0.05
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale", Vector3.ONE * 0.42, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pips.append(mi)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	for id: int in _st.keys():
		var s: Dictionary = _st[id]
		var e: Variant = s["e"]
		if not is_instance_valid(e) or not Proj.alive(e):
			_clear(s)
			_st.erase(id)
			continue
		var en := e as Node3D
		var c := Proj.aim_of(en)
		s["spin"] = float(s["spin"]) + dt * 2.6
		if float(s["fz"]) > 0.0:
			s["fz"] = float(s["fz"]) - dt
			var cage: Variant = s.get("cage")
			if is_instance_valid(cage):
				(cage as Node3D).global_position = c - Vector3(0.0, float(s.get("h", 2.3)) * 0.5, 0.0)
			if float(s["fz"]) <= 0.0:
				# 到时间自己化开（没被碎冰）
				s["fz"] = 0.0
				s["imm"] = IMMUNE
				if is_instance_valid(cage):
					FjFx.fragments(c, "ice", 5, 5.0, 0.36, Vector3.DOWN * 0.3, 0.45)
				_drop_cage(s)
		elif float(s["imm"]) > 0.0:
			s["imm"] = float(s["imm"]) - dt
		elif int(s["n"]) > 0:
			s["t"] = float(s["t"]) - dt
			if float(s["t"]) <= 0.0:
				s["n"] = 0
				_sync_pips(s)
		var pips: Array = s["pips"]
		var r := 0.85 + Proj.body_r(en)
		for i in pips.size():
			var p: Variant = pips[i]
			if not is_instance_valid(p):
				continue
			var a := float(s["spin"]) + TAU * float(i) / float(MAX)
			var mi := p as MeshInstance3D
			mi.global_position = c + Vector3(cos(a) * r, 0.45 + 0.12 * sin(a * 2.0), sin(a) * r)
			mi.rotation = Vector3(-1.2, -a, 0.0)
		if int(s["n"]) == 0 and float(s["fz"]) <= 0.0 and float(s["imm"]) <= 0.0:
			_clear(s)
			_st.erase(id)


func _clear(s: Dictionary) -> void:
	_drop_cage(s)
	for p: Variant in (s["pips"] as Array):
		if is_instance_valid(p):
			(p as Node).queue_free()
	(s["pips"] as Array).clear()


func _exit_tree() -> void:
	for id: int in _st.keys():
		_clear(_st[id])
	_st.clear()
