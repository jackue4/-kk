extends MultiMeshInstance3D
## 受击碎块 / 方块尘土：一把小方块从命中点迸出，受重力落地、轻弹一下、在地上滑停后缩小消失。
## 颜色取自被打中的体素角色；尘土同样是小方块（不用白色粒子团）。
## CPU 逐块模拟（每次十几块），用真实时间推进——顿刀那一下碎块照样飞出去，不会被冻住。
## 故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const GRAV := 22.0
const MAX_DT := 1.0 / 30.0
const DUST_COLS := [Color(0.66, 0.64, 0.6), Color(0.52, 0.5, 0.47), Color(0.76, 0.74, 0.7), Color(0.6, 0.55, 0.48)]
const HIDDEN_SLOT := Transform3D(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001), Vector3(0, -500, 0))

static var _mesh: BoxMesh

var floor_y := 0.0
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _w := PackedVector3Array()   # 角速度：轴 * 弧度/秒
var _q: Array[Basis] = []
var _s := PackedFloat32Array()
var _life := PackedFloat32Array()
var _bounce := PackedInt32Array()
var _t := 0.0
var _sound := true

# 池的环形索引单独保存出生顺序，腾位只挪索引，碎块和渲染资料留在原槽。
var live := 0
var _capacity := 0
var _is_current_root := Callable()
var _ring := PackedInt32Array()
var _first := 0
var _visible_slots := 0
var _age := PackedFloat32Array()
var _burst_ids := PackedInt64Array()
var _next_burst_id := 0
var _pending_chips: Dictionary[int, int] = {}


static func cube_mesh() -> BoxMesh:
	if _mesh == null:
		_mesh = BoxMesh.new()
		_mesh.size = Vector3.ONE
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.85
		_mesh.material = m
	return _mesh


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000.0, -50.0, -2000.0), Vector3(4000.0, 200.0, 4000.0))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = cube_mesh()


## 只给 Vfx 建的常驻池调用；直接 new() 的调用方仍在一次喷发后自行释放。
func configure_pool(cap: int, is_current_root: Callable) -> void:
	name = "HitDebrisPool"
	_capacity = cap
	_is_current_root = is_current_root
	top_level = true
	custom_aabb = AABB(Vector3(-5000.0, -1000.0, -5000.0), Vector3(10000.0, 4000.0, 10000.0))
	_resize_slots(cap)
	_ring.resize(cap)
	_age.resize(cap)
	_burst_ids.resize(cap)
	for i in cap:
		_ring[i] = i
		multimesh.set_instance_transform(i, HIDDEN_SLOT)
	multimesh.visible_instance_count = 0
	hide()


func _resize_slots(n: int) -> void:
	multimesh.instance_count = n
	_p.resize(n)
	_v.resize(n)
	_w.resize(n)
	_s.resize(n)
	_life.resize(n)
	_bounce.resize(n)
	_q.resize(n)


func _alloc(n: int) -> void:
	_resize_slots(n)
	for i in n:
		_reset_slot(i)


func _reset_slot(i: int) -> void:
	_bounce[i] = 0
	_q[i] = Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU)


func _claim_slot(burst_id: int) -> int:
	var i := _ring[(_first + live) % _capacity]
	if live == _capacity:
		_forget_chip(i)
		_first = (_first + 1) % _capacity
	else:
		live += 1
	_age[i] = 0.0
	_burst_ids[i] = burst_id
	_visible_slots = maxi(_visible_slots, i + 1)
	_reset_slot(i)
	return i


func _forget_chip(i: int) -> void:
	var burst_id := _burst_ids[i]
	var left: int = _pending_chips.get(burst_id, 0)
	if left > 1:
		_pending_chips[burst_id] = left - 1
	elif left == 1:
		_pending_chips.erase(burst_id)


func _show_pool() -> void:
	multimesh.visible_instance_count = _visible_slots
	show()


## 命中碎块：沿 dir 向外喷，带一点向上的初速度
func burst(pos: Vector3, dir: Vector3, colors: Array, n: int, speed: float, size := 1.0) -> void:
	var burst_id := 0
	if _capacity > 0:
		n = mini(n, _capacity)
		if n <= 0:
			return
		# 池中多个喷发叠在一起，每次喷发仍只在首次落地时出一声。
		_next_burst_id += 1
		burst_id = _next_burst_id
		_pending_chips[burst_id] = n
	else:
		_alloc(n)
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	for j in n:
		var i := _claim_slot(burst_id) if _capacity > 0 else j
		var r := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		_p[i] = pos + r * 0.07
		_v[i] = (d * 0.8 + r * 0.6 + Vector3.UP * 0.55).normalized() * speed * randf_range(0.45, 1.0)
		_w[i] = r.normalized() * randf_range(8.0, 22.0)
		_s[i] = randf_range(0.04, 0.075) * size
		_life[i] = randf_range(0.75, 1.1)
		multimesh.set_instance_color(i, MeshLib.vcol(colors[randi() % colors.size()] as Color))
		_place(i, 1.0)
	if _capacity > 0:
		_show_pool()


## 方块尘土：贴地向四周滚开，弹得低、消失得快
func dust(pos: Vector3, n: int, speed: float, size := 1.0) -> void:
	if _capacity > 0:
		n = mini(n, _capacity)
		if n <= 0:
			return
	else:
		_alloc(n)
		_sound = false
	for j in n:
		var i := _claim_slot(0) if _capacity > 0 else j
		var a := TAU * float(j) / float(n) + randf_range(-0.25, 0.25)
		var h := Vector3(cos(a), 0.0, sin(a))
		_p[i] = Vector3(pos.x, floor_y, pos.z) + h * randf_range(0.15, 0.45) + Vector3(0.0, 0.05, 0.0)
		_v[i] = h * speed * randf_range(0.5, 1.0) + Vector3.UP * randf_range(1.5, 4.5)
		_w[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(5.0, 14.0)
		_s[i] = randf_range(0.05, 0.09) * size
		_life[i] = randf_range(0.45, 0.75)
		multimesh.set_instance_color(i, MeshLib.vcol(DUST_COLS[randi() % DUST_COLS.size()]))
		_place(i, 1.0)
	if _capacity > 0:
		_show_pool()


func _place(i: int, k: float) -> void:
	multimesh.set_instance_transform(i, Transform3D(_q[i].scaled(Vector3.ONE * (_s[i] * k)), _p[i]))


func _process(dt: float) -> void:
	dt = minf(dt, MAX_DT)
	if _capacity > 0:
		# 即使上一关的根节点还在树里，也要收掉它的池。空池查完归属就返回，避免上传。
		if not _is_current_root.call(get_parent()):
			hide()
			queue_free()
		elif live > 0:
			_process_pool(dt)
		return
	_t += dt
	var alive := false
	for i in _p.size():
		if _t >= _life[i]:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _p[i]))
			continue
		alive = true
		_step(i, _t, dt)
	if not alive:
		queue_free()


func _process_pool(dt: float) -> void:
	var kept := 0
	var draw_count := 0
	for offset in live:
		var read := (_first + offset) % _capacity
		var i := _ring[read]
		_age[i] += dt
		if _age[i] >= _life[i]:
			_forget_chip(i)
			multimesh.set_instance_transform(i, HIDDEN_SLOT)
			continue
		if kept != offset:
			# 空槽换到环尾，活槽保持出生顺序，满池可直接换掉最旧的一块。
			var write := (_first + kept) % _capacity
			_ring[read] = _ring[write]
			_ring[write] = i
		kept += 1
		draw_count = maxi(draw_count, i + 1)
		_step(i, _age[i], dt)
	live = kept
	if _visible_slots != draw_count:
		_visible_slots = draw_count
		multimesh.visible_instance_count = draw_count
	if live == 0:
		hide()


func _step(i: int, age: float, dt: float) -> void:
	# 池和独立节点共用运动和缩小曲线，避免池化改变一次命中的弹跳、滑停和寿命。
	var v := _v[i]
	v.y -= GRAV * dt
	var p := _p[i] + v * dt
	var half := _s[i] * 0.5
	var w := _w[i]
	if p.y < floor_y + half:
		p.y = floor_y + half
		if v.y < -1.2 and _bounce[i] < 1:
			v = Vector3(v.x * 0.6, -v.y * 0.36, v.z * 0.6)
			w *= 0.5
			_bounce[i] += 1
			if _capacity > 0:
				if _pending_chips.erase(_burst_ids[i]):
					Sfx.play("chip", -13.0, randf_range(0.9, 1.2))
			elif _sound:
				_sound = false
				Sfx.play("chip", -13.0, randf_range(0.9, 1.2))
		else:
			var f := exp(-9.0 * dt)
			v = Vector3(v.x * f, 0.0, v.z * f)
			w *= exp(-10.0 * dt)
	_p[i] = p
	_v[i] = v
	_w[i] = w
	var wl := w.length()
	if wl > 0.01:
		_q[i] = _q[i].rotated(w / wl, wl * dt).orthonormalized()
	var life := _life[i]
	_place(i, 1.0 - smoothstep(life - 0.22, life, age))
