extends SceneTree
## 都市计划动效条：每个切换从点下去那一帧起，每两帧拍一格拼成一张，对着参考视频一格格看。时间按固定 60 帧走，和机器快慢无关。
## python -I _tasks/trailer/run_hidden.py . _shots/spstrip --resolution 1600x900 [--rendering-method gl_compatibility] --fixed-fps 60 -s res://_tasks/season/motion_strip.gd -- --tag=pc [--only=tab1,tab2,tab0,mash,sub,shop,open,claim,unlock,modal]
## 图：_shots/preview/strip_<tag>_<名字>.jpg，格子左上角是第几毫秒。
const Fake := preload("res://_tasks/season/fake_room.gd")
const COLS := 4
const W := 480

var _tag := "pc"
var _only: PackedStringArray = []
var _f := Fake.new()
var _p: Node


func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


## 点一下，然后每两帧拍一格
func _film(nm: String, act: Callable, tiles := 20) -> void:
	if not _only.is_empty() and not _only.has(nm):
		act.call()
		await _wait(70)
		return
	var im: Image
	var h := 0
	act.call()
	for i in tiles:
		await process_frame
		await RenderingServer.frame_post_draw
		var t := root.get_texture().get_image()
		t.convert(Image.FORMAT_RGB8)
		if im == null:
			h = roundi(W * float(t.get_height()) / float(t.get_width()))
			im = Image.create_empty(W * COLS, h * ceili(tiles / float(COLS)), false, Image.FORMAT_RGB8)
		t.resize(W, h, Image.INTERPOLATE_BILINEAR)
		var at := Vector2i(i % COLS, i / COLS) * Vector2i(W, h)
		im.blit_rect(t, Rect2i(0, 0, W, h), at)
		# 一格一个小刻度：白条长度 = 第几毫秒 ÷ 2
		im.fill_rect(Rect2i(at, Vector2i(maxi(roundi((i * 2 + 1) * 16.67 * 0.5), 2), 3)), Color.MAGENTA)
		await process_frame
	im.save_jpg("res://_shots/preview/strip_%s_%s.jpg" % [_tag, nm], 0.86)
	print("[strip] ", nm)
	await _wait(50)


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
		elif a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
	create_timer(170.0, true, false, true).timeout.connect(func() -> void:
		print("[strip] FAIL 超时")
		quit(2))
	var bg := ColorRect.new()
	bg.color = Color("7fa6c8")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_f.set_day(14)
	_f.level(23, 20)
	_f.season.merge({"xp": 210, "wk": 6400, "ch": 3, "tq": [0, 1, 1, 0], "t": [1, 41, 0, 0], "ts": [1, 0, 0, 0], "wq": [3, 5, 0, 0, 4], "w": [[12], [2], [1, 0], [1], [0, 1]],
			"ws": [0, 1, 0, 0, 0], "e": [3, 2, 200, 3, 30, 17, 2, 6, 3, 5, 0, 0], "es": [2, 2, 2, 2, 1, 0, 0, 0, 0, 0, 0, 0]}, true)
	_f.bind()
	await _wait(30)
	_p = (load("res://scripts/season/sp_page.gd") as GDScript).new()
	await _film("open", func() -> void:
		root.add_child(_p)
		_p.call("_goto", 0), 24)
	await _wait(60)
	await _film("tab1", func() -> void: _p.call("tap", "tab1"))
	await _film("sub", func() -> void: (_p.get("_sec") as Node).call("tap", "sub1" if int((_p.get("_sec") as Node).get("_sub")) != 1 else "sub0", Vector2.ZERO), 16)
	await _film("tab2", func() -> void: _p.call("tap", "tab2"))
	await _film("tab0", func() -> void: _p.call("tap", "tab0"))
	# 连着点：第二下在第一下放到一半时来
	await _film("mash", func() -> void:
		_p.call("tap", "tab1")
		for e: Array in [[9, "tab2"], [18, "tab0"]]:
			(func() -> void:
				await _wait(int(e[0]))
				_p.call("tap", e[1])).call(), 24)
	await _film("claim", func() -> void:
		_p.call("tap", "f21", Vector2(720, 420))
		_f.level(23, 21)
		_f.row["lingshi"] = 14640
		_f.answer("OK", {"op": "claim", "at": "f21", "gain": {"d": 0, "c": 1800, "shard": 0, "reveal": 0, "rune": 0, "gear": [], "skills": [], "picks": [0, 0, 0]}}, "season"))
	await _film("modal", func() -> void: _p.call("tap", "rules"), 12)
	(_p.get("_modal") as Node).call("shut")
	await _wait(30)
	await _film("shop", func() -> void: _p.call("tap", "shop"), 24)
	await _film("shop_x", func() -> void: _p.call("tap", "shop_x"), 12)
	_f.season["tier"] = 2
	_f.level(33, 21)
	_f.push()
	await _film("unlock", func() -> void: pass, 32)
	if is_instance_valid(_p.get("_modal")):
		(_p.get("_modal") as Node).call("shut")
	await _wait(40)
	await _film("gain", func() -> void:
		(_p.call("_pop") as Node).call("show_gain", [["d", "", 750], ["pick", "0", 2], ["skill", "baixiao_yufeng", 1], ["skill", "feihua_dunying", 2], ["reveal", "", 6], ["c", "", 41000]], 0), 24)
	if is_instance_valid(_p.get("_modal")):
		(_p.get("_modal") as Node).call("shut")
	await _wait(30)
	await _film("level", func() -> void: (_p.call("_pop") as Node).call("show_level", _p.get("_s"), 31, 33), 24)
	if is_instance_valid(_p.get("_modal")):
		(_p.get("_modal") as Node).call("shut")
	await _wait(30)
	await _film("close", func() -> void: _p.call("shut"), 8)
	print("[strip] PASS ", _tag)
	quit()
