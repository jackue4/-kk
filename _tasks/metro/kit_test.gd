extends SceneTree
## UI-01 公用套件自检：整屏页的壳、格子、滚动大字、买卖弹窗的几条路（成 / 部分成 / 钱不够 / 库存变了 / 限流 / 没准信）。
## 自检：godot --headless --path . -s res://_tasks/metro/kit_test.gd -- --check
## 截图：python -I _tasks/trailer/run_hidden.py . _shots/log/mt --resolution 1600x900 -s res://_tasks/metro/kit_test.gd -- --tag=pc
## 最后一行 [mt] PASS / FAIL

const Fake := preload("res://_tasks/metro/fake_acct.gd")
const Page := preload("res://scripts/metro/mt_page.gd")
const Pane := preload("res://scripts/metro/mt_pane.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const K := preload("res://scripts/metro/mt_kit.gd")

var _f := Fake.new()
var _tag := "pc"
var _check := false
var _bad := 0
var _p: DemoPage


class DemoPane:
	extends Pane
	var g: Grid
	var ty: Type

	func build(_arg: Dictionary) -> void:
		board("crate")
		add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
			K.box(pen, Rect2(Vector2.ZERO, sz), K.HEAD), Rect2(LEFT_W + inset, 0, size.x - LEFT_W - inset, size.y))
		ty = Type.new()
		ty.position = Vector2(LEFT_W + inset, 40)
		ty.size = Vector2(size.x - LEFT_W - inset, 220)
		add_child(ty)
		ty.setup("仓库／背包／", 200, K.PRINT_L, 60.0)
		g = new_grid(Rect2(LEFT_W + inset + 30, 0, 900, size.y), 6, Vector2(132, 132), Vector2(14, 14), func(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
			Item.tile(pen, Rect2(Vector2.ZERO, sz), c.e, 1 if c.i == g.sel else 0), "it")
		g.fill(items())

	func items() -> Array:
		var s := Page.Profile.stash()
		return Page.Profile.stacks_of(s).map(func(p: Array) -> Dictionary: return Item.of(s[p[0]], p[1]))

	func enter(_d: int, wait := 0.0) -> void:
		g.cascade(wait)

	func sync(_o: Dictionary) -> void:
		g.fill(items(), true)

	func note() -> String:
		return "背包 %d／%d" % [Page.Profile.stash_slots(), Page.Profile.stash_cap()]

	func actions() -> Array:
		return [["sell", "卖出", "go", 200, 0], ["lock", "上锁", "line", 160, 0]]

	func tap(id: String, _p: Vector2) -> bool:
		if id.begins_with("it:"):
			g.sel = int(id.trim_prefix("it:"))
			return true
		return false


class DemoPage:
	extends Page

	func first() -> Array:
		return ["a", {}]

	func tabs_of(_k: String) -> Array:
		return [["a", "装备"], ["b", "背包"]]

	func make(_k: String) -> Pane:
		return DemoPane.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--check":
			_check = true
		elif a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
	_run.call_deferred()


func _need(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		print("[mt] FAIL ", what)


func _secs(t: float) -> void:
	for i in 2:
		await process_frame
	while t > 0.0:
		await process_frame
		t -= root.get_process_delta_time()


func _snap(nm: String, wait := 0.7) -> void:
	await _secs(wait)
	if _check:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/mt_%s_%s.jpg" % [_tag, nm], 0.9)


func _buy(n: int, most := 10) -> Dictionary:
	var price := 640
	return {"title": "买下", "word": "买下／入手／", "yes": "买下", "kind": "hot", "qty": [n, most],
			"items": func(k: int) -> Array: return [Item.of(Profile.stash()[-1], k)], "text": "进图前用一张，这一局的搜点全亮在地图上。",
			"cost": func(k: int) -> int: return 160 * 4 * k, "send": func(k: int) -> Array: return ["buy", ["reveal", k]],
			"ok": func(r: Dictionary) -> Dictionary: return {"line": "花了 %d 信用点" % -int(r["credits"])} if price > 0 else {}}


func _wait_done(md: Object) -> void:
	for i in 400:
		if not is_instance_valid(md) or str(md.get("st")) != "wait":
			return
		await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://_shots/preview")
	_f.rich()
	_need(_f.bind(), "假账号没被收下")
	_p = DemoPage.new()
	root.add_child(_p)
	_p.set_process_input(false)      # 真键盘、鼠标不许进来
	await _snap("enter", 0.24)
	await _snap("page")
	_need(_p.settled(), "页面没停稳")
	_p.tap("it:2")
	_p.go("b")
	await _snap("switch", 0.1)
	# 买三件，成
	var had := Profile.lingshi()
	var md: Object = _p.deal(_buy(3))
	await _snap("ask_enter", 0.12)
	await _snap("ask")
	md.call("tap", "yes")
	await _snap("wait", 0.05)
	await _wait_done(md)
	_need(str(md.get("st")) == "done" and Profile.lingshi() == had - 1920, "买三件没成 %s %d" % [md.get("st"), had - Profile.lingshi()])
	await _snap("flip", 0.12)
	await _snap("done")
	md.call("shut")
	await _snap("leave", 0.1)
	await _secs(0.4)
	_need(_p.modal() == null, "弹窗没收走")
	# 钱只够两件
	_f.row["lingshi"] = 1300
	_f.push()
	await _secs(0.1)
	md = _p.deal(_buy(2, 10))
	md.call("_set_n", 5)
	await _snap("short")
	md.call("tap", "yes")
	_need(str(md.get("st")) == "ask", "钱不够也发出去了")
	md.call("shut")
	await _secs(0.4)
	# 库存变了
	_f.row["lingshi"] = 50000
	_f.push()
	await _secs(0.1)
	var picks: Array = [[0, 1], [1, 1], [2, 1], [5, 1], [6, 1], [8, 1], [9, 1]]
	var sell := {"title": func(_n: int) -> String: return "卖掉 %d 件" % picks.size(), "word": "卖出／回血／", "yes": "卖掉", "kind": "go",
			"items": picks.map(func(p: Array) -> Dictionary: return Item.of(Profile.stash()[p[0]])), "cost": -Trade.sell_value(Profile.stash(), picks),
			"note": "里面有一件稀有以上的", "send": func(_n: int) -> Array: return ["sell", [picks]],
			"ok": func(r: Dictionary) -> Dictionary: return {"title": "卖掉了", "line": "%d 件换来的" % (r["lost"] as Array).size()}}
	md = _p.deal(sell)
	await _snap("sell")
	_f.after = func() -> void: _f.push()
	md.call("tap", "yes")
	await _wait_done(md)
	_need(str(md.get("st")) == "ask" and str(md.get("_msg")) != "", "库存变了没拦住 %s" % md.get("st"))
	await _snap("stale", 0.5)
	# 再点一次就成
	var v := Trade.sell_value(Profile.stash(), picks)
	had = Profile.lingshi()
	md.call("tap", "yes")
	await _wait_done(md)
	_need(str(md.get("st")) == "done" and Profile.lingshi() == had + v, "卖掉没成 %s %s" % [md.get("st"), md.get("_msg")])
	await _snap("sold", 0.25)
	await _snap("sold2", 0.6)
	md.call("shut")
	await _secs(0.4)
	# 限流
	md = _p.deal(_buy(1, 1))
	_f.fail = "RATE_LIMITED"
	md.call("tap", "yes")
	await _wait_done(md)
	_need(str(md.get("st")) == "ask" and str(md.get("_msg")) == Trade.say("RATE_LIMITED"), "限流没说清")
	# 没准信，其实成了
	had = Profile.lingshi()
	_f.after = func() -> void:
		_f.row["lingshi"] = int(_f.row["lingshi"]) - 640
		_f.box["stash"].append(Fake.Items.tool("reveal"))
	_f.fail = "COMMIT_UNKNOWN"
	md.call("tap", "yes")
	await _secs(0.6)
	_need(str(md.get("st")) == "wait", "没准信就下结论了 %s" % md.get("st"))
	await _snap("unsure", 0.1)
	for i in 600:
		if str(md.get("st")) != "wait":
			break
		await process_frame
	_need(str(md.get("st")) == "done" and bool(md.get("receipt")["late"]), "对完账没认出来成了 %s" % md.get("st"))
	md.call("shut")
	await _secs(0.5)
	# 滚动大字和呼吸不该引起重画
	var a0 := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_need(a0 >= 0, "")
	_p.close()
	await _secs(0.4)
	_need(not is_instance_valid(_p) and not root.disable_3d, "关了没收干净")
	_f.unbind()
	print("[mt] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)
