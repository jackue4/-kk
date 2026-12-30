extends Control
## 「晴空漫画」目标牌（2026-12-08 用户：「血条不要做在屏幕上了，做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」）。
## 只跟一个目标：最近一次被我打中（Vfx.damage_number → note）或正在近战 / 空战锁定（hud.gd → hold）的那个。
## 画在屏幕层（字和边才清楚），位置每帧按目标头顶投影到屏幕上，看起来挂在目标身边、随远近缩放：
##   · 2026-12-17 负责人参考图换成和 Boss 条同款（slim_bar：胶囊、深色细描边）：「Lv.N 名字」粗斜体白字墨边，右上角百分比；
##     红 → 橙细条，掉血后一截浅色慢慢收；有架势的目标下面再一根缩进的细黄条；
##   · 目标身体四角一副白色取景角（墨描边），每挨一下弹一下、牌子抖一下；
##   · 打死：条清空、取景角往里收、淡出。
## 每种敌人原来头顶的红色 3D 条（QuadMesh）不再显示（各自脚本里 layers = 0），队友的保留。
## 故意不写 class_name：const TargetTag := preload("res://scripts/vivid/target_tag.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const BAR_A := Color("e8323c")
const BAR_B := Color("ff8f2e")

const HOLD := 4.0            # 最后一下之后挂多久
const FADE := 0.3
const GROUPS: Array[String] = ["swordsmen", "air_foes", "enemies", "remote_players"]

# ---- 全局：谁是当前目标（Vfx.damage_number 里调 note；静态的，不依赖 HUD 在不在）
static var _ref: WeakRef = null
static var _hit_t := -100.0
static var _hits := 0


static func now() -> float:
	return Time.get_ticks_msec() * 0.001


## 一次伤害飘字：找出挨打的是谁。o["key"] = 目标的 instance_id（raid_mob / 联机木偶带着）；没有就按飘字位置找最近的敌人
static func note(pos: Vector3, o: Dictionary) -> void:
	if str(o.get("src", "")) == "ally":
		return              # AI 道友 / 别人打的，不抢我的目标
	var n: Node3D = null
	if o.has("key"):
		var obj := instance_from_id(int(o["key"]))
		if obj is Node3D and is_instance_valid(obj):
			n = obj
	if n == null:
		n = _nearest(pos)
	if n == null:
		return
	_ref = weakref(n)
	_hit_t = now()
	_hits += 1


## 正在锁着打的目标（近战 / 空战）：一直挂着，不算新的一下（不抖）
static func hold(n: Node3D) -> void:
	if n == null or not is_instance_valid(n):
		return
	_ref = weakref(n)
	_hit_t = maxf(_hit_t, now() - 0.05)


static func _nearest(pos: Vector3) -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var best: Node3D = null
	var bd := 3.2
	for g: String in GROUPS:
		for c: Node in tree.get_nodes_in_group(g):
			var n := c as Node3D
			if n == null or not n.is_inside_tree() or _ratio(n) < 0.0:
				continue
			var d := _mid(n).distance_to(pos)
			if d < bd:
				bd = d
				best = n
	return best


## 气血比例；拿不到返回 -1（不是能挂牌的目标）
static func _ratio(n: Node) -> float:
	if n.has_meta("top_bar"):
		return -1.0      # 2026-12-16 血条已经在屏幕顶上了（raid_kit/rk_elite_bar.gd），身边不再挂一块
	if _has0(n, &"hp_ratio"):
		return float(n.call("hp_ratio"))
	var hp: Variant = n.get("hp")
	var mx: Variant = n.get("hp_max") if n.get("hp_max") != null else n.get("max_hp")      # 木桩叫 max_hp
	if (hp is float or hp is int) and (mx is float or mx is int) and float(mx) > 0.0:
		return float(hp) / float(mx)
	return -1.0


## 有没有这个不带参数的方法。按脚本记住，不再每帧查方法表
static var _known := {}


static func _has0(n: Node, m: StringName) -> bool:
	var sc: Variant = n.get_script()
	if sc == null:
		return n.has_method(m) and n.get_method_argument_count(m) == 0
	var of: Dictionary = _known.get_or_add((sc as Script).get_instance_id(), {})
	var v: Variant = of.get(m)
	if v == null:
		v = n.has_method(m) and n.get_method_argument_count(m) == 0
		of[m] = v
	return v


static func _mid(n: Node3D) -> Vector3:
	if _has0(n, &"center"):
		return n.call("center")
	if _has0(n, &"aim_point"):
		return n.call("aim_point")
	return n.global_position + Vector3(0.0, 1.0, 0.0)


static func _top(n: Node3D) -> Vector3:
	if _has0(n, &"top_y"):
		return n.global_position + Vector3(0.0, float(n.call("top_y")) + 0.15, 0.0)
	var m := _mid(n)
	return m + Vector3(0.0, maxf(m.y - n.global_position.y, 0.6) + 0.25, 0.0)


# ---- 画面
var _a := 0.0                # 整体不透明度
var _k := 1.0                # 显示的血
var _lag := 1.0              # 白色残影
var _lag_hold := 0.0
var _seen_hits := 0
var _shake := 0.0
var _pop := 0.0              # 取景角弹一下
var _dead_t := -1.0
var _cur: Node3D = null
var _name := ""
var _lv := -1
var _boss := false
var _pst := -1.0
var _top_s := Vector2.ZERO    # 头顶的屏幕位置
var _foot_s := Vector2.ZERO
var _sc := 1.0
var _own_tag: Label3D = null  # 目标头顶自己挂的名字（Label3D _tag）：牌子显示时把它的渲染层关掉（layers = 0），免得两行名字；
var _idle_t := 0.0            # 牌子收着时攒下的秒数
var _own_layers := 1          # 关之前的层，牌子收起 / 换目标时还回去。不碰 visible —— 联机木偶每帧自己写 visible，会打架
var _ft: Font
var _fb: Font


func _exit_tree() -> void:
	_release_tag()


func _release_tag() -> void:
	if _own_tag != null and is_instance_valid(_own_tag):
		_own_tag.layers = _own_layers
	_own_tag = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ft = VK.title()
	_fb = VK.body()


func _process(dt: float) -> void:
	# 牌子收着、也没人刚挨打：只隔几帧跟一下血量，一打中当帧就接上
	if _a <= 0.0 and not visible and now() - _hit_t >= HOLD:
		_idle_t += dt
		if _idle_t < 0.06:
			return
		dt = _idle_t
	_idle_t = 0.0
	var n: Node3D = null
	if _ref != null:
		n = _ref.get_ref() as Node3D
	if n != null and (not is_instance_valid(n) or not n.is_inside_tree()):
		n = null
	if n != _cur:
		_release_tag()
		_cur = n
		_dead_t = -1.0
		if n != null:
			var r0 := clampf(_ratio(n), 0.0, 1.0)
			_k = r0
			_lag = r0
			_seen_hits = _hits
			_pop = 1.0
			_name = str(n.get("display_name")) if n.get("display_name") != null else ""
			var lv: Variant = n.get("lv")
			_lv = int(lv) if (lv is int or lv is float) else -1
			_boss = bool(n.get("boss")) if n.get("boss") != null else false
	var want := false
	var cam := get_viewport().get_camera_3d()
	if _cur != null and cam != null:
		var r := _ratio(_cur)
		if r >= 0.0:
			r = clampf(r, 0.0, 1.0)
			if r <= 0.0 and _dead_t < 0.0:
				_dead_t = now()
			if r > 0.0:
				_dead_t = -1.0
			var alive_ok := _dead_t < 0.0 or now() - _dead_t < 0.55
			want = alive_ok and now() - _hit_t < HOLD
			# 新挨了一下：牌子抖、取景角弹
			if _hits != _seen_hits:
				_seen_hits = _hits
				_shake = 1.0
				_pop = 1.0
			if r < _k:
				_lag = maxf(_lag, _k)
				_lag_hold = 0.28
			_k = r
			if _lag_hold > 0.0:
				_lag_hold -= dt
			else:
				_lag = move_toward(_lag, _k, dt * 0.9)
			_lag = maxf(_lag, _k)
			var tg: Variant = _cur.get("_tag")
			if _own_tag == null and tg is Label3D and is_instance_valid(tg):
				_own_tag = tg
				_own_layers = _own_tag.layers if _own_tag.layers != 0 else 1
				_own_tag.layers = 0
				if _name == "" or _name == "<null>":
					_name = _own_tag.text.split("\n")[0]
			_pst = float(_cur.call("posture_ratio")) if _has0(_cur, &"posture_ratio") else -1.0
			# 取景框按身体中心（center / aim_point）的水平位置算：有的怪模型挂在子节点上会偏离根节点（扑击、击退时更明显）
			var mid := _mid(_cur)
			var top := _top(_cur)
			top = Vector3(mid.x, top.y, mid.z)
			var foot := Vector3(mid.x, minf(_cur.global_position.y, mid.y), mid.z)
			if cam.is_position_behind(top):
				want = false
			else:
				_top_s = cam.unproject_position(top)
				_foot_s = cam.unproject_position(foot)
				var d := cam.global_position.distance_to(top)
				_sc = clampf(remap(d, 5.0, 45.0, 1.12, 0.78), 0.78, 1.12)
	_a = move_toward(_a, 1.0 if want else 0.0, dt / (0.12 if want else FADE))
	_shake = maxf(_shake - dt / 0.16, 0.0)
	_pop = maxf(_pop - dt / 0.22, 0.0)
	if _a <= 0.0:
		_release_tag()
		if visible:
			visible = false
		return
	visible = true
	queue_redraw()


func _draw() -> void:
	if _a <= 0.0:
		return
	var s := _sc
	var a := _a
	var jit := Vector2(sin(now() * 90.0), cos(now() * 77.0)) * 3.0 * _shake
	# ---- 取景角：框住身体（头顶到脚），挨打时先张开再收回；死了往里收
	var h := absf(_foot_s.y - _top_s.y)
	var c := (_top_s + _foot_s) * 0.5
	var half := Vector2(clampf(h * 0.34, 26.0, 240.0), h * 0.5 + 6.0)
	if h <= 24.0:
		c = _top_s + Vector2(0.0, 14.0)      # 太远太小：不画角，牌子挨着头顶算
		half = Vector2(18.0, 14.0)
	else:
		var grow := 1.0 + 0.16 * _pop
		if _dead_t >= 0.0:
			grow *= lerpf(1.0, 0.7, clampf((now() - _dead_t) / 0.5, 0.0, 1.0))
		var hh := half * grow
		var L := clampf(h * 0.14, 10.0, 26.0) * s
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var p := c + Vector2(hh.x * sx, hh.y * sy)
				var pts := PackedVector2Array([p - Vector2(L * sx, 0.0), p, p - Vector2(0.0, L * sy)])
				draw_polyline(pts, Color(VK.INK, 0.75 * a), 6.0)
				draw_polyline(pts, Color(1, 1, 1, 0.95 * a), 3.0)
	# ---- 牌子：挂在取景框右上外侧（参考图三：条在目标身边；伤害数字从头顶往上飘，放头顶会撞上）；右边出屏就挂左边
	var W := (230.0 if _boss else 168.0) * s
	var H := maxf(roundf((10.0 if _boss else 8.0) * s), 6.0)
	var fs := int(round((20.0 if _boss else 17.0) * s))
	var vw := get_viewport_rect().size
	var left := c.x + half.x + 14.0 * s
	if left + W > vw.x - 12.0:
		left = c.x - half.x - 14.0 * s - W
	var top := clampf(c.y - half.y + 2.0 * s, 70.0, vw.y - 120.0)
	var bar := Rect2(Vector2(left, top + fs * 1.5 + 4.0 * s) + jit, Vector2(W, H))
	var pen := HudPen.Pen.new()
	# 名字行：「Lv.N 名字」粗斜体（同 Boss 条），右上百分比
	var name_y := bar.position.y - fs * 0.7 - 5.0 * s
	var nm := _name if _name != "<null>" else ""
	if _lv >= 0:
		nm = ("Lv.%d  %s" % [_lv, nm]).strip_edges()
	if nm != "":
		var nf := SlimBar.name_font()
		var nfs := VK.fit_fs(nf, nm, fs, W - 44.0 * s, 11)
		pen.text(nf, nm, bar.position.x + 2.0 * s, name_y, nfs, Color(1, 1, 1, a), 0, maxi(int(5.0 * s), 3), Color(VK.INK, a))
	var pct := "%d%%" % int(ceilf(_k * 100.0)) if _k > 0.0 else "0%"
	pen.text(SlimBar.num_font(), pct, bar.end.x, name_y, int(round(14.0 * s)), Color(1, 1, 1, 0.9 * a) if _k > 0.3 else Color(VK.YELLOW, a), 2,
			maxi(int(4.0 * s), 3), Color(VK.INK, a))
	SlimBar.paint(pen, bar, {"k": _k, "lag": _lag, "col": BAR_A, "col2": BAR_B, "tips": false, "alpha": a,
		"lag_col": Color(1.0, 0.93, 0.86, 0.9), "flash": _shake * 0.5})
	# 架势（有的话）：条下面一根缩进的细黄条
	if _pst > 0.02:
		var pr := Rect2(bar.position.x + W * 0.05, bar.end.y + 6.0 * s, W * 0.9, maxf(roundf(4.0 * s), 3.0))
		SlimBar.paint(pen, pr, {"k": clampf(_pst, 0.0, 1.0), "col": Color("ffc23c").lerp(VK.RED, smoothstep(0.6, 0.95, _pst)), "tips": false,
			"gloss": false, "edge_tick": false, "alpha": a})
	pen.flush(self)
