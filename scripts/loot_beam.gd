extends RefCounted
## 掉落物的品阶光效：光柱 + 脚下的法阵圈（2026-12-14，负责人：「掉落物的光柱特效不好看，优化一下光效的表现，更细腻」
## 「脚下的法阵圈也一起优化一下」）。撤离传送阵（scripts/extract_fx.gd）用的是同一套着色器的放大版（column / disc）。
## 光柱：原来（raid_pickup.gd）是两片交叉的纯色加色面片；现在一根 = 一片转向镜头的面片 + shaders/loot_beam.gdshader：
##   针一样的细芯、往上流的内光、淡淡的外晕、绕芯的能量丝、往上飘的光点、顶上散成丝絮（细节见着色器开头）。
## 法阵圈：原来是 mob_ring 那种一道粗圈 + 均匀底光；现在一张贴地面片 + shaders/loot_ring.gdshader：
##   细亮的外圈 + 发丝内线 + 慢转的刻度、断成几段反着转的内圈、内接三角 / 六芒的阵纹、被噪声搅着的光池、往外推的涟漪、星点。
## 品阶越高越讲究（光柱越高、丝多一股、多一节往上升的亮斑；圈的刻度更密、多一层阵纹），不是越高越粗越亮。
## 网格按尺寸共用、材质按「颜色 + 档位」共用（同品阶的一地掉落只有一份材质）；不逐帧更新，时间在着色器里。
## 用法：const LootBeam := preload("res://scripts/loot_beam.gd")
##   add_child(LootBeam.build(col, tier, chest, Vfx.lite))          # 光柱
##   add_child(LootBeam.ring(col, tier, chest, spokes, Vfx.lite))   # 法阵圈
##   site_beam(kind, col, lite) / site_ring(kind, col, r, done, lite)   # 搜点（raid_search.gd：五种搜点都立光柱、铺法阵）
##   streak(col) / burst(...)                                          # 掉落物飞行的拖尾 / 一下收光（拾取、落地）
## 小样：_tasks/loot_beam/lab.tscn。故意不写 class_name。

const SHADER := preload("res://shaders/loot_beam.gdshader")
const SHADER_RING := preload("res://shaders/loot_ring.gdshader")
const SHADER_ORB := preload("res://shaders/loot_orb.gdshader")
const SHADER_TRAIL := preload("res://shaders/loot_trail.gdshader")
const NZ_A := preload("res://assets/nova_fx/nv_noise_a.png")
const NZ_B := preload("res://assets/nova_fx/nv_noise_b.png")
const QUAD_W := 1.9            # 面片宽（米）：芯只有一两厘米，这是外晕的尾巴要的地方

## 单件：按品阶 [高（米）, 能量丝几股, 光点多少, 往上升的亮斑, 亮度]。
## 每件掉落都立（负责人 2026-12-14：「场景中所有的掉落物都要接入光效」）：凡品 / 灵器矮而素（一地低阶掉落不至于满屏光柱），
## 法宝阶起才高过人群、带丝带亮斑 —— 品阶靠高矮和讲究程度分
const LOOK := [
	[3.6, 0.0, 0.35, 0.0, 0.78],
	[5.2, 0.0, 0.55, 0.0, 0.88],
	[8.5, 1.0, 0.75, 0.0, 1.0],
	[10.5, 2.0, 1.0, 0.55, 1.0],
	[13.0, 2.0, 1.25, 1.0, 1.08],
]
const CHEST_H := 16.0          # 箱子：更高、粗一圈（远远地先看见箱子）
const CHEST_WIDE := 1.55
## 法阵圈：按品阶 [刻度几格, 阵纹（0 没有 / 1 三角 / 2 六芒）, 星点多少, 亮度]
const RING_LOOK := [
	[24.0, 0.0, 0.0, 0.8],
	[24.0, 0.0, 0.4, 0.86],
	[36.0, 0.0, 0.7, 0.95],
	[36.0, 1.0, 1.0, 1.0],
	[48.0, 2.0, 1.2, 1.05],
]
## 搜点（2026-12-16 负责人：「一些资源收集的点，还没有用上你新做的光效，全量接入」）：越值钱柱子越高、法阵越讲究。
## [高, 粗细, 能量丝, 光点, 亮斑, 亮度, 刻度, 阵纹, 内圈段数]；宝库是地标，老远看得见
const SITE_LOOK := {
	"jar": [7.0, 1.2, 0.0, 0.6, 0.0, 0.95, 36.0, 0.0, 0.0],
	"herb": [8.5, 1.25, 0.0, 0.9, 0.0, 1.0, 36.0, 0.0, 8.0],
	"grave": [11.0, 1.35, 1.0, 0.8, 0.0, 1.0, 48.0, 1.0, 0.0],
	"urn": [18.0, 1.7, 2.0, 1.0, 0.7, 1.05, 48.0, 2.0, 6.0],
	"vault": [70.0, 3.4, 2.0, 0.8, 1.0, 1.05, 72.0, 2.0, 8.0],
}
const SITE_DONE := Color(0.5, 0.48, 0.46)      # 搜过的法阵：灰的、只留一点线
const SITE_SEE := 130.0        # 搜点的法阵 / 矮光柱多远以外不画（米）；宝罐和宝库的柱子一直画

static var _quads := {}        # "宽|高" → QuadMesh
static var _planes := {}       # "半径" → PlaneMesh
static var _mats := {}         # 档位键 → ShaderMaterial


## 四档颜色：芯上一丝近白 / 亮 / 品阶色 / 深一档（色相往深处偏：暖色偏红、冷色偏靛，外晕才不是同一个颜色调淡）
static func palette(col: Color) -> Dictionary:
	var h := col.h
	var s := col.s
	var v := col.v
	var warm := h < 0.33 or h > 0.72
	var deep := Color.from_hsv(fposmod(h + (-0.05 if warm else 0.05), 1.0), minf(s * 1.25 + 0.12, 1.0), v * 0.8)
	var body := Color.from_hsv(h, minf(s * 1.1 + 0.04, 1.0), v)
	var hot := Color.from_hsv(fposmod(h + (0.025 if warm else -0.025), 1.0), s * 0.5, 1.0)
	var core := col.lerp(Color(1.0, 1.0, 0.97), 0.86)
	return {"c_core": core, "c_hot": hot, "c_body": body, "c_deep": deep}


## 一份材质：噪声图 + 四档颜色填好，再盖上 params
static func mat(sh: Shader, col: Color, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("nz_b", NZ_B)
	var pal := palette(col)
	for k: String in pal:
		m.set_shader_parameter(k, pal[k])
	for k2: String in params:
		m.set_shader_parameter(k2, params[k2])
	return m


static func _quad(w: float, h: float) -> QuadMesh:
	var key := "%.2f|%.2f" % [w, h]
	if not _quads.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(w, h)
		_quads[key] = q
	return _quads[key]


static func _plane(r: float) -> PlaneMesh:
	var key := "%.2f" % r
	if not _planes.has(key):
		var p := PlaneMesh.new()
		p.size = Vector2(r * 2.0, r * 2.0)
		_planes[key] = p
	return _planes[key]


# ---------- 光柱 ----------

## 掉落物的光柱（节点原点在柱子半高处：raid_pickup 落地时按「position.y > 1 的是光柱」只在横向上长出来）。
## col 品阶色，tier 品阶（0~4，传承碎片更高的按 4），chest = 箱子，lite = 手机 / 网页档（少一股丝、光点稀一点）
static func build(col: Color, tier: int, chest: bool, lite := false) -> MeshInstance3D:
	var ti := clampi(tier, 0, LOOK.size() - 1)
	var look: Array = LOOK[ti]
	var key := "beam|%s|%d|%d|%d" % [col.to_html(false), ti, int(chest), int(lite)]
	return column(col, CHEST_H if chest else float(look[0]), CHEST_WIDE if chest else 1.0, {
		"power": float(look[4]),
		"strands": minf(float(look[1]), 1.0) if lite else float(look[1]),
		"motes": float(look[2]) * (0.7 if lite else 1.0),
		"pulse": float(look[3]),
	}, key)


## 一根任意尺寸的光柱：h 高（米），wide 粗细倍数（1 = 掉落物那么细），params 直接盖到着色器上
## （strands / motes / pulse / power / tall / near_d / far_d / far_k / near_fade）。key 非空 = 材质按这个键共用
static func column(col: Color, h: float, wide: float, params := {}, key := "") -> MeshInstance3D:
	var w := QUAD_W * wide
	var m: ShaderMaterial = _mats.get(key) if key != "" else null
	if m == null:
		var p := {"size": Vector2(w, h), "wide": wide}
		p.merge(params, true)
		m = mat(SHADER, col, p)
		if key != "":
			_mats[key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = _quad(w, h)
	mi.material_override = m
	mi.position.y = h * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = w * 1.5      # 面片在顶点着色器里转向镜头、远处还放粗：包围盒放宽，别在画面边上被剔掉
	mi.set_meta("shenshi_ghost", true)  # 神识别给它描透视影子（影子网格不朝向镜头，会是一块斜着的大方片）
	return mi


# ---------- 法阵圈 ----------

## 掉落物脚下的法阵圈（贴地，节点原点离地 0.1 米）。spokes = 内圈断成几段（0 不画：箱子 6、传承碎片 8、单件 / 传承材料 0）
static func ring(col: Color, tier: int, chest: bool, spokes := 0.0, lite := false) -> MeshInstance3D:
	var ti := clampi(tier, 0, RING_LOOK.size() - 1)
	var look: Array = RING_LOOK[ti]
	var r := (1.8 if chest else 0.85) + 0.06 * float(tier)
	var key := "ring|%s|%d|%d|%d|%d" % [col.to_html(false), ti, int(chest), int(spokes), int(lite)]
	var mi := disc(col, r, {
		"power": float(look[3]) + (0.08 if chest else 0.0),
		"spokes": spokes,
		"ticks": 48.0 if chest else float(look[0]),
		"glyph": maxf(float(look[1]), 1.0) if chest else float(look[1]),
		"motes": float(look[2]) * (0.7 if lite else 1.0),
		"thin": 0.7 if chest else 1.0,
	}, key)
	mi.position.y = 0.1
	return mi


## 一张任意大小的法阵面：r 半径（米，外圈亮线在 0.86 r 处），params 直接盖到着色器上
## （power / spokes / ticks / glyph / motes / thin / spin；grain 不给就按半径算）
static func disc(col: Color, r: float, params := {}, key := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _plane(r)
	mi.material_override = _disc_mat(col, r, params, key)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("shenshi_ghost", true)
	return mi


static func _disc_mat(col: Color, r: float, params: Dictionary, key: String) -> ShaderMaterial:
	var m: ShaderMaterial = _mats.get(key) if key != "" else null
	if m == null:
		var p := {"grain": r / 0.9}
		p.merge(params, true)
		m = mat(SHADER_RING, col, p)
		if key != "":
			_mats[key] = m
	return m


# ---------- 搜点 ----------

## 搜点的光柱（kind 见 SITE_LOOK）。节点原点在柱子半高处，要整根放大用 site_beam_grow
static func site_beam(kind: String, col: Color, lite := false) -> MeshInstance3D:
	var look: Array = SITE_LOOK[kind]
	col = _site_col(col)
	var wide := float(look[1])
	var p := {
		"power": float(look[5]),
		"strands": minf(float(look[2]), 1.0) if lite else float(look[2]),
		"motes": float(look[3]) * (0.7 if lite else 1.0),
		"pulse": float(look[4]),
	}
	if kind == "vault":
		p.merge({"tall": wide, "near_d": 40.0, "far_d": 300.0, "far_k": 4.0, "near_fade": Vector2(1.2, 4.0)})
	var mi := column(col, float(look[0]), wide, p, "site|%s|%s|%d" % [kind, col.to_html(false), int(lite)])
	if kind != "vault" and kind != "urn":
		mi.visibility_range_end = SITE_SEE
	return mi


## 搜点的颜色有的很灰（坟冢 / 保险箱的灰白）：光要看得出颜色，饱和度提到够用
static func _site_col(col: Color) -> Color:
	return Color.from_hsv(col.h, maxf(col.s, 0.42), maxf(col.v, 0.92))


## 光柱从地面往上长：横向 kx 倍、竖向 ky 倍（宝库一破禁就亮成这样；1, 1 = 还原）
static func site_beam_grow(beam: MeshInstance3D, kx: float, ky: float) -> void:
	beam.scale = Vector3(kx, ky, kx)
	beam.position.y = (beam.mesh as QuadMesh).size.y * 0.5 * ky


## 搜点脚下的法阵材质（r 半径，米）；done = 搜过了：灰、暗、没有星点
static func site_ring_mat(kind: String, col: Color, r: float, done: bool, lite := false) -> ShaderMaterial:
	var look: Array = SITE_LOOK[kind]
	var c := SITE_DONE if done else _site_col(col)
	return _disc_mat(c, r, {
		"power": 0.4 if done else 0.95,
		"ticks": float(look[6]),
		"glyph": float(look[7]),
		"spokes": float(look[8]),
		"motes": 0.0 if done else (0.7 if lite else 1.0),
		"thin": clampf(1.6 / r, 0.4, 1.0),      # 大圈的线按比例收细：还是那么细的一道
		"spin": 0.15 if done else 0.7,
	}, "site_ring|%s|%s|%.2f|%d" % [kind, c.to_html(false), r, int(lite)])


static func site_ring(kind: String, col: Color, r: float, done: bool, lite := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _plane(r)
	mi.material_override = site_ring_mat(kind, col, r, done, lite)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SITE_SEE
	mi.set_meta("shenshi_ghost", true)
	return mi


# ---------- 拖尾 / 收光 ----------

## 一条直的拖尾面片（掉落物炸出来飞的那一段；同色共用一份材质）。每帧 Vfx.place_streak 摆：
## 着色器里 UV.x 0 是头、1 是尾，所以 dir 传「往后」的方向。挂在 Vfx.root 下，用的人自己释放
static func streak(col: Color) -> MeshInstance3D:
	var key := "streak|%s" % col.to_html(false)
	if not _mats.has(key):
		_mats[key] = mat(SHADER_TRAIL, col, {"seed": 0.37})
	var mi := MeshInstance3D.new()
	mi.mesh = _quad(1.0, 1.0)
	mi.material_override = _mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("shenshi_ghost", true)
	Vfx.root.add_child(mi)
	return mi


## 一张正对镜头的光效面片（loot_orb.gdshader：节点缩放 = 直径）
static func billboard(m: ShaderMaterial, pos: Vector3, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad(1.0, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 3.0      # 面片在顶点着色器里转向镜头（还可能往镜头拉近）：包围盒放宽
	mi.set_meta("shenshi_ghost", true)
	Vfx.root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size
	return mi


## 一下收光：size 米（直径）、dur 秒；inward = 往里收（入体），否则往外撑开（起飞 / 落地）；pull = 往镜头拉近几米
static func burst(pos: Vector3, col: Color, size: float, dur: float, inward := false, pull := 0.0, seed_v := 0.0) -> void:
	var m := mat(SHADER_ORB, col, {"mode": 1.0, "k": 0.0, "inward": 1.0 if inward else 0.0, "pull": pull, "seed": seed_v})
	var mi := billboard(m, pos, size)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/k", 1.0, dur)
	tw.tween_callback(mi.queue_free)
