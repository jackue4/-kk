extends RefCounted
## 探索：把一关切成 32 米的格子，走到哪、周围一圈就开到哪。
## 每格两位：去过（seen）、在世界地图上演过揭开动画（shown）。小地图只看去过没有；世界地图打开时，去过但没演过的才演。
## 遮罩是一张一格一像素的小图（涩谷 128×128，两个字节一像素）：r = 开没开（新开的在半秒里淡入），g = 第几拍揭开。
## 只在主角换了格子时才算；平时每帧就是比一下格号。
## 故意不写 class_name：const MapExplore := preload("res://scripts/worldmap/map_explore.gd")

const Store := preload("res://scripts/worldmap/map_store.gd")
const REVEAL := 200.0        # 走到一处开多大一圈（米）。要比小地图近景的角还远一点，近景里不会露出没开的边
const FADE := 0.45           # 新开的格子几秒淡入
const FADE_STEP := 0.05      # 淡入时多久传一次遮罩
const SAVE_EVERY := 12.0
const PHASE0 := 0.36         # 新格子最早一拍；比着色器的 LAG 大一点，开始演的那一刻新格子还全是黑的
const PINS_MAX := 20

var id := ""
var on := false              # 这一关有没有探索；没有 = 全亮，什么都不记
var origin := Vector2.ZERO
var cell := 32.0
var cols := 1
var rows := 1
var seen := PackedByteArray()      # 一格一字节 0 / 1
var shown := PackedByteArray()
var pins: Array = []               # 自己插的点 [x, z, 图标]
var tex: ImageTexture
var total := 0                     # 算进完成度的格子数
var opened := 0                    # 其中去过的
var stamp := 0                     # 每开一批加一，界面靠它知道要不要重画
var saves := 0                     # 自检看
var fresh_rect := Rect2()          # 这一轮要演的格子占多大一块（世界，米）

var _land := PackedByteArray()
var _buf := PackedByteArray()      # rg8
var _img: Image
var _fading := PackedInt32Array()
var _fade_t := 0.0
var _at := Vector2i(1 << 20, 0)
var _dirty := false
var _save_t := 0.0
var _disc: Array[Vector2i] = []
var _pins0 := "[]"                 # 读进来时的插点；没动过就以服务端那份为准


func setup(sheet: RefCounted) -> void:
	id = str(sheet.get("id"))
	on = bool(sheet.get("fog"))
	origin = (sheet.get("rect") as Rect2).position
	cell = float(sheet.get("cell"))
	cols = int(sheet.get("cols"))
	rows = int(sheet.get("rows"))
	var n := cols * rows
	seen.resize(n)
	shown.resize(n)
	_land.resize(n)
	var bits: PackedByteArray = sheet.get("land")
	for i in n:
		if (i >> 3) < bits.size() and (bits[i >> 3] >> (i & 7)) & 1:
			_land[i] = 1
			total += 1
	var r := int(ceilf(REVEAL / cell))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if Vector2(x, y).length() * cell <= REVEAL:
				_disc.append(Vector2i(x, y))
	_buf.resize(n * 2)
	_load()
	for i in n:
		_buf[i * 2] = 255 * seen[i]
	_img = Image.create_from_data(cols, rows, false, Image.FORMAT_RG8, _buf)
	tex = ImageTexture.create_from_image(_img)


## 着色器的 field：左上角 + 1 / 边长
func field() -> Vector4:
	return Vector4(origin.x, origin.y, 1.0 / (cell * float(cols)), 1.0 / (cell * float(rows)))


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(((p - origin) / cell).floor())


func is_open(p: Vector2) -> bool:
	if not on:
		return true
	var c := cell_of(p)
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows and seen[c.y * cols + c.x] != 0


## 揭开动画演到 wave 时，这里露出来没有（地名和要探索才显示的标记跟着地形一起出）
func is_lit(p: Vector2, wave: float) -> bool:
	if not on or not is_open(p):
		return not on
	var c := cell_of(p)
	return wave >= 1.0 or wave > float(_buf[(c.y * cols + c.x) * 2 + 1]) / 255.0 - 0.14


func share() -> float:
	return float(opened) / float(maxi(total, 1))


## 上次看世界地图时的完成度
func shown_share() -> float:
	var n := 0
	for i in shown.size():
		n += shown[i] * _land[i]
	return float(n) / float(maxi(total, 1))


## 每帧调；返回这一帧有没有开出新地方
func tick(p: Vector2, dt: float) -> bool:
	if Store.online():
		_sync()
	if not on:
		return false
	var fresh := false
	var c := cell_of(p)
	if c != _at:
		_at = c
		fresh = _open_round(p, c)
	if not _fading.is_empty():
		_fade_t -= dt
		if _fade_t <= 0.0:
			_fade_t = FADE_STEP
			_fade_step()
	if _dirty:
		_save_t -= dt
		if _save_t <= 0.0:
			save()
	return fresh


func _open_round(p: Vector2, c: Vector2i) -> bool:
	var got := 0
	for d: Vector2i in _disc:
		var x := c.x + d.x
		var y := c.y + d.y
		if x < 0 or y < 0 or x >= cols or y >= rows:
			continue
		var i := y * cols + x
		if seen[i] != 0:
			continue
		seen[i] = 1
		_fading.append(i)
		opened += _land[i]
		got += 1
	if got == 0:
		return false
	stamp += 1
	mark_dirty()
	return true


func _fade_step() -> void:
	var up := int(ceilf(255.0 * FADE_STEP / FADE))
	var left := PackedInt32Array()
	for i: int in _fading:
		var v := mini(_buf[i * 2] + up, 255)
		_buf[i * 2] = v
		if v < 255:
			left.append(i)
	_fading = left
	_push()


func _push() -> void:
	_img.set_data(cols, rows, false, Image.FORMAT_RG8, _buf)
	tex.update(_img)


# ---------- 世界地图上的揭开动画 ----------

func has_new() -> bool:
	return on and seen != shown


## 给去过但没演过的格子排拍子，返回这一轮要演几秒；0 = 没有新的。
## 拍子 = 从已经开着的地方（没有就从主角脚下）往外一圈圈传，近的先出
func plan(from: Vector2) -> float:
	if not has_new():
		fresh_rect = Rect2()
		return 0.0
	var fresh := PackedInt32Array()
	var dist := PackedFloat32Array()
	dist.resize(seen.size())
	dist.fill(INF)
	var src := PackedInt32Array()      # 这一格离哪个起点最近
	src.resize(seen.size())
	var queue := PackedInt32Array()
	for i in seen.size():
		_buf[i * 2 + 1] = 0
		if seen[i] == 0:
			continue
		_buf[i * 2] = 255
		if shown[i] != 0:
			dist[i] = 0.0
			src[i] = i
			queue.append(i)
		else:
			fresh.append(i)
	_fading.clear()
	fresh_rect = Rect2()
	for i: int in fresh:
		var r := Rect2(origin + Vector2(float(i % cols), float(i / cols)) * cell, Vector2(cell, cell))
		fresh_rect = r if fresh_rect.size == Vector2.ZERO else fresh_rect.merge(r)
	if fresh.is_empty():
		_push()
		return 0.0
	if queue.is_empty():
		var c := cell_of(from).clamp(Vector2i.ZERO, Vector2i(cols - 1, rows - 1))
		var best := fresh[0]
		var bd := INF
		for i: int in fresh:
			var d := Vector2(float(i % cols - c.x), float(i / cols - c.y)).length_squared()
			if d < bd:
				bd = d
				best = i
		dist[best] = 0.0
		src[best] = best
		queue.append(best)
	# 只在开着的格子里传，量的是到起点的直线距离：按格数量的话波前是个方方正正的菱形
	var far := 1.0
	var k := 0
	while k < queue.size():
		var i := queue[k]
		k += 1
		var x := i % cols
		var y := i / cols
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var j := ny * cols + nx
			if seen[j] == 0:
				continue
			var s := src[i]
			var to := Vector2(float(nx - s % cols), float(ny - s / cols)).length()
			if to < dist[j] - 0.01:
				dist[j] = to
				src[j] = s
				queue.append(j)
	for i: int in fresh:
		if dist[i] < INF:
			far = maxf(far, dist[i])
	for i: int in fresh:
		var d := minf(dist[i], far)      # 飞过去、和开着的地方不连着的：最后一拍一起出
		_buf[i * 2 + 1] = int(lerpf(PHASE0, 1.0, d / far) * 255.0)
	# 没开的邻格也填上旁边的拍子，不然双线性一插，新地方的外缘会提前亮
	var pad := _buf.duplicate()
	for i in seen.size():
		if seen[i] != 0:
			continue
		var x := i % cols
		var y := i / cols
		var top := 0
		for oy in range(maxi(y - 1, 0), mini(y + 2, rows)):
			for ox in range(maxi(x - 1, 0), mini(x + 2, cols)):
				var j := oy * cols + ox
				if seen[j] != 0:
					top = maxi(top, _buf[j * 2 + 1])
		pad[i * 2 + 1] = top
	_buf = pad
	_push()
	return clampf(1.5 + 0.09 * far, 1.6, 3.0)


## 演完（或者中途关掉）：记成演过，下次不再演
func commit() -> void:
	if not has_new():
		return
	shown = seen.duplicate()
	for i in seen.size():
		_buf[i * 2 + 1] = 0
	_push()
	mark_dirty()


# ---------- 存取 ----------

func mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_save_t = SAVE_EVERY


func save() -> void:
	if not _dirty or id == "":
		return
	_dirty = false
	saves += 1
	Store.put(id, {"cols": cols, "rows": rows, "x0": origin.x, "z0": origin.y, "cell": cell,
			"seen": _pack(seen), "shown": _pack(shown), "pins": pins})


## 联机：服务端那份到了就并进来。去过的地方两边取并集，本机多出来的随后送上去
func _sync() -> void:
	var news: Variant = Store.take_news(id)
	if news == null:
		return
	var d: Dictionary = (news as Dictionary).duplicate()
	if not d.is_empty() and JSON.stringify(pins) == _pins0:
		pins.clear()      # 这次还没动过插点：别的设备上插的、拔的都照服务端那份
	else:
		d.erase("pins")
	_absorb(d)
	for i in seen.size():
		if seen[i] != 0 and _buf[i * 2] == 0:
			_buf[i * 2] = 255
	_push()
	stamp += 1
	mark_dirty()
	_save_t = 0.0
	if not on:
		save()


func _load() -> void:
	_absorb(Store.fetch(id))


func _absorb(d: Dictionary) -> void:
	if d.is_empty():
		return
	if d.get("pins") is Array:
		for q: Variant in d["pins"]:
			if q is Array and (q as Array).size() == 3 and pins.size() < PINS_MAX:
				pins.append([float(q[0]), float(q[1]), int(q[2])])
		_pins0 = JSON.stringify(pins)
	if not on:
		return
	var oc := int(d.get("cols", 0))
	var orows := int(d.get("rows", 0))
	var a := _unpack(str(d.get("seen", "")), oc * orows)
	var b := _unpack(str(d.get("shown", "")), oc * orows)
	if a.is_empty() or b.is_empty():
		return
	var o := Vector2(float(d.get("x0", 0.0)), float(d.get("z0", 0.0)))
	var step := float(d.get("cell", cell))
	if oc == cols and orows == rows and o.is_equal_approx(origin) and is_equal_approx(step, cell):
		for i in seen.size():
			seen[i] |= a[i]
			shown[i] |= b[i]
	else:
		# 地图扩大、格子改过：按世界坐标搬过来，不清零
		for y in rows:
			for x in cols:
				var q := Vector2i(((origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell - o) / step).floor())
				if q.x >= 0 and q.y >= 0 and q.x < oc and q.y < orows:
					seen[y * cols + x] |= a[q.y * oc + q.x]
					shown[y * cols + x] |= b[q.y * oc + q.x]
	opened = 0
	for i in seen.size():
		shown[i] = mini(shown[i], seen[i])
		opened += seen[i] * _land[i]


static func _pack(v: PackedByteArray) -> String:
	var out := PackedByteArray()
	out.resize((v.size() + 7) / 8)
	for i in v.size():
		if v[i] != 0:
			out[i >> 3] |= 1 << (i & 7)
	return Marshalls.raw_to_base64(out)


## 长度对不上（存档坏了）返回空
static func _unpack(s: String, n: int) -> PackedByteArray:
	var raw := Marshalls.base64_to_raw(s) if s != "" else PackedByteArray()
	var out := PackedByteArray()
	if n <= 0 or raw.size() != (n + 7) / 8:
		return out
	out.resize(n)
	for i in n:
		out[i] = (raw[i >> 3] >> (i & 7)) & 1
	return out
