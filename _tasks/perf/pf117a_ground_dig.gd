extends RefCounted
## 涩谷地面爆破 G2：规则库（PF-73）。原 city_ground_dig.gd 只作整数校验参考，移到自检目录以免进正式包。用 `const GroundDig := preload("res://_tasks/perf/pf117a_ground_dig.gd")`。
## 方案：docs/性能优化/涩谷地面爆破方案.md §3.2～3.5（格点、分页、整数算法）、§5.1（ground_h 查询）、§7.3～7.4（校验和、快照）。
## 数据：content/map_shibuya/data/ground_dig.bin（CGD1，PF-72 烘焙；格式见 PF-72 报告），只经 Content 接口读，不 preload（规范 §3.10）。
##
## 玩法层（服务端权威）：2 m 格点的坑底高度场 E，按 64 m（32 × 32 格点）分页懒分配，每格点 u16 = 坑底 − 底板（厘米），0xFFFF = 未挖。
## 一次爆炸是一个「碗」：E = max(M, min(E 或 T, f))。取最小值可交换、幂等，所以事件先后、重复都不改结果。
## 这一份和 _tasks/perf/pf58_dig_golden.py（Python 参考实现）逐位一致，G6 的 TS 照这两份移植：
##   - 全部 int（64 位）整数厘米，除法 / 取模只用 fdiv / posmod（向下取整）；不用 Vector3、浮点、随机数、超越函数；
##   - 只有 ground_h（显示和本地落脚）是浮点，它不进一致性比较。
## 防作弊：坑形以服务端为准；客户端这份只用于复算显示和本地预测，不上报结果（方案 §8「已确认」）。
##
## 本卡只出规则库，不接运行时（接入是 G3 / G5）。用法：
##   var dig := GroundDig.new()
##   if not dig.setup(GroundDig.read_from_content(), data.terr, data.n, data.period): push_error(dig.error)
##   var pages := dig.apply_ball(cx, cy, cz, r)              # 一次算完（服务端 / 自检 / 过渡期本机权威）
##   var job := dig.begin_ball(cx, cy, cz, r)                # 分帧：每帧 dig.step(job) 一次，返回 true 后同一帧 dig.commit(job)
##   dig.ground_h(x, z)                                      # 含坑地面高（米），未挖处与 city_data.height() 逐位相同
## 性能：没有 _process；未挖时 ground_h 只多一次判断；一步 ≤ 256 格点 × 碗数（见 step）。

const PACK := "map_shibuya"
const FILE := "data/ground_dig.bin"

# ---- 共享参数表（方案 §3.3，两端共读；shared_table() 给 PF-44 导出用） ----
const LAT_CM := 200            # dig.lat_cm 格点间距
const PAGE_PTS := 32           # dig.page_pts 每页每边格点数
const AREA_HALF_CM := 50400    # dig.area_half_cm 可挖范围 |x|, |z| < 504 m
const PLATE_CM := -1350        # dig.plate_cm 底板（烘焙写进 CGD1 头，这里只做核对）
const K_RC_PM := 800           # dig.k_rc_pm 坑口半径 Rc = r × 800 / 1000
const RC_MAX_CM := 3200        # dig.rc_max_cm
const K_D_PM := 400            # dig.k_d_pm 单发深度 D = r × 400 / 1000
const D_MAX_CM := 1000         # dig.d_max_cm
const R_MIN_CM := 300          # dig.r_min_cm r 小于它不挖
const SWEEP_DIV := 2           # dig.sweep_step = Rc / SWEEP_DIV
const FALL_CM := -1850         # dig.fall_cm 安全平面（底板下 5 m，G3 用）

# ---- 格式常量（CGD1 头里也有，setup 时核对） ----
const SIDE := 512                                                        # 核心 ±512 m 每边格点数
const ORIGIN_CM := -51200                                                # 格点 (0, 0) 的世界坐标
const PAGES_SIDE := 16
const PAGE_COUNT := 256
const PAGE_N := 1024                                                     # 每页格点数
const PAGE_BYTES := 2048
const UNDUG := 0xFFFF
const I_MIN := (-AREA_HALF_CM - ORIGIN_CM) / LAT_CM + 1                  # 5：第一个 x > −504 m 的格点（被除数为正，/ 即向下取整）
const I_MAX := (AREA_HALF_CM - ORIGIN_CM + LAT_CM - 1) / LAT_CM - 1      # 507：最后一个 x < 504 m 的格点
const BAND_ROWS := 8                                                     # 分帧一步 = 一页里 8 行（≤ 256 格点）
const HEADER_SIZE := 72
const PIER_SIZE := 24
const EXTRA_SIZE := 8
const SNAP_MAGIC := "CGS1"
const SNAP_HEADER := 10                                                  # magic 4 + 截止事件号 u32 + 页数 u16
const MASK_BYTES := 128                                                  # 1,024 位
const SEEN_MAX := 256                                                    # 事件号去重保留最近 256 个（§3.5）
const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619

var error := ""                        # setup / decode 失败原因
var header: Dictionary = {}            # CGD1 头字段
var plate_cm := PLATE_CM
var period_cm := 0                     # 循环周期（厘米），0 = 不循环

var _m := PackedByteArray()            # 下限场 M：512² 个 u16（相对底板）
var _terr := PackedByteArray()         # 1 m 地形（u16 厘米 + 5000），与 city_data.terr 共用同一份字节
var _n := 0
var _half := 0
var _period_m := 0.0
var _e: Array[PackedByteArray] = []    # 页号 → E 页（2 KB）；空数组 = 这页没挖过（方案的「页表 −1」）
var _t: Array[PackedByteArray] = []    # 页号 → 这页的 T（u16，相对底板）缓存；第一次被挖 / 查询时算
var _ver := PackedInt32Array()         # 页号 → 提交版本（分帧暂存期间别人先提交了，就改按取最小合并）
var _dug_pages := 0
var _ff_fnv := 0                       # 整页未挖（2048 个 0xFF）的校验和
var _seen: Dictionary = {}
var _seen_ring := PackedInt64Array()
var _seen_head := 0


## 一个事件的分帧作业（begin_* 生成，step 推进，commit 同帧换入）。
class Job:
	extends RefCounted
	var r := 0
	var d := 0
	var rc2 := 0
	var bowls := PackedInt64Array()    # 每碗 7 个：cx, cz, top（= cy − 底板 − D）, i_lo, i_hi, j_lo, j_hi（已截到可挖范围）
	var pages := PackedInt32Array()    # 要处理的页（升序）
	var pi := 0                        # 当前处理到 pages 的下标
	var band := -1                     # 当前页的下一条行带（页内行号 0 / 8 / 16 / 24），−1 = 这页还没开始
	var stage := PackedByteArray()     # 当前页的暂存副本
	var stage_ver := 0
	var stage_changed := 0
	var staged: Dictionary = {}        # 页号 → 改过的暂存页
	var staged_ver: Dictionary = {}    # 页号 → 开始暂存时的页版本
	var changed_points := 0            # 改动的格点数（同一格点被多个碗改算多次）
	var steps := 0                     # 实际干活的步数（T 分配一步 + 每条行带一步）
	var done := false


# ================================================================ 载入

## 从涩谷内容包读 ground_dig.bin。调用方先 Content.ensure(PACK)，离场 Content.release(PACK)。
## 经自动加载节点 /root/Content 调用（不直接写全局名 Content：--check-only 和 -s 自检脚本里那个名字不一定能解析）。
static func read_from_content() -> PackedByteArray:
	var tree := Engine.get_main_loop() as SceneTree
	var content: Node = tree.root.get_node_or_null("Content") if tree != null else null
	if content == null:
		push_error("[ground_dig] 没有自动加载 Content，读不到 %s/%s" % [PACK, FILE])
		return PackedByteArray()
	var bytes: PackedByteArray = content.call("read_bytes", PACK, FILE)
	return bytes


## 解析 CGD1，核对头部常量和 CRC，挂上地形。terr 是 city_data.terr（u16 厘米 + 5000，n × n），period_m 是 city_data.period（米）。
## terr_crc ≥ 0 时与头里的 terr_crc32 比（grid_layers.bin 第 0 层 gzip 尾部就是它，见 gzip_crc32；整份算 CRC 太慢不在运行时做）。
## M 的 CRC：头里的 m_crc32 与 M 的 gzip 尾部 CRC 相同、且 zlib 解压成功（zlib 会按尾部 CRC 校验解压结果），即 M 原始数组的 CRC32 = m_crc32。
func setup(cgd: PackedByteArray, terr: PackedByteArray, n: int, period_m: float, terr_crc: int = -1) -> bool:
	error = ""
	header = {}
	if cgd.size() < HEADER_SIZE or cgd.slice(0, 4).get_string_from_ascii() != "CGD1":
		return _fail("ground_dig.bin 缺失或不是 CGD1（%d 字节）" % cgd.size())
	var h := {
		"version": cgd.decode_u32(4), "lat_cm": cgd.decode_s32(8), "origin_x_cm": cgd.decode_s32(12), "origin_z_cm": cgd.decode_s32(16),
		"side": cgd.decode_u32(20), "page_pts": cgd.decode_u32(24), "area_half_cm": cgd.decode_s32(28), "plate_cm": cgd.decode_s32(32),
		"slope_pm": cgd.decode_u32(36), "bldg_pad_px": cgd.decode_u32(40), "pier_r_cm": cgd.decode_u32(44),
		"n_piers": cgd.decode_u32(48), "n_extra": cgd.decode_u32(52), "m_gz_bytes": cgd.decode_u32(56),
		"terr_crc32": cgd.decode_u32(60), "bid_crc32": cgd.decode_u32(64), "m_crc32": cgd.decode_u32(68),
	}
	if int(h["version"]) != 1:
		return _fail("CGD1 版本 %d 不认识" % int(h["version"]))
	if int(h["lat_cm"]) != LAT_CM or int(h["origin_x_cm"]) != ORIGIN_CM or int(h["origin_z_cm"]) != ORIGIN_CM or int(h["side"]) != SIDE \
			or int(h["page_pts"]) != PAGE_PTS or int(h["area_half_cm"]) != AREA_HALF_CM:
		return _fail("CGD1 头与共享参数表不符：%s" % str(h))
	if int(h["plate_cm"]) != PLATE_CM:
		return _fail("底板 %d 厘米与共享表 dig.plate_cm %d 不符（地形重烘后要同步改表）" % [int(h["plate_cm"]), PLATE_CM])
	var m_len: int = h["m_gz_bytes"]
	var total: int = HEADER_SIZE + m_len + int(h["n_piers"]) * PIER_SIZE + int(h["n_extra"]) * EXTRA_SIZE
	if m_len < 18 or total != cgd.size():
		return _fail("CGD1 长度不对：头算出 %d，实际 %d" % [total, cgd.size()])
	var gz := cgd.slice(HEADER_SIZE, HEADER_SIZE + m_len)
	if gzip_crc32(gz) != int(h["m_crc32"]) or gz.decode_u32(m_len - 4) != SIDE * SIDE * 2:
		return _fail("下限场 M 的 CRC / 长度与头不符")
	var m := gz.decompress(SIDE * SIDE * 2, FileAccess.COMPRESSION_GZIP)
	if m.size() != SIDE * SIDE * 2:
		return _fail("下限场 M 解压失败（%d 字节）" % m.size())
	if n < 4 or terr.size() != n * n * 2:
		return _fail("地形大小不对：n = %d，%d 字节" % [n, terr.size()])
	if terr_crc >= 0 and terr_crc != int(h["terr_crc32"]):
		return _fail("地形 CRC %08x 与 CGD1 头 %08x 不符：地形重烘后要重跑 city_bake.py --bake-dig" % [terr_crc, int(h["terr_crc32"])])
	header = h
	plate_cm = h["plate_cm"]
	_m = m
	_terr = terr
	_n = n
	_half = n / 2
	_period_m = period_m
	period_cm = int(round(period_m * 100.0))
	var ff := PackedByteArray()
	ff.resize(PAGE_BYTES)
	ff.fill(0xFF)
	_ff_fnv = fnv1a32(ff)
	reset()
	return true


## 清空所有坑（离开关卡、重开房间）。T 缓存一起丢掉。
func reset() -> void:
	_e.clear()
	_e.resize(PAGE_COUNT)
	_t.clear()
	_t.resize(PAGE_COUNT)
	for p in PAGE_COUNT:
		_e[p] = PackedByteArray()
		_t[p] = PackedByteArray()
	_ver = PackedInt32Array()
	_ver.resize(PAGE_COUNT)
	_dug_pages = 0
	_seen.clear()
	_seen_ring = PackedInt64Array()
	_seen_ring.resize(SEEN_MAX)
	_seen_ring.fill(-1)
	_seen_head = 0


func _fail(msg: String) -> bool:
	error = msg
	return false


# ================================================================ 共享整数工具（两端各写一份，黄金用例覆盖负数）

## 向下取整除法（b > 0 时与 Python //、TS Math.floor(a / b) 相同；GDScript 的 / 是向零取整）。
static func fdiv(a: int, b: int) -> int:
	var q := a / b
	if a % b != 0 and ((a < 0) != (b < 0)):
		q -= 1
	return q


## 向上取整除法。
static func cdiv(a: int, b: int) -> int:
	return -fdiv(-a, b)


## 非负取模（b > 0 时结果在 [0, b)）。
static func posmod(a: int, b: int) -> int:
	return a - fdiv(a, b) * b


## 把厘米坐标折回循环的那一格 [−P/2, P/2)。
func fold_cm(c: int) -> int:
	if period_cm <= 0:
		return c
	var h := period_cm / 2
	return posmod(c + h, period_cm) - h


## FNV-1a 32 位（逐字节；E 页按小端 u16 存，所以就是「按小端 u16 逐字节」，§7.3）。TS：Math.imul + >>> 0。
static func fnv1a32(b: PackedByteArray) -> int:
	var h := FNV_OFFSET
	for x: int in b:
		h = ((h ^ x) * FNV_PRIME) & 0xFFFFFFFF
	return h


## gzip 流尾部记录的 CRC32（= 解压后原始字节的 CRC32）。grid_layers.bin 每层都是 gzip，第 0 层尾部就是 terr 的 CRC32。
static func gzip_crc32(gz: PackedByteArray) -> int:
	if gz.size() < 18:
		return -1
	return gz.decode_u32(gz.size() - 8)


## 任意字节的 CRC32（借引擎 gzip 压缩出的尾部，原生实现；整份压一遍，只给自检和工具用，运行时别对大数组调）。
static func crc32(b: PackedByteArray) -> int:
	return gzip_crc32(b.compress(FileAccess.COMPRESSION_GZIP))


## 共享参数表（方案 §3.3）。PF-44 导出表按这个字典出 ground_dig 一节（键名与方案一致）。
static func shared_table() -> Dictionary:
	return {
		"dig.lat_cm": LAT_CM, "dig.page_pts": PAGE_PTS, "dig.area_half_cm": AREA_HALF_CM, "dig.plate_cm": PLATE_CM,
		"dig.k_rc_pm": K_RC_PM, "dig.rc_max_cm": RC_MAX_CM, "dig.k_d_pm": K_D_PM, "dig.d_max_cm": D_MAX_CM,
		"dig.r_min_cm": R_MIN_CM, "dig.sweep_div": SWEEP_DIV, "dig.fall_cm": FALL_CM,
		"dig.side": SIDE, "dig.origin_cm": ORIGIN_CM, "dig.band_rows": BAND_ROWS, "dig.seen_max": SEEN_MAX,
	}


## 由 r 推出坑口半径 Rc 和单发深度 D（厘米）。
static func crater(r: int) -> Vector2i:
	return Vector2i(mini(fdiv(r * K_RC_PM, 1000), RC_MAX_CM), mini(fdiv(r * K_D_PM, 1000), D_MAX_CM))


# ================================================================ 格点和页

static func page_of(i: int, j: int) -> int:
	return (j >> 5) * PAGES_SIDE + (i >> 5)


## 偶数整米点的原地面 T（厘米，相对底板）：四周 4 个 1 m 像素的 terr 之和整除 4，再减 5000（§3.2）。x_cm、z_cm 是 200 的倍数（已折回）。
func _t_world(x_cm: int, z_cm: int) -> int:
	var k := ((z_cm / 100 + _half - 1) * _n + x_cm / 100 + _half - 1) * 2
	var s := _terr.decode_u16(k) + _terr.decode_u16(k + 2) + _terr.decode_u16(k + _n * 2) + _terr.decode_u16(k + _n * 2 + 2)
	return s / 4 - 5000 - plate_cm


## 这一页的 T 缓存（32 × 32 个 u16）。新页第一次分配时算，作为单独一步（§6.1）。
func _ensure_t(page: int) -> PackedByteArray:
	var t: PackedByteArray = _t[page]
	if not t.is_empty():
		return t
	t.resize(PAGE_BYTES)
	var pi0 := (page % PAGES_SIDE) * PAGE_PTS
	var pj0 := (page / PAGES_SIDE) * PAGE_PTS
	var n2 := _n * 2
	for lj in PAGE_PTS:
		var row := ((ORIGIN_CM + LAT_CM * (pj0 + lj)) / 100 + _half - 1) * _n
		for li in PAGE_PTS:
			var k := (row + (ORIGIN_CM + LAT_CM * (pi0 + li)) / 100 + _half - 1) * 2
			var s := _terr.decode_u16(k) + _terr.decode_u16(k + 2) + _terr.decode_u16(k + n2) + _terr.decode_u16(k + n2 + 2)
			t.encode_u16((lj * PAGE_PTS + li) * 2, s / 4 - 5000 - plate_cm)
	_t[page] = t
	return t


## 原地面 T（相对底板）。
func t_rel(i: int, j: int) -> int:
	var t: PackedByteArray = _t[page_of(i, j)]
	if not t.is_empty():
		return t.decode_u16(((j & 31) * PAGE_PTS + (i & 31)) * 2)
	return _t_world(ORIGIN_CM + LAT_CM * i, ORIGIN_CM + LAT_CM * j)


## 下限场 M（相对底板）。M = T 即不可挖。
func m_rel(i: int, j: int) -> int:
	return _m.decode_u16((j * SIDE + i) * 2)


## 坑底 E（相对底板），0xFFFF = 未挖。
func e_rel(i: int, j: int) -> int:
	var e: PackedByteArray = _e[page_of(i, j)]
	if e.is_empty():
		return UNDUG
	return e.decode_u16(((j & 31) * PAGE_PTS + (i & 31)) * 2)


## 当前地面格点值 g = 已挖 ? E : T（相对底板）。
func g_rel(i: int, j: int) -> int:
	var e := e_rel(i, j)
	return e if e != UNDUG else t_rel(i, j)


func _g_world(x_cm: int, z_cm: int) -> int:
	var i := fdiv(x_cm - ORIGIN_CM, LAT_CM)
	var j := fdiv(z_cm - ORIGIN_CM, LAT_CM)
	if i >= 0 and i < SIDE and j >= 0 and j < SIDE:
		return g_rel(i, j)
	return _t_world(x_cm, z_cm)


func is_page_dug(page: int) -> bool:
	return not _e[page].is_empty()


func dug_page_count() -> int:
	return _dug_pages


## 挖过的页号（升序）。
func dug_page_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for p in PAGE_COUNT:
		if not _e[p].is_empty():
			out.append(p)
	return out


## 页内容（2 KB，小端 u16，行优先 lj * 32 + li）。没挖过的页返回空数组。给 G4 上传纹理层用（Packed 数组写时复制，调用方改不到这里）。
func page_bytes(page: int) -> PackedByteArray:
	return _e[page]


## 页校验和（§7.3）：FNV-1a 32 over 页的 2,048 字节；没挖过的页按全 0xFF 算。
func page_checksum(page: int) -> int:
	var e: PackedByteArray = _e[page]
	return _ff_fnv if e.is_empty() else fnv1a32(e)


## 常驻内存（字节，估算口径：M + 已分配 E 页 + T 缓存）。
func memory_bytes() -> int:
	var b := _m.size()
	for p in PAGE_COUNT:
		b += _e[p].size() + _t[p].size()
	return b


# ================================================================ 事件（§3.4）

## 事件号去重（§3.5）：第一次见返回 true 并记下；保留最近 SEEN_MAX 个。规则本身幂等，这只是省掉重复计算。
func accept_seq(seq: int) -> bool:
	if _seen.has(seq):
		return false
	var old := _seen_ring[_seen_head]
	if old >= 0:
		_seen.erase(old)
	_seen_ring[_seen_head] = seq
	_seen_head = (_seen_head + 1) % SEEN_MAX
	_seen[seq] = true
	return true


## 球形爆炸：一个碗。cx、cy、cz、r 是服务端量化后的厘米整数；cy 已由服务端钳在当时地面之上（center_cy），客户端不重求。
func begin_ball(cx: int, cy: int, cz: int, r: int) -> Job:
	var c := PackedInt64Array()
	if r >= R_MIN_CM:
		_push3(c, fold_cm(cx), cy, fold_cm(cz))
	return _make_job(c, r)


## 扫掠胶囊 a→b：按切比雪夫长度每 Rc / 2 取一个碗（k = 0..n，含两端），第 k 点 = a + fdiv((b − a)·k, n)。
## a 先折回；b 取离 a 最近的那个像（b' = a + fold(b − a)），所以 a、b 给折回前或折回后的坐标结果都一样。
func begin_sweep(ax: int, ay: int, az: int, bx: int, by: int, bz: int, r: int) -> Job:
	var c := PackedInt64Array()
	if r >= R_MIN_CM:
		var step := fdiv(crater(r).x, SWEEP_DIV)
		var fax := fold_cm(ax)
		var faz := fold_cm(az)
		var dx := fold_cm(bx - ax)
		var dz := fold_cm(bz - az)
		var dy := by - ay
		var n := cdiv(maxi(absi(dx), absi(dz)), step)
		if n <= 0:
			_push3(c, fax, ay, faz)
		else:
			for k in n + 1:
				_push3(c, fold_cm(fax + fdiv(dx * k, n)), ay + fdiv(dy * k, n), fold_cm(faz + fdiv(dz * k, n)))
	return _make_job(c, r)


## 按类型开作业：kind 0 = 球（只用 a），1 = 胶囊。与黄金文件 events 的一项同序：[kind, seq, ax, ay, az, bx, by, bz, r]。
func begin_event(kind: int, ax: int, ay: int, az: int, bx: int, by: int, bz: int, r: int) -> Job:
	if kind == 1:
		return begin_sweep(ax, ay, az, bx, by, bz, r)
	return begin_ball(ax, ay, az, r)


static func _push3(a: PackedInt64Array, x: int, y: int, z: int) -> void:
	a.append(x)
	a.append(y)
	a.append(z)


func _make_job(centers: PackedInt64Array, r: int) -> Job:
	var job := Job.new()
	job.r = r
	var cd := crater(r)
	var rc := cd.x
	job.d = cd.y
	job.rc2 = rc * rc
	var seen := {}
	for b in centers.size() / 3:
		var cx := centers[b * 3]
		var cy := centers[b * 3 + 1]
		var cz := centers[b * 3 + 2]
		var i_lo := maxi(cdiv(cx - rc - ORIGIN_CM, LAT_CM), I_MIN)
		var i_hi := mini(fdiv(cx + rc - ORIGIN_CM, LAT_CM), I_MAX)
		var j_lo := maxi(cdiv(cz - rc - ORIGIN_CM, LAT_CM), I_MIN)
		var j_hi := mini(fdiv(cz + rc - ORIGIN_CM, LAT_CM), I_MAX)
		if i_lo > i_hi or j_lo > j_hi:
			continue
		_push3(job.bowls, cx, cz, cy - plate_cm - job.d)
		_push3(job.bowls, i_lo, i_hi, j_lo)
		job.bowls.append(j_hi)
		for pj in range(j_lo >> 5, (j_hi >> 5) + 1):
			for pi in range(i_lo >> 5, (i_hi >> 5) + 1):
				seen[pj * PAGES_SIDE + pi] = true
	var keys: Array = seen.keys()
	keys.sort()
	for p: int in keys:
		job.pages.append(p)
	job.done = job.pages.is_empty()
	return job


## 推进一步：新页第一次分配 T 算一步，之后每条 8 行的行带（与本事件的碗相交的）算一步，写进这一页的暂存副本。
## 返回 true = 没有剩余工作，可以 commit。一步的格点数 ≤ 256 × 与这条行带相交的碗数（扫掠事件碗多时一步更重，G5 按耗时排）。
func step(job: Job) -> bool:
	while not job.done:
		if job.pi >= job.pages.size():
			job.done = true
			break
		var page := job.pages[job.pi]
		if (_t[page] as PackedByteArray).is_empty():
			_ensure_t(page)
			job.steps += 1
			return false
		if job.band < 0:
			var cur: PackedByteArray = _e[page]
			if cur.is_empty():
				cur = PackedByteArray()
				cur.resize(PAGE_BYTES)
				cur.fill(0xFF)
			else:
				cur = cur.duplicate()
			job.stage = cur
			job.stage_ver = _ver[page]
			job.stage_changed = 0
			job.band = 0
		if job.band >= PAGE_PTS:
			if job.stage_changed > 0:
				job.staged[page] = job.stage
				job.staged_ver[page] = job.stage_ver
				job.changed_points += job.stage_changed
			job.stage = PackedByteArray()
			job.pi += 1
			job.band = -1
			continue
		var r0 := (page / PAGES_SIDE) * PAGE_PTS + job.band
		job.band += BAND_ROWS
		var n := _dig_band(job, page, r0, r0 + BAND_ROWS - 1)
		if n < 0:
			continue
		job.stage_changed += n
		job.steps += 1
		return false
	return true


## 一条行带：碗面 f = top + fdiv(D·d², Rc²)，钳在 M 上，比当前 g 低才写。返回改动格点数；没有碗和这条行带相交返回 −1（不算一步）。
func _dig_band(job: Job, page: int, r0: int, r1: int) -> int:
	var pi0 := (page % PAGES_SIDE) * PAGE_PTS
	var pj0 := (page / PAGES_SIDE) * PAGE_PTS
	var st := job.stage
	job.stage = PackedByteArray()          # 让 st 成为唯一引用，写入时不触发写时复制
	var t: PackedByteArray = _t[page]
	var m := _m
	var bw := job.bowls
	var rc2 := job.rc2
	var d := job.d
	var hit := false
	var changed := 0
	for b in bw.size() / 7:
		var o := b * 7
		var a := maxi(r0, bw[o + 5])
		var z1 := mini(r1, bw[o + 6])
		var c0 := maxi(pi0, bw[o + 3])
		var c1 := mini(pi0 + PAGE_PTS - 1, bw[o + 4])
		if a > z1 or c0 > c1:
			continue
		hit = true
		var cx := bw[o]
		var cz := bw[o + 1]
		var top := bw[o + 2]
		for j in range(a, z1 + 1):
			var dz := ORIGIN_CM + LAT_CM * j - cz
			var dz2 := dz * dz
			if dz2 >= rc2:
				continue
			var lrow := (j - pj0) * PAGE_PTS - pi0
			var mrow := j * SIDE
			for i in range(c0, c1 + 1):
				var dx := ORIGIN_CM + LAT_CM * i - cx
				var d2 := dx * dx + dz2
				if d2 >= rc2:
					continue
				var f := top + (d * d2) / rc2      # D·d² ≥ 0、Rc² > 0：/ 向零取整即向下取整
				var mv := m.decode_u16((mrow + i) * 2)
				if f < mv:
					f = mv
				var li := (lrow + i) * 2
				var e := st.decode_u16(li)
				var g := e if e != UNDUG else t.decode_u16(li)
				if f < g:
					st.encode_u16(li, f)
					changed += 1
	job.stage = st
	return changed if hit else -1


## 提交（同一帧换入所有改动页）。返回改动的页号（升序），调用方接着上传纹理层、核对校验和。
## 暂存期间这页被别的作业或快照先改过（版本变了），就按取最小合并，结果不变（取最小可交换）。
func commit(job: Job) -> PackedInt32Array:
	while not step(job):
		pass
	var out := PackedInt32Array()
	var keys: Array = job.staged.keys()
	keys.sort()
	for page: int in keys:
		var buf: PackedByteArray = job.staged[page]
		var cur: PackedByteArray = _e[page]
		if cur.is_empty():
			_dug_pages += 1
			_e[page] = buf
		elif _ver[page] == int(job.staged_ver[page]):
			_e[page] = buf
		else:
			_e[page] = _merge_min(cur, buf)
		_ver[page] += 1
		out.append(page)
	job.staged.clear()
	return out


func _merge_min(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	var out := a.duplicate()
	for k in range(0, PAGE_BYTES, 2):
		var v := b.decode_u16(k)
		if v < out.decode_u16(k):
			out.encode_u16(k, v)
	return out


## 一次算完一个球形爆炸，返回改动页号。
func apply_ball(cx: int, cy: int, cz: int, r: int) -> PackedInt32Array:
	return commit(begin_ball(cx, cy, cz, r))


func apply_sweep(ax: int, ay: int, az: int, bx: int, by: int, bz: int, r: int) -> PackedInt32Array:
	return commit(begin_sweep(ax, ay, az, bx, by, bz, r))


func apply_event(kind: int, ax: int, ay: int, az: int, bx: int, by: int, bz: int, r: int) -> PackedInt32Array:
	return commit(begin_event(kind, ax, ay, az, bx, by, bz, r))


# ================================================================ 查询

## 整数地面高（绝对厘米）：2 m 格的 4 个角值 g（已挖 E、未挖 T），对角线 (i+1, j)–(i, j+1) 三角插值，fdiv 取整，钳在底板上。
## 给服务端求爆心（cy = max(cy, ground_cm)）和整数口径核对用；未挖处与 1 m 双线性 height() 差几厘米，所以显示和落脚用 ground_h。
func ground_cm(x_cm: int, z_cm: int) -> int:
	var x := fold_cm(x_cm)
	var z := fold_cm(z_cm)
	var x0 := fdiv(x, LAT_CM) * LAT_CM
	var z0 := fdiv(z, LAT_CM) * LAT_CM
	var u := x - x0
	var v := z - z0
	var h := 0
	if u + v <= LAT_CM:
		var g00 := _g_world(x0, z0)
		h = g00 * LAT_CM + (_g_world(x0 + LAT_CM, z0) - g00) * u + (_g_world(x0, z0 + LAT_CM) - g00) * v
	else:
		var g11 := _g_world(x0 + LAT_CM, z0 + LAT_CM)
		h = g11 * LAT_CM + (_g_world(x0, z0 + LAT_CM) - g11) * (LAT_CM - u) + (_g_world(x0 + LAT_CM, z0) - g11) * (LAT_CM - v)
	return maxi(fdiv(h, LAT_CM), 0) + plate_cm


## 服务端口径的爆心高：钳在当时含坑地面之上（§4.1 第 1 步）。
func center_cy(cx: int, cy: int, cz: int) -> int:
	return maxi(cy, ground_cm(cx, cz))


## 含坑地面高（米，§5.1 的 G 再钳底板）。所在 2 m 格的 4 个角都没挖 → 原 1 m 双线性（与 city_data.height() 逐位相同）；
## 否则 4 个角 g = 已挖 ? E : T，按网格同一三角剖分线性插值。瓦砾、楼顶不在这里（city_world 另取最大值）。
func ground_h(x: float, z: float) -> float:
	if _dug_pages == 0:
		return height_raw(x, z)
	var fi := (_wrap1(x) + 512.0) * 0.5
	var fj := (_wrap1(z) + 512.0) * 0.5
	var i := floori(fi)
	var j := floori(fj)
	if i < 0 or j < 0 or i >= SIDE - 1 or j >= SIDE - 1:
		return height_raw(x, z)
	var pa := page_of(i, j)
	var pb := page_of(i + 1, j + 1)
	if _e[pa].is_empty() and _e[pb].is_empty() and _e[page_of(i + 1, j)].is_empty() and _e[page_of(i, j + 1)].is_empty():
		return height_raw(x, z)
	var e00 := e_rel(i, j)
	var e10 := e_rel(i + 1, j)
	var e01 := e_rel(i, j + 1)
	var e11 := e_rel(i + 1, j + 1)
	if e00 == UNDUG and e10 == UNDUG and e01 == UNDUG and e11 == UNDUG:
		return height_raw(x, z)
	var g00 := float(e00 if e00 != UNDUG else t_rel(i, j))
	var g10 := float(e10 if e10 != UNDUG else t_rel(i + 1, j))
	var g01 := float(e01 if e01 != UNDUG else t_rel(i, j + 1))
	var g11 := float(e11 if e11 != UNDUG else t_rel(i + 1, j + 1))
	var u := fi - float(i)
	var v := fj - float(j)
	var h := 0.0
	if u + v <= 1.0:
		h = g00 + (g10 - g00) * u + (g01 - g00) * v
	else:
		h = g11 + (g01 - g11) * (1.0 - u) + (g10 - g11) * (1.0 - v)
	return maxf((h + float(plate_cm)) * 0.01, float(plate_cm) * 0.01)


## 原地形高（米）：与 city_data.height() 同一段代码（未挖处 ground_h 走这里，保证逐位相同）。
func height_raw(x: float, z: float) -> float:
	x = _wrap1(x)
	z = _wrap1(z)
	var fx := x + float(_half) - 0.5
	var fz := z + float(_half) - 0.5
	var i := clampi(int(floor(fx)), 0, _n - 2)
	var j := clampi(int(floor(fz)), 0, _n - 2)
	var ax := clampf(fx - float(i), 0.0, 1.0)
	var az := clampf(fz - float(j), 0.0, 1.0)
	var k := (j * _n + i) * 2
	var h00 := float(_terr.decode_u16(k))
	var h10 := float(_terr.decode_u16(k + 2))
	var h01 := float(_terr.decode_u16(k + _n * 2))
	var h11 := float(_terr.decode_u16(k + _n * 2 + 2))
	return (lerpf(lerpf(h00, h10, ax), lerpf(h01, h11, ax), az) - 5000.0) * 0.01


func _wrap1(v: float) -> float:
	if _period_m <= 0.0:
		return v
	return fposmod(v + _period_m * 0.5, _period_m) - _period_m * 0.5


## 底板高（米）。
func plate_y() -> float:
	return float(plate_cm) * 0.01


# ================================================================ 快照（§7.4）和整页补发（§7.3）

## 编码：CGS1 + u32 截止事件号 + u16 页数；每页 u8 页号 + 128 B 掩码（位 k = 行 × 32 + 列，字节 k >> 3、位 k & 7 低位起）
## + 已挖格点的 u16 值（小端，k 升序）。不压缩（传输层再 deflate）；同一状态编出的字节固定，可做黄金比对。
## pages 为空 = 全部已挖页。整页补发（dig_page_req）就是只含一页的快照。
func encode_pages(pages: PackedInt32Array, upto_seq: int) -> PackedByteArray:
	var ids: PackedInt32Array = pages
	if ids.is_empty():
		ids = dug_page_ids()
	var counts := PackedInt32Array()
	var total := SNAP_HEADER
	for p in ids:
		var e: PackedByteArray = _e[p]
		var c := 0
		if not e.is_empty():
			for k in range(0, PAGE_BYTES, 2):
				if e.decode_u16(k) != UNDUG:
					c += 1
		counts.append(c)
		total += 1 + MASK_BYTES + c * 2
	var out := PackedByteArray()
	out.resize(total)
	out.fill(0)
	for q in 4:
		out[q] = SNAP_MAGIC.unicode_at(q)
	out.encode_u32(4, upto_seq & 0xFFFFFFFF)
	out.encode_u16(8, ids.size())
	var o := SNAP_HEADER
	for n in ids.size():
		var p := ids[n]
		out[o] = p
		var mo := o + 1
		var vo := mo + MASK_BYTES
		var e: PackedByteArray = _e[p]
		if not e.is_empty():
			for k in PAGE_N:
				var v := e.decode_u16(k * 2)
				if v != UNDUG:
					out[mo + (k >> 3)] |= 1 << (k & 7)
					out.encode_u16(vo, v)
					vo += 2
		o += 1 + MASK_BYTES + counts[n] * 2
	return out


func snapshot(upto_seq: int) -> PackedByteArray:
	return encode_pages(PackedInt32Array(), upto_seq)


## 解码并应用。replace = true：整页覆盖（dig_page_req 补发，以服务端为准）；false：逐格点取最小（加入快照与增量交错也不会错）。
## 先整份校验（格式、页号、值必须满足 M ≤ v < T），全部通过才应用；失败返回 −1，error 写原因，状态不变。成功返回截止事件号。
func decode_snapshot(b: PackedByteArray, replace: bool) -> int:
	error = ""
	if b.size() < SNAP_HEADER or b.slice(0, 4).get_string_from_ascii() != SNAP_MAGIC:
		_fail("快照头不对")
		return -1
	var upto := b.decode_u32(4)
	var np := b.decode_u16(8)
	var o := SNAP_HEADER
	var decoded: Dictionary = {}
	var order := PackedInt32Array()
	for n in np:
		if o + 1 + MASK_BYTES > b.size():
			_fail("快照第 %d 页截断" % n)
			return -1
		var p := b[o]
		if decoded.has(p):
			_fail("快照页号 %d 重复" % p)
			return -1
		var mo := o + 1
		var vo := mo + MASK_BYTES
		var t := _ensure_t(p)
		var pi0 := (p % PAGES_SIDE) * PAGE_PTS
		var pj0 := (p / PAGES_SIDE) * PAGE_PTS
		var page := PackedByteArray()
		page.resize(PAGE_BYTES)
		page.fill(0xFF)
		for k in PAGE_N:
			if (b[mo + (k >> 3)] & (1 << (k & 7))) == 0:
				continue
			if vo + 2 > b.size():
				_fail("快照第 %d 页值截断" % n)
				return -1
			var v := b.decode_u16(vo)
			vo += 2
			var mv := m_rel(pi0 + (k & 31), pj0 + (k >> 5))
			if v < mv or v >= t.decode_u16(k * 2):
				_fail("快照页 %d 格点 %d 的值 %d 不在 [M %d, T %d) 内（地图版本不符？）" % [p, k, v, mv, t.decode_u16(k * 2)])
				return -1
			page.encode_u16(k * 2, v)
		decoded[p] = page
		order.append(p)
		o = vo
	if o != b.size():
		_fail("快照长度不对：解析到 %d，实际 %d" % [o, b.size()])
		return -1
	for p in order:
		var page: PackedByteArray = decoded[p]
		var cur: PackedByteArray = _e[p]
		var any := false
		for k in range(0, PAGE_BYTES, 2):
			if page.decode_u16(k) != UNDUG:
				any = true
				break
		if replace:
			if any:
				if cur.is_empty():
					_dug_pages += 1
				_e[p] = page
			elif not cur.is_empty():
				_dug_pages -= 1
				_e[p] = PackedByteArray()
		elif any:
			if cur.is_empty():
				_dug_pages += 1
				_e[p] = page
			else:
				_e[p] = _merge_min(cur, page)
		_ver[p] += 1
	return upto
