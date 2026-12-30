extends "res://_tasks/worldmap/map_enter.gd"
## 小地图 + 世界地图自检。约一分钟一关。
## 用法：python _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 --rendering-method gl_compatibility -s res://_tasks/worldmap/map_test.gd -- --max-lv --at=city
##   （缺省）   操作、探索、揭开动画、标记总管、存盘
##   --art      底图和关卡碰撞对不对得上（每一关都要跑）
##   --keep     接着上一次的进度进关：真的重开一次游戏，查存盘和「演过的不再演」
## 结果行以 MAPTEST 开头，最后一行写过了几条、错了几条；有错退出码 1。

const Marks := preload("res://scripts/worldmap/map_markers.gd")
const Page := preload("res://scripts/worldmap/world_map.gd")
const Explore := preload("res://scripts/worldmap/map_explore.gd")

var _ok := 0
var _bad := 0
var _h: Node
var _ex: RefCounted
var _pg: Node
var SHARE_FILE := "user://worldmap_selftest_share%s.txt" % _arg("--profile-tag", "")      # 上一次开了多少格，--keep 那次拿来比；几份同时跑，各记各的


func _is(good: bool, what: String, more := "") -> void:
	_ok += int(good)
	_bad += int(not good)
	print("MAPTEST %s %s%s" % ["过" if good else "错", what, "（%s）" % more if more != "" else ""])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	await _secs(2.0)
	_h = _mm.get("host")
	_ex = _h.get("explore")
	_is(bool(_h.get("sheet").ready), "底图载好了", "%d 片，最长一步 %.1f 毫秒" % [_h.get("sheet").tiles.size(), float(_h.get("load_max")) / 1000.0])
	if args.has("--art"):
		_art()
	elif args.has("--keep"):
		await _again()
	else:
		await _explore()
		await _open_close()
		await _gestures()
		await _pins()
		await _markers()
		await _saved()
	print("MAPTEST %s 完：过 %d，错 %d" % [_id, _ok, _bad])
	quit(1 if _bad > 0 else 0)


# ---------- 输入 ----------

func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e, true)
	await process_frame


func _click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = p
		e.global_position = p
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	root.push_input(e, true)


func _move(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	root.push_input(e, true)


## 页面上某颗按钮的正中
func _btn(id: String) -> Vector2:
	for q: Array in _pg.get("_hits"):
		if str(q[0]) == id:
			return (q[1] as Rect2).get_center()
	return Vector2.INF


func _here() -> Vector2:
	return Vector2(_player().global_position.x, _player().global_position.z)


## 往地图中间走：有的关卡出生在边上，朝外走会走出地图（真玩时关卡自己会拦）
func _inward() -> Vector2:
	var d: Vector2 = (_h.get("sheet").rect as Rect2).get_center() - _here()
	return Vector2(-1.0 if d.x < 0.0 else 1.0, -1.0 if d.y < 0.0 else 1.0)


# ---------- 探索 ----------

func _explore() -> void:
	if not bool(_ex.get("on")):
		_is(_ex.call("is_open", Vector2(9999, 9999)), "没有探索的关卡全亮")
		return
	_is(int(_ex.get("opened")) > 0 and bool(_ex.call("is_open", _here())), "进来就开了脚下一圈", "%d 格" % int(_ex.get("opened")))
	var far := _here() + Vector2(700.0, 0.0)
	_is(not bool(_ex.call("is_open", far)), "没去过的地方是关着的")
	var s0 := int(_ex.get("stamp"))
	await _secs(0.4)
	_is(int(_ex.get("stamp")) == s0, "站着不动不再开新格")
	var n0 := int(_ex.get("opened"))
	var p := _player().global_position
	for i in 8:
		_put(p + Vector3(float(i + 1) * 40.0 * _inward().x, 60.0, 0.0))      # 一次 40 米：没到算传送的 60 米
		await process_frame
		await process_frame
	await _secs(0.7)
	_is(int(_ex.get("opened")) > n0, "走过去自己解锁", "%d → %d 格" % [n0, int(_ex.get("opened"))])


# ---------- 开关 ----------

func _open_close() -> void:
	var raid: Variant = (_m.get("level") as Node).get("raid")
	var ss: Variant = raid.get("shenshi") if raid is Object and is_instance_valid(raid) else null
	var scans := int(ss.get("scans")) if ss is Object and is_instance_valid(ss) else 0
	var mid := (_mm as Control).get_global_rect().position + Vector2(100, 100)
	await _click(mid)
	_pg = _h.get("page")
	_is(Page.showing and is_instance_valid(_pg), "点小地图打开世界地图")
	if ss is Object and is_instance_valid(ss):
		_is(int(ss.get("scans")) == scans, "点小地图不再触发扫描")
	if bool(_ex.get("on")):
		_is(float(_pg.get("_wave")) < 0.2, "有新地方：揭开动画从头演")
		var t0 := Time.get_ticks_msec()
		while float(_pg.get("_wave")) < 1.0 and Time.get_ticks_msec() - t0 < 6000:
			await process_frame
		await process_frame
		_is(float(_pg.get("_wave")) >= 1.0 and not bool(_ex.call("has_new")), "演完记成演过", "%.1f 秒" % (float(Time.get_ticks_msec() - t0) / 1000.0))
	await _secs(0.4)
	_is(root.disable_3d, "开着时主画面的 3D 停画")
	_is(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "开着时鼠标放出来")
	await _key(KEY_ESCAPE)
	await _secs(0.3)
	_is(not Page.showing and not root.disable_3d and not bool(_pg.get("visible")), "Esc 关掉，3D 恢复")
	_is(not paused, "Esc 没有顺带叫出别的菜单")
	await _key(KEY_M)
	_is(Page.showing and float(_pg.get("_wave")) >= 1.0, "按 M 再打开：没有新地方就不演")
	# 又开了一小块：只有新的那块有拍子
	if bool(_ex.get("on")):
		await _key(KEY_M)
		var old: PackedByteArray = (_ex.get("shown") as PackedByteArray).duplicate()
		var p := _player().global_position
		for i in 6:
			_put(p + Vector3(0.0, 60.0, float(i + 1) * 45.0 * _inward().y))
			await process_frame
			await process_frame
		await _secs(0.7)
		_h.call("open_world")
		var buf: PackedByteArray = _ex.get("_buf")
		var seen: PackedByteArray = _ex.get("seen")
		var again := 0
		var fresh := 0
		for i in seen.size():
			if old[i] != 0 and buf[i * 2 + 1] != 0:
				again += 1
			if seen[i] != 0 and old[i] == 0 and buf[i * 2 + 1] != 0:
				fresh += 1
		_is(again == 0 and fresh > 0, "再探一块再打开：只演新的", "新 %d 格，旧的重演 %d 格" % [fresh, again])
		await _key(KEY_M)
		_is(not bool(_ex.call("has_new")), "演到一半关掉也算演过")
		_h.call("open_world")
	await _click(_btn("close"))
	await _secs(0.3)
	_is(not Page.showing, "点右上角关掉")
	var bt: Variant = raid.get("hud").get("_scan_btn") if ss is Object and is_instance_valid(ss) else null
	if bt is Control:
		ss.set("cd_left", 0.0)
		await _click((bt as Control).get_global_rect().get_center())
		_is(int(ss.get("scans")) == scans + 1 and not Page.showing, "旁边那颗按钮扫一下，不开地图")


# ---------- 手势 ----------

func _gestures() -> void:
	_h.call("open_world")
	await _secs(0.5)
	while float(_pg.get("_wave")) < 1.0:
		await process_frame
	_pg.call("_do", "me")
	await _secs(1.0)
	var c := root.get_visible_rect().size * 0.5
	_is((_pg.get("_at") as Vector2).distance_to(_here()) < 3.0, "回到自己")
	_is((_pg.get("_me") as Node2D).position.distance_to(c) < 4.0, "箭头在自己的位置")
	# 单指拖
	var z := float(_pg.get("_zoom"))
	var at0: Vector2 = _pg.get("_at")
	_finger(0, c, true)
	_move(0, c + Vector2(40, 0))
	_move(0, c + Vector2(200, 80))
	await process_frame
	var moved: Vector2 = (_pg.get("_at") as Vector2) - at0
	_is(moved.distance_to(-Vector2(200, 80) / z) < 2.0, "拖多少像素，地图就走多少", "%.1f 米" % moved.length())
	_finger(0, c + Vector2(200, 80), false)
	_pg.set("_vel", Vector2.ZERO)
	# 双指缩放：两指中点那块地不动
	await process_frame
	var a := c + Vector2(-100, 60)
	var b := c + Vector2(100, 60)
	_finger(0, a, true)
	_finger(1, b, true)
	var w: Vector2 = _pg.call("to_world", (a + b) * 0.5)
	z = float(_pg.get("_zoom"))
	for i in 10:
		_move(0, a - Vector2(10, 0) * float(i + 1))
		_move(1, b + Vector2(10, 0) * float(i + 1))
	var w1: Vector2 = _pg.call("to_world", (a + b) * 0.5)
	_is(absf(float(_pg.get("_zoom")) / z - 2.0) < 0.05 and w.distance_to(w1) < 2.0, "两指拉开一倍 = 放大一倍，中点不动", "%.2f → %.2f，中点偏 %.2f 米" % [z, float(_pg.get("_zoom")), w.distance_to(w1)])
	_finger(0, a, false)
	_finger(1, b, false)
	_is((_pg.get("_vel") as Vector2) == Vector2.ZERO, "缩放完不会甩出去")
	# 滚轮：鼠标指着的地方不动
	var q := c + Vector2(260, -120)
	w = _pg.call("to_world", q)
	await _click(q, MOUSE_BUTTON_WHEEL_DOWN)
	await _secs(0.7)
	w1 = _pg.call("to_world", q)
	_is(w.distance_to(w1) < 2.0, "滚轮缩放以鼠标为中心", "偏 %.2f 米" % w.distance_to(w1))
	for i in 30:
		_pg.call("_zoom_by", 1.5, c)
	await _secs(0.7)
	var top := float(_pg.get("_zoom"))
	for i in 40:
		_pg.call("_zoom_by", 0.6, c)
	await _secs(1.0)
	_is(top <= Page.ZOOM_MAX + 0.001 and float(_pg.get("_zoom")) >= float(_pg.get("_zoom_min")) - 0.001, "缩放到头就停", "%.2f ~ %.2f" % [float(_pg.get("_zoom")), top])
	# 拖出边界
	_pg.set("_follow", false)
	_pg.set("_at", Vector2(1.0e6, -1.0e6))
	await process_frame
	var r: Rect2 = _h.get("sheet").rect
	_is(r.grow(1.0).has_point(_pg.get("_at")), "拖不出地图")
	await _click(_btn("me"))
	await _secs(1.2)
	_is((_pg.get("_at") as Vector2).distance_to(_here()) < 3.0, "点定位键回到自己")
	# 主角真的在动、在转：箭头跟着
	_put(_player().global_position + Vector3(30.0 * _inward().x, 0, 0))
	await _secs(0.8)
	_is((_pg.get("_me") as Node2D).position.distance_to(c) < 6.0, "开着图时位置实时跟着走")
	_is(absf(angle_difference((_pg.get("_me") as Node2D).rotation, -float(_h.call("facing")))) < 0.02, "箭头朝向 = 身体朝向")


# ---------- 自己插的点 ----------

func _pins() -> void:
	var c := root.get_visible_rect().size * 0.5
	var spot := c + Vector2(180, 90)
	var want: Vector2 = _pg.call("to_world", spot)
	_finger(0, spot, true)
	await _secs(0.65)
	_finger(0, spot, false)
	await process_frame
	var pins: Array = _ex.get("pins")
	_is(pins.size() == 1 and Vector2(float(pins[0][0]), float(pins[0][1])).distance_to(want) < 2.0, "长按插点，插在按的地方")
	await _click(c + Vector2(-220, 60), MOUSE_BUTTON_RIGHT)
	await process_frame
	_is(pins.size() == 2 and Marks.has("pin:1"), "右键也能插")
	await _click(_btn("track"))
	_is(Marks.tracked == "pin:1", "追踪", Marks.tracked)
	_h.call("drop_pin", "pin:0")
	_is(pins.size() == 1 and Marks.tracked == "pin:0" and not Marks.has("pin:1"), "删掉前一个，追踪的还是原来那个")
	for i in Explore.PINS_MAX + 3:
		_h.call("add_pin", Vector2(float(i), 0.0))
	_is(pins.size() == Explore.PINS_MAX, "插满了顶掉最早的", "%d 个" % pins.size())
	while pins.size() > 1:
		_h.call("drop_pin", "pin:0")
	Marks.tracked = ""


# ---------- 标记总管 ----------

func _markers() -> void:
	var b := Marks.Batch.new()
	var me := _player().global_position
	var view := Rect2(_here() - Vector2(300, 300), Vector2(600, 600))
	var yes := func(_p: Vector2) -> bool: return true
	var no := func(_p: Vector2) -> bool: return false
	var ids := func(list: Array) -> Array: return list.map(func(m: Marks.Mark) -> String: return m.id)
	var got := func(id: String, hud := false, fog := yes) -> bool: return id in ids.call(Marks.collect(b, view, hud, me, fog))
	Marks.add("t:a", "shop", me, {"name": "甲", "icon": "gem", "col": Color.RED, "prio": 99})
	var m := Marks.find("t:a")
	_is(m.name == "甲" and m.icon == "gem" and m.prio == 99 and m.group == "place", "登记时能盖掉类型表里的样子")
	_is(got.call("t:a") and not got.call("t:a", false, no), "要探索才显示的，没探索就不给")
	Marks.update("t:a", {"where": me + Vector3(5000, 0, 0)})
	_is(not got.call("t:a"), "画面外的不收")
	Marks.tracked = "t:a"
	_is(got.call("t:a", true) and not got.call("t:a", false), "追踪的出了范围，小地图仍贴边指方向")
	Marks.remove("t:a")
	_is(not Marks.has("t:a") and Marks.tracked == "", "撤掉，追踪一起断")
	var on := [false]
	Marks.add("t:if", "event", me, {"show_if": func() -> bool: return on[0]})
	var before: bool = got.call("t:if")
	on[0] = true
	_is(not before and got.call("t:if"), "显示条件现问现用")
	var n := Node3D.new()
	(_m.get("level") as Node).add_child(n)
	n.global_position = me
	Marks.add("t:node", "npc", n)
	n.global_position = me + Vector3(12, 0, 5)
	got.call("t:node")
	_is(Marks.find("t:node").pos.is_equal_approx(n.global_position), "跟着节点走")
	n.free()
	got.call("t:node")
	_is(not Marks.has("t:node"), "节点没了自动撤")
	var o := Node.new()
	Marks.add("t:own", "boss", me, {"owner": o})
	o.free()
	got.call("t:own")
	_is(not Marks.has("t:own"), "登记的人没了自动撤")
	Marks.add("t:lo", "gather", me)
	Marks.add("t:hi", "boss", me)
	var l: Array = ids.call(Marks.collect(b, view, false, me, yes))
	_is(l.find("t:hi") > l.find("t:lo"), "要紧的画在上面")
	Marks.remove("t:lo")
	Marks.remove("t:hi")
	Marks.remove("t:if")
	# 点开 → 按钮 → 回调
	var hit := [""]
	var at := _pg_world(Vector2(-150, -120))
	Marks.add("t:tap", "shop", at, {"name": "补给店", "action": "进店", "prio": 100, "on_tap": func(id: String) -> void: hit[0] = id})
	await _secs(0.25)
	await _click(root.get_visible_rect().size * 0.5 + Vector2(-150, -120))
	if not bool(_ex.call("is_open", Vector2(at.x, at.z))):
		await _secs(0.1)
		_is((_pg.get("_sel") as Dictionary).is_empty(), "商店在没去过的地方：不画也点不到")
		Marks.update("t:tap", {"fog": false})
		await _secs(0.25)
		await _click(root.get_visible_rect().size * 0.5 + Vector2(-150, -120))
	await _secs(0.1)
	_is(str((_pg.get("_sel") as Dictionary).get("id", "")) == "t:tap", "点得中标记，弹出详情")
	await _click(_btn("act"))
	_is(hit[0] == "t:tap", "详情里的按钮叫到登记的回调")
	Marks.remove("t:tap")
	# 关掉一类
	await _secs(0.25)
	if _btn("g:foe").is_finite():
		await _click(_btn("g:foe"))
		await _secs(0.2)
		_is((_pg.get("_list") as Array).all(func(q: Marks.Mark) -> bool: return q.group != "foe"), "左下角能关掉一类标记")
		await _click(_btn("g:foe"))
	# 量大：一千个登记的 + 一个来源两千个，画面里只有几个
	for i in 1000:
		Marks.add("t:many:%d" % i, "gather", me + Vector3(float(i) * 40.0 + 1000.0, 0, 0))
	Marks.add_source("t:src", func(q: Marks.Batch) -> void:
		for i in 2000:
			q.put("mob", me + Vector3(float(i % 50) * 30.0, 0.0, float(i / 50) * 30.0)))
	var box := Rect2(_here() - Vector2(100, 100), Vector2(200, 200))
	var want := 0
	for i in 2000:
		want += int(box.has_point(Vector2(me.x, me.z) + Vector2(float(i % 50), float(i / 50)) * 30.0))
	var t0 := Time.get_ticks_usec()
	var out := Marks.collect(b, box, true, me, yes)
	var us := Time.get_ticks_usec() - t0
	Marks.remove_source("t:src")
	var rest := Marks.collect(b, box, true, me, yes).size()
	_is(want > 0 and out.size() - rest == want, "三千个里只收画面里的", "多收 %d 个，画面里正好 %d 个，%.2f 毫秒" % [out.size() - rest, want, float(us) / 1000.0])
	Marks.remove_source("t:src")
	for i in 1000:
		Marks.remove("t:many:%d" % i)
	_pg.call("shut")
	await _secs(0.3)


func _pg_world(off: Vector2) -> Vector3:
	var w: Vector2 = _pg.call("to_world", root.get_visible_rect().size * 0.5 + off)
	return Vector3(w.x, 0.0, w.y)


# ---------- 存盘 ----------

func _saved() -> void:
	_ex.call("save")
	Store.forget()
	var e := Explore.new()
	e.setup(_h.get("sheet"))
	_is(e.seen == _ex.get("seen") and e.shown == _ex.get("shown") and e.opened == int(_ex.get("opened")), "存了再读一格不差", "%d 格" % e.opened)
	_is(e.pins.size() == (_ex.get("pins") as Array).size(), "插的点也存下了")
	var f := FileAccess.open(SHARE_FILE, FileAccess.WRITE)
	f.store_string("%s %d %d" % [_id, e.opened, e.pins.size()])
	f.close()
	# 坏档：不崩、不清掉原文件、从头记
	var keep := Store.path()
	Store.path_override = "user://worldmap_selftest_bad.json"
	f = FileAccess.open(Store.path_override, FileAccess.WRITE)
	f.store_string("{坏的")
	f.close()
	Store.forget()
	_is(Store.fetch(_id).is_empty() and FileAccess.file_exists(Store.path_override + ".bad"), "存档坏了从头记，坏的留一份")
	DirAccess.remove_absolute(Store.path_override + ".bad")
	Store.path_override = ""
	Store.forget()
	_is(Store.path() == keep and not Store.fetch(_id).is_empty(), "真存档没受影响")
	# 换了格子大小：按位置搬过来
	if bool(_ex.get("on")):
		var half := {"id": _id, "fog": true, "rect": (_h.get("sheet").rect as Rect2).grow(256.0), "cell": 32.0, "cols": e.cols + 16, "rows": e.rows + 16, "land": PackedByteArray()}
		var g := Explore.new()
		var s := _Fake.new()
		s.d = half
		g.setup(s)
		_is(g.is_open(_here()) and not g.is_open(_here() + Vector2(5000, 0)), "地图扩大以后，走过的地方还开着")


class _Fake extends RefCounted:
	var d := {}

	func _get(k: StringName) -> Variant:
		return d.get(str(k))


# ---------- 重开一次游戏 ----------

func _again() -> void:
	var a := FileAccess.get_file_as_string(SHARE_FILE).split(" ")
	_is(a.size() == 3 and a[0] == _id, "有上一次的记录")
	_is(int(_ex.get("opened")) >= int(a[1]), "重开游戏，探索还在", "上次 %s 格，现在 %d 格" % [a[1], int(_ex.get("opened"))])
	_is((_ex.get("pins") as Array).size() == int(a[2]) and Marks.has("pin:0"), "插的点还在、还显示")
	var n := 0
	var seen: PackedByteArray = _ex.get("seen")
	var shown: PackedByteArray = _ex.get("shown")
	for i in seen.size():
		n += int(shown[i] != 0)
	_is(n >= int(a[1]), "演过的还记得", "%d 格" % n)
	_h.call("open_world")
	_pg = _h.get("page")
	var buf: PackedByteArray = _ex.get("_buf")
	var again := 0
	for i in seen.size():
		again += int(shown[i] != 0 and buf[i * 2 + 1] != 0)
	_is(again == 0, "重开后打开世界地图，以前演过的一格都不重演")
	_pg.call("shut", true)
	DirAccess.remove_absolute(SHARE_FILE)


# ---------- 底图和关卡对不对得上 ----------

## 拿关卡自己的地面高度和碰撞高度比：地图上画了楼的地方真有东西挡着，画成路的地方真能走，真有楼的地方地图上不能是空的
func _art() -> void:
	var lv := _m.get("level") as Node
	if not lv.has_method("ground") or not lv.has_method("floor_at"):
		_is(true, "这一关没有楼，不用比")
		return
	var sh: RefCounted = _h.get("sheet")
	var img: Array[Image] = []
	for t: Dictionary in sh.get("tiles"):
		img.append(Image.load_from_file(ProjectSettings.globalize_path((t["tex"] as Texture2D).resource_path)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r: Rect2 = sh.get("rect")
	var n := {"楼": 0, "路": 0, "空地": 0, "实楼": 0}
	var miss := {"楼": 0, "路": 0, "实楼": 0}
	var eg: Array[String] = []
	for _i in 16000:
		var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
		var c := _read(sh, img, p)
		if c.g < 0.2:
			continue      # 图外
		var v := c.a * 18.0 - 7.0
		var h := float(lv.call("floor_at", p.x, p.y)) - float(lv.call("ground", p.x, p.y))
		if v < -4.5:
			n["楼"] += 1
			if h < 1.5:
				miss["楼"] += 1
				if eg.size() < 6:
					eg.append("画了楼但没有 (%d, %d)" % [int(p.x), int(p.y)])
		elif v > 4.5:
			n["路"] += 1
			h -= _pad(lv, sh, img, p) if h > 3.0 else 0.0
			# 高架、桥本来就架在空中；只查脚下是平地、却被东西占着的
			if h > 3.0 and h < 200.0 and c.r < 0.5 and not _over(lv, sh, img, p):
				miss["路"] += 1
		if h > 4.0 and v >= -4.5 and v <= 4.5:
			h -= _pad(lv, sh, img, p)
		if h > 4.0 and _wide(lv, p) and not _over(lv, sh, img, p):      # 高架轨道在图上是线，不是楼
			n["实楼"] += 1
			if v > -3.2 and v < 3.0 and not _near(sh, img, p):
				miss["实楼"] += 1
				if eg.size() < 12:
					eg.append("有楼但没画 (%d, %d) 高 %.0f" % [int(p.x), int(p.y), h])
	for k: String in ["楼", "路", "实楼"]:
		var rate := float(miss[k]) / float(maxi(n[k], 1))
		_is(n[k] > 100 and rate < 0.03, {"楼": "画的楼都真的有", "路": "画的路上没有楼挡着", "实楼": "真有的楼都画了"}[k], "%d 处里 %d 处不对，%.1f%%" % [n[k], miss[k], rate * 100.0])
	for s: String in eg:
		print("MAPTEST   例：", s)


func _read(sh: RefCounted, img: Array[Image], p: Vector2) -> Color:
	var ts: Array = sh.get("tiles")
	for i in ts.size():
		var a: Rect2 = ts[i]["rect"]
		if a.has_point(p):
			var s: Rect2 = ts[i]["src"]
			var q := s.position + (p - a.position) / a.size * s.size
			return img[i].get_pixel(int(q.x), int(q.y))
	return Color(0, 0, 0, 0)


## 脚下的台面比地形高多少：人工岛、码头整片垫在海面上，那几米不能算成楼。取周围陆地最低的一处
func _pad(lv: Node, sh: RefCounted, img: Array[Image], p: Vector2) -> float:
	var low := INF
	for d: float in [12.0, 25.0, 45.0]:
		for k in 8:
			var q := p + Vector2.from_angle(TAU * float(k) / 8.0) * d
			if _read(sh, img, q).r < 0.4:
				low = minf(low, float(lv.call("floor_at", q.x, q.y)) - float(lv.call("ground", q.x, q.y)))
	return maxf(low, 0.0) if low < INF else 0.0


## 旁边几米画着楼：点正好落在两栋之间的描线或楼边上，不算漏画
func _near(sh: RefCounted, img: Array[Image], p: Vector2) -> bool:
	for k in 8:
		if _read(sh, img, p + Vector2.from_angle(TAU * float(k) / 8.0) * 4.0).a * 18.0 - 7.0 < -3.2:
			return true
	return false


## 头顶架着、底下能走（高架路、桥、连廊）
func _over(lv: Node, sh: RefCounted, img: Array[Image], p: Vector2) -> bool:
	return not bool(lv.call("solid_at", Vector3(p.x, float(lv.call("ground", p.x, p.y)) + _pad(lv, sh, img, p) + 1.5, p.y)))


## 不是路灯、招牌这种小东西：四周 3 米都一样高
func _wide(lv: Node, p: Vector2) -> bool:
	for d: Vector2 in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		var q := p + d
		if float(lv.call("floor_at", q.x, q.y)) - float(lv.call("ground", q.x, q.y)) < 4.0:
			return false
	return true
