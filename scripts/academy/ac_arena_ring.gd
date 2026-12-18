extends Node3D
## 两座斗法擂台的赛博圆环提示（2026-12-11 用户：「两个斗法塔，加一个一个赛博圆环的提示，看起来更酷」）：
## 台子上空一组全息环（主环 + 刻度环 + 两道斜环 + 往上升的光圈），朝广场的石阶口立一道入口环；中间浮着擂台名。
## 网格不动、花样在 ac_ring.gdshader 里转，一座擂台 1 次绘制。全部悬在人头上面，不挡打架的视线；没有碰撞。
## 故意不写 class_name：用 preload 引用。

const SH := preload("res://shaders/academy/ac_ring.gdshader")
const VK := preload("res://scripts/vivid/vk.gd")
const Arena := preload("res://scripts/hub_arena.gd")
const COLS := [[Color("00b4ff"), Color("1f46ff")], [Color("ff2e93"), Color("7a35ff")]]

var hub: Node                     # ac_hall.gd；单独看图（view.gd）时是空的
var _mats: Array[ShaderMaterial] = []
var _subs: Array[Label3D] = []
var _acc := 0.0


func setup(campus: Node3D, mobile: bool) -> void:
	var seg := 72 if mobile else 120
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var root := Node3D.new()
		root.position = Vector3(s * Arena.CX, 0.0, Arena.CZ)
		add_child(root)
		var m := ShaderMaterial.new()
		m.shader = SH
		m.set_shader_parameter("col", COLS[side][0])
		m.set_shader_parameter("col2", COLS[side][1])
		_mats.append(m)
		(campus.get("night_mats") as Array).append(m)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var up := Transform3D(Basis.IDENTITY, Vector3(0.0, 24.0, 0.0))
		# 主环、里外两圈刻度
		_band(st, up, seg, 28.0, -3.0, 28.0, 3.0, 36.0, 0.0, -0.9)
		_band(st, up, seg, 29.4, 0.0, 34.0, 0.0, 72.0, 1.0, 1.1)
		_band(st, up.translated(Vector3(0, 5.0, 0)), seg, 25.0, 0.0, 21.0, 0.0, 72.0, 1.0, -1.0)
		# 两道斜着的细环
		_band(st, up * Transform3D(Basis(Vector3(1, 0, 0.4).normalized(), 0.24), Vector3.ZERO), seg, 36.0, -0.8, 36.0, 0.8, 6.0, 2.0, 0.10)
		_band(st, up * Transform3D(Basis(Vector3(-0.5, 0, 1).normalized(), 0.30), Vector3.ZERO), seg, 38.5, -0.5, 38.5, 0.5, 9.0, 2.0, -0.14)
		# 从台面升上去的三圈光
		for k in 3:
			_band(st, Transform3D(Basis.IDENTITY, Vector3(0, Arena.H + 2.5, 0)), seg, 33.0, 0.0, 33.0, 0.9, 24.0, 4.0, float(k) / 3.0)
		# 石阶口的入口环：立着、正对广场（环的轴沿 x）
		var gx := -s * (Arena.R + 2.0 * float(Arena.STEPS) + 3.0)
		var gt := Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(gx, 5.2, 0.0))
		_band(st, gt, seg, 7.0, 0.0, 8.2, 0.0, 40.0, 1.0, 0.8)
		_band(st, gt, seg, 6.8, -0.8, 6.8, 0.8, 22.0, 0.0, -0.6)
		_band(st, gt.translated(Vector3(-s * 1.4, 0, 0)), seg, 8.8, -0.12, 8.8, 0.12, 5.0, 2.0, 0.2)
		var mi := MeshInstance3D.new()
		mi.name = "Rings"
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 20.0
		root.add_child(mi)
		# 环中间浮的名字
		_label(root, Vector3(0, 28.0, 0), Arena.NAMES[side], 0.055, COLS[side][1])
		_subs.append(_label(root, Vector3(0, 21.0, 0), "1V1 BATTLE", 0.026, COLS[side][0]))


## 一圈带子：从 (r0, y0) 到 (r1, y1)，n = 绕一圈几格
func _band(st: SurfaceTool, xf: Transform3D, seg: int, r0: float, y0: float, r1: float, y1: float, n: float, kind: float, spd: float) -> void:
	for i in seg:
		var v: Array[Vector3] = []
		var u: Array[Vector2] = []
		for e in 2:
			var t := float(i + e) / float(seg)
			var a := TAU * t
			v.append(xf * Vector3(cos(a) * r0, y0, sin(a) * r0))
			u.append(Vector2(t * n, 0.0))
			v.append(xf * Vector3(cos(a) * r1, y1, sin(a) * r1))
			u.append(Vector2(t * n, 1.0))
		for k: int in [0, 1, 2, 2, 1, 3]:
			st.set_uv(u[k])
			st.set_uv2(Vector2(kind, spd))
			st.add_vertex(v[k])


func _label(root: Node3D, p: Vector3, text: String, px: float, outline: Color) -> Label3D:
	var l := Label3D.new()
	l.font = VK.title()
	l.text = text
	l.font_size = 128
	l.pixel_size = px
	l.outline_size = 28
	l.outline_modulate = outline.darkened(0.35)
	l.modulate = Color.WHITE
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.render_priority = 3             # 字压在半透明的环前面
	l.outline_render_priority = 2
	l.position = p
	root.add_child(l)
	return l


## 有人在这座台上排队 / 打：环变亮、副标题换字（字都在得意黑子集里）
func _process(dt: float) -> void:
	_acc += dt
	if _acc < 0.25 or hub == null or not bool(hub.get("active")):
		return
	_acc = 0.0
	var d: Node = hub.get("duel")
	if d == null:
		return
	var ph := int(d.get("phase"))
	var sd := int(d.get("side"))
	for k in 2:
		var on := ph > 0 and sd == k
		_mats[k].set_shader_parameter("hot", 1.0 if on else 0.0)
		_subs[k].text = "FIGHTING" if on else "1V1 BATTLE"
