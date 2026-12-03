extends Node
## 上古传承「赤棘血池」的心跳屏幕层（2026-12-02；设计 _tasks/inherit/chiji_xuechi/DESIGN.md 第七节）—— 只在本机，一个就够（挂 Vfx.root，名 CxPulse）。
## kit 每帧 set_rage(m)：心率 70 + 80 × m（次 / 分钟），每一下 beat 从 1 衰到 0；屏幕边缘两道硬边暗红色带（cx_pulse.gdshader，中心 65% 不画），
## 透明度 0.08 + 0.3 × m（狂化时最多 ~0.38），随心跳轻轻一胀；心跳声（低音两下一组，m > 0.3 才响，音量随 m）。不闪、不全屏、慢变化。
## 传承结束 kit 调 set_rage(0)：0.5 秒淡掉。故意不写 class_name。

const SH := preload("res://assets/inherit/chiji_xuechi/cx_pulse.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const PATH := "res://scripts/inherit/chiji_xuechi/cx_pulse.gd"
const NODE_NAME := "CxPulse"

var m := 0.0             # 显示的血怒（平滑后）
var want := 0.0
var beat := 0.0          # 0 ~ 1：这一下心跳的鼓（kit 拿去给镜头 fov）
var beats := 0           # 跳了几下（自检）
var _phase := 0.0
var _second := -1.0
var _layer: CanvasLayer = null
var _mat: ShaderMaterial = null


static func node(make := true) -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n != null and is_instance_valid(n):
		return n
	if not make:
		return null
	n = (load(PATH) as GDScript).new()
	n.name = NODE_NAME
	Vfx.root.add_child(n)
	return n


static func set_rage(v: float) -> void:
	var n := node(v > 0.001)
	if n != null:
		n.set("want", clampf(v, 0.0, 1.0))


static func level() -> float:
	var n := node(false)
	return float(n.get("m")) if n != null else 0.0


static func beat_k() -> float:
	var n := node(false)
	return float(n.get("beat")) if n != null else 0.0


func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	_mat.set_shader_parameter("noise_tex", NOISE)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	_layer.add_child(rect)


func _process(dt: float) -> void:
	m = move_toward(m, want, dt / 0.5)
	if m <= 0.001:
		if _layer != null:
			_layer.visible = false
		beat = 0.0
		return
	if _layer == null:
		_build()
	_layer.visible = true
	# 心跳：一拍里两下（咚—咚），第二下轻一点
	var bpm := 70.0 + 80.0 * m
	_phase += dt * bpm / 60.0
	if _phase >= 1.0:
		_phase -= 1.0
		_second = 0.18
		beats += 1
		beat = 1.0
		if m > 0.3:
			var s: GDScript = load("res://scripts/sfx.gd")
			if s != null:
				s.call("play", "thud", -16.0 + 10.0 * m, 0.55)
	if _second >= 0.0:
		_second -= dt
		if _second < 0.0:
			beat = maxf(beat, 0.6)
	beat = maxf(beat - dt / 0.15, 0.0)
	var vs := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_mat.set_shader_parameter("m", m)
	_mat.set_shader_parameter("beat", beat)
