extends Node
## 关卡载入页的背景截图（2026-12-17，scripts/vivid/load_screen.gd 用）：进涩谷，藏掉所有界面和主角，换一台自己的相机摆「宣传图」机位拍。
## 第二版（同日负责人：「封面图截的不好看，没有很好的宣传整个游戏关卡漂亮的地方」）：机位从路口几条街扩到全图的景点——
##   路口俯瞰 / 天际线 / 神宫参道 / 樱丘街区 / 竹下 / 道玄坂 / 海边回望城市 / 摩天轮 / 灯塔岛 / 风车岭 / 峠顶望城；
##   每个机位按几套氛围预设各拍一张（city_mood.apply，一次进图拍完），挑最好看的。
## 跑法（隐藏窗口，1600×900；--city-no-raid 不刷怪）：
##   python -I _tasks/trailer/run_hidden.py . _shots/lsbg --resolution 1600x900 res://_tasks/load_screen/bg_shots.tscn -- --city-no-raid --cel [--moods=gold,dusk] [--only=cross,wheel] [--tag=b]
## 定稿：`--pick=机位:氛围:右转度数,...`（只拍这几张；右转 = 相机往右偏，主体往画面左边挪——载入页右边三分之一压着暗栏，主体要落在左边）
## 出 _shots/lsbg/<tag>_<机位>_<氛围>.png（原图）和 _shots/preview/lsbg_<tag>_<机位>_<氛围>.jpg。

## [名字, 相机 (x, 离地高, z), 看向 (x, 离地高, z)]；相机 / 目标的高度各按自己脚下的地面算。
## 名字以 @wheel / @turbine 开头的按海岸数据里的标记（coast.head.marks）现算：相机和目标都是相对标记的偏移
const VIEWS := [
	["cross_hi", Vector3(78, 46, 88), Vector3(-24, 14, -30)],
	["cross", Vector3(30, 2.2, 34), Vector3(-30, 22, -36)],
	["cross_up", Vector3(-6, 1.6, 10), Vector3(-40, 60, -70)],
	["skyline", Vector3(-160, 110, 760), Vector3(0, 70, 0)],
	["air", Vector3(260, 170, 420), Vector3(-400, 0, -100)],
	["shrine", Vector3(-668, 50, -586), Vector3(-726, 0, -740)],
	["shrine_lo", Vector3(-676, 1.8, -650), Vector3(-690, 9, -760)],
	["machi_n", Vector3(0, 1.8, 300), Vector3(0, 8, 560)],
	["machi_w", Vector3(70, 1.8, 430), Vector3(-100, 8, 430)],
	["take", Vector3(720, 1.8, -486), Vector3(720, 10, -600)],
	["dogen", Vector3(-676, 1.8, 600), Vector3(-790, 8, 600)],
	["beach_back", Vector3(60, 2.0, 1165), Vector3(40, 30, 700)],
	["sea", Vector3(140, 1.8, 1119), Vector3(-60, 3, 1124)],
	["isle", Vector3(-330, 28, 1230), Vector3(-530, 18, 1575)],
	["peak", Vector3(-1180, 22, -1320), Vector3(0, 40, 0)],
	["@wheel_a", Vector3(80, -10, 80), Vector3(0, 0, 0)],
	["@wheel_b", Vector3(-80, -10, -80), Vector3(0, 0, 0)],
	["@turbine_a", Vector3(40, 6, 110), Vector3(0, 30, 0)],
]
const MOODS := ["dawn", "sea", "gold", "dusk", "blue", "night"]

var m: Node
var tag := "b"


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	m = get_parent()
	tag = _arg("--tag", tag)
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


## 海岸标记里第一个这种（摩天轮 / 风车）的位置；没有返回 null
func _mark(lv: Node, kind: String) -> Variant:
	var co: Object = lv.get("coast")
	if co == null:
		return null
	var head: Dictionary = co.get("head")
	for mk: Array in head.get("marks", []):
		if str(mk[0]) == kind:
			return Vector3(float(mk[1]), float(mk[2]), float(mk[3]))
	return null


func _run() -> void:
	var t := 0.0
	while (m.get("level") == null or bool(m.get("_switching"))) and t < 240.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if m.get("level") == null:
		push_error("[lsbg] 没进去涩谷")
		get_tree().quit(1)
		return
	await _secs(3.0)
	var lv: Node = m.get("level")
	var mood: Node = lv.get("_mood")
	var player: Node3D = m.get("player")
	var rig: Node = m.get("cam")
	rig.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var co: Object = lv.get("coast")
	if co != null:
		var kinds := {}
		for mk: Array in (co.get("head") as Dictionary).get("marks", []):
			kinds[str(mk[0])] = int(kinds.get(str(mk[0]), 0)) + 1
		print("[lsbg] 海岸标记：", kinds)
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 6000.0
	add_child(cam)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/lsbg"))
	var only := _arg("--only")
	var moods: Array = Array(_arg("--moods", ",".join(MOODS)).split(","))
	var picks := {}      # 机位 → [[氛围, 右转度数], ...]
	for pk: String in _arg("--pick").split(",", false):
		var ps := pk.split(":")
		if not picks.has(ps[0]):
			picks[ps[0]] = []
		(picks[ps[0]] as Array).append([ps[1], float(ps[2]) if ps.size() > 2 else 0.0])
	for v: Array in VIEWS:
		var nm: String = v[0]
		if only != "" and not Array(only.split(",")).any(func(o: String) -> bool: return nm.trim_prefix("@").begins_with(o)):
			continue
		if not picks.is_empty() and not picks.has(nm.trim_prefix("@")):
			continue
		var cp: Vector3 = v[1]
		var tp: Vector3 = v[2]
		var c3: Vector3
		var t3: Vector3
		if nm.begins_with("@"):
			var mk: Variant = _mark(lv, nm.trim_prefix("@").get_slice("_", 0))
			if mk == null:
				print("[lsbg] 没有标记，跳过 ", nm)
				continue
			var mp: Vector3 = mk
			c3 = mp + cp
			c3.y = maxf(c3.y, float(lv.call("floor_at", c3.x, c3.z)) + 2.0)
			t3 = mp + tp + Vector3(0, 22.0 if nm.begins_with("@wheel") else 0.0, 0)
		else:
			c3 = Vector3(cp.x, float(lv.call("floor_at", cp.x, cp.z)) + cp.y, cp.z)
			t3 = Vector3(tp.x, float(lv.call("floor_at", tp.x, tp.z)) + tp.y, tp.z)
		# 主角藏起来、摆在相机脚下（街景按主角位置流式显示）
		player.call("force_ground")
		player.global_position = Vector3(c3.x, float(lv.call("floor_at", c3.x, c3.z)) + 0.05, c3.z)
		player.set("velocity", Vector3.ZERO)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.visible = false
		lv.set("_last", Vector3(INF, 0, 0))
		lv.set("_last_phys", Vector2(INF, 0))
		cam.global_position = c3
		cam.look_at(t3)
		cam.current = true
		_hide_ui(get_tree().root)
		await _secs(3.5)      # 换了地方：街景 / 远景流式显示
		var runs: Array = picks.get(nm.trim_prefix("@"), []) if not picks.is_empty() else moods.map(func(x: String) -> Array: return [x, 0.0])
		for run: Array in runs:
			var md: String = run[0]
			cam.look_at(t3)
			cam.rotate_y(-deg_to_rad(float(run[1])))
			if mood != null:
				mood.call("apply", md)
			_hide_ui(get_tree().root)
			await _secs(1.0)
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var base := "%s_%s_%s" % [tag, nm.trim_prefix("@"), md]
			img.save_png("res://_shots/lsbg/%s.png" % base)
			var pv := img.duplicate() as Image
			pv.resize(800, 450, Image.INTERPOLATE_BILINEAR)
			pv.save_jpg("res://_shots/preview/lsbg_%s.jpg" % base, 0.85)
			print("[lsbg] ", base)
	get_tree().quit()


func _hide_ui(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
		elif c is Label3D:
			(c as Node3D).visible = false
		_hide_ui(c)
