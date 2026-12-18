extends SceneTree
## 实图测试，走已有内容包和本房分片入口。不直接改楼高或房间切面，确保本地特效不能抢判。

const Tower := preload("res://scripts/tokyo_tower/tt_level.gd")
const TowerDamage := preload("res://scripts/net_v2/tokyo_damage.gd")
const Damage := preload("res://scripts/net_v2/damage.gd")
const Ver := preload("res://scripts/net_v2/map_geometry_versions.gd")
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, why: String) -> void:
	if not value:
		bad += 1
		printerr("东京战损错误 ", why)


func _cut(b: int, base: float) -> PackedByteArray:
	# 导演没有先炸楼时，第一条即可为精确截断。
	var data := PackedByteArray()
	data.resize(8)
	data[0] = 5 | 32
	data.encode_u32(1, 1)
	data.encode_u16(5, b)
	data.encode_s8(7, floori(base / 8.0))
	return data


func _full(round_id: int, generation: int, tick: int, raw: PackedByteArray) -> Dictionary:
	return {"mapVersion": Ver.TOKYO_MAP, "geometryVersion": Ver.TOKYO_GEOMETRY, "recoveryId": round_id,
			"roomSeed": 17, "base": tick, "previous": 0, "tick": tick, "generation": generation,
			"full": true, "part": 0, "count": 1, "lastSeq": 1 if raw.size() else 0,
			"data": Marshalls.raw_to_base64(raw) if raw.size() else ""}


func _run() -> void:
	# 直接读取工程地形不会装载版本描述，测试也必须先走正式内容门。
	var content := root.get_node("Content")
	content.call("ensure", "map_tokyo_tower")
	if not await content.call("wait_ready", "map_tokyo_tower"):
		quit(1)
		return
	var lv := Tower.new()
	lv.room_candidate = true
	root.add_child(lv)
	lv.activate_view(null, null)
	var v := TowerDamage.new()
	lv.add_child(v)
	if not v.reset(1, 1):
		printerr("缺同版东京楼况")
		quit(1)
		return
	var ring := lv.dk_ring()
	var a: Dictionary = ring[0]
	var b: Dictionary = ring[1]
	var x := (float(a.x0) + float(a.x1)) * 0.5
	var z := (float(a.z0) + float(a.z1)) * 0.5
	var roof := lv.floor_at(x, z)
	var raw := _cut(1, float(a.base))
	var start := _full(1, 0, 2, raw)
	_check(not lv.dx_city_blast(Vector3(x, roof, z), 6.0, 2.0, Vector3.DOWN), "本机拆楼")
	for key: String in ["mapVersion", "geometryVersion", "generation"]:
		var wrong := start.duplicate()
		wrong.erase(key)
		_check(not v.receive(wrong, 1), "缺少 " + key)
	var foreign := start.duplicate()
	foreign.mapVersion = Damage.MAP_VERSION
	foreign.geometryVersion = Damage.GEOMETRY_VERSION
	_check(not v.receive(foreign, 1), "串图")
	_check(v.receive(start, 1), "精确楼脚")
	_check(is_equal_approx(lv.dk.g.room_cut[1], float(a.base)), "楼脚不能取整到八米层")
	_check(lv.floor_at(x, z) < roof and not lv.solid_at(Vector3(x, roof - 1, z)), "截断步脚底")
	# 同代新连接必须接上同一栋残楼，迟到的旧轮与新一轮已经恢复的楼不可混。
	_check(v.reset(2, 3), "重连")
	_check(not v.receive(start, 2), "旧轮")
	_check(v.receive(_full(2, 0, 3, raw), 2), "恢复残楼")
	var newer := _full(2, 1, 5, _cut(2, float(b.base)))
	newer.count = 2
	_check(v.receive(newer, 2), "新代首片")
	_check(lv.floor_at(x, z) < roof, "末片前旧楼仍有效")
	var mismatched := newer.duplicate()
	mismatched.part = 1
	mismatched.generation = 0
	_check(not v.receive(mismatched, 2), "分片跨代")
	var pile := PackedByteArray()
	pile.resize(7)
	pile[0] = 16
	pile.encode_s16(1, 0)
	pile.encode_s16(3, 0)
	pile.encode_s16(5, 12000)
	newer.data = Marshalls.raw_to_base64(pile)
	newer.part = 1
	_check(v.receive(newer, 2), "新代末片")
	_check(is_equal_approx(lv.floor_at(x, z), roof) and lv.dk.g.room_cut[2] < 1.0e5, "序号相同也要换楼")
	_check(is_equal_approx(lv.ground(1, 1), 120.0), "瓦砾落地")
	_check(not v.receive(_full(2, 0, 7, raw), 2), "迟到旧代")
	_check(v.receive(_full(2, 2, 8, PackedByteArray()), 2), "空基线")
	_check(lv.ground(1, 1) < 120.0 and lv.dk.g.room_cut[2] > 1.0e5, "复原清理")
	print("东京战损恢复 errors=", bad, " ring=", ring.size(), " roof=", roof)
	lv.queue_free()
	await process_frame
	content.call("release", "map_tokyo_tower")
	quit(0 if bad == 0 else 1)
