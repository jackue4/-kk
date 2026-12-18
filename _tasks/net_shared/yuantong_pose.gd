extends SceneTree
## 离线采样渊瞳七块护瞳晶在家时的位置，写成服务端 ai/yuantong_samples.ts。做法同 crystal_pose.gd，直接用原模型和 se_eye 的挂点计算。
## 只有「在家的晶在哪」依赖骨骼，眼心、晶框两侧、炮口和离体的晶都由服务端按公式算，不在这里采。
##   godot --headless --path 游戏源码 --script res://_tasks/net_shared/yuantong_pose.gd              写文件
##   godot --headless --path 游戏源码 --script res://_tasks/net_shared/yuantong_pose.gd -- --check   只核对
## 坐标是模型米（没乘 SCALE、没减眼心 PIV），运行时再按服务端姿态变换。

const Boss := preload("res://scripts/sf_boss/se_boss.gd")
const OUTPUT := "../服务端/xiuxian-server/src/server/ai/yuantong_samples.ts"
const HZ := 30
const GRID := 65536
const MAX_ERROR := 0.01          # 模型米，乘 0.7 后不到一厘米，最小的晶半径两米
const UNIT := 256
const FLOATS := 5                # 大招里浮上来的桥块数（se_boss._ult_collapse 的 ups）
const FLOAT_SEED := 11           # 同处 rng.seed
var _boss: Boss
var _error := ""
var _keys: Array[String] = []
var _bytes := PackedByteArray()
var _width := 0
var _length := 0.0
var _ticks := 0
var _max_error := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _sample(t: float) -> PackedFloat64Array:
	_boss._anim.seek(t, true)
	var inv := _boss._m.global_transform.affine_inverse()
	var out := PackedFloat64Array()
	for k: String in _keys:
		var p := inv * _boss._home_p(k)
		out.append(p.x)
		out.append(p.y)
		out.append(p.z)
	return out


func _quantize(tick: int) -> PackedFloat64Array:
	var row := _sample(_length * tick / _ticks)
	for j in _width:
		if not is_finite(row[j]) or absf(row[j] * UNIT) > 32767.0:
			_error = "挂点超出量化范围"
			return row
		row[j] = roundf(row[j] * UNIT) / UNIT
	return row


func _store(tick: int, row: PackedFloat64Array) -> void:
	var at := _bytes.size()
	_bytes.resize(at + 4 + _width * 2)
	_bytes.encode_u32(at, tick)
	for j in _width:
		_bytes.encode_s16(at + 4 + 2 * j, roundi(row[j] * UNIT))


## 相邻两行之间在四分点和中点复核，误差大的区间继续对半分
func _segment(lo: int, hi: int, a: PackedFloat64Array, b: PackedFloat64Array) -> void:
	if not _error.is_empty():
		return
	var er := 0.0
	for k in range(1, 4):
		var u := k * 0.25
		var mid := _sample(_length * lerpf(lo, hi, u) / _ticks)
		for j in _width:
			er = maxf(er, absf(mid[j] - lerpf(a[j], b[j], u)))
	if not is_finite(er):
		_error = "区间坐标异常"
		return
	if er > MAX_ERROR:
		if hi - lo <= 1:
			_error = "无法连续插值 %s 秒，分量误差 %s" % [_length * lo / _ticks, er]
			return
		var c := (hi + lo) >> 1
		var m := _quantize(c)
		_segment(lo, c, a, m)
		_segment(c, hi, m, b)
		return
	_max_error = maxf(_max_error, er)
	_store(hi, b)


func _clip(id: String) -> Dictionary:
	if not _boss._clips.has(id):
		_error = "缺动画 " + id
		return {}
	var key := StringName(_boss._clips[id])
	_length = _boss._anim.get_animation(key).length
	if not is_finite(_length) or _length <= 0.0 or _length > 30.0:
		_error = "动画长度异常 " + id
		return {}
	_boss._anim.play(key, 0.0)
	var steps := maxi(1, roundi(_length * HZ))
	_ticks = steps * GRID
	_bytes.clear()
	_max_error = 0.0
	var last := _quantize(0)
	_store(0, last)
	for i in range(1, steps + 1):
		var row := _quantize(i * GRID)
		_segment((i - 1) * GRID, i * GRID, last, row)
		if not _error.is_empty():
			_error = id + " " + _error
			return {}
		last = row
	var rows := _bytes.size() / (_width * 2 + 4)
	print("PF59D1 ", id, " 时长 ", _length, " 采样行 ", rows, " 最大分量误差（模型米） ", _max_error)
	return {"length": _length, "ticks": _ticks, "rows": rows, "error": _max_error, "data": Marshalls.raw_to_base64(_bytes)}


func _export() -> void:
	if _boss._sk == null or _boss._anim == null or _boss.sh.size() != Boss.SHARDS.size():
		_error = "没取到渊瞳的骨架和七块护瞳晶"
		return
	_keys.assign(Boss.KEYS)
	_width = _keys.size() * 3
	# 待机第一帧必须落在 SHARDS 写的中心上，否则挂点偏移没算对，不能继续导出
	_boss._anim.play(StringName(_boss._clips[Boss.A_IDLE]), 0.0)
	var rest := _sample(0.0)
	for i in _keys.size():
		var want: Vector3 = (Boss.SHARDS[_keys[i]] as Array)[1]
		if Vector3(rest[i * 3], rest[i * 3 + 1], rest[i * 3 + 2]).distance_to(want) > 0.02:
			_error = "待机首帧与 SHARDS 的中心不一致 " + _keys[i]
			return
	var clips := {}
	for id: String in [Boss.A_IDLE, Boss.A_ATK, Boss.A_DIE, Boss.A_HURT, Boss.A_CLAMP, Boss.A_SPREAD, Boss.A_BULGE]:
		clips[id] = _clip(id)
		if not _error.is_empty():
			return
	var rng := RandomNumberGenerator.new()
	rng.seed = FLOAT_SEED
	var yaw: Array[float] = []
	for i in FLOATS:
		yaw.append(rng.randf_range(-0.5, 0.5))
	var table := {"sha256": FileAccess.get_sha256(Boss.GLB), "keys": _keys, "unit": UNIT, "width": _width, "floatYaw": yaw, "clips": clips}
	var out := "// 由 _tasks/net_shared/yuantong_pose.gd 采样原骨架。碰撞不得改用待机中心或手填挂点。\n"
	out += "export const YUANTONG_SAMPLES = " + JSON.stringify(table, "  ", true, true) + " as const;\n"
	out = out.replace("\n", "\r\n")
	var path := ProjectSettings.globalize_path("res://").path_join(OUTPUT).simplify_path()
	if OS.get_cmdline_user_args().has("--check"):
		if not FileAccess.file_exists(path) or FileAccess.get_file_as_bytes(path) != out.to_utf8_buffer():
			_error = "骨架采样与现有常量不一致"
			return
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_error = "无法写入 " + path
			return
		file.store_buffer(out.to_utf8_buffer())
		file.close()
	print("PF59D1 完成 ", path, " 文件字节 ", out.to_utf8_buffer().size())


func _run() -> void:
	_boss = Boss.new()
	root.add_child(_boss)
	_boss.set_process(false)
	_boss.set_physics_process(false)
	_export()
	_boss.free()
	await process_frame
	if not _error.is_empty():
		push_error(_error)
	quit(0 if _error.is_empty() else 1)
