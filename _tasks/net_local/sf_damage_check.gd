extends SceneTree
## 从 sf_destruct.test.ts 的金门实图样本读取一份权威分片，不能拿本地手填坐标和比例代替服务端楼况。

const Gate := preload("res://scripts/net_v2/sfgate_view.gd")
const Damage := preload("res://scripts/net_v2/sf_damage.gd")
const V := preload("res://scripts/net_v2/map_geometry_versions.gd")
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		errors += 1
		printerr("旧金山战损错误 ", why)


func _run() -> void:
	var msg := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--sf-damage="):
			msg = JSON.parse_string(Marshalls.base64_to_utf8(s.trim_prefix("--sf-damage=")))
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if msg.is_empty() or not await content.call("wait_ready", "map_sfgate"):
		printerr("缺同版实图或 --sf-damage= 参数")
		quit(1)
		return
	var gate := Gate.new()
	root.add_child(gate)
	var scene := Node3D.new()
	gate.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.set("mobile", true)
	var data := preload("res://scripts/content/level_pack.gd").prepare(content, "map_sfgate")
	gate.data = Damage.ground_layer(data)
	scene.set("data", gate.data)
	scene.call("_build_buildings")
	gate._scene = scene
	gate._room_active = true
	var d := Damage.new()
	gate.add_child(d)
	_check(d.reset(1, 1), "同版进图")
	var raw := Marshalls.base64_to_raw(msg.data)
	var p := Vector3(raw.decode_s32(5), raw.decode_s16(9), raw.decode_s32(11)) / 50.0
	var before := gate.floor_at(p.x, p.z)
	_check(absf(p.z) > 1024.0 and scene.call("solid_at", p), "实图远岸楼内")
	var bad := msg.duplicate()
	bad.geometryVersion = V.TOKYO_GEOMETRY
	_check(not d.receive(bad, 1), "异图")
	bad = msg.duplicate()
	bad.erase("generation")
	_check(not d.receive(bad, 1), "缺代次")
	var short := raw.duplicate()
	short[0] &= ~64
	bad = msg.duplicate()
	bad.data = Marshalls.raw_to_base64(short)
	_check(not d.receive(bad, 1), "窄域")
	_check(scene.get("dk") == null, "拒绝时未建楼池")
	_check(d.receive(msg, 1), "真实楼损")
	if scene.get("dk") == null:
		quit(1)
		return
	var damaged := gate.floor_at(p.x, p.z)
	_check(scene.get("dk").room_authority and scene.get("brk") == null, "只读")
	_check(not scene.call("dx_city_blast", p, 6.0, 1.0, Vector3.DOWN, {}), "本机抢判")
	_check(not scene.call("solid_at", p) and damaged < before, "楼层打穿")
	var g: Variant = scene.get("dk").g
	_check(g.tiled and g.room_blocks.size() == int(msg.lastSeq) - 1, "剩余承重")
	_check(d.reset(2, 2) and not d.receive(msg, 2), "重连拒绝旧轮")
	msg.base = 2
	msg.tick = 2
	msg.recoveryId = 2
	_check(d.receive(msg, 2) and scene.get("dk").g == g, "同代不重建")
	var clear := msg.duplicate()
	clear.base = 3
	clear.tick = 3
	clear.generation = 1
	clear.data = ""
	clear.lastSeq = 0
	_check(d.receive(clear, 2), "换代清楼")
	_check(is_equal_approx(gate.floor_at(p.x, p.z), before) and scene.call("solid_at", p), "楼顶恢复")
	_check(not d.receive(msg, 2), "旧代拒绝")
	print("金门楼况 errors=", errors, " pos=", p, " roof=", before, " damaged=", damaged)
	gate.queue_free()
	await process_frame
	content.call("release", "map_sfgate")
	quit(0 if errors == 0 else 1)
