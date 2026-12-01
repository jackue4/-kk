extends RefCounted
## 战斗体登记表（2026-11-30 化龙三期 §四，设计 _tasks/fruit/DESIGN3.md）：「谁在场、谁和谁敌对、按优先级挑一个打」。
## 不存状态：登记就是 Godot 的分组（combatant.gd 进树时进 "combatants" 组），查询时现扫：
##   · 通用战斗体（召出的飞龙、以后的灵宠）—— 本身就实现了接口（combatant.gd）
##   · 本机主角（"player" 组）、远端玩家木偶 / 野怪 / AI 修士 / 木桩（Proj.targets 的那几个组）—— 现包一层 Ref 适配，类不用改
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
const GROUP := "combatants"
const LEGACY := ["enemies", "swordsmen", "air_foes"]
const TEAM_WILD := -1         # 野怪：和谁都敌对
const TEAM_AI := -2           # AI 修士 / 擂台陪练
const KINDS := ["pet", "summon", "player", "mob"]


## 非通用战斗体（玩家 / 远端玩家 / 野怪）的适配：查询时现包，不进树、不缓存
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


## 包一层（通用战斗体原样返回）
static func adapt(n: Node3D) -> Variant:
	if not is_instance_valid(n):
		return null
	if n.has_method("is_combatant"):
		return n
	var r := Ref.new()
	r.n = n
	r.kind = kind_of(n)
	r.team = team_of(n)
	r.owner_peer = int(n.call("pvp_peer")) if n.has_method("pvp_peer") else 0
	return r


static func hostile(a: Variant, b: Variant) -> bool:
	var ta := get_team(a)
	var tb := get_team(b)
	return ta != tb


# ---------- 查询 ----------

## 场上所有战斗体（通用的 + 包好的玩家 / 木偶 / 野怪）
static func all(tree: SceneTree) -> Array:
	var out: Array = []
	if tree == null:
		return out
	var seen := {}
	for n: Node in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and n is Node3D and not n.is_queued_for_deletion():
			out.append(n)
			seen[n.get_instance_id()] = true
	for n: Node in tree.get_nodes_in_group("player"):
		if is_instance_valid(n) and n is Node3D and not seen.has(n.get_instance_id()):
			seen[n.get_instance_id()] = true
			out.append(adapt(n as Node3D))
	for g: String in LEGACY:
		for n: Node in tree.get_nodes_in_group(g):
			if is_instance_valid(n) and n is Node3D and not seen.has(n.get_instance_id()):
				seen[n.get_instance_id()] = true
				out.append(adapt(n as Node3D))
	return out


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
