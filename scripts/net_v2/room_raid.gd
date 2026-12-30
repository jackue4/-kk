extends "res://scripts/raid_manager.gd"
## NET-01 联机的搜打撤管理器：怪、营地、守卫、对手、巢穴、搜点、撤离阵、界面全照单机在本机跑，只有「算不算数」换成服务端说了算——
## · 打死的怪、搜完的点、倒下：排队申报（loot_claims.gd → net.claim），回答（net 的 loot 信号）到了再照单机的样子炸一地；
## · 地上有什么、背包 / 装备 / 储物戒、撤离阵、结算：听 game:raid / game:raid-state（main 收到后调 room_packet）；
## · 修为以服务端记的为准，光点和飘字照单机当场飞；
## · 捡、穿、放、丢都是请求，下一份背包回来才变。
## raid_kit/rk_glue.gd 在联机时建它代替 raid_manager.gd。故意不写 class_name。

const RoomMode := preload("res://scripts/net_v2/room_mode.gd")
const RoomCamps := preload("res://scripts/net_v2/room_camps.gd")
const Claims := preload("res://scripts/net_v2/loot_claims.gd")
const RaidBag := preload("res://scripts/net_v2/raid_bag.gd")
const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const ResultView := preload("res://scripts/net_v2/raid_result_view.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")
const Quests := preload("res://scripts/dailyquest/dq_data.gd")

const PICK_RATE := 8.0            # 房间一秒收 8 个拾取
const PICK_WAIT := 900            # 请求发出去多久没结果就再问一次（毫秒）
const PICK_TRIES := 3
const LATE_MS := 500              # 地面清单比申报的回答先到：等它一会儿，好从怪身上炸出来
const SWEEP_MS := 4000            # 重连后服务端没再列出来的掉落，过这么久收掉
const GATE_SNAP := 12.0           # 服务端给的阵和图上的阵差这么多米以内算同一座
const DEATH_WAIT := 6.0           # 倒下 3 秒后房间还没放人，最多再等这么久

var _claims := Claims.new()
var _rid := 0
var _state_tick := -1
var _raid_tick := -1
var _fresh := true                # 这一轮的第一份地面清单：都是早就在地上的，不演爆开
var _sweep_at := 0
var _clock0 := 0.0
var _clock_ms := 0

var _rows := {}                   # 掉落编号 → {pos, nodes, hold, asked, sent, tries, rid}
var _asked := {}                  # 正在请求的编号
var _picks: Array = []            # 等着发出去的编号
var _late: Array = []             # [到期毫秒, 编号, 数据, 位置, 还有几毫秒能捡, 怎么落, 从哪落]
var _tokens := PICK_RATE

var _rev := 0
var _ring_cap := 0
var _copies: Array = []
var _op_note: Array = []          # 背包操作成了要说的话 [那时的修订号, 字, 颜色]

var _xp_loot := 0.0
var _xp_feed := 0.0
var _xp_got := 0.0

var _gates_seen := false
var _srv_k := 0.0                 # 服务端的撤离读条
var _srv_k_at := -1.0
var _in_t := 0.0                  # 在阵里站了多久
var _ex_at := Vector3.INF         # 上次把阵逐个量一遍时我在哪
var _ex_free := 0.0               # 从那儿起走不出这么多米，就碰不到任何一座阵（0 = 要重量）
var _ex_n := 0

var _reg_at := Vector3.INF        # 上次查段位圈时我在哪
var _reg_n := 0

var _life := 0                    # 服务端每放我一条命加一
var _srv_dead := false
var _srv_led := false             # 这次倒下是服务端判的，不用再申报


func _enter_tree() -> void:
	RoomMode.enter(self)


func _exit_tree() -> void:
	super()
	RoomMode.leave(self)
	Truce.room_set(0.0)


func _ready() -> void:
	var ms := Profile.remote_now_ms()
	_clock0 = (float(ms) * 0.001 if ms > 0 else Time.get_unix_time_from_system()) - WorldClock.EPOCH
	_clock_ms = Time.get_ticks_msec()
	_claims.send = _send_claims
	for row: Array in [["loot", _on_loot], ["force_hp", _on_force_hp]]:
		if net.has_signal(row[0]) and not net.is_connected(row[0], row[1]):
			net.connect(row[0], row[1])
	super()
	# 第一份背包到之前先按账号里穿的算，不然头几下是空手的伤害
	gear = Profile.gear()
	ring = Profile.ring()
	_recalc_fx()
	_feed_t = INF      # 喂给对手的怪没有编号，领不到东西，联机不刷


func _process(dt: float) -> void:
	_claims.tick()
	_tick_rows(dt)
	super(dt)


# ---------- 房间来的包 ----------

## main 收到本轮的 game:raid / game:raid-state 时调
func room_packet(kind: String, header: Dictionary) -> void:
	match kind:
		"game:raid":
			raid_view(header)
		"game:raid-state":
			raid_state(header)


func _note_round(d: Dictionary) -> bool:
	var rid := int(d.get("recoveryId", 0))
	if rid <= 0 or rid < _rid:
		return false
	if rid > _rid:
		_rid = rid
		_state_tick = -1
		_raid_tick = -1
		_fresh = true
		_sweep_at = 0
		_claims.resend()
		for id: String in _asked:
			_rows[id]["sent"] = 0
			if not _picks.has(id):
				_picks.append(id)
	return true


## 同一间房里回大厅又进来：巢穴还没到重生、搜点守卫刚打过的，照服务端的冷却藏起来，免得打了没东西
func _still_cooling(d: Dictionary) -> void:
	for row: Variant in _list(d, "lairs"):
		if not (row is Array) or row.size() < 2 or float(row[1]) <= 0.0:
			continue
		for b: Dictionary in _bosses:
			if int(b["lid"]) == int(row[0]) and not _xb_alive(b):
				b["state"] = 2
				b["back"] = world_t() + float(row[1])
	for pid: Variant in _list(d, "guards"):
		var i := int(str(pid).get_slice(".", 1))
		if i >= 0 and i < search.sites.size():
			search.sites[i]["guard"] = true
			search.sites[i]["alarm"] = true


## 我这一局的状态：编号、撤离读条、亮着的阵、修为、结果
func raid_state(d: Dictionary) -> void:
	if not _note_round(d) or int(d.get("tick", 0)) <= _state_tick:
		return
	_state_tick = int(d["tick"])
	var was: Variant = _claims.raid
	if d.get("raid") != null:
		_open_raid(d["raid"], int(d.get("ack", 0)), was)
	for row: Variant in _list(d, "busy"):
		if row is Array and row.size() >= 3:
			camps.room_dead(int(row[0]), int(row[1]), float(row[2]))
	_still_cooling(d)
	if d.get("truce") != null:
		Truce.room_set(float(d["truce"]))      # 野外图平时由名单给（room_net.gd），这里没带就别清掉
	Quests.note_live(d.get("quest"))
	if not running:
		return
	var res := str(d.get("result", "")) if d.get("result") != null else ""
	if res == "out":
		_leave(d["summary"] if d.get("summary") is Dictionary else {})
		return
	if res == "dead":
		if not _srv_dead:
			_srv_dead = true
			_srv_kill()
		return
	if _srv_dead:
		_srv_dead = false
		_life += 1
	if d.get("feed") is Dictionary:
		var f: Dictionary = d["feed"]
		_xp_feed += maxf(float(f.get("insight", 0.0)), 0.0)
		_credit(int(f.get("level", 0)))
	_srv_k = float(d["exit"]) if d.get("exit") != null else 0.0
	_srv_k_at = run_t if d.get("exit") != null else -1.0
	if d.get("poor") == true and _full_t <= 0.0:
		_full_t = 3.0
		hud.toast("还差 %d 信用点" % maxi(paid_cost() - Profile.lingshi(), 1), Color(1.0, 0.5, 0.4))
	var rv := float(d.get("reveal", 0.0)) if d.get("reveal") != null else 0.0
	if rv > 0.0:
		if reveal_t <= 0.0:
			hud.toast("寻宝符燃起：方圆 400 米的搜点都标在小地图上", Color(1.0, 0.9, 0.5))
			Vfx.breakthrough(player.global_position, Color(1.0, 0.85, 0.4), 0.5)
		reveal_t = rv
	for a: Variant in _list(d, "alarms"):
		if a is Array and a.size() >= 3:
			ping(Vector3(float(a[0]), float(a[1]), float(a[2])), 0)
	if d.get("gates") is Array:
		_room_gates(d["gates"])


## 换了一局：修为重新对账，修为只往上接（账号那份可能还没到）
func _open_raid(id: Variant, ack: int, was: Variant) -> void:
	_claims.open(id, ack)
	if was != null and str(was) == str(id):
		return
	if was != null and not _srv_dead:
		_life += 1
	_xp_loot = 0.0
	_xp_feed = 0.0
	_xp_got = 0.0
	_sync_cult()


static func _list(d: Dictionary, key: String) -> Array:
	return d[key] if d.get(key) is Array else []


static func _vec(v: Variant, or_else: Vector3) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2])) if v is Array and v.size() >= 3 else or_else


## 地上的掉落、搜点冷却、背包整份
func raid_view(d: Dictionary) -> void:
	if not _note_round(d) or int(d.get("tick", 0)) <= _raid_tick:
		return
	_raid_tick = int(d["tick"])
	if d.get("pack") is Dictionary:
		_take_pack(d["pack"])
	for key: Variant in _list(d, "remove"):
		if str(key).begins_with("drop:"):
			_row_gone(str(key).substr(5), true)
	var fresh := _fresh
	if fresh:
		_sweep_at = Time.get_ticks_msec() + SWEEP_MS
	_fresh = false
	var news: Array = []
	for v: Variant in _list(d, "add") + _list(d, "update"):
		if not v is Dictionary or not (v as Dictionary).get("data") is Dictionary:
			continue
		var data: Dictionary = v["data"]
		var key := str(v.get("key", ""))
		if key.begins_with("site:"):
			_site_row(data)
		elif key.begins_with("drop:"):
			var id := key.substr(5)
			if _rows.has(id):
				_rows[id]["rid"] = _rid
				_release(_rows[id])      # 清单里只有写进档的：commit 那条丢了也能捡
				continue
			if not fresh and _late.any(func(e: Array) -> bool: return e[1] == id):
				continue      # 已经排着队等落地，别再炸一次
			var pos := Vector3(float(v.get("x", 0.0)), float(v.get("y", 0.0)), float(v.get("z", 0.0)))
			var left := maxf(float(data.get("readyAt", 0.0)) - float(_raid_tick) * 50.0, 0.0)
			if fresh:
				_put(id, data, pos, left, "land", pos)
			else:
				news.append([Time.get_ticks_msec() + (LATE_MS if _claims.size() > 0 else 0), id, data, pos, left, "hop", pos])
	# 一口气来好几件还没落稳的 = 首领遗藏：从当中炸开，不要各自原地弹
	if news.size() >= 4 and float(news[0][4]) > 0.0:
		var mid := Vector3.ZERO
		for e: Array in news:
			mid += e[3] / float(news.size())
		if news.all(func(e: Array) -> bool: return (e[3] as Vector3).distance_to(mid) < 30.0):
			for e: Array in news:
				e[5] = "burst"
				e[6] = mid + Vector3.UP * 1.3
			_spill_fx(mid, mid + Vector3.UP * 2.2, 3)
	_late.append_array(news)


# ---------- 申报 ----------

func _send_claims(msg: Dictionary) -> bool:
	return net != null and is_instance_valid(net) and net.has_method("claim") and bool(net.call("claim", msg))


func _tp() -> Object:
	var t: Variant = net.get("transport") if net != null and is_instance_valid(net) else null
	return t if t is Object and is_instance_valid(t) else null


static func _at(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _site_id(i: int) -> String:
	return "site.%03d" % i


## 离 p 最近的搜点（守卫记的是它守的那个点的位置）
func _site_near(p: Vector3) -> int:
	var best := -1
	var bd := 3.0
	for s: Dictionary in search.sites:
		var q: Vector3 = s["pos"]
		var dd := q.distance_to(p)
		if dd < bd:
			bd = dd
			best = int(s["id"])
	return best


## 变身中（或刚退出那一小段）打死的：传承熟练和变身任务看它，口径同 fruit_layer.gain_exp
func _morphed(ev: Dictionary) -> Dictionary:
	var fr: Node = player.fruit
	if fr != null and str(fr.get("cur_id")) != "" and (bool(fr.get("active")) or float(fr.get("weak_t")) > 0.0):
		ev["m"] = 1
	return ev


## 对手打死的不报：服务端按我打死的记修为和任务，报了就是白拿
func _kill_taken(m: Node3D, pos: Vector3) -> bool:
	if not running or bool(m.slain_by_rival):
		return true
	var ev := {}
	var cd := int(m.get_meta("camp", -1))
	if cd >= 0:
		ev = {"t": "mob", "c": cd / 8, "s": cd % 8}
	elif m.has_meta("guard"):
		var si := _site_near(m.get_meta("site_pos", m.home) as Vector3)
		if si < 0:
			return true
		ev = {"t": "guard", "site": _site_id(si), "i": int(m.get_meta("guard"))}
		if m.elite:
			ev["e"] = 1
	else:
		return true
	ev["p"] = _at(pos)
	_claims.file(_morphed(ev), {"at": pos, "burst": bool(m.elite), "best": 0})
	return true


func _xb_award(b: Dictionary, pos: Vector3) -> int:
	b["my_hit_t"] = -1.0e9
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
	_claims.file(_morphed({"t": "lair", "lid": int(b["lid"]), "p": _at(pos)}), {"at": pos, "burst": true, "lair": str(b["name"])})
	var field := bool(b.get("field", false))
	var mins := int(ceilf(float(b["respawn"]) / 60.0))
	hud.banner("击败 %s" % str(b["name"]), ("掉落已现　约 %d 分钟后再次出没" if field else "遗藏已现，速取　约 %d 分钟后会有新的镇守") % mins,
			Color(1.0, 0.72, 0.3) if field else Color(1.0, 0.85, 0.4))
	return 0


func _on_rival_died(f: Node3D) -> void:
	if not running:
		return
	var ri: int = f.get_meta("region")
	kills += 1
	_sym_kill()
	add_insight(f.lv, 5.0, f.center(), 2, ri, true)
	var pos := f.global_position
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
	_claims.file(_morphed({"t": "rival", "p": _at(pos)}), {"at": pos, "burst": true})
	hud.kill_note(str(f.display_name), 3, "掉落储物袋")


## 搜完一处：东西由服务端掷，本机掷的那份不要
func site_loot(_items: Array, pos: Vector3, from: String, _kind: String) -> void:
	var i := int(search.active.get("id", -1))
	if i < 0:
		i = _site_near(pos)
	if i >= 0:
		_claims.file({"t": "site", "id": _site_id(i)}, {"at": pos, "burst": true, "name": from, "site": i})


## 申报的结果。掉落照单机的样子从怪身上 / 搜点上炸出来
func _on_loot(d: Dictionary) -> void:
	for pair: Array in _claims.answer(d):
		var row: Dictionary = pair[0]
		var ctx: Dictionary = pair[1]
		if row.has("commit"):
			_settle_hold(int(row["commit"]), true)
			continue
		if row.has("void"):
			_settle_hold(int(row["void"]), false)
			_reopen(ctx)
			continue
		if row.has("no"):
			if str(row["no"]) != "cooldown":
				_reopen(ctx)
			_lair_refused(str(row["no"]), ctx)
			continue
		if row.get("xp") != null:
			_xp_loot += maxf(float(row["xp"]), 0.0)
			_credit()
		if running and not _dying:
			_burst(_list(row, "drops"), ctx, int(row.get("q", 0)))


## 打死了巢穴首领、房间没认：说一声为什么地上没东西
func _lair_refused(why: String, ctx: Dictionary) -> void:
	if not ctx.has("lair") or not running or _dying or hud == null:
		return
	var text: String = {"cooldown": "还在冷却，这次没有掉落", "budget": "战斗时间太短，没有掉落", "range": "离得太远，没有掉落"}.get(why, "这次没有掉落")
	hud.note("[b]%s[/b]：%s" % [str(ctx["lair"]), text], "skull", Color(1.0, 0.7, 0.4))


## 没搜成（离得远了、没写进档）：搜点恢复成没搜过的样子
func _reopen(ctx: Dictionary) -> void:
	var i := int(ctx.get("site", -1))
	if i < 0 or i >= search.sites.size() or not running:
		return
	var s: Dictionary = search.sites[i]
	if bool(s["done"]):
		search._refresh_site(s)
		s["guard"] = true      # 守卫刚打过，别再窜一拨
		hud.toast("没能带走，再搜一次", Color(1.0, 0.7, 0.4))


func _burst(drops: Array, ctx: Dictionary, q: int) -> void:
	var at: Vector3 = ctx.get("at", Vector3.INF)
	var burst := bool(ctx.get("burst", true))
	var n := 0
	var best := 0
	for v: Variant in drops:
		if not v is Dictionary:
			continue
		var id := str(v.get("id", ""))
		var hold := q if bool(v.get("hold", 0)) else 0
		var pos := _vec(v.get("pos"), at if at.is_finite() else player.global_position)
		if not at.is_finite():
			at = pos
		if _rows.has(id):
			_rows[id]["hold"] = hold
			continue
		# 头一次见的掉落要现读图标，一份几十毫秒。只有第一份当场放，后面的排队，一帧一份
		if n > 0 and hold == 0:
			_late.append([0, id, v, pos, float(v.get("readyIn", 0.0)), "burst" if burst else "hop", at])
			for it: Dictionary in _items_of(v):
				n += 1
				best = maxi(best, int(it.get("tier", 0)))
			continue
		var row := _put(id, v, pos, float(v.get("readyIn", 0.0)), "burst" if burst else "hop", at, hold)
		for pk: Node3D in row["nodes"]:
			n += 1
			best = maxi(best, int(pk.tier()))
	if n == 0:
		return
	n_spilled += n
	if burst:
		_spill_fx(at, at + Vector3.UP * 0.9, best)
	if ctx.has("name"):
		hud.note("[b]%s[/b]：散落 [color=#ffd23c][b]%d[/b][/color] 件" % [str(ctx["name"]), n], "chest", Data.TIER_COLORS[best].lightened(0.25))
		if best >= 4:
			Sfx.play("loot_legend", -9.0)


## 搜点的东西写进档了才能捡；没写进去就收回
func _settle_hold(q: int, ok: bool) -> void:
	for id: String in _rows.keys():
		var row: Dictionary = _rows[id]
		if int(row["hold"]) != q:
			continue
		if not ok:
			_row_gone(id, false)
			continue
		_release(row)


func _release(row: Dictionary) -> void:
	if int(row["hold"]) <= 0:
		return
	row["hold"] = 0
	for pk: Node3D in _alive_nodes(row):
		pk.set_meta("claiming", false)


# ---------- 地上的东西 ----------

## 一份里装的东西，换成本机的物品
func _items_of(d: Dictionary) -> Array:
	var items: Array = []
	for raw: Variant in _list(d, "items"):
		if raw is Dictionary:
			var it := RaidBag.loot_item(raw)
			if not it.is_empty():
				items.append(it)
	for ex: Variant in _list(d, "extras"):
		if ex is Dictionary and ex.get("kind") == "copy":
			items.append(InhDefs.copy_item(str(ex.get("id", ""))))
		elif ex is Dictionary and ex.get("kind") == "fajue" and ex.get("drop") is Dictionary:
			items.append(FjWorld.item_of(ex["drop"]))
	if d.get("fajue") is Dictionary:
		items.append(FjWorld.item_of(d["fajue"]))
	return items


## 服务端的一份掉落 → 地上的东西。style：land 早就在地上 / hop 弹一小段 / burst 从 from 炸出来
func _put(id: String, d: Dictionary, pos: Vector3, ready_ms: float, style: String, from: Vector3, hold := 0) -> Dictionary:
	var items := _items_of(d)
	var row := {"pos": pos, "nodes": [], "hold": hold, "asked": 0, "sent": 0, "tries": 0, "rid": _rid}
	_rows[id] = row
	var n := items.size()
	for i in n:
		var pk := Pickup.new()
		pk.item = items[i]
		pk.grace = 999.0
		add_child(pk)
		pk.set_meta("did", id)
		pk.set_meta("claiming", hold > 0)
		_pickups.append(pk)
		(row["nodes"] as Array).append(pk)
		# 一份里有几件的（倒下留的那堆）摊开一点，都还在够得着的范围里
		var a := TAU * float(i) / float(maxi(n, 1))
		var to := pos + (Vector3(sin(a), 0.0, cos(a)) * minf(0.35 + 0.12 * float(n), 1.4) if n > 1 else Vector3.ZERO)
		to.y = _floor(to.x, to.z, pos.y + 0.5)
		if to.y < pos.y - 2.5:
			to.y = pos.y      # 本机这块地正塌着（首领打塌的桥面还没拼回来）：照服务端的高度放，不然掉到桥下，够得着也捡不起来
		if style == "land":
			pk.global_position = to
			pk.grace = ready_ms * 0.001
			continue
		var big := style == "burst"
		var dur := _rng.randf_range(0.95, 1.15) if big else _rng.randf_range(0.7, 0.85)
		var out := Vector3(to.x - from.x, 0.0, to.z - from.z)
		pk.land_grace = maxf(ready_ms * 0.001 - dur, 0.2)
		pk.launch_to(from + (Vector3.UP * 0.9 + out.limit_length(0.3) if big else Vector3.UP), to, dur,
				_rng.randf_range(2.4, 3.4) if big else _rng.randf_range(1.4, 2.2))
	return row


func _alive_nodes(row: Dictionary) -> Array:
	return (row["nodes"] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n))


## 服务端把它从地上收走了。正请求着的 = 归我了，化成光圈飞进身体；不然就是过期
func _row_gone(id: String, taken: bool) -> void:
	for i in range(_late.size() - 1, -1, -1):
		if _late[i][1] == id:
			_late.remove_at(i)
	if not _rows.has(id):
		return
	var row: Dictionary = _rows[id]
	_rows.erase(id)
	_asked.erase(id)
	_picks.erase(id)
	var mine := taken and int(row["asked"]) > 0 and running and not _dying
	for pk: Node3D in _alive_nodes(row):
		if mine:
			if FjWorld.is_fj(pk.item):
				FjStore.bag_add(FjWorld.fj_of(pk.item))
			_orb_out(pk)
		else:
			_pickups.erase(pk)
			near_loot.erase(pk)
			pk.queue_free()


func _clear_rows() -> void:
	for id: String in _rows.keys():
		_row_gone(id, false)
	_late.clear()


func _on_orb(it: Dictionary) -> void:
	super(it)
	if hud != null and str(it.get("kind", "")) == InhDefs.KIND_COPY:
		Sfx.play("ui_unlock", -6.0)
		hud.note("传承到手，撤离后归你；倒下就没了", "star")


func _shared(pk: Node3D) -> bool:
	return pk.has_meta("did")


func _reg_drop(_pk: Node3D, _nid: String) -> void:
	pass


## 点了拾取卡（或功法、传承走近了）：问房间要，地上那件等它点头再收
func _claim(pk: Node3D) -> void:
	var id := str(pk.get_meta("did", ""))
	if not _rows.has(id) or _dying:
		return
	var row: Dictionary = _rows[id]
	if int(row["hold"]) > 0 or int(row["asked"]) > 0:
		return
	if not bool(pk.is_inh()) and not _fits(pk.item) and _swap_out(pk.item) < 0:
		if _full_t <= 0.0:
			_full_t = 1.0
			hud.toast("背包已满（打开背包丢弃、使用，或放进储物戒）", Color(1.0, 0.5, 0.4))
		return
	row["asked"] = Time.get_ticks_msec()
	row["tries"] = 0
	_asked[id] = true
	for n: Node3D in _alive_nodes(row):
		n.set_meta("claiming", true)
		near_loot.erase(n)
	_picks.append(id)


func _tick_rows(dt: float) -> void:
	var now := Time.get_ticks_msec()
	_tokens = minf(_tokens + dt / maxf(Engine.time_scale, 0.01) * PICK_RATE, PICK_RATE)
	while not _picks.is_empty() and _tokens >= 1.0:
		var id: String = _picks[0]
		var tp := _tp()
		if tp == null or not bool(tp.call("pick", _rid, id)):
			break      # 正断着：留着，接上再问
		_picks.pop_front()
		_tokens -= 1.0
		_rows[id]["sent"] = now
		_rows[id]["tries"] = int(_rows[id]["tries"]) + 1
	for id: String in _asked.keys():
		var row: Dictionary = _rows[id]
		if int(row["sent"]) <= 0:
			if now - int(row["asked"]) > SWEEP_MS:
				_unask(id)
		elif now - int(row["sent"]) > PICK_WAIT:
			if int(row["tries"]) < PICK_TRIES:
				row["sent"] = 0
				row["asked"] = now
				_picks.append(id)
			else:
				_unask(id)
	for i in range(_late.size() - 1, -1, -1):
		if now < int(_late[i][0]):
			continue
		var e: Array = _late[i]
		_late.remove_at(i)
		if not _rows.has(e[1]):
			_put(e[1], e[2], e[3], e[4], e[5], e[6])
			break      # 一帧一份：首领一次二十几件，同一帧全建出来会停大半秒
	if _sweep_at > 0 and now > _sweep_at:
		_sweep_at = 0
		for id: String in _rows.keys():
			if int(_rows[id]["rid"]) != _rid and int(_rows[id]["hold"]) == 0:
				_row_gone(id, false)


## 没拿到：卡片重新露出来，自动吸的那几类歇一会儿再试
func _unask(id: String) -> void:
	_asked.erase(id)
	_picks.erase(id)
	var row: Dictionary = _rows[id]
	row["asked"] = 0
	row["sent"] = 0
	for pk: Node3D in _alive_nodes(row):
		pk.set_meta("claiming", false)
		if bool(pk.is_inh()):
			pk.grace = 1.5


## 本机掷出来的东西一律不落地（首领遗藏由服务端发）。预热摆的样子货照摆
func spill(_from: Vector3, _items: Array, _center := Vector3.INF) -> void:
	pass


func _drop_item(pos: Vector3, it: Dictionary, grace: float, nid := "") -> void:
	if grace >= 100.0:
		super(pos, it, grace, nid)


func _drop_chest(pos: Vector3, items: Array, title: String, nid := "", burst := true) -> void:
	if not burst:
		super(pos, items, title, nid, burst)


## 世界首领倒下（rk_glue.boss_loot）：遗藏由服务端发，这里只报一声
func room_boss_down(boss: String) -> void:
	hud.banner("%s的遗藏" % boss, "宝物散落一地 · 撤离才能带走", Color(1.0, 0.84, 0.36))


# ---------- 搜点 ----------

## 服务端记着这一处什么时候能再搜（unix 毫秒）
func _site_row(data: Dictionary) -> void:
	var pid := str(data.get("pointId", ""))
	var i := int(pid.get_slice(".", 1)) if pid.begins_with("site.") else -1
	if i < 0 or i >= search.sites.size() or _claims.waiting("site", "id", pid):
		return
	var s: Dictionary = search.sites[i]
	var left := float(data.get("readyAt", 0.0)) * 0.001 - WorldClock.EPOCH - world_t() if data.get("readyAt") != null else 0.0
	if left > 0.0:
		s["srv"] = true
		s["done_t"] = search.clock + left - float(Search.REFRESH.get(str(s["kind"]), 480.0))
		if not bool(s["done"]):
			s["done"] = true
			s["prog"] = 0.0
			if is_same(search.active, s):
				search.active = {}
			search._dress_done(s)
	elif bool(s["done"]) and bool(s.get("srv", false)):
		s["srv"] = false
		search._refresh_site(s)


# ---------- 背包 ----------

func _take_pack(p: Dictionary) -> void:
	var proxy := Proxy.new()
	for key: String in ["bag", "gear", "ring"]:
		if not proxy._inventory("gear" if key == "gear" else "stash", p.get(key)):
			push_warning("[raid] 背包这一份对不上：%s" % key)
			return
	var first := _rev <= 0
	_rev = int(p.get("rev", 0))
	_ring_cap = int(p.get("ringCap", _ring_cap))
	var worn := str(gear)
	bag = p["bag"]
	ring = p["ring"]
	gear = p["gear"]
	if p.get("copies") is Array:
		_copies = p["copies"]
	if str(gear) != worn:
		_recalc_fx(not first)
	stash_total = Profile.lingshi()
	if not _op_note.is_empty() and _rev > int(_op_note[0]):
		if hud != null and str(_op_note[1]) != "":
			hud.toast(str(_op_note[1]), _op_note[2])
		_op_note = []


func _bag_op(act: String, i: int, note := "", col := Color.WHITE) -> void:
	var tp := _tp()
	if _rev <= 0 or _dying or tp == null or not bool(tp.call("bag", _rid, act, i, _rev)):
		return
	_op_note = [_rev, note, col]


func ring_free() -> int:
	return (_ring_cap if _ring_cap > 0 else Profile.ring_cap()) - Items.slots_used(ring)


func use_item(i: int, act := "") -> void:
	if i < 0 or i >= bag.size() or not running:
		return
	var it: Dictionary = bag[i]
	var kind := str(it["kind"])
	if act == "":
		act = "use" if kind == "tool" else "drop"
	match act:
		"use":
			if kind != "tool":
				return
			if str(it.get("use", "")) == "rune":
				if not bool(geo.on_land(player.global_position.x, player.global_position.z)):
					hud.toast("禁制边缘起不了阵", Color(1.0, 0.6, 0.4))
					return
				for e: Dictionary in _extracts:
					if str(e.get("kind", "")) == "rune":
						hud.toast("已经起了一座破界符阵", Color(1.0, 0.6, 0.4))
						return
			_bag_op("use", i)
		"equip":
			if kind != "gear":
				return
			if Gear.unid(it):
				hud.toast("未鉴定的装备穿不了：带出去鉴定", Color(1.0, 0.6, 0.4))
				return
			if lv < Gear.ilv(it):
				hud.toast("等级不够（要 Lv.%d）" % Gear.ilv(it), Color(1.0, 0.6, 0.4))
				return
			_bag_op("equip", i, "穿上 %s：%s" % [it["name"], Gear.badge(it)], Data.TIER_COLORS[int(it["tier"])])
			Sfx.play("ui_equip", -6.0)
		"ring":
			if Items.size_of(it) > ring_free():
				hud.toast("储物戒放不下（%d 格，可以在商店扩）" % (ring_free() + Items.slots_used(ring)), Color(1.0, 0.6, 0.4))
				return
			_bag_op("protect", i, "%s 收进储物戒：陨落也不会丢" % it["name"], Color(0.55, 0.95, 0.8))
		"drop":
			_bag_op("drop", i, "丢下 %s" % it["name"], Color(0.8, 0.8, 0.85))


func unequip(i: int) -> void:
	if i < 0 or i >= gear.size() or not running:
		return
	if not _fits(gear[i]):
		hud.toast("背包满了，取不下来", Color(1.0, 0.6, 0.4))
		return
	_bag_op("unequip", i)


func from_ring(i: int) -> void:
	if i < 0 or i >= ring.size() or not running:
		return
	if not _fits(ring[i]):
		hud.toast("背包满了", Color(1.0, 0.6, 0.4))
		return
	_bag_op("take", i)


func sort_bag() -> void:
	_bag_op("sort", 0)


# ---------- 修为 ----------

## 局内升到的级只往上走：服务端记的先到这里，账号那份撤离后才更新
func _sync_cult() -> void:
	var cu := Profile.cult(Profile.realm())
	var l := int(cu[0])
	if l > lv or l == lv and float(cu[1]) > xp:
		lv = l
		xp = float(cu[1])


## 杀怪当场算进 insight、服务端还没记到 xp 上的那份（等级章和修为条用）
func xp_pending() -> float:
	return maxf(insight - _xp_got, 0.0)


## 服务端又记了一笔。申报的回答和状态里报的是同一笔账，取大的那个
func _credit(level := 0) -> void:
	var v := maxf(_xp_loot, _xp_feed) - _xp_got
	var lv0 := lv
	if v > 0.0:
		_xp_got += v
		var r := Prog.add_xp(lv, xp, v)
		lv = int(r[0])
		xp = float(r[1])
	if level > lv:
		lv = level
		xp = 0.0
	if lv != lv0:
		_cult_changed(lv0)


func _cult_changed(lv0: int) -> void:
	var r := Prog.realm_of(lv)
	if r > player.realm_idx:
		if _realm_up < 0:
			_realm_pw0 = CS.power(player.realm_idx, lv0, fx)
		_realm_up = r
		return
	super(lv0)


## 杀怪当场的光点、熟练和武器经验照单机飞；等级和修为条等服务端记上才动
func add_insight(mob_lv: int, k: float, from: Vector3, kind: int, ri: int, rival := false, inh_k := -1.0) -> float:
	if not running:
		return 0.0
	var ik := inh_k if inh_k >= 0.0 else k
	var boss := kind == 2 and not rival
	_inh_gain(ik, boss, ri)
	var wa: Array = WX.award(str(player.weapon), ik, boss, Prog.suppress_gap(player.realm_idx, ri) > 0)
	if int(wa[2]) > int(wa[1]):
		_wpn_lv_up(str(player.weapon), int(wa[1]), int(wa[2]))
	var cap := insight_cap()
	var got := minf(kill_exp(mob_lv, k, ri), maxf(cap - insight, 0.0))
	insight += got
	if got > 0.0:
		if from.is_finite() and _ins_fx != null and is_instance_valid(_ins_fx):
			_ins_fx.mobile = mobile
			_ins_fx.launch(from, got, kind)
		else:
			insight_arrived(got)
	if insight >= cap - 0.01:
		if not _insight_full:
			_insight_full = true
			hud.toast("本局修为已满（每局上限），撤离后再来", Color(0.95, 0.8, 0.45))
	else:
		_insight_full = false
	return got


# ---------- 每帧的查询：没变就不重查 ----------

## 在哪一圈（换圈时题字）：站着没动半秒才复查一次；手机上走动时隔三帧查一次
func _fixed_region_tick(p: Vector3) -> void:
	_reg_n += 1
	if _reg_n < (30 if p == _reg_at else 4 if mobile else 1):
		return
	_reg_n = 0
	_reg_at = p
	super(p)


func _update_pickups(dt: float) -> void:
	if _pickups.is_empty():
		if not near_loot.is_empty():
			near_loot.clear()
		return
	super(dt)


# ---------- 撤离 ----------

## 哪几座亮着由服务端说。这里只记轮次，给「还有几秒轮转」的提示用
func _rotate_gates(_force := false) -> void:
	_rot_k = int(floorf(world_t() / ROT_PERIOD))


func _light_boss_gate(_ri: int) -> void:
	pass


## 服务端没有空间裂隙，开了也出不去
func _open_rift(_k := 0, _secs := RIFT_LEN) -> void:
	_rift_on = true


func _close_rift() -> void:
	_rift_on = false


func _gate_at(pos: Vector3, kind: String) -> Dictionary:
	var best := {}
	var bd := GATE_SNAP
	for e: Dictionary in _extracts:
		var own := str(e.get("kind", "gate"))
		if kind == "boss" and own != "boss" or kind == "rune" and own != "rune" or kind in ["gate", "paid"] and not (e.has("base") or e.has("srv")):
			continue
		var q: Vector3 = e["pos"]
		var dd := Vector2(q.x - pos.x, q.z - pos.z).length()
		if dd < bd:
			bd = dd
			best = e
	return best


func _room_gates(list: Array) -> void:
	_ex_free = 0.0
	var seen: Array = []
	var lit: Array = []
	for g: Variant in list:
		if not g is Dictionary or not bool(g.get("active", false)):
			continue
		var kind := str(g.get("kind", "gate"))
		if not EX_KINDS.has(kind):
			kind = "gate"
		var pos := _vec(g.get("position"), Vector3.INF)
		if not pos.is_finite():
			continue
		var e := _gate_at(pos, kind)
		if e.is_empty():
			pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
			e = {"pos": pos, "active": false, "known": true, "name": EX_KINDS[kind]["name"], "kind": kind, "node": null, "srv": true}
			_extracts.append(e)
		seen.append(e)
		if bool(e["active"]) and str(e["kind"]) == kind:
			continue
		e["active"] = false
		e["kind"] = kind
		if e.has("base"):
			var base := str(e["base"])
			e["name"] = base if kind == "gate" else "%s付费阵" % base.trim_suffix("传送阵")
			lit.append(e["name"])
		_set_extract_active(e, true)
		if kind == "boss":
			e["known"] = true
			hud.toast("%s亮了：可以从这里撤离" % e["name"], Color(1.0, 0.6, 0.45))
		elif kind == "rune":
			hud.toast("破界符阵已成：站在阵里读条 14 秒（会暴露位置，挨打就断）", Color(1.0, 0.95, 0.6))
			Sfx.play("portal", -6.0, 0.9)
	for i in range(_extracts.size() - 1, -1, -1):
		var e: Dictionary = _extracts[i]
		if seen.any(func(x: Dictionary) -> bool: return is_same(x, e)):
			continue
		if e.has("srv"):
			if is_instance_valid(e.get("node")):
				(e["node"] as Node3D).queue_free()
			_extracts.remove_at(i)
		else:
			_set_extract_active(e, false)
	if _gates_seen and not lit.is_empty():
		hud.toast("传送阵轮转：%s 亮了" % "、".join(lit), Color(0.4, 0.95, 1.0))
	_gates_seen = true


## 读条在本机走得顺，但走不过服务端：它没在读就停在起头那一截，读满也要等它结算
func _update_extract(dt: float) -> void:
	var p := player.global_position
	var hurt := player.melee.hp < _last_hp - 0.01
	_last_hp = player.melee.hp
	var inside: Dictionary = {}
	_ex_n += 1
	# 离得远的时候不用每帧逐个量：没走出上次量好的余量就肯定不在阵里。名单一变（_room_gates）就作废，另外每 8 帧重量一次
	if _ex_n >= 8 or Vector2(p.x - _ex_at.x, p.z - _ex_at.z).length() >= _ex_free:
		_ex_n = 0
		_ex_at = p
		_ex_free = 1.0e9
		for e: Dictionary in _extracts:
			var pos: Vector3 = e["pos"]
			var d := Vector2(p.x - pos.x, p.z - pos.z).length()
			if d < 170.0 and not bool(e["known"]):
				e["known"] = true
			if not bool(e["known"]):
				_ex_free = minf(_ex_free, d - 170.0)
			if bool(e["active"]):
				_ex_free = minf(_ex_free, d - EXTRACT_R)      # 在圈里就是负的，下一帧照样重量
				if d < EXTRACT_R and absf(p.y - pos.y) < 8.0:
					inside = e
	if inside.is_empty() or hurt:
		extract_k = 0.0
		extract_kind = ""
		_in_t = 0.0
		_srv_k_at = -1.0
		return
	extract_kind = str(inside.get("kind", "gate"))
	if extract_kind == "paid" and Profile.lingshi() < paid_cost():
		extract_k = 0.0
		if _full_t <= 0.0:
			_full_t = 3.0
			hud.toast("还差 %d 信用点" % (paid_cost() - Profile.lingshi()), Color(1.0, 0.5, 0.4))
		return
	if extract_k <= 0.0:
		_ex_ping_t = 0.0
	_ex_ping_t -= dt
	if _ex_ping_t <= 0.0:
		_ex_ping_t = 5.0
		net_send("§x", "%d,%d" % [int(p.x), int(p.z)])
	var t: float = EX_KINDS[extract_kind]["t"] * float(fx.get("ext_k", 1.0))
	_in_t += dt
	extract_k += dt / t
	if _srv_k_at >= 0.0 and run_t - _srv_k_at < 3.0:
		var srv := _srv_k + (run_t - _srv_k_at) / t
		extract_k = clampf(extract_k, _srv_k, srv + 0.12)
	elif _in_t > 1.5:
		extract_k = minf(extract_k, 0.3)
	extract_k = minf(extract_k, 0.98)


## 只有服务端的结算能让人离场（单机那几处自己喊结束的都不算）
func _finish(_success: bool) -> void:
	pass


func _leave(summary: Dictionary) -> void:
	if not running:
		return
	running = false
	_end_cine_hold()
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	extract_k = 0.0
	search_k = 0.0
	if hud.bag_open():
		hud.toggle_bag()
	if player.fruit != null and player.fruit.has_method("take_exp"):
		player.fruit.call("take_exp")
	FjStore.bag_reset()
	var cine: Node = (load("res://scripts/extract_cine.gd") as GDScript).new()
	add_child(cine)
	cine.call("play", player, cam, cam.cam if cam != null else null)
	await cine.done
	if not is_inside_tree():
		return
	cine.call("give_back_layers")
	# 重连回来只剩一个「已撤离」标志时没有账单，直接回大厅
	if not summary.is_empty() and str(summary.get("kind", "")) == "out":
		var page := ResultView.new()
		var shot: Variant = cine.get("shot")
		page.child_entered_tree.connect(func(n: Node) -> void:
			if shot is Image and n.get("pre_img") == null and "pre_img" in n:
				n.set("pre_img", shot))
		add_child(page)
		page.present(summary)
		await page.dismissed
		if not is_inside_tree():
			return
		page.queue_free()
	if is_instance_valid(cine):
		cine.call("release")
	player.melee.hp = player.melee.HP_MAX
	# 正好在断线重连时会被场景门拒掉，隔一秒再请求，直到真的离开
	while is_inside_tree() and is_instance_valid(level):
		level.exit_requested.emit()
		await get_tree().create_timer(1.0, true, false, true).timeout


# ---------- 倒下 / 再起 ----------

func _on_force_hp(d: Dictionary) -> void:
	if d.get("hp") != null and float(d["hp"]) <= 0.0:
		_srv_kill()


## 服务端判了倒下
func _srv_kill() -> void:
	if _dying or not running:
		return
	_srv_led = true
	if player.has_method("die_now"):
		if not player.dead:
			player.call("die_now")
	elif not player.dead:
		player.melee.hp = 0.0
		if player.st != Player.St.GROUND:
			player.force_ground()
		player.melee.receive_attack(player, {"dmg": 0.0, "heavy": true, "hit_pst": 0.0, "dir": Vector3.FORWARD})
	player.melee.hp = 0.0
	_die()


## 画面照单机；留在原地的东西由服务端摆，随下一条命的地面清单回来
func _die() -> void:
	if _dying or not running:
		return
	_dying = true
	var life := _life
	if not _srv_led:
		var ev := {"t": "die"}
		if _killer > 1 and run_t - _killer_t < 10.0:
			ev["by"] = _killer
		_claims.file(ev)
	_srv_led = false
	_claims.seal()
	_end_cine_hold()
	extract_k = 0.0
	extract_kind = ""
	search_k = 0.0
	kills = 0
	insight = 0.0
	insight_shown = 0.0
	if player.fruit != null and player.fruit.has_method("take_exp"):
		player.fruit.call("take_exp")
	var lost := _droppable(bag).size() + FjStore.bag_size() + _copies.size()
	FjStore.bag_reset()
	_copies = []
	bag = []
	_clear_rows()
	_fresh = true
	if hud.bag_open():
		hud.toggle_bag()
	Combat.slowmo(0.15, 0.6, 0.8)
	Vfx.death_burst(player.center(), Color(1.0, 0.3, 0.25))
	hud.banner("陨落", ("%d 件东西留在了倒下的地方" % lost if lost > 0 else "身上没什么可丢的") + " · %d 秒后在出生点再起" % int(RESPAWN_T),
			Color(1.0, 0.4, 0.35))
	await get_tree().create_timer(RESPAWN_T, true, false, true).timeout
	var t0 := Time.get_ticks_msec()
	while is_inside_tree() and running and _life == life and Time.get_ticks_msec() - t0 < int(DEATH_WAIT * 1000.0):
		await get_tree().process_frame
	if not is_inside_tree() or not running:
		_dying = false
		return
	if _life == life:
		_claims.unseal()      # 房间没认这次倒下：还是原来那一局
	player.force_ground(true)
	player.revive()
	player.global_position = level.spawn_point()
	player.velocity = Vector3.ZERO
	player.face_now(level.spawn_yaw())
	cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	player.melee.hp = player.melee.HP_MAX
	_last_hp = player.melee.hp
	_calm_hp = player.melee.hp
	_killer = 0
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	hud.toast("再起 · 东西还在倒下的地方，回去捡；走亮着的传送阵才能带回主城", Color(1.0, 0.86, 0.45))
	_dying = false


## 接不回原席：这一局没撤出来的东西由服务端按掉线处理，这里只说一声、回大厅
func room_lost() -> void:
	if not running:
		return
	_end_cine_hold()
	running = false
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	FjStore.bag_reset()
	hud.banner("与房间断开", "没能撤离：本局所得留不住，带进来的装备还在", Color(1.0, 0.5, 0.4))
	await get_tree().create_timer(4.5, true, false, true).timeout
	if is_inside_tree():
		player.melee.hp = player.melee.HP_MAX
		level.exit_requested.emit()


func room_collapsed() -> void:
	room_lost()


# ---------- 世界各跑各的：局域网那套同步不用 ----------

## 断线那几秒也算联机：世界不停，界面照联机的写法
func net_on() -> bool:
	return net != null


## 一直往前走的钟。WorldClock 在房间里只认服务端采样，野外图没有采样会停住，刷怪点就不复活了
func world_t() -> float:
	return _clock0 + float(Time.get_ticks_msec() - _clock_ms) * 0.001


func _room_seed() -> int:
	return WorldClock.map_seed(str(net.get("map_id")))


func _make_camps() -> RefCounted:
	return RoomCamps.new(self)


func _boss_net() -> Node:
	return null


func rival_cap() -> int:
	return 3


func _count_near_mates(_p: Vector3) -> int:
	return 0


func _retarget_mobs(_p: Vector3) -> void:
	pass


func _players_in(_area: Rect2) -> int:
	return 1


func _room_count() -> int:
	return 1


func _xb_request(b: Dictionary, why: String) -> void:
	_xb_go(b, why)


func _xb_joined(_b: Dictionary) -> bool:
	return true


func _send_boss_fx(_nid: int, _kind: String, _p: Dictionary) -> void:
	pass


func net_ex_boss_owner(_idx: int, _owner: int, _dead_t: float) -> void:
	pass


func net_ex_boss_dead(_from: int, _idx: int, _t: float, _killer_id: int) -> void:
	pass


func net_mob_batch() -> Array:
	return []


func net_ally_batch() -> Array:
	return []


func net_mob_apply(_owner_id: int, _batch: Array) -> void:
	pass


func net_ally_apply(_owner_id: int, _batch: Array) -> void:
	pass


func net_drop(_nid: String, _pos: Vector3, _item: Dictionary, _items: Array, _title: String) -> void:
	pass


func net_drop_list() -> Array:
	return []


func net_granted(_nid: String, _mine: bool) -> void:
	pass


## 只留「有人在撤离」；搜点各搜各的，击败由服务端记
func net_send(tag: String, line: String) -> void:
	if tag == "§x":
		super(tag, line)


func _net_small(tag: String, line: String) -> void:
	if tag == "§x":
		super(tag, line)


## 服务端的名单和别人自己报的会重，同一处别叠着闪
func ping(pos: Vector3, kind: int) -> void:
	for e: Array in pings:
		if int(e[1]) == kind and (e[0] as Vector3).distance_to(pos) < 12.0:
			return
	super(pos, kind)
