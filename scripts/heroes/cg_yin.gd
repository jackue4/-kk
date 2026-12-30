extends Node3D
## 苍鸿（剑）觉醒时的蓄力「阴魔斩」（2026-12-28，特效本体在 fx/yin_mo_zhan，这里管怎么用）：
##   按住   剑前面聚起一颗血瞳，越蓄越大，跟着人走（hold / charge）
##   松手   0.1 秒收紧（wind，对着招式 cg_cs_* 的前摇）→ 一弯血月飞出去（launch），先慢后快，到头炸开
## 飞多远看目标在哪：正好在目标身后一点炸开；没有目标飞 REACH0 米。
## 飞行曲线、射程、判定半径和服务端 canghong_hits.ts 的 YIN 是一对，改一边就要改另一边。
## 判定在 on_hit（给了才判，一路贯穿、每人一次）；联机时伤害归服务端，这里只画。故意不写 class_name。

const Yin := preload("res://fx/yin_mo_zhan/yin_mo_zhan.gd")
const Geo := preload("res://fx/yin_mo_zhan/geometry.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const DESTRUCT := "res://scripts/destruct.gd"

const REACH_MIN := 12.0
const REACH_MAX := 48.0
const REACH0 := 40.0          # 没有目标
const PAST := 2.0             # 到目标身后多远炸
const FLY0 := 0.26            # 飞行时长 = FLY0 + FLY_K × 射程
const FLY_K := 0.014
const CHARGE := 0.78          # 特效自己的蓄力时长
const HELD := 0.7             # 按住时停在蓄力的几成（再往后就是收紧）
const WIND := 0.1             # 松手到飞出去：= def_canghong 里 cg_cs_* 的 hit
const EYE := 1.94             # 血瞳 / 血月的中心离特效原点多高（× 大小）
const LIFT := 1.57            # 飞出去时抬起多少
const NEAR_GROUND := 0.8      # 路线离地不超过这么多才画地裂和碎石
const FADE := 0.18
# 手机不画的层：大片半透明，便宜不了
const LITE_OFF: Array[StringName] = [&"VelocityWake", &"Vapor", &"Ink", &"Filaments", &"Dust", &"BlastDust", &"WakeArcs", &"WakeGlass"]

enum Ph { HOLD, WIND, FLY, OFF }

var who: Node3D = null         # 按住的时候跟着谁
var on_hit := Callable()       # (目标, 接触点)
var wreck := 0.0               # > 0 = 一路破坏场景（只有自己放、而且不归服务端管的时候）

var _fx: Node3D
var _ph := Ph.HOLD
var _k := 0.0
var _t := 0.0                  # 特效时钟
var _wt := 0.0
var _off := 0.0
var _beat := 0.0               # 多久没人来喂蓄力了：技能脚本换掉 / 主角没了就自己散
var _dir := Vector3.FORWARD
var _from := Vector3.ZERO
var _dist := REACH0
var _done := 0.0               # 已经判到多远
var _wreck_at := 2.0
var _seen: Array = []
var _burst := false


## 按住蓄力：跟着 p 走的血瞳
static func hold(p: Node3D) -> Node3D:
	var n: Node3D = (load("res://scripts/heroes/cg_yin.gd") as GDScript).new()
	n.set("who", p)
	Vfx.root.add_child(n)
	return n


## 直接飞出去的一道（别人放的）
static func fly(from: Vector3, d: Vector3, dist: float, k: float) -> Node3D:
	var n := hold(null)
	n.call("launch", from, d, dist, k)
	return n


## 飞多远：目标在 d 方向上的距离再往后一点
static func reach_of(from: Vector3, d: Vector3, t: Node3D) -> float:
	if t == null or not is_instance_valid(t):
		return REACH0
	return clampf((Proj.aim_of(t) - from).dot(d) + PAST, REACH_MIN, REACH_MAX)


static func hit_r(k: float) -> float:
	return 3.5 + 1.25 * k


func _ready() -> void:
	top_level = true
	_fx = Yin.new()
	_fx.set("autoplay", false)
	_fx.set("charge_time", CHARGE)
	_fx.set("detail", 0.35 if Vfx.lite else 1.0)
	_fx.set("distortion", 0.0 if Vfx.lite else 1.0)      # 折射要读整屏画面，手机不开
	_fx.set("debris_shadows", false)
	_fx.set("ground_enabled", false)
	_fx.set("light_strength", 0.0)
	if Vfx.lite:
		_fx.set("hush", LITE_OFF)
	add_child(_fx)


func charge(k: float) -> void:
	_k = clampf(k, 0.0, 1.0)
	_beat = 0.0


## 松手了：收紧，等招式的前摇走完
func wind() -> void:
	if _ph == Ph.HOLD:
		_ph = Ph.WIND


func holding() -> bool:
	return _ph == Ph.HOLD or _ph == Ph.WIND


func launch(from: Vector3, d: Vector3, dist: float, k: float) -> void:
	_k = clampf(k, 0.0, 1.0)
	_ph = Ph.FLY
	_from = from
	_dir = d.normalized()
	_dist = dist
	_t = CHARGE
	_fx.set("flight_time", FLY0 + FLY_K * dist)
	_fx.set("blade_height", 8.0 * _size())
	_fx.set("light_strength", 1.0 if who != null and Vfx.lights else 0.0)
	# 特效的原点是刀底下的地面：人站在地上就从地面起，飞在空中就在刀底下
	var up := Vector3.UP * (EYE + LIFT) * _size()
	var a := from - up
	var b := from + _dir * dist - up
	var fa := _floor(from)
	var fb := _floor(b)
	var grounded := a.y < fa + NEAR_GROUND and b.y < fb + NEAR_GROUND and absf(fb - fa) < 4.0
	a.y = maxf(a.y, fa)
	b.y = maxf(b.y, fb)
	if grounded:
		a.y = fa + 0.04
		b.y = fb + 0.04
		# 中间拱起来一块或者塌下去一块的，地裂会悬着，不画
		var mid := (a + b) * 0.5
		grounded = absf(_floor(mid) - mid.y) < 0.6
	_fx.set("ground_enabled", grounded)
	global_transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP if absf(_dir.y) < 0.99 else Vector3.BACK), a)
	_fx.set("reach", a.distance_to(b))
	_draw()
	Sfx.play("sword_cleave", 1.0, 0.86)
	Sfx.play("cut_burst", -5.0, 0.7)


## 没放出去就收掉（被打断、换武器、觉醒没了）
func abort() -> void:
	if holding():
		_ph = Ph.OFF


func _size() -> float:
	return 1.0 + 0.4 * _k


static func _floor(p: Vector3) -> float:
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else -1e6


func _process(dt: float) -> void:
	match _ph:
		Ph.HOLD:
			# 特效的画面全跟着自己的钟走：蓄到位以后在那附近轻轻来回，免得定成一张图
			_wt += dt
			_t = CHARGE * HELD * minf(_wt / 0.45, 1.0) + 0.03 * sin(_wt * 5.0) * minf(_wt, 1.0)
		Ph.WIND:
			_t = minf(_t + dt * CHARGE * (1.0 - HELD) / WIND, CHARGE - 0.001)
		Ph.FLY:
			_t += dt
			_judge()
			if _t >= float(_fx.get("duration")):
				queue_free()
				return
		Ph.OFF:
			_off += dt
			_fx.set("energy", 1.0 - _off / FADE)
			if _off >= FADE:
				queue_free()
				return
	if _ph != Ph.FLY:
		_beat += dt
		if _beat > 0.5:
			abort()
		if who == null or not is_instance_valid(who):
			queue_free()
			return
		_fx.set("blade_height", 8.0 * _size() * (0.55 + 0.45 * _k))
		var f := (0.55 + 0.45 * _k) * _size()
		var fwd := Basis(Vector3.UP, float(who.get("air").face_yaw)) * Vector3.FORWARD
		global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP),
				(who.call("center") as Vector3) + fwd * 1.1 + Vector3.UP * (0.25 - EYE * f))
	_draw()


func _draw() -> void:
	_fx.call("sample_at", _t)


## 这一帧从哪扫到哪，扫到谁
func _judge() -> void:
	var now := _dist * float(_fx.call("distance_at", _t)) / float(_fx.get("reach"))
	if now > _done:
		if on_hit.is_valid():
			var a := _from + _dir * _done
			var step := now - _done
			for e: Variant in Proj.targets(get_tree()):
				var n := e as Node3D
				if n == null or not is_instance_valid(n) or n == who or _seen.has(n):
					continue
				var ec := Proj.aim_of(n)
				var at := a + _dir * clampf((ec - a).dot(_dir), 0.0, step)
				if at.distance_to(ec) <= hit_r(_k) + Proj.body_r(n):
					_seen.append(n)
					on_hit.call(n, at)
		_done = now
		if wreck > 0.0 and _done >= _wreck_at:
			_wreck_at = _done + 6.0
			_blast(_from + _dir * _done, minf(4.25 + 2.1 * _k, 7.0), wreck)
	if not _burst and _t >= float(_fx.get("impact_time")):
		_burst = true
		var at := _from + _dir * _dist
		Sfx.play("slam", 0.0, 0.8)
		Sfx.play("cut_burst", -1.0, 0.7)
		if wreck > 0.0:
			_blast(at, minf(6.25 + 3.1 * _k, 8.0), wreck * 1.2)
		var pl := Vfx.root.get_tree().get_first_node_in_group("player")
		if pl != null and (pl as Node3D).global_position.distance_to(at) < 60.0 and pl.get("cam") != null:
			pl.get("cam").add_trauma(0.45 if who == pl else 0.2)


func _blast(pos: Vector3, r: float, power: float) -> void:
	var ds: GDScript = load(DESTRUCT)
	ds.call("blast", pos, r, power, _dir, {})


# ---------- 首放预热 ----------

const FLAT := ["blade", "eruption", "eye", "fissure", "pierce", "refraction", "rings", "stream", "tendrils", "tunnel", "wash"]
const MANY := ["cinders", "rock", "smoke"]


static func warm_nodes() -> Array:
	return warm_group(-1)


## 每张着色器各摆一张小面片，分三批（同 cg_oath.gd）
static func warm_group(group: int) -> Array:
	var out: Array = []
	var all: Array = FLAT + MANY
	var step := ceili(float(all.size()) / 3.0)
	for i in all.size():
		if group >= 0 and int(float(i) / step) != group:
			continue
		if all[i] == "refraction" and Vfx.lite:
			continue
		var m := ShaderMaterial.new()
		m.shader = load("res://fx/yin_mo_zhan/shaders/%s.gdshader" % all[i])
		var node: GeometryInstance3D
		if i < FLAT.size():
			var mi := MeshInstance3D.new()
			mi.mesh = Geo.grid(1, 1)
			node = mi
		else:
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = Geo.cloud(RandomNumberGenerator.new(), Geo.rock() if all[i] == "rock" else Geo.grid(1, 1), 1)
			node = mmi
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(node)
	return out
