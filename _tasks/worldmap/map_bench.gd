extends SceneTree
## 标记层单次重画花多少：收集、画图案、挪位置分开，各取两百次的中位数（机器忙的时候平均数不准）。不用进关，几秒跑完。
## 用法：python _tasks/trailer/run_hidden.py . <日志> --resolution 640x360 --rendering-method gl_compatibility -s res://_tasks/worldmap/map_bench.gd

const Marks := preload("res://scripts/worldmap/map_markers.gd")
const MapPen := preload("res://scripts/worldmap/map_pen.gd")
const KINDS: Array[String] = ["mob", "mob", "mob", "mob", "elite", "jar", "jar", "gather", "extract", "mate"]

var _b := Marks.Batch.new()
var _list: Array[Marks.Mark] = []
var _t: Array[int] = []
var _pen := MapPen.new()


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	for n: int in [20, 40, 80]:
		Marks.clear()
		Marks.add_source("s", func(b: Marks.Batch) -> void:
			for i in n:
				b.put(KINDS[i % KINDS.size()], Vector3(float(i % 9) * 20.0 - 80.0, 0.0, float(i / 9) * 20.0 - 80.0)))
		var c: Array[int] = []
		for i in 200:
			var t := Time.get_ticks_usec()
			_list = Marks.collect(_b, Rect2(-200, -200, 400, 400), true, Vector3.ZERO, func(_p: Vector2) -> bool: return true)
			c.append(Time.get_ticks_usec() - t)
		var ci := Control.new()
		ci.draw.connect(_draw.bind(ci))
		root.add_child(ci)
		var g: Array[int] = []
		for i in 200:
			var t := Time.get_ticks_usec()
			_pen = MapPen.new()
			for m: Marks.Mark in _list:
				_pen.group()
				_pen.mark(m, Vector2.ZERO, 1.0, 0.0)
			g.append(Time.get_ticks_usec() - t)
		g.sort()
		_t.clear()
		for i in 200:
			ci.queue_redraw()
			await process_frame
		ci.free()
		c.sort()
		_t.sort()
		print("MAPBENCH %d 个标记：收集 %d 微秒，画图案 %d 微秒（一秒 18 次）；转镜头时每帧挪 %d 微秒" % [n, c[c.size() / 2], g[g.size() / 2], _t[_t.size() / 2]])
	quit(0)


func _draw(ci: Control) -> void:
	var t0 := Time.get_ticks_usec()
	var turn := Transform2D(0.3, Vector2(0.7, 0.7), 0.0, Vector2.ZERO)
	var at := PackedVector2Array()
	at.resize(_list.size())
	for i in _list.size():
		var m := _list[i]
		at[i] = Vector2(100, 100) + turn * Vector2(m.pos.x, m.pos.z)
	_pen.flush_at(ci, at)
	_t.append(Time.get_ticks_usec() - t0)
