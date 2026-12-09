extends RefCounted
## 涩谷关卡：一个 8 米块（16³ 个 0.5 米体素）的体素化和网格化。全是 static，city_world.gd 调。
## 体素值：0 空 1 外墙（楼轮廓最外 0.5 米一圈）2 楼板 / 屋面 3 柱子 9 打碎了（空，但相邻面画成断面）
## 块外的邻居（填充成 18³ 的外圈）：别的体素块照它的值；完整的块 = 4（实心，只是没体素化，室内也当实心——
## 所以体素块边上的室内空气会画一面「隔墙」把完整那边封住）；被塌掉的部分 = 9。
## 故意不写 class_name：用 preload 引用。

const CityData := preload("res://scripts/city/city_data.gd")

const S := 16             # 每块每边体素数
const P := 18             # 加一圈邻居
const VS := 0.5           # 体素边长（米）
const CS := 8.0           # 块边长（米）

const AIR := 0
const WALL := 1
const SLAB := 2
const COL := 3
const INTACT := 4
const BROKEN := 9

## 面的种类（UV2.y，city_bldg.gdshader）
const K_FACADE := 0
const K_ROOF := 1
const K_IN := 2
const K_BROKEN := 3


static func key(cx: int, cy: int, cz: int) -> int:
	return ((cx + 128) << 16) | ((cy + 64) << 8) | (cz + 128)


static func unkey(k: int) -> Vector3i:
	return Vector3i(((k >> 16) & 0xFF) - 128, ((k >> 8) & 0xFF) - 64, (k & 0xFF) - 128)


## 单个体素在「完整（没体素化过）」状态下的值。w = city_world（要它的 d / cut）
static func intact_value(w: Object, gx: int, gy: int, gz: int) -> int:
	var d: CityData = w.get("d")
	var half: int = d.half
	var wx := float(gx) * VS
	var wz := float(gz) * VS
	var i := int(floor(wx)) + half
	var j := int(floor(wz)) + half
	var b: int = d.bid_px(i, j)
	if b == 0 or not d.is_core(b):
		return AIR
	var wy := float(gy) * VS + VS * 0.5
	var base: float = d.b_base[b]
	var top: float = d.b_top[b]
	if wy < base or wy > top:
		return AIR
	var cut: float = (w.get("cut") as PackedFloat32Array)[b]
	if wy > cut:
		return BROKEN
	return _value(d, b, i, j, gx, gz, wy, base, top)


static func _value(d: CityData, b: int, i: int, j: int, gx: int, gz: int, wy: float, base: float, top: float) -> int:
	# 外墙：0.5 米一格，左半格看左边那个像素、右半格看右边
	var ni := i - 1 if (gx & 1) == 0 else i + 1
	var nj := j - 1 if (gz & 1) == 0 else j + 1
	if d.bid_px(ni, j) != b or d.bid_px(i, nj) != b:
		return WALL
	if wy > top - VS:
		return SLAB
	var fh: float = d.b_floor[b]
	if fposmod(wy - (base + 1.0), fh) > fh - VS:
		return SLAB
	if posmod(i, 6) == 0 and posmod(j, 6) == 0:
		return COL
	return AIR


## 体素化一块：返回 {vox: PackedByteArray(4096), cnt: {楼号: 实体素数}}
static func voxelize(w: Object, cx: int, cy: int, cz: int) -> Dictionary:
	var d: CityData = w.get("d")
	var half: int = d.half
	var bb: PackedFloat32Array = d.b_base
	var bt: PackedFloat32Array = d.b_top
	var bf: PackedFloat32Array = d.b_floor
	var cut: PackedFloat32Array = w.get("cut")
	var vox := PackedByteArray()
	vox.resize(S * S * S)
	var cnt := {}
	var gx0 := cx * S
	var gy0 := cy * S
	var gz0 := cz * S
	var y_lo := float(gy0) * VS
	# 同一栋楼在这一块里的竖向花样（外墙 / 室内 / 柱位）只算一次，每根柱子照抄
	var pat := {}
	for vz in S:
		var gz := gz0 + vz
		var j := int(floor(float(gz) * VS)) + half
		var nj := j - 1 if (gz & 1) == 0 else j + 1
		for vx in S:
			var gx := gx0 + vx
			var i := int(floor(float(gx) * VS)) + half
			var b: int = d.bid_px(i, j)
			if b == 0 or not d.is_core(b):
				continue
			var pp: Array = pat.get(b, [])
			if pp.is_empty():
				var base := bb[b]
				var top := minf(bt[b], cut[b])
				if top <= y_lo or base >= y_lo + CS:
					pat[b] = [null]
					continue
				var pw := PackedByteArray()
				var pin := PackedByteArray()
				var pco := PackedByteArray()
				pw.resize(S)
				pin.resize(S)
				pco.resize(S)
				var nw := 0
				var ni := 0
				var nc := 0
				var fh := bf[b]
				var roof := bt[b] - VS
				for vy in S:
					var wy := float(gy0 + vy) * VS + VS * 0.5
					if wy < base or wy > top:
						continue
					pw[vy] = WALL
					nw += 1
					if wy > roof or fposmod(wy - (base + 1.0), fh) > fh - VS:
						pin[vy] = SLAB
						pco[vy] = SLAB
						ni += 1
					else:
						pco[vy] = COL
					nc += 1
				pp = [pw, pin, pco, nw, ni, nc]
				pat[b] = pp
			if pp[0] == null:
				continue
			var ni2 := i - 1 if (gx & 1) == 0 else i + 1
			var arr: PackedByteArray
			var n := 0
			if d.bid_px(ni2, j) != b or d.bid_px(i, nj) != b:
				arr = pp[0]
				n = pp[3]
			elif posmod(i, 6) == 0 and posmod(j, 6) == 0:
				arr = pp[2]
				n = pp[5]
			else:
				arr = pp[1]
				n = pp[4]
			if n == 0:
				continue
			var idx := vx + vz * S
			for vy in S:
				vox[idx] = arr[vy]
				idx += S * S
			cnt[b] = int(cnt.get(b, 0)) + n
	return {"vox": vox, "cnt": cnt}


## 网格化。only_b > 0：只要这栋楼的体素（坍塌体用：别的楼当空、不画封口）。返回 {pos, nrm, uv2}（每四边形 6 个顶点）
## 做法：先拼一个 18³（外圈一层是邻居：体素化了的直接抄、完整的按楼表算 INTACT / BROKEN / AIR），
## 只遍历实体素（墙 / 楼板 / 柱）找露在外面的面，按「方向 × 层」记进 18 张 16×16 的面表，再逐张贪心合并。
## 完整块（INTACT）挨着这块里的空格：在完整块那一侧画一张「封口」（室内色 / 断面色），不然从洞里能看穿完整楼的内部
static func mesh(w: Object, cx: int, cy: int, cz: int, vox: PackedByteArray, only_b := 0) -> Dictionary:
	var d: CityData = w.get("d")
	var half: int = d.half
	var bb: PackedFloat32Array = d.b_base
	var bt: PackedFloat32Array = d.b_top
	var cut: PackedFloat32Array = w.get("cut")
	var vd: Dictionary = w.get("vox")
	var gx0 := cx * S
	var gy0 := cy * S
	var gz0 := cz * S
	var PP := P * P
	# 18×18 列：楼号 / 底 / 有效顶（截断后）/ 原顶
	var cb := PackedInt32Array()
	cb.resize(PP)
	var cbase := PackedFloat32Array()
	cbase.resize(PP)
	var ctop := PackedFloat32Array()
	ctop.resize(PP)
	var cfull := PackedFloat32Array()
	cfull.resize(PP)
	for pz in P:
		var j := int(floor(float(gz0 + pz - 1) * VS)) + half
		for px in P:
			var i := int(floor(float(gx0 + px - 1) * VS)) + half
			var b: int = d.bid_px(i, j)
			if b != 0 and d.is_core(b):
				var ci := px + pz * P
				cb[ci] = b
				cbase[ci] = bb[b]
				ctop[ci] = minf(bt[b], cut[b])
				cfull[ci] = bt[b]
	# 18³：里面抄 vox
	var pv := PackedByteArray()
	pv.resize(P * PP)
	for vy in S:
		for vz in S:
			var src := vz * S + vy * S * S
			var dst := 1 + (vz + 1) * P + (vy + 1) * PP
			for vx in S:
				pv[dst + vx] = vox[src + vx]
	# 外圈：邻居块体素化了就抄它的，没体素化按列算
	var ncache := {}
	for py in P:
		var gy := gy0 + py - 1
		var edge_y := py == 0 or py == P - 1
		var wy := float(gy) * VS + VS * 0.5
		for pz in P:
			var gz := gz0 + pz - 1
			var edge_yz := edge_y or pz == 0 or pz == P - 1
			for px in P:
				if not edge_yz and px != 0 and px != P - 1:
					continue
				var gx := gx0 + px - 1
				var nk := key(gx >> 4, gy >> 4, gz >> 4)
				var arr: Variant = ncache.get(nk, 0)
				if arr is int:
					arr = vd.get(nk)
					ncache[nk] = arr
				var val := AIR
				if arr != null:
					val = (arr as PackedByteArray)[(gx & 15) + (gz & 15) * S + (gy & 15) * S * S]
				else:
					var ci := px + pz * P
					var b := cb[ci]
					if b != 0 and wy >= cbase[ci] and wy <= cfull[ci]:
						val = BROKEN if wy > ctop[ci] else INTACT
				pv[px + pz * P + py * PP] = val
	if only_b > 0:
		for pz in P:
			for px in P:
				if cb[px + pz * P] != only_b:
					for py in P:
						var k := px + pz * P + py * PP
						if pv[k] != BROKEN:
							pv[k] = AIR
				else:
					for py in P:
						if pv[px + pz * P + py * PP] == INTACT:
							pv[px + pz * P + py * PP] = AIR
	# 面表：6 个方向 × 18 层（层号 = 实的那格的坐标 + 1，0 和 17 是外圈的封口），每张 16×16，存 (种类+1)<<16 | 楼号
	var masks := PackedInt32Array()
	masks.resize(108 * S * S)
	var used := PackedByteArray()
	used.resize(108)
	var offs := [1, -1, PP, -PP, P, -P]          # +x -x +y -y +z -z
	for vy in S:
		var wy := float(gy0 + vy) * VS + VS * 0.5
		for vz in S:
			var rowk := 1 + (vz + 1) * P + (vy + 1) * PP
			for vx in S:
				var k := rowk + vx
				var va := pv[k]
				var solid := va >= 1 and va <= 3
				if not solid and vx > 0 and vx < S - 1 and vy > 0 and vy < S - 1 and vz > 0 and vz < S - 1:
					continue
				var colk := (vx + 1) + (vz + 1) * P
				for di in 6:
					var kb: int = k + int(offs[di])
					var vb := pv[kb]
					var sb := vb >= 1 and vb <= 4
					var ax := di >> 1
					var sg := 1 if (di & 1) == 0 else -1
					var code := 0
					var a := 0           # 实的那格在这条轴上的坐标（内部 0..15，外圈 -1 / 16）
					var uu := 0
					var vv := 0
					if solid:
						if sb:
							continue
						var b := cb[colk]
						var kind := K_FACADE
						if vb == BROKEN:
							kind = K_BROKEN
						else:
							var colb := colk
							var wyb := wy
							if ax == 0:
								colb += sg
							elif ax == 2:
								colb += sg * P
							else:
								wyb += float(sg) * VS
							if cb[colb] == b and wyb >= cbase[colb] and wyb <= ctop[colb]:
								kind = K_IN
							elif ax == 1:
								kind = K_ROOF if sg > 0 else K_IN
						code = (kind + 1) * 65536 + b
						a = [vx, vy, vz][ax]
					else:
						# 这格空：挨着的外圈是完整块 → 在完整块那一侧画封口，面朝这格（方向反过来）
						if vb != INTACT or only_b > 0:
							continue
						var nx := vx + (sg if ax == 0 else 0)
						var ny := vy + (sg if ax == 1 else 0)
						var nz := vz + (sg if ax == 2 else 0)
						if nx >= 0 and nx < S and ny >= 0 and ny < S and nz >= 0 and nz < S:
							continue
						var colp := (nx + 1) + (nz + 1) * P
						code = ((K_BROKEN if va == BROKEN else K_IN) + 1) * 65536 + cb[colp]
						sg = -sg
						di = di ^ 1
						a = [nx, ny, nz][ax]
						var c3 := [nx, ny, nz]
						uu = c3[(ax + 1) % 3]
						vv = c3[(ax + 2) % 3]
						var mk2 := di * 18 + a + 1
						masks[mk2 * S * S + uu + vv * S] = code
						used[mk2] = 1
						continue
					var c := [vx, vy, vz]
					uu = c[(ax + 1) % 3]
					vv = c[(ax + 2) % 3]
					var mk := di * 18 + a + 1
					masks[mk * S * S + uu + vv * S] = code
					used[mk] = 1
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var org := Vector3(float(gx0), float(gy0), float(gz0)) * VS
	for mk in 108:
		if used[mk] == 0:
			continue
		var mo := mk * S * S
		var di := mk / 18
		var a := (mk % 18) - 1
		var ax := di >> 1
		var sg := 1 if (di & 1) == 0 else -1
		var au := (ax + 1) % 3
		var av := (ax + 2) % 3
		var nvec := Vector3.ZERO
		nvec[ax] = float(sg)
		var plane := float(a + (1 if sg > 0 else 0))
		for v in S:
			var u := 0
			while u < S:
				var code := masks[mo + u + v * S]
				if code == 0:
					u += 1
					continue
				var w2 := 1
				while u + w2 < S and masks[mo + u + w2 + v * S] == code:
					w2 += 1
				var h2 := 1
				var ok := true
				while v + h2 < S and ok:
					for k in w2:
						if masks[mo + u + k + (v + h2) * S] != code:
							ok = false
							break
					if ok:
						h2 += 1
				for dv in h2:
					for k in w2:
						masks[mo + u + k + (v + dv) * S] = 0
				var p0 := Vector3.ZERO
				p0[ax] = plane
				p0[au] = float(u)
				p0[av] = float(v)
				var p1 := p0
				p1[au] = float(u + w2)
				var p2 := p1
				p2[av] = float(v + h2)
				var p3 := p0
				p3[av] = float(v + h2)
				var q0 := org + p0 * VS
				var q1 := org + p1 * VS
				var q2 := org + p2 * VS
				var q3 := org + p3 * VS
				# (q0 q1 q2 q3) 从法线正方向看是逆时针；Godot 正面 = 顺时针
				if sg > 0:
					pos.append_array([q0, q2, q1, q0, q3, q2])
				else:
					pos.append_array([q0, q1, q2, q0, q2, q3])
				var uvv := Vector2(float(code & 0xFFFF), float((code >> 16) - 1))
				for _t in 6:
					nrm.append(nvec)
					uv2.append(uvv)
				u += w2
	return {"pos": pos, "nrm": nrm, "uv2": uv2}


## 球（带一点起伏）里的实体素打掉（标 9），打掉的 [世界坐标, 值, 楼号] 追加到 out（给碎块用）。
## cnt = 这块的 {楼号: [原有, 现在]}，减「现在」。返回打掉几个
static func carve(w: Object, cx: int, cy: int, cz: int, vox: PackedByteArray, cnt: Dictionary, c: Vector3, r: float, seed: int, out: Array) -> int:
	var d: CityData = w.get("d")
	var half: int = d.half
	var org := Vector3(float(cx), float(cy), float(cz)) * CS
	var lo := ((c - Vector3.ONE * (r + 0.6)) - org) / VS
	var hi := ((c + Vector3.ONE * (r + 0.6)) - org) / VS
	var x0 := clampi(int(floor(lo.x)), 0, S - 1)
	var x1 := clampi(int(ceil(hi.x)), 0, S - 1)
	var y0 := clampi(int(floor(lo.y)), 0, S - 1)
	var y1 := clampi(int(ceil(hi.y)), 0, S - 1)
	var z0 := clampi(int(floor(lo.z)), 0, S - 1)
	var z1 := clampi(int(ceil(hi.z)), 0, S - 1)
	var n := 0
	var rmax := r * 1.18
	var rmax2 := rmax * rmax
	# 球心在体素格坐标里
	var cl := (c - org) / VS - Vector3(0.5, 0.5, 0.5)
	var rv := rmax / VS
	for vy in range(y0, y1 + 1):
		var dy := float(vy) - cl.y
		var ry2 := rv * rv - dy * dy
		if ry2 <= 0.0:
			continue
		for vz in range(z0, z1 + 1):
			var dz := float(vz) - cl.z
			var rz2 := ry2 - dz * dz
			if rz2 <= 0.0:
				continue
			# 这一行只走球里那一段
			var rx := sqrt(rz2)
			var xa := maxi(x0, int(floor(cl.x - rx)))
			var xb := mini(x1, int(ceil(cl.x + rx)))
			var row := vz * S + vy * S * S
			for vx in range(xa, xb + 1):
				var k := vx + row
				var v := vox[k]
				if v < 1 or v > 3:
					continue
				var dx := float(vx) - cl.x
				var dd2 := (dx * dx + dy * dy + dz * dz) * VS * VS
				if dd2 > rmax2:
					continue
				# 边缘起伏：按体素位置的哈希抖 ±18%，楼板比墙硬一点（洞口参差、楼板常常留一截）
				var hsh := float((vx * 73856093 ^ vy * 19349663 ^ vz * 83492791 ^ seed) & 1023) / 1023.0
				var rr := r * (0.82 + 0.36 * hsh) * (0.9 if v == SLAB else 1.0)
				if dd2 > rr * rr:
					continue
				vox[k] = BROKEN
				var p := org + (Vector3(vx, vy, vz) + Vector3(0.5, 0.5, 0.5)) * VS
				var b: int = d.bid_px(int(floor(p.x)) + half, int(floor(p.z)) + half)
				if cnt.has(b):
					(cnt[b] as Array)[1] = int((cnt[b] as Array)[1]) - 1
				out.append([p, v, b])
				n += 1
	return n
