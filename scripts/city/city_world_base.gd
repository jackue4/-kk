extends Node3D
## 涩谷城市世界的第 1 层（共 3 层，对外只用 city_world.gd）：常量、成员变量、内部类和静态小工具。
## PF-55e：city_world.gd 原来是 3,600 多行的单个脚本，第一次编译 180–220 ms，进涩谷黑场里切不开，所以按继承链拆开：
##   city_world_base.gd → city_world_scene.gd → city_world.gd
## 每个脚本单独编译，进图时在黑幕里按 main.gd 的 ENTRY_PRELOAD 分帧预读（父脚本在前）。
## 2026-12-12：楼的破坏只走 DK（city_dk.gd / scripts/destruct_kit/），老的 0.5 米体素破坏连同 --city-old-destruct 整个删掉，
## 原来的第 3、4 层（city_world_collapse / city_world_blast）随之删除。
## 规则：下层不能调上层的方法（编译期找不到）；新加的成员变量、常量、内部类一律放这一层，方法按用途放进对应一层。
## 故意不写 class_name。

const CityData := preload("res://scripts/city/city_data.gd")
const Debris := preload("res://scripts/city/city_debris.gd")
const Quality := preload("res://scripts/quality.gd")
const Props := preload("res://scripts/city/city_props.gd")
# 只在涩谷进图时绘制新变体，避免增加主城预热。
const Warm := preload("res://scripts/warmup.gd")
const SH_BLDG := preload("res://shaders/city/city_bldg.gdshader")
const SH_GROUND := preload("res://shaders/city/city_ground.gdshader")
const DkWorld := preload("res://scripts/destruct_kit/dk_world.gd")

## 瓦砾可踩高度清除（DK 坍塌演出的瓦砾堆沉没后，city_dk 调 rubble_clear 排队）每帧最多花的时间
const RUBBLE_BUDGET_US := 1_000

var d: CityData
var mobile := false
var target: Node3D             # 主角（镜头）：碎块 / 远近用
var mat_bldg: ShaderMaterial   # 楼体材质（city_bldg.gdshader）
var mat_ground: ShaderMaterial
var cut := PackedFloat32Array()        # 每栋楼的截断高（碰撞用，DK 坍塌时由 city_dk 同步），初值很大
var debris: Debris
var props: Props

var _bdata_img: Image
var _bdata_tex: ImageTexture
var _rubble := PackedFloat32Array()     # 核心 ±576 米、1 米一格：瓦砾顶的世界高（没有 = -1000）。PF-100 起只在 --pf100-baseline 时用
var _rb_n := 1152
## PF-100 瓦砾稀疏格：整张 1152² 的 float32 表常驻 5.3 MB，但只有塌过楼的地方才有瓦砾。改成 32 米一块、按需分配：
## _rb_idx 记每块在 _rb_pool 里的起点（-1 = 没分配，整块都是 -1000），_rb_pool 把分配过的块首尾相接放在一起。
## 用一整条 Packed 数组而不是「Array 里放一块块 Packed 数组」：查询全程是类型化的 Packed 下标（热路径，落地 / 行走每帧都调），
## 写的时候也不会触发 Packed 数组的写时复制。块里存的仍是 float32，和原表逐格同值（比较、取值都和原来一样经过 float32）。
## 清瓦砾时块不回收（避免同一处反复塌、反复分配），只是不再新分配；关卡退出时世界节点整个释放，块表跟着没了。
const RB_SH := 5               # 块边长 2^5 = 32 米
const RB_MASK := 31
const RB_CELLS := 1024         # 一块 32×32 格
var _rb_sparse := true         # false = 旧写法（整张表）；setup 里按 --pf100-baseline 定
var _rb_bw := 36               # 一行几块（_rb_n / 32）
var _rb_idx := PackedInt32Array()       # 块号 → 起点（格数）；-1 = 没分配
var _rb_pool := PackedFloat32Array()    # 已分配的块，每块 RB_CELLS 格，行优先（格内下标 (i & 31) + (j & 31) * 32）
var _rb_blank := PackedFloat32Array()   # 一块全 -1000 的模板：新分配时整块拷进去
var _rubble_jobs: Array[Dictionary] = []   # 清瓦砾任务 {b, box, row}：按行分帧把这栋楼占地一圈的可踩高度写回 -1000
var _elev: Array = []          # 高架：[a(Vector2), b, 半宽, 顶, 底]
var _elev_hash := {}           # 16 米格 → [下标]
var _tiles_core: Array = []    # [{mi, data}]
# 镜像有独立上限，防止重复渲染成本随拆城累加。
const MIRROR_FOG_M := 1500.0
## PF-52d：镜像象限按镜头距离挂载 / 换远景材质，判定半径 1500 米、滞回 16 米。原来镜头只要有一丁点移动（待机镜头也在微动）
## 就把 8 个偏移 × 4 象限整轮重算一遍；改成镜头离上次判定点满 MIRROR_TICK_MOVE_M 米才重算，2 米的延迟在 1500 米处看不出来。
## --pf52d-baseline 走原来的「动了就算」（探针对照）。
const MIRROR_TICK_MOVE_M := 2.0
var _pf52d_base := false

## PF-52c（多边形方案 4.6，2026-12-10 用户同意）：Web / 手机档（mobile）楼体远景减量，桌面档一律不动。
##   · 外墙片元离镜头 FAR_WIN_M - FAR_WIN_FADE_M → FAR_WIN_M 米，程序窗户 / 店面淡成平均色（city_bldg.gdshader 的 far_win）；
##   · 外圈 128 米格（环带楼，不可破坏）按 FAR_GROUP_TILES × FAR_GROUP_TILES 格合成一张网格（黑场里随楼格一起拼好），
##     整组离镜头超过 FAR_WIN_M + FAR_HYST_M 时改画合并网格 + CITY_FAR 变体（只算平均色），回到 FAR_WIN_M 以内才换回原格；
##     组内片元那时都在 FAR_WIN_M 以外，原格着色器早已淡成同一个平均色，切换没有跳变。
##   · 离镜头够远的镜像象限楼体同样换 CITY_FAR。
## 环带格本身只有外墙和屋顶（烘焙时按 2 / 4 米高度场合并过，平均每格约 80 个顶点），「简化网格」= 合并 + 廉价变体，不再删面。
# 2026-12-10 用户看 PV-11 截图：中景楼缺细节明显。实测 184 m 仍不够（该楼在 200 m 外），定 300 m（276 m 起淡、合并组 316 m 外）；三机位绘制调用 / 图元与 184 m 相同。
const FAR_WIN_M := 300.0
# 进图时锁定距离，窗户淡出与合批切换必须使用同一个阈值。
var _far_win_m: float = FAR_WIN_M
const FAR_WIN_FADE_M := 24.0
const FAR_HYST_M := 16.0
const FAR_GROUP_TILES := 2
const FAR_TICK_MOVE_M := 2.0
var _bldg_lod := false
var _mat_far: ShaderMaterial
var _far_root: Node3D
var _far_groups := {}             # 组号 → {mi: 合并网格, tiles: 原格, box, far, want, pos, nrm, uv2}
var _far_cam := Vector3.INF

## PF-52a：楼格平时挂「完好版」材质（和 mat_bldg 同一份着色器，单独一个材质实例，邻格复制体 / 远景合批都按它认「没挨过打」）；
## DK 换块 / 截断时由 DK 把该楼格换成 city_bldg_dk 的材质。--pf52a-baseline / --pf52a-no-shader 不建完好版（对照档）
var _mat_intact: ShaderMaterial
var _building_tiles: Array[MeshInstance3D] = []
var _tile_quadrants := {}
var _damaged_quadrants := {}
var _lazy_mirrors := true
var _mirror_offsets: Array[Vector3] = []
var coast: RefCounted = null      # CO-01 海岸数据（co_data.gd），查询时并进来；空 = 没有
var machi: RefCounted = null      # MC-01 樱丘街区数据（mc_data.gd），同样并进四个查询；空 = 没有
var up_sites: RefCounted = null   # CU-01 新场地（海湾新城 / 悬索桥 / 工地 / 沙排，scripts/city_up/cu_sites.gd 挂上），同样并进四个查询
var _mirror_camera := Vector3.INF
var _mirror_parts: Array[Array] = []
var _mirror_props: Array[Array] = []
var _mirror_bounds: Array[AABB] = []
var _mirror_static := {}
var _mirror_fill_pending := false
## 2026-12-10 DK-01（origin/develop 合并进来）：楼的破坏走 DK 通用破坏（city_dk.gd 接上后由 use_dk 设）。能拆的楼在打过的列按 DK 体素答碰撞，
## cut 只跟着 DK 的坍塌同步（碰撞用，不写进楼表：截断由 DK 的着色器做）
var dk: DkWorld = null
## DK 的完整楼材质（city_bldg_dk）。合并：邻格象限楼体平时仍挂完好版 / 远景版（PF-52a / PF-55h），
## 主格这个象限有楼格被 DK 换过材质（挨打 / 塌了）才把该象限的邻格楼体换成它
var _mat_dk: ShaderMaterial = null
var _dk_poll_t := 0.0
## 稳帧套件（scripts/perf_kit/pk_level.gd）收画面时的一档（origin/develop 的 perf_steps）：邻格复制体只挂离人 MIRROR_NEAR 米以内的象限
const MIRROR_NEAR := 620.0
var _mirror_cut := false
## 合并：涩谷挂搜打撤时为 true（city_level 在 setup 前设）。city_geo / city_raid 载入时要读整张 RGBA8 地面栅格（离楼距离 B 通道、按 4 字节步长），
## 建城时不做 PF-89 的地面压缩（compact_ground / take_ground_gb），由 city_level 在搜打撤挂好以后再压
var keep_ground_rgba := false


static func _quad_of(x: float, z: float) -> int:
	return (1 if x >= 0.0 else 0) + (2 if z >= 0.0 else 0)


static func _distance_sq_to_box(box: AABB, p: Vector3) -> float:
	return p.distance_squared_to(p.clamp(box.position, box.end))


# ---------- PF-52c：Web / 手机档外圈楼合并网格 + 远景变体 ----------

static func _far_key(t: Dictionary) -> Vector2i:
	return Vector2i(floori(float(t["tx"]) / FAR_GROUP_TILES), floori(float(t["tz"]) / FAR_GROUP_TILES))


# ---------- 搭建 ----------

static func _compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## 贴图：导入过的直接 load；美术刚换进来还没导入的读源文件（只在源码目录下有效）
static func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


const GROUND_LOD_M := 230.0
## PF-55k：高架默认并进 city_cel 的合并着色器（elev 分支，网页上少整套链接一份）；下面的 ELEV_SHADER 只留给 --pf55k-baseline 对照
const Cel := preload("res://scripts/city/city_cel.gd")


## 高架（铁路 / 高架路 / 天桥）：混凝土，按世界坐标画：分段的伸缩缝、雨水冲出来的竖条污渍、底下一圈湿暗、
## 桥面顶上是深色（沥青 / 道砟），护墙顶一条亮的压顶
const ELEV_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (wn.y > 0.5) {
		// 桥面 / 护墙顶
		c = c.r > 0.75 ? vec3(0.82, 0.81, 0.78) : vec3(0.30, 0.29, 0.28) * (0.85 + 0.25 * vn(wp.xz * 0.7));
	} else if (wn.y < -0.5) {
		c *= 0.85;
	} else {
		float u = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
		// 伸缩缝：每 11 米一条
		float j = abs(fract(u / 11.0) - 0.5) * 11.0;
		c *= 1.0 - 0.35 * (1.0 - smoothstep(0.03, 0.07 + fwidth(u), 5.5 - j));
		// 竖向雨痕：上面起头、往下淡
		float streak = vn(vec2(fract(u / 512.0) * 512.0 * 1.7, 0.0)) * vn(vec2(u * 0.37, 3.0));
		c *= 1.0 - 0.07 * step(0.45, streak);
		// 混凝土的斑（低频、很淡：三渲二平涂）
		c *= 0.97 + 0.04 * step(0.5, vn(vec2(u, wp.y) * 0.2));
	}
	ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""


static func _render_mesh(pos: PackedVector3Array, nrm: PackedVector3Array, uv2: PackedVector2Array, material: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, material)
	return mesh
