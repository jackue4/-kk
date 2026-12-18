extends RefCounted
## DK 通用场景破坏 · 一块（8 层 × 64 位）→ 合并好的四边形码。全是 static，调度器调。
##
## 输出：每个四边形一个整数（一张 RGBA8 数据纹理的一格，GPU 顶点着色器自己拆开，见 shaders/destruct_kit/dk_quad.gdshaderinc）：
##   0-3 位 面所在平面（0..8）· 4-6 起点 u · 7-9 起点 v · 10-12 宽-1 · 13-15 高-1 · 16-18 朝向（0 +x 1 -x 2 +y 3 -y 4 +z 5 -z）
##   · 19-20 种类（0 外墙 1 屋顶 2 室内 3 断面）· 21-28 块在区域里的位置（x 3 位 | y 2 位 | z 3 位，区域 = 8×4×8 块 = 64×32×64 米）
##   平面里 u / v 对应：±x 面 u = z、v = y；±y 面 u = x、v = z；±z 面 u = x、v = y。
## 三族方向：±y 面在层与层之间（整层一个字：行 = z、位 = x）；±z 面在一层里（字内错一行 = 移 8 位）；±x 面用 T 字（同 ±z 的写法）。
## ±z / ±x 的面先按层算出 8 个面字，再做一次 8×8 字节矩阵转置，变成按平面的「平面字」（行 = y）。三族都落到同一个 8×8 平面字上
## 做「二进制贪心」：取一行最低的一段连续 1，往下几行只要整段都在就并进来。
## 封口：这块的楼内空格挨着「完整的块」（完整网格在画、里面是空心的）→ 在边界上画一张朝里的面（室内 / 断面色），不然从洞里看得穿。
## 故意不写 class_name：用 preload 引用。

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")

const K_FACADE := 0
const K_ROOF := 1
const K_IN := 2
const K_BROKEN := 3
const RG_X := 3                # 区域 = 2^3 × 2^2 × 2^3 块
const RG_Y := 2
const RG_Z := 3
const M_HI7 := 0x00FFFFFFFFFFFFFF      # 右移 8 位后去掉符号扩展

static var _fw := PackedInt64Array()     # 面字暂存：10 组 × 8（+ 断面 / 外露 / 室内 / 封口断面 / 封口室内，- 同）
static var _nr := PackedInt64Array()     # 邻块边界：[完整?, S, B, I]
static var _gk := PackedInt32Array()     # 每组的种类和朝向（按族填）


static func creg_of(cx: int, cy: int, cz: int) -> int:
	return ((cx & ((1 << RG_X) - 1)) | ((cy & ((1 << RG_Y) - 1)) << RG_X) | ((cz & ((1 << RG_Z) - 1)) << (RG_X + RG_Y))) << 21


## 块 k（g.mat[k] 必须是最新的）的四边形码。shown：哪些块现在画的是体素（不在里面的邻块按完整楼算）
static func mesh(g: Grid, k: int, shown: Dictionary) -> PackedInt32Array:
	if _fw.size() != 80:
		_fw.resize(80)
		_nr.resize(4)
		_gk.resize(10)
	var a: PackedInt64Array = g.mat[k]
	var out := PackedInt32Array()
	var cx := Grid.kx(k)
	var cy := Grid.ky(k)
	var cz := Grid.kz(k)
	var creg := creg_of(cx, cy, cz)
	_family(g, a, cx, cy, cz, shown, out, creg, 1)
	_family(g, a, cx, cy, cz, shown, out, creg, 2)
	_family(g, a, cx, cy, cz, shown, out, creg, 0)
	return out


## 一族（axis 0 = ±x 用 T 字 / 1 = ±y / 2 = ±z 用 X 字）的两个朝向
static func _family(g: Grid, a: PackedInt64Array, cx: int, cy: int, cz: int, shown: Dictionary, out: PackedInt32Array, creg: int, axis: int) -> void:
	var F := _fw
	F.fill(0)
	var nr := _nr
	_nbr(g, Grid.key(cx + (1 if axis == 0 else 0), cy + (1 if axis == 1 else 0), cz + (1 if axis == 2 else 0)), axis, 0, shown)
	var p_int := nr[0] != 0
	var ps := nr[1]
	var pb := nr[2]
	var pi := nr[3]
	_nbr(g, Grid.key(cx - (1 if axis == 0 else 0), cy - (1 if axis == 1 else 0), cz - (1 if axis == 2 else 0)), axis, 7, shown)
	var m_int := nr[0] != 0
	var ms := nr[1]
	var mb := nr[2]
	var mi := nr[3]
	var d_p := axis * 2
	var d_m := axis * 2 + 1
	var gk := _gk
	gk[0] = (K_BROKEN << 19) | (d_p << 16)
	gk[1] = ((K_ROOF if axis == 1 else K_FACADE) << 19) | (d_p << 16)
	gk[2] = (K_IN << 19) | (d_p << 16)
	gk[3] = (K_BROKEN << 19) | (d_m << 16)        # + 边界的封口朝 -
	gk[4] = (K_IN << 19) | (d_m << 16)
	gk[5] = (K_BROKEN << 19) | (d_m << 16)
	gk[6] = ((K_IN if axis == 1 else K_FACADE) << 19) | (d_m << 16)
	gk[7] = (K_IN << 19) | (d_m << 16)
	gk[8] = (K_BROKEN << 19) | (d_p << 16)        # - 边界的封口朝 +
	gk[9] = (K_IN << 19) | (d_p << 16)
	var orw := 0                                  # 哪些组有面（第 g 位）
	if axis == 1:
		# 平面 = 层边界：面字就是平面字（第 y 层的 + 面在平面 y+1、- 面在平面 y）
		for y in 8:
			var o := y * Grid.LW
			var s := a[o]
			var b := a[o + 1]
			var ii := a[o + 2]
			if s == 0 and ii == 0:
				continue
			var ns := ps
			var nb := pb
			var ni := pi
			if y < 7:
				ns = a[o + 6]
				nb = a[o + 7]
				ni = a[o + 8]
			var f := s & ~ns
			if f != 0:
				var fb := f & nb
				var fe := f & ~ni
				F[y] = fb
				F[8 + y] = fe
				F[16 + y] = f & ~fb & ~fe
				orw |= (1 if fb != 0 else 0) | (2 if fe != 0 else 0) | (4 if F[16 + y] != 0 else 0)
			if y == 7 and p_int:
				var seal := ~s & ii & ns
				if seal != 0:
					F[24 + y] = seal & b
					F[32 + y] = seal & ~b
					orw |= 24
			ns = ms
			nb = mb
			ni = mi
			if y > 0:
				ns = a[o - 6]
				nb = a[o - 5]
				ni = a[o - 4]
			f = s & ~ns
			if f != 0:
				var fb2 := f & nb
				var fe2 := f & ~ni
				F[40 + y] = fb2
				F[48 + y] = fe2
				F[56 + y] = f & ~fb2 & ~fe2
				orw |= (32 if fb2 != 0 else 0) | (64 if fe2 != 0 else 0) | (128 if F[56 + y] != 0 else 0)
			if y == 0 and m_int:
				var seal2 := ~s & ii & ns
				if seal2 != 0:
					F[64 + y] = seal2 & b
					F[72 + y] = seal2 & ~b
					orw |= 768
		for gi in 10:
			if (orw >> gi) & 1:
				_emit(out, F, gi * 8, 1 if gi < 5 else 0, gk[gi] | creg)
		return
	# ±z（X 字）/ ±x（T 字）：一层里错一行
	var wo := Grid.W_SX if axis == 2 else Grid.W_ST
	for y in 8:
		var o := y * Grid.LW + wo
		var s := a[o]
		var ii := a[o + 2]
		if s == 0 and ii == 0:
			continue
		var b := a[o + 1]
		var sh := y * 8
		# + 面：邻格 = 下一行（右移 8 位），第 7 行的邻格 = 邻块第 0 行
		var nrow := (ps >> sh) & 0xFF
		var ns := ((s >> 8) & M_HI7) | (nrow << 56)
		var f := s & ~ns
		if f != 0:
			var nb := ((b >> 8) & M_HI7) | (((pb >> sh) & 0xFF) << 56)
			var ni := ((ii >> 8) & M_HI7) | (((pi >> sh) & 0xFF) << 56)
			var fb := f & nb
			var fe := f & ~ni
			var fi := f & ~fb & ~fe
			F[y] = fb
			F[8 + y] = fe
			F[16 + y] = fi
			orw |= (1 if fb != 0 else 0) | (2 if fe != 0 else 0) | (4 if fi != 0 else 0)
		if p_int and nrow != 0:
			var seal := ~s & ii & (nrow << 56)
			if seal != 0:
				F[24 + y] = seal & b
				F[32 + y] = seal & ~b
				orw |= 24
		# - 面：邻格 = 上一行（左移 8 位），第 0 行的邻格 = 邻块第 7 行
		var mrow := (ms >> sh) & 0xFF
		ns = (s << 8) | mrow
		f = s & ~ns
		if f != 0:
			var nb2 := (b << 8) | ((mb >> sh) & 0xFF)
			var ni2 := (ii << 8) | ((mi >> sh) & 0xFF)
			var fb2 := f & nb2
			var fe2 := f & ~ni2
			var fi2 := f & ~fb2 & ~fe2
			F[40 + y] = fb2
			F[48 + y] = fe2
			F[56 + y] = fi2
			orw |= (32 if fb2 != 0 else 0) | (64 if fe2 != 0 else 0) | (128 if fi2 != 0 else 0)
		if m_int and mrow != 0:
			var seal2 := ~s & ii & mrow
			if seal2 != 0:
				F[64 + y] = seal2 & b
				F[72 + y] = seal2 & ~b
				orw |= 768
	for gi in 10:
		if (orw >> gi) & 1 == 0:
			continue
		# 8 层 × 8 行的字节矩阵转置：第 row 个平面字的第 y 字节 = 第 y 层的第 row 行
		var o := gi * 8
		var w0 := F[o]
		var w1 := F[o + 1]
		var w2 := F[o + 2]
		var w3 := F[o + 3]
		var w4 := F[o + 4]
		var w5 := F[o + 5]
		var w6 := F[o + 6]
		var w7 := F[o + 7]
		var t := ((w0 >> 32) ^ w4) & 0xFFFFFFFF
		w0 ^= t << 32
		w4 ^= t
		t = ((w1 >> 32) ^ w5) & 0xFFFFFFFF
		w1 ^= t << 32
		w5 ^= t
		t = ((w2 >> 32) ^ w6) & 0xFFFFFFFF
		w2 ^= t << 32
		w6 ^= t
		t = ((w3 >> 32) ^ w7) & 0xFFFFFFFF
		w3 ^= t << 32
		w7 ^= t
		t = ((w0 >> 16) ^ w2) & 0x0000FFFF0000FFFF
		w0 ^= t << 16
		w2 ^= t
		t = ((w1 >> 16) ^ w3) & 0x0000FFFF0000FFFF
		w1 ^= t << 16
		w3 ^= t
		t = ((w4 >> 16) ^ w6) & 0x0000FFFF0000FFFF
		w4 ^= t << 16
		w6 ^= t
		t = ((w5 >> 16) ^ w7) & 0x0000FFFF0000FFFF
		w5 ^= t << 16
		w7 ^= t
		t = ((w0 >> 8) ^ w1) & 0x00FF00FF00FF00FF
		w0 ^= t << 8
		w1 ^= t
		t = ((w2 >> 8) ^ w3) & 0x00FF00FF00FF00FF
		w2 ^= t << 8
		w3 ^= t
		t = ((w4 >> 8) ^ w5) & 0x00FF00FF00FF00FF
		w4 ^= t << 8
		w5 ^= t
		t = ((w6 >> 8) ^ w7) & 0x00FF00FF00FF00FF
		w6 ^= t << 8
		w7 ^= t
		F[o] = w0
		F[o + 1] = w1
		F[o + 2] = w2
		F[o + 3] = w3
		F[o + 4] = w4
		F[o + 5] = w5
		F[o + 6] = w6
		F[o + 7] = w7
		_emit(out, F, o, 1 if gi < 5 else 0, gk[gi] | creg)


## F[o..o+7] 是 8 个平面字（第 i 个在平面 i + p1），逐个贪心合并成四边形追加到 out
static func _emit(out: PackedInt32Array, F: PackedInt64Array, o: int, p1: int, base: int) -> void:
	var ctz := Grid.CTZ8
	for pl in 8:
		var p := F[o + pl]
		if p == 0:
			continue
		var bp := base | (pl + p1)
		var v := 0
		while p != 0:
			var r := (p >> (v * 8)) & 0xFF
			p &= ~(0xFF << (v * 8))         # 这一行吃掉；后面几行都空了就提前收工
			while r != 0:
				var u0: int = ctz[r]
				var run: int = ctz[(~(r >> u0)) & 0xFF]
				var m := ((1 << run) - 1) << u0
				var h := 1
				while v + h < 8:
					var sh := (v + h) * 8
					if ((p >> sh) & m) != m:
						break
					p &= ~(m << sh)
					h += 1
				out.append(bp | (u0 << 4) | (v << 7) | ((run - 1) << 10) | ((h - 1) << 13))
				r &= ~m
			v += 1


## 邻块 nk 挨着这块的那一面放进 _nr = [完整?, S, B, I]。
## ±y（axis 1）：邻块第 row 层的整层字；±x ±z：邻块每层第 row 行，压成「第 y 字节 = 第 y 层那一行」。
## 完整的块（画的是完整网格）：楼内当实心（S = I & ~B），要封口
static func _nbr(g: Grid, nk: int, axis: int, row: int, shown: Dictionary) -> void:
	var nr := _nr
	var na: Variant = g.mat.get(nk) if shown.has(nk) else null
	var intact := na == null
	var src: Array = []
	var b: PackedInt64Array
	if intact:
		var ci := g._col(Grid.kx(nk), Grid.kz(nk))
		if (ci[0] as PackedInt32Array).is_empty():
			nr[0] = 1
			nr[1] = 0
			nr[2] = 0
			nr[3] = 0
			return
		src = g.layers(ci, Grid.ky(nk))
	else:
		b = na
	nr[0] = 1 if intact else 0
	if axis == 1:
		var s := 0
		var bb := 0
		var ii := 0
		if intact:
			var pat: PackedInt64Array = src[row]
			bb = pat[Grid.W_BX]
			ii = pat[Grid.W_IX]
			s = ii & ~bb
		else:
			var o := row * Grid.LW
			s = b[o]
			bb = b[o + 1]
			ii = b[o + 2]
		nr[1] = s
		nr[2] = bb
		nr[3] = ii
		return
	var wo := Grid.W_SX if axis == 2 else Grid.W_ST
	var sh := row * 8
	var ps := 0
	var pb := 0
	var pi := 0
	for y in 8:
		var bb2 := 0
		var ii2 := 0
		var s2 := 0
		if intact:
			var pat2: PackedInt64Array = src[y]
			bb2 = (pat2[wo + 1] >> sh) & 0xFF
			ii2 = (pat2[wo + 2] >> sh) & 0xFF
			s2 = ii2 & ~bb2
		else:
			var o2 := y * Grid.LW + wo
			s2 = (b[o2] >> sh) & 0xFF
			bb2 = (b[o2 + 1] >> sh) & 0xFF
			ii2 = (b[o2 + 2] >> sh) & 0xFF
		ps |= s2 << (y * 8)
		pb |= bb2 << (y * 8)
		pi |= ii2 << (y * 8)
	nr[1] = ps
	nr[2] = pb
	nr[3] = pi
