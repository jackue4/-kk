extends Node3D
## 死亡表现「彩色闪烁 + 电子分解消融」（2026-12-15，照负责人给的参考录屏做）。
## 尸身换成 shaders/glitch_death.gdshader：不受光的纯色剪影，每拍（BEAT 秒）换一种颜色 —— 黄 / 品红 / 蓝 / 青，偶尔一拍深靛、
## 偶尔空一拍；身上横着几条另一色的条带、几条整条往旁边错开；过了开头一小段开始按方块一块块崩开、缺掉。
## 身边另有一把翻滚的小立方体（shaders/glitch_cube.gdshader，三档明暗）从身上崩出来往外往上飘、跟着拍子换色，
## 和几根一拍一换位置的横条（信号干扰条）。
## 同日第二版（负责人：「都替换，然后最后消融成像素特效的表现 3d 感再强一点」）：碎粒从朝镜头的平面小方片换成真立方体；
## 尸身缺块阶段按面朝向分明暗 + 画格线 + 整格往外顶；加了 snapshot（拍一份当前姿势的替身来放），给会复活 / 本体不能交出来的角色用。
##
## 两个入口：
##   GlitchDeath.play(holder, body, {...})    本体交给我（野怪）：调用方先把尸身挪到一个 holder 下，放完 body、holder 都删
##   GlitchDeath.snapshot(src, {...})         拍替身：照 src 当前姿势拷一份网格来放，调用方自己把 src 藏起来（Vfx.shatter 现在就转到这里）
## 可选参数："size" 体型倍率、"height" 头顶离脚底多高（play 用；snapshot 自己按网格包围盒量）、"big" 首领、"dur" 尸身多久没。
## 尸身在 dur 秒时没（「尸身没了」以它为准），碎块再留 TAIL 秒。
## 故意不写 class_name：用 const GlitchDeath := preload("res://scripts/glitch_death.gd") 引用。

const SHADER := preload("res://shaders/glitch_death.gdshader")
const CUBE := preload("res://shaders/glitch_cube.gdshader")
const SELF := "res://scripts/glitch_death.gd"
const BRIGHT: Array[Color] = [Color("fff01e"), Color("ff1f5a"), Color("2a9dff"), Color("ffe61a"), Color("ff2a6e"), Color("45d8ff")]
const DARK := Color("1b1450")
const BEAT := 0.05             # 一拍多长（参考是 30 帧里每 1~2 帧换一次色）
const DUR := 0.62              # 普通怪从死到尸身没了
const DUR_BIG := 0.78          # 首领（击杀自带慢动作，真实时间更长；自检卡 0.9 秒）
const TAIL := 0.45             # 尸身没了以后碎块再飘多久

static var played := 0         # 自检用：一共放过几次
static var live := 0           # 自检用：现在场上有几个

var _holder: Node3D
var _body: Node3D
var _own_body := false         # true = body 是交给我的，到点删掉；false = 替身，到点把网格藏起来（holder 一起删）
var _meshes: Array[MeshInstance3D] = []
var _mat: ShaderMaterial
var _cube_mat: ShaderMaterial
var _dur := DUR
var _t := 0.0
var _tick := -1
var _ci := 0
var _was_gone := false
var _size := 1.0
var _h := 1.8
var _rad := 0.45               # 身体大概多粗（半径，米）
var _fixed := false            # 脚底位置定死（替身）；否则跟着 holder（野怪尸身还在往地上落）
var _origin := Vector3.ZERO
var _mm: MultiMesh
var _n := 0                    # 立方体几颗
var _bars := 0                 # 横条几根（排在立方体后面）
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _axis := PackedVector3Array()
var _spin := PackedFloat32Array()
var _born := PackedFloat32Array()
var _life := PackedFloat32Array()
var _px := PackedFloat32Array()
var _col_a := Color.WHITE
var _col_b := Color.WHITE


static func play(holder: Node3D, body: Node3D, opts: Dictionary = {}) -> Node3D:
	var fx := (load(SELF) as GDScript).new() as Node3D
	holder.add_child(fx)
	fx.call("_setup", holder, body, opts, true)
	return fx


## 照 src 当前姿势拍一份替身来放（带骨骼的照抄骨架，见 Vfx._ghost_node）。src 不动它，藏不藏由调用方定。
## 返回 null = 没放（特效全关 / 没有可见的网格）。
static func snapshot(src: Node3D, opts: Dictionary = {}) -> Node3D:
	if src == null or not is_instance_valid(src) or not src.is_inside_tree() or Vfx.mute >= 2:
		return null
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	# 先量包围盒（世界坐标）：脚底 = 盒底中心，体型按身高和粗细里大的那个算
	var box := AABB()
	var got := false
	for n: Node in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.has_meta("shenshi_ghost"):
			continue
		var b := mi.global_transform * mi.get_aabb()
		box = b if not got else box.merge(b)
		got = true
	if not got:
		return null
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var g: Node3D = Vfx._ghost_node(src, Color.WHITE, 1.0, foot)
	var o := opts.duplicate()
	var wide := maxf(box.size.x, box.size.z)
	if not o.has("height"):
		o["height"] = box.size.y
	if not o.has("size"):
		o["size"] = maxf(box.size.y / 1.8, wide / 1.1)
	o["radius"] = clampf(wide * 0.5, 0.2, maxf(box.size.y, 0.2))
	var fx := (load(SELF) as GDScript).new() as Node3D
	g.add_child(fx)
	fx.call("_setup", g, g, o, false)
	return fx


func _setup(holder: Node3D, body: Node3D, opts: Dictionary, own_body: bool) -> void:
	_holder = holder
	_body = body
	_own_body = own_body
	_fixed = not own_body
	_origin = holder.global_position
	_size = maxf(float(opts.get("size", 1.0)), 0.3)
	_h = maxf(float(opts.get("height", 1.8 * _size)), 0.4)
	_rad = float(opts.get("radius", 0.45 * _size))
	var big := bool(opts.get("big", false))
	_dur = float(opts.get("dur", DUR_BIG if big else DUR))
	played += 1
	live += 1
	var k := pow(_size, 0.7)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("seed", float(randi() % 9973))
	_mat.set_shader_parameter("cell", 0.15 * k)
	_mat.set_shader_parameter("band", clampf(_h * 0.11, 0.12, 4.0))
	_mat.set_shader_parameter("shove", 0.3 * k)
	_mat.set_shader_parameter("height", _h)
	for n: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.material_override = _mat
		mi.material_overlay = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_meshes.append(mi)
	_build_bits(big, k)
	_ci = randi() % BRIGHT.size()
	_step(0.0)


func _exit_tree() -> void:
	live -= 1


func _foot() -> Vector3:
	return _origin if _fixed else _holder.global_position


func _build_bits(big: bool, k: float) -> void:
	var lite: bool = Vfx.lite
	_n = (72 if big else 42) / (2 if lite else 1)
	_bars = (6 if big else 4) / (2 if lite else 1)
	if Vfx.mute >= 2:
		_n = 0
		_bars = 0
	var total := _n + _bars
	if total == 0:
		return
	var pal := PackedColorArray()
	for c: Color in BRIGHT:
		pal.append(c)
	pal.append(DARK)
	_cube_mat = ShaderMaterial.new()
	_cube_mat.shader = CUBE
	_cube_mat.set_shader_parameter("pal", pal)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	box.material = _cube_mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = box
	_mm.instance_count = total
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	add_child(mmi)
	mmi.global_transform = Transform3D.IDENTITY
	var o := _foot()
	var far := 8.0 * k + _h + _rad
	mmi.custom_aabb = AABB(o - Vector3.ONE * far, Vector3.ONE * far * 2.0)
	_pos.resize(_n)
	_vel.resize(_n)
	_axis.resize(_n)
	_spin.resize(_n)
	_born.resize(_n)
	_life.resize(_n)
	_px.resize(_n)
	var zero := Transform3D(Basis.from_scale(Vector3.ZERO), o)
	for i in _n:
		# 从身体里各处冒出来；朝四面八方崩（含朝镜头 / 背镜头，近大远小才有纵深），再带一点往上
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		_pos[i] = o + out * _rad * randf_range(0.15, 0.9) + Vector3.UP * _h * randf_range(0.06, 1.0)
		var dir := (out + Vector3.UP * randf_range(-0.25, 0.9)).normalized()
		_vel[i] = dir * randf_range(1.6, 5.2) * k
		_axis[i] = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0) + 0.001).normalized()
		_spin[i] = randf_range(3.0, 11.0) * (1.0 if randf() < 0.5 else -1.0)
		_born[i] = _dur * randf_range(0.12, 0.95)
		_life[i] = minf(randf_range(0.34, 0.7), _dur + TAIL - _born[i])
		# 大小差得开一点：多数小块，少数大块
		var big_one := randf() < 0.22
		_px[i] = (randf_range(0.14, 0.22) if big_one else randf_range(0.05, 0.11)) * k
		_mm.set_instance_transform(i, zero)
		_mm.set_instance_custom_data(i, Color(float(i % 7), 0.0, 0.0, 0.0))
	for i in _bars:
		_mm.set_instance_transform(_n + i, zero)
		_mm.set_instance_custom_data(_n + i, Color(float(i % 7), 1.0, 0.0, 0.0))


## 换拍：主色轮着换（不和上一拍重样），副色另挑一个；偶尔一拍深靛、偶尔空一拍；横条重新摆
func _beat(tick: int) -> void:
	_ci = (_ci + 1 + randi() % 2) % BRIGHT.size()
	_col_a = BRIGHT[_ci]
	_col_b = BRIGHT[(_ci + 1 + randi() % 2) % BRIGHT.size()]
	if tick >= 2 and randf() < 0.14:
		_col_b = _col_a
		_col_a = DARK
	var gone := tick >= 3 and not _was_gone and randf() < 0.12
	_was_gone = gone
	if _mat != null:
		_mat.set_shader_parameter("col_a", _col_a)
		_mat.set_shader_parameter("col_b", _col_b)
		_mat.set_shader_parameter("tick", float(tick))
		_mat.set_shader_parameter("gone", 1.0 if gone else 0.0)
	if _mm == null:
		return
	_cube_mat.set_shader_parameter("tick", float(tick))
	# 横条：薄片，正对镜头、横平竖直（拿镜头的朝向摆）
	var o := _foot()
	var fade := 1.0 - clampf(_t / _dur, 0.0, 1.0)
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var cb := cam.global_transform.basis.orthonormalized() if cam != null else Basis.IDENTITY
	for i in _bars:
		var xf := Transform3D(Basis.from_scale(Vector3.ZERO), o)
		if _t < _dur and randf() < 0.6:
			var w := _rad * randf_range(1.2, 3.0) * (0.4 + 0.6 * fade)
			var p := o + Vector3(randf_range(-0.8, 0.8) * _rad, _h * randf_range(0.02, 0.95), randf_range(-0.8, 0.8) * _rad)
			xf = Transform3D(cb * Basis.from_scale(Vector3(w, _h * randf_range(0.022, 0.055), 0.01)), p)
		_mm.set_instance_transform(_n + i, xf)


func _step(dt: float) -> void:
	_t += dt
	var tick := int(_t / BEAT)
	if tick != _tick:
		_tick = tick
		_beat(tick)
	if _mat != null:
		if _t >= _dur:
			if _own_body:
				if is_instance_valid(_body):
					_body.queue_free()
			else:
				for mi: MeshInstance3D in _meshes:
					if is_instance_valid(mi):
						mi.visible = false
			_meshes.clear()
			_mat = null
		else:
			_mat.set_shader_parameter("prog", _t / _dur)
			_mat.set_shader_parameter("origin", _foot())
	if _mm == null:
		return
	# 立方体：到点从身上崩出来，先快后慢地往外飞、带一点上浮，一路翻滚；最后分两档缩小，到头直接没（不淡出）
	var drag := 1.0 - minf(3.4 * dt, 1.0)
	for i in _n:
		var age := _t - _born[i]
		if age < 0.0 or age > _life[i]:
			_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _pos[i]))
			continue
		var v := _vel[i] * drag
		v.y += 1.1 * dt
		_vel[i] = v
		_pos[i] += v * dt
		var u := age / _life[i]
		var s := _px[i] * (1.0 if u < 0.6 else (0.62 if u < 0.82 else 0.32))
		var b := Basis(_axis[i], _spin[i] * age).scaled(Vector3.ONE * s)
		_mm.set_instance_transform(i, Transform3D(b, _pos[i]))


func _process(dt: float) -> void:
	_step(dt)
	if _t >= _dur + TAIL:
		set_process(false)
		_holder.queue_free()
