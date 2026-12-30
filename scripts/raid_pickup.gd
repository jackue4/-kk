extends Node3D
## 搜打撤的地面掉落：单件物品或箱子（其他修士 / Boss / 精英掉的、搜点搜出来的，一次给出多件）。
## 2026-11-20 起都不自动拾取：走近了界面上列出来，玩家点「拾取」（raid_manager.pick_up / raid_hud.gd 的拾取面板）。
## 造型用资源库的模型（creature_model.gd）：Boss 遗藏 = 大宝箱、精英遗物 = 小宝箱、修士的储物袋 = 锦囊；
##   单件：法器 = 钱袋、能晶 = 各区一种结晶、异植 = 各区一种植物、符箓 = 卷轴（2026-12-10 丹药 / 破境丹删了）。
##   模型缺失时退回按品阶染色的小方块。
## 品阶怎么看：底下一圈按品阶染色的法阵光 + 模型轮廓泛光 + 一道品阶色的细光柱（2026-12-14 起每件都立，越高阶越高越讲究；scripts/loot_beam.gd）。
## 拾取判定由 raid_manager.gd 统一做（不给每个掉落物挂碰撞体）。
## 单件的传承份数（kind inh_copy，联机局内由 net_v2/raid_view.gd 摆）不用模型，用那枚传承的图标做朝向镜头的公告板
##   （_build_inh：图标 + 浅色描边 + 扫光、背后慢转的光晕、下面一行名字、脚下一圈品阶色的法阵光；落地弹一下、悬浮上下浮），
##   不占背包格。宝箱照旧是宝箱。
## 2026-12-01 法诀的功法（kind fj_item / fj_xinfa / fj_hint，scripts/fajue/fj_world.gd）也走这一路：图标（先是占位图）+ 下面一行名字，
##   走近了被吸过去（raid_manager._update_pickups 调 pick_up，不进背包、直接记账）。
## 2026-12-10 装备（EQ-02）：单件装备落在地上 = 它那个部位的模型（assets/creatures/gear_<部位>.glb，miniw_assets 占位：徽章 闪电核心 /
##   手套 聚物手套 / 腕表 收音机 / 核心 星站能源核心 / 护目镜 氧气面罩），贴图换成按品质染好的那张（gear_<部位>_q<品质>.png，
##   _tasks/gear/make_gear_drop_tex.py 出），整件是品质色；外面照旧一圈品质色的光、稀有起立细光柱。美术的模型来了换 glb 再重染一遍贴图即可。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Models := preload("res://scripts/creature_model.gd")
const OVERLAY := preload("res://shaders/creature_overlay.gdshader")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const LootBeam := preload("res://scripts/loot_beam.gd")
const Quality := preload("res://scripts/quality.gd")
const INH_ICON := preload("res://shaders/inherit_drop_icon.gdshader")
const INH_HALO := preload("res://shaders/inherit_drop_halo.gdshader")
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
## 2026-11-27 图标掉落（传承份数 / 功法）
var fly_to: Node3D = null     # 被吸向谁（raid_manager 设；飞到了就调它的 pick_up）
var _inh := ""                # 图标掉落的 kind："inh_copy" / "fj_*"（单件）；"" = 别的掉落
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
const LEAN_SEE := 120.0       # 电脑「流畅」档：单件掉落的模型和法阵圈画到多远（米），再远只留光柱
const MAIN_T := 0.62          # 主弧占整段的比例；后面是两下小跳
static var _inh_mats := {}    # "<kind>:<id>" → [图标材质, 光晕材质]（同一种共用，第一次用到时建）
## 装备掉落：各部位模型最长边缩到多少米（手套 / 护目镜扁长，给大一点）
const GEAR_DROP_M := {"badge": 1.3, "glove": 1.2, "watch": 1.1, "core": 0.95, "goggle": 1.25}
static var _gear_mesh := {}   # "部位|品质" → [染好色的 Mesh…]（按模型里 MeshInstance3D 的顺序；同一部位同一品质共用）


## 单件的图标掉落（走近了吸过去）
func is_inh() -> bool:
	return _inh != "" or (not is_chest() and _icon_kind(str(item.get("kind", ""))))


## 用图标公告板、走近了吸过来的那几类：传承份数、法诀的功法
static func _icon_kind(k: String) -> bool:
	return k == InhDefs.KIND_COPY or k.begins_with(FjWorld.PREFIX)


func is_chest() -> bool:
	return not items.is_empty()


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
		"mat":
			return [str(Items.MAT_MODELS[clampi(int(item.get("region", 0)), 0, 4)]), 1.1]      # 2026-12-10 能晶：每区一种结晶（原来兽骨 / 聚宝盆）
		"herb":
			return [str(Items.HERB_MODELS[clampi(int(item.get("region", 0)), 0, 4)]), 1.2]
		"tool":
			return ["scroll", 1.05]
		"gear":
			var sl := _gear_slot()
			return ["gear_" + sl, float(GEAR_DROP_M.get(sl, 1.1))]
	return ["purse", 1.25]


## 装备的部位（老档没有部位的当「核心」）
func _gear_slot() -> String:
	var sl := str(Items.Gear.slot_of(item))
	return sl if GEAR_DROP_M.has(sl) else "core"


## 会掉在地上的每一种模型先备好（黑幕下由 warmup.gd 调，一帧一种）：头一次掉落才去读模型，正好卡在打架的时候。
## 装备连五档染色一起备，复制网格要等显卡读回，单次十几毫秒
static func stock(host: Node) -> void:
	var box := Node3D.new()
	box.visible = false
	host.add_child(box)
	var keys: Array = ["chest", "pouch", "purse", "scroll"] + Items.MAT_MODELS + Items.HERB_MODELS
	for sl: String in GEAR_DROP_M:
		keys.append("gear_" + sl)
	# 拾取卡上的图标跟着模型带：走近一堆掉落时几张图一起现解，界面要停一下。装备的一帧两张（九种套装 × 五个部位）
	var icons: Array = []
	for i in 5:
		icons.append_array(["herb_%d" % i, "mat_%d" % i])
	for key: String in keys:
		if not icons.is_empty():
			Items.UiStyle.icon(icons.pop_back())
		if not is_instance_valid(box) or not box.is_inside_tree():
			return
		var info: Dictionary = Models.place(key, box)
		if key.begins_with("gear_") and not info.is_empty():
			var sets: Array = [""] + Items.Gear.D.SETS.keys()
			for q in 5:
				for st: String in sets.slice(q * 2, q * 2 + 2):
					Items.Gear.icon_name({"set": st, "slot": key.trim_prefix("gear_")})
				dyed(key.trim_prefix("gear_"), q, info["meshes"])
				await box.get_tree().process_frame
				if not is_instance_valid(box) or not box.is_inside_tree():
					return
		else:
			await box.get_tree().process_frame
	if is_instance_valid(box):
		box.queue_free()


## 装备落地：模型换成按品质染好的贴图。网格复制一份、表面材质换成「原材质 + 染色贴图」（不用表面覆盖材质：
## 三渲二 cel_mode 只认网格自带的、creature_model 处理过的那种材质，这样电脑端照样换成三渲二材质）
func _dye_gear(meshes: Array) -> void:
	var cached := dyed(_gear_slot(), clampi(tier(), 0, 4), meshes)
	for i in cached.size():
		if cached[i] != null:
			(meshes[i] as MeshInstance3D).mesh = cached[i]


## 这个部位、这个品质染好的网格（没有这张染色贴图返回空）。复制网格要等显卡把顶点读回来，十几毫秒，电脑端换场时先备好（pc_keep.gd）
static func dyed(sl: String, q: int, meshes: Array) -> Array:
	var path := "res://assets/creatures/gear_%s_q%d.png" % [sl, q]
	if not ResourceLoader.exists(path):
		return []
	var key := "%s|%d" % [sl, q]
	var cached: Array = _gear_mesh.get(key, [])
	if cached.size() != meshes.size():
		cached = []
		var tex := load(path) as Texture2D
		for mi: MeshInstance3D in meshes:
			var m2: Mesh = null
			if mi.mesh != null:
				m2 = mi.mesh.duplicate() as Mesh
				for si in m2.get_surface_count():
					var src := m2.surface_get_material(si) as BaseMaterial3D
					if src == null:
						continue
					var dm := src.duplicate() as BaseMaterial3D
					dm.albedo_texture = tex
					if dm.emission_enabled and dm.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY:
						dm.emission_texture = tex
					m2.surface_set_material(si, dm)
			cached.append(m2)
		_gear_mesh[key] = cached
	return cached


func _ready() -> void:
	_t = randf() * 6.0
	_inh = str(item.get("kind", "")) if not is_chest() and _icon_kind(str(item.get("kind", ""))) else ""
	var col: Color = Data.TIER_COLORS[tier()] if _inh == "" else _inh_col()
	var chest := is_chest()
	_box = Node3D.new()
	add_child(_box)
	var look := _look()
	var info: Dictionary = {} if _inh != "" else Models.place(str(look[0]), _box, false)      # 图标掉落不用模型
	if _inh != "":
		_build_inh(col)
	elif info.is_empty():
		_build_block(col, chest)
	else:
		var root: Node3D = info["root"]
		if str(item.get("kind", "")) == "gear" and not chest:
			_dye_gear(info["meshes"])
		var bb: AABB = info["aabb"]
		var k := float(look[1]) / maxf(maxf(bb.size.x, bb.size.y), maxf(bb.size.z, 0.01))
		root.scale = Vector3.ONE * k
		var c := bb.get_center()
		root.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)
		var ov := ShaderMaterial.new()
		ov.shader = OVERLAY
		ov.set_shader_parameter("tint", col)
		ov.set_shader_parameter("rim", 0.45 + 0.15 * float(tier()))
		for mi: MeshInstance3D in info["meshes"]:
			mi.material_overlay = ov
	# 底下一圈品阶色的法阵光
	# 2026-12-14 重做（负责人：「脚下的法阵圈也一起优化一下」）：原来是 mob_ring 那种一道粗圈 + 均匀底光，
	# 现在走 scripts/loot_beam.gd 的 ring()（shaders/loot_ring.gdshader：细外圈 + 刻度 + 阵纹 + 光池 + 涟漪，和光柱一套颜色）。
	# 内圈：箱子断成 6 段；传承份数 8 段（远看靠圈的形状和别的掉落分开）；别的单件不画
	var spokes := 6.0 if chest else (8.0 if _inh == InhDefs.KIND_COPY else 0.0)
	add_child(LootBeam.ring(col, tier(), chest, spokes, Vfx.lite))
	# 细光柱（2026-12-14 重做，负责人：「光柱特效不好看……更细腻」）：原来是十字两片纯色加色面片，
	# 现在一片转向镜头的面片 + shaders/loot_beam.gdshader（细芯 / 流动的内光 / 能量丝 / 上飘的光点 / 顶上散开），见 scripts/loot_beam.gd。
	# 同一天负责人：「场景中所有的掉落物都要接入光效」—— 原来只有箱子和法宝阶以上才立，现在每件都立；
	# 品阶靠高矮和讲究程度分（凡品一人多高、素的一根；越往上越高、多丝多光点），不是有和没有
	add_child(LootBeam.build(col, tier(), chest, Vfx.lite))
	if not chest and bool(Quality.value("lean_life", false)):
		_lean()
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


## 电脑「流畅」档：地上不捡的单件会越积越多，每件不投影（脚下本来就有一圈光），远了只留光柱。
## 图标掉落在远处会自己放大，图标照旧一直画
func _lean() -> void:
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if g.position.y > 1.0 and g.get_parent() == self:
			continue      # 光柱
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _inh == "" or g.get_parent() == self:
			g.visibility_range_end = LEAN_SEE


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
		_streak = LootBeam.streak(_col())      # 2026-12-16：拖尾 / 落地那一圈也换成光柱这一套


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
			var ln := clampf(sp * 0.1, 0.4, 1.7)
			Vfx.place_streak(_streak, global_position + Vector3.UP * 0.5 - vel / sp * ln * 0.5, -vel / sp, ln, 0.5)
	if u >= 1.0:
		global_position = _to
		_land(_col())


## 碰地那一下：第一下扬一点尘土 + 一圈细环
func _touch(k: float) -> void:
	if Vfx.mute >= 1:
		return
	if k < 1.0:
		return      # 第二下很轻：不放（落稳的法阵圈紧接着就长出来了）
	if Vfx.mute < 2:
		Vfx.dust(_to + Vector3.UP * 0.05, 4, 1.6, 0.6)
	LootBeam.burst(_to + Vector3.UP * 0.2, _col(), 1.5, 0.28, false, 0.0, _t)


## 落稳：脚下的圈 / 光柱从小长出来，过一小会儿才能拾取（模型姿势已经在曲线里收好了，这里不再动它）
func _land(_c: Color) -> void:
	_air = false
	SfxLib.play_at("loot_drop", global_position, -9.0, randf_range(0.94, 1.1), 10.0, 45.0)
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


# ---------- 2026-11-27 图标掉落：传承份数、法诀的功法 ----------

static var _inh_quad: QuadMesh
static var _inh_halo_quad: QuadMesh


## 品阶色：传承有自己的五阶名和颜色，功法跟别的掉落一套
func _inh_col() -> Color:
	var t := int(item.get("tier", 0))
	if _inh == InhDefs.KIND_COPY:
		return InhDefs.tier_col(clampi(t, 0, InhDefs.TIERS.size() - 1))
	return Data.TIER_COLORS[clampi(t, 0, 4)]


## 图标公告板 + 背后的光晕 + 下面一行名字（材质按种类共用；脚下法阵光、光柱照 _ready 后面那段画）
func _build_inh(col: Color) -> void:
	var copy := _inh == InhDefs.KIND_COPY
	var t := clampi(int(item.get("tier", 0)), 0, 4)
	var key := "%s:%s" % [_inh, str(item.get("id", ""))]
	if not _inh_mats.has(key):
		# 图标原色，描边和光晕按品阶；传承份数、心法、残谱的光芒多一些
		var im := ShaderMaterial.new()
		im.shader = INH_ICON
		im.set_shader_parameter("icon", InhDefs.tex(str(item.get("id", ""))) if copy else FjWorld.tex(item))
		im.set_shader_parameter("tint", Color.WHITE)
		im.set_shader_parameter("rim_col", Color(Color(1.0, 0.97, 0.9).lerp(col, 0.5), 0.95))
		im.set_shader_parameter("shine", 0.8 + 0.1 * float(t))
		im.set_shader_parameter("lift", INH_ICON_M * 0.5)
		im.render_priority = 1
		var rare := copy or _inh != FjWorld.PREFIX + "item"
		var hm := ShaderMaterial.new()
		hm.shader = INH_HALO
		hm.set_shader_parameter("tint", col)
		hm.set_shader_parameter("power", 0.62 + 0.12 * float(t) + (0.12 if rare else 0.0))
		hm.set_shader_parameter("rays", 8.0 if copy else (6.0 if rare else 4.0))
		hm.set_shader_parameter("ray_amt", 0.2 + 0.25 * float(t) + (0.3 if rare else 0.0))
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
	if Vfx.font != null:
		# 图标下面一行名字：功法的占位图都是同一张卷轴，传承的图远了也难认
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
		# 光柱从名字中间穿过去，同是品阶色会把中间的字洗白：名字画在光柱和法阵上面
		nl.outline_render_priority = 2
		nl.render_priority = 3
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
