extends RefCounted
## 战斗体登记表（2026-11-30 化龙三期 §四，设计 _tasks/fruit/DESIGN3.md）：「谁在场、谁和谁敌对、按优先级挑一个打」。
## 登记仍用 Godot 的分组。按帧缓存组员和适配字段，查询时用当前位置和生死结算。
##   · 通用战斗体（召出的飞龙、以后的灵宠）—— 本身就实现了接口（combatant.gd）
##   · 本机主角（"player" 组）、远端玩家木偶 / 野怪 / AI 修士 / 木桩—— 共用按节点回收的 Ref 适配器，类不用改
## 用法：
##   var CR := preload("res://scripts/combat/combat_registry.gd")
##   CR.register(n) / CR.unregister(n)                                   # combatant.gd 进树自己登记，一般不用手调
##   CR.query(tree, pos, radius, filter)  -> Array（Combatant 节点 / Ref）  # filter = Callable(c) -> bool 或 {team_not, kinds, alive}
##   CR.pick_target(from, ["pet", "player", "mob"], radius, center)       # 按类别优先级挑：先灵宠，没有再玩家，再野怪；同类取最近
##   CR.hostile(a, b) · CR.team_of(node) · CR.kind_of(node) · CR.adapt(node) · CR.node_of(c)
## 类别：pet（灵宠）· summon（召唤物）· player（玩家 / 远端玩家 / 擂台陪练 / AI 修士）· mob（野怪 / 木桩 / 刀客 / 首领）。
## 节点上挂 meta "combat_kind" / "combat_team" 可以改判（自检里让木桩扮玩家）。
## 故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")
const GROUP := &"combatants"
# 保留原生组、主角、旧敌人组的先后顺序，因为同距离目标用遍历顺序决胜。
const ALL_GROUPS := [GROUP, &"player", &"enemies", &"swordsmen", &"air_foes"]
const TEAM_WILD := -1         # 野怪：和谁都敌对
const TEAM_AI := -2           # AI 修士 / 擂台陪练
const KINDS := ["pet", "summon", "player", "mob"]


# 只存一份组员快照。Ref 按仍在树里的节点 id 保存，节点退出时删除。
static var _all_groups := Proj.GroupFrameCache.new()
static var _all_combatants: Array = []
static var _all_nodes: Array[Node3D] = []
static var _registered_queued: Array[bool] = []
static var _refs: Dictionary[int, Ref] = {}


## 非通用战斗体的适配。帧快照刷新时写入普通字段，避免每次筛选都调 Callable。
class Ref extends RefCounted:
	var n: Node3D
	var team := 0
	var owner_peer := 0
	var kind := "mob"

	func node() -> Node3D:
		return n if is_instance_valid(n) else null

	func is_alive() -> bool:
		return is_instance_valid(n) and Proj.alive(n)

	func center() -> Vector3:
		return Proj.aim_of(n) if is_instance_valid(n) else Vector3.ZERO

	func hurt_radius() -> float:
		return Proj.body_r(n) if is_instance_valid(n) else 0.0

	func hp_ratio() -> float:
		if is_instance_valid(n) and n.has_method("hp_ratio"):
			return float(n.call("hp_ratio"))
		return 1.0

	## 受击：from = 出手的节点（召唤物 / 灵宠 / 玩家）。本机主角走它自己的受击结算（能挡、能闪）；别的照老约定 air_hit
	func receive_hit(info: Dictionary, from: Node = null) -> int:
		if not is_instance_valid(n):
			return -1
		var src: Node3D = from as Node3D if is_instance_valid(from) and from is Node3D else null
		if n is Player:
			var p := n as Player
			if p.dead:
				return -1
			var s: Node3D = src if src != null else p
			if p.st == Player.St.AIR:
				return p.air.receive_attack(s, info)
			return p.melee.receive_attack(s, {"dmg": float(info.get("dmg", 0.0)), "heavy": bool(info.get("heavy", false)),
					"block_pst": 14.0, "hit_pst": 10.0, "dir": info.get("dir", Vector3.FORWARD)})
		if n.has_method("air_hit"):
			return int(n.call("air_hit", src, info))
		if n.has_method("receive_hit"):
			return int(n.call("receive_hit", src, info))
		return -1


static func register(n: Node) -> void:
	if is_instance_valid(n) and not n.is_in_group(GROUP):
		n.add_to_group(GROUP)


static func unregister(n: Node) -> void:
	if is_instance_valid(n) and n.is_in_group(GROUP):
		n.remove_from_group(GROUP)


static func is_native(c: Variant) -> bool:
	return is_instance_valid(c) and c is Node and (c as Node).has_method("is_combatant")


## c 对应的场景节点（通用战斗体 = 它自己；Ref = 被包的节点；已释放 = null）
static func node_of(c: Variant) -> Node3D:
	if c is Ref:
		return (c as Ref).node()
	if is_instance_valid(c) and c is Node3D:
		return c as Node3D
	return null


static func _alive(c: Variant) -> bool:
	if c is Ref:
		return (c as Ref).is_alive()
	return is_instance_valid(c) and c is Node and (c as Node).has_method("is_alive") and bool((c as Node).call("is_alive"))


static func _center(c: Variant) -> Vector3:
	if c is Ref:
		return (c as Ref).center()
	if is_instance_valid(c) and c is Node3D:
		var n := c as Node3D
		return n.call("center") if n.has_method("center") else n.global_position
	return Vector3.ZERO


static func _radius(c: Variant) -> float:
	if c is Ref:
		return (c as Ref).hurt_radius()
	if is_instance_valid(c) and c is Node and (c as Node).has_method("hurt_radius"):
		return float((c as Node).call("hurt_radius"))
	return 0.0


static func get_team(c: Variant) -> int:
	if c is Ref:
		return (c as Ref).team
	if is_native(c):
		return int((c as Node).get("team"))
	return team_of(c as Node) if is_instance_valid(c) and c is Node else 0


static func get_kind(c: Variant) -> String:
	if c is Ref:
		return (c as Ref).kind
	if is_native(c):
		return str((c as Node).get("kind"))
	return kind_of(c as Node) if is_instance_valid(c) and c is Node else ""


# ---------- 判队伍 / 类别 ----------

## 当前联机（主角身上的 meta "net"：大世界 net.gd 或擂台 arena_net.gd）；没联网 = null
static func net_of(tree: SceneTree) -> Node:
	if tree == null:
		return null
	var p := tree.get_first_node_in_group("player")
	if p == null or not p.has_meta("net"):
		return null
	var nv: Variant = p.get_meta("net")
	if not is_instance_valid(nv) or not (nv is Node) or not bool((nv as Node).get("active")):
		return null
	return nv as Node


## 本机主角的队伍（联机 = 房间里的队伍号；单机 = 1）
static func my_team(tree: SceneTree) -> int:
	var net := net_of(tree)
	if net != null and net.has_method("my_team"):
		return int(net.call("my_team"))
	return 1


## 某个联机编号的队伍（不知道 = 和我不同的一个号）
static func peer_team(tree: SceneTree, peer: int) -> int:
	var net := net_of(tree)
	if net != null:
		if peer == int(net.get("my_id")):
			return my_team(tree)
		var pl: Variant = net.get("players")
		if pl is Dictionary and (pl as Dictionary).has(peer):
			return int(((pl as Dictionary)[peer] as Dictionary).get("team", 1000 + peer))
	return 1000 + peer


static func team_of(n: Node) -> int:
	if not is_instance_valid(n):
		return 0
	if n.has_meta("combat_team"):
		return int(n.get_meta("combat_team"))
	if n.has_method("is_combatant"):
		return int(n.get("team"))
	if n is Player:
		return my_team(n.get_tree())
	if n.has_method("pvp_peer"):
		# 远端玩家木偶：队友 = 我的队；别队按名单
		if bool(n.get("mate")):
			return my_team(n.get_tree())
		return peer_team(n.get_tree(), int(n.call("pvp_peer")))
	if kind_of(n) == "player":
		return TEAM_AI
	return TEAM_WILD


static func kind_of(n: Node) -> String:
	if not is_instance_valid(n):
		return ""
	if n.has_meta("combat_kind"):
		return str(n.get_meta("combat_kind"))
	if n.has_method("is_combatant"):
		return str(n.get("kind"))
	if n is Player or n.has_method("pvp_peer") or n.has_meta("inh_pvp_cap"):
		return "player"
	var s: Variant = n.get_script()
	if s is Script and (s as Script).resource_path.get_file() == "air_foe.gd":
		return "player"      # AI 修士 / 擂台陪练：按玩家算
	return "mob"


## 包一层（通用战斗体原样返回）。新 Ref 立即初始化，已有 Ref 随快照刷新。
static func adapt(n: Node3D, refresh_fields := false) -> Variant:
	if not is_instance_valid(n):
		return null
	if n.has_method("is_combatant"):
		return n
	var id := n.get_instance_id()
	var r: Ref = _refs.get(id)
	if r == null:
		r = Ref.new()
		r.n = n
		refresh_fields = true
		# 未进树的节点没有退树信号。只缓存能在退树时立刻回收的适配器。
		if n.is_inside_tree():
			_refs[id] = r
			n.tree_exited.connect(_forget_ref.bind(id), CONNECT_ONE_SHOT)
	if refresh_fields:
		r.kind = kind_of(n)
		r.team = team_of(n)
		r.owner_peer = int(n.call("pvp_peer")) if n.has_method("pvp_peer") else 0
	return r


static func _forget_ref(id: int) -> void:
	_refs.erase(id)


static func hostile(a: Variant, b: Variant) -> bool:
	var ta := get_team(a)
	var tb := get_team(b)
	return ta != tb


# ---------- 查询 ----------

static func _static_init() -> void:
	_all_groups.scene_cleared.connect(_clear_all_snapshot)


static func _clear_all_snapshot() -> void:
	# 换场后即使没有新查询，也可释放上一关的快照。各节点退出时会从适配表删除。
	_all_combatants = []
	_all_nodes.clear()
	_registered_queued.clear()


## 场上所有战斗体（通用的 + 包好的玩家 / 木偶 / 野怪）。返回只读快照。
static func all(tree: SceneTree) -> Array:
	if tree == null:
		return []
	var new_frame := _all_groups.update(tree, ALL_GROUPS)
	var rebuild := new_frame
	var registered: Array = _all_groups.members[0]
	if new_frame:
		_registered_queued.resize(registered.size())
	for i in registered.size():
		var n: Variant = registered[i]
		var queued: bool = not is_instance_valid(n) or n.is_queued_for_deletion()
		if _registered_queued[i] != queued:
			_registered_queued[i] = queued
			rebuild = true
	if not rebuild:
		# 同帧沿用成员和顺序，只校验节点生命周期，避免向调用方返回已离场的节点或适配器。
		for n: Variant in _all_nodes:
			if not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
				rebuild = true
				break
	if not rebuild:
		return _all_combatants

	# 原生组在 queue_free 后立刻不占优先位。若同时在旧分组，用同一快照按旧组顺序回退。
	var out: Array = []
	var seen := {}
	_all_nodes.clear()
	for i in _all_groups.members.size():
		for n: Variant in _all_groups.members[i]:
			if not is_instance_valid(n) or not n is Node3D or not (n as Node3D).is_inside_tree():
				continue
			if i == 0 and n.is_queued_for_deletion():
				continue
			var id: int = n.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				_all_nodes.append(n)
				out.append(n if i == 0 else adapt(n as Node3D, new_frame))
	out.make_read_only()
	_all_combatants = out
	return _all_combatants

## pos 周围 radius 米内（算上受击半径）的战斗体。filter：Callable(c) -> bool，或字典
## {"team_not": 队伍号（排除这一队）, "kinds": [类别…], "alive": true（缺省只要活的）, "skip": [节点…]}
static func query(tree: SceneTree, pos: Vector3, radius: float, filter: Variant = null) -> Array:
	var out: Array = []
	var fd: Dictionary = filter if filter is Dictionary else {}
	var fc: Callable = filter if filter is Callable else Callable()
	var want_alive := bool(fd.get("alive", true))
	var kinds: Array = fd.get("kinds", [])
	var skip: Array = fd.get("skip", [])
	for c: Variant in all(tree):
		if want_alive and not _alive(c):
			continue
		if fd.has("team_not") and get_team(c) == int(fd["team_not"]):
			continue
		if not kinds.is_empty() and not kinds.has(get_kind(c)):
			continue
		if not skip.is_empty() and skip.has(node_of(c)):
			continue
		if _center(c).distance_to(pos) - _radius(c) > radius:
			continue
		if fc.is_valid() and not bool(fc.call(c)):
			continue
		out.append(c)
	return out


## 按类别优先级挑一个敌对目标：priorities 里排前面的类别先挑，同类里取离 at 最近的（at 缺省 = from 的中心）。
## from = 出手的一方（通用战斗体 / 节点 / Ref：按它的队伍判敌对）；radius 以 at 为圆心。没有返回 null
static func pick_target(from: Variant, priorities: Array, radius: float, at := Vector3.INF, skip: Array = []) -> Variant:
	var fn := node_of(from)
	if fn == null or not fn.is_inside_tree():
		return null
	var tree := fn.get_tree()
	var c0 := at if at != Vector3.INF else _center(from)
	var my := get_team(from)
	var pool := query(tree, c0, radius, {"team_not": my, "skip": skip + [fn]})
	for k: Variant in priorities:
		var best: Variant = null
		var bd := INF
		for c: Variant in pool:
			if get_kind(c) != str(k):
				continue
			var d := _center(c).distance_to(c0) - _radius(c)
			if d < bd:
				bd = d
				best = c
		if best != null:
			return best
	return null


## c 现在的类别在 priorities 里排第几（不在表里 = 表长）
static func rank(c: Variant, priorities: Array) -> int:
	var i := priorities.find(get_kind(c))
	return i if i >= 0 else priorities.size()
