extends RefCounted
## TB-01 东京铁塔 Boss「烛阴」的火特效库。只管看的，不判伤害、不动镜头。
## 2026-12-14 起画面全部走新特效套件 NovaFx（scripts/nova_fx/nv.gd，说明 _tasks/nova_fx/README.md）：
## 噪声流动 + 侵蚀溶解 + 五色温度渐变 + 自己画的光晕，每个效果都是「大形 + 中层流动 + 细碎」叠出来的，不再用硬边大色块。
## 这个文件是烛阴的出招脚本和 NovaFx 之间的一层：老接口（puff / burst / flare / fireball / aim_line / burn_* / beam）签名不变，
## 另外把原来直接调 boss_kit BkFx 的那几样（预警圈 / 圆柱波 / 光柱 / 地裂 / 碎块 / 晶矢 / 空间波动）也收进来（tele / wave / pillar / crack / shards / bolt_node / boom）。
## · 黑洞（tb_hole）、星（tb_star）：没动（负责人 12-14 点名要的柔光版）。
## 节点挂在 Nv.root / BkFx.root 下（Boss 删掉一起没），按战斗时间走。故意不写 class_name：const TbFx := preload("res://scripts/tt_boss/tb_fx.gd")。

const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Threat := preload("res://scripts/boss_aid/ba_threat.gd")      # 2026-12-15 BA-01 助战的 AI 照着预警圈躲
const NOISE := preload("res://fx/cine/cine_noise.png")
const SH_HOLE := preload("res://shaders/tt_boss/tb_hole.gdshader")
const SH_STAR := preload("res://shaders/tt_boss/tb_star.gdshader")
const HOLE_RH := 0.15            # tb_hole.gdshader 里视界半径占面片半宽的多少

static var lite := false
static var room_mirror := false  # 联机镜像在放招：本机猜的落点不许画成预警（net_v2/zhuyin_view.gd 开关，单机恒为 false）
static var hot := false          # 三阶（全身烧成白金）：调色板换成白金 / 绛紫
static var _sphere: SphereMesh = null
static var _quad: QuadMesh = null


## Boss 建好时调（在 BkFx.setup 之后）：NovaFx 的特效根挂在 Boss 下面
static func setup(is_lite: bool) -> void:
	lite = is_lite
	hot = false
	var parent: Node = null
	if BkFx.ok():
		parent = BkFx.root.get_parent()
	elif Vfx.root != null and is_instance_valid(Vfx.root):
		parent = Vfx.root
	if parent != null:
		Nv.setup(parent, is_lite, Nv.PAL_FIRE)
		Nv.set_palette(Nv.PAL_FIRE)


static func clear() -> void:
	Nv.clear()


static func ok() -> bool:
	return Nv.ok() and BkFx.ok()


## 三阶换色：on = 白金 / 绛紫（瞑夜），off = 金红
static func set_hot(on: bool) -> void:
	if on == hot:
		return
	hot = on
	Nv.set_palette(Nv.PAL_DUSK if on else Nv.PAL_FIRE)


## 循环世界整体挪了 off
static func shift(off: Vector3) -> void:
	Nv.shift(off)


## 一团火：p 起点、v 速度，life 秒，大小 s0 → s1（米），heat 1 白芯 … 0 冷焰，stretch 沿速度拉长，drag 阻尼，buoy 浮力
static func puff(p: Vector3, v: Vector3, life: float, s0: float, s1: float, heat := 0.6, stretch := 1.0, drag := 0.0, buoy := 0.0) -> void:
	Nv.puff(p, v, life, s0, s1, heat, stretch, drag, buoy)


## 地上一块焦痕（焦底 + 熔纹，不冒火，1.6 秒烧没）
static func char_mark(p: Vector3, size: float) -> void:
	if ok():
		Nv.burn_disc(p, size * 0.5, 1.6, false)


static func sphere() -> SphereMesh:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 20
		_sphere.rings = 10
	return _sphere


## 2 × 2 的面片（黑洞 / 星：着色器里自己转成正对镜头）
static func quad2() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2.0, 2.0)
	return _quad


## 「出现」的缩放曲线（u 0 → 1）：从一个点冲到 1.42 倍 → 缩回 0.86 → 落定 1。黑洞张开 / 星点亮都用它
static func pop(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	if u < 0.34:
		var a := u / 0.34
		return 1.42 * (1.0 - pow(1.0 - a, 3.0))
	if u < 0.68:
		var b := (u - 0.34) / 0.34
		return lerpf(1.42, 0.86, b * b * (3.0 - 2.0 * b))
	var c := (u - 0.68) / 0.32
	return lerpf(0.86, 1.0, c * c * (3.0 - 2.0 * c))


## 以 d 为 Y 轴的基（圆筒 / 火球拖尾对方向用）
static func ybasis(d: Vector3) -> Basis:
	var y := d.normalized() if d.length_squared() > 1e-8 else Vector3.UP
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


# ---------- 爆 ----------

## 火球炸开（r 米）：闪光 → 火球壳 → 往外翻的火团 / 火舌 → 墨烟 → 火星 / 碎片 / 余烬，外加一圈空间波动；ground = 落在地上（半球 + 冲击环 + 光池）
static func burst(pos: Vector3, r: float, ground := true) -> void:
	if not ok():
		return
	Nv.explosion(pos, r, ground)
	if r >= 5.0 or not lite:
		Vfx.space_ring(pos + Vector3.UP * r * 0.3, r, Nv.pal["c_body"], 0.55, 0.06)


## 一小簇往上窜的火（落点 / 楼被点着的地方）：火舌 + 火星，大一点的带一下光
static func flare(pos: Vector3, size: float, n := 4) -> void:
	if not ok():
		return
	for i in Nv.cnt(n):
		var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * size * 0.5
		Nv.emit(Nv.TONGUE, pos + o, Vector3(o.x * 0.6, size * randf_range(2.0, 3.6), o.z * 0.6), randf_range(0.4, 0.7), size * 1.0, size * randf_range(1.6, 2.6),
				randf_range(0.6, 1.0), 1.2, 3.0, 0.9)
	Nv.sparks(pos + Vector3.UP * size * 0.3, 2 + n, size * 5.0, clampf(size * 0.14, 0.3, 0.8), Vector3.UP, 0.9, 0.6, -18.0)
	if size >= 2.0 and not lite:
		Nv.flare(pos + Vector3.UP * size * 0.5, size * 1.8, 0.22, {"rays": 0.6, "spikes": 0.5, "streak": 0.0, "ring": 0.0, "core_r": 0.12, "power": 0.8})


## 余烬：一把小火星慢慢往上飘（龙身上掉下来的、烧过的地方冒的）
static func embers(pos: Vector3, spread: float, n := 6) -> void:
	if ok():
		Nv.embers(pos, spread, n, 0.5, 4.0, 1.7)


## 一圈往外翻的火瓣（砸地 / 裂缝里拔出来的）：size 米高的火舌围一圈往外倒
static func petals(pos: Vector3, size: float, cnt := 7) -> void:
	if not ok():
		return
	var n := Nv.cnt(cnt * 2)
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.5
		var out := Vector3(cos(a), 0.0, sin(a))
		Nv.emit(Nv.TONGUE, pos + out * size * 0.35 + Vector3.UP * 0.2, out * size * randf_range(1.2, 2.2) + Vector3.UP * size * randf_range(2.4, 4.0), randf_range(0.45, 0.75),
				size * 0.9, size * randf_range(1.3, 1.9), randf_range(0.7, 1.0), 1.6, 1.0, 1.0)
	Nv.sparks(pos + Vector3.UP * 0.5, cnt * 2, size * 6.0, clampf(size * 0.1, 0.3, 1.0), Vector3.UP, 1.2, 0.7, -22.0)


## 碎块：从 pos 往外迸 cnt 块（熔融的碎片，翻着掉下来、冷掉），size = 块头（老接口的单位）
static func shards(pos: Vector3, size: float, cnt: int, up := 1.0) -> void:
	if not ok():
		return
	Nv.shards(pos, cnt, size * 9.0, clampf(size * 0.5, 0.3, 1.8), up)
	Nv.sparks(pos, maxi(cnt / 2, 2), size * 12.0, clampf(size * 0.25, 0.3, 1.0), Vector3.UP, 1.5, 0.6, -24.0)


## 强调的一下（落地 / 现身 / 破绽 / 转阶段）：空间波动 + 一朵闪光 + 火星 + 星闪。不铺满屏
static func boom(pos: Vector3, r: float, col := Color(0, 0, 0, 0)) -> void:
	if not ok():
		return
	var cc: Color = Nv.pal["c_body"] if col.a <= 0.0 else col
	Vfx.space_ring(pos, r, cc, 0.55, 0.06)
	Nv.flare(pos + Vector3.UP * r * 0.1, r * 0.9, 0.4, {"rays": 1.3, "spikes": 1.0, "spike_n": 8.0, "streak": 0.6, "ring": 1.0, "core_r": 0.1})
	Nv.sparks(pos, 18, r * 2.6, clampf(r * 0.05, 0.4, 1.6), Vector3.ZERO, 2.0, 0.8, -10.0)
	Nv.glints(pos, r * 0.6, 6, clampf(r * 0.12, 1.0, 3.0), 0.5)


## 砸地 / 坠地的一整套（r = 这一下的范围）：贴地冲击环 + 一圈火瓣 + 碎块 + 焦痕 + 墨烟 + 空间波动（闪光和火球由一起放的 burst 出，这里不再叠一层）
static func impact(pos: Vector3, r: float) -> void:
	if not ok():
		return
	Vfx.space_ring(pos + Vector3.UP * 1.0, r, Nv.pal["c_body"], 0.55, 0.06)
	Nv.ring(pos, r * 0.25, r * 1.5, 0.6, r * 0.5)
	petals(pos, r * 0.22, 8)
	shards(pos + Vector3.UP * 1.0, clampf(r * 0.1, 1.0, 2.2), 6 if lite else 14, 1.3)
	Nv.burn_disc(pos, r * 0.8, 2.2, false)
	for i in Nv.cnt(6):
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 0.6), randf_range(-1.0, 1.0)).normalized()
		Nv.emit(Nv.SMOKE, pos + d * r * 0.3, d * r * randf_range(1.2, 2.0), randf_range(0.9, 1.4), r * 0.4, r * randf_range(0.7, 1.0), 0.9, 1.8, 1.0, 0.0, randf_range(-0.6, 0.6))


# ---------- 火球 / 飞翎 ----------

## 一颗火球（火球壳 + 一团光 + 自己掉的火舌拖尾 / 火星 / 余烬）：返回节点，位置由出招那边每帧设（global_position）；不自己删
static func fireball(r: float, pos: Vector3) -> Node3D:
	return Nv.fireball(r, pos)


## 金翎（追着线飞出去的光矢）：尖朝 -Z，由出招方每帧摆位置 / 朝向；不自己删
static func bolt_node() -> Node3D:
	return Nv.bolt(6.5, 0.32)


# ---------- 黑洞 / 星 ----------

static func hole_mat(bill := true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HOLE
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("rh", HOLE_RH)
	m.set_shader_parameter("bill", 1.0 if bill else 0.0)
	return m


## 黑洞（tb_hole.gdshader：黑视界 + 白炽光环 + 斜着转的吸积盘 + 光晕 + 流光），视界半径 r 米。
## 张开：1.5 秒先冲大再缩回。返回节点：调用方每帧给 global_position；meta "r" 改视界半径、"power" 改亮度
static func hole(pos: Vector3, r: float) -> Node3D:
	var m := hole_mat()
	var n := BkFx.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / 1.1, 0.0, 1.0))
		m.set_shader_parameter("wave", t)
		m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
		nd.scale = Vector3.ONE * (float(nd.get_meta("r", r)) / HOLE_RH * pop(t / 1.5) * (1.0 + 0.025 * sin(t * 2.1))), pos)
	n.set_meta("r", r)
	var mi := BkFx.mesh_node(quad2(), m, n)
	mi.extra_cull_margin = 600.0
	mi.sorting_offset = 50.0
	return n


## 一颗星（tb_star.gdshader：白芯 + 光晕 + 日冕丝 + 星芒），亮的那一团半径 r 米。cool = 蓝白（黑洞那一路的光），否则金红（日核）。
## life < 0 一直在（调用方删）；> 0 = 一闪：life 秒里胀大到 r 再暗掉
static func star(pos: Vector3, r: float, cool := false, life := -1.0) -> Node3D:
	var m := ShaderMaterial.new()
	m.shader = SH_STAR
	m.set_shader_parameter("noise_tex", NOISE)
	var sd := randf() * 10.0
	m.set_shader_parameter("seed", sd)
	if cool:
		m.set_shader_parameter("c_core", Color(1.0, 1.0, 1.0))
		m.set_shader_parameter("c_mid", Color(0.66, 0.84, 1.0))
		m.set_shader_parameter("c_far", Color(0.3, 0.42, 1.0))
	var n := BkFx.run(life, func(nd: Node3D, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if life > 0.0:
			var u := clampf(t / life, 0.0, 1.0)
			m.set_shader_parameter("power", 2.2 * (1.0 - u) * (1.0 - u))
			nd.scale = Vector3.ONE * r / 0.3 * (0.25 + 0.75 * (1.0 - pow(1.0 - u, 3.0)))
		else:
			m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
			nd.scale = Vector3.ONE * (float(nd.get_meta("r", r)) / 0.3 * pop(t / 0.9) * (1.0 + 0.04 * sin(t * 5.0 + sd))), pos)
	var mi := BkFx.mesh_node(quad2(), m, n)
	mi.extra_cull_margin = 200.0
	return n


# ---------- 预警 ----------

static func _pal_of(col: Color) -> Dictionary:
	return {"c_core": col.lerp(Color.WHITE, 0.9), "c_hot": col.lerp(Color.WHITE, 0.55), "c_body": col,
			"c_deep": Color(col.r * 0.5, col.g * 0.3, col.b * 0.55), "c_dark": Color(col.r * 0.12, col.g * 0.05, col.b * 0.16), "band": 0.6}


## 地面预警法阵：r 米、dur 秒涨满（涨满 = 打下来）。opts：sx / sz 椭圆、yaw、kind（0 整枚法阵 / 1 影子 / 2 只画外环）、col（另一种颜色）、hold。
## 返回节点：可以提前删（招被打断）
static func tele(pos: Vector3, r: float, dur: float, opts := {}) -> Node3D:
	if room_mirror:
		return null
	var o := opts.duplicate()
	if o.has("col"):
		o["pal"] = _pal_of(o["col"])
	var n := Nv.sigil(pos, r, dur, o)
	if int(opts.get("kind", 0)) != 2:
		Threat.disc(pos, r, dur, n)
	return n


## 立体预警筒：以 cen 为心、半径 r、世界高度 y0 ~ y1 的一圈，dur 秒光丝从底长到顶
static func warn_cyl(cen: Vector3, r: float, y0: float, y1: float, dur: float) -> Node3D:
	if room_mirror:
		return null
	var n := Nv.warn_cyl(cen, r, y0, y1, dur)
	Threat.cyl(cen, r, y0, y1, dur, n)
	return n


## 瞄准线：a → b 一根跑着短划的细亮线，dur 秒里前一半从 a 长到 b、最后 0.12 秒整条亮（= 要打出来了）。返回节点（招被打断可以提前删）
static func aim_line(a: Vector3, b: Vector3, dur: float, w := 0.35, hold := 0.08) -> Node3D:
	if room_mirror:
		return null
	var n := Nv.line(a, b, dur, w, hold)
	Threat.line(a, b, 5.0, dur, n)
	return n


## 聚气（喷之前那一口）：dur 秒里流光 / 火絮从四周卷进嘴里，嘴前一颗越攒越亮的光。pos_fn = 每帧问嘴在哪
static func inhale(pos_fn: Callable, dur: float, r := 16.0) -> void:
	if not ok():
		return
	var g := Nv.gather(pos_fn.call(), r, dur)
	g.tick = _follow(g.tick, pos_fn)
	Vfx.space_ring(pos_fn.call(), r * 0.5, Nv.pal["c_hot"], 0.5, 0.05)


static func _follow(inner: Callable, pos_fn: Callable) -> Callable:
	return func(nd: Node3D, t: float, dt: float) -> void:
		nd.global_position = pos_fn.call()
		inner.call(nd, t, dt)


# ---------- 波 / 斩 ----------

## 往外推的火浪：从 r0 开始每秒长 v 米、life 秒；h = 打得到人的那段高度。opts：air（空中环）、vis（画出来的总高 ÷ h）、kick（墙脚掀碎片）。
## 当前半径写在节点的 meta "r" 里
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Node3D:
	var n := Nv.wave(cen, r0, v, h, life, opts)
	Threat.wave(cen, r0, v, h, life, bool(opts.get("air", false)), n)
	return n


## 回旋横扫的刀光：以 cen 为心、半径 r、世界高度 y0 ~ y1 之间的两道平躺的大月弧，从 from_dir 那一侧起转一整圈（dir 1 / -1 = 转向），dur 秒
static func sweep(cen: Vector3, r: float, y0: float, y1: float, from_dir: Vector3, dur := 0.32, dir := 1.0) -> void:
	if not ok():
		return
	var fd := Vector3(from_dir.x, 0.0, from_dir.z).normalized()
	var b := Basis(Vector3.UP, atan2(-fd.z, fd.x))
	var ym := (y0 + y1) * 0.5
	Nv.slash(Vector3(cen.x, ym, cen.z), b, r * 1.04, TAU * 1.02, dur, 0.28, 0.42, dir)
	Nv.slash(Vector3(cen.x, lerpf(y0, y1, 0.22), cen.z), b, r * 0.86, TAU * 1.02, dur * 1.15, 0.24, 0.3, dir)
	var st := {"a": 0.0}
	var a0 := atan2(fd.z, fd.x)
	Nv.run(dur, func(_nd: Node3D, t: float, _dt: float) -> void:
		# 刀头一路甩火星 / 火絮
		var a1 := TAU * clampf(t / dur, 0.0, 1.0)
		while float(st["a"]) < a1:
			st["a"] = float(st["a"]) + (0.2 if lite else 0.1)
			var a := a0 - dir * float(st["a"])
			var out := Vector3(cos(a), 0.0, sin(a))
			var at := Vector3(cen.x, ym + randf_range(-0.3, 0.3) * (y1 - y0), cen.z) + out * r
			Nv.emit(Nv.SPARK, at, out * randf_range(20.0, 46.0) + Vector3.UP * randf_range(-6.0, 12.0), randf_range(0.3, 0.6), 1.0, 0.2, 1.0, 1.5, -10.0, 1.4)
			if randf() < 0.5:
				Nv.emit(Nv.FLAME, at, out * randf_range(6.0, 14.0), randf_range(0.3, 0.5), 3.0, 1.0, randf_range(0.6, 1.0), 1.0, 2.0, 0.0, randf_range(-2.0, 2.0)))


## 尾巴扫过地面的那一圈：贴地冲击环 + 一圈被带起来的火舌
static func tail_ring(g: Vector3, r: float) -> void:
	if not ok():
		return
	Nv.ring(g, r * 0.3, r * 1.25, 0.55, r * 0.35)
	var n := Nv.cnt(22)
	for i in n:
		var a := TAU * float(i) / float(n) + randf() * 0.2
		var out := Vector3(cos(a), 0.0, sin(a))
		Nv.emit(Nv.TONGUE, g + out * r * randf_range(0.7, 1.0) + Vector3.UP * 0.3, out * randf_range(8.0, 18.0) + Vector3.UP * randf_range(9.0, 18.0), randf_range(0.4, 0.7),
				3.0, randf_range(4.5, 7.0), randf_range(0.5, 0.95), 1.4, 1.0, 1.0)


## 一记爪：三道平行的月牙爪痕（沿 swing 撕、朝 fwd 鼓），size = 老接口的倍数（1 = 半径 2 米）
static func claw(pos: Vector3, fwd: Vector3, swing: Vector3, size: float) -> void:
	Nv.claw(pos, fwd, swing, size * 2.0)
	Vfx.space_ring(pos, size * 1.6, Nv.pal["c_hot"], 0.4, 0.05)


# ---------- 光柱 / 地裂 ----------

## 一根光柱：pos = 落点（地面），r = 老接口的粗细（芯约占一半）；up = 从地里冲上来（否则天上砸下来）。带落点的闪光 / 冲击环 / 矮火墙 / 火星
static func pillar(pos: Vector3, r: float, top := 220.0, up := false) -> void:
	Nv.pillar(pos, r * 0.42, top, 0.7 if up else 0.6, 1.0 if up else -1.0)


## 熔岩地裂：from 起往 dir 裂 len 米、宽 w 米。auto = 自己裂过去（0.35 秒裂到头、最后四成寿命冷掉）；否则调用方每帧设 meta "reach" / "heat"
static func crack(from: Vector3, dir: Vector3, len: float, w: float, life: float, auto := false) -> Node3D:
	var n := Nv.crack(from, dir, len, w, life)
	if auto:
		n.tick = _auto_crack(n.tick, life)
	return n


static func _auto_crack(inner: Callable, life: float) -> Callable:
	return func(nd: Node3D, t: float, dt: float) -> void:
		nd.set_meta("reach", clampf(t / 0.35, 0.0, 1.0))
		nd.set_meta("heat", 1.0 if t < life * 0.6 else maxf(1.0 - (t - life * 0.6) / (life * 0.4), 0.02))
		inner.call(nd, t, dt)


# ---------- 地上的火 ----------

## 地上烧着的一块圆（r 米、烧 life 秒）：焦底 + 熔纹 + 边界火线，上面一直冒火苗 / 余烬，一摊光
static func burn_disc(pos: Vector3, r: float, life: float) -> Node3D:
	return Nv.burn_disc(pos, r, life)


## 地上烧着的一长条（a → b、宽 w 米、烧 life 秒）
static func burn_strip(a: Vector3, b: Vector3, w: float, life: float) -> Node3D:
	return Nv.burn_strip(a, b, w, life)


# ---------- 光炮 ----------

## 光炮：每帧问 from_fn() / to_fn()（世界坐标）—— 白热的芯 + 镂空的外鞘 + 炮口的光 + 沿炮身飞的火星，r 粗、life 秒（头 0.12 秒涨粗、尾 0.28 秒收成一根线）。
## 落点的火团由出招那边自己放（它知道打在什么上）。opts：pal（另一套调色板）、mouth（false 不画炮口光）。返回节点（可以提前删）
static func beam(from_fn: Callable, to_fn: Callable, r: float, life: float, opts := {}) -> Node3D:
	return Nv.beam(from_fn, to_fn, r, life, opts)


## 预热：每种特效在 pos 摆一个很小、很快消失的，让第一次放的时候不卡着色器编译（登场长啸那一下盖着）
static func prewarm(pos: Vector3) -> void:
	if not ok():
		return
	var s := 0.05
	Nv.explosion(pos, s, true)
	Nv.sigil(pos, s, 0.2)
	Nv.warn_cyl(pos, s, pos.y, pos.y + s, 0.2)
	Nv.wave(pos, s, 0.1, s, 0.2)
	Nv.line(pos, pos + Vector3.UP * s, 0.2, 0.01)
	Nv.pillar(pos, s, s * 4.0, 0.2)
	Nv.crack(pos, Vector3.FORWARD, s * 4.0, s, 0.2)
	Nv.burn_disc(pos, s, 0.2, false)
	Nv.slash(pos, Basis.IDENTITY, s, 1.0, 0.1, 0.1)
	var b := Nv.fireball(s, pos)
	var bt := Nv.bolt(s, s * 0.1)
	bt.global_position = pos
	Nv.run(0.25, func(_nd: Node3D, _t: float, _dt: float) -> void: pass).tree_exiting.connect(func() -> void:
		if is_instance_valid(b):
			b.queue_free()
		if is_instance_valid(bt):
			bt.queue_free())
