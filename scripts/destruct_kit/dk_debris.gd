extends Node3D
## DK 通用场景破坏 · 碎块 / 烟尘 / 少量大块（对象池，进图一次建好，打的时候不 new 任何节点）。
## · 碎块、烟尘：GPU 实例化。环形缓冲分成一页页（256 个一页，一页一个 MultiMesh）：飞出来那一刻往 CPU 那份缓冲写 12 个数、标这页脏，
##   帧末脏页整页传一次（12 KB）；之后飞行 / 落地 / 弹跳 / 消失全在着色器里按时间算（dk_debris / dk_dust.gdshader），空闲页停止绘制，避免碎块消失后仍耗费绘制调用。
##   满了就从最老的覆盖（环形），所以同屏上限是硬的：桌面 5000 / 手机原生 1500 / 手机网页 500，低档 48。
## · 大块：少量真模拟（每块每帧积分 + 问关卡脚下多高弹一下 + 撞墙反弹），桌面 24 / 手机原生 10 / 手机网页和低档 6 块，一个 MultiMesh。
## 故意不写 class_name：用 preload 引用。

const SH_DEBRIS := preload("res://shaders/destruct_kit/dk_debris.gdshader")
const SH_DUST := preload("res://shaders/destruct_kit/dk_dust.gdshader")
const CityCel := preload("res://scripts/city/city_cel.gd")

const PAGE := 256
const F := 12

# 由世界提供带循环地图折算的距离判断，保证其他演出脚本直接发出的扬尘也遵守低档。
var near_only := Callable()
var floor_fn := Callable()     # (x, z, y) -> 脚下多高
var solid_fn := Callable()     # (Vector3) -> bool
## 手机 / 网页：连着喷的碎块页隔一帧传一次，大块三帧问一次脚下多高（错开）
var lite := false
var t_base := 0.0

var chips: Pool
var dust: Pool
var stats := {"chips": 0, "dust": 0, "big": 0, "upload_us": 0}

# 大块
var big_cap := 24
var big_life := 7.0     # 大块活多久（涩谷要 1 秒左右就没）
var _b_pos := PackedVector3Array()
var _b_vel := PackedVector3Array()
var _b_ang := PackedVector3Array()   # 角速度（轴 × 弧度 / 秒）
var _b_rot: Array = []               # Basis
var _b_size := PackedFloat32Array()
var _b_life := PackedFloat32Array()
var _b_col: Array = []
var _b_mm: MultiMesh
var _b_mi: MultiMeshInstance3D
var _b_head := 0
var _b_fy := PackedFloat32Array()    # 上次问到的脚下高度，INF = 刚放出来还没问过
var _frame := 0
var _b_on := true                    # 有没有还没落完的大块。没有就不用每帧数一遍空槽


class Pool extends RefCounted:
	var cap := 0
	var buf := PackedFloat32Array()
	var mms: Array = []
	var mis: Array = []
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var sent := PackedInt64Array()      # 每页上一次上传是第几帧
	var dirty := {}
	var head := 0
	var spawned := 0
	# 过期后停止提交整页，避免一次爆破让空的多实例绘制常驻到退图。
	var expires := PackedFloat64Array()
	var next_expiry := INF
	var active := {}

	## 写一个（缓冲是这个对象自己的成员：就地写。别从外面 p.buf[i] = …：那样每写一次整份缓冲复制一遍）
	func put(t: float, p0: Vector3, v0: Vector3, size: float, life: float, fy: float, col: float, seed: float, reach: float) -> void:
		var i := head
		head = (head + 1) % cap
		var pg := i / 256
		if i % 256 == 0:
			lo[pg] = Vector3(INF, INF, INF)
			hi[pg] = Vector3(-INF, -INF, -INF)
		var o := i * 12
		buf[o] = p0.x
		buf[o + 1] = p0.y
		buf[o + 2] = p0.z
		buf[o + 3] = t
		buf[o + 4] = v0.x
		buf[o + 5] = v0.y
		buf[o + 6] = v0.z
		buf[o + 7] = size
		buf[o + 8] = life
		buf[o + 9] = fy
		buf[o + 10] = col
		buf[o + 11] = seed
		lo[pg] = lo[pg].min(p0 - Vector3(reach, maxf(p0.y - fy, 0.0) + 4.0, reach))
		hi[pg] = hi[pg].max(p0 + Vector3(reach, reach * 0.6 + 4.0, reach))
		# 同一页内常连续写入几十次。寿命较短的碎块不会延长本页时间，未上传的脏页也必定还在活跃表中。
		var expiry := expires[pg]
		var until := t + life
		if until > expiry:
			expiry = until
			expires[pg] = expiry
		# 过期时两表一起删除，上传后清脏表。连续写脏页只会延后过期，无需再改最早检查时间或重复登记。
		if not dirty.has(pg):
			next_expiry = minf(next_expiry, expiry)
			dirty[pg] = true
			active[pg] = true
		spawned += 1

	func page(pg: int) -> PackedFloat32Array:
		return buf.slice(pg * 256 * 12, mini((pg + 1) * 256, cap) * 12)


func _init() -> void:
	name = "DkDebris"


## 档位：碎块 / 烟尘上限、大块个数；srgb：固有色要不要转线性（兼容渲染器 false）
func setup(chip_cap: int, dust_cap: int, n_big: int, srgb: bool) -> void:
	t_base = float(Time.get_ticks_usec()) * 1.0e-6
	var m1 := ShaderMaterial.new()
	m1.shader = SH_DEBRIS
	m1.set_shader_parameter("srgb_in", srgb)
	chips = _pool(chip_cap, _cube(), m1, "Chips")
	var m2 := ShaderMaterial.new()
	m2.shader = SH_DUST
	m2.set_shader_parameter("srgb_in", srgb)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	dust = _pool(dust_cap, qm, m2, "Dust")
	big_cap = n_big
	_b_mm = MultiMesh.new()
	_b_mm.transform_format = MultiMesh.TRANSFORM_3D
	_b_mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_b_mm.mesh = bm
	_b_mm.instance_count = big_cap
	_b_mi = MultiMeshInstance3D.new()
	_b_mi.name = "BigChunks"
	_b_mi.multimesh = _b_mm
	_b_mi.material_override = CityCel.flat(Color.WHITE, {"vcol": true})
	_b_mi.custom_aabb = AABB(Vector3(-1.0e4, -500, -1.0e4), Vector3(2.0e4, 2000, 2.0e4))
	# 没有大块时不发起空绘制。
	_b_mi.visible = false
	add_child(_b_mi)
	_b_pos.resize(big_cap)
	_b_vel.resize(big_cap)
	_b_ang.resize(big_cap)
	_b_size.resize(big_cap)
	_b_life.resize(big_cap)
	_b_fy.resize(big_cap)
	_b_rot.resize(big_cap)
	_b_col.resize(big_cap)
	for i in big_cap:
		_b_life[i] = -1.0
		_b_rot[i] = Basis.IDENTITY
		_b_col[i] = Color.WHITE
		_b_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0, -1000, 0)))


func _cube() -> Mesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	return bm


func _pool(cap: int, mesh: Mesh, mat: ShaderMaterial, nm: String) -> Pool:
	var p := Pool.new()
	var pages := maxi(1, (cap + PAGE - 1) / PAGE)
	# 最后一页只分配实际余量，避免低档 48 / 130 都被悄悄向上取整到 256。
	p.cap = cap
	p.expires.resize(pages)
	# 先在局部数组填好空槽再交给池，避免跨对象逐项写回时触发整份缓冲的写时复制。
	var initial := PackedFloat32Array()
	initial.resize(p.cap * F)
	for i in p.cap:
		initial[i * F + 7] = 0.0      # 大小 0 = 空位
		initial[i * F + 3] = -1.0e6
	p.buf = initial
	for i in pages:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = mini(PAGE, cap - i * PAGE)
		mm.buffer = p.page(i)
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s%d" % [nm, i]
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3.ZERO, Vector3.ONE)
		mi.visible = false
		add_child(mi)
		p.mms.append(mm)
		p.mis.append(mi)
		p.lo.append(Vector3(INF, INF, INF))
		p.hi.append(Vector3(-INF, -INF, -INF))
		p.sent.append(-100)
	return p


## 还活着的碎块（含大块）有多少：扫一遍缓冲，只给自检用
func live_chips() -> int:
	var t := now()
	var n := 0
	for i in chips.cap:
		var o := i * 12
		if chips.buf[o + 7] > 0.0 and chips.buf[o + 3] + chips.buf[o + 8] > t:
			n += 1
	for i in big_cap:
		if _b_life[i] > 0.0:
			n += 1
	return n


func now() -> float:
	return float(Time.get_ticks_usec()) * 1.0e-6 - t_base


static func pack_col(c: Color) -> float:
	return float((clampi(int(c.r * 255.0), 0, 255) << 16) | (clampi(int(c.g * 255.0), 0, 255) << 8) | clampi(int(c.b * 255.0), 0, 255))


## 一块碎块：p0 起点、v0 初速、size 边长（米）、life 秒、fy 落地高、col 固有色、glass 玻璃片
func chip(p0: Vector3, v0: Vector3, size: float, life: float, fy: float, col: Color, glass: bool, spin_seed := -1) -> void:
	# 仅控制碎块旋转，不回写全局随机种子，避免改变玩法侧后续取样。
	if near_only.is_valid() and not bool(near_only.call(p0)):
		return
	var sd := float((spin_seed if spin_seed >= 0 else randi()) & 0xFFFFF) + 1.0
	chips.put(now(), p0, v0, size, life, fy, pack_col(col), -sd if glass else sd, Vector2(v0.x, v0.z).length() * life * 0.7 + size)


## 一团烟：p0 起点、v0 往外散的初速（会很快慢下来）、size 起始直径、life 秒、fy 地面高
func puff(p0: Vector3, v0: Vector3, size: float, life: float, fy: float, col: Color) -> void:
	# 断口落地的扬尘可能直接来自通用演出，需要在池入口一起限距。
	if near_only.is_valid() and not bool(near_only.call(p0)):
		return
	dust.put(now(), p0, v0, size, life, fy, pack_col(col), float(randi() & 0xFFFF), v0.length() * 0.45 + size * 2.0)


## 一块大块（少量真模拟）：初速、边长、颜色
func big(p0: Vector3, v0: Vector3, size: float, col: Color) -> void:
	# 大块额外有逐帧模拟，圈外不占名额。
	if big_cap <= 0 or (near_only.is_valid() and not bool(near_only.call(p0))):
		return
	var i := _b_head
	_b_head = (_b_head + 1) % big_cap
	_b_pos[i] = p0
	_b_vel[i] = v0
	_b_ang[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(2.0, 6.0)
	_b_rot[i] = Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU)
	_b_size[i] = size
	_b_life[i] = big_life
	_b_fy[i] = INF
	_b_col[i] = col
	_b_on = true
	_b_mm.set_instance_color(i, col)


func _process(dt: float) -> void:
	# 没有碎块、烟、大块在动：什么都不用传，计数也没变
	if not _b_on and (chips == null or chips.active.is_empty()) and (dust == null or dust.active.is_empty()):
		return
	_frame += 1
	var t := now()
	for p: Pool in [chips, dust]:
		if p == null or p.active.is_empty():
			continue
		# 仅在最早一页可能过期时检查活跃页，避免每帧复制键数组。
		if t >= p.next_expiry:
			p.next_expiry = INF
			for pg: int in p.active.keys():
				if p.expires[pg] > t:
					p.next_expiry = minf(p.next_expiry, p.expires[pg])
					continue
				(p.mis[pg] as MultiMeshInstance3D).visible = false
				p.active.erase(pg)
				p.dirty.erase(pg)
		var mat: ShaderMaterial = (p.mis[0] as MultiMeshInstance3D).material_override
		mat.set_shader_parameter("t_now", t)
		if p.dirty.is_empty():
			continue
		var t0 := Time.get_ticks_usec()
		var held := 0
		for pg: int in p.dirty:
			# 上一帧刚传过的攒到下一帧，两帧新喷的合成一次。飞行按出生时刻算，晚一帧露面位置照样对
			if lite and _frame - p.sent[pg] < 2:
				held += 1
				continue
			p.sent[pg] = _frame
			var mm: MultiMesh = p.mms[pg]
			RenderingServer.multimesh_set_buffer(mm.get_rid(), p.page(pg))
			var mi: MultiMeshInstance3D = p.mis[pg]
			var lo: Vector3 = p.lo[pg]
			var hi: Vector3 = p.hi[pg]
			mi.custom_aabb = AABB(lo, hi - lo)
			mi.visible = true
		if held == 0:
			p.dirty.clear()
		else:
			for pg: int in p.dirty.keys():
				if p.sent[pg] == _frame:
					p.dirty.erase(pg)
		stats["upload_us"] = int(stats["upload_us"]) + Time.get_ticks_usec() - t0
	if _b_on:
		_step_big(dt)
	stats["chips"] = chips.spawned if chips != null else 0
	stats["dust"] = dust.spawned if dust != null else 0


func _step_big(dt: float) -> void:
	var live := 0
	for i in big_cap:
		var life := _b_life[i]
		if life < 0.0:
			continue
		life -= dt
		_b_life[i] = life
		var s := _b_size[i]
		if life <= 0.0:
			_b_life[i] = -1.0
			_b_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0, -1000, 0)))
			continue
		live += 1
		var p := _b_pos[i]
		var v := _b_vel[i]
		v.y -= 24.0 * dt
		var np := p + v * dt
		# 撞墙：水平方向进了实心 → 水平速度反向打折。停稳的不再往墙里走，不用问
		if absf(v.x) + absf(v.z) > 0.01 and solid_fn.is_valid() and bool(solid_fn.call(Vector3(np.x, p.y, np.z))):
			v.x *= -0.35
			v.z *= -0.35
			np = Vector3(p.x, np.y, p.z)
		var fy := np.y - 50.0
		if floor_fn.is_valid():
			if not lite or _b_fy[i] == INF or (i + _frame) % 3 == 0:
				_b_fy[i] = float(floor_fn.call(np.x, np.z, p.y + s * 0.5))
			fy = _b_fy[i]
		var ang := _b_ang[i]
		if np.y - s * 0.5 < fy:
			np.y = fy + s * 0.5
			if v.y < 0.0:
				v.y = -v.y * 0.28
				v.x *= 0.55
				v.z *= 0.55
				ang *= 0.55
				if absf(v.y) < 1.2:
					v.y = 0.0
		_b_pos[i] = np
		_b_vel[i] = v
		_b_ang[i] = ang
		var rb: Basis = _b_rot[i]
		var al := ang.length()
		if al > 0.01:
			rb = Basis(ang / al, al * dt) * rb
			_b_rot[i] = rb
		var k := s * clampf(life / 0.6, 0.0, 1.0)
		_b_mm.set_instance_transform(i, Transform3D(rb.orthonormalized().scaled(Vector3(k, k * 0.8, k * 0.9)), np))
	# 更新过期状态后再切显隐，暖场的短命样本也不会留下空绘制。
	_b_on = live > 0
	_b_mi.visible = _b_on
	stats["big"] = live


# 独立的一项实例缓冲，和实战页同样按 12 个数读取。不走 chip / puff，避免限距跳过、消耗随机数或改写真实池。
static func draw_sample(at: Vector3, smoke: bool, srgb: bool) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SH_DUST if smoke else SH_DEBRIS
	mat.set_shader_parameter("srgb_in", srgb)
	mat.set_shader_parameter("t_now", 0.05)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = QuadMesh.new() if smoke else BoxMesh.new()
	mm.instance_count = 1
	mm.buffer = PackedFloat32Array([at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.4, 1.0, at.y - 1.0, pack_col(Color.GRAY), 17.0])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(at - Vector3.ONE, Vector3.ONE * 2.0)
	return mi


## 预热：镜头前放几块（着色器头一回要现编）
func warm(at: Vector3) -> void:
	chip(at, Vector3.UP, 0.3, 0.15, at.y - 5.0, Color.GRAY, false)
	chip(at, Vector3.UP, 0.3, 0.15, at.y - 5.0, Color.GRAY, true)
	puff(at, Vector3.ZERO, 0.5, 0.15, at.y - 5.0, Color.GRAY)
	big(at + Vector3.DOWN * 50.0, Vector3.ZERO, 0.2, Color.GRAY)
