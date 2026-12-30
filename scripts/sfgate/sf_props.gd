extends Node3D
## SF-02 战损大桥的「零件库」（2026-12-14）：往金门大桥桥面上摆东西用的小模型 —— 各种车（好的 / 烧毁的 / 翻倒的）、
## 路障、沙袋、集装箱、岩柱、路灯、弹坑边的翘板、焦痕、烟和火。全部用方块 / 棱柱在代码里拼，顶点色，和桥同一张平涂材质。
## 摆哪儿在 sf_wreck.gd（它 extends 这个文件）。
## 2026-12-14 第二轮：负责人嫌方块拼的精度不够 —— 石柱、木箱、锥桶、帐篷、碎石换成 miniw_assets 烘出来的模型，另加模型车 / 机甲 /
## 铁穹机器的残骸（model / mveh，见「模型道具」一节；库在 sf_models.gd，烘焙在 _tasks/sfgate/bake_props.gd）。
## 模型也是按块合并成大网格、整座桥共用一份带图集的材质；资源文件缺了就自动退回方块画法。
##
## 坐标：都按「桥面坐标」(s, u) 给 —— s = 沿桥中线的弧长（北引桥头 0 → 南头约 2701 米），u = 横向偏移（正的在西 / 太平洋一侧）。
## frame(s, u, yaw) 给出那一点的局部坐标系：x = 横向（u 正方向）、y = 垂直桥面、**−z = 沿桥往南（s 增大）**；车头朝 −z，yaw 0 = 朝南开。
##
## 碰撞（用户 2026-11-23 的规矩：摆出来的装饰也要有碰撞、不穿模）：
##   · 挡路的东西一律登记成 SfData 的实心盒子（solid / solid_ramp），而且**至少 WALL_H 高** —— 0.5 ~ 1.2 米的矮东西人会一帧蹦上去、
##     打架时镜头跟着抖（近战关卡设计的通病：齐腰的坎最卡人），所以矮掩体统一做到 1.3 米当墙，要么就压到 0.4 米以下不给碰撞；
##   · 斜着的翘板 / 倒下的梁用斜顶盒子，能走上去；
##   · 细的（路灯杆、钢筋、垂下来的吊索）、贴地的（焦痕、碎渣、锥桶）不登记。
## 两档网格：「大件」（车、集装箱、岩柱…，1.6 公里内画、投影）和「小件」（焦痕、碎渣、行李…，420 米内画、不投影），各按 300 米切块。
## 能打碎（2026-12-14 DK-04，用户：「金门大桥上面的载具装饰物不能破坏，这些也要能被破坏」）：挡路的整件（车 / 集装箱 / 路障 / 沙袋 /
## 木箱 / 岩柱…）摆的时候包一层 _pb() … _pe(种类, 颜色)：中间加的面 UV2.y = 道具号、模型顶点也记上号，登记的实心盒子归这件。
## 摆完 brk 里是每件 [包围盒, 盒子号, 种类, 颜色]，sf_level 交给 scripts/destruct_kit/dk_break.gd 管（打碎 = 着色器按号收掉 + 碰撞作废 + 碎块）。
## 贴地的（焦痕 / 裂纹 / 碎渣 / 锥桶 / 行李）、路灯、门架、翘起的桥面板不登记，打不碎。
## 故意不写 class_name：用 preload 引用。

const DkBreak := preload("res://scripts/destruct_kit/dk_break.gd")
const SfGeo := preload("res://scripts/sfgate/sf_geo.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const SfModels := preload("res://scripts/sfgate/sf_models.gd")

const CHUNK := 300.0
const WALL_H := 1.3
const NOC := Color(-1.0, 0.0, 0.0)          # 「不另给颜色」

const CONC := Color(0.80, 0.78, 0.74)
const CONC_D := Color(0.60, 0.58, 0.55)
const ROAD := Color(0.459, 0.467, 0.49)      # 和 sf_bridge 的 ROAD 同色
const STONE := Color(0.70, 0.66, 0.60)
const STONE_D := Color(0.52, 0.49, 0.46)
const CHAR := Color(0.17, 0.16, 0.17)
const CHAR_L := Color(0.27, 0.25, 0.25)
const RUST := Color(0.50, 0.27, 0.16)
const GLASS := Color(0.14, 0.19, 0.25)
const TYRE := Color(0.09, 0.09, 0.10)
const DARK := Color(0.14, 0.14, 0.16)
const OLIVE := Color(0.40, 0.46, 0.28)
const OLIVE_D := Color(0.29, 0.34, 0.22)
const CANVAS := Color(0.50, 0.53, 0.34)
const SAND := Color(0.82, 0.72, 0.52)
const SAND_D := Color(0.68, 0.58, 0.40)
const STEEL := Color(0.60, 0.62, 0.66)
const STEEL_D := Color(0.38, 0.40, 0.44)
const ORANGE := Color(0.86, 0.29, 0.19)
const ORANGE_D := Color(0.66, 0.21, 0.15)
const SCORCH := Color(0.19, 0.19, 0.21)
const SCORCH_L := Color(0.28, 0.28, 0.31)
const WHITE := Color(0.89, 0.89, 0.87)
const RED := Color(0.82, 0.18, 0.16)
const BLUE := Color(0.20, 0.40, 0.74)
const YELLOW := Color(0.96, 0.78, 0.18)
const GREEN := Color(0.22, 0.56, 0.36)
const WOOD := Color(0.66, 0.50, 0.31)
const WOOD_D := Color(0.48, 0.35, 0.22)
const LAMP_ON := Color(1.0, 0.96, 0.82)
# 模型的顶点色：rgb 乘到贴图上、a = 保留多少饱和度（shaders/sfgate/sf_prop.gdshader）
const BURNT := Color(0.33, 0.31, 0.30, 0.15)      # 烧成焦壳
const WRECK := Color(0.64, 0.61, 0.59, 0.55)      # 被打瘫的：蒙了灰、褪色，还认得出原来的漆
const DULL := Color(0.84, 0.82, 0.80, 0.8)
const PILLAR := Color(0.93, 0.89, 0.82, 1.0)
const PILLAR_D := Color(0.83, 0.79, 0.73, 1.0)
const TRUSS_C := Color(0.92, 0.36, 0.25, 1.0)     # 白桁架乘成大桥的国际橙
# 模型的合并块：投影的大件 200 米一块、不投影的小件 600 米一块。大件别合太大 —— 四级平行光阴影每一级都要把「碰到这一级的块」整块重画。
# 实测（网页档，出生点朝北）：600 米一块 = 175 次绘制 / 124 万图元，200 米一块 = 181 次 / 116 万；不投影 = 171 次 / 106 万。取 200。
const MCHUNK := 200.0
const MCHUNK_SMALL := 600.0
# 模型车 / 机甲放进世界里的缩放（模型是 Q 版比例，按「和旁边的方块车差不多大」调的）
const MSCALE := {"car": 0.8, "buggy": 0.8, "cabrio": 1.1, "mech": 0.8, "breaker": 0.8, "drill": 1.0, "titan": 0.85, "claw": 1.15, "gunner": 1.15, "jet": 1.0}
const PAINTS := [Color(0.94, 0.94, 0.92), Color(0.72, 0.74, 0.77), Color(0.18, 0.18, 0.20), Color(0.80, 0.20, 0.18), Color(0.22, 0.42, 0.72),
		Color(0.20, 0.58, 0.56), Color(0.93, 0.86, 0.66), Color(0.18, 0.24, 0.42), Color(0.30, 0.52, 0.34), Color(0.55, 0.75, 0.90)]
const BOX_PAINTS := [Color(0.20, 0.42, 0.70), Color(0.72, 0.26, 0.18), Color(0.24, 0.52, 0.36), Color(0.90, 0.90, 0.88), Color(0.88, 0.62, 0.16), Color(0.36, 0.40, 0.46)]
## 各种车的外廓 [宽, 高, 长]（碰撞盒 / 占位用）
const DIMS := {"sedan": [1.8, 1.45, 4.5], "taxi": [1.8, 1.6, 4.5], "police": [1.8, 1.6, 4.5], "suv": [1.95, 1.85, 4.9], "pickup": [1.9, 1.7, 5.2],
		"ambulance": [2.1, 2.75, 5.7], "boxtruck": [2.5, 3.6, 7.8], "bus": [2.55, 3.25, 12.0], "semi": [2.5, 3.4, 7.4], "trailer": [2.6, 4.1, 13.6],
		"tanker": [2.6, 3.8, 12.4], "flatbed": [2.6, 1.5, 12.2], "mtruck": [2.5, 3.2, 8.0], "humvee": [2.2, 2.1, 4.7], "tank": [3.6, 2.5, 7.2],
		"firetruck": [2.5, 3.3, 9.4]}

var bridge                       # sf_bridge.gd 的节点（不标类型：免得两个脚本互相 preload）
var data                         # SfData
var mobile := false
var hw := 20.0                   # 桥面半宽
var rw := 16.0                   # 路面半宽
var total := 0.0                 # 桥面全长
var tris := 0
var solids := 0
var burns: Array = []            # 烟 / 火 [位置, 大小, 种类 0 烟柱 1 火]
var rng := RandomNumberGenerator.new()
var mrng := RandomNumberGenerator.new()   # 模型自己的随机数：不动 rng 的序列，原来方块件的布局不跟着变
var use_models := true
var mtris := 0
var mcount := {}                  # 模型名 → 摆了几个
var mskip: PackedStringArray = [] # 位置被占、没摆成的模型（调布局时看）
# 布局阶段只记纯绘制参数，保持 _pb / _pe 和随机数在原调用栈同步执行。
var visual_failed := false
var _recording := false
var _draws := {}
var _models_by_tile := [{}, {}]
var _uses := {}
var _mbig := {}                   # 块号 → SurfaceTool
var _msmall := {}
var _cur_s := 0.0
var _wheels_n := 0
var _big := {}                   # 块号 → SfGeo
var _small := {}
var _g: Object                   # 现在往哪块里加
var _keep: Array = []            # 要空着的圆 [s, u, r]（刷怪点 / 出生点）
var brk: Array = []              # DK-04 能打碎的整件：[AABB, PackedInt32Array 盒子号, 种类（DkBreak.LIGHT/VEH/HEAVY/BOOM）, 碎块颜色]，第 i 个 = 道具号 i + 1
var brk_mats: Array = []         # 认道具号的材质（emit_all 填，sf_level 交给 DkBreak.bind）
var _pid := 0                    # 现在加的面 / 模型记成哪件（0 = 不能打的）
var _pdep := 0                   # _pb 套了几层（只认最外层）
var _pbox0 := 0                  # 这件从第几个实心盒子开始
var _mpid := {}                  # 模型合并块 → PackedFloat32Array（每个顶点的道具号，按 append 的顺序）
var _used: Array = []            # 已经摆了东西的圆 [s, u, r]


# ---------- 坐标 / 分块 ----------

## 之后加的面进 s 处的「大件」块
func big(s: float) -> void:
	var k := int(floorf(s / CHUNK))
	if not _big.has(k):
		_big[k] = SfGeo.new()
	_g = _big[k]
	_g.ky = float(_pid)
	_cur_s = s


## 之后加的面进 s 处的「小件」块
func small(s: float) -> void:
	var k := int(floorf(s / CHUNK))
	if not _small.has(k):
		_small[k] = SfGeo.new()
	_g = _small[k]
	_g.ky = float(_pid)
	_cur_s = s


## 桥面上的点（人行道比路面高 0.25）；dy = 再抬高多少
func pt(s: float, u: float, dy := 0.0) -> Vector3:
	var q: Array = bridge.at_s(s)
	var c: Vector3 = q[0]
	var d: Vector2 = q[1]
	return c + Vector3(-d.y, 0.0, d.x) * u + Vector3(0.0, (0.25 if absf(u) > rw else 0.0) + dy, 0.0)


## (s, u) 处贴着桥面的局部坐标系（见头注释），顺手把当前块切到这里的「大件」
func frame(s: float, u: float, yaw := 0.0, dy := 0.0) -> Transform3D:
	big(s)
	var q: Array = bridge.at_s(s)
	var d: Vector2 = q[1]
	var a: Vector3 = (bridge.at_s(s - 2.0) as Array)[0]
	var b: Vector3 = (bridge.at_s(s + 2.0) as Array)[0]
	var r := Vector3(-d.y, 0.0, d.x)
	var f := b - a
	f -= r * f.dot(r)
	f = f.normalized() if f.length() > 0.01 else Vector3(d.x, 0.0, d.y)
	var up := r.cross(f).normalized()
	var bs := Basis(r, up, -f) * Basis(Vector3.UP, yaw)
	return Transform3D(bs, pt(s, u, dy))


func in_hole(s: float, u: float, m := 0.0) -> bool:
	return bool(bridge.in_hole(s, u, m))


## 这个圆能不能摆（不压刷怪点 / 出生点、不压已经摆了的、不在洞上、不出路面）
func clear_at(s: float, u: float, r: float, on_road := true) -> bool:
	if on_road and absf(u) + r * 0.6 > rw:
		return false
	if in_hole(s, u, r * 0.7 + 0.6):
		return false
	for e: Array in _keep:
		if Vector2(s - float(e[0]), u - float(e[1])).length() < r + float(e[2]):
			return false
	for e: Array in _used:
		if Vector2(s - float(e[0]), u - float(e[1])).length() < r + float(e[2]):
			return false
	return true


## 局部 yaw 的车头方向在桥面坐标 (s, u) 里是哪儿（yaw 0 = 朝南 = s 增大）
static func along(yaw: float) -> Vector2:
	return Vector2(cos(yaw), -sin(yaw))


func take(s: float, u: float, r: float) -> void:
	_used.append([s, u, r])


func keep(s: float, u: float, r: float) -> void:
	_keep.append([s, u, r])


# ---------- 基本体 ----------

func _record(draw: Callable) -> void:
	if not _draws.has(_g):
		_draws[_g] = []
	_draws[_g].append([_g.ky, draw])


func _face(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, cen: Vector3, c: Color) -> void:
	var n := (p1 - p0).cross(p3 - p0)
	if n.length_squared() < 1.0e-9:
		n = (p2 - p1).cross(p0 - p1)
		if n.length_squared() < 1.0e-9:
			return
	n = n.normalized()
	if n.dot((p0 + p1 + p2 + p3) * 0.25 - cen) < 0.0:
		n = -n
	_g.quad(p0, p1, p2, p3, n, c)


## 八个角的盒子（底面四角 b、顶面四角 t，同一顺序绕一圈）；怎么歪着放都行（法线按离中心的方向定）
func hx(b: Array, t: Array, c: Color, tc := NOC, bc := NOC) -> void:
	if _recording:
		_record(hx.bind(b, t, c, tc, bc))
		return
	var cen := Vector3.ZERO
	for k in 4:
		cen += (b[k] as Vector3) + (t[k] as Vector3)
	cen /= 8.0
	for k in 4:
		var j := (k + 1) % 4
		_face(b[k], b[j], t[j], t[k], cen, c)
	_face(t[0], t[1], t[2], t[3], cen, c if tc.r < 0.0 else tc)
	_face(b[0], b[1], b[2], b[3], cen, c if bc.r < 0.0 else bc)


## 盒子：xf 局部坐标里中心 at、三边 size
func ob(xf: Transform3D, size: Vector3, at: Vector3, c: Color, tc := NOC) -> void:
	if _recording:
		_record(ob.bind(xf, size, at, c, tc))
		return
	var o := xf * at
	var ax := xf.basis.x * (size.x * 0.5)
	var ay := xf.basis.y * (size.y * 0.5)
	var az := xf.basis.z * (size.z * 0.5)
	hx([o - ax - ay - az, o + ax - ay - az, o + ax - ay + az, o - ax - ay + az],
			[o - ax + ay - az, o + ax + ay - az, o + ax + ay + az, o - ax + ay + az], c, tc)


## 棱台：底面中心 at、bx × bz，顶面抬高 h、tx × tz（off = 顶面再平移，做歪的 / 楔形）
func fr(xf: Transform3D, at: Vector3, bx: float, bz: float, tx: float, tz: float, h: float, c: Color, tc := NOC, off := Vector3.ZERO) -> void:
	if _recording:
		_record(fr.bind(xf, at, bx, bz, tx, tz, h, c, tc, off))
		return
	var o := xf * at
	var ex := xf.basis.x
	var ez := xf.basis.z
	var t := o + xf.basis.y * h + xf.basis * off
	hx([o - ex * bx * 0.5 - ez * bz * 0.5, o + ex * bx * 0.5 - ez * bz * 0.5, o + ex * bx * 0.5 + ez * bz * 0.5, o - ex * bx * 0.5 + ez * bz * 0.5],
			[t - ex * tx * 0.5 - ez * tz * 0.5, t + ex * tx * 0.5 - ez * tz * 0.5, t + ex * tx * 0.5 + ez * tz * 0.5, t - ex * tx * 0.5 + ez * tz * 0.5], c, tc)


## 棱柱（轮子 / 油罐 / 岩柱 / 炮管）：中心 at，轴 axis（0 = x、1 = y、2 = z）长 ln，两头半径 r0 / r1，sides 条边
func cyl(xf: Transform3D, at: Vector3, axis: int, r0: float, r1: float, ln: float, sides: int, c: Color, cap := NOC) -> void:
	if _recording:
		_record(cyl.bind(xf, at, axis, r0, r1, ln, sides, c, cap))
		return
	var o := xf * at
	var bs := xf.basis
	var ad: Vector3 = [bs.x, bs.y, bs.z][axis]
	var e1: Vector3 = [bs.y, bs.z, bs.x][axis]
	var e2: Vector3 = [bs.z, bs.x, bs.y][axis]
	var a := o - ad * (ln * 0.5)
	var b := o + ad * (ln * 0.5)
	var pa := PackedVector3Array()
	var pb := PackedVector3Array()
	for k in sides:
		var an := TAU * (float(k) + 0.5) / float(sides)
		var n := e1 * cos(an) + e2 * sin(an)
		pa.append(a + n * r0)
		pb.append(b + n * r1)
	for k in sides:
		var j := (k + 1) % sides
		var am := TAU * (float(k) + 1.0) / float(sides)
		_g.quad(pa[k], pa[j], pb[j], pb[k], e1 * cos(am) + e2 * sin(am), c)
	var cc := c if cap.r < 0.0 else cap
	for k in range(1, sides - 1):
		if r0 > 0.01:
			_g.tri(pa[0], pa[k], pa[k + 1], -ad, cc)
		if r1 > 0.01:
			_g.tri(pb[0], pb[k], pb[k + 1], ad, cc)


## 两点之间的方条（钢筋 / 梁 / 桅杆），世界坐标
func bar(a: Vector3, b: Vector3, w: float, c: Color, h := -1.0) -> void:
	if _recording:
		_record(bar.bind(a, b, w, c, h))
		return
	_g.beam(a, b, w, c, h)


# ---------- 能打碎的整件（DK-04） ----------

## 开始一件：之后加的面 / 模型 / 实心盒子都归它，直到 _pe
func _pb() -> void:
	_pdep += 1
	if _pdep > 1:
		return
	_pid = brk.size() + 1
	_pbox0 = data.box_count()
	if _g != null:
		_g.ky = float(_pid)


## 收尾：k = 种类（0 一般 1 车 2 重的 3 会炸的），c = 碎块颜色。这件一个实心盒子都没登记 = 不算（号空着，永远不死）
func _pe(k: int, c: Color) -> void:
	_pdep -= 1
	if _pdep > 0:
		return
	var b1: int = data.box_count()
	var bx := PackedInt32Array()
	var ab := AABB()
	for i in range(_pbox0, b1):
		bx.append(i)
		var a := _box_aabb(i)
		ab = a if bx.size() == 1 else ab.merge(a)
	if bx.is_empty():
		ab = AABB(Vector3(0.0, -1.0e6, 0.0), Vector3.ONE * 0.01)
	else:
		# 模型的碰撞盒是收了一圈的（手臂 / 车镜伸在外面）：包围盒放大一点
		ab = ab.grow(0.25)
	brk.append([ab, bx, k, c])
	_pid = 0
	if _g != null:
		_g.ky = 0.0


## 暂停 / 接着记（件中间夹的贴地焦痕、裂纹不归这件）
func _pz() -> int:
	var v := _pid
	_pid = 0
	if _g != null:
		_g.ky = 0.0
	return v


func _pr(v: int) -> void:
	_pid = v
	if _g != null:
		_g.ky = float(v)


func _box_aabb(i: int) -> AABB:
	var cx: float = data.bx[i]
	var cz: float = data.bz[i]
	var hx: float = data.bhx[i]
	var hz: float = data.bhz[i]
	var c: float = data.bc[i]
	var sn: float = data.bs[i]
	var ex := absf(hx * c) + absf(hz * sn)
	var ez := absf(hx * sn) + absf(hz * c)
	var y0: float = data.by0[i]
	var y1: float = maxf(data.by1a[i], data.by1b[i])
	return AABB(Vector3(cx - ex, y0, cz - ez), Vector3(ex * 2.0, y1 - y0, ez * 2.0))


# ---------- 碰撞 ----------

## 把 xf 里的一个盒子（中心 at、三边 size）登记成实心：歪着的按外包算；不到 WALL_H 高的补到 WALL_H
func solid(xf: Transform3D, size: Vector3, at: Vector3, min_h := WALL_H) -> void:
	var c := xf * at
	var ref := Vector2(xf.basis.z.x, xf.basis.z.z)
	if ref.length() < 0.35:
		ref = Vector2(xf.basis.x.x, xf.basis.x.z)
	if ref.length() < 0.35:
		ref = Vector2(xf.basis.y.x, xf.basis.y.z)
	ref = ref.normalized()
	var ux := Vector3(ref.x, 0.0, ref.y)
	var uz := Vector3(-ref.y, 0.0, ref.x)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for k in 8:
		var q := xf.basis * (Vector3(-1.0 if k & 1 else 1.0, -1.0 if k & 2 else 1.0, -1.0 if k & 4 else 1.0) * size * 0.5)
		var v := Vector3(q.dot(ux), q.y, q.dot(uz))
		lo = lo.min(v)
		hi = hi.max(v)
	var cen := c + ux * ((lo.x + hi.x) * 0.5) + uz * ((lo.z + hi.z) * 0.5)
	var y0 := c.y + lo.y
	var y1 := maxf(c.y + hi.y, y0 + min_h)
	data.add_box(Vector2(cen.x, cen.z), Vector2((hi.x - lo.x) * 0.5, (hi.z - lo.z) * 0.5), atan2(ref.y, ref.x), y0, y1)
	solids += 1


## 斜面（翘起的桥面板 / 倒下的梁）：p0 → p1 是顶面中线（世界坐标），宽 w、厚 thick；切成 n 段，每段底 = 这段最低的顶 − thick（下面空着的地方能钻）
func solid_ramp(p0: Vector3, p1: Vector3, w: float, thick: float, n := 3) -> void:
	var d := Vector2(p1.x - p0.x, p1.z - p0.z)
	if d.length() < 0.05:
		return
	var ang := atan2(d.y, d.x)
	for k in n:
		var a := p0.lerp(p1, float(k) / float(n))
		var b := p0.lerp(p1, float(k + 1) / float(n))
		var m := (a + b) * 0.5
		data.add_box(Vector2(m.x, m.z), Vector2(d.length() / float(n) * 0.5, w * 0.5), ang, minf(a.y, b.y) - thick, a.y, b.y)
		solids += 1


# ---------- 模型道具 ----------

func has_model(n: String) -> bool:
	return use_models and SfModels.has(n)


## 放一个模型：xf = 模型脚底中心的坐标系（可以带缩放）；tint 见上面的 BURNT / WRECK；small_tier = 进「小件」（近处才画、不投影）。
## 进哪一块按当前的 s（frame / big / small 刚切到的那里）。
func model(n: String, xf: Transform3D, tint := Color.WHITE, small_tier := false) -> void:
	if _recording:
		if not SfModels.has(n):
			return
		var tiles: Dictionary = _models_by_tile[1 if small_tier else 0]
		var tile := int(floorf(_cur_s / (MCHUNK_SMALL if small_tier else MCHUNK)))
		if not tiles.has(tile):
			tiles[tile] = []
		tiles[tile].append([n, xf, tint, _pid, _cur_s])
		var key := "%s|%s" % [n, tint.to_html()]
		_uses[key] = int(_uses.get(key, 0)) + 1
		return
	var m := SfModels.mesh(n, tint)
	if m == null:
		return
	var k := int(floorf(_cur_s / (MCHUNK_SMALL if small_tier else MCHUNK)))
	var d: Dictionary = _msmall if small_tier else _mbig
	if not d.has(k):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		d[k] = st
	(d[k] as SurfaceTool).append_from(m, 0, xf)
	var pk := ("s%d" if small_tier else "b%d") % k
	var pa: PackedFloat32Array = _mpid.get(pk, PackedFloat32Array())
	var n0 := pa.size()
	pa.resize(n0 + m.surface_get_array_len(0))
	if _pid > 0:
		var fp := float(_pid)
		for q in range(n0, pa.size()):
			pa[q] = fp
	_mpid[pk] = pa
	mtris += SfModels.tris(n)
	mcount[n] = int(mcount.get(n, 0)) + 1


## 把模型按「占多大」摆：size = 三边各多少米
func model_fit(n: String, xf: Transform3D, size: Vector3, at := Vector3.ZERO, tint := Color.WHITE, small_tier := false) -> void:
	var ms := SfModels.size(n)
	model(n, xf * Transform3D(Basis.from_scale(Vector3(size.x / ms.x, size.y / ms.y, size.z / ms.z)), at), tint, small_tier)


## 模型车 / 机甲 / 铁穹机器的残骸。kind 见 MSCALE。o：
##   burnt 烧成焦壳、tint 自己给颜色（WRECK = 被打瘫的）、scale 再乘一个倍数、pose / lean / roll / lift / fire / free 同 veh。
## 碰撞 = 包围盒收一圈（fill，默认 0.8：机甲的手臂、钻头伸在外面，不算进去）。位置被占了不摆、记进 mskip。
func mveh(kind: String, s: float, u: float, yaw: float, o := {}) -> Transform3D:
	if not has_model(kind):
		return Transform3D.IDENTITY
	var k := float(MSCALE.get(kind, 1.0)) * float(o.get("scale", 1.0))
	var sz := SfModels.size(kind) * k
	var rad := maxf(sz.x, sz.z) * 0.5 * 0.8
	if not bool(o.get("free", false)) and not clear_at(s, u, rad, false):
		mskip.append("%s@%.0f,%.0f" % [kind, s, u])
		return Transform3D.IDENTITY
	_pb()
	var xf := frame(s, u, yaw, float(o.get("lift", 0.0)))
	match int(o.get("pose", 0)):
		1:
			xf = xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sz.y * 0.5, sz.x * 0.5, 0.0))
		2:
			xf = xf * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-sz.y * 0.5, sz.x * 0.5, 0.0))
		3:
			xf = xf * Transform3D(Basis(Vector3.BACK, PI), Vector3(0.0, sz.y, 0.0))
	if o.has("lean") or o.has("roll"):
		xf = xf * Transform3D(Basis(Vector3.RIGHT, float(o.get("lean", 0.0))) * Basis(Vector3.BACK, float(o.get("roll", 0.0))), Vector3.ZERO)
	var tint: Color = BURNT if bool(o.get("burnt", false)) else (o.get("tint", Color.WHITE) as Color)
	model(kind, xf * Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO), tint)
	var fill := float(o.get("fill", 0.8))
	solid(xf, Vector3(sz.x * fill, sz.y * 0.92, sz.z * fill), Vector3(0.0, sz.y * 0.46, 0.0))
	_pe(0 if bool(o.get("burnt", false)) else 1, Color(0.30, 0.29, 0.29) if bool(o.get("burnt", false)) else Color(0.62, 0.62, 0.64))
	take(s, u, rad)
	if o.has("fire"):
		burn(xf * Vector3(0.0, sz.y * 0.8, -sz.z * 0.15), float(o["fire"]))
		scorch(s, u, maxf(sz.x, sz.z) * 0.5 + 1.6)
	return xf


## 炸药桶（一堆 n 个，补到 1.3 米高，整堆一个碰撞盒）
func barrels(s: float, u: float, n := 3) -> void:
	if not has_model("barrel"):
		return
	if not clear_at(s, u, 1.5, false):
		mskip.append("barrel@%.0f,%.0f" % [s, u])
		return
	var ms := SfModels.size("barrel")
	var k := WALL_H / ms.y
	_pb()
	var x0 := frame(s, u, mrng.randf() * TAU)
	var d := 0.0 if n == 1 else ms.x * k * 0.58
	for j in n:
		var a := TAU * float(j) / float(n)
		model("barrel", x0 * Transform3D(Basis(Vector3.UP, mrng.randf() * TAU) * Basis.from_scale(Vector3.ONE * k), Vector3(cos(a) * d, 0.0, sin(a) * d)))
	var w := ms.x * k + d * 1.6
	solid(x0, Vector3(w, WALL_H, w), Vector3(0.0, WALL_H * 0.5, 0.0))
	_pe(3, RED.darkened(0.1))
	take(s, u, 1.5)


## 垃圾桶（小件，不挡路）
func bin(s: float, u: float, fallen := false) -> void:
	if not has_model("bin") or in_hole(s, u, 0.6):
		return
	var xf := frame(s, u, mrng.randf() * TAU)
	small(s)
	if fallen:
		xf = xf * Transform3D(Basis(Vector3.RIGHT, 1.5), Vector3(0.0, 0.3, 0.0))
	model("bin", xf * Transform3D(Basis.from_scale(Vector3.ONE * 0.85), Vector3.ZERO), Color.WHITE, true)


## 铁丝网围栏：从 (s, u) 起沿 yaw 排 n 片（一片 3 米宽、2.1 米高，立柱 + 横杆）；gaps = 哪几片没有（被撞开的口子）
func fence(s: float, u: float, yaw: float, n: int, gaps: Array = []) -> void:
	if not has_model("mesh"):
		return
	var x0 := frame(s, u, yaw)
	for k in n:
		if gaps.has(k):
			continue
		_pb()
		var xf := x0 * Transform3D(Basis(Vector3.BACK, mrng.randf_range(-0.1, 0.1)), Vector3(0.0, 0.0, -1.5 - 3.0 * float(k)))
		# 网面用 3 × 2 格拼（一格一米见方，网眼才不会被拉大）
		for iz in 3:
			for iy in 2:
				model_fit("mesh", xf, Vector3(0.06, 1.0, 0.96), Vector3(0.0, 0.08 + 1.0 * float(iy), -0.96 + 0.96 * float(iz)))
		for pz: float in [-1.45, 1.45]:
			ob(xf, Vector3(0.1, 2.25, 0.1), Vector3(0.0, 1.125, pz), STEEL_D)
		ob(xf, Vector3(0.07, 0.07, 2.9), Vector3(0.0, 2.1, 0.0), STEEL_D)
		solid(xf, Vector3(0.3, 2.1, 2.9), Vector3(0.0, 1.05, 0.0))
		_pe(0, STEEL_D)
		var q := Vector2(s, u) + along(yaw) * (1.5 + 3.0 * float(k))
		take(q.x, q.y, 1.5)


## 警示钢板路障：从 (s, u) 起沿 yaw 排 n 块（一块 2 米宽、1.4 米高，底下两只脚），有的换成锈铁板
func steel(s: float, u: float, yaw: float, n: int) -> void:
	if not has_model("warn"):
		return
	var x0 := frame(s, u, yaw)
	for k in n:
		_pb()
		var xf := x0 * Transform3D(Basis(Vector3.UP, mrng.randf_range(-0.07, 0.07)), Vector3(0.0, 0.0, -1.0 - 2.05 * float(k)))
		model_fit("rust" if mrng.randf() < 0.3 else "warn", xf, Vector3(0.24, 1.4, 2.0))
		for pz: float in [-0.7, 0.7]:
			ob(xf, Vector3(0.9, 0.12, 0.14), Vector3(0.0, 0.06, pz), DARK)
		solid(xf, Vector3(0.4, 1.4, 2.0), Vector3(0.0, 0.7, 0.0))
		_pe(0, YELLOW.darkened(0.2))
		var q := Vector2(s, u) + along(yaw) * (1.0 + 2.05 * float(k))
		take(q.x, q.y, 1.1)


## 断下来的一节桁架（k 米见方的钢架，刷成桥的国际橙）；tilt = 歪多少；上面有时再搭半节小的
func truss(s: float, u: float, yaw: float, k := 2.2, tilt := 0.0) -> void:
	if not has_model("truss"):
		return
	if not clear_at(s, u, k * 0.6, false):
		mskip.append("truss@%.0f,%.0f" % [s, u])
		return
	_pb()
	var xf := frame(s, u, yaw, -0.15 if tilt != 0.0 else 0.0) * Transform3D(Basis(Vector3.BACK, tilt), Vector3.ZERO)
	model_fit("truss", xf, Vector3(k, k, k), Vector3.ZERO, TRUSS_C)
	if mrng.randf() < 0.5:
		model_fit("truss", xf * Transform3D(Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, 0.5), Vector3(k * 0.2, k * 0.85, 0.0)), Vector3(k, k, k) * 0.55, Vector3.ZERO, TRUSS_C)
	solid(xf, Vector3(k, k, k), Vector3(0.0, k * 0.5, 0.0))
	_pe(2, TRUSS_C)
	take(s, u, k * 0.6)


## 带贴图的混凝土块（cracked = 裂纹石砖那种）；roll = 歪多少
func block(s: float, u: float, yaw: float, size: Vector3, cracked := false, roll := 0.0) -> void:
	if not has_model("concrete"):
		return
	var rad := maxf(size.x, size.z) * 0.6
	if not clear_at(s, u, rad, false):
		mskip.append("block@%.0f,%.0f" % [s, u])
		return
	_pb()
	var xf := frame(s, u, yaw, -0.1) * Transform3D(Basis(Vector3.BACK, roll), Vector3.ZERO)
	model_fit("cracked" if cracked else "concrete", xf, size)
	solid(xf, size, Vector3(0.0, size.y * 0.5, 0.0))
	_pe(2, CONC)
	take(s, u, rad)


## 掉下来的车轮（小件，平躺着，不挡路）
func wheel(s: float, u: float) -> void:
	if not has_model("wheel") or in_hole(s, u, 0.6) or absf(u) > hw - 0.8:
		return
	var xf := frame(s, u, mrng.randf() * TAU)
	small(s)
	model("wheel", xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * 0.75), Vector3(0.0, 0.15, -0.37)), Color.WHITE, true)


## 修补用的铁板（小件，平铺在地上）：(s, u) 周围撒 n 块
func plates(s: float, u: float, n := 3) -> void:
	if not has_model("plate"):
		return
	small(s)
	for _k in n:
		var q := s + mrng.randf_range(-2.2, 2.2)
		var qu := u + mrng.randf_range(-2.2, 2.2)
		if in_hole(q, qu, 0.9) or absf(qu) > rw - 0.8:
			continue
		var xf := Transform3D(Basis(Vector3.UP, mrng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * mrng.randf_range(1.1, 1.5)), pt(q, qu, 0.11))
		model("plate", xf, Color.WHITE, true)


# ---------- 车 ----------

func _wheel(xf: Transform3D, at: Vector3, r: float, w: float, burnt: bool) -> void:
	var n := 6 if mobile else 8
	if burnt:
		cyl(xf, at + Vector3(0.0, -r * 0.3, 0.0), 0, r * 0.62, r * 0.62, w * 0.8, n, STEEL_D, CHAR)
	else:
		cyl(xf, at, 0, r, r, w, n, TYRE, STEEL_D)


func _wheels(xf: Transform3D, x: float, zs: Array, r: float, w: float, burnt: bool) -> void:
	for z: float in zs:
		_wheel(xf, Vector3(-x, r, z), r, w, burnt)
		_wheel(xf, Vector3(x, r, z), r, w, burnt)


## 车门（开着的）：sd = 哪一侧（±1），hinge = 门轴的 z，门往后长 ln
func _door(xf: Transform3D, sd: float, x: float, hinge: float, ln: float, y: float, h: float, c: Color) -> void:
	var dx := xf * Transform3D(Basis(Vector3.UP, sd * 1.05), Vector3(sd * x, y, hinge))
	ob(dx, Vector3(0.07, h, ln), Vector3(0.0, h * 0.5, ln * 0.5), c)
	ob(dx, Vector3(0.05, h * 0.42, ln * 0.8), Vector3(0.0, h * 1.02, ln * 0.5), GLASS)


## 小轿车 / 出租车 / 警车（车头朝 −z）
func _sedan(xf: Transform3D, paint: Color, o: Dictionary, kind: String) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else paint
	var glass := Color(0.06, 0.06, 0.07) if burnt else GLASS
	var crush := float(o.get("crush", 0.0))
	var ch := 0.50 * (1.0 - crush * 0.75)
	ob(xf, Vector3(1.8, 0.56, 4.5), Vector3(0.0, 0.62, 0.0), body)
	if kind == "police" and not burnt:
		ob(xf, Vector3(1.83, 0.5, 1.9), Vector3(0.0, 0.62, 0.25), WHITE)
	if kind == "taxi" and not burnt:
		ob(xf, Vector3(1.83, 0.14, 3.2), Vector3(0.0, 0.70, 0.2), DARK)
	ob(xf, Vector3(1.62, ch, 2.3), Vector3(0.0, 0.90 + ch * 0.5, 0.3), glass)
	ob(xf, Vector3(1.56, 0.09, 1.95), Vector3(0.0, 0.94 + ch, 0.3), CHAR_L if burnt else paint)
	ob(xf, Vector3(1.84, 0.22, 0.14), Vector3(0.0, 0.44, -2.26), DARK)
	ob(xf, Vector3(1.84, 0.22, 0.14), Vector3(0.0, 0.44, 2.26), DARK)
	if burnt:
		ob(xf, Vector3(1.83, 0.24, 1.5), Vector3(0.0, 0.72, -1.3), RUST)
		ob(xf, Vector3(1.4, 0.05, 1.2), Vector3(0.0, 0.97 + ch, 0.3), RUST)
	else:
		for sx: float in [-0.6, 0.6]:
			ob(xf, Vector3(0.38, 0.13, 0.06), Vector3(sx, 0.74, -2.26), LAMP_ON)
			ob(xf, Vector3(0.36, 0.13, 0.06), Vector3(sx, 0.76, 2.26), RED)
		if kind == "taxi":
			ob(xf, Vector3(0.6, 0.18, 0.28), Vector3(0.0, 1.57, 0.3), WHITE)
		elif kind == "police":
			ob(xf, Vector3(0.52, 0.14, 0.3), Vector3(-0.28, 1.56, 0.3), RED)
			ob(xf, Vector3(0.52, 0.14, 0.3), Vector3(0.28, 1.56, 0.3), BLUE)
	_wheels(xf, 0.84, [-1.42, 1.42], 0.34, 0.26, burnt)
	var door := int(o.get("door", 0))
	if door & 1:
		_door(xf, -1.0, 0.9, -0.75, 1.05, 0.38, 0.56, body)
	if door & 2:
		_door(xf, 1.0, 0.9, -0.75, 1.05, 0.38, 0.56, body)


func _suv(xf: Transform3D, paint: Color, o: Dictionary, kind: String) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else paint
	var glass := Color(0.06, 0.06, 0.07) if burnt else GLASS
	if kind == "pickup":
		ob(xf, Vector3(1.9, 0.72, 5.2), Vector3(0.0, 0.76, 0.0), body)
		ob(xf, Vector3(1.74, 0.52, 1.7), Vector3(0.0, 1.38, -0.55), glass)
		ob(xf, Vector3(1.7, 0.09, 1.55), Vector3(0.0, 1.68, -0.55), body)
		ob(xf, Vector3(1.6, 0.06, 2.1), Vector3(0.0, 1.13, 1.45), DARK)
		for sx: float in [-0.9, 0.9]:
			ob(xf, Vector3(0.1, 0.34, 2.2), Vector3(sx, 1.28, 1.45), body)
		ob(xf, Vector3(1.9, 0.34, 0.1), Vector3(0.0, 1.28, 2.55), body)
	else:
		ob(xf, Vector3(1.95, 0.78, 4.9), Vector3(0.0, 0.80, 0.0), body)
		ob(xf, Vector3(1.8, 0.58, 3.3), Vector3(0.0, 1.48, 0.45), glass)
		ob(xf, Vector3(1.76, 0.1, 3.1), Vector3(0.0, 1.81, 0.45), CHAR_L if burnt else paint)
		ob(xf, Vector3(1.82, 0.6, 0.12), Vector3(0.0, 1.48, 2.12), body)
	ob(xf, Vector3(1.98, 0.24, 0.16), Vector3(0.0, 0.5, -2.5 if kind != "pickup" else -2.64), DARK)
	if burnt:
		ob(xf, Vector3(1.97, 0.3, 1.6), Vector3(0.0, 0.95, -1.5), RUST)
	else:
		for sx: float in [-0.66, 0.66]:
			ob(xf, Vector3(0.4, 0.16, 0.06), Vector3(sx, 0.98, -2.47 if kind != "pickup" else -2.62), LAMP_ON)
			ob(xf, Vector3(0.3, 0.2, 0.06), Vector3(sx, 0.98, 2.47 if kind != "pickup" else 2.62), RED)
	_wheels(xf, 0.9, [-1.55, 1.55], 0.4, 0.3, burnt)
	var door := int(o.get("door", 0))
	if door & 1:
		_door(xf, -1.0, 0.98, -0.9, 1.1, 0.45, 0.72, body)
	if door & 2:
		_door(xf, 1.0, 0.98, -0.9, 1.1, 0.45, 0.72, body)


func _ambulance(xf: Transform3D, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else WHITE
	ob(xf, Vector3(2.1, 0.8, 5.7), Vector3(0.0, 0.85, 0.0), body)
	ob(xf, Vector3(1.96, 0.62, 1.5), Vector3(0.0, 1.56, -1.95), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(1.9, 0.1, 1.4), Vector3(0.0, 1.92, -1.95), body)
	ob(xf, Vector3(2.12, 1.5, 3.7), Vector3(0.0, 2.0, 0.95), body)
	if not burnt:
		ob(xf, Vector3(2.14, 0.2, 5.72), Vector3(0.0, 1.02, 0.0), RED)
		ob(xf, Vector3(2.14, 0.5, 0.9), Vector3(0.0, 2.1, 0.95), RED)
		ob(xf, Vector3(1.2, 0.16, 0.3), Vector3(0.0, 2.06, -1.6), RED)
	else:
		ob(xf, Vector3(2.14, 0.5, 2.0), Vector3(0.0, 1.9, 0.4), RUST)
	_wheels(xf, 0.98, [-1.9, 1.75], 0.42, 0.3, burnt)
	if int(o.get("door", 0)) != 0:
		# 后门敞着
		for sx: float in [-1.0, 1.0]:
			var dx := xf * Transform3D(Basis(Vector3.UP, PI + sx * 0.52), Vector3(sx * 1.02, 1.3, 2.85))
			ob(dx, Vector3(0.06, 1.4, 1.0), Vector3(0.0, 0.7, -0.5), body)


func _boxtruck(xf: Transform3D, paint: Color, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	ob(xf, Vector3(2.2, 0.32, 7.6), Vector3(0.0, 0.78, 0.0), DARK)
	ob(xf, Vector3(2.3, 1.55, 1.9), Vector3(0.0, 1.72, -2.9), CHAR if burnt else paint)
	ob(xf, Vector3(2.12, 0.66, 0.08), Vector3(0.0, 2.02, -3.87), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.34, 0.5, 1.1), Vector3(0.0, 2.02, -3.1), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.5, 2.7, 5.6), Vector3(0.0, 2.28, 1.05), CHAR_L if burnt else WHITE)
	if burnt:
		ob(xf, Vector3(2.52, 1.2, 2.4), Vector3(0.0, 2.4, 0.2), RUST)
	else:
		ob(xf, Vector3(2.52, 0.5, 5.2), Vector3(0.0, 2.7, 1.05), paint)
		for sx: float in [-0.8, 0.8]:
			ob(xf, Vector3(0.4, 0.18, 0.06), Vector3(sx, 1.25, -3.86), LAMP_ON)
	_wheels(xf, 1.02, [-2.8, 1.7, 2.9], 0.5, 0.36, burnt)


func _bus(xf: Transform3D, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else WHITE
	ob(xf, Vector3(2.55, 2.55, 12.0), Vector3(0.0, 1.78, 0.0), body)
	ob(xf, Vector3(2.59, 0.95, 10.6), Vector3(0.0, 2.18, 0.3), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.3, 1.25, 0.08), Vector3(0.0, 2.02, -6.02), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(1.7, 0.26, 2.6), Vector3(0.0, 3.16, 1.6), CHAR_L if burnt else STEEL)
	if burnt:
		ob(xf, Vector3(2.58, 0.7, 5.0), Vector3(0.0, 1.2, -1.5), RUST)
		ob(xf, Vector3(2.0, 0.06, 6.0), Vector3(0.0, 3.07, -2.0), RUST)
	else:
		ob(xf, Vector3(2.58, 0.24, 12.02), Vector3(0.0, 1.30, 0.0), GREEN)
		ob(xf, Vector3(2.58, 0.14, 12.02), Vector3(0.0, 1.06, 0.0), BLUE)
		ob(xf, Vector3(1.6, 0.26, 0.06), Vector3(0.0, 2.84, -6.03), YELLOW)
		for sx: float in [-0.9, 0.9]:
			ob(xf, Vector3(0.4, 0.2, 0.06), Vector3(sx, 0.95, -6.02), LAMP_ON)
			ob(xf, Vector3(0.3, 0.3, 0.06), Vector3(sx, 1.2, 6.02), RED)
	ob(xf, Vector3(2.57, 0.3, 0.2), Vector3(0.0, 0.6, -6.0), DARK)
	_wheels(xf, 1.05, [-4.0, 3.6], 0.52, 0.36, burnt)
	if int(o.get("door", 0)) != 0 and not burnt:
		ob(xf, Vector3(0.5, 2.0, 0.08), Vector3(1.5, 1.6, -4.9), body)


## 牵引车头（长头的美式卡车）
func _semi(xf: Transform3D, paint: Color, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else paint
	var glass := Color(0.06, 0.06, 0.07) if burnt else GLASS
	ob(xf, Vector3(2.0, 0.36, 7.0), Vector3(0.0, 0.88, 0.2), DARK)
	ob(xf, Vector3(2.2, 1.3, 1.9), Vector3(0.0, 1.55, -2.55), body)
	ob(xf, Vector3(1.5, 0.9, 0.1), Vector3(0.0, 1.5, -3.52), STEEL_D if burnt else STEEL)
	ob(xf, Vector3(2.4, 2.2, 2.0), Vector3(0.0, 2.1, -0.6), body)
	ob(xf, Vector3(2.2, 0.8, 0.08), Vector3(0.0, 2.6, -1.62), glass)
	ob(xf, Vector3(2.44, 0.7, 1.0), Vector3(0.0, 2.6, -0.9), glass)
	ob(xf, Vector3(2.4, 2.5, 1.1), Vector3(0.0, 2.25, 0.95), body)
	fr(xf, Vector3(0.0, 3.2, -0.6), 2.3, 2.0, 2.3, 0.6, 0.6, body, NOC, Vector3(0.0, 0.0, 0.7))
	for sx: float in [-1.12, 1.12]:
		cyl(xf, Vector3(sx, 2.5, 1.62), 1, 0.1, 0.1, 2.4, 6, STEEL_D if burnt else STEEL)
		cyl(xf, Vector3(sx * 0.98, 0.95, 0.4), 2, 0.36, 0.36, 1.5, 8, STEEL_D if burnt else STEEL)
	ob(xf, Vector3(1.4, 0.14, 1.6), Vector3(0.0, 1.13, 2.7), STEEL_D)
	if burnt:
		ob(xf, Vector3(2.22, 0.6, 1.2), Vector3(0.0, 1.7, -2.6), RUST)
	else:
		for sx: float in [-0.85, 0.85]:
			ob(xf, Vector3(0.34, 0.24, 0.06), Vector3(sx, 1.3, -3.52), LAMP_ON)
	_wheels(xf, 1.02, [-2.6], 0.52, 0.34, burnt)
	_wheels(xf, 0.95, [2.1, 3.2], 0.52, 0.6, burnt)


## 厢式挂车（kind "trailer"）/ 油罐挂车（"tanker"）/ 平板拖着电缆盘（"flatbed"）；原点在车长的正中
func _trailer(xf: Transform3D, paint: Color, o: Dictionary, kind: String) -> void:
	var burnt := bool(o.get("burnt", false))
	ob(xf, Vector3(2.2, 0.26, 13.2), Vector3(0.0, 1.17, 0.0), DARK)
	for sx: float in [-0.9, 0.9]:
		ob(xf, Vector3(0.16, 1.05, 0.16), Vector3(sx, 0.53, -4.4), STEEL_D)
	_wheels(xf, 0.98, [4.5, 5.7], 0.52, 0.6, burnt)
	if kind == "trailer":
		ob(xf, Vector3(2.6, 2.8, 13.6), Vector3(0.0, 2.7, 0.0), CHAR_L if burnt else WHITE)
		if burnt:
			ob(xf, Vector3(2.62, 1.3, 5.0), Vector3(0.0, 2.3, -2.0), RUST)
			ob(xf, Vector3(2.0, 0.06, 7.0), Vector3(0.0, 4.11, 1.0), CHAR)
		else:
			ob(xf, Vector3(2.62, 0.55, 9.5), Vector3(0.0, 3.3, 0.0), paint)
			ob(xf, Vector3(2.62, 0.14, 13.62), Vector3(0.0, 1.5, 0.0), paint.darkened(0.25))
		for sx: float in [-0.8, -0.25, 0.25, 0.8]:
			ob(xf, Vector3(0.07, 2.6, 0.06), Vector3(sx, 2.7, 6.82), STEEL_D)
	elif kind == "tanker":
		cyl(xf, Vector3(0.0, 2.5, 0.0), 2, 1.25, 1.25, 12.0, 8 if mobile else 12, CHAR_L if burnt else STEEL, CHAR if burnt else STEEL_D)
		if not burnt:
			cyl(xf, Vector3(0.0, 2.5, 0.0), 2, 1.28, 1.28, 0.7, 8 if mobile else 12, paint)
			cyl(xf, Vector3(0.0, 2.5, -4.2), 2, 1.28, 1.28, 0.3, 8 if mobile else 12, paint)
			cyl(xf, Vector3(0.0, 2.5, 4.2), 2, 1.28, 1.28, 0.3, 8 if mobile else 12, paint)
		ob(xf, Vector3(0.8, 0.16, 10.0), Vector3(0.0, 3.76, 0.0), STEEL_D)
		for z: float in [-3.5, 0.0, 3.5]:
			cyl(xf, Vector3(0.0, 3.9, z), 1, 0.34, 0.34, 0.2, 8, STEEL_D)
	else:
		ob(xf, Vector3(2.6, 0.2, 12.2), Vector3(0.0, 1.4, 0.0), WOOD_D)


## 电缆盘（修桥的那种大木盘）：轴沿 x，半径 r、宽 w
func reel(xf: Transform3D, at: Vector3, r: float, w: float) -> void:
	var n := 8 if mobile else 12
	cyl(xf, at + Vector3(-w * 0.5 + 0.08, 0.0, 0.0), 0, r, r, 0.16, n, WOOD, WOOD_D)
	cyl(xf, at + Vector3(w * 0.5 - 0.08, 0.0, 0.0), 0, r, r, 0.16, n, WOOD, WOOD_D)
	cyl(xf, at, 0, r * 0.62, r * 0.62, w - 0.3, n, DARK)
	cyl(xf, at, 0, r * 0.2, r * 0.2, w + 0.1, 6, STEEL_D)


## 军用卡车（帆布篷）
func _mtruck(xf: Transform3D, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else OLIVE
	ob(xf, Vector3(2.1, 0.34, 7.6), Vector3(0.0, 1.0, -0.6), DARK)
	ob(xf, Vector3(2.2, 0.9, 1.4), Vector3(0.0, 1.6, -4.0), body)
	ob(xf, Vector3(2.4, 1.6, 1.9), Vector3(0.0, 1.95, -2.4), body)
	ob(xf, Vector3(2.2, 0.6, 0.08), Vector3(0.0, 2.3, -3.37), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.44, 0.5, 1.0), Vector3(0.0, 2.3, -2.6), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.5, 0.9, 4.6), Vector3(0.0, 1.62, 1.0), CHAR_L if burnt else OLIVE_D)
	if bool(o.get("bare", false)) or burnt:
		# 篷布烧没了：只剩三道篷杆
		for z: float in [-1.0, 1.0, 3.0]:
			ob(xf, Vector3(2.4, 0.08, 0.08), Vector3(0.0, 3.15, z), STEEL_D)
			for sx: float in [-1.2, 1.2]:
				ob(xf, Vector3(0.08, 1.1, 0.08), Vector3(sx, 2.6, z), STEEL_D)
	else:
		fr(xf, Vector3(0.0, 2.07, 1.0), 2.5, 4.6, 1.8, 4.6, 1.13, CANVAS)
	ob(xf, Vector3(2.3, 0.3, 0.2), Vector3(0.0, 1.0, -4.7), DARK)
	if not burnt:
		for sx: float in [-0.8, 0.8]:
			ob(xf, Vector3(0.3, 0.3, 0.06), Vector3(sx, 1.6, -4.71), LAMP_ON)
	_wheels(xf, 1.05, [-3.6, 0.5, 2.0], 0.6, 0.4, burnt)


func _humvee(xf: Transform3D, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else (SAND if bool(o.get("sand", false)) else OLIVE)
	ob(xf, Vector3(2.2, 0.8, 4.7), Vector3(0.0, 1.0, 0.0), body)
	ob(xf, Vector3(2.1, 0.7, 2.3), Vector3(0.0, 1.75, 0.35), body)
	ob(xf, Vector3(1.9, 0.44, 0.06), Vector3(0.0, 1.8, -0.83), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.14, 0.4, 1.5), Vector3(0.0, 1.8, 0.2), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	fr(xf, Vector3(0.0, 1.4, 1.9), 2.1, 0.9, 2.1, 0.2, 0.7, body, NOC, Vector3(0.0, 0.0, -0.35))
	ob(xf, Vector3(2.24, 0.3, 0.2), Vector3(0.0, 0.8, -2.4), DARK)
	if burnt:
		ob(xf, Vector3(2.22, 0.4, 1.6), Vector3(0.0, 1.1, -1.4), RUST)
	_wheels(xf, 1.05, [-1.55, 1.55], 0.5, 0.36, burnt)


## 坦克；o.wreck = 被击毁（炮塔掀到一边、履带甩出来）
func _tank(xf: Transform3D, o: Dictionary) -> void:
	var wreck := bool(o.get("wreck", false))
	var body := (OLIVE_D if wreck else OLIVE)
	var n := 6 if mobile else 8
	for sx: float in [-1.5, 1.5]:
		if wreck and sx > 0.0:
			# 这一侧履带甩在地上
			ob(xf, Vector3(0.66, 0.12, 6.4), Vector3(sx + 1.3, 0.06, 1.5), DARK)
		else:
			ob(xf, Vector3(0.66, 0.9, 7.0), Vector3(sx, 0.5, 0.0), DARK)
		for z: float in [-2.6, -1.3, 0.0, 1.3, 2.6]:
			cyl(xf, Vector3(sx * 1.13, 0.45, z), 0, 0.42, 0.42, 0.2, n, STEEL_D)
	ob(xf, Vector3(3.2, 0.9, 6.6), Vector3(0.0, 1.2, 0.0), body)
	fr(xf, Vector3(0.0, 0.75, -3.3), 3.2, 0.1, 3.2, 1.3, 0.9, body, NOC, Vector3(0.0, 0.0, 0.65))
	ob(xf, Vector3(2.6, 0.3, 2.2), Vector3(0.0, 1.78, 2.0), OLIVE_D)
	if wreck:
		ob(xf, Vector3(3.22, 0.5, 2.6), Vector3(0.0, 1.3, -1.2), CHAR)
		ob(xf, Vector3(1.9, 0.1, 1.9), Vector3(0.0, 1.66, -0.2), CHAR)
	var tx := xf
	if wreck:
		tx = xf * Transform3D(Basis(Vector3.UP, 0.9) * Basis(Vector3.BACK, 0.42), Vector3(-2.3, 0.25, 1.2))
	else:
		tx = xf * Transform3D(Basis(Vector3.UP, float(o.get("aim", 0.0))), Vector3(0.0, 1.65, 0.2))
	fr(tx, Vector3(0.0, 0.0, 0.0), 2.7, 3.1, 2.2, 2.5, 0.85, CHAR_L if wreck else body)
	ob(tx, Vector3(0.9, 0.5, 0.5), Vector3(0.0, 0.45, -1.7), OLIVE_D)
	cyl(tx, Vector3(0.0, 0.45, -4.3), 2, 0.13, 0.15, 5.0, 6, OLIVE_D)
	cyl(tx, Vector3(0.0, 0.45, -6.6), 2, 0.2, 0.2, 0.5, 6, DARK)
	cyl(tx, Vector3(0.55, 0.95, 0.4), 1, 0.4, 0.4, 0.2, 8, OLIVE_D)


func _firetruck(xf: Transform3D, o: Dictionary) -> void:
	var burnt := bool(o.get("burnt", false))
	var body := CHAR if burnt else RED
	ob(xf, Vector3(2.3, 0.36, 9.0), Vector3(0.0, 0.9, 0.0), DARK)
	ob(xf, Vector3(2.5, 2.0, 2.5), Vector3(0.0, 2.05, -3.4), body)
	ob(xf, Vector3(2.3, 0.8, 0.08), Vector3(0.0, 2.45, -4.66), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.54, 0.7, 1.7), Vector3(0.0, 2.45, -3.5), Color(0.06, 0.06, 0.07) if burnt else GLASS)
	ob(xf, Vector3(2.5, 2.1, 6.3), Vector3(0.0, 2.1, 1.05), body)
	if not burnt:
		ob(xf, Vector3(2.52, 0.9, 5.6), Vector3(0.0, 1.75, 1.05), STEEL)
		ob(xf, Vector3(2.52, 0.2, 9.0), Vector3(0.0, 1.2, 0.0), WHITE)
		ob(xf, Vector3(1.5, 0.16, 0.3), Vector3(0.0, 3.14, -3.6), RED)
		for sx: float in [-0.85, 0.85]:
			ob(xf, Vector3(0.36, 0.3, 0.06), Vector3(sx, 1.5, -4.66), LAMP_ON)
	# 车顶的云梯
	var lx := xf * Transform3D(Basis(Vector3.RIGHT, float(o.get("ladder", 0.06))), Vector3(0.0, 3.25, 3.6))
	for sx: float in [-0.42, 0.42]:
		ob(lx, Vector3(0.1, 0.14, 7.6), Vector3(sx, 0.0, -3.8), STEEL)
	for k in 9:
		ob(lx, Vector3(0.84, 0.07, 0.07), Vector3(0.0, 0.0, -0.4 - float(k) * 0.85), STEEL)
	_wheels(xf, 1.05, [-3.2, 1.9, 3.1], 0.55, 0.4, burnt)


## 摆一辆车（画 + 碰撞 + 占位）。kind 见 DIMS；yaw 0 = 车头朝南。o 里可以给：
##   pose 0 正常 / 1、2 侧翻（倒向 −x / +x）/ 3 四轮朝天；burnt 烧毁；door 开着的车门（位 1 左 2 右）；paint 颜色；
##   lean 俯仰角（一头搭在别的东西上）、lift 整个抬高、roll 再侧倾一点；fire 着火冒烟（值 = 烟的大小）；free 不查占位
## 返回摆好的局部坐标系（还要往车上 / 车边加东西时用）；位置被占了返回单位阵且什么都不摆。
func veh(kind: String, s: float, u: float, yaw: float, o := {}) -> Transform3D:
	var dm: Array = DIMS[kind]
	var w := float(dm[0])
	var h := float(dm[1])
	var ln := float(dm[2])
	var rad := ln * 0.5 + 0.3
	if not bool(o.get("free", false)) and not clear_at(s, u, rad * 0.8, false):
		return Transform3D.IDENTITY
	_pb()
	var xf := frame(s, u, yaw, float(o.get("lift", 0.0)))
	match int(o.get("pose", 0)):
		1:
			xf = xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(h * 0.5, w * 0.5, 0.0))
		2:
			xf = xf * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-h * 0.5, w * 0.5, 0.0))
		3:
			xf = xf * Transform3D(Basis(Vector3.BACK, PI), Vector3(0.0, h, 0.0))
	if o.has("lean") or o.has("roll"):
		xf = xf * Transform3D(Basis(Vector3.RIGHT, float(o.get("lean", 0.0))) * Basis(Vector3.BACK, float(o.get("roll", 0.0))), Vector3.ZERO)
	var paint: Color = o.get("paint", PAINTS[rng.randi() % PAINTS.size()])
	match kind:
		"sedan", "taxi", "police":
			_sedan(xf, YELLOW if kind == "taxi" else (DARK if kind == "police" else paint), o, kind)
		"suv", "pickup":
			_suv(xf, paint, o, kind)
		"ambulance":
			_ambulance(xf, o)
		"boxtruck":
			_boxtruck(xf, paint, o)
		"bus":
			_bus(xf, o)
		"semi":
			_semi(xf, paint, o)
		"trailer", "tanker", "flatbed":
			_trailer(xf, paint, o, kind)
		"mtruck":
			_mtruck(xf, o)
		"humvee":
			_humvee(xf, o)
		"tank":
			_tank(xf, o)
		"firetruck":
			_firetruck(xf, o)
	if kind == "tank" and bool(o.get("wreck", false)):
		solid(xf, Vector3(w, 1.7, ln), Vector3(0.0, 0.85, 0.0))
	else:
		solid(xf, Vector3(w, h, ln), Vector3(0.0, h * 0.5, 0.0))
	_pe(0 if bool(o.get("burnt", false)) else 1, CHAR_L if bool(o.get("burnt", false)) else paint)
	take(s, u, rad * 0.8)
	if bool(o.get("burnt", false)) and _wheels_n < (5 if mobile else 10) and mrng.randf() < 0.3:
		_wheels_n += 1
		var wq := Vector2(s, u) + along(yaw + (1.2 if mrng.randf() < 0.5 else -1.2)) * (w * 0.5 + mrng.randf_range(1.0, 2.2))
		wheel(wq.x, wq.y)
		big(s)
	if o.has("fire"):
		var top := xf * Vector3(0.0, h * 0.8, -ln * 0.2)
		burn(top, float(o["fire"]))
		scorch(s, u, ln * 0.5 + 1.6)
	return xf


# ---------- 路障 / 工事 ----------

## 混凝土隔离墩（一节 3 米，1.3 米高的梯形墩）：从 (s, u) 起沿 yaw 方向排 n 节；gaps = 哪几节不放（留口子）
func jersey(s: float, u: float, yaw: float, n: int, gaps: Array = []) -> void:
	var x0 := frame(s, u, yaw)
	for k in n:
		if gaps.has(k):
			continue
		var at := Vector3(0.0, 0.0, -1.5 - 3.0 * float(k))
		var w := x0 * at
		_pb()
		big(s)
		var xf := Transform3D(x0.basis * Basis(Vector3.UP, rng.randf_range(-0.04, 0.04)), w)
		fr(xf, Vector3.ZERO, 0.74, 2.92, 0.30, 2.92, WALL_H, CONC, CONC.lightened(0.12))
		ob(xf, Vector3(0.80, 0.22, 2.94), Vector3(0.0, 0.11, 0.0), CONC_D)
		if k % 3 == 1:
			ob(xf, Vector3(0.36, 0.2, 0.9), Vector3(0.0, 1.0, 0.0), ORANGE)
		solid(xf, Vector3(0.74, WALL_H, 2.92), Vector3(0.0, WALL_H * 0.5, 0.0))
		_pe(0, CONC)
	# 占位：按整排登记成几个圆
	for k in n:
		if not gaps.has(k):
			var q := Vector2(s, u) + along(yaw) * (1.5 + 3.0 * float(k))
			take(q.x, q.y, 1.6)


## 沙袋墙：从 (s, u) 起沿 yaw 排 ln 米，四层（1.3 米）
func sandbags(s: float, u: float, yaw: float, ln: float) -> void:
	_pb()
	var x0 := frame(s, u, yaw)
	var n := maxi(int(ln / 0.9), 1)
	var bl := ln / float(n)
	for row in 4:
		for k in (n if row % 2 == 0 else n - 1):
			var z := -(float(k) + 0.5 + (0.5 if row % 2 == 1 else 0.0)) * bl
			var c := SAND if (k + row) % 2 == 0 else SAND_D
			ob(x0, Vector3(0.62 - 0.04 * float(row), 0.31, bl - 0.06), Vector3(rng.randf_range(-0.03, 0.03), 0.165 + 0.325 * float(row), z), c)
	solid(x0, Vector3(0.66, WALL_H, ln), Vector3(0.0, WALL_H * 0.5, -ln * 0.5))
	_pe(0, SAND)
	var k2 := 0.8
	while k2 < ln:
		var q := Vector2(s, u) + along(yaw) * k2
		take(q.x, q.y, 0.9)
		k2 += 1.6


## 沙袋掩体（马蹄形，开口朝 yaw 的反方向），里面宽 w
func nest(s: float, u: float, yaw: float, w := 4.0) -> void:
	var x0 := frame(s, u, yaw)
	# 三面：前墙横着、两翼顺着
	var fa := x0 * Vector3(-w * 0.5, 0.0, -1.6)
	var a2 := _su(fa)
	sandbags(a2.x, a2.y, yaw - PI * 0.5, w)
	for sx: float in [-1.0, 1.0]:
		var wa := _su(x0 * Vector3(sx * w * 0.5, 0.0, 1.4))
		sandbags(wa.x, wa.y, yaw, 2.8)


## 世界坐标 → 桥面坐标 (s, u)（近似：找中线上最近的点）
func _su(p: Vector3) -> Vector2:
	var s := float(bridge.s_of(Vector2(p.x, p.z)))
	# s_of 只到折线顶点，再在前后各 8 米里细找
	var best := s
	var bd := INF
	var t := s - 8.0
	while t <= s + 8.0:
		var c: Vector3 = (bridge.at_s(t) as Array)[0]
		var dd := Vector2(c.x - p.x, c.z - p.z).length_squared()
		if dd < bd:
			bd = dd
			best = t
		t += 0.5
	var q: Array = bridge.at_s(best)
	var c2: Vector3 = q[0]
	var d: Vector2 = q[1]
	return Vector2(best, Vector2(p.x - c2.x, p.z - c2.z).dot(Vector2(-d.y, d.x)))


## 拒马（三根锈钢交叉）
func hedgehog(s: float, u: float) -> void:
	if not clear_at(s, u, 0.9, false):
		return
	_pb()
	var xf := frame(s, u, rng.randf() * TAU)
	var c := xf * Vector3(0.0, 0.72, 0.0)
	for e: Vector3 in [Vector3(1.0, 0.75, 0.2), Vector3(-0.3, 0.75, 1.0), Vector3(-0.7, 0.75, -0.9)]:
		var dv := (xf.basis * e).normalized() * 0.98
		bar(c - dv, c + dv, 0.17, RUST if (e.x > 0.0) else STEEL_D)
	solid(xf, Vector3(1.2, 1.4, 1.2), Vector3(0.0, 0.7, 0.0))
	_pe(0, RUST)
	take(s, u, 0.9)


## 锥桶（不挡路）
func cone(s: float, u: float, fallen := false) -> void:
	var xf := frame(s, u, rng.randf() * TAU)
	small(s)
	if fallen:
		xf = xf * Transform3D(Basis(Vector3.RIGHT, 1.45), Vector3(0.0, 0.16, 0.0))
	if has_model("cone"):
		model("cone", xf * Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3.ZERO), Color.WHITE, true)
		return
	ob(xf, Vector3(0.42, 0.05, 0.42), Vector3(0.0, 0.025, 0.0), DARK)
	fr(xf, Vector3(0.0, 0.05, 0.0), 0.32, 0.32, 0.08, 0.08, 0.66, ORANGE)
	fr(xf, Vector3(0.0, 0.30, 0.0), 0.24, 0.24, 0.18, 0.18, 0.14, WHITE)


## 木箱 / 军绿弹药箱（1.3 米见方，能挡；stack = 上面再摞一个）
func crate(s: float, u: float, yaw := 0.0, army := false, stack := false) -> void:
	if not clear_at(s, u, 1.0, false):
		return
	_pb()
	var xf := frame(s, u, yaw)
	for lv in (2 if stack else 1):
		var y := 0.65 + 1.3 * float(lv)
		var c := (OLIVE if army else WOOD)
		var x2 := xf * Transform3D(Basis(Vector3.UP, 0.25 * float(lv)), Vector3.ZERO)
		if has_model("crate"):
			# 军用的 = 带警示条的板条箱（压一点军绿），民用的 = 包铁角的木箱
			model_fit("hazard" if army else "crate", x2, Vector3(1.3, 1.3, 1.3), Vector3(0.0, 1.3 * float(lv), 0.0), Color(0.80, 0.88, 0.68, 0.85) if army else Color.WHITE)
			continue
		ob(x2, Vector3(1.3, 1.3, 1.3), Vector3(0.0, y, 0.0), c, c.lightened(0.1))
		var e := (OLIVE_D if army else WOOD_D)
		for sx: float in [-0.6, 0.6]:
			ob(x2, Vector3(0.14, 1.34, 1.34), Vector3(sx, y, 0.0), e)
			ob(x2, Vector3(1.34, 1.34, 0.14), Vector3(0.0, y, sx), e)
	solid(xf, Vector3(1.34, 2.6 if stack else 1.3, 1.34), Vector3(0.0, 1.3 if stack else 0.65, 0.0))
	_pe(0, OLIVE if army else WOOD)
	take(s, u, 1.0)


## 行李 / 小箱子（逃难时扔下的，不挡路）
func luggage(s: float, u: float, n := 3) -> void:
	small(s)
	var cols := [RED, BLUE, Color(0.30, 0.30, 0.34), YELLOW, GREEN, Color(0.62, 0.40, 0.66)]
	for _k in n:
		var q := s + rng.randf_range(-1.1, 1.1)
		var qu := u + rng.randf_range(-1.1, 1.1)
		if in_hole(q, qu, 0.5):
			continue
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pt(q, qu))
		var lay := rng.randf() < 0.5
		var sz := Vector3(0.5, 0.22, 0.34) if lay else Vector3(0.26, 0.38, 0.4)
		var c: Color = cols[rng.randi() % cols.size()]
		ob(xf, sz, Vector3(0.0, sz.y * 0.5, 0.0), c, c.lightened(0.15))


## 岗亭 / 收费亭（站在一条安全岛上）
func booth(s: float, u: float, wrecked := false) -> void:
	var xf := frame(s, u, 0.0)
	ob(xf, Vector3(1.9, 0.28, 8.0), Vector3(0.0, 0.14, 0.0), CONC, CONC.lightened(0.1))
	fr(xf, Vector3(0.0, 0.28, -4.4), 1.9, 0.9, 0.9, 0.2, 0.9, YELLOW)
	_pb()
	if wrecked:
		ob(xf, Vector3(1.5, 0.9, 2.8), Vector3(0.0, 0.73, 0.0), WHITE)
		ob(xf, Vector3(0.12, 1.2, 0.12), Vector3(-0.66, 1.7, 1.3), STEEL_D)
		ob(xf, Vector3(0.12, 0.7, 0.12), Vector3(0.66, 1.5, -1.3), STEEL_D)
		solid(xf, Vector3(1.5, 1.3, 2.8), Vector3(0.0, 0.93, 0.0))
	else:
		ob(xf, Vector3(1.5, 1.0, 2.8), Vector3(0.0, 0.78, 0.0), WHITE)
		ob(xf, Vector3(1.44, 1.0, 2.74), Vector3(0.0, 1.78, 0.0), GLASS)
		for sx: float in [-0.69, 0.69]:
			for sz: float in [-1.34, 1.34]:
				ob(xf, Vector3(0.12, 1.0, 0.12), Vector3(sx, 1.78, sz), WHITE)
		ob(xf, Vector3(1.8, 0.2, 3.1), Vector3(0.0, 2.38, 0.0), ORANGE, ORANGE_D)
		solid(xf, Vector3(1.5, 2.2, 2.8), Vector3(0.0, 1.38, 0.0))
	_pe(0, WHITE)
	solid(xf, Vector3(1.9, 0.28, 8.0), Vector3(0.0, 0.14, 0.0), 0.28)
	take(s, u, 2.2)
	take(s - 3.0, u, 1.2)
	take(s + 3.0, u, 1.2)


## 军用帐篷
func tent(s: float, u: float, yaw: float) -> void:
	if not clear_at(s, u, 3.0, false):
		return
	_pb()
	var xf := frame(s, u, yaw)
	if has_model("tent"):
		model_fit("tent", xf, Vector3(4.6, 3.1, 6.2), Vector3.ZERO, Color(0.74, 0.82, 0.58, 0.55))
	else:
		ob(xf, Vector3(4.2, 1.5, 6.0), Vector3(0.0, 0.75, 0.0), OLIVE)
		fr(xf, Vector3(0.0, 1.5, 0.0), 4.5, 6.2, 0.3, 6.2, 1.4, CANVAS)
		ob(xf, Vector3(1.3, 1.3, 0.06), Vector3(0.0, 0.65, -3.02), DARK)
	solid(xf, Vector3(4.2, 2.3, 6.0), Vector3(0.0, 1.15, 0.0))
	_pe(0, OLIVE)
	take(s, u, 3.2)


## 集装箱：ln = 12.2（40 尺）或 6.1（20 尺）；lvl = 第几层（0 = 落地）；o.lean / o.roll = 歪着搭在别的上
func container(s: float, u: float, yaw: float, ln := 12.2, lvl := 0, paint := NOC, o := {}) -> Transform3D:
	var c: Color = paint if paint.r >= 0.0 else (BOX_PAINTS[rng.randi() % BOX_PAINTS.size()] as Color)
	_pb()
	var xf := frame(s, u, yaw, 2.6 * float(lvl) + float(o.get("lift", 0.0)))
	if o.has("lean") or o.has("roll"):
		xf = xf * Transform3D(Basis(Vector3.RIGHT, float(o.get("lean", 0.0))) * Basis(Vector3.BACK, float(o.get("roll", 0.0))), Vector3.ZERO)
	var w := 2.44
	var h := 2.59
	ob(xf, Vector3(w, h, ln), Vector3(0.0, h * 0.5, 0.0), c, c.lightened(0.12))
	var dk := c.darkened(0.22)
	var nr := int(ln / (2.4 if mobile else 1.2))
	for k in nr:
		var z := -ln * 0.5 + (float(k) + 0.5) * ln / float(nr)
		for sx: float in [-1.0, 1.0]:
			ob(xf, Vector3(0.06, h - 0.4, 0.3), Vector3(sx * (w * 0.5 + 0.02), h * 0.5, z), dk)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ob(xf, Vector3(0.18, h + 0.04, 0.18), Vector3(sx * (w * 0.5 - 0.06), h * 0.5, sz * (ln * 0.5 - 0.06)), dk)
	for sx: float in [-0.7, -0.25, 0.25, 0.7]:
		ob(xf, Vector3(0.07, h - 0.3, 0.06), Vector3(sx, h * 0.5, ln * 0.5 + 0.02), STEEL_D)
	solid(xf, Vector3(w, h, ln), Vector3(0.0, h * 0.5, 0.0))
	_pe(2, c)
	if lvl == 0:
		var k2 := -ln * 0.5 + 1.2
		while k2 < ln * 0.5:
			var q := Vector2(s, u) + along(yaw) * k2
			take(q.x, q.y, 1.5)
			k2 += 2.4
	return xf


# ---------- 石柱 / 碎块 / 翘板 ----------

## 石柱（斗法时从桥面底下顶上来的）：带凹槽的石鼓一节节摞起来，r = 底半径、h = 总高；broken = 顶上是碎石断口，不然顶一只柱头。
## （没有模型资源时退回八角石鼓。）柱脚一圈被顶翘的桥面板 + 裂纹 + 几堆碎石。碰撞 = 柱身的方盒子。返回柱顶的世界坐标
func pillar(s: float, u: float, r: float, h: float, broken := true, lean := 0.0, lean_dir := 0.0) -> Vector3:
	_pb()
	var xf := frame(s, u, rng.randf() * TAU, -0.4)
	if lean != 0.0:
		xf = Transform3D(Basis(Vector3(cos(lean_dir), 0.0, sin(lean_dir)), lean) * xf.basis, xf.origin)
	var n := 6 if mobile else 8
	var um := has_model("column")
	var y := 0.0
	var k := 0
	var rr := r
	var top := xf.origin
	while y < h + 0.4:
		var dh := minf(rng.randf_range(1.7, 2.5), h + 0.4 - y)
		if dh < 0.5:
			break
		var r1 := rr * rng.randf_range(0.93, 0.98)
		var c := STONE if k % 2 == 0 else STONE.darkened(0.07)
		var sx := xf * Transform3D(Basis(Vector3.UP, rng.randf() * 0.8), Vector3(rng.randf_range(-0.06, 0.06), y, rng.randf_range(-0.06, 0.06)))
		if um:
			model_fit("column", sx, Vector3(rr + r1, dh, rr + r1), Vector3.ZERO, PILLAR if k % 2 == 0 else PILLAR_D)
		else:
			cyl(sx, Vector3(0.0, dh * 0.5, 0.0), 1, rr, r1, dh, n, c, STONE.lightened(0.1))
			cyl(sx, Vector3(0.0, dh - 0.09, 0.0), 1, r1 * 1.07, r1 * 1.07, 0.18, n, STONE_D)
		y += dh
		rr = r1
		k += 1
		top = sx * Vector3(0.0, dh, 0.0)
	var cap_h := 0.0
	if broken:
		# 断口：一块歪的楔子（有模型时 = 一堆碎石）
		var wx := xf * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(0.0, y, 0.0))
		if um:
			model_fit("rocks", wx, Vector3(rr * 1.9, rr * 1.0, rr * 1.9), Vector3(0.0, -0.12, 0.0), PILLAR_D)
		else:
			fr(wx, Vector3.ZERO, rr * 1.5, rr * 1.5, rr * 0.9, rr * 0.5, rr * 0.9, STONE.darkened(0.04), STONE.lightened(0.08), Vector3(rr * 0.25, 0.0, rr * 0.3))
	elif um:
		cap_h = rr * 1.15
		model_fit("capital", xf, Vector3(rr * 2.7, cap_h, rr * 2.7), Vector3(0.0, y, 0.0), PILLAR)
		top = xf * Vector3(0.0, y + cap_h, 0.0)
	# 柱脚：一圈翘起来的桥面板
	var x0 := frame(s, u, 0.0)
	var m := 7
	for j in m:
		var an := TAU * float(j) / float(m) + rng.randf_range(-0.2, 0.2)
		var sl := rng.randf_range(1.2, 2.0)
		var px := x0 * Transform3D(Basis(Vector3.UP, an) * Basis(Vector3.RIGHT, -rng.randf_range(0.45, 0.8)), Vector3(sin(an) * (r + 0.25), 0.0, cos(an) * (r + 0.25)))
		ob(px, Vector3(rng.randf_range(1.0, 1.7), 0.3, sl), Vector3(0.0, 0.0, sl * 0.5), CONC_D, ROAD)
	if um:
		for _j in 3:
			var ra := mrng.randf() * TAU
			var rk := mrng.randf_range(0.9, 1.6)
			model("rocks", x0 * Transform3D(Basis(Vector3.UP, mrng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rk), Vector3(sin(ra) * (r + 1.3), -0.05, cos(ra) * (r + 1.3))), PILLAR_D)
	var pz := _pz()
	cracks(s, u, r + 4.5, 7)
	_pr(pz)
	var bx := frame(s, u, 0.0)
	solid(bx, Vector3(r * 1.75, h + cap_h, r * 1.75), Vector3(0.0, (h + cap_h) * 0.5, 0.0))
	_pe(2, STONE)
	take(s, u, r + 0.9)
	return top


## 倒下的石柱：从 (s, u) 起沿 yaw 躺着 n 节石鼓（半径 r），一节节错开，最远那头滚着柱头；每节一个碰撞盒
func pillar_fallen(s: float, u: float, yaw: float, r: float, n: int) -> void:
	var x0 := frame(s, u, yaw)
	var sides := 6 if mobile else 8
	var z := 0.0
	for k in n:
		var ln := rng.randf_range(1.9, 2.7)
		var gap := rng.randf_range(0.15, 0.9) if k > 0 else 0.0
		z -= gap + ln * 0.5
		var off := rng.randf_range(-0.35, 0.35) * float(k)
		_pb()
		var px := x0 * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)), Vector3(off, 0.0, z))
		var r1 := r * (1.0 - 0.03 * float(k))
		if has_model("column"):
			# 模型的柱子是立着的（y 朝上）：绕 x 转 90° 放倒，y → z
			model_fit("column", px * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, r1 * 0.92, -ln * 0.5)), Vector3(r1 * 2.0, ln, r1 * 2.0), Vector3.ZERO, PILLAR if k % 2 == 0 else PILLAR_D)
		else:
			cyl(px, Vector3(0.0, r1 * 0.92, 0.0), 2, r1, r1 * 0.97, ln, sides, STONE if k % 2 == 0 else STONE.darkened(0.07), STONE.lightened(0.1))
			cyl(px, Vector3(0.0, r1 * 0.92, ln * 0.5 - 0.1), 2, r1 * 1.06, r1 * 1.06, 0.18, sides, STONE_D)
		solid(px, Vector3(r1 * 1.8, r1 * 1.85, ln), Vector3(0.0, r1 * 0.92, 0.0))
		_pe(2, STONE)
		var w := px.origin
		var q := _su(w)
		take(q.x, q.y, maxf(r1, ln * 0.5) + 0.3)
		z -= ln * 0.5
	if has_model("capital"):
		# 柱头：滚到最远那头，歪着
		var cw := r * 2.5
		var ch := r * 1.15
		var cq := _su(x0 * Vector3(0.0, 0.0, z - 0.9 - ch * 0.5))
		if clear_at(cq.x, cq.y, cw * 0.5, false):
			_pb()
			var cx := x0 * Transform3D(Basis(Vector3.UP, 0.35), Vector3(r * 0.5, 0.0, z - 0.9))
			model_fit("capital", cx * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, cw * 0.46, 0.0)), Vector3(cw, ch, cw), Vector3.ZERO, PILLAR)
			solid(cx, Vector3(cw * 0.9, cw * 0.9, ch), Vector3(0.0, cw * 0.45, -ch * 0.5))
			_pe(2, STONE)
			take(cq.x, cq.y, cw * 0.55)
	var rq := Vector2(s, u) + along(yaw) * 3.0
	rubble(rq.x, rq.y, 2.6, 8, STONE)


## 一大块歪着的东西（掉下来的钢梁 / 混凝土块）：xf 里中心 at、三边 size；顶面沿局部 x 的坡度按 xf 的侧倾算进碰撞
func chunk(xf: Transform3D, size: Vector3, at: Vector3, c: Color, tc := NOC) -> void:
	ob(xf, size, at, c, tc)
	solid(xf, size, at)


## 翘起来的桥面板（能走上去的坡）：低的一头在 (s, u)，沿 yaw 方向长 ln、宽 w、高的一头翘起 rise
func slab(s: float, u: float, yaw: float, ln: float, w: float, rise: float) -> void:
	var x0 := frame(s, u, yaw)
	var an := asin(clampf(rise / ln, 0.0, 0.9))
	var px := x0 * Transform3D(Basis(Vector3.RIGHT, an), Vector3.ZERO)
	ob(px, Vector3(w, 0.42, ln), Vector3(0.0, -0.21, -ln * 0.5), CONC_D, ROAD)
	# 板上残留的一段车道线
	ob(px, Vector3(0.3, 0.03, ln * 0.4), Vector3(w * 0.22, 0.015, -ln * 0.45), WHITE)
	# 高的那头的断口：露出来的钢筋
	for k in 4:
		var bx := (float(k) - 1.5) * w * 0.22
		var a := px * Vector3(bx, -0.2, -ln)
		bar(a, a + px.basis * Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.5, 0.1), -rng.randf_range(0.5, 1.1)), 0.07, DARK)
	var p0 := x0 * Vector3(0.0, 0.0, 0.0)
	var p1 := px * Vector3(0.0, 0.0, -ln)
	solid_ramp(p0, p1, w, 0.5, 2)
	var q := 0.5
	while q < ln:
		var tq := Vector2(s, u) + along(yaw) * q
		take(tq.x, tq.y, w * 0.5)
		q += w * 0.8


## 碎渣（不挡路）：(s, u) 周围 r 米撒 n 块小碎块
func rubble(s: float, u: float, r: float, n: int, c := CONC_D) -> void:
	small(s)
	# 混凝土 / 石头的碎渣：三成换成碎石模型（钢的、橙的碎片不换）
	var rocky := has_model("rocks") and (c.is_equal_approx(CONC_D) or c.is_equal_approx(STONE))
	for _k in n:
		var a := rng.randf() * TAU
		var d := r * sqrt(rng.randf())
		var q := s + cos(a) * d
		var qu := u + sin(a) * d
		if in_hole(q, qu, 0.3) or absf(qu) > hw - 0.6:
			continue
		var sz := Vector3(rng.randf_range(0.2, 0.7), rng.randf_range(0.12, 0.34), rng.randf_range(0.2, 0.6))
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), pt(q, qu, sz.y * 0.4))
		var cc := c if rng.randf() < 0.65 else ROAD.lightened(0.1)
		var dk := rng.randf() * 0.15
		if rocky and mrng.randf() < 0.3:
			var rk := maxf(sz.x, sz.z) * mrng.randf_range(1.3, 2.0)
			var g := 0.72 + cc.v * 0.3
			model("rocks", Transform3D(Basis(Vector3.UP, mrng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rk), pt(q, qu, -0.03)), Color(g, g * 0.98, g * 0.95, 1.0), true)
			continue
		ob(xf, sz, Vector3.ZERO, cc.darkened(dk), cc.lightened(0.08))


# ---------- 贴地的痕迹（不挡路，小件） ----------

## 一片贴地的多边形（按桥面坐标给点），落在洞上的三角形不要
func _patch(pts: Array, dy: float, c: Color) -> void:
	if _recording:
		_record(_patch.bind(pts, dy, c))
		return
	var cs := Vector2.ZERO
	for p: Vector2 in pts:
		cs += p
	cs /= float(pts.size())
	if in_hole(cs.x, cs.y, 0.0):
		return
	var c3 := pt(cs.x, minf(absf(cs.y), rw - 0.05) * signf(cs.y), dy)
	for k in pts.size():
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[(k + 1) % pts.size()]
		if in_hole(a.x, a.y, 0.05) or in_hole(b.x, b.y, 0.05):
			continue
		var au := clampf(a.y, -rw + 0.05, rw - 0.05)
		var bu := clampf(b.y, -rw + 0.05, rw - 0.05)
		_g.tri(c3, pt(a.x, au, dy), pt(b.x, bu, dy), Vector3.UP, c)


## 焦痕：一圈浅的套一圈深的，边缘参差
func scorch(s: float, u: float, r: float) -> void:
	small(s)
	for ring in 2:
		var pts: Array = []
		var n := 11
		var rr := r * (1.0 if ring == 0 else 0.62)
		for k in n:
			var an := TAU * float(k) / float(n)
			var d := rr * rng.randf_range(0.72, 1.12)
			pts.append(Vector2(s + cos(an) * d, u + sin(an) * d))
		_patch(pts, 0.05 + 0.012 * float(ring), SCORCH_L if ring == 0 else SCORCH)


# 焦痕、裂纹和刹车印在同一层，保持原来的面序，避免深度相等时变色。
func _mark(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
	if _recording:
		_record(_mark.bind(a, b, c, d, n, color))
		return
	_g.quad(a, b, c, d, n, color)


## 裂纹：从 (s, u) 往外放射 n 道折线
func cracks(s: float, u: float, r: float, n: int) -> void:
	small(s)
	for k in n:
		var an := TAU * float(k) / float(n) + rng.randf_range(-0.3, 0.3)
		var p := Vector2(s, u) + Vector2(cos(an), sin(an)) * rng.randf_range(0.8, 1.6)
		var seg := 3
		var w := 0.16
		for j in seg:
			an += rng.randf_range(-0.5, 0.5)
			var q := p + Vector2(cos(an), sin(an)) * (r / float(seg)) * rng.randf_range(0.7, 1.1)
			var nn := Vector2(-sin(an), cos(an)) * w
			var w2 := w * 0.55
			var n2 := Vector2(-sin(an), cos(an)) * w2
			if absf(q.y) < rw - 0.3 and absf(p.y) < rw - 0.3 and not in_hole(p.x, p.y, 0.1) and not in_hole(q.x, q.y, 0.1):
				_mark(pt(p.x, p.y - nn.y, 0.075) - _sdir(p.x) * nn.x, pt(p.x, p.y + nn.y, 0.075) + _sdir(p.x) * nn.x,
						pt(q.x, q.y + n2.y, 0.075) + _sdir(q.x) * n2.x, pt(q.x, q.y - n2.y, 0.075) - _sdir(q.x) * n2.x, Vector3.UP, SCORCH)
			p = q
			w = w2


## s 处沿桥方向的单位向量（世界坐标，水平）
func _sdir(s: float) -> Vector3:
	var d: Vector2 = (bridge.at_s(s) as Array)[1]
	return Vector3(d.x, 0.0, d.y)


## 刹车印：从 (s, u) 起沿 yaw 拖 ln 米的两道黑印，bend = 拐了多少
func skid(s: float, u: float, yaw: float, ln: float, bend := 0.0) -> void:
	small(s)
	var n := 5
	for sd: float in [-0.75, 0.75]:
		var an := -yaw
		var p := Vector2(s, u) + Vector2(sin(yaw), cos(yaw)) * sd
		for _k in n:
			var q := p + Vector2(cos(an), sin(an)) * (ln / float(n))
			var nn := Vector2(-sin(an), cos(an)) * 0.14
			if absf(q.y) < rw - 0.3 and absf(p.y) < rw - 0.3 and not in_hole(p.x, p.y, 0.1) and not in_hole(q.x, q.y, 0.1):
				_mark(pt(p.x, p.y - nn.y, 0.06) - _sdir(p.x) * nn.x, pt(p.x, p.y + nn.y, 0.06) + _sdir(p.x) * nn.x,
						pt(q.x, q.y + nn.y, 0.06) + _sdir(q.x) * nn.x, pt(q.x, q.y - nn.y, 0.06) - _sdir(q.x) * nn.x, Vector3.UP, SCORCH)
			p = q
			an += bend / float(n)


# ---------- 路灯 / 门架 ----------

## 金门大桥的装饰艺术风路灯：side = 哪一侧（±1），state 0 立着 / 1 歪了 / 2 倒在路上 / 3 只剩灯座
func lamp(s: float, side: float, state: int) -> void:
	var u := side * (rw + 0.9)
	if in_hole(s, u, 0.8):
		return
	var xf := frame(s, u, 0.0)
	ob(xf, Vector3(0.7, 0.9, 0.7), Vector3(0.0, 0.45, 0.0), ORANGE_D)
	if state == 3:
		ob(xf, Vector3(0.26, 0.5, 0.26), Vector3(0.04, 1.1, 0.0), ORANGE)
		return
	var px := xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0))
	if state == 1:
		px = xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, side * rng.randf_range(0.22, 0.4)), Vector3(0.0, 0.5, 0.0))
	elif state == 2:
		px = xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.BACK, side * 1.655), Vector3(0.0, 0.5, 0.0))
	ob(px, Vector3(0.26, 8.4, 0.26), Vector3(0.0, 4.2, 0.0), ORANGE)
	ob(px, Vector3(0.44, 0.3, 0.44), Vector3(0.0, 0.6, 0.0), ORANGE_D)
	ob(px, Vector3(0.40, 0.24, 0.40), Vector3(0.0, 6.4, 0.0), ORANGE_D)
	ob(px, Vector3(2.5, 0.16, 0.18), Vector3(-side * 1.2, 8.3, 0.0), ORANGE)
	ob(px, Vector3(0.14, 1.1, 0.14), Vector3(-side * 0.5, 7.8, 0.0), ORANGE)
	ob(px, Vector3(0.95, 0.34, 0.46), Vector3(-side * 2.3, 8.12, 0.0), ORANGE_D)
	ob(px, Vector3(0.74, 0.1, 0.34), Vector3(-side * 2.3, 7.92, 0.0), LAMP_ON if state == 0 else DARK)


## 龙门架路牌（横跨整条路）：fallen = 一头的立柱断了，横梁斜着砸在路上（能当坡走上去）
func gantry(s: float, fallen := false) -> void:
	var x0 := frame(s, 0.0, 0.0)
	var px := rw + 1.2
	var top := 7.6
	var green := Color(0.16, 0.48, 0.34)
	# 立柱
	for sd: float in [-1.0, 1.0]:
		var hh := top if not (fallen and sd > 0.0) else 1.6
		var cx := frame(s, sd * px, 0.0)
		ob(cx, Vector3(0.6, hh, 0.6), Vector3(0.0, hh * 0.5, 0.0), STEEL)
		ob(cx, Vector3(1.0, 0.5, 1.0), Vector3(0.0, 0.25, 0.0), CONC)
		solid(cx, Vector3(0.6, hh, 0.6), Vector3(0.0, hh * 0.5, 0.0))
	big(s)
	# 横梁：两点之间的桁架（上下弦 + 斜杆）+ 三块绿牌
	var a := x0 * Vector3(-px, top - 0.5, 0.0)
	var b := x0 * Vector3(px, top - 0.5, 0.0)
	if fallen:
		a = x0 * Vector3(-px, top - 0.5, 0.0)
		b = x0 * Vector3(px - 5.0, 0.55, -7.0)
	var d := b - a
	var ln := d.length()
	var f := d / ln
	var upv := (Vector3.UP - f * f.y).normalized()
	bar(a + upv * 0.55, b + upv * 0.55, 0.22, STEEL)
	bar(a - upv * 0.55, b - upv * 0.55, 0.22, STEEL)
	var nseg := 10
	for k in nseg:
		var p0 := a.lerp(b, float(k) / float(nseg))
		var p1 := a.lerp(b, float(k + 1) / float(nseg))
		bar(p0 + upv * (0.55 if k % 2 == 0 else -0.55), p1 + upv * (-0.55 if k % 2 == 0 else 0.55), 0.12, STEEL_D)
	var sidev := f.cross(upv).normalized()
	for k in 3:
		var fc := 0.2 + 0.3 * float(k)
		var c := a.lerp(b, fc) + sidev * 0.25
		var bx := Transform3D(Basis(f, upv, f.cross(upv)), c)
		# 两面都是绿牌（双向行车，两头来的人都看得到字），中间夹一块大一圈的白板当白边
		ob(bx, Vector3(6.4, 2.8, 0.06), Vector3.ZERO, WHITE)
		for fz: float in [-1.0, 1.0]:
			ob(bx, Vector3(6.2, 2.6, 0.06), Vector3(0.0, 0.0, fz * 0.05), green)
			for row in 2:
				ob(bx, Vector3(4.0 - 1.2 * float(row), 0.26, 0.05), Vector3(-0.4 * fz, 0.5 - 0.9 * float(row), fz * 0.09), WHITE)
			ob(bx, Vector3(0.7, 0.7, 0.05), Vector3(2.3 * fz, -0.5, fz * 0.09), WHITE)
	if fallen:
		solid_ramp(b + Vector3(0.0, 1.3, 0.0), a + Vector3(0.0, 1.3, 0.0), 1.6, 2.6, 5)
		var q := 0.0
		while q <= 1.0:
			var w := _su(a.lerp(b, q))
			take(w.x, w.y, 1.4)
			q += 0.12


# ---------- 烟 / 火 ----------

## 这里冒烟（size = 大小，1 = 一辆小车烧着的烟柱）；fire = 底下带火苗
func burn(pos: Vector3, size: float, fire := true) -> void:
	burns.append([pos, size, 0])
	if fire:
		burns.append([pos, size, 1])


# ---------- 出网格 ----------

# 道具遮罩可能随进图首包到达，所以先交出两份最终材质，网格随后复用。
func _prepare_materials() -> void:
	var mat := CityCel.flat(Color.WHITE, {"vcol": true})
	mat.shader = DkBreak.cel_shader(CityCel)
	brk_mats.append(mat)
	if not _uses.is_empty() or not _mbig.is_empty() or not _msmall.is_empty():
		brk_mats.append(SfModels.material())


func emit_all() -> void:
	_prepare_materials()
	for tier in 2:
		var dict: Dictionary = _big if tier == 0 else _small
		for k: int in dict:
			_emit_geo(dict, tier, k)
	for tier in 2:
		var md: Dictionary = _mbig if tier == 0 else _msmall
		for k: int in md:
			_emit_model(md, tier, k)
	tris += mtris
	_mbig.clear()
	_msmall.clear()
	_mpid.clear()
	SfModels.release()


func _emit_geo(dict: Dictionary, tier: int, k: int, staged := false) -> void:
	var g: Object = dict[k]
	if g.count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d" % ["Big" if tier == 0 else "Small", k]
	# UV2.y 为精确道具号，保留浮点属性，平涂省去不采样的 UV。
	mi.mesh = g.mesh(staged)
	mi.material_override = brk_mats[0]
	if tier == 0:
		mi.visibility_range_end = 1100.0 if mobile else 1600.0
	else:
		mi.visibility_range_end = 300.0 if mobile else 420.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	tris += g.idx.size() / 3


func _emit_model(md: Dictionary, tier: int, k: int) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d" % ["Model" if tier == 0 else "ModelSmall", k]
	mi.mesh = _model_mesh(md[k] as SurfaceTool, ("b%d" if tier == 0 else "s%d") % k)
	mi.material_override = brk_mats[1]
	if tier == 0:
		mi.visibility_range_end = 900.0 if mobile else 1400.0
	else:
		mi.visibility_range_end = 300.0 if mobile else 420.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# 每个任务最多一个网格。合并源也算一次提交，按颜色去重，避免首个合并块隐含多次上传。
func visual_jobs() -> Array[Callable]:
	var jobs: Array[Callable] = []
	for tier in 2:
		var dict: Dictionary = _big if tier == 0 else _small
		for k: int in dict:
			var draws: Array = _draws.get(dict[k], [])
			# 反向保存后从末尾按原序取出，避免每帧复制剩余的整块参数。
			draws.reverse()
			jobs.append(_draw_tile.bind(tier, k, draws))
	_draws.clear()
	for tier in 2:
		var tiles: Dictionary = _models_by_tile[tier]
		for k: int in tiles:
			var batch := []
			var count := 0
			for item: Array in tiles[k]:
				var vertices := SfModels.vertex_count(item[0])
				if count + vertices > 65535 and not batch.is_empty():
					jobs.append(_merge_tile.bind(batch, tier, k))
					batch = []
					count = 0
				count += vertices
				batch.append(item)
			if not batch.is_empty():
				jobs.append(_merge_tile.bind(batch, tier, k))
		tiles.clear()
	return jobs


func _draw_tile(tier: int, k: int, draws: Array) -> bool:
	var dict: Dictionary = _big if tier == 0 else _small
	_g = dict[k]
	# 每次只展开一小段，留足单个棱柱的顶点空间。达到上限则先提交这一段，再接着画。
	var end_us := Time.get_ticks_usec() + 5000
	var i := 0
	while not draws.is_empty() and _g.count() < 64000:
		var entry: Array = draws.pop_back()
		_g.ky = entry[0]
		(entry[1] as Callable).call()
		i += 1
		if i % 32 == 0 and Time.get_ticks_usec() >= end_us:
			break
	if not draws.is_empty():
		if _g.count() >= 64000:
			_emit_geo(dict, tier, k, true)
			dict[k] = SfGeo.new()
		_g = null
		return true
	_emit_geo(dict, tier, k, true)
	dict.erase(k)
	_g = null
	return false


func _merge_tile(batch: Array, tier: int, k: int) -> bool:
	for item: Array in batch:
		if not SfModels.cached(item[0], item[2]):
			# 若重连时包已不可用，让上层终止建场，不能无限重试同一个模型。
			if SfModels.mesh(item[0], item[2]) == null:
				visual_failed = true
				return false
			SfModels.drop_arrays()
			return true
	for item: Array in batch:
		_pid = item[3]
		_cur_s = item[4]
		model(item[0], item[1], item[2], tier == 1)
	_pid = 0
	var md: Dictionary = _mbig if tier == 0 else _msmall
	_emit_model(md, tier, k)
	md.erase(k)
	_mpid.clear()
	for item: Array in batch:
		var key := "%s|%s" % [item[0], (item[2] as Color).to_html()]
		_uses[key] -= 1
		if _uses[key] == 0:
			SfModels.drop_source(key)
	return false


func release_visuals() -> void:
	# 取消时也要断开绘制参数和源网格，已经登记的盒子由房间持有到退树。
	_g = null
	_draws.clear()
	_big.clear()
	_small.clear()
	_uses.clear()
	_models_by_tile.clear()
	SfModels.release(true)


## 模型合并块出网格：每个顶点的道具号写进 UV2.y（DK-04）。顶点数对不上（不该发生）就照原样出、这块打不碎
func _model_mesh(st: SurfaceTool, key: String) -> ArrayMesh:
	var arr := st.commit_to_arrays()
	var pa: PackedFloat32Array = _mpid.get(key, PackedFloat32Array())
	var nv := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if pa.size() == nv:
		var u2 := PackedVector2Array()
		u2.resize(nv)
		for i in nv:
			u2[i] = Vector2(0.0, pa[i])
		arr[Mesh.ARRAY_TEX_UV2] = u2
	else:
		push_warning("[sf-wreck] 模型块 %s 顶点数 %d、道具号 %d 对不上：这块打不碎" % [key, nv, pa.size()])
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
