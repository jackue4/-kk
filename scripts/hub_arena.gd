extends RefCounted
## 主城两侧的擂台（2026-11-23，用户给的参考图：主岛左右各伸出一块，上面一座抬高的八角擂台）。西「白虎擂」、东「青龙擂」。
## 三米高的八角石台，对边 80 米；1v1 切磋就在台面上打（arena_duel.gd）。朝中心广场一道石阶、朝南一道石阶。
## 这里只管站位：高度表 / 实心格（layout，往 hub_hall.gd 的两米格表里写）和几何常数。
## 学院大厅（ac_hall.gd）的接法：_layout 末尾 layout()；台面网格和能碎的台面（arena_floor.gd）在 ac_hall._build_arena_floor，花纹在 ac_arena.gdshader，
## 玻璃护栏在 ac_hall._solid_at。（老主城那套方块石栏 / 金纹 / 牌坊 / 红幡 / 火盆和台面配色 2026-12-12 随老主城删了）
## 故意不 preload hub_hall.gd（它 preload 这个文件，互相引用会编不过）：hub 参数不标类型，直接调它的 _rect / _put / _block 这些。

const CX := 150.0              # 2026-12-11 122 → 150（学院大厅放大；ac_arena.gdshader、_tasks/academy/layout.py 里同步）。 擂台中心离主城中线多远（西 -CX，东 +CX）；石阶脚下落在主岛东 / 西沿（x = ±72）
const CZ := -28.0
const R := 40.0                # 八角台的边心距（对边 80 米）
const H := 3.0                 # 台面高
const T_GRASS := 1
const T_PAVE := 2
const T_STONE := 5
const T_ARENA := 7             # 台面
const T_CARPET := 8            # 石阶上的红毯
const STAIR_HALF := 6.0        # 石阶半宽（两边各 2 米是石栏那一列，中间 8 米红毯）
const CARPET_HALF := 4.0
const STEPS := 5               # 半米一级、一级两米深
const LOBE_RX := 50.0
const LOBE_RZ := 54.0
const ArenaFloor := preload("res://scripts/arena_floor.gd")     # 2026-11-25 场景破坏：台面能真碎
const R_BREAK := R - 6.0       # 离台心这么远以内的台面格子能碎（台沿一圈、石阶口不碎）
const NAMES := ["白虎擂", "青龙擂"]


static func oct_d(lx: float, lz: float) -> float:
	return maxf(maxf(absf(lx), absf(lz)), (absf(lx) + absf(lz)) * 0.70710678)


## 第 side 座（0 西 / 1 东）台面中心
static func center(side: int) -> Vector3:
	return Vector3(-CX if side == 0 else CX, H, CZ)


## 站在台面上吗（以后接玩法用）：返回 -1 / 0 西 / 1 东
static func arena_at(x: float, z: float) -> int:
	if oct_d(absf(x) - CX, z - CZ) > R - 2.0:
		return -1
	return 0 if x < 0.0 else 1


# ---------- 高度表 ----------

static func layout(hub) -> void:
	var n: int = hub.N
	var hn: int = hub.HN
	for s: float in [-1.0, 1.0]:
		var cx := s * CX
		for j in n:
			for i in n:
				var x := (float(i - hn) + 0.5) * 2.0
				var z := (float(j - hn) + 0.5) * 2.0
				var lx := x - cx
				var lz := z - CZ
				if float(hub._h[j * n + i]) < -900.0:
					# 伸出去的那块地（超椭圆，边沿参差一点）+ 和主岛之间的一段
					var k := pow(absf(lx) / LOBE_RX, 4.0) + pow(absf(lz) / LOBE_RZ, 4.0)
					var neck := x * s > 60.0 and x * s < CX - R + 4.0 and z > -58.0 and z < 8.0
					if k < 0.96 + (float(hub._hash(i, j)) - 0.5) * 0.06 or neck:
						hub._put(i, j, T_GRASS, 0.0)
				if oct_d(lx, lz) <= R:
					hub._put(i, j, T_ARENA, H)
		for k in STEPS:
			var hk := H - 0.5 * float(k + 1)
			# 朝中心广场那道
			var xa := cx - s * (R + 2.0 * float(k))
			var xb := xa - s * 2.0
			var x0 := minf(xa, xb)
			var x1 := maxf(xa, xb)
			hub._rect(x0, CZ - STAIR_HALF, x1, CZ + STAIR_HALF, T_STONE, hk, false)
			hub._rect(x0, CZ - CARPET_HALF, x1, CZ + CARPET_HALF, T_CARPET, hk, false)
			# 朝南那道
			var za := CZ + R + 2.0 * float(k)
			hub._rect(cx - STAIR_HALF, za, cx + STAIR_HALF, za + 2.0, T_STONE, hk, false)
			hub._rect(cx - CARPET_HALF, za, cx + CARPET_HALF, za + 2.0, T_CARPET, hk, false)
			# 石阶两边那一列上是一级级落下去的石栏：实心
			for sg: float in [-1.0, 1.0]:
				hub._block(x0 + 0.1, CZ + sg * (STAIR_HALF - 1.0) - 0.9, x1 - 0.1, CZ + sg * (STAIR_HALF - 1.0) + 0.9, hk + 1.4)
				hub._block(cx + sg * (STAIR_HALF - 1.0) - 0.9, za + 0.1, cx + sg * (STAIR_HALF - 1.0) + 0.9, za + 1.9, hk + 1.4)
		# 石路：从石阶脚下往广场走，接到北面石阶前那条横路；南面石阶脚下一小片铺地
		var foot := cx - s * (R + 2.0 * float(STEPS))
		hub._rect(minf(foot, s * 24.0), CZ - 4.0, maxf(foot, s * 24.0), CZ + 4.0, T_PAVE, 0.0)
		hub._rect(cx - 8.0, CZ + R + 2.0 * float(STEPS), cx + 8.0, CZ + R + 2.0 * float(STEPS) + 4.0, T_PAVE, 0.0)
