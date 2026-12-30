extends Node
## boss_kit：Boss 拆场景（2026-12-09 从涩谷 Boss 的 cb_wreck.gd 抽出来；用户：「攻击的时候也没场景破坏，撞到场景后也不会破坏」）。Boss 的子节点（bk_boss 自动建）。
## 把 Boss 的身体 / 双手 / 冲击波 / 召唤物变成一下下场景爆破，排队、每帧限时执行（桌面 4 ms / 手机 2.5 ms + 超支记账），不卡一大帧。
## 对关卡的要求（接口）—— 有这三个方法就能拆，没有就整个不动（Boss 照打，只是不拆）：
##   · dx_city_blast(pos, r, power, dir, {"quiet": bool}) -> bool   炸一下（返回打没打坏东西）
##   · floor_at(x, z) -> float                                      这一点最高的实心面（楼顶）
##   · ground(x, z) -> float                                        这一点的地面（街面）
##   floor_at - ground = 这一点上楼有多高。现在只有涩谷（scripts/city/city_level.gd）有；别的关卡要拆，照这三个签名包一层。
## · 只有落在楼里的点才排队（hit 的 need_bldg）；Boss 自己的重击点（落点 / 砸地）force 不管有没有楼都炸（街上也要掀东西）；
## · 同一块地方（6 米一格）冷却内不重复炸；半径 > SPLIT_R 的一炸拆成 8 下小的排队。
## 故意不写 class_name：const BkWreck := preload("res://scripts/boss_kit/bk_wreck.gd")。

const CELL := 6.0
# 服务端每步 50 毫秒，0.7 秒冷却为 14 步，不随客户端处理队列的速度变化。
const SIM_HZ := 20
const COOL_TICKS := 14
const QMAX := 240
const BLDG_H := 1.5           # 比街面高这么多才算楼
const SPLIT_R := 9.0          # 比这大的一炸拆成几下小的排队（体素化 / 挖的开销按半径三次方涨，r16 一下 20~40 ms，拆开分到几帧）

var level: Node = null
var mobile := false
var q: Array = []             # [pos, r, power, dir, quiet]
var stats := {"queued": 0, "done": 0, "did": 0, "dropped": 0, "worst_ms": 0.0, "total_ms": 0.0, "max_q": 0}

var frame_ms := 0.0           # 这一帧炸楼花了多少（自检的长帧记录读）
var frame_n := 0
var _cool := {}
var _sim_tick := 0
var _local_seconds := 0.0
var _external := false
var _ok := false
var _debt := 0.0              # 超出每帧预算的部分记账：一下炸了 20 ms，后面几帧不炸，平均摊到每帧预算以内


func _ready() -> void:
	_ok = level != null and level.has_method("dx_city_blast") and level.has_method("floor_at") and level.has_method("ground")
	set_process(_ok)
	set_physics_process(_ok and not _external)


# 本机旧入口随模拟暂停；已接房间时只允许同一时钟单调推进，低帧追赶不按表现帧补扣。
func _physics_process(delta: float) -> void:
	if not _external:
		_local_seconds += delta
		_sim_tick = floori(_local_seconds * SIM_HZ + 0.000001)


func set_simulation_tick(tick: int) -> bool:
	if tick < _sim_tick or tick > 0xffffffff:
		return false
	_external = true
	set_physics_process(false)
	_sim_tick = tick
	return true


## 楼顶高度（没有楼 = 街面）
func top(x: float, z: float) -> float:
	return float(level.call("floor_at", x, z))


func gy(x: float, z: float) -> float:
	return float(level.call("ground", x, z))


## 这一点上的楼有多高（街面 0）
func bh(x: float, z: float) -> float:
	return top(x, z) - gy(x, z)


## 点 p 在不在楼的实心里（楼顶以下、街面以上）
func inside(p: Vector3) -> bool:
	if not _ok:
		return false
	var g := gy(p.x, p.z)
	var t := top(p.x, p.z)
	return t - g > BLDG_H and p.y < t and p.y > g - 1.0


## 炸一下。need_bldg：球里（中心 + 四周 0.7r）没有楼就不排队；force：不管冷却（Boss 自己的重击点）
func hit(p: Vector3, r: float, power: float, dir: Vector3, quiet := false, need_bldg := true, force := false) -> bool:
	if not _ok:
		return false
	if r > SPLIT_R:
		# 中心一下（照原样掀街上的东西）+ 头顶一下 + 外圈六下（只在有楼的地方炸）
		var rr := r * 0.55
		var any := hit(p, rr, power, dir, quiet, need_bldg, force)
		any = hit(p + Vector3.UP * rr, rr, power, dir, true, true, force) or any
		for i in 6:
			var a := TAU * float(i) / 6.0
			var o := Vector3(sin(a), 0.0, cos(a))
			any = hit(p + o * rr, rr, power, (o + dir * 0.5).normalized(), true, true, force) or any
		return any
	if need_bldg and not _any_bldg(p, r):
		return false
	var key := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
	if not force and _sim_tick - int(_cool.get(key, -COOL_TICKS)) < COOL_TICKS:
		return false
	# 队列不足时不扣冷却，重试仍使用原模拟步。先后顺序由入队决定，近处网格优先交给 DK 分桶。
	if q.size() >= QMAX:
		stats["dropped"] = int(stats["dropped"]) + 1
		return false
	_cool[key] = _sim_tick
	if _cool.size() > 600:
		for k: Vector3i in _cool.keys():
			if _sim_tick - int(_cool[k]) >= COOL_TICKS:
				_cool.erase(k)
	q.append([p, r, power, dir, quiet])
	stats["queued"] = int(stats["queued"]) + 1
	stats["max_q"] = maxi(int(stats["max_q"]), q.size())
	return true


func _any_bldg(p: Vector3, r: float) -> bool:
	var k := r * 0.7
	for o: Vector2 in [Vector2.ZERO, Vector2(k, 0.0), Vector2(-k, 0.0), Vector2(0.0, k), Vector2(0.0, -k)]:
		var x := p.x + o.x
		var z := p.z + o.y
		var g := gy(x, z)
		var t := top(x, z)
		if t - g > BLDG_H and p.y - r < t:
			return true
	return false


## 巨像的身子撞楼：身体外沿一圈（前半圈密）落在楼里的点，楼脚挖一下（挖穿就塌）+ 高楼在腰上再挖一下
func body(c: Vector3, rad: float, h: float, fwd: Vector3) -> void:
	if not _ok:
		return
	var g := gy(c.x, c.z)
	var base_a := atan2(fwd.x, fwd.z)
	for i in 9:
		var a := base_a + (float(i) - 4.0) * 0.42
		var o := Vector3(sin(a), 0.0, cos(a))
		var p := c + o * rad
		var b := bh(p.x, p.z)
		if b < BLDG_H or c.y > g + b:
			continue
		var y0 := maxf(c.y, g) + 3.5
		hit(Vector3(p.x, y0, p.z), 6.5, 2.4, o, i % 2 == 1)
		if b > 12.0:
			hit(Vector3(p.x, minf(g + b - 2.0, maxf(c.y, g) + h * 0.45), p.z), 7.0, 2.2, o, true)


## 圆周上每 spacing 米一下（冲击环 / 横扫 / 界环扫过的那一圈），在高度 y
func ring(c: Vector3, r: float, y: float, spacing: float, rb: float, power: float) -> void:
	if not _ok or r < 1.0:
		return
	var n := clampi(int(TAU * r / spacing), 6, 72)
	# 几何各档一致（规范 §2.7 / R-35，同 cb_wreck 的 PF-51 修法）：手机档不跳点、不拉开点距，只让更多爆点静默（少碎块和扬尘）。
	var fx_step := 4 if mobile else 2
	for i in n:
		var a := TAU * float(i) / float(n)
		var o := Vector3(sin(a), 0.0, cos(a))
		var p := Vector3(c.x, y, c.z) + o * r
		if inside(p):
			hit(p, rb, power, o, i % fx_step != 0, false)


## 一根光柱砸在 p：有楼就从楼顶往下砸两下
func column(p: Vector3, r: float, power: float) -> void:
	if not _ok:
		return
	var g := gy(p.x, p.z)
	var t := top(p.x, p.z)
	if t - g < BLDG_H:
		hit(Vector3(p.x, g + 2.0, p.z), r * 0.7, power * 0.6, Vector3.DOWN, true, false)
		return
	hit(Vector3(p.x, t - 1.5, p.z), r, power, Vector3.DOWN, false, false, true)
	if t - g > 14.0:
		hit(Vector3(p.x, lerpf(g, t, 0.45), p.z), r, power, Vector3.DOWN, true, false, true)


## 世界整体挪了（循环世界）：排队里的点跟着挪
func shift(off: Vector3) -> void:
	for e: Array in q:
		e[0] = (e[0] as Vector3) + off
	_cool.clear()


func _process(_dt: float) -> void:
	frame_ms = 0.0
	frame_n = 0
	# 无积压时不在每帧查询关卡和破坏世界。
	if q.is_empty() and _debt <= 0.0:
		return
	if level.get("_load_ready") == false:      # 首领已经在拆楼时进图：城还没建好，先排着
		return
	# 有 DK 时只消费玩家爆点结余的同步预算，避免两份独立预算相加。非 DK 场景保留原额度。
	var dk := level.get("dk") as Node
	var shared := is_instance_valid(dk) and dk.has_method("wreck_remaining_us")
	var budget := int(dk.call("wreck_remaining_us")) if shared else (2500 if mobile else 4000)
	if budget <= 0:
		return
	if _debt > 0.0:
		_debt = maxf(_debt - float(budget), 0.0)
		return
	if q.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var n := 0
	while not q.is_empty():
		var e: Array = q.pop_front()
		var ts := Time.get_ticks_usec()
		var did := bool(level.call("dx_city_blast", e[0], e[1], e[2], e[3], {"quiet": e[4]}))
		var ms := float(Time.get_ticks_usec() - ts) / 1000.0
		stats["done"] = int(stats["done"]) + 1
		if did:
			stats["did"] = int(stats["did"]) + 1
		stats["worst_ms"] = maxf(float(stats["worst_ms"]), ms)
		stats["total_ms"] = float(stats["total_ms"]) + ms
		n += 1
		if Time.get_ticks_usec() - t0 > budget or n >= 6:
			break
	var used := Time.get_ticks_usec() - t0
	frame_ms = float(used) / 1000.0
	frame_n = n
	_debt = maxf(float(used - budget), 0.0)
