extends RefCounted
## 英雄技能共用的画面（2026-11-25 TSB 式重做）：方块搭的拳印 / 冰棱 / 光刃这类「体块」，加上现成的线条特效（vfx.gd）拼起来。
## 体块一律是方块：和方块小人、方块世界同一种质感；不受光、按面给明暗（顶面亮、侧面暗），半透明、不写深度。
## 联机：别人机器上只画不判伤害 —— 技能脚本放特效时调 net 的 send_hero_fx(kind, pos, dir, roll)，对面 net._hero_fx 收到后调这里的 remote()，
## 再按 kind 的号段转给各英雄技能脚本的 static remote_fx(kind, pos, dir, roll, col)：
##   10 ~ 39 拳「日曜」（kit_zhenyue.gd）· 40 ~ 69 苍鸿（kit_canghong2.gd）· 70 ~ 99 空着（原霜华，2026-12-03 删了）；1 / 2 是苍鸿老的新月剑气（net.gd 里直接处理）
## 故意不写 class_name：用 preload 引用。

const MeshLib := preload("res://scripts/mesh_lib.gd")
const FxBatch := preload("res://scripts/nova_fx/fx_batch.gd")

const KITS := [
	[10, 39, "res://scripts/heroes/kit_zhenyue.gd"],
	[40, 69, "res://scripts/heroes/kit_canghong3.gd"],      # 2026-12-14：技能重做的那一份（53 起是新的；52 以下它自己转给 kit_canghong2.gd）
	[100, 129, "res://scripts/heroes/kit_dragon.gd"],      # 2026-11-26 化龙果实
	[130, 159, "res://scripts/inherit/fozhang/kit_fozhang.gd"],      # 2026-11-30 上古传承「金刚佛掌」
	[160, 189, "res://scripts/fajue/fj_cast.gd"],      # 2026-12-01 法诀（法术 build）
]

## KITS + 按约定放在 scripts/inherit/<id>/ 的传承技能脚本（号段 = inherit_defs.fx_range；inherit_registry.gd，2026-12-02 批量做传承）
static func _extra_kits() -> Array:
	return (load("res://scripts/inherit/inherit_registry.gd") as GDScript).call("kits")


static func _all_kits() -> Array:
	var out: Array = KITS.duplicate()
	out.append_array(_extra_kits())
	return out

## 网格缓存放在 Vfx.root 的 meta 上，不用 static var：这类 load() / preload 进来的脚本里静态变量攥着网格 / 材质，
## 退出时引擎会报一串「shaders were never freed / RIDs leaked」（角色二那条线二分出来的）
static func _cached(key: String) -> ArrayMesh:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key) as ArrayMesh
	return null


static func _keep(key: String, m: ArrayMesh) -> ArrayMesh:
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


## 2026-12-02 双开 PvP 实测（_tasks/inherit/pvp/inh_pvp.gd）：开着时数一下收到了哪些画面号（kind → 次数），平时关着不记
static var recv_on := false
static var recv_log := {}


## 别人放的英雄技能画面（net.gd 的 _hero_fx）
static func remote(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	if recv_on:
		recv_log[kind] = int(recv_log.get(kind, 0)) + 1
	if not ok():
		return
	if gate.is_valid() and not bool(gate.call(kind, pos, dir, roll, col)):
		return
	FxBatch.whose = FxBatch.OTHER
	play(kind, pos, dir, roll, col)
	FxBatch.whose = FxBatch.UNKNOWN


## 技能特效的预算闸（2026-12-11 PK-01，scripts/perf_kit/pk_level.gd）：(画面号, 位置, 方向, 滚转, 颜色) -> true 现在就放 / false 它接管了（排到后面几帧或不放）。
## 没接的关卡 = 全放。只管别人的技能：自己的不过这里，永远现放
static var gate := Callable()


static func play(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	var ks := _kit_of(kind)
	if ks != null:
		ks.call("remote_fx", kind, pos, dir, roll, col)


## 画面号 → 技能脚本。查过的记在 Vfx.root 的 meta 上（原来每来一个画面都把几十个传承脚本的路径在盘上查一遍：网页上一次好几毫秒）
static func _kit_of(kind: int) -> GDScript:
	var tab: Dictionary = Vfx.root.get_meta("hfx_kits") if Vfx.root.has_meta("hfx_kits") else {}
	if tab.is_empty():
		Vfx.root.set_meta("hfx_kits", tab)
	if tab.has(kind):
		return tab[kind] as GDScript
	# 首次播放化龙等手写号段时，原表的前半段已经命中，不必再逐个检查所有自动登记的传承文件。
	# 按原先先手写后自动的顺序取首项，文件缺失也不改派；仍只缓存实际播放过的画面号。
	var path := _fx_path(KITS, kind)
	if path.is_empty():
		path = _fx_path(_extra_kits(), kind)
	var ks: GDScript = null
	if not path.is_empty() and ResourceLoader.exists(path):
		var s: GDScript = load(path)
		if s != null and s.has_method("remote_fx"):
			ks = s
	tab[kind] = ks
	return ks


static func _fx_path(kits: Array, kind: int) -> String:
	for k: Array in kits:
		if kind >= int(k[0]) and kind <= int(k[1]):
			return str(k[2])
	return ""


## 把这一下画面发给别人（没联网 / 单机时什么都不做）
static func send(player: Node, kind: int, pos: Vector3, dir: Vector3, roll := 0.0) -> void:
	var net: Variant = player.get_meta("net") if player.has_meta("net") else null
	if net != null and is_instance_valid(net) and (net as Node).has_method("send_hero_fx"):
		(net as Node).call("send_hero_fx", kind, pos, dir, roll)


# ---------- 体块 ----------

# 调用者可以直接补间本体或描边。公开入口必须返回独立材质，不能按颜色跨技能共用。
static var _ring_share := not OS.get_cmdline_user_args().has("--pf166-baseline")


## 不受光的半透明体块材质，每次调用返回新实例。
static func block_mat(color: Color, alpha := 0.8, add := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.cull_mode = BaseMaterial3D.CULL_BACK
	# 先写一遍深度再上色：体块是好几个方块叠起来的，不这样里面被挡住的面会透出来，看着一团乱
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if add else BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.disable_fog = true
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	return m


## 体块的描边（方块小人那种勾线）：把网格往外撑一圈、只画背面的一遍深色，挂在主材质的 next_pass 上
static func outline_mat(color: Color, alpha := 0.9, grow := 0.045) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_fog = true
	m.grow = true
	m.grow_amount = grow
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	return m


## 往 SurfaceTool 里加一个方块（按面给明暗：顶 1.0、前后 0.82、左右 0.68、底 0.5）
static func add_box(st: SurfaceTool, center: Vector3, size: Vector3, basis := Basis.IDENTITY, tint := Color.WHITE) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, 1.0],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.BACK, 0.56],
		[Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN, 0.88],
		[Vector3.BACK, Vector3.LEFT, Vector3.DOWN, 0.84],
		[Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, 0.72],
		[Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, 0.72],
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var k: float = f[3]
		var c := MeshLib.vcol(Color(tint.r * k, tint.g * k, tint.b * k, 1.0))
		var o := n * Vector3(h.x, h.y, h.z).dot(n.abs())
		var eu := u * h.dot(u.abs())
		var ev := v * h.dot(v.abs())
		var p0 := o - eu - ev
		var p1 := o + eu - ev
		var p2 := o + eu + ev
		var p3 := o - eu + ev
		var wn := (basis * n).normalized()
		for p: Vector3 in [p0, p2, p1, p0, p3, p2]:
			st.set_normal(wn)
			st.set_color(c)
			st.add_vertex(center + basis * p)


static func cube_mesh() -> ArrayMesh:
	var c := _cached("hfx_cube")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_box(st, Vector3.ZERO, Vector3.ONE)
	return _keep("hfx_cube", st.commit())


## 方块搭的拳头：拳面朝 -Z，一个单位大约一米宽
static func fist_mesh() -> ArrayMesh:
	var c := _cached("hfx_fist")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 从哪边看都得认得出是只拳头：四根手指各是一块、中间留缝，指根在手背上顶起一排骨节，拇指横压在拳面下半
	add_box(st, Vector3(0.0, -0.04, 0.16), Vector3(0.98, 0.8, 0.86), Basis.IDENTITY, Color(0.9, 0.9, 0.9))    # 手背 / 掌
	for i in 4:
		var fx := -0.375 + 0.25 * float(i)
		var fh := 0.56 if i == 1 or i == 2 else 0.5
		add_box(st, Vector3(fx, 0.16, -0.46), Vector3(0.21, fh, 0.42))                # 四指的第一节（拳面）
		add_box(st, Vector3(fx, 0.42, -0.12), Vector3(0.19, 0.16, 0.3))               # 指根的骨节（手背上顶起来的一排）
		add_box(st, Vector3(fx, -0.3, -0.36), Vector3(0.21, 0.3, 0.3), Basis.IDENTITY, Color(0.8, 0.8, 0.8))    # 蜷进去的指尖
	add_box(st, Vector3(0.14, -0.24, -0.66), Vector3(0.66, 0.24, 0.2), Basis(Vector3.BACK, 0.18))    # 拇指：横压在拳面下半
	add_box(st, Vector3(0.56, -0.2, -0.3), Vector3(0.22, 0.3, 0.56), Basis.IDENTITY, Color(0.86, 0.86, 0.86))  # 拇指根
	add_box(st, Vector3(0.0, -0.06, 0.84), Vector3(0.7, 0.62, 0.5), Basis.IDENTITY, Color(0.74, 0.74, 0.74))   # 腕
	add_box(st, Vector3(0.0, -0.06, 0.62), Vector3(0.84, 0.74, 0.12), Basis.IDENTITY, Color(1.0, 1.0, 1.0))    # 腕上一道箍
	return _keep("hfx_fist", st.commit())


## 一个体块节点（挂在 Vfx.root 下）：mesh 朝 dir（-Z 对准 dir）
static func block(mesh: Mesh, pos: Vector3, dir: Vector3, color: Color, size: float, alpha := 0.8, add := false, line := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var bm := block_mat(color, alpha, add)
	if line.a > 0.0:
		bm.next_pass = outline_mat(line, line.a)
	return _place_block(Vfx.root, mesh, pos, dir, size, bm)


# 同一圈石头只做升降，材质既不淡出也不挂描边。只在这次施法内部按原色序复用，
# 没有空闲池，不会带入别的计时器、透明度或下一遍绘制。独立节点和补间仍逐个创建和释放。
static func _ring_block(root: Node3D, mesh: Mesh, pos: Vector3, dir: Vector3, colors: Array, i: int,
		slots: Array[StandardMaterial3D], size: float) -> MeshInstance3D:
	var index := i % colors.size()
	var bm: StandardMaterial3D
	if index < slots.size():
		bm = slots[index]
	else:
		bm = block_mat(colors[index], 1.0)
		if _ring_share:
			slots.append(bm)
	return _place_block(root, mesh, pos, dir, size, bm)


# 共用原物件挂载路径，避免石环和普通体块在朝向、缩放与阴影配置上分叉。
static func _place_block(root: Node3D, mesh: Mesh, pos: Vector3, dir: Vector3, size: float, bm: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.97 else Vector3.BACK
	mi.global_transform = Transform3D(Basis.looking_at(d, up).scaled(Vector3.ONE * size), pos)
	return mi


## 淡出并销毁（材质必须是 block_mat 的）
static func fade_out(mi: MeshInstance3D, dur: float, delay := 0.0) -> void:
	var m := mi.material_override as StandardMaterial3D
	var tw := mi.create_tween()
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_property(m, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	if m.next_pass != null:
		tw.parallel().tween_property(m.next_pass, "albedo_color:a", 0.0, dur * 0.8)
	tw.tween_callback(mi.queue_free)


## 拳印：一只方块拳头从 pos 沿 dir 打出去 travel 米（dur 秒），由小变大，到头淡掉。返回节点（调用方可以再加补间）
static func fist(pos: Vector3, dir: Vector3, color: Color, size: float, travel: float, dur: float, alpha := 0.8) -> MeshInstance3D:
	if not ok():
		return null
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	# 大拳印（两米以上）透一点、起点往前挪：不然刚打出来的那一瞬整只罩在出拳的人身上，人和对手都看不见了
	var big := clampf((size - 1.6) / 3.0, 0.0, 1.0)
	pos += d * size * 0.35 * big
	alpha = lerpf(alpha, minf(alpha, 0.56), big)
	# 透的体块描边也跟着淡（不然深色的那一圈从半透的身子里透出来，整只发乌）
	var mi := block(fist_mesh(), pos, d, Color.WHITE.lerp(color, 0.72), size * 0.45, alpha, false,
			Color(color.r * 0.5, color.g * 0.34, color.b * 0.2, lerpf(0.85, 0.3, big)))
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_position", pos + d * travel, dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3.ONE * size, dur * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fade_out(mi, dur * 0.4, dur * 0.72)
	# 拳面前头一道线环（线条语言：体块只管形，亮边交给细线）
	if size >= 1.4 or not Vfx.lite:      # 手机档：连打里的小拳印不再各带一圈线环（一秒二十来只，线环比拳印本身还贵）
		Vfx.shockwave(pos + d * 0.6 * size, d, color, clampf(size * 0.55, 0.5, 3.0))
	return mi


## 一圈从地里拱出来的石块 / 冰块（震波扫过的地方）：n 块沿半径 r 的圈排开，先拱起再沉下去
static func block_ring(pos: Vector3, r: float, colors: Array, n: int, size := 0.7, rise := 1.2, hold := 0.5) -> void:
	if not ok() or colors.is_empty():
		return
	if Vfx.lite:
		n = int(ceil(float(n) * 0.6))
	var a0 := randf() * TAU
	# 临时色表只借到本圈最后一块生成。保留原随机顺序和每一块自己的落地时刻。
	var slots: Array[StandardMaterial3D] = []
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.12, 0.12)
		var o := Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.9, 1.08)
		var s := size * randf_range(0.7, 1.35)
		var mi := _ring_block(Vfx.root, cube_mesh(), pos + o + Vector3(0.0, -s, 0.0),
				Vector3(cos(a + 0.6), 0.0, sin(a + 0.6)), colors, i, slots, s)
		mi.rotation.x = randf_range(-0.5, 0.5)
		mi.rotation.z = randf_range(-0.5, 0.5)
		var top := pos + o + Vector3(0.0, rise * randf_range(0.55, 1.0) - s * 0.3, 0.0)
		var tw := mi.create_tween()
		tw.tween_property(mi, "global_position", top, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(hold * randf_range(0.7, 1.2))
		tw.tween_property(mi, "global_position", pos + o + Vector3(0.0, -s * 1.2, 0.0), 0.5).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


## 沿一条线依次炸开的震波（拳劲 / 剑气犁过去）：len 米、每 gap 米一圈
static func shock_line(from: Vector3, dir: Vector3, length: float, color: Color, power := 1.0, gap := 3.2) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var n := int(length / gap)
	if Vfx.lite:
		n = int(ceil(float(n) * 0.6))
		gap = length / maxf(float(n), 1.0)
	for i in n:
		var at := from + d * (gap * float(i + 1))
		var tw := Vfx.root.create_tween()
		tw.tween_interval(0.022 * float(i))
		tw.tween_callback(Vfx.shockwave.bind(at, d, color, power * (1.0 + 0.08 * float(i))))
	Vfx.line_sparks(from + d * 1.5, d, Color.WHITE.lerp(color, 0.4), 18 if not Vfx.lite else 9, 60.0, 14.0, 0.35)


## 地面在哪（英雄技能要贴地放东西时用）：镜头的 floor_fn；没有就按 y = 0
static func floor_y(player: Node, p: Vector3) -> float:
	var cam: Variant = player.get("cam")
	if cam != null and is_instance_valid(cam):
		var fn: Callable = cam.floor_fn
		if fn.is_valid():
			return float(fn.call(p.x, p.z))
	return 0.0


## 自己被冻住了（air_melee._hurt 收到带 freeze 的一下时调）：裹上法诀那套冰壳（fj_fx.ice_block）+ 冻住那一下（freeze_fx），
## 到时候冰壳碎成冰片。2026-12-03 霜华删了，原来她技能脚本里的冰笼换成法诀的冰（用户：「法诀里面有一套冰的特效，那个效果更好」）
static func frozen_self(player: Node, sec: float) -> void:
	if not ok() or player == null or not is_instance_valid(player) or not (player is Node3D):
		return
	var FjFx: GDScript = load("res://scripts/fajue/fj_fx.gd")
	if FjFx == null:
		return
	var at: Vector3 = (player as Node3D).global_position + Vector3.UP * 1.0
	if player.has_method("center"):
		at = player.call("center")
	var shell: MeshInstance3D = FjFx.call("ice_block", at - Vector3(0.0, 1.15, 0.0), 1.7, 2.3)
	FjFx.call("freeze_fx", at, false)
	if shell == null or not is_instance_valid(shell):
		return
	var tw := shell.create_tween()
	tw.tween_interval(maxf(sec, 0.15))
	tw.tween_callback(func() -> void:
		if not is_instance_valid(shell):
			return
		var p := shell.global_position + Vector3.UP * 1.1
		shell.queue_free()
		if bool(FjFx.call("ok")):
			FjFx.call("fragments", p, "ice", 6 if Vfx.lite else 10, 8.0, 0.4, Vector3.UP * 0.3, 0.5))


## 载入时预热（warmup.gd 的「推演新招」那一批调）：体块用到的几种材质各摆一个小的，编好着色器；
## 调用方不能确定本局技能时传空名单，保持原来的全量覆盖；通用拳块和灵气不受名单限制。
## PF-11d 起这是「一次建完」的同步版：warmup.gd 平时走下面的 warm_begin / warm_next 分帧接口，
## 只有 `--pf11d-baseline` 对照时才调这里；两条路建的样本、摆放和日志格式一致。
static func warm(holder: Node3D, at: Vector3, right: Vector3, only: Dictionary = {}) -> Dictionary:
	_warm_common(holder, at, right)
	var kits := _all_kits()
	var selected := _warm_select(kits, only)
	var timings: Array[Array] = []
	for k: Array in selected:
		var path := str(k[2])
		# 冷缓存的脚本读取也可能卡住黑幕；和建样一起计，后续 _batch 的绘制和链接由整段日志反映。
		var t0 := Time.get_ticks_usec()
		_warm_kit(path, holder, at, right)
		timings.append([path, Time.get_ticks_usec() - t0])
	return _warm_log(selected.size(), kits.size(), timings)


## 通用拳块 / 方块 / 灵气样本（不受名单限制）
static func _warm_common(holder: Node3D, at: Vector3, right: Vector3) -> void:
	var gold := Color(1.0, 0.74, 0.28)
	var kinds: Array = [
		[fist_mesh(), block_mat(gold, 0.8), true],
		[cube_mesh(), block_mat(gold, 0.6, true), false],
		[cube_mesh(), block_mat(Color(0.6, 0.85, 1.0), 1.0), true],
	]
	for i in kinds.size():
		var mi := MeshInstance3D.new()
		mi.mesh = kinds[i][0]
		var m: StandardMaterial3D = kinds[i][1]
		if bool(kinds[i][2]):
			m.next_pass = outline_mat(Color(0.4, 0.25, 0.1), 0.8)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), at + right * (float(i) - 1.0) * 0.6)
	# 攒气 / 觉醒爆开的灵气（scripts/qi_fx.gd）：两种材质各摆一个
	var qn: Array = (load("res://scripts/qi_fx.gd") as GDScript).call("warm_nodes")
	for qi in qn.size():
		var qm: Node3D = qn[qi]
		holder.add_child(qm)
		qm.global_position = at + right * (float(qi) - 0.5) * 0.5 - Vector3.UP * 0.4
		qm.scale = Vector3.ONE * 0.2


## 以脚本路径和注册表对齐；有未登记的候选时保守走全量，避免把配置差异当成可裁剪。
static func _warm_select(kits: Array, only: Dictionary) -> Array:
	if only.is_empty():
		return kits
	var picked := kits.filter(func(k: Array) -> bool: return only.has(str(k[2])))
	return picked if picked.size() == only.size() else kits


## `[warm] hero_fx` 一行的正文（PF-11b 定的格式：按耗时降序取前 10 项，合计覆盖本批所有入口）
static func _warm_log(selected_n: int, kits_n: int, timings: Array[Array]) -> Dictionary:
	var total_us := 0
	for t: Array in timings:
		total_us += int(t[1])
	timings.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var top := PackedStringArray()
	for i in mini(10, timings.size()):
		top.append("%s %.2f ms" % [_warm_kit_name(timings[i][0]), float(timings[i][1]) * 0.001])
	var full := selected_n == kits_n
	return {"full": full, "log": "%s %d/%d 项｜建样合计 %.2f ms｜%s" % [
		"全量" if full else "裁剪", selected_n, kits_n, float(total_us) * 0.001, " · ".join(top)]}


static func _warm_kit(path: String, holder: Node3D, at: Vector3, right: Vector3) -> void:
	if not ResourceLoader.exists(path):
		return
	var ks: GDScript = load(path)
	if ks == null:
		return
	if ks.has_method("warm"):
		ks.call("warm", holder, at, right)
	if ks.has_method("warm_nodes"):
		# 保持原来的入树与摆放顺序，确保返回的样本能在黑幕后被镜头画到。
		var ns: Variant = ks.call("warm_nodes")
		_warm_place(ns, holder, at, right, 0)


## 把 warm_nodes 交出来的样本摆到镜头前（每行 8 个）；wi 是这一枚技能里已经摆了几个，返回摆完后的序号
static func _warm_place(ns: Variant, holder: Node3D, at: Vector3, right: Vector3, wi: int) -> int:
	if not ns is Array:
		return wi
	for n: Variant in ns:
		if n is Node3D:
			if (n as Node3D).get_parent() == null:
				holder.add_child(n)
			# 局内单技能样本先留在树外，等轮到绘制才摆到视口中央，不能对离树节点写全局变换。
			if holder.is_inside_tree():
				(n as Node3D).global_position = at + right * (float(wi % 8) - 3.5) * 0.5 + Vector3.UP * (0.6 + 0.4 * float(wi / 8))
			(n as Node3D).scale = Vector3.ONE * 0.25
			wi += 1
	return wi


# ---------- PF-11d：分帧预热 ----------
# 开机主城预热「推演新招」原来在 warm() 一次调用里把全部技能钩子的样本建完：手机档单帧 7.5–8.5 s（PF-55c 归因），
# Web 上整页卡死、加载进度不动。这里把同一份工作拆成子步骤队列，由 warmup.gd 每帧按 ≤ 40 ms 的预算做几步、画出来再清掉。
# 样本种类、数量、摆放和 warm() 一致；每枚技能的分项计时 = 它所有子步骤之和，日志格式不变。
# 子步骤（队列里的字典，"k" 是种类，"owner" 是计时归到哪枚技能的脚本路径）：
#   common  通用拳块 / 方块 / 灵气（warm() 开头那段，不计入分项，和以前一样）
#   deps    读一个脚本的 preload 依赖表（只解析源码、不编译），把还没进缓存的依赖各拆成一步，叶子先读
#   res     读一个资源（脚本编译 / 着色器读入）。以前它们在 load(kit) 时被 preload 链一口气连带读完，
#           PF-11b 分项里每枚传承约 0.25 s、雷神约 1 s，和脚本行数成正比，大头是这段编译
#   kit     load(kit)（依赖已在缓存）→ 按它有没有 warm / warm_nodes 排后续步骤
#   warm    kit.warm(holder, at, right)：化龙、金刚佛掌两枚手写的整段建样，内部拆不动，单独成一批（solo）
#   nodes   kit.warm_nodes() 并摆到镜头前
#   part    雷神这类按 IDS.WARM_BOOT 汇总子模块的技能：每个子模块的 warm_nodes 单独一步（和 kit.warm_nodes 逐个拼接的结果一致）
# 依赖拆分只在能读到 .gd 源码时做：导出包里脚本是二进制令牌（export_presets 的 script_export_mode=2），
# ResourceLoader.get_dependencies 读不了，按原样整条 load，结果一样只是那一步更长。

## 拆 preload 链（只在有 .gd 源码时生效）。第 2 轮（2026-12-10 审查）默认关：实测「读依赖」拆开后单步仍是每枚 kit_*.gd
## 自己的编译 400–650 ms，拆不开，反而多出约 0.4 s 源码解析；导出包本来也拆不了。探针 `--pf11d-deps` 可重新打开对照。
static var warm_split_deps := false
## 单步超过这么久记进分帧日志（规范 §2.5：分帧批 ≤ 40 ms）
const WARM_STEP_LONG_US := 40000
# 苍鸿三冷读会同时编译父类和天门。只拆这两条独立大分支，不在单线程导出里扫描整套依赖。
const SWORD_KIT := "res://scripts/heroes/kit_canghong3.gd"


# 单线程导出不能靠线程池卸载编译；get_dependencies 也未列出真实的脚本 preload 链（剑只排到自身一次 559 ms）。
# 这里只保存短名，解锁且停手后逐帧加载，未解锁的技能不会提前进入缓存。更新方式见 _tasks/perf/pf123_dependencies.py。
# 武器升级后剑招、拳法与化龙的依赖发生变化，按当前预载顺序同步，避免解锁时漏读或加载已删除的脚本。
const UNLOCK_FILES := {
	"fj_cast": "fj_mesh /heroes/cg_fx fj_fx fj_chill fj_clash fj_field fj_bolt /vivid/hud_kit_raid /dmg_pop fj_elem fj_array fj_proj fj_ctx fj_link",
	"kit_canghong3": "cg_mark_view cg_fx cam_glide cg_m1_fx cg_m1 cg_wave cg_yin cg_ult_cine /narmaya_slash kit_canghong2 cg_swarm cg_oath cg_screen cg_cine3 cg_qi_fx",
	"kit_dragon": "def_dragon cg_fx dragon_serpent dragon_body dragon_breath dragon_fx dragon_cine dragon_rider /inherit/inherit_cine /combat/combat_registry /vivid/slim_bar_3d /crit dragon_summon",
	"kit_zhenyue": "cam_glide sn_fx sn_hit cg_ruin sn_fin cg_screen sn_cine cg_fx cg_m1_fx cg_qi_fx",
	"kit_baixiao_yufeng": "def_baixiao_yufeng /heroes/cg_fx by_fx by_body look_baixiao_yufeng by_trail",
	"kit_baiyou_dunxing": "def_baiyou_dunxing /heroes/cg_fx bd_drv bd_fx bd_body look_baiyou_dunxing bd_decoy",
	"kit_canghai_mingzhu": "def_canghai_mingzhu /heroes/cg_fx /inherit/feipu_ningshuang/fn_spray /fajue/fj_mesh /fajue/fj_fx /inherit/feipu_ningshuang/fn_fx cm_fx cm_body cm_bubble look_canghai_mingzhu cm_shot",
	"kit_chiji_xuechi": "def_chiji_xuechi /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx cx_fx cx_body look_chiji_xuechi cx_pool cx_pulse",
	"kit_feihua_dunying": "def_feihua_dunying fd_petals /heroes/cg_fx fd_fx fd_body look_feihua_dunying fd_clone",
	"kit_feipu_ningshuang": "def_feipu_ningshuang /heroes/cg_fx fn_spray /fajue/fj_mesh /fajue/fj_fx fn_fx fn_body look_feipu_ningshuang fn_lane fn_mark fn_wall",
	"kit_fozhang": "def_fozhang faxiang /inherit/inherit_cine /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx fz_fx fz_body fz_palm fz_arm fz_mandorla fz_faxiang fz_sup fz_field",
	"kit_hongxian_tongxin": "def_hongxian_tongxin /heroes/cg_fx ht_fx ht_body look_hongxian_tongxin ht_thread",
	"kit_jinmang_poxie": "def_jinmang_poxie /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx jp_fx jp_body look_jinmang_poxie jp_dart jp_lock",
	"kit_kumu_huichunyin": "def_kumu_huichunyin /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx kh_fx kh_body look_kumu_huichunyin kh_reticle",
	"kit_leishen_zeus": "lz_ids",
	"kit_lihuo_hulu": "def_lihuo_hulu /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx /heroes/dragon_breath lh_fx lh_gourd look_lihuo_hulu lh_ball lh_field",
	"kit_liuli_huti": "def_liuli_huti /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx lh_fx lh_shield look_liuli_huti lh_pane",
	"kit_liuxia_fuxianling": "def_liuxia_fuxianling /heroes/cg_fx lf_ribbon lf_body look_liuxia_fuxianling lf_mark lf_fx",
	"kit_luoying_huifeng": "def_luoying_huifeng /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx lh_fx lh_body look_luoying_huifeng lh_dart",
	"kit_rongyan_bengquan": "def_rongyan_bengquan /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx /heroes/dragon_breath /heroes/dragon_fx rb_fx rb_body look_rongyan_bengquan rb_pool rb_rock rb_volcano /inherit/inherit_cine",
	"kit_tayun_bu": "def_tayun_bu /heroes/cg_fx tb_fx tb_body look_tayun_bu tb_cloud",
	"kit_tianluo_yinsi": "def_tianluo_yinsi /heroes/cg_fx ty_fx ty_body look_tianluo_yinsi ty_silk ty_trap ty_wrap ty_trail",
	"kit_tianyu_jianjue": "def_tianyu_jianjue /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx tj_fx tj_wings look_tianyu_jianjue tj_dart tj_aim",
	"kit_xuanfeng_pogang": "def_xuanfeng_pogang xp_wind xp_body look_xuanfeng_pogang /heroes/cg_fx xp_fx xp_badge",
	"kit_xuantie_benleiquan": "def_xuantie_benleiquan /heroes/cg_fx xb_bolt xb_fx xb_body look_xuantie_benleiquan xb_rush",
	"kit_xukong_sheshi": "def_xukong_sheshi /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx xs_fx xs_body look_xukong_sheshi xs_rift xs_stone",
	"kit_yinhun_ling": "def_yinhun_ling /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx yl_fx yl_body look_yinhun_ling",
	"kit_youzhang_shihun": "def_youzhang_shihun /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx /heroes/dragon_breath ys_fx ys_body look_youzhang_shihun ys_veil ys_cloud ys_head",
	"kit_zhenyue_shanyin": "def_zhenyue_shanyin /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx sy_fx sy_seal look_zhenyue_shanyin sy_peak",
	"kit_zhusha_pilidan": "def_zhusha_pilidan /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx /heroes/dragon_breath zp_fx zp_body look_zhusha_pilidan zp_pellet",
	"kit_zhuying_feixing": "def_zhuying_feixing /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx /heroes/dragon_breath /heroes/dragon_fx zf_fx zf_body look_zhuying_feixing zf_star",
	"kit_zidian_shuangzhan": "def_zidian_shuangzhan /heroes/dragon_serpent /heroes/dragon_body /heroes/cg_fx zs_fx zs_blades look_zidian_shuangzhan zs_beat"
}


## PF-123：局内没有黑幕，未知技能不能像入场一样退回全量，也不能调会挂主角、抢镜头或发声的整段 warm。
static func unlock_plan(path: String) -> Dictionary:
	if path.is_empty() or not ResourceLoader.exists(path):
		return {}
	var plan := warm_begin({path: true}, {"common": false, "skip_warm": true, "split_deps": true})
	if plan["order"] != [path]:
		return {}
	# 先读被依赖的模块，计划内保留引用直到目标技能本身和样本都已完成，避免逐帧装完立即丢缓存。
	var files := str(UNLOCK_FILES.get(path.get_file().get_basename(), ""))
	var jobs := []
	if not files.is_empty() and not ResourceLoader.has_cached(path):
		for stem: String in files.split(" ", false):
			var script := ("res://scripts" + stem if stem.begins_with("/") else path.get_base_dir().path_join(stem)) + ".gd"
			if not ResourceLoader.has_cached(script):
				jobs.append({"k": "res", "path": script, "owner": path})
		jobs.append({"k": "res", "path": path, "owner": path})
	plan["hold"] = []
	plan["queue"] = jobs + plan["queue"]
	return plan


# 剑的 warm_nodes 原本在一个空闲帧内合建五组样本。只拆已确认解锁的这一枚，沿用它已装载的模块，
# 不再读一次技能、不重复建样。若以后入口变更，任一钩子缺失就由调用方退回整套，不能预热半套。
static func _unlock_sword_nodes(kit: GDScript, path: String) -> Array:
	var modules := kit.get_script_constant_map()
	var jobs := []
	for key: String in ["K2", "Swarm", "QiFx", "Gate", "YinFx", "SkinFx", "ChargeWarm", "ScreenFx"]:
		var source := modules.get(key) as GDScript
		var hook := "warm_node" if key == "ScreenFx" else "warm_nodes"
		if source == null or not source.has_method(hook):
			return []
		# 开天门和阴魔斩的样本多，沿用模块自己的分组入口，不复制材质制作代码。
		if key in ["Gate", "YinFx"] and source.has_method("warm_group"):
			for group in 3:
				jobs.append({"k": "nodes", "owner": path, "path": source.resource_path, "module": source,
					"hook": "warm_group", "group": group})
		else:
			jobs.append({"k": "nodes", "owner": path, "path": source.resource_path, "module": source, "hook": hook})
	return jobs


## 建一份分帧预热计划。units：进度条按「通用样本 + 每枚技能」计几格
## opts（第 2 轮，主城空闲后台预热用）：
##   common = false     不建通用拳块 / 灵气（黑幕里已经建过）
##   skip_warm = true   不调 kit.warm()（化龙 / 佛掌的整段建样会往主角身上挂半龙挂件、出声、拿主镜头，只能在黑幕里做），
##                      跳过的记进 state["skipped"]；脚本读取和 warm_nodes 照做
static func warm_begin(only: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var kits := _all_kits()
	var selected := _warm_select(kits, only)
	var common := bool(opts.get("common", true))
	# 后台只拆自己的依赖，不能切换全局开关影响同时存在的黑幕计划。
	var split := bool(opts.get("split_deps", warm_split_deps))
	# 旧的解锁计划不传黑幕参数，显式用关闭值，避免把空值强转为布尔。
	var sword_entry := bool(opts.get("sword_entry", false)) and not split and selected.size() < kits.size()
	var queue: Array = [{"k": "common", "owner": "", "unit": true}] if common else []
	var order: Array = []
	for k: Array in selected:
		var path := str(k[2])
		order.append(path)
		var job := {"k": "kit", "path": path, "owner": path, "unit": true}
		if split:
			queue.append({"k": "deps", "path": path, "owner": path})
		elif sword_entry and path == SWORD_KIT and not ResourceLoader.has_cached(path):
			# 临时引用随主脚本步骤出队。失效、退场或计划取消时一并丢弃，不能借大厅常驻换进图速度。
			var pins := []
			for name: String in ["kit_canghong2.gd", "cg_oath.gd"]:
				var branch := path.get_base_dir().path_join(name)
				if not ResourceLoader.has_cached(branch):
					queue.append({"k": "res", "path": branch, "owner": path, "solo": true, "pins": pins})
			job["pins"] = pins
			job["solo"] = true
		queue.append(job)
	return {"queue": queue, "order": order, "kits_n": kits.size(), "us": {}, "wi": {}, "seen": {},
		"units": (1 if common else 0) + selected.size(), "units_done": 0, "steps": 0, "long": [], "kind_us": {},
		"skip_warm": bool(opts.get("skip_warm", false)), "skipped": [], "split_deps": split,
		"sword_entry": sword_entry}


static func warm_done(state: Dictionary) -> bool:
	return (state["queue"] as Array).is_empty()


## 下一步是不是要单独成批（化龙 / 金刚佛掌的 warm 拆不动，别和别的步骤挤一帧）
static func warm_solo(state: Dictionary) -> bool:
	var q: Array = state["queue"]
	return not q.is_empty() and bool((q[0] as Dictionary).get("solo", false))


## 做一个子步骤，返回耗时（微秒）
static func warm_next(state: Dictionary, holder: Node3D, at: Vector3, right: Vector3) -> int:
	var q: Array = state["queue"]
	if q.is_empty():
		return 0
	var step: Dictionary = q.pop_front()
	var kind := str(step["k"])
	var owner := str(step["owner"])
	var t0 := Time.get_ticks_usec()
	var follow: Array = []
	match kind:
		"common":
			_warm_common(holder, at, right)
		"deps":
			follow = _warm_deps(state, str(step["path"]), owner)
		"res":
			var p := str(step["path"])
			if not ResourceLoader.has_cached(p) and ResourceLoader.exists(p):
				var resource := load(p)
				if state.has("hold"):
					(state["hold"] as Array).append(resource)
				elif step.has("pins"):
					(step["pins"] as Array).append(resource)  # 跨帧等主脚本接手，避免提前释放后重读。
		"kit":
			follow = _warm_kit_steps(state, owner)
			# 单独载入的一步不和后面的整套实例化挤在同一帧；主脚本只借给这次实际建样。
			if step.has("pins") and not follow.is_empty():
				follow[0]["solo"] = true
		"warm":
			var ks: GDScript = load(owner)
			ks.call("warm", holder, at, right)
		"nodes":
			# 单技能拆出的屏幕样本返回一个节点，包装成数组仍走相同的摆放、逐件绘制和离场清理。
			var ks2: GDScript = step["module"] if step.has("module") else load(owner)
			var hook := str(step.get("hook", "warm_nodes"))
			var ns: Variant = ks2.call(hook, step["group"]) if step.has("group") else ks2.call(hook)
			state["wi"][owner] = _warm_place([ns] if hook == "warm_node" else ns, holder, at, right, int(state["wi"].get(owner, 0)))
		"part":
			var ids: GDScript = step["ids"]
			state["wi"][owner] = _warm_place(ids.call("soft", str(step["name"]), "warm_nodes", []), holder, at, right,
					int(state["wi"].get(owner, 0)))
	var us := Time.get_ticks_usec() - t0
	if owner != "":
		state["us"][owner] = int(state["us"].get(owner, 0)) + us
	state["kind_us"][kind] = int(state["kind_us"].get(kind, 0)) + us
	state["steps"] = int(state["steps"]) + 1
	if us > WARM_STEP_LONG_US:
		var what := kind
		if step.has("path") and kind != "kit":
			what += " " + str(step["path"]).get_file()
		elif kind == "part":
			what += " " + str(step["name"])
		(state["long"] as Array).append([("%s·%s" % [_warm_kit_name(owner), what]) if owner != "" else what, us])
	# 进度：一枚技能的最后一步做完才算一格；有后续步骤就把这一格交给最后那步
	if bool(step.get("unit", false)):
		if follow.is_empty():
			state["units_done"] = int(state["units_done"]) + 1
		else:
			(follow[-1] as Dictionary)["unit"] = true
	for i in range(follow.size() - 1, -1, -1):
		q.push_front(follow[i])
	return us


## 和 warm() 返回的 {"full", "log"} 一样（分项按 warm_begin 时的技能顺序汇总，再按耗时排序）
static func warm_result(state: Dictionary) -> Dictionary:
	var timings: Array[Array] = []
	for path: String in state["order"]:
		timings.append([path, int(state["us"].get(path, 0))])
	return _warm_log((state["order"] as Array).size(), int(state["kits_n"]), timings)


## 分帧日志的补充信息（单列一行，不改 `[warm] hero_fx` 那行）：子步骤数、各类步骤合计、超 40 ms 的单步
static func warm_split_log(state: Dictionary) -> String:
	var kinds := PackedStringArray()
	var names := {"common": "通用", "deps": "解析依赖", "res": "读依赖", "kit": "读技能脚本", "warm": "整段建样", "nodes": "建样", "part": "子模块建样"}
	for k: String in names:
		if state["kind_us"].has(k):
			kinds.append("%s %.1f ms" % [names[k], float(state["kind_us"][k]) * 0.001])
	var long: Array = (state["long"] as Array).duplicate()
	long.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var top := PackedStringArray()
	for i in mini(12, long.size()):
		top.append("%s %.1f ms" % [long[i][0], float(long[i][1]) * 0.001])
	var skipped: Array = state.get("skipped", [])
	return "%d 步（拆依赖 %s）｜%s｜超 40 ms 的单步 %d 个：%s%s" % [int(state["steps"]), "开" if bool(state.get("split_deps", warm_split_deps)) else "关",
		" · ".join(kinds), long.size(), " · ".join(top) if not top.is_empty() else "无",
		("｜跳过整段建样：" + "、".join(PackedStringArray(skipped))) if not skipped.is_empty() else ""]


## deps：读 path 的 preload 依赖表，没进缓存的依赖排在前面各自一步，最后读 path 本身
static func _warm_deps(state: Dictionary, path: String, owner: String) -> Array:
	var seen: Dictionary = state["seen"]
	if seen.has(path) or ResourceLoader.has_cached(path):
		return []
	seen[path] = true
	var follow: Array = []
	# 只在源码在的时候解析：导出包里是二进制令牌，按文本解析会刷 UTF-8 报错
	if FileAccess.file_exists(path):
		for d: String in ResourceLoader.get_dependencies(path):
			var dp := _warm_dep_path(d)
			if dp == "" or seen.has(dp) or ResourceLoader.has_cached(dp):
				continue
			if dp.get_extension() == "gd":
				follow.append({"k": "deps", "path": dp, "owner": owner})
			else:
				seen[dp] = true
				follow.append({"k": "res", "path": dp, "owner": owner})
	follow.append({"k": "res", "path": path, "owner": owner})
	return follow


## get_dependencies 的条目可能是「uid::类型::路径」或纯路径
static func _warm_dep_path(d: String) -> String:
	var p := d
	if d.contains("::"):
		var parts := d.split("::")
		p = parts[2] if parts.size() > 2 and parts[2] != "" else parts[0]
	if p.begins_with("uid://"):
		var id := ResourceUID.text_to_id(p)
		p = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
	return p if p.begins_with("res://") else ""


## kit：读技能脚本（依赖已在缓存，只剩它自己），按 _warm_kit 的顺序排后续步骤：先 warm，再 warm_nodes
static func _warm_kit_steps(state: Dictionary, path: String) -> Array:
	if not ResourceLoader.exists(path):
		return []
	var ks: GDScript = load(path)
	if ks == null:
		return []
	state["wi"][path] = 0
	var follow: Array = []
	if ks.has_method("warm"):
		if bool(state.get("skip_warm", false)):
			(state["skipped"] as Array).append(_warm_kit_name(path))
		else:
			follow.append({"k": "warm", "owner": path, "solo": true})
	if ks.has_method("warm_nodes"):
		# 只有 unlock_plan 才持有 hold，黑幕和大厅的批次预算、挂载坐标及整套预热都不变。
		if state.has("hold") and path == SWORD_KIT:
			var sword := _unlock_sword_nodes(ks, path)
			if not sword.is_empty():
				follow.append_array(sword)
				return follow
		var ids := _warm_parts_ids(ks)
		if ids == null:
			# 脚本无静态持有时可能在让帧后退出缓存，建样步骤直接沿用装载结果。
			follow.append({"k": "nodes", "owner": path, "module": ks} if path == SWORD_KIT and state.get("sword_entry", false) else {"k": "nodes", "owner": path})
		else:
			var cm := ids.get_script_constant_map()
			var dir := str(cm.get("DIR", ""))
			var files: Dictionary = cm.get("SCRIPTS", {}) if cm.get("SCRIPTS", {}) is Dictionary else {}
			for n: Variant in cm["WARM_BOOT"]:
				# 子模块脚本也先拆 preload 链再建样（IDS.soft 里 load 时就直接命中缓存）
				if bool(state.get("split_deps", warm_split_deps)) and dir != "" and files.has(n):
					follow.append({"k": "deps", "path": dir + str(files[n]), "owner": path})
				follow.append({"k": "part", "owner": path, "ids": ids, "name": str(n)})
	return follow


## 雷神宙斯的 kit.warm_nodes() 就是按 IDS.WARM_BOOT 逐个 IDS.soft(名, "warm_nodes") 拼起来（kit_leishen_zeus.gd）；
## 认这个约定（有 IDS 常量、IDS 有 WARM_BOOT 和 soft）就逐模块拆，否则返回 null 走整段 warm_nodes。
## 风险：若以后 kit.warm_nodes 在模块之外另加东西，这里要同步。
static func _warm_parts_ids(ks: GDScript) -> GDScript:
	var ids: Variant = ks.get_script_constant_map().get("IDS")
	if not ids is GDScript:
		return null
	var gs := ids as GDScript
	if not gs.get_script_constant_map().get("WARM_BOOT") is Array or not gs.has_method("soft"):
		return null
	return gs


static func _warm_kit_name(path: String) -> String:
	match path.get_file().get_basename():
		"kit_zhenyue": return "镇岳"
		"kit_canghong2": return "苍鸿"
		# 三代剑术不在传承名录里，单独标出才能在冷载和建样日志里找到对应的长帧。
		"kit_canghong3": return "苍鸿三"
		"kit_dragon": return "化龙"
		"kit_fozhang": return "金刚佛掌"
		"fj_cast": return "法诀"
	# 自动登记的文件名对应传承名录，日志沿用玩家在图鉴里看到的名字。
	return preload("res://scripts/inherit/inherit_defs.gd").name_of(path.get_file().get_basename().trim_prefix("kit_"))
