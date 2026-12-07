extends RefCounted
## 雷神宙斯走查分片 lz48_pose（2026-12-07）：姿势包 poses_leishen_zeus.gd 的解析检查 + 穿模量具 + 逐序列连拍总览。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_pose -- --tsb-show=yujian --tsb-only=lz48_pose --touch
##       [--lz-pose=m1a,m1c]   只拍 / 只量名字里含这些字的序列（缺省全部）
##       [--lz-pose-rear]      再加一行身后高机位（= 游戏里玩家自己看到的角度）
##       [--lz-pose-view=rear] 只拍指定机位（front 前侧 45° / side 正侧 / rear 身后高机位，逗号分隔；缺省 front,side）
##       [--lz-pose-tag=r2]    存成 lz48_pose_r2_<序列>.jpg（留每一轮的图做对照；缺省不带标签 = 定稿）
##   无界面（不占显卡，约 30 秒）：Godot --headless --path . -- --tsb-show=yujian --tsb-only=lz48_pose --touch   → 只跑一、二两步
##   独立摆台（kit / walk_leishen_zeus 别人正在改、编不过的时候用；不进游戏、不吃传承，10 秒出数）：文件末尾的 solo()。
##       入口是三行的 SceneTree 脚本（放哪都行）：extends SceneTree / func _initialize() -> void: /
##           (load("res://scripts/inherit/leishen_zeus/wk/lz48_pose.gd") as GDScript).call("solo", self)
##       无界面：Godot --headless --path . --script <入口.gd> -- [--lz-pose…]
##       有画面：python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py <前缀> --raw -- --script <入口.gd> -- [--lz-pose…]
##       骨架尺寸和游戏里量出来一样（头关节 (0.01, 1.01, -0.05) / 臂 0.47 / 腿 0.55），整身翻转照 air_melee.spin_euler 的 bp / by / br。
## 一、解析检查：要交的序列都在 · 每个 SEQ 引用的姿势名都查得到 · 时刻不倒退 · DEF 里没有拼错的字段。
## 二、穿模量具（无界面也跑）：每个序列按 1/60 秒一帧摆一遍，量 —— 两只手离头心多远（主角「阿拉灯」头很大：半径约 0.45 米，
##     肩在头的正下方、手臂只有 0.47 米，手臂往头顶举 = 整条埋进头里）· 矛在手的时段里矛身离头心 / 离躯干轴多远 · 脚离头心多远。
##     低于门槛的打一行 WARN（序列、最小值、发生的时刻、占了几帧）。门槛是按连拍图校过的近似值，WARN 不算走查失败，改姿势时拿它当尺子。
## 三、连拍：主角悬在空中，战斗时钟冻住（Combat.hold），把骨架直接摆到「序列的第 t 秒」那一帧 —— 不是实时播了去抓，所以每格的时刻是准的。
##     每个序列一张总览 _shots/preview/lz48_pose_<序列>.jpg：上半 = 前侧 45°，下半 = 正侧面（人朝右），每格左上角是时刻（秒）。
##     抽帧时刻 = SHOT 里手写的（设计稿上的关键时刻 + 过渡中点）；没写的自动取。
##     手里那根青色细杆是示意：矛在手的时间段里沿 bl（手 → 矛尖）画一根 2.4 米的杆（握在离尾 1/3 处），真矛由 lz_spear.gd 管。
## 故意不写 class_name。

const Poses := preload("res://scripts/combat_poses.gd")
const Pack := preload("res://scripts/inherit/leishen_zeus/poses_leishen_zeus.gd")
const CombatT := preload("res://scripts/combat.gd")

## 要交的序列（DESIGN 第十二节 + z_end 的三种终点）；后三个是骨架 kit 还在用的
const NEED := ["lz48_eat", "lz48_awk", "lz48_m1a", "lz48_fetch", "lz48_m1b", "lz48_m1c", "lz48_m1d", "lz48_m1e",
	"lz48_chg", "lz48_chg_fire", "lz48_e", "lz48_z", "lz48_z_end", "lz48_z_end_a", "lz48_z_end_b", "lz48_z_end_c",
	"lz48_q", "lz48_q_ctr", "lz48_r", "lz48_fin_rise", "lz48_fin_hold", "lz48_fin_throw", "lz48_blink",
	"lz48_push", "lz48_slam", "lz48_burst"]
const DEF_KEYS := ["ar", "bl", "al", "alt"]
## 每个序列怎么拍：from = 游戏里它前面那一帧是什么姿势（缺省空战待机 f_idle）· spear = [起, 止] 矛在手的时间段 · t = 手写的抽帧时刻
const SHOT := {
	"lz48_eat": {"spear": [0.8, 1.4], "t": [0.1, 0.5, 0.71, 0.8, 0.93, 1.0, 1.17, 1.26, 1.52, 2.1]},
	"lz48_awk": {"t": [0.1, 0.24, 0.27, 0.3, 0.8]},
	"lz48_m1a": {"t": [0.06, 0.16, 0.18, 0.2, 0.245, 0.28, 0.29, 0.3, 0.37, 0.52]},
	"lz48_fetch": {"spear": [0.24, 9.0], "t": [0.05, 0.11, 0.165, 0.22, 0.24, 0.26, 0.29, 0.31, 0.33, 0.42]},
	"lz48_m1b": {"t": [0.06, 0.14, 0.28, 0.295, 0.31, 0.43, 0.445, 0.46, 0.53, 0.6]},
	"lz48_m1c": {"from": "lz48_m1b_s2", "spear": [0.0, 9.0],
		"t": [0.03, 0.06, 0.12, 0.15, 0.185, 0.22, 0.26, 0.335, 0.36, 0.38, 0.42, 0.49, 0.54, 0.58, 0.72]},
	"lz48_m1d": {"from": "lz48_m1c_3e2", "spear": [0.0, 9.0], "t": [0.05, 0.1, 0.12, 0.16, 0.19, 0.215, 0.245, 0.275, 0.31, 0.34]},
	"lz48_m1e": {"from": "lz48_m1d_land2", "t": [0.035, 0.07, 0.15, 0.22, 0.25, 0.26, 0.3, 0.34, 0.43, 0.52]},
	"lz48_chg": {"from": "lz48_m1a_w2", "t": [0.14, 0.4, 0.65, 0.9, 1.5]},
	"lz48_chg_fire": {"from": "lz48_chg_3", "t": [0.02, 0.04, 0.1, 0.2, 0.42]},
	"lz48_e": {"t": [0.1, 0.24, 0.27, 0.3, 0.38]},
	"lz48_z": {"spear": [0.0, 9.0], "t": [0.07, 0.19, 0.24, 0.26, 0.5]},
	"lz48_z_end_a": {"from": "lz48_z_d", "spear": [0.0, 9.0], "t": [0.04, 0.065, 0.09, 0.3, 0.5]},
	"lz48_z_end_b": {"from": "lz48_z_d", "spear": [0.05, 9.0], "t": [0.05, 0.08, 0.11, 0.3, 0.5]},
	"lz48_z_end_c": {"from": "lz48_z_d", "spear": [0.05, 9.0], "t": [0.05, 0.085, 0.12, 0.16, 0.2]},
	"lz48_q": {"spear": [0.0, 9.0], "t": [0.06, 0.275, 0.3, 0.38, 0.48]},
	"lz48_q_ctr": {"from": "lz48_q_g2", "spear": [0.0, 9.0], "t": [0.02, 0.08, 0.11, 0.15, 0.5]},
	"lz48_r": {"t": [0.08, 0.14, 0.2, 0.34, 0.56, 0.62, 0.64, 0.72, 0.9, 1.1]},
	"lz48_fin_rise": {"t": [0.12, 0.25, 0.3, 0.5, 0.7, 0.8, 0.83, 0.86, 0.9]},
	"lz48_fin_hold": {"from": "lz48_fr_top", "t": [0.12, 0.25, 1.0, 1.75]},
	"lz48_fin_throw": {"from": "lz48_fh_a", "t": [0.05, 0.1, 0.12, 0.25, 0.7]},
	"lz48_blink": {"t": [0.02, 0.08, 0.14, 0.2]},
}
const SKIP := ["lz48_z_end", "lz48_push", "lz48_slam", "lz48_burst"]      # 别名 / 骨架占位：只查不拍不量
const CELL := 300
const COLS := 5
const DIST := 5.0      # 机位离人多远（34° 视角：一格大约 3.06 米见方）
## 穿模量具的尺子（米）。头心 = 头关节往上 HEAD_UP；头（连头发）当成半径 HEAD_R 的球；躯干 = 腰关节到头关节的一根轴
const HEAD_UP := 0.38
const HEAD_R := 0.45
const HAND_MIN := 0.45      # 手心离头心：小于它 = 手在头的轮廓里（看不见 / 穿进头发）
const SPEAR_HEAD_MIN := 0.47
const SPEAR_BODY_MIN := 0.14
const FOOT_MIN := 0.43
const STICK_TAIL := 0.8      # 示意矛：手心往后（矛尾）多长 / 往前（矛尖）多长
const STICK_TIP := 1.6

var _w: RefCounted
var _s: Node
var _player: Node3D
var _rig: RefCounted
var _cam: Camera3D
var _label: Label
var _stick: MeshInstance3D
var _back: MeshInstance3D
var _at := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _hidden: Array = []
var _prev_cam: Camera3D


func run(w: RefCounted) -> void:
	_w = w
	_s = w.get("s")
	_player = w.get("player")
	if not _check():
		return
	var opt := _args()
	await _stage_begin()
	await _audit(opt)
	if DisplayServer.get_name() != "headless":
		await _shoot(opt)
	_stage_end()


# ---------- 一、解析检查 ----------

func _check() -> bool:
	var bad: Array = []
	var seqs: Dictionary = Pack.SEQ
	var defs: Dictionary = Pack.DEF
	for n: String in NEED:
		if not seqs.has(n):
			bad.append("缺序列 " + n)
	var used := {}
	for n: String in defs:
		if not n.begins_with("lz48_"):
			bad.append("姿势名不带前缀 " + n)
		for k: String in (defs[n] as Dictionary):
			if not DEF_KEYS.has(k) and not Poses.FLOATS.has(k):
				bad.append("%s 里不认识的字段 %s" % [n, k])
	var lines: Array = []
	for n: String in seqs:
		if not n.begins_with("lz48_"):
			bad.append("序列名不带前缀 " + n)
		var last := 0.0
		for k: Array in seqs[n]:
			if k.size() != 3:
				bad.append("%s 的关键帧不是 [时刻, 姿势, 缓动]" % n)
				continue
			used[str(k[1])] = true
			if not defs.has(str(k[1])) and not Poses.has_def(str(k[1])):
				bad.append("%s 引用了不存在的姿势 %s" % [n, str(k[1])])
			if float(k[0]) < last - 1e-5:
				bad.append("%s 的时刻倒退了（%.3f 在 %.3f 之后）" % [n, float(k[0]), last])
			if int(k[2]) < 0 or int(k[2]) > 3:
				bad.append("%s 的缓动不在 0~3" % n)
			last = float(k[0])
		lines.append("%s %.2f" % [n.trim_prefix("lz48_"), last])
	for n: String in SHOT:
		var conf: Dictionary = SHOT[n]
		var fr := str(conf.get("from", ""))
		if not seqs.has(n):
			bad.append("走查表里的序列不存在 " + n)
		if fr != "" and not defs.has(fr) and not Poses.has_def(fr):
			bad.append("走查的起始姿势不存在 %s（%s）" % [fr, n])
		else:
			used[fr] = true
	var idle: Array = []
	for n: String in defs:
		if not used.has(n):
			idle.append(n.trim_prefix("lz48_"))
	for b: String in bad:
		_w.call("_say", "lz48_pose 解析 FAIL：" + b)
	_w.call("_say", "lz48_pose 解析 %s：%d 个姿势 / %d 个序列，问题 %d 处" % [str(_w.call("_pf", bad.is_empty())), defs.size(), seqs.size(), bad.size()])
	_w.call("_say", "lz48_pose 各序列总时长（秒）：" + " · ".join(lines))
	if not idle.is_empty():
		_w.call("_say", "lz48_pose 没被任何序列用到的姿势（留着无妨）：" + " ".join(idle))
	return bad.is_empty()


func _args() -> Dictionary:
	var out := {"only": [], "rear": false, "tag": "", "view": ["front", "side"]}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--lz-pose="):
			out["only"] = Array(a.get_slice("=", 1).split(","))
		elif a == "--lz-pose-rear":
			out["rear"] = true
		elif a.begins_with("--lz-pose-tag="):
			out["tag"] = a.get_slice("=", 1)
		elif a.begins_with("--lz-pose-view="):
			out["view"] = Array(a.get_slice("=", 1).split(","))
	if bool(out["rear"]) and not (out["view"] as Array).has("rear"):
		(out["view"] as Array).append("rear")
	return out


func _want(n: String, opt: Dictionary) -> bool:
	if SKIP.has(n):
		return false
	var only: Array = opt["only"]
	return only.is_empty() or only.any(func(k: Variant) -> bool: return n.contains(str(k)))


# ---------- 摆台 ----------

func _stage_begin() -> void:
	var tree := _s.get_tree()
	_s.call("_reset")
	_s.call("_park", 9.0)
	await _s.call("wait", 0.5)
	var air: Node = _player.get("air")
	_rig = air.get("rig")
	air.set("target", null)
	_fwd = -(_player.call("facing_basis") as Basis).z
	_right = _fwd.cross(Vector3.UP).normalized()
	_at = _player.global_position + Vector3(0.0, 3.0, 0.0)
	# 界面全藏掉（触屏按钮会压在格子里），拍完恢复
	_hidden = []
	for n: Node in tree.root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			_hidden.append(n)
	_prev_cam = _s.get_viewport().get_camera_3d()
	_build_stage()
	CombatT.hold = true


func _stage_end() -> void:
	CombatT.hold = false
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	for n: Node in [_cam, _label.get_parent(), _stick, _back]:
		if is_instance_valid(n):
			n.queue_free()
	for n: Variant in _hidden:
		if is_instance_valid(n):
			(n as CanvasLayer).visible = true
	_rig.call("play", "f_idle")


func _build_stage() -> void:
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.near = 0.1
	_cam.far = 200.0
	_s.add_child(_cam)
	_cam.make_current()
	var layer := CanvasLayer.new()
	layer.layer = 120
	_s.add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 40)
	_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3))
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_label.add_theme_constant_override("outline_size", 10)
	layer.add_child(_label)
	# 背景板：一块素色的大板子立在人后面（看剪影），跟着机位转
	_back = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(20.0, 20.0)
	_back.mesh = q
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.2, 0.24, 0.3)
	_back.material_override = bm
	_s.add_child(_back)
	# 示意的矛：挂在手心挂点上，沿 +Y（= bl）
	_stick = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.05, STICK_TAIL + STICK_TIP, 0.05)
	_stick.mesh = b
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.35, 0.95, 1.0)
	_stick.material_override = sm
	_stick.position = Vector3(0.0, (STICK_TIP - STICK_TAIL) * 0.5, 0.0)
	(_rig.get("holder") as Node3D).add_child(_stick)
	_stick.visible = false


func _spear_on(name: String, t: float) -> bool:
	var sp: Array = (SHOT.get(name, {}) as Dictionary).get("spear", [])
	return sp.size() == 2 and t >= float(sp[0]) - 1e-4 and t <= float(sp[1])


func _pose_at(name: String, t: float) -> void:
	var conf: Dictionary = SHOT.get(name, {})
	_rig.call("snap", Poses.get_pose(str(conf.get("from", "f_idle"))))
	_rig.call("play", name)
	_rig.call("update", t)
	_rig.set("w_up", 1.0)
	_rig.set("w_leg", 1.0)
	_rig.set("w_up_target", 1.0)
	_rig.set("w_leg_target", 1.0)
	var air: Node = _player.get("air")
	air.set("_engage", 5.0)
	air.set("target", null)
	_player.global_position = _at
	_player.set("velocity", Vector3.ZERO)
	_stick.visible = _spear_on(name, t)


# ---------- 二、穿模量具 ----------

func _audit(opt: Dictionary) -> void:
	var tree := _s.get_tree()
	var hero: Node3D = _rig.get("hero")
	var head: Node3D = hero.get("head")
	var upper: Node3D = hero.get("upper")
	var holder: Node3D = _rig.get("holder")
	_pose_at("lz48_blink", 9.0)
	await tree.process_frame
	await tree.process_frame
	var inv := hero.global_transform.affine_inverse()
	_w.call("_say", "lz48_pose 量具：头关节（角色系）%s · 腰关节 %s · 手臂长 %.2f · 腿长 %.2f · 头心 = 头关节上方 %.2f、半径 %.2f" % [
		str((inv * head.global_position).snapped(Vector3.ONE * 0.01)), str((inv * upper.global_position).snapped(Vector3.ONE * 0.01)),
		float(_rig.get("reach")), float(_rig.get("leg")), HEAD_UP, HEAD_R])
	var warn_n := 0
	var seq_n := 0
	for n: String in Pack.SEQ:
		if not _want(n, opt):
			continue
		seq_n += 1
		var keys: Array = Pack.SEQ[n]
		var total := float(keys[keys.size() - 1][0])
		# 末尾同一个姿势死停的那段不用逐帧量
		var stop := total
		for i in range(keys.size() - 1, 0, -1):
			if str(keys[i][1]) == str(keys[i - 1][1]):
				stop = float(keys[i - 1][0])
			else:
				break
		var steps := int(ceil(stop * 60.0))
		# [最小值, 时刻, 低于门槛的帧数]
		var m := {"hr": [9.0, 0.0, 0], "hl": [9.0, 0.0, 0], "sh": [9.0, 0.0, 0], "sb": [9.0, 0.0, 0], "ft": [9.0, 0.0, 0]}
		var lim := {"hr": HAND_MIN, "hl": HAND_MIN, "sh": SPEAR_HEAD_MIN, "sb": SPEAR_BODY_MIN, "ft": FOOT_MIN}
		for i in range(1, steps + 1):      # 第 0 帧是上一招的姿势，不算这一招的
			var t := minf(float(i) / 60.0, stop)
			_pose_at(n, t)
			await tree.process_frame
			var hc := head.global_transform * Vector3(0.0, HEAD_UP, 0.0)
			var vals := {"hr": (_rig.call("hand_pos") as Vector3).distance_to(hc), "hl": (_rig.call("left_hand_pos") as Vector3).distance_to(hc),
				"ft": minf((_rig.call("foot_pos", true) as Vector3).distance_to(hc), (_rig.call("foot_pos", false) as Vector3).distance_to(hc))}
			if _spear_on(n, t):
				var a := holder.global_transform * Vector3(0.0, -STICK_TAIL, 0.0)
				var b := holder.global_transform * Vector3(0.0, STICK_TIP, 0.0)
				vals["sh"] = Geometry3D.get_closest_point_to_segment(hc, a, b).distance_to(hc)
				var pp := Geometry3D.get_closest_points_between_segments(a, b, upper.global_position, head.global_position)
				vals["sb"] = pp[0].distance_to(pp[1])
			for k: String in vals:
				var v := float(vals[k])
				var e: Array = m[k]
				if v < float(e[0]):
					e[0] = v
					e[1] = t
				if v < float(lim[k]):
					e[2] = int(e[2]) + 1
		var names := {"hr": "右手-头", "hl": "左手-头", "sh": "矛-头", "sb": "矛-身", "ft": "脚-头"}
		var parts: Array = []
		var bad: Array = []
		for k: String in ["hr", "hl", "sh", "sb", "ft"]:
			var e: Array = m[k]
			if float(e[0]) > 8.0:
				continue
			parts.append("%s %.2f@%.2f" % [names[k], float(e[0]), float(e[1])])
			if int(e[2]) > 0:
				bad.append("%s 最近 %.2f 米（门槛 %.2f，%.2f 秒那一帧，共 %d 帧）" % [names[k], float(e[0]), float(lim[k]), float(e[1]), int(e[2])])
		_w.call("_say", "lz48_pose 量 %s：%s" % [n.trim_prefix("lz48_"), " · ".join(parts)])
		if not bad.is_empty():
			warn_n += 1
			_w.call("_say", "lz48_pose 穿模 WARN %s：%s" % [n.trim_prefix("lz48_"), "；".join(bad)])
	_w.call("_say", "lz48_pose 穿模量具：量了 %d 个序列，%d 个有 WARN（近似尺子，不算失败）" % [seq_n, warn_n])


# ---------- 三、连拍 ----------

func _shoot(opt: Dictionary) -> void:
	var made := 0
	for n: String in Pack.SEQ:
		if not _want(n, opt):
			continue
		await _sheet(n, opt["view"], str(opt["tag"]))
		made += 1
	var pat := "lz48_pose_<序列>.jpg" if str(opt["tag"]) == "" else "lz48_pose_%s_<序列>.jpg" % str(opt["tag"])
	_w.call("_say", "lz48_pose 连拍 %s：%d 张总览存在 _shots/preview/%s" % [str(_w.call("_pf", made > 0)), made, pat])


## 没手写抽帧时刻的序列：每个「换了姿势」的关键帧 + 相邻两个不同姿势之间的中点，最多 10 帧
func _times(name: String) -> Array:
	var conf: Dictionary = SHOT.get(name, {})
	if conf.has("t"):
		return conf["t"]
	var keys: Array = Pack.SEQ[name]
	var out: Array = []
	var pt := 0.0
	var pn := str(conf.get("from", "f_idle"))
	for k: Array in keys:
		var t := float(k[0])
		if str(k[1]) != pn:
			if t - pt >= 0.055 and out.size() < 9:
				out.append((t + pt) * 0.5)
			out.append(t)
		pt = t
		pn = str(k[1])
	out.sort()
	while out.size() > 10:
		out.remove_at(out.size() - 2)
	return out


func _view(az: float, dist: float, lift := 0.25) -> void:
	var c := _at + Vector3(0.0, 0.95, 0.0)
	var dir := (_fwd * cos(az) + _right * sin(az)).normalized()      # az 0 = 正前方，PI/2 = 右侧，PI = 身后
	_cam.global_position = c + dir * dist + Vector3(0.0, lift, 0.0)
	_cam.look_at(c, Vector3.UP)
	var back := (c - _cam.global_position).normalized()
	_back.global_position = c + back * 8.0
	_back.look_at(_back.global_position + back, Vector3.UP)      # QuadMesh 的正面朝 +Z：让 +Z 对着镜头


func _grab(text: String) -> Image:
	var vp := _s.get_viewport()
	var size := vp.get_visible_rect().size
	var side := int(minf(size.x, size.y))
	var x0 := int((size.x - side) * 0.5)
	var y0 := int((size.y - side) * 0.5)
	_label.text = text
	_label.position = Vector2(x0 + 14, y0 + 6)
	var tree := _s.get_tree()
	await tree.process_frame
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var isz := img.get_size()
	var k := float(isz.x) / maxf(size.x, 1.0)
	var out := img.get_region(Rect2i(int(x0 * k), int(y0 * k), int(side * k), int(side * k)))
	out.convert(Image.FORMAT_RGB8)
	out.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	return out


func _sheet(name: String, want: Array, tag: String) -> void:
	var ts := _times(name)
	var all := {"front": [PI * 0.25, 0.25], "side": [PI * 0.5, 0.25], "rear": [PI * 0.86, 1.7]}
	var views: Array = []
	for k: String in ["front", "side", "rear"]:
		if want.has(k):
			views.append(all[k])
	if views.is_empty():
		views.append(all["front"])
	var rows_per := int(ceil(float(ts.size()) / float(COLS)))
	var sheet := Image.create(COLS * CELL, rows_per * CELL * views.size(), false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.08, 0.08, 0.1))
	var short := name.trim_prefix("lz48_")
	for i in ts.size():
		var t := float(ts[i])
		_pose_at(name, t)
		for v in views.size():
			_view(float(views[v][0]), DIST, float(views[v][1]))
			var img: Image = await _grab("%s %.3f" % [short, t] if v == 0 else "%.3f" % t)
			sheet.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i((i % COLS) * CELL, (v * rows_per + i / COLS) * CELL))
	var file := "lz48_pose_%s.jpg" % short if tag == "" else "lz48_pose_%s_%s.jpg" % [tag, short]
	sheet.save_jpg("res://_shots/preview/" + file, 0.88)
	var tl: Array = []
	for t: Variant in ts:
		tl.append("%.3f" % float(t))
	_w.call("_say", "lz48_pose %s：%d 帧 @ %s → %s" % [short, ts.size(), " ".join(tl), file])


# ---------- 独立摆台（不经 kit / walk；用法见文件头）----------

class SoloAir extends Node:
	var rig: RefCounted
	var target: Variant = null
	var _engage := 0.0


class SoloPlayer extends Node3D:
	var air: SoloAir
	var velocity := Vector3.ZERO
	var hero: Node3D
	var spin: Node3D

	func facing_basis() -> Basis:
		return global_basis

	func _process(dt: float) -> void:
		if air == null or air.rig == null:
			return
		hero.call("animate", dt, 0.0, 0.0, true, true)
		air.rig.call("apply", dt)
		var p: Dictionary = air.rig.get("cur")
		var k := float(air.rig.get("w_leg"))
		spin.rotation = Vector3(-float(p["bp"]) * k, float(p["by"]) * k, float(p["br"]) * k)      # = air_melee.spin_euler() 里姿势管的那部分


class SoloShow extends Node3D:
	var player: SoloPlayer

	func say(t: String) -> void:
		print("[tsb] " + t)

	func _reset() -> void:
		pass

	func _park(_d: float) -> void:
		pass

	func wait(sec: float) -> void:
		await get_tree().create_timer(sec).timeout


class SoloWalk extends RefCounted:
	var s: SoloShow
	var player: SoloPlayer
	var all_ok := true

	func _say(t: String) -> void:
		s.say(t)

	func _pf(ok: bool) -> String:
		if not ok:
			all_ok = false
		return "PASS" if ok else "FAIL"


## 搭一个只有「整身翻转节点 → 主角（皮肤模型）→ 姿势驱动」的台子，把自己跑一遍，跑完退出（退出码 0 = 解析 PASS）
static func solo(tree: SceneTree) -> void:
	var rig_s: GDScript = load("res://scripts/fighter_rig.gd")
	var hero_s: GDScript = load("res://scripts/voxel_hero.gd")
	var skin_s: GDScript = load("res://scripts/hero_skin.gd")
	await tree.process_frame
	var show := SoloShow.new()
	tree.root.add_child(show)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.24, 0.3)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 1.0, 1.0)
	e.ambient_light_energy = 0.75
	env.environment = e
	show.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0.0)
	sun.light_energy = 1.1
	show.add_child(sun)
	var player := SoloPlayer.new()
	show.add_child(player)
	player.spin = Node3D.new()
	player.spin.position.y = 0.95      # = Player.SPIN_Y
	player.add_child(player.spin)
	var holder := Node3D.new()
	holder.position.y = -0.95
	player.spin.add_child(holder)
	player.hero = hero_s.new({}, true, false, 0, str(skin_s.call("player_key")))
	holder.add_child(player.hero)
	var air := SoloAir.new()
	player.add_child(air)
	await tree.process_frame
	await tree.process_frame
	air.rig = rig_s.new(player.hero, Node3D.new(), 1.0, 0.0, 0.9)
	air.rig.call("refit")
	player.air = air
	show.player = player
	var w := SoloWalk.new()
	w.s = show
	w.player = player
	await tree.process_frame
	var part: RefCounted = (load("res://scripts/inherit/leishen_zeus/wk/lz48_pose.gd") as GDScript).new()
	await part.call("run", w)
	show.say("lz48_pose 独立摆台 %s" % ("PASS" if w.all_ok else "FAIL"))
	await tree.process_frame
	tree.quit(0 if w.all_ok else 1)
