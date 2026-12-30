extends SceneTree
## 以作者生成器独立重建桥面，防止烘焙和回放互相引用旧数据而漏掉原洞、条带或顶点漂移。
## --pf157-bake=<绝对输出路径> 生成只读缓存，常规运行只检查，不修改内容包。

const View := preload("res://scripts/net_v2/sf_terrain_view.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const Pack := preload("res://scripts/content/level_pack.gd")
const ORIGINAL_SHA := "f1941a7d75373f68ca213000bde58f7df59c67aea87864a39284f2babad14368"

var _version := ""
var _bad := 0
var _checks := 0
var _original: Array = []
var _mesh_sha: Array[String] = []
var _boxes: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_bad += 1
		printerr("PF157 FAIL ", reason)


func _sha(buf: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(buf)
	return ctx.finish().hex_encode()


func _surfaces(c: Dictionary) -> Array:
	# 保留引擎实际存储的顶点、索引和属性。先解法线再编码会产生二次舍入。
	var out: Array = []
	for mesh: ArrayMesh in [c.cmesh, c.rim.mesh, c.top.mesh]:
		var surfaces: Array = mesh.get("_surfaces")
		var copy := ArrayMesh.new()
		copy.set("_surfaces", surfaces)
		_check(copy.get_surface_count() == 1 and var_to_bytes(copy.surface_get_arrays(0)) == var_to_bytes(mesh.surface_get_arrays(0)), "静态网格解码不一致")
		out.append(surfaces)
	return out


func _bake(scene: Node3D) -> PackedByteArray:
	var deck := Deck.new()
	scene.add_child(deck)
	deck.setup(scene, true)
	_check(deck.ready_ok and deck.ns * Deck.NU == 95, "原桥尺寸")
	if _bad:
		deck.free()
		return PackedByteArray()
	var rows: Array = []
	var body := PackedByteArray()
	for i in 95:
		deck.prep_step()
		var cell: Dictionary = deck.cells[i]
		var strips := deck._strips(cell)
		# 盒端与中点的高度必须同原桥逐位一致，不能让两端相同的新版代码互相证明。
		for strip: Array in strips:
			for s: float in [deck.s0 + strip[0], deck.s0 + strip[1], deck.s0 + (strip[0] + strip[1]) * 0.5]:
				var point: Vector3 = deck.bridge.call("at_s", s)[0]
				_check(deck.deck_y(s) == point.y, "碰撞条与桥面中心线高度不同")
		var block := PackedByteArray()
		if not cell.void:
			var geometry := var_to_bytes(_surfaces(cell))
			_mesh_sha.append(_sha(geometry))
			block = geometry.compress(FileAccess.COMPRESSION_GZIP)
		else:
			_mesh_sha.append("")
		# 各格摘要放在受校验的头里，不为一次受击同步读取整座桥的压缩网格。
		rows.append([cell.poly, cell.mid, cell.void, strips, block.size(), _sha(block) if not block.is_empty() else ""])
		body.append_array(block)
	_original = rows
	var pixels := deck._map_pixels.get_data()
	_check(_sha(pixels) == ORIGINAL_SHA, "原桥块号图与 PF113b 不同")
	# 头和各格都是独立的 gzip 成员，开战只读头，显示哪个断口才解哪格。
	var signature := [1, deck.ns, Deck.NU, Deck.PX, deck.s0, deck.s1, deck.hw, deck.rw, deck.td,
			deck.bridge.get("deck"), deck.bridge.get("deck_s"), deck.bridge.get("holes")]
	var header := var_to_bytes([signature, pixels, rows]).compress(FileAccess.COMPRESSION_GZIP)
	var size := header.size()
	print("PF157 header_sha256=", _sha(header))
	header.append_array(body)
	print("PF157 bake header=", size, " bytes=", header.size(), " sha256=", _sha(header), " active=", deck.total)
	deck.free()
	return header


# 按真实房间入口推进。耗时只含一次接收或一次预警调度，不把自检哈希和结果扫描塞进计时。
func _phase(view: View, tick: int, phase: String, changes := []) -> int:
	var packet := {"recoveryId": 1, "tick": tick, "sf": {
		"revision": tick, "armed": phase == "OPEN", "changes": changes, "dead": [], "hidden": [], "round": 1,
		"timeline": {"tick": tick, "mapVersion": _version, "phase": phase}}}
	var start := Time.get_ticks_usec()
	view.receive(packet)
	return Time.get_ticks_usec() - start


func _verify_rows(deck: Deck, steps: int) -> void:
	var ready := 0
	var pending := 0
	var strips := 0
	for i in deck.cells.size():
		var c: Dictionary = deck.cells[i]
		var original: Array = _original[i]
		_check(c.i * Deck.NU + c.j == i and c.poly == original[0] and c.mid == original[1] and c.void == original[2], "编号或原洞偏移")
		if c.void:
			_check(c.node == null and c.boxes.is_empty(), "原洞长出桥板")
			continue
		_check(c.node != null and c.strips == original[3] and c.boxes.size() == c.strips.size(), "斜条或格节点不符")
		strips += c.boxes.size()
		if c.top != null:
			ready += 1
		if c.has("block"):
			pending += 1
		_check((c.top != null) == (i < steps) and c.has("block") == (i >= steps), "开战同步补造断口或未命中缓存")
	print("PF157 cells steps=", steps, " meshes=", ready, " pending=", pending, " strips=", strips)
	_check(ready + pending == 88 and strips > 0, "可塌格数")


func _check_meshes(deck: Deck) -> void:
	for i in deck.cells.size():
		var cell: Dictionary = deck.cells[i]
		if cell.void:
			continue
		_check(cell.top != null and not cell.has("block") and cell.node.visible and cell.top.visible, "断口未即帧显示")
		_check(_sha(var_to_bytes(_surfaces(cell))) == _mesh_sha[i], "断口、顶面或裂纹变化")


func _replay(scene: Node3D, steps: int) -> void:
	var view := View.new()
	scene.add_child(view)
	view.setup(scene, _version)
	view.reset(1)
	var data: Object = scene.get("data")
	var old_x: PackedFloat32Array = data.get("bhx").duplicate()
	var old_z: PackedFloat32Array = data.get("bhz").duplicate()
	var warn := _phase(view, 1, "WARN") if steps > 0 else 0
	var times: Array[int] = []
	var tail := 0
	for i in steps:
		var start := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		var dt := Time.get_ticks_usec() - start
		if i == 95:
			tail = dt
		else:
			times.append(dt)
		_check(view._deck._built == (i + 1 if i < 95 else -1), "预警进度变化")
	_check(data.get("bhx") == old_x and data.get("bhz") == old_z, "预警提前换盒")
	var arm := _phase(view, 2, "OPEN")
	var deck := view._deck
	_check(deck.armed and deck._built == -1 and deck._map != null and deck._map_pixels == null and deck.cells.size() == 95, "开战未就绪")
	_verify_rows(deck, steps)
	# 逐字段对比原有 95 步生成的实际斜顶盒，覆盖半宽、角度和两端顶高。
	var added: Array = []
	for key: String in ["bx", "bz", "bhx", "bhz", "by0", "by1a", "by1b", "bc", "bs"]:
		added.append((data.get(key) as PackedFloat32Array).slice(old_x.size()))
	if _boxes.is_empty():
		_boxes = added
	_check(added == _boxes, "承重盒或排列变化")
	var id := deck.up_cells()[-1]
	var box := int(deck.cells[id].boxes[0])
	var crack := _phase(view, 3, "OPEN", [{"id": id, "state": "crack", "fallTick": 5, "push": 1.0}])
	view._process(1.0)
	_check(deck.cells[id].st == Deck.CRACK and data.get("bhx")[box] > 0, "裂纹倒计时越权")
	var hit := _phase(view, 5, "OPEN", [{"id": id, "state": "fall", "push": 1.0}])
	_check(deck.cells[id].st == Deck.FALL and deck.cells[id].node.visible and data.get("bhx")[box] < 0, "段伤未当帧拆盒")
	# 单次坠落只暴露四邻断面，不得把整块顶面一并显出。
	var center: Dictionary = deck.cells[id]
	for neighbor: Dictionary in deck.cells:
		if neighbor.void or neighbor == center:
			continue
		var adjacent := absi(int(neighbor.i) - int(center.i)) + absi(int(neighbor.j) - int(center.j)) == 1
		_check(neighbor.node.visible == adjacent and (not adjacent or not neighbor.top.visible), "四邻断面错误")
	var many: Array = []
	for k in deck.up_cells():
		many.append({"id": k, "state": "fall", "push": 2.0})
	var burst := _phase(view, 6, "OPEN", many)
	_check(deck.fallen == 88 and not deck._end_rims.is_empty(), "集中坠落或桥段两端缺口")
	_check_meshes(deck)
	var cool := _phase(view, 7, "COOL")
	_check(not deck.armed and data.get("bhx").slice(0, old_x.size()) == old_x and data.get("bhz").slice(0, old_z.size()) == old_z, "原桥未复原")
	var count := int(data.call("box_count"))
	var texture := deck._map
	var retry := _phase(view, 8, "OPEN", [{"id": id, "state": "gone"}])
	_check(deck.armed and deck._map == texture and data.call("box_count") == count and deck.cells[id].st == Deck.GONE and not deck._end_rims.is_empty(), "再开战重复登记、断口丢失或已沉没块复活")
	_phase(view, 9, "COOL")
	var held: WeakRef = weakref(deck)
	view.free()
	_check(held.get_ref() == null, "离场仍持有桥面")
	times.sort()
	var prep_max: int = times.max() if not times.is_empty() else 0
	var prep95 := times[ceili(times.size() * 0.95) - 1] if not times.is_empty() else 0
	print("PF157 us steps=", steps, " warn=", warn, " prep95=", prep95, " prep_max=", prep_max, " tail=", tail,
			" arm=", arm, " crack=", crack, " hit=", hit, " burst87=", burst, " cool=", cool, " retry=", retry,
			" peak=", [warn, prep_max, tail, arm, crack, hit, burst, cool, retry].max())


func _late_join(scene: Node3D) -> void:
	# 极端压力用首包同时开战和 88 格坠落，单独计时，不用两次接收的较小峰值代替。
	var view := View.new()
	scene.add_child(view)
	view.setup(scene, _version)
	view.reset(1)
	var changes: Array = []
	for i in _original.size():
		if not _original[i][2]:
			changes.append({"id": i, "state": "fall", "push": 1.0})
	var elapsed := _phase(view, 1, "OPEN", changes)
	var deck := view._deck
	_check(deck.armed and deck.fallen == 88 and deck.up_cells().is_empty(), "首包同帧开战和全桥段伤")
	_check_meshes(deck)
	print("PF157 us join_open_fall88=", elapsed)
	_phase(view, 2, "COOL")
	_check(deck._blocks == null and not deck.armed, "复原时仍持有文件")
	view.free()


func _faults(scene: Node3D, path: String) -> void:
	var deck := Deck.new()
	scene.add_child(deck)
	deck.setup(scene, true)
	deck.prep_step()
	# 构造错桥线与缺包，不改正式资源。失败前必须连预警中的半张图都不碰。
	var partial := deck._map_pixels.get_data()
	deck.td += 1.0
	_check(not deck._read_cells(path), "异版桥缓存被接受")
	deck.td -= 1.0
	_check(not deck._read_cells("") and deck.cells.size() == 1 and deck._map_pixels.get_data() == partial, "坏包覆盖预警进度")
	deck._open_early("")
	_check(_sha(deck._map_pixels.get_data()) == ORIGINAL_SHA, "缺包恢复块号图错误")
	deck.arm()
	_check(deck.up_cells().size() == 88 and deck.cells[94].top == null, "降级集中造网格")
	deck.restore()
	deck.free()
	deck = Deck.new()
	scene.add_child(deck)
	deck.setup(scene, true)
	deck.arm()
	var i := deck.up_cells()[0]
	var cell: Dictionary = deck.cells[i]
	if cell.has("block"):
		cell.block[2] = "损坏"
		_check(deck._read_mesh(cell.block).is_empty(), "错误网格摘要未被拒绝")
		deck._ensure_mesh(cell)
		_check(_sha(var_to_bytes(_surfaces(cell))) == _mesh_sha[i], "按格恢复顶点不一致")
	else:
		_check(false, "缓存未生效")
	deck.restore()
	deck.free()


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	_version = str(content.call("get_desc", "map_sfgate").map_version)
	var scene := Node3D.new()
	root.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	scene.set_process(false)
	scene.set_physics_process(false)
	var data := Pack.prepare(content, "map_sfgate")
	scene.set("data", data)
	var bridge := Bridge.new()
	scene.add_child(bridge)
	scene.set("bridge", bridge)
	bridge.mobile = true
	bridge.build(data)
	var bytes := _bake(scene)
	var baking := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf157-bake=") and not _bad:
			baking = true
			var path := arg.trim_prefix("--pf157-bake=")
			var file := FileAccess.open(path, FileAccess.WRITE)
			_check(file != null, "打开输出文件")
			if file != null:
				_check(file.store_buffer(bytes), "写缓存")
				file.close()
				_check(FileAccess.get_file_as_bytes(path) == bytes, "回读缓存")
	if not baking and not _bad:
		var source := Deck.SfData.file_path("deck_cells.bin.gz")
		_check(FileAccess.get_file_as_bytes(source) == bytes, "缓存与当前作者算法不一致")
		# 先跑满步作为实际承重盒对照。95 步尚欠上传，96 步已上传。
		for steps in [96, 0, 1, 41, 95]:
			_replay(scene, steps)
		_late_join(scene)
		_faults(scene, source)
	scene.free()
	content.call("release", "map_sfgate")
	print("PF157 ", _version, " checks=", _checks, " errors=", _bad)
	quit(0 if _bad == 0 else 1)
