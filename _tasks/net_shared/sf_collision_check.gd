extends SceneTree
## 用真实关卡记录最终单精度碰撞，避免只对比同一个离线算法的两次输出。

const Level := preload("res://scripts/sfgate/sf_level.gd")
const PACK := "map_sfgate"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content := root.get_node("Content")
	content.ensure(PACK)
	if not await content.wait_ready(PACK):
		content.release(PACK)
		quit(1)
		return
	var level := Level.new()
	root.add_child(level)
	var d = level.data
	var raw := PackedByteArray()
	if d != null:
		# 只比较楼与桥的固定盒；道具、战损和断桥后状态归独立玩法。
		for i in d.box_count():
			raw.append_array(PackedInt32Array([d.bdk[i]]).to_byte_array())
			raw.append_array(PackedFloat32Array([d.bx[i], d.bz[i], d.bhx[i], d.bhz[i],
					d.bc[i], d.bs[i], d.by0[i], d.by1a[i], d.by1b[i]]).to_byte_array())
	# 地图合并后楼数、桥洞和道具都会变。逐项比对本次离线表与真正登记的盒，保留可选的改前对照。
	var broken: PackedByteArray = d._gz("collision.bin.gz") if d != null else PackedByteArray()
	var ok := broken.size() >= 64 and level.tri_count > 0
	if ok:
		var buildings := broken.decode_u32(4)
		var count := buildings + broken.decode_u32(8)
		ok = count > buildings and buildings > 0 and count <= d.box_count() and broken.size() == 64 + count * 44
		for i in count if ok else 0:
			var p := 32 + i * 44
			var id := broken.decode_u32(p + 4) if i < buildings else 0
			if id != raw.decode_u32(40 * i) or broken.slice(p + 8, p + 44) != raw.slice(i * 40 + 4, i * 40 + 40):
				push_error("碰撞表第 %d 条与客户端不一致" % i)
				ok = false
				break
	# 故意损坏一条记录，加载器必须在登记首个盒前拒绝。
	var invalid := Level.SfData.new()
	invalid.meta = d.meta if d != null else {}
	if broken.size() > 44:
		broken[44] ^= 1
		ok = ok and not invalid._read_collision(broken) and invalid.box_count() == 0
	else:
		ok = false
	print("PF56G digest=", d.collision_digest if d != null else "", " check=", ok)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sf-reference="):
			ok = ok and raw == FileAccess.get_file_as_bytes(arg.trim_prefix("--sf-reference="))
		if arg.begins_with("--sf-dump="):
			var out := FileAccess.open(arg.trim_prefix("--sf-dump="), FileAccess.WRITE)
			ok = ok and out != null and out.store_buffer(raw)
			if out != null:
				out.close()
	print("PF56G boxes=", raw.size() / 40, " triangles=", level.tri_count)
	level.free()
	content.release(PACK)
	quit(0 if ok else 1)
