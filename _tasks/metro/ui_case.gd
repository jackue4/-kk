extends SceneTree
## UI-01 各页自检的底子：假账号（fake_acct.gd）、真的走一遍按下松开、截图、停稳了没有、停着有没有白画。
## 子类写 func cases() -> void（可以 await），里面 page = 某页；最后自动打印 [名字] PASS / FAIL 并退出。
## 开关：--check 不截图（headless 用）/ --tag=xx 图名里的标 / --only=a,b 只拍名字这样开头的 / --part=xx 自己拆开并着跑
## 图：_shots/preview/<名字>_<tag>_<图名>.jpg。跑法见 run.py。

const Fake := preload("res://_tasks/metro/fake_acct.gd")
const K := preload("res://scripts/metro/mt_kit.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var name_ := "ui"
var f := Fake.new()
var page: Control
var check := false
var tag := "pc"
var only: PackedStringArray = []
var part := ""
var bad := 0


func cases() -> void:
	pass


func _initialize() -> void:
	root.unfocusable = true          # 人正在别的窗口里打字，别把焦点抢过来
	for a in OS.get_cmdline_user_args():
		if a == "--check":
			check = true
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--part="):
			part = a.trim_prefix("--part=")
	_go.call_deferred()


func _go() -> void:
	DirAccess.make_dir_recursive_absolute("res://_shots/preview")
	# 几个窗口接连开起来时，后一个会把前一个的焦点抢走，页面照规矩把按着的放掉，那一下就点空了。记一笔，run.py 认这行
	root.focus_exited.connect(func() -> void: print("[焦点] 被别的窗口抢走 %d 毫秒" % Time.get_ticks_msec()))
	await cases()
	var miss: Dictionary = (load("res://scripts/vivid/vk.gd") as GDScript).get("big_miss")
	if not miss.is_empty():      # 网页上这些大字没烘，补进 _tasks/ui_fonts/big_texts.gd 再重烘
		print("[%s] 大字没烘 %s" % [name_, str(miss)])
	print("[%s] %s %s %s" % [name_, "PASS" if bad == 0 else "FAIL", tag, part])
	# 真大厅里后台还在备料，和玩家关窗一样等它停了再退，直接 quit 偶尔会卡在退出上（R-98）
	await (load("res://scripts/pc/pc_keep.gd") as GDScript).call("rest", self)
	quit(1 if bad else 0)


func need(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("[%s] FAIL %s" % [name_, what])


## most：一帧最多算多久。页面的动画一帧最多走 0.04 秒（mt_motion.step），拍照要等它走完就照这个数
func secs(t: float, most := 9.0) -> void:
	for i in 2:
		await process_frame
	while t > 0.0:
		await process_frame
		t -= minf(root.get_process_delta_time(), most)


func snap(nm: String, wait := 0.7) -> void:
	await secs(wait, 0.04)
	if check or not only.is_empty() and not Array(only).any(func(o: String) -> bool: return nm.begins_with(o)):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/%s_%s_%s.jpg" % [name_, tag, nm], 0.9)


## 开一页，path 是页的脚本，tab 是翻到哪儿（"" 用默认）
func open(path: String, tab := "") -> void:
	page = (load(path) as GDScript).new()
	root.add_child(page)
	# 真的键盘、鼠标不许进来：藏着的窗口也会收到，人在别处按一下 Esc 弹窗就自己关了。自检是直接叫 page._input 的
	page.set_process_input(false)
	if tab != "":
		page.call("_set_tab", tab)


func shut_page() -> void:
	if is_instance_valid(page):
		page.call("close")
		await secs(0.4)


func pane() -> Object:
	return page.call("pane")


func deal() -> Object:
	return page.call("modal")


func _mouse(at: Vector2, on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	e.position = at * float(page.get("_k"))
	page.call("_input", e)


## 找编号在哪儿（整页坐标），没有 = Vector2.INF
func where(id: String) -> Vector2:
	var md: Object = deal()
	if md != null and float(md.get("_out")) < 0.0:
		for c: String in ["_foot", "_body"]:
			for h: Array in (md.get(c) as Object).get("hits") if md.get(c) != null else []:
				if str(h[0]) == id:
					return (h[1] as Rect2).get_center()
		return Vector2.INF
	for s: Control in [page.get("_head"), page.get("_foot"), page.get("_pane")]:
		var o: Vector2 = s.position if s != page.get("_pane") else (page.call("band") as Rect2).position
		for q: Control in s.get("cells"):
			if q.is_visible_in_tree():
				for h: Array in q.get("hits"):
					if str(h[0]) == id:
						return o + q.position + ((q.get_parent() as Control).position if q.get_parent() != s else Vector2.ZERO) + (h[1] as Rect2).get_center()
		for g: Variant in s.get("grids") if s.get("grids") != null else []:
			if str(id).begins_with(str(g.get("id")) + ":"):
				var i := int(id.get_slice(":", 1))
				g.call("show_index", i)
				return o + (g as Control).position + (g.call("rect_of", i) as Rect2).get_center()
	return Vector2.INF


## 弹窗刚出来、刚出结果的头一小会儿不收点击（mt_deal.gd 的 EARLY），人也没这么快
func ripe() -> void:
	while is_instance_valid(page) and page.has_method("modal") and deal() != null and minf(float(deal().get("_t")), float(deal().get("_st_t")) if str(deal().get("st")) == "done" else 9.0) < 0.46:
		await process_frame


## 真的点一下：找到、按下、松开。点不到就记一次失败
func click(id: String, wait := 0.45) -> void:
	await secs(wait)
	await ripe()
	var p := where(id)
	if p == Vector2.INF:
		need(false, "点不到 %s" % id)
		return
	_mouse(p, true)
	await process_frame
	_mouse(p, false)


## 拖：从 a 到 b（整页坐标），走 n 帧
func swipe(a: Vector2, b: Vector2, n := 8) -> void:
	_mouse(a, true)
	for i in n:
		var e := InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT      # 没有这个，页面会当成键早就松了
		e.position = a.lerp(b, float(i + 1) / float(n)) * float(page.get("_k"))
		page.call("_input", e)
		await process_frame
	_mouse(b, false)


## 弹窗里那笔走完（成了或退回来）
func wait_deal() -> void:
	for i in 900:
		var md: Object = deal()
		if md == null or str(md.get("st")) != "wait":
			return
		await process_frame


## 页上那笔（不走弹窗的）走完
func wait_trade() -> void:
	for i in 900:
		if not bool((page.get("trade") as Object).call("busy")):
			await process_frame
			return
		await process_frame


## 动完以后什么都该摆正：没有歪着、偏着、缩着、半透明的格子（一直滚的大字 mt_type 不算）。ok(cell) 返回 true 的放过
func still(what: String, ok := Callable()) -> void:
	for q: Node in page.find_children("*", "Control", true, false):
		if q.is_queued_for_deletion() or not q.has_method("pose") or q.get_parent().has_method("kick") or not (q as Control).is_visible_in_tree() or (ok.is_valid() and bool(ok.call(q))):
			continue
		var turn := float(q.get("turn"))
		if (q.get("slip") as Vector2).length() > 0.6 or absf(turn) > 0.004 or (q.get("zoom") as Vector2).distance_to(Vector2.ONE) > 0.01 or (q as Control).modulate.a < 0.99:
			need(false, "%s 有一格没摆正 %s %s %.3f %s %.2f" % [what, (q as Control).position, q.get("slip"), turn, q.get("zoom"), (q as Control).modulate.a])


## 停着不动 t 秒，看重画了几块。滚动大字、呼吸只挪变换，不该算进来
func idle_draws(what: String, t := 0.8, most := 0) -> void:
	await secs(1.2)
	var n := K.Cell.draws
	await secs(t)
	need(K.Cell.draws - n <= most, "%s 停着还重画了 %d 块" % [what, K.Cell.draws - n])
