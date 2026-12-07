extends Node3D
## 上古传承「雷神宙斯」的裂隙（2026-12-07 第二版外观；方向 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）：雷矛飞过的路上被撕开的空间，稍后闭合。
## 只管样子，闭合的判定在 kit。
## 画法（不读屏）：沿线每 6 米左右一段。每段是一张绕飞行线对着镜头立着的光片（lzn_light 的 kind 5）——
##   先是一道白热的细缝顺着飞行方向划过去 → 张开成一条近黑的口子：两片唇是过曝的白热细线（各走各的锯齿、微微起伏），
##   唇外一层柔光 + 一小条光谱色散（左唇红橙、右唇青紫），口子深处有一点被吸进去的冷光丝；开着的时候唇边偶尔往外窜一道细电。
##   合拢 = 两片唇「啪」地并成一条白线（白线亮一下再熄）+ 一个朝着镜头的小光液环 + 横向镜头光斑一闪 + 项目现成的空间波动 + 几颗细火花。
## 用法（接口和第一版一样）：
##   var t := LzTear.make(Vfx.root, from, to, aw, {"gap": 6.0, "width": 0.6, "on_closed": cb})
##   t.open_seq(speed)            # 从 from 往 to 按 speed 米 / 秒依次撕开（跟在雷矛后面：传雷矛的飞行速度；≤ 0 = 一起开）
##   t.close_seq(delay, step)     # delay 秒后从 from 往 to 依次闭合，每段隔 step 秒（缺省 0.045；0 = 一起合）
##   每一段闭合的那一帧：信号 closed(seg_center) + opts.on_closed 回调（收一个参数 = 这段的中心）—— 判定挂这里。全部合完：信号 ended，节点自己删。
##   opts：gap（每几米一段）· width（裂口最宽处，米）· on_closed · life（保险：这么久还没人叫它合就自己合，缺省 5 秒）
##        · speed（> 0 = make 完直接 open_seq）· hold（≥ 0 = 开完以后自动 close_seq(hold)）
##   读：seg_count() · seg_centers() · seg_len · is_open()
## 时间走战斗时钟（定帧时一起冻住）。着色器只用 lzn_light。故意不写 class_name。

const Sp := preload("res://scripts/inherit/leishen_zeus/lz_spear.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/leishen_zeus/lz_tear.gd"
const OPEN_SEC := 0.09
const SHUT_SEC := 0.06
const LINE_SEC := 0.1

enum T { WAIT, OPENING, OPEN, SHUTTING, LINE, DONE }

signal closed(center: Vector3)
signal ended

var aw := false
var seg_len := 4.5

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _dir := Vector3.FORWARD
var _len := 0.0
var _gap := 6.0
var _width := 0.6
var _segs: Array = []
var _clock := 0.0
var _age := 0.0
var _opened := false
var _closing := false
var _on_closed := Callable()
var _life := 5.0
var _hold := -1.0
var _last_open := 0.0
var _arc_t := 0.1
var _dead := false


static func make(parent: Node, from: Vector3, to: Vector3, aw_on := false, opts := {}) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree() or from.distance_to(to) < 0.5:
		return null
	var me: Node3D = (load(PATH) as GDScript).new()
	me.set("aw", aw_on)
	me.add_to_group(Sp.GROUP)
	parent.add_child(me)
	me.call("_setup", from, to, opts)
	return me


static func tear_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("tear", aw_on, {"shape": 2, "kind": 5, "glow_k": 0.95, "fringe": 0.9, "shade": 0.42, "flow": 0.28, "noise_scale": 1.0})


func _setup(from: Vector3, to: Vector3, opts: Dictionary) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_from = from
	_to = to
	_len = from.distance_to(to)
	_dir = (to - from) / _len
	_gap = maxf(float(opts.get("gap", 6.0)), 1.5)
	_width = float(opts.get("width", 0.6))
	_life = float(opts.get("life", 5.0))
	_hold = float(opts.get("hold", -1.0))
	var cb: Variant = opts.get("on_closed", null)
	if cb is Callable:
		_on_closed = cb
	var mat := tear_mat(aw)
	var n := maxi(int(round(_len / _gap)), 1)
	var slot := _len / float(n)
	seg_len = slot * 0.76
	for i in n:
		var s0 := slot * (float(i) + 0.12 + randf_range(-0.04, 0.04))
		var ln := slot * randf_range(0.7, 0.8)
		if s0 + ln > _len:
			ln = _len - s0
		var mi := Sp._mi(Sp.quad(), mat, self)
		mi.visible = false
		mi.extra_cull_margin = 2.0
		mi.set_instance_shader_parameter("seed", randf() * 9.0)
		mi.set_instance_shader_parameter("open", 0.0)
		_segs.append({"mi": mi, "a": _from + _dir * s0, "ln": ln, "s0": s0, "w": _width * randf_range(0.85, 1.18),
			"st": T.WAIT, "t": 0.0, "open_at": -1.0, "close_at": -1.0, "ph": randf() * TAU, "side": Vector3.RIGHT})
	var sp := float(opts.get("speed", 0.0))
	if sp > 0.0:
		open_seq(sp)


func seg_count() -> int:
	return _segs.size()


func seg_centers() -> Array:
	var out: Array = []
	for s: Dictionary in _segs:
		out.append((s["a"] as Vector3) + _dir * float(s["ln"]) * 0.5)
	return out


func is_open() -> bool:
	return _opened and not _closing and not _dead


func open_seq(speed := 90.0) -> void:
	if _dead or _opened:
		return
	_opened = true
	_last_open = 0.0
	for s: Dictionary in _segs:
		s["open_at"] = _clock + (float(s["s0"]) / speed if speed > 0.0 else 0.0)
		_last_open = maxf(_last_open, float(s["open_at"]) + OPEN_SEC)


func close_seq(delay := 0.0, step := 0.045) -> void:
	if _dead or _closing:
		return
	if not _opened:
		open_seq(0.0)
	_closing = true
	var i := 0
	for s: Dictionary in _segs:
		s["close_at"] = maxf(_clock + delay + step * float(i), float(s["open_at"]) + OPEN_SEC)
		i += 1


func _cam() -> Vector3:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position if c != null else _from + Vector3(0, 3, 8)


## 把一段摆好：绕飞行线对着镜头立着；kz = 沿长度画出来几成（从近端长出去）。光片的全宽 = 口子最宽处 × 2（唇外留一半给辉光和色散）
func _place(s: Dictionary, cam: Vector3, kz: float, open: float, fade: float) -> void:
	var a: Vector3 = s["a"]
	var ln := float(s["ln"])
	var mid := a + _dir * ln * 0.5
	var v := cam - mid
	var dist := v.length()
	var nrm := v - _dir * v.dot(_dir)
	if nrm.length_squared() < 1e-4:
		nrm = Vector3.UP - _dir * _dir.y
	nrm = nrm.normalized()
	var side := _dir.cross(nrm).normalized()
	s["side"] = side
	var far := clampf(dist / 13.0, 1.0, 2.4)
	var full_w := float(s["w"]) * 2.0 * far
	var now := maxf(ln * kz, 0.02)
	var mi := s["mi"] as MeshInstance3D
	mi.global_transform = Transform3D(Basis(side * full_w, _dir * now, nrm), a + _dir * now * 0.5)
	mi.set_instance_shader_parameter("open", open)
	mi.set_instance_shader_parameter("fade", fade)


func _shut_fx(s: Dictionary, cam: Vector3) -> void:
	var c: Vector3 = (s["a"] as Vector3) + _dir * float(s["ln"]) * 0.5
	var far := clampf(cam.distance_to(c) / 13.0, 1.0, 2.2)
	var k := far * clampf(_width / 0.6, 0.7, 2.5)
	if Sp._root_ok() and (not Vfx.lite or int(float(s["s0"]) / _gap) % 2 == 0):
		var to_cam := (cam - c).normalized()
		Sp.light_ring(Vfx.root, c, to_cam, 0.1 * k, 0.62 * k, aw, 0.24, 0.95)
		Sp.flare(Vfx.root, c, 3.4 * k, aw, 0.85, 0.13)
		Vfx.space_ring(c, 0.75 * k, P.glow(aw), 0.28, 0.04)
		if not Vfx.lite:
			Sp.sparks(Vfx.root, c, (s["side"] as Vector3) * (1.0 if randf() < 0.5 else -1.0) + Vector3.UP * 0.4, 5, aw, 4.5, 80.0, 0.45)


func _process(dt: float) -> void:
	if _dead:
		return
	var cdt := Combat.cdt(dt)
	dt = minf(dt, 0.05)
	_clock += cdt
	_age += dt
	_life -= cdt
	if not _closing:
		if _hold >= 0.0 and _opened and _clock >= _last_open:
			close_seq(_hold)
		elif _life <= 0.0:
			close_seq(0.0, 0.02)
	var cam := _cam()
	var alive := 0
	var open_list: Array = []
	for s: Dictionary in _segs:
		var st := int(s["st"])
		var mi := s["mi"] as MeshInstance3D
		if st == T.DONE:
			continue
		alive += 1
		match st:
			T.WAIT:
				if float(s["open_at"]) >= 0.0 and _clock >= float(s["open_at"]):
					s["st"] = T.OPENING
					s["t"] = 0.0
					mi.visible = true
					_place(s, cam, 0.05, 0.0, 1.4)
			T.OPENING:
				s["t"] = float(s["t"]) + cdt
				var u := clampf(float(s["t"]) / OPEN_SEC, 0.0, 1.0)
				# 前四成：一道白热细缝划到头；后六成：张开（过冲一点再落定）
				var kz := clampf(u / 0.4, 0.05, 1.0)
				var ou := clampf((u - 0.3) / 0.7, 0.0, 1.0)
				var open := (1.0 - pow(1.0 - ou, 3.0)) * (1.0 + 0.3 * sin(ou * PI))
				_place(s, cam, kz, open, lerpf(1.5, 1.0, ou))
				if u >= 1.0:
					s["st"] = T.OPEN
					s["t"] = 0.0
			T.OPEN:
				s["t"] = float(s["t"]) + dt
				var ph := float(s["ph"])
				var breathe := 1.0 + 0.07 * sin(_age * 6.3 + ph) + 0.04 * sin(_age * 17.0 + ph * 2.3)
				_place(s, cam, 1.0, breathe, 1.0)
				open_list.append(s)
				if float(s["close_at"]) >= 0.0 and _clock >= float(s["close_at"]):
					s["st"] = T.SHUTTING
					s["t"] = 0.0
			T.SHUTTING:
				s["t"] = float(s["t"]) + cdt
				var u2 := clampf(float(s["t"]) / SHUT_SEC, 0.0, 1.0)
				_place(s, cam, 1.0, (1.0 - u2) * (1.0 - u2), 1.0 + 0.5 * u2)
				if u2 >= 1.0:
					s["st"] = T.LINE
					s["t"] = 0.0
					# 合上的那一帧：只剩一道白线
					_place(s, cam, 1.06, 0.0, 1.9)
					_shut_fx(s, cam)
					var c: Vector3 = (s["a"] as Vector3) + _dir * float(s["ln"]) * 0.5
					closed.emit(c)
					if _on_closed.is_valid():
						_on_closed.call(c)
			T.LINE:
				s["t"] = float(s["t"]) + cdt
				var u3 := clampf(float(s["t"]) / LINE_SEC, 0.0, 1.0)
				_place(s, cam, lerpf(1.06, 0.7, u3), 0.0, 1.9 * (1.0 - u3) * (1.0 - u3))
				if u3 >= 1.0:
					s["st"] = T.DONE
					mi.visible = false
	# 裂口边上往外窜的小电（开着的时候）
	if not open_list.is_empty() and not Vfx.lite:
		_arc_t -= dt
		if _arc_t <= 0.0:
			_arc_t = randf_range(0.1, 0.24)
			var s2: Dictionary = open_list[randi() % open_list.size()]
			var p := (s2["a"] as Vector3) + _dir * float(s2["ln"]) * randf_range(0.15, 0.85)
			var out := (s2["side"] as Vector3) * (1.0 if randf() < 0.5 else -1.0)
			var w := float(s2["w"])
			Sp.arc(self, p + out * w * 0.45, p + out * w * randf_range(1.1, 2.0) + _dir * randf_range(-0.5, 0.5), 0.014, aw, 0.1, 0.1, 1)
	if alive == 0 and _closing:
		_dead = true
		ended.emit()
		queue_free()


## 预热：裂口是 lzn_light 的 kind 5（另一个着色器变体）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var mi := Sp._mi(Sp.quad(), tear_mat(false), null)
	mi.scale = Vector3(0.1, 0.3, 1.0)
	out.append(mi)
	return out
