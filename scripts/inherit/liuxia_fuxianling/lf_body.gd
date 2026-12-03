extends Node3D
## 流霞缚仙绫（2026-12-02）的常驻外形（身份证）。挂在 VoxelHero 下（名 LfBody），本机和联机木偶同一套：
##   · 两条飞天绫（觉醒三条）从两肩后方飘出，各长 3.2 米、宽 0.32 米：16 节的链子，每节跟着上一节走（有惯性），绕身后半圈再往后飘，
##     平时按正弦慢慢飘、走得快就往后拉直；滑翔（形态，第 17 位）时往两边展开成「翼」、更亮，身后一路拖一团团霞光（lf_fx.puff）
##   · 腰间一个绫结（两个小绫圈）
##   · 身上一圈淡紫描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 觉醒：set_aw(true) → 霓霞（玫红 + 杏光边），多一条。故意不写 class_name。

const LfRibbon := preload("res://scripts/inherit/liuxia_fuxianling/lf_ribbon.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const NODE_NAME := "LfBody"
const N := 16
const LEN := 3.2
const W := 0.42
const OUTLINE_K := 0.45

var hero: Node3D = null
var aw := false
var glide := false
var _rib: Array = []          # LfRibbon × 2~3
var _pts: Array = []          # 每条的 16 个点（世界）
var _knot: Array = []
var _t := 0.0
var _born := 0.0
var _dying := false
var _last := Vector3.INF
var _vel := Vector3.ZERO
var _puff := 0.0
var _wake_rb: MeshInstance3D = null    # 滑翔时身后一条长长的霞光绫（最近 0.8 秒走过的路）
var _wake_pts: PackedVector3Array = PackedVector3Array()
var _wake_t := 0.0
var _wake_d := 0.0
var _wake_last := Vector3.INF
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/liuxia_fuxianling/lf_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	_build(3 if aw else 2)
	for k in 2:
		var r := LfRibbon.make(aw, 0.12)
		add_child(r)
		_knot.append(r)
	_find_owner()


func _build(cnt: int) -> void:
	while _rib.size() < cnt:
		var r := LfRibbon.make(aw, W)
		add_child(r)
		_rib.append(r)
		var pts: Array = []
		var a := _anchor(_rib.size() - 1)
		for i in N:
			pts.append(a)
		_pts.append(pts)
	while _rib.size() > cnt:
		var r2: Variant = _rib.pop_back()
		_pts.pop_back()
		if is_instance_valid(r2):
			(r2 as Node).queue_free()


func _fwd() -> Vector3:
	var p: Node = hero
	for i in 4:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	var f2 := -hero.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


## 第 k 条绫的根：两肩后方（第三条在背心）
func _anchor(k: int) -> Vector3:
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	var c := up.global_position + Vector3.UP * 0.22 * hy if up != null else hero.global_position + Vector3.UP * 1.2 * hy
	var f := _fwd()
	var side := f.cross(Vector3.UP).normalized()
	var sx := 0.0 if k == 2 else (1.0 if k == 0 else -1.0)
	return c + side * sx * 0.26 * hy - f * 0.2 * hy


func set_aw(on: bool) -> void:
	aw = on
	_build(3 if on else 2)
	for r: Variant in _rib + _knot:
		if is_instance_valid(r):
			(r as Node).call("set_aw", on)
	_line_set = -1.0


func set_glide(on: bool) -> void:
	glide = on


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.5, 1.0)
	var vis := hero.is_visible_in_tree()
	var gp := hero.global_position
	if _last != Vector3.INF and dt > 0.0:
		_vel = _vel.lerp((gp - _last) / dt, minf(1.0, dt * 8.0))
	_last = gp
	var hy := hero.global_basis.y.length()
	var f := _fwd()
	var side := f.cross(Vector3.UP).normalized()
	var spd := _vel.length()
	var trailv := (-_vel / spd) if spd > 1.0 else -f
	var drag := clampf(spd / 14.0, 0.0, 1.0)
	var seg := LEN * hy * _born / float(N - 1)
	for k in _rib.size():
		var r := _rib[k] as MeshInstance3D
		if not is_instance_valid(r):
			continue
		r.visible = vis and _born > 0.05
		var pts: Array = _pts[k]
		var sx := 0.0 if k == 2 else (1.0 if k == 0 else -1.0)
		pts[0] = _anchor(k)
		for i in range(1, N):
			var tt := float(i) / float(N - 1)
			# 想往哪飘：平时 = 往后下方、往外绕半圈 + 慢慢起伏；跑起来 = 往速度反方向拉直；滑翔 = 往两边展开成翼
			# 飘着的绫：往后、往外、只往下垂一点（飞天壁画里的绫是浮着的，不拖地）
			var rest := (-f * 0.75 + side * sx * (0.6 - 0.3 * tt) + Vector3.DOWN * (0.04 + 0.16 * tt) + Vector3.UP * 0.12 * (1.0 - tt)).normalized()
			rest = (rest + Vector3.UP * 0.42 * sin(_t * 2.2 - tt * 5.0 + float(k) * 1.7) + side * 0.25 * sin(_t * 1.6 - tt * 4.0 + float(k))).normalized()
			rest = rest.lerp(trailv + Vector3.UP * 0.1 * sin(_t * 9.0 - tt * 8.0 + float(k)), drag).normalized()
			if glide:
				var wing := (side * (sx if sx != 0.0 else 0.0) * 0.85 - f * 0.45 + Vector3.UP * 0.12 * sin(_t * 6.0 - tt * 6.0)).normalized()
				if sx == 0.0:
					wing = (-f + Vector3.UP * 0.15 * sin(_t * 6.0 - tt * 6.0)).normalized()
				rest = rest.lerp(wing, 0.85).normalized()
			var want: Vector3 = (pts[i - 1] as Vector3) + rest * seg
			var cur: Vector3 = pts[i]
			cur = cur.lerp(want, minf(1.0, dt * (14.0 - 7.0 * tt)))
			var d := cur - (pts[i - 1] as Vector3)
			if d.length() > seg:
				cur = (pts[i - 1] as Vector3) + d.normalized() * seg
			pts[i] = cur
		var pv := PackedVector3Array()
		for p: Vector3 in pts:
			pv.append(p)
		r.call("set_glow", clampf(drag + (0.6 if glide else 0.0), 0.0, 1.0))
		r.call("draw", pv, W * hy * (1.35 if glide else 1.0))
	# 腰间绫结：两个小绫圈
	var up := hero.get("upper") as Node3D
	var wc := (up.global_position - Vector3.UP * 0.12 * hy) if up != null else gp + Vector3.UP * 0.85 * hy
	wc += f * 0.28 * hy
	for k2 in _knot.size():
		var kr := _knot[k2] as MeshInstance3D
		if not is_instance_valid(kr):
			continue
		kr.visible = vis
		var sx2 := 1.0 if k2 == 0 else -1.0
		var cc := wc + side * sx2 * 0.14 * hy
		var lp := PackedVector3Array()
		var ws := PackedFloat32Array()
		for i in 10:
			var a := TAU * float(i) / 10.0
			lp.append(cc + (side * sx2 * cos(a) * 0.16 + Vector3.UP * sin(a) * 0.11) * hy * _born)
			ws.append(1.0)
		kr.call("draw", lp, 0.11 * hy, ws, true)
	_tick_wake(dt, vis, gp + Vector3.UP * 0.9 * hy)
	_tick_line()


## 滑翔的尾迹（本机和远端木偶一样）：身后一条 1.1 米宽、最近 0.8 秒的路那么长的霞光绫 + 每飞 6 米（手机 10 米）一圈立着的空间波动（破空）
func _tick_wake(dt: float, vis: bool, at: Vector3) -> void:
	if glide and vis:
		if _wake_rb == null or not is_instance_valid(_wake_rb):
			_wake_rb = LfRibbon.make(aw, 1.1)
			add_child(_wake_rb)
			_wake_pts = PackedVector3Array()
		_wake_t -= dt
		if _wake_t <= 0.0:
			_wake_t = 0.05
			_wake_pts.insert(0, at)
			if _wake_pts.size() > 16:
				_wake_pts.resize(16)
		if _wake_last != Vector3.INF:
			_wake_d += at.distance_to(_wake_last)
			if _wake_d >= (10.0 if Vfx.lite else 6.0):
				_wake_d = 0.0
				var dirv := (at - _wake_last).normalized() if at.distance_to(_wake_last) > 0.01 else -_fwd()
				CgFx.ring_warp(at, dirv, 1.8, LfRibbon.pal(aw)["mid"], 0.4, 0.05)
		_wake_last = at
	else:
		_wake_last = Vector3.INF
		_wake_d = 0.0
		if _wake_pts.size() > 0:
			_wake_t -= dt
			if _wake_t <= 0.0:
				_wake_t = 0.04
				_wake_pts.resize(_wake_pts.size() - 1)
	if _wake_rb != null and is_instance_valid(_wake_rb):
		_wake_rb.visible = _wake_pts.size() >= 2
		if _wake_pts.size() >= 2:
			var pv := PackedVector3Array()
			pv.append(at)
			pv.append_array(_wake_pts)
			_wake_rb.call("set_glow", 1.0)
			_wake_rb.call("draw", pv, 1.1)


# ---------- 描边（照 zp_body：觉醒描边在的时候让给它）----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, LfRibbon.pal(aw)["mid"])


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		for r: Variant in _rib + _knot:
			if is_instance_valid(r):
				(r as Node).call("set_age", x), 0.0, 1.0, fade)
	tw.tween_callback(queue_free)


func ribbons_n() -> int:
	var n := 0
	for r: Variant in _rib:
		if is_instance_valid(r):
			n += 1
	return n


## 第 k 条绫现在多长（走查：≥ 3 米）
func ribbon_len(k: int) -> float:
	if k < 0 or k >= _pts.size():
		return 0.0
	var pts: Array = _pts[k]
	var l := 0.0
	for i in range(1, pts.size()):
		l += (pts[i] as Vector3).distance_to(pts[i - 1])
	return l
