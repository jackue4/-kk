extends Node3D
## PF-182 远处玩家的低模假人：全场一个 MultiMesh，脸和身子各一次绘制，人再多也是两次。
## 谁用假人、谁用完整模型由 room_actors.gd 决定，这里只管烘骨骼表、推位置、写实例。
## 骨骼表的排法沿用涩谷行人（city_life/cl_folk.gd），内容在运行时从正式的木偶身上录：让它照常摆待机、跑步、出招，逐帧抄下骨骼矩阵。
## 没有资源文件。录不成（方块人、骨骼太多、没有减面网格）就一直用完整模型。
## 故意不写 class_name：用 preload 引用。

const HeroSkin := preload("res://scripts/hero_skin.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const Quality := preload("res://scripts/quality.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const VERTEX_PART := preload("res://shaders/crowd_far.gdshaderinc")

const F := 16
## 每帧最多重算这么多人，其余靠着色器按时间插值
const PER_FRAME := 16
## 房间把全房其余的人都发下来。近处名额比这还多的档位用不上假人，进图时不烘
const SHOWN := preload("res://scripts/net_v2/sync.gd").PLAYERS - 1
## 原生电脑包近处至少留这么多完整模型，选哪档画质都一样
const NATIVE_FULL := 12
## 骨骼号两个拼在一个顶点数里，一边 64
const MAX_BONES := 64
const MAX_TRIS := 4000
## 动作：名字、行数、每行隔几秒（待机和跑步由片段长度定，填 0）
const CLIPS := [["idle", 12, 0.0], ["run", 10, 0.0], ["zy1", 12, 0.05], ["cgs1", 12, 0.05], ["f_rush", 6, 0.1]]

# 皮肤名 → 烘好的一份。和 HeroSkin 的模型表一样整局常驻，网格加骨骼表约几十 KB。
static var _bank := {}

var people: Array[Far] = []
var _bake: Bake
var _mm: MultiMesh
var _draw: MultiMeshInstance3D
var _buf := PackedFloat32Array()
var _cap := 0
var _cursor := 0
var _t0 := 0
var _now := 0.0
var _dirty := false
var _box := AABB()
var _inner := AABB()        # 人出了这一圈就提前重算包围盒
var _box_at := 0.0
var _stepped := -1


## 一个假人。别的脚本照旧从木偶表里拿它读位置，所以仍是节点，但没有子节点
class Far extends Node3D:
	var slot := 0
	var to := Vector3.ZERO      # 房间给的最新落点
	var a := Vector3.ZERO       # 这一小段从哪走到哪
	var b := Vector3.ZERO
	var t0 := 0.0
	var inv := 10.0             # 这一小段用时的倒数
	var yaw := 0.0
	var turn := 0.0
	var clip := "idle"
	var span := Vector3.ZERO    # clip 在表里的那一行（Bake.clips），换动作时存一次，免得每步按名字查
	var loop := true            # 待机和跑步循环，出招只播一遍
	var row := 0.0              # 动作走到第几行（写入时刻）
	var rate := 0.0             # 每秒几行
	var from := 0.0             # 上一个动作停在表里哪一行
	var mixing := 0.0           # 还要混多少秒
	var seq := ""               # 正在打的那一招原来叫什么，换回完整模型时接着打


## 顶点按贴图归到一组，一组一个表面
class Group extends RefCounted:
	var mat: ShaderMaterial
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var links := PackedVector2Array()
	var index := PackedInt32Array()

	## 收一段三角形的角。只留用到的顶点，每个顶点只留最重的两根骨头。返回收到哪
	func eat(p: Part, from: int, count: int) -> int:
		var end := mini(from + count, p.total)
		# 先取到局部再用，逐个写别人的数组成员可能每次复制整份
		var wide := p.wide
		var narrow := p.narrow
		var remap := p.remap
		var bones := p.bones
		var weights := p.weights
		var stride := p.stride
		var cols := p.cols
		for i in range(from, end):
			var v := wide[i] if wide.size() > 0 else narrow.decode_u16(i * 2)
			var at := remap[v]
			if at < 0:
				at = verts.size()
				remap[v] = at
				var w0 := 0.0
				var w1 := 0.0
				var b0 := 0
				var b1 := 0
				for k in stride:
					var w := weights[v * stride + k]
					if w > w0:
						w1 = w0
						b1 = b0
						w0 = w
						b0 = bones[v * stride + k]
					elif w > w1:
						w1 = w
						b1 = bones[v * stride + k]
				verts.append(p.verts[v])
				norms.append(p.norms[v])
				uvs.append(p.uvs[v])
				links.append(Vector2(float(cols[b0] + cols[b1] * MAX_BONES), w0 / maxf(w0 + w1, 0.000001)))
			index.append(at)
		p.remap = remap
		return end


## 正在收的一块网格
class Part extends RefCounted:
	var mesh: Mesh
	var surface := 0
	var cols := PackedInt32Array()      # 这块网格的第几根骨骼 → 表里第几根
	var group: Group
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var stride := 4
	var narrow := PackedByteArray()
	var wide := PackedInt32Array()
	var total := 0
	var remap := PackedInt32Array()

	## keep：留原面数的几成。取导入时减好的那一级，不现场减面
	func open(keep: float) -> bool:
		var info: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
		var data := mesh.surface_get_arrays(surface)
		if data.is_empty() or data[Mesh.ARRAY_NORMAL] == null or data[Mesh.ARRAY_TEX_UV] == null \
				or not data[Mesh.ARRAY_BONES] is PackedInt32Array or not data[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array or data[Mesh.ARRAY_INDEX] == null:
			return false
		verts = data[Mesh.ARRAY_VERTEX]
		norms = data[Mesh.ARRAY_NORMAL]
		uvs = data[Mesh.ARRAY_TEX_UV]
		bones = data[Mesh.ARRAY_BONES]
		weights = data[Mesh.ARRAY_WEIGHTS]
		wide = data[Mesh.ARRAY_INDEX]
		total = wide.size()
		if verts.is_empty() or total < 3:
			return false
		stride = bones.size() / verts.size()
		var least := int(float(total) * keep)
		var size := 2 if verts.size() <= 65536 else 4
		# 每级减面可能是一个字典，也可能是「误差、索引」交替的平铺数组
		for lod: Variant in info.get("lods", []):
			var held: Variant = (lod as Dictionary).get("index_data") if lod is Dictionary else lod
			if not held is PackedByteArray:
				continue
			var raw: PackedByteArray = held
			var n := raw.size() / size
			if n >= least and n >= 3 and n < total:
				total = n
				narrow = raw if size == 2 else PackedByteArray()
				wide = PackedInt32Array() if size == 2 else raw.to_int32_array()
		remap.resize(verts.size())
		remap.fill(-1)
		return true


## 烘一份皮肤。一次做一小件，黑幕里一帧做几件，局中一帧一件
class Bake extends RefCounted:
	var state := 0              # 0 没好，1 可用，-1 用不了
	var why := ""
	var mesh: ArrayMesh
	var mats: Array[ShaderMaterial] = []
	var clips := {}             # 名字 → Vector3(起始行, 行数, 每秒行数)
	var tris := 0
	var verts := 0
	var rows := 0
	var usec := 0               # 一共用了多久、最长的一件多久，自检看
	var longest := 0
	var _peer: Remote
	var _sk: Skeleton3D
	var _bases: Array[MeshInstance3D] = []      # 摆的位置不同的网格各取一个代表
	var _cols: Array = []       # 表里每根骨骼：[_bases 第几个, 骨骼号, 绑定矩阵]
	var _parts: Array[Part] = []
	var _groups: Array[Group] = []
	var _part := 0
	var _at := -1
	var _clip := 0
	var _row := 0
	var _data := PackedFloat32Array()

	func step(host: Node) -> void:
		if state != 0:
			return
		var began := Time.get_ticks_usec()
		if not is_instance_valid(_peer) or not _peer.is_inside_tree():
			# 头一次，或者上回烘到一半那张图没了：从头来
			_open(host)
		elif _part < _parts.size():
			_take_mesh()
		elif _clip < CLIPS.size():
			_take_row()
		else:
			_finish()
		var spent := Time.get_ticks_usec() - began
		usec += spent
		longest = maxi(longest, spent)
		if state != 0:
			_close()

	func _fail(text: String) -> void:
		state = -1
		why = text

	func _close() -> void:
		if is_instance_valid(_peer):
			_peer.queue_free()
		_peer = null
		_sk = null
		_bases = []
		_cols = []
		_parts = []
		_groups = []
		_data = PackedFloat32Array()

	func _open(host: Node) -> void:
		_bases = []
		_cols = []
		_parts = []
		_groups = []
		_part = 0
		_at = -1
		_clip = 0
		_row = 0
		_data = PackedFloat32Array()
		clips = {}
		rows = 0
		tris = 0
		# 用一个单独的木偶录，录完就放掉，不碰回收池里的
		_peer = Remote.new()
		_peer.room_mirror = true
		_peer.visible = false
		host.add_child(_peer)
		_peer.process_mode = Node.PROCESS_MODE_DISABLED
		var skin: Node = _peer.hero.skin
		if skin == null:
			return _fail("方块人")
		_sk = skin.get("_sk") as Skeleton3D
		var meshes: Variant = skin.get("_meshes")
		if _sk == null or not meshes is Array or not _length(skin, "_clip_idle") > 0.0 or not _length(skin, "_clip_run") > 0.0 \
				or skin.get("_idle_t") == null or skin.get("_run_t") == null:
			return _fail("皮肤没有骨骼或原生动画")
		var by_mat := {}
		var seen := {}
		for mi: MeshInstance3D in meshes:
			var own := _bones_of(mi, seen)
			if own.is_empty():
				return _fail("网格没有绑定骨骼")
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_surface_override_material(s) as ShaderMaterial
				if mat == null:
					return _fail("材质不是皮肤着色器")
				if not by_mat.has(mat):
					var g := Group.new()
					g.mat = _material(mat)
					if g.mat == null:
						return _fail("皮肤着色器自带顶点函数")
					by_mat[mat] = g
					_groups.append(g)
				var p := Part.new()
				p.mesh = mi.mesh
				p.surface = s
				p.cols = own
				p.group = by_mat[mat]
				_parts.append(p)
		if _cols.size() > MAX_BONES:
			return _fail("骨骼超过 %d 根" % MAX_BONES)

	static func _length(skin: Node, key: String) -> float:
		var clip: Variant = skin.get(key)
		return (clip[0] as Animation).length if clip is Array and not (clip as Array).is_empty() and clip[0] is Animation else 0.0

	# 脸、身子几块网格绑的是同一副骨骼，绑定矩阵也一样的在表里只存一份。seen：[代表, 骨骼号, 绑定矩阵] → 表里第几根
	func _bones_of(mi: MeshInstance3D, seen: Dictionary) -> PackedInt32Array:
		var out := PackedInt32Array()
		if mi.skin == null:
			return out
		var base := -1
		for i in _bases.size():
			if HeroSkin._chain(_bases[i], _peer.visual).is_equal_approx(HeroSkin._chain(mi, _peer.visual)):
				base = i
		if base < 0:
			base = _bases.size()
			_bases.append(mi)
		for i in mi.skin.get_bind_count():
			var named := str(mi.skin.get_bind_name(i))
			var b := _sk.find_bone(named) if named != "" else mi.skin.get_bind_bone(i)
			if b < 0:
				return PackedInt32Array()
			var key: Array = [base, b, mi.skin.get_bind_pose(i)]
			if not seen.has(key):
				seen[key] = _cols.size()
				_cols.append(key)
			out.append(seen[key])
		return out

	# 从真材质上现拼：三渲二或精简版换过代码时，假人跟着是同一份打光
	static func _material(src: ShaderMaterial) -> ShaderMaterial:
		var code := src.shader.code
		var head := "shader_type spatial;"
		var cut := code.find(head)
		if cut < 0 or code.contains("void vertex"):
			return null
		var sh := Shader.new()
		sh.code = code.insert(cut + head.length(), "\nrender_mode skip_vertex_transform;\n" + VERTEX_PART.code + "\n")
		var out := ShaderMaterial.new()
		out.shader = sh
		for u: Dictionary in src.shader.get_shader_uniform_list():
			var v: Variant = src.get_shader_parameter(u.name)
			if v != null:
				out.set_shader_parameter(u.name, v)
		return out

	func _take_mesh() -> void:
		var p := _parts[_part]
		if _at < 0:
			# 手机约一千五百面，再减一级会丢鞋和腰带。桌面留到接近一半
			if not p.open(0.24 if Vfx.lite else 0.4):
				return _fail("网格数据不全")
			_at = 0
			return
		_at = p.group.eat(p, _at, 600)
		if _at >= p.total:
			tris += p.total / 3
			_part += 1
			_at = -1
			if _part == _parts.size() and tris > MAX_TRIS:
				_fail("没有减面网格")

	# 大步走两次，把各处的缓动都推到底
	func _settle(flat: float) -> void:
		for i in 2:
			_peer._apply_pose(10.0, 10.0, flat)
			_peer.hero.skin.call("tick", 10.0)

	func _take_row() -> void:
		var def: Array = CLIPS[_clip]
		var key: String = def[0]
		var count: int = def[1]
		var gap: float = def[2]
		var skin: Node = _peer.hero.skin
		if gap <= 0.0:
			# 循环的动作直接指定片段走到哪，首尾才接得上
			var flat := 6.0 if key == "run" else 0.0
			var length := _length(skin, "_clip_" + key)
			if _row == 0:
				_settle(flat)
				clips[key] = Vector3(rows, count, float(count) / length)
			skin.set("_%s_t" % key, length * float(_row) / float(count))
			_peer._apply_pose(0.0, 0.0, flat)
			skin.call("tick", 0.0)
		else:
			if _row == 0:
				_settle(0.0)
				clips[key] = Vector3(rows, count, 1.0 / gap)
				_peer.rig.snap(Poses.get_pose("f_idle"))
				_peer.rig.w_up_target = 1.0
				_peer.rig.w_leg_target = 1.0
				_peer.rig.play(key)
			_peer._apply_pose(gap, gap, 0.0)
			skin.call("tick", gap)
		var bases: Array[Transform3D] = []
		for mi in _bases:
			bases.append(HeroSkin._chain(mi, _peer.visual))
		for col: Array in _cols:
			var m: Transform3D = bases[int(col[0])] * _sk.get_bone_global_pose(int(col[1])) * (col[2] as Transform3D)
			var x := m.basis.x
			var y := m.basis.y
			var z := m.basis.z
			var o := m.origin
			_data.append_array(PackedFloat32Array([x.x, y.x, z.x, o.x, x.y, y.y, z.y, o.y, x.z, y.z, z.z, o.z]))
		rows += 1
		_row += 1
		if _row >= count:
			_row = 0
			_clip += 1

	func _finish() -> void:
		var im := Image.create_from_data(_cols.size() * 3, rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())
		# 半精度省一半显存，折算到身上误差约一毫米
		im.convert(Image.FORMAT_RGBAH)
		var table := ImageTexture.create_from_image(im)
		mesh = ArrayMesh.new()
		for g in _groups:
			var data := []
			data.resize(Mesh.ARRAY_MAX)
			data[Mesh.ARRAY_VERTEX] = g.verts
			data[Mesh.ARRAY_NORMAL] = g.norms
			data[Mesh.ARRAY_TEX_UV] = g.uvs
			data[Mesh.ARRAY_TEX_UV2] = g.links
			data[Mesh.ARRAY_INDEX] = g.index
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
			g.mat.set_shader_parameter("cf_bones", table)
			mesh.surface_set_material(mesh.get_surface_count() - 1, g.mat)
			mats.append(g.mat)
			verts += g.verts.size()
		state = 1


## 启动时读一次：方块人对照和 --pf182-baseline 都整个关掉
static func enabled() -> bool:
	return not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()) and HeroSkin.player_key() != ""


## 近处留几个完整模型
static func keep() -> int:
	var most := maxi(int(Quality.value("crowd_full", 5 if Vfx.lite else 20)), 0)
	return most if Vfx.lite else maxi(most, NATIVE_FULL)


static func bank() -> Bake:
	var key := HeroSkin.player_key()
	if not _bank.has(key):
		_bank[key] = Bake.new()
	return _bank[key]


## 进图黑幕里分帧烘好。draw：再空画几帧把着色器编出来，免得第一个假人出场时卡一下，只有 host 已经看得见时才有用。
static func warm(host: Node3D, draw := true) -> void:
	if not enabled() or keep() >= SHOWN:
		return
	var tree := host.get_tree()
	var bake := bank()
	while bake.state == 0:
		var began := Time.get_ticks_usec()
		while bake.state == 0 and Time.get_ticks_usec() - began < 8000:
			bake.step(host)
		await tree.process_frame
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
	if bake.state != 1 or not draw:
		return
	var trial: Node3D = (load("res://scripts/net_v2/crowd_far.gd") as GDScript).new()
	host.add_child(trial)
	# 先罩住全城沾上点光源，再缩到镜头前一小块不沾，两种受光的程序都要编到。
	trial.call("_try_draw", AABB(Vector3.ONE * -100000.0, Vector3.ONE * 200000.0))
	for i in 4:
		if i == 2:
			var eye := host.get_viewport().get_camera_3d()
			if eye != null:
				trial.call("_try_draw", AABB(eye.global_position - eye.global_basis.z * 3.0, Vector3.ONE * 0.1))
		await tree.process_frame
		if not is_instance_valid(trial):
			return
	trial.queue_free()


func _init() -> void:
	name = "CrowdFar"
	top_level = true
	# 实例数据不是真的变换，不能让引擎在物理步之间插值
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_t0 = Time.get_ticks_usec()


## 能用了没有。没烘好就推一小件（一帧只推一次），调用方这一帧仍用完整模型
func ready_now() -> bool:
	if _bake == null:
		_bake = bank()
	if _bake.state == 0 and _stepped != Engine.get_process_frames():
		_stepped = Engine.get_process_frames()
		_bake.step(self)
	return _bake.state == 1


func _clock() -> float:
	return float(Time.get_ticks_usec() - _t0) * 0.000001


func _grow(need: int) -> void:
	if _mm == null:
		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_custom_data = true
		_mm.mesh = _bake.mesh
		_draw = MultiMeshInstance3D.new()
		_draw.multimesh = _mm
		_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(Quality.value("peer_shadow", not Vfx.lite)) \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_draw)
	if need <= _cap:
		return
	# 平时房间最多十来个旁人。再多就一次给到 128，人陆续进来时不用一档档重建缓冲
	_cap = 16 if need <= 16 else maxi(128, _cap)
	while _cap < need:
		_cap *= 2
	_buf.resize(_cap * F)
	_mm.instance_count = _cap


# 行数填 0 的实例在着色器里收成一点，看不见但会走完整条绘制。
func _try_draw(box: AABB) -> void:
	_bake = bank()
	_grow(1)
	_mm.buffer = _buf
	_mm.visible_instance_count = 1
	_draw.custom_aabb = box


## 加一个。running：接手时他正在跑
func add(at: Vector3, yaw: float, running: bool) -> Far:
	_now = _clock()
	var f := Far.new()
	f.slot = people.size()
	people.append(f)
	_grow(people.size())
	add_child(f)
	f.yaw = yaw
	f.clip = "run" if running else "idle"
	f.span = _bake.clips[f.clip]
	f.rate = f.span.z
	# 同一刻来的人别踩着同一拍
	f.row = float(f.get_instance_id() % 97) / 97.0 * f.span.y
	_mm.visible_instance_count = people.size()
	_draw.visible = true
	place(f, at)
	return f


## 直接放到这里，不走过去
func place(f: Far, at: Vector3) -> void:
	f.to = at
	f.a = at
	f.b = at
	f.t0 = _now
	f.turn = 0.0
	f.transform = Transform3D(Basis(Vector3.UP, f.yaw), at)
	_box_at = 0.0
	seat(f)


## 画面上这一刻在哪
func shown(f: Far) -> Vector3:
	return f.a.lerp(f.b, minf((_now - f.t0) * f.inv, 1.0))


func drop(f: Far) -> void:
	# 末尾那个补进空位，前面的一段总是满的
	var last: Far = people.pop_back()
	if last != f:
		people[f.slot] = last
		last.slot = f.slot
		seat(last)
	f.queue_free()
	# 当场传，否则这一帧会少画挪过来的那个、多画已经走的
	_dirty = false
	_mm.buffer = _buf
	_mm.visible_instance_count = people.size()
	_draw.visible = not people.is_empty()


## 出招。只有拳、剑、冲三种架势，远处看个大概。since：这一招已经打了多久
func play(f: Far, yaw: float, seq: String, since := 0.0) -> void:
	_settle_at(f)
	f.yaw = yaw
	f.turn = 0.0
	if seq != "":
		_switch(f, "f_rush" if seq == "f_rush" else "cgs1" if seq.begins_with("c") else "zy1", 0.1)
		f.row = since * f.rate
		f.seq = seq
	seat(f)


## 出招前半段返回已经打了多久，其余返回 -1
func swinging(f: Far) -> float:
	if f.loop:
		return -1.0
	var since := f.row / f.rate + _now - f.t0
	return since if since < 0.4 else -1.0


# 把插到一半的状态落成新的起点，之后从这里接着走。
func _settle_at(f: Far) -> void:
	var past := maxf(_now - f.t0, 0.0)
	var k := minf(past * f.inv, 1.0)
	f.a = f.a.lerp(f.b, k)
	f.yaw += f.turn * k
	f.turn *= 1.0 - k
	f.inv = 1.0 / maxf(1.0 / f.inv - past, 0.02)
	f.row += past * f.rate
	f.mixing = maxf(f.mixing - past, 0.0)
	f.t0 = _now


func _switch(f: Far, clip: String, mixing: float) -> void:
	var old := f.span
	f.from = old.x + minf(fposmod(f.row, old.y) if f.loop else f.row, old.y - 1.0)
	f.clip = clip
	f.span = _bake.clips[clip]
	f.loop = clip == "idle" or clip == "run"
	f.row = 0.0
	f.rate = f.span.z
	f.mixing = mixing


## 写这一个人的 16 个数。藏起来的行数写 0
func seat(f: Far) -> void:
	var o := f.slot * F
	var clip := f.span
	var b := f.b
	var back := f.a - b
	_buf[o] = b.x
	_buf[o + 1] = b.y
	_buf[o + 2] = b.z
	_buf[o + 3] = f.t0
	_buf[o + 4] = back.x
	_buf[o + 5] = back.y
	_buf[o + 6] = back.z
	_buf[o + 7] = f.inv
	_buf[o + 8] = f.yaw
	_buf[o + 9] = f.turn
	_buf[o + 10] = f.row
	_buf[o + 11] = f.rate
	_buf[o + 12] = clip.x
	_buf[o + 13] = (clip.y if f.loop else -clip.y) if f.visible else 0.0
	_buf[o + 14] = f.from
	_buf[o + 15] = f.mixing
	_dirty = true


## 每个显示帧一次。人多时轮着算，每帧不超过 PER_FRAME 个。all：跨缝或瞬移，全部重取近像
func advance(origin: Vector3, period: float, all: bool) -> void:
	_now = _clock()
	var n := people.size()
	if n > 0:
		var todo := n if all else ceili(float(n) / float(maxi(3, ceili(float(n) / float(PER_FRAME)))))
		for i in todo:
			_cursor = (_cursor + 1) % n
			var f := people[_cursor]
			if f.visible:
				_walk(f, origin, period)
	if _dirty:
		_dirty = false
		_mm.buffer = _buf
	for m in _bake.mats:
		m.set_shader_parameter("cf_now", _now)
	if n > 0 and (all or _now >= _box_at):
		_box_at = _now + 0.25
		_bound()


# 跟随的快慢、瞬移的门槛和转身都和 room_actors._follow 一致，只是一步走几帧的量。
func _walk(f: Far, origin: Vector3, period: float) -> void:
	var past := _now - f.t0
	if past <= 0.0:
		return
	# 先落成新起点，算式同 _settle_at。每帧走十几个人，用局部变量算完再一次写回
	var k := minf(past * f.inv, 1.0)
	var pos := f.a.lerp(f.b, k)
	if period > 0.0:
		pos = Motion.nearest(pos, origin, period)
	var goal := f.to
	var shift := goal - pos
	var rate := 1.0 - exp(-16.0 * past)
	var next := pos + shift * rate
	if shift.length_squared() > 900.0:
		_box_at = 0.0
		pos = goal
		next = goal
	var yaw := wrapf(f.yaw + f.turn * k, -PI, PI)
	var turn := wrapf(atan2(-shift.x, -shift.z) - yaw, -PI, PI) * rate if shift.x * shift.x + shift.z * shift.z > 0.0001 else 0.0
	f.a = pos
	f.b = next
	f.yaw = yaw
	f.turn = turn
	f.t0 = _now
	# 多留一成，下一次来得稍晚也不会先停住
	f.inv = 1.0 / clampf(past * 1.1, 0.02, 0.3)
	f.row += past * f.rate
	f.mixing = maxf(f.mixing - past, 0.0)
	var speed := pos.distance_to(next) / past
	var run := f.clip == "run"
	if not f.loop:
		if f.row >= f.span.y - 1.0:
			run = speed > 0.6
			_switch(f, "run" if run else "idle", 0.16)
	elif not run and speed > 0.6:
		run = true
		_switch(f, "run", 0.16)
	elif run and speed < 0.35:
		run = false
		_switch(f, "idle", 0.16)
	else:
		f.row = fposmod(f.row, f.span.y)
	if run:
		f.rate = f.span.z * lerpf(HeroSkin.RUN_RATE_MIN, 1.0, clampf(speed / 6.0, 0.0, 1.0))
	f.transform = Transform3D(Basis(Vector3.UP, yaw + turn), next)
	# 高段位飞起来一秒两三百米，等不到四分之一秒一次的重算，会整群被当成在镜头外。
	if not _inner.has_point(next):
		_box_at = 0.0
	seat(f)


# 包围盒跟着人走，整群在镜头外时不画，也不会沾上远处的灯。余量够地面上跑到下次重算，飞得快的由 _walk 提前叫。
func _bound() -> void:
	var lo := people[0].b
	var hi := lo
	for f in people:
		lo = lo.min(f.b)
		hi = hi.max(f.b)
	var box := AABB(lo - Vector3.ONE * 16.0, hi - lo + Vector3.ONE * 32.0)
	if not box.is_equal_approx(_box):
		_box = box
		_inner = box.grow(-8.0)
		_draw.custom_aabb = box
