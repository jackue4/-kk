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
##   stock     Node                备料（Stock，手机 / 网页才有）：这场来的人用哪些传承从它那里拿
## 同一时刻只有一支队伍（cur）。命令行 --no-aid 关掉；带「-test」的自检默认不来人（别搅了量具），加 --aid 才来。
## 故意不写 class_name：const Aid := preload("res://scripts/boss_aid/ba_aid.gd")。

const Squad := preload("res://scripts/boss_aid/ba_squad.gd")
const Chip := preload("res://scripts/boss_aid/ba_chip.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const RoomMode := preload("res://scripts/net_v2/room_mode.gd")

const Sfx := preload("res://scripts/sfx.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const MemTier := preload("res://scripts/mem_tier.gd")

const LAIR_IN := 70.0            # 巢穴首领：离它这么近、它动手了 → 叫人
const LAIR_OUT := 130.0

static var cur: Node = null
static var _flag := -1
static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")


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
	# 旧的服务端模拟自己生成助战，画面归 net_v2/room_actors.gd，这边不建队伍。野外图首领在本机打（RoomMode），照单机叫人
	if Profile.is_remote() and not RoomMode.on:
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
# 备料（手机 / 网页）
# ====================================================================

## 导演建好时调：手机 / 网页单线程，招式库、姿势包、传承脚本、音效头一回用都要现读现编，挤在开打那几秒里一卡一卡的。
static func stock(d: Node) -> void:
	if not _lean or not enabled():
		return
	var s := Stock.new()
	s.name = "AidStock"
	s.dir = d
	d.add_child(s)


## 黑幕里每帧读一点，总共最多占 COVER_US；没读完的留到首领预警那一分钟里隔一会儿读一个。引用攥在这个节点上，跟着关卡一起放掉
class Stock extends Node:
	const COVER_US := 3500000
	const FRAME_US := 20000      # 黑幕里一帧读到这么久就停
	const CLIPS := "res://scripts/brawl/brawl_clips.res"
	# 剑和法诀轮盘的模型：每造一把都重新 load，没人攥着就每次从头读一遍
	const MODELS := ["res://assets/weapons/dao08.glb", "res://assets/models/fajue/feng_huo_lun.glb"]
	# 打起来马上会响、网页开机又没解码的短音（合起来十秒出头）
	const SOUNDS := ["hit_02", "hit_03", "swing_02", "swing_03", "hit_crit", "hurt", "kill", "xp_absorb", "blade_cut", "blade_draw",
			"sword_qi", "sheath", "skill_sword", "skill_ready", "ult_ready", "cut_burst", "mag_cast", "ui_toast", "loot_drop",
			"loot_common", "loot_rare", "brk_concrete_s", "lock_on"]

	var dir: Node = null
	var bag: Array = []          # 今天的传承顺序（开打以后清空）
	var spent := 0               # 黑幕里已经花了多少微秒
	var _hold := {}              # 路径 → 资源
	var _said := false
	var _open_up := false        # 黑幕揭过了（离场那次黑幕不再读）
	var _base: Array = ["clips"]
	var _kits: Array = []
	var _ph := -1
	var _look := 0.0
	var _gap := 0.0
	var _pace := 0.0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_base.append_array(MODELS)
		for s: String in SOUNDS:
			_base.append("~" + s)
		_base.append("boss")
		for id: String in (load("res://scripts/inherit/inherit_registry.gd") as GDScript).call("ids"):
			var p := InhDefs.conv_path(id, "poses")
			if ResourceLoader.exists(p):
				_base.append(p)

	func _process(dt: float) -> void:
		var m: Variant = dir.get("main")
		if m != null and is_instance_valid(m) and bool((m as Node).get("_switching")):
			if _open_up or spent >= COVER_US:
				return
			var t0 := Time.get_ticks_usec()
			if _base.is_empty() and bag.is_empty():
				_pick()
			while _step() and Time.get_ticks_usec() - t0 < FRAME_US:
				pass
			spent += Time.get_ticks_usec() - t0
			if not _said and _base.is_empty() and _kits.is_empty() and not bag.is_empty():
				_said = true
				print("[boss-aid] 助战备齐：%d 样，黑幕里花了 %d ms" % [_hold.size(), spent / 1000])
			return
		if not _open_up:
			_open_up = true
			if not _said:
				print("[boss-aid] 助战没备齐：读了 %d 样 %d ms，还差 %d 样和 %d 套招式" % [_hold.size(), spent / 1000, _base.size(), _kits.size()])
		_look -= dt
		if _look <= 0.0:
			_look = 0.5
			var ev: Variant = dir.get("event")
			var ph := int((ev as Node).get("phase")) if ev != null and is_instance_valid(ev) else 0
			if ph != _ph:
				_ph = ph
				if ph == 1:          # 预警：离开打还有一分钟，摊开读。重新掷一次：进图以后可能跨了天，读过的会跳过
					bag = []
					_pick()
					var n := float(_base.size())
					for e: Array in _kits:
						n += 9.0 if e.size() > 2 else 1.0      # 还没拆开的一枚有八九个文件
					_pace = clampf(float(ev.call("left")) * 0.85 / maxf(n, 1.0), 0.1, 1.2)
				elif ph == 2:
					_pace = 0.25
				elif ph == 3 and bag.is_empty():      # 打完了：没备完的不用再读；低内存档把这场的脚本也放掉
					_kits.clear()
					if MemTier.low_mem:
						for p: String in _hold.keys():
							if p.ends_with(".gd"):
								_hold.erase(p)
		if _pace <= 0.0 or (_base.is_empty() and _kits.is_empty()):
			return
		_gap -= dt
		if _gap <= 0.0:
			_gap = _pace
			_step()

	## 今天这只首领的助战用哪几枚传承。不等服务端的消息，黑幕里就能先备好，之后每一场都是这几枚，不用再编
	func _pick() -> void:
		if MemTier.low_mem or not bag.is_empty():
			return      # 低内存档不提前占内存，来的人定了再读
		var r := _keep(CLIPS)
		if r == null or not r.has_meta("clips"):
			return
		var ids: Array = []
		for c: Dictionary in r.get_meta("clips"):
			var id := str(c["id"])
			if not id.begins_with("hero:") and not ids.has(id) and InhDefs.has(id) and InhDefs.playable(id):
				ids.append(id)
		bag = Squad.order_of(str(dir.get("room_id")), ids)
		_queue(bag.slice(0, Squad.KINDS + 1))      # 多备一枚：主角绑着的那枚会让开

	## 这场真来的是这些人（联机的名单是别人掷的）：还没备的赶紧补
	func want(roster: Array) -> void:
		bag = []
		var ids: Array = []
		for r: Array in roster:
			ids.append(str(r[1]))
		_queue(ids)
		_pace = 0.25      # 人飞过来要好几秒，到了也不会马上全吃下传承，不用挤着读

	func _queue(ids: Array) -> void:
		_kits.clear()
		var hx := load("res://scripts/hero_fx.gd") as GDScript
		var files: Dictionary = hx.get_script_constant_map()["UNLOCK_FILES"]
		for id: String in ids:
			# 先读被依赖的小模块，最后读技能本身和外形，一次只编一个
			var def := InhDefs.def_path(id)
			if def != "":
				_kits.append([id, def])
		for id: String in ids:
			_kits.append([id, "", files])

	func _open(id: String, files: Dictionary) -> void:
		var d: Dictionary = InhDefs.get_def(id)
		var kit := str(d.get("kit", ""))
		var jobs: Array = []
		for stem: String in str(files.get(kit.get_file().get_basename(), "")).split(" ", false):
			jobs.append([id, ("res://scripts" + stem if stem.begins_with("/") else kit.get_base_dir().path_join(stem)) + ".gd"])
		jobs.append([id, kit])
		jobs.append([id, str(d.get("look", ""))])
		# 身上挂的小件有的到用的时候才 load，不在那张表里：同一个文件夹剩下的也带上（walk_ 是走查用的）
		if kit.begins_with("res://scripts/inherit/"):
			for f: String in ResourceLoader.list_directory(kit.get_base_dir()):
				if f.ends_with(".gd") and not f.begins_with("walk_") and not f.ends_with("_walk.gd"):
					jobs.append([id, kit.get_base_dir().path_join(f)])
		_kits = jobs + _kits

	## 读下一样，没有了返回 false
	func _step() -> bool:
		while not _base.is_empty():
			var b := str(_base.pop_front())
			if b == "clips":
				_keep(CLIPS)
			elif b == "boss":
				_boss()
			elif b.begins_with("~"):
				_sound(b.substr(1))
			else:
				_keep(b)
			return true
		while not _kits.is_empty():
			var e: Array = _kits.pop_front()
			if e.size() > 2:
				_open(str(e[0]), e[2])
				continue
			if _hold.has(e[1]):
				continue
			_keep(str(e[1]))
			return true
		return false

	func _keep(path: String) -> Resource:
		if not _hold.has(path):
			if path == "" or not ResourceLoader.exists(path):
				return null
			_hold[path] = load(path)
		return _hold[path]

	func _sound(n: String) -> void:
		if not Sfx.has(n) or not Sfx.web_lazy:
			return
		var st: AudioStream = Sfx._bank.get(n)
		if st != null and not AudioServer.is_stream_registered_as_sample(st):
			AudioServer.register_stream_as_sample(st)      # 第一次响才解码的话，那一帧要停几十毫秒

	## 首领脚底标定（要等显卡把顶点读回来）和题名的字也先备好，同 pc_keep 那套
	func _boss() -> void:
		var sc: Script = dir.get("boss_script")
		if sc == null or dir.get("_model_scene") == null:
			return
		var b: Node3D = (sc as GDScript).new()
		b.set("mobile", bool(dir.get("mobile")))
		b.call("calib_ahead", dir)
		(dir.get("hud") as Node).call("prime", str(b.get("boss_name")))
		b.free()


# ====================================================================
# boss_kit 的 Boss（涩谷 / 东京铁塔 / 以后的）：bk_director.start() 末尾调
# ====================================================================

static func begin_bk(d: Node) -> void:
	var lv := d.get("level") as Node
	var bn := d.get("bn") as Node
	var bv: Node3D = d.get("boss")
	var spec := {"key": "bk:" + str(d.name), "host": lv, "player": d.get("player"), "cam": d.get("cam"), "mobile": bool(d.get("mobile")),
			"boss": bv, "eta": float(d.get("intro_len")), "net": lv.get("net"), "stock": d.get_node_or_null("AidStock"),
			"few": str(d.get("room_id")) if _lean or (bn != null and bool(bn.call("room"))) else ""}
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
	begin({"key": "arena", "few": "arena" if _lean else "", "host": a, "player": a.get("player"), "cam": a.get("cam"), "mobile": bool(OS.has_feature("web") or OS.has_feature("mobile")),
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
	if busy() or Profile.is_remote() and not RoomMode.on:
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
	# NET-01 房间里巢穴首领各打各的：队伍不往外发，也不拿别的玩家当目标
	var lan: Variant = rm.get("net") if not RoomMode.on else null
	var spec := {"key": "lair%d" % int(b["lid"]), "host": lv, "player": pl, "cam": pl.cam, "mobile": bool(rm.get("mobile")) if rm.get("mobile") != null else false,
			"boss": nodes[0], "eta": 0.0, "net": lan}
	if _lean:
		# 手机上巢穴首领的助战也只用那几枚，和这张图的世界首领同一批：黑幕里已经读好了
		spec["few"] = "lair"
		for c: Node in lv.get_children():
			var st := c.get_node_or_null("AidStock")
			if st != null:
				spec["few"] = str(c.get("room_id"))
				if not MemTier.low_mem:
					spec["stock"] = st
				break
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
				var net: Variant = rm.get("net") if is_instance_valid(rm) and not RoomMode.on else null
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
