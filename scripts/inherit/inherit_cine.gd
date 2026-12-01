extends Node
## 上古传承的登场演出（通用接口）—— 2026-11-30 化龙三期 §一（设计 _tasks/fruit/DESIGN3.md，接口写在那份文件末尾「P 接口」）。
## 用户原话：「使用传承的时候，右侧出现毛笔字展示以下信息，传承 传承名，然后给角色一个正面特写，做成一个通用的接口，未来其他传承也要用」。
## 任何传承「用」的那一刻（fruit_layer.eat 变身成功、kit.on_fruit_begin 之后）调 InheritCine.play(player, id)，约 1.6 秒：
##   镜头：从身后的跟随机位绕着人转到人正前方略偏右、低一点往上看（脸和上半身入画，人在画面偏左、脸朝右边的题字），
##        进 0.3 秒（绕过去，不硬切）→ 停（慢慢推近、再绕一点）→ 出 0.4 秒（绕回跟随机位，交还镜头）。
##        机位过「别进墙 / 进地」检查（物理射线 + 关卡实心盒子 + 地面），正面右侧摆不下换左侧，都摆不下就不接管镜头、只题字（cam_ok = false）；
##   题字：右侧一笔竖着刷下来的浓墨（笔边一线品阶色、墨里零星金粉）上，逐字写出「传承名」（大字：笔锋遮罩从上往下写 + 墨溅 + 一道亮光扫过），
##        旁边一方朱印「传承」（小字，先盖章）；金粉往上飘；离场时字和墨按噪声化开（消融，不闪屏）；
##   期间 HUD / 触屏键收起（AwakenCine.ui_hide，计数式；出镜那一下还回去）、人无敌；
##   陨落 / 离开空战 / 传承结束 / 觉醒演出接管 / 架势被闪现打断 → 立刻收尾（镜头当帧还回去、界面还回去、无敌收掉）。
## 每个传承在 def 里可选配（都可省）：
##   cine_title（缺省名录名）· cine_sub（小字，缺省「传承」）· cine_col（缺省品阶色）· cine_dur（秒，缺省 1.6）·
##   cine_pose（架势：def.moves 里的招 → air.kit_move；缺省不另起 —— kit 自己在 on_fruit_begin 里起了招就用它的，什么招都没起就摆通用的握拳挺胸）·
##   cine_fx（kit 上的方法名，签名 func(cine: Node) -> void：传承自己的登场特效，play 里当场调；没演的时候参数是 null）·
##   cine_cam（机位微调，键见 CAM）。
## 通用部分不写死任何一枚传承的东西。只本机主角有特写和题字；别人看到的是架势 + 传承自己的特效（remote_fx）。
## `--no-inh-cine` 关掉（cine_fx 照样调，参数 null；对照 / 排查用）。故意不写 class_name：用 preload 引用。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const UiStyle := preload("res://scripts/ink_style.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const SH_WRITE := preload("res://shaders/inherit_cine_write.gdshader")
const SH_SWASH := preload("res://shaders/inherit_cine_swash.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const PATH := "res://scripts/inherit/inherit_cine.gd"
const NODE_NAME := "InheritCine"

const DUR := 1.6
const T_IN := 0.3
const T_OUT := 0.4
## 通用架势（传承自己没起招时）：姿势包里那套双手一握、挺胸的时间轴（动作本身不带任何传承的东西）
const GENERIC_POSE := "dr_eat"
## 机位（def.cine_cam / opts.cam 可以只覆盖其中几个）：
##   dist 离身体中心多远 · yaw 往人右手边偏多少度（人略侧身、脸朝画面右边）· up 机位比身体中心高多少（负 = 低机位往上看）·
##   look_up 视线落在身体中心上方多少 · fov · shift 视线往镜头右手边偏多少度（人落在画面偏左，给题字留地方）·
##   drift 停的那段再绕多少度 · push 停的那段推近几成 · roll 停的那段镜头歪多少度
const CAM := {"dist": 3.1, "yaw": 22.0, "up": -0.3, "look_up": 0.7, "fov": 52.0, "shift": 9.0, "drift": 5.0, "push": 0.07, "roll": 2.5}
const BAR := 0.065            # 上下电影黑边各占屏高多少（进镜滑进来、出镜滑走；不闪）
const FOCUS_MAX := 0.7        # focus 最多把视线挪多少米
const INK := Color(0.035, 0.032, 0.045)
const PAPER := Color(1.0, 0.97, 0.9)
const SEAL := Color(0.78, 0.16, 0.11)

signal finished(reason: String)

static var enabled := not OS.get_cmdline_user_args().has("--no-inh-cine")
static var played := 0        # 自检用：演过几回
static var dbg := {}          # 自检用：最近一回（cam_ok / side / 机位离人最近多远 / 界面藏了几样 / 结束原因 …）

var player: Player
var inh_id := ""
var def: Dictionary = {}
var kit: Node = null
var title := ""
var sub := "传承"
var col := Color(1.0, 0.76, 0.18)
var dur := DUR
var cam_ok := false           # 特写机位摆得下（摆不下 = 只题字，镜头不动）
var face_dir := Vector3.FORWARD     # 人面朝哪（水平，开演那一刻定下）
var front_dir := Vector3.FORWARD    # 特写机位在人哪一侧（水平：人 → 镜头）
var t := 0.0                  # 演到第几秒（真实时间）
var phase := 0                # 0 进 · 1 停 · 2 出 · 3 收了
var focus := Vector3.INF      # 传承特效每帧可设：视线往这儿偏（化龙 = 身后巨龙的头）
var focus_k := 0.0            # 偏多少（0 … 0.6）
var end_reason := ""

var _opts := {}
var _cp := {}
var _side := 1.0
var _right := Vector3.RIGHT
var _pose := ""
var _ui_hidden: Array = []
var _hid_nodes: Array = []    # 演出期间藏起来的场景大件（试剑台的择境门：紫色星空正好在特写背后），按计数还
var _bars: Array = []         # 上下黑边 [上, 下]
var _cam_own := false
var _awk0 := 0
var _need_fruit := false
var _last_eye := Vector3.INF
var _out_from: Array = []     # 出镜那一刻的特写机位 [eye, look, fov]
var _done := false
var _min_d := 99.0
# 题字
var _layer: CanvasLayer
var _root: Control
var _swash: ColorRect
var _swash_m: ShaderMaterial
var _chars: Array = []        # [Label, ShaderMaterial, 开写时刻, 落笔了没有]
var _seal: Control
var _seal_fs := 40.0
var _seal_hit := false
var _fx: Control              # 墨溅（普通混合）
var _dust: Control            # 金粉（加色）
var _splats: Array = []       # {p, v, r, life, age, c}
var _motes: Array = []        # {p, v, r, life, age, ph}
var _mote_t := 0.0
var _fs := 160.0
var _vs := Vector2(1600, 900)
var _t_seal := 0.1
var _t_out := 1.2
var _rng := RandomNumberGenerator.new()


# ---------- 静态接口 ----------

## 开演。player = 本机主角（别的角色只调 cine_fx、不演）；id = 名录 id。opts（都可省）：
##   kit: Node（cine_fx 回调在它身上，缺省 player.kit）· def: Dictionary（缺省 Defs.get_def(id)）· title / sub / col / dur / pose（覆盖 def 的 cine_*）·
##   cam: Dictionary（覆盖机位，键见 CAM）· fx: bool = true（调不调 def.cine_fx）· fx_fn: String（换一个回调名）· on: bool = true（false = 只调 cine_fx 不演）·
##   need_fruit: bool（缺省 = 开演时 player.fruit.active：传承中途结束就收）
## 返回演出节点（挂在 player 下，名 InheritCine）；没演返回 null。演完 / 被打断发 finished(reason)：done / cut / dead / left_air / ended / taken / abort
static func play(pl: Node, id: String, opts := {}) -> Node:
	if pl == null or not is_instance_valid(pl):
		return null
	abort(pl)
	var d: Dictionary = {}
	var dv: Variant = opts.get("def")
	if dv is Dictionary:
		d = dv
	if d.is_empty() and id != "":
		d = Defs.get_def(id)
	var k: Node = null
	var kv: Variant = opts.get("kit")
	if kv is Node and is_instance_valid(kv):
		k = kv
	else:
		var pk: Variant = pl.get("kit")
		if pk is Node and is_instance_valid(pk):
			k = pk
	var node: Node = null
	if enabled and bool(opts.get("on", true)) and _is_local(pl):
		var sc: GDScript = load(PATH)
		node = sc.new()
		node.name = NODE_NAME
		node.set("player", pl)
		node.set("inh_id", id)
		node.set("def", d)
		node.set("kit", k)
		node.set("_opts", opts)
		pl.add_child(node)        # _ready：定机位、起架势、藏界面、搭题字
	var fx := str(opts.get("fx_fn", d.get("cine_fx", "")))
	if bool(opts.get("fx", true)) and fx != "" and k != null and k.has_method(fx):
		k.call(fx, node)
	return node


## 正在演的那个（没有 = null）
static func node_of(pl: Node) -> Node:
	if pl == null or not is_instance_valid(pl):
		return null
	var n := pl.get_node_or_null(NODE_NAME)
	if n != null and is_instance_valid(n) and not n.is_queued_for_deletion() and n.get_script() != null \
			and (n.get_script() as Script).resource_path == PATH and not bool(n.get("_done")):
		return n
	return null


static func is_playing(pl: Node) -> bool:
	return node_of(pl) != null


## 立刻收尾（还镜头、还界面）
static func abort(pl: Node) -> void:
	var n := node_of(pl)
	if n != null:
		n.call("_finish", "abort")


static func _is_local(pl: Node) -> bool:
	return pl.is_in_group("player") and pl.get("cam") != null and pl.get("air") != null


# ---------- 开演 ----------

func _ready() -> void:
	process_priority = 20       # 在 air_melee / 镜头的跟随算完之后写演出机位（同 AwakenCine）
	played += 1
	_rng.randomize()
	var air := player.air
	var entry := Defs.entry(inh_id) if inh_id != "" else {}
	title = str(_opts.get("title", def.get("cine_title", entry.get("name", def.get("name", "")))))
	sub = str(_opts.get("sub", def.get("cine_sub", "传承")))
	var cv: Variant = _opts.get("col", def.get("cine_col", null))
	col = cv if cv is Color else (Defs.tier_col(int(entry.get("tier", 4))) if not entry.is_empty() else Color(1.0, 0.76, 0.18))
	dur = clampf(float(_opts.get("dur", def.get("cine_dur", DUR))), T_IN + T_OUT + 0.4, 3.0)
	_t_out = dur - T_OUT - 0.02
	_cp = CAM.duplicate()
	for src: Variant in [def.get("cine_cam"), _opts.get("cam")]:
		if src is Dictionary:
			for key: Variant in (src as Dictionary).keys():
				_cp[key] = (src as Dictionary)[key]
	_awk0 = AwakenCine.played
	_need_fruit = bool(_opts.get("need_fruit", player.fruit != null and bool(player.fruit.get("active"))))
	# 人面朝哪：起了招的按招的朝向（kit_move 没目标时朝镜头前方），否则按现在的朝向
	var fw: Vector3 = air._fwd()
	if air.has_face:
		fw = Basis(Vector3.UP, air.face_yaw) * Vector3.FORWARD
	face_dir = Vector3(fw.x, 0.0, fw.z).normalized() if Vector2(fw.x, fw.z).length_squared() > 1e-5 else Vector3.FORWARD
	_right = face_dir.cross(Vector3.UP).normalized()
	_pose_start(air)
	# 机位：正面偏右摆得下就用；不行换偏左；都不行只题字
	for sd: float in [1.0, -1.0]:
		_side = sd
		var fp := _front(0.0)
		if _fit(fp[0]) != Vector3.INF and _fit(_front(1.0)[0]) != Vector3.INF:
			cam_ok = true
			break
	if not cam_ok:
		_side = 1.0
	var fe: Vector3 = _front(0.0)[0]
	var c0 := player.center()
	front_dir = Vector3(fe.x - c0.x, 0.0, fe.z - c0.z).normalized()
	# 无敌到出镜（架势被打断时收掉）
	var lock := _t_out + 0.05
	player.set_invuln(maxf(player.invuln_left(), lock))
	air._iframe = maxf(air._iframe, lock)
	_ui_hidden = AwakenCine.ui_hide(get_tree())
	if cam_ok:
		# 正面特写背后常是试剑台出生点的择境门（紫色星空 + 方块，抢画面）：演出期间藏掉（觉醒演出 / 神龙降世也这么藏，按计数还）
		var sc := get_tree().current_scene
		var pt: Variant = sc.get("hall_portal") if sc != null else null
		if pt is Node and is_instance_valid(pt) and AwakenCine.hide_node(pt as Node):
			_hid_nodes.append(pt)
	_build_title()
	dbg = {"cam_ok": cam_ok, "side": _side, "title": title, "sub": sub, "dur": dur, "ui_hidden": _ui_hidden.size(), "min_d": 99.0,
		"reason": "", "pose": _pose, "front_d": 0.0, "ui_back_t": -1.0, "cam_back_t": -1.0, "chars": title.length()}
	Sfx.play("whoosh_fist", -9.0, 1.7)


## 架势：def / opts 的 cine_pose → 起那一招；没给 → kit 自己起了招就认它的；什么都没起 → 摆通用的握拳挺胸
func _pose_start(air: Player.AirMelee) -> void:
	var pz := str(_opts.get("pose", def.get("cine_pose", "")))
	var attacking: bool = air.state == air.A.ATTACK
	if pz != "":
		if not air._mv(pz).is_empty() and not (attacking and str(air.move_id) == pz):
			air.kit_move(pz, null, false, false)
		_pose = pz if air.state == air.A.ATTACK and str(air.move_id) == pz else ""
	elif attacking:
		_pose = str(air.move_id)
	elif air.rig != null and Poses.has_seq(GENERIC_POSE):
		air.rig.play(GENERIC_POSE)


func _exit_tree() -> void:
	_release_ui()
	_release_cam()
	if not _done:
		_done = true
		end_reason = "abort" if end_reason == "" else end_reason
		finished.emit(end_reason)


func _release_ui() -> void:
	if not _ui_hidden.is_empty():
		AwakenCine.ui_restore(_ui_hidden)
		dbg["ui_back_t"] = snappedf(t, 0.01)
	for n: Variant in _hid_nodes:
		if is_instance_valid(n):
			AwakenCine.show_node(n as Node)
	_hid_nodes.clear()


func _release_cam() -> void:
	if _cam_own and is_instance_valid(player) and player.cam != null:
		player.cam.cine_k = 0.0
		dbg["cam_back_t"] = snappedf(t, 0.01)
	_cam_own = false


## 收尾（演完 / 被打断）：镜头当帧还回去、界面还回去；节点下一帧释放
func _finish(reason: String) -> void:
	if _done:
		return
	_done = true
	phase = 3
	end_reason = reason
	dbg["reason"] = reason
	dbg["min_d"] = snappedf(_min_d, 0.01)
	_release_ui()
	_release_cam()
	if reason != "done" and is_instance_valid(player):
		# 被打断：演出给的无敌收掉（别拿它白打一套）
		if reason == "cut":
			player.set_invuln(0.0)
			player.air._iframe = minf(player.air._iframe, 0.15)
	if _layer != null:
		_layer.visible = false
	finished.emit(reason)
	queue_free()


## 还能不能接着演
func _cut_reason() -> String:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return "abort"
	if player.dead:
		return "dead"
	if player.st != Player.St.AIR:
		return "left_air"
	if player.ult != null and player.ult.active:
		return "taken"
	if AwakenCine.played != _awk0:
		return "taken"          # 觉醒演出开始了：镜头 / 界面交给它
	if _need_fruit and (player.fruit == null or not bool(player.fruit.get("active"))):
		return "ended"
	return ""


func _process(dt: float) -> void:
	if _done:
		return
	var why := _cut_reason()
	if why != "":
		_finish(why)
		return
	var rdt := dt / maxf(Engine.time_scale, 0.05)      # 真实时间（顿帧 / 慢动作里照走）
	t += rdt
	var air := player.air
	# 架势被闪现等打断（还没到出镜）：直接出镜、无敌收掉
	if _pose != "" and phase <= 1 and t < _t_out - 0.25:
		var still := air.state == air.A.ATTACK and str(air.move_id) == _pose
		if not still:
			player.set_invuln(0.0)
			air._iframe = minf(air._iframe, 0.15)
			_t_out = maxf(t, T_IN * 0.5)
			_pose = ""
	var np := 0 if t < T_IN else (1 if t < _t_out else 2)
	if np == 2 and phase < 2:
		_out_from = _front(clampf((_t_out - T_IN) / maxf(dur - T_OUT - T_IN, 0.01), 0.0, 1.0))
	if np == 2 and t >= _t_out + T_OUT * 0.5:
		_release_ui()      # 出镜走到一半界面回来（题字差不多化完了，别和右上角的入口叠在一起；镜头往回绕的后半段已经能操作）
	phase = np
	_cam_tick()
	_title_tick(rdt)
	if t >= _t_out + T_OUT:
		_finish("done")


# ---------- 镜头 ----------

## 特写机位 [eye, look, fov]；hk = 停的那段走了几成（推近 / 再绕一点）
func _front(hk: float) -> Array:
	var c := player.center()
	var yaw := deg_to_rad((float(_cp["yaw"]) + float(_cp["drift"]) * hk) * _side)
	var dir := (face_dir * cos(yaw) + _right * sin(yaw)).normalized()
	var eye := c + dir * float(_cp["dist"]) * (1.0 - float(_cp["push"]) * hk) + Vector3.UP * float(_cp["up"])
	var look := c + Vector3.UP * float(_cp["look_up"])
	if focus != Vector3.INF and focus_k > 0.001:
		# 往传承特效那边偏：最多挪 FOCUS_MAX 米（人的脸和上半身始终留在画面里，只是多框进一点身后的东西）
		look += (focus - look).limit_length(FOCUS_MAX) * clampf(focus_k, 0.0, 1.0)
	var f := look - eye
	if f.length_squared() > 1e-4:
		var cr := f.normalized().cross(Vector3.UP).normalized()
		look += cr * f.length() * tan(deg_to_rad(float(_cp["shift"]) * _side))
	return [eye, look, float(_cp["fov"])]


## 跟随机位 [eye, look, fov]（camera_rig 自己算的那一份，混演出之前）
func _follow() -> Array:
	var cam := player.cam
	var e: Vector3 = cam.get("_eye")
	var b := cam.view_basis()
	var c := player.center()
	return [e, e + (-b.z) * maxf(e.distance_to(c), 2.0), float(cam.get("_fov"))]


## 绕着人转：a → b 按水平角度走短的那一边，半径、高度各自插值（不从人身上穿过去）
static func _orbit(c: Vector3, a: Vector3, b: Vector3, u: float) -> Vector3:
	var pa := a - c
	var pb := b - c
	var ra := Vector2(pa.x, pa.z).length()
	var rb := Vector2(pb.x, pb.z).length()
	var aa := atan2(pa.x, pa.z)
	var ab := atan2(pb.x, pb.z)
	var ang := aa + wrapf(ab - aa, -PI, PI) * u
	var r := lerpf(ra, rb, u)
	return c + Vector3(sin(ang) * r, lerpf(pa.y, pb.y, u), cos(ang) * r)


static func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## 从 c 往机位看过去，第一处挡住的东西在几成的地方（1 = 一路没挡）：物理射线（主城 / 试剑台的方块）+ 关卡实心盒子
func _clear(c: Vector3, eye: Vector3) -> float:
	var k := 1.0
	var vp := get_viewport()
	var w: World3D = vp.find_world_3d() if vp != null else null
	if w != null and w.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(c, eye)
		q.collide_with_areas = false
		q.exclude = [player.get_rid()]
		var hit := w.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			k = clampf(c.distance_to(hit["position"]) / maxf(c.distance_to(eye), 0.01), 0.0, 1.0)
	var sh := player.solid_hit(c, eye, 0.4, 0.5, 0.0)
	if sh != Vector3.INF:
		k = minf(k, clampf(c.distance_to(sh) / maxf(c.distance_to(eye), 0.01), 0.0, 1.0))
	return k


## 机位别进墙 / 进地：挡着就往人身上收；收到四成以下 = 摆不下（INF）
func _fit(eye: Vector3) -> Vector3:
	var c := player.center()
	var k := _clear(c, eye)
	if k < 0.4:
		return Vector3.INF
	var e := c + (eye - c) * (1.0 if k >= 0.999 else k * 0.86)
	if player.cam.floor_fn.is_valid():
		e.y = maxf(e.y, float(player.cam.floor_fn.call(e.x, e.z)) + 0.3)
	return e


func _cam_tick() -> void:
	var cam := player.cam
	if cam == null or not cam_ok:
		return
	var c := player.center()
	var hold := clampf((t - T_IN) / maxf(_t_out - T_IN, 0.01), 0.0, 1.0)
	var eye: Vector3
	var look: Vector3
	var fov: float
	var roll := 0.0
	var fr := _front(hold)
	match phase:
		0:
			var u := _ease(t / T_IN)
			var fo := _follow()
			eye = _orbit(c, fo[0], fr[0], u)
			look = (fo[1] as Vector3).lerp(fr[1], u)
			fov = lerpf(float(fo[2]), float(fr[2]), u)
			roll = deg_to_rad(float(_cp["roll"])) * u * _side
		1:
			eye = fr[0]
			look = fr[1]
			fov = fr[2]
			roll = deg_to_rad(float(_cp["roll"])) * _side
		_:
			var u2 := _ease((t - _t_out) / T_OUT)
			var fo2 := _follow()
			var src: Array = _out_from if not _out_from.is_empty() else fr
			eye = _orbit(c, src[0], fo2[0], u2)
			look = (src[1] as Vector3).lerp(fo2[1], u2)
			fov = lerpf(float(src[2]), float(fo2[2]), u2)
			roll = deg_to_rad(float(_cp["roll"])) * (1.0 - u2) * _side
	var fe := _fit(eye)
	if fe == Vector3.INF:
		fe = _last_eye
	if fe == Vector3.INF:
		return
	_last_eye = fe
	_min_d = minf(_min_d, fe.distance_to(c))
	if phase == 1:
		dbg["front_d"] = snappedf(fe.distance_to(c), 0.01)
	cam.cine_xf = AwakenCine._xf(fe, look, roll)
	cam.cine_fov = fov
	cam.cine_k = 1.0
	_cam_own = true


# ---------- 题字 ----------

func _build_title() -> void:
	_vs = get_viewport().get_visible_rect().size
	var n := maxi(title.length(), 1)
	_fs = clampf(_vs.y * minf(0.19, 0.62 / float(n)), 56.0, 230.0)
	var step := _fs * 0.96
	var cx := _vs.x - maxf(_vs.x * 0.165, _fs * 1.25)
	var top := _vs.y * 0.12
	_layer = CanvasLayer.new()
	_layer.layer = 29          # 压在 HUD 上面、觉醒漫画帧（30）下面
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	# 上下电影黑边（只在有特写机位时）
	if cam_ok:
		for k in 2:
			var b := ColorRect.new()
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.color = Color(0.0, 0.0, 0.0, 0.92)
			b.size = Vector2(_vs.x + 4.0, _vs.y * BAR)
			b.position = Vector2(-2.0, -_vs.y * BAR if k == 0 else _vs.y)
			_layer.add_child(b)
			_layer.move_child(b, 0)      # 压在题字下面
			_bars.append(b)
	# 一笔浓墨
	_swash = ColorRect.new()
	_swash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swash.position = Vector2(cx - _fs * 0.9, top - _fs * 0.32)
	_swash.size = Vector2(_fs * 1.8, step * float(n) + _fs * 0.8)
	_swash_m = ShaderMaterial.new()
	_swash_m.shader = SH_SWASH
	_swash_m.set_shader_parameter("noise_tex", NOISE)
	_swash_m.set_shader_parameter("rim", col)
	_swash_m.set_shader_parameter("seed", _rng.randf() * 7.0)
	_swash_m.set_shader_parameter("aspect", _swash.size.x / maxf(_swash.size.y, 1.0))
	_swash_m.set_shader_parameter("reveal", 0.0)
	_swash_m.set_shader_parameter("vanish", 0.0)
	_swash.material = _swash_m
	_root.add_child(_swash)
	# 墨溅
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	_root.add_child(_fx)
	# 大字：一个字一个 Label（字白、描边黑，着色器按它上色 / 写出来）
	var font := UiStyle.brush()
	var wstep := minf(0.17, 0.72 / float(n))
	for i in n:
		var l := Label.new()
		l.text = title.substr(i, 1)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", int(_fs))
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", maxi(int(_fs * 0.08), 4))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(_fs * 1.3, _fs * 1.12)
		l.position = Vector2(cx - l.size.x * 0.5, top + step * float(i) - _fs * 0.08)
		l.pivot_offset = l.size * 0.5
		var m := ShaderMaterial.new()
		m.shader = SH_WRITE
		m.set_shader_parameter("noise_tex", NOISE)
		m.set_shader_parameter("fill_top", PAPER)
		m.set_shader_parameter("fill_bot", col.lerp(PAPER, 0.12))
		m.set_shader_parameter("line_col", INK)
		m.set_shader_parameter("box", l.size)
		m.set_shader_parameter("reveal", 0.0)
		m.set_shader_parameter("vanish", 0.0)
		m.set_shader_parameter("glint", -1.0)
		m.set_shader_parameter("seed", float(i) * 1.73 + _rng.randf())
		l.material = m
		l.visible = false
		_root.add_child(l)
		_chars.append([l, m, 0.26 + wstep * float(i), false])
	# 朱印「传承」
	var sn := maxi(sub.length(), 1)
	_seal_fs = clampf(_fs * 0.31, 24.0, 68.0)
	_seal = Control.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.size = Vector2(_seal_fs * 1.36, _seal_fs * (1.08 * float(sn) + 0.34))
	_seal.position = Vector2(cx + _fs * 0.72, top + _fs * 0.0)
	_seal.pivot_offset = _seal.size * 0.5
	_seal.rotation = deg_to_rad(-3.0)
	_seal.visible = false
	_seal.draw.connect(_draw_seal)
	_root.add_child(_seal)
	# 金粉（加色）
	_dust = Control.new()
	_dust.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var am := CanvasItemMaterial.new()
	am.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_dust.material = am
	_dust.draw.connect(_draw_dust)
	_root.add_child(_dust)


func _title_tick(dt: float) -> void:
	if _root == null:
		return
	# 上下黑边：进镜滑进来、出镜滑走
	if not _bars.is_empty():
		var bk := _ease(t / T_IN) * (1.0 - _ease((t - _t_out) / T_OUT))
		var bh := _vs.y * BAR
		(_bars[0] as Control).position.y = -bh + bh * bk
		(_bars[1] as Control).position.y = _vs.y - bh * bk
	# 墨：0.04 秒起笔，0.24 秒刷到底
	_swash_m.set_shader_parameter("reveal", _ease((t - 0.04) / 0.24) * 1.0)
	# 朱印：先盖章（从大落到原大，落下那一下溅一点墨）
	if t >= _t_seal:
		_seal.visible = true
		var ks := clampf((t - _t_seal) / 0.12, 0.0, 1.0)
		var e := 1.0 - (1.0 - ks) * (1.0 - ks)
		_seal.scale = Vector2.ONE * lerpf(1.75, 1.0, e)
		_seal.modulate.a = clampf(ks * 1.6, 0.0, 1.0)
		if ks >= 1.0 and not _seal_hit:
			_seal_hit = true
			_splash(_seal.position + _seal.size * 0.5, _seal_fs * 1.1, 6, 3, SEAL.darkened(0.3))
			Sfx.play("punch_heavy", -12.0, 0.75)
	# 大字：逐字写出（笔锋从上往下 + 落笔墨溅 + 一道亮光扫过）
	for e2: Array in _chars:
		var l: Label = e2[0]
		var m: ShaderMaterial = e2[1]
		var t0 := float(e2[2])
		if t < t0:
			continue
		l.visible = true
		var kw := clampf((t - t0) / 0.2, 0.0, 1.0)
		m.set_shader_parameter("reveal", 1.0 - pow(1.0 - kw, 1.6))
		l.scale = Vector2.ONE * lerpf(1.18, 1.0, 1.0 - (1.0 - kw) * (1.0 - kw))
		var g := (t - t0 - 0.2) / 0.24
		m.set_shader_parameter("glint", g * 1.4 - 0.1 if g >= 0.0 and g <= 1.0 else -1.0)
		if kw >= 1.0 and not bool(e2[3]):
			e2[3] = true
			_splash(l.position + l.size * Vector2(0.5, 0.55), _fs, 12 if Vfx.lite else 18, 5, INK)
			Sfx.play("whoosh_fist", -10.0, 1.45 + _rng.randf() * 0.15)
	# 离场：字和墨化开、整块往上飘一点
	if t >= _t_out:
		var v := clampf((t - _t_out) / (T_OUT * 0.85), 0.0, 1.0)
		for e3: Array in _chars:
			(e3[1] as ShaderMaterial).set_shader_parameter("vanish", v)
		_swash_m.set_shader_parameter("vanish", v)
		_seal.modulate.a = 1.0 - v
		for e4: Array in _chars:
			(e4[0] as Control).modulate.a = 1.0 - v * v      # 化开的同时整体淡掉（别只剩一地墨点）
		_swash.modulate.a = 1.0 - v * v
		_root.position.y = -v * _fs * 0.12
	# 金粉：墨刷出来以后一直往上飘，离场时停发
	_mote_t -= dt
	if t > 0.22 and t < _t_out and _mote_t <= 0.0:
		_mote_t = 0.05 if not Vfx.lite else 0.09
		var r: Rect2 = Rect2(_swash.position, _swash.size)
		_motes.append({"p": Vector2(_rng.randf_range(r.position.x + r.size.x * 0.12, r.end.x - r.size.x * 0.12), _rng.randf_range(r.position.y + r.size.y * 0.25, r.end.y)),
			"v": Vector2(_rng.randf_range(-14.0, 14.0), -_rng.randf_range(40.0, 95.0)), "r": _rng.randf_range(1.2, 3.0) * _fs / 170.0,
			"life": _rng.randf_range(0.7, 1.3), "age": 0.0, "ph": _rng.randf() * TAU})
	for mo: Dictionary in _motes:
		mo["age"] = float(mo["age"]) + dt
		mo["p"] = (mo["p"] as Vector2) + (mo["v"] as Vector2) * dt
	_motes = _motes.filter(func(x: Dictionary) -> bool: return float(x["age"]) < float(x["life"]))
	for s: Dictionary in _splats:
		s["age"] = float(s["age"]) + dt
		s["v"] = (s["v"] as Vector2) * exp(-dt * 7.5)
		s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * dt
	_splats = _splats.filter(func(x: Dictionary) -> bool: return float(x["age"]) < float(x["life"]))
	_fx.queue_redraw()
	_dust.queue_redraw()


## 落笔墨溅：n 点墨 + gold_n 点金，从 at 往外甩（r = 字号量级）
func _splash(at: Vector2, r: float, n: int, gold_n: int, ink: Color) -> void:
	for k in n + gold_n:
		var a := _rng.randf() * TAU
		var d := Vector2(cos(a), sin(a))
		var gold := k >= n
		_splats.append({"p": at + d * r * _rng.randf_range(0.18, 0.5), "v": d * _rng.randf_range(160.0, 560.0) * r / 170.0,
			"r": _rng.randf_range(2.0, 7.5) * r / 170.0 * (0.6 if gold else 1.0), "life": _rng.randf_range(0.28, 0.55),
			"age": 0.0, "c": col.lightened(0.35) if gold else ink})


func _draw_fx() -> void:
	for s: Dictionary in _splats:
		var a := 1.0 - float(s["age"]) / float(s["life"])
		var c: Color = s["c"]
		var p: Vector2 = s["p"]
		var r := float(s["r"]) * (1.0 + 0.4 * (1.0 - a))
		_fx.draw_circle(p, r, Color(c, 0.9 * a), true, -1.0, true)
		_fx.draw_circle(p - (s["v"] as Vector2) * 0.018, r * 0.6, Color(c, 0.6 * a), true, -1.0, true)


func _draw_dust() -> void:
	for mo: Dictionary in _motes:
		var u := float(mo["age"]) / float(mo["life"])
		var a := sin(u * PI) * (0.55 + 0.45 * sin(float(mo["age"]) * 9.0 + float(mo["ph"])))
		var r := float(mo["r"])
		_dust.draw_circle(mo["p"], r * 2.2, Color(col, 0.18 * a), true, -1.0, true)
		_dust.draw_circle(mo["p"], r, Color(col.lightened(0.45), 0.85 * a), true, -1.0, true)


## 朱印：朱砂方块、里面一圈细白边、小字竖排（阴文：字是纸色）
func _draw_seal() -> void:
	var sz := _seal.size
	_seal.draw_rect(Rect2(Vector2.ZERO, sz), SEAL, true)
	var ins := maxf(_seal_fs * 0.08, 2.0)
	_seal.draw_rect(Rect2(Vector2(ins, ins), sz - Vector2(ins, ins) * 2.0), Color(PAPER, 0.85), false, maxf(_seal_fs * 0.045, 1.5))
	var font := UiStyle.brush()
	var fsz := int(_seal_fs)
	for i in sub.length():
		var ch := sub.substr(i, 1)
		var ts := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		var y := _seal_fs * (0.17 + 1.08 * float(i)) + _seal_fs * 0.86
		_seal.draw_string(font, Vector2((sz.x - ts.x) * 0.5, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(PAPER, 0.96))


# ---------- 预热（kit 的 warm 里调；holder = 预热用的临时节点，跟着它一起撤）----------

## 两个着色器 + 加色混合的画布材质 + 题字用到的大号毛笔字形（按现在的画面高度算字号）各画一遍
static func warm(holder: Node, titles: Array = []) -> void:
	if holder == null or not holder.is_inside_tree():
		return
	var vs := holder.get_viewport().get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 1
	holder.add_child(layer)
	var r := ColorRect.new()
	r.size = Vector2(24, 48)
	r.position = Vector2(2, 2)
	var sm := ShaderMaterial.new()
	sm.shader = SH_SWASH
	sm.set_shader_parameter("noise_tex", NOISE)
	sm.set_shader_parameter("ink_a", 0.02)
	r.material = sm
	layer.add_child(r)
	var font := UiStyle.brush()
	var list: Array = titles.duplicate()
	if list.is_empty():
		list = ["传承"]
	for i in list.size():
		var tx := str(list[i])
		var n := maxi(tx.length(), 1)
		var fs := clampf(vs.y * minf(0.19, 0.62 / float(n)), 56.0, 230.0)
		var l := Label.new()
		l.text = tx
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", int(fs))
		l.add_theme_constant_override("outline_size", maxi(int(fs * 0.08), 4))
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.position = Vector2(4 + 30 * i, 4)
		l.modulate.a = 0.02
		var wm := ShaderMaterial.new()
		wm.shader = SH_WRITE
		wm.set_shader_parameter("noise_tex", NOISE)
		l.material = wm
		layer.add_child(l)
	var seal := Label.new()
	seal.text = "传承"
	seal.add_theme_font_override("font", font)
	seal.add_theme_font_size_override("font_size", int(clampf(clampf(vs.y * 0.19, 56.0, 230.0) * 0.28, 24.0, 64.0)))
	seal.modulate.a = 0.02
	layer.add_child(seal)
	var d := ColorRect.new()
	d.size = Vector2(8, 8)
	d.color = Color(1, 1, 1, 0.01)
	var am := CanvasItemMaterial.new()
	am.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	d.material = am
	layer.add_child(d)
