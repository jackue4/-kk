extends RefCounted
## 只在联机涩谷的本机飞行约束中使用。球体没有操作号、伤害或结算权限，切轮和断线直接丢弃。

const Tune := preload("res://scripts/flight/fl_tune.gd")
const MAX_HOLES := 24
const TIMEOUT := 0.65
const RETRY := 0.3

class Hole:
	var hit: Vector3
	var center: Vector3
	var dir: Vector3
	var radius: float
	var age := 0.0
	var passed := false
	var ack := false
	var matched := false


var holes: Array[Hole] = []
var fallback := Vector3.INF
var _wait := 0.0
var _flying := 0.0


func _publish(view: Variant) -> void:
	if not holes.is_empty() and view.dk_city == null:
		view._room_prepare_dk()
	# 场景退出时子节点可能已经离树，撤销引用即可，不应重建已释放的渲染对象。
	if not is_instance_valid(view.dk_city) or not is_instance_valid(view.dk_city.dk):
		return
	var balls: Array[Vector4] = []
	for h in holes:
		balls.append(Vector4(h.center.x, h.center.y, h.center.z, h.radius))
	view.dk_city.dk.ram_preview(balls)


func clear(view: Variant, rejected := false) -> void:
	_flying = 0.0
	_wait = RETRY if rejected else 0.0
	fallback = Vector3.INF
	if not holes.is_empty():
		holes.clear()
		_publish(view)


func _inside(p: Vector3) -> bool:
	for h in holes:
		if h.center.distance_squared_to(p) < h.radius * h.radius:
			return true
	return false


func probe(view: Variant, p: Player, prior: Vector3, dt: float) -> void:
	_wait = maxf(0.0, _wait - dt)
	var delta := p.global_position - prior
	var dist := delta.length()
	# 瞬身、切换模式、瞬移及校正跳跃都不是连续飞行，不借这些位移撞洞。
	if p.st != Player.St.FLY or p.is_dashing() or p.dead or not prior.is_finite() or not delta.is_finite() \
			or dt <= 0.0 or dist > p.velocity.length() * dt * 1.35 + 1.5:
		_flying = 0.0
		return
	_flying += dt
	if _wait > 0.0 or _flying < 0.1 or dist < 0.0001 or not p.flight.ram_ready() \
			or p.flight.speed() < Tune.CRASH_SPD:
		return
	var dir := delta / dist
	var tr := Tune.tier(p.flight.tier_idx())
	var r := float(tr.ram_r)
	var start := p.center() - delta
	var old := holes.size()
	var reach := dist + Tune.RAM_PROBE + 0.5
	var s := 0.0
	# 和 flight_impact.ramPath 同样每半米探一次。只查当前已确认的地图，自身临时洞只由 _inside 排重。
	while s <= reach + 0.001 and holes.size() - old < Tune.RAM_MAX_STEPS and holes.size() < MAX_HOLES:
		var q := start + dir * s
		s += 0.5
		if not view.world.solid_at(q) or q.y <= float(view.ground(q.x, q.z)) + 0.4:
			continue
		var b: int = view.data.bid_at(q.x, q.z)
		if not b or not view.data.is_core(b) or q.y < view.data.b_base[b] or q.y >= view.world.cut[b] \
				or q.y >= view.data.b_top[b]:
			break
		# 高架可能与可拆楼投影重叠，和服务端一样先保留不可拆的桥面。
		var blocked := false
		for deck: Array in view.world._elev_at(q.x, q.z):
			if q.y >= float(deck[1]) and q.y <= float(deck[0]):
				blocked = true
				break
		if blocked:
			break
		if _inside(q):
			continue
		# H-10b 允许最后一点灵力撞开一洞。只预留已在途洞的费用，余量须严格为正，扣蓝与脱力由房间裁定。
		if not (p.mp > Tune.MP_RAM * holes.size() * p.mp_max()):
			break
		var h := Hole.new()
		h.hit = q
		h.center = q + dir * (r * 0.45)
		h.dir = dir
		h.radius = r
		if holes.is_empty():
			fallback = prior
		holes.append(h)
	if holes.size() != old:
		_publish(view)
	# 身体越过接触面时才掉速，避免预测提前量使下一包低于服务端速度门槛。
	for h in holes:
		if not h.passed and (p.center() - h.hit).dot(h.dir) >= 0:
			h.passed = true
			var speed := p.flight.speed()
			var low := maxf(Tune.RAM_SPD_MIN, float(p.realm.speed) * Tune.RAM_SPD_K) + 1.0
			p.flight._spd = maxf(speed * float(tr.keep), minf(speed, low))


func received(view: Variant, batch: Dictionary) -> void:
	if holes.is_empty() or batch.full:
		return
	# 爆点没有施放者信息，附近同半径的操作只用于替换几何，不能替代本人的移动回执。
	for row: Array in batch.blasts:
		if row[0] != 1:
			continue
		for h in holes:
			if absf(float(row[3]) - h.radius) <= 0.01 and h.center.distance_to(row[2]) <= h.radius \
					and h.dir.dot(row[5]) > 0.75:
				h.matched = true
	advance(view, 0.0)


func acknowledge(view: Variant, sent: Vector3, confirmed: Vector3) -> bool:
	# 只看已处理且穿过接触面的那个采样，迟到的墙前确认不应关闭后来的洞。
	for h in holes:
		if h.ack or (sent + Vector3.UP * 0.95 - h.hit).dot(h.dir) < -0.05:
			continue
		if sent.distance_squared_to(confirmed) > 0.05 * 0.05:
			clear(view, true)
			return true
		h.ack = true
	advance(view, 0.0)
	return false


func advance(view: Variant, dt: float) -> Vector3:
	var old := holes.size()
	for i in range(old - 1, -1, -1):
		var h := holes[i]
		h.age += dt
		# 破坏队列仍在分帧时保留临时面，不能在真洞尚未接管前把人顶上楼。
		if h.ack and view.dk_city.dk.blasts_pending() == 0 and not view.world.solid_at(h.hit) \
				and (h.matched or h.hit.y >= float(view.world.cut[view.data.bid_at(h.hit.x, h.hit.z)])):
			holes.remove_at(i)
		elif h.age >= TIMEOUT:
			# 前探后转身或已有正式位置且站在洞外时只撤预览，不能把玩家拉回过时的起点。
			if not h.passed or (h.ack and not view.world.solid_at(view.player.center())):
				holes.remove_at(i)
				continue
			var pos := fallback
			clear(view, true)
			return pos
	if old != holes.size():
		_publish(view)
		if holes.is_empty():
			fallback = Vector3.INF
	return Vector3.INF
