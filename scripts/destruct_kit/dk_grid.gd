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
var raster := PackedByteArray()      # u16（小端），r_w × r_h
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
var op_c := PackedVector3Array()
var op_r := PackedFloat32Array()
var op_s := PackedInt32Array()
var chunk_ops := {}            # 块号 → PackedInt32Array（碰到这块的操作号，按先后）
var mat := {}                  # 块号 → PackedInt64Array(48)（体素化过的）
var applied := {}              # 块号 → 已经挖进去的操作数
var lat := {}                  # 块号 → 64 位：2 米格点还剩哪些（没有 = 全在）
var lat_b := {}                # 块号 → PackedInt32Array(65)：64 个格点各属于哪栋楼（0 = 空）+ 第 64 个 = 有楼的格点掩码
var b_lost := {}               # (楼 << 8 | 层) → 打掉的承重格点数
var b_total := {}              # (楼 << 8 | 层) → 这一层原有的承重格点数（缓存）
var col_dmg := {}              # 列号 → true（列里有块被打过 / 楼塌过：碰撞查询走体素）
var stats := {"vox_us": 0, "carve_us": 0, "voxelized": 0, "carved": 0, "pat_miss": 0, "pat_hit": 0}


func setup() -> void:
	init_tables()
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
	if ci != null:
		return ci
	var parts := PackedInt32Array()
	var rx := PackedInt32Array()
	var rt := PackedInt32Array()
	var colx := 0
	var latp := PackedInt32Array()
	latp.resize(16)
	var inner := 0
	var idx := {}
	var px0 := cx * 8 - 1
	var pz0 := cz * 8 - 1
	# 稀疏栅格：10×10 窗最多跨 2×2 块，先把这几块在块池里的偏移查好（-1 = 没楼），格子里不再查字典
	var ti0 := (px0 - r_x0) >> 6
	var tj0 := (pz0 - r_z0) >> 6
	var toff := PackedInt32Array([-1, -1, -1, -1])
	var any_t := not tiled
	if tiled:
		for q in 4:
			var sl: Variant = r_tidx.get(((tj0 + (q >> 1)) << 16) | (ti0 + (q & 1)))
			if sl != null:
				toff[q] = int(sl) << 13
				any_t = true
	for pj in 10 if any_t else 0:
		var wj := pz0 + pj - r_z0
		if wj < 0 or wj >= r_h:
			continue
		for pi in 10:
			var wi := px0 + pi - r_x0
			if wi < 0 or wi >= r_w:
				continue
			var p := 0
			if tiled:
				var o := toff[(((wj >> 6) - tj0) << 1) | ((wi >> 6) - ti0)]
				if o < 0:
					continue
				p = r_pool.decode_u16(o + ((((wj & 63) << 6) | (wi & 63)) << 1))
			else:
				p = raster.decode_u16((wj * r_w + wi) << 1)
			if p == 0:
				continue
			var n: int = idx.get(p, -1)
			if n < 0:
				n = parts.size()
				idx[p] = n
				parts.append(p)
				rx.resize(rx.size() + 10)
				rt.resize(rt.size() + 10)
			rx[n * 10 + pj] |= 1 << pi
			rt[n * 10 + pi] |= 1 << pj
			if pi >= 1 and pi <= 8 and pj >= 1 and pj <= 8:
				inner |= 1 << n
				# 柱位：世界像素 x、z 都是 6 的倍数
				if posmod(px0 + pi, 6) == 0 and posmod(pz0 + pj, 6) == 0:
					colx |= 1 << ((pj - 1) * 8 + pi - 1)
	for b in 4:
		for a in 4:
			var wi2 := cx * 8 + 1 + 2 * a - r_x0
			var wj2 := cz * 8 + 1 + 2 * b - r_z0
			if wi2 >= 0 and wj2 >= 0 and wi2 < r_w and wj2 < r_h:
				latp[a + 4 * b] = _rt(wi2, wj2) if tiled else raster.decode_u16((wj2 * r_w + wi2) << 1)
	var out := [parts, rx, rt, colx, tr8(colx), {}, latp, inner, {}]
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
	mat[k] = arr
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
		var n := int(applied.get(k, 0))
		var po: PackedInt32Array = ops
		if n < po.size():
			for i in range(n, po.size()):
				var o := po[i]
				_cur_op = o
				last_removed += carve(a, k, op_c[o], op_r[o], op_s[o])
			applied[k] = po.size()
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


## 球（r × 0.82 以内全掉，到 r × 1.18 按噪声掉一半）里的实心体素打掉（S → B）。先按 X 字一行行算出这一层要掉的，
## T 字用转置（两种朝向保证一致）
func carve(arr: PackedInt64Array, k: int, c: Vector3, r: float, seed: int) -> int:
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
		if s == 0:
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
					oid = op_c.size()
					op_c.append(c)
					op_r.append(r)
					# 零也是合法的外部种子，延迟挖洞只能读取当初入队的原件。
					op_s.append(visual_seed if visual_seed >= 0 else seed_of(c, r))
				var ops: Variant = chunk_ops.get(k)
				if ops == null:
					chunk_ops[k] = PackedInt32Array([oid])
				else:
					var po: PackedInt32Array = ops
					po.append(oid)
					chunk_ops[k] = po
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
	var gz := z0 | 1
	while gz <= z1:
		var wj := gz - r_z0
		if wj >= 0 and wj < r_h:
			var row := wj * r_w
			var gx := x0 | 1
			while gx <= x1:
				var wi := gx - r_x0
				if wi >= 0 and wi < r_w:
					var p := _rt(wi, wj) if tiled else raster.decode_u16((row + wi) << 1)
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
func prep_cols(b: int, budget_us: int) -> bool:
	var t0 := Time.get_ticks_usec()
	for cx in range(int(floor(float(b_rect[b * 4]) / CS)) - 1, int(floor(float(b_rect[b * 4 + 2]) / CS)) + 2):
		for cz in range(int(floor(float(b_rect[b * 4 + 1]) / CS)) - 1, int(floor(float(b_rect[b * 4 + 3]) / CS)) + 2):
			if cols.has(colk(cx, cz)):
				continue
			if Time.get_ticks_usec() - t0 > budget_us:
				return false
			_col(cx, cz)
	return true


## 截断：楼 b 从 y 以上没了（坍塌）。返回要重新体素化 / 重排的块（截断以上体素化过的、断口下面那层要封口的）
func set_cut(b: int, y: float) -> PackedInt64Array:
	b_cut[b] = minf(b_cut[b], y)
	var redo := PackedInt64Array()
	var in_redo := {}                # 去重用（PackedInt64Array.has 是线性的，大楼几千块时很慢）
	var cy_cut := int(floor(y / CS))
	var cy_hi := mini(cy_max, int(ceil(b_top[b] / CS)))    # 楼顶以上的块里没有这栋楼的体素，不用动（2026-12-14：旧金山山地 cy_max 26、楼才两三层，原来每列白扫二十几层）
	for cx in range(int(floor(float(b_rect[b * 4]) / CS)), int(floor(float(b_rect[b * 4 + 2]) / CS)) + 1):
		for cz in range(int(floor(float(b_rect[b * 4 + 1]) / CS)), int(floor(float(b_rect[b * 4 + 3]) / CS)) + 1):
			var ci := _col(cx, cz)
			if int(ci[7]) == 0:
				continue
			col_dmg[colk(cx, cz)] = true
			(ci[8] as Dictionary).clear()
			for cy in range(cy_cut - 1, cy_hi + 1):
				var k := key(cx, cy, cz)
				lat_b.erase(k)
				if mat.has(k):
					mat.erase(k)
					applied.erase(k)
					redo.append(k)
					in_redo[k] = true
				elif (cy == cy_cut - 1 or float(cy) * CS < y - 0.01) and not chunk_ops.has(k) and _has_content(ci, cy):
					# 断口下面那块（断口在块中间时连断口所在的块）：完整的也换成体素（完整网格顶上是空的，不封口从上面能看穿楼里）
					chunk_ops[k] = PackedInt32Array()
					redo.append(k)
					in_redo[k] = true
	# 贴着这栋楼的别的能拆的楼：原来被它挡着的那面墙完整网格里没有（烘焙时剔掉了），塌了以后从断口到原楼顶这一段换成体素画
	var cy_top := int(ceil(b_top[b] / CS))
	for cx in range(int(floor(float(b_rect[b * 4]) / CS)) - 1, int(floor(float(b_rect[b * 4 + 2]) / CS)) + 2):
		for cz in range(int(floor(float(b_rect[b * 4 + 1]) / CS)) - 1, int(floor(float(b_rect[b * 4 + 3]) / CS)) + 2):
			var ci := _col(cx, cz)
			var inner: int = ci[7]
			if inner == 0:
				continue
			var parts: PackedInt32Array = ci[0]
			var has_b := false
			var has_o := false
			for i in parts.size():
				var bb := p_bld[parts[i]]
				if bb == b:
					has_b = true
				elif bb > 0 and (inner >> i) & 1 == 1 and b_cut[bb] > y:
					has_o = true
			if not (has_b and has_o):
				continue
			col_dmg[colk(cx, cz)] = true
			for cy in range(cy_cut, cy_top):
				var k := key(cx, cy, cz)
				if mat.has(k):
					if not in_redo.has(k):
						mat.erase(k)
						applied.erase(k)
						redo.append(k)
				elif not chunk_ops.has(k) and _has_content(ci, cy):
					chunk_ops[k] = PackedInt32Array()
					redo.append(k)
	for L in 256:
		b_total.erase((b << 8) | L)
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
	var p := _rt(wi, wj) if tiled else raster.decode_u16((wj * r_w + wi) << 1)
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
	var p := _rt(wi, wj) if tiled else raster.decode_u16((wj * r_w + wi) << 1)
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
	var p := _rt(wi, wj) if tiled else raster.decode_u16((wj * r_w + wi) << 1)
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
	return _rt(wi, wj) if tiled else raster.decode_u16((wj * r_w + wi) << 1)


## 稀疏栅格读一格（wi / wj 已经在 0..r_w / 0..r_h 里）
func _rt(wi: int, wj: int) -> int:
	var sl: Variant = r_tidx.get(((wj >> 6) << 16) | (wi >> 6))
	if sl == null:
		return 0
	return r_pool.decode_u16((int(sl) << 13) + ((((wj & 63) << 6) | (wi & 63)) << 1))


## 这一列有没有被打过 / 有没有楼塌过（没有就走关卡原来的盒子碰撞，最快）
func col_touched(x: float, z: float) -> bool:
	return col_dmg.has(colk(int(floor(x / CS)), int(floor(z / CS))))
