extends Node3D
## 流霞缚仙绫（2026-12-02）挂在被缚的人身上的绫圈（本机 kit 记账、远端 FX_BIND 同一个节点，挂 Vfx.root、跟着宿主走）：
##   1 层 = 腰上缠一圈绫；2 层 = 三圈（上下错开）+ 绫结一亮；定身中 = 三圈勒紧、发亮。层数 0 / 超时 / 宿主没了 = 往外一松、剥落删掉。
## 宿主 meta "lf7_mark" 存它的 weakref。故意不写 class_name。

const LfRibbon := preload("res://scripts/inherit/liuxia_fuxianling/lf_ribbon.gd")
const META := "lf7_mark"
const LIFE := 4.0

var host_wr: WeakRef = null
var aw := false
var n := 0
var life := LIFE
var root_t := 0.0
var _loops: Array = []
var _t := 0.0
var _k := 0.0
var _out := 0.0


static func of(host: Node3D) -> Node3D:
	if host == null or not is_instance_valid(host) or not host.has_meta(META):
		return null
	var wr: Variant = host.get_meta(META)
	var m: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
	if m != null and is_instance_valid(m) and not (m as Node).is_queued_for_deletion():
		return m as Node3D
	return null


static func show_on(host: Node3D, stacks: int, on: bool, root := 0.0) -> Node3D:
	if host == null or not is_instance_valid(host) or not LfRibbon.ok():
		return null
	var m := of(host)
	if m == null:
		if stacks <= 0:
			return null
		m = (load("res://scripts/inherit/liuxia_fuxianling/lf_mark.gd") as GDScript).new()
		m.name = "LfMark"
		m.set("host_wr", weakref(host))
		m.set("aw", on)
		Vfx.root.add_child(m)
		host.set_meta(META, weakref(m))
	m.call("set_n", stacks, root)
	return m


func _ready() -> void:
	top_level = true
	for i in 3:
		var r := LfRibbon.make(aw, 0.2)
		add_child(r)
		_loops.append(r)


func set_n(stacks: int, root := 0.0) -> void:
	n = clampi(stacks, 0, 2)
	life = LIFE
	root_t = maxf(root_t, root)
	for r: Variant in _loops:
		if is_instance_valid(r):
			(r as Node).call("set_glow", 1.0 if n >= 2 else 0.2)


func _process(dt: float) -> void:
	_t += dt
	life -= dt
	root_t = maxf(root_t - dt, 0.0)
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	var gone := h == null or not is_instance_valid(h) or not (h as Node3D).is_inside_tree() or n <= 0 or life <= 0.0
	if gone:
		_out += dt / 0.25
		for r: Variant in _loops:
			if is_instance_valid(r):
				(r as Node).call("set_age", clampf(_out, 0.0, 1.0))
		if _out >= 1.0:
			queue_free()
		if h == null or not is_instance_valid(h):
			return
	_k = move_toward(_k, 1.0, dt * 6.0)
	var hn := h as Node3D
	var c := hn.global_position + Vector3.UP * 1.1
	if hn.has_method("aim_point"):
		c = hn.call("aim_point")
	elif hn.has_method("center"):
		c = hn.call("center")
	var br := 0.55
	var tight := 0.8 if root_t > 0.0 else 1.0
	for i in _loops.size():
		var r := _loops[i] as MeshInstance3D
		if not is_instance_valid(r):
			continue
		var show_i := (n >= 1 and i == 0) or (n >= 2)
		r.visible = show_i
		if not show_i:
			continue
		var yo := [0.0, 0.35, -0.35][i] as float
		var tilt := [0.15, -0.2, 0.25][i] as float
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var rr := br * tight * (1.0 + 0.4 * (1.0 - _k)) * (1.0 + _out * 0.6)
		for j in 14:
			var a := TAU * float(j) / 14.0 + _t * (1.2 + 0.4 * float(i))
			pts.append(c + Vector3(cos(a) * rr, yo + sin(a + tilt * 3.0) * tilt, sin(a) * rr))
			ws.append(1.0)
		r.call("draw", pts, 0.2, ws, true)
