extends RefCounted
## PF-10e（总表 M-05）跨关卡缓存普查：pf10c_hub_mem.gd 带任一 `--pf10e*` 参数时，每次 PF10C READ 之后调 census(tag, main)。
## 只读、不触发加载：脚本 / 资源没在 ResourceLoader 缓存里就跳过（不为了数数去 load）。
## 每次输出（tag 同 PF10C READ）：
##   PF10E CACHE <tag> …        各脚本静态缓存的条目数（只列非 0 的）
##   PF10E RL <tag> …           ResourceLoader 缓存里还活着的资源：按种类计数，贴图估算 MB；以及相对 A（开机主城）多出来的
##   PF10E KEEP <tag> …         main._keep（防现编留住的材质）：份数、带贴图的份数、这些贴图的估算 MB、相对 A 新增的贴图、
##                              只剩 _keep 自己拿着的材质份数和它们的贴图（「剥掉贴图能省」的上限）
##   PF10E FONT <tag> …         字库：字体 RID 数、字号缓存数、字库图像 MB（TextServer.font_get_size_cache_info 的 textures_size / 2，同 pf10d）
##   PF10E LEFT <tag> …         tag 含「回城」时：相对 A 新增、回城后仍在缓存里的资源（非脚本逐条，脚本按目录汇总）
## 贴图估算 = 宽 × 高 × 4 ×（有 mip 时 4/3），压缩格式会偏大（同 pf_mem_tex.gd），属上限。
## 实验（--pf10e-exp，只在探针最后做，会改游戏状态）：strip_keep() 剥掉只剩 _keep 拿着的材质的贴图；clear_fonts() 清字号缓存。
## 自检代码只放 _tasks/，不进导出包。故意不写 class_name。

const MB := 1048576.0
const LEFT_MAX := 40

## [脚本, 静态变量]：grep `static var` 得到的、存资源或按关卡增长的数据的缓存（PF-10e 报告的清单；
## 2026-12-12 合并远端后去掉已删脚本 ghibli_kit / obj_mesh / ex/map_def / ex/ex_geo）
const CACHES := [
	["res://scripts/creature_model.gd", "_cache"],
	["res://scripts/hero_skin.gd", "_scenes"],
	["res://scripts/hero_skin.gd", "_anims"],
	["res://scripts/hero_skin.gd", "_prof"],
	["res://scripts/hero_skin.gd", "_smooth"],
	["res://scripts/raid_mob.gd", "_mesh_cache"],
	["res://scripts/spell_projectile.gd", "_fx_res"],
	["res://scripts/combat_poses.gd", "_poses"],
	["res://scripts/combat_poses.gd", "_seqs"],
	["res://scripts/combat_word.gd", "_sheets"],
	["res://scripts/boss_kit/bk_boss.gd", "_calib_cache"],
	["res://scripts/city/city_cel.gd", "_sh"],
	["res://scripts/yuanying_cine.gd", "_watch_mesh"],
	["res://scripts/shen_shi.gd", "_smooth"],
	["res://scripts/realm_halo.gd", "_rings"],
	["res://scripts/heroes/dragon_serpent.gd", "curl_by"],
	["res://scripts/heroes/dragon_serpent.gd", "cut_by"],
	["res://scripts/voxel_shatter.gd", "_idle_meshes"],
	["res://scripts/voxel_shatter.gd", "_edge_materials"],
	["res://scripts/vfx.gd", "_ribbons"],
	["res://scripts/sfx.gd", "_bank"],
	["res://scripts/dmg_pop.gd", "_themes"],
	["res://scripts/raid_pickup.gd", "_pill_mats"],
	["res://scripts/raid_pickup.gd", "_inh_mats"],
	["res://scripts/farm_plots.gd", "_scenes"],
	["res://scripts/farm_plots.gd", "_boxes"],
	["res://scripts/fajue/fj_world.gd", "_tex"],
	["res://scripts/fajue/fj_page.gd", "_mod_texs"],
	["res://scripts/fest_kit.gd", "_tex"],
	["res://scripts/ui_style.gd", "_tex"],
	["res://scripts/farm_data.gd", "_icons"],
	["res://scripts/touch_controls.gd", "_icons"],
	["res://scripts/inherit/inherit_ui.gd", "_tex_cache"],
	["res://scripts/inherit/inherit_ui.gd", "_snd_cache"],
	["res://scripts/inherit/inherit_defs.gd", "_def_cache"],
	["res://scripts/inherit/dissolve_fx.gd", "_has_cache"],
	["res://scripts/inherit/glyph_prime.gd", "_keep"],
	["res://scripts/inherit/leishen_zeus/lz_ids.gd", "_scr"],
	["res://scripts/vivid/vk.gd", "_msdf"],
	["res://scripts/vivid/vk_icons.gd", "_art"],
	["res://scripts/vivid/vk_meta.gd", "_realm_art"],
	["res://scripts/narmaya_slash.gd", "_defs"],
	["res://scripts/cape_cloth.gd", "_budgets"],
	["res://scripts/warmup.gd", "_envs"],
	["res://scripts/combat/combat_registry.gd", "_refs"],
]
## 字体的静态持有处（同 pf10d_fonts.gd）
const FONT_STATICS := [
	["res://scripts/vivid/vk.gd", "_title"], ["res://scripts/vivid/vk.gd", "_body"],
	["res://scripts/ui_style.gd", "_kai"], ["res://scripts/ui_style.gd", "_brush"],
	["res://scripts/vfx.gd", "font"], ["res://scripts/dmg_pop.gd", "_font"], ["res://scripts/comic_sfx.gd", "_font"],
	["res://scripts/combat_word.gd", "_font"], ["res://scripts/skill_calligraphy.gd", "_font"],
]
const EXT_KIND := {
	"gd": "script", "gdshader": "shader", "gdshaderinc": "shader",
	"tscn": "scene", "scn": "scene", "glb": "scene", "gltf": "scene", "blend": "scene", "fbx": "scene",
	"png": "tex", "jpg": "tex", "jpeg": "tex", "webp": "tex", "svg": "tex", "exr": "tex", "hdr": "tex", "bmp": "tex", "tga": "tex", "ktx": "tex",
	"mp3": "audio", "ogg": "audio", "wav": "audio",
	"ttf": "font", "otf": "font", "woff": "font", "woff2": "font", "fnt": "font",
	"obj": "mesh", "tres": "res", "res": "res",
}
const KINDS := ["script", "shader", "scene", "tex", "audio", "font", "mesh", "res"]

static var _paths: PackedStringArray = PackedStringArray()   # 可能进缓存的资源路径（prepare 扫一遍）
static var _a_paths := {}        # A（第一次 census）时在缓存里的路径
static var _a_keep_tex := {}     # A 时 _keep 材质引用的贴图 RID
static var _a_font_mb := -1.0
static var _have_a := false


## 扫一遍 res://，记下所有可能被 ResourceLoader 缓存的路径（导入源文件 + 脚本 / 着色器 / tres / tscn）。在 A 读数之前调
static func prepare() -> void:
	if not _paths.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	_scan("res://")
	print("PF10E PREPARE paths=%d scan_ms=%d" % [_paths.size(), Time.get_ticks_msec() - t0])


static func _scan(dir: String) -> void:
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if f.begins_with(".") or f == "_shots" or f == "artifacts":
			f = d.get_next()
			continue
		var p := dir.path_join(f)
		if d.current_is_dir():
			_scan(p)
		elif f.ends_with(".import"):
			_paths.append(p.trim_suffix(".import"))
		else:
			var ext := f.get_extension().to_lower()
			if ext in ["gd", "gdshader", "gdshaderinc", "tres", "res", "tscn", "scn"]:
				_paths.append(p)
		f = d.get_next()
	d.list_dir_end()


static func _cached_script(path: String) -> GDScript:
	if not ResourceLoader.has_cached(path):
		return null
	return ResourceLoader.get_cached_ref(path) as GDScript


static func _tex_bytes(t: Texture) -> int:
	if t == null:
		return 0
	var w := 0
	var h := 0
	var layers := 1
	var mip := false
	if t is Texture2D:
		w = (t as Texture2D).get_width()
		h = (t as Texture2D).get_height()
		if t is ImageTexture or t is CompressedTexture2D:
			mip = (t as Texture2D).has_mipmaps()
	elif t is Texture3D:
		w = (t as Texture3D).get_width()
		h = (t as Texture3D).get_height()
		layers = (t as Texture3D).get_depth()
	elif t is TextureLayered:
		w = (t as TextureLayered).get_width()
		h = (t as TextureLayered).get_height()
		layers = (t as TextureLayered).get_layers()
	return int(float(w) * float(h) * 4.0 * float(layers) * (4.0 / 3.0 if mip else 1.0))


static func census(tag: String, main: Node) -> void:
	prepare()
	var first := not _have_a
	_have_a = true
	# ---- 1. 脚本静态缓存 ----
	var parts: PackedStringArray = []
	for e: Array in CACHES:
		var s := _cached_script(str(e[0]))
		if s == null:
			continue
		var v: Variant = s.get(str(e[1]))
		var n := -1
		if v is Dictionary:
			n = (v as Dictionary).size()
		elif v is Array:
			n = (v as Array).size()
		if n > 0:
			parts.append("%s.%s=%d" % [str(e[0]).get_file().get_basename(), str(e[1]), n])
	print("PF10E CACHE %s %s" % [tag, " ".join(parts)])
	# ---- 2. ResourceLoader 缓存 ----
	var cnt := {}
	var new_cnt := {}
	var tex_b := 0
	var new_tex_b := 0
	var left: Array = []          # [bytes, kind, path]
	var left_scripts := {}        # 目录 → 个数
	var now_paths := {}
	for k: String in KINDS:
		cnt[k] = 0
		new_cnt[k] = 0
	for p: String in _paths:
		if not ResourceLoader.has_cached(p):
			continue
		now_paths[p] = true
		var kind := str(EXT_KIND.get(p.get_extension().to_lower(), "res"))
		var b := 0
		if kind == "tex" or kind == "res":
			var r: Resource = ResourceLoader.get_cached_ref(p)
			if r is Texture:
				kind = "tex"
				b = _tex_bytes(r as Texture)
		cnt[kind] = int(cnt[kind]) + 1
		tex_b += b
		if not first and not _a_paths.has(p):
			new_cnt[kind] = int(new_cnt[kind]) + 1
			new_tex_b += b
			if kind == "script":
				var dk := p.get_base_dir().trim_prefix("res://")
				left_scripts[dk] = int(left_scripts.get(dk, 0)) + 1
			else:
				left.append([b, kind, p])
	if first:
		_a_paths = now_paths
	var c_parts: PackedStringArray = []
	var n_parts: PackedStringArray = []
	for k: String in KINDS:
		c_parts.append("%s=%d" % [k, int(cnt[k])])
		n_parts.append("%s=%+d" % [k, int(new_cnt[k])])
	print("PF10E RL %s %s tex_est=%.1fMB | 比A新增 %s tex_est=%+.1fMB" % [tag, " ".join(c_parts), float(tex_b) / MB, " ".join(n_parts), float(new_tex_b) / MB])
	# ---- 3. main._keep ----
	_keep_line(tag, main, first)
	# ---- 4. 字库 ----
	var fm := _font_mb(main)
	if first:
		_a_font_mb = float(fm["mb"])
	print("PF10E FONT %s rids=%d caches=%d img=%.1fMB 比A=%+.1fMB" % [tag, int(fm["rids"]), int(fm["caches"]), float(fm["mb"]),
			float(fm["mb"]) - maxf(_a_font_mb, 0.0)])
	# ---- 5. 回城后还留着的 ----
	if not first and tag.contains("回城"):
		left.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]) if int(x[0]) != int(y[0]) else str(x[2]) < str(y[2]))
		for it: Array in left.slice(0, LEFT_MAX):
			print("PF10E LEFT %s %-6s %6.2fMB %s" % [tag, str(it[1]), float(it[0]) / MB, str(it[2])])
		if left.size() > LEFT_MAX:
			print("PF10E LEFT %s …另有 %d 项非脚本资源" % [tag, left.size() - LEFT_MAX])
		var dirs: Array = left_scripts.keys()
		dirs.sort_custom(func(x: Variant, y: Variant) -> bool: return int(left_scripts[x]) > int(left_scripts[y]))
		var sp: PackedStringArray = []
		for dk: Variant in dirs:
			sp.append("%s×%d" % [str(dk), int(left_scripts[dk])])
		print("PF10E LEFT %s scripts %s" % [tag, " ".join(sp)])


## 材质引用的贴图（BaseMaterial3D 各槽 + 粒子材质的参数贴图 / 色带）
static func _mat_textures(m: Material) -> Array:
	var out: Array = []
	if m is BaseMaterial3D:
		for i in BaseMaterial3D.TEXTURE_MAX:
			var t: Texture2D = (m as BaseMaterial3D).get_texture(i)
			if t != null:
				out.append(t)
	elif m is ParticleProcessMaterial:
		var pm := m as ParticleProcessMaterial
		for i in ParticleProcessMaterial.PARAM_MAX:
			var t: Texture2D = pm.get_param_texture(i)
			if t != null:
				out.append(t)
		for t: Texture2D in [pm.color_ramp, pm.color_initial_ramp]:
			if t != null:
				out.append(t)
	return out


static func _keep_line(tag: String, main: Node, first: bool) -> void:
	var keep: Variant = main.get("_keep") if main != null else null
	if not (keep is Dictionary):
		print("PF10E KEEP %s 无（main._keep 读不到）" % tag)
		return
	var kd := keep as Dictionary
	var with_tex := 0
	var only := 0
	var tex := {}          # rid_id → bytes
	var only_tex := {}
	for k: Variant in kd.keys():
		var m: Material = kd[k] as Material
		if m == null:
			continue
		var ts: Array = _mat_textures(m)
		if not ts.is_empty():
			with_tex += 1
		# 引用计数：_keep 字典一份 + 这里的局部变量一份 = 只剩 _keep 拿着
		var solo := m.get_reference_count() <= 2
		if solo:
			only += 1
		for t: Texture2D in ts:
			var id := t.get_rid().get_id()
			var b := _tex_bytes(t)
			tex[id] = b
			if solo:
				only_tex[id] = b
	var tb := 0
	var nb := 0
	var nn := 0
	for id: Variant in tex.keys():
		tb += int(tex[id])
		if not first and not _a_keep_tex.has(id):
			nb += int(tex[id])
			nn += 1
	var ob := 0
	for id: Variant in only_tex.keys():
		ob += int(only_tex[id])
	if first:
		_a_keep_tex = tex.duplicate()
	print("PF10E KEEP %s mats=%d with_tex=%d tex=%d tex_est=%.1fMB 比A新增贴图=%d(%.1fMB) 只剩_keep拿着=%d份 其贴图=%d(%.1fMB，上限)" % [
		tag, kd.size(), with_tex, tex.size(), float(tb) / MB, nn, float(nb) / MB, only, only_tex.size(), float(ob) / MB])


## 字库图像内存（同 pf10d_fonts.gd 的口径；不走场景树，只看静态持有处 + 主题默认字体 + 缓存里的字体文件 + main.font）
static func _fonts(main: Node) -> Array:
	var fonts := {}
	for e: Array in FONT_STATICS:
		var s := _cached_script(str(e[0]))
		if s == null:
			continue
		var v: Variant = s.get(str(e[1]))
		if v is Font:
			fonts[v] = true
	var vk := _cached_script("res://scripts/vivid/vk.gd")
	if vk != null:
		var tw: Variant = vk.get("_msdf")
		if tw is Dictionary:
			for k: Variant in (tw as Dictionary).keys():
				var f: Variant = (tw as Dictionary)[k]
				if f is Font:
					fonts[f] = true
	if ThemeDB.fallback_font != null:
		fonts[ThemeDB.fallback_font] = true
	var pt := ThemeDB.get_project_theme()
	if pt != null and pt.default_font != null:
		fonts[pt.default_font] = true
	if main != null and main.get("font") is Font:
		fonts[main.get("font")] = true
	for p: String in _paths:
		if str(EXT_KIND.get(p.get_extension().to_lower(), "")) == "font" and ResourceLoader.has_cached(p):
			var r: Resource = ResourceLoader.get_cached_ref(p)
			if r is Font:
				fonts[r] = true
	return fonts.keys()


static func _font_mb(main: Node) -> Dictionary:
	var ts := TextServerManager.get_primary_interface()
	var seen := {}
	var seen_sig := {}
	var caches := 0
	var bytes := 0
	for f: Variant in _fonts(main):
		for r: RID in (f as Font).get_rids():
			if not r.is_valid() or seen.has(r.get_id()):
				continue
			seen[r.get_id()] = true
			var info: Array = ts.font_get_size_cache_info(r)
			var sig := "%s|%s|%s|%.3f|%s" % [ts.font_get_name(r), ts.font_get_style_name(r), str(ts.font_is_multichannel_signed_distance_field(r)),
					ts.font_get_embolden(r), str(info)]
			if not info.is_empty() and seen_sig.has(sig):
				continue        # 只改了字距的链接变体和本体共用一份缓存（同 pf10d）
			seen_sig[sig] = true
			caches += info.size()
			for d: Dictionary in info:
				bytes += int(d.get("textures_size", 0)) / 2
	return {"rids": seen.size(), "caches": caches, "mb": float(bytes) / MB}


# ---------------------------------------------------------------- 实验（--pf10e-exp，探针最后做）

## 只剩 _keep 拿着的材质：把贴图摘掉（着色器还在，防现编不受影响——只是量「剥贴图能省多少」）。返回剥了几份
static func strip_keep(main: Node) -> int:
	var keep: Variant = main.get("_keep") if main != null else null
	if not (keep is Dictionary):
		return 0
	var n := 0
	for k: Variant in (keep as Dictionary).keys():
		var m: Material = (keep as Dictionary)[k] as Material
		if m == null or m.get_reference_count() > 2:
			continue
		var hit := false
		if m is BaseMaterial3D:
			for i in BaseMaterial3D.TEXTURE_MAX:
				if (m as BaseMaterial3D).get_texture(i) != null:
					(m as BaseMaterial3D).set_texture(i, null)
					hit = true
		if hit:
			n += 1
	return n


## 清掉所有能找到的字体的字号缓存（界面上看得见的字会马上重排一遍：量的是「清了以后主城实际回到多少」）。返回清了几个 RID
static func clear_fonts(main: Node) -> int:
	var ts := TextServerManager.get_primary_interface()
	var seen := {}
	for f: Variant in _fonts(main):
		for r: RID in (f as Font).get_rids():
			if r.is_valid() and not seen.has(r.get_id()):
				seen[r.get_id()] = true
				ts.font_clear_size_cache(r)
	return seen.size()
