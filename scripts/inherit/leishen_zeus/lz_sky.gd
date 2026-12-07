extends RefCounted
## 雷神宙斯 · 模块 lz_sky：觉醒「雷暴天穹」—— 天色（压暗球 + 头顶雷云）+ 自动天罚 + 觉醒起手招 lz48_awk（DESIGN 第七节 1、2 条）。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、存对象用 WeakRef、判定不依赖画面节点）。
##
## 一、做了什么
##   天色：一个以人为心的大球壳（半径 IDS.SKY_R = 46 米，从里面看到的是背面；不受光、深灰近黑、不写深度 → 只盖住比它远的天空和远景，
##         近处的人和地照常），不透明度淡到 IDS.SKY_DIM = 0.62；球壳跟着人走。头顶 IDS.SKY_CLOUD_H 米一片慢慢自转的灰色雷云（软调 lz_vfx.smoke，
##         每 IDS.SKY_CLOUD_GAP 秒补一团），云里不时闷闪一道细电（lz_vfx.bolt）。觉醒开 / 关各发一次 FX_AW_SKY（远端画同一个球壳，自带寿命上限）。
##   别的模块借天色：dim(tag, level, sec) —— 登场演出（"intro"）、终结逐档加暗（"fin"）；几路请求取最大，level = 相对 SKY_DIM 的倍数，0 = 撤掉这一路。
##   自动天罚：觉醒中每 IDS.SMITE_GAP 秒（真实）挑一个落点：身上插着主矛的敌人 > 离人最近的雷桩 > 锁定目标（air.target / 镜头锁定）；
##         地上先亮 IDS.SMITE_WARN 秒预警圈（半径 SMITE_R），到点落雷：圈里（立着的圆柱，离地 SMITE_COL_UP 米以内，目标悬得更高就够到他）每人 chip 0.4。
##         打真人只有这次觉醒里的第一跳带 pstun 0.25；地面状态真人的 chip 限流 kit 自动做。没有可劈的：SMITE_RETRY 秒后再看。
##         终结期间（kit.life_held()）停表，已经亮了圈的照落。
##   觉醒起手：冲击帧和题字「神王降世」是框架的 AwakenCine 演的（def.awake_move = lz48_awk，题字取招式名），这里只在判定那一拍补一下后处理脉冲。
##   觉醒的规则加成（闪现 3 次 / 雷影 3 个 3.5 秒 / S1 打空自回 / S5 追加落雷）数值都在 lz_ids，由各自的模块按 kit.aw() 分支，这里不管。
## 二、kit 会调的函数：begin · tick(dt, rdt) · awaken(on) · on_fx(tag "awk") · cancel · clear · static remote_fx（FX_SMITE / FX_AW_SKY）· static warm_nodes
## 三、给别的模块 / 走查：dim(tag, level, sec) · probe() -> {on, dome, alpha, want, cloud, smites: [{at, kind, hits}], warn_n}
## 数字全在 lz_ids 第十组（SKY_* SMITE_* AWK_*）和十四点六组。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const GROUP := "lz48_sky"           # 本机的天色节点（走查数它收没收干净）
const GROUP_R := "lz48_rsky"        # 远端的

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null
var _on := false               # 觉醒天色开着
var _req := {}                 # 别的模块借的暗度 {tag: level}
var _dome: WeakRef = null
var _cd := 0.0                 # 离下一道天罚还有多久（真实秒）
var _pend: Array = []          # 亮了圈还没落的 [{g: 地面落点, up: 圆柱多高, left: 还有多久, kind}]
var _stunned := {}             # 这次觉醒里已经吃过首跳 pstun 的真人 {id: true}
var _smites: Array = []        # 自检：这次传承里落过的天罚 [{at: kit.now(), kind, hits}]
var _warn_n := 0


## 压暗球 + 雷云：一个自己管自己的节点（本机 / 远端同一个）。按真实时间淡入淡出；pop() = 淡掉后释放
class Dome extends Node3D:
	var host: WeakRef = null       # 跟着谁（没了就留在原地）
	var want := 0.0                # 目标不透明度
	var rate := 2.0                # 每秒变多少
	var a := 0.0
	var life := -1.0               # > 0 = 寿命上限（远端）
	var cloud := false
	var dying := false
	var _mat: StandardMaterial3D = null
	var _mi: MeshInstance3D = null
	var _last := 0
	var _cloud_t := 0.0
	var _flick_t := 0.9

	## 球壳的材质：不受光的深灰、只画背面（人在球里）、不写深度、不吃雾
	static func mat() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.disable_fog = true
		m.disable_receive_shadows = true
		m.albedo_color = Color(IDS.SKY_COL, 0.0)
		m.render_priority = -100
		return m

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_last = Time.get_ticks_msec()
		_mat = mat()
		var sm := SphereMesh.new()
		sm.radius = IDS.SKY_R
		sm.height = IDS.SKY_R * 2.0
		sm.radial_segments = 24
		sm.rings = 12
		_mi = MeshInstance3D.new()
		_mi.mesh = sm
		_mi.material_override = _mat
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi.extra_cull_margin = IDS.SKY_R
		_mi.visible = false
		add_child(_mi)
		_follow()

	func level(v: float, sec: float) -> void:
		want = clampf(v, 0.0, IDS.SKY_MAX)
		rate = absf(want - a) / maxf(sec, 0.01)

	## 淡掉后释放（kit 的远端清理 / 本机收天色都走它）
	func pop(sec := IDS.SKY_OUT_FAST) -> void:
		if dying and rate > 0.0 and a / rate <= sec:
			return
		dying = true
		cloud = false
		level(0.0, sec)

	func _follow() -> void:
		if host == null:
			return
		var h: Variant = host.get_ref()
		if h != null and is_instance_valid(h) and h is Node3D and (h as Node3D).is_inside_tree():
			global_position = (h as Node3D).global_position

	func _process(_dt: float) -> void:
		var now := Time.get_ticks_msec()
		var rdt := minf(float(now - _last) * 0.001, 0.1)
		_last = now
		_follow()
		a = move_toward(a, want, rate * rdt)
		_mat.albedo_color.a = a
		_mi.visible = a > 0.003
		if life > 0.0:
			life -= rdt
			if life <= 0.0 and not dying:
				pop(IDS.SKY_OUT)
		if dying and a <= 0.003:
			queue_free()
			return
		if cloud and not dying:
			_tick_cloud(rdt)

	## 头顶的雷云：隔一会儿补一团慢慢自转的灰烟，云里不时闷闪一道细电（都是软调，画面库不在就只有压暗球）
	func _tick_cloud(rdt: float) -> void:
		var lite := Vfx.lite
		_cloud_t -= rdt
		if _cloud_t <= 0.0:
			_cloud_t = IDS.SKY_CLOUD_GAP * (2.0 if lite else 1.0)
			var ang := randf() * TAU
			var p := global_position + Vector3.UP * IDS.SKY_CLOUD_H + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(0.0, IDS.SKY_CLOUD_R * 0.45)
			IDS.soft("vfx", "smoke", [null, p, IDS.SKY_CLOUD_R * 0.5, true,
				{"life": IDS.SKY_CLOUD_LIFE, "rise": -0.15, "swirl": 1.3, "n": 4 if lite else 7, "dens": 0.5, "lit": 0.25}])
		_flick_t -= rdt
		if _flick_t <= 0.0:
			_flick_t = randf_range(float(IDS.SKY_FLICK[0]), float(IDS.SKY_FLICK[1])) * (1.6 if lite else 1.0)
			var a0 := randf() * TAU
			var r0 := randf_range(2.0, IDS.SKY_CLOUD_R * 0.6)
			var c := global_position + Vector3.UP * (IDS.SKY_CLOUD_H + randf_range(-1.0, 1.5))
			var p0 := c + Vector3(cos(a0), 0.0, sin(a0)) * r0
			var a1 := a0 + randf_range(1.6, 3.6)
			var p1 := c + Vector3(cos(a1), randf_range(-0.12, 0.05), sin(a1)) * randf_range(3.0, IDS.SKY_CLOUD_R * 0.7)
			IDS.soft("vfx", "bolt", [null, p0, p1, true,
				{"width": 0.06, "life": 0.28, "flashes": 2, "forks": 1, "ends": 0, "smoke": false, "glow": 1.5, "amp": 2.4}])


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	_on = false
	_req.clear()
	_pend.clear()
	_stunned.clear()
	_smites.clear()
	_warn_n = 0
	_cd = IDS.SMITE_GAP


# ================================================================ 天色

static func _vfx_ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


static func _make_dome(host: Variant, grp: String) -> Node3D:
	if not _vfx_ok():
		return null
	var d := Dome.new()
	if host != null and is_instance_valid(host) and host is Node3D:
		d.host = weakref(host)
	d.add_to_group(grp)
	Vfx.root.add_child(d)
	return d


func _dome_ref() -> Node3D:
	if _dome == null:
		return null
	var d: Variant = _dome.get_ref()
	if d == null or not is_instance_valid(d) or (d as Node).is_queued_for_deletion() or bool((d as Node).get("dying")):
		return null
	return d as Node3D


func _level() -> float:
	var lv := 1.0 if _on else 0.0
	for k: String in _req:
		lv = maxf(lv, float(_req[k]))
	return lv


func _apply(sec: float) -> void:
	var lv := _level()
	var d := _dome_ref()
	if lv <= 0.001:
		if d != null:
			d.call("pop", sec)
		_dome = null
		return
	if d == null:
		d = _make_dome(player, GROUP)
		if d == null:
			return
		_dome = weakref(d)
	d.set("cloud", _on)
	d.call("level", IDS.SKY_DIM * lv, sec)


## 别的模块借天色（登场演出 "intro" / 终结 "fin"）：level = 相对 SKY_DIM 的倍数，0 = 撤掉这一路；sec = 用多久变过去
func dim(tag: String, level: float, sec := 0.3) -> void:
	if level <= 0.001:
		_req.erase(tag)
	else:
		_req[tag] = level
	_apply(sec)


## kit 先调这个模块、再调别的模块的 awaken
func awaken(on: bool) -> void:
	if on == _on:
		return
	_on = on
	if on:
		_cd = IDS.SMITE_GAP
		_stunned.clear()
		_apply(IDS.SKY_IN)
	else:
		_pend.clear()
		_apply(IDS.SKY_OUT)
	kit.fx_send(IDS.FX_AW_SKY, player.global_position, Vector3.UP, IDS.roll(1 if on else 0, 0, true))


## 觉醒起手招 lz48_awk：判定那一拍（0.3）补一下后处理脉冲 + 云里一道亮的（冲击帧 / 题字是 AwakenCine 的）
func on_fx(tag: String, phase: String, _id: String, _data: Dictionary) -> void:
	if tag != "awk" or phase != "hit":
		return
	var c: Vector3 = player.center()
	kit.post("pulse", [c, 0.8, {"aw": true}])
	kit.vfx("flare", [c + Vector3.UP * 1.2, 1.0, true, 0.16])


# ================================================================ 自动天罚

func tick(_dt: float, rdt: float) -> void:
	if not _on:
		return
	var i := 0
	while i < _pend.size():
		var p: Dictionary = _pend[i]
		p["left"] = float(p["left"]) - rdt
		if float(p["left"]) <= 0.0:
			_pend.remove_at(i)
			_strike(p)
		else:
			i += 1
	if not bool(kit.aw()) or bool(kit.life_held()):
		return
	_cd -= rdt
	if _cd > 0.0:
		return
	if _smite_begin():
		_cd += IDS.SMITE_GAP
	else:
		_cd = IDS.SMITE_RETRY


## 挑落点：身上插着主矛的敌人 > 离人最近的雷桩 > 锁定目标。{} = 没有可劈的
func _pick() -> Dictionary:
	var info: Dictionary = kit.spear_info()
	if int(info.get("state", 0)) == IDS.SP_IN_FOE and IDS.ok(info.get("host")) and info.get("pos") is Vector3:
		return {"kind": "spear", "pos": info["pos"]}
	var c: Vector3 = player.center()
	var best := Vector3.INF
	var bd := INF
	for av: Variant in kit.anchors():
		if not (av is Dictionary):
			continue
		var a: Dictionary = av
		if str(a.get("kind", "")) != "rod" or not (a.get("pos") is Vector3):
			continue
		var d := (a["pos"] as Vector3).distance_to(c)
		if d < bd:
			bd = d
			best = a["pos"]
	if best.is_finite():
		return {"kind": "rod", "pos": best}
	# 锁定目标：cone = 0 → target_or_aim 只认 air.target / 镜头锁定，不拿准星去吸
	var ta: Dictionary = kit.target_or_aim({"cone": 0.0, "range": IDS.AIM_RANGE})
	if IDS.ok(ta.get("target")) and ta.get("point") is Vector3:
		return {"kind": "lock", "pos": ta["point"]}
	return {}


func _smite_begin() -> bool:
	var pk := _pick()
	if pk.is_empty():
		return false
	var p: Vector3 = pk["pos"]
	var g := Vector3(p.x, float(kit.floor_y(p)), p.z)
	if g.y > p.y:
		g.y = p.y
	var up := maxf(IDS.SMITE_COL_UP, p.y - g.y + 1.5)
	_pend.append({"g": g, "up": up, "left": IDS.SMITE_WARN, "kind": str(pk["kind"])})
	_warn_n += 1
	kit.vfx("warn", [kit.fx_root(), g, IDS.SMITE_R, IDS.SMITE_WARN, true])
	kit.fx_send(IDS.FX_SMITE, g, Vector3.UP * up, IDS.roll(0, int(round(IDS.SMITE_R * 10.0)), true))
	return true


func _strike(p: Dictionary) -> void:
	var g: Vector3 = p["g"]
	var up := float(p["up"])
	var hits := 0
	for e: Variant in kit.seg_targets(g - Vector3.UP * IDS.SMITE_COL_DOWN, g + Vector3.UP * up, IDS.SMITE_R):
		if not IDS.ok(e):
			continue
		var one: Dictionary = (IDS.HIT["smite"] as Dictionary).duplicate()
		one["dir"] = Vector3.DOWN
		var id: int = (e as Object).get_instance_id()
		var first: bool = bool(kit.is_real(e)) and not _stunned.has(id)
		if first:
			one["pstun"] = IDS.SMITE_PSTUN
		if int(kit.hit(e, one)) >= 0:
			hits += 1
			if first:
				_stunned[id] = true
	_smites.append({"at": float(kit.now()), "kind": str(p.get("kind", "")), "hits": hits, "pos": g})
	kit.vfx("strike", [kit.fx_root(), g, IDS.SMITE_R, true, {"lead": 0.0, "height": IDS.SKY_CLOUD_H, "cloud": false}])
	kit.fx_send(IDS.FX_SMITE, g, Vector3.UP * up, IDS.roll(1, int(round(IDS.SMITE_R * 10.0)), true))
	if player.cam != null and g.distance_to(player.global_position) < 24.0:
		player.cam.add_trauma(IDS.SMITE_TRAUMA)


# ================================================================ 收尾 / 自检

func cancel() -> void:
	pass      # 挨打不收天色；亮了圈的天罚照落


## 传承结束 / 重吃前：天色立刻收（觉醒可能还开着）
func clear() -> void:
	_on = false
	_req.clear()
	_pend.clear()
	_stunned.clear()
	var d := _dome_ref()
	if d != null:
		d.call("pop", IDS.SKY_OUT_FAST)
	_dome = null


## 走查读：{on, dome: 球壳节点还在不在, alpha, want, cloud, smites, warn_n}
func probe() -> Dictionary:
	var d := _dome_ref()
	return {"on": _on, "dome": d != null, "alpha": float(d.get("a")) if d != null else 0.0, "want": float(d.get("want")) if d != null else 0.0,
		"cloud": bool(d.get("cloud")) if d != null else false, "smites": _smites.duplicate(true), "warn_n": _warn_n, "pend": _pend.size(), "cd": _cd}


# ================================================================ 远端画面

static func _remote_host(pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := 8.0
	for n: Node in Vfx.root.get_tree().get_nodes_in_group("remote_players"):
		if n is Node3D and is_instance_valid(n):
			var d := (n as Node3D).global_position.distance_to(pos)
			if d < bd:
				bd = d
				best = n
	return best


static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if not _vfx_ok():
		return false
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	if off == IDS.FX_AW_SKY:
		# 这个人附近已有的远端天色先收（重复的开 / 关包）
		for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP_R):
			if n is Node3D and is_instance_valid(n) and not n.is_queued_for_deletion() and (n as Node3D).global_position.distance_to(pos) < IDS.REMOTE_SWEEP_R:
				n.call("pop", IDS.SKY_OUT)
		if sub == 1:
			var d := _make_dome(_remote_host(pos), GROUP_R)
			if d != null:
				d.add_to_group(IDS.REMOTE_GROUP)
				d.global_position = pos
				d.set("life", IDS.SKY_REMOTE_LIFE)
				d.set("cloud", true)
				d.call("level", IDS.SKY_DIM, IDS.SKY_IN)
		return true
	if off == IDS.FX_SMITE:
		var rad := maxf(float(int(r["val"])) * 0.1, 1.0)
		if sub == 0:
			IDS.soft("vfx", "warn", [null, pos, rad, IDS.SMITE_WARN, true])
		else:
			IDS.soft("vfx", "strike", [null, pos, rad, true, {"lead": 0.0, "height": IDS.SKY_CLOUD_H, "cloud": false}])
		return true
	return false


## 开机预热：球壳那种材质（背面、不写深度的半透明）摆一个小的编一遍
static func warm_nodes() -> Array:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var m := Dome.mat()
	m.albedo_color.a = 0.3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [mi]
