extends Control
## 「晴空漫画」目标牌（2026-12-08 用户：「血条不要做在屏幕上了，做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」）。
## 只跟一个目标：最近一次被我打中（Vfx.damage_number → note）或正在近战 / 空战锁定（hud.gd → hold）的那个。
## 画在屏幕层（字和边才清楚），位置每帧按目标头顶投影到屏幕上，看起来挂在目标身边、随远近缩放：
##   · 名字（得意黑白字墨边）+ 粉色 Lv 小签；
##   · 斜切分段血条：墨边、深底、粉色两段色填充、掉血后一截白色慢慢收、黄绿前沿，右上角百分比；
##   · 有架势的目标下面再一根细黄条；
##   · 目标身体四角一副白色取景角（墨描边），每挨一下弹一下、牌子抖一下；
##   · 打死：条清空、取景角往里收、淡出。
## 每种敌人原来头顶的红色 3D 条（QuadMesh）不再显示（各自脚本里 layers = 0），队友的保留。
## 故意不写 class_name：const TargetTag := preload("res://scripts/vivid/target_tag.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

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
	if n.has_method("hp_ratio") and n.get_method_argument_count("hp_ratio") == 0:
		return float(n.call("hp_ratio"))
	var hp: Variant = n.get("hp")
	var mx: Variant = n.get("hp_max") if n.get("hp_max") != null else n.get("max_hp")      # 木桩叫 max_hp
	if (hp is float or hp is int) and (mx is float or mx is int) and float(mx) > 0.0:
		return float(hp) / float(mx)
	return -1.0


static func _mid(n: Node3D) -> Vector3:
	if n.has_method("center") and n.get_method_argument_count("center") == 0:
		return n.call("center")
	if n.has_method("aim_point") and n.get_method_argument_count("aim_point") == 0:
		return n.call("aim_point")
	return n.global_position + Vector3(0.0, 1.0, 0.0)


static func _top(n: Node3D) -> Vector3:
	if n.has_method("top_y") and n.get_method_argument_count("top_y") == 0:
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
			_pst = float(_cur.call("posture_ratio")) if _cur.has_method("posture_ratio") and _cur.get_method_argument_count("posture_ratio") == 0 else -1.0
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
	var H := (19.0 if _boss else 15.0) * s
	var fs := int(round((20.0 if _boss else 17.0) * s))
	var vw := get_viewport_rect().size
	var left := c.x + half.x + 14.0 * s
	if left + W > vw.x - 12.0:
		left = c.x - half.x - 14.0 * s - W
	var top := clampf(c.y - half.y + 2.0 * s, 70.0, vw.y - 120.0)
	var bar := Rect2(Vector2(left, top + fs * 1.5 + 4.0 * s) + jit, Vector2(W, H))
	# 名字行
	var name_y := bar.position.y - fs * 0.75 - 4.0 * s
	var x := bar.position.x + H * VK.SKEW
	if _lv >= 0:
		var lv_s := "Lv.%d" % _lv
		var lfs := int(round(13.0 * s))
		var lw := VK.text_w(_ft, lv_s, lfs) + 12.0 * s
		var lr := Rect2(x, name_y - lfs * 0.62, lw, lfs * 1.24)
		VK.fill(self, VK.para(lr), Color(VK.PINK, a), false)
		VK.outline(self, VK.para(lr), Color(VK.INK, a), 1.5)
		VK.text(self, _ft, lv_s, lr.get_center().x, lr.get_center().y, lfs, Color(1, 1, 1, a), 1)
		x += lw + 6.0 * s
	if _name != "":
		var nfs := VK.fit_fs(_ft, _name, fs, bar.end.x - x - 40.0 * s, 11)
		VK.text(self, _ft, _name, x, name_y, nfs, Color(1, 1, 1, a), 0, maxi(int(5.0 * s), 3), Color(VK.INK, a))
	# 百分比（右上）
	var pct := "%d%%" % int(ceilf(_k * 100.0)) if _k > 0.0 else "0%"
	VK.text(self, _ft, pct, bar.end.x, name_y, int(round(14.0 * s)), Color(VK.LIME if _k > 0.3 else VK.YELLOW, a), 2, maxi(int(4.0 * s), 3), Color(VK.INK, a))
	# 条：墨色底座（往右下错一点 = 硬投影）→ 深色槽 → 白色残影 → 粉色填充 → 前沿黄绿 → 分格 → 墨边
	var poly := VK.para(bar)
	VK.fill(self, VK.shift(poly, Vector2(3.0, 3.0) * s), Color(VK.INK, 0.55 * a), false)
	VK.fill(self, poly, Color(0.07, 0.08, 0.13, 0.88 * a), false)
	if _lag > _k:
		VK.fill(self, _span(bar, _k, _lag), Color(1, 1, 1, 0.92 * a), false)
	if _k > 0.0:
		var fp := _span(bar, 0.0, _k)
		VK.fill_vgrad(self, fp, Color(VK.PINK.lightened(0.25), a), Color(VK.PINK_D, a))
		VK.fill(self, _span(Rect2(bar.position, Vector2(bar.size.x, bar.size.y * 0.32)), 0.0, _k), Color(1, 1, 1, 0.28 * a), false)
		var tip := _k * bar.size.x
		var tr := Rect2(bar.position.x + maxf(tip - 3.0 * s, 0.0), bar.position.y, 3.0 * s, bar.size.y)
		VK.fill(self, VK.para(tr), Color(VK.LIME, a), false)
	var segs := 10 if _boss else 8
	for i in range(1, segs):
		var f := float(i) / float(segs)
		var px := bar.position.x + bar.size.y * VK.SKEW + (bar.size.x - bar.size.y * VK.SKEW) * f
		draw_line(Vector2(px, bar.position.y + 1.0), Vector2(px - bar.size.y * VK.SKEW, bar.end.y - 1.0), Color(VK.INK, 0.55 * a), 1.5)
	VK.outline(self, poly, Color(VK.INK, a), 2.5)
	# 架势（有的话）：条下面一根细黄条
	if _pst > 0.02:
		var pr := Rect2(bar.position.x + 4.0 * s, bar.end.y + 4.0 * s, (W - 14.0 * s), 4.0 * s)
		VK.fill(self, VK.para(pr), Color(0.07, 0.08, 0.13, 0.8 * a), false)
		VK.fill(self, _span(pr, 0.0, clampf(_pst, 0.0, 1.0)), Color(Color("ffc23c").lerp(VK.RED, smoothstep(0.6, 0.95, _pst)), a), false)
		VK.outline(self, VK.para(pr), Color(VK.INK, 0.8 * a), 1.5)


## 平行四边形条里 a ~ b 那一段（0~1）
func _span(r: Rect2, a: float, b: float) -> PackedVector2Array:
	var d := r.size.y * VK.SKEW
	var w := r.size.x - d
	var x0 := r.position.x + w * a
	var x1 := r.position.x + w * b
	return PackedVector2Array([Vector2(x0 + d, r.position.y), Vector2(x1 + d, r.position.y), Vector2(x1, r.end.y), Vector2(x0, r.end.y)])
