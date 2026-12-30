extends Node3D
## 涩谷城市生活（CL-01）· 行人和小动物。每个人各过各的：
##   走路的 —— 散步、结伴、遛狗、晨跑，互相错开身位，等红灯时沿路沿站开；
##   干事情的（Act）—— 几个人围着聊天（轮流说、别人听 / 笑 / 点头，散的时候挥手）、街头跳舞和围观、看橱窗、看海、买东西、坐着聊、躺沙滩巾、打沙排、蹲下看猫；
##   走到附近的人会自己加进去，玩够了走开接着逛。玩家走近会招手；附近开打，近的抱头跑开、远一点的停下来看热闹。
## 只在镜头附近一圈里有人，走远的换到别处出现。路网和活动点在 life.bin（_tasks/city_life/bake_life.py、spots.py），角色是迷你资源库里的原创角色，
## 骨骼动画烘成贴图在显卡上算（cl_folk.gdshader）。只是气氛：打不到、不挡人、不联网、不产生收益。故意不写 class_name。

# 手机和桌面沿用各自原半径，远端使用内外两个阈值避免来回跳变。
const FAR_HIDE := 0.82
const FAR_RETURN := 0.72

# 动作编号 = _tasks/city_life/folk.py 的 MAN
const Trails := preload("res://scripts/city_harbor/trails.gd")

const IDLE := 0
const LOOK := 1
const WALK := 2
const RUN := 3
const SIT := 4
const DANCE1 := 5
const DANCE2 := 6
const DANCE3 := 7
const WAVE := 8
const TALK1 := 9
const TALK2 := 10
const TALK3 := 11
const LAUGH := 12
const CHEER := 13
const STRETCH := 14
const PHONE := 15
const SIT_TALK := 16
const COWER := 17
const SQUAT := 18
const THINK := 19
const KICK := 20
const CLAP := 21
const POINT := 22
const LIE := 23

# 状态
const S_WALK := 0
const S_FREE := 1        # 被外面摆着不动（拍片用）
const S_WAIT := 2        # 等红灯
const S_GO := 3          # 从路网点走去活动点
const S_AT := 4          # 在活动点上
const S_BACK := 5        # 走回路网点
const S_WITH := 6        # 结伴的另一个
const S_PET := 7
const S_GULL := 8

# 活动点种类（同 spots.py）
const CHAT := 0
const BIG := 1
const STAGE := 2
const SHOP := 3
const VIEW := 4
const BUY := 5
const SEAT := 6
const LYING := 7
const VOLLEY := 8
## 每种活动占多少份、一拨几个人（最少, 最多）、待多久（秒）
const MIX := [[30, 2, 3, 25.0, 60.0], [15, 4, 5, 35.0, 80.0], [8, 5, 10, 80.0, 150.0], [14, 1, 2, 10.0, 24.0], [12, 1, 2, 16.0, 45.0], [12, 1, 1, 9.0, 20.0], [26, 1, 2, 30.0, 110.0], [14, 1, 1, 60.0, 160.0], [40, 4, 4, 70.0, 140.0]]
## 待着的时候偶尔做的动作
const IDLERS := {
	CHAT: [LOOK, LAUGH, THINK, CLAP, KICK, LAUGH], BIG: [LOOK, LAUGH, CLAP, KICK, CHEER, LAUGH],
	STAGE: [CLAP, CHEER, CLAP, DANCE3, POINT], SHOP: [THINK, POINT, LOOK, THINK, PHONE], VIEW: [STRETCH, LOOK, POINT, PHONE, CHEER],
	BUY: [THINK, POINT, SQUAT, CHEER], SEAT: [SIT_TALK], LYING: [], VOLLEY: []}
# 气泡（同 say.py 的顺序）
const SAY := {"talk": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15], "bye": [10], "hi": [16, 17], "flee": [18, 19], "what": [20, 21, 35], "view": [22, 23], "shop": [24, 25], "buy": [26, 27],
	"dance": [28, 28, 29], "lie": [30, 31], "cat": [32, 34], "ball": [33]}
## 手机档只带这几个
const MB_WHO := ["boy", "girl", "peter", "lola", "avery", "street", "holiday", "surfer", "panda", "cat", "gull"]

class Kind:
	var nm := ""
	# 每人每帧都要查动作表，赋值时拆成三条定型数组，省得反复从 Variant 里转
	var clips: Array = []:
		set(v):
			clips = v
			c0.clear()
			cn.clear()
			fps.clear()
			for e: Array in v:
				c0.append(int(e[0]))
				cn.append(int(e[1]))
				fps.append(float(e[2]))
	var c0 := PackedInt32Array()       # 起始帧
	var cn := PackedInt32Array()       # 帧数
	var fps := PackedFloat64Array()
	var h := 1.5
	var where := ""
	var pet := false
	var mm: Array[MultiMesh] = []
	var mi: Array[MultiMeshInstance3D] = []
	var n := PackedInt32Array([0, 0, 0])
	var was := PackedInt32Array([-1, -1, -1])  # 上一帧画了几个，没变就不写
	var boxed := PackedInt32Array([0, 0, 0])   # 用的第几版包围盒
	var live := 0

class Folk:
	var k: Kind
	var st := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var a := -1                    # 从哪个点
	var b := -1                    # 到哪个点
	var narrow := false
	var side_room := 1.15
	var previous := Vector3.ZERO
	var behind := Vector3.ZERO
	var trail := Vector3.ZERO
	var step_out := Vector3.INF
	var single_file := 0
	var ek := 0                    # 这段是不是过街
	var u := 0.0
	var len := 1.0
	var spd := 1.1
	var v := 0.0                   # 这一帧实际走多快（动作按它放）
	var off := 0.0                 # 平时靠哪边走
	var dodge := 0.0               # 临时让人让开多少
	var slow := 1.0
	var jog := false
	var clip := 0                  # 一直放的动作
	var one := -1                  # 插一段动作，放完回到 clip
	var one_t := 0.0
	var f := 0.0
	var cur := -1                  # 正在放哪段（换段时做过渡）
	var from := 0.0                # 过渡前停在哪一帧
	var mix := 0.0
	var t := 0.0
	var hold := 0.0                # 站住几秒
	var look := 0.0                # 还要朝 look_at 看几秒
	var look_at := Vector3.ZERO
	var run := 0.0                 # 还要跑几秒
	var bad := Vector3.ZERO        # 躲着哪里跑
	var wary := 0.0                # 刚受过惊，这段时间不再反应
	var hi := 0.0                  # 隔多久才会再跟玩家打招呼
	var generation := 0           # 角色池复用时，同一引用已是别处另一个人
	var leader_generation := -1
	var boss: Folk = null          # 跟着谁（狗、结伴的）
	var act: Act = null
	var slot := 0
	var spot := Vector3.ZERO       # 这一拨里站哪，_place 算好存着
	var spot_n := -1               # 按几个人算的，人数变了才重算
	var bright := 1.0
	var see := 0.0                 # 变成网点几成（cl_see.gd）
	var live := false
	# PF-156：只记录远端绘制的滞回状态。不要据此停止寻路、活动、过街或对话计时。
	var far_hidden := false
	var has_company := false  # 两人和遛狗队形不能只剩跟随者
	# PF-182 手机档隔帧：主角身边的人每帧都算，记住自己在实例表的第几格，歇的那帧原地改
	var close := false
	var lod := 0
	var put := -1
	var put_foot := -1
	# 手机：画面外的人三帧算一次，欠的时间记着，轮到时一次补上
	var owe := 0.0                 # 走路欠的
	var lag := 0.0                 # 动作欠的
	var go := Vector3.ZERO         # 上一次走的快慢和方向，歇的那帧顺着滑
	var rate := 0.0                # 动作一秒走几格

## 一拨人在一个点上做的事
class Act:
	var s := 0                     # 哪个活动点
	var kind := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var who: Array[Folk] = []
	var cap := 2
	var pivot := false
	var spread := 1.0
	var crew := 0                  # 舞台上几个人
	var t := 30.0
	var bye := 0.0
	var turn := 0.0
	var lead := 0
	var clip := 5
	var f := 0.0
	var cat := false
	var ball := 0.0                # 沙排：球飞了几成
	var side := 0

var life: Node3D
var level: Node3D
var _up: Object = null               # CU-01 新场地（cu_sites.gd）：行人在岛上的脚下高
var _deck := {}                       # 栈道 / 桥头平台的台面高（半米格），见 trails.gd decks
var _up_next := 0                    # 下次找新场地的时间（毫秒）：没开 / 还没建好时别每次都问
const See := preload("res://scripts/city_life/cl_see.gd")
var _see: See
var _see_at := Vector3.ZERO            # 主角胸口、多近才可能挡镜头（平方）：每帧从 _see 抄一次
var _see_r2 := -1.0
var _lean := false                     # 隔帧算（PF-182 手机档，PF-185 电脑「流畅」档）
var _lite := false                     # 手机 / 网页触屏：画面外的人少算几次
var _deck_box := Rect2()               # 栈道那片的范围，外面的不用查台面
var _edge := 5.0                       # 画面外多留几米再裁：电脑上有长影子，留得多
var _owed := 0.0                       # 歇掉的那几帧欠的时间
var _high := false                     # 镜头离人都有 80 米以上：四帧算一次
var _close: Array[Folk] = []
var _mid: Array[Folk] = []             # 手机帧长时：画面里、不在跟前的，歇的那帧只滑一小步，不算路
var _roomy := false                    # 上一回画的时候四周多留了一圈
var _box := AABB()                     # 所有角色共用的包围盒，镜头挪 8 米才换一版
var _box_at := Vector3(1.0e6, 0.0, 0.0)
var _box_rev := 0
# 使用模块固有半径作为上限，切档不更改生成和回收半径。
var _far_budget := false
var radius := 130.0
var near_r := 34.0
var crossing := PackedVector3Array()   # 正在过马路的人在哪（车要让）
var folk: Array[Folk] = []
var acts: Array[Act] = []
var _k: Array[Kind] = []
var _pool := {}                        # 地段 → [Kind…]
var _p := PackedVector2Array()
var _z := PackedByteArray()
var _s := PackedInt32Array()
var _to := PackedInt32Array()
var _ek := PackedByteArray()
var _groups := PackedByteArray()   # 活动点的横向空间和进出路径
var _space := PackedByteArray()    # 每条边可横移的厘米数
var _seats := PackedByteArray()    # 路口节点到候灯区的索引
var _stand := PackedByteArray()    # 每个街角六个靠人行道的偏移
var _sp := PackedFloat32Array()        # 活动点 [x, 坐面, z, 朝向, 种类, 地段, 路网点]
var _used := {}                        # 活动点 → Act
var _near := {}                        # 路网点 → 旁边的活动点
var _grid := {}
var _sgrid := {}                       # 种类 × 10^8 + 格子 → 活动点
var _cells := {}                       # 3 米一格 → 这格第一个人（下标）；同一格的下一个在 _cell_next，−1 = 没了，folk.size() = 玩家
var _cell_next := PackedInt32Array()
var _busy := {}                        # 路网点 → 有几个人正往那走 / 等在那
var _rng := RandomNumberGenerator.new()
var _seeded := false
const Sight := preload("res://scripts/city_harbor/sight.gd")
var _sight: Sight
var _last := Vector3(1.0e6, 0.0, 0.0)
var _tick := 0
var _hi_cd := 0.0
var _says: Array = []                  # [人, 第几格, 还剩几秒, 总几秒]
var _say_mm: MultiMesh
var _say_mi: MultiMeshInstance3D
var _say_max := 10
var _feet_view: MultiMeshInstance3D
var _feet: MultiMesh
var _feet_count := 0
var _feet_rev := -1
var _balls: Array[MeshInstance3D] = []
var _ball_on := false
var _act_owed := 0.0                   # 活动的钟欠的时间


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	_see = l.get("see")
	name = "Folk"
	set_process(false)
	_rng.seed = 21
	var mobile: bool = l.get("mobile")
	_sight = _see._sight
	_edge = 5.0 if mobile else 14.0
	_lean = _see.lean
	_lite = _lean and mobile
	radius = 55.0 if mobile else 100.0
	near_r = 14.0 if mobile else 36.0
	_p = _blk("nav.p").to_vector2_array()
	_z = _blk("nav.zone")
	_s = _blk("nav.start").to_int32_array()
	_to = _blk("nav.to").to_int32_array()
	_ek = _blk("nav.kind")
	_sp = _blk("spots").to_float32_array()
	if l.get("_extra_roads") != null:
		_deck = Trails.decks(get_tree().root.get_node_or_null("Content"))
		_deck_box = _bound(_deck)
		Trails.apply(get_tree().root.get_node_or_null("Content"), _p, _s, _to, _ek, _z, _sp, _space, _seats, _stand, _groups)
	for i in _p.size():
		if _s[i + 1] > _s[i]:
			_put(_grid, Vector2i(int(floorf(_p[i].x / 32.0)), int(floorf(_p[i].y / 32.0))), i)
	for i in _sp.size() / 7:
		if i<_groups.size() and _groups[i]==4:
			continue
		_put(_sgrid, Vector3i(int(floorf(_sp[i * 7] / 32.0)), int(_sp[i * 7 + 4]), int(floorf(_sp[i * 7 + 2] / 32.0))), i)
		_put(_near, int(_sp[i * 7 + 6]), i)
	await l.call("step")
	var skin: Texture2D = l.call("mip", "textures/cl_folk.webp")
	var n := 28 if mobile else 150
	var head: Dictionary = (l.get("head") as Dictionary)["folk"]
	for nm: String in head:
		if mobile and not MB_WHO.has(nm):
			continue
		var h: Dictionary = head[nm]
		var k := Kind.new()
		k.nm = nm
		k.clips = h["clips"]
		k.h = float(h["h"])
		k.where = str(h["where"])
		k.pet = k.where.contains("a")
		var im := Image.create_from_data(int(h["bones"]) * 3, int(h["frames"]), false, Image.FORMAT_RGBAH, _blk("f.%s.bones" % nm))
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/city_life/cl_folk.gdshader")
		m.set_shader_parameter("bones", ImageTexture.create_from_image(im))
		m.set_shader_parameter("skin_t", skin)
		m.set_shader_parameter("srgb_in", not bool(l.get("compat")))
		m.set_shader_parameter("alb", 0.92 if bool(l.get("compat")) else 1.0)
		for q in 2:
			var a: Array = []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = _blk("f.%s.pos%d" % [nm, q]).to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = _blk("f.%s.nrm%d" % [nm, q]).to_vector3_array()
			a[Mesh.ARRAY_TEX_UV] = _blk("f.%s.uv%d" % [nm, q]).to_vector2_array()
			a[Mesh.ARRAY_TEX_UV2] = _blk("f.%s.b%d" % [nm, q]).to_vector2_array()
			a[Mesh.ARRAY_INDEX] = _blk("f.%s.idx%d" % [nm, q]).to_int32_array()
			var me := ArrayMesh.new()
			me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = me
			mm.instance_count = 24 if nm != "gull" else 12
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s%d" % [nm, q]
			mi.multimesh = mm
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q == 0 and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			# 节点自己有盒子，不投影的不用引擎每次改动再逐个算一遍
			if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mm.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
			k.mm.append(mm)
			k.mi.append(mi)
		_see_kind(k, m)
		_k.append(k)
		await l.call("step")
	for z: String in ["c", "t", "b", "m"]:
		_pool[z] = _k.filter(func(k: Kind) -> bool: return k.where.contains(z) and not k.pet)
	_pool["a"] = _k.filter(func(k: Kind) -> bool: return k.pet and k.nm != "gull")
	_pool["cat"] = _k.filter(func(k: Kind) -> bool: return k.nm == "cat" or k.nm == "black")
	_setup_says(mobile)
	_feet_view = preload("res://scripts/city_harbor/contact.gd").batch(self, n, mobile, true)
	if _feet_view != null:
		_feet = _feet_view.multimesh
	for i in n:
		folk.append(Folk.new())
	if _sight:
		_see.join_sight()
	set_process(true)


## 看穿版：挡住镜头、和主角叠在一起的那几个画到这里
func _see_kind(k: Kind, m: ShaderMaterial) -> void:
	var m2 := m.duplicate() as ShaderMaterial
	m2.shader = preload("res://shaders/city_life/cl_folk_see.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = k.mm[0].mesh
	mm.instance_count = 5
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = "%s_see" % k.nm
	mi.multimesh = mm
	mi.material_override = m2
	mi.cast_shadow = k.mi[0].cast_shadow
	add_child(mi)
	k.mm.append(mm)
	k.mi.append(mi)


func _setup_says(mobile: bool) -> void:
	_say_max = 4 if mobile else 10
	var t: Texture2D = life.call("tex", "textures/cl_say.webp")
	if t == null:
		_say_max = 0
		return
	var q := QuadMesh.new()
	q.size = Vector2(1.9, 0.534)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/city_life/cl_say.gdshader")
	m.set_shader_parameter("atlas", t)
	m.set_shader_parameter("srgb_in", not bool(life.get("compat")))
	_say_mm = MultiMesh.new()
	_say_mm.transform_format = MultiMesh.TRANSFORM_3D
	_say_mm.use_custom_data = true
	_say_mm.mesh = q
	_say_mm.instance_count = _say_max
	_say_mm.visible_instance_count = 0
	_say_mi = MultiMeshInstance3D.new()
	_say_mi.name = "Says"
	_say_mi.multimesh = _say_mm
	_say_mi.material_override = m
	_say_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_say_mi)


func _blk(nm: String) -> PackedByteArray:
	return life.call("block", nm)


static func _put(g: Dictionary, c: Variant, i: int) -> void:
	if not g.has(c):
		g[c] = PackedInt32Array()
	var a: PackedInt32Array = g[c]
	a.append(i)
	g[c] = a


## 台面格子占的那一块（半米格）
static func _bound(deck: Dictionary) -> Rect2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for c: Vector2i in deck:
		lo = lo.min(Vector2(c))
		hi = hi.max(Vector2(c) + Vector2.ONE)
	return Rect2(lo * 0.5, (hi - lo) * 0.5).grow(0.5) if not deck.is_empty() else Rect2()


func _y(x: float, z: float) -> float:
	var h := float(level.ground(x, z))
	if _up == null and (x > 960.0 or z > 960.0 or z < -960.0) and Time.get_ticks_msec() >= _up_next:      # 新场地在生活之后才建：用到时再找（最多每秒一次）
		_up_next = Time.get_ticks_msec() + 1000
		var cu: Variant = level.get("up")
		if cu != null:
			_up = (cu as Object).get("sites")
	if _up != null:
		h = float(_up.walk_y(x, z, h))      # CU-01 海湾新城：岛面是实心盒铺的，地形查不到
	if _deck_box.has_point(Vector2(x, z)):
		h = maxf(h, float(_deck.get(Vector2i(int(floorf(x * 2.0)), int(floorf(z * 2.0))), h)))
	return h + 0.03


static func _fwd(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func _pick(a: Array) -> int:
	return int(a[_rng.randi() % a.size()])


# ---------- 动作和气泡 ----------

## 插一段动作；sec = 0 就放一遍
func _play(w: Folk, c: int, sec := 0.0) -> void:
	if w.k.pet:
		return
	var cl: Array = w.k.clips[c]
	w.one = c
	w.one_t = sec if sec > 0.0 else float(cl[1]) / float(cl[2])


func _say(w: Folk, what: String, sec := 2.4) -> void:
	if _says.size() >= _say_max or w.k.pet or w.pos.distance_squared_to(_last) > 26.0 * 26.0:
		return
	for s: Array in _says:
		if s[0] == w or (s[0] as Folk).pos.distance_squared_to(w.pos) < 1.4:
			return
	_says.append([w, _pick(SAY[what]), sec, sec])


func _draw_says(dt: float) -> void:
	if _say_mm == null or (_says.is_empty() and not _say_mi.visible):
		return
	var n := 0
	for i in range(_says.size() - 1, -1, -1):
		var s: Array = _says[i]
		var w: Folk = s[0]
		s[2] = float(s[2]) - dt
		if float(s[2]) <= 0.0 or not w.live:
			_says.remove_at(i)
			continue
		# 远端行人不提交时也不留下悬空气泡，剩余秒数仍正常推进。
		if w.far_hidden:
			continue
		var age := float(s[3]) - float(s[2])
		var h := w.k.h + 0.34
		if w.clip == SIT:
			h = w.k.h * 0.82 + 0.34
		elif w.clip == LIE or w.clip == SQUAT:
			h = 1.1
		_say_mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, w.pos + Vector3(0, h, 0)))
		_say_mm.set_instance_custom_data(n, Color(float(s[1]), minf(1.0, age * 7.0) * (1.0 + 0.12 * maxf(0.0, 1.0 - absf(age - 0.18) * 8.0)), clampf(float(s[2]) * 4.0, 0.0, 1.0), 0.0))
		n += 1
	_say_mm.visible_instance_count = n
	_say_mi.visible = n > 0
	if n == 0:
		return
	_say_mi.custom_aabb = AABB(_last - Vector3(40, 40, 40), Vector3(80, 80, 80))


# ---------- 出现 ----------

func _alone(x: float, z: float, r: float) -> bool:
	for w in folk:
		if w.live and absf(w.pos.x - x) < r and absf(w.pos.z - z) < r:
			return false
	return true


func _node_near(p: Vector3, r0: float, r1: float) -> int:
	var any := -1
	for q in 8:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(r0 * r0, r1 * r1))
		var ls: Variant = _grid.get(Vector2i(int(floorf((p.x + cos(a) * r) / 32.0)), int(floorf((p.z + sin(a) * r) / 32.0))))
		if ls == null:
			continue
		var i := (ls as PackedInt32Array)[_rng.randi() % (ls as PackedInt32Array).size()]
		if _p[i].distance_to(Vector2(p.x, p.z)) < r0 * 0.7:
			continue
		if _alone(_p[i].x, _p[i].y, 5.0):
			return i
		any = i
	return any if r0 <= 0.0 else -1


## 挑一个附近出现得最少的角色，别满街同一张脸
func _cast(pool: Array, not_in: Array[Folk] = []) -> Kind:
	var best: Kind = null
	var bs := 1.0e9
	for q in 4:
		var k: Kind = pool[_rng.randi() % pool.size()]
		var s := float(k.live) + _rng.randf()
		for o in not_in:
			if o.k == k:
				s += 50.0
		if s < bs:
			bs = s
			best = k
	best.live += 1
	return best


func _born(w: Folk, k: Kind, nd: int) -> void:
	w.generation += 1
	# 复用格不能继承上一位行人的隐藏状态。
	w.far_hidden = false
	w.has_company = false
	w.close = false
	w.put = -1
	w.owe = 0.0
	w.lag = 0.0
	w.go = Vector3.ZERO
	w.k = k
	w.a = nd
	w.b = -1
	w.act = null
	w.boss = null
	w.run = 0.0
	w.hold = 0.0
	w.look = 0.0
	w.wary = 0.0
	w.hi = _rng.randf_range(0.0, 8.0)
	w.one = -1
	w.cur = -1
	w.mix = 0.0
	w.dodge = 0.0
	w.slow = 1.0
	w.jog = false
	w.ek = 0
	w.bright = _rng.randf_range(0.95, 1.03)
	w.f = _rng.randf() * 8.0
	w.off = _rng.randf_range(-0.55, 0.55)
	w.spd = _rng.randf_range(0.86, 1.22) * k.h / 1.5
	w.yaw = _rng.randf() * TAU
	w.pos = Vector3(_p[nd].x, _y(_p[nd].x, _p[nd].y), _p[nd].y)
	w.narrow = false
	w.side_room = 1.15
	w.slot = 0
	w.previous = w.pos
	w.behind = w.pos
	w.trail = w.pos
	w.step_out = Vector3.INF
	w.single_file = 0
	w.live = true


func _zone(z: int) -> String:
	return ["c", "t", "b"][z]


func _night() -> bool:
	return float(life.get("night")) > 0.6


## 空着的人凑一拨，在附近找个活动点开张；凑不出来返回 false
func _open_act(free: Array[Folk], cp: Vector3, r0: float) -> bool:
	var c0 := Vector2i(int(floorf(cp.x / 32.0)), int(floorf(cp.z / 32.0)))
	var rr := int(ceilf(radius / 32.0))
	var dark := _night()
	var total := 0.0
	var cand := {}
	for kd in MIX.size():
		if int(MIX[kd][1]) > maxi(free.size(), 1) or (kd == LYING and dark):
			continue
		if kd == STAGE or kd == VOLLEY:
			var on := 0
			for a in acts:
				on += 1 if a.kind == kd else 0
			if on >= (2 if kd == STAGE and radius > 60.0 else 1):
				continue
		var ls := PackedInt32Array()
		for x in range(-rr, rr + 1):
			for z in range(-rr, rr + 1):
				var v: Variant = _sgrid.get(Vector3i(c0.x + x, kd, c0.y + z))
				if v != null:
					ls.append_array(v as PackedInt32Array)
		if not ls.is_empty():
			cand[kd] = ls
			total += float(MIX[kd][0])
	if cand.is_empty():
		return false
	var pick := _rng.randf() * total
	var kind := -1
	for kd: int in cand:
		pick -= float(MIX[kd][0])
		kind = kd
		if pick <= 0.0:
			break
	var ls2: PackedInt32Array = cand[kind]
	for q in 14:
		var s := ls2[_rng.randi() % ls2.size()]
		var x := _sp[s * 7]
		var z := _sp[s * 7 + 2]
		var d := Vector2(x - cp.x, z - cp.z).length()
		if _used.has(s) or d < r0 or d > radius or not _alone(x, z, 3.2 if kind != STAGE else 5.5):
			continue
		var zone := int(_sp[s * 7 + 5])
		var pool: Array = _pool["b" if kind == LYING or kind == VOLLEY else _zone(zone)]
		if pool.is_empty():
			return false
		var a := _act(s)
		var n := mini(_rng.randi_range(int(MIX[kind][1]), a.cap), free.size())
		if kind == STAGE:
			a.crew = clampi(int(float(n) * 0.5), 2, 5)
		a.cat = kind == CHAT and _rng.randf() < 0.14 and not (_pool["cat"] as Array).is_empty()
		for i in n:
			var w: Folk = free.pop_back()
			_born(w, _cast(_pool["cat"] if a.cat and i == 0 else pool, a.who), int(_sp[s * 7 + 6]))
			_join(a, w, true)
		return true
	return false


func _act(s: int) -> Act:
	var a := Act.new()
	a.s = s
	a.kind = int(_sp[s * 7 + 4])
	a.yaw = _sp[s * 7 + 3]
	a.pos = Vector3(_sp[s * 7], _y(_sp[s * 7], _sp[s * 7 + 2]), _sp[s * 7 + 2])
	var m: Array = MIX[a.kind]
	a.cap = int(m[2])
	if s<_groups.size():
		var rule := int(_groups[s])
		a.pivot = rule==1 or rule>4
		if rule==2:
			a.cap = 1
		elif rule>4:
			a.spread = rule*.01
	a.t = _rng.randf_range(float(m[3]), float(m[4]))
	a.turn = _rng.randf_range(0.2, 2.0)
	a.clip = DANCE1 + _rng.randi() % 3
	_used[s] = a
	acts.append(a)
	return a


func _join(a: Act, w: Folk, there := false) -> void:
	w.act = a
	w.spot_n = -1
	w.slot = 0
	var taken := {}
	for o in a.who:
		taken[o.slot] = true
	while taken.has(w.slot):
		w.slot += 1
	a.who.append(w)
	w.ek = 0
	w.st = S_AT if there else S_GO
	w.step_out = a.pos if a.pivot and not there else Vector3.INF
	if there:
		w.pos = _place(a, w)
		w.yaw = _face(a, w)
		_settle(a, w)


func _settle(a: Act, w: Folk) -> void:
	w.st = S_AT
	w.t = _rng.randf_range(0.5, 5.0)
	w.clip = IDLE
	match a.kind:
		SEAT:
			w.clip = SIT
		LYING:
			w.clip = LIE
		STAGE:
			if w.slot < a.crew:
				w.clip = a.clip
		CHAT:
			if a.cat and w.slot > 0 and not w.k.pet:
				w.clip = SQUAT if w.slot == 1 or _rng.randf() < 0.5 else IDLE
				_say(w, "cat")


## 站着聊天的每帧都要问一遍自己该站哪，只有圈子里人数变了才会变。只用水平位置，脚下高度另查
func _spot(a: Act, w: Folk) -> Vector3:
	var n := a.who.size()
	if w.spot_n != n:
		w.spot_n = n
		w.spot = _place(a, w)
	return w.spot


## 第 slot 个人站哪
func _place(a: Act, w: Folk) -> Vector3:
	var f := _fwd(a.yaw)
	var r := Vector3(f.z, 0, -f.x)
	var i := w.slot
	var p := a.pos
	match a.kind:
		CHAT, BIG:
			if a.cat:
				if i > 0:
					var an := a.yaw + float(i) * 2.0
					p += Vector3(sin(an), 0, cos(an)) * (0.8 + 0.1 * float(i))
			else:
				var n := maxi(2 if a.kind == CHAT else 4, maxi(a.who.size(), i + 1))
				var an2 := a.yaw + TAU * float(i) / float(n) + sin(float(a.s * 7 + i * 5)) * 0.22
				p += Vector3(sin(an2), 0, cos(an2)) * (0.36 + 0.17 * float(n) + 0.08 * sin(float(a.s + i * 3)))
		STAGE:
			if i < a.crew:
				p += r * float([0.0, -1.35, 1.35, -2.5, 2.5][i]) + f * float([0.7, 0.0, 0.0, -0.9, -0.9][i])
			else:
				var j := i - a.crew
				var an3 := a.yaw + (0.0 if j == 0 else (1.0 if j % 2 == 1 else -1.0) * float((j + 1) / 2) * 0.42) + sin(float(a.s + j * 5)) * 0.1
				p += Vector3(sin(an3), 0, cos(an3)) * (4.3 + 0.5 * sin(float(a.s * 3 + j * 7)))
		VOLLEY:
			p += f * (2.4 + 1.6 * float(i / 2 % 2)) * (1.0 if i % 2 == 0 else -1.0) + r * (1.5 if i < 2 else -1.5)
		SEAT:
			if i > 0:
				p = _bench_mate(a)
			p.y = _sp[a.s * 7 + 1] - w.k.h * 0.115
			return p
		LYING:
			p += f * 0.36
			p.y = _y(p.x, p.z) + 0.24
			return p
		_:
			if i > 0:
				p += r * 0.95 * (1.0 if a.s % 2 == 0 else -1.0)
	if a.spread < 1.0:
		p = a.pos.lerp(p,a.spread)
	p.y = _y(p.x, p.z)
	return p


## 同一张长椅 / 同一桌的另一个位子
func _bench_mate(a: Act) -> Vector3:
	var m := _mate_seat(a.s)
	return Vector3(_sp[m * 7], 0, _sp[m * 7 + 2]) if m >= 0 else a.pos + _fwd(a.yaw + PI * 0.5) * 0.9


func _mate_seat(s: int) -> int:
	for m: int in [s - 1, s + 1]:
		if m >= 0 and m < _sp.size() / 7 and int(_sp[m * 7 + 4]) == SEAT and Vector2(_sp[m * 7] - _sp[s * 7], _sp[m * 7 + 2] - _sp[s * 7 + 2]).length_squared() < 2.6:
			return m
	return -1


func _face(a: Act, w: Folk) -> float:
	match a.kind:
		CHAT, BIG:
			if a.cat and w.slot == 0:
				return a.yaw
			var c := a.pos
			if a.lead < a.who.size() and a.who[a.lead] != w and not a.cat:
				c = c.lerp(a.who[a.lead].pos, 0.55)
			return atan2(c.x - w.pos.x, c.z - w.pos.z)
		STAGE:
			return a.yaw if w.slot < a.crew else atan2(a.pos.x - w.pos.x, a.pos.z - w.pos.z)
		VOLLEY:
			return a.yaw + (PI if w.slot % 2 == 0 else 0.0)
		SEAT:
			if w.slot > 0:
				var m := _mate_seat(a.s)
				if m >= 0:
					return _sp[m * 7 + 3]
			return a.yaw
	return a.yaw


## 离开：散了 / 被吓跑 / 走远
func _leave(w: Folk) -> void:
	var a := w.act
	w.act = null
	if a == null:
		return
	a.who.erase(w)
	w.a = int(_sp[a.s * 7 + 6])
	if a.pivot and (w.st==S_AT or not w.step_out.is_finite()):
		w.step_out = a.pos
	else:
		w.step_out = Vector3.INF
	if a.kind==SEAT and w.st==S_AT:
		# 咖啡桌两座相对，先沿着座椅侧面起身。长椅并排，沿面朝方向起身。
		var mate := _mate_seat(a.s)
		var axis := _fwd(_face(a,w))
		var dest := Vector3(_p[w.a].x,w.pos.y,_p[w.a].y)
		if mate>=0 and _fwd(_sp[mate*7+3]).dot(_fwd(a.yaw))<-.61:
			axis = Vector3(axis.z,0,-axis.x)
			if axis.dot(dest-w.pos)<0.:
				axis = -axis
		w.step_out = w.pos+axis*.686
		w.pos += axis*.206
	w.b = -1
	w.st = S_BACK
	w.clip = WALK
	w.one = -1
	if a.kind == SEAT or a.kind == LYING:
		w.pos.y = _y(w.pos.x, w.pos.z)
	if a.kind == STAGE and w.slot < a.crew:
		a.t = minf(a.t, 2.0)      # 有人走了，舞就散了
	if a.who.is_empty():
		_used.erase(a.s)
		acts.erase(a)


func _drop(w: Folk) -> void:
	if w.act != null:
		_leave(w)
	if w.live and w.k != null:
		w.k.live -= 1
	w.live = false


func _spawn_walker(free: Array[Folk], cp: Vector3, r0: float) -> bool:
	var w: Folk = free[-1]
	# 海鸥：只有海边有，绕着圈飞
	if cp.z > 1030.0 or cp.x > 1030.0:
		for k in _k:
			if k.nm == "gull" and k.live < (4 if radius < 60.0 else 9) and _rng.randf() < 0.4:
				free.pop_back()
				_born(w, k, 0)
				k.live += 1
				w.st = S_GULL
				w.bad = Vector3(cp.x + _rng.randf_range(-50, 50), cp.y + _rng.randf_range(7, 18), cp.z + _rng.randf_range(-20, 60))
				w.off = _rng.randf_range(9.0, 22.0)
				w.u = _rng.randf() * TAU
				w.spd = _rng.randf_range(4.5, 7.0)
				return true
	var nd := _node_near(cp, r0, radius)
	if nd < 0:
		return false
	var zone := _z[nd]
	var pool: Array = _pool[_zone(zone)]
	var r := _rng.randf()
	if r < 0.05 and zone < 2:
		pool = _pool["m"]
	if pool.is_empty():
		return false
	free.pop_back()
	_born(w, _cast(pool), nd)
	w.st = S_WALK
	w.clip = WALK
	_next(w)
	if not w.live:
		return true
	if r > 0.97 or (zone == 1 and r > 0.93):
		w.jog = true
	elif r > 0.60 and not free.is_empty():
		# 结伴的，或者牵着狗
		var o: Folk = free.pop_back()
		var dog: Array = (_pool["a"] as Array).filter(func(k: Kind) -> bool: return k.nm == "dog")
		var pet := r > 0.86 and not dog.is_empty()
		_born(o, _cast(dog if pet else pool, [w] as Array[Folk]), nd)
		o.st = S_PET if pet else S_WITH
		# 结伴领队保留整次出场，避免跟随者留在画面里而领队消失。
		w.has_company = true
		o.boss = w
		o.leader_generation = w.generation
		o.off = 0.82 if w.off < 0.0 else -0.82
		w.off *= 0.5
		w.spd *= 0.92
		o.pos = w.pos if w.narrow else w.pos + Vector3(0.6, 0, 0.6)
	return true


# ---------- 走 ----------

func _next(w: Folk) -> void:
	var h := Vector2(sin(w.yaw), cos(w.yaw))
	var best := -1
	var bs := -1.0e9
	for e in range(_s[w.a], _s[w.a + 1]):
		var to := _to[e]
		var d := _p[to] - _p[w.a]
		var s := d.normalized().dot(h) + _rng.randf() * 0.9 - 0.45 * float(_busy.get(to, 0))
		if to == w.b:
			s -= 2.0
		if (_ek[e] & 127) > 0:
			s += 0.2 if w.run <= 0.0 else -5.0
			if w.k.pet or w.jog:
				s -= 9.0
		if w.run > 0.0:
			s += (_p[to] - Vector2(w.bad.x, w.bad.z)).normalized().dot(d.normalized()) * 4.0
		if s > bs:
			bs = s
			best = e
	if best < 0:
		_drop(w)
		return
	w.b = _to[best]
	w.narrow = (_ek[best] & Trails.NARROW) != 0
	w.side_room = _space[best]*.01 if best<_space.size() else (Trails.CLEARANCE if w.narrow else 1.15)
	w.ek = _ek[best] & 127
	w.u = 0.0
	w.len = maxf(_p[w.a].distance_to(_p[w.b]), 0.5)
	w.st = S_WALK
	_busy[w.b] = int(_busy.get(w.b, 0)) + 1


## 过街走多快：正好走得完就行，不用跑
func _cross_v(w: Folk) -> float:
	return clampf(w.len / 10.5, maxf(w.spd, 1.35), 2.5)


## 走到一个路网点：看看旁边有没有想加入 / 想做的事
func _drift_in(w: Folk) -> bool:
	var ls: Variant = _near.get(w.a)
	if ls == null or w.jog or w.k.pet or w.run > 0.0 or w.wary > 0.0:
		return false
	var s := (ls as PackedInt32Array)[_rng.randi() % (ls as PackedInt32Array).size()]
	for s2: int in (ls as PackedInt32Array):      # 有橱窗、长椅、售货机这种，多半先去那
		if _sp[s2 * 7 + 4] >= SHOP and not _used.has(s2) and _rng.randf() < 0.5:
			s = s2
	var kd := int(_sp[s * 7 + 4])
	var a: Act = _used.get(s)
	if a != null:
		if a.bye > 0.0 or a.t < 8.0 or a.who.size() >= a.cap or kd == VOLLEY or kd == LYING or kd == SEAT or _rng.randf() > (0.5 if kd == STAGE else 0.3):
			return false
		_join(a, w)
		if kd == CHAT or kd == BIG:
			_say(w, "hi", 1.8)
		return true
	var n := 0
	for o in acts:
		n += o.who.size()
	if kd == STAGE or kd == VOLLEY or kd == BIG or (kd == LYING and not w.k.where.contains("b")) or _rng.randf() > (0.16 if kd == CHAT else 0.6) or n > int(float(folk.size()) * 0.68):
		return false
	_join(_act(s), w)
	return true


## 直着走到 to，到了返回 true
func _toward(w: Folk, to: Vector3, v: float, dt: float) -> bool:
	var d := Vector2(to.x - w.pos.x, to.z - w.pos.z)
	var m := d.length()
	if m < 0.08:
		return true
	var s := minf(m, v * dt)
	w.v = v
	w.pos.x += d.x / m * s
	w.pos.z += d.y / m * s
	w.pos.y = _y(w.pos.x, w.pos.z)
	w.yaw = lerp_angle(w.yaw, atan2(d.x, d.y), minf(1.0, dt * 8.0))
	return m - s < 0.08


func _step(w: Folk, dt: float) -> void:
	w.v = 0.0
	w.hi -= dt
	w.wary -= dt
	if w.look > 0.0:
		w.look -= dt
		w.yaw = lerp_angle(w.yaw, atan2(w.look_at.x - w.pos.x, w.look_at.z - w.pos.z), minf(1.0, dt * 6.0))
	if w.hold > 0.0:
		w.hold -= dt
		if w.st != S_AT:
			w.clip = IDLE
		return
	if w.run > 0.0:
		w.run -= dt
		if w.run <= 0.0:
			w.wary = 9.0
			if _rng.randf() < 0.6:      # 跑开以后回头看一眼，喘口气
				w.hold = _rng.randf_range(2.0, 4.0)
				w.look = w.hold
				w.look_at = w.bad
				_play(w, [COWER, LOOK, STRETCH][_rng.randi() % 3], w.hold)
				return
	match w.st:
		S_GULL:
			w.u += w.spd / w.off * dt
			w.pos = w.bad + Vector3(cos(w.u) * w.off, sin(w.u * 0.7) * 1.6, sin(w.u) * w.off)
			w.yaw = -w.u
			w.clip = 0 if fmod(w.u * 2.0 + w.off, 5.0) < 3.2 else 1
		S_GO:
			w.clip = WALK
			if w.step_out.is_finite():
				if _toward(w,w.step_out,w.spd,dt):
					w.step_out = Vector3.INF
				return
			if _toward(w, _spot(w.act, w), w.spd, dt):
				_settle(w.act, w)
		S_AT:
			_at_spot(w, dt)
		S_BACK:
			w.clip = RUN if w.run > 0.0 else WALK
			if w.step_out.is_finite():
				if _toward(w,w.step_out,w.spd,dt):
					w.step_out = Vector3.INF
				return
			if _toward(w, Vector3(_p[w.a].x, 0, _p[w.a].y), 3.5 if w.run > 0.0 else w.spd, dt):
				w.off = _rng.randf_range(-0.55, 0.55)
				_next(w)
		S_PET, S_WITH:
			_follow(w, dt)
		S_WALK, S_WAIT:
			_walk(w, dt)


func _at_spot(w: Folk, dt: float) -> void:
	var a := w.act
	if a.bye > 0.0:
		w.clip = IDLE
		return
	if a.kind == CHAT or a.kind == BIG:
		# 有人加进来 / 走了，圈子跟着松一松
		var to := _spot(a, w)
		var d := Vector2(to.x - w.pos.x, to.z - w.pos.z)
		if d.length_squared() > 0.01:
			var s := minf(1.0, dt * 1.6)
			w.pos.x += d.x * s
			w.pos.z += d.y * s
	if w.look <= 0.0:
		w.yaw = lerp_angle(w.yaw, _face(a, w), minf(1.0, dt * 4.0))
	if a.kind == STAGE and w.slot < a.crew:
		w.clip = a.clip
		return
	w.t -= dt
	if w.t > 0.0 or w.one >= 0:
		return
	w.t = _rng.randf_range(3.0, 9.0)
	var ls: Array = IDLERS[a.kind]
	match a.kind:
		CHAT, BIG:
			if a.cat or a.who.size() < 2:
				if a.cat and w.slot > 0:
					_say(w, "cat")
				elif not a.cat:
					_play(w, [PHONE, LOOK, PHONE, KICK][_rng.randi() % 4], 4.0)      # 一个人：看手机等人
				return
		SEAT:
			if a.who.size() > 1:
				if a.lead % a.who.size() == a.who.find(w):
					a.lead += 1
					_play(w, SIT_TALK)
					_say(w, "talk")
			elif _rng.randf() < 0.3:
				_play(w, SIT_TALK)
			return
		LYING:
			if _rng.randf() < 0.4:
				_say(w, "lie", 3.0)
			return
		VIEW:
			if _rng.randf() < 0.4:
				_say(w, "view")
		SHOP:
			if _rng.randf() < 0.35:
				_say(w, "shop")
		BUY:
			if _rng.randf() < 0.45:
				_say(w, "buy")
		STAGE:
			w.t *= 0.6
	if not ls.is_empty():
		_play(w, _pick(ls))


## 结伴的 / 狗：跟在旁边；前面那个停下来，他也停下来陪着
func _follow(w: Folk, dt: float) -> void:
	var o := w.boss
	if o!=null and o.generation!=w.leader_generation:
		o = null
	if w.st==S_PET and (o==null or not o.live):
		_drop(w)
		return
	if o == null or not o.live or o.act != null or o.st == S_GO:
		if w.st == S_PET and o != null and o.live:
			pass
		else:
			# 同行结束后在刚刚走过的那条边上接着走，避免直穿整条街回出生点。
			w.boss = null
			w.st = S_WALK if w.b>=0 else S_BACK
			if w.st==S_WALK:
				var delta := Vector2(w.pos.x,w.pos.z)-_p[w.a]
				var heading := (_p[w.b]-_p[w.a]).normalized()
				w.u = clampf(delta.dot(heading),0.,w.len)
			w.clip = WALK
			return
	if o.b>=0 and (o.st==S_WALK or o.st==S_WAIT):
		w.a = o.a
		w.b = o.b
		w.ek = o.ek
		w.len = o.len
		w.side_room = o.side_room
		w.narrow = o.narrow
	var pet := w.st == S_PET
	var f := _fwd(o.yaw)
	var r := Vector3(f.z, 0, -f.x)
	var bk := o.pos + r * w.off * (1.1 if pet else 1.0) + f * (0.7 if pet else 0.0)
	# 窄段依次走过转角，避免同行者平移进灯杆和配电柜。只跟随的那个人记录采样。
	if w.previous.distance_squared_to(o.pos)>.079:
		w.trail = w.behind
		w.behind = w.previous
		w.previous = o.pos
		w.single_file = maxi(0,w.single_file-1)
	if o.narrow or o.act!=null:
		w.single_file = 4
	if o.st==S_WAIT and not _seats.is_empty():
		var pos := _waiting(o.a,w.slot,_p[o.a])
		bk = Vector3(pos.x,o.pos.y,pos.y)
	elif w.single_file>0:
		bk = w.trail
	var d := Vector2(bk.x - w.pos.x, bk.z - w.pos.z)
	var m := d.length()
	if m > 9.0 and pet:
		_drop(w)
		return
	var go := m > (0.25 if o.v < 0.1 else 0.05)
	var v := minf(o.v + m * 1.4, 4.2)
	w.run = o.run
	if go and v > 0.1:
		var s := minf(m, v * dt)
		w.pos.x += d.x / m * s
		w.pos.z += d.y / m * s
		w.pos.y = _y(w.pos.x, w.pos.z)
		w.v = maxf(o.v, s / dt)
		w.yaw = lerp_angle(w.yaw, atan2(d.x, d.y) if m > 0.6 else o.yaw, minf(1.0, dt * 6.0))
		w.clip = 1 if pet else (RUN if w.v > 2.7 else WALK)
	else:
		w.clip = 0 if pet else IDLE
		if not pet and o.v < 0.1:
			w.yaw = lerp_angle(w.yaw, atan2(o.pos.x - w.pos.x, o.pos.z - w.pos.z), minf(1.0, dt * 3.0))
	if pet:
		return
	w.t -= dt
	if w.t <= 0.0 and w.run <= 0.0:
		w.t = _rng.randf_range(6.0, 14.0)
		_say(w if _rng.randf() < 0.5 else o, "talk")


func _waiting(node: int, place: int, fallback: Vector2) -> Vector2:
	if node<0 or node*2+2>_seats.size():
		return fallback
	var entry := _seats.decode_u16(node*2)-1
	var i := (entry*Trails.WAIT_COUNT+posmod(place,Trails.WAIT_COUNT))*2
	if i<0 or i+2>_stand.size():
		return fallback
	return _p[node]+Vector2(_stand.decode_s8(i),_stand.decode_s8(i+1))*.125


func _walk(w: Folk, dt: float) -> void:
	var cars: Variant = life.get("cars") if w.ek > 0 or w.st == S_WAIT else null      # 只有过街的要看灯
	var sp := w.spd
	if w.ek > 0:
		sp = _cross_v(w)
		if w.u <= 0.0 and w.run <= 0.0 and w.st == S_WALK and cars != null and float(cars.walk_left(w.ek)) < w.len / sp * 0.85:
			w.st = S_WAIT
			w.t = _rng.randf_range(1.0, 5.0)
			# 有人已经先走时，空着的可能是前排的位置。同行者也单独占一个位。
			var taken := 0
			var mate: Folk = null
			for o in folk:
				if not o.live or o==w:
					continue
				if o.st==S_WAIT and o.a==w.a:
					taken |= 1<<o.slot
				elif (o.st==S_WITH or o.st==S_PET) and o.boss!=null and o.leader_generation==o.boss.generation:
					if o.boss==w:
						mate = o
					elif o.boss.st==S_WAIT and o.boss.a==w.a:
						taken |= 1<<o.slot
			w.slot = 0
			while w.slot<62 and (taken & (1<<w.slot))!=0:
				w.slot += 1
			if mate!=null:
				mate.slot = w.slot+1
				while mate.slot<63 and (taken & (1<<mate.slot))!=0:
					mate.slot += 1
	if w.st == S_WAIT:
		var d2 := (_p[w.b] - _p[w.a]) / w.len
		var side := (1.0 if w.slot % 2 == 1 else -1.0) * float((w.slot + 1) / 2) * 0.95
		if w.narrow:
			side = clampf(side, -Trails.CLEARANCE, Trails.CLEARANCE)
		var queue := (0.75 if w.slot % 2 == 1 else 0.0)
		if w.narrow:
			queue = minf(3.3, .83 * float(w.slot))
		var to := _p[w.a] + Vector2(d2.y, -d2.x) * side - d2 * queue
		to = _waiting(w.a,w.slot,to)
		var there := _toward(w, Vector3(to.x, 0, to.y), w.spd, dt)
		w.clip = IDLE if there else WALK
		if there:
			w.v = 0.0
			w.off = clampf(side, -1.1, 1.1)
			if w.look <= 0.0:
				w.yaw = lerp_angle(w.yaw, atan2(d2.x, d2.y), minf(1.0, dt * 4.0))
			w.t -= dt
			if w.t <= 0.0:
				w.t = _rng.randf_range(5.0, 11.0)
				_play(w, [LOOK, PHONE, KICK, THINK][_rng.randi() % 4])
		if cars == null or float(cars.walk_left(w.ek)) > w.len / sp * 0.85 + float(w.slot % 4) * 0.25:
			w.st = S_WALK
			w.one = -1
		return
	w.clip = WALK
	if w.run > 0.0:
		sp = 3.5
		w.clip = RUN
	elif w.jog:
		sp = 2.7
		w.clip = RUN
	sp *= w.slow
	w.u += sp * dt
	w.v = sp
	if w.u >= w.len:
		w.u = 0.0
		var was := w.a
		w.a = w.b
		w.b = was
		w.ek = 0
		if _drift_in(w):
			return
		if w.run <= 0.0 and not w.jog and _rng.randf() < 0.05:      # 站一下：看手机 / 张望 / 伸懒腰
			w.hold = _rng.randf_range(3.0, 7.0)
			_play(w, [PHONE, LOOK, STRETCH, PHONE, THINK][_rng.randi() % 5], w.hold)
		_next(w)
		if not w.live:
			return
	var pa := _p[w.a]
	var d3 := (_p[w.b] - pa) / w.len
	var limit := w.side_room
	var lat := clampf(w.off + w.dodge, -limit, limit)
	var at := pa + d3 * w.u + Vector2(d3.y, -d3.x) * lat
	var g := minf(1.0, dt * (6.2 if limit<.44 else 3.2))
	var old := w.pos
	var nx := lerpf(old.x, at.x, g)
	var nz := lerpf(old.z, at.y, g)
	var mv := Vector2(nx - old.x, nz - old.z)
	if mv.length_squared() > 1.0e-6 and w.look <= 0.0:
		w.yaw = lerp_angle(w.yaw, atan2(mv.x, mv.y), minf(1.0, dt * 6.0))
	w.pos = Vector3(nx, _y(nx, nz), nz)


const CELL_ROW := 8192


static func _cell(p: Vector3) -> int:
	return (int(floorf(p.x / 3.0)) + 4096) * CELL_ROW + int(floorf(p.z / 3.0)) + 4096


## 前面有人就侧身让一点；同方向贴得太近就放慢
func _avoid(i: int, pp: Vector3) -> void:
	var w := folk[i]
	if w.st != S_WALK:
		w.dodge = 0.0
		w.slow = 1.0
		return
	var f := _fwd(w.yaw)
	var push := 0.0
	var slow := 1.0
	var me := w.pos
	var c := _cell(me)
	var crowd := folk.size()
	for x in range(c - CELL_ROW, c + CELL_ROW + 1, CELL_ROW):
		for z in range(x - 1, x + 2):
			var at: int = _cells.get(z, -1)
			while at >= 0:
				var o: Folk = folk[at] if at < crowd else null
				at = _cell_next[at]
				if o == w or (o != null and (o.boss == w or w.boss == o)):
					continue
				var q := (o.pos if o != null else pp) - me
				var along := q.x * f.x + q.z * f.z
				var side := q.x * f.z - q.z * f.x
				if along < -0.3 or along > 2.6 or absf(side) > 1.0:
					continue
				var s := 1.0 if side < 0.0 or (side < 0.05 and i % 2 == 0) else -1.0
				push += s * (1.05 - absf(side)) * (1.0 - clampf(along / 3.2, 0.0, 0.8))
				if along > 0.0 and along < 1.0 and absf(side) < 0.45 and o != null and o.st == S_WALK and f.dot(_fwd(o.yaw)) > 0.3:
					slow = 0.55
	w.dodge = clampf(lerpf(w.dodge, push * 1.3, 0.35), -1.3, 1.3)
	w.slow = lerpf(w.slow, slow, 0.4)


# ---------- 一拨人 ----------

func _run_act(a: Act, dt: float) -> void:
	a.t -= dt
	if a.bye > 0.0:
		a.bye -= dt
		if a.bye <= 0.0:
			# 散场时走得最近的人先回步道。同一场演出的十个人不能同时挤进一个路口。
			# 轮到各人时才结束活动，受惊与离场回收仍立即生效。
			if a.who.size() > 1 and (a.kind == STAGE or a.kind == BIG or a.kind == VOLLEY):
				var exit_point := _p[int(_sp[a.s * 7 + 6])]
				var leaving: Folk = a.who.back()
				var soonest := INF
				for o: Folk in a.who:
					var delta := Vector2(o.pos.x, o.pos.z) - exit_point
					var eta := delta.length() / maxf(.25, o.spd)
					if eta < soonest:
						soonest = eta
						leaving = o
				_leave(leaving)
				a.bye = 1.52 if a.kind == STAGE else 1.21
				return
			for w: Folk in a.who.duplicate():
				_leave(w)
		return
	if a.t <= 0.0:
		a.bye = 0.1 if a.kind == SEAT or a.kind == LYING or a.who.size() < 2 else 2.0
		if a.bye > 1.0:
			for i in a.who.size():
				if a.who[i].st == S_AT:
					_play(a.who[i], WAVE if a.kind != STAGE or a.who[i].slot >= a.crew else CHEER, 2.0)
			_say(a.who[0], "bye", 2.0)
		return
	match a.kind:
		CHAT, BIG:
			a.turn -= dt
			if a.turn > 0.0 or a.cat or a.who.size() < 2:
				return
			a.turn = _rng.randf_range(2.4, 5.0)
			a.lead = (a.lead + 1 + _rng.randi() % (a.who.size() - 1)) % a.who.size()
			var w := a.who[a.lead]
			if w.st != S_AT:
				return
			_play(w, [TALK1, TALK2, TALK3, POINT, TALK1][_rng.randi() % 5], a.turn - 0.3)
			_say(w, "talk", minf(a.turn - 0.2, 2.6))
			if _rng.randf() < 0.22:      # 讲了个笑话
				for o in a.who:
					if o != w and o.st == S_AT and _rng.randf() < 0.7:
						_play(o, LAUGH)
		STAGE:
			a.f += dt
			a.turn -= dt
			var c: Array = a.who[0].k.clips[a.clip] if not a.who.is_empty() else [0, 1, 1.0]
			if a.f > maxf(8.0, float(c[1]) / float(c[2]) * 2.0):
				a.f = 0.0
				a.clip = DANCE1 + (a.clip - DANCE1 + 1 + _rng.randi() % 2) % 3
			if a.turn <= 0.0 and not a.who.is_empty():
				a.turn = _rng.randf_range(2.0, 4.5)
				_say(a.who[_rng.randi() % a.who.size()], "dance")
		VOLLEY:
			_rally(a, dt)


## 沙排：球在四个人之间来回，接球的人跳一下
func _rally(a: Act, dt: float) -> void:
	if a.who.size() < 4:
		a.t = minf(a.t, 1.0)
		return
	a.ball += dt / 1.25
	if a.ball >= 1.0:
		a.ball = 0.0
		a.lead = a.side
		a.side = (a.side + (1 if a.side % 2 == 0 else -1) + (2 if _rng.randf() < 0.5 else 0)) % 4
		_play(a.who[a.lead], CHEER, 0.8)
		if _rng.randf() < 0.12:
			_say(a.who[a.lead], "ball")


func _draw_balls() -> void:
	var n := 0
	for a in acts:
		if a.kind != VOLLEY or a.who.size() < 4 or a.bye > 0.0:
			continue
		if n >= _balls.size():
			var sm := SphereMesh.new()
			sm.radius = 0.16
			sm.height = 0.32
			sm.radial_segments = 12
			sm.rings = 6
			var mt := StandardMaterial3D.new()
			mt.albedo_color = Color(1.0, 0.86, 0.36)
			mt.roughness = 1.0
			mt.metallic_specular = 0.0
			sm.material = mt
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			add_child(mi)
			_balls.append(mi)
		var p := a.who[a.lead % 4].pos
		var q := a.who[a.side % 4].pos
		_balls[n].global_position = p.lerp(q, a.ball) + Vector3(0, 1.75 + 2.6 * 4.0 * a.ball * (1.0 - a.ball), 0)
		_balls[n].visible = true
		n += 1
	_ball_on = n > 0
	for i in range(n, _balls.size()):
		_balls[i].visible = false


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _k.is_empty():
		return
	_see_at = _see.chest
	_see_r2 = _see.gate2
	if _lean and _see.may_rest(c3, dt, 0, 3 if _high else 1, _roomy) and _seeded:
		_rest(dt)
		return
	_whole(c3, dt)


## 真算的那帧。和歇的分成两个函数，歇的那帧短
func _whole(c3: Camera3D, dt: float) -> void:
	# 主角身边的人歇的那帧也走了，只补这一帧；其余的把欠的一起补上
	var own := dt
	var half := _owed > 0.0
	dt = minf(dt + _owed, 0.1)
	_owed = 0.0
	_tick += 1
	var cp := c3.global_position
	if _sight:
		_sight = _see.sight(c3)
	var fw := -c3.global_basis.z
	if cp.distance_squared_to(_last) > 60.0 * 60.0:
		reseed()      # 传送了：马上重新铺
	_last = cp
	var pl: Node3D = level.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	# 隔帧时 _tick 只在真算的那帧加一，几帧一次的事按减半的间隔排，实际快慢不变
	_recount(pp, 3 if half else 6)
	if not _seeded or _tick % (2 if half else 3) == 0:
		_populate(cp)
	for i in range(acts.size() - 1, -1, -1):
		if i < acts.size():
			_run_act(acts[i], own + _act_owed)
	_act_owed = 0.0
	_greet(pp, dt)
	crossing.clear()
	_feet_count = 0
	for k in _k:
		k.n.fill(0)
	var turn := 2 if half else 4
	# 帧率越低，歇一帧跳得越明显，每帧都算的那一圈就放大些
	var brisk := _see.brisk(own)
	var ring := (14.0 * 14.0 if brisk and not _see.wide else 28.0 * 28.0) if _lean else -1.0
	# 手机帧长时不放大那一圈（越慢越贵），外面看得清的改成歇的那帧滑一步
	var slide := _lite and not brisk
	if slide:
		ring = 16.0 * 16.0
	_mid.clear()
	_roomy = _lite and _see.loose
	var edge := 14.0 if _roomy else _edge
	var low := 1.0e6
	var side: Array[Plane] = _sight.planes if _lite else ([] as Array[Plane])
	var cut := side.size() == 6
	var side_l := side[2] if cut else Plane()
	var side_t := side[3] if cut else Plane()
	var side_r := side[4] if cut else Plane()
	var side_b := side[5] if cut else Plane()
	_close.clear()
	for i in folk.size():
		var w := folk[i]
		if not w.live:
			continue
		if _lite:
			# 画面外（多留 _edge 米）的看不见，三帧算一次，时间照实补。镜头猛转时视锥是空的，全都照算
			var here := w.pos
			var out := cut and (side_l.distance_to(here) > edge or side_r.distance_to(here) > edge or side_b.distance_to(here) > edge or side_t.distance_to(here) > edge)
			var wait := own if w.close else dt
			w.owe += wait
			w.lag += wait
			w.close = false
			w.put = -1
			low = minf(low, absf(here.y - cp.y))
			if out and (i + _tick) % 3 != 0:
				if w.ek > 0 and w.st == S_WALK:
					crossing.append(here)
				continue
			_pass(w, i, cp, fw, pp, ring, turn, out, slide)
			continue
		if (i + _tick) % turn == 0:
			if w.st == S_WALK:
				_avoid(i, pp)
			else:
				w.dodge = 0.0
				w.slow = 1.0
		var at := w.pos
		var q := at - cp
		var d2 := q.x * q.x + q.z * q.z
		var ahead := q.dot(fw)
		var due := own if _lean and w.close else dt
		var seen := d2 < 55.0 * 55.0 and (ahead > -2.0 or d2 < 400.0)
		if seen:
			_step(w, due)
		elif (i + _tick) % 3 == 0:
			_step(w, dt * 3.0)         # 远的、镜头背后的：三帧算一次
		if not w.live:
			continue
		if w.ek > 0 and w.st == S_WALK:
			crossing.append(w.pos)
		_draw(w, due, d2, ahead)
		if _lean:
			# 没画出来的（画面外）歇的那帧不用单独走，下次一起补
			w.close = seen and w.put >= 0 and at.distance_squared_to(pp) < ring
			if w.close:
				_close.append(w)
			low = minf(low, absf(q.y))
	_seeded = true
	_high = low > 80.0 and low < 1.0e6 and _see.brisk(own)
	if int(_see.get("warm")) > 0 and _k[0].n[2] == 0:      # 进图头几帧先画一个缩没了的，网页上着色器在这时候编译
		_k[0].mm[2].set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), cp + fw * 5.0))
		_k[0].mm[2].set_instance_custom_data(0, Color(0, 0, 0, 41))
		_k[0].n[2] = 1
	# 镜头一直在盒子中间，盒子只管「永远画」。放大 8 米、挪 8 米才换，省得几十个节点每帧在引擎里重挂一次
	if cp.distance_squared_to(_box_at) > 64.0:
		_box_at = cp
		_box_rev += 1
		_box = AABB(cp - Vector3(radius + 30, 80, radius + 30), Vector3(radius * 2 + 60, 160, radius * 2 + 60)).grow(8.0)
	for k in _k:
		for q in 3:
			var n := k.n[q]
			if n != k.was[q]:
				k.was[q] = n
				k.mm[q].visible_instance_count = n
				k.mi[q].visible = n > 0
			if n > 0 and k.boxed[q] != _box_rev:
				k.boxed[q] = _box_rev
				k.mi[q].custom_aabb = _box
	if _feet != null:
		if _feet.visible_instance_count != _feet_count:
			_feet.visible_instance_count = _feet_count
		_feet_view.visible = _feet_count > 0
		if _feet_count > 0 and _feet_rev != _box_rev:
			_feet_rev = _box_rev
			_feet_view.custom_aabb = _box
	_draw_says(own)
	_draw_balls()


## 手机上轮到算的那个人：走一步、画出来。out = 在画面外
func _pass(w: Folk, i: int, cp: Vector3, fw: Vector3, pp: Vector3, ring: float, turn: int, out: bool, slide := false) -> void:
	var at := w.pos
	var q := at - cp
	var d2 := q.x * q.x + q.z * q.z
	var ahead := q.dot(fw)
	var shown := not out and (ahead >= -2.0 or d2 <= 400.0)
	var go := (shown and d2 < 55.0 * 55.0) or (i + _tick) % 3 == 0 or w.owe > 0.25
	if (go if not shown else (i + _tick) % turn == 0):
		if w.st == S_WALK:
			_avoid(i, pp)
		else:
			w.dodge = 0.0
			w.slow = 1.0
	if go:
		var due := w.owe
		w.owe = 0.0
		_step(w, due)
		if not w.live:
			return
		w.go = (w.pos - at) / maxf(due, 0.001)
	if w.ek > 0 and w.st == S_WALK:
		crossing.append(w.pos)
	if not shown and not go:
		return
	var late := w.lag
	w.lag = 0.0
	_draw(w, late, d2, ahead, false, (1 if _roomy else 0) if shown else 2)
	if w.put >= 0:
		if d2 < 55.0 * 55.0 and at.distance_squared_to(pp) < ring:
			w.close = true
			_close.append(w)
		elif slide and w.lod != 2:
			_mid.append(w)
			if w.owe > 0.0:
				_slide(w, 0.0)      # 远处这回没轮到走的，也先滑到位


## 手机档歇的那帧：别人停在上一帧的样子，只有主角身边的照走，改的是自己那一格，实例表不重排
func _rest(dt: float) -> void:
	_owed += dt
	if _lite and _close.is_empty() and not _ball_on:
		_act_owed += dt      # 近处没人、没在打沙排：活动的钟下一帧一起走
	else:
		for i in range(acts.size() - 1, -1, -1):
			if i < acts.size():
				_run_act(acts[i], dt)
	for w in _mid:
		if w.live and w.put >= 0:
			_slide(w, _owed)
	for w in _close:
		if w.live:
			_step(w, dt)
		if w.live:
			_draw(w, dt, 0.0, 0.0, true)
		elif w.put >= 0:
			_blank(w)
	_draw_says(dt)
	_draw_balls()


## 歇的那帧：照上一次的快慢往前滑一步、动作接着放，只写实例表，不改他自己的账，下一帧照常从原处补算
func _slide(w: Folk, late: float) -> void:
	var k := w.k
	var mm := k.mm[w.lod]
	if w.st == S_GULL or w.go.length_squared() < 20.0:      # 换位置的那一下不算走路；海鸥本来就飞这么快
		mm.set_instance_transform(w.put, Transform3D(Basis(Vector3.UP, w.yaw), w.pos + w.go * (w.owe + late)))
	if w.mix > 0.0:
		return
	var c := w.cur
	var cn := k.cn[c]
	var f := w.f + w.rate * late
	var fi := int(f)
	var fr := f - float(fi)
	if (c == CHEER or c == DANCE3 or c == LAUGH) and fi % cn == cn - 1:
		fr = 0.0
	mm.set_instance_custom_data(w.put, Color(float(k.c0[c] + fi % cn), float(k.c0[c] + (fi + 1) % cn), fr, w.bright))


## 这一帧刚散掉的人：表先不重排，把他那格缩没
func _blank(w: Folk) -> void:
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), w.pos)
	w.k.mm[w.lod].set_instance_transform(w.put, none)
	if w.put_foot >= 0:
		_feet.set_instance_transform(w.put_foot, none)
	w.put = -1


func set_far_budget(on: bool) -> void:
	_far_budget = on
	if not on:
		for w in folk:
			w.far_hidden = false


# 仅裁最远一圈闲逛者。过街、活动（含沙排）、同行、受惊和挡住主角时保留原画法。
# 走出半径的 82% 才收，回到 72% 就放回，避免在边界反复出现。
func _hide_far(w: Folk, d2: float) -> bool:
	if not _far_budget or w.st != S_WALK or w.has_company or w.act != null or w.ek > 0 or w.run > 0.0 or w.see > 0.03:
		w.far_hidden = false
	else:
		var limit := radius * (FAR_RETURN if w.far_hidden else FAR_HIDE)
		w.far_hidden = d2 > limit * limit
	return w.far_hidden


## again = 手机档歇的那帧原地改：不重新挑网格、不占新格子。view = 在不在画面里：0 还没查，1 在，2 不在
func _draw(w: Folk, dt: float, d2: float, ahead: float, again := false, view := 0) -> void:
	var k := w.k
	var c := w.clip
	if w.one >= 0:
		w.one_t -= dt
		if w.one_t <= 0.0 or w.run > 0.0 and w.hold <= 0.0:
			w.one = -1
		else:
			c = w.one
	c = mini(c, k.cn.size() - 1)
	var cn := k.cn[c]
	var fps := k.fps[c]
	if c != w.cur:
		if w.cur >= 0:
			w.from = float(k.c0[w.cur] + int(w.f) % k.cn[w.cur])
			w.mix = 0.18
			w.f = 0.0
		w.cur = c
	var rate := 1.0
	if not k.pet:
		if c == WALK:
			rate = maxf(0.5, w.v) / (0.52 * k.h) * 0.6
		elif c == RUN:
			rate = maxf(1.5, w.v) / (0.85 * k.h) * 0.4
	w.rate = fps * rate
	var act := w.act
	if act != null and act.kind == STAGE and w.slot < act.crew and w.st == S_AT and w.one < 0:
		w.f = act.f * fps      # 一起跳：同一拍
		w.rate = fps
	else:
		w.f += dt * fps * rate
	if w.mix > 0.0:
		w.mix = maxf(0.0, w.mix - dt)
	var p := w.pos
	if not again:
		if _lean:
			w.put = -1
		if view == 2 or d2 > 400.0 and ahead < -2.0:
			return                       # 在镜头背后
		if _sight:
			# 只筛低档的出图，活动和过街让行仍采样全部行人。高空按真实视距选网格。
			if view == 0 and not _sight.covers(p, _edge):
				return
			d2=p.distance_squared_to(_last)
	elif w.put < 0:
		return
	# 离主角太远的不可能挡镜头，原来就是一层看穿都没有的，直接跳过
	var sx := p.x - _see_at.x
	var sz := p.z - _see_at.z
	var see := w.see
	if see > 0.0 or sx * sx + sz * sz <= _see_r2:
		see = See.ease(see, _see.man(p, k.h), dt)
		w.see = see
	var lod := 0
	var n := 0
	if again:
		lod = w.lod
		n = w.put
		d2 = p.distance_squared_to(_last)
		if lod == 2:
			_see.note()
	else:
		lod = 0 if d2 < near_r * near_r else 1
		if see > 0.03 and k.n[2] < k.mm[2].instance_count:
			lod = 2
			_see.note()
		# 动画与看穿判定已经完成，预算只省去远端实例的提交，不改生命期和交通过街列表。
		if _far_budget and _hide_far(w, d2):
			return
		n = k.n[lod]
		if n >= k.mm[lod].instance_count:
			return
		k.n[lod] = n + 1
		if _lean:
			w.lod = lod
			w.put = n
			w.put_foot = -1
	var fi := int(w.f)
	var f0 := float(k.c0[c] + fi % cn)
	var f1 := float(k.c0[c] + (fi + 1) % cn)
	var fr := w.f - float(fi)
	if w.mix > 0.0:
		f1 = f0
		f0 = w.from
		fr = 1.0 - w.mix / 0.18
	elif (c == CHEER or c == DANCE3 or c == LAUGH) and fi % cn == cn - 1:
		fr = 0.0                       # 首尾接不上的动作别插值
	var facing := Basis(Vector3.UP, w.yaw)
	var mm := k.mm[lod]
	mm.set_instance_transform(n, Transform3D(facing, p))
	# 沿用行人刚查过的地高和朝向。不描飞行、坐椅、躺椅、镜头看穿的人。
	if _feet != null and lod != 2 and d2 < 34.0 * 34.0 and w.st != S_GULL and (not again or w.put_foot >= 0):
		if w.st != S_AT or act == null or (act.kind != SEAT and act.kind != LYING):
			var wide := clampf(k.h * .97, .59, 1.60)
			var scale := Vector3(wide, 1.0, wide * (1.31 if k.pet else .78))
			var spot := w.put_foot if again else _feet_count
			if not again:
				_feet_count += 1
				if _lean:
					w.put_foot = spot
			_feet.set_instance_transform(spot, Transform3D(facing.scaled_local(scale), p + Vector3.UP*.006))
	mm.set_instance_custom_data(n, Color(f0, f1, fr, w.bright + (2.0 * floorf(see * 20.0 + 0.5) if lod == 2 else 0.0)))


## 每 6 帧重记一次：谁在哪一格、哪个路口人多
func _recount(pp: Vector3, every := 6) -> void:
	if _tick % every != 0:
		return
	_cells.clear()
	_busy.clear()
	# 同一格的人串成一条链，不给每格建数组。倒着串，取出来还是下标从小到大、玩家排最后
	var crowd := folk.size()
	_cell_next.resize(crowd + 1)
	_cell_next[crowd] = -1
	_cells[_cell(pp)] = crowd
	for i in range(crowd - 1, -1, -1):
		var w := folk[i]
		if not w.live or w.st == S_GULL:
			continue
		var c := _cell(w.pos)
		_cell_next[i] = _cells.get(c, -1)
		_cells[c] = i
		if w.st == S_WALK or w.st == S_WAIT:
			var node := w.a if w.st == S_WAIT else w.b
			_busy[node] = int(_busy.get(node, 0)) + 1
		elif w.boss!=null and w.boss.live and w.boss.st==S_WAIT and w.leader_generation==w.boss.generation:
			_busy[w.boss.a] = int(_busy.get(w.boss.a,0))+1


## 走远了的收回来，换到别处出现：一半多一点的人在干事情，其余在走路
func _populate(cp: Vector3) -> void:
	var free: Array[Folk] = []
	var lim := (radius + 14.0) * (radius + 14.0)
	var busy := 0
	for w in folk:
		if w.live:
			var q := w.pos - cp
			if q.x * q.x + q.z * q.z > lim:
				_drop(w)
		if not w.live:
			free.append(w)
		elif w.act != null:
			busy += 1
	if free.is_empty():
		return
	var r0 := radius * 0.7 if _seeded else 4.0
	var want := int(float(folk.size()) * 0.56)
	for q in (2 if _seeded else 400):
		if free.is_empty():
			return
		var was := free.size()
		if busy < want and (not _seeded or free.size() >= 3 or _rng.randf() < 0.2):
			if _open_act(free, cp, r0):
				busy += was - free.size()
				continue
		if _seeded and busy < want and free.size() < 8 and _rng.randf() < 0.9:
			return      # 攒够几个人再开一拨
		if not _spawn_walker(free, cp, r0) and _seeded:
			return


## 玩家走近：偶尔有人转过来招手
func _greet(pp: Vector3, dt: float) -> void:
	_hi_cd -= dt
	if _hi_cd > 0.0 or _tick % 5 != 0:
		return
	for w in folk:
		if not w.live or w.hi > 0.0 or w.run > 0.0 or w.wary > 0.0 or w.k.pet or w.jog or w.ek > 0 or w.pos.distance_squared_to(pp) > 3.6 * 3.6:
			continue
		if w.act != null and (w.act.kind == LYING or w.act.kind == SEAT or w.act.kind == VOLLEY or (w.act.kind == STAGE and w.slot < w.act.crew) or w.st != S_AT):
			continue
		w.hi = _rng.randf_range(25.0, 50.0)
		if _rng.randf() < 0.45:
			continue
		_hi_cd = 3.5
		w.look = 2.2
		w.look_at = pp
		if w.st != S_AT:
			w.hold = 2.0
		_play(w, WAVE, 2.0)
		_say(w, "hi", 2.0)
		return


# 活动名单和行人互持会在整图销毁后留住同伴及整套网格。只在终销毁或重置时断环，
# 临时退树再挂回仍要保留正在进行的活动、过街和跟随关系。
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_groups()


func _release_groups() -> void:
	for a in acts:
		a.who.clear()
	for w in folk:
		w.act = null
		w.boss = null
		w.has_company = false


func reseed() -> void:
	_seeded = false
	_release_groups()
	for w in folk:
		w.live = false
	for k in _k:
		k.live = 0
	acts.clear()
	_used.clear()
	_busy.clear()
	_says.clear()
	_close.clear()
	_mid.clear()


## 附近开打：挨得近的抱头跑开，远一点的停下来看热闹，再远的不管
func on_blast(p: Vector3, r: float) -> void:
	for w in folk:
		if not w.live or w.st == S_GULL or w.st == S_PET or w.st == S_WITH or w.run > 0.0:
			continue
		var d := w.pos.distance_to(p)
		if d > r + 24.0 or (w.wary > 0.0 and d > r + 3.0):
			continue
		w.bad = p
		w.look_at = p
		if d > r + 8.0:
			if w.act != null and (w.act.kind == LYING or w.act.kind == SEAT):
				continue
			w.wary = _rng.randf_range(8.0, 14.0)
			if w.ek > 0:
				continue
			w.look = _rng.randf_range(2.0, 4.5)
			if w.act == null:
				w.hold = w.look
			_play(w, [POINT, LOOK, POINT, COWER][_rng.randi() % 4], w.look)
			if _rng.randf() < 0.3:
				_say(w, "what")
			continue
		if w.act != null:
			_leave(w)
		w.run = _rng.randf_range(3.0, 5.5)
		w.yaw = atan2(w.pos.x - p.x, w.pos.z - p.z)
		if _rng.randf() < 0.4:      # 先抱头愣一下
			w.hold = _rng.randf_range(0.4, 1.0)
			_play(w, COWER, w.hold)
		if _rng.randf() < 0.4:
			_say(w, "flee", 1.8)
		if w.st == S_WALK or w.st == S_WAIT:
			if w.st == S_WAIT:
				w.ek = 0
				w.st = S_BACK
			elif w.ek == 0 and (_p[w.b] - Vector2(p.x, p.z)).length() < (_p[w.a] - Vector2(p.x, p.z)).length():
				var x := w.a      # 掉头
				w.a = w.b
				w.b = x
				w.u = w.len - w.u
				w.off = -w.off
				w.dodge = 0.0


## 现在都在干什么（自检、调试用）
func stats() -> Dictionary:
	var o := {"在场": 0, "走": 0, "结伴": 0, "等灯": 0, "跑": 0, "遛狗": 0, "海鸥": 0}
	for nm: String in ["聊天", "大圈子", "跳舞", "看橱窗", "看海", "买东西", "坐着", "躺着", "沙排"]:
		o[nm] = 0
	for w in folk:
		if not w.live:
			continue
		o["在场"] += 1
		if w.run > 0.0 or w.jog:
			o["跑"] += 1
		elif w.act != null:
			o[["聊天", "大圈子", "跳舞", "看橱窗", "看海", "买东西", "坐着", "躺着", "沙排"][w.act.kind]] += 1
		else:
			o[{S_WALK: "走", S_FREE: "走", S_BACK: "走", S_WAIT: "等灯", S_WITH: "结伴", S_PET: "遛狗", S_GULL: "海鸥"}.get(w.st, "走")] += 1
	return o
