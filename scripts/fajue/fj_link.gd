extends Node3D
## 法诀 · 牵丝：两道还在飞的法术之间牵一根剑丝，丝扫过的敌人每 0.25 秒吃一下（修饰「牵丝」）。
## 一化三 = 三道之间两根丝，一路张开又收拢，像一张扫过去的网；双发 / 连着放 = 和上一道之间一根。
## 哪一头没了（打中了 / 飞到头）或者拉得太长，丝就断。别人放的只画不结算。故意不写 class_name。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")

const TICK := 0.25
const MAX_LEN := 18.0
const HIT_R := 0.75

var ctx: RefCounted
var a: Node3D
var b: Node3D
var spell := "sword"
var dmg_u := 0.2            # 每一下多少个招式单位
var venom := false

var _dark: MeshInstance3D
var _lit: MeshInstance3D
var _t := 0.0
var _tick := 0.1
var _gone := false


static func make(c: RefCounted, spec: Dictionary, pa: Node3D, pb: Node3D) -> void:
	if not FjFx.ok() or pa == null or pb == null or pa == pb:
		return
	var n: Node3D = (load("res://scripts/fajue/fj_link.gd") as GDScript).new()
	n.set("ctx", c)
	n.set("a", pa)
	n.set("b", pb)
	n.set("spell", str(spec["spell"]))
	n.set("dmg_u", 0.2 * float(int(spec.get("thread", 1))) * (1.0 + 0.5 * float(int(spec.get("temper", 0)))))
	n.set("venom", int(spec.get("venom", 0)) > 0)
	Vfx.root.add_child(n)


func _ready() -> void:
	var p := FjFx.pal(spell)
	_dark = Vfx.persistent_sprite((p["dark"] as Color).lerp(p["col"] as Color, 0.35), 2)
	_lit = Vfx.persistent_sprite((p["hi"] as Color).lerp(p["col"] as Color, 0.25), 2)
	for m: MeshInstance3D in [_dark, _lit]:
		if m.get_parent() != null:
			m.get_parent().remove_child(m)
		add_child(m)
		m.visible = false


func _end_ok(n: Node3D) -> bool:
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return false
	var body: Variant = n.get("_body")
	return body is Node3D and is_instance_valid(body) and (body as Node3D).visible


func _process(dt: float) -> void:
	if _gone:
		return
	dt = minf(dt, 0.05)
	_t += dt
	if ctx == null or not bool(ctx.call("ok")) or not is_instance_valid(a) or not is_instance_valid(b) \
			or a.is_queued_for_deletion() or b.is_queued_for_deletion() or _t > 9.0:
		_snap()
		return
	var pa := a.global_position
	var pb := b.global_position
	var ln := pa.distance_to(pb)
	var on := _end_ok(a) and _end_ok(b) and ln > 0.4 and ln < MAX_LEN
	_dark.visible = on
	_lit.visible = on
	if not on:
		if ln >= MAX_LEN:
			_snap()
		return
	var mid := (pa + pb) * 0.5
	var d := (pb - pa) / ln
	var pulse := 1.0 + 0.25 * sin(_t * 26.0)
	Vfx.place_streak(_dark, mid, d, ln, 0.34)
	Vfx.place_streak(_lit, mid, d, ln, 0.13 * pulse)
	_tick -= dt
	if _tick > 0.0 or bool(ctx.get("ghost")):
		return
	_tick = TICK
	var col: Color = FjFx.pal(spell)["col"]
	for e: Node3D in (ctx.call("targets") as Array):
		var ec: Vector3 = ctx.call("aim_of", e)
		var t := clampf((ec - pa).dot(d), 0.0, ln)
		var cp := pa + d * t
		if cp.distance_to(ec) > HIT_R + float(ctx.call("body_r", e)):
			continue
		var push := ec - cp
		push.y = 0.0
		push = push.normalized() if push.length_squared() > 1e-4 else d
		if int(ctx.call("hit", e, {"dmg": float(ctx.call("base")) * dmg_u, "dir": push, "kb": 0.4, "stun": 0.12,
				"heavy": false, "contact": cp, "col": col})) == 0 and FjFx.ok():
			if venom:
				(load("res://scripts/fajue/fj_elem.gd") as GDScript).call("add_poison", ctx, e, 1)
			Vfx.glint(cp, FjFx.pal(spell)["hi"] as Color, 0.6)
			Vfx.line_sparks(cp, push, col, 3, 6.0, 50.0, 0.2)


## 丝断了：两头各迸一点光
func _snap() -> void:
	_gone = true
	if FjFx.ok():
		if is_instance_valid(a):
			Vfx.glint(a.global_position, FjFx.pal(spell)["col"] as Color, 0.4)
		if is_instance_valid(b):
			Vfx.glint(b.global_position, FjFx.pal(spell)["col"] as Color, 0.4)
	queue_free()
