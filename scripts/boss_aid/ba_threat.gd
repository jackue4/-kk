extends RefCounted
## Boss 助战（BA-01，2026-12-15）：危险区登记处。Boss 画预警的那几个函数（boss_kit/bk_fx.gd、tt_boss/tb_fx.gd 的 tele / warn_cyl / wave / aim_line，
## ex_boss 的地面预警）顺手往这里记一笔「哪儿、多大、什么时候打下来」，助战的 AI 照着躲 —— 它们看到的就是真人在屏幕上看到的那些圈，不偷看出招表。
## 没有助战在场（on = false）时什么都不记。新 Boss 只要预警走这几个函数，AI 就会躲；自己画的预警调一次 disc / cyl / line / wave 就行。
## 到点那一刻还站在里面的 AI 由队伍（ba_squad）按 hits() 结算挨打。
## 故意不写 class_name：const Threat := preload("res://scripts/boss_aid/ba_threat.gd")。

const MAX_DUR := 6.0          # 比这久的圈不是「马上要砸下来」（大招的场地标记、要打的界钉）：不躲
const MAX_R := 70.0           # 比这大的圈躲不掉（全场大招）：不当危险区

static var on := false
static var now := 0.0         # 队伍每帧推（暂停 / 顿帧时跟着停）
static var zones: Array = []  # 每个：{id, k, c, r, y0, y1, t0, t1, a, b, v, h, life, node}
static var _id := 0


static func start() -> void:
	on = true
	zones.clear()


static func stop() -> void:
	on = false
	zones.clear()


static func _push(z: Dictionary, node: Object) -> void:
	_id += 1
	z["id"] = _id
	z["t0"] = now
	if node != null:
		z["node"] = weakref(node)
	zones.append(z)
	if zones.size() > 60:
		zones.pop_front()


## 圆形落点：c 贴地（或贴着目标的高度），dur 秒后打下来
static func disc(c: Vector3, r: float, dur: float, node: Object = null) -> void:
	if not on or dur > MAX_DUR or r > MAX_R or dur <= 0.05:
		return
	_push({"k": "disc", "c": c, "r": r, "y0": c.y - 4.0, "y1": c.y + maxf(r * 0.9, 7.0), "t1": now + dur}, node)


## 一圈竖着的筒（横扫）：y0 ~ y1 是世界高度
static func cyl(c: Vector3, r: float, y0: float, y1: float, dur: float, node: Object = null) -> void:
	if not on or dur > MAX_DUR or r > MAX_R or dur <= 0.05:
		return
	_push({"k": "cyl", "c": c, "r": r, "y0": y0, "y1": y1, "t1": now + dur}, node)


## 一条线（吐息 / 冲撞 / 射线）：w = 打得到人的半宽
static func line(a: Vector3, b: Vector3, w: float, dur: float, node: Object = null) -> void:
	if not on or dur > MAX_DUR or dur <= 0.05:
		return
	_push({"k": "line", "a": a, "b": b, "r": w, "c": (a + b) * 0.5, "y0": -1.0e6, "y1": 1.0e6, "t1": now + dur}, node)


## 往外推的波：贴地的跳起来 / 飞高就躲开，空中的（air）上下挪一下
static func wave(c: Vector3, r0: float, v: float, h: float, life: float, air := false, node: Object = null) -> void:
	if not on or r0 + v * life > 160.0:
		return
	_push({"k": "wave", "c": c, "r": r0, "v": v, "h": h, "life": life, "air": air,
			"y0": c.y - h * 0.5 if air else c.y - 2.0, "y1": c.y + h * 0.5 if air else c.y + h, "t1": now + life}, node)


## 循环世界整体挪了 off
static func shift(off: Vector3) -> void:
	for z: Dictionary in zones:
		for k: String in ["c", "a", "b"]:
			if z.has(k):
				z[k] = (z[k] as Vector3) + off
		z["y0"] = float(z["y0"]) + off.y
		z["y1"] = float(z["y1"]) + off.y


## 推钟 + 清过期的；返回这一帧「打下来」的那些（波每帧都算在里面）
static func step(dt: float) -> Array:
	now += dt
	var fire: Array = []
	var i := 0
	while i < zones.size():
		var z: Dictionary = zones[i]
		var t1 := float(z["t1"])
		# 预警节点提前没了 = 招被打断，这个圈作废
		if z.has("node") and now < t1 - 0.2 and (z["node"] as WeakRef).get_ref() == null:
			zones.remove_at(i)
			continue
		if str(z["k"]) == "wave":
			fire.append(z)
		elif now >= t1 and not z.has("fired"):
			z["fired"] = true
			fire.append(z)
		if now > t1 + 0.15:
			zones.remove_at(i)
			continue
		i += 1
	return fire


## p（身子中心）在不在这个圈里；pad = 多留的余量
static func inside(z: Dictionary, p: Vector3, pad := 0.0) -> bool:
	if p.y < float(z["y0"]) - pad or p.y > float(z["y1"]) + pad:
		return false
	match str(z["k"]):
		"line":
			var q := Geometry3D.get_closest_point_to_segment(p, z["a"], z["b"])
			return q.distance_to(p) < float(z["r"]) + pad
		"wave":
			var c: Vector3 = z["c"]
			var rr := float(z["r"]) + float(z["v"]) * (now - float(z["t0"]))
			return absf(Vector2(p.x - c.x, p.z - c.z).length() - rr) < 1.7 + pad
	var c2: Vector3 = z["c"]
	return Vector2(p.x - c2.x, p.z - c2.z).length() < float(z["r"]) + pad


## 从 p 往哪挪才出得了这个圈：返回目标点（不一定最近：圈很大、头顶矮就往上跳出去）
static func exit_of(z: Dictionary, p: Vector3, pad: float, side: float) -> Vector3:
	var k := str(z["k"])
	if k == "line":
		var q := Geometry3D.get_closest_point_to_segment(p, z["a"], z["b"])
		var d := (p - q)
		var ax := ((z["b"] as Vector3) - (z["a"] as Vector3)).normalized()
		if d.length() < 0.5:
			d = ax.cross(Vector3.UP) * side
		d = d.normalized() if d.length_squared() > 1e-4 else Vector3.RIGHT * side
		return q + d * (float(z["r"]) + pad)
	if k == "wave":
		return Vector3(p.x, float(z["y1"]) + pad, p.z)
	var c: Vector3 = z["c"]
	var f := Vector3(p.x - c.x, 0.0, p.z - c.z)
	var fl := f.length()
	var out := float(z["r"]) + pad - fl
	var up := float(z["y1"]) + pad - p.y
	if up < out and up < 26.0:
		return Vector3(p.x, p.y + up, p.z)
	var dir := f / fl if fl > 0.5 else Vector3(side, 0.0, 0.0)
	# 斜着跑出去：真人不会沿正径向倒退
	dir = dir.rotated(Vector3.UP, side * 0.35)
	return Vector3(c.x, p.y, c.z) + dir * (float(z["r"]) + pad)
