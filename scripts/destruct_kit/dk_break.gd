extends Node3D
## DK 通用场景破坏 · 合并网格里的「整件」道具（车 / 集装箱 / 路障 / 沙袋 / 木箱 / 岩柱…）（2026-12-14 DK-04，先接旧金山战损大桥）。
## 道具在关卡里是按块合并成大网格画的（一件一个节点太贵），所以「打掉一件」= 网格不动、着色器按顶点里带的道具号把这件收成一个点：
##   · 顶点：UV2.y = 道具号（1 起；0 = 不能打的）。着色器 include shaders/destruct_kit/dk_break.gdshaderinc，vertex() 里 DKB_VERTEX(UV2.y)
##     —— 死了的道具顶点全挪到原点，三角形退化不画，阴影也跟着没（不用 discard，片元零开销）。
##   · 死活表：R8 纹理 256 × 行数（号 & 255, 号 >> 8），死 = 255。一帧里打掉几件只传一次。
##   · 碰撞：关卡给 kill_box(盒子号) 的回调，打掉那件把它登记的实心盒子作废。
##   · 打：blast(爆点, 半径, 力度, 方向) → 附近几件扣血（DkProps 空间索引，只看爆点附近的格子）；血扣完 = 碎：碎块 / 大块 / 烟尘走 DkWorld 的对象池。
##   · 车 / 油桶（种类 VEH / BOOM）碎的时候自己再炸一下（隔 0.15～0.45 秒，回调关卡的 dx_city_blast，本地算、不另外联机同步：
##     各端收到的是同一串爆炸，血量、连锁的结果一样）。压在它上面的（叠着的集装箱）跟着碎。
## 用法见 sf_level._build_break：add(包围盒, 盒子号, 种类, 颜色) 逐件登记 → finish() → bind(材质) → 关卡的 dx_city_blast 里先调 blast()。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const DkProps := preload("res://scripts/destruct_kit/dk_props.gd")

enum { LIGHT, VEH, HEAVY, BOOM }
const HP := [1.0, 2.0, 3.2, 0.6]          # 一炸扣 力度 × 半径 / 2（0.6～2.5 倍）× 离得远打折：拳脚（半径 2）路障一下、车两三下；大招一下
const CHAIN_R := [0.0, 5.5, 0.0, 6.5]     # 碎了自己再炸多大（0 = 不炸）

var debris: Node = null          # DkWorld.debris（dk_debris.gd）
var floor_fn: Callable           # (x, z, y) → 脚下多高（碎块落地）
var kill_box: Callable           # (盒子号) → 作废关卡的实心盒子
var chain_fn: Callable           # (爆点, 半径, 力度, 方向) → 关卡的 dx_city_blast（连锁）
var mobile := false

var lo := PackedVector3Array()   # 每件的包围盒（世界坐标）；第 0 件占位
var hi := PackedVector3Array()
var kind := PackedByteArray()
var col := PackedColorArray()
var hp := PackedFloat32Array()
var dead := PackedByteArray()
var boxes: Array = []            # 每件 PackedInt32Array
var stats := {"props": 0, "killed": 0, "chains": 0, "blasts": 0, "us": 0, "us_max": 0}

var _idx: DkProps
var _img: Image
var _tex: ImageTexture
var _dirty := false
var _mats: Array = []
var _pend: Array = []            # [到点的时刻, 爆点, 半径, 方向]（连锁）
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "DkBreak"
	lo.append(Vector3.ZERO)
	hi.append(Vector3.ZERO)
	kind.append(0)
	col.append(Color.WHITE)
	hp.append(0.0)
	dead.append(1)
	boxes.append(PackedInt32Array())
	_rng.seed = 1214


## 登记一件：ab = 世界包围盒，bx = 它的实心盒子号，k = 种类（LIGHT / VEH / HEAVY / BOOM），c = 碎块颜色。返回道具号（1 起）
func add(ab: AABB, bx: PackedInt32Array, k: int, c: Color) -> int:
	var id := lo.size()
	lo.append(ab.position)
	hi.append(ab.end)
	kind.append(k)
	col.append(c)
	# 大的扛打一点；一般的（路障 / 沙袋 / 木箱）封顶 1：拳脚一下就碎
	hp.append(float(HP[k]) * clampf(pow(ab.size.x * ab.size.y * ab.size.z / 12.0, 0.25), 0.7, 1.0 if k == LIGHT else 1.8))
	dead.append(0)
	boxes.append(bx)
	return id


## 登记完：建空间索引和死活表
func finish() -> void:
	_idx = DkProps.new()
	for i in range(1, lo.size()):
		var c := (lo[i] + hi[i]) * 0.5
		_idx.add(kind[i], i, Vector3(c.x, lo[i].y, c.z), (hi[i] - lo[i]).length() * 0.5)
	var rows := maxi(1, (lo.size() + 255) / 256)
	_img = Image.create(256, rows, false, Image.FORMAT_R8)
	_img.fill(Color(0, 0, 0))
	_tex = ImageTexture.create_from_image(_img)
	stats["props"] = lo.size() - 1


## 让这份材质认道具号（着色器得 include dk_break.gdshaderinc）
func bind(m: ShaderMaterial) -> void:
	if m == null:
		return
	m.set_shader_parameter("dkb_dead", _tex)
	m.set_shader_parameter("dkb_on", true)
	_mats.append(m)


func count() -> int:
	return lo.size() - 1


func alive(id: int) -> bool:
	return id > 0 and id < dead.size() and dead[id] == 0


## 爆点附近的道具扣血；返回打没打到东西
func blast(c: Vector3, r: float, power: float, dir: Vector3) -> bool:
	if _idx == null:
		return false
	var t0 := Time.get_ticks_usec()
	var hit := false
	var dmg0 := clampf(power, 0.3, 3.0) * clampf(r / 2.0, 0.6, 2.5)
	for k: int in _idx.query(c, r + 2.0):
		var i := _idx.index[k]
		if dead[i] != 0:
			_idx.kill(k)
			continue
		# 球和包围盒最近点的距离
		var q := c.clamp(lo[i], hi[i])
		var d := q.distance_to(c)
		if d > r:
			continue
		hit = true
		hp[i] -= dmg0 * lerpf(1.0, 0.45, d / maxf(r, 0.01))
		if hp[i] <= 0.0:
			_idx.kill(k)
			_break(i, c, dir, power)
	stats["blasts"] = int(stats["blasts"]) + 1
	var us := Time.get_ticks_usec() - t0
	stats["us"] = int(stats["us"]) + us
	stats["us_max"] = maxi(int(stats["us_max"]), us)
	return hit


## 直接打碎第 i 件（自检 / 关卡脚本用）
func smash(i: int, from: Vector3) -> void:
	if alive(i):
		_break(i, from, Vector3.ZERO, 1.0)


func _break(i: int, c: Vector3, dir: Vector3, power: float) -> void:
	dead[i] = 1
	stats["killed"] = int(stats["killed"]) + 1
	_img.set_pixel(i & 255, i >> 8, Color(1, 0, 0))
	_dirty = true
	if kill_box.is_valid():
		for b: int in boxes[i]:
			kill_box.call(b)
	_fx(i, c, dir, power)
	var k := int(kind[i])
	var ctr := (lo[i] + hi[i]) * 0.5
	if float(CHAIN_R[k]) > 0.0 and chain_fn.is_valid():
		_pend.append([Time.get_ticks_msec() + _rng.randi_range(150, 450), ctr, float(CHAIN_R[k]), (ctr - c).normalized()])
		set_process(true)
	# 压在它上面的（叠着的集装箱 / 搭在车上的板子）：底在它顶附近、水平有重叠 → 一起碎
	for k2: int in _idx.query(Vector3(ctr.x, lo[i].y, ctr.z), (hi[i] - lo[i]).length() * 0.5 + 2.0):
		var j := _idx.index[k2]
		if dead[j] != 0 or j == i:
			continue
		if lo[j].y > hi[i].y - 1.2 and lo[j].y < hi[i].y + 0.6 and lo[j].x < hi[i].x and hi[j].x > lo[i].x and lo[j].z < hi[i].z and hi[j].z > lo[i].z:
			_idx.kill(k2)
			_break(j, ctr, Vector3.DOWN, 0.6)


## 碎块 / 大块 / 烟尘（数量按包围盒大小和档位定；颜色一半固有色、一半暗的）
func _fx(i: int, c: Vector3, dir: Vector3, power: float) -> void:
	if debris == null:
		return
	var a := lo[i]
	var b := hi[i]
	var sz := b - a
	var vol := sz.x * sz.y * sz.z
	var k := int(kind[i])
	var bn: String = ["brk_prop", "brk_metal", "brk_concrete_s", "brk_metal"][k]
	if SfxLib.since(bn) > 60:
		SfxLib.play_at(bn, (a + b) * 0.5, -5.0, _rng.randf_range(0.92, 1.1), 16.0, 120.0)
	var n := int(clampf(vol * 0.9, 6.0, 40.0 if not mobile else 16.0))
	var base: Color = col[i]
	var fy := float(floor_fn.call((a.x + b.x) * 0.5, (a.z + b.z) * 0.5, b.y + 1.0)) if floor_fn.is_valid() else a.y
	for _n in n:
		var p := Vector3(_rng.randf_range(a.x, b.x), _rng.randf_range(a.y, b.y), _rng.randf_range(a.z, b.z))
		var out := (p - c)
		out = out.normalized() if out.length() > 0.01 else Vector3.UP
		var v := out * _rng.randf_range(3.0, 9.0) * clampf(power, 0.6, 1.6) + dir * 3.0 + Vector3(0, _rng.randf_range(2.0, 6.0), 0)
		var cc := base if _rng.randf() < 0.55 else base.darkened(_rng.randf_range(0.3, 0.6))
		debris.call("chip", p, v, _rng.randf_range(0.18, 0.55), _rng.randf_range(1.6, 2.6), fy, cc, false)
	# 大的才出几块真模拟的大块（车门 / 箱板）
	var nb := 0 if vol < 4.0 else (1 if vol < 25.0 else 2)
	for _n in nb:
		var p2 := Vector3(_rng.randf_range(a.x, b.x), b.y, _rng.randf_range(a.z, b.z))
		debris.call("big", p2, (p2 - c).normalized() * 6.0 + Vector3(0, 7.0, 0), _rng.randf_range(0.7, 1.3), base.darkened(0.25))
	# 烟：贴地一圈；会炸的另加两团橙的（火球，不发光的平涂色，不闪屏）
	var ctr := (a + b) * 0.5
	var rad := maxf(sz.x, sz.z) * 0.5 + 0.8
	var np := 3 if mobile else 5
	for m in np:
		var an := TAU * float(m) / float(np) + _rng.randf() * 0.5
		var o := Vector3(cos(an), 0.0, sin(an))
		debris.call("puff", Vector3(ctr.x, a.y + 0.6, ctr.z) + o * rad * 0.5, o * 3.0 + Vector3(0, 1.0, 0), clampf(rad, 1.2, 3.5), 1.4, fy, Color(0.62, 0.60, 0.58))
	if float(CHAIN_R[k]) > 0.0:
		for m in 2:
			debris.call("puff", ctr + Vector3(0, 0.5 + float(m), 0), Vector3(0, 2.5 + float(m) * 2.0, 0), clampf(rad * 1.3, 2.0, 5.0), 0.7, fy, Color(1.0, 0.55, 0.18) if m == 0 else Color(0.98, 0.82, 0.36))


func _process(_dt: float) -> void:
	if _dirty:
		_dirty = false
		_tex.update(_img)
	if _pend.is_empty():
		if not _dirty:
			set_process(false)
		return
	var now := Time.get_ticks_msec()
	var i := 0
	while i < _pend.size():
		var e: Array = _pend[i]
		if int(e[0]) <= now:
			_pend.remove_at(i)
			stats["chains"] = int(stats["chains"]) + 1
			chain_fn.call(e[1], float(e[2]), 1.0, e[3])
		else:
			i += 1


func _ready() -> void:
	set_process(false)


## 没打掉的里离 p 最近的那件（自检用）：返回道具号，没有 = 0
func nearest(p: Vector3, k := -1, maxd := 80.0) -> int:
	var best := 0
	var bd := maxd
	for i in range(1, lo.size()):
		if dead[i] != 0 or (k >= 0 and int(kind[i]) != k):
			continue
		var d := ((lo[i] + hi[i]) * 0.5).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func stats_text() -> String:
	var n := maxi(int(stats["blasts"]), 1)
	return "道具 %d 件、打掉 %d、连锁 %d · 每炸 均 %d / 最大 %d µs" % [int(stats["props"]), int(stats["killed"]), int(stats["chains"]),
		int(stats["us"]) / n, int(stats["us_max"])]


## 平涂材质（scripts/city/city_cel.gd）的「认道具号」版：同一段正文，前面插一个 vertex()（不改涩谷那边的文件）
static var _cel_sh: Shader = null

static func cel_shader(cel: GDScript) -> Shader:
	if _cel_sh == null:
		var cm := cel.get_script_constant_map()
		var body: String = cm["BODY"]
		_cel_sh = Shader.new()
		_cel_sh.code = String(cm["HEAD"]) + "#include \"res://shaders/destruct_kit/dk_break.gdshaderinc\"\nvoid vertex() {\n\tDKB_VERTEX(UV2.y)\n}\n" + body
	return _cel_sh
