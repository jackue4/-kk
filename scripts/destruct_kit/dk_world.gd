extends Node3D
## DK 通用场景破坏 · 世界节点：爆破接口 / 分帧调度 / 结构判定 / 坍塌 / 查询 / 统计。设计和实测数据见 _tasks/destruct_kit/DESIGN.md。
## 关卡怎么接（纽约 scripts/nyc/ny_level.gd、涩谷 scripts/city/ 照这个）：
##   1. 建 Grid、用数据源（dk_src_*.gd）填好；new 一个本节点，设 g / quad_shader / quad_params / floor_fn / solid_fn / color_fn / tier，add_child
##   2. 完整楼网格：每块 add_intact(MeshInstance3D, 带 DK 的材质)（材质用 dk_hide.gdshaderinc；挨打以后才换上，平时不带 discard）
##   3. 关卡实现 dx_city_blast / dx_city_trench（转给 blast / trench）、碰撞查询列打过的走 top_below / bottom_above，再 Destruct.attach(关卡)
## 每一炸主线程同步只做记账（grid.blast：碰到哪些块、划掉承重格点、判坍塌），体素化 / 挖 / 重排 / 上传都排进按离镜头远近分桶的队列，
## 为限制单帧重排，按画质模块给出的预算做（桌面 1.5、原生手机 1.4、网页或低档 1.2 毫秒），近的先做，远处的没人看就一直攒着（一块攒多少炸都只体素化一次、重排一次）。
## 故意不写 class_name：用 preload 引用。

const Quality := preload("res://scripts/quality.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const SfxLib := preload("res://scripts/sfx.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const Mesher := preload("res://scripts/destruct_kit/dk_mesher.gd")
const Render := preload("res://scripts/destruct_kit/dk_render.gd")
const Debris := preload("res://scripts/destruct_kit/dk_debris.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")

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
# 外部压测预算始终优先。承重列准备时长保持原平台值，避免调画质改变坍塌开始帧。
var _budget_override := -1
var _prep_us := 1500
var compact := false
var budget_us := 2500
# 帧末只凭稳帧档无法推回本帧让给其他脚本的额度。与耗时一起保留最近一次实际调度上限。
var last_budget_us := 0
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
## PF-182：爆破、瓦砾外观、调度、提交共用一本整帧账。false = 退回各管各的老办法，建场时读一次开关。
var ledger := true
## 目标帧时（毫秒），稳帧套件按屏幕和限帧写进来。没接套件时按 60 帧。
var frame_ms := 1000.0 / 60.0
## 弱显卡手机（PF-182）：整帧额度再收一档，近处的洞隔一帧传一次。建场时读一次
var slow := false
## 手机 / 网页：邻面重排等同一炸的新洞挖完再一起做，近处打过的块接着变时两帧合成一次上传。省的都是重复做的，最后的面一样
var batch := false

# ---------- 状态 ----------
# 房间补历史时排队很长，超过这么多就按原额度追，不把重连拖长。
const CATCH_UP := 48
# 排到这么多就不再因为整帧偏忙而一帧只做一炸，否则慢机上百人连打时队列只涨不消。
const RUSH := 6
# 房间里排队的爆点离镜头这么近（米）就排到远处的前面
const PEND_NEAR := 90.0
# 手机上从第几个桶起（96 米外）算远处，积压不多时一帧最多给半份额度
const FAR_BUCKET := 4
const FAR_RUSH := 96
# 邻块变了、只要重排朝着它的那一侧：32 ±x、64 ±y、128 ±z
const SIDE := 32
# 桶里不超过这么多块时才从桶底进出。再长的话，挪整个数组比省下的重排还贵
const FRONT_MAX := 256
var _deco_frame := -1
var _deco_spent := 0
var _blast_avg := 0.0
var _tail_us := 0              # 下落、上传这段收尾近几帧大约花多少，调度先给它留出来
var _col_wait := {}            # 区域号 → 等四边形传上去才藏整墙的块
var _trim_cam := Vector3.INF
var _trim_clear := 0
var _trim_path := 0.0          # 镜头累计走了多少米
var _trim_from := 0.0          # 这一轮从哪个里程开始查的
var _trim_safe := 0.0          # 走到这个里程以前，查过的块都还在保留半径里
var _sync_frame := -1
var _sync_spent := 0
var _pend: Array = []          # 排队时分别保留挖孔种子和碎块种子，避免延后时串用。
var _pend_near := 0            # 前面这么多个是镜头近处的
var _pend_turn := 0
var _cuts := {}                # 显示中的块 → 上次三族各排到第几个（dk_mesher.cuts），高位另记哪几侧的邻块后来换了样子
var _turn := 0
var _work_avg := 0.0
var render: Render
var debris: Debris
var shown := {}
var _buckets: Array = []
var _queued := {}
# 截断强制位随原队位走，不能复用冷块位 4，否则视锥外会被额外挂起。
const FORCE_CUT := 16
# 体素化过但没有操作表的块可能已出队且暂时无面。只有这种空读才需在队列外保留强制要求。
var _cut_wait := {}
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
# 一页 128×64 RGBA8，单次 32 KiB。CPU 按原位序立即写入，GPU 每渲染帧最多更新一页。
const PAGE_BYTES := 32768
var _cols_img := Image.create_empty(128, 64, false, Image.FORMAT_RGBA8)
var _cols_tex := Texture2DArray.new()
var _cols_dirty := {}          # 页号 → 首次变脏的帧号，重复写入不改变排队顺序
var _cols_frame := -1
var _cols_near := -1
var pool_ready := false
var low_memory := false
var shown_cap := 4096
var _slots := PackedInt64Array()
var _scan := 0
var _parked := 0
var _radius := 640.0
var _cut := PackedByteArray()
var _cut_img: Image
var _cut_tex: ImageTexture
var _cut_dirty := false
var _intact: Array = []        # [MeshInstance3D, 平时材质, DK 材质, AABB, 换过没]
var split := false             # 手机：挨过打的楼由分身单独画，整块网格不换材质（两份着色器都要接 dk_split.gdshaderinc）
var _touched := PackedByteArray()      # 楼号 → 挨过打没
var _near_b := {}              # 32 米一格 → 占到这格的楼号
var _dk_mats: Array = []
var _falls: Array = []
# 联机下落沿用房间时间，动画槽满或追帧只跳过副本，不改变断面。
var room_authority := false
var room_tick := 0
var _room_falls := {}
# 固定环容量等于地图有效楼号数。一栋只占一格，等待期间合并最低截面；
# 任何合法的新楼入队时都必有空位，同次爆破的 FIFO 顺序和下落名额不受溢出策略影响。
var _col_pend := PackedInt32Array()
var _col_cut := PackedFloat64Array()
var _col_head := 0
var _col_count := 0
var _col_stage: Array = []     # 正在塌的那栋：[楼, 断口, 下落副本（字典，可能空）]
# 碎块种子只跟随操作槽；权威挖孔种子仍由原入口校验，不能用表现参数绕过判定。
var _op_fx := PackedInt64Array()
var _fx_rng := RandomNumberGenerator.new()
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


# 分档不改物理层的 tier 或下落名额。池容量和邻格复制只在入场时分配，切档时不清理已受损楼体。
func apply_quality() -> void:
	var limits := Quality.dk_limits(tier, mirror_range)
	compact = limits.compact
	budget_us = _budget_override if _budget_override > 0 else int(limits.budget)
	debris_dist = limits.distance
	dust_dist = limits.dust_distance
	chips_per_frame = limits.per_frame
	if debris != null:
		debris.near_only = _near_fx if compact else Callable()
		_dust_look()
		return
	chip_cap = limits.chips
	dust_cap = limits.dust
	big_cap = limits.big
	mirror_range = limits.mirror
	blast_budget_us = limits.sync


# 落地尘浪也走相同的距离限制，循环地图在接缝处按最近的镜像计算。
func _near_fx(p: Vector3) -> bool:
	return _img(p).distance_squared_to(_cam) < dust_dist * dust_dist


static var _noise_tex: ImageTexture


# 兼容渲染器的烟：用一张小噪声图代替每像素四次正弦，贴脸的烟团按距离收小，避免几层满屏烟叠着画。
# Forward+ 编译的着色器没有这几个参数，画面不变。
func _dust_look() -> void:
	if not ledger or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	if _noise_tex == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 182
		var words := PackedInt32Array()
		words.resize(1024)
		for i in words.size():
			words[i] = rng.randi()
		_noise_tex = ImageTexture.create_from_image(Image.create_from_data(64, 64, false, Image.FORMAT_R8, words.to_byte_array()))
	var m := (debris.dust.mis[0] as MultiMeshInstance3D).material_override as ShaderMaterial
	m.set_shader_parameter("noise_t", _noise_tex)
	m.set_shader_parameter("noise_on", true)
	m.set_shader_parameter("near_k", 0.7 if compact else (1.2 if tier > 0 else 0.0))


# 首领调用和玩家爆点共用同步账本。帧号变更只读新额度，计数仍由 blast 自己维护。
func wreck_remaining_us() -> int:
	var used := _sync_spent if _sync_frame == Engine.get_process_frames() else 0
	# 每帧仍受当前画质和稳帧系数约束，避免首领单独占满整份同步额度。
	return clampi(blast_budget_us - used, 0, maxi(1, int(budget_us * load_k)))


func _ready() -> void:
	ledger = not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	slow = ledger and Beat.slow()
	batch = slow
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dk-tier="):
			tier = int(a.get_slice("=", 1))       # 压测 / 对照：在电脑上按手机档的参数跑
		elif a == "--dk-noview":
			view_cull = false
		elif a.begins_with("--dk-budget="):
			_budget_override = int(a.get_slice("=", 1))
	batch = batch or (ledger and tier > 0)
	# 下落动画是否播放仍按平台决定，画质不得改变原有瓦砾及连锁分支。
	max_falls = 3 if tier == 0 else (2 if tier == 1 else 1)
	var platform: Dictionary = Quality.DK_PLATFORM[clampi(tier, 0, 2)]
	_prep_us = maxi(300, (_budget_override if _budget_override > 0 else int(platform.budget)) * 3 / 5)
	apply_quality()
	for i in BUCKETS:
		_buckets.append([])
	_area = Vector4i(int(floor(float(g.r_x0) / Grid.CS)), int(floor(float(g.r_z0) / Grid.CS)), 0, 0)
	_area.z = int(ceil(float(g.r_x0 + g.r_w) / Grid.CS)) - _area.x
	_area.w = int(ceil(float(g.r_z0 + g.r_h) / Grid.CS)) - _area.y
	var n_pages := ceili(float(_area.z * 8 * _area.w) / PAGE_BYTES)
	_cols.resize(n_pages * PAGE_BYTES)
	var layers: Array[Image] = []
	for i in n_pages:
		layers.append(_cols_img)
	var result := _cols_tex.create_from_images(layers)
	if result != OK:
		push_error("破坏状态图分配失败：%s" % error_string(result))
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
	# 只调内存缓存和预留量，不改承重、坍塌名额、粒子数及瓦砾判定。
	low_memory = MemTier.low_mem
	if low_memory:
		shown_cap = 1024
		_radius = 320.0
		g.cache_cap = 512
		render.pool_counts = {4: 160, 16: 96, 64: 16, 256: 4}
	elif tier != 0:
		shown_cap = 2048
		_radius = 480.0
		g.cache_cap = 1024
	# 初次接入只预备一批，其余由 PF-55 黑场或实际调度余量完成，避免首发阻塞。
	pool_ready = render.prealloc_step(800)
	debris = Debris.new()
	# 普通档无需为每粒尘再查距离，低档则连通用演出的尘浪也受约束。
	debris.near_only = _near_fx if compact else Callable()
	debris.floor_fn = floor_fn
	debris.solid_fn = solid_fn
	debris.lite = batch
	add_child(debris)
	debris.setup(chip_cap, dust_cap, big_cap, bool(quad_params.get("srgb_in", true)))
	debris.big_life = big_life
	_dust_look()
	g.log_rem = true


## 完整楼网格的一块：mat_dk = 同一套画法的 DK 变体（带 dk_hide）。这块里第一次有块换成体素 / 有楼塌，才把材质换过去
func add_intact(mi: MeshInstance3D, mat_dk: ShaderMaterial) -> void:
	_bind(mat_dk)
	var ab := mi.get_aabb()
	ab = mi.global_transform * ab if mi.is_inside_tree() else ab
	_intact.append([mi, mi.material_override, mat_dk, ab, false])
	if split:
		_split_bind(mi.material_override, mat_dk)


# 平时材质（连同补画镂空件的第二遍）和 DK 材质看同一张标记图：一个跳过挨过打的楼，一个只画它们
func _split_bind(plain: Material, mat_dk: ShaderMaterial) -> void:
	mat_dk.set_shader_parameter("dk_fall_bld", -1)      # 只画挨过打的楼，见 dk_split.gdshaderinc
	mat_dk.render_priority = 1      # 带镂空的放在别的实体之后画，不拖累后面的
	var m := plain as ShaderMaterial
	while m != null:
		m.set_shader_parameter("dk_cut", _cut_tex)
		m = m.next_pass as ShaderMaterial
	if not _near_b.is_empty():
		return
	_touched.resize(g.b_top.size())
	var rc := g.b_rect
	for b in range(1, mini(_touched.size(), rc.size() / 4)):
		for cz in range(floori((rc[b * 4 + 1] - 2) / 32.0), floori((rc[b * 4 + 3] + 3) / 32.0) + 1):
			for cx in range(floori((rc[b * 4] - 2) / 32.0), floori((rc[b * 4 + 2] + 3) / 32.0) + 1):
				var at := Vector2i(cx, cz)
				if not _near_b.has(at):
					_near_b[at] = []
				(_near_b[at] as Array).append(b)


# 这栋楼从此由分身画。楼可能跨几块网格，碰得到它的网格都要有分身，不然那一截没人画。招牌、檐口会伸出占地框，放宽 8 米
func _touch(b: int) -> void:
	if b <= 0 or b >= _touched.size() or _touched[b] != 0:
		return
	_touched[b] = 1
	_cut[b * 4 + 2] = 128
	_cut_dirty = true
	var rc := g.b_rect
	for e: Array in _intact:
		var ab: AABB = e[3]
		if bool(e[4]) or ab.position.x > rc[b * 4 + 2] + 9.0 or ab.end.x < rc[b * 4] - 8.0 \
				or ab.position.z > rc[b * 4 + 3] + 9.0 or ab.end.z < rc[b * 4 + 1] - 8.0:
			continue
		e[4] = true
		var src: MeshInstance3D = e[0]
		var twin := MeshInstance3D.new()
		twin.name = "Hit"
		twin.mesh = src.mesh
		twin.material_override = e[2]
		twin.custom_aabb = src.get_aabb()
		twin.layers = src.layers
		twin.cast_shadow = src.cast_shadow
		twin.visibility_range_begin = src.visibility_range_begin
		twin.visibility_range_begin_margin = src.visibility_range_begin_margin
		twin.visibility_range_end = src.visibility_range_end
		twin.visibility_range_end_margin = src.visibility_range_end_margin
		add_child(twin)      # 挂在自己下面：看穿效果会来这里找，全城复原换新的 DkWorld 时跟着没
		twin.global_transform = src.global_transform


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
	if split:
		var rc := g.b_rect
		for cz in range(floori(z0 / 32.0), floori(z1 / 32.0) + 1):
			for cx in range(floori(x0 / 32.0), floori(x1 / 32.0) + 1):
				for b: int in _near_b.get(Vector2i(cx, cz), []):
					if _touched[b] == 0 and rc[b * 4] - 2 <= x1 and rc[b * 4 + 2] + 3 >= x0 and rc[b * 4 + 1] - 2 <= z1 and rc[b * 4 + 3] + 3 >= z0:
						_touch(b)
		return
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
# 环按首次使用分配，便于脱离渲染的同房回放使用同一套排队规则。
func queue_cut(b: int, cut: float) -> bool:
	if b <= 0 or b >= g.b_cut.size() or cut >= g.b_cut[b]:
		return false
	if _col_pend.is_empty():
		_col_pend.resize(g.b_cut.size() - 1)
		_col_cut.resize(g.b_cut.size())
		_col_cut.fill(INF)
	if cut >= _col_cut[b]:
		return false
	if _col_cut[b] == INF:
		_col_pend[(_col_head + _col_count) % _col_pend.size()] = b
		_col_count += 1
	_col_cut[b] = cut
	return true


func _pop_cut(b: int) -> void:
	_col_head = (_col_head + 1) % _col_pend.size()
	_col_count -= 1
	_col_cut[b] = INF


# 低断面可覆盖排队中的高断面，同房重连的旧断面不能重复播。
func room_cut(b: int, cut: float, fall: Array) -> void:
	if not room_authority:
		return
	if not _col_stage.is_empty() and _col_stage[0] == b and float(_col_stage[1]) <= cut:
		return
	if queue_cut(b, cut):
		_room_falls[b] = fall


func blast(c: Vector3, r: float, power := 1.0, dir := Vector3.ZERO, quiet := false, visual_seed := -1, debris_seed := -1) -> bool:
	# 本地演出无外部种子，禁止它额外改变房间楼体。
	if room_authority and visual_seed < 0:
		return false
	var fr := Engine.get_process_frames()
	if fr != _sync_frame:
		_sync_frame = fr
		_sync_spent = 0
	# 新帧预算恢复时也不能让后来的权威爆点抢在已排队操作之前。旧本机入口保留原调度。
	if _sync_spent >= _sync_cap() or _late() or (visual_seed >= 0 and (not _pend.is_empty() or cut_due())):
		var e := [c, r, power, dir, quiet, visual_seed, debris_seed]
		# 房间里的爆点只影响显示，挖出来的洞和先后无关。弱机上满城乱炸时镜头近处的先做，不用等远处的记完。
		if slow and room_authority and _img(c).distance_squared_to(_cam) < PEND_NEAR * PEND_NEAR:
			_pend.insert(_pend_near, e)
			_pend_near += 1
		else:
			_pend.append(e)
		stats["deferred"] = int(stats.get("deferred", 0)) + 1
		return _near_bld(c, r)
	return _blast_now(c, r, power, dir, quiet, visual_seed, debris_seed)


func _late() -> bool:
	return soft_us > 0 and Time.get_ticks_usec() - frame_t0 > soft_us


# ---------- 整帧账（PF-182） ----------

## 一帧里破坏脚本合计给多少微秒，约占整帧三成：60 帧 5 毫秒，120 帧 2.5 毫秒。
## 弱机上别的脚本已经占掉大半帧，只给不到两成（60 帧 3 毫秒，锁 30 帧 6 毫秒），远处的洞多排几帧。
func frame_cap_us() -> int:
	if slow:
		return clampi(int(frame_ms * 180.0), 2000, 6000)
	return clampi(int(frame_ms * 300.0), 2500, 5000)


## 弱机锁 30 帧时一帧有两倍时间，每帧的额度也给两倍，每秒补的洞、飞的碎块才不变少
func _pace() -> int:
	return 2 if slow and frame_ms > 25.0 else 1


# 进调度以前这一帧已经花掉的：爆破和瓦砾外观。
func _used_us() -> int:
	var fr := Engine.get_process_frames()
	return (_sync_spent if _sync_frame == fr else 0) + (_deco_spent if _deco_frame == fr else 0)


# 调度的保底。至少够重排一块，近处的洞不会停住。
func _floor_us() -> int:
	return mini(int(float(budget_us) * load_k), 400 if tier > 0 else 600)


# 房间里的爆点只影响显示，可以按整帧账收紧。单机的爆点同时记承重和碰撞，额度保持原样，生效时刻不推迟。
func _sync_cap() -> int:
	if not ledger or not room_authority or _pend.size() > CATCH_UP:
		return blast_budget_us
	var cap := frame_cap_us()
	var deco := _deco_spent if _deco_frame == Engine.get_process_frames() else 0
	return mini(blast_budget_us, clampi(cap - deco - _floor_us() - _tail_us, cap / 4, cap / 2))


## 这一帧要截断一栋楼。那一步拆不开，自己就是尖峰，只影响显示的活都让它一帧
func cut_due() -> bool:
	return ledger and room_authority and not _col_stage.is_empty()


## 关卡的装饰活（瓦砾外观）来问做到几时。返回 0 = 这一帧整段别做；做完用 deco_done 报花了多少。
## 单机的瓦砾同时算可踩高度，原样给足
func deco_until(want_us: int) -> int:
	var now := Time.get_ticks_usec()
	if not ledger or not room_authority:
		return now + want_us
	if cut_due():
		return 0
	var share := int(float(want_us) * clampf(frame_ms * 0.06, 0.5, 1.0))
	return now + (share / 2 if _used_us() > frame_cap_us() / 2 else share)


func deco_done(us: int) -> void:
	var fr := Engine.get_process_frames()
	if fr != _deco_frame:
		_deco_frame = fr
		_deco_spent = 0
	_deco_spent += us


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
	if cut_due() and _pend.size() <= CATCH_UP:
		return
	var n := 0
	var cap := _sync_cap()
	var rush := ledger and _pend.size() > RUSH
	# 房间里按近来一炸的花费估一下，剩的时间不到半炸就留给下一帧。单机不提前收。
	var guess := int(_blast_avg * 0.5) if ledger and room_authority else 0
	if _pend_near > 0:
		while not _pend.is_empty() and (n == 0 or (_sync_spent + guess < cap and (rush or not _late()))):
			n += 1
			# 每四炸留一炸给排得最久的远处，近处一直有人打时远处也不会越欠越多。
			_pend_turn += 1
			var at := _pend_near if (_pend_turn & 3) == 0 and _pend_near < _pend.size() else 0
			var e: Array = _pend.pop_at(at)
			if at < _pend_near:
				_pend_near -= 1
			_blast_now(e[0], e[1], e[2], e[3], e[4], e[5], e[6])
		return
	while n < _pend.size() and (n == 0 or (_sync_spent + guess < cap and (rush or not _late()))):
		var e: Array = _pend[n]
		n += 1
		_blast_now(e[0], e[1], e[2], e[3], e[4], e[5], e[6])
	# 这一帧已消化整批时不再分配空切片，未消化的尾段仍按原次序保留。
	if n == _pend.size():
		_pend.clear()
	else:
		_pend = _pend.slice(n)


func blasts_pending() -> int:
	return _pend.size()


func _blast_now(c: Vector3, r: float, power: float, dir: Vector3, quiet: bool, visual_seed: int, debris_seed: int) -> bool:
	var t0 := Time.get_ticks_usec()
	stats["blasts"] = int(stats["blasts"]) + 1
	# 房间里只记操作。承重和倒塌听服务端的，那部分不在本机算。
	var res := g.record(c, r, visual_seed) if ledger and room_authority and visual_seed >= 0 else g.blast(c, r, visual_seed)
	_acc("grid", t0)
	var keys: PackedInt64Array = res["keys"]
	if keys.is_empty():
		_sync_done(t0)
		return false
	stats["hit"] = int(stats["hit"]) + 1
	var oid: int = res["op"]
	if oid >= _op_pow.size():
		_op_fx.resize(oid + 1)
		_op_pow.resize(oid + 1)
		_op_dir.resize(oid + 1)
	# 房间重放已有“房间种子 + 序号”。本地也可单独给碎块种子，但不传给挖孔或承重。
	_op_fx[oid] = debris_seed if debris_seed >= 0 else visual_seed
	_op_pow[oid] = power
	_op_dir[oid] = dir
	var cam := _cam_pos()
	var d := cam.distance_to(_img(c))
	# 同 _enqueue(k, 1, d)。一炸的块都按爆心远近排，桶只选一次。
	var bucket: Array = _buckets[_bucket(d)]
	var lift := batch and d < PEND_NEAR
	for k in keys:
		var old := int(_queued.get(k, 0))
		_queued[k] = old | 1
		if old == 0:
			bucket.append(k)
		elif lift and (old & 9) == 0:
			_lift(k)
	# 权威重放只挖视觉洞，不能由本地结构判定再触发一轮倒楼和邻楼连锁。
	if visual_seed < 0 and not (res["blds"] as Dictionary).is_empty():
		var t1 := Time.get_ticks_usec()
		_structure(res["blds"])
		_acc("struct", t1)
	if not quiet and d < dust_dist:
		var t2 := Time.get_ticks_usec()
		_dust_burst(c, r, d)
		_acc("dust", t2)
	_sync_done(t0)
	return true


# 原来只等着重排邻面、压在桶底的块这回真挨打了，提到桶顶，近处的新洞照旧先出。
# 镜头刚挪过或在画面外时它不在这个桶里，留在原处不动，免得一块排两份。
func _lift(k: int) -> void:
	var bucket: Array = _buckets[_bucket(_cam.distance_to(_chunk_center(k)))]
	var at := bucket.find(k)
	if at >= 0:
		bucket.remove_at(at)
		bucket.append(k)


func _acc(nm: String, t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	stats[nm + "_us"] = int(stats[nm + "_us"]) + us
	stats[nm + "_max_us"] = maxi(int(stats[nm + "_max_us"]), us)


func _sync_done(t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	_sync_spent += us
	_blast_avg = lerpf(_blast_avg, float(us), 0.2)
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
	# 低档整池只有 130 团，一炸喷太多只会把别处的挤掉，还在镜头前叠好几层。
	if ledger and compact:
		n = mini(n, 8)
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
	# 满额准入每块最多抽查 24 个中心，复用截断入桶的解码式，省去每个候选三次脚本调用。
	var center := Vector3((k >> 20) - 1023.5, (k & 255) - 63.5, ((k >> 8) & 4095) - 1023.5) * Grid.CS
	return center if period <= 0.0 else _img(center)


## 循环世界：p 离镜头最近的那份
func _img(p: Vector3) -> Vector3:
	if period <= 0.0:
		return p
	return Vector3(p.x - period * roundf((p.x - _cam.x) / period), p.y, p.z - period * roundf((p.z - _cam.z) / period))


# 退回完好楼材质时只改显示位。碰撞仍读精确爆点，离场后重排同一批邻面以免留下接缝。
func _park(k: int, flags := 4) -> void:
	# 尚未处理的任务沿用原队位，避免重复入桶。已回收项只等镜头回来，不能卡住关卡的空闲判断。
	# 旧项只合并标志，新项直接写最终值，避免挂起时反复查写同一键。
	var old: int = _queued.get(k, 0)
	if old == 0:
		_offview.append(k)
		old = 8
		_parked += 1
	_queued[k] = old | flags


func _evict(slot: int) -> void:
	var k := _slots[slot]
	var tail := _slots[-1]
	_slots[slot] = tail
	shown[tail] = slot
	_slots.resize(_slots.size() - 1)
	shown.erase(k)
	_cuts.erase(k)
	# 表尾那块换到了这个槽，本轮的计数对不上了，重新数一轮免得漏查。
	_trim_clear = 0
	g.release_chunk(k)
	render.set_chunk(k, PackedInt32Array())
	_set_col(Grid.kx(k), Grid.ky(k), Grid.kz(k), false)
	_park(k)
	for axis in 3:
		_nb_dirty(k + STEP[axis], axis)
		_nb_dirty(k - STEP[axis], axis)


# 不全表排序。平时轮转检查远块，满额时只替换采样中更远的块；预测预览暂时占用的块留到回撤。
func _trim(cam: Vector3, deadline: int) -> void:
	# 整轮查过就知道最远的块离保留半径还差多少米，镜头走不到那么远之前不可能有块出圈，不用再查。
	# 破坏停下以后常驻的每帧开销主要在这里。
	if ledger:
		var step2 := cam.distance_squared_to(_trim_cam)
		if step2 > 1.0:
			_trim_path = _trim_path + sqrt(step2) if _trim_cam != Vector3.INF else 0.0
			_trim_cam = cam
		if _trim_clear >= _slots.size():
			if _trim_path <= _trim_safe:
				return
			_trim_clear = 0
		if _trim_clear == 0:
			# 至少隔一块的距离才查下一轮，压着圈边的块不会让它一直转
			_trim_safe = INF
			_trim_from = _trim_path
	for i in mini(32, _slots.size()):
		if _slots.is_empty() or Time.get_ticks_usec() >= deadline:
			return
		_scan %= _slots.size()
		var k := _slots[_scan]
		if g.ram_cells.has(k):
			_scan += 1
			_trim_clear += 1
			continue
		var d2 := _chunk_center(k).distance_squared_to(cam)
		if d2 > _radius * _radius:
			_evict(_scan)
		else:
			_trim_safe = minf(_trim_safe, _trim_bound(d2))
			_scan += 1
			_trim_clear += 1


# 离镜头这么远（平方）的块，镜头走到多少里程以前不会出圈。镜头每走一米，远近最多变一米，循环地图也一样。
func _trim_bound(d2: float) -> float:
	return maxf(_trim_path + _radius - sqrt(d2), _trim_from + Grid.CS)


func _admit(k: int, cam: Vector3, dist: float) -> bool:
	# 预览块可能跳过远距检查。若碎块回调间镜头已变，也应按最新镜像重新算距离。
	if dist < 0.0 or _cam != cam:
		dist = _chunk_center(k).distance_squared_to(cam)
	if dist > _radius * _radius and not g.ram_cells.has(k):
		return false
	if _slots.size() < shown_cap:
		return true
	var far := -1
	for i in mini(24, _slots.size()):
		_scan = (_scan + 1) % _slots.size()
		var candidate := _slots[_scan]
		var d := _chunk_center(candidate).distance_squared_to(cam)
		if d > dist and not g.ram_cells.has(candidate):
			far = _scan
			dist = d
	if far < 0:
		return false
	_evict(far)
	return true


## flags：1 要补挖（有新操作）/ 2 只要重排（邻块变了）/ 4 冷块返回须重建表面
func _enqueue(k: int, flags: int, d := -1.0) -> void:
	var old := int(_queued.get(k, 0))
	_queued[k] = old | flags
	if old != 0:
		return
	if d < 0.0:
		d = _cam.distance_to(_chunk_center(k))
	(_buckets[_bucket(d)] as Array).append(k)


# 一次截断可同步重排数百块。按原序直接提交，省去逐块调用 _enqueue、解码和分桶函数的开销。
# 旧标志按位合并，包含远块与同批重复块；都不补入第二个桶，不改变查询和封口的生效时点。
func _enqueue_cut(redo: PackedInt64Array, local_only := false) -> void:
	var eye := _cam
	var wrap := not local_only and period > 0.0
	var half_period := period * 0.5
	# 双层封口和补墙常按高度连续追加。低八位不进位时横向镜像不变，中心只差一个精确的块高。
	var next_y := 0
	# 主列常从相同封口层开始，竖向入桶时另存首块中心，避免下一列再次拆解三个坐标。
	var next_z := 0
	var base_center := Vector3.ZERO
	var center := Vector3.ZERO
	# 相邻封口或连续补墙常落在同一距离桶。只在本次同步提交内保留桶引用，仍按每个新键的实际距离选桶。
	var last_bucket := -1
	var bucket: Array
	# 一次截断绝大多数都是新键。先判存在，只在真正合并时读值；
	# 整次提交期间队列表不换对象，仍逐项写回同一字典，遇到重复立即看到更新。
	var queued := _queued
	for k: int in redo:
		if k in queued:
			var old := int(queued[k])
			if old != 0:
				queued[k] = old | 1 | FORCE_CUT
				continue
		queued[k] = 1 | FORCE_CUT
		if k == next_y and (k & 255) != 0:
			# 连续块走编译期常量向量步长，避免每块读写单独分量。距离、镜像和桶边界仍取原精度。
			center += Vector3.UP * Grid.CS
		elif k == next_z and (k & 0xfff00) != 0:
			# 列号向前一格且未向横坐标进位。循环边界未获整楼保证时不设置 next_z，零值也被列掩码排除。
			base_center += Vector3.BACK * Grid.CS
			center = base_center
			next_z += 256
		else:
			center = Vector3((k >> 20) - 1023.5, (k & 255) - 63.5, ((k >> 8) & 4095) - 1023.5) * Grid.CS
			# 两轴都在最近一份的内部时，镜像偏移必为零。半周期边界仍交给原取整，避免改变桶序。
			if not wrap:
				base_center = center
				next_z = k + 256
			elif absf(center.x - eye.x) >= half_period or absf(center.z - eye.z) >= half_period:
				center = _img(center)
		next_y = k + 1
		var bi := clampi(int(eye.distance_to(center) / BUCKET_M), 0, BUCKETS - 1)
		if bi != last_bucket:
			bucket = _buckets[bi]
			last_bucket = bi
		bucket.append(k)


func backlog() -> int:
	# 初次挂起的视锥外任务仍按旧口径统计，冷块重新进桶后恢复计数。
	return _queued.size() - _parked + _pend.size() + _cols_dirty.size() + render.waiting() + (1 if _parked > 0 and _refill_i < _refill.size() else 0)


## 画面里（含 40 米内）还没做的块
func backlog_view() -> int:
	var n := 0
	for i in BUCKETS:
		n += (_buckets[i] as Array).size()
	return n + _refill.size() - _refill_i + _cols_dirty.size() + render.waiting()


## 离镜头 within 米以内还没做的块（按桶算，桶宽 24 米）
func backlog_near(within := 144.0) -> int:
	var n := 0
	for i in mini(BUCKETS, int(ceil(within / BUCKET_M))):
		n += (_buckets[i] as Array).size()
	return n


func _process(dt: float) -> void:
	# 先记下来，截断那一步做完标记就没了。
	var cutting := cut_due()
	if not _pend.is_empty():
		_drain_blasts()
	var t0 := Time.get_ticks_usec()
	var pace := _pace()
	var bus := int(float(budget_us * pace) * load_k)
	if soft_us > 0:
		bus = clampi(soft_us - (t0 - frame_t0), mini(bus, 400), bus)
	if ledger:
		# 爆破和瓦砾先花掉的、后面上传要花的都从整帧额度里扣，调度只拿剩下的。
		# 坍塌备列也从这段时限里扣，备列那几帧要把它加进保底，否则近处的洞会等整栋备完才出。
		var least := _floor_us() + (_prep_us if _col_count > 0 and _col_stage.is_empty() else 0)
		bus = mini(bus, maxi(frame_cap_us() - _used_us() - _tail_us, least))
	var cam := _cam_pos()
	if _calm():
		# 没有任何活：只跟着镜头看有没有块出圈。收走了块就照常往下走，整墙要当帧补回来
		_cam_bucketed = cam
		if not shown.is_empty():
			_trim(cam, t0 + bus / 8)
		if _queued.is_empty():
			_tail_us = _tail_us * 3 / 4
			_tally(t0, bus)
			return
	var c3 := get_viewport().get_camera_3d() if get_viewport() != null else null
	_rebucket_t -= dt
	if _rebucket_t <= 0.0 and (not _queued.is_empty() or not shown.is_empty()):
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
	# 低档整池只有 48 块，一帧发 40 块等于每帧把上一帧的冲掉。按池子的三分之一发，块能飞完，也省掉白写的。
	# 弱机再减半：连着挨打时池子三帧就被冲一遍，块刚飞起来就没了，少发几块反而飞得久。
	_chip_left = int(float(mini(chips_per_frame, maxi(8, chip_cap * pace / (6 if slow else 3))) if ledger else chips_per_frame) * load_k)
	var deadline := t0 + bus
	# 坍塌那一步先做、占这一帧的预算
	if _col_count > 0 or not _col_stage.is_empty():
		var tcol := Time.get_ticks_usec()
		_tick_collapse()
		_acc("colf", tcol)
	# 分帧重新进桶（一帧最多 1/5 预算）
	if _refill_i < _refill.size():
		var rd := t0 + bus / 5
		while _refill_i < _refill.size() and Time.get_ticks_usec() < rd:
			var rk: int = _refill[_refill_i]
			_refill_i += 1
			# 与消费端一样，零表示已出队。冷块回到半径内时，分桶复用同一次镜像计算。
			var flags: int = _queued.get(rk, 0)
			if flags == 0:
				continue
			var center := _chunk_center(rk)
			if flags & 8:
				if center.distance_squared_to(cam) > _radius * _radius:
					_offview.append(rk)
					continue
				_parked -= 1
				_queued[rk] = flags & ~8
			(_buckets[_bucket(cam.distance_to(center))] as Array).append(rk)
		if _refill_i >= _refill.size():
			_refill.clear()
			_refill_i = 0
	# 限制回收的时间片；即使没有新爆点，离开街区也能逐帧释放显示资源。
	_trim(cam, mini(deadline, Time.get_ticks_usec() + bus / 8))
	var tsch := Time.get_ticks_usec()
	# 每个待办只在桶、回填余段、屏外表三处之一。全在屏外时镜头不动也会长期有积压，
	# 这时没有可出桶的块，省去逐帧扫描空桶和读时钟。上面的回填与回收仍先执行。
	var bucket_count := 0 if _queued.size() == _offview.size() else BUCKETS
	# 视锥只有出桶和上传排序会用，没活时不取。
	if c3 != null and view_cull and (bucket_count > 0 or render.has_dirty()):
		_planes = c3.get_frustum()
	var worked := 0
	var guess := int(_work_avg * 0.5)
	var until := deadline
	var far_cut := batch and _queued.size() < FAR_RUSH
	for bi in bucket_count:
		var arr: Array = _buckets[bi]
		if arr.is_empty():
			continue
		if far_cut and bi >= FAR_BUCKET:
			# 远处的洞晚一两帧看不出来，不为它把这一帧占满
			far_cut = false
			until = mini(deadline, Time.get_ticks_usec() + bus / 2)
		while not arr.is_empty():
			var now := Time.get_ticks_usec()
			# 弱机排一块要一毫秒上下。剩的时间不到半块就留给下一帧，每帧至少做一块。
			if now >= until or (worked > 0 and now + guess >= until):
				break
			# 手机把只因邻块变了而重排的排在桶底，等同一炸的新洞都挖完再一起做。隔几个从桶底取一个，一直挨打时也轮得到。
			_turn += 1
			var k: int = arr.pop_front() if batch and (_turn & 3) == 0 and arr.size() <= FRONT_MAX else arr.pop_back()
			var fl := int(_queued.get(k, 0))
			if fl == 0:
				continue
			# 远桶视锥已计算最近镜像中心，传给本次消费复用。近桶仍按需算，不为已显示块增加查询。
			var center := Vector3.INF
			if bi >= 2 and not _planes.is_empty():
				center = _chunk_center(k)
				if not _in_view(center):
					if fl & 4:
						_parked += 1
						_queued[k] = fl | 8
					_offview.append(k)
					continue
			_queued.erase(k)
			_work(k, fl, cam, center)
			worked += 1
			if slow:
				_work_avg = lerpf(_work_avg, float(Time.get_ticks_usec() - now), 0.1)
		if Time.get_ticks_usec() >= until:
			break
	if bucket_count > 0:
		_acc("sched", tsch)
	# 真实楼况先用原有预算。临时网格复用本帧剩余时间，碰撞放行不等待重排。
	if _ram_grid != null and not _ram_dirty.is_empty():
		_ram_draw(deadline)
	var tft := Time.get_ticks_usec()
	if not _falls.is_empty():
		_tick_falls(dt)
		_acc("fallt", tft)
	if render.has_dirty():
		var tfl := Time.get_ticks_usec()
		if ledger:
			render.flush_some(cam, _planes, 40.0 if tier > 0 else 80.0, 64 if tier > 0 else 256, tfl + (600 * pace if tier > 0 else 400), not cutting, 2 if batch else 0)
		else:
			render.flush()
		_acc("flush", tfl)
	if not _col_wait.is_empty():
		_hide_ready()
	var ttx := Time.get_ticks_usec()
	var paged := not _cols_dirty.is_empty() or _cut_dirty
	# 已等待的页按首次变脏顺序优先，只有同帧新积压时才让近处新洞先显示。
	# 同帧重复调度仍只交一页，按实际提交时的最新内容合并连续写入。
	var frame := Engine.get_process_frames()
	if not _cols_dirty.is_empty() and _cols_frame != frame and not (cutting and _cols_near < 0):
		var page := Grid.oldest(_cols_dirty)
		if _cols_near >= 0 and int(_cols_dirty[page]) == frame:
			page = _cols_near
		var start := page * PAGE_BYTES
		_cols_img.set_data(128, 64, false, Image.FORMAT_RGBA8, _cols.slice(start, start + PAGE_BYTES))
		_cols_tex.update_layer(_cols_img, page)
		_cols_dirty.erase(page)
		_cols_frame = frame
		stats["col_pages"] = int(stats.get("col_pages", 0)) + 1
		stats["col_frames"] = int(stats.get("col_frames", 0)) + 1
	_cols_near = -1
	if _cut_dirty:
		_cut_dirty = false
		_cut_img.set_data(256, _cut.size() / 1024, false, Image.FORMAT_RGBA8, _cut)
		_cut_tex.update(_cut_img)
	if paged:
		_acc("tex", ttx)
	_tail_us = clampi(_tail_us + (Time.get_ticks_usec() - tft - _tail_us) / 4, 0, 1000)
	# 重复远炸只利用余量合并，不能阻塞近处落脚与画面提交。
	g.fold_pending(deadline)
	if not pool_ready:
		var spare := deadline - Time.get_ticks_usec()
		if spare > 100:
			render.lean = slow and room_authority
			pool_ready = render.prealloc_step(spare)
	_tally(t0, bus)


# 队列、坍塌、上传、备料全空
func _calm() -> bool:
	return pool_ready and _queued.is_empty() and _pend.is_empty() and _refill.is_empty() and _col_count == 0 and _col_stage.is_empty() \
			and _falls.is_empty() and _cols_dirty.is_empty() and not _cut_dirty and _col_wait.is_empty() and _ram_dirty.is_empty() \
			and not render.has_dirty() and g._fold.is_empty()


func _tally(t0: int, bus: int) -> void:
	var us := Time.get_ticks_usec() - t0
	last_budget_us = bus
	stats["frame_us"] = int(stats["frame_us"]) + us
	stats["frame_max_us"] = maxi(int(stats["frame_max_us"]), us)
	stats["frames"] = int(stats["frames"]) + 1
	# 整帧合计，含爆破和报上来的瓦砾外观。不含碎块页上传，那段在 debris.stats.upload_us。
	var whole := us + _used_us()
	stats["all_us"] = int(stats.get("all_us", 0)) + whole
	stats["all_max_us"] = maxi(int(stats.get("all_max_us", 0)), whole)
	if whole > frame_cap_us():
		stats["all_over"] = int(stats.get("all_over", 0)) + 1
	stats["backlog_max"] = maxi(int(stats["backlog_max"]), _queued.size())
	if _frame_hist.size() < 40000:      # 只给压测取分位数：十来分钟的量就够，不一直涨
		_frame_hist.append(us)


## 走动了 20 米：所有排着的按新远近重新进桶（分帧，见 _process）
func _rebucket(cam: Vector3) -> void:
	_cam_bucketed = cam
	# 弱机的爆点排队时才分远近。人飞过去以后重新分一次，免得到了跟前，那儿的洞还排在远处那一档后面。
	if slow and room_authority and not _pend.is_empty():
		var near: Array = []
		var far: Array = []
		for e: Array in _pend:
			if _img(e[0]).distance_squared_to(cam) < PEND_NEAR * PEND_NEAR:
				near.append(e)
			else:
				far.append(e)
		_pend_near = near.size()
		near.append_array(far)
		_pend = near
	for i in BUCKETS:
		(_buckets[i] as Array).clear()
	_offview.clear()
	_refill = _queued.keys()
	_refill_i = 0


## 块（外接球 7 米 + 余量 6 米）在不在视锥里
func _in_view(c: Vector3) -> bool:
	for pl: Plane in _planes:
		if pl.distance_to(c) > 13.0:
			return false
	return true


func _work(k: int, flags: int, cam: Vector3, center: Vector3) -> void:
	stats["processed"] = int(stats["processed"]) + 1
	# 远距筛选与准入用同一镜头和同一块。只在本次消费内复用，不跨帧保存镜像或距离。
	var dist := -1.0
	if not shown.has(k) and not g.ram_cells.has(k):
		if center == Vector3.INF:
			center = _chunk_center(k)
		dist = center.distance_squared_to(cam)
		if dist > _radius * _radius:
			_park(k, flags)
			return
	# 落脚或碰撞可能已写入其它块的日志，只能用本次挖除数替代新追加区间的计数。
	var logged_before := g.rem_log.size()
	var a := g.ensure(k)
	if not g.rem_log.is_empty():
		_chips_from_log(cam, logged_before)
		g.rem_log.clear()
	if a.is_empty():
		# 本次没有可重排的体素，队位已移除，不能把下一次实际重建所需的强制标志也丢掉。
		if flags & FORCE_CUT:
			_cut_wait[k] = true
		return
	# 画面变没变看 vis_dirty（碰撞 / 落脚查询也会先挖，那时 last_removed 已经归零了）
	var dv: Variant = g.vis_dirty.get(k)
	var was := shown.has(k)
	var force := (flags & (4 | FORCE_CUT)) != 0 or (not _cut_wait.is_empty() and _cut_wait.has(k))
	if dv == null and not force and (flags & 2) == 0:
		# 挖了个空（球只扫到楼里的空气 / 别人已经排过）：画面没变
		stats["skipped"] = int(stats["skipped"]) + 1
		return
	if not was and not _admit(k, cam, dist):
		g.release_chunk(k)
		# 准入失败只换成冷块任务。截断要求直到真正重建才消费，普通挖孔和邻面位仍按原规则清掉。
		_park(k, 4 | (flags & FORCE_CUT))
		return
	g.pin_chunk(k)
	g.vis_dirty.erase(k)
	if not _cut_wait.is_empty():
		_cut_wait.erase(k)
	var rl := 0
	var ro := 0
	if dv != null:
		rl = (dv as PackedInt64Array)[0]
		ro = (dv as PackedInt64Array)[1]
	# 真实块更新后不再使用之前捕获的表面，未到期的预览按最新楼况重画。
	if _ram_grid != null and g.ram_cells.has(k):
		_ram_restore.erase(k)
		_ram_dirty[k] = true
	# 这块自己没变、只有邻块变了：只重排朝着变过的邻块的方向，其余照抄。正在预览撞楼时画着的可能是临时表面，不走这条。
	var ends := int(_cuts.get(k, 0))
	var sides := (flags >> 5) & 7
	var quads := PackedInt32Array()
	if ledger and was and dv == null and not force and sides != 0 and ends != 0 and _ram_grid == null:
		quads = render.chunk_q.get(k, quads)
	if not quads.is_empty() and quads.size() == (ends >> 32) & 0xFFFF:
		quads = Mesher.patch(g, k, shown, quads, ends, sides | (ends >> 48))
		stats["patched"] = int(stats.get("patched", 0)) + 1
	else:
		quads = Mesher.mesh(g, k, shown)
	_cuts[k] = Mesher.cuts
	render.set_chunk(k, quads)
	stats["meshed"] = int(stats["meshed"]) + 1
	# 已显示且只因邻面变化而重排的块不再扩散，后续没有列或邻块要更新。
	if was and not force and dv == null:
		return
	var cx := Grid.kx(k)
	var cy := Grid.ky(k)
	var cz := Grid.kz(k)
	if not was:
		shown[k] = _slots.size()
		_slots.append(k)
		if dist >= 0.0:
			_trim_safe = minf(_trim_safe, _trim_bound(dist))
		var rk := Render.rkey_of(k)
		if batch and not slow and dist >= 0.0 and dist <= 1600.0:
			# 眼前头一次打开的洞当帧就传，只有打过的块接着变才两帧合一次
			render.urgent[rk] = true
		if ledger and render.pending(rk):
			# 四边形要等上传，整墙跟着一起等。先藏墙会露空几帧。
			var held: PackedInt64Array = _col_wait.get(rk, PackedInt64Array())
			held.append(k)
			_col_wait[rk] = held
		else:
			_set_col(cx, cy, cz, true)
		_swap_intact(float(cx) * Grid.CS, float(cz) * Grid.CS, float(cx + 1) * Grid.CS, float(cz + 1) * Grid.CS)
		# 这一侧从完整楼换成了体素。不必马上重排邻块（见下），但它下次重排别的方向时要把这侧带上。
		for axis in 3:
			for nk: int in [k + STEP[axis], k - STEP[axis]]:
				if _cuts.has(nk):
					_cuts[nk] = int(_cuts[nk]) | (1 << (48 + axis))
	# 邻块要不要重排：只看贴着它的那一面动没动。新显示的块不用全通知 —— 邻块对着它画的封口 = 它自己现在画的那面（同位置同种类），
	# 只有挖到了交界那一层才过时；坍塌截断（force）整块变了，六个邻块都重排
	if force:
		for axis in 3:
			_nb_dirty(k + STEP[axis], axis)
			_nb_dirty(k - STEP[axis], axis)
	elif dv != null:
		if rl & 0x80:
			_nb_dirty(k + STEP[1], 1)
		if rl & 0x01:
			_nb_dirty(k - STEP[1], 1)
		if (ro >> 56) & 0xFF:
			_nb_dirty(k + STEP[2], 2)
		if ro & 0xFF:
			_nb_dirty(k - STEP[2], 2)
		if ro & M_COL7:
			_nb_dirty(k + STEP[0], 0)
		if ro & 0x0101010101010101:
			_nb_dirty(k - STEP[0], 0)


# 块号朝三个方向各走一格差多少，见 Grid.key
const STEP := [1 << 20, 1, 1 << 8]


## axis：变的那块在它的哪个方向上，0 ±x、1 ±y、2 ±z。
## 手机排到桶底：同一炸常把一片邻块挨个打穿，挖一块就回头重排一遍邻块，每块要排好几遍。等这一片挖完再排，一遍就够。
func _nb_dirty(nk: int, axis: int) -> void:
	if not shown.has(nk):
		return
	var old := int(_queued.get(nk, 0))
	_queued[nk] = old | 2 | (SIDE << axis)
	if old != 0:
		return
	var bucket: Array = _buckets[_bucket(_cam.distance_to(_chunk_center(nk)))]
	if batch and bucket.size() < FRONT_MAX:
		bucket.push_front(nk)
	else:
		bucket.append(nk)


# 区域传上去了（或已经清空）才藏对应的整墙。等的时候又收回的块不再处理。
func _hide_ready() -> void:
	for rk: int in _col_wait.keys():
		if render.pending(rk):
			continue
		for k: int in (_col_wait[rk] as PackedInt64Array):
			if shown.has(k):
				_set_col(Grid.kx(k), Grid.ky(k), Grid.kz(k), true)
		_col_wait.erase(rk)


func _set_col(cx: int, cy: int, cz: int, on: bool) -> void:
	var ci := cx - _area.x
	var cj := cz - _area.y
	var L := cy - g.cy_min
	if ci < 0 or cj < 0 or ci >= _area.z or cj >= _area.w or L < 0 or L >= 64:
		return
	var o := (cj * _area.z * 2 + ci * 2 + (L >> 5)) * 4 + ((L >> 3) & 3)
	var v := _cols[o]
	_cols[o] = (v | (1 << (L & 7))) if on else (v & ~(1 << (L & 7)))
	if _cols[o] != v:
		var page := o / PAGE_BYTES
		if not _cols_dirty.has(page):
			_cols_dirty[page] = Engine.get_process_frames()
		# 沿用视锥调度的 40 米近场范围和循环世界最近镜像，回收不抢首击。
		if on and _cols_near < 0 and _chunk_center(Grid.key(cx, cy, cz)).distance_squared_to(_cam) <= 1600.0:
			_cols_near = page


# 抽中的单个位乘以德布鲁因序列，积的高六位对 64 个位置各不相同。查表代替逐字节搜位，最高符号位也能直接处理。
const CHIP_BIT := [
	0, 1, 48, 2, 57, 49, 28, 3, 61, 58, 50, 42, 38, 29, 17, 4,
	62, 55, 59, 36, 53, 51, 43, 22, 45, 39, 33, 30, 24, 18, 12, 5,
	63, 47, 56, 27, 60, 41, 37, 16, 54, 35, 52, 21, 44, 32, 23, 11,
	46, 26, 40, 15, 34, 20, 31, 10, 25, 14, 19, 9, 13, 8, 7, 6
]


## 真挖掉的体素里抽一些飞成碎块（离镜头远的不飞；每帧有上限，多了按步长抽）。rem_log 一组四个：[块号, 层, 挖掉的 X 字, 操作号]
func _chips_from_log(cam: Vector3, logged_before := -1) -> void:
	if _chip_left <= 0:
		return
	var lg := g.rem_log
	# ensure 入口清零，每层向日志追加的正是 carve 已统计的同一个挖除字。
	# 未开日志、没有追加或独立回放时仍完整统计，不能把未记录的本次挖除算进旧日志。
	var count_to := lg.size()
	var total := 0
	if logged_before >= 0 and logged_before < count_to and g.log_rem:
		count_to = logged_before
		total = g.last_removed
	var i := 0
	while i < count_to:
		total += Grid.pop64(lg[i + 2])
		i += 4
	if total == 0:
		return
	stats["chips"] = int(stats["chips"]) + total
	var want := mini(_chip_left, maxi(2, total / 3))
	var step := maxf(float(total) / float(want), 1.0)
	# 取样和飞行参数使用独立随机流，同一事件不再依赖此前绘制了多少碎块。
	var first_op := int(lg[3])
	var seeded := first_op < _op_fx.size() and _op_fx[first_op] >= 0
	if seeded:
		_fx_rng.seed = _op_fx[first_op] ^ lg[0]
	var acc := (_fx_rng.randf() if seeded else randf()) * step
	var idx := 0
	var k_last := -1
	var org := Vector3.ZERO
	var far := false
	var fy := 0.0
	# 一块的八层共用同一片静态部件栅格。仅完整连续窗口复用起点，边缘及稀疏地图仍由 part_at 判界。
	var pixel0 := -1
	var filtered := g.raster_stride != 0
	var stride := g.raster_stride if filtered else g.r_w
	var pixels := g.raster
	var core := g.raster_core
	# 同一块内的连续挖除层常来自同一次爆破，日志未清空前操作槽不会复用。以槽数作无效号，避免与负索引混淆。
	var last_op := g.op_c.size()
	var oc := Vector3.ZERO
	var pw := 1.0
	var push := Vector3.ZERO
	var fx := -1
	var chip_seed := -1
	i = 0
	while i < lg.size() and _chip_left > 0:
		var kk: int = lg[i]
		if kk != k_last:
			k_last = kk
			# 种子混入块号，换块后即使操作相同也要重新计算。
			last_op = g.op_c.size()
			org = Vector3(float(Grid.kx(kk)), float(Grid.ky(kk)), float(Grid.kz(kk))) * Grid.CS
			far = _img(org).distance_squared_to(cam) > debris_dist * debris_dist
			fy = float(ground_fn.call(org.x + 4.0, org.z + 4.0)) if ground_fn.is_valid() else org.y - 30.0
			pixel0 = -1
			if not far and not g.tiled and color_fn.is_valid() and absf(org.x) < 8388608.0:
				# 纵坐标来自十二位块号。横坐标也能精确表示半格时，整数位序与对中心坐标向下取整相同。
				var wi := int(org.x) - g.r_x0
				var wj := int(org.z) - g.r_z0
				if wi >= 0 and wi + Grid.N <= g.r_w and wj >= 0 and wj + Grid.N <= g.r_h:
					pixel0 = (g.raster_offset if filtered else 0) + wj * stride + wi
		if far:
			i += 4
			continue
		var y: int = lg[i + 1]
		var m: int = lg[i + 2]
		# 没有抽样落点的整行只计数，不逐位查找。严格小于保留落在末位的样本，步长及抽样顺序不变。
		if acc - float(idx) > 1.0:
			var end := idx + Grid.pop64(m)
			if float(end) < acc:
				idx = end
				i += 4
				continue
		var op: int = lg[i + 3]
		if op != last_op:
			last_op = op
			oc = g.op_c[op]
			pw = _op_pow[op] if op < _op_pow.size() else 1.0
			push = _op_dir[op] * 6.0 if op < _op_dir.size() else Vector3.ZERO
			fx = _op_fx[op] if op < _op_fx.size() else -1
			chip_seed = fx ^ (kk * 104729) if fx >= 0 else -1
		var layer := y * 64
		while m != 0 and _chip_left > 0:
			# 每轮都消费最低位，只有抽中的体素才需要它的坐标。保留清位前的字供后面求位序。
			var mm := m
			m &= m - 1
			idx += 1
			if float(idx) < acc:
				continue
			# 清位前后只差抽中的那一位，先取异或避免对最高位单独求负。
			var bit: int = CHIP_BIT[(((mm ^ m) * 0x03f79d71b4cb0a89) >> 58) & 63]
			acc += step
			_chip_left -= 1
			# 部件查询和位置共用位序，半格偏移仍在加世界原点之前完成。
			var dx := bit & 7
			var dz := bit >> 3
			var p := org + (Vector3(dx, y, dz) + Vector3(0.5, 0.5, 0.5))
			var out := p - oc
			var ol := out.length()
			var dn := (out / ol) if ol > 0.01 else Vector3.UP
			# 每个体素单独混入操作种子，分帧重排或别块插队不改变同一块的速度、寿命与旋转。
			if fx >= 0:
				_fx_rng.seed = chip_seed ^ ((layer + bit) * 7919)
			var speed := _fx_rng.randf_range(5.0, 11.0) if fx >= 0 else randf_range(5.0, 11.0)
			var rise := _fx_rng.randf_range(2.0, 7.0) if fx >= 0 else randf_range(2.0, 7.0)
			var v := dn * speed * pw + Vector3.UP * rise + push
			# 配色回调本身会取随机数，必须每片调用。没有回调时无需为默认色读取栅格。
			var col := Color(0.62, 0.6, 0.58)
			if color_fn.is_valid():
				# 沿用涩谷共享图的核心楼过滤。只省重复查图换算，每片配色与随机数调用均留在原位。
				var part: int
				if pixel0 >= 0:
					part = pixels.decode_u16((pixel0 + dz * stride + dx) << 1)
					if filtered and (part >= core.size() or core[part] != 1):
						part = 0
				else:
					part = g.part_at(p.x, p.z)
				col = color_fn.call(part)
			var glass := col.a < 0.5
			if glass and SfxLib.since("brk_glass") > 160:
				SfxLib.play_at("brk_glass", _img(p), -8.0, randf_range(0.92, 1.1), 16.0, 110.0)
			col.a = 1.0
			var size := _fx_rng.randf_range(0.35, 0.95) if fx >= 0 else randf_range(0.35, 0.95)
			var life := _fx_rng.randf_range(chip_life.x, chip_life.y) if fx >= 0 else randf_range(chip_life.x, chip_life.y)
			debris.chip(p, v, size * (0.8 if glass else 1.0), life, minf(fy, p.y - 0.4), col, glass, _fx_rng.randi() if fx >= 0 else -1)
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
		queue_cut(b, cut)


## 每帧最多走一步：第一步（有动画的）建下落副本，下一帧第二步截断；没动画的一步做完
func _tick_collapse() -> void:
	if not _col_stage.is_empty():
		_collapse_cut(_col_stage[0], _col_stage[1], _col_stage[2])
		_col_stage = []
		return
	if _col_count == 0:
		return
	var b := _col_pend[_col_head]
	var cut := _col_cut[b]
	if cut >= g.b_cut[b] - 0.01:
		_pop_cut(b)
		_room_falls.erase(b)
		return
	# 先分帧把这栋楼的列信息建好（截断那一帧就只剩删块），大楼晚个十几帧才倒（2026-12-14 DK-02）
	var tp := Time.get_ticks_usec()
	# 当前候选断高只用于预判静态封口。后续合并若改变断口层，提交时自动走逐列路径。
	var ready := g.prep_cols(b, _prep_us, cut)
	_acc("prep", tp)
	if not ready:
		return
	_pop_cut(b)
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
	# 断口上下完整楼的层花样也跟着变，存着的分段全作废，下次都整块重排。
	_cuts.clear()
	_acc("cut", tc)
	# 所有候选都在楼框加一列以内，保守留两列余量。整栋确定在同一镜像时免去逐块比对；
	# 越过低八位层号或纵向列号的编码范围时，不能从楼框推断解码坐标。
	var local_only := false
	if period > 0.0 and cut >= -63.0 * Grid.CS and cut <= 191.0 * Grid.CS and g.b_top[b] <= 191.0 * Grid.CS \
			and z0 >= -1023.0 * Grid.CS and z1 <= 3071.0 * Grid.CS:
		var gap := period * 0.5 - 2.0 * Grid.CS
		local_only = _cam.x > x1 - gap and _cam.x < x0 + gap and _cam.z > z1 - gap and _cam.z < z0 + gap
	_enqueue_cut(redo, local_only)
	if split:
		_touch(b)
	else:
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
	return _col_count + (1 if not _col_stage.is_empty() else 0)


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
		Render.join_air(m)
		m.set_shader_parameter("dk_fall_cut", cut)
		mmi.material_override = m
		mmi.custom_aabb = big_ab
		mmi.set_meta("dk_tex", [snap[1], snap[3]])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		nodes.append(mmi)
		mats.append(m)
	var tn := Time.get_ticks_usec()
	# 同一套材质的几块楼网格参数全一样，共用一份副本。复制要逐项枚举参数，也省去每帧重复写变换。
	var copies := {}
	for e: Array in _intact:
		var ab: AABB = e[3]
		if ab.position.x > x1 or ab.end.x < x0 or ab.position.z > z1 or ab.end.z < z0 or ab.end.y < cut:
			continue
		var src: MeshInstance3D = e[0]
		var c := MeshInstance3D.new()
		c.mesh = src.mesh
		var m2: ShaderMaterial = copies.get(e[2])
		if m2 == null:
			m2 = (e[2] as ShaderMaterial).duplicate()
			m2.set_shader_parameter("dk_fall_on", true)
			m2.set_shader_parameter("dk_fall_bld", b)
			m2.set_shader_parameter("dk_fall_cut", cut)
			copies[e[2]] = m2
			mats.append(m2)
		c.material_override = m2
		c.custom_aabb = big_ab
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		nodes.append(c)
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
	# 槽满和近处下落共用这条发射路径，低档在圈外不创建碎块或大块。
	if compact and not _near_fx(Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5)):
		return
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
			# 断口碎块也计入当前帧，避免与挖孔叠加后突破发射上限。
			_chip_left -= 1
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
			render.urgent[Render.rkey_of(k)] = true
			_set_col(Grid.kx(k), Grid.ky(k), Grid.kz(k), shown.has(k))
			_ram_restore.erase(k)
		if _ram_grid.mat.erase(k):
			_ram_seams(k, cells)
	for k: int in cells:
		if cells[k] != g.ram_cells.get(k):
			_ram_dirty[k] = true
	g.ram_cells = cells
	# 刚放开的预览块可能已在圈外，重新查一轮。
	_trim_clear = 0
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
		# 预览也要按同一幅整城栅格的核心窗口查，否则撞楼预测会错位。
		_ram_grid.raster = g.raster
		_ram_grid.raster_stride = g.raster_stride
		_ram_grid.raster_offset = g.raster_offset
		_ram_grid.raster_core = g.raster_core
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
		# 正式块即使已回收也不能按完好楼生成预览。
		var a: PackedInt64Array = g.ensure(k).duplicate() if g.chunk_ops.has(k) else _ram_grid.voxelize(k)
		_ram_grid.mat[k] = a
		for ball: Vector4 in g.ram_cells[k]:
			var c := Vector3(ball.x, ball.y, ball.z)
			_ram_grid.carve(a, k, c, ball.w, Grid.seed_of(c, ball.w))
		if not _ram_restore.has(k):
			_ram_restore[k] = render.chunk_q.get(k, PackedInt32Array())
			_set_col(cx, cy, cz, true)
			if split:
				_swap_intact(cx * Grid.CS, cz * Grid.CS, (cx + 1) * Grid.CS, (cz + 1) * Grid.CS)
			for i in (0 if split else _intact.size()):
				var tile: Array = _intact[i]
				if tile[4] or _ram_tiles.has(i):
					continue
				var box: AABB = tile[3]
				if box.position.x > (cx + 1) * Grid.CS or box.end.x < cx * Grid.CS \
						or box.position.z > (cz + 1) * Grid.CS or box.end.z < cz * Grid.CS:
					continue
				if _ram_mat == null:
					_ram_mat = tile[2].duplicate() as ShaderMaterial
					Render.join_air(_ram_mat)
				_ram_tiles[i] = tile[0].material_override
				tile[0].material_override = _ram_mat
		render.set_chunk(k, Mesher.mesh(_ram_grid, k, _ram_grid.mat))
		render.urgent[Render.rkey_of(k)] = true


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

# 房间按首击才建破坏世界，提前建整套会额外分配碰撞图和对象池。这里每帧只画一种首击材质。
# 样本随所属地图退树，断线、提前揭幕或切换镜头就撤掉，不能因为预热而延长黑幕或让样本出现在可操作画面。
class DrawSamples extends Node3D:
	var camera: Camera3D
	var covered: Callable
	var intact: ShaderMaterial
	var program: Shader
	var params: Dictionary
	var cast_quad := false
	var sample: GeometryInstance3D
	var times := {"submitted": 0, "completed": 0, "frame_us": [], "build_us": 0}
	var _last := 0

	func _process(_dt: float) -> void:
		var now := Time.get_ticks_usec()
		if sample != null:
			sample.hide()
			sample.queue_free()
			sample = null
			times.frame_us.append(now - _last)
			times.completed += 1
		if (int(times.submitted) >= 4 or not is_instance_valid(camera) or get_viewport().get_camera_3d() != camera
				or not covered.is_valid() or not bool(covered.call())):
			queue_free()
			return
		var at := camera.global_position - camera.global_basis.z * 5.0
		match int(times.submitted):
			0:
				# 完整楼的 DK 变体还需要投影通道。补楼号数据，避免沿用箱体默认 UV2 导致越界读取。
				var arrays := BoxMesh.new().get_mesh_arrays()
				var ids := PackedVector2Array()
				ids.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				arrays[Mesh.ARRAY_TEX_UV2] = ids
				var box := ArrayMesh.new()
				box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var building := MeshInstance3D.new()
				building.mesh = box
				building.material_override = intact
				building.position = at
				sample = building
			1:
				sample = Render.draw_sample(program, params, at, cast_quad)
			_:
				sample = Debris.draw_sample(at, int(times.submitted) == 3, bool(params.get("srgb_in", true)))
				if int(times.submitted) == 3:
					_prime_glass()
		add_child(sample)
		times.submitted += 1
		times.build_us += Time.get_ticks_usec() - now
		_last = now

	# 碎玻璃声在网页上头一次放要当场解码整段，正好卡在第一下打碎玻璃那一帧。趁黑幕先登记好。
	static func _prime_glass() -> void:
		if not OS.has_feature("web"):
			return
		var st := SfxLib.gen_stream("brk_glass")
		if st != null and not AudioServer.is_stream_registered_as_sample(st):
			AudioServer.register_stream_as_sample(st)


# 只借不可变的着色器和只读贴图。调用方提供遮幕条件，实战和压力对照共用样本，不依赖世界实例。
static func warm_draws(host: Node3D, eye: Camera3D, guard: Callable, building: ShaderMaterial,
		quad: Shader, params: Dictionary, shadow: bool) -> Dictionary:
	if (eye == null or not host.is_inside_tree() or not guard.is_valid() or not bool(guard.call())
			or building == null or building.shader == null or quad == null or host.has_node("DkWarmDraws")):
		return {}
	var batch := DrawSamples.new()
	batch.name = "DkWarmDraws"
	batch.camera = eye
	batch.covered = guard
	batch.intact = building
	batch.program = quad
	batch.params = params
	batch.cast_quad = shadow
	batch.process_priority = 900
	batch.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(batch)
	# 精简着色器是现拼的（city_lite.gd 只存弱引用），样本一删就没人拿着，编好的程序跟着释放，第一下打楼又现编一遍，
	# K20 上是 0.4 秒加 0.1 秒。让地图替它拿着，换图时一起放。
	host.set_meta(&"dk_warm_shaders", [building.shader, quad])
	return batch.times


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


## 只读：现在破坏相关的节点各有多少在画，给实测归因用，不要每帧调。
## seen = 落在当前镜头视锥里的，一个节点一次主绘制，投影另算。heaps / boards 是关卡挂的瓦砾堆和跟着倒的广告牌
func draw_counts() -> Dictionary:
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	var planes: Array[Plane] = []
	if eye != null:
		planes = eye.get_frustum()
	var o: Dictionary = render.draw_counts(planes)
	o.merge({"falls": _falls.size(), "fall_nodes": 0, "chip_pages": 0, "dust_pages": 0, "big": int(debris._b_mi.visible),
		"swapped": 0, "swapped_seen": 0, "heaps": 0, "boards": 0, "shown": shown.size()})
	for f: Dictionary in _falls:
		o["fall_nodes"] += (f["nodes"] as Array).size()
	for mi: MultiMeshInstance3D in debris.chips.mis:
		o["chip_pages"] += int(mi.visible)
	for mi2: MultiMeshInstance3D in debris.dust.mis:
		o["dust_pages"] += int(mi2.visible)
	for e: Array in _intact:
		if bool(e[4]) and is_instance_valid(e[0]):
			o["swapped"] += 1
			if (e[0] as MeshInstance3D).is_visible_in_tree() and Render._seen(planes, e[3]):
				o["swapped_seen"] += 1
	var host := get_parent()
	var world: Variant = host.get("world") if host != null else null
	for owner_node: Variant in [host, world]:
		if not is_instance_valid(owner_node) or not (owner_node is Node):
			continue
		for c: Node in (owner_node as Node).get_children():
			if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).visible:
				# 同名节点会被引擎改名，只认名字里带不带。
				o["heaps"] += int(String(c.name).contains("Rubble"))
				o["boards"] += int(String(c.name).contains("DkBoards"))
	return o


func stats_text() -> String:
	var fr := maxi(int(stats["frames"]), 1)
	var bl := maxi(int(stats["blasts"]), 1)
	return "DK 破坏：炸 %d（中 %d）· 同步 均 %.0f / 最大 %d µs · 调度 均 %.2f / 最大 %.2f ms/帧 · 积压 %d 块 · 显示 %d 块 · 四边形 %d · 区域 %d · 碎块 %d · 塌 %d（动画 %d）" % [
		int(stats["blasts"]), int(stats["hit"]), float(stats["sync_us"]) / float(bl), int(stats["sync_max_us"]),
		float(stats["frame_us"]) / float(fr) / 1000.0, float(stats["frame_max_us"]) / 1000.0, _queued.size(), shown.size(),
		int(render.stats["quads"]), render.regions.size(), int(debris.stats["chips"]), int(stats["collapses"]), int(stats["collapses"]) - int(stats["collapse_inst"])]
