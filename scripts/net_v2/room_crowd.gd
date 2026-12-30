extends RefCounted
## NET-01 房间里的旁人谁用完整模型、谁用合批低模。
## 位置包先记成一行（Row），由这里决定要不要建木偶：近处和正在交手的用完整木偶；稍远的木偶还在（打得到），身子换成 crowd_far 的低模；
## 手机上更远的只画低模、不建木偶。木偶很贵，一次只建一个，近的先来。故意不写 class_name。

const Remote := preload("res://scripts/remote_player.gd")
const CrowdFar := preload("res://scripts/net_v2/crowd_far.gd")
const Quality := preload("res://scripts/quality.gd")

const STALE_MS := 3000
const RANK_EVERY := 0.15
## 手机上这么近才建木偶，出了 LEAVE 再拆
const NEAR := 60.0
const LEAVE := 85.0
## 载具、整条神龙、传承外形、隐身、抓着对波：低模画不出来
const MUST_BITS := (1 << 1) | (1 << 6) | (1 << 7) | (1 << 18) | (1 << 19)
const SWINGS := ["zy", "cg", "ck", "cs", "a1", "a2", "a3", "f1", "f2", "f3", "f4", "f5", "f_sm", "f_rush", "f_dk", "f_up", "f_dn", "slam", "lf", "r1", "r2"]


class Row extends RefCounted:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var hp := 1.0
	var st := 0
	var realm := 0
	var lv := 1
	var flags := 0
	var pose := ""
	var pose_n := -2
	var at := 0          # 最后一次收到（毫秒）
	var moved := 0       # 最后一次位置真变了
	var fresh := false   # 还没交给木偶
	var d := INF
	var full := true


var rows := {}               # peer id → Row
var audience := false        # 附近有没有人看得见我（没有就不发画面）
var enabled := CrowdFar.enabled()
var _hold := {}              # peer id → 到什么时候为止一定用完整模型（毫秒）
var _far := {}               # peer id → CrowdFar.Far
var _swing := {}             # peer id → 低模播过的动作号
var _crowd: CrowdFar
var _rank_t := 0.0
var _build_at := 0
var _tick_ms := 0


func clear() -> void:
	rows.clear()
	_hold.clear()
	_far.clear()
	_swing.clear()
	audience = false
	if is_instance_valid(_crowd):
		_crowd.queue_free()
	_crowd = null


## 关卡换了一个「世界」节点：木偶已由 net.leave_world 清掉，低模也跟着重来
func reset_view() -> void:
	var keep_rows := rows
	rows = {}
	clear()
	rows = keep_rows
	for r: Row in rows.values():
		r.fresh = true
	_tick_ms = 0      # 停过一阵不算卡顿，旧行该过期就过期


func forget(id: int) -> void:
	rows.erase(id)
	_hold.erase(id)
	_drop_far(id)


func hold(id: int, seconds := 5.0) -> void:
	_hold[id] = Time.get_ticks_msec() + int(seconds * 1000.0)


func _drop_far(id: int) -> void:
	if _far.has(id):
		if is_instance_valid(_crowd):
			_crowd.drop(_far[id])
		_far.erase(id)
	_swing.erase(id)


func tick(net: Node, eye: Vector3, dt: float) -> void:
	var now := Time.get_ticks_msec()
	# 本机自己卡了一大下：这段时间没收包不算别人断线，不然一卡完所有人先消失再重建
	var stall := now - _tick_ms if _tick_ms > 0 else 0
	_tick_ms = now
	if stall > 500:
		for row: Row in rows.values():
			row.at += stall
			row.moved += stall
	_rank_t -= dt
	if _rank_t <= 0.0:
		_rank_t = RANK_EVERY
		_rank(net, eye, now)
	var remotes: Dictionary = net.get("remotes")
	# 大厅人少时用不上低模，等有人排到全模以外再烘；野外图照旧先备着
	var need := str(net.get("map_id")) != "lobby"
	if not need:
		for row: Row in rows.values():
			if not row.full:
				need = true
				break
	var fakes := need and _far_ready(net)
	var want := -1
	var want_d := INF
	for id: int in rows:
		var row: Row = rows[id]
		if now - row.at > STALE_MS:
			_drop_far(id)
			continue
		var held: Variant = remotes.get(id)
		if is_instance_valid(held):
			var r := held as Remote
			if row.fresh:
				net.call("apply_row", r, row)
			var lod := not row.full and fakes
			if r._lod != lod:
				r.room_lod(lod)
			if lod and row.hp > 0.0:
				_show_far(id, row, r.global_position)
			else:
				_drop_far(id)
			continue
		if (row.full or not Vfx.lite or row.d < NEAR) and row.d < want_d:
			want = id
			want_d = row.d
		if not row.full and row.hp > 0.0 and fakes:
			_show_far(id, row, row.pos + row.vel * minf(float(now - row.moved) * 0.001, 0.5))
		else:
			_drop_far(id)
	# 建一个木偶要好几毫秒，手机上隔几帧才建下一个
	if want >= 0 and Engine.get_process_frames() >= _build_at:
		_build_at = Engine.get_process_frames() + (4 if Vfx.lite else 1)
		var r: Remote = net.call("build_remote", want)
		if r != null:
			net.call("apply_row", r, rows[want])
	if is_instance_valid(_crowd) and not _far.is_empty():
		_crowd.advance(eye, 0.0, false)


func _far_ready(net: Node) -> bool:
	if not enabled:
		return false
	var host: Variant = net.get("raid")
	if not is_instance_valid(host):
		return false
	if not is_instance_valid(_crowd):
		_crowd = CrowdFar.new()
		(host as Node).add_child(_crowd)
	return _crowd.ready_now()


func _show_far(id: int, row: Row, at: Vector3) -> void:
	if not _far.has(id):
		_far[id] = _crowd.add(at, row.yaw, Vector2(row.vel.x, row.vel.z).length() > 1.0)
		_swing[id] = row.pose_n
	var f: CrowdFar.Far = _far[id]
	f.to = at
	if int(_swing.get(id, -2)) != row.pose_n:
		_swing[id] = row.pose_n
		for head: String in SWINGS:
			if row.pose.begins_with(head):
				_crowd.play(f, row.yaw, row.pose)
				break


## 排远近、定名额。已经是完整模型的按近两成算，免得两个人差不多远时来回换
func _rank(net: Node, eye: Vector3, now: int) -> void:
	var order: Array = []
	var remotes: Dictionary = net.get("remotes")
	audience = false
	for id: int in _hold.keys():
		if int(_hold[id]) <= now:
			_hold.erase(id)
	var locked: Variant = Remote.current_lock(net.get("player"))
	for id: int in rows.keys():
		var row: Row = rows[id]
		if now - row.at > STALE_MS:
			row.d = INF
			row.full = false
			# 断线的人留着座位，木偶先拆掉，回来时从新位置重建
			if remotes.has(id) and now - row.at > 10000:
				net.call("_drop_remote", id)
			continue
		var r: Variant = remotes.get(id)
		row.d = eye.distance_to(row.pos)
		if row.d < 400.0:
			audience = true
		var k := row.d * (0.8 if row.full else 1.0)
		if _hold.has(id) or (row.flags & MUST_BITS) != 0 and row.d < (150.0 if Vfx.lite else 400.0) or is_instance_valid(r) and is_same(r, locked):
			k = -1.0
		order.append([k, id])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var cap := CrowdFar.keep() if enabled else order.size()
	var tags: Vector2 = Quality.value("name_tags", Vector2.ZERO)
	for i in order.size():
		var id: int = order[i][1]
		var row: Row = rows[id]
		row.full = i < cap or float(order[i][0]) < 0.0
		var r: Variant = remotes.get(id)
		if not is_instance_valid(r):
			continue
		(r as Remote).room_tag((tags.x <= 0.0 or i < int(tags.x)) and (tags.y <= 0.0 or row.d < tags.y))
		if Vfx.lite and not row.full and row.d > LEAVE and enabled:
			net.call("_drop_remote", id)
