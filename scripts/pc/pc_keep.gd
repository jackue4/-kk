extends Node
## PF-184（2026-12-26）：只在 Windows 原生客户端（Forward+）跑。界面、招式、音效第一次用到才读文件，盘闲的时候一下二三十毫秒，
## 盘忙的时候（机械盘上实测）一下能停一两秒：翻一页图鉴读八张图、抽十连读二十几张、第一次出拳读一条音效。
## 传承的脚本还要现编译，和盘快慢无关：首领战来帮忙的十来个人各带一枚传承，头一次出招每个停一两百毫秒。
## 这里开一条低优先级的后台线程，进大厅以后挨个先读好，拿在手里直到退出，后面的 load() 都是现成的。
## 全部加起来磁盘上二十几兆。手机和网页内存紧，不走这里（on() 只认 Forward+），照旧用 entry_gate.gd 那套。
## 引用放在节点身上、不放静态变量：脚本里的静态变量攥着贴图和材质，退出时引擎会报没释放。故意不写 class_name。

const PerfFlags := preload("res://scripts/perf_flags.gd")
const Gate := preload("res://scripts/entry_gate_res.gd")
const Res := preload("res://scripts/pc/pc_keep_res.gd")
const Mats := preload("res://scripts/pc/pc_keep_mats.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Models := preload("res://scripts/creature_model.gd")
const Items := preload("res://scripts/raid_items.gd")
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const EXT := ["png", "webp", "jpg", "svg", "mp3", "ogg", "wav", "res", "gdshader", "glb", "gltf", "gd"]
## 打起来要用的：不管在大厅还是已经进图，都接着读
const FIGHT_DIRS := ["res://assets/audio/sfx/", "res://assets/audio/sfx/fajue/", "res://assets/hero/",
		"res://scripts/nova_fx/", "res://scripts/heroes/", "res://scripts/fajue/", "res://scripts/boss_kit/", "res://scripts/city_boss/",
		"res://scripts/boss_aid/", "res://scripts/brawl/"]
## 界面里一屏一屏翻的图：排在各页自己的东西后面读，换场的时候先停一停，别和建城抢盘
const UI_DIRS := ["res://assets/vehicle/", "res://assets/inherit/icons/", "res://assets/inherit/icons_hd/", "res://assets/inherit/relief/",
		"res://assets/inherit/",
		"res://assets/ui/realm/", "res://assets/ui/", "res://assets/fajue/drops/", "res://assets/audio/inherit/"]
## 不在上面几个目录、也不在 entry_gate_res.gd 清单里的（--verbose 走查全部界面摘出来的）
const UI_FILES := ["res://scripts/vehicle/vh_car.gd", "res://scripts/vehicle/vh_air.gd", "res://shaders/vehicle/vh_body.gdshader",
		"res://shaders/vehicle/vh_lamp.gdshader", "res://scripts/phone/ph_cars.gd", "res://scripts/dailyquest/dq_page.gd", "res://scripts/season/sp_page.gd",
		"res://assets/ui/season/icons.webp", "res://assets/ui/season/mark.webp", "res://assets/ui/season/print.webp",
		"res://assets/ui/season/pigeon_a.webp", "res://assets/ui/season/pigeon_b.webp", "res://scripts/phone/ph_garage.gd",
		"res://shaders/phone/ph_floor.gdshader", "res://shaders/phone/ph_text3d.gdshader", "res://shaders/phone/ph_lock.gdshader",
		"res://scripts/academy/ac_notice_ui.gd", "res://scripts/academy/ac_rank_ui.gd",
		"res://assets/fonts/msdf_baked.res", "res://assets/fonts/SmileySans-Oblique.subset.ttf",
		"res://assets/inherit/dslv_noise_cpu.png", "res://assets/audio/inherit/dissolve_ignite.ogg", "res://assets/audio/inherit/dissolve_burn.ogg"]
## 掉在地上的几样，涩谷城外的野外精英（ex_mobs.gd），搜东西的点上摆的几样（city_geo.gd 的 site_props）
const DROPS := ["chest", "pouch", "purse", "scroll", "map_shibuya/field_crab", "map_shibuya/field_tricera", "map_shibuya/field_stego",
		"map_shibuya/field_dilo", "map_shibuya/field_trex", "map_shibuya/field_yeti", "map_shibuya/hb_stock_trash",
		"map_shibuya/hb_stock_crate", "map_shibuya/hb_stock_fridge", "map_shibuya/hb_stock_medkit", "map_shibuya/hb_stock_pc",
		"map_shibuya/hb_stock_safe", "map_shibuya/hb_stock_safe_big", "map_shibuya/hb_stock_cone", "map_shibuya/hb_stock_cargo"]
## 单独几个文件：觉醒键头一回弹出来、传承名录、撤离演出、打斗里会切到的三首曲子（一首几兆，切歌那一下现读要停二三十毫秒）
const MORE := ["res://assets/ui/touch/awaken.png", "res://scripts/inherit/inherit_registry.gd", "res://scripts/extract_cine.gd",
		"res://content/common_bgm_explore/audio/explore.mp3", "res://content/common_bgm_battle/audio/battle.mp3",
		"res://content/common_bgm_boss_city/audio/boss_city.mp3"]
## 走到新地方顶上题的地名：city_wild.gd 的 place() 里直接写着的那几个，和小字里的
const PLACES := "涩谷全向十字路口西南海湾浜町沙滩海边小镇风车岭峠顶北海岸 · 推荐战力0123456789.万亿"
const PALM := "res://scripts/inherit/fozhang/"      # 佛掌的脚本自己 preload 了一尊佛像模型，读它和读模型一样
# 地图数据，正式大世界的排前面。前两份是进城以后还一直在现读的，换场中也先读
const MAPS := ["map_shibuya", "map_sfgate", "map_nyc", "map_tokyo_tower"]
const MAPS_NOW := ["cu_sites.bin", "hb_fair.bin"]
const MARK := "user://pc_keep.txt"      # 各页的着色器在这台电脑、这版显卡驱动上编过了
const VEIL_MAX := 20.0         # 头一次启动最多盖这么多秒，读盘再慢也先放人进去
const SETTLE := 1.0            # 大厅亮出来以后等这么多秒再开始读
const PARTS := 4               # 样品分几帧摆：和 city_level.prewarm 等的帧数一样，一帧全摆上新电脑要停三秒
const GAP_MS := 2              # 两个文件之间歇一下，主线程这时要读盘插得进来

var _th: Thread
var _keep: Array[Resource] = []
var _stop := false
var _hold := true              # 主线程每帧写：现在是不是在换场（头尾淡入淡出还看得见画面）
var _dark := false             # 主线程每帧写：换场而且盖严了，这时停几十毫秒没人看得见
var _yield := false            # 主线程每帧写：换场了、关卡还没建，主线程正一个个读关卡脚本。这时两边一起读会互相等，进城慢一两秒
var _read := false             # 文件都读完了
var _posed := false
var _later: Array = []         # 读到了、还没编的着色器和材质（后台线程自己用）
var _wait_dark := false        # 从现在起着色器只记进 _later，换场盖着黑幕时才编
var _solid: Array[String] = [] # 打起来要用的模型，也等黑幕：带着材质的网格一读进来引擎就现编，新电脑上大厅会停一百多毫秒
var _first := false            # 头一次启动，正盖着大厅
var _first_k := 0.0            # 后台线程写：盖着的时候要编的做到几成了
var _first_t := 0.0
var _kind_i := 0
var _seen_path := {}           # 读过的（后台线程自己用）
var _when := ""                # 各段读完的时刻，--pc-keep-log 打出来
var _done := false
var _fonts: Array = []         # 标题、正文、地名三套距离场字体的编号
var _text: Array = []          # 要先做好的大字 [字体编号们, 字]
var _ink_n := 0                # 其中现算了几个
var _made: Array = []          # 脚本里拼代码造的着色器
var _mat_n := 0
var _seen_res := {}            # 着色器看过了的（后台线程自己用）
var _shader_n := 0
var _skins: Array[String] = []  # 还没磨平的皮肤
var _line_n := 0
var _calm := 0.0
var _tried := {}                # 这次换场里已经看过的模型
var _mob_n := 0
var _title_n := 0               # 备好了几位首领的题名
var _looks := {}                # 拼过的方块人
var _wild := {}                 # 涩谷城外的怪：模型 → 文件
var _main: Node
var _drawn := {}                # 画过样品的材质，留着管线才留着（只有主线程用）
var _shapes := {}
var _stand: Node3D              # 黑幕里摆样品的架子
var _part := PARTS              # 摆到第几份了


static func on() -> bool:
	return not OS.has_feature("web") and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless" \
			and RenderingServer.get_current_rendering_method() == "forward_plus" and not PerfFlags.baseline("PF-184")


## 大厅界面搭起来时调（hud._build_dock）。重搭界面不重复挂
static func start(main: Node) -> void:
	if main == null or not on() or main.has_node(^"PcKeep"):
		return
	var k: Node = (load("res://scripts/pc/pc_keep.gd") as GDScript).new()
	k.name = "PcKeep"
	main.add_child.call_deferred(k)
	_hold_quit(main)


## 点关窗时先让这里收工再退（PF-185）。有两种情况会退不掉、进程一直挂着：开了单独渲染线程、头一帧还没过就退；
## 后台线程正读着东西，主线程已经在收尾，两边互相等
static func _hold_quit(main: Node) -> void:
	if not main.is_inside_tree() or not main.get_tree().auto_accept_quit:
		return      # 关窗已经有人接管（net.gd），它自己会来叫 rest
	var tree := main.get_tree()
	tree.auto_accept_quit = false
	tree.root.close_requested.connect(func() -> void:
		await rest(tree)
		var net: Variant = main.get("net") if is_instance_valid(main) else null
		if not (is_instance_valid(net) and bool((net as Object).get("_lan_open"))):
			tree.quit())


## 退出前调：过了开头几帧、后台线程停了才返回。最多等 REST_MAX 秒
const REST_MAX := 10.0
static func rest(tree: SceneTree) -> void:
	while Engine.get_process_frames() < 4:      # 数处理帧，不数出图：最小化着也得关得掉
		await tree.process_frame
	var t0 := Time.get_ticks_msec()
	for k: Node in tree.root.find_children("PcKeep", "", true, false):
		k.set_process(false)
		k.set("_stop", true)
		while is_instance_valid(k) and k.get("_th") != null and (k.get("_th") as Thread).is_alive() \
				and Time.get_ticks_msec() - t0 < REST_MAX * 1000.0:
			await tree.process_frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent()
	set_process_input(false)
	if _fresh():
		_veil()


## 各页的着色器平时在大厅里编，存过的一个十几毫秒，看不出来。新电脑、刚换驱动时没存过，一个一两百毫秒，
## 大厅刚亮出来就连着卡，所以头一次启动先盖着编完再亮（和网页开机预热 main._boot_warm 盖的是同一层）
func _fresh() -> bool:
	var q: Variant = _main.get("quest_boot")
	if is_instance_valid(q) and str((q as Object).get("boot_ch")) != "":
		return false      # 新号开机直接进涩谷，黑幕本来就盖着
	return _main.get("level") == null and is_instance_valid(_main.get("level_ui")) and is_instance_valid(_main.get("player")) \
			and not (FileAccess.file_exists(MARK) and FileAccess.get_file_as_string(MARK) == _stamp())


static func _stamp() -> String:
	var rd := RenderingServer.get_rendering_device()
	return "%s %s" % [Engine.get_version_info()["string"], rd.get_device_pipeline_cache_uuid() if rd != null else ""]


## 盖的是关卡载入页，没挑过图就只有黑底、校徽和进度
func _veil() -> void:
	_first = true
	(_main.get("player") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var fade: ColorRect = (_main.get("level_ui") as Object).get("_fade")
	fade.color.a = 1.0
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_input(true)


## 只在头一次启动盖着时开。鼠标有黑幕挡，按键得自己吞：这时按 Esc 开手机进车库，它会把「主角停着」当成原样记下，关掉后人就动不了
func _input(e: InputEvent) -> void:
	if not e is InputEventMouse:
		get_viewport().set_input_as_handled()


func _unveil() -> void:
	_first = false
	if _first_k >= 1.0:
		var f := FileAccess.open(MARK, FileAccess.WRITE)
		if f != null:
			f.store_string(_stamp())
	var ui: Object = _main.get("level_ui")
	if not _hold:
		await ui.call("settle", 1.0)
	if not bool(_main.get("_switching")):      # 正在换场的话，放人和揭黑幕都归换场那边
		if not bool(_main.get("_server_room")):      # 联机房间等服务器的底数到了才放人
			(_main.get("player") as Node).process_mode = Node.PROCESS_MODE_INHERIT
		ui.call("fade", 0.0, 0.5)
	set_process_input(false)


func _process(dt: float) -> void:
	_hold = bool(_main.get("_switching"))
	_dark = (_hold or _first) and _covered()
	_yield = _hold and _main.get("level") == null
	if _part < PARTS and is_instance_valid(_stand):
		_put()
	if _first:
		_first_t += dt
		(_main.get("level_ui") as Object).call("set_progress", _first_k * 0.95)
		if _hold or _first_k >= 1.0 or _first_t > VEIL_MAX:
			_dark = false
			_unveil()
	if _dark and _hold:
		_mobs()
	elif not _hold and not _tried.is_empty():
		_tried.clear()
	if _read and not _posed:
		_posed = true
		_poses()
	if _done and _th != null:
		_th.wait_to_finish()
		_th = null
		if OS.get_cmdline_user_args().has("--pc-keep-log"):
			print("[pc-keep] 备好 %d 个、大字 %d 个、着色器 %d 个、材质 %d 种、描边网格 %d 个、怪 %d 种、题名 %d 个，第 %.1f 秒（%s）" % [_keep.size(), _ink_n, _shader_n, _mat_n, _line_n, _mob_n, _title_n, float(Time.get_ticks_msec()) * 0.001, _when])
		return
	if _th != null or _done:
		return
	var ui: Variant = _main.get("level_ui")
	var veil: Variant = (ui as Object).get("_fade") if is_instance_valid(ui) else null
	var dark := veil is ColorRect and (veil as ColorRect).is_visible_in_tree() and (veil as ColorRect).color.a > 0.01
	_calm = 0.0 if _hold or dark else _calm + dt
	# 头一次启动等载入页画出来再开始；新号开机直接进涩谷的，黑幕盖着就开始，别等揭开了在打斗里编
	if _calm >= SETTLE or (_hold and _dark) or _first_t > 0.1:
		_wait_dark = _main.get("level") != null
		# 字体归主线程管，这里只取编号；字表要读首领战的脚本，三百多毫秒，留给后台
		for f: Font in [VK.title(), VK.body(), UiStyle.bundled(UiStyle.BODY_FILE)]:
			var big := VK.msdf(f)
			_fonts.append([] if big == f else big.get_rids())      # 相等 = 距离场关着
		_made = _codes()
		_th = Thread.new()
		_th.start(_run, Thread.PRIORITY_LOW)


## 盖严了没有：选关那层黑幕全黑，或者传送门的转场页盖满
func _covered() -> bool:
	var ui: Variant = _main.get("level_ui")
	var veil: Variant = (ui as Object).get("_fade") if is_instance_valid(ui) else null
	if veil is ColorRect and (veil as ColorRect).is_visible_in_tree() and (veil as ColorRect).color.a >= 0.999:
		return true
	var hub: Variant = _main.get("hub")
	var warp: Variant = (hub as Object).get("warp") if is_instance_valid(hub) else null
	return is_instance_valid(warp) and warp is CanvasLayer and (warp as CanvasLayer).visible and float((warp as Object).get("_a")) >= 0.999


## 怪和掉在地上的东西头一次出现，要读模型、认动画、调材质、量包围盒，二三十毫秒，其中量的时候还得等显卡把顶点读回来。
## 换场盖着黑幕的时候先摆一遍再拿掉，一帧一种。只摆这张图的内容包里有的
func _mobs() -> void:
	var content := get_node_or_null(^"/root/Content")
	if content == null:
		return
	for key: String in Models.MODEL_PACK.keys() + DROPS + Items.MAT_MODELS + Items.HERB_MODELS + _wild.keys():
		var pack: String = key.get_slice("/", 0) if key.contains("/") else str(Models.MODEL_PACK.get(key, ""))
		if _tried.has(key):
			continue
		if pack != "" and not bool(content.call("is_ready", pack)) and not ResourceLoader.has_cached(str(_wild.get(key, ""))):
			continue
		_tried[key] = true
		if bool(Models._entry(key).get("ready", true)):      # 摆过了；没有这个模型也算
			continue
		var box := Node3D.new()
		box.visible = false
		add_child(box)
		Models.place(key, box)
		box.queue_free()
		_mob_n += 1
		return
	# 装备落地按部位和品质染色，五样各五档
	var drop: GDScript = load("res://scripts/raid_pickup.gd")
	for sl: String in drop.get_script_constant_map()["GEAR_DROP_M"]:
		if _tried.has(sl):
			continue
		_tried[sl] = true
		if (drop.get("_gear_mesh") as Dictionary).has(sl + "|0"):
			continue
		var box := Node3D.new()
		box.visible = false
		add_child(box)
		for q in 5:
			drop.call("dyed", sl, q, Models.place("gear_" + sl, box).get("meshes", []))
		box.queue_free()
		_mob_n += 1
		return
	# 对手里的方块人：每个境界一身，头一次出场要拼十几块网格，十来毫秒。拼好的存在 voxel_hero.gd 自己的表里
	for look: int in VoxelHero.LOOKS.size():
		if _tried.has(look):
			continue
		_tried[look] = true
		if _looks.has(look):
			continue
		_looks[look] = true
		VoxelHero.new({}, true, false, look).free()
		_mob_n += 1
		return
	_titles()


## 首领现身时屏幕正中的大字和下面那行小字（PF-185）：这张图上有哪几位，名字先拆好、小字先印好，一帧一个字
func _titles() -> void:
	var level: Variant = _main.get("level")
	var glue: Variant = (level as Object).get("_raid_glue") if is_instance_valid(level) else null
	var raid: Variant = (glue as Object).get("raid") if is_instance_valid(glue) else null
	var hud: Variant = (raid as Object).get("hud") if is_instance_valid(raid) else null
	var fx: Variant = (hud as Object).get("_boss_fx") if is_instance_valid(hud) else null
	if not is_instance_valid(fx) or _tried.has("titles"):
		return
	var names: Array[String] = []
	var sub := " ·推荐战力0123456789.万亿"
	for b: Dictionary in (raid as Object).get("_bosses"):
		if bool(b.get("field", false)):      # 野外精英只弹一条提示，没有大字
			continue
		for id: String in [str(b["id"]), str(b.get("key2", ""))]:
			var nm := str(ExMobs.def(id).get("name", "")) if id != "" else ""
			if nm != "" and not names.has(nm):
				names.append(nm)
		for ch: String in str(b["title"]):
			if not sub.contains(ch):
				sub += ch
	if not names.is_empty() and not bool((fx as Object).call("stock", names, sub)):
		_tried["titles"] = true
		_title_n = names.size()


## 城里黑幕下调（city_level.prewarm），at 在镜头跟前。雾影分身和觉醒描边拿主角自己的皮肤网格配另一套着色器，引擎要到真画那一帧
## 才去编，显卡驱动没存过的话一停两秒多（百人首领战里实测 2.5 秒）。这里各摆一份画几帧就撤
## 返回收拾的办法，画过几帧由 prewarm 自己调：别用定时器，黑幕揭得快的话人影会露出来
static func pose(hero: Node3D, at: Vector3) -> Callable:
	if not on() or hero == null or not hero.is_inside_tree():
		return Callable()
	var fx: GDScript = load("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")
	var made: Array[Node3D] = []
	var me := hero.get_node_or_null(^"/root/Main/PcKeep")
	if me != null:
		made.append(me.call("_samples", at))
	for keep: bool in [true, false]:      # 原样加一层雾描边、整个换成剪影
		var g := (fx.call("ghost_copy", hero, false, keep, keep) as Array)[0] as Node3D
		if g != null:
			g.global_position = at
			made.append(g)
	var skin := hero.get("skin") as Node      # 方块人外面套的那层皮肤，描边画在它身上
	if skin != null:
		skin.call("set_line", 1.0, Color.WHITE)
	return func() -> void:
		for g: Node3D in made:
			if is_instance_valid(g):
				g.queue_free()
		if is_instance_valid(skin):
			skin.call("set_line", 0.0, Color.WHITE)


## 特效的着色器编过了，头一次配上某种网格来画，显卡驱动还要再做一份管线。驱动没存过的（新电脑、刚换驱动）一次等 20～90 毫秒，
## 所以普查到的搭配在黑幕里各画一小片。一次启动做一遍就够，回主城再进来不用重画
func _samples(at: Vector3) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	if _drawn.is_empty():
		_stand = root
		_part = 0
		_put()
	return root


func _put() -> void:
	for i in range(_part, Mats.DRAWS.size(), PARTS):
		var row: Array = Mats.DRAWS[i]
		var fmt: String = row[1]
		if not _drawn.has(row[0]):
			_drawn[row[0]] = _paint(row[0])
		if not _shapes.has(fmt):
			_shapes[fmt] = _shape(fmt)
		if _drawn[row[0]] == null or _shapes[fmt] == null:
			continue
		var g := MeshInstance3D.new()
		g.mesh = _shapes[fmt]
		g.material_override = _drawn[row[0]]
		g.cast_shadow = int(row[3]) as GeometryInstance3D.ShadowCastingSetting
		g.position = Vector3(i % 16 - 8, i / 16 - 6, 0.0) * 0.1
		g.scale = Vector3(-0.03 if row[2] else 0.03, 0.03, 0.03)
		_stand.add_child(g)
	_part += 1
	if _part >= PARTS:
		_shapes.clear()


func _paint(what: Variant) -> Material:
	if what is Dictionary:
		var m := StandardMaterial3D.new()
		for k: String in what:
			m.set(k, what[k])
		return m
	if not ResourceLoader.exists(what):
		return null
	var out := ShaderMaterial.new()
	out.shader = load(what)
	return out


## 只求顶点格式一样：一个三角形，格式里有哪几样就填哪几样
static func _shape(fmt: String) -> Mesh:
	if not fmt.is_valid_hex_number():
		return ClassDB.instantiate(fmt) as Mesh
	var bits := fmt.hex_to_int()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	if bits & Mesh.ARRAY_FORMAT_NORMAL:
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	if bits & Mesh.ARRAY_FORMAT_TANGENT:
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	if bits & Mesh.ARRAY_FORMAT_COLOR:
		a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	if bits & Mesh.ARRAY_FORMAT_TEX_UV:
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	if bits & Mesh.ARRAY_FORMAT_TEX_UV2:
		a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	if bits & Mesh.ARRAY_FORMAT_BONES:
		a[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var c0 := (bits >> Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) & Mesh.ARRAY_FORMAT_CUSTOM_MASK
	if bits & (Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3) or (bits & Mesh.ARRAY_FORMAT_CUSTOM0 and c0 < Mesh.ARRAY_CUSTOM_R_FLOAT):
		return null      # 普查里还没有这样的
	if bits & Mesh.ARRAY_FORMAT_CUSTOM0:      # 雷神的电火花
		var c := PackedFloat32Array()
		c.resize(3 * (c0 - Mesh.ARRAY_CUSTOM_R_FLOAT + 1))
		a[Mesh.ARRAY_CUSTOM0] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, bits & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			| (c0 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
	return m


## 传承的姿势表按招式名现找，头一次要把名录在盘上查一遍。脚本这时都读好了，挨个问一声就记住了
static func _poses() -> void:
	var poses: GDScript = load("res://scripts/combat_poses.gd")
	poses.call("_inherit_pack", "-")
	for prefix: String in poses.get("_pose_ids"):
		poses.call("_inherit_pack", prefix)


## 脚本里拼代码造的几份：由原来的函数造、存在原来的地方，这里只是早一点去要，编译留给后台
static func _codes() -> Array:
	var word: GDScript = load("res://scripts/combat_word.gd")
	return [(load("res://scripts/vivid/slim_bar_3d.gd") as GDScript).call("shader"), word.call("_shader", false), word.call("_shader", true),
			(load("res://scripts/skill_calligraphy.gd") as GDScript).call("_glow")]


# ---------- 下面在后台线程里跑：不碰节点 ----------

## 着色器在哪条线程上要，引擎都让主线程跟着等，一个十几到五十几毫秒。大厅里编的话，进大厅头几秒要顿二三十下，
## 所以打起来要用的先记着，换场盖着黑幕时一口气编（涩谷自己的那些，建城的时候反正也要编）
func _compile() -> void:
	while _dark and not _stop and not _later.is_empty():
		_rid(_later.pop_back())
	# 引擎自带材质按开关组合各编一份，同样的组合再建就是现成的。这里每种留一个在手里，别让它编好又放掉
	while _dark and not _stop and _kind_i < Mats.MATS.size():
		var row: Array = Mats.MATS[_kind_i]
		_kind_i += 1
		var m := ClassDB.instantiate(row[0]) as Material
		var on_set: Dictionary = row[1]
		for k: String in on_set:
			m.set(k.trim_prefix("tex:"), ClassDB.instantiate(on_set[k]) if k.begins_with("tex:") else on_set[k])
		m.get_rid()
		_keep.append(m)
		_mat_n += 1
		OS.delay_msec(GAP_MS)


## 盖严了才做的都在这儿，没盖严进来就出去
func _behind() -> void:
	if _yield:
		return
	while _dark and _hold and not _stop and not _solid.is_empty():      # 头一次启动盖着大厅的时候不弄，免得多盖一秒
		var r := ResourceLoader.load(_solid.pop_back())
		if r != null:
			_keep.append(r)
			_warm_all([r])
	_compile()
	_outline()


func _rid(r: Resource) -> void:
	r.get_rid()
	if r is Shader:
		_shader_n += 1
		OS.delay_msec(GAP_MS)


## 距离场大字：一个没烘过的字现算要十几二十毫秒，成长页换一枚传承要算四五个，助战的人每来一个要算两三个
func _texts() -> Array:
	var title := Res.CH_TITLE
	var body := Res.CH_BODY
	var names := ResourceLoader.load("res://scripts/inherit/inherit_defs.gd") as GDScript
	var team := ResourceLoader.load("res://scripts/boss_aid/ba_squad.gd") as GDScript
	_keep.append_array([names, team])
	var defs := names.get_script_constant_map()
	for e: Dictionary in defs["ROSTER"]:
		title += str(e["name"]) + str(e.get("sub", ""))
	for e: Dictionary in defs["TIERS"]:
		title += str(e["name"])
	var squad := team.get_script_constant_map()
	for nm: String in squad["NAMES"]:
		title += nm
	for kind: String in squad["LINES"]:
		for one: String in squad["LINES"][kind]:
			body += one
	# 城里的对手头顶挂名牌，每来一个生面孔要算三五个字，那一帧就到五六十毫秒。掉在地上的法诀也写着名字
	var raid := ResourceLoader.load("res://scripts/raid_data.gd") as GDScript
	var arts := ResourceLoader.load("res://scripts/fajue/fj_arts.gd") as GDScript
	var fj := ResourceLoader.load("res://scripts/fajue/fj_defs.gd") as GDScript
	var rules := ResourceLoader.load("res://scripts/fajue/fj_rules.gd") as GDScript
	_keep.append_array([raid, arts, fj, rules])
	title += "【队友】 Lv.0123456789" + "".join(PackedStringArray(raid.get_script_constant_map()["AI_NAMES"]))
	body += "心法 · 残谱"
	for tab: Dictionary in [arts.get_script_constant_map()["ARTS"], fj.get_script_constant_map()["SPELLS"], fj.get_script_constant_map()["MODS"],
			rules.get_script_constant_map()["XINFA"]]:
		for e: Dictionary in tab.values():
			body += str(e["name"])
	var land := (ResourceLoader.load("res://scripts/city_raid/city_wild.gd") as GDScript).get_script_constant_map()
	var spots := PLACES
	for e: Dictionary in land["ZONES"]:
		spots += str(e["name"])
	for e: Array in land["PLACES"]:
		spots += str(e[0])
	var out: Array = []
	for k in 3:
		var seen := {}
		for ch: String in [title, body, spots][k]:
			if not (_fonts[k] as Array).is_empty() and not seen.has(ch):
				seen[ch] = true
				out.append([_fonts[k], ch])
	return out


## 排一遍版，文字服务就把字形做好了。它按字体加锁，每做一个歇一下，主线程这时要写字也插得进来
func _ink() -> void:
	var ts := TextServerManager.get_primary_interface()
	for one: Array in _text:
		if _stop:
			return
		var t0 := Time.get_ticks_usec()
		var line := ts.create_shaped_text()
		ts.shaped_text_add_string(line, one[1], one[0], VK.MSDF_SIZE)
		ts.shaped_text_get_glyphs(line)
		ts.free_rid(line)
		if Time.get_ticks_usec() - t0 > 1000:      # 早就有的字不用歇
			_ink_n += 1
			OS.delay_msec(GAP_MS)


## 觉醒描边用的磨平网格：一个皮肤二十几毫秒，来帮忙的人头一次觉醒就停一下。要向显卡要回顶点，只能趁换场盖着黑幕时做
func _outline() -> void:
	while _dark and not _stop and not _skins.is_empty():
		var ps := ResourceLoader.load(_skins.pop_back()) as PackedScene
		if ps == null:
			continue
		_keep.append(ps)      # 攥着：表是按网格编号记的，场景放掉再读就是另一份网格了
		var root := ps.instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null and not _stop:
				var src := mi.mesh
				_line_n += 1
				(func(am: Mesh) -> void: HeroSkin.smooth_put(src, am)).call_deferred(HeroSkin.smooth_make(src))
		root.free()


func _run() -> void:
	for def: Dictionary in HeroSkin.SKINS.values():
		var p := str(def.get("scene", ""))
		if p != "" and not _skins.has(p) and ResourceLoader.exists(p):
			_skins.append(p)
	# 一开始就排上：排在后面的话，一进大厅就进图的人赶不上这趟黑幕
	var wild := _wild_list()
	(func() -> void: _wild = wild).call_deferred()      # 主线程每帧在翻这张表，由它自己换上
	for p: String in wild.values():
		_seen_path[p] = true
		_solid.append(p)
	# 进大厅头几秒最可能做的是点开一个界面：各页自己的脚本和图先读，慢了的话第一次开车库要停三百多毫秒
	var pages: Array[String] = _page_list()
	if _first:
		# 盖着的时候只弄要编的，图片揭开以后再读
		var heavy := pages.filter(func(p: String) -> bool: return p.get_extension() in ["gd", "gdshader", "glb"])
		for i in heavy.size():
			_load([heavy[i]] as Array[String], 0)
			if _hold:
				break
			_first_k = float(i + 1) / float(heavy.size())
	_load(pages, 0)
	_mark("各页")
	_give_way()
	_text = _texts()
	_ink()
	_mark("大字")
	# 十连、炼化、车库里翻到才现读的小图和音效，一共十来兆。以前排在打斗那一长串后面，盘慢又点得早就停一百多毫秒到一两秒
	var small: Array[String] = _files("res://assets/audio/sfx/", "ui_")
	for d: String in UI_DIRS:
		small.append_array(_files(d))
	_load(small, 0)
	_mark("界面小件")
	_slash_data()
	_maps()
	_mark("地图")
	_wait_dark = true
	_warm_all(_made)
	for f: String in Mats.SHADERS:
		_give_way()
		if not _stop and ResourceLoader.exists(f):
			var sh := ResourceLoader.load(f)
			_keep.append(sh)
			_warm_all([sh])
	var todo: Array[String] = _fight_list()
	var fight_n := todo.size()
	todo.append_array(pages)      # 头一趟赶上换场跳过去的
	todo.append_array(small)
	_load(todo, fight_n)
	_maps()
	_read = true
	_mark("读完")
	while not _stop and not (_solid.is_empty() and _later.is_empty() and _skins.is_empty() and _kind_i >= Mats.MATS.size()):
		_behind()
		OS.delay_msec(30)
	_mark("编完")
	_done = true


## 剑的斩击数据是一份文字文件，头一次放剑招才现读现拆，盘慢的时候那一帧停一百八十毫秒。先拆好，回主线程交给它
func _slash_data() -> void:
	var slash := ResourceLoader.load("res://scripts/narmaya_slash.gd") as GDScript
	_keep.append(slash)
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(slash.get_script_constant_map()["DATA_PATH"])))
	if d is Dictionary:
		(func() -> void:
			if (slash.get("_defs") as Dictionary).is_empty():
				slash.set("_defs", d)).call_deferred()


## 城建好以后，远处的楼群和装饰件还在一小块一小块地现读，机械盘一忙，一块要等一百多毫秒，整帧就停在那。
## 在大厅里把数据文件整份读一遍，系统会留在内存里，后面现读就不用等盘。读出来的不留，不占游戏的内存
func _maps() -> void:
	for pack: String in MAPS:
		var dir := "res://content/%s/data/" % pack
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f: String in MAPS_NOW + Array(DirAccess.get_files_at(dir)):
			if _stop or _seen_path.has(dir + f) or not FileAccess.file_exists(dir + f):
				continue
			if _hold and not f in MAPS_NOW:
				return
			_seen_path[dir + f] = true
			_give_way()
			var src := FileAccess.open(dir + f, FileAccess.READ)
			while src != null and not _stop and src.get_position() < src.get_length():
				src.get_buffer(1 << 20)
				OS.delay_msec(1)


## 主线程在读关卡脚本，先让它读完
func _give_way() -> void:
	while _yield and not _stop:
		OS.delay_msec(20)


## 挨个读。前 fight_n 个是打起来要用的，换场也接着读；后面的是界面的，换场时停下来，别和建城抢盘。
## fight_n 是 0 时碰上换场就整个让开，回头再读
func _load(todo: Array[String], fight_n: int) -> void:
	for i in todo.size():
		if _hold and fight_n == 0:
			return
		_give_way()
		_behind()
		while _hold and i >= fight_n and not _stop:
			_behind()
			OS.delay_msec(30)
		if _stop:
			return
		var p := todo[i]
		if _seen_path.has(p):
			continue
		_seen_path[p] = true
		if i < fight_n and not _dark and (p.get_extension() in ["glb", "gltf"] or p.begins_with(PALM)):
			_solid.append(p)
			continue
		if ResourceLoader.exists(p):
			var r: Resource = ResourceLoader.load(p)
			if r != null:
				_keep.append(r)
				_warm_all([r])
			OS.delay_msec(GAP_MS)


func _mark(what: String) -> void:
	_when += " %s %.1f" % [what, float(Time.get_ticks_msec()) * 0.001]


## 脚本里 preload 的着色器，引擎拖到第一次挂上材质才编译，主线程干等（佛掌一现身要四个）。先要一次编号就编好了。
## 顺着脚本的常量往下找，用到的脚本、数组、字典里的都算
func _warm_all(first: Array) -> void:
	var todo: Array = first.duplicate()
	while not todo.is_empty() and not _stop:
		var v: Variant = todo.pop_back()
		if v is Array:
			todo.append_array(v as Array)
			continue
		if v is Dictionary:
			todo.append_array((v as Dictionary).values())
			continue
		var sh := v is Shader
		if not (sh or v is GDScript or v is Material) or not is_instance_valid(v):
			continue
		var id := (v as Resource).get_instance_id()
		if _seen_res.has(id):
			continue
		_seen_res[id] = true
		if v is GDScript:
			todo.append((v as GDScript).get_base_script())
			todo.append_array((v as GDScript).get_script_constant_map().values())
			continue
		if _wait_dark and not _dark:
			_later.append(v)
		else:
			_rid(v as Resource)


## 走查日志里摘出来的那份，加上全部传承的脚本和材质、短音效、人物皮肤、装备掉落的模型
func _fight_list() -> Array[String]:
	var out: Array[String] = Res.FIGHT.duplicate()
	var fx: Dictionary = (load("res://scripts/hero_fx.gd") as GDScript).get_script_constant_map()
	for k: Array in fx["KITS"]:
		out.append(str(k[2]))
	for d: String in ResourceLoader.list_directory("res://scripts/inherit/"):
		if d.ends_with("/"):
			out.append_array(_files("res://scripts/inherit/" + d))
			out.append_array(_files("res://assets/inherit/" + d))
	for d: String in FIGHT_DIRS:
		out.append_array(_files(d))
	out.append_array(_files("res://assets/creatures/", "gear_"))
	out.append_array(MORE)
	return out


## 涩谷城外各片刷哪几种怪，照 city_wild.gd 的表来。其中几种是旧金山的，模型包不归涩谷要，头一只出场才现读，飞着飞着停六十到一百多毫秒
static func _wild_list() -> Dictionary:
	var land := (ResourceLoader.load("res://scripts/city_raid/city_wild.gd") as GDScript).get_script_constant_map()
	var mobs := (ResourceLoader.load("res://scripts/ex/ex_mobs.gd") as GDScript).get_script_constant_map()["MOBS"] as Dictionary
	var ids: Array = []
	for z: Dictionary in land["ZONES"]:
		ids.append(z["fly"])
		for row: Array in z["pool"] + z["elite"]:
			ids.append(row[0])
	for row: Array in land["LAIRS"]:
		ids.append(row[0])
	var out := {}
	for id: String in ids:
		var def: Dictionary = mobs.get(id, {})
		for k: String in ["model", "elite_model"]:
			var key := str(def.get(k, ""))
			if key == "" or key == "-" or key.contains("/"):
				continue
			out[key] = "res://content/%s/models/%s.glb" % [Models.MODEL_PACK[key], key] if Models.MODEL_PACK.has(key) else Models.DIR + key + ".glb"
	return out


func _page_list() -> Array[String]:
	var out: Array[String] = []
	out.append_array(UI_FILES)
	# 十连一张卡一张图、一份名录，翻到才现读。盘慢时一进大厅就去抽，整段都一顿一顿的，所以排最前面
	for d: String in ["res://assets/inherit/icons/", "res://assets/inherit/relief/", "res://assets/inherit/icons_hd/", "res://assets/audio/inherit/"]:
		out.append_array(_files(d))
	for d: String in ResourceLoader.list_directory("res://scripts/inherit/"):
		if d.ends_with("/"):
			out.append_array(_files("res://scripts/inherit/" + d, "def_"))
	for key: String in Gate.LIST:
		for p: String in Gate.LIST[key]:
			out.append(p)
	# 商店和背包一屏二十几张装备图，也在大厅里最先点开
	return out + _files("res://assets/ui/gear/") + _files("res://assets/ui/shop/")


static func _files(dir: String, head := "") -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f: String in ResourceLoader.list_directory(dir):
		# walk_ 开头的是走查用的，正式玩不到
		if f.begins_with(head) and f.get_extension().to_lower() in EXT and not f.begins_with("walk_"):
			out.append(dir + f)
	return out


func _exit_tree() -> void:
	_stop = true
	if _th != null:
		while _th.is_alive():      # 它可能正等主线程替它向显卡要数据，光等着会互相卡死
			RenderingServer.force_sync()
			OS.delay_msec(1)
		_th.wait_to_finish()
		_th = null
