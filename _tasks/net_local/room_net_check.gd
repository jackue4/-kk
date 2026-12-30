extends SceneTree
## NET-01 C1：一个进程里放两份 room_net 和一间假房间，验证状态、招式、命中回执、名单变化、坏包和插值。不联网、不读写存档。
## 跑法：Godot --headless --path 游戏源码 -s res://_tasks/net_local/room_net_check.gd

const RoomNet := preload("res://scripts/net_v2/room_net.gd")
const Wire := preload("res://scripts/net_v2/room_wire.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Melee := preload("res://scripts/player_melee.gd")

const TOTAL := 92      # 用例中途报错会直接断掉，少跑一项也算不过

var checks := 0
var errors := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
	print("%s %s" % ["  ok  " if ok else "FAIL  ", label])


## 大世界的替身：只留 net.gd 会碰的那几个口，受击照真的走近战结算
class World extends Node3D:
	var level: Node3D = null
	var lv := 7
	var net: Node
	var me: Player
	var shouts: Array = []
	var small: Array = []
	var granted: Array = []
	var boss_owner: Array = []
	var _killer := 0
	var _killer_t := 0.0
	var run_t := 5.0

	func net_take_hit(src: Variant, _from: int, dmg: float, dir: Vector3, _kb: float, heavy: bool, _launch: String, _ranged: bool) -> void:
		me.melee.receive_attack(src if is_instance_valid(src) else me, {"dmg": dmg, "heavy": heavy, "dir": dir})

	func net_deal_hit(_puppet: Node3D, peer: int, info: Dictionary) -> void:
		net.call("send_hit", peer, info)

	func net_announce(title: String, line: String) -> void:
		(small if title.begins_with("§") else shouts).append([title, line])

	func net_granted(nid: String, mine: bool) -> void:
		granted.append([nid, mine])

	func net_ex_boss_owner(idx: int, owner_id: int, t: float) -> void:
		boss_owner.append([idx, owner_id, t])


## 假房间：把上行 JSON 解开、照契约拼下行。每个席位一份 Link
class Hub:
	var links := {}          # peer id → Link
	var poses: Array = [""]
	var next_h := 1
	var cap := INF           # 伤害夹到多少
	var pending := {}        # h → 收件人

	func post(from: int, text: String) -> void:
		var d: Dictionary = JSON.parse_string(text)
		var me: Link = links[from]
		me.sizes.append(text.length())
		for a: Array in d.get("a", []):
			me.acks.append(a)
			pending.erase(int(a[0]))
		if d.has("s"):
			me.states.append(d["s"])
			for id: int in links:
				if id != from:
					(links[id] as Link).inbox.append(["peers", row(from, d["s"], links[id])])
		for m: Array in d.get("m", []):
			me.items.append(m)
			var damage: bool = m[0] in ["_hit", "_sum_hit"]
			for id: int in links:
				if id == from or int(m[1]) != 0 and int(m[1]) != id:
					continue
				var out := [from, m[0], m[2]]
				if damage:
					out.append(minf(float(m[3]), cap))
					if m[0] == "_hit" and float(m[3]) > 0.0:
						out.append(next_h)
						pending[next_h] = id
						next_h += 1
				(links[id] as Link).inbox.append(["cast", {"m": [out]}])

	func row(from: int, s: Array, to: Link) -> PackedFloat32Array:
		var at := poses.find(s[12])
		if at < 0:
			at = poses.size()
			poses.append(s[12])
			for l: Link in links.values():
				l.inbox.append(["cast", {"p": [[at, s[12]]]}])
		var flags := int(s[11])
		return PackedFloat32Array([from - 2, s[0] / 100.0, s[1] / 100.0, s[2] / 100.0, s[3] / 1000.0, s[4] / 100.0, s[5] / 100.0, s[6] / 100.0,
				s[7] / 10000.0, s[8], s[9], s[10], flags & 0xffff, flags >> 16, at, s[13]])


class Link extends RefCounted:
	var hub: Hub
	var id := 0
	var rid := 0
	var net: Node
	var up := true
	var inbox: Array = []
	var states: Array = []
	var items: Array = []
	var acks: Array = []
	var claims: Array = []
	var sizes: Array = []

	func relay(r: int, text: String) -> bool:
		if not up or r != rid:
			return false
		hub.post(id, text)
		return true

	func claim(r: int, text: String) -> bool:
		if not up or r != rid:
			return false
		claims.append(JSON.parse_string(text))
		return true

	func give(kind: String, d: Dictionary, f := PackedFloat32Array()) -> bool:
		d["recoveryId"] = d.get("recoveryId", rid)
		# 和真桥一样过一遍 JSON：数字全变小数
		return bool(net.call("packet", kind, JSON.parse_string(JSON.stringify(d)), f))

	func pump() -> void:
		var list := inbox
		inbox = []
		for m: Array in list:
			if m[0] == "peers":
				give("peers", {"tick": 1, "n": 1}, m[1])
			else:
				give("game:cast", m[1])


var hub := Hub.new()
var seats: Array = []


func seat(id: int, at: Vector3) -> Dictionary:
	var vfx := Node3D.new()
	root.add_child(vfx)
	Vfx.root = vfx
	var cam := CameraRig.new()
	cam.capture_mouse = false
	root.add_child(cam)
	var p := Player.new()
	p.cam = cam
	p.vfx_root = vfx
	root.add_child(p)
	p.global_position = at
	cam.target = p
	p.process_mode = Node.PROCESS_MODE_DISABLED      # 位置由用例摆，不吃输入和重力
	var net := RoomNet.new()
	net.name = "Net%d" % id
	net.player = p
	root.add_child(net)
	var link := Link.new()
	link.hub = hub
	link.id = id
	link.rid = 100 + id
	link.net = net
	hub.links[id] = link
	net.bind_room(link)
	var w := World.new()
	w.net = net
	w.me = p
	return {"id": id, "p": p, "net": net, "link": link, "w": w}


func card(s: Dictionary, name := "", extra := {}) -> Dictionary:
	var c := {"id": s.id, "name": name if name != "" else "甲乙丙"[int(s.id) % 3], "realm": 2, "lv": 21, "hero": "", "look": {"weapon": "fist"}}
	c.merge(extra, true)
	return c


func spin(n := 1) -> void:
	for i in n:
		await process_frame
		for s: Dictionary in seats:
			(s.link as Link).pump()


func wait(sec: float) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await spin()


func names(link: Link) -> Array:
	return link.items.map(func(m: Array) -> String: return m[0])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for t: Callable in [wire, bridge, join, state, casts, hits, quiet, roster, malformed, reconnect, budget, crowd, smooth, leave]:
		print("-- ", t.get_method())
		await t.call()
	if checks != TOTAL:
		errors += 1
		print("FAIL  只跑了 %d 项，应为 %d" % [checks, TOTAL])
	print("NET01-C1 %s  %d 项，%d 项不过" % ["PASS" if errors == 0 else "FAIL", checks, errors])
	quit(1 if errors else 0)


# ---------------------------------------------------------------- 用例

func wire() -> void:
	var v := Vector3(1, 2, 3)
	var good := {"_fx": [2, v, 1], "_hero_fx": [40, v, v, 1.5, v], "_hit": [5.0, v, 3.0, false, "fwd", true, {"pstun": 0.4, "junk": 1}],
			"_pvp": [1, 0.3, v], "_clash": [0, 0.0], "_ext": ["bks", [v, 0.1]], "_dhold": [1, 2.0], "_hit_res": [3, v], "_sum_hit": [9, 1.0, v, true],
			"_proj": [0, v, [1, 3], v, Wire.pack_opts({"color": Color.RED, "speed": 40.0, "dmg": 9.0, "life": 1.0}), v]}
	var pass_all := true
	for m: String in good:
		var a: Variant = Wire.decode(Wire.encode(good[m]))
		pass_all = pass_all and a is Array and Wire.check(m, a) is Array
	check(pass_all, "白名单方法来回一趟都认")
	var pr: Array = Wire.check("_proj", good["_proj"])
	check(pr[4].get("speed") == 40.0 and not pr[4].has("dmg"), "飞剑参数还原名字，不带伤害")
	check(not (Wire.check("_hit", good["_hit"]) as Array)[6].has("junk"), "命中附加表滤掉不认识的键")
	var bad := [["_fx", [2, Vector3(NAN, 0, 0), 1]], ["_fx", [2, v]], ["_fx", ["2", v, 1]], ["_fx", [2, v, 1, 1]], ["_hit", [5.0, v, INF, false, "", false, {}]],
			["_hit", [5.0, v, 3.0, false, "boom", false, {}]], ["_hero_fx", [-1, v, v, 0.0]], ["_mobs", [[]]], ["_roster", [{}]], ["_proj", [9, v, [0], v, {}]],
			["_proj", [0, v, [0], v, {"speed": 1.0}]], ["_sum_state", [[1, v, v, 0, 1.0, [[1]], 1, 1]]], ["_ext", ["x".repeat(40), []]], ["_fx", [2, Vector3(1e9, 0, 0), 1]]]
	var stopped := 0
	for b: Array in bad:
		if Wire.check(b[0], b[1]) == null:
			stopped += 1
	check(stopped == bad.size(), "坏参数全拦下（%d/%d）" % [stopped, bad.size()])
	check(Wire.decode("!!!!") == null and Wire.decode("") == null and Wire.decode(12) == null and Wire.decode(Marshalls.raw_to_base64(var_to_bytes({"a": 1}))) == null, "解不开的包返回空")
	check(Wire.encode([Node]) == "" and Wire.encode(["x".repeat(250), "x".repeat(250), Array(range(60)), Array(range(60)), Array(range(60)), Array(range(60))]) == "", "对象和超长不发")


## 桌面侧车的解包：别人的位置每行 64 字节，旧轮次丢掉，错位当坏包；没有野外授权不许发
func bridge() -> void:
	var pack := func(kind: String, header: Dictionary, body: PackedByteArray) -> PackedByteArray:
		var json := JSON.stringify({"kind": kind, "header": header}).to_utf8_buffer()
		var out := PackedByteArray([0, 0, 0, 0])
		out.encode_u32(0, json.size())
		out.append_array(json)
		out.append_array(body)
		return out
	var d := Desktop.new()
	var got: Array = []
	d.received.connect(func(kind: String, _h: Dictionary, f: PackedFloat32Array) -> void: got.append([kind, f]))
	var row := PackedFloat32Array(range(16)).to_byte_array()
	check(d._receive(pack.call("baseline", {"recoveryId": 4, "entityCount": 0, "field": true}, PackedByteArray())) and d._field_enabled and not d._combat_enabled, "基线带野外授权")
	check(d._receive(pack.call("peers", {"recoveryId": 4, "tick": 1, "n": 1}, row)) and got[-1][0] == "peers" and got[-1][1].size() == 16 and got[-1][1][15] == 15.0, "位置行解出来")
	var n := got.size()
	check(d._receive(pack.call("peers", {"recoveryId": 3}, row)) and got.size() == n, "旧轮次的位置丢掉")
	check(not d._receive(pack.call("peers", {"recoveryId": 4}, row.slice(4))), "错位的按坏包")
	check(not d.relay(4, "{}") and not d.claim(4, "{}"), "没就绪不发")
	d._receive(pack.call("state", {"state": "reconnecting"}, PackedByteArray()))
	check(not d._field_enabled, "断线收回授权")


func join() -> void:
	seats = [seat(5, Vector3(0, 0, 0)), seat(6, Vector3(8, 0, 0))]
	for s: Dictionary in seats:
		var net: RoomNet = s.net
		check(net.multiplayer != root.multiplayer and not root.multiplayer is MultiplayerAPIExtension, "%d 只接管自己的路径" % s.id)
		check(not net.active and not net.is_host, "%d 进图前不在线" % s.id)
		net.round_changed(s.link.rid)
		(s.link as Link).give("game:roster", {"full": 1, "me": s.id, "add": [card(seats[0]), card(seats[1])], "del": []})
		net.open_level("city", s.link.rid)
		root.add_child(s.w)
		net.enter_world(s.w)
		check(net.active and net.my_id == s.id and net.multiplayer.get_unique_id() == s.id and net.players.size() == 2, "%d 名单先到、开图后还在" % s.id)
		check(net.team_size == 1 and not net.is_mate(11 - int(s.id)) and net.team_count() == 1, "%d 各自一队" % s.id)
	await wait(0.2)
	check((seats[0].link as Link).states.is_empty(), "载入中不报位置")
	for s: Dictionary in seats:
		(s.net as RoomNet).set_live(true)


func state() -> void:
	var a: Dictionary = seats[0]
	(a.p as Player).velocity = Vector3.ZERO
	await wait(1.5)      # 第一个木偶要现载模型，先等它建完再数
	(a.link as Link).states.clear()
	await wait(1.0)
	var n := (a.link as Link).states.size()
	check(n >= 12 and n <= 17, "每秒约 15 份状态（%d）" % n)
	var r: Remote = seats[1].net.remotes.get(5)
	check(is_instance_valid(r) and r.is_alive() and not r.mate and r.is_in_group("air_foes"), "对方建出木偶，能被锁定")
	check(r != null and r.global_position.distance_to((a.p as Player).global_position) < 0.1, "木偶站在他的位置上")
	(a.p as Player).melee.rig.play("f1")
	await wait(0.3)
	check(r.rig.last_name == "f1", "动作跟过去（%s）" % r.rig.last_name)
	check(r.hero_id == "yujian", "拿拳")
	(a.p as Player).hero_id = "canghong"
	await wait(0.3)
	check(r.hero_id == "canghong" and r._sword != null, "换剑立刻看得到，不等名单")
	(a.p as Player).hero_id = "yujian"
	(a.p as Player).set_meta("veh_bits", 1 << 19)
	await wait(0.25)
	check((r.flags & (1 << 19)) != 0 and (r.flags >> 28) == 0, "载具位送到，武器位不漏进木偶")
	(a.p as Player).set_meta("veh_bits", 0)
	await wait(0.25)


func casts() -> void:
	var a: Dictionary = seats[0]
	var b: Dictionary = seats[1]
	var net: RoomNet = a.net
	var far: RoomNet = b.net
	var fx0 := int(far.stat["fx"])
	var pj0 := int(far.stat["proj"])
	HeroFx.recv_on = true
	HeroFx.recv_log.clear()
	(a.link as Link).items.clear()
	var c := (a.p as Player).center()
	for kind: int in [40, 12, 160]:      # 剑、拳、法诀各一个画面号
		HeroFx.send(a.p, kind, c, Vector3.FORWARD, 0.0) if (a.p as Player).get_meta("net") == net else net.send_hero_fx(kind, c, Vector3.FORWARD, 0.0)
	(a.p as Player).melee.combat_event.emit("air_launch", {"pos": c, "heavy": true})
	(a.p as Player).melee.combat_event.emit("air_awaken", {"pos": c})
	(a.p as Player).melee.combat_event.emit("air_protect", {"t": 1.5})
	net._on_proj(0, c, null, c + Vector3(20, 0, 0), {"color": Color.CYAN, "speed": 50.0, "dmg": 9.0, "life": 0.5})
	net._on_proj(0, c, a.p, c, {"speed": 50.0})
	net.send_announce("晋升", "甲晋升超限者")
	net.send_announce("§s", "3")
	net.send_announce("§x", "3,4")
	await wait(0.4)
	var sent := names(a.link)
	check(sent.count("_hero_fx") == 3 and HeroFx.recv_log.size() == 3, "三类招式画面都到（%s）" % str(HeroFx.recv_log))
	check(int(far.stat["fx"]) - fx0 == 2, "击飞和觉醒画面到了")
	check(sent.count("_proj") == 1 and int(far.stat["proj"]) - pj0 == 1, "飞剑到了；朝自己来的不发")
	var r: Remote = far.remotes[5]
	check(r._awake_fx != null and r._awake_fx.left > 10.0, "木偶描上觉醒边")
	check(r._prot_until > 0.0, "起身保护过来了")      # 首次载入特效可能卡过保护时长，看记没记下
	check((b.w as World).shouts.size() == 1 and (b.w as World).small == [["§x", "3,4"]], "横幅照发，搜点小消息不发")
	# 对波、叼人、飞龙
	net.send_clash(6, 1, 0.25)
	net.send_clash(6, 1, 0.5)
	net.send_sum_state([71, c + Vector3(0, 8, 0), Vector3.ZERO, 1, 1.0, [], 3, 2, 100.0, 1.0])
	await wait(0.3)
	check(is_equal_approx(r.clash_their, 0.5) and names(a.link).count("_clash_push") == 1, "对波进度只送最新一条")
	check(names(a.link).has("_sum_state"), "召唤物状态发出")
	# 首领消息：一个人也发、标签白名单、伤害带数
	var got: Array = []
	far.ext_msg.connect(func(f: int, tag: String, d: Array) -> void: got.append([f, tag, d]))
	net.send_ext("bkh", ["core", 12.5, 3.0], true, 6)
	net.send_ext("bks", [c, 0.5], false)
	net.send_ext("ba_tr", [5.0])
	await wait(0.3)
	var hit: Array = (a.link as Link).items.filter(func(m: Array) -> bool: return m[0] == "_ext")
	check(got.size() == 2 and got[0][0] == 5 and hit.size() == 1 and is_equal_approx(hit[0][3], 12.5), "首领消息送到，伤害带数，休战不自报")


func hits() -> void:
	var a: Dictionary = seats[0]
	var b: Dictionary = seats[1]
	var foe: Player = b.p
	var link: Link = b.link
	var puppet: Remote = a.net.remotes[6]
	foe.melee.hp = 100.0
	link.acks.clear()
	hub.cap = 7.0
	b.net.remotes[5].net_protect(0.0)
	var t0 := Time.get_ticks_msec()
	puppet.receive_hit(a.p, {"dmg": 40.0, "dir": Vector3.RIGHT, "kb": 3.0})
	while link.acks.is_empty() and Time.get_ticks_msec() - t0 < 1000:
		await spin()
	check(Time.get_ticks_msec() - t0 < 150, "命中当帧就发，回执马上回（%d 毫秒）" % (Time.get_ticks_msec() - t0))
	check(is_equal_approx(foe.melee.hp, 93.0), "按房间夹过的 7 点扣，不是对方报的 40（剩 %.1f）" % foe.melee.hp)
	check(link.acks.size() == 1 and is_equal_approx(link.acks[0][1], 7.0) and hub.pending.is_empty(), "回执是实际掉的气血 %s" % str(link.acks))
	# 躲掉：处决中打不进来
	link.acks.clear()
	foe.melee.state = Melee.M.EXECUTE
	puppet.receive_hit(a.p, {"dmg": 40.0, "dir": Vector3.RIGHT})
	await wait(0.2)
	foe.melee.state = Melee.M.READY
	check(link.acks.size() == 1 and float(link.acks[0][1]) == 0.0 and is_equal_approx(foe.melee.hp, 93.0), "没打中也回执 0")
	# 休战：两头都打不出去
	(a.link as Link).give("game:roster", {"me": 5, "add": [card(b, "", {"truce": 1})], "del": []})
	(a.link as Link).items.clear()
	await wait(0.4)
	check(a.net.no_pvp(6) and puppet.receive_hit(a.p, {"dmg": 40.0, "dir": Vector3.RIGHT}) == -1 and not puppet.is_in_group("air_foes"), "休战打不到、锁不到")
	a.net.send_hit(6, {"dmg": 9.0})
	await wait(0.2)
	check(not names(a.link).has("_hit"), "休战不发伤害")
	(a.link as Link).give("game:roster", {"me": 5, "add": [card(b)], "del": []})
	# 房间直接改气血
	var forced: Array = []
	b.net.force_hp.connect(func(d: Dictionary) -> void: forced.append(d))
	link.give("game:hp", {"hp": 0.4, "by": 5, "why": "timeout"})
	check(is_equal_approx(foe.melee.hp, 40.0) and forced.size() == 1, "房间改气血照办")
	link.give("game:hp", {"hp": 0.0, "by": 5, "why": "timeout"})
	check(foe.dead and (b.w as World)._killer == 5, "房间判死：走正常陨落，记得是谁")
	await wait(0.4)
	check(int(link.states[-1][7]) == 0, "陨落后上报气血 0")
	check(puppet.room_gone() and not puppet.visual.visible and not puppet.is_alive(), "对方那边木偶倒下收起")
	foe.dead = false
	foe.melee.hp = 100.0
	await wait(0.4)
	check(not puppet.room_gone() and puppet.visual.visible and puppet.is_alive(), "再起后木偶回来")
	# 纠正位置
	link.give("game:cast", {"m": [[1, "_warp", Marshalls.raw_to_base64(var_to_bytes([Vector3(9, 0, 1)]))]]})
	check(foe.global_position.is_equal_approx(Vector3(9, 0, 1)), "房间退回位置")
	link.give("game:cast", {"m": [[5, "_warp", Marshalls.raw_to_base64(var_to_bytes([Vector3(500, 0, 1)]))]]})
	check(foe.global_position.is_equal_approx(Vector3(9, 0, 1)), "别人冒充不了房间")
	foe.global_position = Vector3(8, 0, 0)


func quiet() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	link.items.clear()
	net.send_dig(Vector3.ZERO, 2.0, 0.0)
	net.dx_send(0, Vector3.ZERO, Vector3.UP, 1.0, 1.0)
	net.send_mob_attack(6, 1, 5.0, false, Vector3.UP)
	net.send_mob_hit(6, 1, 5.0, Vector3.UP, false, "", 1.0)
	net.send_mob_dead(1, Vector3.ZERO, 1, 1.0, 2, 5)
	net.send_drop("5:1", Vector3.ZERO, {}, [], "箱")
	net.send_claim("5:1")
	net.ex_boss_claim(3, 60.0)
	net.ex_boss_dead(3, net.room_t, 5)
	net.ex_boss_claim(3, 60.0)
	net.ex_boss_fx(1, "x", {})
	net._mobs.rpc([])
	net._roster.rpc(net.players)
	check(not net.host(1) and not await net.join("127.0.0.1", 1), "开房、连 IP 都不通")
	await wait(0.2)
	check(link.items.is_empty(), "怪、掉落、拆楼、归属一条不发 %s" % str(names(link)))
	var w: World = a.w
	check(w.granted == [["5:1", true]], "本地掉落当场归自己")
	check(w.boss_owner.size() == 2 and w.boss_owner[0][1] == 5 and w.boss_owner[1][1] == 0, "镇守归属本机判，冷却照算")
	var mob := Node3D.new()
	check(net.ref_of(mob) == [0] and net.ref_of(a.p) == [1, 5] and net.node_of([2, 6, 1]) == null, "怪不过网")
	mob.free()
	check(net.claim({"raid": "r1", "ev": [{"q": 1, "t": "mob"}]}) and link.claims[-1]["raid"] == "r1" and int(link.claims[-1]["recoveryId"]) == link.rid, "申报原样送出")
	var seen: Array = []
	net.loot.connect(func(d: Dictionary) -> void: seen.append(d))
	net.boss_state.connect(func(d: Dictionary) -> void: seen.append(d))
	check(link.give("game:loot", {"raid": "r1", "ack": 1, "res": []}) and link.give("game:boss", {"id": "golem"}) and seen.size() == 2, "奖励和首领走信号")
	check(not link.give("game:raid", {}) and not link.give("state", {"state": "ready"}), "别家的包不抢")


func roster() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	var c := {"id": 9, "name": "一二三四五六七八九十甲乙丙丁", "realm": 3, "lv": 33, "hero": "", "look": {"weapon": "sword"}}
	link.give("game:roster", {"me": 5, "add": [c], "del": []})
	check(net.players.size() == 3 and str(net.players[9]["name"]).length() == 12 and net.players[9]["hero"] == "canghong", "新人进名单")
	check(net.remotes.size() == 1, "没有位置先不建木偶")
	link.give("peers", {}, PackedFloat32Array([7, 3, 0, 3, 0, 0, 0, 0, 1, 0, 3, 33, 0, 0, 0, 0]))
	await wait(0.2)
	check(net.remotes.has(9) and (net.remotes[9] as Remote).hero_id == "canghong", "有位置后建出来")
	link.give("game:roster", {"me": 5, "add": [], "del": [9]})
	await spin(2)
	check(not net.players.has(9) and not net.remotes.has(9) and not net.crowd.rows.has(9), "走了就清干净")
	link.give("peers", {}, PackedFloat32Array([7, 3, 0, 3, 0, 0, 0, 0, 1, 0, 3, 33, 0, 0, 0, 0]))
	await wait(0.15)
	check(not net.remotes.has(9), "不在名单里的位置不认")
	var mine: Array = net.players.keys()
	link.give("game:roster", {"recoveryId": 1, "me": 77, "full": 1, "add": [], "del": []})
	check(net.players.keys() == mine and net.my_id == 5, "旧轮次的名单不认")


func malformed() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	var hp := (a.p as Player).melee.hp
	var bad0 := int(net.room_stat["bad"])
	link.acks.clear()
	for m: Variant in [[6, "_hit", "@@@@", 5.0, 41], [6, "_hit", Marshalls.raw_to_base64(var_to_bytes([1, 2])), 5.0, 42], [6, "_nope", "", 1.0],
			[6], "x", [6, 3, ""], [6, "_roster", Marshalls.raw_to_base64(var_to_bytes([{}]))], [6, "_hit", Wire.encode([5.0, Vector3.UP, 1.0, false, "", false, {}]), "9", 43]]:
		link.give("game:cast", {"m": [m]})
	link.give("game:cast", {"m": "x", "p": [1, [2], ["a", 3]]})
	link.give("game:cast", {"m": [[66, "_hit", Wire.encode([5.0, Vector3.UP, 1.0, false, "", false, {}]), 5.0, 44]]})
	link.give("peers", {}, PackedFloat32Array([4, NAN, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0]))
	link.give("peers", {}, PackedFloat32Array([1, 2, 3]))
	link.give("game:hp", {"hp": "0"})
	link.give("game:roster", {"me": "x", "add": [3, {"id": "9"}], "del": ["6"]})
	await wait(0.2)
	check((a.p as Player).melee.hp == hp and net.players.has(6) and net.my_id == 5, "坏包不改任何东西")
	check(link.acks.map(func(r: Array) -> int: return int(r[0])) == [41, 42, 43, 44] and link.acks.all(func(r: Array) -> bool: return float(r[1]) == 0.0), "带编号的坏伤害也回执 0")
	check(int(net.room_stat["bad"]) - bad0 >= 7, "坏包记数（%d）" % (int(net.room_stat["bad"]) - bad0))
	for i in 25:
		link.give("game:cast", {"m": [[6, "_fx", "@@@@"]]})
	var fx := int(net.stat["fx"])
	link.give("game:cast", {"m": [[6, "_fx", Wire.encode([0, Vector3(1, 1, 1), 0])]]})
	check(int(net.stat["fx"]) == fx, "一直发坏包的人先不理")


func reconnect() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	var puppet: Variant = net.remotes[6]
	net.round_changed(0)
	net.send_hit(6, {"dmg": 5.0})
	link.items.clear()
	await wait(0.2)
	check(link.items.is_empty() and net.active and is_same(net.remotes.get(6), puppet), "断线时世界和木偶都留着，不发包")
	link.rid = 205
	net.round_changed(205)
	link.give("game:cast", {"recoveryId": 105, "m": [[6, "_fx", Wire.encode([0, Vector3.ONE, 0])]]})
	link.give("game:roster", {"full": 1, "me": 5, "add": [card(a), card(seats[1])], "del": []})
	link.states.clear()
	await wait(0.3)
	check(not link.states.is_empty() and is_same(net.remotes.get(6), puppet), "接回后继续报位置，木偶没重建")
	var fx := int(net.stat["fx"])
	link.give("game:cast", {"m": [[6, "_fx", Wire.encode([0, Vector3.ONE, 0])]]})
	check(int(net.stat["fx"]) == fx + 1, "新一轮的招式照收")


func budget() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	await wait(1.6)
	link.sizes.clear()
	link.items.clear()
	link.states.clear()
	var until := Time.get_ticks_msec() + 3000
	var frames := 0
	while Time.get_ticks_msec() < until:
		frames += 1
		for i in 4:
			net.send_hero_fx(12, (a.p as Player).center(), Vector3.FORWARD, 0.0)
		await spin()
	var worst := int(link.sizes.max())
	check(link.sizes.size() <= 3 * 23 + 33, "狂放三秒也不超频（%d 条）" % link.sizes.size())
	check(worst <= 3900, "单条不超 3900 字节（最大 %d）" % worst)
	# 机器忙到一秒不足十五帧时，最多一帧一份
	check(link.states.size() >= mini(36, int(frames * 0.6)), "位置不被特效挤掉（%d 帧 %d 份）" % [frames, link.states.size()])
	net.send_hit(6, {"dmg": 1.0})
	await spin(3)
	check(names(link).has("_hit"), "队列满着伤害也插得进去")
	link.up = false
	net.send_hit(6, {"dmg": 2.0})
	await spin(3)
	link.items.clear()
	link.up = true
	await spin(3)
	check(names(link).count("_hit") == 1, "桥没接上时伤害留着，恢复后只补一次")


## 手机档四十个旁人：近处完整、打得到，远处合批低模；载具和正在交手的不降；走近了换回来
func crowd() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	var link: Link = a.link
	(a.p as Player).global_position = Vector3.ZERO
	Vfx.lite = true
	var add: Array = []
	for i in 40:
		add.append({"id": 20 + i, "name": "路人%d" % i, "realm": 2, "lv": 21, "hero": "", "look": {}})
	link.give("game:roster", {"me": 5, "add": add, "del": []})
	var feed := func(near_id: int) -> void:
		var f := PackedFloat32Array()
		for i in 40:
			var x := 4.0 if 20 + i == near_id else 12.0 + 4.0 * i
			f.append_array([18 + i, x, 0, 0, 0, 0, 0, 0, 1, 0, 2, 21, 0, 8 if i == 20 else 0, 0, 0])
		link.give("peers", {}, f)
	var until := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until:
		feed.call(0)
		await spin(4)
	var full := net.remotes.values().filter(func(r: Remote) -> bool: return not r._lod)
	var keep: int = net.CrowdFar.keep()
	print("    建出 %d 个木偶，完整 %d 个（名额 %d），低模 %d 个" % [net.remotes.size(), full.size(), keep, net.crowd._far.size()])
	check(full.size() >= keep and full.size() <= keep + 2, "完整模型不超名额")
	check(net.remotes.size() < 25 and net.crowd._far.size() >= 30, "远的不建木偶，只画低模")
	check(net.remotes.has(40) and not (net.remotes[40] as Remote)._lod, "开车的始终完整")
	var mid: Remote = net.remotes.get(30)
	check(mid != null and mid._lod and mid.is_alive() and mid.is_in_group("air_foes"), "稍远的低模照样打得到")
	until = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < until:
		feed.call(59)
		await spin(4)
	check(net.remotes.has(59) and not (net.remotes[59] as Remote)._lod and not net.crowd._far.has(59), "走到跟前换成完整模型")
	var us := Time.get_ticks_usec()
	for i in 200:
		net.crowd.tick(net, Vector3.ZERO, 0.0)
	print("    四十人分档一帧 %.3f 毫秒（本机，不含木偶自己）" % (float(Time.get_ticks_usec() - us) / 200000.0))
	link.give("game:roster", {"me": 5, "add": [], "del": add.map(func(c: Dictionary) -> int: return c["id"])})
	await spin(3)
	check(net.remotes.size() <= 1 and net.crowd._far.size() <= 1, "人都走了，木偶和低模一起清")
	Vfx.lite = false


## 匀速、转弯、停下，近处 15 Hz 带抖动、远处 4 Hz，路上 150 毫秒。看每帧位移有没有顿挫
func smooth() -> void:
	for mode: Array in [["近处 15 Hz", 1.0 / 15.0, 12.0], ["远处 4 Hz", 0.25, 40.0]]:
		var r := Remote.new()
		r.room_peer = true
		r.net = seats[0].net
		r.peer_id = 6
		r.player = seats[0].p
		root.add_child(r)
		r.set_process(false)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var speed: float = mode[2]
		var path := func(t: float) -> Vector3: return Vector3(speed * minf(t, 4.0), 0.0, 0.0)
		var queue: Array = []
		var next := 0.0
		var steps: Array = []
		var lag := 0.0
		var back := 0.0
		var last := Vector3.ZERO
		var dt := 1.0 / 60.0
		var t := 0.0
		while t < 6.0:
			if t >= next:
				next += float(mode[1])
				queue.append([t + 0.15 + rng.randf_range(0.0, 0.03), path.call(t), Vector3(speed, 0, 0) if t < 4.0 else Vector3.ZERO])
			while not queue.is_empty() and float(queue[0][0]) <= t:
				var q: Array = queue.pop_front()
				r.push_state(q[1], 0.0, 0, 2, 100.0, "", 0, 21, q[2], 0)
			r._process(dt)
			if t > 1.5 and t < 4.0:
				steps.append((r.global_position.x - last.x) / dt)
				lag = maxf(lag, absf((path.call(t) as Vector3).x - r.global_position.x))
			if t > 4.0:
				back = maxf(back, last.x - r.global_position.x)
			last = r.global_position
			t += dt
		var low: float = steps.min()
		var high: float = steps.max()
		check(low > speed * 0.7 and high < speed * 1.35, "%s：匀速时每帧速度 %.1f~%.1f（真 %.0f）" % [mode[0], low, high, speed])
		check(lag < speed * 0.3, "%s：最多落后 %.2f 米" % [mode[0], lag])
		check(absf(last.x - speed * 4.0) < 0.05 and back < speed * dt * 1.6, "%s：停下收到位，单帧最多回 %.2f 米" % [mode[0], back])
		r.queue_free()
	await spin()


func leave() -> void:
	var a: Dictionary = seats[0]
	var net: RoomNet = a.net
	net.close_level()
	check(not net.active and net.players.is_empty() and net.raid == null and net.remotes.is_empty(), "回大厅清干净")
	(a.link as Link).states.clear()
	await wait(0.2)
	check((a.link as Link).states.is_empty(), "回大厅后不再报")
	var path := net.get_path()
	net.queue_free()
	seats[1].net.queue_free()
	await process_frame
	await process_frame
	check(get_multiplayer(path) == get_multiplayer(), "节点没了，路径还给默认联机口")
	check(not Proj.net_sink.is_valid(), "飞剑转发口还回去")
