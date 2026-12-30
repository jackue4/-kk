extends "res://scripts/net.gd"
## NET-01 房间版联机：对外还是 net.gd 那一套接口，底下不开 ENet，改由 Aihago 房间转发。
## · 给自己的节点路径装一个 MultiplayerAPIExtension（room_api.gd），net.gd 里现有的 .rpc() / .rpc_id() 都落到 outgoing()；
##   只有白名单里的画面类和伤害类会发出去，怪、掉落、拆楼、开房那些一律不发（世界各人本地跑）。
## · 收到的先核对来人、参数类型和长度（room_wire.gd），再照局域网那样调本地方法，所以木偶、招式、特效都是同一套代码。
## · 伤害数用服务端给的，打完把实际掉了多少血回执过去；服务端也能直接改我的气血。
## 编号：别人 = 服务端席位号 + 2，1 = 服务端，0 = 全体。消息格式见 docs/任务计划/任务卡/NET-01.md。
## 故意不写 class_name。

signal loot(d: Dictionary)          # game:loot 整条（raid / ack / res）
signal boss_state(d: Dictionary)    # game:boss 整条
signal force_hp(d: Dictionary)      # game:hp 整条。改血时气血已经改好；判死时先发信号，让搜打撤管理器记下是服务端判的

const RoomApi := preload("res://scripts/net_v2/room_api.gd")
const Wire := preload("res://scripts/net_v2/room_wire.gd")
const Crowd := preload("res://scripts/net_v2/room_crowd.gd")
const CrowdFar := preload("res://scripts/net_v2/crowd_far.gd")

const PEER := 2
const STRIDE := 16
## 服务端每秒收 25 条、突发 40，单条 3900 字节（再长平台直接断线）。这里各留一点
const RATE := 23.0
const BURST := 32.0
const BYTES_MAX := 3600
const ITEMS_MAX := 12
const QUEUE_MAX := 60
const VISUAL_GAP := 40           # 两次补发画面至少隔多久（毫秒）；平时画面搭着状态包走
const RESERVE := 8.0             # 额度剩得不多时画面不单独发，留给伤害和回执
const LOOSE_AGE := 450           # 画面排队超过这么久就不发了（毫秒）
const PROJ_RATE := 24.0
const BAD_MAX := 20              # 十秒里坏包这么多就先不理这个人
const BAD_MS := 10000
## 状态位 28 = 带了武器、29 = 手里是剑。换武器立刻看得到，不用等账号名单更新
const WEAPON_BIT := 1 << 28
const SWORD_BIT := 1 << 29
const VIEW_BITS := (1 << 28) - 1
const BOSS_TAGS := ["bks", "bkst", "bke", "bkr", "bkho", "bkw", "bkh", "bar", "bas", "bat", "bac", "baq"]

var transport: Object = null
var round_id := 0
var live := false                # 关卡建好、人能动了：开始报位置、收别人的招
var crowd := Crowd.new()
var room_stat := {"tx": 0, "tx_items": 0, "tx_bytes": 0, "rx_cast": 0, "bad": 0, "dropped": 0, "acks": 0, "unsent": 0}

var _api: RoomApi
var _tokens := BURST
var _last_us := 0
var _state_at := 0.0
var _flushed := 0
var _queue: Array = []           # [名字, 收件人, b64, 伤害或 null, 急不急, 入队毫秒, 合并键]
var _acks: Array = []
var _claims: Array = []
var _claim_raid := ""
var _poses := {0: ""}
var _truce := {}                 # peer id → 到什么时候（毫秒），-1 = 等名单改
var _bad := {}                   # peer id → [次数, 从什么时候数起]
var _sums := {}                  # peer id → {飞龙编号: 最后一次}
var _fx_room := 0.0
var _sink_prev := Callable()
var _path := NodePath()


# ---------------------------------------------------------------- 挂上 / 拆掉

func _enter_tree() -> void:
	_path = get_path()
	_api = RoomApi.new()
	_api.owner = weakref(self)
	get_tree().set_multiplayer(_api, _path)


func _exit_tree() -> void:
	close_level()
	if player != null and is_instance_valid(player) and player.has_meta("net") and is_same(player.get_meta("net"), self):
		player.remove_meta("net")
	get_tree().set_multiplayer(null, _path)
	_api = null
	_peer = null


## 不走 net.gd 的 _ready：没有局域网发现、开房、关窗散场那些
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# net.gd 很多发送口先看 _peer 在不在。这里只占位，不联网
	_peer = ENetMultiplayerPeer.new()
	_last_us = Time.get_ticks_usec()
	if player != null and not player.has_meta("net"):
		player.set_meta("net", self)


func bind_room(t: Object) -> void:
	transport = t


## 进图：关卡开始建之前调。这时起 active 为真，搜打撤管理器建好会自己 enter_world
func open_level(map: String, rid: int) -> void:
	close_level(false)
	if rid != round_id:
		round_changed(rid)
	map_id = map
	world_on = true
	active = true
	is_host = false
	welcomed = true
	team_size = 1
	seed_v = WorldClock.map_seed(map)
	room_t = WorldClock.now()
	host_run_t = 0.0
	drop_n = 0
	cleared.clear()
	pending_drops = []
	_claims.clear()
	_me_row()
	roster_changed.emit()


## 关卡揭幕、放人了（true）/ 又收起来（false）
func set_live(on: bool) -> void:
	live = on and active
	_queue.clear()
	_state_at = 0.0


func close_level(forget := true) -> void:
	live = false
	if raid != null:
		leave_world()
	crowd.clear()
	active = false
	world_on = false
	welcomed = false
	_queue.clear()
	_acks.clear()
	_claims.clear()
	_awake_bits.clear()
	if forget:
		round_id = 0
		players.clear()
		_truce.clear()
		_bad.clear()
		Truce.room_set(0.0)
		roster_changed.emit()


## 换了一轮（断线重连）；0 = 正断着。人和木偶留着，等新一轮的整份名单来对；没回执的伤害作废，服务端自己会结
func round_changed(rid: int) -> void:
	if rid == round_id:
		return
	round_id = rid
	_queue.clear()
	_acks.clear()
	_poses = {0: ""}
	_bad.clear()
	_state_at = 0.0


func leave() -> void:
	close_level()


func close_room() -> void:
	close_level()


# ---------------------------------------------------------------- 进出关卡

func enter_world(r: Node3D) -> void:
	super(r)
	crowd.reset_view()
	if Proj.net_sink != _on_proj:
		_sink_prev = Proj.net_sink
		Proj.net_sink = _on_proj
	if crowd.enabled and map_id != "lobby":      # 大厅没有黑幕，人多到要用低模时 crowd 自己分帧烘
		CrowdFar.warm(r)      # 载入黑幕里分帧烘远处低模，不等它


func leave_world() -> void:
	if player != null and is_instance_valid(player) and player.melee != null and player.melee.combat_event.is_connected(_on_combat_event):
		player.melee.combat_event.disconnect(_on_combat_event)
	if Proj.net_sink == _on_proj:
		Proj.net_sink = _sink_prev if _sink_prev.is_valid() else Callable()
	_sink_prev = Callable()
	super()
	crowd.reset_view()


## 已经有的木偶；挨了他一下、他却还没轮到建，就马上建
func _remote(id: int) -> Remote:
	if remotes.has(id) and is_instance_valid(remotes[id]):
		return remotes[id]
	if not crowd.rows.has(id):
		return null
	var r := build_remote(id)
	if r != null:
		apply_row(r, crowd.rows[id])
	return r


func build_remote(id: int) -> Remote:
	if raid == null or not is_instance_valid(raid) or not players.has(id):
		return null
	var r := Remote.new()
	r.room_peer = true
	r.net = self
	r.peer_id = id
	r.player = player
	raid.add_child(r)
	r.set_info(players[id], false)
	remotes[id] = r
	return r


func apply_row(r: Remote, row: Crowd.Row) -> void:
	row.fresh = false
	if row.flags & WEAPON_BIT:
		var h := "canghong" if row.flags & SWORD_BIT else "yujian"
		var info: Dictionary = players[r.peer_id]
		if str(info.get("hero", "")) != h:
			info["hero"] = h
			r.set_info(info, false)
	var bits := row.flags & VIEW_BITS
	r.push_state(row.pos, row.yaw, row.st, row.realm, row.hp * 100.0, row.pose, row.pose_n, row.lv, row.vel, bits)
	# 觉醒提前收了，描边跟着收（同 net.gd 的 _state）
	var was := int(_awake_bits.get(r.peer_id, 0))
	_awake_bits[r.peer_id] = bits & 32
	if bits & 32:
		if was != 0:
			r.room_awake()      # 头一包先让 air_awaken 那下来放，没来再补
	elif was != 0:
		r.awaken_stop()


# ---------------------------------------------------------------- 每帧

func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := minf(float(us - _last_us) * 0.000001, 0.5)      # 真实时间：顿帧、慢动作时房间不等人
	_last_us = us
	_tokens = minf(_tokens + RATE * dt, BURST)
	if not active:
		return
	room_t = WorldClock.now()
	if map_id != "lobby" and _truce.has(my_id) and truced(my_id) and Truce.left() < 0.5:
		Truce.room_set(1.0)      # 名单里只写在不在休战，不写剩几秒：没撤掉就一直续
	_proj_budget = minf(_proj_budget + PROJ_RATE * dt, PROJ_RATE * 0.5)
	_fx_room = minf(_fx_room + (14.0 if Vfx.lite else 60.0) * dt, 14.0 if Vfx.lite else 60.0)
	if raid != null and is_instance_valid(raid) and player != null:
		var eye := player.global_position
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(eye) < 60.0:
			eye = eye.lerp(cam.global_position, 0.3)
		crowd.tick(self, eye, minf(dt, 0.1))
	_state_at -= dt
	if not _claims.is_empty():
		_send_claims()
	# 等这一帧别人都写完再打包：同一帧里的伤害、特效、回执合成一条
	_flush.call_deferred()


func _flush() -> void:
	if transport == null or round_id <= 0 or not is_inside_tree():
		return
	if _queue.is_empty() and _acks.is_empty() and not (live and _state_at <= 0.0):
		return      # 这一帧没有要发的
	var now := Time.get_ticks_msec()
	_trim(now)
	for i in 4:
		var state: Array = _my_state() if live and i == 0 and _state_at <= 0.0 else []
		var urgent := not _acks.is_empty() or _has_urgent()
		var spare := not _queue.is_empty() and now - _flushed >= VISUAL_GAP and _tokens > RESERVE
		if state.is_empty() and not urgent and not spare or _tokens < 1.0:
			return
		if not _send_one(state, now):
			return


func _send_one(state: Array, now: int) -> bool:
	var msg := {"recoveryId": round_id}
	var size := 64
	if not state.is_empty():
		msg["s"] = state
		size += 160
	var acks := _acks.slice(0, 24)
	if not acks.is_empty():
		msg["a"] = acks
		size += acks.size() * 24
	var items: Array = []
	var taken: Array = []
	# 伤害和回话先装，画面按先后补满
	for pass_i in 2:
		for q: Array in _queue:
			if bool(q[4]) != (pass_i == 0) or items.size() >= ITEMS_MAX:
				continue
			var add := (q[2] as String).length() + 48
			if size + add > BYTES_MAX:
				continue
			size += add
			items.append([q[0], q[1], q[2]] if q[3] == null else [q[0], q[1], q[2], q[3]])
			taken.append(q)
	if not items.is_empty():
		msg["m"] = items
	if not bool(transport.call("relay", round_id, JSON.stringify(msg, "", false))):
		room_stat["unsent"] += 1
		_tokens = minf(_tokens, 4.0)      # 断流时别攒满突发：接上那一下和压着的旧包一起到，会超平台每秒条数被踢
		return false      # 没接上：伤害和回执留着下一帧再试
	_tokens -= 1.0
	_flushed = now
	if not state.is_empty():
		_state_at = maxf(_state_at + 1.0 / STATE_HZ, 0.0) if _state_at > -0.03 else 1.0 / STATE_HZ
	_acks = _acks.slice(acks.size())
	for q: Array in taken:
		_queue.erase(q)
	room_stat["tx"] += 1
	room_stat["tx_items"] += items.size()
	room_stat["tx_bytes"] += size
	return true


func _has_urgent() -> bool:
	for q: Array in _queue:
		if q[4]:
			return true
	return false


func _trim(now: int) -> void:
	var keep: Array = []
	for q: Array in _queue:
		if now - int(q[5]) > LOOSE_AGE and Wire.LOOSE.has(q[0]):
			room_stat["dropped"] += 1
		elif now - int(q[5]) <= 5000:
			keep.append(q)
	_queue = keep


func _my_state() -> Array:
	if player == null or not is_instance_valid(player) or player.melee == null:
		return []
	var rig := player.melee.rig
	var flags := (1 if player.caster.channeling else 0) | (2 if player.air.in_clash() else 0) | int(player.air.pvp_flags())
	flags = flags & VIEW_BITS | WEAPON_BIT | (SWORD_BIT if _my_hero() == "canghong" else 0)
	var hp := 0.0 if player.dead else player.melee.hp / player.melee.HP_MAX
	var lv := int(raid.lv) if raid != null and is_instance_valid(raid) else 1
	return Wire.state(player.global_position, player.visual.rotation.y, player.velocity, hp, int(player.st), player.realm_idx, lv, flags,
			rig.last_name, rig.play_n)


# ---------------------------------------------------------------- 发

## room_api 把 net.gd 的远程调用送到这里。不在白名单的直接吞掉：怪、友军、掉落、判归属、拆楼、对时、开房握手
func outgoing(to: int, method: StringName, args: Array) -> int:
	var id := String(method)
	if not live or round_id <= 0 or to == my_id and id != "_ext":
		return OK
	var dmg: Variant = null
	match id:
		"_hit":
			dmg = float(args[0])
		"_sum_hit":
			dmg = float(args[1])
		"_hit_res":
			dmg = 0.0
		"_ext", "_ext_u":
			if str(args[0]) == "bkh" and args[1].size() > 1:
				dmg = maxf(float(args[1][1]), 0.0)
		_:
			if not Wire.VISUAL.has(id):
				room_stat["dropped"] += 1
				return OK
	if to < 0 or to == 1 or dmg != null and not is_finite(dmg):
		return OK
	var b64 := Wire.encode(args)
	if b64 == "":
		room_stat["dropped"] += 1
		return ERR_INVALID_DATA
	var loose := Wire.LOOSE.has(id)
	var key := ""
	if Wire.LATEST.has(id):
		key = "%s:%d:%s" % [id, to, str(args[0]) if id == "_ext_u" else str(args[0][0]) if id == "_sum_state" else ""]
		for q: Array in _queue:
			if q[6] == key:
				q[2] = b64
				q[5] = Time.get_ticks_msec()
				return OK
	if _queue.size() >= QUEUE_MAX:
		if loose:
			room_stat["dropped"] += 1
			return ERR_BUSY
		for q: Array in _queue:
			if Wire.LOOSE.has(q[0]):
				_queue.erase(q)
				break
	_queue.append([id, maxi(to, 0), b64, dmg, not loose and id != "_announce", Time.get_ticks_msec(), key])
	return OK


func _can_show() -> bool:
	return live and raid != null and player != null and players.size() > 1 and crowd.audience


## 末尾多带一份我出手时站在哪：别人屏幕上的我是推算的，画面挪到木偶身上才对得齐
func send_hero_fx(kind: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	if _can_show():
		_hero_fx.rpc(kind, pos, dir, roll, player.center())


func _on_proj(k: int, from: Vector3, tgt: Variant, aim: Vector3, opts: Dictionary) -> void:
	if _sink_prev.is_valid() and _sink_prev != _on_proj:
		_sink_prev.call(k, from, tgt, aim, opts)
	# 朝我来的是本地的怪和对手打的，别人那边没有它们
	if not _can_show() or _proj_budget < 1.0 or bool(opts.get("ghost", false)) or is_same(tgt, player):
		return
	_proj_budget -= 1.0
	_proj.rpc(k, from, ref_of(tgt), aim, Wire.pack_opts(opts), player.center())


func _on_combat_event(kind: String, info: Dictionary) -> void:
	if kind == "air_protect" or _can_show():
		super(kind, info)


func send_sum_state(st: Array) -> void:
	if _can_show():
		super(st)


## 横幅照发。借这条通道的小消息只留「有人在撤离」：搜点各搜各的，击败由服务端记
func send_announce(title: String, line: String) -> void:
	if live and (not title.begins_with("§") or title == "§x"):
		super(title, line)


## 只有首领和助战的消息走房间，一个人在图里也要发（气血账在服务端）
func send_ext(tag: String, data: Array, reliable := true, to_id := 0) -> void:
	if not live or not BOSS_TAGS.has(tag):
		return
	if reliable:
		_ext.rpc_id(to_id, tag, data)
	else:
		_ext_u.rpc_id(to_id, tag, data)


func send_hit(to_id: int, info: Dictionary) -> void:
	if not live or truced(to_id):
		return
	crowd.hold(to_id)
	super(to_id, info)


func send_sum_hit(to_id: int, sum_id: int, u: float, dir: Vector3, heavy: bool) -> void:
	if live and not truced(to_id):
		super(to_id, sum_id, u, dir, heavy)


func send_dragon_hold(to_id: int, op: int, t := 0.0) -> void:
	if op != DHOLD_ON or not truced(to_id):
		super(to_id, op, t)


func send_clash(to_id: int, op: int, v: float) -> void:
	if op == 1 or op == 2 or not truced(to_id):
		super(to_id, op, v)


func _on_hero_changed(_id: String) -> void:
	_state_at = 0.0


# ---- 世界各跑各的：下面这些在房间里没有对象，归属当场判给自己 ----

func send_dig(_pos: Vector3, _radius: float, _floor_y: float, _bowl := false) -> void:
	pass


func dx_send(_kind: int, _a: Vector3, _b: Vector3, _r: float, _power: float) -> void:
	pass


func send_mob_attack(_to_id: int, _nid: int, _dmg: float, _heavy: bool, _dir: Vector3) -> void:
	pass


func send_mob_hit(_owner_id: int, _nid: int, _dmg: float, _dir: Vector3, _heavy: bool, _launch: String, _kb: float) -> void:
	pass


func send_mob_dead(_nid: int, _pos: Vector3, _lv: int, _xp_k: float, _lair: int, _last_hitter: int) -> void:
	pass


func send_drop(_nid: String, _pos: Vector3, _item: Dictionary, _items: Array, _title: String) -> void:
	pass


func send_claim(nid: String) -> void:
	if raid != null and is_instance_valid(raid):
		raid.net_granted(nid, true)


func ex_boss_fx(_nid: int, _kind: String, _params: Dictionary) -> void:
	pass


func ex_boss_dead(idx: int, t: float, _killer: int) -> void:
	_ex_tab()
	_ex_bosses[idx] = t
	_ex_boss_own.erase(idx)


func ex_boss_claim(idx: int, respawn: float) -> void:
	if active:
		_ex_boss_judge(idx, my_id, respawn)


func ex_boss_release(idx: int) -> void:
	_ex_boss_free(idx, my_id)


## 怪的编号只在本机有意义，不过网
func ref_of(n: Variant) -> Array:
	if n != null and is_instance_valid(n) and (n is Remote or n == player):
		return super(n)
	return [0]


func node_of(ref: Array) -> Node3D:
	return super(ref) if not ref.is_empty() and int(ref[0]) == 1 else null


func no_pvp(id: int) -> bool:
	return super(id) or truced(id)


func is_mate(id: int) -> bool:
	return id == my_id


## 他正在休战（打首领、刚打完、复活保护），名单里写着
func truced(id: int) -> bool:
	if map_id == "lobby":
		return true      # 大厅谁也打不了谁，不等名单到
	if not _truce.has(id):
		return false
	var until := int(_truce[id])
	return until < 0 or until > Time.get_ticks_msec()


# ---------------------------------------------------------------- 奖励申报

## 报一件事给服务端，结果走 loot 信号。ev = 一条事件（可带 raid），或整份 {raid, ev:[...]}。
## 序号和没确认的重发由调用方管；这里只负责合并和限频
func claim(ev: Dictionary) -> bool:
	if transport == null or round_id <= 0 or not active:
		return false
	if ev.get("ev") is Array:
		return bool(transport.call("claim", round_id, JSON.stringify({"recoveryId": round_id, "raid": ev.get("raid", _claim_raid), "ev": ev["ev"]}, "", false)))
	var one := ev.duplicate()
	if one.has("raid"):
		_claim_raid = str(one["raid"])
		one.erase("raid")
	_claims.append(one)
	return true


func _send_claims() -> void:
	if transport == null or round_id <= 0:
		return
	var batch := _claims.slice(0, 16)
	if bool(transport.call("claim", round_id, JSON.stringify({"recoveryId": round_id, "raid": _claim_raid, "ev": batch}, "", false))):
		_claims = _claims.slice(batch.size())


# ---------------------------------------------------------------- 收

## main._room_packet 先问这里。返回 true = 是我管的，别处不用再看
func packet(kind: String, header: Dictionary, floats: PackedFloat32Array) -> bool:
	if kind not in ["peers", "game:peers", "game:roster", "game:cast", "game:hp", "game:loot", "game:boss"]:
		return false
	if round_id <= 0 or int(header.get("recoveryId", 0)) != round_id:
		return true
	match kind:
		"peers", "game:peers":
			_peers_in(floats)
		"game:roster":
			_roster_in(header)
		"game:cast":
			_cast_in(header)
		"game:hp":
			_hp_in(header)
		"game:loot":
			loot.emit(header)
		"game:boss":
			boss_state.emit(header)
	return true


func _near(p: Vector3) -> Vector3:
	if player == null or not is_instance_valid(player):
		return p
	var lv: Variant = raid.get("level") if raid != null and is_instance_valid(raid) else null
	var span := float((lv as Object).call("period")) if is_instance_valid(lv) and (lv as Object).has_method("period") else 0.0
	if span > 0.0:
		var ref := player.global_position
		p.x += roundf((ref.x - p.x) / span) * span
		p.z += roundf((ref.z - p.z) / span) * span
	return p


func _peers_in(f: PackedFloat32Array) -> void:
	if f.size() % STRIDE != 0:
		room_stat["bad"] += 1
		return
	var now := Time.get_ticks_msec()
	for o in range(0, f.size(), STRIDE):
		var id := int(f[o]) + PEER
		if id == my_id or not players.has(id):
			continue
		var pos := Vector3(f[o + 1], f[o + 2], f[o + 3])
		var vel := Vector3(f[o + 5], f[o + 6], f[o + 7])
		if not pos.is_finite() or not vel.is_finite() or not is_finite(f[o + 4]) or not is_finite(f[o + 8]) or pos.length() > Wire.POS_MAX:
			room_stat["bad"] += 1
			continue
		var row: Crowd.Row = crowd.rows.get(id)
		if row == null:
			row = Crowd.Row.new()
			crowd.rows[id] = row
		pos = _near(pos)
		if not pos.is_equal_approx(row.pos):
			row.moved = now
		row.pos = pos
		row.yaw = f[o + 4]
		row.vel = vel.limit_length(900.0)
		row.hp = clampf(f[o + 8], 0.0, 1.0)
		row.st = clampi(int(f[o + 9]), 0, 8)
		row.realm = clampi(int(f[o + 10]), 0, Realm.count() - 1)
		row.lv = maxi(int(f[o + 11]), 1)
		row.flags = int(f[o + 12]) | int(f[o + 13]) << 16
		var pose := int(f[o + 14])
		if _poses.has(pose):
			row.pose = _poses[pose]
			row.pose_n = int(f[o + 15])
		row.at = now
		row.fresh = true
	stat["peers"] = int(stat.get("peers", 0)) + 1


func _me_row() -> void:
	if players.has(my_id):
		return
	players[my_id] = {"name": my_name, "team": my_id, "size": 1, "realm": player.realm_idx if player != null else 0, "map": map_id, "hero": _my_hero()}


func _roster_in(d: Dictionary) -> void:
	var me := int(d.get("me", 0))
	if me >= PEER and me != my_id:
		if players.has(my_id) and my_id == 1:
			players.erase(my_id)
		my_id = me
	var seen := {my_id: true}
	var adds: Variant = d.get("add", [])
	if adds is Array:
		for v: Variant in adds:
			if v is Dictionary and _roster_row(v):
				seen[int(v["id"])] = true
	var dels: Variant = d.get("del", [])
	if dels is Array:
		for v: Variant in dels:
			if v is float or v is int:
				_forget(int(v))
	if d.get("full"):
		for id: int in players.keys():
			if not seen.has(id):
				_forget(id)
	_me_row()
	roster_changed.emit()


func _roster_row(v: Dictionary) -> bool:
	var raw: Variant = v.get("id")
	if not (raw is float or raw is int) or int(raw) < PEER:
		return false
	var id := int(raw)
	var old: Dictionary = players.get(id, {})
	var info := {"name": str(v.get("name", old.get("name", "道友"))).left(12), "team": id, "size": 1, "map": map_id,
			"realm": int(v.get("realm", old.get("realm", 0))), "lv": int(v.get("lv", old.get("lv", 1))),
			"hero": str(v.get("hero", old.get("hero", ""))).left(24), "look": v.get("look", old.get("look"))}
	if info["hero"] == "":
		# 服务端给的是武器名，换成招式表 id；他自己状态里带的更及时，会盖过来
		var look: Variant = info["look"]
		info["hero"] = str(old["hero"]) if str(old.get("hero", "")) != "" else "canghong" if look is Dictionary and str(look.get("weapon", "")) == "sword" else "yujian"
	if bool(v.get("away", false)):
		info["away"] = true
	players[id] = info
	var t: Variant = v.get("truce", 0)
	if t is bool and t:
		_truce[id] = -1
	elif (t is float or t is int) and t > 0:
		_truce[id] = -1 if t == 1 else Time.get_ticks_msec() + int(minf(float(t), 60.0) * 1000.0)
	else:
		_truce.erase(id)
	if id == my_id:
		my_name = info["name"]
	elif is_instance_valid(remotes.get(id)):
		(remotes[id] as Remote).set_info(info, false)
	return true


func _forget(id: int) -> void:
	if id == my_id:
		return
	players.erase(id)
	_truce.erase(id)
	_awake_bits.erase(id)
	_bad.erase(id)
	_sums.erase(id)
	crowd.forget(id)
	_drop_remote(id)


func _cast_in(d: Dictionary) -> void:
	var names: Variant = d.get("p")
	if names is Array:
		for v: Variant in names:
			if v is Array and v.size() == 2 and (v[0] is float or v[0] is int) and v[1] is String:
				_poses[int(v[0])] = v[1]
	var list: Variant = d.get("m")
	if not (list is Array):
		return
	for v: Variant in list:
		if v is Array and v.size() >= 3 and (v[0] is float or v[0] is int) and v[1] is String:
			_one_cast(int(v[0]), v[1], v[2], v[3] if v.size() > 3 else null, int(v[4]) if v.size() > 4 and v[4] != null else 0)
		else:
			room_stat["bad"] += 1


func _one_cast(from: int, method: String, b64: Variant, dmg: Variant, h: int) -> void:
	room_stat["rx_cast"] += 1
	if from == 1 and method == "_warp":
		_warp(b64)
		return
	var dealt := 0.0
	# 载入中、断线重进、不认识的人、刷坏包的人：不进画面代码。带编号的伤害照样回执，免得服务端干等
	if live and raid != null and is_instance_valid(raid) and player != null and from != my_id and (players.has(from) or from == 1) and not _muted(from) \
			and not (map_id == "lobby" and get_tree().paused):      # 大厅开着整页界面会暂停，特效收不掉，越堆越多
		var raw: Variant = Wire.decode(b64)
		var args: Variant = Wire.check(method, raw) if raw is Array else null
		if args == null:
			_note_bad(from)
		else:
			dealt = _run(from, method, args, dmg)
	if h > 0:
		_acks.append([h, snappedf(dealt, 0.01)])
		room_stat["acks"] += 1


func _run(from: int, method: String, args: Array, dmg: Variant) -> float:
	match method:
		"_hit":
			if not (dmg is float or dmg is int) or no_pvp(from):
				return 0.0
			args[0] = clampf(float(dmg), 0.0, 1000.0)
			crowd.hold(from)
		"_sum_hit":
			if not (dmg is float or dmg is int) or no_pvp(from):
				return 0.0
			args[1] = clampf(float(dmg), 0.0, 1000.0)
		"_hero_fx":
			if args.size() > 4:
				args[1] = _onto(from, args[1], args[4])
				args.resize(4)
			else:
				args[1] = _near(args[1])
			# 野外图由 pk_level.gd 排队；大厅没有，这里按额度放。roll < -500 是持续招式的收尾，不能丢
			if map_id == "lobby" and float(args[3]) > -500.0:
				var cost := 2.0 if Vfx.lite else 1.0
				if _fx_room < cost or (args[1] as Vector3).distance_to(player.global_position) > (90.0 if Vfx.lite else 200.0):
					return 0.0
				_fx_room -= cost
		"_proj":
			var at := _near(args[1])
			var shift: Vector3 = at - args[1]
			args[3] += shift
			args[1] = _onto(from, at, args[5]) if args.size() > 5 else at
			args.resize(5)
			if not _room_for_fx(at):
				return 0.0
		"_fx":
			args[1] = _near(args[1])
			# 觉醒那一下要给木偶描边，不能省
			if FX_KINDS[clampi(args[0], 0, FX_KINDS.size() - 1)] != "air_awaken" and not _room_for_fx(args[1]):
				return 0.0
		"_pvp":
			args[2] = _near(args[2])
		"_sum_state":
			if not _sum_ok(from, args[0]):
				return 0.0
			args[0][1] = _near(args[0][1])
		"_ext", "_ext_u":
			if not BOSS_TAGS.has(args[0]):
				return 0.0
			ext_msg.emit(from, args[0], args[1])
			return 0.0
		"_announce":
			if str(args[0]).begins_with("§") and args[0] != "§x":
				return 0.0
	var hp := player.melee.hp
	_api.sender = from
	callv(method, args)
	if _api != null:
		_api.sender = 0
	var lost := maxf(hp - player.melee.hp, 0.0)
	if lost > 0.0:
		_state_at = 0.0
	return lost if method == "_hit" else 0.0


## 从他身上发出去的画面，跟着他的木偶挪一点（木偶是推算位置，和他报的差一截）
func _onto(from: int, pos: Vector3, caster: Vector3) -> Vector3:
	pos = _near(pos)
	var r: Variant = remotes.get(from)
	if not is_instance_valid(r) or not (r as Remote).visible:
		return pos
	caster = _near(caster)
	var shift: Vector3 = (r as Remote).center() - caster
	return pos + shift if pos.distance_to(caster) < 12.0 and shift.length() < 12.0 else pos


## 近处的命中和飞剑永远画；远处的按额度画，再远不画。HeroFx 那些大招另有 pk_level 的闸
func _room_for_fx(pos: Vector3) -> bool:
	var d := pos.distance_to(player.global_position)
	if d < (28.0 if Vfx.lite else 60.0):
		return true
	if d > (90.0 if Vfx.lite else 200.0) or _fx_room < 1.0:
		return false
	_fx_room -= 1.0
	return true


## 一个人同时最多三条飞龙，免得有人拿编号刷木偶
func _sum_ok(from: int, st: Array) -> bool:
	var now := Time.get_ticks_msec()
	var mine: Dictionary = _sums.get(from, {})
	for k: int in mine.keys():
		if now - int(mine[k]) > 8000:
			mine.erase(k)
	if not mine.has(st[0]) and mine.size() >= 3:
		return false
	mine[st[0]] = now
	_sums[from] = mine
	return true


func _muted(from: int) -> bool:
	var b: Array = _bad.get(from, [])
	if b.is_empty():
		return false
	if Time.get_ticks_msec() - int(b[1]) > BAD_MS:
		_bad.erase(from)
		return false
	return int(b[0]) >= BAD_MAX


func _note_bad(from: int) -> void:
	room_stat["bad"] += 1
	if not _bad.has(from):
		_bad[from] = [0, Time.get_ticks_msec()]
	_bad[from][0] += 1


## 服务端把我退回上一个合法位置
func _warp(raw: Variant) -> void:
	var v: Variant = Wire.decode(raw)
	if v is Array and v.size() == 1:
		v = v[0]
	var pos := Vector3.INF
	if v is Vector3:
		pos = v
	elif v is Array and v.size() >= 3 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int) and (v[2] is float or v[2] is int):
		pos = Vector3(v[0], v[1], v[2])
	if player == null or not live or not pos.is_finite() or pos.length() > Wire.POS_MAX:
		return
	player.global_position = _near(pos)
	player.velocity = Vector3.ZERO
	_state_at = 0.0


func _hp_in(d: Dictionary) -> void:
	var raw: Variant = d.get("hp")
	if not (raw is float or raw is int) or not is_finite(raw) or player == null or not is_instance_valid(player) or player.dead or not active:
		return
	var hp := clampf(float(raw), 0.0, 1.0)
	_state_at = 0.0
	if hp > 0.0:
		player.melee.hp = hp * player.melee.HP_MAX
		force_hp.emit(d)
		return
	var by := int(d.get("by", 0)) if d.get("by") is float or d.get("by") is int else 0
	if by >= PEER and raid != null and is_instance_valid(raid) and raid.get("_killer") != null:
		raid.set("_killer", by)
		raid.set("_killer_t", raid.get("run_t"))
	force_hp.emit(d)
	if not player.dead:
		player.die_now()
