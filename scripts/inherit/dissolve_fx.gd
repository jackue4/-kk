extends Node
## 上古传承 · 卡片消融（2026-11-27）：分解 / 用掉一份传承时，卡从一个点燃起来、整张烧成灰，火星从灰里旋着聚到卡心、凝成几颗碎片、飞回顶栏的碎片数量牌。
## 用户原话：「分解的效果好丑，你不要用这个闪电裂开的效果，你写一个卡片消融的 shader，认真对待每一处细节」——替代 reveal_fx.crack + 压扁转没。
##
## 卡面那一层在 shaders/inherit_dissolve.gdshaderinc（卡片着色器 include 它、每一遍调一处）；这里是驱动：
##   时间线（起势 → 烧 → 凝 → 飞）、把阈值 / 点火点 / 品阶色喂给卡的材质、火星 / 灰 / 烟 / 火舌 / 碎片 / 拖尾 / 闪光（自己一个 CanvasLayer 画，压在卡和目标数量牌上面）、音效、点一下跳过。
##   火星生在烧边上：开场在 CPU 上按同一个式子把整张卡的遮罩算成一张 18 × 27 的格子表（_field 和着色器的 dslv_field 是同一个式子，改常数两边一起改），
##   排好序：①每帧二分出「正在烧的那一圈」格子，从里面挑点生火星（烧边越长火星越多）；②阈值按「烧掉了多少面积」推（表的分位数），
##   不管点在哪、噪声怎么长，都是起火慢、中间匀、最后一点很快烧完（不会剩几根细条拖着烧）。不读屏幕、没有 GPU 粒子：兼容渲染器 / 网页照常。
##   粒子全部攒成一个三角形数组一次画（每层一次绘制调用）。
##
## 用法（故意不写 class_name：preload 引用）：
##   const Dissolve := preload("res://scripts/inherit/dissolve_fx.gd")
##   var fx: Node = Dissolve.play(card, {"tier": t, "shards": 12, "target": counter_label,      # target：Control（推荐：数量牌的 Label）/ Vector2（卡所在画布的坐标）/ Callable() -> 前两种之一
##           "on_arrive": func(amount: int, got: int, total: int) -> void: ...,             # 每颗碎片到了调一次（数量牌跳一下、显示 开始前的数 + got）
##           "sfx": shell.sfx})                                                             # 可选：Callable(name, db, pitch)；不给就自己放（烧的底噪总是自己放：要跟着火的大小变响）
##   await fx.finished                    # 最后一颗碎片到了；卡停在「烧没了」（modulate.a = 0，不画），要接着用这张卡：Dissolve.restore(card)
##   fx.skip()                            # 快进到结尾（0.12 秒烧完、粒子 0.15 秒淡掉）：剩下的碎片当场全到（on_arrive 照样调）、数量牌闪一下叮一声；
##                                        # skippable（默认 true）时点屏幕任意处也是这样；finished 在快进完那一下发
##   var w: Node = Dissolve.decompose_all([c1, c2, …], {"target": {0: lab0, 1: lab1, …} 或一个, "shards": n / [..] / Callable(card) -> int, …})
##   await w.finished                     # 一波：一张张错开点着（各自的点火点 / 噪声种子不一样）、烧得快一点，碎片各回各的品阶牌
## 融合（2026-11-27，用户「合成的时候也有闪电的效果，记得都替换了」）：sink = true —— 不凝碎片（shards 给 0），烧边的火星大多（sink_k，默认 0.75）
##   绕着 target 转着收进去（同凝碎片前的旋涡，只是中心换成 target：五张卡烧的火星旋进光核）；spin（±1）定旋的方向（默认随机）。不给 sink 时和原来一模一样。
## 其他选项：ignite（卡上 0..1 的点火点，或 "tap" 用的画布坐标 Vector2 配 ignite_canvas = true；默认在下面两个角里挑一个）、seed、delay、
##   speed（时间线快几倍，再乘品阶的 TIER_SPEED：凡阶分解得多，烧得快）、lite（手机档：火星 / 灰 / 烟 / 火舌减半，默认跟 Vfx.lite）、
##   edge_k（烧边宽度再乘）、host（画特效的 CanvasItem，默认自己建一层 CanvasLayer）、layer（那层的层号，默认 卡 / 目标所在层里高的那个 + 1）、quiet（声音小一点）。
## 卡的着色器还没 include 消融的话（shaders/inherit_card.gdshader 接进去之前）：卡只是跟着烧的进度淡掉，火星 / 碎片照常——静态 card_shader 可以临时换成带 include 的副本（实验场就这么做）。

signal finished
signal shard_arrived(amount: int, got: int, total: int)

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const SELF_PATH := "res://scripts/inherit/dissolve_fx.gd"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
## CPU 读的那一份：同一张噪声缩成 256²、按「图片」导入（Image 资源，直接在内存里）。从贴图 get_image() 要从显卡读回来，~35 ms
const NOISE_CPU_PATH := "res://assets/inherit/dslv_noise_cpu.png"
const SND_DIR := "res://assets/audio/inherit/"
const DOT_PATH := "res://assets/inherit/dslv_dot.png"        # 三张小粒子图：_tasks/inherit/make_dissolve_tex.py 生成（白 + 透明度，开 mipmap）
const SMOKE_PATH := "res://assets/inherit/dslv_smoke.png"
const STAR_PATH := "res://assets/inherit/dslv_star.png"

# ---- 时间线（秒；起势除以 sqrt(speed)，其余除以 speed）----
const T_ANT := 0.22            # 起势：抬起、晃一下、点火点发红（结束那一下正好烧穿第一个洞）
const T_BURN := 1.02           # 烧（按面积：a = u^1.5）
const T_POP := 0.9             # 烧到这个比例时第一颗碎片凝出来（这时 ~85% 的卡已经没了，卡心早烧穿）
const T_GATHER := 0.25         # 凝出来之前多久火星开始一齐往卡心旋（再补一把）
const T_STAG := 0.042          # 碎片一颗颗错开
const T_HOLD := 0.13           # 凝出来停一下再飞
const T_SKIP := 0.12           # 跳过：快进多久烧完
const TIER_SPEED := [1.35, 1.25, 1.15, 1.05, 1.0, 1.0]      # 第 6 项 = 帝阶（2026-12-07）
# ---- 遮罩（= shaders/inherit_dissolve.gdshaderinc 的 DSLV_*）----
const NG := 4.5 / 64.0
const OG := Vector2(0.13, 0.41)
const NS := 0.40
const S2 := 1.7
const O2 := Vector2(0.31, 0.67)
const NI := 8.0 / 64.0
const OI := Vector2(0.57, 0.21)
const AMP := 0.16
const WG := 0.66
const WR := 0.32
const W2 := 0.03
const ISL := 0.06
const RAMP := 0.45
const RAMP2 := 0.15
const RIM := 0.055
const RIMW := 0.14
const GRID_X := 18             # 遮罩表 18 × 27 格（起势那几帧里每帧建 6 行：点下去那一帧不卡）
const GRID_ROWS := 6
# ---- 粒子 ----
const EMBER_D := 0.22          # 每界面像素烧边每秒几颗火星
const ASH_D := 0.075
const WISP_D := 0.35           # 火舌（烧边上方一小团团往上舔的柔光，让烧边有「火」的体积，不是一道霓虹线）
const EMBER_CAP := 170
const ASH_CAP := 70
const SMOKE_CAP := 12
const WISP_CAP := 60
const GATHER_BURST := 24

## 品阶的火：[白热芯, 火焰带靠芯, 火焰带外沿（饱和品阶色）, 焦痕]（sRGB）。凡 暖琥珀 / 灵 玉 / 玄 青蓝 / 天 紫 / 神 金赤 / 帝 霜白 → 冰青 → 绯（棱彩的两头；外沿别用紫，和天阶撞）
## 靠芯 → 外沿 要像真火那样又变暗又转色相（黄 → 红），只变饱和度的话（浅薄荷 → 玉绿）火焰带是一条均匀的粉色管子，像霓虹 / 史莱姆
const PAL := [
	[Color(1.0, 0.96, 0.86), Color(1.0, 0.74, 0.32), Color(0.92, 0.36, 0.07), Color(0.12, 0.065, 0.04)],
	[Color(0.95, 1.0, 0.9), Color(0.74, 1.0, 0.62), Color(0.0, 0.7, 0.52), Color(0.02, 0.075, 0.055)],
	[Color(0.92, 0.98, 1.0), Color(0.62, 0.9, 1.0), Color(0.16, 0.46, 1.0), Color(0.03, 0.05, 0.1)],
	[Color(1.0, 0.95, 1.0), Color(0.97, 0.72, 1.0), Color(0.62, 0.26, 1.0), Color(0.08, 0.035, 0.11)],
	[Color(1.0, 0.98, 0.86), Color(1.0, 0.8, 0.3), Color(0.94, 0.2, 0.07), Color(0.13, 0.04, 0.02)],
	[Color(1.0, 1.0, 1.0), Color(0.7, 0.94, 1.0), Color(1.0, 0.45, 0.72), Color(0.08, 0.055, 0.11)],
]

## 实验场 / 接入前：给卡换一个带消融 include 的着色器（null = 不换，用卡自己的）
static var card_shader: Shader = null
static var _nraw := PackedByteArray()
static var _nw := 512
static var _dot: Texture2D
static var _smoke_tex: Texture2D
static var _star: Texture2D
static var _has_cache := {}
static var _snd_at := {}
## 碎片「叮」：所有消融共用一条队（一波里几十颗碎片别叠成一片）：上一声的时刻、音阶走到第几级
static var _tink_last_ms := -100000
static var _tink_step := 0
## 自检用：每种音效放过几次（dissolve_lab.gd 看这个；网页 / 静音驱动下也照样记）
static var snd_count := {}
## 自检用：点屏幕跳过是被哪个输入事件触发的（实验场里查「没人点却跳过了」）
static var skip_log: Array = []
## 自检用：上一次建遮罩表花了多少毫秒、_process 累计微秒 / 帧数
static var prof_grid_ms := 0.0
static var prof_us := 0
static var prof_n := 0

var card: Control
var tier := 0
var total := 0
var target: Variant = null
var on_arrive := Callable()
var sfx_fn := Callable()
var lite := false
var speed := 1.0
var skippable := true
var quiet := false
var wave := false
var ign_snd := true
var form_snd := true
var sink := false              # 融合：火星旋进 target（见文件头）
var sink_k := 0.75
var _sink_p := Vector2.ZERO    # target 在特效层里的位置（每帧更新）

var _t := 0.0
var _delay := 0.0
var _started := false
var _done := false
var _burnt := false
var _ff := -1.0                # 跳过：从哪一刻开始快进（< 0 = 没跳过）
var _ff_th := 0.0
var _mat: ShaderMaterial
var _has := false
var _pal: Array
var _seed := Vector2.ZERO
var _ign := Vector2(0.15, 0.88)
var _cs := Vector2(300, 450)
var _iu := Vector2.ZERO
var _gm := PackedFloat32Array()
var _gp := PackedVector2Array()
var _cell := 12.0
var _m_ign := 0.0              # 点火点的遮罩值（= 整张卡的最低点）
var _m1 := 1.6
var _th := -10.0
var _ta := T_ANT
var _tb := T_BURN
var _edge_k := 1.0
var _saved := {}
var _spin := 1.0               # 这张卡的火星往卡心旋的方向（一张卡里都一样：才看得出是个旋涡）
var _flen := 0.0               # 当前烧边多长（画布像素，按格子估的：生火星用）
var _area := 0.0               # 烧掉了多少面积（0..1）
var _burst_done := false
# 卡的变换（每帧从卡和材质读）
var _xf := Transform2D.IDENTITY
var _host_inv := Transform2D.IDENTITY
var _cpx := Vector2(300, 450)
var _tilt := Vector2.ZERO
var _flip := 0.0
var _lift := 0.0
var _zoom := Vector2.ONE
var _persp := 1300.0
var _ks := 1.0                 # 卡本地像素 → 画布像素
var _kz := 1.0                 # 粒子尺寸系数（按卡在画布上多大收一点）
# 画
var _layer: CanvasLayer
var _host: CanvasItem
var _l_smoke: Node2D
var _l_ash: Node2D
var _l_add: Node2D
var _l_shard: Node2D
var _l_add2: Node2D
var _catch: Control
var _embers: Array = []        # [pos, vel, age, life, size, kind(0 火星 / 1 汇聚 / 2 碎片飞行的火花), ph, r0, a0, spin, _]
var _ash: Array = []           # [pos, vel, age, life, size, rot, rspd, tph, tspd, shape, hot]
var _smoke: Array = []         # [pos, vel, age, life, s0, s1, rot, a]
var _wisps: Array = []         # [pos, vel, age, life, size, ph]
var _wisp_acc := 0.0
var _flash: Array = []         # [pos, age, life, size, kind(0 星 / 1 环 / 2 光团), col]
var _shards: Array = []        # Dictionary：p, off, t0, state(0 未出 / 1 凝出 / 2 飞 / 3 到), trail, side, rot, amount …
var _ember_acc := 0.0
var _ash_acc := 0.0
var _smoke_cd := 0.0
var _got := 0
var _tex_shard: Texture2D
var _shard_tint := Color.WHITE
var _c_canvas := Vector2.ZERO
var _bed: AudioStreamPlayer
var _bed_db := -60.0
var _bed_on := false           # 这一张放了底噪（一波里安静的那几张不放）
var _players: Array[AudioStreamPlayer] = []
var _children: Array = []      # 一波：子消融
var _left := 0
# 攒一批四边形一次画（三角形数组）
var _bv := PackedVector2Array()
var _bu := PackedVector2Array()
var _bc := PackedColorArray()
var _bi := PackedInt32Array()
var _bn := 0


# ====================================================================
# 入口
# ====================================================================

static func play(p_card: Control, opts := {}) -> Node:
	var fx: Node = (load(SELF_PATH) as GDScript).new()
	fx.call("_setup", p_card, opts)
	return fx


## 一波：几张卡错开点着，碎片各回各的品阶牌。opts 同 play；另有 stagger（错开几秒，默认 0.11）、speed（默认 1.2，再乘品阶的）；
## target 可以是 {tier: Control/Vector2/Callable}；shards 可以是 int（每张一样）/ Array（按顺序）/ Callable(card) -> int（默认 Defs.DUP_SHARDS[品阶]）
static func decompose_all(cards: Array, opts := {}) -> Node:
	var w: Node = (load(SELF_PATH) as GDScript).new()
	w.call("_setup_wave", cards, opts)
	return w


## 烧完的卡要接着用（份数还有、换一枚）：消融关掉、淡入 + 弹一下
static func restore(p_card: Control, dur := 0.24) -> void:
	if not is_instance_valid(p_card):
		return
	var m := p_card.material as ShaderMaterial
	if m != null:
		m.set_shader_parameter("dslv_on", 0.0)
		m.set_shader_parameter("dslv_t", -10.0)
		m.set_shader_parameter("dslv_light", 0.0)
		m.set_shader_parameter("dslv_heat", 0.0)
	p_card.self_modulate.a = 1.0
	p_card.modulate.a = 0.0
	var tw := p_card.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(p_card, "modulate:a", 1.0, dur)
	if p_card.has_method("pop"):
		p_card.call("pop", 0.9)


## 消融用的音效名（assets/audio/inherit/<名>.ogg）
static func sound_names() -> Array:
	return ["dissolve_ignite", "dissolve_burn", "dissolve_form", "dissolve_tink"]


## 开页时垫一下（炼化页 enter 时调一次）：读噪声图到 CPU、读火星 / 烟 / 星三张小图（别等到点「分解」那一下），
## 网页上把四条音效注册成采样（不然第一次播放时同步解码、卡在点火那一拍）
static func prime() -> void:
	_load_statics()
	for nm: String in sound_names():
		var p := SND_DIR + nm + ".ogg"
		if not ResourceLoader.exists(p):
			continue
		var st := load(p) as AudioStream
		if st != null and OS.has_feature("web") and not AudioServer.is_stream_registered_as_sample(st):
			AudioServer.register_stream_as_sample(st)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _setup(p_card: Control, opts: Dictionary) -> void:
	card = p_card
	if not is_instance_valid(p_card) or not p_card.is_inside_tree():
		# 卡不在树里（已经被收掉）：什么也不画，下一帧直接 finished（on_arrive 照样把碎片数报完）
		wave = true
		total = maxi(int(opts.get("shards", 0)), 0)
		on_arrive = opts.get("on_arrive", Callable())
		(Engine.get_main_loop() as SceneTree).root.add_child(self)
		(func() -> void:
			if on_arrive.is_valid() and total > 0:
				on_arrive.call(total, total, total)
			shard_arrived.emit(total, total, total)
			_finish()).call_deferred()
		return
	tier = clampi(int(opts.get("tier", p_card.get("tier") if p_card.get("tier") != null else 0)), 0, PAL.size() - 1)
	total = maxi(int(opts.get("shards", Defs.DUP_SHARDS[tier])), 0)
	target = opts.get("target", null)
	on_arrive = opts.get("on_arrive", Callable())
	sfx_fn = opts.get("sfx", Callable())
	lite = bool(opts.get("lite", Vfx.lite))
	speed = maxf(float(opts.get("speed", 1.0)), 0.2) * float(TIER_SPEED[tier])
	skippable = bool(opts.get("skippable", true))
	quiet = bool(opts.get("quiet", false))
	ign_snd = bool(opts.get("ign_snd", true))
	form_snd = bool(opts.get("form_snd", true))
	_delay = float(opts.get("delay", 0.0))
	_edge_k = float(opts.get("edge_k", 1.0))
	_ta = T_ANT / sqrt(speed)
	_tb = T_BURN / speed
	_pal = PAL[tier]
	_seed = opts.get("seed", Vector2(randf(), randf())) as Vector2
	_spin = 1.0 if randf() < 0.5 else -1.0
	if opts.has("spin"):
		_spin = 1.0 if float(opts["spin"]) >= 0.0 else -1.0
	sink = bool(opts.get("sink", false))
	sink_k = clampf(float(opts.get("sink_k", 0.75)), 0.0, 1.0)
	var ig: Variant = opts.get("ignite", null)
	if ig is Vector2:
		_ign = ig as Vector2
		if bool(opts.get("ignite_canvas", false)) and is_instance_valid(card):
			_ign = (card.get_global_transform().affine_inverse() * (ig as Vector2)) / card.size
	else:
		var right := randf() < 0.5
		_ign = Vector2(randf_range(0.8, 0.88) if right else randf_range(0.12, 0.2), randf_range(0.84, 0.9))
	_ign = _ign.clamp(Vector2(0.06, 0.05), Vector2(0.94, 0.95))
	_load_statics()
	var tt := Defs.shard_tex_tier(tier)
	_tex_shard = tt[0] as Texture2D
	_shard_tint = Color.WHITE if bool(tt[1]) else Defs.tier_col(tier)
	# 画特效的那一层：默认自己建一层，压在卡和目标数量牌（顶栏常在更高的层）上面——碎片不能从数量牌底下钻进去
	var vp := card.get_viewport()
	var host: Variant = opts.get("host", null)
	if host is CanvasItem:
		_host = host as CanvasItem
	else:
		_layer = CanvasLayer.new()
		_layer.layer = int(opts.get("layer", _default_layer(card, target)))
		add_child(_layer)
	vp.add_child(self)
	_l_smoke = _mk_layer(false, _draw_smoke)
	_l_ash = _mk_layer(false, _draw_ash)
	_l_add = _mk_layer(true, _draw_add)
	_l_shard = _mk_layer(false, _draw_shards)
	_l_add2 = _mk_layer(true, _draw_add2)
	if skippable and _layer != null:
		_catch = _mk_catcher()
		_layer.add_child(_catch)
	_bed = AudioStreamPlayer.new()
	_bed.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bed)
	# 碎片：画面上几颗（数量多就一颗代表几个；加起来 = total）
	var vis := clampi(roundi(sqrt(float(total)) * 1.6), 1, 10) if total > 0 else 0
	vis = mini(vis, total)
	for i in vis:
		var amt := total / vis + (1 if i < total % vis else 0)
		_shards.append({"amount": amt, "state": 0, "trail": PackedVector2Array(), "side": -1.0 if (i % 2 == 0) else 1.0, "rot": randf_range(-0.3, 0.3), "p": Vector2.ZERO, "off": Vector2.ZERO})
	if _delay <= 0.0:
		_start()


static func _layer_of(n: Variant) -> int:
	if n is CanvasItem and is_instance_valid(n):
		var cl := (n as CanvasItem).get_canvas_layer_node()
		return cl.layer if cl != null else 0
	return -1000


static func _default_layer(p_card: Control, tgt: Variant) -> int:
	var l := maxi(_layer_of(p_card), 0)
	if tgt is Dictionary:
		for v: Variant in (tgt as Dictionary).values():
			l = maxi(l, _layer_of(v))
	else:
		l = maxi(l, _layer_of(tgt))
	return l + 1


func _setup_wave(cards: Array, opts: Dictionary) -> void:
	wave = true
	var stagger := float(opts.get("stagger", 0.11))
	var sp := float(opts.get("speed", 1.2))
	var tgt: Variant = opts.get("target", null)
	var sh: Variant = opts.get("shards", null)
	var host_vp: Viewport = null
	var n := 0
	_tink_step = 0
	for i in cards.size():
		var c := cards[i] as Control
		if not is_instance_valid(c):
			continue
		if host_vp == null:
			host_vp = c.get_viewport()
		var t := int(c.get("tier")) if c.get("tier") != null else 0
		var sub := opts.duplicate()
		sub["tier"] = t
		sub["delay"] = float(opts.get("delay", 0.0)) + stagger * float(n) + randf_range(0.0, 0.035)
		sub["speed"] = sp * randf_range(0.94, 1.06)
		sub["skippable"] = false
		sub["quiet"] = n > 0
		sub["ign_snd"] = n % 2 == 0          # 点火声隔一张放一次（十张 0.11 秒一张地「呼」像机关枪）
		sub["form_snd"] = n % 3 == 0
		sub["seed"] = Vector2(randf(), randf())
		sub.erase("ignite")
		if tgt is Dictionary:
			sub["target"] = (tgt as Dictionary).get(t, null)
		if not opts.has("layer"):
			sub["layer"] = _default_layer(c, tgt)
		if sh is Array:
			sub["shards"] = int((sh as Array)[i]) if i < (sh as Array).size() else int(Defs.DUP_SHARDS[t])
		elif sh is Callable:
			sub["shards"] = int((sh as Callable).call(c))
		elif sh != null:
			sub["shards"] = int(sh)
		else:
			sub["shards"] = int(Defs.DUP_SHARDS[t])
		var ch: Node = play(c, sub)
		_children.append(ch)
		ch.connect("finished", _child_done)
		n += 1
	_left = n
	if host_vp == null:
		_finish.call_deferred()
		return
	host_vp.add_child(self)
	if bool(opts.get("skippable", true)):
		_layer = CanvasLayer.new()
		var c0: Control = null
		for c: Variant in cards:
			if is_instance_valid(c):
				c0 = c as Control
				break
		_layer.layer = _default_layer(c0, tgt) + 1
		add_child(_layer)
		_catch = _mk_catcher()
		_layer.add_child(_catch)


func _child_done() -> void:
	_left -= 1
	if _left <= 0:
		_finish()


func _mk_layer(additive: bool, cb: Callable) -> Node2D:
	var n := Node2D.new()
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		n.material = m
	n.draw.connect(cb)
	if _layer != null:
		_layer.add_child(n)
	else:
		_host.add_child(n)
	return n


func _mk_catcher() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.gui_input.connect(func(e: InputEvent) -> void:
		# 只认左键 / 手指按下（滚轮、右键、别的设备的杂事件不算）
		var mb := e as InputEventMouseButton
		var st := e as InputEventScreenTouch
		if (mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT) or (st != null and st.pressed):
			skip_log.append("%s device=%d pos=%s" % [e.as_text(), e.device, str((e as InputEventMouseButton).position if mb != null else (e as InputEventScreenTouch).position)])
			skip())
	return c


# ====================================================================
# 静态资源：噪声（CPU 读）、火星 / 烟 / 星 三张小图
# ====================================================================

static func _load_statics() -> void:
	if _nraw.is_empty():
		var img: Image = null
		if ResourceLoader.exists(NOISE_CPU_PATH):
			var ci := load(NOISE_CPU_PATH) as Image
			if ci != null:
				img = ci.duplicate() as Image
		if img == null:
			var tex := load(NOISE_PATH) as Texture2D
			img = tex.get_image() if tex != null else null
		if img != null:
			if img.is_compressed():
				img.decompress()
			img.clear_mipmaps()
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			_nw = img.get_width()
			_nraw = img.get_data()
	if _dot == null and ResourceLoader.exists(DOT_PATH):
		_dot = load(DOT_PATH) as Texture2D
	if _smoke_tex == null and ResourceLoader.exists(SMOKE_PATH):
		_smoke_tex = load(SMOKE_PATH) as Texture2D
	if _star == null and ResourceLoader.exists(STAR_PATH):
		_star = load(STAR_PATH) as Texture2D
	# 下面是图片缺了时的兜底（逐像素生成，慢：~40 ms）
	if _dot == null:
		var n := 32
		var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
				var a := exp(-d * d * 4.2) * (1.0 - smoothstep(0.85, 1.0, d))
				im.set_pixel(x, y, Color(1, 1, 1, a))
		im.generate_mipmaps()
		_dot = ImageTexture.create_from_image(im)
	if _smoke_tex == null:
		_smoke_tex = _dot
	if _star == null:
		_star = _dot


## 噪声贴图双线性取样（和 GPU 的 filter_linear + repeat 一样；CPU 那份是 256²，相当于 GPU 的第 1 级 mipmap）
static func _nz(u: float, v: float, ch: int) -> float:
	if _nraw.is_empty():
		return 0.47
	var w := _nw
	var x := u * w - 0.5
	var y := v * w - 0.5
	var xf := floorf(x)
	var yf := floorf(y)
	var fx := x - xf
	var fy := y - yf
	var x0 := posmod(int(xf), w)
	var y0 := posmod(int(yf), w)
	var x1 := (x0 + 1) % w
	var y1 := (y0 + 1) % w
	var r0 := y0 * w * 4 + ch
	var r1 := y1 * w * 4 + ch
	var a := float(_nraw[r0 + x0 * 4])
	var b := float(_nraw[r0 + x1 * 4])
	var c := float(_nraw[r1 + x0 * 4])
	var d := float(_nraw[r1 + x1 * 4])
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy) / 255.0


## = dslv_eval(lp).x（着色器）：lp = 卡本地坐标
func _field(lp: Vector2) -> float:
	var lpc := lp.clamp(Vector2.ZERO, _cs)
	var cu := lp / _cs.x
	var d := ((lpc / _cs.x - _iu) * Vector2(1.0, 0.9)).length()
	var sdn := minf(minf(lpc.x, _cs.x - lpc.x), minf(lpc.y, _cs.y - lpc.y)) / _cs.x
	var rx := clampf(sdn / RIMW, 0.0, 1.0)
	var rim := RIM * (1.0 - rx * rx * (3.0 - 2.0 * rx))
	var ug := cu * NG + _seed + OG
	var ng := (_nz(ug.x, ug.y, 1) - 0.5) / 0.226
	var ur := cu * NS + _seed
	var nr := (_nz(ur.x, ur.y, 0) - 0.466) / 0.12
	var ub := cu * S2 + _seed + O2
	var nb := (_nz(ub.x, ub.y, 2) - 0.46) / 0.137
	var ui := cu * NI + _seed * 1.7 + OI
	var isl := smoothstep(0.74, 0.98, _nz(ui.x, ui.y, 1) + nr * 0.06)
	return d + AMP * (WG * ng + WR * nr) * smoothstep(0.0, RAMP, d) + AMP * W2 * nb * smoothstep(0.0, RAMP2, d) \
			- isl * ISL * smoothstep(0.25, 0.5, d) - rim


## 整张卡的遮罩算成格子表、按 m 排好（PackedFloat64Array 原生排序：键 = 量化的 m × 4096 + 格子号）。
## 分几帧建（_grid_step 每次 rows 行）；建完 _grid_ready，_m1 = 整张卡遮罩的最高（加一点：格子中心之间还会更高）
var _grid_keys := PackedFloat64Array()
var _grid_pos := PackedVector2Array()
var _grid_row := 0
var _grid_gx := 0
var _grid_gy := 0
var _grid_ready := false

func _grid_begin() -> void:
	_grid_gx = GRID_X
	_grid_gy = maxi(roundi(GRID_X * _cs.y / maxf(_cs.x, 1.0)), 4)
	_cell = _cs.x / _grid_gx
	_grid_keys.resize(_grid_gx * _grid_gy)
	_grid_pos.resize(_grid_gx * _grid_gy)
	_grid_row = 0
	_grid_ready = false
	prof_grid_ms = 0.0


func _grid_step(rows: int) -> void:
	if _grid_ready:
		return
	var t0 := Time.get_ticks_usec()
	var gx := _grid_gx
	var gy := _grid_gy
	var j1 := mini(_grid_row + rows, gy)
	for j in range(_grid_row, j1):
		for i in gx:
			var k := j * gx + i
			var p := Vector2((i + 0.5) * _cs.x / gx, (j + 0.5) * _cs.y / gy)
			_grid_pos[k] = p
			_grid_keys[k] = floor((_field(p) + 10.0) * 20000.0) * 4096.0 + k
	_grid_row = j1
	if _grid_row >= gy:
		var n := gx * gy
		_grid_keys.sort()
		_gm.resize(n)
		_gp.resize(n)
		for q in n:
			var key := _grid_keys[q]
			_gm[q] = float(floor(key / 4096.0)) / 20000.0 - 10.0
			_gp[q] = _grid_pos[int(fmod(key, 4096.0))]
		_m1 = _gm[n - 1] + 0.05
		_grid_ready = true
	prof_grid_ms += float(Time.get_ticks_usec() - t0) / 1000.0


## 烧掉面积 a（0..1）时的阈值：表的分位数（第 0 个 = 点火点）
func _th_at(a: float) -> float:
	var n := _gm.size()
	if n == 0:
		return _m_ign
	var fi := clampf(a, 0.0, 1.0) * float(n)
	var i0 := int(fi)
	if i0 >= n:
		return _gm[n - 1]
	var lo := _m_ign if i0 == 0 else _gm[i0 - 1]
	return lerpf(minf(lo, _gm[i0]), _gm[i0], fi - float(i0))


# ====================================================================
# 时间线
# ====================================================================

func _start() -> void:
	_started = true
	if not is_instance_valid(card):
		_finish()
		return
	_mat = card.material as ShaderMaterial
	if card_shader != null and _mat != null and _mat.shader != card_shader:
		_swap_shader(_mat, card_shader)
	_has = _mat != null and _shader_has(_mat.shader, "dslv_t")
	_cs = card.size
	_iu = _ign * Vector2(1.0, _cs.y / _cs.x)
	_m_ign = _field(_ign * _cs)
	_grid_begin()
	_grid_step(GRID_ROWS)
	_th = _m_ign - 0.05
	for k in ["hover_tilt", "lift", "glow", "ext_tilt"]:
		_saved[k] = card.get(k)
	_saved["mouse_filter"] = card.mouse_filter
	card.set("hover_tilt", false)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_read_card()
	if _has:
		var px := 1.0
		var vp := card.get_viewport()
		if vp != null:
			px = vp.get_final_transform().get_scale().x
		# 小卡（一波里 0.42 倍那种）烧边收窄一点：边宽按界面像素是定的，小卡上会糊成一大片
		var wk := clampf(sqrt(_ks * _cs.x / 255.0), 0.65, 1.0) * _edge_k
		_mat.set_shader_parameter("dslv_on", 1.0)
		_mat.set_shader_parameter("dslv_card", _cs)
		_mat.set_shader_parameter("dslv_margin", float(card.get("margin")) * _cs.x if card.get("margin") != null else 0.25 * _cs.x)
		_mat.set_shader_parameter("dslv_ign", _ign)
		_mat.set_shader_parameter("dslv_seed", _seed)
		_mat.set_shader_parameter("dslv_px", px)
		_mat.set_shader_parameter("dslv_wk", wk)
		_mat.set_shader_parameter("dslv_core", _pal[0])
		_mat.set_shader_parameter("dslv_hot", _pal[1])
		_mat.set_shader_parameter("dslv_deep", _pal[2])
		_mat.set_shader_parameter("dslv_char", _pal[3])
		_mat.set_shader_parameter("dslv_noise", load(NOISE_PATH))
	_push(0.0, 0.0)
	_layout_shards()


static func _shader_has(sh: Shader, nm: String) -> bool:
	if sh == null:
		return false
	var key := "%d:%s" % [sh.get_instance_id(), nm]
	if _has_cache.has(key):
		return bool(_has_cache[key])
	var ok := false
	for u: Dictionary in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == nm:
			ok = true
			break
	_has_cache[key] = ok
	return ok


static func _swap_shader(m: ShaderMaterial, sh: Shader) -> void:
	var vals := {}
	if m.shader != null:
		for u: Dictionary in m.shader.get_shader_uniform_list():
			var nm := str(u.get("name", ""))
			vals[nm] = m.get_shader_parameter(nm)
	m.shader = sh
	for nm: String in vals:
		if vals[nm] != null:
			m.set_shader_parameter(nm, vals[nm])


func _push(heat: float, light: float) -> void:
	if _mat == null:
		return
	if _has:
		_mat.set_shader_parameter("dslv_t", _th)
		_mat.set_shader_parameter("dslv_time", _t)
		_mat.set_shader_parameter("dslv_heat", heat)
		_mat.set_shader_parameter("dslv_light", light)
	elif is_instance_valid(card):
		# 卡的着色器还没接消融：只跟着烧的进度淡掉
		card.self_modulate.a = 1.0 - smoothstep(_m_ign + 0.2, _m1 - 0.2, _th)


func _process(dt: float) -> void:
	if wave:
		return
	var pt := Time.get_ticks_usec()
	_tick(dt)
	prof_us += Time.get_ticks_usec() - pt
	prof_n += 1


func _tick(dt: float) -> void:
	dt = minf(dt, 0.05)
	if not _started:
		_delay -= dt
		if _delay <= 0.0:
			_start()
		return
	_t += dt
	var card_ok := is_instance_valid(card) and card.is_inside_tree()
	if card_ok:
		_read_card()
	if sink and (typeof(target) != TYPE_OBJECT or is_instance_valid(target)):
		_sink_p = _target_pos()      # 光核没了（页被关掉）就停在最后那一点
	var tpop := _ta + _tb * T_POP
	if _ff >= 0.0:
		# 跳过：快进烧完（不再生粒子），然后收尾
		if not _burnt and card_ok:
			var k := clampf((_t - _ff) / T_SKIP, 0.0, 1.0)
			_th = lerpf(_ff_th, _m1, k * (2.0 - k))
			_push(0.0, 0.35 * (1.0 - k))
			if k >= 1.0:
				_end_burn()
				_finish()
		elif not _done:
			if not _burnt:
				_end_burn()
			_finish()
	elif not _burnt and card_ok:
		var heat := 0.0
		var light := 0.0
		var lk := float(card.size.x) / 300.0
		if _t < _ta:
			# 起势：抬一点、晃两下、辉光亮一点、点火点发红；阈值从点火点往下 0.05 推到正好点火点（起势结束那一下烧穿第一个洞，就在发红那一点上）。
			# 遮罩表这几帧里建完
			var u := _t / _ta
			_grid_step(GRID_ROWS)
			_th = lerpf(_m_ign - 0.05, _m_ign, 1.0 - (1.0 - u) * (1.0 - u))
			heat = smoothstep(0.0, 0.75, u)
			var bell := sin(u * PI)
			card.set("ext_tilt", (_saved["ext_tilt"] as Vector2) + Vector2(sin(_t * 47.0) * 0.05, sin(_t * 37.0 + 1.3) * 0.032) * bell)
			card.set("lift", float(_saved["lift"]) - 15.0 * lk * _ease_out_back(u))
			card.set("glow", float(_saved["glow"]) + 0.35 * smoothstep(0.0, 1.0, u))
			light = 0.35 * u
			if u > 0.5 and randf() < 0.35:
				_spawn_ember(_ign * _cs + Vector2(randf_range(-4, 4), randf_range(-4, 4)) * lk, false, 0.6)
		else:
			var u := clampf((_t - _ta) / _tb, 0.0, 1.0)
			_grid_step(1000)
			# 按面积推：a = u^1.5（起火慢、越烧越快，最后 10% 的面积只占 ~6% 的时间：不会剩细条拖着烧）
			_area = pow(u, 1.5)
			_th = _th_at(_area)
			heat = 1.0 - smoothstep(0.0, 0.3, u)
			light = (0.35 + 0.65 * smoothstep(0.0, 0.15, u)) * (1.0 - smoothstep(0.7, 1.0, u))
			card.set("ext_tilt", _saved["ext_tilt"])
			card.set("lift", float(_saved["lift"]) - lk * (15.0 + 7.0 * u))
			card.set("glow", float(_saved["glow"]) + 0.35 * (1.0 - smoothstep(0.0, 0.4, u)))
			_emit(dt, u)
			if not _burst_done and _t >= tpop - T_GATHER / speed:
				_burst_done = true
				_gather_burst()
			if u >= 1.0:
				_end_burn()
		_push(heat, light)
	elif not _burnt:
		_end_burn()
	_sound_timeline()
	# 碎片
	for i in _shards.size():
		var s: Dictionary = _shards[i]
		var tp := tpop + T_STAG * float(i)
		if int(s["state"]) == 0 and _t >= tp and _ff < 0.0:
			s["state"] = 1
			s["t0"] = _t
			s["p"] = _c_canvas
			_flash.append([_c_canvas + (s["off"] as Vector2), 0.0, 0.3, 58.0 * _kz, 0, _pal[0]])
			_flash.append([_c_canvas + (s["off"] as Vector2) * 0.6, 0.0, 0.2, 22.0 * _kz, 2, _pal[1]])
		elif int(s["state"]) == 1:
			# 从卡心弹到自己的位置（冲过一点再回来），停一下上下浮
			var pu := clampf((_t - float(s["t0"])) / 0.16, 0.0, 1.0)
			s["p"] = _c_canvas + (s["off"] as Vector2) * _ease_out_back(pu) + Vector2(0.0, sin((_t - float(s["t0"])) * 9.0 + float(i)) * 2.0 * _kz)
			if _t >= float(s["t0"]) + T_HOLD:
				_begin_fly(s)
		elif int(s["state"]) == 2:
			_fly(s, dt)
	if not _done and _burnt and _ff < 0.0 and _all_arrived():
		_finish()
	_step_particles(dt)
	_l_smoke.queue_redraw()
	_l_ash.queue_redraw()
	_l_add.queue_redraw()
	_l_shard.queue_redraw()
	_l_add2.queue_redraw()
	if _done and _embers.is_empty() and _ash.is_empty() and _smoke.is_empty() and _flash.is_empty() and _wisps.is_empty() \
			and (_bed == null or not _bed.playing):
		queue_free()


func _all_arrived() -> bool:
	for s: Dictionary in _shards:
		if int(s["state"]) != 3:
			return false
	return true


func _read_card() -> void:
	_xf = card.get_global_transform_with_canvas()
	if _host != null:
		_host_inv = _host.get_global_transform_with_canvas().affine_inverse()
	_ks = _xf.get_scale().x
	_kz = clampf(_ks * _cs.x / 255.0, 0.55, 1.15)
	if _mat != null:
		_cpx = _v2(_mat.get_shader_parameter("card_px"), card.size)
		_tilt = _v2(_mat.get_shader_parameter("tilt"), Vector2.ZERO)
		_zoom = _v2(_mat.get_shader_parameter("zoom"), Vector2.ONE)
		var fl: Variant = _mat.get_shader_parameter("flip")
		_flip = float(fl) if fl != null else 0.0
		var li: Variant = _mat.get_shader_parameter("lift")
		_lift = float(li) if li != null else 0.0
		var pe: Variant = _mat.get_shader_parameter("persp")
		_persp = float(pe) if pe != null else 1300.0
	_c_canvas = _to_canvas(_cs * 0.5)


static func _v2(v: Variant, dflt: Vector2) -> Vector2:
	return v as Vector2 if v is Vector2 else dflt


static func _wrap_yaw(y: float) -> float:
	var a := atan2(sin(y), cos(y))
	if a > PI * 0.5:
		a -= PI
	elif a < -PI * 0.5:
		a += PI
	return a


## 卡本地坐标 → 特效层坐标（照卡着色器的顶点变换：倾斜 / 透视 / 抬起 / 压扁）
func _to_canvas(lp: Vector2) -> Vector2:
	var c := _cpx * 0.5
	var p := (lp - c) * _zoom
	var k := _cpx.x / 300.0
	var yaw := _wrap_yaw(_tilt.x + _flip * PI)
	var qx := p.x * cos(yaw)
	var qz := p.x * sin(yaw)
	var cp := cos(_tilt.y)
	var sp := sin(_tilt.y)
	var qy := p.y * cp - qz * sp
	var qz2 := p.y * sp + qz * cp
	var f := _persp * k
	var s := f / maxf(f + qz2, 1.0)
	return _host_inv * (_xf * (c + Vector2(qx, qy) * s + Vector2(0.0, _lift)))


func _end_burn() -> void:
	_burnt = true
	_th = _m1 + 1.0
	_push(0.0, 0.0)
	if is_instance_valid(card):
		card.set("ext_tilt", _saved.get("ext_tilt", Vector2.ZERO))
		card.set("lift", _saved.get("lift", 0.0))
		card.set("glow", _saved.get("glow", 0.0))
		card.set("hover_tilt", _saved.get("hover_tilt", true))
		card.mouse_filter = _saved.get("mouse_filter", Control.MOUSE_FILTER_PASS)
		# 烧没了就别再画（全透明的卡还会把整个卡片着色器 + 消融那二十几次查表跑一遍）；restore() 会把 modulate 淡回来
		card.modulate.a = 0.0
	_fade_bed(0.18 if _ff < 0.0 else 0.06)
	# 最后一点烟
	if not lite and _ff < 0.0:
		for i in 2:
			_spawn_smoke(_cs * Vector2(randf_range(0.3, 0.7), randf_range(0.35, 0.75)), 1.3)


func _finish() -> void:
	if _done:
		return
	_done = true
	if _catch != null:
		_catch.queue_free()
		_catch = null
	finished.emit()
	if wave:
		queue_free()


## 快进到结尾：卡 0.12 秒内烧完，剩下的碎片当场全到（数量牌闪一下、叮一声），粒子 0.15 秒淡掉；finished 在烧完那一下发
func skip() -> void:
	if wave:
		for ch: Node in _children:
			if is_instance_valid(ch):
				ch.call("skip")
		return
	if _done or _ff >= 0.0:
		return
	if not _started:
		_start()
	_grid_step(1000)
	_ff = _t
	_ff_th = _th if _th > -5.0 else _m_ign - 0.05
	if _catch != null:
		_catch.queue_free()
		_catch = null
	_fade_bed(0.06)
	var left := false
	for s: Dictionary in _shards:
		if int(s["state"]) != 3:
			_arrive(s, true)
			left = true
	if left:
		_arrive_fx(1.0 + 0.03 * float(_shards.size()))
	for arr: Array in [_embers, _ash, _smoke, _wisps]:
		for e: Array in arr:
			e[3] = minf(float(e[3]), float(e[2]) + 0.15)
	if not is_instance_valid(card) or not card.is_inside_tree():
		_burnt = true
		_finish()


# ====================================================================
# 粒子：生
# ====================================================================

## 烧边上的格子：m ∈ [a, b) 的那一段（排好序的表上二分）
func _band(a: float, b: float) -> Vector2i:
	return Vector2i(_gm.bsearch(a, true), _gm.bsearch(b, true))


## 在格子里挑离阈值最近的一点（格子 ~14 本地像素，试三个点）
func _pick_on(i0: int, i1: int, want: float) -> Vector2:
	var c := _gp[randi_range(i0, i1 - 1)]
	var best := c
	var bd := 1e9
	for k in 3:
		var p := c + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)) * _cell
		var d := absf(_field(p) - want)
		if d < bd:
			bd = d
			best = p
	return best


func _emit(dt: float, u: float) -> void:
	var cap_e := EMBER_CAP / (2 if lite else 1)
	var cap_a := ASH_CAP / (2 if lite else 1)
	var dens := 0.5 if lite else 1.0
	# 烧边多长（画布像素）：带里的格子数 × 格子面积 / 带宽
	var b := _band(_th - 0.012, _th + 0.006)
	var cnt := b.y - b.x
	var bw := 0.018 * _cs.x
	_flen = float(cnt) * _cell * _cell / maxf(bw, 1.0) * _ks
	if cnt > 0:
		_ember_acc += _flen * EMBER_D * dens * dt
		# 凝之前那一段：火星大多往卡心旋（一张卡一个方向，看得出是个旋涡）
		var gather := (0.9 if u > 0.7 else smoothstep(0.45, 0.7, u) * 0.6) if not _shards.is_empty() else 0.0
		while _ember_acc >= 1.0:
			_ember_acc -= 1.0
			if _embers.size() < cap_e:
				_spawn_ember(_pick_on(b.x, b.y, _th), randf() < gather, 1.0)
		_wisp_acc += _flen * WISP_D * dens * dt
		while _wisp_acc >= 1.0:
			_wisp_acc -= 1.0
			if _wisps.size() < WISP_CAP / (2 if lite else 1):
				var wp := _to_canvas(_pick_on(b.x, b.y, _th + 0.004))
				_wisps.append([wp, Vector2(randf_range(-12.0, 12.0), randf_range(-70.0, -30.0)) * _kz, 0.0, randf_range(0.16, 0.3), randf_range(6.0, 11.0) * _kz, randf() * TAU])
	var ba := _band(_th - 0.05, _th - 0.012)
	if ba.y > ba.x:
		_ash_acc += _flen * ASH_D * dens * dt
		while _ash_acc >= 1.0:
			_ash_acc -= 1.0
			if _ash.size() < cap_a:
				_spawn_ash(_pick_on(ba.x, ba.y, _th - 0.03))
	# 烟：等起势那圈辉光退了再冒（暗烟压在亮辉光上像脏手印）
	_smoke_cd -= dt
	if u > 0.3 and _smoke_cd <= 0.0 and _smoke.size() < SMOKE_CAP / (2 if lite else 1):
		_smoke_cd = (0.15 if not lite else 0.28) / speed
		var bs := _band(-10.0, _th - 0.06)
		if bs.y > 0:
			_spawn_smoke(_gp[randi_range(0, bs.y - 1)], 1.0)


## 凝出来前 T_GATHER 秒：从还在烧的边（没有就从刚烧没的地方）一把火星一齐往卡心旋
func _gather_burst() -> void:
	if _shards.is_empty() or _gm.is_empty():
		return
	var n := GATHER_BURST / (2 if lite else 1)
	var b := _band(_th - 0.03, _th + 0.01)
	if b.y <= b.x:
		b = Vector2i(maxi(_gm.bsearch(_th, true) - 40, 0), _gm.bsearch(_th, true))
	if b.y <= b.x:
		return
	for i in n:
		_spawn_ember(_pick_on(b.x, b.y, _th), true, 1.0)


func _spawn_ember(lp: Vector2, gather: bool, k: float) -> void:
	var p := _to_canvas(lp)
	var away := (lp - _ign * _cs).normalized()     # 往没烧的那边；火星往烧没的那边（反方向）+ 往上飘
	var dir := (_xf.basis_xform(-away)).normalized()
	var v := Vector2(randf_range(-50.0, 50.0), randf_range(-200.0, -80.0)) * _kz + dir * randf_range(10.0, 60.0) * _kz
	var life := randf_range(0.28, 0.62) * k
	var e: Array = [p, v, 0.0, life, randf_range(1.2, 2.6) * _kz * (0.8 if k < 1.0 else 1.0), 0, randf() * TAU, 0.0, 0.0, 0.0, -1]
	if gather and not _shards.is_empty():
		# 汇聚：绕着卡心转着收进去，正好在第一颗碎片凝出来那一下到
		var rel := p - _c_canvas
		e[5] = 1
		e[7] = rel.length()
		e[8] = rel.angle()
		e[9] = _spin * randf_range(3.5, 5.5)
		var tpop := _ta + _tb * T_POP
		e[3] = clampf(tpop - _t + randf_range(-0.03, 0.05), 0.2, 0.9)
		e[4] = randf_range(2.5, 3.5) * _kz
	elif sink and k >= 1.0 and randf() < sink_k:
		# 融合：绕着 target（光核）转着收进去
		var rs := p - _sink_p
		e[5] = 3
		e[7] = rs.length()
		e[8] = rs.angle()
		e[9] = _spin * randf_range(2.2, 3.6)
		e[3] = randf_range(0.45, 0.75)
		e[4] = randf_range(2.0, 3.2) * _kz
	_embers.append(e)


func _spawn_ash(lp: Vector2) -> void:
	var p := _to_canvas(lp)
	var sz := randf_range(2.2, 5.6) * _kz
	var shape := PackedVector2Array()
	var a0 := randf() * TAU
	for i in 4:
		var a := a0 + TAU * float(i) / 4.0 + randf_range(-0.45, 0.45)
		shape.append(Vector2.from_angle(a) * randf_range(0.55, 1.0))
	var away := (lp - _ign * _cs).normalized()
	var dir := (_xf.basis_xform(-away)).normalized()
	_ash.append([p, Vector2(randf_range(-40.0, 40.0), randf_range(-85.0, -30.0)) * _kz + dir * 25.0 * _kz, 0.0, randf_range(0.9, 1.75), sz,
			randf() * TAU, randf_range(2.0, 6.5) * (1.0 if randf() < 0.5 else -1.0), randf() * TAU, randf_range(3.0, 8.0), shape, randf_range(0.6, 1.0)])


func _spawn_smoke(lp: Vector2, k: float) -> void:
	_smoke.append([_to_canvas(lp), Vector2(randf_range(-14.0, 14.0), randf_range(-48.0, -24.0)) * _kz, 0.0, randf_range(1.4, 2.2) * k,
			randf_range(22.0, 34.0) * _kz, randf_range(70.0, 100.0) * _kz, randf() * TAU, randf_range(0.06, 0.1) * (0.8 if lite else 1.0)])


# ====================================================================
# 粒子：动
# ====================================================================

## 旋度场似的漂（两层正弦的流函数取旋度，便宜、没有散度：火星不会聚成一坨）
func _curl(p: Vector2, t: float) -> Vector2:
	var ax := p.x * 0.012 + t * 0.8
	var ay := p.y * 0.015 - t * 0.6
	var bx := p.x * 0.029 - t * 1.3
	var by := p.y * 0.024 + t * 1.1
	return Vector2(sin(ax) * cos(ay) + 0.5 * sin(bx) * cos(by), -cos(ax) * sin(ay) - 0.5 * cos(bx) * sin(by))


func _step_particles(dt: float) -> void:
	var i := 0
	while i < _embers.size():
		var e: Array = _embers[i]
		var age := float(e[2]) + dt
		e[2] = age
		if age >= float(e[3]):
			_embers.remove_at(i)
			continue
		if int(e[5]) == 1 or int(e[5]) == 3:
			# 汇聚：绕着卡心（3 = 融合的光核）转着收进去（越近转得越快：角度按 u^0.7 走，半径按 1 − u^1.4 收）
			var u := age / float(e[3])
			var r := float(e[7]) * (1.0 - pow(u, 1.4))
			var a := float(e[8]) + float(e[9]) * pow(u, 0.7)
			var np := (_c_canvas + Vector2.from_angle(a) * r * Vector2(1.0, 0.88)) if int(e[5]) == 1 else (_sink_p + Vector2.from_angle(a) * r)
			e[1] = (np - (e[0] as Vector2)) / maxf(dt, 0.001)
			e[0] = np
		else:
			var v: Vector2 = e[1]
			v += (Vector2(0.0, -240.0) * _kz + _curl(e[0] as Vector2, _t + float(e[6])) * 110.0 * _kz) * dt
			v *= exp(-1.2 * dt)
			e[1] = v
			e[0] = (e[0] as Vector2) + v * dt
		i += 1
	i = 0
	while i < _ash.size():
		var a: Array = _ash[i]
		var age2 := float(a[2]) + dt
		a[2] = age2
		if age2 >= float(a[3]):
			_ash.remove_at(i)
			continue
		var u2 := age2 / float(a[3])
		var v2: Vector2 = a[1]
		var buoy := lerpf(-80.0, 30.0, u2)
		v2 += (Vector2(0.0, buoy) * _kz + _curl((a[0] as Vector2) * 0.8, _t * 0.7 + float(a[7])) * 150.0 * _kz) * dt
		v2 *= exp(-1.1 * dt)
		a[1] = v2
		a[0] = (a[0] as Vector2) + v2 * dt
		a[5] = float(a[5]) + float(a[6]) * dt
		i += 1
	i = 0
	while i < _smoke.size():
		var s: Array = _smoke[i]
		var age3 := float(s[2]) + dt
		s[2] = age3
		if age3 >= float(s[3]):
			_smoke.remove_at(i)
			continue
		var v3: Vector2 = s[1]
		v3 += _curl((s[0] as Vector2) * 0.5, _t * 0.4 + float(s[6])) * 30.0 * _kz * dt
		s[1] = v3
		s[0] = (s[0] as Vector2) + v3 * dt
		s[6] = float(s[6]) + dt * 0.3
		i += 1
	i = 0
	while i < _wisps.size():
		var w: Array = _wisps[i]
		w[2] = float(w[2]) + dt
		if float(w[2]) >= float(w[3]):
			_wisps.remove_at(i)
			continue
		var vw: Vector2 = w[1]
		vw += (Vector2(0.0, -140.0) * _kz + _curl(w[0] as Vector2, _t * 1.4 + float(w[5])) * 120.0 * _kz) * dt
		w[1] = vw
		w[0] = (w[0] as Vector2) + vw * dt
		i += 1
	i = 0
	while i < _flash.size():
		var f: Array = _flash[i]
		f[1] = float(f[1]) + dt
		if float(f[1]) >= float(f[2]):
			_flash.remove_at(i)
			continue
		i += 1


# ====================================================================
# 碎片
# ====================================================================

## 碎片凝在卡心周围一小圈（一颗就在正中）
func _layout_shards() -> void:
	var n := _shards.size()
	var slots: Array = []
	for i in n:
		slots.append(i)
	slots.shuffle()
	for i in n:
		# 黄金角螺线排一小团：第一颗在正中，越往后越靠外（凝出来的顺序是乱的）
		var k := int(slots[i])
		var r := 0.0 if n <= 1 else (20.0 + 19.0 * sqrt(float(k)))
		var a := float(k) * 2.39996 + randf_range(-0.2, 0.2)
		(_shards[i] as Dictionary)["off"] = Vector2.from_angle(a) * r * Vector2(1.0, 0.9) * _kz


func _target_pos() -> Vector2:
	var t: Variant = target
	if t is Callable:
		t = (t as Callable).call() if (t as Callable).is_valid() else null
	if typeof(t) == TYPE_OBJECT and not is_instance_valid(t):
		t = null          # 数量牌 / 光核已经没了（页被关掉）：对已释放的对象用 is 会报错
	if t is Control:
		var c := t as Control
		return _host_inv * (c.get_global_transform_with_canvas() * (c.size * 0.5))
	if t is Vector2:
		if is_instance_valid(card):
			return _host_inv * (card.get_canvas_transform() * (t as Vector2))
		return t as Vector2
	return _c_canvas + Vector2(0.0, -420.0)


func _begin_fly(s: Dictionary) -> void:
	s["state"] = 2
	s["from"] = s["p"]
	s["tf"] = 0.0
	var to := _target_pos()
	var dist := ((s["p"] as Vector2) - to).length()
	s["dur"] = clampf(0.36 + dist / 2400.0, 0.4, 0.68) * randf_range(0.94, 1.06)
	var side := float(s["side"])
	# 弧线：先顺着凝出来的方向往外甩一点、左右交替地拐，再从目标下方斜着收进去（一颗颗的弧各不相同，不排成一队）
	var outd := (s["off"] as Vector2).normalized() if (s["off"] as Vector2).length() > 1.0 else Vector2.from_angle(randf() * TAU)
	s["c1"] = (s["p"] as Vector2) + (outd * randf_range(60.0, 120.0) + Vector2(side * randf_range(60.0, 170.0), randf_range(-20.0, -120.0))) * _kz
	s["c2off"] = Vector2(side * randf_range(40.0, 150.0), randf_range(90.0, 200.0))


func _fly(s: Dictionary, dt: float) -> void:
	var tf := float(s["tf"]) + dt
	s["tf"] = tf
	var u := clampf(tf / float(s["dur"]), 0.0, 1.0)
	var e := u * u * (2.0 - u)
	var p0: Vector2 = s["from"]
	var p3 := _target_pos()
	var p1: Vector2 = s["c1"]
	var p2: Vector2 = p3 + (s["c2off"] as Vector2)
	var w := 1.0 - e
	var p := p0 * (w * w * w) + p1 * (3.0 * w * w * e) + p2 * (3.0 * w * e * e) + p3 * (e * e * e)
	s["p"] = p
	var tr: PackedVector2Array = s["trail"]
	tr.insert(0, p)
	if tr.size() > 12:
		tr.resize(12)
	s["trail"] = tr
	if randf() < (0.25 if lite else 0.55):
		var v := Vector2(randf_range(-30.0, 30.0), randf_range(-30.0, 10.0))
		_embers.append([p + Vector2(randf_range(-4, 4), randf_range(-4, 4)), v, 0.0, randf_range(0.25, 0.45), randf_range(0.9, 1.7) * _kz, 2, randf() * TAU, 0.0, 0.0, 0.0, -1])
	if u >= 1.0:
		_arrive(s, false)


func _arrive(s: Dictionary, silent: bool) -> void:
	s["state"] = 3
	var amt := int(s["amount"])
	_got += amt
	if not silent:
		_arrive_fx(1.0 + 0.04 * float(_shards.find(s)))
	if on_arrive.is_valid():
		on_arrive.call(amt, _got, total)
	shard_arrived.emit(amt, _got, total)


## 到数量牌：一闪（星 + 环 + 光团）+ 一声「叮」（所有消融共用一条队：两声至少隔 45 毫秒，排队排到晚了 0.12 秒以上的就不叮了；
## 音阶一声比一声高一点，停了 0.7 秒就从头来）
func _arrive_fx(_pitch_hint: float) -> void:
	var p := _target_pos()
	_flash.append([p, 0.0, 0.26, 54.0 * _kz, 0, _pal[0]])
	_flash.append([p, 0.0, 0.32, 34.0 * _kz, 1, _pal[1]])
	_flash.append([p, 0.0, 0.22, 46.0 * _kz, 2, _pal[1]])
	var now := Time.get_ticks_msec()
	if now - _tink_last_ms > 700:
		_tink_step = 0
	var at := maxi(now, _tink_last_ms + 45)
	if at - now > 120:
		return
	_tink_last_ms = at
	var pitch := 1.0 + 0.03 * float(mini(_tink_step, 12)) + randf_range(-0.012, 0.012)
	_tink_step += 1
	_tink_q.append([at, pitch])


# ====================================================================
# 声音
# ====================================================================

var _snd_flags := {}
var _tink_q: Array = []

func _sound_timeline() -> void:
	# 点火「呼」：原声最响在 0.05~0.1 秒 → 提前 0.09 秒放，响在烧穿第一个洞那一下
	if ign_snd and not _snd_flags.has("ign") and _t >= _ta - 0.09 and not _burnt and _ff < 0.0:
		_snd_flags["ign"] = true
		_snd("dissolve_ignite", -3.0 - (6.0 if quiet else 0.0), randf_range(0.95, 1.06), 0.07)
	if not _snd_flags.has("bed") and _t >= _ta and not _burnt and _ff < 0.0:
		_snd_flags["bed"] = true
		if not quiet or not _recent("dissolve_burn", 0.3):
			_play_bed()
	# 底噪跟着火的大小走：刚点着小（−14 dB 起）、烧到一半最响、最后几块烧没时跟着小下去。
	# 火有多大按「烧掉的面积 a」算：2·sqrt(a(1−a))（从一点烧开，火头先变长、后来剩下的越来越少；格子估的烧边长度在遮罩平的地方偏大，不稳）
	if _bed_on and _bed != null and not _burnt and _ff < 0.0 and not _bed.playing:
		_bed.play(0.25)            # 掉帧时游戏时间比真实时间慢，1.3 秒的底噪会先放完：从中间接着放（不是从头：头上有淡入）
	if _bed != null and _bed.playing and not _burnt and _ff < 0.0:
		var fire := clampf(2.0 * sqrt(_area * (1.0 - _area)), 0.2, 1.0)
		var want := _bed_db + 20.0 * log(fire) / log(10.0)
		_bed.volume_db = lerpf(_bed.volume_db, want, 0.3)
	var now := Time.get_ticks_msec()
	while not _tink_q.is_empty() and now >= int(_tink_q[0][0]):
		var q: Array = _tink_q.pop_front()
		_snd("dissolve_tink", -9.0 - (3.0 if quiet else 0.0), float(q[1]), 0.0)
	if form_snd and not _snd_flags.has("form") and _t >= _ta + _tb * T_POP - 0.06 and not _shards.is_empty() and _ff < 0.0:
		_snd_flags["form"] = true
		_snd("dissolve_form", -7.0 - (5.0 if quiet else 0.0), randf_range(0.97, 1.04), 0.12 if not quiet else 0.25)


static func _recent(nm: String, gap: float) -> bool:
	return Time.get_ticks_msec() - int(_snd_at.get(nm, -100000)) < int(gap * 1000.0)


func _stream(nm: String) -> AudioStream:
	var p := SND_DIR + nm + ".ogg"
	return load(p) as AudioStream if ResourceLoader.exists(p) else null


func _snd(nm: String, db: float, pitch: float, gap: float) -> void:
	if _recent(nm, gap):
		return
	_snd_at[nm] = Time.get_ticks_msec()
	snd_count[nm] = int(snd_count.get(nm, 0)) + 1
	if sfx_fn.is_valid():
		sfx_fn.call(nm, db, pitch)
		return
	var st := _stream(nm)
	if st == null:
		return
	var pl: AudioStreamPlayer = null
	for q in _players:
		if not q.playing:
			pl = q
			break
	if pl == null:
		if _players.size() >= 4:
			pl = _players[0]
		else:
			pl = AudioStreamPlayer.new()
			pl.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(pl)
			_players.append(pl)
	pl.stream = st
	pl.volume_db = -5.0 + db - float({"dissolve_form": 3.8, "dissolve_ignite": 2.5}.get(nm, 0.0))
	pl.pitch_scale = pitch
	pl.play()


## 烧的底噪：自己的播放器放（要跟着火的大小变响、跳过时淡掉）；原声是一段 1.5 秒电平平稳的噼啪（make_dissolve_sfx.py 拉平的），响度全由这里定
func _play_bed() -> void:
	var st := _stream("dissolve_burn")
	if st == null or _bed == null:
		return
	_snd_at["dissolve_burn"] = Time.get_ticks_msec()
	snd_count["dissolve_burn"] = int(snd_count.get("dissolve_burn", 0)) + 1
	_bed.stream = st
	_bed_db = -5.0 - 4.0 - 10.0 - (6.0 if quiet else 0.0)
	_bed.volume_db = _bed_db - 14.0
	_bed.pitch_scale = randf_range(0.96, 1.05) * clampf(sqrt(speed), 1.0, 1.2)
	_bed.play()
	_bed_on = true


func _fade_bed(dur: float) -> void:
	_bed_on = false
	if _bed == null or not _bed.playing:
		return
	var tw := create_tween()
	tw.tween_property(_bed, "volume_db", -60.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(_bed.stop)


# ====================================================================
# 画
# ====================================================================

static func _ease_out_back(u: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	var x := u - 1.0
	return 1.0 + c3 * x * x * x + c1 * x * x


## 火星的颜色：白热 → 品阶亮色 → 品阶深色 → 暗（加色层：「变暗」= 淡出）
func _ember_col(f: float) -> Color:
	var c0: Color = _pal[0]
	var c1: Color = _pal[1]
	var c2: Color = _pal[2]
	if f < 0.12:
		return c0.lerp(c1, f / 0.12)
	if f < 0.45:
		return c1.lerp(c2, (f - 0.12) / 0.33)
	return c2.lerp(c2 * Color(0.3, 0.26, 0.26), smoothstep(0.45, 1.0, f))


# ---- 一批四边形攒成一个三角形数组（每层一次绘制调用）----
func _b_begin(cap: int) -> void:
	_bn = 0
	_b_reserve(cap)


func _b_reserve(cap: int) -> void:
	if _bv.size() < cap * 4:
		var old := _bv.size() / 4
		_bv.resize(cap * 4)
		_bu.resize(cap * 4)
		_bc.resize(cap * 4)
		_bi.resize(cap * 6)
		for q in range(old, cap):
			_bu[q * 4] = Vector2(0, 0)
			_bu[q * 4 + 1] = Vector2(1, 0)
			_bu[q * 4 + 2] = Vector2(1, 1)
			_bu[q * 4 + 3] = Vector2(0, 1)
			var b := q * 4
			_bi[q * 6] = b
			_bi[q * 6 + 1] = b + 1
			_bi[q * 6 + 2] = b + 2
			_bi[q * 6 + 3] = b
			_bi[q * 6 + 4] = b + 2
			_bi[q * 6 + 5] = b + 3


## c = 中心，ax / ay = 两条半轴（可以斜、可以拉长）
func _b_quad(c: Vector2, ax: Vector2, ay: Vector2, col: Color) -> void:
	if _bn * 4 >= _bv.size():
		_b_reserve(_bn + 64)
	var k := _bn * 4
	_bv[k] = c - ax - ay
	_bv[k + 1] = c + ax - ay
	_bv[k + 2] = c + ax + ay
	_bv[k + 3] = c - ax + ay
	_bc[k] = col
	_bc[k + 1] = col
	_bc[k + 2] = col
	_bc[k + 3] = col
	_bn += 1


func _b_rect(c: Vector2, h: float, col: Color) -> void:
	_b_quad(c, Vector2(h, 0.0), Vector2(0.0, h), col)


func _b_flush(ci: CanvasItem, tex: Texture2D) -> void:
	if _bn == 0:
		return
	var nv := _bn * 4
	var ni := _bn * 6
	# 传给渲染服务器的数组要正好这么长（多出来的顶点也会被画）：切一份
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _bi.slice(0, ni), _bv.slice(0, nv), _bc.slice(0, nv), _bu.slice(0, nv),
			PackedInt32Array(), PackedFloat32Array(), tex.get_rid() if tex != null else RID())
	_bn = 0


func _draw_smoke() -> void:
	if _smoke.is_empty():
		return
	# 比卡后面的光亮一点的灰（比光暗的烟压在辉光上像脏手印；暗台面上又看不见）
	var base := Color(0.3, 0.29, 0.31).lerp(_pal[3] as Color, 0.2)
	_b_begin(_smoke.size())
	for s: Array in _smoke:
		var u := float(s[2]) / float(s[3])
		var a := float(s[7]) * smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.45, 1.0, u))
		var sz := lerpf(float(s[4]), float(s[5]), 1.0 - (1.0 - u) * (1.0 - u)) * 0.5
		var rot := float(s[6])
		_b_quad(s[0] as Vector2, Vector2(cos(rot), sin(rot)) * sz, Vector2(-sin(rot), cos(rot)) * sz * 0.82, Color(base, a))
	_b_flush(_l_smoke, _smoke_tex)


func _draw_ash() -> void:
	if _ash.is_empty():
		return
	var grey := Color(0.21, 0.2, 0.2)
	var dark := Color(0.1, 0.095, 0.1)
	var deep: Color = _pal[2]
	var n := _ash.size()
	var vs := PackedVector2Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	vs.resize(n * 4)
	cs.resize(n * 4)
	idx.resize(n * 6)
	var q := 0
	for a: Array in _ash:
		var u := float(a[2]) / float(a[3])
		var hot := (1.0 - smoothstep(0.0, 0.22, u)) * float(a[10])
		var col := grey.lerp(dark, u).lerp(deep.lerp(Color(1, 0.9, 0.7), 0.15), hot)
		col.a = 0.92 * (1.0 - smoothstep(0.55, 1.0, u))
		var sz := float(a[4])
		var rot := float(a[5])
		var tum := maxf(absf(cos(float(a[7]) + float(a[2]) * float(a[8]))), 0.18)
		var shape: PackedVector2Array = a[9]
		var cr := cos(rot)
		var sr := sin(rot)
		var p0: Vector2 = a[0]
		for k in 4:
			var v := shape[k] * sz
			v.x *= tum
			vs[q * 4 + k] = p0 + Vector2(v.x * cr - v.y * sr, v.x * sr + v.y * cr)
			cs[q * 4 + k] = col
		var b := q * 4
		idx[q * 6] = b
		idx[q * 6 + 1] = b + 1
		idx[q * 6 + 2] = b + 2
		idx[q * 6 + 3] = b
		idx[q * 6 + 4] = b + 2
		idx[q * 6 + 5] = b + 3
		q += 1
	RenderingServer.canvas_item_add_triangle_array(_l_ash.get_canvas_item(), idx, vs, cs)


func _draw_add() -> void:
	var ci := _l_add
	_b_begin(64 + _embers.size() * 3 + _wisps.size() + _ash.size() + _shards.size() + 4)
	# 点火前：点火点上一小团热光（不是灯泡：小、偏品阶亮色、跳得厉害）
	if _started and not _burnt and _ff < 0.0 and is_instance_valid(card) and _t < _ta + _tb * 0.25:
		var heat := smoothstep(0.0, 0.75, _t / _ta) * (1.0 - smoothstep(_ta, _ta + _tb * 0.25, _t))
		var ip := _to_canvas(_ign * _cs)
		var fl := 0.7 + 0.3 * sin(_t * 31.0) * sin(_t * 17.0 + 1.0)
		var hs := (10.0 + 16.0 * heat) * _kz * fl
		_b_rect(ip, hs, Color(_pal[2] as Color, 0.55 * heat))
		_b_rect(ip, hs * 0.32, Color(_pal[1] as Color, 0.6 * heat))
	# 凝：卡心一团光，火星旋进来时慢慢亮、碎片凝出来那一下最亮
	var tpop := _ta + _tb * T_POP
	if _started and not _shards.is_empty() and _ff < 0.0:
		var t0 := tpop - T_GATHER / speed - 0.1
		var tl := tpop + T_STAG * float(_shards.size() - 1) + T_HOLD
		var ik := smoothstep(t0, tpop, _t)
		ik *= ik * (1.0 - smoothstep(tpop, tl, _t))
		if ik > 0.002:
			var cs := (20.0 + 44.0 * ik) * _kz
			var pul := 0.88 + 0.12 * sin(_t * 23.0)
			_b_rect(_c_canvas, cs, Color(_pal[1] as Color, 0.45 * ik * pul))
			_b_rect(_c_canvas, cs * 0.38, Color(_pal[0] as Color, 0.7 * ik * pul))
	# 火舌：一小团团竖着拉长的柔光，从烧边往上舔、很快散掉（品阶亮色 → 深色）
	for w: Array in _wisps:
		var fu := float(w[2]) / float(w[3])
		var wa := smoothstep(0.0, 0.15, fu) * (1.0 - fu) * (1.0 - fu) * 0.55 * (0.8 + 0.2 * sin(_t * 37.0 + float(w[5])))
		var wc := (_pal[1] as Color).lerp(_pal[2] as Color, smoothstep(0.1, 0.8, fu))
		var ws := float(w[4]) * (0.75 + 0.6 * fu)
		_b_quad(w[0] as Vector2, Vector2(ws * 0.75, 0.0), Vector2(0.0, ws * 1.5), Color(wc, wa))
	# 火星：光晕 + 亮芯 + 顺着速度拉长的一条软尾巴（汇聚的那些更亮、尾巴更长：看得出在旋）
	for e: Array in _embers:
		var f := float(e[2]) / float(e[3])
		var kind := int(e[5])
		var p: Vector2 = e[0]
		var sz := float(e[4])
		var col := _ember_col(f * (0.5 if kind == 1 or kind == 3 else 1.0))
		var a := (1.0 - smoothstep(0.55, 1.0, f)) * (0.72 + 0.28 * sin(_t * 29.0 + float(e[6])))
		if kind == 1 or kind == 3:
			a = smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.88, 1.0, f)) * 1.1
			sz *= 1.0 - 0.4 * f
		elif kind == 2:
			col = (_pal[1] as Color).lerp(_pal[0] as Color, 0.4)
			a = 1.0 - f
		var v: Vector2 = e[1]
		var sp := v.length()
		if sp > 40.0:
			var cap := (40.0 if kind == 1 or kind == 3 else 30.0) * _kz
			var tl2 := minf(sp * (0.03 if kind == 1 or kind == 3 else 0.045), cap)
			var dv := v / sp
			var nv := Vector2(-dv.y, dv.x)
			_b_quad(p - dv * tl2 * 0.5, dv * (tl2 * 0.5 + sz * 1.2), nv * sz * 1.1, Color(col, a * (0.45 if kind == 1 or kind == 3 else 0.6)))
		_b_rect(p, sz * 3.4, Color(col, a * 0.24))
		_b_rect(p, sz * 1.35, Color(col.lerp(Color.WHITE, 0.35), a))
	# 灰里刚烧完那会儿还透着光
	for ash: Array in _ash:
		var u := float(ash[2]) / float(ash[3])
		var hot := (1.0 - smoothstep(0.0, 0.25, u)) * float(ash[10])
		if hot > 0.02:
			_b_rect(ash[0] as Vector2, float(ash[4]) * 2.2, Color(_pal[2] as Color, 0.4 * hot))
	# 碎片背后一团品阶光
	for s: Dictionary in _shards:
		var st := int(s["state"])
		if st == 1 or st == 2:
			_b_rect(s["p"] as Vector2, 34.0 * _kz * _shard_scale(s), Color(_pal[1] as Color, 0.42))
	_b_flush(ci, _dot)
	# 飞的时候的拖尾（顶点色，不带贴图：另一次调用）
	for s: Dictionary in _shards:
		if int(s["state"]) == 2:
			_ribbon(ci, s["trail"] as PackedVector2Array, 16.0 * _kz, _pal[1] as Color, _pal[2] as Color)


func _shard_scale(s: Dictionary) -> float:
	var st := int(s["state"])
	if st == 1:
		var u := clampf((_t - float(s["t0"])) / 0.2, 0.0, 1.0)
		return _ease_out_back(u) * (1.0 + 0.04 * sin((_t - float(s["t0"])) * 14.0))
	if st == 2:
		var u2 := clampf(float(s["tf"]) / float(s["dur"]), 0.0, 1.0)
		return lerpf(1.0, 0.62, u2 * u2)
	return 0.0


## 一条软边的拖尾：每个点三个顶点（两边透明、中间亮），越往后越细越淡
func _ribbon(ci: CanvasItem, pts: PackedVector2Array, w0: float, c0: Color, c1: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	var vs := PackedVector2Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for i in n:
		var f := float(i) / float(n - 1)
		var d := (pts[maxi(i - 1, 0)] - pts[mini(i + 1, n - 1)]).normalized()
		var nrm := Vector2(-d.y, d.x) * w0 * (1.0 - f * 0.7) * 0.5
		var col := c0.lerp(c1, f)
		var a := (1.0 - f) * (1.0 - f) * 0.75
		vs.append_array([pts[i] - nrm, pts[i], pts[i] + nrm])
		cs.append_array([Color(col, 0.0), Color(col.lerp(Color.WHITE, 0.25 * (1.0 - f)), a), Color(col, 0.0)])
		if i > 0:
			var b := (i - 1) * 3
			var c := i * 3
			idx.append_array([b, b + 1, c, b + 1, c + 1, c, b + 1, b + 2, c + 1, b + 2, c + 2, c + 1])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, vs, cs)


func _draw_shards() -> void:
	var ci := _l_shard
	if _tex_shard == null:
		return
	for s: Dictionary in _shards:
		var st := int(s["state"])
		if st != 1 and st != 2:
			continue
		var sc := _shard_scale(s)
		var sz := 44.0 * _kz * sc
		var rot := float(s["rot"]) + (sin((_t - float(s.get("t0", 0.0))) * 3.0) * 0.08 if st == 1 else float(s["tf"]) * 5.0 * float(s["side"]))
		ci.draw_set_transform(s["p"] as Vector2, rot, Vector2.ONE)
		ci.draw_texture_rect(_tex_shard, Rect2(-sz * 0.5, -sz * 0.5, sz, sz), false, _shard_tint)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_add2() -> void:
	var ci := _l_add2
	for f: Array in _flash:
		var u := float(f[1]) / float(f[2])
		var p: Vector2 = f[0]
		var col: Color = f[5]
		var kind := int(f[4])
		if kind == 0:
			var s := float(f[3]) * sin(u * PI) * (0.6 + 0.4 * (1.0 - u))
			ci.draw_set_transform(p, u * 0.9 + 0.2, Vector2.ONE)
			ci.draw_texture_rect(_star, Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(col, 1.0 - u * u))
			ci.draw_set_transform(Vector2.ZERO)
		elif kind == 1:
			var r := lerpf(float(f[3]) * 0.25, float(f[3]), 1.0 - (1.0 - u) * (1.0 - u))
			ci.draw_arc(p, r, 0.0, TAU, 40, Color(col, (1.0 - u) * 0.8), maxf(3.0 * (1.0 - u) * _kz, 0.8), true)
		else:
			var s2 := float(f[3]) * (0.6 + 0.4 * u)
			ci.draw_texture_rect(_dot, Rect2(p - Vector2(s2, s2), Vector2(s2, s2) * 2.0), false, Color(col, 0.6 * (1.0 - u)))
