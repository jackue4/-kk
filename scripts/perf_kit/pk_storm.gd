extends Node
## 通用压测 · 技能齐放（2026-12-11 PK-01）：N 个看不见的施法者围着一个点，一招接一招放录好的真实技能
## （scripts/brawl/brawl_clips.res：英雄招 + 全部传承的四招 / 觉醒 / 终结，联机那一路 HeroFx.remote + 飞剑 + 命中特效）。
## 任何关卡：`var s := Storm.start(关卡, 主角, 中心点, 人数, 散多远, func(x, z): 地面高)`；压测 `--pk-storm=16`。
## 先 await warm()：把要放的技能画面都先各放一遍（正式游戏里进场预热 / 联机进图时做），不然量到的全是第一次编着色器。
## 故意不写 class_name：用 preload 引用。

const HeroFx := preload("res://scripts/hero_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const CLIPS := "res://scripts/brawl/brawl_clips.res"

var player: Node3D
var center := Vector3.ZERO
var spread := 45.0
var ground := Callable()
var casters: Array = []
var clips: Array = []
var stats := {"casts": 0, "fx": 0, "proj": 0, "ev": 0, "fx_us": 0, "fx_max_us": 0, "live_max": 0, "frame_max_us": 0}
var on := false
var _rng := RandomNumberGenerator.new()
var _cols := [Color(1.0, 0.8, 0.3), Color(0.4, 0.8, 1.0), Color(0.7, 0.5, 1.0), Color(1.0, 0.45, 0.35), Color(0.45, 1.0, 0.6)]


static func start(level: Node, p: Node3D, c: Vector3, n: int, sp: float, gfn: Callable) -> Node:
	var s: Node = (load("res://scripts/perf_kit/pk_storm.gd") as GDScript).new()
	s.name = "PkStorm"
	s.set("player", p)
	s.set("center", c)
	s.set("spread", sp)
	s.set("ground", gfn)
	level.add_child(s)
	s.call("_make", n)
	return s


func _make(n: int) -> void:
	_rng.seed = 20261211
	var r: Resource = load(CLIPS)
	if r == null or not r.has_meta("clips"):
		push_warning("[pk-storm] 没有技能录像")
		return
	for c: Dictionary in r.get_meta("clips"):
		if (c.get("fx", []) as Array).size() + (c.get("proj", []) as Array).size() > 0:
			clips.append(c)
	for i in n:
		casters.append({"t": -_rng.randf() * 1.5, "clip": {}})


## 预热：每一招在镜头前放一遍（一帧最多 budget 毫秒），放完等 2 秒让它们散掉
func warm(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	var seen := {}
	for c: Dictionary in clips:
		for e: Array in c.get("fx", []):
			if seen.has(int(e[1])):
				continue
			seen[int(e[1])] = true
			HeroFx.play(int(e[1]), at, Vector3.FORWARD, float(e[4]), _cols[0])
			if seen.size() % 2 == 0:
				await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	print("[pk-storm] 预热 %d 种技能画面 %.1f 秒" % [seen.size(), float(Time.get_ticks_msec() - t0) / 1000.0])


func _next(ca: Dictionary) -> void:
	var c: Dictionary = clips[_rng.randi() % clips.size()]
	var a := _rng.randf() * TAU
	var d := sqrt(_rng.randf()) * spread
	var p := center + Vector3(cos(a) * d, 0.0, sin(a) * d)
	if ground.is_valid():
		p.y = float(ground.call(p.x, p.z))
	p.y += 1.0 + (_rng.randf_range(3.0, 14.0) if _rng.randf() < 0.4 else 0.0)
	ca["clip"] = c
	ca["t"] = 0.0
	ca["o"] = p
	ca["b"] = Basis(Vector3.UP, _rng.randf() * TAU)
	ca["fi"] = 0
	ca["pi"] = 0
	ca["ei"] = 0
	ca["col"] = _cols[_rng.randi() % _cols.size()]
	stats["casts"] = int(stats["casts"]) + 1


func _process(dt: float) -> void:
	if not on or clips.is_empty() or not HeroFx.ok():
		return
	var tf := Time.get_ticks_usec()
	for ca: Dictionary in casters:
		ca["t"] = float(ca["t"]) + dt
		var c: Dictionary = ca["clip"]
		if c.is_empty():
			if float(ca["t"]) >= 0.0:
				_next(ca)
			continue
		var t := float(ca["t"])
		var o: Vector3 = ca["o"]
		var b: Basis = ca["b"]
		var fx: Array = c.get("fx", [])
		while int(ca["fi"]) < fx.size() and float(fx[int(ca["fi"])][0]) <= t:
			var e: Array = fx[int(ca["fi"])]
			ca["fi"] = int(ca["fi"]) + 1
			var t0 := Time.get_ticks_usec()
			HeroFx.remote(int(e[1]), o + b * (e[2] as Vector3), b * (e[3] as Vector3), float(e[4]), ca["col"])
			var us := Time.get_ticks_usec() - t0
			stats["fx"] = int(stats["fx"]) + 1
			stats["fx_us"] = int(stats["fx_us"]) + us
			stats["fx_max_us"] = maxi(int(stats["fx_max_us"]), us)
		var pj: Array = c.get("proj", [])
		while int(ca["pi"]) < pj.size() and float(pj[int(ca["pi"])][0]) <= t:
			var e2: Array = pj[int(ca["pi"])]
			ca["pi"] = int(ca["pi"]) + 1
			_proj(e2, o, b, ca["col"])
		var ev: Array = c.get("ev", [])
		while int(ca["ei"]) < ev.size() and float(ev[int(ca["ei"])][0]) <= t:
			var e3: Array = ev[int(ca["ei"])]
			ca["ei"] = int(ca["ei"]) + 1
			_event(str(e3[1]), o + b * (e3[2] as Vector3), b * Vector3.FORWARD, bool(e3[3]), ca["col"])
		if t >= float(c.get("dur", 1.0)):
			ca["clip"] = {}
			ca["t"] = -_rng.randf_range(0.1, 0.6)
	stats["live_max"] = maxi(int(stats["live_max"]), Vfx.root.get_child_count())
	stats["frame_max_us"] = maxi(int(stats["frame_max_us"]), Time.get_ticks_usec() - tf)


func _proj(e: Array, o: Vector3, b: Basis, col: Color) -> void:
	if player == null or not is_instance_valid(player):
		return
	var op: Dictionary = (e[5] as Dictionary).duplicate()
	if op.has("end"):
		op["end"] = o + b * (op["end"] as Vector3)
	if op.has("dir0"):
		op["dir0"] = b * (op["dir0"] as Vector3)
	op["color"] = col
	op["remote"] = true
	op["ghost"] = true
	op["dmg"] = 0.0
	op["trauma"] = 0.0
	op["sfx"] = false
	Proj.launch(player, int(e[1]), o + b * (e[2] as Vector3), null, o + b * (e[3] as Vector3), op)
	stats["proj"] = int(stats["proj"]) + 1


## 命中 / 挑飞 / 砸地（同 net.gd _fx、brawl_fighter._draw_ev 的画法）
func _event(kind: String, at: Vector3, fwd: Vector3, heavy: bool, col: Color) -> void:
	stats["ev"] = int(stats["ev"]) + 1
	match kind:
		"air_hit":
			Vfx.impact(at, fwd, col, 4 if heavy else 0)
			if heavy:
				Vfx.shockwave(at, Vector3.UP, col, 1.3)
		"air_blocked", "air_guard":
			Vfx.blade_clash(at, Vector3.UP, 0.9)
		"air_launch", "air_break":
			Vfx.launch_ring(at, Vector3.UP, col, 1.6)
			Vfx.shockwave(at, Vector3.UP, Color.WHITE.lerp(col, 0.4), 2.0)
		"air_crash":
			Vfx.dun_slam(at, col, 1.0)
		"air_vanish":
			Vfx.vanish(at, col)
		"air_skill":
			Vfx.cast_flash(at, col, 1.0)
