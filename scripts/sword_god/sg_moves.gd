extends RefCounted
## 葬神剑主的姿势表和招式表（给 sg_rig.gd）。坐标：脚底原点、脸朝 -Z、右手 +X；手的位置相对胸口骨头（离地 1.53 米）。
## 数字按一副「标准身材」写，sg_rig 会按模型真正的臂长 / 腿长 / 肩宽换算，换模型不用重写这张表。
## 转角（度）：x 前俯为正、y 往左转为正、z 往左倾为正。
## 一招 = {len, keys: [[时刻, 姿势, 缓动]…], trail: [[从, 到, 亮度]…], spin: [从, 到, 度], out: 收回架势用多久}
## 缓动是「走到这一帧」的方式：out 快进慢停、in 慢起快到（挥出去）、snap 一下到位、lin 匀速、io 两头慢。
## 故意不写 class_name。

const HIP := 0
const HIPR := 1
const CHR := 2
const HDR := 3
const RH := 4
const RS := 5
const RE := 6
const LH := 7
const LF := 8
const RF := 9
const MISC := 10

static var _poses := {}
static var _clips := {}


static func _p(hip: Vector3, hipr: Vector3, chr: Vector3, hdr: Vector3, rh: Vector3, rs: Vector3, re: Vector3, lh: Vector3, lf: Vector3, rf: Vector3, misc := Vector3(0, 0, 1)) -> PackedVector3Array:
	return PackedVector3Array([hip, hipr, chr, hdr, rh, rs, re, lh, lf, rf, misc])


## 在一个姿势上改几项
static func _v(base: String, ch: Dictionary) -> PackedVector3Array:
	var o: PackedVector3Array = (_poses[base] as PackedVector3Array).duplicate()
	for k: int in ch:
		o[k] = ch[k]
	return o


static func pose(nm: String) -> PackedVector3Array:
	if _poses.is_empty():
		_build_poses()
	return _poses[nm]


static func has_clip(nm: String) -> bool:
	if _clips.is_empty():
		_build_clips()
	return _clips.has(nm)


static func clip(nm: String) -> Dictionary:
	if _clips.is_empty():
		_build_clips()
	return _clips[nm]


static func clip_names() -> Array:
	if _clips.is_empty():
		_build_clips()
	return _clips.keys()


static func _ease(kind: String, x: float) -> float:
	match kind:
		"out": return 1.0 - pow(1.0 - x, 2.6)
		"in": return pow(x, 1.9)
		"snap": return 1.0 - pow(1.0 - x, 4.5)
		"io": return x * x * (3.0 - 2.0 * x)
		"over":
			var c := 1.45
			var y := x - 1.0
			return 1.0 + (c + 1.0) * y * y * y + c * y * y
	return x


static func sample(c: Dictionary, t: float) -> PackedVector3Array:
	var keys: Array = c["keys"]
	var n := keys.size()
	if t <= float((keys[0] as Array)[0]):
		return (keys[0] as Array)[1]
	for i in range(1, n):
		var b: Array = keys[i]
		if t <= float(b[0]):
			var a: Array = keys[i - 1]
			var x := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4)
			return lerp_pose(a[1], b[1], _ease(str(b[2]), x))
	return (keys[n - 1] as Array)[1]


static func trail_at(c: Dictionary, t: float) -> float:
	for e: Array in c.get("trail", []):
		if t >= float(e[0]) and t <= float(e[1]):
			return float(e[2])
	return 0.0


static func spin_at(c: Dictionary, t: float) -> float:
	if not c.has("spin"):
		return 0.0
	var s: Array = c["spin"]
	var x := clampf((t - float(s[0])) / maxf(float(s[1]) - float(s[0]), 1e-3), 0.0, 1.0)
	return float(s[2]) * _ease(str(s[3]) if s.size() > 3 else "io", x)


static func lerp_pose(a: PackedVector3Array, b: PackedVector3Array, k: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(11)
	for i in 11:
		match i:
			RS, RE:
				o[i] = _dir_lerp(a[i], b[i], k)
			RH, LH:
				o[i] = _polar(a[i], b[i], k, i == RH)
			_:
				o[i] = a[i].lerp(b[i], k)
	return o


static func _dir_lerp(a: Vector3, b: Vector3, k: float) -> Vector3:
	var x := a.normalized()
	var y := b.normalized()
	if x.dot(y) < -0.985:
		y = (y + Vector3(0.0, 0.2, -0.15)).normalized()
	return x.slerp(y, clampf(k, -0.15, 1.15))


## 手绕着肩膀走弧线，不从身子里穿过去
static func _polar(a: Vector3, b: Vector3, k: float, right: bool) -> Vector3:
	var s := Vector3(0.17 if right else -0.17, 0.23, 0.0)
	var x := a - s
	var y := b - s
	var lx := x.length()
	var ly := y.length()
	if lx < 0.05 or ly < 0.05:
		return a.lerp(b, k)
	var d := _dir_lerp(x, y, k)
	return s + d * lerpf(lx, ly, k)


static func _build_poses() -> void:
	var G := 0.118
	var d := {}
	_poses = d
	d["idle_none"] = _p(Vector3(0.02, -0.01, 0), Vector3(0, -8, 2), Vector3(-2, -4, -1), Vector3(6, 0, 3), Vector3(0.30, -0.33, -0.04), Vector3(0.1, -0.4, -1), Vector3(1, 0, 0),
			Vector3(-0.29, -0.34, -0.02), Vector3(-0.10, G, -0.04), Vector3(0.12, G, 0.06), Vector3(0, 0, 0))
	# 雷：压低、侧身、剑藏在身后，随时扑出去
	d["idle_thunder"] = _p(Vector3(0, -0.17, 0.05), Vector3(8, -42, 0), Vector3(14, -50, 0), Vector3(4, -6, 0), Vector3(0.40, -0.16, 0.22), Vector3(0.42, -0.22, 0.88), Vector3(0.9, 0, -0.4),
			Vector3(-0.16, 0.02, -0.46), Vector3(-0.13, G, -0.36), Vector3(0.20, G, 0.34))
	# 山：门板大剑扛在肩上，站得松
	d["idle_mountain"] = _p(Vector3(0.04, -0.04, 0), Vector3(0, -14, 3), Vector3(-4, -10, -3), Vector3(5, 4, 4), Vector3(0.27, 0.10, -0.20), Vector3(0.22, 0.62, 0.76), Vector3(0, 0.75, -0.65),
			Vector3(-0.32, -0.28, 0.02), Vector3(-0.16, G, -0.12), Vector3(0.17, G, 0.14))
	# 月：一只手背在身后，长刃斜斜拖向外侧
	d["idle_moon"] = _p(Vector3(0.0, -0.02, 0), Vector3(0, -24, 1), Vector3(-3, -24, 0), Vector3(4, -4, 2), Vector3(0.47, -0.16, -0.16), Vector3(0.70, -0.16, -0.70), Vector3(-0.5, -0.8, -0.3),
			Vector3(-0.13, -0.24, 0.19), Vector3(-0.07, G, -0.10), Vector3(0.10, G, 0.12))
	# 葬：双手中段，剑尖指着你
	d["idle_burial"] = _p(Vector3(0, -0.13, 0), Vector3(6, -22, 0), Vector3(9, -20, 0), Vector3(6, 0, 0), Vector3(0.09, -0.10, -0.36), Vector3(-0.08, 0.50, -0.86), Vector3(0, -0.86, -0.5),
			Vector3(-0.02, -0.2, -0.3), Vector3(-0.12, G, -0.32), Vector3(0.16, G, 0.26), Vector3(1, 0, 1))
	# 疾行 / 浮空
	d["dash"] = _p(Vector3(0, -0.10, 0.02), Vector3(36, -10, 0), Vector3(52, -14, 0), Vector3(16, 0, 0), Vector3(0.33, -0.10, 0.40), Vector3(0.30, 0.10, 0.95), Vector3(1, 0, 0),
			Vector3(-0.34, -0.14, 0.34), Vector3(-0.09, 0.30, 0.10), Vector3(0.11, 0.48, 0.62), Vector3(0, 0.8, 1))
	d["back"] = _p(Vector3(0, -0.06, 0), Vector3(-12, -20, 0), Vector3(-8, -26, 0), Vector3(10, -4, 0), Vector3(0.46, 0.02, -0.10), Vector3(0.75, 0.25, -0.60), Vector3(0, -1, 0),
			Vector3(-0.44, 0.10, -0.12), Vector3(-0.10, 0.24, -0.34), Vector3(0.11, 0.36, -0.10), Vector3(0, 0.7, 1))
	d["float"] = _p(Vector3(0, 0.0, 0), Vector3(4, -14, 0), Vector3(-4, -14, 0), Vector3(12, 0, 0), Vector3(0.44, -0.18, 0.02), Vector3(0.55, -0.70, -0.45), Vector3(0.7, 0, -0.7),
			Vector3(-0.42, -0.14, 0.06), Vector3(-0.07, 0.20, 0.06), Vector3(0.08, 0.36, 0.22), Vector3(0, 0.95, 1))
	# 右 → 左 横斩
	d["r_wind"] = _p(Vector3(0, -0.15, 0.08), Vector3(4, -44, 0), Vector3(6, -78, 4), Vector3(4, -8, 0), Vector3(0.34, 0.12, 0.34), Vector3(0.35, 0.28, 0.89), Vector3(0.9, 0, -0.3),
			Vector3(-0.16, 0.06, -0.50), Vector3(-0.12, G, -0.28), Vector3(0.20, G, 0.36))
	d["r_mid"] = _p(Vector3(0, -0.20, -0.06), Vector3(8, 0, 0), Vector3(14, 2, 0), Vector3(6, 0, 0), Vector3(0.24, 0.02, -0.56), Vector3(0.40, 0.0, -0.92), Vector3(-1, 0, -0.3),
			Vector3(-0.36, -0.04, -0.14), Vector3(-0.14, G, -0.46), Vector3(0.20, G, 0.38))
	d["r_end"] = _p(Vector3(-0.02, -0.22, -0.12), Vector3(8, 36, 0), Vector3(16, 66, -4), Vector3(4, 8, 0), Vector3(-0.40, 0.00, -0.28), Vector3(-0.82, -0.16, 0.55), Vector3(-0.5, 0, 0.8),
			Vector3(-0.38, -0.10, 0.34), Vector3(-0.15, G, -0.48), Vector3(0.18, 0.15, 0.44))
	# 左 → 右 反手上撩
	d["l_wind"] = _p(Vector3(0, -0.20, 0.0), Vector3(8, 40, 0), Vector3(16, 72, -4), Vector3(4, 8, 0), Vector3(-0.34, -0.10, -0.30), Vector3(-0.72, -0.42, 0.55), Vector3(0.5, 0, 0.8),
			Vector3(-0.36, -0.02, 0.30), Vector3(-0.15, G, -0.36), Vector3(0.18, G, 0.36))
	d["l_mid"] = _p(Vector3(0, -0.16, -0.06), Vector3(4, 0, 0), Vector3(4, 0, 0), Vector3(2, 0, 0), Vector3(0.10, 0.02, -0.58), Vector3(-0.22, 0.10, -0.97), Vector3(1, 0.3, 0),
			Vector3(-0.40, -0.06, 0.10), Vector3(-0.14, G, -0.30), Vector3(0.18, G, 0.34))
	d["l_end"] = _p(Vector3(0.02, -0.10, -0.10), Vector3(-2, -38, 0), Vector3(-8, -60, 4), Vector3(0, -8, 0), Vector3(0.56, 0.32, 0.06), Vector3(0.62, 0.62, 0.48), Vector3(0.6, 0, 0.8),
			Vector3(-0.40, 0.06, -0.26), Vector3(-0.14, G, -0.34), Vector3(0.18, G, 0.30))
	# 双手过顶劈
	d["o_wind"] = _p(Vector3(0, -0.06, 0.06), Vector3(-6, -14, 0), Vector3(-20, -14, 0), Vector3(2, 0, 0), Vector3(0.08, 0.60, 0.04), Vector3(0.06, 0.30, 0.95), Vector3(0, 1, 0.3),
			Vector3(-0.05, 0.5, 0.0), Vector3(-0.13, G, -0.28), Vector3(0.18, G, 0.28), Vector3(1, 0, 1))
	d["o_mid"] = _p(Vector3(0, -0.14, -0.10), Vector3(10, 0, 0), Vector3(18, 0, 0), Vector3(4, 0, 0), Vector3(0.05, 0.34, -0.50), Vector3(0.0, 0.40, -0.92), Vector3(0, -0.9, -0.4),
			Vector3(-0.05, 0.2, -0.4), Vector3(-0.14, G, -0.46), Vector3(0.18, G, 0.38), Vector3(1, 0, 1))
	d["o_end"] = _p(Vector3(0, -0.36, -0.18), Vector3(22, 6, 0), Vector3(50, 6, 0), Vector3(14, 0, 0), Vector3(0.03, -0.30, -0.42), Vector3(0.0, -0.30, -0.95), Vector3(0, -0.95, 0.3),
			Vector3(-0.05, -0.4, -0.3), Vector3(-0.18, G, -0.56), Vector3(0.20, 0.15, 0.46), Vector3(1, 0, 1))
	# 突刺
	d["t_wind"] = _p(Vector3(0, -0.24, 0.16), Vector3(8, -56, 0), Vector3(12, -82, 0), Vector3(2, -6, 0), Vector3(0.22, 0.20, 0.36), Vector3(-0.03, 0.03, -1), Vector3(0, -1, 0),
			Vector3(-0.10, 0.14, -0.54), Vector3(-0.12, G, -0.42), Vector3(0.22, G, 0.46))
	d["t_end"] = _p(Vector3(0, -0.34, -0.26), Vector3(16, 34, 0), Vector3(22, 48, 0), Vector3(2, 6, 0), Vector3(0.16, 0.17, -0.60), Vector3(0.02, 0.02, -1), Vector3(0, -1, 0),
			Vector3(-0.42, 0.06, 0.40), Vector3(-0.12, G, -0.70), Vector3(0.18, 0.17, 0.66))
	# 上撩（挑空）
	d["u_wind"] = _p(Vector3(0, -0.34, 0.06), Vector3(22, -40, 0), Vector3(36, -54, 0), Vector3(0, -8, 0), Vector3(0.38, -0.32, 0.26), Vector3(0.30, -0.35, 0.88), Vector3(0.3, -0.9, 0),
			Vector3(-0.18, -0.06, -0.44), Vector3(-0.14, G, -0.36), Vector3(0.20, G, 0.34))
	d["u_mid"] = _p(Vector3(0, -0.16, -0.08), Vector3(6, 0, 0), Vector3(8, 0, 0), Vector3(-4, 0, 0), Vector3(0.22, -0.10, -0.54), Vector3(0.12, -0.12, -0.98), Vector3(0, 1, 0),
			Vector3(-0.36, -0.08, 0.0), Vector3(-0.13, G, -0.34), Vector3(0.18, G, 0.30))
	d["u_end"] = _p(Vector3(0, 0.02, -0.08), Vector3(-10, 24, 0), Vector3(-24, 34, 0), Vector3(-18, 6, 0), Vector3(0.14, 0.72, -0.18), Vector3(-0.06, 0.94, 0.34), Vector3(0, 0.3, 1),
			Vector3(-0.40, -0.22, 0.20), Vector3(-0.08, G + 0.03, -0.02), Vector3(0.12, 0.50, -0.24), Vector3(0, 0.5, 1))
	# 空中俯冲（剑尖朝下）
	d["dive"] = _p(Vector3(0, 0.0, 0), Vector3(30, 0, 0), Vector3(44, 0, 0), Vector3(24, 0, 0), Vector3(0.05, -0.18, -0.40), Vector3(0.0, -0.90, -0.42), Vector3(1, 0, 0),
			Vector3(-0.1, -0.1, -0.4), Vector3(-0.10, 0.62, 0.56), Vector3(0.10, 0.92, 0.40), Vector3(1, 0.9, 1))
	d["plunge"] = _p(Vector3(0, -0.50, -0.02), Vector3(16, 0, 0), Vector3(40, 0, 0), Vector3(18, 0, 0), Vector3(0.04, -0.30, -0.38), Vector3(0.0, -0.96, -0.26), Vector3(1, 0, 0),
			Vector3(-0.1, -0.2, -0.4), Vector3(-0.22, G, -0.26), Vector3(0.24, 0.16, 0.28), Vector3(1, 0, 1))
	# 拖着山剑走
	d["drag"] = _p(Vector3(0, -0.14, -0.02), Vector3(12, -30, 0), Vector3(24, -44, 0), Vector3(2, -6, 0), Vector3(0.36, -0.30, 0.24), Vector3(0.40, -0.30, 0.86), Vector3(0.2, -0.9, 0),
			Vector3(-0.28, -0.14, -0.28), Vector3(-0.13, G, -0.34), Vector3(0.18, G, 0.36))
	d["s_wind"] = _p(Vector3(0.02, -0.22, 0.06), Vector3(6, -52, 0), Vector3(10, -86, 6), Vector3(4, -8, 0), Vector3(0.36, -0.04, 0.26), Vector3(0.62, 0.08, 0.78), Vector3(0.8, 0, -0.6),
			Vector3(0.1, -0.1, 0.1), Vector3(-0.18, G, -0.34), Vector3(0.24, G, 0.36), Vector3(1, 0, 1))
	d["s_mid"] = _p(Vector3(0, -0.28, -0.06), Vector3(10, -4, 0), Vector3(18, -4, 0), Vector3(4, 0, 0), Vector3(0.16, -0.16, -0.52), Vector3(0.10, -0.02, -1), Vector3(-1, 0, 0),
			Vector3(0, -0.1, -0.4), Vector3(-0.20, G, -0.46), Vector3(0.24, G, 0.40), Vector3(1, 0, 1))
	d["s_end"] = _p(Vector3(-0.02, -0.26, -0.10), Vector3(8, 46, 0), Vector3(16, 80, -6), Vector3(4, 8, 0), Vector3(-0.36, -0.02, -0.24), Vector3(-0.86, 0.06, 0.50), Vector3(-0.5, 0, -0.8),
			Vector3(-0.3, -0.1, 0.1), Vector3(-0.20, G, -0.48), Vector3(0.22, 0.15, 0.44), Vector3(1, 0, 1))
	# 换剑：扎开马步，右手攥住身前的剑柄往上拔（剑还插着，手里这柄不显）
	d["perch"] = _p(Vector3(0, -0.22, 0.04), Vector3(6, -20, 0), Vector3(12, -26, 4), Vector3(4, 0, 0), Vector3(0.36, 0.50, -0.34), Vector3(0.0, -1, -0.05), Vector3(1, 0, 0),
			Vector3(-0.40, -0.02, -0.16), Vector3(-0.20, G, -0.26), Vector3(0.24, G, 0.28), Vector3(0, 0.0, 0))
	d["perch2"] = _v("perch", {HIP: Vector3(0, -0.34, 0.12), CHR: Vector3(-10, -30, 6), HDR: Vector3(-12, 0, 0), RH: Vector3(0.36, 0.56, -0.28)})
	# 站在擎天巨剑的柄上俯身去抓脚下的剑（登场）
	d["reach_down"] = _p(Vector3(0, -0.60, 0.04), Vector3(18, -10, 0), Vector3(44, -12, 0), Vector3(-2, 0, 0), Vector3(0.10, -0.50, -0.26), Vector3(0.0, -1, -0.05), Vector3(1, 0, 0),
			Vector3(-0.46, 0.06, 0.06), Vector3(-0.10, G, -0.10), Vector3(0.10, G, 0.10), Vector3(0, 0.2, 0))
	d["stand_hilt"] = _p(Vector3(0.0, 0.0, 0), Vector3(0, -6, 0), Vector3(-5, -6, 0), Vector3(14, 0, 0), Vector3(0.31, -0.34, 0.04), Vector3(0.1, -0.5, -1), Vector3(1, 0, 0),
			Vector3(-0.31, -0.34, 0.04), Vector3(-0.05, G, -0.03), Vector3(0.05, G, 0.06), Vector3(0, 0.35, 0))
	d["pull_up"] = _p(Vector3(0, 0.03, 0.02), Vector3(-6, 14, 0), Vector3(-16, 20, 0), Vector3(-14, 0, 0), Vector3(0.16, 0.74, -0.10), Vector3(0.12, 0.98, 0.10), Vector3(1, 0, 0),
			Vector3(-0.46, -0.06, 0.10), Vector3(-0.09, G, -0.10), Vector3(0.12, G, 0.14))
	# 格挡两式 / 硬直 / 倒下
	d["guard_a"] = _p(Vector3(0, -0.15, 0.06), Vector3(2, -20, 0), Vector3(4, -26, 0), Vector3(4, 0, 0), Vector3(0.26, 0.10, -0.42), Vector3(-0.90, 0.36, -0.24), Vector3(0, 0.3, -1),
			Vector3(-0.30, 0.22, -0.36), Vector3(-0.14, G, -0.30), Vector3(0.18, G, 0.30))
	d["guard_b"] = _p(Vector3(0, -0.17, 0.04), Vector3(4, 20, 0), Vector3(6, 26, 0), Vector3(4, 0, 0), Vector3(-0.08, 0.06, -0.46), Vector3(0.52, 0.80, -0.28), Vector3(0.5, 0, -0.9),
			Vector3(-0.36, -0.04, -0.08), Vector3(-0.15, G, -0.26), Vector3(0.18, G, 0.34))
	d["stagger"] = _p(Vector3(0.02, -0.12, 0.22), Vector3(-14, 10, 4), Vector3(-30, 26, 10), Vector3(-22, 10, 0), Vector3(0.54, 0.14, 0.10), Vector3(0.62, 0.66, 0.40), Vector3(0.6, 0, 0.8),
			Vector3(-0.50, 0.20, -0.10), Vector3(-0.14, 0.20, -0.30), Vector3(0.18, G, 0.40))
	d["kneel"] = _p(Vector3(0, -0.62, 0.02), Vector3(10, -8, 0), Vector3(40, -8, 4), Vector3(34, 4, 0), Vector3(0.20, -0.02, -0.50), Vector3(0.04, -1, -0.04), Vector3(1, 0, 0),
			Vector3(-0.24, -0.46, -0.14), Vector3(-0.14, G, -0.36), Vector3(0.14, 0.20, 0.44), Vector3(0, 0.0, 1))
	d["kneel_up"] = _p(Vector3(0, -0.58, 0.02), Vector3(4, -4, 0), Vector3(8, -4, 0), Vector3(-16, 0, 0), Vector3(0.05, 0.04, -0.42), Vector3(0.0, -1, 0.0), Vector3(1, 0, 0),
			Vector3(-0.05, 0.06, -0.38), Vector3(-0.14, G, -0.36), Vector3(0.14, 0.20, 0.44), Vector3(0, 0.0, 1))
	# 举剑召唤 / 展臂升空
	d["raise"] = _p(Vector3(0, 0.02, 0), Vector3(-4, 10, 0), Vector3(-14, 14, 0), Vector3(-20, 0, 0), Vector3(0.10, 0.82, -0.06), Vector3(0.0, 1, 0.0), Vector3(1, 0, 0),
			Vector3(-0.44, -0.24, 0.08), Vector3(-0.07, G + 0.02, -0.04), Vector3(0.10, G + 0.06, 0.10), Vector3(0, 0.4, 1))
	d["spread"] = _p(Vector3(0, 0.02, 0), Vector3(-6, 0, 0), Vector3(-18, 0, 0), Vector3(-16, 0, 0), Vector3(0.72, 0.34, 0.10), Vector3(0.62, 0.78, 0.0), Vector3(0, 0, 1),
			Vector3(-0.72, 0.34, 0.10), Vector3(-0.06, 0.18, 0.04), Vector3(0.08, 0.34, 0.20), Vector3(0, 0.95, 1))
	d["throw"] = _p(Vector3(0, -0.20, -0.16), Vector3(14, 30, 0), Vector3(30, 46, 0), Vector3(4, 4, 0), Vector3(0.08, 0.02, -0.60), Vector3(0.0, -0.1, -1), Vector3(0, -1, 0),
			Vector3(-0.40, -0.06, 0.36), Vector3(-0.14, G, -0.50), Vector3(0.16, 0.18, 0.50), Vector3(0, 0, 0))
	d["sheath"] = _p(Vector3(0, -0.20, 0.04), Vector3(10, -46, 0), Vector3(20, -60, 0), Vector3(16, -6, 0), Vector3(-0.22, -0.30, -0.10), Vector3(0.26, -0.22, 0.94), Vector3(0, 1, 0),
			Vector3(-0.20, -0.30, 0.02), Vector3(-0.12, G, -0.36), Vector3(0.18, G, 0.34))


## 一刀：架势 → 蓄到 tw → 停到 th → 挥到位 ts（判定时刻）→ 收势 → 收住到 len
static func _swing(wind: String, mid: String, fin: String, tw: float, th: float, ts: float, ln: float, opt := {}) -> Dictionary:
	var base: String = opt.get("from", wind)
	var keys: Array = [[0.0, pose(base), "lin"], [tw, pose(wind), "out"]]
	if th > tw + 0.01:
		# 蓄住时再往后压一点点：不是死站着
		var w2 := pose(wind).duplicate()
		w2[HIP] += Vector3(0.0, -0.025, 0.03)
		w2[CHR].y *= 1.07
		keys.append([th, w2, "io"])
	keys.append([ts, pose(mid), "in"])
	keys.append([ts + float(opt.get("fol", 0.07)), pose(fin), "out"])
	var f2 := pose(fin).duplicate()
	f2[HIP].y -= 0.02
	f2[CHR].y *= 1.05
	keys.append([ln, f2, "out"])
	var c := {"len": ln, "keys": keys, "trail": [[th, ts + float(opt.get("fol", 0.07)) + 0.02, 1.0]], "hit": ts, "out": opt.get("out", 0.26)}
	if opt.has("spin"):
		c["spin"] = opt["spin"]
	return c


static func _build_clips() -> void:
	pose("idle_none")
	var c := {}
	_clips = c
	# —— 雷（快）——
	c["th_r"] = _swing("r_wind", "r_mid", "r_end", 0.20, 0.34, 0.42, 0.66)
	c["th_l"] = _swing("l_wind", "l_mid", "l_end", 0.10, 0.17, 0.24, 0.48)
	c["th_o"] = _swing("o_wind", "o_mid", "o_end", 0.12, 0.24, 0.32, 0.80)
	c["th_o_late"] = _swing("o_wind", "o_mid", "o_end", 0.14, 0.62, 0.70, 1.20)      # 慢刀：举着不落
	c["th_thrust"] = {"len": 1.35, "keys": [[0.0, pose("t_wind"), "lin"], [0.26, pose("t_wind"), "out"], [0.60, _v("t_wind", {HIP: Vector3(0, -0.30, 0.22)}), "io"], [0.66, pose("t_end"), "snap"], [1.0, pose("t_end"), "lin"], [1.35, pose("t_end"), "lin"]],
			"trail": [[0.58, 0.76, 1.0]], "hit": 0.66, "out": 0.3}
	c["th_up"] = _swing("u_wind", "u_mid", "u_end", 0.26, 0.40, 0.48, 0.80)
	c["th_dive"] = {"len": 1.0, "keys": [[0.0, pose("u_end"), "lin"], [0.22, pose("o_wind"), "out"], [0.40, pose("dive"), "in"], [1.0, pose("dive"), "lin"]], "trail": [[0.30, 1.0, 1.0]], "hit": 0.6, "out": 0.05}
	c["plunge"] = {"len": 1.1, "keys": [[0.0, pose("plunge"), "lin"], [1.1, _v("plunge", {HIP: Vector3(0, -0.46, 0)}), "out"]], "trail": [], "hit": 0.0, "out": 0.35}
	# —— 山（重）——
	c["mt_slam"] = {"len": 2.0, "keys": [[0.0, pose("drag"), "lin"], [0.30, pose("drag"), "out"], [0.72, pose("o_wind"), "io"], [0.98, _v("o_wind", {HIP: Vector3(0, -0.02, 0.12), CHR: Vector3(-28, -14, 0)}), "io"], [1.10, pose("o_mid"), "in"], [1.16, pose("o_end"), "snap"], [2.0, _v("o_end", {HIP: Vector3(0, -0.40, -0.18)}), "out"]],
			"trail": [[0.98, 1.20, 1.0]], "hit": 1.14, "out": 0.4}
	c["mt_slam2"] = {"len": 1.9, "keys": [[0.0, pose("o_end"), "lin"], [0.42, pose("o_wind"), "io"], [0.60, _v("o_wind", {HIP: Vector3(0, -0.02, 0.12), CHR: Vector3(-28, -14, 0)}), "io"], [0.72, pose("o_mid"), "in"], [0.78, pose("o_end"), "snap"], [1.9, _v("o_end", {HIP: Vector3(0, -0.40, -0.18)}), "out"]],
			"trail": [[0.60, 0.82, 1.0]], "hit": 0.76, "out": 0.4}
	c["mt_sweep"] = {"len": 1.9, "keys": [[0.0, pose("drag"), "lin"], [0.45, pose("s_wind"), "out"], [0.86, _v("s_wind", {HIP: Vector3(0.02, -0.28, 0.12), CHR: Vector3(12, -96, 6)}), "io"], [0.98, pose("s_mid"), "in"], [1.08, pose("s_end"), "out"], [1.9, _v("s_end", {CHR: Vector3(18, 88, -6)}), "out"]],
			"trail": [[0.86, 1.14, 1.0]], "hit": 0.98, "out": 0.42}
	c["mt_spin"] = {"len": 2.2, "keys": [[0.0, pose("s_wind"), "lin"], [0.50, pose("s_wind"), "out"], [0.62, pose("s_mid"), "in"], [1.30, pose("s_mid"), "lin"], [1.42, pose("s_end"), "out"], [2.2, pose("s_end"), "lin"]],
			"trail": [[0.52, 1.44, 1.0]], "hit": 0.66, "spin": [0.52, 1.36, 720.0, "io"], "out": 0.4}
	# —— 月（远）——
	c["mn_r"] = _swing("r_wind", "r_mid", "r_end", 0.30, 0.42, 0.50, 0.86)
	c["mn_l"] = _swing("l_wind", "l_mid", "l_end", 0.16, 0.30, 0.38, 0.74)
	c["mn_o"] = _swing("o_wind", "o_mid", "o_end", 0.18, 0.36, 0.44, 1.05)
	c["mn_full"] = {"len": 1.9, "keys": [[0.0, pose("sheath"), "lin"], [0.40, pose("sheath"), "out"], [0.74, _v("sheath", {HIP: Vector3(0, -0.26, 0.04)}), "io"], [0.82, pose("r_mid"), "in"], [1.10, _v("r_mid", {RH: Vector3(0.52, 0.06, -0.36), RS: Vector3(0.85, 0.0, -0.52), LH: Vector3(-0.5, 0.1, 0.1)}), "lin"], [1.30, pose("l_end"), "out"], [1.9, pose("l_end"), "lin"]],
			"trail": [[0.74, 1.30, 1.0]], "hit": 0.82, "spin": [0.76, 1.28, 360.0, "out"], "out": 0.35}
	c["mn_back"] = {"len": 1.0, "keys": [[0.0, pose("back"), "lin"], [0.10, pose("l_wind"), "out"], [0.26, pose("l_mid"), "in"], [0.34, pose("l_end"), "out"], [1.0, pose("back"), "io"]], "trail": [[0.14, 0.38, 1.0]], "hit": 0.26, "out": 0.25}
	# —— 葬（乱葬岗：连斩、瞬斩、掷）——
	var fl: Array = [[0.0, pose("r_wind"), "lin"], [0.44, pose("r_wind"), "out"]]
	var seq := [["r_mid", "r_end"], ["l_mid", "l_end"], ["o_mid", "o_end"], ["u_mid", "u_end"], ["r_mid", "r_end"], ["l_mid", "l_end"]]
	var t := 0.46
	for s: Array in seq:
		fl.append([t + 0.07, pose(s[0]), "in"])
		fl.append([t + 0.14, pose(s[1]), "out"])
		t += 0.19
	fl.append([t + 0.36, pose("o_wind"), "out"])
	fl.append([t + 0.44, pose("o_mid"), "in"])
	fl.append([t + 0.50, pose("o_end"), "snap"])
	fl.append([t + 1.30, pose("o_end"), "lin"])
	c["bu_flurry"] = {"len": t + 1.30, "keys": fl, "trail": [[0.46, t, 1.0], [t + 0.37, t + 0.54, 1.0]], "hit": 0.53, "out": 0.4}
	c["bu_exec"] = {"len": 1.7, "keys": [[0.0, pose("sheath"), "lin"], [0.30, pose("sheath"), "out"], [0.62, _v("sheath", {HIP: Vector3(0, -0.30, 0.0), CHR: Vector3(28, -64, 0)}), "io"], [0.68, pose("l_mid"), "in"], [0.74, pose("l_end"), "out"], [1.7, pose("l_end"), "lin"]],
			"trail": [[0.62, 0.80, 1.0]], "hit": 0.68, "out": 0.35}
	c["bu_cross_a"] = _swing("r_wind", "r_mid", "r_end", 0.26, 0.40, 0.48, 0.60)
	c["bu_cross_b"] = _swing("l_wind", "l_mid", "l_end", 0.10, 0.18, 0.26, 0.90)
	c["throw"] = {"len": 0.9, "keys": [[0.0, pose("t_wind"), "lin"], [0.30, pose("t_wind"), "out"], [0.42, pose("throw"), "snap"], [0.9, pose("throw"), "lin"]], "trail": [], "hit": 0.40, "out": 0.25}
	# —— 换剑 / 格挡 / 受击 / 倒 / 召唤 ——
	var pk: Array = [[0.0, pose("perch"), "lin"]]                  # 一下一下往上拽
	for i in 12:
		pk.append([0.16 + 0.30 * float(i), pose("perch2"), "out"])
		pk.append([0.30 + 0.30 * float(i), pose("perch"), "io"])
	pk.append([99.0, pose("perch"), "lin"])
	c["perch"] = {"len": 99.0, "keys": pk, "trail": [], "hit": 0.0, "out": 0.1}
	c["pull"] = {"len": 0.95, "keys": [[0.0, _v("perch", {MISC: Vector3(0, 0.2, 1)}), "lin"], [0.16, _v("u_mid", {MISC: Vector3(0, 0.6, 1)}), "in"], [0.30, pose("pull_up"), "out"], [0.55, _v("pull_up", {RH: Vector3(0.18, 0.70, -0.08)}), "io"], [0.72, pose("l_end"), "in"], [0.95, pose("l_end"), "out"]],
			"trail": [[0.10, 0.34, 1.0], [0.60, 0.80, 0.8]], "hit": 0.0, "out": 0.25}
	c["guard_a"] = {"len": 0.40, "keys": [[0.0, pose("guard_a"), "lin"], [0.10, _v("guard_a", {HIP: Vector3(0, -0.18, 0.14)}), "snap"], [0.40, pose("guard_a"), "io"]], "trail": [], "hit": 0.0, "out": 0.2}
	c["guard_b"] = {"len": 0.40, "keys": [[0.0, pose("guard_b"), "lin"], [0.10, _v("guard_b", {HIP: Vector3(0, -0.20, 0.12)}), "snap"], [0.40, pose("guard_b"), "io"]], "trail": [], "hit": 0.0, "out": 0.2}
	c["stagger"] = {"len": 1.0, "keys": [[0.0, pose("stagger"), "lin"], [0.12, pose("stagger"), "snap"], [1.0, _v("stagger", {CHR: Vector3(-12, 14, 4), HIP: Vector3(0, -0.14, 0.12)}), "io"]], "trail": [], "hit": 0.0, "out": 0.25}
	c["kneel"] = {"len": 99.0, "keys": [[0.0, pose("stagger"), "lin"], [0.45, pose("kneel"), "in"], [99.0, pose("kneel"), "lin"]], "trail": [], "hit": 0.0, "out": 0.4}
	c["die"] = {"len": 99.0, "keys": [[0.0, pose("stagger"), "lin"], [0.8, pose("stagger"), "io"], [1.6, pose("kneel"), "in"], [3.2, pose("kneel"), "lin"], [4.4, pose("kneel_up"), "io"], [99.0, pose("kneel_up"), "lin"]], "trail": [], "hit": 0.0, "out": 0.4}
	c["raise"] = {"len": 99.0, "keys": [[0.0, pose("raise"), "lin"], [0.3, pose("raise"), "out"], [99.0, pose("raise"), "lin"]], "trail": [], "hit": 0.0, "out": 0.4}
	c["spread"] = {"len": 99.0, "keys": [[0.0, pose("spread"), "lin"], [99.0, pose("spread"), "lin"]], "trail": [], "hit": 0.0, "out": 0.4}
	c["o_hold"] = {"len": 99.0, "keys": [[0.0, pose("o_wind"), "lin"], [99.0, pose("o_wind"), "lin"]], "trail": [], "hit": 0.0, "out": 0.3}
	c["o_fin"] = {"len": 1.6, "keys": [[0.0, pose("o_wind"), "lin"], [0.10, pose("o_mid"), "in"], [0.17, pose("o_end"), "snap"], [1.6, pose("o_end"), "lin"]], "trail": [[0.0, 0.2, 1.0]], "hit": 0.10, "out": 0.4}
	c["hilt"] = {"len": 99.0, "keys": [[0.0, pose("stand_hilt"), "lin"], [99.0, pose("stand_hilt"), "lin"]], "trail": [], "hit": 0.0, "out": 0.4}
	# 登场那一剑：从脚下的剑堆里把剑拔出来 → 举起 → 一斩到底
	c["draw"] = {"len": 4.6, "keys": [[0.0, pose("stand_hilt"), "lin"], [0.7, pose("reach_down"), "io"], [1.35, _v("reach_down", {MISC: Vector3(0, 0.2, 1), HIP: Vector3(0, -0.55, 0.04)}), "io"], [1.75, _v("pull_up", {}), "out"], [2.75, _v("pull_up", {HDR: Vector3(6, 0, 0)}), "io"], [3.05, pose("o_wind"), "io"], [3.35, _v("o_wind", {CHR: Vector3(-28, -14, 0)}), "io"], [3.45, pose("o_mid"), "in"], [3.52, pose("o_end"), "snap"], [4.6, pose("o_end"), "lin"]],
			"trail": [[1.40, 1.85, 1.0], [3.34, 3.56, 1.0]], "hit": 3.48, "out": 0.5}
