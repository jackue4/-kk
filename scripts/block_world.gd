extends RefCounted
## 方块构件库（2026-12-10 瘦身）。原来这里是木兰草原那张体素大世界：分块流式地形（job_pool.gd 工作线程）、远景色块、
## 天南五区的地貌 / 路网 / 地标 / 点缀物、破坏表、小地图底图……大世界和它唯一的子类 ex/grid_world.gd 都删了，这些跟着删光。
## 2026-12-12 老主城删了：它的天空环境 / 日光（make_environment / make_sun，连 shaders/block_sky.gdshader）和只有老主城 / 老擂台用的
## 牌坊、破旗、火盆、整体放大（_paifang / _banner / _brazier / _scale_from）一起删了。现在只剩灵田农场（hub_farm.gd / farm_plots.gd）在借的，全是静态的：
##   · _box / _xf / _wob：往一组 [顶点, 法线, 顶点色, 索引] 数组里拼方块（材质是 shaders/block_world.gdshader）
##   · 成组的构件：_roof / _hall（配色 STYLES）、_blossom / _bush（TREE_COLS）
##   · CELL / STEP：net.gd 记破坏表用的格子尺寸
## 故意不写 class_name：用 preload 引用。

const CELL := 2.0
const STEP := 1.0


# ---------- 点缀物 ----------

const BOX_F := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]
const BOX_S := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


## 一个方块：c 是线性色；底下四个角压暗一点（假 AO）；em = 自发光。不画底面。
static func _box(a: Array, size: Vector3, xf: Transform3D, c: Color, em := 0.0, shade := 0.72) -> void:
	var v: PackedVector3Array = a[0]
	var nr: PackedVector3Array = a[1]
	var cl: PackedColorArray = a[2]
	var ix: PackedInt32Array = a[3]
	var h := size * 0.5
	for fi in 6:
		if fi == 3:
			continue
		var f: Array = BOX_F[fi]
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var wn := (xf.basis * n).normalized()
		var b := v.size()
		for sg: Vector2 in BOX_S:
			var lp: Vector3 = (n + u * sg.x + w * sg.y) * h
			var k := 1.0 if lp.y > 0.0 or em > 0.0 else shade
			if fi == 2:
				k = 1.08
			v.append(xf * lp)
			nr.append(wn)
			cl.append(Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0), minf(em, 1.0)))
		ix.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
	a[0] = v
	a[1] = nr
	a[2] = cl
	a[3] = ix


static func _xf(p: Vector3, yaw := 0.0, tilt := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(tilt), p)


## 建筑的配色：[墙, 梁柱 / 门, 瓦, 台基]。0 草原村屋 / 城垣 1 白垣 2 （旧）云阙 3 血色禁地的残垒 4 （旧）赤岩 5 坠魔谷的黑石古殿
## 6 黄枫宗（灰石墙、朱红梁柱、藏青瓦）7 落云宗（白墙、描金梁柱、宝蓝瓦）
const STYLES := [
	[Color(0.82, 0.76, 0.64), Color(0.38, 0.25, 0.19), Color(0.33, 0.31, 0.36), Color(0.6, 0.6, 0.58)],
	[Color(0.93, 0.93, 0.9), Color(0.52, 0.2, 0.16), Color(0.19, 0.24, 0.32), Color(0.78, 0.78, 0.76)],
	[Color(0.87, 0.89, 0.93), Color(0.28, 0.36, 0.44), Color(0.13, 0.21, 0.27), Color(0.8, 0.82, 0.86)],
	[Color(0.50, 0.47, 0.49), Color(0.32, 0.23, 0.21), Color(0.27, 0.24, 0.28), Color(0.43, 0.40, 0.42)],
	[Color(0.9, 0.74, 0.5), Color(0.62, 0.28, 0.18), Color(0.6, 0.26, 0.18), Color(0.86, 0.66, 0.44)],
	[Color(0.33, 0.29, 0.44), Color(0.23, 0.19, 0.32), Color(0.20, 0.17, 0.30), Color(0.29, 0.26, 0.40)],
	[Color(0.78, 0.74, 0.68), Color(0.62, 0.22, 0.14), Color(0.2, 0.24, 0.36), Color(0.62, 0.6, 0.6)],
	[Color(0.94, 0.93, 0.9), Color(0.86, 0.64, 0.24), Color(0.16, 0.3, 0.58), Color(0.8, 0.8, 0.82)],
]


## 中式屋顶：出檐的大檐口、往上收的两层瓦面、屋脊、四个翘角。返回屋顶的高度
static func _roof(a: Array, p: Vector3, w: float, d: float, yaw: float, col: Color) -> float:
	_box(a, Vector3(w + 2.4, 0.36, d + 2.4), _xf(p + Vector3(0.0, 0.18, 0.0), yaw), col * 0.84, 0.0, 0.9)
	_box(a, Vector3(w + 1.1, 0.62, d + 1.1), _xf(p + Vector3(0.0, 0.66, 0.0), yaw), col, 0.0, 0.9)
	_box(a, Vector3(w * 0.66, 0.6, d * 0.66 + 0.2), _xf(p + Vector3(0.0, 1.26, 0.0), yaw), col * 1.12, 0.0, 0.9)
	_box(a, Vector3(w * 0.5, 0.42, 0.5), _xf(p + Vector3(0.0, 1.76, 0.0), yaw), col * 0.8, 0.0, 0.9)
	var bs := Basis(Vector3.UP, yaw)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(a, Vector3(0.8, 0.36, 0.8), _xf(p + bs * Vector3(sx * (w * 0.5 + 1.15), 0.5, sz * (d * 0.5 + 1.15)), yaw), col * 0.9, 0.0, 0.9)
	return 1.95


## 一座殿 / 楼 / 亭：台基 + tiers 层（每层一圈墙、一道梁、一顶屋顶，往上逐层收小）。style 见 STYLES
static func _hall(a: Array, p: Vector3, w: float, d: float, hgt: float, yaw: float, style: int, tiers: int) -> void:
	var st: Array = STYLES[style]
	var bs := Basis(Vector3.UP, yaw)
	_box(a, Vector3(w + 1.8, 0.7, d + 1.8), _xf(p + Vector3(0.0, 0.35, 0.0), yaw), st[3])
	var y := 0.7
	for t in tiers:
		var k := 1.0 - 0.24 * float(t)
		var ww := w * k
		var dd := d * k
		var hh := hgt * (1.0 if t == 0 else 0.72)
		_box(a, Vector3(ww, hh, dd), _xf(p + Vector3(0.0, y + hh * 0.5, 0.0), yaw), st[0], 0.0, 0.82)
		_box(a, Vector3(ww + 0.3, 0.4, dd + 0.3), _xf(p + Vector3(0.0, y + hh - 0.2, 0.0), yaw), st[1])
		if t == 0:
			# 门：正面一块深色
			_box(a, Vector3(minf(ww * 0.34, 2.2), hh * 0.7, 0.24), _xf(p + bs * Vector3(0.0, y + hh * 0.35, -dd * 0.5 - 0.06), yaw), (st[1] as Color) * 0.55)
			if style == 2 or style >= 5:
				# 两扇亮着的窗：宗门是暖黄的，古殿是紫的
				var wc := Color(0.5, 0.95, 1.0) if style == 2 else (Color(0.7, 0.36, 1.0) if style == 5 else Color(1.0, 0.8, 0.42))
				for sx: float in [-1.0, 1.0]:
					_box(a, Vector3(maxf(ww * 0.09, 0.5), hh * 0.34, 0.3), _xf(p + bs * Vector3(sx * ww * 0.32, y + hh * 0.52, -dd * 0.5 - 0.1), yaw), wc, 0.9)
		y += hh
		y += _roof(a, p + Vector3(0.0, y, 0.0), ww, dd, yaw, st[2]) - 0.75
	_box(a, Vector3(0.4, 1.4, 0.4), _xf(p + Vector3(0.0, y + 0.9, 0.0), yaw), (st[2] as Color) * 0.8)     # 宝顶


## 花树 / 阔叶树：歪一点的树干 + 几团树冠。style 0 紫藤（带垂下来的花穗）1 粉樱 2 绿树 3 白里透粉（云阙）
const TREE_COLS := [
	[Color(0.62, 0.42, 0.82), Color(0.74, 0.56, 0.9), Color(0.52, 0.34, 0.74), Color(0.84, 0.7, 0.94)],
	[Color(0.96, 0.62, 0.74), Color(1.0, 0.76, 0.84), Color(0.9, 0.5, 0.66), Color(1.0, 0.88, 0.92)],
	[Color(0.2, 0.46, 0.2), Color(0.28, 0.54, 0.22), Color(0.16, 0.38, 0.2), Color(0.36, 0.6, 0.26)],
	[Color(0.98, 0.9, 0.94), Color(0.96, 0.8, 0.88), Color(0.9, 0.94, 1.0), Color(1.0, 0.96, 0.98)],
]
## 2026-11-23 一团树冠 / 一块石头歪多少（弧度，按位置定、不抽随机数）：挨着的两团顶面不再平行，就不会共面闪烁
static func _wob(p: Vector3) -> Vector3:
	var h := sin(p.x * 12.9898 + p.z * 78.233 + p.y * 37.719) * 43758.5453
	var h2 := sin(p.x * 39.346 + p.z * 11.135 + p.y * 83.155) * 24634.6345
	return Vector3((h - floorf(h) - 0.5) * 0.08, 0.0, (h2 - floorf(h2) - 0.5) * 0.08)


static func _blossom(a: Array, p: Vector3, s: float, rng: RandomNumberGenerator, style: int) -> void:
	var cols: Array = TREE_COLS[style]
	var th := rng.randf_range(2.6, 4.2) * s
	var lean := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
	_box(a, Vector3(0.8 * s, th, 0.8 * s), _xf(p + Vector3(0.0, th * 0.5, 0.0), 0.0, lean), Color(0.3, 0.2, 0.15))
	var top := p + Vector3(-lean.z * th * 0.5, th, lean.x * th * 0.5)
	_box(a, Vector3(5.4, 2.4, 5.4) * s, _xf(top + Vector3(0.0, 0.9 * s, 0.0), rng.randf() * 0.5, _wob(top)), cols[rng.randi() % 4], 0.0, 0.62)
	for i in 3:
		var o := Vector3(rng.randf_range(-2.3, 2.3), rng.randf_range(0.6, 2.8), rng.randf_range(-2.3, 2.3)) * s
		var w := rng.randf_range(2.4, 3.8) * s
		_box(a, Vector3(w, w * 0.62, w), _xf(top + o, rng.randf() * 0.5, _wob(top + o)), cols[rng.randi() % 4], 0.0, 0.64)
	if style == 0:
		for i in 4:
			var o2 := Vector3(rng.randf_range(-2.4, 2.4), 0.0, rng.randf_range(-2.4, 2.4)) * s
			var l := rng.randf_range(1.0, 2.2) * s
			_box(a, Vector3(0.5 * s, l, 0.5 * s), _xf(top + o2 + Vector3(0.0, 0.2 - l * 0.5, 0.0)), cols[3], 0.0, 0.9)


static func _bush(a: Array, p: Vector3, s: float, c: Color, rng: RandomNumberGenerator) -> void:
	_box(a, Vector3(1.6, 1.1, 1.6) * s, _xf(p + Vector3(0, 0.55 * s, 0), rng.randf() * TAU), c, 0.0, 0.6)
	_box(a, Vector3(1.0, 0.8, 1.0) * s, _xf(p + Vector3(0.9 * s, 0.4 * s, 0.5 * s)), c * 1.2, 0.0, 0.6)
