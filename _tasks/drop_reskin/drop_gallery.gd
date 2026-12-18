extends Node
## 2026-12-10 掉落物总览：把现在游戏里所有掉落（法宝 / 异植 / 能晶 / 符箓 / 传承材料 / 碎片 / 法诀功法 / 箱子 / 灵果）
## 一、按游戏里真实的地面样子（raid_pickup.gd）排开、每件底下标名字，分组拍几张；
## 二、按背包里用的图标（raid_items.icon_name → UiStyle.icon）拍一张图标总表，同时把全表打到控制台。
## 用法：godot --path . res://_tasks/drop_reskin/drop_gallery.tscn -- <输出目录>
## 不改存档、不进关卡。

const Items := preload("res://scripts/raid_items.gd")
const Data := preload("res://scripts/raid_data.gd")
const Pickup := preload("res://scripts/raid_pickup.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const FjLoot := preload("res://scripts/fajue/fj_loot.gd")
const FarmData := preload("res://scripts/farm_data.gd")

var _out := ""
var _font: SystemFont


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = str(args[0]) if args.size() > 0 else "res://_shots/drop_gallery"
	_out = ProjectSettings.globalize_path(_out)
	DirAccess.make_dir_recursive_absolute(_out)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans SC"])
	Vfx.font = _font
	_run.call_deferred()


## ---------- 物品表 ----------

func _gear_rows() -> Array:
	var rows: Array = []
	for t in 5:
		var r: Array = []
		for i in 4:
			r.append(Items.gear(t, i))
		rows.append(r)
	return rows


## 地面图用：每行一种被动（攻 / 守 / 识 / 养），每列一个品阶
func _gear_cols() -> Array:
	var rows: Array = []
	for i in 4:
		var r: Array = []
		for t in 5:
			r.append(Items.gear(t, i))
		rows.append(r)
	return rows


func _herbs() -> Array:
	var a: Array = []
	for r in 5:
		a.append(Items.herb(r))
	return a


func _mats() -> Array:
	var a: Array = []
	for r in 5:
		a.append(Items.mat(r))
	return a


func _tools() -> Array:
	return [Items.tool("reveal"), Items.tool("rune")]


func _inh_mats() -> Array:
	var a: Array = []
	for m: Array in InhDefs.MATS:
		a.append(InhDefs.mat_item(str(m[0]), 1))
	return a


func _inh_shards() -> Array:
	var a: Array = []
	for t in 5:
		a.append(InhDefs.shard_item(t, 1))
	return a


func _fj(k: String, ids: Array) -> Array:
	var a: Array = []
	for id: Variant in ids:
		a.append(FjWorld.item_of({"k": k, "id": str(id)}))
	a.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["tier"]) < int(y["tier"]))
	return a


func _fruits() -> Array:
	var a: Array = []
	for p: Dictionary in FarmData.PLANTS:
		if str(p["out"]) != "herb":
			a.append(FarmData.fruit(str(p["out"])))
	return a


## 箱子：[标题, 里面的东西]
func _chests() -> Array:
	return [["晶渊巨像 的遗藏", [Items.gear(4, 0)]], ["精英的遗物", [Items.gear(2, 1)]],
			["灵药圃 搜得", [Items.herb(1)]], ["某修士 的储物袋", [Items.gear(3, 2)]]]


## ---------- 主流程 ----------

func _run() -> void:
	_dump()
	await _icon_sheet()
	var fj_items := _fj("item", FjLoot.ITEM_TIER.keys())
	var groups := [
		["ground_1_gear", "法宝（左→右 凡品 / 灵器 / 法宝 / 古宝 / 通天灵宝；上→下 攻 / 守 / 识 / 养）", _gear_cols(), 2.6],
		["ground_3_herb_mat", "异植（上）/ 能晶（中）/ 符箓 + 传承材料 + 传承碎片（下）", [_herbs(), _mats(), _tools() + _inh_mats() + _inh_shards()], 2.6],
		["ground_4a_fajue", "法诀功法 · 法术 / 修饰（按凡 / 灵 / 玄 / 天排；名字是游戏里自带的那行）",
				[fj_items.slice(0, 9), fj_items.slice(9, 17), fj_items.slice(17)], 3.1],
		["ground_4b_fajue", "法诀功法 · 心法（上两行）/ 神通残谱（下）",
				[_fj("xinfa", FjLoot.XINFA_TIER.keys()).slice(0, 6), _fj("xinfa", FjLoot.XINFA_TIER.keys()).slice(6), _fj("hint", FjLoot.HINT_TIER.keys())], 3.1],
		["ground_5_chests", "箱子：首领遗藏 / 精英遗物 / 搜点搜得 / 修士储物袋", [_chests()], 3.6],
	]
	for g: Array in groups:
		await _ground_shot(str(g[0]), str(g[1]), g[2], float(g[3]))
	print("[drop-gallery] 完成：", _out)
	get_tree().quit()


func _dump() -> void:
	var sec := [["法宝 gear", _gear_rows().reduce(func(a: Array, b: Array) -> Array: return a + b, [])],
			["异植 herb", _herbs()], ["能晶 mat", _mats()],
			["符箓 tool", _tools()], ["传承材料 inh_mat", _inh_mats()], ["传承碎片 inh_shard", _inh_shards()],
			["法诀 法术/修饰 fj_item", _fj("item", FjLoot.ITEM_TIER.keys())], ["法诀 心法 fj_xinfa", _fj("xinfa", FjLoot.XINFA_TIER.keys())],
			["法诀 残谱 fj_hint", _fj("hint", FjLoot.HINT_TIER.keys())], ["灵果（灵田产出）", _fruits()]]
	for s: Array in sec:
		var names: Array = []
		for it: Dictionary in s[1]:
			names.append("%s[%s|%s]" % [str(it["name"]), Items.tier_word(it) if not str(it["kind"]).begins_with("fj_") else FjLoot.TIER_NAMES[clampi(int(it["tier"]), 0, 3)], Items.icon_name(it)])
		print("[drop-gallery] %s（%d）：%s" % [str(s[0]), (s[1] as Array).size(), "、".join(names)])


## ---------- 图标总表 ----------

func _icon_sheet() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1800, 1700)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.93, 0.95, 0.98)
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(24, 16)
	box.size = Vector2(vp.size.x - 48, vp.size.y - 32)
	box.add_theme_constant_override("separation", 6)
	vp.add_child(box)
	box.add_child(_label("掉落物图标总表（背包 / 拾取卡 / 结算里用的图）", 30, Color(0.1, 0.12, 0.2)))
	var sec := [["法宝（攻 / 守 / 识 / 养 四张图，按品阶换框色）", _gear_rows().reduce(func(a: Array, b: Array) -> Array: return a + b, [])],
			["异植 / 能晶 / 符箓", _herbs() + _mats() + _tools()],
			["传承材料 / 传承碎片", _inh_mats() + _inh_shards()],
			["法诀功法（法术 / 修饰 / 心法 / 残谱）", _fj("item", FjLoot.ITEM_TIER.keys()) + _fj("xinfa", FjLoot.XINFA_TIER.keys()) + _fj("hint", FjLoot.HINT_TIER.keys())],
			["灵果（灵田产出，不在禁地掉）", _fruits()]]
	for s: Array in sec:
		box.add_child(_label(str(s[0]), 20, Color(0.25, 0.3, 0.45)))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		box.add_child(flow)
		for it: Dictionary in s[1]:
			flow.add_child(_card(it))
	for f in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(_out + "/icons_sheet.png")
	vp.queue_free()


func _tier_col(it: Dictionary) -> Color:
	var k := str(it.get("kind", ""))
	var t := int(it.get("tier", 0))
	if k.begins_with("fj_"):
		return FjLoot.TIER_COL[clampi(t, 0, 3)]
	if k.begins_with("inh_"):
		return InhDefs.TIERS[clampi(t, 0, 4)]["col"] if k == "inh_shard" else Color(0.85, 0.7, 0.4)
	return Data.TIER_COLORS[clampi(t, 0, 4)]


func _card(it: Dictionary) -> Control:
	var col := _tier_col(it)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1)
	sb.border_color = col.darkened(0.15)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(104, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var tr := TextureRect.new()
	tr.texture = UiStyle.icon(Items.icon_name(it))
	tr.custom_minimum_size = Vector2(80, 80)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if str(it.get("kind", "")) == "inh_shard":
		tr.modulate = col.lerp(Color.WHITE, 0.3)
	v.add_child(tr)
	var nm := _label(str(it["name"]), 15, Color(0.1, 0.1, 0.15))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	nm.custom_minimum_size = Vector2(96, 0)
	v.add_child(nm)
	var sub: String = Items.tier_word(it) if not str(it["kind"]).begins_with("fj_") else FjLoot.TIER_NAMES[clampi(int(it["tier"]), 0, 3)] + "阶"
	var tl := _label(sub, 12, col.darkened(0.35))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	return p


func _label(t: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	return l


## ---------- 地面样子 ----------

func _ground_shot(file: String, title: String, rows: Array, sp: float) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.35, 0.6, 0.95)
	ps.sky_horizon_color = Color(0.75, 0.85, 0.95)
	ps.ground_horizon_color = Color(0.75, 0.85, 0.95)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	vp.add_child(sun)
	var world := Node3D.new()
	vp.add_child(world)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.62, 0.36)
	gm.roughness = 1.0
	ground.material_override = gm
	world.add_child(ground)
	var maxn := 0
	for r: Array in rows:
		maxn = maxi(maxn, r.size())
	var w := float(maxn - 1) * sp
	var dz := sp * 1.05
	var depth := float(rows.size() - 1) * dz
	for ri in rows.size():
		var row: Array = rows[ri]
		var x0 := -float(row.size() - 1) * sp * 0.5
		for ci in row.size():
			var pos := Vector3(x0 + float(ci) * sp, 0.0, -depth * 0.5 + float(ri) * dz)
			var pk := Pickup.new()
			var e2: Variant = row[ci]
			var nm := ""
			if e2 is Array:
				pk.items = (e2 as Array)[1]
				pk.title = str((e2 as Array)[0])
				nm = pk.title
			else:
				pk.item = e2
				nm = str((e2 as Dictionary)["name"])
			pk.grace = 999.0
			world.add_child(pk)
			pk.position = pos
			if e2 is Dictionary and str((e2 as Dictionary)["kind"]).begins_with("fj_"):
				continue      # 功法的公告板自己带名字
			var l := Label3D.new()
			l.text = nm
			l.font = _font
			l.font_size = 64
			l.pixel_size = 0.0058
			l.outline_size = 14
			l.outline_modulate = Color(0.05, 0.06, 0.1)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.position = pos + Vector3(0.0, 0.05, sp * 0.36)
			world.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 40.0
	vp.add_child(cam)
	var half_h := deg_to_rad(cam.fov * 0.5)
	var half_w := atan(tan(half_h) * 16.0 / 9.0)
	var pitch := deg_to_rad(-48.0)
	var dist := maxf((w * 0.5 + sp * 0.6) / tan(half_w), (depth * 0.5 * sin(-pitch) + 1.8) / tan(half_h)) + 4.0
	var dir := Vector3(0.0, -sin(pitch), cos(pitch))
	var look := Vector3(0.0, 0.6, 0.2)
	cam.position = look + dir * dist
	cam.look_at(look)
	cam.current = true
	var cap := CanvasLayer.new()
	vp.add_child(cap)
	var tl := _label(title, 30, Color.WHITE)
	tl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1))
	tl.add_theme_constant_override("outline_size", 10)
	tl.position = Vector2(24, 14)
	cap.add_child(tl)
	for f in 45:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(_out + "/%s.png" % file)
	vp.queue_free()
	await get_tree().process_frame
