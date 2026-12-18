extends RefCounted
## 场景破坏（2026-11-25，TSB 式 PvP 重做）：打斗真的把场景打坏 —— 砸地成坑、把人打进墙里墙就塌、大招犁出一道沟、碎块满天飞、残骸留在地上。
## 全是 static，任何关卡里调都安全；关卡不支持真破坏时退成「只叠表现」（翻起一圈石板 + 碎块），什么都没接上时静默不做。
##
## 接口（战斗脚本只调这几个）：
##   Destruct.blast(pos, radius, power, dir, opts) -> bool   球形爆破：地形削出碗形坑、半径内能坏的方块打碎 / 切开、碎块顺着 dir 飞、扬尘、留残骸。
##                                                            返回有没有真的打坏东西。opts：remote（别人那边同步来的，不再广播）、quiet（只改场景不放表现）、
##                                                            depth_k（坑深的系数，默认 1；撞墙那种只想打墙的给小一点）、hook（Vfx.quake 进来的：表现减半）
##   Destruct.trench(from, to, width, power)                 沿线犁一道沟（觉醒大招的拳劲 / 剑气）：沿途的方块打碎（涩谷交给关卡的 dx_city_trench）
##   Destruct.body_crash(pos, vel, body_r) -> bool           有人被打飞撞上墙 / 地面：按速度砸出洞或坑。true = 撞穿了（调用方让人接着飞），
##                                                            false = 没穿（按原来的撞墙 / 坠地处理）
## 另外 Vfx.terrain_hook（vfx.gd 的 quake()：现有的砸地 / 击飞 / 坠地追击都会调）在涩谷 / 擂台上接到 blast 上，那些招式不用改就有真坑。
##
## 几种关卡（mode() 的值；1、2 号空着：原来是新图沙海古墟 / 天工秘所的方块真破坏、老大世界自己的炸坑，2026-12-10 随关卡一起删了）：
##   3 别的（主城 / 试剑台 / 剑冢）：地面是整张静态网格，挖不了 —— 只叠表现（destruct_fx.gd 的 rim）。
##     例外：主城两侧的擂台台面能真碎（scripts/arena_floor.gd：把那一格的顶面收掉、底下露出现拼的坑，30 秒后自己复原），
##     Vfx.quake 在擂台上也接过来了；真人对打时走擂台自己的联机节点（arena_net.gd）同步
##   4 涩谷城市（scripts/city/）：楼走 DK 通用破坏（打成体素、打穿承重整段坍塌），关卡自己算（dx_city_blast / dx_city_trench）
## 联机：谁打坏的谁广播一条操作（net.gd 末尾的 dx_send / _dx），各机照同一套规则各自算；收到的走 net_apply，
##   一串按顺序重放走 net_replay（net.gd 的 _dx_sync）。同一处连着炸的结果是幂等的（坑按「爆点 + 半径」定深，不累加）。
## 关卡这边：进图时 Destruct.attach(level)、退图时 Destruct.detach(level)（city_level.gd / arena_floor.gd 已接）。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const Fx := preload("res://scripts/destruct_fx.gd")
const Bk := preload("res://scripts/breakable/bk.gd")      # 2026-12-14 可破坏建筑通用接口：登记在册的独栋房子跟着 blast 一起挨炸

const R_MAX := 8.0              # 一次爆破最大半径（各机一样大：手机档只少放碎块，坑不能比别人小，否则联机两边对不上）
const MERGE_T := 0.2            # 这么短的时间里同一处再炸：并掉
const CRASH_MIN := 10.0         # 撞上去不到这个速度：不算
const PIERCE_SPD := 20.0        # 撞墙超过这个速度：撞穿
const TRENCH_MAX := 64.0
const SHALLOW := 0.3            # 「浅坑」那一档的坑深系数

static var on := not OS.get_cmdline_user_args().has("--no-destruct")     # 总开关（对照 / 排查用：命令行加 --no-destruct = 回到「不破坏场景」）
static var stat := {"blasts": 0, "trenches": 0, "crashes": 0, "pierced": 0, "merged": 0, "remote": 0, "cells": 0, "boxes": 0, "last_ms": 0.0, "max_ms": 0.0}
static var _stack: Array = []   # [[关卡, opts], ...]：后接的在上面，撤掉以后回到前一个
static var _lv: Node = null
static var _net: Node = null
static var _mode := 3
static var _fx: Fx = null
static var _floor := Callable()
static var _tiles: Node = null  # 模式 3 下：有「能碎的台面」的关卡（arena_floor.gd，dx_tiles(pos, r) -> {cells, y, cols}）
static var _hooked := false
static var _recent: Array = []  # [位置, 半径, 模拟微秒, 结果]
static var _clock: MergeClock


# 本地合并只防同一招的重复触发，暂停期间不能过期。按物理步累计后再取整，避免逐帧舍入吃掉边界。
# 服务端已编号的重放不进这条路径，四个 50 毫秒批次也不能被本地合并成一炸。
class MergeClock extends Node:
	var elapsed := 0.0

	func _physics_process(delta: float) -> void:
		elapsed += delta

	func micros() -> int:
		return roundi(elapsed * 1000000.0)


# ---------- 接关卡 ----------

## 进图：这一关接上。opts：net（联机节点，缺省取 level.net）、floor（只叠表现的关卡给：func(x, z, y) -> 脚下多高）
static func attach(level: Node, opts := {}) -> void:
	if level == null:
		return
	for e: Array in _stack:
		if is_instance_valid(e[0]) and e[0] == level:
			return
	_stack.append([level, opts])
	_use(level, opts)


static func detach(level: Node) -> void:
	for i in range(_stack.size() - 1, -1, -1):
		var l: Variant = (_stack[i] as Array)[0]
		if not is_instance_valid(l) or l == level:
			_stack.remove_at(i)
	if _lv == null or not is_instance_valid(_lv) or _lv == level:
		if _stack.is_empty():
			_use(null, {})
		else:
			var top: Array = _stack.back()
			_use(top[0], top[1])


static func _use(level: Node, opts: Dictionary) -> void:
	if _hooked:
		Vfx.terrain_hook = Callable()
		_hooked = false
	_lv = level
	_tiles = null
	_net = null
	_floor = Callable()
	_mode = 3
	_recent.clear()
	# 切图重建本地时间原点，避免上一关的合并记录跨进下一关。
	if is_instance_valid(_clock):
		_clock.queue_free()
	_clock = null
	if level != null:
		_clock = MergeClock.new()
		_clock.process_mode = Node.PROCESS_MODE_PAUSABLE
		level.add_child(_clock)
		fx()          # 进图就把碎块那张网格建好（材质头一回用要现编，赶在载入黑场里）
		var nv: Variant = opts.get("net", level.get("net"))
		_net = nv as Node if nv != null and is_instance_valid(nv) else null
		if level.has_method("dx_city_blast"):
			# 2026-12-09 涩谷关卡（scripts/city/）：楼走 DK 打坏、打穿承重整段坍塌，关卡自己算（dx_city_blast / dx_city_trench）
			_mode = 4
			_floor = Callable(level, "floor_at")
			Vfx.terrain_hook = func(p: Vector3, r: float) -> bool: return blast(p, r, 1.0, Vector3.ZERO, {"hook": true})
			_hooked = true
		else:
			_floor = opts.get("floor", Callable())
			if level.has_method("dx_tiles"):
				_tiles = level
				Vfx.terrain_hook = func(p: Vector3, r: float) -> bool: return blast(p, r, 1.0, Vector3.ZERO, {"hook": true})
				_hooked = true
	if _fx != null and is_instance_valid(_fx):
		_fx.clear()
		_fx.floor_fn = _floor if _floor.is_valid() else Callable(_auto_floor)
		_fx.set_material(null)


## 现在是哪一种：3 只叠表现 / 4 涩谷城市（楼体素化 + 坍塌，scripts/city/）；1、2 号空着（原新图 / 老大世界，已删）
static func mode() -> int:
	return _mode if _lv != null and is_instance_valid(_lv) else 3


## 整关体素化、楼能按体素打坏的关卡（模式 4）；别的关卡返回 null。scripts/breakable/bk.gd 探路（飞行撞楼）用
static func voxel_level() -> Node:
	return _lv if mode() == 4 else null


static func fx() -> Fx:
	if _fx != null and is_instance_valid(_fx):
		return _fx
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	_fx = Fx.new()
	_fx.floor_fn = _floor if _floor.is_valid() else Callable(_auto_floor)
	Vfx.root.add_child(_fx)
	return _fx


static var _rig: Node = null

## 没接关卡的地方问地面：镜头那边的 floor_fn（主城 / 试剑台都给了）；问不到就当在原地那么高
static func _auto_floor(x: float, z: float, y: float) -> float:
	if _rig == null or not is_instance_valid(_rig):
		_rig = null
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			var c3 := Vfx.root.get_viewport().get_camera_3d()
			if c3 != null and c3.get_parent() is CameraRig:
				_rig = c3.get_parent()
	if _rig != null:
		var ff: Callable = (_rig as CameraRig).floor_fn
		if ff.is_valid():
			return float(ff.call(x, z))
	return y - 0.5 if y < 1.0e8 else 0.0


static func _ground(pos: Vector3) -> float:
	if _floor.is_valid():
		return float(_floor.call(pos.x, pos.z, pos.y + 1.0))
	var f := _auto_floor(pos.x, pos.z, 1.0e9)
	return f if _rig != null else pos.y


# ---------- 三个接口 ----------

## 球形爆破。见文件头
static func blast(pos: Vector3, radius: float, power := 1.0, dir := Vector3.ZERO, opts := {}) -> bool:
	if not on:
		return false
	var f := fx()
	if f == null:
		return false
	var remote: bool = opts.get("remote", false)
	var quiet: bool = opts.get("quiet", false)
	var hook: bool = opts.get("hook", false)
	var r := clampf(radius, 1.0, R_MAX)
	power = clampf(power, 0.3, 2.5)
	# 未挂关卡时没有可暂停的模拟时间源，不能把所有爆点永久并进第一个。
	var local_clock := not remote and is_instance_valid(_clock)
	var now := _clock.micros() if local_clock else 0
	if local_clock:
		# 同一处连着炸（一招多段、Vfx.crater 和技能脚本各调一次）：并掉
		for i in range(_recent.size() - 1, -1, -1):
			var e: Array = _recent[i]
			if now - int(e[2]) > roundi(MERGE_T * 1000000.0):
				_recent.remove_at(i)
			elif (e[0] as Vector3).distance_to(pos) < maxf(1.2, r * 0.35) and r <= float(e[1]) * 1.15:
				stat["merged"] = int(stat["merged"]) + 1
				return bool(e[3])
	var t0 := Time.get_ticks_usec()
	var did := false
	var m := mode()
	# 坑深只有两档（联机只传一个「浅坑」标记）：正常 1.0 / 浅 SHALLOW（撞墙那种主要打墙的）
	var shallow := float(opts.get("depth_k", 1.0)) < 0.99
	if m == 4:
		did = bool(_lv.call("dx_city_blast", pos, r, power, dir, {"quiet": quiet, "hook": hook}))
	# 擂台台面：能真碎（arena_floor.gd）
	if _tiles != null and is_instance_valid(_tiles):
		var tr: Dictionary = _tiles.call("dx_tiles", pos, r)
		var tn := int(tr.get("cells", 0))
		if tn > 0:
			did = true
			stat["cells"] = int(stat["cells"]) + tn
			if not quiet:
				var tp := Vector3(pos.x, float(tr["y"]), pos.z)
				f.burst(tp, dir, tr["cols"], int(clampf(float(tn) * 2.2, 5.0, 24.0) * (0.5 if Vfx.lite else 1.0) * (0.6 if hook else 1.0)),
						6.0 + r, clampf(0.4 + r * 0.08, 0.45, 0.95), r * 0.4)
				if not hook:
					Vfx.dust(tp + Vector3(0.0, 0.1, 0.0), 6 if Vfx.lite else 12, 4.0 + r * 0.5, 1.2 + r * 0.12)
	# 2026-12-14 登记在册的独栋房子 / 墙（scripts/breakable/bk.gd 的通用接口）：够得着的一起挨这一炸，联机跟着下面的 _send 同步
	if Bk.on_blast(pos, r, power, dir, quiet):
		did = true
	# 挖不了的地面：只叠表现。Vfx.quake 进来的不管（返回 false，vfx.gd 照旧贴它那圈地裂）
	if not did and not hook and not quiet:
		var gy2 := _ground(pos)
		if pos.y - gy2 <= r * 0.75 + 0.8:
			var gp := Vector3(pos.x, gy2, pos.z)
			f.rim(gp, r * 0.8, opts.get("colors", _plain_cols()), power)
			Vfx.dust(gp + Vector3(0.0, 0.1, 0.0), 6 if Vfx.lite else 12, 4.0 + r * 0.5, 1.2 + r * 0.12)
	if not remote and (did or not hook_only_fx(m, hook)):
		_send(2 if shallow else 0, pos, dir, r, power)
	if did and not quiet:
		var bn := "brk_concrete_l" if r >= 4.5 else "brk_concrete_s"
		if SfxLib.since(bn) > 90:      # 一招多段连着炸：隔开放
			SfxLib.play_at(bn, pos, (-5.0 if r >= 4.5 else -9.0) - (3.0 if hook else 0.0), randf_range(0.92, 1.08), 18.0, 150.0)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	stat["blasts"] = int(stat["blasts"]) + 1
	stat["last_ms"] = ms
	stat["max_ms"] = maxf(float(stat["max_ms"]), ms)
	if remote:
		stat["remote"] = int(stat["remote"]) + 1
	elif local_clock:
		_recent.append([pos, r, now, did])
	return did


## 只叠表现的关卡里 Vfx.quake 进来的那种什么都没做，不用广播
static func hook_only_fx(m: int, hook: bool) -> bool:
	return m == 3 and hook


## 这一带地面方块的颜色（雷神终结的黑洞从地上吸起来的方块用；一组灰石色。pos 留着：哪天关卡能问地形颜色再接）
static func ground_cols(_pos: Vector3) -> Array:
	return _plain_cols()


static func _plain_cols() -> Array:
	return [Color(0.56, 0.53, 0.5), Color(0.44, 0.42, 0.4), Color(0.66, 0.62, 0.57), Color(0.36, 0.34, 0.33)]


## 沿线犁一道沟。opts：remote / quiet（同 blast）
static func trench(from: Vector3, to: Vector3, width: float, power := 1.0, opts := {}) -> void:
	if not on:
		return
	var f := fx()
	if f == null:
		return
	var remote: bool = opts.get("remote", false)
	var quiet: bool = opts.get("quiet", false)
	var d := to - from
	var ln := d.length()
	if ln < 0.5:
		blast(from, width * 0.5, power, Vector3.ZERO, opts)
		return
	var pl := _trench_plan(from, to, width)
	to = pl[0]
	var r: float = pl[1]
	power = clampf(power, 0.3, 2.5)
	stat["trenches"] = int(stat["trenches"]) + 1
	var m := mode()
	if not remote:
		_send(1, from, to, width, power)
	var n: int = pl[2]
	if m == 4:
		_lv.call("dx_city_trench", from, to, width, power)
	elif not quiet:
		var k := clampi(n / 2, 2, 5 if Vfx.lite else 9)
		for i in k:
			var p3 := from.lerp(to, float(i) / float(k - 1))
			var gy3 := _ground(p3)
			if p3.y - gy3 <= r * 0.75 + 1.0:
				f.rim(Vector3(p3.x, gy3, p3.z), r * 0.7, _plain_cols(), power * 0.7)


## 沟分成几段、每段多大（本机做的和重放的要算出同一组）：返回 [终点, 半径, 段数]
static func _trench_plan(from: Vector3, to: Vector3, width: float) -> Array:
	var d := to - from
	var ln := minf(d.length(), TRENCH_MAX)
	var end := from + d.normalized() * ln
	var r := clampf(width * 0.5, 1.2, 4.0)
	return [end, r, clampi(int(ceilf(ln / maxf(r * 1.1, 1.6))) + 1, 2, 36)]


## 有人被打飞撞上墙 / 地面。见文件头
static func body_crash(pos: Vector3, vel: Vector3, body_r := 0.6) -> bool:
	if not on:
		return false
	var spd := vel.length()
	if spd < CRASH_MIN or fx() == null:
		return false
	var dn := vel / spd
	var m := mode()
	stat["crashes"] = int(stat["crashes"]) + 1
	if m == 4:
		# 城市：撞上楼 → 砸个洞，够快就撞穿接着飞
		var probe4 := pos + dn * (body_r + 0.5)
		if bool(_lv.call("solid_at", probe4)) and probe4.y > float(_lv.call("ground", probe4.x, probe4.z)) + 0.3:
			var hit4 := blast(probe4, clampf(1.4 + spd / 24.0, 1.8, 3.6), clampf(spd / 28.0, 0.6, 1.6), dn)
			if hit4 and spd >= PIERCE_SPD:
				stat["pierced"] = int(stat["pierced"]) + 1
				return true
			return false
	var gy := _ground(pos)
	if pos.y - gy <= body_r + 0.8 and dn.y < -0.2:
		blast(Vector3(pos.x, gy + 0.2, pos.z), clampf(1.6 + spd / 22.0, 2.0, 4.5), clampf(spd / 30.0, 0.6, 1.4), Vector3(dn.x, 0.0, dn.z) * 0.5)
	return false


# ---------- 联机 ----------

static func _send(kind: int, a: Vector3, b: Vector3, r: float, power: float) -> void:
	var nn := _net
	if (nn == null or not is_instance_valid(nn)) and _lv != null and is_instance_valid(_lv) and _lv.has_method("dx_net"):
		nn = _lv.call("dx_net")       # 擂台：对决自己的联机节点，打起来才有
	if nn != null and is_instance_valid(nn) and nn.has_method("dx_send"):
		nn.call("dx_send", kind, a, b, r, power)


## net.gd 收到别人那边的一条操作（kind 0 爆破：a 位置 b 去向；2 爆破（浅坑）；1 犁沟：a 起点 b 终点 r 宽）
static func net_apply(kind: int, a: Vector3, b: Vector3, r: float, power: float, quiet := false) -> void:
	if kind == 1:
		trench(a, b, r, power, {"remote": true, "quiet": quiet})
	elif kind == 0 or kind == 2:
		blast(a, r, power, b, {"remote": true, "quiet": quiet, "depth_k": SHALLOW if kind == 2 else 1.0})


## 中途加入 / 房主回到自己留着的房间：把这间房已有的操作按顺序重放（不放表现）
static func net_replay(list: Array) -> int:
	var n := 0
	for e: Variant in list:
		var a: Array = e
		if a.size() >= 5:
			net_apply(int(a[0]), a[1], a[2], float(a[3]), float(a[4]), true)
			n += 1
	return n
