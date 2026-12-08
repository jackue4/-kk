extends RefCounted
## 雷神宙斯走查分片 lz48_look（2026-12-07 第二版外观）：五个画面节点在真游戏里的样子 —— 吃下传承，绕着拍常驻外形，再连拍雷影 / 扔矛 / 插在木桩上 / 插地成桩 / 两桩连网 / 裂隙开合。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz2_look --v2 [--gl] -- --tsb-show=yujian --tsb-only=lz48_look --touch
##       [--lz-look-floor=dark]   脚下铺一块深色地面再拍一遍（试剑台本来是白格子地 + 亮天）；文件名带 _dark
##       [--lz-look-only=stand,shade,form,throw,rod,tear]   form = 蓄力凝矛的消融幻化（12-07）   只拍其中几段
##       [--lz-look-noaw]         不拍觉醒那一遍
## 总览图：_shots/preview/lz2_look_<段>[_aw][_dark][_gl].jpg（每格 640 宽；stand 六格 = 身后 6 米 / 右后 45° / 正侧 / 左前 / 身后 14 米 / 近看）。
## 每段打一行 PASS / FAIL（节点有没有造出来、状态对不对、收没收干净）。画面好不好要看图，这里只管「没坏」。
## 矛 / 雷影 / 桩 / 裂隙都是这里直接造的（不经 kit 的招式）：只看画面节点自己；肩后那根矛 = 外形脚本挂的。kit 吃不下（别人正在改）时退回直接 attach_half。
## 故意不写 class_name。

const SPEAR := "res://scripts/inherit/leishen_zeus/lz_spear.gd"
const SHADE := "res://scripts/inherit/leishen_zeus/lz_shade.gd"
const TEAR := "res://scripts/inherit/leishen_zeus/lz_tear.gd"
const ROD := "res://scripts/inherit/leishen_zeus/lz_rod.gd"
const LOOK := "res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd"
const CW := 640

var _w: RefCounted
var _s: Node
var _player: Node3D
var _cam: Camera3D
var _prev_cam: Camera3D
var _hidden: Array = []
var _slab: MeshInstance3D = null
var _suffix := ""
var _only: Array = []
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _p := Vector3.ZERO           # 人的脚底
var _fy := 0.0                   # 地面高度
var _manual := false


func run(w: RefCounted) -> void:
	_w = w
	_s = w.get("s")
	_player = w.get("player")
	if DisplayServer.get_name() == "headless":
		w.call("_say", "lz48_look 跳过：无界面拍不了")
		return
	var dark := false
	var no_aw := false
	for a: String in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a == "--lz-look-floor=dark":
			dark = true
		elif a.begins_with("--lz-look-only="):
			_only = Array(a.substr(15).split(",", false))
		elif a == "--lz-look-noaw":
			no_aw = true
	_suffix = ("_dark" if dark else "") + ("_gl" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "")
	for aw: bool in ([false] if no_aw else [false, true]):
		_s.call("_reset")
		var ok: bool = await w.call("_keep", aw)
		var look := load(LOOK) as GDScript
		if not ok or look.call("_rig_of", _player) == null:
			# kit 那边吃不下 / 没挂外形：直接挂，照样拍
			_manual = true
			look.call("attach_half", _player, aw)
		_s.call("_park", 9.0)
		await _s.call("wait", 0.7)
		_stage_begin(dark)
		await _s.call("wait", 0.3)
		var tag := "_aw" if aw else ""
		if _want("stand"):
			await _stand(aw, tag)
		if _want("shade"):
			await _shade(aw, tag)
		if _want("form"):
			await _form(aw, tag)
		if _want("throw"):
			await _throw(aw, tag)
		if _want("rod"):
			await _rod(aw, tag)
		if _want("tear"):
			await _tear(aw, tag)
		_stage_end()
		if _manual:
			look.call("detach_half", _player, 0.0)
	await _s.call("wait", 0.8)
	# 12-08：网页版跑得慢，最后一段的短命特效 0.8 秒时可能还没褪完 —— 最多再等 2.5 秒看能不能自己清到 2 个以内（真漏掉的等多久都在）
	var t_left := 0.0
	while _left_n() > 2 and t_left < 2.5:
		await _s.call("wait", 0.25)
		t_left += 0.25
	var left := 0
	for n: Node in _s.get_tree().get_nodes_in_group("lz48_fx"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not (n.get_script() == load(SPEAR) and int(n.get("state")) == 1):
			left += 1
			print("[lz] 收尾剩：%s %s state=%s 父=%s" % [n.name, n.get_class(), str(n.get("state")), n.get_parent().name if n.get_parent() != null else "-"])
	w.call("_say", "lz48_look 收尾 %s：特效组里还剩 %d 个（肩后悬着的矛不算）" % [w.call("_pf", left <= 2), left])


func _left_n() -> int:
	var c := 0
	for n: Node in _s.get_tree().get_nodes_in_group("lz48_fx"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not (n.get_script() == load(SPEAR) and int(n.get("state")) == 1):
			c += 1
	return c


func _want(k: String) -> bool:
	return _only.is_empty() or _only.has(k)


# ---------- 摆台 ----------

func _stage_begin(dark: bool) -> void:
	var tree := _s.get_tree()
	_fwd = -(_player.call("facing_basis") as Basis).z
	_fwd = Vector3(_fwd.x, 0.0, _fwd.z).normalized()
	_right = _fwd.cross(Vector3.UP).normalized()
	_p = _player.global_position
	_fy = _p.y
	var q := PhysicsRayQueryParameters3D.create(_p + Vector3.UP * 0.5, _p + Vector3.DOWN * 30.0)
	if _player is CollisionObject3D:
		q.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_fy = (hit["position"] as Vector3).y
	_hidden = []
	for n: Node in tree.root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			(n as CanvasLayer).visible = false
			_hidden.append(n)
	_prev_cam = _s.get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.near = 0.1
	_cam.far = 400.0
	_s.add_child(_cam)
	_cam.make_current()
	if dark:
		_slab = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(160.0, 160.0)
		_slab.mesh = pm
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(0.1, 0.105, 0.12)
		_slab.material_override = sm
		_s.add_child(_slab)
		_slab.global_position = Vector3(_p.x, _fy + 0.03, _p.z)


func _stage_end() -> void:
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	if is_instance_valid(_cam):
		_cam.queue_free()
	if _slab != null and is_instance_valid(_slab):
		_slab.queue_free()
	_slab = null
	for n: Variant in _hidden:
		if is_instance_valid(n):
			(n as CanvasLayer).visible = true


## 机位：以 at 为中心，往后 back 米、往右 side 米、抬高 up 米，看向 at + 向上 look_up
func _view(at: Vector3, back: float, side: float, up: float, look_up := 1.3, fov := 60.0) -> void:
	_cam.fov = fov
	_cam.global_position = at - _fwd * back + _right * side + Vector3.UP * up
	_cam.look_at(at + Vector3.UP * look_up)


func _grab() -> Image:
	await _s.get_tree().process_frame
	await RenderingServer.frame_post_draw
	return _s.get_viewport().get_texture().get_image()


## 两张截图有多少像素差得明显（任一通道差 > 0.06；隔 2 像素取样）
static func _diff_px(a: Image, b: Image) -> int:
	if a.get_size() != b.get_size():
		return -1
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) > 0.06 or absf(ca.g - cb.g) > 0.06 or absf(ca.b - cb.b) > 0.06:
				n += 1
	return n


func _burst(n: int, gap: float) -> Array:
	var out: Array = []
	for i in n:
		out.append(await _grab())
		if i < n - 1 and gap > 0.0:
			await _s.call("wait", gap)
	return out


func _sheet(name: String, imgs: Array) -> void:
	if imgs.is_empty():
		return
	var first: Image = imgs[0]
	var ch := int(float(first.get_height()) * float(CW) / float(first.get_width()))
	var cols := 3
	var rows := int(ceil(float(imgs.size()) / float(cols)))
	var out := Image.create(cols * CW, rows * ch, false, Image.FORMAT_RGB8)
	out.fill(Color(0.1, 0.1, 0.1))
	for i in imgs.size():
		var im: Image = imgs[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(CW, ch, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(im, Rect2i(0, 0, CW, ch), Vector2i((i % cols) * CW, (i / cols) * ch))
	var path := "res://_shots/preview/lz2_look_%s%s.jpg" % [name, _suffix]
	out.save_jpg(path, 0.9)
	print("[shot] ", path, "  frames=", imgs.size())
	if OS.has_feature("web") and (name.begins_with("stand") or name.begins_with("form")):
		# 网页上存的图拿不出来：转成 base64 分段打进控制台（探针把 [b64] 行拼回 jpg）
		var b64 := Marshalls.raw_to_base64(out.save_jpg_to_buffer(0.8))
		var n := 0
		for i in range(0, b64.length(), 6000):
			print("[b64] %s %d %s" % [name, n, b64.substr(i, 6000)])
			n += 1
		print("[b64] %s end %d" % [name, n])


func _root() -> Node:
	return Vfx.root


# ---------- 一、常驻外形：绕着拍 ----------

func _stand(aw: bool, tag: String) -> void:
	var look := load(LOOK) as GDScript
	var imgs: Array = []
	var at := _player.global_position
	_view(at, 6.0, 0.0, 2.3, 1.4)
	imgs.append(await _grab())                   # 身后 6 米（玩家平时看到的）
	_view(at, 4.3, 4.3, 2.2, 1.4)
	imgs.append(await _grab())                   # 右后 45°
	_view(at, 0.0, 6.0, 1.9, 1.4)
	imgs.append(await _grab())                   # 正侧
	_view(at, -5.2, -3.0, 1.9, 1.4)
	imgs.append(await _grab())                   # 左前
	_view(at, 14.0, 0.0, 4.2, 1.4)
	imgs.append(await _grab())                   # 身后 14 米
	_view(at, 3.2, 0.0, 2.0, 1.5, 55.0)
	imgs.append(await _grab())                   # 近看
	_sheet("stand" + tag, imgs)
	var rig: Variant = look.call("_rig_of", _player)
	var sp: Variant = look.call("spear_of", _player)
	var ok: bool = rig != null and (sp != null or not _manual)
	if sp != null:
		var spn := sp as Node3D
		print("[lz] 肩后矛诊断%s：visible=%s in_tree_vis=%s hidden=%s fade=%.2f→%.2f state=%d 离人 %.2fm scale_k=%.2f far_k=%.2f 父=%s" % [tag, spn.visible,
				spn.is_visible_in_tree(), spn.get("_hidden"), float(spn.get("_fade")), float(spn.get("_fade_to")), int(spn.get("state")),
				spn.global_position.distance_to(_player.global_position), float(spn.get("_scale_k")), float(spn.get("_far_k")), spn.get_parent().name])
		# 逐层关掉看画面变了多少像素（网页上「节点在、画不出来」时分清是哪一层）
		var parts := {"整根": spn.get("_body"), "光晕": spn.get("_mesh"), "尖光": spn.get("_tipc"), "星芒": spn.get("_star")}
		var ex: Array = spn.get("_extra")
		if ex.size() > 0:
			parts["矛身"] = ex[0][0]
		if ex.size() > 1:
			parts["细件"] = ex[1][0]
		var base: Image = await _grab()
		var noise := _diff_px(base, await _grab())
		var rep := " 不关(噪声)=%d" % noise
		for nm: String in parts:
			var nd := parts[nm] as Node3D
			if nd == null:
				continue
			nd.visible = false
			var im: Image = await _grab()
			nd.visible = true
			var px := _diff_px(base, im)
			rep += " %s=%d" % [nm, px]
		print("[lz] 肩后矛逐层像素%s：%s" % [tag, rep])
		# 2026-12-08 网页回归：兼容渲染器里逐实例参数会串位，矛飞一趟收回来以后肩后那根就画不出来了（lz_spear._own_parts）。
		# 收回前后各量一次「整根」：开 / 关交替拍五张，取中位数（觉醒时雷冠闪、天色压暗的过渡会让单次噪声跳得很大）
		var bd := spn.get("_body") as Node3D
		var m1: Vector2i = await _spear_px(bd, rig)
		var p0: Vector3 = spn.call("shaft_pos", 0.5)
		spn.call("fly", p0, p0 + Vector3(0.0, -1.0, -8.0), 30.0)
		await _s.call("wait", 0.6)
		var SpS: GDScript = load("res://scripts/inherit/leishen_zeus/lz_spear.gd")
		spn.call("recall", _player, 30.0, Callable(), true, SpS.get_script_constant_map()["HOVER_OFF_AW" if aw else "HOVER_OFF"])
		await _s.call("wait", 2.6)      # 飞那一趟的拖尾 / 火星散完再量（1.4 秒时还在褪，噪声上万）
		var m2: Vector2i = await _spear_px(bd, rig)
		# 门槛：网页上「画不出来」那时量到的是噪声的 1.28 倍，画得出的都在 1.7 倍以上
		var seen := float(m1.x) > float(m1.y) * 1.5 + 1000.0 and float(m2.x) > float(m2.y) * 1.5 + 1000.0
		print("[lz] 肩后矛画得出%s：收回前 矛=%d 噪声=%d；飞一趟收回后 矛=%d 噪声=%d；state=%d → %s" % [tag, m1.x, m1.y, m2.x, m2.y, int(spn.get("state")), seen])
		ok = ok and seen
	_w.call("_say", "lz48_look 外形%s %s：外形节点=%s 肩后矛=%s 觉醒配色=%s" % [tag, _w.call("_pf", ok), rig != null, sp != null, rig.get("aw") if rig != null else "-"])


## 一个节点画了多少像素：开 / 关 / 开 / 关 / 开 交替拍五张 → x = 开关之间差的中位数，y = 同状态之间差（噪声）的中位数
## 12-08：量的时候雷冠先停住、藏起来（觉醒时它 0.45~0.9 秒就重劈一次、亮一拍，会混进「同状态之间的差」把噪声抬到和矛一样大）
func _spear_px(nd: Node3D, rig: Variant = null) -> Vector2i:
	var crown: Variant = rig.get("_crown") if rig != null else null
	if crown is Node3D:
		(rig as Node).set_process(false)
		(crown as Node3D).visible = false
	var shots: Array = []
	for i in 5:
		nd.visible = i % 2 == 0
		shots.append(await _grab())
	nd.visible = true
	if crown is Node3D:
		(rig as Node).set_process(true)
	var on_off: Array = []
	for i in 4:
		on_off.append(_diff_px(shots[i], shots[i + 1]))
	var same: Array = [_diff_px(shots[0], shots[2]), _diff_px(shots[2], shots[4]), _diff_px(shots[1], shots[3])]
	on_off.sort()
	same.sort()
	return Vector2i(int((on_off[1] + on_off[2]) / 2), int(same[1]))


# ---------- 二、雷影 ----------

func _shade(aw: bool, tag: String) -> void:
	var gs := load(SHADE) as GDScript
	var imgs: Array = []
	var vis: Node3D = _player.get("visual")
	var at := _player.global_position + _right * 2.6
	var sh: Node3D = gs.call("make", vis, Transform3D(vis.global_basis.orthonormalized(), at), aw, 2.6)
	if sh == null:
		_w.call("_say", "lz48_look 雷影%s %s：make 返回空" % [tag, _w.call("_pf", false)])
		return
	var shots := [0]
	_view(at, 6.0, -1.0, 2.2, 1.2)
	imgs.append(await _grab())                   # 刚立起来：白的
	await _s.call("wait", 0.3)
	imgs.append(await _grab())                   # 沉成剪影
	_view(at, 14.0, -1.0, 4.2, 1.2)
	imgs.append(await _grab())                   # 14 米
	_view(at, 3.0, 1.2, 1.7, 1.0, 50.0)
	imgs.append(await _grab())                   # 近看：轮廓光 / 色散边
	_view(at, 6.0, -1.0, 2.2, 1.2)
	sh.call("flash", 0.15)
	await _s.call("wait", 0.05)
	imgs.append(await _grab())                   # 预闪
	await _s.call("wait", 0.25)
	var to: Vector3 = _w.call("_d", 1).global_position + Vector3.UP * 1.0
	sh.call("cast", to, func() -> void: shots[0] += 1)
	_view(at + _fwd * 3.0, 9.0, 2.0, 3.0, 1.0)
	imgs.append_array(await _burst(5, 0.065))    # 汇电 → 射出 → 开始散
	await _s.call("wait", 0.2)
	imgs.append(await _grab())                   # 光屑 / 余烟
	await _s.call("wait", 0.8)
	var gone := not is_instance_valid(sh)
	_sheet("shade" + tag, imgs)
	_w.call("_say", "lz48_look 雷影%s %s：射出回调 %d 次（要 1）散完删了=%s" % [tag, _w.call("_pf", int(shots[0]) == 1 and gone), shots[0], gone])


# ---------- 二之二（12-07）：蓄力凝矛的消融幻化 ----------

func _form(aw: bool, tag: String) -> void:
	var sps := load(SPEAR) as GDScript
	var imgs: Array = []
	var c: Vector3 = _player.global_position + Vector3.UP * 1.3 + _right * 0.2 + _fwd * 3.2
	var made: Array = []
	for pass_i in 2:
		var s: Node3D = sps.call("make", _root(), 4.5, aw)
		if s == null:
			_w.call("_say", "lz48_look 凝矛消融%s %s：make 返回空" % [tag, _w.call("_pf", false)])
			return
		made.append(weakref(s))
		s.global_basis = Basis.looking_at(_fwd, Vector3.UP)
		s.global_position = c
		s.set("_life", 9.0)
		if pass_i == 0:
			_view(c - _fwd * 0.0, 0.0, 6.5, 0.6, 0.0)       # 正侧
		else:
			_view(_player.global_position, 5.0, 1.4, 2.2, 1.4)  # 身后（玩家看到的）
		s.call("dissolve_in", 0.42)
		imgs.append_array(await _burst(5, 0.07))     # 从矛尾烧到矛尖
		await _s.call("wait", 0.08)
		imgs.append(await _grab())                   # 成形亮一拍之后
		s.call("pop")
	await _s.call("wait", 0.6)
	var gone := true
	for wr: WeakRef in made:
		gone = gone and wr.get_ref() == null
	_sheet("form" + tag, imgs)
	_w.call("_say", "lz48_look 凝矛消融%s %s：两遍都烧完、散完删了=%s" % [tag, _w.call("_pf", gone), gone])


# ---------- 三、扔矛：飞行 → 插在木桩上 ----------

func _throw(aw: bool, tag: String) -> void:
	var sps := load(SPEAR) as GDScript
	var look := load(LOOK) as GDScript
	var imgs: Array = []
	var d: Node3D = _w.call("_d", 1)
	var from: Vector3 = look.call("spear_anchor", _player, aw)
	var to: Vector3 = sps.call("_aim_of", d)
	var s: Node3D = sps.call("make", _root(), 3.0 if aw else 2.4, aw)
	if s == null:
		_w.call("_say", "lz48_look 扔矛%s %s：make 返回空" % [tag, _w.call("_pf", false)])
		return
	var wr: WeakRef = weakref(s)
	var dw: WeakRef = weakref(d)
	var mid := (from + to) * 0.5
	_view(Vector3(mid.x, _player.global_position.y, mid.z), 0.0, 9.5, 2.6, 1.2)
	# 慢一点飞（40 米 / 秒）：九米的路拍得到四格
	s.call("fly", from, to, 40.0, func() -> void:
		var n: Variant = wr.get_ref()
		var dd: Variant = dw.get_ref()
		if n != null and dd != null:
			(n as Node3D).call("stick_to", dd, (n as Node3D).global_position, 4.0), {"keep": 0.3})
	imgs.append_array(await _burst(4, 0.05))     # 侧面：飞行的光束 / 拖尾 / 光环
	while is_instance_valid(s) and int(s.get("state")) == 2:
		await _s.get_tree().process_frame
	imgs.append_array(await _burst(2, 0.06))     # 命中
	_view(d.global_position, 5.5, 1.0, 2.0, 1.0)
	await _s.call("wait", 0.35)
	imgs.append(await _grab())                   # 插着：身后 6 米看过去
	_view(d.global_position, 2.2, 1.8, 1.6, 1.0, 50.0)
	imgs.append(await _grab())                   # 近看
	var st := int(s.get("state")) if is_instance_valid(s) else -1
	# 再顺着镜头扔一根（玩家自己看到的角度）
	var s2: Node3D = sps.call("make", _root(), 3.0 if aw else 2.4, aw)
	_view(_player.global_position, 6.0, 0.9, 2.5, 1.4)
	s2.call("fly", from, to + _right * 1.6 + Vector3.UP * 0.6 + _fwd * 14.0, 40.0, Callable(), {"keep": 0.25})
	imgs.append_array(await _burst(4, 0.06))
	if is_instance_valid(s):
		s.call("pop")
	await _s.get_tree().process_frame
	imgs.append(await _grab())                   # 散掉
	await _s.call("wait", 0.7)
	_sheet("throw" + tag, imgs)
	_w.call("_say", "lz48_look 扔矛%s %s：插在木桩上的状态 %d（要 3）散完删了=%s" % [tag, _w.call("_pf", st == 3 and not is_instance_valid(s)), st, not is_instance_valid(s)])


# ---------- 四、插地成桩 → 两桩连网 ----------

func _rod(aw: bool, tag: String) -> void:
	var sps := load(SPEAR) as GDScript
	var rods := load(ROD) as GDScript
	var look := load(LOOK) as GDScript
	var imgs: Array = []
	var base := Vector3(_p.x, _fy, _p.z)
	var g1 := base + _fwd * 4.5 - _right * 3.2
	var g2 := base + _fwd * 5.5 + _right * 3.4
	var sz := 3.0 if aw else 2.4
	var s: Node3D = sps.call("make", _root(), sz, aw)
	var made: Array = [null]
	var wr: WeakRef = weakref(s)
	_view(base + _fwd * 3.0, 6.5, 0.6, 2.6, 0.9)
	s.call("fly", look.call("spear_anchor", _player, aw), g1, 50.0, func() -> void:
		var n: Variant = wr.get_ref()
		if n != null:
			made[0] = rods.call("make", Vfx.root, g1, sz, aw, 9.0, {"spear": n, "dir": (n as Node3D).call("aim_dir")}), {})
	while is_instance_valid(s) and int(s.get("state")) == 2:
		await _s.get_tree().process_frame
	imgs.append_array(await _burst(3, 0.06))     # 入地：火花 / 尘环 / 光斑
	var a: Node3D = made[0]
	var b: Node3D = rods.call("make", _root(), g2, sz, aw, 9.0, {})
	await _s.call("wait", 0.6)
	imgs.append(await _grab())                   # 两根立着
	if a == null or b == null:
		_sheet("rod" + tag, imgs)
		_w.call("_say", "lz48_look 雷桩%s %s：没造出来 a=%s b=%s" % [tag, _w.call("_pf", false), a != null, b != null])
		return
	a.call("link_to", b, true)
	imgs.append_array(await _burst(3, 0.07))     # 接上的那一下 → 稳住
	await _s.call("wait", 0.5)
	imgs.append(await _grab())                   # 雷网常态
	_view(base + _fwd * 3.0, 14.0, 0.6, 4.6, 0.9)
	imgs.append(await _grab())                   # 14 米
	_view(g1, 2.6, 1.6, 1.5, 0.8, 52.0)
	imgs.append(await _grab())                   # 近看一根桩
	_view(base + _fwd * 3.0, 6.5, 0.6, 2.6, 0.9)
	a.call("pulse")
	await _s.call("wait", 0.06)
	imgs.append_array(await _burst(2, 0.1))      # 响一下
	var n_link := (a.get("_links") as Dictionary).size() + (b.get("_links") as Dictionary).size()
	a.call("pop")
	b.call("pop")
	await _s.call("wait", 0.06)
	imgs.append(await _grab())                   # 散
	await _s.call("wait", 0.7)
	var gone := not is_instance_valid(a) and not is_instance_valid(b)
	_sheet("rod" + tag, imgs)
	_w.call("_say", "lz48_look 雷桩%s %s：雷网 %d 道（要 1）散完删了=%s" % [tag, _w.call("_pf", n_link == 1 and gone), n_link, gone])


# ---------- 五、裂隙 ----------

func _tear(aw: bool, tag: String) -> void:
	var gs := load(TEAR) as GDScript
	var imgs: Array = []
	var n_closed := [0]
	var from := _player.global_position + Vector3.UP * 1.4 + _fwd * 1.2 + _right * 0.5
	var to := from + _fwd * 26.0 + Vector3.UP * 0.4
	var t: Node3D = gs.call("make", _root(), from, to, aw, {"on_closed": func(_c: Vector3) -> void: n_closed[0] += 1})
	if t == null:
		_w.call("_say", "lz48_look 裂隙%s %s：make 返回空" % [tag, _w.call("_pf", false)])
		return
	var nseg := int(t.call("seg_count"))
	# 侧面
	var mid := (from + to) * 0.5
	_view(Vector3(mid.x, _player.global_position.y, mid.z), 0.0, 15.0, 3.2, 1.5)
	t.call("open_seq", 70.0)
	imgs.append_array(await _burst(3, 0.1))      # 一路撕开
	await _s.call("wait", 0.3)
	imgs.append(await _grab())                   # 开着
	_view(from + _fwd * 5.0, 0.0, 4.6, 1.0, 0.0, 55.0)
	imgs.append(await _grab())                   # 近看一段：白热唇 / 色散 / 黑口子
	_view(_player.global_position, 6.0, 0.0, 2.6, 1.4)
	imgs.append(await _grab())                   # 身后 6 米顺着看
	_view(Vector3(mid.x, _player.global_position.y, mid.z), 0.0, 15.0, 3.2, 1.5)
	t.call("close_seq", 0.05)
	await _s.call("wait", 0.1)
	imgs.append_array(await _burst(5, 0.05))     # 依次合拢：白线 + 小光环 + 横向光斑
	await _s.call("wait", 0.8)
	var gone := not is_instance_valid(t)
	_sheet("tear" + tag, imgs)
	_w.call("_say", "lz48_look 裂隙%s %s：%d 段，闭合回调 %d 次，合完删了=%s" % [tag, _w.call("_pf", int(n_closed[0]) == nseg and gone), nseg, n_closed[0], gone])
