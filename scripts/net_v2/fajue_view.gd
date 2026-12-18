extends Node3D
## 法诀的联机镜像。原弹、雷和阵脚本会登记碰撞或改状态，这里只借它们的网格、色板和演出参数。

const Sync := preload("res://scripts/net_v2/sync.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Rules := preload("res://scripts/fajue/fj_rules.gd")
const Defs := preload("res://scripts/fajue/fj_defs.gd")
const Arts := preload("res://scripts/fajue/fj_arts.gd")
const Proj := preload("res://scripts/fajue/fj_proj.gd")
const ArrayRig := preload("res://scripts/fajue/fj_array.gd")
const Bolt := preload("res://scripts/fajue/fj_bolt.gd")
const Field := preload("res://scripts/fajue/fj_field.gd")
const Link := preload("res://scripts/fajue/fj_link.gd")
const Fx := preload("res://scripts/fajue/fj_fx.gd")

class Flight:
	var id: int
	var source: int
	var seed: int
	var slot: int
	var spec: Dictionary
	var tick: int
	var pos: Vector3
	var dir: Vector3
	var anchor: Vector3
	var speed: float
	var age := 0.0
	var since := 0.0
	var ending := -1.0
	var prev := -1
	var prev_seed: int
	var planted := false
	var falling := false
	var muzzle := false

class Flash:
	var pos: Vector3
	var normal: Vector3
	var spell: String
	var radius: float
	var life: float
	var age := 0.0
	var field := false
	var bolt := PackedVector3Array()

var _player: Player
var _point_left := 0.0
var _point_play := -1
var _actors: Actors
var _sync: Sync
var _self_id: int
var _period: float
var _flights: Dictionary[int, Flight] = {}
var _tails: Dictionary[int, int] = {}
var _expired: Array[int] = []
var _flashes: Array[Flash] = []
var _looks := {}
var _own_chain: Array = []
var _own := {}
var _rng := RandomNumberGenerator.new()
var _batches: Array[MultiMesh] = []
var _used := PackedInt32Array([0, 0, 0, 0, 0])
var _budget := 0
var _window := 0.0
var _built := 0


static func accepts(e: Dictionary) -> bool:
	var kind := int(e.kind)
	if kind == Sync.Event.EFFECT_END:
		return true
	if kind != Sync.Event.EFFECT_START and kind != Sync.Event.CAST and kind != Sync.Event.DAMAGE:
		return false
	var skill := int(e.get("effect", e.get("skill", -1)))
	return skill >= Sync.SWORD and skill < Sync.ATTACK_FIST


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_batches.resize(5)
	set_process(false)


# 旁人的短码按组给出首槽、外形、神通和可见修饰。只在模型变化时展开，避免万剑逐枚编链。
func _decode(code: String) -> Dictionary:
	var groups := {}
	for part in code.split(".", false):
		if part.length() < 3:
			continue
		var slot := int(part[0])
		var art := int(part[2])
		var mods := []
		for i in range(3, part.length()):
			var index := part.unicode_at(i) - 65
			if index >= 0 and index < Defs.MOD_ALL.size():
				mods.append(Defs.MOD_ALL[index])
		var spec := Defs.spec_of("ice" if part[1] == "i" else "sword", mods)
		if art > 0 and art <= Arts.ORDER.size():
			Arts.apply(spec, Arts.ORDER[art - 1])
		if not groups.has(slot):
			groups[slot] = []
		groups[slot].append(spec)
	return groups


func _spec(p: Flight) -> Dictionary:
	var groups: Dictionary
	if p.source == _self_id:
		var confirmed := Profile.remote_fajue()
		var count := Defs.slots_of(Profile.realm())
		var chain: Array = confirmed.get("chain", [])
		if chain.is_empty():
			chain = Defs.default_chain(count)
		elif chain.size() > count:
			chain = chain.slice(0, count)
		if _own_chain != chain:
			_own_chain = chain.duplicate()
			_own.clear()
			for u: Dictionary in Rules.new().compile(chain).units:
				_own[u.slots[0]] = u.groups
		groups = _own
	else:
		if not is_instance_valid(_actors):
			return {}
		var row: Dictionary = _actors.fajue_looks.get(p.source, {})
		if row.is_empty() or not _sync.matches_birth(p.source, int(row.incarnation)):
			return {}
		if not _looks.has(p.source) or _looks[p.source].code != row.fj:
			_looks[p.source] = {"code": row.fj, "groups": _decode(row.fj)}
		groups = _looks[p.source].groups
	var list: Array = groups.get(p.slot, [])
	var group := (p.seed >> 7) & 31
	return list[group] if group < list.size() else {}


func receive(e: Dictionary, player: Player, local_id: int, actors: Actors, sync: Sync, period: float) -> bool:
	_player = player
	_self_id = local_id
	_actors = actors
	_sync = sync
	_period = period
	var id := int(e.id)
	if int(e.kind) == Sync.Event.CAST:
		if id != local_id or e.get("ok") != true or player.dead or player.is_downed() or player.room_forced:
			return false
		# 空战由主界面收势。地面只借演武台的指诀，保持行走，换姿或受击时立即让出上身。
		if player.st == Player.St.GROUND:
			player.melee.rig.play("f_point")
			_point_play = player.melee.rig.play_n
			_point_left = 0.3
			set_process(true)
		return player.st == Player.St.AIR
	if int(e.kind) == Sync.Event.DAMAGE:
		# 穿透和环身命中不一定收弹。只按回执给出的受击者画火星，不从场景找目标。
		var body: Node3D = actors._nodes.get(id) if is_instance_valid(actors) else null
		if is_instance_valid(body) and body.global_position.distance_squared_to(player.global_position) < 3600.0:
			var last: Flight = _flights.get(_tails.get(int(e.source), -1))
			var spell := str(last.spec.get("spell", "sword")) if last != null else "sword"
			_flash(body.global_position + Vector3.UP, Vector3.UP, spell, 0.65, 0.14)
		return false
	var p: Flight = _flights.get(id)
	if int(e.kind) == Sync.Event.EFFECT_END:
		# 重开同槽可能跨同步帧，短暂保留锚点，真正结束只收一次。
		if p != null:
			p.ending = 0.0
		return false
	var seed := int(e.seed)
	var source := int(e.source)
	var slot := int(e.effect) - Sync.SWORD
	var fresh := p == null or p.seed != seed or p.source != source or p.slot != slot
	if fresh:
		if p != null:
			_retire(p)
		if _flights.size() >= (64 if Vfx.lite else 128):
			return false
		p = Flight.new()
		p.source = source
		p.id = id
		p.seed = seed
		p.slot = slot
		p.spec = _spec(p)
		p.prev = _tails.get(source, -1)
		if _flights.has(p.prev):
			p.prev_seed = _flights[p.prev].seed
		_tails[source] = id
		_flights[id] = p
	elif int(e.tick) < p.tick:
		return false
	p.tick = int(e.tick)
	p.anchor = Motion.nearest(Vector3(e.x, e.y, e.z), player.global_position, period)
	p.dir = Vector3(e.dx, e.dy, e.dz).normalized()
	p.speed = float(e.speed)
	p.ending = -1.0
	p.since = 0.0
	if fresh or p.speed <= 0.0 or p.pos.distance_squared_to(p.anchor) > 25.0:
		p.pos = p.anchor
	if not p.spec.is_empty():
		if int(p.spec.sky) > 0 and p.dir.y < -0.5 and p.speed > 0.0 and not p.falling:
			p.falling = true
			_flash(p.anchor, Vector3.DOWN, p.spec.spell, 1.6, 0.32)
		if not fresh and p.speed == 0.0 and int(p.spec.boomer) > 0 and int(p.spec.sky) == 0 and p.age > 0.1:
			_plant(p)
	set_process(true)
	return false


func _plant(p: Flight) -> void:
	var s := p.spec
	if p.planted or int(s.linger) == 0:
		return
	p.planted = true
	var ext := float(s.extend)
	var life := float(s.get("field_life", minf(Field.LIFE * float(s.linger), 9.0))) * pow(1.6, ext)
	var r := 2.7 * sqrt(float(s.scale)) * (1.0 + 0.12 * (float(s.linger) - 1.0)) * float(s.get("field_k", 1.0)) * pow(1.2, ext)
	_flash(p.anchor + Vector3.UP * 0.09, Vector3.UP, s.spell, r, life, true)


func _retire(p: Flight) -> void:
	_flights.erase(p.id)
	if _tails.get(p.source, -1) == p.id:
		_tails.erase(p.source)
	if p.spec.is_empty() or p.ending < 0.0 or not is_instance_valid(_player):
		return
	var s := p.spec
	# 接回和离开视野都不能在玩家脚下凭空引雷。落地只认服务端停下的末点。
	if p.speed == 0.0 and (int(s.boomer) == 0 or int(s.sky) > 0):
		_plant(p)
		if int(s.thunder) > 0:
			var radius := 2.4 * (1.0 + 0.25 * (float(s.thunder) - 1.0)) * pow(1.3, float(s.extend))
			_flash(p.anchor, Vector3.UP, s.spell, radius, Bolt.LIFE, false, p.seed)
	var width := sqrt(float(s.scale))
	if int(s.sky) > 0:
		width *= 2.5 * pow(1.3, float(s.extend))
	elif int(s.burst) > 0:
		width *= 3.9 * (1.0 + 0.35 * (float(s.burst) - 1.0))
	_flash(p.pos, Vector3.UP if int(s.sky) else -p.dir, s.spell, width, 0.24)
	if s.get("shatter_hit", false):
		_flash(p.pos, Vector3.UP, "ice", 4.2, 0.28)


func _flash(pos: Vector3, normal: Vector3, spell: String, radius: float, life: float, field := false, seed_value := -1) -> void:
	if not Fx.ok() or _flashes.size() >= (24 if Vfx.lite else 48) or pos.distance_squared_to(_player.global_position) > 14400.0:
		return
	if _window <= 0.0:
		_window = 0.1
		_budget = 10 if Vfx.lite else 20
	if _budget <= 0:
		return
	_budget -= 1
	var flash := Flash.new()
	flash.pos = pos
	flash.normal = normal
	flash.spell = spell
	flash.radius = radius
	flash.life = life
	flash.field = field
	if seed_value >= 0:
		_rng.seed = seed_value
		flash.bolt = Bolt.jag(pos + Vector3.UP * 13.0, pos, 0.12, 3 if Vfx.lite else 4, _rng)
	_flashes.append(flash)
	set_process(true)


# 两种本体、两种阵纹和共用光线。每帧至多首次建两批，之后只写可见实例。
func _put(kind: int, xf: Transform3D, color := Color.WHITE) -> void:
	var mm := _batches[kind]
	if mm == null:
		if _built >= 2:
			return
		_built += 1
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = kind == 4
		mm.instance_count = (128 if Vfx.lite else 256) if kind != 4 else (256 if Vfx.lite else 512)
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == 4:
			mm.mesh = Vfx.streak_mesh()
		else:
			var spell := "ice" if kind % 2 else "sword"
			var sample := Fx.body(spell) if kind < 2 else Fx.rune(Vector3.ZERO, Vector3.UP, 1.0, spell, {"fill": 0.34})
			mm.mesh = sample.mesh
			node.material_override = sample.material_override
			sample.free()
		node.multimesh = mm
		add_child(node)
		_batches[kind] = mm
	var n := _used[kind]
	if n >= mm.instance_count:
		return
	mm.set_instance_transform(n, xf)
	if kind == 4:
		mm.set_instance_color(n, color)
	_used[kind] += 1


func _line(a: Vector3, b: Vector3, color: Color, width: float) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var basis := Basis(Quaternion(Vector3.UP, d.normalized())).scaled_local(Vector3(width, d.length(), width))
	_put(4, Transform3D(basis, (a + b) * 0.5), color)


func _draw_flash(q: Flash) -> void:
	var pos := Motion.nearest(q.pos, _player.global_position, _period)
	var open := minf(q.age / 0.16, 1.0) * minf((q.life - q.age) / 0.1, 1.0)
	var r := q.radius * open
	var ice := q.spell == "ice"
	var rune := Fx.face_basis(q.normal) * Basis(Vector3.BACK, q.age)
	_put(3 if ice else 2, Transform3D(rune.scaled(Vector3.ONE * r * 2.0), pos))
	if q.field:
		var count := 5 if Vfx.lite else 9
		for i in count:
			var ray := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			var offset := ray * r * sqrt(float(i) / count) * 0.85
			var k := open * (0.8 + 0.12 * sin(q.age * TAU / Field.TICK + i))
			var dir := (Vector3.UP + ray * 0.28).normalized() * (1.0 if ice else -1.0)
			var b := Basis.looking_at(dir, Vector3.FORWARD).scaled(Vector3.ONE * k)
			_put(1 if ice else 0, Transform3D(b, pos + offset + Vector3.UP * k * 0.52))
	elif not q.bolt.is_empty():
		var last := mini(q.bolt.size() - 1, ceili(q.age / Bolt.LEAD * (q.bolt.size() - 1)))
		var shift := pos - q.pos
		for i in last:
			_line(q.bolt[i] + shift, q.bolt[i + 1] + shift, Bolt.GLOW, 4.0 * open)
			_line(q.bolt[i] + shift, q.bolt[i + 1] + shift, Bolt.CORE, 1.7 * open)
	else:
		for i in (4 if Vfx.lite else 8):
			var ray := rune * Vector3.RIGHT.rotated(Vector3.BACK, i * 2.4)
			_line(pos + ray * r * 0.6, pos + ray * r * 1.45, Fx.GOLD if not ice else Bolt.CORE, 1.3)


func _flight(p: Flight, dt: float) -> void:
	# 模型比弹道慢一档，首包缺席时等到同代模型出现，已起飞的弹不随换装变形。
	if p.spec.is_empty() and p.age <= 0.6:
		p.spec = _spec(p)
	if p.spec.is_empty():
		return
	var s := p.spec
	var ice: bool = s.spell == "ice"
	var idx := (p.seed >> 1) & 63
	var dir := p.dir
	var at := p.anchor + dir * p.speed * p.since
	var orbit := int(s.orbit) > 0 and p.speed == 0.0 and p.ending < 0.0
	if orbit:
		var owner: Node3D = _player if p.source == _self_id else _actors._nodes.get(p.source) if is_instance_valid(_actors) else null
		if is_instance_valid(owner):
			var angle := TAU * (float(idx) / float(s.count) + p.age * float(s.get("orbit_turns", 1.6)))
			var radius := (2.4 + 0.5 * (float(s.scale) - 1.0)) * smoothstep(0.0, 0.22, p.age)
			at = owner.global_position + Vector3(cos(angle) * radius, 1.05 + 0.22 * sin(2.0 * angle + idx), sin(angle) * radius)
			dir = Vector3(-sin(angle), 0.0, cos(angle))
	at = Motion.nearest(at, _player.global_position, _period)
	p.pos = Motion.nearest(p.pos, at, _period)
	if p.ending < 0.0:
		p.pos = at if orbit else (p.pos + dir * p.speed * dt).lerp(at, minf(1.0, dt * 18.0))
	if p.pos.distance_squared_to(_player.global_position) > 22500.0:
		return
	if not p.muzzle:
		p.muzzle = true
		# 恢复时只续画已在飞的弹，不在远处补播本人肩头的起手。
		if idx == 0 and (p.source != _self_id or p.anchor.distance_squared_to(_player.global_position) < 16.0):
			_flash(p.anchor, -dir, s.spell, 1.3 if s.has("art") else 0.68, 0.22)
	var k := Proj.vis_scale(float(s.scale)) * float(Fx.BODY_K[s.spell])
	if s.get("array", false):
		k *= ArrayRig.BLADE_K
	k *= lerpf(0.35, 1.0, smoothstep(0.0, 0.12 + 0.2 * float(s.giant), p.age))
	var b := Basis.looking_at(dir, Vector3.FORWARD if absf(dir.y) > 0.92 else Vector3.UP)
	if int(s.boomer) > 0 and int(s.sky) == 0 and not orbit:
		b = Basis(Vector3.UP, p.age * 23.0) * Basis(Vector3.RIGHT, 0.18)
	else:
		b *= Basis(Vector3.BACK, p.age * (7.5 if ice else 5.0))
	_put(1 if ice else 0, Transform3D(b.scaled(Vector3.ONE * k), p.pos))
	if s.has("companion"):
		for signum in [-1.0, 1.0]:
			_put(1, Transform3D(b.scaled(Vector3.ONE * 0.8), p.pos + b.x * float(signum) * 0.48))
	var col: Color = Defs.SPELLS[s.spell].hi
	if int(s.flame) > 0:
		col = Color.ORANGE_RED
	elif int(s.venom) > 0:
		col = Color.GREEN_YELLOW
	elif int(s.rime) > 0:
		col = Color.SKY_BLUE
	elif s.has("art") or int(s.focus) > 0:
		col = Fx.GOLD
	if p.speed > 0.0 or orbit:
		_line(p.pos, p.pos - dir * (2.4 + minf(p.speed * 0.035, 3.0)), col, k * 1.5)
	if int(s.thread) > 0 and _flights.has(p.prev):
		var prev := _flights[p.prev]
		var len := p.pos.distance_to(prev.pos)
		if prev.seed != p.prev_seed or prev.source != p.source or len >= Link.MAX_LEN:
			p.prev = -1
		elif len > 0.4:
			_line(p.pos, prev.pos, col, 1.8 + 0.4 * sin(p.age * 26.0))


func _process(dt: float) -> void:
	_built = 0
	if _point_left > 0.0:
		if is_instance_valid(_player) and _player.st == Player.St.GROUND and _player.melee.rig.play_n == _point_play:
			# 仅补本帧权重，后续仍由原骨架朝自己的目标权重混回。
			_player.melee.rig.w_up = maxf(_player.melee.rig.w_up, minf(1.0, _point_left * 12.0))
			_point_left -= dt
		else:
			_point_left = 0.0
	_window -= dt
	_used.fill(0)
	var draw := is_instance_valid(_player) and Fx.ok()
	# 不在每帧复制弹表，退役统一放在遍历之后。
	for key in _flights:
		var p := _flights[key]
		p.age += dt
		p.since += dt
		if p.ending >= 0.0:
			p.ending += dt
		if p.ending >= 0.075 or p.age > 9.5:
			_expired.append(p.id)
		elif draw:
			_flight(p, dt)
	for id in _expired:
		_retire(_flights[id])
	_expired.clear()
	for i in range(_flashes.size() - 1, -1, -1):
		var q := _flashes[i]
		q.age += dt
		if q.age >= q.life:
			_flashes.remove_at(i)
		elif draw:
			_draw_flash(q)
	for i in _batches.size():
		if _batches[i] != null:
			_batches[i].visible_instance_count = _used[i]
	if _point_left <= 0.0 and _flights.is_empty() and _flashes.is_empty():
		_window = 0.0
		set_process(false)
