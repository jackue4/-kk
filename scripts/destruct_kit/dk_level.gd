extends RefCounted
## DK 通用场景破坏 · 关卡接线（2026-12-11 PK-01：纽约和涩谷各写了一遍的那段并成这一处，以后的关卡也只写这一次）。
## 新关卡接破坏 = 三步（完整说明见 _tasks/destruct_kit/DESIGN.md 第 3 节）：
##   1. 填栅格：var g := DkGrid.new()；一个 1 米栅格（每格是几号部件）+ 部件表（底 / 顶 / 楼层高 / 楼号）—— 照 dk_src_city.gd / dk_src_ny.gd
##   2. dk = DkLevel.attach(self, {...})           # 下面这张表；返回 DkWorld，存成关卡的 dk
##   3. 关卡里转四个函数（抄 ny_level 最后那几行）：
##        func dx_city_blast(pos, r, power, dir, opts) -> bool:  return DkLevel.blast(dk, pos, r, power, dir, opts)
##        func dx_city_trench(from, to, width, power) -> void:   DkLevel.trench(dk, from, to, width, power)
##      碰撞查询（solid_at / 落脚 / 头顶）在 dk.touched(x, z) 的列改问 dk.vox / top_below / bottom_above；最后 Destruct.attach(self)
## 表（* 必填）：
##   grid*         填好的 DkGrid
##   quad_shader*  体素四边形的着色器（#define DK_QUAD + 关卡自己的上色，照 shaders/city/city_dk.gdshader）   quad_params  它的参数（srgb_in 会自动补）
##   intact        [MeshInstance3D]，完整楼的网格      intact_mat  它们的 DK 变体材质（挨打的那块才换上）
##   split         手机：挨过打的楼由分身单独画，整块网格留着平时的材质。两份材质的着色器都要接 dk_split.gdshaderinc，而且没有邻格复制体
##   mobile        关卡的 mobile（决定档位：电脑 0 / 手机原生 1 / 网页 2；`--dk-tier=` 能压）
##   floor*        (x, z, y) -> 脚下多高               ground*     (x, z) -> 地面多高（便宜的那种）          solid*  (Vector3) -> bool
##   color         (部件号) -> Color 碎块颜色（a < 0.5 = 玻璃片）；不给 = 灰
##   dust          烟的颜色      chip_life / big_life  碎块 / 大块活多久
##   period        循环世界周期（米）：给了就在 8 个邻格各画一份   mirror_range  邻格画多远
##   show          坍塌演出：{"shake": true, "wave": true, "chain": true, "near": 循环折算, "wrap": 循环折算}（dk_show.gd）；不给 = 不演
## 故意不写 class_name：用 preload 引用。

const DkWorld := preload("res://scripts/destruct_kit/dk_world.gd")


static func tier_of(mobile: bool) -> int:
	return (2 if OS.has_feature("web") else 1) if mobile else 0


static func attach(level: Node3D, o: Dictionary) -> Node3D:
	var t0 := Time.get_ticks_msec()
	var w := DkWorld.new()
	w.g = o["grid"]
	w.quad_shader = o["quad_shader"]
	var qp: Dictionary = (o.get("quad_params", {}) as Dictionary).duplicate()
	if not qp.has("srgb_in"):
		qp["srgb_in"] = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	w.quad_params = qp
	w.floor_fn = o["floor"]
	w.ground_fn = o["ground"]
	w.solid_fn = o["solid"]
	w.color_fn = o.get("color", Callable())
	w.tier = tier_of(bool(o.get("mobile", false)))
	w.split = bool(o.get("split", false)) and float(o.get("period", 0.0)) <= 0.0
	if o.has("dust"):
		w.dust_col = o["dust"]
	if o.has("chip_life"):
		w.chip_life = o["chip_life"]
	if o.has("big_life"):
		w.big_life = float(o["big_life"])
	var per := float(o.get("period", 0.0))
	if per > 0.0:
		w.period = per
		w.mirror_half = per * 0.5
		w.mirror_range = float(o.get("mirror_range", 1400.0))
		var offs: Array[Vector3] = []
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx != 0 or dz != 0:
					offs.append(Vector3(float(dx) * per, 0.0, float(dz) * per))
		w.mirrors = offs
	level.add_child(w)
	var mat: ShaderMaterial = o.get("intact_mat")
	var n := 0
	if mat != null:
		for mi: MeshInstance3D in (o.get("intact", []) as Array):
			w.add_intact(mi, mat)
			n += 1
	if o.has("show"):
		var sh: Node = (load("res://scripts/destruct_kit/dk_show.gd") as GDScript).new()
		sh.call("bind", w, o["show"])
		w.add_child(sh)
	var g: Object = o["grid"]
	print("[dk] 接上：栅格 %d×%d、完整楼块 %d、邻格 %d、档 %d、%d ms" % [int(g.get("r_w")), int(g.get("r_h")), n, w.mirrors.size(), w.tier, Time.get_ticks_msec() - t0])
	return w


## Destruct 第 4 种（城市）的入口：关卡的 dx_city_blast / dx_city_trench 转到这里
static func blast(dk: Node3D, pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	if dk == null:
		return false
	# 只把可选种子传给碎块表现。第六参是权威重放的挖孔种子，本地事件必须保留 -1。
	return (dk as DkWorld).blast(pos, clampf(r, 0.8, 18.0), power, dir, bool(opts.get("quiet", false)), -1, int(opts.get("debris_seed", -1)))


static func trench(dk: Node3D, a: Vector3, b: Vector3, width: float, power: float) -> void:
	if dk != null:
		(dk as DkWorld).trench(a, b, width, power)


## 碎块颜色的通用配法：一半外墙色（玻璃楼出玻璃片）、三成半混凝土、剩下是浅色的室内断面
static func chip_color(wall: Color, glassy: bool) -> Color:
	var r := randf()
	if r < 0.5:
		if glassy and randf() < 0.6:
			return Color(0.62, 0.76, 0.86, 0.0)
		var k := randf_range(0.82, 1.0)
		return Color(wall.r * k, wall.g * k, wall.b * k)
	if r < 0.85:
		var k2 := randf_range(0.8, 1.05)
		return Color(0.64 * k2, 0.62 * k2, 0.59 * k2)
	return Color(0.86, 0.83, 0.78)
