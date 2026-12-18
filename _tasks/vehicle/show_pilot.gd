extends RefCounted
## VH-01 演出 · 自动驾驶（第二版）：只喂 vh_sim 的 in_* 输入，物理照常算 —— 录出来就是玩家能开出来的样子。故意不写 class_name。
## 1. 走线：在路宽里解「最小曲率线」（多尺度松弛，四阶差分模板），弯前贴外、弯心贴内、出弯放外。
## 2. 车速：按走线曲率给每米限速（抓地弯按前轴抓地，漂移弯按漂移侧向力），再倒推刹车距离。
## 3. 漂移：半径 < drift_r、转过 28 度以上的弯都漂 —— 入弯点拉一下手刹甩尾；漂着的时候按需要的转弯量连续调方向（不是打满）；
##    左右连着的弯反打 + 点手刹直接换边；弯快走完时方向回中，车自己收回来。
## 4. 氮气：出弯有黄氮就放；前面直、还有提速空间就开蓝氮。
## 5. 手感：方向、油门都限速平滑；刹车一踩至少 0.5 秒（短促点一下会被当成点刹起漂）。

var C := PackedVector3Array()        # 路中心线（1 米一点）
var N := PackedVector3Array()        # 左法线
var O := PackedFloat32Array()        # 走线离中心偏多少（左正）
var W := PackedVector2Array()        # 每点左右各有多宽的路面
var L := PackedVector3Array()        # 走线
var K := PackedFloat32Array()        # 走线曲率（左转正）
var V := PackedFloat32Array()        # 计划车速
var D := PackedInt32Array()          # 第几个漂移弯（-1 = 不漂）
var Z: Array = []                    # 漂移弯 [起, 止, 方向]
var half := 4.0
var lim := 2.5
var idx := 0
var done := false
var cap := 44.0
var drift_r := 200.0
var drift_deg := 14.0
var shift := Vector3.ZERO            # 关卡折回坐标时累计的偏移
var fuel := true                     # 演出：每漂完一个弯补满蓝罐、按漂了多久给黄氮档位（玩家自己开时这两样要靠漂移慢慢攒）
var _dr_len := 0.0
var stat := {"drift_t": 0.0, "nos_t": 0.0, "flip": 0, "st_rate": 0.0, "rev": 0, "t": 0.0, "_d": 0.0}
var _t: Dictionary
var _st := 0.0
var _st_v := 0.0
var _want := 0.0
var _gas := 0.0
var _hand_t := 0.0
var _hand_dir := 0.0
var _brk_hold := 0.0
var _entered := -1                   # 最后一个已经甩进去的漂移弯
var _since_dr := 9.0
var _last_sv := 0.0


## bounds：每个路点左右各有多宽的路面（空 = 两边都是 w/2）
func setup(path: PackedVector3Array, w: float, t: Dictionary, margin := 1.3, bounds := PackedVector2Array()) -> void:
	_t = t
	half = w * 0.5
	lim = maxf(half - margin, 0.0)
	var hb := Vector2(half, half)
	C.clear()
	W.clear()
	C.append(path[0])
	W.append(bounds[0] if not bounds.is_empty() else hb)
	var carry := 0.0
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		if d < 1e-4:
			continue
		var u := 1.0 - carry
		while u <= d:
			C.append(a.lerp(b, u / d))
			W.append(bounds[i - 1].lerp(bounds[i], u / d) if not bounds.is_empty() else hb)
			u += 1.0
		carry = d - (u - 1.0)
	var n := C.size()
	N.resize(n)
	for i in n:
		var a := C[maxi(i - 2, 0)]
		var b := C[mini(i + 2, n - 1)]
		var f := Vector2(b.x - a.x, b.z - a.z).normalized()
		N[i] = Vector3(f.y, 0.0, -f.x)
	# ---- 最小曲率线：X_i 往 (4(X_{i-s}+X_{i+s}) - (X_{i-2s}+X_{i+2s}))/6 拉，夹在路宽里；粗尺度先定大形，细尺度收光滑
	O.resize(n)
	O.fill(0.0)
	var cx := PackedFloat32Array()
	var cz := PackedFloat32Array()
	var nx := PackedFloat32Array()
	var nz := PackedFloat32Array()
	for i in n:
		cx.append(C[i].x)
		cz.append(C[i].z)
		nx.append(N[i].x)
		nz.append(N[i].z)
	# 能走的横向范围：左右各留 margin；太窄（两边加起来不够）就夹在正中
	var lo_b := PackedFloat32Array()
	var hi_b := PackedFloat32Array()
	lo_b.resize(n)
	hi_b.resize(n)
	for i in n:
		var lo := -(W[i].y - margin)
		var hi := W[i].x - margin
		if lo > hi:
			lo = (W[i].x - W[i].y) * 0.5
			hi = lo
		lo_b[i] = lo
		hi_b[i] = hi
		O[i] = clampf(0.0, lo, hi)
	for s: int in [24, 12, 6, 3, 2]:
		for it in 36:
			for i in range(2 * s, n - 2 * s):
				var a1 := i - s
				var b1 := i + s
				var a2 := i - 2 * s
				var b2 := i + 2 * s
				var tx := (4.0 * (cx[a1] + nx[a1] * O[a1] + cx[b1] + nx[b1] * O[b1]) - (cx[a2] + nx[a2] * O[a2] + cx[b2] + nx[b2] * O[b2])) / 6.0
				var tz := (4.0 * (cz[a1] + nz[a1] * O[a1] + cz[b1] + nz[b1] * O[b1]) - (cz[a2] + nz[a2] * O[a2] + cz[b2] + nz[b2] * O[b2])) / 6.0
				var o := (tx - cx[i]) * nx[i] + (tz - cz[i]) * nz[i]
				O[i] = clampf(O[i] + 0.7 * (o - O[i]), lo_b[i], hi_b[i])
	L.resize(n)
	for i in n:
		L[i] = C[i] + N[i] * O[i]
	K = _smooth(_curv(L), 2.0)
	# ---- 漂移弯
	D.resize(n)
	D.fill(-1)
	Z.clear()
	var i0 := -1
	var sg := 0.0
	for i in n + 1:
		var on := i < n and absf(K[i]) > 1.0 / drift_r and (i0 < 0 or signf(K[i]) == sg)
		if on and i0 < 0:
			i0 = i
			sg = signf(K[i])
		elif not on and i0 >= 0:
			var turn := 0.0
			for j in range(i0, i):
				turn += K[j]
			if absf(turn) > deg_to_rad(drift_deg):
				# 同方向、隔得很近的上一个弯：并成一个（不在两弯之间收了又甩）
				if not Z.is_empty() and float(Z[-1][2]) == sg and i0 - int(Z[-1][1]) < 30:
					Z[-1][1] = i
				else:
					Z.append([i0, i, sg])
			i0 = -1
			if i < n and absf(K[i]) > 1.0 / drift_r:
				i0 = i
				sg = signf(K[i])
	for z in Z.size():
		for j in range(maxi(int(Z[z][0]) - 3, 0), mini(int(Z[z][1]) + 2, n)):
			D[j] = z
	# ---- 车速
	var A := float(t["mu_f"]) * 0.90
	var Ad := float(t["d_turn"]) * 0.68
	V.resize(n)
	for i in n:
		var kk := maxf(absf(K[i]), 1e-4)
		V[i] = minf(cap, sqrt((Ad if D[i] >= 0 else A) / kk))
	var B := float(t["brake"]) * 0.50
	for i in range(n - 2, -1, -1):
		var bb := 7.0 if D[i] >= 0 else B      # 漂移里只能靠收油 / 手刹搓速度
		V[i] = minf(V[i], sqrt(V[i + 1] * V[i + 1] + 2.0 * bb))


static func _curv(a: PackedVector3Array) -> PackedFloat32Array:
	var n := a.size()
	var h := PackedFloat32Array()
	h.resize(n)
	for i in n:
		var p := a[maxi(i - 1, 0)]
		var q := a[mini(i + 1, n - 1)]
		h[i] = atan2(q.x - p.x, q.z - p.z)
	var k := PackedFloat32Array()
	k.resize(n)
	for i in n:
		k[i] = wrapf(h[mini(i + 2, n - 1)] - h[maxi(i - 2, 0)], -PI, PI) / 4.0
	return k


static func _smooth(k: PackedFloat32Array, sg: float) -> PackedFloat32Array:
	var n := k.size()
	var r := int(sg * 2.5)
	var w := PackedFloat32Array()
	for j in range(-r, r + 1):
		w.append(exp(-float(j * j) / (2.0 * sg * sg)))
	var o := PackedFloat32Array()
	o.resize(n)
	for i in n:
		var s := 0.0
		var ws := 0.0
		for j in range(-r, r + 1):
			var q := i + j
			if q >= 0 and q < n:
				s += k[q] * w[j + r]
				ws += w[j + r]
		o[i] = s / ws
	return o


func length() -> float:
	return float(L.size())


func _lat(sim: RefCounted, a: PackedVector3Array) -> float:
	var p: Vector3 = (sim.get("pos") as Vector3) - shift
	var q := a[idx]
	var b := a[mini(idx + 1, a.size() - 1)]
	var f := Vector2(b.x - q.x, b.z - q.z).normalized()
	return (p.x - q.x) * f.y - (p.z - q.z) * f.x


## 离走线多远（米）
func off_line(sim: RefCounted) -> float:
	return absf(_lat(sim, L))


## 离路中心线多远（米），出了路面 > half
func off_road(sim: RefCounted) -> float:
	return absf(_lat(sim, C))


## 出了路面多少米（< 0 = 还在路面里）
func over(sim: RefCounted) -> float:
	var lat := _lat(sim, C)
	return maxf(lat - W[idx].x, -lat - W[idx].y)


## 偏在弯内（> 0）还是弯外
func side(sim: RefCounted) -> float:
	return _lat(sim, C) * signf(K[idx])


func _at(i: int) -> Vector3:
	return L[clampi(i, 0, L.size() - 1)]


const BURST_T := [0.0, 0.75, 1.15, 1.7]      # 同 vh_sim
const BURST_A := [0.0, 30.0, 34.0, 40.0]


func _burst_ok(v: float, tier: int) -> bool:
	var ve := minf(v + float(BURST_A[tier]) * float(BURST_T[tier]) * 0.8, float(_t["top"]) * float(_t["nos_top"]))
	var d0 := (v + ve) * 0.5 * float(BURST_T[tier])
	var B := float(_t["brake"]) * 0.5
	var n := V.size()
	for j in range(idx, mini(idx + int(d0 + ve * ve / (2.0 * B)) + 8, n), 3):
		var d := float(j - idx)
		var vv := ve if d <= d0 else sqrt(maxf(ve * ve - 2.0 * B * (d - d0), 0.0))
		if vv > V[j] + 1.0:
			return false
	return true


func drive(sim: RefCounted, dt: float) -> void:
	var n := L.size()
	var p: Vector3 = (sim.get("pos") as Vector3) - shift
	for q in 60:
		if idx + 1 < n and Vector2(L[idx + 1].x - p.x, L[idx + 1].z - p.z).length_squared() < Vector2(L[idx].x - p.x, L[idx].z - p.z).length_squared():
			idx += 1
		else:
			break
	if idx >= n - 6:
		done = true
		sim.set("in_gas", 0.0)
		sim.set("in_brake", 0.7)
		sim.set("in_steer", 0.0)
		sim.set("in_hand", false)
		sim.set("in_nitro", false)
		return
	stat["t"] = float(stat["t"]) + dt
	var v: float = sim.call("speed")
	var vel: Vector3 = sim.get("vel")
	var dr: bool = sim.get("drift")
	var hd := atan2(vel.x, vel.z) if v > 2.0 else float(sim.get("yaw"))
	if fuel and not dr and _since_dr == 0.0 and _dr_len > 0.6:
		sim.set("nitro", maxf(float(sim.get("nitro")), 1.0))
		sim.set("burst", maxf(float(sim.get("burst")), clampf(1.0 + _dr_len * 0.6, 1.0, 3.0)))
	_dr_len = _dr_len + dt if dr else (0.0 if _since_dr > 0.0 else _dr_len)
	_since_dr = 0.0 if dr else _since_dr + dt
	# ---- 自己甩出来的漂移（后驱大油门）：算进它所在 / 紧接着的那个计划弯
	if dr and D[idx] > _entered:
		_entered = D[idx]
	# ---- 下一个还没甩进去的漂移弯
	var zn := -1
	for j in range(idx, mini(idx + 260, n), 2):
		if D[j] > _entered:
			zn = D[j]
			break
	# ---- 走线跟踪：看前方一个点，算出要的曲率
	var ld := (5.0 + v * 0.22) if dr else (4.5 + v * 0.30)
	var tg := _at(idx + int(ld))
	var e := wrapf(atan2(tg.x - p.x, tg.z - p.z) - hd, -PI, PI)
	var kc := 2.0 * sin(e) / ld
	if dr:      # 漂移侧向力建立得慢：加上前方走线曲率做前馈
		kc = 0.55 * kc + 0.45 * K[mini(idx + int(v * 0.35) + 2, n - 1)]
	var want := 0.0
	var hand := false
	var nos := false
	var gas := 1.0
	var brk := 0.0
	var look := mini(idx + int(v * 0.35), n - 1)
	var vp := minf(V[idx], V[look])
	if dr:
		# 漂移：要的曲率 → 要的侧向力占漂移最大侧向力几成 → 往弯里打几成（0.62 成以下就往回带）
		var ddir := float(sim.get("ddir"))
		var ang := float(sim.get("ang"))
		var dn := clampf(absf(ang) / float(_t["d_ang"]), 0.0, 1.25)
		var g := float(sim.get("in_gas"))
		var smax := float(_t["d_turn"]) * (0.30 + 0.70 * minf(dn, 1.0)) * (0.82 + 0.18 * g)
		var frac := kc * ddir * v * v / maxf(smax, 1.0)
		var sd := 0.0
		var z := _entered
		var z_end := int(Z[z][1]) if z >= 0 and z < Z.size() else idx
		var inside := idx <= z_end - int(v * 0.15)
		if frac >= 0.62:
			sd = minf((frac - 0.62) / 0.38, 1.0)
		else:
			sd = maxf((frac / 0.62 - 1.0) / 0.9, -0.30 if inside else -0.55)      # 弯里最多往回带 0.3：再多就是「反打救车」
		if not inside and frac < 0.7:
			sd = 0.0      # 弯走完了：方向回中，车自己收回来
		# 换边：下一个漂移弯反方向、紧接着来
		if zn >= 0 and float(Z[zn][2]) != ddir and int(Z[zn][0]) - idx < int(v * 0.55) + 4:
			_entered = zn
			_hand_t = 0.16
			_hand_dir = float(Z[zn][2])
			stat["flip"] = int(stat["flip"]) + 1
		want = sd * ddir
		if v > vp * 1.12:
			hand = true
			gas = 0.0
		elif v > vp * 1.03:
			gas = 0.2
	else:
		# 抓地：曲率 → 方向（前轴能给的最大曲率归一），加一点横摆阻尼
		var kmax := minf(tan(float(_t["lock"])) / float(_t["L"]), float(_t["mu_f"]) * float(_t["bite"]) / maxf(v * v, 1.0))
		var yr := float(sim.get("yaw_rate"))
		want = clampf(kc / kmax * 1.15 - (yr - v * kc) / maxf(v * kmax, 0.5) * 0.25, -1.0, 1.0)
		# 偏了 / 车头没对正：回走线要的曲率前轴给不出来就先收速度
		var ok_line := absf(_lat(sim, L)) < 1.5 and absf(e) < 0.12
		vp = minf(vp, maxf(sqrt(float(_t["mu_f"]) * 0.9 / maxf(absf(kc), 1e-4)), 12.0))
		# 甩进漂移弯
		var near := zn >= 0 and idx >= int(Z[zn][0]) - int(v * 0.50) - 3
		# 起漂时机：0.45 秒后要的侧向力够漂移那一档了（缓的入弯段不急着甩），或者已经到了弯里
		var ip := mini(idx + int(v * 0.45) + 2, n - 1)
		var need := absf(K[ip]) * v * v > float(_t["d_turn"]) * 0.42 or (zn >= 0 and idx >= int(Z[zn][0]) + 4)
		if near and need and D[ip] == zn and _hand_t <= 0.0 and v > 14.0:
			_entered = zn
			_hand_t = 0.15
			_hand_dir = float(Z[zn][2])
		if v > vp * 1.04 or _brk_hold > 0.0:
			brk = clampf((v - vp) / 5.0, 0.4, 1.0)
			gas = 0.0
			_brk_hold = maxf(_brk_hold - dt, 0.0) if v <= vp * 1.04 else 0.5
		elif v > vp - 0.8:
			gas = 0.55
		if not near and absf(_st) > 0.45:
			gas = minf(gas, 0.62)      # 不在漂移弯：别大油门带大方向（后驱车会自己甩出去）
		# 蓝氮：前面一段直、还有提速空间
		var room := 1e9      # 前面 2 秒内最低的计划车速：放氮气要有加速的余地
		for j in range(idx, mini(idx + int(v * 2.0) + 10, n), 3):
			room = minf(room, V[j])
		if brk == 0.0 and ok_line and v > 16.0 and room > v + 6.0 and _hand_t <= 0.0:
			nos = float(sim.get("nitro")) > 0.08
		# 黄氮：出弯就放 —— 推完以后的车速前面也要接得住
		if _since_dr < 0.9 and ok_line and float(sim.get("burst")) >= 1.0 and _burst_ok(v, mini(int(float(sim.get("burst"))), 3)):
			nos = true
	if _hand_t > 0.0:
		_hand_t -= dt
		hand = true
		want = _hand_dir * 0.85
		gas = 1.0
		brk = 0.0
		_brk_hold = 0.0
	# ---- 平滑：方向带速度上限的二阶跟随，油门限速变化
	var rate := 7.0 if (dr or _hand_t > 0.0) else 3.6
	_want = want if _hand_t > 0.0 else lerpf(_want, want, 1.0 - exp(-dt * (16.0 if dr else 11.0)))      # 滤掉细碎的修正
	var dv := clampf((_want - _st) * 18.0, -rate, rate)
	_st_v = lerpf(_st_v, dv, 1.0 - exp(-dt * 30.0))
	_st = clampf(_st + _st_v * dt, -1.0, 1.0)
	_gas = move_toward(_gas, gas, dt * (6.0 if gas > _gas else 9.0))
	if brk > 0.0:
		_gas = 0.0
	elif not dr and _gas < 0.35 and gas > 0.3:
		_gas = maxf(_gas, 0.35)      # 别从 0 慢慢加过 0.3：那是「补油起漂」的手势
	sim.set("in_steer", _st)
	sim.set("in_gas", _gas)
	sim.set("in_brake", brk)
	sim.set("in_hand", hand)
	sim.set("in_nitro", nos)
	# ---- 统计
	if dr:
		stat["drift_t"] = float(stat["drift_t"]) + dt
	if bool(sim.get("boosting")) or float(sim.get("boost_t")) > 0.0:
		stat["nos_t"] = float(stat["nos_t"]) + dt
	var ds := _st - _last_sv
	stat["st_rate"] = float(stat["st_rate"]) + absf(ds)
	if absf(ds) > 0.002 and signf(ds) != signf(float(stat["_d"])):
		stat["rev"] = int(stat["rev"]) + 1
		stat["_d"] = ds
	_last_sv = _st
