extends Node3D
## 上古传承「幽瘴噬魂」的常驻外形（2026-12-02；设计 _tasks/inherit/youzhang_shihun/DESIGN.md 第二节）—— 身份证：吃下去那一刻身上就长东西。
## 挂在 VoxelHero 下（名 YsBody），本机主角（kit.on_fruit_begin）和联机木偶（look.attach_half）同一套：
##   · 瘴气缠身：两条品红紫的方截面瘴气带（0.26 米宽，一侧毒绿亮边，墨线）从两肩往后卷到腰后，四节一节带一节地飘
##   · 魂食：0~5 颗骨白小骷髅（0.34 米、毒绿眼火）在胸口高度斜着绕圈 —— 对手数得清你攒了几颗（set_souls；R 时 gather 飞进掌心）
##   · 两手往上冒一缕缕毒绿雾丝（化龙火团换瘴雾配色，每秒几缕）；身上一圈品红紫描边（觉醒描边在的时候让给它）
##   · 瘴行（set_shroud，本机在自己雾里 / 远端第 17 位）：脚下一直冒雾、描边加粗
## 觉醒：set_aw(true) 换噬魂配色（黑 + 血品红）。只管画；释放时把描边还回去。故意不写 class_name。

const YsFx := preload("res://scripts/inherit/youzhang_shihun/ys_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "YsBody"
const SOUL_MAX := 5
const SOUL_R := 0.95           # 绕圈半径（米）
const SOUL_K := 0.42           # 小骷髅大小（米，手机 6 米外读得出）
const SOUL_H := 1.05
const SPIN := 1.5
const BAND_W := 0.34
const BAND_SEG := [0.46, 0.42, 0.38, 0.34]
const OUTLINE_K := 0.5
const LINE_COL := Color(0.72, 0.2, 0.82)
const LINE_COL_AW := Color(0.92, 0.1, 0.42)

var hero: Node3D = null
var aw := false
var souls := 0
var shroud := false
var _mat_band: ShaderMaterial = null
var _bands: Array = []         # 每条：[pivot, pivot, pivot, pivot]
var _skulls: Array = []
var _t := 0.0
var _born := 0.0
var _dying := false
var _gather_t := -1.0
var _gather_dur := 0.3
var _line_set := -1.0
var _owner_wr: WeakRef = null
var _puffer: Node3D = null
var _mist_acc := 0.0


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/youzhang_shihun/ys_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	_mat_band = YsFx.mat(aw, "miasma", 0.012)
	_build_bands()
	YsFx.pulse(self, _mat_band, 0.7, 0.4)
	_find_owner()
	var me: WeakRef = weakref(self)
	_puffer = YsFx.puffer(aw, func(node: Node3D, dt: float, _t2: float) -> bool:
		var b: Node = me.get_ref() as Node
		if b == null or not is_instance_valid(b) or bool(b.get("_dying")):
			return false
		b.call("_mist", node, dt)
		return true, 34)
	if _puffer != null:
		_puffer.set_meta("ys8_body", true)      # 外形自己的雾丝（传承在它就在；走查数残留时跳过）


func _exit_tree() -> void:
	_set_line(0.0)
	for band: Variant in _bands:
		var arr: Array = band
		if not arr.is_empty() and is_instance_valid(arr[0]):
			(arr[0] as Node).queue_free()


## 两条瘴气带：挂在 upper（上身）下，从两肩顶后侧起，四节往后下方卷
func _build_bands() -> void:
	var joint := hero.get("upper") as Node3D
	var top := 0.3
	if joint == null:
		joint = hero
		top = 1.4
	else:
		var m: Dictionary = DragonBody._metrics(hero)
		var ub: AABB = m["upper"]
		top = ub.position.y + ub.size.y
	for sx: float in [-1.0, 1.0]:
		var chain: Array = []
		var parent: Node3D = joint
		for i in BAND_SEG.size():
			var pv := Node3D.new()
			parent.add_child(pv)
			if i == 0:
				pv.position = Vector3(sx * 0.17, top - 0.02, 0.1)
			else:
				pv.position = Vector3(0, -float(BAND_SEG[i - 1]), 0)
			var mi := MeshInstance3D.new()
			mi.mesh = YsFx.band_mesh()
			mi.material_override = _mat_band
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var w := BAND_W * (1.0 - 0.1 * float(i))
			mi.scale = Vector3(w * (-1.0 if sx < 0.0 else 1.0), float(BAND_SEG[i]), w)
			pv.add_child(mi)
			chain.append(pv)
			parent = pv
		(chain[0] as Node3D).scale = Vector3.ONE * 0.05
		_bands.append(chain)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	YsFx.apply_pal(_mat_band, aw, "miasma")
	for sk: Variant in _skulls:
		if is_instance_valid(sk):
			YsFx.apply_pal((sk as Node3D).get_meta("mat") as ShaderMaterial, aw, "bone")
	YsFx.pulse(self, _mat_band, 0.7, 0.35)
	_line_set = -1.0
	if is_instance_valid(_puffer):
		_puffer.set("pal", YsFx.puff_pal(aw))
		var fm: Variant = _puffer.get("_fmat")
		if fm is ShaderMaterial:
			_puffer.get("_mm").set("material_override", YsFx.DragonBreath.fire_mat(YsFx.puff_pal(aw)))


func set_souls(n: int) -> void:
	n = clampi(n, 0, SOUL_MAX)
	if n == souls and _skulls.size() == n:
		return
	souls = n
	while _skulls.size() > n:
		var sk: Node3D = _skulls.pop_back()
		if is_instance_valid(sk):
			var m := sk.get_meta("mat") as ShaderMaterial
			var wr: WeakRef = weakref(sk)
			var tw := sk.create_tween()
			tw.tween_method(func(t: float) -> void:
				var s: Node3D = wr.get_ref() as Node3D
				if s != null:
					s.scale = Vector3.ONE * SOUL_K * (1.0 + 0.6 * t)
				YsFx.set_fade(m, 1.0 - t), 0.0, 1.0, 0.16)
			tw.tween_callback(sk.queue_free)
	while _skulls.size() < n:
		var sk := YsFx.skull_node(SOUL_K, aw, 0.012, self)
		if sk == null:
			break
		sk.top_level = true
		sk.set_meta("born", _t)
		sk.global_position = hero.global_position + Vector3.UP * SOUL_H
		YsFx.pulse(sk, sk.get_meta("mat") as ShaderMaterial, 0.8, 0.3)
		YsFx.chatter(sk, 0.4, 0.7)
		_skulls.append(sk)


## 魂食飞进掌心（R 放魂时）
func gather(dur := 0.3) -> void:
	_gather_t = 0.0
	_gather_dur = maxf(dur, 0.1)


func set_shroud(on: bool) -> void:
	shroud = on


## 两手中间（瘴弹 / 鬼头 / 雾丝从这里出）
func hands_pos() -> Vector3:
	var hr := hero.get("hand_r") as Node3D
	var hl := hero.get("hand_l") as Node3D
	if hr != null and hl != null and hr.is_inside_tree() and hl.is_inside_tree():
		return (hr.global_position + hl.global_position) * 0.5
	return hero.global_position + Vector3.UP * 1.1


func hand_r_pos() -> Vector3:
	var hr := hero.get("hand_r") as Node3D
	if hr != null and hr.is_inside_tree():
		return hr.global_transform * Vector3(0, -0.08, 0)
	return hero.global_position + Vector3.UP * 1.1


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	var mats: Array = [_mat_band]
	for sk: Variant in _skulls:
		if is_instance_valid(sk):
			mats.append((sk as Node3D).get_meta("mat"))
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		for m: Variant in mats:
			YsFx.set_fade(m as ShaderMaterial, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（照 yl_body：觉醒描边在的时候让给它）----------

func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, LINE_COL_AW if aw else LINE_COL)


# ---------- 每帧 ----------

## 雾丝：两手往上冒（瘴行时脚下也冒）
func _mist(node: Node3D, dt: float) -> void:
	if _born < 0.5:
		return
	_mist_acc += dt * ((8.0 if not shroud else 14.0) * (0.6 if Vfx.lite else 1.0))
	while _mist_acc >= 1.0:
		_mist_acc -= 1.0
		var at: Vector3
		var k := randf()
		if shroud and k < 0.5:
			at = hero.global_position + Vector3(randf_range(-0.5, 0.5), 0.15, randf_range(-0.5, 0.5))
		elif k > 0.55:
			at = _band_tip(0 if k < 0.78 else 1)
		else:
			var hn := hero.get("hand_r" if k < 0.75 else "hand_l") as Node3D
			at = hn.global_position if hn != null and hn.is_inside_tree() else hero.global_position + Vector3.UP * 1.1
		node.call("puff", at + Vector3(randf_range(-0.06, 0.06), 0.0, randf_range(-0.06, 0.06)), Vector3(randf_range(-0.2, 0.2), randf_range(0.7, 1.2), randf_range(-0.2, 0.2)),
				randf_range(0.55, 0.8), 0.16, 0.42 if not shroud else 0.55, randf_range(0.3, 0.6), 1.5, 1.2, 0.6, 1.0)


## 瘴气带末梢（雾丝从这里也冒：带子像一直在往外散瘴）
func _band_tip(bi: int) -> Vector3:
	if bi < _bands.size():
		var chain: Array = _bands[bi]
		var last := chain[chain.size() - 1] as Node3D
		if is_instance_valid(last) and last.is_inside_tree():
			return last.global_transform * Vector3(0, -float(BAND_SEG[BAND_SEG.size() - 1]), 0)
	return hero.global_position + Vector3.UP * 0.9


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.6, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else (OUTLINE_K * (1.4 if shroud else 1.0)) * _born)
	# 瘴气带：长出来 + 一节带一节地飘（往后下方卷）
	for bi in _bands.size():
		var chain: Array = _bands[bi]
		var sx := -1.0 if bi == 0 else 1.0
		for i in chain.size():
			var pv := chain[i] as Node3D
			if not is_instance_valid(pv):
				continue
			var ph := _t * (1.9 if not shroud else 2.6) + float(i) * 0.85 + float(bi) * 1.7
			# 绕 +X 负转 = 往身后（+Z）飘；第一节先往外撇、往后倒，后面几节一节比一节再往后卷
			var base_x := -0.75 if i == 0 else -0.28
			pv.rotation = Vector3(base_x + sin(ph) * 0.18, sx * 0.1 * sin(ph * 0.7), sx * (0.3 if i == 0 else 0.08) + sx * sin(ph + 0.5) * 0.12)
			if i == 0:
				pv.scale = Vector3.ONE * maxf(_born, 0.05)
	# 魂食：胸口高度斜着绕圈；gather 时飞进两手中间再回来
	var c := hero.global_position + Vector3.UP * SOUL_H
	var hp := hands_pos()
	var s := 0.0
	if _gather_t >= 0.0:
		_gather_t += dt
		var u := _gather_t / _gather_dur
		if u >= 1.0:
			_gather_t = -1.0
		else:
			s = sin(clampf(u, 0.0, 1.0) * PI)
	var n := _skulls.size()
	for i in n:
		var sk := _skulls[i] as Node3D
		if not is_instance_valid(sk):
			continue
		var a := _t * SPIN + TAU * float(i) / float(maxi(n, 1))
		var ring_p := c + Vector3(cos(a) * SOUL_R, sin(a) * 0.3 + sin(_t * 3.0 + float(i)) * 0.06, sin(a) * SOUL_R)
		var p := ring_p.lerp(hp, s)
		var grow := clampf((_t - float(sk.get_meta("born", 0.0))) / 0.25, 0.1, 1.0)
		var tang := Vector3(-sin(a), 0.0, cos(a))
		sk.global_transform = Transform3D(YsFx._look(tang).scaled(Vector3.ONE * SOUL_K * grow * (1.0 - 0.45 * s)), p)
		if randf() < dt * 0.5:
			YsFx.chatter(sk, 0.3, 0.6)
