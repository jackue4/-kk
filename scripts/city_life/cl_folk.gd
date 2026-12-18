extends Node3D
## 涩谷城市生活（CL-01）· 行人和小动物。每个人各过各的：
##   走路的 —— 散步、结伴、遛狗、晨跑，互相错开身位，等红灯时沿路沿站开；
##   干事情的（Act）—— 几个人围着聊天（轮流说、别人听 / 笑 / 点头，散的时候挥手）、街头跳舞和围观、看橱窗、看海、买东西、坐着聊、躺沙滩巾、打沙排、蹲下看猫；
##   走到附近的人会自己加进去，玩够了走开接着逛。玩家走近会招手；附近开打，近的抱头跑开、远一点的停下来看热闹。
## 只在镜头附近一圈里有人，走远的换到别处出现。路网和活动点在 life.bin（_tasks/city_life/bake_life.py、spots.py），角色是迷你资源库里的原创角色，
## 骨骼动画烘成贴图在显卡上算（cl_folk.gdshader）。只是气氛：打不到、不挡人、不联网、不产生收益。故意不写 class_name。

# 动作编号 = _tasks/city_life/folk.py 的 MAN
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
	var clips: Array = []
	var h := 1.5
	var where := ""
	var pet := false
	var mm: Array[MultiMesh] = []
	var mi: Array[MultiMeshInstance3D] = []
	var n := PackedInt32Array([0, 0, 0])
	var live := 0

class Folk:
	var k: Kind
	var st := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var a := -1                    # 从哪个点
	var b := -1                    # 到哪个点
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
	var boss: Folk = null          # 跟着谁（狗、结伴的）
	var act: Act = null
	var slot := 0
	var bright := 1.0
	var see := 0.0                 # 变成网点几成（cl_see.gd）
	var live := false

## 一拨人在一个点上做的事
class Act:
	var s := 0                     # 哪个活动点
	var kind := 0
	var pos := Vector3.ZERO
	var yaw := 0.0
	var who: Array[Folk] = []
	var cap := 2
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
var _up_next := 0                    # 下次找新场地的时间（毫秒）：没开 / 还没建好时别每次都问
var _see: Node3D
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
var _sp := PackedFloat32Array()        # 活动点 [x, 坐面, z, 朝向, 种类, 地段, 路网点]
var _used := {}                        # 活动点 → Act
var _near := {}                        # 路网点 → 旁边的活动点
var _grid := {}
var _sgrid := {}                       # 种类 × 10^8 + 格子 → 活动点
var _cells := {}
var _busy := {}                        # 路网点 → 有几个人正往那走 / 等在那
var _rng := RandomNumberGenerator.new()
var _seeded := false
var _last := Vector3(1.0e6, 0.0, 0.0)
var _tick := 0
var _hi_cd := 0.0
var _says: Array = []                  # [人, 第几格, 还剩几秒, 总几秒]
var _say_mm: MultiMesh
var _say_mi: MultiMeshInstance3D
var _say_max := 10
var _balls: Array[MeshInstance3D] = []


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	_see = l.get("see")
	name = "Folk"
	set_process(false)
	_rng.seed = 21
	var mobile: bool = l.get("mobile")
	radius = 55.0 if mobile else 100.0
	near_r = 14.0 if mobile else 36.0
	_p = _blk("nav.p").to_vector2_array()
	_z = _blk("nav.zone")
	_s = _blk("nav.start").to_int32_array()
	_to = _blk("nav.to").to_int32_array()
	_ek = _blk("nav.kind")
	_sp = _blk("spots").to_float32_array()
	for i in _p.size():
		if _s[i + 1] > _s[i]:
			_put(_grid, Vector2i(int(floorf(_p[i].x / 32.0)), int(floorf(_p[i].y / 32.0))), i)
	for i in _sp.size() / 7:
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
	for i in n:
		folk.append(Folk.new())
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


func _y(x: float, z: float) -> float:
	var h := float(level.call("ground", x, z))
	if _up == null and (x > 960.0 or z > 960.0 or z < -960.0) and Time.get_ticks_msec() >= _up_next:      # 新场地在生活之后才建：用到时再找（最多每秒一次）
		_up_next = Time.get_ticks_msec() + 1000
		var cu: Variant = level.get("up")
		if cu != null:
			_up = (cu as Object).get("sites")
	if _up != null:
		h = float(_up.call("walk_y", x, z, h))      # CU-01 海湾新城：岛面是实心盒铺的，地形查不到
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
	if _say_mm == null:
		return
	var n := 0
	for i in range(_says.size() - 1, -1, -1):
		var s: Array = _says[i]
		var w: Folk = s[0]
		s[2] = float(s[2]) - dt
		if float(s[2]) <= 0.0 or not w.live:
			_says.remove_at(i)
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
		var n := mini(_rng.randi_range(int(MIX[kind][1]), int(MIX[kind][2])), free.size())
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
	a.t = _rng.randf_range(float(m[3]), float(m[4]))
	a.turn = _rng.randf_range(0.2, 2.0)
	a.clip = DANCE1 + _rng.randi() % 3
	_used[s] = a
	acts.append(a)
	return a


func _join(a: Act, w: Folk, there := false) -> void:
	w.act = a
	w.slot = 0
	var taken := {}
	for o in a.who:
		taken[o.slot] = true
	while taken.has(w.slot):
		w.slot += 1
	a.who.append(w)
	w.ek = 0
	w.st = S_AT if there else S_GO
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
		o.boss = w
		o.off = 0.82 if w.off < 0.0 else -0.82
		w.off *= 0.5
		w.spd *= 0.92
		o.pos = w.pos + Vector3(0.6, 0, 0.6)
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
		if _ek[e] > 0:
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
	w.ek = _ek[best]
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
			if _toward(w, _place(w.act, w), w.spd, dt):
				_settle(w.act, w)
		S_AT:
			_at_spot(w, dt)
		S_BACK:
			w.clip = RUN if w.run > 0.0 else WALK
			if _toward(w, Vector3(_p[w.a].x, 0, _p[w.a].y), 3.5 if w.run > 0.0 else w.spd, dt):
				w.off = _rng.randf_range(-0.55, 0.55)
				_next(w)
		S_PET, S_WITH:
			_follow(w, dt)
		S_WALK, S_WAIT:
			_walk(w, dt)


func _at_spot(w: Folk, dt: float) -> void:
	var a := w.act
	if a.kind == CHAT or a.kind == BIG:
		# 有人加进来 / 走了，圈子跟着松一松
		var to := _place(a, w)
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
	if o == null or not o.live or o.act != null or o.st == S_GO:
		if w.st == S_PET and o != null and o.live:
			pass
		else:
			# 各走各的了：从最近的路网点接着走
			if o != null and o.live:
				w.a = o.a
			w.boss = null
			w.st = S_BACK
			w.clip = WALK
			return
	var pet := w.st == S_PET
	var f := _fwd(o.yaw)
	var r := Vector3(f.z, 0, -f.x)
	var bk := o.pos + r * w.off * (1.1 if pet else 1.0) + f * (0.7 if pet else 0.0)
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


func _walk(w: Folk, dt: float) -> void:
	var cars: Variant = life.get("cars")
	var sp := w.spd
	if w.ek > 0:
		sp = _cross_v(w)
		if w.u <= 0.0 and w.run <= 0.0 and w.st == S_WALK and cars != null and float((cars as Object).call("walk_left", w.ek)) < w.len / sp * 0.85:
			w.st = S_WAIT
			w.t = _rng.randf_range(1.0, 5.0)
			# 沿路沿站开，别挤成一堆
			var n := 0
			for o in folk:
				if o.live and o != w and o.st == S_WAIT and o.a == w.a:
					n += 1
			w.slot = n
	if w.st == S_WAIT:
		var d2 := (_p[w.b] - _p[w.a]) / w.len
		var side := (1.0 if w.slot % 2 == 1 else -1.0) * float((w.slot + 1) / 2) * 0.95
		var to := _p[w.a] + Vector2(d2.y, -d2.x) * side - d2 * (0.75 if w.slot % 2 == 1 else 0.0)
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
		if cars == null or float((cars as Object).call("walk_left", w.ek)) > w.len / sp * 0.85 + float(w.slot % 4) * 0.25:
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
	var d3 := (_p[w.b] - _p[w.a]) / w.len
	var lat := clampf(w.off + w.dodge, -1.15, 1.15)
	var at := _p[w.a] + d3 * w.u + Vector2(d3.y, -d3.x) * lat
	var g := minf(1.0, dt * 3.2)
	var nx := lerpf(w.pos.x, at.x, g)
	var nz := lerpf(w.pos.z, at.y, g)
	var mv := Vector2(nx - w.pos.x, nz - w.pos.z)
	if mv.length_squared() > 1.0e-6 and w.look <= 0.0:
		w.yaw = lerp_angle(w.yaw, atan2(mv.x, mv.y), minf(1.0, dt * 6.0))
	w.pos = Vector3(nx, _y(nx, nz), nz)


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
	var cx := int(floorf(w.pos.x / 3.0))
	var cz := int(floorf(w.pos.z / 3.0))
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			var ls: Variant = _cells.get(Vector2i(x, z))
			if ls == null:
				continue
			for j: int in (ls as PackedInt32Array):
				var o: Folk = folk[j] if j >= 0 else null
				if o == w or (o != null and (o.boss == w or w.boss == o)):
					continue
				var q := (o.pos if o != null else pp) - w.pos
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
	for i in range(n, _balls.size()):
		_balls[i].visible = false


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _k.is_empty():
		return
	_tick += 1
	var cp := c3.global_position
	var fw := -c3.global_basis.z
	if cp.distance_squared_to(_last) > 60.0 * 60.0:
		reseed()      # 传送了：马上重新铺
	_last = cp
	var pl: Node3D = level.get("player")
	var pp := pl.global_position if pl != null else Vector3(1e6, 0, 0)
	_recount(pp)
	if not _seeded or _tick % 3 == 0:
		_populate(cp)
	for i in range(acts.size() - 1, -1, -1):
		if i < acts.size():
			_run_act(acts[i], dt)
	_greet(pp, dt)
	crossing.clear()
	for k in _k:
		k.n.fill(0)
	for i in folk.size():
		var w := folk[i]
		if not w.live:
			continue
		if (i + _tick) % 4 == 0:
			_avoid(i, pp)
		var q := w.pos - cp
		var d2 := q.x * q.x + q.z * q.z
		var ahead := q.dot(fw)
		if d2 < 55.0 * 55.0 and (ahead > -2.0 or d2 < 400.0):
			_step(w, dt)
		elif (i + _tick) % 3 == 0:
			_step(w, dt * 3.0)         # 远的、镜头背后的：三帧算一次
		if not w.live:
			continue
		if w.ek > 0 and w.st == S_WALK:
			crossing.append(w.pos)
		_draw(w, dt, d2, ahead)
	_seeded = true
	var box := AABB(cp - Vector3(radius + 30, 80, radius + 30), Vector3(radius * 2 + 60, 160, radius * 2 + 60))
	if int(_see.get("warm")) > 0 and _k[0].n[2] == 0:      # 进图头几帧先画一个缩没了的，网页上着色器在这时候编译
		_k[0].mm[2].set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), cp + fw * 5.0))
		_k[0].mm[2].set_instance_custom_data(0, Color(0, 0, 0, 41))
		_k[0].n[2] = 1
	for k in _k:
		for q in 3:
			k.mm[q].visible_instance_count = k.n[q]
			k.mi[q].visible = k.n[q] > 0
			k.mi[q].custom_aabb = box
	_draw_says(dt)
	_draw_balls()


func _draw(w: Folk, dt: float, d2: float, ahead: float) -> void:
	var c := w.clip
	if w.one >= 0:
		w.one_t -= dt
		if w.one_t <= 0.0 or w.run > 0.0 and w.hold <= 0.0:
			w.one = -1
		else:
			c = w.one
	c = mini(c, w.k.clips.size() - 1)
	var cl: Array = w.k.clips[c]
	var cn := int(cl[1])
	if c != w.cur:
		if w.cur >= 0:
			var o: Array = w.k.clips[w.cur]
			w.from = float(int(o[0]) + int(w.f) % int(o[1]))
			w.mix = 0.18
			w.f = 0.0
		w.cur = c
	var rate := 1.0
	if not w.k.pet:
		if c == WALK:
			rate = maxf(0.5, w.v) / (0.52 * w.k.h) * 0.6
		elif c == RUN:
			rate = maxf(1.5, w.v) / (0.85 * w.k.h) * 0.4
	if w.act != null and w.act.kind == STAGE and w.slot < w.act.crew and w.st == S_AT and w.one < 0:
		w.f = w.act.f * float(cl[2])      # 一起跳：同一拍
	else:
		w.f += dt * float(cl[2]) * rate
	w.mix = maxf(0.0, w.mix - dt)
	if d2 > 400.0 and ahead < -2.0:
		return                       # 在镜头背后
	w.see = _see.call("ease", w.see, _see.call("man", w.pos, w.k.h), dt)
	var lod := 0 if d2 < near_r * near_r else 1
	if w.see > 0.03 and w.k.n[2] < w.k.mm[2].instance_count:
		lod = 2
		_see.call("note")
	var n := w.k.n[lod]
	if n >= w.k.mm[lod].instance_count:
		return
	w.k.n[lod] = n + 1
	var fi := int(w.f)
	var f0 := float(int(cl[0]) + fi % cn)
	var f1 := float(int(cl[0]) + (fi + 1) % cn)
	var fr := w.f - float(fi)
	if w.mix > 0.0:
		f1 = f0
		f0 = w.from
		fr = 1.0 - w.mix / 0.18
	elif (c == CHEER or c == DANCE3 or c == LAUGH) and fi % cn == cn - 1:
		fr = 0.0                       # 首尾接不上的动作别插值
	w.k.mm[lod].set_instance_transform(n, Transform3D(Basis(Vector3.UP, w.yaw), w.pos))
	w.k.mm[lod].set_instance_custom_data(n, Color(f0, f1, fr, w.bright + (2.0 * floorf(w.see * 20.0 + 0.5) if lod == 2 else 0.0)))


## 每 6 帧重记一次：谁在哪一格、哪个路口人多
func _recount(pp: Vector3) -> void:
	if _tick % 6 != 0:
		return
	_cells.clear()
	_busy.clear()
	for i in folk.size():
		var w := folk[i]
		if not w.live or w.st == S_GULL:
			continue
		_put(_cells, Vector2i(int(floorf(w.pos.x / 3.0)), int(floorf(w.pos.z / 3.0))), i)
		if w.st == S_WALK or w.st == S_WAIT:
			_busy[w.b] = int(_busy.get(w.b, 0)) + 1
	_put(_cells, Vector2i(int(floorf(pp.x / 3.0)), int(floorf(pp.z / 3.0))), -1)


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


func reseed() -> void:
	_seeded = false
	for w in folk:
		w.live = false
		w.act = null
	for k in _k:
		k.live = 0
	acts.clear()
	_used.clear()
	_busy.clear()
	_says.clear()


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
