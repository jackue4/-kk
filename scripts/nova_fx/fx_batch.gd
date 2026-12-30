extends MultiMeshInstance3D
## PF-182 弱显卡手机的特效合批：同一种面片全场一次绘制，放一个只写一格实例数据。
## 原来每个面片是一个节点、一份材质、一条补间，百人放技能时光是建这些就占掉 K20 每帧约 11 毫秒（2026-12-23 压测）。
## 出生以后怎么放大、飞、淡出全在着色器里按「现在减出生时刻」算，曲线照抄原来的补间，脚本每帧只推一次时钟。
## 片元代码直接取自原着色器（见 weave），画出来是同一个样子。整池播完就藏起来、停掉 _process，空闲时不花钱。
## 谁在用：vfx.gd 的线条和火星、pixel_sheet.gd 的像素帧、nv.gd 的爆炸、fx_blade.gd 的刀光针芒飞剑和波动圈。只在 on() 成立时启用，电脑走原来的节点。
## 故意不写 class_name：用 preload 引用。

const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const Combat := preload("res://scripts/combat.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

## 时钟：补间（引擎给多少秒走多少秒）/ 像素帧（一帧最多走 1/20 秒，同 pixel_sheet.gd）/ 战斗（顿帧时停，同 nv.gd）/
## 自己走钟的节点（同补间，但刚放出来的这一帧不走，heroes/sn_art.gd）
const TWEEN := 0
const SHEET := 1
const FIGHT := 2
const EARLY := 3

## 线条的种类，写在实例颜色的 a 里（LINE_VERT）
const STAR := 0.0         # 朝镜头的十字星，三次曲线放大并淡出
const RING := 1.0         # 朝镜头的细环，同上
const HOOP := 2.0         # 固定朝向的细环，同上
const NEEDLE := 3.0       # 针形芒：匀速变长收细，可以往前飞
const STROKE := 4.0       # 针形芒：停一会儿再淡掉
const FLICKER := 5.0      # 同上，停的那会儿明灭一下
const GLINT := 6.0        # 一闪而过的星
const RETICLE := 7.0      # 朝镜头的细环：冲过头一点再收到位（先等的那段），定住了淡掉。自定义第三个 = 1 改成越收越快
const COMET := 8.0          # 跟在飞行物身后的一线光：越飞越长到顶，飞到头淡掉
const GLINT_S := 0.27

const SPARKS := 16        # 一格最多画几根火星，超过的多写几格
const FRESH_S := 600.0    # 时钟走过这么久就趁空闲归零，免得秒数太大、着色器里的时间一格一格跳

static var _rank := -1      # 0 不合批 / 1 合批 / 2 合批，而且是弱显卡手机。-1 = 还没定
static var _thrift := -1
static var _broken := false
static var _made := {}      # 着色器整局留着，换关重建池子不用再编
static var _kites: ArrayMesh

var now := 0.0
var cap := 0
var cut := 0               # 这一池满了几次（压测读，看哪池该加大）
var own := 0
var _clock := TWEEN
var _mm: MultiMesh
var _mat: ShaderMaterial
var _head := 0
var _own_head := 0
var _until := 0.0
var _dies := PackedFloat32Array()      # 每格播到什么时候
var _awake := false
var _held := 0                         # 有几格正被占着（take），占着就不收工
var _shown := 0                        # 画前几格。后面的全空着，不画也不上传
var _look_at := 0.0                    # 下次什么时候回头看哪些格已经空了


## 要不要合批。单独判断，不跟弱显卡手机的精简（Beat.slow）绑在一起：骁龙 870 画面照中档画，
## 建节点的脚本开销却一样吃不消（百人同时放技能一帧 24 毫秒里占 10 毫秒，2026-12-25 黑鲨 4S）。
## 桌面网页和 Forward+ 不走这里。--pf182-fx-old / --bs-no-fx-batch 只关特效合批，--bs-fx-batch 在电脑上强开，方便对照
static func on() -> bool:
	if _rank < 0:
		_rank = _judge()
	return _rank > 0 and not _broken


## 特效脚本里「结果没变就不再写一遍」这类省法开不开。画面不变，所有设备都开；--bs-no-fx-save 关掉（对照用）
static func thrift() -> bool:
	if _thrift < 0:
		var args := OS.get_cmdline_user_args()
		_thrift = 0 if args.has("--bs-no-fx-save") or PerfFlags.baseline("PF-182", args) else 1
	return _thrift == 1


static func _judge() -> int:
	var args := OS.get_cmdline_user_args()
	var want := args.has("--bs-fx-batch") or args.has("--pf182-mid")
	if args.has("--pf182-fx-old") or args.has("--bs-no-fx-batch") or PerfFlags.baseline("PF-182", args) or (args.has("--pf182-no-lite") and not want):
		return 0
	if Beat.slow():
		return 2
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return 0
	if want or OS.has_feature("android") or OS.has_feature("ios"):
		return 1
	# 设备信息还没读完：先走原来的画法，下次再问
	if not Beat.MemTier.decided:
		return -1
	return int(Beat.MemTier.mobile_family(Beat.MemTier.info) != "")


## 和别的半透明排先后：整池只有一个中心点，按远近排没有意义，固定排在同优先级的最后
const LAST := 10000.0


## 建一池。own_n：前几格专留给主角和镜头跟前的特效，别人放得再多也挤不掉。order = 同优先级里排多后。
## world = 用世界坐标，不跟父节点走
static func make(parent: Node, mesh_: Mesh, mat_: ShaderMaterial, n: int, own_n: int, clock: int, order: float, world := true) -> MultiMeshInstance3D:
	var p := new()
	p.cap = n
	p.own = own_n
	p._clock = clock
	p._mat = mat_
	p.name = "FxBatch"
	p.top_level = world
	# 实例数据不是真的变换，不能让引擎在物理步之间插值
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# 补间排在一帧的最后走，刚放出来的这一帧就走第一步；像素帧和战斗时钟的节点要到下一帧才走。先后照旧，快慢才对得上
	p.process_priority = 1000 if clock == TWEEN else -1000
	var box := AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	p._mm = MultiMesh.new()
	p._mm.transform_format = MultiMesh.TRANSFORM_3D
	p._mm.use_colors = true
	p._mm.use_custom_data = true
	p._mm.mesh = mesh_
	p._mm.custom_aabb = box      # 不给的话每写一次就把整池重新量一遍包围盒
	p._mm.instance_count = n
	p._blank()
	p._show(own_n)
	p.multimesh = p._mm
	p.custom_aabb = box
	p.material_override = mat_
	p.sorting_offset = order
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visible = false
	p.set_process(false)
	# 内部节点：预热批次按「根下新冒出来的节点」定住和清理，不能把池子也收走
	parent.add_child(p, false, Node.INTERNAL_MODE_BACK)
	return p


## 建好的池子还能不能接着用。特效根中途会换（进出斗法场，brawl_level._swap_fx_root），挂在旧根下的池子节点还在，
## 可旧根一藏，之后写进去的全看不见。换过就把旧的收掉，由调用方在新根下重建（同 pixel_sheet.gd 的做法）
static func keep(had: Variant, root: Node) -> bool:
	if not is_instance_valid(had):
		return false
	var n := had as Node
	if n.get_parent() == root and not n.is_queued_for_deletion():
		return true
	n.queue_free()
	return false


# 全零的格子寿命是 0，着色器当成空格。逐格写，不整块给 buffer：给过 buffer 的，下一次逐格写时引擎要先从显存读回来，网页上会卡一下
func _blank() -> void:
	_dies.resize(cap)
	_dies.fill(0.0)
	var none := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	for i in cap:
		_mm.set_instance_transform(i, none)
		_mm.set_instance_custom_data(i, Color(0, 0, 0, 0))


## 写一格。b 和 cus 按各着色器的约定装数，不是真的朝向；出生时刻由调用方取 now 写进 b
func put(at: Vector3, b: Basis, col: Color, cus: Color, life: float) -> void:
	var i := own + _head
	# 专留的那段还没播完就先借公用的空格，两边都满了才挤掉自己最早的：一群人全挤在主角身边时，专留的不能反过来成了上限
	if own > 0 and (whose == MINE or near(self, at)) and (_dies[_own_head] <= now or _dies[i] > now):
		i = _own_head
		_own_head = (_own_head + 1) % own
	else:
		_head = (_head + 1) % (cap - own)
	if _dies[i] > now:
		lost += 1
		cut += 1
	_dies[i] = now + life
	if i >= _shown:
		_show(i + 1)
	_mm.set_instance_transform(i, Transform3D(b, at))
	_mm.set_instance_color(i, col)
	_mm.set_instance_custom_data(i, cus)
	_used += 1
	puts += 1
	_until = maxf(_until, now + life)
	_wake()


func _wake() -> void:
	if not _awake:
		_awake = true
		visible = true
		set_process(true)
		_mat.set_shader_parameter(&"now", now)


## 只画前 n 格，十六格一跳：每改一次引擎要把整段重传一遍，不能一格一格地改
func _show(n: int) -> void:
	_shown = mini((n + 15) & ~15, cap)
	_mm.visible_instance_count = _shown


## 每四分之一秒看一眼：前半截都播完了就从头用起，尾巴上空着的不再画。写的位置一直往后走的话，冷清时也要画满整池
func _tidy() -> void:
	_look_at = now + 0.25
	var top := cap
	while top > own and _dies[top - 1] <= now:
		top -= 1
	if _head > 0 and own < cap:
		var clear := own
		while clear < cap and _dies[clear] <= now:
			clear += 1
		# 空出来的这一段比刚才写过的那段还长才跳回去，免得追上还在播的
		if clear - own > maxi((top - own) / 2, 8):
			_head = 0
	if _shown - top >= 32:
		_show(top)


# ---------- 要每帧摆的（飞剑）：占一格，用完还 ----------

## 占一格，-1 = 都占满了
func take() -> int:
	for k in cap:
		var i := (_head + k) % cap
		if _dies[i] <= now:
			_head = (i + 1) % cap
			_dies[i] = INF
			_held += 1
			if i >= _shown:
				_show(i + 1)
			_used += 1
			puts += 1
			_wake()
			return i
	lost += 1
	cut += 1
	return -1


func pose(i: int, xf: Transform3D, col: Color) -> void:
	_mm.set_instance_transform(i, xf)
	_mm.set_instance_color(i, col)


## 还回去，xf 里写着怎么淡；dur 秒以后这格才给别人用
func give(i: int, xf: Transform3D, dur: float) -> void:
	_mm.set_instance_transform(i, xf)
	_dies[i] = now + dur
	_until = maxf(_until, now + dur)
	_held -= 1


func _process(dt: float) -> void:
	if _clock == SHEET:
		dt = minf(dt, 1.0 / 20.0)
	elif _clock == FIGHT:
		dt = Combat.cdt(dt)
	now += dt
	if now <= _until or _held > 0:
		_mat.set_shader_parameter(&"now", now)
		if now >= _look_at:
			_tidy()
		return
	_awake = false
	visible = false
	set_process(false)
	_head = 0
	_own_head = 0
	if now > FRESH_S:
		_blank()
		now = 0.0
		_until = 0.0
		_look_at = 0.0


# ====================================================================
# 每帧预算
# ====================================================================

## 一帧里写满这么多格以后，后来的特效开始减层。按格数算不读钟：同样的场面每次减得一样，好复现。
## 依据：目标是百人放技能时特效每帧不超过 3 毫秒。写一颗 nv.gd 的粒子电脑剖析 1.2 微秒，这里多几步，估 2 微秒，
## 按 K20 慢 4.5～5 倍估约 10 微秒一格，160 格约 1.6 毫秒，剩下的留给减过层的那些。一招平均约二十格，同一帧里大约八招以内都是满的。
const FULL_UNITS := 160
## 到这个数还没完，远处没说是谁的也减到只剩一两层
const LEAN_UNITS := 240
## 不算弱的手机（黑鲨 4S 一档）写一格快一倍多，放宽一倍：平时全满放，只有好几十招挤在同一帧才减
const FULL_WIDE := 320
const LEAN_WIDE := 480
## 离主角、离镜头这么近的永远满放（米）。打中主角的必然在这个圈里
const NEAR_HERO := 12.0
const NEAR_EYE := 9.0
## 在镜头背后这么远就看不见了（米）
const BEHIND := 4.0

## 正在放的这一下是谁的。特效函数自己不知道，知道的调用方放之前写上、放完还原成 UNKNOWN。
## 本人的永远满放；别人的超了预算就减，远的只剩一两层；没说的可能是本人的，近处永远满放，远处晚一步才减到底
const UNKNOWN := 0
const MINE := 1
const OTHER := 2
static var whose := UNKNOWN
static var puts := 0            # 累计写了几格、减过几次（压测读）
static var leaned := 0
static var lost := 0            # 池子满了、挤掉还没播完的几格
static var eye := Vector3.INF
static var right := Vector3.RIGHT
static var up := Vector3.UP
static var _ahead := Vector3.FORWARD
static var _hero := Vector3.INF
static var _frame := -1
static var _used := 0


## 镜头和主角在哪，一帧只问一次
static func look(host: Node) -> void:
	var f := Engine.get_process_frames()
	if f == _frame:
		return
	_frame = f
	_used = 0
	eye = Vector3.INF
	_hero = Vector3.INF
	if not host.is_inside_tree():
		return
	var cam := host.get_viewport().get_camera_3d()
	if cam != null:
		var xf := cam.global_transform
		eye = xf.origin
		right = xf.basis.x
		up = xf.basis.y
		_ahead = -xf.basis.z
	var hero := host.get_tree().get_first_node_in_group(&"player") as Node3D
	if hero != null:
		_hero = hero.global_position


static func near(host: Node, at: Vector3) -> bool:
	look(host)
	return at.distance_squared_to(_hero) < NEAR_HERO * NEAR_HERO or at.distance_squared_to(eye) < NEAR_EYE * NEAR_EYE


## 这一下放几成：0 满放，1 少几层，2 只留最要紧的一两层。不会叫人不放，免得有人出招却什么都没有
static func level(host: Node, at: Vector3) -> int:
	look(host)
	var wide := _rank == 1
	if whose == MINE or _used < (FULL_WIDE if wide else FULL_UNITS):
		return 0
	var close := near(host, at)
	if close and whose != OTHER:
		return 0
	if wide:
		var over := _used >= LEAN_WIDE
		# 没说是谁的可能是本人放到远处的，这一档一层都不减。跟前的别人也看得清，到顶才减一层
		if whose != OTHER or (close and not over):
			return 0
		leaned += 1
		return 2 if over and not close else 1
	leaned += 1
	if close:
		return 1
	return 2 if whose == OTHER or _used >= LEAN_UNITS or (eye != Vector3.INF and (at - eye).dot(_ahead) < -BEHIND) else 1


## 不走本池的（nv.gd 的粒子）自己报数
static func spend(n: int) -> void:
	_used += n


# ====================================================================
# 网格和着色器
# ====================================================================

## 一格画 SPARKS 根火星：每根一个风筝形，尖、两侧、尾，轮廓同 Vfx.streak_mesh。z 是第几根
static func kites() -> ArrayMesh:
	if _kites != null:
		return _kites
	var vs := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in SPARKS:
		var z := float(i)
		var k := i * 4
		vs.append_array(PackedVector3Array([Vector3(0.0, 0.5, z), Vector3(0.03, 0.28, z), Vector3(0.0, -0.5, z), Vector3(-0.03, 0.28, z)]))
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_INDEX] = idx
	_kites = ArrayMesh.new()
	_kites.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _kites


static func line_shader(src: Shader) -> Shader:
	return weave(src, {"color": "vec4", "mode": "int", "alpha": "float"}, LINE_VERT)


static func sheet_shader(src: Shader) -> Shader:
	return weave(src, {"frame": "float", "tint": "vec4", "recolor": "float"}, SHEET_VERT)


static func flare_shader(src: Shader) -> Shader:
	return weave(src, {"k": "float", "t": "float", "seed": "float"}, FLARE_VERT)


static func shell_shader(src: Shader) -> Shader:
	return weave(src, {"k": "float", "t": "float", "seed": "float", "heat": "float", "dome": "float"}, SHELL_VERT)


static func ring_shader(src: Shader) -> Shader:
	return weave(src, {"r": "float", "w": "float", "k": "float", "t": "float", "seed": "float", "turns": "float", "heat": "float"}, RING_VERT)


static func light_shader(src: Shader) -> Shader:
	return weave(src, {"k": "float", "t": "float", "seed": "float"}, LIGHT_VERT)


static func spark_shader() -> Shader:
	if not _made.has("spark"):
		var sh := Shader.new()
		sh.code = SPARK_CODE
		_made["spark"] = sh
	return _made["spark"] as Shader


## 从原着色器拼合批版：lanes 里的参数由逐材质改成逐实例，顶点段换成 vert，片元一个字不动。
## 类型写 float* 的四个一组塞进一个 vec4：手机显卡能从顶点传给片元的只有十五六行，一个数占一行的话参数多的会编不过
## 原着色器以后改了名字拼不上，就整块退回老画法并报警，不会画错
static func weave(src: Shader, lanes: Dictionary, vert: String) -> Shader:
	var path := src.resource_path
	if _made.has(path):
		return _made[path] as Shader
	var code := src.code
	var few := 0
	for n: String in lanes:
		var kind := str(lanes[n])
		var i := code.find("uniform %s %s " % [kind.trim_suffix("*"), n])
		var j := code.find(";", i)
		if i < 0 or j < 0:
			return _fail(path, n)
		if kind.ends_with("*"):
			code = code.substr(0, i) + "#define %s fx_lane%d.%s\n" % [n, few / 4, "xyzw"[few % 4]] + code.substr(j + 1)
			few += 1
		else:
			code = code.substr(0, i) + "varying flat %s %s" % [kind, n] + code.substr(j)
	var from := code.find("void vertex() {")
	if from >= 0:
		var to := code.find("\n}", from)
		if to < 0:
			return _fail(path, "vertex")
		code = code.substr(0, from) + code.substr(to + 2)
	var frag := code.find("void fragment() {")
	var head := code.find("render_mode ")
	if frag < 0 or head < 0:
		return _fail(path, "fragment")
	code = code.substr(0, frag) + vert + "\n" + code.substr(frag)
	var tail := code.find(";", head) + 1
	var packs := ""
	var zero := "void vertex() {"
	for i in (few + 3) / 4:
		packs += "\nvarying flat vec4 fx_lane%d;" % i
		zero += "\n\tfx_lane%d = vec4(0.0);" % i      # 引擎要求先整个写过一次，才许单写其中一格
	code = code.substr(0, head) + "render_mode skip_vertex_transform, " + code.substr(head + 12, tail - head - 12) + packs + code.substr(tail).replace("void vertex() {", zero)
	var sh := Shader.new()
	sh.code = code
	_made[path] = sh
	return sh


static func _fail(path: String, what: String) -> Shader:
	_broken = true
	push_warning("[PF182] 特效合批拼不上 %s（%s），退回老画法" % [path, what])
	return null


## 传进来的颜色是界面上的颜色。Forward+ 里声明了 source_color 的参数引擎会先转成线性，逐实例的要自己转；
## Compatibility 从头到尾不转（2026-12-25 实测：参数、逐实例写同一个颜色，出来的像素一样），再转一次颜色会发暗发红，和原来的画法对不上
const LIN := """
uniform float now = 0.0;

vec3 fx_lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
#endif
}
"""

## 线条。基的三列 = 方向 / (起始长, 结束长, 往前移多远) / (起始宽, 结束宽, 出生时刻)；颜色 = 颜色 + 种类；自定义 = (时长, 先等多久)。
## COMET 的第二、三列 = (每秒几米, 飞多远, 最多拖多长) / (宽, 落后几米, 出生时刻)，自定义第三个 = 长度倍数
const LINE_VERT := LIN + """
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 dir = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float kind = floor(COLOR.a + 0.5);
	float dur = max(INSTANCE_CUSTOM.x, 0.001);
	float hold = INSTANCE_CUSTOM.y;
	float age = now - b.z;
	float u = clamp((age - hold) / dur, 0.0, 1.0);
	float e = 1.0 - (1.0 - u) * (1.0 - u) * (1.0 - u);
	color = vec4(fx_lin(COLOR.rgb), 1.0);
	alpha = 1.0 - u;
	mode = 2;
	if (INSTANCE_CUSTOM.x <= 0.0 || age < 0.0 || age >= hold + dur) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		vec3 cam_r = INV_VIEW_MATRIX[0].xyz;
		vec3 cam_u = INV_VIEW_MATRIX[1].xyz;
		vec3 ax = cam_r;
		vec3 ay = cam_u;
		float l = a.x;
		float w = b.x;
		if (kind < 2.5) {
			mode = kind < 0.5 ? 0 : 1;
			l = mix(a.x, a.y, e);
			w = l;
			if (kind > 1.5) {
				ax = normalize(cross(abs(dir.y) < 0.98 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), dir));
				ay = normalize(cross(dir, ax));
			}
		} else if (kind < 5.5) {
			if (kind < 3.5) {
				l = mix(a.x, a.y, u);
				w = mix(b.x, b.y, u);
				at += dir * (a.z * e);
			} else if (kind > 4.5 && age < hold) {
				float f = age / max(hold, 0.001);
				alpha = f < 0.4 ? mix(1.0, 0.2, f / 0.4) : min(mix(0.2, 1.0, (f - 0.4) / 0.2), 1.0);
			}
			ax = dir;
			ay = cross(normalize(INV_VIEW_MATRIX[3].xyz - at), dir);
			float yl = length(ay);
			ay = yl > 0.001 ? ay / yl : cam_u;
		} else if (kind > 7.5) {
			float d = min(a.x * age, a.y);
			l = min(d, a.z);
			at += dir * (d - l * 0.5 - b.y);
			w = l > 0.6 ? b.x : 0.0;
			l *= INSTANCE_CUSTOM.z;
			ax = dir;
			ay = cross(normalize(INV_VIEW_MATRIX[3].xyz - at), dir);
			float yl = length(ay);
			ay = yl > 0.001 ? ay / yl : cam_u;
		} else if (kind > 6.5) {
			mode = 1;
			float f = min(age / max(hold, 0.001), 1.0) - 1.0;
			l = mix(a.x, a.y, INSTANCE_CUSTOM.z > 0.5 ? (f + 1.0) * (f + 1.0) : f * f * (2.70158 * f + 1.70158) + 1.0);
			w = l;
		} else {
			mode = 0;
			l = age < 0.07 ? mix(0.05, a.x, age / 0.07) : a.x * mix(1.0, 0.7, min((age - 0.07) / 0.12, 1.0));
			w = l;
			alpha = 1.0 - clamp((age - 0.11) / 0.16, 0.0, 1.0);
		}
		VERTEX = (VIEW_MATRIX * vec4(at + ax * (VERTEX.x * l) + ay * (VERTEX.y * w), 1.0)).xyz;
	}
}
"""

## 像素帧。基的三列 = (像素边长, 倾斜, 镜像) / (起始帧, 截止帧, 每秒几帧) / (0, 0, 出生时刻)；颜色 = 染色 + 换色程度
const SHEET_VERT := LIN + """
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	float age = now - MODEL_MATRIX[2].z;
	float f = b.x + age * b.z;
	frame = min(f, b.y - 1.0);
	tint = vec4(fx_lin(COLOR.rgb), 1.0);
	recolor = COLOR.a;
	if (b.z <= 0.0 || age < 0.0 || f >= b.y) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		vec2 d = (UV * frame_px - pivot_px) * a.x;
		vec2 o = vec2(a.z > 0.5 ? -d.x : d.x, -d.y);
		float c = cos(a.y);
		float s = sin(a.y);
		o = vec2(o.x * c - o.y * s, o.x * s + o.y * c);
		VERTEX = (VIEW_MATRIX * vec4(at + INV_VIEW_MATRIX[0].xyz * o.x + INV_VIEW_MATRIX[1].xyz * o.y, 1.0)).xyz;
	}
}
"""

## 闪光。第一列 = (半宽, 寿命, 种子)，第三列末位 = 出生时刻
const FLARE_VERT := """
uniform float now = 0.0;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	float age = now - MODEL_MATRIX[2].z;
	t = age;
	k = clamp(age / max(a.y, 0.001), 0.0, 1.0);
	seed = a.z;
	if (a.y <= 0.0 || age < 0.0 || age >= a.y) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * a.x, 1.0)).xyz;
	}
}
"""

## 火球壳。前两列 = (半径, 寿命, 种子) / (温度, 半球, 转角)。胀开的快慢同 nv.gd 的 explosion
const SHELL_VERT := """
uniform float now = 0.0;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	float age = now - MODEL_MATRIX[2].z;
	float u = clamp(age / max(a.y, 0.001), 0.0, 1.0);
	t = age;
	k = smoothstep(0.12, 1.0, u);
	seed = a.z;
	heat = b.x;
	dome = b.y;
	v_n = 0.0;
	v_y = VERTEX.y;
	if (a.y <= 0.0 || age < 0.0 || age >= a.y) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float n = textureLod(nz_a, UV * vec2(2.0, 1.0) + vec2(seed, seed * 0.7 - t * 0.2), 0.0).g;
		v_n = n;
		float e = 1.0 - pow(1.0 - min(u / 0.3, 1.0), 3.0);
		vec3 q = VERTEX * ((1.0 + (n - 0.5) * 0.34 * (0.4 + k)) * a.x * (0.25 + 0.9 * e + 0.12 * u));
		vec3 m = NORMAL;
		float c = cos(b.z);
		float s = sin(b.z);
		q = vec3(q.x * c + q.z * s, q.y, q.z * c - q.x * s);
		m = vec3(m.x * c + m.z * s, m.y, m.z * c - m.x * s);
		NORMAL = normalize((VIEW_MATRIX * vec4(m, 0.0)).xyz);
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + q, 1.0)).xyz;
	}
}
"""

## 地面冲击环。前两列 = (起始半径, 结束半径, 拖尾宽) / (寿命, 放射纹几圈, 温度)，第三列 = (种子, 0, 出生时刻)
const RING_VERT := """
uniform float now = 0.0;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	float age = now - MODEL_MATRIX[2].z;
	float u = clamp(age / max(b.x, 0.001), 0.0, 1.0);
	float e = 1.0 - pow(1.0 - u, 2.4);
	float half_w = max(a.y * 1.08, 0.001);
	t = age;
	r = mix(a.x, a.y, e) / half_w;
	w = a.z * (0.5 + 0.5 * e) / half_w;
	k = smoothstep(0.35, 1.0, u);
	seed = MODEL_MATRIX[2].x;
	turns = b.y;
	heat = b.z;
	if (b.x <= 0.0 || age < 0.0 || age >= b.x) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + vec3(VERTEX.x, 0.0, VERTEX.z) * half_w, 1.0)).xyz;
	}
}
"""

## 地面光池。第一列 = (半径, 寿命, 亮度)，第二列首位 = 种子，第三列末位 = 出生时刻
const LIGHT_VERT := """
uniform float now = 0.0;

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	float age = now - MODEL_MATRIX[2].z;
	float u = clamp(age / max(a.y, 0.001), 0.0, 1.0);
	t = age;
	k = a.z * min(age / 0.06, 1.0) * (1.0 - u) * (1.0 - u);
	seed = MODEL_MATRIX[1].x;
	if (a.y <= 0.0 || age < 0.0 || age >= a.y) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + vec3(VERTEX.x, 0.0, VERTEX.z) * a.x, 1.0)).xyz;
	}
}
"""

## 火星。基的三列 = 方向 / (初速, 最慢占几成, 散开多少弧度) / (寿命, 最大阻尼占初速几成, 出生时刻)；
## 颜色照原样；自定义 = (根数 + 种子, 重力 xyz)。
## 散开的取法和减速照抄 CPUParticles3D，每个顶点把这根从头走八小步，比原来逐帧推进稍粗，半秒内的弧线看不出差别。
## 混合、雾、不转色都同 Vfx._line_material
const SPARK_CODE := """shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float now = 0.0;
varying flat vec4 tone;

float fx_hash(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 dir = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float age = now - b.z;
	tone = COLOR;
	if (VERTEX.z + 0.5 > floor(INSTANCE_CUSTOM.x) || age < 0.0 || age >= b.x) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float sd = VERTEX.z * 0.731 + fract(INSTANCE_CUSTOM.x) * 13.7;
		float a1 = (fx_hash(sd) * 2.0 - 1.0) * a.z;
		float a2 = (fx_hash(sd + 1.37) * 2.0 - 1.0) * a.z;
		vec3 s = vec3(sin(a1) * cos(a2), sin(a2), cos(a1) * cos(a2));
		vec3 bn = cross(vec3(0.0, 1.0, 0.0), dir);
		float bl = length(bn);
		bn = bl > 0.0001 ? bn / bl : vec3(0.0, 0.0, 1.0);
		vec3 d = normalize(bn * s.x + cross(bn, dir) * s.y + dir * s.z);
		vec3 v = d * (a.x * mix(a.y, 1.0, fx_hash(sd + 2.71)));
		float damp = a.x * mix(0.8, b.y, fx_hash(sd + 4.13));
		float h = age / 8.0;
		for (int i = 0; i < 8; i++) {
			v += INSTANCE_CUSTOM.yzw * h;
			float sp = length(v);
			d = sp > 0.0001 ? v / sp : d;
			v = d * max(sp - damp * h, 0.0);
			at += v * h;
		}
		float size = mix(0.35, 0.75, fx_hash(sd + 5.59)) * (1.0 - smoothstep(0.0, 1.0, age / b.x));
		vec3 side = cross(d, INV_VIEW_MATRIX[3].xyz - at);
		float sl = length(side);
		side = sl > 0.0001 ? side / sl : INV_VIEW_MATRIX[0].xyz;
		VERTEX = (VIEW_MATRIX * vec4(at + (d * VERTEX.y + side * VERTEX.x) * size, 1.0)).xyz;
	}
}

void fragment() {
	ALBEDO = tone.rgb;
	ALPHA = tone.a;
}
"""
