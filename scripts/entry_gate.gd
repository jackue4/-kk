extends Node
## 整屏页的进场（2026-12-14 通用进场）。hud._gate(名字) → EntryGate.open。
## 用户 2026-12-29：打开整页都用这同一个转场，一页接着开另一页也是；资源已经读好了也照样走，不当场开。
## 负责人：「加载改成通用的，老的都替换掉（指主页入口那几个 ui；地图的加载保留之前的），第一次进去的时候会卡顿、不流畅，重点优化」。
## 备战 / 商店（mt_page.gd）：盖着的时候把一屏都画好，菱形窗打开那一刻它才进场。
## 等级是备战里的一屏，单独有题名和清单：从手机里直接开的只要那一屏的东西。
## 分四步，重活全压在盖严之后：
##   一、点下去：只盖通用载入页（load_veil.gd，斜条扫入）；这颗入口要现读的资源（entry_gate_res.gd 的清单）同时交给后台线程读，主线程这半秒什么都不干
##       （连「文件在不在」都在后台问：盘忙的时候问七十几个文件主线程能卡两秒）；
##   二、盖严了：等清单读完（没有线程的网页版在这里一帧读几个，每帧最多 BUDGET_MS 毫秒）；
##   三、真开页（hud._open_xxx）。页接管入口盖的这一张，搭好了它来 finish；
##   四、载入页等连着几帧不卡了才开菱形窗（load_veil.gd 的 SETTLE_N）。
## 贴图这类读进来的资源页关了就放（页开着的时候谁也不会把它们卸掉重读）。故意不写 class_name。

const SELF_PATH := "res://scripts/entry_gate.gd"
const LoadVeil := preload("res://scripts/load_veil.gd")
const Res := preload("res://scripts/entry_gate_res.gd")
## 载入页上的 [题名, 副题]（页自己盖载入页的那三个和页里写的一样）
const ENTRIES := {
	"fajue": ["魔 法", "搭 个 台 子"],
	"codex": ["传 承 图 鉴", "翻 到 那 一 页"],
	"draw": ["抽 传 承", "星 星 就 位"],
	"prep": ["备 战", "翻 翻 背 包"],
	"shop": ["商 店", "开 门 营 业"],
	"rank": ["等 级", "看 看 下 一 级"],
}
## 都市计划和任务页归手机总控开（ph_ctl.gd，局内也能开），用的是同一个转场，题名放在一起
const OTHER := {
	"season": ["都 市 计 划", "看 看 这 一 季"],
	"quest": ["任 务", "今 天 干 点 啥"],
}
## 这三张是平面页，转场走快一点（负责人 12-14：「这三个要快一点」）
const KEEP := {"prep": 1.7, "shop": 1.7, "rank": 1.7}
const BUDGET_MS := 10.0     # 没有线程时：每帧最多花这么多毫秒读清单
const WORKERS := 2          # 后台开几条线读清单（多了抢盘、主线程也跟着顿）
const WAIT_MAX := 3.0       # 盖严以后最多再等清单这么久（秒）：盘特别忙 / 机器特别慢时不死等，剩下的页自己现读（反正盖着）

static var cur: Node        # 正在进场的那一次（载入页撤了就清）

var hud: Node
var key := ""
var to := ""                 # 开出来直接翻到哪一屏（stash、shop:blade…）
var back := ""               # 开出来的这页关了以后接着开哪页，"" = 回大厅
var no_res := false         # 不预读清单（--ev-nores：重新量清单时用，见 entry_gate_res.gd 头上的说明）
var _ui: Node
var _under: Node            # 刚关掉的那页，盖严了就收走
var _veil: Control
var _state := 0             # 0 扫入  1 盖严、读清单  2 开页  3 等撤  4 载入页撤了、等页关
var _todo: Array[String] = []
var _keep: Array = []       # 读进来的资源（后台线程往里放，_mx 管着）
var _mx := Mutex.new()
var _tasks: Array[int] = []
var _n_done := 0            # 后台读完了几个（_mx 管着）
var _abort := false
var _total := 0
var _page: Node
var _threads := false
var _cov_ms := 0            # 盖严的那一刻
var _last_ms := 0           # 上一帧的时刻（没有线程时按帧长放宽每帧的读盘预算）


## 载入页开窗以后页面就能点了，那时不算忙：手快点了「去商店」，下一次转场得接得上
static func busy() -> bool:
	if cur == null or not is_instance_valid(cur) or cur.is_queued_for_deletion():
		return false
	var v: Variant = cur.get("_veil")
	return not is_instance_valid(v) or bool((v as Object).call("covering"))


## 开一页。ui = 页挂在谁下面（level_select.gd 那一层）；to_ 是 ENTRIES 里的名字，或者 level_select.page_of 认得的页名
static func open(hud_: Node, ui: Node, to_: String, under: Node = null, back_ := "") -> bool:
	if busy() or is_instance_valid(LoadVeil.gate):
		return false
	var k := to_ if ENTRIES.has(to_) else str(ui.call("page_of", to_))
	var g: Node = (load(SELF_PATH) as GDScript).new()
	g.set("hud", hud_)
	g.set("key", k)
	g.set("to", to_)
	g.set("back", back_)
	g.set("_under", under)
	cur = g
	ui.add_child(g)
	return true


## 主城界面搭起来时调一次（hud._build_dock）：这个脚本连着载入页、清单就都读进来了；
## 再把题名按载入页上的字号各排一遍（大字第一次画要现栅格化，排在主城开场、不排在点入口的那一帧）
static func prime(host: Node) -> void:
	var v: Control = LoadVeil.new()
	var words: Array[String] = []
	for e: Array in ENTRIES.values() + OTHER.values():
		words.append(str(e[0]))
		words.append(str(e[1]))
	var vp := host.get_viewport()
	var h := vp.get_visible_rect().size.y if vp != null else 900.0
	v.call("prime_text", words, h)
	v.free()
	# 再真画一遍（几乎全透明、十来帧）：斜条 / 题名 / 菱形窗三段各自的画法第一次画到要现编渲染管线、大字的贴图第一次画到才上传，
	# 都放在主城开场这会儿，不留到第一次点入口的那一帧（量过：第一次盖载入页那一帧光画就 130 毫秒）
	LoadVeil.make_primer(host, words)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = get_parent()
	var e: Array = ENTRIES[key]
	_veil = LoadVeil.make_gate(_ui, str(e[0]), str(e[1]))
	_veil.set("speed", float(KEEP.get(key, 1.0)))
	_threads = OS.has_feature("threads") and OS.get_processor_count() > 1 and not OS.get_cmdline_user_args().has("--ev-nothreads")      # --ev-nothreads：桌面上试网页版那条不开线程的路
	no_res = OS.get_cmdline_user_args().has("--ev-nores")
	if not no_res:
		for p: String in (Res.LIST.get(key, []) as Array):
			if not ResourceLoader.has_cached(p):
				_todo.append(p)
	_total = _todo.size()
	if _threads and _total > 0:
		for w in WORKERS:
			_tasks.append(WorkerThreadPool.add_task(_bg_load.bind(w), false, "entry_gate"))
		_todo.clear()      # 归后台了（_bg_load 自己按下标分）


## 后台线程：清单里第 w、w + WORKERS、… 个资源挨个读（在不在也在这儿问），读到的收进 _keep
func _bg_load(w: int) -> void:
	var lst: Array = Res.LIST.get(key, [])
	var i := w
	while i < lst.size() and not _abort:
		var p := str(lst[i])
		i += WORKERS
		var r: Resource = null
		if not ResourceLoader.has_cached(p) and ResourceLoader.exists(p):
			r = ResourceLoader.load(p)
		elif ResourceLoader.has_cached(p):
			r = ResourceLoader.load(p)
		_mx.lock()
		if r != null:
			_keep.append(r)
		_n_done += 1
		_mx.unlock()


## 没有线程：主线程一帧读几个，读到 BUDGET_MS 毫秒就收手（载入页还要接着转）
func _pump_sync() -> void:
	# 帧本来就长的机器（十帧上下）预算跟着放宽到帧长的三成：不然一帧只读得了一个，七十几个资源要读十几秒
	var now_ms := Time.get_ticks_msec()
	var budget := maxf(BUDGET_MS, float(now_ms - _last_ms) * 0.3) if _last_ms > 0 else BUDGET_MS
	_last_ms = now_ms
	var t0 := Time.get_ticks_usec()
	while not _todo.is_empty() and float(Time.get_ticks_usec() - t0) * 0.001 < budget:
		var p: String = _todo.pop_back()
		var r: Resource = load(p) if ResourceLoader.exists(p) else null
		if r != null:
			_keep.append(r)


## 清单还剩几个没读
func _left() -> int:
	if _tasks.is_empty():
		return _todo.size()
	for id in _tasks:
		if not WorkerThreadPool.is_task_completed(id):
			return 1
	return 0


## 清单读了几成
func _pre() -> float:
	if _total <= 0 or _left() == 0:
		return 1.0
	if _tasks.is_empty():
		return 1.0 - float(_todo.size()) / float(_total)
	_mx.lock()
	var n := _n_done
	_mx.unlock()
	return clampf(float(n) / float((Res.LIST.get(key, []) as Array).size()), 0.0, 0.98)


func _process(_dt: float) -> void:
	if _state < 4 and not is_instance_valid(_veil):
		_release()      # 载入页没了（开完了，或者被谁删了）
		return
	match _state:
		0:
			_veil.set("pre", _pre() * 0.5)
			if bool(_veil.call("is_covered")):
				_state = 1
				_cov_ms = Time.get_ticks_msec()
				if is_instance_valid(_under):
					_under.queue_free()
		1:
			if _tasks.is_empty():
				_pump_sync()
			_veil.set("pre", _pre())
			if _left() == 0 or float(Time.get_ticks_msec() - _cov_ms) * 0.001 > WAIT_MAX:
				_state = 2
		2:
			_veil.set("pre", 1.0)
			_open_page()
		3:
			if not bool(_veil.call("covering")):
				_release()      # 窗开了就放手：再压在最上面会和下一次转场抢
				return
			if not is_instance_valid(_page) or _page.is_queued_for_deletion():
				_veil.call("finish")      # 页自己没了（开到一半被关）：别让载入页盖着不走
			if _veil.get_index() != _ui.get_child_count() - 1:
				_veil.move_to_front()      # 页是后挂上来的：载入页一直压在最上面（也挡着鼠标）
		4:
			if not is_instance_valid(_page) or _page.is_queued_for_deletion():
				queue_free()      # 页关了：攥着的资源放手


func _open_page() -> void:
	match key:
		"fajue":
			hud.call("_open_fajue")
		"codex", "draw":
			hud.call("_open_inherit", key == "codex")
		_:
			hud.call("_open_abode", to)
	_page = null
	for c in _ui.get_children():
		if c != self and c != _veil and c.has_signal("closed") and c.has_method("close") and not c.is_queued_for_deletion():
			_page = c
	if _page == null:
		# 这半秒里情况变了（开始换场 / 别的页先开了 …）：hud 没开成，载入页原样打开
		_veil.call("finish")
		hud.call("_mouse_back")
	elif back != "":
		_page.set("next", back)
	_state = 3
	if is_instance_valid(_veil):
		_veil.move_to_front()


func _release() -> void:
	if cur == self:
		cur = null
	_state = 4
	if not is_instance_valid(_page):
		queue_free()


func _exit_tree() -> void:
	if cur == self:
		cur = null
	# 后台还在读（开到一半整个界面被拆了）：叫它停、等它把手上这一个读完，别让线程摸着一个删掉的节点
	_abort = true
	for id in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
