extends RefCounted
## 雷神 · 蓄力飞矛的「漫画风」画面接线（2026-12-14 负责人：「漫画的感觉不够，有点太写实了」）。
## 画法全在 scripts/nova_fx/nvc.gd（NovaComic：平涂色块 / 墨线墨星 / 锯齿爆花 / 菱形雷印 / 方格消融），这里只管雷神这一招什么时候放哪一件、放多大。
## lz_charge.gd 里每个老画面（电影感白炽的 flare / ring / sparks / impact / strike …）前面问一句 Comic.xxx(...)：返回 true = 漫画版画过了、老的不画。
## 关掉对比老画面：启动参数 `-- --lz-real`（或运行时 Comic.on = false）。只画，不碰判定 / 数值 / 镜头。
## 故意不写 class_name：const Comic := preload("res://scripts/inherit/leishen_zeus/lz_comic.gd")

const Nvc := preload("res://scripts/nova_fx/nvc.gd")

static var on := true


static func _static_init() -> void:
	on = not OS.get_cmdline_user_args().has("--lz-real")


static func ready() -> bool:
	if not on or Vfx.root == null or not is_instance_valid(Vfx.root):
		return false
	return Nvc.ensure(Vfx.root, Vfx.lite)


static func warm_nodes() -> Array:
	return Nvc.warm_nodes() if on else []


static func pal(aw: bool) -> Dictionary:
	return Nvc.PAL_GOLD if aw else Nvc.PAL_BOLT


static func _later(sec: float, fn: Callable) -> void:
	var st := {"done": false}
	Nvc.run(sec + 0.05, func(_n: Node3D, t: float, _dt: float) -> void:
		if t >= sec and not bool(st["done"]):
			st["done"] = true
			fn.call())


# ---------------------------------------------------------------- 蓄力

## 蓄力每帧调：cur = 上一帧的返回值（第一帧传 null）。tip 矛尖、dir 出手方向、tier 0~3、feet 脚下地面那一点（不在地上传 Vector3.INF）
static func charge(cur: Variant, tip: Vector3, dir: Vector3, tier: int, feet: Vector3, aw: bool) -> Variant:
	if not ready():
		return null
	var n: Variant = cur
	if not is_instance_valid(n) or bool((n as Node).get_meta("aw", false)) != aw:
		charge_end(n)
		n = Nvc.charge(pal(aw))
		(n as Node).set_meta("aw", aw)
	var nd := n as Node
	nd.set_meta("tip", tip)
	nd.set_meta("dir", dir)
	nd.set_meta("tier", tier)
	nd.set_meta("feet", feet)
	return n


static func charge_end(cur: Variant) -> void:
	if is_instance_valid(cur):
		(cur as Node).queue_free()


static func tier_up(tip: Vector3, dir: Vector3, tier: int, aw: bool) -> bool:
	if not ready():
		return false
	Nvc.tier_up(tip, dir.normalized(), clampi(tier, 1, 3), pal(aw))
	return true


## 被打断 / 取消：矛碎成一把墨方块
static func fizzle(pos: Vector3, aw: bool) -> bool:
	if not ready():
		return false
	Nvc.burst(pos, 1.8, 0.2, {"pal": pal(aw), "spikes": 8.0, "ink": 0.5})
	Nvc.cubes(pos, 10, 6.0, 0.14)
	Nvc.pixels(pos, Vector3(1.2, 0.4, 1.2), 10, 0.1, pal(aw)["c_ink"])
	return true


# ---------------------------------------------------------------- 出膛 / 飞行

static func launch(from: Vector3, dir: Vector3, tier: int, aw: bool, ground_y: float) -> bool:
	if not ready():
		return false
	Nvc.launch(from, dir, clampi(tier, 1, 3), pal(aw), ground_y)
	return true


## 飞矛的锥形气浪：返回的节点每帧 lance_at() 摆到矛尖，落地 / 清场 lance_end()。ground(Vector3) -> float = 这一点下面的地面高度（可以不给）
static func lance(tier: int, aw: bool, ground := Callable(), scale := 1.0) -> Variant:
	if not ready():
		return null
	var t := float(clampi(tier, 1, 3))
	var opts := {"pal": pal(aw), "white": 0.55 + 0.1 * t}
	if ground.is_valid():
		opts["ground"] = ground
	return Nvc.lance((8.5 + 2.5 * t) * scale, (0.8 + 0.25 * t) * scale, opts)


static func lance_at(n: Variant, pos: Vector3, dir: Vector3) -> void:
	if is_instance_valid(n) and (n as Node).is_inside_tree():
		Nvc.aim(n as Node3D, pos + dir.normalized() * 0.6, dir)


static func lance_end(n: Variant) -> void:
	if is_instance_valid(n):
		Nvc.lance_end(n)


## 远端 / 不逐帧管的那种：自己从 a 飞到 b（speed 米每秒），到了就消融
static func lance_fly(a: Vector3, b: Vector3, speed: float, tier: int, aw: bool, scale := 1.0) -> bool:
	var ln: Variant = lance(tier, aw, Callable(), scale)
	if ln == null:
		return false
	var d := b - a
	var dist := d.length()
	if dist < 0.5:
		lance_end(ln)
		return true
	d /= dist
	lance_at(ln, a, d)
	var mover := Nvc.run(dist / maxf(speed, 1.0), func(_n: Node3D, t: float, _dt: float) -> void:
		lance_at(ln, a + d * minf(t * speed, dist), d))
	mover.tree_exiting.connect(func() -> void: lance_end(ln))
	return true


## 折向地面 / 一化三分叉的那一下：一朵小爆花 + 十字闪 + 墨方块
static func bend(p: Vector3, dir: Vector3, aw: bool) -> bool:
	if not ready():
		return false
	var pl := pal(aw)
	Nvc.burst(p, 3.2, 0.22, {"pal": pl, "spikes": 9.0, "ink": 0.7})
	Nvc.cross(p, 4.0, 0.26, {"pal": pl})
	Nvc.cubes(p, 8, 8.0, 0.16, -dir.normalized())
	Nvc.dashes(p, 10, 34.0, dir, 0.5, 0.14, 0.2)
	return true


# ---------------------------------------------------------------- 命中 / 落地

static func hit(pos: Vector3, dir: Vector3, tier: int, aw: bool) -> bool:
	if not ready():
		return false
	Nvc.hit(pos, dir, 1.9 + 0.35 * float(clampi(tier, 1, 3)), pal(aw))
	return true


## 落地全套（本机 / 远端共用）。rad = 炸坑半径（米）
static func land(rp: Vector3, d: Vector3, tier: int, aw: bool, rad: float) -> bool:
	if not ready():
		return false
	var pl := pal(aw)
	var t := clampi(tier, 1, 3)
	Nvc.land(rp, d, t, pl, rad * 1.15)
	# 天上劈下来的一道漫画闪电：白芯品红边一道、墨的一道
	var top := rp + Vector3(randf_range(-2.0, 2.0), 12.0 + 3.0 * float(t), randf_range(-2.0, 2.0))
	Nvc.bolt(top, rp, 0.12 + 0.04 * float(t), 0.3, {"pal": pl, "jag": 0.07})
	Nvc.bolt(top + Vector3(0.7, 0.0, 0.3), rp, 0.07, 0.36, {"pal": pl, "jag": 0.1, "ink": true})
	# 坑里的余电：折线细电 + 小星，越来越稀
	var st := {"next": 0.25}
	var slow := 2.0 if Nvc.lite else 1.0
	Nvc.run(1.5, func(_n: Node3D, tt: float, _dt: float) -> void:
		if tt < float(st["next"]):
			return
		st["next"] = tt + randf_range(0.07, 0.16) * (1.0 + tt * 1.5) * slow
		var a1 := randf() * TAU
		var a2 := a1 + randf_range(1.4, 4.4)
		var p0 := rp + Vector3(cos(a1), 0.0, sin(a1)) * rad * randf_range(0.1, 0.5) + Vector3.UP * 0.12
		var p1 := rp + Vector3(cos(a2), 0.0, sin(a2)) * rad * randf_range(0.3, 0.9) + Vector3.UP * randf_range(0.1, 0.9)
		Nvc.bolt(p0, p1, 0.04, 0.16, {"pal": pl, "ink": randf() < 0.35, "jag": 0.2})
		if randf() < 0.5:
			Nvc.stars(p1, 0.3, 1, 0.5, 0.35))
	# 三档：外圈三道跟着砸
	if t >= 3:
		var b0 := randf() * TAU
		for i in 3:
			var ang := b0 + TAU * float(i) / 3.0
			var q := rp + Vector3(cos(ang), 0.0, sin(ang)) * rad * 1.25
			_later(0.12 + 0.08 * float(i), func() -> void:
				Nvc.bolt(q + Vector3(randf_range(-1.5, 1.5), 13.0, randf_range(-1.5, 1.5)), q, 0.1, 0.24, {"pal": pl, "jag": 0.08})
				Nvc.burst(q + Vector3.UP * 0.8, rad * 0.75, 0.24, {"pal": pl, "spikes": 9.0, "ink": 0.8})
				Nvc.cubes(q + Vector3.UP * 0.3, 6, 7.0, 0.16, Vector3.UP)
				Nvc.flame(q, rad * 0.22, rad * 0.4, 0.8, {"pal": pl}))
	return true


## 三档晚 0.15 秒的那记落点爆：第二拍
static func blast(pos: Vector3, aw: bool, rad: float) -> bool:
	if not ready():
		return false
	var pl := pal(aw)
	var up := pos + Vector3.UP * rad * 0.3
	Nvc.burst(up, rad * 1.9, 0.3, {"pal": pl, "spikes": 14.0, "ink": 1.3, "pull": 1.6})
	Nvc.cross(up, rad * 2.6, 0.34, {"pal": pl, "roll": 0.785})
	Nvc.cubes(up, 14, 12.0, rad * 0.05, Vector3.UP * 0.6)
	Nvc.dashes(up, 16, 36.0, Vector3.UP, 2.0, rad * 0.04, 0.24)
	Nvc.stars(up, rad * 0.9, 5, rad * 0.18, 0.5)
	return true
