extends Node3D
## DK 通用场景破坏 · 世界节点：爆破接口 / 分帧调度 / 结构判定 / 坍塌 / 查询 / 统计。设计和实测数据见 _tasks/destruct_kit/DESIGN.md。
## 关卡怎么接（纽约 scripts/nyc/ny_level.gd、涩谷 scripts/city/ 照这个）：
##   1. 建 Grid、用数据源（dk_src_*.gd）填好；new 一个本节点，设 g / quad_shader / quad_params / floor_fn / solid_fn / color_fn / tier，add_child
##   2. 完整楼网格：每块 add_intact(MeshInstance3D, 带 DK 的材质)（材质用 dk_hide.gdshaderinc；挨打以后才换上，平时不带 discard）
##   3. 关卡实现 dx_city_blast / dx_city_trench（转给 blast / trench）、碰撞查询列打过的走 top_below / bottom_above，再 Destruct.attach(关卡)
## 每一炸主线程同步只做记账（grid.blast：碰到哪些块、划掉承重格点、判坍塌），体素化 / 挖 / 重排 / 上传都排进按离镜头远近分桶的队列，
## 每帧按预算做（PC 2.5 毫秒、手机 1.2 毫秒），近的先做，远处的没人看就一直攒着（一块攒多少炸都只体素化一次、重排一次）。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const Mesher := preload("res://scripts/destruct_kit/dk_mesher.gd")
const Render := preload("res://scripts/destruct_kit/dk_render.gd")
const Debris := preload("res://scripts/destruct_kit/dk_debris.gd")

const BUCKETS := 32
const BUCKET_M := 24.0
const TH_LAYER := 0.5          # 一层（8 米）承重格点剩不到一半 → 这层以上整段塌
const SHAKE_T := 0.35
const FALL_TILT := 0.22        # 塌的时候往弱的那边歪多少（弧度）
const M_COL7 := 0x0080808080808080 | (1 << 63)    # X 字里 x = 7 那一列（0x8080…80 超出有符号 64 位的字面量范围）

# ---------- 关卡给 ----------
var g: Grid
var quad_shader: Shader
var quad_params := {}
var floor_fn := Callable()     # (x, z, y) -> 脚下多高（大块碎块弹跳用；会触发体素化，只给少量物理块用）
var ground_fn := Callable()    # (x, z) -> 地面多高（碎块 / 烟落地用：便宜、不碰体素）
var solid_fn := Callable()     # (Vector3) -> bool（大块撞墙）
var color_fn := Callable()     # (部件号) -> Color（a < 0.5 = 玻璃）
var dust_col := Color(0.80, 0.76, 0.70)
## 档位：0 PC、1 手机原生、2 手机网页
var tier := 0
## 碎块寿命（秒，最小 / 最大）、CPU 大块寿命：涩谷要「碎块 1 秒后消失」（12-09 用户），关卡自己改
var chip_life := Vector2(2.2, 3.4)
var big_life := 7.0
## 循环世界的邻格复制体（见 dk_render.mirrors）：关卡在 add_child 前设
var mirrors: Array[Vector3] = []
var mirror_half := 0.0
var mirror_range := 1400.0
## 循环世界的周期（米，0 = 不循环）：排队远近 / 画面判断按离镜头最近的那份算（镜头在接缝边上看邻格里的楼）
var period := 0.0

## 坍塌演出的钩子（关卡接：瓦砾堆 / 镜头震 / 屋顶上的东西跟着倒 …）：
## collapse_begin = 开塌（anim：有下落动画，下一帧才截断；没有 = 这一帧直接没了），collapse_end = 下落动画放完 / 直接没了那一下
signal collapse_begin(b: int, cut: float, anim: bool)
signal collapse_end(b: int, cut: float)

# ---------- 档位参数（_ready 按 tier 定） ----------
var budget_us := 2500
var chip_cap := 5000
var dust_cap := 900
var big_cap := 24
var chips_per_frame := 260
var debris_dist := 260.0
var dust_dist := 900.0
var anim_dist := 520.0
var max_falls := 3
## 负载系数（1 = 满档、往下收）：稳帧调节（scripts/perf_kit/pk_level.gd）掉帧时往下拧，调度预算 / 碎块 / 烟一起按它打折
var load_k := 1.0
## 看着整帧的花销做事：稳帧套件每帧把帧头时刻写进 frame_t0；这一帧别的脚本已经花了 soft_us 以上 → 调度只做最少的、爆破排到下一帧，
## 免得「技能齐放」和「大片坍塌」撞在同一帧里鼓包。soft_us = 0 = 不看（没接稳帧套件 / 电脑）
var frame_t0 := 0
var soft_us := 0
## 一帧里爆破同步记账最多花这么多微秒：超了的排到后面几帧做（一招犁出三十几炸、十几个人同一帧出招，单帧也不会鼓包）。
## 炸的结果和先后无关（每炸各记各的、联机各端顺序本来就不一样），晚几帧只是晚几帧看到；每帧至少做一炸
var blast_budget_us := 5000

# ---------- 状态 ----------
var _sync_frame := -1
var _sync_spent := 0
var _pend: Array = []          # 排着的爆破 [中心, 半径, 力度, 方向, 静音, 外部种子]
var render: Render
var debris: Debris
var shown := {}
var _buckets: Array = []
var _queued := {}
var _forced := {}
var _cam := Vector3.ZERO
var _cam_bucketed := Vector3(INF, 0, 0)
var _cam_fwd := Vector3.ZERO
var _rebucket_t := 0.0
var _planes: Array[Plane] = []
var _offview: Array = []       # 排到了但不在画面里（离镜头 40 米外）：先放着，镜头转过来 / 走动了再排回去
var _refill: Array = []        # 等着按新的远近重新进桶的块（分帧做）
var _refill_i := 0
var view_cull := true          # 压测对照：--dk-noview = 不看画面、只按远近
var _area := Vector4i.ZERO
var _cols := PackedByteArray()
var _cols_img: Image
var _cols_tex: ImageTexture
var _cols_dirty := false
var _cut := PackedByteArray()
var _cut_img: Image
var _cut_tex: ImageTexture
var _cut_dirty := false
var _intact: Array = []        # [MeshInstance3D, 平时材质, DK 材质, AABB, 换过没]
var _dk_mats: Array = []
var _falls: Array = []
# 联机下落沿用房间时间，动画槽满或追帧只跳过副本，不改变断面。
var room_authority := false
var room_tick := 0
var _room_falls := {}
var _col_pend := {}            # 等着塌的楼 → 断口高（判定在爆破里做，真塌分两帧：先建下落副本、下一帧截断，单帧不超过几毫秒）
var _col_stage: Array = []     # 正在塌的那栋：[楼, 断口, 下落副本（字典，可能空）]
var _op_pow := PackedFloat32Array()
var _op_dir := PackedVector3Array()
var _chip_left := 0
var stats := {"blasts": 0, "hit": 0, "sync_us": 0, "sync_max_us": 0, "frame_us": 0, "frame_max_us": 0, "frames": 0,
	"processed": 0, "meshed": 0, "skipped": 0, "collapses": 0, "collapse_inst": 0, "chips": 0, "backlog_max": 0,
	"grid_us": 0, "grid_max_us": 0, "struct_us": 0, "struct_max_us": 0, "dust_us": 0, "dust_max_us": 0,
	"integ_us": 0, "integ_max_us": 0, "fall_us": 0, "fall_max_us": 0, "cut_us": 0, "cut_max_us": 0, "prep_us": 0, "prep_max_us": 0, "colf_us": 0, "colf_max_us": 0,
	"sched_us": 0, "sched_max_us": 0, "fallt_us": 0, "fallt_max_us": 0, "flush_us": 0, "flush_max_us": 0, "tex_us": 0, "tex_max_us": 0}
var _frame_hist := PackedInt32Array()


func _init() -> void:
	name = "DkWorld"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dk-tier="):
			tier = int(a.get_slice("=", 1))       # 压测 / 对照：在电脑上按手机档的参数跑
		elif a == "--dk-noview":
			view_cull = false
	var budget_arg := -1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dk-budget="):
			budget_arg = int(a.get_slice("=", 1))  # 对照：每帧预算（微秒）
	match tier:
		0:
			blast_budget_us = 5000
			budget_us = 1500            # 12-10 压测：2500 → 1500 帧快 0.5 ms，近处积压照样清空
			chip_cap = 5000
			dust_cap = 1024
			big_cap = 24
			chips_per_frame = 260
			debris_dist = 300.0
			max_falls = 3
		1:
			blast_budget_us = 3000
			budget_us = 1400
			chip_cap = 1500
			dust_cap = 512
			big_cap = 10
			chips_per_frame = 90
			debris_dist = 200.0
			max_falls = 2
		_:
			blast_budget_us = 2500
			budget_us = 1200
			chip_cap = 500
			dust_cap = 256
			big_cap = 6
			chips_per_frame = 40
			debris_dist = 160.0
			max_falls = 1
	if budget_arg > 0:
		budget_us = budget_arg
	for i in BUCKETS:
		_buckets.append([])
	_area = Vector4i(int(floor(float(g.r_x0) / Grid.CS)), int(floor(float(g.r_z0) / Grid.CS)), 0, 0)
	_area.z = int(ceil(float(g.r_x0 + g.r_w) / Grid.CS)) - _area.x
	_area.w = int(ceil(float(g.r_z0 + g.r_h) / Grid.CS)) - _area.y
	_cols.resize(_area.z * 2 * _area.w * 4)
	_cols_img = Image.create_from_data(_area.z * 2, _area.w, false, Image.FORMAT_RGBA8, _cols)
	_cols_tex = ImageTexture.create_from_image(_cols_img)
	var nb := g.b_top.size()
	var rows := maxi(1, (nb + 255) / 256)
	_cut.resize(256 * rows * 4)
	_cut.fill(255)
	_cut_img = Image.create_from_data(256, rows, false, Image.FORMAT_RGBA8, _cut)
	_cut_tex = ImageTexture.create_from_image(_cut_img)
	render = Render.new()
	render.shader = quad_shader
	render.common = quad_params
	render.cast_shadow = tier == 0
	render.mirrors = mirrors
	render.mirror_half = mirror_half
	render.mirror_range = mirror_range
	if tier != 0:
		render.pool_counts = {4: 320, 16: 192, 64: 32, 256: 8}
	# 坍塌快照的 MultiMesh 池：按同时下落几栋给（电脑 3 栋大楼要的多；网页省显存）
	match tier:
		0:
			render.mm_pool_counts = {4: 48, 16: 32, 64: 12, 256: 4}
		2:
			render.mm_pool_counts = {4: 16, 16: 12, 64: 4, 256: 1}
	add_child(render)
	render.prealloc()
	debris = Debris.new()
	debris.floor_fn = floor_fn
	debris.solid_fn = solid_fn
	add_child(debris)
	debris.setup(chip_cap, dust_cap, big_cap, bool(quad_params.get("srgb_in", true)))
	debris.big_life = big_life
	g.log_rem = true


## 完整楼网格的一块：mat_dk = 同一套画法的 DK 变体（带 dk_hide）。这块里第一次有块换成体素 / 有楼塌，才把材质换过去
func add_intact(mi: MeshInstance3D, mat_dk: ShaderMaterial) -> void:
	_bind(mat_dk)
	var ab := mi.get_aabb()
	ab = mi.global_transform * ab if mi.is_inside_tree() else ab
	_intact.append([mi, mi.material_override, mat_dk, ab, false])


func _bind(m: ShaderMaterial) -> void:
	if _dk_mats.has(m):
		return
	_dk_mats.append(m)
	m.set_shader_parameter("dk_on", true)
	m.set_shader_parameter("dk_cols", _cols_tex)
	m.set_shader_parameter("dk_cut", _cut_tex)
	m.set_shader_parameter("dk_area", _area)
	m.set_shader_parameter("dk_cymin", g.cy_min)


func _swap_intact(x0: float, z0: float, x1: float, z1: float) -> void:
	for e: Array in _intact:
		if bool(e[4]):
			continue
		var ab: AABB = e[3]
		if ab.position.x > x1 or ab.end.x < x0 or ab.position.z > z1 or ab.end.z < z0:
			continue
		e[4] = true
		(e[0] as MeshInstance3D).material_override = e[2]


# ---------- 爆破 ----------

## 球形爆破（本机 / 联机同步来的都走这里，结果和先后无关）。返回打没打到能拆的楼（排到后面几帧的按「那儿有没有楼」先答）
# 低断面可覆盖排队中的高断面，同房重连的旧断面不能重复播。
func room_cut(b: int, cut: float, fall: Array) -> void:
	if not room_authority or cut >= g.b_cut[b] or cut >= float(_col_pend.get(b, 1.0e9)):
		return
	if not _col_stage.is_empty() and _col_stage[0] == b and float(_col_stage[1]) <= cut:
		return
	_col_pend[b] = cut
	_room_falls[b] = fall


func blast(c: Vector3, r: float, power := 1.0, dir := Vector3.ZERO, quiet := false, visual_seed := -1) -> bool:
	# 本地演出无外部种子，禁止它额外改变房间楼体。
	if room_authority and visual_seed < 0:
		return false
	var fr := Engine.get_process_frames()
	if fr != _sync_frame:
		_sync_frame = fr
		_sync_spent = 0
	# 新帧预算恢复时也不能让后来的权威爆点抢在已排队操作之前。旧本机入口保留原调度。
	if _sync_spent >= blast_budget_us or _late() or (visual_seed >= 0 and not _pend.is_empty()):
		_pend.append([c, r, power, dir, quiet, visual_seed])
		stats["deferred"] = int(stats.get("deferred", 0)) + 1
		return _near_bld(c, r)
	return _blast_now(c, r, power, dir, quiet, visual_seed)


func _late() -> bool:
	return soft_us > 0 and Time.get_ticks_usec() - frame_t0 > soft_us


## 爆点附近有没有能拆的楼（五个点粗看，便宜）
func _near_bld(c: Vector3, r: float) -> bool:
	for o: Vector3 in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		var p := g.part_at(c.x + o.x * 0.7, c.z + o.z * 0.7)
		if p > 0 and c.y + r > g.p_base[p] and c.y - r < g.p_top[p]:
			return true
	return false


## 上一帧排下来的爆破：这一帧的同步预算里接着做（每帧至少一炸）
func _drain_blasts() -> void:
	var fr := Engine.get_process_frames()
	if fr != _sync_frame:
		_sync_frame = fr
		_sync_spent = 0
	var n := 0
	while n < _pend.size() and (n == 0 or (_sync_spent < blast_budget_us and not _late())):
		var e: Array = _pend[n]
		n += 1
		_blast_now(e[0], e[1], e[2], e[3], e[4], e[5])
	_pend = _pend.slice(n)


func blasts_pending() -> int:
	return _pend.size()


func _blast_now(c: Vector3, r: float, power: float, dir: Vector3, quiet: bool, visual_seed: int) -> bool:
	var t0 := Time.get_ticks_usec()
	stats["blasts"] = int(stats["blasts"]) + 1
	var res := g.blast(c, r, visual_seed)
	_acc("grid", t0)
	var keys: PackedInt64Array = res["keys"]
	if keys.is_empty():
		_sync_done(t0)
		return false
	stats["hit"] = int(stats["hit"]) + 1
	var oid: int = res["op"]
	if oid >= _op_pow.size():
		_op_pow.resize(oid + 1)
		_op_dir.resize(oid + 1)
	_op_pow[oid] = power
	_op_dir[oid] = dir
	var cam := _cam_pos()
	var d := cam.distance_to(_img(c))
	for k in keys:
		_enqueue(k, 1, d)
	var blds: Dictionary = res["blds"]
	# 权威重放只挖视觉洞，不能由本地结构判定再触发一轮倒楼和邻楼连锁。
	if visual_seed < 0 and not blds.is_empty():
		var t1 := Time.get_ticks_usec()
		_structure(blds)
		_acc("struct", t1)
	if not quiet and d < dust_dist:
		var t2 := Time.get_ticks_usec()
		_dust_burst(c, r, d)
		_acc("dust", t2)
	_sync_done(t0)
	return true


func _acc(nm: String, t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	stats[nm + "_us"] = int(stats[nm + "_us"]) + us
	stats[nm + "_max_us"] = maxi(int(stats[nm + "_max_us"]), us)


func _sync_done(t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	_sync_spent += us
	stats["sync_us"] = int(stats["sync_us"]) + us
	stats["sync_max_us"] = maxi(int(stats["sync_max_us"]), us)


## 沿线犁一道沟：拆成一串小爆破（同 Destruct._trench_plan 的分段）
func trench(a: Vector3, b: Vector3, width: float, power := 1.0) -> void:
	var dv := b - a
	var ln := minf(dv.length(), 60.0)
	if ln < 0.5:
		blast(a, width * 0.5, power)
		return
	var dn := dv / dv.length()
	var r := clampf(width * 0.5, 1.2, 4.0)
	var n := clampi(int(ceilf(ln / maxf(r * 1.1, 1.6))) + 1, 2, 36)
	for i in n:
		blast(a + dn * (ln * float(i) / float(n - 1)), r, power, dn, i % 2 == 1)


func _dust_burst(c: Vector3, r: float, d: float) -> void:
	var n := clampi(int(r * (2.2 if tier == 0 else 1.2) * load_k), 2, 18)
	if d > 300.0:
		n = maxi(2, n / 3)
	var fy := c.y - r
	if ground_fn.is_valid():
		fy = maxf(fy, float(ground_fn.call(c.x, c.z)))
	for i in n:
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.8), randf_range(-1, 1)).normalized()
		debris.puff(c + dir * r * 0.4, dir * r * randf_range(1.4, 2.6), r * randf_range(0.45, 0.8), randf_range(1.4, 2.4), fy, dust_col)


# ---------- 调度 ----------

func _cam_pos() -> Vector3:
	var vp := get_viewport()
	if vp != null:
		var c := vp.get_camera_3d()
		if c != null:
			_cam = c.global_position
	return _cam


func _bucket(d: float) -> int:
	return clampi(int(d / BUCKET_M), 0, BUCKETS - 1)


func _chunk_center(k: int) -> Vector3:
	return _img(Vector3(float(Grid.kx(k)) + 0.5, float(Grid.ky(k)) + 0.5, float(Grid.kz(k)) + 0.5) * Grid.CS)


## 循环世界：p 离镜头最近的那份
func _img(p: Vector3) -> Vector3:
	if period <= 0.0:
		return p
	return Vector3(p.x - period * roundf((p.x - _cam.x) / period), p.y, p.z - period * roundf((p.z - _cam.z) / period))


## flags：1 要补挖（有新操作）/ 2 只要重排（邻块变了）
func _enqueue(k: int, flags: int, d := -1.0) -> void:
	var old := int(_queued.get(k, 0))
	_queued[k] = old | flags
	if old != 0:
		return
	if d < 0.0:
		d = _cam.distance_to(_chunk_center(k))
	(_buckets[_bucket(d)] as Array).append(k)


func backlog() -> int:
	return _queued.size() + _pend.size()


## 画面里（含 40 米内）还没做的块
func backlog_view() -> int:
	var n := 0
	for i in BUCKETS:
		n += (_buckets[i] as Array).size()
	return n + _refill.size() - _refill_i


## 离镜头 within 米以内还没做的块（按桶算，桶宽 24 米）
func backlog_near(within := 144.0) -> int:
	var n := 0
	for i in mini(BUCKETS, int(ceil(within / BUCKET_M))):
		n += (_buckets[i] as Array).size()
	return n


func _process(dt: float) -> void:
	if not _pend.is_empty():
		_drain_blasts()
	var t0 := Time.get_ticks_usec()
	var bus := int(float(budget_us) * load_k)
	if soft_us > 0:
		bus = clampi(soft_us - (t0 - frame_t0), mini(bus, 400), bus)
	var cam := _cam_pos()
	var c3 := get_viewport().get_camera_3d() if get_viewport() != null else null
	if c3 != null and view_cull:
		_planes = c3.get_frustum()
	_rebucket_t -= dt
	if _rebucket_t <= 0.0 and not _queued.is_empty():
		_rebucket_t = 0.25
		var fwd := -c3.global_basis.z if c3 != null else Vector3.FORWARD
		if cam.distance_to(_cam_bucketed) > 20.0:
			_rebucket(cam)
			_cam_fwd = fwd
		elif fwd.dot(_cam_fwd) < 0.94 and not _offview.is_empty():
			# 镜头转了 20° 以上：画面外攒着的排回去（按远近）
			_cam_fwd = fwd
			_refill.append_array(_offview)
			_offview.clear()
	_chip_left = int(float(chips_per_frame) * load_k)
	var deadline := t0 + bus
	# 坍塌那一步先做、占这一帧的预算
	var tcol := Time.get_ticks_usec()
	_tick_collapse()
	_acc("colf", tcol)
	# 分帧重新进桶（一帧最多 1/5 预算）
	if _refill_i < _refill.size():
		var rd := t0 + bus / 5
		while _refill_i < _refill.size() and Time.get_ticks_usec() < rd:
			var rk: int = _refill[_refill_i]
			_refill_i += 1
			if _queued.has(rk):
				(_buckets[_bucket(cam.distance_to(_chunk_center(rk)))] as Array).append(rk)
		if _refill_i >= _refill.size():
			_refill.clear()
			_refill_i = 0
	var tsch := Time.get_ticks_usec()
	for bi in BUCKETS:
		var arr: Array = _buckets[bi]
		while not arr.is_empty():
			if Time.get_ticks_usec() >= deadline:
				break
			var k: int = arr.pop_back()
			var fl := int(_queued.get(k, 0))
			if fl == 0:
				continue
			if bi >= 2 and not _planes.is_empty() and not _in_view(k):
				_offview.append(k)
				continue
			_queued.erase(k)
			_work(k, fl, cam)
		if Time.get_ticks_usec() >= deadline:
			break
	_acc("sched", tsch)
	# 真实楼况先用原有预算。临时网格复用本帧剩余时间，碰撞放行不等待重排。
	if _ram_grid != null and not _ram_dirty.is_empty():
		_ram_draw(deadline)
	var tft := Time.get_ticks_usec()
	_tick_falls(dt)
	_acc("fallt", tft)
	var tfl := Time.get_ticks_usec()
	render.flush()
	_acc("flush", tfl)
	var ttx := Time.get_ticks_usec()
	if _cols_dirty:
		_cols_dirty = false
		_cols_img.set_data(_area.z * 2, _area.w, false, Image.FORMAT_RGBA8, _cols)
		_cols_tex.update(_cols_img)
	if _cut_dirty:
		_cut_dirty = false
		_cut_img.set_data(256, _cut.size() / 1024, false, Image.FORMAT_RGBA8, _cut)
		_cut_tex.update(_cut_img)
	_acc("tex", ttx)
	var us := Time.get_ticks_usec() - t0
	stats["frame_us"] = int(stats["frame_us"]) + us
	stats["frame_max_us"] = maxi(int(stats["frame_max_us"]), us)
	stats["frames"] = int(stats["frames"]) + 1
	stats["backlog_max"] = maxi(int(stats["backlog_max"]), _queued.size())
	if _frame_hist.size() < 40000:      # 只给压测取分位数：十来分钟的量就够，不一直涨
		_frame_hist.append(us)


## 走动了 20 米：所有排着的按新远近重新进桶（分帧，见 _process）
func _rebucket(cam: Vector3) -> void:
	_cam_bucketed = cam
	for i in BUCKETS:
		(_buckets[i] as Array).clear()
	_offview.clear()
	_refill = _queued.keys()
	_refill_i = 0


## 块（外接球 7 米 + 余量 6 米）在不在视锥里
func _in_view(k: int) -> bool:
	var c := _chunk_center(k)
	for pl: Plane in _planes:
		if pl.distance_to(c) > 13.0:
			return false
	return true


func _work(k: int, flags: int, cam: Vector3) -> void:
	stats["processed"] = int(stats["processed"]) + 1
	var a := g.ensure(k)
	if not g.rem_log.is_empty():
		_chips_from_log(cam)
		g.rem_log.clear()
	if a.is_empty():
		return
	# 画面变没变看 vis_dirty（碰撞 / 落脚查询也会先挖，那时 last_removed 已经归零了）
	var dv: Variant = g.vis_dirty.get(k)
	if dv != null:
		g.vis_dirty.erase(k)
	var was := shown.has(k)
	var force := _forced.has(k)
	if dv == null and not force and (flags & 2) == 0:
		# 挖了个空（球只扫到楼里的空气 / 别人已经排过）：画面没变
		stats["skipped"] = int(stats["skipped"]) + 1
		return
	_forced.erase(k)
	var rl := 0
	var ro := 0
	if dv != null:
		rl = (dv as PackedInt64Array)[0]
		ro = (dv as PackedInt64Array)[1]
	# 真实块更新后不再使用之前捕获的表面，未到期的预览按最新楼况重画。
	if _ram_grid != null and g.ram_cells.has(k):
		_ram_restore.erase(k)
		_ram_dirty[k] = true
	render.set_chunk(k, Mesher.mesh(g, k, shown))
	stats["meshed"] = int(stats["meshed"]) + 1
	var cx := Grid.kx(k)
	var cy := Grid.ky(k)
	var cz := Grid.kz(k)
	if not was:
		shown[k] = true
		_set_col(cx, cy, cz, true)
		_swap_intact(float(cx) * Grid.CS, float(cz) * Grid.CS, float(cx + 1) * Grid.CS, float(cz + 1) * Grid.CS)
	# 邻块要不要重排：只看贴着它的那一面动没动。新显示的块不用全通知 —— 邻块对着它画的封口 = 它自己现在画的那面（同位置同种类），
	# 只有挖到了交界那一层才过时；坍塌截断（force）整块变了，六个邻块都重排
	if force:
		for nk: int in [Grid.key(cx + 1, cy, cz), Grid.key(cx - 1, cy, cz), Grid.key(cx, cy + 1, cz), Grid.key(cx, cy - 1, cz), Grid.key(cx, cy, cz + 1), Grid.key(cx, cy, cz - 1)]:
			_nb_dirty(nk)
	elif dv != null:
		if rl & 0x80:
			_nb_dirty(Grid.key(cx, cy + 1, cz))
		if rl & 0x01:
			_nb_dirty(Grid.key(cx, cy - 1, cz))
		if (ro >> 56) & 0xFF:
			_nb_dirty(Grid.key(cx, cy, cz + 1))
		if ro & 0xFF:
			_nb_dirty(Grid.key(cx, cy, cz - 1))
		if ro & M_COL7:
			_nb_dirty(Grid.key(cx + 1, cy, cz))
		if ro & 0x0101010101010101:
			_nb_dirty(Grid.key(cx - 1, cy, cz))


func _nb_dirty(nk: int) -> void:
	if shown.has(nk):
		_enqueue(nk, 2)


func _set_col(cx: int, cy: int, cz: int, on: bool) -> void:
	var ci := cx - _area.x
	var cj := cz - _area.y
	var L := cy - g.cy_min
	if ci < 0 or cj < 0 or ci >= _area.z or cj >= _area.w or L < 0 or L >= 64:
		return
	var o := (cj * _area.z * 2 + ci * 2 + (L >> 5)) * 4 + ((L >> 3) & 3)
	var v := _cols[o]
	_cols[o] = (v | (1 << (L & 7))) if on else (v & ~(1 << (L & 7)))
	_cols_dirty = true


## 真挖掉的体素里抽一些飞成碎块（离镜头远的不飞；每帧有上限，多了按步长抽）。rem_log 一组四个：[块号, 层, 挖掉的 X 字, 操作号]
func _chips_from_log(cam: Vector3) -> void:
	if _chip_left <= 0:
		return
	var lg := g.rem_log
	var total := 0
	var i := 0
	while i < lg.size():
		total += Grid.pop64(lg[i + 2])
		i += 4
	if total == 0:
		return
	stats["chips"] = int(stats["chips"]) + total
	var want := mini(_chip_left, maxi(2, total / 3))
	var step := maxf(float(total) / float(want), 1.0)
	var acc := randf() * step
	var idx := 0
	var k_last := -1
	var org := Vector3.ZERO
	var far := false
	var fy := 0.0
	i = 0
	while i < lg.size() and _chip_left > 0:
		var kk: int = lg[i]
		if kk != k_last:
			k_last = kk
			org = Vector3(float(Grid.kx(kk)), float(Grid.ky(kk)), float(Grid.kz(kk))) * Grid.CS
			far = org.distance_to(cam) > debris_dist
			fy = float(ground_fn.call(org.x + 4.0, org.z + 4.0)) if ground_fn.is_valid() else org.y - 30.0
		if far:
			i += 4
			continue
		var y: int = lg[i + 1]
		var m: int = lg[i + 2]
		var op: int = lg[i + 3]
		var oc := g.op_c[op]
		var pw := _op_pow[op] if op < _op_pow.size() else 1.0
		var od := _op_dir[op] if op < _op_dir.size() else Vector3.ZERO
		while m != 0 and _chip_left > 0:
			var bit := 0
			var mm := m
			# 最低位的 1
			var lo32 := mm & 0xFFFFFFFF
			if lo32 != 0:
				var b8 := lo32 & 0xFF
				var sh := 0
				while b8 == 0:
					sh += 8
					b8 = (lo32 >> sh) & 0xFF
				bit = sh + Grid.CTZ8[b8]
			else:
				var hi32 := (mm >> 32) & 0xFFFFFFFF
				var b8h := hi32 & 0xFF
				var shh := 0
				while b8h == 0:
					shh += 8
					b8h = (hi32 >> shh) & 0xFF
				bit = 32 + shh + Grid.CTZ8[b8h]
			m &= m - 1
			idx += 1
			if float(idx) < acc:
				continue
			acc += step
			_chip_left -= 1
			var p := org + Vector3(float(bit & 7) + 0.5, float(y) + 0.5, float(bit >> 3) + 0.5)
			var out := p - oc
			var ol := out.length()
			var dn := (out / ol) if ol > 0.01 else Vector3.UP
			var v := dn * randf_range(5.0, 11.0) * pw + Vector3(0.0, randf_range(2.0, 7.0), 0.0) + od * 6.0
			var part := g.part_at(p.x, p.z)
			var col := Color(0.62, 0.6, 0.58)
			if color_fn.is_valid():
				col = color_fn.call(part)
			var glass := col.a < 0.5
			if glass and SfxLib.since("brk_glass") > 160:
				SfxLib.play_at("brk_glass", _img(p), -8.0, randf_range(0.92, 1.1), 16.0, 110.0)
			col.a = 1.0
			debris.chip(p, v, randf_range(0.35, 0.95) * (0.8 if glass else 1.0), randf_range(chip_life.x, chip_life.y), minf(fy, p.y - 0.4), col, glass)
		i += 4


# ---------- 结构 / 坍塌 ----------

func _structure(blds: Dictionary) -> void:
	for b: int in blds:
		var lowest := 1 << 20
		var ti := Time.get_ticks_usec()
		for cy: int in (blds[b] as Dictionary):
			if g.integrity(b, cy) < TH_LAYER:
				lowest = mini(lowest, cy)
		_acc("integ", ti)
		if lowest == 1 << 20:
			continue
		var cut := float(lowest) * Grid.CS
		if cut >= g.b_cut[b] - 0.01:
			continue
		_col_pend[b] = minf(float(_col_pend.get(b, 1.0e9)), cut)


## 每帧最多走一步：第一步（有动画的）建下落副本，下一帧第二步截断；没动画的一步做完
func _tick_collapse() -> void:
	if not _col_stage.is_empty():
		_collapse_cut(_col_stage[0], _col_stage[1], _col_stage[2])
		_col_stage = []
		return
	if _col_pend.is_empty():
		return
	var b: int = _col_pend.keys()[0]
	var cut: float = _col_pend[b]
	if cut >= g.b_cut[b] - 0.01:
		_col_pend.erase(b)
		return
	# 先分帧把这栋楼的列信息建好（截断那一帧就只剩删块），大楼晚个十几帧才倒（2026-12-14 DK-02）
	var tp := Time.get_ticks_usec()
	var ready := g.prep_cols(b, maxi(300, budget_us * 3 / 5))
	_acc("prep", tp)
	if not ready:
		return
	_col_pend.erase(b)
	var x0 := float(g.b_rect[b * 4])
	var z0 := float(g.b_rect[b * 4 + 1])
	var x1 := float(g.b_rect[b * 4 + 2]) + 1.0
	var z1 := float(g.b_rect[b * 4 + 3]) + 1.0
	var top := minf(g.b_top[b], g.b_cut[b])
	var bc := Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
	var cam := _cam_pos() - (_img(bc) - bc)
	var near_d := Vector2(clampf(cam.x, x0, x1) - cam.x, clampf(cam.z, z0, z1) - cam.z).length()
	var anim := top - cut > 3.0 and near_d < anim_dist and _live_falls() < max_falls
	# 等待切块准备期间服务端可能已落地，此时省略过期的下落和音效。
	var from_room: Array = _room_falls.get(b, [])
	_room_falls.erase(b)
	if room_authority:
		anim = anim and not from_room.is_empty() and room_tick < int(from_room[5])
		if anim:
			top = cut + float(from_room[6])
	stats["collapses"] = int(stats["collapses"]) + 1
	if (not room_authority or anim) and SfxLib.since("brk_collapse") > 300:
		SfxLib.play_at("brk_collapse", _img(bc) + Vector3.UP * cut, 0.0, randf_range(0.9, 1.05), 35.0, 260.0)
	if anim:
		var tf := Time.get_ticks_usec()
		var fall := _make_fall(b, cut, x0, z0, x1, z1, top, from_room[7] if room_authority else Vector2.ZERO)
		if room_authority:
			fall["room_start"] = int(from_room[4])
			fall["room_end"] = int(from_room[5])
		_acc("fall", tf)
		_col_stage = [b, cut, fall]
		collapse_begin.emit(b, cut, true)
		return
	stats["collapse_inst"] = int(stats["collapse_inst"]) + 1
	collapse_begin.emit(b, cut, false)
	_collapse_cut(b, cut, {})
	collapse_end.emit(b, cut)


func _collapse_cut(b: int, cut: float, fall: Dictionary) -> void:
	var x0 := float(g.b_rect[b * 4])
	var z0 := float(g.b_rect[b * 4 + 1])
	var x1 := float(g.b_rect[b * 4 + 2]) + 1.0
	var z1 := float(g.b_rect[b * 4 + 3]) + 1.0
	var bc := Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
	var cam := _cam_pos() - (_img(bc) - bc)
	var near_d := Vector2(clampf(cam.x, x0, x1) - cam.x, clampf(cam.z, z0, z1) - cam.z).length()
	var tc := Time.get_ticks_usec()
	var redo := g.set_cut(b, cut)
	_acc("cut", tc)
	for k in redo:
		_forced[k] = true
		_enqueue(k, 1)
	_swap_intact(x0, z0, x1, z1)
	var q := clampi(int(round((cut + 64.0) * 4.0)), 0, 65534)
	_cut[b * 4] = q & 0xFF
	_cut[b * 4 + 1] = (q >> 8) & 0xFF
	_cut_dirty = true
	if not fall.is_empty():
		_falls.append(fall)
	elif near_d < dust_dist and not room_authority:
		# 远处 / 槽满：直接没了，断口一圈烟
		_ring_dust(x0, z0, x1, z1, cut, 10 if tier == 0 else 5)


## 楼 b 正在播的下落动画：{} = 没有；有 = {"xf" 这一帧的变换（绕断口转 + 往下掉）, "t", "dur", "cut"}（关卡拿去让屋顶上的东西跟着倒）
func fall_state(b: int) -> Dictionary:
	for f: Dictionary in _falls:
		if int(f["b"]) == b:
			return {"xf": f.get("xf", Transform3D.IDENTITY), "t": f["t"], "dur": f["dur"], "cut": f["cut"]}
	if not _col_stage.is_empty() and int(_col_stage[0]) == b:
		var f2: Dictionary = _col_stage[2]
		return {"xf": Transform3D.IDENTITY, "t": 0.0, "dur": f2["dur"], "cut": f2["cut"]}
	return {}


func _live_falls() -> int:
	return _falls.size() + (1 if not _col_stage.is_empty() else 0)


## 等着塌 / 正在塌（截断还没做）的楼数
func collapses_pending() -> int:
	return _col_pend.size() + (1 if not _col_stage.is_empty() else 0)


func _make_fall(b: int, cut: float, x0: float, z0: float, x1: float, z1: float, top: float, room_dir := Vector2.ZERO) -> Dictionary:
	var nodes: Array = []
	var mats: Array = []
	var rect := Rect2(x0, z0, x1 - x0, z1 - z0)
	var big_ab := AABB(Vector3(x0 - 80.0, cut - 400.0, z0 - 80.0), Vector3(x1 - x0 + 160.0, top - cut + 500.0, z1 - z0 + 160.0))
	for snap: Array in render.snapshot(rect, cut):
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = snap[0]
		var m := ShaderMaterial.new()
		m.shader = quad_shader
		for u: String in quad_params:
			m.set_shader_parameter(u, quad_params[u])
		m.set_shader_parameter("dk_quads", snap[1])
		m.set_shader_parameter("dk_org", snap[2])
		m.set_shader_parameter("dk_fall_on", true)
		m.set_shader_parameter("dk_fall_rect", Vector4(x0, z0, x1 - 1.0, z1 - 1.0))
		m.set_shader_parameter("dk_fall_cut", cut)
		mmi.material_override = m
		mmi.custom_aabb = big_ab
		mmi.set_meta("dk_tex", [snap[1], snap[3]])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		nodes.append(mmi)
		mats.append(m)
	var tn := Time.get_ticks_usec()
	for e: Array in _intact:
		var ab: AABB = e[3]
		if ab.position.x > x1 or ab.end.x < x0 or ab.position.z > z1 or ab.end.z < z0 or ab.end.y < cut:
			continue
		var src: MeshInstance3D = e[0]
		var c := MeshInstance3D.new()
		c.mesh = src.mesh
		var m2: ShaderMaterial = (e[2] as ShaderMaterial).duplicate()
		m2.set_shader_parameter("dk_fall_on", true)
		m2.set_shader_parameter("dk_fall_bld", b)
		m2.set_shader_parameter("dk_fall_cut", cut)
		c.material_override = m2
		c.custom_aabb = big_ab
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		nodes.append(c)
		mats.append(m2)
	render.stats["fall_intact_us"] = int(render.stats.get("fall_intact_us", 0)) + Time.get_ticks_usec() - tn
	var h := top - cut
	var dur := clampf(1.8 + h / 70.0, 2.2, 5.0)
	# 本地一米孔洞的形状会受预算影响，下落方向必须采用承重层提供的值。
	var wd := room_dir if room_authority else g.weak_dir(b, int(floor(cut / Grid.CS)))
	if wd == Vector2.ZERO:
		wd = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var axis := Vector3.UP.cross(Vector3(wd.x, 0.0, wd.y)).normalized()
	return {"b": b, "cut": cut, "x0": x0, "z0": z0, "x1": x1, "z1": z1, "h": h, "t": 0.0, "dur": dur, "nodes": nodes, "mats": mats,
		"axis": axis, "pivot": Vector3((x0 + x1) * 0.5, cut, (z0 + z1) * 0.5), "acc": 2.0 * (h + 6.0) / ((dur - SHAKE_T) * (dur - SHAKE_T)), "puff_t": 0.0}


func _tick_falls(dt: float) -> void:
	if _falls.is_empty():
		return
	for i in range(_falls.size() - 1, -1, -1):
		var f: Dictionary = _falls[i]
		var t: float = float(f["t"]) + dt
		# 恢复中途下落时从当前房间步开始，落地后仍允许本地瓦砾收尾。
		if f.has("room_start"):
			t = maxf(t, float(f["dur"])) if room_tick >= int(f["room_end"]) else maxf(0.0, (room_tick - int(f["room_start"])) / 20.0)
		f["t"] = t
		var pivot: Vector3 = f["pivot"]
		var xf := Transform3D.IDENTITY
		if t < SHAKE_T:
			xf.origin = Vector3(randf_range(-0.18, 0.18), randf_range(-0.05, 0.05), randf_range(-0.18, 0.18))
		else:
			var u := t - SHAKE_T
			var s := 0.5 * float(f["acc"]) * u * u
			var ang := FALL_TILT * smoothstep(0.0, float(f["dur"]) - SHAKE_T, u)
			var rb := Basis(f["axis"] as Vector3, ang)
			xf = Transform3D(rb, pivot - rb * pivot + Vector3(0.0, -s, 0.0))
		f["xf"] = xf
		for m: ShaderMaterial in (f["mats"] as Array):
			m.set_shader_parameter("dk_fall_xf", xf)
		# 断口一圈：烟 + 碎块往外喷
		var pt: float = float(f["puff_t"]) - dt
		if pt <= 0.0 and t > SHAKE_T * 0.5:
			pt = 0.16 if tier == 0 else 0.3
			_ring_dust(f["x0"], f["z0"], f["x1"], f["z1"], float(f["cut"]), 4 if tier == 0 else 2)
		f["puff_t"] = pt
		if t >= float(f["dur"]):
			for n: Node in (f["nodes"] as Array):
				if n.has_meta("dk_tex"):
					var tr: Array = n.get_meta("dk_tex")
					render.give(tr[0], tr[1])
					var mmi_: MultiMeshInstance3D = n as MultiMeshInstance3D
					render.give_mm(mmi_.multimesh, tr[1])
					mmi_.multimesh = null
				n.queue_free()
			_falls.remove_at(i)
			SfxLib.play_at("brk_debris", _img(Vector3((float(f["x0"]) + float(f["x1"])) * 0.5, float(f["cut"]), (float(f["z0"]) + float(f["z1"])) * 0.5)), -3.0, 0.9, 30.0, 220.0)
			collapse_end.emit(int(f["b"]), float(f["cut"]))


func _ring_dust(x0: float, z0: float, x1: float, z1: float, y: float, n: int) -> void:
	var fy := y
	for i in n:
		var side := randi() % 4
		var t := randf()
		var p := Vector3(lerpf(x0, x1, t), y + randf_range(0.0, 3.0), z0) if side == 0 else (
			Vector3(lerpf(x0, x1, t), y + randf_range(0.0, 3.0), z1) if side == 1 else (
			Vector3(x0, y + randf_range(0.0, 3.0), lerpf(z0, z1, t)) if side == 2 else Vector3(x1, y + randf_range(0.0, 3.0), lerpf(z0, z1, t))))
		var out := Vector3(p.x - (x0 + x1) * 0.5, 0.0, p.z - (z0 + z1) * 0.5).normalized()
		debris.puff(p, out * randf_range(6.0, 14.0) + Vector3.UP * randf_range(0.5, 3.0), randf_range(3.0, 6.5), randf_range(1.8, 3.0), fy, dust_col)
		if _chip_left > 0 and i % 2 == 0:
			var col := Color(0.62, 0.6, 0.58)
			if color_fn.is_valid():
				col = color_fn.call(g.part_at(p.x - out.x, p.z - out.z))
			col.a = 1.0
			debris.chip(p, out * randf_range(5.0, 10.0) + Vector3.UP * randf_range(2.0, 6.0), randf_range(0.5, 1.2), randf_range(chip_life.x * 0.9, chip_life.y * 0.9), fy - 30.0, col, false)
	if big_cap > 0 and randf() < 0.25:
		var pb := Vector3(randf_range(x0, x1), y + 2.0, randf_range(z0, z1))
		var ob := Vector3(pb.x - (x0 + x1) * 0.5, 0.0, pb.z - (z0 + z1) * 0.5).normalized()
		debris.big(pb, ob * randf_range(4.0, 9.0) + Vector3.UP * 4.0, randf_range(1.4, 2.6), Color(0.6, 0.58, 0.56))


# ---------- 查询（碰撞） ----------

# 飞行预览单独体素化少量块。只读共用涩谷栅格，绝不把预测写到原块、操作序列、碎块或承重表。
var _ram_grid: Grid
var _ram_dirty := {}
var _ram_restore := {}
var _ram_tiles := {}
var _ram_mat: ShaderMaterial


func ram_preview(balls: Array[Vector4]) -> void:
	if not room_authority or (balls.is_empty() and _ram_grid == null):
		return
	var cells := {}
	g.ram_columns.clear()
	for ball in balls:
		var c := Vector3(ball.x, ball.y, ball.z)
		var ext := Vector3.ONE * (ball.w + 0.5)
		var lo := Vector3i(((c - ext) / Grid.CS).floor())
		var hi := Vector3i(((c + ext) / Grid.CS).floor())
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.z, hi.z + 1):
				g.ram_columns[Grid.colk(x, z)] = true
				for y in range(lo.y, hi.y + 1):
					var k := Grid.key(x, y, z)
					if not cells.has(k):
						cells[k] = []
					cells[k].append(ball)
	for k: int in g.ram_cells:
		if cells.has(k):
			continue
		_ram_dirty.erase(k)
		if _ram_restore.has(k):
			render.set_chunk(k, _ram_restore[k])
			_set_col(Grid.kx(k), Grid.ky(k), Grid.kz(k), shown.has(k))
			_ram_restore.erase(k)
		if _ram_grid.mat.erase(k):
			_ram_seams(k, cells)
	for k: int in cells:
		if cells[k] != g.ram_cells.get(k):
			_ram_dirty[k] = true
	g.ram_cells = cells
	if balls.is_empty():
		g.ram_local = false
		# 同期间已被正式爆点接管的格子保留正式材质。临时材质独立，避免触发邻格的永久破坏标记。
		for i: int in _ram_tiles:
			var tile: Array = _intact[i]
			if not tile[4] and is_instance_valid(tile[0]) and tile[0].material_override == _ram_mat:
				tile[0].material_override = _ram_tiles[i]
		_ram_tiles.clear()
		_ram_grid = null
		_ram_mat = null
	elif _ram_grid == null:
		_ram_grid = Grid.new()
		_ram_grid.r_x0 = g.r_x0
		_ram_grid.r_z0 = g.r_z0
		_ram_grid.r_w = g.r_w
		_ram_grid.r_h = g.r_h
		_ram_grid.raster = g.raster
		_ram_grid.p_base = g.p_base
		_ram_grid.p_top = g.p_top
		_ram_grid.p_bld = g.p_bld
		_ram_grid.p_floor = g.p_floor


# 新块替换或离开预览时，相邻块曾按完整楼画出的封口也需更新。只排相邻的预览块，避免重排全城。
func _ram_seams(k: int, active: Dictionary) -> void:
	for offset: int in [1, -1, 256, -256, 1048576, -1048576]:
		var other := k + offset
		if active.has(other) and _ram_grid.mat.has(other):
			_ram_dirty[other] = true


func _ram_draw(deadline: int) -> void:
	for k: int in _ram_dirty.keys():
		if Time.get_ticks_usec() >= deadline:
			break
		_ram_dirty.erase(k)
		var cx := Grid.kx(k)
		var cy := Grid.ky(k)
		var cz := Grid.kz(k)
		var ci := _ram_grid._col(cx, cz)
		if not _ram_grid._has_content(ci, cy):
			continue
		# 由真实表面的副本向下挖。复用 DK 的纯位掩码算法，日志和统计均留在短命的预览对象上。
		if not _ram_grid.mat.has(k):
			_ram_seams(k, g.ram_cells)
		_ram_grid.b_cut = g.b_cut
		var a: PackedInt64Array = g.mat[k].duplicate() if g.mat.has(k) else _ram_grid.voxelize(k)
		_ram_grid.mat[k] = a
		for ball: Vector4 in g.ram_cells[k]:
			var c := Vector3(ball.x, ball.y, ball.z)
			_ram_grid.carve(a, k, c, ball.w, Grid.seed_of(c, ball.w))
		if not _ram_restore.has(k):
			_ram_restore[k] = render.chunk_q.get(k, PackedInt32Array())
			_set_col(cx, cy, cz, true)
			for i in _intact.size():
				var tile: Array = _intact[i]
				if tile[4] or _ram_tiles.has(i):
					continue
				var box: AABB = tile[3]
				if box.position.x > (cx + 1) * Grid.CS or box.end.x < cx * Grid.CS \
						or box.position.z > (cz + 1) * Grid.CS or box.end.z < cz * Grid.CS:
					continue
				if _ram_mat == null:
					_ram_mat = tile[2].duplicate() as ShaderMaterial
				_ram_tiles[i] = tile[0].material_override
				tile[0].material_override = _ram_mat
		render.set_chunk(k, Mesher.mesh(_ram_grid, k, _ram_grid.mat))


## 这一列打过 / 塌过没（没有：关卡照旧用自己的盒子碰撞，最快）
func touched(x: float, z: float) -> bool:
	# 只在本机导航的调用栈内让临时洞参与列查询。
	var col := Grid.colk(int(floor(x / Grid.CS)), int(floor(z / Grid.CS)))
	return g.col_dmg.has(col) or (g.ram_local and g.ram_columns.has(col))


## 能拆的楼在 (x, z) 这一格：底面低于 below 的实心最高顶；没有 -INF；这格不归 DK 管 NAN
func top_below(x: float, z: float, below: float) -> float:
	return g.top_below(x, z, below)


func bottom_above(x: float, z: float, above: float) -> float:
	return g.bottom_above(x, z, above)


## 1 实心 / 0 空 / -1 不归 DK 管
func vox(p: Vector3) -> int:
	return g.vox_at(int(floor(p.x)), int(floor(p.y)), int(floor(p.z)))


## 楼 b（DK 楼号）塌到哪了（没塌很大）
func cut_of(b: int) -> float:
	return g.b_cut[b] if b > 0 and b < g.b_cut.size() else 1.0e6


# ---------- 预热 / 统计 ----------

## 着色器预热：镜头前摆一帧（四边形 / 碎块 / 烟 / 完整楼的 DK 变体），几帧后自己删
func warm(at: Vector3) -> void:
	var wm := render.make_warm_mesh()
	(wm.material_override as ShaderMaterial).set_shader_parameter("dk_org", at - Vector3(4.0, 0.0, 4.0))
	add_child(wm)
	debris.warm(at)
	var nodes: Array = [wm]
	if not _intact.is_empty():
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.5, 0.5)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = _intact[0][2]
		mi.position = at
		add_child(mi)
		nodes.append(mi)
		var m2: ShaderMaterial = (_intact[0][2] as ShaderMaterial).duplicate()
		m2.set_shader_parameter("dk_fall_on", true)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = bm
		mi2.material_override = m2
		mi2.position = at
		add_child(mi2)
		nodes.append(mi2)
	get_tree().create_timer(0.4).timeout.connect(func() -> void:
		for n: Node in nodes:
			if is_instance_valid(n):
				n.queue_free())


func reset_stats() -> void:
	for k: String in stats:
		stats[k] = 0
	_frame_hist.clear()


## 这一段时间每帧调度花了多少微秒（给压测取分位数）
func frame_hist() -> PackedInt32Array:
	return _frame_hist


func stats_text() -> String:
	var fr := maxi(int(stats["frames"]), 1)
	var bl := maxi(int(stats["blasts"]), 1)
	return "DK 破坏：炸 %d（中 %d）· 同步 均 %.0f / 最大 %d µs · 调度 均 %.2f / 最大 %.2f ms/帧 · 积压 %d 块 · 显示 %d 块 · 四边形 %d · 区域 %d · 碎块 %d · 塌 %d（动画 %d）" % [
		int(stats["blasts"]), int(stats["hit"]), float(stats["sync_us"]) / float(bl), int(stats["sync_max_us"]),
		float(stats["frame_us"]) / float(fr) / 1000.0, float(stats["frame_max_us"]) / 1000.0, _queued.size(), shown.size(),
		int(render.stats["quads"]), render.regions.size(), int(debris.stats["chips"]), int(stats["collapses"]), int(stats["collapses"]) - int(stats["collapse_inst"])]
