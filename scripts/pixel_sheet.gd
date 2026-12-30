extends MeshInstance3D
## pixelfx 像素特效序列帧的播放（素材来自 pixelfx，MIT，见 res://fx/pixelfx/LICENSE.txt）。
## 帧参数照抄各精灵表 JSON 的 meta.pixelfx，直接写成常量表：导出 Web 时不依赖 JSON 文件。
## 默认用真实时间推进（同 voxel_debris）：顿帧那一下特效照样炸开，不会被冻住；
## 要和战斗时间轴对齐的（如刀客倒地后的内爆对上消失时刻）传 combat_clock。
## 一次性特效播完自动释放；loop 的（飞行中的火球）由调用方释放。
## 故意不写 class_name：用 preload 引用（Vfx.pixel）。
## PF-83（2026-12-10，内存方案 5.2）：精灵表贴图不再 preload。原来开机就常驻 7 张（9.35 MP：Basis 转 ASTC / BPTC 约 9 MB，
## 退回 RGBA8 时约 37 MB），主城不打架用不到。现在（lazy，网页 / 手机档）：
##   · 进关卡黑幕里 warmup.gd 调 ensure()：一帧读一张，读齐才揭幕；关卡节点离树（回主城）时 release()（PF-10e 口径：回城用不到的放掉）；
##   · 主城开机预热只为编着色器：hold_stub 期间缺图给 4×4 透明替身，不读真图；
##   · 没走预读的场合（主城擂台、试剑台、自检）第一次 play 时同步现读，打一行 [pf83] 日志、记 sync_reads。
##     主城里要打之前可以调 Vfx.pixel_prefetch()（一帧读一张，不等）。
## 桌面原生（不做载入预热）照旧开机全读；`--pf83-baseline` 在哪都照旧开机全读（对照）。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const SHADER := preload("res://shaders/pixel_sheet.gdshader")
const Combat := preload("res://scripts/combat.gd")
const Batch := preload("res://scripts/nova_fx/fx_batch.gd")
## size 单帧像素 | cols 列数 | frames 帧数 | fps | pivot 锚点（命中点 / 中心 / 弹头，帧内像素坐标）| file 精灵表（DIR 下，PF-83 起按需读）
const DIR := "res://fx/pixelfx/"
const SHEETS := {
	"hit_spark": {"file": "hit_spark.png",
		"size": Vector2(136, 80), "cols": 4, "frames": 16, "fps": 30.0, "pivot": Vector2(44, 64)},
	"crit_hit": {"file": "crit_hit.png",
		"size": Vector2(216, 136), "cols": 5, "frames": 28, "fps": 30.0, "pivot": Vector2(84, 106)},
	"parry": {"file": "parry.png",
		"size": Vector2(200, 112), "cols": 5, "frames": 31, "fps": 30.0, "pivot": Vector2(100, 96)},
	"implosion": {"file": "implosion.png",
		"size": Vector2(208, 184), "cols": 7, "frames": 51, "fps": 30.0, "pivot": Vector2(104, 92)},
	# 火球：朝右飞、锚点在弹头，循环
	"fireball": {"file": "fireball.png",
		"size": Vector2(136, 56), "cols": 4, "frames": 36, "fps": 30.0, "pivot": Vector2(112, 28)},
	# 火爆：原 small-explosion 只截前 36 帧的火光（后面是灰烟柱），锚点在爆心正下方的地面
	"fire_burst": {"file": "fire_burst.png",
		"size": Vector2(300, 240), "cols": 12, "frames": 36, "fps": 30.0, "pivot": Vector2(150, 196)},
	"plasma": {"file": "plasma_explosion.png",
		"size": Vector2(224, 200), "cols": 7, "frames": 52, "fps": 30.0, "pivot": Vector2(112, 100)},
}
const IMPLOSION_POP := 33  # 内爆：前 33 帧收缩，这一帧开始炸开

static var _quad: QuadMesh

# ---- PF-83：精灵表贴图按需读 ----
static var _args := OS.get_cmdline_user_args()
## true = 按需读（网页 / 手机档；桌面原生加 --pf83-lazy 也走这条）；false = 开机全读（桌面原生、--pf83-baseline）
# 总开关与单项对照需共用PF-83 的取值。
static var lazy: bool = not PerfFlags.baseline("PF-83", _args) and (OS.has_feature("web") or OS.has_feature("mobile")
		or _args.has("--web-tier") or _args.has("--touch") or _args.has("--warm") or _args.has("--pf83-lazy"))
static var _tex: Dictionary = {}        # id → Texture2D（已读进来的；release 清空，材质还拿着的等特效播完才真放）
## true：缺图时给替身、不读真图（主城开机预热 / 主城后台建样只为编着色器，warmup.gd 设）
static var hold_stub := false
static var _stub: ImageTexture
static var _owner_id := 0               # 最近一次 ensure 的关卡节点（它离树就 release）
static var sync_reads := 0              # 没预读、play 时同步现读的张数（探针看：关卡里应为 0）
static var stub_plays := 0              # 用替身画的次数
static var reads := 0                   # 累计读了几张（含 ensure、现读）
static var last_ensure := ""            # 最近一次 ensure 的读数（日志 / 探针）
static var last_read := ""              # 最近一次现读


static func _static_init() -> void:
	if not lazy:
		for id: String in SHEETS:
			_tex[id] = load(DIR + str(SHEETS[id]["file"])) as Texture2D


## 取精灵表贴图：读过的直接给；hold_stub 时给替身；否则同步现读（记 sync_reads，打日志）
static func tex_of(id: String) -> Texture2D:
	var t: Texture2D = _tex.get(id) as Texture2D
	if t != null:
		return t
	if hold_stub:
		stub_plays += 1
		return _stub_tex()
	var t0 := Time.get_ticks_usec()
	t = _load(id)
	sync_reads += 1
	last_read = "%s %s %.1f ms" % [id, fmt_name(t), float(Time.get_ticks_usec() - t0) / 1000.0]
	print("[pf83] 序列帧现读 %s（没走预读）" % last_read)
	return t


static func _load(id: String) -> Texture2D:
	var t := load(DIR + str(SHEETS[id]["file"])) as Texture2D
	_tex[id] = t
	reads += 1
	return t


static func _stub_tex() -> Texture2D:
	if _stub == null:
		_stub = ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))      # 全透明
	return _stub


## 进关卡黑幕里调（warmup.gd，await）：缺的一帧读一张，读齐为止。owner = 关卡节点：它离树（回主城）时放掉。
## tree 为空时一次读完（不等帧）。非 lazy 时什么都不做
static func ensure(tree: SceneTree, owner: Node = null) -> void:
	if not lazy:
		return
	hold_stub = false
	_bind_owner(owner)
	var t0 := Time.get_ticks_usec()
	var m0 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var n := 0
	var worst := 0
	var fmts := {}
	for id: String in SHEETS:
		if _tex.get(id) != null:
			continue
		var t1 := Time.get_ticks_usec()
		var t := _load(id)
		worst = maxi(worst, Time.get_ticks_usec() - t1)
		n += 1
		var fn := fmt_name(t)
		fmts[fn] = int(fmts.get(fn, 0)) + 1
		if tree != null:
			await tree.process_frame
	if n == 0:
		return
	var parts: PackedStringArray = []
	for k: String in fmts:
		parts.append("%s×%d" % [k, int(fmts[k])])
	last_ensure = "%d 张，读 %.1f ms（单张最长 %.1f ms），引擎贴图显存 %+.2f MB，格式 %s，%s" % [n,
			float(Time.get_ticks_usec() - t0) / 1000.0, float(worst) / 1000.0,
			(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) - m0) / 1048576.0, " ".join(parts), gpu_features()]
	print("[pf83] 序列帧预读 " + last_ensure)


## 主城里马上要打的时候（擂台匹配、进试剑台）调：一帧读一张，不等（不绑关卡，回城不放）
static func prefetch(tree: SceneTree) -> void:
	if lazy and tree != null and loaded() < SHEETS.size():
		ensure(tree, null)


static func _bind_owner(owner: Node) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var oid := owner.get_instance_id()
	_owner_id = oid
	if owner.has_meta(&"pf83_bound"):
		return
	owner.set_meta(&"pf83_bound", true)
	owner.tree_exited.connect(func() -> void:
		if _owner_id == oid:
			release("关卡离场"))


## 放掉读进来的精灵表（还在播的特效材质拿着的，播完才真放）。非 lazy 时不放
static func release(why := "") -> void:
	_owner_id = 0
	if not lazy or _tex.is_empty():
		return
	var n := _tex.size()
	_tex.clear()
	# 合批池的材质也拿着贴图，不一起拆就放不掉
	for p: Variant in _batches.values():
		if is_instance_valid(p):
			(p as Node).queue_free()
	_batches.clear()
	_batch_tex.clear()
	print("[pf83] 序列帧放掉 %d 张（%s）" % [n, why])


static func loaded() -> int:
	var n := 0
	for id: String in _tex:
		if _tex[id] != null:
			n += 1
	return n


## 贴图在显卡上的实际格式（Basis 运行时按 GPU 能力转码：ASTC → BPTC → S3TC → ETC2 → 都没有才 RGBA8 的优先序见报告）
static func fmt_name(t: Texture2D) -> String:
	if t == null:
		return "无"
	var f := RenderingServer.texture_get_format(t.get_rid())
	match f:
		Image.FORMAT_ASTC_4x4:
			return "ASTC_4x4"
		Image.FORMAT_BPTC_RGBA:
			return "BPTC"
		Image.FORMAT_DXT5:
			return "DXT5"
		Image.FORMAT_DXT1:
			return "DXT1"
		Image.FORMAT_ETC2_RGBA8:
			return "ETC2_RGBA8"
		Image.FORMAT_ETC2_RGB8:
			return "ETC2_RGB8"
		Image.FORMAT_RGBA8:
			return "RGBA8"
		Image.FORMAT_RGB8:
			return "RGB8"
	return "格式%d" % int(f)


static func gpu_features() -> String:
	var parts: PackedStringArray = []
	for f: String in ["astc", "bptc", "s3tc", "etc2"]:
		if RenderingServer.has_os_feature(f):
			parts.append(f)
	return "GPU 压缩格式：" + (" ".join(parts) if not parts.is_empty() else "无")

var _fps := 30.0
var _end := 1.0
var _f := 0.0
var _speed := 1.0
var _combat := false
var _loop := false
var _free_roll := false
var _mat: ShaderMaterial


## opts: px 像素尺寸(米) | tint + recolor 换色 | dir 特效朝向（世界方向，按屏幕投影决定镜像与小角度倾斜）
##       from 起始帧 | to 截止帧（不含） | loop 循环 | speed 播放倍速 | intensity 亮度 | outline 描边不透明度
##       lum_cut 亮度阈值（暗于此的像素剔掉） | free_roll 朝向不限角度（飞行弹） | delay 延迟秒数
##       combat_clock 跟随战斗时间（顿帧 / 慢放时一起变慢）
static func play(parent: Node, id: String, pos: Vector3, opts := {}) -> Node3D:
	var sh: Dictionary = SHEETS[id]
	if _quad == null:
		_quad = QuadMesh.new()
	var n := new()
	n.mesh = _quad
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 16.0
	var tex: Texture2D = tex_of(id)      # PF-83：按需读（见文件头）
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("sheet", tex)
	m.set_shader_parameter("sheet_px", Vector2(tex.get_width(), tex.get_height()))
	m.set_shader_parameter("frame_px", sh["size"])
	m.set_shader_parameter("pivot_px", sh["pivot"])
	m.set_shader_parameter("cols", float(sh["cols"]))
	m.set_shader_parameter("px_size", float(opts.get("px", 0.03)))
	m.set_shader_parameter("tint", opts.get("tint", Color.WHITE))
	m.set_shader_parameter("recolor", float(opts.get("recolor", 0.0)))
	m.set_shader_parameter("intensity", float(opts.get("intensity", 1.0)))
	m.set_shader_parameter("outline", float(opts.get("outline", 0.8)))
	if opts.has("lum_cut"):
		m.set_shader_parameter("lum_cut", float(opts["lum_cut"]))
	n.material_override = m
	n._mat = m
	n._fps = float(sh["fps"])
	n._end = minf(float(opts.get("to", sh["frames"])), float(sh["frames"]))
	n._f = float(opts.get("from", 0))
	n._speed = float(opts.get("speed", 1.0))
	n._combat = bool(opts.get("combat_clock", false))
	n._loop = bool(opts.get("loop", false))
	n._free_roll = bool(opts.get("free_roll", false))
	m.set_shader_parameter("frame", n._f)
	parent.add_child(n)
	n.global_position = pos
	if opts.has("dir"):
		n.aim(opts["dir"])
	var delay := float(opts.get("delay", 0.0))
	if delay > 0.0:
		n.visible = false
		n.set_process(false)
		# 2026-11-21 QA BUG-07：用弱引用——节点先被释放时，直接捕获它会在计时器触发时报「Lambda capture at index 0 was freed」
		var wr: WeakRef = weakref(n)
		n.get_tree().create_timer(delay).timeout.connect(func() -> void:
			var nn := wr.get_ref() as Node
			if nn != null:
				nn.set("visible", true)
				nn.set_process(true))
	return n


static var _batches := {}        # id → 合批池
static var _batch_tex := {}      # id → 池里正用的贴图（先拿替身建的池，真图读进来以后要换）
static var _batch_cut := {}      # id → 池里的亮度阈值


## PF-182 弱显卡手机：同一张精灵表全场一次绘制（nova_fx/fx_batch.gd），不建节点。放进去了返回 true，返回 false 就照旧用 play。
## 只认 px / tint / recolor / dir / from / to / lum_cut / delay；要循环、改速度、跟战斗时间、放完还要再动它的一律用 play
static func batch(parent: Node, id: String, pos: Vector3, opts: Dictionary) -> bool:
	if not Batch.on():
		return false
	# 亮度阈值是整池一个值。各处放同一张表给的都一样，真有不一样的就照旧单独放
	var cut := float(opts.get("lum_cut", 0.42))
	var got: Variant = _batches.get(id)
	var p: Batch = got as Batch if is_instance_valid(got) and (got as Node).get_parent() == parent else _batch_for(parent, id, cut)
	if p == null or cut != float(_batch_cut[id]):
		return false
	var tex := tex_of(id)
	if _batch_tex.get(id) != tex:
		_batch_tex[id] = tex
		var m := p.material_override as ShaderMaterial
		m.set_shader_parameter("sheet", tex)
		m.set_shader_parameter("sheet_px", Vector2(tex.get_width(), tex.get_height()))
	Batch.look(p)
	# 镜像和倾斜同 aim()
	var roll := 0.0
	var flip := 0.0
	if opts.has("dir") and Batch.eye != Vector3.INF:
		var d: Vector3 = opts["dir"]
		var x := d.dot(Batch.right)
		var y := d.dot(Batch.up)
		if absf(x) + absf(y) >= 1e-3:
			roll = clampf(atan2(y, absf(x)), -0.5, 0.5)
			if x < 0.0:
				flip = 1.0
				roll = -roll
	var sh: Dictionary = SHEETS[id]
	var fps := float(sh["fps"])
	var from := float(opts.get("from", 0))
	var end := minf(float(opts.get("to", sh["frames"])), float(sh["frames"]))
	var delay := float(opts.get("delay", 0.0))
	p.put(pos, Basis(Vector3(float(opts.get("px", 0.03)), roll, flip), Vector3(from, end, fps), Vector3(0.0, 0.0, p.now + delay)),
			Color(opts.get("tint", Color.WHITE) as Color, float(opts.get("recolor", 0.0))), Color(0, 0, 0, 0), delay + (end - from) / fps)
	return true


static func _batch_for(parent: Node, id: String, cut: float) -> Batch:
	var old: Variant = _batches.get(id)
	if is_instance_valid(old):
		(old as Node).queue_free()
	_batches.erase(id)
	_batch_tex.erase(id)
	var shader := Batch.sheet_shader(SHADER)
	if shader == null or parent == null or not parent.is_inside_tree():
		return null
	if _quad == null:
		_quad = QuadMesh.new()
	var sh: Dictionary = SHEETS[id]
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("frame_px", sh["size"])
	m.set_shader_parameter("pivot_px", sh["pivot"])
	m.set_shader_parameter("cols", float(sh["cols"]))
	m.set_shader_parameter("lum_cut", cut)
	_batch_cut[id] = cut
	# 一格最长活 1.7 秒。百人放技能估计同时在场二三十格，留一倍
	var p := Batch.make(parent, _quad, m, 64, 16, Batch.SHEET, Batch.LAST) as Batch
	_batches[id] = p
	return p


## 精灵表里的特效都朝右：按世界方向在屏幕上的投影决定是否镜像，再加一个倾斜角。
## 一次性特效的倾斜限制在 ±0.5 弧度——火星会"落地弹跳"，转太多地面就歪了；飞行弹（free_roll）不限
func aim(dir: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var x := dir.dot(cam.global_basis.x)
	var y := dir.dot(cam.global_basis.y)
	if absf(x) + absf(y) < 1e-3:
		return
	var flip := x < 0.0
	var r := atan2(y, absf(x))
	if not _free_roll:
		r = clampf(r, -0.5, 0.5)
	_mat.set_shader_parameter("flip", flip)
	_mat.set_shader_parameter("roll", -r if flip else r)


func set_alpha(a: float) -> void:
	_mat.set_shader_parameter("alpha", a)


func _process(dt: float) -> void:
	_f += (Combat.cdt(dt) if _combat else minf(dt, 1.0 / 20.0)) * _fps * _speed
	if _f >= _end:
		if _loop:
			_f = fmod(_f, _end)
		else:
			queue_free()
			return
	_mat.set_shader_parameter("frame", minf(_f, _end - 1.0))
