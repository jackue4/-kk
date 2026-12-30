extends SceneTree
## NET-01 房间版 Boss 自检：两个客户端各跑一份真导演和真 Boss（涩谷巨像、东京烛阴、金门渊瞳），中间是照 field_boss.ts 写的假服务端。
##   godot --headless --fixed-fps 30 --path 游戏源码 -s res://_tasks/net_local/boss/room_check.gd -- [golem|zhuyin|eye] [种子]
## 查：时间线只听服务端、谁当指挥、一个人时走单机那条路、镜像跟血跟招能打疼本机、换段和击破等账本、
## 换人接着打、中途加入、拒绝开打、断线重连、打赢后本地不掉遗藏。
## 画面、手感、真服务端不在这里查。

const Combat := preload("res://scripts/combat.gd")
const Boss := preload("res://scripts/boss_kit/bk_boss.gd")
const Net := preload("res://scripts/boss_kit/bk_net.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Wire := preload("res://scripts/net_v2/room_wire.gd")
const DT := 1.0 / 30.0
const LAG := 2                    # 单程延迟（帧）
const MAPS := {
	"golem": ["res://scripts/city_boss/cb_director.gd", 7.2, [0.65, 0.3], Vector3(0.0, 0.0, 40.0)],
	"eye": ["res://scripts/sf_boss/se_director.gd", 14.2, [0.7, 0.35], Vector3.ZERO],
	"zhuyin": ["res://scripts/tt_boss/tb_director.gd", 8.9, [0.65, 0.3], Vector3(60.0, 0.0, 0.0)],
}

var kind := "golem"
var dice := 1                     # 随机种子：换一个就换一套出招
var fails := 0
var checks := 0
var srv: Server
var clients: Array = []


class Quiet extends Player:
	func _ready() -> void:
		pass

	func _process(_dt: float) -> void:
		pass

	func _physics_process(_dt: float) -> void:
		pass


class Rig extends CameraRig:
	func _ready() -> void:
		pass

	func _process(_dt: float) -> void:
		pass

	func _physics_process(_dt: float) -> void:
		pass


class Puppet extends Node3D:
	func is_alive() -> bool:
		return true

	func center() -> Vector3:
		return global_position + Vector3.UP


class World extends Node3D:
	var player: Player
	var cam: CameraRig
	var font: Font
	var mobile := true
	var env: Environment = null
	var cel := {"shadow": Color.BLACK, "lit": Color.WHITE, "haze": Color.GRAY, "haze_k": 0.4}
	var net: Node
	var data: Variant = null
	var sun: Variant = null
	var _mood: Variant = null
	var tower_pos := Vector3.ZERO
	var tb_cut_y := INF
	var tb_solids := []
	var resets := 0

	func ground(_x: float, _z: float) -> float:
		return 0.0

	func floor_at(_x: float, _z: float, _y := 0.0) -> float:
		return 0.0

	func solid_at(_p: Vector3) -> bool:
		return false

	func tower_half(_y: float) -> float:
		return 24.0

	func spawn_point() -> Vector3:
		return Vector3(0.0, 0.0, 200.0)

	func dk_ring() -> Array:
		return []

	func dk_flatten(_i: int, _dir: Vector3) -> void:
		pass

	func dk_reset() -> void:
		resets += 1

	func dk_ember(_col: Color, _k: float) -> void:
		pass

	func dx_city_blast(_p: Vector3, _r: float, _power: float, _dir: Vector3, _opts := {}) -> bool:
		return false

	func dx_city_trench(_a: Vector3, _b: Vector3, _w: float, _power: float) -> bool:
		return false


## 渊瞳要真桥：桥能塌，格子得是真的
class Bridge extends World:
	var bridge: Node3D
	var brk: Node3D = null
	var raid: Node = null

	func build() -> void:
		data = (load("res://scripts/sfgate/sf_data.gd") as GDScript).new()
		data.call("load_all")
		bridge = (load("res://scripts/sfgate/sf_bridge.gd") as GDScript).new()
		add_child(bridge)
		bridge.set("mobile", true)
		bridge.call("build", data)

	func ground(x: float, z: float) -> float:
		return float(data.call("height", x, z))

	func floor_at(x: float, z: float, y := INF) -> float:
		var h := float(data.call("height", x, z))
		return maxf(h, float(data.call("solid_h", x, z, maxf(y, h) + 1.7 if y < 1.0e8 else 1.0e9)))


## 房间联机的替身：接口和 room_net.gd 里 Boss 用得到的那几样一致
class RoomNet extends Node:
	signal ext_msg(from: int, tag: String, data: Array)
	signal roster_changed
	signal boss_state(d: Dictionary)
	var active := true
	var round_id := 7
	var my_id := 2
	var players := {}
	var remotes := {}
	var server: Server
	var sent := {}

	func send_ext(tag: String, data: Array, _reliable := true, _to := 0) -> void:
		sent[tag] = int(sent.get(tag, 0)) + 1
		if round_id > 0:
			server.up(self, tag, data)


## 照 field_boss.ts 的账本，只留本检查用得到的部分
class Server extends RefCounted:
	var kind := ""
	var intro := 7.2
	var lines: Array = []
	var top := 0.0
	var now := 0.0
	var nets: Array = []
	var auth := 0
	var phase := 0
	var since := 0.0
	var wake_at := 0.0
	var fight := 0
	var n := 0
	var over := ""
	var hp := 0.0
	var stage := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var began := 0.0
	var lull := 0.0
	var last := 0.0
	var gone := 0
	var beat := 0.0
	var dirty := true
	var pipe: Array = []           # [到达时刻, 收件的 net, 做什么]
	var bad := 0
	var denied := 0
	var hits := {}
	var aid := 0.0
	var refuse := false
	var events: Array = []

	func up(from: Node, tag: String, data: Array) -> void:
		var raw := Wire.encode([tag, data])
		if raw == "" or Wire.check("_ext", Wire.decode(raw)) == null:
			bad += 1
			push_error("发不出去的消息 %s %s" % [tag, str(data).left(120)])
			return
		var copy: Array = (Wire.decode(raw) as Array)[1]
		pipe.append([now + LAG * DT, null, func() -> void: _take(from, tag, copy)])

	func _to(net: Node, from: int, tag: String, data: Array) -> void:
		pipe.append([now + LAG * DT, net, func() -> void: net.emit_signal("ext_msg", from, tag, data)])

	func _all(from: int, tag: String, data: Array) -> void:
		for o: Node in nets:
			if int(o.get("my_id")) != from:
				_to(o, from, tag, data.duplicate(true))

	func _lead() -> Node:
		for o: Node in nets:
			if int(o.get("my_id")) == auth:
				return o
		return null

	func _take(net: Node, tag: String, a: Array) -> void:
		if not nets.has(net):
			return
		var id := int(net.get("my_id"))
		var mine := id == auth
		if tag == "bkw":
			if not mine and _lead() != null:
				_to(_lead(), id, tag, a)
			return
		if tag != "bkh" and not mine:
			return
		match tag:
			"bkst":
				if refuse or fight == 1 or phase != 2 or now < wake_at - 1.0:
					denied += 1
					view(net, "start")
					return
				fight = 1
				n += 1
				hp = top
				stage = 0
				over = ""
				pos = a[0]
				began = now
				last = now
				dirty = true
				a[1] = top
				_all(id, tag, a)
			"bks":
				if fight != 1:
					return
				pos = a[0]
				yaw = a[1]
				last = now
				a[2] = hp
				a[3] = top
				a[4] = stage
				_all(id, tag, a)
			"bke":
				var k := str(a[0])
				if k not in ["a", "pb", "ph", "ue", "die", "ey", "dk"]:
					bad += 1
					return
				events.append([k, a[1]])
				if k == "die" and fight != 2 or k == "ph" and int(a[1][0]) > stage:
					denied += 1
					view(net, k)
					return
				if fight == 1 or k == "die":
					_all(id, tag, a)
			"bkr":
				if fight == 1:
					flee()
					_all(id, tag, a)
			"bkh":
				if fight != 1 or now < began + intro - 1.0 or now < lull:
					return
				var eff := minf(float(a[1]), top * 0.02)
				if a.size() > 3 and int(a[3]) == 1:
					aid += eff
					drain(eff)
					return
				hits[id] = float(hits.get(id, 0.0)) + eff
				drain(eff)
				if not mine and _lead() != null:
					a[1] = eff
					_to(_lead(), id, tag, a)

	func drain(eff: float) -> void:
		var line := float(lines[stage]) * top if stage < lines.size() else 0.0
		hp = maxf(hp - eff, line)
		if hp > line:
			return
		dirty = true
		if stage < lines.size():
			stage += 1
			lull = now + 1.0
		else:
			fight = 2
			over = "won"
			go(3)

	func flee() -> void:
		fight = 0
		over = "flee"
		wake_at = now + 10.0
		dirty = true

	func go(p: int) -> void:
		phase = p
		since = now
		dirty = true
		if p == 1 and fight == 2:
			fight = 0

	func lead(id: int) -> void:
		auth = id
		last = now
		dirty = true

	func view(net: Node, deny := "") -> void:
		var d := {"recoveryId": 7, "id": kind, "auth": auth, "phase": phase, "t": now - since, "warn": 60, "gone": gone,
				"wait": maxf(wake_at - now, 0.0), "fight": fight, "n": n, "over": over, "hp": hp, "max": top if fight != 0 else 0.0, "stage": stage}
		if fight == 1:
			d.merge({"pos": [pos.x, pos.y, pos.z], "yaw": yaw, "st": now - began})
		if deny != "":
			d["deny"] = deny
		# 真的走 JSON：数字都会变成小数
		var got: Dictionary = JSON.parse_string(JSON.stringify(d))
		pipe.append([now + LAG * DT, net, func() -> void: net.emit_signal("boss_state", got)])

	func step() -> void:
		now += DT
		var due: Array = []
		while not pipe.is_empty() and float(pipe[0][0]) <= now:
			due.append(pipe.pop_front())
		for e: Array in due:
			if e[1] == null or is_instance_valid(e[1]) and nets.has(e[1]):
				(e[2] as Callable).call()
		if dirty or now >= beat:
			dirty = false
			beat = now + 1.0
			for o: Node in nets:
				view(o)


class Client extends RefCounted:
	var w: World
	var net: RoomNet
	var dir: Node
	var hurt := []                 # 打到本机的招

	func boss() -> Node3D:
		var b: Variant = dir.get("boss")
		return b as Node3D if b != null and is_instance_valid(b) and not (b as Node).is_queued_for_deletion() else null

	func st() -> int:
		return int(dir.get("state"))


func check(ok: bool, what: String) -> void:
	checks += 1
	print("[room-boss] %s %s" % ["OK  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if MAPS.has(a):
			kind = a
		elif a.is_valid_int():
			dice = int(a)
	seed(dice)
	_run.call_deferred()


func _join(id: int, at: Vector3) -> Client:
	var c := Client.new()
	c.w = Bridge.new() if kind == "eye" else World.new()
	c.w.font = ThemeDB.fallback_font
	var tower := Node3D.new()
	tower.name = "TokyoTower"
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = StandardMaterial3D.new()
	tower.add_child(mesh)
	c.w.add_child(tower)
	c.w.player = Quiet.new()
	c.w.add_child(c.w.player)
	c.w.cam = Rig.new()
	c.w.add_child(c.w.cam)
	c.net = RoomNet.new()
	c.net.my_id = id
	c.net.server = srv
	c.w.net = c.net
	c.w.add_child(c.net)
	root.add_child(c.w)
	if kind == "eye":
		(c.w as Bridge).build()
	c.w.player.global_position = at
	# 只换掉要动真主角的那一处，其余是原导演
	var s := GDScript.new()
	s.source_code = "extends \"%s\"\nvar got: Array = []\nfunc hit_player(info: Dictionary, _from: Vector3) -> int:\n\tif state != D.FIGHT and state != D.INTRO:\n\t\treturn -1\n\tgot.append(info)\n\treturn 0\n" % MAPS[kind][0]
	s.reload()
	c.dir = s.new()
	c.dir.name = "Dir"
	c.w.add_child(c.dir)
	c.hurt = c.dir.get("got")
	if kind == "eye":
		c.w.player.global_position = _on_deck(c, 1420.0 + float(id) * 2.0)
	clients.append(c)
	srv.nets.append(c.net)
	_roster()
	srv.view(c.net)
	return c


func _on_deck(c: Client, s: float, u := 10.0) -> Vector3:
	return (c.dir.get("deck") as Node).call("at", s, u, 0.1)


func _leave(c: Client) -> void:
	clients.erase(c)
	srv.nets.erase(c.net)
	c.w.queue_free()
	_roster()


func _roster() -> void:
	for c: Client in clients:
		c.net.players = {}
		for o: Client in clients:
			c.net.players[o.net.my_id] = {"name": str(o.net.my_id)}
			if o != c and not c.net.remotes.has(o.net.my_id):
				var p := Puppet.new()
				c.w.add_child(p)
				c.net.remotes[o.net.my_id] = p
		for id: int in c.net.remotes.keys():
			if not c.net.players.has(id):
				(c.net.remotes[id] as Node).queue_free()
				c.net.remotes.erase(id)
		c.net.roster_changed.emit()


func _wait(sec: float, until := Callable()) -> bool:
	var t := 0.0
	while t < sec:
		srv.step()
		Combat.tick(DT)
		for c: Client in clients:
			for o: Client in clients:
				if o != c:
					(c.net.remotes[o.net.my_id] as Node3D).global_position = o.w.player.global_position
		await process_frame
		t += DT
		if until.is_valid() and bool(until.call()):
			return true
	return not until.is_valid()


## 像主角出手那样打一下核心部位
func _hit(c: Client, k: float) -> void:
	var b := c.boss()
	if b == null:
		return
	var parts: Dictionary = b.get("parts")
	var p: Node = parts.get("body", parts.values()[0])
	b.call("part_hit", p, {"dmg": k * float(b.get("max_hp")) / maxf(float(p.get("mult")), 0.05)}, null)


func _beat(c: Client, to: Callable, sec: float, k := 0.008) -> bool:
	var t := 0.0
	while t < sec:
		_hit(c, k)
		await _wait(0.1)
		t += 0.1
		if bool(to.call()):
			return true
	return false


func _fallen(c: Client) -> int:
	var n := 0
	for e: Dictionary in (c.dir.get("deck") as Node).get("cells"):
		n += 1 if int(e["st"]) != 0 else 0
	return n


func _hp(c: Client) -> float:
	return float(c.boss().get("hp")) / float(c.boss().get("max_hp")) if c.boss() != null else -1.0


func _state(c: Client) -> int:
	return int(c.boss().get("state")) if c.boss() != null else -1


func _moves(c: Client) -> Dictionary:
	var out := {}
	if c.boss() == null:
		return out
	var s: Dictionary = c.boss().get("stat")
	for k: String in s:
		if k != "hits" and k != "blocked":
			out[k] = int(s[k])
	return out


func _run() -> void:
	Profile._remote_mode = true      # 不叫助战：替身主角没有近战，助战的 AI 跑不起来；助战的伤害在下面单独喂
	Vfx.root = Node3D.new()
	root.add_child(Vfx.root)
	if kind != "golem":
		var content: Node = root.get_node("Content")
		var pack := "map_tokyo_tower" if kind == "zhuyin" else "map_sfgate"
		content.call("ensure", pack)
		while not bool(content.call("is_ready", pack)):
			await process_frame
	srv = Server.new()
	srv.kind = kind
	srv.intro = MAPS[kind][1]
	srv.lines = MAPS[kind][2]
	srv.top = 60000.0
	var spot: Vector3 = MAPS[kind][3]
	var a := _join(2, spot)
	var bn: Node = a.dir.get("bn")
	check(str((bn.get_script() as Script).resource_path).ends_with("bk_room.gd"), "房间联机用 bk_room")
	check(bool(bn.call("mirror")) and not bool(bn.call("on")), "账本没到：不许自己开打")
	await _wait(12.0)
	var ev: Node = a.dir.get("event")
	check(int(ev.get("rolls")) == 0 and int(ev.get("phase")) == 0, "没人掷骰")

	srv.lead(2)
	srv.go(1)
	await _wait(3.0)
	check(int(ev.get("phase")) == 1 and absf(float(ev.call("left")) - 57.0) < 0.5, "预警照服务端走")
	srv.since -= 70.0
	srv.dirty = true
	await _wait(1.0)
	check(int(ev.get("phase")) == 1 and a.st() == 0, "倒计时到头也等服务端说降临")
	srv.wake_at = srv.now + 3.0
	srv.go(2)
	await _wait(1.0)
	check(a.st() == 0, "服务端说还没到再战的时候：不开打")

	# ---------- 一个人
	check(await _wait(6.0, func() -> bool: return a.st() == 1), "一个人：窗口开着、人在场中就开打")
	check(not bool(bn.call("on")) and bool(bn.call("is_auth")) and not bool(a.boss().get("puppet")), "一个人：真身、走单机那条路")
	await _wait(0.5)
	check(srv.fight == 1 and int(bn.get("fight_n")) == 1, "开打报给了服务端")
	check(is_equal_approx(float(a.boss().get("max_hp")), srv.top), "血量照服务端的")
	check(await _wait(14.0, func() -> bool: return a.st() == 2), "登场演完进战斗")
	await _wait(3.0)
	check(int(a.net.sent.get("bks", 0)) > 40 and int(a.net.sent.get("bke", 0)) == 0, "一个人：报位置，不发招式事件")
	await _wait(0.5)
	var h0 := srv.hp
	_hit(a, 0.01)
	await _wait(0.6)
	check(srv.hp < h0 and absf(srv.hp / srv.top - _hp(a)) < 0.002, "指挥者的命中也走账本（账 %.4f 屏 %.4f）" % [srv.hp / srv.top, _hp(a)])

	h0 = srv.hp
	a.boss().call("net_damage", "", 0.004 * srv.top, 0.0)      # 助战就是这样扣的
	await _wait(0.6)
	check(srv.aid > 0.0 and srv.hp < h0 and not srv.hits.has(0), "助战的伤害单独报")

	# ---------- 第二个人中途进来
	var b := _join(5, spot + Vector3(12.0, 0.0, 6.0))
	var bb: Node = b.dir.get("bn")
	check(await _wait(3.0, func() -> bool: return b.st() == 2), "中途进来：直接在打，不重演登场")
	check(bool(b.boss().get("puppet")) and int(b.boss().get("phase")) == srv.stage and absf(_hp(b) - srv.hp / srv.top) < 0.01, "中途进来：镜像，血和阶段照账本")
	await _wait(1.0)
	check(bool((b.dir.get("hud") as Node).get("_intro_done")) and float(bb.get("_snap_t")) < 0.0, "中途进来：血条亮着、部位快照要到了")
	var m0 := _moves(b)
	var ma := _moves(a)
	await _wait(24.0)
	var da := _moves(a)
	var db := _moves(b)
	var seen := 0
	var apart := 0
	for k: String in da:
		var na := int(da[k]) - int(ma.get(k, 0))
		var nb := int(db.get(k, 0)) - int(m0.get(k, 0))
		seen += nb
		apart += absi(na - nb)
	check(seen >= 2 and apart <= 2, "镜像照着出招 %s / %s" % [str(da), str(db)])      # 头尾各可能有一招还在路上
	var off := 0.0
	for i in 30:
		await _wait(0.2)
		off += a.boss().global_position.distance_to(b.boss().global_position) / 30.0
	# 两个客户端在一个进程里，命中的顿帧 / 慢放是共用的，比真机分开跑差得多一些
	check(off < 10.0, "两边位置平均差 %.1f 米" % off)
	h0 = srv.hp
	var part0 := float(srv.hits.get(5, 0.0))
	_hit(b, 0.01)
	await _wait(1.3)
	check(float(srv.hits.get(5, 0.0)) > part0 and absf(srv.hp / srv.top - _hp(a)) < 0.004 and absf(srv.hp / srv.top - _hp(b)) < 0.004,
			"镜像的命中进账本、两边一样（账 %.4f 甲 %.4f 乙 %.4f）" % [srv.hp / srv.top, _hp(a), _hp(b)])
	# 目标跟最近的人：甲走远、乙贴上去
	for i in 6:      # 烛阴会飞走，隔一会儿重新摆一次
		a.w.player.global_position = a.boss().global_position * Vector3(1, 0, 1) + Vector3(0, 0, 150)
		b.w.player.global_position = b.boss().global_position * Vector3(1, 0, 1) + Vector3(0, 0, 32)
		if kind == "eye":
			a.w.player.global_position = _on_deck(a, 1560.0)
			b.w.player.global_position = _on_deck(b, 1410.0)
		if await _wait(2.0, func() -> bool: return int(a.boss().get("target_id")) == 5):
			break
	await _wait(0.5)
	check(int(a.boss().get("target_id")) == 5 and int(b.boss().get("target_id")) == 5, "目标换成最近的乙，两边一致")
	var n0 := b.hurt.size()
	await _wait(25.0, func() -> bool: return b.hurt.size() > n0)
	check(b.hurt.size() > n0, "镜像的招打得到乙自己（%d 下）" % (b.hurt.size() - n0))

	# ---------- 换段
	check(await _beat(b, func() -> bool: return srv.stage == 1, 30.0), "打到第一条血线")
	await _wait(0.6)
	check(int(a.boss().get("phase")) == 1 and int(b.boss().get("phase")) == 1, "两边一起换段")
	check(srv.denied == 0, "没有被服务端驳回的换段（%d）" % srv.denied)
	await _wait(12.0)
	if kind == "zhuyin":
		check(await _wait(20.0, func() -> bool: return srv.events.any(func(e: Array) -> bool: return e[0] == "ey" and str(e[1][1]) == "mt")), "天火落点告诉了镜像")

	# ---------- 指挥者走了，镜像接手
	h0 = srv.hp
	_leave(a)
	srv.lead(5)
	await _wait(0.5)
	check(bool(bb.call("is_auth")) and not bool(b.boss().get("puppet")) and int((bb.get("stat") as Dictionary)["promote"]) == 1, "乙接手成真身")
	check(b.st() == 2 and int(b.boss().get("phase")) == 1 and absf(_hp(b) - srv.hp / srv.top) < 0.01 and srv.n == 1, "接着打：同一场、同一阶段、同样的血")
	m0 = _moves(b)
	await _wait(14.0)
	seen = 0
	db = _moves(b)
	for k: String in db:
		seen += int(db[k]) - int(m0.get(k, 0))
	check(seen >= 1, "接手后自己出招（%d 招）" % seen)

	# ---------- 换段正演着时进来一个人、又把指挥交给他
	check(await _beat(b, func() -> bool: return srv.stage == 2, 45.0), "打到第二条血线")
	await _wait(0.4)
	check(_state(b) == Boss.S.SHIFT, "乙在演换段")
	var c := _join(9, spot + Vector3(-14.0, 0.0, 4.0))
	# 单数种子：他刚要快照、还没人答就轮到他指挥，得反过来问镜像
	await _wait(6.0, func() -> bool: return c.st() == 2)
	await _wait(0.1 if dice % 2 == 1 else 1.0)
	srv.lead(9)
	await _wait(0.5)
	check(float((c.dir.get("bn") as Node).get("_snap_t")) < 0.0, "他手里有快照了")
	check(c.st() == 2 and not bool(c.boss().get("puppet")) and bool(b.boss().get("puppet")), "指挥交给刚进来的人")
	check(int(c.boss().get("phase")) == 2, "他那只在第三阶段")
	if kind == "eye":
		check(_fallen(c) > 5 and _fallen(c) == _fallen(b), "先前塌掉的桥面补给了他（%d / %d 格）" % [_fallen(c), _fallen(b)])
	check(await _wait(20.0, func() -> bool: return _state(c) == Boss.S.ULT), "没放过的大招由他接着放")
	await _wait(0.5)
	check(_state(b) == Boss.S.ULT, "乙那边也在演大招")
	if dice % 4 == 0:      # 刚开始塌就换
		srv.lead(5)
		await _wait(1.0)
		srv.lead(9)
	if kind == "eye":
		await _wait(6.0)
		var fb: Array = (b.dir.get("deck") as Node).call("floats")
		var fc: Array = (c.dir.get("deck") as Node).call("floats")
		check(_fallen(c) > 20 and _fallen(c) == _fallen(b) and fc.size() >= 3 and fb == fc, "整桥塌成一样，浮起来的也一样（%d / %d 格，%s / %s）" % [_fallen(c), _fallen(b), str(fc), str(fb)])
	if dice % 3 == 0:      # 大招放到一半换人，再换回来
		srv.lead(5)
		await _wait(2.0)
		check(bool(c.boss().get("puppet")) and not bool(b.boss().get("puppet")) and _state(b) == Boss.S.ULT and _state(c) == Boss.S.ULT, "大招中途换人：两边还在演")
		srv.lead(9)
		await _wait(0.5)
	check(await _wait(60.0, func() -> bool: return _state(c) != Boss.S.ULT and _state(b) != Boss.S.ULT), "大招两边都收了场")
	await _wait(12.0)
	check(_state(c) in [Boss.S.IDLE, Boss.S.MOVE, Boss.S.ATTACK, Boss.S.DOWN], "大招后没卡住（%d）" % _state(c))

	# ---------- 断线重连
	b.net.round_id = 0
	await _wait(2.0)
	check(not bool(bb.call("linked")) and b.boss() != null, "断线：镜像原地等着")
	b.net.round_id = 7
	srv.dirty = true
	await _wait(1.5)
	check(bool(bb.call("linked")) and b.st() == 2 and int(bb.get("fight_n")) == srv.n, "重连：接着同一场")

	# ---------- 击破
	check(await _beat(c, func() -> bool: return _hp(c) < 0.02 or srv.fight == 2, 60.0), "快打死了")
	if srv.fight == 1:
		srv.hp = srv.top * 0.05       # 账本说还剩一截：本地打空了也不许倒
		for i in 6:
			_hit(c, 0.02)
		await _wait(0.1)
		check(srv.fight == 2 or _state(c) != Boss.S.DYING, "账本没归零就不倒下")
	check(await _beat(c, func() -> bool: return srv.fight == 2, 60.0), "账本归零")
	await _wait(0.5)
	check(_state(b) == Boss.S.DYING and _state(c) == Boss.S.DYING, "两边一起倒下")
	# 倒下那一下的慢动作按真实时间走，这里跑得比真实快，多等一会儿
	check(await _wait(150.0, func() -> bool: return b.st() >= 3 and c.st() >= 3), "两边都判赢（导演 %d %d 本体 %d %d）" % [b.st(), c.st(), _state(b), _state(c)])
	await _wait(14.0)
	if kind == "eye":
		check(_fallen(b) == 0 and _fallen(c) == 0, "桥拼回来了")
	else:
		check(c.w.resets > 0 and b.w.resets > 0, "场景复原了")
	check(c.w.get_node_or_null("TbLoot") == null and b.w.get_node_or_null("TbLoot") == null, "本地不掉遗藏")

	# ---------- 下一场：服务端不认就收回去，再认就开
	srv.go(1)
	await _wait(1.0)
	srv.go(2)
	srv.wake_at = 0.0
	srv.refuse = true
	var was := srv.denied
	check(await _wait(20.0, func() -> bool: return srv.denied > was), "指挥者先开了，服务端不认")
	await _wait(0.3)
	check(c.st() == 0 and c.boss() == null and b.st() == 0, "没被认的开打收回去了")
	srv.refuse = false
	srv.dirty = true
	check(await _wait(25.0, func() -> bool: return srv.fight == 1 and b.st() == 1 and c.st() == 1), "下一场两边一起登场（%d %d）" % [b.st(), c.st()])
	await _wait(1.0)
	check(int(b.dir.get("bn").get("fight_n")) == srv.n and int((b.dir.get("bn").get("stat") as Dictionary)["late"]) == 1, "乙这次是从头看的登场")
	await _wait(12.0)
	srv.flee()
	await _wait(0.5)
	check(b.st() == 0 and c.st() == 0 and b.boss() == null and c.boss() == null, "服务端收场：两边都退场")
	check(srv.bad == 0, "消息都过得了房间的格式检查（坏 %d）" % srv.bad)
	print("[room-boss] %s %s：%d 项，%d 项没过；收发 乙 %s 丙 %s" % ["PASS" if fails == 0 else "FAIL", kind, checks, fails, str(bb.get("stat")), str(c.net.sent)])
	for x: Client in clients.duplicate():
		_leave(x)
	await process_frame
	await process_frame
	quit(0 if fails == 0 else 1)
