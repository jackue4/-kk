extends Node3D
## 上古传承「雷神宙斯」的特效库 · 第二版（2026-12-07；方向见 _tasks/inherit/leishen_zeus/ART_DIRECTION.md，照 ref/ref1~3.jpg）。
## 电影感的、近乎黑白的白炽雷光：过曝白芯、柔和辉光、灰色体积烟、细长火花、光液环。**不是**项目里那套硬色阶 + 墨线的动漫风。
## 只管画：全是 static，本机和联机远端调同一个函数；不算判定、不发联机、不动镜头、不放声音。
## 用法：const LzVfx := preload("res://scripts/inherit/leishen_zeus/lz_vfx.gd")。parent 传 null = 挂 Vfx.root；aw = 觉醒配色（暖白 + 淡金）。
## 返回的节点都自己到点释放（想提前收直接 queue_free）；Vfx.root 不在 / Vfx.mute >= 1 时返回 null。
##
##   bolt(parent, a, b, aw, opts)            两点间的白炽闪电：发丝细的过曝白芯 + 柔和辉光 + 次级分叉，连闪 2~3 下（每下换形状）再熄灭，留余辉和一缕烟。
##        opts: width 白芯粗细（米，0.045）· life 连闪 + 余辉总长（0.36）· flashes 闪几下（3）· forks 分叉数（2）· seed · glow 辉光倍率（1）
##              · rough 折得多狠（占长度的比例，0.07）· amp 折幅上限（米，1.6）· ends 端点光点（0 没有 · 1 只在 b · 2 两头，默认 1）· smoke = false 不留烟 · shade 压暗（0.52）· taper 收尖（缺省不收）
##   strike(parent, pos, radius, aw, opts)   天雷（ref1）：上空旋涡云烟 → 预闪的细光束 → lead 秒后主雷连闪 → 落点贴地铺开的过曝白光 + 向上的火花雨 + 贴地尘环。
##        opts: height 云多高（8）· lead 预闪秒数（0.14；0 = 立刻落，判定对这个拍）· big 0 / 1 / 2 三档（缺省按 radius：< 2 · < 4.6 · 其余）· cloud = false 不要云 · post = false 不动全屏后处理
##   impact(parent, pos, normal, size, aw, opts)  命中爆点：过曝白光团 + 火花 + 尘 / 烟（size 约 0.5~8 米）。normal 朝上时加贴地的横向白光和尘环。
##        opts: post = false · sparks 火花数（缺省按 size）· smoke = false · flare = false · ground 强制要 / 不要贴地那一层
##   ring(parent, pos, dir, radius, aw, opts)     光液环（ref2，招牌）：dir = 环面法线；几股粗细不匀、带拖尾的白色液态光甩成一个环，由小扩大，环内折射背后景物、环沿色散。
##        opts: life（0.44）· grow 起始大小占 radius 的比例（0.3）· warp = false 不读屏折射 · thick 粗细倍数（1）· flare = false 不带横向光斑 · drops = false 不甩光滴
##   flare(pos, strength, aw, life)          横向镜头光斑（lz_post.streak 在就转给它，不在就画一条贴着镜头的世界空间横线）
##   warn(parent, pos, radius, sec, aw)      地面预警圈：细白光线圆环 + 往里收的内圈倒计时 + 四段慢转的刻度弧；sec <= 0 = 一直挂着（内圈每秒收一次）
##   para(host, sec, aw, opts)               挂在身体上的麻痹电丝（是 host 的子节点，跟着走；到时 / host 没了自己消失）。opts: r 身体半径（0.45）· h 身高（1.7）
##   trail(node, aw, opts)                   跟着飞行物的余辉线 + 淡烟拖尾（按真实位移铺点，不随帧率变疏；node 没了尾巴自己褪完）。
##        opts: width（0.035）· keep 余辉留多久（0.3）· keep_smoke 烟留多久（0.9）· step 几米一个点（0.5）· smoke = false · glow 倍率 · parent 挂哪
##   afterglow(parent, a, b, aw, life)       两点间的一条余辉线（瞬移 / 矛飞过之后留的）：白线蚀成一截一截褪掉，留一缕淡烟
##   streaks(parent, pos, dir, length, aw, life)  猛冲用的光丝速度线束（一圈细光丝顺着 dir 掠过，中间留空）
##   sparks(parent, pos, dir, n, aw, opts)   细长拖线的白火花（受重力，少数带光谱色）。opts: spread 锥角（55）· speed 最快多快（14）· life（0.75）· grav（13）· drag 阻力（1.4）· trail 尾巴 = 几秒走的路（0.13；五颗里一颗自动拖成 2~3 倍长的细弧线）· width（0.03）· spectral 带色的比例（0.14）· r0 出生半径 · delay · seed
##   smoke(parent, pos, radius, aw, opts)    柔和的灰色体积烟。opts: life（1.2）· rise 上升速度（0.7）· swirl 自转（0.6）· ground 贴地尘环 · n 烟团数 · dens 浓度（0.4）· lit 被闪光打亮多少（0）
##   gather(parent, pos, radius, sec, aw, opts)   光屑往中轴聚拢（凝矛用；不是彩带、不是旋涡）。opts: axis 中轴方向（朝上）· len 中轴多长（radius × 0.8）· n
##   glow_card(size, col, strength) -> MeshInstance3D   朝镜头的加色柔光面片（没挂父节点，给别的节点垫辉光；亮度改它材质的 power）
##   mat_core(aw) / mat_glow(aw) / mat_smoke(aw) -> Material   公用材质：实心网格的过曝白 / 外壳和带子的加色柔光 / 方片烟团（共用实例，要改参数先 duplicate()）
##   warm_nodes() -> Array                   四个新着色器 × 用法变体各摆一份（kit 的 warm_nodes 转交）
##
## 实现：这个脚本自己就是特效节点（static 函数 new 出自己）。每个节点 = 一组「元件」（网格 + 材质）+ 每个元件的几条关键帧轨（_key），
## 加上少数几种要每帧干活的（闪电换形状、拖尾铺点、麻痹重掷、天雷分段）。没有 lambda、没有延时回调、没有补间。
## 四个着色器：lzv_arc（光带：闪电 / 余辉 / 拖尾 / 光丝 / 预警圈 / 光液环）· lzv_soft（柔光片 / 烟）· lzv_spark（火花）· lzv_lens（环内折射）。
## 贴图：assets/inherit/leishen_zeus/lzv_noise.png（噪声）· lzv_smoke.png（烟团）；烘焙脚本 _tasks/inherit/leishen_zeus/lab/v2_vfx.bake.py。故意不写 class_name。

const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const SH_ARC := preload("res://shaders/lzv_arc.gdshader")
const SH_SOFT := preload("res://shaders/lzv_soft.gdshader")
const SH_SPARK := preload("res://shaders/lzv_spark.gdshader")
const SH_LENS := preload("res://shaders/lzv_lens.gdshader")
const TEX_NOISE := preload("res://assets/inherit/leishen_zeus/lzv_noise.png")
const TEX_SMOKE := preload("res://assets/inherit/leishen_zeus/lzv_smoke.png")
const SELF := "res://scripts/inherit/leishen_zeus/lz_vfx.gd"
const POST := "res://scripts/inherit/leishen_zeus/lz_post.gd"

const K_FX := 0          # 只有元件和关键帧
const K_BOLT := 1
const K_STRIKE := 2
const K_RING := 3
const K_WARN := 4
const K_PARA := 5
const K_TRAIL := 6
const K_FLARE := 7

const L_SHADE := 0.0
const L_GLOW := 0.33
const L_CORE := 0.66
const L_SMOKE := 1.0

const PR_LENS := -90
const PR_SHADE := -6
const PR_SMOKE := -2
const PR_ARC := 2
const PR_GLOW := 3
const PR_SPARK := 4
const PR_FLARE := 6

var kind := 0
var aw := false
var cfg := {}
var _t := 0.0
var _life := 1.0
var _els: Array = []
var _rng := RandomNumberGenerator.new()
var _mesh: ArrayMesh = null
var _mat: ShaderMaterial = null
var _stage := 0
var _next := 0.0
var _pts := PackedVector3Array()
var _births := PackedFloat32Array()
var _ref: WeakRef = null
var _aux: Array = []


## 带子网格的拼装器（顶点格式见 lzv_arc.gdshader 的文件头）
class Rb:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()

	## taper：1 = 起点收尖 · 2 = 终点收尖 · 3 = 两头；brush = 头粗尾细的笔触感；births 非空 = 每个点自己的出生时刻（拖尾）；closed = 首尾相接的环（切线绕回去算）
	func strip(pts: PackedVector3Array, layer: float, w: float, seed: float, bright: float, taper := 0, u0 := 0.0, u1 := 1.0,
			births := PackedFloat32Array(), closed := false, tk := 0.16, brush := 0.0) -> void:
		var cnt := pts.size()
		if cnt < 2:
			return
		var base := v.size()
		var total := 0.0
		for i in range(1, cnt):
			total += pts[i].distance_to(pts[i - 1])
		total = maxf(total, 0.001)
		var s := 0.0
		var has_b := births.size() == cnt
		for i in cnt:
			if i > 0:
				s += pts[i].distance_to(pts[i - 1])
			var ia := maxi(i - 1, 0)
			var ib := mini(i + 1, cnt - 1)
			if closed:
				ia = (i - 1 + cnt - 1) % (cnt - 1) if i == 0 else i - 1
				ib = 1 if i == cnt - 1 else i + 1
			var tan := pts[ib] - pts[ia]
			if tan.length_squared() < 1e-10:
				tan = Vector3.UP
			var k := s / total
			var ww := w
			if taper & 1:
				ww *= smoothstep(0.0, tk, k)
			if taper & 2:
				ww *= smoothstep(1.0, 1.0 - tk, k)
			if brush > 0.0:
				# 一笔甩出来的：落笔那头鼓、收笔那头细
				ww *= lerpf(1.0, lerpf(1.55, 0.3, pow(k, 0.8)), brush)
			var col := Color(layer, seed, bright, lerpf(u0, u1, k))
			var b := births[i] if has_b else 0.0
			for sd in 2:
				v.append(pts[i])
				n.append(tan)
				uv.append(Vector2(s, float(sd)))
				uv2.append(Vector2(ww, b))
				c.append(col)
		for i in cnt - 1:
			var q := base + i * 2
			ix.append(q)
			ix.append(q + 1)
			ix.append(q + 2)
			ix.append(q + 1)
			ix.append(q + 3)
			ix.append(q + 2)

	func commit(mesh: ArrayMesh) -> void:
		mesh.clear_surfaces()
		if v.size() < 4:
			return
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


# ───────────────────────── 公共小件 ─────────────────────────

static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree() and Vfx.mute < 1


static func _host(parent: Node) -> Node:
	if not ok():
		return null
	if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
		return parent
	return Vfx.root


static func _cam() -> Camera3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	return Vfx.root.get_viewport().get_camera_3d()


## 离镜头多远（米）。没有镜头按 8 米算
static func cam_d(p: Vector3) -> float:
	var cam := _cam()
	return cam.global_position.distance_to(p) if cam != null else 8.0


## 离得远的东西把柔光片放大一点（6 米 = 1，14 米 ≈ 1.35，封顶 1.8），不然远处的光团缩成一个点
static func _far_k(p: Vector3) -> float:
	return clampf(sqrt(cam_d(p) / 7.0), 1.0, 1.8)


static func _cnt(n: int) -> int:
	return maxi(1, int(ceil(float(n) * 0.5))) if Vfx.lite else n


## 柔光用的颜色：配色表的辉光色往白里兑一些（参考图的光是近乎无色的白，只在最外沿带一点冷 / 暖）
static func _gcol(aw_on: bool) -> Color:
	return P.glow(aw_on).lerp(P.core(aw_on), 0.55 if aw_on else 0.5)


## 光带 / 火花贴身那圈光的颜色：平时直接用配色表的冷银蓝；觉醒的淡金太浓（大面积铺开成了一片橙黄），往暖白兑三成半
static func _acol(aw_on: bool) -> Color:
	return P.glow(aw_on).lerp(P.core(aw_on), 0.35) if aw_on else P.glow(aw_on)


## 烟的颜色：配色表的烟色提亮（被闪光照着的浅灰；k 再调明暗）
static func _scol(aw_on: bool, k := 1.0) -> Color:
	var c := P.smoke(aw_on)
	var g := (c.r + c.g + c.b) / 3.0
	c = c.lerp(Color(g, g, g), 0.5)
	return Color(minf(c.r * 1.75 * k, 1.0), minf(c.g * 1.75 * k, 1.0), minf(c.b * 1.75 * k, 1.0))


static func _quad() -> QuadMesh:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta("lzv_quad"):
		return Vfx.root.get_meta("lzv_quad")
	var q := QuadMesh.new()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta("lzv_quad", q)
	return q


static func _m_arc(aw_on: bool, prio := PR_ARC) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_ARC
	m.render_priority = prio
	m.set_shader_parameter("col_core", P.core(aw_on))
	m.set_shader_parameter("col_glow", _acol(aw_on))
	m.set_shader_parameter("col_smoke", _scol(aw_on))
	m.set_shader_parameter("col_fr_l", P.fr_l(aw_on))
	m.set_shader_parameter("col_fr_r", P.fr_r(aw_on))
	m.set_shader_parameter("noise_tex", TEX_NOISE)
	return m


static func _m_soft(aw_on: bool, mode: int, bb: int, prio := PR_GLOW) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_SOFT
	m.render_priority = prio
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("bb", bb)
	m.set_shader_parameter("light", _gcol(aw_on))
	m.set_shader_parameter("core", P.core(aw_on))
	var sc := _scol(aw_on)
	m.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, 0.0))
	m.set_shader_parameter("noise_tex", TEX_NOISE)
	m.set_shader_parameter("smoke_tex", TEX_SMOKE)
	return m


static func _m_spark(aw_on: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_SPARK
	m.render_priority = PR_SPARK
	m.set_shader_parameter("col_core", P.core(aw_on))
	m.set_shader_parameter("col_glow", _acol(aw_on))
	return m


static func _mi(mesh: Mesh, m: Material, margin := 4.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = margin
	return mi


## 一张柔光片（mode / bb 见 lzv_soft.gdshader）。flat = 平躺在地上
static func _card(aw_on: bool, mode: int, bb: int, size: Vector2, prio := PR_GLOW, flat := false) -> MeshInstance3D:
	var mi := _mi(_quad(), _m_soft(aw_on, mode, bb, prio), maxf(size.x, size.y))
	mi.scale = Vector3(size.x, size.y, 1.0)
	if flat:
		mi.rotation.x = -PI * 0.5
	return mi


static func _new(parent: Node, k: int, pos: Vector3, aw_on: bool, c: Dictionary, bas := Basis.IDENTITY) -> Node3D:
	var h := _host(parent)
	if h == null:
		return null
	var n: Node3D = (load(SELF) as GDScript).new()
	n.set("kind", k)
	n.set("aw", aw_on)
	n.set("cfg", c)
	n.top_level = true
	n.transform = Transform3D(bas, pos)
	h.add_child(n)
	return n


## 分段关键帧 [t0, v0, t1, v1, …]，段内平滑过渡
static func _key(keys: Array, t: float) -> float:
	var cnt := keys.size() / 2
	if cnt == 0:
		return 0.0
	if t <= float(keys[0]):
		return float(keys[1])
	for i in range(1, cnt):
		var t1 := float(keys[i * 2])
		if t <= t1:
			var t0 := float(keys[i * 2 - 2])
			var k := (t - t0) / maxf(t1 - t0, 1e-5)
			k = k * k * (3.0 - 2.0 * k)
			return lerpf(float(keys[i * 2 - 1]), float(keys[i * 2 + 1]), k)
	return float(keys[cnt * 2 - 1])


static func _perp(d: Vector3) -> Vector3:
	var u := d.cross(Vector3.UP)
	if u.length_squared() < 1e-4:
		u = d.cross(Vector3.RIGHT)
	return u.normalized()


static func _basis_z(dir: Vector3) -> Basis:
	var z := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.BACK
	var x := _perp(z)
	return Basis(x, z.cross(x), z)


static func _basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.UP
	var x := _perp(y)
	return Basis(x, y, x.cross(y))


## 两端固定的中点位移折线。amp = 第一层的位移幅度（米），每层 × gain
static func _jag(pa: Vector3, pb: Vector3, amp: float, levels: int, rng: RandomNumberGenerator, gain := 0.55) -> PackedVector3Array:
	return _refine(PackedVector3Array([pa, pb]), amp, levels, rng, gain)


static func _refine(src: PackedVector3Array, amp: float, levels: int, rng: RandomNumberGenerator, gain := 0.55) -> PackedVector3Array:
	var pts := src
	var a0 := amp
	for _l in levels:
		var np := PackedVector3Array()
		for i in pts.size() - 1:
			np.append(pts[i])
			var d := pts[i + 1] - pts[i]
			var u := _perp(d)
			var w := d.cross(u).normalized()
			np.append((pts[i] + pts[i + 1]) * 0.5 + (u * rng.randf_range(-1.0, 1.0) + w * rng.randf_range(-1.0, 1.0)) * a0)
		np.append(pts[pts.size() - 1])
		pts = np
		a0 *= gain
	return pts


static func _sub(pts: PackedVector3Array, every: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var cnt := pts.size()
	var i := 0
	while i < cnt - 1:
		out.append(pts[i])
		i += every
	out.append(pts[cnt - 1])
	return out


## lz_post 的软依赖：文件在、能用、有这个静态函数才调。返回调没调成
static func _post(method: String, args: Array) -> bool:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta("lzv_no_post"):
		return false          # 小样 / 排查用：Vfx.root.set_meta("lzv_no_post", true) = 整个库不碰全屏后处理
	if not ResourceLoader.exists(POST):
		return false
	var sc: GDScript = load(POST) as GDScript
	if sc == null or not sc.can_instantiate():
		return false
	for mm: Dictionary in sc.get_script_method_list():
		if str(mm.get("name", "")) == method:
			sc.callv(method, args)
			return true
	return false


# ───────────────────────── 节点本体 ─────────────────────────

func _ready() -> void:
	_rng.seed = int(cfg.get("seed", 0)) if int(cfg.get("seed", 0)) != 0 else randi()
	match kind:
		K_BOLT:
			_bolt_start()
		K_STRIKE:
			_strike_start()
		K_RING:
			_ring_start()
		K_WARN:
			_warn_start()
		K_PARA:
			_para_start()
		K_TRAIL:
			_trail_start()
		K_FLARE:
			_flare_start()
		_:
			_fx_start()
	_tick_els()


func _process(dt: float) -> void:
	_t += dt
	match kind:
		K_BOLT:
			_bolt_tick()
		K_STRIKE:
			_strike_tick()
		K_RING:
			_ring_tick(dt)
		K_WARN:
			_warn_tick(dt)
		K_PARA:
			_para_tick()
		K_TRAIL:
			_trail_tick()
		K_FLARE:
			_flare_tick()
	_tick_els()
	if _life > 0.0 and _t >= _life:
		queue_free()


func _el(n: Node3D, tracks: Array, t_on := 0.0, t_off := -1.0) -> Dictionary:
	var m: ShaderMaterial = null
	if n is GeometryInstance3D:
		m = (n as GeometryInstance3D).material_override as ShaderMaterial
	var e := {"n": n, "m": m, "tr": tracks, "on": t_on, "off": t_off, "s": n.scale}
	if m != null and m.shader == SH_SOFT:
		var pv: Variant = m.get_shader_parameter("p0")
		e["p0"] = pv if pv is Vector4 else Vector4(0.6, 0.2, 0.0, 6.0)
	_els.append(e)
	add_child(n)
	return e


func _tick_els() -> void:
	for e: Dictionary in _els:
		var n: Node3D = e["n"]
		if not is_instance_valid(n):
			continue
		var lt := _t - float(e["on"])
		var off := float(e["off"])
		var vis := lt >= 0.0 and (off < 0.0 or _t < off)
		n.visible = vis
		if not vis:
			continue
		var m: ShaderMaterial = e["m"]
		if m != null:
			m.set_shader_parameter("t", _t)
		for tr: Array in e["tr"]:
			var nm: String = tr[0]
			var val := _key(tr[1], lt)
			match nm:
				"scale":
					n.scale = (e["s"] as Vector3) * val
				"sx":
					n.scale.x = (e["s"] as Vector3).x * val
				"sy":
					n.scale.y = (e["s"] as Vector3).y * val
				"spin":
					n.rotation.y = val
				"p0x", "p0y", "p0z":
					var p: Vector4 = e["p0"]
					if nm == "p0x":
						p.x = val
					elif nm == "p0y":
						p.y = val
					else:
						p.z = val
					e["p0"] = p
					if m != null:
						m.set_shader_parameter("p0", p)
				_:
					if m != null:
						m.set_shader_parameter(nm, val)


func _fx_start() -> void:
	_life = float(cfg.get("life", 1.0))
	for d: Dictionary in cfg.get("els", []):
		var e := _el(d["n"], d.get("tr", []), float(d.get("on", 0.0)), float(d.get("off", -1.0)))
		if d.has("p0"):
			e["p0"] = d["p0"]
		if d.has("mat"):
			e["m"] = d["mat"]
			e["tr"] = d.get("mtr", [])
	for pn: Node in cfg.get("kids", []):
		add_child(pn)


# ───────────────────────── 闪电 ─────────────────────────

static func bolt(parent: Node, a: Vector3, b: Vector3, aw_on := false, opts := {}) -> Node3D:
	if a.distance_to(b) < 0.05:
		return null
	var c := opts.duplicate()
	c["a"] = a
	c["b"] = b
	return _new(parent, K_BOLT, (a + b) * 0.5, aw_on, c)


func _bolt_start() -> void:
	var a: Vector3 = cfg["a"]
	var b: Vector3 = cfg["b"]
	var total := float(cfg.get("life", 0.36))
	var fl := clampi(int(cfg.get("flashes", 3)), 1, 5)
	var span := total * 0.5
	# 连闪的时刻（第一下最亮，中间一下弱，最后一下又亮）
	_aux = []
	for i in fl:
		var ft := span * float(i) / float(maxi(fl, 1)) + (0.0 if i == 0 else _rng.randf_range(-0.012, 0.012))
		var amp := 1.0 if i == 0 else (0.62 if i < fl - 1 else 0.86)
		_aux.append([ft, amp])
	_stage = 0
	_next = 0.0
	var len := a.distance_to(b)
	var rough := float(cfg.get("rough", 0.07))
	var amp0 := minf(len * rough, float(cfg.get("amp", 1.6)))
	# 骨架：整道雷的大走向（连闪都沿着它，只换细节）
	_pts = _jag(a - position, b - position, amp0, 2, _rng)
	_mesh = ArrayMesh.new()
	_mat = _m_arc(aw)
	_mat.set_shader_parameter("power", 0.0)
	_mat.set_shader_parameter("shade", 0.0)
	_mat.set_shader_parameter("fringe", 0.35)
	_mat.set_shader_parameter("flow", 2.0)
	_mat.set_shader_parameter("smoke_k", 0.0)
	var mi := _mi(_mesh, _mat, maxf(6.0, len * 0.6))
	add_child(mi)
	cfg["_amp"] = amp0
	cfg["_span"] = span
	var gk := float(cfg.get("glow", 1.0))
	var ends := int(cfg.get("ends", 1))
	var fk := _far_k(b)
	var w := float(cfg.get("width", 0.045))
	if ends >= 1:
		var gb := _card(aw, 0, 1, Vector2.ONE * (0.5 + w * 7.0) * gk * fk)
		gb.position = b - position
		(gb.material_override as ShaderMaterial).set_shader_parameter("hot", 0.2)
		_els.append({"n": gb, "m": gb.material_override, "tr": [], "on": 0.0, "off": -1.0, "s": gb.scale, "bolt_end": 1.0})
		add_child(gb)
	if ends >= 2:
		var ga := _card(aw, 0, 1, Vector2.ONE * (0.4 + w * 5.0) * gk * fk)
		ga.position = a - position
		(ga.material_override as ShaderMaterial).set_shader_parameter("hot", 0.2)
		_els.append({"n": ga, "m": ga.material_override, "tr": [], "on": 0.0, "off": -1.0, "s": ga.scale, "bolt_end": 0.7})
		add_child(ga)
	_life = total + (0.7 if bool(cfg.get("smoke", true)) and len > 1.2 else 0.05)
	_bolt_tick()


## 换一个形状：骨架稍微挪一挪，细节全部重掷；分叉只在头两下出
func _bolt_shape(flash: int) -> void:
	var amp0 := float(cfg["_amp"])
	var w := float(cfg.get("width", 0.045))
	var gk := float(cfg.get("glow", 1.0))
	var sk := _pts.duplicate()
	for i in range(1, sk.size() - 1):
		sk[i] += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * amp0 * 0.16
	var main := _refine(sk, amp0 * 0.3, 3, _rng)
	var seed := _rng.randf()
	var rb := Rb.new()
	var glow_w := maxf(0.55, w * 15.0) * gk
	var coarse := _sub(main, 4)
	rb.strip(coarse, L_SHADE, glow_w * 3.0, seed, 1.0, 3)
	if bool(cfg.get("smoke", true)):
		rb.strip(_sub(main, 2), L_SMOKE, 0.6 + w * 4.0, seed, 1.0, 3)
	rb.strip(_sub(main, 2), L_GLOW, glow_w, seed, 1.0, 3, 0.0, 1.0, PackedFloat32Array(), false, 0.08)
	var forks := clampi(int(cfg.get("forks", 2)), 0, 5)
	if Vfx.lite:
		forks = mini(forks, 1)
	if flash >= 2:
		forks = 0
	var dir := (main[main.size() - 1] - main[0])
	var len := maxf(dir.length(), 0.01)
	dir /= len
	var fork_paths: Array = []
	for i in forks:
		var k := _rng.randi_range(int(float(main.size()) * 0.15), int(float(main.size()) * 0.7))
		var from := main[k]
		var side := dir.cross(Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)))
		if side.length_squared() < 1e-4:
			side = _perp(dir)
		side = side.normalized()
		var reach := len * _rng.randf_range(0.14, 0.3)
		var to := from + (side * _rng.randf_range(0.5, 0.9) + dir * 0.7).normalized() * reach
		var fp := _jag(from, to, reach * 0.14, 3, _rng)
		var u0 := float(k) / float(main.size() - 1)
		fork_paths.append([fp, u0])
		rb.strip(_sub(fp, 2), L_GLOW, glow_w * 0.5, seed + 0.3 * float(i + 1), 0.5, 2, u0, u0 + 0.3, PackedFloat32Array(), false, 0.5)
		# 二级小叉（更细更短）
		if i == 0 and forks > 1:
			var k2 := _rng.randi_range(2, fp.size() - 3)
			var to2 := fp[k2] + (side * -0.6 + dir * 0.8).normalized() * reach * 0.45
			fork_paths.append([_jag(fp[k2], to2, reach * 0.06, 2, _rng), u0 + 0.12])
	rb.strip(main, L_CORE, w * 4.6, seed, 1.0, int(cfg.get("taper", 0)), 0.0, 1.0, PackedFloat32Array(), false, 0.1)
	var fi := 0
	for f: Array in fork_paths:
		var fpts: PackedVector3Array = f[0]
		rb.strip(fpts, L_CORE, w * (3.0 if fi < forks else 2.0), seed + 0.17 * float(fi + 1), 0.62 if fi < forks else 0.4, 2, float(f[1]), float(f[1]) + 0.3,
				PackedFloat32Array(), false, 0.6)
		fi += 1
	rb.commit(_mesh)
	cfg["_main"] = main


func _bolt_tick() -> void:
	var total := float(cfg.get("life", 0.36))
	var span := float(cfg["_span"])
	while _stage < _aux.size() and _t >= float((_aux[_stage] as Array)[0]) - 0.0005:
		_bolt_shape(_stage)
		_stage += 1
	# 连闪包络：每一下瞬间拉满、很快掉下去，下一下再顶上来
	var env := 0.0
	for i in mini(_stage, _aux.size()):
		var f: Array = _aux[i]
		env = maxf(env, float(f[1]) * exp(-(_t - float(f[0])) / 0.04))
	var last_t := float((_aux[_aux.size() - 1] as Array)[0])
	var t_end := last_t + 0.06
	var sh := float(cfg.get("shade", 0.52))
	var gk := 1.0
	var smk := 0.0
	var smk_er := 0.0
	var pw := 0.0
	var fade := 1.0
	if _t < t_end:
		pw = 0.22 + env * 1.35
		gk = 0.5 + env * 0.9
	else:
		# 余辉：白芯褪成一截一截的冷光，烟留在原地
		var k := clampf((_t - t_end) / maxf(total - t_end, 0.05), 0.0, 1.0)
		pw = (0.22 + env * 1.35) * (1.0 - k) * (1.0 - k) + 0.3 * (1.0 - k)
		gk = 0.5 * (1.0 - k) * (1.0 - k)
		fade = 1.0 - k
		# 一缕烟：余辉里浮出来，再慢慢散掉
		var ks := clampf((_t - t_end) / maxf(_life - t_end, 0.05), 0.0, 1.0)
		smk = 0.42 * smoothstep(0.0, 0.18, ks)
		smk_er = ks
	var sh_env := _key([0.0, 0.0, 0.03, 1.0, t_end, 0.9, total, 0.0], _t)
	_mat.set_shader_parameter("power", pw)
	_mat.set_shader_parameter("glow_k", gk)
	_mat.set_shader_parameter("fade", fade)
	_mat.set_shader_parameter("shade", sh * sh_env)
	_mat.set_shader_parameter("smoke_k", smk)
	_mat.set_shader_parameter("smoke_er", smk_er)
	_mat.set_shader_parameter("t", _t)
	for e: Dictionary in _els:
		if e.has("bolt_end"):
			var m: ShaderMaterial = e["m"]
			m.set_shader_parameter("power", (0.15 + env * 1.1) * float(e["bolt_end"]) * fade * fade)
			(e["n"] as Node3D).scale = (e["s"] as Vector3) * (0.7 + 0.5 * env)


## 一撮烟团粒子（CPUParticles3D；材质 = lzv_soft 的粒子烟团）。size = 起始直径，grow = 寿命里放大到几倍
static func _puffs(n: int, life: float, size: float, grow: float, m: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime_randomness = 0.3
	p.mesh = _quad()
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.25
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, 1.0 / maxf(grow, 1.0)))
	cv.add_point(Vector2(0.35, lerpf(1.0 / maxf(grow, 1.0), 1.0, 0.7)))
	cv.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = cv
	p.scale_amount_min *= grow
	p.scale_amount_max *= grow
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	gr.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gr.add_point(0.1, Color(1.0, 1.0, 1.0, 1.0))
	gr.add_point(0.45, Color(1.0, 1.0, 1.0, 0.8))
	p.color_ramp = gr
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.gravity = Vector3.ZERO
	return p


# ───────────────────────── 命中爆点 / 柔光 / 烟 / 火花 ─────────────────────────

static func impact(parent: Node, pos: Vector3, normal: Vector3, size: float, aw_on := false, opts := {}) -> Node3D:
	if not ok():
		return null
	var nrm := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var sz := clampf(size, 0.3, 10.0)
	var fk := _far_k(pos)
	var ground: bool = bool(opts["ground"]) if opts.has("ground") else nrm.y > 0.7
	var els: Array = []
	# 局部「曝光下沉」：光团周围的背景被压暗一圈（平滑起落，不闪）
	var pk := minf(0.5 + sz * 0.04, 0.72)
	var sh := _card(aw_on, 0, 1, Vector2.ONE * (1.2 + sz * 2.6) * fk, PR_SHADE)
	(sh.material_override as ShaderMaterial).set_shader_parameter("power", 0.0)
	sh.position = nrm * sz * 0.15
	els.append({"n": sh, "tr": [["shade", [0.0, 0.0, 0.03, pk, 0.12, pk * 0.85, 0.36 + sz * 0.02, 0.0]]]})
	# 过曝白光团：头两帧最大最白，很快缩回去
	var gl := _card(aw_on, 0, 1, Vector2.ONE * sz * (0.82 if ground else 1.1) * fk)
	var glm := gl.material_override as ShaderMaterial
	glm.set_shader_parameter("hot", 0.24)
	glm.set_shader_parameter("torn", 0.7)
	glm.set_shader_parameter("seed", randf())
	if ground:
		glm.set_shader_parameter("aspect", Vector2(1.0, 1.45))
	gl.position = nrm * sz * 0.1
	els.append({"n": gl, "tr": [["power", [0.0, 1.6, 0.035, 1.2, 0.08, 0.5, 0.17, 0.0]], ["scale", [0.0, 0.6, 0.04, 1.0, 0.17, 1.15]]], "off": 0.18})
	if ground:
		# 贴着地面横向铺开的白光（ref1 落点那一片）：一张压扁的朝镜头光团 + 一张平躺的放射光
		var sheet := _card(aw_on, 0, 1, Vector2(sz * 2.3, sz * 0.5) * fk)
		var sm := sheet.material_override as ShaderMaterial
		sm.set_shader_parameter("hot", 0.1)
		sm.set_shader_parameter("torn", 1.0)
		sm.set_shader_parameter("seed", randf())
		sm.set_shader_parameter("aspect", Vector2(1.0, 1.25))
		sm.set_shader_parameter("floor_y", pos.y - 0.02)
		sm.set_shader_parameter("floor_soft", 0.1)
		sheet.position = Vector3(0.0, sz * 0.09, 0.0)
		els.append({"n": sheet, "tr": [["power", [0.0, 1.3, 0.04, 1.0, 0.1, 0.4, 0.22, 0.0]], ["sx", [0.0, 0.35, 0.05, 1.0, 0.22, 1.3]]], "off": 0.23})
		var rays := _card(aw_on, 2, 0, Vector2.ONE * sz * 2.6, PR_GLOW, true)
		var rm := rays.material_override as ShaderMaterial
		rm.set_shader_parameter("hot", 0.25)
		rm.set_shader_parameter("p0", Vector4(0.0, 0.01, 0.0, 6.0))
		rm.set_shader_parameter("seed", randf())
		rays.position = Vector3(0.0, 0.05, 0.0)
		els.append({"n": rays, "tr": [["power", [0.0, 1.5, 0.04, 1.15, 0.09, 0.5, 0.26, 0.0]], ["scale", [0.0, 0.45, 0.06, 1.0, 0.26, 1.25]]], "off": 0.27})
	var n := _new(parent, K_FX, pos, aw_on, {"life": 0.42 + sz * 0.02, "els": els})
	if n == null:
		return null
	var sp_n: int = int(opts["sparks"]) if opts.has("sparks") else clampi(int(14.0 + sz * 18.0), 14, 130)
	if sp_n > 0:
		sparks(parent, pos + nrm * 0.05, nrm, sp_n, aw_on, {"spread": 62.0 if ground else 80.0, "speed": 9.0 + 5.0 * sqrt(sz), "life": 0.65 + 0.08 * sz, "r0": sz * 0.1, "trail": 0.15})
	if bool(opts.get("smoke", true)):
		smoke(parent, pos + nrm * sz * 0.15, sz * 0.4, aw_on, {"ground": ground and sz >= 1.5, "lit": 0.8, "life": 0.9 + sz * 0.06, "n": clampi(int(2.0 + sz * 1.3), 3, 9), "dens": 0.3})
	if sz >= 3.0:
		if bool(opts.get("flare", true)):
			flare(pos + nrm * 0.3, clampf(0.35 + sz * 0.09, 0.4, 1.2), aw_on, 0.1)
		if bool(opts.get("post", true)):
			_post("pulse", [pos, clampf(0.25 + sz * 0.08, 0.3, 1.0), {}])
	return n


static func smoke(parent: Node, pos: Vector3, radius: float, aw_on := false, opts := {}) -> Node3D:
	if not ok():
		return null
	var r := maxf(radius, 0.1)
	var life := float(opts.get("life", 1.2))
	var rise := float(opts.get("rise", 0.7))
	var swirl := float(opts.get("swirl", 0.6))
	var dens := float(opts.get("dens", 0.4))
	var lit := float(opts.get("lit", 0.0))
	var ground := bool(opts.get("ground", false))
	var n: int = _cnt(int(opts["n"]) if opts.has("n") else clampi(int(4.0 + r * 3.0), 4, 14))
	var sc := _scol(aw_on)
	var kids: Array = []
	var els: Array = []
	var pm := _m_soft(aw_on, 3, 2, PR_SMOKE)
	pm.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, dens))
	pm.set_shader_parameter("power", lit)
	pm.set_shader_parameter("floor_y", pos.y - r * 2.0 if not ground else pos.y - 0.05)
	pm.set_shader_parameter("floor_soft", 0.0 if not ground else r * 0.35)
	var p := _puffs(n, life, r * 1.15, 2.0, pm)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r * 0.45
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = rise * 0.4
	p.initial_velocity_max = rise * 1.6 + r * 0.5
	p.gravity = Vector3(0.0, rise * 0.5, 0.0)
	p.angular_velocity_min = -60.0 * swirl
	p.angular_velocity_max = 60.0 * swirl
	p.position = Vector3(0.0, r * 0.25 if ground else 0.0, 0.0)
	kids.append(p)
	# 烟团的材质参数要跟着走（闪光打亮的那一下很快掉下去），所以挂一个看不见的元件带轨
	var holder := Node3D.new()
	if lit > 0.0:
		els.append({"n": holder, "tr": [], "mat": pm, "mtr": [["power", [0.0, lit, 0.1, lit * 0.45, 0.35, 0.0]]]})
	if ground:
		# 贴地往外推的尘环（平躺的极坐标烟片）+ 一圈贴地往外滚的矮烟团
		var ring_c := _card(aw_on, 2, 0, Vector2.ONE * r * 5.4, PR_SMOKE, true)
		var rm := ring_c.material_override as ShaderMaterial
		rm.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, dens * 1.1))
		rm.set_shader_parameter("power", 0.0)
		rm.set_shader_parameter("hot", 0.0)
		rm.set_shader_parameter("rays", 0.0)
		rm.set_shader_parameter("seed", randf())
		var p0 := Vector4(0.2, 0.16, 0.5, 3.0)
		rm.set_shader_parameter("p0", p0)
		ring_c.position = Vector3(0.0, 0.07, 0.0)
		els.append({"n": ring_c, "p0": p0, "tr": [["p0x", [0.0, 0.12, life * 0.25, 0.48, life * 0.8, 0.68]], ["p0y", [0.0, 0.1, life * 0.5, 0.2, life * 0.8, 0.26]],
				["erode", [0.0, 0.0, life * 0.25, 0.12, life * 0.8, 1.0]], ["power", [0.0, lit * 0.8, 0.25, 0.0]]], "off": life * 0.82})
		var pm2 := _m_soft(aw_on, 3, 2, PR_SMOKE)
		pm2.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, dens * 0.8))
		pm2.set_shader_parameter("power", lit * 0.5)
		pm2.set_shader_parameter("floor_y", pos.y - 0.05)
		pm2.set_shader_parameter("floor_soft", r * 0.3)
		var p2 := _puffs(_cnt(clampi(int(6.0 + r * 4.0), 6, 18)), life * 0.85, r * 0.8, 2.2, pm2)
		p2.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p2.emission_ring_axis = Vector3.UP
		p2.emission_ring_height = 0.05
		p2.emission_ring_radius = r * 0.7
		p2.emission_ring_inner_radius = r * 0.3
		p2.direction = Vector3.RIGHT
		p2.spread = 180.0
		p2.flatness = 1.0
		p2.initial_velocity_min = r * 1.6
		p2.initial_velocity_max = r * 4.0
		p2.damping_min = 2.5
		p2.damping_max = 4.0
		p2.gravity = Vector3(0.0, 0.25, 0.0)
		p2.position = Vector3(0.0, r * 0.22, 0.0)
		kids.append(p2)
		if lit > 0.0:
			els.append({"n": Node3D.new(), "tr": [], "mat": pm2, "mtr": [["power", [0.0, lit * 0.5, 0.25, 0.0]]]})
	return _new(parent, K_FX, pos, aw_on, {"life": life + 0.15, "els": els, "kids": kids})


static func _spark_mesh(n: int, dir: Vector3, spread: float, v0: float, v1: float, life0: float, life1: float, delay: float, r0: float,
		spectral: float, rng: RandomNumberGenerator, flat := 0.0) -> ArrayMesh:
	var seg := 6
	var vv := PackedVector3Array()
	var nn := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cc := PackedColorArray()
	var ix := PackedInt32Array()
	var bas := _basis_y(dir)
	var ca := cos(deg_to_rad(clampf(spread, 1.0, 180.0)))
	for i in n:
		# 锥里均匀取方向；速度偏慢的多、快的少
		var cz := lerpf(1.0, ca, rng.randf())
		var sz := sqrt(maxf(1.0 - cz * cz, 0.0))
		var ph := rng.randf() * TAU
		var d := (bas * Vector3(cos(ph) * sz, cz * (1.0 - flat), sin(ph) * sz)).normalized()
		var vel := d * lerpf(v0, v1, pow(rng.randf(), 1.7))
		var org := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * r0
		var dl := rng.randf() * delay
		var lf := rng.randf_range(life0, life1)
		var hue := rng.randf_range(0.03, 0.95) if rng.randf() < spectral else 0.0
		var col := Color(hue, rng.randf(), rng.randf(), rng.randf())
		# 五颗里一颗拖成又细又长的弧线（ref1 那些往上甩的长丝），其余是短促的碎屑
		var tm := rng.randf_range(2.2, 3.6) if rng.randf() < 0.2 else rng.randf_range(0.6, 1.3)
		if tm > 2.0:
			col.r = 0.0
			col.g *= 0.35
			col.b = maxf(col.b, 0.5)
		var base := vv.size()
		for s in seg + 1:
			for sd in 2:
				vv.append(org)
				nn.append_array(PackedFloat32Array([vel.x, vel.y, vel.z, tm]))
				uv.append(Vector2(float(s) / float(seg), float(sd)))
				uv2.append(Vector2(dl, lf))
				cc.append(col)
		for s in seg:
			var q := base + s * 2
			ix.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	var mesh := _spark_commit(vv, nn, uv, uv2, cc, ix)
	var reach := v1 * life1 + 2.0
	mesh.custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	return mesh


## 火花网格：速度 / 位移放在 CUSTOM0（四个浮点一组）—— 法线通道会被引擎压成单位向量，存不了大小
static func _spark_commit(vv: PackedVector3Array, c0: PackedFloat32Array, uv: PackedVector2Array, uv2: PackedVector2Array, cc: PackedColorArray,
		ix: PackedInt32Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vv
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_INDEX] = ix
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


static func sparks(parent: Node, pos: Vector3, dir: Vector3, n: int, aw_on := false, opts := {}) -> Node3D:
	if not ok() or n <= 0:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts["seed"]) if opts.has("seed") else randi()
	var sp := float(opts.get("speed", 14.0))
	var life := float(opts.get("life", 0.75))
	var mesh := _spark_mesh(_cnt(n), dir if dir.length_squared() > 1e-6 else Vector3.UP, float(opts.get("spread", 55.0)), sp * 0.25, sp, life * 0.5, life,
			float(opts.get("delay", 0.05)), float(opts.get("r0", 0.08)), float(opts.get("spectral", 0.14)), rng)
	var m := _m_spark(aw_on)
	m.set_shader_parameter("gravity", Vector3(0.0, -float(opts.get("grav", 13.0)), 0.0))
	m.set_shader_parameter("drag", float(opts.get("drag", 1.4)))
	m.set_shader_parameter("trail", float(opts.get("trail", 0.13)))
	m.set_shader_parameter("width", float(opts.get("width", 0.03)))
	var mi := _mi(mesh, m, 2.0)
	return _new(parent, K_FX, pos, aw_on, {"life": life + float(opts.get("delay", 0.05)) + 0.05, "els": [{"n": mi, "tr": []}]})


static func gather(parent: Node, pos: Vector3, radius: float, sec: float, aw_on := false, opts := {}) -> Node3D:
	if not ok():
		return null
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var r := maxf(radius, 0.2)
	var dur := maxf(sec, 0.1)
	var axis: Vector3 = (opts.get("axis", Vector3.UP) as Vector3).normalized()
	var half := float(opts.get("len", r * 0.8)) * 0.5
	var n: int = _cnt(int(opts.get("n", 46)))
	var seg := 4
	var vv := PackedVector3Array()
	var nn := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cc := PackedColorArray()
	var ix := PackedInt32Array()
	var fly := clampf(dur * 0.42, 0.12, 0.5)
	for i in n:
		var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 1.0), rng.randf_range(-1.0, 1.0))
		if d.length_squared() < 0.01:
			d = Vector3.UP
		var org := d.normalized() * r * rng.randf_range(0.65, 1.15)
		var to := axis * rng.randf_range(-half, half)
		var col := Color(rng.randf_range(0.03, 0.95) if rng.randf() < 0.1 else 0.0, rng.randf(), rng.randf(), 0.0)
		var dl := rng.randf() * maxf(dur - fly, 0.0)
		var base := vv.size()
		for s in seg + 1:
			for sd in 2:
				vv.append(org)
				nn.append_array(PackedFloat32Array([to.x - org.x, to.y - org.y, to.z - org.z, 0.0]))
				uv.append(Vector2(float(s) / float(seg), float(sd)))
				uv2.append(Vector2(dl, fly))
				cc.append(col)
		for s in seg:
			var q := base + s * 2
			ix.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	var mesh := _spark_commit(vv, nn, uv, uv2, cc, ix)
	mesh.custom_aabb = AABB(Vector3.ONE * -r * 1.4, Vector3.ONE * r * 2.8)
	var m := _m_spark(aw_on)
	m.set_shader_parameter("mode", 1)
	m.set_shader_parameter("trail", 0.3)
	m.set_shader_parameter("width", 0.02)
	var mi := _mi(mesh, m, r)
	var fk := _far_k(pos)
	# 中轴上越聚越亮的一团光，聚满那一下鼓一鼓
	var gl := _card(aw_on, 0, 1, Vector2.ONE * (0.7 + r * 0.5) * fk)
	(gl.material_override as ShaderMaterial).set_shader_parameter("hot", 0.14)
	var sh := _card(aw_on, 0, 1, Vector2.ONE * (1.6 + r * 1.2) * fk, PR_SHADE)
	(sh.material_override as ShaderMaterial).set_shader_parameter("power", 0.0)
	return _new(parent, K_FX, pos, aw_on, {"life": dur + 0.16, "els": [
		{"n": sh, "tr": [["shade", [0.0, 0.0, dur * 0.5, 0.2, dur, 0.34, dur + 0.15, 0.0]]]},
		{"n": mi, "tr": []},
		{"n": gl, "tr": [["power", [0.0, 0.0, dur * 0.6, 0.45, dur - 0.03, 0.8, dur, 1.5, dur + 0.15, 0.0]], ["scale", [0.0, 0.4, dur, 1.0, dur + 0.15, 1.5]]]}]})


static func glow_card(size: float, col: Color, strength := 1.0) -> MeshInstance3D:
	var mi := _card(false, 0, 1, Vector2.ONE * size)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("light", col)
	m.set_shader_parameter("core", col.lerp(Color.WHITE, 0.7))
	m.set_shader_parameter("power", strength)
	m.set_shader_parameter("hot", 0.12)
	return mi


static func _mat_cache(key: String) -> Material:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	return null


static func _mat_keep(key: String, m: Material) -> Material:
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


## 实心网格用的过曝白（不受光；桌面档亮度超过 1，会被泛光带出一圈光晕）
static func mat_core(aw_on := false) -> Material:
	var key := "lzv_mcore_%d" % int(aw_on)
	var got := _mat_cache(key)
	if got != null:
		return got
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := P.core(aw_on)
	m.albedo_color = Color(c.r * 1.5, c.g * 1.5, c.b * 1.5)
	m.disable_fog = true
	m.disable_receive_shadows = true
	return _mat_keep(key, m)


## 外壳 / 带子用的加色柔光（不写深度、双面）；垫在 mat_core 的网格外面放大一圈当辉光
static func mat_glow(aw_on := false) -> Material:
	var key := "lzv_mglow_%d" % int(aw_on)
	var got := _mat_cache(key)
	if got != null:
		return got
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var c := P.glow(aw_on)
	m.albedo_color = Color(c.r, c.g, c.b, 0.32)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_fog = true
	m.render_priority = PR_GLOW
	return _mat_keep(key, m)


## 方片（QuadMesh）/ CPUParticles3D 用的灰色烟团：朝镜头；粒子用的话 duplicate() 后把 bb 设成 2
static func mat_smoke(aw_on := false) -> Material:
	var key := "lzv_msmoke_%d" % int(aw_on)
	var got := _mat_cache(key)
	if got != null:
		return got
	var m := _m_soft(aw_on, 3, 1, PR_SMOKE)
	var sc := P.smoke(aw_on)
	m.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, 0.5))
	m.set_shader_parameter("power", 0.0)
	return _mat_keep(key, m)


# ───────────────────────── 天雷 ─────────────────────────

static func strike(parent: Node, pos: Vector3, radius: float, aw_on := false, opts := {}) -> Node3D:
	var c := opts.duplicate()
	c["radius"] = maxf(radius, 0.3)
	return _new(parent, K_STRIKE, pos, aw_on, c)


func _strike_start() -> void:
	var r := float(cfg["radius"])
	var h := float(cfg.get("height", 8.0))
	var lead := maxf(float(cfg.get("lead", 0.14)), 0.0)
	var big: int = int(cfg["big"]) if cfg.has("big") else (0 if r < 2.0 else (1 if r < 4.6 else 2))
	cfg["_big"] = big
	cfg["_lead"] = lead
	cfg["_h"] = h
	_life = lead + 1.5
	_stage = 0
	var sc := _scol(aw, 0.9)
	if bool(cfg.get("cloud", true)):
		# 上空的旋涡云烟：平躺的极坐标烟片（两层反着慢转，中间有个被雷打穿的亮口子）
		var cr := clampf(r * 1.3 + 2.5, 3.5, 10.0)
		for i in (1 if Vfx.lite else 2):
			var cl := _card(aw, 2, 0, Vector2(cr * 2.5, cr * 1.75) * (1.0 if i == 0 else 0.74), PR_SMOKE - 1, true)
			var cm := cl.material_override as ShaderMaterial
			cm.set_shader_parameter("smoke", Color(sc.r, sc.g, sc.b, 0.8 if i == 0 else 0.6))
			cm.set_shader_parameter("hot", 0.0)
			cm.set_shader_parameter("rays", 0.0)
			cm.set_shader_parameter("torn", 0.9 if i == 0 else 0.75)
			cm.set_shader_parameter("seed", _rng.randf())
			var p0 := Vector4(0.46 if i == 0 else 0.36, 0.34, 1.5 if i == 0 else -1.1, 2.0)
			cm.set_shader_parameter("p0", p0)
			cl.position = Vector3(cr * 0.12 * (1.0 if i == 0 else -1.0), h + 0.4 * float(i), 0.0)
			var e := _el(cl, [["erode", [0.0, 1.0, maxf(lead, 0.1), 0.18, lead + 0.5, 0.3, lead + 1.3, 1.0]],
					["power", [0.0, 0.0, maxf(lead - 0.02, 0.0), 0.1, lead, 1.1, lead + 0.12, 0.5, lead + 0.4, 0.0]],
					["spin", [0.0, 0.0, lead + 1.4, (1.2 if i == 0 else -0.9)]], ["scale", [0.0, 0.8, lead + 1.3, 1.12]]])
			e["p0"] = p0
	if lead > 0.0:
		# 预闪：一道从云里垂下来的细光束（直的，带一丝光谱边），主雷落下那一下跟着鼓亮成光柱
		var rb := Rb.new()
		var pts := PackedVector3Array()
		for i in 9:
			pts.append(Vector3(0.0, h * (1.0 - float(i) / 8.0), 0.0))
		rb.strip(pts, L_GLOW, 0.3 + r * 0.05, 0.3, 1.0, 1)
		rb.strip(pts, L_CORE, 0.08, 0.3, 1.0, 1)
		var bm := ArrayMesh.new()
		rb.commit(bm)
		var m := _m_arc(aw)
		m.set_shader_parameter("fringe", 1.0)
		m.set_shader_parameter("shade", 0.0)
		m.set_shader_parameter("beads", 0.2)
		m.set_shader_parameter("flow", 6.0)
		var mi := _mi(bm, m, h)
		_el(mi, [["reveal", [0.0, 0.0, lead * 0.75, 1.0]], ["power", [0.0, 0.25, lead * 0.6, 0.6, lead, 1.6, lead + 0.1, 0.7, lead + 0.3, 0.0]],
				["glow_k", [0.0, 0.25, lead, 0.5, lead + 0.02, 1.0, lead + 0.35, 0.0]], ["wk", [0.0, 0.7, lead, 1.0, lead + 0.03, 1.5, lead + 0.3, 0.6]]], 0.0, lead + 0.31)
	if lead <= 0.0:
		_strike_hit()


func _strike_tick() -> void:
	if _stage == 0 and _t >= float(cfg["_lead"]):
		_strike_hit()


func _strike_hit() -> void:
	_stage = 1
	var r := float(cfg["radius"])
	var h := float(cfg["_h"])
	var big := int(cfg["_big"])
	var par: Node = get_parent()
	var top := global_position + Vector3(0.0, h, 0.0)
	var w: float = [0.036, 0.044, 0.054][big]
	var gk: float = [0.75, 0.85, 1.0][big]
	bolt(par, top, global_position, aw, {"width": w, "glow": gk, "forks": 2 + big, "rough": 0.035, "amp": 0.9 + 0.3 * float(big), "life": 0.38 + 0.04 * float(big),
			"ends": 0, "shade": 0.55, "taper": 0})
	if big >= 1:
		var off := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized() * r * 0.3
		bolt(par, top + off * 0.5, global_position + off, aw, {"width": w * 0.6, "glow": gk * 0.6, "forks": 1, "rough": 0.05, "life": 0.3, "ends": 0, "shade": 0.2, "flashes": 2})
	var sz: float = [1.0, 1.25, 1.5][big] * maxf(r, 0.8) * 0.75
	impact(par, global_position, Vector3.UP, sz, aw, {"ground": true, "sparks": [56, 100, 150][big], "post": false, "flare": false})
	# 火花雨：再补一撮又高又直的 + 一撮贴地往两边扫的
	sparks(par, global_position + Vector3(0.0, 0.1, 0.0), Vector3.UP, [26, 46, 70][big], aw, {"spread": 30.0, "speed": 17.0 + 4.0 * float(big), "life": 1.05, "r0": r * 0.12, "trail": 0.17})
	sparks(par, global_position + Vector3(0.0, 0.15, 0.0), Vector3.UP, [16, 28, 44][big], aw, {"spread": 88.0, "speed": 12.0 + 3.0 * float(big), "life": 0.6, "r0": r * 0.2, "grav": 6.0})
	# 贴地横向铺开的一长条过曝白光（ref1 落点两侧那一片）
	var band := _card(aw, 0, 1, Vector2(sz * 3.4, sz * 0.42) * _far_k(global_position))
	var bm := band.material_override as ShaderMaterial
	bm.set_shader_parameter("hot", 0.06)
	bm.set_shader_parameter("torn", 1.0)
	bm.set_shader_parameter("seed", _rng.randf())
	bm.set_shader_parameter("aspect", Vector2(1.0, 1.2))
	bm.set_shader_parameter("floor_y", global_position.y - 0.02)
	bm.set_shader_parameter("floor_soft", 0.1)
	band.position = Vector3(0.0, sz * 0.07, 0.0)
	_new(par, K_FX, global_position, aw, {"life": 0.34, "els": [{"n": band, "tr": [["power", [0.0, 1.1, 0.05, 0.9, 0.12, 0.4, 0.3, 0.0]], ["sx", [0.0, 0.3, 0.06, 1.0, 0.3, 1.2]]]}]})
	if big >= 1:
		flare(global_position + Vector3(0.0, 0.4, 0.0), 0.4 if big == 1 else 0.7, aw, 0.09)
		if bool(cfg.get("post", true)):
			_post("pulse", [global_position, 0.5 if big == 1 else 1.0, {}])
			_post("dim", [0.3 if big == 1 else 0.5, 0.32, {}])


# ───────────────────────── 光液环 ─────────────────────────

static func ring(parent: Node, pos: Vector3, dir: Vector3, radius: float, aw_on := false, opts := {}) -> Node3D:
	var c := opts.duplicate()
	c["radius"] = maxf(radius, 0.2)
	var n := _new(parent, K_RING, pos, aw_on, c, _basis_z(dir))
	if n != null and bool(opts.get("flare", true)) and radius >= 1.2:
		flare(pos, clampf(0.3 + radius * 0.14, 0.35, 1.0), aw_on, 0.1)
	return n


## 一股光液：一段带点椭圆、带点螺旋、带点出平面起伏的弧（环面 = 本地 XY）
static func _ring_strand(r: float, a0: float, span: float, ecc: float, spiral: float, wob: float, tilt: Basis, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n:
		var k := float(i) / float(n - 1)
		var a := a0 + span * k
		var rr := r * (1.0 + ecc * cos(a * 1.0 + a0 * 2.0)) * (1.0 + spiral * (k - 0.5))
		pts.append(tilt * Vector3(cos(a) * rr, sin(a) * rr, wob * sin(a * 2.0 + a0 * 3.0)))
	return pts


func _ring_start() -> void:
	var total := float(cfg.get("life", 0.44))
	if Vfx.lite:
		total *= 0.9
	_life = total
	var thick := float(cfg.get("thick", 1.0))
	var a0 := _rng.randf() * TAU
	var rb := Rb.new()
	# [半径, 起始角, 跨度, 椭圆, 螺旋, 起伏, 倾角, 粗细, 亮度]：一股粗的主环（首尾错开一截，像一笔甩出来的）+ 两股细一些的 + 几根贴着走的细丝
	var strands := [
		[1.0, a0, TAU * 1.16, 0.08, 0.2, 0.06, 0.0, 0.2, 1.0],
		[0.84, a0 + 2.4, TAU * 0.8, 0.08, -0.3, 0.08, 0.17, 0.12, 0.95],
		[1.1, a0 + 4.3, TAU * 0.6, 0.05, 0.32, 0.06, -0.14, 0.075, 0.9],
	]
	if Vfx.lite:
		strands.resize(2)
	for i in (3 if Vfx.lite else 6):
		strands.append([_rng.randf_range(0.8, 1.2), _rng.randf() * TAU, TAU * _rng.randf_range(0.22, 0.6), 0.03, _rng.randf_range(-0.16, 0.16), 0.05,
				_rng.randf_range(-0.16, 0.16), _rng.randf_range(0.014, 0.03), 0.9])
	var paths: Array = []
	var si := 0
	for s: Array in strands:
		var tilt := Basis(Vector3(cos(a0 + float(si) * 2.1), sin(a0 + float(si) * 2.1), 0.0), float(s[6]))
		paths.append(_ring_strand(float(s[0]), float(s[1]), float(s[2]), float(s[3]), float(s[4]), float(s[5]), tilt, 56 if si == 0 else (40 if si < 3 else 24)))
		si += 1
	# 先压暗、再辉光、最后是光液本体
	rb.strip(paths[0], L_SHADE, 1.0, 0.1, 1.0, 3)
	for i in paths.size():
		rb.strip(paths[i], L_GLOW, float(strands[i][7]) * 2.3 + 0.06, 0.2 + 0.31 * float(i), float(strands[i][8]) * (0.8 if i < 3 else 0.45), 3, 0.0, 1.0, PackedFloat32Array(), false, 0.16,
				0.8 if i < 3 else 0.0)
	# 主环和第二股后面拖两道越来越淡的残影（转动的拖尾）
	for i in mini(2, paths.size()):
		for lag in (1 if Vfx.lite else 2):
			var rot := Basis(Vector3.BACK, -0.22 * float(lag + 1))
			var ghost := PackedVector3Array()
			for q: Vector3 in (paths[i] as PackedVector3Array):
				ghost.append(rot * q * (1.0 + 0.03 * float(lag + 1)))
			rb.strip(ghost, L_GLOW, float(strands[i][7]) * 2.2, 0.55 + 0.1 * float(lag), 0.42 - 0.14 * float(lag), 3, 0.0, 1.0, PackedFloat32Array(), false, 0.35)
	# 外面两段更淡的同心残影弧（只有辉光）
	rb.strip(_ring_strand(1.5, a0 + 1.0, TAU * 0.3, 0.0, 0.0, 0.0, Basis.IDENTITY, 16), L_GLOW, 0.14, 0.77, 0.4, 3)
	rb.strip(_ring_strand(1.9, a0 + 3.6, TAU * 0.22, 0.0, 0.0, 0.0, Basis.IDENTITY, 12), L_GLOW, 0.1, 0.91, 0.28, 3)
	for i in paths.size():
		rb.strip(paths[i], L_CORE, float(strands[i][7]), 0.2 + 0.31 * float(i), float(strands[i][8]), 3, 0.0, 1.0, PackedFloat32Array(), false, 0.12 if i < 3 else 0.45,
				0.8 if i < 3 else 0.0)
	_mesh = ArrayMesh.new()
	rb.commit(_mesh)
	_mat = _m_arc(aw)
	_mat.set_shader_parameter("liquid", 1.0)
	_mat.set_shader_parameter("flow", 3.0)
	_mat.set_shader_parameter("fringe", 1.0)
	_mat.set_shader_parameter("soft", 0.08)
	var mi := _mi(_mesh, _mat, 6.0)
	add_child(mi)
	cfg["_mi"] = mi
	cfg["_thick"] = thick
	var r := float(cfg["radius"])
	var fk := _far_k(global_position)
	if bool(cfg.get("warp", true)):
		var lm := ShaderMaterial.new()
		lm.shader = SH_LENS
		lm.render_priority = PR_LENS
		lm.set_shader_parameter("noise_tex", TEX_NOISE)
		lm.set_shader_parameter("tint", _gcol(aw))
		lm.set_shader_parameter("power", 0.0)
		var lq := _mi(_quad(), lm, r * 2.0)
		lq.scale = Vector3.ONE * 2.0 / 0.72
		add_child(lq)
		cfg["_lens"] = lm
		cfg["_lq"] = lq
	# 环心的过曝白点 + 压暗
	var sh := _card(aw, 0, 1, Vector2.ONE * r * 4.4 * fk, PR_SHADE)
	(sh.material_override as ShaderMaterial).set_shader_parameter("power", 0.0)
	_el(sh, [["shade", [0.0, 0.0, 0.04, 0.3, total * 0.5, 0.26, total, 0.0]]])
	var hot := _card(aw, 0, 1, Vector2.ONE * r * 1.1 * fk)
	(hot.material_override as ShaderMaterial).set_shader_parameter("hot", 0.2)
	_el(hot, [["power", [0.0, 1.5, 0.04, 0.8, 0.1, 0.2, total * 0.4, 0.0]], ["scale", [0.0, 0.5, 0.08, 0.9, total, 1.2]]], 0.0, total * 0.42)
	if bool(cfg.get("drops", true)):
		# 甩出去的光滴：沿环面往外迸的几颗
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = _rng.randi()
		var m := _m_spark(aw)
		m.set_shader_parameter("gravity", Vector3(0.0, -5.0, 0.0))
		m.set_shader_parameter("drag", 2.4)
		m.set_shader_parameter("trail", 0.07)
		m.set_shader_parameter("width", 0.03)
		var sm := _spark_mesh(_cnt(16), global_basis.z, 180.0, r * 2.5, r * 8.0, 0.25, 0.5, 0.06, r * 0.25, 0.2, rng2, 0.85)
		var smi := _mi(sm, m, r * 3.0)
		smi.top_level = true
		add_child(smi)
		smi.global_transform = Transform3D(Basis.IDENTITY, global_position)
		_els.append({"n": smi, "m": m, "tr": [], "on": 0.0, "off": -1.0, "s": Vector3.ONE})
	_ring_tick(0.0)


func _ring_tick(dt: float) -> void:
	var total := _life
	var r := float(cfg["radius"])
	var g0 := clampf(float(cfg.get("grow", 0.3)), 0.05, 1.0)
	var k := clampf(_t / (total * 0.5), 0.0, 1.0)
	var e := 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)
	var sc := r * (lerpf(g0, 1.0, e) + 0.1 * clampf(_t / total, 0.0, 1.0))
	var mi: MeshInstance3D = cfg["_mi"]
	mi.scale = Vector3.ONE * sc
	mi.rotate_object_local(Vector3.BACK, dt * lerpf(7.0, 1.2, clampf(_t / (total * 0.6), 0.0, 1.0)))
	var thick := float(cfg["_thick"])
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("wk", sc * thick * _key([0.0, 1.35, 0.1, 1.0, total * 0.6, 0.8, total, 0.35], _t))
	_mat.set_shader_parameter("reveal", _key([0.0, 0.15, 0.07, 1.0], _t))
	_mat.set_shader_parameter("tail", _key([0.0, 0.0, total * 0.55, 0.0, total, 0.6], _t))
	_mat.set_shader_parameter("fade", _key([0.0, 1.0, total * 0.5, 1.0, total, 0.0], _t))
	_mat.set_shader_parameter("power", _key([0.0, 2.0, 0.06, 1.5, 0.16, 1.0, total, 0.8], _t))
	_mat.set_shader_parameter("glow_k", _key([0.0, 1.3, 0.1, 0.75, total * 0.6, 0.5, total, 0.0], _t))
	_mat.set_shader_parameter("shade", _key([0.0, 0.0, 0.04, 0.62, total * 0.6, 0.5, total, 0.0], _t))
	if cfg.has("_lens"):
		var lm: ShaderMaterial = cfg["_lens"]
		var lq: MeshInstance3D = cfg["_lq"]
		lq.scale = Vector3.ONE * sc * 2.0 / 0.72
		lm.set_shader_parameter("t", _t)
		lm.set_shader_parameter("power", _key([0.0, 0.0, 0.04, 1.0, total * 0.5, 0.85, total * 0.92, 0.0], _t))
		lm.set_shader_parameter("strength", (0.12 if Vfx.lite else 0.2) * _key([0.0, 1.4, 0.12, 1.0, total, 0.5], _t))


# ───────────────────────── 横向镜头光斑 ─────────────────────────

static func flare(pos: Vector3, strength := 1.0, aw_on := false, life := 0.1) -> void:
	if not ok():
		return
	if _post("streak", [pos, strength, aw_on, life]):
		return
	_new(null, K_FLARE, pos, aw_on, {"k": strength, "life": life})


func _flare_start() -> void:
	var total := maxf(float(cfg.get("life", 0.1)), 0.04)
	_life = total + 0.1
	var c := _card(aw, 1, 0, Vector2.ONE, PR_FLARE)
	var m := c.material_override as ShaderMaterial
	if aw:
		m.set_shader_parameter("core", Color(1.0, 0.92, 0.74))
	else:
		m.set_shader_parameter("core", Color(1.0, 0.95, 0.84))
	var k := clampf(float(cfg.get("k", 1.0)), 0.1, 2.0)
	_el(c, [["power", [0.0, 0.0, 0.025, 1.15 * (0.55 + 0.45 * k), total, 0.8 * (0.55 + 0.45 * k), total + 0.1, 0.0]], ["sx", [0.0, 0.35, 0.04, 1.0, total + 0.1, 1.15]]])
	c.top_level = true
	_flare_tick()


## 贴着镜头摆（离镜头 2 米、朝向跟镜头一样），横着穿过亮点在屏幕上的位置
func _flare_tick() -> void:
	if _els.is_empty():
		return
	var c: Node3D = (_els[0] as Dictionary)["n"]
	var cam := _cam()
	if cam == null or cam.is_position_behind(global_position):
		c.visible = false
		(_els[0] as Dictionary)["off"] = 0.0
		return
	var k := clampf(float(cfg.get("k", 1.0)), 0.1, 2.0)
	var d := (global_position - cam.global_position).normalized()
	var fwd := -cam.global_basis.z
	var depth := 2.0
	var p := cam.global_position + d * (depth / maxf(d.dot(fwd), 0.2))
	var half_h := depth * tan(deg_to_rad(cam.fov) * 0.5)
	var vp := cam.get_viewport().get_visible_rect().size
	var half_w := half_h * vp.x / maxf(vp.y, 1.0)
	# 亮点离镜头远了，横线跟着短（不然远处一个小落点拖一条横贯全屏的线）
	var w := half_w * 2.0 * (0.8 + 0.6 * k) * clampf(10.0 / maxf(cam.global_position.distance_to(global_position), 0.1), 0.3, 1.0)
	(_els[0] as Dictionary)["s"] = Vector3(w, w * 0.12, 1.0)
	c.global_transform = Transform3D(cam.global_basis.orthonormalized() * Basis.from_scale(Vector3(w, w * 0.12, 1.0)), p)


# ───────────────────────── 预警圈 ─────────────────────────

static func warn(parent: Node, pos: Vector3, radius: float, sec: float, aw_on := false) -> Node3D:
	return _new(parent, K_WARN, pos + Vector3(0.0, 0.06, 0.0), aw_on, {"radius": maxf(radius, 0.3), "sec": sec})


static func _circle(r: float, n: int, a0 := 0.0, span := TAU) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n:
		var a := a0 + span * float(i) / float(n - 1)
		pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	return pts


func _warn_start() -> void:
	var r := float(cfg["radius"])
	var sec := float(cfg["sec"])
	_life = sec + 0.16 if sec > 0.0 else -1.0
	var seg := clampi(int(r * 14.0), 40, 96)
	# 外圈：细白线 + 贴身的柔光 + 压暗（白地上靠这圈暗读出来）
	var rb := Rb.new()
	var circ := _circle(r, seg)
	rb.strip(circ, L_SHADE, 0.55, 0.2, 1.0, 0, 0.0, 1.0, PackedFloat32Array(), true)
	rb.strip(circ, L_GLOW, 0.26, 0.2, 1.0, 0, 0.0, 1.0, PackedFloat32Array(), true)
	rb.strip(circ, L_CORE, 0.13, 0.2, 1.0, 0, 0.0, 1.0, PackedFloat32Array(), true)
	var m0 := ArrayMesh.new()
	rb.commit(m0)
	var mat0 := _m_arc(aw)
	mat0.set_shader_parameter("shade", 0.74)
	mat0.set_shader_parameter("glow_k", 0.7)
	mat0.set_shader_parameter("beads", 0.18)
	mat0.set_shader_parameter("flow", 0.8)
	var keys_p: Array = [0.0, 0.0, 0.1, 0.95]
	if sec > 0.0:
		keys_p = [0.0, 0.0, 0.1, 0.95, maxf(sec - 0.04, 0.11), 0.95, sec, 1.7, sec + 0.15, 0.0]
	_el(_mi(m0, mat0, r), [["reveal", [0.0, 0.0, 0.14, 1.0]], ["power", keys_p], ["shade", [0.0, 0.0, 0.1, 0.74, maxf(sec, 0.12), 0.74, maxf(sec, 0.12) + 0.15, 0.0]]])
	# 内圈倒计时：往里收
	var rb1 := Rb.new()
	rb1.strip(circ, L_SHADE, 0.36, 0.5, 1.0, 0, 0.0, 1.0, PackedFloat32Array(), true)
	rb1.strip(circ, L_GLOW, 0.16, 0.5, 0.8, 0, 0.0, 1.0, PackedFloat32Array(), true)
	rb1.strip(circ, L_CORE, 0.09, 0.5, 0.8, 0, 0.0, 1.0, PackedFloat32Array(), true)
	var m1 := ArrayMesh.new()
	rb1.commit(m1)
	var mat1 := _m_arc(aw)
	mat1.set_shader_parameter("shade", 0.5)
	mat1.set_shader_parameter("glow_k", 0.5)
	mat1.set_shader_parameter("power", 0.7)
	mat1.set_shader_parameter("beads", 0.1)
	var inner := _mi(m1, mat1, r)
	add_child(inner)
	cfg["_inner"] = inner
	cfg["_inner_m"] = mat1
	# 四段慢转的刻度弧（圈外一点）
	var rb2 := Rb.new()
	for i in 4:
		var arc := _circle(r * 1.09, 9, TAU * 0.25 * float(i), TAU * 0.07)
		rb2.strip(arc, L_SHADE, 0.3, 0.7, 1.0, 3)
		rb2.strip(arc, L_CORE, 0.12, 0.7, 0.9, 3)
	var m2 := ArrayMesh.new()
	rb2.commit(m2)
	var mat2 := _m_arc(aw)
	mat2.set_shader_parameter("shade", 0.6)
	mat2.set_shader_parameter("beads", 0.0)
	var ticks := _mi(m2, mat2, r)
	_el(ticks, [["power", keys_p]])
	cfg["_ticks"] = ticks
	# 圈里一片很淡的压暗 + 微光（范围读得出来，不抢戏）
	var disc := _card(aw, 0, 0, Vector2.ONE * r * 2.5, PR_SHADE, true)
	var dm := disc.material_override as ShaderMaterial
	dm.set_shader_parameter("hot", 0.0)
	_el(disc, [["shade", [0.0, 0.0, 0.15, 0.2, maxf(sec, 0.16), 0.24, maxf(sec, 0.16) + 0.15, 0.0]], ["power", [0.0, 0.0, 0.15, 0.07, maxf(sec, 0.16), 0.14, maxf(sec, 0.16) + 0.12, 0.0]]])
	_warn_tick(0.0)


func _warn_tick(dt: float) -> void:
	var sec := float(cfg["sec"])
	var inner: MeshInstance3D = cfg["_inner"]
	var k := clampf(_t / sec, 0.0, 1.0) if sec > 0.0 else fmod(_t, 1.0)
	inner.scale = Vector3.ONE * maxf(1.0 - k, 0.02)
	var im: ShaderMaterial = cfg["_inner_m"]
	im.set_shader_parameter("t", _t)
	im.set_shader_parameter("power", 0.75 * _key([0.0, 0.0, 0.1, 1.0], _t) * (1.0 if sec <= 0.0 or _t < sec else 0.0))
	im.set_shader_parameter("shade", 0.5 * (1.0 if sec <= 0.0 or _t < sec else 0.0))
	var ticks: Node3D = cfg["_ticks"]
	ticks.rotate_y(dt * 0.9)


# ───────────────────────── 麻痹电丝 ─────────────────────────

static func para(host: Node3D, sec: float, aw_on := false, opts := {}) -> Node3D:
	if not ok() or host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var n: Node3D = (load(SELF) as GDScript).new()
	var c := opts.duplicate()
	c["sec"] = maxf(sec, 0.1)
	n.set("kind", K_PARA)
	n.set("aw", aw_on)
	n.set("cfg", c)
	host.add_child(n)
	return n


func _para_start() -> void:
	_life = float(cfg["sec"])
	position = Vector3(0.0, float(cfg.get("h", 1.7)) * 0.5, 0.0)
	_mesh = ArrayMesh.new()
	_mat = _m_arc(aw)
	_mat.set_shader_parameter("shade", 0.3)
	_mat.set_shader_parameter("beads", 0.5)
	_mat.set_shader_parameter("flow", 3.0)
	_mat.set_shader_parameter("fringe", 0.3)
	add_child(_mi(_mesh, _mat, 2.0))
	_next = 0.0
	_stage = 0
	_para_tick()


func _para_tick() -> void:
	if _t >= _next:
		# 重掷：两三道贴着身体表面窜的细电丝
		_next = _t + _rng.randf_range(0.07, 0.18)
		cfg["_at"] = _t
		var r := float(cfg.get("r", 0.45))
		var hh := float(cfg.get("h", 1.7)) * 0.5
		var rb := Rb.new()
		var arcs := 2 if Vfx.lite else _rng.randi_range(3, 4)
		var all: Array = []
		for i in arcs:
			var a0 := _rng.randf() * TAU
			var a1 := a0 + _rng.randf_range(0.7, 1.9) * (1.0 if _rng.randf() < 0.5 else -1.0)
			var y0 := _rng.randf_range(-hh, hh)
			var y1 := clampf(y0 + _rng.randf_range(-0.8, 0.8), -hh, hh)
			var pts := PackedVector3Array()
			var steps := 9
			for s in steps:
				var k := float(s) / float(steps - 1)
				var a := lerpf(a0, a1, k)
				var rr := r * (1.06 + 0.22 * sin(k * PI)) + _rng.randf_range(-0.05, 0.05)
				pts.append(Vector3(cos(a) * rr, lerpf(y0, y1, k) + _rng.randf_range(-0.07, 0.07), sin(a) * rr))
			all.append(pts)
		for pts: PackedVector3Array in all:
			rb.strip(pts, L_SHADE, 0.4, _rng.randf(), 1.0, 3)
		for pts: PackedVector3Array in all:
			rb.strip(pts, L_GLOW, 0.26, _rng.randf(), 0.9, 3)
		for pts: PackedVector3Array in all:
			rb.strip(pts, L_CORE, 0.11, _rng.randf(), 1.0, 3, 0.0, 1.0, PackedFloat32Array(), false, 0.3)
		rb.commit(_mesh)
		_stage += 1
		if _stage % 4 == 1:
			var pp: PackedVector3Array = all[0]
			sparks(null, to_global(pp[pp.size() - 1]), Vector3.UP, 4, aw,
					{"speed": 3.5, "life": 0.35, "spread": 80.0, "grav": 9.0})
	var since := _t - float(cfg.get("_at", 0.0))
	var out := clampf((_life - _t) / 0.15, 0.0, 1.0)
	var env := (0.5 + 1.1 * exp(-since / 0.05)) * out
	_mat.set_shader_parameter("power", env)
	_mat.set_shader_parameter("glow_k", (0.3 + 0.7 * exp(-since / 0.06)) * out)
	_mat.set_shader_parameter("shade", 0.48 * out)
	_mat.set_shader_parameter("t", _t)


# ───────────────────────── 拖尾 / 余辉线 / 光丝 ─────────────────────────

static func trail(node: Node3D, aw_on := false, opts := {}) -> Node3D:
	if not ok() or node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	var c := opts.duplicate()
	c["node"] = weakref(node)
	c.erase("parent")
	var par: Node = opts.get("parent", null)
	return _new(par, K_TRAIL, Vector3.ZERO, aw_on, c)


func _trail_start() -> void:
	_life = -1.0
	_ref = cfg["node"]
	_mesh = ArrayMesh.new()
	_mat = _m_arc(aw)
	var keep := float(cfg.get("keep", 0.3))
	var keep_s := float(cfg.get("keep_smoke", 0.9))
	_mat.set_shader_parameter("keep", keep)
	_mat.set_shader_parameter("keep_smoke", keep_s)
	_mat.set_shader_parameter("smoke_k", 0.5 if bool(cfg.get("smoke", true)) else 0.0)
	_mat.set_shader_parameter("shade", 0.28)
	_mat.set_shader_parameter("glow_k", float(cfg.get("glow", 1.0)))
	_mat.set_shader_parameter("power", 1.25)
	_mat.set_shader_parameter("beads", 0.3)
	_mat.set_shader_parameter("fringe", 0.3)
	var mi := _mi(_mesh, _mat, 8.0)
	add_child(mi)
	_pts = PackedVector3Array()
	_births = PackedFloat32Array()
	var tg: Node3D = _ref.get_ref()
	if tg != null:
		_pts.append(tg.global_position)
		_births.append(0.0)


func _trail_tick() -> void:
	var tg: Node3D = _ref.get_ref() if _ref != null else null
	var alive := tg != null and is_instance_valid(tg) and tg.is_inside_tree()
	var step := maxf(float(cfg.get("step", 0.5)), 0.1)
	var keep_s := float(cfg.get("keep_smoke", 0.9)) if bool(cfg.get("smoke", true)) else float(cfg.get("keep", 0.3))
	var head := Vector3.ZERO
	if alive:
		head = tg.global_position
		if _pts.is_empty():
			_pts.append(head)
			_births.append(_t)
		# 按真实位移补点：这一帧飞过了几个 step 就落几个点（时刻按比例摊）
		var last := _pts[_pts.size() - 1]
		var gap := last.distance_to(head)
		var last_b := _births[_births.size() - 1]
		var added := 0
		while gap >= step and added < 24:
			var k := step / gap
			last = last.lerp(head, k)
			last_b = lerpf(last_b, _t, k)
			_pts.append(last)
			_births.append(last_b)
			gap = last.distance_to(head)
			added += 1
	# 丢掉褪完的
	var cap := 40 if Vfx.lite else 64
	var drop := 0
	while drop < _pts.size() - 1 and (_t - _births[drop + 1] > keep_s or _pts.size() - drop > cap):
		drop += 1
	if drop > 0:
		_pts = _pts.slice(drop)
		_births = _births.slice(drop)
	if not alive and (_pts.size() < 2 or _t - _births[_births.size() - 1] > keep_s):
		queue_free()
		return
	var pts := _pts.duplicate()
	var bs := _births.duplicate()
	if alive and (pts.is_empty() or pts[pts.size() - 1].distance_to(head) > 0.02):
		pts.append(head)
		bs.append(_t)
	_mat.set_shader_parameter("t", _t)
	if pts.size() < 2:
		_mesh.clear_surfaces()
		return
	var w := float(cfg.get("width", 0.035))
	var gk := float(cfg.get("glow", 1.0))
	var rb := Rb.new()
	if not Vfx.lite:
		rb.strip(pts, L_SHADE, 1.1 * gk, 0.4, 1.0, 1, 0.0, 1.0, bs)
	if bool(cfg.get("smoke", true)):
		rb.strip(pts, L_SMOKE, 0.75 + w * 6.0, 0.4, 1.0, 0, 0.0, 1.0, bs)
	rb.strip(pts, L_GLOW, (0.42 + w * 5.0) * gk, 0.4, 1.0, 1, 0.0, 1.0, bs)
	rb.strip(pts, L_CORE, w * 4.6, 0.4, 1.0, 1, 0.0, 1.0, bs)
	rb.commit(_mesh)


static func afterglow(parent: Node, a: Vector3, b: Vector3, aw_on := false, life := 0.3) -> Node3D:
	if not ok() or a.distance_to(b) < 0.05:
		return null
	var mid := (a + b) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var len := a.distance_to(b)
	var seg := clampi(int(len * 1.2), 6, 24)
	var pts := PackedVector3Array()
	for i in seg + 1:
		var k := float(i) / float(seg)
		var w := sin(k * PI)
		pts.append(a.lerp(b, k) - mid + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 0.035 * w)
	var rb := Rb.new()
	var sd := rng.randf()
	rb.strip(pts, L_SHADE, 0.9, sd, 1.0, 3)
	rb.strip(pts, L_SMOKE, 0.7, sd, 1.0, 3)
	rb.strip(pts, L_GLOW, 0.46, sd, 1.0, 3)
	rb.strip(pts, L_CORE, 0.17, sd, 1.0, 3, 0.0, 1.0, PackedFloat32Array(), false, 0.12)
	var mesh := ArrayMesh.new()
	rb.commit(mesh)
	var m := _m_arc(aw_on)
	m.set_shader_parameter("flow", 1.5)
	m.set_shader_parameter("beads", 0.45)
	m.set_shader_parameter("fringe", 0.5)
	var lf := maxf(life, 0.06)
	var tr := [["power", [0.0, 1.5, lf * 0.25, 0.9, lf, 0.0]], ["fade", [0.0, 1.0, lf * 0.2, 1.0, lf, 0.0]], ["glow_k", [0.0, 1.2, lf, 0.0]],
			["shade", [0.0, 0.0, 0.03, 0.34, lf, 0.0]], ["smoke_k", [0.0, 0.0, lf * 0.3, 0.45, lf * 2.6, 0.0]], ["wk", [0.0, 1.2, lf, 0.7, lf * 2.6, 1.3]]]
	return _new(parent, K_FX, mid, aw_on, {"life": lf * 2.6 + 0.02, "els": [{"n": _mi(mesh, m, len * 0.5 + 2.0), "tr": tr}]})


static func streaks(parent: Node, pos: Vector3, dir: Vector3, length: float, aw_on := false, life := 0.25) -> Node3D:
	if not ok():
		return null
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var bas := _basis_z(d)
	var len := maxf(length, 1.0)
	var n := _cnt(18)
	var rb := Rb.new()
	var lines: Array = []
	for i in n:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(0.45, 1.9)
		var l := len * rng.randf_range(0.35, 0.9)
		var z0 := rng.randf_range(-0.5, 0.5) * (len - l)
		var o := bas * Vector3(cos(a) * rr, sin(a) * rr, 0.0)
		var pts := PackedVector3Array()
		for s in 5:
			pts.append(o + d * (z0 + l * (float(s) / 4.0 - 0.5)))
		lines.append([pts, rng.randf(), rng.randf_range(0.0, 0.35), rng.randf_range(0.5, 1.0)])
	for ln: Array in lines:
		rb.strip(ln[0], L_GLOW, 0.2, float(ln[1]), 0.5 * float(ln[3]), 3, float(ln[2]) + 0.65, float(ln[2]), PackedFloat32Array(), false, 0.35)
	for ln: Array in lines:
		rb.strip(ln[0], L_CORE, 0.075 + 0.06 * float(ln[3]), float(ln[1]), float(ln[3]), 3, float(ln[2]) + 0.65, float(ln[2]), PackedFloat32Array(), false, 0.35)
	var mesh := ArrayMesh.new()
	rb.commit(mesh)
	var m := _m_arc(aw_on)
	m.set_shader_parameter("shade", 0.0)
	m.set_shader_parameter("beads", 0.25)
	m.set_shader_parameter("soft", 0.25)
	m.set_shader_parameter("flow", 8.0)
	var lf := maxf(life, 0.06)
	# 一个亮窗顺着 dir 掠过去：每根光丝在窗里的那一截才亮
	var tr := [["reveal", [0.0, 0.2, lf, 1.5]], ["tail", [0.0, -0.4, lf, 1.0]], ["power", [0.0, 1.5, lf * 0.5, 1.1, lf, 0.5]], ["glow_k", [0.0, 1.0, lf, 0.3]]]
	return _new(parent, K_FX, pos, aw_on, {"life": lf, "els": [{"n": _mi(mesh, m, len), "tr": tr}]})


# ───────────────────────── 预热 ─────────────────────────

## 每个着色器 × 会换出不同变体的用法各一份（没挂父节点；kit 的 warm_nodes 转交给 HeroFx 摆到镜头前画一帧）
static func warm_nodes() -> Array:
	var out: Array = []
	var rb := Rb.new()
	var pts := PackedVector3Array([Vector3(-0.3, 0.0, 0.0), Vector3(0.0, 0.1, 0.0), Vector3(0.3, 0.0, 0.0)])
	rb.strip(pts, L_SHADE, 0.3, 0.1, 1.0)
	rb.strip(pts, L_GLOW, 0.2, 0.1, 1.0)
	rb.strip(pts, L_CORE, 0.1, 0.1, 1.0)
	rb.strip(pts, L_SMOKE, 0.2, 0.1, 1.0)
	var am := ArrayMesh.new()
	rb.commit(am)
	out.append(_mi(am, _m_arc(false)))
	for mode: int in [0, 3]:
		var c := _card(false, mode, 1, Vector2.ONE * 0.4)
		(c.material_override as ShaderMaterial).set_shader_parameter("smoke", Color(0.4, 0.4, 0.4, 0.4))
		out.append(c)
	# 粒子（MultiMesh）是另一个变体
	var pm := _m_soft(false, 3, 2, PR_SMOKE)
	pm.set_shader_parameter("smoke", Color(0.4, 0.4, 0.4, 0.4))
	var p := _puffs(2, 0.6, 0.3, 1.5, pm)
	p.one_shot = false
	out.append(p)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	out.append(_mi(_spark_mesh(4, Vector3.UP, 60.0, 0.5, 1.0, 5.0, 9.0, 0.0, 0.05, 0.5, rng), _m_spark(false)))
	var lm := ShaderMaterial.new()
	lm.shader = SH_LENS
	lm.render_priority = PR_LENS
	lm.set_shader_parameter("noise_tex", TEX_NOISE)
	lm.set_shader_parameter("power", 0.2)
	var lq := _mi(QuadMesh.new(), lm)
	lq.scale = Vector3.ONE * 0.3
	out.append(lq)
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE * 0.2
	out.append(_mi(bx, mat_core(false)))
	out.append(_mi(bx, mat_glow(false)))
	return out
