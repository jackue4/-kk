extends Node3D
## 搜打撤的地面掉落：单件物品或箱子（其他修士 / Boss / 精英掉的、搜点搜出来的，一次给出多件）。
## 2026-11-20 起都不自动拾取：走近了界面上列出来，玩家点「拾取」（raid_manager.pick_up / raid_hud.gd 的拾取面板）。
## 造型用资源库的模型（creature_model.gd）：Boss 遗藏 = 大宝箱、精英遗物 = 小宝箱、修士的储物袋 = 锦囊；
##   单件：法器 = 钱袋、丹药 = 一颗按品阶染色的丹丸（破境丹大一圈）、灵材 = 聚宝盆 / 兽骨、灵草 = 各区域的灵草模型、符箓 = 卷轴。
##   模型缺失时退回按品阶染色的小方块。
## 品阶怎么看：底下一圈按品阶染色的法阵光 + 模型轮廓泛光；法宝及以上再立一道细光柱，远处也看得见。
## 拾取判定由 raid_manager.gd 统一做（不给每个掉落物挂碰撞体）。
## 2026-11-27 上古传承（DESIGN §十三）：单件的传承材料 / 碎片（kind inh_mat / inh_shard）不用模型，用界面图标做朝向镜头的公告板
##   （_build_inh：图标 + 浅色描边 + 扫光、背后慢转的光晕、脚下一圈材料色 / 品阶色的法阵光；落地弹一下、悬浮上下浮），
##   走近了被吸过去（raid_manager._update_pickups 设 fly_to → 飞到身上调 pick_up，不进背包、直接记账）。宝箱照旧是宝箱。
## 2026-12-01 法诀的功法（kind fj_item / fj_xinfa / fj_hint，scripts/fajue/fj_world.gd）也走这一路：图标（先是占位图）+ 下面一行名字。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Models := preload("res://scripts/creature_model.gd")
const OVERLAY := preload("res://shaders/creature_overlay.gdshader")
const RING := preload("res://shaders/mob_ring.gdshader")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const INH_ICON := preload("res://shaders/inherit_drop_icon.gdshader")
const INH_HALO := preload("res://shaders/inherit_drop_halo.gdshader")
const INH_RING := preload("res://shaders/inherit_drop_ring.gdshader")      # = mob_ring + fog_disabled（兼容渲染器里不出方片）
const INH_ICON_M := 1.3       # 图标边长（米；图里四周有留白，实物约 1.1 米）：和别的单件掉落差不多大，远处着色器里再放大
const INH_Y := 0.7            # 图标中心离 _box 的高度（_box 自己再浮 0.5 米上下）

var item: Dictionary = {}     # 单件物品
var items: Array = []         # 箱子里的东西（非空 = 箱子）
var title := ""               # 箱子的名字（"韩立的储物袋"）
var open_t := 0.0             # 箱子已读条时间
var grace := 0.0              # 刚丢下 / 刚掉出来的一小段时间不拾取
var base_y := 0.0

var _box: Node3D              # 转动 / 浮动的那个节点（模型或方块挂在它下面）
var _t := 0.0
## 2026-11-27 传承材料 / 碎片的图标掉落
var fly_to: Node3D = null     # 被吸向谁（raid_manager 设；飞到了就调它的 pick_up）
var _inh := ""                # "inh_mat" / "inh_shard"（单件）；"" = 别的掉落
var _pop_t := 0.0             # 落地弹出的计时
var _fly_t := 0.0
var _fly_sent := false

## 2026-11-30 开箱爆出（raid_manager.spill）：从箱子上方抛出去、沿一条事先算好的弧线落到定好的落点，再小跳两下停稳。
## 不做真物理（用户：「不需要做真物理，模拟一下掉下来的效果即可」）——落点和地面高度出手时就定了，整段是一条连续的曲线，
## 最后一帧正好是平时悬浮的姿势（模型离地 0.5 米、绕竖轴慢转），落地后不会再「瞬移调一下」。
var _air := false
var _fly := 0.0               # 已飞的时间
var _fly_dur := 1.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO       # 落点（脚底，已贴地）
var _apex := 3.0              # 主弧最高点比两端高多少
var _spin := 0.0              # 出手时额外的自转（落地前收到 0）
var _tilt := Vector3.ZERO     # 出手时的翻滚角（落地前收到 0）
var _hopped := 0
var land_grace := 0.2         # 落稳以后多久才能拾 / 被吸（_drop_item 把原来给的 grace 传进来：背包满了换下来的那件要晚一点才能再捡）
var _streak: MeshInstance3D = null
const MAIN_T := 0.62          # 主弧占整段的比例；后面是两下小跳
static var _pill_mats := {}   # 品阶 → 丹丸材质
static var _inh_mats := {}    # "mat:<k>" / "shard:<t>" → [图标材质, 光晕材质]（同一种共用，第一次用到时建）


## 单件的传承材料 / 碎片（图标掉落，走近了吸过去）
func is_inh() -> bool:
	return _inh != "" or (not is_chest() and _icon_kind(str(item.get("kind", ""))))


## 用图标公告板、走近了吸过来的那几类：上古传承的材料 / 碎片、法诀的功法
static func _icon_kind(k: String) -> bool:
	return k.begins_with("inh_") or k.begins_with(FjWorld.PREFIX)


func is_chest() -> bool:
	return not items.is_empty()


## §二十五（2026-12-08）：旁边又掉了同种的、并进这一堆（raid_manager._inh_merge）——图标公告板再小弹一下，告诉玩家「这堆变多了」
func bump() -> void:
	if _inh != "" and not _air and fly_to == null:
		_pop_t = minf(_pop_t, 0.16)


func tier() -> int:
	if is_chest():
		var best := 0
		for it: Dictionary in items:
			best = maxi(best, int(it["tier"]))
		return best
	return int(item.get("tier", 0))


## [模型名, 最长边缩到多少米]
func _look() -> Array:
	# 2026-11-20 用户要求掉落物大一点（不再自动拾取，要看得清是什么、走过去点拾取）：普遍放大约一半
	if is_chest():
		if title.ends_with("储物袋"):
			return ["pouch", 1.4]
		return ["chest", 1.5 if title == "精英的遗物" or title.ends_with("搜得") else 2.2]
	match str(item.get("kind", "")):
		"key":
			return ["pearl", 0.95]      # 破境丹：大一圈的丹丸
		"mat":
			return ["bone" if int(item.get("region", 0)) % 2 == 0 else "bowl", 1.25]
		"herb":
			return [str(Items.HERB_MODELS[clampi(int(item.get("region", 0)), 0, 4)]), 1.2]
		"tool":
			return ["scroll", 1.05]
	return ["purse", 1.25]


func _ready() -> void:
	_t = randf() * 6.0
	_inh = str(item.get("kind", "")) if not is_chest() and _icon_kind(str(item.get("kind", ""))) else ""
	var col: Color = Data.TIER_COLORS[tier()] if _inh == "" else _inh_col()
	var chest := is_chest()
	_box = Node3D.new()
	add_child(_box)
	var look := _look()
	var info: Dictionary = {} if _inh != "" else Models.place(str(look[0]), _box, false)      # 2026-11-27：传承材料 / 碎片不用模型
	if _inh != "":
		_build_inh(col)
	elif info.is_empty():
		_build_block(col, chest)
	else:
		var root: Node3D = info["root"]
		var bb: AABB = info["aabb"]
		var k := float(look[1]) / maxf(maxf(bb.size.x, bb.size.y), maxf(bb.size.z, 0.01))
		root.scale = Vector3.ONE * k
		var c := bb.get_center()
		root.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)
		if str(look[0]) == "pearl":
			# 丹丸：整颗按品阶染色
			if not _pill_mats.has(tier()):
				var pm := StandardMaterial3D.new()
				pm.albedo_color = col.lerp(Color.WHITE, 0.25)
				pm.roughness = 0.3
				pm.emission_enabled = true
				pm.emission = col
				pm.emission_energy_multiplier = 0.7
				_pill_mats[tier()] = pm
			for mi: MeshInstance3D in info["meshes"]:
				mi.material_override = _pill_mats[tier()]
		else:
			var ov := ShaderMaterial.new()
			ov.shader = OVERLAY
			ov.set_shader_parameter("tint", col)
			ov.set_shader_parameter("rim", 0.45 + 0.15 * float(tier()))
			for mi: MeshInstance3D in info["meshes"]:
				mi.material_overlay = ov
	# 底下一圈品阶色的法阵光
	var ring := MeshInstance3D.new()
	var rp := PlaneMesh.new()
	var rr := (1.8 if chest else 0.85) + 0.06 * float(tier())
	rp.size = Vector2(rr * 2.0, rr * 2.0)
	ring.mesh = rp
	var rm := ShaderMaterial.new()
	rm.shader = RING
	rm.set_shader_parameter("tint", col)
	rm.set_shader_parameter("power", 0.9 if chest else 0.7)
	rm.set_shader_parameter("spokes", 6.0 if chest else 0.0)
	if _inh != "":
		# 传承碎片：内圈断成 8 段慢慢转；传承材料：整圈（同色系的灵晶 / 玄阶碎片远看也靠圈的形状分开）
		var shard_ring := _inh == InhDefs.KIND_SHARD
		rm.shader = INH_RING
		rm.set_shader_parameter("tint", col)
		rm.set_shader_parameter("spokes", 8.0 if shard_ring else 0.0)
		rm.set_shader_parameter("power", (0.8 + 0.06 * float(tier())) if shard_ring else 0.75)
	ring.material_override = rm
	ring.position.y = 0.1
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	if chest or tier() >= 2:
		# 细光柱：一片朝天的加色面片（十字两片）
		for i in 2:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.22 if not chest else 0.4, 9.0 if not chest else 16.0)
			q.mesh = qm
			var lm := StandardMaterial3D.new()
			lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			lm.cull_mode = BaseMaterial3D.CULL_DISABLED
			lm.albedo_color = Color(col.r, col.g, col.b, 0.35)
			q.material_override = lm
			q.position.y = qm.size.y * 0.5
			q.rotation.y = PI * 0.5 * float(i)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(q)
	if chest and Vfx.font != null:
		var l := Label3D.new()
		l.text = title
		l.font = Vfx.font
		l.font_size = 40
		l.pixel_size = 0.006
		l.outline_size = 8
		l.modulate = Color.WHITE.lerp(col, 0.5)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.position.y = 2.6
		add_child(l)


## 老造型：按品阶染色的小方块（模型缺失时用）
func _build_block(col: Color, chest: bool) -> void:
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.6, 0.6) if chest else Vector3(0.36, 0.36, 0.36)
	box.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.26, 0.18) if chest else col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.5 if chest else 1.1
	box.material_override = m
	box.position.y = bm.size.y * 0.5
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box.add_child(box)


## 从箱子里抛出来：from 出手点，to 落点（已贴地的脚底位置），dur 整段时长
func launch_to(from: Vector3, to: Vector3, dur := 1.0, apex := 3.0) -> void:
	_air = true
	_fly = 0.0
	_fly_dur = dur
	_from = from
	_to = to
	_apex = apex
	_hopped = 0
	_spin = randf_range(6.0, 11.0) * (1.0 if randf() < 0.5 else -1.0)
	_tilt = Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
	grace = 999.0
	global_position = from
	for c: Node in get_children():
		if c != _box and c is Node3D:
			(c as Node3D).visible = false
	if not Vfx.lite or randf() < 0.5:
		_streak = Vfx.persistent_sprite(Data.TIER_COLORS[tier()] if _inh == "" else _inh_col(), 2)


func _col() -> Color:
	return Data.TIER_COLORS[tier()] if _inh == "" else _inh_col()


## 位置 = 水平按缓出走到落点 + 竖直一条主抛物线，之后两下越来越小的跳（都落回同一个落点，不再左右挪）
func _tick_air(dt: float) -> void:
	_fly += dt
	var u := clampf(_fly / _fly_dur, 0.0, 1.0)
	var um := clampf(u / MAIN_T, 0.0, 1.0)
	var h := Vector3(_from.x, 0.0, _from.z).lerp(Vector3(_to.x, 0.0, _to.z), 1.0 - pow(1.0 - um, 1.6))
	var y: float
	if u < MAIN_T:
		# 两端高度不同的抛物线：从出手点升到 apex、落到落点
		var y0 := _from.y
		var y1 := _to.y
		var top := maxf(y0, y1) + _apex
		var a := sqrt(maxf(top - y0, 0.01))
		var b := sqrt(maxf(top - y1, 0.01))
		var tp := a / (a + b)       # 顶点在主弧的哪个时刻
		if um < tp:
			var k := um / tp
			y = top - (top - y0) * (1.0 - k) * (1.0 - k)
		else:
			var k2 := (um - tp) / (1.0 - tp)
			y = top - (top - y1) * k2 * k2
	else:
		# 小跳：第一下高 0.45 米、第二下 0.14 米
		var v := (u - MAIN_T) / (1.0 - MAIN_T)
		var hop := 0.62
		var hh := 0.45
		var w := v / hop
		if v >= hop:
			hh = 0.14
			w = (v - hop) / (1.0 - hop)
		y = _to.y + hh * 4.0 * w * (1.0 - w)
		var idx := 1 if v < hop else 2
		if idx > _hopped:
			_hopped = idx
			if idx == 1:
				_touch(1.0)
			else:
				_touch(0.5)
	var prev := global_position
	global_position = Vector3(h.x, y, h.z)
	# 模型：翻滚角和额外自转随时间收掉，最后正好落成平时的姿势（离地 0.5 米、绕竖轴慢转）
	var settle := 1.0 - u
	var s2 := settle * settle
	if _inh == "":
		_box.rotation = Vector3(_tilt.x * s2 * sin(_fly * 9.0), _t * 1.8 + _spin * s2 * _fly_dur * 0.35, _tilt.z * s2 * cos(_fly * 7.0))
		_box.position.y = 0.5 + sin(_t * 2.4) * 0.1 * (1.0 - s2)
	if _streak != null and is_instance_valid(_streak):
		var vel := (global_position - prev) / maxf(dt, 1e-3)
		var sp := vel.length()
		_streak.visible = u < MAIN_T and sp > 1.0
		if _streak.visible:
			Vfx.place_streak(_streak, global_position + Vector3.UP * 0.5 - vel * 0.03, vel / sp, clampf(sp * 0.08, 0.3, 1.3), 0.22)
	if u >= 1.0:
		global_position = _to
		_land(_col())


## 碰地那一下：第一下扬一点尘土 + 一圈细环
func _touch(k: float) -> void:
	if Vfx.mute >= 1:
		return
	if k >= 1.0 and Vfx.mute < 2:
		Vfx.dust(_to + Vector3.UP * 0.05, 4, 1.6, 0.6)
	var r := Vfx.marker_sprite(Color.WHITE.lerp(_col(), 0.5), 1, 0.25)
	r.global_position = _to + Vector3.UP * 0.08
	Vfx._fade(r, Vector3.ONE * (1.3 * k + 0.4), 0.28)


## 落稳：脚下的圈 / 光柱从小长出来，过一小会儿才能拾取（模型姿势已经在曲线里收好了，这里不再动它）
func _land(_c: Color) -> void:
	_air = false
	grace = maxf(land_grace, 0.2)
	base_y = global_position.y
	if _streak != null and is_instance_valid(_streak):
		_streak.queue_free()
	_streak = null
	var tw := create_tween()
	tw.set_parallel(true)
	for c: Node in get_children():
		if c != _box and c is Node3D:
			var n3 := c as Node3D
			var s0 := n3.scale
			n3.scale = Vector3(s0.x * 0.05, s0.y, s0.z * 0.05) if n3.position.y > 1.0 else s0 * 0.05
			n3.visible = true
			tw.tween_property(n3, "scale", s0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _exit_tree() -> void:
	if _streak != null and is_instance_valid(_streak):
		_streak.queue_free()


func _process(dt: float) -> void:
	_t += dt
	if _air:
		_tick_air(dt)
		if _inh == "" and not is_chest():
			return
	grace -= dt
	if _inh != "":
		_inh_tick(dt)
	elif is_chest():
		# 箱子落地不转；正在开的时候抖动、鼓起来
		var k := clampf(open_t * 2.0, 0.0, 1.0)
		_box.rotation.y = sin(_t * 0.5) * 0.25 + sin(_t * 31.0) * 0.05 * k
		_box.scale = Vector3.ONE * (1.0 + 0.08 * k * (0.5 + 0.5 * sin(_t * 14.0)))
		_box.position.y = 0.05
	else:
		_box.rotation.y = _t * 1.8
		_box.position.y = 0.5 + sin(_t * 2.4) * 0.1


# ---------- 2026-11-27 上古传承：材料 / 碎片的图标掉落（DESIGN §十三）----------

static var _inh_quad: QuadMesh
static var _inh_halo_quad: QuadMesh


## 材料色（兽骨骨白 / 灵晶冰蓝 / 古魂幽紫）；碎片 = 品阶色
func _inh_col() -> Color:
	if _inh.begins_with(FjWorld.PREFIX):
		return Data.TIER_COLORS[clampi(int(item.get("tier", 0)), 0, 4)]
	if _inh == InhDefs.KIND_SHARD:
		return InhDefs.tier_col(clampi(int(item.get("tier", 0)), 0, InhDefs.TIERS.size() - 1))
	return InhDefs.mat_col(str(item.get("id", "")))


## 图标公告板 + 背后的光晕（材质按材料 / 碎片品阶共用；脚下法阵光、法宝阶以上的光柱照 _ready 后面那段画）
func _build_inh(col: Color) -> void:
	var shard := _inh == InhDefs.KIND_SHARD
	var fj := _inh.begins_with(FjWorld.PREFIX)
	var t := clampi(int(item.get("tier", 0)), 0, InhDefs.TIERS.size() - 1)
	var key := ("shard:%d" % t) if shard else ("mat:" + str(item.get("id", "")))
	if fj:
		key = "fj:%s:%s" % [_inh, str(item.get("id", ""))]
	if fj and not _inh_mats.has(key):
		# 功法：图标原色（占位图是一张卷轴）、描边和光晕按品阶；心法 / 残谱的光芒多一些
		var im2 := ShaderMaterial.new()
		im2.shader = INH_ICON
		im2.set_shader_parameter("icon", FjWorld.tex(item))
		im2.set_shader_parameter("tint", Color.WHITE)
		im2.set_shader_parameter("rim_col", Color(Color(1.0, 0.97, 0.9).lerp(col, 0.5), 0.95))
		im2.set_shader_parameter("shine", 0.8 + 0.1 * float(t))
		im2.set_shader_parameter("lift", INH_ICON_M * 0.5)
		im2.render_priority = 1
		var rare := _inh != FjWorld.PREFIX + "item"
		var hm2 := ShaderMaterial.new()
		hm2.shader = INH_HALO
		hm2.set_shader_parameter("tint", col)
		hm2.set_shader_parameter("power", 0.62 + 0.12 * float(t) + (0.12 if rare else 0.0))
		hm2.set_shader_parameter("rays", 6.0 if rare else 4.0)
		hm2.set_shader_parameter("ray_amt", 0.2 + 0.25 * float(t) + (0.3 if rare else 0.0))
		hm2.set_shader_parameter("lift", INH_ICON_M * 0.5)
		hm2.set_shader_parameter("ground_off", 0.5 + INH_Y)
		_inh_mats[key] = [im2, hm2]
	if not _inh_mats.has(key):
		var tx: Texture2D = null
		var tinted := true
		if shard:
			var st: Array = InhDefs.shard_tex_tier(t)
			tx = st[0]
			tinted = bool(st[1])
		else:
			tx = InhDefs.mat_tex(str(item.get("id", "")))
		if tx == null and ResourceLoader.exists("res://assets/ui/icon_pouch.png"):
			tx = load("res://assets/ui/icon_pouch.png") as Texture2D      # 图缺了：储物袋图标兜底（同拾取卡片）
		var im := ShaderMaterial.new()
		im.shader = INH_ICON
		im.set_shader_parameter("icon", tx)
		im.set_shader_parameter("tint", Color.WHITE if tinted else col.lerp(Color.WHITE, 0.15))
		im.set_shader_parameter("rim_col", Color(Color(1.0, 0.97, 0.9).lerp(col, 0.35), 0.95))
		im.set_shader_parameter("shine", 0.8 + 0.1 * float(t) if shard else 0.85)
		im.set_shader_parameter("lift", INH_ICON_M * 0.5)
		im.render_priority = 1
		# 光晕按稀有度（2026-11-27 复核：常见的兽骨别和玄阶碎片一样亮）：兽骨只有一团柔光、灵晶淡淡几道、古魂 / 碎片光芒按品阶加
		var mk := str(item.get("id", ""))
		var hp := [0.75 + 0.12 * float(t), 8.0, 0.45 + 0.15 * float(t)] if shard else \
				([0.5, 6.0, 0.0] if mk == "shougu" else ([0.62, 4.0, 0.35] if mk == "lingjing" else [0.8, 6.0, 1.0]))
		var hm := ShaderMaterial.new()
		hm.shader = INH_HALO
		hm.set_shader_parameter("tint", col)
		hm.set_shader_parameter("power", float(hp[0]))
		hm.set_shader_parameter("rays", float(hp[1]))
		hm.set_shader_parameter("ray_amt", float(hp[2]))
		hm.set_shader_parameter("lift", INH_ICON_M * 0.5)
		hm.set_shader_parameter("ground_off", 0.5 + INH_Y)
		_inh_mats[key] = [im, hm]
	if _inh_quad == null:
		_inh_quad = QuadMesh.new()
		_inh_quad.size = Vector2.ONE * INH_ICON_M
		_inh_halo_quad = QuadMesh.new()
		_inh_halo_quad.size = Vector2.ONE * INH_ICON_M * 2.1
	var mats: Array = _inh_mats[key]
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = _inh_halo_quad if i == 0 else _inh_quad
		mi.material_override = mats[0 if i == 1 else 1]
		mi.position.y = INH_Y
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0      # 公告板在顶点着色器里转向镜头、远处还放大（往上长）：包围盒放宽，别在画面边上被剔掉
		# 神识（shen_shi._sources）别给这两片描透视影子 / 描边：它的影子网格不朝向镜头，扫一下就是一块斜着的大方片
		mi.set_meta("shenshi_ghost", true)
		_box.add_child(mi)
	if fj and Vfx.font != null:
		# 功法：图标下面一行名字（占位图都是同一张卷轴，远远地靠名字认；以后换成一条一张的卡面也留着）
		var nl := Label3D.new()
		nl.text = str(item.get("name", ""))
		nl.font = Vfx.font
		nl.font_size = 56
		nl.pixel_size = 0.0105
		nl.outline_size = 14
		nl.outline_modulate = Color(0.04, 0.03, 0.03, 0.9)
		nl.modulate = Color(1.0, 0.97, 0.9).lerp(col, 0.45)
		nl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nl.fixed_size = false
		nl.position.y = INH_Y - INH_ICON_M * 0.5 - 0.2
		nl.set_meta("shenshi_ghost", true)
		_box.add_child(nl)
	# 落地弹出从很小长起；预热 / 自检摆的（grace 999）直接是原大，不弹
	_pop_t = 1.0 if grace > 100.0 else 0.0
	_box.scale = Vector3.ONE * (1.0 if grace > 100.0 else 0.05)
	_box.position.y = 0.5


## 落地弹一下（0.42 秒：从小长到略过冲、往上一抛再落回）→ 悬浮上下浮；被吸走时加速飞向身上、越近越小，到了调 raid_manager.pick_up
func _inh_tick(dt: float) -> void:
	_pop_t += dt
	var pk := clampf(_pop_t / 0.42, 0.0, 1.0)
	var x := pk - 1.0
	var s := 1.0 + 2.70158 * x * x * x + 1.70158 * x * x      # easeOutBack
	var toss := sin(pk * PI) * 0.75
	var bob := sin(_t * 2.2) * 0.12
	if fly_to != null and is_instance_valid(fly_to):
		if _fly_t == 0.0:
			# 被吸走的那一刻：脚下的法阵光 / 光柱 0.1 秒缩没（只让图标飞，别拖着地上的圈一起滑到人脚下）
			for c: Node in get_children():
				if c != _box and c is Node3D and (c as Node3D).visible:
					var tw := (c as Node3D).create_tween()
					tw.tween_property(c, "scale", Vector3.ONE * 0.01, 0.1)
					tw.tween_callback((c as Node3D).hide)
		_fly_t += dt
		var tgt: Vector3 = fly_to.call("center") if fly_to.has_method("center") else fly_to.global_position + Vector3.UP
		var me := global_position + Vector3(0.0, 0.5 + INH_Y, 0.0)
		var d := me.distance_to(tgt)
		var step := (5.0 + 34.0 * _fly_t) * dt
		if d > 0.001:
			global_position += (tgt - me) * minf(step / d, 1.0)
		s *= clampf(d / 2.2, 0.4, 1.0)
		toss = 0.0
		bob = 0.0
		if d < 0.65 and not _fly_sent:
			_fly_sent = true
			var mgr := get_parent()
			if mgr != null and mgr.has_method("pick_up"):
				mgr.call("pick_up", self, -1)
	_box.position.y = 0.5 + toss + bob
	_box.scale = Vector3.ONE * maxf(s, 0.05)
