extends SceneTree
## 直接运行原巨像的模型装配、脚底标定与挂点计算。设计文档的近似缩放不能用作碰撞证据。

const Boss := preload("res://scripts/city_boss/cb_boss.gd")
# 晶石巨像由涩谷和旧金山共用，仍从原始 GLB 取摘要以验证标定输入没有发生变化。
const MODEL := "res://content/mob_golem/models/crystal_golem.glb"
const OUTPUT := "../服务端/xiuxian-server/src/server/ai/crystal_samples.ts"
const CLIPS := ["100100", "100101", "100105", "100106", "100107", "100109", "110316", "110390"]
const KEYS := ["body", "core", "crown_l", "crown_r", "foot_l", "foot_r", "hand_l", "hand_r"]
const HZ := 30
const GRID := 65536
const MAX_ERROR := 0.005
const UNIT := 512
const WIDTH := 26
var _boss: Boss
var _error := ""


func _initialize() -> void:
	_run.call_deferred()


func _sample(t: float) -> PackedFloat64Array:
	# 与 bk_boss.pt 共用同一动画播放器、骨架和待机偏移，先保持根节点零平移零转向，运行时再按世界姿态变换。
	_boss._anim.seek(t, true)
	var result := PackedFloat64Array()
	for key: String in KEYS:
		var p := _boss.pt(key)
		result.append(p.x)
		result.append(p.y)
		result.append(p.z)
	# 贴地依据是标定后的脚底，不是脚上受击球中心，额外记录左右两个高度。
	for i in 2:
		var bone := _boss._sk.get_bone_global_pose(_boss._feet_i[i])
		var foot := _boss._sk.global_transform * bone.origin
		result.append(foot.y - _boss._sole_hs[i] * _boss.s)
	return result


var _bytes := PackedByteArray()
var _length := 0.0
var _ticks := 0
var _max_error := 0.0
var _joint_error := 0.0


func _quantize(tick: int) -> PackedFloat64Array:
	var row := _sample(_length * tick / _ticks)
	for j in WIDTH:
		if not is_finite(row[j]) or absf(row[j] * UNIT) > 32767.0:
			_error = "挂点超出量化范围"
			return row
		row[j] = roundf(row[j] * UNIT) / UNIT
	return row


func _store(tick: int, row: PackedFloat64Array) -> void:
	var offset := _bytes.size()
	_bytes.resize(offset + 4 + WIDTH * 2)
	_bytes.encode_u32(offset, tick)
	for j in WIDTH:
		_bytes.encode_s16(offset + 4 + 2 * j, roundi(row[j] * UNIT))


func _segment(lo: int, hi: int, a: PackedFloat64Array, b: PackedFloat64Array) -> void:
	if not _error.is_empty():
		return
	# 崩山锤和横扫一帧内手臂可越过十米。用真实四分点和中点复核，误差大的区间单独细分。
	var er := 0.0
	var joint_error := 0.0
	for k in range(1, 4):
		var t := k * 0.25
		var mid := _sample(_length * lerpf(lo, hi, t) / _ticks)
		for j in WIDTH:
			if not is_finite(mid[j]):
				_error = "区间坐标异常"
				return
			var diff := absf(mid[j] - lerpf(a[j], b[j], t))
			er = maxf(er, diff)
			if j < 18 or j >= 24:
				joint_error = maxf(joint_error, diff)
	# 引擎在关键帧附近会吸附时点。细分到约半微秒后，仅供破坏表现的双手容许两厘米误差，
	# 六个受击球和贴地脚底仍须逐分量通过五毫米，超过则拒绝本次导出。
	if er > MAX_ERROR and (hi - lo > 1 or joint_error > MAX_ERROR or er > 0.02):
		if hi - lo <= 1:
			_error = "无法连续插值 %s 秒，分量误差 %s" % [_length * lo / _ticks, er]
			return
		var center := (hi + lo) >> 1
		var m := _quantize(center)
		_segment(lo, center, a, m)
		_segment(center, hi, m, b)
		return
	_max_error = maxf(_max_error, er)
	_joint_error = maxf(_joint_error, joint_error)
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
	# 导入后时长比整帧多约一微秒，直接向上取整会把 71 帧摊成 72 份，导致最快的关键帧落在区间正中。
	var steps := maxi(1, roundi(_length * HZ))
	_ticks = steps * GRID
	_bytes.clear()
	_max_error = 0.0
	_joint_error = 0.0
	var last := _quantize(0)
	_store(0, last)
	for i in range(1, steps + 1):
		var row := _quantize(i * GRID)
		_segment((i - 1) * GRID, i * GRID, last, row)
		if not _error.is_empty():
			_error = id + " " + _error
			return {}
		last = row
	var rows := _bytes.size() / (WIDTH * 2 + 4)
	print("PF38D ", id, " 时长 ", _length, " 采样点 ", rows, " 四分点及中点分量最大误差（米） ", _max_error, " 受击及贴地 ", _joint_error)
	return {"length": _length, "ticks": _ticks, "rows": rows, "error": _max_error, "jointError": _joint_error, "data": Marshalls.raw_to_base64(_bytes)}


func _export() -> void:
	if _boss._sk == null or _boss._anim == null or _boss._feet_i.size() != 2 or _boss._sole_hs.size() != 2 \
			or _boss._offs.size() != KEYS.size() or not is_finite(_boss.s) or _boss.s <= 0.0:
		_error = "未取得晶渊巨像的真实骨架、脚底标定和挂点"
		return
	var clips := {}
	for id: String in CLIPS:
		clips[id] = _clip(id)
		if not _error.is_empty():
			return
	var table := {"sha256": FileAccess.get_sha256(MODEL), "scale": _boss.s, "keys": KEYS,
		"unit": UNIT, "hz": HZ, "width": WIDTH, "clips": clips}
	var out := "// 由 _tasks/net_shared/crystal_pose.gd 采样原骨架。碰撞不得改用估算身高或手填挂点。\n"
	out += "export const CRYSTAL_SAMPLES = " + JSON.stringify(table, "  ", true, true) + " as const;\n"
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
	print("PF38D 完成 ", path, " 模型缩放 ", _boss.s, " 文件字节 ", out.to_utf8_buffer().size())


func _run() -> void:
	_boss = Boss.new()
	root.add_child(_boss)
	_boss.set_process(false)
	_export()
	_boss.free()
	await process_frame
	if not _error.is_empty():
		push_error(_error)
	quit(0 if _error.is_empty() else 1)
