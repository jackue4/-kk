extends RefCounted
## PF-104（2026-12-11）：回大厅时清掉字库的字形缓存。
## PF-10e 实验：进过几个关卡回城后，各字体 / 字号的字形贴图一直留着，清掉后静态内存 −65 MB、贴图显存 −47 MB（桌面 --web-tier）。
## 时机：关卡已经放掉、黑幕还盖着的那一帧（main._return_to_hall / _goto_hub），字形在之后淡入时按需重画。
## --pf104-baseline 走旧路（不清）。只清字形缓存，字体资源本身不动；MSDF 孪生体（PF-10d）一样清。

const FONT_STATICS := [
	["res://scripts/vivid/vk.gd", "_title"], ["res://scripts/vivid/vk.gd", "_body"],
	["res://scripts/ui_style.gd", "_kai"], ["res://scripts/ui_style.gd", "_brush"],
	["res://scripts/vfx.gd", "font"], ["res://scripts/dmg_pop.gd", "_font"], ["res://scripts/comic_sfx.gd", "_font"],
	["res://scripts/combat_word.gd", "_font"], ["res://scripts/skill_calligraphy.gd", "_font"],
]
const FONT_DIR := "res://assets/fonts/"

static var baseline: bool = OS.get_cmdline_user_args().has("--pf104-baseline")
static var last: Dictionary = {}      # 给探针读：清了几个字体 RID、耗时


## 回城黑幕里调一次。返回清掉的字体 RID 数。
static func clear(main: Node) -> int:
	if baseline:
		return 0
	var t0 := Time.get_ticks_usec()
	var ts := TextServerManager.get_primary_interface()
	var seen := {}
	for f: Font in _fonts(main):
		for r: RID in f.get_rids():
			if r.is_valid() and not seen.has(r.get_id()):
				seen[r.get_id()] = true
				ts.font_clear_size_cache(r)
	last = {"rids": seen.size(), "ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[pf104] 回城清字形缓存：%d 个字体 RID，用时 %.2f ms" % [seen.size(), float(last["ms"])])
	return seen.size()


static func _fonts(main: Node) -> Array:
	var fonts := {}
	for e: Array in FONT_STATICS:
		var path := str(e[0])
		if not ResourceLoader.has_cached(path):
			continue
		var s: Script = load(path) as Script
		if s == null:
			continue
		var v: Variant = s.get(str(e[1]))
		if v is Font:
			fonts[v] = true
	# PF-10d 的 MSDF 孪生体存在 vk.gd 的 _msdf 字典里
	if ResourceLoader.has_cached("res://scripts/vivid/vk.gd"):
		var vk: Script = load("res://scripts/vivid/vk.gd") as Script
		var tw: Variant = vk.get("_msdf") if vk != null else null
		if tw is Dictionary:
			for k: Variant in (tw as Dictionary).keys():
				if (tw as Dictionary)[k] is Font:
					fonts[(tw as Dictionary)[k]] = true
	if ThemeDB.fallback_font != null:
		fonts[ThemeDB.fallback_font] = true
	var pt := ThemeDB.get_project_theme()
	if pt != null and pt.default_font != null:
		fonts[pt.default_font] = true
	if main != null and main.get("font") is Font:
		fonts[main.get("font")] = true
	# 字体文件：只拿已经读进来的，不为了清缓存去读新的
	var dir := DirAccess.open(FONT_DIR)
	if dir != null:
		for name: String in dir.get_files():
			var p := FONT_DIR + name.trim_suffix(".import").trim_suffix(".remap")
			if p.get_extension().to_lower() in ["ttf", "otf", "woff", "woff2", "fnt"] and ResourceLoader.has_cached(p):
				var r: Resource = ResourceLoader.get_cached_ref(p)
				if r is Font:
					fonts[r] = true
	return fonts.keys()
