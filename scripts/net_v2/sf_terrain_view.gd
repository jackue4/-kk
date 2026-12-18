extends Node
## 房间下发完整的非完整块及道具状态。断线补发和普通修订共用同一路径，客户端不运行导演或连锁破坏。

const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const STEP := 0.05
var _scene: Node3D
var _version := ""
var _rid := 0
var _tick := -1
var _round := -1
var _revision := -1
var _deck: Deck
var _mask: Image
var _texture: ImageTexture
var _hidden := {}
var _falling: Array[Dictionary] = []
var _rising: Array[Dictionary] = []


func setup(scene: Node3D, version: String) -> void:
	_scene = scene
	_version = version
	set_process(false)


func reset(rid: int) -> void:
	# 原席断线时保留最后一帧地形；恢复的全量包必须属于新轮，旧包不能复活已塌的桥。
	_rid = rid
	_tick = -1


func receive(packet: Dictionary) -> void:
	var tick := int(packet.get("tick", -1))
	if _rid <= 0 or int(packet.get("recoveryId", 0)) != _rid or tick <= _tick:
		return
	var state: Dictionary = packet.sf
	if state.timeline.mapVersion != _version or int(state.timeline.tick) != tick:
		return
	_tick = tick
	# 提前分帧准备桥块，直接在活动中入场则使用作者已有的同步补齐流程。
	if _deck == null and (state.timeline.phase == "WARN" or state.armed):
		_bind_mask()
		_deck = Deck.new()
		add_child(_deck)
		_deck.setup(_scene, true)
		_deck.set_process(false)
		set_process(true)
	if int(state.revision) <= _revision:
		return
	_revision = int(state.revision)
	if _deck != null and _deck.armed and (not state.armed or int(state.round) != _round):
		_falling.clear()
		_rising.clear()
		_deck.restore()
	_round = int(state.round)
	if state.armed:
		_deck.arm()
		_apply_cells(state.changes)
	_apply_props(state.dead, state.hidden)


func _process(dt: float) -> void:
	if _deck._built >= 0:
		_deck.prep_step()
	# 落水是纯演出。禁用作者的自动倒计时，破裂、移走承重盒和浮台可站均须收到权威修订。
	for i in range(_falling.size() - 1, -1, -1):
		var cell := _falling[i]
		if int(cell.st) == Deck.FALL:
			_deck._tick_fall(cell, dt)
		else:
			_falling.remove_at(i)
	# 只插值到落稳前一刻，即使下一包延迟，浮台也不能提前变成可站脚面。
	for i in range(_rising.size() - 1, -1, -1):
		var cell := _rising[i]
		var left := float(cell.len) * 0.999 - float(cell.t)
		if left > 0.00001:
			_deck._tick_float(cell, minf(dt, left))
		else:
			_rising.remove_at(i)
	if _falling.is_empty() and _rising.is_empty() and _deck._built < 0:
		set_process(false)


func _apply_cells(changes: Array) -> void:
	for row: Dictionary in changes:
		var id := int(row.id)
		if id < 0 or id >= _deck.cells.size():
			continue
		var cell: Dictionary = _deck.cells[id]
		if row.state == "crack":
			_deck.break_cells([id], maxf(STEP, (int(row.fallTick) - _tick) * STEP), row.push)
			continue
		if int(cell.st) < Deck.FALL:
			# 迟到的整桥基线直接隐去已沉入水中的块，避免重放整场的落水音效。
			if row.state == "fall":
				cell.push = row.push
				_deck._fall(id)
				_falling.append(cell)
				set_process(true)
			else:
				_deck._drop_extras(cell)
				for box: int in cell.boxes:
					_deck.data.call("kill_box", box)
				_deck._st_img.set_pixel(id + 1, 0, Color.RED)
				cell.st = Deck.GONE
				_deck.fallen += 1
		if row.state == "gone":
			cell.st = Deck.GONE
			cell.node.visible = false
		elif row.state == "float":
			# 房间给的是绝对高度。只有落稳的包才允许作者脚本登记浮台脚底。
			var duration := maxf(STEP, (int(row.end) - int(row.since)) * STEP)
			var new_float := int(cell.st) != Deck.FLOAT
			_deck.float_up(id, row.s, row.u, float(row.y) - _deck.deck_y(row.s), duration, row.yaw)
			if row.settled:
				_deck._tick_float(cell, duration)
			elif new_float:
				_deck._tick_float(cell, clampf((_tick - int(row.since)) * STEP, 0.0, duration * 0.99))
				_rising.append(cell)
				set_process(true)
	_deck._st_tex.update(_deck._st_img)
	_deck._rims()


func _bind_mask() -> void:
	if _mask != null:
		return
	# 沿用原材质中按组件号查询的纹理布局，不创建本地血量或连锁爆炸对象。
	var wreck: Node = _scene.get("bridge").get("wreck")
	var count := (wreck.get("brk") as Array).size()
	_mask = Image.create(256, 1 + (count >> 8), false, Image.FORMAT_R8)
	_mask.fill(Color.BLACK)
	_texture = ImageTexture.create_from_image(_mask)
	for mat: ShaderMaterial in wreck.get("brk_mats"):
		mat.set_shader_parameter("dkb_dead", _texture)
		mat.set_shader_parameter("dkb_on", true)


func _apply_props(dead: Array, hidden: Array) -> void:
	if dead.is_empty() and _mask == null and hidden.is_empty():
		return
	_bind_mask()
	_mask.fill(Color.BLACK)
	for part in dead:
		var id := int(part)
		_mask.set_pixel(id & 255, id >> 8, Color.RED)
	_texture.update(_mask)
	# 复原范围按组件和盒中心分别裁决，不能由组件号猜测哪些盒子应该重新可站。
	var data: RefCounted = _scene.get("data")
	var x: PackedFloat32Array = data.get("bhx")
	var z: PackedFloat32Array = data.get("bhz")
	for box: int in _hidden:
		var size: Vector2 = _hidden[box]
		x[box] = size.x
		z[box] = size.y
	_hidden.clear()
	for value in hidden:
		var box := int(value)
		_hidden[box] = Vector2(x[box], z[box])
		x[box] = -1.0
		z[box] = -1.0
	data.set("bhx", x)
	data.set("bhz", z)
