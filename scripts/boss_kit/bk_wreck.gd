extends Node
## boss_kit：Boss 拆场景（2026-12-09 从涩谷 Boss 的 cb_wreck.gd 抽出来；用户：「攻击的时候也没场景破坏，撞到场景后也不会破坏」）。Boss 的子节点（bk_boss 自动建）。
## 把 Boss 的身体 / 双手 / 冲击波 / 召唤物变成一下下场景爆破，排队、每帧限时执行（桌面 4 ms / 手机 2.5 ms + 超支记账），不卡一大帧。
## 对关卡的要求（接口）—— 有这三个方法就能拆，没有就整个不动（Boss 照打，只是不拆）：
##   · dx_city_blast(pos, r, power, dir, {"quiet": bool}) -> bool   炸一下（返回打没打坏东西）
##   · floor_at(x, z) -> float                                      这一点最高的实心面（楼顶）
##   · ground(x, z) -> float                                        这一点的地面（街面）
##   floor_at - ground = 这一点上楼有多高。现在只有涩谷（scripts/city/city_level.gd）有；别的关卡要拆，照这三个签名包一层。
## · 只有落在楼里的点才排队（hit 的 need_bldg）；Boss 自己的重击点（落点 / 砸地）force 不管有没有楼都炸（街上也要掀东西）；
## · 同一块地方（6 米一格）COOL 秒内不重复炸；半径 > SPLIT_R 的一炸拆成 8 下小的排队。
## 故意不写 class_name：const BkWreck := preload("res://scripts/boss_kit/bk_wreck.gd")。

const CELL := 6.0
const COOL := 0.7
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
var _ok := false
var _debt := 0.0              # 超出每帧预算的部分记账：一下炸了 20 ms，后面几帧不炸，平均摊到每帧预算以内


func _ready() -> void:
	_ok = level != null and level.has_method("dx_city_blast") and level.has_method("floor_at") and level.has_method("ground")
	set_process(_ok)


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
	var now := Time.get_ticks_msec() * 0.001
	if not force and now - float(_cool.get(key, -99.0)) < COOL:
		return false
	_cool[key] = now
	if _cool.size() > 600:
		for k: Vector3i in _cool.keys():
			if now - float(_cool[k]) > COOL:
				_cool.erase(k)
	if q.size() >= QMAX:
		stats["dropped"] = int(stats["dropped"]) + 1
		return false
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
	if mobile:
		# 手机：楼塌的那一下（关卡清体素）在手机上贵得多 —— 圈只拆近处、点隔得更开
		if r > 55.0:
			return
		spacing *= 1.6
	var n := clampi(int(TAU * r / spacing), 6, 72)
	for i in n:
		var a := TAU * float(i) / float(n)
		var o := Vector3(sin(a), 0.0, cos(a))
		var p := Vector3(c.x, y, c.z) + o * r
		if inside(p):
			hit(p, rb, power, o, i % 2 == 1, false)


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
	var budget := 2500 if mobile else 4000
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
