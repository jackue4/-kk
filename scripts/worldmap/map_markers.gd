extends RefCounted
## 地图标记的总管。小地图和世界地图只从这里取要画的东西，自己不认识任何玩法；
## 任务、活动、首领、商店、队友……各系统在自己的脚本里登记、更新、撤掉：
##
##   const Marks := preload("res://scripts/worldmap/map_markers.gd")
##   Marks.add("shop:weapon", "shop", Vector3(10, 0, 20), {"name": "武器店", "owner": self, "on_tap": _open_shop, "action": "进店"})
##   Marks.update("shop:weapon", {"col": Color.RED})
##   Marks.remove("shop:weapon")
##
## 位置可以给 Vector3、Node3D（跟着走，没了自动撤）或 Callable（返回 Vector3，返回 null = 这会儿不画）。
## opts 能覆盖类型表里的任何一项，另外还有：
##   owner   登记它的对象；对象没了标记自动撤
##   show_if Callable() -> bool，每次要画时问一次；用来写「接了任务才显示」这类条件
##   on_tap  Callable(id)，世界地图上点开后按「action」那颗按钮时调；direct = true 则点图标直接调
##   dim     true = 画成半透（没开放、没探明）
##   data    随便带点东西，自己取
##
## 一次有几十上百个、每次都在变的（怪、掉落），用来源函数，不要逐个登记：
##   Marks.add_source("mobs", _feed, self)    func _feed(b: Batch) -> void: b.put("mob", 位置)
##
## 跟着关卡走：离开关卡时 map_host 清空。这里只管显示，不能拿标记当玩法判据。
## 故意不写 class_name。

const MapTypes := preload("res://scripts/worldmap/map_types.gd")


class Mark extends RefCounted:
	var id := ""
	var type := ""
	var pos := Vector3.ZERO
	var name := ""
	var icon := ""
	var shape := "circle"
	var col := Color.WHITE
	var size := 10.0
	var prio := 0
	var hud := true
	var world := true
	var edge := false
	var fog := false
	var pulse := false
	var dim := false
	var direct := false
	var alpha := 1.0
	var group := ""
	var action := ""
	var data: Variant = null
	var on_tap := Callable()
	var show_if := Callable()
	var node_id := 0           # 跟着哪个节点走（实例编号，不拽住它）
	var where := Callable()
	var owner_id := 0
	var at := Vector2.ZERO     # 界面用：这一次画在哪

	func dress(kind: String) -> void:
		type = kind
		var t: Dictionary = MapTypes.TYPES.get(kind, {})
		name = t.get("name", "")
		icon = t.get("icon", "")
		shape = t.get("shape", "circle")
		col = t.get("col", Color.WHITE)
		size = t.get("size", 10.0)
		prio = t.get("prio", 0)
		hud = t.get("hud", true)
		world = t.get("world", true)
		edge = t.get("edge", false)
		fog = t.get("fog", false)
		pulse = t.get("pulse", false)
		group = t.get("group", "")
		dim = false
		alpha = 1.0


## 一次收集：来源函数往里放，放之前已经按可见范围筛过
class Batch extends RefCounted:
	var out: Array[Mark] = []
	var rect := Rect2()                # 看得见的世界范围（米）
	var hud := true                    # 这次是给小地图收的
	var center := Vector3.ZERO         # 主角在哪
	var follow := ""                   # 正在追踪哪个
	var _pool: Array[Mark] = []
	var _used := 0
	var _void := Mark.new()

	func begin(view: Rect2, for_hud: bool, me: Vector3) -> void:
		out.clear()
		_used = 0
		rect = view
		hud = for_hud
		center = me

	func sees(p: Vector3) -> bool:
		return rect.has_point(Vector2(p.x, p.z))

	## 放一个。返回的标记可以接着改颜色、名字；看不见的给一个空壳，改了也不画。
	## 空壳的 type 是空串。always = 出了范围也要（小地图上贴边指方向）
	func put(kind: String, p: Vector3, id := "", always := false) -> Mark:
		var t: Dictionary = MapTypes.TYPES[kind]
		if not bool(t.get("hud" if hud else "world", true)):
			return _void
		if not sees(p) and not (hud and (always or bool(t.get("edge", false)) or (id != "" and id == follow))):
			return _void
		if _used == _pool.size():
			_pool.append(Mark.new())
		var m := _pool[_used]
		_used += 1
		m.dress(kind)
		m.edge = m.edge or always
		m.id = id
		m.pos = p
		out.append(m)
		return m


static var stamp := 0                  # 登记的标记每变一次加一
static var tracked := ""               # 正在追踪哪个（小地图上贴边指方向、写距离）
static var _all := {}                  # id → Mark
static var _sources := {}              # 名字 → [Callable, owner_id]


static func add(id: String, type: String, where: Variant, opts := {}) -> void:
	if not MapTypes.TYPES.has(type):
		push_warning("[map] 没有这种标记：%s（在 map_types.gd 的 TYPES 里加）" % type)
		return
	var m: Mark = _all.get(id)
	if m == null:
		m = Mark.new()
		m.id = id
		_all[id] = m
	m.dress(type)
	_place(m, where)
	_apply(m, opts)
	stamp += 1


static func update(id: String, opts: Dictionary) -> void:
	var m: Mark = _all.get(id)
	if m == null:
		return
	if opts.has("where"):
		_place(m, opts["where"])
	_apply(m, opts)
	stamp += 1


static func remove(id: String) -> void:
	if _all.erase(id):
		stamp += 1
		if tracked == id:
			tracked = ""


static func has(id: String) -> bool:
	return _all.has(id)


static func find(id: String) -> Mark:
	return _all.get(id)


static func add_source(name: String, fn: Callable, owner: Object = null) -> void:
	_sources[name] = [fn, owner.get_instance_id() if owner != null else 0]


static func remove_source(name: String) -> void:
	_sources.erase(name)


static func clear_owner(owner: Object) -> void:
	var oid := owner.get_instance_id()
	for id: String in _all.keys():
		if (_all[id] as Mark).owner_id == oid:
			remove(id)
	for k: String in _sources.keys():
		if int(_sources[k][1]) == oid:
			_sources.erase(k)


static func clear() -> void:
	_all.clear()
	_sources.clear()
	tracked = ""
	stamp += 1


static func track(id: String) -> void:
	tracked = "" if tracked == id else id
	stamp += 1


## 现在在哪；null = 这会儿没有位置
static func place_of(m: Mark) -> Variant:
	if m.node_id != 0:
		var n := instance_from_id(m.node_id) as Node3D
		if n == null or not n.is_inside_tree():
			return null
		m.pos = n.global_position
	elif m.where.is_valid():
		var v: Variant = m.where.call()
		if not v is Vector3:
			return null
		m.pos = v
	return m.pos


## 收一次要画的，按优先级从低到高排好。explored：Callable(Vector2) -> bool
static func collect(b: Batch, view: Rect2, hud: bool, me: Vector3, explored: Callable) -> Array[Mark]:
	b.begin(view, hud, me)
	b.follow = tracked
	for k: String in _sources.keys():
		var s: Array = _sources[k]
		if not (s[0] as Callable).is_valid() or (int(s[1]) != 0 and not is_instance_id_valid(int(s[1]))):
			_sources.erase(k)
			continue
		(s[0] as Callable).call(b)
	for id: String in _all.keys():
		var m: Mark = _all[id]
		if (m.owner_id != 0 and not is_instance_id_valid(m.owner_id)) or (m.node_id != 0 and not is_instance_id_valid(m.node_id)):
			remove(id)
			continue
		if not (m.hud if hud else m.world) or (m.show_if.is_valid() and not bool(m.show_if.call())):
			continue
		var p: Variant = place_of(m)
		if p == null or not (b.sees(m.pos) or (hud and (m.edge or m.id == tracked))):
			continue
		b.out.append(m)
	var out: Array[Mark] = []
	for m: Mark in b.out:
		if not m.fog or bool(explored.call(Vector2(m.pos.x, m.pos.z))):
			out.append(m)
	out.sort_custom(func(x: Mark, y: Mark) -> bool: return x.prio < y.prio)
	return out


static func _place(m: Mark, where: Variant) -> void:
	m.node_id = 0
	m.where = Callable()
	if where is Vector3:
		m.pos = where
	elif where is Node3D and is_instance_valid(where):
		m.node_id = (where as Node3D).get_instance_id()
	elif where is Callable:
		m.where = where


static func _apply(m: Mark, opts: Dictionary) -> void:
	for k: String in opts:
		match k:
			"owner":
				m.owner_id = (opts[k] as Object).get_instance_id() if opts[k] is Object else 0
			"where":
				pass
			_:
				if k in m:
					m.set(k, opts[k])
				else:
					push_warning("[map] 标记 %s 没有这一项：%s" % [m.id, k])
