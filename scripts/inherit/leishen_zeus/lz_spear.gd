extends Node3D
## 上古传承「雷神宙斯」的雷矛（2026-12-07 第二版：美术方向改成参考图那种电影感的白炽雷光，见 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）。
## 只管「长什么样、怎么动」，判定在 kit。
## 造型：一柄「凝固的白光」—— 细长的光刃，矛头鼓一下再收成细杆，杆上两处闪电折角（折角处各甩出一根冲过头的细刺），矛头后面三片往后掠的光翼，尾端散成几缕。
##   画法：整根矛是一张「光带」网格（永远侧对镜头的带子，shaders/lzn_light.gdshader）：过曝白芯 + 两侧柔和辉光 + 辉光外沿一丝光谱细边
##   + 周围把背景压暗一点的「压暗垫」（亮背景上白光才立得住）。矛尖一团柔光 + 一颗四芒星光 + 一道横向的镜头光斑；
##   周身有细电丝游走（真的折线闪电，连闪两下再熄）、往下飘落光屑。大号的不是放大：缠身的两股螺旋电丝、绕着矛身慢转的碎光片、套在矛身上的光液环逐档加。
##   飞行 = ref3 那道白色长矛光束：身后一条收尖的光束 + 留在空气里慢慢熄掉的余辉线 + 一条淡烟。
## 用法（节点方法；make 完默认是 IDLE，0.8 秒没人管自己散掉）：
##   var s := LzSpear.make(Vfx.root, 2.4, aw)                      # size：2.4 主矛 · 3.0 觉醒 · 3~4.5 蓄力三档 · 6 R 巨矛 · 14 终结巨矛
##   s.hover(host, offset := HOVER_OFF)                            # 悬在肩后：弹簧阻尼滞后、慢慢晃着转、矛尖不时往肩上跳一道小电弧；host 没了自己收掉
##   s.fly(from, to, speed, on_arrive := Callable(), opts := {})   # 矛尖从 from 按真实位移飞到 to（战斗时钟），到了 ev = "arrive" + 回调（可带一个参数 = 这个节点）
##   s.retarget(pos)                                               # 飞行中换落点（追着会动的目标：每帧调）
##   s.stick_to(host, world_pos, sec := 3.5)                       # 插在一个会动的身体上跟着走（入肉震颤、宿主急动再晃）；宿主没了 ev = "drop" 自己散掉
##   s.stick_ground(pos, normal_or_dir, sec := 6.0)                # 斜插在地上（y > 0 当法线、否则当入射方向）：入地震颤 + 火花往上溅 + 地面烧白一块，立着时矛身爬小电弧
##   s.recall(to_node, speed, on_arrive := Callable(), then_hover := true)   # 拔出来沿直线飞回 to_node 的肩后位；到了 ev = "home"，then_hover = 接着悬在他肩后
##   s.pop(big := false)                                           # 散成光屑和碎电消失
##   s.tip() -> Vector3                                            # 矛尖世界坐标（tip_pos() 同）
##   s.set_aw(aw) · s.resize(size, sec) · s.surge(sec)（亮一下；旧名 neg_flash 还在）· s.flash(v) · s.appear(sec) / s.vanish(sec, free)（凝出 / 消散：从细线长出来 / 收成细线熄掉）
##   读：state（S）· ev（读了自己清）· prev / tip_pos()（上一帧 / 这一帧的矛尖：判定的人扫这一段）· tail_pos() · shaft_pos(u) · aim_dir() · host()
##   信号：arrived(pos) · ended(why)（drop / expire / home / pop）
## 另外这个文件是这枚传承五个画面节点共用的积木（lz_shade / lz_tear / lz_rod / look 都 preload 它）：
##   材质 light_mat / shared_mat / repal · 网格 beam_mesh / bolt_mesh / ring_mesh / line_mesh / quad · 光片 glow_card / flare / star
##   · 电弧 arc / arc_place · 余辉 trail_seg · 光液环 light_ring · 粒子 sparks / smoke / motes_emitter / smoke_emitter。
##   特效库 lz_vfx.gd 出来以后同名的公用函数优先走它（vfx_call：软依赖，没有就用这里的）。
## 所有临时节点进组 GROUP（走查数它们收没收干净）；延时的东西只攥 weakref、用前 is_instance_valid；网格 / 公用材质缓存挂 Vfx.root 的 meta。故意不写 class_name。

const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const SH := preload("res://shaders/lzn_light.gdshader")
const SH_M := preload("res://shaders/lzn_light_m.gdshader")   # 同一个着色器、参数写在材质上的版本（兼容渲染器上矛的常驻件用，见 _own_parts）
const NOISE := preload("res://assets/inherit/leishen_zeus/lzn_noise.png")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/leishen_zeus/lz_spear.gd"
const VFX_PATH := "res://scripts/inherit/leishen_zeus/lz_vfx.gd"
const GROUP := "lz48_fx"

enum S { IDLE, HOVER, FLY, STUCK, GROUND, RECALL, DEAD }

signal arrived(pos: Vector3)
signal ended(why: String)

## 肩后悬停位（朝向坐标：x 右、y 上、z 后），矛的中点在这里
const HOVER_OFF := Vector3(1.0, 1.42, 0.55)
const HOVER_OFF_AW := Vector3(1.16, 1.5, 0.6)     # 觉醒：矛大一号、雷冠成整环，再让开一点
const HOVER_TILT := 0.61          # 斜 35°
const FOLLOW_K := 95.0            # 悬停弹簧：跑步时稳定落后约 速度 × 阻尼 / 硬度
const FOLLOW_DAMP := 15.0         # 略欠阻尼（临界 2√K ≈ 19.5）：人停下时矛往前甩一点再回来
const LEASH := 2.4
const SNAP_D := 14.0
const EMBED := 0.07               # 插在身上：矛尖埋进去几成
const BURY := 0.13                # 插在地上：埋几成
const BOLT_VARS := 6
const USE_LIB := true             # 一次性的火花 / 烟 / 打出去的闪电：特效库 lz_vfx.gd 在就转给它（软依赖，不在就用这个文件里自己的）
## 公用材质的参数（shared_mat 按名字查这里；这里没有的名字才用调用处给的）
const MAT_DEFS := {
	"glow": {"shape": 1, "kind": 1, "core_w": 0.12, "glow_k": 0.85, "shade": 0.2},
	"lens": {"shape": 1, "kind": 2, "core_w": 0.2, "glow_k": 0.5, "fringe": 0.5},
	"star": {"shape": 1, "kind": 3, "core_w": 0.05, "glow_k": 0.35, "fringe": 0.55, "shade": 0.0},
	"smoke": {"shape": 1, "kind": 4, "glow_k": 0.35, "noise_scale": 1.0, "prio": -2, "pal": "smoke"},
	"scorch": {"shape": 2, "kind": 6, "core_w": 0.26, "glow_k": 0.75, "shade": 0.42, "flow": 0.05, "noise_scale": 1.0},
	"spark": {"width": 0.016, "core_w": 0.3, "glow_k": 0.5, "px_min": 1.15},
	"mote": {"shape": 1, "kind": 1, "core_w": 0.3, "glow_k": 0.55, "shade": 0.0},
	"backglow": {"shape": 1, "kind": 1, "core_w": 0.0, "glow_k": 0.62, "shade": 0.5, "push": 0.9},
	"gglow": {"shape": 2, "kind": 1, "core_w": 0.0, "glow_k": 0.6, "shade": 0.32},
	"ghot": {"shape": 2, "kind": 1, "core_w": 0.3, "glow_k": 0.9, "shade": 0.3},
	"lowglow": {"shape": 1, "kind": 1, "core_w": 0.22, "glow_k": 0.9, "shade": 0.28},
}
const W_BODY := 0.5               # 2.4 米矛：最宽处的半宽（含辉光，米）

var size := 2.4
var aw := false
var state := S.IDLE
var ev := ""
var prev := Vector3.ZERO
var scorch_k := 1.0                # 插地时地面烧白那一块放大几倍（雷桩会调大）

var _rig: Node3D = null
var _body: Node3D = null
var _mesh: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _extra: Array = []             # 大号的附加层 [MeshInstance3D, 自转速度(弧度/秒), 基础强度]
var _tipc: MeshInstance3D = null   # 矛尖的柔光
var _star: MeshInstance3D = null   # 矛头的四芒星光
var _lens: MeshInstance3D = null   # 横向镜头光斑
var _hot: MeshInstance3D = null    # 插着时入口处的一团热光
var _scorch: MeshInstance3D = null
var _motes: CPUParticles3D = null
var _smoke: CPUParticles3D = null
var _streak: MeshInstance3D = null
var _mesh_len := 2.4
var _grip := 0.5
var _age := 0.0
var _life := 0.8
var _fade := 1.0
var _fade_to := 1.0
var _fade_rate := 0.0
var _free_on_fade := false
var _surge_t := 0.0
var _flash := 0.0
var _scale_k := 1.0
var _scale_to := 1.0
var _far_k := 1.0
var _hidden := false
var _dslv := 2.0                   # 消融幻化进度（着色器 dslv；≥ 1.5 = 不消融）
var _dslv_rate := 0.0
var _dslv_sp := 0.0                # 消融前沿往外蹦火星：下一颗还剩几秒
var _seed := 0.0
var _heat := 0.0
# 悬停
var _host: WeakRef = null
var _base: WeakRef = null
var _off := HOVER_OFF
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _has_pos := false
var _roll := 0.0
var _flourish := -1.0
var _flourish_at := 5.0
var _arc_t := 1.2
var _crawl_t := 0.5
# 飞行 / 召回
var _to := Vector3.ZERO
var _speed := 70.0
var _dirv := Vector3.FORWARD
var _cb := Callable()
var _trav := 0.0
var _seg_from := Vector3.ZERO
var _seg_at := 0.0
var _seg_n := 0
var _ring_at := 0.0
var _ring_gap := 6.0
var _trail := true
var _spin := 0.0
var _yank := 0.0
var _yank_from := Vector3.ZERO
var _then_hover := true
var _idle_keep := 0.8
# 插着
var _host_off := Vector3.ZERO
var _host_last := Vector3.ZERO
var _host_vel := Vector3.ZERO
var _wob := 0.0
var _wob_t := 0.0
var _wob_f := 15.0
var _wob_axis := Vector3.RIGHT
var _aim_b := Basis.IDENTITY


static func make(parent: Node, sz := 2.4, aw_on := false) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var me: Node3D = (load(PATH) as GDScript).new()
	me.set("size", sz)
	me.set("aw", aw_on)
	me.add_to_group(GROUP)
	parent.add_child(me)
	return me


## 肩后悬停位在世界里的哪（给写招式的人：矛从哪飞出去 / 收回到哪）
static func hover_anchor(host_n: Node3D, off := HOVER_OFF) -> Vector3:
	if host_n == null or not is_instance_valid(host_n):
		return Vector3.ZERO
	var b := base_of(host_n)
	var f := facing_of(host_n)
	var r := f.cross(Vector3.UP).normalized()
	return b.global_position + r * off.x + Vector3.UP * off.y - f * off.z


## 往上找带 visual 的那一层（本机 Player / 联机 remote_player：原点 = 脚底、不跟着翻身转），没有就是自己
static func base_of(n: Node3D) -> Node3D:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v) and p is Node3D:
			return p as Node3D
		p = p.get_parent()
	return n


## 一个人朝哪（水平）：带 visual 的那一层只管偏航；没有就用自己的 -Z
static func facing_of(n: Node3D) -> Vector3:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	if n == null or not is_instance_valid(n):
		return Vector3.FORWARD
	var g := -n.global_basis.z
	g.y = 0.0
	return g.normalized() if g.length_squared() > 1e-5 else Vector3.FORWARD


# ================================================================ 节点

func _ready() -> void:
	top_level = true
	_mesh_len = size
	_seed = randf() * 9.0
	_rig = Node3D.new()
	add_child(_rig)
	_body = Node3D.new()
	_rig.add_child(_body)
	var k := size / 2.4
	var kw := pow(k, 0.86)
	var detail := _detail(size)
	# ---- 光晕：一条笔直的宽光带（不跟着折角拐，宽带子在折角处会翻面）—— 贴身的柔光 + 外面一圈烟似的薄霭（亮背景上靠它把白芯衬出来）
	_mat = light_mat(aw, {"width": W_BODY * kw, "core_w": 0.11, "core_k": 0.0, "glow_k": 0.8, "shade": 0.85, "fringe": 0.0,
		"flow": 0.4, "noise_k": 0.25, "noise_scale": 1.6 * k, "px_min": 2.2, "prio": -1})
	_mesh = _mi(halo_mesh(), _mat, _body)
	_mesh.scale = Vector3(1.0, 1.0, size)
	_mesh.extra_cull_margin = 1.0
	# ---- 矛身：带两处闪电折角的白芯（过曝白 + 贴边一丝光谱细边）+ 细件（折角的刺 / 光翼 / 尾缕）
	var cm := light_mat(aw, {"width": 0.13 * kw, "core_w": 0.42, "glow_k": 0.75, "shade": 0.0, "fringe": 0.3, "flow": 0.55, "noise_k": 0.2, "noise_scale": 1.6 * k, "px_min": 2.2})
	_extra.append([_mi(spear_mesh(size), cm, _body), 0.0, 1.0])
	var dm := light_mat(aw, {"width": 0.085 * kw, "core_w": 0.3, "glow_k": 0.7, "shade": 0.2, "fringe": 0.3, "px_min": 1.3})
	_extra.append([_mi(spear_detail_mesh(size), dm, _body), 0.0, 1.0])
	# ---- 大号的附加层：螺旋电丝（逆着矛自转）、碎光片（慢转）、光液环
	if detail >= 1:
		var hm := light_mat(aw, {"width": 0.05 * kw, "core_w": 0.22, "glow_k": 0.5, "shade": 0.0, "fringe": 0.3, "flow": 1.6, "noise_k": 0.6, "noise_scale": 3.0, "px_min": 1.1})
		var h := _mi(helix_mesh(size), hm, _body)
		_extra.append([h, -1.9, 0.85])
	if detail >= 2:
		var sm := light_mat(aw, {"width": 0.07 * kw, "core_w": 0.3, "glow_k": 0.5, "shade": 0.1, "fringe": 0.5, "px_min": 1.0})
		var sh := _mi(shards_mesh(size), sm, _body)
		_extra.append([sh, 0.7, 0.9])
	if detail >= 3:
		var rm := light_mat(aw, {"width": 0.3 * kw, "core_w": 0.3, "glow_k": 0.7, "shade": 0.25, "fringe": 0.35, "flow": 0.5, "noise_k": 0.35, "noise_scale": 2.0, "px_min": 1.4})
		for i in 3:
			var r := _mi(ring_mesh(i), rm, _body)
			var rr := (1.5 - 0.3 * float(i)) * kw * 0.5
			r.position = Vector3(0.0, 0.0, size * (0.3 + 0.2 * float(i)))
			r.scale = Vector3(rr, rr, rr)
			r.rotation = Vector3(0.25 * float(i) - 0.2, 0.3 - 0.22 * float(i), 0.0)
			_extra.append([r, (0.9 + 0.35 * float(i)) * (1.0 if i % 2 == 0 else -1.0), 0.95])
	# ---- 矛尖柔光 / 四芒星 / 横向光斑（都是正对镜头的光片）
	_tipc = _mi(quad(), shared_mat("tipglow", aw, {"shape": 1, "kind": 1, "core_w": 0.1, "glow_k": 0.8, "shade": 0.22}), _body)
	_tipc.position = Vector3(0.0, 0.0, size * 0.035)
	_star = _mi(quad(), shared_mat("star", aw, {"shape": 1, "kind": 3, "core_w": 0.05, "glow_k": 0.35, "fringe": 0.55, "shade": 0.0}), _body)
	_star.position = Vector3(0.0, 0.0, size * 0.09)
	_lens = _mi(quad(), shared_mat("lens", aw, {"shape": 1, "kind": 2, "core_w": 0.2, "glow_k": 0.5, "fringe": 0.5}), _body)
	_lens.position = Vector3(0.0, 0.0, size * 0.02)
	_lens.visible = false
	# ---- 往下飘落的光屑
	_motes = motes_emitter(aw, 5 if _lite() else clampi(int(9.0 * k), 9, 26), Vector3(0.05 * kw, 0.05 * kw, size * 0.46), 0.9, 0.05 * minf(kw, 2.0))
	_body.add_child(_motes)
	_motes.position = Vector3(0.0, 0.0, size * 0.5)
	_motes.gravity = Vector3(0.0, -0.9, 0.0)
	_set_grip(0.5)
	_own_parts()
	prev = global_position
	_sync(0.0)


## 2026-12-08 手机网页版「变身后肩后的雷矛看不见」：网页（WebGL / 兼容渲染器）里逐实例参数（instance uniform）会串位 ——
## 矛飞出去 / 召回一趟、或者旁边出过一串拖尾 / 电弧之后，矛身那几件就读错了参数、再也画不出来（节点、参数、材质都对，新挂的实例照样画得出；
## 雷冠每隔一秒多换一次网格，渲染服务会重推参数位置，所以它没事）。兼容渲染器上，矛自己常驻的几件一律改用「参数写在材质上」：
## 每件一张 lzn_light_m 材质（own_mat），参数经 ip() 写。桌面 Forward+ 照旧用逐实例参数（共用材质、省得每帧改材质）
func _own_parts() -> void:
	if not matp():
		return
	own_mat(_mesh)
	_mat = _mesh.material_override as ShaderMaterial
	for e: Array in _extra:
		own_mat(e[0] as MeshInstance3D)
	for gi: MeshInstance3D in [_tipc, _star, _lens, _hot, _scorch, _streak]:
		own_mat(gi)
	_sync(0.0)


func _exit_tree() -> void:
	state = S.DEAD


static func _detail(sz: float) -> int:
	return 0 if sz < 3.4 else (1 if sz < 5.2 else (2 if sz < 9.0 else 3))


func _set_grip(g: float) -> void:
	_grip = g
	if _body != null:
		_body.position = Vector3(0.0, 0.0, -g * _mesh_len * _scale_k * _far_k)


func tip_pos() -> Vector3:
	return _body.global_position if _body != null and is_inside_tree() else global_position


## 矛尖世界坐标
func tip() -> Vector3:
	return tip_pos()


func tail_pos() -> Vector3:
	if _body == null or not is_inside_tree():
		return global_position
	return _body.to_global(Vector3(0.0, 0.0, _mesh_len))


## 矛身上的一点（u：0 矛尖 … 1 矛尾）
func shaft_pos(u: float) -> Vector3:
	if _body == null or not is_inside_tree():
		return global_position
	return _body.to_global(Vector3(0.0, 0.0, _mesh_len * u))


## 矛尖指着哪
func aim_dir() -> Vector3:
	return -_rig.global_basis.z.normalized() if _rig != null and is_inside_tree() else Vector3.FORWARD


func host() -> Node3D:
	if _host == null:
		return null
	var h: Variant = _host.get_ref()
	if h == null or not is_instance_valid(h) or not (h as Node3D).is_inside_tree():
		return null
	return h as Node3D


func flying() -> bool:
	return state == S.FLY or state == S.RECALL


func is_anchor() -> bool:
	return state == S.STUCK or state == S.GROUND


func _cam_d(p: Vector3) -> float:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position.distance_to(p) if c != null else 99.0


func _where() -> Node:
	var p := get_parent()
	return p if p != null else self


func _lite() -> bool:
	return Vfx.lite


func _k() -> float:
	return _mesh_len * _scale_k / 2.4


# ---------------------------------------------------------------- 悬停

func hover(host_n: Node3D, off := HOVER_OFF) -> void:
	if state == S.DEAD or host_n == null or not is_instance_valid(host_n):
		return
	var was_fly := flying()
	_host = weakref(host_n)
	_base = weakref(base_of(host_n))
	_off = off
	state = S.HOVER
	_set_grip(0.5)
	_streak_off()
	_ground_off()
	_far_k = 1.0
	if was_fly or _has_pos:
		# 接着飞回来的势头：弹簧自己把它兜住、过冲一点再回位
		_pos = shaft_pos(0.5)
		_vel = _dirv * minf(_speed, 16.0) if was_fly else Vector3.ZERO
		_has_pos = true
	else:
		_has_pos = false
	_arc_t = randf_range(0.5, 1.4)
	_flourish_at = randf_range(4.0, 7.0)


func _tick_hover(dt: float) -> void:
	var h := host()
	var bn: Variant = _base.get_ref() if _base != null else null
	if h == null or bn == null or not is_instance_valid(bn):
		_quiet_end("drop")
		return
	var b := bn as Node3D
	visible = h.is_visible_in_tree() and not _hidden
	var f := facing_of(h)
	var r := f.cross(Vector3.UP).normalized()
	var bob := 0.07 * sin(_age * 1.9) + 0.025 * sin(_age * 3.3 + 1.0)
	var want := b.global_position + r * _off.x + Vector3.UP * (_off.y + bob) - f * _off.z
	if not _has_pos or _pos.distance_to(want) > SNAP_D:
		_pos = want
		_vel = Vector3.ZERO
		_has_pos = true
	else:
		_vel += ((want - _pos) * FOLLOW_K - _vel * FOLLOW_DAMP) * dt
		_pos += _vel * dt
		var o := _pos - want
		if o.length() > LEASH:
			_pos = want + o.normalized() * LEASH
	global_position = _pos
	# 斜 35°：矛尖朝右上、略往后仰；被拖着走时矛尖往后甩
	var lean := (r * 0.93 - f * 0.36).normalized()
	var tipd := Vector3.UP * cos(HOVER_TILT) + lean * sin(HOVER_TILT)
	tipd += -_vel * 0.035 + r * 0.05 * sin(_age * 0.83) - f * 0.04 * sin(_age * 1.27 + 0.6)
	tipd = tipd.normalized()
	# 慢慢晃着转；隔几秒利落地转一整圈
	_flourish_at -= dt
	if _flourish_at <= 0.0 and _flourish < 0.0:
		_flourish = 0.0
		_flourish_at = randf_range(5.0, 9.0)
	var extra := 0.0
	if _flourish >= 0.0:
		_flourish += dt / 0.55
		var e := clampf(_flourish, 0.0, 1.0)
		extra = TAU * (1.0 - (1.0 - e) * (1.0 - e) * (1.0 - e))
		if _flourish >= 1.0:
			_flourish = -1.0
	_roll = 0.5 * sin(_age * 0.7) + 0.14 * sin(_age * 1.9 + 0.4) + extra
	_point(tipd, -f, _roll)
	if not visible or _fade < 0.9:
		return
	# 矛尖往肩上跳一道小电弧（连闪两下），跳的那一下整根矛亮一拍
	_arc_t -= dt
	if _arc_t <= 0.0:
		_arc_t = randf_range(2.6, 4.6) if _lite() else randf_range(1.5, 3.0)
		var sh := b.global_position + Vector3.UP * 1.38 + r * 0.26
		var from := shaft_pos(randf_range(0.02, 0.3))
		arc(_where(), from, sh, 0.026, aw, 0.16, clampf(from.distance_to(sh) * 0.13, 0.08, 0.3), 3)
		surge(0.1)
	_tick_crawl(dt, 0.75 if _lite() else 0.26)


## 矛身上游走的细电丝（悬停 / 插地共用）：贴着矛身的一小段真闪电，连闪两下
func _tick_crawl(dt: float, gap: float) -> void:
	_crawl_t -= dt
	if _crawl_t > 0.0:
		return
	_crawl_t = gap * randf_range(0.6, 1.4)
	var u0 := randf_range(0.06, 0.75)
	var u1 := clampf(u0 + randf_range(0.16, 0.42) * (1.0 if randf() < 0.7 else -1.0), 0.02, 0.98)
	var side := _rig.global_basis.x.normalized().rotated(aim_dir(), randf() * TAU)
	var k := _k()
	var a := shaft_pos(u0) + side * 0.02 * k
	var b := shaft_pos(u1) + side * randf_range(0.03, 0.12) * k
	arc(_where(), a, b, 0.016 * clampf(k, 1.0, 3.0), aw, 0.12, randf_range(0.05, 0.11) * k, 2)


# ---------------------------------------------------------------- 飞

## opts：ring_gap（每几米一个立着的小波动环，缺省 6，0 = 不放）· trail（余辉线，缺省开）· keep（到了以后没人管多久自己散，缺省 0.8）· max（最多飞几秒）
func fly(from: Vector3, to: Vector3, speed: float, on_arrive := Callable(), opts := {}) -> void:
	if state == S.DEAD:
		return
	dissolve_finish()          # 还在消融幻化就出膛：直接成形
	state = S.FLY
	ev = ""
	_host = null
	_speed = maxf(speed, 1.0)
	_to = to
	_cb = on_arrive
	_set_grip(0.0)
	_ground_off()
	global_position = from
	prev = from
	var d := to - from
	_dirv = d.normalized() if d.length_squared() > 1e-6 else aim_dir()
	_trav = 0.0
	_seg_from = from
	_seg_at = 0.0
	_seg_n = 0
	_ring_gap = float(opts.get("ring_gap", 6.0)) * (2.0 if _lite() else 1.0)
	_ring_at = minf(_ring_gap * 0.4, 2.5)
	_trail = bool(opts.get("trail", true))
	_life = float(opts.get("max", d.length() / _speed + 1.2))
	_idle_keep = float(opts.get("keep", 0.8))
	_wob = 0.0
	_has_pos = false
	visible = true
	_point(_dirv, Vector3.UP, _spin)
	_streak_on()
	_flash = maxf(_flash, 1.0)
	# 出膛：尾巴甩出一把细火花 + 一口烟
	var k := _k()
	if _cam_d(from) > 2.5:
		sparks(_where(), from, -_dirv, 6 if _lite() else 12, aw, 7.0 * pow(k, 0.5), 50.0, 0.45, pow(k, 0.6))
		smoke(_where(), from - _dirv * 0.4 * k, 2 if _lite() else 4, aw, 0.7 * pow(k, 0.7), 0.5, 0.7, 0.3 * k)


func retarget(pos: Vector3) -> void:
	if state == S.FLY:
		_to = pos


func _tick_fly(cdt: float, dt: float) -> void:
	_life -= cdt
	if _life <= 0.0:
		ev = "expire"
		ended.emit("expire")
		pop()
		return
	var d := _to - global_position
	var dist := d.length()
	var step := _speed * cdt
	_spin += dt * 15.0
	if dist <= step or dist < 0.02:
		global_position = _to
		_trail_step(true)
		_arrive()
		return
	_dirv = d / dist
	global_position += _dirv * step
	_trav += step
	_far_k = clampf(_cam_d(global_position) / 13.0, 1.0, 2.2)
	_point(_dirv, Vector3.UP, _spin)
	_trail_step(false)
	_streak_place()


func _arrive() -> void:
	state = S.IDLE
	_life = _idle_keep
	_far_k = 1.0
	_streak_off()
	_point(_dirv, Vector3.UP, _spin)
	ev = "arrive"
	arrived.emit(global_position)
	_call(_cb)


func _call(cb: Callable) -> void:
	if not cb.is_valid():
		return
	if cb.get_argument_count() >= 1:
		cb.call(self)
	else:
		cb.call()


## 沿路：留在空气里的余辉线（一截截慢慢熄，0.3 秒）+ 偶尔往侧面岔出去的一丝细电（顺着镜头飞出去时主体只是一个点，靠它们读弹道）
## + 每 ring_gap 米一个立着的小波动环（读屏扭曲，现成的）
func _trail_step(force: bool) -> void:
	var k := _k()
	var kw := pow(k, 0.86)
	var seg := clampf(1.5 * kw, 1.2, 5.0) * (1.6 if _lite() else 1.0)
	var tailp := shaft_pos(0.9)
	if _trail and (force or _trav - _seg_at >= seg) and _trav > 0.6:
		_seg_at = _trav
		_seg_n += 1
		if _cam_d(tailp) > 3.0:
			trail_seg(_where(), _seg_from, tailp, 0.05 * kw * _far_k, aw, 0.26 if _lite() else 0.36)
			if _seg_n % 2 == 0 or k > 1.6:
				var perp := _dirv.cross(Vector3.UP)
				perp = perp.normalized() if perp.length_squared() > 1e-4 else Vector3.RIGHT
				perp = perp.rotated(_dirv, randf() * TAU)
				var m := _seg_from.lerp(tailp, randf_range(0.3, 0.7))
				arc(_where(), m, m + (perp * randf_range(0.7, 1.4) - _dirv * randf_range(0.3, 0.9)) * kw * _far_k, 0.02 * kw, aw, 0.14, 0.18 * kw, 2)
		_seg_from = tailp
	if _ring_gap > 0.0 and _trav >= _ring_at:
		_ring_at += _ring_gap
		if _cam_d(global_position) > 5.0:
			# 现成的空间波动只垫扭曲（颜色压暗），看得见的那一圈 = 自己的光液环
			var rr := clampf(0.85 * kw * _far_k, 0.7, 6.0)
			var gc := P.glow(aw)
			CgFx.ring_warp(global_position, _dirv, rr, Color(gc.r * 0.3, gc.g * 0.3, gc.b * 0.3), 0.36, 0.055)
			light_ring(_where(), global_position, _dirv, rr * 0.25, rr * 0.95, aw, 0.26, 0.8)


func _streak_on() -> void:
	if _streak == null:
		var kw := pow(size / 2.4, 0.86)
		var m := light_mat(aw, {"width": 0.3 * kw, "core_w": 0.2, "glow_k": 0.75, "shade": 0.6, "fringe": 0.22, "flow": 2.4, "noise_k": 0.5, "noise_scale": 2.0, "px_min": 1.6})
		_streak = _mi(line_mesh(1), m, self)
		_streak.top_level = true
		_streak.extra_cull_margin = 6.0
		own_mat(_streak)
	_streak.visible = false
	if _smoke == null:
		var kw2 := pow(size / 2.4, 0.86)
		_smoke = smoke_emitter(aw, 6 if _lite() else 14, 0.5 * kw2, 0.75)
		_body.add_child(_smoke)
		_smoke.position = Vector3(0.0, 0.0, size * 0.85)
	_smoke.emitting = true
	_lens.visible = true


func _streak_off() -> void:
	if _streak != null:
		_streak.visible = false
	if _smoke != null:
		_smoke.emitting = false


func _streak_place() -> void:
	if _streak == null:
		return
	var k := _k()
	var ln := clampf(_trav - _mesh_len * 0.5, 0.0, clampf(_speed * 0.085, 3.0, 12.0) * (0.7 + 0.3 * k))
	_streak.visible = ln > 0.5 and _cam_d(tail_pos()) > 2.5
	if not _streak.visible:
		return
	# 自己不跟着矛自转（光束是空气里留下的光，不是矛的一部分）
	_streak.global_transform = Transform3D(Basis.looking_at(_dirv, _up_for(_dirv)) * Basis.from_scale(Vector3(1.0, 1.0, ln)), shaft_pos(0.55))
	ip(_streak, "wk", pow(k, 0.86) / pow(size / 2.4, 0.86) * _far_k)
	ip(_streak, "fade", _fade)
	ip(_streak, "seed", _seed)


# ---------------------------------------------------------------- 插在身上

func stick_to(host_n: Node3D, world_pos: Vector3, sec := 3.5) -> void:
	if state == S.DEAD or host_n == null or not is_instance_valid(host_n):
		return
	var d := aim_dir() if state == S.FLY or state == S.IDLE else (world_pos - global_position)
	_dirv = d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	state = S.STUCK
	ev = ""
	_host = weakref(host_n)
	var c := _aim_of(host_n)
	_host_off = (world_pos - c).limit_length(_body_r(host_n) + 0.7)
	_host_last = c
	_host_vel = Vector3.ZERO
	_life = sec
	_far_k = 1.0
	_streak_off()
	_ground_off()
	_set_grip(EMBED)
	global_position = c + _host_off
	_aim_b = Basis.looking_at(_dirv, _up_for(_dirv))
	_shake(0.3, 17.0)
	visible = true
	surge(0.12)
	_heat = 1.0
	_hot_on()
	_crawl_t = 0.12
	# 入肉：顺着来路反溅的细火花 + 一道横向光斑一闪
	var k := _k()
	var p := global_position
	if _cam_d(p) > 2.0:
		sparks(_where(), p, -_dirv, 8 if _lite() else 18, aw, 8.0 * pow(k, 0.4), 65.0, 0.6, pow(k, 0.5))
		flare(_where(), p, 3.4 * pow(k, 0.6), aw, 0.9, 0.16)
		smoke(_where(), p, 1 if _lite() else 3, aw, 0.6 * pow(k, 0.6), 0.6, 0.7, 0.2)


func _tick_stuck(cdt: float, dt: float) -> void:
	var h := host()
	if h == null or not _alive(h):
		ev = "drop"
		ended.emit("drop")
		pop()
		return
	_life -= cdt
	if _life <= 0.0:
		ev = "expire"
		ended.emit("expire")
		pop()
		return
	var c := _aim_of(h)
	# 宿主急动（被打飞 / 挣扎）：矛跟着再晃一下
	var v := (c - _host_last) / maxf(dt, 0.001)
	var acc := (v - _host_vel).length()
	_host_vel = v
	_host_last = c
	if acc > 9.0:
		_shake(minf(0.1 + acc * 0.006, 0.3), 15.0)
	global_position = c + _host_off
	_apply_wobble(dt)
	# 矛和身体之间窜的电（麻痹全程的电弧是 kit / 特效库的事，这里只把矛和人「连」起来）
	_crawl_t -= dt
	if _crawl_t <= 0.0:
		_crawl_t = randf_range(0.5, 0.9) if _lite() else randf_range(0.2, 0.38)
		var k := _k()
		var a := shaft_pos(randf_range(0.12, 0.6))
		var b := c + Vector3(randf_range(-0.45, 0.45), randf_range(-0.6, 0.6), randf_range(-0.45, 0.45))
		arc(_where(), a, b, 0.02 * clampf(k, 1.0, 2.0), aw, 0.12, 0.14, 2)
		_heat = maxf(_heat, 0.6)


# ---------------------------------------------------------------- 插在地上

## normal_or_dir：y > 0 = 表面法线（矛朝里斜着扎）；否则 = 入射方向。quiet = 不放入地的那一下（联机补建 / 摆拍）
func stick_ground(pos: Vector3, normal_or_dir: Vector3, sec := 6.0, quiet := false) -> void:
	if state == S.DEAD:
		return
	var d := normal_or_dir
	if d.length_squared() < 1e-6:
		d = aim_dir()
	if d.y > 0.01:
		var n := d.normalized()
		var t := n.cross(Vector3(0.3, 0.1, 0.95)).normalized()
		d = (-n + t.rotated(n, randf() * TAU) * 0.42).normalized()
	else:
		d = d.normalized()
		# 太平的扎不住、笔直的不好看：压到 32°~78° 之间
		var flat := Vector3(d.x, 0.0, d.z)
		if flat.length_squared() < 0.04:
			flat = Vector3(0.6, 0.0, -0.8).rotated(Vector3.UP, randf() * TAU)
		flat = flat.normalized()
		var pitch := clampf(asin(clampf(-d.y, -1.0, 1.0)), 0.56, 1.36)
		d = flat * cos(pitch) + Vector3.DOWN * sin(pitch)
	_dirv = d
	state = S.GROUND
	ev = ""
	_host = null
	_life = sec
	_far_k = 1.0
	_streak_off()
	_set_grip(BURY)
	global_position = pos
	_aim_b = Basis.looking_at(_dirv, _up_for(_dirv))
	_shake(0.24, 13.0)
	visible = true
	_crawl_t = 0.25
	_hot_on()
	_ground_on(pos, quiet)
	if quiet:
		_heat = 0.3
		return
	surge(0.14)
	_heat = 1.0
	var k := size / 2.4
	var kw := pow(k, 0.86)
	if _cam_d(pos) > 4.0:
		QiFx.wave(pos + Vector3.UP * 0.08, 1.7 * kw, P.glow(aw), 0.32, false, 0.05)
	# 入地：往上往外溅的细长火花（ref1 落点那种）+ 贴地推开的一圈灰尘 + 几道贴地窜出去的细电 + 横向光斑一闪
	var up := Vector3.UP
	sparks(_where(), pos + up * 0.1, up, 12 if _lite() else 30, aw, 9.0 * pow(kw, 0.5), 70.0, 0.8, pow(kw, 0.6))
	smoke(_where(), pos + up * 0.2 * kw, 3 if _lite() else 7, aw, 0.9 * kw, 0.35, 0.9, 0.9 * kw, true)
	flare(_where(), pos + up * 0.25, 4.5 * pow(kw, 0.7), aw, 1.0, 0.18)
	glow_card(_where(), pos + up * 0.3 * kw, 2.6 * kw, aw, 1.0, 0.22)
	ground_bloom(_where(), pos, 1.25 * kw, aw, 1.0, 0.5)
	var n2 := 2 if _lite() else 4
	var a0 := randf() * TAU
	for i in n2:
		var a := a0 + TAU * float(i) / float(n2) + randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		arc(_where(), pos + up * 0.1 + out * 0.2 * kw, pos + up * 0.06 + out * randf_range(1.1, 2.0) * kw, 0.024 * kw, aw, 0.2, 0.2 * kw, 3)


func _tick_ground(cdt: float, dt: float) -> void:
	_life -= cdt
	if _life <= 0.0:
		ev = "expire"
		ended.emit("expire")
		pop()
		return
	_apply_wobble(dt)
	if _cam_d(global_position) < 3.0:
		return
	_tick_crawl(dt, 0.9 if _lite() else 0.36)
	# 矛尾往地上打的一道
	_arc_t -= dt
	if _arc_t <= 0.0:
		_arc_t = randf_range(1.6, 2.8) if _lite() else randf_range(0.8, 1.6)
		var k := _k()
		var a := randf() * TAU
		var g := global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.5, 1.1) * k + Vector3.UP * 0.05
		arc(_where(), shaft_pos(randf_range(0.55, 0.95)), g, 0.02 * clampf(k, 1.0, 3.0), aw, 0.14, 0.16 * k, 3)
		_heat = maxf(_heat, 0.55)


func _hot_on() -> void:
	if _hot == null:
		_hot = _mi(quad(), shared_mat("hot", aw, {"shape": 1, "kind": 1, "core_w": 0.16, "glow_k": 0.9, "shade": 0.12}), _body)
		own_mat(_hot)
	_hot.visible = true


## 地面烧白的一块（贴地、不朝镜头）
func _ground_on(pos: Vector3, quiet: bool) -> void:
	if _scorch == null:
		var m := shared_mat("scorch", aw, {"shape": 2, "kind": 6, "core_w": 0.26, "glow_k": 0.75, "shade": 0.42, "flow": 0.05, "noise_scale": 1.0})
		_scorch = _mi(quad(), m, self)
		_scorch.top_level = true
		own_mat(_scorch)
	var kw := pow(size / 2.4, 0.86)
	var r := 1.25 * kw * scorch_k
	_scorch.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.FORWARD, randf() * TAU) * Basis.from_scale(Vector3(r * 2.0, r * 2.0, 1.0)), pos + Vector3.UP * 0.04)
	_scorch.visible = true
	ip(_scorch, "seed", _seed)
	ip(_scorch, "open", 0.3 if quiet else 1.0)


func _ground_off() -> void:
	if _scorch != null:
		_scorch.visible = false
	if _hot != null:
		_hot.visible = false


func _shake(amp: float, f: float) -> void:
	_wob = amp
	_wob_t = 0.0
	_wob_f = f
	var side := _dirv.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	_wob_axis = side.rotated(_dirv, randf() * TAU)


func _apply_wobble(dt: float) -> void:
	_wob_t += dt
	var a := _wob * exp(-5.5 * _wob_t) * sin(_wob_t * _wob_f * TAU)
	global_basis = Basis(_wob_axis, a) * _aim_b
	_rig.basis = Basis.IDENTITY


# ---------------------------------------------------------------- 召回

## 拔出来（0.07 秒往后一抽）→ 矛尖朝着主人沿直线飞回他的肩后位。到了：ev = "home"、回调；then_hover = 接着悬在他肩后（off = 悬停位），否则悄悄收掉
func recall(to_node: Node3D, speed: float, on_arrive := Callable(), then_hover := true, off := HOVER_OFF) -> void:
	if state == S.DEAD or to_node == null or not is_instance_valid(to_node):
		pop()
		return
	var was_anchor := is_anchor()
	var center := shaft_pos(0.5)
	var out := -aim_dir()
	if was_anchor:
		# 拔出来的地方：留一口烟 + 几颗火花，地上那块余温自己凉掉
		var p0 := shaft_pos(_grip)
		sparks(_where(), p0, out, 5 if _lite() else 10, aw, 5.0, 55.0, 0.5, 1.0)
		smoke(_where(), p0, 1 if _lite() else 3, aw, 0.6 * pow(_k(), 0.6), 0.5, 0.8, 0.2)
		if _scorch != null and _scorch.visible:
			_cool_off(_scorch)
			_scorch = null
	state = S.RECALL
	ev = ""
	_host = weakref(to_node)
	_base = weakref(base_of(to_node))
	_off = off
	_speed = maxf(speed, 1.0)
	_cb = on_arrive
	_then_hover = then_hover
	_set_grip(0.5)
	_ground_off()
	global_position = center
	_rig.basis = Basis.IDENTITY
	_yank = 0.07 if was_anchor else 0.0
	_yank_from = center
	_dirv = out
	_trav = 0.0
	_seg_from = center
	_seg_at = 0.0
	_seg_n = 0
	_ring_gap = 0.0
	_trail = true
	_life = 4.0
	_has_pos = true
	visible = true
	if was_anchor:
		surge(0.1)
	_streak_on()


## 地上那块灼痕脱手：换个父节点自己慢慢凉掉
func _cool_off(sc: MeshInstance3D) -> void:
	var par := _where()
	if par == self or not is_instance_valid(par):
		sc.queue_free()
		return
	var xf := sc.global_transform
	remove_child(sc)
	par.add_child(sc)
	sc.add_to_group(GROUP)
	sc.global_transform = xf
	var wr: WeakRef = weakref(sc)
	var tw := sc.create_tween()
	tw.tween_method(func(x: float) -> void:
		var n: Variant = wr.get_ref()
		if n != null and is_instance_valid(n):
			ip((n as MeshInstance3D), "fade", x), 1.0, 0.0, 0.5)
	tw.tween_callback(sc.queue_free)


func _tick_recall(cdt: float, dt: float) -> void:
	var h := host()
	if h == null:
		pop()
		return
	_life -= cdt
	if _life <= 0.0:
		pop()
		return
	var k := _k()
	if _yank > 0.0:
		_yank -= cdt
		var u := 1.0 - clampf(_yank / 0.07, 0.0, 1.0)
		global_position = _yank_from + _dirv * (0.45 * k * (1.0 - (1.0 - u) * (1.0 - u)))
		return
	var goal := hover_anchor(h, _off)
	var d := goal - global_position
	var dist := d.length()
	var step := _speed * cdt * clampf(0.45 + _trav / 3.0, 0.45, 1.0)
	_spin += dt * 20.0
	if dist <= step or dist < 0.05:
		_dirv = d.normalized() if dist > 1e-3 else _dirv
		global_position = goal
		_streak_off()
		ev = "home"
		ended.emit("home")
		surge(0.12)
		if _then_hover:
			_pos = goal
			_has_pos = true
			hover(h, _off)
		else:
			state = S.IDLE
			_life = 0.5
			vanish(0.1, true)
		_call(_cb)
		return
	_dirv = d / dist
	global_position += _dirv * step
	_trav += step
	_far_k = clampf(_cam_d(global_position) / 13.0, 1.0, 1.8)
	_point(_dirv, Vector3.UP, _spin)
	_trail_step(false)
	_streak_place()


# ---------------------------------------------------------------- 样子

func _up_for(d: Vector3) -> Vector3:
	return Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT


## 整根矛的朝向：矛尖指 d，up_ref 定矛身的折角朝哪，再绕自己转 roll
func _point(d: Vector3, up_ref: Vector3, roll: float) -> void:
	var up := up_ref
	if absf(d.normalized().dot(up.normalized())) > 0.97:
		up = Vector3.RIGHT if absf(d.y) > 0.5 else Vector3.UP
	global_basis = Basis.looking_at(d, up)
	_rig.basis = Basis(Vector3(0, 0, 1), roll)
	_set_grip(_grip)


func set_aw(aw_on: bool) -> void:
	if aw == aw_on:
		return
	aw = aw_on
	repal(_mat, aw)
	for e: Array in _extra:
		repal((e[0] as MeshInstance3D).material_override as ShaderMaterial, aw)
	_tipc.material_override = shared_mat("tipglow", aw, {})
	_star.material_override = shared_mat("star", aw, {})
	_lens.material_override = shared_mat("lens", aw, {})
	if _hot != null:
		_hot.material_override = shared_mat("hot", aw, {})
	if _scorch != null:
		_scorch.material_override = shared_mat("scorch", aw, {})
	if _streak != null:
		repal(_streak.material_override as ShaderMaterial, aw)
	if _motes != null:
		_motes.material_override = shared_mat("mote", aw, {})
	if _smoke != null:
		_smoke.material_override = shared_mat("smoke", aw, {})
	_own_parts()
	_flash = 1.0


## 换大小（觉醒 2.4 → 3.0）：整体缩放，不换网格
func resize(sz: float, sec := 0.25) -> void:
	size = sz
	_scale_to = sz / _mesh_len
	if sec <= 0.0:
		_scale_k = _scale_to
		_apply_scale()


func _apply_scale() -> void:
	if _body != null:
		_body.scale = Vector3.ONE * _scale_k * _far_k
		_body.position = Vector3(0.0, 0.0, -_grip * _mesh_len * _scale_k * _far_k)


## 亮一拍（出手 / 命中 / 跳电的那一下）：整根矛过曝、矛尖的光团胀一下、横向光斑一闪，平滑落回
func surge(sec := 0.1) -> void:
	_surge_t = maxf(_surge_t, sec)


## 旧接口名（第一版是黑白对调的负形帧；现在 = surge）
func neg_flash(sec := 0.05) -> void:
	surge(maxf(sec, 0.08))


## 整根亮起来再退（凝出 / 被用到的那一下）
func flash(v := 1.0) -> void:
	_flash = maxf(_flash, v)


## 凝出来：一道细光从矛尖画到矛尾、再鼓成整根（sec 秒）
func appear(sec := 0.18) -> void:
	_hidden = false
	visible = true
	_fade = minf(_fade, 0.02)
	_fade_to = 1.0
	_fade_rate = 1.0 / maxf(sec, 0.01)
	_free_on_fade = false
	_flash = 1.0


## 2026-12-07 消融幻化（用户：「凝聚武器的效果不明显，用消融的表现幻化出一个雷电长矛」）：整根直接是实的宽度，
## 但先是看不见的 —— 从矛尾到矛尖沿噪声一块块「烧」出来，前沿一道白热的齿口边、往外蹦火星；sec 秒烧到矛尖，最后整根亮一拍成形
func dissolve_in(sec := 0.5) -> void:
	_hidden = false
	visible = true
	_fade = 1.0
	_fade_to = 1.0
	_free_on_fade = false
	_dslv = -0.02
	_dslv_rate = 1.14 / maxf(sec, 0.01)
	_dslv_sp = 0.0


## 消融幻化烧完了没
func dissolved() -> bool:
	return _dslv >= 1.5


## 立刻烧完（出膛时还没幻化完的直接成形）
func dissolve_finish() -> void:
	if _dslv < 1.5:
		_dslv = 2.0
		_sync(0.0)


## 消散：收成一道细光熄掉（sec 秒）；free = 熄完删节点，否则只是藏起来（appear 再凝出来）
func vanish(sec := 0.15, free := false) -> void:
	_fade_to = 0.0
	_fade_rate = 1.0 / maxf(sec, 0.01)
	_free_on_fade = free
	# 已经淡没了（先 vanish 藏起来的）：_tick_look 里 _fade == _fade_to 不会再走到释放，这里直接收掉
	if free and _fade <= 0.0 and state != S.DEAD:
		state = S.DEAD
		queue_free()


func shown() -> bool:
	return visible and _fade_to > 0.5


## 每帧把「多亮 / 多宽」推给各层
func _sync(dt: float) -> void:
	if _mesh == null:
		return
	var sg := clampf(_surge_t / 0.1, 0.0, 1.0)
	var breathe := 0.92 + 0.08 * sin(_age * 2.3 + _seed)
	var lit := breathe + 0.5 * _flash + 0.7 * sg
	var vis := _fade * _fade * (3.0 - 2.0 * _fade)
	var wkk := _scale_k * _far_k * lerpf(0.3, 1.0, vis) * (1.0 + 0.22 * _flash + 0.3 * sg)
	ip(_mesh, "fade", vis * lit)
	ip(_mesh, "wk", wkk)
	ip(_mesh, "seed", _seed)
	ip(_mesh, "dslv", _dslv)
	# 消融中：矛尖的光片等烧到矛尖才亮
	var dk := 1.0 if _dslv >= 1.5 else clampf((_dslv - 0.85) / 0.27, 0.0, 1.0)
	for e: Array in _extra:
		var mi := e[0] as MeshInstance3D
		mi.rotation.z += float(e[1]) * dt
		ip(mi, "fade", vis * vis * float(e[2]) * (0.85 + 0.6 * sg + 0.3 * _flash))
		ip(mi, "wk", wkk)
		ip(mi, "seed", _seed + 1.7)
		ip(mi, "dslv", _dslv)
	var k := _mesh_len / 2.4
	var kw := pow(k, 0.86)
	var fly_k := 1.0 if flying() else 0.0
	var tg := (0.7 + 0.1 * sin(_age * 5.1 + _seed) + 0.5 * _flash + 0.9 * sg + 0.5 * fly_k)
	_tipc.scale = Vector3.ONE * kw * (0.62 + 0.25 * sg + 0.3 * fly_k + 0.15 * _flash)
	ip(_tipc, "fade", vis * tg * 0.8 * dk)
	_star.scale = Vector3.ONE * kw * (0.55 + 0.5 * sg + 0.25 * _flash)
	ip(_star, "fade", vis * (0.42 + 0.12 * sin(_age * 3.7) + 0.8 * sg + 0.4 * _flash) * dk)
	var lens_k := maxf(sg, maxf(fly_k * 0.75, _flash * 0.6)) * dk
	_lens.visible = lens_k > 0.02 and vis > 0.3
	if _lens.visible:
		_lens.scale = Vector3(kw * (3.0 + 2.4 * lens_k), kw * 0.3, 1.0)
		ip(_lens, "fade", vis * lens_k)
	if _hot != null and _hot.visible:
		_heat = maxf(_heat - dt * 1.4, 0.0)
		var hk := 0.34 + 0.12 * sin(_age * 9.0 + _seed) + 0.8 * _heat
		_hot.position = Vector3(0.0, 0.0, _mesh_len * _grip)
		_hot.scale = Vector3.ONE * kw * (0.7 + 0.5 * _heat)
		ip(_hot, "fade", vis * hk)
	if _scorch != null and _scorch.visible:
		ip(_scorch, "open", clampf(0.26 + 0.74 * _heat + 0.05 * sin(_age * 2.1), 0.0, 1.0))
		ip(_scorch, "fade", vis)
	if _motes != null:
		_motes.emitting = visible and vis > 0.6 and state != S.DEAD and _dslv >= 1.5


func _tick_look(dt: float) -> void:
	if _surge_t > 0.0:
		_surge_t = maxf(_surge_t - dt, 0.0)
	if _flash > 0.0:
		_flash = maxf(_flash - dt * 4.0, 0.0)
	if _fade != _fade_to:
		_fade = move_toward(_fade, _fade_to, dt * _fade_rate)
		if _fade <= 0.0:
			if _free_on_fade:
				state = S.DEAD
				queue_free()
				return
			_hidden = true
			visible = false
	if _scale_k != _scale_to:
		_scale_k = move_toward(_scale_k, _scale_to, dt * 2.0)
	_apply_scale()
	if _dslv < 1.5:
		_tick_dissolve(dt)
	_sync(dt)


func _tick_dissolve(dt: float) -> void:
	_dslv += dt * _dslv_rate
	if _dslv >= 1.12:
		# 烧到矛尖：整根亮一拍、矛尖炸一颗星芒 = 成形
		_dslv = 2.0
		_flash = 1.0
		surge(0.12)
		star(_where(), tip_pos(), 0.9 * pow(_k(), 0.6), aw, 0.85, 0.22)
		return
	# 前沿大约在哪（场的均值 ≈ 0.25 + 0.5 ×（1 − u），u 0 = 矛尖）：往外蹦几颗火星
	_dslv_sp -= dt
	if _dslv_sp <= 0.0 and visible:
		_dslv_sp = 0.07 if _lite() else 0.035
		var u := clampf(1.0 - (_dslv - 0.25) / 0.5, 0.0, 1.0)
		var p := shaft_pos(u)
		var ax := aim_dir()
		var side := ax.cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
		var out := (side * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(0.2, 1.0)).normalized()
		sparks(_where(), p, out, 2 if _lite() else 4, aw, 3.5 * pow(_k(), 0.4), 80.0, 0.32, 0.7 * pow(_k(), 0.5))


func _tick_idle(cdt: float) -> void:
	_life -= cdt
	if _life <= 0.0 and _fade_to > 0.5:
		ev = "expire"
		ended.emit("expire")
		pop()


func _quiet_end(why: String) -> void:
	if state == S.DEAD:
		return
	ev = why
	ended.emit(why)
	state = S.DEAD
	queue_free()


## 散掉：整根过曝一拍 → 收成一道细光熄掉；同时沿矛身迸出细火花、几道碎电、一缕烟，原地留一口余辉
func pop(big := false) -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	_streak_off()
	if not is_inside_tree():
		queue_free()
		return
	ended.emit("pop")
	var k := _k()
	var kw := pow(k, 0.86)
	if _motes != null:
		_motes.emitting = false
	if _scorch != null and _scorch.visible:
		_cool_off(_scorch)
		_scorch = null
	if visible and _fade > 0.5 and _cam_d(shaft_pos(0.5)) > 2.5:
		var par := _where()
		var n := 2 if _lite() else 3
		for i in n:
			var u := (float(i) + randf()) / float(n)
			var p0 := shaft_pos(u)
			var dir := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)).normalized()
			arc(par, p0, p0 + dir * randf_range(0.3, 0.6) * kw, 0.014 * kw, aw, 0.12, 0.1 * kw, 2)
		glow_card(par, shaft_pos(0.45), 1.5 * kw, aw, 0.9, 0.2)
		var ax := aim_dir()
		for i in (2 if _lite() else 4):
			var pc := shaft_pos((float(i) + 0.5) / 4.0)
			sparks(par, pc, (Vector3.UP + ax * randf_range(-0.6, 0.6)).normalized(), 4 if _lite() else 7, aw, 4.5 * pow(kw, 0.4), 85.0, 0.65, pow(kw, 0.5))
		smoke(par, shaft_pos(0.5), 2 if _lite() else 4, aw, 0.7 * kw, 0.5, 0.8, _mesh_len * _scale_k * 0.3)
		trail_seg(par, shaft_pos(0.0), shaft_pos(1.0), 0.05 * kw, aw, 0.3)
		if big or k > 1.6:
			Vfx.space_ring(shaft_pos(0.5), 0.9 * kw, P.glow(aw), 0.28, 0.045)
			light_ring(par, shaft_pos(0.5), ax, 0.3 * kw, 1.5 * kw, aw, 0.3, 1.0)
			flare(par, shaft_pos(0.3), 5.0 * kw, aw, 1.0, 0.2)
	var wr: WeakRef = weakref(self)
	_surge_t = 0.0
	_flash = 0.0
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		var me: Variant = wr.get_ref()
		if me != null and is_instance_valid(me):
			(me as Node).call("_pop_step", x), 0.0, 1.0, 0.17)
	tw.tween_callback(queue_free)


func _pop_step(x: float) -> void:
	# 前 30%：越来越亮越来越细；之后一路熄
	var lit := lerpf(1.2, 2.6, clampf(x / 0.3, 0.0, 1.0)) * (1.0 - smoothstep(0.3, 1.0, x))
	var w := _scale_k * lerpf(1.25, 0.2, x)
	ip(_mesh, "fade", lit)
	ip(_mesh, "wk", w)
	for e: Array in _extra:
		ip((e[0] as MeshInstance3D), "fade", lit * 0.6)
	var kw := pow(_mesh_len / 2.4, 0.86)
	_tipc.scale = Vector3.ONE * kw * lerpf(0.8, 1.6, x)
	ip(_tipc, "fade", lit * 0.7)
	ip(_star, "fade", lit * 0.6)
	_lens.visible = false
	if _hot != null:
		ip(_hot, "fade", lit * 0.5)


func _process(dt: float) -> void:
	if state == S.DEAD:
		return
	var cdt := Combat.cdt(dt)
	dt = minf(dt, 0.05)
	_age += dt
	prev = tip_pos()
	match state:
		S.HOVER:
			_tick_hover(dt)
		S.FLY:
			_tick_fly(cdt, dt)
		S.STUCK:
			_tick_stuck(cdt, dt)
		S.GROUND:
			_tick_ground(cdt, dt)
		S.RECALL:
			_tick_recall(cdt, dt)
		S.IDLE:
			_tick_idle(cdt)
	if state != S.DEAD:
		_tick_look(dt)


static func _aim_of(h: Node3D) -> Vector3:
	if h.has_method("aim_point"):
		return h.call("aim_point")
	if h.has_method("center"):
		return h.call("center")
	return h.global_position + Vector3.UP * 0.9


static func _body_r(h: Node3D) -> float:
	return float(h.call("hit_radius")) if h.has_method("hit_radius") else 0.0


static func _alive(h: Node3D) -> bool:
	if not is_instance_valid(h) or not h.is_inside_tree():
		return false
	if h.has_method("is_alive"):
		return bool(h.call("is_alive"))
	var a: Variant = h.get("alive")
	return bool(a) if a is bool else true


# ================================================================ 材质（五个节点共用）

static func v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func _root_ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root)


## 特效库（软依赖）：lz_vfx.gd 在、能编译、有名叫 fn 的函数并且收得下 argc 个参数，就返回它的脚本，否则 null（用这个文件里自己的）
static func vfx_lib(fn := "", argc := -1) -> GDScript:
	if not ResourceLoader.exists(VFX_PATH):
		return null
	var key := "lz2_vfxlib"
	var gs: Variant = null
	if _root_ok() and Vfx.root.has_meta(key):
		gs = Vfx.root.get_meta(key)
	else:
		gs = load(VFX_PATH)
		if not (gs is GDScript) or not (gs as GDScript).can_instantiate():
			gs = false
		if _root_ok():
			Vfx.root.set_meta(key, gs)
	if not (gs is GDScript):
		return null
	if fn != "":
		var found := false
		for m: Dictionary in (gs as GDScript).get_script_method_list():
			if str(m.get("name", "")) != fn:
				continue
			var total := (m.get("args", []) as Array).size()
			var defs := (m.get("default_args", []) as Array).size()
			found = argc < 0 or (argc <= total and argc >= total - defs)
			break
		if not found:
			return null
	return gs as GDScript


## 一张「光」的材质（shaders/lzn_light.gdshader）。o：shape / kind / width / core_w / glow_k / shade / fringe / bright / px_min / flow / noise_k / noise_scale
##   / reveal / push / roll / prio（render_priority）/ pal（"glow" 缺省 · "mid" 辉光用余辉色 · "smoke" 烟色 · "spec" 不跟配色）/ core · glow · dark（直接给颜色）
static var _matp_on := -1


## 兼容渲染器（网页 / 手机 / --gl）：常驻件的参数写在材质上（见 _own_parts）
static func matp() -> bool:
	if _matp_on < 0:
		_matp_on = 1 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0
	return _matp_on == 1


## 给这一件复制一张自己的 lzn_light_m 材质（参数 / 配色 / 渲染顺序照抄，逐实例参数的现值搬到材质上）；已经是自己的就不动
static func own_mat(gi: GeometryInstance3D) -> void:
	if gi == null or not is_instance_valid(gi) or not matp():
		return
	var src := gi.material_override as ShaderMaterial
	if src == null or src.has_meta("lzp"):
		return
	var m := ShaderMaterial.new()
	m.shader = SH_M
	for u: Dictionary in SH.get_shader_uniform_list():
		var un := str(u["name"])
		var v: Variant = src.get_shader_parameter(un)
		if v != null:
			m.set_shader_parameter(un, v)
	m.render_priority = src.render_priority
	for k: StringName in src.get_meta_list():
		m.set_meta(k, src.get_meta(k))
	m.set_meta("lzp", true)
	for pn: String in ["fade", "wk", "seed", "open", "dslv"]:
		var iv: Variant = gi.get_instance_shader_parameter(pn)
		if iv != null:
			m.set_shader_parameter(pn, iv)
	gi.material_override = m


## 写一件的「逐实例」参数：材质是自己的（own_mat 过）就写在材质上，否则走逐实例参数
static func ip(gi: GeometryInstance3D, pname: String, v: Variant) -> void:
	var m := gi.material_override
	if m != null and m.has_meta("lzp"):
		(m as ShaderMaterial).set_shader_parameter(pname, v)
	else:
		gi.set_instance_shader_parameter(pname, v)


static func light_mat(aw_on: bool, o := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("noise_tex", NOISE)
	for key: String in ["shape", "kind", "width", "core_w", "core_k", "glow_k", "shade", "fringe", "bright", "px_min", "flow", "noise_k", "noise_scale", "reveal", "push", "roll"]:
		if o.has(key):
			m.set_shader_parameter(key, o[key])
	m.render_priority = int(o.get("prio", 0))
	m.set_meta("pal", str(o.get("pal", "glow")))
	if o.has("core"):
		m.set_meta("core", o["core"])
	if o.has("glow"):
		m.set_meta("glow", o["glow"])
	repal(m, aw_on)
	return m


## 按 觉醒 × 名字 缓存在 Vfx.root 上的公用材质（光片 / 电弧 / 粒子：强度、宽度、种子走逐实例参数，材质大家共用）
static func shared_mat(name: String, aw_on: bool, o := {}) -> ShaderMaterial:
	var key := "lz2_mat_%s_%d" % [name, 1 if aw_on else 0]
	if _root_ok() and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var oo := o
	if MAT_DEFS.has(name):
		oo = MAT_DEFS[name]      # 几处都要用的材质只在 MAT_DEFS 定一次：谁先建（预热 / 第一次用）都是同一套参数
	if oo.is_empty():
		# 换配色时只给了名字：照另一套配色那张抄参数
		var other := "lz2_mat_%s_%d" % [name, 0 if aw_on else 1]
		if _root_ok() and Vfx.root.has_meta(other):
			var src: ShaderMaterial = Vfx.root.get_meta(other)
			var m2 := src.duplicate() as ShaderMaterial
			m2.set_meta("pal", src.get_meta("pal", "glow"))
			repal(m2, aw_on)
			Vfx.root.set_meta(key, m2)
			return m2
	var m := light_mat(aw_on, oo)
	if _root_ok():
		Vfx.root.set_meta(key, m)
	return m


## 换配色（平时：白芯 + 冷银蓝辉光；觉醒：暖白 + 淡金）
static func repal(m: ShaderMaterial, aw_on: bool) -> void:
	if m == null:
		return
	var pal := str(m.get_meta("pal", "glow"))
	if pal == "spec":
		return
	var core: Color = m.get_meta("core") if m.has_meta("core") else P.core(aw_on)
	var glow: Color = P.glow(aw_on)
	if aw_on:
		# 觉醒 = 暖白 + 一层淡金：金只留在光晕的外沿，别把整根染黄
		glow = glow.lerp(P.core(true), 0.38)
	if m.has_meta("glow"):
		glow = m.get_meta("glow")
	elif pal == "mid":
		glow = P.mid(aw_on)
	elif pal == "smoke":
		glow = P.smoke(aw_on)
		core = P.glow(aw_on)
	m.set_shader_parameter("col_core", v3(core))
	m.set_shader_parameter("col_glow", v3(glow))
	m.set_shader_parameter("col_dark", v3(P.dark(aw_on)))
	m.set_shader_parameter("col_haze", v3(P.smoke(aw_on).lerp(P.glow(aw_on), 0.12)))


static func _mi(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("lz_part", true)
	if parent != null:
		parent.add_child(mi)
	return mi


# ================================================================ 网格工具

static func _cached(key: String, build: Callable) -> Mesh:
	var k := "lz2_m_" + key
	if _root_ok() and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: Mesh = build.call()
	if _root_ok():
		Vfx.root.set_meta(k, m)
	return m


## 单位方片（1 × 1，光片 / 贴地光斑用；节点缩放 = 大小）
static func quad() -> Mesh:
	return _cached("quad", func() -> Mesh:
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		return q)


## 光带网格：strips = 若干条 [点 PackedVector3Array, 相对半宽 PackedFloat32Array, 亮度 PackedFloat32Array（可空 = 全 1）, 是否闭合 bool（可省）]。
## 每个点出两个顶点（UV.x = 0 / 1），NORMAL = 这一点的走向，UV.y = 沿这一条 0..1，UV2 = (相对半宽, 亮度)。真正的宽度（米）= 相对半宽 × 材质 width × 实例 wk
static func beam_mesh(strips: Array) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for s: Array in strips:
		var pts: PackedVector3Array = s[0]
		var ws: PackedFloat32Array = s[1]
		var brs: PackedFloat32Array = s[2] if s.size() > 2 else PackedFloat32Array()
		var closed: bool = s.size() > 3 and bool(s[3])
		var n := pts.size()
		if n < 2:
			continue
		var total := 0.0
		for i in n - 1:
			total += pts[i].distance_to(pts[i + 1])
		total = maxf(total, 1e-5)
		var base := vs.size()
		var acc := 0.0
		for i in n:
			var pa := pts[(i - 1 + n) % n] if closed else pts[maxi(i - 1, 0)]
			var pb := pts[(i + 1) % n] if closed else pts[mini(i + 1, n - 1)]
			var t := pb - pa
			t = t.normalized() if t.length_squared() > 1e-12 else Vector3(0, 0, 1)
			if i > 0:
				acc += pts[i - 1].distance_to(pts[i])
			var br := brs[i] if i < brs.size() else 1.0
			for sd in 2:
				vs.append(pts[i])
				ns.append(t)
				uv.append(Vector2(float(sd), acc / total))
				uv2.append(Vector2(ws[i], br))
			if i > 0:
				var q := base + i * 2
				idx.append_array(PackedInt32Array([q - 2, q - 1, q, q - 1, q + 1, q]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 单位直线光带：(0,0,0) → (0,0,1)。kind 0 = 两头收尖的余辉；1 = 头粗尾尖、越往后越暗的拖尾光束；2 = 等宽
static func line_mesh(kind: int) -> Mesh:
	return _cached("line_%d" % kind, func() -> Mesh:
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var brs := PackedFloat32Array()
		var n := 10
		for i in n + 1:
			var t := float(i) / float(n)
			pts.append(Vector3(0.0, 0.0, t))
			match kind:
				0:
					ws.append(pow(sin(PI * t), 0.6))
					brs.append(1.0)
				1:
					ws.append(pow(1.0 - t, 0.75) * smoothstep(0.0, 0.06, t) * 0.9 + 0.1 * (1.0 - t))
					brs.append(pow(1.0 - t, 1.6) * 1.15)
				_:
					ws.append(1.0)
					brs.append(1.0)
		return beam_mesh([[pts, ws, brs]]))


# ---------------------------------------------------------------- 雷矛网格

## 矛尖在原点、矛身往 +Z（节点的 -Z = 矛尖指的方向）。按长度缓存；长度决定细节档
static func spear_mesh(sz: float) -> Mesh:
	var key := int(round(sz * 10.0))
	return _cached("spear_%d" % key, func() -> Mesh: return _build_spear(float(key) / 10.0))


## 矛的中轴（带两处闪电折角）：返回 [[u, 偏移 x, 偏移 y], …]，偏移按 kw 米
static func _spine() -> Array:
	return [[0.0, 0.0, 0.0], [0.045, 0.0, 0.0], [0.1, 0.0, 0.0], [0.19, 0.0, 0.0], [0.285, -0.012, 0.0], [0.325, 0.066, 0.02],
		[0.45, 0.058, 0.016], [0.585, 0.048, 0.01], [0.63, -0.05, -0.036], [0.78, -0.036, -0.026], [0.9, -0.016, -0.012], [1.0, 0.0, 0.0]]


static func _build_spear(L: float) -> ArrayMesh:
	var kw := pow(L / 2.4, 0.86)                 # 粗细不跟着长度等比放大（大矛不变成棒槌）
	# ---- 主刃（只有这一条带光晕）：矛尖针一样细 → 矛头鼓到最宽 → 收成细杆 → 尾端散掉
	var sp := _spine()
	var pts := PackedVector3Array()
	var ws := PackedFloat32Array()
	var brs := PackedFloat32Array()
	var wprof := [0.0, 0.62, 1.0, 0.8, 0.56, 0.52, 0.5, 0.5, 0.48, 0.44, 0.34, 0.0]
	var bprof := [1.5, 1.35, 1.2, 1.1, 1.0, 1.0, 0.95, 0.95, 0.9, 0.85, 0.7, 0.3]
	for i in sp.size():
		var e: Array = sp[i]
		pts.append(Vector3(float(e[1]) * kw, float(e[2]) * kw, float(e[0]) * L))
		ws.append(float(wprof[i]))
		brs.append(float(bprof[i]))
	return beam_mesh([[pts, ws, brs]])


## 矛的光晕：单位长（原点 → +Z 1）的直光带，宽度跟着矛的轮廓走（矛头鼓、杆细、两头收掉）；节点 z 缩放 = 矛长
static func halo_mesh() -> Mesh:
	return _cached("spear_halo", func() -> Mesh:
		var us := [-0.03, 0.0, 0.05, 0.1, 0.2, 0.3, 0.5, 0.75, 0.92, 1.03]
		var wp := [0.0, 0.5, 0.9, 1.0, 0.82, 0.6, 0.52, 0.48, 0.36, 0.0]
		var bp := [0.6, 1.3, 1.3, 1.2, 1.05, 1.0, 0.95, 0.9, 0.7, 0.2]
		var pts := PackedVector3Array()
		for u: float in us:
			pts.append(Vector3(0.0, 0.0, u))
		return beam_mesh([[pts, PackedFloat32Array(wp), PackedFloat32Array(bp)]]))


## 矛身上的细件（不带光晕的细光刃，另一张材质）：折角处冲过头的细刺、矛头后面往后掠的光翼、尾端散开的几缕
static func spear_detail_mesh(sz: float) -> Mesh:
	var key := int(round(sz * 10.0))
	return _cached("spear_d_%d" % key, func() -> Mesh: return _build_spear_detail(float(key) / 10.0))


static func _build_spear_detail(L: float) -> ArrayMesh:
	var kw := pow(L / 2.4, 0.86)
	var detail := _detail(L)
	var strips: Array = []
	var sp := _spine()
	var pts := PackedVector3Array()
	for e: Array in sp:
		pts.append(Vector3(float(e[1]) * kw, float(e[2]) * kw, float(e[0]) * L))
	# ---- 折角处冲过头的细刺（闪电拐弯时甩出去的那一下）：两处折角、各两头
	var spurs := [[4, 5, 1.0], [5, 4, -1.0], [7, 8, 1.0], [8, 7, -1.0]]
	for s: Array in spurs:
		var a: Vector3 = pts[int(s[0])]
		var b: Vector3 = pts[int(s[1])]
		var along := Vector3(0.0, 0.0, float(s[2]))
		var d := ((a - b).normalized() * 0.4 + along * 0.6).normalized()
		var ln := (0.1 if float(s[2]) > 0.0 else 0.16) * kw + 0.02 * L
		strips.append([PackedVector3Array([a - d * 0.02 * kw, a + d * ln * 0.45, a + d * ln]), PackedFloat32Array([0.7, 0.45, 0.0]), PackedFloat32Array([1.0, 0.95, 0.6])])
	# ---- 矛头后面往后掠的光翼：三片绕轴 120° 一片（哪边看都至少看见两片）；大号的更长、再加一圈短的
	var wings := 3 if detail < 2 else 4
	for wi in wings:
		var ang := TAU * float(wi) / float(wings) + 0.5
		var o := Vector3(cos(ang), sin(ang), 0.0)
		var a2 := Vector3(0.0, 0.0, 0.1 * L)
		var m2 := a2 + o * 0.075 * kw + Vector3(0, 0, 0.055 * L)
		var b2 := a2 + o * (0.125 + 0.03 * float(detail)) * kw + Vector3(0, 0, (0.165 + 0.02 * float(detail)) * L)
		strips.append([PackedVector3Array([a2, m2, b2]), PackedFloat32Array([1.0, 0.8, 0.0]), PackedFloat32Array([1.15, 1.0, 0.7])])
		if detail >= 2:
			var o2 := Vector3(cos(ang + 0.6), sin(ang + 0.6), 0.0)
			var a3 := Vector3(0.0, 0.0, 0.2 * L)
			strips.append([PackedVector3Array([a3, a3 + o2 * 0.07 * kw + Vector3(0, 0, 0.03 * L), a3 + o2 * 0.11 * kw + Vector3(0, 0, 0.09 * L)]),
				PackedFloat32Array([0.7, 0.55, 0.0]), PackedFloat32Array([1.0, 0.9, 0.6])])
	# ---- 尾：三缕往外散的细光
	for ti in 3:
		var ang2 := TAU * float(ti) / 3.0 + 1.3
		var o3 := Vector3(cos(ang2), sin(ang2), 0.0)
		var a4 := Vector3(-0.016 * kw, -0.012 * kw, 0.9 * L)
		strips.append([PackedVector3Array([a4, a4 + o3 * 0.03 * kw + Vector3(0, 0, 0.05 * L), a4 + o3 * 0.085 * kw + Vector3(0, 0, 0.115 * L)]),
			PackedFloat32Array([0.55, 0.4, 0.0]), PackedFloat32Array([0.8, 0.7, 0.3])])
	return beam_mesh(strips)


## 缠身的两股螺旋电丝（蓄力 / 巨矛）：绕矛身 2.5 圈，带一点闪电的抖
static func helix_mesh(sz: float) -> Mesh:
	var key := int(round(sz * 10.0))
	return _cached("helix_%d" % key, func() -> Mesh:
		var L := float(key) / 10.0
		var kw := pow(L / 2.4, 0.86)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9173 + key
		var strips: Array = []
		for h in 2:
			var pts := PackedVector3Array()
			var ws := PackedFloat32Array()
			var n := 46
			for i in n + 1:
				var t := float(i) / float(n)
				var a := TAU * 2.5 * t + PI * float(h)
				var r := (0.1 + 0.05 * sin(t * 9.0 + float(h))) * kw * (0.4 + 0.6 * sin(PI * t))
				var jit := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0.0) * 0.022 * kw
				pts.append(Vector3(cos(a) * r, sin(a) * r, (0.12 + 0.8 * t) * L) + jit)
				ws.append(pow(sin(PI * t), 0.5) * (0.6 + 0.4 * rng.randf()))
			strips.append([pts, ws])
		return beam_mesh(strips))


## 绕着矛身的碎光片（巨矛）：一圈圈悬着的短光刃，顺着矛身的方向
static func shards_mesh(sz: float) -> Mesh:
	var key := int(round(sz * 10.0))
	return _cached("shards_%d" % key, func() -> Mesh:
		var L := float(key) / 10.0
		var kw := pow(L / 2.4, 0.86)
		var rng := RandomNumberGenerator.new()
		rng.seed = 2221 + key
		var strips: Array = []
		var n := 14 if L < 9.0 else 26
		for i in n:
			var t := (float(i) + rng.randf()) / float(n)
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.2, 0.42) * kw
			var z := (0.12 + 0.8 * t) * L
			var ln := rng.randf_range(0.14, 0.34) * kw
			var c := Vector3(cos(a) * r, sin(a) * r, z)
			var tilt := Vector3(-sin(a), cos(a), 0.0) * rng.randf_range(-0.3, 0.3)
			var d := (Vector3(0, 0, 1) + tilt).normalized()
			strips.append([PackedVector3Array([c - d * ln * 0.5, c - d * ln * 0.1, c + d * ln * 0.5]), PackedFloat32Array([0.0, rng.randf_range(0.5, 1.0), 0.0]),
				PackedFloat32Array([0.9, 1.0, 0.7])])
		return beam_mesh(strips))


# ---------------------------------------------------------------- 光液环

## 单位半径的「光液环」（躺在 XY 面）：一圈粗细不匀的光（像被甩出来的液态光：两处鼓、几处细到快断），外面带一两缕顺着转向甩出去的拖尾。variant 0..3
static func ring_mesh(variant: int) -> Mesh:
	var v := posmod(variant, 4)
	return _cached("ring_%d" % v, func() -> Mesh:
		var rng := RandomNumberGenerator.new()
		rng.seed = 6113 * (v + 2)
		var n := 64
		var pts := PackedVector3Array()
		var ws := PackedFloat32Array()
		var brs := PackedFloat32Array()
		var p1 := rng.randf() * TAU
		var p2 := rng.randf() * TAU
		for i in n:
			var a := TAU * float(i) / float(n)
			var lobe := pow(0.5 + 0.5 * sin(a + p1), 2.0) * 0.75 + pow(0.5 + 0.5 * sin(a * 2.0 + p2), 3.0) * 0.4
			var w := clampf(0.2 + lobe, 0.12, 1.0)
			var r := 1.0 + 0.035 * sin(a * 3.0 + p2) + 0.02 * sin(a * 7.0 + p1)
			pts.append(Vector3(cos(a) * r, sin(a) * r, 0.03 * sin(a * 2.0 + p1)))
			ws.append(w)
			brs.append(0.8 + 0.4 * w)
		# 闭合：把第一个点再接一次
		pts.append(pts[0])
		ws.append(ws[0])
		brs.append(brs[0])
		var strips: Array = [[pts, ws, brs]]
		# 甩出去的拖尾：从最鼓的地方沿切向往外螺旋
		var tails := 1 + (v % 2)
		for ti in tails:
			var a0 := -p1 + PI * 0.5 + PI * float(ti) + rng.randf_range(-0.3, 0.3)
			var tp := PackedVector3Array()
			var tw := PackedFloat32Array()
			var tb := PackedFloat32Array()
			var m := 12
			for j in m + 1:
				var t := float(j) / float(m)
				var a := a0 - t * rng.randf_range(0.9, 1.3)
				var r := 1.0 + 0.3 * t * t + 0.06 * t
				tp.append(Vector3(cos(a) * r, sin(a) * r, 0.05 * t))
				tw.append(0.5 * pow(1.0 - t, 1.3))
				tb.append(1.0 - 0.6 * t)
			strips.append([tp, tw, tb])
		return beam_mesh(strips))


static func lring_mat(aw_on: bool) -> ShaderMaterial:
	return shared_mat("lring", aw_on, {"width": 0.21, "core_w": 0.4, "glow_k": 0.8, "shade": 0.34, "fringe": 0.26, "flow": 0.6, "noise_k": 0.3, "noise_scale": 2.0, "px_min": 1.8})


## 一个往外胀开的光液环（立着：法线 normal）：r0 → r1 米，dur 秒里先亮后熄。重命中 / 巨矛散掉 / 裂隙合拢用
static func light_ring(parent: Node, pos: Vector3, normal: Vector3, r0: float, r1: float, aw_on: bool, dur := 0.3, strength := 1.0) -> MeshInstance3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var m := lring_mat(aw_on)
	var mi := _mi(ring_mesh(randi() % 4), m, parent)
	mi.top_level = true
	mi.add_to_group(GROUP)
	var z := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.FORWARD
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	var bs := Basis(x, z.cross(x), z) * Basis(Vector3(0, 0, 1), randf() * TAU)
	mi.global_transform = Transform3D(bs.scaled(Vector3.ONE * r0), pos)
	mi.extra_cull_margin = r1
	mi.set_instance_shader_parameter("seed", randf() * 9.0)
	var wr: WeakRef = weakref(mi)
	# 小环（裂隙合拢 / 弧梢）按比例画粗一点，不然只剩一圈铁丝
	var thick_k := clampf(1.3 / maxf(r1, 0.1), 1.0, 2.6)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Variant = wr.get_ref()
		if n == null or not is_instance_valid(n):
			return
		var q := n as MeshInstance3D
		var e := 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t)
		var r := lerpf(r0, r1, e)
		q.global_transform = Transform3D(bs.rotated(z, t * 0.9).scaled(Vector3.ONE * r), pos)
		q.set_instance_shader_parameter("fade", strength * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.35, 1.0, t)) * 1.3)
		q.set_instance_shader_parameter("wk", r * lerpf(1.3, 0.35, t) * thick_k), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)
	return mi


# ================================================================ 光片

## 贴地的一团过曝白光（ref1 落点那种：光压得很低、横着铺开）：一张又宽又扁、正对镜头的光 + 地面上一摊烧白。
## r = 半径（米）；dur 秒里很快亮起、慢慢熄。只在局部，不是全屏。
static func ground_bloom(parent: Node, pos: Vector3, r: float, aw_on: bool, strength := 1.0, dur := 0.45) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var low := _mi(quad(), shared_mat("lowglow", aw_on), parent)
	low.top_level = true
	low.add_to_group(GROUP)
	low.global_transform = Transform3D(Basis.from_scale(Vector3(r * 3.4, r * 0.8, 1.0)), pos + Vector3.UP * r * 0.16)
	low.extra_cull_margin = r * 2.0
	low.set_instance_shader_parameter("fade", 0.0)
	var hot := _mi(quad(), shared_mat("ghot", aw_on), parent)
	hot.top_level = true
	hot.add_to_group(GROUP)
	hot.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * r * 2.6), pos + Vector3.UP * 0.05)
	hot.set_instance_shader_parameter("fade", 0.0)
	var wl: WeakRef = weakref(low)
	var wh: WeakRef = weakref(hot)
	var tw := low.create_tween()
	tw.tween_method(func(t: float) -> void:
		var f := strength * smoothstep(0.0, 0.14, t) * pow(1.0 - smoothstep(0.14, 1.0, t), 1.6)
		var a: Variant = wl.get_ref()
		if a != null and is_instance_valid(a):
			var q := a as MeshInstance3D
			q.set_instance_shader_parameter("fade", f * 1.15)
			var w := lerpf(0.75, 1.15, smoothstep(0.0, 0.5, t))
			q.global_transform = Transform3D(Basis.from_scale(Vector3(r * 3.4 * w, r * 0.8 * lerpf(1.0, 0.7, t), 1.0)), pos + Vector3.UP * r * 0.16)
		var b: Variant = wh.get_ref()
		if b != null and is_instance_valid(b):
			(b as MeshInstance3D).set_instance_shader_parameter("fade", f), 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		var a: Variant = wl.get_ref()
		if a != null and is_instance_valid(a):
			(a as Node).queue_free()
		var b: Variant = wh.get_ref()
		if b != null and is_instance_valid(b):
			(b as Node).queue_free())


## 一团正对镜头的柔光（kind 1 圆光 / 2 横向光斑 / 3 四芒星）。size = 直径（米）；dur > 0 = 自己亮一下熄掉，≤ 0 = 常驻（调用的人管）
static func glow_card(parent: Node, pos: Vector3, size_m: float, aw_on: bool, strength := 1.0, dur := 0.0, kind := 1) -> MeshInstance3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var m: ShaderMaterial
	match kind:
		2:
			m = shared_mat("lens", aw_on, {"shape": 1, "kind": 2, "core_w": 0.2, "glow_k": 0.5, "fringe": 0.5})
		3:
			m = shared_mat("star", aw_on, {"shape": 1, "kind": 3, "core_w": 0.05, "glow_k": 0.35, "fringe": 0.55, "shade": 0.0})
		_:
			m = shared_mat("glow", aw_on, {"shape": 1, "kind": 1, "core_w": 0.12, "glow_k": 0.85, "shade": 0.2})
	var mi := _mi(quad(), m, parent)
	mi.top_level = true
	mi.add_to_group(GROUP)
	mi.global_transform = Transform3D(Basis.from_scale(Vector3(size_m, size_m * (0.085 if kind == 2 else 1.0), 1.0)), pos)
	mi.set_instance_shader_parameter("fade", strength)
	if dur > 0.0:
		var wr: WeakRef = weakref(mi)
		var tw := mi.create_tween()
		tw.tween_method(func(t: float) -> void:
			var n: Variant = wr.get_ref()
			if n != null and is_instance_valid(n):
				(n as MeshInstance3D).set_instance_shader_parameter("fade", strength * smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.3, 1.0, t)) * 1.25), 0.0, 1.0, dur)
		tw.tween_callback(mi.queue_free)
	return mi


## 横向的变形镜头光斑（穿过最亮点的一道细长横线），length = 横向总长（米）
static func flare(parent: Node, pos: Vector3, length: float, aw_on: bool, strength := 1.0, dur := 0.16) -> MeshInstance3D:
	return glow_card(parent, pos, length, aw_on, strength, dur, 2)


## 四芒星光
static func star(parent: Node, pos: Vector3, size_m: float, aw_on: bool, strength := 1.0, dur := 0.2) -> MeshInstance3D:
	return glow_card(parent, pos, size_m, aw_on, strength, dur, 3)


# ================================================================ 电弧

## 单位电弧网格：(0,0,0) → (0,0,-1) 的一道真闪电的折线（中点位移分形，横向偏移 ±1；节点缩放：x / y = 折得多开，z = 长度），带一两条细分叉。
## long = 更碎、分叉更多（长的 / 雷网）
static func bolt_mesh(long: bool, variant: int) -> Mesh:
	var v := posmod(variant, BOLT_VARS)
	return _cached("bolt_%d_%d" % [1 if long else 0, v], func() -> Mesh: return _build_bolt(long, v))


static func _build_bolt(long: bool, variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (variant + 1) + (104729 if long else 0)
	var lv := 5 if long else 4
	var n := 1 << lv
	var xs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	xs.resize(n + 1)
	ys.resize(n + 1)
	var amp := 1.0
	var step := n
	while step > 1:
		var half := step / 2
		var i := half
		while i < n:
			xs[i] = (xs[i - half] + xs[i + half]) * 0.5 + rng.randf_range(-1.0, 1.0) * amp
			ys[i] = (ys[i - half] + ys[i + half]) * 0.5 + rng.randf_range(-1.0, 1.0) * amp * 0.7
			i += step
		amp *= 0.56
		step = half
	var mx := 0.01
	for i in n + 1:
		mx = maxf(mx, maxf(absf(xs[i]), absf(ys[i])))
	var pts := PackedVector3Array()
	var ws := PackedFloat32Array()
	var brs := PackedFloat32Array()
	for i in n + 1:
		var t := float(i) / float(n)
		if i > 0 and i < n:
			t += rng.randf_range(-0.3, 0.3) / float(n)
		pts.append(Vector3(xs[i] / mx, ys[i] / mx, -t))
		ws.append(smoothstep(0.0, 0.1, t) * smoothstep(1.0, 0.9, t) * 0.75 + 0.25)
		brs.append(1.0)
	var strips: Array = [[pts, ws, brs]]
	var forks := 3 if long else (2 if variant % 2 == 0 else 1)
	for f in forks:
		var bi := rng.randi_range(2, n - 3)
		var p0 := pts[bi]
		var fp := PackedVector3Array([p0])
		var fw := PackedFloat32Array([0.5])
		var fb := PackedFloat32Array([0.8])
		var dirx := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.5, 1.1)
		var diry := rng.randf_range(-0.7, 0.7)
		var m := 4 if long else 3
		var p := p0
		for j in m:
			var tt := float(j + 1) / float(m)
			p += Vector3(dirx * rng.randf_range(0.2, 0.6), diry * rng.randf_range(0.2, 0.6) + rng.randf_range(-0.2, 0.2), -rng.randf_range(0.4, 1.0) / float(n) * 2.2)
			fp.append(p)
			fw.append(0.45 * (1.0 - tt))
			fb.append(0.75 - 0.4 * tt)
		strips.append([fp, fw, fb])
	return beam_mesh(strips)


## 一道电弧 a → b：头发丝细的过曝白芯 + 一圈柔和辉光，带一两条更淡的分叉；像真闪电那样连闪 flick 下（每下换形状），最后不是「啪」地没掉而是留一口余辉熄掉。
## thick = 粗细档（米；0.016 贴身细丝 … 0.05 雷网 … 0.12 很粗）；dur 秒后自己没；dur < 0 = 常驻（主人自己删，用 arc_place 换形状）。
## amp = 折得多开（米，< 0 自动按长度）；long = 更碎、分叉更多的（长的 / 雷网）
static func arc(parent: Node, a: Vector3, b: Vector3, thick: float, aw_on: bool, dur := 0.1, amp := -1.0, flick := 1, long := false) -> MeshInstance3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or a.distance_squared_to(b) < 1e-4:
		return null
	var mi := _mi(null, arc_mat(aw_on), parent)
	mi.top_level = true
	mi.add_to_group(GROUP)
	var am := amp if amp >= 0.0 else clampf(a.distance_to(b) * 0.09, 0.05, 0.7)
	mi.set_meta("long", long)
	mi.set_instance_shader_parameter("wk", clampf(thick / 0.03, 0.4, 8.0))
	mi.set_instance_shader_parameter("fade", 1.25)
	arc_place(mi, a, b, am)
	if dur >= 0.0:
		var tw := mi.create_tween()
		var steps := maxi(flick, 1)
		var wr: WeakRef = weakref(mi)
		var lit := dur * 0.62
		for i in steps:
			# 每一下：亮 → 暗一点（真闪电的回击是一下一下的）
			tw.tween_method(func(x: float) -> void:
				var n: Variant = wr.get_ref()
				if n != null and is_instance_valid(n):
					(n as MeshInstance3D).set_instance_shader_parameter("fade", x), 1.3, 0.7, lit / float(steps))
			if i < steps - 1:
				tw.tween_callback(func() -> void:
					var n: Variant = wr.get_ref()
					if n != null and is_instance_valid(n):
						arc_place(n as MeshInstance3D, a, b, am))
		# 余辉：变细、熄掉
		tw.tween_method(func(x: float) -> void:
			var n: Variant = wr.get_ref()
			if n != null and is_instance_valid(n):
				(n as MeshInstance3D).set_instance_shader_parameter("fade", x * 0.7), 1.0, 0.0, maxf(dur * 0.38, 0.05))
		tw.tween_callback(mi.queue_free)
	return mi


## 一道打出去的闪电（雷影射出的那一道 / 接上雷网的那一下）：特效库在就用它的 bolt（连闪、余辉、烟都有），不在就用自己的 arc 连闪两下
static func bolt(parent: Node, a: Vector3, b: Vector3, thick: float, aw_on: bool, dur := 0.3) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var lib := vfx_lib("bolt", 5) if USE_LIB else null
	if lib != null:
		var r: Variant = lib.call("bolt", parent, a, b, aw_on, {"width": thick, "life": dur, "flashes": 2, "forks": 1, "smoke": false})
		if r is Node3D:
			return r
	var ln := a.distance_to(b)
	return arc(parent, a, b, thick, aw_on, dur * 0.6, clampf(ln * 0.035, 0.15, 0.9), 2, ln > 9.0)


static func arc_mat(aw_on: bool) -> ShaderMaterial:
	return shared_mat("arc", aw_on, {"width": 0.15, "core_w": 0.05, "glow_k": 0.6, "shade": 0.55, "fringe": 0.15, "px_min": 1.25})


## 给一道电弧换个形状并摆到 a → b
static func arc_place(mi: MeshInstance3D, a: Vector3, b: Vector3, amp: float) -> void:
	if mi == null or not is_instance_valid(mi) or not mi.is_inside_tree():
		return
	var d := b - a
	var ln := d.length()
	if ln < 1e-3:
		return
	d /= ln
	var long := bool(mi.get_meta("long", false))
	mi.mesh = bolt_mesh(long, randi() % BOLT_VARS)
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var bs := Basis.looking_at(d, up) * Basis(Vector3(0, 0, 1), randf() * TAU)
	mi.global_transform = Transform3D(bs * Basis.from_scale(Vector3(amp, amp, ln)), a)
	mi.extra_cull_margin = maxf(amp * 2.0, 1.0)
	mi.set_instance_shader_parameter("seed", randf() * 9.0)


## 留在空气里的一截余辉（a → b 的直光带，两头收尖），dur 秒里变细熄掉
static func trail_seg(parent: Node, a: Vector3, b: Vector3, half_w: float, aw_on: bool, dur := 0.3) -> MeshInstance3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or a.distance_squared_to(b) < 1e-4:
		return null
	var m := shared_mat("trail", aw_on, {"width": 1.0, "core_w": 0.16, "glow_k": 0.6, "shade": 0.14, "fringe": 0.25, "flow": 1.2, "noise_k": 0.55, "noise_scale": 0.6, "px_min": 1.2, "pal": "mid"})
	var mi := _mi(line_mesh(0), m, parent)
	mi.top_level = true
	mi.add_to_group(GROUP)
	var d := b - a
	var ln := d.length()
	d /= ln
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(-d, up) * Basis.from_scale(Vector3(1.0, 1.0, ln)), a)
	mi.extra_cull_margin = 1.0
	var w0 := half_w * 3.0
	mi.set_instance_shader_parameter("wk", w0)
	mi.set_instance_shader_parameter("seed", randf() * 9.0)
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Variant = wr.get_ref()
		if n != null and is_instance_valid(n):
			var q := n as MeshInstance3D
			q.set_instance_shader_parameter("fade", (1.0 - t) * (1.0 - t) * 1.1)
			q.set_instance_shader_parameter("wk", w0 * lerpf(1.0, 0.45, t)), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)
	return mi


# ================================================================ 粒子（一律 CPUParticles3D）

static func _spec_ramp(aw_on: bool, spec_n := 0.22) -> Gradient:
	# 大多数是白 / 辉光色，少数带一点光谱色
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var cols := PackedColorArray()
	var offs := PackedFloat32Array()
	var base := [P.core(aw_on), P.core(aw_on), P.glow(aw_on), P.core(aw_on)]
	var nb := base.size()
	var ns := 4
	var total := float(nb) / (1.0 - spec_n)
	var o := 0.0
	for i in nb:
		cols.append(base[i])
		offs.append(o)
		o += 1.0 / total
	for i in ns:
		cols.append(P.spectrum(float(i) / float(ns - 1) * 0.9 + 0.03, 0.55))
		offs.append(o)
		o += (1.0 - float(nb) / total) / float(ns)
	g.colors = cols
	g.offsets = offs
	return g


static func _fade_ramp(hold := 0.5) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, hold, 1.0])
	return g


static func _curve(pts: Array) -> Curve:
	var c := Curve.new()
	for p: Vector2 in pts:
		c.add_point(p)
	return c


static func _oneshot(p: CPUParticles3D, parent: Node, pos: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 0.92
	p.add_to_group(GROUP)
	p.set_meta("lz_part", true)
	parent.add_child(p)
	p.top_level = true
	p.global_position = pos
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(p.lifetime * 1.15 + 0.15)
	tw.tween_callback(p.queue_free)


## 细长的白色火花：拖着线、受重力、往 dir 那一侧溅（几颗带一点光谱色）。spread = 张角（度），size = 粗细 / 长短倍数
static func sparks(parent: Node, pos: Vector3, dir: Vector3, n: int, aw_on: bool, speed := 6.0, spread := 60.0, life := 0.6, size_k := 1.0) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or n <= 0:
		return null
	# 特效库在就用它的火花（lz_vfx.sparks(parent, pos, dir, n, aw, opts)）：全套招式的火花是同一种
	var lib := vfx_lib("sparks", 6) if USE_LIB else null
	if lib != null:
		var r: Variant = lib.call("sparks", parent, pos, dir, n, aw_on, {"spread": spread, "speed": speed * 1.3, "life": life * 1.15})
		if r is Node3D:
			(r as Node3D).add_to_group(GROUP)
			return r
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.lifetime_randomness = 0.55
	p.mesh = _spark_mesh()
	p.material_override = shared_mat("spark", aw_on, {"width": 0.016, "core_w": 0.3, "glow_k": 0.5, "px_min": 1.15})
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.particle_flag_align_y = true
	p.direction = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed * 1.25
	p.gravity = Vector3(0.0, -9.5, 0.0)
	p.damping_min = 0.6
	p.damping_max = 1.8
	p.scale_amount_min = 0.5 * size_k
	p.scale_amount_max = 1.5 * size_k
	p.scale_amount_curve = _curve([Vector2(0.0, 1.0), Vector2(0.6, 0.8), Vector2(1.0, 0.0)])
	p.color_ramp = _fade_ramp(0.55)
	p.color_initial_ramp = _spec_ramp(aw_on)
	_oneshot(p, parent, pos)
	return p


## 火花粒子的网格：沿 +Y 的一小段光带（粒子的 Y 对着速度 → 永远侧对镜头的一根细线）
static func _spark_mesh() -> Mesh:
	return _cached("spark", func() -> Mesh:
		return beam_mesh([[PackedVector3Array([Vector3(0, -0.22, 0), Vector3(0, 0.0, 0), Vector3(0, 0.1, 0)]), PackedFloat32Array([0.0, 0.8, 1.0]), PackedFloat32Array([0.3, 0.9, 1.3])]]))


## 柔和的灰烟：n 团，慢慢胀开、往上飘、散掉。size = 一团的直径；ground = 贴地往四周推开（尘环）而不是往上
static func smoke(parent: Node, pos: Vector3, n: int, aw_on: bool, size_m := 0.8, rise := 0.5, life := 0.8, spread_m := 0.3, ground := false) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or n <= 0:
		return null
	# 特效库在就用它的烟（lz_vfx.smoke(parent, pos, radius, aw, opts)：烘好的烟团贴图，比这里的噪声烟片厚实）
	var lib := vfx_lib("smoke", 5) if USE_LIB else null
	if lib != null:
		var r: Variant = lib.call("smoke", parent, pos, size_m * 0.55 + spread_m * 0.6, aw_on, {"life": life * 1.35, "rise": rise, "ground": ground, "n": n})
		if r is Node3D:
			(r as Node3D).add_to_group(GROUP)
			return r
	var p := _smoke_particles(aw_on, n, size_m, life)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(spread_m, 0.01)
	if ground:
		p.direction = Vector3(1, 0, 0)
		p.spread = 180.0
		p.flatness = 1.0
		p.initial_velocity_min = 1.2 * size_m
		p.initial_velocity_max = 3.2 * size_m
		p.damping_min = 2.5
		p.damping_max = 4.0
		p.gravity = Vector3(0.0, rise * 0.6, 0.0)
	else:
		p.direction = Vector3.UP
		p.spread = 50.0
		p.initial_velocity_min = rise * 0.3
		p.initial_velocity_max = rise * 1.1
		p.gravity = Vector3(0.0, rise * 0.8, 0.0)
		p.damping_min = 0.5
		p.damping_max = 1.2
	_oneshot(p, parent, pos)
	return p


static func _smoke_particles(aw_on: bool, n: int, size_m: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.lifetime_randomness = 0.35
	p.mesh = quad()
	p.material_override = shared_mat("smoke", aw_on, {"shape": 1, "kind": 4, "glow_k": 0.35, "noise_scale": 1.0, "prio": -2, "pal": "smoke"})
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	p.scale_amount_min = size_m * 0.7
	p.scale_amount_max = size_m * 1.25
	p.scale_amount_curve = _curve([Vector2(0.0, 0.35), Vector2(0.25, 0.75), Vector2(1.0, 1.0)])
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 1.0])
	p.color_ramp = g
	return p


## 一直冒烟的发射器（飞行的淡烟线 / 雷桩脚下升起的烟）：返回节点，调用的人挂到自己身上、开关 emitting
static func smoke_emitter(aw_on: bool, n: int, size_m: float, life: float) -> CPUParticles3D:
	var p := _smoke_particles(aw_on, n, size_m, life)
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.45
	p.gravity = Vector3(0.0, 0.35, 0.0)
	p.emitting = false
	p.set_meta("lz_part", true)
	return p


## 一直飘的光屑发射器（细小的光点：悬停的矛往下落、雷影消散往上飘）。box = 发射盒的半尺寸（发射器自己的坐标）
static func motes_emitter(aw_on: bool, n: int, box: Vector3, life := 0.9, size_m := 0.05) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.lifetime_randomness = 0.4
	p.local_coords = false
	p.mesh = quad()
	p.material_override = shared_mat("mote", aw_on, {"shape": 1, "kind": 1, "core_w": 0.3, "glow_k": 0.55, "shade": 0.0})
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.32
	p.gravity = Vector3(0.0, -0.8, 0.0)
	p.damping_min = 0.3
	p.damping_max = 0.8
	p.scale_amount_min = size_m * 0.6
	p.scale_amount_max = size_m * 1.7
	p.scale_amount_curve = _curve([Vector2(0.0, 0.3), Vector2(0.15, 1.0), Vector2(0.7, 0.7), Vector2(1.0, 0.0)])
	p.color_ramp = _fade_ramp(0.6)
	p.color_initial_ramp = _spec_ramp(aw_on, 0.18)
	p.set_meta("lz_part", true)
	return p


# ================================================================ 预热

## 着色器预热：lzn_light 的各种用法各摆一个（光带 / 光片的四种画法 / 烟团 / 灼痕 / 粒子的两种），五个节点文件用到的光都是这一个着色器。
## 兼容渲染器「第一次画到才现编」，一个着色器 1 秒上下 —— 进图 / 吃下传承时把返回的节点摆到镜头前画一帧
static func warm_nodes() -> Array:
	var out: Array = []
	if not _root_ok():
		return out
	for aw_on: bool in [false, true]:
		var mi := _mi(spear_mesh(2.4), light_mat(aw_on, {"width": 0.05, "shade": 0.3, "fringe": 0.2, "flow": 0.5, "noise_k": 0.3}), null)
		mi.scale = Vector3.ONE * 0.2
		out.append(mi)
	# 兼容渲染器：矛的常驻件用的是 lzn_light_m（另一个着色器），光带 + 光片各预热一个
	if matp():
		var wm := _mi(spear_mesh(2.4), light_mat(false, {"width": 0.05, "shade": 0.3, "fringe": 0.2, "flow": 0.5, "noise_k": 0.3}), null)
		own_mat(wm)
		wm.scale = Vector3.ONE * 0.2
		out.append(wm)
		var wq := _mi(quad(), light_mat(false, {"shape": 1, "kind": 3}), null)
		own_mat(wq)
		wq.scale = Vector3.ONE * 0.1
		out.append(wq)
	var names :=[["glow", {"shape": 1, "kind": 1}], ["lens", {"shape": 1, "kind": 2}], ["star", {"shape": 1, "kind": 3}],
		["smoke", {"shape": 1, "kind": 4, "pal": "smoke", "prio": -2}], ["scorch", {"shape": 2, "kind": 6}]]
	for e: Array in names:
		var c := _mi(quad(), shared_mat(str(e[0]), false, e[1]), null)
		c.scale = Vector3.ONE * 0.1
		out.append(c)
	var bi := _mi(bolt_mesh(false, 0), arc_mat(false), null)
	bi.scale = Vector3(0.05, 0.05, 0.3)
	out.append(bi)
	var ri := _mi(ring_mesh(0), lring_mat(false), null)
	ri.scale = Vector3.ONE * 0.1
	out.append(ri)
	# 粒子走的是多实例那一路（另一个变体）：各摆一个不发射的
	var sp := CPUParticles3D.new()
	sp.amount = 2
	sp.lifetime = 0.2
	sp.mesh = _spark_mesh()
	sp.material_override = shared_mat("spark", false, {"width": 0.016, "core_w": 0.3, "glow_k": 0.5, "px_min": 1.15})
	out.append(sp)
	var sm := _smoke_particles(false, 2, 0.1, 0.2)
	out.append(sm)
	line_mesh(0)
	line_mesh(1)
	return out
