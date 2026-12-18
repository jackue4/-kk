extends RefCounted
## Boss 助战的通用接口（BA-01，2026-12-15）。负责人：「给游戏中的所有 boss 战加入 ai 陪打，做成一个通用的接口」。
##
## 新 Boss 怎么接：
## · 用 boss_kit 搭的（导演继承 bk_director.gd）：什么都不用写，start() 里已经调了 begin_bk(self)；预警走 BkFx / TbFx 的函数，AI 就会躲；
## · 别的：开打那一刻调一次 begin(spec)。之后全靠 spec 里的回调问，不用再通知（打完 / 脱战由 state 回调看出来）。
##
## spec（带 * 的必填）：
##   key*      String              这场战斗的名字（联机时同一只 Boss 各台机器要一样）
##   host*     Node                队伍挂在谁下面（关卡；它删了队伍跟着没）
##   player* cam                   主角 / 镜头
##   state*    () -> int           1 还在打 · 2 赢了 · 0 没了
##   targets*  () -> Array         现在能打的节点（有 center() 或 aim_point()；有 is_alive() 或 alive；体型 body_r 或 hit_radius()）
##   hit*      (节点, 占总血几分之几, 方向, AI)     结算 AI 的伤害
##   joined    () -> bool          主角算不算在这场战斗里（在 = 玩家之间休战）；默认 state == 1 就算
##   boss      Node3D              站位 / 进场的中心；yaw () -> float 它朝哪（绕背用）；open () -> bool 破绽中
##   ground    (x, z, y) -> float  y 下面站得住的高度；solid (点) -> bool 是不是在楼里
##   taunt     (AI 或 null, 强制) -> bool   让 Boss 盯上这位 AI（null = 还给真人）
##   bullets                       弹幕池（boss_bullets.gd）：AI 会躲
##   eta       float               还有几秒开打（登场演出多长）：AI 踩着点到
##   n / mobile                    人数（默认电脑 12、手机 10）/ 手机档
##   net / auth () -> bool / auth_id () -> int / near (点, 参照) -> 点     联机：谁算、他的 id、循环世界取最近的像
## 同一时刻只有一支队伍（cur）。命令行 --no-aid 关掉；带「-test」的自检默认不来人（别搅了量具），加 --aid 才来。
## 故意不写 class_name：const Aid := preload("res://scripts/boss_aid/ba_aid.gd")。

const Squad := preload("res://scripts/boss_aid/ba_squad.gd")
const Chip := preload("res://scripts/boss_aid/ba_chip.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const LAIR_IN := 70.0            # 巢穴首领：离它这么近、它动手了 → 叫人
const LAIR_OUT := 130.0

static var cur: Node = null
static var _flag := -1


static func enabled() -> bool:
	if _flag < 0:
		_flag = 1
		var force := false
		for a: String in OS.get_cmdline_user_args():
			if a == "--no-aid":
				_flag = 0
				return false
			force = force or a == "--aid" or a.begins_with("--aid-")
			if a.contains("-test") or a.begins_with("--ttb="):
				_flag = 0
		if force:
			_flag = 1
	return _flag == 1


static func busy() -> bool:
	return cur != null and is_instance_valid(cur) and not bool(cur.get("ended"))


## 开打：叫人。已经有一支队伍在别处打着就不再叫（返回 null）
static func begin(spec: Dictionary) -> Node:
	# 房间服的助战由服务端生成、走位和结算，画面归 net_v2/room_actors.gd。这边不建队伍，也就没有本地伤害、仇恨和休战自报
	if Profile.is_remote():
		return null
	if cur != null and is_instance_valid(cur):
		if not bool(cur.get("ended")):
			if str(cur.get("key")) == str(spec["key"]):
				return cur
			return null
		cur.call("hurry")      # 上一场的人还在附近晃：让他们这就散掉，别凭空没了（走完自己删）
	if not enabled():
		spec["n"] = 0      # 不来人，但休战照样算
	var s: Node = Squad.new()
	s.name = "BossAid"
	cur = s
	(spec["host"] as Node).add_child(s)
	s.call("begin", spec)
	var chip: CanvasLayer = Chip.new()
	chip.set("squad", s)
	chip.set("mobile", bool(spec.get("mobile", false)))
	(spec["host"] as Node).add_child(chip)
	return s


## Boss 的 target_id 为负 = 盯着第几位 AI（bk_net.node_of）
static func fighter_node(id: int) -> Node3D:
	return cur.call("node_of", id) if busy() else null


## 循环世界挪了 off
static func shift(off: Vector3) -> void:
	if cur != null and is_instance_valid(cur):
		cur.call("shift", off)


static func _level_calls(spec: Dictionary, lv: Node) -> void:
	if lv.has_method("floor_at"):
		spec["ground"] = func(x: float, z: float, y: float) -> float: return lv.call("floor_at", x, z, y) if is_instance_valid(lv) else 0.0
	elif lv.has_method("ground"):
		spec["ground"] = func(x: float, z: float, _y: float) -> float: return lv.call("ground", x, z) if is_instance_valid(lv) else 0.0
	if lv.has_method("solid_at"):
		spec["solid"] = func(p: Vector3) -> bool: return is_instance_valid(lv) and bool(lv.call("solid_at", p))
	if lv.has_method("near") and lv.has_method("period") and float(lv.call("period")) > 0.0:
		spec["near"] = func(p: Vector3, ref: Vector3) -> Vector3: return lv.call("near", p, ref) if is_instance_valid(lv) else p


# ====================================================================
# boss_kit 的 Boss（涩谷 / 东京铁塔 / 以后的）：bk_director.start() 末尾调
# ====================================================================

static func begin_bk(d: Node) -> void:
	var lv := d.get("level") as Node
	var bn := d.get("bn") as Node
	var bv: Node3D = d.get("boss")
	var spec := {"key": "bk:" + str(d.name), "host": lv, "player": d.get("player"), "cam": d.get("cam"), "mobile": bool(d.get("mobile")),
			"boss": bv, "eta": float(d.get("intro_len")), "net": lv.get("net")}
	_level_calls(spec, lv)
	var h := {"b": bv}      # lambda 里别直接抓 Boss 节点：它收掉以后再调，引擎会报「捕获的对象已释放」
	# D { WAIT, INTRO, FIGHT, WON, OUT }
	spec["state"] = func() -> int:
		if not is_instance_valid(d) or d.get("boss") != h["b"] or not is_instance_valid(h["b"]):
			return 2 if is_instance_valid(d) and int(d.get("state")) >= 3 else 0
		var st := int(d.get("state"))
		return 1 if st == 1 or st == 2 else (2 if st >= 3 else 0)
	spec["joined"] = func() -> bool: return is_instance_valid(d) and bool(d.get("engaged"))
	spec["targets"] = func() -> Array:
		var out: Array = []
		if is_instance_valid(h["b"]):
			for c: Node in h["b"].get_children():
				if c.get("part") != null and c.has_method("part_hit") == false and c.has_method("is_alive"):
					out.append(c)
		return out
	spec["yaw"] = func() -> float: return float(h["b"].get("_yaw")) if is_instance_valid(h["b"]) else 0.0
	spec["open"] = func() -> bool: return is_instance_valid(h["b"]) and int(h["b"].get("state")) == 6      # S.DOWN
	spec["hit"] = func(n: Node3D, frac: float, _dir: Vector3, _f: Node3D) -> void:
		if not is_instance_valid(h["b"]):
			return
		var dmg := frac * float(h["b"].get("max_hp"))
		var own: bool = float(n.get("own_max")) > 0.0
		if n.has_meta("detached"):
			h["b"].call("net_damage", str(n.name), 0.0, dmg * 0.6)      # 大招的界钉 / 日核：帮着拆，主力还是主角
			return
		h["b"].call("net_damage", str(n.name), dmg * (0.75 + 0.25 * float(n.get("mult"))), dmg * 0.5 if own else 0.0)
	spec["taunt"] = func(f: Node3D, force: bool) -> bool:
		if not is_instance_valid(h["b"]):
			return true
		var bs := int(h["b"].get("state"))
		var calm := bs == 2 or bs == 3      # S.IDLE / S.MOVE
		if f == null:
			if not calm and not force:
				return false
			h["b"].remove_meta("ba_taunt")
			h["b"].set("target", null)
			h["b"].set("target_id", int(bn.call("my_id")) if bn != null else 1)
			return true
		if not calm:
			return false
		h["b"].set_meta("ba_taunt", true)
		h["b"].set("target", f)
		h["b"].set("target_id", -(int(f.get("bid")) + 2))
		return true
	if bn != null:
		spec["auth"] = func() -> bool: return not is_instance_valid(bn) or not bool(bn.call("mirror"))
		spec["auth_id"] = func() -> int: return int(bn.call("auth_id")) if is_instance_valid(bn) else 1
	begin(spec)


# ====================================================================
# 剑冢（boss_arena.gd.start 末尾调）
# ====================================================================

static func begin_arena(a: Node3D) -> void:
	var b: Node3D = a.get("boss")
	begin({"key": "arena", "host": a, "player": a.get("player"), "cam": a.get("cam"), "mobile": bool(OS.has_feature("web") or OS.has_feature("mobile")),
		"boss": b, "eta": 3.0, "bullets": a.get("bullets"),
		# F { IDLE, ON, LOST, WON }
		"state": func() -> int:
			if not is_instance_valid(a):
				return 0
			return 1 if int(a.get("state")) == 1 else (2 if int(a.get("state")) == 3 else 0),
		"targets": func() -> Array: return [b] if is_instance_valid(b) else [],
		"hit": func(_n: Node3D, frac: float, dir: Vector3, _f: Node3D) -> void: b.call("aid_damage", frac * float(b.get("max_hp")), dir),
		"yaw": func() -> float: return float(b.get("_yaw"))})


# ====================================================================
# 大世界的巢穴首领（raid_manager._xb_update 每 0.4 秒对活着的首领问一次）
# ====================================================================

static func lair_tick(rm: Node, b: Dictionary) -> void:
	if busy() or Profile.is_remote():
		return
	var pl := rm.get("player") as Player
	var nodes := _lair_nodes(b)
	if nodes.is_empty() or pl == null or pl.dead:
		return
	var hot := false
	for n: Node3D in nodes:
		if n.global_position.distance_to(pl.global_position) < LAIR_IN and (bool(n.call("is_hostile")) or float(n.get("hp")) < float(n.get("hp_max")) - 0.5):
			hot = true
	if not hot:
		return
	var lv := rm.get("level") as Node
	var spec := {"key": "lair%d" % int(b["lid"]), "host": lv, "player": pl, "cam": pl.cam, "mobile": bool(rm.get("mobile")) if rm.get("mobile") != null else false,
			"boss": nodes[0], "eta": 0.0, "net": rm.get("net")}
	_level_calls(spec, lv)
	spec["ground"] = func(x: float, z: float, y: float) -> float: return float(rm.call("_floor", x, z, y)) if is_instance_valid(rm) else 0.0
	var dist := func() -> float:
		var best := INF
		for n: Node3D in _lair_nodes(b):
			best = minf(best, n.global_position.distance_to(pl.global_position))
		return best
	spec["state"] = func() -> int:
		if not is_instance_valid(rm) or not is_instance_valid(pl):
			return 0
		if int(b["state"]) == 2:
			return 2
		return 1 if float(dist.call()) < LAIR_OUT and not pl.dead else 0
	spec["targets"] = func() -> Array:
		var out := _lair_nodes(b)
		for n: Node3D in out.duplicate():
			var br := n.get_node_or_null("ExBoss")
			if br != null:
				for m: Variant in (br.get("_adds") as Array):
					if is_instance_valid(m) and out.size() < 6:
						out.append(m)
		return out
	spec["yaw"] = func() -> float:
		var ns := _lair_nodes(b)
		return (ns[0] as Node3D).rotation.y if not ns.is_empty() else 0.0
	spec["hit"] = func(n: Node3D, frac: float, dir: Vector3, f: Node3D) -> void:
		# 召唤出来的小怪血少：按它自己的血多打几成
		var k := 1.0 if n.has_meta("lair") else 12.0
		n.call("sim_damage", frac * k * float(n.get("hp_max")), dir, f)
	spec["auth"] = func() -> bool: return is_instance_valid(rm) and bool(rm.call("_xb_mine", b))
	spec["auth_id"] = func() -> int: return int(b["owner"])
	var s := begin(spec)
	if s == null:
		return
	# 首领的技能按「战场上所有人」挑目标：把 AI 也算进去
	for n: Node3D in nodes:
		var br := n.get_node_or_null("ExBoss")
		if br != null and not (br.get("targets_fn") as Callable).is_valid():
			br.set("targets_fn", func() -> Array:
				var out: Array = [pl] if is_instance_valid(pl) else []
				var net: Variant = rm.get("net") if is_instance_valid(rm) else null
				if net != null and bool(net.get("active")):
					out.append_array((net.get("remotes") as Dictionary).values())
				if busy() and not bool(cur.get("ended")):      # 首领活得比一队人久（人走了再来是另一队），别抓 s
					out.append_array(cur.get("fighters") as Array)
				return out)


static func _lair_nodes(b: Dictionary) -> Array:
	var out: Array = []
	for k: String in ["node", "node2"]:
		var n: Variant = b.get(k)
		if n != null and is_instance_valid(n) and bool(n.is_alive()):
			out.append(n)
	return out
