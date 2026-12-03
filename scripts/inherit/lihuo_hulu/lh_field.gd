extends Node3D
## 离火葫芦（2026-12-02）场上的一片火（只管画；伤害在 kit 按同样的形状算）：
##   wall   火墙：a 起点、along 走向、长 L、高 h —— 一排「火柱」（每 0.7 米一个底座，一直往上窜拉长的火团）+ 一溜焦痕
##   sea    火海（觉醒 Z）：圆心 c、半径 r —— 圈边一圈往外斜的火柱 + 圈里冒起来的大火团 + 圈边一圈焦痕（读得出边在哪）
##   road   火路（真火 R / 真火 E 的落地火）：a → b、宽 w —— 一溜矮火柱 + 焦痕
## 火全是化龙 dragon_breath 的火团（画面驱动模式）：「立着的火舌」= 往上窜、沿速度拉长 1.7 倍、有阻尼和浮力的火团，
## 和龙息落地后一路窜起来的火同一个配方（手册：火要动漫硬色阶的火团，别用棱柱 —— 第一版的棱柱火舌在逐帧里像一排白骨刺）。
## 本机 / 远端同一个节点（远端由 remote_fx 按 FX_WALL / FX_SEA / FX_ROAD 建）。life 秒前 0.35 秒停止续火、火团烧完自己释放。
## 挂 Vfx.root，进 LhFx.GROUP。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/lihuo_hulu/lh_fx.gd")

var mode := "wall"
var aw := false
var hot := false
var a := Vector3.ZERO
var along := Vector3.RIGHT
var length := 10.0
var height := 3.0
var center := Vector3.ZERO
var radius := 9.0
var width := 1.2
var life := 4.0

var _cols: Array = []         # 火柱：[底座, 高, 下一团的时刻, 外倾方向, 间隔]
var _drv: Node3D = null
var _t := 0.0


static func make_wall(p0: Vector3, dir: Vector3, L: float, h: float, sec: float, aw_on: bool, hot_on: bool) -> Node3D:
	return _make({"mode": "wall", "a": p0, "along": dir.normalized(), "length": L, "height": h, "life": sec, "aw": aw_on, "hot": hot_on})


static func make_sea(c: Vector3, r: float, sec: float, aw_on: bool) -> Node3D:
	return _make({"mode": "sea", "center": c, "radius": r, "life": sec, "aw": aw_on, "hot": true})


static func make_road(p0: Vector3, p1: Vector3, w: float, sec: float, aw_on: bool, hot_on: bool) -> Node3D:
	var d := p1 - p0
	return _make({"mode": "road", "a": p0, "along": d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD, "length": d.length(),
			"width": w, "life": sec, "aw": aw_on, "hot": hot_on})


static func _make(cfg: Dictionary) -> Node3D:
	if not LhFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/lihuo_hulu/lh_field.gd") as GDScript).new()
	for k: String in cfg.keys():
		me.set(k, cfg[k])
	me.add_to_group(LhFx.GROUP)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var lite := Vfx.lite
	var cap := 120
	match mode:
		"wall":
			var step := 0.7 * (1.4 if lite else 1.0)
			var n := maxi(int(length / step) + 1, 2)
			for i in n:
				var u := float(i) / float(n - 1)
				var base := a + along * (u - 0.5) * length
				base.y = LhFx.floor_at(base)
				var h := height * randf_range(0.75, 1.08) * (0.8 if i % 3 == 1 else 1.0)
				_add_col(base, h, Vector3.UP, 0.1 * (1.8 if lite else 1.0))
			cap = 170
		"sea":
			var rim := maxi(int(TAU * radius / (1.6 * (1.6 if lite else 1.0))), 8)
			for i in rim:
				var ang := TAU * float(i) / float(rim)
				var o := Vector3(cos(ang), 0.0, sin(ang))
				var base := center + o * radius
				base.y = LhFx.floor_at(base)
				_add_col(base, randf_range(1.8, 2.6), (Vector3.UP + o * 0.3).normalized(), 0.22 * (1.6 if lite else 1.0))
			cap = 190
		"road":
			var step2 := 1.0 * (1.5 if lite else 1.0)
			var n2 := maxi(int(length / step2) + 1, 2)
			for i in n2:
				var base2 := a + along * float(i) * step2
				base2.y = LhFx.floor_at(base2)
				var sd := along.cross(Vector3.UP).normalized() * randf_range(-0.4, 0.4) * width
				_add_col(base2 + sd, randf_range(0.9, 1.4), Vector3.UP, 0.2 * (1.6 if lite else 1.0))
			cap = 110
	# 火柱 / 火团 / 焦痕全在一个画面驱动的 dragon_breath 里
	var me_wr: WeakRef = weakref(self)
	var scorched := [false]
	_drv = LhFx.driver(aw, func(nd: Node3D, dt: float, _t2: float) -> bool:
		var me: Node3D = me_wr.get_ref() as Node3D
		if me == null or not is_instance_valid(me):
			return false
		if not scorched[0]:
			scorched[0] = true
			me.call("_scorch_all", nd)
		return bool(me.call("_feed", nd, dt)), hot, cap)


func _add_col(base: Vector3, h: float, lean: Vector3, every: float) -> void:
	_cols.append([base, h, randf() * every, lean, every])


## 每帧续火：每根火柱到点就往上窜一团（越到收尾越矮）；火海里再随机冒大火团。返回 false = 不再续
func _feed(nd: Node3D, dt: float) -> bool:
	if _t > life - 0.35:
		return false
	var grow := clampf(_t / 0.15, 0.5, 1.0)
	var fade := clampf((life - 0.35 - _t) / 0.5, 0.35, 1.0)
	var k := grow * fade
	for c: Array in _cols:
		if _t < float(c[2]):
			continue
		c[2] = _t + float(c[4]) * randf_range(0.8, 1.2)
		var base: Vector3 = c[0]
		var h := float(c[1]) * k
		var lean: Vector3 = c[3]
		var jit := Vector3(randf_range(-0.15, 0.15), 0.0, randf_range(-0.15, 0.15))
		# 立着的火舌：往上窜（带一点外倾）、沿速度拉长、阻尼 + 浮力 —— 一团接一团，看起来是一根一直在窜的火
		# 窜的速度 / 火团大小按高度算：火墙判定高 3 米，第一版只窜到 1.5~2 米（逐帧里像一排篝火）
		var v := lean * h * randf_range(2.3, 2.9) + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
		var s1 := clampf(h * 0.5, 0.8, 2.2) * randf_range(0.85, 1.15)
		nd.call("puff", base + Vector3.UP * 0.15 + jit, v, randf_range(0.55, 0.72), s1 * 0.45, s1, randf_range(0.6, 0.92), 1.7, 1.6, 2.5, 1.0)
	if mode == "sea":
		# 圈里冒起来的大火团（读得出「一片海」，不只是一圈边）
		var rate := (14.0 if Vfx.lite else 30.0) * dt * k
		var cnt := int(rate) + (1 if randf() < rate - float(int(rate)) else 0)
		for i in cnt:
			var p := _rand_point()
			nd.call("puff", p, Vector3(randf_range(-0.4, 0.4), randf_range(2.2, 3.6), randf_range(-0.4, 0.4)), randf_range(0.5, 0.7),
					0.6, randf_range(1.3, 2.0), randf_range(0.45, 0.8), 1.3, 1.4, 1.8, 1.0)
	return true


func _rand_point() -> Vector3:
	match mode:
		"sea":
			var ang := randf() * TAU
			var r := sqrt(randf()) * radius * 0.92
			var p := center + Vector3(cos(ang), 0.0, sin(ang)) * r
			p.y = LhFx.floor_at(p) + 0.2
			return p
		"road":
			var p2 := a + along * randf() * length
			p2.y = LhFx.floor_at(p2) + 0.2
			return p2
	var p3 := a + along * (randf() - 0.5) * length
	p3.y = LhFx.floor_at(p3) + randf_range(0.1, height * 0.5)
	return p3


func _scorch_all(nd: Node3D) -> void:
	match mode:
		"wall":
			var n := maxi(int(length / 1.3), 2)
			for i in n:
				var p := a + along * ((float(i) + 0.5) / float(n) - 0.5) * length
				nd.call("scorch", Vector3(p.x, LhFx.floor_at(p), p.z), randf_range(1.2, 1.7), 1.0)
		"sea":
			# 圈边一圈焦痕 = 火海的边（原来那道厚环在觉醒蓝白色里像一圈冰）；圈里再烧几块
			var rim := maxi(int(TAU * radius / (2.0 if not Vfx.lite else 3.0)), 6)
			for i in rim:
				var ang := TAU * float(i) / float(rim)
				var p1 := center + Vector3(cos(ang), 0.0, sin(ang)) * radius
				nd.call("scorch", Vector3(p1.x, LhFx.floor_at(p1), p1.z), randf_range(1.8, 2.3), 1.0)
			for i in (8 if not Vfx.lite else 3):
				var ang2 := randf() * TAU
				var r := sqrt(randf()) * radius * 0.8
				var p2 := center + Vector3(cos(ang2), 0.0, sin(ang2)) * r
				nd.call("scorch", Vector3(p2.x, LhFx.floor_at(p2), p2.z), randf_range(1.8, 2.6), 0.8)
		"road":
			var n3 := maxi(int(length / 1.4), 2)
			for i in n3:
				var p3 := a + along * (float(i) + 0.5) / float(n3) * length
				nd.call("scorch", Vector3(p3.x, LhFx.floor_at(p3), p3.z), randf_range(1.0, 1.5), 1.0)


func _process(dt: float) -> void:
	_t += dt
	if _t > life + 0.1:
		queue_free()
