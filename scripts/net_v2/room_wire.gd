extends RefCounted
## NET-01 房间转发的打包与核对。上行把 net.gd 远程调用的参数打成 base64；下行逐个核对类型、范围和长度，
## 核对不过返回空，由 room_net 丢弃并记数。别人的客户端可能是改过的，任何参数都不能直接进画面代码。
## 故意不写 class_name。

const B64_MAX := 2048
const POS_MAX := 100000.0

## 画面类（服务端不看内容）/ 伤害类（要带伤害数）。不在这两张表里的方法房间里不发也不收
const VISUAL := ["_proj", "_fx", "_pvp", "_announce", "_ext", "_ext_u", "_hero_fx", "_sum_state", "_clash", "_clash_push", "_dhold"]
const DAMAGE := ["_hit", "_hit_res", "_sum_hit"]
## 丢了也没关系的：排队久了就不补发
const LOOSE := ["_proj", "_fx", "_ext_u", "_hero_fx", "_sum_state", "_clash_push"]
## 只有最新一条有用的
const LATEST := ["_ext_u", "_sum_state", "_clash_push"]

## 参数表：每个字母一个参数，后面的问号 = 可以不带。
## i 整数 · f 小数 · b 真假 · v 位置（招式画面的方向有时借来装另一个点，也按位置核） · d 方向或速度 · s 短字串 · t 播报文字 · r 目标引用 · o 飞剑参数 · e 命中附加表 · a 纯数据数组
const SPEC := {
	"_proj": "ivrvov?", "_fx": "ivi", "_pvp": "ifv", "_announce": "tt", "_ext": "sa", "_ext_u": "sa",
	"_hero_fx": "ivvfv?", "_sum_state": "a", "_clash": "if", "_clash_push": "f", "_dhold": "if",
	"_hit": "fdfbsbe?", "_hit_res": "iv", "_sum_hit": "ifdb",
}

## 飞剑参数按下标过网（省字节）：名字 → [类型, 下限, 上限]。只能往后加
const OPTS := [
	["color", "c"], ["speed", "f", 0.0, 600.0], ["hold", "f", 0.0, 6.0], ["turn", "f", 0.0, 60.0], ["straight", "b"], ["sfx", "b"],
	["life", "f", 0.05, 8.0], ["path", "i", 0, 8], ["art", "i", 0, 64], ["lite", "b"], ["radius", "f", -1.0, 20.0], ["fx", "s"],
	["chain", "i", 0, 8], ["scale", "f", 0.05, 8.0], ["style", "i", 0, 64], ["tw", "f", 0.0, 2.0], ["tl", "f", 0.0, 3.0],
	["light", "b"], ["phase", "f", -100.0, 100.0], ["helix_r", "f", -20.0, 20.0], ["px", "f", -1.0, 1.0], ["ramp", "f", -50.0, 50.0],
	["end", "v"], ["dir0", "d"], ["emerge", "b"], ["emerge_t", "f", 0.0, 5.0],
]
const EXT_KEYS := {"brk": "b", "inh": "b", "chip": "b", "pstun": "f", "freeze": "f", "sup": "f", "sum": "i"}

static var _opt_at := {}


# ---------------------------------------------------------------- 上行

## 参数数组 → base64；太长或带了对象返回空串
static func encode(args: Array) -> String:
	if not plain(args, 0):
		return ""
	var s := Marshalls.raw_to_base64(var_to_bytes(args))
	return s if s.length() <= B64_MAX else ""


static func pack_opts(opts: Dictionary) -> Dictionary:
	if _opt_at.is_empty():
		for i in OPTS.size():
			_opt_at[OPTS[i][0]] = i
	var out := {}
	for k: Variant in opts.keys():
		if _opt_at.has(k):
			out[int(_opt_at[k])] = opts[k]
	return out


## 位置厘米、朝向毫弧度、速度厘米每秒，全是整数
static func state(pos: Vector3, yaw: float, vel: Vector3, hp: float, st: int, realm: int, lv: int, flags: int, pose: String, pose_n: int) -> Array:
	if not pos.is_finite() or not vel.is_finite() or not is_finite(yaw) or not is_finite(hp):
		return []
	var p := pos.clamp(Vector3.ONE * -90000.0, Vector3.ONE * 90000.0) * 100.0
	p.y = clampf(p.y, -900000.0, 900000.0)
	var v := vel.limit_length(9000.0) * 100.0
	# 还活着就不能报 0，不然服务端当场判死
	var h := clampi(roundi(hp * 10000.0), 1 if hp > 0.0 else 0, 10000)
	return [roundi(p.x), roundi(p.y), roundi(p.z), roundi(wrapf(yaw, -PI, PI) * 1000.0), roundi(v.x), roundi(v.y), roundi(v.z),
			h, clampi(st, 0, 255), clampi(realm, 0, 255), clampi(lv, 0, 255), flags & 0xffffffff, pose.left(24), pose_n & 0xffff]


# ---------------------------------------------------------------- 下行

## base64 → 数组；解不开或不是数组返回 null
static func decode(b64: Variant) -> Variant:
	if not (b64 is String):
		return null
	var s: String = b64
	if s.length() < 8 or s.length() > B64_MAX or s.length() % 4 != 0:
		return null
	var raw := Marshalls.base64_to_raw(s)
	# 先看类型号（28 = 数组），免得随便一包都让引擎报一行解码错误
	if raw.size() < 8 or raw.decode_u32(0) != TYPE_ARRAY:
		return null
	var v: Variant = bytes_to_var(raw)
	return v if v is Array else null


## 核对并整理一次远程调用的参数。返回可以直接 callv 的数组；不合格返回 null
static func check(method: String, args: Array) -> Variant:
	if not SPEC.has(method):
		return null
	var spec: String = SPEC[method]
	var out: Array = []
	var at := 0
	var i := 0
	while i < spec.length():
		var kind := spec[i]
		var optional := i + 1 < spec.length() and spec[i + 1] == "?"
		i += 2 if optional else 1
		if at >= args.size():
			if optional:
				break
			return null
		var got: Variant = _take(kind, args[at])
		if got == null:
			return null
		out.append(got)
		at += 1
	if at < args.size() or not _ranges(method, out):
		return null
	return out


static func _take(kind: String, v: Variant) -> Variant:
	match kind:
		"i":
			return v if v is int and absi(v) <= 0x7fffffff else null
		"f":
			if v is int or v is float:
				var f := float(v)
				return f if is_finite(f) and absf(f) <= 1.0e12 else null
		"b":
			return v if v is bool else null
		"v":
			return v if v is Vector3 and (v as Vector3).is_finite() and (v as Vector3).length() < POS_MAX else null
		"d":
			return v if v is Vector3 and (v as Vector3).is_finite() and (v as Vector3).length() < 1000.0 else null
		"s":
			return str(v) if (v is String or v is StringName) and str(v).length() <= 24 else null
		"t":
			return v if v is String and (v as String).length() <= 200 else null
		"c":
			if v is Color:
				var c: Color = v
				if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a) and maxf(absf(c.r), maxf(absf(c.g), absf(c.b))) <= 32.0:
					return c
		"r":
			if v is Array and (v as Array).size() in [1, 2, 3]:
				for n: Variant in v:
					if not (n is int):
						return null
				# 只认玩家。怪是各人本地的，编号对不上
				return [1, int(v[1])] if int(v[0]) == 1 and (v as Array).size() == 2 else [0]
		"o":
			return _opts(v)
		"e":
			return _ext(v)
		"a":
			return v if v is Array and plain(v, 0) else null
	return null


static func _opts(v: Variant) -> Variant:
	if not (v is Dictionary) or (v as Dictionary).size() > OPTS.size():
		return null
	var out := {}
	for k: Variant in (v as Dictionary).keys():
		if not (k is int) or k < 0:
			return null
		if k >= OPTS.size():
			continue      # 新版本加的，老版本不认，照画
		var row: Array = OPTS[k]
		var got: Variant = _take(row[1], v[k])
		if got == null:
			return null
		if row.size() == 4:
			got = clampf(got, row[2], row[3]) if row[1] == "f" else clampi(got, row[2], row[3])
		out[row[0]] = got
	return out


static func _ext(v: Variant) -> Variant:
	if not (v is Dictionary) or (v as Dictionary).size() > 16:
		return null
	var out := {}
	for k: Variant in (v as Dictionary).keys():
		if not (k is String):
			return null
		if EXT_KEYS.has(k):
			var got: Variant = _take(EXT_KEYS[k], v[k])
			if got == null:
				return null
			out[k] = got
	return out


static func _ranges(method: String, a: Array) -> bool:
	match method:
		"_proj":
			return a[0] >= 0 and a[0] <= 4
		"_fx":
			return a[0] >= 0 and a[0] < 64
		"_pvp", "_clash":
			return a[0] >= 0 and a[0] <= 3
		"_dhold", "_hit_res":
			return a[0] >= 0 and a[0] <= 8
		"_hero_fx":
			return a[0] >= 0 and a[0] < 100000
		"_hit":
			return a[0] >= 0.0 and a[4] in ["", "fwd", "up", "down"] and absf(a[2]) <= 200.0
		"_sum_hit":
			return a[1] >= 0.0
		"_sum_state":
			return _summon(a[0])
	return true


## 飞龙状态：[编号, 龙头, 速度, 阶段位, 气血, 事件, 熟练, 境界, 气血上限]，照 dragon_summon.net_state 会直接取用的几格核对
static func _summon(st: Array) -> bool:
	if st.size() < 8 or st.size() > 12 or not (st[0] is int) or not (st[1] is Vector3) or not (st[2] is Vector3) \
			or not (st[3] is int) or not (st[5] is Array) or (st[5] as Array).size() > 8:
		return false
	if (st[2] as Vector3).length() > 1000.0:
		return false
	for e: Variant in st[5]:
		if not (e is Array) or (e as Array).size() != 4 or not (e[0] is int) or not (e[1] is int) or not (e[2] is Vector3) or not (e[3] is Vector3):
			return false
	for i: int in [4, 6, 7, 8]:
		if i < st.size() and not (st[i] is int or st[i] is float):
			return false
	return true


## 只有基本类型、有限小数、层数和个数都不大
static func plain(v: Variant, depth: int) -> bool:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return true
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return str(v).length() <= 256
		TYPE_VECTOR2:
			return (v as Vector2).is_finite()
		TYPE_VECTOR3:
			return (v as Vector3).is_finite() and (v as Vector3).length() < POS_MAX
		TYPE_COLOR:
			var c: Color = v
			return is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)
		TYPE_PACKED_BYTE_ARRAY:
			return (v as PackedByteArray).size() <= 1024
		TYPE_ARRAY:
			if depth > 4 or (v as Array).size() > 64:
				return false
			for e: Variant in v:
				if not plain(e, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if depth > 4 or (v as Dictionary).size() > 48:
				return false
			for k: Variant in v:
				if not plain(k, depth + 1) or not plain(v[k], depth + 1):
					return false
			return true
	return false
