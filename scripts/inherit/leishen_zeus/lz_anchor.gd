extends RefCounted
## 雷神宙斯 · 模块 lz_anchor：雷桩表（DESIGN 第二节「雷桩」：造物落地后留下的插地雷电，6 秒、最多 3 根、超了最老的炸掉；E 的锚点、终结连锁节点）。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、只 preload lz_ids、存对象用 WeakRef、延时走 kit.after、判定不依赖画面节点）。
## 桩在不在只看这张表：位置 / 大小 / 还剩几秒（真实时间）都是数，画面节点 lz_rod 只是跟着演 —— 节点自己没了桩还在（过一会儿这里补建一个不带入地演出的）；
## 表里收掉的那一刻由这里显式 pop 画面节点。kit 每帧最后 tick 这个模块。
##
## 一、kit / 别的模块会调的函数
##   func tick(dt: float, rdt: float) -> void               # 寿命（kit.life_held() 时不走：终结升空那一刻冻结）
##   func add(pos: Vector3, size := IDS.ROD_SIZE, life := IDS.ROD_LIFE, opts := {}) -> int
##                                                          # 【kit.add_rod() 转到这】立一根，返回 id（-1 = 没立成）；满 ROD_MAX 根先炸最老的。
##                                                          #   opts：dir 矛的入射方向（缺省竖着插）· spear 把这根飞来的矛（lz_spear 节点）直接交给桩 · quiet 不放入地的那一下
##   func add_rod(pos, size, life, opts) -> int             # 同 add（两个名字都留着）
##   func list() -> Array                                   # 【kit.anchors() 把它拼在主矛后面】[{pos, kind: "rod", ref: 画面节点或 null, foe: false, id, left, size, dir}]，老的在前
##   func pop(id: int, sub := IDS.ROD_POP) -> bool          # 【kit.ask("anchor", "pop", [id, IDS.ROD_BLOW])】收掉一根（ROD_POP 熄掉 / ROD_BLOW 终结连锁引爆）
##   func detonate_all(sub := IDS.ROD_BLOW) -> Array        # 【kit.ask("anchor", "detonate_all")】全部引爆，返回引爆前的条目（同 list；伤害谁引爆谁算，这里只收桩 + 画面）
##   func pulse(id: int) -> bool                            # 【kit.ask("anchor", "pulse", [id])】被 E 劈中亮一下
##   func nearest(pos: Vector3, radius: float) -> Dictionary   # 【kit.ask("anchor", "nearest", [pos, r])】最近的一根（同 list 的条目；没有 = {}）
##   func get_rod(id: int) -> Dictionary                    # 按 id 查（没有 = {}）
##   func count() -> int
##   func awaken(on: bool) -> void                          # 画面节点换配色
##   func clear() -> void                                   # 传承结束：全收（不发包：远端收到 EAT_END 自己清）
##   static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> bool
##   static func warm_nodes() -> Array
## 二、能调的 kit 函数：kit.life_held() · kit.fx_send · kit.aw() · kit.fx_root() · kit.vfx · kit.now() ·
##   lz_rod.make(parent, pos, size, aw, life, opts{dir, spear, quiet})（节点方法 pulse / pop / set_aw / link_to）
## 三、自己的画面号：FX_ROD（pos 桩 / dir = 矛的入射方向 × 桩的尺寸（竖着插的 = 朝上 × 尺寸）/ 子类型 ROD_UP ROD_POP ROD_BLOW ROD_PULSE /
##   值：ROD_UP = 寿命秒 ×10；ROD_POP = 0 到寿命、1 被挤掉（多一下炸开的光））。远端的桩自带寿命上限 IDS.REMOTE_ROD_LIFE。
## 数字在 lz_ids 第八组（ROD_LIFE ROD_MAX ROD_SIZE）。自检：stat（立 / 到期 / 挤掉 / 引爆 / 补建各几次）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const VIS_PAD := 4.0           # 画面节点的寿命比表里多这么久（终结冻结寿命时别先散了）；到点由这里显式 pop
const REMOTE_NEAR := 2.5       # 远端按位置找桩的半径
const REVIVE_GAP := 0.5        # 画面节点自己没了：隔这么久（真实秒）补建一次
const REVIVE_MIN := 0.6        # 剩不到这么久的不补

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null
var stat := {"add": 0, "expire": 0, "crowd": 0, "blow": 0, "revive": 0}
var _rods: Array = []          # 每项 {id, pos, size, left, dir, node: WeakRef 或 null, redo}，老的在前
var _next := 1


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	clear()
	for key: String in stat.keys():
		stat[key] = 0


func tick(_dt: float, rdt: float) -> void:
	if _rods.is_empty():
		return
	var held := bool(kit.life_held())
	var i := 0
	while i < _rods.size():
		var r: Dictionary = _rods[i]
		if not held:
			r["left"] = float(r["left"]) - rdt
			if float(r["left"]) <= 0.0:
				stat["expire"] = int(stat["expire"]) + 1
				_pop_at(i, IDS.ROD_POP, 0)
				continue
		# 画面节点自己先没了（顿帧 / 慢动作里两个钟走岔了、被别的画面带走了）：桩还在，补一个安静的
		if _node(r) == null and float(r["left"]) > REVIVE_MIN:
			r["redo"] = float(r.get("redo", 0.0)) - rdt
			if float(r["redo"]) <= 0.0:
				r["redo"] = REVIVE_GAP
				var n: Variant = _make(r, true, null)
				if n != null:
					r["node"] = weakref(n)
					stat["revive"] = int(stat["revive"]) + 1
		i += 1


func count() -> int:
	return _rods.size()


func _node(r: Dictionary) -> Variant:
	var w: Variant = r.get("node")
	var n: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
	return n if IDS.ok(n) else null


## 画面节点（软调用：没有 lz_rod 就没有画面，桩照样算数）
func _make(r: Dictionary, quiet: bool, spear: Variant) -> Variant:
	var o := {"dir": r["dir"]}
	if quiet:
		o["quiet"] = true
	if IDS.ok(spear):
		o["spear"] = spear
	var n: Variant = IDS.soft("rod", "make", [kit.fx_root(), r["pos"], float(r["size"]), bool(kit.aw()), float(r["left"]) + VIS_PAD, o])
	return n if IDS.ok(n) else null


func add(pos: Vector3, size := IDS.ROD_SIZE, life := IDS.ROD_LIFE, opts := {}) -> int:
	if not pos.is_finite() or life <= 0.0 or kit == null:
		return -1
	while _rods.size() >= IDS.ROD_MAX:
		stat["crowd"] = int(stat["crowd"]) + 1
		_pop_at(0, IDS.ROD_POP, 1)
	var aw_on := bool(kit.aw())
	var id := _next
	_next += 1
	var dir := Vector3.UP
	var dv: Variant = opts.get("dir")
	if dv is Vector3 and (dv as Vector3).is_finite() and (dv as Vector3).length_squared() > 0.0001:
		dir = (dv as Vector3).normalized()
	var r := {"id": id, "pos": pos, "size": maxf(size, 0.5), "left": life, "dir": dir, "node": null, "redo": REVIVE_GAP, "t0": float(kit.now())}
	var n: Variant = _make(r, bool(opts.get("quiet", false)), opts.get("spear"))
	r["node"] = weakref(n) if n != null else null
	_rods.append(r)
	stat["add"] = int(stat["add"]) + 1
	kit.fx_send(IDS.FX_ROD, pos, dir * float(r["size"]), IDS.roll(IDS.ROD_UP, int(round(minf(life, IDS.REMOTE_ROD_LIFE) * 10.0)), aw_on))
	return id


func add_rod(pos: Vector3, size := IDS.ROD_SIZE, life := IDS.ROD_LIFE, opts := {}) -> int:
	return add(pos, size, life, opts)


func _entry(r: Dictionary) -> Dictionary:
	return {"pos": r["pos"], "kind": "rod", "ref": _node(r), "foe": false, "id": int(r["id"]), "left": float(r["left"]), "size": float(r["size"]), "dir": r["dir"]}


func list() -> Array:
	var out: Array = []
	for r: Dictionary in _rods:
		out.append(_entry(r))
	return out


func get_rod(id: int) -> Dictionary:
	var i := _find(id)
	return _entry(_rods[i]) if i >= 0 else {}


func nearest(pos: Vector3, radius: float) -> Dictionary:
	var best := {}
	var bd := radius
	for r: Dictionary in _rods:
		var d := (r["pos"] as Vector3).distance_to(pos)
		if d <= bd:
			bd = d
			best = r
	return _entry(best) if not best.is_empty() else {}


func _find(id: int) -> int:
	for i in _rods.size():
		if int((_rods[i] as Dictionary)["id"]) == id:
			return i
	return -1


## 收掉第 i 根。val：ROD_POP 时 0 = 到寿命（安静熄掉）/ 1 = 被挤掉（炸开）
func _pop_at(i: int, sub: int, val := 0) -> void:
	var r: Dictionary = _rods[i]
	_rods.remove_at(i)
	var aw_on := bool(kit.aw())
	var pos: Vector3 = r["pos"]
	IDS.call_on(_node(r), "pop", [])
	if sub == IDS.ROD_BLOW or val > 0:
		_burst_fx(kit, pos, float(r["size"]), aw_on, sub == IDS.ROD_BLOW)
	kit.fx_send(IDS.FX_ROD, pos, (r["dir"] as Vector3) * float(r["size"]), IDS.roll(sub, val, aw_on))


## 炸开的那一下（挤掉 = 小、引爆 = 大）：本机走 kit.vfx，远端走 IDS.soft —— k 传 null = 远端
static func _burst_fx(k: Variant, pos: Vector3, size: float, aw_on: bool, big: bool) -> void:
	var up := pos + Vector3.UP * minf(size * 0.3, 1.2)
	var root: Variant = k.fx_root() if k != null else Vfx.root
	var a1 := [up, 1.1 if big else 0.6, aw_on, 0.1]
	var a2 := [root, up, Vector3.UP, 12 if big else 7, aw_on]
	var a3 := [root, pos, Vector3.UP, 1.3 if big else 0.8, aw_on]
	if k != null:
		k.vfx("flare", a1)
		k.vfx("sparks", a2)
		k.vfx("impact", a3)
	else:
		IDS.soft("vfx", "flare", a1)
		IDS.soft("vfx", "sparks", a2)
		IDS.soft("vfx", "impact", a3)


func pop(id: int, sub := IDS.ROD_POP) -> bool:
	var i := _find(id)
	if i < 0:
		return false
	if sub == IDS.ROD_BLOW:
		stat["blow"] = int(stat["blow"]) + 1
	_pop_at(i, sub, 0)
	return true


## 全部引爆（终结连锁 / 需要一口气清场的招）。返回引爆前的条目，老的在前
func detonate_all(sub := IDS.ROD_BLOW) -> Array:
	var out := list()
	while not _rods.is_empty():
		if sub == IDS.ROD_BLOW:
			stat["blow"] = int(stat["blow"]) + 1
		_pop_at(0, sub, 0)
	return out


func pulse(id: int) -> bool:
	var i := _find(id)
	if i < 0:
		return false
	var r: Dictionary = _rods[i]
	IDS.call_on(_node(r), "pulse", [])
	kit.fx_send(IDS.FX_ROD, r["pos"], (r["dir"] as Vector3) * float(r["size"]), IDS.roll(IDS.ROD_PULSE, 0, bool(kit.aw())))
	return true


func awaken(on: bool) -> void:
	for r: Dictionary in _rods:
		IDS.call_on(_node(r), "set_aw", [on])


func cancel() -> void:
	pass      # 人挨打不影响已经立下的桩


func clear() -> void:
	for r: Dictionary in _rods:
		IDS.call_on(_node(r), "pop", [])
	_rods.clear()


static func _remote_near(pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := REMOTE_NEAR
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(IDS.REMOTE_ROD_GROUP):
		if n is Node3D and not n.is_queued_for_deletion():
			var d := (n as Node3D).global_position.distance_to(pos)
			if d <= bd:
				bd = d
				best = n
	return best


static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if off != IDS.FX_ROD:
		return false
	var r := IDS.unroll(roll)
	var aw_on := bool(r["aw"])
	var old := _remote_near(pos)
	var size := clampf(dir.length(), 1.0, 16.0) if dir.length_squared() > 0.01 else IDS.ROD_SIZE
	match int(r["sub"]):
		IDS.ROD_UP:
			if old != null:
				IDS.call_on(old, "pop", [])
			var life := clampf(float(r["val"]) * 0.1, 0.5, IDS.REMOTE_ROD_LIFE)
			var o := {"dir": dir.normalized()} if dir.length_squared() > 0.01 else {}
			var n: Variant = IDS.soft("rod", "make", [Vfx.root, pos, size, aw_on, life, o])
			if IDS.ok(n) and n is Node:
				(n as Node).add_to_group(IDS.REMOTE_ROD_GROUP)
				(n as Node).add_to_group(IDS.REMOTE_GROUP)
		IDS.ROD_PULSE:
			IDS.call_on(old, "pulse", [])
		IDS.ROD_BLOW:
			IDS.call_on(old, "pop", [])
			_burst_fx(null, pos, size, aw_on, true)
		_:
			IDS.call_on(old, "pop", [])
			if int(r["val"]) > 0:
				_burst_fx(null, pos, size, aw_on, false)
	return true


static func warm_nodes() -> Array:
	return []
