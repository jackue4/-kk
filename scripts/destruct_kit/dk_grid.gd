extends RefCounted
## DK 通用场景破坏 · 数据层（和画面无关，联机各机算出来一模一样）。设计见 _tasks/destruct_kit/DESIGN.md。
##
## 世界按 8 米一块（chunk）分，块里 8³ 个 1 米体素。一层 8×8 = 64 个体素正好压进一个 64 位整数（第 z*8+x 位），
## 体素化 / 挖洞 / 找面全是「一层一个整数」的位运算（涩谷老做法是一格一字节、逐格函数调用）：
## · 每层存两种朝向：X 字（第 z*8+x 位）和 T 字（第 x*8+z 位，X 字的 8×8 位转置），找 ±x 面用 T 字和找 ±z 面一个写法。
## · 体素化查「层花样」缓存：一列里同一组楼（在 / 楼板层 / 截断以上）的层长得一样，算一次（6 个整数），后面整层照抄。
## · 爆炸只记账（懒执行）：blast() 只往碰到的块的「操作日志」里记一笔 + 划掉 2 米承重格点，体素化 / 挖洞 / 重建网格
##   都推迟到真的要用（镜头附近要画、或者有人来问碰撞）的时候才做。远处百人乱炸，主线程只花记账的钱。
## · 挖洞结果和操作顺序无关（集合差）。房间重放用种子与操作号，未接房间的本机路径仍按爆点算。
##
## 块数据 PackedInt64Array(48)：第 y 层 = [S_X, B_X, I_X, S_T, B_T, I_T]
##   S 实心（外墙 / 楼板 / 柱）、B 打碎了（原来实心、现在空；挨着它的面画成断面）、I 在楼里（不在 = 室外空气）。
## 故意不写 class_name：用 preload 引用。

const N := 8
const VS := 1.0
const CS := 8.0
const LW := 6
const W_SX := 0
const W_BX := 1
const W_IX := 2
const W_ST := 3
const W_BT := 4
const W_IT := 5
const NOISE_TILES := 8
const REACH := 1.18            # 洞口参差：r × 0.82 以内全掉，r × 1.18 以内按噪声掉一半（和涩谷的 ±18% 一样宽）
const INNER := 0.82
const MAX_PARTS_SIG := 20      # 一列里超过这么多块楼：层花样不缓存（签名放不下），直接算

# ---------- 静态表 ----------
static var CTZ8 := PackedByteArray()     # 8 位数最低的 1 在第几位（0 → 8）
static var NX := PackedInt64Array()      # 噪声 [tile][y] → 64 位（X 字的位序）


static func init_tables() -> void:
	if not CTZ8.is_empty():
		return
	CTZ8.resize(256)
	CTZ8[0] = 8
	for v in range(1, 256):
		var c := 0
		while ((v >> c) & 1) == 0:
			c += 1
		CTZ8[v] = c
	NX.resize(NOISE_TILES * N)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in NOISE_TILES * N:
		NX[i] = (rng.randi() & 0xFFFFFFFF) | ((rng.randi() & 0xFFFFFFFF) << 32)


## 64 位里有几个 1（SWAR；右移后都掩掉符号位）
static func pop64(v: int) -> int:
	v = v - ((v >> 1) & 0x5555555555555555)
	v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
	v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
	return ((v * 0x0101010101010101) >> 56) & 0xFF


## 8×8 位矩阵转置：第 r*8+c 位 ↔ 第 c*8+r 位
static func tr8(x: int) -> int:
	var t := (x ^ (x >> 7)) & 0x00AA00AA00AA00AA
	x = x ^ t ^ (t << 7)
	t = (x ^ (x >> 14)) & 0x0000CCCC0000CCCC
	x = x ^ t ^ (t << 14)
	t = (x ^ (x >> 28)) & 0x00000000F0F0F0F0
	x = x ^ t ^ (t << 28)
	return x


static func key(cx: int, cy: int, cz: int) -> int:
	return ((cx + 1024) << 20) | ((cz + 1024) << 8) | (cy + 64)


static func kx(k: int) -> int:
	return (k >> 20) - 1024


static func kz(k: int) -> int:
	return ((k >> 8) & 0xFFF) - 1024


static func ky(k: int) -> int:
	return (k & 0xFF) - 64


static func colk(cx: int, cz: int) -> int:
	return ((cx + 1024) << 12) | (cz + 1024)


# ---------- 数据源（关卡给）----------
## 楼的占地栅格（1 米一格，值 = 部件号，0 = 没有能拆的楼）+ 部件表 + 楼表。部件 = 一段同高的楼体（涩谷一栋楼一个部件；纽约一块屋顶一个部件）
var r_x0 := 0                  # 栅格第 0 格的世界 x（米，整数）
var r_z0 := 0
var r_w := 0
var r_h := 0
var raster := PackedByteArray()      # u16（小端），默认紧排
# 涩谷已有整城楼号图。只读窗口避免再常驻一张裁剪图，非核心楼仍按空格回答。
var raster_stride := 0
var raster_offset := 0
var raster_core := PackedByteArray()
## 稀疏分块栅格（2026-12-14 旧金山：楼散在 4.5 × 5.8 公里里，整张 1 米栅格要 52 MB）：tiled = true 时不用 raster，
## 改用 r_pool + r_tidx：64 米一块（相对 r_x0 / r_z0），r_tidx[(块行 << 16) | 块列] = 第几块，r_pool 第 s 块 = 字节 s × 8192 起 64 × 64 个 u16（行优先）；
## 没登记的块 = 全 0。整块池是一张数组（不放进字典里一块一块存：字典里的 Packed 数组写一下会复制）
var tiled := false
var r_pool := PackedByteArray()
var r_tidx := {}
const RT := 64
var p_base := PackedFloat32Array()
var p_top := PackedFloat32Array()
var p_floor := PackedFloat32Array()
var p_bld := PackedInt32Array()       # 部件 → 楼号
var p_style := PackedInt32Array()     # 部件 → 样式（关卡自己的调色板下标：碎块颜色用）
var b_top := PackedFloat32Array()     # 楼 → 最高的顶
var b_cut := PackedFloat32Array()     # 楼 → 截断高（塌了以后；初值很大）
var b_rect := PackedInt32Array()      # 楼 → 占地外接框（世界米，x0 z0 x1 z1，含）
var cy_min := -2
var cy_max := 64

# ---------- 状态 ----------
var cols := {}                 # 列号 → 列信息（见 _col）
# PF-182：记过一炸或截断过一次就加一。碰撞和遮挡的答案只跟记过哪些有关，镜头和落脚靠它判断上次的结果还能不能用
var edits := 0
var op_c := PackedVector3Array()
var op_r := PackedFloat32Array()
var op_s := PackedInt32Array()
var chunk_ops := {}            # 块号 → 待消费操作号。空表仍标识受损块，不能按完好楼查询
# 已消费操作只记 8 层球形掩码的并集（每块 64 字节），避免重复打同一堵墙时日志一直增长。
# 记录覆盖范围而非当时的实心交集，截断后新长出的封顶楼板也要按同一组球补挖。
var _coverage := {}
var _refs := PackedInt32Array()
var _free_ops := PackedInt32Array()
var _fold := {}

var mat := {}                  # 块号 → PackedInt64Array(48)（体素化过的）
var applied := {}              # 块号 → 已经挖进去的操作数
var lat := {}                  # 块号 → 64 位：2 米格点还剩哪些（没有 = 全在）
var lat_b := {}                # 块号 → PackedInt32Array(65)：64 个格点各属于哪栋楼（0 = 空）+ 第 64 个 = 有楼的格点掩码
var b_lost := {}               # (楼 << 8 | 层) → 打掉的承重格点数
var b_total := {}              # (楼 << 8 | 层) → 这一层原有的承重格点数（缓存）
var col_dmg := {}              # 列号 → true（列里有块被打过 / 楼塌过：碰撞查询走体素）
var stats := {"vox_us": 0, "carve_us": 0, "voxelized": 0, "carved": 0, "pat_miss": 0, "pat_hit": 0}


# 完整列花样、格点归属、未显示体素都可从烘焙数据和爆点重建。显示中的块由世界另限额，
# 不能淘汰它们的邻面，否则重排会把已打通的邻块当整墙。预建期间单独保住当前一栋的列。
var cache_cap := 2048
var _spare := {}
var _preparing := {}
# 只为同一栋楼按原顺序连续准备的列保留键，不额外持有列数组。交错准备时只能沿用原字典查找。
var _prep_b := -1
var _prep_rect := Vector4i()
var _prep_walls := PackedInt64Array()
# 只在当前楼的连续准备期间保存主列键、上界槽位和两层静态覆盖位。真实断高、爆点与缓存均到提交才取。
var _prep_main := PackedInt64Array()
var _prep_cy := -1000
var _lat_evicted := {}
# 4 KiB 记录列组曾经写过的最高层，沿用块号低八位（负楼层偏移 64）。只增不减，
# 列号相撞最多多扫几层。冷块淘汰、格点归属转存和重复 setup 都不能降低此上界。
var _cut_high := PackedByteArray()
var evictions := 0


static func oldest(table: Dictionary) -> int:
	for k: int in table:
		return k
	return -1


func _pixel(wi: int, wj: int) -> int:
	if raster_stride == 0:
		return raster.decode_u16((wj * r_w + wi) << 1)
	var b := raster.decode_u16((raster_offset + wj * raster_stride + wi) << 1)
	return b if b < raster_core.size() and raster_core[b] == 1 else 0


func release_chunk(k: int) -> void:
	_spare.erase(k)
	if mat.erase(k):
		# 保留已消费的游标，冷读重放旧操作不能再喷碎块或把邻块当成新挖的。
		evictions += 1


func pin_chunk(k: int) -> void:
	_spare.erase(k)


static func _cut_slot(ck: int) -> int:
	# 混入横向坐标，避免同一排的所有列都挤在一个槽中。
	return (ck + (ck >> 12) * 131) & 4095


func _mark_cut_layer(k: int) -> void:
	# 临时飞行预览网格不做 setup、也不截断，不必为其分配索引。
	if not _cut_high.is_empty():
		var slot := _cut_slot(k >> 8)
		if (k & 255) > _cut_high[slot]:
			_cut_high[slot] = k & 255


func setup() -> void:
	init_tables()
	# 只能从空状态开始跟踪。有既有缓存却没有索引时，截断仍按原楼顶上界逐层检查。
	if _cut_high.is_empty() and applied.is_empty() and lat_b.is_empty() and _lat_evicted.is_empty():
		_cut_high.resize(4096)
		_cut_high.fill(0)
	if b_cut.size() != b_top.size():
		b_cut.resize(b_top.size())
		b_cut.fill(1.0e6)


# ---------- 列信息：10×10 像素窗（块 + 外圈一格）里各部件的位行 ----------
## [0 部件表, 1 X 行（每部件 10 行 × 10 位：行 = z -1..8、位 = x -1..8）, 2 T 行（行 = x、位 = z）, 3 柱位（X 字）, 4 柱位（T 字），
##  5 层花样缓存 {签名: PackedInt64Array(6)}, 6 格点部件（16 个：2 米格点 (1,3,5,7) 米处）, 7 块内有体素的部件（位）,
##  8 各块 8 层的花样表 {cy: [8 个 PackedInt64Array]}]
func _col(cx: int, cz: int) -> Array:
	var ck := colk(cx, cz)
	var ci: Variant = cols.get(ck)
	if ci == null and not _preparing.is_empty():
		ci = _preparing.get(ck)
	if ci != null:
		return ci
	return _build_col(cx, cz, ck)


# 只在确认两张表都没有时构造。准备流程已经检查过同一列，传入原键，避免冷列再次查表。
func _build_col(cx: int, cz: int, ck: int) -> Array:
	var parts := PackedInt32Array()
	var rx := PackedInt32Array()
	var rt := PackedInt32Array()
	var colx := 0
	var latp := PackedInt32Array()
	latp.resize(16)
	var inner := 0
	# 同一部件通常覆盖连续多格，只在编号改变时从有序表找它，避免每列分配临时字典。
	var previous := 0
	var n := -1
	var px0 := cx * 8 - 1
	var pz0 := cz * 8 - 1
	var wi0 := px0 - r_x0
	var wj0 := pz0 - r_z0
	# 稀疏栅格的窗口最多跨四块。仅在这条路径分配偏移表，缺块仍作空格处理。
	var ti0 := wi0 >> 6
	var tj0 := wj0 >> 6
	var toff := PackedInt32Array()
	var any_t := not tiled
	if tiled:
		toff.resize(4)
		toff.fill(-1)
		for q in 4:
			var sl: Variant = r_tidx.get(((tj0 + (q >> 1)) << 16) | (ti0 + (q & 1)))
			if sl != null:
				toff[q] = int(sl) << 13
				any_t = true
	var filtered := raster_stride != 0
	var core_count := raster_core.size()
	var stride := raster_stride if filtered else r_w
	var offset := raster_offset if filtered else 0
	var whole := not tiled and wi0 >= 0 and wi0 + 10 <= r_w
	var first := maxi(0, -wi0)
	var stop := mini(10, r_w - wi0)
	var end_z := mini(10, r_h - wj0) if any_t else 0
	# 内圈八行最多两排柱。整窗只按世界坐标算一次纵向首排，后面用已有行位判断，省去逐行正模。
	var pillar_x := (65 << posmod(-px0 - 1, 6)) & 255
	var pillar_z := posmod(-pz0 - 1, 6)
	var pj := maxi(0, -wj0)
	while pj < end_z:
		var wj := wj0 + pj
		var row := offset + wj * stride
		var next_z := pj + 1
		var left := 0
		var middle := 0
		var right := 0
		if whole:
			# 连续楼面常有多行相同。完整比较十格的二十字节，不能用哈希猜测；
			# 行首按原图跨度移动，裁剪边缘和稀疏块仍逐行解码，绝不越界读邻行。
			var at := (row + wi0) << 1
			left = raster.decode_s64(at)
			middle = raster.decode_s64(at + 8)
			right = raster.decode_u32(at + 16)
			while next_z < end_z:
				at += stride << 1
				if raster.decode_s64(at) != left or raster.decode_s64(at + 8) != middle or raster.decode_u32(at + 16) != right:
					break
				next_z += 1
			# 已比较完整行，连续空行不必再解十个部件号。跳过时保留前一有效部件的序号。
			if (left | middle | right) == 0:
				pj = next_z
				continue
			# 仅十行相同且十格全同号时整窗填表。重复的两种编号不能当成同一部件。
			if pj == 0 and next_z == 10 and left == middle and left == ((right << 32) | right) and (right >> 16) == (right & 65535):
				var single := right & 65535
				if not filtered or (single < core_count and raster_core[single] == 1):
					parts.append(single)
					rx.resize(10)
					rt.resize(10)
					rx.fill(0x3ff)
					rt.fill(0x3ff)
					latp.fill(single)
					inner = 1
					# 纵向每隔六米重复一行柱，平移到首行后高出八行的位自然移出 64 位字。
					colx = (pillar_x | (pillar_x << 48)) << (pillar_z * 8)
				break
			# 完整行判重时已经读齐十格。按四、四、两格的边界跳过全空首尾，不改变非空部件次序。
			first = 0 if left else (4 if middle else 8)
			stop = 10 if right else (8 if middle else 4)
		var rows := (1 << next_z) - (1 << pj)
		var occupied := 0
		var next_x := first
		while next_x < stop:
			var pi := next_x
			next_x += 1
			var p := 0
			if whole:
				# 小端字从低位取，符号扩展后再掩回 u16，保留 32768 至 65535 的部件号。
				var word := left if pi < 4 else (middle if pi < 8 else right)
				word >>= (pi & 3) << 4
				p = word & 65535
				# 完整行的首尾都按双格对齐，相邻两格同号就合写横向位，保留纵向各列及承重点原序。
				if (pi & 1) == 0 and ((word >> 16) & 65535) == p:
					next_x += 1
					# 两个半字相同且前两格同号时整组四格一致。末尾只读了两格，不能借用高位。
					if (pi == 0 or pi == 4) and (word & 0xffffffff) == ((word >> 32) & 0xffffffff):
						next_x += 2
			elif tiled:
				var wi := wi0 + pi
				var o := toff[(((wj >> 6) - tj0) << 1) | ((wi >> 6) - ti0)]
				if o < 0:
					continue
				p = r_pool.decode_u16(o + ((((wj & 63) << 6) | (wi & 63)) << 1))
			else:
				p = raster.decode_u16((row + wi0 + pi) << 1)
			if p == 0:
				continue
			if p != previous:
				# previous 只记已通过的编号，连续同号无需重复查核心区。稀疏图仍用原始部件号。
				if not tiled and filtered and (p >= core_count or raster_core[p] != 1):
					continue
				previous = p
				n = parts.find(p)
				if n < 0:
					n = parts.size()
					parts.append(p)
					rx.resize(rx.size() + 10)
					rt.resize(rt.size() + 10)
			var block := n * 10
			var span := (1 << next_x) - (1 << pi)
			rx[block + pj] |= span
			rt[block + pi] |= rows
			if next_x > pi + 1:
				rt[block + pi + 1] |= rows
				if next_x == pi + 4:
					rt[block + pi + 2] |= rows
					rt[block + pi + 3] |= rows
			if (span & 0x1fe) != 0 and (rows & 0x1fe) != 0:
				inner |= 1 << n
				occupied |= (span >> 1) & 255
				# 承重点只在横纵坐标 2、4、6、8 的交点。整组不含采样行时不必逐个检查横向点。
				if (span & 0x154) == 0 or (rows & 0x154) == 0:
					continue
				for a in range(maxi(0, (pi - 1) >> 1), (next_x - 1) >> 1):
					if rows & 4:
						latp[a] = p
					if rows & 16:
						latp[a + 4] = p
					if rows & 64:
						latp[a + 8] = p
					if rows & 256:
						latp[a + 12] = p
		# 只复制该部件本行的位，纵向位图已一次写全。保留首次出现顺序及每列独立缓存。
		if next_z > pj + 1:
			for i in parts.size():
				var bits := rx[i * 10 + pj]
				if bits != 0:
					for j in range(pj + 1, next_z):
						rx[i * 10 + j] = bits
		var pillars := occupied & pillar_x
		if pillars != 0:
			# 行零和行九是外圈，不可把后者算成第二排柱。移位后第零、六位对应首排和下一排。
			var hits := (rows & 0x1fe) >> (pillar_z + 1)
			if hits & 1:
				colx |= pillars << (pillar_z * 8)
			if hits & 64:
				colx |= pillars << (pillar_z * 8 + 48)
		pj = next_z
	var out := [parts, rx, rt, colx, tr8(colx), {}, latp, inner, {}]
	if cols.size() >= cache_cap:
		cols.erase(oldest(cols))
	cols[ck] = out
	return out


## 一层（中心高 wy）的签名：每个部件 3 位（在 / 楼板层 / 截断以上）
func _sig(parts: PackedInt32Array, wy: float) -> int:
	var sig := 0
	for i in parts.size():
		var p := parts[i]
		var base := p_base[p]
		if wy < base:
			continue
		var top := p_top[p]
		if wy > top:
			continue
		var cut := b_cut[p_bld[p]]
		if wy > cut:
			sig |= 4 << (3 * i)
			continue
		var s := 1
		var fh := p_floor[p]
		if wy > minf(top, cut) - VS or fposmod(wy - (base + 1.0), fh) > fh - VS:
			s |= 2
		sig |= s << (3 * i)
	return sig


## 层花样：签名 → [S_X B_X I_X S_T B_T I_T]
func _pattern(ci: Array, sig: int) -> PackedInt64Array:
	var cache: Dictionary = ci[5]
	var parts: PackedInt32Array = ci[0]
	var cacheable := parts.size() <= MAX_PARTS_SIG
	if cacheable:
		var hit: Variant = cache.get(sig)
		if hit != null:
			stats["pat_hit"] += 1
			return hit
	stats["pat_miss"] += 1
	var rx: PackedInt32Array = ci[1]
	var colx: int = ci[3]
	var s := 0
	var b := 0
	var ins := 0
	var wall_in := 0          # 非楼板层的楼内（柱位只在这些里立）
	for i in parts.size():
		var st := (sig >> (3 * i)) & 7
		if st == 0:
			continue
		var r0 := i * 10
		for z in 8:
			var ic := rx[r0 + z + 1]
			if ic == 0:
				continue
			var inn := ((ic >> 1) & 0xFF) << (z * 8)
			ins |= inn
			if st & 4:
				b |= inn                   # 截断以上：打碎了
				continue
			if st & 2:
				s |= inn                   # 楼板：整片实心
			else:
				# 外墙：这个部件自己的轮廓（4 邻有一个不是它就是墙）
				var nb := (ic << 1) & (ic >> 1) & rx[r0 + z] & rx[r0 + z + 2]
				s |= (((ic & ~nb) >> 1) & 0xFF) << (z * 8)
				wall_in |= inn
	s |= wall_in & colx
	b &= ~s
	var out := PackedInt64Array([s, b, ins, tr8(s), tr8(b), tr8(ins)])
	if cacheable:
		cache[sig] = out
	return out


## 这块的 y 范围里有没有能拆的楼体（列里块内的部件）
func _has_content(ci: Array, cy: int) -> bool:
	var inner: int = ci[7]
	if inner == 0:
		return false
	var parts: PackedInt32Array = ci[0]
	var y0 := float(cy) * CS
	var y1 := y0 + CS
	for i in parts.size():
		if (inner >> i) & 1 == 0:
			continue
		var p := parts[i]
		if p_base[p] < y1 and p_top[p] > y0:
			return true
	return false


# ---------- 体素化 / 挖 ----------

## 一列第 cy 块 8 层的层花样（缓存在列信息里；楼塌了截断高变了由 set_cut 清掉）
func layers(ci: Array, cy: int) -> Array:
	var lc: Dictionary = ci[8]
	var v: Variant = lc.get(cy)
	if v != null:
		return v
	var parts: PackedInt32Array = ci[0]
	var out: Array = []
	for y in N:
		out.append(_pattern(ci, _sig(parts, float(cy * N + y) * VS + VS * 0.5)))
	lc[cy] = out
	return out


func voxelize(k: int) -> PackedInt64Array:
	var t0 := Time.get_ticks_usec()
	var ls := layers(_col(kx(k), kz(k)), ky(k))
	var arr := PackedInt64Array()
	for y in N:
		arr.append_array(ls[y])
	if _spare.size() >= cache_cap:
		release_chunk(oldest(_spare))
	_spare[k] = true
	# 冷读与截断都从新的层花样恢复，旧洞不再次触发碎块、邻块脏标记或承重扣减。
	if _coverage.has(k):
		var old: PackedInt64Array = _coverage[k]
		for y in N:
			var j := y * LW
			var removed := arr[j + W_SX] & old[y]
			if removed != 0:
				var t := tr8(removed)
				arr[j + W_SX] &= ~removed
				arr[j + W_BX] |= removed
				arr[j + W_ST] &= ~t
				arr[j + W_BT] |= t
	mat[k] = arr
	if not applied.has(k):
		# 游标首次落在该层时记高，后续重放只增加操作数，冷回收不删除游标。
		_mark_cut_layer(k)
		applied[k] = 0
	stats["voxelized"] += 1
	stats["vox_us"] += Time.get_ticks_usec() - t0
	return arr


## 块 k 现在的体素（没体素化就体素化，记着没挖的操作补挖）。没被打过的块返回空数组。
## 返回挖掉的体素数放在 last_removed（调度器判断要不要重排）
var last_removed := 0
var rem_layers := 0            # 上一次 ensure 里哪些层挖掉了东西（位）
var rem_or := 0                # 挖掉的 X 字并起来（判断碰没碰块的边：邻块要不要重排）
var rem_log := PackedInt64Array()   # log_rem 时：[块号, 层, 挖掉的 X 字, 操作号] 一组四个（碎块从真挖掉的位置、按那一炸的方向飞出去）
var log_rem := false
var _cur_op := -1
## 画面要变的块：块号 → [挖掉的层位, 挖掉的 X 字并]（不管是谁调的 ensure —— 调度器、碰撞查询、落脚查询 —— 挖掉了东西都记在这；调度器重排时取走）
var vis_dirty := {}

func ensure(k: int) -> PackedInt64Array:
	last_removed = 0
	rem_layers = 0
	rem_or = 0
	var arr: Variant = mat.get(k)
	if arr == null:
		if not chunk_ops.has(k):
			return PackedInt64Array()
		arr = voxelize(k)
	var ops: Variant = chunk_ops.get(k)
	if ops != null:
		var a: PackedInt64Array = arr
		var po: PackedInt32Array = ops
		if not po.is_empty():
			var mask: PackedInt64Array = _coverage.get(k, PackedInt64Array())
			if mask.is_empty():
				mask.resize(N)
			for o in po:
				_cur_op = o
				last_removed += carve(a, k, op_c[o], op_r[o], op_s[o], mask)
				_refs[o] -= 1
				if _refs[o] == 0:
					_free_ops.append(o)
			_coverage[k] = mask
			_fold.erase(k)
			chunk_ops[k] = PackedInt32Array()
			applied[k] += po.size()
			mat[k] = a
			if last_removed > 0:
				var dv: Variant = vis_dirty.get(k)
				if dv == null:
					vis_dirty[k] = PackedInt64Array([rem_layers, rem_or])
				else:
					var d: PackedInt64Array = dv
					d[0] |= rem_layers
					d[1] |= rem_or
					vis_dirty[k] = d
			return a
	return arr


# 持续轰炸画面外同一块时，调度器在预算内主动合并，避免回看或碰撞时重播长历史。
func fold_pending(deadline: int) -> void:
	while not _fold.is_empty() and Time.get_ticks_usec() < deadline:
		var k := oldest(_fold)
		var logging := log_rem
		log_rem = false
		ensure(k)
		log_rem = logging


## 球（r × 0.82 以内全掉，到 r × 1.18 按噪声掉一半）里的实心体素打掉（S → B）。先按 X 字一行行算出这一层要掉的，
## T 字用转置（两种朝向保证一致）
func carve(arr: PackedInt64Array, k: int, c: Vector3, r: float, seed: int, mask := PackedInt64Array()) -> int:
	var t0 := Time.get_ticks_usec()
	var org := Vector3(float(kx(k)), float(ky(k)), float(kz(k))) * CS
	var cl := (c - org) / VS - Vector3(0.5, 0.5, 0.5)
	var ro := r * REACH / VS
	var ri := r * INNER / VS
	var ro2 := ro * ro
	var ri2 := ri * ri
	var y0 := maxi(0, int(ceil(cl.y - ro)))
	var y1 := mini(N - 1, int(floor(cl.y + ro)))
	var z0 := maxi(0, int(ceil(cl.z - ro)))
	var z1 := mini(N - 1, int(floor(cl.z + ro)))
	var tile := (absi((seed * 7919) ^ (k * 104729)) % NOISE_TILES) * N
	var n := 0
	for y in range(y0, y1 + 1):
		var dy := float(y) - cl.y
		var ry := ro2 - dy * dy
		if ry <= 0.0:
			continue
		var o := y * LW
		var s := arr[o + W_SX]
		if s == 0 and mask.is_empty():
			continue
		var ryi := ri2 - dy * dy
		var nz := NX[tile + y]
		var m := 0
		for z in range(z0, z1 + 1):
			var dz := float(z) - cl.z
			var rr := ry - dz * dz
			if rr <= 0.0:
				continue
			var w := sqrt(rr)
			var a := maxi(0, int(ceil(cl.x - w)))
			var bb := mini(N - 1, int(floor(cl.x + w)))
			if a > bb:
				continue
			var row := (((1 << (bb - a + 1)) - 1) << a) & ((nz >> (z * 8)) & 0xFF)
			var rri := ryi - dz * dz
			if rri > 0.0:
				var wi := sqrt(rri)
				var ai := maxi(0, int(ceil(cl.x - wi)))
				var bi := mini(N - 1, int(floor(cl.x + wi)))
				if ai <= bi:
					row |= ((1 << (bi - ai + 1)) - 1) << ai
			m |= row << (z * 8)
		if not mask.is_empty():
			mask[y] |= m
		var rem := s & m
		if rem == 0:
			continue
		rem_layers |= 1 << y
		rem_or |= rem
		if log_rem:
			rem_log.append(k)
			rem_log.append(y)
			rem_log.append(rem)
			rem_log.append(_cur_op)
		arr[o + W_SX] = s & ~rem
		arr[o + W_BX] = arr[o + W_BX] | rem
		var rt := tr8(rem)
		arr[o + W_ST] = arr[o + W_ST] & ~rt
		arr[o + W_BT] = arr[o + W_BT] | rt
		n += pop64(rem)
	stats["carve_us"] += Time.get_ticks_usec() - t0
	stats["carved"] += n
	return n


# ---------- 爆炸记账（同步、便宜）----------

## 种子由爆点和半径算（各机一样，不靠计数器）
static func seed_of(c: Vector3, r: float) -> int:
	var q := Vector3i(int(round(c.x * 4.0)), int(round(c.y * 4.0)), int(round(c.z * 4.0)))
	return absi((q.x * 73856093) ^ (q.y * 19349663) ^ (q.z * 83492791) ^ (int(r * 64.0) * 2654435761)) & 0x3FFFFFFF


## 记一笔球形爆破：碰到的有楼的块记进操作日志、2 米承重格点划掉。
## 返回 {keys: 碰到的块, lost: [块号, 新划掉的格点位] 交替, blds: {楼: {层: true}}, op}；没碰到楼 → keys 为空
func blast(c: Vector3, r: float, visual_seed := -1) -> Dictionary:
	var ro := r * REACH
	var keys := PackedInt64Array()
	var lost := PackedInt64Array()
	var blds := {}
	var oid := -1
	var cx0 := int(floor((c.x - ro) / CS))
	var cx1 := int(floor((c.x + ro) / CS))
	var cz0 := int(floor((c.z - ro) / CS))
	var cz1 := int(floor((c.z + ro) / CS))
	var cy0 := maxi(cy_min, int(floor((c.y - ro) / CS)))
	var cy1 := mini(cy_max, int(floor((c.y + ro) / CS)))
	var r2 := r * r
	var ro2 := ro * ro
	for cx in range(cx0, cx1 + 1):
		var bx0 := float(cx) * CS
		var dxx := maxf(maxf(bx0 - c.x, c.x - bx0 - CS), 0.0)
		for cz in range(cz0, cz1 + 1):
			var bz0 := float(cz) * CS
			var dzz := maxf(maxf(bz0 - c.z, c.z - bz0 - CS), 0.0)
			var dxz := dxx * dxx + dzz * dzz
			if dxz > ro2:
				continue
			var ci := _col(cx, cz)
			if int(ci[7]) == 0:
				continue
			for cy in range(cy0, cy1 + 1):
				var by0 := float(cy) * CS
				var dyy := maxf(maxf(by0 - c.y, c.y - by0 - CS), 0.0)
				if dxz + dyy * dyy > ro2:
					continue
				var k := key(cx, cy, cz)
				var lb := _lat_b(k, ci, cy)
				var content := lb[64]
				if visual_seed >= 0:
					# 原缓存末格只有 32 位。重放从楼号真值还原高位，避免第 31 位符号扩展误伤别栋楼。
					content &= 0xffffffff
					for bit in range(32, 64):
						if lb[bit] != 0:
							content |= 1 << bit
				if content == 0 and not _has_content(ci, cy):
					continue
				if oid < 0:
					oid = _take_op(c, r, visual_seed if visual_seed >= 0 else seed_of(c, r))
				_log_op(k, oid)
				col_dmg[colk(cx, cz)] = true
				keys.append(k)
				if content == 0:
					continue
				# 承重格点：每行 4 个点（x = 1 3 5 7 米），按球的截面算出这一行哪几个在 r 以内
				var have: int = lat.get(k, -1)
				var span := 0
				if visual_seed >= 0:
					# 房间爆点已经量化，按厘米整数核对格心。噪声种子不参与判定，切面和瓦砾另等权威结果。
					span = _replay_span(c, r, cx, cy, cz)
				else:
					var lc := c - Vector3(bx0, by0, bz0)
					for gc in 4:
						var dy := 1.0 + 2.0 * float(gc) - lc.y
						var ry := r2 - dy * dy
						if ry < 0.0:
							continue
						for gb in 4:
							var dz := 1.0 + 2.0 * float(gb) - lc.z
							var rr := ry - dz * dz
							if rr < 0.0:
								continue
							var w := sqrt(rr)
							var a0 := maxi(0, int(ceil((lc.x - w - 1.0) * 0.5)))
							var a1 := mini(3, int(floor((lc.x + w - 1.0) * 0.5)))
							if a0 <= a1:
								span |= (((1 << (a1 - a0 + 1)) - 1) << a0) << (gb * 4 + gc * 16)
				var gone := span & have & content
				if gone == 0:
					continue
				lat[k] = have & ~gone
				lost.append(k)
				lost.append(gone)
				var last_b := 0
				var cnt := 0
				for byte in 8:
					var bb := (gone >> (byte * 8)) & 0xFF
					while bb != 0:
						var bi := CTZ8[bb]
						bb &= bb - 1
						var b := lb[byte * 8 + bi]
						if b != last_b:
							if cnt > 0:
								_lose(blds, last_b, cy, cnt)
							last_b = b
							cnt = 0
						cnt += 1
				if cnt > 0:
					_lose(blds, last_b, cy, cnt)
	return {"keys": keys, "lost": lost, "blds": blds, "op": oid}


## 房间重放用的记账（PF-182）。剩余比例和截断都由服务端给，本机的承重格点没有人读，所以不查格点归属，也不数掉了几个，
## 那两步占一炸记账的大半。命中哪些块、操作号、种子和挖洞日志都与 blast() 相同，洞和碰撞不变。
func record(c: Vector3, r: float, visual_seed: int) -> Dictionary:
	var ro := r * REACH
	var ro2 := ro * ro
	var keys := PackedInt64Array()
	var oid := -1
	var cy0 := maxi(cy_min, int(floor((c.y - ro) / CS)))
	var cy1 := mini(cy_max, int(floor((c.y + ro) / CS)))
	var cz0 := int(floor((c.z - ro) / CS))
	var cz1 := int(floor((c.z + ro) / CS))
	for cx in range(int(floor((c.x - ro) / CS)), int(floor((c.x + ro) / CS)) + 1):
		var bx0 := float(cx) * CS
		var dxx := maxf(maxf(bx0 - c.x, c.x - bx0 - CS), 0.0)
		for cz in range(cz0, cz1 + 1):
			var bz0 := float(cz) * CS
			var dzz := maxf(maxf(bz0 - c.z, c.z - bz0 - CS), 0.0)
			var dxz := dxx * dxx + dzz * dzz
			if dxz > ro2:
				continue
			var ci := _col(cx, cz)
			if int(ci[7]) == 0:
				continue
			# 单部件的列内圈非空就是它，同列各层直接比高，不用逐层进函数。
			var parts: PackedInt32Array = ci[0]
			var single := parts.size() == 1
			var base := p_base[parts[0]]
			var top := p_top[parts[0]]
			var ck := colk(cx, cz)
			var hit := false
			for cy in range(cy0, cy1 + 1):
				var by0 := float(cy) * CS
				var dyy := maxf(maxf(by0 - c.y, c.y - by0 - CS), 0.0)
				if dxz + dyy * dyy > ro2:
					continue
				# 有格点落在楼里的块必有楼体，所以只问楼体和 blast() 里两样都问的结果一样。
				if not (base < by0 + CS and top > by0 if single else _has_content(ci, cy)):
					continue
				if oid < 0:
					oid = _take_op(c, r, visual_seed)
				# 块号高位就是列号
				var k := (ck << 8) | (cy + 64)
				_log_op(k, oid)
				keys.append(k)
				hit = true
			if hit:
				col_dmg[ck] = true
	return {"keys": keys, "op": oid}


func _take_op(c: Vector3, r: float, seed: int) -> int:
	edits += 1
	# 共享同一炸点的块全部消费后才能复用槽位；尚未抽取碎块的日志还引用原方向和力度。
	# 先保留一小段顺序历史供联机回放核验原始种子和操作数，长局再使用回收槽。
	if op_c.size() < 256 or _free_ops.is_empty() or not rem_log.is_empty():
		op_c.append(c)
		op_r.append(r)
		op_s.append(seed)
		_refs.append(0)
		return op_c.size() - 1
	var oid := _free_ops[-1]
	_free_ops.resize(_free_ops.size() - 1)
	op_c[oid] = c
	op_r[oid] = r
	op_s[oid] = seed
	return oid


func _log_op(k: int, oid: int) -> void:
	_refs[oid] += 1
	var ops: Variant = chunk_ops.get(k)
	# 截断新块共用只读空表，首次命中必须给本块单独建表，不能把操作串到邻块。
	if ops == null or (ops as PackedInt32Array).is_empty():
		chunk_ops[k] = PackedInt32Array([oid])
		return
	var po: PackedInt32Array = ops
	po.append(oid)
	chunk_ops[k] = po
	if po.size() >= 12:
		_fold[k] = true


# 对齐服务端 x50、半径百分米和 x + 4z + 16y 位序。球面上的点也计入损失。
static func _replay_span(c: Vector3, r: float, cx: int, cy: int, cz: int) -> int:
	var x0 := cx * 800 + 100 - 2 * roundi(c.x * 50.0)
	var y0 := cy * 800 + 100 - 2 * roundi(c.y * 50.0)
	var z0 := cz * 800 + 100 - 2 * roundi(c.z * 50.0)
	var radius := roundi(r * 100.0)
	var span := 0
	for iy in 4:
		var dy := y0 + 200 * iy
		for iz in 4:
			var dz := z0 + 200 * iz
			var remains := radius * radius - dy * dy - dz * dz
			if remains < 0:
				continue
			for ix in 4:
				var dx := x0 + 200 * ix
				if dx * dx <= remains:
					span |= 1 << (ix + 4 * iz + 16 * iy)
	return span


func _lose(blds: Dictionary, b: int, cy: int, n: int) -> void:
	var lk := (b << 8) | (cy - cy_min)
	b_lost[lk] = int(b_lost.get(lk, 0)) + n
	var e: Variant = blds.get(b)
	if e == null:
		blds[b] = {cy: true}
	else:
		(e as Dictionary)[cy] = true


## 块里 64 个 2 米格点各属于哪栋楼（按当前截断高；截断以上 = 0），第 64 个 = 有楼的格点掩码
func _lat_b(k: int, ci: Array, cy: int) -> PackedInt32Array:
	var v: Variant = lat_b.get(k)
	if v != null:
		return v
	var lp: PackedInt32Array = ci[6]
	var out := PackedInt32Array()
	out.resize(65)
	var m := 0
	if int(ci[7]) != 0:
		for c in 4:
			var y := float(cy) * CS + 1.0 + 2.0 * float(c)
			for i in 16:
				var p := lp[i]
				if p == 0:
					continue
				var b := p_bld[p]
				if y >= p_base[p] and y <= minf(p_top[p], b_cut[b]):
					out[i + 16 * c] = b
					m |= 1 << (i + 16 * c)
	out[64] = m
	# 楼的倒向依赖曾经有效的承重点。只丢可重算的 65 项大表，截断失效仍由 set_cut 决定。
	if lat_b.size() >= cache_cap:
		var drop := oldest(lat_b)
		if lat.has(drop):
			_lat_evicted[drop] = true
		lat_b.erase(drop)
	_lat_evicted.erase(k)
	# 连空承重点缓存也须失效。转入 _lat_evicted 的格已经在此登记过。
	_mark_cut_layer(k)
	lat_b[k] = out
	return out


## 楼 b 第 cy 层（8 米）承重还剩多少：1 - 打掉的格点 / 原有的格点
func integrity(b: int, cy: int) -> float:
	var lk := (b << 8) | (cy - cy_min)
	var lost_n := int(b_lost.get(lk, 0))
	if lost_n == 0:
		return 1.0
	var tot: Variant = b_total.get(lk)
	if tot == null:
		tot = _count_total(b, cy)
		b_total[lk] = tot
	return 1.0 - float(lost_n) / maxf(float(tot), 1.0)


func _count_total(b: int, cy: int) -> int:
	var pc := _bparts(b)
	var n := 0
	var cut := b_cut[b]
	var i := 0
	while i < pc.size():
		var p := pc[i]
		var top := minf(p_top[p], cut)
		var base := p_base[p]
		var ny := 0
		for c in 4:
			var y := float(cy) * CS + 1.0 + 2.0 * float(c)
			if y >= base and y <= top:
				ny += 1
		n += ny * pc[i + 1]
		i += 2
	return n


var _bpc := {}                 # 楼 → [部件, 这个部件占的承重格点列数, …]（直接按 2 米格点读占地栅格，不建列信息：最大的楼 2 万多平米也只读几千个像素）

func _bparts(b: int) -> PackedInt32Array:
	var v: Variant = _bpc.get(b)
	if v != null:
		return v
	var cnt := {}
	var x0 := b_rect[b * 4]
	var z0 := b_rect[b * 4 + 1]
	var x1 := b_rect[b * 4 + 2]
	var z1 := b_rect[b * 4 + 3]
	# 格点 = 世界坐标的奇数格（同 _col 里 latp：块起点 + 1 + 2a）
	# 首次核算大楼承重时逐行复用涩谷窗口偏移，省去外接框内每个格点的函数调用。
	var filtered := raster_stride != 0
	var core_count := raster_core.size()
	var gz := z0 | 1
	while gz <= z1:
		var wj := gz - r_z0
		if wj >= 0 and wj < r_h:
			var row := raster_offset + wj * raster_stride if filtered else wj * r_w
			var gx := x0 | 1
			while gx <= x1:
				var wi := gx - r_x0
				if wi >= 0 and wi < r_w:
					var p := 0
					if tiled:
						p = _rt(wi, wj)
					else:
						p = raster.decode_u16((row + wi) << 1)
						if filtered and (p >= core_count or raster_core[p] != 1):
							p = 0
					if p != 0 and p_bld[p] == b:
						cnt[p] = int(cnt.get(p, 0)) + 1
				gx += 2
		gz += 2
	var out := PackedInt32Array()
	for p: int in cnt:
		out.append(p)
		out.append(cnt[p])
	_bpc[b] = out
	return out


## 弱的方向（打掉的格点重心 - 楼的中心），给坍塌往哪边倒
func weak_dir(b: int, cy: int) -> Vector2:
	var ctr := Vector2((b_rect[b * 4] + b_rect[b * 4 + 2]) * 0.5, (b_rect[b * 4 + 1] + b_rect[b * 4 + 3]) * 0.5)
	var acc := Vector2.ZERO
	var n := 0
	for cx in range(int(floor(float(b_rect[b * 4]) / CS)), int(floor(float(b_rect[b * 4 + 2]) / CS)) + 1):
		for cz in range(int(floor(float(b_rect[b * 4 + 1]) / CS)), int(floor(float(b_rect[b * 4 + 3]) / CS)) + 1):
			var k := key(cx, cy, cz)
			var have: int = lat.get(k, -1)
			if have == -1:
				continue
			var lb: Variant = lat_b.get(k)
			if lb == null and _lat_evicted.has(k):
				lb = _lat_b(k, _col(cx, cz), cy)
			if lb == null:
				continue
			for gi in 64:
				if (have >> gi) & 1 == 0 and (lb as PackedInt32Array)[gi] == b:
					acc += Vector2(float(cx) * CS + 1.0 + 2.0 * float(gi & 3), float(cz) * CS + 1.0 + 2.0 * float((gi >> 2) & 3))
					n += 1
	if n == 0:
		return Vector2.ZERO
	return (acc / float(n) - ctr).normalized()


## 截断前的准备：把楼 b 外接框 + 外圈一列的列信息建好（截断那一帧要用到全部，现建一列 60 µs 左右，大楼几百列）。
## 每次最多花 budget_us，没建完返回 false（下一帧接着来）。2026-12-14 DK-02：旧金山的大楼截断一帧 12～35 ms 的元凶
func prep_cols(b: int, budget_us: int, cut_y := INF) -> bool:
	var t0 := Time.get_ticks_usec()
	var x0 := floori(float(b_rect[b * 4]) / CS) - 1
	var z0 := floori(float(b_rect[b * 4 + 1]) / CS) - 1
	var x1 := floori(float(b_rect[b * 4 + 2]) / CS) + 1
	var z1 := floori(float(b_rect[b * 4 + 3]) / CS) + 1
	var bounds := Vector4i(x0, z0, x1, z1)
	# 主列只能在块号和两层都能无损表示时合并。直接调用、换楼、断口换层仍走原查询。
	var cy := floori(cut_y / CS) if cut_y >= -63.0 * CS and cut_y < 192.0 * CS else -1000
	if _preparing.is_empty():
		# 只有列号低十二位不相撞时，字典长度才等于已经完成的连续前缀。
		_prep_b = b if x0 <= x1 and z0 <= z1 and z0 >= -1024 and z1 <= 3071 else -1
		_prep_rect = bounds
		_prep_cy = cy if _prep_b >= 0 else -1000
		_prep_main.clear()
		_prep_walls.clear()
	elif _prep_b != b or _prep_rect != bounds:
		# 切楼或范围变化后不能套用前缀，也不能抛掉旧列，直到截断提交才按原时点释放。
		_prep_b = -1
		_prep_walls.clear()
	if _prep_b < 0 or _prep_cy != cy:
		_prep_cy = -1000
		_prep_main.clear()
	var ordered := _prep_b >= 0
	var middle := float(cy) * CS
	var covering_part := -1
	var start_x := x0
	var start_z := z0
	if ordered:
		var span := z1 - z0 + 1
		var done := _preparing.size()
		start_x += floori(float(done) / float(span))
		start_z += done % span
	for cx in range(start_x, x1 + 1):
		for cz in range(start_z if cx == start_x else z0, z1 + 1):
			var ck := colk(cx, cz)
			if not ordered and _preparing.has(ck):
				continue
			# 顺序前缀从首个未准备键继续，非顺序路径也已在上方排除准备表命中。热列沿用原引用，
			# 冷列仍先检查原预算，以免提前建列改变淘汰和下帧起点。
			var ci: Variant = cols.get(ck)
			if ci == null:
				if Time.get_ticks_usec() - t0 > budget_us:
					return false
				ci = _build_col(cx, cz, ck)
			_preparing[ck] = ci
			# 部件与内圈来自静态烘焙，只有这两项可提前筛。邻楼断面到提交时再取，避免吃到旧高度。
			if not ordered:
				continue
			var inner: int = ci[7]
			if inner == 0:
				continue
			var parts: PackedInt32Array = ci[0]
			if parts.size() >= 2:
				# 114 号楼的多部件列多半没有相邻外墙。在原有备列步筛掉无本楼或无异楼内圈的列，
				# 不读可变断高。部件号可重复指向同一栋楼，只有唯一邻楼才能跳过提交时的逐项复核。
				var own := false
				var other := 0
				for i in parts.size():
					var owner := p_bld[parts[i]]
					if owner == b:
						own = true
					elif owner > 0 and (inner >> i) & 1:
						other = owner if other == 0 or other == owner else -1
				if own and other != 0:
					# 列号来自有符号 32 位米坐标除以 8，再拼 12 位纵坐标。留低 20 位记提示，
					# 多邻楼或超出提示范围用零，原顺序、原判定不变。
					_prep_walls.append((ck << 20) | (other if other > 0 and other <= 0xfffff else 0))
			if _prep_cy == -1000 or cx == x0 or cx == x1 or cz == z0 or cz == z1:
				continue
			# 跨列只复用单部件独自覆盖两层的事实。混楼逐项合并，不能将一楼的高度算给另一楼。
			var mask := 3
			if parts[0] != covering_part or (inner & 1) == 0:
				mask = 0
				for i in parts.size():
					if (inner >> i) & 1 == 0:
						continue
					var part := parts[i]
					var base := p_base[part]
					var top := p_top[part]
					if base < middle and top > middle - CS:
						mask |= 1
					if base < middle + CS and top > middle:
						mask |= 2
					if mask == 3:
						if i == 0:
							covering_part = part
						break
			_prep_main.append((ck << 14) | (_cut_slot(ck) << 2) | mask)
	return true


# 邻楼的同一列会连续补几十层墙。按 _has_content 的严格区间判定一次合并各部件，
# 免得每层都重新从头查部件。位图只服务当前列，短段、越界和异常高度沿用逐层查询。
func _wall_layers(parts: PackedInt32Array, inner: int, first: int, end: int) -> int:
	var count := end - first
	if count < 3 or count > 62 or first < -64 or end > 192:
		return -1
	var full := (1 << count) - 1
	# 邻墙常有一个部件贯穿整段。按首层顶和末层底作严格比较，免去两端裁剪、取整和拼位。
	var first_top := float(first + 1) * CS
	var last_base := float(end - 1) * CS
	var mask := 0
	for i in parts.size():
		if (inner >> i) & 1 == 0:
			continue
		var p := parts[i]
		var base := p_base[p]
		var top := p_top[p]
		if not is_finite(base) or not is_finite(top):
			return -1
		if base < first_top and top > last_base:
			return full
		# 楼底严格低于层顶、楼顶严格高于层底，等价于 [向下取整(楼底), 向上取整(楼顶))，负高程同理。
		var lo := floori(clampf(base / CS, float(first), float(end))) - first
		var hi := ceili(clampf(top / CS, float(first), float(end))) - first
		if lo < hi:
			mask |= (1 << hi) - (1 << lo)
			if mask == full:
				break
	return mask


# 两条入口共用邻墙判定；传入列已确认内部非空且至少有两个部件，追加时不改变原有块序。
func _append_wall(ci: Array, ck: int, b: int, y: float, cy_cut: int, cy_top: int, redo: PackedInt64Array, empty_ops: PackedInt32Array) -> void:
	var inner: int = ci[7]
	var parts: PackedInt32Array = ci[0]
	var has_b := false
	var has_o := false
	for i in parts.size():
		var bb := p_bld[parts[i]]
		if bb == b:
			has_b = true
		elif bb > 0 and (inner >> i) & 1 == 1 and b_cut[bb] > y:
			has_o = true
		if has_b and has_o:
			break
	if not (has_b and has_o):
		return
	_fill_wall(ci, ck, cy_cut, cy_top, redo, empty_ops)


# 仅静态邻接可提前确定。动态断高在调用前复核，墙体缺口与已应用的块仍在本次提交中逐项处理。
func _fill_wall(ci: Array, ck: int, cy_cut: int, cy_top: int, redo: PackedInt64Array, empty_ops: PackedInt32Array) -> void:
	var inner: int = ci[7]
	var parts: PackedInt32Array = ci[0]
	col_dmg[ck] = true
	var prefix := ck << 8
	# 只复用楼体覆盖结果，仍按原高度顺序逐项失效和重排，保留已体素化但无操作表的重复项。
	var mask := _wall_layers(parts, inner, cy_cut, cy_top)
	# 外圈列也可能已体素化。只在层号能完整编码时用既有上界跳过空删除，槽位碰撞只会多查。
	var high := cy_top
	if not _cut_high.is_empty() and cy_cut >= -64 and cy_top <= 192:
		high = _cut_high[_cut_slot(ck)] - 64
	# 低位连续的邻墙可能早于本楼到顶。无应用记录时只走有效前缀，尾段既无楼体也无游标要清。
	# 位图有空洞、层号越界或旧层待释放时仍逐层核对，不能漏掉先前体素化的块。
	if high < cy_cut and mask >= 0 and (mask & (mask + 1)) == 0:
		var end := cy_top if mask == (1 << (cy_top - cy_cut)) - 1 else cy_cut + pop64(mask)
		for k in range(prefix + cy_cut + 64, prefix + end + 64):
			if not chunk_ops.has(k):
				chunk_ops[k] = empty_ops
				redo.append(k)
		return
	for cy in range(cy_cut, cy_top):
		var k := prefix | (cy + 64)
		if cy <= high and applied.erase(k):
			release_chunk(k)
			redo.append(k)
		elif not chunk_ops.has(k) and (_has_content(ci, cy) if mask < 0 else (mask & (1 << (cy - cy_cut))) != 0):
			chunk_ops[k] = empty_ops
			redo.append(k)


# 热列在备列期间仍可能新增爆点、游标或格点归属，必须在原位置逐层失效并按旧顺序追加。
func _cut_active(ci: Array, prefix: int, first: int, cy_hi: int, seal: int, high: int, redo: PackedInt64Array, empty_ops: PackedInt32Array) -> void:
	var pieces: PackedInt32Array = ci[0]
	var single := pieces[0] if pieces.size() == 1 else -1
	var last := mini(cy_hi, maxi(seal, high))
	for cy in range(first, last + 1):
		var k := prefix | (cy + 64)
		if cy <= high:
			lat_b.erase(k)
			_lat_evicted.erase(k)
			if applied.erase(k):
				release_chunk(k)
				redo.append(k)
				continue
		if cy > seal or chunk_ops.has(k):
			continue
		# 单部件列已确认内部非空，可直接检查楼体；混楼仍逐个验证，封口不能漏掉上下两层。
		if single >= 0:
			var y0 := float(cy) * CS
			if not (p_base[single] < y0 + CS and p_top[single] > y0):
				continue
		elif not _has_content(ci, cy):
			continue
		chunk_ops[k] = empty_ops
		redo.append(k)


## 截断：楼 b 从 y 以上没了（坍塌）。返回要重新体素化 / 重排的块（截断以上体素化过的、断口下面那层要封口的）
func set_cut(b: int, y: float) -> PackedInt64Array:
	edits += 1
	b_cut[b] = minf(b_cut[b], y)
	var redo := PackedInt64Array()
	# 封口和邻墙只需保留受损键。整次截断复用一个空值，省去逐块构造，首次写入由 blast 分离。
	var empty_ops := PackedInt32Array()
	var cy_cut := int(floor(y / CS))
	var cy_top := int(ceil(b_top[b] / CS))
	var cy_hi := mini(cy_max, cy_top)
	# 断口下方一层始终候选，落在块中间才包含断口层。保留原 0.01 米容差，不在每一层重复比较。
	var seal := cy_cut if float(cy_cut) * CS < y - 0.01 else cy_cut - 1
	var x0 := int(floor(float(b_rect[b * 4]) / CS))
	var z0 := int(floor(float(b_rect[b * 4 + 1]) / CS))
	var x1 := int(floor(float(b_rect[b * 4 + 2]) / CS))
	var z1 := int(floor(float(b_rect[b * 4 + 3]) / CS))
	# 超出块号低八位可表示的高度或没有索引时保持原扫描。邻楼补墙需要新建的块，不受此上界限制。
	var bounded := not _cut_high.is_empty() and cy_cut - 1 >= -64 and cy_hi <= 191
	# 完整预建已保证每列存在，两轮共用一次判定。半途提交仍按原顺序补列，避免扰动缓存。
	var complete := _prep_b >= 0 and _prep_b == b and _prep_rect == Vector4i(x0 - 1, z0 - 1, x1 + 1, z1 + 1) \
			and _preparing.size() == (x1 - x0 + 3) * (z1 - z0 + 3)
	# 同楼各列的封口层相同。冷列没有要删除的游标，单部件时可直接按这两个区间判定。
	var first := cy_cut - 1
	var lower := float(first) * CS
	var middle := float(cy_cut) * CS
	var upper := middle + CS
	var second_seal := seal == cy_cut and cy_cut <= cy_hi
	# 封口区间在本次提交中固定。只记住单个部件独自覆盖全部候选层的结果，不能把混楼的并集归给其中一栋。
	var covering_part := -1
	# 顺序准备完毕后只访问有内容的主列，连覆盖位为零的列也须清缓存。上层是否封口仍按当前断高判断。
	if complete and bounded and first <= cy_hi and _prep_cy == cy_cut:
		var height_key := first + 64
		for code: int in _prep_main:
			var ck := code >> 14
			var ci: Array = _preparing[ck]
			col_dmg[ck] = true
			(ci[8] as Dictionary).clear()
			var high := _cut_high[(code >> 2) & 4095] - 64
			if high >= first:
				_cut_active(ci, ck << 8, first, cy_hi, seal, high, redo, empty_ops)
				continue
			var k := (ck << 8) | height_key
			if code & 1 and not chunk_ops.has(k):
				chunk_ops[k] = empty_ops
				redo.append(k)
			if second_seal and code & 2 and not chunk_ops.has(k + 1):
				chunk_ops[k + 1] = empty_ops
				redo.append(k + 1)
	else:
		for cx in range(x0, x1 + 1):
			# 同排只打包一次横坐标，仍用按位或保留负坐标和越界时的原列号。
			var row := (cx + 1024) << 12
			# 正常列号的低十二位不会进位，同排复用 _cut_slot 的横向乘积。越界仍用原列号散列。
			var row_slot := (cx + 1024) * 131
			for cz in range(z0, z1 + 1):
				var ck := row | (cz + 1024)
				var ci: Array = _preparing[ck] if complete or _preparing.has(ck) else _col(cx, cz)
				var inner: int = ci[7]
				if inner == 0:
					continue
				col_dmg[ck] = true
				(ci[8] as Dictionary).clear()
				# 块号的高位就是列号，避免对同一列的每个高度重新打包平面坐标。
				var prefix := ck << 8
				# 高于缓存上界的封口仍检查楼体和旧操作，只省去三个必为空的缓存删除。
				var high := cy_hi
				if bounded:
					var slot := (row_slot + ck) & 4095 if complete else _cut_slot(ck)
					high = _cut_high[slot] - 64
				var pieces: PackedInt32Array = ci[0]
				if high < first and first <= cy_hi:
					# 相邻列常是同一部件。即便窗口还扫到邻楼，只要首部件确实在内圈且独自覆盖，就不必再读部件高度。
					var part0 := pieces[0]
					var low_ok := true
					var up_ok := second_seal
					if part0 != covering_part or (inner & 1) == 0:
						if pieces.size() == 1:
							var base_y := p_base[part0]
							var top_y := p_top[part0]
							low_ok = base_y < middle and top_y > lower
							up_ok = second_seal and base_y < upper and top_y > middle
							if low_ok and (up_ok or not second_seal):
								covering_part = part0
						else:
							low_ok = false
							up_ok = false
							for i in pieces.size():
								if (inner >> i) & 1 == 0:
									continue
								var part := pieces[i]
								var base_y := p_base[part]
								var top_y := p_top[part]
								low_ok = low_ok or (base_y < middle and top_y > lower)
								up_ok = up_ok or (second_seal and base_y < upper and top_y > middle)
								if low_ok and (up_ok or not second_seal):
									break
					# 早先截断仍可能留下操作表，不能用本次的只读空值覆盖。
					var key0 := prefix | (first + 64)
					if low_ok and not chunk_ops.has(key0):
						chunk_ops[key0] = empty_ops
						redo.append(key0)
					if up_ok and not chunk_ops.has(key0 + 1):
						chunk_ops[key0 + 1] = empty_ops
						redo.append(key0 + 1)
					continue
				_cut_active(ci, prefix, first, cy_hi, seal, high, redo, empty_ops)
	# 贴着这栋楼的别的能拆的楼：原来被它挡着的那面墙完整网格里没有（烘焙时剔掉了），塌了以后从断口到原楼顶这一段换成体素画
	# 必须全部准备完且当前楼号、范围相符，才可用原序候选。半途截断、临时格及交错楼逐列补齐。
	if complete:
		for entry: int in _prep_walls:
			var ck := entry >> 20
			var other := entry & 0xfffff
			if other == 0:
				_append_wall(_preparing[ck], ck, b, y, cy_cut, cy_top, redo, empty_ops)
			elif b_cut[other] > y:
				_fill_wall(_preparing[ck], ck, cy_cut, cy_top, redo, empty_ops)
	else:
		for cx in range(x0 - 1, x1 + 2):
			for cz in range(z0 - 1, z1 + 2):
				var ck := colk(cx, cz)
				var saved: Variant = _preparing.get(ck)
				var ci: Array = saved if saved != null else _col(cx, cz)
				if int(ci[7]) != 0 and (ci[0] as PackedInt32Array).size() >= 2:
					_append_wall(ci, ck, b, y, cy_cut, cy_top, redo, empty_ops)
	if not b_total.is_empty():
		# 保持原层键范围，最后一个缓存清掉后不再查询剩余空槽。
		var base := b << 8
		for layer in 256:
			if b_total.erase(base | layer) and b_total.is_empty():
				break
	_preparing.clear()
	_prep_cy = -1000
	_prep_main.clear()
	_prep_walls.clear()
	_prep_b = -1
	_prep_rect = Vector4i()
	return redo


# ---------- 查询（碰撞 / 落脚）----------

# 查询截断不能等到表现分帧切楼。分离查询表，避免提前修改生成下落副本所需的原楼。
var room_blocks := {}
var room_cut := PackedFloat32Array()


func _query_top(p: int) -> float:
	var top := minf(p_top[p], b_cut[p_bld[p]])
	return top if room_cut.is_empty() else minf(top, room_cut[p_bld[p]])


# 临时球只在本地飞行约束期间可见。其他查询（承重、掉落、远端人物和真实爆点）始终读原格。
var ram_local := false
var ram_cells := {}
var ram_columns := {}


func _bit(gx: int, gy: int, gz: int, b: int) -> int:
	var k := key(gx >> 3, gy >> 3, gz >> 3)
	if ram_local and ram_cells.has(k):
		# 以一米格中心对照半径，半格容差让身体在洞缘不被同一堵墙二次拦停。
		for ball: Vector4 in ram_cells[k]:
			var delta := Vector3(gx + 0.5 - ball.x, gy + 0.5 - ball.y, gz + 0.5 - ball.z)
			if delta.length_squared() < (ball.w + 0.5) * (ball.w + 0.5):
				return 0
	# 空块以房间为准。受损块未轮到挖洞时先放行，挖好后恢复一米孔洞判定。
	if not room_blocks.is_empty():
		var ratio := int(room_blocks.get(Vector4i(b, gx >> 3, gy >> 3, gz >> 3), 255))
		if ratio == 0 or (ratio < 255 and not chunk_ops.has(k)):
			return 0
	if not chunk_ops.has(k):
		return 1                     # 完整的块：整块当实心（和原来的盒子碰撞一样）
	var a := ensure(k)
	return (a[(gy & 7) * LW + W_SX] >> (((gz & 7) << 3) | (gx & 7))) & 1


## 全局体素 (gx, gy, gz)（1 米格）：1 实心 / 0 空 / -1 这里不归破坏系统管（没有能拆的楼）
func vox_at(gx: int, gy: int, gz: int) -> int:
	var wi := gx - r_x0
	var wj := gz - r_z0
	if wi < 0 or wj < 0 or wi >= r_w or wj >= r_h:
		return -1
	var p := _rt(wi, wj) if tiled else _pixel(wi, wj)
	if p == 0:
		return -1
	var wy := float(gy) + 0.5
	if wy < p_base[p] or wy > _query_top(p):
		return 0
	return _bit(gx, gy, gz, p_bld[p])


## (x, z) 这一列能拆的楼：底面低于 below 的实心段里最高那段的顶；没有 → -INF。不归破坏系统管 → NAN
func top_below(x: float, z: float, below: float) -> float:
	var gx := int(floor(x))
	var gz := int(floor(z))
	var wi := gx - r_x0
	var wj := gz - r_z0
	if wi < 0 or wj < 0 or wi >= r_w or wj >= r_h:
		return NAN
	var p := _rt(wi, wj) if tiled else _pixel(wi, wj)
	if p == 0:
		return NAN
	var base := p_base[p]
	var top := _query_top(p)
	if top <= base or base >= below:
		return -INF
	var g_hi := int(floor(minf(below, top) - 0.001))
	var g_lo := int(floor(base))
	var g := g_hi
	while g >= g_lo:
		if _bit(gx, g, gz, p_bld[p]) == 1:
			# 往上找这段实心的顶
			var g_max := int(ceil(top))
			var gt := g + 1
			while gt < g_max and _bit(gx, gt, gz, p_bld[p]) == 1:
				gt += 1
			return minf(float(gt), top)
		g -= 1
	return -INF


## 头顶：above 以上第一块能拆楼的实心底；没有 → INF；不归破坏系统管 → NAN
func bottom_above(x: float, z: float, above: float) -> float:
	var gx := int(floor(x))
	var gz := int(floor(z))
	var wi := gx - r_x0
	var wj := gz - r_z0
	if wi < 0 or wj < 0 or wi >= r_w or wj >= r_h:
		return NAN
	var p := _rt(wi, wj) if tiled else _pixel(wi, wj)
	if p == 0:
		return NAN
	var base := p_base[p]
	var top := _query_top(p)
	if top <= base:
		return INF
	if base >= above:
		return base
	if top <= above:
		return INF
	var g := int(floor(above)) + 1
	var g_max := int(ceil(top))
	while g < g_max:
		if _bit(gx, g, gz, p_bld[p]) == 1:
			return float(g)
		g += 1
	return INF


## (x, z) 这一格的部件号（0 = 不能拆 / 栅格外）
func part_at(x: float, z: float) -> int:
	var wi := int(floor(x)) - r_x0
	var wj := int(floor(z)) - r_z0
	if wi < 0 or wj < 0 or wi >= r_w or wj >= r_h:
		return 0
	return _rt(wi, wj) if tiled else _pixel(wi, wj)


## 稀疏栅格读一格（wi / wj 已经在 0..r_w / 0..r_h 里）
func _rt(wi: int, wj: int) -> int:
	var sl: Variant = r_tidx.get(((wj >> 6) << 16) | (wi >> 6))
	if sl == null:
		return 0
	return r_pool.decode_u16((int(sl) << 13) + ((((wj & 63) << 6) | (wi & 63)) << 1))


## 这一列有没有被打过 / 有没有楼塌过（没有就走关卡原来的盒子碰撞，最快）
func col_touched(x: float, z: float) -> bool:
	return col_dmg.has(colk(int(floor(x / CS)), int(floor(z / CS))))
